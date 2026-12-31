/*
 * Явный Test262 host-harness для CorvusJS.
 *
 * Определяет $262 (global, evalScript, detachArrayBuffer, gc, IsHTMLDDA,
 * createRealm) и оборачивает print для фиксации завершения async-тестов.
 * createRealm создаёт настоящий отдельный TJSRealm, устанавливает на его
 * global низкоуровневые host-хуки и bootstrap-ит $262 уже внутри нового realm;
 * вложенный createRealm работает так же. Недоступные host-возможности
 * (agent, AbstractModuleSource) намеренно не подменяются заглушками.
 *
 * EN: Explicit Test262 host harness for CorvusJS. Defines $262 (global,
 * evalScript, detachArrayBuffer, gc, IsHTMLDDA, createRealm) and wraps print
 * for async completion. createRealm creates a real separate TJSRealm, installs
 * low-level host hooks on its global and bootstraps $262 inside the new realm;
 * nested createRealm works the same way. Unavailable host capabilities
 * (agent, AbstractModuleSource) are intentionally not stubbed.
 */
(function () {
  function init262(globalObj, initSource) {
    var nativePrint = globalObj.print;
    var nativeGC = globalObj.__corvus_test262_gc__;
    var nativeCreate = globalObj.__corvus_test262_create_realm__;
    var nativeIsHTMLDDA = globalObj.__corvus_test262_ishtmldda__;
    try {
      delete globalObj.__corvus_test262_gc__;
    } catch (e) {
    }
    try {
      delete globalObj.__corvus_test262_ishtmldda__;
    } catch (e) {
    }
    try {
      delete globalObj.__corvus_test262_create_realm__;
    } catch (e) {
    }

    if (typeof nativePrint === 'function') {
      globalObj.print = function (message) {
        var text = String(message);
        nativePrint.call(globalObj, text);
        if (text === 'Test262:AsyncTestComplete' ||
            text.indexOf('Test262:AsyncTestFailure:') === 0) {
          globalObj.__corvus_test262_async_done__ = true;
        }
      };
    }

    var host262 = {
      global: globalObj,
      evalScript: function (source) {
        return (0, globalObj.eval)(String(source));
      },
      detachArrayBuffer: function (buffer) {
        if (buffer === null ||
            (typeof buffer !== 'object' && typeof buffer !== 'function')) {
          throw new globalObj.TypeError(
            '$262.detachArrayBuffer: argument is not an object');
        }
        if (typeof buffer.transfer !== 'function') {
          throw new globalObj.TypeError(
            '$262.detachArrayBuffer: buffer is not an ArrayBuffer');
        }
        if (!buffer.detached) {
          buffer.transfer();
        }
      },
      gc: function () {
        if (typeof nativeGC !== 'function') {
          throw new globalObj.TypeError('$262.gc: GC is unavailable');
        }
        return nativeGC();
      },
      createRealm: function () {
        if (typeof nativeCreate !== 'function') {
          throw new globalObj.TypeError('$262.createRealm: unavailable');
        }
        var newGlobal = nativeCreate();
        var source = '(' + initSource + ')(globalThis,' +
          JSON.stringify(initSource) + ')';
        return newGlobal.eval(source);
      }
    };
    if (nativeIsHTMLDDA !== undefined) {
      host262.IsHTMLDDA = nativeIsHTMLDDA;
    }

    Object.defineProperty(globalObj, '__corvus_test262_async_done__', {
      value: false,
      writable: true,
      enumerable: false,
      configurable: true
    });
    Object.defineProperty(globalObj, '$262', {
      value: host262,
      writable: true,
      enumerable: false,
      configurable: true
    });
    return host262;
  }

  var initSource = init262.toString();
  init262(globalThis, initSource);
})();
