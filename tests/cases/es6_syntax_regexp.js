print("bin", 0b1010, 0B1111, 0o17, 0O10);
print("cpesc", "\u{1F600}".length, "\u{41}", `\u{1F600}`.length);
var \u0069dent = 7;
print("ident", ident);
var cps = "";
for (var cp of "😀a") cps += cp + "|";
print("cpiter", cps);
print("pow", 2 ** 3 ** 2, (2 ** 3) ** 2, 2 ** -1, (-2) ** 2,
  0 ** 0, (-0) ** 1, 2 ** 0.5);
var o = { x: 2 };
o.x **= 3;
print("powassign", o.x);
try { eval("-2 ** 2"); print("unary no"); }
catch (e) { print("unary", e instanceof SyntaxError); }
try { eval("2 ** ** 3"); print("badpow no"); }
catch (e) { print("badpow", e instanceof SyntaxError); }
try { eval("0b2"); print("binbad no"); }
catch (e) { print("binbad", e instanceof SyntaxError); }
try { eval("0o8"); print("octbad no"); }
catch (e) { print("octbad", e instanceof SyntaxError); }
var r = /a(.)/y;
r.lastIndex = 1;
var m = r.exec("ba!");
print("exec", m[0], m[1], r.lastIndex);
r.lastIndex = 0;
print("execfail", r.exec("ba!"), r.lastIndex);
var rg = /a/g;
rg.lastIndex = 1;
print("globalexec", rg.exec("ba").index, rg.lastIndex);
var ry = /a/gy;
ry.lastIndex = 1;
print("gyfail", ry.test("ba"), ry.lastIndex);
ry.lastIndex = 0;
print("gyok", ry.test("aa"), ry.lastIndex);
print("flags", /a/gy.flags, /a/yg.flags);
print("props", /a/y.sticky, /a/g.sticky, /a/y.global,
  /a/y.source, /a/y.toString());
try { eval("var d = /a/yy;"); print("dup no"); }
catch (e) { print("dup", e instanceof SyntaxError); }
print("nonregex", /a/i.sticky, /a/i.flags);
try { RegExp.prototype.flags.call(1); print("flagsprim no"); }
catch (e) { print("flagsprim", e instanceof TypeError); }
try { RegExp.prototype.sticky.call(1); print("stickyprim no"); }
catch (e) { print("stickyprim", e instanceof TypeError); }
