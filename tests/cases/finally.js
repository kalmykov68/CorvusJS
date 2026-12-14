var s = "";
for (var i = 0; i < 3; i++) {
  try { if (i === 1) continue; s += "b" + i; } finally { s += "f" + i; }
}
print(s);
function g() { try { return "r"; } finally { print("gf"); } }
print(g());
function h() { try { throw new Error("x"); } finally { print("hf"); } }
try { h(); } catch (e) { print("caught", e.message); }
