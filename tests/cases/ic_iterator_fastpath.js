// Inline cache for inherited/prototype data properties and direct built-in
// iterator fast path. Checks invalidation on prototype overrides, shadowing,
// chain changes, and for...of with mutation/next overrides.

// --- Inherited property IC: value update, shadowing, delete, proto change ---
const proto = { val: 10 };
const obj = Object.create(proto);
function readVal(x) { return x.val; }
print('ic1', readVal(obj));
proto.val = 20;
print('ic2', readVal(obj));
obj.val = 30;
print('ic3', readVal(obj));
delete obj.val;
print('ic4', readVal(obj));
Object.setPrototypeOf(obj, { val: 77 });
print('ic5', readVal(obj));

// --- Class prototype method replace/delete/add (depth 1) ---
class Base { f() { return 1; } }
const inst = new Base();
function callF(x) { return x.f(); }
print('icClass1', callF(inst));
Base.prototype.f = function () { return 2; };
print('icClass2', callF(inst));
delete Base.prototype.f;
Base.prototype.f = function () { return 3; };
print('icClass3', callF(inst));
Object.defineProperty(Base.prototype, 'f', {
  value: function () { return 4; }, writable: true, configurable: true
});
print('icClass4', callF(inst));
inst.f = function () { return 5; };
print('icClass5', callF(inst));
delete inst.f;
print('icClass6', callF(inst));

// --- Two-level chain Instance -> Proto1 -> Proto2 ---
const p2 = { m() { return 'p2'; } };
const p1 = Object.create(p2);
const o2 = Object.create(p1);
function callM(x) { return x.m(); }
print('icDeep1', callM(o2));
p1.m = function () { return 'p1'; };
print('icDeep2', callM(o2));
delete p1.m;
print('icDeep3', callM(o2));
p2.m = function () { return 'p2b'; };
print('icDeep4', callM(o2));

// --- Array inherited methods and length/index non-caching ---
const arr = [1, 2, 3];
function arrJoin(a) { return a.join('-'); }
print('icArray1', arrJoin(arr));
const savedJoin = Array.prototype.join;
Array.prototype.join = function () { return 'patched'; };
print('icArray2', arrJoin(arr));
Array.prototype.join = savedJoin;
print('icArray3', arrJoin(arr));
arr.join = function () { return 'own'; };
print('icArray4', arrJoin(arr));
delete arr.join;
print('icArray5', arrJoin(arr));

// Fresh instances with the same prototype reuse the inherited IC entry.
const freshProto = { p: 1 };
function readFresh() { const o = Object.create(freshProto); return o.p; }
print('icFresh1', readFresh());
freshProto.p = 2;
print('icFresh2', readFresh());
function readFreshOwn() {
  const o = Object.create(freshProto);
  o.p = 9;
  return o.p;
}
print('icFreshOwn', readFreshOwn(), readFresh());

function arrLen(a) { return a.length; }
function arrFirst(a) { return a[0]; }
const arr2 = [1, 2];
print('icArrayLen1', arrLen(arr2), arrFirst(arr2));
arr2.push(3);
arr2[0] = 9;
print('icArrayLen2', arrLen(arr2), arrFirst(arr2));

// --- Array iterator: direct fast path, keys/entries/holes, mutation ---
const a3 = [1, 2];
const seenA = [];
for (const x of a3) {
  seenA.push(x);
  if (x === 1) a3.push(3);
}
print('arrGrow', seenA.join(','));

const a4 = [1, 2, 3, 4];
const seenShrink = [];
for (const x of a4) {
  seenShrink.push(x);
  if (x === 2) a4.length = 1;
}
print('arrShrink', seenShrink.join(','));

const a5 = [10, 20];
const keys = [];
for (const k of a5.keys()) keys.push(k);
print('arrKeys', keys.join(','));

const entries = [];
for (const [i, v] of a5.entries()) entries.push(i + ':' + v);
print('arrEntries', entries.join(','));

const holes = [1, , 3];
const holeVals = [];
for (const v of holes) holeVals.push(String(v));
print('arrHoles', holeVals.join(','));

print('arrSpread', [...a5].join(','));

// --- Map/Set iterators: values/keys/entries and mutation ---
const m = new Map([['a', 1], ['b', 2]]);
const mk = [];
for (const k of m.keys()) mk.push(k);
print('mapKeys', mk.join(','));
const mv = [];
for (const v of m.values()) mv.push(v);
print('mapValues', mv.join(','));
const me = [];
for (const [k, v] of m.entries()) me.push(k + '=' + v);
print('mapEntries', me.join(','));

const m2 = new Map([['a', 1], ['b', 2], ['c', 3]]);
const m2out = [];
for (const [k, v] of m2) {
  m2out.push(k + ':' + v);
  if (k === 'a') {
    m2.delete('b');
    m2.set('d', 4);
  }
}
print('mapMutate', m2out.join(','));

const s = new Set([1, 2]);
const sGrow = [];
for (const v of s) {
  sGrow.push(v);
  if (v === 1) s.add(3);
}
print('setGrow', sGrow.join(','));

const s2 = new Set([1, 2, 3]);
const sClear = [];
for (const v of s2) {
  sClear.push(v);
  if (v === 1) s2.clear();
}
print('setClear', sClear.join(','));

const s3 = new Set([7, 8]);
const sVals = [];
for (const v of s3.values()) sVals.push(v);
print('setValues', sVals.join(','));

