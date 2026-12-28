// R-02 regression coverage: huge Date arguments must not raise host
// "Invalid date/timestamp" errors; out-of-range values clip to NaN.

print('ctor-huge', new Date(2000, 0, 106752348147).getTime());
print('utc-huge', Date.UTC(2000, 0, 106752348147));
print('ctor-huge-ms', new Date(2000, 0, 1, 0, 0, 0, 1e300).getTime());

var d0 = new Date(NaN);
var calls = 0;
var value = { valueOf: function () { calls++; d0.setTime(0); return 1; } };
var result = d0.setFullYear(value);
print('setfull-year1', calls, result !== result, d0.getFullYear());
print('setfull-year1-value', typeof result);

var df1 = new Date(0);
df1.setFullYear(1.5);
print('fraction-year', df1.getFullYear());
var df2 = new Date(0);
df2.setMonth(1.5);
print('fraction-month', df2.getMonth());
var df3 = new Date(0);
df3.setUTCDate(1.5);
print('fraction-date', df3.getUTCDate());

var big = new Date(1970, 0, -99999999, 0, 0, 0, -1);
print('big-nan', big.getTime());
try {
  big.toISOString();
  print('big-iso', 'no-throw');
} catch (e) {
  print('big-iso', e.name);
}
