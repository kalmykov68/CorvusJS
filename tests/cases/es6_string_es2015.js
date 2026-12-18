print("includes", "abcabc".includes("bc"), "abc".includes("b", 2),
  "abc".includes("a", -5), "abc".includes("", 10),
  "abc".includes("a", 4));
print("starts", "abc".startsWith("a"), "abc".startsWith("b", 1),
  "abc".startsWith("a", -1), "abc".startsWith("", 10),
  "abc".startsWith("c", 2));
print("ends", "abc".endsWith("c"), "abc".endsWith("b", 2),
  "abc".endsWith("c", 2), "abc".endsWith("", 0),
  "abc".endsWith("a", 1));
print("repeat", "ab".repeat(0), "ab".repeat(3), ("ab".repeat(0)).length);
try { "a".repeat(-1); print("repeat-neg no"); }
catch (e) { print("repeat-neg", e instanceof RangeError); }
try { "a".repeat(Infinity); print("repeat-inf no"); }
catch (e) { print("repeat-inf", e instanceof RangeError); }
print("cp", "😀".codePointAt(0), "😀".codePointAt(1),
  "😀".codePointAt(2), "A".codePointAt(0), "A".codePointAt(-1));
print("padstart", "5".padStart(3), "5".padStart(3, "0"),
  "5".padStart(5, "ab"), "abc".padStart(2, "x"),
  "5".padStart(3, ""), "abc".padStart(6, "xy"));
print("padend", "5".padEnd(3), "5".padEnd(3, "0"),
  "5".padEnd(5, "ab"), "abc".padEnd(2, "x"),
  "5".padEnd(3, ""), "abc".padEnd(6, "xy"));
print("raw", String.raw`a\n${1}b`,
  String.raw({ raw: ["x", "y"] }, 9),
  String.raw({ raw: { length: 2, 0: "m", 1: "n" } }, 7));
try { String.raw({}); print("raw-bad no"); }
catch (e) { print("raw-bad", e instanceof TypeError); }
