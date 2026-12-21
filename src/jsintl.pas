unit jsintl;
{$mode objfpc}{$H+}

{ jsintl — практическое подмножество Intl (HOST-1).
  Назначение: Intl.getCanonicalLocales, NumberFormat, DateTimeFormat,
  Collator и PluralRules для en-US/root. Локали и CLDR-данные намеренно
  ограничены; форматирование не использует глобального состояния.
  EN: Practical Intl subset (HOST-1): getCanonicalLocales, NumberFormat,
  DateTimeFormat, Collator, and PluralRules for en-US/root. Locale/CLDR data is
  intentionally limited; formatting has no global state.
  Связи: используется jsengine после jsdate; зависит от jscore/jsvm/jsdate.
  EN: Used by jsengine after jsdate; depends on jscore/jsvm/jsdate. }

interface

uses
  SysUtils, Classes, DateUtils, Math, jscore, jsvm, jsdate;

type
  TJSIntlBoundKind = (ibkNumberFormat, ibkDateFormat, ibkCollatorCompare);
  TJSIntlNumberStyle = (insDecimal, insPercent, insCurrency);

  TJSIntlNumberFormat = class(TJSObject)
  public
    Locale: UnicodeString;
    MinimumIntegerDigits: Integer;
    MinimumFractionDigits: Integer;
    MaximumFractionDigits: Integer;
    UseGrouping: Boolean;
    Style: TJSIntlNumberStyle;
    Currency: UnicodeString;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function FormatValue(const AValue: TJSValue): UnicodeString;
    function FormatParts(const AValue: TJSValue): TJSArray;
  end;

  TJSIntlDateTimeFormat = class(TJSObject)
  public
    Locale: UnicodeString;
    TimeZone: UnicodeString;
    ShowYear, ShowMonth, ShowDay: Boolean;
    ShowHour, ShowMinute, ShowSecond: Boolean;
    Hour12: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function FormatValue(const AValue: TJSValue): UnicodeString;
    function FormatParts(const AValue: TJSValue): TJSArray;
  end;

  TJSIntlCollator = class(TJSObject)
  public
    Locale: UnicodeString;
    Sensitivity: UnicodeString;
    Numeric: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    function CompareValues(const ALeft, ARight: TJSValue): Integer;
  end;

  TJSIntlPluralRules = class(TJSObject)
  public
    Locale: UnicodeString;
    RuleType: UnicodeString;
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
    function NewConstructor(const AName: AnsiString;
      ACallback: TJSFunctionCallback; APrototype: TJSObject;
      ALength: Integer): TJSFunction;
    procedure DefineNative(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
    procedure Setup;
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
  end;

function IntlCanonicalLocale(const S: UnicodeString): UnicodeString;
function IntlNumberFormatValue(const AFormat: TJSIntlNumberFormat;
  const AValue: TJSValue): UnicodeString;
function IntlDateTimeFormatValue(const AFormat: TJSIntlDateTimeFormat;
  const AValue: TJSValue): UnicodeString;

implementation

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
  T: UnicodeString;
  I: Integer;
begin
  T := StringReplace(S, '_', '-', [rfReplaceAll]);
  if T = '' then
    T := 'en-US';
  for I := 1 to Length(T) do
    if (T[I] >= 'A') and (T[I] <= 'Z') then
      T[I] := WideChar(Ord(T[I]) + 32);
  if (T = 'en') or (T = 'root') or (T = 'en-us') then
    Result := 'en-US'
  else
    Result := T;
end;

function LocaleFromArg(const AValue: TJSValue): UnicodeString;
var
  V: TJSValue;
begin
  if (AValue = nil) or AValue.IsUndefined or AValue.IsNull then
    Exit('en-US');
  if AValue.IsObject then
  begin
    V := TJSObject(AValue).Get('0');
    if V.IsUndefined then
      Exit('en-US');
    Exit(IntlCanonicalLocale(V.ToString));
  end;
  Result := IntlCanonicalLocale(AValue.ToString);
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
  MinimumIntegerDigits := 1;
  MinimumFractionDigits := 0;
  MaximumFractionDigits := 3;
  UseGrouping := True;
  Style := insDecimal;
  Currency := 'USD';
end;

function FormatNumberValue(const AFormat: TJSIntlNumberFormat;
  const AValue: TJSValue): UnicodeString;
var
  N: Double;
  FS: TFormatSettings;
  Pattern: string;
  S, Sign, IntPart, Frac, ResultText: string;
  P, I, Digits, MinInt: Integer;
  AddZero: Integer;
begin
  N := AValue.ToNumber;
  if IsNaN(N) then
    Exit('NaN');
  if IsInfinite(N) then
  begin
    if N < 0 then
      Exit('-∞');
    Exit('∞');
  end;
  if AFormat.Style = insPercent then
    N := N * 100;
  if AFormat.Style = insCurrency then
  begin
    if AFormat.MaximumFractionDigits = 3 then
    begin
      AFormat.MinimumFractionDigits := 2;
      AFormat.MaximumFractionDigits := 2;
    end;
  end;
  Sign := '';
  if N < 0 then
  begin
    Sign := '-';
    N := -N;
  end;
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
  // minimumIntegerDigits: дополняем целую часть нулями.
  // EN: minimumIntegerDigits: pad the integer part with zeros.
  P := Pos('.', S);
  if P = 0 then
    IntPart := S
  else
    IntPart := Copy(S, 1, P - 1);
  Digits := 0;
  for I := 1 to Length(IntPart) do
    if (IntPart[I] >= '0') and (IntPart[I] <= '9') then
      Inc(Digits);
  AddZero := AFormat.MinimumIntegerDigits - Digits;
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
  if AFormat.Style = insPercent then
    S := S + '%'
  else if AFormat.Style = insCurrency then
  begin
    if AFormat.Currency = 'USD' then
      S := '$' + S
    else
      S := AFormat.Currency + ' ' + S;
  end;
  ResultText := Sign + S;
  Result := UnicodeString(ResultText);
end;

function TJSIntlNumberFormat.FormatValue(const AValue: TJSValue): UnicodeString;
begin
  Result := FormatNumberValue(Self, AValue);
end;

function TJSIntlNumberFormat.FormatParts(const AValue: TJSValue): TJSArray;
var
  S: UnicodeString;
  Start, I: Integer;
  Part: UnicodeString;
  Obj: TJSObject;
  ResultArr: TJSArray;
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
  ResultArr := Heap.NewArray(Heap.ArrayPrototype);
  Start := 1;
  I := 1;
  // Разбиваем на integer/group/decimal/fraction/percent/currency literal.
  // EN: Split into integer/group/decimal/fraction/percent/currency literals.
  while I <= Length(S) do
  begin
    if (S[I] >= '0') and (S[I] <= '9') then
    begin
      Start := I;
      while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do Inc(I);
      AddPart('integer', Copy(S, Start, I - Start));
    end
    else if S[I] = ',' then
    begin
      AddPart('group', ',');
      Inc(I);
    end
    else if S[I] = '.' then
    begin
      AddPart('decimal', '.');
      Inc(I);
    end
    else if S[I] = '%' then
    begin
      AddPart('percentSign', '%');
      Inc(I);
    end
    else if S[I] = '$' then
    begin
      AddPart('currency', '$');
      Inc(I);
    end
    else
    begin
      Start := I;
      while (I <= Length(S)) and not ((S[I] >= '0') and (S[I] <= '9')) and
        (S[I] <> ',') and (S[I] <> '.') and (S[I] <> '%') and (S[I] <> '$') do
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

function TJSIntlDateTimeFormat.FormatValue(
  const AValue: TJSValue): UnicodeString;
var
  Ms, D: Double;
  Y, M, Da, H, Mi, Se, MsPart: Word;
  DatePart, TimePart: UnicodeString;
  Hour: Integer;
  Suffix: UnicodeString;
begin
  Ms := DateValue(AValue);
  if IsNaN(Ms) then
    Exit('Invalid Date');
  D := EncodeDate(1970, 1, 1) + Ms / MSecsPerDay;
  if TimeZone <> 'UTC' then
    D := UniversalTimeToLocal(D);
  DecodeDate(D, Y, M, Da);
  DecodeTime(D, H, Mi, Se, MsPart);
  DatePart := '';
  if ShowMonth then
    DatePart := DatePart + IntToStr(M);
  if ShowDay then
  begin
    if DatePart <> '' then DatePart := DatePart + '/';
    DatePart := DatePart + IntToStr(Da);
  end;
  if ShowYear then
  begin
    if DatePart <> '' then DatePart := DatePart + '/';
    DatePart := DatePart + IntToStr(Y);
  end;
  TimePart := '';
  if ShowHour then
  begin
    if Hour12 then
    begin
      Hour := H mod 12;
      if Hour = 0 then Hour := 12;
      Suffix := ' AM';
      if H >= 12 then Suffix := ' PM';
      TimePart := IntToStr(Hour);
    end
    else
      TimePart := IntToStr(H);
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
    Result := DatePart + ', ' + TimePart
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
end;

function TJSIntlCollator.CompareValues(const ALeft,
  ARight: TJSValue): Integer;
var
  A, B: UnicodeString;
begin
  A := ALeft.ToString;
  B := ARight.ToString;
  if Sensitivity = 'base' then
    Result := CompareText(A, B)
  else
    Result := CompareStr(A, B);
  if Result < 0 then Result := -1
  else if Result > 0 then Result := 1;
end;

constructor TJSIntlPluralRules.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Intl.PluralRules');
  Locale := 'en-US';
  RuleType := 'cardinal';
end;

function TJSIntlPluralRules.SelectValue(const AValue: TJSValue): UnicodeString;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if IsNaN(N) then
    Exit('other');
  N := Abs(N);
  if (RuleType = 'ordinal') then
    Exit('other');
  if (N = 1) and (Frac(N) = 0) then
    Result := 'one'
  else
    Result := 'other';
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
  Setup;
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
  Obj.Locale := LocaleFromArg(LocaleArg);
  S := OptionString(Opt, 'style', 'decimal');
  if S = 'percent' then Obj.Style := insPercent
  else if S = 'currency' then Obj.Style := insCurrency;
  Obj.Currency := OptionString(Opt, 'currency', 'USD');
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
  Obj.Locale := LocaleFromArg(LocaleArg);
  Obj.TimeZone := OptionString(Opt, 'timeZone', 'local');
  Obj.Hour12 := OptionBool(Opt, 'hour12', True);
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
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Obj := TJSIntlCollator.Create(FHeap, FCollatorPrototype);
  Heap.Register(Obj);
  Obj.Locale := LocaleFromArg(LocaleArg);
  Obj.Sensitivity := OptionString(OptionsObject(OptionsArg), 'sensitivity',
    'variant');
  Obj.Numeric := OptionBool(OptionsObject(OptionsArg), 'numeric', False);
  Result := Obj;
end;

function TJSIntlSupport.PluralRulesCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSIntlPluralRules;
  LocaleArg, OptionsArg: TJSValue;
begin
  LocaleArg := ArgAt(AArgs, 0, Heap.Undefined);
  OptionsArg := ArgAt(AArgs, 1, Heap.Undefined);
  if LocaleArg.IsObject and OptionsArg.IsUndefined then
  begin
    OptionsArg := LocaleArg;
    LocaleArg := Heap.Undefined;
  end;
  Obj := TJSIntlPluralRules.Create(FHeap, FPluralRulesPrototype);
  Heap.Register(Obj);
  Obj.Locale := LocaleFromArg(LocaleArg);
  Obj.RuleType := OptionString(OptionsObject(OptionsArg), 'type', 'cardinal');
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
    O.DefineDataProperty('numberingSystem', Heap.NewString('latn'),
      True, True, True);
    O.DefineDataProperty('useGrouping', Heap.NewBoolean(
      TJSIntlNumberFormat(AThis).UseGrouping), True, True, True);
    O.DefineDataProperty('minimumIntegerDigits', Heap.NewNumber(
      TJSIntlNumberFormat(AThis).MinimumIntegerDigits), True, True, True);
    O.DefineDataProperty('minimumFractionDigits', Heap.NewNumber(
      TJSIntlNumberFormat(AThis).MinimumFractionDigits), True, True, True);
    O.DefineDataProperty('maximumFractionDigits', Heap.NewNumber(
      TJSIntlNumberFormat(AThis).MaximumFractionDigits), True, True, True);
  end
  else if AThis is TJSIntlDateTimeFormat then
  begin
    O.DefineDataProperty('locale', Heap.NewString(TJSIntlDateTimeFormat(AThis).Locale),
      True, True, True);
    O.DefineDataProperty('timeZone', Heap.NewString(TJSIntlDateTimeFormat(AThis).TimeZone),
      True, True, True);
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
  end
  else if AThis is TJSIntlPluralRules then
  begin
    O.DefineDataProperty('locale', Heap.NewString(TJSIntlPluralRules(AThis).Locale),
      True, True, True);
    O.DefineDataProperty('type', Heap.NewString(TJSIntlPluralRules(AThis).RuleType),
      True, True, True);
  end
  else
    raise EJSThrow.Create('TypeError: resolvedOptions on incompatible receiver',
      nil, 0, 0);
  Result := O;
end;

function TJSIntlSupport.SupportedLocalesOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Arr: TJSArray;
  V: TJSValue;
begin
  Arr := Heap.NewArray(Heap.ArrayPrototype);
  V := ArgAt(AArgs, 0, Heap.Undefined);
  if V.IsObject then
  begin
    V := TJSObject(V).Get('0');
    if not V.IsUndefined then
      AppendArrayValue(FHeap, Arr,
        Heap.NewString(IntlCanonicalLocale(V.ToString)));
  end
  else if not V.IsUndefined then
    AppendArrayValue(FHeap, Arr,
      Heap.NewString(IntlCanonicalLocale(V.ToString)));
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
