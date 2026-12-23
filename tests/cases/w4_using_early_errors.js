function syntax(src) {
  try { eval(src); return 'ok'; } catch (e) { return e.name; }
}

print('place', syntax('if (true) using x = null;'),
  syntax('while (false) using x = null;'),
  syntax('do using x = null; while (false)'),
  syntax('for (;;) using x = null;'),
  syntax('label: using x = null;'));
print('valid', syntax('{ using x = null, y = null; }'),
  syntax('{ using x = null; using y = null; }'));
print('dupe', syntax('{ using x = null, x = null; }'));
print('lex', syntax('{ using x = null; let x = 1; }'),
  syntax('{ let x; using x = null; }'),
  syntax('{ using f = null; function f(){} }'),
  syntax('{ using C = null; class C {} }'));
print('var', syntax('{ using x = null; var x; }'),
  syntax('{ var x; using x = null; }'),
  syntax('for (using x = null; false;) { var x; }'),
  syntax('for (using x of [null]) { var x; }'));
print('param', syntax('function f(x){ using x = null; }'),
  syntax('function f(x){ { using x = null; } }'));
print('forin', syntax('for (using x in [1]) {}'));
print('catch', syntax('try {} catch (e) { using e = null; }'),
  syntax('try {} catch ({e}) { using e = null; }'),
  syntax('try {} catch (e) { { using e = null; } }'));
print('switch', syntax('switch(1){case 1: using x = null;}'),
  syntax('switch(1){default: await using x = null;}'));
print('class', syntax('class C { static { using await = null; } }'),
  syntax('class C { static { (() => { using await = null; })(); } }'),
  syntax('async function f(){ class C { static { await using x = null; } } }'),
  syntax('async function f(){ class C { static { using x = null; } } }'));
print('goal', syntax('using x = null;'),
  syntax('{ using [] = null; }'),
  syntax('{ using x = null, {} = null; }'),
  syntax('{ \\u0075sing x = null; }'));
print('awaitdstr', syntax("'use strict'; async function fn(){ for await ([arguments] of [[]]) {} }"),
  syntax("'use strict'; async function fn(){ for await ([eval] of [[]]) {} }"),
  syntax("'use strict'; async function fn(){ for await (var [arguments] of [[]]) {} }"));
try { eval('{ using x = null; x = 1; }'); print('assign no'); }
catch (e) { print('assign', e.name); }
try { eval('{ using x = null; }'); print('nullok'); }
catch (e) { print('nullerr', e.name); }
var using = [], x = 0;
{ using[x] = null; }
print('element', using[0], x);
var u, of = [[9], [8], [7]], res = [];
for (using of of [0, 1, 2]) res.push(using);
print('forusingof', res.length, res[0]);
for (using y = null;;) break;
for (using of = null;;) break;
print('forforms', 'ok');
