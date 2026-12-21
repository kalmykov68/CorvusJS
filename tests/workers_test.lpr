program workers_test;
{$mode objfpc}{$H+}

{ workers_test — F12 host-driven worker runtime.
  Проверяет отдельный engine-поток, postMessage/onmessage/close, structured
  clone (Map/Set/BigInt/циклы), transfer ArrayBuffer, SharedArrayBuffer/
  Atomics.wait, ошибки worker-а, manager и изоляцию нескольких worker-ов.
  EN: Covers a separate engine thread, postMessage/onmessage/close, structured
  clone (Map/Set/BigInt/cycles), ArrayBuffer transfer, worker errors, manager,
  and multiple worker isolation.
  Связи: использует jsengine/jscore/jsworker; запускается run_tests.sh. }

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes, jsengine, jscore, jscollections, jsworker;

type
  TWorkerProbe = class
  public
    Engine: TJSEngine;
    Ready: Boolean;
    Pong: Boolean;
    PongValue: Double;
    PongSeen: Double;
    BigOk: Boolean;
    MapOk: Boolean;
    SetOk: Boolean;
    BytesOk: Boolean;
    SabOk: Boolean;
    Waiting: Boolean;
    WaitOk: Boolean;
    CycleOk: Boolean;
    Bye: Boolean;
    ErrorText: UnicodeString;
    procedure OnMessage(AWorker: TJSWorker; const AData: TJSValue);
    procedure OnError(AWorker: TJSWorker; const AMessage: UnicodeString);
  end;

  TMultiProbe = class
  public
    Count: Integer;
    procedure OnMessage(AWorker: TJSWorker; const AData: TJSValue);
  end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('workers failed: ', AMessage);
    Halt(1);
  end;
end;

procedure TWorkerProbe.OnMessage(AWorker: TJSWorker; const AData: TJSValue);
var
  Obj, MapObj, SetObj: TJSObject;
  Kind, V: TJSValue;
  Key: TJSValue;
  Idx: Integer;
begin
  if not AData.IsObject then
    Exit;
  Obj := TJSObject(AData);
  Kind := Obj.Get('type');
  case Kind.ToString of
    'ready':
      Ready := True;
    'pong':
      begin
        // OnMessage может вызвать Evaluate/GC; переданное значение защищено
        // Poll-ом на время callback-а.
        Engine.Evaluate('0;', 'worker-message-boundary');
        Pong := True;
        PongValue := Obj.Get('value').ToNumber;
        PongSeen := Obj.Get('seen').ToNumber;
        V := Obj.Get('big');
        BigOk := V.IsBigInt and (V.StringValue = '10');
        V := Obj.Get('map');
        MapOk := False;
        if V is TJSCollectionObject then
        begin
          MapObj := TJSObject(V);
          Key := Engine.NewString('a');
          Idx := TJSCollectionObject(MapObj).FindIndex(Key);
          MapOk := (Idx >= 0) and
            (TJSCollectionObject(MapObj).EntryAt(Idx).Value.NumberValue = 1);
        end;
        V := Obj.Get('set');
        SetOk := False;
        if V is TJSCollectionObject then
        begin
          SetObj := TJSObject(V);
          Key := Engine.NewNumber(2);
          SetOk := TJSCollectionObject(SetObj).FindIndex(Key) >= 0;
        end;
      end;
    'bytes':
      BytesOk := (Obj.Get('sum').ToNumber = 7) and
        (Obj.Get('len').ToNumber = 2);
    'sab-done':
      SabOk := Engine.Evaluate('Atomics.load(sabView, 0)', 'sab-check').ToNumber = 77;
    'waiting':
      Waiting := True;
    'wait-result':
      WaitOk := Obj.Get('value').ToString = 'ok';
    'cycle':
      CycleOk := Obj.Get('self') = AData;
    'bye':
      Bye := True;
  end;
end;

procedure TWorkerProbe.OnError(AWorker: TJSWorker;
  const AMessage: UnicodeString);
