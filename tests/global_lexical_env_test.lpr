program global_lexical_env_test;
{$mode objfpc}{$H+}

{ global_lexical_env_test — R-07/global-lexical-env.
  Проверяет, что top-level let/const/class/function/Symbol bindings Script-goal
  переживают последовательные Evaluate/ExecuteFile в одном TJSEngine, не
  становятся свойствами globalThis, корректно взаимодействуют с eval и
  изолированы между экземплярами TJSEngine.
  EN: Verifies that Script-goal top-level let/const/class/function/Symbol
  bindings persist across consecutive Evaluate/ExecuteFile calls in one
  TJSEngine, are not globalThis properties, interact correctly with eval, and
  stay isolated between TJSEngine instances. }

uses
  SysUtils, jscore, jsengine;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('global lexical failed: ', AMessage);
    Halt(1);
  end;
end;

function EvalStr(E: TJSEngine; const Src: UnicodeString): UnicodeString;
var
  V: TJSValue;
begin
  V := E.Evaluate(Src, 'global-lexical-test');
  if V = nil then
    Result := ''
  else
    Result := V.ToString;
end;

function EvalThrows(E: TJSEngine; const Src: UnicodeString): Boolean;
begin
  try
    E.Evaluate(Src, 'global-lexical-error-test');
    Result := False;
  except
    on EJSThrow do
      Result := True;
  end;
end;

var
  E1, E2: TJSEngine;
begin
  E1 := TJSEngine.Create;
  E2 := TJSEngine.Create;
  try
    E1.Evaluate(
      'const cx = 7; let ly = 3; class Cx { v(){return 4;} } ' +
      'const sx = Symbol("sx"); function fx(){ return cx + ly; } ' +
      'var vx = 1;', 'script-1');
    Check(EvalStr(E1, 'cx + ":" + ly + ":" + fx() + ":" + new Cx().v()') =
      '7:3:10:4', 'next script sees const/let/class/function');
    Check(EvalStr(E1, 'sx === sx && sx.description') = 'sx',
      'symbol binding persists');
    Check(EvalStr(E1, 'typeof globalThis.cx + ":" + typeof globalThis.ly + ":" + ' +
      'typeof globalThis.Cx + ":" + typeof globalThis.fx') =
      'undefined:undefined:undefined:function',
      'lexical bindings not global object props; function/var remain global');
    Check(EvalStr(E1, 'ly = 9; ly') = '9', 'let reassignment persists');
    Check(EvalThrows(E1, 'cx = 8;'), 'const assignment throws');
    Check(EvalStr(E1, 'cx') = '7', 'const value unchanged after failed assign');
    Check(EvalThrows(E1, 'const cx = 9;'), 'redeclaration throws SyntaxError');
    Check(EvalStr(E1, 'ly') = '9', 'value after failed redeclaration');
    Check(EvalStr(E1, '(function(){ return eval("cx + ly"); })()') = '16',
      'direct eval sees global lexical');
    Check(EvalStr(E1, '(function(){ eval("var ly = 5"); return ly; })()') =
      '5', 'local eval var can shadow global lexical inside function');
    Check(EvalStr(E1, 'ly') = '9', 'local eval var did not change global lexical');
    Check(EvalThrows(E1, 'eval("var cx = 1");'),
      'global direct eval var conflicts with lexical');
    Check(EvalThrows(E1, '(0,eval)("var cx = 1");'),
      'global indirect eval var conflicts with lexical');
    Check(EvalStr(E1, 'eval("let scopedEval = 1; scopedEval")') = '1',
      'eval lexical works inside eval');
    Check(EvalStr(E1, 'typeof scopedEval') = 'undefined',
      'eval lexical does not leak to global');

    Check(EvalStr(E2, 'typeof cx') = 'undefined',
      'second engine does not see first engine global lexical');
    E2.Evaluate('const cx = 42;', 'script-2');
    Check(EvalStr(E2, 'cx') = '42', 'second engine has own global lexical');
    Check(EvalStr(E1, 'cx') = '7', 'first engine lexical unchanged');
  finally
    E1.Free;
    E2.Free;
  end;
  WriteLn('global lexical ok');
end.
