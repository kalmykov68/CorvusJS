print((function () { return new.target; })());

function F() { this.nt = new.target; }
var f = new F();
print(f.nt === F);

class B {
  constructor() { this.nt = new.target; }
}
class D extends B {
  constructor() { super(); }
}
class E extends B {}

var d = new D();
var e = new E();
print(d.nt === D, e.nt === E);

class C {
  constructor() {
    var f = () => new.target;
    this.nt = f();
  }
}
print(new C().nt === C);
