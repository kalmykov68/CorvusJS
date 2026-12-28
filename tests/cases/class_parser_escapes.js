// Parser/lexer escapes and early errors for class method names, private names
// and identifier escapes.

function throwsName(fn) {
  try { fn(); return "ok"; }
  catch (e) { return e.name; }
}

function evalThrows(src) {
  return throwsName(function () { eval(src); });
}

print("static-constructor", evalThrows("class C { static constructor() {} }"));
print("static-prototype", evalThrows("class C { static prototype() {} }"));
print("async-constructor", evalThrows("class C { async constructor() {} }"));
print("generator-constructor", evalThrows("class C { *constructor() {} }"));
print("get-constructor", evalThrows("class C { get constructor() {} }"));
print("set-constructor", evalThrows("class C { set constructor(v) {} }"));
print("static-async-prototype", evalThrows("class C { static async prototype() {} }"));
print("static-generator-prototype", evalThrows("class C { static *prototype() {} }"));
print("static-get-prototype", evalThrows("class C { static get prototype() {} }"));
print("static-set-prototype", evalThrows("class C { static set prototype(v) {} }"));

class EscapedMethods {
  \u0069mplements() { return "implements"; }
  \u0069nterface() { return "interface"; }
  l\u0065t() { return "let"; }
  \u0070ackage() { return "package"; }
  \u0070rivate() { return "private"; }
  \u0070rotected() { return "protected"; }
  \u0070ublic() { return "public"; }
  st\u0061tic() { return "static"; }
  \u0069f() { return "if"; }
  \u0063onstructor() { return "ctor"; }
}
var em = new EscapedMethods();
print("escaped-methods",
  em.implements(), em.interface(), em.let(), em.package(), em.private(),
  em.protected(), em.public(), em.static(), em["if"](),
  em instanceof EscapedMethods);

print("escaped-pound-field", evalThrows("class C { \\u0023field = 1; }"));
print("escaped-pound-method", evalThrows("class C { \\u0023m() {} }"));
print("escaped-pound-async", evalThrows("class C { async \\u0023m() {} }"));
print("escaped-pound-generator", evalThrows("class C { * \\u0023m() {} }"));
print("escaped-pound-async-generator",
  evalThrows("class C { async * \\u0023m() {} }"));

class EscapedPrivate {
  #\u0061 = 41;
  getA() { return this.#a; }
}
print("escaped-private-name", new EscapedPrivate().getA());

print("zwj-start-field", evalThrows("class C { \\u200D_ZWJ = 1; }"));
print("zwnj-start-field", evalThrows("class C { \\u200C_ZWJ = 1; }"));
print("zwj-start-private", evalThrows("class C { #\\u200D_ZWJ; }"));
print("zwnj-start-private", evalThrows("class C { #\\u200C_ZWJ; }"));
print("zwj-part-method", evalThrows("class C { f\\u200D() {} }"));
print("zwnj-part-method", evalThrows("class C { f\\u200C() {} }"));
print("zwj-part-private", evalThrows("class C { #a\\u200D = 1; }"));
print("zwnj-part-private", evalThrows("class C { #a\\u200C = 1; }"));
print("emoji-escape-field", evalThrows("class C { \\u{1F600} = 1; }"));
print("emoji-escape-private", evalThrows("class C { #\\u{1F600} = 1; }"));
print("astral-letter-escape", evalThrows("class C { \\u{10400}() {} }"));

print("private-constructor-field", evalThrows("class C { #constructor; }"));
print("private-constructor-method", evalThrows("class C { #constructor() {} }"));
print("static-private-constructor", evalThrows("class C { static #constructor; }"));
print("static-private-method-constructor",
  evalThrows("class C { static #constructor() {} }"));
print("static-field-constructor", evalThrows("class C { static constructor; }"));
print("static-field-prototype", evalThrows("class C { static prototype; }"));
print("static-string-constructor", evalThrows("class C { static 'constructor'; }"));
print("static-string-prototype", evalThrows("class C { static 'prototype'; }"));
