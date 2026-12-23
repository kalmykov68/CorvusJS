print('repl-none', JSON.stringify('abc'.replace(/b/, '$<x>')));
print('repl-none2', JSON.stringify('abc'.replaceAll(/b/g, '$<x>')));
print('repl-unclosed', JSON.stringify('abc'.replace(/b/, '$<x')));
print('repl-named', JSON.stringify('abc'.replace(/(?<x>b)/, '$<y>$<x>')));
print('repl-named-unclosed', JSON.stringify('abc'.replace(/(?<x>b)/, '$<y')));
print('repl-named-missing', JSON.stringify('abc'.replace(/(?<x>b)/, '[$<>]')));
print('repl-dollar', JSON.stringify('abc'.replace(/b/, '$$$<x>')));
print('repl-string', JSON.stringify('abc'.replace('b', '$<x>')));

var \u{61} = 5;
print('u1', a);
var \u{1D49C} = 7;
print('u2', \u{1D49C});
var a\u{62} = 9;
print('u3', ab);
var \u{24} = 3;
print('u4', $);
