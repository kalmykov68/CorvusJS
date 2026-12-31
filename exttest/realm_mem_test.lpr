program realm_mem_test;
{$mode objfpc}{$H+}

{ realm_mem_test — heaptrc-проверка отсутствия утечек при создании
  нескольких TJSRealm, cross-realm объектов/ошибок/Promise/генераторов и
  module evaluation. }

uses
  SysUtils, jscore, jsengine;

procedure RunOne;
var
  E: TJSEngine;
  R1, R2: TJSRealm;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    R1 := E.CreateRealm;
    R2 := E.CreateRealm;
    E.SetGlobal('other', E.RealmGlobal(R1));
    V := E.Evaluate(UTF8Decode(
      'var a = other.eval("({x:1})"); ' +
      'var C = new other.Function(); C.prototype = null; ' +
      'var b = Reflect.construct(Promise, [function(){}], C); ' +
      'var g = other.eval("(0,function*(){ yield 1; })")(); ' +
      'try { other.eval("null.x"); } catch (e) {} ' +
      'var m = other.eval("new Map([[1,2]])"); ' +
      'var gv = g.next().value; ' +
      'a.x + (b instanceof other.Promise ? 1 : 0) + (gv === 1 ? 1 : 0) + m.size;'),
      'mem');
    if (V = nil) or (not V.IsNumber) or (V.NumberValue <> 4) then
      Halt(1);
    V := E.EvaluateModuleInRealm(R2, UTF8Decode('export const z = 1;'), 'mem-mod');
    if not (V is TJSObject) then
      Halt(1);
    E.CollectGarbage;
  finally
    E.Free;
  end;
end;

var
  I: Integer;
begin
  for I := 1 to 10 do
    RunOne;
  WriteLn('realm_mem_ok');
end.
