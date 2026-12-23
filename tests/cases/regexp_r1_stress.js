// Wave 3: long-subject stress regressions for ALG-3 paths (Unicode,
// lookaround, backreference) to ensure no native recursion/stack overflow.

var longA = Array(50001).join('a');
print('unicodeLong', /^\p{L}+$/u.test(longA),
  /^\p{ASCII}+$/u.test(longA),
  /^[a]+$/u.test(longA));

print('lookaheadLong', /^(?=a+)a+$/.test(longA),
  /^(?!b)a+$/.test(longA));
print('lookbehindLong', /^a+(?<=a+)$/.test(longA),
  /^a+(?<!b)$/.test(Array(2001).join('a')));

var half = Array(1001).join('a');
print('backrefLong', /^(a+)\1$/.test(half + half),
  /^(?<x>a+)\k<x>$/.test(half + half),
  /^(?<x>a+)\k<x>$/.test(half + half + 'a'));

var emoji = '\u{1F600}';
var longEmoji = Array(10001).join(emoji);
print('unicodeEmojiLong', /^(?:\u{1F600})+$/u.test(longEmoji),
  /^\p{Emoji}+$/u.test(longEmoji));

var ehalf = Array(201).join(emoji);
print('unicodeBackrefLong', /^(?<x>\u{1F600}+)\k<x>$/u.test(ehalf + ehalf),
  /^(?<x>\u{1F600}+)\k<x>$/u.test(ehalf + ehalf + emoji));
