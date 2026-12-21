#!/usr/bin/env python3
"""Generate src/jsunidata.pas normalization tables from Python unicodedata."""
from pathlib import Path
import unicodedata as u

OUT = Path('src/jsunidata.pas')
S_BASE = 0xAC00
L_BASE = 0x1100
V_BASE = 0x1161
T_BASE = 0x11A7
L_COUNT = 19
V_COUNT = 21
T_COUNT = 28
N_COUNT = V_COUNT * T_COUNT
S_COUNT = L_COUNT * N_COUNT


def parse_decomp(cp):
    raw = u.decomposition(chr(cp))
    if not raw:
        return None
    compat = raw.startswith('<')
    if compat:
        raw = raw.split('>', 1)[1].strip()
    values = [int(x, 16) for x in raw.split()]
    return compat, values


def main():
    entries = []
    data = []
    for cp in range(0x110000):
        d = parse_decomp(cp)
        if d is None:
            continue
        compat, mapping = d
        entries.append((cp, len(data), len(mapping), compat))
        data.extend(mapping)
    entries.sort()
    ccc_ranges = []
    cur_lo = cur_hi = None
    cur_cc = 0
    for cp in range(0x110000):
        cc = u.combining(chr(cp))
        if cc:
            if cur_lo is None:
                cur_lo = cur_hi = cp
                cur_cc = cc
            elif cp == cur_hi + 1 and cc == cur_cc:
                cur_hi = cp
            else:
                ccc_ranges.append((cur_lo, cur_hi, cur_cc))
                cur_lo = cur_hi = cp
                cur_cc = cc
        elif cur_lo is not None:
            ccc_ranges.append((cur_lo, cur_hi, cur_cc))
            cur_lo = None
    if cur_lo is not None:
        ccc_ranges.append((cur_lo, cur_hi, cur_cc))

    pairs = []
    for cp in range(0x110000):
        d = parse_decomp(cp)
        if d is None or d[0] or len(d[1]) != 2:
            continue
        a, b = d[1]
        if u.normalize('NFC', chr(a) + chr(b)) == chr(cp):
            pairs.append((a, b, cp))
    pairs.sort()

    def fmt_longs(vals, per=12):
        lines = []
        for i in range(0, len(vals), per):
            chunk = ', '.join(f'${x:X}' for x in vals[i:i+per])
            if i + per < len(vals):
                chunk += ','
            lines.append('  ' + chunk)
        return '\n'.join(lines)

    def fmt_ints(vals, per=12):
        lines = []
        for i in range(0, len(vals), per):
            chunk = ', '.join(str(x) for x in vals[i:i+per])
            if i + per < len(vals):
                chunk += ','
            lines.append('  ' + chunk)
        return '\n'.join(lines)

    def fmt_bools(vals, per=16):
        lines = []
        for i in range(0, len(vals), per):
            chunk = ', '.join('True' if x else 'False' for x in vals[i:i+per])
            if i + per < len(vals):
                chunk += ','
            lines.append('  ' + chunk)
        return '\n'.join(lines)

    cps = [e[0] for e in entries]
    offs = [e[1] for e in entries]
    lens = [e[2] for e in entries]
    compats = [e[3] for e in entries]
    ccc_lo = [e[0] for e in ccc_ranges]
    ccc_hi = [e[1] for e in ccc_ranges]
    ccc_val = [e[2] for e in ccc_ranges]
    pa = [e[0] for e in pairs]
    pb = [e[1] for e in pairs]
    pc = [e[2] for e in pairs]

    out = f'''unit jsunidata;
{{$mode objfpc}}{{$H+}}

{{ jsunidata — Unicode normalization tables (Unicode {u.unidata_version}).
  Назначение: NFC/NFD/NFKC/NFKD для String.prototype.normalize.
  Устройство: статические таблицы декомпозиции, combining class и пар
  канонической композиции; Hangul обрабатывается алгоритмически.
  Связи: используется jsstdlib; не использует глобального состояния.
  EN: Unicode normalization tables (Unicode {u.unidata_version}); static
  decomposition/CCC/composition tables with algorithmic Hangul.
  EN: Used by jsstdlib; no global state. }}

interface

uses SysUtils, Classes;

type
  TJSUnicodeNormalForm = (unfNFC, unfNFD, unfNFKC, unfNFKD);

function JSUnicodeNormalize(const S: UnicodeString;
  AForm: TJSUnicodeNormalForm): UnicodeString;

implementation

const
  JSDecompCount = {len(cps)};
  JSDecompDataCount = {len(data)};
  JSCCCRangeCount = {len(ccc_ranges)};
  JSComposeCount = {len(pairs)};

  JSDecompCP: array[0..JSDecompCount - 1] of LongWord = (
{fmt_longs(cps)}
  );
  JSDecompOffset: array[0..JSDecompCount - 1] of Integer = (
{fmt_ints(offs)}
  );
  JSDecompLen: array[0..JSDecompCount - 1] of Byte = (
{fmt_ints(lens)}
  );
  JSDecompCompat: array[0..JSDecompCount - 1] of Boolean = (
{fmt_bools(compats)}
  );
  JSDecompData: array[0..JSDecompDataCount - 1] of LongWord = (
{fmt_longs(data)}
  );
  JSCCCLo: array[0..JSCCCRangeCount - 1] of LongWord = (
{fmt_longs(ccc_lo)}
  );
  JSCCCHi: array[0..JSCCCRangeCount - 1] of LongWord = (
{fmt_longs(ccc_hi)}
  );
  JSCCCValue: array[0..JSCCCRangeCount - 1] of Byte = (
{fmt_ints(ccc_val)}
  );
  JSComposeA: array[0..JSComposeCount - 1] of LongWord = (
{fmt_longs(pa)}
  );
  JSComposeB: array[0..JSComposeCount - 1] of LongWord = (
{fmt_longs(pb)}
  );
  JSComposeC: array[0..JSComposeCount - 1] of LongWord = (
{fmt_longs(pc)}
  );

type
  TJSUnicodeCPList = class(TList)
  public
    function CPAt(AIndex: Integer): LongWord; inline;
    procedure AddCP(ACode: LongWord); inline;
  end;

function TJSUnicodeCPList.CPAt(AIndex: Integer): LongWord;
begin
  Result := LongWord(PtrUInt(Items[AIndex]));
end;

procedure TJSUnicodeCPList.AddCP(ACode: LongWord);
begin
  Add(Pointer(PtrUInt(ACode)));
end;

function FindDecomp(ACode: LongWord): Integer;
var
  L, R, M: Integer;
begin
  L := 0;
  R := JSDecompCount - 1;
  while L <= R do
  begin
    M := (L + R) div 2;
    if JSDecompCP[M] = ACode then
      Exit(M);
    if JSDecompCP[M] < ACode then
      L := M + 1
    else
      R := M - 1;
  end;
  Result := -1;
end;

function FindCCC(ACode: LongWord): Byte;
var
  L, R, M: Integer;
begin
  L := 0;
  R := JSCCCRangeCount - 1;
  while L <= R do
  begin
    M := (L + R) div 2;
    if ACode < JSCCCLo[M] then
      R := M - 1
    else if ACode > JSCCCHi[M] then
      L := M + 1
    else
      Exit(JSCCCValue[M]);
  end;
  Result := 0;
end;

function FindCompose(A, B: LongWord; out C: LongWord): Boolean;
var
  L, R, M: Integer;
begin
  L := 0;
  R := JSComposeCount - 1;
  while L <= R do
  begin
    M := (L + R) div 2;
    if (JSComposeA[M] = A) and (JSComposeB[M] = B) then
    begin
      C := JSComposeC[M];
      Exit(True);
    end;
    if (JSComposeA[M] < A) or ((JSComposeA[M] = A) and
      (JSComposeB[M] < B)) then
      L := M + 1
    else
      R := M - 1;
  end;
  Result := False;
end;

procedure AppendDecomposed(ACode: LongWord; ACompat: Boolean;
  ADepth: Integer; AList: TJSUnicodeCPList); forward;

procedure AppendDecomposed(ACode: LongWord; ACompat: Boolean;
  ADepth: Integer; AList: TJSUnicodeCPList);
var
  Idx, I: Integer;
begin
  if ADepth > 32 then
  begin
    AList.AddCP(ACode);
    Exit;
  end;
  if (ACode >= $AC00) and (ACode < $AC00 + $11172) then
  begin
    I := ACode - $AC00;
    AList.AddCP($1100 + I div 588);
    AList.AddCP($1161 + (I mod 588) div 28);
    if (I mod 28) <> 0 then
      AList.AddCP($11A7 + I mod 28);
    Exit;
  end;
  Idx := FindDecomp(ACode);
  if (Idx < 0) or (JSDecompCompat[Idx] and not ACompat) then
  begin
    AList.AddCP(ACode);
    Exit;
  end;
  for I := 0 to JSDecompLen[Idx] - 1 do
    AppendDecomposed(JSDecompData[JSDecompOffset[Idx] + I], ACompat,
      ADepth + 1, AList);
end;

procedure CanonicalOrder(AList: TJSUnicodeCPList);
var
  I, J: Integer;
  A, B: LongWord;
  CA, CB: Byte;
begin
  I := 1;
  while I < AList.Count do
  begin
    CA := FindCCC(AList.CPAt(I));
    if CA = 0 then
    begin
      Inc(I);
      Continue;
    end;
    J := I;
    while J > 0 do
    begin
      CB := FindCCC(AList.CPAt(J - 1));
      if (CB = 0) or (CB <= CA) then
        Break;
      A := AList.CPAt(J - 1);
      B := AList.CPAt(J);
      AList.Items[J - 1] := Pointer(PtrUInt(B));
      AList.Items[J] := Pointer(PtrUInt(A));
      Dec(J);
    end;
    Inc(I);
  end;
end;

function ComposeHangul(A, B: LongWord; out C: LongWord): Boolean;
var
  LIndex, VIndex, TIndex: LongWord;
begin
  if (A >= $1100) and (A < $1100 + 19) and
    (B >= $1161) and (B < $1161 + 21) then
  begin
    LIndex := A - $1100;
    VIndex := B - $1161;
    C := $AC00 + (LIndex * 21 + VIndex) * 28;
    Exit(True);
  end;
  if (A >= $AC00) and (A < $AC00 + $11172) and
    (((A - $AC00) mod 28) = 0) and (B > $11A7) and (B < $11A7 + 28) then
  begin
    TIndex := B - $11A7;
    C := A + TIndex;
    Exit(True);
  end;
  Result := False;
end;

procedure Compose(AList: TJSUnicodeCPList; out AResult: TJSUnicodeCPList);
var
  I, Starter: Integer;
  C, Composed: LongWord;
  CC, LastCC: Byte;
begin
  AResult := TJSUnicodeCPList.Create;
  Starter := -1;
  LastCC := 0;
  for I := 0 to AList.Count - 1 do
  begin
    C := AList.CPAt(I);
    CC := FindCCC(C);
    if (Starter >= 0) and ((LastCC < CC) or (LastCC = 0)) then
    begin
      if ComposeHangul(AResult.CPAt(Starter), C, Composed) or
        FindCompose(AResult.CPAt(Starter), C, Composed) then
      begin
        AResult.Items[Starter] := Pointer(PtrUInt(Composed));
        Continue;
      end;
    end;
    if CC = 0 then
    begin
      Starter := AResult.Count;
      LastCC := 0;
    end
    else
      LastCC := CC;
    AResult.AddCP(C);
  end;
end;

procedure AppendCodePoint(var S: UnicodeString; ACode: LongWord);
var
  N: LongWord;
begin
  if ACode <= $FFFF then
    S := S + WideChar(ACode)
  else
  begin
    N := ACode - $10000;
    S := S + WideChar($D800 + (N shr 10));
    S := S + WideChar($DC00 + (N and $3FF));
  end;
end;

function JSUnicodeNormalize(const S: UnicodeString;
  AForm: TJSUnicodeNormalForm): UnicodeString;
var
  I: Integer;
  CP, C: LongWord;
  Input, Decomposed, Composed: TJSUnicodeCPList;
  Compat: Boolean;
begin
  Result := '';
  if Length(S) = 0 then
    Exit;
  Compat := AForm in [unfNFKC, unfNFKD];
  Input := TJSUnicodeCPList.Create;
  try
    I := 1;
    while I <= Length(S) do
    begin
      CP := Ord(S[I]);
      if (CP >= $D800) and (CP <= $DBFF) and (I < Length(S)) and
        (Ord(S[I + 1]) >= $DC00) and (Ord(S[I + 1]) <= $DFFF) then
      begin
        CP := $10000 + ((CP - $D800) shl 10) +
          (Ord(S[I + 1]) - $DC00);
        Inc(I, 2);
      end
      else
        Inc(I);
      Input.AddCP(CP);
    end;
    Decomposed := TJSUnicodeCPList.Create;
    try
      for I := 0 to Input.Count - 1 do
        AppendDecomposed(Input.CPAt(I), Compat, 0, Decomposed);
      CanonicalOrder(Decomposed);
      if AForm in [unfNFC, unfNFKC] then
      begin
        Compose(Decomposed, Composed);
        try
          Input.Clear;
          for I := 0 to Composed.Count - 1 do
            Input.AddCP(Composed.CPAt(I));
        finally
          Composed.Free;
        end;
      end
      else
      begin
        Input.Clear;
        for I := 0 to Decomposed.Count - 1 do
          Input.AddCP(Decomposed.CPAt(I));
      end;
    finally
      Decomposed.Free;
    end;
    for I := 0 to Input.Count - 1 do
    begin
      C := Input.CPAt(I);
      AppendCodePoint(Result, C);
    end;
  finally
    Input.Free;
  end;
end;

end.
'''
    OUT.write_text(out)
    print(f'wrote {OUT}: {len(entries)} decompositions, {len(ccc_ranges)} CCC ranges, {len(pairs)} compositions')

if __name__ == '__main__':
    main()
