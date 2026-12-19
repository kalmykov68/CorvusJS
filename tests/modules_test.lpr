program modules_test;
{$mode objfpc}{$H+}

{ modules_test — ES2015 modules MOD-1/MOD-2 host checks.
  Проверяет named/default/namespace imports, export *, live bindings,
  цикл импортов, top-level this/var и запрет записи в import.
  EN: Checks named/default/namespace imports, export *, live bindings,
  import cycle, top-level this/var rules, and import write rejection. }

uses
  SysUtils, Classes, jscore, jsengine, jsmodules;

type
  TTestSource = class
  public
    Name: string;
    Text: UnicodeString;
    constructor Create(const AName: string; const AText: UnicodeString);
  end;

  TTestModuleHost = class(TJSModuleHost)
  public
    Sources: TList;
    constructor Create;
    destructor Destroy; override;
    procedure Add(const AName: string; const AText: UnicodeString);
    function Load(const ASpecifier: UnicodeString;
      out AFound: Boolean): UnicodeString; override;
  end;

  TTestBridge = class
  public
    Host: TTestModuleHost;
    procedure Resolve(AEngine: TJSEngine; const ASpecifier,
      AReferrer: UnicodeString; var AResolved: UnicodeString);
    procedure Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      var ASource: UnicodeString; var AFound: Boolean);
  end;

constructor TTestSource.Create(const AName: string; const AText: UnicodeString);
begin
  inherited Create;
  Name := AName;
  Text := AText;
end;

constructor TTestModuleHost.Create;
begin
  inherited Create;
  Sources := TList.Create;
end;

destructor TTestModuleHost.Destroy;
var
  I: Integer;
begin
  for I := 0 to Sources.Count - 1 do
    TTestSource(Sources[I]).Free;
  Sources.Free;
  inherited Destroy;
end;

procedure TTestModuleHost.Add(const AName: string; const AText: UnicodeString);
begin
  Sources.Add(Pointer(TTestSource.Create(AName, AText)));
end;

function TTestModuleHost.Load(const ASpecifier: UnicodeString;
  out AFound: Boolean): UnicodeString;
var
  I: Integer;
begin
  AFound := False;
  Result := '';
  for I := 0 to Sources.Count - 1 do
    if UnicodeString(TTestSource(Sources[I]).Name) = ASpecifier then
    begin
      AFound := True;
      Exit(TTestSource(Sources[I]).Text);
    end;
end;

procedure TTestBridge.Resolve(AEngine: TJSEngine; const ASpecifier,
  AReferrer: UnicodeString; var AResolved: UnicodeString);
begin
  if ASpecifier = 'alias.js' then
    AResolved := 'a.js'
  else
    AResolved := ASpecifier;
end;

procedure TTestBridge.Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
  var ASource: UnicodeString; var AFound: Boolean);
