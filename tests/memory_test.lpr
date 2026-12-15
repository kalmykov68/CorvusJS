program memory_test;
{$mode objfpc
  EN: memory_test — JS-heap limit check.
  Purpose: public TJSEngine, MemoryLimit/MemoryUsed/PeakMemory and
  EJSMemoryLimitExceeded; after exception engine must remain usable.
  Links: jsengine/jscore; run from tests/run_tests.sh.}{$H+}

{ memory_test — проверка лимита JS-heap. / JS-heap limit tests.
  EN: TJSEngine MemoryLimit/MemoryUsed/PeakMemory and predictable EJSMemoryLimitExceeded at safe loop boundary.
  Назначение: публичный TJSEngine, MemoryLimit/MemoryUsed/PeakMemory и
  EJSMemoryLimitExceeded; после исключения движок должен оставаться рабочим.
  Связи: jsengine/jscore; запускается из tests/run_tests.sh.
  EN: Purpose: TJSEngine MemoryLimit/MemoryUsed/PeakMemory and EJSMemoryLimitExceeded;
  EN: engine must remain usable after the exception.
  EN: Links: jsengine/jscore; run from tests/run_tests.sh. }

uses
  SysUtils, jscore, jsengine;

var
  E: TJSEngine;
  Failed: Boolean;
  Fired: Boolean;
  Limit: Int64;
begin
  Failed := False;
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
  finally
    E.Free;
  end;
  if Failed then
    Halt(1);
end.
