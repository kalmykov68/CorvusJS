// ES2025 Iterator helper and Set-method edge cases.
let log = [];
[1, 2, 3].values().forEach((v, i) => log.push(v + ':' + i));
print('forEach', log.join(','));
print('some', [1, 2, 3].values().some(v => v === 2),
  [1].values().some(v => false));
print('every', [2, 4].values().every(v => v % 2 === 0),
  [2, 3].values().every(v => v % 2 === 0));
print('find', [1, 3, 4].values().find(v => v % 2 === 0),
  [1, 3].values().find(v => v % 2 === 0));
print('takeZero', [1, 2].values().take(0).toArray().length,
  [1, 2].values().drop(0).toArray().join(','));
try { Iterator.from(1); } catch (e) { print('fromBad', e.name); }

let setLike = {size: 2, has(x) { return x === 1 || x === 2; },
  keys() { return [1, 2].values(); }};
let base = new Set([1, 2, 3]);
print('setLike', base.isSupersetOf(setLike),
  new Set([1, 2]).isSubsetOf(setLike), base.isDisjointFrom(setLike));
print('setNaN', new Set([NaN]).has(NaN), new Set([0]).has(-0),
  new Set([NaN]).union(new Set([NaN])).size);
try { Set.prototype.union.call({}, new Set()); }
catch (e) { print('setReceiver', e.name); }
