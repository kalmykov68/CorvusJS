function syntax(src) {
  try { eval(src); return 'ok'; } catch (e) { return e.name; }
}

class A {
  static s(x) { return 'S' + x; }
  get p() { return 5; }
}
class B extends A {
  static f = super.s('1');
  static ['g'] = super['s']('2');
  static h = (() => super.s('3'))();
  static k = function () { return 1; };
  static self = this;
}
print('static', B.f, B.g, B.h, B.k.name, B.self === B);

class C extends A {
  y = super.p + 10;
}
print('inst', new C().y);

class D extends A {
  static #x = 3;
  static y = this.#x + 1;
  static z = super.s('4');
}
print('priv', D.y, D.z);

class E extends A {
  static count = 0;
  static a = (++this.count, super.s('5'));
  static b = this.count;
}
print('order', E.a, E.b, E.count);

print('errs', syntax('class X extends A { static x = super(); }'),
  syntax('class X extends A { static { super(); } }'));
