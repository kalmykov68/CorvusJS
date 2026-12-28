// Consumer callbacks close the underlying iterator on abrupt completion,
// and the original error wins over an error thrown by IteratorClose.

class TestIterator extends Iterator {
  constructor() {
    super();
    this.closed = false;
  }
  next() {
    return { done: false, value: 1 };
  }
  return() {
    this.closed = true;
    return {};
  }
}

var iter = new TestIterator();
var calls = 0;
var message = "no-throw";
try {
  iter.every(function () {
    calls++;
    throw new Error("original");
  });
} catch (e) {
  message = e.message;
}
print("every", calls, iter.closed, message);

class ThrowingCloseIterator extends TestIterator {
  return() {
    this.closed = true;
    throw new Error("close-error");
  }
}

var iter2 = new ThrowingCloseIterator();
message = "no-throw";
try {
  iter2.forEach(function () {
    throw new Error("original");
  });
} catch (e) {
  message = e.message;
}
print("close-throws", iter2.closed, message);
