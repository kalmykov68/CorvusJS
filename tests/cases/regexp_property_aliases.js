// Regression: binary property aliases Bidi_M/Bidi_Mirrored and
// CWKCF/Changes_When_NFKC_Casefolded must resolve in Unicode property escapes.
print("bidi", /\p{Bidi_Mirrored}/u.test("("), /\p{Bidi_M}/u.test(")"),
  /\p{Bidi_Mirrored}/u.test("a"));
print("bidi-neg", /\P{Bidi_M}/u.test("a"), /\P{Bidi_M}/u.test("("));
print("cwkcf", /\p{Changes_When_NFKC_Casefolded}/u.test("A"),
  /\p{CWKCF}/u.test("A"));
print("cwkcf-neg", /\p{CWKCF}/u.test("a"), /\P{CWKCF}/u.test("a"));
