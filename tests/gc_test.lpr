program gc_test;
{$mode objfpc
  EN: gc_test — GC, Protect/Unprotect, and prototype lifetime stress check.
  Purpose: public TJSEngine API, auto/manual collection, value protection,
  closure survival after prototype release, bound functions, suspended generator/async
  frames, deferred collection in native callback, WeakRef/FinalizationRegistry
  cleanup, and unknown token handling.
  Links: uses jsengine/jscore; run from tests/run_tests.sh.}{$H+}

{ gc_test — стресс-проверка GC, Protect/Unprotect и времени жизни прототипов. / GC stress tests.
  EN: Public TJSEngine API, automatic mark-sweep safe points, GCThreshold, object/function lifetime including prototype chains.
  Назначение: публичный API TJSEngine, авто/ручная сборка, защита значений,
  выживание замыканий после освобождения прототипа, bound-функции,
  приостановленные generator/async-кадры, отложенная сборка в нативном callback,
  WeakRef/FinalizationRegistry cleanup и обработка неизвестного токена.
  Связи: использует jsengine/jscore; запускается из tests/run_tests.sh.
  EN: Purpose: public TJSEngine API, auto/manual GC, protected values, closure survival
  EN: after proto release, bound functions, deferred GC in native callback, unknown token handling.
  EN: Links: uses jsengine/jscore; run from tests/run_tests.sh. }

uses
  SysUtils, jscore, jsengine;

type
  TGCProbe = class
  public
    Engine: TJSEngine;
    Deferred: Boolean;
    function Callback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GetterCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  end;

function TGCProbe.Callback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
begin
  Deferred := Engine.CollectGarbage = 0;
  if AArgs.Count > 0 then
    Result := AArgs.ValueAt(0)
  else
    Result := Engine.GetGlobal('undefined');
end;

