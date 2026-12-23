#!/usr/bin/env python3
"""Generate src/jsintldata.pas for the C4b/W6 Intl locale subset.

The table remains intentionally small: NumberFormat separators/currency
placement, DateTimeFormat short patterns, plural categories, practical plural
rule metadata evaluator (n/i/v/w/f/t/c/e operands, in/within), JSON collation
metadata support and display-name forms (one/few/many/other) for the seven
supported currencies. Values are the curated CLDR 44 (ICU 74.2) subset for
en-US, ru-RU, de-DE, fr-FR, tr-TR and be-BY; full CLDR is out of scope.
Non-ASCII literals are emitted as #$XXXX escapes so FPC's narrow source
encoding cannot corrupt them.
"""
from pathlib import Path

LOCALES = [{'name': 'en-US', 'decimal': '.', 'group': ',', 'percent': '%', 'percent_space': False, 'percent_before': False, 'currency_after': False, 'currency_space': False, 'order': 'idoMDY', 'date_sep': '/', 'datetime_sep': ', ', 'hour12': True, 'am': 'AM', 'pm': 'PM'}, {'name': 'ru-RU', 'decimal': ',', 'group': '#$00A0', 'percent': '%', 'percent_space': True, 'percent_before': False, 'currency_after': True, 'currency_space': True, 'order': 'idoDMY', 'date_sep': '.', 'datetime_sep': ', ', 'hour12': False, 'am': 'AM', 'pm': 'PM'}, {'name': 'de-DE', 'decimal': ',', 'group': '.', 'percent': '%', 'percent_space': True, 'percent_before': False, 'currency_after': True, 'currency_space': True, 'order': 'idoDMY', 'date_sep': '.', 'datetime_sep': ', ', 'hour12': False, 'am': 'AM', 'pm': 'PM'}, {'name': 'fr-FR', 'decimal': ',', 'group': '#$202F', 'percent': '%', 'percent_space': True, 'percent_before': False, 'currency_after': True, 'currency_space': True, 'order': 'idoDMY', 'date_sep': '/', 'datetime_sep': ' ', 'hour12': False, 'am': 'AM', 'pm': 'PM'}, {'name': 'tr-TR', 'decimal': ',', 'group': '.', 'percent': '%', 'percent_space': False, 'percent_before': True, 'currency_after': False, 'currency_space': False, 'order': 'idoDMY', 'date_sep': '.', 'datetime_sep': ' ', 'hour12': False, 'am': 'ÖÖ', 'pm': 'ÖS'}, {'name': 'be-BY', 'decimal': ',', 'group': '#$00A0', 'percent': '%', 'percent_space': True, 'percent_before': False, 'currency_after': True, 'currency_space': True, 'order': 'idoDMY', 'date_sep': '.', 'datetime_sep': ', ', 'hour12': False, 'am': 'AM', 'pm': 'PM'}]

CURRENCIES = {'en-US': {'USD': ('US dollar', '', 'US dollars'), 'EUR': ('euro', '', 'euros'), 'RUB': ('Russian ruble', '', 'Russian rubles'), 'GBP': ('British pound', '', 'British pounds'), 'JPY': ('Japanese yen', '', 'Japanese yen'), 'TRY': ('Turkish lira', '', 'Turkish liras'), 'BYN': ('Belarusian ruble', '', 'Belarusian rubles')}, 'ru-RU': {'USD': ('доллар США', 'доллара США', 'долларов США'), 'EUR': ('евро', 'евро', 'евро'), 'RUB': ('российский рубль', 'российских рубля', 'российских рублей'), 'GBP': ('британский фунт стерлингов', 'британских фунта стерлингов', 'британских фунтов стерлингов'), 'JPY': ('японская иена', 'японские иены', 'японских иен'), 'TRY': ('турецкая лира', 'турецкие лиры', 'турецких лир'), 'BYN': ('белорусский рубль', 'белорусских рубля', 'белорусских рублей')}, 'de-DE': {'USD': ('US-Dollar', '', 'US-Dollar'), 'EUR': ('Euro', '', 'Euro'), 'RUB': ('Russischer Rubel', '', 'Russische Rubel'), 'GBP': ('Britisches Pfund', '', 'Britische Pfund'), 'JPY': ('Japanischer Yen', '', 'Japanische Yen'), 'TRY': ('Türkische Lira', '', 'Türkische Lira'), 'BYN': ('Belarussischer Rubel', '', 'Belarussische Rubel')}, 'fr-FR': {'USD': ('dollar des États-Unis', '', 'dollars des États-Unis'), 'EUR': ('euro', '', 'euros'), 'RUB': ('rouble russe', '', 'roubles russes'), 'GBP': ('livre sterling', '', 'livres sterling'), 'JPY': ('yen japonais', '', 'yens japonais'), 'TRY': ('livre turque', '', 'livres turques'), 'BYN': ('rouble biélorusse', '', 'roubles biélorusses')}, 'tr-TR': {'USD': ('ABD Doları', '', 'ABD Doları'), 'EUR': ('Euro', '', 'Euro'), 'RUB': ('Rus Rublesi', '', 'Rus Rublesi'), 'GBP': ('İngiliz Sterlini', '', 'İngiliz Sterlini'), 'JPY': ('Japon Yeni', '', 'Japon Yeni'), 'TRY': ('Türk Lirası', '', 'Türk Lirası'), 'BYN': ('Belarus Rublesi', '', 'Belarus Rublesi')}, 'be-BY': {'USD': ('долар ЗША', 'долары ЗША', 'долараў ЗША'), 'EUR': ('еўра', 'еўра', 'еўра'), 'RUB': ('расійскі рубель', 'расійскія рублі', 'расійскіх рублёў'), 'GBP': ('брытанскі фунт стэрлінгаў', 'брытанскія фунты стэрлінгаў', 'брытанскіх фунтаў стэрлінгаў'), 'JPY': ('японская іена', 'японскія іены', 'японскіх іен'), 'TRY': ('турэцкая ліра', 'турэцкія ліры', 'турэцкіх лір'), 'BYN': ('беларускі рубель', 'беларускія рублі', 'беларускіх рублёў')}}

