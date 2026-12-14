var d = new Date(Date.UTC(2000, 0, 1, 0, 0, 0, 0));
d.setUTCFullYear(2001, 1, 2);
print(d.toISOString());
d.setUTCHours(3, 4, 5, 6);
print(d.toISOString());
d.setUTCMilliseconds(7);
print(d.toISOString());
d.setUTCSeconds(8, 9);
print(d.toISOString());
d.setUTCMinutes(10, 11, 12);
print(d.toISOString());
d.setUTCDate(20);
print(d.toISOString());
d.setUTCMonth(5, 15);
print(d.toISOString());
print(new Date(Date.UTC(2000, 0, 1)).getYear());
print(typeof d.toLocaleString(), typeof d.toLocaleDateString(),
  typeof d.toLocaleTimeString());
print(d.toLocaleDateString().length > 0);
