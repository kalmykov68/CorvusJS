var sab = new SharedArrayBuffer(32);
var a = new Int32Array(sab, 8, 4);
print(sab.byteLength, sab.maxByteLength, sab.growable);
print(Object.prototype.toString.call(sab));
print(Object.prototype.toString.call(a));
print(Object.prototype.toString.call(Atomics));

print(Atomics.store(a, 0, 5), Atomics.load(a, 0));
print(Atomics.add(a, 0, 3), Atomics.load(a, 0));
print(Atomics.sub(a, 0, 2), Atomics.load(a, 0));
print(Atomics.and(a, 0, 3), Atomics.load(a, 0));
print(Atomics.or(a, 0, 8), Atomics.load(a, 0));
print(Atomics.xor(a, 0, 1), Atomics.load(a, 0));
print(Atomics.exchange(a, 0, 11), Atomics.load(a, 0));
print(Atomics.compareExchange(a, 0, 11, 12), Atomics.load(a, 0));
print(Atomics.compareExchange(a, 0, 11, 13), Atomics.load(a, 0));
print(Atomics.isLockFree(1), Atomics.isLockFree(2), Atomics.isLockFree(4),
  Atomics.isLockFree(8), Atomics.isLockFree(3));

var copy = sab.slice(8, 16);
print(copy.byteLength, copy instanceof SharedArrayBuffer);

var normal = new Int32Array(new ArrayBuffer(8));
print(Atomics.notify(normal, 0, 1));
print(Atomics.notify(a, 0));
print(atomicallyWaitOnMain(a));

function atomicallyWaitOnMain(view) {
  try {
    Atomics.wait(view, 0, 12, 0);
    return 'no throw';
  } catch (e) {
    return e instanceof TypeError;
  }
}

var big = new BigInt64Array(sab, 16, 2);
print(Atomics.store(big, 0, 5n), Atomics.load(big, 0));
print(Atomics.add(big, 0, 3n), Atomics.load(big, 0));
print(Atomics.compareExchange(big, 0, 8n, 10n), Atomics.load(big, 0));

var notEqual = Atomics.waitAsync(a, 0, 99);
print(notEqual.async, notEqual.value);
var timedOut = Atomics.waitAsync(a, 0, 12, 0);
print(timedOut.async, timedOut.value);
var asyncOk = Atomics.waitAsync(a, 0, 12, 1000);
print(asyncOk.async, asyncOk.value instanceof Promise);
asyncOk.value.then(function (value) { print('async ' + value); });
Atomics.store(a, 0, 12);
print(Atomics.notify(a, 0, 1));

var clamped = new Uint8ClampedArray(new SharedArrayBuffer(4));
try {
  Atomics.load(clamped, 0);
  print('clamped accepted');
} catch (e) {
  print('clamped rejected', e instanceof TypeError);
}
