// Error and NativeError constructors use newTarget.prototype, so class
// subclassing preserves instanceof and instanceof Error, while toString
// yields [object Error] for all error kinds.

class CustomError extends Error {}
class CustomTypeError extends TypeError {
  constructor(message) {
    super(message);
  }
}

var e = new CustomError("custom");
var te = new CustomTypeError("native");

print("custom",
  e instanceof CustomError,
  e instanceof Error,
  Object.getPrototypeOf(e) === CustomError.prototype,
  e.message);
print("native",
  te instanceof CustomTypeError,
  te instanceof TypeError,
  te instanceof Error,
  te.message);
print("tags",
  Object.prototype.toString.call(e),
  Object.prototype.toString.call(te));
