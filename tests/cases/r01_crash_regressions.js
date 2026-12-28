// R-01 regression coverage: previously crashing paths must complete normally.

// RegExp symbol methods: missing string arg and non-object receivers.
print('regexp-match-nonobj', (function () {
  try { RegExp.prototype[Symbol.match].call(undefined); return 'no'; }
  catch (e) { return e.name; }
})());
print('regexp-match-undef', String(RegExp.prototype[Symbol.match].call(/b/, undefined)));
print('regexp-search-undef', RegExp.prototype[Symbol.search].call(/b/, undefined));
print('regexp-split-undef', RegExp.prototype[Symbol.split].call(/b/, undefined).join('|'));
print('regexp-replace-undef', RegExp.prototype[Symbol.replace].call(/b/, undefined, 'x'));

// JSON.stringify getter deleting another property must not corrupt iteration.
var obj = {
  get a() { delete this.b; return 1; },
  b: 2
};
print('json-stringify-delete', JSON.stringify(obj));

// JSON.parse reviver mutating via Proxy (reviver checks visitedOther).
var proxyLog = [];
var objectProxy = new Proxy({ length: 0, other: 0 }, {});
var injectProxy = function (name, val) {
  if (name === 'other') proxyLog.push('other');
  this[1] = objectProxy;
  return val;
};
JSON.parse('[null, null]', injectProxy);
print('json-reviver-proxy', proxyLog.join(','));

// Iterator helper helper.next() re-entrancy must throw TypeError.
var calls = 0;
function* gen() { while (true) { calls++; yield; } }
var helper = gen().filter(function () { helper.next(); });
try { helper.next(); print('helper-reentrant', 'no-throw'); }
catch (e) { print('helper-reentrant', e.name, calls); }

// Tail call through identifier named eval that is NOT built-in eval.
print('tco-eval-shadow', (function () {
  var count = 0;
  function f(n) {
    'use strict';
    if (n === 0) { count += 1; return; }
    return eval(n - 1);
  }
  var eval = f;
  f(100000);
  return count;
})());

// Custom Symbol.hasInstance inside a function with lexical declarations.
print('has-instance-lexical', (function () {
  function Test() {}
  Object.defineProperty(Test, Symbol.hasInstance, { writable: true, value: () => false });
  function y() { let r = ({} instanceof Test); return r; }
  return y();
})());

// for-of return cleanup: IteratorClose throw must not be caught by inner catch,
// and the inner finally must run once.
var closeLog = [];
function testClose() {
  var iterable = {};
  iterable[Symbol.iterator] = function () {
    return {
      next() { return { done: false }; },
      return() { closeLog.push('return'); throw 42; }
    };
  };
  try {
    (function () {
      for (var x of iterable) {
        try { return; }
        catch (e) { closeLog.push('catch'); }
        finally { closeLog.push('finally'); }
      }
    })();
  } catch (e) {
    closeLog.push('outer:' + e);
  }
}
testClose();
print('for-of-close', closeLog.join(','));

// Exception from inline finally must skip same try's catch but be caught outside.
print('finally-outer-catch', (function () {
  function f() {
    try { try { return 1; } finally { throw 2; } }
    catch (e) { return 'caught:' + e; }
  }
  return f();
})());
print('finally-own-catch-skip', (function () {
  function f() {
    try { return 1; } catch (e) { return 'own-catch'; } finally { throw 3; }
  }
  try { f(); } catch (e) { return 'outer:' + e; }
})());

// Proxy ToPrimitive receiver.
print('proxy-to-primitive', (function () {
  var seen;
  var obj = { [Symbol.toPrimitive]: function (hint) { seen = this; return 7; } };
  var p = new Proxy(obj, {});
  var res = Number(p);
  return res + ':' + (seen === p);
})());

// Generic Array.prototype.toString with join reading arguments.length.
print('array-to-string-join', Array.prototype.toString.call({
  join: function () { return 'n=' + arguments.length; }
}));

// Catchable stack overflow instead of native crash.
print('recursion-range', (function () {
  function f() { return f(); }
  try { f(); return 'no'; } catch (e) { return e.name; }
})());

// Per-iteration let bindings after renew-lex-scope fix.
var closures = [];
for (let i = 0; i < 3; i++) closures.push(function () { return i; });
print('let-closures', closures.map(function (f) { return f(); }).join(','));
var total = 0;
for (let a = 0; a < 5; a++) for (let b = 0; b < 4; b++) total += a * 4 + b;
print('nested-let', total);
