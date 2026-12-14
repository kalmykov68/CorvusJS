var sym = Symbol('tag');
print(typeof sym);
print(String(sym));
print(sym === sym);
print(sym === Symbol('tag'));

var s = '';
for (var x of [1, 2, 3])
  s += x;
print(s);

s = '';
for (let c of 'ab')
  s += c;
print(s);

function argsTest() {
  var r = '';
  for (var a of arguments)
    r += a;
  return r;
}
print(argsTest(4, 5));

var closed = false;
var obj = {};
obj[Symbol.iterator] = function () {
  var i = 0;
  return {
    next: function () {
      return i < 3 ? { value: i++, done: false } : { value: undefined, done: true };
    },
    return: function () {
      closed = true;
      return { done: true };
    }
  };
};
s = '';
for (x of obj) {
  if (x === 1)
    break;
  s += x;
}
print(s + ':' + closed);

var out = '';
outer:
for (var a of [1, 2]) {
  for (var b of [3, 4]) {
    if (a === 1 && b === 4)
      continue outer;
    out += '' + a + b;
  }
}
print(out);

var closed2 = false;
var obj2 = {};
obj2[Symbol.iterator] = function () {
  var i = 0;
  return {
    next: function () {
      return i < 3 ? { value: i++, done: false } : { value: undefined, done: true };
    },
    return: function () {
      closed2 = true;
      return { done: true };
    }
  };
};
function returnFromLoop() {
  for (var z of obj2) {
    if (z === 1)
      return 'r';
  }
  return 'n';
}
print(returnFromLoop() + ':' + closed2);
