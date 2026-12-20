(async function () {
  var log = [];
  async function f() {
    await using a = { [Symbol.asyncDispose]: async function () {
      await Promise.resolve();
      log.push("a");
    } };
    await using b = { [Symbol.dispose]: function () { log.push("b"); } };
    log.push("body");
  }
  await f();
  print("normal", log.join(","));

  log = [];
  async function g() {
    await using a = { [Symbol.asyncDispose]: function () {
      return Promise.resolve().then(function () { log.push("a"); });
    } };
    return "ret";
  }
  print("return", await g(), log.join(","));

  try {
    await (async function () {
      await using q = { [Symbol.asyncDispose]: async function () {
        log.push("q");
      } };
      throw "body";
    })();
  } catch (e) { print("throw", e, log.join(",")); }

  try {
    await (async function () {
      await using a = { [Symbol.asyncDispose]: async function () {
        throw "dispose";
      } };
      throw "body";
    })();
  } catch (e) {
    print("suppressed", e instanceof SuppressedError, e.error, e.suppressed);
  }

  try {
    await (async function () {
      await using a = { [Symbol.asyncDispose]: async function () {
        throw "dispose";
      } };
    })();
  } catch (e) { print("only", e); }
})().catch(function (e) { print("unexpected", e); });
