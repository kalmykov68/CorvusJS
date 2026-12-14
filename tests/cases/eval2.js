var x = 1;
function direct() { var x = 2; return eval('x'); }
function indirect() { var x = 3; var e = eval; return e('x'); }
function comma() { var x = 4; return (0, eval)('x'); }
function viaCall() { var x = 5; return eval.call(null, 'x'); }
function viaApply() { var x = 6; return eval.apply(null, ['x']); }
function shadow() { var eval = function () { return 'sh'; }; return eval('x'); }
function directVar() { eval('var z = 7'); return z; }
var e = eval;
e('var gvar = 8');
print(direct(), indirect(), comma(), viaCall(), viaApply(), shadow());
print(directVar(), gvar, eval('x'));
print(eval(42));
