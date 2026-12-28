// Iterator/AsyncIterator are abstract but constructible (subclassable)
// constructors: classes can extend them, direct call/new throws TypeError,
// and helper methods continue to work.

class X extends Iterator {
  next() { return { done: true }; }
}
class Y extends AsyncIterator {}
class Z extends Iterator {
  constructor(value) {
    super();
    this.value = value;
  }
}

var x = new X();
var y = new Y();
var z = new Z(42);

print("subclass", x instanceof X, x instanceof Iterator, x.next().done);
print("super", z instanceof Z, z instanceof Iterator, z.value);
print("async-subclass", y instanceof Y, y instanceof AsyncIterator);
print("proto", Object.getPrototypeOf(X) === Iterator,
  Object.getPrototypeOf(Y) === AsyncIterator);

function throwsName(fn) {
  try { fn(); return "no-throw"; }
  catch (e) { return e.name; }
}
print("call", throwsName(function () { Iterator(); }));
print("new", throwsName(function () { new Iterator(); }));
print("async-call", throwsName(function () { AsyncIterator(); }));
print("async-new", throwsName(function () { new AsyncIterator(); }));

var out = [];
var it = [1, 2, 3, 4].values().map(function (v) { return v * 2; })
  .filter(function (v) { return v > 2; }).take(2);
for (var v of it) out.push(v);
print("helpers", out.join(","));
print("drop", [1, 2, 3].values().drop(1).toArray().join(","));
print("subclass-helper", new X().drop(0).next().done);
