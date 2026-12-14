function mapped(a, b) {
  arguments[0] = 10;
  var r1 = a;
  a = 20;
  var r2 = arguments[0];
  var d = delete arguments[0];
  var r3 = arguments[0];
  a = 30;
  var r4 = arguments[0];
  return r1 + '|' + r2 + '|' + d + '|' + r3 + '|' + r4 + '|' +
    arguments.length + '|' + (arguments.callee === mapped) + '|' +
    Object.prototype.toString.call(arguments);
}
print(mapped(1, 2));

function fromParam(a) { a = 5; return arguments[0]; }
print(fromParam(1));

function fewer(a, b) {
  arguments[1] = 7;
  return a + ':' + b + ':' + arguments.length + ':' + arguments[1];
}
print(fewer(1));

function extra(a) {
  arguments[1] = 9;
  return a + ':' + arguments[1] + ':' + arguments.length;
}
print(extra(1, 2));

function trunc(a, b) {
  arguments.length = 1;
  return (1 in arguments) + ':' + arguments.length + ':' + arguments[0];
}
print(trunc(1, 2));

function strictArgs(a) {
  'use strict';
  arguments[0] = 9;
  var x = a;
  a = 7;
  var y = arguments[0];
  var getCallee = 'none';
  var setCallee = 'none';
  try { getCallee = arguments.callee; } catch (e) { getCallee = 'get-threw'; }
  try { arguments.callee = 1; } catch (e) { setCallee = 'set-threw'; }
  return x + ':' + y + ':' + getCallee + ':' + setCallee + ':' +
    Object.prototype.toString.call(arguments);
}
print(strictArgs(1));
