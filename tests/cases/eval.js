var x = 10;
print(eval("x + 5"));
function f() { var y = 2; return eval("y * 3"); }
print(f());
print(eval("var z = 7; z + 1"));
print(z);
var add = new Function("a", "b", "return a + b;");
print(add(2, 3));
var mul = Function("a", "b", "return a * b");
print(mul(4, 5));
print(eval("({a: 1}).a"));
