var p = {length: -1};
print(Array.prototype.push.call(p, 'x'), p.length, p[4294967295]);
var q = {length: 4294967296, 0: 'x'};
print(Array.prototype.slice.call(q, 0, 1).length);
var r = {length: 3.9, 0: 'a', 1: 'b', 2: 'c'};
print(Array.prototype.join.call(r, '-'));

print(isNaN(Date.parse('2016-13-01')));
print(Date.parse('2016-01-01T24:00:00Z') === Date.UTC(2016, 0, 2));
print(isNaN(Date.parse('2016-01-01T24:00:01Z')));

print((1.005).toFixed(2) + ':' + (2.675).toFixed(2));
print((1e-7).toPrecision(3) + ':' + (123456).toPrecision(3) + ':' +
  (999.9).toPrecision(3));
print((123.456).toPrecision(21));

print(Object.prototype.toString.call(new Error('e')) + ':' +
  Object.prototype.toString.call(Math) + ':' +
  Object.prototype.toString.call(JSON));
print('a,b'.split(',', -1).join('|') + ':' +
  'a,b'.split(',', Infinity).length);
var sorted = [undefined, 3, , 1];
sorted.sort();
print(sorted[0] + ':' + sorted[1] + ':' + sorted.hasOwnProperty(3));
var cmp = [3, 1, 2];
cmp.sort(function (a, b) { return a - b; });
print(cmp.join(','));
