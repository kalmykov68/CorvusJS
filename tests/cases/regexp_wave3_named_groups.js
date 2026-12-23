// Wave 3: forward named backreferences, duplicate named capture groups,
// static validation and named-group result semantics.

function throws(p, flags) {
  try { new RegExp(p, flags || ''); return 'no'; }
  catch (e) { return e.name; }
}

// Forward named backreferences and self-references (non-unicode and unicode).
print('forward', /\k<a>(?<a>b)\w\k<a>/.test('bab'),
  /\k<a>(?<a>b)\w\k<a>/u.test('bab'),
  /(?<a>\k<a>\w)../.test('bab'),
  /(?<b>b)\k<a>(?<a>a)\k<b>/.test('bab'));
let fm = /\k<a>(?<a>b)\w\k<a>/.exec('bab');
print('forwardGroups', fm[0], fm[1], fm.groups.a);

// Duplicate names are allowed only in disjoint alternatives.
let d1 = /(?<x>a)|(?<x>b)/u.exec('b');
print('dup1', d1[0], d1[1], d1[2], d1.groups.x);
print('dupBackref', /(?:(?<x>a)|(?<x>b))\k<x>/.test('aa'),
  /(?:(?<x>a)|(?<x>b))\k<x>/.test('bb'),
  /(?:(?<x>a)|(?<x>b))\k<x>/.test('ab'));
let dm = /(?:(?:(?<x>a)|(?<x>b))\k<x>){2}/.exec('aabb');
print('dupRepeat', dm[0], dm[1], dm[2], dm.groups.x);
print('dupRepeat2', /(?:(?:(?<x>a)|(?<x>b))\k<x>){2}/.test('abab'));

let dg = /(?<y>a)(?<x>a)|(?<x>b)(?<y>b)/.exec('bb');
print('dupOrder', Object.keys(dg.groups).join(','), dg.groups.y, dg.groups.x);
let dp = /(?:(?<x>a)|(?<y>a)(?<x>b))(?:(?<z>c)|(?<z>d))/.exec('ad');
print('dupProp', Object.keys(dp.groups).join(','), dp.groups.x,
  dp.groups.y, dp.groups.z);
let di = '..ba'.match(/(?<x>a)|(?<x>b)/d);
print('dupIdx', di.indices.groups.x.join('-'), di.indices[1],
  di.indices[2].join('-'));
let im = /(?:(?:(?<x>a)|(?<x>b)|c)\k<x>){2}/d.exec('aac');
print('dupLast', im[0], im.groups.x, im.indices.groups.x);
print('dupReplace', 'ab'.replace(/(?<x>a)|(?<x>b)/, '[$<x>]'),
  'ba'.replace(/(?<x>a)|(?<x>b)/, '[$<x>]'),
  'ab'.replace(/(?<x>a)|(?<x>b)/g, '[$<x>]'),
  'abxab'.replaceAll(/(?<x>a)|(?<x>b)/g, '[$<x>]'));

// Invalid duplicate placements in all modes.
print('badDup', throws('(?<x>a)(?<x>b)'),
  throws('(?<x>a)(?<x>b)', 'u'),
  throws('(?<x>a)|(?:(?<x>b)(?<x>c))'),
  throws('(?<x>a)(?:(?<x>b)|(?<x>c))'),
  throws('(?<x>(?<x>a))'),
  throws('(?<x>a)|(?:(?<x>b)|(?<x>c))'));
print('goodDup', throws('(?<x>a)|(?<x>b)'),
  throws('(?<y>a)(?<x>a)|(?<x>b)(?<y>b)'),
  throws('(?:(?<x>a)|(?<x>b))'));

// Group names must be valid RegExpIdentifierName values.
print('badName', throws('(?<\u{1F98A}>a)'), throws('(?<\u{1F98A}>a)', 'u'),
  throws('(?<1a>a)'));

// Legacy non-unicode fallback when no named groups exist.
print('legacyK', new RegExp('\\k<a>').test('k<a>'),
  new RegExp('\\k<a>(<a>x)').test('k<a><a>x'));
print('missingK', throws('\\k<a>(?<b>x)'),
  throws('\\k<a>(?<b>x)', 'u'), throws('\\k<a>', 'u'));

// Unicode escapes inside group names and forward references.
let un = new RegExp('\\k<\\u{1d4d1}>(?<\\u{1d4d1}>a)', 'u').exec('aa');
print('escName', un !== null, un[0], un.groups[Object.keys(un.groups)[0]]);
