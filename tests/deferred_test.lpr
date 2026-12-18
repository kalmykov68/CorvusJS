program deferred_test;
{$mode objfpc
  EN: deferred_test — deferred-call queue check (M13).
  Purpose: PostCall/PostMessage, timers, ClearDeferred, ProcessDeferred,
  GC roots of entries, callback errors, and non-reentrant pump guard.}{$H+}

{ deferred_test — проверка очереди отложенных вызовов (M13). / Deferred-call queue tests.
  EN: PostCall/PostMessage, timers, ClearDeferred, host-event integration, redelivery, nested-execution protection.
  Назначение: PostCall/PostMessage, timers, ClearDeferred, ProcessDeferred,
  GC-корни записей, ошибки callback-ов и запрет реентерабельного pump.
  EN: Purpose: covers PostCall/PostMessage, timers, ClearDeferred, ProcessDeferred,
  EN: GC roots for entries, callback errors and reentrant-pump protection. }

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes, jscore, jsengine;

type
  TPostThread = class(TThread)
  private
    FEngine: TJSEngine;
    FCallback: TJSValue;
    FThis: TJSValue;
  protected
    procedure Execute; override;
  public
    constructor Create(AEngine: TJSEngine; const ACallback,
      AThis: TJSValue);
  end;

  TProbe = class
  public
    Engine: TJSEngine;
    BusyRaised: Boolean;
    function ErrorCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function BusyCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  end;

constructor TPostThread.Create(AEngine: TJSEngine; const ACallback,
  AThis: TJSValue);
begin
  inherited Create(True);
  FEngine := AEngine;
  FCallback := ACallback;
  FThis := AThis;
  FreeOnTerminate := False;
end;

procedure TPostThread.Execute;
begin
  FEngine.PostCall(FCallback, FThis, nil);
end;

function TProbe.ErrorCallback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
begin
  raise EJSThrow.Create('deferred boom', nil, 0, 0);
end;

function TProbe.BusyCallback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
begin
  try
    Engine.ProcessDeferred;
  except
    on E: EInvalidOp do
      BusyRaised := True;
  end;
  Result := Engine.GetGlobal('undefined');
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('deferred failed: ', AMessage);
    Halt(1);
  end;
end;

procedure PostOne(E: TJSEngine; const AFn, AThis: TJSValue; const S: string);
var
  Args: TJSValueList;
begin
  Args := TJSValueList.Create;
  try
    Args.AddValue(E.NewString(UnicodeString(S)));
    E.PostCall(AFn, AThis, Args);
  finally
    Args.Free;
  end;
end;

var
  E: TJSEngine;
  Probe: TProbe;
  Fn, Undef, V: TJSValue;
  Args: TJSValueList;
  Token, Due, TokF, TokU: Int64;
  T: TPostThread;
