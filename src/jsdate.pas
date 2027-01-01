unit jsdate;
{$mode objfpc}{$H+}

{ jsdate — объект Date и преобразования времени.
  Per-realm: DateSupport создаётся на каждый realm; DatePrototype/конструктор принадлежат своему realm и newTarget realm учитывается.
  Per-realm: DateSupport is created per realm; DatePrototype/constructor belong to their realm and newTarget realm is honored.
  Смещение локального времени для эпохи 1970-01-01 кэшируется один раз на
  процесс (атомарная инициализация), а DateConstructor берёт прототип прямо из
  FHeap.CurrentRealm.DatePrototype и помечен DeferPrototypeLookup (сам создаёт
  TJSDate и читает NewTarget.prototype, без предварительного receiver-объекта).
  Назначение: TJSDate с time value в миллисекундах от эпохи, конструктор Date,
  UTC/local getters, toString/toUTCString/toISOString/toJSON, Date.now/parse/UTC.
  Устройство: хранит Double time value; календарное разложение UTC и локального
  времени (MakeDay/MakeTime/MsToCivilParts) выполняется гражданской
  арифметикой в Double (DaysFromCivil/CivilFromDays) с постоянным локальным
  смещением хоста, без TDateTime/FormatDateTime, чтобы корректно работать для
  отрицательных лет и дат вне диапазона 1..9999. Строки форматируются из
  civil-полей; ISO-разбор поддерживает знаковый/расширенный год, а также
  форматы toString/toUTCString. Date.prototype[@@toPrimitive] реализует
  string/default/number hints через OrdinaryToPrimitive с пользовательскими
  toString/valueOf; конструктор Date для объектного аргумента вызывает
  ToPrimitive с hint "default", а Date.prototype.toJSON — generic-метод
  (ToPrimitive(number) + toISOString).
  Связи: TJSDateSupport регистрирует Date в jsengine; использует jscore.
  EN: Purpose: Date object with epoch-ms time value, constructor/getters/formatting/parse helpers.
  EN: The local epoch offset is cached once per process (atomic initialization),
  EN: and DateConstructor reads the prototype directly from
  EN: FHeap.CurrentRealm.DatePrototype and sets DeferPrototypeLookup (it creates
  EN: TJSDate itself and reads NewTarget.prototype without a preliminary
  EN: receiver object).
  EN: Design: stores Double time value; UTC/local civil decomposition uses
  Double civil arithmetic and a host local offset (no TDateTime/FormatDateTime),
  so negative and extended years work; formatting uses civil fields; ISO parsing
  supports signed/extended years plus toString/toUTCString formats.
  Date.prototype[@@toPrimitive] implements string/default/number hints through
  OrdinaryToPrimitive with user toString/valueOf; the Date constructor calls
  ToPrimitive with hint "default" for object arguments, and
  Date.prototype.toJSON is generic (ToPrimitive(number) + toISOString).
  EN: Links: TJSDateSupport registers Date in jsengine; uses jscore. }

interface

uses
  SysUtils, Classes, DateUtils, Math, jscore, jsvm;

