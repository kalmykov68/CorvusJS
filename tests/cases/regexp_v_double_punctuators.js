function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

var pairs = ['~~', '@@', '!!', '##', '$$', '%%', '**', '++', ',,', '..', '::', ';;', '<<', '==', '>>', '??', '^^', '``'];
for (var i = 0; i < pairs.length; i++) {
  (function (p) {
    checkThrow('double-' + p, function () { new RegExp('[a' + p + ']', 'v'); });
  })(pairs[i]);
}
checkThrow('double-brace', function () { new RegExp('[{{]', 'v'); });
checkThrow('double-bar', function () { new RegExp('[||]', 'v'); });
checkThrow('syntax-paren', function () { new RegExp('[(]', 'v'); });
checkThrow('syntax-slash', function () { new RegExp('[/]', 'v'); });
checkThrow('syntax-dash-start', function () { new RegExp('[-a]', 'v'); });
checkThrow('syntax-dash-end', function () { new RegExp('[a-]', 'v'); });
checkThrow('q-double-tilde', function () { new RegExp('[\\q{a~~b}]', 'v'); });
checkThrow('q-syntax-brace', function () { new RegExp('[\\q{a{b}]', 'v'); });
checkThrow('q-syntax-slash', function () { new RegExp('[\\q{a/b}]', 'v'); });
print('escaped-tilde', new RegExp('[\\~~]', 'v').test('~~'));
print('escaped-dash', new RegExp('[\\-]', 'v').test('-'));
print('intersect', new RegExp('[a-z&&b]', 'v').test('b'));
print('subtract-b', new RegExp('[a-z--b]', 'v').test('b'));
print('subtract-c', new RegExp('[a-z--b]', 'v').test('c'));
print('q-double-bar', new RegExp('[\\q{a||b}]', 'v').test('a'));
print('q-bar-escaped', new RegExp('[\\q{a\\|b}]', 'v').test('a|b'));
