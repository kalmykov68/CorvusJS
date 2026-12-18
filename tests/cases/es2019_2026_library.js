// ES2019–ES2026 library methods (level 0 batch).

print('globalThis', globalThis === this);

let a = [1, 2, 3, 4];
print('at', a.at(0), a.at(-1), a.at(9));
print('findLast', a.findLast(x => x % 2), a.findLastIndex(x => x % 2));

let nested = [1, [2, [3, [4]]], , 5];
print('flat', nested.flat().join('|'), nested.flat(2).join('|'));
print('flatMap', [1, 2, 3].flatMap(x => [x, x * 2]).join(','));
let base = [3, 1, 2];
print('toSorted', base.toSorted().join(','), base.join(','));
print('toReversed', [1, 2, 3].toReversed().join(','), [1, 2, 3].join(','));
print('toSpliced', [1, 2, 3, 4].toSpliced(1, 2, 8, 9).join(','),
  [1, 2, 3, 4].join(','));
print('with', [1, 2, 3].with(1, 9).join(','), [1, 2, 3].join(','),
  [1, 2].with(-1, 7).join(','));
try { [1, 2].with(5, 1); } catch (e) { print('withErr', e.name); }

print('fromEntries',
  JSON.stringify(Object.fromEntries([['a', 1], ['b', 2]])));
print('hasOwn', Object.hasOwn({x: 1}, 'x'),
  Object.hasOwn({x: 1}, 'y'),
  Object.hasOwn(Object.create({y: 1}), 'y'));
let grouped = Object.groupBy([1, 2, 3, 4], x => x % 2);
print('groupBy', grouped[0].join(','), grouped[1].join(','),
  Object.getPrototypeOf(grouped) === null);
let mg = Map.groupBy([1, 2, 3, 4], x => x % 2);
print('mapGroupBy', mg.get(0).join(','), mg.get(1).join(','),
  mg instanceof Map);

print('trim', '  x  '.trimStart() + '|', '|' + '  x  '.trimEnd());
let wf = 'a\uD800b\uDC00c\uD83D\uDE00';
print('wellFormed', wf.isWellFormed(), wf.toWellFormed().length);
print('replaceAll', 'aaa'.replaceAll('a', 'b'),
  'abc'.replaceAll('', '-'), 'a.b'.replaceAll('.', '-'));
try { 'aaa'.replaceAll(/a/, 'b'); } catch (e) { print('replaceAllErr', e.name); }
print('matchAll', Array.from('a1a2'.matchAll(/\d/g)).map(m => m[0]).join(','),
  Array.from('abc'.matchAll(/(?:)/g)).length, typeof Symbol.matchAll);
try { 'aa'.matchAll(/a/); } catch (e) { print('matchAllErr', e.name); }

print('escape', RegExp.escape('a.b*c(d)'), RegExp.escape('a-b'));
print('regexpS', /a.b/s.test('a\nb'), /a.b/.test('a\nb'),
  /a.b/s.dotAll, /a.b/s.flags);
let nm = /(?<y>\d{4})-(?<m>\d{2})/d.exec('2026-12');
print('named', nm.groups.y, nm.groups.m, nm.indices[1].join('-'),
  nm.indices.groups.y.join('-'), Object.getPrototypeOf(nm.groups) === null);
print('flagsD', /a/d.hasIndices, /a/d.flags, /a/.hasIndices);
print('lookbehind', /(?<=a)b/.test('ab'), /(?<!a)b/.test('cb'),
  /(?<=(?<x>a))b/.exec('ab').groups.x);

let err = new Error('m', {cause: 42});
print('errorCause', err.message, err.cause, Error.isError(err),
  Error.isError({}), Error.isError(new TypeError('x')));
let agg = new AggregateError([1, 2], 'agg', {cause: 3});
print('aggregate', agg.name, agg.message, agg.errors.join(','), agg.cause,
  agg instanceof Error, Object.prototype.toString.call(agg));
try { new AggregateError(); } catch (e) { print('aggregateErr', e.name); }

print('f16', Math.f16round(1.337), Math.f16round(65504),
  Math.f16round(65520));
print('sumPrecise', Math.sumPrecise([1, 2, 3]),
  Math.sumPrecise([0.1, 0.2, 0.3]),
  Math.sumPrecise([1e308, 1e308, -1e308, -1e308]));

let sa = new Set([1, 2, 3]), sb = new Set([3, 4]);
print('set', sa.union(sb).size, sa.intersection(sb).size,
  sa.difference(sb).size, sa.symmetricDifference(sb).size);
print('setPred', sa.isSubsetOf(sb), new Set([1]).isSubsetOf(sa),
  sa.isSupersetOf(new Set([1, 2])), sa.isDisjointFrom(new Set([9])),
  sa.isDisjointFrom(sb));

print('json', JSON.stringify('\uD800'), JSON.stringify('\uD800\uDC00'),
  'a\u2028b'.length, 'a\u2029b'.length);

print('iterator', typeof Iterator, typeof Iterator.from,
  [1, 2, 3].values().map(x => x + 1).toArray().join(','),
  [1, 2, 3, 4].values().filter(x => x % 2 === 0).toArray().join(','),
  [1, 2, 3].values().take(2).toArray().join(','),
  [1, 2, 3, 4].values().drop(2).toArray().join(','),
  [1, 2].values().flatMap(x => [x, x * 2]).toArray().join(','),
  Iterator.from([4, 5]).toArray().join(','),
  [1, 2, 3].values().reduce((a, b) => a + b));

Promise.resolve(1).finally(() => print('finallyFulfilled'))
  .then(v => print('finallyValue', v));
Promise.reject(2).finally(() => print('finallyRejected'))
  .catch(v => print('finallyReason', v));
Promise.allSettled([Promise.resolve(1), Promise.reject(2)])
  .then(r => print('allSettled', r[0].status, r[0].value,
    r[1].status, r[1].reason));
Promise.any([Promise.reject(1), Promise.resolve(2)])
  .then(v => print('any', v));
Promise.any([Promise.reject(1), Promise.reject(2)])
  .catch(e => print('anyErr', e.name, e.errors.length, e.message));
let wr = Promise.withResolvers();
wr.promise.then(v => print('withResolvers', v));
wr.resolve(7);
Promise.try((x, y) => x + y, 3, 4).then(v => print('try', v));
Promise.try(() => { throw new Error('t'); })
  .catch(e => print('tryErr', e.message));
try { Promise.try(3); } catch (e) { print('tryType', e.name); }
