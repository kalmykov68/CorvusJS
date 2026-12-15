unit jsdate;
{$mode objfpc}{$H+}

{ jsdate — объект Date и преобразования времени.
  Назначение: TJSDate с time value в миллисекундах от эпохи, конструктор Date,
  UTC/local getters, toString/toUTCString/toISOString/toJSON, Date.now/parse/UTC.
  Устройство: хранит Double time value; локальное/UTC время считается через
  DateUtils (LocalTimeToUniversal, DateTimeToUnix, UnixToDateTime); строки
  форматируются FormatDateTime, ISO-разбор поддерживает базовый формат.
  Связи: TJSDateSupport регистрирует Date в jsengine; использует jscore.
  EN: Purpose: Date object with epoch-ms time value, constructor/getters/formatting/parse helpers.
  EN: Design: stores Double time value; local/UTC via DateUtils; formatting via FormatDateTime.
  EN: Links: TJSDateSupport registers Date in jsengine; uses jscore.

  EN: jsdate — Date object and time conversions.
  Purpose: TJSDate with millisecond epoch time value, Date constructor,
  UTC/local getters, toString/toUTCString/toISOString/toJSON, Date.now/parse/UTC.
  Design: stores Double time value; local/UTC time is computed via DateUtils
  (LocalTimeToUniversal, DateTimeToUnix, UnixToDateTime); strings are formatted
  with FormatDateTime, ISO parsing supports basic format.
  Links: TJSDateSupport registers Date in jsengine; uses jscore. }

interface

uses
  SysUtils, Classes, DateUtils, Math, jscore, jsvm;

