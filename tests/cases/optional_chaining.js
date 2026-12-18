// ES2020 optional chaining: member, computed, call, delete, private, super.

let n = null, u;
print('basic', n?.x, u?.x, ({x:1})?.x, n?.['x'], ({x:2})?.['x']);
print('numeric', (0)?.toFixed(1), ('ab')?.length);

let log = [];
function side(v){ log.push(v); return v; }
print('key', n?.[side('k')], log.length);
print('args', n?.m(side('a')), log.length);
let o = { m(x){ return this === o ? x : -1; } };
print('this', o?.m(side(1)), o.m?.(side(2)), o?.[side('m')](side(3)));
print('log', log.join(','));

let chain = {a:{b:{c:5}}};
print('chain', chain?.a.b.c, chain.a?.b.c, chain.a.b?.c, n?.a.b.c);
let bad = {a:null};
function err(fn){ try { fn(); return 'ok'; } catch(e){ return e.name; } }
print('break1', err(function(){ return bad?.a.b.c; }));
print('break2', err(function(){ return (n?.x).y; }));
print('break3', err(function(){ return (n?.x)(); }));

print('parenthis', (o?.m)(4));

print('delete', delete n?.x, delete chain.a?.b.c, 'c' in chain.a.b,
  delete n?.[side('d')], log.length);
let obj2 = {a:{b:{c:1}}};
print('delete2', delete obj2?.a.b.c, 'c' in obj2.a.b);

class P { #x = 3; static read(o){ return o?.#x; } }
print('private', P.read(null), P.read(new P()));

class A { get x(){ return null; } m(){ return 7; } }
class B extends A { t(){ return [super.x?.y, super.m?.()]; } }
print('super', new B().t().join(':'));

print('spread', Math.max?.(1,2,3), Math.max?.(...[4,5]));
print('typeof', typeof n?.x, typeof chain?.a);
print('mix', (n?.x) ?? 'fallback');

function syntax(src){ try { eval(src); return 'ok'; } catch(e){ return e.name; } }
print('invalid', syntax('let a={b:1}; a?.b=2'),
  syntax('let a={b:1}; a?.b++'),
  syntax('let a={b:1}; new a?.b()'),
  syntax('let a={b:1}; a?.b`x`'),
  syntax('class A{}; class B extends A{ m(){ return super?.x; } }'));
print('validnew', syntax('let a={b:function(){}}; new (a?.b)()'));
