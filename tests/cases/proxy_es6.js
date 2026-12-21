var target = { a: 1, b: 2 };
var p = new Proxy(target, {
  get: function (t, k) { return k === "a" ? 10 : t[k]; },
  set: function (t, k, v) { t[k] = v * 2; return true; },
  has: function (t, k) { return k === "x" || k in t; },
  deleteProperty: function (t, k) { delete t[k]; return true; },
  ownKeys: function () { return ["a", "b"]; },
  getOwnPropertyDescriptor: function (t, k) {
    return { value: t[k], writable: true, enumerable: true, configurable: true };
  }
});
print("get", p.a, p.b);
p.c = 3;
print("set", target.c);
print("has", "x" in p, "a" in p);
print("keys", Object.keys(p).join(","));
print("del", delete p.a, target.a);
var proto = new Proxy({}, { getPrototypeOf: function () { return Array.prototype; } });
print("proto", Object.getPrototypeOf(proto) === Array.prototype);
var extTarget = {};
Object.preventExtensions(extTarget);
var ext = new Proxy(extTarget, { isExtensible: function () { return false; } });
print("ext", Object.isExtensible(ext));
var f = new Proxy(function (x) { return x + 1; }, {
  apply: function (t, th, a) { return t(a[0]) * 2; }
});
print("apply", f(3));
var C = new Proxy(function (x) { this.x = x; }, {
  construct: function (t, a) { return { y: a[0] }; }
});
print("construct", new C(7).y);
var r = Proxy.revocable({ z: 1 }, {});
print("revoke", r.proxy.z, typeof r.revoke);
r.revoke();
try { r.proxy.z; } catch (e) { print("revoked", e.name); }
