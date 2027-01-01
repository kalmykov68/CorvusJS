program engine_mem_test;
{$mode objfpc}{$H+}

{ engine_mem_test — проверка отсутствия утечек на путях парсер→компилятор→
  lowering using (собирается с -gh и проверяется по heaptrc).
  EN: Parser/compiler/using-lowering leak regression test. }

uses
  SysUtils, jscore, jsengine;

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

begin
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
  WriteLn('engine_mem_ok');
end.
