class C {
  static {
    this.x = 1;
    var y = 2;
  }
  static z = 3;
  static {
    this.w = this.x + this.z;
  }
}
print(C.x, C.z, C.w, typeof y);

class D0 {
  static { this.a = 10; }
}
print(D0.a, D0.hasOwnProperty('a'));

class B {
  static s() { return 5; }
  static get x() { return this.v; }
}
class D extends B {
  static {
    this.v = 7;
    this.a = super.s();
    this.b = super.x;
    this.c = D.a + 1;
  }
}
print(D.a, D.b, D.c);
