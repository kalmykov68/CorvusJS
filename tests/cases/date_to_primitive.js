var tp = Date.prototype[Symbol.toPrimitive];
print('name', tp.name);
print('length', tp.length);
var desc = Object.getOwnPropertyDescriptor(Date.prototype, Symbol.toPrimitive);
print('desc', desc.writable, desc.enumerable, desc.configurable);

var obj = {
  toString: function () { return 'S'; },
  valueOf: function () { return 7; }
};
print('default', tp.call(obj, 'default'));
print('string', tp.call(obj, 'string'));
print('number', tp.call(obj, 'number'));

var fallback = {
  toString: function () { return {}; },
  valueOf: function () { return 9; }
};
print('fallback-default', tp.call(fallback, 'default'));

var skipNonCallable = { toString: null, valueOf: function () { return 5; } };
print('skip-noncallable', tp.call(skipNonCallable, 'default'));

var d = new Date(0);
print('date-number', d[Symbol.toPrimitive]('number'));
print('date-default-eq-toString', d[Symbol.toPrimitive]('default') === d.toString());

var override = new Date(0);
override.valueOf = function () { return 11; };
override.toString = function () { return 'T'; };
print('override-number', override[Symbol.toPrimitive]('number'));
print('override-string', override[Symbol.toPrimitive]('string'));
print('override-default', override[Symbol.toPrimitive]('default'));
print('override-string-ctor', String(override));

var own = new Date(0);
Object.defineProperty(own, Symbol.toPrimitive, {
  value: function (h) { return 'own:' + h; },
  configurable: true
});
print('own', own[Symbol.toPrimitive]('default'));
print('own-toPrimitive', String(own));

function checkThrow(label, fn) {
  try { fn(); print(label, 'no-throw'); }
  catch (e) { print(label, e.name); }
}
checkThrow('invalid-hint', function () { tp.call(obj, 'other'); });
checkThrow('missing-hint', function () { tp.call(obj); });
checkThrow('nonstring-hint', function () { tp.call(obj, 1); });
checkThrow('nonobject-receiver', function () { tp.call(1, 'number'); });
