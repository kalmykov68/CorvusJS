print('symbol ' + (typeof Symbol.asyncIterator));

async function syncValues() {
  var out = '';
  for await (var x of [1, 2, 3])
    out += x;
  return out;
}
syncValues().then(function (v) { print('sync ' + v); });

var asyncLog = '';
var asyncIterable = {
  [Symbol.asyncIterator]: function () {
    var i = 0;
    return {
      next: function () {
        asyncLog += 'n';
        return Promise.resolve(i < 3 ? { value: i++, done: false } : { done: true });
      },
      return: function () {
        asyncLog += 'r';
        return Promise.resolve({ done: true });
      }
    };
  }
};
async function asyncValues() {
  var out = '';
  for await (var x of asyncIterable)
    out += x;
  return out + ':' + asyncLog;
}
asyncValues().then(function (v) { print('async ' + v); });

function* syncGen() { yield 'a'; yield 'b'; }
async function fromGenerator() {
  var out = '';
  for await (var x of syncGen())
    out += x;
  return out;
}
fromGenerator().then(function (v) { print('gen ' + v); });

var closed = '';
var closable = {
  [Symbol.asyncIterator]: function () {
    var i = 0;
    return {
      next: function () { return Promise.resolve({ value: i++, done: false }); },
      return: function () { closed = 'closed'; return Promise.resolve({ done: true }); }
    };
  }
};
async function stop() {
  for await (var x of closable) {
    if (x === 2)
      break;
  }
  return closed;
}
stop().then(function (v) { print('break ' + v); });

async function stringValues() {
  var out = '';
  for await (var c of 'xy')
    out += c;
  return out;
}
stringValues().then(function (v) { print('string ' + v); });

async function argValues() {
  var out = 0;
  for await (var x of arguments)
    out += x;
  return out;
}
argValues(4, 5).then(function (v) { print('args ' + v); });

async function promisedValues() {
  var out = '';
  for await (var x of [Promise.resolve('p'), 'q'])
    out += x;
  return out;
}
promisedValues().then(function (v) { print('promised ' + v); });
