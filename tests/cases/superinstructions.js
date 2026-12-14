var x = 1;
print(x++, x, ++x, x, x--, x, --x, x);

var calls = 0;
var v = {valueOf: function () { calls++; return 4; }};
print(v++, calls, v);
calls = 0;
var w = {valueOf: function () { calls++; return 4; }};
print(++w, calls, w);

var a = 7;
print((a & 3), (a | 8), (a & -1), (a | 0));
var s = 10;
s = (s & 7) | 16;
print(s);

function withUpdate() {
  var y = 1;
  with ({y: 5}) { y++; }
  return y;
}
print(withUpdate());

function evalUpdate() {
  var z = 1;
  return eval("z++") + ':' + z;
}
print(evalUpdate());
