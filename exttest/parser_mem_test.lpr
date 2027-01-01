program parser_mem_test;
{$mode objfpc}{$H+}

{ parser_mem_test — проверка отсутствия утечек парсера на успешных и
  ошибочных разборах (собирается с -gh и проверяется по heaptrc).
  EN: Parser leak regression test; built with heaptrc (-gh). }

uses
  SysUtils, Classes, jsast, jsparser, jslexer;

procedure RunOne(const ASource: string; AExpectError, AIsModule: Boolean);
var
  Parser: TJSParser;
  Prog: TJSProgram;
  I: Integer;
  Raised: Boolean;
begin
  for I := 1 to 200 do
  begin
    Parser := TJSParser.Create(UTF8Decode(ASource), 'mem', False, AIsModule);
    Prog := nil;
    try
      Raised := False;
      try
        Prog := Parser.Parse;
        Prog.Free;
      except
        on E: EJSSyntaxError do
          Raised := True;
      end;
      if AExpectError and (not Raised) then
      begin
        WriteLn('FAIL: expected error for ', ASource);
        Halt(1);
      end;
      if (not AExpectError) and Raised then
      begin
        WriteLn('FAIL: unexpected error for ', ASource);
        Halt(1);
      end;
    finally
      Parser.Free;
    end;
  end;
end;

begin
  RunOne('var [a];', True, False);
  RunOne('function f(){ var [a]; }', True, False);
  RunOne('let {x};', True, False);
  RunOne('({get = 1} = obj);', False, False);
  RunOne('for (using of [1,2]) ;', False, False);
  RunOne('function f(a, b){ { let x = [a, b]; return f(a, b, {x: x}); } }',
    False, False);
  RunOne('let f = async yield => 1;', False, False);
  RunOne('class C { #x; m(){ return this.#x; } }', False, False);
  RunOne('for (x = f("a" in o, ["b" in p], `${"c" in q}`); false; ) ;',
    False, False);
  RunOne('import {a} from "m"; let a;', True, True);
  RunOne('const f = () => await 1;', True, True);
  RunOne('const f = async () => await 1;', False, True);
  RunOne('/[abc/v;', True, False);
  RunOne('/[^\q{ab}]/v;', True, False);
  WriteLn('parser_mem_ok');
end.
