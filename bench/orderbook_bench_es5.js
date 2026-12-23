'use strict';

var out = typeof print === 'function' ? print : console.log;

// 1. Детерминированный генератор псевдослучайных чисел (LCG)
function PRNG(seed) {
  this.state = seed >>> 0;
}
PRNG.prototype.next = function () {
  var a = 1664525;
  var c = 1013904223;
  // Эмуляция 32-битного умножения без Math.imul (для совместимости с ES5)
  var ah = (a >>> 16) & 0xffff;
  var al = a & 0xffff;
  var bh = (this.state >>> 16) & 0xffff;
  var bl = this.state & 0xffff;
  var mul = ((al * bl) + (((ah * bl + al * bh) << 16) >>> 0)) >>> 0;
  this.state = (mul + c) >>> 0;
  return this.state / 4294967296;
};
PRNG.prototype.nextInt = function (min, max) {
  return min + Math.floor(this.next() * (max - min + 1));
};

// 2. Шина событий
function EventBus() {
  this.listeners = {};
}
EventBus.prototype.on = function (event, fn) {
  if (!this.listeners[event]) {
    this.listeners[event] = [];
  }
  this.listeners[event].push(fn);
};
EventBus.prototype.emit = function (event, payload) {
  var list = this.listeners[event];
  if (!list) return;
  for (var i = 0; i < list.length; i++) {
    list[i](payload);
  }
};

// 3. Биржевой стакан (Price-Time Priority / FIFO)
function OrderBook(symbol, bus) {
  this.symbol = symbol;
  this.bus = bus;
  // Ценовые уровни: Object<priceStr, Array<Order>> и массив активных цен
  this.bids = {};
  this.asks = {};
  this.bidPrices = [];
  this.askPrices = [];
  // Быстрый поиск ордера для отмены: Object<orderId, Order>
  this.orders = {};

  // Учёт объёмов в целых числах (в Double безопасно до 9 * 10^15)
  this.totalAddedQty = 0;
  this.totalMatchedQty = 0;
  this.totalCanceledQty = 0;
  this.tradeCount = 0;
  this.lastTradePrice = 10000;
}

OrderBook.prototype.getBestBid = function () {
  var best = -1;
  for (var i = 0; i < this.bidPrices.length; i++) {
    if (this.bidPrices[i] > best) best = this.bidPrices[i];
  }
  return best;
};

OrderBook.prototype.getBestAsk = function () {
  var best = 2147483647;
  for (var i = 0; i < this.askPrices.length; i++) {
    if (this.askPrices[i] < best) best = this.askPrices[i];
  }
  return best === 2147483647 ? -1 : best;
};

OrderBook.prototype.removePrice = function (pricesArr, price) {
  for (var i = 0; i < pricesArr.length; i++) {
    if (pricesArr[i] === price) {
      pricesArr[i] = pricesArr[pricesArr.length - 1];
      pricesArr.pop();
      return;
    }
  }
};

OrderBook.prototype.addOrder = function (id, side, price, qty, ts) {
  this.totalAddedQty += qty;

  var order = {
    id: id,
    side: side,
    price: price,
    qty: qty,
    ts: ts,
    active: true
  };

  if (side === 'BUY') {
    this.matchBuy(order);
    if (order.qty > 0) {
      this.insertOrder(this.bids, this.bidPrices, order);
    }
  } else {
    this.matchSell(order);
    if (order.qty > 0) {
      this.insertOrder(this.asks, this.askPrices, order);
    }
  }
};

OrderBook.prototype.insertOrder = function (bookSide, pricesArr, order) {
  var key = String(order.price);
  var level = bookSide[key];
  if (!level) {
    level = [];
    bookSide[key] = level;
    pricesArr.push(order.price);
  }
  level.push(order);
  this.orders[order.id] = order;
};

OrderBook.prototype.matchBuy = function (buyOrder) {
  while (buyOrder.qty > 0) {
    var bestAsk = this.getBestAsk();
    if (bestAsk === -1 || bestAsk > buyOrder.price) break;

    var key = String(bestAsk);
    var level = this.asks[key];
    while (level.length > 0 && buyOrder.qty > 0) {
      var sellOrder = level[0];
      if (!sellOrder.active) {
        level.shift();
        continue;
      }
      var traded = buyOrder.qty < sellOrder.qty ? buyOrder.qty : sellOrder.qty;
      buyOrder.qty -= traded;
      sellOrder.qty -= traded;

      this.totalMatchedQty += traded * 2;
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
        delete this.orders[sellOrder.id];
        level.shift();
      }
    }
    if (level.length === 0) {
      delete this.asks[key];
      this.removePrice(this.askPrices, bestAsk);
    }
  }
};

OrderBook.prototype.matchSell = function (sellOrder) {
  while (sellOrder.qty > 0) {
    var bestBid = this.getBestBid();
    if (bestBid === -1 || bestBid < sellOrder.price) break;

    var key = String(bestBid);
    var level = this.bids[key];
    while (level.length > 0 && sellOrder.qty > 0) {
      var buyOrder = level[0];
      if (!buyOrder.active) {
        level.shift();
        continue;
      }
      var traded = sellOrder.qty < buyOrder.qty ? sellOrder.qty : buyOrder.qty;
      sellOrder.qty -= traded;
      buyOrder.qty -= traded;

      this.totalMatchedQty += traded * 2;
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
        delete this.orders[buyOrder.id];
        level.shift();
      }
    }
    if (level.length === 0) {
      delete this.bids[key];
      this.removePrice(this.bidPrices, bestBid);
    }
  }
};

