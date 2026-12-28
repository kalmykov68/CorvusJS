// Iterator helper/consumer argument validation happens before
// GetIteratorDirect, and validation failure closes the underlying iterator
// without reading its `next` property.

function makeClosable(log) {
  return {
    __proto__: Iterator.prototype,
    get next() {
      log.push("get next");
      throw new Error("next must not be read");
    },
    return() {
      log.push("return");
      return {};
    },
  };
}

function result(fn) {
  var log = [];
  var o = makeClosable(log);
  var err = "no-throw";
  try { fn(o); } catch (e) { err = e.name; }
  return log.join("+") + ":" + err;
}

print("map-callback", result(function (o) { o.map(1); }));
print("every-callback", result(function (o) { o.every(); }));
print("filter-callback", result(function (o) { o.filter(null); }));
print("drop-nan", result(function (o) { o.drop(NaN); }));
print("drop-max", result(function (o) { o.drop(9007199254740992); }));
print("drop-negative", result(function (o) { o.drop(-1); }));
print("drop-undefined", result(function (o) { o.drop(); }));
print("take-nan", result(function (o) { o.take(NaN); }));
print("take-max", result(function (o) { o.take(9007199254740992); }));
print("take-negative", result(function (o) { o.take(-1); }));

var effects = [];
Iterator.prototype.take.call({
  get next() {
    effects.push("get next");
    return function () { return { done: true, value: undefined }; };
  },
}, {
  valueOf: function () { effects.push("ToNumber limit"); return 0; },
});
print("order", effects.join(","));

var effects2 = [];
Iterator.prototype.drop.call({
  get next() {
    effects2.push("get next");
    return function () { return { done: true, value: undefined }; };
  },
}, {
  valueOf: function () { effects2.push("ToNumber limit"); return 0; },
});
print("order-drop", effects2.join(","));