begin
  ASource := Host.Load(ASpecifier, AFound);
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('modules failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E: TJSEngine;
  Host: TTestModuleHost;
  Bridge: TTestBridge;
  V: TJSValue;
  Raised: Boolean;
begin
  E := TJSEngine.Create;
  Host := TTestModuleHost.Create;
  Bridge := TTestBridge.Create;
  Bridge.Host := Host;
  try
    Host.Add('a.js',
      'export let x = 1;' +
      'export function inc(){ x++; }' +
      'export const y = 2;' +
      'export default 40 + 2;');

    Host.Add('b.js',
      'import def, {x, inc} from "a.js";' +
      'export let first = x;' +
      'inc();' +
      'export let second = x;' +
      'export {def as value};' +
      'export * from "a.js";' +
      'export {default as d} from "a.js";');

    E.OnModuleResolve := @Bridge.Resolve;
    E.OnModuleLoad := @Bridge.Load;

    V := E.EvaluateModule(
      'import {first, second, value, d, x, y} from "b.js";' +
      'import * as ns from "b.js";' +
      'export let result = first + ":" + second + ":" + value + ":" + d;' +
      'export let star = x + ":" + y;' +
      'export let nskeys = Object.keys(ns).join(",");' +
      'export let thisType = typeof this;' +
      'var moduleLocal = 7;' +
      'export let local = moduleLocal + ":" + (typeof globalThis.moduleLocal);' +
      'export let cached = false;',
      'root.js');
    Check(V.AsObject.Get('result').ToString = '1:2:42:42', 'live bindings/default');
    Check(V.AsObject.Get('star').ToString = '2:2', 'export star');
    Check(Pos('x', V.AsObject.Get('nskeys').ToString) > 0, 'namespace keys');
    Check(V.AsObject.Get('thisType').ToString = 'undefined', 'module this');
    Check(V.AsObject.Get('local').ToString = '7:undefined', 'module var is local');
    E.CollectGarbage;
    Check(V.AsObject.Get('result').ToString = '1:2:42:42',
      'module namespace survives GC');

    V := E.EvaluateModule('export let cached = true;', 'root.js');
    Check(V.AsObject.Get('cached').ToBoolean = False,
      'root module cache keeps first evaluation');

    Host.Add('cycle_a.js',
      'import {b, getA} from "cycle_b.js";' +
      'export let a = "a";' +
      'export function fromA(){ return "A" + b + getA(); }');
    Host.Add('cycle_b.js',
      'import {a, fromA} from "cycle_a.js";' +
      'export let b = "b";' +
      'export function getA(){ return a; }' +
      'export function fromB(){ return "B" + fromA(); }');
    V := E.EvaluateModule(
      'import {b} from "cycle_b.js";' +
      'import {fromA} from "cycle_a.js";' +
      'import {fromB} from "cycle_b.js";' +
      'export let cycle = fromA() + ":" + fromB();' +
      'export let importWrite;' +
      'try { b = "x"; importWrite = "no"; }' +
      'catch (e) { importWrite = e instanceof TypeError ? "TypeError" : "other"; }',
      'cycle_root.js');
    Check(V.AsObject.Get('cycle').ToString = 'Aba:BAba', 'import cycle');
    Check(V.AsObject.Get('importWrite').ToString = 'TypeError',
      'import binding is immutable');

    Host.Add('default_fn.js',
      'export default function named(){ return "fn"; }');
    Host.Add('default_anon.js',
      'export default function(){ return "anon"; }');
    Host.Add('default_class.js',
      'export default class Named { value(){ return "class"; } }');
    V := E.EvaluateModule(
      'import fn from "default_fn.js";' +
      'import anon from "default_anon.js";' +
      'import Cls from "default_class.js";' +
      'export let defaults = fn() + ":" + anon() + ":" + (new Cls()).value();' +
      'export let defaultNames = fn.name + ":" + anon.name + ":" + Cls.name;',
      'defaults_root.js');
    Check(V.AsObject.Get('defaults').ToString = 'fn:anon:class',
      'default function/class');
    Check(V.AsObject.Get('defaultNames').ToString = 'named:*default*:Named',
      'default declaration names');

    V := E.EvaluateModule(
      'import {x} from "alias.js";' +
      'export let alias = x;',
      'alias_root.js');
    Check(V.AsObject.Get('alias').NumberValue = 2, 'host resolve alias');

    Host.Add('amb_a.js', 'export let same = "a";');
    Host.Add('amb_b.js', 'export let same = "b";');
    Host.Add('amb.js',
      'export * from "amb_a.js";' +
      'export * from "amb_b.js";' +
      'export let own = "ok";');
    V := E.EvaluateModule(
      'import * as ambNs from "amb.js";' +
      'export let ambSame = typeof ambNs.same;' +
      'export let ambOwn = ambNs.own;',
      'amb_root.js');
    Check(V.AsObject.Get('ambSame').ToString = 'undefined',
      'ambiguous star export is excluded');
    Check(V.AsObject.Get('ambOwn').ToString = 'ok', 'explicit star neighbor');

    V := E.EvaluateModule(
      'import * as ns from "b.js";' +
      'export let tag = ns[Symbol.toStringTag];' +
      'export let proto = Object.getPrototypeOf(ns);' +
      'export let ext = Object.isExtensible(ns);' +
      'export let keys = Object.keys(ns).join(",");' +
      'export let noDefault = typeof ns.default;' +
      'export let desc = Object.getOwnPropertyDescriptor(ns, "x");' +
      'export let dvalue = desc ? desc.value : "none";' +
      'export let dw = desc ? desc.writable : "none";' +
      'export let de = desc ? desc.enumerable : "none";' +
      'export let dc = desc ? desc.configurable : "none";' +
      'export let descOk = desc.value === 2 && desc.writable && desc.enumerable && !desc.configurable;',
      'namespace_root.js');
    Check(V.AsObject.Get('tag').ToString = 'Module', 'namespace toStringTag');
    Check(V.AsObject.Get('proto').IsNull, 'namespace null prototype');
    Check(V.AsObject.Get('ext').ToBoolean = False, 'namespace not extensible');
    Check(Pos('x', V.AsObject.Get('keys').ToString) > 0, 'namespace keys');
    Check(V.AsObject.Get('noDefault').ToString = 'undefined', 'star excludes default');
    Check(V.AsObject.Get('descOk').ToBoolean, 'namespace descriptor ' +
      V.AsObject.Get('dvalue').ToString + ':' +
      V.AsObject.Get('dw').ToString + ':' +
      V.AsObject.Get('de').ToString + ':' +
      V.AsObject.Get('dc').ToString);

    V := E.EvaluateModule(
      'let out = "";' +
      '{ function inner(){ return "block"; } out = inner(); }' +
      'export let block = out + ":" + (typeof inner);',
      'block_root.js');
    Check(V.AsObject.Get('block').ToString = 'block:undefined',
      'block function is block-scoped: ' + V.AsObject.Get('block').ToString);

    Check(E.LastError = '', 'LastError must be empty');

    Raised := False;
    try
      E.Evaluate('import x from "a.js";', 'script_import.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'import is rejected in script goal');

    Raised := False;
    try
      E.EvaluateModule('function f(){ export let x = 1; }', 'bad_module.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'export is rejected in nested module code');

    Raised := False;
    try
      E.EvaluateModule('await 1; export let x = 1;', 'tla.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'top-level await is rejected until ASY-4');

    Raised := False;
    try
      E.EvaluateModule('import {missing} from "a.js"; export let x = 1;',
        'bad_import.js');
    except
      on Ex: EJSThrow do
        Raised := True;
    end;
    Check(Raised, 'missing export raises');
    Check(E.LastError <> '', 'missing export sets LastError');

    WriteLn('modules ok');
  finally
    Bridge.Free;
    Host.Free;
    E.Free;
  end;
end.
