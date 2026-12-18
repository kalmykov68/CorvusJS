print("finite", Number.isFinite(NaN), Number.isFinite(Infinity),
  Number.isFinite(-Infinity), Number.isFinite("1"), Number.isFinite(undefined));
print("nan", Number.isNaN(NaN), Number.isNaN(undefined), Number.isNaN("NaN"),
  Number.isNaN(1));
print("integer", Number.isInteger(-0), Number.isInteger(-5),
  Number.isInteger(5.0), Number.isInteger(-5.5), Number.isInteger(Infinity));
print("safe", Number.isSafeInteger(-9007199254740991),
  Number.isSafeInteger(9007199254740992),
  Number.isSafeInteger(-Infinity), Number.isSafeInteger(1.2));
print("parse", Number.parseInt("  -42px"), Number.parseInt("11", 2),
  Number.parseInt("z", 36), Number.parseFloat("-1.25e2x"),
  Number.parseFloat("x"));
print("consts", Number.MAX_SAFE_INTEGER + 1 === 9007199254740992,
  Number.MIN_SAFE_INTEGER === -9007199254740991,
  Number.EPSILON === 2.220446049250313e-16);
print("trunc", Math.trunc(4.7), Math.trunc(-4.7), Math.trunc(0.5),
  Object.is(Math.trunc(-0.5), -0));
print("sign", Math.sign(-10), Math.sign(10), Object.is(Math.sign(-0), -0),
  Number.isNaN(Math.sign(NaN)));
print("cbrt", Math.cbrt(-27), Math.cbrt(8), Math.cbrt(0));
print("clz32", Math.clz32(0), Math.clz32(1), Math.clz32(-2147483648),
  Math.clz32(-1));
print("imul", Math.imul(-1, 8), Math.imul(4294967295, 5),
  Math.imul(2, 4), Math.imul(0, 5));
print("fround", Math.fround(1.5), Math.fround(1.337).toFixed(9),
  Math.fround(Infinity));
print("hypot", Math.hypot(3, 4, 12), Math.hypot(-3, -4), Math.hypot(),
  Math.hypot(NaN, Infinity), Number.isNaN(Math.hypot(NaN, 1)));
print("expm1", Math.expm1(0), Math.expm1(1).toFixed(6),
  Math.expm1(-1).toFixed(6));
print("log1p", Math.log1p(0), Math.log1p(1).toFixed(6),
  Math.log1p(-0.5).toFixed(6));
print("logs", Math.log2(1024), Math.log10(1000), Math.log2(1),
  Math.log10(1));
print("hyper", Math.acosh(2).toFixed(6), Math.asinh(1).toFixed(6),
  Math.atanh(0.5).toFixed(6), Math.cosh(1).toFixed(6),
  Math.sinh(1).toFixed(6), Math.tanh(1).toFixed(6));
print("hyper2", Math.acosh(1), Math.asinh(0), Math.atanh(0), Math.cosh(0),
  Math.sinh(0), Math.tanh(0));
