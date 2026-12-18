// Unicode RegExp: u/v, property escapes, named/lookbehind, modifiers.
print('u', /./u.test('\uD83D\uDE00'), /^.$/u.test('\uD83D\uDE00'),
  /^😀$/u.test('😀'));
print('escapes', /\u{1F600}/u.test('😀'), /\uD83D\uDE00/u.test('😀'));
print('prop', /\p{L}/u.test('A'), /\p{Lu}/u.test('a'),
  /\p{Script=Greek}/u.test('α'), /\p{scx=Grek}/u.test('α'),
  /\p{Alphabetic}/u.test('A'), /\p{ASCII}/u.test('α'));
print('class', /[\p{Lu}]/u.test('A'), /[\P{Lu}]/u.test('1'));
print('v', /^[\p{L}&&\p{Lu}]$/v.test('A'),
  /^[\p{L}--\p{Lu}]$/v.test('a'),
  /^[[a-z]&&[^aeiou]]$/v.test('b'), /^[\q{ab|cd}]$/v.test('ab'));
print('flags', /a/u.flags, /a/v.flags, /a/u.unicode, /a/v.unicodeSets);
let dup = /(?<x>a)|(?<x>b)/u.exec('b');
print('dup', dup.groups.x);
print('inline', /(?i:a)/.test('A'), /(?-i:a)/i.test('A'));
let sym = {};
sym[Symbol.match] = function(s) { return 'M' + s; };
print('symbol', 'a'.match(sym));
print('lookbehind', /(?<=a)b/.test('ab'), /(?<!a)b/.test('cb'));
print('indices', /(?<y>a)/d.exec('a').indices.groups.y.join('-'));
