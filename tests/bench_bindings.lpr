program bench_bindings;
{$mode objfpc
  EN: Diagnostic benchmark for name-resolution cost.
  Purpose: separate binding lookup from VM/GC and compare storage variants:
  linear list by string, linear by NameId, sorted index by NameId, and hash
  by NameId. Also measures current TJSBindingList and TJSEnv
  (ResolveBinding/GetBindingValue/SetMutableBinding), and environment build cost.

  Benchmark is not part of run_tests.sh and does not change the engine. Run:
    ./tests/bench_bindings            — synthetic measurements only;
    ./tests/bench_bindings js         — old JS-level baseline.
  Output is TSV suitable for saving to tmp/ and later analysis.}{$H+}

{ Диагностический benchmark стоимости разрешения имён. / Name-resolution cost benchmark.
  EN: Separates binding lookup cost from VM/GC and compares global-environment storage variants.
  Назначение: отделить lookup binding-ов от VM/GC и сравнить варианты
  хранения: линейный список по строке, линейный по NameId, sorted-index по
  NameId и hash по NameId. Дополнительно замеряется текущий TJSBindingList и
  TJSEnv (ResolveBinding/GetBindingValue/SetMutableBinding), а также стоимость
  построения окружения.

  Benchmark не входит в run_tests.sh и не меняет движок. Запуск:
    ./tests/bench_bindings            — только синтетические замеры;
    ./tests/bench_bindings js         — старый JS-level baseline.
  Вывод — TSV, пригодный для сохранения в tmp/ и последующего анализа.
  EN: Purpose: separate binding-lookup cost from VM/GC and compare storage variants.
  EN: Also measures current TJSBindingList/TJSEnv and environment-build cost.
  EN: Not in run_tests.sh; outputs TSV for analysis. }

uses
  SysUtils, Classes, jscore, jsengine;

type
  TBenchEntry = class
  public
    Name: UnicodeString;
    Id: Integer;
    constructor Create(const AName: UnicodeString; AId: Integer);
  end;

  TBenchEntryCompare = function(Item1, Item2: Pointer): Integer;

  TBenchBucket = class(TList)
  public
    function FindId(AId: Integer): Boolean;
  end;

  TBenchIndexKind = (bikLinearName, bikLinearId, bikSortedId,
    bikInsertSortedId, bikHashId);

  TBenchIndex = class
  public
    constructor Create; virtual;
    destructor Destroy; override;
    procedure Add(const AName: UnicodeString; AId: Integer); virtual; abstract;
    procedure Prepare; virtual;
    function FindByName(const AName: UnicodeString): Boolean; virtual;
    function FindById(AId: Integer): Boolean; virtual;
    function KindName: AnsiString; virtual; abstract;
  end;

  TLinearNameIndex = class(TBenchIndex)
  private
    FItems: TList;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Add(const AName: UnicodeString; AId: Integer); override;
    function FindByName(const AName: UnicodeString): Boolean; override;
    function KindName: AnsiString; override;
  end;

  TLinearIdIndex = class(TBenchIndex)
  private
    FItems: TList;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Add(const AName: UnicodeString; AId: Integer); override;
    function FindById(AId: Integer): Boolean; override;
    function KindName: AnsiString; override;
  end;

  TSortedIdIndex = class(TBenchIndex)
  private
    FOrder: TList;
    FIndex: TList;
    FDirty: Boolean;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Add(const AName: UnicodeString; AId: Integer); override;
    procedure Prepare; override;
    function FindById(AId: Integer): Boolean; override;
    function KindName: AnsiString; override;
  end;

  TInsertSortedIdIndex = class(TBenchIndex)
  private
    FOrder: TList;
    FIndex: TList;
    function LowerBound(AId: Integer): Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Add(const AName: UnicodeString; AId: Integer); override;
    function FindById(AId: Integer): Boolean; override;
    function KindName: AnsiString; override;
  end;

  THashIdIndex = class(TBenchIndex)
  private
    FOrder: TList;
    FBuckets: TList;
    function BucketFor(AId: Integer): TBenchBucket;
    procedure Rehash;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Add(const AName: UnicodeString; AId: Integer); override;
    function FindById(AId: Integer): Boolean; override;
    function KindName: AnsiString; override;
  end;

  TJSBindingListProbe = class
  public
    List: TJSBindingList;
    function Find(const AName: UnicodeString): Boolean;
    function FindId(AId: Integer): Boolean;
  end;

  TJSEnvProbe = class
  public
    Env: TJSEnv;
    UndefinedValue: TJSValue;
    function HasId(AId: Integer): Boolean;
    function ResolveId(AId: Integer): Boolean;
    function GetId(AId: Integer): Boolean;
    function SetId(AId: Integer): Boolean;
  end;

  TFindNameBool = function(const AName: UnicodeString): Boolean of object;
  TFindIdBool = function(AId: Integer): Boolean of object;

