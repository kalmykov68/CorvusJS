// C1: fixed-length SharedArrayBuffer slice/species and getters.
var sab = new SharedArrayBuffer(8);
var bytes = new Uint8Array(sab);
for (var i = 0; i < bytes.length; i++) bytes[i] = 10 + i;

var part = sab.slice(2, 6);
var pb = new Uint8Array(part);
print(part.byteLength, pb[0], pb[3]);

var tail = sab.slice(2, undefined);
print(tail.byteLength);

var bigger;
var C = {};
C[Symbol.species] = function (len) {
  bigger = new SharedArrayBuffer(10);
  return bigger;
};
sab.constructor = C;
var r = sab.slice(2, 6);
print(r === bigger, r.byteLength, new Uint8Array(r)[0], new Uint8Array(r)[3],
  new Uint8Array(r)[9]);

C[Symbol.species] = function (len) { return new SharedArrayBuffer(1); };
try { sab.slice(0, 4); print('small accepted'); }
catch (e) { print('small rejected', e instanceof TypeError); }

C[Symbol.species] = function (len) { return new ArrayBuffer(len); };
try { sab.slice(0, 4); print('nonshared accepted'); }
catch (e) { print('nonshared rejected', e instanceof TypeError); }

C[Symbol.species] = {};
try { sab.slice(0, 4); print('nonctor accepted'); }
catch (e) { print('nonctor rejected', e instanceof TypeError); }

sab.constructor = undefined;
var dflt = sab.slice();
print(dflt instanceof SharedArrayBuffer, dflt.byteLength,
  new Uint8Array(dflt)[7]);
