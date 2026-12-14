class C {
  constructor(x) { this.x = x; }
  getX() { return this.x; }
  static s() { return 9; }
  get y() { return this.x * 2; }
  set y(v) { this.x = v / 2; }
}

var c = new C(3);
print(c.getX(), C.s(), c.y);
c.y = 10;
print(c.x, c.y);

try { C(1); } catch (e) { print('class-call'); }

var Named = class Inner {
  who() { return Inner; }
};
var n = new Named();
print(Named === n.who());

class D {}
var d = new D();
print(d instanceof D);

class E { m() { return 1; } }
var e = new E();
print(e.m(), Object.keys(E.prototype).length);
print(E.prototype.hasOwnProperty('constructor'),
  E.prototype.propertyIsEnumerable('constructor'));
print('prototype' in E.prototype.m, typeof E.prototype.m.prototype);
try { new E.prototype.m(); } catch (err) { print('method-new'); }

try { print(Tdz); } catch (err) { print('tdz'); }
class Tdz {}
print(typeof Tdz);
