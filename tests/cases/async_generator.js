var log = '';
async function* basic() {
  log += 'start;';
  yield 1;
  log += 'mid;';
  yield await Promise.resolve(2);
  return 3;
}
var it = basic();
log += 'called;';
it.next().then(function (r) {
  print('n1 ' + JSON.stringify(r));
  print('log ' + log);
  return it.next();
}).then(function (r) {
  print('n2 ' + JSON.stringify(r));
  return it.next();
}).then(function (r) {
  print('n3 ' + JSON.stringify(r));
  return it.next();
}).then(function (r) {
  print('n4 ' + JSON.stringify(r));
});

async function* cleanup() {
  try {
    yield 1;
    yield 2;
  } finally {
    print('finally');
    await 0;
    print('finally2');
  }
  return 4;
}
var c = cleanup();
c.next().then(function (r) {
  print('r1 ' + r.value);
  return c.return(9);
}).then(function (r) {
  print('r2 ' + JSON.stringify(r));
  return c.next();
}).then(function (r) {
  print('r3 ' + JSON.stringify(r));
});

async function* catcher() {
  try {
    yield 1;
  } catch (e) {
    print('caught ' + e);
    yield 2;
  }
  return 5;
}
var t = catcher();
t.next().then(function (r) {
  print('t1 ' + r.value);
  return t.throw('X');
}).then(function (r) {
  print('t2 ' + r.value);
  return t.next();
}).then(function (r) {
  print('t3 ' + JSON.stringify(r));
});

async function* innerAsync() {
  yield 6;
  yield await 7;
  return 'inner';
}
async function* outerAsync() {
  var x = yield* innerAsync();
  print('delegated ' + x);
  yield* [8, 9];
}
var d = outerAsync();
d.next().then(function (r) {
  print('d1 ' + r.value);
  return d.next();
}).then(function (r) {
  print('d2 ' + r.value);
  return d.next();
}).then(function (r) {
  print('d3 ' + r.value);
  return d.next();
}).then(function (r) {
  print('d4 ' + r.value);
  return d.next();
}).then(function (r) {
  print('d5 ' + JSON.stringify(r));
});

var obj = {
  async *values() { yield 10; }
};
class Box {
  async *values() { yield 11; }
  static async *values() { yield 12; }
}
obj.values().next().then(function (r) { print('obj ' + r.value); });
new Box().values().next().then(function (r) { print('box ' + r.value); });
Box.values().next().then(function (r) { print('static ' + r.value); });

async function consume() {
  var out = '';
  for await (var x of basic())
    out += x;
  return out;
}
consume().then(function (v) { print('consume ' + v); });

var AG = Object.getPrototypeOf(async function* () {}).constructor;
print('AG ' + AG.name);
var dynamic = AG('a', 'yield await a; return 13;');
dynamic(14).next().then(function (r) { print('dynamic ' + r.value); });
print('proto ' + (async function* () {}).prototype);
print('tag ' + Object.prototype.toString.call(dynamic(0)));
try { new (async function* () {})(); } catch (e) { print('new ' + e.name); }
print('self ' + (function () {
  var g = basic();
  return g[Symbol.asyncIterator]() === g;
})());

async function* queued() {
  yield 'q1';
  yield 'q2';
}
var q = queued();
var q1 = q.next();
var q2 = q.next();
var q3 = q.next();
Promise.all([q1, q2, q3]).then(function (rs) {
  print('queued ' + rs[0].value + rs[1].value + ':' + rs[2].done);
});

var queueResolve;
async function* queuedAwait() {
  await new Promise(function (r) { queueResolve = r; });
  yield 'w';
}
var w = queuedAwait();
var w1 = w.next();
var w2 = w.return('r');
queueResolve();
Promise.all([w1, w2]).then(function (rs) {
  print('queue ' + rs[0].value + ':' + rs[1].value + ':' + rs[1].done);
});
