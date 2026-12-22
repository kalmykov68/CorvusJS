print('locale', Intl.getCanonicalLocales('tr')[0]);
print('number', new Intl.NumberFormat('tr-TR').format(1234.5));
print('percent', new Intl.NumberFormat('tr-TR', {style: 'percent'}).format(0.42));
print('percentNeg', new Intl.NumberFormat('tr-TR', {style: 'percent'}).format(-0.42));
print('currency', new Intl.NumberFormat('tr-TR', {
  style: 'currency', currency: 'TRY'
}).format(1234.5));
print('currencyUsd', new Intl.NumberFormat('tr-TR', {
  style: 'currency', currency: 'USD'
}).format(1234.5));

var d = new Date(Date.UTC(2020, 0, 2, 3, 4, 5));
print('date', new Intl.DateTimeFormat('tr-TR', {
  timeZone: 'UTC', year: 'numeric', month: 'numeric', day: 'numeric'
}).format(d));
print('time', new Intl.DateTimeFormat('tr-TR', {
  timeZone: 'UTC', hour: 'numeric', minute: 'numeric', second: 'numeric'
}).format(d));

var pr = new Intl.PluralRules('tr-TR');
print('plural', [0, 1, 2, 5, 11, 1.5].map(x => pr.select(x)).join(','));
print('resolved', new Intl.NumberFormat('tr-TR').resolvedOptions().locale,
  new Intl.NumberFormat('tr-TR').resolvedOptions().numberingSystem);
print('supported', Intl.NumberFormat.supportedLocalesOf(['tr-TR', 'xx']));