type
  TJSDate = class(TJSObject)
  public
    TimeMs: Double;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const ATimeMs: Double);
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
    function DateToPrimitive(const AThis: TJSValue; AArgs: TJSValueList;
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

// Смещение UTC относительно локального времени (UTC = local + offset).
// FPC используется только на безопасной дате 1970-01-01; дальнейшее
// разложение выполняется гражданской арифметикой. Смещение для фиксированной
// эпохи 1970-01-01 константно в пределах процесса, поэтому вычисляется один
// раз и публикуется через атомарный state (0 = не готово, 1 = инициализация,
// 2 = готово); это не состояние движка, а кэш часового пояса хоста.
// EN: Offset of UTC relative to local time (UTC = local + offset).
// FPC is used only at the safe date 1970-01-01; decomposition is civil
// arithmetic. The offset for the fixed epoch 1970-01-01 is process-constant,
// so it is computed once and published through an atomic state (0 = not ready,
// 1 = initializing, 2 = ready); this is a host timezone cache, not engine state.
var
  GLocalOffsetMs: Double;
  GLocalOffsetState: LongInt;

function LocalOffsetMs: Double;
var
  LT, UT: TDateTime;
  State: LongInt;
begin
  State := InterlockedCompareExchange(GLocalOffsetState, 2, 2);
  if State = 2 then
    Exit(GLocalOffsetMs);
  State := InterlockedCompareExchange(GLocalOffsetState, 1, 0);
  if State = 0 then
  begin
    try
      LT := EncodeDateTime(1970, 1, 1, 0, 0, 0, 0);
      UT := LocalTimeToUniversal(LT);
      GLocalOffsetMs :=
        Double(DateTimeToUnix(UT, True) - DateTimeToUnix(LT, True)) * 1000.0;
      InterlockedExchange(GLocalOffsetState, 2);
      Result := GLocalOffsetMs;
    except
      // Не оставлять state=1, если инициализация неожиданно сорвалась.
      // EN: Do not leave state=1 if initialization unexpectedly fails.
      InterlockedExchange(GLocalOffsetState, 0);
      raise;
    end;
  end
  else
  begin
    while InterlockedCompareExchange(GLocalOffsetState, 2, 2) <> 2 do
      ;
    Result := GLocalOffsetMs;
  end;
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

// Floor в терминах Double: для |V| >= 2^52 значение уже целое, поэтому
// Int64 не участвует и огромные аргументы не переполняют Floor/Floor64 FPC.
// EN: Double floor: for |V| >= 2^52 the value is already integral, so Int64
// is not involved and huge arguments do not overflow FPC Floor/Floor64.
function FloorD(V: Double): Double;
var
  T: Int64;
begin
  if IsNaN(V) or IsInfinite(V) then
    Exit(V);
  if Abs(V) >= 4503599627370496.0 then
    Exit(V);
  T := Trunc(V);
  if Double(T) > V then
    Dec(T);
  Result := Double(T);
end;

// ToInteger в терминах Double: отсечение дробной части к нулю без переполнения
// Int64 для огромных аргументов Date.
// EN: Double ToInteger: truncate toward zero without Int64 overflow for huge Date args.
function ToIntegerD(V: Double): Double;
begin
  if IsNaN(V) or IsInfinite(V) then
    Exit(V);
  if Abs(V) >= 4503599627370496.0 then
    Exit(V);
  Result := Double(Trunc(V));
end;

// Дни до начала месяца (0 = январь) в обычном году.
// EN: Days before month start (0 = January) in a common year.
function MonthDaysBefore(M: Integer): Double;
begin
  case M of
    0: Result := 0;
    1: Result := 31;
    2: Result := 59;
    3: Result := 90;
    4: Result := 120;
    5: Result := 151;
    6: Result := 181;
    7: Result := 212;
    8: Result := 243;
    9: Result := 273;
    10: Result := 304;
  else
    Result := 334;
  end;
end;

function IsLeapYearD(Y: Double): Boolean;
var
  R: Double;
begin
  R := Y - FloorD(Y / 4.0) * 4.0;
  if R <> 0 then Exit(False);
  R := Y - FloorD(Y / 100.0) * 100.0;
  if R <> 0 then Exit(True);
  R := Y - FloorD(Y / 400.0) * 400.0;
  Result := R = 0;
end;

// DayFromYear из спецификации Date (IEEE-арифметика над Double).
// EN: Spec DayFromYear (IEEE arithmetic over Double).
function DayFromYearD(Y: Double): Double;
begin
  Result := 365.0 * (Y - 1970.0) + FloorD((Y - 1969.0) / 4.0) -
    FloorD((Y - 1901.0) / 100.0) + FloorD((Y - 1601.0) / 400.0);
end;

// ES MakeDay: нормализует месяц к 0..11 и считает день от эпохи.
// Порядок IEEE-операций сохраняется, чтобы большие взаимно сокращающиеся
// аргументы давали спековый результат.
// EN: ES MakeDay: normalizes month to 0..11 and computes days from epoch.
// IEEE operation order is preserved so huge cancelling arguments match the spec.
function MakeDayD(AYear, AMonth, ADay: Double): Double;
var
  Y, M, Dt, YM, MN, MonthDays: Double;
  MnI: Integer;
begin
  if IsNaN(AYear) or IsInfinite(AYear) or IsNaN(AMonth) or
    IsInfinite(AMonth) or IsNaN(ADay) or IsInfinite(ADay) then
    Exit(NaN);
  Y := ToIntegerD(AYear);
  M := ToIntegerD(AMonth);
  Dt := ToIntegerD(ADay);
  YM := Y + FloorD(M / 12.0);
  if IsNaN(YM) or IsInfinite(YM) then
    Exit(NaN);
  MN := FMod(M, 12.0);
  if MN < 0 then
    MN := MN + 12.0;
  if MN >= 12.0 then
    MN := MN - 12.0;
  MnI := Trunc(MN);
  if (MnI < 0) or (MnI > 11) then
    Exit(NaN);
  MonthDays := MonthDaysBefore(MnI);
  if (MnI >= 2) and IsLeapYearD(YM) then
    MonthDays := MonthDays + 1.0;
  Result := ((DayFromYearD(YM) + MonthDays) + Dt) - 1.0;
end;

// ES MakeTime: порядок ((h*3600000 + m*60000) + s*1000) + ms.
// EN: ES MakeTime: order ((h*3600000 + m*60000) + s*1000) + ms.
function MakeTimeD(AHour, AMinute, ASecond, AMilliSecond: Double): Double;
var
  H, M, S, Milli: Double;
begin
  if IsNaN(AHour) or IsInfinite(AHour) or IsNaN(AMinute) or
    IsInfinite(AMinute) or IsNaN(ASecond) or IsInfinite(ASecond) or
    IsNaN(AMilliSecond) or IsInfinite(AMilliSecond) then
    Exit(NaN);
  H := ToIntegerD(AHour);
  M := ToIntegerD(AMinute);
  S := ToIntegerD(ASecond);
  Milli := ToIntegerD(AMilliSecond);
  Result := ((H * 3600000.0 + M * 60000.0) + S * 1000.0) + Milli;
end;

// ES MakeDate + UTC/local: компоненты нормализуются, затем для локального
// времени добавляется смещение хоста (UTC = local + LocalOffsetMs).
// Арифметика полностью в Double, без ранних отсечений, чтобы сохранить
// IEEE-порядок fp-evaluation-order; TimeClip применяется вызывающим кодом.
// EN: ES MakeDate + UTC/local: components are normalized, then the host offset
// is added for local time (UTC = local + LocalOffsetMs). All arithmetic is
// Double without early clamps to preserve IEEE fp-evaluation-order; TimeClip
// is applied by callers.
function ComponentsToMs(AYear, AMonth, ADay, AHour, AMinute, ASecond,
  AMilliSecond: Double; AUTC: Boolean): Double;
var
  DayV, TimeV: Double;
begin
  DayV := MakeDayD(AYear, AMonth, ADay);
  TimeV := MakeTimeD(AHour, AMinute, ASecond, AMilliSecond);
  if IsNaN(DayV) or IsNaN(TimeV) then
    Exit(NaN);
  Result := DayV * MsPerDay + TimeV;
  if not AUTC then
    Result := Result + LocalOffsetMs;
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

// Разложение time value на civil-поля с явно переданным смещением
// (TotalMs = ATimeMs + AOffsetMs); позволяет вызывающему коду вычислить
// LocalOffsetMs один раз на операцию.
// EN: Decompose time value into civil fields with an explicit offset
// (TotalMs = ATimeMs + AOffsetMs); lets callers compute LocalOffsetMs once.
procedure MsToCivilPartsOffset(const ATimeMs, AOffsetMs: Double;
  out Y, Mo, D, H, Mi, Se, Ms: Integer);
var
  TotalMs: Double;
  IMs, Days, Rem: Int64;
begin
  TotalMs := ATimeMs + AOffsetMs;
  IMs := Trunc(FloorD(TotalMs));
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

// Разложение time value на civil-поля без TDateTime; работает для
// отрицательных и расширенных лет.
// EN: Decompose time value into civil fields without TDateTime; works for
// negative and extended years.
procedure MsToCivilParts(const ATimeMs: Double; ALocal: Boolean;
  out Y, Mo, D, H, Mi, Se, Ms: Integer);
begin
  if ALocal then
    // LocalOffsetMs = UTC относительно локального времени, поэтому
    // локальное время = UTC - LocalOffsetMs.
    // EN: LocalOffsetMs is UTC relative to local time, so local = UTC - offset.
    MsToCivilPartsOffset(ATimeMs, -LocalOffsetMs, Y, Mo, D, H, Mi, Se, Ms)
  else
    MsToCivilPartsOffset(ATimeMs, 0, Y, Mo, D, H, Mi, Se, Ms);
end;

function IsDigitChar(C: WideChar): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

function TryReadExactDigits(const S: UnicodeString; var P: Integer;
  ACount: Integer; out V: Integer): Boolean;
var
  I: Integer;
  C: WideChar;
begin
  V := 0;
  for I := 1 to ACount do
  begin
    if P > Length(S) then Exit(False);
    C := S[P];
    if not IsDigitChar(C) then Exit(False);
    V := V * 10 + (Ord(C) - Ord('0'));
    Inc(P);
  end;
  Result := True;
end;

function TryReadDigitsRange(const S: UnicodeString; var P: Integer;
  AMin, AMax: Integer; out V: Integer; out ADigits: Integer): Boolean;
var
  C: WideChar;
begin
  V := 0;
  ADigits := 0;
  while (P <= Length(S)) and (ADigits < AMax) do
  begin
    C := S[P];
    if not IsDigitChar(C) then Break;
    V := V * 10 + (Ord(C) - Ord('0'));
    Inc(P);
    Inc(ADigits);
  end;
  Result := ADigits >= AMin;
end;

// ISO-год: ровно 4 цифры либо знак и ровно 6 цифр; "-000000" запрещён
// (Date.parse/year-zero).
// EN: ISO year: exactly 4 digits or sign plus exactly 6 digits; "-000000" is
// rejected (Date.parse/year-zero).
function TryParseISOYear(const S: UnicodeString; var P: Integer;
  out Y: Integer): Boolean;
var
  Neg: Boolean;
  V: Integer;
begin
  if P > Length(S) then Exit(False);
  if (S[P] = '+') or (S[P] = '-') then
  begin
    Neg := S[P] = '-';
    Inc(P);
    if not TryReadExactDigits(S, P, 6, V) then Exit(False);
    if Neg and (V = 0) then Exit(False);
    if Neg then Y := -V else Y := V;
  end
  else
  begin
    if not TryReadExactDigits(S, P, 4, V) then Exit(False);
    Y := V;
  end;
  Result := True;
end;

// Разбор ISO Date Time String Format и совместимого формата с пробелом.
// T-форма требует двузначных полей даты/времени и offset ±hh:mm; формат с
// пробелом (legacy W3C) допускает 1-2 цифры и offset ±hh/-hhmm.
// EN: Parses ISO Date Time String Format and the space-separated legacy form.
// T form requires two-digit date/time fields and ±hh:mm offset; space form
// allows 1-2 digits and ±hh/-hhmm offset.
function TryParseISODate(const S: UnicodeString; out ATimeMs: Double): Boolean;
var
  P, Len: Integer;
  Y, Mo, D, H, Mi, Se, Ms: Integer;
  MoDigits, DDigits, N: Integer;
  Sep, OffSign: WideChar;
  Strict, DateOnly, HasDatePart, HasOffset: Boolean;
  OffH, OffM, OffsetMinutes: Integer;
begin
  Result := False;
  ATimeMs := NaN;
  Len := Length(S);
  P := 1;
  if not TryParseISOYear(S, P, Y) then Exit;
  Mo := 1;
  D := 1;
  MoDigits := 0;
  DDigits := 0;
  HasDatePart := False;
  if (P <= Len) and (S[P] = '-') then
  begin
    Inc(P);
    if not TryReadDigitsRange(S, P, 1, 2, Mo, MoDigits) then Exit;
    if (P <= Len) and (S[P] = '-') then
    begin
      Inc(P);
      if not TryReadDigitsRange(S, P, 1, 2, D, DDigits) then Exit;
      HasDatePart := True;
    end
    else if (P <= Len) and ((S[P] = 'T') or (S[P] = ' ')) then
      // ISO date-time требует полный день YYYY-MM-DD.
      // EN: ISO date-time requires a full YYYY-MM-DD day.
      Exit
    else
      // Дата YYYY-MM допустима, день по умолчанию 1.
      // EN: YYYY-MM date is valid, day defaults to 1.
      HasDatePart := True;
  end
  else if (P <= Len) and (S[P] <> 'T') and (S[P] <> ' ') then
    Exit;

  H := 0;
  Mi := 0;
  Se := 0;
  Ms := 0;
  DateOnly := True;
  HasOffset := False;
  OffsetMinutes := 0;
  Strict := False;
  if (P <= Len) and ((S[P] = 'T') or (S[P] = ' ')) then
  begin
    Sep := S[P];
    Inc(P);
    Strict := Sep = 'T';
    if not HasDatePart then Exit;
    if Strict and ((MoDigits <> 2) or (DDigits <> 2)) then Exit;
    if P > Len then Exit;
    DateOnly := False;
    if Strict then
    begin
      if not TryReadExactDigits(S, P, 2, H) then Exit;
      if (P > Len) or (S[P] <> ':') then Exit;
      Inc(P);
      if not TryReadExactDigits(S, P, 2, Mi) then Exit;
      if (P <= Len) and (S[P] = ':') then
      begin
        Inc(P);
        if not TryReadExactDigits(S, P, 2, Se) then Exit;
        if (P <= Len) and (S[P] = '.') then
        begin
          Inc(P);
          N := 0;
          Ms := 0;
          while (P <= Len) and IsDigitChar(S[P]) do
          begin
            if N < 3 then
              Ms := Ms * 10 + (Ord(S[P]) - Ord('0'));
            Inc(P);
            Inc(N);
          end;
          if N = 0 then Exit;
          while N < 3 do
          begin
            Ms := Ms * 10;
            Inc(N);
          end;
        end;
      end;
    end
    else
    begin
      if not TryReadDigitsRange(S, P, 1, 2, H, N) then Exit;
      if (P > Len) or (S[P] <> ':') then Exit;
      Inc(P);
      if not TryReadDigitsRange(S, P, 1, 2, Mi, N) then Exit;
      if (P <= Len) and (S[P] = ':') then
      begin
        Inc(P);
        if not TryReadDigitsRange(S, P, 1, 2, Se, N) then Exit;
        if (P <= Len) and (S[P] = '.') then
        begin
          Inc(P);
          N := 0;
          Ms := 0;
          while (P <= Len) and IsDigitChar(S[P]) do
          begin
            if N < 3 then
              Ms := Ms * 10 + (Ord(S[P]) - Ord('0'));
            Inc(P);
            Inc(N);
          end;
          if N = 0 then Exit;
          while N < 3 do
          begin
            Ms := Ms * 10;
            Inc(N);
          end;
        end;
      end;
    end;

    if (P <= Len) and ((S[P] = 'Z') or (S[P] = 'z')) then
    begin
      HasOffset := True;
      Inc(P);
    end
    else if (P <= Len) and ((S[P] = '+') or (S[P] = '-')) then
    begin
      HasOffset := True;
      OffSign := S[P];
      Inc(P);
      if Strict then
      begin
        if not TryReadExactDigits(S, P, 2, OffH) then Exit;
        if (P > Len) or (S[P] <> ':') then Exit;
        Inc(P);
        if not TryReadExactDigits(S, P, 2, OffM) then Exit;
      end
      else
      begin
        if not TryReadExactDigits(S, P, 2, OffH) then Exit;
        OffM := 0;
        if (P <= Len) and (S[P] = ':') then
        begin
          Inc(P);
          if not TryReadExactDigits(S, P, 2, OffM) then Exit;
        end
        else if (P + 1 <= Len) and IsDigitChar(S[P]) and
          IsDigitChar(S[P + 1]) then
        begin
          if not TryReadExactDigits(S, P, 2, OffM) then Exit;
        end;
      end;
      if (OffH > 23) or (OffM > 59) then Exit;
      OffsetMinutes := OffH * 60 + OffM;
      if OffSign = '-' then OffsetMinutes := -OffsetMinutes;
    end;
  end;

  if P <= Len then Exit;
  if (Mo < 1) or (Mo > 12) or (D < 1) or (D > 31) or
    (H < 0) or (H > 24) or (Mi < 0) or (Mi > 59) or
    (Se < 0) or (Se > 59) then
    Exit;
  if (H = 24) and ((Mi <> 0) or (Se <> 0) or (Ms <> 0)) then
    Exit;
  ATimeMs := ComponentsToMs(Y, Mo - 1, D, H, Mi, Se, Ms,
    DateOnly or HasOffset);
  if HasOffset then
    ATimeMs := ATimeMs - Double(OffsetMinutes) * 60000.0;
  Result := not IsNaN(ATimeMs);
end;

function ReadLetters(const S: UnicodeString; var P: Integer;
  out W: UnicodeString): Boolean;
var
  Start: Integer;
  C: WideChar;
begin
  Start := P;
  while P <= Length(S) do
  begin
    C := S[P];
    if not (((C >= 'A') and (C <= 'Z')) or
      ((C >= 'a') and (C <= 'z'))) then
      Break;
    Inc(P);
  end;
  W := Copy(S, Start, P - Start);
  Result := Length(W) > 0;
end;

function SkipSpaces(const S: UnicodeString; var P: Integer): Boolean;
var
  Start: Integer;
begin
  Start := P;
  while (P <= Length(S)) and (S[P] = ' ') do
    Inc(P);
  Result := P > Start;
end;

function MonthFromName(const W: UnicodeString): Integer;
var
  L: AnsiString;
begin
  L := UpperCase(AnsiString(Copy(W, 1, 3)));
  if L = 'JAN' then Result := 1
  else if L = 'FEB' then Result := 2
  else if L = 'MAR' then Result := 3
  else if L = 'APR' then Result := 4
  else if L = 'MAY' then Result := 5
  else if L = 'JUN' then Result := 6
  else if L = 'JUL' then Result := 7
  else if L = 'AUG' then Result := 8
  else if L = 'SEP' then Result := 9
  else if L = 'OCT' then Result := 10
  else if L = 'NOV' then Result := 11
  else if L = 'DEC' then Result := 12
  else Result := 0;
end;

function ReadSignedYearToken(const S: UnicodeString; var P: Integer;
  out Y: Integer): Boolean;
var
  Neg: Boolean;
  V, N: Integer;
begin
  Neg := False;
  if (P <= Length(S)) and ((S[P] = '+') or (S[P] = '-')) then
  begin
    Neg := S[P] = '-';
    Inc(P);
  end;
  if not TryReadDigitsRange(S, P, 1, 6, V, N) then Exit(False);
  if Neg then Y := -V else Y := V;
  Result := True;
end;

function ReadTimeToken(const S: UnicodeString; var P: Integer;
  out H, Mi, Se: Integer): Boolean;
var
  N: Integer;
begin
  if not TryReadDigitsRange(S, P, 1, 2, H, N) then Exit(False);
  if (P > Length(S)) or (S[P] <> ':') then Exit(False);
  Inc(P);
  if not TryReadDigitsRange(S, P, 1, 2, Mi, N) then Exit(False);
  if (P > Length(S)) or (S[P] <> ':') then Exit(False);
  Inc(P);
  if not TryReadDigitsRange(S, P, 1, 2, Se, N) then Exit(False);
  Result := True;
end;

// Разбор строк, которые формируют toString/toUTCString самого движка:
// "Www Mmm dd yyyy hh:mm:ss GMT±hhmm" и "Www, dd Mmm yyyy hh:mm:ss GMT".
// Требуется GMT, чтобы не перехватывать прочие свободные форматы.
// EN: Parses the engine's own toString/toUTCString output; requires GMT so
// arbitrary prose date formats are not accepted.
function TryParseDateString(const S: UnicodeString; out ATimeMs: Double): Boolean;
var
  P, Len, Day, Month, Year, H, Mi, Se, Digits, V4, OffH, OffM, OffMin: Integer;
  W: UnicodeString;
  HasComma: Boolean;
  OffSign: Integer;
begin
  Result := False;
  ATimeMs := NaN;
  Len := Length(S);
  P := 1;
  if not ReadLetters(S, P, W) then Exit;
  if Length(W) <> 3 then Exit;
  HasComma := False;
  if (P <= Len) and (S[P] = ',') then
  begin
    HasComma := True;
    Inc(P);
  end;
  if not SkipSpaces(S, P) then Exit;
  if HasComma then
  begin
    if not TryReadDigitsRange(S, P, 1, 2, Day, Digits) then Exit;
    if not SkipSpaces(S, P) then Exit;
    if not ReadLetters(S, P, W) then Exit;
    Month := MonthFromName(W);
    if Month = 0 then Exit;
    if not SkipSpaces(S, P) then Exit;
    if not ReadSignedYearToken(S, P, Year) then Exit;
    if not SkipSpaces(S, P) then Exit;
    if not ReadTimeToken(S, P, H, Mi, Se) then Exit;
    if not SkipSpaces(S, P) then Exit;
    if not ReadLetters(S, P, W) then Exit;
    if UpperCase(AnsiString(W)) <> 'GMT' then Exit;
    if P <= Len then Exit;
    OffMin := 0;
  end
  else
  begin
    if not ReadLetters(S, P, W) then Exit;
    Month := MonthFromName(W);
    if Month = 0 then Exit;
    if not SkipSpaces(S, P) then Exit;
    if not TryReadDigitsRange(S, P, 1, 2, Day, Digits) then Exit;
    if not SkipSpaces(S, P) then Exit;
    if not ReadSignedYearToken(S, P, Year) then Exit;
    if not SkipSpaces(S, P) then Exit;
    if not ReadTimeToken(S, P, H, Mi, Se) then Exit;
    if not SkipSpaces(S, P) then Exit;
    if not ReadLetters(S, P, W) then Exit;
    if UpperCase(AnsiString(W)) <> 'GMT' then Exit;
    OffMin := 0;
    if P <= Len then
    begin
      if (S[P] <> '+') and (S[P] <> '-') then Exit;
      if S[P] = '-' then OffSign := -1 else OffSign := 1;
      Inc(P);
      if not TryReadExactDigits(S, P, 4, V4) then Exit;
      OffH := V4 div 100;
      OffM := V4 mod 100;
      if (OffH > 23) or (OffM > 59) then Exit;
      OffMin := OffSign * (OffH * 60 + OffM);
      if P <= Len then Exit;
    end;
  end;
  if (Month < 1) or (Month > 12) or (Day < 1) or (Day > 31) then Exit;
  if (H < 0) or (H > 23) or (Mi < 0) or (Mi > 59) or
    (Se < 0) or (Se > 59) then
    Exit;
  ATimeMs := ComponentsToMs(Year, Month - 1, Day, H, Mi, Se, 0, True);
  if OffMin <> 0 then
    ATimeMs := ATimeMs - Double(OffMin) * 60000.0;
  Result := not IsNaN(ATimeMs);
end;

function TryParseDate(const S: UnicodeString; out ATimeMs: Double): Boolean;
var
  T: UnicodeString;
  C: WideChar;
begin
  ATimeMs := NaN;
  T := JSTrim(S);
  if T = '' then
    Exit(False);
  C := T[1];
  if ((C >= '0') and (C <= '9')) or (C = '+') or (C = '-') then
    Result := TryParseISODate(T, ATimeMs)
  else
    Result := TryParseDateString(T, ATimeMs);
end;

// Date.parse: ISO-формат, совместимый формат с пробелом и собственные
// toString/toUTCString; при ошибке возвращается NaN, а не исключение.
// EN: Date.parse: ISO, space-separated legacy format and own
// toString/toUTCString; on error returns NaN, not an exception.
function JSDateParseValue(const S: UnicodeString): Double;
begin
  if not TryParseDate(S, Result) then
    Result := NaN;
end;

function PadInt(AValue, AWidth: Integer): AnsiString;
var
  S: AnsiString;
begin
  S := IntToStr(AValue);
  while Length(S) < AWidth do
    S := '0' + S;
  Result := S;
end;

function WeekdayName3(ADay: Integer): AnsiString;
begin
  case ADay mod 7 of
    0: Result := 'Sun';
    1: Result := 'Mon';
    2: Result := 'Tue';
    3: Result := 'Wed';
    4: Result := 'Thu';
    5: Result := 'Fri';
  else
    Result := 'Sat';
  end;
end;

function MonthName3(AMonth: Integer): AnsiString;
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
  else
    Result := 'Dec';
  end;
end;

// День недели civil-даты: 0 = Sunday, 4 = Thursday (1970-01-01).
// EN: Civil weekday: 0 = Sunday, 4 = Thursday (1970-01-01).
function CivilDayOfWeek(AYear, AMonth, ADay: Integer): Integer;
var
  Days: Int64;
begin
  Days := DaysFromCivil(AYear, AMonth, ADay);
  Result := Integer((Days + 4) mod 7);
  if Result < 0 then
    Inc(Result, 7);
end;

function FormatDateYear(AYear: Integer; AISO: Boolean): AnsiString;
var
  A: Integer;
begin
  A := Abs(AYear);
  if AISO then
  begin
    if (AYear >= 0) and (AYear <= 9999) then
      Result := PadInt(AYear, 4)
    else if AYear < 0 then
      Result := '-' + PadInt(A, 6)
    else
      Result := '+' + PadInt(A, 6);
  end
  else if AYear < 0 then
    Result := '-' + PadInt(A, 4)
  else
    Result := PadInt(AYear, 4);
end;

function FormatGMTOffset(AOffsetMinutes: Integer): AnsiString;
var
  M: Integer;
  Sign: AnsiString;
begin
  if AOffsetMinutes <= 0 then
  begin
    Sign := '+';
    M := -AOffsetMinutes;
  end
  else
  begin
    Sign := '-';
    M := AOffsetMinutes;
  end;
  Result := ' GMT' + Sign + PadInt(M div 60, 2) + PadInt(M mod 60, 2);
end;

// Локальная строка Date с GMT-смещением; для NaN — 'Invalid Date'.
// EN: Local Date string with GMT offset; for NaN — 'Invalid Date'.
function JSDateToString(const ATimeMs: Double): UnicodeString;
var
  Y, Mo, D, H, Mi, Se, Ms, Wd, OffMin: Integer;
  OffsetMs: Double;
  S: AnsiString;
begin
  if IsNaN(ATimeMs) or IsInfinite(ATimeMs) then
    Exit('Invalid Date');
  OffsetMs := LocalOffsetMs;
  MsToCivilPartsOffset(ATimeMs, -OffsetMs, Y, Mo, D, H, Mi, Se, Ms);
  Wd := CivilDayOfWeek(Y, Mo, D);
  OffMin := Round(OffsetMs / 60000.0);
  S := WeekdayName3(Wd) + ' ' + MonthName3(Mo) + ' ' + PadInt(D, 2) + ' ' +
    FormatDateYear(Y, False) + ' ' + PadInt(H, 2) + ':' + PadInt(Mi, 2) +
    ':' + PadInt(Se, 2) + FormatGMTOffset(OffMin);
  Result := UnicodeString(S);
end;

// UTC-строка Date для toUTCString.
// EN: UTC Date string for toUTCString.
function JSDateToUTCString(const ATimeMs: Double): UnicodeString;
var
  Y, Mo, D, H, Mi, Se, Ms, Wd: Integer;
  S: AnsiString;
begin
  if IsNaN(ATimeMs) or IsInfinite(ATimeMs) then
    Exit('Invalid Date');
  MsToCivilParts(ATimeMs, False, Y, Mo, D, H, Mi, Se, Ms);
  Wd := CivilDayOfWeek(Y, Mo, D);
  S := WeekdayName3(Wd) + ', ' + PadInt(D, 2) + ' ' + MonthName3(Mo) + ' ' +
    FormatDateYear(Y, False) + ' ' + PadInt(H, 2) + ':' + PadInt(Mi, 2) +
    ':' + PadInt(Se, 2) + ' GMT';
  Result := UnicodeString(S);
end;

// ISO-8601 UTC с миллисекундами и 'Z'; NaN даёт RangeError, как в ES5.
// Годы вне 0..9999 печатаются знаком и шестью цифрами.
// EN: ISO-8601 UTC with milliseconds and 'Z'; NaN gives RangeError, as in ES5.
// Years outside 0..9999 are printed signed with six digits.
function JSDateToISOString(const ATimeMs: Double): UnicodeString;
var
  Y, Mo, D, H, Mi, Se, Ms: Integer;
  S: AnsiString;
begin
  if IsNaN(ATimeMs) or IsInfinite(ATimeMs) then
    raise EJSThrow.Create('RangeError: invalid date', nil, 0, 0);
  MsToCivilParts(ATimeMs, False, Y, Mo, D, H, Mi, Se, Ms);
  S := FormatDateYear(Y, True) + '-' + PadInt(Mo, 2) + '-' + PadInt(D, 2) +
    'T' + PadInt(H, 2) + ':' + PadInt(Mi, 2) + ':' + PadInt(Se, 2) + '.' +
    PadInt(Ms, 3) + 'Z';
  Result := UnicodeString(S);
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

// Date.prototype[@@toPrimitive]: hint "string"/"default" пробует toString,
// "number" — valueOf; иной hint и non-object receiver дают TypeError.
// EN: Date.prototype[@@toPrimitive]: "string"/"default" tries toString first,
// "number" tries valueOf first; other hints and non-object receivers throw.
function TJSDateSupport.DateToPrimitive(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Hint: TJSValue;
  HintText: UnicodeString;
  TryFirstString: Boolean;
  Order: Integer;
  Name: UnicodeString;
  Method: TJSValue;
  O: TJSObject;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: Date.prototype[@@toPrimitive] called on non-object',
      nil, 0, 0);
  if (AArgs = nil) or (AArgs.Count = 0) then
    raise EJSThrow.Create('TypeError: invalid hint for Date.prototype[@@toPrimitive]',
      nil, 0, 0);
  Hint := AArgs.ValueAt(0);
  if not Hint.IsString then
    raise EJSThrow.Create('TypeError: invalid hint for Date.prototype[@@toPrimitive]',
      nil, 0, 0);
  HintText := Hint.StringValue;
  if (HintText = 'string') or (HintText = 'default') then
    TryFirstString := True
  else if HintText = 'number' then
    TryFirstString := False
  else
    raise EJSThrow.Create('TypeError: invalid hint for Date.prototype[@@toPrimitive]',
      nil, 0, 0);
  O := TJSObject(AThis);
  for Order := 0 to 1 do
  begin
    if TryFirstString then
    begin
      if Order = 0 then Name := 'toString' else Name := 'valueOf';
    end
    else
    begin
      if Order = 0 then Name := 'valueOf' else Name := 'toString';
    end;
    Method := O.Get(Name);
    if Method is TJSFunction then
    begin
      Result := TJSFunction(Method).Call(AThis, nil);
      if not Result.IsObject then
        Exit;
    end;
  end;
  raise EJSThrow.Create('TypeError: cannot convert object to primitive value',
    nil, 0, 0);
end;

// Длина (length) метода Date.prototype по спецификации.
// EN: Spec length of a Date.prototype method.
function DateMethodLength(AOp: TDateOp): Integer;
begin
  case AOp of
    doToJSON, doSetTime, doSetMilliseconds, doSetUTCMilliseconds,
    doSetDate, doSetUTCDate, doSetYear:
      Result := 1;
    doSetSeconds, doSetUTCSeconds, doSetMonth, doSetUTCMonth:
      Result := 2;
    doSetMinutes, doSetUTCMinutes, doSetFullYear, doSetUTCFullYear:
      Result := 3;
    doSetHours, doSetUTCHours:
      Result := 4;
  else
    Result := 0;
  end;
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
      DefineMethod(Proto, Names[I], TDateOp(I), DateMethodLength(TDateOp(I)));
  // Annex B: toGMTString — тот же function object, что и toUTCString.
  // EN: Annex B: toGMTString is the same function object as toUTCString.
  Proto.DefineDataProperty('toGMTString', Proto.Get('toUTCString'),
    True, False, True);
  Proto.DefineDataProperty(FHeap.SymbolToPrimitive.StringValue,
    FHeap.NewNativeFunction('[Symbol.toPrimitive]', 1, @DateToPrimitive, nil),
    False, False, True);
  Fn := FHeap.NewNativeFunction('Date', 7, @DateConstructor, nil);
  Fn.IsConstructor := True;
  // DateConstructor сам создаёт TJSDate и читает NewTarget.prototype, поэтому
  // VM не должен предварительно выделять неиспользуемый объект.
  // EN: DateConstructor creates TJSDate itself and reads NewTarget.prototype,
  // so the VM must not pre-allocate an unused receiver object.
  Fn.DeferPrototypeLookup := True;
  Fn.DefineDataProperty('prototype', Proto, False, False, False);
  Proto.DefineDataProperty('constructor', Fn, True, False, True);
  Fn.DefineDataProperty('now', FHeap.NewNativeFunction('now', 0, @DateNow, nil),
    True, False, True);
  Fn.DefineDataProperty('parse', FHeap.NewNativeFunction('parse', 1, @DateParse, nil),
    True, False, True);
  Fn.DefineDataProperty('UTC', FHeap.NewNativeFunction('UTC', 7, @DateUTC, nil),
    True, False, True);
  FHeap.CurrentRealm.DatePrototype := TJSObject(Fn.Get('prototype'));
  FGlobal.DefineDataProperty('Date', Fn, True, False, True);
end;

// Год 0..99 в конструкторе Date и Date.UTC сдвигается на 1900 после
// ToInteger; иначе сохраняется исходное число (MakeDay усечёт его позже).
// EN: Year 0..99 in Date constructor/Date.UTC is shifted by 1900 after
// ToInteger; otherwise the original number is kept (MakeDay truncates later).
function NormalizeYear(Y: Double): Double;
var
  IY: Double;
begin
  IY := ToIntegerD(Y);
  if (not IsNaN(IY)) and (not IsInfinite(IY)) and
    (IY >= 0) and (IY <= 99) then
    Result := IY + 1900.0
  else
    Result := Y;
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
  Y, Mo, Da, H, Mi, S, Ms: Double;
  Proto, DefaultProto: TJSObject;
  Arg, Prim: TJSValue;
begin
  // Date(...) как функция игнорирует аргументы и возвращает текущее время.
  // EN: Date(...) as function ignores arguments and returns current time string.
  if not FHeap.NativeConstructing then
    Exit(FHeap.NewString(JSDateToString(JSNowMs)));
  V := JSNowMs;
  if AArgs.Count = 1 then
  begin
    Arg := AArgs.ValueAt(0);
    if Arg is TJSDate then
      V := TimeClip(TJSDate(Arg).TimeMs)
    else if Arg.IsString then
      V := TimeClip(JSDateParseValue(Arg.StringValue))
    else if Arg.IsObject then
    begin
      // Объектный аргумент: ToPrimitive без preferred type (hint "default"),
      // строковый результат разбирается как дата.
      // EN: Object argument: ToPrimitive without a preferred type (hint
      // "default"); a string result is parsed as a date.
      Prim := Arg.ToPrimitive(jvkUndefined);
      if Prim.IsString then
        V := TimeClip(JSDateParseValue(Prim.StringValue))
      else
        V := TimeClip(Prim.ToNumber);
    end
    else
      V := TimeClip(Arg.ToNumber);
  end
  else if AArgs.Count > 1 then
  begin
    // Все присутствующие аргументы преобразуются в ToNumber в порядке
    // спецификации, прежде чем ComponentsToMs усечёт и нормализует их.
    // EN: All present arguments are converted with ToNumber in spec order
    // before ComponentsToMs truncates and normalizes them.
    Y := AArgs.ValueAt(0).ToNumber;
    if AArgs.Count > 1 then Mo := AArgs.ValueAt(1).ToNumber else Mo := 0;
    if AArgs.Count > 2 then Da := AArgs.ValueAt(2).ToNumber else Da := 1;
    if AArgs.Count > 3 then H := AArgs.ValueAt(3).ToNumber else H := 0;
    if AArgs.Count > 4 then Mi := AArgs.ValueAt(4).ToNumber else Mi := 0;
    if AArgs.Count > 5 then S := AArgs.ValueAt(5).ToNumber else S := 0;
    if AArgs.Count > 6 then Ms := AArgs.ValueAt(6).ToNumber else Ms := 0;
    Y := NormalizeYear(Y);
    V := TimeClip(ComponentsToMs(Y, Mo, Da, H, Mi, S, Ms, False));
  end;
  DefaultProto := nil;
  if FHeap.CurrentRealm <> nil then
    DefaultProto := FHeap.CurrentRealm.DatePrototype
  else
    DefaultProto := TJSObject(TJSObject(FGlobal.Get('Date')).Get('prototype'));
  Proto := DefaultProto;
  // OrdinaryCreateFromConstructor: class X extends Date и Reflect.construct
  // должны получить прототип из NewTarget.prototype.
  // EN: OrdinaryCreateFromConstructor: subclass/Reflect.construct use NewTarget.prototype.
  if FHeap.NativeConstructing and (FHeap.NativeNewTarget <> nil) then
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      DefaultProto);
  D := TJSDate.Create(FHeap, Proto, V);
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
// Все присутствующие аргументы преобразуются в ToNumber по порядку (для
// побочных эффектов) до проверки на NaN/невалидность.
// EN: Date.UTC: components are interpreted as UTC; year 0..99 is shifted by 1900.
// All present arguments are coerced with ToNumber in order (for side effects)
// before NaN/invalid checks.
function TJSDateSupport.DateUTC(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Y, Mo, Da, H, Mi, S, Ms: Double;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.NewNumber(NaN));
  Y := AArgs.ValueAt(0).ToNumber;
  if AArgs.Count > 1 then Mo := AArgs.ValueAt(1).ToNumber else Mo := 0;
  if AArgs.Count > 2 then Da := AArgs.ValueAt(2).ToNumber else Da := 1;
  if AArgs.Count > 3 then H := AArgs.ValueAt(3).ToNumber else H := 0;
  if AArgs.Count > 4 then Mi := AArgs.ValueAt(4).ToNumber else Mi := 0;
  if AArgs.Count > 5 then S := AArgs.ValueAt(5).ToNumber else S := 0;
  if AArgs.Count > 6 then Ms := AArgs.ValueAt(6).ToNumber else Ms := 0;
  Y := NormalizeYear(Y);
  Result := FHeap.NewNumber(TimeClip(
    ComponentsToMs(Y, Mo, Da, H, Mi, S, Ms, True)));
