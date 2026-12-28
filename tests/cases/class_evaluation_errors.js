// Class evaluation errors, computed property names, private brand/accessor
// semantics and private field/method add/access checks.

function throwsName(fn) {
  try { fn(); return "ok"; }
  catch (e) { return e.name; }
}

var log = [];
var Heritage = new Proxy(function () {}, {
  get: function (target, key) {
    if (key === "prototype") log.push("heritage");
    return target[key];
  }
});
class Ordered extends Heritage {
  [ { toString: function () { log.push("field1"); return "a"; } } ] = 1;
  [ { toString: function () { log.push("field2"); return "b"; } } ] = 2;
  [ { toString: function () { log.push("method"); return "m"; } } ]() {}
}
print("order", log.join(","));

var evaluated = false;
var C = class {
  [ { toString: function () { evaluated = true; return "x"; } } ] = 1;
};
print("computed-at-class-definition", evaluated);

var badCallable = { [Symbol.toPrimitive]: 42 };
print("toprimitive-noncallable", throwsName(function () {
  class C { [badCallable] = 1; }
}));
var badObject = { [Symbol.toPrimitive]: {} };
print("toprimitive-nonobject", throwsName(function () {
  class C { [badObject] = 1; }
}));

var protoReached = false;
var Arrow = () => {};
Object.defineProperty(Arrow, "prototype", {
  get: function () { protoReached = true; return {}; }
});
print("heritage-arrow", throwsName(function () { class C extends Arrow {} }),
  protoReached);
print("heritage-generator", throwsName(function () {
  class C extends (function* () {}) {}
}));
print("heritage-proxy", throwsName(function () {
  class C extends new Proxy(() => {}, {
    get: function () { protoReached = true; return {}; }
  }) {}
}), protoReached);

var protoKey = "prototype";
print("static-computed-prototype", throwsName(function () {
  class C { static [protoKey] = 42; }
}));
print("class-prototype-writable",
  Object.getOwnPropertyDescriptor(class C {}, "prototype").writable);

function makePrivateClass() {
  return class {
    #x = 1;
    #m() { return this.#x; }
    get #g() { return this.#x; }
    set #s(v) { this.#x = v; }
    read() { return this.#m(); }
    readGetter() { return this.#g; }
    write(v) { this.#s = v; }
    crossRead(o) { return o.#m(); }
    crossGet(o) { return o.#g; }
    crossSet(o, v) { o.#s = v; }
  };
}
var A = makePrivateClass();
var B = makePrivateClass();
var a = new A();
var b = new B();
print("private-cross-field", throwsName(function () { a.crossRead(b); }));
print("private-cross-getter", throwsName(function () { a.crossGet(b); }));
print("private-cross-setter", throwsName(function () { a.crossSet(b, 2); }));
print("private-own", a.read(), a.readGetter());

class PrivateOps {
  #x = 1;
  #m() {}
  get #g() { return 2; }
  set #s(v) { this.#x = v; }
  getX() { return this.#x; }
  setMethod() { this.#m = 0; }
  getSetterOnly() { return this.#s; }
  setGetterOnly() { this.#g = 3; }
}
var po = new PrivateOps();
print("private-method-set", throwsName(function () { po.setMethod(); }));
print("private-accessor-no-getter",
  throwsName(function () { po.getSetterOnly(); }));
print("private-accessor-no-setter",
  throwsName(function () { po.setGetterOnly(); }));

class P {
  #x = 1;
  m() { return this.#x; }
  static #s = 1;
  static sm() { return this.#s; }
}
var p = new P();
print("proxy-private-field", throwsName(function () {
  p.m.call(new Proxy(p, {}));
}));
print("proxy-private-static", throwsName(function () {
  P.sm.call(new Proxy(P, {}));
}));

class Outer {
  get #x() { return "outer"; }
  get() { return this.#x; }
  Inner = class {
    get(o) { return o.#x; }
    set #x(v) {}
  };
}
var outer = new Outer();
var inner = new outer.Inner();
print("shadow-inner-getter", throwsName(function () { inner.get(inner); }));
print("shadow-outer-getter", outer.get());
print("shadow-cross-inner", throwsName(function () { inner.get(outer); }));

class Pre {
  y = this.#x;
  #x;
}
print("private-field-before-init", throwsName(function () { new Pre(); }));

function ReturnArg(o) { return o; }
class DupField extends ReturnArg { #x; }
class DupMethod extends ReturnArg { #m() {} }
var shared = {};
new DupField(shared);
new DupMethod(shared);
print("private-field-duplicate",
  throwsName(function () { new DupField(shared); }));
print("private-method-duplicate",
  throwsName(function () { new DupMethod(shared); }));

class Destruct {
  #f;
  forOf() { for (this.#f of [1]) ; }
  forIn() { for (this.#f in { a: 1 }) ; }
  array() { [...this.#f] = []; }
  object() { ({ ...this.#f } = {}); }
}
var d = new Destruct();
print("private-forof-put", throwsName(function () {
  d.forOf.call({});
}));
print("private-forin-put", throwsName(function () {
  d.forIn.call({});
}));
print("private-array-destruct-put", throwsName(function () {
  d.array.call({});
}));
print("private-object-destruct-put", throwsName(function () {
  d.object.call({});
}));
