Promise.resolve(1).then(function (v) { print("then", v); });
Promise.reject("e").catch(function (r) { print("catch", r); });
new Promise(function (resolve) { resolve(3); }).then(function (v) {
  print("ctor", v);
});
queueMicrotask(function () { print("micro"); });
Promise.all([Promise.resolve(1), 2, new Promise(function (r) { r(3); })])
  .then(function (v) { print("all", v.join(",")); });
Promise.race([Promise.resolve(2)]).then(function (v) { print("race", v); });
Promise.resolve(1).then(function (v) { return v + 1; }).then(function (v) {
  print("chain", v);
});
Promise.all([]).then(function (v) { print("empty", v.length); });
Promise.resolve(5).then(function (v) { throw "thrown"; }).catch(function (e) {
  print("recovered", e);
});
