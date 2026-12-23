program sab_w5_test;
{$mode objfpc}{$H+}

{ sab_w5_test — W5 growable SharedArrayBuffer checks.
  Проверяет учёт grow в MemoryLimit (лимит до ReallocMem, откат при
  превышении без утечки счёта), один per-heap account на store при нескольких
  wrapper-ах (structured clone), учёт только фактической дельты при росте из
  другого wrapper-а, освобождение после последнего wrapper-а, сохранение
  backing store через refcount clone graph и безопасность конкурентного grow
  с typed-array access в worker-е.
  EN: W5 growable SharedArrayBuffer checks: MemoryLimit accounting for grow
  (limit before ReallocMem, rollback without leaked accounting), one per-heap
  account per store across multiple wrappers (structured clone), actual-delta
  charging when growing through another wrapper, release after the last
  wrapper, store lifetime through a clone graph refcount, and concurrent grow
  vs typed-array access with a worker. }

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, jscore, jsengine, jsworker;

type
  TGrowProbe = class
  public
    Ready: Boolean;
    Done: Boolean;
    FinalLen: Int64;
    ErrorText: UnicodeString;
    procedure OnMessage(AWorker: TJSWorker; const AData: TJSValue);
    procedure OnError(AWorker: TJSWorker; const AMessage: UnicodeString);
  end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('sab_w5 failed: ', AMessage);
    Halt(1);
  end;
end;

procedure TGrowProbe.OnMessage(AWorker: TJSWorker; const AData: TJSValue);
var
  Obj: TJSObject;
begin
  if not AData.IsObject then
    Exit;
  Obj := TJSObject(AData);
  case Obj.Get('type').ToString of
    'ready': Ready := True;
    'done':
      begin
        FinalLen := Trunc(Obj.Get('len').ToNumber);
        Done := True;
      end;
  end;
end;

procedure TGrowProbe.OnError(AWorker: TJSWorker;
  const AMessage: UnicodeString);
begin
  ErrorText := AMessage;
end;

var
  E: TJSEngine;
  W: TJSWorker;
  P: TGrowProbe;
  Before, AfterCreate, AfterGrow, BeforeFailed: Int64;
  AfterClone, AfterGrow2, AfterGrow3, AfterGrow4, AfterRelease: Int64;
  Fired, RangeRaised: Boolean;
  Msg, Cloned: TJSValue;
  Graph: TJSStructuredClone;
  Deadline: QWord;
