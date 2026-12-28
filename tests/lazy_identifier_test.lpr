program lazy_identifier_test;
{$mode objfpc}{$H+}

{ lazy_identifier_test — проверка OnResolveUnknownIdentifier. / Lazy identifier hook tests.
  Назначение: ленивое разрешение неизвестных идентификаторов (DOM/Pascal-объекты)
  через TJSEngine.OnResolveUnknownIdentifier: успешный результат материализуется
  в глобальном свойстве, отрицательный не кэшируется, typeof/запись/delete/
  dynamic scope/eval/Function/module/исключения/GC/изоляция движков.
  EN: Purpose: lazy resolution of unknown identifiers (DOM/Pascal objects)
  through TJSEngine.OnResolveUnknownIdentifier: success materializes a global
  property, negative results are not cached, typeof/writes/delete/dynamic
  scope/eval/Function/module/errors/GC/engine isolation. }

uses
  SysUtils, Classes, jscore, jsengine;

type
  TTestDoc = class
  public
    Title: string;
    Value: Integer;
  end;

  TTestAdapter = class
  public
    Engine: TJSEngine;
    function GetTitle(AObject: TObject): TJSValue;
    procedure SetTitle(AObject: TObject; const AValue: TJSValue);
    function GetValue(AObject: TObject): TJSValue;
    procedure SetValue(AObject: TObject; const AValue: TJSValue);
    function Add(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
  end;

  TTestResolver = class
  public
    Engine: TJSEngine;
    Adapter: TTestAdapter;
    DocObj: TTestDoc;
    CallCount: Integer;
    LastEngine: TJSEngine;
    LastName: UnicodeString;
    function Resolve(AEngine: TJSEngine; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
  end;

function TTestAdapter.GetTitle(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TTestDoc(AObject).Title));
end;

procedure TTestAdapter.SetTitle(AObject: TObject; const AValue: TJSValue);
begin
  TTestDoc(AObject).Title := AnsiString(AValue.ToString);
end;

function TTestAdapter.GetValue(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(TTestDoc(AObject).Value);
end;

procedure TTestAdapter.SetValue(AObject: TObject; const AValue: TJSValue);
begin
  TTestDoc(AObject).Value := Trunc(AValue.ToNumber);
end;

function TTestAdapter.Add(AObject: TObject; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
begin
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit(Engine.NewNumber(TTestDoc(AObject).Value));
  Result := Engine.NewNumber(TTestDoc(AObject).Value +
    AArgs.ValueAt(0).ToNumber);
end;

// Callback ленивого разрешения для теста: Doc/Doc* отдают wrapper объекта
// TTestDoc, LazyNum/LazyDyn/LazyDel/LazyInc — числа, UndefName — undefined,
// SelfMade сам создаёт глобальное свойство, ThrowingName бросает EJSThrow,
// остальные имена считаются не найденными.
// EN: Test lazy resolution callback: Doc/Doc* returns the TTestDoc wrapper,
// LazyNum/LazyDyn/LazyDel/LazyInc return numbers, UndefName returns undefined,
// SelfMade creates a global property itself, ThrowingName raises EJSThrow,
// all other names are treated as not found.
function TTestResolver.Resolve(AEngine: TJSEngine;
  const AName: UnicodeString; out AValue: TJSValue): Boolean;
var
  Wrapper: TJSObject;
begin
  AValue := nil;
  Result := False;
  Inc(CallCount);
  LastEngine := AEngine;
  LastName := AName;
  if AEngine <> Engine then
    Exit;

  if (AName = 'Doc') or (AName = 'EvalDoc') or (AName = 'ModuleDoc') or
    (AName = 'FunctionDoc') then
  begin
    // Новый wrapper на каждое разрешение: после delete старое свойство и
    // wrapper могут быть собраны GC, а доступ к устаревшему указателю недопустим.
    // EN: A fresh wrapper per resolution: after delete the old property/wrapper
    // may be collected, and touching a stale pointer is not allowed.
    Wrapper := AEngine.WrapObject(DocObj);
    AEngine.BindProperty(Wrapper, DocObj, 'title', @Adapter.GetTitle,
      @Adapter.SetTitle);
    AEngine.BindProperty(Wrapper, DocObj, 'value', @Adapter.GetValue,
      @Adapter.SetValue);
    AEngine.BindMethod(Wrapper, DocObj, 'add', @Adapter.Add, 1);
    AValue := Wrapper;
    Exit(True);
  end;

  if AName = 'LazyNum' then
  begin
    AValue := AEngine.NewNumber(10);
    Exit(True);
  end;
  if AName = 'LazyDyn' then
  begin
    AValue := AEngine.NewNumber(10);
    Exit(True);
  end;
  if AName = 'LazyDel' then
  begin
    AValue := AEngine.NewNumber(1);
    Exit(True);
  end;
  if AName = 'LazyInc' then
  begin
    AValue := AEngine.NewNumber(5);
    Exit(True);
  end;
  if AName = 'UndefName' then
  begin
    AValue := AEngine.UndefinedValue;
    Exit(True);
  end;
  if AName = 'SelfMade' then
  begin
    // Callback сам создаёт свойство: движок должен использовать его значение.
    // EN: Callback creates the property itself: the engine must keep it.
    AEngine.SetGlobal('SelfMade', AEngine.NewNumber(77));
    AValue := AEngine.NewNumber(1);
    Exit(True);
  end;
  if AName = 'ThrowingName' then
    raise EJSThrow.Create('ReferenceError: hook failure', nil, 0, 0);
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('lazy_identifier failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E, E2: TJSEngine;
  Adapter: TTestAdapter;
  Resolver: TTestResolver;
  DocObj: TTestDoc;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  E2 := nil;
  Adapter := TTestAdapter.Create;
  Adapter.Engine := E;
  Resolver := TTestResolver.Create;
  Resolver.Engine := E;
  Resolver.Adapter := Adapter;
  DocObj := TTestDoc.Create;
  DocObj.Title := 'initial';
  DocObj.Value := 10;
  Resolver.DocObj := DocObj;
  try
    // A. Базовый lazy lookup: один вызов хука, identity, дескриптор, метод.
    E.OnResolveUnknownIdentifier := @Resolver.Resolve;
    Resolver.CallCount := 0;
    V := E.Evaluate('var d1 = Doc; var d2 = Doc; d1 === d2;', 'A1');
    Check(V.ToBoolean, 'Doc identity');
    Check(Resolver.CallCount = 1, 'hook called once for repeated reads');
    Check(Resolver.LastEngine = E, 'callback receives engine context');
    Check(Resolver.LastName = 'Doc', 'callback receives identifier name');

    V := E.Evaluate('Doc.title', 'A2');
    Check(V.ToString = 'initial', 'Doc.title read via wrapper');
    Resolver.CallCount := 0;
    V := E.Evaluate('globalThis.Doc === Doc', 'A3');
    Check(V.ToBoolean, 'globalThis.Doc === Doc');
    Check(Resolver.CallCount = 0, 'materialized name does not call hook');

    V := E.Evaluate(
      '(function(){ var d = Object.getOwnPropertyDescriptor(globalThis, "Doc");' +
      ' return d.writable === true && d.enumerable === true &&' +
      ' d.configurable === true; })()', 'A4');
    Check(V.ToBoolean, 'global property writable/enumerable/configurable');

    V := E.Evaluate('Doc.add(5)', 'A5');
    Check(V.NumberValue = 15, 'bound method call on lazy wrapper');
    V := E.Evaluate('Doc.title = "hello"; Doc.title', 'A6');
    Check(V.ToString = 'hello', 'property setter on lazy wrapper');
    Check(DocObj.Title = 'hello', 'Pascal object updated');

    // B. Не найдено: ReferenceError, typeof undefined, отсутствие свойства.
    Resolver.CallCount := 0;
    V := E.Evaluate(
      '(function(){ try { Missing; return "no"; }' +
      ' catch (e) { return e.name; } })()', 'B1');
    Check(V.ToString = 'ReferenceError', 'Missing throws ReferenceError');
    Check(Resolver.CallCount = 1, 'Missing invokes hook');
    Check(Resolver.LastName = 'Missing', 'Missing hook name');
    Resolver.CallCount := 0;
    V := E.Evaluate('typeof Missing', 'B2');
    Check(V.ToString = 'undefined', 'typeof Missing is undefined');
    Check(Resolver.CallCount = 1, 'typeof invokes hook');
    V := E.Evaluate('"Missing" in globalThis', 'B3');
    Check(not V.ToBoolean, 'negative result is not materialized');

    // C. Приоритет существующих имён.
    Resolver.CallCount := 0;
    E.Evaluate('var x = 1;', 'C1');
    V := E.Evaluate('x', 'C2');
    Check(V.NumberValue = 1, 'global var read');
    E.SetGlobal('undefProp', E.UndefinedValue);
    V := E.Evaluate('typeof undefProp', 'C3');
    Check(V.ToString = 'undefined', 'global property with undefined value');
    Check(Resolver.CallCount = 0, 'found names do not invoke hook');

    Resolver.CallCount := 0;
    V := E.Evaluate(
      '(function(Doc){ let local = 2; return typeof Doc + ":" + local; })' +
      '({tag: 1})', 'C4');
    Check(V.ToString = 'object:2', 'parameter and let shadow hook');
    Check(Resolver.CallCount = 0, 'parameter/let do not invoke hook');

    Resolver.CallCount := 0;
    V := E.Evaluate(
      'var withRes = ""; with ({ x: 42 }) { withRes = String(x); } withRes;',
      'C5');
    Check(V.ToString = '42', 'with resolves property');
    Check(Resolver.CallCount = 0, 'with does not invoke hook');

    Resolver.CallCount := 0;
    V := E.Evaluate(
      '(function(){ var r; { try { tdz; } catch (e) { r = e.name; }' +
      ' let tdz = 1; } return r; })()', 'C6');
    Check(V.ToString = 'ReferenceError', 'TDZ ReferenceError');
    Check(Resolver.CallCount = 0, 'TDZ does not invoke hook');

    Resolver.CallCount := 0;
    V := E.Evaluate('typeof globalThis.Missing', 'C7');
    Check(V.ToString = 'undefined', 'globalThis.Missing undefined');
    Check(Resolver.CallCount = 0, 'globalThis property access no hook');

    Resolver.CallCount := 0;
    V := E.Evaluate(
      '(function(){ let Missing = 5; return Missing; })()', 'C8');
    Check(V.NumberValue = 5, 'local Missing shadows hook');
    Check(Resolver.CallCount = 0, 'local Missing no hook');

    // D. Материализация и запись.
    Resolver.CallCount := 0;
    V := E.Evaluate('Doc.value = 5; Doc.value', 'D1');
    Check(V.NumberValue = 5, 'wrapper property write');
    Check(DocObj.Value = 5, 'Pascal value updated');
    Check(Resolver.CallCount = 0, 'materialized write no hook');

    Resolver.CallCount := 0;
    V := E.Evaluate('LazyNum += 5; LazyNum', 'D2');
    Check(V.NumberValue = 15, 'compound assignment on lazy number');
    Check(Resolver.CallCount = 1, 'compound read invokes hook once');

    V := E.Evaluate('++LazyNum; LazyNum++', 'D3');
    Check(V.NumberValue = 16, 'post increment returns old value');
    V := E.Evaluate('LazyNum', 'D4');
    Check(V.NumberValue = 17, 'increment result stored');
    Check(Resolver.CallCount = 1, 'materialized number no further hook');

    Resolver.CallCount := 0;
    V := E.Evaluate(
      'eval(''"use strict"; LazyDyn += 2; LazyDyn'')', 'D5');
    Check(V.NumberValue = 12, 'strict eval compound assignment');
    Check(Resolver.CallCount = 1, 'dynamic scope invokes hook once');

    Resolver.CallCount := 0;
    V := E.Evaluate('eval("PureNew = 7; PureNew")', 'D6');
    Check(V.NumberValue = 7, 'non-strict assignment creates global');
    Check(Resolver.CallCount = 0, 'plain assignment does not invoke hook');

    Resolver.CallCount := 0;
    V := E.Evaluate(
      '(function(){ try { eval(''"use strict"; StrictNew = 7;''); return "no"; }' +
      ' catch (e) { return e.name; } })()', 'D7');
    Check(V.ToString = 'ReferenceError', 'strict plain assignment throws');
    Check(Resolver.CallCount = 0, 'strict plain assignment no hook');

    Resolver.CallCount := 0;
    V := E.Evaluate('LazyDel; LazyDel', 'D8');
    Check(V.NumberValue = 1, 'LazyDel read');
    Check(Resolver.CallCount = 1, 'LazyDel resolved once');
    V := E.Evaluate('delete LazyDel', 'D9');
    Check(V.ToBoolean, 'delete materialized lazy property');
    V := E.Evaluate('typeof LazyDel', 'D10');
    Check(V.ToString = 'number', 'typeof after delete re-resolves');
    Check(Resolver.CallCount = 2, 'delete allows re-resolution');

    Resolver.CallCount := 0;
    V := E.Evaluate('UndefName', 'D11');
    Check(V.IsUndefined, 'True with UndefinedValue gives undefined');
    Check(Resolver.CallCount = 1, 'UndefName invokes hook');
    V := E.Evaluate('"UndefName" in globalThis', 'D12');
    Check(V.ToBoolean, 'UndefName materialized as undefined property');

    Resolver.CallCount := 0;
    V := E.Evaluate('SelfMade', 'D13');
    Check(V.NumberValue = 77, 'callback-created global property is kept');
    Check(Resolver.CallCount = 1, 'SelfMade invokes hook');

    V := E.Evaluate('LazyInc', 'D14');
    Check(V.NumberValue = 5, 'LazyInc initial value');
    V := E.Evaluate('++LazyInc; LazyInc', 'D15');
    Check(V.NumberValue = 6, 'prefix/name increment writes global property');
    V := E.Evaluate('LazyNum = 99; LazyNum', 'D16');
    Check(V.NumberValue = 99, 'plain write to materialized property');

    // E. Исключения из callback-а и сброс флага реентрантности.
    Resolver.CallCount := 0;
    V := E.Evaluate(
      '(function(){ try { ThrowingName; return "no"; }' +
      ' catch (e) { return e.message; } })()', 'E1');
    Check(Pos('hook failure', V.ToString) > 0, 'EJSThrow propagates to JS');
    Check(Resolver.CallCount = 1, 'ThrowingName invokes hook');
    V := E.Evaluate('"ThrowingName" in globalThis', 'E2');
    Check(not V.ToBoolean, 'exception does not materialize property');
    Resolver.CallCount := 0;
    V := E.Evaluate('typeof Missing', 'E3');
    Check(V.ToString = 'undefined', 'hook works after exception');
    Check(Resolver.CallCount = 1, 'reentrancy flag reset after exception');

    // F. GC и изоляция движков.
    V := E.Evaluate('Doc.title', 'F1');
    Check(V.ToString = 'hello', 'Doc before GC');
    Check(E.HasLiveWrapperForObject(DocObj), 'live wrapper after resolution');
    E.CollectGarbage;
    Check(E.HasLiveWrapperForObject(DocObj),
      'wrapper survives GC via global property');
    V := E.Evaluate('Doc.title', 'F2');
    Check(V.ToString = 'hello', 'Doc works after GC');

    E2 := TJSEngine.Create;
    V := E2.Evaluate(
      '(function(){ try { Doc; return "no"; }' +
      ' catch (e) { return e.name; } })()', 'F3');
    Check(V.ToString = 'ReferenceError', 'second engine has no hook');
    E2.Free;
    E2 := nil;

    // G. eval, Function и module (strict) разрешают ленивые имена.
    Resolver.CallCount := 0;
    V := E.Evaluate('eval("EvalDoc.title")', 'G1');
    Check(V.ToString = 'hello', 'eval resolves lazy identifier');
    Check(Resolver.CallCount = 1, 'eval invokes hook');

    Resolver.CallCount := 0;
    V := E.Evaluate('(new Function("return FunctionDoc.title;"))()', 'G2');
    Check(V.ToString = 'hello', 'Function constructor resolves lazy identifier');
    Check(Resolver.CallCount = 1, 'Function constructor invokes hook');

    Resolver.CallCount := 0;
    V := E.EvaluateModule(
      'globalThis.__lazyMod = ModuleDoc.title;' +
      'try { MissingModule; globalThis.__lazyModErr = "no"; }' +
      'catch (e) { globalThis.__lazyModErr = e.name; }' +
      'export const ok = 1;', 'lazy_mod.js');
    Check(V.IsObject, 'EvaluateModule returns Promise');
    E.ProcessDeferred;
    Check(E.GetGlobal('__lazyMod').ToString = 'hello',
      'module resolves lazy identifier');
    Check(E.GetGlobal('__lazyModErr').ToString = 'ReferenceError',
      'module missing identifier throws ReferenceError');
    Check(Resolver.CallCount = 2, 'module invokes hook for read/not-found');

    E.OnResolveUnknownIdentifier := nil;
    E.Free;
    E := nil;
    Resolver.Free;
    Resolver := nil;
    Adapter.Free;
    Adapter := nil;
    DocObj.Free;
    DocObj := nil;
    WriteLn('lazy_identifier ok');
  finally
    if E2 <> nil then
      E2.Free;
    if E <> nil then
      E.Free;
    if Resolver <> nil then
      Resolver.Free;
    if Adapter <> nil then
      Adapter.Free;
    if DocObj <> nil then
      DocObj.Free;
  end;
end.
