class C {
  x = 1;
  y = this.x + 1;
  z;
  static s = 5;
  m() { return this.y; }
}
var c = new C();
print(c.x, c.y, c.z, C.s, c.m(), c.hasOwnProperty('x'));
print(Object.keys(C).join(','));

class B {
  constructor() { this.a = 1; }
}
class D extends B {
  b = this.a + 1;
  constructor() { super(); this.c = 3; }
}
var d = new D();
print(d.b, d.c);

class E {
  x = 1;
  constructor() { this.x = 2; }
}
print(new E().x);

class F extends B {
  z = this.a + 10;
}
print(new F().z);
