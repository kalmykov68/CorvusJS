unit jsbigint;
{$mode objfpc}{$H+}

{ jsbigint — произвольная точность для JavaScript BigInt. / Arbitrary precision
  arithmetic for JavaScript BigInt.
  Назначение: каноническое десятичное представление BigInt и операции над ним
  без динамических массивов. Значение хранится строкой цифр со знаком (`-`);
  промежуточные алгоритмы работают с десятичными строками, поэтому модуль не
  зависит от jscore и используется jscore, parser, VM и stdlib.
  EN: Purpose: canonical decimal BigInt representation and operations without
  EN: dynamic arrays. A value is a signed decimal digit string; intermediate
  EN: algorithms use decimal strings, so the unit does not depend on jscore and
  EN: is used by jscore, the parser, VM, and stdlib.
  Устройство: сложение/вычитание/умножение — школьные алгоритмы; деление —
  длинное деление; битовые операции — через двоичное two's-complement
  представление; `asIntN/asUintN` — через усечение к заданной ширине;
  `JSBigIntToDouble` — по двоичным битам с round-to-nearest-even.
  EN: Design: schoolbook add/sub/mul, long division, two's-complement binary
  EN: bit operations, width truncation for asIntN/asUintN, and bit-based
  EN: round-to-nearest-even conversion in JSBigIntToDouble.
  Связи: используется jscore (конверсии), jslexer/parser (литералы),
  jscompiler (константы), jsvm (операторы), jsstdlib (BigInt API). }

interface

uses
  SysUtils, Math;

type
  TJSBigIntErrorKind = (biekSyntax, biekRange, biekDivByZero, biekType);
  TJSBigIntBinaryOp = (jbAdd, jbSub, jbMul, jbDiv, jbMod, jbPow, jbAnd, jbOr,
    jbXor, jbShl, jbShr);

  EJSBigIntError = class(Exception)
  private
    FKind: TJSBigIntErrorKind;
  public
    constructor Create(AKind: TJSBigIntErrorKind; const AMessage: AnsiString);
    property Kind: TJSBigIntErrorKind read FKind;
  end;

function JSBigIntNormalize(const AValue: UnicodeString): UnicodeString;
function JSBigIntNegate(const AValue: UnicodeString): UnicodeString;
function JSBigIntAdd(const A, B: UnicodeString): UnicodeString;
function JSBigIntSub(const A, B: UnicodeString): UnicodeString;
function JSBigIntMul(const A, B: UnicodeString): UnicodeString;
function JSBigIntDiv(const A, B: UnicodeString): UnicodeString;
function JSBigIntMod(const A, B: UnicodeString): UnicodeString;
function JSBigIntPow(const A, B: UnicodeString): UnicodeString;
function JSBigIntBinary(const A, B: UnicodeString;
  AOp: TJSBigIntBinaryOp): UnicodeString;
function JSBigIntNot(const AValue: UnicodeString): UnicodeString;
function JSBigIntShl(const AValue: UnicodeString; AShift: Int64): UnicodeString;
function JSBigIntShr(const AValue: UnicodeString; AShift: Int64): UnicodeString;
function JSBigIntAsIntN(ABits: Int64; const AValue: UnicodeString): UnicodeString;
function JSBigIntAsUintN(ABits: Int64; const AValue: UnicodeString): UnicodeString;
function JSBigIntCompare(const A, B: UnicodeString): Integer;
function JSBigIntCompareAbs(const A, B: UnicodeString): Integer;
function JSBigIntIsZero(const AValue: UnicodeString): Boolean;
function JSBigIntIsNegative(const AValue: UnicodeString): Boolean;
function JSBigIntParseString(const AText: UnicodeString): UnicodeString;
function JSBigIntTryParseString(const AText: UnicodeString;
  out AValue: UnicodeString): Boolean;
function JSBigIntFromInt64(const AValue: Int64): UnicodeString;
function JSBigIntFromDouble(const AValue: Double): UnicodeString;
function JSBigIntToDouble(const AValue: UnicodeString): Double;
function JSBigIntToStringRadix(const AValue: UnicodeString;
  ARadix: Integer): UnicodeString;

