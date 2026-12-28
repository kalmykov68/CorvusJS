function throwsSyntax(pattern, flags) {
  try {
    RegExp(pattern, flags === undefined ? '' : flags);
  } catch (e) {
    return e instanceof SyntaxError ? 'SyntaxError' : 'other:' + e.name;
  }
  return 'no error';
}

// Early errors: duplicate modifier code points, mixed add/remove overlap, empty both sides.
print('dupAdd', throwsSyntax('(?ii:a)'), throwsSyntax('(?imsi:a)'),
  throwsSyntax('(?mm:a)'), throwsSyntax('(?ss:a)'));
print('dupRem', throwsSyntax('(?-ii:a)'), throwsSyntax('(?-imsi:a)'),
  throwsSyntax('(?-mm:a)'), throwsSyntax('(?-ss:a)'));
print('overlap', throwsSyntax('(?i-i:a)'), throwsSyntax('(?m-m:a)'),
  throwsSyntax('(?s-s:a)'), throwsSyntax('(?ims-m:a)'),
  throwsSyntax('(?is-i:a)'));
print('empty', throwsSyntax('(?-:a)'), throwsSyntax('(?--i:a)'),
  throwsSyntax('(?i--:a)'), throwsSyntax('(?i-:a)'),
  throwsSyntax('(?-i:a)'), throwsSyntax('(?ims-:a)'));

// Inline modifiers are isolated from outer RegExp constructor flags.
print('dotAll', new RegExp(/(?s:^.$)/s, '').test('a'),
  new RegExp(/(?s:^.$)/s, '').test('\n'),
  new RegExp(/(?-s:^.$)/, 's').test('a'),
  new RegExp(/(?-s:^.$)/, 's').test('\n'));
print('ignoreCase',
  new RegExp(/(?i:^a$)/i, '').test('A'),
  new RegExp(/(?i:^a$)/i, '').test('a'),
  new RegExp(/(?-i:^a$)/, 'i').test('A'),
  new RegExp(/(?-i:^a$)/, 'i').test('a'));
print('multiline',
  new RegExp(/(?m:^b$)/m, '').test('a\nb'),
  new RegExp(/(?m:^b$)/m, '').test('b'),
  new RegExp(/(?-m:^b$)/, 'm').test('a\nb'),
  new RegExp(/(?-m:^b$)/, 'm').test('b'));

// Inline i affects GetWordCharacters (\b/\B/\w/\W) under u.
print('wordBoundary', /(?i:\b)/u.test('\u017F'), /(?i:\b)/u.test('\u212A'),
  /(?i-:\b)/u.test('\u017F'), /(?i:\b)/.test('\u017F'));
print('notWordBoundary', /(?i:Z\B)/u.test('Z\u017F'),
  /(?i:Z\B)/u.test('Z\u212A'), /(?i-:Z\B)/u.test('Z\u017F'));
print('word', /(?i:\w)/u.test('\u017F'), /(?i:\w)/u.test('\u212A'),
  /(?i-:\w)/u.test('\u017F'), /(?-i:\w)/ui.test('\u017F'),
  /(?-i:\w)/ui.test('\u212A'));
print('notWord', /(?i:\W)/u.test('\u017F'), /(?i-:\W)/u.test('\u017F'),
  /(?-i:\W)/ui.test('\u017F'), /(?-i:\W)/ui.test('\u212A'));

function throwsLiteral(src) {
  try {
    (new Function(src))();
  } catch (e) {
    return e instanceof SyntaxError ? 'SyntaxError' : 'other:' + e.name;
  }
  return 'no error';
}

// Literal early errors must fire at parse time, before evaluation.
print('literalDup', throwsLiteral('/(?ii:a)/'),
  throwsLiteral('/(?-imsi:a)/'), throwsLiteral('/(?i-i:a)/'),
  throwsLiteral('/(?-:a)/'), throwsLiteral('/(?ms-i)/'),
  throwsLiteral('/(?-I:a)/'));
print('literalValid', throwsLiteral('/(?i-:a)/'),
  throwsLiteral('/(?-i:a)/'), throwsLiteral('/(?ims:a)/'));
