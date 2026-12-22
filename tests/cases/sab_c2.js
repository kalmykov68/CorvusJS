// C2: growable SharedArrayBuffer, length-tracking views and Atomics.
var sab = new SharedArrayBuffer(4, { maxByteLength: 16 });
print(sab.growable, sab.maxByteLength, sab.byteLength);

var bytes = new Uint8Array(sab);
var words = new Int32Array(sab);
var view = new DataView(sab);
bytes[0] = 7;
print(bytes.length, words.length, view.byteLength, bytes[0]);

sab.grow(16);
print(sab.byteLength, bytes.length, words.length, view.byteLength, bytes[0]);
print(Atomics.store(words, 3, 42), Atomics.load(words, 3));
sab.grow(16);
print(sab.byteLength);

try { sab.grow(15); print('shrink accepted'); }
catch (e) { print('shrink rejected', e instanceof RangeError); }
try { sab.grow(17); print('too big accepted'); }
catch (e) { print('too big rejected', e instanceof RangeError); }

var fixed = new SharedArrayBuffer(4);
print(fixed.growable, fixed.maxByteLength);
try { fixed.grow(8); print('fixed accepted'); }
catch (e) { print('fixed rejected', e instanceof TypeError); }

var empty = new SharedArrayBuffer(0, { maxByteLength: 8 });
empty.grow(8);
print(empty.byteLength, new Uint8Array(empty).length);
