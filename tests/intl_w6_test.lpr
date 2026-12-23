program intl_w6_test;
{$mode objfpc}{$H+}

{ intl_w6_test — W6 Intl extension: plural-правила (c/e, in/within) и
  collation metadata для JSON/программных локалей; currencyDisplay:"name"
  (one/few/many/other, видимые дробные разряды, plural-метаданные локали). }

uses
  SysUtils, jscore, jsengine;

const
  JSON_META =
    '{"locale":"xx-XX",' +
    '"plural":{' +
    '"cardinal":{' +
    '"one":"n = 1",' +
    '"few":"n % 10 in 2..4 and n % 100 not in 12..14",' +
    '"many":"n % 10 = 0 and n != 0"},' +
    '"ordinal":{"one":"n % 10 = 1 and n % 100 != 11"}},' +
    '"collation":{"order":"zyxwvutsrqponmlkjihgfedcba",' +
    '"caseFirst":"lower","numeric":true}}';
  JSON_WITHIN =
    '{"locale":"wa-WA","plural":{"cardinal":{"one":"n within 1..2"}}}';
  JSON_IN =
    '{"locale":"wi-WI","plural":{"cardinal":{"one":"n in 1..2"}}}';
  JSON_CE =
    '{"locale":"ce-CE","plural":{"cardinal":' +
    '{"one":"c = 0 and e = 0 and n = 1"}}}';
  JSON_NOTWITHIN =
    '{"locale":"nw-NW","plural":{"cardinal":{"one":"n not within 0..1"}}}';
  JSON_CUSTOM_CURRENCY =
    '{"locale":"pl-PL","plural":{"cardinal":{"one":"n = 2"}}}';
  JSON_PLAIN = '{"locale":"yy-YY"}';

function U8(const S: string): UnicodeString;
begin
  Result := UTF8Decode(AnsiString(S));
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('intl_w6 failed: ', AMessage);
    Halt(1);
  end;
end;

function EvalStr(E: TJSEngine; const ACode, ASource: UnicodeString): UnicodeString;
begin
  Result := E.Evaluate(ACode, ASource).ToString;
end;

var
  E: TJSEngine;
  P: TJSIntlLocaleParams;
  Raised: Boolean;
