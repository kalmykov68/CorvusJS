print("f16", new Float16Array([1.5, -2.25, 65504, 70000]).join(","),
  new Float16Array(2).length, Float16Array.BYTES_PER_ELEMENT,
  Math.f16round(1.1));
var dv16 = new DataView(new ArrayBuffer(2));
dv16.setFloat16(0, 1.5);
print("dvf16", dv16.getFloat16(0), dv16.getUint8(0), dv16.getUint8(1));
var bytes = new Uint8Array([72, 105, 33]);
print("b64", bytes.toBase64(), Uint8Array.fromBase64("SGkh").join(","));
print("hex", bytes.toHex(), Uint8Array.fromHex("486921").join(","));
var target = new Uint8Array(4);
var r = target.setFromBase64("SGkh");
print("setb64", r.read, r.written, target.join(","));
var h = new Uint8Array(4);
var rh = h.setFromHex("4869");
print("sethex", rh.read, rh.written, h.join(","));
var b = new ArrayBuffer(4, { maxByteLength: 8 });
print("rab", b.byteLength, b.maxByteLength, b.resizable, b.detached);
var v = new Uint8Array(b);
b.resize(6);
print("grow", b.byteLength, v.length);
b.resize(2);
print("shrink", b.byteLength, v.length);
var t = b.transfer(5);
print("transfer", t.byteLength, t.resizable, b.detached, b.byteLength);
var f = t.transferToFixedLength(3);
print("fixed", f.byteLength, f.resizable, t.detached);
print("detview", v.length, v[0]);
try { v[0] = 1; } catch (e) { print("detset", e.name); }
var fixed = new ArrayBuffer(8, { maxByteLength: 16 });
var fixedView = new DataView(fixed, 0, 8);
fixed.resize(4);
print("dvshrink", fixedView.byteLength, fixedView.byteOffset);
