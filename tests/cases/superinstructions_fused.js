// Superinstructions: opDupGetProp method calls, opIncSlotPop/opDecSlotPop for
// discarded ++/-- and fused opLoadSlot2+compare+opJumpIfFalse.

// --- opDupGetProp: methods, prototypes, tail calls, tagged templates ---
class Counter {
  constructor() { this.n = 1; }
  inc(x) { this.n += x; return this; }
  get() { return this.n; }
}
function methodLoop(o) {
  let c = 0;
  for (let i = 0; i < 10; i++) c = o.inc(1).get();
  return c;
}
print('methodLoop', methodLoop(new Counter()));

const protoObj = Object.create({ add(x) { return this.v + x; }, v: 40 });
function inheritedMethod(o) { return o.add(2); }
print('inheritedMethod', inheritedMethod(protoObj));

function tailMethod(o) { return o.get(); }
print('tailMethod', tailMethod(new Counter()));

const tagObj = {
  tag(strings, x) { return strings[0] + x + strings[1]; }
};
function callTag(o, x) { return o.tag`v=${x}!`; }
function tailTag(o, x) { return o.tag`t=${x}?`; }
print('tagMethod', callTag(tagObj, 5), tailTag(tagObj, 7));

const keyObj = { k() { return 'm'; } };
class StrictDepth { [keyObj.k()]() { return 7; } }
print('strictDepth', new StrictDepth().m());

class Priv {
  #x = 4;
  #get() { return this.#x; }
  run() { return this.#get(); }
}
print('privateMethod', new Priv().run());

// --- opIncSlotPop/opDecSlotPop: number/BigInt/object valueOf/const ---
function incDecNumber() {
  let i = 1;
  i++;
  ++i;
  i--;
  --i;
  return i;
}
print('incDecNumber', incDecNumber());

function forUpdateNumber(n) {
  let s = 0;
  for (let i = 0; i < n; i++) s += i;
  return s;
}
function forUpdateDec(n) {
  let c = 0;
  for (let i = n; i > 0; i--) c++;
  return c;
}
print('forUpdates', forUpdateNumber(6), forUpdateDec(4));

function incBig() {
  let i = 0n;
  let s = 0n;
  for (; i < 5n; i++) s += i;
  i--;
  --i;
  return s.toString() + ':' + i.toString();
}
print('incBig', incBig());

function incObject() {
  let calls = 0;
  let x = { valueOf() { calls++; return 41; } };
  x++;
  const a = x;
  ++x;
  const b = x;
  x--;
  return a + ':' + b + ':' + x + ':' + calls;
}
print('incObject', incObject());

function forUpdateObject() {
  let x = { valueOf() { return 0; } };
  let n = 0;
  for (; n < 3; x++) n++;
  return String(x) + ':' + n;
}
print('forUpdateObject', forUpdateObject());

function incThrow() {
  let x = { valueOf() { throw new RangeError('boom'); } };
  try { x++; } catch (e) { return e.name; }
  return 'no';
}
print('incThrow', incThrow());

function incConst() {
  const k = 1;
  try { k++; } catch (e) { return e.name; }
  return 'no';
}
print('incConst', incConst());

// --- Fused opLoadSlot2 + compare + opJumpIfFalse ---
function cmpNum(a, b) {
  let c = 0;
  if (a < b) c += 1;
  if (a <= b) c += 2;
  if (a > b) c += 4;
  if (a >= b) c += 8;
  if (a === b) c += 16;
  if (a !== b) c += 32;
  return c;
}
print('cmpNum', cmpNum(1, 2), cmpNum(2, 2), cmpNum(3, 2));

function cmpNaN(x) {
  let n = NaN;
  let r = [];
  if (x < n) r.push('lt'); else r.push('no-lt');
  if (x <= n) r.push('le'); else r.push('no-le');
  if (x > n) r.push('gt'); else r.push('no-gt');
  if (x >= n) r.push('ge'); else r.push('no-ge');
  if (x === n) r.push('eq'); else r.push('no-eq');
  if (x !== n) r.push('ne'); else r.push('no-ne');
  return r.join(',');
}
print('cmpNaN', cmpNaN(1));

function cmpStr(a, b) { return a < b; }
function cmpBig(a, b) { return a < b; }
function cmpObj() {
  const a = { valueOf() { return 1; } };
  const b = { valueOf() { return 2; } };
  return a < b;
}
print('cmpOther', cmpStr('a', 'b'), cmpStr('b', 'a'),
  cmpBig(1n, 2n), cmpBig(2n, 1n), cmpObj());

function tdzCmp() {
  try {
    let r;
    { r = x < 1; let x = 2; }
    return 'no';
  } catch (e) {
    return e.name;
  }
}
print('tdzCmp', tdzCmp());
