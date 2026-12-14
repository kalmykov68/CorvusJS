class Base {
  #x = 1;
  static #s = 5;

  get() { return this.#x; }
  set(v) { this.#x = v; }
  has(o) { return #x in o; }
  read(o) { return o.#x; }
  bump() { return ++this.#x; }
  post() { return this.#x++; }
  add(v) { this.#x += v; return this.#x; }

  static getS() { return this.#s; }
  static setS(v) { this.#s = v; }
  static hasS(o) { return #s in o; }
  static readS(o) { return o.#s; }
}

class Derived extends Base {}

var a = new Base();
var b = new Derived();
print(a.get() + ':' + b.get());
a.set(4);
a.bump();
print(a.get() + ':' + a.post() + ':' + a.get());
print(a.add(5));
print(a.has(a) + ':' + a.has({}) + ':' + b.has(b));
print(Base.getS() + ':' + Base.hasS(Base) + ':' + Base.hasS({}));
Base.setS(7);
print(Base.readS(Base));
try { a.read({}); print('bad'); } catch (e) { print('brand-read'); }
try { b.read({}); print('bad'); } catch (e) { print('brand-derived'); }

class MethodOnly {
  #m() { return 3; }
  has(o) { return #m in o; }
  call(o) { return o.#m(); }
}
var m = new MethodOnly();
print(m.has(m) + ':' + m.has({}) + ':' + m.call(m));
try { m.call({}); print('bad'); } catch (e) { print('brand-method'); }

class Accessors {
  #v = 2;
  get #value() { return this.#v; }
  set #value(x) { this.#v = x; }
  inc() { return this.#value++; }
  set(v) { this.#value = v; }
}
var acc = new Accessors();
print(acc.inc() + ':' + acc.inc());
acc.set(10);
print(acc.inc());

class Outer {
  #x = 9;
  make() {
    return class Inner {
      read(o) { return o.#x; }
    };
  }
}
var Inner = new Outer().make();
print(Inner.prototype.read.call(Inner, new Outer()));

print(a['#x'] + ':' + a.hasOwnProperty('#x'));
print(Object.getOwnPropertyNames(a).indexOf('#x'));
