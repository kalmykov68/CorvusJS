program threaded_runner_test;
{$mode objfpc}{$H+}

{ threaded_runner_test — TJSEngineRunner (ARCH §15.83, USER §8.5).
  Проверяет Poll/OnEvent, rrText/rrClone/rrBoth, отмену, паузу/шаги/
  breakpoint, таймеры/ProcessDeferred, ошибки, Shutdown и изоляцию двух
  runner-ов. Использует только публичный API.
  EN: Covers Poll/OnEvent, rrText/rrClone/rrBoth, cancel, pause/step/
  breakpoint, timers/ProcessDeferred, errors, Shutdown and isolation of two
  runners. Uses only public API.
  Связи: использует jsengine/jscore/jsenginerunner/jsworker; запускается
  run_tests.sh. }

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes, jsengine, jscore, jsenginerunner, jsworker, jstypedarray;

type
  TCaptured = class
  public
    Kind: TJSRunnerEventKind;
    CommandId: Int64;
    Tag: Int64;
    ResultKind: TJSRunnerResultKind;
    Text: UnicodeString;
    Json: UnicodeString;
    ErrorKind: UnicodeString;
    ErrorLine: Integer;
    ErrorColumn: Integer;
    PauseReason: TJSDebugPauseReason;
    SourceName: UnicodeString;
    SourceLine: Integer;
    SourceColumn: Integer;
    BreakpointId: Integer;
    OutputText: UnicodeString;
    FrameCount: Integer;
    TopName: UnicodeString;
    TopSource: UnicodeString;
    TopLine: Integer;
    TopLocals: UnicodeString;
    Clone: TJSStructuredClone;
    destructor Destroy; override;
  end;

  TCollector = class
  public
    Events: TList;
    Output: UnicodeString;
    ModuleResolved: UnicodeString;
    ModuleLoaded: UnicodeString;
    constructor Create;
    destructor Destroy; override;
    procedure OnEvent(ARunner: TJSEngineRunner; AEvent: TJSRunnerEvent);
    procedure OnOutput(ARunner: TJSEngineRunner; const AText: UnicodeString);
    procedure OnModuleResolve(AEngine: TJSEngine;
      const ASpecifier, AReferrer: UnicodeString;
      var AResolved: UnicodeString);
    procedure OnModuleLoad(AEngine: TJSEngine;
      const ASpecifier: UnicodeString; var ASource: UnicodeString;
      var AFound: Boolean);
    procedure OnModuleImportMeta(AEngine: TJSEngine;
      const ASpecifier: UnicodeString; AMeta: TJSValue);
    function Find(AKind: TJSRunnerEventKind; ACommandId: Int64): TCaptured;
    function CountKind(AKind: TJSRunnerEventKind; ACommandId: Int64): Integer;
    procedure ClearEvents;
    function WaitKind(ARunner: TJSEngineRunner; AKind: TJSRunnerEventKind;
      ACommandId: Int64; ATimeoutMs: Integer; AUsePoll: Boolean = True;
      ACallSync: Boolean = True): TCaptured;
  end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('threaded_runner failed: ', AMessage);
    Halt(1);
  end;
end;

destructor TCaptured.Destroy;
begin
  Clone.Free;
  inherited Destroy;
end;

constructor TCollector.Create;
begin
  inherited Create;
  Events := TList.Create;
  Output := '';
end;

destructor TCollector.Destroy;
var
  I: Integer;
begin
  for I := 0 to Events.Count - 1 do
    TCaptured(Events[I]).Free;
  Events.Free;
  inherited Destroy;
end;

procedure TCollector.OnEvent(ARunner: TJSEngineRunner; AEvent: TJSRunnerEvent);
var
  C: TCaptured;
  I: Integer;
