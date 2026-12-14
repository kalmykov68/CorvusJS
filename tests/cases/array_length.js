var a = [1, 2, 3];
Object.defineProperty(a, '2', {
  value: 3, writable: false, configurable: false
});
a.length = 1;
print(a.length + ':' + a.join(',') + ':' + (2 in a));

var threw = false;
try { Object.defineProperty(a, 'length', { value: 1 }); }
catch (e) { threw = true; }
print(threw + ':' + a.length + ':' + a.join(','));

var b = [1, 2, 3];
b.length = 1;
print(b.length + ':' + b.join(',') + ':' + (2 in b));

function strictShrink() {
  'use strict';
  var c = [1, 2, 3];
  Object.defineProperty(c, '2', { value: 3, configurable: false });
  try { c.length = 1; } catch (e) { return 'threw:' + c.length; }
  return 'no:' + c.length;
}
print(strictShrink());
