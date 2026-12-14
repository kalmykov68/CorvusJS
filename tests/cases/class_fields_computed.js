var a = 'x';
var b = 'y';
class C {
  [a] = 1;
  [b] = this[a] + 1;
  static [a] = 5;
}
var c = new C();
print(c.x, c.y, C.x);

class D extends C {
  [b] = this.x + 10;
  constructor() { super(); }
}
var d = new D();
print(d.x, d.y);
