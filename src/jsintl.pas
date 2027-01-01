unit jsintl;
{$mode objfpc}{$H+}

{ jsintl — Intl для en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY (HOST-1/C4b).
  Назначение: getCanonicalLocales, NumberFormat, DateTimeFormat, Collator,
  PluralRules, supportedLocalesOf, программные параметры локали
  (TJSIntlLocaleParams/RegisterLocale) и per-engine default locale. Форматирование
  берёт read-only данные из jsintldata (CLDR 44/Unicode 15.1), не использует
  глобального состояния. W6: JSON/программные локали могут задавать
  plural-правила (операнды n/i/v/w/f/t/c/e, in/within) и
  collation-алфавит/дефолты; currencyDisplay:"name" использует
  display-name таблицу jsintldata (one/few/many/other для семи валют и шести
  локалей), видимые дробные разряды, plural-метаданные локали и en-US
  fallback по коду валюты. Языковые теги и enum-опции Intl валидируются с
  RangeError (BCP47-подобная структура, запрет NUL/не-ASCII); пустые options
  DateTimeFormat для de/be дают дефолтный паттерн d.M.y без ведущих нулей.
  EN: Intl for en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY (HOST-1/C4b):
  getCanonicalLocales, NumberFormat, DateTimeFormat, Collator, PluralRules,
  supportedLocalesOf, programmatic locale parameters and per-engine default
  locale. Formatting uses read-only jsintldata (CLDR 44/Unicode 15.1) and no
  global state. W6 adds plural/collation metadata for JSON/programmatic locales
  (n/i/v/w/f/t/c/e operands, in/within) and currencyDisplay:"name" with
  one/few/many/other forms, visible fraction digits and locale plural metadata.
  Language tags and Intl enum options are validated with RangeError
  (BCP47-like structure, NUL/non-ASCII rejected); empty DateTimeFormat options
  for de/be use the d.M.y default pattern without leading zeros.
  Полный Intl API (INT-CORE): Locale, RelativeTimeFormat, ListFormat,
  DisplayNames, Segmenter (с итератором Segments), DurationFormat,
  supportedValuesOf/__corvusStub, selectRange, расширения NumberFormat
  (notation/compact/unit/currencySign/significant digits/formatRange) и
  DateTimeFormat (dateStyle/timeStyle/fractionalSecondDigits/weekday/era/
  2-digit year/formatRange). Форматтеры новых классов используют английские
  данные jsintldata; set локалей остаётся 6 встроенных.
  NumberFormat.formatToParts выполняет ToNumber аргумента один раз;
  minimumIntegerDigits применяется также в scientific/engineering и
  significant-digits ветках; unit-суффикс выводится только при style:'unit';
  signDisplay:'exceptZero' не добавляет '+' к NaN.
  Связи: используется jsengine после jsdate; зависит от jscore/jsvm/jsdate/
  jsintldata.
  Per-realm: прототипы Intl хранятся в TJSRealm, конструкторы учитывают
  newTarget realm; локали/параметры синхронизируются между realm через
  CopyLocalesFrom при создании realm.
  EN: Per-realm: Intl prototypes live in TJSRealm, constructors honor the
  newTarget realm; locales/parameters are synchronized across realms via
  CopyLocalesFrom on realm creation.
  EN: Full Intl API (INT-CORE): Locale, RelativeTimeFormat, ListFormat,
  DisplayNames, Segmenter (with Segments iterator), DurationFormat,
  supportedValuesOf/__corvusStub, selectRange, NumberFormat extensions
  (notation/compact/unit/currencySign/significant digits/formatRange) and
  DateTimeFormat extensions (dateStyle/timeStyle/fractionalSecondDigits/
  weekday/era/2-digit year/formatRange). New formatters use English
  jsintldata tables; the supported locale set stays at six built-ins.
  NumberFormat.formatToParts coerces its argument once; minimumIntegerDigits
  also pads scientific/engineering and significant-digits output; the unit
  suffix is emitted only for style:'unit'; signDisplay:'exceptZero' does not
  prepend '+' to NaN.
  EN: Used by jsengine after jsdate; depends on jscore/jsvm/jsdate/
  EN: jsintldata. }

interface

uses
  SysUtils, Classes, DateUtils, Math, jscore, jsvm, jsdate, jsintldata,
  jsjson;

