function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

print('forward', /(?<a>x)\k<b>(?<b>y)/.test('xy'));
print('forward-seq', /(?<b>b)\k<a>(?<a>a)\k<b>/.test('bab'));
checkThrow('invalid-forward', function () { new RegExp('(?<a>x)\\k<invalid>(?<b>y)'); });
checkThrow('invalid-forward-u', function () { new RegExp('(?<a>x)\\k<invalid>(?<b>y)', 'u'); });
checkThrow('unknown-with-named', function () { new RegExp('(?<b>x)\\k<a>'); });
checkThrow('unknown-with-named-u', function () { new RegExp('(?<b>x)\\k<a>', 'u'); });
print('invalid-k-non-u', /\k<a>/.test('k<a>'));
print('invalid-k-digit', /\k<4>/.test('k<4>'));
checkThrow('invalid-k-u', function () { new RegExp('\\k<a>', 'u'); });
checkThrow('invalid-k-digit-u', function () { new RegExp('\\k<4>', 'u'); });
print('lookbehind', /(?<=(?<a>x))\k<a>/.test('xx'));
print('lookbehind-group', /(?<=(?<a>x))\k<a>/.exec('xx').groups.a);
print('duplicate-alt', /(?:(?<x>a)|(?<x>b))\k<x>/.test('aa'));
print('duplicate-alt-b', /(?:(?<x>a)|(?<x>b))\k<x>/.test('bb'));
checkThrow('duplicate-same-path', function () { new RegExp('(?<x>a)(?<x>b)'); });
checkThrow('invalid-name-digit', function () { new RegExp('(?<1>a)'); });
checkThrow('invalid-name-dash', function () { new RegExp('(?<a-b>x)'); });
print('unicode-name', /(?<\u0061>x)\k<a>/.test('xx'));
print('groups-duplicate', (function () {
  var m = /(?:(?<x>a)|(?<x>b))\k<x>/.exec('bb');
  return m[1] + ':' + m[2] + ':' + m.groups.x;
})());
