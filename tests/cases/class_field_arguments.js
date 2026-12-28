// ContainsArguments early errors for class field/static initializers and
// direct eval inside them; ordinary function forms are boundaries.

function throwsName(fn) {
  try { fn(); return "ok"; }
  catch (e) { return e.name; }
}

print("field", throwsName(function () {
  eval("class C { x = arguments; }");
}));
print("static-field", throwsName(function () {
  eval("class C { static x = arguments; }");
}));
print("private-field", throwsName(function () {
  eval("class C { #x = arguments; }");
}));
print("arrow", throwsName(function () {
  eval("class C { x = () => arguments; }");
}));
print("typeof", throwsName(function () {
  eval("class C { x = typeof arguments; }");
}));
print("ternary", throwsName(function () {
  eval("class C { x = true ? 1 : arguments; }");
}));
print("function-expr", throwsName(function () {
  eval("class C { x = function () { return arguments; }; }");
}));
print("computed-key", throwsName(function () {
  eval("function f() { return class C { [arguments] = 1; }; }");
}));
print("static-block", throwsName(function () {
  eval("class C { static { arguments; } }");
}));
print("static-function", throwsName(function () {
  eval("class C { static { (function () { return arguments; })(); } }");
}));
print("static-label", throwsName(function () {
  eval("class C { static { arguments: for (;;) { break arguments; } } }");
}));

var executed = false;
var C;
eval("C = class { x = eval('executed = true; arguments;') }");
var err = "none";
try { new C(); } catch (e) { err = e.name; }
print("eval-field", err, executed);

var executed2 = false;
var D;
eval("D = class { x = () => eval('executed2 = true; arguments;') }");
var d = new D();
err = "none";
try { d.x(); } catch (e) { err = e.name; }
print("eval-arrow", err, executed2);

var E;
eval("E = class { x = function () { return eval('arguments;'); } }");
var e = new E();
print("eval-function", typeof e.x());
