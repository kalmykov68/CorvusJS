var ai = Array.prototype[Symbol.iterator];
print('array-identity', ai === Array.prototype.values);
print('array-name', ai.name, ai.length);
print('string-name', String.prototype[Symbol.iterator].name,
  String.prototype[Symbol.iterator].length);
print('regexp-names',
  RegExp.prototype[Symbol.match].name,
  RegExp.prototype[Symbol.replace].name,
  RegExp.prototype[Symbol.search].name,
  RegExp.prototype[Symbol.split].name,
  RegExp.prototype[Symbol.matchAll].name);
print('regexp-lengths',
  RegExp.prototype[Symbol.match].length,
  RegExp.prototype[Symbol.replace].length,
  RegExp.prototype[Symbol.search].length,
  RegExp.prototype[Symbol.split].length,
  RegExp.prototype[Symbol.matchAll].length);
