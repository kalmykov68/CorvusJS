function noargs(a, b) { return a + b; }
print(noargs(2, 3));

function directEval() { return eval("arguments.length + ':' + arguments[1]"); }
print(directEval(4, 5));

function arrowCap() { return (() => arguments[0] + ':' + arguments.length)(); }
print(arrowCap(7, 8));

function nested() {
  function inner() { return arguments[0]; }
  return inner(9);
}
print(nested(10));

function evalArrow() { return (() => eval("arguments[1]"))(); }
print(evalArrow(1, 2));

function assignArgs() {
  arguments = [1, 2];
  return arguments[0] + ':' + arguments.length;
}
print(assignArgs(3, 4));

function param(arguments) { return arguments; }
print(param('p'));

function withArgs() {
  with ({x: 1}) { return arguments[0]; }
}
print(withArgs('w'));

function typeOfArgs() { return typeof arguments; }
print(typeOfArgs(1));
