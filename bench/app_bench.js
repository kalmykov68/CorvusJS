/*
 * Application-level ES5.1 benchmark.
 *
 * Один "тик" имитирует небольшое приложение: портфельный расчёт с
 * несколькими сценариями, формулами, циклами, ветвлениями и вызовами
 * функций с разным количеством/типами параметров. Вывод:
 * "BENCH application <ticks/sec>".
 */
(function () {
  var emit;
  if (typeof console === 'object' && console !== null &&
      typeof console.log === 'function') {
    emit = function (s) { console.log(s); };
  } else if (typeof print === 'function') {
    emit = print;
  } else {
    throw new Error('no console.log or print output function');
  }

  var sink = 0;
  var DURATION_MS = 300;
  var seed = 1234567;

  function bench(name, batch, batchSize) {
    var best = 0;
    var run;
    var ops;
    var t0;
    var elapsed;
    var rate;

    for (run = 0; run < 3; run++) {
      ops = 0;
      t0 = Date.now();
      while (Date.now() - t0 < DURATION_MS) {
        sink = (sink + batch(batchSize)) | 0;
        ops += batchSize;
      }
      elapsed = Date.now() - t0;
      if (elapsed < 1) {
        elapsed = 1;
      }
      rate = ops * 1000 / elapsed;
      if (rate > best) {
        best = rate;
      }
    }
    emit('BENCH ' + name + ' ' + best.toFixed(1));
  }

  function hash01(x, y) {
    var v = Math.sin(x * 12.9898 + y * 78.233 + seed * 0.0001) * 43758.5453;
    return v - Math.floor(v);
  }

  function clamp(x, min, max) {
    if (x < min) {
      return min;
    }
    if (x > max) {
      return max;
    }
    return x;
  }

  function mix(a, b, t) {
    return a + (b - a) * t;
  }

  function smoothstep(edge0, edge1, x) {
    var t = clamp((x - edge0) / (edge1 - edge0), 0, 1);
    return t * t * (3 - 2 * t);
  }

  function makeAsset(id, symbol, sector, weight, price, volatility) {
    return {
      id: id,
      symbol: symbol,
      sector: sector,
      weight: weight,
      price: price,
      volatility: volatility,
      history: []
    };
  }

  var assets = [];
  var sectors = ['tech', 'energy', 'health', 'finance'];
  var i;
  var j;
  var sector;
  for (i = 0; i < 12; i++) {
    sector = sectors[i & 3];
    assets[i] = makeAsset(
      i,
      'AST' + i,
      sector,
      0.03 + hash01(i, 1.7) * 0.07,
      35 + hash01(i, 3.1) * 140,
      0.08 + hash01(i, 7.9) * 0.22
    );
  }

  var market = {
    rate: 0.031,
    inflation: 0.021,
    shock: 0,
    day: 0
  };

  function assetReturn(asset, scenario, shock, rate) {
    var momentum = (asset.price - 100) / 100 * 0.12;
    var cycle = Math.sin((scenario + asset.id) * 0.37) * asset.volatility;
    var noise = (hash01(asset.id + 0.11, scenario + 3.7) - 0.5) *
      asset.volatility;
    var macro = rate * 1.75 - market.inflation * 1.2 + shock;
    var raw = momentum + cycle * 0.65 + noise + macro;

    if (asset.sector === 'tech') {
      raw += 0.006;
    } else if (asset.sector === 'energy') {
      raw -= 0.005;
    } else if (asset.sector === 'health') {
      raw += smoothstep(-0.05, 0.05, raw) * 0.003;
    }

    if (asset.volatility > 0.25 && raw > 0) {
      raw *= 0.85;
    }
    return clamp(raw, -0.22, 0.22);
  }

  function updatePrice(asset, ret, day) {
    var reversion = (100 - asset.price) * 0.035;
    asset.price = clamp(asset.price + reversion + asset.price * ret, 5, 500);
    asset.history[day & 31] = asset.price;
    return asset.price;
  }

  function weightedBlend(values, weights, bias) {
    var total = 0;
    var norm = 0;
    var k;
    for (k = 0; k < values.length; k++) {
      total += values[k] * weights[k];
      norm += weights[k];
    }
    return norm > 0 ? total / norm + bias : bias;
  }

  function portfolioValue(list, multiplier) {
    var value = 0;
    var k;
    for (k = 0; k < list.length; k++) {
      value += list[k].price * list[k].weight;
      if (list[k].sector === 'finance') {
        value += 0.5;
      }
    }
    return value * multiplier;
  }

  function riskScore(list, shock, rate) {
    var score = 0;
    var k;
    var asset;
    var delta;
    for (k = 0; k < list.length; k++) {
      asset = list[k];
      delta = asset.volatility + shock * 0.5 - rate;
      score += delta * delta;
      if (asset.sector === 'energy') {
        score += 0.015;
      } else if (asset.sector === 'tech') {
        score += 0.007;
      }
    }
    return Math.sqrt(score);
  }

  function formatLabel(name, count, active) {
    return (active ? 'A:' : 'I:') + name + ':' + count;
  }

  function scenarioRun(scenario, steps) {
    var total = 0;
    var localShock = (hash01(scenario + 0.5, 2.5) - 0.5) * 0.09;
    var day;
    var k;
    var asset;
    var ret;
    for (day = 0; day < steps; day++) {
      market.shock = localShock * Math.cos((day + scenario) * 0.11);
      for (k = 0; k < assets.length; k++) {
        asset = assets[k];
        ret = assetReturn(asset, scenario + day, market.shock, market.rate);
        updatePrice(asset, ret, day);
        if ((k & 3) === 0) {
          total += asset.price * asset.weight;
        } else {
          total -= ret * asset.weight;
        }
        if ((day & 3) === 2) {
          total += smoothstep(-0.2, 0.2, ret) * 0.5;
        }
        if (ret > 0.12 && asset.volatility < 0.2) {
          total += mix(ret, asset.volatility, 0.25);
        }
      }
    }
    return total;
  }

  function runApplication() {
    var total = 0;
    var scenario;
    var values = [];
    var weights = [];
    var blend;
    var risk;
    var value;
    var label;
    for (scenario = 0; scenario < 8; scenario++) {
      total += scenarioRun(scenario, 12);
    }
    for (j = 0; j < assets.length; j++) {
      values[j] = assetReturn(assets[j], j, market.shock, market.rate);
      weights[j] = assets[j].weight;
      market.day++;
    }
    blend = weightedBlend(values, weights, 0.01);
    risk = riskScore(assets, market.shock, market.rate);
    value = portfolioValue(assets, 1.0);
    label = formatLabel('portfolio', assets.length, total > value);
    if (label.length > 0) {
      total += label.length * 0.0001;
    }
    return total + blend + risk * 0.25 + value * 0.01;
  }

  function applicationBatch(n) {
    var s = 0;
    var k;
    for (k = 0; k < n; k++) {
      s = (s + Math.floor(runApplication())) | 0;
    }
    return s;
  }

  bench('application', applicationBatch, 1);
  emit('CHECK ' + sink);
})();
