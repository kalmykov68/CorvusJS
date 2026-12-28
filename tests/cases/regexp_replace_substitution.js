function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

print('normal-named', 'abc'.replace(/(?<g>b)/, '[$<g>]'));
print('normal-missing-group', 'abc'.replace(/b/, '[$<x>]'));
print('normal-missing-named', 'abc'.replace(/(?<g>b)/, '[$<x>]'));
print('normal-functional-named', JSON.stringify('abc'.replace(/(?<g>b)/, function (m, c, p, s, groups) {
  return m + c + p + s + groups.g;
})));

var original = RegExp.prototype[Symbol.replace];
RegExp.prototype[Symbol.replace] = undefined;
try {
  print('fallback-regexp-string-search', 'abc'.replace(/b/, 'X'));
  print('fallback-regexp-string-found', 'a/b/c'.replace(/b/, 'X'));
  print('fallback-named-literal', 'abc'.replace('b', '[$<x>]'));
  print('fallback-subst', 'abc'.replace('b', "[$&|$`|$'|$$]"));
  print('fallback-functional', 'abc'.replace('b', function (m, p, s) {
    return m + ':' + p + ':' + s;
  }));
  print('fallback-replaceAll', 'aba'.replaceAll('a', 'X'));
  print('fallback-replaceAll-named', 'aba'.replaceAll('a', '[$<x>]'));
  checkThrow('fallback-symbol-repl', function () { 'abc'.replace('x', Symbol('s')); });
  checkThrow('fallback-replaceAll-regexp-nonglobal', function () { 'abc'.replaceAll(/a/, 'X'); });
} finally {
  RegExp.prototype[Symbol.replace] = original;
}

checkThrow('normal-symbol-repl', function () { 'abc'.replace(/a/, Symbol('s')); });
checkThrow('normal-replaceAll-regexp-nonglobal', function () { 'abc'.replaceAll(/a/, 'X'); });
print('duplicate-replace', 'aa'.replace(/(?:(?<x>a)|(?<x>b))\k<x>/, '[$<x>]'));
print('duplicate-replace-b', 'bb'.replace(/(?:(?<x>a)|(?<x>b))\k<x>/, '[$<x>]'));