end;

function ArgNum(AArgs: TJSValueList; AIndex: Integer; ADefault: Double): Double;
begin
  if (AArgs <> nil) and (AArgs.Count > AIndex) then
    Result := AArgs.ValueAt(AIndex).ToNumber
  else
    Result := ADefault;
end;

// Применяет set*-операцию к компонентам даты. Исходный t читается до
// ToNumber аргументов; аргументы преобразуются в спековом порядке даже при
// t=NaN. Для не-FullYear операций при исходном t=NaN возвращается NaN без
// изменения [[DateValue]] (AWrite=False). AUTC выбирает local/UTC-поля.
// EN: Applies a set* operation to date components. The original t is read
// before argument coercion; arguments are coerced in spec order even when
// t=NaN. Non-FullYear operations with original t=NaN return NaN without
// updating [[DateValue]] (AWrite=False). AUTC selects local/UTC fields.
function ApplyDateSet(ATimeMs: Double; AArgs: TJSValueList; AUTC: Boolean;
  AOp: TDateOp; out AWrite: Boolean): Double;
var
  Y, Mo, D, H, Mi, Se, Ms: Double;
  IY, IMo, ID, IH, IMi, ISe, IMs: Integer;
  WasNaN, IsFullYear: Boolean;
  T: Double;
