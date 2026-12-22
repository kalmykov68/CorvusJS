// C4b: embedded CLDR data for en-US, ru-RU, de-DE and fr-FR.
print(new Intl.NumberFormat('en-US').format(1234.5));
print(new Intl.NumberFormat('ru-RU').format(1234.5));
print(new Intl.NumberFormat('de-DE').format(1234.5));
print(new Intl.NumberFormat('fr-FR').format(1234.5));
print(new Intl.NumberFormat('ru-RU', {style:'currency',currency:'RUB'}).format(1234.5));
print(new Intl.NumberFormat('de-DE', {style:'currency',currency:'EUR'}).format(1234.5));
print(new Intl.NumberFormat('fr-FR', {style:'percent'}).format(0.42));

var opts = {year:'numeric', month:'numeric', day:'numeric'};
var d = new Date(2020, 0, 2);
print(new Intl.DateTimeFormat('ru-RU', opts).format(d));
print(new Intl.DateTimeFormat('de-DE', opts).format(d));
print(new Intl.DateTimeFormat('fr-FR', opts).format(d));
print(new Intl.DateTimeFormat('ru-RU', {hour:'numeric',minute:'numeric',
  second:'numeric'}).format(new Date(2020, 0, 2, 3, 4, 5)));

var ru = new Intl.PluralRules('ru-RU');
print(ru.select(1), ru.select(2), ru.select(5), ru.select(11), ru.select(1.5));
var fr = new Intl.PluralRules('fr-FR');
print(fr.select(0), fr.select(2));
print(Intl.getCanonicalLocales('ru'), Intl.getCanonicalLocales('de'),
  Intl.getCanonicalLocales('fr'));
print(Intl.NumberFormat.supportedLocalesOf(
  ['ru-RU', 'en-GB', 'de-DE', 'fr-FR', 'xx']));
