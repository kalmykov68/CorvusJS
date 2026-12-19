var log = '';
async function basic(x) {
  log += 'start;';
  var y = await x;
  log += 'got:' + y + ';';
  return y + 1;
}
var p = basic(5);
log += 'after;';
p.then(function (v) { print('basic ' + v); print('log ' + log); });

async function caught() {
  try {
    await Promise.reject('bad');
  } catch (e) {
    return 'caught:' + e;
  }
}
caught().then(function (v) { print(v); });

async function boom() {
  throw 'boom';
}
boom().then(null, function (e) { print('rejected ' + e); });

async function sum() {
  var s = 0;
  for (var i = 0; i < 4; i++)
    s += await i;
  return s;
}
sum().then(function (v) { print('sum ' + v); });

async function finallyTest() {
  try {
    return await 1;
  } finally {
    print('finally1');
    await 0;
    print('finally2');
  }
}
finallyTest().then(function (v) { print('finally-result ' + v); });

var obj = {
  value: 3,
  async method() { return this.value + await 2; }
};
class Box {
  constructor() { this.value = 5; }
  async method() { return this.value + await 1; }
  static async method() { return await 7; }
}
obj.method().then(function (v) { print('obj ' + v); });
new Box().method().then(function (v) { print('box ' + v); });
Box.method().then(function (v) { print('static ' + v); });

var arrow = async x => await x * 2;
arrow(4).then(function (v) { print('arrow ' + v); });
var arrow2 = async (a, b) => a + b;
arrow2(1, 2).then(function (v) { print('arrow2 ' + v); });

async function args() { return arguments.length + await 1; }
args(4, 5).then(function (v) { print('args ' + v); });

async function adopt() { return Promise.resolve(9); }
adopt().then(function (v) { print('adopt ' + v); });

async function noAwait() { return 11; }
print('sync ' + typeof noAwait().then);

var AF = Object.getPrototypeOf(async function () {}).constructor;
var dynamic = AF('x', 'return await x + 1;');
dynamic(10).then(function (v) { print('dynamic ' + v); });
print('proto ' + (async function () {}).prototype);
print('tag ' + Object.prototype.toString.call(AF.prototype));

var order = '';
async function ordered() { order += 'a'; await 0; order += 'b'; }
ordered();
Promise.resolve().then(function () { order += 'p'; });
order += 'c';
Promise.resolve().then(function () { print('order ' + order); });

async function self() { return self(); }
try { new self(); } catch (e) { print('new ' + e.name); }
