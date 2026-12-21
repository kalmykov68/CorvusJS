> English translation of the Russian original: [USER_API_MANUAL.md](USER_API_MANUAL.md).

# CorvusJS — API guide for user programs

The document describes the **public API** of the engine. The internal units `jscore`,
`jsvm`, `jshost` and others are not a stable contract. The exception is
the types that explicitly appear in API signatures: `TJSValue`/`TJSObject`/`TJSArray`,
`TJSValueList`, `EJSThrow`, as well as types from `jsengine`.

### Supported JavaScript

The base is **ECMA-262 5.1**. In addition, an ES2015–ES2026 subset is implemented:

- `let`/`const`, block environments and TDZ;
- classes: `extends/super`, methods/static/get/set, computed names, fields,
  private `#names` with brand-checking, static blocks;
- arrow functions;
- object/array spread, call/construct spread;
- shorthand/method/computed object literals;
- default/rest/pattern parameters and destructuring declarations/assignments;
- ES5 primitive wrappers (`new String/Number/Boolean`, `Object(primitive)`),
  correct non-strict boxing of `this`, ES5 `Object.prototype.toString` tags,
  ToUint32 length/apply/split, exact `toFixed/toPrecision`, sort/Date
  validation;
- `Symbol`/iterator protocol, `for...of`, generators (`function*`,
  `yield`/`yield*`, `next/return/throw`, generator methods,
  `%GeneratorPrototype%`, `%GeneratorFunction%`), `async`/`await` (async
  functions/arrows/methods, `%AsyncFunction%`, Promise/microtask integration,
  `for await...of`, `Symbol.asyncIterator`, Async-from-Sync iterator),
  async generators (`async function*`, async `yield`/`yield*`), template literals (including tagged templates and `strings.raw`), well-known symbols (`toPrimitive`,
  `toStringTag`, `hasInstance`, `match/replace/search/split`, `species`, ...);
- `Symbol.species` routing for Array/Promise/RegExp (Array subclass,
  custom/null/invalid species, species-aware `then`);