CODES = ['USD', 'EUR', 'RUB', 'GBP', 'JPY', 'TRY', 'BYN']
CURRENCY_LOCALES = ['en-US', 'ru-RU', 'de-DE', 'fr-FR', 'tr-TR', 'be-BY']

CURRENCY_OTHER = {
    'ru-RU': {
        'USD': 'доллара США',
        'EUR': 'евро',
        'RUB': 'российского рубля',
        'GBP': 'британского фунта стерлингов',
        'JPY': 'японской иены',
        'TRY': 'турецкой лиры',
        'BYN': 'белорусского рубля',
    },
    'be-BY': {
        'USD': 'долара ЗША',
        'EUR': 'еўра',
        'RUB': 'расійскага рубля',
        'GBP': 'брытанскага фунта стэрлінгаў',
        'JPY': 'японскай іены',
        'TRY': 'турэцкай ліры',
        'BYN': 'беларускага рубля',
    },
}


def pstr(value: str) -> str:
    if value.startswith("#$"):
        return value
    if all(ord(c) < 128 for c in value):
        return "'" + value.replace("'", "''") + "'"
    parts = []
    buf = ""
    for c in value:
        if ord(c) < 128:
            buf += c
        else:
            if buf:
                parts.append("'" + buf.replace("'", "''") + "'")
                buf = ""
            code = ord(c)
            if code <= 0xFFFF:
                parts.append(f"#${code:04X}")
            else:
                code -= 0x10000
                hi = 0xD800 + (code >> 10)
                lo = 0xDC00 + (code & 0x3FF)
                parts.append(f"#${hi:04X}#${lo:04X}")
    if buf:
        parts.append("'" + buf.replace("'", "''") + "'")
    return "".join(parts)


