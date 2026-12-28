print("symbol", Symbol("desc").description); 
var sym = Symbol("desc");
print("symbol2", sym.toString(), String(sym), sym.valueOf() === sym);
print("wellknown", typeof Symbol.match, typeof Symbol.replace,
  typeof Symbol.search, typeof Symbol.split, typeof Symbol.species,
  typeof Symbol.isConcatSpreadable, typeof Symbol.unscopables);

print("math", Math.acosh(1), Math.asinh(0), Math.atanh(0), Math.cosh(0),
  Math.sinh(0), Math.tanh(0));
print("math2", Math.acosh(2).toFixed(6), Math.asinh(1).toFixed(6),
  Math.atanh(0.5).toFixed(6));

var ro = { a: 1 };
print("reflect", Reflect.defineProperty(ro, "b",
  { value: 2, writable: true, enumerable: true, configurable: true }), ro.b);
var rd = Reflect.getOwnPropertyDescriptor(ro, "b");
print("reflectdesc", rd.value, rd.writable, rd.enumerable, rd.configurable);
print("reflectext", Reflect.isExtensible(ro), Reflect.preventExtensions(ro),
  Reflect.isExtensible(ro));
print("reflectdel", Reflect.deleteProperty(ro, "b"), Reflect.has(ro, "b"));
var rp = { p: 1 };
print("reflectproto", Reflect.setPrototypeOf(ro, rp),
  Reflect.getPrototypeOf(ro) === rp, ro.p);
var rext = { a: 1 };
print("reflectproto2", Reflect.setPrototypeOf(rext, rp),
  Reflect.getPrototypeOf(rext) === rp, rext.p);

var m = new Map([["a", 1]]);
m.clear();
print("mapclear", m.size);
var wm = new WeakMap([[{ x: 1 }, 2]]);
var ws = new WeakSet([{ y: 1 }]);
print("weakctor", wm.size === undefined, ws.size === undefined);

var closed = 0;
var iterable = {};
iterable[Symbol.iterator] = function () {
  return {
    next: function () { return { value: 1, done: false }; },
    return: function () { closed += 1; return {}; }
  };
};
try {
  Array.from(iterable, function () { throw new Error("map-stop"); });
} catch (e) {
  print("arrayfrom-close", e.message, closed);
}

var mi = new Map([["foo", 0], ["bar", 1]]);
var seen = [];
mi.forEach(function (v, k) {
  if (seen.length === 0) mi.delete("bar");
  seen.push(k);
});
print("mapmut", seen.join(","), mi.size);

var si = new Set([1, 2, 3]);
var sv = [];
si.forEach(function (v) { sv.push(v); if (v === 2) si.delete(1); });
print("setmut", sv.join(","));

var getterObj = { a: "A", get b() { delete this.c; return "B"; }, c: "C" };
print("entriesgetter", Object.entries(getterObj).length);

var ks = [];
for (var k of [10, 20].keys()) ks.push(k);
print("arraykeys", ks.join(","));
print("arrayvalues", [10, 20].values().next().value);
var es = [];
for (var e of [10, 20].entries()) es.push(e[0] + ":" + e[1]);
print("arrayentries", es.join(","));

var ord = {};
ord[Symbol.for("z")] = 1;
ord[2] = 2;
ord.b = 3;
ord[1] = 4;
print("ownkeys", Reflect.ownKeys(ord).map(function (k) {
  return typeof k === "symbol" ? String(k) : k;
}).join(","));
print("arrayownkeys", Reflect.ownKeys([1, 2]).join(","));

try {
  Array.from({ length: 4294967296 });
  print("arrayfrom-limit no-throw");
} catch (e) {
  print("arrayfrom-limit", e instanceof RangeError);
}

try { "a".repeat(-1); print("repeat no-throw"); }
catch (e) { print("repeat", e instanceof RangeError); }
print("strends", "abc".startsWith("b", 1), "abc".endsWith("b", 2),
  "a".codePointAt(-1));
print("numbers", Number.isInteger(Infinity), Number.isInteger(-0),
  Number.isSafeInteger(NaN));

print("symbolkeyfor", Symbol.keyFor(Symbol("local")));

try { eval("-2 ** 2"); print("pow-unary no-throw"); }
catch (e) { print("pow-unary", e instanceof SyntaxError); }
try { eval("0b"); print("binary no-throw"); }
catch (e) { print("binary", e instanceof SyntaxError); }
try { eval("var bad = /a/yy;"); print("regexpy no-throw"); }
catch (e) { print("regexpy-flag", e instanceof SyntaxError); }

var sticky = /a/y;
print("regexpy", "aa".split(sticky).join(","), "aa".match(sticky)[0],
  "aa".replace(/a/gy, "b"), "ba".search(sticky));
sticky.lastIndex = 1;
print("regexpy2", sticky.test("ba"), sticky.lastIndex);

var closureCount = 0;
function bumpClosure() { closureCount += 1; }
bumpClosure();
print("letclosure", closureCount);

print("templatehint", `${ {
  toString: function () { return "T"; },
  valueOf: function () { return 5; }
} }`);
try { `${Symbol("x")}`; print("tempsym no-throw"); }
catch (e) { print("tempsym", e instanceof TypeError); }

Promise.resolve({ then: function (res) { res(7); } }).then(function (v) {
  print("thenable", v);
});
Promise.all([Promise.reject("no")]).catch(function (e) {
  print("allreject", e);
});
Promise.race([Promise.reject("r")]).catch(function (e) {
  print("racereject", e);
});
print("sync-end");