- `Map`/`Set`/`WeakMap`/`WeakSet` (weak keys are pruned by GC; the
  constructor calls `set`/`add` and closes the iterator on their error;
  `WeakMap/WeakSet get/has/delete` return `undefined`/`false` for non-objects,
  while `set/add` require an object or non-registered symbol (`Symbol.for`
  cannot be a weak key);
- `Promise`/`queueMicrotask` (`then/catch`, `resolve/reject/all/race`,
  thenable assimilation; `all/race` close the iterator when
  `constructor.resolve`/`then` fail);
- strict-mode proper tail calls for a direct `return call(...)`;
- `using`/`await using` with `Symbol.dispose`/`Symbol.asyncDispose`,
  reverse-order disposal, and `SuppressedError`;
- `AsyncIterator` and async iterator helpers (`map/filter/take/drop/flatMap`,
  `toArray/forEach/some/every/find/reduce`, `AsyncIterator.from`);
- unhandled-rejection diagnostics: `OnUnhandledRejection` and
  `UnhandledRejectionCount`; the reason is valid only during the callback;
- `Object.setPrototypeOf`/`Reflect.setPrototypeOf` reject a cyclic prototype
  chain (`TypeError`);
- `Reflect` (`get/set/has/ownKeys/defineProperty/apply/construct`, etc.);
- ES2015–ES2017 statics and methods: `Number.isFinite/isNaN/isInteger/
  isSafeInteger/parseInt/parseFloat`, `Math.trunc/sign/cbrt/...`, `Array.from/
  of/find/findIndex/fill/copyWithin/entries/keys/values/includes`,
  `Object.is/assign/setPrototypeOf/getOwnPropertySymbols/values/entries/
  getOwnPropertyDescriptors`, `String.includes/startsWith/endsWith/repeat/
  codePointAt/padStart/padEnd`, `String.raw`;
- ES2019–ES2021 syntax: optional catch binding `catch {}`, numeric separators
  (`1_000`), `??`, logical assignment `||=`/`&&=`/`??=`, hashbang `#!` on the
  first line, optional chaining `?.`/`?.[]`/`?.()`;
- ES2019–ES2026 library: `globalThis`, `Array.at/findLast/findLastIndex/
  flat/flatMap/toSorted/toReversed/toSpliced/with`, `Object.fromEntries/
  hasOwn/groupBy`, `Map.groupBy`, `String.trimStart/trimEnd/replaceAll/
  matchAll/isWellFormed/toWellFormed`, `Symbol.matchAll`, Iterator helpers,
  `RegExp.escape`, `Error.cause/isError`, `AggregateError`, `Math.f16round/
  sumPrecise`, `Promise.finally/allSettled/any/withResolvers/try`, Set methods,
  Map/WeakMap `getOrInsert*`, well-formed JSON, `String.fromCodePoint` and RegExp `s`/named groups/
  lookbehind/`d`, `u`/`v`, `\p{...}`/`\P{...}`, duplicate named groups,
  inline modifiers and Symbol dispatch;
- top-level await in ES2015 modules (ASY-4): module evaluation returns a
  Promise<namespace>; continuation runs through microtasks/`ProcessDeferred`;
- dynamic `import()`/`import.meta` (MOD-4): Promise<namespace>, referrer,
  rejected Promises for load/link/eval failures, and host-populated metadata;
- import attributes/JSON modules (MOD-5): `with { type: "json" }`, dynamic
  options, and a JSON value as the default export;
- `0b…`/`0o…`, `**`/`**=` operators, RegExp `y` flag (`sticky`/`flags`);
- `BigInt` (literals, arithmetic/comparison/bitwise, `asIntN`/`asUintN`);
- `ArrayBuffer`, `DataView`, and typed arrays, including `BigInt64Array`/
  `BigUint64Array`, `Float16Array`, base64/hex `Uint8Array` methods, and
  resizable/transferable buffers;
- `Proxy`/`Proxy.revocable`: full trap set and Test262 invariant matrix.

The following are **not yet implemented**: `Intl`,
`String.prototype.normalize`, `WeakRef`/`FinalizationRegistry`, worker threads,
`SharedArrayBuffer`/`Atomics`, and immutable ArrayBuffer. ES2015 modules (`import`/`export`)
and top-level await are implemented; the backlog for large stages is in
`docs/FUTURE_ES_FEATURES.md`.

### Quick start

```pascal
uses SysUtils, jscore, jsengine;

var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    E.SetGlobal('hostValue', E.NewNumber(10));
    E.Evaluate(
      'function twice(x) { return x * 2; }' + #10 +
      'twice(hostValue);', 'example.js');
  finally
    E.Free;
  end;
end;
```

Use one thread per `TJSEngine`. Different instances are fully
isolated and can run in parallel.

## 1. Connecting

```pascal
uses
  SysUtils, jscore, jsengine;
```

The public entry point is `TJSEngine`. One instance is fully isolated:
its own heap, global object, environments and VM.

```pascal
var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    E.Evaluate('var x = 1 + 2;', 'init');
  finally
    E.Free;
  end;
end;
```

One instance cannot be used simultaneously from multiple threads
(`PostCall`/`PostMessage` are the exception, see §8.3.6). Different threads must
create different `TJSEngine` instances.

## 2. Executing code

```pascal
function Evaluate(const Source, SourceName: UnicodeString): TJSValue;
function EvaluateModule(const Source, Specifier: UnicodeString): TJSValue;
// TJSValue is a Promise; its fulfillment value is the namespace (see Modules).
function ExecuteFile(const FileName: UTF8String): TJSValue;
```

- The source is UTF-16 `UnicodeString`; `ExecuteFile` reads a UTF-8 file and
  uses the file name as `SourceName`.
- `Evaluate`/`ExecuteFile` return the completion value of the last
  expression, or `undefined`; `EvaluateModule` returns a Promise<namespace>.
- `Evaluate`/`ExecuteFile` can throw more than JS exceptions: `ExecuteFile`
  on a file access error raises a regular Pascal IO exception
  (`EFOpenError` and the like).
- Errors: `EJSSyntaxError`, `EJSCompileError`, `EJSThrow`; the text is also
  available in `LastError`.
- Global `var`/function declarations become properties of the global
  object and persist between calls.
- `SourceName` is used in error messages, breakpoints and
  `DebugFrameSource`; provide stable names (`app.js`, `<eval>`).
- `LastError` is cleared at the start of `Evaluate` and filled in on error; this is
  convenient for logs, but the exception itself is still propagated.
- `Evaluate` during a debugger pause yields `EInvalidOp`.

Typed errors:

```pascal
try
  E.Evaluate('var x = ;', 'bad.js');
except
  on Ex: EJSSyntaxError do
    WriteLn('syntax: ', Ex.Message, ' at ', Ex.SourceName, ':',
      Ex.Line, ':', Ex.Column);
  on Ex: EJSCompileError do
    WriteLn('compile: ', Ex.Message);
  on Ex: EJSThrow do
    if Ex.Value <> nil then
      WriteLn('runtime: ', Ex.Value.ToString)
    else
      WriteLn('runtime: ', Ex.Message);
end;
```

The classes `EJSSyntaxError`/`EJSCompileError` are declared in `jslexer`/`jscompiler`;
include those units if you want to catch them separately. `EJSThrow` is in
`jscore`.

### Modules (ES2015)

```pascal
function EvaluateModule(const ASource, ASpecifier: UnicodeString): TJSValue;
// TJSValue is a Promise<namespace>; see the contract below.

type
  TJSModuleResolveEvent = procedure(AEngine: TJSEngine;
    const ASpecifier, AReferrer: UnicodeString;
    var AResolved: UnicodeString) of object;
  TJSModuleLoadEvent = procedure(AEngine: TJSEngine;
    const ASpecifier: UnicodeString; var ASource: UnicodeString;
    var AFound: Boolean) of object;
  TJSModuleImportMetaEvent = procedure(AEngine: TJSEngine;
    const ASpecifier: UnicodeString; AMeta: TJSValue) of object;

property OnModuleResolve: TJSModuleResolveEvent;
property OnModuleLoad: TJSModuleLoadEvent;
property OnModuleImportMeta: TJSModuleImportMetaEvent;
```

- `EvaluateModule` parses `ASource` with the module goal and starts evaluation;
  it returns a **Promise** (a JS object) fulfilled with the root namespace.
  The Promise is returned for a synchronous graph too; a repeated call with
  the same specifier returns the same per-engine cached Promise.
- `import`/`export` (default, named, namespace, `export *`, re-export),
  `import()`, `import.meta`, import attributes/JSON modules, and top-level
  `await` are supported.
- JSON modules: `import data from "./x.json" with { type: "json" };`
  (and `export ... from`); the dynamic form is
  `import("./x.json", { with: { type: "json" } })`. Only `json` is
  supported; the JSON value is available as `default`, and the namespace is
  cached.
- `import(specifier)` immediately returns a Promise<namespace>; `specifier`
  is converted with ToString. Loading/evaluation run in a microtask, so the
  current script/module finishes its synchronous part before the imported
  module. The referrer is the current module specifier or `''` for script/
  eval. Resolve/load/link/eval errors reject the Promise instead of throwing
  synchronously. `import.meta` is available only in module goal and
  is a stable null-prototype object per module.
- Imports are loaded only through host events. `OnModuleResolve` supplies the
  canonical specifier (identity by default), `OnModuleLoad` returns the source
  and `AFound`; the host owns path/sandbox policy. `OnModuleImportMeta` runs
  once per module and may populate `import.meta`. Without `OnModuleLoad`, a
  static import fails with `EJSThrow`, while dynamic import rejects.
- Top-level module `var`/functions do not become global object properties;
  top-level `this` is `undefined`. Import bindings are live and immutable:
  writing one raises `TypeError`.
- A namespace has a null prototype, `Symbol.toStringTag = "Module"`, and
  non-configurable enumerable properties. The same specifier is not evaluated
  twice: the per-engine cache is used.
- Parse/load/link errors are synchronous `EJSSyntaxError`/
  `EJSCompileError`/`EJSThrow`; execution errors and a rejected top-level
  await arrive as Promise rejection. `LastError` describes the synchronous
  boundary and does not replace rejection; subscribe to the Promise for
  diagnostics.
- Waiting for an external Promise (host-gated TLA) continues only through
  `ProcessDeferred`/the next execution boundary; there are no background
  threads. Namespaces and Promises follow the general `Protect` contract.

Example:

```pascal
type
  TModuleHost = class
  public
    procedure Resolve(AEngine: TJSEngine; const ASpecifier, AReferrer:
      UnicodeString; var AResolved: UnicodeString);
    procedure Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      var ASource: UnicodeString; var AFound: Boolean);
  end;

procedure TModuleHost.Resolve(AEngine: TJSEngine; const ASpecifier,
  AReferrer: UnicodeString; var AResolved: UnicodeString);
begin
  AResolved := ASpecifier;
end;

procedure TModuleHost.Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
  var ASource: UnicodeString; var AFound: Boolean);
begin
  AFound := ASpecifier = 'app.js';
  if AFound then
    ASource := 'export const answer = 42;';
end;

E.OnModuleResolve := @Host.Resolve;
E.OnModuleLoad := @Host.Load;
P := E.EvaluateModule(
  'import {answer} from "app.js"; export const result = answer + 1;',
  'main.js');
// P is a Promise<namespace>. Attach then/catch, then call E.ProcessDeferred.
// An asynchronous graph produces the namespace after the Promise settles.
```

### JSON helpers

```pascal
function ParseJSON(const AJson: UnicodeString): TJSValue;
function StringifyJSON(const AValue: TJSValue;
  ASpaces: Integer = 0): UnicodeString;
function StringifyJSONValue(const AValue: TJSValue;
  ASpaces: Integer = 0): TJSValue;
```

- `ParseJSON` is `JSON.parse` without a reviver: it returns a JS value;
  invalid JSON raises `EJSThrow` and fills `LastError`.
- `StringifyJSON` is `JSON.stringify` without a replacer; `ASpaces` selects
  numeric indentation (negative -> 0, greater than 10 -> 10). It invokes
  `toJSON`, detects cycles, and may execute user JS.
- `StringifyJSON` returns `''` when `JSON.stringify` produced `undefined`
  (for example, a top-level `undefined` or function). `StringifyJSONValue`
  returns the canonical `undefined` in that case and a string `TJSValue`
  otherwise.
- Both stringify methods run under the execution budget and drain microtasks
  after `toJSON`; `toJSON`/cycle errors propagate as `EJSThrow`.
- All three methods are rejected while the debugger is paused (`EInvalidOp`).
  `StringifyJSON*` accepts values from the same `TJSEngine` only. Returned
  values follow the general `Protect` lifetime contract.

#### `ParseJSON` example

```pascal
var
  V, Name: TJSValue;
  Arr: TJSArray;
begin
  V := E.ParseJSON('{"name":"CorvusJS","versions":[5,6],"enabled":true}');
  Name := V.AsObject.Get('name');
  Arr := TJSArray(V.AsObject.Get('versions'));
  WriteLn(Name.ToString);          // CorvusJS
  WriteLn(Arr.LengthValue);        // 2
  WriteLn(V.AsObject.Get('enabled').ToBoolean); // TRUE
end;
```

`ParseJSON` does not accept a reviver. Invalid JSON:

```pascal
try
  E.ParseJSON('{"name":');
except
  on Ex: EJSThrow do
    WriteLn('JSON error: ', Ex.Message, ' / ', E.LastError);
end;
```

#### `StringifyJSON` (`UnicodeString`) example

```pascal
var
  V: TJSValue;
  Compact, Pretty: UnicodeString;
begin
  V := E.ParseJSON('{"a":[1,2],"ok":true}');
  Compact := E.StringifyJSON(V);       // {"a":[1,2],"ok":true}
  Pretty := E.StringifyJSON(V, 2);    // two-space indentation
  WriteLn(Compact);
  WriteLn(Pretty);
  WriteLn(E.StringifyJSON(V, 100));   // clamped to 10 spaces
end;
```

For a top-level `undefined`/function, `StringifyJSON` returns an empty string:
`E.StringifyJSON(E.UndefinedValue) = ''`.

#### `StringifyJSONValue` (`TJSValue`) example

```pascal
var
  V, S: TJSValue;
begin
  V := E.ParseJSON('{"a":1}');
  S := E.StringifyJSONValue(V);
  if not S.IsUndefined then
    WriteLn(S.ToString);
  if E.StringifyJSONValue(E.UndefinedValue).IsUndefined then
    WriteLn('JSON.stringify(undefined) -> undefined');
end;
```

`StringifyJSONValue` preserves exact JS semantics: top-level `undefined`/
function yields `undefined`, otherwise a `TJSValue` string.

## 3. `TJSValue` values

`TJSValue` is the base value class. Main checks/conversions:

```pascal
Value.IsUndefined / IsNull / IsBoolean / IsNumber / IsString / IsObject
Value.ToBoolean / ToNumber / ToString
Value.AsObject
```

Objects are `TJSObject`; functions are `TJSFunction`; arrays are `TJSArray`.
Primitive wrappers are `TJSStringObject`/`TJSNumberObject`/`TJSBooleanObject`:
`new String/Number/Boolean` create them, calling without `new` returns a primitive,
`Object(primitive)` performs ToObject. Usually you do not need to work with these
classes directly — use JS semantics.

Values belong to the engine's heap. **Do not free them manually.**

Argument lists and temporary value collections are `TJSValueList`:

```pascal
AArgs.Count
AArgs.ValueAt(0)
AArgs.AddValue(E.NewNumber(1))
AArgs.SetValueAt(0, E.NewNumber(2))
```

For arrays, `TJSArray.Get(name)`, `Put(name, value, throw)`,
`LengthValue`, `HasProperty(name)` are available; for objects — `TJSObject.Get/Put`,
`DefineDataProperty`, `DefineAccessorProperty`, `GetOwnProperty`,
`HasProperty`. These are low-level operations: JS-level access errors are better
checked through the JS code itself or `EJSThrow`.

Do not create `TJSValue` manually via `TJSValue.Create`: use
`NewNumber/NewBigInt/NewString/NewBoolean/NewObject/NewArray` or engine values.
`UndefinedValue` returns the engine's canonical `undefined`; use it in native
callbacks when the callback must return the JS `undefined` value.

### Lifetime and Protect

A value obtained from `Evaluate`, `GetGlobal` or a callback is guaranteed to
live until the next `Evaluate`/GC if it is not protected.

```pascal
Token := E.Protect(Value);
try
  // the value can be stored between calls
finally
  E.Unprotect(Token);
end;
```

- Tokens are `Int64`, nested, and not reused.
- An unknown token in `Unprotect` yields `EArgumentException`.
- `UserData` is not traced by GC: if it stores a `TJSValue`, the host must
  protect it via `Protect`.

## 4. Global values and functions

```pascal
function GetGlobal(const AName: UnicodeString): TJSValue;
procedure SetGlobal(const AName: UnicodeString; const AValue: TJSValue);
```

```pascal
E.SetGlobal('answer', E.NewNumber(42));
```

### Native function

```pascal
type
  TJSFunctionCallback = function(const AThis: TJSValue;
    AArgs: TJSValueList; AUserData: Pointer): TJSValue of object;
```

```pascal
type
  THost = class
  public
    Engine: TJSEngine;
    function Add(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
  end;

function THost.Add(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := Engine.NewNumber(
    AArgs.ValueAt(0).ToNumber + AArgs.ValueAt(1).ToNumber);
end;

Host := THost.Create;
Host.Engine := E;
E.RegisterFunction('add', @Host.Add, nil);
```

- The callback is an object method (`of object`).
- `AThis` is the current `this`, `AArgs` is the argument list.
- Returning `nil` means `undefined`; for the explicit canonical value, use
  `E.UndefinedValue`.
- For a JS exception, raise `EJSThrow`; ordinary Pascal exceptions are not
  caught by `try/catch` in JS.
- For JS to receive a meaningful `Error`, pass a JS error value to `EJSThrow`.
  When `Value = nil`, `catch` receives `undefined`, and the text remains in
  `Message`/`LastError`.
- `RegisterFunction` creates a global function with `length = 0`.
- The engine also installs the host extensions `print(...)`, `setTimeout`,
  `setInterval`, `clearTimeout`, `clearInterval`; `fs.*` appears only
  after `EnableFileSystem`. `print` writes UTF-8 to stdout with a newline and
  is not part of ECMAScript.
- `UserData` is not traced by GC; store only non-GC data there or
  protect `TJSValue` via `Protect`.
- Do not call `ProcessDeferred`/`CollectGarbage` from a native callback;
  the engine is busy. A nested `Evaluate` from a callback is a reentrant VM run;
  avoid it unless necessary, and arrange deferred work via
  `PostCall`/`SetTimeout`.

## 5. Value factory

```pascal
function NewNumber(const AValue: Double): TJSValue;
function NewBigInt(const AValue: UnicodeString): TJSValue;
function NewString(const AValue: UnicodeString): TJSValue;
function NewBoolean(const AValue: Boolean): TJSValue;
function NewObject: TJSObject;
function NewArray: TJSArray;
function UndefinedValue: TJSValue; inline;
```

The returned values are subject to the general `Protect` contract.
`NewBigInt` takes a signed decimal string and normalizes it.
`UndefinedValue` does not create a new value: it is the canonical `undefined`
singleton of this engine instance.

## 6. Pascal object API

The engine does not own the Pascal object: the host manages its lifetime. The wrapper is
an ordinary `TJSObject` that lives according to GC rules.

```pascal
type
  TJSHostGetter = function(AObject: TObject): TJSValue of object;
  TJSHostSetter = procedure(AObject: TObject; const AValue: TJSValue) of object;
  TJSHostMethod = function(AObject: TObject; const AThis: TJSValue;
    AArgs: TJSValueList): TJSValue of object;
```

```pascal
function WrapObject(AObject: TObject): TJSObject;
function HasLiveWrapperForObject(AObject: TObject): Boolean;
procedure DetachObject(AWrapper: TJSObject);

procedure BindProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostGetter;
  ASetter: TJSHostSetter = nil; AEnumerable: Boolean = True;
  AConfigurable: Boolean = False);

procedure BindMethod(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; ACallback: TJSHostMethod;
  ALength: Integer = 0);

procedure BindPublished(AWrapper: TJSObject; AObject: TObject);
```

Example:

```pascal
type
  TMyObject = class
  public
    Name: string;
    Value: Integer;
  end;

  TMyAdapter = class
  public
    Engine: TJSEngine;
    function GetName(AObject: TObject): TJSValue;
    procedure SetName(AObject: TObject; const AValue: TJSValue);
    function Add(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
  end;

function TMyAdapter.GetName(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TMyObject(AObject).Name));
end;

procedure TMyAdapter.SetName(AObject: TObject; const AValue: TJSValue);
begin
  TMyObject(AObject).Name := AnsiString(AValue.ToString);
end;

function TMyAdapter.Add(AObject: TObject; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
begin
  Result := Engine.NewNumber(TMyObject(AObject).Value +
    AArgs.ValueAt(0).ToNumber);
end;

Obj := TMyObject.Create;
Wrapper := E.WrapObject(Obj);
E.BindProperty(Wrapper, Obj, 'name', @Adapter.GetName, @Adapter.SetName);
E.BindMethod(Wrapper, Obj, 'add', @Adapter.Add, 1);
E.SetGlobal('myObj', Wrapper);
```

In JS:

```js
myObj.name;
myObj.name = 'new';
myObj.add(10);
```

### Contracts

- **Ownership.** The host must not free the Pascal object while the wrapper or
  an extracted method is reachable from JS. Before freeing, call
  `DetachObject(Wrapper)`: subsequent accesses will yield `TypeError`.
- **`DetachObject` and `UserData`.** `UserData` belongs to native functions
  (`RegisterFunction`/callbacks), not to the wrapper; the engine does not
  trace it, free it, or clear it on `DetachObject`. The owner of
  `UserData` must define its lifecycle itself. `DetachObject`
  only clears the wrapper↔Pascal object link and makes the bindings
  invalid.
- **Wrapper check.** `HasLiveWrapperForObject(Obj)` returns `True` while a
  live, non-detached wrapper exists; `DetachObject` makes it `False`
  immediately. The method does not retain or return the wrapper — use
  `Protect` for retention; see §8.3.13 for a complete example.
- **Methods.** Registered only manually: FPC does not provide portable
  method RTTI.
- **Extracted method.** `var f = myObj.add` keeps the wrapper alive through
  GC tracing of the owner.
- **Descriptors.** Properties are by default `configurable = false`; methods
  are not writable/configurable, so that JS cannot replace the binding.
- **Errors.** Getters/setters/methods must raise `EJSThrow` for JS errors.
- **Threads.** A binding is used in the thread of its `TJSEngine`.

### RTTI: published properties

```pascal
{$M+}
TMyRtti = class
private
  FTitle: string;
  FCount: Integer;
published
  property Title: string read FTitle write FTitle;
  property Count: Integer read FCount write FCount;
end;
{$M-}

E.BindPublished(Wrapper, RttiObject);
```

Simple published properties are supported: Boolean, integers, Float/Double,
string/UnicodeString, enum. Methods are not connected via RTTI: use
`BindMethod`. Complex types (`TDateTime`, records, collections, `TObject`,
`var/out`) should be handled with explicit bindings.

## 7. Garbage collection

```pascal
function Protect(const AValue: TJSValue): Int64;
procedure Unprotect(AToken: Int64);
function CollectGarbage: Int64;
```

Settings and statistics:

```pascal
GCAutoEnabled: Boolean
GCThreshold: Integer
GCCollectionCount: Int64
GCLiveValueCount: Integer
GCLiveEnvCount: Integer
GCProtectedCount: Integer
GCLastCollectedCount: Int64
MemoryLimit: Int64
MemoryUsed: Int64
PeakMemory: Int64
```

- Auto-GC is enabled by default.
- `CollectGarbage` is deferred inside a native callback and an active
  exception.
- **`Protect` contract:** you must not store a `TJSValue` in a Pascal field, a host local
  structure, or a list between `Evaluate` calls without `Protect` or without
  guaranteed reachability from a JS object. Otherwise the value may be
  collected by GC, and access becomes use-after-free. `UserData` does not protect
  the value and is not a GC root.
- After `DetachObject`, the wrapper is no longer linked to the Pascal object; `UserData`
  is not freed or cleared by the engine — the owner must itself determine
  its lifecycle before/after detach.

## 7.1. Debug control of value lifetimes

```pascal
type
  EJSValueLifetimeError = class(Exception);

property DebugValueLifetime: Boolean;
```

- Enable it **before** creating the values you want to check.
- In this mode, unreachable values are not freed but placed in
  quarantine and marked dead. Any access to such a `TJSValue`
  (`ToNumber`/`ToString`/`Protect` etc.) throws
  `EJSValueLifetimeError`.
- This is diagnostics for a forgotten `Protect`: the quarantine keeps values and their
  reachable children, so memory grows. Do not use the mode in production.
- After `Unprotect`, the value may become unreachable again; a repeated
  attempt to use the old pointer will be detected.

## 8. Deferred call queue and timers (M13/M13.4/M17)

The queue is per-engine; the engine does not start background threads. The host itself calls
`ProcessDeferred` in its event loop when the engine is free.

```pascal
function PostCall(const ACallback: TJSValue; const AThis: TJSValue;
  AArgs: TJSValueList): Int64;
function PostMessage(const ACallback, AData: TJSValue): Int64;
function SetTimeout(const ACallback: TJSValue; ADelayMs: Integer;
  AArgs: TJSValueList = nil): Int64;
function SetInterval(const ACallback: TJSValue; AIntervalMs: Integer;
  AArgs: TJSValueList = nil): Int64;
function ClearDeferred(AToken: Int64): Boolean;
function ProcessDeferred(AMaxCalls: Integer = 0;
  AStopOnError: Boolean = False; ANowMs: Int64 = -1): Integer;
function NextDeferredDueMs: Int64;

property DeferredCount: Integer;
property DeferredErrorCount: Int64;
```

- The callback must be a function; the arguments are copied into the record.
- `PostCall`/`SetTimeout` are GC roots until execution/cancellation.
- `ProcessDeferred` executes only ready calls. `ANowMs >= 0` substitutes
  virtual time for tests; `NextDeferredDueMs` returns the absolute time
  of the nearest timer or -1.
- `ClearDeferred` removes a queued timer or cancels the current interval.
- A callback error does not break the queue if `AStopOnError = False`; the text
  is written to `LastError`, the counter — to `DeferredErrorCount`.
- `this` for `SetTimeout`/`SetInterval` is currently `undefined` (in non-strict,
  the callback receives the global object).
- The global JS functions `setTimeout(callback, delay, ...args)`,
  `setInterval(...)`, `clearTimeout(token)`, `clearInterval(token)` are installed; the token —
  a number. Like the Pascal API, they fire only via `ProcessDeferred`.
- `ProcessDeferred` must not be called with active frames/a native call or
  an exception: there will be `EInvalidOp`.
- `PostMessage(callback, data)` is equivalent to a deferred call with a single
  argument `data`; returns a token for `ClearDeferred`.
- **M13.4 / cross-thread:** `PostCall`/`PostMessage` can be called from
  another thread after the callback/this/args have been created and protected
  (`Protect`) in the engine's thread, and the passed `TJSValueList` is no longer
  modified. The queue is protected by a critical section; the other `TJSEngine`
  methods (`Evaluate`, `ProcessDeferred`, debugger, events) still
  must be called only from the thread that owns the engine.

Host event loop scheme (host time in ms Unix epoch is passed explicitly):

```pascal
// HostClockMs — host function: current time in ms Unix epoch.
while True do
begin
  HostNowMs := HostClockMs;
  Due := E.NextDeferredDueMs;
  if Due < 0 then
    Break;
  if Due > HostNowMs then
  begin
    Sleep(Due - HostNowMs);
    // After Sleep the time has changed: otherwise a matured timer would wait
    // for the next event loop iteration.
    HostNowMs := HostClockMs;
  end;
  E.ProcessDeferred(0, False, HostNowMs);
end;
```

`ProcessDeferred` executes only ready records; with `AStopOnError = False`,
an error in one callback does not stop the others. In a real application,
the loop also handles external events and the stop condition.

## 8.1. Execution budgets and cancellation

`Evaluate`/`ExecuteFile`/`ProcessDeferred`/`DebugEvaluate` are synchronous. To
protect the UI thread from `while(true){}` and heavy scripts, budgets are set:

```pascal
type
  EJSBudgetExceeded = class(Exception);

property StepLimit: Int64;      // VM instructions per top-level run, 0 = no limit
property EvalBudget: Int64;     // alias of StepLimit for compatibility with hosts
property TimeLimitMs: Int64;    // milliseconds per top-level run, 0 = no limit
property ExecutionCancelled: Boolean; // read-only
procedure RequestCancel;        // can be called from another thread
procedure ResetCancel;
```

- The budget restarts for each top-level `Evaluate`/`ExecuteFile`/
  `ProcessDeferred`/`DebugEvaluate`; nested functions/eval share it.
- Checks are performed at VM safe points: instructions, backward jumps,
  calls/constructors. When StepLimit/TimeLimit is exceeded or Cancel is set,
  `EJSBudgetExceeded` is thrown; JS `catch` does not intercept it.
- `RequestCancel` is an asynchronous flag: the UI can set it from another thread,
  and the executing thread will receive an exception at the nearest safe point.
  After cancellation, call `ResetCancel` before the next run.
- The budget is not a substitute for an event loop: a long script still occupies
  the thread until the limit triggers. For UI, a worker thread or a small TimeLimitMs is recommended.
- `ProcessDeferred` checks the budget for each callback and does not leave
  the queue in an incorrect state upon cancellation.

### 8.1.1. Memory limit

```pascal
type
  EJSMemoryLimitExceeded = class(Exception);

property MemoryLimit: Int64;  // approximate JS-heap limit in bytes, 0 = no limit
property MemoryUsed: Int64;   // current accounted consumption
property PeakMemory: Int64;   // peak accounted consumption
```

- Values, strings, envs, bindings, object properties, and dense slots of
  Array are accounted for. Bytecode, host allocations, and RTL overhead are not included; the limit
  is approximate, but it prevents a script from growing the JS-heap indefinitely.
- When exceeded, `EJSMemoryLimitExceeded` is thrown; JS `catch` does not
  intercept it. The host can catch the exception, release references, and call
  `CollectGarbage`.
- `MemoryLimit` is set before running a heavy scenario. After the exception,
  `MemoryLimit := 0` is recommended, or increase the limit, then `CollectGarbage`
  and `Evaluate` again.
- The limit is per-engine; multiple `TJSEngine` instances do not share the counter.

## 8.2. Host events → JavaScript

```pascal
function RegisterEventHandler(const AName: UnicodeString;
  const ACallback: TJSValue): Int64;
function UnregisterEventHandler(AToken: Int64): Boolean;
function EmitEvent(const AName: UnicodeString;
  AArgs: TJSValueList = nil): Integer;
procedure ClearEventHandlers;
property EventHandlerCount: Integer;
```

- `RegisterEventHandler` subscribes a JS function to a named event.
  The callback is a GC root until `UnregisterEventHandler`/`ClearEventHandlers`.
- `EmitEvent` synchronously calls the subscribers registered at the moment of
  entry; `this` = `undefined`, arguments are passed as is. Returns the number of
  calls.
- `EmitEvent` is allowed only in the idle state (not in a native callback,
  not while the debugger is paused). Repeated/reentrant emit is prohibited.
- A callback error or budget overrun is propagated to the host; the budget
  applies to the entire `EmitEvent`.
- `UnregisterEventHandler`/`ClearEventHandlers` affect subsequent emits;
  an emit already in progress uses the fixed set of subscribers.

## 8.3. Application integration

Below is a practical embedding scenario: a document, layers, selection, events,
timers, budgets, cancellation, GC, and document closing. The examples are not required to
compile as a single piece: these are templates that must be adapted to the
application model.

### 8.3.1. Basic ownership model

1. **One `TJSEngine` — one document/isolated context.** Do not
   reuse one engine for two documents: global JS variables,
   prototypes, and timers would become shared.
2. **One engine — one thread.** `Evaluate`, `ProcessDeferred`, the debugger,
   `EmitEvent`, and GC are called on the owning thread. `PostCall`/`PostMessage`
   can be called from another thread only after `Protect`ing values.
3. **The engine does not own Pascal objects.** The owner is the application. Before
   freeing an object, call `DetachObject` for its wrapper.
4. **`TJSValue` is not stored in Pascal fields without `Protect`.** Otherwise GC may
   free the value; enable `DebugValueLifetime` to catch such
   errors during development.
5. **JS must not directly modify the document's internal structures.** All
   changes go through registered wrapper methods, so that the application
   controls invariants, undo/redo, and redrawing.

Recommended scheme:

| Layer | Owner | Comment |
|---|---|---|
| Pascal object (`TDocument`, `TLayer`) | application | the engine does not free it |
| JS wrapper (`TJSObject`) | engine GC | the host keeps a `Protect` token if access is needed between calls |
| `TJSValue` in Pascal | host | only under `Protect` or via a JS reference |
| `TJSEngine` | document/session | created and freed together with the document |

### 8.3.2. Minimal Document → JS bridge

```pascal
type
  TLayer = class
  public
    Name: string;
    Visible: Boolean;
    constructor Create(const AName: string);
  end;

  TDocument = class
  public
    Title: string;
    Layers: TList;     // TList stores TLayer; this is not a TJSValue
    Selected: TLayer;
    Modified: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  TDocumentAdapter = class
  public
    Engine: TJSEngine;
    function GetTitle(AObject: TObject): TJSValue;
    procedure SetTitle(AObject: TObject; const AValue: TJSValue);
    function LayerCount(AObject: TObject): TJSValue;
    function AddLayer(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function SelectLayer(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
  end;

constructor TLayer.Create(const AName: string);
begin
  inherited Create;
  Name := AName;
  Visible := True;
end;

constructor TDocument.Create;
begin
  inherited Create;
  Layers := TList.Create;
  Title := 'Untitled';
end;

destructor TDocument.Destroy;
var
  I: Integer;
begin
  for I := 0 to Layers.Count - 1 do
    TLayer(Layers[I]).Free;
  Layers.Free;
  inherited Destroy;
end;

function TDocumentAdapter.GetTitle(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDocument(AObject).Title));
end;

procedure TDocumentAdapter.SetTitle(AObject: TObject;
  const AValue: TJSValue);
begin
  TDocument(AObject).Title := AnsiString(AValue.ToString);
  TDocument(AObject).Modified := True;
end;

function TDocumentAdapter.LayerCount(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(TDocument(AObject).Layers.Count);
end;

function TDocumentAdapter.AddLayer(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  D: TDocument;
  L: TLayer;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: addLayer(name)', nil, 0, 0);
  D := TDocument(AObject);
  L := TLayer.Create(AnsiString(AArgs.ValueAt(0).ToString));
  D.Layers.Add(L);
  D.Modified := True;
  // We return the index, not a Pascal pointer: JS code must not see the address.
  Result := Engine.NewNumber(D.Layers.Count - 1);
end;

function TDocumentAdapter.SelectLayer(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  D: TDocument;
  Index: Integer;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: selectLayer(index)', nil, 0, 0);
  D := TDocument(AObject);
  Index := Trunc(AArgs.ValueAt(0).ToNumber);
  if (Index < 0) or (Index >= D.Layers.Count) then
    raise EJSThrow.Create('RangeError: layer index', nil, 0, 0);
  D.Selected := TLayer(D.Layers[Index]);
  Result := Engine.NewNumber(Index);
end;
```

Setting up the bridge:

```pascal
var
  Doc: TDocument;
  Adapter: TDocumentAdapter;
  Wrapper: TJSObject;
  WrapperToken: Int64;
begin
  Doc := TDocument.Create;
  Adapter := TDocumentAdapter.Create;
  Adapter.Engine := E;
  try
    Wrapper := E.WrapObject(Doc);
    // The token is needed so the host can reliably live until DetachObject/Free.
    WrapperToken := E.Protect(Wrapper);

    E.BindProperty(Wrapper, Doc, 'title',
      @Adapter.GetTitle, @Adapter.SetTitle);
    E.BindProperty(Wrapper, Doc, 'layerCount', @Adapter.LayerCount);
    E.BindMethod(Wrapper, Doc, 'addLayer', @Adapter.AddLayer, 1);
    E.BindMethod(Wrapper, Doc, 'selectLayer', @Adapter.SelectLayer, 1);
    E.SetGlobal('document', Wrapper);

    E.Evaluate(
      'document.title = "Scene";' + #10 +
      'var i = document.addLayer("Background");' + #10 +
      'document.selectLayer(i);' + #10 +
      'document.title + ":" + document.layerCount;', 'document-init');

    E.DetachObject(Wrapper); // only after JS no longer uses the wrapper
    E.Unprotect(WrapperToken);
    Doc.Free;
  finally
    Adapter.Free;
    // E.Free — separately, when the document/session is closed.
  end;
end;
```

In this example, `DocumentAdapter` is a long-lived session object. If
the adapter is freed before the engine, the callbacks become dangling. Keep the
adapter and engine together in a single session object.

### 8.3.3. Complete document session skeleton

```pascal
type
  TDocumentSession = class
  private
    FEngine: TJSEngine;
    FDocument: TDocument;
    FAdapter: TDocumentAdapter;
    FWrappers: TList;       // TJSObject*, protected by tokens below
    FProtectTokens: TList;  // PtrInt
    FTimerTokens: TList;    // Int64 in Pointer
    procedure TrackWrapper(AWrapper: TJSObject);
  public
    constructor Create;
    destructor Destroy; override;
    procedure CloseDocument;
    property Engine: TJSEngine read FEngine;
    property Document: TDocument read FDocument;
  end;

constructor TDocumentSession.Create;
var
  W: TJSObject;
begin
  inherited Create;
  FEngine := TJSEngine.Create;
  FDocument := TDocument.Create;
  FAdapter := TDocumentAdapter.Create;
  FAdapter.Engine := FEngine;
  FWrappers := TList.Create;
  FProtectTokens := TList.Create;
  FTimerTokens := TList.Create;

  W := FEngine.WrapObject(FDocument);
  TrackWrapper(W);
  FEngine.BindProperty(W, FDocument, 'title',
    @FAdapter.GetTitle, @FAdapter.SetTitle);
  FEngine.BindMethod(W, FDocument, 'addLayer', @FAdapter.AddLayer, 1);
  FEngine.BindMethod(W, FDocument, 'selectLayer', @FAdapter.SelectLayer, 1);
  FEngine.SetGlobal('document', W);
end;

procedure TDocumentSession.TrackWrapper(AWrapper: TJSObject);
begin
  FWrappers.Add(Pointer(AWrapper));
  FProtectTokens.Add(Pointer(PtrInt(FEngine.Protect(AWrapper))));
end;

destructor TDocumentSession.Destroy;
begin
  CloseDocument;
  FAdapter.Free;
  FDocument.Free;
  FEngine.Free;
  FTimerTokens.Free;
  FProtectTokens.Free;
  FWrappers.Free;
  inherited Destroy;
end;

procedure TDocumentSession.CloseDocument;
var
  I: Integer;
begin
  // 1. Stop execution if it is still running in a background worker.
  FEngine.RequestCancel;

  // 2. Remove UI → JS subscriptions.
  FEngine.ClearEventHandlers;

  // 3. Cancel known timers. If the tokens were not kept — simply
  //    destroy the engine: the queue will be freed with it.
  for I := 0 to FTimerTokens.Count - 1 do
    FEngine.ClearDeferred(Int64(PtrInt(FTimerTokens[I])));

  // 4. Detach all wrappers; after this, JS references yield TypeError.
  for I := 0 to FWrappers.Count - 1 do
    FEngine.DetachObject(TJSObject(FWrappers[I]));

  // 5. Release the Protect tokens. Only after this can the wrappers be
  //    collected by GC; the engine is still needed for Unprotect.
  for I := 0 to FProtectTokens.Count - 1 do
    FEngine.Unprotect(PtrInt(FProtectTokens[I]));
  FWrappers.Clear;
  FProtectTokens.Clear;
end;
```

The order matters: `TDocument` must not be freed before `DetachObject`.
`Unprotect` must not be called after `TJSEngine.Free`.

### 8.3.4. UI → JavaScript events

```pascal
var
  SelectionSub: Int64;
  Args: TJSValueList;
begin
  SelectionSub := E.RegisterEventHandler('selectionChanged',
    E.Evaluate('(function (index, name) {' + #10 +
      '  // this === undefined; arguments are ordinary JS values' + #10 +
      '  log("selected " + index + ": " + name);' + #10 +
      '})', 'ui-events'));

  // Called from the UI thread when the engine is free.
  Args := TJSValueList.Create;
  try
    Args.AddValue(E.NewNumber(2));
    Args.AddValue(E.NewString('foreground'));
    E.EmitEvent('selectionChanged', Args);
  finally
    Args.Free;
  end;

  E.UnregisterEventHandler(SelectionSub);
end;
```

`EmitEvent` is synchronous: do not call it from inside a native callback or
while the debugger is paused. For asynchronous delivery, use
`PostCall`/`PostMessage` and `ProcessDeferred`.

### 8.3.5. Event loop and timers

```pascal
// Call periodically from the UI loop (for example, from a 10–50 ms timer).
procedure PumpEngine(E: TJSEngine);
var
  NowMs, Due: Int64;
begin
  NowMs := Int64(GetTickCount64);
  Due := E.NextDeferredDueMs;
  if (Due >= 0) and (Due <= NowMs) then
    E.ProcessDeferred(0, False, NowMs)
  else if Due >= 0 then
  begin
    // Do not block the UI: simply return, the next Pump will fire later.
    // Sleep(Due - NowMs) is acceptable only in a separate event-loop thread.
  end;
end;
```

If a blocking loop is needed:

```pascal
while Running do
begin
  NowMs := Int64(GetTickCount64);
  Due := E.NextDeferredDueMs;
  if Due < 0 then
    Break;
  if Due > NowMs then
  begin
    Sleep(Due - NowMs);
    // After Sleep the time has changed: otherwise the matured timer fires only
    // on the next iteration.
    NowMs := Int64(GetTickCount64);
  end;
  E.ProcessDeferred(0, False, NowMs);
end;
```

`ProcessDeferred` executes callbacks outside the queue's critical section. An error
in one callback does not break the queue when `AStopOnError=False`; budget and cancellation
are propagated as `EJSBudgetExceeded`.

### 8.3.6. Budgets, cancellation, and worker thread

```pascal
E.StepLimit := 5000000;   // maximum VM instructions per top-level run
E.TimeLimitMs := 500;     // maximum milliseconds per top-level run
try
  E.Evaluate('while (true) {}', 'budgeted.js');
except
  on Ex: EJSBudgetExceeded do
    Log('script stopped: ' + Ex.Message);
end;
E.StepLimit := 0;
E.TimeLimitMs := 0;
E.ResetCancel;
```

- `StepLimit`/`EvalBudget` and `TimeLimitMs` are set for each top-level
  `Evaluate`/`ExecuteFile`/`ProcessDeferred` callback/`DebugEvaluate`.
- `RequestCancel` can be set from another thread; execution will stop
  at the nearest safe point. After this, call `ResetCancel`.
- If `Evaluate` runs on the UI thread, a Cancel button on the same thread will not
  be processed in time. For interactive cancellation, run the script in a worker thread with
  a separate `TJSEngine`, while the UI thread sets the flag/calls `RequestCancel`.
- For UI ↔ worker exchange, use `PostCall`/`PostMessage`: the callback,
  `this`, and arguments must be created and `Protect`ed on the engine thread;
  the queue is protected by a critical section. Do not call other engine methods from
  the worker thread.
- Results that the worker must return to the UI must not be passed as
  `TJSValue` between different engines. Serialize them into a string/number/host
  structure, or create the values anew in the target engine.

### 8.3.7. Protect and GC diagnostics

```pascal
type
  TScriptHandle = class
  private
    FEngine: TJSEngine;
    FValue: TJSValue;
    FToken: Int64;
  public
    constructor Create(AEngine: TJSEngine; const AValue: TJSValue);
    destructor Destroy; override;
    property Value: TJSValue read FValue;
  end;

constructor TScriptHandle.Create(AEngine: TJSEngine; const AValue: TJSValue);
begin
  inherited Create;
  FEngine := AEngine;
  FValue := AValue;
  FToken := FEngine.Protect(FValue);
end;

destructor TScriptHandle.Destroy;
begin
  FEngine.Unprotect(FToken);
  inherited Destroy;
end;
```

`TScriptHandle` must die before `TJSEngine`. For diagnostics, enable:

```pascal
E.DebugValueLifetime := True; // debug build only
```

After GC, accessing an unprotected `TJSValue` yields `EJSValueLifetimeError`.
The mode keeps freed values in quarantine, so memory grows; do not enable it in
production.

### 8.3.8. Collections and iterators

- To pass a set to JS, create a `TJSArray` and fill it with numbers/
  strings/objects; the engine handles GC and `length` itself.
- For large host collections, do not copy everything unnecessarily: expose `count`,
  `at(index)`, `add(...)`, `remove(index)` methods via `BindMethod`.
- If JS needs `for-of`, return a snapshot in a `TJSArray` or register a
  host method that returns an iterable. Do not hand out the internal `TList` as a
  `TJSValue`.
- Protect `TJSArray`/`TJSValue` stored in host fields with `Protect`.
- User iterables in JS work via `Symbol.iterator`; for a
  host object it is simpler to return a `TJSArray` snapshot if the collection is small.

```pascal
function TDocumentAdapter.GetLayerNames(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  D: TDocument;
  A: TJSArray;
  I: Integer;
begin
  D := TDocument(AObject);
  A := Engine.NewArray;
  for I := 0 to D.Layers.Count - 1 do
    A.Put(IntToStr(I), Engine.NewString(
      UnicodeString(TLayer(D.Layers[I]).Name)), False);
  Result := A;
end;
```

### 8.3.9. Undo/redo and transactions

Keep undo/redo on the host side, not in JS. JS commands must call
transactional methods:

```pascal
function TDocumentAdapter.BeginEdit(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  TDocument(AObject).BeginTransaction;
  Result := Engine.GetGlobal('undefined');
end;

function TDocumentAdapter.EndEdit(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  TDocument(AObject).CommitTransaction;
  Result := Engine.GetGlobal('undefined');
end;
```

In JS:

```js
document.beginEdit();
try {
  document.title = 'New title';
  document.addLayer('Foreground');
} finally {
  document.endEdit();
}
```

Do not allow the script to mutate the undo stack directly. Start a long operation
with `TimeLimitMs`, and pass user cancellation through
`RequestCancel`.

### 8.3.10. Errors and logging

```pascal
try
  E.Evaluate(Source, 'user-script');
except
  on Ex: EJSSyntaxError do
    Log('syntax: ' + Ex.Message);
  on Ex: EJSCompileError do
    Log('compile: ' + Ex.Message);
  on Ex: EJSBudgetExceeded do
    Log('stopped: ' + Ex.Message);
  on Ex: EJSMemoryLimitExceeded do
    Log('memory limit: ' + Ex.Message);
  on Ex: EJSValueLifetimeError do
    Log('host bug: unprotected TJSValue');
  on Ex: EJSThrow do
  begin
    if Ex.Value <> nil then
      Log('js: ' + Ex.Value.ToString)
    else
      Log('js: ' + Ex.Message);
  end;
end;
```

Native callbacks must raise `EJSThrow` for JS errors
(`TypeError`, `RangeError`, etc.), not `Exception`/`Halt`. The
`EJSBudgetExceeded`, `EJSMemoryLimitExceeded`, and `EJSValueLifetimeError` errors are not
intercepted by JS code.

### 8.3.11. File access and security

The file API is disabled by default. Enable it only for trusted
scenarios:

```pascal
E.EnableFileSystem('/path/to/document/sandbox', [fsoRead, fsoWrite]);
```

Paths outside the sandbox root, absolute/`..`/symlink escapes are rejected. Do not enable
`fsoWrite`/`fsoDelete` if the script must not modify data. For
user scripts, restrict `TimeLimitMs`, `StepLimit`, and the set of
host functions.

### 8.3.12. Integration checklist

- [ ] One engine per document; no shared `TJSValue` between engines.
- [ ] All `TJSValue` between calls are under `Protect` or reachable from JS.
- [ ] Wrappers are tracked; `DetachObject` is called before `Free`;
  `HasLiveWrapperForObject` is used to validate/clean the registry.
- [ ] Callback adapters and `TJSEngine` live longer than JS references.
- [ ] Native method errors are `EJSThrow`.
- [ ] `ProcessDeferred` is pumped in the UI/event loop, `NextDeferredDueMs`
  is re-read after `Sleep`.
- [ ] For UI scripts, `TimeLimitMs`/`StepLimit`/`MemoryLimit` are set; Cancel is available.
- [ ] The debugger is disabled in production; `DebugValueLifetime` only in debug.
- [ ] When closing the document: cancel → remove events → cancel timers →
  detach wrappers → unprotect → free engine/objects.
- [ ] For long operations/searches, use a separate worker engine and
  serialized exchange, rather than calling one `TJSEngine` directly from two threads.

### 8.3.13. Checking for a live host wrapper

`TJSEngine.HasLiveWrapperForObject(AObject: TObject): Boolean` answers the
question: "does the engine heap **currently** contain at least one live,
non-detached `TJSHostObject` wrapper that references this Pascal object?".

It is intended for rare host-side ownership checks and registry cleanup. It
deliberately does not return the wrapper or extend its lifetime: a wrapper is an
ordinary `TJSObject` managed by GC, and after a sweep a raw pointer to it may
already be invalid.

#### Exact semantics

| Situation | Result |
|---|---|
| `WrapObject(Doc)` was created and the wrapper is reachable from JS or protected with `Protect` | `True` |
| the wrapper is alive only because an extracted method (`var f = obj.m`) retains its owner | `True` |
| `DetachObject` was called for `Doc` (even if the wrapper itself is still alive) | `False` |
| several wrappers exist for one `Doc`; at least one is live and not detached | `True` |
| all wrappers for `Doc` are detached or GC-collected | `False` |
| `AObject = nil` | `False` |
| a different `TObject` is passed (even if it has its own wrapper) | `False` |
| the wrapper has already been collected by sweep | `False` (it is not in the live list) |
| the wrapper is in the `DebugValueLifetime` quarantine | `False` |

Additional properties:

- no getter/setter/method is called and no JS code is executed;
- the wrapper is not made reachable, the GC graph is not changed, and the call
  does not replace `Protect`;
- `AObject` is not dereferenced: only the pointer value is compared;
- O(N) over live heap values; this is not a hot-path API;
- call it on the owning `TJSEngine` thread, like the rest of the host API.

`HasLiveWrapperForObject` does not replace:

- `Protect`/`Unprotect` — retaining a specific `TJSValue` from GC;
- `DetachObject` — unlinking a Pascal object from its wrapper;
- `DebugValueLifetime` — a diagnostic quarantine;
- `WeakRef`/`FinalizationRegistry` — they do not exist in the engine and are not
  emulated.

#### Complete example: a document registry

Below is a self-contained bridge skeleton. `TDocBridge` keeps a
`TDocument -> wrapper` registry and uses the check to:
1) avoid creating a second wrapper while the old one is alive;
2) close a document safely without dereferencing it after it is freed;
3) drop registry entries whose wrapper has been collected (for unprotected
   entries).

