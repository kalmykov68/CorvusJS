function m(p, s) {
  var r = new RegExp(p).exec(s);
  print(r === null ? 'null' : r.join('|') + '@' + r.index);
}
m('(a|ab)c', 'abc');
m('(a|ab)(c|bcd)', 'abcd');
m('(a|ab)(c|bcd)(d*)', 'abcd');
m('(a*)*', 'aaa');
m('(a?)*', 'aaa');
m('((a)|b)+', 'aab');
m('(a|b)+?', 'ab');
m('(?=(a+))a', 'aaa');
m('(a|b)*?c', 'abc');
m('(a?){2}', 'a');
