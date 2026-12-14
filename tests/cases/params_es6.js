function f(a = 1, b = a + 1) {
  return a + ':' + b + ':' + f.length + ':' + arguments.length;
}
print(f());
print(f(5));
print(f(5, 9));

function rest(a, ...tail) {
  return a + ':' + tail.join(',') + ':' + rest.length;
}
print(rest(1, 2, 3, 4));

function nested({a, b = 3}, [c, d, ...e]) {
  return [a, b, c, d, e.join('-')].join('|');
}
print(nested({a: 1}, [4, 5, 6, 7]));

function withRest({a, ...other}) {
  return a + ':' + Object.keys(other).join(',');
}
print(withRest({a: 1, b: 2, c: 3}));

function computed({[ 'x' + 1 ]: value}, [first, ...more]) {
  return value + ':' + first + ':' + more.length;
}
print(computed({x1: 8}, [9, 10, 11]));

function text([a, b]) {
  return a + b;
}
print(text('hi'));

var arrow = ({a, b = 2}) => a + b;
print(arrow({a: 5}));
var arrowRest = (head, ...tail) => head + ':' + tail.join('+');
print(arrowRest(1, 2, 3));

function unmapped(a = 1) {
  a = 5;
  return arguments[0];
}
print(unmapped(2));

var obj = {
  m(a = 2, ...rest) { return a + ':' + rest.length + ':' + this.base; },
  base: 7
};
print(obj.m(undefined, 1, 2));

class C {
  constructor(a = 1, ...rest) { this.value = a + ':' + rest.length; }
}
print(new C(undefined, 8, 9).value);
