print('sliceNeg', JSON.stringify([1, 2, 3, 4].slice(-1, -5)));
print('splitEmpty', JSON.stringify([
  ''.split(/(ab|cd)*/), ''.split(/(ab|cd)*/u), ''.split(/a/)
]));
print('splitEmptyCapture', JSON.stringify('hello'.split(/(ab|cd)*/)));
print('stringAt', 'abc'.at(1), 'abc'.at(-1), 'abc'.at(9),
  typeof 'abc'.at(9));
