var a = [1, 2, 3];
var d = Object.getOwnPropertyDescriptor(a, 'length');
print(a.length + ':' + d.writable + ':' + d.enumerable + ':' + d.configurable);
Object.defineProperty(a, 'length', { value: 1 });
print(a.length + ':' + a.join(',') + ':' + d.writable);

var b = [1, 2, 3];
Object.defineProperty(b, 'length', { writable: false });
print(Object.getOwnPropertyDescriptor(b, 'length').writable + ':' +
  Object.isFrozen(b));
try { Object.defineProperty(b, 'length', { value: 2 }); } catch (e) { print('no-shrink'); }
try { Object.defineProperty(b, 'length', { writable: true }); } catch (e) { print('no-enable'); }

var c = [1, 2, 3];
Object.freeze(c);
print(Object.getOwnPropertyDescriptor(c, 'length').writable + ':' +
  Object.isFrozen(c));

function mapped(x) {
  Object.defineProperty(arguments, '0', { value: 9 });
  return x + ':' + arguments[0];
}
print(mapped(1));

function unmapped(x) {
  Object.defineProperty(arguments, '0', {
    get: function () { return 7; }, configurable: true
  });
  x = 5;
  return arguments[0] + ':' + x;
}
print(unmapped(1));

print(Object.getOwnPropertyNames([1, 2]).join(','));
