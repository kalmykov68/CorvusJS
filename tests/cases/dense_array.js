var a = [1, 2, 3];
print(a.length, a[0], a[2]);
a.length = 1;
print(a.length, a[2], 2 in a);
a.length = 3;
print(a.length, a[1], 1 in a, a[2]);
a[1] = 9;
print(a[1]);
delete a[1];
print(1 in a, a[1]);
Array.prototype[1] = 7;
print(a[1], 1 in a);
delete Array.prototype[1];

var b = [1];
b.foo = 'x';
print(Object.keys(b).join(','));

var c = [];
c[100000] = 1;
print(c.length, c[100000], c[0]);

var d = [1, 2];
Object.defineProperty(d, '0', {value: 5, writable: false, enumerable: false, configurable: false});
print(d[0], Object.keys(d).join(','));
d[0] = 6;
print(d[0]);

var e = [1, 2];
Object.freeze(e);
e[0] = 3;
e[2] = 4;
print(e[0], e[2], e.length);

var f = [];
f[0] = 1;
f[2] = 3;
print(f.length, 1 in f, f[1], f[2], Object.keys(f).join(','));

var g = [1];
Object.preventExtensions(g);
g[0] = 5;
g[1] = 2;
print(g[0], g[1], g.length);

var h = [];
h.length = 2;
Object.preventExtensions(h);
h[1] = 3;
print(h[1], h.length);

print(JSON.stringify([1, , 3]));
print(Object.getOwnPropertyNames([1, 2]).join(','));
