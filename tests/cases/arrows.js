var add = (a, b) => a + b;
print(add(2, 3));
var twice = x => x * 2;
print(twice(4));
var answer = () => 42;
print(answer());

var obj = {
  x: 3,
  f: function () {
    var g = () => this.x;
    return g();
  }
};
print(obj.f());

function make(a) {
  return x => x + a;
}
print(make(1)(2));

function outer() {
  var f = () => arguments[0];
  return f();
}
print(outer(7));

var block = (() => { let z = 5; return z; })();
print(block);

var af = () => 1;
print('prototype' in af, typeof af.prototype);
try { new (() => 1)(); } catch (e) { print('no-new'); }
