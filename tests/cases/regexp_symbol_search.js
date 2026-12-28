function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

print('desc', RegExp.prototype[Symbol.search].name,
  RegExp.prototype[Symbol.search].length);
print('basic', /b/[Symbol.search]('abc'));
print('none', /x/[Symbol.search]('abc'));

var log = [];
var rx = {
  lastIndex: 5,
  exec: function (s) {
    log.push(this === rx, s, this.lastIndex);
    this.lastIndex = 3;
    return { 0: 'b', index: 1 };
  }
};
print('generic', RegExp.prototype[Symbol.search].call(rx, 'abc'),
  rx.lastIndex, log.join('|'));

var rx2 = {
  lastIndex: 0,
  exec: function () { this.lastIndex = 7; return null; }
};
print('restore-null', RegExp.prototype[Symbol.search].call(rx2, 'abc'),
  rx2.lastIndex);

var rx3 = {
  lastIndex: 0,
  exec: function () { return { index: '2' }; }
};
print('index-value', RegExp.prototype[Symbol.search].call(rx3, 'abc'));

var rx4 = {
  lastIndex: 5,
  exec: function () { return null; }
};
Object.defineProperty(rx4, 'lastIndex', { value: 5, writable: false });
checkThrow('nonwritable-set', function () {
  RegExp.prototype[Symbol.search].call(rx4, 'abc');
});
var rx5 = {
  lastIndex: 0,
  exec: function () { return { index: 0 }; }
};
Object.defineProperty(rx5, 'lastIndex', { value: 0, writable: false });
print('nonwritable-zero', RegExp.prototype[Symbol.search].call(rx5, 'abc'));

var custom = {};
custom[Symbol.search] = function (s) {
  return this === custom ? 'custom:' + s : 'wrong-this';
};
print('string-dispatch', 'abc'.search(custom));

Object.defineProperty(Number.prototype, Symbol.search, {
  get: function () { throw new Error('should not be read'); },
  configurable: true
});
try {
  print('primitive', 'a1b'.search(1));
} finally {
  delete Number.prototype[Symbol.search];
}

var receiver = {
  toString: function () { throw new Error('receiver toString called'); }
};
var custom2 = {};
custom2[Symbol.search] = function (s) { return s === receiver ? 'this-ok' : 'wrong'; };
print('this-passthrough', String.prototype.search.call(receiver, custom2));
