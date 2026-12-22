unit jsdebug;
{$mode objfpc}{$H+}

{ jsdebug — внутреннее состояние отладчика (M14/M57).
  Назначение: breakpoint-ы, реестр исходников, режим паузы/шагов, состояние
  текущей остановки и call/return/throw/uncaught события. Публичный API остаётся в TJSEngine; этот юнит не является
  стабильным контрактом для хоста.
  Устройство: TJSDebugBreakpoint хранит source/line или имя функции, условие,
  ignore/temporary, hit count и лениво скомпилированный прототип условия;
  TJSDebugBreakpointList/TJSDebugSourceList — TList-наследники. TJSDebugger
  владеет списками и callback-ом OnPause, не содержит глобального состояния.
  Связи: используется jsvm (hooks) и jsengine (публичные методы/свойства).
  EN: Purpose: breakpoints/source registry/pause-step state/stop and call-return-throw events.
  EN: Design: TJSDebugBreakpoint stores location/condition/flags/hit count/lazy condition proto;
  EN: debugger owns lists and OnPause callback with no global state.
  EN: Links: used by jsvm hooks and jsengine public API.

  EN: jsdebug — internal debugger state (M14/M57).
  Purpose: breakpoints, source registry, pause/step mode, current stop state, and
  call/return/throw/uncaught events. Public API remains in TJSEngine; this unit
  is not a stable host contract.
  Design: TJSDebugBreakpoint stores source/line or function name, condition,
  ignore/temporary flags, hit count, and a lazily compiled condition prototype;
  TJSDebugBreakpointList/TJSDebugSourceList are TList descendants. TJSDebugger
  owns the lists and OnPause callback and has no global state.
  Links: used by jsvm (hooks) and jsengine (public methods/properties). }

interface

uses
  SysUtils, Classes, jscore, jsopcode;

