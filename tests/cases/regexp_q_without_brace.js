function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

checkThrow('bare-u', function () { new RegExp('\\q', 'u'); });
checkThrow('bare-v', function () { new RegExp('\\q', 'v'); });
checkThrow('bare-v-class', function () { new RegExp('[\\q]', 'v'); });
checkThrow('bare-u-class', function () { new RegExp('[\\q]', 'u'); });
checkThrow('q-in-q', function () { new RegExp('[\\q{a\\qb}]', 'v'); });
print('bare-non-u', new RegExp('\\q').test('q'));
print('bare-non-u-class', new RegExp('[\\q]').test('q'));
print('q-valid', new RegExp('[\\q{ab|c}]', 'v').test('ab'));
print('q-unterminated', (function () {
  try { new RegExp('[\\q{ab]', 'v'); return 'no-throw'; }
  catch (e) { return e.name; }
})());