```pascal
uses
  SysUtils, Classes, jscore, jsengine;

type
  TDocument = class
  public
    Title: string;
    Modified: Boolean;
  end;

  TDocEntry = class
  public
    Doc: TDocument;
    Wrapper: TJSObject;   // may become dangling after GC when Token = 0
    Token: Int64;         // 0 = wrapper is not protected
    Active: Boolean;
  end;

  TDocBridge = class
  private
    FEngine: TJSEngine;
    FEntries: TList;
    function FindEntry(ADoc: TDocument): TDocEntry;
    procedure RemoveEntry(AEntry: TDocEntry);
  public
    constructor Create(AEngine: TJSEngine);
    destructor Destroy; override;
    function EnsureWrapper(ADoc: TDocument): TJSObject;
    procedure CloseDocument(ADoc: TDocument);
    procedure RemoveUnreachable;
  end;

constructor TDocBridge.Create(AEngine: TJSEngine);
begin
  inherited Create;
  FEngine := AEngine;
  FEntries := TList.Create;
end;

destructor TDocBridge.Destroy;
var
  I: Integer;
begin
  for I := FEntries.Count - 1 downto 0 do
    RemoveEntry(TDocEntry(FEntries[I]));
  FEntries.Free;
  inherited Destroy;
end;

function TDocBridge.FindEntry(ADoc: TDocument): TDocEntry;
var
  I: Integer;
  E: TDocEntry;
begin
  for I := 0 to FEntries.Count - 1 do
  begin
    E := TDocEntry(FEntries[I]);
    if E.Doc = ADoc then
      Exit(E);
  end;
  Result := nil;
end;

procedure TDocBridge.RemoveEntry(AEntry: TDocEntry);
begin
  if AEntry.Token <> 0 then
  begin
    FEngine.Unprotect(AEntry.Token);
    AEntry.Token := 0;
  end;
  FEntries.Remove(Pointer(AEntry));
  AEntry.Free;
end;

function TDocBridge.EnsureWrapper(ADoc: TDocument): TJSObject;
var
  Entry: TDocEntry;
begin
  if ADoc = nil then
    raise Exception.Create('EnsureWrapper: document is nil');

  Entry := FindEntry(ADoc);
  if Entry <> nil then
  begin
    // A live non-detached wrapper already exists: reuse it.
    if Entry.Active and FEngine.HasLiveWrapperForObject(ADoc) then
      Exit(Entry.Wrapper);

    // The entry is stale: the wrapper was collected or detached. The old
    // pointer may be dangling, so do not dereference it: unprotect first,
    // then create a new wrapper.
    if Entry.Token <> 0 then
    begin
      FEngine.Unprotect(Entry.Token);
      Entry.Token := 0;
    end;
    Entry.Wrapper := nil;
    Entry.Active := False;
  end
  else
  begin
    Entry := TDocEntry.Create;
    Entry.Doc := ADoc;
    FEntries.Add(Entry);
  end;

  Entry.Wrapper := FEngine.WrapObject(ADoc);
  // While the host keeps a pointer, retain the wrapper from GC.
  Entry.Token := FEngine.Protect(Entry.Wrapper);
  Entry.Active := True;
  Result := Entry.Wrapper;
end;

procedure TDocBridge.CloseDocument(ADoc: TDocument);
var
  Entry: TDocEntry;
begin
  Entry := FindEntry(ADoc);
  if Entry = nil then
    Exit;

  // Detach only when the wrapper is still alive. HasLive does not
  // dereference ADoc.
  if FEngine.HasLiveWrapperForObject(ADoc) then
    FEngine.DetachObject(Entry.Wrapper);

  // The wrapper is no longer considered live for this document, even if an
  // extracted JS function keeps it alive until the next GC.
  RemoveEntry(Entry);
end;

procedure TDocBridge.RemoveUnreachable;
var
  I: Integer;
  Entry: TDocEntry;
begin
  // Useful for entries the host deliberately does not protect (Token = 0).
  // When Token <> 0, the wrapper cannot be collected until the token is removed.
  for I := FEntries.Count - 1 downto 0 do
  begin
    Entry := TDocEntry(FEntries[I]);
    if (Entry.Token = 0) and
      (not FEngine.HasLiveWrapperForObject(Entry.Doc)) then
      RemoveEntry(Entry);
  end;
end;
```

