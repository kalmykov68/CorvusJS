var get, set;
({get = 1} = {});
({set = 2} = {});
print("cover", get, set);
let fn = ({get = 3}) => get;
print("arrow-cover", fn({}));
var using, result = [];
for (using of [1, 2]) {}
print("using-of", using);
var of = [[9], [8], [7]];
for (using of of [0, 1, 2]) result.push(using);
print("using-of-of", result.length, result[0]);
for (using of = null;;) break;
for (using x = null;;) break;
print("using-c-for");
