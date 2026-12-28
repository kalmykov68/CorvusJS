var it = /a/g[Symbol.matchAll]('baab');
var out = [];
for (var m of it) out.push(m[0] + ':' + m.index);
print('global', out.join(','));

var it2 = /a/[Symbol.matchAll]('baab');
var out2 = [];
for (var m2 of it2) out2.push(m2[0] + ':' + m2.index);
print('nonglobal', out2.join(','));
print('done', it2.next().done);

print('empty', Array.from(/(?:)/g[Symbol.matchAll]('ab')).map(function (m) {
  return m.index;
}).join(','));
print('unicode-empty', Array.from(/^|\udf06/ug[Symbol.matchAll]('\ud834\udf06')).length);

var calls = [];
function MyRe(pattern, flags) {
  calls.push(pattern === rx, flags);
  return new RegExp(pattern, flags);
}
MyRe[Symbol.species] = MyRe;
var rx = /a/g;
rx.lastIndex = 1;
rx.constructor = MyRe;
var it3 = rx[Symbol.matchAll]('baab');
print('species', calls.join('|'), it3.next().value.index, rx.lastIndex);
print('matchAll-string', 'baab'.matchAll(/a/g).next().value[0]);

var matcher = {
  lastIndex: 0,
  exec: function () {
    if (this.lastIndex === 0) {
      this.lastIndex = 1;
      return { 0: 'x', index: 0 };
    }
    return null;
  }
};
function GenericCtor() { return matcher; }
GenericCtor[Symbol.species] = GenericCtor;
var generic = {
  flags: 'g',
  lastIndex: 0,
  constructor: GenericCtor
};
var it4 = RegExp.prototype[Symbol.matchAll].call(generic, 'xa');
print('generic', it4.next().value[0], generic.lastIndex, it4.next().done);

var flagsLog = [];
var obj = {
  flags: 'g',
  lastIndex: 0,
  get constructor() { flagsLog.push('ctor'); return RegExp; },
  exec: function () { return null; }
};
print('constructor-get', RegExp.prototype[Symbol.matchAll].call(obj, 'a') instanceof Object,
  flagsLog.length);
