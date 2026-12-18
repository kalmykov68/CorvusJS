function show(name, p) {
  p.then(function (v) { print(name, "ok", v); },
    function (e) { print(name, "err", e); });
}
Promise.resolve(1).then(5).then(function (v) { print("pass", v); });
Promise.reject("r").then(5).catch(function (e) { print("passrej", e); });
Promise.resolve({ then: 5 }).then(function (v) { print("thennonfn", typeof v); });
Promise.resolve({ get then() { throw "getter"; } }).catch(function (e) {
  print("thengetter", e);
});
var threw = new Promise(function () { throw "exec"; });
threw.catch(function (e) { print("exec", e); });
var twice = new Promise(function (res, rej) { res(1); res(2); rej(3); });
twice.then(function (v) { print("twice", v); });
var p = Promise.resolve(1);
print("resolveid", Promise.resolve(p) === p);
var resolveSelf;
var self = new Promise(function (res) { resolveSelf = res; });
resolveSelf(self);
self.catch(function (e) { print("self", e instanceof TypeError); });
var thenable = { then: function (res, rej) { res(8); rej(9); } };
Promise.resolve(thenable).then(function (v) { print("thenable", v); });
var last;
Promise.all([Promise.resolve(1), 2, 3]).then(function (v) {
  print("all", v.join(","));
});
Promise.all([1, Promise.reject("bad"), 3]).catch(function (e) {
  print("allbad", e);
});
Promise.race([new Promise(function () {}), Promise.resolve("first")])
  .then(function (v) { print("race", v); });
Promise.all(1).catch(function (e) { print("allnoniter", e instanceof TypeError); });
Promise.race(1).catch(function (e) { print("racenoniter", e instanceof TypeError); });
try { Promise(); print("ctor no"); } catch (e) { print("ctor", e instanceof TypeError); }
try { new Promise(1); print("exec no"); } catch (e) { print("execbad", e instanceof TypeError); }
Promise.resolve(1).then(function (v) { print("order1", v); });
queueMicrotask(function () { print("order2"); });
Promise.resolve(2).then(function (v) { print("order3", v); });
var raceEmpty = false;
Promise.race([]).then(function () { raceEmpty = true; },
  function () { raceEmpty = true; });
Promise.resolve().then(function (v) { print("resolveundef", v === undefined); });
Promise.reject().catch(function (e) { print("rejectundef", e === undefined); });
print("raceempty-sync", raceEmpty);
print("sync");
