print(Date.parse('2016-01-01T00:00:00.123456Z') ===
  Date.UTC(2016, 0, 1, 0, 0, 0, 123));
print(Date.parse('2016-01-01T00:00:00+02:00') ===
  Date.UTC(2015, 11, 31, 22));
print(Date.parse('2016-01-01T00:00:00-05:30') ===
  Date.UTC(2016, 0, 1, 5, 30));
print(Date.parse('2016-01-01') === Date.UTC(2016, 0, 1));
print(Date.parse('bad'));
