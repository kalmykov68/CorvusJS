// ES2021/ES2022/ES2024 edge cases: Promise combinator empties, Error cause,
// AggregateError iterables, f16round/sumPrecise special values.
Promise.allSettled([]).then(r => print('allSettledEmpty', r.length));
Promise.any([]).catch(e => print('anyEmpty', e.name, e.errors.length,
  e instanceof AggregateError, e.message));

let e1 = new TypeError('t', {cause: null});
print('causeType', e1.cause, 'cause' in new Error('plain'),
  'cause' in new Error('withUndef', {cause: undefined}));
let ae = new AggregateError(new Set([1, 2]), 'agg');
print('aggIterable', ae.errors.join(','), ae.message);
print('aggDefaults', new AggregateError([], '').message,
  new AggregateError([]).message.length);

print('f16Special', Math.f16round(NaN), Math.f16round(Infinity),
  Math.f16round(-Infinity), Object.is(Math.f16round(-0), -0));
print('sumPreciseEmpty', Math.sumPrecise([]), Math.sumPrecise([NaN]),
  Math.sumPrecise([Infinity, -Infinity]));
