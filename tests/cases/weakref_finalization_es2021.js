function throwsTypeError(fn) {
  try {
    fn();
    return false;
  } catch (e) {
    return e instanceof TypeError;
  }
}

print(typeof WeakRef, WeakRef.length, WeakRef.name);
print(typeof FinalizationRegistry, FinalizationRegistry.length,
  FinalizationRegistry.name);

var target = {};
var wr = new WeakRef(target);
print(wr.deref() === target);
print(wr instanceof WeakRef);
print(Object.getPrototypeOf(wr) === WeakRef.prototype);
print(Object.prototype.toString.call(wr));
print(WeakRef.prototype.deref.length);
print(Object.prototype.toString.call(WeakRef.prototype));

var sym = Symbol('target');
print(new WeakRef(sym).deref() === sym);
print(new WeakRef(Symbol.hasInstance).deref() === Symbol.hasInstance);

var weakErrors = 0;
[undefined, null, true, false, 1, '', Object(Symbol.for('registered'))]
  .forEach(function (value) {
    if (throwsTypeError(function () { new WeakRef(value); })) weakErrors++;
  });
if (throwsTypeError(function () { new WeakRef(Symbol.for('registered')); }))
  weakErrors++;
print('WeakRef errors:', weakErrors);
print('deref receiver:', throwsTypeError(function () {
  WeakRef.prototype.deref.call({});
}));
print('WeakRef without new:', throwsTypeError(function () { WeakRef({}); }));

var customTarget = function () {}.bind(null);
Object.defineProperty(customTarget, 'prototype', {
  get: function () { return Array.prototype; }
});
var custom = Reflect.construct(WeakRef, [{}], customTarget);
print(Object.getPrototypeOf(custom) === Array.prototype);
print(Object.getPrototypeOf(Reflect.construct(WeakRef, [{}], Object)) ===
  Object.prototype);

class WeakRefSubclass extends WeakRef {}
var sub = new WeakRefSubclass(target);
print(sub instanceof WeakRefSubclass, sub instanceof WeakRef,
  sub.deref() === target);

var registry = new FinalizationRegistry(function () {});
print(registry instanceof FinalizationRegistry);
print(Object.getPrototypeOf(registry) === FinalizationRegistry.prototype);
print(Object.prototype.toString.call(registry));
print(FinalizationRegistry.prototype.register.length);
print(FinalizationRegistry.prototype.unregister.length);
print(Object.prototype.toString.call(FinalizationRegistry.prototype));
print(Object.getOwnPropertyNames(registry).length,
  Object.getOwnPropertySymbols(registry).length);

var held = 'held';
print(registry.register(target, held) === undefined);
print(registry.unregister(target) === false);
print(registry.register(target, held, target) === undefined);
print(registry.unregister(target) === true);
print(registry.unregister(target) === false);

var frErrors = 0;
if (throwsTypeError(function () { new FinalizationRegistry(); })) frErrors++;
if (throwsTypeError(function () { new FinalizationRegistry(1); })) frErrors++;
if (throwsTypeError(function () { FinalizationRegistry(function () {}); }))
  frErrors++;
if (throwsTypeError(function () { registry.register(1, 2); })) frErrors++;
if (throwsTypeError(function () { registry.register(target, target); }))
  frErrors++;
if (throwsTypeError(function () { registry.register(target, held, null); }))
  frErrors++;
if (throwsTypeError(function () { registry.unregister(undefined); })) frErrors++;
print('FinalizationRegistry errors:', frErrors);

class RegistrySubclass extends FinalizationRegistry {}
var regSub = new RegistrySubclass(function () {});
print(regSub instanceof FinalizationRegistry, regSub instanceof RegistrySubclass);
