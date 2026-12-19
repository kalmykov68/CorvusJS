print("concat-array", [0].concat([1, 2]).join(","));
var spreadable = { 0: "a", 1: "b", length: 2 };
spreadable[Symbol.isConcatSpreadable] = true;
print("concat-spreadable", [0].concat(spreadable).join(","));
var noSpread = [1, 2];
noSpread[Symbol.isConcatSpreadable] = false;
var concatNoSpread = [0].concat(noSpread);
print("concat-nospread", concatNoSpread.length,
  concatNoSpread[1] === noSpread);

var unscopable = { x: 1, y: 2 };
unscopable[Symbol.unscopables] = { x: true };
var x = 10;
var y = 20;
with (unscopable) {
  print("unscopables", x, y);
}

function values() { return "outer-values"; }
var arrayWith = ["values"];
with (arrayWith) {
  print("array-unscopables", values());
}

var customMatch = {};
customMatch[Symbol.match] = function (s) { return "M:" + s; };
print("match", "abc".match(customMatch));

var customSearch = {};
customSearch[Symbol.search] = function (s) { return "S:" + s; };
print("search", "abc".search(customSearch));

var customSplit = {};
customSplit[Symbol.split] = function (s, limit) {
  return "P:" + s + ":" + limit;
};
print("split", "abc".split(customSplit, 3));

var customReplace = {};
customReplace[Symbol.replace] = function (s, r) { return "R:" + s + ":" + r; };
print("replace", "abc".replace(customReplace, "x"));

var customMatchAll = {};
customMatchAll[Symbol.matchAll] = function (s) { return "A:" + s; };
print("matchAll", "abc".matchAll(customMatchAll));
