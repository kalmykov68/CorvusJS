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
var gkey = "g";
var skey = {};
var acc = {
  get [gkey]() { return 10; },
  set [skey](v) { this.saved = v; }
};
print(acc.g);
acc[skey] = 20;
print(acc.saved);
print(Object.keys(o).join(','));
