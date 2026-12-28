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

    // Состояние Async-from-Sync обязано удерживать awaited value-Promise через
    // GC; иначе await значения sync-итератора в for-await теряется.
    // EN: Async-from-Sync state must retain the awaited value Promise through
    // GC; otherwise for-await over a sync iterator loses the awaited value.
    E.Evaluate('var afsResolve, afsResult; ' +
      'var afsSource = { [Symbol.iterator]: function(){ return this; }, ' +
      'next: (function(){ var done = false; ' +
      'return function(){ if (done) return {done:true, value:undefined}; ' +
      'done = true; return {done:false, ' +
      'value:new Promise(function(r){ afsResolve=r; })}; }; })() }; ' +
      'async function afsG(){ for await (var v of afsSource) afsResult = v.x; } ' +
      'afsG(); 1;', 'async-from-sync-suspend');
    E.Evaluate(
      'var afsJunk=[]; for (var afi=0; afi<3000; afi++){ afsJunk.push({k:afi}); } 1;',
      'async-from-sync-junk');
    E.CollectGarbage;
    E.Evaluate('afsResolve({x:42}); 1;', 'async-from-sync-resolve');
    V := E.Evaluate('afsResult;', 'async-from-sync-result');
    Check(V.IsNumber and (V.NumberValue = 42),
      'async-from-sync await state survived GC');
    E.Evaluate('afsResolve=null; afsSource=null; afsJunk=null; 1;',
      'async-from-sync-drop');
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

    // W5: истинная ephemeron-семантика WeakMap. Значение не должно жить
    // только потому, что жива коллекция; при живом ключе оно удерживается.
    // EN: W5: true WeakMap ephemeron semantics. A value must not survive just
    // because the collection is alive; it survives while its key is alive.
    E.Evaluate(
      'var w5WmDead = new WeakMap(); var w5WrDeadVal; ' +
      '(function(){ var k={}, v={}; w5WrDeadVal = new WeakRef(v); ' +
      'w5WmDead.set(k, v); })(); 1;', 'w5-ephemeron-dead');
    E.CollectGarbage;
    V := E.Evaluate('w5WrDeadVal.deref() === undefined;',
      'w5-ephemeron-dead-check');
    Check(V.ToBoolean, 'WeakMap value not retained without key');

    E.Evaluate(
      'var w5WmKeepKey={}, w5WmKeepVal={}; ' +
      'var w5WmKeep=new WeakMap([[w5WmKeepKey, w5WmKeepVal]]); ' +
      'var w5WrKeepVal=new WeakRef(w5WmKeepVal); w5WmKeepVal=null; 1;',
      'w5-ephemeron-live');
    E.CollectGarbage;
    V := E.Evaluate(
      'w5WmKeep.get(w5WmKeepKey) !== undefined && ' +
      'w5WrKeepVal.deref() === w5WmKeep.get(w5WmKeepKey);',
      'w5-ephemeron-live-check');
    Check(V.ToBoolean, 'WeakMap value retained while key alive');

    // Ephemeron chain: wm1(k1)->v1, v1.k2=k2, wm2(k2)->v2; k1 strongly held.
    E.Evaluate(
      'var w5ChK1={}, w5ChV1={}, w5ChK2={}, w5ChV2={}; ' +
      'var w5ChWm1=new WeakMap(), w5ChWm2=new WeakMap(); ' +
      'w5ChWm1.set(w5ChK1, w5ChV1); w5ChWm2.set(w5ChK2, w5ChV2); ' +
      'w5ChV1.k2=w5ChK2; var w5ChWr2=new WeakRef(w5ChV2); ' +
      'w5ChK2=null; w5ChV1=null; w5ChV2=null; 1;',
      'w5-ephemeron-chain');
    E.CollectGarbage;
    V := E.Evaluate(
      'var w5ChLeft=w5ChWm1.get(w5ChK1); ' +
      'w5ChLeft !== undefined && w5ChWm2.get(w5ChLeft.k2) !== undefined && ' +
      'w5ChWr2.deref() === w5ChWm2.get(w5ChLeft.k2);',
      'w5-ephemeron-chain-check');
    Check(V.ToBoolean, 'WeakMap ephemeron chain reaches fixpoint');

    // Key/value cycles without an external root must be collected together.
    E.Evaluate(
      'var w5CycWm=new WeakMap(); var w5CycWrV; ' +
      '(function(){ var k={}, v={}; k.v=v; v.k=k; ' +
      'w5CycWm.set(k, v); w5CycWrV=new WeakRef(v); })(); 1;',
      'w5-ephemeron-cycle-dead');
    E.CollectGarbage;
    V := E.Evaluate('w5CycWrV.deref() === undefined;',
      'w5-ephemeron-cycle-dead-check');
    Check(V.ToBoolean, 'WeakMap key/value cycle collected without root');

    // Mutual weak-map cycle through values: neither key is rooted.
    E.Evaluate(
      'var w5MutWmA=new WeakMap(), w5MutWmB=new WeakMap(); ' +
      'var w5MutWrA, w5MutWrB; ' +
      '(function(){ var ka={}, kb={}, va={b:kb}, vb={a:ka}; ' +
      'w5MutWmA.set(ka, va); w5MutWmB.set(kb, vb); ' +
      'w5MutWrA=new WeakRef(va); w5MutWrB=new WeakRef(vb); })(); 1;',
      'w5-ephemeron-mutual-dead');
    E.CollectGarbage;
    V := E.Evaluate(
      'w5MutWrA.deref() === undefined && w5MutWrB.deref() === undefined;',
      'w5-ephemeron-mutual-dead-check');
    Check(V.ToBoolean, 'mutual WeakMap value cycle collected without root');

    // Value->key cycle with a live key: the value is reachable only through
    // the live ephemeron.
    E.Evaluate(
      'var w5ValKey={}; var w5ValWm=new WeakMap(); var w5ValWr; ' +
      '(function(){ var v={k:w5ValKey}; w5ValWm.set(w5ValKey, v); ' +
      'w5ValWr=new WeakRef(v); })(); 1;', 'w5-ephemeron-value-key');
    E.CollectGarbage;
    V := E.Evaluate(
      'w5ValWr.deref() === w5ValWm.get(w5ValKey);',
      'w5-ephemeron-value-key-check');
    Check(V.ToBoolean, 'WeakMap value referencing live key survives');

    // WeakSet: membership does not retain an otherwise dead key.
    E.Evaluate(
      'var w5WsDead=new WeakSet(); var w5WsWr; ' +
      '(function(){ var k={}; w5WsDead.add(k); ' +
      'w5WsWr=new WeakRef(k); })(); 1;', 'w5-weakset-dead');
    E.CollectGarbage;
    V := E.Evaluate('w5WsWr.deref() === undefined;', 'w5-weakset-dead-check');
    Check(V.ToBoolean, 'WeakSet does not retain key');

    E.Evaluate(
      'var w5WsKey={}; var w5WsLive=new WeakSet([w5WsKey]); 1;',
      'w5-weakset-live');
    E.CollectGarbage;
    V := E.Evaluate('w5WsLive.has(w5WsKey);', 'w5-weakset-live-check');
    Check(V.ToBoolean, 'WeakSet retains live key membership');

    E.Evaluate(
      'var w5WsSym=new WeakSet(); var w5WsSymWr; ' +
      '(function(){ var s=Symbol("ws-weak"); w5WsSym.add(s); ' +
      'w5WsSymWr=new WeakRef(s); })(); 1;', 'w5-weakset-symbol-dead');
    E.CollectGarbage;
    V := E.Evaluate('w5WsSymWr.deref() === undefined;',
      'w5-weakset-symbol-dead-check');
    Check(V.ToBoolean, 'WeakSet symbol key collected when not otherwise live');

    // W5: незарегистрированные Symbol собираются, но символьный ключ свойства
    // живого объекта удерживает Symbol; WeakMap-значение следует за ключом.
    // EN: W5: unregistered Symbols are collected, but a symbol property key
    // of a live object retains the Symbol; a WeakMap value follows its key.
    E.Evaluate(
      'var w5WmSymDead=new WeakMap(); var w5WmSymWrKey, w5WmSymWrVal; ' +
      '(function(){ var s=Symbol("wm-weak"), v={tag:1}; ' +
      'w5WmSymDead.set(s, v); w5WmSymWrKey=new WeakRef(s); ' +
      'w5WmSymWrVal=new WeakRef(v); })(); 1;', 'w5-weakmap-symbol-dead');
    E.CollectGarbage;
    V := E.Evaluate(
      'w5WmSymWrKey.deref() === undefined && ' +
      'w5WmSymWrVal.deref() === undefined;',
      'w5-weakmap-symbol-dead-check');
    Check(V.ToBoolean, 'WeakMap symbol key/value collected without other refs');

    E.Evaluate(
      'var w5SymHolder={}; var w5SymWm=new WeakMap(); ' +
      '(function(){ var s=Symbol("held"); w5SymHolder[s]=7; ' +
      'w5SymWm.set(s, {tag:9}); })(); 1;', 'w5-weakmap-symbol-held');
    E.CollectGarbage;
    V := E.Evaluate(
      'var w5HeldSyms=Object.getOwnPropertySymbols(w5SymHolder); ' +
      'w5HeldSyms.length === 1 && w5SymHolder[w5HeldSyms[0]] === 7 && ' +
      'w5SymWm.get(w5HeldSyms[0]) !== undefined && ' +
      'w5SymWm.get(w5HeldSyms[0]).tag === 9;',
      'w5-weakmap-symbol-held-check');
    Check(V.ToBoolean, 'symbol property key keeps symbol and WeakMap value');

    E.Evaluate(
      'var w5SymObj={}; ' +
      '(function(){ var a=Symbol("dup"), b=Symbol("dup"); ' +
      'w5SymObj[a]=1; w5SymObj[b]=2; })(); 1;', 'w5-symbol-property-identity');
    E.CollectGarbage;
    V := E.Evaluate(
      'var w5Syms=Object.getOwnPropertySymbols(w5SymObj); ' +
      'var w5OwnKeys=Reflect.ownKeys(w5SymObj); ' +
      'w5Syms.length === 2 && w5Syms[0] !== w5Syms[1] && ' +
      'w5SymObj[w5Syms[0]] === 1 && w5SymObj[w5Syms[1]] === 2 && ' +
      'w5Syms[0].description === "dup" && w5Syms[1].description === "dup" && ' +
      'w5OwnKeys.length === 2 && w5OwnKeys[0] === w5Syms[0] && ' +
      'w5OwnKeys[1] === w5Syms[1];', 'w5-symbol-property-identity-check');
    Check(V.ToBoolean, 'symbol property keys preserve identity after GC');

    E.Evaluate(
      'var w5RegSym=Symbol.for("w5-reg"); var w5RegObj={}; ' +
      'w5RegObj[w5RegSym]=6; w5RegSym=null; 1;', 'w5-symbol-registry');
    E.CollectGarbage;
    V := E.Evaluate(
      'var w5RegBack=Symbol.for("w5-reg"); ' +
      'w5RegBack !== undefined && Symbol.keyFor(w5RegBack) === "w5-reg" && ' +
      'w5RegObj[w5RegBack] === 6 && ' +
      'Object.getOwnPropertySymbols(w5RegObj)[0] === w5RegBack;',
      'w5-symbol-registry-check');
    Check(V.ToBoolean, 'Symbol.for registry identity survives GC');

    E.Evaluate('var w5SymBox=Object(Symbol("boxed")); 1;',
      'w5-symbol-wrapper');
    E.CollectGarbage;
    V := E.Evaluate(
      'typeof w5SymBox.valueOf() === "symbol" && ' +
      'w5SymBox.valueOf().description === "boxed" && ' +
      'w5SymBox.description === "boxed";', 'w5-symbol-wrapper-check');
    Check(V.ToBoolean, 'Symbol wrapper retains its symbol value');

    // W5: WeakRef/FinalizationRegistry on symbols follow the symbol GC model.
    E.Evaluate(
      'var w5SymStrong=Symbol("strong-sym"); ' +
      'var w5WrSymStrong=new WeakRef(w5SymStrong); ' +
      'var w5WrSymWellKnown=new WeakRef(Symbol.hasInstance); ' +
      'var w5WrSymDead; ' +
      '(function(){ var s=Symbol("wr-dead-sym"); ' +
      'w5WrSymDead=new WeakRef(s); })(); 1;', 'w5-weakref-symbol');
    E.CollectGarbage;
    V := E.Evaluate(
      'w5WrSymDead.deref() === undefined && ' +
      'w5WrSymStrong.deref() === w5SymStrong && ' +
      'w5WrSymWellKnown.deref() === Symbol.hasInstance;',
      'w5-weakref-symbol-check');
    Check(V.ToBoolean, 'WeakRef symbol targets follow symbol GC');

    E.Evaluate(
      'var w5FinSymHit=0, w5FinSymArg=0; ' +
      'var w5FinRegSym=new FinalizationRegistry(function(v){ ' +
      'w5FinSymHit++; w5FinSymArg=v; }); ' +
      '(function(){ var s=Symbol("fin-sym"); ' +
      'w5FinRegSym.register(s, 321); })(); 1;', 'w5-finalize-symbol');
    E.CollectGarbage;
    V := E.Evaluate('w5FinSymHit + ":" + w5FinSymArg;',
      'w5-finalize-symbol-check');
    Check(V.ToString = '1:321', 'FinalizationRegistry collects symbol target');

    E.Evaluate(
      'var w5FinLiveSym=Symbol("live-sym"); var w5FinLiveHit=0; ' +
      'var w5FinRegLive=new FinalizationRegistry(function(v){ ' +
      'w5FinLiveHit=v; }); w5FinRegLive.register(w5FinLiveSym, 77); 1;',
      'w5-finalize-live-symbol');
    E.CollectGarbage;
    V := E.Evaluate('w5FinLiveHit;', 'w5-finalize-live-symbol-check');
    Check(V.NumberValue = 0, 'live symbol target is not finalized');
    E.Evaluate('w5FinLiveSym=null; 1;', 'w5-finalize-drop-symbol');
    E.CollectGarbage;
    V := E.Evaluate('w5FinLiveHit;', 'w5-finalize-drop-symbol-check');
    Check(V.NumberValue = 77, 'symbol target finalized after drop');

    E.Evaluate(
      'var w5FinTokSym=Symbol("tok-sym"); var w5FinTokTarget={}; ' +
      'var w5FinTokHit=0; var w5FinTokReg=new FinalizationRegistry(' +
      'function(v){ w5FinTokHit=v; }); ' +
      'w5FinTokReg.register(w5FinTokTarget, 55, w5FinTokSym); 1;',
      'w5-finalize-symbol-token');
    V := E.Evaluate('w5FinTokReg.unregister(w5FinTokSym);',
      'w5-finalize-symbol-token-unregister');
    Check(V.ToBoolean, 'FinalizationRegistry symbol unregister token');
    E.Evaluate('w5FinTokTarget=null; w5FinTokSym=null; 1;',
      'w5-finalize-symbol-token-drop');
    E.CollectGarbage;
    V := E.Evaluate('w5FinTokHit;', 'w5-finalize-symbol-token-check');
    Check(V.NumberValue = 0, 'unregistered symbol-token target not finalized');

    E.Evaluate(
      'var w5FinTokTarget2={}; var w5FinTokHit2=0; ' +
      'var w5FinTokReg2=new FinalizationRegistry(function(v){ ' +
      'w5FinTokHit2=v; }); ' +
      '(function(){ var tok=Symbol("tok2"); ' +
      'w5FinTokReg2.register(w5FinTokTarget2, 66, tok); })(); 1;',
      'w5-finalize-dead-token');
    E.CollectGarbage;
    V := E.Evaluate('w5FinTokHit2;', 'w5-finalize-dead-token-live-target');
    Check(V.NumberValue = 0, 'live target not finalized when token dies');
    E.Evaluate('w5FinTokTarget2=null; 1;', 'w5-finalize-dead-token-drop');
    E.CollectGarbage;
    V := E.Evaluate('w5FinTokHit2;', 'w5-finalize-dead-token-check');
    Check(V.NumberValue = 66, 'target finalized after dead token cleanup');

    // GC roots for collection/Intl/typed-array prototypes: deleting globals
    // must not make support-held prototypes collectable. Map.groupBy is
    // called after GC without any live Map constructor/instance.
    E.Evaluate(
      'var gcGroupBy = Map.groupBy; ' +
      'var gcNF = Intl.NumberFormat; var gcDT = Intl.DateTimeFormat; ' +
      'var gcCol = Intl.Collator; var gcPR = Intl.PluralRules; ' +
      'var gcSAB = SharedArrayBuffer; ' +
      'Map = undefined; Set = undefined; WeakMap = undefined; ' +
      'WeakSet = undefined; Intl = undefined; SharedArrayBuffer = undefined; ' +
      '1;', 'prototype-roots-drop');
    E.CollectGarbage;
    V := E.Evaluate(
      'var gcM = gcGroupBy([1,2,3,4], function(v){ return v % 2; }); ' +
      'gcM.get(1).length === 2 && gcM.get(0).length === 2 && ' +
      'typeof new gcNF("en-US").format(12) === "string" && ' +
      'typeof new gcDT("en-US").format(0) === "string" && ' +
      'typeof new gcCol("en-US").compare("a", "b") === "number" && ' +
      'typeof new gcPR("en-US").select(1) === "string" && ' +
      'new gcSAB(16).byteLength === 16;', 'prototype-roots-check');
    Check(V.ToBoolean, 'collection/Intl/SAB prototypes survive GC');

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
