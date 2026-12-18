function* basic() {
  print('basic-start');
  var x = yield 1;
  print('basic-got:' + x);
  yield 2;
  return 3;
}
var it = basic();
print(JSON.stringify(it.next()));
print(JSON.stringify(it.next(10)));
print(JSON.stringify(it.next()));
print(JSON.stringify(it.next()));

function* cleanup() {
  try {
    yield 'a';
    yield 'b';
  } finally {
    print('cleanup-finally');
    yield 'c';
  }
  return 'done';
}
var c = cleanup();
print(JSON.stringify(c.next()));
print(JSON.stringify(c.return(9)));
print(JSON.stringify(c.next()));
print(JSON.stringify(c.next()));

function* inner() {
  yield 1;
  yield 2;
  return 'inner-done';
}
function* outer() {
  var r = yield* inner();
  print('outer-got:' + r);
  yield 3;
}
var o = outer();
print(JSON.stringify(o.next()));
print(JSON.stringify(o.next()));
print(JSON.stringify(o.next()));
print(JSON.stringify(o.next()));

function* catching() {
  try {
    yield 1;
  } catch (e) {
    print('caught:' + e);
    yield 2;
  }
}
var e = catching();
print(JSON.stringify(e.next()));
print(JSON.stringify(e.throw('boom')));
print(JSON.stringify(e.next()));

var closed = false;
var iterable = {};
iterable[Symbol.iterator] = function () {
  var i = 0;
  return {
    next: function () {
      return i < 2 ? { value: i++, done: false } : { value: undefined, done: true };
    },
    return: function () {
      closed = true;
      return { done: true };
    }
  };
};
function* delegating() {
  yield* iterable;
}
var d = delegating();
print(JSON.stringify(d.next()));
print(JSON.stringify(d.return(7)));
print(closed);

var methods = {
  *values() { yield 1; }
};
class Box {
  *values() { yield 2; }
  static *staticValues() { yield 3; }
}
print(methods.values().next().value);
print(new Box().values().next().value);
print(Box.staticValues().next().value);

function* protoTest() {}
var p = protoTest();
print(typeof protoTest.prototype);
print(p[Symbol.iterator]() === p);
print(p instanceof protoTest);
print(Object.prototype.toString.call(p));
try { new protoTest(); } catch (err) { print(err.name); }

var paramLog = '';
function* params(a = (paramLog += 'p', 4)) {
  yield a;
  yield arguments.length;
}
var pa = params();
print(paramLog);
print(pa.next().value);
print(pa.next().value);

var self;
function* reentrant() { self.next(); }
self = reentrant();
try { self.next(); } catch (err) { print(err.name); }

function* beforeStart() { print('never'); }
var bs = beforeStart();
print(JSON.stringify(bs.return(5)));
var bt = beforeStart();
try { bt.throw('early'); } catch (err) { print('early:' + err); }

function* spreadValues() {
  yield 'x';
  yield 'y';
}
print([...spreadValues()].join('-'));
function concat2(a, b) {
  return a + b;
}
print(concat2(...spreadValues()));
