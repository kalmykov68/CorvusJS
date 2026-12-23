// Non-BMP simple case folding (u/v + i) for literals, classes, property
// escapes, v-mode string classes, lookaround and backrefs, plus long-subject
// stress regressions for generated-style property matching.

var A = '\u{10400}', a = '\u{10428}'; // Deseret
var O = '\u{104B0}', o = '\u{104D8}'; // Osage
var H = '\u{10C80}', h = '\u{10CC0}'; // Old Hungarian
var V = '\u{10570}', v = '\u{10597}'; // Vithkuqi
var M = '\u{16E40}', m = '\u{16E60}'; // Medefaidrin
var D = '\u{1E900}', d = '\u{1E922}'; // Adlam

print('foldLiterals',
  /^\u{10400}$/iu.test(a), /^\u{10428}$/iu.test(A),
  /^\u{10400}$/iv.test(a), /^\u{10428}$/iv.test(A),
  /^\u{10400}$/u.test(a), /^\u{10400}$/iu.test(A),
  /^\u{104B0}$/iu.test(o), /^\u{10C80}$/iu.test(h),
  /^\u{10570}$/iu.test(v), /^\u{16E40}$/iu.test(m),
  /^\u{1E900}$/iu.test(d));
print('foldSurrogates',
  /^\u{10400}$/u.test('\uD801\uDC00'),
  /^\u{10400}$/iu.test('\uD801\uDC28'),
  /^\u{10400}$/u.test('\uD801'),
  /^\u{10400}$/u.test('\uDC00'));

print('foldClasses',
  /^[\u{10400}]$/iu.test(a), /^[\u{10428}]$/iu.test(A),
  /^[\u{10400}-\u{10427}]$/iu.test(a),
  /^[\u{10428}-\u{1044F}]$/iu.test(A),
  /^[\u{10400}]$/iv.test(a), /^[\u{10428}]$/iv.test(A),
  /^[^\u{10400}]$/iu.test(a),
  /^[\u{10400}&&\p{Lu}]$/iv.test(a),
  /^[\u{10400}&&\p{Lu}]$/iv.test(A));

print('foldProperties',
  /^\p{Lu}+$/iu.test(A), /^\p{Lu}+$/iu.test(a),
  /^\p{Ll}+$/iu.test(A), /^\p{Ll}+$/iu.test(a),
  /^\p{Lu}+$/u.test(a), /^\p{Ll}+$/u.test(A),
  /^\p{Script=Deseret}+$/iu.test(a),
  /^\p{Script=Osage}+$/iu.test(o),
  /^\p{Script=Old_Hungarian}+$/iu.test(h),
  /^\p{Script=Vithkuqi}+$/iu.test(v),
  /^\p{Script=Medefaidrin}+$/iu.test(m),
  /^\p{Script=Adlam}+$/iu.test(d));
print('foldPropertyNeg',
  /^\P{Lu}+$/iu.test(a), /^\P{Lu}+$/iu.test(A),
  /^\P{Lu}+$/u.test(a), /^\P{Lu}+$/u.test(A),
  /^[\P{Lu}]$/iu.test(a));

print('foldBackrefs',
  /^(.+)\1$/iu.test(A + a), /^(.+)\1$/iu.test(a + A),
  /^(.+)\1$/u.test(A + A), /^(.+)\1$/u.test(A + a),
  /^(?<x>.+)\k<x>$/iu.test(A + a),
  /^(?<x>.+)\k<x>$/iv.test(A + a),
  /^(?<x>.+)\k<x>$/iu.test(A + A + a));
print('foldLookaround',
  /(?<=\u{10400})\u{10428}/iu.test(A + a),
  /(?<=\u{10400})\u{10428}/u.test(A + a),
  /(?<=\u{10428})\u{10400}/iu.test(a + A),
  /^(?!\u{10428}$)\u{10400}$/iu.test(A),
  /^(?=.*\u{10400})\u{10428}+$/iu.test(a + a));
print('foldVStrings',
  /^[\q{\u{10400}}]$/iv.test(a),
  /^[\q{\u{10428}}]$/iv.test(A),
  /^[\q{\u{10400}\u{10428}}]$/iv.test(A + A),
  /^[\q{\u{10400}\u{10428}}]$/iv.test(a + a),
  /^[\q{\u{10400}\u{10428}}]$/v.test(A + a),
  /^[\q{\u{10400}}--\q{\u{10400}}]$/iv.test(A));

var lower = Array(10001).join(a);
var upper = Array(10001).join(A);
print('stressProperties',
  /^\p{Lu}+$/iu.test(lower),
  /^\p{Ll}+$/iu.test(upper),
  /^\p{Ll}+$/iu.test(lower),
  /^\p{Lu}+$/u.test(lower),
  /^\p{Script=Deseret}+$/iu.test(lower),
  /^\p{Script=Deseret}+$/u.test(upper),
  /^\P{Lu}+$/iu.test(lower));
print('stressClasses',
  /^[\u{10400}-\u{10427}]+$/iu.test(lower),
  /^[\u{10428}-\u{1044F}]+$/iu.test(upper),
  /^[\u{10400}-\u{10427}&&\u{10428}-\u{1044F}]+$/iv.test(lower));

var half = Array(2001).join(a);
var halfCap = Array(2001).join(A);
print('stressBackref',
  /^(\u{10400}+)\1$/iu.test(half + halfCap),
  /^(?<x>\u{10428}+)\k<x>$/iu.test(half + half),
  /^(?<x>\u{10428}+)\k<x>$/iu.test(half + half + a));

var look = Array(5001).join(a);
print('stressLookaround',
  /^(?=\u{10400}+)\u{10400}+$/iu.test(look),
  /^\u{10428}+(?<=\u{10400}+)$/iu.test(look),
  /^\u{10428}+(?<=\u{10400}+)$/u.test(look));

print('stressVStrings',
  /^[\q{\u{10400}\u{10428}}]+$/iv.test(Array(5001).join(a + a)),
  /^[\q{\u{10400}\u{10428}}]+$/iv.test(Array(5001).join(A + A)),
  /^[\q{\u{10400}\u{10428}}]+$/v.test(Array(5001).join(A + a)),
  /^[\q{\u{10400}\u{10428}}]+$/v.test(Array(5001).join(a + a)));

var mix = Array(2001).join(A + a + O + o + H + h);
print('stressGeneratedStyle',
  /^\p{L}+$/iu.test(mix),
  /^\p{Lu}+$/iu.test(mix),
  /^\p{Ll}+$/iu.test(mix),
  /^\p{Letter}+$/u.test(mix),
  /^\P{ASCII}+$/iu.test(mix),
  /^[\p{L}\p{Lu}\p{Ll}]+$/iu.test(mix));
