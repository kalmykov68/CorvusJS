print(/[\D]/.test("5"), /[\D]/.test("a"));
print(/[\W]/.test("a"), /[\W]/.test("!"));
print(/[\S]/.test(" "), /[\S]/.test("a"));
print(/[\D\d]/.test("5"));
print(/[^\D]/.test("5"), /[^\D]/.test("a"));
print(/[\B]/.test("B"), /[\B]/.test("\b"));
print(/[\1]/.test("\x01"), /[\1]/.test("1"));
print(/[\12]/.test("\n"), /[\123]/.test("S"));
try {
  new RegExp("a{2,1}");
  print(false);
} catch (e) {
  print(true);
}