begin
  E := TJSEngine.Create;
  Probe := TProbe.Create;
  Probe.Engine := E;
  Probe.BusyRaised := False;
  try
    E.Evaluate('var seq=""; function rec(x){ seq += x; }', 'deferred');
    Fn := E.GetGlobal('rec');
    Undef := E.GetGlobal('undefined');

    PostOne(E, Fn, Undef, 'a');
    Check(E.DeferredCount = 1, 'queue count');
    Check(E.ProcessDeferred = 1, 'processed one');
    Check(E.GetGlobal('seq').ToString = 'a', 'PostCall order');

    E.PostMessage(Fn, E.NewString('b'));
    E.ProcessDeferred;
    Check(E.GetGlobal('seq').ToString = 'ab', 'PostMessage');

    Args := TJSValueList.Create;
    try
      Args.AddValue(E.NewString('c'));
      Token := E.SetTimeout(Fn, 10, Args);
    finally
      Args.Free;
    end;
    Due := E.NextDeferredDueMs;
    Check((Due >= 0) and (E.ProcessDeferred(0, False, Due) = 1), 'timeout due');
    Check(E.GetGlobal('seq').ToString = 'abc', 'timeout fired');

    Args := TJSValueList.Create;
    try
      Args.AddValue(E.NewString('x'));
      Token := E.SetTimeout(Fn, 10, Args);
    finally
      Args.Free;
    end;
    Check(E.ClearDeferred(Token), 'clear timeout');
    Check(E.ProcessDeferred = 0, 'cleared timeout not fired');
    Check(E.GetGlobal('seq').ToString = 'abc', 'sequence unchanged');

    Args := TJSValueList.Create;
    try
      Args.AddValue(E.NewString('i'));
      Token := E.SetInterval(Fn, 1, Args);
    finally
      Args.Free;
    end;
    Due := E.NextDeferredDueMs;
    Check(E.ProcessDeferred(1, False, Due) = 1, 'interval first tick');
    Check(E.GetGlobal('seq').ToString = 'abci', 'interval fired');
    Check(E.ClearDeferred(Token), 'clear interval');
    Due := E.NextDeferredDueMs;
    Check((Due < 0) or (E.ProcessDeferred(0, False, Due + 1000) = 0),
      'interval cancelled');

    PostOne(E, Fn, Undef, 'g');
    E.CollectGarbage;
    Check(E.ProcessDeferred = 1, 'queued callback survives GC');
    Check(E.GetGlobal('seq').ToString = 'abcig', 'GC root sequence');

    E.Evaluate('var mseq=""; function defMicro(){ mseq += "d";' +
      ' queueMicrotask(function(){ mseq += "m"; }); }', 'micro-deferred');
    PostOne(E, E.GetGlobal('defMicro'), Undef, '');
    E.ProcessDeferred;
    Check(E.GetGlobal('mseq').ToString = 'dm',
      'microtasks drained after ProcessDeferred callback');

    E.RegisterFunction('deferredError', @Probe.ErrorCallback, nil);
    PostOne(E, E.GetGlobal('deferredError'), Undef, 'e');
    Check(E.ProcessDeferred = 1, 'error callback processed');
    Check(E.DeferredErrorCount = 1, 'error count');
    Check(E.LastError <> '', 'error captured');

    E.RegisterFunction('deferredBusy', @Probe.BusyCallback, nil);
    PostOne(E, E.GetGlobal('deferredBusy'), Undef, 'b');
    E.ProcessDeferred;
    Check(Probe.BusyRaised, 'reentrant ProcessDeferred rejected');

    E.Evaluate('seq = "";', 'reset');
    Check(E.ProcessDeferred = 0, 'empty queue');
    Check(E.NextDeferredDueMs = -1, 'no due timer');

    V := E.Evaluate('typeof setTimeout + ":" + typeof setInterval + ":" +' +
      'typeof clearTimeout + ":" + typeof clearInterval;', 'timer-types');
    Check(V.ToString = 'function:function:function:function',
      'global timer functions');
    E.Evaluate('var timerSeq=""; function timerCb(x){timerSeq+=x;}' +
      'var timerId=setTimeout(timerCb,10,"t");', 'timer-set');
    Due := E.NextDeferredDueMs;
    Check((Due >= 0) and (E.ProcessDeferred(0, False, Due) = 1),
      'js timeout due');
    Check(E.Evaluate('timerSeq;', 'timer-read').ToString = 't',
      'js timeout args');
    V := E.Evaluate('var intId=setInterval(timerCb,1,"i"); intId;',
      'timer-interval');
    Check(V.IsNumber, 'setInterval returns token');
    Due := E.NextDeferredDueMs;
    Check((Due >= 0) and (E.ProcessDeferred(1, False, Due) = 1),
      'js interval tick');
    Check(E.Evaluate('timerSeq;', 'timer-interval-read').ToString = 'ti',
      'js interval args');
    E.Evaluate('clearInterval(intId);', 'timer-clear');
    Due := E.NextDeferredDueMs;
    Check((Due < 0) or (E.ProcessDeferred(0, False, Due + 1000) = 0),
      'js interval cancelled');
    V := E.Evaluate('var timerBad=false; try { setTimeout(1,0); }' +
      ' catch(e) { timerBad=true; } timerBad;', 'timer-bad');
    Check(V.ToBoolean, 'timer callback must be function');

    E.Evaluate('seq = ""; function crossThread(){ seq += "T"; }',
      'cross-thread-def');
    Fn := E.GetGlobal('crossThread');
    Undef := E.GetGlobal('undefined');
    TokF := E.Protect(Fn);
    TokU := E.Protect(Undef);
    T := TPostThread.Create(E, Fn, Undef);
    try
      T.Start;
      T.WaitFor;
    finally
      T.Free;
    end;
    Check(E.DeferredCount = 1, 'cross-thread post queued');
    Check(E.ProcessDeferred = 1, 'cross-thread post processed');
    Check(E.GetGlobal('seq').ToString = 'T', 'cross-thread callback ran');
    E.Unprotect(TokF);
    E.Unprotect(TokU);
    WriteLn('deferred ok');
  finally
    E.Free;
    Probe.Free;
  end;
end.
