print('arab', new Intl.NumberFormat('en-US', {numberingSystem: 'arab'}).format(1234.5));
print('arabParts', JSON.stringify(new Intl.NumberFormat('en-US', {
  numberingSystem: 'arab'
}).formatToParts(12.5).map(p => p.type + ':' + p.value)));
print('code', new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'code'
}).format(1234.5));
print('narrow', new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'narrowSymbol'
}).format(1234.5));
print('signAlways', new Intl.NumberFormat('en-US', {
  signDisplay: 'always'
}).format(12.5), new Intl.NumberFormat('en-US', {
  signDisplay: 'always'
}).format(-12.5));
print('signNever', new Intl.NumberFormat('en-US', {
  signDisplay: 'never'
}).format(-12.5));
print('signExceptZero', [0, 2, -2].map(x => new Intl.NumberFormat('en-US', {
  signDisplay: 'exceptZero'
}).format(x)).join('|'));

var d0 = new Date(Date.UTC(2020, 0, 2, 0, 4, 5));
var d3 = new Date(Date.UTC(2020, 0, 2, 3, 4, 5));
function dt(d, hc) {
  return new Intl.DateTimeFormat('en-US', {
    timeZone: 'UTC', hour: 'numeric', minute: 'numeric', hourCycle: hc
  }).format(d);
}
print('h11', dt(d0, 'h11'), dt(d3, 'h11'));
print('h12', dt(d0, 'h12'), dt(d3, 'h12'));
print('h23', dt(d0, 'h23'), dt(d3, 'h23'));
print('h24', dt(d0, 'h24'), dt(d3, 'h24'));
print('hour12', new Intl.DateTimeFormat('en-US', {
  timeZone: 'UTC', hour: 'numeric', minute: 'numeric',
  hourCycle: 'h23', hour12: true
}).format(d3));
print('calendar', new Intl.DateTimeFormat('en-US', {
  calendar: 'iso8601'
}).resolvedOptions().calendar);
print('tz', new Intl.DateTimeFormat('en-US', {
  timeZone: 'utc'
}).resolvedOptions().timeZone);

var col = new Intl.Collator('en-US', {numeric: true});
print('numeric', col.compare('a2', 'a10') < 0, col.compare('a10', 'a2') > 0);
print('caseFirst', new Intl.Collator('en-US', {
  caseFirst: 'lower'
}).compare('a', 'A') < 0);
print('collatorOpts', JSON.stringify(new Intl.Collator('en-US', {
  usage: 'search', numeric: true, caseFirst: 'upper', collation: 'default'
}).resolvedOptions()));
print('pluralOpts', JSON.stringify(new Intl.PluralRules('en-US', {
  type: 'ordinal', minimumIntegerDigits: 2,
  minimumFractionDigits: 1, maximumFractionDigits: 2
}).resolvedOptions()));