begin
  C := TCaptured.Create;
  C.Kind := AEvent.Kind;
  C.CommandId := AEvent.CommandId;
  C.Tag := AEvent.Tag;
  C.ResultKind := AEvent.ResultKind;
  C.Text := AEvent.Text;
  C.Json := AEvent.Json;
  C.ErrorKind := AEvent.ErrorKind;
  C.ErrorLine := AEvent.ErrorLine;
  C.ErrorColumn := AEvent.ErrorColumn;
  C.PauseReason := AEvent.PauseReason;
  C.SourceName := AEvent.SourceName;
  C.SourceLine := AEvent.SourceLine;
  C.SourceColumn := AEvent.SourceColumn;
  C.BreakpointId := AEvent.BreakpointId;
  C.OutputText := AEvent.OutputText;
  if AEvent.Clone <> nil then
    C.Clone := AEvent.TakeClone;
  if AEvent.Frames <> nil then
  begin
    C.FrameCount := AEvent.Frames.Count;
    if C.FrameCount > 0 then
    begin
      C.TopName := AEvent.Frames.FrameAt(0).Name;
      C.TopSource := AEvent.Frames.FrameAt(0).SourceName;
      C.TopLine := AEvent.Frames.FrameAt(0).Line;
      for I := 0 to AEvent.Frames.FrameAt(0).Locals.Count - 1 do
      begin
        if I > 0 then
          C.TopLocals := C.TopLocals + ',';
        C.TopLocals := C.TopLocals +
          AEvent.Frames.FrameAt(0).Locals.VariableAt(I).Name;
      end;
    end;
  end;
  Events.Add(Pointer(C));
end;

procedure TCollector.OnOutput(ARunner: TJSEngineRunner;
  const AText: UnicodeString);
begin
  if Output <> '' then
    Output := Output + '|';
  Output := Output + AText;
end;

procedure TCollector.OnModuleResolve(AEngine: TJSEngine;
  const ASpecifier, AReferrer: UnicodeString; var AResolved: UnicodeString);
begin
  ModuleResolved := ASpecifier;
  if ASpecifier = 'dep' then
    AResolved := 'dep.js'
  else
    AResolved := ASpecifier;
end;

procedure TCollector.OnModuleLoad(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; var ASource: UnicodeString;
  var AFound: Boolean);
begin
  ModuleLoaded := ASpecifier;
  if ASpecifier = 'dep.js' then
  begin
    ASource := 'export const v = 41;';
    AFound := True;
  end
  else
  begin
    ASource := '';
    AFound := False;
  end;
end;

procedure TCollector.OnModuleImportMeta(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; AMeta: TJSValue);
begin
end;

function TCollector.Find(AKind: TJSRunnerEventKind;
  ACommandId: Int64): TCaptured;
var
  I: Integer;
begin
  for I := 0 to Events.Count - 1 do
    if (TCaptured(Events[I]).Kind = AKind) and
      ((ACommandId = 0) or (TCaptured(Events[I]).CommandId = ACommandId)) then
      Exit(TCaptured(Events[I]));
  Result := nil;
end;

function TCollector.CountKind(AKind: TJSRunnerEventKind;
  ACommandId: Int64): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Events.Count - 1 do
    if (TCaptured(Events[I]).Kind = AKind) and
      ((ACommandId = 0) or (TCaptured(Events[I]).CommandId = ACommandId)) then
      Inc(Result);
end;

procedure TCollector.ClearEvents;
var
  I: Integer;
begin
  for I := 0 to Events.Count - 1 do
    TCaptured(Events[I]).Free;
  Events.Clear;
end;

function TCollector.WaitKind(ARunner: TJSEngineRunner;
  AKind: TJSRunnerEventKind; ACommandId: Int64; ATimeoutMs: Integer;
  AUsePoll: Boolean; ACallSync: Boolean): TCaptured;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + QWord(ATimeoutMs);
  while True do
  begin
    if AUsePoll then
      ARunner.Poll(0);
    if ACallSync then
      CheckSynchronize;
    Result := Find(AKind, ACommandId);
    if Result <> nil then
      Exit;
    if GetTickCount64 >= Deadline then
      Exit(nil);
    Sleep(1);
  end;
end;

function MakeDebugCommand(AKind: TJSRunnerDebugCommandKind): TJSRunnerDebugCommand;
begin
  Result := TJSRunnerDebugCommand.Create(AKind);
