// Escaped contextual keywords in class fields and class-field ASI rules.

function evalThrows(src) {
  try { eval(src); return "ok"; }
  catch (e) { return e.name; }
}

class EscapedFields {
  \u0067et = 1;
  \u0073et = 2;
  \u0073tatic = 3;
  \u0061sync = 4;
  \u0061ccessor = 5;
  static \u0067et = 6;
  static \u0073et = 7;
  static \u0073tatic = 8;
}
var ef = new EscapedFields();
print("escaped-fields",
  ef.get, ef.set, ef.static, ef.async, ef.accessor,
  EscapedFields.get, EscapedFields.set, EscapedFields.static);

print("escaped-get-field",
  evalThrows("class C { \\u0067et = 1; }"));
print("escaped-set-field",
  evalThrows("class C { \\u0073et = 2; }"));
print("escaped-static-field",
  evalThrows("class C { static \\u0073tatic = 3; }"));
print("escaped-async-field",
  evalThrows("class C { \\u0061sync = 4; }"));
print("escaped-get-asi",
  evalThrows("class C { \\u0067et\n a = 1; }"));
print("escaped-static-asi",
  evalThrows("class C { static \\u0067et\n a = 1; }"));

class AsiFields {
  a = 1
  b = 2;
  c
  *gen() { return 3; }
  static d
  *sgen() { return 4; }
  get
  *getGen() { return 5; }
  static set
  *setGen() { return 6; }
}
var af = new AsiFields();
print("asi-fields",
  af.a, af.b, af.c, af.gen(), af.getGen(),
  AsiFields.d, af.sgen(), af.setGen());
print("asi-get-field-own", af.hasOwnProperty("get"), af.hasOwnProperty("set"));

print("same-line-field-method",
  evalThrows("class C { field method(){} }"));
print("same-line-field-init-method",
  evalThrows("class C { field = 1 method(){} }"));
print("same-line-escaped-get-method",
  evalThrows("class C { g\\u0065t value() {} }"));
print("same-line-escaped-get2-method",
  evalThrows("class C { \\u0067et value() {} }"));
print("same-line-escaped-async-method",
  evalThrows("class C { a\\u0073ync value() {} }"));
print("same-line-escaped-static-method",
  evalThrows("class C { static st\\u0061tic value() {} }"));
