print(new Date(Date.UTC(2016, 12, 1)).toISOString());
print(new Date(Date.UTC(2016, -1, 1)).toISOString());
print(new Date(Date.UTC(2016, 0, 0)).toISOString());
print(new Date(Date.UTC(2016, 0, 1, 24)).toISOString());
print(Date.UTC(2016, 12, 1) === Date.UTC(2017, 0, 1));
print(Date.UTC(2016, 0, 0) === Date.UTC(2015, 11, 31));

var d = new Date(Date.UTC(2016, 0, 1));
d.setUTCMonth(12, 1);
print(d.toISOString());
d.setUTCDate(0);
print(d.toISOString());

var local = new Date(2016, 12, 1);
print(local.getFullYear(), local.getMonth(), local.getDate());
