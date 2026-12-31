function assert(c, m) { if (!c) throw new Error("FAIL " + m); }
assert(typeof other === "object", "other global");
assert(other.Object !== Object, "Object ctor distinct");
assert(other.Object.prototype !== Object.prototype, "Object.prototype distinct");
assert(other.Object.prototype.constructor === other.Object, "Object.prototype.constructor");
assert(other.Array !== Array && other.Array.prototype !== Array.prototype, "Array distinct");
assert(other.Function.prototype !== Function.prototype, "Function.prototype distinct");
assert(other.Error !== Error && other.TypeError !== TypeError, "Error distinct");
assert(other.Symbol !== Symbol, "Symbol ctor distinct");
assert(other.Symbol.prototype !== Symbol.prototype, "Symbol.prototype distinct");
assert(other.Symbol.iterator === Symbol.iterator, "well-known symbol shared");
assert(other.Symbol.for("x") === Symbol.for("x"), "Symbol.for shared");
assert(other.JSON.parse("{}").constructor === other.Object, "JSON.parse realm");
assert(other.eval("({})").constructor === other.Object, "eval object realm");
assert(other2.Object !== other.Object, "two realms distinct");
var res = [];
function test(n, f) { try { res.push(n + ":" + f()); } catch (e) { res.push(n + ":EXC:" + e.message); } }
test("indirect eval", function () {
  var ev = other.eval;
  ev("var zz = 9");
  return typeof zz === "undefined" && other.zz === 9;
});
test("indirect eval not direct", function () {
  var x = "outside";
  (function () { var eval = other.eval; eval("var x = \"inside\""); }());
  return x === "outside";
});
test("direct eval realm", function () {
  return other.eval("(function(){ return this; })()") === other;
});
test("new other parseInt", function () {
  try { new other.parseInt("1"); } catch (e) { return e instanceof TypeError; }
  return false;
});
test("primitive lookup realm", function () {
  other.Number.prototype.tt = 7;
  other.value = 1;
  return other.eval("value.tt") === 7;
});
test("json parse error realm", function () {
  try { other.JSON.parse("{"); } catch (e) { return e instanceof other.SyntaxError; }
  return false;
});
test("eval error realm", function () {
  try { other.eval("null.x"); } catch (e) { return e instanceof other.TypeError; }
  return false;
});
test("Function realm", function () {
  var f = new other.Function("return this;");
  return Object.getPrototypeOf(f) === other.Function.prototype &&
    f.constructor === other.Function && f() === other && f.call(null) === other;
});
test("generator proto realm", function () {
  var g = other.eval("(0,function*(){})");
  var gp = Object.getPrototypeOf(g.prototype);
  g.prototype = null;
  return Object.getPrototypeOf(g()) === gp;
});
test("async generator proto realm", function () {
  var f = other.eval("(0,async function*(){})");
  var ap = Object.getPrototypeOf(f.prototype);
  f.prototype = null;
  var g = f();
  return Object.getPrototypeOf(g) === ap;
});
test("promise proto realm", function () {
  var C = new other.Function();
  C.prototype = null;
  var p = Reflect.construct(Promise, [function(){}], C);
  return Object.getPrototypeOf(p) === other.Promise.prototype;
});
test("weakset fallback realm", function () {
  var C = new other.Function();
  C.prototype = null;
  return Object.getPrototypeOf(Reflect.construct(WeakSet, [], C)) === other.WeakSet.prototype;
});
test("disposablestack fallback realm", function () {
  var C = new other.Function();
  C.prototype = null;
  return Object.getPrototypeOf(Reflect.construct(DisposableStack, [], C)) === other.DisposableStack.prototype;
});
test("arraybuffer fallback realm", function () {
  var C = new other.Function();
  C.prototype = null;
  return Object.getPrototypeOf(Reflect.construct(ArrayBuffer, [], C)) === other.ArrayBuffer.prototype;
});
test("intl fallback realm", function () {
  var C = new other.Function();
  C.prototype = null;
  return Object.getPrototypeOf(Reflect.construct(Intl.NumberFormat, [], C)) === other.Intl.NumberFormat.prototype;
});
test("array species cross-realm", function () {
  var arr = [];
  var count = 0;
  arr.constructor = other.Array;
  Object.defineProperty(other.Array, Symbol.species, { get: function () { count++; } });
  var r = arr.map(function (x) { return x; });
  delete other.Array[Symbol.species];
  return count === 0 && Object.getPrototypeOf(r) === Array.prototype;
});
test("regexp legacy receiver", function () {
  try { Reflect.get(RegExp, "lastMatch", other.RegExp); } catch (e) { return e instanceof TypeError; }
  return false;
});
test("regexp compile cross realm", function () {
  var r = new RegExp("");
  var ro = new other.RegExp("");
  try { RegExp.prototype.compile.call(ro); } catch (e) { return e instanceof TypeError; }
  return false;
});
test("proxy arguments realm", function () {
  var f = other.eval("new Proxy(function(){}, { apply: function(_, __, args) { return args; } })");
  return f().constructor === Array;
});
test("map proto realm", function () {
  return Object.getPrototypeOf(other.eval("new Map()")) === other.Map.prototype;
});
test("typedarray proto realm", function () {
  return Object.getPrototypeOf(other.eval("new Uint8Array(2)")) === other.Uint8Array.prototype;
});
test("template cache realm", function () {
  function f(s) { return s; }
  return f`x` !== other.eval("((s)=>s)`x`");
});
test("async await realm", function () {
  var p = other.eval("(0, async function(){ return await Promise.resolve(5); })()");
  return p instanceof other.Promise;
});
assert(res.every(function (x) { return /:true$/.test(x); }), res.join(" | "));
true;
