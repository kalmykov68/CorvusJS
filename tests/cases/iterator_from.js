// Iterator.from / %WrapForValidIteratorPrototype% /
// GetIteratorFlattenable semantics: primitive handling, wrapper prototype,
// cached next, dynamic return forwarding, and proxy trap order.

function throwsName(fn) {
  try { fn(); return "no-throw"; }
  catch (e) { return e.name; }
}

print("primitives",
  throwsName(function () { Iterator.from(null); }),
  throwsName(function () { Iterator.from(undefined); }),
  throwsName(function () { Iterator.from(0); }),
  throwsName(function () { Iterator.from(0n); }),
  throwsName(function () { Iterator.from(true); }),
  throwsName(function () { Iterator.from(Symbol()); }));

Number.prototype[Symbol.iterator] = function* () {
  var i = 0;
  var target = this >>> 0;
  while (i < target) {
    yield i;
    ++i;
  }
};
print("array-from-number", Array.from(5).join(","));
print("from-number-primitive", throwsName(function () { Iterator.from(5); }));
print("from-number-object", Array.from(Iterator.from(new Number(5))).join(","));
print("from-string", Array.from(Iterator.from("ab")).join(","));

var originalStringIterator = String.prototype[Symbol.iterator];
var observed = [];
Object.defineProperty(String.prototype, Symbol.iterator, {
  configurable: true,
  get: function () {
    "use strict";
    observed.push(typeof this);
    return originalStringIterator;
  }
});
Iterator.from("");
Iterator.from(new String(""));
print("string-receiver", observed.join(","));
Object.defineProperty(String.prototype, Symbol.iterator, {
  value: originalStringIterator,
  writable: true,
  enumerable: false,
  configurable: true
});

function* fallbackGen() {
  yield 0;
  yield 1;
}
var nullIter = { [Symbol.iterator]: null, next: function () { return nullGen.next(); } };
var nullGen = fallbackGen();
print("fallback-null", Array.from(Iterator.from(nullIter)).join(","));
var undefIter = { [Symbol.iterator]: undefined, next: function () { return undefGen.next(); } };
var undefGen = fallbackGen();
print("fallback-undefined", Array.from(Iterator.from(undefIter)).join(","));
print("iterator-noncallable", throwsName(function () {
  Iterator.from({ [Symbol.iterator]: 0 });
}));
print("next-getter-throws", throwsName(function () {
  Iterator.from({ get next() { throw new RangeError("next"); } });
}));

var plain = {
  next: function () { return { done: true, value: undefined }; }
};
var wrap = Iterator.from(plain);
var wrapProto = Object.getPrototypeOf(wrap);
print("wrap-proto",
  wrapProto === Object.getPrototypeOf(Iterator.from(plain)),
  Object.getPrototypeOf(wrapProto) === Iterator.prototype,
  wrap instanceof Iterator,
  Symbol.iterator in wrap);

class SubIterator extends Iterator {}
print("sub-proto", Object.getPrototypeOf(SubIterator.from(plain)) === wrapProto);

function* identityGen() {
  yield 1;
}
var g = identityGen();
var arrIter = [1, 2][Symbol.iterator]();
print("identity", Iterator.from(g) === g, Iterator.from(arrIter) === arrIter);

var nextGets = 0;
var nextCalls = 0;
var counting = {
  get next() {
    nextGets++;
    var inner = (function* () {
      yield 1;
      yield 2;
    })();
    return function () {
      nextCalls++;
      return inner.next();
    };
  }
};
var countingWrap = Iterator.from(counting);
print("cache-create", nextGets, nextCalls);
print("cache-run", countingWrap.toArray().join(","), nextGets, nextCalls);

var seenArgs = -1;
var rawWrap = Iterator.from({
  next: function () {
    seenArgs = arguments.length;
    return 7;
  }
});
print("raw-next", rawWrap.next(1, 2), seenArgs);
var rawUndefWrap = Iterator.from({
  next: function () { return undefined; }
});
print("raw-undefined", rawUndefWrap.next());

var retArgs = -1;
var mutable = {
  next: function () { return { done: false, value: 1 }; },
  return: function () {
    retArgs = arguments.length;
    return { done: true, value: 42 };
  }
};
var mutableWrap = Iterator.from(mutable);
var firstReturn = mutableWrap.return(1, 2);
print("return-raw", firstReturn.done, firstReturn.value, retArgs);
mutable.return = null;
var nullReturn = mutableWrap.return("ignored");
print("return-null", nullReturn.done, nullReturn.value);
mutable.return = function () { return { done: true, value: 7 }; };
print("return-modified", mutableWrap.return().value);
mutable.return = 5;
print("return-noncallable", throwsName(function () { mutableWrap.return(); }));

var missingReturn = Iterator.from({
  next: function () { return { done: false }; }
}).return();
print("return-missing", missingReturn.done, missingReturn.value);

var nextMethod = wrap.next;
var returnMethod = wrap.return;
print("bad-this",
  throwsName(function () { nextMethod.call({}); }),
  throwsName(function () { returnMethod.call(0); }));
print("call-this", Iterator.from.call(null, plain) instanceof Iterator);

var log = [];
var proxy = new Proxy({
  next: function () { return { done: true, value: undefined }; }
}, {
  get: function (target, key, receiver) {
    log.push(typeof key === "symbol" ? "get:sym" : "get:" + key);
    return Reflect.get(target, key, receiver);
  },
  getPrototypeOf: function (target) {
    log.push("getPrototypeOf");
    return Reflect.getPrototypeOf(target);
  }
});
var proxyWrap = Iterator.from(proxy);
print("proxy-log", log.join(","));
proxyWrap.next();
print("proxy-after-next", log.join(","));
