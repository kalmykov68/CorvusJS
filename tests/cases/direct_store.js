var outer = 10;
function evalRhs() {
  var r = outer = (eval("var outer = 3"), 7);
  print(r, outer);
}
evalRhs();
print(outer);

function locals() {
  var x = 1;
  x = (x = 5, 7);
  print(x);
  var y = x++;
  print(x, y);
  print(++x, x);
  x += (x = 10, 2);
  print(x);
}
locals();

var gx = 1;
var o = {x: 10};
with (o) {
  x = (delete o.x, 7);
}
print(gx, o.x, o.hasOwnProperty('x'));
with (o) {
  var a = x++;
  var b = ++x;
}
print(o.x, a, b);

function updEval() {
  var u = 1;
  u += (eval("var u = 10"), 2);
  return u;
}
print(updEval());

function nested() {
  var x = 1;
  function inner() { x = 20; }
  inner();
  return (x = (x = 5, 6));
}
print(nested());
