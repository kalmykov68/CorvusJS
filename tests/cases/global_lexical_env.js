// Global lexical bindings are persistent in the script realm and are not
// properties of the global object; direct eval sees them, strict eval does not
// leak lexical bindings, and var/function bindings stay on the global object.
const gx = 10;
let gy = 20;
class GC { value() { return 5; } }
const GS = Symbol("global-lexical");
function gf() { return gx + gy; }

print("values", gx, gy, new GC().value(), gf());
print("symbol", GS === GS, GS.description);
print("global-object", typeof globalThis.gx, typeof globalThis.gy,
  typeof globalThis.GC, typeof globalThis.gf);
gy = 21;
print("reassign", gy);
try { gx = 11; print("const-assign", "no-throw"); }
catch (e) { print("const-assign", e.name); }
print("eval-direct", (function () { return eval("gx + gy"); })());
print("eval-local-var", (function () { eval("var local = 3"); return local; })());
try { eval("'use strict'; let strictOnly = 1;"); print("strict-eval-leak", typeof strictOnly); }
catch (e) { print("strict-eval-leak", e.name); }
try { eval("var gx = 99"); print("eval-global-var-conflict", "no-throw"); }
catch (e) { print("eval-global-var-conflict", e.name); }
print("after-conflict", gx);
