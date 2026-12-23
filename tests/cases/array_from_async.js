"use strict";
function show(tag, p) {
  return p.then(function (a) { return tag + ':' + a.join(','); },
    function (e) { return tag + ':ERR:' + e.name; });
}
async function* ag() { yield 1; yield Promise.resolve(2); yield 3; }
Promise.all([
  show('sync', Array.fromAsync([1, 2, Promise.resolve(3)])),
  show('map', Array.fromAsync([1, 2, 3], async function (x, i) { return x + i; })),
  show('async', Array.fromAsync(ag())),
  show('like', Array.fromAsync({length: 3, 0: Promise.resolve('a'), 1: 'b', 2: 'c'})),
  show('null', Array.fromAsync(null)),
  show('mapbad', Array.fromAsync([1], 5))
]).then(function (items) {
  for (var i = 0; i < items.length; i++) print(items[i]);
});
print(Array.fromAsync.length, Array.fromAsync.name);
