program memory_test;
{$mode objfpc
  EN: memory_test — JS-heap limit check.
  Purpose: public TJSEngine, MemoryLimit/MemoryUsed/PeakMemory and
  EJSMemoryLimitExceeded; after exception engine must remain usable; also
  checks MemoryLimit with deferred callbacks and a worker engine.
  Links: jsengine/jscore/jsworker; run from tests/run_tests.sh.}{$H+}

{ memory_test — проверка лимита JS-heap. / JS-heap limit tests.
  EN: TJSEngine MemoryLimit/MemoryUsed/PeakMemory and predictable EJSMemoryLimitExceeded at safe loop boundary.
  Назначение: публичный TJSEngine, MemoryLimit/MemoryUsed/PeakMemory и
  EJSMemoryLimitExceeded; после исключения движок должен оставаться рабочим;
  проверяются также deferred-callbacks и worker с собственным лимитом.
  Связи: jsengine/jscore/jsworker; запускается из tests/run_tests.sh.
  EN: Purpose: TJSEngine MemoryLimit/MemoryUsed/PeakMemory and EJSMemoryLimitExceeded;
  EN: engine must remain usable after the exception.
  EN: Links: jsengine/jscore; run from tests/run_tests.sh. }

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, jscore, jsengine, jsworker;

type
  TMemoryWorkerProbe = class
  public
    ErrorText: UnicodeString;
    procedure OnError(AWorker: TJSWorker; const AMessage: UnicodeString);
  end;

procedure TMemoryWorkerProbe.OnError(AWorker: TJSWorker;
  const AMessage: UnicodeString);
begin
  ErrorText := AMessage;
end;

var
  E: TJSEngine;
  W: TJSWorker;
  WP: TMemoryWorkerProbe;
  Failed: Boolean;
  Fired: Boolean;
  Limit: Int64;
  Deadline: QWord;
begin
  Failed := False;
  W := nil;
  WP := nil;
  E := TJSEngine.Create;
  try
    E.GCAutoEnabled := False;
    Limit := E.MemoryUsed + 256 * 1024;
    E.MemoryLimit := Limit;
    Fired := False;
    try
      E.Evaluate(
        'var a=[]; for (var i=0;i<100000;i++){' +
        ' a.push("mem-test-string-" + i + "-xxxxxxxxxxxxxxxxxxxxxxxx"); } 1;',
        'memory-limit');
    except
      on EJSMemoryLimitExceeded do
        Fired := True;
    end;
    if not Fired then
    begin
      WriteLn('FAIL: memory limit did not fire');
      Failed := True;
    end
    else
      WriteLn('memory limit ok');

    if E.MemoryUsed > E.MemoryLimit then
    begin
      WriteLn('FAIL: MemoryUsed > MemoryLimit');
      Failed := True;
    end;

    E.MemoryLimit := 0;
    E.GCAutoEnabled := True;
    E.CollectGarbage;
    if E.Evaluate('1 + 2', 'memory-after').ToNumber <> 3 then
    begin
      WriteLn('FAIL: engine not usable after memory exception');
      Failed := True;
    end;
    if E.PeakMemory <= 0 then
    begin
      WriteLn('FAIL: PeakMemory was not tracked');
      Failed := True;
    end;

    // Deferred callback under MemoryLimit: ProcessDeferred records callback
    // errors instead of propagating, but the limit must still fire and the
    // engine must recover after raising it.
    E.Evaluate(
      'function memDeferred(){ var a=[]; for (var i=0;i<100000;i++){' +
      ' a.push("deferred-mem-string-" + i + "-xxxxxxxxxxxxxxxxxxxx"); } }',
      'memory-deferred-def');
    E.GCAutoEnabled := False;
    Limit := E.MemoryUsed + 256 * 1024;
    E.MemoryLimit := Limit;
    E.PostCall(E.GetGlobal('memDeferred'), E.Global, nil);
    E.ProcessDeferred(0, False, -1);
    if (E.DeferredErrorCount = 0) or (E.LastError = '') then
    begin
      WriteLn('FAIL: deferred memory limit did not fire');
      Failed := True;
    end
    else
      WriteLn('deferred memory limit ok');

    E.MemoryLimit := 0;
    E.GCAutoEnabled := True;
    E.CollectGarbage;
    if E.Evaluate('1 + 2', 'memory-deferred-after').ToNumber <> 3 then
    begin
      WriteLn('FAIL: engine not usable after deferred memory exception');
      Failed := True;
    end;

    // Worker has its own engine and MemoryLimit; exceeding it must terminate
    // the worker with an error event rather than corrupt the host engine.
    WP := TMemoryWorkerProbe.Create;
    W := TJSWorker.Create(
      'var a=[]; for (var i=0;i<100000;i++){' +
      ' a.push("worker-mem-string-" + i + "-xxxxxxxxxxxxxxxxxxxxxxxx"); }' +
      ' postMessage("done");', 'memory-worker');
    W.MemoryLimit := 512 * 1024;
    W.OnError := @WP.OnError;
    W.Start;
    Deadline := GetTickCount64 + 5000;
    while (GetTickCount64 < Deadline) and (WP.ErrorText = '') and
      (W.Status <> jwsFailed) do
    begin
      W.Poll(E);
      Sleep(1);
    end;
    W.WaitFor;
    W.Poll(E);
    if (WP.ErrorText = '') and (W.LastError = '') then
    begin
      WriteLn('FAIL: worker memory limit did not fire');
      Failed := True;
    end
    else
      WriteLn('worker memory limit ok');
    if E.Evaluate('1 + 2', 'memory-worker-after').ToNumber <> 3 then
    begin
      WriteLn('FAIL: host engine not usable after worker memory error');
      Failed := True;
    end;
  finally
    W.Free;
    WP.Free;
    E.Free;
  end;
  if Failed then
    Halt(1);
end.