end;

procedure DeadlineWait(C: TCollector; R: TJSEngineRunner;
  const AText: string; ATimeoutMs: Integer); forward;

procedure TestBasicAndModes;
var
  R: TJSEngineRunner;
  C: TCollector;
  CmdId: Int64;
  Ev: TCaptured;
  E2: TJSEngine;
  V, O, B, SelfV: TJSValue;
  Obj: TJSObject;
  FS: TFileStream;
  Raw: AnsiString;
  Idx: Integer;
begin
  C := TCollector.Create;
  R := TJSEngineRunner.Create;
  try
    R.OnEvent := @C.OnEvent;
    R.OnOutput := @C.OnOutput;
    R.Start;
    Ev := C.WaitKind(R, jrekReady, 0, 5000, False, True);
    Check(Ev <> nil, 'ready via queued OnEvent');
    Check(R.Status = jrsRunning, 'status running');

    CmdId := R.PostEvaluate('1 + 2', 'basic', rrText, 11);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'basic result');
    Check(Ev.Text = '3', 'basic text');
    Check(Ev.Tag = 11, 'basic tag');
    Check(Ev.ResultKind = rrText, 'basic result kind');

    CmdId := R.PostEvaluate(
      'var o = {x: 1}; o.self = o;' +
      'var b = new ArrayBuffer(4); new Uint8Array(b)[0] = 7;' +
      '({o: o, b: b});', 'clone', rrClone, 12);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'clone result');
    Check(Ev.Clone <> nil, 'clone graph present');
    E2 := TJSEngine.Create;
    try
      V := Ev.Clone.Instantiate(E2.Global.Heap);
      Check(V.IsObject, 'clone materialized object');
      Obj := TJSObject(V);
      O := Obj.Get('o');
      Check(O.IsObject, 'clone nested object');
      SelfV := TJSObject(O).Get('self');
      Check(SelfV = O, 'clone preserves cycle');
      B := Obj.Get('b');
      Check(B is TJSArrayBuffer, 'clone preserves ArrayBuffer');
      E2.SetGlobal('v', V);
      Check(E2.Evaluate('new Uint8Array(v.b)[0]', 'clone-check').ToNumber = 7,
        'clone preserves bytes');
    finally
      E2.Free;
    end;
    Ev.Clone.Free;
    Ev.Clone := nil;

    CmdId := R.PostEvaluate('({a: 1})', 'both', rrBoth, 13);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'both result');
    Check(Ev.Text <> '', 'both text');
    Check(Pos('"a"', Ev.Json) > 0, 'both json');
    Check(Ev.Clone <> nil, 'both clone');

    CmdId := R.PostEvaluate('print("hello", 5); "done"', 'print', rrText, 14);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'print result');
    Check(Ev.Text = 'done', 'print result text');
    Check(C.Output = 'hello 5', 'print output captured');

    CmdId := R.PostEvaluate('throw {code: 7}', 'throw-clone', rrBoth, 16);
    Ev := C.WaitKind(R, jrekError, CmdId, 5000);
    Check(Ev <> nil, 'throw clone event');
    Check(Ev.ErrorKind = 'Throw', 'throw clone kind');
    Check(Ev.Clone <> nil, 'throw clone graph');
    E2 := TJSEngine.Create;
    try
      V := Ev.Clone.Instantiate(E2.Global.Heap);
      Check(V.IsObject, 'throw clone object');
      Check(TJSObject(V).Get('code').ToNumber = 7, 'throw clone value');
    finally
      E2.Free;
    end;
    Ev.Clone.Free;
    Ev.Clone := nil;

    R.OnModuleResolve := @C.OnModuleResolve;
    R.OnModuleLoad := @C.OnModuleLoad;
    R.OnModuleImportMeta := @C.OnModuleImportMeta;
    CmdId := R.PostEvaluateModule(
      'import {v} from "dep"; export const out = v + 1;', 'main',
      rrBoth, 17);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'module result');
    Check(C.ModuleResolved = 'dep', 'module resolve callback');
    Check(C.ModuleLoaded = 'dep.js', 'module load callback');
    Check(Pos('42', Ev.Json) > 0, 'module namespace json: ' + Ev.Json);
    Check(Ev.Clone <> nil, 'module namespace clone');

    CmdId := R.PostEvaluateModule(
      'await new Promise(function(r) { setTimeout(function() { r(7); }, 10); });' +
      'export const y = 7;', 'tla', rrText, 18);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'tla module result');
    Check(Pos('7', Ev.Json) > 0, 'tla module json: ' + Ev.Json);

    Raw := '21 * 2';
    FS := TFileStream.Create(ExtractFilePath(ParamStr(0)) +
      'runner_exec_tmp.js', fmCreate);
    try
      FS.WriteBuffer(Raw[1], Length(Raw));
    finally
      FS.Free;
    end;
    CmdId := R.PostExecuteFile(UTF8String(ExtractFilePath(ParamStr(0)) +
      'runner_exec_tmp.js'), rrText, 19);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'execute file result');
    Check(Ev.Text = '42', 'execute file text: ' + Ev.Text);
    DeleteFile(ExtractFilePath(ParamStr(0)) + 'runner_exec_tmp.js');

    CmdId := R.PostEvaluate(
      'setTimeout(function() { print("timer"); }, 10); "scheduled"',
      'timer', rrText, 15);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'timer scheduling result');
    Check(Ev.Text = 'scheduled', 'timer scheduling text');
    begin
      DeadlineWait(C, R, 'timer', 3000);
    end;
  finally
    R.Shutdown;
    R.Free;
    C.Free;
  end;
