// Wave 3: v-mode string sets (\q), union/intersection/subtraction,
// negated single-char classes, escapes and simple case folding.

function throwsV(p) {
  try { new RegExp(p, 'v'); return 'no'; }
  catch (e) { return e.name; }
}

print('union', /^[a\q{ab|cd}]$/v.test('a'),
  /^[a\q{ab|cd}]$/v.test('ab'),
  /^[a\q{ab|cd}]$/v.test('cd'),
  /^[a\q{ab|cd}]$/v.test('b'));
print('longest', /^[\q{a|ab}]$/v.test('a'),
  /^[\q{a|ab}]$/v.test('ab'),
  /^[\q{a|ab}]$/v.test('abc'));
print('intersect', /^[[0-9]&&\q{0|2|4|ab}]$/v.test('2'),
  /^[[0-9]&&\q{0|2|4|ab}]$/v.test('3'),
  /^[[0-9]&&\q{0|2|4|ab}]$/v.test('ab'));
print('subtract', /^[[0-9]--\q{0|2|4|ab}]$/v.test('2'),
  /^[[0-9]--\q{0|2|4|ab}]$/v.test('1'),
  /^[[0-9]--\q{0|2|4|ab}]$/v.test('ab'));
print('strSet', /^[\q{ab|cd|ef}&&\q{cd|ef|gh}]$/v.test('cd'),
  /^[\q{ab|cd|ef}&&\q{cd|ef|gh}]$/v.test('ab'),
  /^[\q{ab|cd}--\q{cd}]$/v.test('cd'),
  /^[\q{ab|cd}--\q{cd}]$/v.test('ab'));
print('nested', /^[[a-z]&&[^aeiou]]$/v.test('b'),
  /^[[a-z]&&[^aeiou]]$/v.test('a'),
  /^[[a-z]--[aeiou]]$/v.test('b'),
  /^[[a-z]--[aeiou]]$/v.test('a'));
print('negQ', /^[^\q{a}]$/v.test('a'),
  /^[^\q{a}]$/v.test('b'),
  /^[^\q{a|b}]$/v.test('c'),
  throwsV('[^\\q{ab}]'), throwsV('[^\\q{a}]'),
  throwsV('[^\\q{ab}--\\q{ab}]'));
print('escQ', /^[\q{\u0041|\u{1F600}}]$/v.test('A'),
  /^[\q{\u0041|\u{1F600}}]$/v.test('\u{1F600}'),
  /^[\q{\u0041|\u{1F600}}]$/v.test('B'));

// Test262 class-string-disjunction-ignorecase expectations.
print('fold', /[\q{a}]/iv.test('A'), /[^\q{a}]/iv.test('A'),
  /[\p{Any}--\q{\u212A}]/iv.test('k'),
  /[\p{ASCII}&&\q{\u212A}]/iv.test('k'),
  /^[\q{sk}--\q{\u017F\u212A}]$/iv.test('sk'),
  /^[\q{SK}&&\q{\u017F\u212A}]$/iv.test('sk'),
  /^[\q{sk}--\q{\u017F\u212A}]$/v.test('sk'));
print('foldNeg', /[\P{ASCII}]/iv.test('\u017F'),
  /[\P{ASCII}]/iv.test('\u00E9'),
  /[\W]/iv.test('\u017F'), /[\W]/iv.test('\u00E9'));

// Accepted debt: UCD data has no properties of strings (RGI_Emoji etc.).
print('emojiDebt', throwsV('\\p{RGI_Emoji}'), throwsV('\\p{Basic_Emoji}'),
  /\p{Emoji}/v.test('\u{1F600}'));
