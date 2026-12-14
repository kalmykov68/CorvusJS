function sumTo(n) {
  var s = 0;
  var i;
  for (i = 1; i <= n; i++) {
    s += i;
  }
  return s;
}
print(sumTo(10));

function fib(n) {
  if (n < 2) return n;
  return fib(n - 1) + fib(n - 2);
}
print(fib(8));

var outer = 7;
function readOuter() { return outer; }
print(readOuter());

function params(a, b) {
  var c = a * b;
  return c + b;
}
print(params(3, 4));
