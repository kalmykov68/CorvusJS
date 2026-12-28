// Dynamic import syntax: `new import(...)` is invalid even through member
// access; trailing comma after the second argument and `in` inside import
// arguments (including for-init) are accepted.

function throwsName(fn) {
  try { fn(); return "no-throw"; }
  catch (e) { return e.name; }
}

print("new-import-direct", throwsName(function () {
  eval("new import('');");
}));
print("new-import-member", throwsName(function () {
  eval("new import('').prop;");
}));
print("trailing-comma-second", throwsName(function () {
  return Function("return import('x', {},);");
}));
print("in-for-init", throwsName(function () {
  return Function("for (x = import('x', 'a' in {}); false;);");
}));
print("parenthesized-new", throwsName(function () {
  return Function("return new (import('x'));");
}));