function TGCProbe.GetterCallback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
begin
  Deferred := Engine.CollectGarbage = 0;
  Result := Engine.GetGlobal('answer');
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('gc failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E: TJSEngine;
  Probe: TGCProbe;
  V, Fn: TJSValue;
  Token, Token2: Int64;
  Before, I: Integer;
  BeforeCollections: Int64;
  UnknownRaised: Boolean;
begin
  E := TJSEngine.Create;
  Probe := nil;
  try
    E.GCAutoEnabled := True;
    E.GCThreshold := 300;

    V := E.Evaluate(
      'var s=0; for (var i=0;i<20000;i++){ var o={x:i}; s+=o.x; } s;',
      'auto');
    Check(V.IsNumber and (V.NumberValue = 199990000), 'auto loop result');
    Check(E.GCCollectionCount > 0, 'automatic collection happened');
    E.CollectGarbage;
    Check(E.GCLiveValueCount < 5000, 'live values bounded after loop');

    V := E.Evaluate(
      'for (var i=0;i<2000;i++){ var garbage={x:i}; } 1;', 'manual');
    E.CollectGarbage;
    Check(E.GCLastCollectedCount > 0, 'manual collection freed something');

    V := E.Evaluate('({x:42})', 'protect');
    Token := E.Protect(V);
    Check(E.GCProtectedCount = 1, 'protect count');
    E.Evaluate(
      'var junk=[]; for (var i=0;i<3000;i++){ junk.push({y:i}); } 1;', 'junk');
    Check(V.AsObject.Get('x').NumberValue = 42, 'protected value survived');
    E.Unprotect(Token);
    Check(E.GCProtectedCount = 0, 'unprotect count');
    E.CollectGarbage;

    V := E.Evaluate('({x:77})', 'nested-protect');
    Token := E.Protect(V);
    Token2 := E.Protect(V);
    Check(E.GCProtectedCount = 2, 'nested protect count');
    E.Unprotect(Token);
    E.CollectGarbage;
    Check(V.AsObject.Get('x').NumberValue = 77, 'one protection remains');
    E.Unprotect(Token2);
    E.CollectGarbage;
    Check(E.GCProtectedCount = 0, 'nested protections removed');

    UnknownRaised := False;
    try
      E.Unprotect(High(Int64));
    except
      on Ex: EArgumentException do
        UnknownRaised := True;
    end;
    Check(UnknownRaised, 'unknown protect token must raise');

    Fn := E.Evaluate('(function(){return 123;})', 'fn');
    E.SetGlobal('keepfn', Fn);
    E.Evaluate('1;', 'next-evaluate');
    E.CollectGarbage;
    V := E.Evaluate('keepfn();', 'call-closure');
    Check(V.IsNumber and (V.NumberValue = 123), 'closure survived proto release');

    E.Evaluate('function declared(){return 9;}', 'decl');
    E.Evaluate('1;', 'next-decl');
    E.CollectGarbage;
    V := E.Evaluate('declared();', 'call-decl');
    Check(V.IsNumber and (V.NumberValue = 9), 'global function survived');

    V := E.Evaluate(
      'var ef=eval("(function(){return 7;})"); ef();', 'eval-fn');
    Check(V.IsNumber and (V.NumberValue = 7), 'eval closure survived');
    V := E.Evaluate(
      'var cf=new Function("a","return a+1;"); cf(1);', 'fn-ctor');
    Check(V.IsNumber and (V.NumberValue = 2), 'Function constructor survived');

    V := E.Evaluate(
      'var b=(function(a){return this.x+a;}).bind({x:5},3); b();', 'bind');
    Check(V.IsNumber and (V.NumberValue = 8), 'bound function call');
    E.Evaluate(
      'for (var i=0;i<2000;i++){ var f=(function(z){return z;}).bind(null,i); } 1;',
      'bind-loop');
    E.CollectGarbage;
    Check(E.GCLiveValueCount < 10000, 'bound functions collectable');

    V := E.Evaluate(
      'for (var i=0;i<300;i++){ eval("var ev="+i); } ev;', 'eval-loop');
    Check(V.IsNumber and (V.NumberValue = 299), 'eval loop result');

    V := E.Evaluate(
      'var sum=0; for (var i=0;i<1000;i++){ try { throw {n:i}; } ' +
      'catch(e){ sum+=e.n; } } sum;', 'exceptions');
    Check(V.IsNumber and (V.NumberValue = 499500), 'exception values');

    V := E.Evaluate(
      'var o={a:1,b:2}; var s=0; for (var i=0;i<1000;i++){ with(o){ s+=a+b; } } s;',
      'with');
    Check(V.IsNumber and (V.NumberValue = 3000), 'with environments');

    Probe := TGCProbe.Create;
    Probe.Engine := E;
    Probe.Deferred := False;
    E.RegisterFunction('probe', @Probe.Callback);
    V := E.Evaluate(
      'var n=0; for (var i=0;i<1000;i++){ n=probe(n)+1; } n;', 'probe');
    Check(V.IsNumber and (V.NumberValue = 1000), 'native probe result');
    Check(Probe.Deferred, 'CollectGarbage deferred in native callback');

    E.Evaluate('var answer=42;', 'answer');
    E.RegisterFunction('getter', @Probe.GetterCallback);
    Probe.Deferred := False;
    V := E.Evaluate(
      'var go={}; Object.defineProperty(go,"x",{get:getter,configurable:true});' +
      'var gs=0; for(var i=0;i<100;i++){ gs+=go.x; } gs;', 'native-getter');
    Check(V.IsNumber and (V.NumberValue = 4200), 'native getter result');
    Check(Probe.Deferred, 'CollectGarbage deferred in native getter');

    E.Evaluate(
      'function mkarg(a){ return arguments; } var argHold; ' +
      'for (var i=0;i<2000;i++){ argHold=mkarg(i); } 1;', 'args-cycle');
    V := E.Evaluate('Object.prototype.toString.call(argHold);', 'args-check');
    Check(V.ToString = '[object Arguments]', 'arguments survives loop');
    E.Evaluate('argHold=null;', 'args-drop');
    E.CollectGarbage;
    Check(E.GCLiveValueCount < 10000, 'arguments env cycles collectable');

    E.GCAutoEnabled := False;
    E.GCThreshold := 10;
    BeforeCollections := E.GCCollectionCount;
    E.Evaluate(
      'for (var i=0;i<5000;i++){ var off={x:i}; } 1;', 'auto-off');
    Check(E.GCCollectionCount = BeforeCollections, 'auto GC disabled');
    E.GCAutoEnabled := True;
    E.CollectGarbage;

    // Приостановленный генератор удерживает кадр, локальные значения и
    // окружения; GC обязан трассировать их через объект-генератор.
    // EN: A suspended generator retains its frame, locals and environments;
    // GC must trace them through the generator object.
    E.Evaluate('var genKeep; ' +
      'function* genG(){ var o={x:42}; yield o; yield o.x; } ' +
      'genKeep=genG(); genKeep.next(); 1;', 'generator-suspend');
    E.Evaluate(
      'var genJunk=[]; for (var gi=0; gi<3000; gi++){ genJunk.push({z:gi}); } 1;',
      'generator-junk');
    E.CollectGarbage;
    V := E.Evaluate('var gr=genKeep.next(); gr.value;', 'generator-resume');
    Check(V.IsNumber and (V.NumberValue = 42), 'suspended frame survived GC');
    E.Evaluate('genKeep=null; genJunk=null;', 'generator-drop');
    E.CollectGarbage;
    Check(E.GCLastCollectedCount > 0, 'generator frame collected');

    // Приостановленная async-функция удерживает кадр и локальные значения
    // через реакции Promise; после resolve кадр возобновляется.
    // EN: A suspended async function retains its frame and locals through
    // Promise reactions; after resolve the frame resumes.
    E.Evaluate('var asyncResolve, asyncResult; ' +
      'async function asyncG(){ var o={x:42}; ' +
      'await new Promise(function(r){ asyncResolve=r; }); return o.x; } ' +
      'asyncG().then(function(v){ asyncResult=v; }); 1;', 'async-suspend');
    E.Evaluate(
      'var asyncJunk=[]; for (var ai=0; ai<3000; ai++){ asyncJunk.push({q:ai}); } 1;',
      'async-junk');
    E.CollectGarbage;
    E.Evaluate('asyncResolve(); 1;', 'async-resolve');
    V := E.Evaluate('asyncResult;', 'async-result');
    Check(V.IsNumber and (V.NumberValue = 42), 'async frame survived GC');
    E.Evaluate('asyncJunk=null;', 'async-drop');
    E.CollectGarbage;

    // Приостановленный async generator удерживает кадр через await-реакцию.
    // EN: A suspended async generator retains its frame through the await reaction.
    E.Evaluate('var agResolve, agResult; ' +
      'async function* ag(){ var o={x:42}; ' +
      'await new Promise(function(r){ agResolve=r; }); yield o.x; } ' +
      'ag().next().then(function(r){ agResult=r.value; }); 1;',
      'async-gen-suspend');
    E.Evaluate(
      'var agJunk=[]; for (var gi2=0; gi2<3000; gi2++){ agJunk.push({w:gi2}); } 1;',
      'async-gen-junk');
    E.CollectGarbage;
    E.Evaluate('agResolve(); 1;', 'async-gen-resolve');
    V := E.Evaluate('agResult;', 'async-gen-result');
    Check(V.IsNumber and (V.NumberValue = 42), 'async generator frame survived GC');
    E.Evaluate('agJunk=null;', 'async-gen-drop');
    E.CollectGarbage;

    // WeakMap не удерживает ключи: после потери внешних ссылок GC должен
    // удалить записи и освободить ключевые объекты.
    // EN: WeakMap does not retain keys: after external references are dropped
    // EN: GC must remove entries and free key objects.
    E.Evaluate('var weakMap = new WeakMap(); ' +
      'for (var wi=0; wi<1000; wi++){ weakMap.set({id:wi}, wi); } 1;',
      'weak-init');
    Before := E.GCLiveValueCount;
    E.CollectGarbage;
    Check(E.GCLiveValueCount < Before, 'weak keys collected');

    E.Evaluate('var weakSet = new WeakSet(); ' +
      'for (var wi=0; wi<1000; wi++){ weakSet.add({id:wi}); } 1;',
      'weakset-init');
    Before := E.GCLiveValueCount;
    E.CollectGarbage;
    Check(E.GCLiveValueCount < Before, 'weak set values collected');

    E.Evaluate('var weakSym = new WeakMap(); var weakSymKey = Symbol("k"); ' +
      'weakSym.set(weakSymKey, 42); var weakSymSet = new WeakSet(); ' +
      'weakSymSet.add(weakSymKey); 1;', 'weak-symbol-init');
    E.CollectGarbage;
    V := E.Evaluate('weakSym.get(weakSymKey) + (weakSymSet.has(weakSymKey) ? 1 : 0)',
      'weak-symbol-check');
    Check(V.IsNumber and (V.NumberValue = 43), 'symbol weak keys survive GC');

    // WeakRef не удерживает target; после сборки deref возвращает undefined.
    // EN: WeakRef does not retain its target; deref returns undefined after GC.
    E.Evaluate('var wrTarget={x:42}; var wr=new WeakRef(wrTarget); ' +
      'wrTarget=null; 1;', 'weakref-init');
    E.CollectGarbage;
    V := E.Evaluate('wr.deref() === undefined;', 'weakref-deref');
    Check(V.ToBoolean, 'WeakRef target collected');

    // FinalizationRegistry: cleanup callback выполняется на idle-границе после
    // sweep с heldValue; unregister удаляет ячейку до финализации.
    // EN: FinalizationRegistry cleanup runs at the idle boundary after sweep
    // with heldValue; unregister removes a cell before finalization.
    E.Evaluate('var finHit=0, finArg=0; ' +
      'var finReg=new FinalizationRegistry(function(v){ finHit++; finArg=v; }); ' +
      '(function(){ var t={x:1}; finReg.register(t, 99); })(); 1;',
      'finalization-init');
    E.CollectGarbage;
    V := E.Evaluate('finHit + ":" + finArg;', 'finalization-check');
    Check(V.ToString = '1:99', 'FinalizationRegistry cleanup callback');

    E.Evaluate('var finToken={}; var finTarget={}; ' +
      'finReg.register(finTarget, 7, finToken); finTarget=null; 1;',
      'finalization-unregister-init');
    V := E.Evaluate('finReg.unregister(finToken);',
      'finalization-unregister');
    Check(V.ToBoolean, 'FinalizationRegistry unregister');
    E.CollectGarbage;
    V := E.Evaluate('finHit;', 'finalization-unregister-check');
    Check(V.NumberValue = 1, 'unregistered target is not finalized');

    Before := E.GCLiveValueCount;
    for I := 1 to 20 do
      E.Evaluate('(function(){return 1;})', 'many-evaluate');
    E.CollectGarbage;
    Check(E.GCLiveValueCount < Before + 5000, 'repeated Evaluate does not grow');
  finally
    E.Free;
    if Probe <> nil then
      Probe.Free;
  end;
  WriteLn('gc ok');
end.
