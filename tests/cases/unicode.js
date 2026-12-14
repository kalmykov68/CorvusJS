print('äöü'.toUpperCase());
print('ÄÖÜ'.toLowerCase());
print('Привет'.toUpperCase());
print('ПРИВЕТ'.toLowerCase());
print('ä'.toLocaleUpperCase(), 'Ä'.toLocaleLowerCase());
print(/ä/i.test('Ä'), /ПРИВЕТ/i.test('привет'));
print('ä'.localeCompare('Ä'));
