print("ab", new ArrayBuffer(8).byteLength, Object.prototype.toString.call(new ArrayBuffer(0)));
var buf = new ArrayBuffer(8);
var u8 = new Uint8Array(buf);
u8[0] = 255; u8[1] = 128;
print("u8", u8.length, u8.byteLength, u8.byteOffset, u8[0], u8[1]);
var u16 = new Uint16Array(buf, 2, 2);
u16[0] = 0x1234; u16[1] = 65535;
print("u16", u16.length, u16.byteOffset, u16.byteLength, u16[0], u16[1]);
print("i8", new Int8Array([255, -1, -129]).join(","));
print("clamp", new Uint8ClampedArray([1.5, 2.5, 255, 300, -1]).join(","));
print("float", new Float32Array([1.5, -2.25])[0],
  new Float64Array([1.5, -2.25]).join(","));
var dv = new DataView(buf);
dv.setUint16(0, 0x1234);
print("dv", dv.getUint8(0), dv.getUint8(1), dv.getUint16(0), dv.getUint16(0, true));
dv.setBigInt64(0, -1n);
print("dvbig", dv.getBigInt64(0), dv.getBigUint64(0));
var b64 = new BigInt64Array([1n, -1n]);
var bu64 = new BigUint64Array([-1n]);
print("big", b64[0], b64[1], bu64[0]);
print("view", ArrayBuffer.isView(u8), ArrayBuffer.isView(dv), ArrayBuffer.isView(buf));
print("tags", Object.prototype.toString.call(u8), Object.prototype.toString.call(dv),
  Object.prototype.toString.call(buf));
print("keys", Object.keys(u16).join(","), u16.join(","));
print("arr", Array.from(u16).join(","), u16.map(function (x) { return x + 1; }).join(","),
  u16.filter(function (x) { return x > 1; }).join(","), u16.slice(1).join(","));
var sub = u16.subarray(1);
print("sub", sub.length, sub[0], sub.byteOffset);
var setTarget = new Uint8Array([1, 2, 3, 4]);
setTarget.set([9, 8], 1);
print("set", setTarget.join(","));
setTarget.copyWithin(0, 2);
print("copy", setTarget.join(","));
print("fill", new Uint8Array([1, 2, 3, 4]).fill(7, 1, 3).join(","));
print("sort", new Int16Array([3, 1, 2]).sort().join(","),
  new Int16Array([3, 1, 2]).sort(function (a, b) { return b - a; }).join(","));
print("reduce", new Uint8Array([1, 2, 3]).reduce(function (a, b) { return a + b; }, 0));
print("find", new Uint8Array([1, 2, 3]).findLast(function (x) { return x < 3; }),
  new Uint8Array([1, 2, 3]).findLastIndex(function (x) { return x < 3; }));
print("search", new Uint8Array([1, 2, 2]).includes(2), new Uint8Array([1, 2, 2]).indexOf(2),
  new Uint8Array([1, 2, 2]).lastIndexOf(2));
print("at", new Uint8Array([1, 2, 3]).at(-1), new Uint8Array([1, 2, 3]).at(9));
print("copyops", new Uint8Array([1, 2, 3]).toReversed().join(","),
  new Uint8Array([3, 1, 2]).toSorted().join(","),
  new Uint8Array([1, 2, 3]).with(0, 9).join(","));
print("from", Uint8Array.from([1, 2]), Uint8Array.from([1, 2], function (x) { return x * 2; }).join(","),
  Uint8Array.of(3, 4).join(","));
class MyU8 extends Uint8Array {}
var mine = new MyU8(2);
print("ctor", mine instanceof MyU8, mine.length, Uint8Array.BYTES_PER_ELEMENT,
  Uint16Array.BYTES_PER_ELEMENT, Object.getPrototypeOf(mine) === MyU8.prototype);
try { new Uint16Array(buf, 1); } catch (e) { print("align", e.name); }
try { new DataView(buf, 1, 8); } catch (e) { print("bounds", e.name); }
try { new BigInt64Array([1]); } catch (e) { print("bigmix", e.name); }
try { JSON.stringify(new Uint8Array([1])); print("json", true); } catch (e) { print("json", e.name); }
