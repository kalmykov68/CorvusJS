// ES2021 String.replaceAll and ES2020 matchAll protocol edges.
print('replaceAllFn', 'aba'.replaceAll('a', (m, i, s) => i + ':' + s));
print('replaceAllDollar', 'abc'.replaceAll('b', '[$&]'));
print('replaceAllRegex', 'a1a2'.replaceAll(/a(\d)/g, '$1-$&'));
print('replaceAllNamed', 'x=1 y=2'.replaceAll(/(?<k>\w+)=(?<v>\d+)/g,
  '$<v>:$<k>'));
try { 'aa'.replaceAll(/a/, 'b'); } catch (e) { print('replaceAllNoG', e.name); }

let it = 'a1a2'.matchAll(/(?<d>\d)/dg);
let first = it.next().value;
print('matchAllFirst', first[0], first.index, first.input, first.groups.d,
  first.indices[1].join('-'));
let rest = it.next().value;
print('matchAllRest', rest[0], rest.index);
let re = /a/g;
re.lastIndex = 1;
let ms = Array.from('aa'.matchAll(re));
print('matchAllLastIndex', ms.length, ms[0].index, re.lastIndex);
try { 'aa'.matchAll(/a/); } catch (e) { print('matchAllNoG', e.name); }
print('matchAllEmpty', Array.from('ab'.matchAll(/(?:)/g)).
  map(m => m.index).join(','));
