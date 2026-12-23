// W4 RegExp residual coverage: BMP/non-BMP folding in i+property/classes,
// escaped class ranges, emoji string-property accepted debt, and long-subject
// stress for property escapes, astral/v strings, lookaround and backrefs.

function throwsU(p) {
  try { new RegExp(p, 'u'); return 'no'; }
  catch (e) { return e.name; }
}
function propTest(p, c, f) {
  try { return new RegExp('^\\p{' + p + '}$', f).test(c); }
  catch (e) { return e.name; }
}
function propNegTest(p, c, f) {
  try { return new RegExp('^\\P{' + p + '}$', f).test(c); }
  catch (e) { return e.name; }
}
function propErr(name, flags) {
  try { new RegExp('\\p{' + name + '}', flags); return 'no'; }
  catch (e) { return e.name; }
}

// BMP simple case folding equivalences and non-equivalences.
print('foldClass',
  /^[K]$/iu.test('\u212A'), /^[k]$/iu.test('\u212A'),
  /^[\u212A]$/iu.test('K'), /^[s]$/iu.test('\u017F'),
  /^[\u017F]$/iu.test('S'), /^[\u03C3]$/iu.test('\u03C2'),
  /^[\u00B5]$/iu.test('\u03BC'), /^[\u00DF]$/iu.test('\u1E9E'),
  /^[\u1E9E]$/iu.test('\u00DF'));
print('foldTurkish',
  /^[i]$/iu.test('\u0130'), /^[i]$/iu.test('\u0131'),
  /^[\u0130]$/iu.test('i'), /^[\u0131]$/iu.test('I'));
print('foldLiterals',
  /^\u212A$/iu.test('k'), /^\u017F$/iu.test('S'),
  /^\u0130$/iu.test('i'), /^\u0131$/iu.test('i'));
print('foldV',
  /^[K]$/iv.test('\u212A'), /^[i]$/iv.test('\u0130'),
  /^[\q{sk}]$/iv.test('\u017F\u212A'));

// i + Unicode property escapes (positive and negated closure semantics).
print('propFold',
  propTest('ASCII', '\u212A', 'iu'), propTest('ASCII', '\u017F', 'iu'),
  propTest('Lu', '\u017F', 'iu'), propTest('Ll', 'K', 'iu'),
  propTest('Script=Greek', '\u00B5', 'iu'),
  propTest('Script=Common', '\u03BC', 'iu'),
  propTest('Lu', '\u0131', 'iu'), propTest('Ll', '\u0130', 'iu'));
print('propNeg',
  propNegTest('Lu', 'a', 'iu'), propNegTest('Lu', 'A', 'iu'),
  propNegTest('ASCII', 'k', 'iu'), propNegTest('ASCII', 's', 'iu'),
  propNegTest('ASCII', '\u017F', 'iu'),
  propNegTest('ASCII', '\u00E9', 'iu'),
  propNegTest('ASCII', 'a', 'iu'));
print('propClass',
  /^[\P{ASCII}]$/iu.test('\u017F'), /^[\P{Lu}]$/iu.test('a'),
  /^[\P{Lu}]$/iu.test('A'), /^[\p{ASCII}]$/iu.test('\u212A'),
  /^[\W]$/iu.test('\u017F'), /^[\W]$/iu.test('\u00E9'),
  /^\w$/iu.test('\u017F'));
print('propV',
  /^[\P{ASCII}]$/iv.test('\u017F'),
  /^[\P{ASCII}]$/iv.test('\u00E9'),
  /^[\p{ASCII}&&\q{\u212A}]$/iv.test('k'));

// Escaped character-class ranges (BMP, astral, control chars) and early errors.
print('escRange',
  /^[\u0061-\u007A]$/u.test('m'),
  /^[\u0061-\u007A]$/u.test('M'),
  /^[\x61-\x7A]$/.test('m'),
  /^[\u{1F600}-\u{1F64F}]$/u.test('\u{1F601}'),
  /^[\u{1F600}-\u{1F64F}]$/u.test('A'),
  /^[a-\u007A]$/u.test('m'),
  /^[\u0061-z]$/u.test('m'),
  /^[\n-\r]$/.test('\u000B'),
  /^[\d-]$/.test('-'));
