'use strict';

// Совместимость вывода между CorvusJS (print) и Node.js (console.log)
const out = typeof print === 'function' ? print : console.log;

// 1. Детерминированный генератор псевдослучайных чисел (LCG)
class PRNG {
  constructor(seed) {
    this.state = seed >>> 0;
  }
  next() {
    this.state = (Math.imul(1664525, this.state) + 1013904223) >>> 0;
    return this.state / 4294967296;
  }
  nextInt(min, max) {
    return min + Math.floor(this.next() * (max - min + 1));
  }
}

// 2. Шина событий (нагружает замыкания, массивы коллбэков и вызовы функций)
class EventBus {
  constructor() {
    this.listeners = new Map();
  }
  on(event, fn) {
    let list = this.listeners.get(event);
    if (!list) {
      list = [];
      this.listeners.set(event, list);
    }
    list.push(fn);
  }
  emit(event, payload) {
    const list = this.listeners.get(event);
    if (!list) return;
    for (let i = 0; i < list.length; i++) {
      list[i](payload);
    }
  }
}

// 3. Биржевой стакан (Price-Time Priority / FIFO)
class OrderBook {
  constructor(symbol, bus) {
    this.symbol = symbol;
    this.bus = bus;
    // Ценовые уровни: Map<priceInt, Array<Order>>
    this.bids = new Map();
    this.asks = new Map();
    // Быстрый поиск ордера для отмены: Map<orderId, Order>
    this.orders = new Map();

    // Учёт объёмов в BigInt для проверки инвариантов без потери точности
    this.totalAddedQty = 0n;
    this.totalMatchedQty = 0n;
    this.totalCanceledQty = 0n;
    this.tradeCount = 0;
    this.lastTradePrice = 10000; // в центах ($100.00)
  }

  getBestBid() {
    let best = -1;
    for (const price of this.bids.keys()) {
      if (price > best) best = price;
    }
    return best;
  }

  getBestAsk() {
    let best = 2147483647;
    for (const price of this.asks.keys()) {
      if (price < best) best = price;
    }
    return best === 2147483647 ? -1 : best;
  }

  addOrder(id, side, price, qty, ts) {
    const qtyBig = BigInt(qty);
    this.totalAddedQty += qtyBig;

    const order = {
      id,
      side,
      price,
      qty,
      ts,
      active: true
    };

    if (side === 'BUY') {
      this.matchBuy(order);
      if (order.qty > 0) {
        this.insertOrder(this.bids, order);
      }
    } else {
      this.matchSell(order);
      if (order.qty > 0) {
        this.insertOrder(this.asks, order);
      }
    }
  }

  insertOrder(bookSide, order) {
    let level = bookSide.get(order.price);
    if (!level) {
      level = [];
      bookSide.set(order.price, level);
    }
    level.push(order);
    this.orders.set(order.id, order);
  }

  matchBuy(buyOrder) {
    while (buyOrder.qty > 0) {
      const bestAsk = this.getBestAsk();
      if (bestAsk === -1 || bestAsk > buyOrder.price) break;

      const level = this.asks.get(bestAsk);
      while (level.length > 0 && buyOrder.qty > 0) {
        const sellOrder = level[0];
        if (!sellOrder.active) {
          level.shift();
          continue;
        }
        const traded = Math.min(buyOrder.qty, sellOrder.qty);
        buyOrder.qty -= traded;
        sellOrder.qty -= traded;

        this.totalMatchedQty += BigInt(traded) * 2n; // списано с обеих сторон
        this.tradeCount++;
        this.lastTradePrice = bestAsk;

        this.bus.emit('trade', {
          price: bestAsk,
          qty: traded,
          buyId: buyOrder.id,
          sellId: sellOrder.id
        });

        if (sellOrder.qty === 0) {
          sellOrder.active = false;
          this.orders.delete(sellOrder.id);
          level.shift();
        }
      }
      if (level.length === 0) {
        this.asks.delete(bestAsk);
      }
    }
  }

  matchSell(sellOrder) {
    while (sellOrder.qty > 0) {
      const bestBid = this.getBestBid();
      if (bestBid === -1 || bestBid < sellOrder.price) break;

      const level = this.bids.get(bestBid);
      while (level.length > 0 && sellOrder.qty > 0) {
        const buyOrder = level[0];
        if (!buyOrder.active) {
          level.shift();
          continue;
        }
        const traded = Math.min(sellOrder.qty, buyOrder.qty);
        sellOrder.qty -= traded;
        buyOrder.qty -= traded;

        this.totalMatchedQty += BigInt(traded) * 2n;
        this.tradeCount++;
        this.lastTradePrice = bestBid;

        this.bus.emit('trade', {
          price: bestBid,
          qty: traded,
          buyId: buyOrder.id,
          sellId: sellOrder.id
        });

        if (buyOrder.qty === 0) {
          buyOrder.active = false;
          this.orders.delete(buyOrder.id);
          level.shift();
        }
      }
      if (level.length === 0) {
        this.bids.delete(bestBid);
      }
    }
  }

  cancelOrder(id) {
    const order = this.orders.get(id);
    if (!order || !order.active) return false;
    order.active = false;
    this.totalCanceledQty += BigInt(order.qty);
    order.qty = 0;
    this.orders.delete(id);
    return true;
  }

  getRemainingQty() {
    let rem = 0n;
    for (const order of this.orders.values()) {
      if (order.active) {
        rem += BigInt(order.qty);
      }
    }
    return rem;
  }
}