OrderBook.prototype.cancelOrder = function (id) {
  var order = this.orders[id];
  if (!order || !order.active) return false;
  order.active = false;
  this.totalCanceledQty += order.qty;
  order.qty = 0;
  delete this.orders[id];
  return true;
};

OrderBook.prototype.getRemainingQty = function () {
  var rem = 0;
  for (var id in this.orders) {
    if (this.orders.hasOwnProperty(id)) {
      var order = this.orders[id];
      if (order && order.active) {
        rem += order.qty;
      }
    }
  }
  return rem;
};

// 4. Аналитика и риск-модуль
function createAnalytics(bus) {
  var stats = {
    emaFast: 10000.0,
    emaSlow: 10000.0,
    volumeWeightedSum: 0.0,
    totalVolume: 0.0,
    volatilityAcc: 0.0,
    eventsProcessed: 0
  };

  var alphaFast = 2 / (12 + 1);
  var alphaSlow = 2 / (26 + 1);

  bus.on('trade', function (t) {
    var p = t.price;
    var prevFast = stats.emaFast;
    stats.emaFast = p * alphaFast + prevFast * (1 - alphaFast);
    stats.emaSlow = p * alphaSlow + stats.emaSlow * (1 - alphaSlow);
    stats.volumeWeightedSum += p * t.qty;
    stats.totalVolume += t.qty;
    var diff = p - prevFast;
    stats.volatilityAcc += Math.sqrt(diff * diff);
    stats.eventsProcessed++;
  });

  return stats;
}

// 5. Главный цикл симуляции
function runBenchmark(tickCount) {
  var rng = new PRNG(421337);
  var bus = new EventBus();
  var book = new OrderBook('CRV/USD', bus);
  var stats = createAnalytics(bus);

  var msgRegex = /^(ADD|CXL)\|([A-Z0-9_]+)\|(BUY|SELL)\|(\d+)\|(\d+)$/;

  var nextOrderId = 1;
  var activeIds = [];
  var lastSnapshotJson = '';

  var t0 = Date.now();

  for (var i = 0; i < tickCount; i++) {
    var rawMsg = '';
    var actionRoll = rng.next();

    if (actionRoll < 0.72 || activeIds.length < 10) {
      var side = rng.next() < 0.5 ? 'BUY' : 'SELL';
      var spreadOffset = rng.nextInt(-15, 15);
      var price = book.lastTradePrice + spreadOffset;
      if (price < 100) price = 100;
      var qty = rng.nextInt(1, 250);
      var id = 'ORD_' + (nextOrderId++);
      activeIds.push(id);
      rawMsg = 'ADD|' + id + '|' + side + '|' + price + '|' + qty;
    } else {
      var idx = rng.nextInt(0, activeIds.length - 1);
      var cancelId = activeIds[idx];
      activeIds[idx] = activeIds[activeIds.length - 1];
      activeIds.pop();
      rawMsg = 'CXL|' + cancelId + '|BUY|0|0';
    }

    var m = msgRegex.exec(rawMsg);
    if (!m) {
      throw new Error('Failed to parse message: ' + rawMsg);
    }

    var cmd = m[1];
    var ordId = m[2];
    if (cmd === 'ADD') {
      var ordSide = m[3];
      var ordPrice = parseInt(m[4], 10);
      var ordQty = parseInt(m[5], 10);
      book.addOrder(ordId, ordSide, ordPrice, ordQty, i);
    } else {
      book.cancelOrder(ordId);
    }

    if ((i & 1023) === 1023) {
      var vwap = stats.totalVolume > 0
        ? (stats.volumeWeightedSum / stats.totalVolume).toFixed(2)
        : '0.00';
      lastSnapshotJson = JSON.stringify({
        tick: i,
        symbol: book.symbol,
        bestBid: book.getBestBid(),
        bestAsk: book.getBestAsk(),
        trades: book.tradeCount,
        vwap: vwap,
        emaFast: Number(stats.emaFast.toFixed(2)),
        emaSlow: Number(stats.emaSlow.toFixed(2))
      });
    }
  }

  var elapsedMs = Date.now() - t0;

  // 6. Проверка инвариантов
  var remainingQty = book.getRemainingQty();
  var accountedQty = book.totalMatchedQty + book.totalCanceledQty + remainingQty;

  if (book.totalAddedQty !== accountedQty) {
    throw new Error(
      'INVARIANT BROKEN! Added=' + book.totalAddedQty + ', Accounted=' + accountedQty
    );
  }

  var ticksPerSec = elapsedMs > 0 ? Math.round((tickCount / elapsedMs) * 1000) : 0;

  out('=== OrderBook ES5 Stress Benchmark ===');
  out('Ticks processed : ' + tickCount);
  out('Elapsed time    : ' + elapsedMs + ' ms');
  out('Throughput      : ' + ticksPerSec + ' ticks/sec');
  out('Trades executed : ' + book.tradeCount);
  out('Added volume    : ' + book.totalAddedQty);
  out('Matched volume  : ' + book.totalMatchedQty);
  out('Canceled volume : ' + book.totalCanceledQty);
  out('Remaining volume: ' + remainingQty);
  out('Last snapshot   : ' + lastSnapshotJson);
}

runBenchmark(50000);


