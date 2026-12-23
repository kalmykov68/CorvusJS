program intl_programmatic_test;
{$mode objfpc}{$H+}

{ intl_programmatic_test — программная настройка Intl на уровне TJSEngine.
  Проверяет IntlDefaultLocale, RegisterIntlLocale с TJSIntlLocaleParams,
  изоляцию движков, встроенную локаль tr-TR и plural/currency metadata. }

uses
  SysUtils, jscore, jsengine;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('intl programmatic failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E, Other: TJSEngine;
  P: TJSIntlLocaleParams;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  Other := TJSEngine.Create;
  try
    Check(E.IntlDefaultLocale = 'en-US', 'initial default locale');

    E.IntlDefaultLocale := 'tr';
    Check(E.IntlDefaultLocale = 'tr-TR', 'tr canonical default');
    V := E.Evaluate('new Intl.NumberFormat().format(1234.5)',
      'intl-default-tr-number');
    Check(V.ToString = '1.234,5', 'tr default number');
    V := E.Evaluate('new Intl.NumberFormat(undefined, {style:"percent"})' +
      '.format(0.42)', 'intl-default-tr-percent');
    Check(V.ToString = '%42', 'tr percent before');
    V := E.Evaluate('new Intl.DateTimeFormat({timeZone:"UTC",' +
      'year:"numeric",month:"numeric",day:"numeric"})' +
      '.format(new Date(Date.UTC(2020,0,2)))', 'intl-default-tr-date');
    Check(V.ToString = '02.01.2020', 'tr default date');
    V := E.Evaluate('new Intl.PluralRules().select(1)',
      'intl-default-tr-plural');
    Check(V.ToString = 'one', 'tr plural one');
    V := E.Evaluate('new Intl.PluralRules().select(1.5)',
      'intl-default-tr-plural-frac');
    Check(V.ToString = 'other', 'tr plural fractional');

    E.IntlDefaultLocale := 'de';
    Check(E.IntlDefaultLocale = 'de-DE', 'de canonical default');
    Check(E.Evaluate('new Intl.NumberFormat().format(1234.5)',
      'intl-default-de').ToString = '1.234,5', 'de default number');

    E.IntlDefaultLocale := 'be';
    Check(E.IntlDefaultLocale = 'be-BY', 'be canonical default');
    Check(E.Evaluate('new Intl.DateTimeFormat({timeZone:"UTC",' +
      'year:"numeric",month:"numeric",day:"numeric"})' +
      '.format(new Date(Date.UTC(2020,0,2)))',
      'intl-default-be-date').ToString = '02.01.2020',
      'be default date');
    Check(E.Evaluate('new Intl.PluralRules().select(1.5)',
      'intl-default-be-plural').ToString = 'other',
      'be default plural');

    try
      E.IntlDefaultLocale := 'xx-YY';
      Check(False, 'unknown default locale must fail');
    except
      on EInvalidOp do ;
    end;

    P := DefaultIntlLocaleParams;
    P.DecimalSeparator := ',';
    P.GroupSeparator := '.';
    P.PercentSign := '%';
    P.PercentBefore := True;
    P.PercentSpace := False;
    P.CurrencyAfter := True;
    P.CurrencySpace := True;
    P.CurrencyEUR := 'EUR';
    P.DateOrder := 'DMY';
    P.DateSeparator := '.';
    P.DateTimeSeparator := ' ';
    P.Hour12 := False;
    P.HourCycle := 'h23';
    P.NumberingSystem := 'latn';
    P.PluralCardinal.One := 'n within 1..2 and c = 0 and e = 0';
    E.RegisterIntlLocale('it-IT', P);
    E.IntlDefaultLocale := 'it-IT';
    Check(E.IntlDefaultLocale = 'it-IT', 'programmatic default locale');
    Check(E.Evaluate('new Intl.NumberFormat().format(1234.5)',
      'intl-prog-number').ToString = '1.234,5',
      'programmatic number format');
    Check(E.Evaluate('new Intl.NumberFormat(undefined,' +
      '{style:"percent"}).format(0.42)',
      'intl-prog-percent').ToString = '%42',
      'programmatic percent placement');
    Check(E.Evaluate('new Intl.NumberFormat(undefined,' +
      '{style:"currency",currency:"EUR"}).format(1234.5)',
      'intl-prog-currency').ToString = '1.234,50 EUR',
      'programmatic currency symbol');
    Check(E.Evaluate('new Intl.DateTimeFormat({timeZone:"UTC",' +
      'year:"numeric",month:"numeric",day:"numeric"})' +
      '.format(new Date(Date.UTC(2020,0,2)))',
      'intl-prog-date').ToString = '02.01.2020',
      'programmatic date format');
    Check(E.Evaluate('new Intl.NumberFormat().formatToParts(1234.5)[1].type',
      'intl-prog-parts').ToString = 'group',
      'programmatic formatToParts');
    Check(E.Evaluate('new Intl.NumberFormat().resolvedOptions().locale',
      'intl-prog-resolved').ToString = 'it-IT',
      'programmatic resolved locale');

    // Программные plural-правила (within + c/e) используются PluralRules и
    // currencyDisplay:"name" (display-name падает на en-US-строку USD).
    Check(E.Evaluate('new Intl.PluralRules("it-IT").select(1.5)',
      'intl-prog-plural-within').ToString = 'one',
      'programmatic plural within');
    Check(E.Evaluate('new Intl.PluralRules("it-IT").select(3)',
      'intl-prog-plural-other').ToString = 'other',
      'programmatic plural other');
    Check(E.Evaluate('new Intl.NumberFormat("it-IT",' +
      '{style:"currency",currency:"USD",currencyDisplay:"name",' +
      'minimumFractionDigits:0,maximumFractionDigits:0}).format(2)',
      'intl-prog-cur-name').ToString = '2 US dollar',
      'programmatic plural in currency display name');

    // Видимые дробные разряды из minFractionDigits влияют на select().
    Check(E.Evaluate('new Intl.PluralRules("en-US",' +
      '{minimumFractionDigits:2}).select(1)',
      'intl-prog-en-min2').ToString = 'other',
      'plural visible fraction digits');

    Check(Other.IntlDefaultLocale = 'en-US', 'other engine default');
    Check(Other.Evaluate('new Intl.NumberFormat("it-IT").resolvedOptions().locale',
      'intl-prog-other').ToString = 'en-US',
      'programmatic locale is per-engine');
    Check(Other.Evaluate('new Intl.PluralRules("it-IT").select(1.5)',
      'intl-prog-other-plural').ToString = 'other',
      'programmatic plural metadata is per-engine');

    WriteLn('intl programmatic ok');
  finally
    Other.Free;
    E.Free;
  end;
end.
