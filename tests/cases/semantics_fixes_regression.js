// Regression tests for live Set.difference mutation, Promise.any([])
// AggregateError rejection, Proxy descriptor cache cap, and Map.groupBy
// iterator-close exception preservation.

// Set.prototype.difference: the spec snapshots this's [[SetData]] into
// resultSetData before calling other.has(), so deleting an element of this
// during has() does not remove it from the already captured snapshot.
let s = new Set([1, 2, 3]);
let other = {
  size: 3,
  has(v) {
    if (v === 1) s.delete(2);
    return false;
  },
  keys() { throw new Error('unused'); }
};
print('differenceSnapshot', Array.from(s.difference(other)).join(','));

// Overridden AggregateError throwing during Promise.any([]) must reject the
// returned promise instead of throwing synchronously.
let OrigAggregateError = globalThis.AggregateError;
let threwSync = false;
let resultPromise = null;
globalThis.AggregateError = function () {
  throw new RangeError('agg boom');
};
try {
  resultPromise = Promise.any([]);
} catch (e) {
  threwSync = true;
}
globalThis.AggregateError = OrigAggregateError;
print('anySyncThrow', threwSync, resultPromise instanceof Promise);
resultPromise.catch(function (e) {
  print('anyAsyncReject', e.name, e.message);
});

// Mass descriptor reads on a Proxy with dynamic keys exercise cache eviction.
let descCalls = 0;
let target = {};
let proxy = new Proxy(target, {
  getOwnPropertyDescriptor: function (t, k) {
    descCalls++;
    return { value: 'v:' + k, writable: true, enumerable: true,
      configurable: true };
  }
});
let okCount = 0;
let firstDesc = null;
for (let i = 0; i < 1000; i++) {
  let d = Object.getOwnPropertyDescriptor(proxy, 'k' + i);
  if (d && d.value === 'v:k' + i) okCount++;
  if (i === 0) firstDesc = d;
}
let firstAgain = Object.getOwnPropertyDescriptor(proxy, 'k0');
print('proxyDesc', descCalls, okCount, firstAgain.value, firstDesc.value);

// Map.groupBy must preserve the original callback error even if iterator
// return() also throws.
let source = {
  [Symbol.iterator]() {
    return {
      next() { return { value: 1, done: false }; },
      return() { throw new SyntaxError('close boom'); }
    };
  }
};
try {
  Map.groupBy(source, function () { throw new RangeError('cb boom'); });
} catch (e) {
  print('groupByOrig', e.name, e.message);
}

// AggregateError closes the errors iterator when iteration throws.
let aggClose = [];
let aggIter = {
  [Symbol.iterator]() {
    let step = 0;
    return {
      next() {
        step++;
        if (step === 1) return { value: 1, done: false };
        throw new RangeError('iter boom');
      },
      return() {
        aggClose.push('closed');
        return { done: true };
      }
    };
  }
};
try {
  new AggregateError(aggIter, 'msg');
} catch (e) {
  print('aggIterClose', e.name, e.message, aggClose.join(','));
}

// Intl.NumberFormat.prototype.formatToParts converts the argument once.
let nfValueOfCalls = 0;
let nfInput = {
  valueOf() {
    nfValueOfCalls++;
    return 1234.5;
  }
};
let nfName = new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'name'
});
let nfParts = nfName.formatToParts(nfInput);
print('nfPartsValueOf', nfValueOfCalls,
  nfParts.some(function (p) { return p.type === 'currency'; }));

// minimumIntegerDigits applies to scientific and significant-digits formats.
print('nfMinIntSci', new Intl.NumberFormat('en-US', {
  notation: 'scientific', minimumIntegerDigits: 3
}).format(5));
print('nfMinIntSig', new Intl.NumberFormat('en-US', {
  minimumSignificantDigits: 3, maximumSignificantDigits: 3,
  minimumIntegerDigits: 3
}).format(5));
print('nfExceptZeroNaN', new Intl.NumberFormat('en-US', {
  signDisplay: 'exceptZero'
}).format(NaN));
print('nfPercentUnit', new Intl.NumberFormat('en-US', {
  style: 'percent', unit: 'meter'
}).format(0.5));

// BigInt and BigInt wrapper entries are ignored in JSON.stringify replacer.
print('jsonReplacerBigInt', JSON.stringify(
  { a: 1, '1': 2, b: 3, '3': 4 },
  [1n, Object(1n), 'b', 3]
));


// EvalDeclarationInstantiation: a non-configurable global function binding
// (NaN) makes eval throw TypeError after compilation; the prototype must be
// released on that error path.
try {
  eval('function NaN() {}');
  print('evalGlobalFn', 'no-error');
} catch (e) {
  print('evalGlobalFn', e.name, e.message);
}

// for-await-of must close the async iterator when reading the `value`
// property of the next() result throws.
let forAwaitClosed = false;
let valueGetterIter = {
  [Symbol.asyncIterator]() {
    return {
      next() {
        return Promise.resolve({
          done: false,
          get value() {
            throw new RangeError('value boom');
          }
        });
      },
      return() {
        forAwaitClosed = true;
        return Promise.resolve({ done: true, value: undefined });
      }
    };
  }
};
async function runForAwaitValueGetter() {
  try {
    for await (const x of valueGetterIter) {
      print('unexpected-body', x);
    }
    print('forAwaitValue', 'no-error');
  } catch (e) {
    print('forAwaitValue', e.name, e.message, forAwaitClosed);
  }
}
runForAwaitValueGetter();
