program tooling_w6_test;
{$mode objfpc}{$H+}

{ tooling_w6_test — проверка W6 tooling: console, heap snapshot и source maps.
  Использует только публичный API TJSEngine. }

uses
  SysUtils, Classes, jscore, jsengine;

type
  TConsoleCapture = class
  public
    Engine: TJSEngine;
    Lines: TStringList;
    constructor Create(AEngine: TJSEngine);
    destructor Destroy; override;
    function PrintCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  end;

  TDebugProbe = class
  public
    Events: Integer;
    PausedSource: UnicodeString;
    PausedLine: Integer;
    PausedColumn: Integer;
    FrameSource: UnicodeString;
    FrameLine: Integer;
    FrameColumn: Integer;
    procedure OnPause(AEngine: TJSEngine; AReason: TJSDebugPauseReason);
  end;

constructor TConsoleCapture.Create(AEngine: TJSEngine);
begin
  inherited Create;
  Engine := AEngine;
  Lines := TStringList.Create;
end;

destructor TConsoleCapture.Destroy;
begin
  Lines.Free;
  inherited Destroy;
end;

function TConsoleCapture.PrintCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  S: UnicodeString;
begin
  S := '';
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
    begin
      if I > 0 then
        S := S + ' ';
      S := S + AArgs.ValueAt(I).ToString;
    end;
  Lines.Add(UTF8Encode(S));
  Result := Engine.UndefinedValue;
end;

