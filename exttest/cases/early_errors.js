function checkReject(code, label) {
  try {
    eval(code);
    print(label, "ACCEPTED");
  } catch (e) {
    print(label, e.name);
  }
}
checkReject("[a] += 1", "arr-compound");
checkReject("({}) += 1", "obj-compound");
checkReject("[a] ||= 1", "arr-logical");
checkReject("({}) &&= 1", "obj-logical");
checkReject("({})++", "obj-update");
checkReject("var [a];", "var-pattern");
checkReject("let {x};", "let-pattern");
checkReject("for (var [a]; false; ) ;", "for-var-pattern");
checkReject("for (let {x}; false; ) ;", "for-let-pattern");
checkReject("delete this.#x", "delete-private");
checkReject("class C { #x; m(){ delete this.#x; } }", "class-delete-private");
print("valid", eval("var [a] = [5]; a"));
