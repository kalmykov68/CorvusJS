function add(a, b) { return a + b; }
print(add(2, 3));
function fact(n) { if (n <= 1) return 1; return n * fact(n - 1); }
print(fact(6));
function makeCounter() { var n = 0; return function() { n++; return n; }; }
var c = makeCounter();
print(c(), c(), c());
var f = function(a) { return a * 2; };
print(f(21));
function duplicate(a, a) { return a; }
print(duplicate(1, 2));
