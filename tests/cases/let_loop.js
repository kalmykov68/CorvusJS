var f = [];
for (let i = 0; i < 3; i++) {
  f.push(function () { return i; });
}
print(f[0](), f[1](), f[2]());

var g = [];
for (let i = 0; i < 4; i++) {
  if (i === 1) continue;
  g.push(() => i);
}
print(g[0](), g[1](), g[2]());

var h = [];
for (let k in { a: 1, b: 2 }) {
  h.push(function () { return k; });
}
print(h[0](), h[1]());

var updated = [];
for (let i = 0; i < 3; i++) {
  updated.push(() => i);
  i += 0;
}
print(updated[0](), updated[1](), updated[2]());
