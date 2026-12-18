print("bin", 0b1010, "oct", 0o755);
print("num", Number.isFinite(1), Number.isFinite("1"), Number.isNaN(NaN),
  Number.isNaN("x"));
print("int", Number.isInteger(5), Number.isInteger(5.5),
  Number.isSafeInteger(9007199254740991),
  Number.isSafeInteger(9007199254740992));
print("consts", Number.MAX_SAFE_INTEGER, Number.MIN_SAFE_INTEGER);
print("parse", Number.parseInt("0x10"), Number.parseFloat("1.5px"));
print("math", Math.trunc(-1.9), Math.sign(-3), Math.cbrt(27), Math.clz32(1),
  Math.imul(2, 4), Math.hypot(3, 4));
print("math2", Math.log2(8), Math.log10(100), Math.expm1(0), Math.log1p(0),
  Math.fround(1));
print("str", "abc".includes("b"), "abc".startsWith("ab"),
  "abc".endsWith("bc"), "ab".repeat(2));
print("cp", "😀".codePointAt(0), "A".codePointAt(0));
print("pad", "5".padStart(3, "0"), "5".padEnd(3, "0"));
print("raw", String.raw`a\n${1}b`);