type
  TJSIntlSupport = class;
  TIntlLocaleInfo = class
  public
    Name: UnicodeString;
    Data: TIntlLocaleData;
    NumberingSystem: UnicodeString;
    Calendar: UnicodeString;
    HourCycle: UnicodeString;
    Currencies: TStringList;
    PluralCardinal: TIntlPluralRuleSet;
    PluralOrdinal: TIntlPluralRuleSet;
    CollationOrder: UnicodeString;
    CollationCaseFirst: UnicodeString;
    CollationNumeric: Boolean;
    constructor Create(const AName: UnicodeString; const AData: TIntlLocaleData);
    destructor Destroy; override;
    function CurrencySymbol(const ACode: UnicodeString): UnicodeString;
  end;

  // Условия CLDR-подобных plural-правил для JSON/программных локалей.
  // EN: CLDR-like plural-rule conditions for JSON/programmatic locales.
  TJSIntlPluralRuleParams = record
    Zero: UnicodeString;
    One: UnicodeString;
    Two: UnicodeString;
    Few: UnicodeString;
    Many: UnicodeString;
    Other: UnicodeString;
  end;

  // Программные параметры локали для TJSEngine.RegisterIntlLocale.
  // EN: Programmatic locale parameters for TJSEngine.RegisterIntlLocale.
  TJSIntlLocaleParams = record
    DecimalSeparator: UnicodeString;
    GroupSeparator: UnicodeString;
    PercentSign: UnicodeString;
    PercentSpace: Boolean;
    PercentBefore: Boolean;
    CurrencyAfter: Boolean;
    CurrencySpace: Boolean;
    DateOrder: UnicodeString; // 'MDY' или 'DMY'
    DateSeparator: UnicodeString;
    DateTimeSeparator: UnicodeString;
    Hour12: Boolean;
    HourCycle: UnicodeString; // h11/h12/h23/h24; пусто — из Hour12
    AM: UnicodeString;
    PM: UnicodeString;
    NumberingSystem: UnicodeString; // latn/arab/arabext/deva/beng/thai/fullwide
    Calendar: UnicodeString;        // gregory/iso8601
    CurrencyUSD, CurrencyEUR, CurrencyRUB, CurrencyGBP, CurrencyJPY,
    CurrencyTRY, CurrencyBYN: UnicodeString;
    PluralCardinal: TJSIntlPluralRuleParams;
    PluralOrdinal: TJSIntlPluralRuleParams;
    CollationOrder: UnicodeString;
    CollationCaseFirst: UnicodeString; // false/upper/lower
    CollationNumeric: Boolean;
  end;

  TJSIntlBoundKind = (ibkNumberFormat, ibkDateFormat, ibkCollatorCompare);
  TJSIntlNumberStyle = (insDecimal, insPercent, insCurrency, insUnit);

  TJSIntlNumberFormat = class(TJSObject)
  public
    Locale: UnicodeString;
    NumberingSystem: UnicodeString;
    MinimumIntegerDigits: Integer;
    MinimumFractionDigits: Integer;
    MaximumFractionDigits: Integer;
    UseGrouping: Boolean;
    Style: TJSIntlNumberStyle;
    Currency: UnicodeString;
    CurrencyDisplay: UnicodeString;
    SignDisplay: UnicodeString;
    Notation: UnicodeString;
    CompactDisplay: UnicodeString;
    UnitCode: UnicodeString;
    UnitDisplay: UnicodeString;
    CurrencySign: UnicodeString;
    MinimumSignificantDigits: Integer;
    MaximumSignificantDigits: Integer;
    Owner: TJSIntlSupport;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function FormatValue(const AValue: TJSValue): UnicodeString;
    function FormatParts(const AValue: TJSValue): TJSArray;
    function FormatRange(const AStart, AEnd: TJSValue): UnicodeString;
    function FormatRangeParts(const AStart, AEnd: TJSValue): TJSArray;
  end;

  TJSIntlDateTimeFormat = class(TJSObject)
  public
    Locale: UnicodeString;
    TimeZone: UnicodeString;
    Calendar: UnicodeString;
    HourCycle: UnicodeString;
    ShowYear, ShowMonth, ShowDay: Boolean;
    ShowHour, ShowMinute, ShowSecond: Boolean;
    Hour12: Boolean;
    DateStyle: UnicodeString;
    TimeStyle: UnicodeString;
    FractionalSecondDigits: Integer;
    WeekdayStyle: UnicodeString;
    EraStyle: UnicodeString;
    Year2Digit: Boolean;
    // True, когда год/месяц/день включены fallback-путём (пустые options):
    // для de/be CLDR-дефолт использует d.M.y без ведущих нулей.
    // EN: True when year/month/day were enabled by the empty-options
    // fallback; de/be default CLDR date pattern is d.M.y without padding.
    DefaultDatePattern: Boolean;
    Owner: TJSIntlSupport;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function FormatValue(const AValue: TJSValue): UnicodeString;
    function FormatParts(const AValue: TJSValue): TJSArray;
    function FormatRange(const AStart, AEnd: TJSValue): UnicodeString;
    function FormatRangeParts(const AStart, AEnd: TJSValue): TJSArray;
  end;

  TJSIntlCollator = class(TJSObject)
  public
    Locale: UnicodeString;
    Sensitivity: UnicodeString;
    Numeric: Boolean;
    Usage: UnicodeString;
    CaseFirst: UnicodeString;
    Collation: UnicodeString;
    CollationOrder: UnicodeString;
    Owner: TJSIntlSupport;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function CompareValues(const ALeft, ARight: TJSValue): Integer;
  end;

  TJSIntlPluralRules = class(TJSObject)
  public
    Locale: UnicodeString;
    RuleType: UnicodeString;
    MinimumIntegerDigits: Integer;
    MinimumFractionDigits: Integer;
    MaximumFractionDigits: Integer;
    Owner: TJSIntlSupport;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function SelectValue(const AValue: TJSValue): UnicodeString;
    function SelectRangeValue(const AStart, AEnd: TJSValue): UnicodeString;
  end;

  // Intl.Locale: канонизированный BCP47-тег с опциями и Unicode-расширением.
  // EN: Intl.Locale: canonicalized BCP47 tag with options/Unicode extension.
  TJSIntlLocale = class(TJSObject)
  public
    Tag: UnicodeString;
    Language: UnicodeString;
    Script: UnicodeString;
    Region: UnicodeString;
    BaseName: UnicodeString;
    Calendar: UnicodeString;
    Collation: UnicodeString;
    NumberingSystem: UnicodeString;
    HourCycle: UnicodeString;
    CaseFirst: UnicodeString;
    Numeric: Boolean;
  end;

  TJSIntlRelativeTimeFormat = class(TJSObject)
  public
    Locale: UnicodeString;
    Numeric: UnicodeString;
    Style: UnicodeString;
    Owner: TJSIntlSupport;
  end;

  TJSIntlListFormat = class(TJSObject)
  public
    Locale: UnicodeString;
    ListType: UnicodeString;
    Style: UnicodeString;
    Owner: TJSIntlSupport;
  end;

  TJSIntlDisplayNames = class(TJSObject)
  public
    Locale: UnicodeString;
    DisplayType: UnicodeString;
    Style: UnicodeString;
    Fallback: UnicodeString;
    LanguageDisplay: UnicodeString;
    Owner: TJSIntlSupport;
  end;

  TJSIntlSegmenter = class(TJSObject)
  public
    Locale: UnicodeString;
    Granularity: UnicodeString;
    Owner: TJSIntlSupport;
  end;

  // Результат Intl.Segmenter.segment: итерируемая коллекция сегментов с
  // containing(index). Items — сегменты в порядке следования в Input.
  // EN: Intl.Segmenter.segment result: iterable segment collection with
  // containing(index). Items holds segments in Input order.
  TJSIntlSegments = class(TJSObject)
  public
    Input: UnicodeString;
    Granularity: UnicodeString;
    Items: TStringList;
    Index: Integer;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    destructor Destroy; override;
  end;

  TJSIntlDurationFormat = class(TJSObject)
  public
    Locale: UnicodeString;
    Style: UnicodeString;
    NumberingSystem: UnicodeString;
    Owner: TJSIntlSupport;
  end;

  // Bound-функция хранит owner как traced TJSValue, поэтому извлечённый
  // format/compare не становится dangling после GC.
  // EN: A bound function traces its owner, so an extracted format/compare never
  // dangles after GC.
  TJSIntlBoundFunction = class(TJSFunction)
  public
    Owner: TJSValue;
    BoundKind: TJSIntlBoundKind;
    constructor Create(AHeap: TJSHeap; const AName: UnicodeString;
      ALength: Integer; const AOwner: TJSValue; AKind: TJSIntlBoundKind);
    function Call(const AThis: TJSValue; AArgs: TJSValueList): TJSValue; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSIntlSupport = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FVM: TJSVM;
    FNumberFormatPrototype: TJSObject;
    FDateTimeFormatPrototype: TJSObject;
    FCollatorPrototype: TJSObject;
    FPluralRulesPrototype: TJSObject;
    FLocalePrototype: TJSObject;
    FRelativeTimeFormatPrototype: TJSObject;
    FListFormatPrototype: TJSObject;
    FDisplayNamesPrototype: TJSObject;
    FSegmenterPrototype: TJSObject;
    FSegmentsPrototype: TJSObject;
    FDurationFormatPrototype: TJSObject;
    FLocales: TList;
    FDefaultLocale: UnicodeString;
    procedure AddBuiltinLocales;
    function FindLocale(const AName: UnicodeString): TIntlLocaleInfo;
    function FindLocaleByLanguage(const AName: UnicodeString): TIntlLocaleInfo;
    property Heap: TJSHeap read FHeap;
    function ConstructorCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function NumberFormatCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DateTimeFormatCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function CollatorCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function PluralRulesCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function LocaleCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RelativeTimeFormatCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ListFormatCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisplayNamesCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SegmenterCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DurationFormatCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function FormatGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CompareGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FormatToParts(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function NumberFormatFormatRange(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function NumberFormatFormatRangeToParts(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DateTimeFormatFormatRange(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DateTimeFormatFormatRangeToParts(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function Select(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SelectRange(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function LocaleGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function LocaleToString(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function LocaleSelfMethod(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RelativeTimeFormatMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function RelativeTimeFormatParts(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ListFormatMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ListFormatParts(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisplayNamesOf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SegmenterGranularityGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SegmenterSegment(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SegmentsNext(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SegmentsIteratorSelf(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SegmentsContaining(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DurationFormatMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DurationFormatParts(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SupportedValuesOf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ResolveOptions(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SupportedLocalesOf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CanonicalLocales(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function LocaleInfo(const AName: UnicodeString): TIntlLocaleInfo;
    function ResolveLocale(const AName: UnicodeString): UnicodeString;
    function LocaleSupported(const AName: UnicodeString): Boolean;
    function NewConstructor(const AName: AnsiString;
      ACallback: TJSFunctionCallback; APrototype: TJSObject;
      ALength: Integer): TJSFunction;
    function NewTargetPrototype(ADefault: TJSObject): TJSObject;
    procedure DefineNative(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
    procedure Setup;
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
    destructor Destroy; override;
    procedure RegisterLocaleJSON(const AJson: UnicodeString);
    procedure RegisterLocale(const ALocale: UnicodeString;
      const AParams: TJSIntlLocaleParams);
    procedure SetDefaultLocale(const AName: UnicodeString);
    function GetDefaultLocale: UnicodeString;
    // Копирует программно/JSON-зарегистрированные локали и default locale
    // из primary realm в новый realm (встроенные локали уже добавлены).
    // EN: Copies programmatic/JSON locales and the default locale from the
    // primary realm into a new realm (built-in locales are already present).
    procedure CopyLocalesFrom(ASource: TJSIntlSupport);
    // GC-корни Intl-прототипов, используемых support-ом при создании
    // NumberFormat/DateTimeFormat/Collator/PluralRules.
    // EN: GC roots for Intl prototypes used by support when creating
    // NumberFormat/DateTimeFormat/Collator/PluralRules instances.
    procedure MarkRoots(AHeap: TJSHeap);
  end;

function DefaultIntlLocaleParams: TJSIntlLocaleParams;
function IntlCanonicalLocale(const S: UnicodeString): UnicodeString;
function IntlNumberFormatValue(const AFormat: TJSIntlNumberFormat;
  const AValue: TJSValue): UnicodeString;
function IntlDateTimeFormatValue(const AFormat: TJSIntlDateTimeFormat;
  const AValue: TJSValue): UnicodeString;

implementation

constructor TIntlLocaleInfo.Create(const AName: UnicodeString;
  const AData: TIntlLocaleData);
var
  I: Integer;
begin
  inherited Create;
  Name := AName;
  Data := AData;
  NumberingSystem := 'latn';
  Calendar := 'gregory';
  if AData.Date.Hour12 then
    HourCycle := 'h12'
  else
    HourCycle := 'h23';
  Currencies := TStringList.Create;
  Currencies.Values['USD'] := IntlCurrencySymbol('USD');
  Currencies.Values['EUR'] := IntlCurrencySymbol('EUR');
  Currencies.Values['RUB'] := IntlCurrencySymbol('RUB');
  Currencies.Values['GBP'] := IntlCurrencySymbol('GBP');
  Currencies.Values['JPY'] := IntlCurrencySymbol('JPY');
  Currencies.Values['TRY'] := IntlCurrencySymbol('TRY');
  Currencies.Values['BYN'] := IntlCurrencySymbol('BYN');
  for I := 0 to High(PluralCardinal) do
  begin
    PluralCardinal[I].Enabled := False;
    PluralCardinal[I].Condition := '';
    PluralOrdinal[I].Enabled := False;
    PluralOrdinal[I].Condition := '';
  end;
  CollationOrder := '';
  CollationCaseFirst := 'false';
  CollationNumeric := False;
end;

function DefaultIntlLocaleParams: TJSIntlLocaleParams;
begin
  Result.DecimalSeparator := '.';
  Result.GroupSeparator := ',';
  Result.PercentSign := '%';
  Result.PercentSpace := False;
  Result.PercentBefore := False;
  Result.CurrencyAfter := False;
  Result.CurrencySpace := False;
  Result.DateOrder := 'MDY';
  Result.DateSeparator := '/';
  Result.DateTimeSeparator := ', ';
  Result.Hour12 := True;
  Result.HourCycle := '';
  Result.AM := 'AM';
  Result.PM := 'PM';
  Result.NumberingSystem := 'latn';
  Result.Calendar := 'gregory';
  Result.CurrencyUSD := IntlCurrencySymbol('USD');
  Result.CurrencyEUR := IntlCurrencySymbol('EUR');
  Result.CurrencyRUB := IntlCurrencySymbol('RUB');
  Result.CurrencyGBP := IntlCurrencySymbol('GBP');
  Result.CurrencyJPY := IntlCurrencySymbol('JPY');
  Result.CurrencyTRY := IntlCurrencySymbol('TRY');
  Result.CurrencyBYN := IntlCurrencySymbol('BYN');
  Result.PluralCardinal.Zero := '';
  Result.PluralCardinal.One := '';
  Result.PluralCardinal.Two := '';
  Result.PluralCardinal.Few := '';
  Result.PluralCardinal.Many := '';
  Result.PluralCardinal.Other := '';
  Result.PluralOrdinal.Zero := '';
  Result.PluralOrdinal.One := '';
  Result.PluralOrdinal.Two := '';
  Result.PluralOrdinal.Few := '';
  Result.PluralOrdinal.Many := '';
  Result.PluralOrdinal.Other := '';
  Result.CollationOrder := '';
  Result.CollationCaseFirst := 'false';
  Result.CollationNumeric := False;
end;

destructor TIntlLocaleInfo.Destroy;
begin
  Currencies.Free;
  inherited Destroy;
end;

function TIntlLocaleInfo.CurrencySymbol(const ACode: UnicodeString): UnicodeString;
begin
  Result := Currencies.Values[UpperCase(ACode)];
  if Result = '' then
    Result := IntlCurrencySymbol(ACode);
end;

function ArgAt(AArgs: TJSValueList; AIndex: Integer;
  const ADefault: TJSValue): TJSValue;
begin
  if (AArgs <> nil) and (AIndex >= 0) and (AIndex < AArgs.Count) then
    Result := AArgs.ValueAt(AIndex)
  else
    Result := ADefault;
end;

function IntlIsAsciiAlpha(C: WideChar): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z'));
end;

function IntlIsAsciiDigit(C: WideChar): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IntlIsAsciiAlnum(C: WideChar): Boolean;
begin
  Result := IntlIsAsciiAlpha(C) or IntlIsAsciiDigit(C);
end;

// Canonical case для script-подтега BCP47: первая буква заглавная.
// EN: Canonical case for a BCP47 script subtag (TitleCase).
function IntlTitleCaseAscii(const S: UnicodeString): UnicodeString;
begin
  Result := LowerCase(S);
  if (Length(Result) > 0) and (Result[1] >= 'a') and (Result[1] <= 'z') then
    Result[1] := WideChar(Ord(Result[1]) - 32);
end;

// Проверка синтаксиса Unicode extension type: сегменты 3..8 alnum через '-'.
// Используется для calendar/numberingSystem/collation, чтобы NUL и мусор
// давали RangeError, а не молчаливый fallback.
// EN: Validates a Unicode extension type (3..8 alnum segments separated by
// '-') used by calendar/numberingSystem/collation.
function IntlIsUnicodeType(const S: UnicodeString): Boolean;
var
  I, SegLen: Integer;
begin
  Result := False;
  if S = '' then
    Exit;
  SegLen := 0;
  for I := 1 to Length(S) do
  begin
    if S[I] = '-' then
    begin
      if (SegLen < 3) or (SegLen > 8) then
        Exit;
      SegLen := 0;
    end
    else if IntlIsAsciiAlnum(S[I]) then
      Inc(SegLen)
    else
      Exit;
  end;
  if (SegLen < 3) or (SegLen > 8) then
    Exit;
  Result := True;
end;

// Строгий BCP47-подобный разбор/канонизация: допустимы только ASCII
// alnum/'-' (NUL, пробелы, не-ASCII и пустые подтеги → RangeError),
// '_' сохранён как исторический разделитель проекта (en_US → en-US).
// EN: Strict BCP47-like parse/canonicalization; only ASCII alnum/'-' are
// allowed (NUL, spaces, non-ASCII and empty subtags raise RangeError), while
// '_' remains accepted as the project's historical separator.
function IntlCanonicalLocale(const S: UnicodeString): UnicodeString;
var
  T, Lower, Sub, Canon: UnicodeString;
  I, SegStart, SegLen, SegIndex, ExtState: Integer;
  HaveScript, HaveRegion: Boolean;

  procedure Fail;
  begin
    raise EJSThrow.Create('RangeError: invalid language tag', nil, 0, 0);
  end;

  procedure AppendSub(const ASub: UnicodeString);
  begin
    if Canon <> '' then
      Canon := Canon + '-';
    Canon := Canon + ASub;
  end;

  function AllAlpha(const X: UnicodeString): Boolean;
  var
    K: Integer;
  begin
    Result := X <> '';
    for K := 1 to Length(X) do
      if not IntlIsAsciiAlpha(X[K]) then
        Exit(False);
  end;

  function AllDigit(const X: UnicodeString): Boolean;
  var
    K: Integer;
  begin
    Result := X <> '';
    for K := 1 to Length(X) do
      if not IntlIsAsciiDigit(X[K]) then
        Exit(False);
  end;

  function AllAlnum(const X: UnicodeString): Boolean;
  var
    K: Integer;
  begin
    Result := X <> '';
    for K := 1 to Length(X) do
      if not IntlIsAsciiAlnum(X[K]) then
        Exit(False);
  end;

begin
  T := StringReplace(S, '_', '-', [rfReplaceAll]);
  if T = '' then
    T := 'en-US';
  for I := 1 to Length(T) do
    if not (IntlIsAsciiAlnum(T[I]) or (T[I] = '-')) then
      Fail;
  Canon := '';
  // ExtState: 0 — обычные подтеги, 1 — после singleton нужен первый
  // подтег расширения, 2 — внутри расширения, 3 — внутри private use,
  // 4 — после 'x' нужен хотя бы один private-подтег.
  ExtState := 0;
  HaveScript := False;
  HaveRegion := False;
  SegIndex := 0;
  SegStart := 1;
  for I := 1 to Length(T) + 1 do
  begin
    if (I > Length(T)) or (T[I] = '-') then
    begin
      SegLen := I - SegStart;
      if SegLen <= 0 then
        Fail;
      Sub := Copy(T, SegStart, SegLen);
      Lower := LowerCase(Sub);
      if SegIndex = 0 then
      begin
        if Lower = 'root' then
        begin
          if I <= Length(T) then
            Fail;
          Canon := 'root';
        end
        else
        begin
          if (SegLen < 2) or (SegLen > 8) or not AllAlpha(Sub) then
            Fail;
          Canon := Lower;
        end;
      end
      else if Lower = 'root' then
        Fail
      else if ExtState = 4 then
      begin
        if (SegLen < 1) or (SegLen > 8) or not AllAlnum(Sub) then
          Fail;
        AppendSub(Lower);
        ExtState := 3;
      end
      else if ExtState = 3 then
      begin
        if (SegLen < 1) or (SegLen > 8) or not AllAlnum(Sub) then
          Fail;
        AppendSub(Lower);
      end
      else if SegLen = 1 then
      begin
        if not IntlIsAsciiAlnum(Sub[1]) then
          Fail;
        if ExtState = 1 then
          Fail;
        if Lower = 'x' then
          ExtState := 4
        else
          ExtState := 1;
        AppendSub(Lower);
      end
      else if ExtState = 1 then
      begin
        if (SegLen < 2) or (SegLen > 8) or not AllAlnum(Sub) then
          Fail;
        AppendSub(Lower);
        ExtState := 2;
      end
      else if ExtState = 2 then
      begin
        if (SegLen < 2) or (SegLen > 8) or not AllAlnum(Sub) then
          Fail;
        AppendSub(Lower);
      end
      else
      begin
        if (not HaveScript) and (SegLen = 4) and AllAlpha(Sub) then
        begin
          AppendSub(IntlTitleCaseAscii(Sub));
          HaveScript := True;
        end
        else if (not HaveRegion) and
          (((SegLen = 2) and AllAlpha(Sub)) or
           ((SegLen = 3) and AllDigit(Sub))) then
        begin
          if AllAlpha(Sub) then
            AppendSub(UpperCase(Sub))
          else
            AppendSub(Sub);
          HaveRegion := True;
        end
        else if (((SegLen >= 5) and (SegLen <= 8)) and AllAlnum(Sub)) or
          ((SegLen = 4) and IntlIsAsciiDigit(Sub[1]) and AllAlnum(Sub)) then
          AppendSub(Lower)
        else
          Fail;
      end;
      Inc(SegIndex);
      SegStart := I + 1;
    end;
  end;
  if (ExtState = 1) or (ExtState = 4) then
    Fail;
  if LowerCase(Canon) = 'root' then
    Exit('en-US');
  if (LowerCase(Canon) = 'en') or (LowerCase(Canon) = 'en-us') then
    Result := 'en-US'
  else if (LowerCase(Canon) = 'ru') or (LowerCase(Canon) = 'ru-ru') then
    Result := 'ru-RU'
  else if (LowerCase(Canon) = 'de') or (LowerCase(Canon) = 'de-de') then
    Result := 'de-DE'
  else if (LowerCase(Canon) = 'fr') or (LowerCase(Canon) = 'fr-fr') then
    Result := 'fr-FR'
  else if (LowerCase(Canon) = 'tr') or (LowerCase(Canon) = 'tr-tr') then
    Result := 'tr-TR'
  else if (LowerCase(Canon) = 'be') or (LowerCase(Canon) = 'be-by') then
    Result := 'be-BY'
  else
    Result := Canon;
end;

function LocaleFromArg(const AValue: TJSValue;
  const ADefault: UnicodeString): UnicodeString;
var
  V: TJSValue;
  S: UnicodeString;
begin
  if (AValue = nil) or AValue.IsUndefined or AValue.IsNull then
    Exit(ADefault);
  if AValue.IsObject then
  begin
    V := TJSObject(AValue).Get('0');
    if V.IsUndefined then
      Exit(ADefault);
    S := V.ToString;
  end
  else
    S := AValue.ToString;
  if S = '' then
    Exit(ADefault);
  Result := IntlCanonicalLocale(S);
end;

// Возвращает подстановочную строку цифр для поддерживаемой системы
// нумерации; неизвестная система даёт latn.
// EN: Returns the ten-character digit map for a supported numbering system;
// EN: unknown systems fall back to latn.
function IntlDigitsForSystem(const ASystem: UnicodeString): UnicodeString;
var
  Base, I: Integer;
  Name: UnicodeString;
begin
  Name := LowerCase(ASystem);
  if (Name = 'arab') or (Name = 'arabic') then
    Base := $0660
  else if (Name = 'arabext') or (Name = 'extendedarabic') then
    Base := $06F0
  else if (Name = 'deva') or (Name = 'devanagari') then
    Base := $0966
  else if (Name = 'beng') or (Name = 'bengali') then
    Base := $09E6
  else if (Name = 'thai') then
    Base := $0E50
  else if (Name = 'fullwide') then
    Base := $FF10
  else
    Base := $0030;
  SetLength(Result, 10);
  for I := 0 to 9 do
    Result[I + 1] := WideChar(Base + I);
end;

function IntlNormalizeNumberingSystem(const ASystem: UnicodeString): UnicodeString;
var
  S: UnicodeString;
begin
  S := LowerCase(ASystem);
  if (S = 'arab') or (S = 'arabic') then Result := 'arab'
  else if (S = 'arabext') or (S = 'extendedarabic') then Result := 'arabext'
  else if (S = 'deva') or (S = 'devanagari') then Result := 'deva'
  else if (S = 'beng') or (S = 'bengali') then Result := 'beng'
  else if S = 'thai' then Result := 'thai'
  else if S = 'fullwide' then Result := 'fullwide'
  else Result := 'latn';
end;

function IntlIsNumberingDigit(AChar: WideChar; const ASystem: UnicodeString): Boolean;
var
  Digits: UnicodeString;
begin
  Digits := IntlDigitsForSystem(ASystem);
  Result := (AChar <> #0) and (Pos(AChar, Digits) > 0);
end;

function IntlNormalizeCalendar(const AName: UnicodeString): UnicodeString;
begin
  if SameText(AName, 'iso8601') then
    Result := 'iso8601'
  else
    Result := 'gregory';
end;

function IntlNormalizeHourCycle(const AName: UnicodeString;
  AHour12Default: Boolean): UnicodeString;
var
  S: UnicodeString;
begin
  S := LowerCase(AName);
  if (S = 'h11') or (S = 'h12') or (S = 'h23') or (S = 'h24') then
    Exit(S);
  if AHour12Default then
    Result := 'h12'
  else
    Result := 'h23';
end;

function OptionsObject(const AValue: TJSValue): TJSObject;
begin
  if (AValue <> nil) and AValue.IsObject then
    Result := TJSObject(AValue)
  else
    Result := nil;
end;

function OptionBool(AOptions: TJSObject; const AName: UnicodeString;
  ADefault: Boolean): Boolean;
var
  V: TJSValue;
begin
  Result := ADefault;
  if AOptions = nil then
    Exit;
  V := AOptions.Get(AName);
  if not V.IsUndefined then
    Result := V.ToBoolean;
end;

function OptionString(AOptions: TJSObject; const AName: UnicodeString;
  const ADefault: UnicodeString): UnicodeString;
var
  V: TJSValue;
begin
  Result := ADefault;
  if AOptions = nil then
    Exit;
  V := AOptions.Get(AName);
  if not V.IsUndefined then
    Result := V.ToString;
end;

// Проверяет, входит ли значение в список допустимых через '|'.
// EN: Checks whether AValue is one of the '|'-separated allowed values.
function IntlAllowedValue(const AAllowed, AValue: UnicodeString): Boolean;
var
  I, Start: Integer;
  Part: UnicodeString;
begin
  Result := False;
  Start := 1;
  for I := 1 to Length(AAllowed) + 1 do
  begin
    if (I > Length(AAllowed)) or (AAllowed[I] = '|') then
    begin
      Part := Copy(AAllowed, Start, I - Start);
      if Part = AValue then
        Exit(True);
      Start := I + 1;
    end;
  end;
end;

// GetOption для enum-опций Intl: отсутствующее значение даёт default,
// недопустимое (включая NUL-хвосты) — RangeError.
// EN: Intl GetOption for enum options: missing yields default, an invalid
// value (including NUL suffixes) raises RangeError.
function OptionEnum(AOptions: TJSObject; const AName: UnicodeString;
  const ADefault, AAllowed: UnicodeString; ALower: Boolean): UnicodeString;
var
  V: TJSValue;
  S: UnicodeString;
begin
  Result := ADefault;
  if AOptions = nil then
    Exit;
  V := AOptions.Get(AName);
  if V.IsUndefined then
    Exit;
  S := V.ToString;
  if ALower then
    S := LowerCase(S);
  if not IntlAllowedValue(AAllowed, S) then
    raise EJSThrow.Create('RangeError: invalid value for Intl option ' +
      AnsiString(AName), nil, 0, 0);
  Result := S;
end;

// GetOption для Unicode type (calendar/numberingSystem/collation):
// недопустимый синтаксис даёт RangeError.
// EN: Intl GetOption for a Unicode type option; malformed syntax raises
// RangeError.
function OptionUnicodeType(AOptions: TJSObject; const AName: UnicodeString;
  const ADefault: UnicodeString): UnicodeString;
var
  V: TJSValue;
  S: UnicodeString;
begin
  Result := ADefault;
  if AOptions = nil then
    Exit;
  V := AOptions.Get(AName);
  if V.IsUndefined then
    Exit;
  S := V.ToString;
  if not IntlIsUnicodeType(S) then
    raise EJSThrow.Create('RangeError: invalid value for Intl option ' +
      AnsiString(AName), nil, 0, 0);
  Result := S;
end;

// Currency code: ровно три ASCII-буквы, результат в верхнем регистре.
// EN: Currency code option: exactly three ASCII letters, uppercased.
function OptionCurrencyCode(AOptions: TJSObject;
  const ADefault: UnicodeString): UnicodeString;
var
  V: TJSValue;
  S: UnicodeString;
begin
  Result := ADefault;
  if AOptions = nil then
    Exit;
  V := AOptions.Get('currency');
  if V.IsUndefined then
    Exit;
  S := V.ToString;
  if (Length(S) <> 3) or not IntlIsAsciiAlpha(S[1]) or
    not IntlIsAsciiAlpha(S[2]) or not IntlIsAsciiAlpha(S[3]) then
    raise EJSThrow.Create('RangeError: invalid currency code', nil, 0, 0);
  Result := UpperCase(S);
end;

// TimeZone: непустая строка из ASCII alnum и '_+-/' (NUL и управляющие
// символы отвергаются RangeError); 'utc' нормализуется в 'UTC'.
// EN: TimeZone option: non-empty ASCII alnum/'_+-/' string (NUL/control
// rejected with RangeError); 'utc' normalizes to 'UTC'.
function OptionTimeZone(AOptions: TJSObject;
  const ADefault: UnicodeString): UnicodeString;
var
  V: TJSValue;
  S: UnicodeString;
  I: Integer;
begin
  Result := ADefault;
  if AOptions = nil then
    Exit;
  V := AOptions.Get('timeZone');
  if V.IsUndefined then
    Exit;
  S := V.ToString;
  if S = '' then
    raise EJSThrow.Create('RangeError: invalid timeZone option', nil, 0, 0);
  for I := 1 to Length(S) do
    if not (IntlIsAsciiAlnum(S[I]) or (S[I] = '_') or (S[I] = '+') or
      (S[I] = '-') or (S[I] = '/')) then
      raise EJSThrow.Create('RangeError: invalid timeZone option', nil, 0, 0);
  if SameText(S, 'utc') then
    Result := 'UTC'
  else
    Result := S;
end;

function OptionInt(AOptions: TJSObject; const AName: UnicodeString;
  ADefault, AMin, AMax: Integer): Integer;
var
  V: TJSValue;
  N: Double;
begin
  Result := ADefault;
  if AOptions = nil then
    Exit;
  V := AOptions.Get(AName);
  if V.IsUndefined then
    Exit;
  N := V.ToNumber;
  if IsNaN(N) then
    Exit;
  if N < AMin then N := AMin;
  if N > AMax then N := AMax;
  Result := Trunc(N);
end;

procedure AppendArrayValue(AHeap: TJSHeap; AArr: TJSArray;
  const AValue: TJSValue);
var
  N: Int64;
begin
  N := AArr.LengthValue;
  AArr.DefineDataProperty(IntToStr(N), AValue, True, True, True);
  if N >= AArr.LengthValue then
    AArr.SetLengthValue(AHeap.NewNumber(N + 1), False);
end;

// --- INT-CORE helpers: validation, Locale tag parsing, units, significant
// digits, parts and English date-name tables. ---

function IntlIsAllAsciiAlpha(const S: UnicodeString): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not IntlIsAsciiAlpha(S[I]) then
      Exit(False);
end;

function IntlIsAllAsciiDigit(const S: UnicodeString): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not IntlIsAsciiDigit(S[I]) then
      Exit(False);
end;

function OptionRawValue(AOptions: TJSObject;
  const AName: UnicodeString): TJSValue;
begin
  Result := nil;
  if AOptions = nil then
    Exit;
  Result := AOptions.Get(AName);
  if Result.IsUndefined then
    Result := nil;
end;

// Строковый enum-аргумент (например unit у RelativeTimeFormat.format):
// значение приводится ToString и проверяется по списку; NUL/мусор → RangeError.
// EN: String enum argument validated by exact allowed-value list; invalid/NUL
// raises RangeError.
function IntlEnumStringValue(const AValue, AName,
  AAllowed: UnicodeString; ALower: Boolean): UnicodeString;
var
  S: UnicodeString;
begin
  S := AValue;
  if ALower then
    S := LowerCase(S);
  if not IntlAllowedValue(AAllowed, S) then
    raise EJSThrow.Create('RangeError: invalid value for Intl option ' +
      AnsiString(AName), nil, 0, 0);
  Result := S;
end;

// Unit identifier для NumberFormat: непустая строка из ASCII alnum/-/_.
// EN: NumberFormat unit identifier: non-empty ASCII alnum/-/_ string.
function OptionUnitIdentifier(AOptions: TJSObject): UnicodeString;
var
  V: TJSValue;
  S: UnicodeString;
  I: Integer;
begin
  Result := '';
  if AOptions = nil then
    Exit;
  V := AOptions.Get('unit');
  if V.IsUndefined then
    Exit;
  S := V.ToString;
  if S = '' then
    raise EJSThrow.Create('RangeError: invalid value for Intl option unit',
      nil, 0, 0);
  for I := 1 to Length(S) do
    if not (IntlIsAsciiAlnum(S[I]) or (S[I] = '-') or (S[I] = '_')) then
      raise EJSThrow.Create('RangeError: invalid value for Intl option unit',
        nil, 0, 0);
  Result := S;
end;

// Значимые разряды: строго 1..21, NaN/выход за диапазон → RangeError.
// EN: Significant digits option: strictly 1..21; NaN/out-of-range raises
// RangeError.
function OptionSignificantDigits(AOptions: TJSObject;
  const AName: UnicodeString; out APresent: Boolean): Integer;
var
  V: TJSValue;
  N: Double;
begin
  Result := 0;
  APresent := False;
  if AOptions = nil then
    Exit;
  V := AOptions.Get(AName);
  if V.IsUndefined then
    Exit;
  N := V.ToNumber;
  if IsNaN(N) or (N < 1) or (N > 21) then
    raise EJSThrow.Create('RangeError: invalid value for Intl option ' +
      AnsiString(AName), nil, 0, 0);
  Result := Trunc(N);
  APresent := True;
end;

// fractionalSecondDigits: число 0..3; иначе RangeError.
// EN: fractionalSecondDigits option: number 0..3; otherwise RangeError.
function OptionFractionalSecondDigits(AOptions: TJSObject;
  out APresent: Boolean): Integer;
var
  V: TJSValue;
  N: Double;
begin
  Result := -1;
  APresent := False;
  if AOptions = nil then
    Exit;
  V := AOptions.Get('fractionalSecondDigits');
  if V.IsUndefined then
    Exit;
  N := V.ToNumber;
  if IsNaN(N) or (N < 0) or (N > 3) then
    raise EJSThrow.Create(
      'RangeError: invalid value for Intl option fractionalSecondDigits',
      nil, 0, 0);
  Result := Trunc(N);
  APresent := True;
end;

// Разбор/валидация BCP47-тега для Intl.Locale: база language/script/region и
// простой Unicode-extension -u- (ca/co/hc/kf/nu/kn). Валидация NUL/не-ASCII
// идёт через IntlCanonicalLocale.
// EN: Parses/validates a BCP47 tag for Intl.Locale (base subtags and a simple
// -u- extension for ca/co/hc/kf/nu/kn); validation uses IntlCanonicalLocale.
procedure IntlSplitLocaleTag(const ATag: UnicodeString;
  out ALang, AScript, ARegion, ACalendar, ACollation, AHourCycle, ACaseFirst,
  ANumberingSystem: UnicodeString; out ANumeric: Boolean);
var
  T, Sub, CurKey: UnicodeString;
  I, Start, Len, SegIndex, ExtMode: Integer;
  HaveScript, HaveRegion: Boolean;

  procedure Fail;
  begin
    raise EJSThrow.Create('RangeError: invalid language tag', nil, 0, 0);
  end;

begin
  if ATag = '' then
    Fail;
  IntlCanonicalLocale(ATag);
  T := StringReplace(ATag, '_', '-', [rfReplaceAll]);
  ALang := '';
  AScript := '';
  ARegion := '';
  ACalendar := '';
  ACollation := '';
  AHourCycle := '';
  ACaseFirst := '';
  ANumberingSystem := '';
  ANumeric := False;
  HaveScript := False;
  HaveRegion := False;
  CurKey := '';
  ExtMode := 0;
  SegIndex := 0;
  Start := 1;
  I := 1;
  while I <= Length(T) + 1 do
  begin
    if (I > Length(T)) or (T[I] = '-') then
    begin
      Len := I - Start;
      if Len <= 0 then
        Fail;
      Sub := Copy(T, Start, Len);
      if SegIndex = 0 then
      begin
        if (Len < 2) or (Len > 8) or not IntlIsAllAsciiAlpha(Sub) then
          Fail;
        ALang := LowerCase(Sub);
      end
      else if ExtMode = 2 then
      begin
        // Другие расширения и private-use не сохраняются.
      end
      else if ExtMode = 1 then
      begin
        if Len = 1 then
          ExtMode := 2
        else if Len = 2 then
        begin
          CurKey := LowerCase(Sub);
          if CurKey = 'kn' then
            ANumeric := True;
        end
        else
        begin
          if CurKey = 'ca' then
            ACalendar := LowerCase(Sub)
          else if CurKey = 'co' then
            ACollation := LowerCase(Sub)
          else if CurKey = 'hc' then
            AHourCycle := LowerCase(Sub)
          else if CurKey = 'kf' then
            ACaseFirst := LowerCase(Sub)
          else if CurKey = 'nu' then
            ANumberingSystem := LowerCase(Sub)
          else if CurKey = 'kn' then
          begin
            if LowerCase(Sub) = 'false' then
              ANumeric := False
            else if LowerCase(Sub) = 'true' then
              ANumeric := True;
          end;
        end;
      end
      else
      begin
        if Len = 1 then
        begin
          if LowerCase(Sub) = 'u' then
            ExtMode := 1
          else
            ExtMode := 2;
        end
        else if (not HaveScript) and (Len = 4) and
          IntlIsAllAsciiAlpha(Sub) then
        begin
          AScript := IntlTitleCaseAscii(Sub);
          HaveScript := True;
        end
        else if (not HaveRegion) and
          (((Len = 2) and IntlIsAllAsciiAlpha(Sub)) or
           ((Len = 3) and IntlIsAllAsciiDigit(Sub))) then
        begin
          if IntlIsAllAsciiAlpha(Sub) then
            ARegion := UpperCase(Sub)
          else
            ARegion := Sub;
          HaveRegion := True;
        end;
      end;
      Inc(SegIndex);
      Start := I + 1;
    end;
    Inc(I);
  end;
  if ALang = '' then
    Fail;
end;

// Собирает BaseName и канонический Tag объекта Locale с -u- расширением.
// EN: Rebuilds Locale BaseName and canonical Tag with -u- extension.
procedure IntlBuildLocaleTag(AObj: TJSIntlLocale);
var
  Ext: UnicodeString;
begin
  AObj.BaseName := AObj.Language;
  if AObj.Script <> '' then
    AObj.BaseName := AObj.BaseName + '-' + AObj.Script;
  if AObj.Region <> '' then
    AObj.BaseName := AObj.BaseName + '-' + AObj.Region;
  Ext := '';
  if AObj.Calendar <> '' then
    Ext := Ext + '-ca-' + AObj.Calendar;
  if AObj.Collation <> '' then
    Ext := Ext + '-co-' + AObj.Collation;
  if AObj.HourCycle <> '' then
    Ext := Ext + '-hc-' + AObj.HourCycle;
  if AObj.CaseFirst <> '' then
    Ext := Ext + '-kf-' + AObj.CaseFirst;
  if AObj.Numeric then
    Ext := Ext + '-kn';
  if AObj.NumberingSystem <> '' then
    Ext := Ext + '-nu-' + AObj.NumberingSystem;
  if Ext <> '' then
    AObj.Tag := AObj.BaseName + '-u' + Ext
  else
    AObj.Tag := AObj.BaseName;
end;

// Английские display-имена единиц измерения для NumberFormat.unit.
// EN: English unit display names for NumberFormat.unit.
function IntlUnitDisplayName(const AUnit, ADisplay: UnicodeString;
  AIsOne: Boolean): UnicodeString;
var
  U, D: UnicodeString;

  function Pick(const ALongS, ALongP, AShort, ANarrow: UnicodeString): UnicodeString;
  begin
    if D = 'long' then
    begin
      if AIsOne then
        Result := ALongS
      else
        Result := ALongP;
    end
    else if D = 'narrow' then
      Result := ANarrow
    else
      Result := AShort;
  end;

begin
  U := LowerCase(AUnit);
  D := LowerCase(ADisplay);
  if U = 'meter' then Result := Pick('meter', 'meters', 'm', 'm')
  else if U = 'kilometer' then Result := Pick('kilometer', 'kilometers', 'km', 'km')
  else if U = 'centimeter' then Result := Pick('centimeter', 'centimeters', 'cm', 'cm')
  else if U = 'millimeter' then Result := Pick('millimeter', 'millimeters', 'mm', 'mm')
  else if U = 'second' then Result := Pick('second', 'seconds', 'sec', 's')
  else if U = 'minute' then Result := Pick('minute', 'minutes', 'min', 'm')
  else if U = 'hour' then Result := Pick('hour', 'hours', 'hr', 'h')
  else if U = 'day' then Result := Pick('day', 'days', 'd', 'd')
  else if U = 'week' then Result := Pick('week', 'weeks', 'wk', 'w')
  else if U = 'month' then Result := Pick('month', 'months', 'mo', 'mo')
  else if U = 'year' then Result := Pick('year', 'years', 'yr', 'y')
  else if U = 'percent' then Result := Pick('percent', 'percent', '%', '%')
  else if U = 'celsius' then Result := Pick('celsius', 'celsius', #$00B0'C', #$00B0'C')
  else if U = 'fahrenheit' then Result := Pick('fahrenheit', 'fahrenheit', #$00B0'F', #$00B0'F')
  else if U = 'kilogram' then Result := Pick('kilogram', 'kilograms', 'kg', 'kg')
  else if U = 'gram' then Result := Pick('gram', 'grams', 'g', 'g')
  else if U = 'byte' then Result := Pick('byte', 'bytes', 'B', 'B')
  else if U = 'bit' then Result := Pick('bit', 'bits', 'bit', 'bit')
  else if U = 'liter' then Result := Pick('liter', 'liters', 'L', 'L')
  else if U = 'milliliter' then Result := Pick('milliliter', 'milliliters', 'mL', 'mL')
  else if U = 'mile' then Result := Pick('mile', 'miles', 'mi', 'mi')
  else if U = 'foot' then Result := Pick('foot', 'feet', 'ft', 'ft')
  else if U = 'inch' then Result := Pick('inch', 'inches', 'in', 'in')
  else if U = 'yard' then Result := Pick('yard', 'yards', 'yd', 'yd')
  else if U = 'acre' then Result := Pick('acre', 'acres', 'ac', 'ac')
  else if U = 'hectare' then Result := Pick('hectare', 'hectares', 'ha', 'ha')
  else if U = 'degree' then Result := Pick('degree', 'degrees', #$00B0, #$00B0)
  else if U = 'pound' then Result := Pick('pound', 'pounds', 'lb', 'lb')
  else if U = 'ounce' then Result := Pick('ounce', 'ounces', 'oz', 'oz')
  else if U = 'stone' then Result := Pick('stone', 'stone', 'st', 'st')
  else
    Result := AUnit;
end;

// Вставляет запятые-разделители групп в целую ASCII-часть числа.
// EN: Inserts ASCII grouping commas into an integer ASCII digit string.
function IntlGroupAscii(const AIntPart: string): string;
var
  I, First: Integer;
begin
  Result := '';
  if Length(AIntPart) <= 3 then
    Exit(AIntPart);
  First := Length(AIntPart) mod 3;
  if First = 0 then
    First := 3;
  Result := Copy(AIntPart, 1, First);
  I := First + 1;
  while I <= Length(AIntPart) do
  begin
    Result := Result + ',' + Copy(AIntPart, I, 3);
    Inc(I, 3);
  end;
end;

// Форматирует неотрицательное конечное число с min/max significant digits,
// возвращая ASCII-строку с '.' и опциональными групповыми ','.
// EN: Formats a non-negative finite number with min/max significant digits,
// returning an ASCII string using '.' and optional grouping commas.
function IntlFormatSignificantDigits(AValue: Double; AMin, AMax: Integer;
  AUseGrouping: Boolean): string;
var
  FS: TFormatSettings;
  E, Scale, First, LastNonZero, IntLen, SigBefore, Available, Need, PadCount,
    I: Integer;
  S, IntPart, FracPart, Digits: string;
  R, Pow10: Double;
begin
  if AValue = 0 then
  begin
    S := '0';
    if AMin > 1 then
      S := S + '.' + StringOfChar('0', AMin - 1);
    Exit(S);
  end;
  E := Floor(Log10(AValue));
  Pow10 := Power(10, E);
  while (Pow10 > 0) and (AValue / Pow10 >= 10) do
  begin
    Inc(E);
    Pow10 := Pow10 * 10;
  end;
  while (Pow10 > 0) and (AValue / Pow10 < 1) do
  begin
    Dec(E);
    Pow10 := Pow10 / 10;
  end;
  Scale := AMax - 1 - E;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  if Scale >= 0 then
  begin
    if Scale > 0 then
      S := FormatFloat('0.' + StringOfChar('0', Scale), AValue, FS)
    else
      S := FormatFloat('0', AValue, FS);
  end
  else
  begin
    Pow10 := Power(10, -Scale);
    R := Round(AValue / Pow10) * Pow10;
    S := FormatFloat('0', R, FS);
  end;
  I := Pos('.', S);
  if I = 0 then
  begin
    IntPart := S;
    FracPart := '';
  end
  else
  begin
    IntPart := Copy(S, 1, I - 1);
    FracPart := Copy(S, I + 1, MaxInt);
  end;
  while (Length(FracPart) > 0) and (FracPart[Length(FracPart)] = '0') do
    SetLength(FracPart, Length(FracPart) - 1);
  Digits := IntPart + FracPart;
  First := 1;
  while (First <= Length(Digits)) and (Digits[First] = '0') do
    Inc(First);
  LastNonZero := Length(Digits);
  while (LastNonZero >= First) and (Digits[LastNonZero] = '0') do
    Dec(LastNonZero);
  if LastNonZero < First then
    SigBefore := 0
  else
    SigBefore := LastNonZero - First + 1;
  IntLen := Length(IntPart);
  if LastNonZero <= IntLen then
    Available := IntLen - LastNonZero
  else
    Available := 0;
  Need := AMin - SigBefore;
  if (Need > Available) then
    PadCount := Need - Available
  else
    PadCount := 0;
  if PadCount > 0 then
  begin
    if FracPart = '' then
      S := IntPart + '.' + StringOfChar('0', PadCount)
    else
      S := IntPart + '.' + FracPart + StringOfChar('0', PadCount);
  end
  else
  begin
    if FracPart = '' then
      S := IntPart
    else
      S := IntPart + '.' + FracPart;
  end;
  if AUseGrouping then
  begin
    I := Pos('.', S);
    if I = 0 then
      Result := IntlGroupAscii(S)
    else
      Result := IntlGroupAscii(Copy(S, 1, I - 1)) + Copy(S, I, MaxInt);
  end
  else
    Result := S;
end;

// Возвращает floor(log10(AValue)) для положительного конечного числа.
// EN: Returns floor(log10(AValue)) for a positive finite value.
function IntlDecimalExponent(AValue: Double): Integer;
var
  P: Double;
begin
  Result := Floor(Log10(AValue));
  P := Power(10, Result);
  while (P > 0) and (AValue / P >= 10) do
  begin
    Inc(Result);
    P := P * 10;
  end;
  while (P > 0) and (AValue / P < 1) do
  begin
    Dec(Result);
    P := P / 10;
  end;
end;

function IntlNewPartObject(AHeap: TJSHeap; const AType,
  AValue: UnicodeString): TJSObject;
begin
  Result := AHeap.NewObject(AHeap.ObjectPrototype);
  Result.DefineDataProperty('type', AHeap.NewString(AType), True, True, True);
  Result.DefineDataProperty('value', AHeap.NewString(AValue), True, True, True);
end;

function IntlNewPartObjectSource(AHeap: TJSHeap; const AType, AValue,
  ASource: UnicodeString): TJSObject;
begin
  Result := IntlNewPartObject(AHeap, AType, AValue);
  Result.DefineDataProperty('source', AHeap.NewString(ASource), True, True, True);
end;

// Английские названия месяцев (long/short) для DateStyle/weekday.
// EN: English month names (long/short) for DateStyle/weekday.
function IntlMonthName(AMonth: Integer; ALong: Boolean): UnicodeString;
begin
  if ALong then
  begin
    case AMonth of
      1: Result := 'January';
      2: Result := 'February';
      3: Result := 'March';
      4: Result := 'April';
      5: Result := 'May';
      6: Result := 'June';
      7: Result := 'July';
      8: Result := 'August';
      9: Result := 'September';
      10: Result := 'October';
      11: Result := 'November';
      12: Result := 'December';
    else
      Result := '';
    end;
  end
  else
  begin
    case AMonth of
      1: Result := 'Jan';
      2: Result := 'Feb';
      3: Result := 'Mar';
      4: Result := 'Apr';
      5: Result := 'May';
      6: Result := 'Jun';
      7: Result := 'Jul';
      8: Result := 'Aug';
      9: Result := 'Sep';
      10: Result := 'Oct';
      11: Result := 'Nov';
      12: Result := 'Dec';
    else
      Result := '';
    end;
  end;
end;

// Английское имя дня недели (narrow/short/long) для заданной даты.
// EN: English weekday name (narrow/short/long) for a date.
function IntlWeekdayName(AYear: Word; AMonth, ADay: Word;
  const AStyle: UnicodeString): UnicodeString;
var
  W: Integer;
  L, S: UnicodeString;
begin
  W := DayOfWeek(EncodeDate(AYear, AMonth, ADay));
  case W of
    1: begin L := 'Sunday'; S := 'Sun'; end;
    2: begin L := 'Monday'; S := 'Mon'; end;
    3: begin L := 'Tuesday'; S := 'Tue'; end;
    4: begin L := 'Wednesday'; S := 'Wed'; end;
    5: begin L := 'Thursday'; S := 'Thu'; end;
    6: begin L := 'Friday'; S := 'Fri'; end;
    else begin L := 'Saturday'; S := 'Sat'; end;
  end;
  if LowerCase(AStyle) = 'narrow' then
    Result := Copy(L, 1, 1)
  else if LowerCase(AStyle) = 'short' then
    Result := S
  else
    Result := L;
end;

// Английские метки эры (narrow/short/long) для DateFormat.era.
// EN: English era labels (narrow/short/long) for DateFormat.era.
function IntlEraName(ABC: Boolean; const AStyle: UnicodeString): UnicodeString;
var
  S: UnicodeString;
begin
  S := LowerCase(AStyle);
  if S = 'narrow' then
  begin
    if ABC then
      Result := 'B'
    else
      Result := 'A';
  end
  else if S = 'short' then
  begin
    if ABC then
      Result := 'BC'
    else
      Result := 'AD';
  end
  else
  begin
    if ABC then
      Result := 'Before Christ'
    else
      Result := 'Anno Domini';
  end;
end;

constructor TJSIntlBoundFunction.Create(AHeap: TJSHeap;
  const AName: UnicodeString; ALength: Integer; const AOwner: TJSValue;
  AKind: TJSIntlBoundKind);
begin
  inherited CreateNative(AHeap, AName, ALength, nil, nil);
  AHeap.Register(Self);
  Owner := AOwner;
  BoundKind := AKind;
end;

function TJSIntlBoundFunction.Call(const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  V: TJSValue;
  N: Double;
begin
  case BoundKind of
    ibkNumberFormat:
      begin
        V := ArgAt(AArgs, 0, Heap.Undefined);
        Result := Heap.NewString(TJSIntlNumberFormat(Owner).FormatValue(V));
      end;
    ibkDateFormat:
      begin
        V := ArgAt(AArgs, 0, Heap.Undefined);
        Result := Heap.NewString(TJSIntlDateTimeFormat(Owner).FormatValue(V));
      end;
    ibkCollatorCompare:
      begin
        V := ArgAt(AArgs, 0, Heap.Undefined);
        N := TJSIntlCollator(Owner).CompareValues(V,
          ArgAt(AArgs, 1, Heap.Undefined));
        Result := Heap.NewNumber(N);
      end;
  else
    Result := Heap.Undefined;
  end;
end;

procedure TJSIntlBoundFunction.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  AHeap.MarkValue(Owner);
end;

constructor TJSIntlNumberFormat.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Intl.NumberFormat');
  Locale := 'en-US';
  NumberingSystem := 'latn';
  MinimumIntegerDigits := 1;
  MinimumFractionDigits := 0;
  MaximumFractionDigits := 3;
  UseGrouping := True;
  Style := insDecimal;
  Currency := 'USD';
  CurrencyDisplay := 'symbol';
  SignDisplay := 'auto';
  Notation := 'standard';
  CompactDisplay := 'short';
  UnitCode := '';
  UnitDisplay := 'short';
  CurrencySign := 'standard';
  MinimumSignificantDigits := 0;
  MaximumSignificantDigits := 0;
end;

// Округляет число по min/max fraction digits через тот же форматный шаблон,
// что и NumberFormat, и возвращает видимое число дробных разрядов для
// plural-операндов (например, 1.00 даёт v=2).
// EN: Rounds a number using the NumberFormat pattern and returns rounded value
// plus visible fraction digits for plural operands (e.g. 1.00 -> v=2).
procedure IntlRoundedPluralValue(AValue: Double; AMinFrac, AMaxFrac: Integer;
  AUseGrouping: Boolean; out ARounded: Double; out AVisibleDigits: Integer);
var
  Pattern, S, Tmp: string;
  FS: TFormatSettings;
  I, P: Integer;
begin
  ARounded := AValue;
  AVisibleDigits := 0;
  if IsNaN(AValue) or IsInfinite(AValue) then
    Exit;
  if AUseGrouping then
    Pattern := '#,##0'
  else
    Pattern := '0';
  if AMaxFrac > 0 then
  begin
    Pattern := Pattern + '.';
    for I := 1 to AMinFrac do
      Pattern := Pattern + '0';
    for I := 1 to AMaxFrac - AMinFrac do
      Pattern := Pattern + '#';
  end;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := ',';
  try
    S := FormatFloat(Pattern, AValue, FS);
  except
    S := FloatToStr(AValue, FS);
  end;
  P := Pos('.', S);
  if P = 0 then
    AVisibleDigits := 0
  else
    AVisibleDigits := Length(S) - P;
  Tmp := StringReplace(S, ',', '', [rfReplaceAll]);
  if not TryStrToFloat(Tmp, ARounded, FS) then
    ARounded := AValue;
end;

function FormatNumberDouble(const AFormat: TJSIntlNumberFormat;
  N: Double): UnicodeString;
var
  FS: TFormatSettings;
  Pattern: string;
  S, Sign: string;
  D: TIntlLocaleData;
  Info: TIntlLocaleInfo;
  R, US, Sym, DigitMap, SuffixText: UnicodeString;
  P, I, VisibleFrac, Exp, E3: Integer;
  RoundedN: Double;
  TmpStr, MantissaStr: string;
  EmptyRules: TIntlPluralRuleSet;
  FS2: TFormatSettings;
  UseCompact, UseScientific, UseSig, NegativeAccounting: Boolean;
  DivScale, Mantissa: Double;
  UnitName: UnicodeString;

  // Дополняет целую часть нулями до minimumIntegerDigits (до '.' или в
  // переданной мантиссе без суффикса экспоненты).
  // EN: Pads the integer part with zeros up to minimumIntegerDigits (before
  // '.' or in the supplied mantissa without the exponent suffix).
  procedure PadMinimumIntegerDigits(var AStr: string; AMinDigits: Integer);
  var
    DotPos, J, DigitCount, AddZero: Integer;
    IntPart, Frac: string;
  begin
    if AMinDigits <= 0 then
      Exit;
    DotPos := Pos('.', AStr);
    if DotPos = 0 then
      IntPart := AStr
    else
      IntPart := Copy(AStr, 1, DotPos - 1);
    DigitCount := 0;
    for J := 1 to Length(IntPart) do
      if (IntPart[J] >= '0') and (IntPart[J] <= '9') then
        Inc(DigitCount);
    AddZero := AMinDigits - DigitCount;
    if AddZero > 0 then
    begin
      if DotPos = 0 then
        AStr := StringOfChar('0', AddZero) + AStr
      else
      begin
        Frac := Copy(AStr, DotPos, MaxInt);
        AStr := StringOfChar('0', AddZero) + IntPart + Frac;
      end;
    end;
  end;

begin
  for I := 0 to High(EmptyRules) do
  begin
    EmptyRules[I].Enabled := False;
    EmptyRules[I].Condition := '';
  end;
  if IsNaN(N) then
  begin
    if AFormat.SignDisplay = 'always' then
      Exit('+NaN');
    Exit('NaN');
  end;
  if IsInfinite(N) then
  begin
    if N < 0 then
    begin
      if AFormat.SignDisplay = 'never' then
        Exit(#$221E);
      Exit('-#$221E');
    end;
    if (AFormat.SignDisplay = 'always') or
      (AFormat.SignDisplay = 'exceptZero') then
      Exit('+#$221E');
    Exit(#$221E);
  end;
  if AFormat.Style = insPercent then
    N := N * 100;
  Sign := '';
  NegativeAccounting := False;
  if N < 0 then
  begin
    if AFormat.SignDisplay <> 'never' then
    begin
      // accounting для en-US: отрицательная валюта в скобках; для остальных
      // локалей сохраняется ведущий минус.
      // EN: en-US accounting renders negative currency in parentheses; other
      // locales keep a leading minus.
      if (AFormat.Style = insCurrency) and
        (AFormat.CurrencySign = 'accounting') and
        SameText(AFormat.Locale, 'en-US') then
        NegativeAccounting := True
      else
        Sign := '-';
    end;
    N := -N;
  end
  else if (AFormat.SignDisplay = 'always') or
    ((AFormat.SignDisplay = 'exceptZero') and (N <> 0)) then
    Sign := '+';
  VisibleFrac := 0;
  RoundedN := N;
  SuffixText := '';
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := ',';
  UseCompact := (AFormat.Notation = 'compact') and (N >= 1000);
  UseScientific := (AFormat.Notation = 'scientific') or
    (AFormat.Notation = 'engineering');
  UseSig := AFormat.MinimumSignificantDigits > 0;
  if UseCompact then
  begin
    if N >= 1e12 then
    begin
      DivScale := 1e12;
      if AFormat.CompactDisplay = 'long' then
        SuffixText := ' trillion'
      else
        SuffixText := 'T';
    end
    else if N >= 1e9 then
    begin
      DivScale := 1e9;
      if AFormat.CompactDisplay = 'long' then
        SuffixText := ' billion'
      else
        SuffixText := 'B';
    end
    else if N >= 1e6 then
    begin
      DivScale := 1e6;
      if AFormat.CompactDisplay = 'long' then
        SuffixText := ' million'
      else
        SuffixText := 'M';
    end
    else
    begin
      DivScale := 1e3;
      if AFormat.CompactDisplay = 'long' then
        SuffixText := ' thousand'
      else
        SuffixText := 'K';
    end;
    S := FormatFloat('0.######', N / DivScale, FS);
    P := Pos('.', S);
    if P <> 0 then
    begin
      while (Length(S) > P) and (S[Length(S)] = '0') do
        Delete(S, Length(S), 1);
      if (Length(S) > 0) and (S[Length(S)] = '.') then
        Delete(S, Length(S), 1);
    end;
    P := Pos('.', S);
    if P = 0 then
      VisibleFrac := 0
    else
      VisibleFrac := Length(S) - P;
    RoundedN := N;
  end
  else if UseScientific then
  begin
    if N = 0 then
    begin
      Exp := 0;
      Mantissa := 0;
    end
    else
    begin
      Exp := IntlDecimalExponent(N);
      if AFormat.Notation = 'engineering' then
      begin
        E3 := Exp;
        while (E3 mod 3) <> 0 do
          Dec(E3);
        Exp := E3;
      end;
      Mantissa := N / Power(10, Exp);
    end;
    if UseSig then
      MantissaStr := IntlFormatSignificantDigits(Mantissa,
        AFormat.MinimumSignificantDigits, AFormat.MaximumSignificantDigits,
        False)
    else
    begin
      Pattern := '0';
      if AFormat.MaximumFractionDigits > 0 then
      begin
        Pattern := Pattern + '.';
        for I := 1 to AFormat.MinimumFractionDigits do
          Pattern := Pattern + '0';
        for I := 1 to AFormat.MaximumFractionDigits -
          AFormat.MinimumFractionDigits do
          Pattern := Pattern + '#';
      end;
      MantissaStr := FormatFloat(Pattern, Mantissa, FS);
    end;
    PadMinimumIntegerDigits(MantissaStr, AFormat.MinimumIntegerDigits);
    P := Pos('.', MantissaStr);
    if P = 0 then
      VisibleFrac := 0
    else
      VisibleFrac := Length(MantissaStr) - P;
    S := MantissaStr + 'E' + IntToStr(Exp);
    RoundedN := N;
  end
  else if UseSig then
  begin
    S := IntlFormatSignificantDigits(N, AFormat.MinimumSignificantDigits,
      AFormat.MaximumSignificantDigits, AFormat.UseGrouping);
    PadMinimumIntegerDigits(S, AFormat.MinimumIntegerDigits);
    P := Pos('.', S);
    if P = 0 then
      VisibleFrac := 0
    else
      VisibleFrac := Length(S) - P;
    RoundedN := N;
  end
  else
  begin
    if AFormat.UseGrouping then
      Pattern := '#,##0'
    else
      Pattern := '0';
    if AFormat.MaximumFractionDigits > 0 then
    begin
      Pattern := Pattern + '.';
      for I := 1 to AFormat.MinimumFractionDigits do
        Pattern := Pattern + '0';
      for I := 1 to AFormat.MaximumFractionDigits -
        AFormat.MinimumFractionDigits do
        Pattern := Pattern + '#';
    end;
    try
      S := FormatFloat(Pattern, N, FS);
    except
      S := FloatToStr(N, FS);
    end;
    P := Pos('.', S);
    if P = 0 then
      VisibleFrac := 0
    else
      VisibleFrac := Length(S) - P;
    TmpStr := StringReplace(S, ',', '', [rfReplaceAll]);
    FS2 := DefaultFormatSettings;
    FS2.DecimalSeparator := '.';
    if not TryStrToFloat(TmpStr, RoundedN, FS2) then
      RoundedN := N;
    // minimumIntegerDigits: дополняем целую часть нулями.
    // EN: minimumIntegerDigits: pad the integer part with zeros.
    PadMinimumIntegerDigits(S, AFormat.MinimumIntegerDigits);
  end;
  Info := nil;
  if AFormat.Owner <> nil then
    Info := AFormat.Owner.LocaleInfo(AFormat.Locale);
  if Info <> nil then
    D := Info.Data
  else
    D := IntlLocaleDataFor(AFormat.Locale);
  DigitMap := IntlDigitsForSystem(AFormat.NumberingSystem);
  US := UnicodeString(S);
  R := '';
  for I := 1 to Length(US) do
  begin
    if US[I] = ',' then
      R := R + D.Number.GroupSep
    else if US[I] = '.' then
      R := R + D.Number.DecimalSep
    else if (US[I] >= '0') and (US[I] <= '9') then
      R := R + DigitMap[Ord(US[I]) - Ord('0') + 1]
    else
      R := R + US[I];
  end;
  if SuffixText <> '' then
    R := R + SuffixText;
  if AFormat.Style = insPercent then
  begin
    if D.Number.PercentBefore then
    begin
      if D.Number.PercentSpace then
        R := D.Number.PercentSign + ' ' + R
      else
        R := D.Number.PercentSign + R;
    end
    else if D.Number.PercentSpace then
      R := R + ' ' + D.Number.PercentSign
    else
      R := R + D.Number.PercentSign;
  end
  else if AFormat.Style = insCurrency then
  begin
    if AFormat.CurrencyDisplay = 'name' then
    begin
      if Info <> nil then
        Sym := IntlCurrencyDisplayNameWithRules(AFormat.Locale,
          AFormat.Currency, RoundedN, VisibleFrac, Info.PluralCardinal)
      else
        Sym := IntlCurrencyDisplayNameWithRules(AFormat.Locale,
          AFormat.Currency, RoundedN, VisibleFrac, EmptyRules);
      // Для display-name ECMA-402 использует unit pattern "{0} {1}",
      // поэтому имя идёт после числа даже в локалях с символом-префиксом.
      // EN: display-name uses "{0} {1}" even in prefix-symbol locales.
      R := R + ' ' + Sym;
    end
    else
    begin
      if (AFormat.CurrencyDisplay = 'code') then
        Sym := UpperCase(AFormat.Currency)
      else if Info <> nil then
        Sym := Info.CurrencySymbol(AFormat.Currency)
      else
        Sym := IntlCurrencySymbol(AFormat.Currency);
      if D.Number.CurrencyAfter then
      begin
        if D.Number.CurrencySpace then
          R := R + ' ' + Sym
        else
          R := R + Sym;
      end
      else if AFormat.CurrencyDisplay = 'code' then
        R := Sym + ' ' + R
      else
        R := Sym + R;
    end;
  end;
  // Юнит добавляется только для style:'unit'; unit-опция при другом style
  // валидируется, но в результат не попадает.
  // EN: The unit suffix is added only for style:'unit'; with another style the
  // unit option is validated but not rendered.
  if AFormat.Style = insUnit then
  begin
    if AFormat.UnitCode <> '' then
    begin
      UnitName := IntlUnitDisplayName(AFormat.UnitCode, AFormat.UnitDisplay,
        Abs(RoundedN) = 1);
      if UnitName <> '' then
      begin
        if UnitName[1] = '%' then
          R := R + UnitName
        else
          R := R + ' ' + UnitName;
      end;
    end;
  end;
  if NegativeAccounting then
    Result := '(' + R + ')'
  else
    Result := UnicodeString(Sign) + R;
end;

function FormatNumberValue(const AFormat: TJSIntlNumberFormat;
  const AValue: TJSValue): UnicodeString;
begin
  Result := FormatNumberDouble(AFormat, AValue.ToNumber);
end;

function TJSIntlNumberFormat.FormatValue(const AValue: TJSValue): UnicodeString;
begin
  Result := FormatNumberValue(Self, AValue);
end;

function TJSIntlNumberFormat.FormatParts(const AValue: TJSValue): TJSArray;
var
  S: UnicodeString;
  Start, I, VisibleFrac: Integer;
  N, RoundedN: Double;
  EmptyRules: TIntlPluralRuleSet;
  ResultArr: TJSArray;
  D: TIntlLocaleData;
  Info: TIntlLocaleInfo;
  Sym: UnicodeString;
  procedure AddPart(const AType, AValue: UnicodeString);
  var
    O: TJSObject;
  begin
    O := Heap.NewObject(Heap.ObjectPrototype);
    O.DefineDataProperty('type', Heap.NewString(AType), True, True, True);
    O.DefineDataProperty('value', Heap.NewString(AValue), True, True, True);
    AppendArrayValue(Heap, ResultArr, O);
  end;
begin
  // ToNumber выполняется ровно один раз: valueOf/Symbol.toPrimitive не
  // должны вызываться повторно при построении частей.
  // EN: ToNumber runs exactly once: valueOf/Symbol.toPrimitive must not be
  // invoked again while building the parts.
  N := AValue.ToNumber;
  S := FormatNumberDouble(Self, N);
  Info := nil;
  if Owner <> nil then
    Info := Owner.LocaleInfo(Locale);
  if Info <> nil then
    D := Info.Data
  else
    D := IntlLocaleDataFor(Locale);
  if CurrencyDisplay = 'code' then
    Sym := UpperCase(Currency)
  else if CurrencyDisplay = 'name' then
  begin
    for I := 0 to High(EmptyRules) do
    begin
      EmptyRules[I].Enabled := False;
      EmptyRules[I].Condition := '';
    end;
    IntlRoundedPluralValue(N, MinimumFractionDigits,
      MaximumFractionDigits, UseGrouping, RoundedN, VisibleFrac);
    if Info <> nil then
      Sym := IntlCurrencyDisplayNameWithRules(Locale, Currency, RoundedN,
        VisibleFrac, Info.PluralCardinal)
    else
      Sym := IntlCurrencyDisplayNameWithRules(Locale, Currency, RoundedN,
        VisibleFrac, EmptyRules);
  end
  else if Info <> nil then
    Sym := Info.CurrencySymbol(Currency)
  else
    Sym := IntlCurrencySymbol(Currency);
  ResultArr := Heap.NewArray(Heap.ArrayPrototype);
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    if IntlIsNumberingDigit(S[I], NumberingSystem) then
    begin
      Start := I;
      while (I <= Length(S)) and IntlIsNumberingDigit(S[I], NumberingSystem) do
        Inc(I);
      AddPart('integer', Copy(S, Start, I - Start));
    end
    else if (D.Number.GroupSep <> '') and
      (Copy(S, I, Length(D.Number.GroupSep)) = D.Number.GroupSep) then
    begin
      AddPart('group', D.Number.GroupSep);
      Inc(I, Length(D.Number.GroupSep));
    end
    else if (D.Number.DecimalSep <> '') and
      (Copy(S, I, Length(D.Number.DecimalSep)) = D.Number.DecimalSep) then
    begin
      AddPart('decimal', D.Number.DecimalSep);
      Inc(I, Length(D.Number.DecimalSep));
    end
    else if (D.Number.PercentSign <> '') and
      (Copy(S, I, Length(D.Number.PercentSign)) = D.Number.PercentSign) then
    begin
      AddPart('percentSign', D.Number.PercentSign);
      Inc(I, Length(D.Number.PercentSign));
    end
    else if (Sym <> '') and (Copy(S, I, Length(Sym)) = Sym) then
    begin
      AddPart('currency', Sym);
      Inc(I, Length(Sym));
    end
    else
    begin
      Start := I;
      Inc(I);
      while (I <= Length(S)) and
        (not IntlIsNumberingDigit(S[I], NumberingSystem)) and
        ((D.Number.GroupSep = '') or
         (Copy(S, I, Length(D.Number.GroupSep)) <> D.Number.GroupSep)) and
        ((D.Number.DecimalSep = '') or
         (Copy(S, I, Length(D.Number.DecimalSep)) <> D.Number.DecimalSep)) and
        ((D.Number.PercentSign = '') or
         (Copy(S, I, Length(D.Number.PercentSign)) <> D.Number.PercentSign)) and
        ((Sym = '') or (Copy(S, I, Length(Sym)) <> Sym)) do
        Inc(I);
      AddPart('literal', Copy(S, Start, I - Start));
    end;
  end;
  Result := ResultArr;
end;

function TJSIntlNumberFormat.FormatRange(const AStart,
  AEnd: TJSValue): UnicodeString;
var
  A, B: UnicodeString;
begin
  A := FormatValue(AStart);
  B := FormatValue(AEnd);
  if A = B then
    Result := A
  else
    Result := A + ' ' + #$2013 + ' ' + B;
end;

function TJSIntlNumberFormat.FormatRangeParts(const AStart,
  AEnd: TJSValue): TJSArray;
var
  A, B: UnicodeString;
  Arr: TJSArray;
begin
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  A := FormatValue(AStart);
  B := FormatValue(AEnd);
  if A = B then
    AppendArrayValue(Heap, Arr,
      IntlNewPartObjectSource(Heap, 'element', A, 'shared'))
  else
  begin
    AppendArrayValue(Heap, Arr,
      IntlNewPartObjectSource(Heap, 'element', A, 'startRange'));
    AppendArrayValue(Heap, Arr,
      IntlNewPartObjectSource(Heap, 'literal', ' ' + #$2013 + ' ', 'shared'));
    AppendArrayValue(Heap, Arr,
      IntlNewPartObjectSource(Heap, 'element', B, 'endRange'));
  end;
  Result := Arr;
end;

constructor TJSIntlDateTimeFormat.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Intl.DateTimeFormat');
  Locale := 'en-US';
  TimeZone := 'local';
  Calendar := 'gregory';
  HourCycle := 'h12';
  ShowYear := True;
  ShowMonth := True;
  ShowDay := True;
  ShowHour := False;
  ShowMinute := False;
  ShowSecond := False;
  Hour12 := True;
  DateStyle := '';
  TimeStyle := '';
  FractionalSecondDigits := -1;
  WeekdayStyle := '';
  EraStyle := '';
  Year2Digit := False;
  DefaultDatePattern := False;
end;

function DateValue(const AValue: TJSValue): Double;
begin
  if AValue is TJSDate then
    Result := TJSDate(AValue).TimeMs
  else
    Result := AValue.ToNumber;
end;

function IntlPad2(const AValue: Integer): UnicodeString;
begin
  if AValue < 10 then
    Result := '0' + UnicodeString(IntToStr(AValue))
  else
    Result := UnicodeString(IntToStr(AValue));
end;

// Дефолтный CLDR date pattern для de/be — d.M.y без ведущих нулей; для
// остальных встроенных DMY-локалей числовые поля остаются двузначными.
// EN: Default CLDR date pattern for de/be is d.M.y without leading zeros.
function IntlDefaultDateNoPad(const ALocale: UnicodeString): Boolean;
var
  Lang: UnicodeString;
begin
  Lang := LowerCase(ALocale);
  if Pos('-', Lang) > 0 then
    Lang := Copy(Lang, 1, Pos('-', Lang) - 1);
  Result := (Lang = 'de') or (Lang = 'be');
end;

function TJSIntlDateTimeFormat.FormatValue(
  const AValue: TJSValue): UnicodeString;
var
  Ms, D: Double;
  Y, M, Da, H, Mi, Se, MsPart: Word;
  DatePart, TimePart, CoreDate, YearText: UnicodeString;
  LD: TIntlLocaleData;
  Hour: Integer;
  Suffix: UnicodeString;
  EraBC: Boolean;
  EraYear: Integer;

  procedure AddDatePart(const APart: UnicodeString);
  begin
    if CoreDate <> '' then
      CoreDate := CoreDate + LD.Date.DateSep;
    CoreDate := CoreDate + APart;
  end;

  function HourValue: Integer;
  begin
    if HourCycle = 'h11' then
      Result := H mod 12
    else if HourCycle = 'h12' then
    begin
      Result := H mod 12;
      if Result = 0 then
        Result := 12;
    end
    else if HourCycle = 'h24' then
    begin
      if H = 0 then
        Result := 24
      else
        Result := H;
    end
    else
      Result := H;
  end;

  function FractionText: UnicodeString;
  var
    MS: UnicodeString;
    N: Integer;
  begin
    if FractionalSecondDigits <= 0 then
      Exit('');
    if MsPart < 10 then
      MS := '00' + IntToStr(MsPart)
    else if MsPart < 100 then
      MS := '0' + IntToStr(MsPart)
    else
      MS := IntToStr(MsPart);
    N := FractionalSecondDigits;
    if N > 3 then
      N := 3;
    Result := '.' + Copy(MS, 1, N);
  end;

  function BuildTime(AIncludeSeconds: Boolean): UnicodeString;
  var
    HH: Integer;
    HP: UnicodeString;
  begin
    HH := HourValue;
    if Hour12 then
    begin
      HP := IntToStr(HH) + ':' + IntlPad2(Mi);
      if AIncludeSeconds then
      begin
        HP := HP + ':' + IntlPad2(Se);
        HP := HP + FractionText;
      end;
      if H >= 12 then
        HP := HP + ' ' + LD.Date.PM
      else
        HP := HP + ' ' + LD.Date.AM;
    end
    else
    begin
      if (HourCycle = 'h23') or (HourCycle = 'h24') then
        HP := IntlPad2(HH)
      else
        HP := IntToStr(HH);
      HP := HP + ':' + IntlPad2(Mi);
      if AIncludeSeconds then
      begin
        HP := HP + ':' + IntlPad2(Se);
        HP := HP + FractionText;
      end;
    end;
    Result := HP;
  end;

  function BuildDateStyle: UnicodeString;
  var
    DayText: UnicodeString;
  begin
    DayText := IntToStr(Da);
    if DateStyle = 'full' then
      Result := IntlWeekdayName(Y, M, Da, 'long') + ', ' +
        IntlMonthName(M, True) + ' ' + DayText + ', ' + IntToStr(EraYear)
    else if DateStyle = 'long' then
      Result := IntlMonthName(M, True) + ' ' + DayText + ', ' +
        IntToStr(EraYear)
    else if DateStyle = 'medium' then
      Result := IntlMonthName(M, False) + ' ' + DayText + ', ' +
        IntToStr(EraYear)
    else if DateStyle = 'short' then
    begin
      if LD.Date.Order = idoMDY then
        Result := IntToStr(M) + LD.Date.DateSep + DayText +
          LD.Date.DateSep + IntlPad2(EraYear mod 100)
      else
        Result := DayText + LD.Date.DateSep + IntToStr(M) +
          LD.Date.DateSep + IntlPad2(EraYear mod 100);
    end
    else
      Result := '';
  end;

begin
  Ms := DateValue(AValue);
  if IsNaN(Ms) then
    Exit('Invalid Date');
  D := EncodeDate(1970, 1, 1) + Ms / MSecsPerDay;
  if not SameText(TimeZone, 'UTC') then
    D := UniversalTimeToLocal(D);
  DecodeDate(D, Y, M, Da);
  DecodeTime(D, H, Mi, Se, MsPart);
  if Owner <> nil then
    LD := Owner.LocaleInfo(Locale).Data
  else
    LD := IntlLocaleDataFor(Locale);
  EraBC := False;
  EraYear := Y;
  if (EraStyle <> '') and (Y = 0) then
  begin
    EraBC := True;
    EraYear := 1;
  end;
  if Year2Digit then
    YearText := IntlPad2(EraYear mod 100)
  else
    YearText := UnicodeString(IntToStr(EraYear));
  DatePart := '';
  if DateStyle <> '' then
    DatePart := BuildDateStyle
  else
  begin
    CoreDate := '';
    if LD.Date.Order = idoMDY then
    begin
      if ShowMonth then AddDatePart(UnicodeString(IntToStr(M)));
      if ShowDay then AddDatePart(UnicodeString(IntToStr(Da)));
      if ShowYear then AddDatePart(YearText);
    end
    else
    begin
      if DefaultDatePattern and IntlDefaultDateNoPad(LD.Name) then
      begin
        if ShowDay then AddDatePart(UnicodeString(IntToStr(Da)));
        if ShowMonth then AddDatePart(UnicodeString(IntToStr(M)));
      end
      else
      begin
        if ShowDay then AddDatePart(IntlPad2(Da));
        if ShowMonth then AddDatePart(IntlPad2(M));
      end;
      if ShowYear then AddDatePart(YearText);
    end;
    if WeekdayStyle <> '' then
    begin
      if CoreDate <> '' then
        DatePart := IntlWeekdayName(Y, M, Da, WeekdayStyle) + ', ' + CoreDate
      else
        DatePart := IntlWeekdayName(Y, M, Da, WeekdayStyle);
    end
    else
      DatePart := CoreDate;
    if EraStyle <> '' then
    begin
      if DatePart <> '' then
        DatePart := DatePart + ' ' + IntlEraName(EraBC, EraStyle)
      else
        DatePart := IntlEraName(EraBC, EraStyle);
    end;
  end;
  TimePart := '';
  if TimeStyle <> '' then
    TimePart := BuildTime(TimeStyle <> 'short')
  else
  begin
    Suffix := '';
    if ShowHour then
    begin
      Hour := HourValue;
      if Hour12 then
      begin
        Suffix := ' ' + LD.Date.AM;
        if H >= 12 then
          Suffix := ' ' + LD.Date.PM;
        TimePart := UnicodeString(IntToStr(Hour));
      end
      else
      begin
        Suffix := '';
        if (HourCycle = 'h23') or (HourCycle = 'h24') then
          TimePart := IntlPad2(Hour)
        else
          TimePart := UnicodeString(IntToStr(Hour));
      end;
    end;
    if ShowMinute then
    begin
      if TimePart <> '' then TimePart := TimePart + ':';
      if Mi < 10 then TimePart := TimePart + '0';
      TimePart := TimePart + UnicodeString(IntToStr(Mi));
    end;
    if ShowSecond then
    begin
      if TimePart <> '' then TimePart := TimePart + ':';
      if Se < 10 then TimePart := TimePart + '0';
      TimePart := TimePart + UnicodeString(IntToStr(Se));
    end;
    if (FractionalSecondDigits > 0) and ShowSecond then
      TimePart := TimePart + FractionText;
    if Hour12 and ShowHour then
      TimePart := TimePart + Suffix;
  end;
  if (DatePart <> '') and (TimePart <> '') then
    Result := DatePart + LD.Date.DateTimeSep + TimePart
  else if DatePart <> '' then
    Result := DatePart
  else
    Result := TimePart;
end;

function TJSIntlDateTimeFormat.FormatParts(
  const AValue: TJSValue): TJSArray;
var
  ResultArr: TJSArray;
  S: UnicodeString;
  O: TJSObject;
begin
  ResultArr := Heap.NewArray(Heap.ArrayPrototype);
  S := FormatValue(AValue);
  O := Heap.NewObject(Heap.ObjectPrototype);
  O.DefineDataProperty('type', Heap.NewString('literal'), True, True, True);
  O.DefineDataProperty('value', Heap.NewString(S), True, True, True);
  AppendArrayValue(Heap, ResultArr, O);
  Result := ResultArr;
end;

function TJSIntlDateTimeFormat.FormatRange(const AStart,
  AEnd: TJSValue): UnicodeString;
var
  A, B: UnicodeString;
begin
  A := FormatValue(AStart);
  B := FormatValue(AEnd);
  if A = B then
    Result := A
  else
    Result := A + ' ' + #$2013 + ' ' + B;
end;

function TJSIntlDateTimeFormat.FormatRangeParts(const AStart,
  AEnd: TJSValue): TJSArray;
var
  A, B: UnicodeString;
  Arr: TJSArray;
begin
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  A := FormatValue(AStart);
  B := FormatValue(AEnd);
  if A = B then
    AppendArrayValue(Heap, Arr,
      IntlNewPartObjectSource(Heap, 'element', A, 'shared'))
  else
  begin
    AppendArrayValue(Heap, Arr,
      IntlNewPartObjectSource(Heap, 'element', A, 'startRange'));
    AppendArrayValue(Heap, Arr,
      IntlNewPartObjectSource(Heap, 'literal', ' ' + #$2013 + ' ', 'shared'));
    AppendArrayValue(Heap, Arr,
      IntlNewPartObjectSource(Heap, 'element', B, 'endRange'));
  end;
  Result := Arr;
end;

constructor TJSIntlCollator.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Intl.Collator');
  Locale := 'en-US';
  Sensitivity := 'variant';
  Numeric := False;
  Usage := 'sort';
  CaseFirst := 'false';
  Collation := 'default';
  CollationOrder := '';
end;

function AsciiLowerChar(C: WideChar): WideChar;
begin
  if (C >= 'A') and (C <= 'Z') then
    Result := WideChar(Ord(C) + 32)
  else
    Result := C;
end;

// Ранг символа в заданном алфавите collation (метаданные JSON-локали).
// Неизвестные символы сортируются после алфавита по code point.
// EN: Character rank in a metadata-provided collation alphabet; unknown
// characters sort after the alphabet by code point.
function CollationOrderRank(C: WideChar; const AOrder: UnicodeString): Integer;
var
  I: Integer;
  Folded: UnicodeString;
begin
  for I := 1 to Length(AOrder) do
    if AOrder[I] = C then
      Exit(I - 1);
  if (C >= 'A') and (C <= 'Z') then
  begin
    for I := 1 to Length(AOrder) do
      if AOrder[I] = WideChar(Ord(C) + 32) then
        Exit(I - 1);
  end
  else if (C >= 'a') and (C <= 'z') then
  begin
    for I := 1 to Length(AOrder) do
      if AOrder[I] = WideChar(Ord(C) - 32) then
        Exit(I - 1);
  end
  else
  begin
    Folded := LowerCase(UnicodeString(C));
    if (Length(Folded) = 1) and (Folded[1] <> C) then
      for I := 1 to Length(AOrder) do
        if AOrder[I] = Folded[1] then
          Exit(I - 1);
    Folded := UpperCase(UnicodeString(C));
    if (Length(Folded) = 1) and (Folded[1] <> C) then
      for I := 1 to Length(AOrder) do
        if AOrder[I] = Folded[1] then
          Exit(I - 1);
  end;
  Result := -1;
end;

// Сравнение строк Collator: numeric сравнивает цифровые серии как числа,
// caseFirst влияет только при variant-sensitivity; при заданном
// CollationOrder используется ранг символа по алфавиту метаданных локали.
// EN: Collator string comparison with natural numeric runs, caseFirst and an
// optional metadata-provided collation alphabet.
function CompareIntlStrings(const A, B, Sensitivity, CaseFirst: UnicodeString;
  Numeric: Boolean; const CollationOrder: UnicodeString): Integer;
var
  I, J, IA, IB, ZA, ZB, RA, RB: Integer;
  CA, CB, LA, LB: WideChar;

  function DigitAt(const S: UnicodeString; P: Integer): Boolean;
  begin
    Result := (P <= Length(S)) and (S[P] >= '0') and (S[P] <= '9');
  end;

  function NextDigitRunEnd(const S: UnicodeString; P: Integer): Integer;
  begin
    Result := P;
    while (Result <= Length(S)) and (S[Result] >= '0') and
      (S[Result] <= '9') do
      Inc(Result);
  end;

begin
  I := 1;
  J := 1;
  while (I <= Length(A)) and (J <= Length(B)) do
  begin
    if Numeric and DigitAt(A, I) and DigitAt(B, J) then
    begin
      IA := NextDigitRunEnd(A, I);
      IB := NextDigitRunEnd(B, J);
      ZA := I;
      while (ZA < IA) and (A[ZA] = '0') do Inc(ZA);
      ZB := J;
      while (ZB < IB) and (B[ZB] = '0') do Inc(ZB);
      if (IA - ZA) <> (IB - ZB) then
      begin
        if (IA - ZA) < (IB - ZB) then Exit(-1) else Exit(1);
      end;
      while (ZA < IA) and (ZB < IB) do
      begin
        if A[ZA] <> B[ZB] then
        begin
          if A[ZA] < B[ZB] then Exit(-1) else Exit(1);
        end;
        Inc(ZA);
        Inc(ZB);
      end;
      I := IA;
      J := IB;
      Continue;
    end;
    CA := A[I];
    CB := B[J];
    LA := AsciiLowerChar(CA);
    LB := AsciiLowerChar(CB);
    if CollationOrder <> '' then
    begin
      RA := CollationOrderRank(CA, CollationOrder);
      RB := CollationOrderRank(CB, CollationOrder);
      if (RA >= 0) or (RB >= 0) then
      begin
        if RA < 0 then
          RA := Length(CollationOrder) + Ord(CA);
        if RB < 0 then
          RB := Length(CollationOrder) + Ord(CB);
        if RA <> RB then
        begin
          if RA < RB then Exit(-1) else Exit(1);
        end;
        if Sensitivity = 'variant' then
        begin
          if CA <> CB then
          begin
            if LA = LB then
            begin
              if CaseFirst = 'lower' then
              begin
                if CA = LA then Exit(-1) else Exit(1);
              end
              else if CaseFirst = 'upper' then
              begin
                if CA = LA then Exit(1) else Exit(-1);
              end;
            end;
            if CA < CB then Exit(-1) else Exit(1);
          end;
        end;
        Inc(I);
        Inc(J);
        Continue;
      end;
    end;
    if Sensitivity <> 'variant' then
    begin
      if LA <> LB then
      begin
        if LA < LB then Exit(-1) else Exit(1);
      end;
    end
    else if CA <> CB then
    begin
      if LA <> LB then
      begin
        if LA < LB then Exit(-1) else Exit(1);
      end;
      if CaseFirst = 'lower' then
      begin
        if CA = LA then Exit(-1) else Exit(1);
      end
      else if CaseFirst = 'upper' then
      begin
        if CA = LA then Exit(1) else Exit(-1);
      end;
      if CA < CB then Exit(-1) else Exit(1);
    end;
    Inc(I);
    Inc(J);
  end;
  if I <= Length(A) then Exit(1);
  if J <= Length(B) then Exit(-1);
  Result := 0;
end;

function TJSIntlCollator.CompareValues(const ALeft,
  ARight: TJSValue): Integer;
var
  A, B: UnicodeString;
begin
  A := ALeft.ToString;
  B := ARight.ToString;
  Result := CompareIntlStrings(A, B, Sensitivity, CaseFirst, Numeric,
    CollationOrder);
end;

constructor TJSIntlPluralRules.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Intl.PluralRules');
  Locale := 'en-US';
  RuleType := 'cardinal';
  MinimumIntegerDigits := 1;
  MinimumFractionDigits := 0;
  MaximumFractionDigits := 3;
end;

function TJSIntlPluralRules.SelectValue(const AValue: TJSValue): UnicodeString;
var
  Resolved: UnicodeString;
  Info: TIntlLocaleInfo;
  N, Rounded: Double;
  Visible: Integer;
begin
  if Owner <> nil then
  begin
    Resolved := Owner.ResolveLocale(Locale);
    Info := Owner.LocaleInfo(Resolved);
  end
  else
  begin
    Resolved := Locale;
    Info := nil;
  end;
  N := AValue.ToNumber;
  if IsNaN(N) or IsInfinite(N) then
    Exit('other');
  IntlRoundedPluralValue(N, MinimumFractionDigits, MaximumFractionDigits,
    False, Rounded, Visible);
  if Info <> nil then
    Result := IntlPluralCategoryWithRulesEx(Resolved, Info.PluralCardinal,
      Info.PluralOrdinal, Rounded, RuleType = 'ordinal', Visible)
  else
    Result := IntlPluralCategoryEx(Resolved, Rounded,
      RuleType = 'ordinal', Visible);
end;

// selectRange(start, end): равные значения дают select(start), иначе 'other'.
// EN: selectRange(start, end): equal values delegate to select(start),
// otherwise 'other'.
function TJSIntlPluralRules.SelectRangeValue(const AStart,
  AEnd: TJSValue): UnicodeString;
var
  S, E: Double;
begin
  S := AStart.ToNumber;
  E := AEnd.ToNumber;
  if S = E then
    Result := SelectValue(AStart)
  else
    Result := 'other';
end;

function TJSIntlSupport.NewTargetPrototype(ADefault: TJSObject): TJSObject;
begin
  Result := ADefault;
  if FHeap.NativeNewTarget <> nil then
    Result := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      ADefault);
end;

function TJSIntlSupport.NewConstructor(const AName: AnsiString;
  ACallback: TJSFunctionCallback; APrototype: TJSObject;
  ALength: Integer): TJSFunction;
begin
  Result := Heap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    nil);
  Result.IsConstructor := True;
  Result.DefineDataProperty('prototype', APrototype, False, False, False);
  APrototype.DefineDataProperty('constructor', Result, True, False, True);
end;

procedure TJSIntlSupport.DefineNative(AObject: TJSObject;
  const AName: AnsiString; ACallback: TJSFunctionCallback;
  ALength: Integer; AUserData: Pointer);
begin
  AObject.DefineDataProperty(UnicodeString(AName),
    Heap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
      AUserData), True, False, True);
end;

constructor TJSIntlSupport.Create(AHeap: TJSHeap; AGlobal: TJSObject;
  AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
  FVM := AVM;
  FLocales := TList.Create;
  FDefaultLocale := 'en-US';
  AddBuiltinLocales;
  Setup;
end;

destructor TJSIntlSupport.Destroy;
var
  I: Integer;
begin
  for I := 0 to FLocales.Count - 1 do
    TObject(FLocales.Items[I]).Free;
  FLocales.Free;
  inherited Destroy;
end;

function TJSIntlSupport.ConstructorCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  case PtrInt(AUserData) of
    0: Result := NumberFormatCallback(AThis, AArgs, nil);
    1: Result := DateTimeFormatCallback(AThis, AArgs, nil);
    2: Result := CollatorCallback(AThis, AArgs, nil);
    3: Result := PluralRulesCallback(AThis, AArgs, nil);
  else
    Result := Heap.Undefined;
  end;
end;

function TJSIntlSupport.NumberFormatCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlNumberFormat;
  Opt: TJSObject;
  LocaleArg, OptionsArg: TJSValue;
  S: UnicodeString;
  HasMin, HasMax: Boolean;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlNumberFormat.Create(FHeap, NewTargetPrototype(FNumberFormatPrototype));
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  S := OptionEnum(Opt, 'style', 'decimal',
    'decimal|percent|currency|unit', True);
  if S = 'percent' then Obj.Style := insPercent
  else if S = 'currency' then Obj.Style := insCurrency
  else if S = 'unit' then Obj.Style := insUnit;
  Obj.Currency := OptionCurrencyCode(Opt, 'USD');
  Obj.CurrencyDisplay := OptionEnum(Opt, 'currencyDisplay', 'symbol',
    'code|symbol|narrowsymbol|name', True);
  if Obj.CurrencyDisplay = 'code' then
    Obj.CurrencyDisplay := 'code'
  else if Obj.CurrencyDisplay = 'narrowsymbol' then
    Obj.CurrencyDisplay := 'narrowSymbol'
  else if Obj.CurrencyDisplay = 'name' then
    Obj.CurrencyDisplay := 'name'
  else
    Obj.CurrencyDisplay := 'symbol';
  S := OptionEnum(Opt, 'signDisplay', 'auto',
    'auto|always|never|exceptzero', True);
  if S = 'always' then Obj.SignDisplay := 'always'
  else if S = 'never' then Obj.SignDisplay := 'never'
  else if S = 'exceptzero' then Obj.SignDisplay := 'exceptZero'
  else Obj.SignDisplay := 'auto';
  Obj.NumberingSystem := IntlNormalizeNumberingSystem(
    OptionUnicodeType(Opt, 'numberingSystem',
      LocaleInfo(Obj.Locale).NumberingSystem));
  Obj.Notation := OptionEnum(Opt, 'notation', 'standard',
    'standard|scientific|engineering|compact', True);
  Obj.CompactDisplay := OptionEnum(Opt, 'compactDisplay', 'short',
    'short|long', True);
  Obj.UnitCode := OptionUnitIdentifier(Opt);
  Obj.UnitDisplay := OptionEnum(Opt, 'unitDisplay', 'short',
    'long|short|narrow', True);
  Obj.CurrencySign := OptionEnum(Opt, 'currencySign', 'standard',
    'standard|accounting', True);
  HasMin := False;
  HasMax := False;
  Obj.MinimumSignificantDigits := OptionSignificantDigits(Opt,
    'minimumSignificantDigits', HasMin);
  Obj.MaximumSignificantDigits := OptionSignificantDigits(Opt,
    'maximumSignificantDigits', HasMax);
  if HasMin or HasMax then
  begin
    if not HasMin then
      Obj.MinimumSignificantDigits := 1;
    if not HasMax then
      Obj.MaximumSignificantDigits := 21;
    if Obj.MaximumSignificantDigits < Obj.MinimumSignificantDigits then
      raise EJSThrow.Create(
        'RangeError: maximumSignificantDigits must be >= minimumSignificantDigits',
        nil, 0, 0);
  end
  else
  begin
    Obj.MinimumSignificantDigits := 0;
    Obj.MaximumSignificantDigits := 0;
  end;
  Obj.MinimumIntegerDigits := OptionInt(Opt, 'minimumIntegerDigits', 1, 1, 21);
  if Obj.Style = insCurrency then
  begin
    Obj.MinimumFractionDigits := OptionInt(Opt, 'minimumFractionDigits', 2, 0, 20);
    Obj.MaximumFractionDigits := OptionInt(Opt, 'maximumFractionDigits', 2,
      Obj.MinimumFractionDigits, 20);
  end
  else
  begin
    Obj.MinimumFractionDigits := OptionInt(Opt, 'minimumFractionDigits', 0, 0, 20);
    Obj.MaximumFractionDigits := OptionInt(Opt, 'maximumFractionDigits', 3,
      Obj.MinimumFractionDigits, 20);
  end;
  Obj.UseGrouping := OptionBool(Opt, 'useGrouping', True);
  Result := Obj;
end;

function TJSIntlSupport.DateTimeFormatCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlDateTimeFormat;
  Opt: TJSObject;
  LocaleArg, OptionsArg: TJSValue;
  S: UnicodeString;
  HasDate, HadComponent, HasFrac: Boolean;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlDateTimeFormat.Create(FHeap, NewTargetPrototype(FDateTimeFormatPrototype));
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  Obj.TimeZone := OptionTimeZone(Opt, 'local');
  if SameText(Obj.TimeZone, 'utc') then
    Obj.TimeZone := 'UTC';
  Obj.Calendar := IntlNormalizeCalendar(
    OptionUnicodeType(Opt, 'calendar', LocaleInfo(Obj.Locale).Calendar));
  S := OptionEnum(Opt, 'hourCycle', '', 'h11|h12|h23|h24', True);
  if (Opt <> nil) and (not Opt.Get('hour12').IsUndefined) then
    Obj.HourCycle := IntlNormalizeHourCycle('',
      OptionBool(Opt, 'hour12', True))
  else if S <> '' then
    Obj.HourCycle := IntlNormalizeHourCycle(S,
      LocaleInfo(Obj.Locale).Data.Date.Hour12)
  else
    Obj.HourCycle := IntlNormalizeHourCycle(
      LocaleInfo(Obj.Locale).HourCycle,
      LocaleInfo(Obj.Locale).Data.Date.Hour12);
  Obj.Hour12 := (Obj.HourCycle = 'h11') or (Obj.HourCycle = 'h12');
  Obj.DateStyle := OptionEnum(Opt, 'dateStyle', '',
    'full|long|medium|short', True);
  Obj.TimeStyle := OptionEnum(Opt, 'timeStyle', '',
    'full|long|medium|short', True);
  HasFrac := False;
  Obj.FractionalSecondDigits := OptionFractionalSecondDigits(Opt, HasFrac);
  Obj.WeekdayStyle := OptionEnum(Opt, 'weekday', '',
    'narrow|short|long', True);
  Obj.EraStyle := OptionEnum(Opt, 'era', '', 'narrow|short|long', True);
  S := OptionEnum(Opt, 'year', '', '2-digit|numeric', True);
  Obj.ShowYear := S <> '';
  Obj.Year2Digit := S = '2-digit';
  S := OptionEnum(Opt, 'month', '', '2-digit|numeric|narrow|short|long', True);
  Obj.ShowMonth := S <> '';
  S := OptionEnum(Opt, 'day', '', '2-digit|numeric', True);
  Obj.ShowDay := S <> '';
  S := OptionEnum(Opt, 'hour', '', '2-digit|numeric', True);
  Obj.ShowHour := S <> '';
  S := OptionEnum(Opt, 'minute', '', '2-digit|numeric', True);
  Obj.ShowMinute := S <> '';
  S := OptionEnum(Opt, 'second', '', '2-digit|numeric', True);
  Obj.ShowSecond := S <> '';
  OptionEnum(Opt, 'formatMatcher', '', 'basic|best fit', True);
  HadComponent := Obj.ShowYear or Obj.ShowMonth or Obj.ShowDay or
    Obj.ShowHour or Obj.ShowMinute or Obj.ShowSecond;
  HasDate := Obj.ShowYear or Obj.ShowMonth or Obj.ShowDay;
  if (Obj.DateStyle = '') and (Obj.TimeStyle = '') then
  begin
    if not HasDate and not Obj.ShowHour and not Obj.ShowMinute and
      not Obj.ShowSecond then
    begin
      Obj.ShowYear := True;
      Obj.ShowMonth := True;
      Obj.ShowDay := True;
      Obj.DefaultDatePattern := not HadComponent;
    end;
  end
  else
    Obj.DefaultDatePattern := False;
  Result := Obj;
end;

function TJSIntlSupport.CollatorCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlCollator;
  LocaleArg, OptionsArg: TJSValue;
  Opt: TJSObject;
  Info: TIntlLocaleInfo;
  S: UnicodeString;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlCollator.Create(FHeap, NewTargetPrototype(FCollatorPrototype));
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  Info := LocaleInfo(Obj.Locale);
  S := OptionEnum(Opt, 'sensitivity', 'variant', 'base|accent|variant', True);
  if (S = 'base') or (S = 'accent') then
    Obj.Sensitivity := S
  else
    Obj.Sensitivity := 'variant';
  if (Opt = nil) or Opt.Get('numeric').IsUndefined then
    Obj.Numeric := Info.CollationNumeric
  else
    Obj.Numeric := OptionBool(Opt, 'numeric', False);
  S := OptionEnum(Opt, 'usage', 'sort', 'sort|search', True);
  if S = 'search' then Obj.Usage := 'search' else Obj.Usage := 'sort';
  if (Opt = nil) or Opt.Get('caseFirst').IsUndefined then
    S := LowerCase(Info.CollationCaseFirst)
  else
    S := OptionEnum(Opt, 'caseFirst', 'false', 'upper|lower|false', True);
  if S = 'upper' then Obj.CaseFirst := 'upper'
  else if S = 'lower' then Obj.CaseFirst := 'lower'
  else Obj.CaseFirst := 'false';
  Obj.Collation := LowerCase(
    OptionUnicodeType(Opt, 'collation', 'default'));
  if Obj.Collation = '' then Obj.Collation := 'default';
  Obj.CollationOrder := Info.CollationOrder;
  Result := Obj;
end;

function TJSIntlSupport.PluralRulesCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlPluralRules;
  LocaleArg, OptionsArg: TJSValue;
  Opt: TJSObject;
  S: UnicodeString;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlPluralRules.Create(FHeap, NewTargetPrototype(FPluralRulesPrototype));
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  S := OptionEnum(Opt, 'type', 'cardinal', 'cardinal|ordinal', True);
  if S = 'ordinal' then Obj.RuleType := 'ordinal'
  else Obj.RuleType := 'cardinal';
  Obj.MinimumIntegerDigits := OptionInt(Opt, 'minimumIntegerDigits', 1, 1, 21);
  Obj.MinimumFractionDigits := OptionInt(Opt, 'minimumFractionDigits', 0, 0, 20);
  Obj.MaximumFractionDigits := OptionInt(Opt, 'maximumFractionDigits', 3,
    Obj.MinimumFractionDigits, 20);
  Result := Obj;
end;

// --- INT-CORE: Locale ---

function TJSIntlSupport.LocaleCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlLocale;
  TagArg, OptionsArg, V: TJSValue;
  Opt: TJSObject;
  Tag, Lang, Script, Region, Calendar, Collation, HourCycle, CaseFirst,
    NumberingSystem: UnicodeString;
  Numeric: Boolean;

  procedure FailOpt(const AName: AnsiString);
  begin
    raise EJSThrow.Create('RangeError: invalid value for Intl.Locale option ' +
      AName, nil, 0, 0);
  end;

begin
  TagArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  Tag := TagArg.ToString;
  Opt := OptionsObject(OptionsArg);
  IntlSplitLocaleTag(Tag, Lang, Script, Region, Calendar, Collation,
    HourCycle, CaseFirst, NumberingSystem, Numeric);
  V := OptionRawValue(Opt, 'language');
  if V <> nil then
  begin
    Lang := LowerCase(V.ToString);
    if (Length(Lang) < 2) or (Length(Lang) > 8) or
      not IntlIsAllAsciiAlpha(Lang) then
      FailOpt('language');
  end;
  V := OptionRawValue(Opt, 'script');
  if V <> nil then
  begin
    Script := V.ToString;
    if (Length(Script) <> 4) or not IntlIsAllAsciiAlpha(Script) then
      FailOpt('script');
    Script := IntlTitleCaseAscii(Script);
  end;
  V := OptionRawValue(Opt, 'region');
  if V <> nil then
  begin
    Region := V.ToString;
    if (Length(Region) = 2) and IntlIsAllAsciiAlpha(Region) then
      Region := UpperCase(Region)
    else if (Length(Region) = 3) and IntlIsAllAsciiDigit(Region) then
      // цифровой регион сохраняется как есть
    else
      FailOpt('region');
  end;
  V := OptionRawValue(Opt, 'calendar');
  if V <> nil then
  begin
    Calendar := V.ToString;
    if not IntlIsUnicodeType(Calendar) then
      FailOpt('calendar');
    Calendar := LowerCase(Calendar);
  end;
  V := OptionRawValue(Opt, 'collation');
  if V <> nil then
  begin
    Collation := V.ToString;
    if not IntlIsUnicodeType(Collation) then
      FailOpt('collation');
    Collation := LowerCase(Collation);
  end;
  V := OptionRawValue(Opt, 'numberingSystem');
  if V <> nil then
  begin
    NumberingSystem := V.ToString;
    if not IntlIsUnicodeType(NumberingSystem) then
      FailOpt('numberingSystem');
    NumberingSystem := LowerCase(NumberingSystem);
  end;
  V := OptionRawValue(Opt, 'hourCycle');
  if V <> nil then
  begin
    HourCycle := LowerCase(V.ToString);
    if not IntlAllowedValue('h11|h12|h23|h24', HourCycle) then
      FailOpt('hourCycle');
  end;
  V := OptionRawValue(Opt, 'caseFirst');
  if V <> nil then
  begin
    CaseFirst := LowerCase(V.ToString);
    if not IntlAllowedValue('upper|lower|false', CaseFirst) then
      FailOpt('caseFirst');
  end;
  V := OptionRawValue(Opt, 'numeric');
  if V <> nil then
    Numeric := V.ToBoolean;
  Obj := TJSIntlLocale.Create(FHeap, NewTargetPrototype(FLocalePrototype), 'Intl.Locale');
  Heap.Register(Obj);
  Obj.Language := Lang;
  Obj.Script := Script;
  Obj.Region := Region;
  Obj.Calendar := Calendar;
  Obj.Collation := Collation;
  Obj.HourCycle := HourCycle;
  Obj.CaseFirst := CaseFirst;
  Obj.NumberingSystem := NumberingSystem;
  Obj.Numeric := Numeric;
  IntlBuildLocaleTag(Obj);
  Result := Obj;
end;

function TJSIntlSupport.LocaleGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlLocale;
begin
  if not (AThis is TJSIntlLocale) then
    raise EJSThrow.Create(
      'TypeError: Intl.Locale getter on incompatible receiver', nil, 0, 0);
  Obj := TJSIntlLocale(AThis);
  case PtrInt(AUserData) of
    0: Result := Heap.NewString(Obj.Language);
    1: if Obj.Script = '' then Result := Heap.Undefined
       else Result := Heap.NewString(Obj.Script);
    2: if Obj.Region = '' then Result := Heap.Undefined
       else Result := Heap.NewString(Obj.Region);
    3: Result := Heap.NewString(Obj.BaseName);
    4: if Obj.Calendar = '' then Result := Heap.Undefined
       else Result := Heap.NewString(Obj.Calendar);
    5: if Obj.CaseFirst = '' then Result := Heap.Undefined
       else Result := Heap.NewString(Obj.CaseFirst);
    6: if Obj.Collation = '' then Result := Heap.Undefined
       else Result := Heap.NewString(Obj.Collation);
    7: if Obj.HourCycle = '' then Result := Heap.Undefined
       else Result := Heap.NewString(Obj.HourCycle);
    8: if Obj.NumberingSystem = '' then Result := Heap.Undefined
       else Result := Heap.NewString(Obj.NumberingSystem);
    9: Result := Heap.NewBoolean(Obj.Numeric);
  else
    Result := Heap.Undefined;
  end;
end;

function TJSIntlSupport.LocaleToString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlLocale) then
    raise EJSThrow.Create(
      'TypeError: Intl.Locale.toString on incompatible receiver', nil, 0, 0);
  Result := Heap.NewString(TJSIntlLocale(AThis).Tag);
end;

function TJSIntlSupport.LocaleSelfMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlLocale) then
    raise EJSThrow.Create(
      'TypeError: Intl.Locale method on incompatible receiver', nil, 0, 0);
  Result := AThis;
end;

// --- INT-CORE: RelativeTimeFormat ---

function TJSIntlSupport.RelativeTimeFormatCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlRelativeTimeFormat;
  Opt: TJSObject;
  LocaleArg, OptionsArg: TJSValue;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlRelativeTimeFormat.Create(FHeap,
    NewTargetPrototype(FRelativeTimeFormatPrototype), 'Intl.RelativeTimeFormat');
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  Obj.Numeric := OptionEnum(Opt, 'numeric', 'always', 'always|auto', True);
  Obj.Style := OptionEnum(Opt, 'style', 'long', 'long|short|narrow', True);
  Result := Obj;
end;

function TJSIntlSupport.RelativeTimeFormatMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlRelativeTimeFormat;
  N: Double;
  UnitStr: UnicodeString;
begin
  if not (AThis is TJSIntlRelativeTimeFormat) then
    raise EJSThrow.Create(
      'TypeError: RelativeTimeFormat.format on incompatible receiver',
      nil, 0, 0);
  Obj := TJSIntlRelativeTimeFormat(AThis);
  N := ArgAt(AArgs, 0, Heap.Undefined).ToNumber;
  UnitStr := IntlEnumStringValue(
    ArgAt(AArgs, 1, Heap.Undefined).ToString, 'unit',
    'year|quarter|month|week|day|hour|minute|second', True);
  Result := Heap.NewString(IntlRelativeTimePattern(N, UnitStr, Obj.Numeric,
    Obj.Locale));
end;

function TJSIntlSupport.RelativeTimeFormatParts(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlRelativeTimeFormat;
  N: Double;
  UnitStr: UnicodeString;
  S: UnicodeString;
  Arr: TJSArray;
begin
  if not (AThis is TJSIntlRelativeTimeFormat) then
    raise EJSThrow.Create(
      'TypeError: RelativeTimeFormat.formatToParts on incompatible receiver',
      nil, 0, 0);
  Obj := TJSIntlRelativeTimeFormat(AThis);
  N := ArgAt(AArgs, 0, Heap.Undefined).ToNumber;
  UnitStr := IntlEnumStringValue(
    ArgAt(AArgs, 1, Heap.Undefined).ToString, 'unit',
    'year|quarter|month|week|day|hour|minute|second', True);
  S := IntlRelativeTimePattern(N, UnitStr, Obj.Numeric, Obj.Locale);
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  AppendArrayValue(Heap, Arr, IntlNewPartObject(Heap, 'literal', S));
  Result := Arr;
end;

// --- INT-CORE: ListFormat ---

function TJSIntlSupport.ListFormatCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlListFormat;
  Opt: TJSObject;
  LocaleArg, OptionsArg: TJSValue;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlListFormat.Create(FHeap, NewTargetPrototype(FListFormatPrototype),
    'Intl.ListFormat');
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  Obj.ListType := OptionEnum(Opt, 'type', 'conjunction',
    'conjunction|disjunction|unit', True);
  Obj.Style := OptionEnum(Opt, 'style', 'long', 'long|short|narrow', True);
  Result := Obj;
end;

function TJSIntlSupport.ListFormatMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlListFormat;
  V, LV: TJSValue;
  Items: TStringList;
  I, Count: Integer;
  LenN: Double;
  S: UnicodeString;
begin
  if not (AThis is TJSIntlListFormat) then
    raise EJSThrow.Create(
      'TypeError: ListFormat.format on incompatible receiver', nil, 0, 0);
  Obj := TJSIntlListFormat(AThis);
  V := ArgAt(AArgs, 0, Heap.Undefined);
  Items := TStringList.Create;
  try
    if V.IsObject then
    begin
      LV := TJSObject(V).Get('length');
      Count := 0;
      if not LV.IsUndefined then
      begin
        LenN := LV.ToNumber;
        if not IsNaN(LenN) and (LenN > 0) then
        begin
          if LenN > 1000000 then
            Count := 1000000
          else
            Count := Trunc(LenN);
        end;
      end;
      for I := 0 to Count - 1 do
        Items.Add(TJSObject(V).Get(UnicodeString(IntToStr(I))).ToString);
    end
    else if V.IsString then
    begin
      S := V.StringValue;
      for I := 1 to Length(S) do
        Items.Add(Copy(S, I, 1));
    end
    else
      raise EJSThrow.Create(
        'TypeError: Intl.ListFormat list is not iterable', nil, 0, 0);
    Result := Heap.NewString(IntlListFormatPattern(Items, Obj.ListType,
      Obj.Style, Obj.Locale));
  finally
    Items.Free;
  end;
end;

function TJSIntlSupport.ListFormatParts(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Text: TJSValue;
  Arr: TJSArray;
begin
  Text := ListFormatMethod(AThis, AArgs, nil);
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  AppendArrayValue(Heap, Arr,
    IntlNewPartObject(Heap, 'literal', Text.ToString));
  Result := Arr;
end;

// --- INT-CORE: DisplayNames ---

function TJSIntlSupport.DisplayNamesCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlDisplayNames;
  Opt: TJSObject;
  LocaleArg, OptionsArg: TJSValue;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  if (Opt = nil) or Opt.Get('type').IsUndefined then
    raise EJSThrow.Create(
      'TypeError: Intl.DisplayNames requires options.type', nil, 0, 0);
  Obj := TJSIntlDisplayNames.Create(FHeap, NewTargetPrototype(FDisplayNamesPrototype),
    'Intl.DisplayNames');
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  Obj.DisplayType := OptionEnum(Opt, 'type', '',
    'language|region|script|currency', True);
  Obj.Style := OptionEnum(Opt, 'style', 'long', 'long|short|narrow', True);
  Obj.Fallback := OptionEnum(Opt, 'fallback', 'code', 'code|none', True);
  Obj.LanguageDisplay := OptionEnum(Opt, 'languageDisplay', 'dialect',
    'dialect|standard', True);
  Result := Obj;
end;

function TJSIntlSupport.DisplayNamesOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlDisplayNames;
  Code, R: UnicodeString;
begin
  if not (AThis is TJSIntlDisplayNames) then
    raise EJSThrow.Create(
      'TypeError: DisplayNames.of on incompatible receiver', nil, 0, 0);
  Obj := TJSIntlDisplayNames(AThis);
  Code := ArgAt(AArgs, 0, Heap.Undefined).ToString;
  if Obj.DisplayType = 'language' then
    R := IntlDisplayNameLanguage(Code)
  else if Obj.DisplayType = 'region' then
    R := IntlDisplayNameRegion(Code)
  else if Obj.DisplayType = 'currency' then
    R := IntlDisplayNameCurrency(Code)
  else
    R := IntlDisplayNameScript(Code);
  if (Obj.Fallback = 'none') and (R = Code) then
    Result := Heap.Undefined
  else
    Result := Heap.NewString(R);
end;

// --- INT-CORE: Segmenter / Segments ---

constructor TJSIntlSegments.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Intl.Segments');
  Items := TStringList.Create;
  Index := 0;
end;

destructor TJSIntlSegments.Destroy;
begin
  Items.Free;
  inherited Destroy;
end;

function TJSIntlSupport.SegmenterCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlSegmenter;
  Opt: TJSObject;
  LocaleArg, OptionsArg: TJSValue;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlSegmenter.Create(FHeap, NewTargetPrototype(FSegmenterPrototype),
    'Intl.Segmenter');
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  Obj.Granularity := OptionEnum(Opt, 'granularity', 'grapheme',
    'grapheme|word|sentence', True);
  Result := Obj;
end;

function TJSIntlSupport.SegmenterGranularityGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlSegmenter) then
    raise EJSThrow.Create(
      'TypeError: Segmenter.granularity on incompatible receiver', nil, 0, 0);
  Result := Heap.NewString(TJSIntlSegmenter(AThis).Granularity);
end;

function TJSIntlSupport.SegmenterSegment(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlSegmenter;
  Seg: TJSIntlSegments;
  Text: UnicodeString;
  Temp: TStringList;
begin
  if not (AThis is TJSIntlSegmenter) then
    raise EJSThrow.Create(
      'TypeError: Segmenter.segment on incompatible receiver', nil, 0, 0);
  Obj := TJSIntlSegmenter(AThis);
  Text := ArgAt(AArgs, 0, Heap.Undefined).ToString;
  Seg := TJSIntlSegments.Create(FHeap, FSegmentsPrototype);
  Heap.Register(Seg);
  Seg.Input := Text;
  Seg.Granularity := Obj.Granularity;
  Seg.Index := 0;
  if Obj.Granularity = 'word' then
    Temp := IntlSegmentWord(Text)
  else if Obj.Granularity = 'sentence' then
    Temp := IntlSegmentSentence(Text)
  else
    Temp := IntlSegmentGrapheme(Text);
  Seg.Items.Free;
  Seg.Items := Temp;
  Result := Seg;
end;

function TJSIntlSupport.SegmentsNext(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Seg: TJSIntlSegments;
  Res, Val: TJSObject;
  Offset, I: Integer;
begin
  if not (AThis is TJSIntlSegments) then
    raise EJSThrow.Create(
      'TypeError: Segments.next on incompatible receiver', nil, 0, 0);
  Seg := TJSIntlSegments(AThis);
  Res := Heap.NewObject(Heap.ObjectPrototype);
  if Seg.Index >= Seg.Items.Count then
  begin
    Res.DefineDataProperty('value', Heap.Undefined, True, True, True);
    Res.DefineDataProperty('done', Heap.NewBoolean(True), True, True, True);
    Exit(Res);
  end;
  Offset := 0;
  for I := 0 to Seg.Index - 1 do
    Inc(Offset, Length(Seg.Items[I]));
  Val := Heap.NewObject(Heap.ObjectPrototype);
  Val.DefineDataProperty('segment',
    Heap.NewString(Seg.Items[Seg.Index]), True, True, True);
  Val.DefineDataProperty('index', Heap.NewNumber(Offset), True, True, True);
  Val.DefineDataProperty('input', Heap.NewString(Seg.Input), True, True, True);
  Inc(Seg.Index);
  Res.DefineDataProperty('value', Val, True, True, True);
  Res.DefineDataProperty('done', Heap.NewBoolean(False), True, True, True);
  Result := Res;
end;

function TJSIntlSupport.SegmentsIteratorSelf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlSegments) then
    raise EJSThrow.Create(
      'TypeError: Segments iterator on incompatible receiver', nil, 0, 0);
  TJSIntlSegments(AThis).Index := 0;
  Result := AThis;
end;

function TJSIntlSupport.SegmentsContaining(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Seg: TJSIntlSegments;
  N: Double;
  Idx, Offset, I, Len: Integer;
  Val: TJSObject;
begin
  if not (AThis is TJSIntlSegments) then
    raise EJSThrow.Create(
      'TypeError: Segments.containing on incompatible receiver', nil, 0, 0);
  Seg := TJSIntlSegments(AThis);
  N := ArgAt(AArgs, 0, Heap.Undefined).ToNumber;
  if IsNaN(N) or IsInfinite(N) or (N < 0) or
    (N >= Length(Seg.Input)) then
    Exit(Heap.Undefined);
  Idx := Trunc(N);
  Offset := 0;
  for I := 0 to Seg.Items.Count - 1 do
  begin
    Len := Length(Seg.Items[I]);
    if (Idx >= Offset) and (Idx < Offset + Len) then
    begin
      Val := Heap.NewObject(Heap.ObjectPrototype);
      Val.DefineDataProperty('segment', Heap.NewString(Seg.Items[I]),
        True, True, True);
      Val.DefineDataProperty('index', Heap.NewNumber(Offset), True, True, True);
      Val.DefineDataProperty('input', Heap.NewString(Seg.Input), True, True,
        True);
      Exit(Val);
    end;
    Inc(Offset, Len);
  end;
  Result := Heap.Undefined;
end;

// --- INT-CORE: DurationFormat ---

procedure IntlReadDurationValue(const AValue: TJSValue;
  out ADur: TIntlDurationValue);
var
  O: TJSObject;
  V: TJSValue;

  procedure ReadField(const AName: UnicodeString; out AHas: Boolean;
    out AVal: Double);
  begin
    AHas := False;
    AVal := 0;
    V := O.Get(AName);
    if not V.IsUndefined then
    begin
      AHas := True;
      AVal := V.ToNumber;
    end;
  end;

begin
  FillChar(ADur, SizeOf(ADur), 0);
  if not AValue.IsObject then
    raise EJSThrow.Create(
      'TypeError: Intl.DurationFormat duration must be an object', nil, 0, 0);
  O := TJSObject(AValue);
  ReadField('years', ADur.HasYears, ADur.Years);
  ReadField('months', ADur.HasMonths, ADur.Months);
  ReadField('weeks', ADur.HasWeeks, ADur.Weeks);
  ReadField('days', ADur.HasDays, ADur.Days);
  ReadField('hours', ADur.HasHours, ADur.Hours);
  ReadField('minutes', ADur.HasMinutes, ADur.Minutes);
  ReadField('seconds', ADur.HasSeconds, ADur.Seconds);
  ReadField('milliseconds', ADur.HasMilliseconds, ADur.Milliseconds);
end;

function TJSIntlSupport.DurationFormatCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlDurationFormat;
  Opt: TJSObject;
  LocaleArg, OptionsArg: TJSValue;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlDurationFormat.Create(FHeap, NewTargetPrototype(FDurationFormatPrototype),
    'Intl.DurationFormat');
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  OptionEnum(Opt, 'localeMatcher', 'best fit', 'lookup|best fit', True);
  Obj.Style := OptionEnum(Opt, 'style', 'short',
    'long|short|narrow|digital', True);
  Obj.NumberingSystem := IntlNormalizeNumberingSystem(
    OptionUnicodeType(Opt, 'numberingSystem',
      LocaleInfo(Obj.Locale).NumberingSystem));
  Result := Obj;
end;

function TJSIntlSupport.DurationFormatMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlDurationFormat;
  Dur: TIntlDurationValue;
begin
  if not (AThis is TJSIntlDurationFormat) then
    raise EJSThrow.Create(
      'TypeError: DurationFormat.format on incompatible receiver', nil, 0, 0);
  Obj := TJSIntlDurationFormat(AThis);
  IntlReadDurationValue(ArgAt(AArgs, 0, Heap.Undefined), Dur);
  Result := Heap.NewString(IntlDurationFormatPattern(Dur, Obj.Style,
    Obj.Locale));
end;

function TJSIntlSupport.DurationFormatParts(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlDurationFormat;
  Dur: TIntlDurationValue;
  S: UnicodeString;
  Arr: TJSArray;
begin
  if not (AThis is TJSIntlDurationFormat) then
    raise EJSThrow.Create(
      'TypeError: DurationFormat.formatToParts on incompatible receiver',
      nil, 0, 0);
  Obj := TJSIntlDurationFormat(AThis);
  IntlReadDurationValue(ArgAt(AArgs, 0, Heap.Undefined), Dur);
  S := IntlDurationFormatPattern(Dur, Obj.Style, Obj.Locale);
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  AppendArrayValue(Heap, Arr, IntlNewPartObject(Heap, 'literal', S));
  Result := Arr;
end;

// --- INT-CORE-2: Intl.supportedValuesOf ---

function TJSIntlSupport.SupportedValuesOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: UnicodeString;
  L: TStringList;
  Arr: TJSArray;
  I: Integer;
begin
  Kind := ArgAt(AArgs, 0, Heap.Undefined).ToString;
  if not IntlAllowedValue(
    'calendar|collation|currency|numberingSystem|timeZone|unit', Kind) then
    raise EJSThrow.Create(
      'RangeError: invalid kind for Intl.supportedValuesOf', nil, 0, 0);
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  L := IntlSupportedValuesOf(Kind);
  try
    for I := 0 to L.Count - 1 do
      AppendArrayValue(FHeap, Arr, Heap.NewString(L[I]));
  finally
    L.Free;
  end;
  Result := Arr;
end;

function TJSIntlSupport.FormatGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis is TJSIntlNumberFormat then
    Result := TJSIntlBoundFunction.Create(FHeap, 'format', 1, AThis,
      ibkNumberFormat)
  else if AThis is TJSIntlDateTimeFormat then
    Result := TJSIntlBoundFunction.Create(FHeap, 'format', 1, AThis,
      ibkDateFormat)
  else
    raise EJSThrow.Create('TypeError: Intl format getter on incompatible receiver',
      nil, 0, 0);
end;

function TJSIntlSupport.CompareGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlCollator) then
    raise EJSThrow.Create('TypeError: Collator.compare getter on incompatible receiver',
      nil, 0, 0);
  Result := TJSIntlBoundFunction.Create(FHeap, 'compare', 2, AThis,
    ibkCollatorCompare);
end;

function TJSIntlSupport.FormatToParts(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis is TJSIntlNumberFormat then
    Result := TJSIntlNumberFormat(AThis).FormatParts(ArgAt(AArgs, 0,
      Heap.Undefined))
  else if AThis is TJSIntlDateTimeFormat then
    Result := TJSIntlDateTimeFormat(AThis).FormatParts(ArgAt(AArgs, 0,
      Heap.Undefined))
  else
    raise EJSThrow.Create('TypeError: formatToParts on incompatible receiver',
      nil, 0, 0);
end;

function TJSIntlSupport.NumberFormatFormatRange(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlNumberFormat) then
    raise EJSThrow.Create(
      'TypeError: NumberFormat.formatRange on incompatible receiver',
      nil, 0, 0);
  Result := Heap.NewString(TJSIntlNumberFormat(AThis).FormatRange(
    ArgAt(AArgs, 0, Heap.Undefined), ArgAt(AArgs, 1, Heap.Undefined)));
end;

function TJSIntlSupport.NumberFormatFormatRangeToParts(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlNumberFormat) then
    raise EJSThrow.Create(
      'TypeError: NumberFormat.formatRangeToParts on incompatible receiver',
      nil, 0, 0);
  Result := TJSIntlNumberFormat(AThis).FormatRangeParts(
    ArgAt(AArgs, 0, Heap.Undefined), ArgAt(AArgs, 1, Heap.Undefined));
end;

function TJSIntlSupport.DateTimeFormatFormatRange(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlDateTimeFormat) then
    raise EJSThrow.Create(
      'TypeError: DateTimeFormat.formatRange on incompatible receiver',
      nil, 0, 0);
  Result := Heap.NewString(TJSIntlDateTimeFormat(AThis).FormatRange(
    ArgAt(AArgs, 0, Heap.Undefined), ArgAt(AArgs, 1, Heap.Undefined)));
end;

function TJSIntlSupport.DateTimeFormatFormatRangeToParts(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSIntlDateTimeFormat) then
    raise EJSThrow.Create(
      'TypeError: DateTimeFormat.formatRangeToParts on incompatible receiver',
      nil, 0, 0);
  Result := TJSIntlDateTimeFormat(AThis).FormatRangeParts(
    ArgAt(AArgs, 0, Heap.Undefined), ArgAt(AArgs, 1, Heap.Undefined));
end;

function TJSIntlSupport.Select(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis is TJSIntlPluralRules then
    Result := Heap.NewString(TJSIntlPluralRules(AThis).SelectValue(
      ArgAt(AArgs, 0, Heap.Undefined)))
  else
    raise EJSThrow.Create('TypeError: PluralRules.select on incompatible receiver',
      nil, 0, 0);
end;

function TJSIntlSupport.SelectRange(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis is TJSIntlPluralRules then
    Result := Heap.NewString(TJSIntlPluralRules(AThis).SelectRangeValue(
      ArgAt(AArgs, 0, Heap.Undefined), ArgAt(AArgs, 1, Heap.Undefined)))
  else
    raise EJSThrow.Create(
      'TypeError: PluralRules.selectRange on incompatible receiver',
      nil, 0, 0);
end;

function TJSIntlSupport.ResolveOptions(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  O: TJSObject;
begin
  O := Heap.NewObject(Heap.ObjectPrototype);
  if AThis is TJSIntlNumberFormat then
  begin
    O.DefineDataProperty('locale', Heap.NewString(TJSIntlNumberFormat(AThis).Locale),
      True, True, True);
    O.DefineDataProperty('numberingSystem', Heap.NewString(
      TJSIntlNumberFormat(AThis).NumberingSystem), True, True, True);
    O.DefineDataProperty('useGrouping', Heap.NewBoolean(
      TJSIntlNumberFormat(AThis).UseGrouping), True, True, True);
    O.DefineDataProperty('minimumIntegerDigits', Heap.NewNumber(
      TJSIntlNumberFormat(AThis).MinimumIntegerDigits), True, True, True);
    O.DefineDataProperty('minimumFractionDigits', Heap.NewNumber(
      TJSIntlNumberFormat(AThis).MinimumFractionDigits), True, True, True);
    O.DefineDataProperty('maximumFractionDigits', Heap.NewNumber(
      TJSIntlNumberFormat(AThis).MaximumFractionDigits), True, True, True);
    O.DefineDataProperty('notation', Heap.NewString(
      TJSIntlNumberFormat(AThis).Notation), True, True, True);
    if TJSIntlNumberFormat(AThis).Notation = 'compact' then
      O.DefineDataProperty('compactDisplay', Heap.NewString(
        TJSIntlNumberFormat(AThis).CompactDisplay), True, True, True);
    if TJSIntlNumberFormat(AThis).Style = insPercent then
      O.DefineDataProperty('style', Heap.NewString('percent'), True, True, True)
    else if TJSIntlNumberFormat(AThis).Style = insCurrency then
    begin
      O.DefineDataProperty('style', Heap.NewString('currency'), True, True, True);
      O.DefineDataProperty('currency', Heap.NewString(
        TJSIntlNumberFormat(AThis).Currency), True, True, True);
      O.DefineDataProperty('currencyDisplay', Heap.NewString(
        TJSIntlNumberFormat(AThis).CurrencyDisplay), True, True, True);
      O.DefineDataProperty('currencySign', Heap.NewString(
        TJSIntlNumberFormat(AThis).CurrencySign), True, True, True);
    end
    else if TJSIntlNumberFormat(AThis).Style = insUnit then
      O.DefineDataProperty('style', Heap.NewString('unit'), True, True, True)
    else
      O.DefineDataProperty('style', Heap.NewString('decimal'), True, True, True);
    if TJSIntlNumberFormat(AThis).Style = insUnit then
    begin
      O.DefineDataProperty('unit', Heap.NewString(
        TJSIntlNumberFormat(AThis).UnitCode), True, True, True);
      O.DefineDataProperty('unitDisplay', Heap.NewString(
        TJSIntlNumberFormat(AThis).UnitDisplay), True, True, True);
    end;
    if TJSIntlNumberFormat(AThis).MinimumSignificantDigits > 0 then
    begin
      O.DefineDataProperty('minimumSignificantDigits', Heap.NewNumber(
        TJSIntlNumberFormat(AThis).MinimumSignificantDigits), True, True, True);
      O.DefineDataProperty('maximumSignificantDigits', Heap.NewNumber(
        TJSIntlNumberFormat(AThis).MaximumSignificantDigits), True, True, True);
    end;
    O.DefineDataProperty('signDisplay', Heap.NewString(
      TJSIntlNumberFormat(AThis).SignDisplay), True, True, True);
  end
  else if AThis is TJSIntlDateTimeFormat then
  begin
    O.DefineDataProperty('locale', Heap.NewString(TJSIntlDateTimeFormat(AThis).Locale),
      True, True, True);
    O.DefineDataProperty('timeZone', Heap.NewString(TJSIntlDateTimeFormat(AThis).TimeZone),
      True, True, True);
    O.DefineDataProperty('calendar', Heap.NewString(
      TJSIntlDateTimeFormat(AThis).Calendar), True, True, True);
    O.DefineDataProperty('hourCycle', Heap.NewString(
      TJSIntlDateTimeFormat(AThis).HourCycle), True, True, True);
    O.DefineDataProperty('hour12', Heap.NewBoolean(TJSIntlDateTimeFormat(AThis).Hour12),
      True, True, True);
    if TJSIntlDateTimeFormat(AThis).DateStyle <> '' then
      O.DefineDataProperty('dateStyle', Heap.NewString(
        TJSIntlDateTimeFormat(AThis).DateStyle), True, True, True);
    if TJSIntlDateTimeFormat(AThis).TimeStyle <> '' then
      O.DefineDataProperty('timeStyle', Heap.NewString(
        TJSIntlDateTimeFormat(AThis).TimeStyle), True, True, True);
    if TJSIntlDateTimeFormat(AThis).FractionalSecondDigits >= 0 then
      O.DefineDataProperty('fractionalSecondDigits', Heap.NewNumber(
        TJSIntlDateTimeFormat(AThis).FractionalSecondDigits), True, True, True);
    if TJSIntlDateTimeFormat(AThis).WeekdayStyle <> '' then
      O.DefineDataProperty('weekday', Heap.NewString(
        TJSIntlDateTimeFormat(AThis).WeekdayStyle), True, True, True);
    if TJSIntlDateTimeFormat(AThis).EraStyle <> '' then
      O.DefineDataProperty('era', Heap.NewString(
        TJSIntlDateTimeFormat(AThis).EraStyle), True, True, True);
  end
  else if AThis is TJSIntlCollator then
  begin
    O.DefineDataProperty('locale', Heap.NewString(TJSIntlCollator(AThis).Locale),
      True, True, True);
    O.DefineDataProperty('sensitivity', Heap.NewString(TJSIntlCollator(AThis).Sensitivity),
      True, True, True);
    O.DefineDataProperty('numeric', Heap.NewBoolean(TJSIntlCollator(AThis).Numeric),
      True, True, True);
    O.DefineDataProperty('usage', Heap.NewString(TJSIntlCollator(AThis).Usage),
      True, True, True);
    O.DefineDataProperty('caseFirst', Heap.NewString(TJSIntlCollator(AThis).CaseFirst),
      True, True, True);
    O.DefineDataProperty('collation', Heap.NewString(TJSIntlCollator(AThis).Collation),
      True, True, True);
  end
  else if AThis is TJSIntlPluralRules then
  begin
    O.DefineDataProperty('locale', Heap.NewString(TJSIntlPluralRules(AThis).Locale),
      True, True, True);
    O.DefineDataProperty('type', Heap.NewString(TJSIntlPluralRules(AThis).RuleType),
      True, True, True);
    O.DefineDataProperty('minimumIntegerDigits', Heap.NewNumber(
      TJSIntlPluralRules(AThis).MinimumIntegerDigits), True, True, True);
    O.DefineDataProperty('minimumFractionDigits', Heap.NewNumber(
      TJSIntlPluralRules(AThis).MinimumFractionDigits), True, True, True);
    O.DefineDataProperty('maximumFractionDigits', Heap.NewNumber(
      TJSIntlPluralRules(AThis).MaximumFractionDigits), True, True, True);
  end
  else if AThis is TJSIntlRelativeTimeFormat then
  begin
    O.DefineDataProperty('locale', Heap.NewString(
      TJSIntlRelativeTimeFormat(AThis).Locale), True, True, True);
    O.DefineDataProperty('style', Heap.NewString(
      TJSIntlRelativeTimeFormat(AThis).Style), True, True, True);
    O.DefineDataProperty('numeric', Heap.NewString(
      TJSIntlRelativeTimeFormat(AThis).Numeric), True, True, True);
    O.DefineDataProperty('numberingSystem', Heap.NewString('latn'),
      True, True, True);
  end
  else if AThis is TJSIntlListFormat then
  begin
    O.DefineDataProperty('locale', Heap.NewString(
      TJSIntlListFormat(AThis).Locale), True, True, True);
    O.DefineDataProperty('type', Heap.NewString(
      TJSIntlListFormat(AThis).ListType), True, True, True);
    O.DefineDataProperty('style', Heap.NewString(
      TJSIntlListFormat(AThis).Style), True, True, True);
  end
  else if AThis is TJSIntlDisplayNames then
  begin
    O.DefineDataProperty('locale', Heap.NewString(
      TJSIntlDisplayNames(AThis).Locale), True, True, True);
    O.DefineDataProperty('type', Heap.NewString(
      TJSIntlDisplayNames(AThis).DisplayType), True, True, True);
    O.DefineDataProperty('style', Heap.NewString(
      TJSIntlDisplayNames(AThis).Style), True, True, True);
    O.DefineDataProperty('fallback', Heap.NewString(
      TJSIntlDisplayNames(AThis).Fallback), True, True, True);
    O.DefineDataProperty('languageDisplay', Heap.NewString(
      TJSIntlDisplayNames(AThis).LanguageDisplay), True, True, True);
  end
  else if AThis is TJSIntlSegmenter then
  begin
    O.DefineDataProperty('locale', Heap.NewString(
      TJSIntlSegmenter(AThis).Locale), True, True, True);
    O.DefineDataProperty('granularity', Heap.NewString(
      TJSIntlSegmenter(AThis).Granularity), True, True, True);
  end
  else if AThis is TJSIntlDurationFormat then
  begin
    O.DefineDataProperty('locale', Heap.NewString(
      TJSIntlDurationFormat(AThis).Locale), True, True, True);
    O.DefineDataProperty('style', Heap.NewString(
      TJSIntlDurationFormat(AThis).Style), True, True, True);
    O.DefineDataProperty('numberingSystem', Heap.NewString(
      TJSIntlDurationFormat(AThis).NumberingSystem), True, True, True);
  end
  else
    raise EJSThrow.Create('TypeError: resolvedOptions on incompatible receiver',
      nil, 0, 0);
  Result := O;
end;

procedure TJSIntlSupport.AddBuiltinLocales;
var
  Names: array[0..5] of UnicodeString;
  I: Integer;
begin
  Names[0] := 'en-US';
  Names[1] := 'ru-RU';
  Names[2] := 'de-DE';
  Names[3] := 'fr-FR';
  Names[4] := 'tr-TR';
  Names[5] := 'be-BY';
  for I := 0 to High(Names) do
    FLocales.Add(TIntlLocaleInfo.Create(Names[I],
      IntlLocaleDataFor(Names[I])));
end;

function TJSIntlSupport.FindLocale(const AName: UnicodeString): TIntlLocaleInfo;
var
  I: Integer;
begin
  for I := 0 to FLocales.Count - 1 do
    if SameText(TIntlLocaleInfo(FLocales.Items[I]).Name, AName) then
      Exit(TIntlLocaleInfo(FLocales.Items[I]));
  Result := nil;
end;

function TJSIntlSupport.FindLocaleByLanguage(
  const AName: UnicodeString): TIntlLocaleInfo;
var
  I: Integer;
  Lang, Candidate: UnicodeString;
begin
  Lang := AName;
  if Pos('-', Lang) > 0 then
    Lang := Copy(Lang, 1, Pos('-', Lang) - 1);
  if Lang = '' then
    Exit(nil);
  for I := 0 to FLocales.Count - 1 do
  begin
    Candidate := TIntlLocaleInfo(FLocales.Items[I]).Name;
    if Pos('-', Candidate) > 0 then
      Candidate := Copy(Candidate, 1, Pos('-', Candidate) - 1);
    if SameText(Candidate, Lang) then
      Exit(TIntlLocaleInfo(FLocales.Items[I]));
  end;
  Result := nil;
end;

function TJSIntlSupport.LocaleInfo(const AName: UnicodeString): TIntlLocaleInfo;
begin
  Result := FindLocale(AName);
  if Result = nil then
    Result := FindLocaleByLanguage(AName);
  if Result = nil then
    Result := FindLocale(FDefaultLocale);
  if Result = nil then
    Result := FindLocale('en-US');
end;

function TJSIntlSupport.LocaleSupported(const AName: UnicodeString): Boolean;
begin
  Result := FindLocale(IntlCanonicalLocale(AName)) <> nil;
end;

function TJSIntlSupport.ResolveLocale(const AName: UnicodeString): UnicodeString;
var
  C: UnicodeString;
  Info: TIntlLocaleInfo;
begin
  if AName = '' then
    C := FDefaultLocale
  else
    C := IntlCanonicalLocale(AName);
  Info := FindLocale(C);
  if Info <> nil then
    Exit(Info.Name);
  Info := FindLocaleByLanguage(C);
  if Info <> nil then
    Exit(Info.Name);
  Info := FindLocale(FDefaultLocale);
  if Info <> nil then
    Exit(Info.Name);
  Result := 'en-US';
end;

// Устанавливает локаль по умолчанию только из уже зарегистрированных;
// неизвестная локаль — EInvalidOp, чтобы хост не получил неожиданный fallback.
// EN: Sets the default locale from registered locales only.
procedure TJSIntlSupport.CopyLocalesFrom(ASource: TJSIntlSupport);
var
  I, J: Integer;
  Src, Dst: TIntlLocaleInfo;
begin
  if (ASource = nil) or (ASource = Self) then
    Exit;
  for I := 0 to FLocales.Count - 1 do
    TObject(FLocales.Items[I]).Free;
  FLocales.Clear;
  for I := 0 to ASource.FLocales.Count - 1 do
  begin
    Src := TIntlLocaleInfo(ASource.FLocales.Items[I]);
    Dst := TIntlLocaleInfo.Create(Src.Name, Src.Data);
    Dst.NumberingSystem := Src.NumberingSystem;
    Dst.Calendar := Src.Calendar;
    Dst.HourCycle := Src.HourCycle;
    Dst.Currencies.Assign(Src.Currencies);
    for J := 0 to High(Dst.PluralCardinal) do
    begin
      Dst.PluralCardinal[J] := Src.PluralCardinal[J];
      Dst.PluralOrdinal[J] := Src.PluralOrdinal[J];
    end;
    Dst.CollationOrder := Src.CollationOrder;
    Dst.CollationCaseFirst := Src.CollationCaseFirst;
    Dst.CollationNumeric := Src.CollationNumeric;
    FLocales.Add(Dst);
  end;
  FDefaultLocale := ASource.FDefaultLocale;
end;

procedure TJSIntlSupport.SetDefaultLocale(const AName: UnicodeString);
var
  C: UnicodeString;
  Info: TIntlLocaleInfo;
begin
  if AName = '' then
    raise EInvalidOp.Create('IntlDefaultLocale: locale name is empty');
  C := IntlCanonicalLocale(AName);
  Info := FindLocale(C);
  if Info = nil then
    Info := FindLocaleByLanguage(C);
  if Info = nil then
    raise EInvalidOp.Create('IntlDefaultLocale: locale is not registered: ' +
      UnicodeString(AName));
  FDefaultLocale := Info.Name;
end;

function TJSIntlSupport.GetDefaultLocale: UnicodeString;
begin
  Result := FDefaultLocale;
end;

// Заполняет набор plural-правил из параметров и валидирует синтаксис
// условий (подмножество CLDR); ошибка — RangeError.
// EN: Fills a plural rule set from params and validates condition syntax;
// syntax errors raise a JS RangeError.
procedure IntlFillPluralRuleSet(out ARules: TIntlPluralRuleSet;
  const AParams: TJSIntlPluralRuleParams);
  procedure Put(ACategory: TIntlPluralCategory; const ACondition: UnicodeString);
  begin
    if Trim(ACondition) = '' then
      Exit;
    if not IntlValidatePluralRule(ACondition) then
      raise EJSThrow.Create('RangeError: invalid Intl plural rule for ' +
        AnsiString(IntlPluralCategoryName(ACategory)), nil, 0, 0);
    ARules[Ord(ACategory)].Enabled := True;
    ARules[Ord(ACategory)].Condition := ACondition;
  end;
var
  I: Integer;
begin
  for I := 0 to High(ARules) do
  begin
    ARules[I].Enabled := False;
    ARules[I].Condition := '';
  end;
  Put(ipcZero, AParams.Zero);
  Put(ipcOne, AParams.One);
  Put(ipcTwo, AParams.Two);
  Put(ipcFew, AParams.Few);
  Put(ipcMany, AParams.Many);
  Put(ipcOther, AParams.Other);
end;

function IntlNormalizeCaseFirst(const AValue: UnicodeString): UnicodeString;
var
  S: UnicodeString;
begin
  S := LowerCase(AValue);
  if (S = 'upper') or (S = 'lower') then
    Result := S
  else
    Result := 'false';
end;

// Программная регистрация/замена локали в per-engine реестре; пустые
// строковые поля сохраняют en-US defaults, булевы применяются как заданы.
// EN: Programmatically registers/replaces a locale in the per-engine registry.
procedure TJSIntlSupport.RegisterLocale(const ALocale: UnicodeString;
  const AParams: TJSIntlLocaleParams);
var
  C: UnicodeString;
  Info, Old: TIntlLocaleInfo;
  Data: TIntlLocaleData;
begin
  if Trim(ALocale) = '' then
    raise EJSThrow.Create('TypeError: Intl locale name is empty', nil, 0, 0);
  C := IntlCanonicalLocale(ALocale);
  Data := IntlLocaleDataFor('en-US');
  Data.Name := C;
  if AParams.DecimalSeparator <> '' then
    Data.Number.DecimalSep := AParams.DecimalSeparator;
  if AParams.GroupSeparator <> '' then
    Data.Number.GroupSep := AParams.GroupSeparator;
  if AParams.PercentSign <> '' then
    Data.Number.PercentSign := AParams.PercentSign;
  Data.Number.PercentSpace := AParams.PercentSpace;
  Data.Number.PercentBefore := AParams.PercentBefore;
  Data.Number.CurrencyAfter := AParams.CurrencyAfter;
  Data.Number.CurrencySpace := AParams.CurrencySpace;
  if SameText(AParams.DateOrder, 'DMY') then
    Data.Date.Order := idoDMY
  else
    Data.Date.Order := idoMDY;
  if AParams.DateSeparator <> '' then
    Data.Date.DateSep := AParams.DateSeparator;
  if AParams.DateTimeSeparator <> '' then
    Data.Date.DateTimeSep := AParams.DateTimeSeparator;
  Data.Date.Hour12 := AParams.Hour12;
  if AParams.AM <> '' then
    Data.Date.AM := AParams.AM;
  if AParams.PM <> '' then
    Data.Date.PM := AParams.PM;
  Info := TIntlLocaleInfo.Create(C, Data);
  try
    Info.NumberingSystem := IntlNormalizeNumberingSystem(
      AParams.NumberingSystem);
    Info.Calendar := IntlNormalizeCalendar(AParams.Calendar);
    Info.HourCycle := IntlNormalizeHourCycle(AParams.HourCycle,
      Data.Date.Hour12);
    Info.Data.Date.Hour12 := (Info.HourCycle = 'h11') or
      (Info.HourCycle = 'h12');
    if AParams.CurrencyUSD <> '' then
      Info.Currencies.Values['USD'] := AParams.CurrencyUSD;
    if AParams.CurrencyEUR <> '' then
      Info.Currencies.Values['EUR'] := AParams.CurrencyEUR;
    if AParams.CurrencyRUB <> '' then
      Info.Currencies.Values['RUB'] := AParams.CurrencyRUB;
    if AParams.CurrencyGBP <> '' then
      Info.Currencies.Values['GBP'] := AParams.CurrencyGBP;
    if AParams.CurrencyJPY <> '' then
      Info.Currencies.Values['JPY'] := AParams.CurrencyJPY;
    if AParams.CurrencyTRY <> '' then
      Info.Currencies.Values['TRY'] := AParams.CurrencyTRY;
    if AParams.CurrencyBYN <> '' then
      Info.Currencies.Values['BYN'] := AParams.CurrencyBYN;
    IntlFillPluralRuleSet(Info.PluralCardinal, AParams.PluralCardinal);
    IntlFillPluralRuleSet(Info.PluralOrdinal, AParams.PluralOrdinal);
    Info.CollationOrder := AParams.CollationOrder;
    Info.CollationCaseFirst := IntlNormalizeCaseFirst(
      AParams.CollationCaseFirst);
    Info.CollationNumeric := AParams.CollationNumeric;
    Old := FindLocale(C);
    if Old <> nil then
    begin
      FLocales.Remove(Old);
      Old.Free;
    end;
    FLocales.Add(Info);
    Info := nil;
  finally
    Info.Free;
  end;
end;

procedure TJSIntlSupport.RegisterLocaleJSON(const AJson: UnicodeString);
var
  Json: TJSJson;
  Root, NumberObj, DateObj, CurObj: TJSObject;
  PluralObj, CardObj, OrdObj, CollObj: TJSObject;
  V, CV, CollVal: TJSValue;
  Name: UnicodeString;
  Params: TJSIntlLocaleParams;

  function ObjField(const AName: UnicodeString): TJSObject;
  begin
    V := Root.Get(AName);
    if V.IsObject then Result := TJSObject(V) else Result := nil;
  end;

  function ObjFrom(AObj: TJSObject; const AName: UnicodeString): TJSObject;
  begin
    if AObj = nil then Exit(nil);
    V := AObj.Get(AName);
    if V.IsObject then Result := TJSObject(V) else Result := nil;
  end;

  function StrField(AObj: TJSObject; const AName: UnicodeString;
    const ADefault: UnicodeString): UnicodeString;
  begin
    if AObj = nil then Exit(ADefault);
    V := AObj.Get(AName);
    if V.IsUndefined then Result := ADefault else Result := V.ToString;
  end;

  function BoolField(AObj: TJSObject; const AName: UnicodeString;
    ADefault: Boolean): Boolean;
  begin
    if AObj = nil then Exit(ADefault);
    V := AObj.Get(AName);
    if V.IsUndefined then Result := ADefault else Result := V.ToBoolean;
  end;

begin
  Json := TJSJson.Create(FHeap, FVM, FGlobal);
  try
    V := Json.ParseJSON(AJson);
    if not V.IsObject then
      raise EJSThrow.Create('TypeError: Intl locale data must be an object',
        nil, 0, 0);
    Root := TJSObject(V);
    Name := IntlCanonicalLocale(StrField(Root, 'locale', ''));
    if StrField(Root, 'locale', '') = '' then
      raise EJSThrow.Create('TypeError: Intl locale data has no locale',
        nil, 0, 0);
    Params := DefaultIntlLocaleParams;
    NumberObj := ObjField('number');
    DateObj := ObjField('date');
    Params.DecimalSeparator := StrField(NumberObj, 'decimal',
      Params.DecimalSeparator);
    Params.GroupSeparator := StrField(NumberObj, 'group',
      Params.GroupSeparator);
    Params.PercentSign := StrField(NumberObj, 'percent', Params.PercentSign);
    Params.PercentSpace := BoolField(NumberObj, 'percentSpace',
      Params.PercentSpace);
    Params.PercentBefore := BoolField(NumberObj, 'percentBefore',
      Params.PercentBefore);
    Params.CurrencyAfter := BoolField(NumberObj, 'currencyAfter',
      Params.CurrencyAfter);
    Params.CurrencySpace := BoolField(NumberObj, 'currencySpace',
      Params.CurrencySpace);
    Params.DateOrder := StrField(DateObj, 'order', Params.DateOrder);
    Params.DateSeparator := StrField(DateObj, 'dateSeparator',
      Params.DateSeparator);
    Params.DateTimeSeparator := StrField(DateObj, 'dateTimeSeparator',
      Params.DateTimeSeparator);
    Params.Hour12 := BoolField(DateObj, 'hour12', Params.Hour12);
    Params.HourCycle := StrField(DateObj, 'hourCycle', '');
    Params.AM := StrField(DateObj, 'am', Params.AM);
    Params.PM := StrField(DateObj, 'pm', Params.PM);
    Params.NumberingSystem := StrField(Root, 'numberingSystem',
      Params.NumberingSystem);
    Params.Calendar := StrField(Root, 'calendar', Params.Calendar);
    CurObj := ObjField('currencies');
    if CurObj <> nil then
    begin
      // TStringList не перечисляет ключи JSON-объекта; поддерживаем
      // типовые коды, остальные остаются на fallback IntlCurrencySymbol.
      CV := CurObj.Get('USD');
      if not CV.IsUndefined then Params.CurrencyUSD := CV.ToString;
      CV := CurObj.Get('EUR');
      if not CV.IsUndefined then Params.CurrencyEUR := CV.ToString;
      CV := CurObj.Get('RUB');
      if not CV.IsUndefined then Params.CurrencyRUB := CV.ToString;
      CV := CurObj.Get('GBP');
      if not CV.IsUndefined then Params.CurrencyGBP := CV.ToString;
      CV := CurObj.Get('JPY');
      if not CV.IsUndefined then Params.CurrencyJPY := CV.ToString;
      CV := CurObj.Get('TRY');
      if not CV.IsUndefined then Params.CurrencyTRY := CV.ToString;
      CV := CurObj.Get('BYN');
      if not CV.IsUndefined then Params.CurrencyBYN := CV.ToString;
    end;
    // Практические metadata: plural-правила по категориям и алфавит
    // collation. Отсутствующие поля сохраняют defaults/en-US fallback.
    // EN: Practical metadata: plural category rules and collation alphabet.
    PluralObj := ObjField('plural');
    if PluralObj <> nil then
    begin
      CardObj := ObjFrom(PluralObj, 'cardinal');
      if CardObj <> nil then
      begin
        Params.PluralCardinal.Zero := StrField(CardObj, 'zero', '');
        Params.PluralCardinal.One := StrField(CardObj, 'one', '');
        Params.PluralCardinal.Two := StrField(CardObj, 'two', '');
        Params.PluralCardinal.Few := StrField(CardObj, 'few', '');
        Params.PluralCardinal.Many := StrField(CardObj, 'many', '');
        Params.PluralCardinal.Other := StrField(CardObj, 'other', '');
      end;
      OrdObj := ObjFrom(PluralObj, 'ordinal');
      if OrdObj <> nil then
      begin
        Params.PluralOrdinal.Zero := StrField(OrdObj, 'zero', '');
        Params.PluralOrdinal.One := StrField(OrdObj, 'one', '');
        Params.PluralOrdinal.Two := StrField(OrdObj, 'two', '');
        Params.PluralOrdinal.Few := StrField(OrdObj, 'few', '');
        Params.PluralOrdinal.Many := StrField(OrdObj, 'many', '');
        Params.PluralOrdinal.Other := StrField(OrdObj, 'other', '');
      end;
    end;
    CollVal := Root.Get('collation');
    if CollVal.IsString then
      Params.CollationOrder := CollVal.ToString
    else if CollVal.IsObject then
    begin
      CollObj := TJSObject(CollVal);
      Params.CollationOrder := StrField(CollObj, 'order',
        Params.CollationOrder);
      Params.CollationCaseFirst := StrField(CollObj, 'caseFirst',
        Params.CollationCaseFirst);
      Params.CollationNumeric := BoolField(CollObj, 'numeric',
        Params.CollationNumeric);
    end;
    Params.CollationOrder := StrField(Root, 'collationOrder',
      Params.CollationOrder);
    RegisterLocale(Name, Params);
  finally
    Json.Free;
  end;
end;

function TJSIntlSupport.SupportedLocalesOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Arr: TJSArray;
  V: TJSValue;
  I: Integer;
  C: UnicodeString;
begin
  OptionEnum(OptionsObject(ArgAt(AArgs, 1, Heap.Undefined)),
    'localeMatcher', 'best fit', 'lookup|best fit', True);
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  V := ArgAt(AArgs, 0, Heap.Undefined);
  if V.IsObject then
  begin
    // Array-like без обязательного length: читаем последовательные индексы.
    // EN: Array-like without requiring length: read consecutive indices.
    for I := 0 to 63 do
    begin
      V := TJSObject(ArgAt(AArgs, 0, Heap.Undefined)).Get(
        UnicodeString(IntToStr(I)));
      if V.IsUndefined then
        Break;
      C := IntlCanonicalLocale(V.ToString);
      if LocaleSupported(C) then
        AppendArrayValue(FHeap, Arr, Heap.NewString(C));
    end;
  end
  else if not V.IsUndefined then
  begin
    C := IntlCanonicalLocale(V.ToString);
    if LocaleSupported(C) then
      AppendArrayValue(FHeap, Arr, Heap.NewString(C));
  end;
  Result := Arr;
end;

function TJSIntlSupport.CanonicalLocales(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Arr: TJSArray;
  V: TJSValue;
begin
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  V := ArgAt(AArgs, 0, Heap.Undefined);
  if not V.IsUndefined then
  begin
    if V.IsObject then
      V := TJSObject(V).Get('0');
    if not V.IsUndefined then
      AppendArrayValue(FHeap, Arr,
        Heap.NewString(IntlCanonicalLocale(V.ToString)));
  end;
  Result := Arr;
end;

procedure TJSIntlSupport.MarkRoots(AHeap: TJSHeap);
begin
  AHeap.MarkValue(FNumberFormatPrototype);
  AHeap.MarkValue(FDateTimeFormatPrototype);
  AHeap.MarkValue(FCollatorPrototype);
  AHeap.MarkValue(FPluralRulesPrototype);
  AHeap.MarkValue(FLocalePrototype);
  AHeap.MarkValue(FRelativeTimeFormatPrototype);
  AHeap.MarkValue(FListFormatPrototype);
  AHeap.MarkValue(FDisplayNamesPrototype);
  AHeap.MarkValue(FSegmenterPrototype);
  AHeap.MarkValue(FSegmentsPrototype);
  AHeap.MarkValue(FDurationFormatPrototype);
end;

procedure TJSIntlSupport.Setup;
var
  IntlObj: TJSObject;
  Ctor, Fn: TJSFunction;
  NFProto, DTProto, ColProto, PRProto: TJSObject;
  LProto, RProto, LFProto, DNProto, SegProto, SegsProto, DProto: TJSObject;
begin
  IntlObj := Heap.NewObjectWithClass(Heap.ObjectPrototype, 'Intl');
  IntlObj.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl'), False, False, True);
  DefineNative(IntlObj, 'getCanonicalLocales', @CanonicalLocales, 1, nil);
  DefineNative(IntlObj, 'supportedValuesOf', @SupportedValuesOf, 1, nil);
  IntlObj.DefineDataProperty('__corvusStub', Heap.NewBoolean(True),
    True, True, True);

  NFProto := Heap.NewObject(Heap.ObjectPrototype);
  FNumberFormatPrototype := NFProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(NFProto);
  NFProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.NumberFormat'), False, False, True);
  Fn := Heap.NewNativeFunction('get format', 0, @FormatGetter, nil);
  NFProto.DefineAccessorProperty('format', Fn, nil, False, True);
  DefineNative(NFProto, 'formatToParts', @FormatToParts, 1, nil);
  DefineNative(NFProto, 'formatRange', @NumberFormatFormatRange, 2, nil);
  DefineNative(NFProto, 'formatRangeToParts',
    @NumberFormatFormatRangeToParts, 2, nil);
  DefineNative(NFProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('NumberFormat', @ConstructorCallback, NFProto, 0);
  Ctor.UserData := Pointer(PtrInt(0));
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('NumberFormat', Ctor, True, False, True);

  DTProto := Heap.NewObject(Heap.ObjectPrototype);
  FDateTimeFormatPrototype := DTProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(DTProto);
  DTProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.DateTimeFormat'), False, False, True);
  Fn := Heap.NewNativeFunction('get format', 0, @FormatGetter, nil);
  DTProto.DefineAccessorProperty('format', Fn, nil, False, True);
  DefineNative(DTProto, 'formatToParts', @FormatToParts, 1, nil);
  DefineNative(DTProto, 'formatRange', @DateTimeFormatFormatRange, 2, nil);
  DefineNative(DTProto, 'formatRangeToParts',
    @DateTimeFormatFormatRangeToParts, 2, nil);
  DefineNative(DTProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('DateTimeFormat', @ConstructorCallback, DTProto, 0);
  Ctor.UserData := Pointer(PtrInt(1));
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('DateTimeFormat', Ctor, True, False, True);

  ColProto := Heap.NewObject(Heap.ObjectPrototype);
  FCollatorPrototype := ColProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(ColProto);
  ColProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.Collator'), False, False, True);
  Fn := Heap.NewNativeFunction('get compare', 0, @CompareGetter, nil);
  ColProto.DefineAccessorProperty('compare', Fn, nil, False, True);
  DefineNative(ColProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('Collator', @ConstructorCallback, ColProto, 0);
  Ctor.UserData := Pointer(PtrInt(2));
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('Collator', Ctor, True, False, True);

  PRProto := Heap.NewObject(Heap.ObjectPrototype);
  FPluralRulesPrototype := PRProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(PRProto);
  PRProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.PluralRules'), False, False, True);
  DefineNative(PRProto, 'select', @Select, 1, nil);
  DefineNative(PRProto, 'selectRange', @SelectRange, 2, nil);
  DefineNative(PRProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('PluralRules', @ConstructorCallback, PRProto, 0);
  Ctor.UserData := Pointer(PtrInt(3));
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('PluralRules', Ctor, True, False, True);

  // Intl.Locale
  LProto := Heap.NewObject(Heap.ObjectPrototype);
  FLocalePrototype := LProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(LProto);
  LProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.Locale'), False, False, True);
  DefineNative(LProto, 'toString', @LocaleToString, 0, nil);
  DefineNative(LProto, 'maximize', @LocaleSelfMethod, 0, nil);
  DefineNative(LProto, 'minimize', @LocaleSelfMethod, 0, nil);
  Fn := Heap.NewNativeFunction('get language', 0, @LocaleGetter,
    Pointer(PtrInt(0)));
  LProto.DefineAccessorProperty('language', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get script', 0, @LocaleGetter,
    Pointer(PtrInt(1)));
  LProto.DefineAccessorProperty('script', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get region', 0, @LocaleGetter,
    Pointer(PtrInt(2)));
  LProto.DefineAccessorProperty('region', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get baseName', 0, @LocaleGetter,
    Pointer(PtrInt(3)));
  LProto.DefineAccessorProperty('baseName', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get calendar', 0, @LocaleGetter,
    Pointer(PtrInt(4)));
  LProto.DefineAccessorProperty('calendar', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get caseFirst', 0, @LocaleGetter,
    Pointer(PtrInt(5)));
  LProto.DefineAccessorProperty('caseFirst', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get collation', 0, @LocaleGetter,
    Pointer(PtrInt(6)));
  LProto.DefineAccessorProperty('collation', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get hourCycle', 0, @LocaleGetter,
    Pointer(PtrInt(7)));
  LProto.DefineAccessorProperty('hourCycle', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get numberingSystem', 0, @LocaleGetter,
    Pointer(PtrInt(8)));
  LProto.DefineAccessorProperty('numberingSystem', Fn, nil, False, True);
  Fn := Heap.NewNativeFunction('get numeric', 0, @LocaleGetter,
    Pointer(PtrInt(9)));
  LProto.DefineAccessorProperty('numeric', Fn, nil, False, True);
  Ctor := NewConstructor('Locale', @LocaleCallback, LProto, 1);
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('Locale', Ctor, True, False, True);

  // Intl.RelativeTimeFormat
  RProto := Heap.NewObject(Heap.ObjectPrototype);
  FRelativeTimeFormatPrototype := RProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(RProto);
  RProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.RelativeTimeFormat'), False, False, True);
  DefineNative(RProto, 'format', @RelativeTimeFormatMethod, 2, nil);
  DefineNative(RProto, 'formatToParts', @RelativeTimeFormatParts, 2, nil);
  DefineNative(RProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('RelativeTimeFormat',
    @RelativeTimeFormatCallback, RProto, 0);
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('RelativeTimeFormat', Ctor, True, False, True);

  // Intl.ListFormat
  LFProto := Heap.NewObject(Heap.ObjectPrototype);
  FListFormatPrototype := LFProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(LFProto);
  LFProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.ListFormat'), False, False, True);
  DefineNative(LFProto, 'format', @ListFormatMethod, 1, nil);
  DefineNative(LFProto, 'formatToParts', @ListFormatParts, 1, nil);
  DefineNative(LFProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('ListFormat', @ListFormatCallback, LFProto, 0);
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('ListFormat', Ctor, True, False, True);

  // Intl.DisplayNames
  DNProto := Heap.NewObject(Heap.ObjectPrototype);
  FDisplayNamesPrototype := DNProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(DNProto);
  DNProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.DisplayNames'), False, False, True);
  DefineNative(DNProto, 'of', @DisplayNamesOf, 1, nil);
  DefineNative(DNProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('DisplayNames', @DisplayNamesCallback, DNProto, 2);
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('DisplayNames', Ctor, True, False, True);

  // Intl.Segmenter + Intl.Segments
  SegProto := Heap.NewObject(Heap.ObjectPrototype);
  FSegmenterPrototype := SegProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(SegProto);
  SegProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.Segmenter'), False, False, True);
  Fn := Heap.NewNativeFunction('get granularity', 0,
    @SegmenterGranularityGetter, nil);
  SegProto.DefineAccessorProperty('granularity', Fn, nil, False, True);
  DefineNative(SegProto, 'segment', @SegmenterSegment, 1, nil);
  DefineNative(SegProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('Segmenter', @SegmenterCallback, SegProto, 0);
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('Segmenter', Ctor, True, False, True);

  SegsProto := Heap.NewObject(Heap.ObjectPrototype);
  FSegmentsPrototype := SegsProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(SegsProto);
  SegsProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.Segments'), False, False, True);
  DefineNative(SegsProto, 'next', @SegmentsNext, 0, nil);
  DefineNative(SegsProto, 'containing', @SegmentsContaining, 1, nil);
  SegsProto.DefineDataProperty(Heap.SymbolIterator.StringValue,
    Heap.NewNativeFunction('[Symbol.iterator]', 0, @SegmentsIteratorSelf, nil),
    True, False, True);

  // Intl.DurationFormat
  DProto := Heap.NewObject(Heap.ObjectPrototype);
  FDurationFormatPrototype := DProto;
  FHeap.CurrentRealm.IntlPrototypes.AddValue(DProto);
  DProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.DurationFormat'), False, False, True);
  DefineNative(DProto, 'format', @DurationFormatMethod, 1, nil);
  DefineNative(DProto, 'formatToParts', @DurationFormatParts, 1, nil);
  DefineNative(DProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('DurationFormat', @DurationFormatCallback, DProto, 0);
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('DurationFormat', Ctor, True, False, True);

  FGlobal.DefineDataProperty('Intl', IntlObj, True, False, True);
end;
function IntlNumberFormatValue(const AFormat: TJSIntlNumberFormat;
  const AValue: TJSValue): UnicodeString;
begin
  Result := AFormat.FormatValue(AValue);
end;

function IntlDateTimeFormatValue(const AFormat: TJSIntlDateTimeFormat;
  const AValue: TJSValue): UnicodeString;
begin
  Result := AFormat.FormatValue(AValue);
end;

end.
