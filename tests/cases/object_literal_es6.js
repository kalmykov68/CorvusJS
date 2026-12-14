var x = 1;
var k = 'a';
var o = {
  x,
  m() { return this.x + 1; },
  [k]: 2,
  ['b']() { return 3; }
};
print(o.x, o.m(), o.a, o.b());
print(typeof o.m.prototype);
try { new o.m(); } catch (e) { print('method-new'); }
print(Object.keys(o).join(','));
