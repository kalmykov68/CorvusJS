program modules_test;
{$mode objfpc}{$H+}

{ modules_test — ES2015 modules MOD-1/MOD-2 + ASY-4/MOD-4 host checks.
  Проверяет named/default/namespace imports, export *, live bindings,
  цикл импортов, top-level this/var, запрет записи в import, top-level
  await (resolved/rejected/gated/cycle/GC), dynamic import()/referrer/reject,
  import.meta identity/host-populate и import attributes/JSON-модули.
  EN: Checks named/default/namespace imports, export *, live bindings,
  import cycle, top-level this/var rules, import write rejection, top-level
  await (resolved/rejected/gated/cycle/GC), dynamic import()/referrer/reject,
  import.meta identity/host population, and import attributes/JSON modules. }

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
    Engine: TJSEngine;
    ResultValue: TJSValue;
    ErrorValue: TJSValue;
    Settled: Boolean;
    Rejected: Boolean;
    LastReferrer: UnicodeString;
    MetaCalls: Integer;
    MetaSpecifier: UnicodeString;
    procedure Resolve(AEngine: TJSEngine; const ASpecifier,
      AReferrer: UnicodeString; var AResolved: UnicodeString);
    procedure Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      var ASource: UnicodeString; var AFound: Boolean);
    procedure ImportMeta(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      AMeta: TJSValue);
    function CaptureFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CaptureRejected(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure Attach(const APromise: TJSValue);
    function Await(const APromise: TJSValue): TJSValue;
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
  LastReferrer := AReferrer;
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

procedure TTestBridge.ImportMeta(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; AMeta: TJSValue);
begin
  Inc(MetaCalls);
  MetaSpecifier := ASpecifier;
  TJSObject(AMeta).DefineDataProperty('url',
    AEngine.NewString('test:' + ASpecifier), True, True, True);
end;

// Host-side observer for the module completion Promise. The callback only
// copies values for the immediate assertion; long-lived host values must use
// TJSEngine.Protect.
function TTestBridge.CaptureFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Settled := True;
  Rejected := False;
  ResultValue := nil;
  ErrorValue := nil;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    ResultValue := AArgs.ValueAt(0);
  Result := Engine.GetGlobal('undefined');
end;

function TTestBridge.CaptureRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Settled := True;
  Rejected := True;
  ResultValue := nil;
  ErrorValue := nil;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    ErrorValue := AArgs.ValueAt(0);
  Result := Engine.GetGlobal('undefined');
end;

procedure TTestBridge.Attach(const APromise: TJSValue);
var
  ThenValue: TJSValue;
  Args: TJSValueList;
begin
  Settled := False;
  Rejected := False;
  ResultValue := nil;
  ErrorValue := nil;
  if not (APromise is TJSObject) then
    raise Exception.Create('module result is not an object');
  ThenValue := TJSObject(APromise).Get('then');
  if not (ThenValue is TJSFunction) then
    raise Exception.Create('module result has no then method');
  Args := TJSValueList.Create;
  try
    Args.AddValue(Engine.GetGlobal('__module_ok'));
    Args.AddValue(Engine.GetGlobal('__module_fail'));
    TJSFunction(ThenValue).Call(APromise, Args);
  finally
    Args.Free;
  end;
end;

function TTestBridge.Await(const APromise: TJSValue): TJSValue;
begin
  Attach(APromise);
  Engine.ProcessDeferred;
  if not Settled then
    raise Exception.Create('module Promise did not settle');
  if Rejected then
    raise Exception.Create('module Promise rejected: ' +
      ErrorValue.ToString);
  Result := ResultValue;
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
  V, P, P2, P3: TJSValue;
  Raised: Boolean;
begin
  E := TJSEngine.Create;
  Host := TTestModuleHost.Create;
  Bridge := TTestBridge.Create;
  Bridge.Host := Host;
  Bridge.Engine := E;
  try
    E.RegisterFunction('__module_ok', @Bridge.CaptureFulfilled, Bridge);
    E.RegisterFunction('__module_fail', @Bridge.CaptureRejected, Bridge);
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
    E.OnModuleImportMeta := @Bridge.ImportMeta;

    V := Bridge.Await(E.EvaluateModule(
      'import {first, second, value, d, x, y} from "b.js";' +
      'import * as ns from "b.js";' +
      'export let result = first + ":" + second + ":" + value + ":" + d;' +
      'export let star = x + ":" + y;' +
      'export let nskeys = Object.keys(ns).join(",");' +
      'export let thisType = typeof this;' +
      'var moduleLocal = 7;' +
      'export let local = moduleLocal + ":" + (typeof globalThis.moduleLocal);' +
      'export let cached = false;',
      'root.js'));
    Check(V.AsObject.Get('result').ToString = '1:2:42:42', 'live bindings/default');
    Check(V.AsObject.Get('star').ToString = '2:2', 'export star');
    Check(Pos('x', V.AsObject.Get('nskeys').ToString) > 0, 'namespace keys');
    Check(V.AsObject.Get('thisType').ToString = 'undefined', 'module this');
    Check(V.AsObject.Get('local').ToString = '7:undefined', 'module var is local');
    E.CollectGarbage;
    Check(V.AsObject.Get('result').ToString = '1:2:42:42',
      'module namespace survives GC');

    V := Bridge.Await(E.EvaluateModule('export let cached = true;', 'root.js'));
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
    V := Bridge.Await(E.EvaluateModule(
      'import {b} from "cycle_b.js";' +
      'import {fromA} from "cycle_a.js";' +
      'import {fromB} from "cycle_b.js";' +
      'export let cycle = fromA() + ":" + fromB();' +
      'export let importWrite;' +
      'try { b = "x"; importWrite = "no"; }' +
      'catch (e) { importWrite = e instanceof TypeError ? "TypeError" : "other"; }',
      'cycle_root.js'));
    Check(V.AsObject.Get('cycle').ToString = 'Aba:BAba', 'import cycle');
    Check(V.AsObject.Get('importWrite').ToString = 'TypeError',
      'import binding is immutable');

    Host.Add('default_fn.js',
      'export default function named(){ return "fn"; }');
    Host.Add('default_anon.js',
      'export default function(){ return "anon"; }');
    Host.Add('default_class.js',
      'export default class Named { value(){ return "class"; } }');
    V := Bridge.Await(E.EvaluateModule(
      'import fn from "default_fn.js";' +
      'import anon from "default_anon.js";' +
      'import Cls from "default_class.js";' +
      'export let defaults = fn() + ":" + anon() + ":" + (new Cls()).value();' +
      'export let defaultNames = fn.name + ":" + anon.name + ":" + Cls.name;',
      'defaults_root.js'));
    Check(V.AsObject.Get('defaults').ToString = 'fn:anon:class',
      'default function/class');
    Check(V.AsObject.Get('defaultNames').ToString = 'named:default:Named',
      'default declaration names');

    V := Bridge.Await(E.EvaluateModule(
      'import {x} from "alias.js";' +
      'export let alias = x;',
      'alias_root.js'));
    Check(V.AsObject.Get('alias').NumberValue = 2, 'host resolve alias');

    Host.Add('amb_a.js', 'export let same = "a";');
    Host.Add('amb_b.js', 'export let same = "b";');
    Host.Add('amb.js',
      'export * from "amb_a.js";' +
      'export * from "amb_b.js";' +
      'export let own = "ok";');
    V := Bridge.Await(E.EvaluateModule(
      'import * as ambNs from "amb.js";' +
      'export let ambSame = typeof ambNs.same;' +
      'export let ambOwn = ambNs.own;',
      'amb_root.js'));
    Check(V.AsObject.Get('ambSame').ToString = 'undefined',
      'ambiguous star export is excluded');
    Check(V.AsObject.Get('ambOwn').ToString = 'ok', 'explicit star neighbor');

    V := Bridge.Await(E.EvaluateModule(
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
      'namespace_root.js'));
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

    V := Bridge.Await(E.EvaluateModule(
      'let out = "";' +
      '{ function inner(){ return "block"; } out = inner(); }' +
      'export let block = out + ":" + (typeof inner);',
      'block_root.js'));
    Check(V.AsObject.Get('block').ToString = 'block:undefined',
      'block function is block-scoped: ' + V.AsObject.Get('block').ToString);

    Check(E.LastError = '', 'LastError must be empty');

    Host.Add('dyn.js',
      'export let value = "dynamic";' +
      'export function getValue(){ return value; }');
    Host.Add('dyn_gate.js',
      'await new Promise(function(r){ globalThis.__dynGate = r; });' +
      'export let gated = "ok";');

    Bridge.LastReferrer := 'sentinel';
    E.Evaluate('globalThis.__dynP = import("dyn.js");', 'dyn_script.js');
    Check(Bridge.LastReferrer = 'dyn_script.js',
      'dynamic import script referrer is source name');
    P := E.GetGlobal('__dynP');
    Check(P is TJSObject, 'dynamic import returns an object Promise');
    V := Bridge.Await(P);
    Check(V.AsObject.Get('value').ToString = 'dynamic',
      'dynamic import resolves namespace');
    Check(V.AsObject.Get('getValue').IsObject,
      'dynamic import exposes exports');

    Host.Add('dyn_order.js',
      'globalThis.__order.push("module"); export let x = 1;');
    E.Evaluate('globalThis.__order = [];' +
      'import("dyn_order.js"); __order.push("after");', 'dyn_order_script.js');
    Check(E.Evaluate('__order.join(",")', 'dyn_order_check.js').ToString =
      'after,module', 'dynamic import evaluates in a microtask');

    E.Evaluate(
      'globalThis.__dynA = null; globalThis.__dynB = null;' +
      'import("dyn.js").then(function(ns){ __dynA = ns; });' +
      'import("dyn.js").then(function(ns){ __dynB = ns; });',
      'dyn_same.js');
    Check(E.Evaluate(
      '__dynA === __dynB && __dynA.value === "dynamic"', 'dyn_same_check.js')
      .ToBoolean, 'dynamic import reuses the namespace');

    V := Bridge.Await(E.EvaluateModule(
      'export let p = import("dyn.js");', 'dyn_module.js'));
    Check(Bridge.LastReferrer = 'dyn_module.js',
      'dynamic import module referrer');
    V := Bridge.Await(V.AsObject.Get('p'));
    Check(V.AsObject.Get('value').ToString = 'dynamic',
      'dynamic import from module resolves namespace');

    Host.Add('dyn_await.js',
      'let ns = await import("dyn.js"); export let awaited = ns.value;');
    V := Bridge.Await(E.EvaluateModule(
      'export * from "dyn_await.js";', 'dyn_await_root.js'));
    Check(V.AsObject.Get('awaited').ToString = 'dynamic',
      'top-level await dynamic import');

    E.Evaluate(
      'globalThis.__dynErr = null;' +
      'import("missing.js").then(function(){}, function(e){ __dynErr = e; });',
      'dyn_missing.js');
    Check(E.Evaluate(
      '__dynErr !== null && __dynErr.message.indexOf("missing.js") >= 0',
      'dyn_missing_check.js').ToBoolean,
      'dynamic import missing module rejects');

    Host.Add('dyn_throw.js', 'throw new Error("dyn boom");');
    E.Evaluate(
      'globalThis.__dynErr = null;' +
      'import("dyn_throw.js").then(function(){}, function(e){ __dynErr = e; });',
      'dyn_throw_check.js');
    Check(E.Evaluate(
      '__dynErr !== null && __dynErr.message.indexOf("dyn boom") >= 0',
      'dyn_throw_result.js').ToBoolean,
      'dynamic import evaluation throw rejects');

    Host.Add('dyn_syntax.js', 'export let = ;');
    E.Evaluate(
      'globalThis.__dynErr = null;' +
      'import("dyn_syntax.js").then(function(){}, function(e){ __dynErr = e; });',
      'dyn_syntax_check.js');
    Check(E.Evaluate(
      '__dynErr !== null && __dynErr.name === "SyntaxError"',
      'dyn_syntax_result.js').ToBoolean,
      'dynamic import parse failure rejects with SyntaxError');

    Host.Add('dyn_link.js',
      'import {missing} from "dyn.js"; export let x = 1;');
    E.Evaluate(
      'globalThis.__dynErr = null;' +
      'import("dyn_link.js").then(function(){}, function(e){ __dynErr = e; });',
      'dyn_link_check.js');
    Check(E.Evaluate('__dynErr !== null', 'dyn_link_result.js').ToBoolean,
      'dynamic import link failure rejects');

    Host.Add('data.json', '{"a":1,"b":[true,null,"x"]}');
    V := Bridge.Await(E.EvaluateModule(
      'import data from "data.json" with { type: "json" };' +
      'export let jsonA = data.a;' +
      'export let jsonB = data.b[2];' +
      'export let jsonNull = data.b[1] === null;' +
      'export let jsonKeys = Object.keys(data).join(",");',
      'json_root.js'));
    Check(V.AsObject.Get('jsonA').NumberValue = 1, 'JSON default import');
    Check(V.AsObject.Get('jsonB').ToString = 'x', 'JSON array value');
    Check(V.AsObject.Get('jsonNull').ToBoolean, 'JSON null value');
    Check(V.AsObject.Get('jsonKeys').ToString = 'a,b', 'JSON object keys');

    V := Bridge.Await(E.EvaluateModule(
      'import * as jsonNs from "data.json" with { type: "json" };' +
      'export let jsonDefault = jsonNs.default.a;' +
      'export let jsonNsKeys = Object.keys(jsonNs).join(",");',
      'json_ns_root.js'));
    Check(V.AsObject.Get('jsonDefault').NumberValue = 1,
      'JSON namespace default');
    Check(V.AsObject.Get('jsonNsKeys').ToString = 'default',
      'JSON namespace only default');

    V := Bridge.Await(E.EvaluateModule(
      'export { default as data } from "data.json" with { type: "json" };',
      'json_reexport.js'));
    Check(V.AsObject.Get('data').AsObject.Get('a').NumberValue = 1,
      'JSON re-export');

    V := Bridge.Await(E.EvaluateModule(
      'export let p = import("data.json", { with: { type: "json" } });',
      'json_dynamic_root.js'));
    V := Bridge.Await(V.AsObject.Get('p'));
    Check(V.AsObject.Get('default').AsObject.Get('a').NumberValue = 1,
      'dynamic JSON import');

    Host.Add('bad.json', '{"x": }');
    E.Evaluate('globalThis.__jsonErr = null;' +
      'import("bad.json", { with: { type: "json" } })' +
      '.then(function(){}, function(e){ __jsonErr = e; });', 'json_bad.js');
    Check(E.Evaluate('__jsonErr !== null && __jsonErr.name === "SyntaxError"',
      'json_bad_check.js').ToBoolean, 'invalid JSON rejects with SyntaxError');

    E.Evaluate('globalThis.__jsonErr = null;' +
      'import("data.json", { with: { type: "text" } })' +
      '.then(function(){}, function(e){ __jsonErr = e; });', 'json_type.js');
    Check(E.Evaluate('__jsonErr !== null && __jsonErr.name === "TypeError"',
      'json_type_check.js').ToBoolean, 'unknown dynamic module type rejects');

    E.Evaluate('globalThis.__jsonErr = null;' +
      'import("data.json", "x")' +
      '.then(function(){}, function(e){ __jsonErr = e; });', 'json_opts.js');
    Check(E.Evaluate('__jsonErr !== null && __jsonErr.name === "TypeError"',
      'json_opts_check.js').ToBoolean, 'non-object import options reject');

    Raised := False;
    try
      E.EvaluateModule(
        'import data from "data.json" with { type: "text" };' +
        'export let x = data;', 'json_bad_type_static.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'unknown static module type is rejected');

    Raised := False;
    try
      E.EvaluateModule(
        'import data from "data.json" with { foo: "bar" };' +
        'export let x = data;', 'json_bad_attr_static.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'unknown static import attribute is rejected');

    Raised := False;
    try
      E.EvaluateModule(
        'import data from "bad.json" with { type: "json" };' +
        'export let x = data;', 'json_bad_static.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'invalid static JSON import throws');

    Host.Add('using_mod.js',
      'globalThis.__usingLog = [];' +
      'using a = { [Symbol.dispose]: function(){ __usingLog.push("a"); } };' +
      'using b = { [Symbol.dispose]: function(){ __usingLog.push("b"); } };' +
      '__usingLog.push("body");' +
      'export let usingOk = 1;');
    V := Bridge.Await(E.EvaluateModule(
      'export * from "using_mod.js";', 'using_mod_root.js'));
    Check(V.AsObject.Get('usingOk').NumberValue = 1, 'module using export');
    Check(E.GetGlobal('__usingLog').ToString = 'body,b,a',
      'module using disposes at end');

    Host.Add('using_async_mod.js',
      'globalThis.__usingAsyncLog = [];' +
      'await using a = { [Symbol.asyncDispose]: async function(){' +
      '  await Promise.resolve(); __usingAsyncLog.push("a"); } };' +
      '__usingAsyncLog.push("body");' +
      'export let usingAsyncOk = 2;');
    V := Bridge.Await(E.EvaluateModule(
      'export * from "using_async_mod.js";', 'using_async_mod_root.js'));
    Check(V.AsObject.Get('usingAsyncOk').NumberValue = 2,
      'module await using export');
    Check(E.GetGlobal('__usingAsyncLog').ToString = 'body,a',
      'module await using disposes asynchronously');

    Host.Add('meta.js',
      'export let m1 = import.meta;' +
      'export let m2 = import.meta;' +
      'export function getMeta(){ return import.meta; }' +
      'export let nestedSame = getMeta() === import.meta;' +
      'export let url = import.meta.url;' +
      'export let protoNull = Object.getPrototypeOf(import.meta) === null;' +
      'export let extensible = Object.isExtensible(import.meta);' +
      'export class MetaHolder {' +
      '  field = import.meta;' +
      '  static field = import.meta;' +
      '  static { this.block = import.meta; }' +
      '}' +
      'export let fieldSame = new MetaHolder().field === import.meta;' +
      'export let staticSame = MetaHolder.field === import.meta;' +
      'export let blockSame = MetaHolder.block === import.meta;');
    V := Bridge.Await(E.EvaluateModule(
      'export * from "meta.js";', 'meta_root.js'));
    Check(V.AsObject.Get('m1') = V.AsObject.Get('m2'),
      'import.meta identity is stable');
    Check(V.AsObject.Get('nestedSame').ToBoolean,
      'import.meta is stable inside functions');
    Check(V.AsObject.Get('url').ToString = 'test:meta.js',
      'host populates import.meta');
    Check(V.AsObject.Get('protoNull').ToBoolean,
      'import.meta has null prototype');
    Check(V.AsObject.Get('extensible').ToBoolean,
      'import.meta is extensible');
    Check(V.AsObject.Get('fieldSame').ToBoolean,
      'import.meta is stable in class fields');
    Check(V.AsObject.Get('staticSame').ToBoolean,
      'import.meta is stable in static fields');
    Check(V.AsObject.Get('blockSame').ToBoolean,
      'import.meta is stable in static blocks');
    Check((Bridge.MetaCalls = 1) and (Bridge.MetaSpecifier = 'meta.js'),
      'import.meta host hook is called once per module');

    E.Evaluate('globalThis.__dynGate = null;' +
      'globalThis.__dynGateP = import("dyn_gate.js");', 'dyn_gate_pre.js');
    Check(E.Evaluate('typeof __dynGate === "function"', 'dyn_gate_check.js')
      .ToBoolean, 'dynamic import starts gated module');
    E.CollectGarbage;
    E.Evaluate('__dynGate("go");', 'dyn_gate_resolve.js');
    P := E.GetGlobal('__dynGateP');
    V := Bridge.Await(P);
    Check(V.AsObject.Get('gated').ToString = 'ok',
      'dynamic import survives GC while gated');

    Raised := False;
    try
      E.Evaluate('import.meta;', 'meta_script.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'import.meta is rejected in script goal');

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

    P := E.EvaluateModule(
      'export let before = "start";' +
      'let v = await Promise.resolve(5);' +
      'export let tla = v + 1;' +
      'export let after = "done";',
      'tla_success.js');
    V := Bridge.Await(P);
    Check(V.AsObject.Get('before').ToString = 'start', 'TLA starts body');
    Check(V.AsObject.Get('tla').NumberValue = 6, 'TLA resolved await');
    Check(V.AsObject.Get('after').ToString = 'done', 'TLA resumes body');

    V := Bridge.Await(E.EvaluateModule(
      'let v = await 7; export let nonPromise = v;', 'tla_value.js'));
    Check(V.AsObject.Get('nonPromise').NumberValue = 7,
      'TLA awaits a non-Promise value');

    V := Bridge.Await(E.EvaluateModule(
      'let caught; try { await Promise.reject("caught"); }' +
      'catch (e) { caught = e; } export let caughtValue = caught;',
      'tla_caught.js'));
    Check(V.AsObject.Get('caughtValue').ToString = 'caught',
      'TLA caught rejection resumes');

    P2 := E.EvaluateModule(
      'await Promise.reject("boom"); export let x = 1;', 'tla_reject.js');
    Bridge.Attach(P2);
    E.ProcessDeferred;
    Check(Bridge.Settled and Bridge.Rejected, 'TLA uncaught rejection');
    Check(Pos('boom', Bridge.ErrorValue.ToString) > 0,
      'TLA rejection carries the JS error');

    P3 := E.EvaluateModule('export let ignored = true;', 'tla_reject.js');
    Check(P2 = P3, 'rejected TLA repeated call returns the same Promise');

    Host.Add('tla_bad_dep.js',
      'await Promise.reject("depbad"); export let bad = 1;');
    P2 := E.EvaluateModule(
      'import {bad} from "tla_bad_dep.js"; export let rootBad = bad;',
      'tla_bad_root.js');
    Bridge.Attach(P2);
    E.ProcessDeferred;
    Check(Bridge.Settled and Bridge.Rejected,
      'TLA dependency rejection rejects the root');
    Check(Pos('depbad', Bridge.ErrorValue.ToString) > 0,
      'TLA dependency rejection carries the error');

    P2 := E.EvaluateModule('export let cachedTla = true;',
      'tla_success.js');
    Check(P = P2, 'TLA repeated call returns the same Promise');

    Host.Add('tla_dep.js',
      'export let dep = "dep";' +
      'await Promise.resolve();' +
      'export let depAfter = "after";');
    Host.Add('tla_root_dep.js',
      'import {dep, depAfter} from "tla_dep.js";' +
      'export let order = dep + ":" + depAfter;');
    V := Bridge.Await(E.EvaluateModule(
      'import {order} from "tla_root_dep.js"; export {order};',
      'tla_graph_root.js'));
    Check(V.AsObject.Get('order').ToString = 'dep:after',
      'TLA dependency order');

    Host.Add('tla_cycle_a.js',
      'import {b} from "tla_cycle_b.js";' +
      'export let a = "A";' +
      'export function fromA(){ return a + b; }');
    Host.Add('tla_cycle_b.js',
      'import {a} from "tla_cycle_a.js";' +
      'export let b = "B";' +
      'await Promise.resolve();' +
      'export function getA(){ return a; }');
    V := Bridge.Await(E.EvaluateModule(
      'import {fromA} from "tla_cycle_a.js";' +
      'import {getA} from "tla_cycle_b.js";' +
      'export let cycleTla = fromA() + ":" + getA();',
      'tla_cycle_root.js'));
    Check(V.AsObject.Get('cycleTla').ToString = 'AB:A',
      'TLA import cycle');

    Host.Add('tla_forawait.js',
      'let total = 0;' +
      'for await (let x of [1, 2, 3]) total += x;' +
      'export let forAwait = total;');
    V := Bridge.Await(E.EvaluateModule(
      'import {forAwait} from "tla_forawait.js"; export {forAwait};',
      'tla_forawait_root.js'));
    Check(V.AsObject.Get('forAwait').NumberValue = 6, 'TLA for-await');

    Raised := False;
    try
      E.EvaluateModule('class C { x = await 1; }', 'tla_field.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'TLA is rejected in a class field initializer');

    Raised := False;
    try
      E.EvaluateModule('class C { static { await 1; } }', 'tla_static.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'TLA is rejected in a class static block');

    E.Evaluate('globalThis.__resolveGate = null;', 'gate_pre.js');
    P := E.EvaluateModule(
      'await new Promise(function(r){ globalThis.__resolveGate = r; });' +
      'export let gate = 9;', 'tla_gate.js');
    Bridge.Attach(P);
    E.ProcessDeferred;
    Check(not Bridge.Settled, 'TLA host-gated Promise stays pending');
    P2 := E.EvaluateModule(
      'await new Promise(function(r){ globalThis.__resolveGate = r; });' +
      'export let gate = 9;', 'tla_gate.js');
    Check(P = P2, 'pending TLA repeated call returns the same Promise');
    E.CollectGarbage;
    E.Evaluate('globalThis.__resolveGate(9);', 'gate_resolve.js');
    E.ProcessDeferred;
    Check(Bridge.Settled and (not Bridge.Rejected),
      'TLA host-gated Promise resumes');
    Check(Bridge.ResultValue.AsObject.Get('gate').NumberValue = 9,
      'TLA host-gated export');

    Raised := False;
    try
      E.Evaluate('await 1;', 'script_await.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'top-level await is rejected in script goal');

    Raised := False;
    try
      E.EvaluateModule('function f(){ await 1; }', 'nested_tla.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'await is rejected in nested non-async module function');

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

    // Repeated EvaluateModule of an errored module must preserve SyntaxError.
    Raised := False;
    try
      E.EvaluateModule('export let = ;', 'repeat_syntax_error.js');
    except
      on Ex: Exception do
        Raised := True;
    end;
    Check(Raised, 'syntax error module raises');
    Raised := False;
    try
      E.EvaluateModule('export let = ;', 'repeat_syntax_error.js');
    except
      on Ex: EJSThrow do
      begin
        Raised := True;
        Check((Ex.Value <> nil) and Ex.Value.IsObject and
          (Ex.Value.AsObject.Get('name').ToString = 'SyntaxError'),
          'repeated module parse error preserves SyntaxError');
      end;
    end;
    Check(Raised, 'repeated syntax error module raises');

    Raised := False;
    try
      E.EvaluateModule('import {missing} from "a.js"; export let x = 1;',
        'bad_import.js');
    except
      on Ex: EJSThrow do
      begin
        Raised := True;
        Check((Ex.Value <> nil) and Ex.Value.IsObject and
          (Ex.Value.AsObject.Get('name').ToString = 'SyntaxError'),
          'repeated module link error preserves SyntaxError');
      end;
    end;
    Check(Raised, 'repeated missing export raises');

    WriteLn('modules ok');
  finally
    Bridge.Free;
    Host.Free;
    E.Free;
  end;
end.
