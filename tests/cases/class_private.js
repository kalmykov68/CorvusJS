class C {
  #x = 1;
  #m() { return this.#x + 1; }
  getX() { return this.#x; }
  setX(v) { this.#x = v; }
  get m() { return this.#m(); }
  static #s = 5;
  static getS() { return this.#s; }
}
var c = new C();
print(c.getX(), c.m, C.getS());
c.setX(7);
print(c.getX());
print(Object.keys(c).length);

class D {
  #x;
  constructor() { this.#x = 3; }
  get value() { return this.#x; }
}
print(new D().value);