begin
  AWrite := True;
  WasNaN := IsNaN(ATimeMs);
  IsFullYear := (AOp = doSetFullYear) or (AOp = doSetUTCFullYear);
  T := ATimeMs;
  if WasNaN then
    T := 0;
  if (not WasNaN) or IsFullYear or (AOp = doSetYear) then
  begin
    // При NaN spec берёт +0 как уже локальные компоненты, а не LocalTime(+0).
    // EN: For NaN spec takes +0 as already-local components, not LocalTime(+0).
    if AUTC or WasNaN then
      MsToCivilParts(T, False, IY, IMo, ID, IH, IMi, ISe, IMs)
    else
      MsToCivilParts(T, True, IY, IMo, ID, IH, IMi, ISe, IMs);
    Y := IY;
    Mo := IMo - 1;
    D := ID;
    H := IH;
    Mi := IMi;
    Se := ISe;
    Ms := IMs;
  end
  else
  begin
    Y := 0;
    Mo := 0;
    D := 1;
    H := 0;
    Mi := 0;
    Se := 0;
    Ms := 0;
  end;
  // Обязательный первый аргумент при отсутствии равен ToNumber(undefined)=NaN.
  // EN: A missing required first argument is ToNumber(undefined)=NaN.
  case AOp of
    doSetMilliseconds, doSetUTCMilliseconds:
      Ms := ArgNum(AArgs, 0, NaN);
    doSetSeconds, doSetUTCSeconds:
      begin
        Se := ArgNum(AArgs, 0, NaN);
        Ms := ArgNum(AArgs, 1, Ms);
      end;
    doSetMinutes, doSetUTCMinutes:
      begin
        Mi := ArgNum(AArgs, 0, NaN);
        Se := ArgNum(AArgs, 1, Se);
        Ms := ArgNum(AArgs, 2, Ms);
      end;
    doSetHours, doSetUTCHours:
      begin
        H := ArgNum(AArgs, 0, NaN);
        Mi := ArgNum(AArgs, 1, Mi);
        Se := ArgNum(AArgs, 2, Se);
        Ms := ArgNum(AArgs, 3, Ms);
      end;
    doSetDate, doSetUTCDate:
      D := ArgNum(AArgs, 0, NaN);
    doSetMonth, doSetUTCMonth:
      begin
        Mo := ArgNum(AArgs, 0, NaN);
        D := ArgNum(AArgs, 1, D);
      end;
    doSetFullYear, doSetUTCFullYear:
      begin
        Y := ArgNum(AArgs, 0, NaN);
        Mo := ArgNum(AArgs, 1, Mo);
        D := ArgNum(AArgs, 2, D);
      end;
    doSetYear:
      Y := ArgNum(AArgs, 0, NaN);
  else
    begin
      AWrite := False;
      Exit(NaN);
    end;
  end;
  if WasNaN and (not IsFullYear) and (AOp <> doSetYear) then
  begin
    AWrite := False;
    Exit(NaN);
  end;
  if AOp = doSetYear then
  begin
    if IsNaN(Y) then
    begin
      AWrite := True;
      Exit(NaN);
    end;
    if (ToIntegerD(Y) >= 0) and (ToIntegerD(Y) <= 99) then
      Y := 1900.0 + ToIntegerD(Y);
  end;
  AWrite := True;
  Result := ComponentsToMs(Y, Mo, D, H, Mi, Se, Ms, AUTC);