type
  TJSDebugPauseReason = (dprBreakpoint, dprStep, dprPause, dprEntry,
    dprException, dprCall, dprReturn, dprThrow);
  TJSDebugStepMode = (dsmRun, dsmInto, dsmOver, dsmOut, dsmToLine);
  TJSDebugBreakpointKind = (dbkLine, dbkFunction);
  TJSDebugNotify = procedure(AReason: TJSDebugPauseReason) of object;

  TJSDebugSource = class
  public
    Name: UnicodeString;
    Text: UnicodeString;
    constructor Create(const AName, AText: UnicodeString);
  end;

  TJSDebugSourceList = class(TList)
  public
    function SourceAt(AIndex: Integer): TJSDebugSource;
    function Find(const AName: UnicodeString): TJSDebugSource;
    procedure PutSource(const AName, AText: UnicodeString);
  end;

  TJSDebugBreakpoint = class
  public
    Id: Integer;
    Kind: TJSDebugBreakpointKind;
    SourceName: UnicodeString;
    Line: Integer;
    FunctionName: UnicodeString;
    Condition: UnicodeString;
    ConditionProto: TJSFunctionProto;
    Temporary: Boolean;
    Enabled: Boolean;
    IgnoreCount: Integer;
    HitCount: Int64;
    constructor Create(AId: Integer; AKind: TJSDebugBreakpointKind);
    destructor Destroy; override;
  end;

  TJSDebugBreakpointList = class(TList)
  public
    function BreakpointAt(AIndex: Integer): TJSDebugBreakpoint;
    function Find(AId: Integer): TJSDebugBreakpoint;
    procedure AddBreakpoint(ABreakpoint: TJSDebugBreakpoint);
    procedure RemoveBreakpoint(ABreakpoint: TJSDebugBreakpoint);
  end;

  TJSDebugger = class
  private
    FSources: TJSDebugSourceList;
    FBreakpoints: TJSDebugBreakpointList;
    FNextBreakpointId: Integer;
    FEnabled: Boolean;
    FPaused: Boolean;
    // Атомарный флаг паузы: host-поток выставляет его через Pause,
    // VM-поток проверяет на safe point. LongInt, а не Boolean, для
    // InterlockedExchange. EN: Atomic pause flag (LongInt for InterlockedExchange).
    FPauseRequested: LongInt;
    FBreakOnException: Boolean;
    FBreakOnUncaughtException: Boolean;
    FBreakOnCall: Boolean;
    FBreakOnReturn: Boolean;
    FPauseReason: TJSDebugPauseReason;
    FCurrentException: TJSValue;
    FReturnValue: TJSValue;
    FCurrentSource: UnicodeString;
    FCurrentLine: Integer;
    FCurrentColumn: Integer;
    FStepMode: TJSDebugStepMode;
    FStepFrameDepth: Integer;
    FStepSource: UnicodeString;
    FStepLine: Integer;
    FStepPC: Integer;
    FStepTargetLine: Integer;
    FStepWaitLeave: Boolean;
    FLastConditionError: UnicodeString;
    function NewBreakpoint(ABreakpoint: TJSDebugBreakpoint): Integer;
    function GetPauseRequested: Boolean;
    procedure SetPauseRequested(AValue: Boolean);
  public
    OnPause: TJSDebugNotify;
    constructor Create;
    destructor Destroy; override;
    procedure RegisterSource(const AName, AText: UnicodeString);
    function SourceText(const AName: UnicodeString): UnicodeString;
    function SetBreakpoint(const ASourceName: UnicodeString; ALine: Integer;
      const ACondition: UnicodeString): Integer;
    function SetBreakpointEx(const ASourceName: UnicodeString; ALine: Integer;
      const ACondition: UnicodeString; AIgnoreCount: Integer;
      ATemporary: Boolean): Integer;
    function SetFunctionBreakpoint(const AFunctionName: UnicodeString;
      const ACondition: UnicodeString): Integer;
    function ClearBreakpoint(AId: Integer): Boolean;
    procedure ClearAllBreakpoints;
    procedure SetBreakpointEnabled(AId: Integer; AEnabled: Boolean);
    function BreakpointCount: Integer;
    function BreakpointHitCount(AId: Integer): Int64;
    procedure ArmStep(AMode: TJSDebugStepMode; ADepth: Integer;
      const ASource: UnicodeString; ALine, APC, ATargetLine: Integer);
    procedure ContinueRun;
    procedure RequestPause;
    property Enabled: Boolean read FEnabled write FEnabled;
    property BreakOnCall: Boolean read FBreakOnCall write FBreakOnCall;
    property BreakOnReturn: Boolean read FBreakOnReturn write FBreakOnReturn;
    property BreakOnUncaughtException: Boolean read FBreakOnUncaughtException
      write FBreakOnUncaughtException;
    property PauseReason: TJSDebugPauseReason read FPauseReason
      write FPauseReason;
    property CurrentException: TJSValue read FCurrentException
      write FCurrentException;
    property ReturnValue: TJSValue read FReturnValue write FReturnValue;
    property Paused: Boolean read FPaused write FPaused;
    property PauseRequested: Boolean read GetPauseRequested
      write SetPauseRequested;
    property BreakOnException: Boolean read FBreakOnException
      write FBreakOnException;
    property CurrentSource: UnicodeString read FCurrentSource
      write FCurrentSource;
    property CurrentLine: Integer read FCurrentLine write FCurrentLine;
    property CurrentColumn: Integer read FCurrentColumn write FCurrentColumn;
    property StepMode: TJSDebugStepMode read FStepMode write FStepMode;
    property StepFrameDepth: Integer read FStepFrameDepth
      write FStepFrameDepth;
    property StepSource: UnicodeString read FStepSource write FStepSource;
    property StepLine: Integer read FStepLine write FStepLine;
    property StepPC: Integer read FStepPC write FStepPC;
    property StepTargetLine: Integer read FStepTargetLine
      write FStepTargetLine;
    property StepWaitLeave: Boolean read FStepWaitLeave write FStepWaitLeave;
    property LastConditionError: UnicodeString read FLastConditionError
      write FLastConditionError;
    property Breakpoints: TJSDebugBreakpointList read FBreakpoints;
  end;

implementation

constructor TJSDebugSource.Create(const AName, AText: UnicodeString);
begin
  inherited Create;
  Name := AName;
  Text := AText;
end;

function TJSDebugSourceList.SourceAt(AIndex: Integer): TJSDebugSource;
begin
  Result := TJSDebugSource(Items[AIndex]);
end;

function TJSDebugSourceList.Find(const AName: UnicodeString): TJSDebugSource;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if SourceAt(I).Name = AName then
      Exit(SourceAt(I));
  Result := nil;
end;