begin
  E := TJSEngine.Create;
  try
    E.GCAutoEnabled := False;
    Before := E.MemoryUsed;
    E.Evaluate('var sab = new SharedArrayBuffer(1024, ' +
      '{maxByteLength: 65536}); var view = new Uint8Array(sab); 1;',
      'sab-w5-create');
    AfterCreate := E.MemoryUsed;
    Check(AfterCreate - Before >= 1024, 'initial shared memory accounted');

    E.Evaluate('sab.grow(4096); 1;', 'sab-w5-grow');
    AfterGrow := E.MemoryUsed;
    Check(AfterGrow - AfterCreate >= 3072, 'grown shared memory accounted');
    Check(E.Evaluate('sab.byteLength;', 'sab-w5-len').ToNumber = 4096,
      'grow changes byteLength');

    BeforeFailed := E.MemoryUsed;
    E.MemoryLimit := AfterGrow + 4096;
    Fired := False;
    try
      E.Evaluate('sab.grow(32768); 1;', 'sab-w5-limit');
    except
      on EJSMemoryLimitExceeded do
        Fired := True;
    end;
    Check(Fired, 'grow exceeding MemoryLimit raises');
    Check(E.Evaluate('sab.byteLength;', 'sab-w5-len-after-limit').ToNumber =
      4096, 'failed grow leaves byteLength unchanged');
    Check(E.MemoryUsed <= E.MemoryLimit, 'MemoryUsed stays within limit');
    Check(E.MemoryUsed - BeforeFailed < 4096,
      'failed grow rolls back accounting without leak');

    E.MemoryLimit := 0;
    RangeRaised := False;
    try
      E.Evaluate('sab.grow(2000); 1;', 'sab-w5-shrink');
    except
      on EJSThrow do
        RangeRaised := True;
    end;
    Check(RangeRaised, 'shrink raises RangeError');
    Check(E.Evaluate('sab.byteLength;', 'sab-w5-len-after-shrink').ToNumber =
      4096, 'failed shrink leaves byteLength unchanged');

    E.Evaluate('sab = null; view = null; 1;', 'sab-w5-release');
    E.CollectGarbage;
    Check(E.MemoryUsed < AfterGrow - 2048,
      'shared backing memory released on collection');
    E.GCAutoEnabled := True;
    Check(E.Evaluate('1 + 2;', 'sab-w5-usable').ToNumber = 3,
      'engine usable after limit exception');
  finally
    E.Free;
  end;

  // Один per-heap account на store: несколько wrapper-ов из structured
  // clone не удваивают MemoryUsed; рост через любой wrapper списывает только
  // фактическую дельту store и освобождается после последнего wrapper-а.
  // EN: One per-heap account per store: structured-clone wrappers do not
  // double-charge MemoryUsed; growth through any wrapper charges only the
  // actual store delta and is released after the last wrapper.
  E := TJSEngine.Create;
  try
    E.GCAutoEnabled := False;
    Before := E.MemoryUsed;
    E.Evaluate('var sab = new SharedArrayBuffer(4096, ' +
      '{maxByteLength: 65536}); 1;', 'sab-w5-dup-create');
    AfterCreate := E.MemoryUsed;
    Check(AfterCreate - Before >= 4096, 'dup: initial shared memory accounted');
    Graph := TJSStructuredClone.Create(E.GetGlobal('sab'));
    try
      Cloned := Graph.Instantiate(E.Global.Heap);
    finally
      Graph.Free;
    end;
    E.SetGlobal('sab2', Cloned);
    AfterClone := E.MemoryUsed;
    Check(AfterClone - AfterCreate < 4096,
      'duplicate shared wrapper is not double counted');

    E.Evaluate('sab.grow(8192); 1;', 'sab-w5-dup-grow1');
    AfterGrow2 := E.MemoryUsed;
    Check(AfterGrow2 - AfterClone >= 4096, 'dup: first grow delta accounted');
    Check(AfterGrow2 - AfterClone < 8192, 'dup: first grow not double counted');

    E.Evaluate('sab2.grow(12288); 1;', 'sab-w5-dup-grow2');
    AfterGrow3 := E.MemoryUsed;
    Check(AfterGrow3 - AfterGrow2 >= 4096,
      'dup: second wrapper grow delta accounted');
    Check(AfterGrow3 - AfterGrow2 < 8192,
      'dup: second wrapper grow uses actual delta');

    // Лимит ровно на фактическую дельту 12288->16384; рост из другого
    // wrapper-а не должен перекладывать уже учтённый store-байт.
    // EN: Limit exactly for the actual 12288->16384 delta; growing through
    // the other wrapper must not re-charge already accounted store bytes.
    E.MemoryLimit := AfterGrow3 + 8192;
    E.Evaluate('sab.grow(16384); 1;', 'sab-w5-dup-grow3');
    AfterGrow4 := E.MemoryUsed;
    Check(E.Evaluate('sab.byteLength;', 'sab-w5-dup-len').ToNumber = 16384,
      'dup: store grew to 16384');
    Check(AfterGrow4 - AfterGrow3 >= 4096,
      'dup: tight-limit growth charged actual delta');
    Check(AfterGrow4 - AfterGrow3 < 8192,
      'dup: tight-limit growth not over-charged');
    E.MemoryLimit := 0;

    E.Evaluate('sab2 = null; 1;', 'sab-w5-dup-release-one');
    E.CollectGarbage;
    Check(E.MemoryUsed - Before >= 8192,
      'account kept while another wrapper still owns store');

    E.Evaluate('sab = null; 1;', 'sab-w5-dup-release-all');
    E.CollectGarbage;
    Check(E.MemoryUsed - Before < 4096,
      'shared account released after last wrapper');
    Check(E.Evaluate('1 + 1;', 'sab-w5-dup-usable').ToNumber = 2,
      'dup: engine usable after release');
  finally
    E.Free;
  end;

  // Refcount lifetime: clone graph держит backing store после GC wrapper-а,
  // учёт heap-а освобождается, а новый wrapper снова заряжает store без
  // потери байтов.
  // EN: Refcount lifetime: a clone graph keeps the backing store alive after
  // wrapper GC; heap accounting is released, and a new wrapper recharges the
  // store while bytes remain intact.
  E := TJSEngine.Create;
  try
    E.GCAutoEnabled := False;
    Before := E.MemoryUsed;
    E.Evaluate('var sab = new SharedArrayBuffer(4096, ' +
      '{maxByteLength: 8192}); var v = new Uint8Array(sab); v[0] = 77; 1;',
      'sab-w5-ref-create');
    AfterCreate := E.MemoryUsed;
    Check(AfterCreate - Before >= 4096, 'ref: initial shared memory accounted');
    Graph := TJSStructuredClone.Create(E.GetGlobal('sab'));
    E.Evaluate('sab = null; v = null; 1;', 'sab-w5-ref-gc');
    E.CollectGarbage;
    Check(E.MemoryUsed < AfterCreate - 2048,
      'account released while clone graph holds backing store');
    AfterRelease := E.MemoryUsed;

    try
      Cloned := Graph.Instantiate(E.Global.Heap);
    finally
      Graph.Free;
    end;
    E.SetGlobal('sab2', Cloned);
    Check(E.MemoryUsed - AfterRelease >= 4096,
      'materialized wrapper recharges shared store');
    Check(E.Evaluate('new Uint8Array(sab2)[0];', 'sab-w5-ref-byte')
      .ToNumber = 77, 'store bytes survive through clone graph');
    E.MemoryLimit := E.MemoryUsed + 8192;
    E.Evaluate('sab2.grow(8192); 1;', 'sab-w5-ref-grow');
    E.MemoryLimit := 0;
    Check(E.Evaluate('sab2.byteLength;', 'sab-w5-ref-len').ToNumber = 8192,
      'materialized store can grow');
  finally
    E.Free;
  end;

  // Concurrent grow vs typed-array reads/writes across worker threads.
  E := TJSEngine.Create;
  P := TGrowProbe.Create;
  W := TJSWorker.Create(
    'var sab, u;' +
    'onmessage=function(e){' +
    ' if(e.data.type==="start"){' +
    '  sab=e.data.sab; u=new Uint8Array(sab);' +
    '  for(var i=0;i<2000;i++){' +
    '   var next=64+i*32;' +
    '   if(next>sab.byteLength && next<=sab.maxByteLength) sab.grow(next);' +
    '   if(u.length!==sab.byteLength) throw new Error("length mismatch");' +
    '   u[0]=i&255; var z=u[u.length-1];' +
    '  }' +
    '  postMessage({type:"done",len:u.length});' +
    '  close();' +
    ' }' +
    '};' +
    'postMessage({type:"ready"});', 'sab-grow-worker');
  W.OnMessage := @P.OnMessage;
  W.OnError := @P.OnError;
  try
    W.Start;
    Deadline := GetTickCount64 + 5000;
    while (GetTickCount64 < Deadline) and (not P.Ready) and
      (P.ErrorText = '') do
    begin
      W.Poll(E);
      Sleep(1);
    end;
    Check(P.Ready, 'worker ready');

    E.Evaluate('var sab = new SharedArrayBuffer(64, ' +
      '{maxByteLength: 131072}); var hostView = new Uint8Array(sab); 1;',
      'sab-w5-shared');
    Msg := E.Evaluate('({type:"start", sab:sab})', 'sab-w5-msg');
    W.PostMessage(Msg);

    // Host reads/writes an auto-length view while the worker grows the store.
    E.Evaluate('for(var j=0;j<100000;j++){' +
      ' hostView[j % hostView.length] = j & 255;' +
      ' var z = hostView[hostView.length - 1];' +
      '} 1;', 'sab-w5-host-stress');

    Deadline := GetTickCount64 + 5000;
    while (GetTickCount64 < Deadline) and (not P.Done) and
      (P.ErrorText = '') do
    begin
      W.Poll(E);
      Sleep(1);
    end;
    Check(P.ErrorText = '', 'worker grow/access error: ' + P.ErrorText);
    Check(P.Done, 'worker grow/access finished');
    Check(E.Evaluate('sab.byteLength;', 'sab-w5-final-len').ToNumber =
      P.FinalLen, 'host sees grown byteLength');
    Check(E.Evaluate('hostView.length;', 'sab-w5-final-view').ToNumber =
      P.FinalLen, 'auto-length view tracks grow');
  finally
    W.WaitFor;
    W.Poll(E);
    W.Free;
    P.Free;
    E.Free;
  end;
  WriteLn('sab_w5 ok');
end.
