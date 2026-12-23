var log = [];
var s = new DisposableStack();
print('new', s.disposed, s instanceof DisposableStack,
  Object.getPrototypeOf(s) === DisposableStack.prototype);
var r = { [Symbol.dispose]: function () { log.push('r'); } };
print('use', s.use(r) === r, s.use(null), s.use(undefined));
s.adopt('v', function (v) { log.push('adopt:' + v); });
s.defer(function () { log.push('defer'); });
var moved = s.move();
print('move', s.disposed, moved.disposed, moved instanceof DisposableStack,
  s !== moved);
moved.dispose();
print('dispose', log.join(','), moved.disposed);
moved.dispose();
print('again', moved.disposed);
try { moved.use(r); } catch (e) { print('disposed', e.name); }
try { DisposableStack(); } catch (e) { print('nonew', e.name); }

var s2 = new DisposableStack();
try { s2.use({}); } catch (e) { print('missing', e.name); }
try { s2.use({ [Symbol.dispose]: null }); } catch (e) { print('nullprop', e.name); }
try { s2.use(1); } catch (e) { print('prim', e.name); }
s2.dispose();

var s3 = new DisposableStack();
s3.defer(function () { throw 'one'; });
try { s3.dispose(); } catch (e) { print('one', e); }

var s4 = new DisposableStack();
s4.defer(function () { throw 'a'; });
s4.defer(function () { throw 'b'; });
s4.defer(function () { throw 'c'; });
try { s4.dispose(); } catch (e) {
  print('sup', e instanceof SuppressedError, e.error,
    e.suppressed.error, e.suppressed.suppressed);
}

try { DisposableStack.prototype.dispose.call({}); }
catch (e) { print('badthis', e.name); }
try { Object.getOwnPropertyDescriptor(DisposableStack.prototype, 'disposed')
  .get.call({}); } catch (e) { print('getterthis', e.name); }

class MyStack extends DisposableStack {}
var m = new MyStack();
m.defer(function () { log.push('m'); });
var m2 = m.move();
print('sub', m.disposed, m2 instanceof DisposableStack,
  !(m2 instanceof MyStack),
  Object.getPrototypeOf(m2) === DisposableStack.prototype);
m2.dispose();

function NT() {}
NT.prototype = 1;
var viaNT = Reflect.construct(DisposableStack, [], NT);
print('nt', Object.getPrototypeOf(viaNT) === DisposableStack.prototype);
print('sym', DisposableStack.prototype[Symbol.dispose] ===
  DisposableStack.prototype.dispose,
  DisposableStack.prototype[Symbol.toStringTag],
  DisposableStack.prototype.dispose.length,
  DisposableStack.prototype.adopt.length);

async function runAsync() {
  var alog = [];
  var a = new AsyncDisposableStack();
  a.use({ [Symbol.asyncDispose]: function () {
    return Promise.resolve().then(function () { alog.push('a'); });
  } });
  a.use({ [Symbol.dispose]: function () { alog.push('b'); } });
  a.adopt(7, function (v) {
    return Promise.resolve().then(function () { alog.push('ad' + v); });
  });
  a.defer(function () { alog.push('d'); });
  var dv = await a.disposeAsync();
  print('async', dv, alog.join(','), a.disposed);
  await a.disposeAsync();
  print('asyncagain', a.disposed);

  var movedFrom = new AsyncDisposableStack();
  var mlog = [];
  movedFrom.defer(function () { mlog.push(1); });
  movedFrom.defer(function () { mlog.push(2); });
  var movedTo = movedFrom.move();
  await movedTo.disposeAsync();
  print('amove', movedFrom.disposed, movedTo.disposed, mlog.join(','));

  var n = new AsyncDisposableStack();
  n.use(null);
  await n.disposeAsync();
  print('anull', n.disposed);

  var empty = new AsyncDisposableStack();
  var p = empty.disposeAsync();
  print('apromise', p instanceof Promise, empty.disposed);
  await p;

  var seq = [];
  await Promise.all([
    Promise.resolve().then(function () { seq.push('job1'); }),
    empty.disposeAsync().then(function () { seq.push('dispose'); }),
    Promise.resolve().then(function () { seq.push('job2'); })
  ]);
  print('aemptyseq', seq.join(','));

  var nseq = [];
  var nawait = new AsyncDisposableStack();
  nawait.use(null);
  await Promise.all([
    Promise.resolve().then(function () { return 0; })
      .then(function () { nseq.push('job1'); }),
    nawait.disposeAsync().then(function () { nseq.push('dispose'); }),
    Promise.resolve().then(function () { return 0; })
      .then(function () { nseq.push('job2'); })
  ]);
  print('anullseq', nseq.join(','));

  var sup = new AsyncDisposableStack();
  sup.defer(function () { return Promise.reject('r1'); });
  sup.defer(function () { throw 'r2'; });
  try { await sup.disposeAsync(); }
  catch (e) {
    print('asup', e instanceof SuppressedError, e.error, e.suppressed);
  }

  try { await AsyncDisposableStack.prototype.disposeAsync.call(undefined); }
  catch (e) { print('abadthis', e.name); }
  try { new AsyncDisposableStack().use({}); }
  catch (e) { print('amissing', e.name); }
  print('asym', AsyncDisposableStack.prototype[Symbol.asyncDispose] ===
    AsyncDisposableStack.prototype.disposeAsync,
    AsyncDisposableStack.prototype[Symbol.toStringTag]);
}
runAsync().catch(function (e) { print('unexpected', e); });
