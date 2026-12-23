"use strict";
var a = [1, 2, 3];
print('shift', a.shift(), a.join(','));
print('unshift', a.unshift(8, 9), a.join(','));
print('pop', a.pop(), a.join(','));

var h = [];
h.length = 2;
h.push(3);
print('holes', h.length, 0 in h, 2 in h, h.pop(), h.length);

Array.prototype[1] = 'proto';
var p = [10, 20, 30];
print('protoidx', p.shift(), p.length, p[0]);
delete Array.prototype[1];

var o = {};
var i;
for (i = 0; i < 200; i++) o['k' + i] = i;
for (i = 0; i < 150; i++) delete o['k' + i];
var keys = Object.keys(o);
print('tomb', keys.length, keys[0], keys[keys.length - 1], o.k199, o.k0);

var m = /(?<x>a)(b)/.exec('zab');
print('re', m[0], m[1], m[2], m.index, m.input, m.groups.x, Object.keys(m).join(','));
var md = /(a)(b)/d.exec('ab');
print('d', md.indices[0].join('-'), md.indices.groups, Object.keys(md).join(','));

function ctx() {
  this.x = 7;
  var obj = {x: 8};
  var loc = obj;
  return this.x + loc.x;
}
print('ctx', ctx.call({x: 5}));
