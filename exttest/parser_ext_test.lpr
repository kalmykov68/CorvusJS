program parser_ext_test;
{$mode objfpc}{$H+}

{ parser_ext_test — точечные проверки ранних ошибок и границ парсера.
  Назначение: фиксирует исправленные дефекты jsparser (FInAllowed в
  +In-контекстах, lookahead get/set/using, async arrows, assignment targets,
  destructuring initializer, delete private, import binding, module early
  errors, предел вложенности, позиции case/default). Запускается из
  exttest/run_exttests.sh.
  EN: Targeted parser early-error/nesting regression checks. }

uses
  SysUtils, Classes, jsast, jsparser, jslexer;

procedure Fail(const AMessage: string);
begin
  WriteLn('FAIL: ', AMessage);
  Halt(1);
end;

procedure CheckValid(const ASource: string; AIsModule: Boolean = False);
var
  Parser: TJSParser;
  Prog: TJSProgram;
begin
  Parser := TJSParser.Create(UTF8Decode(ASource), 'exttest-valid',
    False, AIsModule);
  Prog := nil;
  try
    try
      Prog := Parser.Parse;
      Prog.Free;
    except
      on E: Exception do
        Fail('valid rejected: ' + ASource + ' [' + E.Message + ']');
    end;
  finally
    Parser.Free;
  end;
end;

procedure CheckInvalid(const ASource: string; AIsModule: Boolean = False);
var
  Parser: TJSParser;
  Prog: TJSProgram;
  Raised: Boolean;
begin
  Parser := TJSParser.Create(UTF8Decode(ASource), 'exttest-invalid',
    False, AIsModule);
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
    if not Raised then
      Fail('invalid accepted: ' + ASource);
  finally
    Parser.Free;
  end;
end;

procedure CheckSwitchPositions;
var
  Parser: TJSParser;
  Prog: TJSProgram;
  Sw: TJSSwitchStatement;
  C0, C1: TJSSwitchCase;
begin
  Parser := TJSParser.Create(
    'switch (x) {' + #10 + 'case 1: break;' + #10 + 'default: break;' + #10 + '}',
    'exttest-switch');
  Prog := nil;
  try
    Prog := Parser.Parse;
    try
      if (Prog.Body.Count <> 1) or
        (Prog.Body.NodeAt(0).Kind <> nkSwitch) then
        Fail('switch AST shape');
      Sw := TJSSwitchStatement(Prog.Body.NodeAt(0));
      if Sw.Cases.Count <> 2 then
        Fail('switch case count');
      C0 := TJSSwitchCase(Sw.Cases.NodeAt(0));
      C1 := TJSSwitchCase(Sw.Cases.NodeAt(1));
      if (C0.Line <> 2) or (C0.Column <> 1) then
        Fail('case line/column');
      if (C1.Line <> 3) or (C1.Column <> 1) then
        Fail('default line/column');
    finally
      Prog.Free;
    end;
  finally
    Parser.Free;
  end;
end;

begin
  // +In внутри call/new args, computed member, optional member и template.
  CheckValid('for (x = f("a" in o); ; ) ;');
  CheckValid('for (x = o["a" in p]; ; ) ;');
  CheckValid('for (x = o?.["a" in p]; ; ) ;');
  CheckValid('for (x = `${"a" in o}`; ; ) ;');
  CheckValid('for (x = t`${"a" in o}`; ; ) ;');
  CheckValid('for (x = new f("a" in o); ; ) ;');
  CheckValid('for (x = () => ("a" in o); false; ) ;');
  // CoverInitializedName и using-of lookahead.
  CheckValid('({get = 1} = obj);');
  CheckValid('({set = 1} = obj);');
  CheckValid('let {get = 1} = obj;');
  CheckValid('for (using of [1,2]) ;');
  CheckValid('for (using of of [0,1,2]) ;');
  CheckValid('for (using of = null;;) break;');
  CheckValid('async function f(){ for await (using of [1]) {} }');
  CheckValid('async function f(){ for (await using of of []) {} }');
  // Async arrows: strict-reserved имена в sloppy и escaped-форма.
  CheckValid('let f = async yield => 1;');
  CheckValid('let f = async let => 1;');
  CheckValid('let f = async static => 1;');
  CheckValid('let f = async implements => 1;');
  CheckValid('let f = async \u0079ield => 1;');
  // Валидные цели/объявления/private-вызовы не должны ломаться.
  CheckValid('class C { #m(){}; x(){ delete this.#m(); } }');
  CheckValid('for (var [a] = [1]; false; ) ;');
  CheckValid('for (var [a] of []) ;');
  CheckValid('var {x} = obj;');

  // Невалидные цели присваивания/update и destructuring без initializer.
  CheckInvalid('[a] += 1;');
  CheckInvalid('({}) += 1;');
  CheckInvalid('[a] ||= 1;');
  CheckInvalid('({}) &&= 1;');
  CheckInvalid('({})++;');
  CheckInvalid('var [a];');
  CheckInvalid('let {x};');
  CheckInvalid('for (var [a]; ; ) ;');
  CheckInvalid('for (let {x}; ; ) ;');
  // Async arrows: parenthesized/optional/строгие имена/await/enum.
  CheckInvalid('(async(x)) => x');
  CheckInvalid('(async)(x) => x');
  CheckInvalid('async?.(x) => x');
  CheckInvalid('"use strict"; async eval => 1');
  CheckInvalid('let f = async await => 1;');
  CheckInvalid('let f = async enum => 1;');
  CheckInvalid('function* g(){ let f = async yield => 1; }');
  CheckInvalid('"use strict"; let f = async yield => 1;');
  // delete private.
  CheckInvalid('delete this.#x;');
  CheckInvalid('class C { #x; m(){ delete this.#x; } }');
  // Module goal: await в arrow expression body и невалидный import binding.
  CheckInvalid('const f = () => await 1;', True);
  CheckInvalid('import {if} from "m";', True);
  CheckInvalid('import {default} from "m";', True);
  CheckInvalid('import {class} from "m";', True);
  CheckInvalid('import {a} from "m"; let a;', True);
  CheckInvalid('export var x; let x;', True);
  // Предел вложенности.
  CheckInvalid('(' + StringOfChar('(', 1500) + '1' + StringOfChar(')', 1500) + ')');
  CheckInvalid(StringOfChar('!', 1500) + '1');
  CheckInvalid('let ' + StringOfChar('[', 1500) + 'a' +
    StringOfChar(']', 1500) + ' = [];');

  CheckSwitchPositions;
  WriteLn('parser_ext_ok');
end.
