print("literal", 0n, 123n, -45n, 0x1Fn, 0b101n, 0o17n, 1_000n,
  typeof 1n, typeof 1);
print("arith", 1n + 2n, 10n - 3n, 7n * 6n, 7n / 2n, -7n / 2n, 7n % 3n,
  -7n % 3n, 2n ** 8n, 2n ** 0n);
print("cmp", 1n < 2n, 2n <= 2n, 3n > 2n, 2n >= 2n, 1n == 1, 1n === 1,
  1n === "1", 1n == true, 0n == false, 1n == "1", 1n == "1.0");
print("bit", 6n & 3n, 6n | 3n, 6n ^ 3n, ~5n, -1n & 3n, 1n << 5n, -8n >> 2n);
print("bool", Boolean(0n), Boolean(1n), Boolean(-1n));
print("str", String(255n), 255n.toString(16), -10n.toString(2),
  100000000000000000000n.toString());
print("num", Number(123n), Number(-1n), Number(9007199254740993n));
print("bigint", BigInt(123), BigInt("0x1f"), BigInt(true), BigInt(false),
  BigInt(""), BigInt("  -00042  "));
print("asint", BigInt.asIntN(8, 255n), BigInt.asIntN(8, 128n),
  BigInt.asUintN(8, -1n), BigInt.asUintN(0, 99n),
  BigInt.asIntN(64, 0xFFFFFFFFFFFFFFFFn));
print("object", Object(5n).valueOf(), Object.prototype.toString.call(5n),
  Object.prototype.toString.call(Object(5n)), String(Object(5n)),
  Object(5n) + 1n);
print("convert", 1n + "x", parseInt(10n), Number.parseInt(10n),
  Number(Object(5n)), BigInt({ valueOf: function () { return 6; } }));
print("rel", 1n < 1.5, 2n < 1e23, 99999999999999991611392n == 1e23);
try { BigInt("-0x1"); } catch (e) { print("signedhex", e.name); }
try { 1n + 1; } catch (e) { print("mixed", e.name); }
try { +1n; } catch (e) { print("unaryplus", e.name); }
try { 1n >>> 1n; } catch (e) { print("urshift", e.name); }
try { 1n / 0n; } catch (e) { print("divzero", e.name); }
try { JSON.stringify(1n); } catch (e) { print("json", e.name); }
try { JSON.stringify(Object(1n)); } catch (e) { print("jsonobj", e.name); }
try { BigInt.prototype.valueOf.call(1); } catch (e) {
  print("receiver", e.name);
}
try { new BigInt(1); } catch (e) { print("new", e.name); }
try { BigInt(1.5); } catch (e) { print("fraction", e.name); }
try { BigInt("1.5"); } catch (e) { print("badstring", e.name); }
var map = new Map();
map.set(1n, "one");
print("map", map.get(1n), map.has(1n), map.size);