end;

procedure DeadlineWait(C: TCollector; R: TJSEngineRunner;
  const AText: string; ATimeoutMs: Integer);
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + QWord(ATimeoutMs);
  while GetTickCount64 < Deadline do
  begin
    R.Poll(0);
    CheckSynchronize;
    if Pos(AText, C.Output) > 0 then
      Exit;
    Sleep(1);
  end;
  Check(Pos(AText, C.Output) > 0, 'expected output: ' + AText);
end;

procedure TestCancelAndBudget;
var
  R: TJSEngineRunner;
  C: TCollector;
  CmdId: Int64;
  Ev: TCaptured;
begin
  C := TCollector.Create;
  R := TJSEngineRunner.Create;
  try
    R.OnEvent := @C.OnEvent;
    R.Start;
    Check(C.WaitKind(R, jrekReady, 0, 5000) <> nil, 'cancel ready');
    CmdId := R.PostEvaluate('while (true) {}', 'cancel', rrText, 21);
    Sleep(50);
    R.Cancel;
    Ev := C.WaitKind(R, jrekError, CmdId, 5000);
    Check(Ev <> nil, 'cancel error event');
    Check(Ev.ErrorKind = 'Cancelled', 'cancel error kind: ' + Ev.ErrorKind);
  finally
    R.Shutdown;
    R.Free;
    C.Free;
  end;

  C := TCollector.Create;
  R := TJSEngineRunner.Create;
  try
    R.OnEvent := @C.OnEvent;
    R.StepLimit := 1000;
    R.Start;
    Check(C.WaitKind(R, jrekReady, 0, 5000) <> nil, 'budget ready');
    CmdId := R.PostEvaluate('var n = 0; while (true) n++;', 'budget',
      rrText, 22);
    Ev := C.WaitKind(R, jrekError, CmdId, 5000);
    Check(Ev <> nil, 'budget error event');
    Check(Ev.ErrorKind = 'BudgetExceeded', 'budget error kind: ' + Ev.ErrorKind);
  finally
    R.Shutdown;
    R.Free;
    C.Free;
  end;
end;

procedure TestErrors;
var
  R: TJSEngineRunner;
  C: TCollector;
  CmdId: Int64;
  Ev: TCaptured;
