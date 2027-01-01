program engine_mem_test;
{$mode objfpc}{$H+}

{ engine_mem_test — проверка отсутствия утечек на путях парсер→компилятор→
  lowering using, eval-деклараций и structured clone (собирается с -gh и
  проверяется по heaptrc).
  EN: Parser/compiler/using-lowering, eval-declaration, and structured-clone
  leak regression test. }

uses
  SysUtils, jscore, jsengine, jstypedarray, jsworker;

procedure RunOne(const ASource: string; AExpectError: Boolean);
var
  E: TJSEngine;
  I: Integer;
  Raised: Boolean;
begin
  for I := 1 to 20 do
  begin
    E := TJSEngine.Create;
    try
      Raised := False;
      try
        E.Evaluate(UTF8Decode(ASource), 'mem');
      except
        on Exception do
          Raised := True;
      end;
      if AExpectError and (not Raised) then
      begin
        WriteLn('FAIL: expected error: ', ASource);
        Halt(1);
      end;
      if (not AExpectError) and Raised then
      begin
        WriteLn('FAIL: unexpected error: ', ASource);
        Halt(1);
      end;
    finally
      E.Free;
    end;
  end;
end;

procedure CheckStructuredClone;
var
  E, E2: TJSEngine;
  G: TJSStructuredClone;
  V: TJSValue;
  Raised: Boolean;
begin
  E := TJSEngine.Create;
  E2 := TJSEngine.Create;
  try
    E.Evaluate(UTF8Decode(
      'var rab = new ArrayBuffer(8, {maxByteLength: 16});' +
      'var dv = new DataView(rab, 0);' +
      'var rab2 = new ArrayBuffer(8, {maxByteLength: 16});' +
      'var oobdv = new DataView(rab2, 4, 4);' +
      'var oobta = new Uint8Array(rab2, 4, 4);' +
      'rab2.resize(2); 0;'), 'clone-setup');
    Raised := False;
    try
      G := TJSStructuredClone.Create(E.GetGlobal('oobdv'), nil);
      G.Free;
    except
      on Ex: EJSThrow do
        Raised := Pos('DataView is out of bounds', Ex.Message) > 0;
    end;
    if not Raised then
    begin
      WriteLn('FAIL: out-of-bounds DataView clone');
      Halt(1);
    end;
    Raised := False;
    try
      G := TJSStructuredClone.Create(E.GetGlobal('oobta'), nil);
      G.Free;
    except
      on Ex: EJSThrow do
        Raised := Pos('typed array is out of bounds', Ex.Message) > 0;
    end;
    if not Raised then
    begin
      WriteLn('FAIL: out-of-bounds typed array clone');
      Halt(1);
    end;
    if not TJSDataView(E.GetGlobal('dv')).AutoLength then
    begin
      WriteLn('FAIL: source DataView is not auto-length');
      Halt(1);
    end;
    G := TJSStructuredClone.Create(E.GetGlobal('dv'), nil);
    try
      V := G.Instantiate(E2.Global.Heap);
      if not (V is TJSDataView) or not TJSDataView(V).AutoLength then
      begin
        WriteLn('FAIL: cloned DataView lost auto-length');
        Halt(1);
      end;
      E2.SetGlobal('dv2', V);
      if E2.Evaluate('dv2.buffer.resize(4); dv2.byteLength;',
        'clone-resize').ToNumber <> 4 then
      begin
        WriteLn('FAIL: cloned DataView does not track resize');
        Halt(1);
      end;
      // Повторная материализация графа должна строить значения в целевом
      // heap-е, а не переиспользовать кэш прошлого прохода.
      // EN: Re-materialization must build values in the target heap.
      V := G.Instantiate(E2.Global.Heap);
      if not (V is TJSDataView) or not TJSDataView(V).AutoLength then
      begin
        WriteLn('FAIL: re-materialized DataView is invalid');
        Halt(1);
      end;
    finally
      G.Free;
    end;
  finally
    E2.Free;
    E.Free;
  end;
end;

begin
  RunOne('try { eval("function NaN(){}"); } catch (e) {}', False);
  RunOne('eval("function NaN(){}");', True);
  RunOne('function f(){ using x = null; }', False);
  RunOne('function g(){ for (const x of []) { using y = null; } }', False);
  RunOne('function h(){ using a = null, b = null; }', False);
  RunOne('for (using of [1,2]) ;', False);
  RunOne('({get = 1} = obj);', True);
  RunOne('var [a];', True);
  RunOne('let f = async yield => 1;', False);
  RunOne('for (var k in {a:1}) { break; }', False);
  RunOne('var t=Object.assign({}, {a:1,b:2}); Object.keys(t).join(",");', False);
  RunOne('JSON.stringify({a:[1,2],b:{c:3}});', False);
  RunOne('var p=new Proxy({x:1},{ownKeys:function(){return ["x"];}}); Object.keys(p).join(",");', False);
  RunOne('/[abc/v;', True);
  RunOne('/[^\q{ab}]/v;', True);
  RunOne('new RegExp("[abc","v");', True);
  RunOne('new RegExp("[^\\q{ab}]","v");', True);
  RunOne('for (var i=0;i<100;i++){ var d=new Date(i); d.getTime(); }', False);
  RunOne('try { Date.prototype.getTime(); } catch(e) {}', False);
  RunOne('try { new Date(Symbol()); } catch(e) {}', False);
  RunOne('try { new Date(1,2,3,Symbol()); } catch(e) {}', False);
  RunOne('var a=[1,2,3]; a.map(function(x){ return Math.abs(-x); });', False);
  CheckStructuredClone;
  WriteLn('engine_mem_ok');
end.
