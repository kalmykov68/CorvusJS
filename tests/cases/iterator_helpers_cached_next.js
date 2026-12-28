// Iterator helpers use GetIteratorDirect: the underlying `next` method is read
// exactly once when the helper/consumer is created, not on every step.

function makeSource() {
  var gets = 0;
  var calls = 0;
  var src = {
    get next() {
      gets++;
      var i = 0;
      return function () {
        calls++;
        if (i >= 4) return { done: true, value: undefined };
        return { done: false, value: ++i };
      };
    },
    return: function () { return { done: true, value: undefined }; }
  };
  return { src: src, stats: function () { return gets + ":" + calls; } };
}

var a = makeSource();
var out = [];
Iterator.prototype.take.call(Iterator.prototype.map.call(a.src, function (v) { return v * 2; }), 3).forEach(function (v) { out.push(v); });
print("map-take", out.join(","), a.stats());

var b = makeSource();
print("filter", Iterator.prototype.toArray.call(Iterator.prototype.filter.call(b.src, function (v) { return v > 2; })).join(","),
  b.stats());

var c = makeSource();
print("drop", Iterator.prototype.toArray.call(Iterator.prototype.drop.call(c.src, 1)).join(","), c.stats());

var d = makeSource();
print("flatMap", Iterator.prototype.toArray.call(Iterator.prototype.flatMap.call(d.src, function (v) { return [v, v]; })).join(","),
  d.stats());
print("flatMap-exhaust", d.stats());

var e = makeSource();
print("reduce", Iterator.prototype.reduce.call(e.src, function (acc, v) { return acc + v; }, 0),
  e.stats());

var f = makeSource();
print("every", Iterator.prototype.every.call(f.src, function (v) { return v < 5; }), f.stats());

var helper = Iterator.prototype.map.call({ next: 0 }, function () { return 0; });
print("noncallable-create", "ok");
try { helper.next(); print("noncallable-next", "no-throw"); }
catch (err) { print("noncallable-next", err.name); }
try { Iterator.prototype.toArray.call({ next: 0 }); print("noncallable-toArray", "no-throw"); }
catch (err) { print("noncallable-toArray", err.name); }
