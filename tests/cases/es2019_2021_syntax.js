// ES2019-ES2021 syntax pack: ??, logical assignment, numeric separators,
// optional catch binding.

// ?? and precedence
print('nullish', null ?? 'a', undefined ?? 'b', 0 ?? 'c', '' ?? 'd', false ?? 'e');
print('prec', null ?? 1 + 2, (null ?? 1) + 2);

let sideCalls = 0;
function side(v){ sideCalls++; return v; }
print('short', 1 ?? side(2), sideCalls, null ?? side(3), sideCalls);

function syntax(src){ try { eval(src); return 'ok'; } catch(e){ return e.name; } }
print('mix1', syntax('1 ?? 2 || 3'));
print('mix2', syntax('1 && 2 ?? 3'));
print('mix3', syntax('(1 || 2) ?? 3'));
print('mix4', syntax('1 ?? (2 || 3)'));

// ||= &&= ??=
let a = 0; a ||= 5; print('or', a);
a = 7; a ||= 9; print('or2', a);
let b = 1; b &&= 6; print('and', b);
b = 0; b &&= 8; print('and2', b);
let c = null; c ??= 3; print('nullishassign', c);
c = 0; c ??= 4; print('nullishassign2', c);

let d = null; eval('d ??= 11'); print('eval', d);
let w = {x: null}; with (w) { x ??= 12; } print('with', w.x);

let gets = 0, sets = 0;
let obj = { _v: null, get v(){ gets++; return this._v; }, set v(x){ sets++; this._v = x; } };
obj.v ??= 13; print('member', obj._v, gets, sets);

let objCount = 0, keyCount = 0;
let target = {};
function getObj(){ objCount++; return target; }
function getKey(){ keyCount++; return 'k'; }
getObj()[getKey()] ??= 14;
getObj()[getKey()] ??= 15;
print('computed', target.k, objCount, keyCount);

class P { #x = null; m(){ this.#x ??= 16; return this.#x; } }
print('private', new P().m());
class A { get v(){ return this._v; } set v(x){ this._v = x; } }
class B extends A { m(){ this._v = null; super.v ??= 17; return this._v; } }
print('super', new B().m());

let rhs = 0;
function rhsSide(){ rhs++; return 18; }
let r = 1; r ||= rhsSide(); r &&= rhsSide(); r ??= rhsSide();
print('rhs', r, rhs);

print('num', 1_000, 0x1_0, 0b1_0, 0o1_0, 1_0.0_1, 1e1_0, 0.1_0, 0e1_0);
function numErr(src){ try { eval(src); return 'ok'; } catch(e){ return e.name; } }
print('numerr', numErr('0_1'), numErr('01_0'), numErr('1__0'),
  numErr('1_'), numErr('1._0'), numErr('0x_1'));

try { throw 1; } catch { print('catch'); }
function cf(){ try { throw 2; } catch { var x = 3; let y = 4; return x + y; } }
print('catch2', cf());