#### How it works, step by step

1. **Creation.** `EnsureWrapper(Doc)` calls `WrapObject`, stores the wrapper
   in the registry, and protects it with `Protect`. While the token is alive and
   `DetachObject` has not been called, `HasLiveWrapperForObject(Doc)` returns
   `True`, even if JS no longer references the wrapper.
2. **Re-registration.** If an entry exists but its wrapper was collected,
   the check returns `False`. `EnsureWrapper` removes the stale token (if any),
   clears the potentially dangling pointer, and creates a new wrapper. The old
   wrapper is not resurrected or reused.
3. **Closing a document.** `CloseDocument` first checks for a live wrapper. If
   found, it calls `DetachObject`; afterwards all getters/setters/methods throw
   `TypeError`, and `HasLiveWrapperForObject` immediately returns `False`. Then
   the `Protect` token is removed and the entry is deleted.
4. **Extracted methods.** If a script did `var f = document.open`, `f` keeps
   tracing the owner wrapper and prevents it from disappearing. After
   `DetachObject`, the wrapper is detached, so the check returns `False`; calling
   `f` throws `TypeError`. Once JS drops `f`, GC can collect the wrapper.
5. **Unreachable wrapper without host protection.** If the host did not call
   `Protect` and the only reference was from JS, after JS drops it and
   `CollectGarbage` runs, the check returns `False`. The registry pointer must
   not be dereferenced after that: only compare and clear it.

