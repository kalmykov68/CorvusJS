var o = {
  _x: 1,
  get x() { return this._x; },
  set x(v) { this._x = v * 2; }
};
print(o.x);
o.x = 5;
print(o.x, o._x);
var p = { get y() { return 42; } };
print(p.y);
print(Object.keys(o).join(","));
