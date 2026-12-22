// R-1b: tagged Pike VM for backref-free, lookaround-free, non-Unicode patterns.
function show(r) {
  if (r === null) { print('null'); return; }
  var out = [r[0]];
  for (var i = 1; i < r.length; i++)
    out.push(r[i] === undefined ? 'u' : r[i]);
  out.push('@' + r.index);
  print(out.join('|'));
}

var longA = Array(300001).join('a');
print(/^a*$/.test(longA));
print(/^.*$/.test(longA));
print(/^(ab)*$/.test(Array(100001).join('ab')));
print(/^(?:a+b)*$/.test(Array(100001).join('ab')));
print(/^(a|aa)*$/.test(longA));
print(/^(a|aa)*b$/.test(Array(4001).join('a')));

show(/^(a)*$/.exec('aaaa'));
show(/^(ab)*(c)$/.exec('abababc'));
show(/(a|ab)c/.exec('abc'));
show(/(ab|a)c/.exec('abc'));
show(/(a|b)+?c/.exec('abc'));
show(/(a|b){2,3}/.exec('abab'));
show(/a*b+/.exec('abbbbbbbc'));
show(/(?i:ab)c/.exec('aBc'));
show(/^a$/m.exec('b\na\nc'));
show(/^(a)?b/.exec('b'));

var m = /a(b)/d.exec('zab');
print(m.indices[1][0] + ',' + m.indices[1][1]);

var y = /a/y;
y.lastIndex = 1;
show(y.exec('ba'));
y.lastIndex = 0;
show(y.exec('ba'));

// Nullable bodies use the R-1a fallback and keep exact ES empty-iteration rules.
show(/()?/.exec('a'));
show(/(a?)*/.exec('aaa'));
show(/(a*)*/.exec('aaa'));

// Unicode, lookaround, and backrefs also fall back to R-1a.
show(/./u.exec('\u{1F600}'));
show(/(?<=ab)c/.exec('zabc'));
show(/(\w+)\s\1/.exec('hi hi'));
