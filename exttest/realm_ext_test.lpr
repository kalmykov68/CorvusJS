program realm_ext_test;
{$mode objfpc}{$H+}

{ realm_ext_test — проверка multi-realm TJSRealm: отдельные global/intrinsics,
  realm функций, ошибки, eval/Function, GetPrototypeFromConstructor, Promise,
  генераторы, примитивы, RegExp legacy accessors, Proxy arguments и модули.
  Запускается из exttest/run_exttests.sh. }

uses
  SysUtils, Classes, jscore, jsengine;

procedure Fail(const AMessage: string);
begin
  WriteLn('FAIL: ', AMessage);
  Halt(1);
end;

procedure CheckTrue(E: TJSEngine; R: TJSRealm; const ASource, AName: string);
var
  V: TJSValue;
begin
  try
    if R = nil then
      V := E.Evaluate(UTF8Decode(ASource), UTF8Decode(AName))
    else
      V := E.EvaluateInRealm(R, UTF8Decode(ASource), UTF8Decode(AName));
    if (V = nil) or (not V.ToBoolean) then
      Fail(AName + ' returned non-true');
  except
    on Ex: Exception do
      Fail(AName + ': ' + Ex.Message);
  end;
end;

procedure RunRealmSemantics;
var
  E: TJSEngine;
  R1, R2: TJSRealm;
  SL: TStringList;
  RootDir: string;
begin
  E := TJSEngine.Create;
  try
    R1 := E.CreateRealm;
    R2 := E.CreateRealm;
    E.SetGlobal('other', E.RealmGlobal(R1));
    E.SetGlobal('other2', E.RealmGlobal(R2));
    SL := TStringList.Create;
    try
      RootDir := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..' +
        PathDelim + '..');
      SL.LoadFromFile(RootDir + PathDelim + 'exttest' + PathDelim +
        'realm_ext_cases.js');
      CheckTrue(E, nil, SL.Text, 'realm-primary');
    finally
      SL.Free;
    end;
    CheckTrue(E, R1, 'true;', 'realm-self');
  finally
    E.Free;
  end;
end;

procedure RunModulesAndGc;
var
  E: TJSEngine;
  R: TJSRealm;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    R := E.CreateRealm;
    V := E.EvaluateModuleInRealm(R,
      UTF8Decode('globalThis.modx = 41; export const y = 1;'), 'mod-realm');
    if not (V is TJSObject) then
      Fail('module evaluation did not return a Promise');
    V := E.EvaluateInRealm(R, UTF8Decode('globalThis.modx'), 'mod-check');
    if (V = nil) or (not V.IsNumber) or (V.NumberValue <> 41) then
      Fail('module did not execute in realm');
    E.CollectGarbage;
    V := E.EvaluateInRealm(R, UTF8Decode(
      'Object.prototype.x = 1; ({}) instanceof Object'), 'gc-check');
    if (V = nil) or (not V.ToBoolean) then
      Fail('realm intrinsics corrupted after GC');
  finally
    E.Free;
  end;
end;

begin
  RunRealmSemantics;
  RunModulesAndGc;
  WriteLn('realm_ext_ok');
end.
