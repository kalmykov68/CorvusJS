var a = [1, 2];
var b = [0, ...a, 3];
print(b.join(','));

var o = { a: 1, b: 2 };
var p = { x: 0, ...o, y: 3 };
print(p.x, p.a, p.b, p.y, Object.keys(p).join(','));

function f() { return [...arguments].join('-'); }
print(f(1, 2, 3));
print([...'ab'].join(','));
print([...{ 0: 'x', 1: 'y', length: 2, [Symbol.iterator]: Array.prototype[Symbol.iterator] }].join(','));
