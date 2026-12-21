print(typeof Intl, typeof Intl.NumberFormat, typeof Intl.DateTimeFormat);
print(typeof Intl.Collator, typeof Intl.PluralRules);

var nf = new Intl.NumberFormat('en-US');
print(nf.format(1234567.89));
print(nf.format(0.5));
print(new Intl.NumberFormat('en-US', {useGrouping: false}).format(1234.5));
print(new Intl.NumberFormat('en-US', {
  minimumFractionDigits: 2, maximumFractionDigits: 2
}).format(1.2));
print(new Intl.NumberFormat('en-US', {style: 'percent'}).format(0.42));
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD'
}).format(1234.5));

var d = new Date(Date.UTC(2020, 0, 2, 3, 4, 5));
print(new Intl.DateTimeFormat('en-US', {
  timeZone: 'UTC', year: 'numeric', month: 'numeric', day: 'numeric'
}).format(d));
print(new Intl.DateTimeFormat('en-US', {
  timeZone: 'UTC', hour: 'numeric', minute: 'numeric', second: 'numeric'
}).format(d));

var c = new Intl.Collator('en-US');
print(c.compare('a', 'b') < 0, c.compare('b', 'a') > 0);

var pr = new Intl.PluralRules('en-US');
print(pr.select(1), pr.select(2));

print(Intl.getCanonicalLocales('en_US')[0]);
print(nf.resolvedOptions().locale, nf.resolvedOptions().maximumFractionDigits);
print(nf.formatToParts(1234.5).length);
