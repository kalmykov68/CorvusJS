class B {
  constructor(x) { this.x = x; }
  getX() { return this.x; }
  m() { return 'B'; }
  static s() { return 10; }
}
class D extends B {
  constructor(x, y) { super(x); this.y = y; }
  m() { return 'D' + super.m(); }
  static s() { return super.s() + 1; }
}
var d = new D(3, 4);
print(d.x, d.y, d.getX(), d.m(), D.s());
print(d instanceof B, d instanceof D);
print(Object.getPrototypeOf(D.prototype) === B.prototype);
print(Object.getPrototypeOf(D) === B);

class E extends B {}
var e = new E(5);
print(e.x, e.getX(), e instanceof B);

class F extends B {
  m() {
    var f = () => super.m();
    return f();
  }
}
print(new F(1).m());
