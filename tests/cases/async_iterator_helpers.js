(async function () {
  var a = await AsyncIterator.from([1, 2, 3])
    .map(function (x) { return x * 2; }).toArray();
  print("map", a.join(","));
  var b = await AsyncIterator.from([1, 2, 3])
    .filter(function (x) { return x > 1; }).toArray();
  print("filter", b.join(","));
  var c = await AsyncIterator.from([1, 2, 3, 4]).take(2).toArray();
  print("take", c.join(","));
  var d = await AsyncIterator.from([1, 2, 3, 4]).drop(2).toArray();
  print("drop", d.join(","));
  var e = await AsyncIterator.from([1, 2]).flatMap(function (x) {
    return AsyncIterator.from([x, x + 10]);
  }).toArray();
  print("flatMap", e.join(","));

  var s = 0;
  await AsyncIterator.from([1, 2, 3]).forEach(function (x) { s += x; });
  print("forEach", s);
  print("some", await AsyncIterator.from([1, 2, 3]).some(function (x) {
    return x === 2;
  }));
  print("every", await AsyncIterator.from([1, 2, 3]).every(function (x) {
    return x > 0;
  }));
  print("find", await AsyncIterator.from([1, 2, 3]).find(function (x) {
    return x > 1;
  }));
  print("reduce", await AsyncIterator.from([1, 2, 3]).reduce(function (a, b) {
    return a + b;
  }, 0));

  var m = await AsyncIterator.from([1, 2]).map(async function (x) {
    return x + 1;
  }).toArray();
  print("asyncCallback", m.join(","));

  async function* gen() {
    yield 1;
    await Promise.resolve();
    yield 2;
  }
  var g = await gen().map(function (x) { return x + 1; }).toArray();
  print("generator", g.join(","));

  var closed = false;
  async function* closable() {
    try { yield 1; yield 2; } finally { closed = true; }
  }
  for await (var x of closable().take(1)) { print("takeValue", x); }
  print("takeClosed", closed);

  var err = null;
  try {
    await AsyncIterator.from([1]).map(function () { throw "bad"; }).toArray();
  } catch (e) { err = e; }
  print("error", err);
})().catch(function (e) { print("unexpected", e); });
