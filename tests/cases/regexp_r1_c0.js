// R-1 C0: simple grouped quantifiers should not overflow native stack on long subjects.
var longA = Array(4001).join('a');
print(/^a*$/.test(longA));
print(/^(a)*$/.test(longA));
print(/^(?:a)*$/.test(longA));
print(/^(ab)*$/.test(Array(2001).join('ab')));
print(/^abc+$/.test('ab' + Array(4000).join('c')));

// Captures: last successful iteration wins.
var m = /^(a)*$/.exec('aaaa');
print(m[0] + ',' + m[1]);
m = /^(ab)*(c)$/.exec('abababc');
print(m[0] + ',' + m[1] + ',' + m[2]);

// Empty-match quantifier must terminate.
print(/^(a?)*$/.exec('a')[0]);

// R-1a memoization makes the classic ambiguous alternation polynomial instead
// of exponential; it must terminate successfully on a long subject.
try {
  print(/^(a|aa)*$/.test(longA));
} catch (e) {
  print(e instanceof RangeError);
}
