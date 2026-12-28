// Iterator.prototype.constructor and @@toStringTag are accessors with
// SetterThatIgnoresPrototypeProperties; Object.prototype.toString ignores
// non-string tags and uses builtinTag rather than an internal class name.

function throwsName(fn) {
  try { fn(); return "no-throw"; }
  catch (e) { return e.name; }
}

var ctorDesc = Object.getOwnPropertyDescriptor(Iterator.prototype, "constructor");
print("ctor-desc",
  typeof ctorDesc.get, typeof ctorDesc.set,
  ctorDesc.enumerable, ctorDesc.configurable,
  ctorDesc.value, ctorDesc.writable);
print("ctor-get",
  ctorDesc.get() === Iterator,
  Iterator.prototype.constructor === Iterator);

var tagDesc = Object.getOwnPropertyDescriptor(Iterator.prototype, Symbol.toStringTag);
print("tag-desc",
  typeof tagDesc.get, typeof tagDesc.set,
  tagDesc.enumerable, tagDesc.configurable,
  tagDesc.get.call(undefined));

print("set-invalid",
  throwsName(function () { ctorDesc.set.call(undefined, 1); }),
  throwsName(function () { ctorDesc.set.call(Iterator.prototype, 1); }),
  throwsName(function () { tagDesc.set.call(null, "x"); }),
  throwsName(function () { tagDesc.set.call(Iterator.prototype, "x"); }));

var child = Object.create(Iterator.prototype);
ctorDesc.set.call(child, 5);
tagDesc.set.call(child, "X");
print("child", child.constructor, child[Symbol.toStringTag]);

var own = { constructor: 1 };
Object.defineProperty(own, Symbol.toStringTag, {
  value: "A", writable: true, enumerable: true, configurable: true
});
ctorDesc.set.call(own, 2);
tagDesc.set.call(own, "B");
print("own", own.constructor, own[Symbol.toStringTag]);

var frozenChild = Object.create(Iterator.prototype);
Object.freeze(Iterator.prototype);
tagDesc.set.call(frozenChild, "F");
print("frozen-child",
  frozenChild[Symbol.toStringTag],
  tagDesc.get.call(),
  Iterator.prototype[Symbol.toStringTag]);

var arrIter = [][Symbol.iterator]();
var arrProto = Object.getPrototypeOf(arrIter);
print("tag", Object.prototype.toString.call(arrIter));
Object.defineProperty(arrProto, Symbol.toStringTag, {
  configurable: true,
  get: function () { return new String("ShouldNotBeUnwrapped"); }
});
print("nonstr", Object.prototype.toString.call(arrIter));
delete arrProto[Symbol.toStringTag];
print("inherit", Object.prototype.toString.call(arrIter));

var map = new Map();
delete Map.prototype[Symbol.toStringTag];
print("map-notag", Object.prototype.toString.call(map));
