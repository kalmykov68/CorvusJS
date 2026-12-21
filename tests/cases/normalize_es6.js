function codes(s) {
  var out = [];
  for (var i = 0; i < s.length; i++) out.push(s.charCodeAt(i).toString(16));
  return out.join(',');
}

print(codes('e\u0301'.normalize('NFC')));
print(codes('\u00e9'.normalize('NFD')));
print(codes('A\u030A'.normalize('NFC')));
print(codes('\u212B'.normalize('NFD')));
print(codes('\uFB01'.normalize('NFKC')));
print(codes('\uAC00'.normalize('NFD')));
print(codes('\u1100\u1161'.normalize('NFC')));
print(codes('\u1E9B\u0323'.normalize('NFD')));
print(codes('\u1E9B\u0323'.normalize('NFKC')));
print(String.prototype.normalize.length);
try { 'x'.normalize('BAD'); } catch (e) { print(e instanceof RangeError); }
try { 'x'.normalize(Symbol('form')); } catch (e) { print(e instanceof TypeError); }
