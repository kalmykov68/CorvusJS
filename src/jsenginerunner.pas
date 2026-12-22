unit jsenginerunner;
{$mode objfpc}{$H+}

{ jsenginerunner — host-обёртка потока для TJSEngine (ARCH §15.83).
  Назначение: запускать приватный TJSEngine на отдельном TThread и
  сериализовать все обращения к нему через inbox/outbox; TJSValue не
  пересекает границу потока. Результаты передаются как текст/JSON и/или
  нейтральный TJSStructuredClone (jsworker), который хост материализует в
  своём heap-е. Поддерживаются отмена, пауза/шаги/breakpoint-ы, отладочный
  eval, модули, таймеры/deferred-очередь и перехват print.
  Устройство: TJSCommand/TJSDebugCommand — команды в inbox; TJSRunnerEvent —
  событие outbox; TJSRunnerFrame/TJSRunnerVariable — снимок паузы без
  TJSValue; критическая секция + TEvent будят поток движка; OnEvent/OnOutput
  доставляются через TThread.Queue либо через Poll. Отдельный
  TModuleWait держит promise-callbacks до settle модульного Promise.
  Связи: использует jsengine/jscore/jsworker/jslexer/jscompiler/jsvm/jsdebug/
  jsdefer; является host-API (не ядром) и не создаёт глобального состояния.
  EN: Purpose: runs a private TJSEngine on a separate TThread and serializes
  all access through inbox/outbox; TJSValue never crosses the thread boundary.
  Results are text/JSON and/or a neutral TJSStructuredClone (jsworker) that the
  host materializes in its own heap. Supports cancel, pause/step/breakpoints,
  debug eval, modules, timers/deferred queue, and print capture.
  EN: Design: TJSCommand/TJSDebugCommand are inbox commands; TJSRunnerEvent is
  an outbox event; TJSRunnerFrame/TJSRunnerVariable form a TJSValue-free pause
  snapshot; a critical section + TEvent wake the engine thread; OnEvent/OnOutput
  are delivered via TThread.Queue or Poll. A TModuleWait keeps promise callbacks
  until a module Promise settles.
  EN: Links: uses jsengine/jscore/jsworker/jslexer/jscompiler/jsvm/jsdebug/
  jsdefer; host API (not core), no global state. }

interface

uses
  SysUtils, Classes, SyncObjs, jscore, jsengine, jsworker, jsdebug;

