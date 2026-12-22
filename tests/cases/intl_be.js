print('locale', Intl.getCanonicalLocales('be')[0]);
print('number', new Intl.NumberFormat('be-BY').format(12345.5));
print('percent', new Intl.NumberFormat('be-BY', {style: 'percent'}).format(0.42));
print('percentNeg', new Intl.NumberFormat('be-BY', {
  style: 'percent'
}).format(-0.42));
print('currency', new Intl.NumberFormat('be-BY', {
  style: 'currency', currency: 'BYN'
}).format(1234.5));
print('currencyUsd', new Intl.NumberFormat('be-BY', {
  style: 'currency', currency: 'USD'
}).format(1234.5));

var d = new Date(Date.UTC(2020, 0, 2, 3, 4, 5));
print('date', new Intl.DateTimeFormat('be-BY', {
  timeZone: 'UTC', year: 'numeric', month: 'numeric', day: 'numeric'
}).format(d));
print('time', new Intl.DateTimeFormat('be-BY', {
  timeZone: 'UTC', hour: 'numeric', minute: 'numeric', second: 'numeric'
}).format(d));
print('dateTime', new Intl.DateTimeFormat('be-BY', {
  timeZone: 'UTC', year: 'numeric', month: 'numeric', day: 'numeric',
  hour: 'numeric', minute: 'numeric', second: 'numeric'
}).format(d));

var pr = new Intl.PluralRules('be-BY');
print('plural', [0, 1, 2, 3, 4, 5, 11, 12, 14, 21, 22, 25, 1.5, 2.5]
  .map(x => pr.select(x)).join(','));
var po = new Intl.PluralRules('be-BY', {type: 'ordinal'});
print('ordinal', [0, 1, 2, 3, 5, 11, 21, 22]
  .map(x => po.select(x)).join(','));
print('resolved', new Intl.NumberFormat('be-BY').resolvedOptions().locale,
  new Intl.DateTimeFormat('be-BY').resolvedOptions().hourCycle);
print('supported', Intl.NumberFormat.supportedLocalesOf(['be-BY', 'xx']));
