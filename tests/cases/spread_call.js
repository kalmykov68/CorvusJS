function f(a, b, c) { return a + ':' + b + ':' + c; }
var args = [1, 2, 3];
print(f(...args));
print(f(0, ...args));

function C(a, b) { this.s = a + b; }
var c = new C(...[1, 2]);
print(c.s);

var o = { m: function (a, b) { return a * b; } };
print(o.m(...[3, 4]));

print(Math.max(...[1, 9, 3]));
