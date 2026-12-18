print("is", Object.is(NaN, NaN), Object.is(0, -0), Object.is(-0, -0),
  Object.is("a", "a"), Object.is({}, {}));
var target = { a: 1 };
var sym = Symbol("s");
var src = { b: 2 };
src[sym] = 3;
var r = Object.assign(target, src, null, undefined, { c: 4 });
print("assign", r === target, target.a, target.b, target.c, target[sym]);
try { Object.assign(null, {}); print("assign-null no"); }
catch (e) { print("assign-null", e instanceof TypeError); }
var vals = Object.values({ a: 1, b: 2 });
print("values", vals.join(","));
var ents = Object.entries({ a: 1, b: 2 });
print("entries", ents.length, ents[0][0], ents[0][1], ents[1][0], ents[1][1]);
var symOnly = {};
symOnly[sym] = 1;
symOnly.a = 2;
print("valuesyms", Object.values(symOnly).join(","),
  Object.entries(symOnly).length);
var descs = Object.getOwnPropertyDescriptors({
  get g() { return 1; },
  v: 2
});
print("descs", descs.g.get !== undefined, descs.g.set, descs.v.value,
  descs.v.writable);
var arrDesc = Object.getOwnPropertyDescriptors([1]);
print("descsarr", arrDesc.length.value, arrDesc.length.writable,
  arrDesc["0"].value);
var syms = {};
var s1 = Symbol("a"), s2 = Symbol("b");
syms[s1] = 1; syms[s2] = 2;
print("syms", Object.getOwnPropertySymbols(syms).length,
  Object.getOwnPropertySymbols(syms)[0] === s1,
  Object.getOwnPropertySymbols({}).length);
var symDescObj = {};
symDescObj[s1] = 1;
var symDescs = Object.getOwnPropertyDescriptors(symDescObj);
print("symdescs", symDescs[s1].value, symDescs[s1].writable,
  symDescs[s1].enumerable);
print("setproto-prim", Object.setPrototypeOf(1, {}) === 1);
try { Object.setPrototypeOf(null, {}); print("setproto-null no"); }
catch (e) { print("setproto-null", e instanceof TypeError); }
try { Object.setPrototypeOf({}, 1); print("setproto-bad no"); }
catch (e) { print("setproto-bad", e instanceof TypeError); }
var sy = Symbol("x");
print("symdesc", sy.description, Symbol().description === undefined,
  Symbol("").description === "");
try { Symbol.prototype.toString.call(1); print("symtostr no"); }
catch (e) { print("symtostr", e instanceof TypeError); }
print("symfor", Symbol.for(1) === Symbol.for("1"),
  Symbol.for(undefined) === Symbol.for("undefined"),
  Symbol.keyFor(Symbol.for("k")));
try { Symbol.keyFor(1); print("keyforbad no"); }
catch (e) { print("keyforbad", e instanceof TypeError); }
var prim = {};
prim[Symbol.toPrimitive] = function (hint) { return hint; };
print("hints", String(prim), +prim, prim + "");
var badPrim = {};
badPrim[Symbol.toPrimitive] = function () { return {}; };
try { String(badPrim); print("badprim no"); }
catch (e) { print("badprim", e instanceof TypeError); }
var tagObj = {};
tagObj[Symbol.toStringTag] = 5;
print("tagbad", Object.prototype.toString.call(tagObj));
print("tagnative", Object.prototype.toString.call(Promise.resolve()),
  Object.prototype.toString.call(Symbol("x")));
var ro = { a: 1 };
var recv = { a: 10 };
print("rget", Reflect.get(ro, "a", recv));
print("rset", Reflect.set(ro, "a", 5, recv), ro.a, recv.a);
print("rdesc-missing", Reflect.getOwnPropertyDescriptor(ro, "z"));
print("rdefine", Reflect.defineProperty(ro, "b", { value: 2 }), ro.b);
print("rdel-nonconf", (function () {
  var x = {};
  Object.defineProperty(x, "n", { value: 1, configurable: false });
  return Reflect.deleteProperty(x, "n");
})());
try { Reflect.apply(1, null, []); print("rapply no"); }
catch (e) { print("rapply", e instanceof TypeError); }
function A() {}
function B() {}
var made = Reflect.construct(A, [], B);
print("rconstruct", made instanceof A, made instanceof B);
try { Reflect.construct(A, [], 1); print("rctor no"); }
catch (e) { print("rctor", e instanceof TypeError); }
try { Reflect.isExtensible(1); print("rext no"); }
catch (e) { print("rext", e instanceof TypeError); }
var frozen = Object.freeze({ a: 1 });
print("rfail", Reflect.set(frozen, "a", 2), frozen.a,
  Reflect.defineProperty(frozen, "a", { value: 3, configurable: true }),
  Reflect.defineProperty(frozen, "b", { value: 4 }), frozen.a,
  frozen.b);
function refType(fn) {
  try { fn(); return false; } catch (e) { return e instanceof TypeError; }
}
print("rprim", refType(function () { Reflect.get(1, "a"); }),
  refType(function () { Reflect.set(1, "a", 2); }),
  refType(function () { Reflect.has(1, "a"); }),
  refType(function () { Reflect.ownKeys(1); }),
  refType(function () { Reflect.deleteProperty(1, "a"); }),
  refType(function () { Reflect.defineProperty(1, "a", {}); }),
  refType(function () { Reflect.getOwnPropertyDescriptor(1, "a"); }),
  refType(function () { Reflect.getPrototypeOf(1); }),
  refType(function () { Reflect.setPrototypeOf(1, {}); }),
  refType(function () { Reflect.isExtensible(1); }),
  refType(function () { Reflect.preventExtensions(1); }));