begin
  ErrorText := UnicodeString(AMessage);
end;

procedure TMultiProbe.OnMessage(AWorker: TJSWorker; const AData: TJSValue);
begin
  if AData.IsNumber and (AData.NumberValue = 42) then
    Inc(Count);
end;

function WaitReady(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.Ready then
      Exit(True);
    Sleep(1);
  end;
  Result := False;
end;

function WaitPong(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.Pong then
      Exit(True);
    Sleep(1);
  end;
  Result := False;
end;

function WaitBytes(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.BytesOk then
      Exit(True);
    Sleep(1);
  end;
  Result := False;
end;

function WaitCycle(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.CycleOk then
      Exit(True);
    Sleep(1);
  end;
  Result := False;
end;

function WaitSab(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.SabOk then
      Exit(True);
    Sleep(1);
  end;
  Result := False;
end;

function WaitWaiting(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.Waiting then
      Exit(True);
    Sleep(1);
  end;
  Result := False;
end;

function WaitWaitResult(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.WaitOk then
      Exit(True);
    Sleep(1);
  end;
  Result := False;
end;

function WaitBye(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.Bye then
      Exit(True);
    Sleep(1);
  end;
  Result := False;
end;

function WaitError(E: TJSEngine; W: TJSWorker; P: TWorkerProbe): Boolean;
var
  Deadline: QWord;
  V: TJSValue;
begin
  Deadline := GetTickCount64 + 5000;
  while GetTickCount64 < Deadline do
  begin
    W.Poll(E);
    if P.ErrorText <> '' then
      Exit(True);
    Sleep(1);
  end;
  // Always observe the worker's terminal status if the outbox event was
  // already consumed by an earlier Poll.
  V := E.UndefinedValue;
  Result := (W.Status = jwsFailed) and (V.IsUndefined);
end;

var
  E: TJSEngine;
  W, Bad: TJSWorker;
  Stress: array[0..2] of TJSWorker;
  P, BadProbe: TWorkerProbe;
  M: TJSWorkerManager;
  MP: TMultiProbe;
  Buf, Msg, StressMsg: TJSValue;
  TransferList: TJSValueList;
  I: Integer;
begin
  E := TJSEngine.Create;
  W := nil;
  Bad := nil;
  M := nil;
  try
    P := TWorkerProbe.Create;
    P.Engine := E;
    W := TJSWorker.Create(
      'var seen=0;' +
      'onmessage=function(e){' +
      ' if(e.data.type==="ping"){seen++;' +
      '  postMessage({type:"pong",value:e.data.value*2,seen:seen,' +
      '   big:10n,map:new Map([["a",1]]),set:new Set([2])});' +
      ' } else if(e.data.type==="buf"){' +
      '  var u=new Uint8Array(e.data.buf);' +
      '  postMessage({type:"bytes",sum:u[0]+u[1],len:u.length});' +
      ' } else if(e.data.type==="sab"){' +
      '  var p=new Int32Array(e.data.sab);Atomics.store(p,0,77);' +
      '  postMessage({type:"sab-done"});' +
      ' } else if(e.data.type==="wait"){' +
      '  var pw=new Int32Array(e.data.sab);postMessage({type:"waiting"});' +
      '  var wr=Atomics.wait(pw,0,0,2000);' +
      '  postMessage({type:"wait-result",value:wr});' +
      ' } else if(e.data.type==="cycle"){' +
      '  var o={type:"cycle"};o.self=o;postMessage(o);' +
      ' } else if(e.data.type==="close"){' +
      '  postMessage({type:"bye"});close();' +
      ' }};' +
      'postMessage({type:"ready"});', 'worker-main');
    W.OnMessage := @P.OnMessage;
    W.OnError := @P.OnError;
    W.Start;
    Check(WaitReady(E, W, P), 'ready message');

    Msg := E.Evaluate('({type:"ping",value:21})', 'ping');
    W.PostMessage(Msg);
    Check(WaitPong(E, W, P), 'pong message');
    Check(P.PongValue = 42, 'pong value');
    Check(P.PongSeen = 1, 'pong sequence');
    Check(P.BigOk, 'BigInt clone');
    Check(P.MapOk, 'Map clone');
    Check(P.SetOk, 'Set clone');

    Buf := E.Evaluate(
      'var xfer=new ArrayBuffer(2); new Uint8Array(xfer).set([3,4]); xfer;',
      'xfer');
    Msg := E.Evaluate('({type:"buf",buf:xfer})', 'buf-msg');
    TransferList := TJSValueList.Create;
    try
      TransferList.AddValue(Buf);
      W.PostMessage(Msg, TransferList);
    finally
      TransferList.Free;
    end;
    Check(E.Evaluate('xfer.detached', 'detached').ToBoolean,
      'ArrayBuffer transfer detaches source');
    Check(WaitBytes(E, W, P), 'transferred bytes');

    E.Evaluate('var sab = new SharedArrayBuffer(8);' +
      'var sabView = new Int32Array(sab); 1;', 'sab');
    Msg := E.Evaluate('({type:"sab", sab:sab})', 'sab-message');
    W.PostMessage(Msg);
    Check(WaitSab(E, W, P), 'SharedArrayBuffer is shared with worker');

    E.Evaluate('Atomics.store(sabView, 0, 0); 1;', 'sab-wait-reset');
    Msg := E.Evaluate('({type:"wait", sab:sab})', 'wait-message');
    W.PostMessage(Msg);
    Check(WaitWaiting(E, W, P), 'worker entered Atomics.wait');
    E.Evaluate('Atomics.notify(sabView, 0, 1); 1;', 'sab-notify');
    Check(WaitWaitResult(E, W, P), 'Atomics.wait wakeup');

    Msg := E.Evaluate('({type:"cycle"})', 'cycle');
    W.PostMessage(Msg);
    Check(WaitCycle(E, W, P), 'cyclic object clone');

    Msg := E.Evaluate('({type:"close"})', 'close');
    W.PostMessage(Msg);
    Check(WaitBye(E, W, P), 'close message');
    W.WaitFor;
    W.Poll(E);
    Check(W.Status = jwsStopped, 'worker stopped');

    BadProbe := TWorkerProbe.Create;
    BadProbe.Engine := E;
    Bad := TJSWorker.Create('throw new Error("worker boom");', 'worker-bad');
    Bad.OnError := @BadProbe.OnError;
    Bad.Start;
    Check(WaitError(E, Bad, BadProbe), 'worker error event');
    Check(BadProbe.ErrorText <> '', 'worker error text');
    Bad.WaitFor;

    M := TJSWorkerManager.Create;
    MP := TMultiProbe.Create;
    for I := 0 to 2 do
    begin
      Stress[I] := M.Add('onmessage=function(e){postMessage(e.data*2)};',
        UnicodeString('worker-stress-') + UnicodeString(IntToStr(I)));
      Stress[I].OnMessage := @MP.OnMessage;
    end;
    M.StartAll;
    for I := 0 to 2 do
    begin
      StressMsg := E.NewNumber(21);
      Stress[I].PostMessage(StressMsg);
    end;
    // The manager exposes workers through Poll only; send through the list
    // returned by Add is covered by the loop above.
    for I := 1 to 5000 do
    begin
      M.Poll(E);
      if MP.Count >= 3 then
        Break;
      Sleep(1);
    end;
    Check(MP.Count = 3, 'manager multi-worker messages');
    M.TerminateAll;
    M.WaitForAll;
    M.Poll(E);
    Check(MP.Count = 3, 'manager messages stable after stop');
  finally
    M.Free;
    Bad.Free;
    W.Free;
    P.Free;
    BadProbe.Free;
    E.Free;
  end;
  WriteLn('workers ok');
end.
