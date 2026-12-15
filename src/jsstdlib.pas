unit jsstdlib;
{$mode objfpc}{$H+}

{ jsstdlib — расширенная стандартная библиотека ES5.
  Назначение: String, Number, Boolean, Math, Function.call/apply/bind,
  Object statics и дескрипторы, generic Array extras для array-like/holes,
  locale-методы Array/Number/Boolean/String, глобальные parseInt/parseFloat/
  isNaN/isFinite/encodeURI, URI-кодирование, escape/unescape, Function constructor; M58 wrappers,
  ES5 this-value checks и точный toFixed.
  Устройство: нативные колбэки с кодами операций в UserData; доступ к прототипам
  через heap; для вызова пользовательских функций (callbacks, getters) и eval
  используется TJSVM; bound-функции — обычные TJSFunction с трассируемыми
  Target/BoundThis/BoundArgs; regex-методы строк работают через jsregex.
  Связи: создаётся jsengine после jsvm; дополняет jsbuiltins.
  EN: Purpose: extended ES5 stdlib (String/Number/Boolean/Math/Function/Object/Array extras/globals/URI/eval helpers).
  EN: Design: native callbacks with op codes in UserData; TJSVM used for user callbacks/getters/eval;
  EN: bound functions are traceable TJSFunction; string regex methods use jsregex.
  EN: Links: created by jsengine after jsvm; extends jsbuiltins.

  EN: jsstdlib — extended ES5 standard library.
  Purpose: String, Number, Boolean, Math, Function.call/apply/bind,
  Object statics and descriptors, generic Array extras for array-like/holes,
  Array/Number/Boolean/String locale methods, global parseInt/parseFloat/
  isNaN/isFinite/encodeURI, URI encoding, escape/unescape, Function constructor; M58
  wrappers, ES5 this-value checks, and exact toFixed.
  Design: native callbacks with operation codes in UserData; prototype access via
  heap; TJSVM is used to call user functions (callbacks, getters) and eval;
  bound functions are plain TJSFunction with traceable Target/BoundThis/BoundArgs;
  string regex methods work via jsregex.
  Links: created by jsengine after jsvm; extends jsbuiltins. }

interface

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, Math, jscore, jsvm, jsregex;