// --- Override ArrayIteratorPrototype.next before/during for...of ---
const aip = Object.getPrototypeOf([][Symbol.iterator]());
const origArrNext = aip.next;
let arrNextCalls = 0;
aip.next = function () { arrNextCalls++; return origArrNext.call(this); };
const a6 = [1, 2];
const seenA6 = [];
for (const x of a6) seenA6.push(x);
print('arrNextBefore', arrNextCalls, seenA6.join(','));
aip.next = origArrNext;

let arrDuringCalls = 0;
const a7 = [1, 2];
const seenA7 = [];
for (const x of a7) {
  seenA7.push(x);
  if (x === 1) {
    aip.next = function () { arrDuringCalls++; return origArrNext.call(this); };
  }
}
aip.next = origArrNext;
print('arrNextDuring', arrDuringCalls, seenA7.join(','));

// Own next on an existing iterator must take the slow path.
const ownIter = [1, 2][Symbol.iterator]();
let ownCalls = 0;
const savedOwnNext = ownIter.next;
ownIter.next = function () { ownCalls++; return savedOwnNext.call(this); };
const ownIterable = { [Symbol.iterator]() { return ownIter; } };
const ownSeen = [];
for (const x of ownIterable) ownSeen.push(x);
print('arrOwnNext', ownCalls, ownSeen.join(','));

// --- Override Map/Set iterator next before/during for...of ---
const mip = Object.getPrototypeOf(new Map().keys());
const origMapNext = mip.next;
let mapNextCalls = 0;
mip.next = function () { mapNextCalls++; return origMapNext.call(this); };
const m3 = new Map([['x', 1], ['y', 2]]);
const m3vals = [];
for (const v of m3.values()) m3vals.push(v);
print('mapNextBefore', mapNextCalls, m3vals.join(','));
mip.next = origMapNext;

let mapDuringCalls = 0;
const m4 = new Map([['a', 1], ['b', 2]]);
const m4keys = [];
for (const k of m4.keys()) {
  m4keys.push(k);
  if (k === 'a') {
    mip.next = function () { mapDuringCalls++; return origMapNext.call(this); };
  }
}
mip.next = origMapNext;
print('mapNextDuring', mapDuringCalls, m4keys.join(','));

const sip = Object.getPrototypeOf(new Set().values());
const origSetNext = sip.next;
let setNextCalls = 0;
sip.next = function () { setNextCalls++; return origSetNext.call(this); };
const s4 = new Set([7, 8]);
const s4vals = [];
for (const v of s4) s4vals.push(v);
print('setNextBefore', setNextCalls, s4vals.join(','));
sip.next = origSetNext;

// --- IteratorClose on break/return with canonical next fast path ---
const closeArr = [1, 2, 3];
const closeIter = closeArr[Symbol.iterator]();
let closed = false;
closeIter.return = function () { closed = true; return { done: true, value: undefined }; };
const closeIterable = { [Symbol.iterator]() { return closeIter; } };
const closeSeen = [];
for (const x of closeIterable) {
  closeSeen.push(x);
  if (x === 2) break;
}
print('closeBreak', closed, closeSeen.join(','));

const closeArr2 = [4, 5, 6];
const closeIter2 = closeArr2[Symbol.iterator]();
let closed2 = false;
closeIter2.return = function () { closed2 = true; return { done: true, value: undefined }; };
const closeIterable2 = { [Symbol.iterator]() { return closeIter2; } };
function takeFirst(iterable) {
  for (const x of iterable) return x;
}
print('closeReturn', takeFirst(closeIterable2), closed2);

// --- Native call/construct fast paths: exceptions, arity 0..4, reentrancy ---
try { Date.prototype.getTime(); } catch (e) {
  print('nativeErr0', e instanceof TypeError, e.name);
}
try { 'a'.normalize('bad'); } catch (e) {
  print('nativeErr1', e instanceof RangeError, e.name);
}
try { Object.defineProperty({}, 'x'); } catch (e) {
  print('nativeErr2', e instanceof TypeError, e.name);
}
try { Reflect.get(1, 'x', 1); } catch (e) {
  print('nativeErr3', e instanceof TypeError, e.name);
}
try { Reflect.set(1, 'x', 2, 1); } catch (e) {
  print('nativeErr4', e instanceof TypeError, e.name);
}

try { new WeakRef(); } catch (e) {
  print('nativeCtorErr0', e instanceof TypeError, e.name);
}
try { new Date(Symbol()); } catch (e) {
  print('nativeCtorErr1', e instanceof TypeError, e.name);
}
try { new RegExp('a', 'bad'); } catch (e) {
  print('nativeCtorErr2', e instanceof SyntaxError, e.name);
}
try { new Date(2020, 0, Symbol()); } catch (e) {
  print('nativeCtorErr3', e instanceof TypeError, e.name);
}
try { new Date(2020, 0, 1, Symbol()); } catch (e) {
  print('nativeCtorErr4', e instanceof TypeError, e.name);
}

print('nativeCtorOk',
  new Date(0).getTime(),
  new Array(1, 2, 3).join(''),
  new Map([['a', 1]]).get('a'),
  new Set([2, 3]).size);

print('nativeReentrant1',
  [1, 2, 3].map(function (x) { return Math.abs(-x); }).join(','));
print('nativeReentrant2',
  [1, 2].map(function (x) { return Math.max(x, 5); }).join(','));
print('nativeReentrant3',
  [1, 2].map(function (x) { return new Date(x).getTime(); }).join(','));

// Encourage auto-GC after exception paths to catch stale native-arg slots.
let sink = 0;
for (let i = 0; i < 20000; i++) {
  const o = { i: i };
  sink += o.i & 1;
}
print('nativeGcSink', sink);