procedure TDebugProbe.OnPause(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
begin
  Inc(Events);
  PausedSource := AEngine.DebugMappedCurrentSource;
  PausedLine := AEngine.DebugMappedCurrentLine;
  PausedColumn := AEngine.DebugMappedCurrentColumn;
  FrameSource := AEngine.DebugMappedFrameSource(0);
  FrameLine := AEngine.DebugMappedFrameLine(0);
  FrameColumn := AEngine.DebugMappedFrameColumn(0);
  AEngine.DebugContinue;
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('tooling_w6 failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E, Other: TJSEngine;
  Cap, Cap2: TConsoleCapture;
  Probe: TDebugProbe;
  V, Snap: TJSValue;
  SnapText, OrigSource, OrigName, OrigContent, MappedStack: UnicodeString;
  OrigLine, OrigColumn: Integer;
  Raised: Boolean;
begin
  E := TJSEngine.Create;
  Other := TJSEngine.Create;
  Cap := TConsoleCapture.Create(E);
  Cap2 := TConsoleCapture.Create(Other);
  Probe := TDebugProbe.Create;
  try
    E.RegisterFunction('print', @Cap.PrintCallback, Cap);
    Other.RegisterFunction('print', @Cap2.PrintCallback, Cap2);

    V := E.Evaluate(
      'var r1 = console.log("log", 1, true);' +
      'var r2 = console.info("info");' +
      'var r3 = console.warn("warn");' +
      'var r4 = console.error("error");' +
      'var r5 = console.debug("debug");' +
      'typeof console.log + "," + typeof console.info + "," +' +
      ' typeof console.warn + "," + typeof console.error + "," +' +
      ' typeof console.debug + ":" + (r1 === undefined) + (r2 === undefined) +' +
      ' (r3 === undefined) + (r4 === undefined) + (r5 === undefined);',
      'console-basic');
    Check(V.ToString =
      'function,function,function,function,function:truetruetruetruetrue',
      'console methods/return');
    Check(Cap.Lines.Count = 5, 'console line count');
    Check(Cap.Lines[0] = 'log 1 true', 'console.log output');
    Check(Cap.Lines[1] = 'info', 'console.info output');
    Check(Cap.Lines[2] = 'warn', 'console.warn output');
    Check(Cap.Lines[3] = 'error', 'console.error output');
    Check(Cap.Lines[4] = 'debug', 'console.debug output');

    // console использует print конкретного экземпляра: второй engine не
    // попадает в capture первого.
    Other.Evaluate('console.log("other");', 'console-other');
    Check(Cap.Lines.Count = 5, 'console isolated from other engine');
    Check(Cap2.Lines.Count = 1, 'other console routed to own print');
    Check(Cap2.Lines[0] = 'other', 'other console output');

    // Heap snapshot: валидный JSON, агрегатные поля, без указателей.
    E.Evaluate('for (var i = 0; i < 100; i++) { var o = {i:i, s:"x"}; }',
      'heap-alloc');
    E.CollectGarbage;
    SnapText := E.HeapSnapshotJSON;
    Snap := E.ParseJSON(SnapText);
    Check(Snap.IsObject, 'heap snapshot is JSON object');
    Check(TJSObject(Snap).Get('format').ToString =
      'corvusjs-heap-snapshot-v1', 'heap snapshot format');
    Check(TJSObject(Snap).Get('memoryUsed').ToNumber >= 0,
      'heap snapshot memoryUsed');
    Check(TJSObject(Snap).Get('peakMemory').ToNumber >= 0,
      'heap snapshot peakMemory');
    Check(TJSObject(Snap).Get('liveValues').ToNumber > 0,
      'heap snapshot liveValues');
    Check(TJSObject(Snap).Get('collections').ToNumber > 0,
      'heap snapshot collections');
    Check(TJSObject(Snap).Get('pointer').IsUndefined,
      'heap snapshot has no pointers');
    Check(TJSObject(Snap).Get('deferredCount').IsNumber,
      'heap snapshot deferredCount');

    // Source Map v3: line 1 col 1 -> orig.js 1:1; line 2 col 1 -> orig.js 10:6.
    E.RegisterSourceMap('gen.js',
      '{"version":3,"sources":["orig.js"],"mappings":"AAAA;AASK"}');
    Check(E.MapSourceLocation('gen.js', 1, 1, OrigSource, OrigLine,
      OrigColumn), 'map line 1');
    Check((OrigSource = 'orig.js') and (OrigLine = 1) and (OrigColumn = 1),
      'mapped line 1 values');
    Check(E.MapSourceLocation('gen.js', 2, 1, OrigSource, OrigLine,
      OrigColumn), 'map line 2');
    Check((OrigSource = 'orig.js') and (OrigLine = 10) and (OrigColumn = 6),
      'mapped line 2 values');
    Check(not E.MapSourceLocation('gen.js', 3, 1, OrigSource, OrigLine,
      OrigColumn), 'unmapped line');
    Check(not Other.MapSourceLocation('gen.js', 2, 1, OrigSource, OrigLine,
      OrigColumn), 'source maps are per-engine');

    // Mapped error location.
    Raised := False;
    try
      E.Evaluate('var x = 1;' + #10 + 'throw new Error("boom");', 'gen.js');
    except
      on Ex: EJSThrow do
        Raised := True;
    end;
    Check(Raised, 'error was raised');
    Check(E.LastErrorSource = 'gen.js', 'raw error source');
    Check(E.LastErrorLine = 2, 'raw error line');
    Check(E.LastErrorMappedSource = 'orig.js', 'mapped error source');
    Check(E.LastErrorMappedLine = 10, 'mapped error line');
    Check(E.LastErrorMappedColumn = 6, 'mapped error column');

    // Mapped debugger frame/current location.
    E.OnDebugPause := @Probe.OnPause;
    E.DebugEnabled := True;
    E.SetBreakpoint('gen.js', 2);
    E.Evaluate('var a = 1;' + #10 + 'a = a + 1;' + #10 + 'a;', 'gen.js');
    E.DebugEnabled := False;
    E.OnDebugPause := nil;
    Check(Probe.Events = 1, 'debug pause event');
    Check(Probe.PausedSource = 'orig.js', 'mapped current source');
    Check(Probe.PausedLine = 10, 'mapped current line');
    Check(Probe.PausedColumn = 6, 'mapped current column');
    Check(Probe.FrameSource = 'orig.js', 'mapped frame source');
    Check(Probe.FrameLine = 10, 'mapped frame line');
    Check(Probe.FrameColumn = 6, 'mapped frame column');

    // Indexed Source Map v3: sections, names и sourcesContent.
    E.RegisterSourceMap('gen2.js',
      '{"version":3,"sections":[' +
      '{"offset":{"line":0,"column":0},"map":{' +
      '"version":3,"sources":["a.js"],"sourcesContent":["alpha"],' +
      '"names":["foo"],"mappings":"AAAAA"}},' +
      '{"offset":{"line":1,"column":0},"map":{' +
      '"version":3,"sources":["b.js"],"sourcesContent":["beta"],' +
      '"names":["bar"],"mappings":"AAAAA"}}]}');
    Check(E.MapSourceLocationEx('gen2.js', 1, 1, OrigSource, OrigLine,
      OrigColumn, OrigName, OrigContent), 'indexed line 1 map');
    Check((OrigSource = 'a.js') and (OrigLine = 1) and (OrigColumn = 1) and
      (OrigName = 'foo') and (OrigContent = 'alpha'),
      'indexed line 1 values/name/content');
    Check(E.MapSourceLocationEx('gen2.js', 2, 1, OrigSource, OrigLine,
      OrigColumn, OrigName, OrigContent), 'indexed line 2 map');
    Check((OrigSource = 'b.js') and (OrigLine = 1) and (OrigColumn = 1) and
      (OrigName = 'bar') and (OrigContent = 'beta'),
      'indexed line 2 values/name/content');
    Check(not E.MapSourceLocation('gen2.js', 3, 1, OrigSource, OrigLine,
      OrigColumn), 'indexed unmapped line');

    // Column offset секции применяется к её первой строке.
    E.RegisterSourceMap('gen3.js',
      '{"version":3,"sections":[{"offset":{"line":0,"column":4},' +
      '"map":{"version":3,"sources":["c.js"],"mappings":"AAAA"}}]}');
    Check(not E.MapSourceLocation('gen3.js', 1, 4, OrigSource, OrigLine,
      OrigColumn), 'section column offset before segment');
    Check(E.MapSourceLocation('gen3.js', 1, 5, OrigSource, OrigLine,
      OrigColumn) and (OrigSource = 'c.js') and (OrigLine = 1) and
      (OrigColumn = 1), 'section column offset mapped');

    // Внешние url-секции не загружаются и отклоняются.
    Raised := False;
    try
      E.RegisterSourceMap('gen4.js',
        '{"version":3,"sections":[{"offset":{"line":0,"column":0},' +
        '"url":"other.map"}]}');
    except
      on EArgumentException do
        Raised := True;
    end;
    Check(Raised, 'indexed section url rejected');

    // Host-отображение готовой строки стека (движок Error.stack не создаёт).
    MappedStack := E.MapStackString(
      'Error: boom' + #10 +
      '    at f (gen.js:2:1)' + #10 +
      '    at gen.js:2:1' + #10 +
      '    at other.js:2:1' + #10 +
      '    at gen.js:3:1');
    Check(Pos('at f (orig.js:10:6)', MappedStack) > 0,
      'MapStackString maps parenthesized frame');
    Check(Pos('at orig.js:10:6', MappedStack) > 0,
      'MapStackString maps plain frame');
    Check(Pos('other.js:2:1', MappedStack) > 0,
      'MapStackString preserves unknown source');
    Check(Pos('gen.js:3:1', MappedStack) > 0,
      'MapStackString preserves unmapped position');

    E.ClearSourceMaps;
    Check(not E.MapSourceLocation('gen.js', 2, 1, OrigSource, OrigLine,
      OrigColumn), 'ClearSourceMaps works');

    WriteLn('tooling_w6 ok');
  finally
    Probe.Free;
    Cap2.Free;
    Cap.Free;
    Other.Free;
    E.Free;
  end;
end.
