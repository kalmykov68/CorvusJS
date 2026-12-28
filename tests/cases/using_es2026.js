var log = [];
{
  using a = { [Symbol.dispose]: function () { log.push("a"); } };
  using b = { [Symbol.dispose]: function () { log.push("b"); } };
  log.push("body");
}
print("scope", log.join(","));

log = [];
{
  using a = { [Symbol.dispose]: function () { log.push("a"); } },
        b = { [Symbol.dispose]: function () { log.push("b"); } };
  log.push("body");
}
print("multi", log.join(","));

log = [];
function f() {
  using x = { [Symbol.dispose]: function () { log.push("x"); } };
  return "ret";
}
print("return", f(), log.join(","));

log = [];
try {
  {
    using q = { [Symbol.dispose]: function () { log.push("q"); } };
    throw "boom";
  }
} catch (e) { print("throw", e, log.join(",")); }

try {
  {
    using a = { [Symbol.dispose]: function () { throw "dispose"; } };
    throw "body";
  }
} catch (e) {
  print("suppressed", e instanceof SuppressedError, e.error, e.suppressed);
}

try {
  {
    using a = { [Symbol.dispose]: function () { throw "A"; } };
    using b = { [Symbol.dispose]: function () { throw "B"; } };
    throw "body";
  }
} catch (e) {
  print("nested", e.error, e.suppressed instanceof SuppressedError,
    e.suppressed.error, e.suppressed.suppressed);
}

{
  using a = null;
  using b = undefined;
  print("empty", "ok");
}

try { using bad = 1; print("bad no"); }
catch (e) { print("bad", e instanceof TypeError); }

try { using missing = {}; print("missing no"); }
catch (e) { print("missing", e instanceof TypeError); }

log = [];
for (var i = 0; i < 2; i++) {
  using item = { [Symbol.dispose]: (function (n) {
    return function () { log.push("i" + n); };
  })(i) };
  log.push("body" + i);
}
print("loop", log.join(","));

{
  using r = { [Symbol.dispose]: function () { log.push("script"); } };
  print("script", typeof r);
}