// Реестр хранит последний текст для sourceName; повторная регистрация
// заменяет текст, не создавая дубликат.
// EN: Registry stores the latest text for sourceName; re-registration
// EN: replaces text without creating a duplicate.
procedure TJSDebugSourceList.PutSource(const AName, AText: UnicodeString);
var
  S: TJSDebugSource;
begin
  S := Find(AName);
  if S = nil then
  begin
    S := TJSDebugSource.Create(AName, AText);
    inherited Add(Pointer(S));
  end
  else
    S.Text := AText;
end;

constructor TJSDebugBreakpoint.Create(AId: Integer;
  AKind: TJSDebugBreakpointKind);
begin
  inherited Create;
  Id := AId;
  Kind := AKind;
  SourceName := '';
  Line := 0;
  FunctionName := '';
  Condition := '';
  ConditionProto := nil;
  Temporary := False;
  Enabled := True;
  IgnoreCount := 0;
  HitCount := 0;
end;

// Прототип условия живёт вместе с breakpoint-ом; Release освобождает его
// только после последней ссылки.
// EN: Condition prototype lives with the breakpoint; Release frees it
// EN: only after the last reference.
destructor TJSDebugBreakpoint.Destroy;
begin
  if ConditionProto <> nil then
    ConditionProto.Release;
  inherited Destroy;
end;

function TJSDebugBreakpointList.BreakpointAt(AIndex: Integer): TJSDebugBreakpoint;
begin
  Result := TJSDebugBreakpoint(Items[AIndex]);
end;

function TJSDebugBreakpointList.Find(AId: Integer): TJSDebugBreakpoint;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if BreakpointAt(I).Id = AId then
      Exit(BreakpointAt(I));
  Result := nil;
end;

procedure TJSDebugBreakpointList.AddBreakpoint(ABreakpoint: TJSDebugBreakpoint);
begin
  inherited Add(Pointer(ABreakpoint));
end;

procedure TJSDebugBreakpointList.RemoveBreakpoint(ABreakpoint: TJSDebugBreakpoint);
var
  I: Integer;
begin
  I := IndexOf(Pointer(ABreakpoint));
  if I >= 0 then
    Delete(I);
end;

constructor TJSDebugger.Create;
begin
  inherited Create;
  FSources := TJSDebugSourceList.Create;
  FBreakpoints := TJSDebugBreakpointList.Create;
  FNextBreakpointId := 0;
  FEnabled := False;
  FPaused := False;
  InterlockedExchange(FPauseRequested, 0);
  FBreakOnException := False;
  FBreakOnUncaughtException := False;
  FBreakOnCall := False;
  FBreakOnReturn := False;
  FPauseReason := dprPause;
  FCurrentException := nil;
  FReturnValue := nil;
  FCurrentSource := '';
  FCurrentLine := 0;
  FCurrentColumn := 0;
  FStepMode := dsmRun;
  FStepFrameDepth := 0;
  FStepSource := '';
  FStepLine := 0;
  FStepPC := 0;
  FStepTargetLine := 0;
  FStepWaitLeave := False;
  FLastConditionError := '';
  OnPause := nil;
end;

destructor TJSDebugger.Destroy;
var
  I: Integer;
begin
  for I := 0 to FBreakpoints.Count - 1 do
    FBreakpoints.BreakpointAt(I).Free;
  FBreakpoints.Free;
  for I := 0 to FSources.Count - 1 do
    FSources.SourceAt(I).Free;
  FSources.Free;
  inherited Destroy;
end;

procedure TJSDebugger.RegisterSource(const AName, AText: UnicodeString);
begin
  FSources.PutSource(AName, AText);
end;

function TJSDebugger.SourceText(const AName: UnicodeString): UnicodeString;
var
  S: TJSDebugSource;
begin
  S := FSources.Find(AName);
  if S = nil then
    Result := ''
  else
    Result := S.Text;
end;

function TJSDebugger.NewBreakpoint(ABreakpoint: TJSDebugBreakpoint): Integer;
begin
  Inc(FNextBreakpointId);
  ABreakpoint.Id := FNextBreakpointId;
  FBreakpoints.AddBreakpoint(ABreakpoint);
  Result := ABreakpoint.Id;
end;

function TJSDebugger.SetBreakpoint(const ASourceName: UnicodeString;
  ALine: Integer; const ACondition: UnicodeString): Integer;