end;

// Общий диспетчер Date.prototype: операция закодирована в UserData;
// локальные и UTC-геттеры используют гражданское разложение времени.
// EN: Common Date.prototype dispatcher: operation is encoded in UserData;
// EN: local and UTC getters use civil time decomposition.
function TJSDateSupport.DateMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TDateOp;
  D: TJSDate;
  T, U, OffsetMs: Double;
  Off, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml, Wd: Integer;
  S: AnsiString;
  O: TJSObject;
  V, M: TJSValue;
  Write: Boolean;
begin
  Op := TDateOp(PtrInt(AUserData));
  // Date.prototype.toJSON generic: ToPrimitive(O, number), затем
  // Invoke(O, "toISOString"); non-finite number → null.
  // EN: Date.prototype.toJSON is generic: ToPrimitive(O, number), then
  // Invoke(O, "toISOString"); a non-finite number yields null.
  if Op = doToJSON then
  begin
    if AThis.IsUndefined or AThis.IsNull then
      raise EJSThrow.Create('TypeError: Date.prototype.toJSON on null/undefined',
        nil, 0, 0);
    if AThis.IsObject then
      O := TJSObject(AThis)
    else if AThis.IsString then
      O := FHeap.NewStringObject(AThis.StringValue)
    else if AThis.IsNumber then
      O := FHeap.NewNumberObject(AThis.NumberValue)
    else if AThis.IsBigInt then
      O := FHeap.NewBigIntObject(AThis.StringValue)
    else if AThis.IsBoolean then
      O := FHeap.NewBooleanObject(AThis.BoolValue)
    else if AThis.IsSymbol then
      O := FHeap.NewSymbolObject(AThis)
    else
      raise EJSThrow.Create('TypeError: Date.prototype.toJSON on non-object',
        nil, 0, 0);
    V := O.ToPrimitive(jvkNumber);
    if V.IsNumber and (IsNaN(V.NumberValue) or IsInfinite(V.NumberValue)) then
      Exit(FHeap.Null);
    M := O.Get('toISOString');
    if not (M is TJSFunction) then
      raise EJSThrow.Create('TypeError: toISOString is not a function', nil, 0, 0);
    Exit(TJSFunction(M).Call(O, nil));
  end;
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
      Result := FHeap.NewString(JSDateToUTCString(T));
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
        Off := Round(LocalOffsetMs / 60000.0);
        Result := FHeap.NewNumber(Off);
      end;
    doGetFullYear, doGetMonth, doGetDate, doGetDay, doGetHours, doGetMinutes,
    doGetSeconds, doGetMilliseconds, doGetYear:
      begin
        if IsNaN(T) then Exit(FHeap.NewNumber(NaN));
        MsToCivilParts(T, True, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml);
        case Op of
          doGetFullYear: Result := FHeap.NewNumber(Yr);
          doGetYear: Result := FHeap.NewNumber(Yr - 1900);
          doGetMonth: Result := FHeap.NewNumber(MoNum - 1);
          doGetDate: Result := FHeap.NewNumber(DayNum);
          doGetDay:
            Result := FHeap.NewNumber(CivilDayOfWeek(Yr, MoNum, DayNum));
          doGetHours: Result := FHeap.NewNumber(Hr);
          doGetMinutes: Result := FHeap.NewNumber(Mn);
          doGetSeconds: Result := FHeap.NewNumber(Sc);
          doGetMilliseconds: Result := FHeap.NewNumber(Ml);
        end;
      end;
    doGetUTCFullYear, doGetUTCMonth, doGetUTCDate, doGetUTCDay, doGetUTCHours,
    doGetUTCMinutes, doGetUTCSeconds, doGetUTCMilliseconds:
      begin
        if IsNaN(T) then Exit(FHeap.NewNumber(NaN));
        MsToCivilParts(T, False, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml);
        case Op of
          doGetUTCFullYear: Result := FHeap.NewNumber(Yr);
          doGetUTCMonth: Result := FHeap.NewNumber(MoNum - 1);
          doGetUTCDate: Result := FHeap.NewNumber(DayNum);
          doGetUTCDay:
            Result := FHeap.NewNumber(CivilDayOfWeek(Yr, MoNum, DayNum));
          doGetUTCHours: Result := FHeap.NewNumber(Hr);
          doGetUTCMinutes: Result := FHeap.NewNumber(Mn);
          doGetUTCSeconds: Result := FHeap.NewNumber(Sc);
          doGetUTCMilliseconds: Result := FHeap.NewNumber(Ml);
        end;
      end;
    doToLocaleString:
      Result := FHeap.NewString(JSDateToString(T));
    doToLocaleDateString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        MsToCivilParts(T, True, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml);
        S := PadInt(DayNum, 2) + '.' + PadInt(MoNum, 2) + '.' +
          FormatDateYear(Yr, False);
        Result := FHeap.NewString(UnicodeString(S));
      end;
    doToLocaleTimeString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        MsToCivilParts(T, True, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml);
        S := PadInt(Hr, 2) + ':' + PadInt(Mn, 2) + ':' + PadInt(Sc, 2);
        Result := FHeap.NewString(UnicodeString(S));
      end;
    doToDateString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        MsToCivilParts(T, True, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml);
        Wd := CivilDayOfWeek(Yr, MoNum, DayNum);
        S := WeekdayName3(Wd) + ' ' + MonthName3(MoNum) + ' ' +
          PadInt(DayNum, 2) + ' ' + FormatDateYear(Yr, False);
        Result := FHeap.NewString(UnicodeString(S));
      end;
    doToTimeString:
      begin
        if IsNaN(T) then Exit(FHeap.NewString('Invalid Date'));
        OffsetMs := LocalOffsetMs;
        MsToCivilPartsOffset(T, -OffsetMs, Yr, MoNum, DayNum, Hr, Mn, Sc, Ml);
        Off := Round(OffsetMs / 60000.0);
        S := PadInt(Hr, 2) + ':' + PadInt(Mn, 2) + ':' + PadInt(Sc, 2) +
          FormatGMTOffset(Off);
        Result := FHeap.NewString(UnicodeString(S));
      end;
    doSetTime:
      begin
        if (AArgs <> nil) and (AArgs.Count > 0) then
          U := AArgs.ValueAt(0).ToNumber
        else
          U := NaN;
        D.TimeMs := TimeClip(U);
        Result := FHeap.NewNumber(D.TimeMs);
      end;
    doSetMilliseconds, doSetSeconds, doSetMinutes, doSetHours, doSetDate,
    doSetMonth, doSetFullYear, doSetYear:
      begin
        U := TimeClip(ApplyDateSet(T, AArgs, False, Op, Write));
        if Write then
          D.TimeMs := U;
        Result := FHeap.NewNumber(U);
      end;
    doSetUTCMilliseconds, doSetUTCSeconds, doSetUTCMinutes, doSetUTCHours,
    doSetUTCDate, doSetUTCMonth, doSetUTCFullYear:
      begin
        U := TimeClip(ApplyDateSet(T, AArgs, True, Op, Write));
        if Write then
          D.TimeMs := U;
        Result := FHeap.NewNumber(U);
      end;
  else
    Result := FHeap.NewNumber(NaN);
  end;
end;

end.
