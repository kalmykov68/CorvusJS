// Regression: simple quantifiers over huge subjects must not hit
// "regular expression too complex" (stack/choice limit) and must preserve
// greedy/lazy backtracking semantics.

var bang = "!".repeat(1100000);
var hex = "A".repeat(1100000);
print("u-nondigit", /^\D+$/u.test(bang));
print("v-nondigit", /^\D+$/v.test(bang));
print("u-property", /^\p{ASCII_Hex_Digit}+$/u.test(hex));
print("u-property-alias", /^\p{AHex}+$/u.test(hex));
print("backtrack-greedy", /^a+ab$/.test("aaab"), /^a+ab$/.test("aaabb"));
print("backtrack-lazy", /^a+?ab$/.test("aaab"), /^a+?ab$/.test("aaabb"));
print("bounded", /^a{2,4}$/.test("aaa"), /^a{2,4}$/.test("a"), /^a{2,4}$/.test("aaaaa"));
print("property-backtrack", /^\p{L}+?1$/u.test("abc1"), /^\p{L}+1$/u.test("abc1"));
