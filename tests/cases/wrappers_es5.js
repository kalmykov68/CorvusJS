var s = new String('ab');
print(typeof s + ':' + (s instanceof String));
print(s.length + ':' + s[0] + ':' + s[1]);
print(s.valueOf() + ':' + s.toString());
print(Object.keys(s).join(','));
print(Object.getOwnPropertyDescriptor(s, '0').writable + ':' +
  Object.getOwnPropertyDescriptor(s, '0').enumerable + ':' +
  Object.getOwnPropertyDescriptor(s, 'length').writable);

var n = new Number(5);
print(typeof n + ':' + (n instanceof Number) + ':' + n.valueOf() + ':' +
  n.toString());

var b = new Boolean(false);
print(typeof b + ':' + (b instanceof Boolean) + ':' + b.valueOf() + ':' +
  b.toString());

print(typeof String(5) + ':' + String(5));
print(typeof Number('5') + ':' + Number('5'));
print(typeof Boolean(0) + ':' + Boolean(0));

var os = Object('xy');
var on = Object(7);
var ob = Object(false);
print((os instanceof String) + ':' + os.length + ':' + os[1]);
print((on instanceof Number) + ':' + on.valueOf());
print((ob instanceof Boolean) + ':' + ob.valueOf());

function looseThis() { return typeof this; }
function strictThis() { 'use strict'; return typeof this; }
print(looseThis.call(5) + ':' + looseThis.call('x') +
  ':' + looseThis.call(false));
print(strictThis.call(5) + ':' + strictThis.call('x') +
  ':' + strictThis.call(false));
print(Object.prototype.toString.call(5) + ':' +
  Object.prototype.toString.call('x') + ':' +
  Object.prototype.toString.call(false));
print(Object.prototype.toString.call(null) + ':' +
  Object.prototype.toString.call(undefined));
print(Object.prototype.toString.call(new Number(1)) + ':' +
  Object.prototype.toString.call(new String('x')) + ':' +
  Object.prototype.toString.call(new Boolean(true)));

function throws(fn) {
  try { fn(); return false; } catch (e) { return true; }
}
print(throws(function () { Object.keys(5); }) + ':' +
  throws(function () { Object.getOwnPropertyNames('ab'); }));
print(throws(function () { String.prototype.valueOf.call(5); }) + ':' +
  throws(function () { Number.prototype.valueOf.call('5'); }) + ':' +
  throws(function () { Boolean.prototype.valueOf.call(0); }));
print(Object.prototype.toString.call(new Error('e')) + ':' +
  Object.prototype.toString.call(new TypeError('t')));
print(Object.prototype.toString.call(Math) + ':' +
  Object.prototype.toString.call(JSON));
print(Object.preventExtensions(5) + ':' + Object.isSealed(5) + ':' +
  Object.isFrozen(5));
print(Object.prototype.valueOf.call(5) instanceof Number);
print(Object.prototype.hasOwnProperty.call('ab', '0') + ':' +
  Object.prototype.propertyIsEnumerable.call('ab', '0'));
print((123.456).toExponential(2) + ':' + (0.00123).toExponential() + ':' +
  (1e21).toFixed(2));
print((1.005).toFixed(2) + ':' + (2.675).toFixed(2) + ':' +
  (0.1 + 0.2).toFixed(17));
