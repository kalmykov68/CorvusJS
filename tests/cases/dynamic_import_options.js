// Dynamic import options/import attributes: synchronous enumeration,
// undefined vs null options, non-object with, non-string attribute values,
// and abrupt getter/ownKeys rejection preserving the thrown value.

var syncLog = [];
var options = {
  with: new Proxy({}, {
    ownKeys: function () { return ["type"]; },
    get: function (target, key) {
      syncLog.push(String(key));
      return "json";
    },
    getOwnPropertyDescriptor: function () {
      return { configurable: true, enumerable: true, value: "json" };
    }
  })
};
var validPromise = import("./missing-options_FIXTURE.json", options);
print("sync-log", syncLog.join(","));

function rejectName(p) {
  return p.then(function () { return "fulfilled"; },
    function (e) { return e.name; });
}

var getThrown = new Error("get-boom");
var ownThrown = new Error("own-boom");
var withGetter = {};
Object.defineProperty(withGetter, "", {
  enumerable: true,
  get: function () { throw getThrown; }
});
var getPromise = import("./missing-options.js", { with: withGetter });
var ownPromise = import("./missing-options.js", {
  with: new Proxy({}, {
    ownKeys: function () { throw ownThrown; }
  })
});

var invalidPromise = Promise.all([
  rejectName(import("./missing-options.js", null)),
  rejectName(import("./missing-options.js", false)),
  rejectName(import("./missing-options.js", { with: null })),
  rejectName(import("./missing-options.js", { with: { "": 1 } })),
  rejectName(import("./missing-options.js", undefined)),
  rejectName(import("./missing-options.js", { with: undefined })),
  rejectName(validPromise)
]);
var thrownPromise = Promise.all([
  getPromise.then(function () { return "fulfilled"; },
    function (e) { return e === getThrown ? "same" : "different"; }),
  ownPromise.then(function () { return "fulfilled"; },
    function (e) { return e === ownThrown ? "same" : "different"; })
]);
Promise.all([invalidPromise, thrownPromise]).then(function (results) {
  print("invalid", results[0].join(","));
  print("thrown", results[1].join(","));
});