type
  TJSRunnerResultKind = (rrText, rrClone, rrBoth);
  TJSRunnerStatus = (jrsCreated, jrsStarting, jrsRunning, jrsStopped,
    jrsFailed);
  TJSRunnerEventKind = (jrekReady, jrekResult, jrekError, jrekPause,
    jrekDebugResult, jrekOutput, jrekBreakpoint);
  TJSRunnerDebugCommandKind = (jrdcContinue, jrdcStepInto, jrdcStepOver,
    jrdcStepOut, jrdcRunToLine, jrdcSetBreakpoint, jrdcSetBreakpointEx,
    jrdcSetFunctionBreakpoint, jrdcClearBreakpoint,
    jrdcSetBreakpointEnabled, jrdcClearAllBreakpoints, jrdcDebugEvaluate,
    jrdcSetVariable);

  TJSRunnerEvent = class;
  TJSRunnerFrame = class;
  TJSRunnerVariable = class;
  TJSEngineRunner = class;

  TJSRunnerVariableList = class(TList)
  public
    function VariableAt(AIndex: Integer): TJSRunnerVariable;
    procedure AddVariable(AVariable: TJSRunnerVariable);
  end;

  TJSRunnerFrameList = class(TList)
  public
    function FrameAt(AIndex: Integer): TJSRunnerFrame;
    procedure AddFrame(AFrame: TJSRunnerFrame);
  end;

  TJSRunnerEventList = class(TList)
  public
    function EventAt(AIndex: Integer): TJSRunnerEvent;
    procedure AddEvent(AEvent: TJSRunnerEvent);
    function TakeFirst: TJSRunnerEvent;
  end;

  TJSRunnerVariable = class
  public
    Name: UnicodeString;
    State: TJSDebugVariableState;
    Text: UnicodeString;
  end;

  TJSRunnerFrame = class
  public
    Index: Integer;
    Name: UnicodeString;
    SourceName: UnicodeString;
    Line: Integer;
    Column: Integer;
    ThisText: UnicodeString;
    Locals: TJSRunnerVariableList;
    constructor Create;
    destructor Destroy; override;
  end;

  // Событие outbox. Clone (если есть) принадлежит событию; хост может
  // забрать его через TakeClone или материализовать в OnEvent/Poll-вызове.
  // EN: Outbox event. Clone (if any) is owned by the event; the host may take
  // it with TakeClone or materialize it inside the OnEvent/Poll callback.
  TJSRunnerEvent = class
  public
    Kind: TJSRunnerEventKind;
    CommandId: Int64;
    Tag: Int64;
    ResultKind: TJSRunnerResultKind;
    Text: UnicodeString;
    Json: UnicodeString;
    Clone: TJSStructuredClone;
    ErrorKind: UnicodeString;
    ErrorLine: Integer;
    ErrorColumn: Integer;
    PauseReason: TJSDebugPauseReason;
    SourceName: UnicodeString;
    SourceLine: Integer;
    SourceColumn: Integer;
    Frames: TJSRunnerFrameList;
    BreakpointId: Integer;
    OutputText: UnicodeString;
    constructor Create(AKind: TJSRunnerEventKind);
    destructor Destroy; override;
    function TakeClone: TJSStructuredClone;
  end;

  // Команда отладочного управления. Runner забирает владение объектом.
  // EN: Debug control command. The runner takes ownership.
  TJSRunnerDebugCommand = class
  public
    Id: Int64;
    Kind: TJSRunnerDebugCommandKind;
    SourceName: UnicodeString;
    Condition: UnicodeString;
    FunctionName: UnicodeString;
    Source: UnicodeString;
    VariableName: UnicodeString;
    ValueJson: UnicodeString;
    Line: Integer;
    Column: Integer;
    IgnoreCount: Integer;
    BreakpointId: Integer;
    Frame: Integer;
    Temporary: Boolean;
    Enabled: Boolean;
    ResultKind: TJSRunnerResultKind;
    Tag: Int64;
    constructor Create(AKind: TJSRunnerDebugCommandKind);
  end;

  TJSRunnerEventEvent = procedure(ARunner: TJSEngineRunner;
    AEvent: TJSRunnerEvent) of object;
  TJSRunnerOutputEvent = procedure(ARunner: TJSEngineRunner;
    const AText: UnicodeString) of object;

  TJSRunnerCommandKind = (jrckEvaluate, jrckExecuteFile, jrckEvaluateModule);

  TJSRunnerCommand = class
  public
    Id: Int64;
    Kind: TJSRunnerCommandKind;
    Source: UnicodeString;
    SourceName: UnicodeString;
    Specifier: UnicodeString;
    FileName: UTF8String;
    ResultKind: TJSRunnerResultKind;
    Tag: Int64;
  end;

  TJSRunnerCommandList = class(TList)
  public
    function CommandAt(AIndex: Integer): TJSRunnerCommand;
    procedure AddCommand(ACommand: TJSRunnerCommand);
    function TakeFirst: TJSRunnerCommand;
  end;

  TJSRunnerDebugCommandList = class(TList)
  public
    function CommandAt(AIndex: Integer): TJSRunnerDebugCommand;
    procedure AddCommand(ACommand: TJSRunnerDebugCommand);
    function TakeFirst: TJSRunnerDebugCommand;
  end;

  TJSEngineRunner = class
  private
    FLock: TCriticalSection;
    FCommandEvent: TEvent;
    FDebugCommandEvent: TEvent;
    FInbox: TJSRunnerCommandList;
    FDebugCommands: TJSRunnerDebugCommandList;
    FOutbox: TJSRunnerEventList;
    FModuleWaits: TList;
    FThread: TThread;
    FEngine: TJSEngine;
    FStatus: TJSRunnerStatus;
    FStarted: Boolean;
    FStopRequested: Boolean;
    FLastError: UnicodeString;
    FNextCommandId: Int64;
    FOwnerThread: TThread;
    FOnEvent: TJSRunnerEventEvent;
    FOnOutput: TJSRunnerOutputEvent;
    FOnModuleResolve: TJSModuleResolveEvent;
    FOnModuleLoad: TJSModuleLoadEvent;
    FOnModuleImportMeta: TJSModuleImportMetaEvent;
    FDebugEnabled: Boolean;
    FStepLimit: Int64;
    FTimeLimitMs: Int64;
    FMemoryLimit: Int64;
    FRegExpStackLimit: Int64;
    FRegExpStepLimit: Int64;
    FGCThreshold: Integer;
    FAutoGC: Boolean;
    function NextCommandId: Int64;
    procedure SetStatus(AStatus: TJSRunnerStatus);
    function GetStatus: TJSRunnerStatus;
    function GetLastError: UnicodeString;
    function GetDebugEnabled: Boolean;
    procedure SetDebugEnabled(AValue: Boolean);
    function GetStepLimit: Int64;
    procedure SetStepLimit(AValue: Int64);
    function GetTimeLimitMs: Int64;
    procedure SetTimeLimitMs(AValue: Int64);
    function GetMemoryLimit: Int64;
    procedure SetMemoryLimit(AValue: Int64);
    function GetRegExpStackLimit: Int64;
    procedure SetRegExpStackLimit(AValue: Int64);
    function GetRegExpStepLimit: Int64;
    procedure SetRegExpStepLimit(AValue: Int64);
    function GetGCThreshold: Integer;
    procedure SetGCThreshold(AValue: Integer);
    function GetAutoGC: Boolean;
    procedure SetAutoGC(AValue: Boolean);
    procedure AddCommand(ACommand: TJSRunnerCommand);
    function TakeCommand: TJSRunnerCommand;
    procedure AddDebugCommand(ACommand: TJSRunnerDebugCommand);
    function TakeDebugCommand: TJSRunnerDebugCommand;
    procedure PushEvent(AEvent: TJSRunnerEvent);
    function TakeEvent: TJSRunnerEvent;
    procedure DeliverEvent(AEvent: TJSRunnerEvent);
    procedure DeliverQueuedEvent;
    procedure EngineDebugPause(AEngine: TJSEngine;
      AReason: TJSDebugPauseReason);
    procedure EngineModuleResolve(AEngine: TJSEngine;
      const ASpecifier, AReferrer: UnicodeString;
      var AResolved: UnicodeString);
    procedure EngineModuleLoad(AEngine: TJSEngine;
      const ASpecifier: UnicodeString; var ASource: UnicodeString;
      var AFound: Boolean);
    procedure EngineModuleImportMeta(AEngine: TJSEngine;
      const ASpecifier: UnicodeString; AMeta: TJSValue);
    function RunnerPrint(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ModuleFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ModuleRejected(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure EmitValueResult(AKind: TJSRunnerEventKind; ACommandId,
      ATag: Int64; AResultKind: TJSRunnerResultKind; const AValue: TJSValue);
    procedure EmitException(ACommandId, ATag: Int64;
      AResultKind: TJSRunnerResultKind; E: Exception);
    procedure EmitResultEvent(AEvent: TJSRunnerEvent; const AValue: TJSValue);
    function BuildPauseEvent(AReason: TJSDebugPauseReason): TJSRunnerEvent;
    function ProcessDebugCommand(ACommand: TJSRunnerDebugCommand): Boolean;
    procedure AttachModulePromise(ACommand: TJSRunnerCommand;
      const APromise: TJSValue);
    procedure CleanupModuleWait(AUserData: Pointer; AUnprotect: Boolean);
    procedure ExecuteCommand(ACommand: TJSRunnerCommand);
    procedure PumpDeferredOnce;
    procedure ThreadMain;
    procedure ShutdownInternal;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Start(AOwnerThread: TThread = nil);
    procedure Shutdown;
    function PostEvaluate(const ASource, ASourceName: UnicodeString;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostExecuteFile(const AFileName: UTF8String;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostEvaluateModule(const ASource, ASpecifier: UnicodeString;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostDebugEvaluate(const AExpr: UnicodeString; AFrame: Integer;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    procedure PostDebugCommand(ACommand: TJSRunnerDebugCommand);
    procedure Cancel;
    procedure Pause;
    function Poll(AMaxEvents: Integer = 0): Integer;
    property Status: TJSRunnerStatus read GetStatus;
    property LastError: UnicodeString read GetLastError;
    property OnEvent: TJSRunnerEventEvent read FOnEvent write FOnEvent;
    property OnOutput: TJSRunnerOutputEvent read FOnOutput write FOnOutput;
    property OnModuleResolve: TJSModuleResolveEvent read FOnModuleResolve
      write FOnModuleResolve;
    property OnModuleLoad: TJSModuleLoadEvent read FOnModuleLoad
      write FOnModuleLoad;
    property OnModuleImportMeta: TJSModuleImportMetaEvent
      read FOnModuleImportMeta write FOnModuleImportMeta;
    property DebugEnabled: Boolean read GetDebugEnabled write SetDebugEnabled;
    property StepLimit: Int64 read GetStepLimit write SetStepLimit;
    property TimeLimitMs: Int64 read GetTimeLimitMs write SetTimeLimitMs;
    property MemoryLimit: Int64 read GetMemoryLimit write SetMemoryLimit;
    property RegExpStackLimit: Int64 read GetRegExpStackLimit
      write SetRegExpStackLimit;
    property RegExpStepLimit: Int64 read GetRegExpStepLimit
      write SetRegExpStepLimit;
    property GCThreshold: Integer read GetGCThreshold write SetGCThreshold;
    property AutoGC: Boolean read GetAutoGC write SetAutoGC;
  end;

  TJSRunnerThread = class(TThread)
  private
    FRunner: TJSEngineRunner;
  protected
    procedure Execute; override;
  public
    constructor Create(ARunner: TJSEngineRunner);
  end;

  EJSRunnerError = class(Exception);

implementation

uses
  jslexer, jscompiler, jsvm, jsdefer;

{ ----------------------------- lists/events ----------------------------- }

function TJSRunnerVariableList.VariableAt(AIndex: Integer): TJSRunnerVariable;
begin
  Result := TJSRunnerVariable(Items[AIndex]);
end;

procedure TJSRunnerVariableList.AddVariable(AVariable: TJSRunnerVariable);
begin
  inherited Add(Pointer(AVariable));
end;

function TJSRunnerFrameList.FrameAt(AIndex: Integer): TJSRunnerFrame;
begin
  Result := TJSRunnerFrame(Items[AIndex]);
end;

procedure TJSRunnerFrameList.AddFrame(AFrame: TJSRunnerFrame);
begin
  inherited Add(Pointer(AFrame));
end;

function TJSRunnerEventList.EventAt(AIndex: Integer): TJSRunnerEvent;
begin
  Result := TJSRunnerEvent(Items[AIndex]);
end;

procedure TJSRunnerEventList.AddEvent(AEvent: TJSRunnerEvent);
begin
  inherited Add(Pointer(AEvent));
end;

function TJSRunnerEventList.TakeFirst: TJSRunnerEvent;
begin
  if Count = 0 then
    Exit(nil);
  Result := EventAt(0);
  Delete(0);
end;

constructor TJSRunnerFrame.Create;
begin
  inherited Create;
  Index := 0;
  Name := '';
  SourceName := '';
  Line := 0;
  Column := 0;
  ThisText := '';
  Locals := TJSRunnerVariableList.Create;
end;

destructor TJSRunnerFrame.Destroy;
var
  I: Integer;
begin
  if Locals <> nil then
  begin
    for I := 0 to Locals.Count - 1 do
      Locals.VariableAt(I).Free;
    Locals.Free;
  end;
  inherited Destroy;
end;

constructor TJSRunnerEvent.Create(AKind: TJSRunnerEventKind);
begin
  inherited Create;
  Kind := AKind;
  CommandId := 0;
  Tag := 0;
  ResultKind := rrText;
  Text := '';
  Json := '';
  Clone := nil;
  ErrorKind := '';
  ErrorLine := 0;
  ErrorColumn := 0;
  PauseReason := dprPause;
  SourceName := '';
  SourceLine := 0;
  SourceColumn := 0;
  Frames := nil;
  BreakpointId := 0;
  OutputText := '';
end;

destructor TJSRunnerEvent.Destroy;
var
  I: Integer;
begin
  Clone.Free;
  if Frames <> nil then
  begin
    for I := 0 to Frames.Count - 1 do
      Frames.FrameAt(I).Free;
    Frames.Free;
  end;
  inherited Destroy;
end;

function TJSRunnerEvent.TakeClone: TJSStructuredClone;
begin
  Result := Clone;
  Clone := nil;
end;

constructor TJSRunnerDebugCommand.Create(AKind: TJSRunnerDebugCommandKind);
begin
  inherited Create;
  Id := 0;
  Kind := AKind;
  SourceName := '';
  Condition := '';
  FunctionName := '';
  Source := '';
  VariableName := '';
  ValueJson := '';
  Line := 0;
  Column := 0;
  IgnoreCount := 0;
  BreakpointId := 0;
  Frame := 0;
  Temporary := False;
  Enabled := True;
  ResultKind := rrText;
  Tag := 0;
end;

function TJSRunnerCommandList.CommandAt(AIndex: Integer): TJSRunnerCommand;
begin
  Result := TJSRunnerCommand(Items[AIndex]);
end;

procedure TJSRunnerCommandList.AddCommand(ACommand: TJSRunnerCommand);
begin
  inherited Add(Pointer(ACommand));
end;

function TJSRunnerCommandList.TakeFirst: TJSRunnerCommand;
begin
  if Count = 0 then
    Exit(nil);
  Result := CommandAt(0);
  Delete(0);
end;

function TJSRunnerDebugCommandList.CommandAt(
  AIndex: Integer): TJSRunnerDebugCommand;
begin
  Result := TJSRunnerDebugCommand(Items[AIndex]);
end;

procedure TJSRunnerDebugCommandList.AddCommand(
  ACommand: TJSRunnerDebugCommand);
begin
  inherited Add(Pointer(ACommand));
end;

function TJSRunnerDebugCommandList.TakeFirst: TJSRunnerDebugCommand;
begin
  if Count = 0 then
    Exit(nil);
  Result := CommandAt(0);
  Delete(0);
end;

{ ----------------------------- module wait ----------------------------- }

type
  TModuleWait = class
public
  CommandId: Int64;
  Tag: Int64;
  ResultKind: TJSRunnerResultKind;
  FulfilledFn: TJSValue;
  RejectedFn: TJSValue;
  PromiseValue: TJSValue;
  ThenResult: TJSValue;
  FulfilledToken: Int64;
  RejectedToken: Int64;
  PromiseToken: Int64;
  ThenResultToken: Int64;
  Settled: Boolean;
  constructor Create;
end;

constructor TModuleWait.Create;
begin
  inherited Create;
  CommandId := 0;
  Tag := 0;
  ResultKind := rrText;
  FulfilledFn := nil;
  RejectedFn := nil;
  PromiseValue := nil;
  ThenResult := nil;
  FulfilledToken := 0;
  RejectedToken := 0;
  PromiseToken := 0;
  ThenResultToken := 0;
  Settled := False;
end;

{ ----------------------------- runner thread ----------------------------- }

constructor TJSRunnerThread.Create(ARunner: TJSEngineRunner);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FRunner := ARunner;
end;

procedure TJSRunnerThread.Execute;
begin
  FRunner.ThreadMain;
end;

{ ----------------------------- runner ----------------------------- }

constructor TJSEngineRunner.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FCommandEvent := TEvent.Create(nil, False, False, '');
  FDebugCommandEvent := TEvent.Create(nil, False, False, '');
  FInbox := TJSRunnerCommandList.Create;
  FDebugCommands := TJSRunnerDebugCommandList.Create;
  FOutbox := TJSRunnerEventList.Create;
  FModuleWaits := TList.Create;
  FThread := nil;
  FEngine := nil;
  FStatus := jrsCreated;
  FStarted := False;
  FStopRequested := False;
  FLastError := '';
  FNextCommandId := 0;
  FOwnerThread := nil;
  FOnEvent := nil;
  FOnOutput := nil;
  FOnModuleResolve := nil;
  FOnModuleLoad := nil;
  FOnModuleImportMeta := nil;
  FDebugEnabled := False;
  FStepLimit := 0;
  FTimeLimitMs := 0;
  FMemoryLimit := 0;
  FRegExpStackLimit := 0;
  FRegExpStepLimit := 0;
  FGCThreshold := 0;
  FAutoGC := True;
end;

destructor TJSEngineRunner.Destroy;
var
  I: Integer;
begin
  Shutdown;
  TThread.RemoveQueuedEvents(FOwnerThread, @DeliverQueuedEvent);
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FThread.Free;
    FThread := nil;
  end;
  while FInbox.Count > 0 do
    FInbox.TakeFirst.Free;
  while FDebugCommands.Count > 0 do
    FDebugCommands.TakeFirst.Free;
  while FOutbox.Count > 0 do
    FOutbox.TakeFirst.Free;
  for I := 0 to FModuleWaits.Count - 1 do
    TModuleWait(FModuleWaits[I]).Free;
  FModuleWaits.Free;
  FInbox.Free;
  FDebugCommands.Free;
  FOutbox.Free;
  FCommandEvent.Free;
  FDebugCommandEvent.Free;
  FLock.Free;
  inherited Destroy;
end;

function TJSEngineRunner.NextCommandId: Int64;
begin
  FLock.Enter;
  try
    Inc(FNextCommandId);
    Result := FNextCommandId;
  finally
    FLock.Leave;
  end;
end;

procedure TJSEngineRunner.SetStatus(AStatus: TJSRunnerStatus);
begin
  FLock.Enter;
  try
    FStatus := AStatus;
  finally
    FLock.Leave;
  end;
end;

function TJSEngineRunner.GetStatus: TJSRunnerStatus;
begin
  FLock.Enter;
  try
    Result := FStatus;
  finally
    FLock.Leave;
  end;
end;

function TJSEngineRunner.GetLastError: UnicodeString;
begin
  FLock.Enter;
  try
    Result := FLastError;
  finally
    FLock.Leave;
  end;
end;

function TJSEngineRunner.GetDebugEnabled: Boolean;
begin
  Result := FDebugEnabled;
end;

procedure TJSEngineRunner.SetDebugEnabled(AValue: Boolean);
begin
  if GetStatus <> jrsCreated then
    raise EJSRunnerError.Create(
      'TJSEngineRunner.DebugEnabled must be set before Start');
  FDebugEnabled := AValue;
end;

function TJSEngineRunner.GetStepLimit: Int64;
begin
  Result := FStepLimit;
end;

procedure TJSEngineRunner.SetStepLimit(AValue: Int64);
begin
  FStepLimit := AValue;
end;

function TJSEngineRunner.GetTimeLimitMs: Int64;
begin
  Result := FTimeLimitMs;
end;

procedure TJSEngineRunner.SetTimeLimitMs(AValue: Int64);
begin
  FTimeLimitMs := AValue;
end;

function TJSEngineRunner.GetMemoryLimit: Int64;
begin
  Result := FMemoryLimit;
end;

procedure TJSEngineRunner.SetMemoryLimit(AValue: Int64);
begin
  FMemoryLimit := AValue;
end;

function TJSEngineRunner.GetRegExpStackLimit: Int64;
begin
  Result := FRegExpStackLimit;
end;

procedure TJSEngineRunner.SetRegExpStackLimit(AValue: Int64);
begin
  FRegExpStackLimit := AValue;
end;

function TJSEngineRunner.GetRegExpStepLimit: Int64;
begin
  Result := FRegExpStepLimit;
end;

procedure TJSEngineRunner.SetRegExpStepLimit(AValue: Int64);
begin
  FRegExpStepLimit := AValue;
end;

function TJSEngineRunner.GetGCThreshold: Integer;
begin
  Result := FGCThreshold;
end;

procedure TJSEngineRunner.SetGCThreshold(AValue: Integer);
begin
  FGCThreshold := AValue;
end;

function TJSEngineRunner.GetAutoGC: Boolean;
begin
  Result := FAutoGC;
end;

procedure TJSEngineRunner.SetAutoGC(AValue: Boolean);
begin
  FAutoGC := AValue;
end;

procedure TJSEngineRunner.AddCommand(ACommand: TJSRunnerCommand);
begin
  FLock.Enter;
  try
    FInbox.AddCommand(ACommand);
  finally
    FLock.Leave;
  end;
  FCommandEvent.SetEvent;
end;

function TJSEngineRunner.TakeCommand: TJSRunnerCommand;
begin
  FLock.Enter;
  try
    Result := FInbox.TakeFirst;
  finally
    FLock.Leave;
  end;
end;

procedure TJSEngineRunner.AddDebugCommand(ACommand: TJSRunnerDebugCommand);
begin
  FLock.Enter;
  try
    FDebugCommands.AddCommand(ACommand);
  finally
    FLock.Leave;
  end;
  FDebugCommandEvent.SetEvent;
  FCommandEvent.SetEvent;
end;

function TJSEngineRunner.TakeDebugCommand: TJSRunnerDebugCommand;
begin
  FLock.Enter;
  try
    Result := FDebugCommands.TakeFirst;
  finally
    FLock.Leave;
  end;
end;

procedure TJSEngineRunner.PushEvent(AEvent: TJSRunnerEvent);
var
  Deliver: Boolean;
begin
  FLock.Enter;
  try
    FOutbox.AddEvent(AEvent);
    Deliver := Assigned(FOnEvent) or
      ((AEvent.Kind = jrekOutput) and Assigned(FOnOutput));
  finally
    FLock.Leave;
  end;
  if Deliver then
    TThread.Queue(FOwnerThread, @DeliverQueuedEvent);
end;

function TJSEngineRunner.TakeEvent: TJSRunnerEvent;
begin
  FLock.Enter;
  try
    Result := FOutbox.TakeFirst;
  finally
    FLock.Leave;
  end;
end;

procedure TJSEngineRunner.DeliverEvent(AEvent: TJSRunnerEvent);
begin
  if AEvent = nil then
    Exit;
  if AEvent.Kind = jrekOutput then
  begin
    if Assigned(FOnOutput) then
      FOnOutput(Self, AEvent.OutputText)
    else if Assigned(FOnEvent) then
      FOnEvent(Self, AEvent);
  end
  else if Assigned(FOnEvent) then
    FOnEvent(Self, AEvent);
end;

// Вызывается через TThread.Queue на потоке владельца: забирает ровно одно
// событие из outbox, поэтому Poll и очередь не доставляют его дважды.
// EN: Invoked via TThread.Queue on the owner thread; takes exactly one outbox
// event, so Poll and queued delivery never duplicate it.
procedure TJSEngineRunner.DeliverQueuedEvent;
var
  E: TJSRunnerEvent;
begin
  E := TakeEvent;
  if E = nil then
    Exit;
  try
    DeliverEvent(E);
  finally
    E.Free;
  end;
end;

procedure TJSEngineRunner.Start(AOwnerThread: TThread);
begin
  if FStarted then
    raise EJSRunnerError.Create('TJSEngineRunner: already started');
  FStarted := True;
  FStopRequested := False;
  FOwnerThread := AOwnerThread;
  SetStatus(jrsStarting);
  FThread := TJSRunnerThread.Create(Self);
  FThread.Start;
end;

procedure TJSEngineRunner.ShutdownInternal;
var
  ThreadRef: TThread;
begin
  FLock.Enter;
  try
    if not FStarted then
      Exit;
    FStopRequested := True;
    if FEngine <> nil then
      FEngine.RequestCancel;
    ThreadRef := FThread;
  finally
    FLock.Leave;
  end;
  FCommandEvent.SetEvent;
  FDebugCommandEvent.SetEvent;
  if ThreadRef <> nil then
    ThreadRef.WaitFor;
  TThread.RemoveQueuedEvents(FOwnerThread, @DeliverQueuedEvent);
  FLock.Enter;
  try
    FStarted := False;
    FThread := nil;
    if FStatus <> jrsFailed then
      FStatus := jrsStopped;
  finally
    FLock.Leave;
  end;
  if ThreadRef <> nil then
    ThreadRef.Free;
end;

procedure TJSEngineRunner.Shutdown;
begin
  ShutdownInternal;
end;

function TJSEngineRunner.PostEvaluate(const ASource, ASourceName: UnicodeString;
  AResultKind: TJSRunnerResultKind; ATag: Int64): Int64;
var
  Cmd: TJSRunnerCommand;
begin
  if not (GetStatus in [jrsStarting, jrsRunning]) then
    raise EJSRunnerError.Create('TJSEngineRunner: runner is not running');
  Cmd := TJSRunnerCommand.Create;
  Cmd.Kind := jrckEvaluate;
  Cmd.Source := ASource;
  Cmd.SourceName := ASourceName;
  Cmd.ResultKind := AResultKind;
  Cmd.Tag := ATag;
  Cmd.Id := NextCommandId;
  Result := Cmd.Id;
  AddCommand(Cmd);
end;

function TJSEngineRunner.PostExecuteFile(const AFileName: UTF8String;
  AResultKind: TJSRunnerResultKind; ATag: Int64): Int64;
var
  Cmd: TJSRunnerCommand;
begin
  if not (GetStatus in [jrsStarting, jrsRunning]) then
    raise EJSRunnerError.Create('TJSEngineRunner: runner is not running');
  Cmd := TJSRunnerCommand.Create;
  Cmd.Kind := jrckExecuteFile;
  Cmd.FileName := AFileName;
  Cmd.ResultKind := AResultKind;
  Cmd.Tag := ATag;
  Cmd.Id := NextCommandId;
  Result := Cmd.Id;
  AddCommand(Cmd);
end;

function TJSEngineRunner.PostEvaluateModule(const ASource,
  ASpecifier: UnicodeString; AResultKind: TJSRunnerResultKind;
  ATag: Int64): Int64;
var
  Cmd: TJSRunnerCommand;
begin
  if not (GetStatus in [jrsStarting, jrsRunning]) then
    raise EJSRunnerError.Create('TJSEngineRunner: runner is not running');
  Cmd := TJSRunnerCommand.Create;
  Cmd.Kind := jrckEvaluateModule;
  Cmd.Source := ASource;
  Cmd.Specifier := ASpecifier;
  Cmd.ResultKind := AResultKind;
  Cmd.Tag := ATag;
  Cmd.Id := NextCommandId;
  Result := Cmd.Id;
  AddCommand(Cmd);
end;

function TJSEngineRunner.PostDebugEvaluate(const AExpr: UnicodeString;
  AFrame: Integer; AResultKind: TJSRunnerResultKind; ATag: Int64): Int64;
var
  Cmd: TJSRunnerDebugCommand;
begin
  if not (GetStatus in [jrsStarting, jrsRunning]) then
    raise EJSRunnerError.Create('TJSEngineRunner: runner is not running');
  Cmd := TJSRunnerDebugCommand.Create(jrdcDebugEvaluate);
  Cmd.Source := AExpr;
  Cmd.Frame := AFrame;
  Cmd.ResultKind := AResultKind;
  Cmd.Tag := ATag;
  Cmd.Id := NextCommandId;
  Result := Cmd.Id;
  AddDebugCommand(Cmd);
end;

procedure TJSEngineRunner.PostDebugCommand(ACommand: TJSRunnerDebugCommand);
begin
  if ACommand = nil then
    raise EJSRunnerError.Create('TJSEngineRunner.PostDebugCommand: nil command');
  if not (GetStatus in [jrsStarting, jrsRunning]) then
  begin
    ACommand.Free;
    raise EJSRunnerError.Create('TJSEngineRunner: runner is not running');
  end;
  if ACommand.Id = 0 then
    ACommand.Id := NextCommandId;
  AddDebugCommand(ACommand);
end;

procedure TJSEngineRunner.Cancel;
begin
  FLock.Enter;
  try
    if FEngine <> nil then
      FEngine.RequestCancel;
  finally
    FLock.Leave;
  end;
  FDebugCommandEvent.SetEvent;
end;

procedure TJSEngineRunner.Pause;
begin
  if not FDebugEnabled then
    raise EJSRunnerError.Create(
      'TJSEngineRunner.Pause requires DebugEnabled=True');
  if not (GetStatus in [jrsStarting, jrsRunning]) then
    raise EJSRunnerError.Create('TJSEngineRunner: runner is not running');
  FLock.Enter;
  try
    if (FEngine <> nil) and (not FEngine.DebugPaused) then
      FEngine.DebugPause;
  finally
    FLock.Leave;
  end;
end;

function TJSEngineRunner.Poll(AMaxEvents: Integer): Integer;
var
  E: TJSRunnerEvent;
begin
  Result := 0;
  while (AMaxEvents <= 0) or (Result < AMaxEvents) do
  begin
    E := TakeEvent;
    if E = nil then
      Break;
    try
      DeliverEvent(E);
    finally
      E.Free;
    end;
    Inc(Result);
  end;
end;

{ ----------------------------- result helpers ----------------------------- }

procedure TJSEngineRunner.EmitResultEvent(AEvent: TJSRunnerEvent;
  const AValue: TJSValue);
var
  Token: Int64;
  TextOk: Boolean;
begin
  Token := 0;
  if AValue <> nil then
    Token := FEngine.Protect(AValue);
  try
    if AEvent.ResultKind in [rrText, rrBoth] then
    begin
      TextOk := True;
      try
        if AValue = nil then
          AEvent.Text := 'undefined'
        else
          AEvent.Text := AValue.ToString;
      except
        on E: Exception do
        begin
          TextOk := False;
          AEvent.Text := '';
        end;
      end;
      try
        if AValue <> nil then
          AEvent.Json := FEngine.StringifyJSON(AValue)
        else
          AEvent.Json := '';
      except
        AEvent.Json := '';
      end;
      // Namespace-объекты (null prototype) не приводятся к примитиву; для
      // них текстовая форма падает, но JSON/clone валидны. Не превращаем
      // успешный результат в ошибку из-за ToString.
      // EN: Namespace objects (null prototype) cannot be converted to a
      // primitive; ToString fails while JSON/clone are valid. Do not turn a
      // successful result into an error because of ToString.
      if not TextOk then
      begin
        if AEvent.Json <> '' then
          AEvent.Text := AEvent.Json
        else
          AEvent.Text := '<unprintable>';
      end;
    end;
    if AEvent.ResultKind in [rrClone, rrBoth] then
    begin
      try
        if AValue = nil then
          AEvent.Clone := TJSStructuredClone.Create(FEngine.UndefinedValue())
        else
          AEvent.Clone := TJSStructuredClone.Create(AValue);
      except
        on E: Exception do
        begin
          if AEvent.ErrorKind = '' then
            AEvent.ErrorKind := 'CloneError';
          AEvent.Text := UnicodeString(E.Message);
          AEvent.Clone.Free;
          AEvent.Clone := nil;
        end;
      end;
    end;
  finally
    if Token <> 0 then
      FEngine.Unprotect(Token);
  end;
end;

procedure TJSEngineRunner.EmitValueResult(AKind: TJSRunnerEventKind;
  ACommandId, ATag: Int64; AResultKind: TJSRunnerResultKind;
  const AValue: TJSValue);
var
  E: TJSRunnerEvent;
begin
  E := TJSRunnerEvent.Create(AKind);
  E.CommandId := ACommandId;
  E.Tag := ATag;
  E.ResultKind := AResultKind;
  EmitResultEvent(E, AValue);
  if E.ErrorKind <> '' then
    E.Kind := jrekError;
  PushEvent(E);
end;

procedure TJSEngineRunner.EmitException(ACommandId, ATag: Int64;
  AResultKind: TJSRunnerResultKind; E: Exception);
var
  Event: TJSRunnerEvent;
  V: TJSValue;
  Msg: UnicodeString;
  Token: Int64;
begin
  Event := TJSRunnerEvent.Create(jrekError);
  Event.CommandId := ACommandId;
  Event.Tag := ATag;
  Event.ResultKind := AResultKind;
  Event.ErrorKind := 'Exception';
  Event.Text := UnicodeString(E.Message);
  V := nil;
  Token := 0;
  if E is EJSSyntaxError then
  begin
    Event.ErrorKind := 'SyntaxError';
    Event.ErrorLine := EJSSyntaxError(E).Line;
    Event.ErrorColumn := EJSSyntaxError(E).Column;
  end
  else if E is EJSCompileError then
  begin
    Event.ErrorKind := 'CompileError';
    Event.ErrorLine := EJSCompileError(E).Line;
    Event.ErrorColumn := EJSCompileError(E).Column;
  end
  else if E is EJSBudgetExceeded then
  begin
    if Pos('cancelled', LowerCase(E.Message)) > 0 then
      Event.ErrorKind := 'Cancelled'
    else
      Event.ErrorKind := 'BudgetExceeded';
  end
  else if E is EJSMemoryLimitExceeded then
    Event.ErrorKind := 'MemoryLimit'
  else if E is EJSThrow then
  begin
    Event.ErrorKind := 'Throw';
    Event.ErrorLine := EJSThrow(E).Line;
    Event.ErrorColumn := EJSThrow(E).Column;
    V := EJSThrow(E).Value;
    // Значение исключения может вызвать пользовательский toString/GC;
    // защищаем его на время текстовой и clone-сериализации.
    // EN: The thrown value may run a user toString/GC; protect it while
    // EN: producing the text and clone forms.
    if V <> nil then
      Token := FEngine.Protect(V);
  end;
  try
    if (V <> nil) and (Event.ErrorKind = 'Throw') then
    begin
      try
        Msg := V.ToString;
      except
        Msg := UnicodeString(E.Message);
      end;
      Event.Text := Msg;
    end;
    if (V <> nil) and (AResultKind in [rrClone, rrBoth]) then
    begin
      try
        Event.Clone := TJSStructuredClone.Create(V);
      except
        Event.Clone.Free;
        Event.Clone := nil;
      end;
    end;
  finally
    if Token <> 0 then
      FEngine.Unprotect(Token);
  end;
  PushEvent(Event);
end;

{ ----------------------------- pause snapshot ----------------------------- }

function TJSEngineRunner.BuildPauseEvent(
  AReason: TJSDebugPauseReason): TJSRunnerEvent;
var
  I, J, Count: Integer;
  Frame: TJSRunnerFrame;
  VarItem: TJSRunnerVariable;
  V: TJSValue;
  S: UnicodeString;
begin
  Result := TJSRunnerEvent.Create(jrekPause);
  Result.PauseReason := AReason;
  Result.SourceName := FEngine.DebugCurrentSource;
  Result.SourceLine := FEngine.DebugCurrentLine;
  Result.SourceColumn := FEngine.DebugCurrentColumn;
  Result.Frames := TJSRunnerFrameList.Create;
  Count := FEngine.DebugFrameCount;
  for I := 0 to Count - 1 do
  begin
    Frame := TJSRunnerFrame.Create;
    Frame.Index := I;
    Frame.Name := FEngine.DebugFrameName(I);
    Frame.SourceName := FEngine.DebugFrameSource(I);
    Frame.Line := FEngine.DebugFrameLine(I);
    Frame.Column := FEngine.DebugFrameColumn(I);
    try
      V := FEngine.DebugFrameThis(I);
      if V = nil then
        Frame.ThisText := 'undefined'
      else
        Frame.ThisText := V.ToString;
    except
      on E: Exception do
        Frame.ThisText := '<error: ' + UnicodeString(E.Message) + '>';
    end;
    for J := 0 to FEngine.DebugLocalCount(I) - 1 do
    begin
      VarItem := TJSRunnerVariable.Create;
      VarItem.Name := FEngine.DebugLocalName(I, J);
      VarItem.State := FEngine.DebugLocalState(I, J);
      try
        V := FEngine.DebugLocalValue(I, J);
        if V = nil then
          VarItem.Text := 'undefined'
        else
          VarItem.Text := V.ToString;
      except
        on E: Exception do
          VarItem.Text := '<error: ' + UnicodeString(E.Message) + '>';
      end;
      Frame.Locals.AddVariable(VarItem);
    end;
    Result.Frames.AddFrame(Frame);
  end;
  // S используется только чтобы избежать предупреждения о неиспользуемой
  // переменной в старых сборках FPC. EN: keep FPC quiet about unused var.
  S := '';
  if S <> '' then
    Result.Text := S;
end;

function TJSEngineRunner.ProcessDebugCommand(
  ACommand: TJSRunnerDebugCommand): Boolean;
var
  E: TJSRunnerEvent;
  V: TJSValue;
  Ok: Boolean;
  Id: Integer;
begin
  Result := False;
  case ACommand.Kind of
    jrdcContinue:
      begin
        FEngine.DebugContinue;
        Result := True;
      end;
    jrdcStepInto:
      begin
        FEngine.DebugStepInto;
        Result := True;
      end;
    jrdcStepOver:
      begin
        FEngine.DebugStepOver;
        Result := True;
      end;
    jrdcStepOut:
      begin
        FEngine.DebugStepOut;
        Result := True;
      end;
    jrdcRunToLine:
      begin
        FEngine.DebugRunToLine(ACommand.Line);
        Result := True;
      end;
    jrdcSetBreakpoint:
      begin
        try
          Id := FEngine.SetBreakpoint(ACommand.SourceName, ACommand.Line,
            ACommand.Condition);
          E := TJSRunnerEvent.Create(jrekBreakpoint);
          E.CommandId := ACommand.Id;
          E.Tag := ACommand.Tag;
          E.BreakpointId := Id;
          E.Text := IntToStr(Id);
          PushEvent(E);
        except
          on Ex: Exception do
            EmitException(ACommand.Id, ACommand.Tag, rrText, Ex);
        end;
      end;
    jrdcSetBreakpointEx:
      begin
        try
          Id := FEngine.SetBreakpointEx(ACommand.SourceName, ACommand.Line,
            ACommand.Condition, ACommand.IgnoreCount, ACommand.Temporary);
          E := TJSRunnerEvent.Create(jrekBreakpoint);
          E.CommandId := ACommand.Id;
          E.Tag := ACommand.Tag;
          E.BreakpointId := Id;
          E.Text := IntToStr(Id);
          PushEvent(E);
        except
          on Ex: Exception do
            EmitException(ACommand.Id, ACommand.Tag, rrText, Ex);
        end;
      end;
    jrdcSetFunctionBreakpoint:
      begin
        try
          Id := FEngine.SetFunctionBreakpoint(ACommand.FunctionName,
            ACommand.Condition);
          E := TJSRunnerEvent.Create(jrekBreakpoint);
          E.CommandId := ACommand.Id;
          E.Tag := ACommand.Tag;
          E.BreakpointId := Id;
          E.Text := IntToStr(Id);
          PushEvent(E);
        except
          on Ex: Exception do
            EmitException(ACommand.Id, ACommand.Tag, rrText, Ex);
        end;
      end;
    jrdcClearBreakpoint:
      begin
        try
          Ok := False;
          FEngine.ClearBreakpoint(ACommand.BreakpointId);
          Ok := True;
          E := TJSRunnerEvent.Create(jrekBreakpoint);
          E.CommandId := ACommand.Id;
          E.Tag := ACommand.Tag;
          E.BreakpointId := ACommand.BreakpointId;
          if Ok then
            E.Text := 'true'
          else
            E.Text := 'false';
          PushEvent(E);
        except
          on Ex: Exception do
            EmitException(ACommand.Id, ACommand.Tag, rrText, Ex);
        end;
      end;
    jrdcSetBreakpointEnabled:
      begin
        try
          FEngine.SetBreakpointEnabled(ACommand.BreakpointId,
            ACommand.Enabled);
          E := TJSRunnerEvent.Create(jrekBreakpoint);
          E.CommandId := ACommand.Id;
          E.Tag := ACommand.Tag;
          E.BreakpointId := ACommand.BreakpointId;
          E.Text := 'ok';
          PushEvent(E);
        except
          on Ex: Exception do
            EmitException(ACommand.Id, ACommand.Tag, rrText, Ex);
        end;
      end;
    jrdcClearAllBreakpoints:
      begin
        try
          FEngine.ClearAllBreakpoints;
          E := TJSRunnerEvent.Create(jrekBreakpoint);
          E.CommandId := ACommand.Id;
          E.Tag := ACommand.Tag;
          E.Text := 'ok';
          PushEvent(E);
        except
          on Ex: Exception do
            EmitException(ACommand.Id, ACommand.Tag, rrText, Ex);
        end;
      end;
    jrdcDebugEvaluate:
      begin
        try
          V := FEngine.DebugEvaluate(ACommand.Source, ACommand.Frame);
          EmitValueResult(jrekDebugResult, ACommand.Id, ACommand.Tag,
            ACommand.ResultKind, V);
        except
          on Ex: Exception do
            EmitException(ACommand.Id, ACommand.Tag, ACommand.ResultKind, Ex);
        end;
      end;
    jrdcSetVariable:
      begin
        try
          V := FEngine.ParseJSON(ACommand.ValueJson);
          FEngine.DebugSetVariable(ACommand.VariableName, V, ACommand.Frame);
          EmitValueResult(jrekDebugResult, ACommand.Id, ACommand.Tag,
            rrText, V);
        except
          on Ex: Exception do
            EmitException(ACommand.Id, ACommand.Tag, rrText, Ex);
        end;
      end;
  end;
end;

// Синхронный callback VM на паузе: публикует snapshot и ждёт команду,
// не блокируя UI-поток (host читает события и шлёт PostDebugCommand).
// EN: Synchronous VM pause callback: publishes a snapshot and waits for a
// command without blocking the UI thread (host reads events and posts
// PostDebugCommand).
procedure TJSEngineRunner.EngineDebugPause(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
var
  Cmd: TJSRunnerDebugCommand;
  Stop: Boolean;
begin
  PushEvent(BuildPauseEvent(AReason));
  Stop := False;
  while not Stop do
  begin
    FLock.Enter;
    try
      Stop := FStopRequested;
    finally
      FLock.Leave;
    end;
    if Stop or FEngine.ExecutionCancelled then
    begin
      FEngine.DebugContinue;
      Exit;
    end;
    Cmd := TakeDebugCommand;
    if Cmd = nil then
    begin
      FDebugCommandEvent.WaitFor(10);
      Continue;
    end;
    try
      if ProcessDebugCommand(Cmd) then
        Exit;
    finally
      Cmd.Free;
    end;
  end;
  FEngine.DebugContinue;
end;

{ ----------------------------- module callbacks ----------------------------- }

procedure TJSEngineRunner.EngineModuleResolve(AEngine: TJSEngine;
  const ASpecifier, AReferrer: UnicodeString; var AResolved: UnicodeString);
begin
  AResolved := ASpecifier;
  if Assigned(FOnModuleResolve) then
    FOnModuleResolve(AEngine, ASpecifier, AReferrer, AResolved);
end;

procedure TJSEngineRunner.EngineModuleLoad(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; var ASource: UnicodeString;
  var AFound: Boolean);
begin
  ASource := '';
  AFound := False;
  if Assigned(FOnModuleLoad) then
    FOnModuleLoad(AEngine, ASpecifier, ASource, AFound);
end;

procedure TJSEngineRunner.EngineModuleImportMeta(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; AMeta: TJSValue);
begin
  if Assigned(FOnModuleImportMeta) then
    FOnModuleImportMeta(AEngine, ASpecifier, AMeta);
end;

procedure TJSEngineRunner.CleanupModuleWait(AUserData: Pointer;
  AUnprotect: Boolean);
var
  Ctx: TModuleWait;
  I: Integer;
begin
  Ctx := TModuleWait(AUserData);
  if Ctx = nil then
    Exit;
  if AUnprotect then
  begin
    if Ctx.FulfilledToken <> 0 then
      FEngine.Unprotect(Ctx.FulfilledToken);
    if Ctx.RejectedToken <> 0 then
      FEngine.Unprotect(Ctx.RejectedToken);
    if Ctx.PromiseToken <> 0 then
      FEngine.Unprotect(Ctx.PromiseToken);
    if Ctx.ThenResultToken <> 0 then
      FEngine.Unprotect(Ctx.ThenResultToken);
  end;
  for I := 0 to FModuleWaits.Count - 1 do
    if TModuleWait(FModuleWaits[I]) = Ctx then
    begin
      FModuleWaits.Delete(I);
      Break;
    end;
  Ctx.Free;
end;

function TJSEngineRunner.ModuleFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Ctx: TModuleWait;
  V: TJSValue;
  Id: Int64;
  Tag: Int64;
  Kind: TJSRunnerResultKind;
begin
  Ctx := TModuleWait(AUserData);
  if (Ctx = nil) or Ctx.Settled then
    Exit(FEngine.UndefinedValue());
  Ctx.Settled := True;
  Id := Ctx.CommandId;
  Tag := Ctx.Tag;
  Kind := Ctx.ResultKind;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    V := AArgs.ValueAt(0)
  else
    V := FEngine.UndefinedValue();
  EmitValueResult(jrekResult, Id, Tag, Kind, V);
  CleanupModuleWait(Ctx, True);
  Result := FEngine.UndefinedValue();
end;

function TJSEngineRunner.ModuleRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Ctx: TModuleWait;
  V: TJSValue;
  Event: TJSRunnerEvent;
  Token: Int64;
begin
  Ctx := TModuleWait(AUserData);
  if (Ctx = nil) or Ctx.Settled then
    Exit(FEngine.UndefinedValue());
  Ctx.Settled := True;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    V := AArgs.ValueAt(0)
  else
    V := FEngine.UndefinedValue();
  Event := TJSRunnerEvent.Create(jrekError);
  Event.CommandId := Ctx.CommandId;
  Event.Tag := Ctx.Tag;
  Event.ResultKind := Ctx.ResultKind;
  Event.ErrorKind := 'Rejected';
  Token := 0;
  if V <> nil then
    Token := FEngine.Protect(V);
  try
    try
      Event.Text := V.ToString;
    except
      on E: Exception do
        Event.Text := UnicodeString(E.Message);
    end;
    if Ctx.ResultKind in [rrClone, rrBoth] then
    begin
      try
        Event.Clone := TJSStructuredClone.Create(V);
      except
        Event.Clone.Free;
        Event.Clone := nil;
      end;
    end;
  finally
    if Token <> 0 then
      FEngine.Unprotect(Token);
  end;
  PushEvent(Event);
  CleanupModuleWait(Ctx, True);
  Result := FEngine.UndefinedValue();
end;

procedure TJSEngineRunner.AttachModulePromise(ACommand: TJSRunnerCommand;
  const APromise: TJSValue);
var
  Ctx: TModuleWait;
  ThenFn: TJSValue;
  Args: TJSValueList;
  Heap: TJSHeap;
  PromiseToken: Int64;
begin
  if (APromise = nil) or (not APromise.IsObject) then
  begin
    EmitValueResult(jrekResult, ACommand.Id, ACommand.Tag,
      ACommand.ResultKind, APromise);
    Exit;
  end;
  ThenFn := TJSObject(APromise).Get('then');
  if not (ThenFn is TJSFunction) then
  begin
    EmitValueResult(jrekResult, ACommand.Id, ACommand.Tag,
      ACommand.ResultKind, APromise);
    Exit;
  end;
  Heap := FEngine.Global.Heap;
  Ctx := TModuleWait.Create;
  Ctx.CommandId := ACommand.Id;
  Ctx.Tag := ACommand.Tag;
  Ctx.ResultKind := ACommand.ResultKind;
  Ctx.PromiseValue := APromise;
  Ctx.FulfilledFn := Heap.NewNativeFunction('moduleFulfilled', 1,
    @ModuleFulfilled, Ctx);
  Ctx.RejectedFn := Heap.NewNativeFunction('moduleRejected', 1,
    @ModuleRejected, Ctx);
  Ctx.FulfilledToken := FEngine.Protect(Ctx.FulfilledFn);
  Ctx.RejectedToken := FEngine.Protect(Ctx.RejectedFn);
  PromiseToken := FEngine.Protect(APromise);
  Ctx.PromiseToken := PromiseToken;
  FModuleWaits.Add(Pointer(Ctx));
  Args := TJSValueList.Create;
  try
    Args.AddValue(Ctx.FulfilledFn);
    Args.AddValue(Ctx.RejectedFn);
    try
      Ctx.ThenResult := TJSFunction(ThenFn).Call(APromise, Args);
      if Ctx.ThenResult <> nil then
        Ctx.ThenResultToken := FEngine.Protect(Ctx.ThenResult);
    except
      on E: Exception do
      begin
        CleanupModuleWait(Ctx, True);
        EmitException(ACommand.Id, ACommand.Tag, ACommand.ResultKind, E);
        Exit;
      end;
    end;
  finally
    Args.Free;
  end;
  // Уже settled Promise вызовет reaction в микрозадаче; дренируем здесь,
  // чтобы синхронные модули не ждали следующего idle-цикла.
  // EN: An already-settled Promise runs its reaction as a microtask; drain
  // here so synchronous modules do not wait for the next idle cycle.
  try
    FEngine.ProcessDeferred(0, False, -1);
  except
    on E: Exception do
      EmitException(ACommand.Id, ACommand.Tag, ACommand.ResultKind, E);
  end;
end;

{ ----------------------------- commands ----------------------------- }

procedure TJSEngineRunner.ExecuteCommand(ACommand: TJSRunnerCommand);
var
  V: TJSValue;
begin
  case ACommand.Kind of
    jrckEvaluate:
      begin
        try
          V := FEngine.Evaluate(ACommand.Source, ACommand.SourceName);
          EmitValueResult(jrekResult, ACommand.Id, ACommand.Tag,
            ACommand.ResultKind, V);
        except
          on E: Exception do
            EmitException(ACommand.Id, ACommand.Tag, ACommand.ResultKind, E);
        end;
      end;
    jrckExecuteFile:
      begin
        try
          V := FEngine.ExecuteFile(ACommand.FileName);
          EmitValueResult(jrekResult, ACommand.Id, ACommand.Tag,
            ACommand.ResultKind, V);
        except
          on E: Exception do
            EmitException(ACommand.Id, ACommand.Tag, ACommand.ResultKind, E);
        end;
      end;
    jrckEvaluateModule:
      begin
        try
          V := FEngine.EvaluateModule(ACommand.Source, ACommand.Specifier);
          AttachModulePromise(ACommand, V);
        except
          on E: Exception do
            EmitException(ACommand.Id, ACommand.Tag, ACommand.ResultKind, E);
        end;
      end;
  end;
end;

function TJSEngineRunner.RunnerPrint(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  R: TJSEngineRunner;
  I: Integer;
  S: UnicodeString;
  E: TJSRunnerEvent;
begin
  R := TJSEngineRunner(AUserData);
  S := '';
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
    begin
      if I > 0 then
        S := S + ' ';
      S := S + AArgs.ValueAt(I).ToString;
    end;
  E := TJSRunnerEvent.Create(jrekOutput);
  E.OutputText := S;
  R.PushEvent(E);
  Result := R.FEngine.UndefinedValue;
end;

procedure TJSEngineRunner.PumpDeferredOnce;
var
  Due, NowMs, WaitMs: Int64;
  ErrEvent: TJSRunnerEvent;
begin
  if FEngine = nil then
    Exit;
  Due := FEngine.NextDeferredDueMs;
  if Due < 0 then
    WaitMs := 20
  else
  begin
    NowMs := jsdefer.JSMonotonicMs;
    if Due <= NowMs then
      WaitMs := 0
    else
      WaitMs := Due - NowMs;
    if WaitMs > 20 then
      WaitMs := 20;
  end;
  if WaitMs = 0 then
  begin
    try
      FEngine.ProcessDeferred(0, False, -1);
    except
      on E: Exception do
      begin
        FLock.Enter;
        try
          FLastError := E.ClassName + ': ' + E.Message;
        finally
          FLock.Leave;
        end;
        ErrEvent := TJSRunnerEvent.Create(jrekError);
        if E is EJSBudgetExceeded then
        begin
          if Pos('cancelled', LowerCase(E.Message)) > 0 then
            ErrEvent.ErrorKind := 'Cancelled'
          else
            ErrEvent.ErrorKind := 'BudgetExceeded';
        end
        else
          ErrEvent.ErrorKind := 'DeferredError';
        ErrEvent.Text := UnicodeString(E.Message);
        PushEvent(ErrEvent);
      end;
    end;
  end
  else
    FCommandEvent.WaitFor(WaitMs);
end;

procedure TJSEngineRunner.ThreadMain;
var
  Eng: TJSEngine;
  Cmd: TJSRunnerCommand;
  DCmd: TJSRunnerDebugCommand;
  Ready: TJSRunnerEvent;
  Ctx: TModuleWait;
begin
  Eng := nil;
  try
    Eng := TJSEngine.Create;
    FLock.Enter;
    try
      FEngine := Eng;
    finally
      FLock.Leave;
    end;
    if FStepLimit > 0 then
      Eng.StepLimit := FStepLimit;
    if FTimeLimitMs > 0 then
      Eng.TimeLimitMs := FTimeLimitMs;
    if FMemoryLimit > 0 then
      Eng.MemoryLimit := FMemoryLimit;
    if FRegExpStackLimit > 0 then
      Eng.RegExpStackLimit := FRegExpStackLimit;
    if FRegExpStepLimit > 0 then
      Eng.RegExpStepLimit := FRegExpStepLimit;
    if FGCThreshold > 0 then
      Eng.GCThreshold := FGCThreshold;
    Eng.GCAutoEnabled := FAutoGC;
    if FDebugEnabled then
      Eng.DebugEnabled := True;
    Eng.OnDebugPause := @EngineDebugPause;
    Eng.OnModuleResolve := @EngineModuleResolve;
    Eng.OnModuleLoad := @EngineModuleLoad;
    Eng.OnModuleImportMeta := @EngineModuleImportMeta;
    Eng.RegisterFunction('print', @RunnerPrint, Pointer(Self));
    SetStatus(jrsRunning);
    Ready := TJSRunnerEvent.Create(jrekReady);
    PushEvent(Ready);
    while True do
    begin
      FLock.Enter;
      try
        if FStopRequested then
          Break;
      finally
        FLock.Leave;
      end;
      while True do
      begin
        DCmd := TakeDebugCommand;
        if DCmd = nil then
          Break;
        try
          ProcessDebugCommand(DCmd);
        finally
          DCmd.Free;
        end;
      end;
      Cmd := TakeCommand;
      if Cmd <> nil then
      begin
        try
          ExecuteCommand(Cmd);
        finally
          Cmd.Free;
        end;
        if Eng.ExecutionCancelled then
          Eng.ResetCancel;
        Continue;
      end;
      if Eng.ExecutionCancelled then
        Eng.ResetCancel;
      PumpDeferredOnce;
    end;
    SetStatus(jrsStopped);
  except
    on E: Exception do
    begin
      FLock.Enter;
      try
        FLastError := E.ClassName + ': ' + E.Message;
      finally
        FLock.Leave;
      end;
      Ready := TJSRunnerEvent.Create(jrekError);
      Ready.ErrorKind := 'ThreadError';
      Ready.Text := UnicodeString(E.Message);
      PushEvent(Ready);
      SetStatus(jrsFailed);
    end;
  end;
  if Eng <> nil then
  begin
    while FModuleWaits.Count > 0 do
    begin
      Ctx := TModuleWait(FModuleWaits[0]);
      CleanupModuleWait(Pointer(Ctx), True);
    end;
    FModuleWaits.Clear;
  end;
  FLock.Enter;
  try
    FEngine := nil;
  finally
    FLock.Leave;
  end;
  Eng.Free;
end;

end.
