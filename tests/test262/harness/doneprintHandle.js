/*
 * CorvusJS Test262 async-completion harness ($DONE).
 * Evaluated only for tests with the `async` flag; prints the protocol lines
 * expected by the Test262 runner (`Test262:AsyncTestComplete` /
 * `Test262:AsyncTestFailure:...`).
 */
function $DONE(error) {
  if (error) {
    if (typeof error === 'object' && error !== null && 'name' in error) {
      print('Test262:AsyncTestFailure:' + error.name + ': ' + error.message);
    } else {
      print('Test262:AsyncTestFailure:Test262Error: ' + String(error));
    }
  } else {
    print('Test262:AsyncTestComplete');
  }
}
