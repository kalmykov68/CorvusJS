function sloppy() {
  eval('sloppyGlobal = 1');
  return sloppyGlobal;
}
print(sloppy());

function strictEval() {
  'use strict';
  try {
    eval('strictGlobal = 1');
  } catch (e) {
    return 'threw';
  }
  return 'no';
}
print(strictEval(), typeof strictGlobal);

function strictThis() {
  'use strict';
  return eval('this === undefined');
}
print(strictThis());

var indirect = eval;
print(indirect('var indirectGlobal = 3; indirectGlobal'));