type
  TJSDate = class(TJSObject)
  public
    TimeMs: Double;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const ATimeMs: Double);
    function DefaultValue(AHint: TJSValueKind): TJSValue; override;
  end;

  TDateOp = (doGetTime, doValueOf, doToString, doToUTCString, doToISOString,
    doToJSON, doGetFullYear, doGetMonth, doGetDate, doGetDay, doGetHours,
    doGetMinutes, doGetSeconds, doGetMilliseconds, doGetTimezoneOffset,
    doGetUTCFullYear, doGetUTCMonth, doGetUTCDate, doGetUTCDay, doGetUTCHours,
    doGetUTCMinutes, doGetUTCSeconds, doGetUTCMilliseconds, doGetYear,
    doSetTime, doSetFullYear, doSetMonth, doSetDate, doSetHours, doSetMinutes,
    doSetSeconds, doSetMilliseconds, doSetUTCFullYear, doSetUTCMonth,
    doSetUTCDate, doSetUTCHours, doSetUTCMinutes, doSetUTCSeconds,
    doSetUTCMilliseconds, doSetYear, doToLocaleString, doToLocaleDateString,
    doToLocaleTimeString, doToDateString, doToTimeString);

  TJSDateSupport = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    function DateConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function DateMethod(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function DateNow(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function DateParse(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function DateUTC(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineMethod(AObject: TJSObject; const AName: AnsiString;
      AOp: TDateOp; ALength: Integer);
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject);
    procedure Setup;
  end;

function JSNowMs: Double;
function JSDateParseValue(const S: UnicodeString): Double;
function JSDateToString(const ATimeMs: Double): UnicodeString;
function JSDateToISOString(const ATimeMs: Double): UnicodeString;

implementation

const
  MsPerDay = 86400000.0;

// ES5 TimeClip: NaN/±Infinity/|v|>8.64e15 -> NaN, иначе ToInteger.
// EN: ES5 TimeClip: NaN/±Infinity/|v|>8.64e15 -> NaN, otherwise ToInteger.
function TimeClip(const V: Double): Double;
begin
  if IsNaN(V) or IsInfinite(V) or (Abs(V) > 8640000000000000.0) then
    Exit(NaN);
  Result := Trunc(V);
end;

function JSNowMs: Double;
var
  U: TDateTime;
begin
  U := LocalTimeToUniversal(Now);
  Result := Double(DateTimeToUnix(U, True)) * 1000.0 + MilliSecondOfTheSecond(U);
end;

function LocalToMs(const ADateTime: TDateTime): Double;
var
  U: TDateTime;
begin
  U := LocalTimeToUniversal(ADateTime);
  Result := Double(DateTimeToUnix(U, True)) * 1000.0 + MilliSecondOfTheSecond(ADateTime);
end;

function MsToUTC(const ATimeMs: Double): TDateTime;
var
  Secs: Int64;
  MS: Double;
begin
  Secs := Floor(ATimeMs / 1000.0);
  MS := ATimeMs - Double(Secs) * 1000.0;
  Result := UnixToDateTime(Secs, True) + MS / MsPerDay;
end;

function MsToLocal(const ATimeMs: Double): TDateTime;
begin
  Result := UniversalTimeToLocal(MsToUTC(ATimeMs));
end;

function FloorDiv64(A, B: Int64): Int64;
begin
  Result := A div B;
  if (A mod B <> 0) and ((A < 0) <> (B < 0)) then
    Dec(Result);
end;

// Дни от 1970-01-01 для пролептического григорианского календаря.
// EN: Days since 1970-01-01 for proleptic Gregorian calendar.
function DaysFromCivil(AYear, AMonth, ADay: Int64): Int64;
var
  Y, M, Era, Yoe, Doy, Doe: Int64;
begin
  Y := AYear;
  M := AMonth;
  if M <= 2 then
    Dec(Y);
  Era := FloorDiv64(Y, 400);
  Yoe := Y - Era * 400;
  if M > 2 then
    Dec(M, 3)
  else
    Inc(M, 9);
  Doy := (153 * M + 2) div 5 + ADay - 1;
  Doe := Yoe * 365 + Yoe div 4 - Yoe div 100 + Doy;
  Result := Era * 146097 + Doe - 719468;
end;

// ES5 MakeDay/MakeTime: компоненты нормализуются (месяц/день/часы могут
// выходить за диапазон), затем local/UTC переводится в time value.
// EN: ES5 MakeDay/MakeTime: components are normalized (month/day/hours may
// EN: go out of range), then local/UTC is converted to time value.
function CivilToMsLocal(AYear, AMonth, ADay, AHour, AMinute, ASecond,
  AMilliSecond: Integer): Double; forward;

function ComponentsToMs(AYear, AMonth, ADay, AHour, AMinute, ASecond,
  AMilliSecond: Integer; AUTC: Boolean): Double;
var
  Y, M, Days, TimeMs: Int64;
  DT: TDateTime;
begin
  Y := AYear;
  M := AMonth;
  if M < 0 then
  begin
    Inc(Y, FloorDiv64(M, 12));
    M := M - FloorDiv64(M, 12) * 12;
  end
  else if M >= 12 then
  begin
    Inc(Y, M div 12);
    M := M mod 12;
  end;
  Inc(M);
  Days := DaysFromCivil(Y, M, 1) + (Int64(ADay) - 1);
  TimeMs := (Int64(AHour) * 3600 + Int64(AMinute) * 60 + ASecond) * 1000 +
    AMilliSecond;
  if AUTC then
    Result := Double(Days * 86400000 + TimeMs)
  else if (Y < 1) or (Y > 9999) then
    Result := CivilToMsLocal(Y, M, Int64(ADay), AHour, AMinute, ASecond,
      AMilliSecond)
  else
  begin
    // Локальная полночь переводится в UTC отдельно от времени суток: иначе
    // TDateTime теряет миллисекунды на больших отрицательных датах.
    // EN: Local midnight is converted to UTC separately from time-of-day: otherwise
    // EN: TDateTime loses milliseconds on large negative dates.
    DT := UnixToDateTime(Days * 86400, True);
    Result := LocalToMs(DT) + TimeMs;
  end;
end;

// Обратное к DaysFromCivil (Howard Hinnant), включая отрицательные годы.
// EN: Inverse of DaysFromCivil (Howard Hinnant), including negative years.
procedure CivilFromDays(Z: Int64; out AYear, AMonth, ADay: Integer);
var
  Era, Doe, Yoe, Y, Doy, Mp, D, M: Int64;
begin
  Inc(Z, 719468);
  if Z >= 0 then
    Era := Z div 146097
  else
    Era := (Z - 146096) div 146097;
  Doe := Z - Era * 146097;
  Yoe := (Doe - Doe div 1460 + Doe div 36524 - Doe div 146096) div 365;
  Y := Yoe + Era * 400;
  Doy := Doe - (365 * Yoe + Yoe div 4 - Yoe div 100);
  Mp := (5 * Doy + 2) div 153;
  D := Doy - (153 * Mp + 2) div 5 + 1;
  M := Mp + 3;
  if M > 12 then
    M := M - 12;
  if M <= 2 then
    Inc(Y);
  AYear := Y;
  AMonth := M;
  ADay := D;
end;

// Текущее локальное смещение (без полной tz-базы) для экстремальных дат,
// которые не помещаются в TDateTime.
// EN: Current local offset (without full tz database) for extreme dates
// EN: that do not fit into TDateTime.
function LocalOffsetMs: Double;
begin
  Result := LocalToMs(UnixToDateTime(0, True));
end;

// Разложение time value на civil-поля без TDateTime; нужно для годов вне
// диапазона 1..9999.
// EN: Decompose time value into civil fields without TDateTime; needed for years outside
// EN: the 1..9999 range.
procedure MsToCivilParts(const ATimeMs: Double; ALocal: Boolean;
  out Y, Mo, D, H, Mi, Se, Ms: Integer);
var
  TotalMs, Offset: Double;
  IMs, Days, Rem: Int64;
begin
  if ALocal then
    Offset := LocalOffsetMs
  else
    Offset := 0;
  TotalMs := ATimeMs + Offset;
  IMs := Trunc(TotalMs);
  Days := FloorDiv64(IMs, 86400000);
  Rem := IMs - Days * 86400000;
  CivilFromDays(Days, Y, Mo, D);
  H := Rem div 3600000;
  Rem := Rem mod 3600000;
  Mi := Rem div 60000;
  Rem := Rem mod 60000;
  Se := Rem div 1000;
  Ms := Rem mod 1000;
end;

function IsExtremeTime(const ATimeMs: Double): Boolean;
begin
  Result := IsNaN(ATimeMs) or (ATimeMs < -62135596800000.0) or
    (ATimeMs > 253402300799999.0);
end;

function CivilToMsLocal(AYear, AMonth, ADay, AHour, AMinute, ASecond,
  AMilliSecond: Integer): Double;
var
  Days, TimeMs: Int64;
begin
  Days := DaysFromCivil(AYear, AMonth, ADay);
  TimeMs := (Int64(AHour) * 3600 + Int64(AMinute) * 60 + ASecond) * 1000 +
    AMilliSecond;
  Result := Double(Days * 86400000 + TimeMs) - LocalOffsetMs;
end;

function TryParseDate(const S: UnicodeString; out ATimeMs: Double): Boolean;
var
  T: UnicodeString;
  Y, Mo, D, H, Mi, Se, Ms: Integer;
  P, N, OffsetMinutes, OffH, OffM: Integer;
  UTC, DateOnly, HasOffset: Boolean;
  OffSign: WideChar;

  function ReadInt(out V: Integer): Boolean;
  begin
    V := 0;
    Result := False;
    while (P <= Length(T)) and (T[P] >= '0') and (T[P] <= '9') do
    begin
      V := V * 10 + (Ord(T[P]) - Ord('0'));
      Inc(P);
      Result := True;
    end;
  end;

begin
  ATimeMs := NaN;
  T := JSTrim(S);
  if T = '' then
    Exit(False);
  P := 1;
  if not ReadInt(Y) then Exit(False);
  if (P > Length(T)) or (T[P] <> '-') then Exit(False);
  Inc(P);
  if not ReadInt(Mo) then Exit(False);
  if (P > Length(T)) or (T[P] <> '-') then Exit(False);
  Inc(P);
  if not ReadInt(D) then Exit(False);
  H := 0; Mi := 0; Se := 0; Ms := 0;
  DateOnly := True;
  UTC := False;
  if (P <= Length(T)) and ((T[P] = 'T') or (T[P] = ' ')) then
  begin
    DateOnly := False;
    Inc(P);
    if not ReadInt(H) then Exit(False);
    if (P > Length(T)) or (T[P] <> ':') then Exit(False);
    Inc(P);
    if not ReadInt(Mi) then Exit(False);
    if (P <= Length(T)) and (T[P] = ':') then
    begin
      Inc(P);
      if not ReadInt(Se) then Exit(False);
      if (P <= Length(T)) and (T[P] = '.') then
      begin
        Inc(P);
        N := 0;
        Ms := 0;
        while (P <= Length(T)) and (T[P] >= '0') and (T[P] <= '9') do
        begin
          if N < 3 then
            Ms := Ms * 10 + (Ord(T[P]) - Ord('0'));
          Inc(P);
          Inc(N);
        end;
        while N < 3 do
        begin
          Ms := Ms * 10;
          Inc(N);
        end;
      end;
    end;
  end;

  HasOffset := False;
  OffsetMinutes := 0;
  OffH := 0;
  OffM := 0;
  if (not DateOnly) and (P <= Length(T)) and
    ((T[P] = 'Z') or (T[P] = 'z')) then
  begin
    HasOffset := True;
    Inc(P);
  end
  else if (not DateOnly) and (P <= Length(T)) and
    ((T[P] = '+') or (T[P] = '-')) then
  begin
    HasOffset := True;
    OffSign := T[P];
    Inc(P);
    if not ReadInt(OffH) then Exit(False);
    if (P > Length(T)) or (T[P] <> ':') then Exit(False);
    Inc(P);
    if not ReadInt(OffM) then Exit(False);
    OffsetMinutes := OffH * 60 + OffM;
    if OffSign = '-' then OffsetMinutes := -OffsetMinutes;
  end;
  if P <= Length(T) then
    Exit(False);
  if (Mo < 1) or (Mo > 12) or (D < 1) or (D > 31) or
    (H < 0) or (H > 24) or (Mi < 0) or (Mi > 59) or
    (Se < 0) or (Se > 59) then
    Exit(False);
  if (H = 24) and ((Mi <> 0) or (Se <> 0) or (Ms <> 0)) then
    Exit(False);
  if HasOffset and ((OffH > 23) or (OffM > 59)) then
    Exit(False);
  if DateOnly then
    UTC := True
  else if HasOffset then
    UTC := True;
  ATimeMs := ComponentsToMs(Y, Mo - 1, D, H, Mi, Se, Ms, UTC);
  if HasOffset then
    ATimeMs := ATimeMs - Double(OffsetMinutes) * 60000.0;
  Result := not IsNaN(ATimeMs);
end;

// Date.parse: пока поддерживается базовый ISO-подобный формат; при ошибке
// возвращается NaN, а не исключение.
// EN: Date.parse: currently supports basic ISO-like format; on error
// EN: returns NaN, not an exception.
function JSDateParseValue(const S: UnicodeString): Double;
begin
  if not TryParseDate(S, Result) then
    Result := NaN;
end;

function Z2(const N: Integer): AnsiString;
begin
  Result := Format('%.2d', [N]);
end;

// Локальная строка Date с GMT-смещением; для NaN — 'Invalid Date'.
// EN: Local Date string with GMT offset; for NaN — 'Invalid Date'.
function JSDateToString(const ATimeMs: Double): UnicodeString;
var
  D: TDateTime;
  Off: Integer;
  Sign: Char;
begin
  if IsNaN(ATimeMs) then
    Exit('Invalid Date');
  D := MsToLocal(ATimeMs);
  Off := Round((MsToUTC(ATimeMs) - D) * MsPerDay / 60000.0);
  if Off <= 0 then
  begin
    Sign := '+';
    Off := -Off;
  end
  else
    Sign := '-';
  Result := UnicodeString(FormatDateTime('ddd mmm dd yyyy hh:nn:ss',
    D)) + ' GMT' + UnicodeString(Sign) + UnicodeString(Z2(Off div 60)) +
    UnicodeString(Z2(Off mod 60));
end;

// ISO-8601 UTC с миллисекундами и 'Z'; NaN даёт RangeError, как в ES5.
// EN: ISO-8601 UTC with milliseconds and 'Z'; NaN gives RangeError, as in ES5.
function JSDateToISOString(const ATimeMs: Double): UnicodeString;
var
  D: TDateTime;
  MS: Integer;
begin
  if IsNaN(ATimeMs) then
    raise EJSThrow.Create('RangeError: invalid date', nil, 0, 0);
  D := MsToUTC(ATimeMs);
  MS := MilliSecondOfTheSecond(D);
  Result := UnicodeString(FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', D)) + '.' +
    UnicodeString(Format('%.3d', [MS])) + 'Z';
end;

// Date default hint — string (в отличие от обычных объектов).
// EN: Date default hint is string (unlike ordinary objects).
function TJSDate.DefaultValue(AHint: TJSValueKind): TJSValue;
begin
  if AHint = jvkNumber then
    Result := Heap.NewNumber(TimeMs)
  else
    Result := Heap.NewString(JSDateToString(TimeMs));
end;

constructor TJSDate.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const ATimeMs: Double);
begin
  inherited Create(AHeap, APrototype, 'Date');
  TimeMs := ATimeMs;
end;

constructor TJSDateSupport.Create(AHeap: TJSHeap; AGlobal: TJSObject);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
end;

procedure TJSDateSupport.DefineMethod(AObject: TJSObject;
  const AName: AnsiString; AOp: TDateOp; ALength: Integer);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, @DateMethod,
    Pointer(PtrInt(Ord(AOp))));
  AObject.DefineDataProperty(UnicodeString(AName), Fn, True, False, True);
end;

// Регистрирует Date.prototype get*/setTime и конструктор Date (UTC-геттеры
// и часть сеттеров реализуются в DateMethod).
// EN: Registers Date.prototype get*/setTime and Date constructor (UTC getters
// EN: and some setters are implemented in DateMethod).
procedure TJSDateSupport.Setup;
var
  Proto, Ctor: TJSObject;
  Fn: TJSFunction;
  Names: array[0..44] of AnsiString;
  I: Integer;
begin
  Proto := FHeap.NewObject(FHeap.ObjectPrototype);
  Names[Ord(doGetTime)] := 'getTime';
  Names[Ord(doValueOf)] := 'valueOf';
  Names[Ord(doToString)] := 'toString';
  Names[Ord(doToUTCString)] := 'toUTCString';
  Names[Ord(doToISOString)] := 'toISOString';
  Names[Ord(doToJSON)] := 'toJSON';
  Names[Ord(doGetFullYear)] := 'getFullYear';
  Names[Ord(doGetMonth)] := 'getMonth';
  Names[Ord(doGetDate)] := 'getDate';
  Names[Ord(doGetDay)] := 'getDay';
  Names[Ord(doGetHours)] := 'getHours';
  Names[Ord(doGetMinutes)] := 'getMinutes';
  Names[Ord(doGetSeconds)] := 'getSeconds';
  Names[Ord(doGetMilliseconds)] := 'getMilliseconds';
  Names[Ord(doGetTimezoneOffset)] := 'getTimezoneOffset';
  Names[Ord(doGetUTCFullYear)] := 'getUTCFullYear';
  Names[Ord(doGetUTCMonth)] := 'getUTCMonth';
  Names[Ord(doGetUTCDate)] := 'getUTCDate';
  Names[Ord(doGetUTCDay)] := 'getUTCDay';
  Names[Ord(doGetUTCHours)] := 'getUTCHours';
  Names[Ord(doGetUTCMinutes)] := 'getUTCMinutes';
  Names[Ord(doGetUTCSeconds)] := 'getUTCSeconds';
  Names[Ord(doGetUTCMilliseconds)] := 'getUTCMilliseconds';
  Names[Ord(doGetYear)] := 'getYear';
  Names[Ord(doSetTime)] := 'setTime';
  Names[Ord(doSetFullYear)] := 'setFullYear';
  Names[Ord(doSetMonth)] := 'setMonth';
  Names[Ord(doSetDate)] := 'setDate';
  Names[Ord(doSetHours)] := 'setHours';
  Names[Ord(doSetMinutes)] := 'setMinutes';
  Names[Ord(doSetSeconds)] := 'setSeconds';
  Names[Ord(doSetMilliseconds)] := 'setMilliseconds';
  Names[Ord(doSetUTCFullYear)] := 'setUTCFullYear';
  Names[Ord(doSetUTCMonth)] := 'setUTCMonth';
  Names[Ord(doSetUTCDate)] := 'setUTCDate';
  Names[Ord(doSetUTCHours)] := 'setUTCHours';
  Names[Ord(doSetUTCMinutes)] := 'setUTCMinutes';
  Names[Ord(doSetUTCSeconds)] := 'setUTCSeconds';
  Names[Ord(doSetUTCMilliseconds)] := 'setUTCMilliseconds';
  Names[Ord(doSetYear)] := 'setYear';
  Names[Ord(doToLocaleString)] := 'toLocaleString';
  Names[Ord(doToLocaleDateString)] := 'toLocaleDateString';
  Names[Ord(doToLocaleTimeString)] := 'toLocaleTimeString';
  Names[Ord(doToDateString)] := 'toDateString';
  Names[Ord(doToTimeString)] := 'toTimeString';
  for I := Ord(doGetTime) to Ord(doToTimeString) do
    if Names[I] <> '' then
      DefineMethod(Proto, Names[I], TDateOp(I), 1);
  // Annex B: toGMTString — тот же function object, что и toUTCString.
  // EN: Annex B: toGMTString is the same function object as toUTCString.
  Proto.DefineDataProperty('toGMTString', Proto.Get('toUTCString'),
    True, False, True);
  Fn := FHeap.NewNativeFunction('Date', 7, @DateConstructor, nil);
  Fn.IsConstructor := True;
  Fn.DefineDataProperty('prototype', Proto, False, False, False);
  Proto.DefineDataProperty('constructor', Fn, True, False, True);
  Fn.DefineDataProperty('now', FHeap.NewNativeFunction('now', 0, @DateNow, nil),
    True, False, True);
  Fn.DefineDataProperty('parse', FHeap.NewNativeFunction('parse', 1, @DateParse, nil),
    True, False, True);
  Fn.DefineDataProperty('UTC', FHeap.NewNativeFunction('UTC', 7, @DateUTC, nil),
    True, False, True);
  FGlobal.DefineDataProperty('Date', Fn, True, False, True);
end;

// Date(): без аргументов — now; один аргумент — time value/ISO-строка;
// несколько — локальные компоненты с нормализацией.
// EN: Date(): no args — now; one arg — time value/ISO string;
// EN: multiple — local components with normalization.
function TJSDateSupport.DateConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  D: TJSDate;
  V: Double;
  Y, Mo, Da, H, Mi, S, Ms: Integer;
  I: Integer;
  Arg: TJSValue;
begin
  // Date(...) как функция игнорирует аргументы и возвращает текущее время.
  // EN: Date(...) as function ignores arguments and returns current time string.
  if not FHeap.NativeConstructing then
    Exit(FHeap.NewString(JSDateToString(JSNowMs)));
  V := JSNowMs;
  if AArgs.Count = 1 then
  begin
    Arg := AArgs.ValueAt(0);
    if Arg.IsString then
      V := TimeClip(JSDateParseValue(Arg.StringValue))
    else
      V := TimeClip(Arg.ToNumber);
  end
  else if AArgs.Count > 1 then
  begin
    Y := Integer(Trunc(AArgs.ValueAt(0).ToNumber));
    if (Y >= 0) and (Y <= 99) then Inc(Y, 1900);
    if AArgs.Count > 1 then Mo := Integer(Trunc(AArgs.ValueAt(1).ToNumber)) else Mo := 0;
    if AArgs.Count > 2 then Da := Integer(Trunc(AArgs.ValueAt(2).ToNumber)) else Da := 1;
    if AArgs.Count > 3 then H := Integer(Trunc(AArgs.ValueAt(3).ToNumber)) else H := 0;
    if AArgs.Count > 4 then Mi := Integer(Trunc(AArgs.ValueAt(4).ToNumber)) else Mi := 0;
    if AArgs.Count > 5 then S := Integer(Trunc(AArgs.ValueAt(5).ToNumber)) else S := 0;
    if AArgs.Count > 6 then Ms := Integer(Trunc(AArgs.ValueAt(6).ToNumber)) else Ms := 0;
    V := TimeClip(ComponentsToMs(Y, Mo, Da, H, Mi, S, Ms, False));
  end;
  D := TJSDate.Create(FHeap, TJSObject(TJSObject(FGlobal.Get('Date')).Get('prototype')),
    V);
  FHeap.Register(D);
  Result := D;
end;

function TJSDateSupport.DateNow(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewNumber(JSNowMs);
end;

function TJSDateSupport.DateParse(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AArgs.Count = 0 then
    Result := FHeap.NewNumber(NaN)
  else
    Result := FHeap.NewNumber(TimeClip(JSDateParseValue(AArgs.ValueAt(0).ToString)));
end;

// Date.UTC: компоненты интерпретируются как UTC; год 0..99 сдвигается на 1900.
// EN: Date.UTC: components are interpreted as UTC; year 0..99 is shifted by 1900.
function TJSDateSupport.DateUTC(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Y, Mo, Da, H, Mi, S, Ms: Integer;
begin
  if AArgs.Count < 2 then
    Exit(FHeap.NewNumber(NaN));
  Y := Integer(Trunc(AArgs.ValueAt(0).ToNumber));
  if (Y >= 0) and (Y <= 99) then Inc(Y, 1900);
  Mo := Integer(Trunc(AArgs.ValueAt(1).ToNumber));
  if AArgs.Count > 2 then Da := Integer(Trunc(AArgs.ValueAt(2).ToNumber)) else Da := 1;
  if AArgs.Count > 3 then H := Integer(Trunc(AArgs.ValueAt(3).ToNumber)) else H := 0;
  if AArgs.Count > 4 then Mi := Integer(Trunc(AArgs.ValueAt(4).ToNumber)) else Mi := 0;
  if AArgs.Count > 5 then S := Integer(Trunc(AArgs.ValueAt(5).ToNumber)) else S := 0;
  if AArgs.Count > 6 then Ms := Integer(Trunc(AArgs.ValueAt(6).ToNumber)) else Ms := 0;
  Result := FHeap.NewNumber(ComponentsToMs(Y, Mo, Da, H, Mi, S, Ms, True));
end;

function ArgNum(AArgs: TJSValueList; AIndex: Integer; ADefault: Double): Double;
begin
  if (AArgs <> nil) and (AArgs.Count > AIndex) then
    Result := AArgs.ValueAt(AIndex).ToNumber
  else
    Result := ADefault;
end;

// Применяет set*-операцию к компонентам даты. Отсутствующие аргументы
// сохраняют текущие поля; AUTC выбирает local/UTC-представление.
// EN: Applies set* operation to date components. Missing arguments
// EN: preserve current fields; AUTC selects local/UTC representation.
function ApplyDateSet(ATimeMs: Double; AArgs: TJSValueList; AUTC: Boolean;
  AOp: TDateOp): Double;
var
  DT: TDateTime;
  Y, Mo, D, H, Mi, Se, Ms: Integer;
  WasNaN: Boolean;
begin
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit(NaN);
  WasNaN := IsNaN(ATimeMs);
  if WasNaN then
    ATimeMs := 0;
  // При NaN spec берёт +0 как уже локальные компоненты, а не LocalTime(+0).
  // EN: For NaN spec takes +0 as already-local components, not LocalTime(+0).
  if (not WasNaN) and IsExtremeTime(ATimeMs) then
    MsToCivilParts(ATimeMs, not AUTC, Y, Mo, D, H, Mi, Se, Ms)
  else
  begin
    if AUTC or WasNaN then
      DT := MsToUTC(ATimeMs)
    else
      DT := MsToLocal(ATimeMs);
    Y := YearOf(DT);
    Mo := MonthOf(DT) - 1;
    D := DayOf(DT);
    H := HourOf(DT);
    Mi := MinuteOf(DT);
    Se := SecondOf(DT);
    Ms := MilliSecondOfTheSecond(DT);
  end;
  case AOp of
    doSetMilliseconds, doSetUTCMilliseconds:
      Ms := Trunc(ArgNum(AArgs, 0, Ms));
    doSetSeconds, doSetUTCSeconds:
      begin
        Se := Trunc(ArgNum(AArgs, 0, Se));
        Ms := Trunc(ArgNum(AArgs, 1, Ms));
      end;
    doSetMinutes, doSetUTCMinutes:
      begin
        Mi := Trunc(ArgNum(AArgs, 0, Mi));
        Se := Trunc(ArgNum(AArgs, 1, Se));
        Ms := Trunc(ArgNum(AArgs, 2, Ms));
      end;
    doSetHours, doSetUTCHours:
      begin
        H := Trunc(ArgNum(AArgs, 0, H));
        Mi := Trunc(ArgNum(AArgs, 1, Mi));
        Se := Trunc(ArgNum(AArgs, 2, Se));
        Ms := Trunc(ArgNum(AArgs, 3, Ms));
      end;
    doSetDate, doSetUTCDate:
      D := Trunc(ArgNum(AArgs, 0, D));
    doSetMonth, doSetUTCMonth:
      begin
        Mo := Trunc(ArgNum(AArgs, 0, Mo));
        D := Trunc(ArgNum(AArgs, 1, D));
      end;
    doSetFullYear, doSetUTCFullYear:
      begin
        Y := Trunc(ArgNum(AArgs, 0, Y));
        Mo := Trunc(ArgNum(AArgs, 1, Mo));
        D := Trunc(ArgNum(AArgs, 2, D));
      end;
    doSetYear:
      begin
        Y := Trunc(ArgNum(AArgs, 0, Y));
        if (Y >= 0) and (Y <= 99) then
          Inc(Y, 1900);
      end;
  else
    Exit(NaN);
  end;
  Result := ComponentsToMs(Y, Mo, D, H, Mi, Se, Ms, AUTC);
end;

// Общий диспетчер Date.prototype: операция закодирована в UserData;
// локальные и UTC-геттеры используют разные преобразования TDateTime.
// EN: Common Date.prototype dispatcher: operation is encoded in UserData;
// EN: local and UTC getters use different TDateTime conversions.
function TJSDateSupport.DateMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TDateOp;
  D: TJSDate;
  T: Double;
  DT, UT, LT: TDateTime;
  Off, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml: Integer;
  DayIdx: Int64;
begin
  Op := TDateOp(PtrInt(AUserData));
  if not (AThis is TJSDate) then
    raise EJSThrow.Create('TypeError: Date method on non-date', nil, 0, 0);
  D := TJSDate(AThis);
  T := D.TimeMs;
  case Op of
    doGetTime, doValueOf:
      Result := FHeap.NewNumber(T);
    doToString:
      Result := FHeap.NewString(JSDateToString(T));
    doToUTCString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        UT := MsToUTC(T);
        Result := FHeap.NewString(UnicodeString(FormatDateTime(
          'ddd, dd mmm yyyy hh:nn:ss', UT)) + ' GMT');
      end;
    doToISOString:
      Result := FHeap.NewString(JSDateToISOString(T));
    doToJSON:
      begin
        if IsNaN(T) then
          Result := FHeap.Null
        else
          Result := FHeap.NewString(JSDateToISOString(T));
      end;
    doGetTimezoneOffset:
      begin
        if IsNaN(T) then Exit(FHeap.NewNumber(NaN));
        Off := Round((MsToUTC(T) - MsToLocal(T)) * MsPerDay / 60000.0);
        Result := FHeap.NewNumber(Off);
      end;
    doGetFullYear, doGetMonth, doGetDate, doGetDay, doGetHours, doGetMinutes,
    doGetSeconds, doGetMilliseconds, doGetYear:
      begin
        if IsNaN(T) then Exit(FHeap.NewNumber(NaN));
        if IsExtremeTime(T) then
        begin
          MsToCivilParts(T, True, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml);
          case Op of
            doGetFullYear: Result := FHeap.NewNumber(Yr);
            doGetYear: Result := FHeap.NewNumber(Yr - 1900);
            doGetMonth: Result := FHeap.NewNumber(MoNum - 1);
            doGetDate: Result := FHeap.NewNumber(DayNum);
            doGetDay:
              begin
                DayIdx := (DaysFromCivil(Yr, MoNum, DayNum) + 4) mod 7;
                if DayIdx < 0 then
                  Inc(DayIdx, 7);
                Result := FHeap.NewNumber(DayIdx);
              end;
            doGetHours: Result := FHeap.NewNumber(Hr);
            doGetMinutes: Result := FHeap.NewNumber(Mn);
            doGetSeconds: Result := FHeap.NewNumber(Sc);
            doGetMilliseconds: Result := FHeap.NewNumber(Ml);
          else
            Result := FHeap.NewNumber(NaN);
          end;
          Exit;
        end;
        LT := MsToLocal(T);
        case Op of
          doGetFullYear: Result := FHeap.NewNumber(YearOf(LT));
          doGetYear: Result := FHeap.NewNumber(YearOf(LT) - 1900);
          doGetMonth: Result := FHeap.NewNumber(MonthOf(LT) - 1);
          doGetDate: Result := FHeap.NewNumber(DayOf(LT));
          doGetDay: Result := FHeap.NewNumber(DayOfWeek(LT) - 1);
          doGetHours: Result := FHeap.NewNumber(HourOf(LT));
          doGetMinutes: Result := FHeap.NewNumber(MinuteOf(LT));
          doGetSeconds: Result := FHeap.NewNumber(SecondOf(LT));
          doGetMilliseconds: Result := FHeap.NewNumber(MilliSecondOfTheSecond(LT));
        end;
      end;
    doGetUTCFullYear, doGetUTCMonth, doGetUTCDate, doGetUTCDay, doGetUTCHours,
    doGetUTCMinutes, doGetUTCSeconds, doGetUTCMilliseconds:
      begin
        if IsNaN(T) then Exit(FHeap.NewNumber(NaN));
        UT := MsToUTC(T);
        case Op of
          doGetUTCFullYear: Result := FHeap.NewNumber(YearOf(UT));
          doGetUTCMonth: Result := FHeap.NewNumber(MonthOf(UT) - 1);
          doGetUTCDate: Result := FHeap.NewNumber(DayOf(UT));
          doGetUTCDay: Result := FHeap.NewNumber(DayOfWeek(UT) - 1);
          doGetUTCHours: Result := FHeap.NewNumber(HourOf(UT));
          doGetUTCMinutes: Result := FHeap.NewNumber(MinuteOf(UT));
          doGetUTCSeconds: Result := FHeap.NewNumber(SecondOf(UT));
          doGetUTCMilliseconds: Result := FHeap.NewNumber(MilliSecondOfTheSecond(UT));
        end;
      end;
    doToLocaleString:
      Result := FHeap.NewString(JSDateToString(T));
    doToLocaleDateString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        Result := FHeap.NewString(UnicodeString(FormatDateTime('dd.mm.yyyy',
          MsToLocal(T))));
      end;
    doToLocaleTimeString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        Result := FHeap.NewString(UnicodeString(FormatDateTime('hh:nn:ss',
          MsToLocal(T))));
      end;
    doToDateString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        Result := FHeap.NewString(UnicodeString(FormatDateTime('ddd mmm dd yyyy',
          MsToLocal(T))));
      end;
    doToTimeString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        LT := MsToLocal(T);
        Off := Round((MsToUTC(T) - LT) * MsPerDay / 60000.0);
        if Off <= 0 then
          Result := FHeap.NewString(UnicodeString(FormatDateTime('hh:nn:ss', LT)) +
            ' GMT+' + UnicodeString(Z2((-Off) div 60)) +
            UnicodeString(Z2((-Off) mod 60)))
        else
          Result := FHeap.NewString(UnicodeString(FormatDateTime('hh:nn:ss', LT)) +
            ' GMT-' + UnicodeString(Z2(Off div 60)) +
            UnicodeString(Z2(Off mod 60)));
      end;
    doSetTime:
      begin
        if (AArgs = nil) or (AArgs.Count = 0) then
          Exit(FHeap.NewNumber(NaN));
        D.TimeMs := TimeClip(AArgs.ValueAt(0).ToNumber);
        Result := FHeap.NewNumber(D.TimeMs);
      end;
    doSetMilliseconds, doSetSeconds, doSetMinutes, doSetHours, doSetDate,
    doSetMonth, doSetFullYear, doSetYear:
      begin
        D.TimeMs := TimeClip(ApplyDateSet(T, AArgs, False, Op));
        Result := FHeap.NewNumber(D.TimeMs);
      end;
    doSetUTCMilliseconds, doSetUTCSeconds, doSetUTCMinutes, doSetUTCHours,
    doSetUTCDate, doSetUTCMonth, doSetUTCFullYear:
      begin
        D.TimeMs := TimeClip(ApplyDateSet(T, AArgs, True, Op));
        Result := FHeap.NewNumber(D.TimeMs);
      end;
  else
    Result := FHeap.NewNumber(NaN);
  end;
end;

end.