begin
  E := TJSEngine.Create;
  try
    E.RegisterIntlLocaleJSON(JSON_META);
    E.RegisterIntlLocaleJSON(JSON_WITHIN);
    E.RegisterIntlLocaleJSON(JSON_IN);
    E.RegisterIntlLocaleJSON(JSON_CE);
    E.RegisterIntlLocaleJSON(JSON_NOTWITHIN);
    E.RegisterIntlLocaleJSON(JSON_CUSTOM_CURRENCY);
    E.RegisterIntlLocaleJSON(JSON_PLAIN);

    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX").select(1)', 'p1') = 'one',
      'json cardinal one');
    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX").select(2)', 'p2') = 'few',
      'json cardinal few');
    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX").select(4)', 'p4') = 'few',
      'json cardinal few 4');
    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX").select(10)', 'p10') = 'many',
      'json cardinal many');
    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX").select(12)', 'p12') = 'other',
      'json cardinal other');
    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX").select(5)', 'p5') = 'other',
      'json cardinal other 5');
    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX",{type:"ordinal"}).select(1)',
      'po1') = 'one', 'json ordinal one');
    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX",{type:"ordinal"}).select(11)',
      'po11') = 'other', 'json ordinal 11');
    Check(EvalStr(E, 'new Intl.PluralRules("xx-XX",{type:"ordinal"}).select(2)',
      'po2') = 'other', 'json ordinal 2');

    // within включает дробные значения, in/not in — только целые.
    Check(EvalStr(E, 'new Intl.PluralRules("wa-WA").select(1.5)', 'wa15') = 'one',
      'within matches fraction');
    Check(EvalStr(E, 'new Intl.PluralRules("wa-WA").select(2)', 'wa2') = 'one',
      'within matches integer');
    Check(EvalStr(E, 'new Intl.PluralRules("wa-WA").select(3)', 'wa3') = 'other',
      'within outside range');
    Check(EvalStr(E, 'new Intl.PluralRules("wi-WI").select(1.5)', 'wi15') = 'other',
      'in rejects fraction');
    Check(EvalStr(E, 'new Intl.PluralRules("wi-WI").select(2)', 'wi2') = 'one',
      'in matches integer');
    Check(EvalStr(E, 'new Intl.PluralRules("nw-NW").select(1.5)', 'nw15') = 'one',
      'not within matches fraction outside');
    Check(EvalStr(E, 'new Intl.PluralRules("nw-NW").select(0.5)', 'nw05') = 'other',
      'not within rejects inside range');

    // c/e операнды равны 0 для стандартной записи.
    Check(EvalStr(E, 'new Intl.PluralRules("ce-CE").select(1)', 'ce1') = 'one',
      'c/e zero operands match');
    Check(EvalStr(E, 'new Intl.PluralRules("ce-CE").select(2)', 'ce2') = 'other',
      'c/e operands with non-one');

    // Видимые дробные разряды влияют на plural-категорию (1.00 -> v=2).
    Check(EvalStr(E,
      'new Intl.PluralRules("en-US",{minimumFractionDigits:2}).select(1)',
      'en-min2') = 'other', 'visible fraction digits affect plural');
    Check(EvalStr(E,
      'new Intl.PluralRules("ru-RU").select(1.5)',
      'ru-frac') = 'other', 'ru fractional cardinal');

    // Без plural-metadata загруженная локаль сохраняет fallback-поведение.
    Check(EvalStr(E, 'new Intl.PluralRules("yy-YY").select(1)',
      'plain1') = 'one', 'plain fallback one');
    Check(EvalStr(E, 'new Intl.PluralRules("yy-YY").select(2)',
      'plain2') = 'other', 'plain fallback other');

    // Collation metadata: обратный алфавит, caseFirst/numeric по умолчанию.
    Check(E.Evaluate('new Intl.Collator("xx-XX").compare("a", "b") > 0',
      'col-order').ToBoolean, 'json collation order');
    Check(E.Evaluate('new Intl.Collator("xx-XX").compare("a2", "a10") < 0',
      'col-numeric').ToBoolean, 'json collation numeric default');
    Check(EvalStr(E,
      'new Intl.Collator("xx-XX").resolvedOptions().caseFirst',
      'col-casefirst') = 'lower', 'json collation caseFirst default');
    Check(E.Evaluate('new Intl.Collator("xx-XX",{numeric:false})' +
      '.compare("a2", "a10") > 0',
      'col-numeric-override').ToBoolean, 'numeric option overrides metadata');
    Check(EvalStr(E,
      'new Intl.Collator("xx-XX",{caseFirst:"upper"}).resolvedOptions().caseFirst',
      'col-casefirst-override') = 'upper', 'caseFirst option overrides metadata');

    // Программные metadata через RegisterIntlLocale.
    P := DefaultIntlLocaleParams;
    P.PluralCardinal.One := 'n = 1 or n = 21';
    P.CollationOrder := 'zyxwvutsrqponmlkjihgfedcba';
    P.CollationCaseFirst := 'lower';
    P.CollationNumeric := True;
    E.RegisterIntlLocale('qq-QQ', P);
    Check(EvalStr(E, 'new Intl.PluralRules("qq-QQ").select(21)', 'qq21') =
      'one', 'programmatic plural rule');
    Check(EvalStr(E, 'new Intl.PluralRules("qq-QQ").select(3)', 'qq3') =
      'other', 'programmatic plural other');
    Check(E.Evaluate('new Intl.Collator("qq-QQ").compare("a", "b") > 0',
      'qq-col').ToBoolean, 'programmatic collation order');
    Check(E.Evaluate('new Intl.Collator("qq-QQ").compare("a2", "a10") < 0',
      'qq-num').ToBoolean, 'programmatic collation numeric');

    // Некорректное plural-условие отклоняется при регистрации.
    Raised := False;
    try
      E.RegisterIntlLocaleJSON(
        '{"locale":"zz-ZZ","plural":{"cardinal":{"one":"i ="}}}');
    except
      on EJSThrow do
        Raised := True;
    end;
    Check(Raised, 'invalid plural rule rejected');
    Check(E.Evaluate('Intl.PluralRules.supportedLocalesOf(["zz-ZZ"]).length',
      'zz-not-registered').ToNumber = 0, 'invalid locale not registered');

    // currencyDisplay:"name" для встроенных локалей: one/few/many/other и
    // видимые дробные разряды (валюта по умолчанию имеет 2 знака).
    Check(EvalStr(E,
      'new Intl.NumberFormat("en-US",{style:"currency",currency:"USD",' +
      'currencyDisplay:"name"}).format(1)',
      'cur-en-1') = '1.00 US dollars', 'en USD default 2 frac digits');
    Check(EvalStr(E,
      'new Intl.NumberFormat("en-US",{style:"currency",currency:"USD",' +
      'currencyDisplay:"name",minimumFractionDigits:0,' +
      'maximumFractionDigits:0}).format(1)',
      'cur-en-1-sing') = '1 US dollar', 'en USD singular no fraction');
    Check(EvalStr(E,
      'new Intl.NumberFormat("en-US",{style:"currency",currency:"USD",' +
      'currencyDisplay:"name"}).format(2)',
      'cur-en-2') = '2.00 US dollars', 'en USD plural');
    Check(EvalStr(E,
      'new Intl.NumberFormat("ru-RU",{style:"currency",currency:"RUB",' +
      'currencyDisplay:"name"}).format(1)',
      'cur-ru-default') = U8('1,00 российского рубля'),
      'ru RUB other with 2 fraction digits');
    Check(EvalStr(E,
      'new Intl.NumberFormat("ru-RU",{style:"currency",currency:"RUB",' +
      'currencyDisplay:"name",minimumFractionDigits:0,' +
      'maximumFractionDigits:0}).format(1)',
      'cur-ru-1') = U8('1 российский рубль'), 'ru RUB one');
    Check(EvalStr(E,
      'new Intl.NumberFormat("ru-RU",{style:"currency",currency:"RUB",' +
      'currencyDisplay:"name",minimumFractionDigits:0,' +
      'maximumFractionDigits:0}).format(2)',
      'cur-ru-2') = U8('2 российских рубля'), 'ru RUB few');
    Check(EvalStr(E,
      'new Intl.NumberFormat("ru-RU",{style:"currency",currency:"RUB",' +
      'currencyDisplay:"name",minimumFractionDigits:0,' +
      'maximumFractionDigits:0}).format(5)',
      'cur-ru-5') = U8('5 российских рублей'), 'ru RUB many');
    Check(EvalStr(E,
      'new Intl.NumberFormat("ru-RU",{style:"currency",currency:"RUB",' +
      'currencyDisplay:"name"}).format(1.5)',
      'cur-ru-frac') = U8('1,50 российского рубля'), 'ru RUB other fraction');
    Check(EvalStr(E,
      'new Intl.NumberFormat("be-BY",{style:"currency",currency:"RUB",' +
      'currencyDisplay:"name"}).format(1.5)',
      'cur-be-frac') = U8('1,50 расійскага рубля'), 'be RUB other fraction');
    Check(EvalStr(E,
      'new Intl.NumberFormat("en-US",{style:"currency",currency:"USD",' +
      'currencyDisplay:"name",minimumFractionDigits:0,' +
      'maximumFractionDigits:3}).format(1.234)',
      'cur-en-max3') = '1.234 US dollars', 'currency name maxFractionDigits');
    Check(EvalStr(E,
      'new Intl.NumberFormat("de-DE",{style:"currency",currency:"EUR",' +
      'currencyDisplay:"name"}).format(2)',
      'cur-de') = '2,00 Euro', 'de EUR name');
    Check(EvalStr(E,
      'new Intl.NumberFormat("tr-TR",{style:"currency",currency:"TRY",' +
      'currencyDisplay:"name"}).format(1)',
      'cur-tr') = U8('1,00 Türk Lirası'), 'tr TRY name');
    Check(EvalStr(E,
      'new Intl.NumberFormat("en-US",{style:"currency",currency:"USD",' +
      'currencyDisplay:"name"}).resolvedOptions().currencyDisplay',
      'cur-resolved') = 'name', 'resolved currencyDisplay name');
    Check(EvalStr(E,
      'new Intl.NumberFormat("en-US",{style:"currency",currency:"USD",' +
      'currencyDisplay:"name"}).formatToParts(2)' +
      '.filter(function(p){return p.type === "currency";})[0].value',
      'cur-parts') = 'US dollars', 'formatToParts currency display name');

    // Загруженная локаль использует свои plural-правила для display-name
    // (таблица имён падает на en-US-строку того же кода валюты).
    Check(EvalStr(E,
      'new Intl.NumberFormat("pl-PL",{style:"currency",currency:"USD",' +
      'currencyDisplay:"name",minimumFractionDigits:0,' +
      'maximumFractionDigits:0}).format(2)',
      'cur-custom-2') = '2 US dollar',
      'custom locale plural metadata in currency display name');
    Check(EvalStr(E,
      'new Intl.NumberFormat("pl-PL",{style:"currency",currency:"USD",' +
      'currencyDisplay:"name",minimumFractionDigits:0,' +
      'maximumFractionDigits:0}).format(1)',
      'cur-custom-1') = '1 US dollars',
      'custom locale plural other in currency display name');

    WriteLn('intl_w6 ok');
  finally
    E.Free;
  end;
end.
