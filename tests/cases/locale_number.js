var s = (1234.5).toLocaleString();
print(typeof s, /[0-9]/.test(s));
print(true.toLocaleString());
print(NaN.toLocaleString(), Infinity.toLocaleString());
print((1000000).toLocaleString().length >= 7);