begin
  C := TCollector.Create;
  R := TJSEngineRunner.Create;
  try
    R.OnEvent := @C.OnEvent;
    R.Start;
    Check(C.WaitKind(R, jrekReady, 0, 5000) <> nil, 'errors ready');

    CmdId := R.PostEvaluate('throw new Error("boom")', 'throw', rrText, 31);
    Ev := C.WaitKind(R, jrekError, CmdId, 5000);
    Check(Ev <> nil, 'throw error event');
    Check(Ev.ErrorKind = 'Throw', 'throw error kind');
    Check(Pos('boom', Ev.Text) > 0, 'throw message');

    CmdId := R.PostEvaluate('var =', 'syntax', rrText, 32);
    Ev := C.WaitKind(R, jrekError, CmdId, 5000);
    Check(Ev <> nil, 'syntax error event');
    Check(Ev.ErrorKind = 'SyntaxError', 'syntax error kind: ' + Ev.ErrorKind);
    Check(Ev.ErrorLine > 0, 'syntax error line');
  finally
    R.Shutdown;
    R.Free;
    C.Free;
  end;
end;

procedure TestDebugPauseAndBreakpoint;
var
  R: TJSEngineRunner;
  C: TCollector;
  CmdId: Int64;
  Ev: TCaptured;
  Cmd: TJSRunnerDebugCommand;
  Src: UnicodeString;
  Idx: Int64;
begin
  C := TCollector.Create;
  R := TJSEngineRunner.Create;
  try
    R.OnEvent := @C.OnEvent;
    R.DebugEnabled := True;
    R.Start;
    Check(C.WaitKind(R, jrekReady, 0, 5000) <> nil, 'debug ready');

    C.ClearEvents;
    R.Pause;
    CmdId := R.PostEvaluate('var x = 1; x + 2;', 'pause', rrText, 41);
    Ev := C.WaitKind(R, jrekPause, 0, 5000);
    Check(Ev <> nil, 'pause event');
    Check(Ev.PauseReason = dprPause, 'pause reason');
    Check(Ev.FrameCount > 0, 'pause frames');
    Cmd := MakeDebugCommand(jrdcContinue);
    R.PostDebugCommand(Cmd);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'pause continue result');
    Check(Ev.Text = '3', 'pause continue text');

    Src := 'function f(a) {' + LineEnding +
      '  var b = a + 1;' + LineEnding +
      '  return b * 2;' + LineEnding +
      '}' + LineEnding +
      'f(3);';
    C.ClearEvents;
    Cmd := MakeDebugCommand(jrdcSetBreakpoint);
    Cmd.SourceName := 'runner-debug';
    Cmd.Line := 2;
    R.PostDebugCommand(Cmd);
    Ev := C.WaitKind(R, jrekBreakpoint, 0, 5000);
    Check(Ev <> nil, 'breakpoint set event');
    Check(Ev.BreakpointId > 0, 'breakpoint id');

    C.ClearEvents;
    CmdId := R.PostEvaluate(Src, 'runner-debug', rrText, 42);
    Ev := C.WaitKind(R, jrekPause, 0, 5000);
    Check(Ev <> nil, 'breakpoint pause');
    Check(Ev.PauseReason = dprBreakpoint, 'breakpoint reason');
    Check(Ev.SourceName = 'runner-debug', 'breakpoint source');
    Check(Ev.TopName = 'f', 'breakpoint top frame: ' + Ev.TopName);
    Check(Ev.TopLine = 2, 'breakpoint top line');
    Check(Pos('a', Ev.TopLocals) > 0, 'breakpoint locals: ' + Ev.TopLocals);

    C.ClearEvents;
    Cmd := MakeDebugCommand(jrdcStepOver);
    R.PostDebugCommand(Cmd);
    Ev := C.WaitKind(R, jrekPause, 0, 5000);
    Check(Ev <> nil, 'step pause');
    Check(Ev.PauseReason = dprStep, 'step reason');

    C.ClearEvents;
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev = nil, 'engine still paused before continue');
    begin
      Idx := R.PostDebugEvaluate('b', 0, rrText, 43);
      Ev := C.WaitKind(R, jrekDebugResult, Idx, 5000);
      Check(Ev <> nil, 'debug evaluate result');
      Check(Ev.Text = '4', 'debug evaluate text: ' + Ev.Text);
    end;
    Cmd := MakeDebugCommand(jrdcContinue);
    R.PostDebugCommand(Cmd);
    Ev := C.WaitKind(R, jrekResult, CmdId, 5000);
    Check(Ev <> nil, 'breakpoint continue result');
    Check(Ev.Text = '8', 'breakpoint result text: ' + Ev.Text);
  finally
    R.Shutdown;
    R.Free;
    C.Free;
  end;