TAIL = r"""function IntlLocaleDataFor(const ALocale: UnicodeString): TIntlLocaleData;
var
  I: Integer;
begin
  for I := 0 to High(INTL_LOCALES) do
    if SameText(INTL_LOCALES[I].Name, ALocale) then
      Exit(INTL_LOCALES[I]);
  Result := INTL_LOCALES[0];
end;

function IntlLocaleSupported(const ALocale: UnicodeString): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(INTL_LOCALES) do
    if SameText(INTL_LOCALES[I].Name, ALocale) then
      Exit(True);
  Result := False;
end;

function IntlCanonicalSupportedLocale(const ALocale: UnicodeString): UnicodeString;
var
  L: UnicodeString;
begin
  L := LowerCase(StringReplace(ALocale, '_', '-', [rfReplaceAll]));
  if (L = 'en') or (L = 'root') or (L = 'en-us') then
    Exit('en-US');
  if L = 'ru' then Exit('ru-RU');
  if L = 'de' then Exit('de-DE');
  if L = 'fr' then Exit('fr-FR');
  if L = 'tr' then Exit('tr-TR');
  if L = 'be' then Exit('be-BY');
  if IntlLocaleSupported(ALocale) then
    Exit(ALocale);
  Result := 'en-US';
end;

function IntlCurrencySymbol(const ACode: UnicodeString): UnicodeString;
begin
  if ACode = 'USD' then Result := '$'
  else if ACode = 'EUR' then Result := #$20AC
  else if ACode = 'RUB' then Result := #$20BD
  else if ACode = 'GBP' then Result := #$00A3
  else if ACode = 'JPY' then Result := #$00A5
  else if ACode = 'TRY' then Result := #$20BA
  else if ACode = 'BYN' then Result := 'Br'
  else Result := ACode;
end;

type
  TIntlOperands = record
    Valid: Boolean;
    N: Double;
    I: Int64;
    V: Integer;
    W: Integer;
    F: Int64;
    T: Int64;
    C: Int64;
    E: Int64;
    IsInteger: Boolean;
  end;

// Операнды CLDR для Double: n/i/v/w/f/t/c/e; AVisibleDigits задаёт
// видимое число дробных разрядов (из форматирования/опций), -1 — из значения.
// EN: CLDR plural operands for a Double; AVisibleDigits overrides visible
// fraction digits (-1 = derive from the value).
function IntlComputeNumberOperands(AValue: Double; AVisibleDigits: Integer;
  out AOps: TIntlOperands): Boolean;
var
  AbsV: Double;
  S, Frac: string;
  P, I, Digits, VLen: Integer;
  FS2: TFormatSettings;
  FracVal: Int64;
begin
  FillChar(AOps, SizeOf(AOps), 0);
  AbsV := Abs(AValue);
  AOps.N := AbsV;
  if IsNaN(AbsV) or IsInfinite(AbsV) then
  begin
    AOps.Valid := False;
    Exit(False);
  end;
  AOps.Valid := True;
  if AbsV >= 9.0e18 then
    AOps.I := High(Int64)
  else
    AOps.I := Trunc(AbsV);
  if AbsV >= 9.0e18 then
    AOps.IsInteger := True
  else
    AOps.IsInteger := AbsV = Trunc(AbsV);
  FS2 := DefaultFormatSettings;
  FS2.DecimalSeparator := '.';
  S := FormatFloat('0.###############', AbsV, FS2);
  P := Pos('.', S);
  if P > 0 then
    Frac := Copy(S, P + 1, Length(S) - P)
  else
    Frac := '';
  while (Length(Frac) > 0) and (Frac[Length(Frac)] = '0') do
    Delete(Frac, Length(Frac), 1);
  Digits := Length(Frac);
  AOps.W := Digits;
  if Digits > 18 then
  begin
    Frac := Copy(Frac, 1, 18);
    Digits := 18;
    AOps.W := 18;
  end;
  VLen := Digits;
  if AVisibleDigits > VLen then
    VLen := AVisibleDigits;
  AOps.V := VLen;
  if Digits = 0 then
  begin
    AOps.T := 0;
    AOps.F := 0;
  end
  else
  begin
    if TryStrToInt64(Frac, FracVal) then
      AOps.T := FracVal
    else
      AOps.T := 0;
    AOps.F := AOps.T;
    for I := Digits to AOps.V - 1 do
    begin
      if AOps.F <= High(Int64) div 10 then
        AOps.F := AOps.F * 10
      else
        Break;
    end;
  end;
  AOps.C := 0;
  AOps.E := 0;
  Result := True;
end;

// CLDR cardinal/ordinal categories for the selected locales. AVisibleDigits
// allows formatted/option-based visible fraction digits (e.g. 1.00 -> v=2).
function IntlPluralCategoryEx(const ALocale: UnicodeString; AValue: Double;
  AOrdinal: Boolean; AVisibleDigits: Integer): UnicodeString;
var
  Ops: TIntlOperands;
  I, Mod10, Mod100: Int64;
begin
  if not IntlComputeNumberOperands(AValue, AVisibleDigits, Ops) then
    Exit('other');
  I := Ops.I;
  Mod10 := I mod 10;
  Mod100 := I mod 100;
  if AOrdinal then
  begin
    if SameText(ALocale, 'be-BY') then
    begin
      if Ops.IsInteger and (Mod10 >= 2) and (Mod10 <= 4) and
        ((Mod100 < 12) or (Mod100 > 14)) then
        Exit('few');
      Exit('other');
    end;
    // en-US and fallback for loaded locales without ordinal metadata.
    if Ops.IsInteger and (Mod10 = 1) and (Mod100 <> 11) then Exit('one');
    if Ops.IsInteger and (Mod10 = 2) and (Mod100 <> 12) then Exit('two');
    if Ops.IsInteger and (Mod10 = 3) and (Mod100 <> 13) then Exit('few');
    Exit('other');
  end;
  if SameText(ALocale, 'ru-RU') then
  begin
    if (Ops.V = 0) and (Mod10 = 1) and (Mod100 <> 11) then Exit('one');
    if (Ops.V = 0) and (Mod10 >= 2) and (Mod10 <= 4) and
      ((Mod100 < 12) or (Mod100 > 14)) then Exit('few');
    if (Ops.V = 0) and ((Mod10 = 0) or (Mod10 >= 5) or
      ((Mod100 >= 11) and (Mod100 <= 14))) then Exit('many');
    Exit('other');
  end;
  if SameText(ALocale, 'fr-FR') then
  begin
    if (I = 0) or (I = 1) then Exit('one');
    Exit('other');
  end;
  if SameText(ALocale, 'tr-TR') then
  begin
    if Ops.N = 1 then Exit('one');
    Exit('other');
  end;
  if SameText(ALocale, 'be-BY') then
  begin
    if not Ops.IsInteger then Exit('other');
    if (Mod10 = 1) and (Mod100 <> 11) then Exit('one');
    if (Mod10 >= 2) and (Mod10 <= 4) and
      ((Mod100 < 12) or (Mod100 > 14)) then Exit('few');
    Exit('many');
  end;
  // en-US, de-DE and fallback for loaded locales without metadata.
  if Ops.IsInteger and (I = 1) and (Ops.V = 0) then Exit('one');
  Result := 'other';
end;

function IntlPluralCategory(const ALocale: UnicodeString; AValue: Double;
  AOrdinal: Boolean): UnicodeString;
begin
  Result := IntlPluralCategoryEx(ALocale, AValue, AOrdinal, -1);
end;

// ---- Практический evaluator plural-правил (подмножество CLDR) ----
// Поддерживаются операнды n/i/v/w/f/t, %/mod, =/!=/<>/</>/<=/>=,
// in/not in/within, диапазоны a..b, and/or/not и скобки. Это не полный
// CLDR-парсер, а достаточное практическое подмножество для метаданных
// JSON-локалей.
// EN: Practical CLDR-subset plural-rule evaluator (operands n/i/v/w/f/t,
// %/mod, comparisons, in/not in/within, ranges, and/or/not, parentheses).

function IntlPluralCategoryName(ACategory: TIntlPluralCategory): UnicodeString;
begin
  case ACategory of
    ipcZero: Result := 'zero';
    ipcOne: Result := 'one';
    ipcTwo: Result := 'two';
    ipcFew: Result := 'few';
    ipcMany: Result := 'many';
  else
    Result := 'other';
  end;
end;

function IntlPluralRuleSetDefined(const ARules: TIntlPluralRuleSet): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(ARules) do
    if ARules[I].Enabled and (Trim(ARules[I].Condition) <> '') then
      Exit(True);
  Result := False;
end;

type
  TIntlOperandValue = record
    IsInt: Boolean;
    IVal: Int64;
    DVal: Double;
  end;

  TIntlPluralParser = class
  private
    FS: UnicodeString;
    FP: Integer;
    FValue: Double;
    FVisibleOverride: Integer;
    FIntPart: Int64;
    FVisibleDigits: Integer;
    FTrimmedDigits: Integer;
    FFracDigits: Int64;
    FTrimmedFracDigits: Int64;
    FCompactExponent: Int64;
    FExponent: Int64;
    FIsInteger: Boolean;
    FValid: Boolean;
    procedure SkipWs;
    function Peek: WideChar;
    function IsIdentChar(C: WideChar): Boolean;
    function MatchWord(const AWord: UnicodeString): Boolean;
    function MatchLiteral(const AText: UnicodeString): Boolean;
    function MatchChar(C: WideChar): Boolean;
    function ParseNumber(out AVal: Double; out AIsInt: Boolean): Boolean;
    procedure ParseOperand(out AVal: TIntlOperandValue);
    procedure ApplyMod(const ALeft, ARight: TIntlOperandValue;
      out AResult: TIntlOperandValue);
    function CompareOperands(const ALeft, ARight: TIntlOperandValue): Integer;
    function ParseValueList(const ALeft: TIntlOperandValue;
      AWithin: Boolean): Boolean;
    function ParseRelation: Boolean;
    function ParsePrimary: Boolean;
    function ParseNot: Boolean;
    function ParseAnd: Boolean;
    function ParseOr: Boolean;
    procedure PrepareOperands;
  public
    constructor Create(const ACondition: UnicodeString; AValue: Double;
      AVisibleDigits: Integer);
    function Evaluate: Boolean;
    property Valid: Boolean read FValid;
  end;

constructor TIntlPluralParser.Create(const ACondition: UnicodeString;
  AValue: Double; AVisibleDigits: Integer);
begin
  inherited Create;
  FS := ACondition;
  FP := 1;
  FValue := AValue;
  FVisibleOverride := AVisibleDigits;
  FValid := True;
  FIntPart := 0;
  FVisibleDigits := 0;
  FTrimmedDigits := 0;
  FFracDigits := 0;
  FTrimmedFracDigits := 0;
  FCompactExponent := 0;
  FExponent := 0;
  FIsInteger := False;
  PrepareOperands;
end;

procedure TIntlPluralParser.SkipWs;
begin
  while (FP <= Length(FS)) and (FS[FP] in [' ', #9, #10, #13]) do
    Inc(FP);
end;

function TIntlPluralParser.Peek: WideChar;
begin
  if FP <= Length(FS) then
    Result := FS[FP]
  else
    Result := #0;
end;

function TIntlPluralParser.IsIdentChar(C: WideChar): Boolean;
begin
  Result := (C in ['a'..'z', 'A'..'Z', '0'..'9', '_']);
end;

function TIntlPluralParser.MatchWord(const AWord: UnicodeString): Boolean;
var
  Start, Len: Integer;
  NextC: WideChar;
begin
  SkipWs;
  Start := FP;
  Len := Length(AWord);
  if (FP + Len - 1 > Length(FS)) then
    Exit(False);
  if not SameText(Copy(FS, FP, Len), AWord) then
    Exit(False);
  if (FP + Len <= Length(FS)) then
  begin
    NextC := FS[FP + Len];
    if IsIdentChar(NextC) then
      Exit(False);
  end;
  FP := Start + Len;
  Result := True;
end;

function TIntlPluralParser.MatchLiteral(const AText: UnicodeString): Boolean;
begin
  SkipWs;
  if Copy(FS, FP, Length(AText)) <> AText then
    Exit(False);
  Inc(FP, Length(AText));
  Result := True;
end;

function TIntlPluralParser.MatchChar(C: WideChar): Boolean;
begin
  SkipWs;
  if (FP <= Length(FS)) and (FS[FP] = C) then
  begin
    Inc(FP);
    Exit(True);
  end;
  Result := False;
end;

function TIntlPluralParser.ParseNumber(out AVal: Double;
  out AIsInt: Boolean): Boolean;
var
  Start: Integer;
  S: string;
  I64: Int64;
  FS2: TFormatSettings;
begin
  SkipWs;
  Start := FP;
  while (FP <= Length(FS)) and (FS[FP] in ['0'..'9']) do
    Inc(FP);
  if FP = Start then
  begin
    FValid := False;
    AVal := 0;
    AIsInt := False;
    Exit(False);
  end;
  AIsInt := True;
  if (FP <= Length(FS)) and (FS[FP] = '.') and (FP < Length(FS)) and
    (FS[FP + 1] in ['0'..'9']) then
  begin
    AIsInt := False;
    Inc(FP);
    while (FP <= Length(FS)) and (FS[FP] in ['0'..'9']) do
      Inc(FP);
  end;
  S := AnsiString(Copy(FS, Start, FP - Start));
  if AIsInt then
  begin
    if not TryStrToInt64(S, I64) then
    begin
      AIsInt := False;
      FS2 := DefaultFormatSettings;
      FS2.DecimalSeparator := '.';
      if not TryStrToFloat(S, AVal, FS2) then
      begin
        FValid := False;
        Exit(False);
      end;
    end
    else
      AVal := I64;
  end
  else
  begin
    FS2 := DefaultFormatSettings;
    FS2.DecimalSeparator := '.';
    if not TryStrToFloat(S, AVal, FS2) then
    begin
      FValid := False;
      Exit(False);
    end;
  end;
  Result := True;
end;

procedure TIntlPluralParser.PrepareOperands;
var
  Ops: TIntlOperands;
begin
  if not IntlComputeNumberOperands(FValue, FVisibleOverride, Ops) then
  begin
    FIntPart := 0;
    FVisibleDigits := 0;
    FTrimmedDigits := 0;
    FFracDigits := 0;
    FTrimmedFracDigits := 0;
    FCompactExponent := 0;
    FExponent := 0;
    FIsInteger := False;
    Exit;
  end;
  FIntPart := Ops.I;
  FVisibleDigits := Ops.V;
  FTrimmedDigits := Ops.W;
  FFracDigits := Ops.F;
  FTrimmedFracDigits := Ops.T;
  FCompactExponent := Ops.C;
  FExponent := Ops.E;
  FIsInteger := Ops.IsInteger;
end;

procedure TIntlPluralParser.ParseOperand(out AVal: TIntlOperandValue);
var
  D: Double;
  IsInt: Boolean;
begin
  AVal.IsInt := False;
  AVal.IVal := 0;
  AVal.DVal := 0;
  SkipWs;
  if MatchWord('n') then
  begin
    AVal.DVal := Abs(FValue);
    AVal.IsInt := FIsInteger;
    if FIsInteger then
      AVal.IVal := FIntPart
    else
      AVal.IVal := Trunc(Abs(FValue));
  end
  else if MatchWord('i') then
  begin
    AVal.IVal := FIntPart;
    AVal.DVal := FIntPart;
    AVal.IsInt := True;
  end
  else if MatchWord('v') then
  begin
    AVal.IVal := FVisibleDigits;
    AVal.DVal := FVisibleDigits;
    AVal.IsInt := True;
  end
  else if MatchWord('w') then
  begin
    AVal.IVal := FTrimmedDigits;
    AVal.DVal := FTrimmedDigits;
    AVal.IsInt := True;
  end
  else if MatchWord('f') then
  begin
    AVal.IVal := FFracDigits;
    AVal.DVal := FFracDigits;
    AVal.IsInt := True;
  end
  else if MatchWord('t') then
  begin
    AVal.IVal := FTrimmedFracDigits;
    AVal.DVal := FTrimmedFracDigits;
    AVal.IsInt := True;
  end
  else if MatchWord('c') then
  begin
    AVal.IVal := FCompactExponent;
    AVal.DVal := FCompactExponent;
    AVal.IsInt := True;
  end
  else if MatchWord('e') then
  begin
    AVal.IVal := FExponent;
    AVal.DVal := FExponent;
    AVal.IsInt := True;
  end
  else if not ParseNumber(D, IsInt) then
  begin
    FValid := False;
    Exit;
  end
  else
  begin
    AVal.DVal := D;
    AVal.IsInt := IsInt;
    AVal.IVal := Trunc(D);
  end;
end;

procedure TIntlPluralParser.ApplyMod(const ALeft, ARight: TIntlOperandValue;
  out AResult: TIntlOperandValue);
var
  R: Double;
begin
  AResult := ALeft;
  if ARight.IsInt then
    R := ARight.IVal
  else
    R := ARight.DVal;
  if R = 0 then
  begin
    FValid := False;
    Exit;
  end;
  if ALeft.IsInt and ARight.IsInt then
  begin
    AResult.IVal := ALeft.IVal mod ARight.IVal;
    AResult.DVal := AResult.IVal;
    AResult.IsInt := True;
  end
  else
  begin
    AResult.IsInt := False;
    if ALeft.IsInt then
      AResult.DVal := ALeft.IVal - Floor(ALeft.IVal / R) * R
    else
      AResult.DVal := ALeft.DVal - Floor(ALeft.DVal / R) * R;
  end;
end;

function TIntlPluralParser.CompareOperands(const ALeft,
  ARight: TIntlOperandValue): Integer;
var
  L, R: Double;
begin
  if ALeft.IsInt and ARight.IsInt then
  begin
    if ALeft.IVal < ARight.IVal then Exit(-1);
    if ALeft.IVal > ARight.IVal then Exit(1);
    Exit(0);
  end;
  if ALeft.IsInt then L := ALeft.IVal else L := ALeft.DVal;
  if ARight.IsInt then R := ARight.IVal else R := ARight.DVal;
  if L < R then Exit(-1);
  if L > R then Exit(1);
  Result := 0;
end;

// AWithin=False (in/not in) допускает только целое значение ALeft;
// AWithin=True (within/not within) сравнивает и дробные значения.
// EN: in/not in require an integer operand; within/not within include fractions.
function TIntlPluralParser.ParseValueList(
  const ALeft: TIntlOperandValue; AWithin: Boolean): Boolean;
var
  LowD, HighD: Double;
  LowInt, HighInt, HasRange, Match: Boolean;
  LowV, HighV: TIntlOperandValue;
begin
  Result := False;
  if not FValid then
    Exit;
  Match := False;
  repeat
    if not ParseNumber(LowD, LowInt) then
      Exit(False);
    LowV.IsInt := LowInt;
    LowV.IVal := Trunc(LowD);
    LowV.DVal := LowD;
    HasRange := False;
    HighD := LowD;
    HighInt := LowInt;
    SkipWs;
    if (FP < Length(FS)) and (FS[FP] = '.') and (FS[FP + 1] = '.') then
    begin
      Inc(FP, 2);
      HasRange := True;
      if not ParseNumber(HighD, HighInt) then
        Exit(False);
    end;
    HighV.IsInt := HighInt;
    HighV.IVal := Trunc(HighD);
    HighV.DVal := HighD;
    if AWithin or ALeft.IsInt then
    begin
      if HasRange then
      begin
        if (CompareOperands(ALeft, LowV) >= 0) and
          (CompareOperands(ALeft, HighV) <= 0) then
          Match := True;
      end
      else if CompareOperands(ALeft, LowV) = 0 then
        Match := True;
    end;
    SkipWs;
  until not MatchChar(',');
  Result := Match;
end;

function TIntlPluralParser.ParseRelation: Boolean;
var
  Left, Right, ModResult: TIntlOperandValue;
  Cmp, Op: Integer;
  Match: Boolean;
  Negate: Boolean;
begin
  ParseOperand(Left);
  if not FValid then
    Exit(False);
  SkipWs;
  if MatchChar('%') or MatchWord('mod') then
  begin
    ParseOperand(Right);
    if not FValid then
      Exit(False);
    ApplyMod(Left, Right, ModResult);
    if not FValid then
      Exit(False);
    Left := ModResult;
  end;
  SkipWs;
  if MatchWord('not') then
  begin
    if MatchWord('within') then
    begin
      Match := ParseValueList(Left, True);
      if not FValid then
        Exit(False);
      Exit(not Match);
    end;
    if not MatchWord('in') then
    begin
      FValid := False;
      Exit(False);
    end;
    Match := ParseValueList(Left, False);
    if not FValid then
      Exit(False);
    Exit(not Match);
  end;
  if MatchWord('within') then
  begin
    Match := ParseValueList(Left, True);
    if not FValid then
      Exit(False);
    Exit(Match);
  end;
  if MatchWord('in') then
  begin
    Match := ParseValueList(Left, False);
    if not FValid then
      Exit(False);
    Exit(Match);
  end;
  SkipWs;
  // Операторы сравнения: длинные проверяем раньше коротких.
  Negate := False;
  if MatchLiteral('!=') or MatchLiteral('<>') then
  begin
    Op := 0;
    Negate := True;
  end
  else if MatchLiteral('==') or MatchLiteral('=') then
    Op := 0
  else if MatchLiteral('<=') then
    Op := -1
  else if MatchLiteral('>=') then
    Op := 1
  else if MatchLiteral('<') then
    Op := -2
  else if MatchLiteral('>') then
    Op := 2
  else
  begin
    FValid := False;
    Exit(False);
  end;
  SkipWs;
  if not ParseNumber(Right.DVal, Right.IsInt) then
    Exit(False);
  Right.IVal := Trunc(Right.DVal);
  Cmp := CompareOperands(Left, Right);
  case Op of
    0: Result := (Cmp = 0);
    -1: Result := (Cmp <= 0);
    1: Result := (Cmp >= 0);
    -2: Result := (Cmp < 0);
    2: Result := (Cmp > 0);
  else
    Result := False;
  end;
  if Negate then
    Result := not Result;
end;

function TIntlPluralParser.ParsePrimary: Boolean;
begin
  if MatchChar('(') then
  begin
    Result := ParseOr;
    if not MatchChar(')') then
      FValid := False;
  end
  else
    Result := ParseRelation;
end;

function TIntlPluralParser.ParseNot: Boolean;
var
  Negate: Boolean;
begin
  Negate := False;
  while FValid and MatchWord('not') do
    Negate := not Negate;
  if not FValid then
    Exit(False);
  Result := ParsePrimary;
  if Negate then
    Result := not Result;
end;

function TIntlPluralParser.ParseAnd: Boolean;
var
  R: Boolean;
begin
  Result := ParseNot;
  while FValid and MatchWord('and') do
  begin
    R := ParseNot;
    Result := Result and R;
  end;
end;

function TIntlPluralParser.ParseOr: Boolean;
var
  R: Boolean;
begin
  Result := ParseAnd;
  while FValid and MatchWord('or') do
  begin
    R := ParseAnd;
    Result := Result or R;
  end;
end;

function TIntlPluralParser.Evaluate: Boolean;
begin
  FValid := True;
  SkipWs;
  if FP > Length(FS) then
  begin
    FValid := False;
    Exit(False);
  end;
  Result := ParseOr;
  if FValid then
  begin
    SkipWs;
    if FP <= Length(FS) then
      FValid := False;
  end;
  if not FValid then
    Result := False;
end;

function IntlValidatePluralRule(const ACondition: UnicodeString): Boolean;
var
  P: TIntlPluralParser;
begin
  if Trim(ACondition) = '' then
    Exit(False);
  P := TIntlPluralParser.Create(ACondition, 0, -1);
  try
    P.Evaluate;
    Result := P.Valid;
  finally
    P.Free;
  end;
end;

function IntlEvalPluralRuleEx(const ACondition: UnicodeString;
  AValue: Double; AVisibleDigits: Integer): Boolean;
var
  P: TIntlPluralParser;
begin
  if Trim(ACondition) = '' then
    Exit(False);
  if IsNaN(AValue) or IsInfinite(AValue) then
    Exit(False);
  P := TIntlPluralParser.Create(ACondition, AValue, AVisibleDigits);
  try
    Result := P.Evaluate and P.Valid;
  finally
    P.Free;
  end;
end;

function IntlEvalPluralRule(const ACondition: UnicodeString;
  AValue: Double): Boolean;
begin
  Result := IntlEvalPluralRuleEx(ACondition, AValue, -1);
end;

function IntlPluralCategoryWithRulesEx(const ALocale: UnicodeString;
  const ACardinal, AOrdinal: TIntlPluralRuleSet; AValue: Double;
  AOrdinalMode: Boolean; AVisibleDigits: Integer): UnicodeString;
var
  R: TIntlPluralRuleSet;
  I: Integer;
begin
  if AOrdinalMode then
    R := AOrdinal
  else
    R := ACardinal;
  if not IntlPluralRuleSetDefined(R) then
    Exit(IntlPluralCategoryEx(ALocale, AValue, AOrdinalMode,
      AVisibleDigits));
  if IsNaN(AValue) or IsInfinite(AValue) then
    Exit('other');
  for I := Ord(ipcZero) to Ord(ipcMany) do
    if R[I].Enabled and (Trim(R[I].Condition) <> '') and
      IntlEvalPluralRuleEx(R[I].Condition, AValue, AVisibleDigits) then
      Exit(IntlPluralCategoryName(TIntlPluralCategory(I)));
  Result := 'other';
end;

function IntlPluralCategoryWithRules(const ALocale: UnicodeString;
  const ACardinal, AOrdinal: TIntlPluralRuleSet; AValue: Double;
  AOrdinalMode: Boolean): UnicodeString;
begin
  Result := IntlPluralCategoryWithRulesEx(ALocale, ACardinal, AOrdinal,
    AValue, AOrdinalMode, -1);
end;

// Канонизация известной встроенной локали без подмены неизвестной на en-US:
// загруженные локали сохраняют своё имя для plural/collation-метаданных.
// EN: Canonicalizes known built-in locales without collapsing unknown loaded
// locales to en-US.
function IntlCanonicalDataLocale(const ALocale: UnicodeString): UnicodeString;
var
  L: UnicodeString;
begin
  L := LowerCase(StringReplace(ALocale, '_', '-', [rfReplaceAll]));
  if (L = 'en') or (L = 'root') or (L = 'en-us') then
    Exit('en-US');
  if (L = 'ru') or (L = 'ru-ru') then Exit('ru-RU');
  if (L = 'de') or (L = 'de-de') then Exit('de-DE');
  if (L = 'fr') or (L = 'fr-fr') then Exit('fr-FR');
  if (L = 'tr') or (L = 'tr-tr') then Exit('tr-TR');
  if (L = 'be') or (L = 'be-by') then Exit('be-BY');
  if IntlLocaleSupported(ALocale) then
    Exit(ALocale);
  Result := ALocale;
end;

// Возвращает display-name валюты с учётом plural-правил локали (включая
// программные/JSON-метаданные), видимых дробных разрядов и формы Other;
// при отсутствии строки для локали используется en-US-строка того же кода.
// EN: Returns a currency display name using the locale's plural rules
// (including programmatic/JSON metadata), visible fraction digits and Other
// form; falls back to the en-US row for the same currency code.
function IntlCurrencyDisplayNameWithRules(const ALocale, ACode: UnicodeString;
  ACount: Double; AVisibleFractionDigits: Integer;
  const ACardinal: TIntlPluralRuleSet): UnicodeString;
var
  I, RowIndex: Integer;
  Loc, Code, Cat: UnicodeString;
  AbsCount: Double;
begin
  Loc := IntlCanonicalDataLocale(ALocale);
  Code := UpperCase(ACode);
  RowIndex := -1;
  for I := 0 to High(INTL_CURRENCY_NAMES) do
    if SameText(INTL_CURRENCY_NAMES[I].Locale, Loc) and
      (INTL_CURRENCY_NAMES[I].Code = Code) then
    begin
      RowIndex := I;
      Break;
    end;
  if RowIndex < 0 then
    for I := 0 to High(INTL_CURRENCY_NAMES) do
      if (INTL_CURRENCY_NAMES[I].Locale = 'en-US') and
        (INTL_CURRENCY_NAMES[I].Code = Code) then
      begin
        RowIndex := I;
        Break;
      end;
  if RowIndex < 0 then
    Exit(Code);
  AbsCount := Abs(ACount);
  if AbsCount <> AbsCount then
    AbsCount := 0;
  if IntlPluralRuleSetDefined(ACardinal) then
    Cat := IntlPluralCategoryWithRulesEx(Loc, ACardinal, ACardinal,
      AbsCount, False, AVisibleFractionDigits)
  else
    Cat := IntlPluralCategoryEx(Loc, AbsCount, False,
      AVisibleFractionDigits);
  if Cat = 'one' then
    Result := INTL_CURRENCY_NAMES[RowIndex].One
  else if Cat = 'few' then
  begin
    if INTL_CURRENCY_NAMES[RowIndex].Few <> '' then
      Result := INTL_CURRENCY_NAMES[RowIndex].Few
    else
      Result := INTL_CURRENCY_NAMES[RowIndex].Other;
  end
  else if Cat = 'many' then
  begin
    if INTL_CURRENCY_NAMES[RowIndex].Many <> '' then
      Result := INTL_CURRENCY_NAMES[RowIndex].Many
    else
      Result := INTL_CURRENCY_NAMES[RowIndex].Other;
  end
  else
  begin
    if INTL_CURRENCY_NAMES[RowIndex].Other <> '' then
      Result := INTL_CURRENCY_NAMES[RowIndex].Other
    else if INTL_CURRENCY_NAMES[RowIndex].Many <> '' then
      Result := INTL_CURRENCY_NAMES[RowIndex].Many
    else
      Result := INTL_CURRENCY_NAMES[RowIndex].One;
  end;
  if Result = '' then
    Result := INTL_CURRENCY_NAMES[RowIndex].One;
end;

function IntlCurrencyDisplayName(const ALocale, ACode: UnicodeString;
  ACount: Double): UnicodeString;
var
  Rules: TIntlPluralRuleSet;
  I: Integer;
begin
  for I := 0 to High(Rules) do
  begin
    Rules[I].Enabled := False;
    Rules[I].Condition := '';
  end;
  Result := IntlCurrencyDisplayNameWithRules(ALocale, ACode, ACount, -1,
    Rules);
end;

end.
"""

