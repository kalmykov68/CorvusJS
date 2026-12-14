function Person(name) { this.name = name; }
Person.prototype.greet = function() { return "Hi " + this.name; };
var p = new Person("Bob");
print(p.greet(), p instanceof Person, p instanceof Object);
var o = Object.create(Person.prototype);
print(o instanceof Person);
var arr = [1,2,3];
var keys = [];
for (var k in arr) keys.push(k);
print(keys.join(","));
print("a" in {a:1}, delete ({a:1}).a);
var x = 1;
{
  let_like: { x = 2; break let_like; x = 3; }
}
print(x);
function f() { return arguments.length + ":" + arguments[0]; }
print(f(7,8));
function strictThis() { "use strict"; return this; }
print(strictThis() === undefined);
function counter() { var n = 0; return { inc: function(){ return ++n; } }; }
var c = counter();
print(c.inc(), c.inc());
print((function(){ return typeof notdefined; })());
print([1,2,3].toString());
print(Object.prototype.toString.call([]));
print(JSON.stringify(JSON.parse('{"a":1}')));