// 4. Аналитика и риск-модуль (нагружает Proxy, арифметику Double, RegExp и JSON)
function createAnalytics(bus) {
  const rawStats = {
    emaFast: 10000.0,
    emaSlow: 10000.0,
    volumeWeightedSum: 0.0,
    totalVolume: 0.0,
    volatilityAcc: 0.0,
    eventsProcessed: 0
  };

  // Proxy для отслеживания доступа к метрикам
  const stats = new Proxy(rawStats, {
    set(target, prop, value) {
      target[prop] = value;
      return true;
    },
    get(target, prop) {
      return target[prop];
    }
  });

  const alphaFast = 2 / (12 + 1);
  const alphaSlow = 2 / (26 + 1);

  bus.on('trade', (t) => {
    const p = t.price;
    const prevFast = stats.emaFast;
    stats.emaFast = p * alphaFast + prevFast * (1 - alphaFast);
    stats.emaSlow = p * alphaSlow + stats.emaSlow * (1 - alphaSlow);
    stats.volumeWeightedSum += p * t.qty;
    stats.totalVolume += t.qty;
    const diff = p - prevFast;
    stats.volatilityAcc += Math.sqrt(diff * diff);
    stats.eventsProcessed++;
  });

  return stats;
}

// 5. Главный цикл симуляции
function runBenchmark(tickCount) {
  const rng = new PRNG(421337);
  const bus = new EventBus();
  const book = new OrderBook('CRV/USD', bus);
  const stats = createAnalytics(bus);

  // Регулярное выражение для парсинга ленты сообщений
  const msgRegex = /^(ADD|CXL)\|([A-Z0-9_]+)\|(BUY|SELL)\|(\d+)\|(\d+)$/;

  let nextOrderId = 1;
  const activeIds = [];
  let lastSnapshotJson = '';

  const t0 = Date.now();

  for (let i = 0; i < tickCount; i++) {
    let rawMsg = '';
    const actionRoll = rng.next();

    if (actionRoll < 0.72 || activeIds.length < 10) {
      // Генерация новой заявки (72% случаев)
      const side = rng.next() < 0.5 ? 'BUY' : 'SELL';
      const spreadOffset = rng.nextInt(-15, 15);
      const price = Math.max(100, book.lastTradePrice + spreadOffset);
      const qty = rng.nextInt(1, 250);
      const id = 'ORD_' + (nextOrderId++);
      activeIds.push(id);
      rawMsg = `ADD|${id}|${side}|${price}|${qty}`;
    } else {
      // Генерация отмены существующей заявки (28% случаев)
      const idx = rng.nextInt(0, activeIds.length - 1);
      const id = activeIds[idx];
      // Удаляем из списка кандидатов swap-ом
      activeIds[idx] = activeIds[activeIds.length - 1];
      activeIds.pop();
      rawMsg = `CXL|${id}|BUY|0|0`;
    }

    // Парсинг строки тика
    const m = msgRegex.exec(rawMsg);
    if (!m) {
      throw new Error('Failed to parse message: ' + rawMsg);
    }

    const cmd = m[1];
    const ordId = m[2];
    if (cmd === 'ADD') {
      const side = m[3];
      const price = parseInt(m[4], 10);
      const qty = parseInt(m[5], 10);
      book.addOrder(ordId, side, price, qty, i);
    } else {
      book.cancelOrder(ordId);
    }

    // Периодическая сериализация снапшота (нагрузка на JSON и GC)
    if ((i & 1023) === 1023) {
      const vwap = stats.totalVolume > 0
        ? (stats.volumeWeightedSum / stats.totalVolume).toFixed(2)
        : '0.00';
      lastSnapshotJson = JSON.stringify({
        tick: i,
        symbol: book.symbol,
        bestBid: book.getBestBid(),
        bestAsk: book.getBestAsk(),
        trades: book.tradeCount,
        vwap,
        emaFast: Number(stats.emaFast.toFixed(2)),
        emaSlow: Number(stats.emaSlow.toFixed(2))
      });
    }
  }

  const elapsedMs = Date.now() - t0;

  // 6. Строгая проверка бухгалтерского баланса (инвариант объёмов)
  const remainingQty = book.getRemainingQty();
  const accountedQty = book.totalMatchedQty + book.totalCanceledQty + remainingQty;

  if (book.totalAddedQty !== accountedQty) {
    throw new Error(
      `INVARIANT BROKEN! Added=${book.totalAddedQty}, Accounted=${accountedQty}`
    );
  }

  const ticksPerSec = elapsedMs > 0 ? Math.round((tickCount / elapsedMs) * 1000) : 0;

  out('=== CorvusJS OrderBook Stress Benchmark ===');
  out(`Ticks processed : ${tickCount}`);
  out(`Elapsed time    : ${elapsedMs} ms`);
  out(`Throughput      : ${ticksPerSec} ticks/sec`);
  out(`Trades executed : ${book.tradeCount}`);
  out(`Added volume    : ${book.totalAddedQty.toString()}`);
  out(`Matched volume  : ${book.totalMatchedQty.toString()}`);
  out(`Canceled volume : ${book.totalCanceledQty.toString()}`);
  out(`Remaining volume: ${remainingQty.toString()}`);
  out(`Last snapshot   : ${lastSnapshotJson}`);
}

// Запуск на 50 000 тиков (оптимально для замера без таймаута)
runBenchmark(50000);

