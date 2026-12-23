var events = [];
function iterable(values) {
  var i = 0;
  return {
    [Symbol.iterator]() {
      return {
        next() {
          events.push('next');
          if (i < values.length) {
            var v = values[i++];
            return { value: v, done: false };
          }
          return { value: undefined, done: true };
        },
        return() {
          events.push('return');
          return {};
        }
      };
    }
  };
}

var [a, , b = 20] = iterable([1, 2, undefined, 4]);
print('proto', a, b, events.join(','));

events = [];
var [first, ...tail] = iterable([5, 6, 7]);
print('rest', first, tail.join('|'), events.join(','));

events = [];
var exhausted = iterable([9]);
var [only, missing] = exhausted;
print('done', only, missing, events.join(','));

events = [];
var [] = iterable([1]);
print('empty-close', events.join(','));

events = [];
try {
  var [bad = (function () { throw 'default-error'; })()] = {
    [Symbol.iterator]() {
      return {
        next() { events.push('next'); return { value: undefined, done: false }; },
        return() { events.push('return'); throw 'return-error'; }
      };
    }
  };
} catch (e) {
  print('close-suppress', e, events.join(','));
}

events = [];
var storeTarget = Object.defineProperty({}, 'p', {
  set() { events.push('set'); throw 'store-error'; }
});
try {
  [storeTarget.p] = {
    [Symbol.iterator]() {
      return {
        next() { events.push('next'); return { value: 1, done: false }; },
        return() { events.push('return'); return null; }
      };
    }
  };
} catch (e) {
  print('abrupt-close', e, events.join(','));
}

events = [];
var target = Object.defineProperty({}, 'q', {
  set(v) { events.push('set:' + v); }
});
var src = {};
src[Symbol.iterator] = function () {
  return {
    next() { events.push('next'); return { value: undefined, done: true }; },
    return() { events.push('return'); return {}; }
  };
};
[target.q] = src;
print('done-close-skip', events.join(','));

var keyCount = 0;
var source = { a: 1, b: 2, c: 3 };
var picked, restObj;
({ [ (keyCount++, 'a') ]: picked, ...restObj } = source);
print('key-once', keyCount, picked, Object.keys(restObj).join(','));

var sym = Symbol('rest');
var symSource = { x: 1 };
symSource[sym] = 99;
Object.defineProperty(symSource, 'hidden', { value: 5, enumerable: false });
var symRest, xVal;
({ x: xVal, ...symRest } = symSource);
print('obj-rest', xVal, Object.keys(symRest).join(','),
  Object.getOwnPropertySymbols(symRest).length, symRest[sym]);

var strRest;
({ ...strRest } = 'ab');
print('str-rest', strRest[0] + strRest[1], strRest instanceof Object);

class Base {}
class Derived extends Base {
  run(values) {
    [super.one, super['two']] = values;
    return [this.one, this.two];
  }
}
var d = new Derived();
var superVals = d.run([11, 22]);
print('super-target', superVals.join(','));

var disposed = [];
for (using resource = {
  [Symbol.dispose]() { disposed.push('head'); }
}; disposed.length === 0;) {
  disposed.push('body');
}
print('using-for', disposed.join(','));

disposed = [];
try {
  for (using r1 = { [Symbol.dispose]() { disposed.push('r1'); } },
             r2 = (function () { throw 'init-error'; })(); false;) {}
} catch (e) {
  print('using-for-init', e, disposed.join(','));
}

disposed = [];
for (using item of [
  { id: 1, [Symbol.dispose]() { disposed.push('d' + this.id); } },
  { id: 2, [Symbol.dispose]() { disposed.push('d' + this.id); } }
]) {
  disposed.push('b' + item.id);
}
print('using-for-of', disposed.join(','));

(async function () {
  disposed = [];
  for (await using item of [
    { id: 1, async [Symbol.asyncDispose]() { disposed.push('ad' + this.id); } },
    { id: 2, async [Symbol.asyncDispose]() { disposed.push('ad' + this.id); } }
  ]) {
    disposed.push('ab' + item.id);
  }
  print('await-using-for-of', disposed.join(','));
})().catch(function (e) { print('unexpected', e); });
