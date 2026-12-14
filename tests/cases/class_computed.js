var k = 'm';
class C {
  [k]() { return 1; }
  static ['s']() { return 2; }
  get ['x']() { return 3; }
  set ['x'](v) { this._x = v; }
}
var c = new C();
print(c.m(), C.s(), c.x);
c.x = 7;
print(c._x);
print(Object.keys(C.prototype).length);

class D {
  ['constructor']() { return 5; }
}
var d = new D();
print(d.constructor === D, typeof d.constructor);
