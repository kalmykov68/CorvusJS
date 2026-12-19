// RegExp Unicode/named/indices error paths and protocol edges.
try { new RegExp('a', 'uv'); } catch (e) { print('uv', e.name); }
try { new RegExp('\\p{NotAProperty}', 'u'); }
catch (e) { print('badProp', e.name); }
try { new RegExp('\\k<x>', 'u'); } catch (e) { print('badBackref', e.name); }
print('namedBackref', /(?<x>a)\k<x>/.test('aa'),
  'a'.replace(/(?<x>a)/, '$<x>'));
let m = /(a)?b/d.exec('b');
print('indicesOptional', m.indices[1] === undefined,
  m.indices[0].join('-'));
let n = /a/d.exec('b');
print('noMatch', n === null);
print('dotAllLine', /a.b/s.test('a\nb'), /a.b/.test('a\nb'));
print('prop', /\p{Script=Greek}/u.test('\u03B1'), /\p{ASCII}/u.test('A'));