print('escRangeBad',
  throwsU('[\\d-z]'), throwsU('[a-\\d]'),
  throwsU('[\\p{L}-z]'), throwsU('[\\p{L}-a]'),
  throwsU('[\\u{1F600}-z]'));

// Accepted debt: UCD emoji sequence package (emoji-sequences.txt /
// emoji-zwj-sequences.txt) is absent, so properties of strings stay
// SyntaxError rather than being faked from code-point-only Emoji data.
print('emojiStringDebt',
  propErr('RGI_Emoji', 'v'), propErr('Basic_Emoji', 'v'),
  propErr('Emoji_Keycap_Sequence', 'v'), propErr('Emoji_Flag_Sequence', 'v'),
  propErr('Emoji_Tag_Sequence', 'v'), propErr('Emoji_Modifier_Sequence', 'v'),
  propErr('Emoji_ZWJ_Sequence', 'v'),
  propErr('RGI_Emoji', 'u'), propErr('Basic_Emoji', 'u'),
  /\p{Emoji}/v.test('\u{1F600}'),
  /\p{Emoji_Presentation}/u.test('\u{1F600}'));

// Long-subject stress after ALG-3: anchored failures must not rescan every
// start position, and property folding stays bounded.
var longA = Array(50001).join('a');
print('stressPropI',
  /^\p{L}+$/iu.test(longA), /^\p{Lu}+$/iu.test(longA),
  /^\p{ASCII}+$/iu.test(longA), /^\P{ASCII}+$/iu.test(longA));
var longS = Array(30001).join('s');
print('stressFoldS',
  /^\p{Lu}+$/iu.test(longS), /^\p{ASCII}+$/iu.test(longS),
  /^\w+$/iu.test(longS), /^\W+$/iu.test(longS));
var longLongS = Array(20001).join('\u017F');
print('stressFoldLongS',
  /^\p{Lu}+$/iu.test(longLongS), /^\p{ASCII}+$/iu.test(longLongS),
  /^\w+$/iu.test(longLongS), /^\W+$/iu.test(longLongS));

var emoji = '\u{1F600}';
var longEmoji = Array(10001).join(emoji);
print('stressAstral',
  /^(?:\u{1F600})+$/u.test(longEmoji),
  /^\p{Emoji}+$/iu.test(longEmoji),
  /^[\u{1F600}-\u{1F64F}]+$/u.test(longEmoji));

var ab = Array(20001).join('ab');
print('stressVStrings',
  /^(?:[\q{ab|cd}])+$/v.test(ab),
  /^[\q{a|ab}]+$/v.test(Array(5001).join('ab')),
  /^[\q{\u{1F600}|\u{1F601}}]+$/v.test(
    Array(5001).join('\u{1F601}')));

print('vAstral',
  /^[\q{\u{1F600}|\u{1F601}}]$/v.test('\u{1F601}'),
  /^[\q{\u{1F600}|\u{1F601}}--\q{\u{1F600}}]$/v.test('\u{1F601}'),
  /^[\q{\u{1F600}|\u{1F601}}--\q{\u{1F600}}]$/v.test('\u{1F600}'),
  /^[\q{\u{1F600}|\u{1F600}\u{1F601}}]$/v.test('\u{1F600}\u{1F601}'),
  /^[\q{\u{1F600}|\u{1F600}\u{1F601}}]$/v.test('\u{1F600}'));

var half = Array(2001).join('a');
print('stressBackref',
  /^(a+)\1$/iu.test(half + half),
  /^(?<x>a+)\k<x>$/iu.test(half + half),
  /^(?<x>a+)\k<x>$/iu.test(half + half + 'a'));
var look = Array(5001).join('a');
print('stressLook',
  /^(?=a+)a+$/.test(look),
  /^a+(?<=a+)$/.test(Array(1001).join('a')),
  /^(?!b)a+$/.test(look));
