print("pow", 2 ** 10, 2 ** 3 ** 2, (2 ** 3) ** 2);
var x = 3;
x **= 2;
print("powassign", x);
print("arrincl", [1, 2, 3].includes(2), [1, 2, 3].includes(4));
print("find", [1, 2, 3].find(function (v) { return v > 1; }),
  [1, 2, 3].findIndex(function (v) { return v > 1; }));
print("fill", [1, 2, 3].fill(0, 1).join(","));
print("copywithin", [1, 2, 3, 4].copyWithin(0, 2).join(","));
var ks = [];
for (var k of [10, 20].keys()) ks.push(k);
print("keys", ks.join(","));
var es = [];
for (var e of [10, 20].entries()) es.push(e[0] + ":" + e[1]);
print("entries", es.join(","));
print("from", Array.from("ab").join(","),
  Array.from([1, 2], function (v) { return v * 2; }).join(","));
print("of", Array.of(1, 2, 3).join(","), Array.of().length);
print("values", JSON.stringify(Object.values({ a: 1, b: 2 })));
print("entriesobj", JSON.stringify(Object.entries({ a: 1 })));
var desc = Object.getOwnPropertyDescriptors({ a: 1 });
print("descs", desc.a.value, desc.a.writable, desc.a.enumerable,
  desc.a.configurable);
var o = Object.assign({ a: 1 }, { b: 2 });
print("assign", o.a, o.b);
print("is", Object.is(NaN, NaN), Object.is(0, -0), Object.is(1, 1));
var p = { x: 1 };
Object.setPrototypeOf(p, { y: 2 });
print("setproto", p.y);
var s = Symbol("k");
var q = {};
q[s] = 7;
print("symbolkey", q[s], Object.getOwnPropertySymbols(q)[0] === s);
var sym = Symbol.for("shared");
print("symbolfor", Symbol.keyFor(sym), Symbol.for("shared") === sym);
var tag = {};
tag[Symbol.toStringTag] = "Custom";
print("tostrtag", Object.prototype.toString.call(tag));
function T() {}
Object.defineProperty(T, Symbol.hasInstance, {
  value: function (v) { return v === 42; }
});
print("hasinstance", 42 instanceof T, 41 instanceof T);
var prim = {};
prim[Symbol.toPrimitive] = function (hint) {
  return hint === "string" ? "S" : 1;
};
print("toprimitive", String(prim), +prim);
var r = /a/y;
r.lastIndex = 1;
print("sticky", r.test("ba"), r.lastIndex);
r.lastIndex = 0;
print("stickyfail", r.test("ba"), r.lastIndex);
print("flags", /a/gy.flags, /a/g.sticky);
var ro = { a: 1 };
print("reflect", Reflect.get(ro, "a"), Reflect.set(ro, "a", 2), ro.a,
  Reflect.has(ro, "a"));
print("reflectkeys", Reflect.ownKeys(ro).join(","));
print("reflectproto", Reflect.getPrototypeOf([]) === Array.prototype);
print("reflectapply", Reflect.apply(Math.max, null, [1, 5, 3]));
function C(v) { this.v = v; }
print("reflectconstruct", Reflect.construct(C, [9]).v);
