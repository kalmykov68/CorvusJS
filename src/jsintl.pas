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
  fallback по коду валюты.
  EN: Intl for en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY (HOST-1/C4b):
  getCanonicalLocales, NumberFormat, DateTimeFormat, Collator, PluralRules,
  supportedLocalesOf, programmatic locale parameters and per-engine default
  locale. Formatting uses read-only jsintldata (CLDR 44/Unicode 15.1) and no
  global state. W6 adds plural/collation metadata for JSON/programmatic locales
  (n/i/v/w/f/t/c/e operands, in/within) and currencyDisplay:"name" with
  one/few/many/other forms, visible fraction digits and locale plural metadata.
  Связи: используется jsengine после jsdate; зависит от jscore/jsvm/jsdate/
  jsintldata.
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
  TJSIntlNumberStyle = (insDecimal, insPercent, insCurrency);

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
    Owner: TJSIntlSupport;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function FormatValue(const AValue: TJSValue): UnicodeString;
    function FormatParts(const AValue: TJSValue): TJSArray;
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
    Owner: TJSIntlSupport;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function FormatValue(const AValue: TJSValue): UnicodeString;
    function FormatParts(const AValue: TJSValue): TJSArray;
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
    function FormatGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CompareGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FormatToParts(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function Select(const AThis: TJSValue; AArgs: TJSValueList;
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

function IntlCanonicalLocale(const S: UnicodeString): UnicodeString;
var
  T, Lang, Region: UnicodeString;
  I, P: Integer;
begin
  T := StringReplace(S, '_', '-', [rfReplaceAll]);
  if T = '' then
    T := 'en-US';
  for I := 1 to Length(T) do
    if (T[I] >= 'A') and (T[I] <= 'Z') then
      T[I] := WideChar(Ord(T[I]) + 32);
  if (T = 'en') or (T = 'root') or (T = 'en-us') then
    Result := 'en-US'
  else if (T = 'ru') or (T = 'ru-ru') then
    Result := 'ru-RU'
  else if (T = 'de') or (T = 'de-de') then
    Result := 'de-DE'
  else if (T = 'fr') or (T = 'fr-fr') then
    Result := 'fr-FR'
  else if (T = 'tr') or (T = 'tr-tr') then
    Result := 'tr-TR'
  else if (T = 'be') or (T = 'be-by') then
    Result := 'be-BY'
  else
  begin
    // Для загруженных локалей сохраняем канонический регистр: язык строчный,
    // регион — заглавный (it-it → it-IT).
    // EN: For loaded locales keep canonical case: lowercase language and
    // uppercase region (it-it → it-IT).
    P := Pos('-', T);
    if P > 0 then
    begin
      Lang := Copy(T, 1, P - 1);
      Region := UpperCase(Copy(T, P + 1, MaxInt));
      Result := Lang + '-' + Region;
    end
    else
      Result := T;
  end;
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

function FormatNumberValue(const AFormat: TJSIntlNumberFormat;
  const AValue: TJSValue): UnicodeString;
var
  N: Double;
  FS: TFormatSettings;
  Pattern: string;
  S, Sign, IntPart, Frac: string;
  D: TIntlLocaleData;
  Info: TIntlLocaleInfo;
  R, US, Sym, DigitMap: UnicodeString;
  P, I, DigitCount, AddZero, VisibleFrac: Integer;
  RoundedN: Double;
  TmpStr: string;
  EmptyRules: TIntlPluralRuleSet;
  FS2: TFormatSettings;
begin
  for I := 0 to High(EmptyRules) do
  begin
    EmptyRules[I].Enabled := False;
    EmptyRules[I].Condition := '';
  end;
  N := AValue.ToNumber;
  if IsNaN(N) then
  begin
    if (AFormat.SignDisplay = 'always') or
      (AFormat.SignDisplay = 'exceptZero') then
      Exit('+NaN');
    Exit('NaN');
  end;
  if IsInfinite(N) then
  begin
    if N < 0 then
    begin
      if AFormat.SignDisplay = 'never' then
        Exit('∞');
      Exit('-∞');
    end;
    if (AFormat.SignDisplay = 'always') or
      (AFormat.SignDisplay = 'exceptZero') then
      Exit('+∞');
    Exit('∞');
  end;
  if AFormat.Style = insPercent then
    N := N * 100;
  Sign := '';
  if N < 0 then
  begin
    if AFormat.SignDisplay <> 'never' then
      Sign := '-';
    N := -N;
  end
  else if (AFormat.SignDisplay = 'always') or
    ((AFormat.SignDisplay = 'exceptZero') and (N <> 0)) then
    Sign := '+';
  if AFormat.UseGrouping then
    Pattern := '#,##0'
  else
    Pattern := '0';
  if AFormat.MaximumFractionDigits > 0 then
  begin
    Pattern := Pattern + '.';
    for I := 1 to AFormat.MinimumFractionDigits do
      Pattern := Pattern + '0';
    for I := 1 to AFormat.MaximumFractionDigits - AFormat.MinimumFractionDigits do
      Pattern := Pattern + '#';
  end;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := ',';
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
  P := Pos('.', S);
  if P = 0 then
    IntPart := S
  else
    IntPart := Copy(S, 1, P - 1);
  DigitCount := 0;
  for I := 1 to Length(IntPart) do
    if (IntPart[I] >= '0') and (IntPart[I] <= '9') then
      Inc(DigitCount);
  AddZero := AFormat.MinimumIntegerDigits - DigitCount;
  if AddZero > 0 then
  begin
    if P = 0 then
      S := StringOfChar('0', AddZero) + S
    else
    begin
      Frac := Copy(S, P, MaxInt);
      S := StringOfChar('0', AddZero) + IntPart + Frac;
    end;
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
  Result := UnicodeString(Sign) + R;
end;

function TJSIntlNumberFormat.FormatValue(const AValue: TJSValue): UnicodeString;
begin
  Result := FormatNumberValue(Self, AValue);
end;

function TJSIntlNumberFormat.FormatParts(const AValue: TJSValue): TJSArray;
var
  S: UnicodeString;
  Start, I, VisibleFrac: Integer;
  RoundedN: Double;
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
  S := FormatValue(AValue);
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
    IntlRoundedPluralValue(AValue.ToNumber, MinimumFractionDigits,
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

function TJSIntlDateTimeFormat.FormatValue(
  const AValue: TJSValue): UnicodeString;
var
  Ms, D: Double;
  Y, M, Da, H, Mi, Se, MsPart: Word;
  DatePart, TimePart: UnicodeString;
  LD: TIntlLocaleData;
  Hour: Integer;
  Suffix: UnicodeString;

  procedure AddDatePart(const APart: UnicodeString);
  begin
    if DatePart <> '' then
      DatePart := DatePart + LD.Date.DateSep;
    DatePart := DatePart + APart;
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
  DatePart := '';
  if LD.Date.Order = idoMDY then
  begin
    if ShowMonth then AddDatePart(UnicodeString(IntToStr(M)));
    if ShowDay then AddDatePart(UnicodeString(IntToStr(Da)));
    if ShowYear then AddDatePart(UnicodeString(IntToStr(Y)));
  end
  else
  begin
    if ShowDay then AddDatePart(IntlPad2(Da));
    if ShowMonth then AddDatePart(IntlPad2(M));
    if ShowYear then AddDatePart(UnicodeString(IntToStr(Y)));
  end;
  TimePart := '';
  if ShowHour then
  begin
    if HourCycle = 'h11' then
      Hour := H mod 12
    else if HourCycle = 'h12' then
    begin
      Hour := H mod 12;
      if Hour = 0 then
        Hour := 12;
    end
    else if HourCycle = 'h24' then
    begin
      if H = 0 then
        Hour := 24
      else
        Hour := H;
    end
    else
      Hour := H;
    if Hour12 then
    begin
      Suffix := ' ' + LD.Date.AM;
      if H >= 12 then
        Suffix := ' ' + LD.Date.PM;
      TimePart := IntToStr(Hour);
    end
    else
    begin
      Suffix := '';
      if (HourCycle = 'h23') or (HourCycle = 'h24') then
        TimePart := IntlPad2(Hour)
      else
        TimePart := IntToStr(Hour);
    end;
  end;
  if ShowMinute then
  begin
    if TimePart <> '' then TimePart := TimePart + ':';
    if Mi < 10 then TimePart := TimePart + '0';
    TimePart := TimePart + IntToStr(Mi);
  end;
  if ShowSecond then
  begin
    if TimePart <> '' then TimePart := TimePart + ':';
    if Se < 10 then TimePart := TimePart + '0';
    TimePart := TimePart + IntToStr(Se);
  end;
  if Hour12 and ShowHour then
    TimePart := TimePart + Suffix;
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
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlNumberFormat.Create(FHeap, FNumberFormatPrototype);
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  S := OptionString(Opt, 'style', 'decimal');
  if S = 'percent' then Obj.Style := insPercent
  else if S = 'currency' then Obj.Style := insCurrency;
  Obj.Currency := UpperCase(OptionString(Opt, 'currency', 'USD'));
  Obj.CurrencyDisplay := LowerCase(OptionString(Opt, 'currencyDisplay', 'symbol'));
  if Obj.CurrencyDisplay = 'code' then
    Obj.CurrencyDisplay := 'code'
  else if Obj.CurrencyDisplay = 'narrowsymbol' then
    Obj.CurrencyDisplay := 'narrowSymbol'
  else if Obj.CurrencyDisplay = 'name' then
    Obj.CurrencyDisplay := 'name'
  else
    Obj.CurrencyDisplay := 'symbol';
  S := LowerCase(OptionString(Opt, 'signDisplay', 'auto'));
  if S = 'always' then Obj.SignDisplay := 'always'
  else if S = 'never' then Obj.SignDisplay := 'never'
  else if S = 'exceptzero' then Obj.SignDisplay := 'exceptZero'
  else Obj.SignDisplay := 'auto';
  Obj.NumberingSystem := IntlNormalizeNumberingSystem(
    OptionString(Opt, 'numberingSystem',
      LocaleInfo(Obj.Locale).NumberingSystem));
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
  HasDate: Boolean;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Opt := OptionsObject(OptionsArg);
  Obj := TJSIntlDateTimeFormat.Create(FHeap, FDateTimeFormatPrototype);
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  Obj.TimeZone := OptionString(Opt, 'timeZone', 'local');
  if SameText(Obj.TimeZone, 'utc') then
    Obj.TimeZone := 'UTC';
  Obj.Calendar := IntlNormalizeCalendar(
    OptionString(Opt, 'calendar', LocaleInfo(Obj.Locale).Calendar));
  if (Opt <> nil) and (not Opt.Get('hour12').IsUndefined) then
    Obj.HourCycle := IntlNormalizeHourCycle('',
      OptionBool(Opt, 'hour12', True))
  else
    Obj.HourCycle := IntlNormalizeHourCycle(
      OptionString(Opt, 'hourCycle', LocaleInfo(Obj.Locale).HourCycle),
      LocaleInfo(Obj.Locale).Data.Date.Hour12);
  Obj.Hour12 := (Obj.HourCycle = 'h11') or (Obj.HourCycle = 'h12');
  Obj.ShowYear := OptionBool(Opt, 'year', False);
  Obj.ShowMonth := OptionBool(Opt, 'month', False);
  Obj.ShowDay := OptionBool(Opt, 'day', False);
  Obj.ShowHour := OptionBool(Opt, 'hour', False);
  Obj.ShowMinute := OptionBool(Opt, 'minute', False);
  Obj.ShowSecond := OptionBool(Opt, 'second', False);
  HasDate := Obj.ShowYear or Obj.ShowMonth or Obj.ShowDay;
  if not HasDate and not Obj.ShowHour and not Obj.ShowMinute and
    not Obj.ShowSecond then
  begin
    Obj.ShowYear := True;
    Obj.ShowMonth := True;
    Obj.ShowDay := True;
  end;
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
  Obj := TJSIntlCollator.Create(FHeap, FCollatorPrototype);
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  Info := LocaleInfo(Obj.Locale);
  S := LowerCase(OptionString(Opt, 'sensitivity', 'variant'));
  if (S = 'base') or (S = 'accent') then
    Obj.Sensitivity := S
  else
    Obj.Sensitivity := 'variant';
  if (Opt = nil) or Opt.Get('numeric').IsUndefined then
    Obj.Numeric := Info.CollationNumeric
  else
    Obj.Numeric := OptionBool(Opt, 'numeric', False);
  S := LowerCase(OptionString(Opt, 'usage', 'sort'));
  if S = 'search' then Obj.Usage := 'search' else Obj.Usage := 'sort';
  if (Opt = nil) or Opt.Get('caseFirst').IsUndefined then
    S := LowerCase(Info.CollationCaseFirst)
  else
    S := LowerCase(OptionString(Opt, 'caseFirst', 'false'));
  if S = 'upper' then Obj.CaseFirst := 'upper'
  else if S = 'lower' then Obj.CaseFirst := 'lower'
  else Obj.CaseFirst := 'false';
  Obj.Collation := LowerCase(OptionString(Opt, 'collation', 'default'));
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
  Obj := TJSIntlPluralRules.Create(FHeap, FPluralRulesPrototype);
  Heap.Register(Obj);
  Obj.Owner := Self;
  Obj.Locale := ResolveLocale(LocaleFromArg(LocaleArg, FDefaultLocale));
  S := LowerCase(OptionString(Opt, 'type', 'cardinal'));
  if S = 'ordinal' then Obj.RuleType := 'ordinal'
  else Obj.RuleType := 'cardinal';
  Obj.MinimumIntegerDigits := OptionInt(Opt, 'minimumIntegerDigits', 1, 1, 21);
  Obj.MinimumFractionDigits := OptionInt(Opt, 'minimumFractionDigits', 0, 0, 20);
  Obj.MaximumFractionDigits := OptionInt(Opt, 'maximumFractionDigits', 3,
    Obj.MinimumFractionDigits, 20);
  Result := Obj;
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
    if TJSIntlNumberFormat(AThis).Style = insPercent then
      O.DefineDataProperty('style', Heap.NewString('percent'), True, True, True)
    else if TJSIntlNumberFormat(AThis).Style = insCurrency then
    begin
      O.DefineDataProperty('style', Heap.NewString('currency'), True, True, True);
      O.DefineDataProperty('currency', Heap.NewString(
        TJSIntlNumberFormat(AThis).Currency), True, True, True);
      O.DefineDataProperty('currencyDisplay', Heap.NewString(
        TJSIntlNumberFormat(AThis).CurrencyDisplay), True, True, True);
    end
    else
      O.DefineDataProperty('style', Heap.NewString('decimal'), True, True, True);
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

procedure TJSIntlSupport.Setup;
var
  IntlObj: TJSObject;
  Ctor, Fn: TJSFunction;
  NFProto, DTProto, ColProto, PRProto: TJSObject;
begin
  IntlObj := Heap.NewObjectWithClass(Heap.ObjectPrototype, 'Intl');
  IntlObj.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl'), False, False, True);
  DefineNative(IntlObj, 'getCanonicalLocales', @CanonicalLocales, 1, nil);

  NFProto := Heap.NewObject(Heap.ObjectPrototype);
  FNumberFormatPrototype := NFProto;
  NFProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.NumberFormat'), False, False, True);
  Fn := Heap.NewNativeFunction('get format', 0, @FormatGetter, nil);
  NFProto.DefineAccessorProperty('format', Fn, nil, False, True);
  DefineNative(NFProto, 'formatToParts', @FormatToParts, 1, nil);
  DefineNative(NFProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('NumberFormat', @ConstructorCallback, NFProto, 0);
  Ctor.UserData := Pointer(PtrInt(0));
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('NumberFormat', Ctor, True, False, True);

  DTProto := Heap.NewObject(Heap.ObjectPrototype);
  FDateTimeFormatPrototype := DTProto;
  DTProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.DateTimeFormat'), False, False, True);
  Fn := Heap.NewNativeFunction('get format', 0, @FormatGetter, nil);
  DTProto.DefineAccessorProperty('format', Fn, nil, False, True);
  DefineNative(DTProto, 'formatToParts', @FormatToParts, 1, nil);
  DefineNative(DTProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('DateTimeFormat', @ConstructorCallback, DTProto, 0);
  Ctor.UserData := Pointer(PtrInt(1));
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('DateTimeFormat', Ctor, True, False, True);

  ColProto := Heap.NewObject(Heap.ObjectPrototype);
  FCollatorPrototype := ColProto;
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
  PRProto.DefineDataProperty(Heap.SymbolToStringTag.StringValue,
    Heap.NewString('Intl.PluralRules'), False, False, True);
  DefineNative(PRProto, 'select', @Select, 1, nil);
  DefineNative(PRProto, 'selectRange', @Select, 2, nil);
  DefineNative(PRProto, 'resolvedOptions', @ResolveOptions, 0, nil);
  Ctor := NewConstructor('PluralRules', @ConstructorCallback, PRProto, 0);
  Ctor.UserData := Pointer(PtrInt(3));
  Ctor.DefineDataProperty('supportedLocalesOf',
    Heap.NewNativeFunction('supportedLocalesOf', 1, @SupportedLocalesOf, nil),
    True, False, True);
  IntlObj.DefineDataProperty('PluralRules', Ctor, True, False, True);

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
