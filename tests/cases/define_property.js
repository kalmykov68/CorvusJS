var o = {};
Object.defineProperty(o, 'x', { value: 1, writable: true, enumerable: true, configurable: true });
Object.defineProperty(o, 'x', { value: 2 });
print(o.x + ':' + Object.keys(o).join(','));
var d = Object.getOwnPropertyDescriptor(o, 'x');
print(d.writable + ':' + d.enumerable + ':' + d.configurable);

Object.defineProperty(o, 'y', { value: 3 });
d = Object.getOwnPropertyDescriptor(o, 'y');
print(o.y + ':' + d.writable + ':' + d.enumerable + ':' + d.configurable);
o.y = 4;
print(o.y);

var threw = false;
try { Object.defineProperty(o, 'y', { value: 5 }); } catch (e) { threw = true; }
print(threw + ':' + o.y);
Object.defineProperty(o, 'y', { value: 3 });
print(o.y);

var z = 0;
Object.defineProperty(o, 'acc', { get: function () { return 7; }, enumerable: true });
print(o.acc + ':' + Object.keys(o).join(','));
threw = false;
try { Object.defineProperty(o, 'acc', { value: 1 }); } catch (e) { threw = true; }
print(threw + ':' + o.acc);

var bad = false;
try { Object.defineProperty(o, 'bad', { value: 1, get: function () { return 2; } }); } catch (e) { bad = true; }
print(bad);
bad = false;
try { Object.defineProperty(o, 'bad2', { get: 1 }); } catch (e) { bad = true; }
print(bad);

var e = {};
Object.preventExtensions(e);
bad = false;
try { Object.defineProperty(e, 'q', { value: 1 }); } catch (ex) { bad = true; }
print(bad);
