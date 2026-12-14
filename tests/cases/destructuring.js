print(typeof hoisted);
var [hoisted, second = 2, ...tail] = [1, undefined, 3, 4];
print(hoisted + ':' + second + ':' + tail.join(','));

let {a, b: {c = 9} = {}, ...other} = {a: 1, b: {}, x: 2, y: 3};
print(a + ':' + c + ':' + Object.keys(other).join(','));

const [p, [q, r = 7]] = [4, [5]];
print(p + q + ':' + r);

var box = [0, 0];
[box[0], box[1]] = [8, 9];
print(box.join(':'));

var o = {};
({a: o.v, b: o.w = 6} = {a: 4});
print(o.v + ':' + o.w);

var target = [0, 0];
var result = ([target[0], target[1]] = [10, 11]);
print(result.join(',') + '|' + target.join(','));

var defaults = {};
({x: defaults.a = 5, y: defaults.b = 6} = {});
print(defaults.a + ':' + defaults.b);

try {
  throw {code: 7, info: [8, 9]};
} catch ({code, info: [first, last]}) {
  print('catch:' + code + ':' + first + ':' + last);
}

for (let [x, y] = [0, 1]; x < 3; x++)
  print('loop:' + x + ':' + y);

for (var [letter] in {abc: true})
  print('for-in:' + letter);

function nested({a: {b = 2} = {}} = {}) {
  return b;
}
print(nested() + ':' + nested({a: {b: 11}}));