#### Scenarios and expected results

```pascal
var
  E: TJSEngine;
  Bridge: TDocBridge;
  Doc: TDocument;
  W1, W2: TJSObject;
  Token: Int64;
begin
  E := TJSEngine.Create;
  Bridge := TDocBridge.Create(E);
  Doc := TDocument.Create;
  try
    // 1. Create a wrapper and hand it to JS.
    W1 := Bridge.EnsureWrapper(Doc);
    E.SetGlobal('document', W1);
    Assert(E.HasLiveWrapperForObject(Doc));       // True

    // 2. A second wrapper for the same TObject.
    W2 := E.WrapObject(Doc);
    Token := E.Protect(W2);
    Assert(E.HasLiveWrapperForObject(Doc));       // True: W1/W2 are alive

    // 3. Detach one wrapper: the second one still yields True.
    E.DetachObject(W2);
    Assert(E.HasLiveWrapperForObject(Doc));       // True: W1 is still live

    // 4. Detach the second: no matching wrapper remains.
    E.DetachObject(W1);
    Assert(not E.HasLiveWrapperForObject(Doc));   // False

    E.Unprotect(Token);
    E.SetGlobal('document', E.UndefinedValue);
  finally
    Bridge.Free;
    Doc.Free;
    E.Free;
  end;
end;
```

