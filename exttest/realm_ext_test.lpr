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

// Кросс-realm native-вызов не попадает в opCall/opConstruct fast-path
// (realm функции не совпадает с текущим), идёт через CallFunction и создаёт
// Error-объект в realm целевой функции (поэтому e instanceof other.TypeError,
// но не e instanceof TypeError). Затем ручная GC проверяет корни.
// EN: A cross-realm native call/construct does not take the opCall/opConstruct
// fast path (function realm differs from current), goes through CallFunction,
// and creates the Error object in the callee realm (so e instanceof
// other.TypeError, not e instanceof TypeError). A manual GC then checks roots.
procedure RunCrossRealmNativeErrors;
var
  E: TJSEngine;
  R: TJSRealm;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    R := E.CreateRealm;
    E.SetGlobal('other', E.RealmGlobal(R));
    V := E.Evaluate(UTF8Decode(
      'var __cr = { ms: false, mf: false, cs: false, cf: false };' +
      'var fget = other.Date.prototype.getTime;' +
      'try { fget({}); } catch (e) {' +
      '  __cr.ms = e instanceof TypeError;' +
      '  __cr.mf = e instanceof other.TypeError;' +
      '}' +
      'var D = other.Date;' +
      'try { new D(Symbol()); } catch (e) {' +
      '  __cr.cs = e instanceof TypeError;' +
      '  __cr.cf = e instanceof other.TypeError;' +
      '}' +
      '(!__cr.ms) && __cr.mf && (!__cr.cs) && __cr.cf;'),
      'cross-native-realm-errors');
    if (V = nil) or (not V.ToBoolean) then
      Fail('cross-realm native error realm mismatch');
    E.CollectGarbage;
    V := E.Evaluate(UTF8Decode(
      '((!__cr.ms) && __cr.mf && (!__cr.cs) && __cr.cf);'),
      'cross-native-realm-after-gc');
    if (V = nil) or (not V.ToBoolean) then
      Fail('cross-realm flags corrupted after GC');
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
  RunCrossRealmNativeErrors;
  RunModulesAndGc;
  WriteLn('realm_ext_ok');
end.