type
  TMathOp = (moAbs, moFloor, moCeil, moRound, moSqrt, moPow, moMax, moMin,
    moExp, moLog, moSin, moCos, moTan, moAsin, moAcos, moAtan, moAtan2,
    moRandom);

  TStringOp = (soCharAt, soCharCodeAt, soIndexOf, soLastIndexOf, soSubstring,
    soSubstr, soSlice, soToUpperCase, soToLowerCase, soTrim, soConcat, soSplit,
    soToString, soValueOf, soLocaleCompare, soMatch, soSearch, soReplace,
    soToLocaleUpperCase, soToLocaleLowerCase);

  TNumberOp = (noToString, noValueOf, noToFixed, noToExponential,
    noToPrecision, noToLocaleString);

  TArrayOp = (aoIndexOf, aoLastIndexOf, aoSlice, aoForEach, aoMap, aoFilter,
    aoConcat, aoReverse, aoShift, aoUnshift, aoSplice, aoEvery, aoSome,
    aoReduce, aoReduceRight, aoSort, aoToLocaleString);

  TJSStdlib = class
  private
    FHeap: TJSHeap;
    FGlobalEnv: TJSEnv;
    FGlobal: TJSObject;
    FVM: TJSVM;
    FSeed: Cardinal;
    function MathCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SymbolFunction(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringFromCharCode(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function NumberCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function NumberConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function BooleanCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function BooleanConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionCall(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionApply(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionBind(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RestrictedFunctionProperty(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectKeys(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectToLocaleString(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectGetOwnPropertyNames(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectGetPrototypeOf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectCreate(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectDefineProperty(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalParseInt(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalParseFloat(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalIsNaN(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalIsFinite(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function MakeReplacement(const AReplacement: TJSValue; const S, Match: UnicodeString;
      R: TJSRegExp; MStart, MEnd: Integer): UnicodeString;
    function EvalFunction(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionToString(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalEncodeComponent(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalEncodeURI(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalDecodeComponent(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalDecodeURI(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalEscape(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalUnescape(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectDefineProperties(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectGetOwnPropertyDescriptor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectPreventExtensions(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectIsExtensible(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectSeal(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectFreeze(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectIsSealed(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectIsFrozen(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineOneProperty(AObject: TJSObject; const AName: UnicodeString;
      ADesc: TJSObject);
    procedure DefinePropertiesFromObject(AObject, AProps: TJSObject);
    function FunctionConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineNative(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
    procedure DefineGlobal(const AName: AnsiString; AValue: TJSValue);
    function NewConstructor(const AName: AnsiString;
      ACallback: TJSFunctionCallback; APrototype: TJSObject;
      ALength: Integer): TJSFunction;
    function ToObjectValue(const AValue: TJSValue): TJSObject;
    procedure AddArrayResult(AArray: TJSArray; AIndex: Int64;
      AValue: TJSValue);
  public
    constructor Create(AHeap: TJSHeap; AGlobalEnv: TJSEnv; AGlobal: TJSObject;
      AVM: TJSVM);
    destructor Destroy; override;
    procedure Setup;
  end;

function StrUpper(const S: UnicodeString): UnicodeString;
function StrLower(const S: UnicodeString): UnicodeString;
function StrIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
function StrLastIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
function NumberToRadix(const N: Double; ARadix: Integer): UnicodeString;

implementation

type
  TJSBigInt = array[0..7] of UInt32;

function ArgAt(AArgs: TJSValueList; AIndex: Integer; ADefault: TJSValue): TJSValue; forward;
function ArrayLikeLength(AObject: TJSObject): Int64; forward;

// --- точное toFixed: арифметика над битами double в 256-битном целочисленном
// буфере. Это нужно, чтобы 1.005.toFixed(2) учитывал реальное binary value.
// EN: Exact toFixed: arithmetic over double bits in a 256-bit integer buffer.
// EN: Needed so 1.005.toFixed(2) accounts for the real binary value.
procedure BigSet(var A: TJSBigInt; AValue: QWord);
var
  I: Integer;
begin
  for I := 0 to High(A) do
    A[I] := 0;
  A[0] := UInt32(AValue and $FFFFFFFF);
  A[1] := UInt32(AValue shr 32);
end;

procedure BigMulSmall(var A: TJSBigInt; AMul: UInt32);
var
  I: Integer;
  Carry, Cur: QWord;
begin
  Carry := 0;
  for I := 0 to High(A) do
  begin
    Cur := QWord(A[I]) * AMul + Carry;
    A[I] := UInt32(Cur and $FFFFFFFF);
    Carry := Cur shr 32;
  end;
end;

procedure BigShiftLeft(var A: TJSBigInt; ABits: Integer);
var
  Tmp: TJSBigInt;
  LimbShift, BitShift, I, Src: Integer;
  V: UInt32;
begin
  if ABits <= 0 then Exit;
  LimbShift := ABits div 32;
  BitShift := ABits mod 32;
  for I := 0 to High(Tmp) do
    Tmp[I] := 0;
  for I := High(A) downto 0 do
  begin
    Src := I - LimbShift;
    if Src < 0 then Continue;
    V := A[Src];
    Tmp[I] := Tmp[I] or UInt32(QWord(V) shl BitShift);
    if (BitShift > 0) and (I + 1 <= High(Tmp)) then
      Tmp[I + 1] := Tmp[I + 1] or UInt32(QWord(V) shr (32 - BitShift));
  end;
  A := Tmp;
end;

function BigBit(const A: TJSBigInt; ABit: Integer): Boolean;
begin
  if (ABit < 0) or (ABit >= 256) then
    Exit(False);
  Result := ((A[ABit div 32] shr (ABit mod 32)) and 1) <> 0;
end;

procedure BigShiftRightRound(var A: TJSBigInt; ABits: Integer);
var
  Tmp: TJSBigInt;
  LimbShift, BitShift, I, Src: Integer;
  V: UInt32;
  RoundUp: Boolean;
  Carry: QWord;
begin
  if ABits <= 0 then Exit;
  RoundUp := BigBit(A, ABits - 1);
  LimbShift := ABits div 32;
  BitShift := ABits mod 32;
  for I := 0 to High(Tmp) do
    Tmp[I] := 0;
  for I := 0 to High(A) do
  begin
    Src := I + LimbShift;
    if Src > High(A) then Break;
    V := A[Src];
    Tmp[I] := Tmp[I] or UInt32(QWord(V) shr BitShift);
    if (BitShift > 0) and (Src + 1 <= High(A)) then
      Tmp[I] := Tmp[I] or UInt32(QWord(A[Src + 1]) shl (32 - BitShift));
  end;
  A := Tmp;
  if RoundUp then
  begin
    Carry := 1;
    for I := 0 to High(A) do
    begin
      Carry := Carry + A[I];
      A[I] := UInt32(Carry and $FFFFFFFF);
      Carry := Carry shr 32;
      if Carry = 0 then Break;
    end;
  end;
end;

function BigIsZero(const A: TJSBigInt): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(A) do
    if A[I] <> 0 then
      Exit(False);
  Result := True;
end;

function BigDivSmall(var A: TJSBigInt; ADiv: UInt32): UInt32;
var
  I: Integer;
  Cur: QWord;
begin
  Cur := 0;
  for I := High(A) downto 0 do
  begin
    Cur := (Cur shl 32) or A[I];
    A[I] := UInt32(Cur div ADiv);
    Cur := Cur mod ADiv;
  end;
  Result := UInt32(Cur);
end;

function BigToDecimal(const A: TJSBigInt): UnicodeString;
var
  T: TJSBigInt;
  D: UInt32;
  Ch: UnicodeString;
begin
  T := A;
  Result := '';
  if BigIsZero(T) then
    Exit('0');
  while not BigIsZero(T) do
  begin
    D := BigDivSmall(T, 10);
    Ch := WideChar(Ord('0') + D);
    Result := Ch + Result;
  end;
end;

function ExactToFixed(ANumber: Double; ADigits: Integer): UnicodeString;
var
  BitsVal: QWord;
  AbsVal: Double;
  ExpField: Integer;
  Mantissa: QWord;
  E2: Integer;
  Big: TJSBigInt;
  I, Len, FracPos: Integer;
  Neg: Boolean;
  Digits: UnicodeString;
begin
  Neg := ANumber < 0;
  AbsVal := Abs(ANumber);
  Move(AbsVal, BitsVal, SizeOf(BitsVal));
  ExpField := Integer((BitsVal shr 52) and $7FF);
  Mantissa := BitsVal and QWord($000FFFFFFFFFFFFF);
  if ExpField = 0 then
    E2 := -1022 - 52
  else
  begin
    Mantissa := Mantissa or QWord(1) shl 52;
    E2 := ExpField - 1023 - 52;
  end;
  BigSet(Big, Mantissa);
  for I := 1 to ADigits do
    BigMulSmall(Big, 10);
  if E2 >= 0 then
    BigShiftLeft(Big, E2)
  else
    BigShiftRightRound(Big, -E2);
  Digits := BigToDecimal(Big);
  if ADigits > 0 then
  begin
    if Length(Digits) <= ADigits then
      Digits := StringOfChar('0', ADigits - Length(Digits) + 1) + Digits;
    FracPos := Length(Digits) - ADigits;
    Digits := Copy(Digits, 1, FracPos) + '.' +
      Copy(Digits, FracPos + 1, ADigits);
  end;
  if Neg and (Digits <> '0') then
    Result := '-' + Digits
  else
    Result := Digits;
end;

// ES5 this-value checks для String/Number/Boolean prototypes: методы
// valueOf/toString не должны молча коэрсить чужой primitive/object.
// EN: ES5 this-value checks for String/Number/Boolean prototypes: valueOf/toString
// EN: must not silently coerce a foreign primitive/object.
function ThisStringValue(const AValue: TJSValue): UnicodeString;
begin
  if AValue is TJSStringObject then
    Exit(TJSStringObject(AValue).Value);
  if AValue.IsString then
    Exit(AValue.StringValue);
  raise EJSThrow.Create('TypeError: String method called on incompatible receiver',
    nil, 0, 0);
end;

function ThisNumberValue(const AValue: TJSValue): Double;
begin
  if AValue is TJSNumberObject then
    Exit(TJSNumberObject(AValue).Value);
  if AValue.IsNumber then
    Exit(AValue.NumberValue);
  raise EJSThrow.Create('TypeError: Number method called on incompatible receiver',
    nil, 0, 0);
end;

function ThisBooleanValue(const AValue: TJSValue): Boolean;
begin
  if AValue is TJSBooleanObject then
    Exit(TJSBooleanObject(AValue).Value);
  if AValue.IsBoolean then
    Exit(AValue.BoolValue);
  raise EJSThrow.Create('TypeError: Boolean method called on incompatible receiver',
    nil, 0, 0);
end;

// Cased-символ для правила final sigma; simple mapping у ß/ligatures совпадает,
// поэтому они добавляются явно.
// EN: Cased character for final-sigma rule; simple mapping of ß/ligatures matches,
// EN: so they are added explicitly.
function IsCasedChar(C: WideChar): Boolean;
begin
  if (C = #$00DF) or ((C >= #$FB00) and (C <= #$FB06)) then
    Exit(True);
  Result := UnicodeUpperCase(C) <> UnicodeLowerCase(C);
end;

// Приводит экспоненциальную запись к ES5-виду: нижний 'e', без ведущих
// нулей в экспоненте, с явным знаком.
// EN: Normalizes exponential notation to ES5 form: lowercase 'e', no leading
// EN: zeros in exponent, with explicit sign.
function NormalizeExponent(const S: UnicodeString): UnicodeString;
var
  P, I: Integer;
  Mant, Exp, Sign, Digits: UnicodeString;
begin
  P := Pos('E', S);
  if P = 0 then
    P := Pos('e', S);
  if P = 0 then
    Exit(S);
  Mant := Copy(S, 1, P - 1);
  Exp := Copy(S, P + 1, Length(S));
  Sign := '+';
  if (Exp <> '') and ((Exp[1] = '+') or (Exp[1] = '-')) then
  begin
    Sign := Exp[1];
    Delete(Exp, 1, 1);
  end;
  I := 0;
  while (I < Length(Exp)) and (Exp[I + 1] = '0') do
    Inc(I);
  Digits := Copy(Exp, I + 1, Length(Exp));
  if Digits = '' then
    Digits := '0';
  Result := Mant + 'e' + Sign + Digits;
end;

// Преобразует обычную десятичную запись JSNumberToString в экспоненциальную
// без потери цифр (используется toExponential без fractionDigits).
// EN: Converts plain decimal JSNumberToString output to exponential without losing
// EN: digits (used by toExponential without fractionDigits).
function DecimalToExponential(const S: UnicodeString): UnicodeString;
var
  T, IntPart, Frac, Digits, Mant: UnicodeString;
  I, First, Exp: Integer;
  Neg: Boolean;
begin
  if Pos('e', S) > 0 then
    Exit(NormalizeExponent(S));
  if Pos('E', S) > 0 then
    Exit(NormalizeExponent(S));
  T := S;
  Neg := (T <> '') and (T[1] = '-');
  if Neg then
    Delete(T, 1, 1);
  I := Pos('.', T);
  if I = 0 then
  begin
    IntPart := T;
    Frac := '';
  end
  else
  begin
    IntPart := Copy(T, 1, I - 1);
    Frac := Copy(T, I + 1, Length(T));
  end;
  Digits := IntPart + Frac;
  First := 1;
  while (First <= Length(Digits)) and (Digits[First] = '0') do
    Inc(First);
  if First > Length(Digits) then
    Exit('0e+0');
  Exp := Length(IntPart) - First;
  Mant := Copy(Digits, First, Length(Digits));
  while (Length(Mant) > 1) and (Mant[Length(Mant)] = '0') do
    Delete(Mant, Length(Mant), 1);
  if Length(Mant) > 1 then
    Mant := Mant[1] + '.' + Copy(Mant, 2, Length(Mant));
  if Neg then
    Mant := '-' + Mant;
  if Exp >= 0 then
    Result := Mant + 'e+' + UnicodeString(IntToStr(Exp))
  else
    Result := Mant + 'e-' + UnicodeString(IntToStr(-Exp));
end;

// Unicode SpecialCasing для toUpperCase (unconditional mappings).
// EN: Unicode SpecialCasing for toUpperCase (unconditional mappings).
function StrUpper(const S: UnicodeString): UnicodeString;
var
  I: Integer;
  C: WideChar;
  U: UnicodeString;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    case C of
      #$00DF: Result := Result + WideChar(#$0053) + WideChar(#$0053);
      #$0130: Result := Result + WideChar(#$0130);
      #$0149: Result := Result + WideChar(#$02BC) + WideChar(#$004E);
      #$01F0: Result := Result + WideChar(#$004A) + WideChar(#$030C);
      #$0390: Result := Result + WideChar(#$0399) + WideChar(#$0308) + WideChar(#$0301);
      #$03B0: Result := Result + WideChar(#$03A5) + WideChar(#$0308) + WideChar(#$0301);
      #$0587: Result := Result + WideChar(#$0535) + WideChar(#$0552);
      #$1E96: Result := Result + WideChar(#$0048) + WideChar(#$0331);
      #$1E97: Result := Result + WideChar(#$0054) + WideChar(#$0308);
      #$1E98: Result := Result + WideChar(#$0057) + WideChar(#$030A);
      #$1E99: Result := Result + WideChar(#$0059) + WideChar(#$030A);
      #$1E9A: Result := Result + WideChar(#$0041) + WideChar(#$02BE);
      #$1F50: Result := Result + WideChar(#$03A5) + WideChar(#$0313);
      #$1F52: Result := Result + WideChar(#$03A5) + WideChar(#$0313) + WideChar(#$0300);
      #$1F54: Result := Result + WideChar(#$03A5) + WideChar(#$0313) + WideChar(#$0301);
      #$1F56: Result := Result + WideChar(#$03A5) + WideChar(#$0313) + WideChar(#$0342);
      #$1F80: Result := Result + WideChar(#$1F08) + WideChar(#$0399);
      #$1F81: Result := Result + WideChar(#$1F09) + WideChar(#$0399);
      #$1F82: Result := Result + WideChar(#$1F0A) + WideChar(#$0399);
      #$1F83: Result := Result + WideChar(#$1F0B) + WideChar(#$0399);
      #$1F84: Result := Result + WideChar(#$1F0C) + WideChar(#$0399);
      #$1F85: Result := Result + WideChar(#$1F0D) + WideChar(#$0399);
      #$1F86: Result := Result + WideChar(#$1F0E) + WideChar(#$0399);
      #$1F87: Result := Result + WideChar(#$1F0F) + WideChar(#$0399);
      #$1F88: Result := Result + WideChar(#$1F08) + WideChar(#$0399);
      #$1F89: Result := Result + WideChar(#$1F09) + WideChar(#$0399);
      #$1F8A: Result := Result + WideChar(#$1F0A) + WideChar(#$0399);
      #$1F8B: Result := Result + WideChar(#$1F0B) + WideChar(#$0399);
      #$1F8C: Result := Result + WideChar(#$1F0C) + WideChar(#$0399);
      #$1F8D: Result := Result + WideChar(#$1F0D) + WideChar(#$0399);
      #$1F8E: Result := Result + WideChar(#$1F0E) + WideChar(#$0399);
      #$1F8F: Result := Result + WideChar(#$1F0F) + WideChar(#$0399);
      #$1F90: Result := Result + WideChar(#$1F28) + WideChar(#$0399);
      #$1F91: Result := Result + WideChar(#$1F29) + WideChar(#$0399);
      #$1F92: Result := Result + WideChar(#$1F2A) + WideChar(#$0399);
      #$1F93: Result := Result + WideChar(#$1F2B) + WideChar(#$0399);
      #$1F94: Result := Result + WideChar(#$1F2C) + WideChar(#$0399);
      #$1F95: Result := Result + WideChar(#$1F2D) + WideChar(#$0399);
      #$1F96: Result := Result + WideChar(#$1F2E) + WideChar(#$0399);
      #$1F97: Result := Result + WideChar(#$1F2F) + WideChar(#$0399);
      #$1F98: Result := Result + WideChar(#$1F28) + WideChar(#$0399);
      #$1F99: Result := Result + WideChar(#$1F29) + WideChar(#$0399);
      #$1F9A: Result := Result + WideChar(#$1F2A) + WideChar(#$0399);
      #$1F9B: Result := Result + WideChar(#$1F2B) + WideChar(#$0399);
      #$1F9C: Result := Result + WideChar(#$1F2C) + WideChar(#$0399);
      #$1F9D: Result := Result + WideChar(#$1F2D) + WideChar(#$0399);
      #$1F9E: Result := Result + WideChar(#$1F2E) + WideChar(#$0399);
      #$1F9F: Result := Result + WideChar(#$1F2F) + WideChar(#$0399);
      #$1FA0: Result := Result + WideChar(#$1F68) + WideChar(#$0399);
      #$1FA1: Result := Result + WideChar(#$1F69) + WideChar(#$0399);
      #$1FA2: Result := Result + WideChar(#$1F6A) + WideChar(#$0399);
      #$1FA3: Result := Result + WideChar(#$1F6B) + WideChar(#$0399);
      #$1FA4: Result := Result + WideChar(#$1F6C) + WideChar(#$0399);
      #$1FA5: Result := Result + WideChar(#$1F6D) + WideChar(#$0399);
      #$1FA6: Result := Result + WideChar(#$1F6E) + WideChar(#$0399);
      #$1FA7: Result := Result + WideChar(#$1F6F) + WideChar(#$0399);
      #$1FA8: Result := Result + WideChar(#$1F68) + WideChar(#$0399);
      #$1FA9: Result := Result + WideChar(#$1F69) + WideChar(#$0399);
      #$1FAA: Result := Result + WideChar(#$1F6A) + WideChar(#$0399);
      #$1FAB: Result := Result + WideChar(#$1F6B) + WideChar(#$0399);
      #$1FAC: Result := Result + WideChar(#$1F6C) + WideChar(#$0399);
      #$1FAD: Result := Result + WideChar(#$1F6D) + WideChar(#$0399);
      #$1FAE: Result := Result + WideChar(#$1F6E) + WideChar(#$0399);
      #$1FAF: Result := Result + WideChar(#$1F6F) + WideChar(#$0399);
      #$1FB2: Result := Result + WideChar(#$1FBA) + WideChar(#$0399);
      #$1FB3: Result := Result + WideChar(#$0391) + WideChar(#$0399);
      #$1FB4: Result := Result + WideChar(#$0386) + WideChar(#$0399);
      #$1FB6: Result := Result + WideChar(#$0391) + WideChar(#$0342);
      #$1FB7: Result := Result + WideChar(#$0391) + WideChar(#$0342) + WideChar(#$0399);
      #$1FBC: Result := Result + WideChar(#$0391) + WideChar(#$0399);
      #$1FC2: Result := Result + WideChar(#$1FCA) + WideChar(#$0399);
      #$1FC3: Result := Result + WideChar(#$0397) + WideChar(#$0399);
      #$1FC4: Result := Result + WideChar(#$0389) + WideChar(#$0399);
      #$1FC6: Result := Result + WideChar(#$0397) + WideChar(#$0342);
      #$1FC7: Result := Result + WideChar(#$0397) + WideChar(#$0342) + WideChar(#$0399);
      #$1FCC: Result := Result + WideChar(#$0397) + WideChar(#$0399);
      #$1FD2: Result := Result + WideChar(#$0399) + WideChar(#$0308) + WideChar(#$0300);
      #$1FD3: Result := Result + WideChar(#$0399) + WideChar(#$0308) + WideChar(#$0301);
      #$1FD6: Result := Result + WideChar(#$0399) + WideChar(#$0342);
      #$1FD7: Result := Result + WideChar(#$0399) + WideChar(#$0308) + WideChar(#$0342);
      #$1FE2: Result := Result + WideChar(#$03A5) + WideChar(#$0308) + WideChar(#$0300);
      #$1FE3: Result := Result + WideChar(#$03A5) + WideChar(#$0308) + WideChar(#$0301);
      #$1FE4: Result := Result + WideChar(#$03A1) + WideChar(#$0313);
      #$1FE6: Result := Result + WideChar(#$03A5) + WideChar(#$0342);
      #$1FE7: Result := Result + WideChar(#$03A5) + WideChar(#$0308) + WideChar(#$0342);
      #$1FF2: Result := Result + WideChar(#$1FFA) + WideChar(#$0399);
      #$1FF3: Result := Result + WideChar(#$03A9) + WideChar(#$0399);
      #$1FF4: Result := Result + WideChar(#$038F) + WideChar(#$0399);
      #$1FF6: Result := Result + WideChar(#$03A9) + WideChar(#$0342);
      #$1FF7: Result := Result + WideChar(#$03A9) + WideChar(#$0342) + WideChar(#$0399);
      #$1FFC: Result := Result + WideChar(#$03A9) + WideChar(#$0399);
      #$FB00: Result := Result + WideChar(#$0046) + WideChar(#$0046);
      #$FB01: Result := Result + WideChar(#$0046) + WideChar(#$0049);
      #$FB02: Result := Result + WideChar(#$0046) + WideChar(#$004C);
      #$FB03: Result := Result + WideChar(#$0046) + WideChar(#$0046) + WideChar(#$0049);
      #$FB04: Result := Result + WideChar(#$0046) + WideChar(#$0046) + WideChar(#$004C);
      #$FB05: Result := Result + WideChar(#$0053) + WideChar(#$0054);
      #$FB06: Result := Result + WideChar(#$0053) + WideChar(#$0054);
      #$FB13: Result := Result + WideChar(#$0544) + WideChar(#$0546);
      #$FB14: Result := Result + WideChar(#$0544) + WideChar(#$0535);
      #$FB15: Result := Result + WideChar(#$0544) + WideChar(#$053B);
      #$FB16: Result := Result + WideChar(#$054E) + WideChar(#$0546);
      #$FB17: Result := Result + WideChar(#$0544) + WideChar(#$053D);
    else
      U := UnicodeUpperCase(C);
      if U = '' then
        Result := Result + C
      else
        Result := Result + U;
    end;
  end;
end;

// Свойства Cased/Case_Ignorable, нужные для Final_Sigma в UTF-16.
// EN: Cased/Case_Ignorable properties needed for Final_Sigma in UTF-16.
function IsCaseIgnorableChar(C: WideChar): Boolean;
begin
  Result := (C = #$002E) or (C = #$00AD) or (C = #$0345) or
    ((C >= #$0300) and (C <= #$036F));
end;

function IsCasedCodePoint(ACode: Cardinal): Boolean;
begin
  if ACode <= $FFFF then
    Exit(IsCasedChar(WideChar(ACode)));
  // Mathematical Alphanumeric Symbols: буквы (не digits).
// EN: Mathematical Alphanumeric Symbols: letters (not digits).
  Result := (ACode >= $1D400) and (ACode <= $1D7CB);
end;

function IsIgnorableCodePoint(ACode: Cardinal): Boolean;
begin
  if ACode <= $FFFF then
    Exit(IsCaseIgnorableChar(WideChar(ACode)));
  Result := ((ACode >= $1D165) and (ACode <= $1D169)) or
    ((ACode >= $1D16D) and (ACode <= $1D172)) or
    ((ACode >= $1D17B) and (ACode <= $1D182)) or
    ((ACode >= $1D185) and (ACode <= $1D18B)) or
    ((ACode >= $1D1AA) and (ACode <= $1D1AD)) or
    ((ACode >= $1D242) and (ACode <= $1D244));
end;

function CodePointAt(const S: UnicodeString; APos: Integer;
  out ALen: Integer): Cardinal;
begin
  Result := Ord(S[APos]);
  ALen := 1;
  if (Result >= $D800) and (Result <= $DBFF) and (APos < Length(S)) and
    (Ord(S[APos + 1]) >= $DC00) and (Ord(S[APos + 1]) <= $DFFF) then
  begin
    Result := $10000 + ((Result - $D800) shl 10) +
      (Ord(S[APos + 1]) - $DC00);
    ALen := 2;
  end;
end;

// Simple lower + final sigma Σ→ς перед не-cased концом слова.
// EN: Simple lowercasing + final sigma Σ->ς before non-cased word end.
function StrLower(const S: UnicodeString): UnicodeString;
var
  I, P, Adv: Integer;
  C: WideChar;
  L: UnicodeString;
  CP: Cardinal;
  PrevCased, NextCased: Boolean;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if C = #$0130 then
    begin
      Result := Result + 'i' + WideChar(#$0307);
      Inc(I);
      Continue;
    end;
    if C = #$03A3 then
    begin
      PrevCased := False;
      P := I - 1;
      while P >= 1 do
      begin
        if (Ord(S[P]) >= $DC00) and (Ord(S[P]) <= $DFFF) and (P > 1) and
          (Ord(S[P - 1]) >= $D800) and (Ord(S[P - 1]) <= $DBFF) then
        begin
          CP := $10000 + ((Cardinal(Ord(S[P - 1])) - $D800) shl 10) +
            (Cardinal(Ord(S[P])) - $DC00);
          Adv := 2;
        end
        else
        begin
          CP := Cardinal(Ord(S[P]));
          Adv := 1;
        end;
        if IsIgnorableCodePoint(CP) then
          Dec(P, Adv)
        else
        begin
          PrevCased := IsCasedCodePoint(CP);
          Break;
        end;
      end;
      NextCased := False;
      P := I + 1;
      while P <= Length(S) do
      begin
        CP := CodePointAt(S, P, Adv);
        if IsIgnorableCodePoint(CP) then
          Inc(P, Adv)
        else
        begin
          NextCased := IsCasedCodePoint(CP);
          Break;
        end;
      end;
      if PrevCased and (not NextCased) then
        Result := Result + WideChar(#$03C2)
      else
        Result := Result + WideChar(#$03C3);
    end
    else
    begin
      L := UnicodeLowerCase(C);
      if L = '' then
        Result := Result + C
      else
        Result := Result + L;
    end;
    Inc(I);
  end;
end;

// Поиск подстроки по кодовым единицам UTF-16; AStart уже нормализован
// вызывающим методом String.
// EN: Substring search by UTF-16 code units; AStart is already normalized
// EN: by the calling String method.
function StrIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
var
  I, J: Integer;
begin
  if ASub = '' then
    Exit(AStart);
  if AStart < 0 then
    AStart := 0;
  for I := AStart to Length(S) - Length(ASub) do
  begin
    J := 1;
    while (J <= Length(ASub)) and (S[I + J] = ASub[J]) do
      Inc(J);
    if J > Length(ASub) then
      Exit(I);
  end;
  Result := -1;
end;

// Обратный поиск; стартовая позиция по ES5 сначала зажимается в [0, len].
// EN: Backward search; ES5 start position is clamped to [0, len] first.
function StrLastIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
var
  I, J: Integer;
begin
  if AStart < 0 then
    AStart := 0;
  if AStart > Length(S) then
    AStart := Length(S);
  if ASub = '' then
    Exit(AStart);
  if AStart > Length(S) - Length(ASub) then
    AStart := Length(S) - Length(ASub);
  if AStart < 0 then
    Exit(-1);
  for I := AStart downto 0 do
  begin
    J := 1;
    while (J <= Length(ASub)) and (S[I + J] = ASub[J]) do
      Inc(J);
    if J > Length(ASub) then
      Exit(I);
  end;
  Result := -1;
end;

const
  RadixDigits: AnsiString = '0123456789abcdefghijklmnopqrstuvwxyz';

// Перевод десятичной строки целого в заданную систему счисления длинным
// делением; работает и для double > Int64.
// EN: Convert decimal integer string to given radix by long division;
// EN: works for double > Int64 too.
function DecimalToRadix(const ADecimal: AnsiString; ARadix: Integer): UnicodeString;
var
  Cur, Next: AnsiString;
  I, Carry, Value, Digit: Integer;
begin
  Result := '';
  Cur := ADecimal;
  if Cur = '' then
    Cur := '0';
  while Cur <> '0' do
  begin
    Carry := 0;
    Next := '';
    for I := 1 to Length(Cur) do
    begin
      Value := Carry * 10 + (Ord(Cur[I]) - Ord('0'));
      Carry := Value mod ARadix;
      Value := Value div ARadix;
      if (Next <> '') or (Value <> 0) then
        Next := Next + Chr(Ord('0') + Value);
    end;
    if Next = '' then
      Next := '0';
    Result := UnicodeString(RadixDigits[Carry + 1]) + Result;
    Cur := Next;
  end;
  if Result = '' then
    Result := '0';
end;

// Number.prototype.toString(radix): целая часть переводится точно, дробная —
// multiply-by-radix. Для степеней двойки запись точная (до 1100 разрядов,
// включая subnormal), для остальных radix — ограниченное приближение.
// EN: Number.prototype.toString(radix): integer part is converted exactly, fraction
// EN: by multiply-by-radix. For powers of two representation is exact (up to 1100
// EN: digits, including subnormal), for other radixes it is a bounded approximation.
function NumberToRadix(const N: Double; ARadix: Integer): UnicodeString;
var
  A, IntPart, F: Double;
  DecInt: AnsiString;
  Neg: Boolean;
  D, Count, MaxDigits: Integer;
  S: UnicodeString;
  FS: TFormatSettings;
begin
  if ARadix = 10 then
    Exit(JSNumberToString(N));
  if (ARadix < 2) or (ARadix > 36) then
    raise EJSThrow.Create('RangeError: invalid radix', nil, 0, 0);
  if IsNaN(N) or IsInfinite(N) then
    Exit(JSNumberToString(N));
  Neg := N < 0;
  A := Abs(N);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  IntPart := Int(A);
  DecInt := FloatToStrF(IntPart, ffFixed, 0, 0, FS);
  S := DecimalToRadix(DecInt, ARadix);
  F := A - IntPart;
  if F > 0 then
  begin
    S := S + '.';
    if (ARadix = 2) or (ARadix = 4) or (ARadix = 8) or (ARadix = 16) or
      (ARadix = 32) then
      MaxDigits := 1100
    else
      MaxDigits := 32;
    Count := 0;
    while (F > 0) and (Count < MaxDigits) do
    begin
      F := F * ARadix;
      D := Trunc(F);
      if D >= ARadix then
        D := ARadix - 1;
      S := S + UnicodeString(RadixDigits[D + 1]);
      F := F - D;
      Inc(Count);
    end;
  end;
  if Neg then
    S := '-' + S;
  Result := S;
end;

function ToIntValue(AValue: TJSValue): Int64;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if IsNaN(N) then
    Exit(0);
  if N >= 9223372036854775807.0 then
    Exit(High(Int64));
  if N <= -9223372036854775808.0 then
    Exit(Low(Int64));
  Result := Trunc(N);
end;

// ToInteger с насыщением в заданном диапазоне: защищает Integer-переменные
// от переполнения при Infinity/огромных числах.
// EN: ToInteger with saturation in given range: protects Integer variables
// EN: from overflow on Infinity/huge numbers.
function ToIntInRange(AValue: TJSValue; ALow, AHigh: Int64): Integer;
var
  N: Double;
  I: Int64;
begin
  N := AValue.ToNumber;
  if IsNaN(N) then
    Exit(0);
  if N <= ALow then
    Exit(Integer(ALow));
  if N >= AHigh then
    Exit(Integer(AHigh));
  I := Trunc(N);
  if I < ALow then
    I := ALow
  else if I > AHigh then
    I := AHigh;
  Result := Integer(I);
end;

function IsNegativeZero(const N: Double): Boolean;
var
  Bits: QWord;
begin
  Move(N, Bits, SizeOf(Bits));
  Result := Bits = (QWord(1) shl 63);
end;

function NegativeZero: Double;
var
  Bits: QWord;
begin
  Bits := QWord(1) shl 63;
  Move(Bits, Result, SizeOf(Result));
end;

function StrictEq(A, B: TJSValue): Boolean;
begin
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    jvkUndefined, jvkNull: Result := True;
    jvkBoolean: Result := A.BoolValue = B.BoolValue;
    jvkNumber:
      begin
        if IsNaN(A.NumberValue) or IsNaN(B.NumberValue) then
          Exit(False);
        Result := A.NumberValue = B.NumberValue;
      end;
    jvkString: Result := A.StringValue = B.StringValue;
    jvkSymbol: Result := A.StringValue = B.StringValue;
    jvkObject: Result := A = B;
  else
    Result := False;
  end;
end;

constructor TJSStdlib.Create(AHeap: TJSHeap; AGlobalEnv: TJSEnv;
  AGlobal: TJSObject; AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobalEnv := AGlobalEnv;
  FGlobal := AGlobal;
  FVM := AVM;
  FSeed := Cardinal(PtrUInt(Self)) xor Cardinal(GetTickCount64);
end;

destructor TJSStdlib.Destroy;
begin
  inherited Destroy;
end;

procedure TJSStdlib.DefineNative(AObject: TJSObject; const AName: AnsiString;
  ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    AUserData);
  AObject.DefineDataProperty(UnicodeString(AName), Fn, True, False, True);
end;

procedure TJSStdlib.DefineGlobal(const AName: AnsiString; AValue: TJSValue);
begin
  FGlobal.DefineDataProperty(UnicodeString(AName), AValue, True, False, True);
end;

function TJSStdlib.NewConstructor(const AName: AnsiString;
  ACallback: TJSFunctionCallback; APrototype: TJSObject;
  ALength: Integer): TJSFunction;
begin
  Result := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    nil);
  Result.IsConstructor := True;
  Result.DefineDataProperty('prototype', APrototype, False, False, False);
  APrototype.DefineDataProperty('constructor', Result, True, False, True);
end;

procedure TJSStdlib.AddArrayResult(AArray: TJSArray; AIndex: Int64;
  AValue: TJSValue);
begin
  // Внутренняя сборка результата не должна попадать под setter-ы
  // Array.prototype для числовых имён.
  // EN: Internal result construction must not hit Array.prototype setters
  // EN: for numeric property names.
  AArray.DefineDataProperty(IntToStr(AIndex), AValue, True, True, True);
  if AIndex >= AArray.LengthValue then
    AArray.SetLengthValue(FHeap.NewNumber(AIndex + 1));
end;

// Достраивает стандартную библиотеку поверх jsbuiltins: прототипы String/
// Number/Boolean, Math, Function.call/apply/bind, Object statics, Array extras,
// глобальные функции и URI/eval helpers.
// EN: Extends standard library on top of jsbuiltins: String/Number/Boolean
// EN: prototypes, Math, Function methods, Object statics/defineProperty,
// EN: global functions and URI/eval helpers.
procedure TJSStdlib.Setup;
var
  ObjProto, FnProto, ArrProto: TJSObject;
  StrProto, NumProto, BoolProto: TJSObject;
  StrCtor, NumCtor, BoolCtor, FnCtor, EvalFn, SymCtor: TJSFunction;
  MathObj, ObjCtor: TJSObject;
  I: Integer;
  Names: array[0..8] of AnsiString;
  Values: array[0..8] of Double;
  MethodNames: array[0..19] of AnsiString;
  MethodLengths: array[0..19] of Integer;
  MathNames: array[0..17] of AnsiString;
  MathLengths: array[0..17] of Integer;
  ArrayNames: array[0..16] of AnsiString;
  ArrayLengths: array[0..16] of Integer;
begin
  ObjProto := FHeap.ObjectPrototype;
  FnProto := FHeap.FunctionPrototype;
  ArrProto := FHeap.ArrayPrototype;

  // String.prototype сам является String-объектом с [[StringData]] = "";
  // иначе Object.prototype.toString и удалённый toString дают неверный тег.
  // EN: String.prototype itself is a String object with [[StringData]] = "";
  // EN: otherwise Object.prototype.toString and deleted toString produce wrong tag.
  StrProto := FHeap.NewStringObject('');
  StrProto.Prototype := ObjProto;
  FHeap.StringPrototype := StrProto;
  MethodNames[0] := 'charAt';
  MethodNames[1] := 'charCodeAt';
  MethodNames[2] := 'indexOf';
  MethodNames[3] := 'lastIndexOf';
  MethodNames[4] := 'substring';
  MethodNames[5] := 'substr';
  MethodNames[6] := 'slice';
  MethodNames[7] := 'toUpperCase';
  MethodNames[8] := 'toLowerCase';
  MethodNames[9] := 'trim';
  MethodNames[10] := 'concat';
  MethodNames[11] := 'split';
  MethodNames[12] := 'toString';
  MethodNames[13] := 'valueOf';
  MethodNames[14] := 'localeCompare';
  MethodNames[15] := 'match';
  MethodNames[16] := 'search';
  MethodNames[17] := 'replace';
  MethodNames[18] := 'toLocaleUpperCase';
  MethodNames[19] := 'toLocaleLowerCase';
  MethodLengths[0] := 1;  // charAt
  MethodLengths[1] := 1;  // charCodeAt
  MethodLengths[2] := 1;  // indexOf
  MethodLengths[3] := 1;  // lastIndexOf
  MethodLengths[4] := 2;  // substring
  MethodLengths[5] := 2;  // substr
  MethodLengths[6] := 2;  // slice
  MethodLengths[7] := 0;  // toUpperCase
  MethodLengths[8] := 0;  // toLowerCase
  MethodLengths[9] := 0;  // trim
  MethodLengths[10] := 1; // concat
  MethodLengths[11] := 2; // split
  MethodLengths[12] := 0; // toString
  MethodLengths[13] := 0; // valueOf
  MethodLengths[14] := 1; // localeCompare
  MethodLengths[15] := 1; // match
  MethodLengths[16] := 1; // search
  MethodLengths[17] := 2; // replace
  MethodLengths[18] := 0; // toLocaleUpperCase
  MethodLengths[19] := 0; // toLocaleLowerCase
  for I := 0 to 19 do
    DefineNative(StrProto, MethodNames[I], @StringCallback,
      MethodLengths[I], Pointer(PtrInt(I)));
  StrCtor := NewConstructor('String', @StringConstructor, StrProto, 1);
  StrCtor.DefineDataProperty('fromCharCode',
    FHeap.NewNativeFunction('fromCharCode', 1, @StringFromCharCode, nil),
    True, False, True);
  DefineGlobal('String', StrCtor);
  SymCtor := FHeap.NewNativeFunction('Symbol', 0, @SymbolFunction, nil);
  SymCtor.DefineDataProperty('iterator', FHeap.SymbolIterator, False, False,
    False);
  DefineGlobal('Symbol', SymCtor);
  ArrProto.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('', 0, @FHeap.ArrayIteratorMethod, nil),
    True, False, True);
  StrProto.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('', 0, @FHeap.ArrayIteratorMethod, nil),
    True, False, True);

  NumProto := FHeap.NewNumberObject(0);
  NumProto.Prototype := ObjProto;
  FHeap.NumberPrototype := NumProto;
  DefineNative(NumProto, 'toString', @NumberCallback, 1, Pointer(PtrInt(0)));
  DefineNative(NumProto, 'valueOf', @NumberCallback, 0, Pointer(PtrInt(1)));
  DefineNative(NumProto, 'toFixed', @NumberCallback, 1, Pointer(PtrInt(2)));
  DefineNative(NumProto, 'toExponential', @NumberCallback, 1, Pointer(PtrInt(3)));
  DefineNative(NumProto, 'toPrecision', @NumberCallback, 1, Pointer(PtrInt(4)));
  DefineNative(NumProto, 'toLocaleString', @NumberCallback, 0,
    Pointer(PtrInt(5)));
  NumCtor := NewConstructor('Number', @NumberConstructor, NumProto, 1);
  NumCtor.DefineDataProperty('MAX_VALUE',
    FHeap.NewNumber(1.7976931348623157e308), False, False, False);
  NumCtor.DefineDataProperty('MIN_VALUE', FHeap.NewNumber(5.0e-324), False,
    False, False);
  NumCtor.DefineDataProperty('EPSILON',
    FHeap.NewNumber(2.220446049250313e-16), False, False, False);
  NumCtor.DefineDataProperty('NaN', FHeap.NewNumber(NaN), False, False, False);
  NumCtor.DefineDataProperty('POSITIVE_INFINITY', FHeap.NewNumber(Infinity),
    False, False, False);
  NumCtor.DefineDataProperty('NEGATIVE_INFINITY', FHeap.NewNumber(-Infinity),
    False, False, False);
  DefineGlobal('Number', NumCtor);

  BoolProto := FHeap.NewBooleanObject(False);
  BoolProto.Prototype := ObjProto;
  FHeap.BooleanPrototype := BoolProto;
  DefineNative(BoolProto, 'toString', @BooleanCallback, 0, Pointer(PtrInt(0)));
  DefineNative(BoolProto, 'valueOf', @BooleanCallback, 0, Pointer(PtrInt(1)));
  DefineNative(BoolProto, 'toLocaleString', @BooleanCallback, 0,
    Pointer(PtrInt(2)));
  BoolCtor := NewConstructor('Boolean', @BooleanConstructor, BoolProto, 1);
  DefineGlobal('Boolean', BoolCtor);

  MathObj := FHeap.NewObjectWithClass(ObjProto, 'Math');
  Names[0] := 'PI'; Values[0] := Pi;
  Names[1] := 'E'; Values[1] := Exp(1);
  Names[2] := 'LN2'; Values[2] := Ln(2);
  Names[3] := 'LN10'; Values[3] := Ln(10);
  Names[4] := 'LOG2E'; Values[4] := 1 / Ln(2);
  Names[5] := 'LOG10E'; Values[5] := 1 / Ln(10);
  Names[6] := 'SQRT1_2'; Values[6] := Sqrt(0.5);
  Names[7] := 'SQRT2'; Values[7] := Sqrt(2);
  for I := 0 to 7 do
    MathObj.DefineDataProperty(UnicodeString(Names[I]), FHeap.NewNumber(Values[I]),
      False, False, False);
  MathNames[0] := 'abs'; MathNames[1] := 'floor'; MathNames[2] := 'ceil';
  MathNames[3] := 'round'; MathNames[4] := 'sqrt'; MathNames[5] := 'pow';
  MathNames[6] := 'max'; MathNames[7] := 'min'; MathNames[8] := 'exp';
  MathNames[9] := 'log'; MathNames[10] := 'sin'; MathNames[11] := 'cos';
  MathNames[12] := 'tan'; MathNames[13] := 'asin'; MathNames[14] := 'acos';
  MathNames[15] := 'atan'; MathNames[16] := 'atan2'; MathNames[17] := 'random';
  for I := 0 to 17 do
    MathLengths[I] := 1;
  MathLengths[5] := 2;  // pow
  MathLengths[6] := 2;  // max
  MathLengths[7] := 2;  // min
  MathLengths[16] := 2; // atan2
  MathLengths[17] := 0; // random
  for I := 0 to 17 do
    DefineNative(MathObj, MathNames[I], @MathCallback, MathLengths[I],
      Pointer(PtrInt(I)));
  DefineGlobal('Math', MathObj);

  DefineNative(FnProto, 'call', @FunctionCall, 1, nil);
  DefineNative(FnProto, 'apply', @FunctionApply, 2, nil);
  DefineNative(FnProto, 'bind', @FunctionBind, 1, nil);
  DefineNative(FnProto, 'toString', @FunctionToString, 0, nil);

  ObjCtor := TJSObject(FGlobal.Get('Object'));
  DefineNative(ObjProto, 'toLocaleString', @ObjectToLocaleString, 0, nil);
  DefineNative(ObjCtor, 'keys', @ObjectKeys, 1, nil);
  DefineNative(ObjCtor, 'getOwnPropertyNames', @ObjectGetOwnPropertyNames, 1, nil);
  DefineNative(ObjCtor, 'getPrototypeOf', @ObjectGetPrototypeOf, 1, nil);
  DefineNative(ObjCtor, 'create', @ObjectCreate, 2, nil);
  DefineNative(ObjCtor, 'defineProperty', @ObjectDefineProperty, 3, nil);
  DefineNative(ObjCtor, 'defineProperties', @ObjectDefineProperties, 2, nil);
  DefineNative(ObjCtor, 'getOwnPropertyDescriptor',
    @ObjectGetOwnPropertyDescriptor, 2, nil);
  DefineNative(ObjCtor, 'preventExtensions', @ObjectPreventExtensions, 1, nil);
  DefineNative(ObjCtor, 'isExtensible', @ObjectIsExtensible, 1, nil);
  DefineNative(ObjCtor, 'seal', @ObjectSeal, 1, nil);
  DefineNative(ObjCtor, 'freeze', @ObjectFreeze, 1, nil);
  DefineNative(ObjCtor, 'isSealed', @ObjectIsSealed, 1, nil);
  DefineNative(ObjCtor, 'isFrozen', @ObjectIsFrozen, 1, nil);

  ArrayNames[0] := 'indexOf'; ArrayNames[1] := 'lastIndexOf';
  ArrayNames[2] := 'slice'; ArrayNames[3] := 'forEach';
  ArrayNames[4] := 'map'; ArrayNames[5] := 'filter';
  ArrayNames[6] := 'concat'; ArrayNames[7] := 'reverse';
  ArrayNames[8] := 'shift'; ArrayNames[9] := 'unshift';
  ArrayNames[10] := 'splice'; ArrayNames[11] := 'every';
  ArrayNames[12] := 'some'; ArrayNames[13] := 'reduce';
  ArrayNames[14] := 'reduceRight'; ArrayNames[15] := 'sort';
  ArrayNames[16] := 'toLocaleString';
  ArrayLengths[0] := 1;  // indexOf
  ArrayLengths[1] := 1;  // lastIndexOf
  ArrayLengths[2] := 2;  // slice
  ArrayLengths[3] := 1;  // forEach
  ArrayLengths[4] := 1;  // map
  ArrayLengths[5] := 1;  // filter
  ArrayLengths[6] := 1;  // concat
  ArrayLengths[7] := 0;  // reverse
  ArrayLengths[8] := 0;  // shift
  ArrayLengths[9] := 1;  // unshift
  ArrayLengths[10] := 2; // splice
  ArrayLengths[11] := 1; // every
  ArrayLengths[12] := 1; // some
  ArrayLengths[13] := 1; // reduce
  ArrayLengths[14] := 1; // reduceRight
  ArrayLengths[15] := 1; // sort
  ArrayLengths[16] := 0; // toLocaleString
  for I := 0 to 16 do
    DefineNative(ArrProto, ArrayNames[I], @ArrayCallback, ArrayLengths[I],
      Pointer(PtrInt(I)));

  EvalFn := FHeap.NewNativeFunction('eval', 1, @EvalFunction, nil);
  EvalFn.IsEval := True;
  DefineGlobal('eval', EvalFn);
  FnCtor := FHeap.NewNativeFunction('Function', 1, @FunctionConstructor, nil);
  FnCtor.IsConstructor := True;
  FnCtor.DefineDataProperty('prototype', FnProto, False, False, False);
  FnProto.DefineDataProperty('constructor', FnCtor, True, False, True);
  DefineGlobal('Function', FnCtor);
  DefineGlobal('encodeURIComponent', FHeap.NewNativeFunction('encodeURIComponent',
    1, @GlobalEncodeComponent, nil));
  DefineGlobal('encodeURI', FHeap.NewNativeFunction('encodeURI', 1,
    @GlobalEncodeURI, nil));
  DefineGlobal('decodeURIComponent', FHeap.NewNativeFunction('decodeURIComponent',
    1, @GlobalDecodeComponent, nil));
  DefineGlobal('decodeURI', FHeap.NewNativeFunction('decodeURI', 1,
    @GlobalDecodeURI, nil));
  DefineGlobal('escape', FHeap.NewNativeFunction('escape', 1, @GlobalEscape, nil));
  DefineGlobal('unescape', FHeap.NewNativeFunction('unescape', 1,
    @GlobalUnescape, nil));
  DefineGlobal('parseInt', FHeap.NewNativeFunction('parseInt', 2,
    @GlobalParseInt, nil));
  DefineGlobal('parseFloat', FHeap.NewNativeFunction('parseFloat', 1,
    @GlobalParseFloat, nil));
  DefineGlobal('isNaN', FHeap.NewNativeFunction('isNaN', 1, @GlobalIsNaN, nil));
  DefineGlobal('isFinite', FHeap.NewNativeFunction('isFinite', 1,
    @GlobalIsFinite, nil));
end;

// Floor/Ceil из RTL возвращают 32-битный Integer и ломаются на больших
// doubles; здесь результат остаётся Double и корректен для |x| > 2^31.
// EN: RTL Floor/Ceil return 32-bit Integer and break on large doubles;
// EN: here result stays Double and is correct for |x| > 2^31.
function ESFloor(const N: Double): Double;
var
  I: Int64;
begin
  if IsNaN(N) or IsInfinite(N) or (Abs(N) >= 9223372036854775808.0) then
    Exit(N);
  I := Trunc(N);
  if I > N then
    Dec(I);
  Result := I;
end;

function ESCeil(const N: Double): Double;
var
  I: Int64;
begin
  if IsNaN(N) or IsInfinite(N) or (Abs(N) >= 9223372036854775808.0) then
    Exit(N);
  I := Trunc(N);
  if I < N then
    Inc(I);
  Result := I;
end;

function TJSStdlib.SymbolFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Desc: UnicodeString;
begin
  if (AArgs = nil) or (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
    Desc := ''
  else
    Desc := AArgs.ValueAt(0).ToString;
  Result := FHeap.NewSymbol(Desc);
end;

function TJSStdlib.MathCallback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Op: TMathOp;
  A, B, R: Double;
  I: Integer;
  HasNaN: Boolean;
begin
  Op := TMathOp(PtrInt(AUserData));
  // ToNumber(undefined) = NaN: Math.floor()/ceil()/round() без аргумента
  // должны вернуть NaN, а не 0.
  // EN: ToNumber(undefined) = NaN: Math.floor()/ceil()/round() with no argument
  // EN: must return NaN, not 0.
  A := NaN;
  if AArgs.Count > 0 then
    A := AArgs.ValueAt(0).ToNumber;
  case Op of
    moAbs: R := Abs(A);
    moFloor:
      begin
        if IsNaN(A) or IsInfinite(A) then
          R := A
        else
        begin
          R := ESFloor(A);
          if IsNegativeZero(A) then
            R := NegativeZero;
        end;
      end;
    moCeil:
      begin
        if IsNaN(A) or IsInfinite(A) then
          R := A
        else
        begin
          R := ESCeil(A);
          if IsNegativeZero(A) or ((R = 0) and (A < 0)) then
            R := NegativeZero;
        end;
      end;
    moRound:
      begin
        if IsNaN(A) or IsInfinite(A) then
          R := A
        else
        begin
          if A = Int(A) then
            R := A
          else if (A > 0) and (A < 0.5) then
            R := 0
          else if (A < 0) and (A >= -0.5) then
            R := NegativeZero
          else
            R := ESFloor(A + 0.5);
          if (R = 0) and ((A < 0) or IsNegativeZero(A)) then
            R := NegativeZero;
        end;
      end;
    moSqrt: R := Sqrt(A);
    moPow:
      begin
        B := NaN;
        if AArgs.Count > 1 then
          B := AArgs.ValueAt(1).ToNumber;
        R := Power(A, B);
      end;
    moMax, moMin:
      begin
        if Op = moMax then
          R := -Infinity
        else
          R := Infinity;
        HasNaN := False;
        for I := 0 to AArgs.Count - 1 do
        begin
          B := AArgs.ValueAt(I).ToNumber;
          if IsNaN(B) then
            HasNaN := True
          else if Op = moMax then
          begin
            if B > R then R := B;
          end
          else if B < R then
            R := B;
        end;
        if HasNaN then
          R := NaN;
      end;
    moExp: R := Exp(A);
    moLog: R := Ln(A);
    moSin: R := Sin(A);
    moCos: R := Cos(A);
    moTan: R := Tan(A);
    moAsin: R := ArcSin(A);
    moAcos: R := ArcCos(A);
    moAtan: R := ArcTan(A);
    moAtan2:
      begin
        B := NaN;
        if AArgs.Count > 1 then
          B := AArgs.ValueAt(1).ToNumber;
        R := ArcTan2(A, B);
      end;
    moRandom:
      begin
        FSeed := FSeed * 1103515245 + 12345;
        R := (FSeed shr 16) / 65536.0;
      end;
  else
    R := NaN;
  end;
  Result := FHeap.NewNumber(R);
end;

function TJSStdlib.StringCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TStringOp;
  S, Sub, Sep, Res, Match, SearchText: UnicodeString;
  I, J, StartPos, EndPos, Len, MS, ME, LastEnd, GS, GE, Idx: Integer;
  Count, Limit: Int64;
  Arr, Temp: TJSArray;
  R: TJSRegExp;
  SearchVal, ReplVal: TJSValue;
  N, D: Double;
  IsRe, LastEmpty: Boolean;
begin
  Op := TStringOp(PtrInt(AUserData));
  // Все String.prototype-методы требуют ObjectCoercible(this).
// EN: All String.prototype methods require ObjectCoercible(this).
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: String method called on null or undefined',
      nil, 0, 0);
  if Op in [soToString, soValueOf] then
    S := ThisStringValue(AThis)
  else
    S := AThis.ToString;
  case Op of
    soCharAt:
      begin
        I := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if (I < 0) or (I >= Length(S)) then
          Result := FHeap.NewString('')
        else
          Result := FHeap.NewString(Copy(S, I + 1, 1));
      end;
    soCharCodeAt:
      begin
        I := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if (I < 0) or (I >= Length(S)) then
          Result := FHeap.NewNumber(NaN)
        else
          Result := FHeap.NewNumber(Ord(S[I + 1]));
      end;
    soIndexOf:
      begin
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        StartPos := 0;
        if AArgs.Count > 1 then
          StartPos := ToIntInRange(AArgs.ValueAt(1), 0, Length(S));
        if StartPos < 0 then StartPos := 0;
        Result := FHeap.NewNumber(StrIndexOf(S, Sub, StartPos));
      end;
    soLastIndexOf:
      begin
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        StartPos := Length(S);
        if AArgs.Count > 1 then
        begin
          N := AArgs.ValueAt(1).ToNumber;
          if not IsNaN(N) then
            StartPos := ToIntInRange(AArgs.ValueAt(1), 0, Length(S));
        end;
        Result := FHeap.NewNumber(StrLastIndexOf(S, Sub, StartPos));
      end;
    soSubstring:
      begin
        StartPos := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined), 0,
          Length(S));
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          EndPos := ToIntInRange(AArgs.ValueAt(1), 0, Length(S))
        else
          EndPos := Length(S);
        if StartPos < 0 then StartPos := 0;
        if EndPos < 0 then EndPos := 0;
        if StartPos > Length(S) then StartPos := Length(S);
        if EndPos > Length(S) then EndPos := Length(S);
        if StartPos > EndPos then
        begin
          I := StartPos; StartPos := EndPos; EndPos := I;
        end;
        Result := FHeap.NewString(Copy(S, StartPos + 1, EndPos - StartPos));
      end;
    soSubstr:
      begin
        StartPos := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)), Length(S));
        if StartPos < 0 then StartPos := Length(S) + StartPos;
        if StartPos < 0 then StartPos := 0;
        if StartPos > Length(S) then StartPos := Length(S);
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          Len := ToIntInRange(AArgs.ValueAt(1), 0, Length(S))
        else
          Len := Length(S) - StartPos;
        if Len < 0 then Len := 0;
        if StartPos + Len > Length(S) then Len := Length(S) - StartPos;
        Result := FHeap.NewString(Copy(S, StartPos + 1, Len));
      end;
    soSlice:
      begin
        StartPos := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)), Length(S));
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          EndPos := ToIntInRange(AArgs.ValueAt(1), -Int64(Length(S)), Length(S))
        else
          EndPos := Length(S);
        if StartPos < 0 then StartPos := Length(S) + StartPos;
        if EndPos < 0 then EndPos := Length(S) + EndPos;
        if StartPos < 0 then StartPos := 0;
        if EndPos < 0 then EndPos := 0;
        if StartPos > Length(S) then StartPos := Length(S);
        if EndPos > Length(S) then EndPos := Length(S);
        if EndPos < StartPos then EndPos := StartPos;
        Result := FHeap.NewString(Copy(S, StartPos + 1, EndPos - StartPos));
      end;
    soToUpperCase, soToLocaleUpperCase:
      Result := FHeap.NewString(StrUpper(S));
    soToLowerCase, soToLocaleLowerCase:
      Result := FHeap.NewString(StrLower(S));
    soTrim:
      Result := FHeap.NewString(JSTrim(S));
    soConcat:
      begin
        Res := S;
        for I := 0 to AArgs.Count - 1 do
          Res := Res + AArgs.ValueAt(I).ToString;
        Result := FHeap.NewString(Res);
      end;
    soSplit:
      begin
        Arr := FHeap.NewArray(FHeap.ArrayPrototype);
        if (AArgs.Count > 0) and (AArgs.ValueAt(0) is TJSRegExp) then
        begin
          R := TJSRegExp(AArgs.ValueAt(0));
          if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          begin
            N := AArgs.ValueAt(1).ToNumber;
            if IsNaN(N) or IsInfinite(N) or (N = 0) then
              Limit := 0
            else
            begin
              D := Int(N);
              D := D - Floor(D / 4294967296.0) * 4294967296.0;
              if D < 0 then
                D := D + 4294967296.0;
              Limit := Int64(Trunc(D));
            end;
          end
          else
            Limit := 4294967295;
          Count := 0;
          StartPos := 0;
          LastEnd := 0;
          LastEmpty := False;
          while (Count < Limit) and R.ExecAt(S, StartPos, MS, ME) do
          begin
            // Пустое совпадение в текущей позиции не создаёт пустой префикс;
            // пустой regexp должен резать строку посимвольно.
            // EN: Empty match at current position does not create empty prefix;
            // EN: empty regexp must split string character by character.
            if (ME <> MS) or (MS > LastEnd) then
            begin
              AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, LastEnd + 1,
                MS - LastEnd)));
              Inc(Count);
            end;
            for I := 1 to R.GroupCount do
            begin
              if Count >= Limit then Break;
              GS := R.GroupStart(I);
              GE := R.GroupEnd(I);
              if GS < 0 then
                AddArrayResult(Arr, Count, FHeap.Undefined)
              else
                AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, GS + 1, GE - GS)));
              Inc(Count);
            end;
            LastEnd := ME;
            LastEmpty := ME = MS;
            if ME = MS then StartPos := ME + 1 else StartPos := ME;
            if StartPos > Length(S) then Break;
          end;
          if (Count < Limit) and
            not (LastEmpty and (LastEnd >= Length(S))) then
            AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, LastEnd + 1,
              Length(S) - LastEnd)));
          Exit(Arr);
        end;
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
        begin
          AddArrayResult(Arr, 0, FHeap.NewString(S));
          Exit(Arr);
        end;
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
        begin
          N := AArgs.ValueAt(1).ToNumber;
          if IsNaN(N) or IsInfinite(N) or (N = 0) then
            Limit := 0
          else
          begin
            D := Int(N);
            D := D - Floor(D / 4294967296.0) * 4294967296.0;
            if D < 0 then
              D := D + 4294967296.0;
            Limit := Int64(Trunc(D));
          end;
        end
        else
          Limit := 4294967295;
        // ES5: ToUint32(limit) вычисляется до ToString(separator).
// EN: ES5: ToUint32(limit) is computed before ToString(separator).
        Sep := AArgs.ValueAt(0).ToString;
        if Limit = 0 then
          Exit(Arr);
        if Sep = '' then
        begin
          Count := 0;
          for I := 1 to Length(S) do
          begin
            if Count >= Limit then Break;
            AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, I, 1)));
            Inc(Count);
          end;
          Exit(Arr);
        end;
        Count := 0;
        StartPos := 0;
        while (Count < Limit) and (StartPos <= Length(S)) do
        begin
          I := StrIndexOf(S, Sep, StartPos);
          if I < 0 then Break;
          AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, StartPos + 1,
            I - StartPos)));
          Inc(Count);
          StartPos := I + Length(Sep);
        end;
        if Count < Limit then
          AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, StartPos + 1,
            Length(S) - StartPos)));
        Result := Arr;
      end;
    soToString, soValueOf:
      Result := FHeap.NewString(S);
    soLocaleCompare:
      begin
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        I := UnicodeCompareText(S, Sub);
        if I < 0 then Result := FHeap.NewNumber(-1)
        else if I > 0 then Result := FHeap.NewNumber(1)
        else Result := FHeap.NewNumber(0);
      end;
    soMatch:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        if SearchVal is TJSRegExp then
          R := TJSRegExp(SearchVal)
        else
        begin
          if SearchVal.IsUndefined then
            SearchText := ''
          else
            SearchText := SearchVal.ToString;
          R := CreateRegExp(FHeap, SearchText, '');
          FHeap.Register(R);
        end;
        if R.Global then
        begin
          Arr := FHeap.NewArray(FHeap.ArrayPrototype);
          Count := 0;
          StartPos := 0;
          while R.ExecAt(S, StartPos, MS, ME) do
          begin
            AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, MS + 1, ME - MS)));
            Inc(Count);
            if ME = MS then StartPos := ME + 1 else StartPos := ME;
            if StartPos > Length(S) then Break;
          end;
          if Count = 0 then Result := FHeap.Null else Result := Arr;
        end
        else
        begin
          R.LastIndex := 0;
          Temp := RegExpExecArray(FHeap, R, S, MS, ME);
          if Temp = nil then Result := FHeap.Null else Result := Temp;
        end;
      end;
    soSearch:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        if SearchVal is TJSRegExp then
          R := TJSRegExp(SearchVal)
        else
        begin
          if SearchVal.IsUndefined then
            SearchText := ''
          else
            SearchText := SearchVal.ToString;
          R := CreateRegExp(FHeap, SearchText, '');
          FHeap.Register(R);
        end;
        if R.ExecAt(S, 0, MS, ME) then
          Result := FHeap.NewNumber(MS)
        else
          Result := FHeap.NewNumber(-1);
      end;
    soReplace:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        ReplVal := ArgAt(AArgs, 1, FHeap.Undefined);
        IsRe := SearchVal is TJSRegExp;
        if IsRe then
          R := TJSRegExp(SearchVal)
        else
        begin
          SearchText := SearchVal.ToString;
          R := CreateRegExp(FHeap, SearchText, '');
          FHeap.Register(R);
        end;
        if IsRe then
        begin
          if R.Global then
          begin
            Res := '';
            StartPos := 0;
            LastEnd := 0;
            while R.ExecAt(S, StartPos, MS, ME) do
            begin
              Res := Res + Copy(S, LastEnd + 1, MS - LastEnd);
              Match := Copy(S, MS + 1, ME - MS);
              Res := Res + MakeReplacement(ReplVal, S, Match, R, MS, ME);
              LastEnd := ME;
              if ME = MS then StartPos := ME + 1 else StartPos := ME;
              if StartPos > Length(S) then Break;
            end;
            Res := Res + Copy(S, LastEnd + 1, MaxInt);
          end
          else if R.ExecAt(S, 0, MS, ME) then
          begin
            Match := Copy(S, MS + 1, ME - MS);
            Res := Copy(S, 1, MS) + MakeReplacement(ReplVal, S, Match, R, MS, ME) +
              Copy(S, ME + 1, MaxInt);
          end
          else
            Res := S;
        end
        else
        begin
          SearchText := SearchVal.ToString;
          Idx := StrIndexOf(S, SearchText, 0);
          if Idx >= 0 then
            Res := Copy(S, 1, Idx) + MakeReplacement(ReplVal, S, SearchText, nil,
              Idx, Idx + Length(SearchText)) +
              Copy(S, Idx + Length(SearchText) + 1, MaxInt)
          else
            Res := S;
        end;
        Result := FHeap.NewString(Res);
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

function TJSStdlib.StringConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
begin
  if AArgs.Count = 0 then
    S := ''
  else
    S := AArgs.ValueAt(0).ToString;
  if FHeap.NativeConstructing then
    Result := FHeap.NewStringObject(S)
  else
    Result := FHeap.NewString(S);
end;

function TJSStdlib.StringFromCharCode(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  S: UnicodeString;
begin
  S := '';
  for I := 0 to AArgs.Count - 1 do
    S := S + WideChar(Trunc(AArgs.ValueAt(I).ToNumber) and $FFFF);
  Result := FHeap.NewString(S);
end;

function TJSStdlib.NumberCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TNumberOp;
  N, D: Double;
  Radix, Digits, E, FracDigits: Integer;
  FS: TFormatSettings;
  SA: AnsiString;
begin
  Op := TNumberOp(PtrInt(AUserData));
  N := ThisNumberValue(AThis);
  case Op of
    noToString:
      begin
        Radix := 10;
        if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) then
          Radix := Integer(ToIntValue(AArgs.ValueAt(0)));
        Result := FHeap.NewString(NumberToRadix(N, Radix));
      end;
    noValueOf:
      Result := FHeap.NewNumber(N);
    noToLocaleString:
      begin
        if IsNaN(N) or IsInfinite(N) then
          Result := FHeap.NewString(JSNumberToString(N))
        else
        begin
          FS := DefaultFormatSettings;
          Result := FHeap.NewString(UnicodeString(FormatFloat(
            '#,##0.###############', N, FS)));
        end;
      end;
    noToFixed:
      begin
        Digits := 0;
        if AArgs.Count > 0 then
          Digits := Integer(ToIntValue(AArgs.ValueAt(0)));
        if (Digits < 0) or (Digits > 20) then
          raise EJSThrow.Create('RangeError: invalid digits', nil, 0, 0);
        if IsNaN(N) or IsInfinite(N) or (Abs(N) >= 1.0e21) then
        begin
          Result := FHeap.NewString(JSNumberToString(N));
          Exit;
        end;
        Result := FHeap.NewString(ExactToFixed(N, Digits));
      end;
    noToExponential:
      begin
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
          Digits := -1
        else
          Digits := Integer(ToIntValue(AArgs.ValueAt(0)));
        if (Digits < -1) or (Digits > 20) then
          raise EJSThrow.Create('RangeError: invalid digits', nil, 0, 0);
        if IsNaN(N) or IsInfinite(N) then
          Exit(FHeap.NewString(JSNumberToString(N)));
        FS := DefaultFormatSettings;
        FS.DecimalSeparator := '.';
        FS.ThousandSeparator := #0;
        if Digits < 0 then
          Result := FHeap.NewString(DecimalToExponential(JSNumberToString(N)))
        else
        begin
          if Digits > 0 then
            SA := FormatFloat('0.' + StringOfChar('0', Digits) + 'E+0', N, FS)
          else
            SA := FormatFloat('0E+0', N, FS);
          Result := FHeap.NewString(UnicodeString(NormalizeExponent(SA)));
        end;
      end;
    noToPrecision:
      begin
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
          Exit(FHeap.NewString(JSNumberToString(N)));
        Digits := Integer(ToIntValue(AArgs.ValueAt(0)));
        if (Digits < 1) or (Digits > 21) then
          raise EJSThrow.Create('RangeError: invalid precision', nil, 0, 0);
        if IsNaN(N) or IsInfinite(N) then
          Exit(FHeap.NewString(JSNumberToString(N)));
        if N = 0 then
        begin
          if Digits = 1 then
            Exit(FHeap.NewString('0'));
          Exit(FHeap.NewString('0.' + StringOfChar('0', Digits - 1)));
        end;
        FS := DefaultFormatSettings;
        FS.DecimalSeparator := '.';
        FS.ThousandSeparator := #0;
        E := Floor(Log10(Abs(N)));
        if Abs(N) < Power(10, E) then
          Dec(E)
        else if Abs(N) >= Power(10, E + 1) then
          Inc(E);
        if (E < -6) or (E >= Digits) then
        begin
          SA := FormatFloat('0.' + StringOfChar('0', Digits - 1) + 'E+0', N, FS);
          Result := FHeap.NewString(UnicodeString(NormalizeExponent(SA)));
        end
        else
        begin
          FracDigits := Digits - (E + 1);
          if FracDigits < 0 then
            FracDigits := 0;
          SA := ExactToFixed(N, FracDigits);
          // Округление могло увеличить экспоненту (999.9 -> 1000).
// EN: Rounding may have increased exponent (999.9 -> 1000).
          if Abs(StrToFloat(UTF8Encode(SA), FS)) >= Power(10, Digits) then
          begin
            Inc(E);
            SA := FormatFloat('0.' + StringOfChar('0', Digits - 1) + 'E+0', N,
              FS);
            Result := FHeap.NewString(UnicodeString(NormalizeExponent(SA)));
          end
          else
            Result := FHeap.NewString(UnicodeString(SA));
        end;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

function TJSStdlib.NumberConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  N: Double;
begin
  if AArgs.Count = 0 then
    N := 0
  else
    N := AArgs.ValueAt(0).ToNumber;
  if FHeap.NativeConstructing then
    Result := FHeap.NewNumberObject(N)
  else
    Result := FHeap.NewNumber(N);
end;

function TJSStdlib.BooleanCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  B: Boolean;
begin
  B := ThisBooleanValue(AThis);
  if PtrInt(AUserData) = 1 then
    Result := FHeap.NewBoolean(B)
  else if B then
    Result := FHeap.NewString('true')
  else
    Result := FHeap.NewString('false');
end;

function TJSStdlib.BooleanConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  B: Boolean;
begin
  if AArgs.Count = 0 then
    B := False
  else
    B := AArgs.ValueAt(0).ToBoolean;
  if FHeap.NativeConstructing then
    Result := FHeap.NewBooleanObject(B)
  else
    Result := FHeap.NewBoolean(B);
end;

// Function.prototype.call: thisArg + остальные аргументы; вызов идёт через
// FVM, поэтому script-функции получают нормальный кадр.
// EN: Function.prototype.call: thisArg + remaining args; call goes through
// EN: FVM so script functions get a normal frame.
function TJSStdlib.FunctionCall(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Fn: TJSFunction;
  ThisVal: TJSValue;
  CallArgs: TJSValueList;
  I: Integer;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create('TypeError: Function.prototype.call on non-function', nil, 0, 0);
  Fn := TJSFunction(AThis);
  if AArgs.Count > 0 then ThisVal := AArgs.ValueAt(0) else ThisVal := FHeap.Undefined;
  CallArgs := TJSValueList.Create;
  try
    for I := 1 to AArgs.Count - 1 do
      CallArgs.AddValue(AArgs.ValueAt(I));
    Result := FVM.CallScript(Fn, ThisVal, CallArgs);
  finally
    CallArgs.Free;
  end;
end;

// Function.prototype.apply: второй аргумент — массивоподобный объект;
// элементы копируются в TJSValueList.
// EN: Function.prototype.apply: second arg is array-like object;
// EN: elements are copied into TJSValueList.
function TJSStdlib.FunctionApply(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Fn: TJSFunction;
  ThisVal, ArrayValue, V: TJSValue;
  CallArgs: TJSValueList;
  I, Len: Int64;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create('TypeError: Function.prototype.apply on non-function', nil, 0, 0);
  Fn := TJSFunction(AThis);
  if AArgs.Count > 0 then ThisVal := AArgs.ValueAt(0) else ThisVal := FHeap.Undefined;
  CallArgs := TJSValueList.Create;
  try
    if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) and
      (not AArgs.ValueAt(1).IsNull) then
    begin
      ArrayValue := AArgs.ValueAt(1);
      Len := 0;
      if ArrayValue.IsObject then
        Len := ArrayLikeLength(TJSObject(ArrayValue));
      for I := 0 to Len - 1 do
      begin
        if ArrayValue.IsObject then
          V := TJSObject(ArrayValue).Get(IntToStr(I))
        else
          V := FHeap.Undefined;
        CallArgs.AddValue(V);
      end;
    end;
    Result := FVM.CallScript(Fn, ThisVal, CallArgs);
  finally
    CallArgs.Free;
  end;
end;

// bind создаёт TJSFunction(jfkBound) с Target/BoundThis/BoundArgs; отдельного
// внешнего TBoundFunction больше нет.
// EN: bind creates TJSFunction(jfkBound) with Target/BoundThis/BoundArgs;
// EN: there is no separate external TBoundFunction anymore.
function TJSStdlib.FunctionBind(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  BoundArgs: TJSValueList;
  Fn: TJSFunction;
  I: Integer;
  BoundThis: TJSValue;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create('TypeError: Function.prototype.bind on non-function', nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    BoundThis := AArgs.ValueAt(0)
  else
    BoundThis := FHeap.Undefined;
  BoundArgs := TJSValueList.Create;
  try
    if AArgs <> nil then
      for I := 1 to AArgs.Count - 1 do
        BoundArgs.AddValue(AArgs.ValueAt(I));
    Fn := TJSFunction.CreateBound(FHeap, TJSFunction(AThis), BoundThis,
      BoundArgs);
  finally
    BoundArgs.Free;
  end;
  // ES5 15.3.4.5 шаг 20: у bound-функции caller/arguments — poison accessor-ы.
// EN: ES5 15.3.4.5 step 20: bound function has poison accessors for caller/arguments.
  Fn.DefineAccessorProperty('caller',
    FHeap.NewNativeFunction('', 0, @RestrictedFunctionProperty, nil),
    FHeap.NewNativeFunction('', 0, @RestrictedFunctionProperty, nil),
    False, False);
  Fn.DefineAccessorProperty('arguments',
    FHeap.NewNativeFunction('', 0, @RestrictedFunctionProperty, nil),
    FHeap.NewNativeFunction('', 0, @RestrictedFunctionProperty, nil),
    False, False);
  Fn.Host := FVM;
  FHeap.Register(Fn);
  Result := Fn;
end;

// Thrower для caller/arguments bound-функции.
// EN: Thrower for bound-function caller/arguments.
function TJSStdlib.RestrictedFunctionProperty(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  raise EJSThrow.Create('TypeError: restricted function property', nil, 0, 0);
end;

// ToObject для Object.*: null/undefined дают TypeError, примитивы оборачиваются.
// EN: ToObject for Object.*: null/undefined throw TypeError, primitives are wrapped.
function TJSStdlib.ToObjectValue(const AValue: TJSValue): TJSObject;
begin
  if AValue.IsObject then
    Exit(TJSObject(AValue));
  if AValue.IsString then
    Exit(FHeap.NewStringObject(AValue.StringValue));
  if AValue.IsNumber then
    Exit(FHeap.NewNumberObject(AValue.NumberValue));
  if AValue.IsBoolean then
    Exit(FHeap.NewBooleanObject(AValue.BoolValue));
  raise EJSThrow.Create('TypeError: cannot convert null or undefined to object',
    nil, 0, 0);
end;

function TJSStdlib.ObjectKeys(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Arr: TJSArray;
  I, Count: Integer;
  P: TJSProperty;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  Count := 0;
  for I := 0 to Obj.Properties.Count - 1 do
  begin
    P := Obj.Properties.PropAt(I);
    if P.Enumerable and (not JSIsSymbolKey(P.Name)) then
    begin
      AddArrayResult(Arr, Count, FHeap.NewString(P.Name));
      Inc(Count);
    end;
  end;
  Result := Arr;
end;

function TJSStdlib.ObjectToLocaleString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  M: TJSValue;
  Args: TJSValueList;
begin
  Obj := ToObjectValue(AThis);
  M := Obj.Get('toString');
  if not (M is TJSFunction) then
    raise EJSThrow.Create('TypeError: toString is not callable', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    Result := FVM.CallScript(TJSFunction(M), Obj, Args);
  finally
    Args.Free;
  end;
end;

function TJSStdlib.ObjectGetOwnPropertyNames(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Arr: TJSArray;
  I: Integer;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  for I := 0 to Obj.Properties.Count - 1 do
  begin
    // length у String-обёртки экзотическое и должно идти последним.
// EN: length of String wrapper is exotic and must go last.
    if (Obj is TJSStringObject) and
      (Obj.Properties.PropAt(I).Name = 'length') then
      Continue;
    if JSIsSymbolKey(Obj.Properties.PropAt(I).Name) then
      Continue;
    AddArrayResult(Arr, Arr.LengthValue,
      FHeap.NewString(Obj.Properties.PropAt(I).Name));
  end;
  if Obj is TJSArray then
    AddArrayResult(Arr, Arr.LengthValue, FHeap.NewString('length'))
  else if Obj is TJSStringObject then
    AddArrayResult(Arr, Arr.LengthValue, FHeap.NewString('length'));
  Result := Arr;
end;

function TJSStdlib.ObjectGetPrototypeOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  if Obj.VisiblePrototype = nil then
    Result := FHeap.Null
  else
    Result := Obj.VisiblePrototype;
end;

function TJSStdlib.ObjectCreate(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Proto: TJSObject;
  Obj: TJSObject;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject and
    not AArgs.ValueAt(0).IsNull) then
    raise EJSThrow.Create('TypeError: invalid prototype', nil, 0, 0);
  if AArgs.ValueAt(0).IsNull then
    Proto := nil
  else
    Proto := TJSObject(AArgs.ValueAt(0));
  Obj := FHeap.NewObject(Proto);
  if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
  begin
    if not AArgs.ValueAt(1).IsObject then
      raise EJSThrow.Create('TypeError: properties must be an object', nil, 0, 0);
    DefinePropertiesFromObject(Obj, TJSObject(AArgs.ValueAt(1)));
  end;
  Result := Obj;
end;

function TJSStdlib.ObjectDefineProperty(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Name: UnicodeString;
  Desc: TJSObject;
begin
  if (AArgs.Count < 3) or (not AArgs.ValueAt(0).IsObject) or
    (not AArgs.ValueAt(2).IsObject) then
    raise EJSThrow.Create('TypeError: invalid arguments to defineProperty', nil, 0, 0);
  Obj := TJSObject(AArgs.ValueAt(0));
  Name := AArgs.ValueAt(1).PropertyKey;
  Desc := TJSObject(AArgs.ValueAt(2));
  DefineOneProperty(Obj, Name, Desc);
  Result := Obj;
end;

function ExpandReplacement(const Tmpl, S, Match: UnicodeString; R: TJSRegExp;
  MStart, MEnd: Integer): UnicodeString;
var
  I, J, GS, GE: Integer;
  C: WideChar;
begin
  Result := '';
  I := 1;
  while I <= Length(Tmpl) do
  begin
    C := Tmpl[I];
    if C <> '$' then
    begin
      Result := Result + C;
      Inc(I);
      Continue;
    end;
    Inc(I);
    if I > Length(Tmpl) then
    begin
      Result := Result + '$';
      Break;
    end;
    C := Tmpl[I];
    case C of
      '$': begin Result := Result + '$'; Inc(I); end;
      '&': begin Result := Result + Match; Inc(I); end;
      '`': begin Result := Result + Copy(S, 1, MStart); Inc(I); end;
      '''': begin Result := Result + Copy(S, MEnd + 1, MaxInt); Inc(I); end;
      '0'..'9':
        begin
          J := Ord(C) - Ord('0');
          Inc(I);
          if (I <= Length(Tmpl)) and (Tmpl[I] >= '0') and (Tmpl[I] <= '9') then
          begin
            if (R <> nil) and (J * 10 + (Ord(Tmpl[I]) - Ord('0')) <= R.GroupCount) then
            begin
              J := J * 10 + (Ord(Tmpl[I]) - Ord('0'));
              Inc(I);
            end;
          end;
          if (R <> nil) and (J > 0) and (J <= R.GroupCount) then
          begin
            GS := R.GroupStart(J);
            GE := R.GroupEnd(J);
            if GS >= 0 then
              Result := Result + Copy(S, GS + 1, GE - GS);
          end
          else
            Result := Result + '$' + UnicodeString(IntToStr(J));
        end;
    else
      Result := Result + C;
      Inc(I);
    end;
  end;
end;

function TJSStdlib.MakeReplacement(const AReplacement: TJSValue;
  const S, Match: UnicodeString; R: TJSRegExp; MStart, MEnd: Integer): UnicodeString;
var
  Args: TJSValueList;
  I, GS, GE: Integer;
begin
  if AReplacement is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(FHeap.NewString(Match));
      if R <> nil then
        for I := 1 to R.GroupCount do
        begin
          GS := R.GroupStart(I);
          GE := R.GroupEnd(I);
          if GS < 0 then
            Args.AddValue(FHeap.Undefined)
          else
            Args.AddValue(FHeap.NewString(Copy(S, GS + 1, GE - GS)));
        end;
      Args.AddValue(FHeap.NewNumber(MStart));
      Args.AddValue(FHeap.NewString(S));
      Result := FVM.CallScript(TJSFunction(AReplacement), FHeap.Undefined,
        Args).ToString;
    finally
      Args.Free;
    end;
  end
  else
    Result := ExpandReplacement(AReplacement.ToString, S, Match, R, MStart, MEnd);
end;


function HexVal(C: WideChar; out V: Integer): Boolean;
begin
  if (C >= '0') and (C <= '9') then begin V := Ord(C) - Ord('0'); Exit(True); end;
  if (C >= 'a') and (C <= 'f') then begin V := Ord(C) - Ord('a') + 10; Exit(True); end;
  if (C >= 'A') and (C <= 'F') then begin V := Ord(C) - Ord('A') + 10; Exit(True); end;
  V := 0;
  Result := False;
end;

function IsUnreserved(B: Byte): Boolean;
begin
  Result := ((B >= Ord('a')) and (B <= Ord('z'))) or
    ((B >= Ord('A')) and (B <= Ord('Z'))) or
    ((B >= Ord('0')) and (B <= Ord('9'))) or
    (B = Ord('-')) or (B = Ord('_')) or (B = Ord('.')) or (B = Ord('!')) or
    (B = Ord('~')) or (B = Ord('*')) or (B = Ord('''')) or (B = Ord('(')) or
    (B = Ord(')'));
end;

function IsURIReserved(B: Byte): Boolean;
begin
  Result := (B = Ord(';')) or (B = Ord('/')) or (B = Ord('?')) or
    (B = Ord(':')) or (B = Ord('@')) or (B = Ord('&')) or (B = Ord('=')) or
    (B = Ord('+')) or (B = Ord('$')) or (B = Ord(',')) or (B = Ord('#'));
end;

function PercentEncode(const S: UnicodeString; AComponent: Boolean): UnicodeString;
var
  U: UTF8String;
  I: Integer;
  B: Byte;
begin
  U := UTF8Encode(S);
  Result := '';
  for I := 1 to Length(U) do
  begin
    B := Ord(U[I]);
    if IsUnreserved(B) or ((not AComponent) and IsURIReserved(B)) then
      Result := Result + WideChar(B)
    else
      Result := Result + '%' + UnicodeString(IntToHex(B, 2));
  end;
end;

function PercentDecode(const S: UnicodeString): UnicodeString;
var
  Bytes: AnsiString;
  I, H1, H2: Integer;
  C: WideChar;
begin
  Bytes := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if (C = '%') and (I + 2 <= Length(S)) and
      HexVal(S[I + 1], H1) and HexVal(S[I + 2], H2) then
    begin
      Bytes := Bytes + AnsiChar(Byte(H1 * 16 + H2));
      Inc(I, 3);
    end
    else
    begin
      Bytes := Bytes + UTF8Encode(C);
      Inc(I);
    end;
  end;
  Result := UTF8Decode(Bytes);
end;

function EscapeString(const S: UnicodeString): UnicodeString;
var
  I, Code: Integer;
  C: WideChar;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    Code := Ord(C);
    if ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or
      ((C >= '0') and (C <= '9')) or (C = '@') or (C = '*') or (C = '_') or
      (C = '+') or (C = '-') or (C = '.') or (C = '/') then
      Result := Result + C
    else if Code <= 255 then
      Result := Result + '%' + UnicodeString(IntToHex(Code, 2))
    else
      Result := Result + '%u' + UnicodeString(IntToHex(Code, 4));
  end;
end;

function UnescapeString(const S: UnicodeString): UnicodeString;
var
  I, Code, H: Integer;
  C: WideChar;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if (C = '%') and (I + 5 <= Length(S)) and (S[I + 1] = 'u') then
    begin
      Code := 0;
      H := 0;
      if HexVal(S[I + 2], Code) and HexVal(S[I + 3], H) then
      begin
        Code := Code * 16 + H;
        if HexVal(S[I + 4], H) then
        begin
          Code := Code * 16 + H;
          if HexVal(S[I + 5], H) then
          begin
            Code := Code * 16 + H;
            Result := Result + WideChar(Code);
            Inc(I, 6);
            Continue;
          end;
        end;
      end;
    end;
    if (C = '%') and (I + 2 <= Length(S)) and
      HexVal(S[I + 1], Code) and HexVal(S[I + 2], H) then
    begin
      Result := Result + WideChar(Code * 16 + H);
      Inc(I, 3);
      Continue;
    end;
    Result := Result + C;
    Inc(I);
  end;
end;

function SameValueJS(A, B: TJSValue): Boolean;
begin
  if A = nil then
    Exit(B = nil);
  if B = nil then
    Exit(False);
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    jvkUndefined, jvkNull:
      Result := True;
    jvkBoolean:
      Result := A.BoolValue = B.BoolValue;
    jvkNumber:
      begin
        if IsNaN(A.NumberValue) or IsNaN(B.NumberValue) then
          Result := IsNaN(A.NumberValue) and IsNaN(B.NumberValue)
        else if (A.NumberValue = 0) and (B.NumberValue = 0) then
          Result := IsNegativeZero(A.NumberValue) = IsNegativeZero(B.NumberValue)
        else
          Result := A.NumberValue = B.NumberValue;
      end;
    jvkString:
      Result := A.StringValue = B.StringValue;
    jvkSymbol:
      Result := A.StringValue = B.StringValue;
    jvkObject:
      Result := A = B;
  else
    Result := False;
  end;
end;

procedure DefineTypeError(const AMessage: AnsiString);
begin
  raise EJSThrow.Create('TypeError: ' + AMessage, nil, 0, 0);
end;

// ES5 [[DefineOwnProperty]] для JS-дескрипторов. Для существующего свойства
// отсутствующие в дескрипторе поля сохраняются; non-configurable проверки
// выполняются до любых изменений. Exotic Array/arguments сюда не входят.
// EN: ES5 [[DefineOwnProperty]] for JS descriptors. For existing property missing
// EN: descriptor fields are preserved; non-configurable checks run before any changes.
// EN: Exotic Array/arguments are not handled here.
procedure TJSStdlib.DefineOneProperty(AObject: TJSObject;
  const AName: UnicodeString; ADesc: TJSObject);
var
  HasValue, HasWritable, HasGet, HasSet, HasEnumerable, HasConfigurable: Boolean;
  IsData, IsAccessor, IsGeneric, IsArrIndex: Boolean;
  V, G, S, PG, PS: TJSValue;
  W, E, C: Boolean;
  P: TJSProperty;
  ArrIndex: Int64;

  // После определения индекса массива длина растёт до index+1.
// EN: After defining an array index, length grows to index+1.
  procedure SyncArrayLength;
  begin
    if IsArrIndex and (ArrIndex >= TJSArray(AObject).LengthValue) then
      TJSArray(AObject).SetLengthValue(FHeap.NewNumber(ArrIndex + 1));
  end;

begin
  HasValue := ADesc.HasProperty('value');
  HasWritable := ADesc.HasProperty('writable');
  HasGet := ADesc.HasProperty('get');
  HasSet := ADesc.HasProperty('set');
  HasEnumerable := ADesc.HasProperty('enumerable');
  HasConfigurable := ADesc.HasProperty('configurable');

  if (HasValue or HasWritable) and (HasGet or HasSet) then
    DefineTypeError('invalid property descriptor (data and accessor fields)');
  IsData := HasValue or HasWritable;
  IsAccessor := HasGet or HasSet;
  IsGeneric := (not IsData) and (not IsAccessor);

  V := FHeap.Undefined;
  G := FHeap.Undefined;
  S := FHeap.Undefined;
  W := False;
  E := False;
  C := False;
  if HasValue then
    V := ADesc.Get('value');
  if HasWritable then
    W := ADesc.Get('writable').ToBoolean;
  if HasGet then
  begin
    G := ADesc.Get('get');
    if (not G.IsUndefined) and (not (G is TJSFunction)) then
      DefineTypeError('getter must be a function');
  end;
  if HasSet then
  begin
    S := ADesc.Get('set');
    if (not S.IsUndefined) and (not (S is TJSFunction)) then
      DefineTypeError('setter must be a function');
  end;
  if HasEnumerable then
    E := ADesc.Get('enumerable').ToBoolean;
  if HasConfigurable then
    C := ADesc.Get('configurable').ToBoolean;

  // Exotic Array.length: non-enumerable/non-configurable, особый writable.
// EN: Exotic Array.length: non-enumerable/non-configurable, special writable semantics.
  if (AObject is TJSArray) and AObject.IsArrayObject and (AName = 'length') then
  begin
    if IsAccessor then
      DefineTypeError('array length cannot be accessor');
    if HasConfigurable and C then
      DefineTypeError('array length is not configurable');
    if HasEnumerable and E then
      DefineTypeError('array length is not enumerable');
    if HasWritable and W and (not TJSArray(AObject).LengthWritable) then
      DefineTypeError('cannot make read-only array length writable');
    if HasValue then
    begin
      if (not TJSArray(AObject).LengthWritable) and
        (V.ToNumber <> TJSArray(AObject).LengthValue) then
        DefineTypeError('cannot change read-only array length');
      try
        TJSArray(AObject).SetLengthValue(V);
      except
        // При неудачном сокращении дескриптор с writable:false всё равно
        // применяется к length перед пробросом TypeError (ES5 15.4.5.1).
        // EN: On failed shrink, descriptor with writable:false is still applied to length
        // EN: before throwing TypeError (ES5 15.4.5.1).
        if HasWritable then
          TJSArray(AObject).LengthWritable := W;
        raise;
      end;
    end;
    if HasWritable then
      TJSArray(AObject).LengthWritable := W;
    Exit;
  end;

  IsArrIndex := (AObject is TJSArray) and JSArrayIndex(AName, ArrIndex);
  if IsArrIndex and (ArrIndex >= TJSArray(AObject).LengthValue) and
    (not TJSArray(AObject).LengthWritable) then
    DefineTypeError('cannot add array index beyond read-only length');

  P := AObject.GetOwnProperty(AName);
  if P = nil then
  begin
    if not AObject.Extensible then
      DefineTypeError('object is not extensible');
    if IsAccessor then
    begin
      if not AObject.DefineAccessorProperty(AName, G, S, E, C) then
        DefineTypeError('cannot define accessor property');
      AObject.PropertyDefined(AName, nil, True);
    end
    else
    begin
      if not AObject.DefineDataProperty(AName, V, W, E, C) then
        DefineTypeError('cannot define data property');
      AObject.PropertyDefined(AName, V, False);
    end;
    SyncArrayLength;
    Exit;
  end;

  if not P.Configurable then
  begin
    if HasConfigurable and C then
      DefineTypeError('cannot redefine non-configurable property');
    if HasEnumerable and (E <> P.Enumerable) then
      DefineTypeError('cannot change enumerable of non-configurable property');
    if IsGeneric then
      Exit;
    if IsData and (P.Kind <> jpkData) then
      DefineTypeError('cannot change accessor property to data');
    if IsAccessor and (P.Kind <> jpkAccessor) then
      DefineTypeError('cannot change data property to accessor');
    if P.Kind = jpkData then
    begin
      if not P.Writable then
      begin
        if HasWritable and W then
          DefineTypeError('cannot make non-writable property writable');
        if HasValue and (not SameValueJS(P.Value, V)) then
          DefineTypeError('cannot change value of non-writable property');
      end;
      if HasValue then
        P.Value := V;
      if HasWritable then
        P.Writable := W;
      if HasValue then
        AObject.PropertyDefined(AName, V, False);
    end
    else
    begin
      PG := P.Getter;
      PS := P.Setter;
      if PG = nil then
        PG := FHeap.Undefined;
      if PS = nil then
        PS := FHeap.Undefined;
      if HasGet and (not SameValueJS(PG, G)) then
        DefineTypeError('cannot change getter of non-configurable property');
      if HasSet and (not SameValueJS(PS, S)) then
        DefineTypeError('cannot change setter of non-configurable property');
    end;
    Exit;
  end;

  if IsData and (P.Kind = jpkAccessor) then
  begin
    P.Kind := jpkData;
    P.Getter := nil;
    P.Setter := nil;
    P.Writable := False;
    P.Value := FHeap.Undefined;
  end
  else if IsAccessor and (P.Kind = jpkData) then
  begin
    P.Kind := jpkAccessor;
    P.Value := nil;
    P.Writable := False;
    P.Getter := FHeap.Undefined;
    P.Setter := FHeap.Undefined;
  end;

  if IsData then
  begin
    if HasValue then
      P.Value := V;
    if HasWritable then
      P.Writable := W;
    if HasValue then
      AObject.PropertyDefined(AName, V, False);
  end
  else if IsAccessor then
  begin
    if HasGet then
      P.Getter := G;
    if HasSet then
      P.Setter := S;
    AObject.PropertyDefined(AName, nil, True);
  end;
  if HasEnumerable then
    P.Enumerable := E;
  if HasConfigurable then
    P.Configurable := C;
  SyncArrayLength;
end;

// Общий путь Object.create(Object, props) и Object.defineProperties: все
// собственные имена props, каждый descriptor обязан быть объектом.
// EN: Common path for Object.create(Object, props) and Object.defineProperties:
// EN: all own prop names, each descriptor must be an object.
procedure TJSStdlib.DefinePropertiesFromObject(AObject, AProps: TJSObject);
var
  I: Integer;
  P: TJSProperty;
  Desc: TJSValue;
begin
  for I := 0 to AProps.Properties.Count - 1 do
  begin
    P := AProps.Properties.PropAt(I);
    if not P.Enumerable then
      Continue;
    Desc := AProps.Get(P.Name);
    if not Desc.IsObject then
      raise EJSThrow.Create('TypeError: property descriptor must be an object',
        nil, 0, 0);
    DefineOneProperty(AObject, P.Name, TJSObject(Desc));
  end;
end;

function TJSStdlib.FunctionToString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Name: UnicodeString;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: Function.prototype.toString on non-function', nil, 0, 0);
  Name := TJSFunction(AThis).Get('name').ToString;
  if Name = 'undefined' then Name := '';
  Result := FHeap.NewString('function ' + Name + '() { [native code] }');
end;

function TJSStdlib.GlobalEncodeComponent(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentEncode(ArgAt(AArgs, 0, FHeap.Undefined).ToString, True));
end;

function TJSStdlib.GlobalEncodeURI(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentEncode(ArgAt(AArgs, 0, FHeap.Undefined).ToString, False));
end;

function TJSStdlib.GlobalDecodeComponent(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentDecode(ArgAt(AArgs, 0, FHeap.Undefined).ToString));
end;

function TJSStdlib.GlobalDecodeURI(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentDecode(ArgAt(AArgs, 0, FHeap.Undefined).ToString));
end;

function TJSStdlib.GlobalEscape(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(EscapeString(ArgAt(AArgs, 0, FHeap.Undefined).ToString));
end;

function TJSStdlib.GlobalUnescape(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(UnescapeString(ArgAt(AArgs, 0, FHeap.Undefined).ToString));
end;

function TJSStdlib.ObjectDefineProperties(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
begin
  if (AArgs.Count < 2) or (not AArgs.ValueAt(0).IsObject) then
    raise EJSThrow.Create('TypeError: invalid arguments to defineProperties', nil, 0, 0);
  Obj := TJSObject(AArgs.ValueAt(0));
  DefinePropertiesFromObject(Obj, ToObjectValue(AArgs.ValueAt(1)));
  Result := Obj;
end;

function TJSStdlib.ObjectGetOwnPropertyDescriptor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  P: TJSProperty;
  Desc: TJSObject;
begin
  if AArgs.Count < 2 then
    raise EJSThrow.Create('TypeError: invalid arguments to getOwnPropertyDescriptor', nil, 0, 0);
  Obj := ToObjectValue(AArgs.ValueAt(0));
  if (Obj is TJSArray) and Obj.IsArrayObject and
    (AArgs.ValueAt(1).PropertyKey = 'length') then
  begin
    Desc := FHeap.NewObject(FHeap.ObjectPrototype);
    Desc.DefineDataProperty('value', FHeap.NewNumber(TJSArray(Obj).LengthValue),
      True, True, True);
    Desc.DefineDataProperty('writable',
      FHeap.NewBoolean(TJSArray(Obj).LengthWritable), True, True, True);
    Desc.DefineDataProperty('enumerable', FHeap.FalseValue, True, True, True);
    Desc.DefineDataProperty('configurable', FHeap.FalseValue, True, True, True);
    Exit(Desc);
  end;
  P := Obj.GetOwnProperty(AArgs.ValueAt(1).PropertyKey);
  if P = nil then
    Exit(FHeap.Undefined);
  Desc := FHeap.NewObject(FHeap.ObjectPrototype);
  if P.Kind = jpkData then
  begin
    Desc.DefineDataProperty('value', P.Value, True, True, True);
    Desc.DefineDataProperty('writable', FHeap.NewBoolean(P.Writable), True, True, True);
  end
  else
  begin
    if P.Getter <> nil then
      Desc.DefineDataProperty('get', P.Getter, True, True, True)
    else
      Desc.DefineDataProperty('get', FHeap.Undefined, True, True, True);
    if P.Setter <> nil then
      Desc.DefineDataProperty('set', P.Setter, True, True, True)
    else
      Desc.DefineDataProperty('set', FHeap.Undefined, True, True, True);
  end;
  Desc.DefineDataProperty('enumerable', FHeap.NewBoolean(P.Enumerable), True, True, True);
  Desc.DefineDataProperty('configurable', FHeap.NewBoolean(P.Configurable), True, True, True);
  Result := Desc;
end;


function TJSStdlib.ObjectPreventExtensions(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.Undefined);
  if not AArgs.ValueAt(0).IsObject then
    Exit(AArgs.ValueAt(0));
  TJSObject(AArgs.ValueAt(0)).Extensible := False;
  Result := AArgs.ValueAt(0);
end;

function TJSStdlib.ObjectIsExtensible(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(FHeap.FalseValue);
  Result := FHeap.NewBoolean(TJSObject(AArgs.ValueAt(0)).Extensible);
end;

function TJSStdlib.ObjectSeal(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(ArgAt(AArgs, 0, FHeap.Undefined));
  Obj := TJSObject(AArgs.ValueAt(0));
  Obj.Extensible := False;
  if Obj is TJSArray then
    TJSArray(Obj).LengthWritable := False;
  for I := 0 to Obj.Properties.Count - 1 do
    Obj.Properties.PropAt(I).Configurable := False;
  Result := Obj;
end;

function TJSStdlib.ObjectFreeze(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  P: TJSProperty;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(ArgAt(AArgs, 0, FHeap.Undefined));
  Obj := TJSObject(AArgs.ValueAt(0));
  Obj.Extensible := False;
  if Obj is TJSArray then
    TJSArray(Obj).LengthWritable := False;
  for I := 0 to Obj.Properties.Count - 1 do
  begin
    P := Obj.Properties.PropAt(I);
    P.Configurable := False;
    if P.Kind = jpkData then
      P.Writable := False;
  end;
  Result := Obj;
end;

function TJSStdlib.ObjectIsSealed(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(FHeap.TrueValue);
  Obj := TJSObject(AArgs.ValueAt(0));
  if Obj.Extensible then
    Exit(FHeap.FalseValue);
  for I := 0 to Obj.Properties.Count - 1 do
    if Obj.Properties.PropAt(I).Configurable then
      Exit(FHeap.FalseValue);
  Result := FHeap.TrueValue;
end;

function TJSStdlib.ObjectIsFrozen(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  P: TJSProperty;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(FHeap.TrueValue);
  Obj := TJSObject(AArgs.ValueAt(0));
  if Obj.Extensible then
    Exit(FHeap.FalseValue);
  if (Obj is TJSArray) and TJSArray(Obj).LengthWritable then
    Exit(FHeap.FalseValue);
  for I := 0 to Obj.Properties.Count - 1 do
  begin
    P := Obj.Properties.PropAt(I);
    if P.Configurable then
      Exit(FHeap.FalseValue);
    if (P.Kind = jpkData) and P.Writable then
      Exit(FHeap.FalseValue);
  end;
  Result := FHeap.TrueValue;
end;

function TJSStdlib.EvalFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.Undefined);
  if not AArgs.ValueAt(0).IsString then
    Exit(AArgs.ValueAt(0));
  Result := FVM.EvalIndirect(AArgs.ValueAt(0).StringValue);
end;

function TJSStdlib.FunctionConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  Params, BodyText, Sep: UnicodeString;
begin
  Params := '';
  BodyText := '';
  if AArgs.Count > 0 then
  begin
    for I := 0 to AArgs.Count - 2 do
    begin
      if I > 0 then
        Params := Params + ',';
      Params := Params + AArgs.ValueAt(I).ToString;
    end;
    BodyText := AArgs.ValueAt(AArgs.Count - 1).ToString;
  end;
  Result := FVM.CreateFunctionFromSource(Params, BodyText);
end;

function TJSStdlib.GlobalParseInt(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
  I, Radix, Digit, Sign: Integer;
  Value: Double;
  HasDigit, Neg: Boolean;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.NewNumber(NaN));
  S := JSTrim(AArgs.ValueAt(0).ToString);
  Neg := False;
  I := 1;
  if (S <> '') and ((S[1] = '+') or (S[1] = '-')) then
  begin
    Neg := S[1] = '-';
    Inc(I);
  end;
  Radix := 0;
  if AArgs.Count > 1 then
    Radix := Integer(ToIntValue(AArgs.ValueAt(1)));
  if (Radix <> 0) and ((Radix < 2) or (Radix > 36)) then
    Exit(FHeap.NewNumber(NaN));
  if (I + 1 <= Length(S)) and (S[I] = '0') and ((S[I + 1] = 'x') or (S[I + 1] = 'X')) then
  begin
    if Radix = 0 then
      Radix := 16;
    if Radix = 16 then
      Inc(I, 2);
  end
  else if Radix = 0 then
    Radix := 10;
  Value := 0;
  HasDigit := False;
  while I <= Length(S) do
  begin
    if (S[I] >= '0') and (S[I] <= '9') then
      Digit := Ord(S[I]) - Ord('0')
    else if (S[I] >= 'a') and (S[I] <= 'z') then
      Digit := Ord(S[I]) - Ord('a') + 10
    else if (S[I] >= 'A') and (S[I] <= 'Z') then
      Digit := Ord(S[I]) - Ord('A') + 10
    else
      Break;
    if Digit >= Radix then
      Break;
    Value := Value * Radix + Digit;
    HasDigit := True;
    Inc(I);
  end;
  if not HasDigit then
    Exit(FHeap.NewNumber(NaN));
  if Neg then
    Value := -Value;
  Result := FHeap.NewNumber(Value);
end;

function TJSStdlib.GlobalParseFloat(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, T: UnicodeString;
  I, Start: Integer;
  FS: TFormatSettings;
  V: Double;
  HasDigit: Boolean;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.NewNumber(NaN));
  S := JSTrim(AArgs.ValueAt(0).ToString);
  if S = '' then
    Exit(FHeap.NewNumber(NaN));
  Start := 1;
  if (S[1] = '+') or (S[1] = '-') then
    Start := 2;
  if Copy(S, Start, 8) = 'Infinity' then
  begin
    if S[1] = '-' then
      Exit(FHeap.NewNumber(-Infinity));
    Exit(FHeap.NewNumber(Infinity));
  end;
  I := Start;
  HasDigit := False;
  while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do
  begin
    HasDigit := True;
    Inc(I);
  end;
  if (I <= Length(S)) and (S[I] = '.') then
  begin
    Inc(I);
    while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do
    begin
      HasDigit := True;
      Inc(I);
    end;
  end;
  if HasDigit and (I <= Length(S)) and ((S[I] = 'e') or (S[I] = 'E')) then
  begin
    Inc(I);
    if (I <= Length(S)) and ((S[I] = '+') or (S[I] = '-')) then
      Inc(I);
    while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do
      Inc(I);
  end;
  if not HasDigit then
    Exit(FHeap.NewNumber(NaN));
  T := Copy(S, 1, I - 1);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  if TryStrToFloat(UTF8Encode(T), V, FS) then
    Result := FHeap.NewNumber(V)
  else
    Result := FHeap.NewNumber(NaN);
end;

function TJSStdlib.GlobalIsNaN(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: Double;
begin
  if AArgs.Count = 0 then
    V := NaN
  else
    V := AArgs.ValueAt(0).ToNumber;
  Result := FHeap.NewBoolean(IsNaN(V));
end;

function TJSStdlib.GlobalIsFinite(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: Double;
begin
  if AArgs.Count = 0 then
    V := NaN
  else
    V := AArgs.ValueAt(0).ToNumber;
  Result := FHeap.NewBoolean((not IsNaN(V)) and (not IsInfinite(V)));
end;

function ArgAt(AArgs: TJSValueList; AIndex: Integer; ADefault: TJSValue): TJSValue;
begin
  if AIndex < AArgs.Count then
    Result := AArgs.ValueAt(AIndex)
  else
    Result := ADefault;
end;

// ES5 ToUint32 для length array-like объектов (0..2^32-1).
// ToLength для generic Array-методов: отрицательное/NaN -> 0, Infinity
// ограничивается безопасным максимумом.
// EN: ES5 ToUint32 for array-like length (0..2^32-1).
// EN: ToLength for generic Array methods: negative/NaN -> 0, Infinity
// EN: is clamped to a safe maximum.
function ArrayLikeLength(AObject: TJSObject): Int64;
var
  N, D: Double;
begin
  N := AObject.Get('length').ToNumber;
  if IsNaN(N) or (N <= 0) then
    Exit(0);
  if IsInfinite(N) then
    Exit(9007199254740991);
  D := Floor(N);
  if D > 9007199254740991.0 then
    D := 9007199254740991.0;
  Result := Int64(Trunc(D));
end;

// Для разреженных array-like с огромным length итерация только по реально
// существующим индексам сохраняет наблюдаемое поведение и не зависает.
// EN: For sparse array-like with huge length, iterating only over actually existing
// EN: indices preserves observable behavior and avoids hanging.
function EffectiveArrayLikeLength(AObject: TJSObject; ALen: Int64): Int64;
var
  I: Integer;
  MaxIdx: Int64;
  Idx: Int64;
  P: TJSProperty;
  O: TJSObject;
begin
  if ALen <= 1000000 then
    Exit(ALen);
  MaxIdx := -1;
  O := AObject;
  while O <> nil do
  begin
    for I := 0 to O.Properties.Count - 1 do
    begin
      P := O.Properties.PropAt(I);
      if JSArrayIndex(P.Name, Idx) and (Idx > MaxIdx) then
        MaxIdx := Idx;
    end;
    O := O.Prototype;
  end;
  if MaxIdx + 1 < ALen then
    Result := MaxIdx + 1
  else
    Result := ALen;
end;

function TJSStdlib.ArrayCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TArrayOp;
  Obj: TJSObject;
  OutArr, OtherArr: TJSArray;
  Fn, ThisArg, V, V2, Acc, Key: TJSValue;
  I, J, StartPos, EndPos, Len, OutCount, DelCount, ItemCount, NewLen: Int64;
  UndefinedCount: Int64;
  CallArgs: TJSValueList;
  Keep: Boolean;
  CallResult, M: TJSValue;
  SortVals: TJSValueList;
  Cmp: Integer;
  S: UnicodeString;
  HasLower, HasUpper: Boolean;
begin
  Op := TArrayOp(PtrInt(AUserData));
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: array method on non-object', nil, 0, 0);
  Obj := TJSObject(AThis);
  Len := EffectiveArrayLikeLength(Obj, ArrayLikeLength(Obj));
  case Op of
    aoToLocaleString:
      begin
        S := '';
        for I := 0 to Len - 1 do
        begin
          if I > 0 then
            S := S + ',';
          V := Obj.Get(IntToStr(I));
          if V.IsUndefined or V.IsNull then
            Continue;
          if V.IsObject then
          begin
            M := TJSObject(V).Get('toLocaleString');
            if M is TJSFunction then
            begin
              CallArgs := TJSValueList.Create;
              try
                V := FVM.CallScript(TJSFunction(M), V, CallArgs);
              finally
                CallArgs.Free;
              end;
            end;
          end;
          S := S + V.ToString;
        end;
        Result := FHeap.NewString(S);
      end;
    aoIndexOf:
      begin
        StartPos := 0;
        if AArgs.Count > 1 then
          StartPos := Integer(ToIntValue(AArgs.ValueAt(1)));
        if StartPos < 0 then StartPos := Len + StartPos;
        if StartPos < 0 then StartPos := 0;
        Result := FHeap.NewNumber(-1);
        for I := StartPos to Len - 1 do
          if Obj.HasProperty(IntToStr(I)) and
            StrictEq(Obj.Get(IntToStr(I)), ArgAt(AArgs, 0, FHeap.Undefined)) then
          begin
            Result := FHeap.NewNumber(I);
            Break;
          end;
      end;
    aoLastIndexOf:
      begin
        StartPos := Len - 1;
        if AArgs.Count > 1 then
          StartPos := Integer(ToIntValue(AArgs.ValueAt(1)));
        if StartPos >= Len then StartPos := Len - 1;
        Result := FHeap.NewNumber(-1);
        if StartPos < 0 then Exit;
        for I := StartPos downto 0 do
          if Obj.HasProperty(IntToStr(I)) and
            StrictEq(Obj.Get(IntToStr(I)), ArgAt(AArgs, 0, FHeap.Undefined)) then
          begin
            Result := FHeap.NewNumber(I);
            Break;
          end;
      end;
    aoSlice:
      begin
        StartPos := 0;
        EndPos := Len;
        if AArgs.Count > 0 then
          StartPos := Integer(ToIntValue(ArgAt(AArgs, 0, FHeap.Undefined)));
        if AArgs.Count > 1 then
          EndPos := Integer(ToIntValue(AArgs.ValueAt(1)));
        if StartPos < 0 then StartPos := Len + StartPos;
        if EndPos < 0 then EndPos := Len + EndPos;
        if StartPos < 0 then StartPos := 0;
        if EndPos < 0 then EndPos := 0;
        if StartPos > Len then StartPos := Len;
        if EndPos > Len then EndPos := Len;
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        for I := StartPos to EndPos - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            OutArr.Put(IntToStr(I - StartPos), Obj.Get(IntToStr(I)), False);
        OutArr.SetLengthValue(FHeap.NewNumber(EndPos - StartPos));
        Result := OutArr;
      end;
    aoForEach, aoMap, aoFilter, aoEvery, aoSome:
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        OutCount := 0;
        if Op = aoEvery then
          Keep := True
        else
          Keep := False;
        CallArgs := TJSValueList.Create;
        try
          for I := 0 to Len - 1 do
          begin
            if not Obj.HasProperty(IntToStr(I)) then
              Continue;
            V := Obj.Get(IntToStr(I));
            CallArgs.Clear;
            CallArgs.AddValue(V);
            CallArgs.AddValue(FHeap.NewNumber(I));
            CallArgs.AddValue(Obj);
            CallResult := FVM.CallScript(TJSFunction(Fn), ThisArg, CallArgs);
            if (Op = aoEvery) and (not CallResult.ToBoolean) then
            begin
              Keep := False;
              Break;
            end;
            if (Op = aoSome) and CallResult.ToBoolean then
            begin
              Keep := True;
              Break;
            end;
            if Op = aoMap then
              OutArr.Put(IntToStr(I), CallResult, False)
            else if (Op = aoFilter) and CallResult.ToBoolean then
            begin
              AddArrayResult(OutArr, OutCount, V);
              Inc(OutCount);
            end;
          end;
        finally
          CallArgs.Free;
        end;
        if Op = aoMap then
          OutArr.SetLengthValue(FHeap.NewNumber(Len));
        case Op of
          aoForEach: Result := FHeap.Undefined;
          aoEvery: Result := FHeap.NewBoolean(Keep);
          aoSome: Result := FHeap.NewBoolean(Keep);
          aoFilter, aoMap: Result := OutArr;
        else
          Result := FHeap.Undefined;
        end;
      end;
    aoConcat:
      begin
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        OutCount := 0;
        // concat раскрывает только настоящие Array; обычный объект
        // добавляется одним элементом.
        // EN: concat expands only real Arrays; a plain object is added as one element.
        if Obj.IsArrayObject then
        begin
          for I := 0 to Len - 1 do
          begin
            if Obj.HasProperty(IntToStr(I)) then
              OutArr.Put(IntToStr(OutCount), Obj.Get(IntToStr(I)), False);
            Inc(OutCount);
          end;
        end
        else
        begin
          OutArr.Put('0', Obj, False);
          OutCount := 1;
        end;
        for I := 0 to AArgs.Count - 1 do
        begin
          V := AArgs.ValueAt(I);
          if V is TJSArray then
          begin
            OtherArr := TJSArray(V);
            for J := 0 to OtherArr.LengthValue - 1 do
            begin
              if OtherArr.HasProperty(IntToStr(J)) then
                OutArr.Put(IntToStr(OutCount), OtherArr.Get(IntToStr(J)), False);
              Inc(OutCount);
            end;
          end
          else
          begin
            OutArr.Put(IntToStr(OutCount), V, False);
            Inc(OutCount);
          end;
        end;
        OutArr.SetLengthValue(FHeap.NewNumber(OutCount));
        Result := OutArr;
      end;
    aoReverse:
      begin
        for I := 0 to (Len div 2) - 1 do
        begin
          HasLower := Obj.HasProperty(IntToStr(I));
          HasUpper := Obj.HasProperty(IntToStr(Len - 1 - I));
          if HasLower and HasUpper then
          begin
            V := Obj.Get(IntToStr(I));
            V2 := Obj.Get(IntToStr(Len - 1 - I));
            Obj.Put(IntToStr(I), V2, False);
            Obj.Put(IntToStr(Len - 1 - I), V, False);
          end
          else if HasLower then
          begin
            Obj.Put(IntToStr(Len - 1 - I), Obj.Get(IntToStr(I)), False);
            Obj.DeleteProperty(IntToStr(I), False);
          end
          else if HasUpper then
          begin
            Obj.Put(IntToStr(I), Obj.Get(IntToStr(Len - 1 - I)), False);
            Obj.DeleteProperty(IntToStr(Len - 1 - I), False);
          end;
        end;
        Result := Obj;
      end;
    aoShift:
      begin
        if Len = 0 then
        begin
          Obj.Put('length', FHeap.NewNumber(0), False);
          Exit(FHeap.Undefined);
        end;
        Result := Obj.Get('0');
        for I := 1 to Len - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            Obj.Put(IntToStr(I - 1), Obj.Get(IntToStr(I)), False)
          else
            Obj.DeleteProperty(IntToStr(I - 1), False);
        Obj.DeleteProperty(IntToStr(Len - 1), False);
        Obj.Put('length', FHeap.NewNumber(Len - 1), False);
      end;
    aoUnshift:
      begin
        for I := Len - 1 downto 0 do
          if Obj.HasProperty(IntToStr(I)) then
            Obj.Put(IntToStr(I + AArgs.Count), Obj.Get(IntToStr(I)), False)
          else
            Obj.DeleteProperty(IntToStr(I + AArgs.Count), False);
        for I := 0 to AArgs.Count - 1 do
          Obj.Put(IntToStr(I), AArgs.ValueAt(I), False);
        Obj.Put('length', FHeap.NewNumber(Len + AArgs.Count), False);
        Result := FHeap.NewNumber(Len + AArgs.Count);
      end;
    aoSplice:
      begin
        StartPos := Integer(ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0))));
        if StartPos < 0 then StartPos := Len + StartPos;
        if StartPos < 0 then StartPos := 0;
        if StartPos > Len then StartPos := Len;
        if AArgs.Count > 1 then
          DelCount := Integer(ToIntValue(AArgs.ValueAt(1)))
        else
          DelCount := Len - StartPos;
        if DelCount < 0 then DelCount := 0;
        if StartPos + DelCount > Len then DelCount := Len - StartPos;
        ItemCount := AArgs.Count - 2;
        if ItemCount < 0 then ItemCount := 0;
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        for I := 0 to DelCount - 1 do
          if Obj.HasProperty(IntToStr(StartPos + I)) then
            OutArr.Put(IntToStr(I), Obj.Get(IntToStr(StartPos + I)), False);
        OutArr.SetLengthValue(FHeap.NewNumber(DelCount));
        if ItemCount > DelCount then
        begin
          for I := Len - 1 downto StartPos + DelCount do
            if Obj.HasProperty(IntToStr(I)) then
              Obj.Put(IntToStr(I + ItemCount - DelCount), Obj.Get(IntToStr(I)), False)
            else
              Obj.DeleteProperty(IntToStr(I + ItemCount - DelCount), False);
        end
        else if ItemCount < DelCount then
        begin
          for I := StartPos + DelCount to Len - 1 do
            if Obj.HasProperty(IntToStr(I)) then
              Obj.Put(IntToStr(I + ItemCount - DelCount), Obj.Get(IntToStr(I)), False)
            else
              Obj.DeleteProperty(IntToStr(I + ItemCount - DelCount), False);
          for I := Len - (DelCount - ItemCount) to Len - 1 do
            Obj.DeleteProperty(IntToStr(I), False);
        end;
        for I := 0 to ItemCount - 1 do
          Obj.Put(IntToStr(StartPos + I), AArgs.ValueAt(I + 2), False);
        NewLen := Len - DelCount + ItemCount;
        Obj.Put('length', FHeap.NewNumber(NewLen), False);
        Result := OutArr;
      end;
    aoReduce, aoReduceRight:
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        CallArgs := TJSValueList.Create;
        try
          if AArgs.Count > 1 then
          begin
            Acc := AArgs.ValueAt(1);
            if Op = aoReduce then StartPos := 0 else StartPos := Len - 1;
          end
          else
          begin
            if Op = aoReduce then
            begin
              StartPos := 0;
              while (StartPos < Len) and (not Obj.HasProperty(IntToStr(StartPos))) do
                Inc(StartPos);
              if StartPos >= Len then
                raise EJSThrow.Create('TypeError: reduce of empty array', nil, 0, 0);
              Acc := Obj.Get(IntToStr(StartPos));
              Inc(StartPos);
            end
            else
            begin
              StartPos := Len - 1;
              while (StartPos >= 0) and (not Obj.HasProperty(IntToStr(StartPos))) do
                Dec(StartPos);
              if StartPos < 0 then
                raise EJSThrow.Create('TypeError: reduce of empty array', nil, 0, 0);
              Acc := Obj.Get(IntToStr(StartPos));
              Dec(StartPos);
            end;
          end;
          if Op = aoReduce then
          begin
            for I := StartPos to Len - 1 do
            begin
              if not Obj.HasProperty(IntToStr(I)) then
                Continue;
              CallArgs.Clear;
              CallArgs.AddValue(Acc);
              CallArgs.AddValue(Obj.Get(IntToStr(I)));
              CallArgs.AddValue(FHeap.NewNumber(I));
              CallArgs.AddValue(Obj);
              Acc := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, CallArgs);
            end;
          end
          else
          begin
            for I := StartPos downto 0 do
            begin
              if not Obj.HasProperty(IntToStr(I)) then
                Continue;
              CallArgs.Clear;
              CallArgs.AddValue(Acc);
              CallArgs.AddValue(Obj.Get(IntToStr(I)));
              CallArgs.AddValue(FHeap.NewNumber(I));
              CallArgs.AddValue(Obj);
              Acc := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, CallArgs);
            end;
          end;
          Result := Acc;
        finally
          CallArgs.Free;
        end;
      end;
    aoSort:
      begin
        if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) and
          (not (AArgs.ValueAt(0) is TJSFunction)) then
          raise EJSThrow.Create('TypeError: comparator is not a function',
            nil, 0, 0);
        SortVals := TJSValueList.Create;
        UndefinedCount := 0;
        try
          for I := 0 to Len - 1 do
            if Obj.HasProperty(IntToStr(I)) then
            begin
              V := Obj.Get(IntToStr(I));
              if V.IsUndefined then
                Inc(UndefinedCount)
              else
                SortVals.AddValue(V);
            end;
          for I := 1 to SortVals.Count - 1 do
          begin
            Key := SortVals.ValueAt(Integer(I));
            J := I - 1;
            while J >= 0 do
            begin
              if (AArgs.Count > 0) and (AArgs.ValueAt(0) is TJSFunction) then
              begin
                CallArgs := TJSValueList.Create;
                try
                  CallArgs.AddValue(SortVals.ValueAt(Integer(J)));
                  CallArgs.AddValue(Key);
                  Cmp := Integer(ToIntValue(FVM.CallScript(TJSFunction(
                    AArgs.ValueAt(0)), FHeap.Undefined, CallArgs)));
                finally
                  CallArgs.Free;
                end;
              end
              else if SortVals.ValueAt(Integer(J)).ToString > Key.ToString then
                Cmp := 1
              else if SortVals.ValueAt(Integer(J)).ToString < Key.ToString then
                Cmp := -1
              else
                Cmp := 0;
              if Cmp <= 0 then
                Break;
              SortVals.SetValueAt(Integer(J + 1), SortVals.ValueAt(Integer(J)));
              Dec(J);
            end;
            SortVals.SetValueAt(Integer(J + 1), Key);
          end;
          OutCount := 0;
          for I := 0 to SortVals.Count - 1 do
          begin
            Obj.Put(IntToStr(OutCount), SortVals.ValueAt(Integer(I)), False);
            Inc(OutCount);
          end;
          for I := 1 to UndefinedCount do
          begin
            Obj.Put(IntToStr(OutCount), FHeap.Undefined, False);
            Inc(OutCount);
          end;
          while OutCount < Len do
          begin
            Obj.DeleteProperty(IntToStr(OutCount), False);
            Inc(OutCount);
          end;
          Obj.Put('length', FHeap.NewNumber(Len), False);
          Result := Obj;
        finally
          SortVals.Free;
        end;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;


end.
