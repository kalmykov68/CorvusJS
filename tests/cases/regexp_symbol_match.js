function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

print('desc', RegExp.prototype[Symbol.match].name,
  RegExp.prototype[Symbol.match].length);

var log = [];
var rx = {
  flags: 'g',
  lastIndex: 0,
  exec: function (s) {
    log.push(this === rx, s, this.lastIndex);
    if (this.lastIndex === 0) {
      this.lastIndex = 1;
      return { 0: 'a', index: 0 };
    }
    return null;
  }
};
var res = RegExp.prototype[Symbol.match].call(rx, 'abc');
print('generic-global', res.length, res[0], rx.lastIndex, log.join('|'));

log = [];
var rx2 = {
  get flags() { log.push('flags'); return ''; },
  get global() { throw new Error('global should not be read'); },
  lastIndex: 7,
  exec: function () { log.push('exec'); return { 0: 'z', index: 0 }; }
};
var res2 = RegExp.prototype[Symbol.match].call(rx2, 'abc');
print('flags-only', res2[0], res2.index, log.join('|'));

var rx3 = { flags: '', exec: function () { return null; } };
print('non-global-null', RegExp.prototype[Symbol.match].call(rx3, 'abc'));

var rx4 = { flags: 'g', lastIndex: 0, exec: function () { return { 0: 'x', index: 0 }; } };
checkThrow('exec-nonobject', function () {
  RegExp.prototype[Symbol.match].call({ flags: '', exec: function () { return 1; } }, 'x');
});
checkThrow('no-exec', function () {
  RegExp.prototype[Symbol.match].call({ flags: '' }, 'x');
});

var fallback = /b/;
Object.defineProperty(fallback, 'exec', { value: undefined });
print('builtin-fallback', fallback[Symbol.match]('abc')[0]);

print('global', 'aba'.match(/a/g).join('|'));
print('global-empty', /(?:)/g[Symbol.match]('ab').length);
print('unicode-empty', /^|\udf06/ug[Symbol.match]('\ud834\udf06').length);
print('unicode-infer', /\udf06/u[Symbol.match]('\ud834\udf06'));

var sticky = /a/y;
Object.defineProperty(sticky, 'lastIndex', { writable: false });
checkThrow('sticky-success-nonwritable', function () { sticky[Symbol.match]('a'); });
var sticky2 = /c/y;
Object.defineProperty(sticky2, 'lastIndex', { writable: false });
checkThrow('sticky-failure-nonwritable', function () { sticky2[Symbol.match]('abc'); });

var customMatch = {};
customMatch[Symbol.match] = function (s) { return 'custom:' + s; };
print('string-dispatch', 'abc'.match(customMatch));

print('primitive-dispatch', 'a1b'.match(1)[0]);
