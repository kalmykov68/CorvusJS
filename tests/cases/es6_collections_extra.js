var emptyMap = new Map();
var undefMap = new Map(undefined);
var nullMap = new Map(null);
print("mapctor0", emptyMap.size, undefMap.size, nullMap.size);
var mi = new Map([["a", 1], ["b", 2]]);
print("map", mi.size, mi.get("a"), mi.get("z"), mi.has("a"),
  mi.delete("a"), mi.delete("a"), mi.size);
mi.set("c", 3).set("d", 4);
print("mapset", mi.get("c"), mi.get("d"), mi.size);
var order = new Map();
order.set("x", 1).set("y", 2);
order.delete("x");
order.set("x", 3);
print("maporder", Array.from(order.keys()).join(","));
var nanMap = new Map();
nanMap.set(NaN, "n").set(0, "z");
print("mapsvz", nanMap.get(NaN), nanMap.get(-0), nanMap.has(NaN), nanMap.size);
var ctx = { s: 0 };
var thirdOk = true;
mi.forEach(function (v, k, c) { this.s += v; if (c !== mi) thirdOk = false; }, ctx);
print("mapforeach", ctx.s, thirdOk);
var mit = mi.keys();
print("mapkeys", mit.next().value, mit.next().done);
var mvit = mi.values();
print("mapvalues", mvit.next().value);
var meit = mi.entries();
var me = meit.next().value;
print("mapentries", me[0], me[1]);
var mIter = mi.entries();
var mext = mIter.next;
print("mapext", mext.call(mIter).value[0]);
print("mapiter", mi[Symbol.iterator] !== undefined, mi.size);
mi.clear();
print("mapclear", mi.size);
try { new Map([1]); print("mapbad no"); }
catch (e) { print("mapbad", e instanceof TypeError); }
var set = new Set(["a", "b", "a"]);
print("set", set.size, set.has("a"), set.delete("b"), set.delete("b"),
  set.size);
set.add("c").add("d");
print("setadd", set.has("c"), set.size);
var setOrder = new Set([1, 2]);
setOrder.delete(1);
setOrder.add(1);
print("setorder", Array.from(setOrder).join(","));
var setCtx = { s: "" };
set.forEach(function (v, v2, c) { this.s += v; if (v !== v2 || c !== set) this.s += "!"; }, setCtx);
print("setforeach", setCtx.s);
print("setkeys", Array.from(set.keys()).join(","),
  Array.from(set.values()).join(","));
var se = new Set([1, 2]).entries().next().value;
print("setentries", se[0], se[1]);
var sIter = new Set([5]).values();
var sext = sIter.next;
print("setext", sext.call(sIter).value);
set.clear();
print("setclear", set.size);
try { new Set([1, 2]); print("setok", true); } catch (e) { print("setok", false); }
var k1 = {}, k2 = {};
var wm = new WeakMap([[k1, 1]]);
print("weakmap", wm.get(k1), wm.has(k1), wm.has(k2), wm.delete(k1),
  wm.delete(k1), wm.get(k1));
var wm2 = new WeakMap();
var ret = wm2.set(k1, 2);
print("weakmapset", ret === wm2, wm2.get(k1), wm2.size);
var ws = new WeakSet([k1]);
print("weakset", ws.has(k1), ws.has(k2), ws.delete(k1), ws.has(k1),
  ws.size);
var ws2 = new WeakSet();
var wsret = ws2.add(k2);
print("weaksetadd", wsret === ws2, ws2.has(k2));
function badWeak(fn) { try { fn(); return false; } catch (e) { return e instanceof TypeError; } }
print("weakerrors", wm2.get(1), wm2.has(1), wm2.delete(1),
  badWeak(function () { wm2.set(1, 2); }), ws2.has(1),
  badWeak(function () { ws2.add(1); }), ws2.delete(1));
print("tags", Object.prototype.toString.call(new WeakMap()),
  Object.prototype.toString.call(new WeakSet()));
print("weakctorbad", badWeak(function () { new WeakMap([1]); }),
  badWeak(function () { new WeakSet([1]); }));
var symKey = Symbol("wk");
var symOther = Symbol("wk");
var wmSym = new WeakMap();
print("weakmapsymset", wmSym.set(symKey, 1) === wmSym,
  wmSym.get(symKey), wmSym.has(symKey), wmSym.has(symOther));
print("weakmapsymdelete", wmSym.delete(symKey), wmSym.has(symKey));
var wsSym = new WeakSet();
print("weaksetsymadd", wsSym.add(symKey) === wsSym, wsSym.has(symKey),
  wsSym.has(symOther), wsSym.delete(symKey), wsSym.has(symKey));
var wmSymCtor = new WeakMap([[symKey, 3]]);
var wsSymCtor = new WeakSet([symKey]);
print("weakmapsymctor", wmSymCtor.get(symKey), wsSymCtor.has(symKey));
print("weakregistered", badWeak(function () { wm2.set(Symbol.for("r"), 1); }),
  badWeak(function () { ws2.add(Symbol.for("r")); }));