TEMPLATE = r"""unit jsintldata;
{$mode objfpc}{$H+}

{ jsintldata — встроенные Intl-данные C4b/W6 (CLDR 44 / Unicode 15.1).
  Назначение: компактные read-only таблицы для en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY,
  практический CLDR-подобный evaluator plural-правил (операнды
  n/i/v/w/f/t/c/e, in/within) для JSON/программных локалей и display-name
  формы (one/few/many/other) семи валют. Устройство: статический массив
  TIntlLocaleData; функция поиска возвращает en-US при отсутствии точного
  совпадения; не-ASCII литералы записываются как #$XXXX. Генератор:
  scripts/gen_intl_data.py. Глобального изменяемого состояния нет.
  EN: Embedded C4b/W6 Intl data for six locales, practical plural-rule
  evaluator (n/i/v/w/f/t/c/e, in/within) and currency display-name forms
  (one/few/many/other). Non-ASCII literals use #$XXXX. Read-only static tables;
  generated by scripts/gen_intl_data.py. No global mutable state. }

interface

uses
  SysUtils, Math;

type
  TIntlDateOrder = (idoMDY, idoDMY);
  TIntlPluralCategory = (ipcZero, ipcOne, ipcTwo, ipcFew, ipcMany, ipcOther);
  TIntlPluralRule = record
    Enabled: Boolean;
    Condition: UnicodeString;
  end;
  TIntlPluralRuleSet = array[0..5] of TIntlPluralRule;
  TIntlCurrencyNameRow = record
    Locale: UnicodeString;
    Code: UnicodeString;
    One: UnicodeString;
    Few: UnicodeString;
    Many: UnicodeString;
    Other: UnicodeString;
  end;
  TIntlNumberData = record
    DecimalSep: UnicodeString;
    GroupSep: UnicodeString;
    PercentSign: UnicodeString;
    PercentSpace: Boolean;
    PercentBefore: Boolean;
    CurrencyAfter: Boolean;
    CurrencySpace: Boolean;
  end;
  TIntlDateData = record
    Order: TIntlDateOrder;
    DateSep: UnicodeString;
    DateTimeSep: UnicodeString;
    Hour12: Boolean;
    AM: UnicodeString;
    PM: UnicodeString;
  end;
  TIntlLocaleData = record
    Name: UnicodeString;
    Number: TIntlNumberData;
    Date: TIntlDateData;
  end;

function IntlLocaleDataFor(const ALocale: UnicodeString): TIntlLocaleData;
function IntlLocaleSupported(const ALocale: UnicodeString): Boolean;
function IntlCanonicalSupportedLocale(const ALocale: UnicodeString): UnicodeString;
function IntlCurrencySymbol(const ACode: UnicodeString): UnicodeString;
function IntlPluralCategory(const ALocale: UnicodeString; AValue: Double;
  AOrdinal: Boolean): UnicodeString;
function IntlPluralCategoryEx(const ALocale: UnicodeString; AValue: Double;
  AOrdinal: Boolean; AVisibleDigits: Integer): UnicodeString;
function IntlPluralCategoryName(ACategory: TIntlPluralCategory): UnicodeString;
function IntlPluralRuleSetDefined(const ARules: TIntlPluralRuleSet): Boolean;
function IntlValidatePluralRule(const ACondition: UnicodeString): Boolean;
function IntlEvalPluralRule(const ACondition: UnicodeString;
  AValue: Double): Boolean;
function IntlEvalPluralRuleEx(const ACondition: UnicodeString;
  AValue: Double; AVisibleDigits: Integer): Boolean;
function IntlPluralCategoryWithRules(const ALocale: UnicodeString;
  const ACardinal, AOrdinal: TIntlPluralRuleSet; AValue: Double;
  AOrdinalMode: Boolean): UnicodeString;
function IntlPluralCategoryWithRulesEx(const ALocale: UnicodeString;
  const ACardinal, AOrdinal: TIntlPluralRuleSet; AValue: Double;
  AOrdinalMode: Boolean; AVisibleDigits: Integer): UnicodeString;
function IntlCurrencyDisplayName(const ALocale, ACode: UnicodeString;
  ACount: Double): UnicodeString;
function IntlCurrencyDisplayNameWithRules(const ALocale, ACode: UnicodeString;
  ACount: Double; AVisibleFractionDigits: Integer;
  const ACardinal: TIntlPluralRuleSet): UnicodeString;

implementation

const
  INTL_LOCALES: array[0..5] of TIntlLocaleData = (
__TABLE__
  );

  // Практические display-name формы для семи валют и шести встроенных
  // локалей (без полного CLDR): one/few/many/other; Other заполнен для ru/be,
  // для остальных совпадает с many.
  // EN: Practical display-name forms for the seven currencies and six built-in
  // locales (not full CLDR): one/few/many/other; Other holds ru/be forms and
  // mirrors many for the remaining locales.
  INTL_CURRENCY_NAMES: array[0..41] of TIntlCurrencyNameRow = (
__CUR_TABLE__
  );

__TAIL__"""


