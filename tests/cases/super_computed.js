class B {
  m() { return 'B'; }
  get x() { return this.v; }
}
class D extends B {
  constructor() { super(); this.v = 7; }
  m() { var k = 'm'; return super[k](); }
  get y() { return super['x']; }
}
var d = new D();
print(d.m(), d.y);
class E extends B {
  m() { return super.m(); }
}
print(new E().m());
