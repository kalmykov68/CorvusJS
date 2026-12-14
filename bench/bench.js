/*
 * Кросс-движковый ES5.1 benchmark.
 *
 * Каждый benchmark выполняется примерно 250 мс; внутри процесса берётся
 * лучший из трёх замеров. Вывод: "BENCH <name> <ops/sec>". Runner запускает
 * процесс несколько раз и считает median. Набор намеренно простой и не
 * использует ES6-синтаксис, чтобы один и тот же файл исполнялся JScript,
 * QuickJS, Duktape, JerryScript и Node.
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
  var DURATION_MS = 250;

  function bench(name, batch, batchSize) {
    var best = 0;
    var r;
    var ops;
    var t0;
    var elapsed;
    var rate;

    for (r = 0; r < 3; r++) {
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

  function loopBatch(n) {
    var s = 0;
    var i;
    for (i = 0; i < n; i++) {
      s = (s + (i & 7)) | 0;
    }
    return s;
  }

  function add(a, b) {
    return (a + b) | 0;
  }

  function callBatch(n) {
    var s = 0;
    var i;
    for (i = 0; i < n; i++) {
      s = add(s, i);
    }
    return s;
  }

  function bindingTarget() {
    var a0 = 1, a1 = 2, a2 = 3, a3 = 4;
    var a4 = 5, a5 = 6, a6 = 7, a7 = 8;
    var a8 = 9, a9 = 10, a10 = 11, a11 = 12;
    var a12 = 13, a13 = 14, a14 = 15, a15 = 16;
    var a16 = 17, a17 = 18, a18 = 19, a19 = 20;
    var a20 = 21, a21 = 22, a22 = 23, a23 = 24;
    var a24 = 25, a25 = 26, a26 = 27, a27 = 28;
    var a28 = 29, a29 = 30, a30 = 31, a31 = 32;
    return a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7 +
      a8 + a9 + a10 + a11 + a12 + a13 + a14 + a15 +
      a16 + a17 + a18 + a19 + a20 + a21 + a22 + a23 +
      a24 + a25 + a26 + a27 + a28 + a29 + a30 + a31;
  }

  function bindingBatch(n) {
    var s = 0;
    var i;
    for (i = 0; i < n; i++) {
      s = (s + bindingTarget()) | 0;
    }
    return s;
  }

  var propertyObject = {};
  var propertyKeys = [];
  var propertyArray = new Array(2048);
  var i;
  for (i = 0; i < 64; i++) {
    propertyKeys[i] = 'p' + i;
    propertyObject[propertyKeys[i]] = i;
  }
  for (i = 0; i < 2048; i++) {
    propertyArray[i] = i;
  }

  function propertyBatch(n) {
    var s = 0;
    var i;
    for (i = 0; i < n; i++) {
      s = (s + propertyObject[propertyKeys[i & 63]]) | 0;
      propertyObject[propertyKeys[i & 63]] = s & 1023;
    }
    return s;
  }

  function arrayBatch(n) {
    var s = 0;
    var i;
    for (i = 0; i < n; i++) {
      s = (s + propertyArray[i & 2047]) | 0;
      propertyArray[i & 2047] = s & 2047;
    }
    return s;
  }

  var email = /^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/i;

  function regexpBatch(n) {
    var s = 0;
    var i;
    for (i = 0; i < n; i++) {
      if (email.test('user' + (i & 255) + '@example.com')) {
        s++;
      }
    }
    return s;
  }

  bench('loop', loopBatch, 4096);
  bench('call', callBatch, 4096);
  bench('bindings', bindingBatch, 512);
  bench('property', propertyBatch, 2048);
  bench('array', arrayBatch, 2048);
  bench('regexp', regexpBatch, 512);
  emit('CHECK ' + sink);
})();
