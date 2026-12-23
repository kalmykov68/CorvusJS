var x = 'outside';
var probeParams, probeBody;
function f(_ = probeParams = function() { return x; }) {
  var x = 'inside';
  probeBody = function() { return x; };
}
f();
print('scope', probeParams(), probeBody(), x);

var gx = 'outside';
var q1, q2, qb;
(function(_ = (eval('var gx = "inside";'), q1 = () => gx),
          __ = q2 = () => gx) {
  qb = () => gx;
})();
print('peval', q1(), q2(), qb(), gx);

function tdz(a = b, b = 1) {}
try { tdz(); } catch (e) { print('tdz', e.name); }

function pv(a = eval('var a = 42')) {}
try { pv(); } catch (e) { print('pveval', e.name); }

try {
  (function() { let lx; eval('var lx;'); })();
} catch (e) { print('lexeval', e.name); }

var ref = function BindingIdentifier() {
  BindingIdentifier = 1;
  return BindingIdentifier;
};
print('namedSloppy', ref() === ref);

var strictRef = function BindingIdentifier() {
  'use strict';
  BindingIdentifier = 1;
  return BindingIdentifier;
};
try { strictRef(); } catch (e) { print('namedStrict', e.name); }

var evalRef = function BindingIdentifier() {
  eval('BindingIdentifier = 1');
  return BindingIdentifier;
};
print('namedEvalSloppy', evalRef() === evalRef);

var evalStrictRef = function BindingIdentifier() {
  'use strict';
  eval('BindingIdentifier = 1');
  return BindingIdentifier;
};
try { evalStrictRef(); } catch (e) { print('namedEvalStrict', e.name); }

var f1 = function() {};
var f2; f2 = function() {};
var f3 = (function() {});
var f4 = (0, function() {});
var f5 = function() {};
var f6; (f6) = function() {};
var arrow = () => {};
var cls = class {};
var gen = function*() {};
var named = function inner() {};
var sym = Symbol('tag');
var o = {
  prop: function() {},
  [sym]: function() {},
  get g() {},
  set s(v) {}
};
var {a = function() {}} = {};
var {b: c = function() {}} = {};
var [d1 = function() {}] = [];
function def(p = function() {}) { return p.name; }
function rest(...[rp = function() {}]) { return rp.name; }
print('names', f1.name, f2.name, f3.name, JSON.stringify(f4.name),
  f5.name, JSON.stringify(f6.name), arrow.name, cls.name, gen.name,
  named.name);
print('objnames', o.prop.name, o[sym].name,
  Object.getOwnPropertyDescriptor(o, 'g').get.name,
  Object.getOwnPropertyDescriptor(o, 's').set.name);
print('patnames', a.name, c.name, d1.name, def(), rest());

class K {
  meth() {}
  get acc() {}
}
print('classnames', K.name, K.prototype.meth.name,
  Object.getOwnPropertyDescriptor(K.prototype, 'acc').get.name);

function syntax(src) {
  try { eval(src); return 'ok'; } catch (e) { return e.name; }
}
print('supererr',
  syntax('(async function(){ super.x; })'),
  syntax('(async function(){ super(); })'),
  syntax('(async function*(a = super.x){})'),
  syntax('(async (a = super.x) => {})'),
  syntax('(async (a) => { super(); })'),
  syntax('(function(){ super.x; })'),
  syntax('class C { static { super(); } }'),
  syntax('class C { constructor(){ super(); } }'));

class A {
  m() { return 1; }
  static s() { return 2; }
  get x() { return 3; }
}
class B extends A {
  m() { return super.m() + 10; }
  static s() { return super.s() + 10; }
  static { this.blk = super.s(); }
}
print('superok', new B().m(), B.s(), B.blk, new B().x);

class N extends null {}
print('nullproto', Object.getPrototypeOf(N.prototype) === null,
  Object.getPrototypeOf(N) === Function.prototype,
  N.prototype.constructor === N);

class N2 extends null {
  constructor() { super(); }
}
try { new N2(); } catch (e) { print('nullsuper', e.name); }

class N3 extends null {
  constructor() { return { ok: 1 }; }
}
print('nullreturn', new N3().ok);

class N4 extends null {
  constructor() {}
}
try { new N4(); } catch (e) { print('nullthis', e.name); }

class Base {
  constructor() { this.v = 1; }
}
class Derived extends Base {
  constructor() {
    var before = () => this;
    try { before(); } catch (e) { print('thisbefore', e.name); }
    super();
    print('thisafter', before().v);
    var again = () => super();
    try { again(); } catch (e) { print('superagain', e.name); }
  }
}
new Derived();
