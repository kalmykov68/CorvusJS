// Class remainder regression: private names/environment, new.target in eval,
// proxy private access, field definition semantics, super properties, computed
// symbol keys, using name inference, RegExp subclass Symbol.replace.

function throwsName(fn) {
  try { fn(); return "ok"; }
  catch (e) { return e.name; }
}
function evalThrows(src) {
  return throwsName(function () { eval(src); });
}

print("duplicate-private", evalThrows("class C { #x; #x; }"));
print("duplicate-getter", evalThrows("class C { get #m(){} get #m(){} }"));
print("getter-setter-pair", evalThrows("class C { get #m(){return 1;} set #m(v){} }"));
print("duplicate-static-instance", evalThrows("class C { static #m; #m(){} }"));

var executed = false;
var C1;
eval("C1 = class { x = eval('executed = true; new.target;'); }");
var c1 = new C1();
print("newtarget-eval", executed, c1.x);

class PrivEval {
  #f = 44;
  #m() { return "M"; }
  get #g() { return 7; }
  evalField() { return eval("this.#f"); }
  evalMethod() { return eval("this.#m()"); }
  evalGetter() { return eval("this.#g"); }
  static #s = 9;
  static evalStatic() { return eval("this.#s"); }
}
var pe = new PrivEval();
print("private-eval",
  pe.evalField(), pe.evalMethod(), pe.evalGetter(), PrivEval.evalStatic());

var proxyLog = [];
class ProxyBase {
  constructor() {
    return new Proxy(this, {
      get: function (o, p) { proxyLog.push(p); return o[p]; }
    });
  }
}
class ProxyTest extends ProxyBase {
  #f = 3;
  get #g() { return 4; }
  #m() { return 5; }
  method() { return this.#f + this.#g + this.#m(); }
}
var pt = new ProxyTest();
print("proxy-private", pt.method(), proxyLog.join(","));

class PlainPrivate {
  #x = 1;
  getX() { return this.#x; }
}
var plain = new PlainPrivate();
print("proxy-default-private", throwsName(function () {
  plain.getX.call(new Proxy(plain, {}));
}));

class LookupPrivate {
  get #m() { return "Test262"; }
  check() {
    return this.__lookupGetter__("#m") === undefined &&
      this.__lookupSetter__("#m") === undefined && this.#m === "Test262";
  }
}
print("lookup-private", new LookupPrivate().check());

var s1 = Symbol();
var s2 = Symbol();
var keyObj1 = { [Symbol.toPrimitive]: function () { return s1; } };
var keyObj2 = { toString: function () { return s2; } };
class SymbolKeys { [keyObj1] = 42; [keyObj2] = 43; }
var sk = new SymbolKeys();
print("computed-symbol",
  Object.getOwnPropertySymbols(sk).length, sk[s1], sk[s2]);

print("static-computed-prototype",
  evalThrows("class C { static ['prototype'] = 42; }"));

class FrozenField {
  f = Object.freeze(this);
  g = "Test262";
}
print("frozen-field", throwsName(function () { new FrozenField(); }));

var superCaught;
class SuperNull extends null {
  method() { try { super.x; } catch (e) { superCaught = e; } }
}
SuperNull.prototype.method();
print("super-null-proto", typeof superCaught, superCaught.constructor.name);

var uninitCaught;
class SuperUninit extends Object {
  constructor() { try { super.x; } catch (e) { uninitCaught = e; } }
}
try { new SuperUninit(); } catch (_) {}
print("super-this-uninit", typeof uninitCaught, uninitCaught.constructor.name);

class DeleteSuper extends Object {
  constructor() {
    super();
    try { delete super.x; } catch (e) { this.kind = e.name; }
  }
}
print("delete-super", new DeleteSuper().kind);

print("heritage-arrow", evalThrows("class C extends () => {} {}"));
print("private-object-destructuring",
  evalThrows("class C { #x = 1; m() { const { #x: x } = this; } }"));
print("parenthesized-destructuring",
  evalThrows("var a, b; ({ a: ({ b: b }) } = { a: { b: 42 } });"));

var usingName;
{
  using cls = class { static [Symbol.dispose]() {} };
  usingName = cls.name;
}
print("using-name", usingName);

class ObjectSubclass extends Object {}
var os1 = new ObjectSubclass({ a: 1 });
var os2 = Reflect.construct(Object, [{ b: 2 }], ObjectSubclass);
print("object-subclass",
  os1.a === undefined, os2.b === undefined,
  Object.getPrototypeOf(os1) === ObjectSubclass.prototype,
  Object.getPrototypeOf(os2) === ObjectSubclass.prototype);

var replaceCalled = 0;
class ReplaceRegExp extends RegExp {
  [Symbol.replace](...args) {
    var r = super[Symbol.replace](...args);
    replaceCalled += 1;
    return r;
  }
  toString() { throw "should not call toString"; }
}
var replaced = "abc abc abc".replaceAll(new ReplaceRegExp("b", "g"), "z");
print("replaceAll-symbol", replaceCalled, replaced);
print("replace-pattern-dollar", "abc".replace(/a/g, "($)"));
