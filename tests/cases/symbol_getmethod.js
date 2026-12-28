function checkThrow(label, fn) {
  try {
    fn();
    print(label, 'no-throw');
  } catch (e) {
    print(label, e.name);
  }
}

var replaceObj = {};
replaceObj[Symbol.replace] = 1;
checkThrow('replace-noncallable', function () { 'abc'.replace(replaceObj, 'x'); });
var matchObj = {};
matchObj[Symbol.match] = 1;
checkThrow('match-noncallable', function () { 'abc'.match(matchObj); });
var searchObj = {};
searchObj[Symbol.search] = 1;
checkThrow('search-noncallable', function () { 'abc'.search(searchObj); });
var splitObj = {};
splitObj[Symbol.split] = 1;
checkThrow('split-noncallable', function () { 'abc'.split(splitObj); });
var matchAllObj = {};
matchAllObj[Symbol.matchAll] = 1;
checkThrow('matchAll-noncallable', function () { 'abc'.matchAll(matchAllObj); });
var replaceAllObj = {};
replaceAllObj[Symbol.replace] = 1;
checkThrow('replaceAll-noncallable', function () { 'abc'.replaceAll(replaceAllObj, 'x'); });

var nullReplace = { toString: function () { return 'b'; } };
nullReplace[Symbol.replace] = null;
print('replace-null', 'abc'.replace(nullReplace, 'X'));

var nullMatch = { toString: function () { return 'b'; } };
nullMatch[Symbol.match] = null;
var m = 'abc'.match(nullMatch);
print('match-null', m[0], m.index);

var nullSearch = { toString: function () { return 'b'; } };
nullSearch[Symbol.search] = null;
print('search-null', 'abc'.search(nullSearch));

var nullSplit = { toString: function () { return 'b'; } };
nullSplit[Symbol.split] = null;
print('split-null', 'abc'.split(nullSplit).join('|'));

var nullMatchAll = { toString: function () { return 'b'; } };
nullMatchAll[Symbol.matchAll] = null;
var mi = 'abc'.matchAll(nullMatchAll).next().value;
print('matchAll-null', mi[0], mi.index);

var nullReplaceAll = { toString: function () { return 'b'; } };
nullReplaceAll[Symbol.replace] = null;
print('replaceAll-null', 'abc'.replaceAll(nullReplaceAll, 'X'));

var custom = {};
custom[Symbol.replace] = function (s, r) { return 'custom:' + s + ':' + r; };
print('replace-custom', 'abc'.replace(custom, 'x'));
