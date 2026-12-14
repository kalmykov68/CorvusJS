var proto = { p: 1 };
var o = Object.create(proto, {
  x: { value: 5, writable: false, enumerable: true, configurable: true },
  hidden: { value: 6, enumerable: false },
  acc: { get: function () { return 7; } }
});
print(o.p + ':' + o.x + ':' + o.hidden + ':' + o.acc);
print(Object.keys(o).join(','));
o.x = 9;
print(o.x);

var bad = false;
try { Object.create({}, { nope: 1 }); } catch (e) { bad = true; }
print(bad);

var target = {};
Object.defineProperties(target, {
  a: { value: 1, enumerable: false },
  b: { value: 2 }
});
print(target.a + ':' + target.b + ':' +
  Object.getOwnPropertyNames(target).join(','));

print((123.5).toLocaleString());
print(true.toLocaleString());
print('AbC'.toLocaleLowerCase() + ':' + 'AbC'.toLocaleUpperCase());
print([1, null, undefined, 'x',
  { toLocaleString: function () { return 'obj'; } }].toLocaleString());
print([['a', 'b'], 2].toLocaleString());
var d = new Date(Date.UTC(2000, 0, 1));
print(typeof d.toLocaleDateString());
