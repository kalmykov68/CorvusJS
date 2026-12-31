function check(label, source) {
  try {
    eval(source);
    print(label, "ACCEPTED");
  } catch (e) {
    print(label, e.name);
  }
}
check("paren", "(".repeat(1500) + "1" + ")".repeat(1500));
check("unary", "!".repeat(1500) + "1");
check("array", "[".repeat(1500) + "]".repeat(1500));
check("block", "{".repeat(1500) + "}".repeat(1500));
check("binding", "let " + "[".repeat(1500) + "a" + "]".repeat(1500) + " = [];");
print("survived");
