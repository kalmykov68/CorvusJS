var d = new Date(0);
print(d.getTime(), d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate());
print(d.toISOString());
var e = new Date("2020-01-02T03:04:05.006Z");
print(e.toISOString(), e.getUTCHours(), e.getUTCMinutes(), e.getUTCSeconds(), e.getUTCMilliseconds());
print(Date.parse("2020-01-02T03:04:05.006Z") === e.getTime());
var u = Date.UTC(2020, 0, 2, 3, 4, 5, 6);
print(u === e.getTime());
