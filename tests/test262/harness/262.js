/*
 * Явный Test262 host-harness для CorvusJS.
 *
 * Определяет $262 (global, evalScript, detachArrayBuffer, gc, IsHTMLDDA) и
 * оборачивает print для фиксации завершения async-тестов. Недоступные
 * host-возможности (createRealm, agent, AbstractModuleSource) намеренно не
 * подменяются заглушками: run_full.py исключает такие тесты с явной причиной.
 *
 * EN: Explicit Test262 host harness for CorvusJS. Defines $262 (global,
 * evalScript, detachArrayBuffer, gc, IsHTMLDDA) and wraps print to record async
 * completion. Unavailable host capabilities (createRealm, agent,
 * AbstractModuleSource) are intentionally not stubbed; run_full.py excludes
 * such tests with an explicit reason.
 */
(function () {
  var nativePrint = globalThis.print;
  var nativeGC = globalThis.__corvus_test262_gc__;
  var nativeIsHTMLDDA = globalThis.__corvus_test262_ishtmldda__;
  try {
    delete globalThis.__corvus_test262_gc__;
  } catch (e) {
  }
  try {
    delete globalThis.__corvus_test262_ishtmldda__;
  } catch (e) {
  }

  if (typeof nativePrint === 'function') {
    globalThis.print = function (message) {
      var text = String(message);
      nativePrint.call(globalThis, text);
      if (text === 'Test262:AsyncTestComplete' ||
          text.indexOf('Test262:AsyncTestFailure:') === 0) {
        globalThis.__corvus_test262_async_done__ = true;
      }
    };
  }

  var host262 = {
    global: globalThis,
    evalScript: function (source) {
      return (0, eval)(String(source));
    },
    detachArrayBuffer: function (buffer) {
      if (buffer === null ||
          (typeof buffer !== 'object' && typeof buffer !== 'function')) {
        throw new TypeError('$262.detachArrayBuffer: argument is not an object');
      }
      if (typeof buffer.transfer !== 'function') {
        throw new TypeError('$262.detachArrayBuffer: buffer is not an ArrayBuffer');
      }
      if (!buffer.detached) {
        buffer.transfer();
      }
    },
    gc: function () {
      if (typeof nativeGC !== 'function') {
        throw new TypeError('$262.gc: GC is unavailable');
      }
      return nativeGC();
    }
  };
  if (nativeIsHTMLDDA !== undefined) {
    host262.IsHTMLDDA = nativeIsHTMLDDA;
  }

  Object.defineProperty(globalThis, '__corvus_test262_async_done__', {
    value: false,
    writable: true,
    enumerable: false,
    configurable: true
  });
  Object.defineProperty(globalThis, '$262', {
    value: host262,
    writable: true,
    enumerable: false,
    configurable: true
  });
})();
