print("incl", [1, 2, 3].includes(2), [1, 2, 3].includes(4),
  [NaN].includes(NaN), [0].includes(-0), [1, 2, 3].includes(1, -2),
  [1, 2, 3].includes(3, -1), [1, 2, 3].includes(1, 3));
print("find", [1, 2, 3].find(function (v) { return v > 5; }),
  [1, 2, 3].findIndex(function (v) { return v > 5; }),
  [, 2].findIndex(function (v) { return v === undefined; }));
var ctx = { min: 2 };
print("findthis", [1, 2, 3].find(function (v) { return v >= this.min; }, ctx));
print("fill1", [1, 2, 3].fill(0).join(","),
  [1, 2, 3].fill(0, 1).join(","),
  [1, 2, 3].fill(0, -2).join(","),
  [1, 2, 3].fill(0, 0, -1).join(","),
  [1, 2, 3].fill(9, 5).join(","));
print("copy", [1, 2, 3, 4].copyWithin(0, 2).join(","),
  [1, 2, 3, 4].copyWithin(1, -2).join(","),
  [1, 2, 3, 4].copyWithin(-2, 0, 2).join(","),
  [1, 2, 3, 4].copyWithin(0, 1, 3).join(","));
print("from", Array.from({ length: 3, 0: "a", 2: "c" }).join(","),
  Array.from({ length: 2 }, function (v, i) { return i + 1; }).join(","),
  Array.from("😀").length, Array.from("😀")[0]);
print("fromthis", Array.from([1], function (v) { return v + this.n; },
  { n: 4 }).join(","));
print("of", Array.of().length, Array.of(1).join(","),
  Array.of(1, 2, 3).join(","));
try { Array.from(null); print("from-null no"); }
catch (e) { print("from-null", e instanceof TypeError); }
try { Array.from([1], 5); print("from-map no"); }
catch (e) { print("from-map", e instanceof TypeError); }
var it = [10, 20].values();
print("iter1", it.next().value, it.next().value, it.next().done);
var it2 = [10, 20].keys();
print("iter2", it2.next().value, it2.next().value, it2.next().done);
var it3 = [10].entries();
var e1 = it3.next().value;
print("iter3", e1[0], e1[1], it3.next().done);
var it4 = [1].values();
var next4 = it4.next;
print("iter4", next4.call(it4).value);
var vals = [1].values();
print("itersym", vals[Symbol.iterator]() === vals);
