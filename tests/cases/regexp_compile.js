function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

print('desc', RegExp.prototype.compile.name, RegExp.prototype.compile.length);
var r = /abc/ig;
print('same', r.compile('def') === r, r.source, r.flags, r.lastIndex, r.test('DEF'));
var r2 = /a/;
r2.lastIndex = 23;
print('from-re', r2.compile(/b/g) === r2, r2.source, r2.flags, r2.lastIndex);
var r3 = /a/i;
print('undefined', r3.compile() === r3, r3.source === new RegExp('').source, r3.flags === '');

var atomic = /test262/ig;
checkThrow('bad-pattern', function () { atomic.compile('?'); });
checkThrow('bad-quant', function () { atomic.compile('.{2,1}'); });
checkThrow('bad-flags-duplicate', function () { atomic.compile('', 'igi'); });
checkThrow('bad-flags-char', function () { atomic.compile('', 'w'); });
print('atomic', atomic.source, atomic.flags, atomic.test('TEsT262'));

var props = /a/g;
var sourceGets = 0;
Object.defineProperty(props, 'source', { get: function () { sourceGets += 1; return 'x'; } });
var target = /a/;
target.compile(props);
print('no-props', target.source, sourceGets);
checkThrow('re-flags-defined', function () { target.compile(/b/, ''); });

var imm = /initial/;
Object.defineProperty(imm, 'lastIndex', { value: 45, writable: false });
checkThrow('immutable-lastindex', function () { imm.compile(/updated/gi); });
print('immutable-state', imm.source, imm.flags, imm.lastIndex);

var symbol = Symbol('');
var keep = /./;
keep.lastIndex = 99;
checkThrow('symbol-pattern', function () { keep.compile(symbol); });
checkThrow('symbol-flags', function () { keep.compile('', symbol); });
print('keep', keep.source, keep.lastIndex);

var Sub = class extends RegExp {};
var sub = new Sub('a');
checkThrow('subclass', function () { sub.compile('b'); });
checkThrow('nonregexp-this', function () { RegExp.prototype.compile.call({}); });

var receiver = /a/;
Object.defineProperty(receiver, Symbol.match, {
  get: function () { receiver.compile('b'); }
});
print('recompile-split', receiver[Symbol.split]('abba').join('|'));
