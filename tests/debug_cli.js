function work(limit) {
  var n = 0;
  for (var i = 0; i < limit; i++) {
    n += i;
  }
  return n;
}
print(work(3));
