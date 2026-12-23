function syntax(src) {
  try { eval(src); return 'ok'; } catch (e) { return e.name; }
}

class A {
  m(x) { return 'A' + x; }
  get p() { return 5; }
  set p(v) { this.setv = v; }
  static s() { return 'S'; }
}
class B extends A {
  m(x) { return eval('super.m(x)') + eval('super["m"]("y")'); }
  setP(v) { eval('super.p = v'); }
  static sb() { return eval('super.s()'); }
  static f = eval('super.s() + "!"');
  constructor() { eval('super()'); this.own = eval('super.m("ctor")'); }
}
var b = new B();
print('m', b.m('1'), b.own);
b.setP(8);
print('set', b.p, b.setv);
print('static', B.sb(), B.f);

class C extends A {
  x = eval('super.p + 10');
}
print('field', new C().x);

class D extends A {
  m() {
    function inner() { return eval('super.m(1)'); }
    return inner();
  }
}
try { new D().m(); } catch (e) { print('nested', e.name); }

var X = eval('(class extends A { m(){ return eval("super()"); } })');
try { new X().m(); } catch (e) { print('callerr', e.name); }

print('outside', syntax('super.x'), syntax('super()'));

class E extends A {
  m() { return eval('(() => super.m("arrow"))()'); }
}
print('arrow', new E().m());

class F extends A {
  constructor() {
    var f = () => eval('super()');
    f();
    this.v = 3;
  }
}
print('arrowctor', new F().v);

class G extends A {
  constructor() { eval('super()'); }
  static { this.z = eval('super.s()'); }
  static q = eval('super.s() + "q"');
}
print('staticblocks', new G().constructor === G, G.z, G.q);
