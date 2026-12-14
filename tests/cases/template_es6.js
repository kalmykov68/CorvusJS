var x = 2;
print(`a${x}b`);
print(`x${1 + 2}y${'z'}`);
print(`${x}`);
print(`line\nnext`);
print(`\u{1F600}`);

var y = 3;
print(`outer ${`inner ${y}`} end`);

var o = {
  x: 5,
  tag: function (strings, value) {
    return strings.length + ':' + strings[0] + ':' + strings[1] + ':' +
      value + ':' + strings.raw[0] + ':' + this.x;
  }
};
print(o.tag`a${x}b`);
