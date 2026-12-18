var closed = 0;
var iterable = {};
iterable[Symbol.iterator] = function () {
  var n = 0;
  return {
    next: function () { n++; return { value: [], done: n > 10 }; },
    return: function () { closed++; return {}; }
  };
};

var originalSet = Map.prototype.set;
var mapResult = "no-throw";
try {
  Map.prototype.set = function () { throw new Error("map-stop"); };
  try { new Map(iterable); } catch (e) { mapResult = e.message; }
} finally {
  Map.prototype.set = originalSet;
}
print("map", mapResult, closed);

closed = 0;
var originalAdd = Set.prototype.add;
var setResult = "no-throw";
try {
  Set.prototype.add = function () { throw new Error("set-stop"); };
  try { new Set(iterable); } catch (e) { setResult = e.message; }
} finally {
  Set.prototype.add = originalAdd;
}
print("set", setResult, closed);

closed = 0;
var originalResolve = Promise.resolve;
try {
  Promise.resolve = function () { throw new Error("resolve-stop"); };
  Promise.all(iterable);
} finally {
  Promise.resolve = originalResolve;
}
print("all", closed);

closed = 0;
try {
  Promise.resolve = function () { throw new Error("resolve-stop"); };
  Promise.race(iterable);
} finally {
  Promise.resolve = originalResolve;
}
print("race", closed);

try {
  Object.setPrototypeOf(Object.prototype, Array.prototype);
  print("cycle no-throw");
} catch (e) {
  print("cycle", e instanceof TypeError);
}
