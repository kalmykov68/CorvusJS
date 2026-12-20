print("species", Array[Symbol.species] === Array,
  Promise[Symbol.species] === Promise, RegExp[Symbol.species] === RegExp);

class A extends Array {}
var a = new A();
a.push(1, 2, 3);
var mapped = a.map(function (x) { return x * 2; });
var filtered = a.filter(function (x) { return x > 1; });
var sliced = a.slice(1);
var concatenated = a.concat([4]);
var spliced = a.splice(0, 1);
var flat = a.flat();
var flatMap = a.flatMap(function (x) { return [x, x]; });
print("subclass", mapped instanceof A, filtered instanceof A,
  sliced instanceof A, concatenated instanceof A, spliced instanceof A,
  flat instanceof A, flatMap instanceof A, mapped.length, filtered.length);

function C(n) { this.n = n; }
C[Symbol.species] = C;
var x = [1, 2, 3];
x.constructor = C;
var custom = x.map(function (v) { return v + 1; });
print("custom", custom instanceof Array, custom.n, custom.length, custom[0],
  custom[2]);
var customFilter = x.filter(function (v) { return v > 1; });
print("customfilter", customFilter.n, customFilter.length);

var forEachCalls = 0;
function F(n) { forEachCalls++; this.n = n; }
F[Symbol.species] = F;
x.constructor = F;
x.forEach(function () {});
x.every(function () { return true; });
x.some(function () { return false; });
print("nospecies", forEachCalls);

function D(n) { this.n = n; }
D[Symbol.species] = null;
x.constructor = D;
var fallback = x.filter(function (v) { return v > 1; });
print("nullspecies", fallback instanceof Array, fallback instanceof D,
  fallback.length);

function E(n) { this.n = n; }
E[Symbol.species] = {};
x.constructor = E;
try { x.map(function (v) { return v; }); print("badspecies no"); }
catch (e) { print("badspecies", e instanceof TypeError); }

class P extends Promise {}
var p = new P(function (resolve) { resolve(1); });
var q = p.then(function (v) { return v + 1; });
print("promise", q instanceof P, q instanceof Promise);
