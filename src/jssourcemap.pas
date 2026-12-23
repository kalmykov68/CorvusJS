unit jssourcemap;
{$mode objfpc}{$H+}

{ jssourcemap — per-engine реестр Source Map v3 (W6 tooling).
  Назначение: регистрация source map (JSON) для generated-исходника и
  отображение generated line/column (1-based, как в отладчике) в original
  source/line/column (1-based), а также имени сегмента и sourcesContent.
  Поддерживаются обычные карты с mappings, индексированные карты indexed
  `sections` (с вложенными map), names, sourcesContent и sourceRoot.
  Секции с внешним `url` не загружаются (в реестре нет сетевого/файлового
  загрузчика) и отклоняются EArgumentException. Движок не создаёт строки
  Error.stack; host может отобразить готовую строку стека через
  TJSEngine.MapStackString/MapStack (произвольный формат `source:line:col`).
  Устройство: TJSMapStringList/TJSSourceMapSegmentList/TJSSourceMapLineList —
  наследники TList; TJSSourceMap хранит источники/имена/контент и сегменты по
  строкам; TJSSourceMapRegistry — per-engine список карт; вложенные секции
  разворачиваются в единый список сегментов с пересчётом line/column и
  индексов sources/names. Глобального состояния нет.
  EN: Per-engine Source Map v3 registry (W6 tooling): maps 1-based generated
  debugger line/column to 1-based original coordinates, segment names and
  sourcesContent. Supports regular maps, indexed `sections` (nested maps),
  names, sourcesContent and sourceRoot. Sections using external `url` are
  rejected with EArgumentException (no network/file map loader). The engine
  does not synthesize Error.stack strings; hosts can map an existing stack
  text via TJSEngine.MapStackString/MapStack. No global state.
  Связи: используется jsengine.pas; зависит от jscore/jsjson. }

interface

uses
  SysUtils, Classes, Math, jscore, jsjson;

