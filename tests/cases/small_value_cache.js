// Regression for per-heap Small Integer Cache and Single-Character ASCII Cache.
// Cached primitives must not alias mutable state and must preserve -0 semantics.

print('negzero', Object.is(-0, 0), Object.is(-0, -0), 1 / (-0), 1 / 0);
let z = -0;
print('negzeroVar', Object.is(z, -0), z === 0, 1 / z, String(z));
print('arith', Object.is(-0 + 0, 0), Object.is(-0 * 1, -0), Object.is(0 * -1, -0));

let s = 0;
let c = '';
for (let i = 0; i < 50000; i++) {
  s += (i % 1153) - 128;
  c = String.fromCharCode(i & 127);
  s += c.charCodeAt(0);
  let arr = [{ k: i }];
  if (arr[0].k !== i) throw new Error('alias');
}
print('loop', s, c);

print('range', [-129, -128, -1, 0, 1, 1024, 1025].join(','));
print('strings', ''.length, 'a' === String.fromCharCode(97),
  String.fromCharCode(0).charCodeAt(0),
  String.fromCharCode(127).charCodeAt(0),
  String.fromCharCode(128).charCodeAt(0));
print('after', Object.is(-0, 0), 1 / (-0), 0 === -0);
