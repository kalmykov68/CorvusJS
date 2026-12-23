console.log('log', 1, true);
console.info('info');
console.warn('warn');
console.error('error');
console.debug('debug');
print(typeof console.log, typeof console.info, typeof console.warn,
  typeof console.error, typeof console.debug);
var r = console.log('returned');
print(r === undefined);
