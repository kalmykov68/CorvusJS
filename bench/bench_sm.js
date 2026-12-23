/*
 * ES5.1 benchmark for the S/M debt-closure hot paths:
 * inherited/own property IC, method lookup, slot calls, number compare+jump.
 * Output format: "BENCH <name> <ops/sec>".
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
    var r, ops, t0, elapsed, rate;
    for (r = 0; r < 3; r++) {
      ops = 0;
      t0 = Date.now();
      while (Date.now() - t0 < DURATION_MS) {
        sink = (sink + batch(batchSize)) | 0;
        ops += batchSize;
      }
      elapsed = Date.now() - t0;
      if (elapsed < 1) elapsed = 1;
      rate = ops * 1000 / elapsed;
      if (rate > best) best = rate;
    }
    emit('BENCH ' + name + ' ' + best.toFixed(1));
  }

  var proto = { inherited: 7 };
  var protoObj = Object.create(proto);
  protoObj.own = 3;
  function protoBatch(n) {
    var s = 0, i;
    for (i = 0; i < n; i++) s = (s + protoObj.inherited + protoObj.own) | 0;
    return s;
  }

  function ownBatch(n) {
    var o = {a: 1, b: 2, c: 3, d: 4};
    var s = 0, i;
    for (i = 0; i < n; i++) {
      s = (s + o.a + o.b + o.c + o.d) | 0;
      o.a = (o.a + 1) | 0;
    }
    return s;
  }

  var methodObj = {
    value: 5,
    add: function (x) { return (this.value + x) | 0; }
  };
  function methodBatch(n) {
    var s = 0, i;
    for (i = 0; i < n; i++) s = (s + methodObj.add(i)) | 0;
    return s;
  }

  function slotAdd(a, b, c) {
    var t = (a + b) | 0;
    return (t + c) | 0;
  }
  function callBatch(n) {
    var s = 0, i;
    for (i = 0; i < n; i++) s = slotAdd(s, i, 3);
    return s;
  }

  function numberBatch(n) {
    var s = 0, i;
    for (i = 0; i < n; i++) {
      if (i < 500) s = (s + i) | 0;
      if (i === 511) s = (s + 1) | 0;
    }
    return s;
  }

  bench('inherited_prop', protoBatch, 1000);
  bench('own_prop', ownBatch, 1000);
  bench('method_call', methodBatch, 1000);
  bench('slot_call', callBatch, 1000);
  bench('number_branch', numberBatch, 1000);
  if (sink === 123456789) emit('BENCH unreachable 0');
})();