const
  Sizes: array[0..5] of Integer = (8, 16, 32, 64, 128, 256);
  PositionNames: array[0..2] of AnsiString = ('first', 'middle', 'last');
  IdBase = 1000;

var
  GChecksum: Int64 = 0;

function NameForIndex(AIndex: Integer): UnicodeString;
begin
  Result := 'v' + UnicodeString(IntToStr(AIndex));
end;

function PositionIndex(ACount, APosition: Integer): Integer;
begin
  case APosition of
    0: Result := 0;
    1: Result := ACount div 2;
  else
    Result := ACount - 1;
  end;
end;

// Предварительное интернирование имён: реальный bytecode-путь получает
// готовый NameId, поэтому env-замеры не должны включать InternName на каждый
// EN: Pre-intern names: real bytecode path gets ready NameId, so env measurements must not
// EN: include InternName per lookup.
// CreateMutableBinding.
function MakeNameIds(AHeap: TJSHeap; ACount: Integer): TList;
var
  I: Integer;
begin
  Result := TList.Create;
  for I := 0 to ACount - 1 do
    Result.Add(Pointer(PtrInt(AHeap.Names.InternName(NameForIndex(I)))));
end;

function IdAt(AIds: TList; AIndex: Integer): Integer;
begin
  Result := Integer(PtrInt(AIds[AIndex]));
end;

function CompareBenchEntryId(Item1, Item2: Pointer): Integer;
var
  A, B: TBenchEntry;
begin
  A := TBenchEntry(Item1);
  B := TBenchEntry(Item2);
  if A.Id < B.Id then
    Result := -1
  else if A.Id > B.Id then
    Result := 1
  else
    Result := 0;
end;

function BucketIndex(AId, ABucketCount: Integer): Integer;
begin
  Result := Integer((Cardinal(AId) * Cardinal(2654435761)) mod
    Cardinal(ABucketCount));
end;

constructor TBenchEntry.Create(const AName: UnicodeString; AId: Integer);
begin
  inherited Create;
  Name := AName;
  Id := AId;
end;

