function show(label, fn) {
  try { print(label, fn()); }
  catch (e) { print(label, e.name); }
}

var arr = [1, 2];
arr[Symbol.iterator] = function () {
  var i = 0;
  return {
    next: function () {
      return i < 2 ? { value: ++i * 10, done: false } : { done: true };
    }
  };
};
print('array-custom', [...arr].join(','));

var obj = {
  [Symbol.iterator]: function () {
    var i = 0;
    return {
      next: function () {
        return i < 2 ? { value: 'v' + (++i), done: false } : { done: true };
      }
    };
  }
};
print('object-iter', [...obj].join(','));

var sp = [...'😀a'];
print('string-codepoint', sp.length, sp[0].codePointAt(0).toString(16), sp[1]);

show('noniterable', function () { return [...{ 0: 'x', length: 1 }].join(','); });

var bad = {};
bad[Symbol.iterator] = 1;
show('noncallable', function () { return [...bad].join(','); });

var callObj = {
  [Symbol.iterator]: function () {
    var i = 0;
    return {
      next: function () {
        return i < 2 ? { value: ++i, done: false } : { done: true };
      }
    };
  }
};
function pair(a, b) { return a + ':' + b; }
print('call-spread', pair(...callObj));

var arr2 = [1, 2];
arr2[Symbol.iterator] = function () {
  var i = 0;
  return {
    next: function () {
      return i < 2 ? { value: ++i * 3, done: false } : { done: true };
    }
  };
};
print('call-array-custom', Math.max(...arr2));

var cs = (function (a, b) {
  return a.codePointAt(0).toString(16) + ':' + b;
})(...'😀a');
print('call-string', cs);
