try { throw new Error("boom"); } catch (e) { print("caught", e.message); }
try { print("try"); } finally { print("finally"); }
try { throw new Error("x"); } catch (e) { print("c", e.message); } finally { print("f2"); }
function f() { try { return 1; } finally { print("fin"); } }
print(f());
