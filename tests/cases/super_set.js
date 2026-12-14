class B {
  set x(v) { this._x = v; }
  get x() { return this._x; }
  set ['y'](v) { this._y = v; }
  get y() { return this._y; }
}
class D extends B {
  constructor() { super(); }
  setX(v) { super.x = v; return this.x; }
  setY(v) { super['y'] = v; return this.y; }
  add(v) { super.x += v; return this.x; }
  addY(v) { super['y'] += v; return this.y; }
  pre() { return ++super.x; }
  post() { return super.x++; }
  preY() { return ++super['y']; }
  postY() { return super['y']++; }
}
var d = new D();
print(d.setX(5));
print(d.setY(6));
print(d.add(2));
print(d.addY(3));
print(d._x, d._y);
print(d.pre(), d._x, d.post(), d._x);
print(d.preY(), d._y, d.postY(), d._y);

class B2 {}
class D2 extends B2 {
  constructor() { super(); }
  m() { super.z = 8; return this.z; }
}
var d2 = new D2();
print(d2.m(), d2.hasOwnProperty('z'));
