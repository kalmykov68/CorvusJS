function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

print('desc', RegExp.prototype[Symbol.replace].name,
  RegExp.prototype[Symbol.replace].length);

print('basic', 'abc'.replace(/b/, 'X'));
print('global', 'aaa'.replace(/a/g, 'X'));
print('captures', 'abc'.replace(/(b)/, '[$1]'));
print('unmatched', 'abc'.replace(/(x)?b/, '[$1]'));
print('named', 'abc'.replace(/(?<g>b)/, '[$<g>]'));
print('subst', 'abc'.replace(/b/, "[$&|$`|$'|$$]"));
print('digits', 'abc'.replace(/(b)/, '[$1|$01|$2|$0|$99]'));
print('missing-group', 'abc'.replace(/b/, '[$<x>]'));
print('named-missing', 'abc'.replace(/(?<g>b)?c/, '[$<g>]'));
print('functional', 'abc'.replace(/b/g, function (m, off, s) {
  return m + off + s;
}));
print('functional-named', JSON.stringify('abc'.replace(/(?<g>b)/, function (m, c, off, s, groups) {
  return m + c + off + s + groups.g;
})));

var log = [];
var rx = {
  flags: 'g',
  lastIndex: 9,
  exec: function (s) {
    log.push(this === rx, s, this.lastIndex);
    if (this.lastIndex === 0) {
      this.lastIndex = 1;
      return { 0: 'a', index: 0, length: 1 };
    }
    return null;
  }
};
print('generic-global', RegExp.prototype[Symbol.replace].call(rx, 'abc', 'X'),
  rx.lastIndex, log.join('|'));

var rx2 = {
  flags: '',
  exec: function () { return { 0: 'b', index: 1, length: 1 }; }
};
print('generic-nonglobal', RegExp.prototype[Symbol.replace].call(rx2, 'abc', 'X'));

var rx3 = {
  flags: '',
  exec: function () {
    return {
      0: 'b', index: 1, length: 3,
      1: 'B', 2: undefined,
      groups: { x: 'X', u: undefined }
    };
  }
};
print('generic-captures', RegExp.prototype[Symbol.replace].call(rx3, 'abc',
  '[$1|$2|$<x>|$<u>|$<none>]'));

var rx4 = {
  flags: '',
  exec: function () { return { 0: 'b', index: -5, length: 1 }; }
};
print('clamp-neg', RegExp.prototype[Symbol.replace].call(rx4, 'abc', 'X'));
var rx5 = {
  flags: '',
  exec: function () { return { 0: 'b', index: 99, length: 1 }; }
};
print('clamp-hi', RegExp.prototype[Symbol.replace].call(rx5, 'abc', 'X'));
checkThrow('exec-nonobject', function () {
  RegExp.prototype[Symbol.replace].call({ flags: '', exec: function () { return 1; } }, 'x', 'y');
});

print('empty-global', 'ab'.replace(/(?:)/g, '-'));
print('unicode-empty', /^|\udf06/ug[Symbol.replace]('\ud834\udf06', '-'));

var saved0 = Array.prototype[0];
Object.defineProperty(Array.prototype, 0, {
  get: function () { throw new Error('0 getter'); },
  set: function () { throw new Error('0 setter'); },
  configurable: true
});
try {
  print('poisoned', /(a)/[Symbol.replace]('1a2', '$1b'));
} finally {
  if (saved0 === undefined) {
    delete Array.prototype[0];
  } else {
    Object.defineProperty(Array.prototype, 0, { value: saved0, writable: true, enumerable: true, configurable: true });
  }
}

print('canonical-flags', new RegExp('.', 'iyg').toString());
