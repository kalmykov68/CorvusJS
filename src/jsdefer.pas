unit jsdefer;
{$mode objfpc}{$H+}

{ jsdefer — внутренняя очередь отложенных вызовов (M13).
  Назначение: хранит вызовы/timers, которые движок выполняет только когда свободен.
  Устройство: TJSDeferredEntry содержит callback/this/args, DueMs и Token;
  TJSDeferredList — TList записей. Движок сам владеет очередью и вызывает
  ProcessDeferred; фоновых потоков нет.
  Связи: используется jsengine; значения записей маркируются в MarkExtraRoots.
  EN: Purpose: stores calls/timers executed only when engine is idle.
  EN: Design: TJSDeferredEntry holds callback/this/args/DueMs/Token; queue is owned by engine.
  EN: Links: used by jsengine; entry values are marked in MarkExtraRoots.

  EN: jsdefer — internal deferred-call queue (M13).
  Purpose: stores calls/timers that the engine executes only when it is free.
  Design: TJSDeferredEntry holds callback/this/args, DueMs, and Token;
  TJSDeferredList is a TList of entries. The engine owns the queue and calls
  ProcessDeferred; there are no background threads.
  Links: used by jsengine; entry values are marked in MarkExtraRoots. }

interface

uses
  SysUtils, Classes, jscore;

type
  TJSDeferredKind = (jdkCall, jdkTimeout, jdkInterval);

  TJSDeferredEntry = class
  public
    Kind: TJSDeferredKind;
    Token: Int64;
    Callback: TJSValue;
    ThisValue: TJSValue;
    Args: TJSValueList;
    DueMs: Int64;
    IntervalMs: Integer;
    Cancelled: Boolean;
    constructor Create(AKind: TJSDeferredKind; AToken: Int64;
      const ACallback, AThis: TJSValue; AArgs: TJSValueList;
      ADueMs: Int64; AIntervalMs: Integer);
    destructor Destroy; override;
  end;

  TJSDeferredList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSDeferredEntry;
    procedure AddEntry(AEntry: TJSDeferredEntry);
    procedure RemoveEntry(AEntry: TJSDeferredEntry);
  end;

function JSMonotonicMs: Int64;

implementation

constructor TJSDeferredEntry.Create(AKind: TJSDeferredKind; AToken: Int64;
  const ACallback, AThis: TJSValue; AArgs: TJSValueList;
  ADueMs: Int64; AIntervalMs: Integer);
var
  I: Integer;
begin
  inherited Create;
  Kind := AKind;
  Token := AToken;
  Callback := ACallback;
  ThisValue := AThis;
  Args := TJSValueList.Create;
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
      Args.AddValue(AArgs.ValueAt(I));
  DueMs := ADueMs;
  IntervalMs := AIntervalMs;
  Cancelled := False;
end;

destructor TJSDeferredEntry.Destroy;
begin
  Args.Free;
  inherited Destroy;
end;

function TJSDeferredList.EntryAt(AIndex: Integer): TJSDeferredEntry;
begin
  Result := TJSDeferredEntry(Items[AIndex]);
end;

procedure TJSDeferredList.AddEntry(AEntry: TJSDeferredEntry);
begin
  inherited Add(Pointer(AEntry));
end;

procedure TJSDeferredList.RemoveEntry(AEntry: TJSDeferredEntry);
var
  I: Integer;
begin
  I := IndexOf(Pointer(AEntry));
  if I >= 0 then
    Delete(I);
end;

function JSMonotonicMs: Int64;
begin
  Result := Int64(GetTickCount64);
end;

end.
