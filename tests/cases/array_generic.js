var o = { 0: 'a', 1: 'b', length: 2 };
print(Array.prototype.join.call(o, '-'));
var r = [];
Array.prototype.forEach.call(o, function (v, i) { r.push(v + i); });
print(r.join(','));
print(Array.prototype.map.call(o, function (v) { return v.toUpperCase(); }).join(','));
print(Array.prototype.filter.call({ 0: 0, 1: 1, 2: 2, length: 3 },
  function (v) { return v > 0; }).join(','));
print(Array.prototype.every.call(o, function (v) { return typeof v === 'string'; }));
print(Array.prototype.some.call({ 0: 0, length: 1 },
  function (v) { return v === 0; }));
print(Array.prototype.reduce.call(o, function (a, b) { return a + b; }));
print(Array.prototype.indexOf.call(o, 'b'),
  Array.prototype.lastIndexOf.call(o, 'a'));

var h = { 0: 'x', 2: 'z', length: 3 };
var seen = [];
Array.prototype.forEach.call(h, function (v, i) { seen.push(i); });
print(seen.join(','), Array.prototype.indexOf.call(h, undefined));
print(Array.prototype.reduce.call(h, function (a, b) { return a + b; }, '!'));

print(Array.prototype.push.call(o, 'c'), o.length, o[2]);
print(Array.prototype.pop.call(o), o.length);
print(Array.prototype.slice.call(h).length,
  (1 in Array.prototype.slice.call(h)));

var m = { 0: 'a', 1: 'b', 2: 'c', length: 3 };
Array.prototype.reverse.call(m);
print(m[0] + m[1] + m[2]);
print(Array.prototype.shift.call(m));
print(m[0] + m[1] + m.length);
print(Array.prototype.unshift.call(m, 'x', 'y'));
print(m[0] + m[1] + m[2] + m[3]);

var sp = { 0: 'a', 1: 'b', 2: 'c', length: 3 };
print(Array.prototype.splice.call(sp, 1, 1, 'X', 'Y').join(','));
print(sp[0] + sp[1] + sp[2] + sp[3] + sp.length);

var s = { 0: 'b', 2: 'a', length: 3 };
Array.prototype.sort.call(s);
print(s[0] + s[1] + s[2] + s.length);
