program profile_runner;
{$mode objfpc}{$H+}

{ profile_runner — консольный профилировщик CorvusJS на базе встроенного
  runtime-профилировщика TJSEngine (ProfilingEnabled, ProfileSampleInterval,
  OnProfileSample) и счётчиков опкодов/пар TJSVM.
  Назначение: запустить JS-файл (опционально с Test262 harness), собрать
  время, число опкодов, Mops/s, GC/память, ТОП опкодов/пар и горячие
  функции/строки по сэмплам, вывести структурированный отчёт.
  Устройство: один TJSEngine на запуск; harness исполняется с выключенным
  профилированием, затем счётчики сбрасываются и профилируется целевой файл.
  Сэмплы агрегируются в per-run хэш-картах (TList-наследники, без дженериков
  и динамических массивов). При сборке с -dJS_OP_PROFILE доступны fallthrough
  пары опкодов; stderr-дамп TJSVM отключается.
  Связи: использует публичный jsengine/jscore; запускается из bench/ и
  вручную; отчёт — docs/PROFILE_REPORT.md. }

uses
  SysUtils, Classes, jscore, jslexer, jsengine;

const
  MaxTop = 64;

type
  TTopIdxArray = array[0..MaxTop - 1] of Integer;
  TTopCntArray = array[0..MaxTop - 1] of Int64;

  TProfEntry = class
  public
    Key: UnicodeString;
    SourceName: UnicodeString;
    FunctionName: UnicodeString;
    Line: Integer;
    Column: Integer;
    Count: Int64;
    Picked: Boolean;
  end;

  TProfBucket = class(TList)
  public
    function FindEntry(const AKey: UnicodeString): TProfEntry;
  end;

  TProfMap = class
  private
    FBuckets: TList;
    FEntries: TList;
    FCount: Integer;
    procedure Rehash;
  public
    constructor Create;
    destructor Destroy; override;
    function AddEntry(const AKey, ASource, AFunction: UnicodeString;
      ALine, AColumn: Integer): TProfEntry;
    function EntryAt(AIndex: Integer): TProfEntry; inline;
    property Count: Integer read FCount;
  end;

  TProfileCollector = class
  public
    Functions: TProfMap;
    Lines: TProfMap;
    SampleCount: Int64;
    constructor Create;
    destructor Destroy; override;
    procedure HandleSample(AEngine: TJSEngine;
      const ASourceName: UnicodeString; ALine, AColumn: Integer;
      const AFunctionName: UnicodeString; AOpcode: Integer; ADepth: Integer);
  end;

  TTest262Host = class
  public
    function GCFunction(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CreateRealmFunction(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function QuietPrint(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  end;

function HashWide(const S: UnicodeString): LongWord;
var
  I: Integer;
begin
  Result := 2166136261;
  for I := 1 to Length(S) do
  begin
    Result := Result xor LongWord(Ord(S[I]));
    Result := Result * 16777619;
  end;
end;

function TProfBucket.FindEntry(const AKey: UnicodeString): TProfEntry;
var
  I: Integer;
  E: TProfEntry;
begin
  for I := 0 to Count - 1 do
  begin
    E := TProfEntry(Items[I]);
    if E.Key = AKey then
      Exit(E);
  end;
  Result := nil;
end;

constructor TProfMap.Create;
var
  I: Integer;
begin
  inherited Create;
  FBuckets := TList.Create;
  FEntries := TList.Create;
  for I := 0 to 63 do
    FBuckets.Add(TProfBucket.Create);
end;

destructor TProfMap.Destroy;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do
    TProfEntry(FEntries[I]).Free;
  FEntries.Free;
  for I := 0 to FBuckets.Count - 1 do
    TProfBucket(FBuckets[I]).Free;
  FBuckets.Free;
  inherited Destroy;
end;

procedure TProfMap.Rehash;
var
  NewBuckets: TList;
  I, J: Integer;
  E: TProfEntry;
begin
  NewBuckets := TList.Create;
  for I := 0 to FBuckets.Count * 2 - 1 do
    NewBuckets.Add(TProfBucket.Create);
  for I := 0 to FEntries.Count - 1 do
  begin
    E := TProfEntry(FEntries[I]);
    J := Integer(HashWide(E.Key) mod Cardinal(NewBuckets.Count));
    TProfBucket(NewBuckets[J]).Add(E);
  end;
  for I := 0 to FBuckets.Count - 1 do
    TProfBucket(FBuckets[I]).Free;
  FBuckets.Free;
  FBuckets := NewBuckets;
end;

function TProfMap.AddEntry(const AKey, ASource, AFunction: UnicodeString;
  ALine, AColumn: Integer): TProfEntry;
var
  Bucket: TProfBucket;
  Idx: Integer;
begin
  Idx := Integer(HashWide(AKey) mod Cardinal(FBuckets.Count));
  Bucket := TProfBucket(FBuckets[Idx]);
  Result := Bucket.FindEntry(AKey);
  if Result = nil then
  begin
    Result := TProfEntry.Create;
    Result.Key := AKey;
    Result.SourceName := ASource;
    Result.FunctionName := AFunction;
    Result.Line := ALine;
    Result.Column := AColumn;
    Result.Count := 0;
    Result.Picked := False;
    FEntries.Add(Result);
    Bucket.Add(Result);
    Inc(FCount);
    if FCount > FBuckets.Count * 2 then
      Rehash;
  end;
  Inc(Result.Count);
end;

function TProfMap.EntryAt(AIndex: Integer): TProfEntry;
begin
  Result := TProfEntry(FEntries[AIndex]);
end;

constructor TProfileCollector.Create;
begin
  inherited Create;
  Functions := TProfMap.Create;
  Lines := TProfMap.Create;
  SampleCount := 0;
end;

destructor TProfileCollector.Destroy;
begin
  Lines.Free;
  Functions.Free;
  inherited Destroy;
end;

procedure TProfileCollector.HandleSample(AEngine: TJSEngine;
  const ASourceName: UnicodeString; ALine, AColumn: Integer;
  const AFunctionName: UnicodeString; AOpcode: Integer; ADepth: Integer);
var
  FuncLabel, Key: UnicodeString;
begin
  Inc(SampleCount);
  if AFunctionName = '' then
    FuncLabel := '<script>'
  else
    FuncLabel := AFunctionName;
  Key := ASourceName + #9 + FuncLabel;
  Functions.AddEntry(Key, ASourceName, FuncLabel, 0, 0);
  Key := ASourceName + #9 + FuncLabel + #9 + IntToStr(ALine) + ':' +
    IntToStr(AColumn);
  Lines.AddEntry(Key, ASourceName, FuncLabel, ALine, AColumn);
end;

function TTest262Host.GCFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Engine: TJSEngine;
begin
  Engine := TJSEngine(AUserData);
  Engine.CollectGarbage;
  Result := Engine.UndefinedValue;
end;

function TTest262Host.CreateRealmFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Engine: TJSEngine;
  R: TJSRealm;
begin
  Engine := TJSEngine(AUserData);
  R := Engine.CreateRealm;
  Engine.RegisterFunctionInRealm(R, '__corvus_test262_gc__',
    @GCFunction, Pointer(Engine));
  Engine.RegisterFunctionInRealm(R, '__corvus_test262_create_realm__',
    @Self.CreateRealmFunction, Pointer(Engine));
  Engine.SetRealmGlobalValue(R, '__corvus_test262_ishtmldda__',
    Engine.NewIsHTMLDDAFunctionInRealm(R));
  Result := Engine.RealmGlobal(R);
end;

function TTest262Host.QuietPrint(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := TJSEngine(AUserData).UndefinedValue;
end;

procedure PrintException(E: Exception);
begin
  Flush(Output);
  if E is EJSSyntaxError then
    WriteLn(StdErr, 'SyntaxError: ', E.Message, ' at ',
      EJSSyntaxError(E).Line, ':', EJSSyntaxError(E).Column)
  else if E is EJSThrow then
  begin
    if EJSThrow(E).Value <> nil then
      WriteLn(StdErr, 'Uncaught: ', UTF8Encode(EJSThrow(E).Value.ToString))
    else
      WriteLn(StdErr, 'Uncaught: ', E.Message);
  end
  else
    WriteLn(StdErr, 'Error: ', E.Message);
  Flush(StdErr);
end;

function ReadTextFile(const AFileName: string; out AText: UnicodeString;
  out AError: string): Boolean;
var
  Stream: TFileStream;
  Raw: AnsiString;
begin
  Result := False;
  AText := '';
  AError := '';
  try
    Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  except
    on E: Exception do
    begin
      AError := E.Message;
      Exit;
    end;
  end;
  try
    SetLength(Raw, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Raw[1], Stream.Size);
    AText := UTF8Decode(Raw);
    Result := True;
  except
    on E: Exception do
      AError := E.Message;
  end;
  Stream.Free;
end;

procedure InsertTop(AKey1, AKey2: Integer; ACount: Int64;
  var AKeys1, AKeys2: TTopIdxArray; var ACnts: TTopCntArray;
  var AN: Integer; ALimit: Integer);
var
  Idx, Shift: Integer;
begin
  if (ACount <= 0) or (ALimit <= 0) then
    Exit;
  if ALimit > MaxTop then
    ALimit := MaxTop;
  Idx := 0;
  while (Idx < AN) and (ACnts[Idx] >= ACount) do
    Inc(Idx);
  if Idx >= ALimit then
    Exit;
  Shift := AN;
  if Shift >= ALimit then
    Shift := ALimit - 1;
  while Shift > Idx do
  begin
    AKeys1[Shift] := AKeys1[Shift - 1];
    AKeys2[Shift] := AKeys2[Shift - 1];
    ACnts[Shift] := ACnts[Shift - 1];
    Dec(Shift);
  end;
  AKeys1[Idx] := AKey1;
  AKeys2[Idx] := AKey2;
  ACnts[Idx] := ACount;
  if AN < ALimit then
    Inc(AN);
end;

function Fmt2(V: Double): string;
begin
  Result := FormatFloat('0.00', V, DefaultFormatSettings);
end;

function Fmt3(V: Double): string;
begin
  Result := FormatFloat('0.000', V, DefaultFormatSettings);
end;

procedure PrintTopFunctions(AMap: TProfMap; ALimit: Integer;
  ATotal: Int64);
var
  I, K, BestIdx: Integer;
  E, Best: TProfEntry;
  Pct: Double;
begin
  WriteLn('FUNCTIONS');
  if ATotal <= 0 then
  begin
    WriteLn('  (no samples)');
    Exit;
  end;
  for I := 0 to AMap.Count - 1 do
    AMap.EntryAt(I).Picked := False;
  for K := 1 to ALimit do
  begin
    Best := nil;
    BestIdx := -1;
    for I := 0 to AMap.Count - 1 do
    begin
      E := AMap.EntryAt(I);
      if (not E.Picked) and ((Best = nil) or (E.Count > Best.Count)) then
      begin
        Best := E;
        BestIdx := I;
      end;
    end;
    if (Best = nil) or (Best.Count = 0) then
      Break;
    Best.Picked := True;
    Pct := Best.Count * 100.0 / ATotal;
    WriteLn('  ', K, #9, Best.Count, #9, Fmt2(Pct), '%', #9,
      UTF8Encode(Best.FunctionName), #9, UTF8Encode(Best.SourceName));
    if BestIdx < 0 then ;
  end;
end;

procedure PrintTopLines(AMap: TProfMap; ALimit: Integer; ATotal: Int64);
var
  I, K: Integer;
  E, Best: TProfEntry;
  Pct: Double;
begin
  WriteLn('LINES');
  if ATotal <= 0 then
  begin
    WriteLn('  (no samples)');
    Exit;
  end;
  for I := 0 to AMap.Count - 1 do
    AMap.EntryAt(I).Picked := False;
  for K := 1 to ALimit do
  begin
    Best := nil;
    for I := 0 to AMap.Count - 1 do
    begin
      E := AMap.EntryAt(I);
      if (not E.Picked) and ((Best = nil) or (E.Count > Best.Count)) then
        Best := E;
    end;
    if (Best = nil) or (Best.Count = 0) then
      Break;
    Best.Picked := True;
    Pct := Best.Count * 100.0 / ATotal;
    WriteLn('  ', K, #9, Best.Count, #9, Fmt2(Pct), '%', #9,
      UTF8Encode(Best.FunctionName), #9, UTF8Encode(Best.SourceName), ':',
      Best.Line, ':', Best.Column);
  end;
end;

procedure PrintUsage;
begin
  WriteLn('usage: profile_runner [options] file.js');
  WriteLn('  --harness <file>       evaluate Test262/harness script first');
  WriteLn('  --test262              enable Test262 host hooks ($262)');
  WriteLn('  --pump                 drain deferred/async queue after script');
  WriteLn('  --sample-interval <N>  profile sample interval in opcodes (default 5000)');
  WriteLn('  --top <N>              number of entries in each TOP list (default 15)');
  WriteLn('  --label <name>         label printed in profile_begin');
  WriteLn('  --quiet                suppress JS print/console.log output');
end;

var
  TargetFile, HarnessFile, LabelText: string;
  Test262Mode, PumpMode, QuietMode: Boolean;
  SampleInterval, TopLimit: Integer;
  I: Integer;
  Engine: TJSEngine;
  Host: TTest262Host;
  Collector: TProfileCollector;
  Source: UnicodeString;
  ReadError: string;
  StartTick, EndTick: QWord;
  Elapsed: Int64;
  BeforeMemory, AfterMemory, MemDelta: Int64;
  BeforeGC, GCDelta, Instructions, PairTotal, Samples: Int64;
  Mops: Double;
  OpIdx, OpIdx2, OpN, PairN: Integer;
  OpKeys1, OpKeys2, PairKeys1, PairKeys2: TTopIdxArray;
  OpCnts, PairCnts: TTopCntArray;
  Count: Int64;
  Rank: Integer;
  Flag: TJSValue;
  Processed: Integer;
  Due, NowMs, WaitMs: Int64;
  PairsAvailable: Boolean;

  procedure ParseArgs;
  var
    P: Integer;
    Arg: string;
  begin
    TargetFile := '';
    HarnessFile := '';
    LabelText := '';
    Test262Mode := False;
    PumpMode := False;
    QuietMode := False;
    SampleInterval := 5000;
    TopLimit := 15;
    P := 1;
    while P <= ParamCount do
    begin
      Arg := ParamStr(P);
      if Arg = '--harness' then
      begin
        Inc(P);
        if P > ParamCount then
          raise Exception.Create('--harness requires a file');
        HarnessFile := ParamStr(P);
      end
      else if Arg = '--test262' then
        Test262Mode := True
      else if Arg = '--pump' then
        PumpMode := True
      else if Arg = '--quiet' then
        QuietMode := True
      else if Arg = '--sample-interval' then
      begin
        Inc(P);
        if P > ParamCount then
          raise Exception.Create('--sample-interval requires a number');
        SampleInterval := StrToIntDef(ParamStr(P), 5000);
        if SampleInterval < 0 then
          SampleInterval := 0;
      end
      else if Arg = '--top' then
      begin
        Inc(P);
        if P > ParamCount then
          raise Exception.Create('--top requires a number');
        TopLimit := StrToIntDef(ParamStr(P), 15);
        if TopLimit < 1 then
          TopLimit := 1;
        if TopLimit > MaxTop then
          TopLimit := MaxTop;
      end
      else if Arg = '--label' then
      begin
        Inc(P);
        if P > ParamCount then
          raise Exception.Create('--label requires a value');
        LabelText := ParamStr(P);
      end
      else if (Arg = '-h') or (Arg = '--help') then
      begin
        PrintUsage;
        Halt(0);
      end
      else if Copy(Arg, 1, 2) = '--' then
        raise Exception.Create('unknown option: ' + Arg)
      else
      begin
        if TargetFile <> '' then
          raise Exception.Create('only one target file is supported');
        TargetFile := Arg;
      end;
      Inc(P);
    end;
    if TargetFile = '' then
      raise Exception.Create('target file is required');
    if LabelText = '' then
      LabelText := ExtractFileName(TargetFile);
  end;

begin
  ExitCode := 0;
  try
    ParseArgs;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'profile_runner: ', E.Message);
      PrintUsage;
      Halt(2);
    end;
  end;

  Engine := TJSEngine.Create;
  Host := TTest262Host.Create;
  Collector := nil;
  try
    try
    if Test262Mode then
    begin
      Engine.RegisterFunction('__corvus_test262_gc__', @Host.GCFunction,
        Pointer(Engine));
      Engine.RegisterFunction('__corvus_test262_create_realm__',
        @Host.CreateRealmFunction, Pointer(Engine));
      Engine.SetGlobal('__corvus_test262_ishtmldda__',
        Engine.NewIsHTMLDDAFunctionInRealm(nil));
    end;

    if QuietMode then
      Engine.RegisterFunction('print', @Host.QuietPrint, Pointer(Engine));

    if HarnessFile <> '' then
    begin
      if not ReadTextFile(HarnessFile, Source, ReadError) then
      begin
        WriteLn(StdErr, 'cannot read harness: ', HarnessFile, ': ', ReadError);
        ExitCode := 1;
        Exit;
      end;
      Engine.Evaluate(Source, UnicodeString(HarnessFile));
    end;

    if not ReadTextFile(TargetFile, Source, ReadError) then
    begin
      WriteLn(StdErr, 'cannot read target: ', TargetFile, ': ', ReadError);
      ExitCode := 1;
      Exit;
    end;

    Engine.ProfilerEnabled := False;
    Engine.ResetProfiler;
    Engine.ProfilerSetOpProfileDumpEnabled(False);
    Engine.ProfilerSampleInterval := SampleInterval;
    Collector := TProfileCollector.Create;
    Engine.OnProfileSample := @Collector.HandleSample;
    BeforeMemory := Engine.MemoryUsed;
    BeforeGC := Engine.GCCollectionCount;
    StartTick := GetTickCount64;
    Engine.ProfilerEnabled := True;
    try
      Engine.Evaluate(Source, UnicodeString(TargetFile));
      if Test262Mode or PumpMode then
      begin
        while True do
        begin
          if Test262Mode then
          begin
            Flag := Engine.GetGlobal('__corvus_test262_async_done__');
            if (Flag <> nil) and Flag.IsBoolean and Flag.BoolValue then
              Break;
          end;
          if Engine.DeferredCount = 0 then
            Break;
          Processed := Engine.ProcessDeferred;
          if Engine.DeferredErrorCount > 0 then
            Break;
          if Processed = 0 then
          begin
            Due := Engine.NextDeferredDueMs;
            if Due < 0 then
              Break;
            NowMs := Int64(GetTickCount64);
            if Due > NowMs then
            begin
              WaitMs := Due - NowMs;
              if WaitMs > 50 then
                WaitMs := 50;
              Sleep(WaitMs);
            end;
          end;
        end;
      end;
    finally
      Engine.ProfilerEnabled := False;
    end;
    EndTick := GetTickCount64;
    Elapsed := Int64(EndTick - StartTick);
    if Elapsed < 0 then
      Elapsed := 0;
    AfterMemory := Engine.MemoryUsed;
    MemDelta := AfterMemory - BeforeMemory;
    GCDelta := Engine.GCCollectionCount - BeforeGC;
    Instructions := Engine.ProfilerInstructionCount;
    Samples := Engine.ProfilerSamples;
    if (Elapsed > 0) and (Instructions > 0) then
      Mops := (Instructions / 1000000.0) / (Elapsed / 1000.0)
    else
      Mops := 0;

    if (Test262Mode or PumpMode) and (Engine.DeferredErrorCount > 0) then
    begin
      WriteLn(StdErr, 'Uncaught: ', UTF8Encode(Engine.LastError));
      ExitCode := 1;
    end;

    WriteLn('PROFILE_BEGIN');
    WriteLn('label=', LabelText);
    WriteLn('target=', TargetFile);
    if HarnessFile <> '' then
      WriteLn('harness=', HarnessFile);
    WriteLn('sample_interval=', SampleInterval);
    WriteLn('wall_ms=', Elapsed);
    WriteLn('instructions=', Instructions);
    WriteLn('mops=', Fmt3(Mops));
    WriteLn('gc_collections=', GCDelta);
    WriteLn('memory_used=', AfterMemory);
    WriteLn('memory_delta=', MemDelta);
    WriteLn('peak_memory=', Engine.PeakMemory);
    WriteLn('live_values=', Engine.GCLiveValueCount);
    WriteLn('samples=', Samples);
    {$IFDEF JS_OP_PROFILE}
    PairsAvailable := True;
    {$ELSE}
    PairsAvailable := False;
    {$ENDIF}
    WriteLn('pairs_available=', Ord(PairsAvailable));

    OpN := 0;
    for I := 0 to 255 do
    begin
      Count := Engine.ProfilerOpcodeCount(I);
      InsertTop(I, 0, Count, OpKeys1, OpKeys2, OpCnts, OpN, TopLimit);
    end;
    WriteLn('OPCODES');
    for Rank := 0 to OpN - 1 do
    begin
      Count := OpCnts[Rank];
      if Instructions > 0 then
        WriteLn('  ', Rank + 1, #9, Count, #9,
          Fmt2(Count * 100.0 / Instructions), '%', #9,
          UTF8Encode(Engine.ProfilerOpcodeName(OpKeys1[Rank])))
      else
        WriteLn('  ', Rank + 1, #9, Count, #9, '0.00%', #9,
          UTF8Encode(Engine.ProfilerOpcodeName(OpKeys1[Rank])));
    end;

    WriteLn('PAIRS');
    if not PairsAvailable then
      WriteLn('  (not compiled with -dJS_OP_PROFILE)')
    else
    begin
      PairN := 0;
      PairTotal := 0;
      for OpIdx := 0 to 255 do
        for OpIdx2 := 0 to 255 do
        begin
          Count := Engine.ProfilerPairCount(OpIdx, OpIdx2);
          if Count <= 0 then
            Continue;
          Inc(PairTotal, Count);
          InsertTop(OpIdx, OpIdx2, Count, PairKeys1, PairKeys2, PairCnts,
            PairN, TopLimit);
        end;
      for Rank := 0 to PairN - 1 do
      begin
        Count := PairCnts[Rank];
        if PairTotal > 0 then
          WriteLn('  ', Rank + 1, #9, Count, #9,
            Fmt2(Count * 100.0 / PairTotal), '%', #9,
            UTF8Encode(Engine.ProfilerOpcodeName(PairKeys1[Rank])), '+',
            UTF8Encode(Engine.ProfilerOpcodeName(PairKeys2[Rank])))
        else
          WriteLn('  ', Rank + 1, #9, Count, #9, '0.00%', #9,
            UTF8Encode(Engine.ProfilerOpcodeName(PairKeys1[Rank])), '+',
            UTF8Encode(Engine.ProfilerOpcodeName(PairKeys2[Rank])));
      end;
      WriteLn('pair_total=', PairTotal);
    end;

    PrintTopFunctions(Collector.Functions, TopLimit, Samples);
    PrintTopLines(Collector.Lines, TopLimit, Samples);
    WriteLn('PROFILE_END');
    except
      on E: Exception do
      begin
        PrintException(E);
        ExitCode := 1;
      end;
    end;
  finally
    if Engine <> nil then
    begin
      Engine.ProfilerEnabled := False;
      Engine.OnProfileSample := nil;
      Engine.ProfilerSetOpProfileDumpEnabled(False);
    end;
    Collector.Free;
    Engine.Free;
    Host.Free;
  end;
end.