begin
  Result := SetBreakpointEx(ASourceName, ALine, ACondition, 0, False);
end;

// Line breakpoint; ignore-счётчик и temporary применяются при срабатывании.
// EN: Line breakpoint; ignore counter and temporary flag are applied on hit.
function TJSDebugger.SetBreakpointEx(const ASourceName: UnicodeString;
  ALine: Integer; const ACondition: UnicodeString; AIgnoreCount: Integer;
  ATemporary: Boolean): Integer;
var
  B: TJSDebugBreakpoint;
begin
  if ALine < 1 then
    raise EArgumentException.Create('SetBreakpoint: line must be positive');
  if AIgnoreCount < 0 then
    raise EArgumentException.Create('SetBreakpoint: ignore count is negative');
  B := TJSDebugBreakpoint.Create(0, dbkLine);
  B.SourceName := ASourceName;
  B.Line := ALine;
  B.Condition := ACondition;
  B.IgnoreCount := AIgnoreCount;
  B.Temporary := ATemporary;
  Result := NewBreakpoint(B);
end;

function TJSDebugger.SetFunctionBreakpoint(const AFunctionName: UnicodeString;
  const ACondition: UnicodeString): Integer;
var
  B: TJSDebugBreakpoint;
begin
  if AFunctionName = '' then
    raise EArgumentException.Create('SetFunctionBreakpoint: empty name');
  B := TJSDebugBreakpoint.Create(0, dbkFunction);
  B.FunctionName := AFunctionName;
  B.Condition := ACondition;
  Result := NewBreakpoint(B);
end;

function TJSDebugger.ClearBreakpoint(AId: Integer): Boolean;
var
  B: TJSDebugBreakpoint;
begin
  B := FBreakpoints.Find(AId);
  if B = nil then
    Exit(False);
  FBreakpoints.RemoveBreakpoint(B);
  B.Free;
  Result := True;
end;

procedure TJSDebugger.ClearAllBreakpoints;
var
  I: Integer;
begin
  for I := 0 to FBreakpoints.Count - 1 do
    FBreakpoints.BreakpointAt(I).Free;
  FBreakpoints.Clear;
end;

procedure TJSDebugger.SetBreakpointEnabled(AId: Integer; AEnabled: Boolean);
var
  B: TJSDebugBreakpoint;
begin
  B := FBreakpoints.Find(AId);
  if B <> nil then
    B.Enabled := AEnabled;
end;

function TJSDebugger.BreakpointCount: Integer;
begin
  Result := FBreakpoints.Count;
end;

function TJSDebugger.BreakpointHitCount(AId: Integer): Int64;
var
  B: TJSDebugBreakpoint;
begin
  B := FBreakpoints.Find(AId);
  if B = nil then
    Result := 0
  else
    Result := B.HitCount;
end;

// Фиксирует точку отсчёта шага. Для run-to-line включается ожидание смены
// текущей строки, чтобы не остановиться повторно на ней же.
// EN: Fixes the step reference point. For run-to-line, waiting for current line
// EN: change is enabled to avoid stopping on the same line again.
procedure TJSDebugger.ArmStep(AMode: TJSDebugStepMode; ADepth: Integer;
  const ASource: UnicodeString; ALine, APC, ATargetLine: Integer);
begin
  FStepMode := AMode;
  FStepFrameDepth := ADepth;
  FStepSource := ASource;
  FStepLine := ALine;
  FStepPC := APC;
  FStepTargetLine := ATargetLine;
  FStepWaitLeave := (AMode = dsmToLine);
end;

function TJSDebugger.GetPauseRequested: Boolean;
begin
  Result := FPauseRequested <> 0;
end;

// Атомарная установка флага паузы: может вызываться из host-потока,
// пока VM-поток исполняет байт-код. EN: Atomic pause flag setter.
procedure TJSDebugger.SetPauseRequested(AValue: Boolean);
var
  NewValue: LongInt;
begin
  if AValue then
    NewValue := 1
  else
    NewValue := 0;
  InterlockedExchange(FPauseRequested, NewValue);
end;

procedure TJSDebugger.ContinueRun;
begin
  FStepMode := dsmRun;
  SetPauseRequested(False);
end;

procedure TJSDebugger.RequestPause;
begin
  SetPauseRequested(True);
end;

end.