implementation

const
  JSBigIntMaxWidth = 1000000;

procedure DivModAbsSmall(const AValue: UnicodeString; ADivisor: Integer;
  out AQuotient: UnicodeString; out ARemainder: Integer); forward;

constructor EJSBigIntError.Create(AKind: TJSBigIntErrorKind;
  const AMessage: AnsiString);
begin
  inherited Create(AMessage);
  FKind := AKind;
end;

function DigitValue(C: WideChar): Integer; inline;
begin
  Result := Ord(C) - Ord('0');
end;

function DigitChar(D: Integer): WideChar; inline;
begin
  Result := WideChar(Ord('0') + D);
end;

function IsDigitChar(C: WideChar): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

function DigitForRadix(C: WideChar): Integer; inline;
begin
  if (C >= '0') and (C <= '9') then
    Result := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'z') then
    Result := Ord(C) - Ord('a') + 10
  else if (C >= 'A') and (C <= 'Z') then
    Result := Ord(C) - Ord('A') + 10
  else
    Result := -1;
end;

function IsJSWhitespace(C: WideChar): Boolean;
begin
  Result := (C = #9) or (C = #10) or (C = #11) or (C = #12) or (C = #13) or
    (C = ' ') or (C = #$00A0) or (C = #$1680) or
    ((C >= #$2000) and (C <= #$200A)) or (C = #$2028) or (C = #$2029) or
    (C = #$202F) or (C = #$205F) or (C = #$3000) or (C = #$FEFF);
end;

function TrimJS(const S: UnicodeString): UnicodeString;
var
  L, R: Integer;
begin
  L := 1;
  R := Length(S);
  while (L <= R) and IsJSWhitespace(S[L]) do
    Inc(L);
  while (R >= L) and IsJSWhitespace(S[R]) do
    Dec(R);
  Result := Copy(S, L, R - L + 1);
end;

function NormalizeDigits(const S: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] = '0') do
    Inc(I);
  if I > Length(S) then
    Result := '0'
  else
    Result := Copy(S, I, Length(S) - I + 1);
end;

function AbsDigits(const AValue: UnicodeString): UnicodeString;
begin
  if (AValue <> '') and (AValue[1] = '-') then
    Result := Copy(AValue, 2, Length(AValue) - 1)
  else
    Result := AValue;
end;

function JSBigIntNormalize(const AValue: UnicodeString): UnicodeString;
var
  S: UnicodeString;
  Neg: Boolean;
begin
  S := AValue;
  Neg := False;
  if (S <> '') and ((S[1] = '+') or (S[1] = '-')) then
  begin
    Neg := S[1] = '-';
    Delete(S, 1, 1);
  end;
  S := NormalizeDigits(S);
  if S = '0' then
    Exit('0');
  if Neg then
    Result := '-' + S
  else
    Result := S;
end;

function JSBigIntIsZero(const AValue: UnicodeString): Boolean;
begin
  Result := NormalizeDigits(AbsDigits(AValue)) = '0';
end;

function JSBigIntIsNegative(const AValue: UnicodeString): Boolean;
begin
  Result := (AValue <> '') and (AValue[1] = '-') and
    (NormalizeDigits(AbsDigits(AValue)) <> '0');
end;

function JSBigIntNegate(const AValue: UnicodeString): UnicodeString;
begin
  Result := JSBigIntNormalize(AValue);
  if Result = '0' then
    Exit;
  if Result[1] = '-' then
    Delete(Result, 1, 1)
  else
    Result := '-' + Result;
end;

function JSBigIntCompareAbs(const A, B: UnicodeString): Integer;
var
  LA, LB, I: Integer;
begin
  LA := Length(A);
  LB := Length(B);
  if LA < LB then
    Exit(-1);
  if LA > LB then
    Exit(1);
  for I := 1 to LA do
  begin
    if A[I] < B[I] then
      Exit(-1);
    if A[I] > B[I] then
      Exit(1);
  end;
  Result := 0;
end;

function JSBigIntCompare(const A, B: UnicodeString): Integer;
var
  NA, NB: Boolean;
  AA, BB: UnicodeString;
begin
  AA := JSBigIntNormalize(A);
  BB := JSBigIntNormalize(B);
  NA := JSBigIntIsNegative(AA);
  NB := JSBigIntIsNegative(BB);
  if NA <> NB then
  begin
    if NA then
      Exit(-1)
    else
      Exit(1);
  end;
  AA := AbsDigits(AA);
  BB := AbsDigits(BB);
  Result := JSBigIntCompareAbs(AA, BB);
  if NA then
    Result := -Result;
end;

function AddAbs(const A, B: UnicodeString): UnicodeString;
var
  LA, LB, MaxLen, I, Sum, Carry, P: Integer;
begin
  LA := Length(A);
  LB := Length(B);
  if LA > LB then
    MaxLen := LA
  else
    MaxLen := LB;
  SetLength(Result, MaxLen + 1);
  Carry := 0;
  for I := 0 to MaxLen - 1 do
  begin
    Sum := Carry;
    P := LA - I;
    if P >= 1 then
      Inc(Sum, DigitValue(A[P]));
    P := LB - I;
    if P >= 1 then
      Inc(Sum, DigitValue(B[P]));
    Result[MaxLen + 1 - I] := DigitChar(Sum mod 10);
    Carry := Sum div 10;
  end;
  Result[1] := DigitChar(Carry);
  Result := NormalizeDigits(Result);
end;

// A >= B для беззнаковых нормализованных строк.
// EN: A >= B for unsigned normalized strings.
function SubAbs(const A, B: UnicodeString): UnicodeString;
var
  LA, LB, I, Sum, Borrow, P: Integer;
begin
  LA := Length(A);
  LB := Length(B);
  SetLength(Result, LA);
  Borrow := 0;
  for I := 0 to LA - 1 do
  begin
    Sum := DigitValue(A[LA - I]) - Borrow;
    P := LB - I;
    if P >= 1 then
      Dec(Sum, DigitValue(B[P]));
    if Sum < 0 then
    begin
      Inc(Sum, 10);
      Borrow := 1;
    end
    else
      Borrow := 0;
    Result[LA - I] := DigitChar(Sum);
  end;
  Result := NormalizeDigits(Result);
end;

function MulAbs(const A, B: UnicodeString): UnicodeString;
var
  LA, LB, I, J, Index, Cur, Carry: Integer;
begin
  if (A = '0') or (B = '0') then
    Exit('0');
  LA := Length(A);
  LB := Length(B);
  Result := UnicodeString(StringOfChar('0', LA + LB));
  for I := 0 to LA - 1 do
  begin
    Carry := 0;
    for J := 0 to LB - 1 do
    begin
      Index := LA + LB - (I + J);
      Cur := DigitValue(Result[Index]) +
        DigitValue(A[LA - I]) * DigitValue(B[LB - J]) + Carry;
      Result[Index] := DigitChar(Cur mod 10);
      Carry := Cur div 10;
    end;
    Index := LA - I;
    while Carry > 0 do
    begin
      Cur := DigitValue(Result[Index]) + Carry;
      Result[Index] := DigitChar(Cur mod 10);
      Carry := Cur div 10;
      Dec(Index);
    end;
  end;
  Result := NormalizeDigits(Result);
end;

procedure DivModAbs(const A, B: UnicodeString; out AQuotient,
  ARemainder: UnicodeString);
var
  I, D: Integer;
begin
  if B = '0' then
    raise EJSBigIntError.Create(biekDivByZero, 'Division by zero');
  SetLength(AQuotient, Length(A));
  ARemainder := '0';
  for I := 1 to Length(A) do
  begin
    if ARemainder = '0' then
      ARemainder := A[I]
    else
      ARemainder := ARemainder + A[I];
    ARemainder := NormalizeDigits(ARemainder);
    D := 0;
    while JSBigIntCompareAbs(ARemainder, B) >= 0 do
    begin
      ARemainder := SubAbs(ARemainder, B);
      Inc(D);
    end;
    AQuotient[I] := DigitChar(D);
  end;
  AQuotient := NormalizeDigits(AQuotient);
end;

function JSBigIntAdd(const A, B: UnicodeString): UnicodeString;
var
  NA, NB: Boolean;
  AA, BB: UnicodeString;
begin
  AA := JSBigIntNormalize(A);
  BB := JSBigIntNormalize(B);
  NA := JSBigIntIsNegative(AA);
  NB := JSBigIntIsNegative(BB);
  AA := AbsDigits(AA);
  BB := AbsDigits(BB);
  if NA = NB then
  begin
    Result := AddAbs(AA, BB);
    if NA and (Result <> '0') then
      Result := '-' + Result;
  end
  else if JSBigIntCompareAbs(AA, BB) >= 0 then
  begin
    Result := SubAbs(AA, BB);
    if NA and (Result <> '0') then
      Result := '-' + Result;
  end
  else
  begin
    Result := SubAbs(BB, AA);
    if NB and (Result <> '0') then
      Result := '-' + Result;
  end;
end;

function JSBigIntSub(const A, B: UnicodeString): UnicodeString;
begin
  Result := JSBigIntAdd(A, JSBigIntNegate(B));
end;

function JSBigIntMul(const A, B: UnicodeString): UnicodeString;
var
  Neg: Boolean;
begin
  Neg := JSBigIntIsNegative(A) xor JSBigIntIsNegative(B);
  Result := MulAbs(AbsDigits(JSBigIntNormalize(A)),
    AbsDigits(JSBigIntNormalize(B)));
  if Neg and (Result <> '0') then
    Result := '-' + Result;
end;

function JSBigIntDiv(const A, B: UnicodeString): UnicodeString;
var
  AA, BB, Q, R: UnicodeString;
  Neg: Boolean;
begin
  AA := JSBigIntNormalize(A);
  BB := JSBigIntNormalize(B);
  Neg := JSBigIntIsNegative(AA) xor JSBigIntIsNegative(BB);
  DivModAbs(AbsDigits(AA), AbsDigits(BB), Q, R);
  if Neg and (Q <> '0') then
    Q := '-' + Q;
  Result := Q;
end;

function JSBigIntMod(const A, B: UnicodeString): UnicodeString;
var
  AA, BB, Q, R: UnicodeString;
  Neg: Boolean;
begin
  AA := JSBigIntNormalize(A);
  BB := JSBigIntNormalize(B);
  Neg := JSBigIntIsNegative(AA);
  DivModAbs(AbsDigits(AA), AbsDigits(BB), Q, R);
  if Neg and (R <> '0') then
    R := '-' + R;
  Result := R;
end;

function JSBigIntPow(const A, B: UnicodeString): UnicodeString;
var
  ExpStr, Base, Res: UnicodeString;
  Exp, E: Int64;
begin
  ExpStr := JSBigIntNormalize(B);
  if JSBigIntIsNegative(ExpStr) then
    raise EJSBigIntError.Create(biekRange, 'BigInt exponent must be non-negative');
  if not TryStrToInt64(UTF8Encode(ExpStr), Exp) or (Exp > 1000000) then
    raise EJSBigIntError.Create(biekRange, 'BigInt exponent is too large');
  Base := JSBigIntNormalize(A);
  Res := '1';
  E := Exp;
  while E > 0 do
  begin
    if Odd(E) then
      Res := JSBigIntMul(Res, Base);
    E := E shr 1;
    if E > 0 then
      Base := JSBigIntMul(Base, Base);
  end;
  Result := Res;
end;

function DecToBinAbs(const AValue: UnicodeString): UnicodeString;
var
  N, Q: UnicodeString;
  R: Integer;
begin
  N := NormalizeDigits(AValue);
  Result := '';
  while N <> '0' do
  begin
    DivModAbsSmall(N, 2, Q, R);
    Result := DigitChar(R) + Result;
    N := Q;
  end;
  if Result = '' then
    Result := '0';
end;

function BinToDec(const ABits: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := '0';
  for I := 1 to Length(ABits) do
  begin
    Result := AddAbs(AddAbs(Result, Result), DigitChar(Ord(ABits[I]) - Ord('0')));
  end;
end;

procedure DivModAbsSmall(const AValue: UnicodeString; ADivisor: Integer;
  out AQuotient: UnicodeString; out ARemainder: Integer);
var
  I, Cur, D: Integer;
begin
  SetLength(AQuotient, Length(AValue));
  ARemainder := 0;
  for I := 1 to Length(AValue) do
  begin
    Cur := ARemainder * 10 + DigitValue(AValue[I]);
    D := Cur div ADivisor;
    ARemainder := Cur mod ADivisor;
    AQuotient[I] := DigitChar(D);
  end;
  AQuotient := NormalizeDigits(AQuotient);
end;

procedure InvertBits(var ABits: UnicodeString);
var
  I: Integer;
begin
  for I := 1 to Length(ABits) do
    if ABits[I] = '0' then
      ABits[I] := '1'
    else
      ABits[I] := '0';
end;

// +1 в фиксированной ширине; переполнение по модулю 2^Width даёт нули.
// EN: +1 in a fixed width; overflow modulo 2^Width yields zeros.
procedure AddOneFixed(var ABits: UnicodeString; AWidth: Integer);
var
  I: Integer;
begin
  I := Length(ABits);
  while I >= 1 do
  begin
    if ABits[I] = '0' then
    begin
      ABits[I] := '1';
      Exit;
    end;
    ABits[I] := '0';
    Dec(I);
  end;
  ABits := UnicodeString(StringOfChar('0', AWidth));
end;

function ToTwos(const AValue: UnicodeString; AWidth: Int64): UnicodeString;
var
  Bits: UnicodeString;
  Neg: Boolean;
  W: Integer;
begin
  if (AWidth < 0) or (AWidth > JSBigIntMaxWidth) then
    raise EJSBigIntError.Create(biekRange, 'BigInt width is too large');
  W := Integer(AWidth);
  if W = 0 then
    Exit('');
  Neg := JSBigIntIsNegative(AValue);
  Bits := DecToBinAbs(AbsDigits(JSBigIntNormalize(AValue)));
  if Length(Bits) > W then
    Bits := Copy(Bits, Length(Bits) - W + 1, W)
  else if Length(Bits) < W then
    Bits := UnicodeString(StringOfChar('0', W - Length(Bits))) + Bits;
  if Neg then
  begin
    InvertBits(Bits);
    AddOneFixed(Bits, W);
  end;
  Result := Bits;
end;

function FromTwos(const ABits: UnicodeString): UnicodeString;
var
  Bits: UnicodeString;
begin
  if (ABits = '') or (ABits[1] = '0') then
    Exit(BinToDec(ABits));
  Bits := Copy(ABits, 1, Length(ABits));
  InvertBits(Bits);
  AddOneFixed(Bits, Length(Bits));
  Result := JSBigIntNegate(BinToDec(Bits));
end;

procedure CheckShift(AShift: Int64);
begin
  if AShift < 0 then
    raise EJSBigIntError.Create(biekRange, 'BigInt shift must be non-negative');
  if AShift > JSBigIntMaxWidth then
    raise EJSBigIntError.Create(biekRange, 'BigInt shift is too large');
end;

function Pow2(AShift: Int64): UnicodeString;
var
  Base, Res: UnicodeString;
  E: Int64;
begin
  Base := '2';
  Res := '1';
  E := AShift;
  while E > 0 do
  begin
    if Odd(E) then
      Res := MulAbs(Res, Base);
    E := E shr 1;
    if E > 0 then
      Base := MulAbs(Base, Base);
  end;
  Result := Res;
end;

function JSBigIntShl(const AValue: UnicodeString; AShift: Int64): UnicodeString;
var
  AA: UnicodeString;
  Neg: Boolean;
begin
  CheckShift(AShift);
  AA := JSBigIntNormalize(AValue);
  if (AShift = 0) or (AA = '0') then
    Exit(AA);
  Neg := JSBigIntIsNegative(AA);
  Result := MulAbs(AbsDigits(AA), Pow2(AShift));
  if Neg then
    Result := '-' + Result;
end;

function JSBigIntShr(const AValue: UnicodeString; AShift: Int64): UnicodeString;
var
  AA, Divisor, Q, R: UnicodeString;
  Neg: Boolean;
begin
  CheckShift(AShift);
  AA := JSBigIntNormalize(AValue);
  if (AShift = 0) or (AA = '0') then
    Exit(AA);
  if AShift > Int64(Length(AbsDigits(AA))) * 4 then
  begin
    if JSBigIntIsNegative(AA) then
      Exit('-1')
    else
      Exit('0');
  end;
  Neg := JSBigIntIsNegative(AA);
  Divisor := Pow2(AShift);
  DivModAbs(AbsDigits(AA), Divisor, Q, R);
  // BigInt >> — арифметический сдвиг, то есть floor(x / 2^shift).
  // EN: BigInt >> is an arithmetic shift, i.e. floor(x / 2^shift).
  if Neg and (R <> '0') then
    Q := AddAbs(Q, '1');
  if Neg and (Q <> '0') then
    Q := '-' + Q;
  Result := Q;
end;

function BitLengthAbs(const AValue: UnicodeString): Integer;
begin
  Result := Length(DecToBinAbs(AbsDigits(JSBigIntNormalize(AValue))));
  if Result < 1 then
    Result := 1;
end;

function BitwiseBinary(const A, B: UnicodeString;
  AOp: TJSBigIntBinaryOp): UnicodeString;
var
  AA, BB, BA, BBits, ResBits: UnicodeString;
  W, I, L: Integer;
begin
  AA := JSBigIntNormalize(A);
  BB := JSBigIntNormalize(B);
  W := BitLengthAbs(AA);
  L := BitLengthAbs(BB);
  if L > W then
    W := L;
  Inc(W, 2);
  BA := ToTwos(AA, W);
  BBits := ToTwos(BB, W);
  SetLength(ResBits, W);
  for I := 1 to W do
  begin
    if AOp = jbAnd then
      ResBits[I] := DigitChar(Ord(BA[I] = '1') and Ord(BBits[I] = '1'))
    else if AOp = jbOr then
      ResBits[I] := DigitChar(Ord(BA[I] = '1') or Ord(BBits[I] = '1'))
    else
      ResBits[I] := DigitChar(Ord(BA[I] = '1') xor Ord(BBits[I] = '1'));
  end;
  Result := FromTwos(ResBits);
end;

function JSBigIntNot(const AValue: UnicodeString): UnicodeString;
begin
  Result := JSBigIntSub(JSBigIntNegate(AValue), '1');
end;

function JSBigIntBinary(const A, B: UnicodeString;
  AOp: TJSBigIntBinaryOp): UnicodeString;
var
  Shift: Int64;
  S: UnicodeString;
begin
  case AOp of
    jbAdd: Result := JSBigIntAdd(A, B);
    jbSub: Result := JSBigIntSub(A, B);
    jbMul: Result := JSBigIntMul(A, B);
    jbDiv: Result := JSBigIntDiv(A, B);
    jbMod: Result := JSBigIntMod(A, B);
    jbPow: Result := JSBigIntPow(A, B);
    jbAnd, jbOr, jbXor: Result := BitwiseBinary(A, B, AOp);
    jbShl, jbShr:
      begin
        S := JSBigIntNormalize(B);
        if JSBigIntIsNegative(S) then
        begin
          // Отрицательный сдвиг меняет направление операции (BigInt::leftShift/rightShift).
          // EN: A negative shift reverses the operation direction.
          if not TryStrToInt64(UTF8Encode(AbsDigits(S)), Shift) then
            raise EJSBigIntError.Create(biekRange, 'BigInt shift is too large');
          if AOp = jbShl then
            Result := JSBigIntShr(A, Shift)
          else
            Result := JSBigIntShl(A, Shift);
        end
        else
        begin
          if not TryStrToInt64(UTF8Encode(S), Shift) then
            raise EJSBigIntError.Create(biekRange, 'BigInt shift is too large');
          if AOp = jbShl then
            Result := JSBigIntShl(A, Shift)
          else
            Result := JSBigIntShr(A, Shift);
        end;
      end;
  else
    raise EJSBigIntError.Create(biekType, 'Unsupported BigInt operation');
  end;
end;

function JSBigIntAsUintN(ABits: Int64; const AValue: UnicodeString): UnicodeString;
var
  V, Bits: UnicodeString;
begin
  if ABits < 0 then
    raise EJSBigIntError.Create(biekRange, 'BigInt width must be non-negative');
  V := JSBigIntNormalize(AValue);
  if ABits = 0 then
    Exit('0');
  if ABits > JSBigIntMaxWidth then
  begin
    if not JSBigIntIsNegative(V) then
      Exit(V);
    raise EJSBigIntError.Create(biekRange, 'BigInt width is too large');
  end;
  Bits := ToTwos(V, ABits);
  Result := BinToDec(Bits);
end;

function JSBigIntAsIntN(ABits: Int64; const AValue: UnicodeString): UnicodeString;
var
  V, Bits: UnicodeString;
begin
  if ABits < 0 then
    raise EJSBigIntError.Create(biekRange, 'BigInt width must be non-negative');
  V := JSBigIntNormalize(AValue);
  if ABits = 0 then
    Exit('0');
  if (ABits > JSBigIntMaxWidth) and
    (BitLengthAbs(V) + 1 <= ABits) then
    Exit(V);
  if ABits > JSBigIntMaxWidth then
    raise EJSBigIntError.Create(biekRange, 'BigInt width is too large');
  Bits := ToTwos(V, ABits);
  Result := FromTwos(Bits);
end;

function JSBigIntParseString(const AText: UnicodeString): UnicodeString;
var
  T, Digits, BaseValue: UnicodeString;
  Neg, HasSign: Boolean;
  Radix, I, D: Integer;
begin
  T := TrimJS(AText);
  if T = '' then
    Exit('0');
  Neg := False;
  HasSign := False;
  if (T[1] = '+') or (T[1] = '-') then
  begin
    HasSign := True;
    Neg := T[1] = '-';
    Delete(T, 1, 1);
  end;
  if T = '' then
    raise EJSBigIntError.Create(biekSyntax, 'Cannot convert string to BigInt');
  Radix := 10;
  if (Length(T) >= 2) and (T[1] = '0') then
  begin
    case T[2] of
      'x', 'X': begin Radix := 16; Delete(T, 1, 2); end;
      'o', 'O': begin Radix := 8; Delete(T, 1, 2); end;
      'b', 'B': begin Radix := 2; Delete(T, 1, 2); end;
    end;
    if (Radix <> 10) and HasSign then
      raise EJSBigIntError.Create(biekSyntax,
        'Cannot convert string to BigInt');
  end;
  if T = '' then
    raise EJSBigIntError.Create(biekSyntax, 'Cannot convert string to BigInt');
  for I := 1 to Length(T) do
  begin
    D := DigitForRadix(T[I]);
    if (D < 0) or (D >= Radix) then
      raise EJSBigIntError.Create(biekSyntax,
        'Cannot convert string to BigInt');
  end;
  BaseValue := '0';
  for I := 1 to Length(T) do
  begin
    D := DigitForRadix(T[I]);
    BaseValue := AddAbs(MulAbs(BaseValue, UnicodeString(IntToStr(Radix))),
      UnicodeString(IntToStr(D)));
  end;
  Digits := NormalizeDigits(BaseValue);
  if Neg and (Digits <> '0') then
    Result := '-' + Digits
  else
    Result := Digits;
end;

function JSBigIntTryParseString(const AText: UnicodeString;
  out AValue: UnicodeString): Boolean;
begin
  try
    AValue := JSBigIntParseString(AText);
    Result := True;
  except
    on EJSBigIntError do
    begin
      AValue := '0';
      Result := False;
    end;
  end;
end;

function JSBigIntFromInt64(const AValue: Int64): UnicodeString;
begin
  Result := UnicodeString(IntToStr(AValue));
end;

function JSBigIntFromDouble(const AValue: Double): UnicodeString;
var
  X, M: Extended;
  E, Exp: Integer;
  Mant: Int64;
  Neg: Boolean;
begin
  if IsNaN(AValue) or IsInfinite(AValue) or (Frac(AValue) <> 0) then
    raise EJSBigIntError.Create(biekRange, 'Cannot convert number to BigInt');
  if AValue = 0 then
    Exit('0');
  Neg := AValue < 0;
  X := Abs(AValue);
  Frexp(X, M, E);
  Mant := Round(M * 9007199254740992.0);
  Exp := E - 53;
  if Exp >= 0 then
    Result := JSBigIntShl(UnicodeString(IntToStr(Mant)), Exp)
  else
  begin
    Result := JSBigIntShr(UnicodeString(IntToStr(Mant)), -Exp);
  end;
  if Neg and (Result <> '0') then
    Result := '-' + Result;
end;

// Преобразует двоичную строку (не более 53 бит) в целое без знака.
// EN: Converts a binary string of at most 53 bits to an unsigned integer.
function BinToUInt53(const ABits: UnicodeString): Int64;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(ABits) do
    Result := (Result shl 1) or Int64(Ord(ABits[I]) - Ord('0'));
end;

// Точная конверсия BigInt→Double: берём значащие биты, округляем top-53
// бита к ближайшему чётному, переполнение даёт ±Infinity.
// EN: Exact BigInt→Double conversion with round-to-nearest-even of the top 53
// bits and overflow to ±Infinity.
function JSBigIntToDouble(const AValue: UnicodeString): Double;
var
  S, Bits: UnicodeString;
  Neg: Boolean;
  L, Shift, I: Integer;
  M: Int64;
  RoundUp, Sticky: Boolean;
begin
  S := JSBigIntNormalize(AValue);
  if S = '0' then
    Exit(0.0);
  Neg := JSBigIntIsNegative(S);
  S := AbsDigits(S);
  // 310 и более десятичных цифр заведомо больше 2^1024.
  // EN: 310+ decimal digits are certainly greater than 2^1024.
  if Length(S) > 309 then
  begin
    if Neg then
      Exit(NegInfinity)
    else
      Exit(Infinity);
  end;
  Bits := DecToBinAbs(S);
  L := Length(Bits);
  if L > 1024 then
  begin
    if Neg then
      Exit(NegInfinity)
    else
      Exit(Infinity);
  end;
  if L <= 53 then
  begin
    M := BinToUInt53(Bits);
    Result := Ldexp(Double(M), 0);
  end
  else
  begin
    Shift := L - 53;
    M := BinToUInt53(Copy(Bits, 1, 53));
    RoundUp := Bits[54] = '1';
    Sticky := False;
    for I := 55 to L do
      if Bits[I] = '1' then
      begin
        Sticky := True;
        Break;
      end;
    if RoundUp and (Sticky or Odd(M)) then
      Inc(M);
    // Округление могло перенести мантиссу в следующий разряд.
    // EN: Rounding may carry the mantissa into the next exponent.
    if M = (Int64(1) shl 53) then
    begin
      M := M shr 1;
      Inc(Shift);
    end;
    // Максимальная конечная экспонента — 1023, то есть shift <= 971.
    // EN: The maximum finite exponent is 1023, i.e. shift <= 971.
    if Shift > 971 then
    begin
      if Neg then
        Exit(NegInfinity)
      else
        Exit(Infinity);
    end;
    Result := Ldexp(Double(M), Shift);
  end;
  if Neg then
    Result := -Result;
end;

function JSBigIntToStringRadix(const AValue: UnicodeString;
  ARadix: Integer): UnicodeString;
var
  N, Q, Digits: UnicodeString;
  R: Integer;
  Neg: Boolean;
begin
  if (ARadix < 2) or (ARadix > 36) then
    raise EJSBigIntError.Create(biekRange, 'Invalid radix');
  N := JSBigIntNormalize(AValue);
  if (ARadix = 10) or (N = '0') then
    Exit(N);
  Neg := JSBigIntIsNegative(N);
  N := AbsDigits(N);
  Digits := '';
  while N <> '0' do
  begin
    DivModAbsSmall(N, ARadix, Q, R);
    if R < 10 then
      Digits := DigitChar(R) + Digits
    else
      Digits := WideChar(Ord('a') + R - 10) + Digits;
    N := Q;
  end;
  if Neg then
    Result := '-' + Digits
  else
    Result := Digits;
end;

end.
