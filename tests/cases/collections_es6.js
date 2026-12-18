var m = new Map();
m.set("a", 1).set("b", 2);
print("map", m.size, m.get("a"), m.has("b"), m.get("z"));
print("mapdel", m.delete("a"), m.size);
var sum = 0;
m.forEach(function (v, k, c) { sum += v; });
print("mapforeach", sum);
var ks = [];
for (var x of m.keys()) ks.push(x);
print("mapkeys", ks.join(","));
var es = [];
for (var e of m.entries()) es.push(e[0] + ":" + e[1]);
print("mapentries", es.join(","));
var m2 = new Map([["x", 1], ["y", 2]]);
print("mapctor", m2.size, m2.get("y"));
print("mapfrom", Array.from(m2)[0][0]);
var s = new Set([1, 2, 2, 3]);
s.add(4);
print("set", s.size, s.has(4), s.has(5));
var sv = [];
for (var y of s) sv.push(y);
print("setiter", sv.join(","));
var nanset = new Set();
nanset.add(NaN).add(NaN);
print("setnan", nanset.size);
var zset = new Set();
zset.add(0).add(-0);
print("setzero", zset.size);
var key = {};
var wm = new WeakMap();
wm.set(key, 5);
print("weakmap", wm.get(key), wm.has({}), wm.delete(key));
var ws = new WeakSet();
ws.add(key);
print("weakset", ws.has(key), ws.has({}));
try {
  wm.set(1, 2);
  print("weakprim", false);
} catch (e) {
  print("weakprim", true);
}
print("tags", Object.prototype.toString.call(m),
  Object.prototype.toString.call(s));