Combined with `TDocBridge`, `CloseDocument(Doc)` followed by
`RemoveUnreachable` leaves no entries with dead wrappers in the registry.

#### Common mistakes

- **Storing a `TJSObject` without `Protect` and treating the check as a
  guarantee.** GC may run between `HasLiveWrapperForObject` and the next action.
  If the wrapper is needed later, use `Protect` or keep it in the JS graph.
- **Using `HasLiveWrapperForObject` as `WeakRef`.** It gives no destruction
  callback and returns no object. For collection reactions use your own cleanup
  policy (`RemoveUnreachable`) or `DebugValueLifetime` in a debug build.
- **Freeing `TDocument` while its wrapper is alive.** The check does not prevent
  this. Call `DetachObject` first, then free the Pascal object.
- **Checking `AObject` after `Free`.** The method compares only the address, but
  passing an already-freed pointer is a host bug, as in any Pascal code.
- **Assuming `False` means the wrapper was freed.** `False` is also returned for
  a detached wrapper that is still alive and retained by an extracted method.

#### Threads and performance

- Call the method only on the owning `TJSEngine` thread; when using
  `PostCall`/`PostMessage`, run the check after marshalling, on the engine thread.
- O(N) over `LiveValueCount`; for large heaps and frequent calls, cache the
  result in your registry, but do not treat it as a lifetime guarantee.
