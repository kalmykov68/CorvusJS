print(/^(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)(k)(l)\12$/.test("abcdefghijkll"));
print(new RegExp("(a)\\12").test("a\n"));
print(/\1234/.test("S4"));
print(/\123/.test("S"));
print(/\8/.test("8"));
print(/\18/.test("\x018"));
print(/[\1234]/.test("S"), /[\1234]/.test("4"));
print(/(a)\2/.test("a\x02"), /(a)\2/.test("a2"));
