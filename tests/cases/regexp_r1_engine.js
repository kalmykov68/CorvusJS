// R-1a: iterative explicit-stack VM with undo log and memoization.
function show(r) {
  if (r === null) { print('null'); return; }
  var out = [r[0]];
  for (var i = 1; i < r.length; i++)
    out.push(r[i] === undefined ? 'u' : r[i]);
  out.push('@' + r.index);
  print(out.join('|'));
}

print(/^a*$/.test(Array(200001).join('a')));
print(/^(ab)*$/.test(Array(100001).join('ab')));
show(/^(a)*$/.exec('aaaa'));
show(/^(ab)*(c)$/.exec('abababc'));
show(/(?<=ab)c/.exec('zabc'));
show(/(\w+)\s\1/.exec('hi hi'));
show(/(?<x>a+)\k<x>/.exec('aaaa'));
show(/(a)?b/.exec('b'));
show(/(a|b)*?c/.exec('abc'));
show(/(?=(a+))a/.exec('aaa'));
show(/b*b+/.exec('abbbbbbbc'));
show(/(a|ab)c/.exec('abc'));
show(/(?:a+)+$/.exec('aaaa'));

var m = /a(b)/d.exec('zab');
print(m.indices[1][0] + ',' + m.indices[1][1]);

var y = /a/y;
y.lastIndex = 1;
show(y.exec('ba'));
y.lastIndex = 0;
show(y.exec('ba'));
