"use strict";
function count(n) {
  if (n <= 0) return "done";
  return count(n - 1);
}
print("deep", count(100000));
function even(n) { if (n === 0) return true; return odd(n - 1); }
function odd(n) { if (n === 0) return false; return even(n - 1); }
print("mutual", even(100001), odd(100001));
var obj = { value: 7, add: function (x) { return this.value + x; } };
function method(a) { return obj.add(a); }
print("this", method(5));
function closure(a) {
  var x = 10;
  return (function (b) { return x + b; })(a);
}
print("closure", closure(3));
function nativeCall() { return Math.max(1, 9, 3); }
print("native", nativeCall());
var finallyLog = [];
function withFinally(n) {
  try {
    if (n <= 0) return "ok";
    return withFinally(n - 1);
  } finally {
    if (n === 2) finallyLog.push("finally");
  }
}
print("finally", withFinally(5), finallyLog.join(","));