- The method does not trigger GC and does not change `MemoryUsed`; it can be
  called between `Evaluate` calls, in host callbacks, and while processing
  `ProcessDeferred`.

## 9. Debugger (M14/M57)

The debugger is built into `TJSEngine`; the mode is disabled by default. Enable it:

```pascal
E.DebugEnabled := True;
E.OnDebugPause := @HandlePause;
```

Main capabilities:

```pascal
property DebugEnabled: Boolean;
property DebugPaused: Boolean;
property DebugCurrentSource: UnicodeString;
property DebugCurrentLine: Integer;
property DebugCurrentColumn: Integer;
property DebugBreakOnException: Boolean;
property DebugBreakOnUncaughtException: Boolean;
property DebugBreakOnCall: Boolean;
property DebugBreakOnReturn: Boolean;
property DebugPauseReason: TJSDebugPauseReason;
property DebugCurrentException: TJSValue;
property DebugReturnValue: TJSValue;
property OnDebugPause: TJSDebugEvent;
```

`OnDebugPause` is called synchronously from the VM with the reason `dprBreakpoint`,
`dprStep`, `dprPause`, `dprEntry`, `dprCall`, `dprReturn`, `dprThrow` or
`dprException` (uncaught). Frames and variables are available in the callback; the host
must call `DebugContinue`/`DebugStepInto`/`DebugStepOver`/
`DebugStepOut`/`DebugRunToLine`, otherwise execution continues as after
`DebugContinue`. If `OnDebugPause` is not assigned, the pause ends immediately.

Example handler:

```pascal
procedure TApp.HandlePause(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
begin
  case AReason of
    dprCall:
      WriteLn('call ', AEngine.DebugFrameName(0));
    dprReturn:
      if AEngine.DebugReturnValue <> nil then
        WriteLn('return ', AEngine.DebugReturnValue.ToString)
      else
        WriteLn('return undefined');
    dprThrow, dprException:
      if AEngine.DebugCurrentException <> nil then
        WriteLn('exception ', AEngine.DebugCurrentException.ToString)
      else
        WriteLn('exception <internal>');
  else
    WriteLn('pause at ', AEngine.DebugCurrentLine);
  end;
  AEngine.DebugContinue;
end;
```

The pause reason is also available in `DebugPauseReason`; `DebugBreakOnException`
gives first-chance (`dprThrow`), `DebugBreakOnUncaughtException` — only
uncaught (`dprException`).