function TBenchBucket.FindId(AId: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if TBenchEntry(Items[I]).Id = AId then
      Exit(True);
  Result := False;
end;

constructor TBenchIndex.Create;
begin
  inherited Create;
end;

destructor TBenchIndex.Destroy;
begin
  inherited Destroy;
end;

procedure TBenchIndex.Prepare;
begin
end;

function TBenchIndex.FindByName(const AName: UnicodeString): Boolean;
begin
  Result := False;
end;

function TBenchIndex.FindById(AId: Integer): Boolean;
begin
  Result := False;
end;

constructor TLinearNameIndex.Create;
begin
  inherited Create;
  FItems := TList.Create;
end;

destructor TLinearNameIndex.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    TBenchEntry(FItems[I]).Free;
  FItems.Free;
  inherited Destroy;
end;

procedure TLinearNameIndex.Add(const AName: UnicodeString; AId: Integer);
begin
  FItems.Add(TBenchEntry.Create(AName, AId));
end;

function TLinearNameIndex.FindByName(const AName: UnicodeString): Boolean;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    if TBenchEntry(FItems[I]).Name = AName then
      Exit(True);
  Result := False;
end;

function TLinearNameIndex.KindName: AnsiString;
begin
  Result := 'linear_name';
end;

constructor TLinearIdIndex.Create;
begin
  inherited Create;
  FItems := TList.Create;
end;

destructor TLinearIdIndex.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    TBenchEntry(FItems[I]).Free;
  FItems.Free;
  inherited Destroy;
end;

procedure TLinearIdIndex.Add(const AName: UnicodeString; AId: Integer);
begin
  FItems.Add(TBenchEntry.Create(AName, AId));
end;

function TLinearIdIndex.FindById(AId: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    if TBenchEntry(FItems[I]).Id = AId then
      Exit(True);
  Result := False;
end;

function TLinearIdIndex.KindName: AnsiString;
begin
  Result := 'linear_id';
end;

constructor TSortedIdIndex.Create;
begin
  inherited Create;
  FOrder := TList.Create;
  FIndex := TList.Create;
  FDirty := False;
end;

destructor TSortedIdIndex.Destroy;
var
  I: Integer;
begin
  for I := 0 to FOrder.Count - 1 do
    TBenchEntry(FOrder[I]).Free;
  FOrder.Free;
  FIndex.Free;
  inherited Destroy;
end;

procedure TSortedIdIndex.Add(const AName: UnicodeString; AId: Integer);
begin
  FOrder.Add(TBenchEntry.Create(AName, AId));
  FDirty := True;
end;

procedure TSortedIdIndex.Prepare;
var
  I: Integer;
begin
  if not FDirty then
    Exit;
  FIndex.Clear;
  for I := 0 to FOrder.Count - 1 do
    FIndex.Add(FOrder[I]);
  FIndex.Sort(@CompareBenchEntryId);
  FDirty := False;
end;

function TSortedIdIndex.FindById(AId: Integer): Boolean;
var
  Lo, Hi, Mid: Integer;
  E: TBenchEntry;
begin
  Prepare;
  Lo := 0;
  Hi := FIndex.Count - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    E := TBenchEntry(FIndex[Mid]);
    if E.Id = AId then
      Exit(True);
    if E.Id < AId then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Result := False;
end;

function TSortedIdIndex.KindName: AnsiString;
begin
  Result := 'sorted_id';
end;

constructor TInsertSortedIdIndex.Create;
begin
  inherited Create;
  FOrder := TList.Create;
  FIndex := TList.Create;
end;

destructor TInsertSortedIdIndex.Destroy;
var
  I: Integer;
begin
  for I := 0 to FOrder.Count - 1 do
    TBenchEntry(FOrder[I]).Free;
  FOrder.Free;
  FIndex.Free;
  inherited Destroy;
end;

function TInsertSortedIdIndex.LowerBound(AId: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := FIndex.Count;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if TBenchEntry(FIndex[Mid]).Id < AId then
      Lo := Mid + 1
    else
      Hi := Mid;
  end;
  Result := Lo;
end;

procedure TInsertSortedIdIndex.Add(const AName: UnicodeString; AId: Integer);
var
  E: TBenchEntry;
  Pos: Integer;
begin
  E := TBenchEntry.Create(AName, AId);
  FOrder.Add(E);
  Pos := LowerBound(AId);
  FIndex.Insert(Pos, E);
end;

function TInsertSortedIdIndex.FindById(AId: Integer): Boolean;
var
  Pos: Integer;
  E: TBenchEntry;
begin
  Pos := LowerBound(AId);
  if Pos >= FIndex.Count then
    Exit(False);
  E := TBenchEntry(FIndex[Pos]);
  Result := E.Id = AId;
end;

function TInsertSortedIdIndex.KindName: AnsiString;
begin
  Result := 'insert_sorted_id';
end;

constructor THashIdIndex.Create;
var
  I: Integer;
begin
  inherited Create;
  FOrder := TList.Create;
  FBuckets := TList.Create;
  for I := 0 to 15 do
    FBuckets.Add(TBenchBucket.Create);
end;

destructor THashIdIndex.Destroy;
var
  I: Integer;
begin
  for I := 0 to FOrder.Count - 1 do
    TBenchEntry(FOrder[I]).Free;
  FOrder.Free;
  for I := 0 to FBuckets.Count - 1 do
    TBenchBucket(FBuckets[I]).Free;
  FBuckets.Free;
  inherited Destroy;
end;

function THashIdIndex.BucketFor(AId: Integer): TBenchBucket;
begin
  Result := TBenchBucket(FBuckets[BucketIndex(AId, FBuckets.Count)]);
end;

procedure THashIdIndex.Rehash;
var
  NewBuckets: TList;
  I, J: Integer;
  E: TBenchEntry;
begin
  NewBuckets := TList.Create;
  for I := 0 to FBuckets.Count * 2 - 1 do
    NewBuckets.Add(TBenchBucket.Create);
  for I := 0 to FOrder.Count - 1 do
  begin
    E := TBenchEntry(FOrder[I]);
    J := BucketIndex(E.Id, NewBuckets.Count);
    TBenchBucket(NewBuckets[J]).Add(E);
  end;
  for I := 0 to FBuckets.Count - 1 do
    TBenchBucket(FBuckets[I]).Free;
  FBuckets.Free;
  FBuckets := NewBuckets;
end;

procedure THashIdIndex.Add(const AName: UnicodeString; AId: Integer);
var
  E: TBenchEntry;
begin
  E := TBenchEntry.Create(AName, AId);
  FOrder.Add(E);
  BucketFor(E.Id).Add(E);
  if FOrder.Count > FBuckets.Count * 2 then
    Rehash;
end;

function THashIdIndex.FindById(AId: Integer): Boolean;
begin
  if FOrder.Count = 0 then
    Exit(False);
  Result := BucketFor(AId).FindId(AId);
end;

function THashIdIndex.KindName: AnsiString;
begin
  Result := 'hash_id';
end;

function CreateBenchIndex(AKind: TBenchIndexKind): TBenchIndex;
begin
  case AKind of
    bikLinearName: Result := TLinearNameIndex.Create;
    bikLinearId: Result := TLinearIdIndex.Create;
    bikSortedId: Result := TSortedIdIndex.Create;
    bikInsertSortedId: Result := TInsertSortedIdIndex.Create;
    bikHashId: Result := THashIdIndex.Create;
  else
    raise EInvalidOp.Create('unknown benchmark index');
  end;
end;

function TJSBindingListProbe.Find(const AName: UnicodeString): Boolean;
begin
  Result := List.Find(AName) <> nil;
end;

function TJSBindingListProbe.FindId(AId: Integer): Boolean;
begin
  Result := List.FindById(AId) <> nil;
end;

function TJSEnvProbe.HasId(AId: Integer): Boolean;
begin
  Result := Env.HasOwnBindingId(AId);
end;

function TJSEnvProbe.ResolveId(AId: Integer): Boolean;
begin
  Result := Env.ResolveBindingId(AId) <> nil;
end;

function TJSEnvProbe.GetId(AId: Integer): Boolean;
begin
  Env.GetBindingValueId(AId, False);
  Result := True;
end;

function TJSEnvProbe.SetId(AId: Integer): Boolean;
begin
  Env.SetMutableBindingId(AId, UndefinedValue, False);
  Result := True;
end;

// Автокалибровка: выполняем чанки по 10k операций, пока замер не достигнет
// 100 мс. Это даёт устойчивое ns/op при разной стоимости вариантов.
// EN: Auto-calibration: run 10k-op chunks until measurement reaches 100 ms. This gives stable
// EN: ns/op across variants with different costs.
function MeasureFindName(AFind: TFindNameBool; const AName: UnicodeString;
  out AOps: Int64): QWord;
const
  Chunk = 10000;
var
  I: Integer;
  Started: QWord;
begin
  GChecksum := 0;
  for I := 1 to Chunk do
    if AFind(AName) then
      Inc(GChecksum);
  AOps := 0;
  Started := GetTickCount64;
  repeat
    for I := 1 to Chunk do
      if AFind(AName) then
        Inc(GChecksum);
    Inc(AOps, Chunk);
  until (GetTickCount64 - Started >= 100) or (AOps >= 100000000);
  Result := GetTickCount64 - Started;
end;

function MeasureFindId(AFind: TFindIdBool; AId: Integer;
  out AOps: Int64): QWord;
const
  Chunk = 10000;
var
  I: Integer;
  Started: QWord;
begin
  GChecksum := 0;
  for I := 1 to Chunk do
    if AFind(AId) then
      Inc(GChecksum);
  AOps := 0;
  Started := GetTickCount64;
  repeat
    for I := 1 to Chunk do
      if AFind(AId) then
        Inc(GChecksum);
    Inc(AOps, Chunk);
  until (GetTickCount64 - Started >= 100) or (AOps >= 100000000);
  Result := GetTickCount64 - Started;
end;

// Замер построения индекса: чанки по 100 построений до 100 мс.
// EN: Index build measurement: chunks of 100 builds until 100 ms.
function MeasureBuild(AKind: TBenchIndexKind; ACount: Integer;
  out ABuilds: Int64): QWord;
const
  Chunk = 100;
var
  I, R: Integer;
  Started: QWord;
  Index: TBenchIndex;
begin
  ABuilds := 0;
  Started := GetTickCount64;
  repeat
    for R := 1 to Chunk do
    begin
      Index := CreateBenchIndex(AKind);
      try
        for I := 0 to ACount - 1 do
          Index.Add(NameForIndex(I), IdBase + I);
        Index.Prepare;
      finally
        Index.Free;
      end;
    end;
    Inc(ABuilds, Chunk);
  until (GetTickCount64 - Started >= 100) or (ABuilds >= 200000);
  Result := GetTickCount64 - Started;
end;

function MeasureEnvBuildName(AHeap: TJSHeap; ACount: Integer;
  out ABuilds: Int64): QWord;
const
  Chunk = 100;
var
  I, R: Integer;
  Started: QWord;
  Env: TJSEnv;
  B: TJSBinding;
begin
  ABuilds := 0;
  Started := GetTickCount64;
  repeat
    for R := 1 to Chunk do
    begin
      Env := TJSEnv.CreateDeclarative(AHeap, nil);
      try
        for I := 0 to ACount - 1 do
        begin
          B := Env.CreateMutableBinding(NameForIndex(I), False);
          B.Value := AHeap.Undefined;
          B.Initialized := True;
        end;
      finally
        Env.Free;
      end;
    end;
    Inc(ABuilds, Chunk);
  until (GetTickCount64 - Started >= 100) or (ABuilds >= 200000);
  Result := GetTickCount64 - Started;
end;

function MeasureEnvBuildId(AHeap: TJSHeap; ACount: Integer; AIds: TList;
  out ABuilds: Int64): QWord;
const
  Chunk = 100;
var
  I, R: Integer;
  Started: QWord;
  Env: TJSEnv;
  B: TJSBinding;
begin
  ABuilds := 0;
  Started := GetTickCount64;
  repeat
    for R := 1 to Chunk do
    begin
      Env := TJSEnv.CreateDeclarative(AHeap, nil);
      try
        for I := 0 to ACount - 1 do
        begin
          B := Env.CreateMutableBindingId(IdAt(AIds, I), False);
          B.Value := AHeap.Undefined;
          B.Initialized := True;
        end;
      finally
        Env.Free;
      end;
    end;
    Inc(ABuilds, Chunk);
  until (GetTickCount64 - Started >= 100) or (ABuilds >= 200000);
  Result := GetTickCount64 - Started;
end;

function MeasureBindingListBuild(ACount: Integer;
  out ABuilds: Int64): QWord;
const
  Chunk = 100;
var
  I, R: Integer;
  Started: QWord;
  List: TJSBindingList;
begin
  ABuilds := 0;
  Started := GetTickCount64;
  repeat
    for R := 1 to Chunk do
    begin
      List := TJSBindingList.Create;
      try
        for I := 0 to ACount - 1 do
          List.AddBinding(TJSBinding.Create(NameForIndex(I), IdBase + I, nil, True, True,
            False));
      finally
        for I := 0 to List.Count - 1 do
          List.BindingAt(I).Free;
        List.Free;
      end;
    end;
    Inc(ABuilds, Chunk);
  until (GetTickCount64 - Started >= 100) or (ABuilds >= 200000);
  Result := GetTickCount64 - Started;
end;

// Один "вызов": построить окружение из N binding-ов, затем выполнить
// A Lookups обращений к последнему имени. Это отделяет стоимость setup-а от
// стоимости lookup-а и показывает, где выгоднее индекс.
// EN: One "call": build environment with N bindings, then perform A lookups of the last name.
// EN: This separates setup cost from lookup cost and shows where index pays off.
function MeasureCombinedIndex(AKind: TBenchIndexKind; ACount, ALookups: Integer;
  out ACalls: Int64): QWord;
const
  Chunk = 50;
var
  I, J, R, TargetIndex, TargetId: Integer;
  Started: QWord;
  Index: TBenchIndex;
  TargetName: UnicodeString;
begin
  ACalls := 0;
  Started := GetTickCount64;
  repeat
    for R := 1 to Chunk do
    begin
      Index := CreateBenchIndex(AKind);
      try
        for I := 0 to ACount - 1 do
          Index.Add(NameForIndex(I), IdBase + I);
        Index.Prepare;
        TargetIndex := ACount - 1;
        TargetName := NameForIndex(TargetIndex);
        TargetId := IdBase + TargetIndex;
        for J := 1 to ALookups do
          if AKind = bikLinearName then
          begin
            if Index.FindByName(TargetName) then
              Inc(GChecksum);
          end
          else if Index.FindById(TargetId) then
            Inc(GChecksum);
      finally
        Index.Free;
      end;
    end;
    Inc(ACalls, Chunk);
  until (GetTickCount64 - Started >= 100) or (ACalls >= 100000);
  Result := GetTickCount64 - Started;
end;

function MeasureEnvCombined(AHeap: TJSHeap; ACount, ALookups: Integer;
  AIds: TList; out ACalls: Int64): QWord;
const
  Chunk = 50;
var
  I, J, R, TargetId: Integer;
  Started: QWord;
  Env: TJSEnv;
  B: TJSBinding;
begin
  ACalls := 0;
  TargetId := IdAt(AIds, ACount - 1);
  Started := GetTickCount64;
  repeat
    for R := 1 to Chunk do
    begin
      Env := TJSEnv.CreateDeclarative(AHeap, nil);
      try
        for I := 0 to ACount - 1 do
        begin
          B := Env.CreateMutableBindingId(IdAt(AIds, I), False);
          B.Value := AHeap.Undefined;
          B.Initialized := True;
        end;
        for J := 1 to ALookups do
          Env.GetBindingValueId(TargetId, False);
      finally
        Env.Free;
      end;
    end;
    Inc(ACalls, Chunk);
  until (GetTickCount64 - Started >= 100) or (ACalls >= 100000);
  Result := GetTickCount64 - Started;
end;

procedure ReportLookup(const ASection, AVariant: AnsiString; ACount,
  APosition, ADepth: Integer; AOps: Int64; AMs: QWord; AChecksum: Int64);
var
  NsPerOp: Double;
begin
  if AOps = 0 then
    NsPerOp := 0
  else
    NsPerOp := AMs * 1000000.0 / AOps;
  WriteLn(ASection, #9, AVariant, #9, ACount, #9, PositionNames[APosition],
    #9, ADepth, #9, AOps, #9, AMs, #9, FormatFloat('0.00', NsPerOp),
    #9, AChecksum);
end;

procedure ReportBuild(const ASection, AVariant: AnsiString; ACount: Integer;
  ABuilds: Int64; AMs: QWord);
var
  NsPerBuild: Double;
begin
  if ABuilds = 0 then
    NsPerBuild := 0
  else
    NsPerBuild := AMs * 1000000.0 / ABuilds;
  WriteLn(ASection, #9, AVariant, #9, ACount, #9, '-', #9, 1, #9,
    ABuilds, #9, AMs, #9, FormatFloat('0.00', NsPerBuild), #9, 0);
end;

procedure BenchStructures;
var
  Kind: TBenchIndexKind;
  N, I, PosIdx, TargetIndex, TargetId: Integer;
  Index: TBenchIndex;
  Ops: Int64;
  Ms: QWord;
  TargetName: UnicodeString;
begin
  WriteLn('section'#9'variant'#9'N'#9'position'#9'depth'#9'ops'#9'ms'#9'ns_per_op'#9'checksum');
  for Kind := Low(TBenchIndexKind) to High(TBenchIndexKind) do
    for N in Sizes do
      for PosIdx := 0 to 2 do
      begin
        Index := CreateBenchIndex(Kind);
        try
          for I := 0 to N - 1 do
            Index.Add(NameForIndex(I), IdBase + I);
          Index.Prepare;
          TargetIndex := PositionIndex(N, PosIdx);
          TargetName := NameForIndex(TargetIndex);
          TargetId := IdBase + TargetIndex;
          if Kind = bikLinearName then
            Ms := MeasureFindName(@Index.FindByName, TargetName, Ops)
          else
            Ms := MeasureFindId(@Index.FindById, TargetId, Ops);
          ReportLookup('lookup', Index.KindName, N, PosIdx, 1, Ops, Ms,
            GChecksum);
        finally
          Index.Free;
        end;
      end;
end;

procedure BenchStructureBuilds;
var
  Kind: TBenchIndexKind;
  N: Integer;
  Builds: Int64;
  Ms: QWord;
  Index: TBenchIndex;
begin
  for Kind := Low(TBenchIndexKind) to High(TBenchIndexKind) do
  begin
    Index := CreateBenchIndex(Kind);
    try
      for N in Sizes do
      begin
        Ms := MeasureBuild(Kind, N, Builds);
        ReportBuild('build', Index.KindName, N, Builds, Ms);
      end;
    finally
      Index.Free;
    end;
  end;
end;

procedure BenchExistingList;
var
  N, I, PosIdx, TargetIndex, TargetId: Integer;
  List: TJSBindingList;
  Probe: TJSBindingListProbe;
  Ops: Int64;
  Ms: QWord;
  TargetName: UnicodeString;
begin
  for N in Sizes do
  begin
    List := TJSBindingList.Create;
    try
      for I := 0 to N - 1 do
        List.AddBinding(TJSBinding.Create(NameForIndex(I), IdBase + I, nil,
          True, True, False));
      Probe := TJSBindingListProbe.Create;
      try
        Probe.List := List;
        for PosIdx := 0 to 2 do
        begin
          TargetIndex := PositionIndex(N, PosIdx);
          TargetName := NameForIndex(TargetIndex);
          TargetId := IdBase + TargetIndex;
          Ms := MeasureFindName(@Probe.Find, TargetName, Ops);
          ReportLookup('lookup', 'binding_list', N, PosIdx, 1, Ops, Ms,
            GChecksum);
          Ms := MeasureFindId(@Probe.FindId, TargetId, Ops);
          ReportLookup('lookup', 'binding_list_id', N, PosIdx, 1, Ops, Ms,
            GChecksum);
        end;
      finally
        Probe.Free;
      end;
    finally
      for I := 0 to List.Count - 1 do
        List.BindingAt(I).Free;
      List.Free;
    end;
  end;
end;

procedure BenchExistingEnv;
var
  AHeap: TJSHeap;
  N, I, PosIdx, TargetIndex, TargetId: Integer;
  Env: TJSEnv;
  Ids: TList;
  Probe: TJSEnvProbe;
  Ops: Int64;
  Ms: QWord;
  B: TJSBinding;
begin
  AHeap := TJSHeap.Create;
  AHeap.AutoGC := False;
  try
    for N in Sizes do
    begin
      Ids := MakeNameIds(AHeap, N);
      Env := TJSEnv.CreateDeclarative(AHeap, nil);
      try
        for I := 0 to N - 1 do
        begin
          B := Env.CreateMutableBindingId(IdAt(Ids, I), False);
          B.Value := AHeap.Undefined;
          B.Initialized := True;
        end;
        Probe := TJSEnvProbe.Create;
        try
          Probe.Env := Env;
          Probe.UndefinedValue := AHeap.Undefined;
          for PosIdx := 0 to 2 do
          begin
            TargetIndex := PositionIndex(N, PosIdx);
            TargetId := IdAt(Ids, TargetIndex);
            Ms := MeasureFindId(@Probe.HasId, TargetId, Ops);
            ReportLookup('lookup', 'env_has', N, PosIdx, 1, Ops, Ms, GChecksum);
            Ms := MeasureFindId(@Probe.ResolveId, TargetId, Ops);
            ReportLookup('lookup', 'env_resolve', N, PosIdx, 1, Ops, Ms,
              GChecksum);
            Ms := MeasureFindId(@Probe.GetId, TargetId, Ops);
            ReportLookup('lookup', 'env_get', N, PosIdx, 1, Ops, Ms, GChecksum);
            Ms := MeasureFindId(@Probe.SetId, TargetId, Ops);
            ReportLookup('lookup', 'env_set', N, PosIdx, 1, Ops, Ms, GChecksum);
          end;
        finally
          Probe.Free;
        end;
      finally
        Env.Free;
        Ids.Free;
      end;
    end;
  finally
    AHeap.Free;
  end;
end;

procedure BenchCombined;
const
  LookupCounts: array[0..2] of Integer = (1, 10, 100);
var
  AHeap: TJSHeap;
  Kind: TBenchIndexKind;
  N, L: Integer;
  Calls: Int64;
  Ms: QWord;
  Index: TBenchIndex;
  Ids: TList;
begin
  for Kind := Low(TBenchIndexKind) to High(TBenchIndexKind) do
  begin
    Index := CreateBenchIndex(Kind);
    try
      for N in Sizes do
        for L in LookupCounts do
        begin
          Ms := MeasureCombinedIndex(Kind, N, L, Calls);
          ReportLookup('combined', Index.KindName, N, 2, L, Calls, Ms,
            GChecksum);
        end;
    finally
      Index.Free;
    end;
  end;
  AHeap := TJSHeap.Create;
  AHeap.AutoGC := False;
  try
    for N in Sizes do
    begin
      Ids := MakeNameIds(AHeap, N);
      try
        for L in LookupCounts do
        begin
          Ms := MeasureEnvCombined(AHeap, N, L, Ids, Calls);
          ReportLookup('combined', 'env_get', N, 2, L, Calls, Ms, GChecksum);
        end;
      finally
        Ids.Free;
      end;
    end;
  finally
    AHeap.Free;
  end;
end;

procedure BenchEnvDepth;
const
  DepthValues: array[0..3] of Integer = (1, 2, 4, 8);
  EnvSize = 32;
var
  AHeap: TJSHeap;
  Envs: TList;
  Env, Root: TJSEnv;
  Probe: TJSEnvProbe;
  Depth, I: Integer;
  Ops: Int64;
  Ms: QWord;
  TargetId: Integer;
  Ids: TList;
  B: TJSBinding;
begin
  AHeap := TJSHeap.Create;
  AHeap.AutoGC := False;
  try
    for Depth in DepthValues do
    begin
      Envs := TList.Create;
      try
        Root := TJSEnv.CreateDeclarative(AHeap, nil);
        Envs.Add(Root);
        Ids := MakeNameIds(AHeap, EnvSize);
        try
          for I := 0 to EnvSize - 1 do
          begin
            B := Root.CreateMutableBindingId(IdAt(Ids, I), False);
            B.Value := AHeap.Undefined;
            B.Initialized := True;
          end;
        finally
          Ids.Free;
        end;
        Env := Root;
        for I := 2 to Depth do
        begin
          Env := TJSEnv.CreateDeclarative(AHeap, Env);
          Envs.Add(Env);
        end;
        TargetId := AHeap.Names.InternName(NameForIndex(0));
        Probe := TJSEnvProbe.Create;
        try
          Probe.Env := Env;
          Probe.UndefinedValue := AHeap.Undefined;
          Ms := MeasureFindId(@Probe.ResolveId, TargetId, Ops);
          ReportLookup('depth', 'env_resolve', EnvSize, 0, Depth, Ops, Ms,
            GChecksum);
          Ms := MeasureFindId(@Probe.GetId, TargetId, Ops);
          ReportLookup('depth', 'env_get', EnvSize, 0, Depth, Ops, Ms,
            GChecksum);
          Ms := MeasureFindId(@Probe.SetId, TargetId, Ops);
          ReportLookup('depth', 'env_set', EnvSize, 0, Depth, Ops, Ms,
            GChecksum);
        finally
          Probe.Free;
        end;
      finally
        for I := Envs.Count - 1 downto 0 do
          TJSEnv(Envs[I]).Free;
        Envs.Free;
      end;
    end;
  finally
    AHeap.Free;
  end;
end;

procedure BenchEnvBuild;
const
  BuildSizes: array[0..5] of Integer = (8, 16, 32, 64, 128, 256);
var
  AHeap: TJSHeap;
  N: Integer;
  Builds: Int64;
  Ms: QWord;
  Ids: TList;
begin
  AHeap := TJSHeap.Create;
  AHeap.AutoGC := False;
  try
    for N in BuildSizes do
    begin
      Ids := MakeNameIds(AHeap, N);
      try
        Ms := MeasureEnvBuildId(AHeap, N, Ids, Builds);
        ReportBuild('build', 'env_id', N, Builds, Ms);
      finally
        Ids.Free;
      end;
      Ms := MeasureEnvBuildName(AHeap, N, Builds);
      ReportBuild('build', 'env_name', N, Builds, Ms);
      Ms := MeasureBindingListBuild(N, Builds);
      ReportBuild('build', 'binding_list', N, Builds, Ms);
    end;
  finally
    AHeap.Free;
  end;
end;

// Старый JS-level baseline: полезен как проверка, что синтетические выводы
// согласуются с реальным выполнением, но не используется для выбора структуры.
// EN: Old JS-level baseline: useful as a sanity check that synthetic results match real
// EN: execution, but not used for structure selection.
function MakeReadSource(N, Iterations: Integer): UnicodeString;
var
  I: Integer;
  S: UnicodeString;
begin
  S := 'function bench() {' + #10 + '  var ';
  for I := 0 to N - 1 do
  begin
    if I > 0 then
      S := S + ',';
    S := S + 'v' + UnicodeString(IntToStr(I)) + '=0';
  end;
  S := S + ',s=0,i=0;' + #10 +
    '  for (i=0; i<' + UnicodeString(IntToStr(Iterations)) + '; i++) {' + #10 +
    '    s += v' + UnicodeString(IntToStr(N - 1)) + ';' + #10 +
    '  }' + #10 +
    '  return s;' + #10 +
    '}' + #10 +
    'bench();';
  Result := S;
end;

function MakeReadWriteSource(N, Iterations: Integer): UnicodeString;
var
  I: Integer;
  S: UnicodeString;
begin
  S := 'function bench() {' + #10 + '  var ';
  for I := 0 to N - 1 do
  begin
    if I > 0 then
      S := S + ',';
    S := S + 'v' + UnicodeString(IntToStr(I)) + '=0';
  end;
  S := S + ',s=0,i=0;' + #10 +
    '  for (i=0; i<' + UnicodeString(IntToStr(Iterations)) + '; i++) {' + #10 +
    '    v' + UnicodeString(IntToStr(N - 1)) + ' = i;' + #10 +
    '    s += v' + UnicodeString(IntToStr(N - 1)) + ';' + #10 +
    '  }' + #10 +
    '  return s;' + #10 +
    '}' + #10 +
    'bench();';
  Result := S;
end;

function MakeSumSource(N, Iterations: Integer): UnicodeString;
var
  I: Integer;
  S: UnicodeString;
begin
  S := 'function bench() {' + #10 + '  var ';
  for I := 0 to N - 1 do
  begin
    if I > 0 then
      S := S + ',';
    S := S + 'v' + UnicodeString(IntToStr(I)) + '=' + UnicodeString(IntToStr(I));
  end;
  S := S + ',s=0,i=0;' + #10 +
    '  for (i=0; i<' + UnicodeString(IntToStr(Iterations)) + '; i++) {' + #10 +
    '    s += v0';
  for I := 1 to N - 1 do
    S := S + '+v' + UnicodeString(IntToStr(I));
  S := S + ';' + #10 +
    '  }' + #10 +
    '  return s;' + #10 +
    '}' + #10 +
    'bench();';
  Result := S;
end;

procedure RunJSCase(const AName: AnsiString; N, Iterations: Integer;
  const ASource: UnicodeString);
var
  E: TJSEngine;
  Started, Elapsed: QWord;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    Started := GetTickCount64;
    V := E.Evaluate(ASource, UnicodeString(AName));
    Elapsed := GetTickCount64 - Started;
    WriteLn('js'#9, AName, #9, N, #9, Iterations, #9, Elapsed, #9,
      V.ToString);
  finally
    E.Free;
  end;
end;

procedure BenchJS;
var
  N: Integer;
begin
  WriteLn('section'#9'case'#9'N'#9'iterations'#9'ms'#9'result');
  for N in Sizes do
    RunJSCase('read', N, 200000, MakeReadSource(N, 200000));
  for N in Sizes do
    RunJSCase('readwrite', N, 100000, MakeReadWriteSource(N, 100000));
  for N in Sizes do
    RunJSCase('sum', N, 2000, MakeSumSource(N, 2000));
end;

begin
  if (ParamCount >= 1) and (ParamStr(1) = 'js') then
  begin
    BenchJS;
    Exit;
  end;

  BenchStructures;
  BenchExistingList;
  BenchExistingEnv;
  BenchEnvDepth;
  BenchCombined;
  BenchEnvBuild;
  BenchStructureBuilds;
end.
