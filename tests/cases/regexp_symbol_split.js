function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

print('desc', RegExp.prototype[Symbol.split].name,
  RegExp.prototype[Symbol.split].length);
print('basic', 'a,b,c'.split(/,/).join('|'));
print('captures', 'a1b2c'.split(/(\d)/).join('|'));
print('empty-re', 'ab'.split(/(?:)/).join('|'));
print('lazy', /a*?/[Symbol.split]('ab').join('|'));
print('greedy', /a*/[Symbol.split]('ab').join('|'));
print('limit', 'a,b,c'.split(/,/, 2).join('|'));
print('limit0', 'a,b,c'.split(/,/, 0).length);
print('limit-neg', 'a,b,c'.split(/,/, -1).length);
print('empty-string', ''.split(/,/).length, ''.split(/(?:)/).length,
  ''.split(/x/).length);
print('trailing', 'a,b,'.split(/,/).join('|'));
print('undefined-capture', 'a<B>c</B>'.split(/<(\/)?([^<>]+)>/).map(function (x) {
  return x === undefined ? 'U' : x;
}).join('|'));

var seen = [];
function MyRe(pattern, flags) {
  seen.push(pattern === rx, flags);
  return new RegExp(pattern, flags);
}
MyRe[Symbol.species] = MyRe;
var rx = /a/g;
rx.constructor = MyRe;
print('species', rx[Symbol.split]('aa').join('|'), seen.join('|'));

var flagsLog = [];
var species = {
  lastIndex: 0,
  exec: function (s) {
    if (this.lastIndex === 1) return { 0: '', index: 1, length: 1 };
    return null;
  }
};
function SplitCtor(pattern, flags) {
  flagsLog.push('ctor');
  return species;
}
SplitCtor[Symbol.species] = SplitCtor;
var obj = {
  constructor: SplitCtor,
  get flags() { flagsLog.push('flags'); return ''; },
  get unicode() { flagsLog.push('unicode'); return true; }
};
var splitter = RegExp.prototype[Symbol.split].call(obj, 'abc');
print('generic', splitter.join('|'), flagsLog.join('|'));

var sep = 1;
Object.defineProperty(Number.prototype, Symbol.split, {
  get: function () { throw new Error('should not be read'); }
});
try {
  print('primitive', 'a1b'.split(sep).join('|'));
} finally {
  delete Number.prototype[Symbol.split];
}

var receiver = {
  toString: function () { throw new Error('receiver toString called'); }
};
var custom = {};
custom[Symbol.split] = function (s, limit) {
  return s === receiver ? 'custom:' + limit : 'wrong-this';
};
print('this-passthrough', String.prototype.split.call(receiver, custom, 5));

checkThrow('nonobject-this', function () {
  RegExp.prototype[Symbol.split].call(1, 'a');
});