end;

procedure TestNoDuplicatesAndIsolation;
var
  R1, R2: TJSEngineRunner;
  C1, C2: TCollector;
  I: Integer;
  Ids: array[0..7] of Int64;
  IsoId1, IsoId2: Int64;
  Ev: TCaptured;
begin
  C1 := TCollector.Create;
  C2 := TCollector.Create;
  R1 := TJSEngineRunner.Create;
  R2 := TJSEngineRunner.Create;
  try
    R1.OnEvent := @C1.OnEvent;
    R2.OnEvent := @C2.OnEvent;
    R1.Start;
    R2.Start;
    Check(C1.WaitKind(R1, jrekReady, 0, 5000) <> nil, 'r1 ready');
    Check(C2.WaitKind(R2, jrekReady, 0, 5000) <> nil, 'r2 ready');

    for I := 0 to 7 do
      Ids[I] := R1.PostEvaluate('var v = ' + IntToStr(I) + '; v', 'dup',
        rrText, 100 + I);
    for I := 0 to 7 do
    begin
      Ev := C1.WaitKind(R1, jrekResult, Ids[I], 5000);
      Check(Ev <> nil, 'dup result ' + IntToStr(I));
      Check(Ev.Tag = 100 + I, 'dup tag');
    end;
    Sleep(50);
    for I := 0 to 7 do
      Check(C1.CountKind(jrekResult, Ids[I]) = 1,
        'no duplicate result for ' + IntToStr(I));

    IsoId1 := R1.PostEvaluate('var x = 10; x', 'iso', rrText, 1);
    IsoId2 := R2.PostEvaluate('typeof x', 'iso', rrText, 2);
    Check(IsoId1 > 0, 'iso r1 post');
    Check(IsoId2 > 0, 'iso r2 post');
    Ev := C1.WaitKind(R1, jrekResult, IsoId1, 5000);
    Check(Ev <> nil, 'iso r1 result');
    Check(Ev.Text = '10', 'iso r1 value');
    Ev := C2.WaitKind(R2, jrekResult, IsoId2, 5000);
    Check(Ev <> nil, 'iso r2 result');
    Check(Ev.Text = 'undefined', 'iso r2 isolation: ' + Ev.Text);
  finally
    R1.Shutdown;
    R2.Shutdown;
    R1.Free;
    R2.Free;
    C1.Free;
    C2.Free;
  end;
end;

procedure TestShutdownWhilePaused;
var
  R: TJSEngineRunner;
  C: TCollector;
  CmdId: Int64;
  Ev: TCaptured;
begin
  C := TCollector.Create;
  R := TJSEngineRunner.Create;
  try
    R.OnEvent := @C.OnEvent;
    R.DebugEnabled := True;
    R.Start;
    Check(C.WaitKind(R, jrekReady, 0, 5000) <> nil, 'shutdown ready');
    R.Pause;
    CmdId := R.PostEvaluate('var z = 1; z;', 'shutdown', rrText, 51);
    Ev := C.WaitKind(R, jrekPause, 0, 5000);
    Check(Ev <> nil, 'shutdown pause');
    R.Shutdown;
    Check(R.Status = jrsStopped, 'shutdown status');
  finally
    R.Free;
    C.Free;
  end;
end;

begin
  TestBasicAndModes;
  TestCancelAndBudget;
  TestErrors;
  TestDebugPauseAndBreakpoint;
  TestNoDuplicatesAndIsolation;
  TestShutdownWhilePaused;
  WriteLn('threaded_runner ok');
  ExitCode := 0;
end.