type
  TJSMapStringEntry = class
  public
    Name: UnicodeString;
    constructor Create(const AName: UnicodeString);
  end;

  TJSMapStringList = class(TList)
  public
    destructor Destroy; override;
    function NameAt(AIndex: Integer): UnicodeString;
    function AddName(const AName: UnicodeString): Integer;
    procedure ClearNames;
  end;

  TJSSourceMapSegment = class
  public
    GeneratedLine: Integer;
    GeneratedColumn: Integer;
    SourceIndex: Integer;
    OriginalLine: Integer;
    OriginalColumn: Integer;
    NameIndex: Integer;
    constructor Create(AGenLine, AGenColumn, ASourceIndex,
      AOriginalLine, AOriginalColumn: Integer; ANameIndex: Integer = -1);
  end;

  TJSSourceMapSegmentList = class(TList)
  public
    destructor Destroy; override;
    function SegmentAt(AIndex: Integer): TJSSourceMapSegment;
    procedure AddSegment(ASegment: TJSSourceMapSegment);
    procedure ClearSegments;
  end;

  TJSSourceMapLine = class
  public
    Line: Integer;
    Segments: TJSSourceMapSegmentList;
    constructor Create(ALine: Integer);
    destructor Destroy; override;
  end;

  TJSSourceMapLineList = class(TList)
  public
    destructor Destroy; override;
    function LineAt(AIndex: Integer): TJSSourceMapLine;
    function FindOrCreateLine(ALine: Integer): TJSSourceMapLine;
    procedure ClearLines;
  end;

  TJSSourceMap = class
  public
    GeneratedSource: UnicodeString;
    Sources: TJSMapStringList;
    SourcesContent: TJSMapStringList;
    Names: TJSMapStringList;
    Lines: TJSSourceMapLineList;
    constructor Create(const AGeneratedSource: UnicodeString);
    destructor Destroy; override;
    function FindLine(ALine: Integer): TJSSourceMapLine;
    function MapEx(AGenLine, AGenColumn: Integer;
      out AOriginalSource: UnicodeString;
      out AOriginalLine, AOriginalColumn: Integer;
      out AOriginalName, AOriginalContent: UnicodeString): Boolean;
    function Map(AGenLine, AGenColumn: Integer;
      out AOriginalSource: UnicodeString;
      out AOriginalLine, AOriginalColumn: Integer): Boolean;
  end;

  TJSSourceMapRegistry = class
  private
    FMaps: TList;
    function MapAt(AIndex: Integer): TJSSourceMap;
    function FindMap(const AGeneratedSource: UnicodeString): TJSSourceMap;
    procedure AddSourcesAndContent(AMap: TJSSourceMap; ARoot: TJSObject;
      out ASourceBase: Integer);
    procedure AddNames(AMap: TJSSourceMap; ARoot: TJSObject;
      out ANameBase: Integer);
    procedure DecodeMappings(AMap: TJSSourceMap;
      const AMappings: UnicodeString; ALineOffset, AColumnOffset,
      ASourceBase, ANameBase: Integer);
    procedure ParseMapObject(AMap: TJSSourceMap; ARoot: TJSObject;
      ALineOffset, AColumnOffset: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    procedure RegisterMapJSON(const AGeneratedSource, AJsonText: UnicodeString;
      AJson: TJSJson);
    procedure Clear;
    function HasMap(const AGeneratedSource: UnicodeString): Boolean;
    function MapEx(const AGeneratedSource: UnicodeString;
      AGenLine, AGenColumn: Integer; out AOriginalSource: UnicodeString;
      out AOriginalLine, AOriginalColumn: Integer;
      out AOriginalName, AOriginalContent: UnicodeString): Boolean;
    function Map(const AGeneratedSource: UnicodeString;
      AGenLine, AGenColumn: Integer; out AOriginalSource: UnicodeString;
      out AOriginalLine, AOriginalColumn: Integer): Boolean;
    function MapStack(const AStack: UnicodeString): UnicodeString;
  end;

implementation

constructor TJSMapStringEntry.Create(const AName: UnicodeString);
begin
  inherited Create;
  Name := AName;
end;

destructor TJSMapStringList.Destroy;
begin
  ClearNames;
  inherited Destroy;
end;

function TJSMapStringList.NameAt(AIndex: Integer): UnicodeString;
begin
  Result := TJSMapStringEntry(List^[AIndex]).Name;
end;

function TJSMapStringList.AddName(const AName: UnicodeString): Integer;
begin
  Result := inherited Add(Pointer(TJSMapStringEntry.Create(AName)));
end;

procedure TJSMapStringList.ClearNames;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TObject(List^[I]).Free;
  inherited Clear;
end;

constructor TJSSourceMapSegment.Create(AGenLine, AGenColumn, ASourceIndex,
  AOriginalLine, AOriginalColumn: Integer; ANameIndex: Integer);
begin
  inherited Create;
  GeneratedLine := AGenLine;
  GeneratedColumn := AGenColumn;
  SourceIndex := ASourceIndex;
  OriginalLine := AOriginalLine;
  OriginalColumn := AOriginalColumn;
  NameIndex := ANameIndex;
end;

destructor TJSSourceMapSegmentList.Destroy;
begin
  ClearSegments;
  inherited Destroy;
end;

function TJSSourceMapSegmentList.SegmentAt(AIndex: Integer): TJSSourceMapSegment;
begin
  Result := TJSSourceMapSegment(List^[AIndex]);
end;

procedure TJSSourceMapSegmentList.AddSegment(ASegment: TJSSourceMapSegment);
begin
  inherited Add(Pointer(ASegment));
end;

procedure TJSSourceMapSegmentList.ClearSegments;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TObject(List^[I]).Free;
  inherited Clear;
end;

constructor TJSSourceMapLine.Create(ALine: Integer);
begin
  inherited Create;
  Line := ALine;
  Segments := TJSSourceMapSegmentList.Create;
end;

destructor TJSSourceMapLine.Destroy;
begin
  Segments.Free;
  inherited Destroy;
end;

destructor TJSSourceMapLineList.Destroy;
begin
  ClearLines;
  inherited Destroy;
end;

function TJSSourceMapLineList.LineAt(AIndex: Integer): TJSSourceMapLine;
begin
  Result := TJSSourceMapLine(List^[AIndex]);
end;

function TJSSourceMapLineList.FindOrCreateLine(ALine: Integer): TJSSourceMapLine;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if LineAt(I).Line = ALine then
      Exit(LineAt(I));
  Result := TJSSourceMapLine.Create(ALine);
  inherited Add(Pointer(Result));
end;

procedure TJSSourceMapLineList.ClearLines;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TObject(List^[I]).Free;
  inherited Clear;
end;

constructor TJSSourceMap.Create(const AGeneratedSource: UnicodeString);
begin
  inherited Create;
  GeneratedSource := AGeneratedSource;
  Sources := TJSMapStringList.Create;
  SourcesContent := TJSMapStringList.Create;
  Names := TJSMapStringList.Create;
  Lines := TJSSourceMapLineList.Create;
end;

destructor TJSSourceMap.Destroy;
begin
  Lines.Free;
  Names.Free;
  SourcesContent.Free;
  Sources.Free;
  inherited Destroy;
end;

function TJSSourceMap.FindLine(ALine: Integer): TJSSourceMapLine;
var
  I: Integer;
begin
  // Строки добавляются в порядке mappings; даже при неотсортированном входе
  // линейный поиск по строкам корректен и дешевле для отладочных запросов.
  // EN: Lines are appended in mappings order; linear search stays correct
  // even for unsorted input and is cheap for debugger queries.
  for I := 0 to Lines.Count - 1 do
    if Lines.LineAt(I).Line = ALine then
      Exit(Lines.LineAt(I));
  Result := nil;
end;

// Отображает generated line/column (1-based) в original (1-based), имя
// сегмента и sourcesContent соответствующего источника. Для строки
// выбирается сегмент с максимальным generated column <= запроса.
// EN: Maps 1-based generated position to original position, segment name and
// source content using the last segment at or before the generated column.
function TJSSourceMap.MapEx(AGenLine, AGenColumn: Integer;
  out AOriginalSource: UnicodeString; out AOriginalLine,
  AOriginalColumn: Integer; out AOriginalName,
  AOriginalContent: UnicodeString): Boolean;
var
  LineObj: TJSSourceMapLine;
  I, GCol, BestIndex: Integer;
  Seg: TJSSourceMapSegment;
begin
  AOriginalSource := '';
  AOriginalLine := 0;
  AOriginalColumn := 0;
  AOriginalName := '';
  AOriginalContent := '';
  LineObj := FindLine(AGenLine);
  if LineObj = nil then
    Exit(False);
  GCol := AGenColumn - 1;
  if GCol < 0 then
    GCol := 0;
  BestIndex := -1;
  for I := 0 to LineObj.Segments.Count - 1 do
  begin
    Seg := LineObj.Segments.SegmentAt(I);
    if Seg.GeneratedColumn <= GCol then
    begin
      if (BestIndex < 0) or
        (Seg.GeneratedColumn >=
         LineObj.Segments.SegmentAt(BestIndex).GeneratedColumn) then
        BestIndex := I;
    end;
  end;
  if BestIndex < 0 then
    Exit(False);
  Seg := LineObj.Segments.SegmentAt(BestIndex);
  if (Seg.SourceIndex < 0) or (Seg.SourceIndex >= Sources.Count) then
    Exit(False);
  AOriginalSource := Sources.NameAt(Seg.SourceIndex);
  AOriginalLine := Seg.OriginalLine + 1;
  AOriginalColumn := Seg.OriginalColumn + 1;
  if (Seg.NameIndex >= 0) and (Seg.NameIndex < Names.Count) then
    AOriginalName := Names.NameAt(Seg.NameIndex);
  if (Seg.SourceIndex >= 0) and (Seg.SourceIndex < SourcesContent.Count) then
    AOriginalContent := SourcesContent.NameAt(Seg.SourceIndex);
  Result := True;
end;

function TJSSourceMap.Map(AGenLine, AGenColumn: Integer;
  out AOriginalSource: UnicodeString; out AOriginalLine,
  AOriginalColumn: Integer): Boolean;
var
  Name, Content: UnicodeString;
begin
  Result := MapEx(AGenLine, AGenColumn, AOriginalSource, AOriginalLine,
    AOriginalColumn, Name, Content);
end;

constructor TJSSourceMapRegistry.Create;
begin
  inherited Create;
  FMaps := TList.Create;
end;

destructor TJSSourceMapRegistry.Destroy;
begin
  Clear;
  FMaps.Free;
  inherited Destroy;
end;

function TJSSourceMapRegistry.MapAt(AIndex: Integer): TJSSourceMap;
begin
  Result := TJSSourceMap(FMaps.Items[AIndex]);
end;

function TJSSourceMapRegistry.FindMap(
  const AGeneratedSource: UnicodeString): TJSSourceMap;
var
  I: Integer;
begin
  for I := 0 to FMaps.Count - 1 do
    if MapAt(I).GeneratedSource = AGeneratedSource then
      Exit(MapAt(I));
  Result := nil;
end;

procedure TJSSourceMapRegistry.Clear;
var
  I: Integer;
begin
  for I := 0 to FMaps.Count - 1 do
    MapAt(I).Free;
  FMaps.Clear;
end;

function TJSSourceMapRegistry.HasMap(
  const AGeneratedSource: UnicodeString): Boolean;
begin
  Result := FindMap(AGeneratedSource) <> nil;
end;

function TJSSourceMapRegistry.MapEx(const AGeneratedSource: UnicodeString;
  AGenLine, AGenColumn: Integer; out AOriginalSource: UnicodeString;
  out AOriginalLine, AOriginalColumn: Integer;
  out AOriginalName, AOriginalContent: UnicodeString): Boolean;
var
  M: TJSSourceMap;
begin
  M := FindMap(AGeneratedSource);
  if M = nil then
  begin
    AOriginalSource := '';
    AOriginalLine := 0;
    AOriginalColumn := 0;
    AOriginalName := '';
    AOriginalContent := '';
    Exit(False);
  end;
  Result := M.MapEx(AGenLine, AGenColumn, AOriginalSource, AOriginalLine,
    AOriginalColumn, AOriginalName, AOriginalContent);
end;

function TJSSourceMapRegistry.Map(const AGeneratedSource: UnicodeString;
  AGenLine, AGenColumn: Integer; out AOriginalSource: UnicodeString;
  out AOriginalLine, AOriginalColumn: Integer): Boolean;
var
  Name, Content: UnicodeString;
begin
  Result := MapEx(AGeneratedSource, AGenLine, AGenColumn, AOriginalSource,
    AOriginalLine, AOriginalColumn, Name, Content);
end;

// Проверяет, что совпадение имени источника начинается на границе токена,
// а не внутри другого пути/имени (например, a.js внутри data.js).
// EN: Ensures a source-name match starts at a token boundary (not inside
// another path/name such as a.js inside data.js).
function StackSourceBoundary(const S: UnicodeString; P: Integer): Boolean;
var
  C: WideChar;
begin
  if P <= 1 then
    Exit(True);
  C := S[P - 1];
  Result := not ((C in ['a'..'z', 'A'..'Z', '0'..'9', '_', '-', '.',
    '/', '\']) or (Ord(C) > 127));
end;

// Отображает встречающиеся в готовой строке стека ссылки
// `<registered generated source>:<line>:<col>` в original-координаты.
// Источник ищется по зарегистрированным именам карт (самое длинное
// совпадение), поэтому пробелы/двоеточия/URL в путях не ломают разбор;
// нераспознанные фрагменты и unmapped-позиции остаются как есть.
// EN: Rewrites `<registered generated source>:<line>:<col>` occurrences in a
// supplied stack string to mapped coordinates, choosing the longest matching
// registered source; unrecognized/unmapped fragments are preserved.
function TJSSourceMapRegistry.MapStack(const AStack: UnicodeString): UnicodeString;
var
  P, I, J, BestIndex, BestLen, LineStart, ColStart: Integer;
  M: TJSSourceMap;
  GenSource, OrigSource, Repl: UnicodeString;
  LineVal, ColVal, OrigLine, OrigCol: Integer;
begin
  Result := '';
  P := 1;
  while P <= Length(AStack) do
  begin
    BestIndex := -1;
    BestLen := 0;
    for I := 0 to FMaps.Count - 1 do
    begin
      M := MapAt(I);
      GenSource := M.GeneratedSource;
      if (Length(GenSource) > BestLen) and
        StackSourceBoundary(AStack, P) and
        (P + Length(GenSource) - 1 <= Length(AStack)) and
        (Copy(AStack, P, Length(GenSource)) = GenSource) then
      begin
        BestLen := Length(GenSource);
        BestIndex := I;
      end;
    end;
    if BestIndex >= 0 then
    begin
      J := P + BestLen;
      if (J <= Length(AStack)) and (AStack[J] = ':') then
      begin
        Inc(J);
        LineStart := J;
        while (J <= Length(AStack)) and (AStack[J] >= '0') and
          (AStack[J] <= '9') do
          Inc(J);
        if (J > LineStart) and (J <= Length(AStack)) and
          (AStack[J] = ':') then
        begin
          LineVal := StrToIntDef(Copy(AStack, LineStart, J - LineStart), -1);
          Inc(J);
          ColStart := J;
          while (J <= Length(AStack)) and (AStack[J] >= '0') and
            (AStack[J] <= '9') do
            Inc(J);
          if (J > ColStart) and
            ((J > Length(AStack)) or
             ((AStack[J] < '0') or (AStack[J] > '9'))) then
          begin
            ColVal := StrToIntDef(Copy(AStack, ColStart, J - ColStart), -1);
            if (LineVal > 0) and (ColVal > 0) and
              MapAt(BestIndex).Map(LineVal, ColVal, OrigSource, OrigLine,
                OrigCol) then
            begin
              Repl := OrigSource + ':' + IntToStr(OrigLine) + ':' +
                IntToStr(OrigCol);
              Result := Result + Repl;
              P := J;
              Continue;
            end;
          end;
        end;
      end;
    end;
    Result := Result + AStack[P];
    Inc(P);
  end;
end;

function Base64Value(C: WideChar): Integer;
begin
  case C of
    'A'..'Z': Result := Ord(C) - Ord('A');
    'a'..'z': Result := Ord(C) - Ord('a') + 26;
    '0'..'9': Result := Ord(C) - Ord('0') + 52;
    '+': Result := 62;
    '/': Result := 63;
  else
    Result := -1;
  end;
end;

// Base64-VLQ из Source Map v3: 5-bit группы, continuation bit 0x20, знак в
// младшем бите итогового значения. Возвращает False на недопустимом символе
// или переполнении.
// EN: Source Map v3 base64-VLQ decoder; returns False on invalid input.
function DecodeVLQ(const S: UnicodeString; var P: Integer;
  out Value: Integer): Boolean;
var
  Digit, Shift: Integer;
  Acc: Int64;
  Continuation, Negative: Boolean;
  C: WideChar;
begin
  Value := 0;
  Acc := 0;
  Shift := 0;
  Negative := False;
  Continuation := True;
  while Continuation do
  begin
    if P > Length(S) then
      Exit(False);
    C := S[P];
    Inc(P);
    Digit := Base64Value(C);
    if Digit < 0 then
      Exit(False);
    Continuation := (Digit and 32) <> 0;
    Digit := Digit and 31;
    Acc := Acc or (Int64(Digit) shl Shift);
    Inc(Shift, 5);
    if Shift > 60 then
      Exit(False);
  end;
  Negative := (Acc and 1) <> 0;
  Acc := Acc shr 1;
  if Negative then
    Acc := -Acc;
  if (Acc < Low(Integer)) or (Acc > High(Integer)) then
    Exit(False);
  Value := Integer(Acc);
  Result := True;
end;

// Проверяет числовое неотрицательное поле JSON-объекта (line/column offset).
// EN: Reads a non-negative integer JSON number field.
function JsonNonNegativeInt(AObj: TJSObject; const AName: UnicodeString;
  out AValue: Integer): Boolean;
var
  V: TJSValue;
  D: Double;
begin
  AValue := 0;
  if AObj = nil then
    Exit(False);
  V := AObj.Get(AName);
  if not V.IsNumber then
    Exit(False);
  D := V.ToNumber;
  if IsNaN(D) or IsInfinite(D) or (D < 0) or (D > High(Integer)) then
    Exit(False);
  AValue := Trunc(D);
  Result := True;
end;

// Добавляет sources и aligned sourcesContent из объекта карты; ASourceBase —
// индекс первого добавленного источника в плоском списке карты.
// EN: Appends sources and aligned sourcesContent from a map object.
procedure TJSSourceMapRegistry.AddSourcesAndContent(AMap: TJSSourceMap;
  ARoot: TJSObject; out ASourceBase: Integer);
var
  SourcesVal, ContentVal, SourceRootVal, ItemVal: TJSValue;
  SourceRootText, SourceName: UnicodeString;
  SourceCount, ContentCount, I: Integer;
begin
  ASourceBase := AMap.Sources.Count;
  SourceRootText := '';
  SourceRootVal := ARoot.Get('sourceRoot');
  if SourceRootVal.IsString then
    SourceRootText := SourceRootVal.StringValue;
  SourcesVal := ARoot.Get('sources');
  SourceCount := 0;
  if SourcesVal is TJSArray then
    SourceCount := Integer(TJSArray(SourcesVal).LengthValue);
  for I := 0 to SourceCount - 1 do
  begin
    ItemVal := TJSArray(SourcesVal).Get(IntToStr(I));
    if ItemVal.IsString then
      SourceName := ItemVal.StringValue
    else
      SourceName := '';
    if SourceRootText <> '' then
      SourceName := SourceRootText + SourceName;
    AMap.Sources.AddName(SourceName);
  end;
  ContentVal := ARoot.Get('sourcesContent');
  ContentCount := 0;
  if ContentVal is TJSArray then
    ContentCount := Integer(TJSArray(ContentVal).LengthValue);
  for I := 0 to SourceCount - 1 do
  begin
    SourceName := '';
    if I < ContentCount then
    begin
      ItemVal := TJSArray(ContentVal).Get(IntToStr(I));
      if ItemVal.IsString then
        SourceName := ItemVal.StringValue;
    end;
    AMap.SourcesContent.AddName(SourceName);
  end;
end;

// Добавляет names из объекта карты; ANameBase — базовый индекс имён секции.
// EN: Appends names from a map object and returns the base name index.
procedure TJSSourceMapRegistry.AddNames(AMap: TJSSourceMap; ARoot: TJSObject;
  out ANameBase: Integer);
var
  NamesVal, ItemVal: TJSValue;
  I, Count: Integer;
begin
  ANameBase := AMap.Names.Count;
  NamesVal := ARoot.Get('names');
  if not (NamesVal is TJSArray) then
    Exit;
  Count := Integer(TJSArray(NamesVal).LengthValue);
  for I := 0 to Count - 1 do
  begin
    ItemVal := TJSArray(NamesVal).Get(IntToStr(I));
    if ItemVal.IsString then
      AMap.Names.AddName(ItemVal.StringValue)
    else
      AMap.Names.AddName('');
  end;
end;

// Разбирает mappings в сегменты; generated column сбрасывается на каждой
// строке (`;`), source/original/name дельты накапливаются между строками.
// ALineOffset/AColumnOffset — 0-based offset секции indexed-map; AColumnOffset
// применяется только к первой строке секции. ASourceBase/ANameBase сдвигают
// локальные индексы секции в плоские списки карты.
// EN: Decodes mappings into segments; generated column resets per line while
// source/original/name deltas accumulate across lines. Offsets/bases flatten
// indexed-map sections into the registry map.
procedure TJSSourceMapRegistry.DecodeMappings(AMap: TJSSourceMap;
  const AMappings: UnicodeString; ALineOffset, AColumnOffset,
  ASourceBase, ANameBase: Integer);
var
  I, FieldCount, GenLine, GenCol, SrcIdx, OrigLine, OrigCol, NameIdx: Integer;
  GlobalLine, GlobalCol, GlobalSrc, GlobalName: Integer;
  Value: Integer;
  Fields: array[0..4] of Integer;
  Seg: TJSSourceMapSegment;
  LineObj: TJSSourceMapLine;
begin
  I := 1;
  GenLine := 1;
  GenCol := 0;
  SrcIdx := 0;
  OrigLine := 0;
  OrigCol := 0;
  NameIdx := 0;
  while I <= Length(AMappings) do
  begin
    if AMappings[I] = ';' then
    begin
      Inc(GenLine);
      GenCol := 0;
      Inc(I);
      Continue;
    end;
    if AMappings[I] = ',' then
    begin
      Inc(I);
      Continue;
    end;
    FieldCount := 0;
    while (I <= Length(AMappings)) and (AMappings[I] <> ';') and
      (AMappings[I] <> ',') do
    begin
      if FieldCount > High(Fields) then
        raise EArgumentException.Create('Source map: too many VLQ fields');
      if not DecodeVLQ(AMappings, I, Value) then
        raise EArgumentException.Create('Source map: invalid VLQ mapping');
      Fields[FieldCount] := Value;
      Inc(FieldCount);
    end;
    if FieldCount = 0 then
      Continue;
    if (FieldCount <> 1) and (FieldCount <> 4) and (FieldCount <> 5) then
      raise EArgumentException.Create('Source map: invalid segment width');
    Inc(GenCol, Fields[0]);
    if FieldCount >= 4 then
    begin
      Inc(SrcIdx, Fields[1]);
      Inc(OrigLine, Fields[2]);
      Inc(OrigCol, Fields[3]);
      GlobalName := -1;
      if FieldCount = 5 then
      begin
        Inc(NameIdx, Fields[4]);
        if NameIdx < 0 then
          raise EArgumentException.Create('Source map: negative mapping value');
        GlobalName := NameIdx + ANameBase;
      end;
      if (GenCol < 0) or (SrcIdx < 0) or (OrigLine < 0) or
        (OrigCol < 0) then
        raise EArgumentException.Create('Source map: negative mapping value');
      GlobalLine := GenLine + ALineOffset;
      GlobalCol := GenCol;
      if GenLine = 1 then
        Inc(GlobalCol, AColumnOffset);
      GlobalSrc := SrcIdx + ASourceBase;
      LineObj := AMap.Lines.FindOrCreateLine(GlobalLine);
      Seg := TJSSourceMapSegment.Create(GlobalLine, GlobalCol, GlobalSrc,
        OrigLine, OrigCol, GlobalName);
      LineObj.Segments.AddSegment(Seg);
    end;
  end;
end;

// Разбирает объект карты (обычный или indexed `sections`) в AMap. Для
// indexed-карты секции рекурсивно разворачиваются; внешние `url`-секции
// отклоняются, так как загрузчик карт отсутствует.
// EN: Parses a regular or indexed map object into AMap; section offsets are
// flattened recursively and external `url` sections are rejected.
procedure TJSSourceMapRegistry.ParseMapObject(AMap: TJSSourceMap;
  ARoot: TJSObject; ALineOffset, AColumnOffset: Integer);
var
  VersionVal, MappingsVal, SectionsVal, SectionVal, OffsetVal: TJSValue;
  SectionsArr: TJSArray;
  SectionObj, OffsetObj: TJSObject;
  I, Count, SectionLine, SectionCol: Integer;
  Mappings: UnicodeString;
  SourceBase, NameBase: Integer;
  ChildLineOffset, ChildColOffset: Integer;
begin
  VersionVal := ARoot.Get('version');
  if VersionVal.IsUndefined or (Trunc(VersionVal.ToNumber) <> 3) then
    raise EArgumentException.Create('Source map: version must be 3');
  SectionsVal := ARoot.Get('sections');
  if SectionsVal is TJSArray then
  begin
    SectionsArr := TJSArray(SectionsVal);
    Count := Integer(SectionsArr.LengthValue);
    for I := 0 to Count - 1 do
    begin
      SectionVal := SectionsArr.Get(IntToStr(I));
      if not SectionVal.IsObject then
        raise EArgumentException.Create('Source map: section must be an object');
      SectionObj := TJSObject(SectionVal);
      OffsetVal := SectionObj.Get('offset');
      if not OffsetVal.IsObject then
        raise EArgumentException.Create('Source map: section offset must be an object');
      OffsetObj := TJSObject(OffsetVal);
      if not JsonNonNegativeInt(OffsetObj, 'line', SectionLine) or
        not JsonNonNegativeInt(OffsetObj, 'column', SectionCol) then
        raise EArgumentException.Create('Source map: invalid section offset');
      SectionVal := SectionObj.Get('map');
      if SectionVal.IsObject then
      begin
        ChildLineOffset := ALineOffset + SectionLine;
        if SectionLine = 0 then
          ChildColOffset := AColumnOffset + SectionCol
        else
          ChildColOffset := SectionCol;
        ParseMapObject(AMap, TJSObject(SectionVal), ChildLineOffset,
          ChildColOffset);
      end
      else
      begin
        SectionVal := SectionObj.Get('url');
        if SectionVal.IsString then
          raise EArgumentException.Create(
            'Source map: indexed section url is not supported')
        else
          raise EArgumentException.Create(
            'Source map: section must contain map or url');
      end;
    end;
    Exit;
  end;
  MappingsVal := ARoot.Get('mappings');
  if not MappingsVal.IsString then
    raise EArgumentException.Create('Source map: mappings must be a string');
  Mappings := MappingsVal.StringValue;
  AddSourcesAndContent(AMap, ARoot, SourceBase);
  AddNames(AMap, ARoot, NameBase);
  DecodeMappings(AMap, Mappings, ALineOffset, AColumnOffset, SourceBase,
    NameBase);
end;

// Парсит Source Map v3 JSON (обычный или indexed) и заменяет карту для
// generated-исходника.
// EN: Parses Source Map v3 JSON (regular or indexed) and replaces the map for
// a generated source.
procedure TJSSourceMapRegistry.RegisterMapJSON(const AGeneratedSource,
  AJsonText: UnicodeString; AJson: TJSJson);
var
  RootVal: TJSValue;
  NewMap, OldMap: TJSSourceMap;
begin
  if Trim(AGeneratedSource) = '' then
    raise EArgumentException.Create('Source map: empty generated source name');
  RootVal := AJson.ParseJSON(AJsonText);
  if not RootVal.IsObject then
    raise EArgumentException.Create('Source map: JSON root must be an object');
  NewMap := TJSSourceMap.Create(AGeneratedSource);
  try
    ParseMapObject(NewMap, TJSObject(RootVal), 0, 0);
    OldMap := FindMap(AGeneratedSource);
    if OldMap <> nil then
    begin
      FMaps.Remove(OldMap);
      OldMap.Free;
    end;
    FMaps.Add(Pointer(NewMap));
    NewMap := nil;
  finally
    NewMap.Free;
  end;
end;

end.
