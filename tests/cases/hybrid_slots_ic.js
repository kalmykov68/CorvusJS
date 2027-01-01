function counter(start) {
  let n = start;
  const step = 1;
  return function () { n += step; return n; };
}
let c = counter(10);
print('counter', c(), c(), c());

function addParam(x) { return function (y) { return x + y; }; }
print('addParam', addParam(5)(7));

function tdz() { try { return x; } catch (e) { return e.name; } let x = 1; }
print('tdz', tdz());
function tdz2() { let x = x; }
try { tdz2(); } catch (e) { print('tdz2', e.name); }
function cassign() { const k = 3; k = 4; }
try { cassign(); } catch (e) { print('cassign', e.name); }
function cupdate() { const k = 3; k++; }
try { cupdate(); } catch (e) { print('cupdate', e.name); }

function loopClosure() {
  let fs = [];
  for (let i = 0; i < 3; i++) fs.push(function () { return i; });
  return fs.map(function (g) { return g(); }).join(',');
}
print('loopClosure', loopClosure());
function loopSlot(n) {
  let s = 0;
  for (let i = 0; i < n; i++) { const k = i * 2; s += k; }
  return s;
}
print('loopSlot', loopSlot(5));
function forOfSlot(arr) {
  let s = 0;
  for (const v of arr) s += v;
  return s;
}
print('forOfSlot', forOfSlot([1, 2, 3, 4]));
function forOfConstAssign(arr) { for (const v of arr) { v = 9; } }
try { forOfConstAssign([1]); } catch (e) { print('forOfConstAssign', e.name); }

var x = 'global';
function shadow() { let r = x; { let x = 'block'; r += ':' + x; } return r + ':' + x; }
print('shadow', shadow());
function nestedEval() { let x = 41; return function () { return eval('x + 1'); }(); }
print('nestedEval', nestedEval());
function nestedWith() { let y = 7; let z = 3; with ({ z: 100 }) { return y + z; } }
print('nestedWith', nestedWith());

globalThis.icGlobal = 1;
function readGlobal() { return icGlobal; }
print('icGlobal1', readGlobal());
icGlobal = 2;
print('icGlobal2', readGlobal());
delete globalThis.icGlobal;
try { readGlobal(); } catch (e) { print('icGlobalDel', e.name); }
globalThis.icGlobal = 3;
print('icGlobal3', readGlobal());