def emit() -> str:
    rows = []
    for item in LOCALES:
        rows.append(
            "    (Name: %s;\n"
            "     Number: (DecimalSep: %s; GroupSep: %s; PercentSign: %s;\n"
            "       PercentSpace: %s; PercentBefore: %s;\n"
            "       CurrencyAfter: %s; CurrencySpace: %s);\n"
            "     Date: (Order: %s; DateSep: %s; DateTimeSep: %s;\n"
            "       Hour12: %s; AM: %s; PM: %s))" % (
                pstr(item["name"]), pstr(item["decimal"]), pstr(item["group"]),
                pstr(item["percent"]), str(item["percent_space"]).lower(),
                str(item["percent_before"]).lower(),
                str(item["currency_after"]).lower(),
                str(item["currency_space"]).lower(), item["order"],
                pstr(item["date_sep"]), pstr(item["datetime_sep"]),
                str(item["hour12"]).lower(), pstr(item["am"]),
                pstr(item["pm"]))
        )
    table = ",\n".join(rows)
    cur_rows = []
    for loc in CURRENCY_LOCALES:
        for code in CODES:
            one, few, many = CURRENCIES[loc][code]
            other = CURRENCY_OTHER.get(loc, {}).get(code, many)
            cur_rows.append(
                "    (Locale: %s; Code: %s; One: %s; Few: %s; Many: %s; Other: %s)" % (
                    pstr(loc), pstr(code), pstr(one), pstr(few), pstr(many),
                    pstr(other)))
    cur_table = ",\n".join(cur_rows)
    text = TEMPLATE.replace("__TABLE__", table)
    text = text.replace("__CUR_TABLE__", cur_table)
    text = text.replace("__TAIL__", TAIL)
    return text

def main() -> None:
    root = Path(__file__).resolve().parent.parent
    (root / "src" / "jsintldata.pas").write_text(emit(), encoding="utf-8")
    print("wrote src/jsintldata.pas")


if __name__ == "__main__":
    main()