| Reason | When it occurs |
|---|---|
| `dprBreakpoint` | line/function breakpoint, including conditional/temporary |
| `dprStep` | step into/over/out or run-to-line |
| `dprPause` | `DebugPause` from the host |
| `dprEntry` | reserved; the current CLI uses `dprPause` |
| `dprCall` | entry into a script function when `DebugBreakOnCall` is set |
| `dprReturn` | return from a script function when `DebugBreakOnReturn` is set |
| `dprThrow` | any throw/VM error when `DebugBreakOnException` is set |
| `dprException` | uncaught throw when `DebugBreakOnUncaughtException` is set |

```pascal
Id := E.SetBreakpoint('app.js', 10, 'i == 3');
E.SetBreakpointEnabled(Id, False);
E.ClearBreakpoint(Id);
E.ClearAllBreakpoints;
E.SetFunctionBreakpoint('foo');
E.DebugPause;
```

- Source/line are compared by the `SourceName` passed to `Evaluate`.
- `SetFunctionBreakpoint` compares `TJSFunctionProto.Name`; anonymous
  functions and arrows have no stable name for such a breakpoint.
- `SetBreakpointEx` sets `IgnoreCount` and `Temporary` (one-shot).
- `DebugSourceText` returns the last text registered for
  `SourceName` (used by the CLI `list`).
- The condition is evaluated in the stopped frame; a condition error causes a pause and
  `LastError`.
- `DebugBreakOnException` stops every `throw`/VM error before unwinding
  (reason `dprThrow`); `DebugBreakOnUncaughtException` — only if there is no catch
  handler in any frame (reason `dprException`).
- `DebugBreakOnCall`/`DebugBreakOnReturn` pause on function entry and before
  return; the return value is available in `DebugReturnValue`, a throw — in
  `DebugCurrentException`.

Stack and variables (index `0` is the current frame):

```pascal
SrcText := E.DebugSourceText('app.js');
N := E.DebugFrameCount;
Name := E.DebugFrameName(0);
Src := E.DebugFrameSource(0);
Line := E.DebugFrameLine(0);
Col := E.DebugFrameColumn(0);
This := E.DebugFrameThis(0);

Count := E.DebugLocalCount(0);
LocalName := E.DebugLocalName(0, I);
LocalValue := E.DebugLocalValue(0, I);
LocalState := E.DebugLocalState(0, I);
V := E.DebugGetVariable('x', 0);
VarState := E.DebugVariableState('x', 0);
E.DebugSetVariable('x', E.NewNumber(42), 0);
V := E.DebugEvaluate('x + this.delta', 0);
P := E.DebugGetVariable('#privateField', 0);
E.DebugSetVariable('#privateField', E.NewNumber(7), 0);
```

- Locals are the own bindings of the frame's current environment; the global
  frame and `with` expose the properties of their object.
- `DebugGetVariable` resolves the name along the frame's environment chain; an unknown
  name returns `undefined`.
- `DebugSetVariable` changes an existing binding; an unknown name gives
  `EArgumentException`. A private name `#x` is looked up in `this` and requires
  the corresponding brand; an unknown/foreign private name gives an exception.
- `DebugLocalValue` for an uninitialized binding returns
  `undefined`; `DebugGetVariable` for an unknown name also gives `undefined`.
  To distinguish them, use `DebugLocalState`/`DebugVariableState`:
  `dvsValue`, `dvsMissing`, `dvsUninitialized` (TDZ/uninitialized
  binding).
- `DebugEvaluate` executes an expression in the environment and `this` of the selected frame;
  the private source→target mapping is imported from the frame's prototype, so
  `this.#x` works in a debug expression inside a class.
- `DebugGetVariable`/`DebugSetVariable` with the name `#x` read/write the private
  storage of the current `this`; `DebugSourceText` returns the registered
  source.
- While `DebugPaused = True`, `Evaluate`, `ProcessDeferred` and `CollectGarbage`
  are forbidden (`EInvalidOp`); values during a pause live until `Continue`, to
  store them afterward — `Protect`.

The CLI debugger (`JScript --debug file.js`) supports `b/d/c/s/n/o/r/bt`,
`info`, `frame n`, `l/locals [frame]`, `list [line]`, `p/log expr`,
`watch/unwatch/watches`, `q`; call/return/throw print the function name,
return/exception value.

Current limitations: the debugger is single-threaded, remote/DAP protocol and
profiler are not implemented; pausing on native exceptions outside the VM is not
implemented.

## 10. File extension (M16/M23)

File operations are not part of ES5 and are absent by default. The host enables them
explicitly and sets the sandbox directory:

```pascal
type
  TJSFileSystemOptions = set of (fsoRead, fsoWrite, fsoCreate, fsoDelete,
    fsoList, fsoMeta);

E.EnableFileSystem('data', [fsoRead, fsoWrite, fsoCreate, fsoMeta]);
// after that the global fs.* is available
E.FileSystemEnabled;      // True
E.FileSystemRoot;         // canonical root
E.DisableFileSystem;
```

After enabling, the synchronous functions are available:

- `fs.readFile(path[, encoding])` / `fs.writeFile(path, data[, encoding])` /
  `fs.appendFile(path, data[, encoding])` — UTF-8 text; other encodings
  are rejected.
- `fs.exists(path)`, `fs.stat(path)` — `stat` returns `size`, `mtime` (ms Unix
  epoch), `isFile`, `isDirectory`.
- `fs.remove(path)`, `fs.rename(old, new)`.
- `fs.mkdir(path)`, `fs.rmdir(path)`, `fs.readDir(path)`.

Paths are relative to `FileSystemRoot`; absolute paths, `..` escapes and Unix symlink escapes
are rejected. `writeFile`/`appendFile` require `fsoWrite`, creating a new file
— also `fsoCreate`; deletion — `fsoDelete`; directory listing — `fsoList`;
`exists/stat` — `fsoMeta`. Errors arrive as JS exceptions (`EJSThrow`).

`EnableFileSystem` can be called again: the old `fs` is detached, the root and
permissions are replaced. After `DisableFileSystem` the global `fs` is removed, and already
retrieved JS methods begin to throw "extension is disabled" (they do not crash
in native code).

Async forms accept a callback as the last argument:

```javascript
fs.readFile('a.txt', function (err, data) { /* err === null on success */ });
fs.writeFile('b.txt', 'x', function (err) {});
fs.stat('b.txt', function (err, st) {});
```

The operation is performed immediately, but the callback is placed in the per-engine deferred queue
and is called only from `ProcessDeferred`. This is an async API by contract, but not
parallel I/O: real worker I/O is not yet implemented.

Limitations of the current version: UTF-8 text without a binary API; on Windows
the symlink check is not implemented. There are no global `require`, `process` or
`readFile/writeFile` outside `fs`.

## 11. Limitations and recommendations

- Do not create `TJSValue` via `TJSValue.Create` directly: use
  `NewNumber/NewString/...`, `UndefinedValue`, or engine values.
- Do not free `TJSValue`/`TJSObject` manually.
- Do not use the internal `TJSHeap`/`jshost` as a stable API.
- One `TJSEngine` — one thread.
- For long-lived JS values in Pascal fields, use `Protect`.
- For Pascal objects, manage the lifetime explicitly and call
  `DetachObject` before freeing.
- Do not rely on the internal private storage/brand names (`$p...$#x`):
  the `#x` syntax is not tied to them, but string access and
  `Object.getOwnPropertyNames` may expose them. This is a diagnostic detail,
  not an API and not a security mechanism.
- The debugger is not a remote server: `OnDebugPause` is synchronous and
  single-threaded. For a UI/network protocol you need your own layer.
- FS async forms do not create background threads: callbacks are executed only
  via `ProcessDeferred` in the host's event loop.
- Local bindings are optimized (`NameId` + sorted-index, a single lookup,
  Reference cache); the public API has not changed. Property lookup,
  global/with and host objects still use string keys; for
  performance-sensitive places, check the profile.
  Reference point of the internal benchmark (`-O1`, development machine): lookup
  of `TJSBindingList` at `N=256` — ~68 ns, `env_get` — ~128 ns, env construction —
  ~72 µs, JS-level `sum N=256` — ~384 ms. This is not an API contract; details —
  `docs/BINDING_LOOKUP_PERFORMANCE.md`.
- Remaining ES5.1 nuances: RegExp has separate legacy/Unicode-case
  limitations; fractional `Number.toString` for radix ≠ 10 is
  implementation-defined and limited to 32 digits; `Date.parse` does not accept
  extended/abbreviated non-ES5 ISO forms.
- Unicode RegExp: UCD 15.1; named backreferences/`$<name>` require the group
  to be declared before the reference (forward references are not resolved);
  `u` and `v` are mutually exclusive; emoji string properties are out of scope.
- `String.prototype.normalize`, `Intl`, `WeakRef`/
  `FinalizationRegistry` and worker threads remain outside the current subset.
- RegExp: simple quantifiers (`a*`, `.*`, `[^z]*`, ...) are iterative and
  match 10^5+ code units. Complex grouped/alternation/lookbehind patterns are
  protected by per-match depth/step limits and throw a catchable
  `RangeError: regular expression too complex` instead of overflowing the
  stack. Full explicit-stack rework for 10^6 code units remains a separate
  spike; see `ARCHITECTURE.md` §24.5.
