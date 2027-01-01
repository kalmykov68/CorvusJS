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
  reverse-order disposal, `SuppressedError`, `for (using ...)`/
  `for (using ... of ...)`, rejection of destructuring in `using`, and
  `DisposableStack`/`AsyncDisposableStack`;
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
- ES2019–ES2026 library: `globalThis`, `Array.fromAsync`, `Array.at/findLast/findLastIndex/
  flat/flatMap/toSorted/toReversed/toSpliced/with`, `Object.fromEntries/
  hasOwn/groupBy`, `Map.groupBy`, `String.at/trimStart/trimEnd/replaceAll/
  matchAll/isWellFormed/toWellFormed`, `Symbol.matchAll`, Iterator helpers,
  `RegExp.escape`, `Error.cause/isError`, `AggregateError`, `Math.f16round/
  sumPrecise`, `Promise.finally/allSettled/any/withResolvers/try`, Set methods,
  Map/WeakMap `getOrInsert*`, well-formed JSON, `String.fromCodePoint` and RegExp `s`/named groups/
  lookbehind/`d`, `u`/`v`, `\p{...}`/`\P{...}`, duplicate named groups,
  inline modifiers and Symbol dispatch;
- top-level await in ES2015 modules: module evaluation returns a
  Promise<namespace>; continuation runs through microtasks/`ProcessDeferred`;
- dynamic `import()`/`import.meta`: Promise<namespace>, referrer,
  rejected Promises for load/link/eval failures, and host-populated metadata;
- import attributes/JSON modules: `with { type: "json" }`, dynamic
  options, and a JSON value as the default export;
- `0b…`/`0o…`, `**`/`**=` operators, RegExp `y` flag (`sticky`/`flags`);
- `BigInt` (literals, arithmetic/comparison/bitwise, `asIntN`/`asUintN`);
- `ArrayBuffer`, `DataView`, and typed arrays, including `BigInt64Array`/
  `BigUint64Array`, `Float16Array`, base64/hex `Uint8Array` methods, and
  resizable/transferable buffers;
- `Proxy`/`Proxy.revocable`: full trap set and Test262 invariant matrix;
- `WeakRef`/`FinalizationRegistry`: weak targets, held values, unregister
  tokens, and cleanup callbacks at idle boundaries;
- host-driven worker runtime: `TJSWorker`/`TJSWorkerManager`, structured
  clone, and ArrayBuffer transfer;
- fixed-length and growable `SharedArrayBuffer` and `Atomics` (including `waitAsync`);
- host thread wrapper `TJSEngineRunner` (separate `TThread`, `Poll`/`OnEvent`,
  `rrText`/`rrClone`/`rrBoth`, `Cancel`/`Pause`, modules/top-level await);
- `String.prototype.normalize` and practical `Intl`
  (en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY; programmatic locale parameters, JSON,
  `IntlDefaultLocale`, practical JS options, plural/collation metadata for
  JSON/programmatic locales, and `currencyDisplay:"name"`); extended
  stub-compatible `Intl` API (`Locale`, `RelativeTimeFormat`, `ListFormat`,
  `DisplayNames`, `Segmenter` with `Segments`/`containing`, `DurationFormat`,
  `supportedValuesOf`, `__corvusStub`, `PluralRules.selectRange`,
  `NumberFormat`/`DateTimeFormat` extensions on en-US data; §7.5);
- RegExp legacy statics (`RegExp.input`/`lastMatch`/`leftContext`/
  `rightContext`/`lastParen`/`$1..$9` and accessor aliases `$&`, `` $` ``, `$'`,
  `$_`, `$+`), Annex B HTML comments in Script goal, and source retention for
  `Function.prototype.toString`;
- host tooling: per-engine `console` (`log/info/warn/error/debug` via `print`),
  runtime profiler (`StartProfiler`/sampling callback), a Source Map v3
  registry (`RegisterSourceMap`/`MapSourceLocation*`/`MapStackString`), and
  `HeapSnapshotJSON`; details in §8.6.

The following are **not yet implemented**: browser `Worker`
global/`importScripts` and immutable ArrayBuffer. Full CLDR/Intl is not on
the plan: the built-in locales plus programmatic parameters/JSON are
sufficient; remaining accepted debt is listed in §11 and `ARCHITECTURE.md`
§24.10. ES2015 modules
(`import`/`export`) and top-level await are implemented; current status and
plan are in `ARCHITECTURE.md` §24.10. Detailed examples for every feature
group (with comments and expected results) are in §12.

`FinalizationRegistry` cleanup callbacks never run inside `CollectGarbage`:
the engine runs them at idle boundaries after `Evaluate`/`ProcessDeferred`
and after an explicit `TJSEngine.CollectGarbage`. A callback error goes to
`LastError` and does not block remaining jobs; `EJSBudgetExceeded` is
propagated to the host.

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

### Minimal safe embedding recipe

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // Set budgets before running untrusted/heavy code.
    E.StepLimit := 1_000_000;
    E.TimeLimitMs := 100;
    E.MemoryLimit := 32 * 1024 * 1024;

    E.RegisterFunction('hostLog', @THost.Log, nil);

    try
      V := E.Evaluate(UserScript, 'user.js');
      // V is valid until the next Evaluate/GC. Use Protect to keep it (§3).
      // ... use V ...
    except
      on Ex: EJSThrow do
        LogJS(E.LastError, E.LastErrorSource, E.LastErrorLine, E.LastErrorColumn);
      on Ex: EJSBudgetExceeded do
        begin LogBudget(Ex.Message); E.ResetCancel; end;
      on Ex: EJSMemoryLimitExceeded do
        begin
          E.MemoryLimit := 0; // or raise the limit
          E.CollectGarbage;
          LogMemory(Ex.Message);
        end;
      on Ex: Exception do
        LogHost(Ex.Message);
    end;

    // Timers/Promise microtasks/finalization cleanup are host-driven at idle.
    E.ProcessDeferred;
  finally
    E.Free; // releases heap/realms/prototypes of this instance
  end;
end;
```

Contract: `TJSEngine` is not thread-safe; call its API from the owning thread.
Do not store `TJSValue` in Pascal fields/containers without `Protect` or JS
reachability. The core has no background threads: timers and deferred callbacks
run only via `ProcessDeferred`.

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
- Raw coordinates of the last error: `LastErrorSource`, `LastErrorLine`,
  `LastErrorColumn`; mapped coordinates: `LastErrorMappedSource`,
  `LastErrorMappedLine`, `LastErrorMappedColumn` (§8.6).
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

`ExecuteFile` example with a UTF-8 source file and a Pascal access error:

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // The path is UTF-8; the content is read as UTF-8 and compiled with
    // SourceName equal to the file name.
    V := E.ExecuteFile('scripts/app.js');

    // The completion value of the last expression is preserved; undefined
    // is the normal result of a script without an expression.
    if not V.IsUndefined then
      WriteLn('result: ', V.ToString);

    // JS errors are caught as typed exceptions, while file-system errors
    // remain ordinary Pascal IO exceptions.
    try
      E.ExecuteFile('scripts/missing.js');
    except
      on Ex: EFOpenError do
        WriteLn('cannot read script: ', Ex.Message);
    end;
  finally
    E.Free;
  end;
end;
```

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
- `import.meta` is a stable null-prototype object created before module
  execution. It is empty by default; no fields are required. The host normally
  populates it in `OnModuleImportMeta` (for example, `url` from the canonical
  specifier, `resolve`, and custom metadata fields); the module may also write
  to it.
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

Example: a complete host bridge (static/dynamic imports, a JSON module,
top-level await, and `import.meta` population):

```pascal
type
  TModuleHost = class
  public
    Engine: TJSEngine;
    procedure Resolve(AEngine: TJSEngine; const ASpecifier, AReferrer:
      UnicodeString; var AResolved: UnicodeString);
    procedure Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      var ASource: UnicodeString; var AFound: Boolean);
    procedure ImportMeta(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      AMeta: TJSValue);
  end;

procedure TModuleHost.Resolve(AEngine: TJSEngine; const ASpecifier,
  AReferrer: UnicodeString; var AResolved: UnicodeString);
begin
  // A real application normalizes paths and enforces its sandbox here.
  AResolved := ASpecifier;
end;

procedure TModuleHost.Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
  var ASource: UnicodeString; var AFound: Boolean);
begin
  // The host decides where source text comes from. Return only allowed
  // modules; AFound=False turns the import into a load error.
  AFound := True;
  if ASpecifier = 'app.js' then
    ASource := 'export const answer = 42;'
  else if ASpecifier = 'data.json' then
    ASource := '{"bonus": 5}'
  else if ASpecifier = 'async.js' then
    ASource := 'export const value = 3;'
  else
    AFound := False;
end;

procedure TModuleHost.ImportMeta(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; AMeta: TJSValue);
begin
  // import.meta is empty by default. Fill fields once per module; values must
  // belong to this engine instance.
  TJSObject(AMeta).DefineDataProperty('url',
    AEngine.NewString('app://modules/' + ASpecifier), True, True, True);
  TJSObject(AMeta).DefineDataProperty('hostTag',
    AEngine.NewString('host'), True, True, True);
end;

E.OnModuleResolve := @Host.Resolve;
E.OnModuleLoad := @Host.Load;
E.OnModuleImportMeta := @Host.ImportMeta;

// main.js: a static import, a JSON module with import attributes, a dynamic
// import, a live binding, and top-level await. EvaluateModule returns a JS
// Promise, so the namespace is observed through then/catch, not synchronously.
E.EvaluateModule(
  'import {answer} from "app.js";' +
  'import data from "data.json" with { type: "json" };' +
  'const extra = await import("async.js");' +
  'const delayed = await Promise.resolve(10);' +
  'export const result = answer + delayed + data.bonus + extra.value;' +
  'export const metaUrl = import.meta.url;' +
  'export const metaTag = import.meta.hostTag;',
  'main.js');
// The host subscribes to P.then/P.catch exactly as for a normal Promise: after
// settlement the namespace has result/metaUrl/metaTag. If the graph waits for
// an external Promise, continue it through E.ProcessDeferred.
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

**When `Protect` is required:**

| Situation | Protect |
|---|---|
| `TJSValue` is stored in a Pascal field/record/container across engine calls | Yes |
| Value must survive `Evaluate`/`ExecuteFile`/`ProcessDeferred`/`CollectGarbage` | Yes |
| `TJSValue` is stored in host `UserData`/external structure | Yes |
| Value is created on the owning thread and later posted via `PostCall`/`PostMessage` from another thread | Yes (protect before posting; do not mutate the args list) |
| Value is used only inside the current native callback/current expression | No |
| Value is reachable from JS (global, object property, array element, closure) | No, while reachable |

Wrong (use-after-free after GC/next Evaluate):

```pascal
Saved := E.Evaluate('({x:1})', 'bad.js'); // not protected
E.CollectGarbage;
WriteLn(Saved.AsObject.GetProperty('x').ToNumber); // forbidden
```

Right:

```pascal
Saved := E.Evaluate('({x:1})', 'ok.js');
Token := E.Protect(Saved);
try
  E.CollectGarbage;
  WriteLn(Saved.AsObject.GetProperty('x').ToNumber);
finally
  E.Unprotect(Token);
end;
```

Also: `DebugValueLifetime := True` (before creating checked values) turns
use-after-free into `EJSValueLifetimeError` (§7.1).

## 4. Global values and functions

```pascal
function GetGlobal(const AName: UnicodeString): TJSValue;
procedure SetGlobal(const AName: UnicodeString; const AValue: TJSValue);
```

```pascal
property Global: TJSObject; // read-only

E.SetGlobal('answer', E.NewNumber(42));
```

`Global` is the same object as `globalThis`/the JS global scope. Normally use
`GetGlobal`/`SetGlobal`; direct access is useful for enumerating properties,
`defineProperty`, or passing the global object to native APIs. Values added to
`Global` live until the property is removed or the engine is destroyed; they do
not need `Protect` while they remain reachable from JS.

```pascal
var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    // Add an ordinary property of the global object; JS sees it immediately.
    E.Global.Put('hostVersion', E.NewString('1.4.0'), False);

    // Enumeration sees global var/function declarations and host properties.
    WriteLn(E.Evaluate(
      'Object.keys(globalThis).indexOf("hostVersion") >= 0', 'global.js')
      .ToBoolean);

    // Property deletion is visible to both sides as well.
    E.Global.DeleteProperty('hostVersion', False);
    WriteLn(E.Evaluate('typeof hostVersion', 'global.js').ToString); // undefined
  finally
    E.Free;
  end;
end;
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

## 4a. Multiple realms (TJSRealm)

```pascal
type
  TJSRealm = jscore.TJSRealm; // re-exported by jsengine

function CreateRealm: TJSRealm;
function RealmGlobal(ARealm: TJSRealm): TJSObject;
function EvaluateInRealm(ARealm: TJSRealm;
  const ASource, ASourceName: UnicodeString): TJSValue;
function EvaluateModuleInRealm(ARealm: TJSRealm;
  const ASource, ASpecifier: UnicodeString): TJSValue;
procedure RegisterFunctionInRealm(ARealm: TJSRealm;
  const AName: UnicodeString; ACallback: TJSFunctionCallback;
  AUserData: Pointer = nil);
procedure SetRealmGlobalValue(ARealm: TJSRealm;
  const AName: UnicodeString; AValue: TJSValue);
function NewIsHTMLDDAFunctionInRealm(ARealm: TJSRealm): TJSFunction;
```

`CreateRealm` creates a real separate ECMAScript realm in the same heap: its
own `global`, global environment and full standard intrinsic set (Object,
Function, Array, String, Number, BigInt, Boolean, Symbol, RegExp, Date, Error
types, Promise, Map/Set/WeakMap/WeakSet, typed arrays, Intl, Iterator/async,
DisposableStack, etc.). Well-known symbols and `Symbol.for` are shared per
agent; `Symbol`/`Symbol.prototype` are per realm. A realm lives until
`TJSEngine.Destroy` and is a GC root.

`Global`, `Evaluate`, `EvaluateModule`, `GetGlobal`, `SetGlobal` and
`RegisterFunction` keep using the primary realm. Use `RealmGlobal`,
`EvaluateInRealm`, `EvaluateModuleInRealm`, `RegisterFunctionInRealm` and
`SetRealmGlobalValue` for another realm. `EvaluateInRealm` compiles/executes a
script in that realm's global env; errors, non-strict `this`, direct/indirect
`eval` and the Function constructors use the realm of the running code/function.
Test262 `$262.createRealm` is built on this API. `ShadowRealm` is not part of
the public API; realms are not individually destroyed before engine shutdown.

Standard intrinsics exist in every realm; host extensions (timers, `console`,
`fs`) stay on the primary realm and can be installed on another realm with
`RegisterFunctionInRealm`/`SetRealmGlobalValue`. The host-defined `print` is
present in every realm.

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

Example:

```pascal
var
  E: TJSEngine;
  N, B, S, BooleanValue, O, A, U: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // A JS number (Double), suitable for ordinary numeric APIs.
    N := E.NewNumber(3.14);

    // A BigInt is built from a signed decimal string. This is useful when
    // the value cannot be represented exactly by Double.
    B := E.NewBigInt('-9007199254740993');

    // A JS string; the engine stores it as UTF-16 internally.
    S := E.NewString('hello');

    // A JS boolean. Passing BooleanFalse through a TJSValue keeps JS semantics.
    BooleanValue := E.NewBoolean(False);

    // A plain JS object and array. Use Put/DefineDataProperty to fill them.
    O := E.NewObject;
    O.Put('answer', E.NewNumber(42), False); // False: do not throw here
    A := E.NewArray;
    A.Put('0', S, False);

    // The canonical undefined of this engine: not nil and not a new object.
    U := E.UndefinedValue;

    // Publish the values to JS. Values stored across Evaluate calls need
    // Protect (see section 7); here they stay reachable from global bindings.
    E.SetGlobal('n', N);
    E.SetGlobal('b', B);
    E.SetGlobal('flag', BooleanValue);
    E.SetGlobal('obj', O);
    E.SetGlobal('arr', A);
    E.SetGlobal('u', U);

    // Verify the types on the JS side.
    WriteLn(E.Evaluate('typeof n', 'types.js').ToString);       // number
    WriteLn(E.Evaluate('typeof b', 'types.js').ToString);       // bigint
    WriteLn(E.Evaluate('flag === false', 'types.js').ToBoolean); // TRUE
    WriteLn(E.Evaluate('obj.answer', 'types.js').ToNumber);     // 42
    WriteLn(E.Evaluate('arr[0]', 'types.js').ToString);         // hello
    WriteLn(E.Evaluate('u === undefined', 'types.js').ToBoolean); // TRUE
  finally
    // All values belong to the engine heap and are released with the engine.
    E.Free;
  end;
end;
```

## 6. Pascal object API

The engine does not own the Pascal object: the host manages its lifetime. The wrapper is
an ordinary `TJSObject` that lives according to GC rules.

```pascal
type
  TJSHostGetter = function(AObject: TObject): TJSValue of object;
  TJSHostSetter = procedure(AObject: TObject; const AValue: TJSValue) of object;
  TJSHostMethod = function(AObject: TObject; const AThis: TJSValue;
    AArgs: TJSValueList): TJSValue of object;
  TJSHostIndexedGetter = function(AObject: TObject;
    const AIndex: TJSValue): TJSValue of object;
  TJSHostIndexedSetter = procedure(AObject: TObject; const AIndex,
    AValue: TJSValue) of object;
```

```pascal
function WrapObject(AObject: TObject): TJSObject;
function HasLiveWrapperForObject(AObject: TObject): Boolean;
procedure DetachObject(AWrapper: TJSObject);
function DetachHostObject(AObject: TObject): Boolean;

procedure BindProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostGetter;
  ASetter: TJSHostSetter = nil; AEnumerable: Boolean = True;
  AConfigurable: Boolean = False);

procedure BindMethod(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; ACallback: TJSHostMethod;
  ALength: Integer = 0);

procedure BindIndexedProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostIndexedGetter;
  ASetter: TJSHostIndexedSetter = nil);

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
  `DetachObject(Wrapper)` or `DetachHostObject(Obj)`: subsequent accesses will
  yield `TypeError`.
- **Wrapper cache.** The engine keeps a per-engine weak `TObject -> TJSObject`
  cache. `WrapObject(Obj)` returns an existing live non-detached wrapper or
  creates a new one; wrappers follow ordinary GC rules and are not retained by
  the cache. `HasLiveWrapperForObject(Obj)` checks the cache;
  `DetachObject(Wrapper)` removes the entry, while `DetachHostObject(Obj)`
  finds and detaches a live wrapper by Pascal object and returns `True`/`False`.
  If the host stores a wrapper pointer in a Pascal field between calls, it still
  needs `Protect`/`Unprotect`; use `DetachHostObject(Obj)` before freeing the
  Pascal object.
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

### Lazy resolution of unknown identifiers and properties

If JS accesses a name absent from environments and the global object, a host
can create a Pascal object wrapper on demand through
`TJSEngine.OnResolveUnknownIdentifier`. Missing ordinary properties of a host
wrapper are resolved with `TJSEngine.OnResolveUnknownProperty`, and indexed
Pascal properties are bound with `BindIndexedProperty` (syntax
`obj.Name[index]`). See §13 and §13.7 for the hooks, wrapper cache, semantics,
callback contracts, limitations, and examples. Together these mechanisms allow
a DOM-like API for user scripts: node wrappers are created on demand while
walking `document.body.children[0]` instead of being registered upfront; a
complete DOM bridge and script example is in §8.3.14.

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

- Auto-GC is enabled by default (`GCAutoEnabled=True`); it runs by threshold
  (`GCThreshold`/adaptive growth after sweep).
- Manual `CollectGarbage` is allowed in idle state. Auto-GC is forbidden/ineffective
  inside native callbacks, during an active exception, during sweep, and while
  VM/debugger collection is suppressed or paused (`CanCollect`).
- GC roots: globals/realms and intrinsics, `Protect` list, VM stack, active
  frames (`This/Env/VarEnv/args/slots`), microtask queue, deferred queue,
  pending finalization jobs, well-known symbols/Symbol.for, engine internal roots.
  `UserData` and external Pascal pointers are **not traced**.
- **`Protect` contract:** do not store a `TJSValue` in a Pascal field, host local
  structure, or list across `Evaluate` calls without `Protect` or guaranteed JS
  reachability. Otherwise it may be collected and access becomes use-after-free.
- Monitoring: `GC*`, `MemoryUsed/PeakMemory/MemoryLimit`, `HeapSnapshotJSON`.
- After `DetachObject`, the wrapper is no longer linked to the Pascal object; `UserData`
  is not freed or cleared by the engine — the owner determines its lifecycle.

Example: configuring and reading GC statistics:

```pascal
var
  E: TJSEngine;
  Token: Int64;
  Freed: Int64;
begin
  E := TJSEngine.Create;
  try
    // Disable automatic collection so the effect of explicit CollectGarbage is visible.
    E.GCAutoEnabled := False;
    // The automatic-collection threshold applies only while GCAutoEnabled is
    // True; the value is workload-specific.
    E.GCThreshold := 4096;
    E.Evaluate(
      'var garbage = [];' +
      'for (var i = 0; i < 1000; i++) garbage.push({i: i});' +
      'garbage = null;',
      'gc-stats.js');

    // Keep one value alive across GC; a protected value must not disappear.
    Token := E.Protect(E.NewString('kept'));

    WriteLn('live before: ', E.GCLiveValueCount,
      ' envs: ', E.GCLiveEnvCount,
      ' protected: ', E.GCProtectedCount);
    Freed := E.CollectGarbage; // returns the number of freed values
    WriteLn('freed: ', Freed,
      ' collections: ', E.GCCollectionCount,
      ' last collected: ', E.GCLastCollectedCount);
    WriteLn('live after: ', E.GCLiveValueCount,
      ' used: ', E.MemoryUsed,
      ' peak: ', E.PeakMemory);

    // Restore automatic collection and release the protection; after Unprotect
    // the value may be collected at the next GC boundary.
    E.Unprotect(Token);
    E.GCAutoEnabled := True;
  finally
    E.Free;
  end;
end;
```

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

## 7.2. WeakRef and FinalizationRegistry

`WeakRef` and `FinalizationRegistry` live in the engine heap; the host never
receives pointers to their internal cells. GC behavior is observable only after
`CollectGarbage` (or automatic collection), so the examples use explicit
collection.

### WeakRef

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // The target is retained only by the WeakRef.
    E.Evaluate(
      'var wrTarget = {id: 7};' +
      'var wr = new WeakRef(wrTarget);' +
      'wrTarget = null; 1;', 'weakref.js');
    E.CollectGarbage;
    V := E.Evaluate('wr.deref() === undefined;', 'weakref-check');
    if not V.ToBoolean then
      raise Exception.Create('WeakRef target was not collected');

    // The target is retained by the strong reference kept.
    E.Evaluate(
      'var kept = {id: 8};' +
      'var wrKept = new WeakRef(kept); 1;', 'weakref-strong.js');
    E.CollectGarbage;
    V := E.Evaluate('wrKept.deref() === kept;', 'weakref-strong-check');
    if not V.ToBoolean then
      raise Exception.Create('WeakRef lost a strongly reachable target');
  finally
    E.Free;
  end;
end;
```

- `deref()` returns the target or `undefined`; a target returned by `deref()`
  is additionally retained until the end of the current idle boundary
  (KeepDuringJob).
- Symbol values are collected by GC (identity is preserved through symbolic
  property-map keys); a WeakRef to a symbol clears after strong references are
  lost.
- Do not retain a `TJSValue` target in a Pascal field without `Protect`: that
  is an ordinary strong host reference, not a WeakRef.

### FinalizationRegistry

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    E.Evaluate(
      'var finHits = 0, finLast = 0;' +
      'var finReg = new FinalizationRegistry(function(v) {' +
      '  finHits++; finLast = v;' +
      '});' +
      '(function(){ var t = {id: 1}; finReg.register(t, 42); })(); 1;',
      'finalization.js');
    E.CollectGarbage; // the cleanup callback runs after sweep
    V := E.Evaluate('finHits + ":" + finLast;', 'finalization-check');
    if V.ToString <> '1:42' then
      raise Exception.Create('FinalizationRegistry callback failed');

    // unregister before the target is collected
    E.Evaluate(
      'var finToken = {};' +
      'var finTarget = {};' +
      'finReg.register(finTarget, 99, finToken);' +
      'finTarget = null; 1;', 'finalization-unregister.js');
    V := E.Evaluate('finReg.unregister(finToken);', 'unregister');
    if not V.ToBoolean then
      raise Exception.Create('unregister returned false');
    E.CollectGarbage;
    V := E.Evaluate('finLast;', 'finalization-unregister-check');
    if V.NumberValue <> 42 then
      raise Exception.Create('unregistered target was finalized');
  finally
    E.Free;
  end;
end;
```

- The cleanup callback receives `heldValue` and has `this === undefined`; a
  callback error goes to `LastError` and does not stop the remaining cleanup
  jobs.
- `CollectGarbage` never invokes the callback inside GC itself: the engine
  drains the queue at an idle boundary after collection. An explicit
  `TJSEngine.CollectGarbage` is such a boundary.
- If the target remains reachable, no callback is invoked. `unregister`
  removes all cells with the same token; the token must be an object or a
  non-registered symbol.

## 7.3. SharedArrayBuffer and Atomics

`SharedArrayBuffer` stores bytes in a refcounted backing store that can be
shared between engines in one worker runtime. Ordinary typed arrays and
DataView work as views; `Atomics` performs atomic operations on integer views.
Fixed-length and growable SAB are supported (`grow`, `maxByteLength`,
length-tracking views), including Atomics on growable SAB.

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    E.Evaluate(
      'var sab = new SharedArrayBuffer(16);' +
      'var view = new Int32Array(sab); 1;', 'sab.js');

    V := E.Evaluate(
      'Atomics.store(view, 0, 41);' +
      'Atomics.add(view, 0, 1);' +
      'Atomics.load(view, 0);', 'atomics.js');
    if V.NumberValue <> 42 then
      raise Exception.Create('Atomics result mismatch');

    V := E.Evaluate(
      'var copy = sab.slice(0, 8);' +
      'copy.byteLength;', 'sab-slice.js');
    if V.NumberValue <> 8 then
      raise Exception.Create('SharedArrayBuffer.slice mismatch');

    // waitAsync does not block the thread; notify wakes the waiter.
    E.Evaluate(
      'var waited = null;' +
      'var wa = Atomics.waitAsync(view, 0, 42, 1000);' +
      'wa.value.then(function(v){ waited = v; }); 1;', 'wait-async.js');
    E.Evaluate('Atomics.notify(view, 0, 1); 1;', 'notify.js');
    V := E.Evaluate('waited;', 'wait-result.js');
    if V.ToString <> 'ok' then
      raise Exception.Create('Atomics.waitAsync did not resolve');
  finally
    E.Free;
  end;
end;
```

- `Atomics.wait` is blocking. It is rejected by default on the main/UI thread
  (`TypeError`); the worker enables `AtomicsWaitAllowed` automatically. Use
  `Atomics.waitAsync` on the main thread.
- `Atomics.waitAsync` returns `{async, value}`: with `async=false`, `value` is
  the string `'not-equal'`/`'timed-out'`; with `async=true`, it is a Promise
  resolving to `'ok'`/`'timed-out'`. The engine settles it from
  `DrainMicrotasks`; the host must pump `ProcessDeferred`/`Evaluate`.
- `Atomics.notify` returns `0` for a non-shared ArrayBuffer; for a shared view
  it wakes up to `count` waiters (all by default).
- SAB uses a shared backing store: structured clone in `TJSWorker` transfers
  a reference to the store, not a byte copy. SAB is rejected in transfer lists.
- `SharedArrayBuffer.slice` creates a new SAB copy via
  `constructor[Symbol.species]` (default `SharedArrayBuffer`) and validates the
  shared type, identity, and minimum result length. Fixed-length
  `maxByteLength`/`growable` are available; `grow(newLength)` grows the
  store, auto-length typed arrays/DataView track it, and Atomics works after
  growth.

Blocking `Atomics.wait` is controlled by a public property:

```pascal
property AtomicsWaitAllowed: Boolean; // default False on a main/host thread
```

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    E.Evaluate(
      'var sab = new SharedArrayBuffer(4);' +
      'var view = new Int32Array(sab);' +
      'Atomics.store(view, 0, 0); 1;', 'wait-policy.js');

    // Keep this False on an ordinary UI/main thread: Atomics.wait throws
    // TypeError and the event loop is not blocked.
    E.AtomicsWaitAllowed := False;
    try
      E.Evaluate('Atomics.wait(view, 0, 1, 10);', 'wait-main.js');
    except
      on Ex: EJSThrow do
        WriteLn('main thread: ', Ex.Value.ToString);
    end;

    // Only when this TJSEngine really runs on a dedicated worker thread may
    // blocking wait be enabled. TJSWorker does this automatically; manual
    // enabling is needed only for a custom host thread.
    E.AtomicsWaitAllowed := True;
    V := E.Evaluate(
      'var started = Date.now();' +
      'var result = Atomics.wait(view, 0, 1, 10);' + // wait until timeout
      'result + ":" + (Date.now() - started >= 0);',
      'wait-worker.js');
    WriteLn(V.ToString);
  finally
    E.Free;
  end;
end;
```

## 7.4. String.prototype.normalize

`normalize` supports NFC/NFD/NFKC/NFKD (NFC by default) on generated Unicode
15.0.0 tables. Hangul is handled algorithmically.

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    V := E.Evaluate(
      '"e\\u0301".normalize("NFC").charCodeAt(0).toString(16);',
      'normalize.js');
    if V.ToString <> 'e9' then
      raise Exception.Create('NFC mismatch');

    V := E.Evaluate(
      '"\\u00e9".normalize("NFD").length;', 'normalize-nfd.js');
    if V.NumberValue <> 2 then
      raise Exception.Create('NFD mismatch');
  finally
    E.Free;
  end;
end;
```

- An invalid form raises `RangeError`; a Symbol in `form`/`this` raises
  `TypeError`.
- The tables are generated by `scripts/gen_unicode_normalize.py`; Unicode 15.1
  requires regenerating them.

## 7.5. Intl (practical subset + extended stub API)

Supported: `Intl.getCanonicalLocales`, `Intl.NumberFormat`,
`Intl.DateTimeFormat`, `Intl.Collator`, and `Intl.PluralRules`, plus an
extended stub-compatible API: `Intl.Locale`, `Intl.RelativeTimeFormat`,
`Intl.ListFormat`, `Intl.DisplayNames`, `Intl.Segmenter` (with iterable
`Segments` and `containing`), `Intl.DurationFormat` (staging),
`Intl.supportedValuesOf`, `Intl.__corvusStub`, `PluralRules.selectRange`,
`NumberFormat` extensions (`notation`/`compact`/`unit`/`currencySign`/
`minimumSignificantDigits`/`maximumSignificantDigits`/`formatRange*`) and
`DateTimeFormat` extensions (`dateStyle`/`timeStyle`/`fractionalSecondDigits`/
`weekday`/`era`/2-digit year/`formatRange*`). Built-in data
is the CLDR 44/Unicode 15.1 (ICU 74.2) subset for `en-US`, `ru-RU`, `de-DE`,
`fr-FR`, `tr-TR`, and `be-BY` (≤ 4 MiB, read-only Pascal tables in
`jsintldata.pas`).
`format`/`compare` are traced bound functions, so they can be stored in a JS
variable. JSON/programmatic locales support plural rules (operands
`n/i/v/w/f/t/c/e`, `in`/`within`/`not in`/`not within`) and collation metadata
(alphabet, `caseFirst`/`numeric` defaults), and `NumberFormat` supports
`currencyDisplay:"name"` (one/few/many/other, visible fraction digits and the
locale's plural metadata). New formatters use
English `jsintldata` data, the locale set stays at six, `Intl.Segmenter` is
simplified, and `Locale.maximize/minimize` return `self`; there are currently
no local `tests/` cases for the new classes.

Full CLDR is not on the plan: the fixed set is sufficient, while parameters
for a specific locale can be supplied programmatically
(`RegisterIntlLocale`), loaded from JSON
(`LoadIntlLocale`/`RegisterIntlLocaleJSON`), or selected as the per-engine
default (`IntlDefaultLocale`). This state is per-engine, with no global
registry and no background threads.

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    V := E.Evaluate(
      'new Intl.NumberFormat("en-US").format(1234567.89);',
      'intl-number.js');
    if V.ToString <> '1,234,567.89' then
      raise Exception.Create('NumberFormat mismatch');

    V := E.Evaluate(
      'new Intl.NumberFormat("en-US", {style:"percent"}).format(0.42);',
      'intl-percent.js');
    if V.ToString <> '42%' then
      raise Exception.Create('percent mismatch');

    V := E.Evaluate(
      'new Intl.NumberFormat("en-US", {' +
      '  style:"currency", currency:"USD"}).format(1234.5);',
      'intl-currency.js');
    if V.ToString <> '$1,234.50' then
      raise Exception.Create('currency mismatch');

    V := E.Evaluate(
      'var d=new Date(Date.UTC(2020,0,2,3,4,5));' +
      'new Intl.DateTimeFormat("en-US", {' +
      '  timeZone:"UTC", year:"numeric", month:"numeric", day:"numeric"' +
      '}).format(d);', 'intl-date.js');
    if V.ToString <> '1/2/2020' then
      raise Exception.Create('DateTimeFormat mismatch');

    V := E.Evaluate(
      'new Intl.Collator("en-US").compare("a", "b") < 0;',
      'intl-collator.js');
    if not V.ToBoolean then
      raise Exception.Create('Collator mismatch');

    V := E.Evaluate(
      'new Intl.PluralRules("en-US").select(1);', 'intl-plural.js');
    if V.ToString <> 'one' then
      raise Exception.Create('PluralRules mismatch');
  finally
    E.Free;
  end;
end;
```

### 7.5.1. Built-in locales and fallback

| Locale | Numbers | Date | Percent | Currency |
|---|---|---|---|---|
| `en-US` | `1,234.5` | `M/D/YYYY` | `42%` | `$1,234.50` |
| `ru-RU` | `1 234,5` (NBSP) | `DD.MM.YYYY` | `42 %` | `1 234,50 ₽` |
| `de-DE` | `1.234,5` | `DD.MM.YYYY` | `42 %` | `1.234,50 €` |
| `fr-FR` | `1 234,5` (NARROW NBSP) | `DD/MM/YYYY` | `42 %` | `1 234,50 €` |
| `tr-TR` | `1.234,5` | `DD.MM.YYYY` | `%42` | `₺1.234,50` |
| `be-BY` | `1 234,5` (NBSP) | `DD.MM.YYYY` | `42 %` | `1 234,50 Br` |

Locale resolution order: exact match → language (`tr-CY` → `tr-TR`,
`be` → `be-BY`) →
`IntlDefaultLocale` → `en-US`. `IntlDefaultLocale` defaults to `en-US`;
changing it affects only the current `TJSEngine`. Setting an unknown default
locale raises `EInvalidOp`. `supportedLocalesOf` still checks exact locale
availability in the engine's set.

### 7.5.2. Programmatic locale parameters

`TJSEngine.RegisterIntlLocale` takes a `TJSIntlLocaleParams` record and
adds/replaces a locale in one engine without a JSON file. Start from
`DefaultIntlLocaleParams` (en-US values): empty string fields keep en-US
defaults; boolean fields are applied as given, so an uninitialized
`Default(TJSIntlLocaleParams)` would set `Hour12=False` and empty separators.

| Field | Meaning |
|---|---|
| `DecimalSeparator`, `GroupSeparator`, `PercentSign` | separators and percent sign |
| `PercentSpace`, `PercentBefore` | space before percent and `%` position |
| `CurrencyAfter`, `CurrencySpace` | currency position and space before it |
| `DateOrder` | `'MDY'` or `'DMY'` |
| `DateSeparator`, `DateTimeSeparator` | date and date/time separators |
| `Hour12`, `HourCycle` | 12/24-hour mode; `HourCycle` is `h11`/`h12`/`h23`/`h24`, empty derives from `Hour12` |
| `AM`, `PM` | day-period markers |
| `NumberingSystem` | `latn`/`arab`/`arabext`/`deva`/`beng`/`thai`/`fullwide`; otherwise `latn` |
| `Calendar` | `gregory`/`iso8601`; formatting is always Gregorian |
| `CurrencyUSD/EUR/RUB/GBP/JPY/TRY/BYN` | symbols for the seven supported currencies |
| `PluralCardinal`, `PluralOrdinal` | CLDR-like plural-rule conditions for `zero`/`one`/`two`/`few`/`many`/`other` (operands `n/i/v/w/f/t/c/e`, `in`/`within`/`not in`/`not within`); an empty condition uses built-in/en-US fallback. Invalid syntax raises `RangeError` and the locale is not registered |
| `CollationOrder`, `CollationCaseFirst`, `CollationNumeric` | collation alphabet (character string), default `caseFirst` (`false`/`upper`/`lower`) and default `numeric` for `Collator`; empty `CollationOrder` means root/en fallback |

```pascal
function DefaultIntlLocaleParams: TJSIntlLocaleParams;
procedure TJSEngine.RegisterIntlLocale(const ALocale: UnicodeString;
  const AParams: TJSIntlLocaleParams);
// Per-engine default locale getter/setter.
property TJSEngine.IntlDefaultLocale: UnicodeString;
// getter/setter: GetIntlDefaultLocale / SetIntlDefaultLocale
```

```pascal
var
  E: TJSEngine;
  P: TJSIntlLocaleParams;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // 1. Start from en-US defaults so only differences need to be set.
    P := DefaultIntlLocaleParams;

    // 2. Italian separators and percent/currency placement.
    P.DecimalSeparator := ',';
    P.GroupSeparator := '.';
    P.PercentSign := '%';
    P.PercentBefore := True;       // 42% → %42
    P.PercentSpace := False;
    P.CurrencyAfter := True;       // 1.234,50 EUR
    P.CurrencySpace := True;
    P.CurrencyEUR := 'EUR';

    // 3. DD.MM.YYYY dates and 24-hour time.
    P.DateOrder := 'DMY';
    P.DateSeparator := '.';
    P.DateTimeSeparator := ' ';
    P.Hour12 := False;
    P.HourCycle := 'h23';

    // 4. Register the locale only in this engine instance.
    E.RegisterIntlLocale('it-IT', P);

    // 5. Make it the default locale: calls without a locale use it.
    E.IntlDefaultLocale := 'it-IT';
    V := E.Evaluate('new Intl.NumberFormat().format(1234.5);',
      'intl-programmatic-number.js');
    // V.ToString = '1.234,5'

    V := E.Evaluate(
      'new Intl.NumberFormat(undefined, {style:"percent"}).format(0.42);',
      'intl-programmatic-percent.js');
    // V.ToString = '%42'

    V := E.Evaluate(
      'new Intl.DateTimeFormat({timeZone:"UTC", year:"numeric",' +
      ' month:"numeric", day:"numeric"}).' +
      'format(new Date(Date.UTC(2020,0,2)));',
      'intl-programmatic-date.js');
    // V.ToString = '02.01.2020'

    // 6. The built-in tr-TR and be-BY need no registration.
    E.IntlDefaultLocale := 'tr';
    // E.IntlDefaultLocale is now 'tr-TR'
    E.IntlDefaultLocale := 'be';
    // E.IntlDefaultLocale is now 'be-BY'

    // 7. An unknown locale cannot be set as the default.
    try
      E.IntlDefaultLocale := 'xx-YY';
    except
      on EInvalidOp do
        ; // expected: the locale is not registered
    end;
  finally
    E.Free;
  end;
end;
```

### 7.5.3. JS Intl options

Options are passed as the second constructor argument (or as the only object
when the locale is omitted) and are reflected in `resolvedOptions()`.
Unsupported values fall back to a safe default.

```js
// NumberFormat: numbering system (digits), style and currency placement,
// sign and grouping. numberingSystem changes only digits; separators stay
// locale-specific.
var nf = new Intl.NumberFormat('en-US', {numberingSystem: 'arab'});
print(nf.format(1234.5)); // ١,٢٣٤.٥
print(JSON.stringify(nf.formatToParts(12.5)));
// [{"type":"integer","value":"١٢"},{"type":"decimal","value":"."},
//  {"type":"integer","value":"٥"}]

// currencyDisplay: symbol (default), code, narrowSymbol, name.
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'code'
}).format(1234.5)); // USD 1,234.50
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'narrowSymbol'
}).format(1234.5)); // $1,234.50
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'name'
}).format(1)); // 1.00 US dollars
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'name',
  minimumFractionDigits: 0, maximumFractionDigits: 0
}).format(1)); // 1 US dollar

// signDisplay: auto, always, never, exceptZero.
print(new Intl.NumberFormat('en-US', {signDisplay: 'always'}).format(12.5));
// +12.5
print(new Intl.NumberFormat('en-US', {signDisplay: 'never'}).format(-12.5));
// 12.5
print(new Intl.NumberFormat('en-US', {signDisplay: 'exceptZero'}).format(0));
// 0

// DateTimeFormat: timeZone (case-insensitive UTC or local),
// calendar (gregory/iso8601), hour12 and hourCycle (h11/h12/h23/h24).
var d0 = new Date(Date.UTC(2020, 0, 2, 0, 4, 5));
var d3 = new Date(Date.UTC(2020, 0, 2, 3, 4, 5));
function dt(d, hc) {
  return new Intl.DateTimeFormat('en-US', {
    timeZone: 'UTC', hour: 'numeric', minute: 'numeric', hourCycle: hc
  }).format(d);
}
print(dt(d0, 'h11'), dt(d3, 'h11')); // 0:04 AM 3:04 AM
print(dt(d0, 'h12'), dt(d3, 'h12')); // 12:04 AM 3:04 AM
print(dt(d0, 'h23'), dt(d3, 'h23')); // 00:04 03:04
print(dt(d0, 'h24'), dt(d3, 'h24')); // 24:04 03:04
print(new Intl.DateTimeFormat('en-US', {
  timeZone: 'UTC', hour: 'numeric', minute: 'numeric',
  hourCycle: 'h23', hour12: true
}).format(d3)); // 3:04 AM — hour12 takes precedence

// Collator: numeric enables natural number order;
// sensitivity is base/accent/variant; caseFirst is false/upper/lower.
// JSON/programmatic locales with metadata supply the alphabet and defaults
// for caseFirst/numeric; built-in locales without metadata use root/en
// fallback, and explicit options override it.
var col = new Intl.Collator('en-US', {numeric: true});
print(col.compare('a2', 'a10') < 0); // true
print(new Intl.Collator('en-US', {caseFirst: 'lower'}).compare('a', 'A') < 0);
// true
print(JSON.stringify(new Intl.Collator('en-US', {
  usage: 'search', numeric: true, caseFirst: 'upper', collation: 'default'
}).resolvedOptions()));

// PluralRules: type cardinal/ordinal and min/max digits are stored in
// resolvedOptions(); category rules exist for built-in locales and for
// JSON/programmatic locales with metadata; visible fraction digits affect the
// category (e.g. minFractionDigits:2 makes 1 other); a locale without rules
// uses en-US cardinal.
print(JSON.stringify(new Intl.PluralRules('en-US', {
  type: 'ordinal', minimumIntegerDigits: 2,
  minimumFractionDigits: 1, maximumFractionDigits: 2
}).resolvedOptions()));
```

Option limits: `numberingSystem` supports only the listed digit systems;
`currencyDisplay:"name"` is implemented for the seven currencies and built-in
locales (unknown names fall back to the en-US string for the same currency
code); `calendar` affects `resolvedOptions` while date formatting is always
Gregorian; `timeZone` supports `UTC` and local time (there is no IANA
timezone database); `collation` is stored in `resolvedOptions`; built-in
locales use root/en fallback sorting (or the metadata alphabet from
programmatic/JSON parameters); plural rules cover the practical CLDR-like
subset; the full data/locale option set is outside the subset, while the
extended stub API is described at the start of §7.5 (simplified `Segmenter`,
`Locale.maximize/minimize` return `self`, new formatters use en-US data).

### 7.5.4. Loading additional Intl locales from JSON

The built-in set is `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`. To load an
external locale from a UTF-8 JSON file into one engine (useful for
resource/config-driven localization; the programmatic equivalent is
`RegisterIntlLocale`):

```pascal
E.LoadIntlLocale('locales/it-IT.json');
// or pass JSON directly:
E.RegisterIntlLocaleJSON(JsonText);
```

The loaded locale is immediately visible to `Intl.*`,
`supportedLocalesOf`, and `resolvedOptions().locale` of that engine and does
not affect other instances. The default locale is set separately:
`E.IntlDefaultLocale := 'it-IT'`.

```json
{
  "locale": "it-IT",
  "numberingSystem": "latn",
  "calendar": "gregory",
  "number": {
    "decimal": ",", "group": ".", "percent": "%",
    "percentSpace": false, "percentBefore": true,
    "currencyAfter": true, "currencySpace": true
  },
  "date": {
    "order": "DMY", "dateSeparator": ".", "dateTimeSeparator": " ",
    "hour12": false, "hourCycle": "h23", "am": "AM", "pm": "PM"
  },
  "currencies": { "EUR": "€", "USD": "$" },
  "plural": {
    "cardinal": {
      "one": "n = 1",
      "few": "n % 10 in 2..4 and n % 100 not in 12..14"
    },
    "ordinal": { "one": "n % 10 = 1 and n % 100 != 11" }
  },
  "collation": {
    "order": "zyxwvutsrqponmlkjihgfedcba",
    "caseFirst": "lower",
    "numeric": true
  }
}
```

- `number`/`date`/`currencies`/`plural`/`collation` are optional; missing
  fields come from en-US. For booleans, absence means the en-US default; set
  `percentBefore` or `hour12:false` explicitly.
- Supported JSON `currencies` keys: USD/EUR/RUB/GBP/JPY/TRY/BYN; other codes use the
  code itself.
- `numberingSystem` and `calendar` are optional top-level fields with the
  same accepted values as JS options and `TJSIntlLocaleParams`.
- `plural` accepts `cardinal`/`ordinal` with categories
  `zero`/`one`/`two`/`few`/`many`/`other`; conditions use operands
  `n/i/v/w/f/t/c/e` and operators `=`, `!=`, `%`, `in`, `not in`, `within`,
  `not within`, `and`/`or`. An invalid condition raises a JS `RangeError` and
  the locale is not registered. A locale without rules uses built-in/en-US
  fallback.
- `collation` can be a string alphabet (`"collation": "zyx..."`) or an object
  with `order`/`caseFirst`/`numeric` (the top-level `collationOrder` alias is
  also accepted). An empty `order` means root/en fallback; metadata is the
  default for `Collator` when the JS option is not specified.
- PluralRules for a loaded locale without rules uses en-US cardinal;
  Collator without `collation.order` uses root/en fallback.
- The host reads files by explicit path; there is no directory scan, network
  loading, or global registry. Read/JSON errors propagate to the caller.

## 8. Deferred call queue and timers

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
- `Promise`/`queueMicrotask` use a separate per-engine microtask queue.
  The engine drains it automatically at the end of `Evaluate`/`ExecuteFile`
  and after `ProcessDeferred` callbacks; the host does not need to pump it.
  Timers still require `ProcessDeferred`.
- Idle-boundary order: sync JS → Promise/`queueMicrotask` microtasks →
  unhandled-rejection check → `FinalizationRegistry` cleanup (may enqueue new
  microtasks, so the loop drains to a stable state). The core has no background
  threads.
- `ProcessDeferred` is allowed only in idle state: forbidden while the debugger
  is paused, VM frames are active, a native call is active, or an exception is
  active (`EInvalidOp('ProcessDeferred: ...')`).
- Callback errors: with `AStopOnError=False` the error is stored in `LastError`,
  `DeferredErrorCount` increases, and the queue continues; with
  `AStopOnError=True` processing stops on that error. `EJSBudgetExceeded`
  propagates to the host (not a normal callback error).
- `PostMessage(callback, data)` is equivalent to a deferred call with a single
  argument `data`; returns a token for `ClearDeferred`.
- **Cross-thread:** `PostCall`/`PostMessage` can be called from
  another thread after the callback/this/args have been created and protected
  (`Protect`) in the engine's thread, and the passed `TJSValueList` is no longer
  modified. The queue is protected by a critical section; the other `TJSEngine`
  methods (`Evaluate`, `ProcessDeferred`, debugger, events) still
  must be called only from the thread that owns the engine.

Example: Promise/queueMicrotask/timer from the host point of view:

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // queueMicrotask and Promise reactions are placed in the engine's
    // microtask queue. Evaluate drains that queue before returning, so the
    // result is already visible without an explicit ProcessDeferred call.
    V := E.Evaluate(
      'var log = [];' +
      'queueMicrotask(function(){ log.push("micro"); });' +
      'Promise.resolve("p").then(function(v){ log.push(v); });' +
      'log.push("sync");' +
      'log.join(",")', 'microtasks.js');
    // The synchronous JS ran first, then the microtasks in queue order.
    WriteLn(V.ToString); // sync,micro,p

    // Timers are not microtasks: the callback goes to the deferred queue.
    // It must be executed explicitly through ProcessDeferred.
    E.Evaluate(
      'var fired = false;' +
      'setTimeout(function(){ fired = true; }, 0);',
      'timer.js');
    WriteLn(E.Evaluate('fired', 'timer.js').ToBoolean); // FALSE, host loop not pumped

    // Pass the current time explicitly to make the example deterministic.
    // A real application passes HostClockMs (Unix epoch ms).
    E.ProcessDeferred(0, False, 1000);
    WriteLn(E.Evaluate('fired', 'timer.js').ToBoolean); // TRUE
  finally
    E.Free;
  end;
end;
```

Example of the Pascal `PostCall`/`PostMessage`/`SetTimeout`/`SetInterval` API
with cancellation and queue statistics:

```pascal
type
  TDeferredHost = class
  public
    Engine: TJSEngine;
    Hits: Integer;
    function OnDeferred(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  end;

function TDeferredHost.OnDeferred(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Inc(Hits);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    WriteLn('deferred arg: ', AArgs.ValueAt(0).ToString);
  // Return the canonical undefined instead of nil: nil also means undefined
  // in a callback, but UndefinedValue makes the intent explicit.
  Result := Engine.UndefinedValue;
end;

var
  E: TJSEngine;
  Host: TDeferredHost;
  Args: TJSValueList;
  CallToken, TimerToken, IntervalToken: Int64;
  NowMs: Int64;
begin
  E := TJSEngine.Create;
  Host := TDeferredHost.Create;
  try
    Host.Engine := E;

    // Register the JS and host functions that will be invoked later.
    E.Evaluate('function onDeferred(v) { print("js deferred:" + v); }',
      'deferred.js');
    E.RegisterFunction('__hostDeferred', @Host.OnDeferred);

    // PostCall: an immediate call with an explicit this and argument list.
    Args := TJSValueList.Create;
    try
      Args.AddValue(E.NewNumber(1));
      CallToken := E.PostCall(E.GetGlobal('__hostDeferred'),
        E.UndefinedValue, Args);
    finally
      Args.Free; // the queue entry already copied the arguments
    end;

    // PostMessage: the convenient single-argument data form.
    E.PostMessage(E.GetGlobal('__hostDeferred'), E.NewNumber(2));

    // SetTimeout/SetInterval enqueue timers; tokens are used for cancellation.
    TimerToken := E.SetTimeout(E.GetGlobal('onDeferred'), 10, nil);
    IntervalToken := E.SetInterval(E.GetGlobal('onDeferred'), 5, nil);

    // Run ready entries. The explicit NowMs makes this example deterministic;
    // a real loop passes the host's current time. NextDeferredDueMs returns
    // the absolute due time of the nearest entry.
    NowMs := E.NextDeferredDueMs;
    if NowMs >= 0 then
      E.ProcessDeferred(0, False, NowMs);
    WriteLn('queue: ', E.DeferredCount,
      ' errors: ', E.DeferredErrorCount,
      ' host hits: ', Host.Hits);

    // Cancel timers that have not fired yet by their tokens.
    if not E.ClearDeferred(TimerToken) then
      WriteLn('timer already fired');
    if not E.ClearDeferred(IntervalToken) then
      WriteLn('interval already fired');

    // After ClearDeferred the queue is empty; DeferredCount does not include
    // already executed or cancelled entries.
    WriteLn('queue after clear: ', E.DeferredCount);
  finally
    Host.Free;
    E.Free;
  end;
end;
```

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
  the thread until the limit triggers. For UI, a separate thread or a small
  TimeLimitMs is recommended; `TJSEngineRunner` (§8.5) encapsulates running
  on a separate thread together with `Cancel`/`Pause`.
- `ProcessDeferred` checks the budget for each callback and does not leave
  the queue in an incorrect state upon cancellation.

Example:

```pascal
var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    // Limit the number of VM instructions for one top-level run.
    // 0 means "no limit".
    E.StepLimit := 1000;
    WriteLn('eval budget alias: ', E.EvalBudget); // EvalBudget reads/writes StepLimit
    try
      // The infinite loop stops at the nearest VM safe point.
      E.Evaluate('while (true) {}', 'budget.js');
    except
      on Ex: EJSBudgetExceeded do
        // JS catch does not intercept this; the exception reaches the host.
        WriteLn('budget: ', Ex.Message);
    end;

    // Wall-clock limit in milliseconds. Useful for UI scenarios, but it does
    // not replace a worker thread: the thread stays busy until the limit hits.
    E.StepLimit := 0;
    E.TimeLimitMs := 10;
    try
      E.Evaluate('while (true) {}', 'time-budget.js');
    except
      on Ex: EJSBudgetExceeded do
        WriteLn('time budget hit');
    end;

    // Asynchronous cancellation: the flag can be set from another thread.
    // Reset it before the next run after cancellation.
    E.TimeLimitMs := 0;
    E.RequestCancel;
    WriteLn('cancelled flag: ', E.ExecutionCancelled); // True until ResetCancel
    try
      E.Evaluate('1 + 1', 'cancel.js'); // the check fires at a safe point
    except
      on Ex: EJSBudgetExceeded do
        WriteLn('cancelled');
    end;
    E.ResetCancel;
    WriteLn(E.Evaluate('2 + 2', 'after-cancel.js').ToNumber); // 4
  finally
    E.Free;
  end;
end;
```

### 8.1.1. RegExp limits

Per-engine complexity limits for RegExp matching (no global state):

```pascal
property RegExpStackLimit: Int64; // frames+choice points per ExecAt, 0 = unlimited
property RegExpStepLimit: Int64;  // matcher steps per ExecAt, 0 = unlimited
```

- Stored in `TJSHeap` and read by each `TJSRegExp` at construction; defaults
  are `RegExpStackLimit = 1000000`, `RegExpStepLimit = 100000000`.
- Counters reset on each `ExecAt` (each step of a `g`/`matchAll` loop gets its
  own budget).
- An explicit-stack backtracking VM with an undo log and memoization does not
  grow the native stack with subject length; typical branching backref-free
  quantifiers (`(a|aa)*`, `b*b+`) are polynomial and complete without error.
- Exceeding a limit (on the NP-hard backreference fragment and in fallback
  cases, including very large backref-free branching outside Pike VM) throws
  `EJSThrow` with `RangeError: regular expression too complex` — a catchable
  JavaScript exception, never a process crash/SIGSEGV (V8/JSC/PCRE2 practice).
- The tagged Pike VM serves backref-free/lookaround-free/non-Unicode patterns
  without quantifiers over nullable bodies: O(m·n) time, O(m) memory, no budget.
  Unicode, lookaround, backrefs, and nullable-quant patterns use the
  explicit-stack VM; NP-hard backref fragments still throw a catchable
  `RangeError`.

### 8.1.2. Memory limit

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

Example:

```pascal
var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    // Tightly limit the approximate JS-heap.
    // 1 MB is enough for a small script but is exhausted quickly by an array.
    E.MemoryLimit := 1024 * 1024;

    try
      E.Evaluate(
        'var a = [];' +
        'while (true) { a.push(new Array(1000).fill("x")); }',
        'oom.js');
    except
      on Ex: EJSMemoryLimitExceeded do
      begin
        // Remove the limit and collect garbage so the engine remains usable
        // for diagnostics and later runs.
        E.MemoryLimit := 0;
        WriteLn('memory limit hit: ', Ex.Message);
        WriteLn('peak used: ', E.PeakMemory);
        E.CollectGarbage;
      end;
    end;

    // The engine still works after recovery: the limit is off and GC ran.
    WriteLn(E.Evaluate('1 + 1', 'after-oom.js').ToNumber); // 2
  finally
    E.Free;
  end;
end;
```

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

Example:

```pascal
var
  E: TJSEngine;
  Token: Int64;
  Args: TJSValueList;
begin
  E := TJSEngine.Create;
  try
    // Register a JS handler for the "tick" event. The handler receives
    // the arguments passed to EmitEvent, in the same order.
    E.Evaluate(
      'var ticks = [];' +
      'function onTick(value) { ticks.push(value); }',
      'events.js');

    // Pass the JS function itself as the callback. It stays a GC root until
    // UnregisterEventHandler/ClearEventHandlers is called.
    Token := E.RegisterEventHandler('tick', E.GetGlobal('onTick'));

    // Build one emit's argument list. The host owns TJSValueList, but the
    // values inside must belong to this engine.
    Args := TJSValueList.Create;
    try
      Args.AddValue(E.NewNumber(1));
      // EmitEvent invokes subscribers synchronously on the owning thread.
      // It returns the number of handlers actually called.
      WriteLn(E.EmitEvent('tick', Args)); // 1
    finally
      Args.Free; // the argument list is no longer needed after EmitEvent
    end;

    // Emit without arguments as well.
    E.Evaluate('function onTick0() { ticks.push(0); }', 'events.js');
    E.RegisterEventHandler('tick', E.GetGlobal('onTick0'));
    WriteLn(E.EmitEvent('tick')); // 2 handlers

    // Remove a specific handler by token.
    if not E.UnregisterEventHandler(Token) then
      raise Exception.Create('handler was not registered');

    // The first handler no longer runs; onTick0 remains.
    WriteLn(E.EmitEvent('tick')); // 1
    WriteLn(E.Evaluate('ticks.join(",")', 'events.js').ToString); // 1,0,0,0

    // Clear all subscriptions, for example when closing a document.
    E.ClearEventHandlers;
    WriteLn(E.EventHandlerCount); // 0
  finally
    E.Free;
  end;
end;
```

### 8.2.1. Unhandled Promise rejections

```pascal
type
  TJSUnhandledRejectionEvent = procedure(AEngine: TJSEngine;
    const AReason: TJSValue) of object;

property OnUnhandledRejection: TJSUnhandledRejectionEvent;
property UnhandledRejectionCount: Int64; // read-only, cumulative counter
```

The engine reports a rejected Promise with no handler after draining
microtasks. `AReason` is a borrowed value: it is valid only during the callback;
use `Protect` to retain it. A complete handler example is in §12.5.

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

#### What the host should catch

| Exception/signal | When | Catchable by JS `catch` | Host action |
|---|---|:---:|---|
| `EJSThrow` | JS `throw` | Yes | read `Ex.Value`/`ToString`, `LastError*`, mapped fields |
| `EJSBudgetExceeded` | Step/Time/Cancel limit | No | log, `ResetCancel` after cancel, retry/stop by policy |
| `EJSMemoryLimitExceeded` | `MemoryLimit` exceeded | No | clear/raise limit, `CollectGarbage`, log `MemoryUsed/PeakMemory` |
| `EInvalidOp` | invalid API state (pause/busy/reentrancy) | No | fix call protocol |
| `EArgumentException` | invalid API argument (e.g. unknown Protect token) | No | fix host code |
| `EJSValueLifetimeError` | quarantined `TJSValue` access with `DebugValueLifetime` | No | add `Protect`/fix ownership |
| plain Pascal `Exception` | host/environment failure | No | handle as host error; do not expect JS to catch it |

Diagnostics: after an error use `LastError`, `LastErrorSource`,
`LastErrorLine`, `LastErrorColumn` and mapped fields (`LastErrorMapped*`) when
source maps are registered. For `EJSThrow` prefer `EJSThrow.Value`/`ExceptionObject`.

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
- [ ] For long operations/searches, use `TJSWorker` (§8.4) and structured
  clone, rather than calling one `TJSEngine` directly from two threads.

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
- `WeakRef`/`FinalizationRegistry` — these are JS weak-reference and post-GC
  cleanup mechanisms; `HasLiveWrapperForObject` creates no weak reference and
  registers no finalizer.

#### Complete example: a document registry

Below is a self-contained bridge skeleton. Since the current engine caches
wrappers itself (`WrapObject`/`DetachHostObject`), the bridge does not need its
own wrapper cache; the example is kept as an illustration of a manual bridge
and explicit `Protect`/`DetachObject` control. `TDocBridge` keeps a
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

### 8.3.14. Example: DOM bridge with lazy wrapper creation

The combination of `OnResolveUnknownIdentifier`, `OnResolveUnknownProperty`
and `BindIndexedProperty` allows a DOM-like API without registering all nodes
and properties upfront. A wrapper is created only when it is actually accessed:

```js
document.body.children[0].textContent
```

1. `document` is an unknown identifier; `OnResolveUnknownIdentifier` creates a
   wrapper only for `TDomDocument`.
2. `document.body` is intentionally not bound; the read calls
   `OnResolveUnknownProperty(owner=document wrapper, ownerHost=TDomDocument,
   name='body')`, which creates the wrapper for `Body`.
3. `.children[0]` uses the indexed property bound on the element wrapper; the
   getter runs only for `[0]` and creates a child wrapper through `WrapObject`.
4. `.parentNode` is a missing ordinary property; the resolver returns the
   parent wrapper, and the engine cache returns the same wrapper already held by
   `document.body`.
5. Creating a parent wrapper does not create child wrappers; they appear only
   when `children[i]` or a lazy property is accessed.

Minimal DOM model:

```pascal
uses
  SysUtils, Classes, jscore, jsengine;

type
  TDomNode = class
  public
    Parent: TDomNode;
    NodeType: Integer;
  end;

  TDomElement = class(TDomNode)
  private
    FChildren: TList; // TDomElement items
    function GetChildCount: Integer;
    function GetChild(AIndex: Integer): TDomElement;
  public
    TagName: string;
    Id: string;
    ClassName: string;
    Text: string;
    constructor Create(const ATagName: string);
    destructor Destroy; override;
    function AppendChild(AChild: TDomElement): TDomElement;
    procedure RemoveChild(AChild: TDomElement);
    property Children[AIndex: Integer]: TDomElement read GetChild;
    property ChildCount: Integer read GetChildCount;
  end;

  TDomDocument = class(TDomNode)
  private
    FAllNodes: TList; // TDomNode items; owns all document nodes
    function FindById(ANode: TDomNode; const AId: string): TDomElement;
  public
    Body: TDomElement;
    constructor Create;
    destructor Destroy; override;
    function CreateElement(const ATagName: string): TDomElement;
    function GetElementById(const AId: string): TDomElement;
    property AllNodes: TList read FAllNodes;
  end;

constructor TDomElement.Create(const ATagName: string);
begin
  inherited Create;
  NodeType := 1;
  TagName := ATagName;
  FChildren := TList.Create;
end;

destructor TDomElement.Destroy;
begin
  FChildren.Free;
  inherited Destroy;
end;

function TDomElement.GetChildCount: Integer;
begin
  Result := FChildren.Count;
end;

function TDomElement.GetChild(AIndex: Integer): TDomElement;
begin
  if (AIndex < 0) or (AIndex >= FChildren.Count) then
    Result := nil
  else
    Result := TDomElement(FChildren[AIndex]);
end;

function TDomElement.AppendChild(AChild: TDomElement): TDomElement;
begin
  if AChild.Parent <> nil then
    TDomElement(AChild.Parent).RemoveChild(AChild);
  FChildren.Add(AChild);
  AChild.Parent := Self;
  Result := AChild;
end;

procedure TDomElement.RemoveChild(AChild: TDomElement);
var
  I: Integer;
begin
  for I := 0 to FChildren.Count - 1 do
    if FChildren[I] = AChild then
    begin
      FChildren.Delete(I);
      AChild.Parent := nil;
      Exit;
    end;
end;

constructor TDomDocument.Create;
var
  Root: TDomElement;
begin
  inherited Create;
  NodeType := 9;
  FAllNodes := TList.Create;
  Body := CreateElement('body');
  Body.Parent := Self;
  Root := CreateElement('div');
  Root.Id := 'root';
  Body.AppendChild(Root);
end;

destructor TDomDocument.Destroy;
var
  I: Integer;
begin
  for I := 0 to FAllNodes.Count - 1 do
    TObject(FAllNodes[I]).Free;
  FAllNodes.Free;
  inherited Destroy;
end;

function TDomDocument.CreateElement(const ATagName: string): TDomElement;
begin
  Result := TDomElement.Create(ATagName);
  FAllNodes.Add(Result);
end;

function TDomDocument.FindById(ANode: TDomNode; const AId: string): TDomElement;
var
  I: Integer;
  E: TDomElement;
begin
  Result := nil;
  if not (ANode is TDomElement) then
    Exit;
  E := TDomElement(ANode);
  if E.Id = AId then
    Exit(E);
  for I := 0 to E.ChildCount - 1 do
  begin
    Result := FindById(E.Children[I], AId);
    if Result <> nil then
      Exit;
  end;
end;

function TDomDocument.GetElementById(const AId: string): TDomElement;
begin
  Result := FindById(Body, AId);
end;
```

The bridge creates wrappers on demand and binds properties/methods only to the
newly created node (without recursively walking children):

```pascal
type
  TDomBridge = class
  public
    Engine: TJSEngine;
    Document: TDomDocument;
    function WrapNode(ANode: TDomNode): TJSObject;
    function NodeFromValue(const AValue: TJSValue): TDomNode;
    function ResolveIdentifier(AEngine: TJSEngine;
      const AName: UnicodeString; out AValue: TJSValue): Boolean;
    function ResolveProperty(AEngine: TJSEngine; AOwner: TJSObject;
      AOwnerHost: TObject; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
    function GetNodeType(AObject: TObject): TJSValue;
    function GetTagName(AObject: TObject): TJSValue;
    function GetId(AObject: TObject): TJSValue;
    procedure SetId(AObject: TObject; const AValue: TJSValue);
    function GetClassName(AObject: TObject): TJSValue;
    procedure SetClassName(AObject: TObject; const AValue: TJSValue);
    function GetTextContent(AObject: TObject): TJSValue;
    procedure SetTextContent(AObject: TObject; const AValue: TJSValue);
    function GetChildCount(AObject: TObject): TJSValue;
    function GetChild(AObject: TObject; const AIndex: TJSValue): TJSValue;
    function AppendChild(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function RemoveChild(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function CreateElement(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function GetElementById(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    procedure Close;
  end;

function TDomBridge.WrapNode(ANode: TDomNode): TJSObject;
var
  IsNew: Boolean;
begin
  IsNew := not Engine.HasLiveWrapperForObject(ANode);
  Result := Engine.WrapObject(ANode);
  if not IsNew then
    Exit;
  if ANode is TDomElement then
  begin
    Engine.BindProperty(Result, ANode, 'nodeType', @GetNodeType);
    Engine.BindProperty(Result, ANode, 'tagName', @GetTagName);
    Engine.BindProperty(Result, ANode, 'id', @GetId, @SetId);
    Engine.BindProperty(Result, ANode, 'className', @GetClassName,
      @SetClassName);
    Engine.BindProperty(Result, ANode, 'textContent', @GetTextContent,
      @SetTextContent);
    Engine.BindProperty(Result, ANode, 'childCount', @GetChildCount);
    Engine.BindIndexedProperty(Result, ANode, 'children', @GetChild);
    Engine.BindMethod(Result, ANode, 'appendChild', @AppendChild, 1);
    Engine.BindMethod(Result, ANode, 'removeChild', @RemoveChild, 1);
  end
  else if ANode is TDomDocument then
  begin
    Engine.BindProperty(Result, ANode, 'nodeType', @GetNodeType);
    Engine.BindMethod(Result, ANode, 'createElement', @CreateElement, 1);
    Engine.BindMethod(Result, ANode, 'getElementById', @GetElementById, 1);
    // body is intentionally unbound: OnResolveUnknownProperty resolves it
  end;
end;

function TDomBridge.NodeFromValue(const AValue: TJSValue): TDomNode;
var
  I: Integer;
  N: TDomNode;
begin
  Result := nil;
  if (Document = nil) or (not AValue.IsObject) then
    Exit;
  for I := 0 to Document.AllNodes.Count - 1 do
  begin
    N := TDomNode(Document.AllNodes[I]);
    if Engine.HasLiveWrapperForObject(N) and
      (Engine.WrapObject(N) = AValue) then
      Exit(N);
  end;
end;

function TDomBridge.ResolveIdentifier(AEngine: TJSEngine;
  const AName: UnicodeString; out AValue: TJSValue): Boolean;
begin
  if AName = 'document' then
  begin
    AValue := WrapNode(Document);
    Exit(True);
  end;
  AValue := nil;
  Result := False;
end;

function TDomBridge.ResolveProperty(AEngine: TJSEngine; AOwner: TJSObject;
  AOwnerHost: TObject; const AName: UnicodeString;
  out AValue: TJSValue): Boolean;
begin
  AValue := nil;
  if (AName = 'body') and (AOwnerHost is TDomDocument) then
  begin
    AValue := WrapNode(TDomDocument(AOwnerHost).Body);
    Exit(True);
  end;
  if (AName = 'parentNode') and (AOwnerHost is TDomNode) and
    (TDomNode(AOwnerHost).Parent <> nil) then
  begin
    AValue := WrapNode(TDomNode(AOwnerHost).Parent);
    Exit(True);
  end;
  if (AName = 'firstChild') and (AOwnerHost is TDomElement) and
    (TDomElement(AOwnerHost).ChildCount > 0) then
  begin
    AValue := WrapNode(TDomElement(AOwnerHost).Children[0]);
    Exit(True);
  end;
  Result := False;
end;

function TDomBridge.GetNodeType(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(TDomNode(AObject).NodeType);
end;

function TDomBridge.GetTagName(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDomElement(AObject).TagName));
end;

function TDomBridge.GetId(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDomElement(AObject).Id));
end;

procedure TDomBridge.SetId(AObject: TObject; const AValue: TJSValue);
begin
  TDomElement(AObject).Id := AnsiString(AValue.ToString);
end;

function TDomBridge.GetClassName(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDomElement(AObject).ClassName));
end;

procedure TDomBridge.SetClassName(AObject: TObject;
  const AValue: TJSValue);
begin
  TDomElement(AObject).ClassName := AnsiString(AValue.ToString);
end;

function TDomBridge.GetTextContent(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDomElement(AObject).Text));
end;

procedure TDomBridge.SetTextContent(AObject: TObject;
  const AValue: TJSValue);
begin
  TDomElement(AObject).Text := AnsiString(AValue.ToString);
end;

function TDomBridge.GetChildCount(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(TDomElement(AObject).ChildCount);
end;

function TDomBridge.GetChild(AObject: TObject;
  const AIndex: TJSValue): TJSValue;
var
  Idx: Integer;
  Child: TDomElement;
begin
  if not AIndex.IsNumber then
    raise EJSThrow.Create('TypeError: children index must be a number',
      nil, 0, 0);
  Idx := Trunc(AIndex.NumberValue);
  Child := TDomElement(AObject).Children[Idx];
  if Child = nil then
    Result := Engine.UndefinedValue
  else
    Result := WrapNode(Child);
end;

function TDomBridge.AppendChild(AObject: TObject; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  Child: TDomNode;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: appendChild(node)', nil, 0, 0);
  Child := NodeFromValue(AArgs.ValueAt(0));
  if not (Child is TDomElement) then
    raise EJSThrow.Create('TypeError: appendChild expects an element',
      nil, 0, 0);
  TDomElement(AObject).AppendChild(TDomElement(Child));
  Result := WrapNode(Child);
end;

function TDomBridge.RemoveChild(AObject: TObject; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  Child: TDomNode;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: removeChild(node)', nil, 0, 0);
  Child := NodeFromValue(AArgs.ValueAt(0));
  if not (Child is TDomElement) then
    raise EJSThrow.Create('TypeError: removeChild expects an element',
      nil, 0, 0);
  TDomElement(AObject).RemoveChild(TDomElement(Child));
  Result := Engine.UndefinedValue;
end;

function TDomBridge.CreateElement(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  N: TDomElement;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: createElement(tagName)', nil, 0, 0);
  N := Document.CreateElement(AnsiString(AArgs.ValueAt(0).ToString));
  Result := WrapNode(N);
end;

function TDomBridge.GetElementById(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  N: TDomElement;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: getElementById(id)', nil, 0, 0);
  N := Document.GetElementById(AnsiString(AArgs.ValueAt(0).ToString));
  if N = nil then
    Result := Engine.UndefinedValue
  else
    Result := WrapNode(N);
end;

procedure TDomBridge.Close;
var
  I: Integer;
begin
  Engine.OnResolveUnknownProperty := nil;
  Engine.OnResolveUnknownIdentifier := nil;
  for I := 0 to Document.AllNodes.Count - 1 do
    Engine.DetachHostObject(Document.AllNodes[I]);
  Engine.DetachHostObject(Document);
end;
```

Connecting it and running a script:

```pascal
E := TJSEngine.Create;
Doc := TDomDocument.Create;
Bridge := TDomBridge.Create;
Bridge.Engine := E;
Bridge.Document := Doc;
try
  E.OnResolveUnknownIdentifier := @Bridge.ResolveIdentifier;
  E.OnResolveUnknownProperty := @Bridge.ResolveProperty;
  E.Evaluate(Script, 'dom-demo.js');
finally
  Bridge.Close;
  Bridge.Free;
  Doc.Free;
  E.Free;
end;
```

```js
var root = document.getElementById('root');       // root wrapper created here
var p = document.createElement('p');              // p wrapper created here
p.id = 'greeting';
p.className = 'note';
p.textContent = 'Hello, DOM!';
root.appendChild(p);

print(root.children[0] === p);                    // true — wrapper cache
print(root.children[0].id);                       // greeting
print(root.children[0].textContent);              // Hello, DOM!
print(document.body.children[0].children[0].textContent); // Hello, DOM!
print(root.children[0].parentNode === root);      // true — lazy parentNode
root.children[0].textContent = 'Updated';
print(p.textContent);                             // Updated
```

Expected output:

```text
true
greeting
Hello, DOM!
Hello, DOM!
true
Updated
```

Here `document.body` and `parentNode` create wrappers through
`OnResolveUnknownProperty` only when read, `children[0]` through
`BindIndexedProperty` only when indexed, and `root.children[0] === p` confirms
that the engine cache returns the same wrapper for one Pascal object while it is
alive. On close, `Close` clears the hooks and detaches all created wrappers via
`DetachHostObject`; Pascal nodes can then be freed safely.

## 8.4. Worker runtime

The `jsworker` unit adds a host-driven worker runtime: each `TJSWorker`
owns a separate `TJSEngine` on its own thread. Values cross heaps only through
structured clone; a `TJSValue` from another engine must not be used. On Unix
the program needs `cthreads`.

### 8.4.1. Request/response

Worker script:

```javascript
onmessage = function (e) {
  if (e.data.type === 'ping') {
    postMessage({type: 'pong', value: e.data.value * 2});
  }
};
```

Host class and poll loop:

```pascal
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes, jscore, jsengine, jsworker;

type
  TWorkerHost = class
  public
    Engine: TJSEngine;
    Worker: TJSWorker;
    Replied: Boolean;
    Reply: UnicodeString;
    procedure OnMessage(AWorker: TJSWorker; const AData: TJSValue);
    procedure OnError(AWorker: TJSWorker; const AMessage: UnicodeString);
  end;

procedure TWorkerHost.OnMessage(AWorker: TJSWorker;
  const AData: TJSValue);
var
  Obj: TJSObject;
begin
  if not AData.IsObject then
    Exit;
  Obj := TJSObject(AData);
  if Obj.Get('type').ToString = 'pong' then
  begin
    Replied := True;
    Reply := Engine.StringifyJSON(AData);
  end;
end;

procedure TWorkerHost.OnError(AWorker: TJSWorker;
  const AMessage: UnicodeString);
begin
  Replied := True;
  Reply := 'ERROR: ' + UnicodeString(AMessage);
end;

var
  E: TJSEngine;
  H: TWorkerHost;
  Deadline: QWord;
begin
  E := TJSEngine.Create;
  H := TWorkerHost.Create;
  try
    H.Engine := E;
    H.Worker := TJSWorker.Create(
      'onmessage=function(e){' +
      '  if(e.data.type==="ping")' +
      '    postMessage({type:"pong",value:e.data.value*2});' +
      '};', 'ping-worker');
    H.Worker.StepLimit := 5_000_000;
    H.Worker.OnMessage := @H.OnMessage;
    H.Worker.OnError := @H.OnError;
    H.Worker.Start;

    H.Worker.PostMessage(E.Evaluate(
      '({type:"ping", value:21})', 'ping-message'));

    Deadline := GetTickCount64 + 5000;
    while (not H.Replied) and (GetTickCount64 < Deadline) do
    begin
      H.Worker.Poll(E);
      Sleep(1);
    end;
    if not H.Replied then
      raise Exception.Create('worker timeout');
    // Reply: {"type":"pong","value":42}
    WriteLn(H.Reply);

    H.Worker.Terminate;
    H.Worker.WaitFor;
    H.Worker.Poll(E); // drain remaining events
  finally
    H.Worker.Free;
    H.Free;
    E.Free;
  end;
end;
```

- `Start` launches the thread, `Terminate` requests shutdown, and `WaitFor`
  waits for completion. A script without `close`/`Terminate` keeps the worker
  in its host-driven event loop.
- `OnMessage` runs from `Poll` on the main thread; `AData` is already in the
  `E` heap and is protected by the engine for the callback duration. To retain
  it after the callback, use `E.Protect(AData)`.
- `onmessage` is called with `{data: value}`. `self` aliases the worker global
  object.

### 8.4.2. ArrayBuffer transfer

Worker script:

```javascript
onmessage = function (e) {
  if (e.data.type === 'bytes') {
    var u = new Uint8Array(e.data.buf);
    postMessage({type: 'sum', value: u[0] + u[1] + u[2] + u[3]});
  }
};
```

Host:

```pascal
var
  Buf, Msg: TJSValue;
  Transfer: TJSValueList;
begin
  E.Evaluate(
    'var xfer = new ArrayBuffer(4);' +
    'new Uint8Array(xfer).set([1,2,3,4]); 1;', 'xfer');
  Buf := E.GetGlobal('xfer'); // used immediately, no GC between calls
  Msg := E.Evaluate('({type:"bytes", buf:xfer})', 'bytes-message');

  Transfer := TJSValueList.Create;
  try
    Transfer.AddValue(Buf);
    H.Worker.PostMessage(Msg, Transfer);
  finally
    Transfer.Free;
  end;

  if not E.Evaluate('xfer.detached', 'xfer-detached').ToBoolean then
    raise Exception.Create('source ArrayBuffer was not detached');
end;
```

- The transfer list accepts only `TJSArrayBuffer`; duplicates, detached
  buffers, or non-ArrayBuffers raise `DataCloneError`.
- A successful send detaches the source. If structured clone fails,
  detachment is not performed.
- Typed arrays and DataView are cloned together with their ArrayBuffer; a
  shared buffer keeps its identity within one message.

### 8.4.3. Multiple workers through a manager

```pascal
type
  TSquareHost = class
  public
    Count, Sum: Integer;
    procedure OnMessage(AWorker: TJSWorker; const AData: TJSValue);
  end;

procedure TSquareHost.OnMessage(AWorker: TJSWorker;
  const AData: TJSValue);
begin
  if AData.IsNumber then
  begin
    Inc(Count);
    Sum := Sum + Trunc(AData.NumberValue);
  end;
end;

var
  M: TJSWorkerManager;
  Workers: array[0..3] of TJSWorker;
  Square: TSquareHost;
  Deadline: QWord;
  I: Integer;
begin
  M := TJSWorkerManager.Create;
  Square := TSquareHost.Create;
  try
    for I := 0 to High(Workers) do
    begin
      Workers[I] := M.Add(
        'onmessage=function(e){postMessage(e.data*e.data)};',
        'square-' + IntToStr(I));
      Workers[I].OnMessage := @Square.OnMessage;
    end;
    M.StartAll;
    for I := 0 to High(Workers) do
      Workers[I].PostMessage(E.NewNumber(I + 1));

    Deadline := GetTickCount64 + 5000;
    while (Square.Count < Length(Workers)) and
      (GetTickCount64 < Deadline) do
    begin
      M.Poll(E);
      Sleep(1);
    end;
    if Square.Count <> Length(Workers) then
      raise Exception.Create('manager timeout');
    // 1 + 4 + 9 + 16 = 30
    if Square.Sum <> 30 then
      raise Exception.Create('unexpected manager result');

    M.TerminateAll;
    M.WaitForAll;
    M.Poll(E);
  finally
    Square.Free;
    M.Free;
  end;
end;
```

`TJSWorkerManager` is a per-host worker list: `Add`, `StartAll`, `Poll`,
`TerminateAll`, `WaitForAll`. Manager `Poll` polls every worker.

### 8.4.4. Errors, timers, and shutdown

Worker script:

```javascript
onmessage = function (e) {
  if (e.data.type === 'throw')
    throw new Error('worker boom');
  if (e.data.type === 'timer')
    setTimeout(function () {
      postMessage({type: 'timer', value: 1});
    }, 10);
};
```

- An `onmessage` error arrives in `OnError`/`LastError`, but the worker keeps
  its event loop running.
- A top-level `Evaluate` error moves the worker to `jwsFailed` and ends its
  thread; `Poll` delivers `OnError` after `WaitFor`.
- `setTimeout`/`setInterval` inside a worker are served by its
  `ProcessDeferred`; the host must still call `Worker.Poll`/`Manager.Poll`.
- `Terminate` does not interrupt already-running JS: configure
  `StepLimit`/`TimeLimitMs`/`MemoryLimit` before `Start`.
- `close()` in worker JS ends its event loop; after that, `WaitFor` and `Poll`
  collect any remaining messages.

### 8.4.5. Structured clone rules

Supported: primitives, BigInt, plain objects, Array, Map, Set, Date, RegExp,
Error, ArrayBuffer, DataView, and typed arrays, including cycles and shared
ArrayBuffer nodes. Functions, Symbol, boxed primitives, WeakMap/WeakSet,
WeakRef/FinalizationRegistry, Promise, and Proxy raise `DataCloneError`.

Limitations: there is no browser `Worker` global/`importScripts`, no nested
workers, and no separate network/fetch API; file I/O inside a worker is
synchronous; the worker event loop does not replace the host loop.

## 8.5. Running the engine on a separate thread: `TJSEngineRunner`

`TJSEngine` remains a synchronous class with no threads of its own: simple
execution on the caller's main thread is unchanged. For GUI hosts,
`TJSEngineRunner` (`src/jsenginerunner.pas`, ARCH §15.83) owns a private
`TJSEngine` on a separate `TThread` and serializes all access through
inbox/outbox following the `TJSWorker` pattern. `TJSValue` **never crosses
the thread boundary**.

```pascal
type
  TJSRunnerResultKind = (rrText, rrClone, rrBoth);
  TJSRunnerStatus = (jrsCreated, jrsStarting, jrsRunning, jrsStopped, jrsFailed);
  TJSRunnerEventKind = (jrekReady, jrekResult, jrekError, jrekPause,
    jrekDebugResult, jrekOutput, jrekBreakpoint);
  TJSRunnerDebugCommandKind = (jrdcContinue, jrdcStepInto, jrdcStepOver,
    jrdcStepOut, jrdcRunToLine, jrdcSetBreakpoint, jrdcSetBreakpointEx,
    jrdcSetFunctionBreakpoint, jrdcClearBreakpoint,
    jrdcSetBreakpointEnabled, jrdcClearAllBreakpoints, jrdcDebugEvaluate,
    jrdcSetVariable);

  TJSEngineRunner = class
    constructor Create;
    destructor Destroy; override;
    procedure Start(AOwnerThread: TThread = nil);
    procedure Shutdown;
    function PostEvaluate(const ASource, ASourceName: UnicodeString;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostExecuteFile(const AFileName: UTF8String;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostEvaluateModule(const ASource, ASpecifier: UnicodeString;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostDebugEvaluate(const AExpr: UnicodeString; AFrame: Integer;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    procedure PostDebugCommand(ACommand: TJSRunnerDebugCommand);
    procedure Cancel;
    procedure Pause;
    function Poll(AMaxEvents: Integer = 0): Integer;
    property Status: TJSRunnerStatus read ...;
    property LastError: UnicodeString read ...;
    property OnEvent: TJSRunnerEventEvent read ... write ...;
    property OnOutput: TJSRunnerOutputEvent read ... write ...;
    property OnModuleResolve/OnModuleLoad/OnModuleImportMeta ...;
    property DebugEnabled: Boolean read ... write ...; // before Start only
    property StepLimit/TimeLimitMs/MemoryLimit/RegExpStackLimit/
      RegExpStepLimit/GCThreshold/AutoGC ...;         // before Start
  end;
```

- **Start and shutdown.** `Start` may be called once; `Shutdown` cancels
  execution safely, unblocks pause/debug commands, and waits for the thread.
  `PostEvaluate`, `PostExecuteFile`, `PostEvaluateModule`, `PostDebugEvaluate`,
  and `PostDebugCommand` are accepted only in `jrsStarting`/`jrsRunning`.
  `Start(AOwnerThread)` selects the thread for `TThread.Queue`; `nil` uses
  the main thread (FPC 3.2.2).
- **Notifications.** `Poll` drains ready events on the owner thread and
  synchronously invokes `OnEvent`/`OnOutput`; when `OnEvent` is assigned,
  events are also delivered through `TThread.Queue`. There is one outbox, so
  each event is delivered exactly once via `Poll` or the queue. `OnOutput`
  receives `print` text; without it, output goes through `OnEvent`. Module
  callbacks `OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta` run on the
  engine thread.
- **Events.** `TJSRunnerEvent` contains `Kind`, `CommandId`, `Tag`,
  `ResultKind`, `Text`, `Json`, `Clone`, `ErrorKind`, `ErrorLine`,
  `ErrorColumn`, `PauseReason`, `SourceName/Line/Column`, `Frames`,
  `BreakpointId`, `OutputText`. `Frames` is a snapshot with `ThisText` and
  `Locals` (`Name`, `State`, `Text`) without `TJSValue`. For `rrText`, `Text`
  (`ToString`) and `Json` (`StringifyJSON`) are filled; for `rrClone`/`rrBoth`,
  `Clone` (`TJSStructuredClone`) is owned by the event and taken with
  `TakeClone` or materialized in the host engine via `Instantiate(AHeap)` at
  most once. `ErrorKind`: `Throw`, `SyntaxError`, `CompileError`,
  `BudgetExceeded`, `Cancelled`, `MemoryLimit`, `CloneError`, `DeferredError`,
  `ThreadError`, `Exception`.
- **Stop and pause.** `Cancel` sets an atomic flag from any thread; the VM
  raises `EJSBudgetExceeded` at the nearest safe point and the wrapper calls
  `ResetCancel` after the command. `Pause` requires `DebugEnabled=True` (set
  before `Start`); it publishes `jrekPause` with a snapshot and waits for
  `PostDebugCommand` (`Continue`, steps, `RunToLine`, breakpoints,
  `DebugEvaluate`, `SetVariable`) without blocking the UI.
- **Modules.** `PostEvaluateModule` runs `EvaluateModule`, attaches `then`
  callbacks to the module Promise, and pumps `ProcessDeferred` until it
  settles, including top-level await; the namespace result arrives as a normal
  `jrekResult`.
- **Threads and `TJSValue`.** All calls to `Evaluate`, `ProcessDeferred`,
  `Debug*`, `Protect`, and `CollectGarbage` happen only on the wrapper's
  thread; `ProcessDeferred` and timers are pumped there, and the host does not
  have to pump them. `StepLimit`/`TimeLimitMs`/`MemoryLimit`/
  `RegExpStackLimit`/`RegExpStepLimit`/`GCThreshold`/`AutoGC` are applied when
  the engine is created.
- **Limits.** No synchronous `Evaluate` on the wrapper, no DAP, no source
  maps, and no merging with `TJSWorker`; interruption happens only at VM safe
  points, not inside long native calls. Verification:
  `tests/threaded_runner_test.lpr`.

Example:

```pascal
Runner := TJSEngineRunner.Create;
try
  Runner.DebugEnabled := True;
  Runner.OnEvent := @HandleRunnerEvent;
  Runner.Start;
  Runner.PostEvaluate('1 + 2', 'sample.js', rrBoth, 42);
  // In a GUI: CheckSynchronize on the main thread or Runner.Poll in a host loop.
finally
  Runner.Free;
end;
```

## 8.6. Profiler, source maps, and heap snapshot

- `console`: a per-engine global object with `log`/`info`/`warn`/`error`/
  `debug` methods. Every method forwards its arguments to the instance's
  global `print` (including a host-overridden `print`), so output flows
  through the normal CLI/UI/runner channel; the return value is always
  `undefined`. If `print` is missing or not a function, the same UTF-8 format
  is used (space-joined arguments plus a newline). There is no sharing of
  `console` state between instances.
- Runtime profiler: `TJSEngine.StartProfiler`/`StopProfiler`/`ResetProfiler`
  enable per-engine opcode counters and a sampling callback. Available:
  `ProfilerEnabled`, `ProfilerSampleInterval` (interval in instructions; `0`
  means counters only), `ProfilerSamples`, `OnProfileSample` (`TJSProfileEvent`:
  `ASourceName`, `ALine`, `AColumn`, `AFunctionName`, `AOpcode`, `ADepth`),
  `ProfilerInstructionCount`, `ProfilerOpcodeCount`/`ProfilerOpcodeName`, and
  `ProfilerSnapshotJSON` (`enabled`, `instructions`, `samples`,
  `sampleInterval`, `opcodes`). There is no global state; callback values are
  valid only during the callback. Compile-time `-dJS_OP_PROFILE` remains a
  separate mechanism.
- Source maps (Source Map v3): `RegisterSourceMap(GeneratedSource, JSON)`
  registers a regular or indexed map (`sections`, `names`, `sourcesContent`,
  `sourceRoot`); `ClearSourceMaps` clears the per-engine registry.
  `MapSourceLocation`/`MapSourceLocationEx` take 1-based generated
  line/column and return 1-based original coordinates (plus the original name/
  content in `Ex`); if no map exists they return `False`. External `url`
  sections are not loaded (`EArgumentException`). Mapped coordinates are
  exposed through `DebugMappedCurrentSource/Line/Column`,
  `DebugMappedFrameSource/Line/Column`, and
  `LastErrorMappedSource/Line/Column`; without a map they equal the raw
  coordinates. `MapStackString` rewrites `source:line:col` references in a
  supplied stack text; the engine does not synthesize `Error.stack` itself.
- `HeapSnapshotJSON` returns aggregate JSON in format
  `corvusjs-heap-snapshot-v1` (`memoryUsed`, `peakMemory`, `memoryLimit`,
  `liveValues`, `liveEnvs`, `protectedValues`, `collections`,
  `lastCollected`, `gcAutoEnabled`, `gcThreshold`, `deferredCount`,
  `deferredErrors`, `unhandledRejections`, `breakpoints`) without internal
  pointers; it does not trigger GC.

## 9. Debugger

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

function SetBreakpointEx(const ASourceName: UnicodeString; ALine: Integer;
  const ACondition: UnicodeString; AIgnoreCount: Integer;
  ATemporary: Boolean): Integer;
function DebugBreakpointCount: Integer;
function DebugBreakpointHitCount(AId: Integer): Int64;
```

`OnDebugPause` is called synchronously from the VM with the reason `dprBreakpoint`,
`dprStep`, `dprPause`, `dprEntry`, `dprCall`, `dprReturn`, `dprThrow` or
`dprException` (uncaught). Frames and variables are available in the callback; the host
must call `DebugContinue`/`DebugStepInto`/`DebugStepOver`/
`DebugStepOut`/`DebugRunToLine`, otherwise execution continues as after
`DebugContinue`. If `OnDebugPause` is not assigned, the pause ends immediately.

**Paused-state restrictions:** `Evaluate`/`ExecuteFile`/`ProcessDeferred` and
other normal execution entries are forbidden (`EInvalidOp`). Debug operations
(`Debug*`, frame/variable inspection, debugger `DebugEvaluate` per debugger
rules) are allowed. Safe pattern: read reason/frames/values → call
`DebugContinue`/`DebugStep*`/`DebugRunToLine`. Store values obtained during a
pause only via `Protect`.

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

Extended example: conditional/temporary breakpoints, hit counters, stopping on
throw/call/return, and stepping:

```pascal
var
  E: TJSEngine;
  Id: Integer;
begin
  E := TJSEngine.Create;
  try
    E.DebugEnabled := True; // the debugger is disabled by default
    E.OnDebugPause := @App.HandlePause; // the host must continue/step

    // One-shot breakpoint: skip two hits and stop only when i > 0.
    // Temporary=True removes the breakpoint after its first hit.
    Id := E.SetBreakpointEx('app.js', 10, 'i > 0', 2, True);

    // First-chance throw and function entry/exit; OnDebugPause receives
    // dprThrow/dprException/dprCall/dprReturn reasons respectively.
    E.DebugBreakOnException := True;
    E.DebugBreakOnUncaughtException := True;
    E.DebugBreakOnCall := True;
    E.DebugBreakOnReturn := True;

    try
      E.Evaluate(
        'function step(n) { return n > 0 ? step(n - 1) : 0; }' +
        'for (var i = 0; i < 3; i++) step(i);',
        'app.js');
    except
      on Ex: EJSThrow do
        WriteLn('script failed: ', Ex.Message);
    end;

    // Inside the pause handler call DebugStepInto/DebugStepOver/DebugStepOut/
    // DebugRunToLine as needed; this example only reports counters.
    WriteLn('breakpoints: ', E.DebugBreakpointCount);
    WriteLn('hits of Id: ', E.DebugBreakpointHitCount(Id));

    E.ClearAllBreakpoints;
    E.DebugBreakOnException := False;
    E.DebugBreakOnUncaughtException := False;
    E.DebugBreakOnCall := False;
    E.DebugBreakOnReturn := False;
  finally
    E.Free;
  end;
end;
```

Pause handler for stepping (called synchronously from the VM):

```pascal
procedure TApp.HandlePause(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
begin
  case AReason of
    dprBreakpoint:
      // Step into the called function.
      AEngine.DebugStepInto;
    dprPause:
      // Step over the current line; nested calls do not stop.
      AEngine.DebugStepOver;
    dprException:
      // Leave the current frame after an uncaught exception.
      AEngine.DebugStepOut;
    dprCall:
      // Run to a specific line in the same SourceName.
      AEngine.DebugRunToLine(42);
  else
    // Continue without stopping. One of Continue/Step must be called;
    // otherwise the pause completes automatically as DebugContinue.
    AEngine.DebugContinue;
  end;
end;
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

Current limitations: the debugger is single-threaded and the remote/DAP protocol
is not implemented; the host profiler API (`StartProfiler`/`StopProfiler`/
sampling callback/`ProfilerSnapshotJSON`) is provided by `TJSEngine`; pausing
on native exceptions outside the VM is not implemented.

## 10. File extension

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
  are rejected. `writeFile`/`appendFile` also accept binary values
  (`ArrayBuffer`, typed arrays, `DataView`) and write raw bytes.
- `fs.readFileBinary(path)` returns an `ArrayBuffer` with raw bytes;
  `fs.writeFileBinary(path, data)` / `fs.appendFileBinary(path, data)` accept
  `ArrayBuffer`/typed arrays/`DataView` without UTF-8 decoding.
- `fs.exists(path)`, `fs.stat(path)` — `stat` returns `size`, `mtime` (ms Unix
  epoch), `isFile`, `isDirectory`.
- `fs.remove(path)`, `fs.rename(old, new)`.
- `fs.mkdir(path)`, `fs.rmdir(path)`, `fs.readDir(path)`.

Paths are relative to `FileSystemRoot`; absolute paths, `..` escapes and
symlink/junction components are rejected (Unix `fpReadLink`; on Windows
`FILE_ATTRIBUTE_REPARSE_POINT`). `writeFile`/`appendFile` (and their binary
forms) require `fsoWrite`, creating a new file — also `fsoCreate`; deletion —
`fsoDelete`; directory listing — `fsoList`; `exists/stat` — `fsoMeta`.
Errors arrive as JS exceptions (`EJSThrow`).

`EnableFileSystem` can be called again: the old `fs` is detached, the root and
permissions are replaced. After `DisableFileSystem` the global `fs` is removed, and already
retrieved JS methods begin to throw "extension is disabled" (they do not crash
in native code).

Async forms accept a callback as the last argument:

```javascript
fs.readFile('a.txt', function (err, data) { /* err === null on success */ });
fs.writeFile('b.txt', 'x', function (err) {});
fs.stat('b.txt', function (err, st) {});
fs.readFileBinary('a.bin', function (err, buf) { /* buf is an ArrayBuffer */ });
fs.writeFileBinary('b.bin', new Uint8Array([1, 2, 3]), function (err) {});
```

### 10.1. Async-form contract

- An async form uses a trailing callback function: `callback(err, data)`,
  called exactly once. Success means `err === null`/`undefined`; failure is an
  Error value.
- The operation and sandbox checks run before queueing the callback; the result
  is copied, then the callback is posted to the per-engine deferred queue.
- The host must call `ProcessDeferred` (or `Poll` in a worker); otherwise the
  callback never runs. There are no background threads or global scheduler.
- Queue entries and callback values are GC roots. After `DisableFileSystem`,
  already queued callbacks may complete on the next `ProcessDeferred`.
- This is JS-visible asynchrony, not a guarantee of OS-level parallel I/O; a
  parallel backend is the host's responsibility.


The operation is performed immediately, but the callback is placed in the per-engine deferred queue
and is called only from `ProcessDeferred`. This is an async API by contract, but not
parallel I/O: the worker runtime does not make `fs` asynchronous.

Limitations of the current version: text uses UTF-8 by default and the binary
API works with raw bytes without decoding; on Windows symlink/junction
components are rejected via `FILE_ATTRIBUTE_REPARSE_POINT` (the branch builds
for win64; runtime on Windows is untested). Async forms are JS-visible
asynchrony through the deferred queue, not OS-level parallel I/O; a true
parallel backend remains the host's responsibility. There are no global
`require`, `process` or `readFile/writeFile` outside `fs`.

## 11. Limitations and recommendations

The canonical status matrix (`Closed` / `Accepted debt` / `Out of scope`) is in
`ARCHITECTURE.md` §24.10; the items below are accepted limitations and
external/out-of-plan features.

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
  single-threaded. `TJSEngineRunner` (§8.5) moves the engine to a separate
  thread; network protocols need a separate host adapter (DAP is not implemented).
- FS async forms do not create background threads: callbacks are executed only
  via `ProcessDeferred` in the host's event loop.
- Local bindings are optimized (`NameId` + sorted-index, a single lookup,
  Reference cache); the public API has not changed. Hot-path property lookup
  uses monomorphic/inherited inline caches and a shape epoch; dynamic/string
  keys, global/with and host objects still use the string path; for
  performance-sensitive places, check the profile.
  Reference point of the internal benchmark (`-O1`, development machine): lookup
  of `TJSBindingList` at `N=256` — ~68 ns, `env_get` — ~128 ns, env construction —
  ~72 µs, JS-level `sum N=256` — ~384 ms. This is not an API contract; details —
  `docs/PERFORMANCE_PROFILING.md`.
- Remaining ES5.1 nuances: RegExp has separate legacy/Unicode-case
  limitations; fractional `Number.toString` for radix ≠ 10 is
  implementation-defined and limited to 32 digits; `Date.parse` does not accept
  extended/abbreviated non-ES5 ISO forms.
- Unicode RegExp: UCD 17.0; the generator includes `Cn` in GC aggregates
  (`Other`) and treats explicit `Script_Extensions` as overriding `Script`;
  emoji string properties need an absent UCD package and are out of scope;
  `u` and `v` are mutually exclusive; simple case folding
  for `i` is implemented, including non-BMP (literals, classes, property
  escapes, lookaround/backrefs and v-mode string classes). Forward named
  references, static duplicate named-group validation, and `\q` with set
  operations/negated classes are implemented. RegExp legacy statics
  (`input`/`lastMatch`/`leftContext`/`rightContext`/`lastParen`/`$1..$9` and
  accessor aliases) provide Annex B compatibility.
- Remaining limitations: RegExp emoji string properties need an absent
  UCD package; lazy quantifiers inside lookbehind are limited; Windows symlink
  runtime is untested (win64 build ok); true parallel FS I/O remains a host
  backend; DAP/remote and UI run history/open tabs are not implemented; source
  maps do not load external `url` sections or synthesize Error.stack; Intl
  practical plural/collation/CLDR limits, extended Intl API is a stub (English
  data for new formatters, 6 locales, simplified `Segmenter`,
  `Locale.maximize/minimize` return `self`, no local tests for new classes);
  GC generations/incremental and shape transitions are accepted debt.
- Browser `Worker` global/`importScripts` remains outside the subset.
  Full CLDR/Intl is not on the plan (use built-in locales, external JSON
  locale metadata, `IntlDefaultLocale`, and practical options).
- WeakMap/WeakSet use an ephemeron fixpoint: WeakMap values live only while the
  key is live; object and non-registered symbol keys are pruned after mark.
  Symbols are collected with identity preserved through symbolic property-map
  keys; `Symbol.for` remains a per-heap GC root.
- RegExp: the tagged Pike VM serves backref-free/lookaround-free/non-Unicode
  patterns (O(m·n) time, O(m) memory); the remaining cases use an explicit-stack
  backtracking VM with undo log/memoization and per-match limits
  (`RegExpStackLimit`/`RegExpStepLimit`). Exceeding a limit on NP-hard backref
  fragments and fallback cases throws a catchable `RangeError: regular
  expression too complex` instead of a stack overflow. Heavy generated Test262
  property tests remain outside the curated slice and need a separate audit.

## 12. Detailed examples of implemented JavaScript features

Every `javascript` block below is a complete script for one `TJSEngine`.
`JS` denotes a `UnicodeString` holding that block, `E.Evaluate(JS, 'name.js')`
is the normal entry point (§2), and `print` is the host logger (§4). Where a
script settles Promises, `E.ProcessDeferred` is called at an idle boundary
(§8); no background threads are involved. WeakRef/FinalizationRegistry,
SharedArrayBuffer/Atomics, `normalize`, `Intl`, and the worker runtime already
have dedicated examples in §7.2–7.5 and §8.4; the unhandled-rejection hook is
shown in §12.5.
The module example in §12.9 relies on the loader callbacks from §2; the exact
specifier-to-source mapping is application-defined.

### 12.1. Syntax basics: `let`/`const`/TDZ, destructuring, parameters, spread, arrows, shorthand/computed, templates, numbers, hashbang

```javascript
// `var` is function-scoped; `let`/`const` live in the innermost block only.
var level = 'global';
{
  let level = 'block';                // shadows the global inside this block
  const limit = 3;                    // binding cannot be reassigned
  print(level, limit);                // block 3
}
print(level);                         // global

// A lexical binding exists before its initializer, but reading it is a TDZ error.
try {
  print(later);                       // ReferenceError, not `undefined`
} catch (e) {
  print(e instanceof ReferenceError); // true
}
let later = 20;
print(later);                         // initialized after the catch

// `for (let ...)` gives each iteration its own binding; arrows close over it.
var readers = [];
for (let i = 0; i < 2; i++) readers.push(() => i);
print(readers[0](), readers[1]());    // 0 1, not 2 2
```

```javascript
// Pattern parameters: defaults evaluate left-to-right; rest collects the tail.
var host = 'api';                     // also used by the shorthand below
function connect({host, port = 443} = {}, [first, ...segments], done = () => 0) {
  print(host + ':' + port + ':' + first + ':' + segments.join('/') + ':' + done());
  return arguments.length;            // unmapped when defaults/rest/patterns exist
}
connect({host: 'service'}, ['v1', 'users', '42']);

// Destructuring assignment needs parentheses around an object pattern.
var a, b;
({a, b: {c = 9} = {}} = {a: 1, b: {}});
print(a, c);                          // 1 9 (default from the nested pattern)

// Spread copies entries; call/construct spread expands an argument list.
var base = [1, 2];
var extended = [0, ...base, 3];
var opts = {retries: 2, ...{retries: 5, cache: true}}; // later keys win
function sum(x, y) { return x + y; }
class Point { constructor(x, y) { this.x = x; this.y = y; } }
print(extended.join(','), opts.retries, sum(...[2, 3]), new Point(...[4, 5]).x);

// Shorthand, computed names, methods and accessors are evaluated at creation.
var key = 'dynamic';
var obj = {
  host,                               // shorthand for `host: host`
  [key]: 7,                           // computed property name
  ['m' + 1]() { return this.host; },  // computed method; `this` is `obj`
  get size() { return 1; },           // getter
  set size(v) { this.forced = v; }    // setter
};
print(obj.dynamic, obj.m1(), obj.size);
obj.size = 2; print(obj.forced);      // assignment runs the setter

// Arrows capture `this` lexically and have no `prototype` (not constructible).
var counter = {n: 0, inc: function () { var f = () => ++this.n; return f(); }};
print(counter.inc(), 'prototype' in (() => 0));
```

```javascript
#!/usr/bin/env corvus
// The hashbang must be the first line of its own script; the parser skips it.
var name = 'Ada', n = 2;
print(`hello ${name}, attempt ${n + 1}`); // interpolation evaluates expressions

function tag(strings, value) {
  // `strings[0]` is cooked (real newline); `strings.raw[0]` keeps backslash-n.
  print(JSON.stringify(strings[0]), JSON.stringify(strings.raw[0]), value);
  return 'tagged';
}
tag`a\n${'x'}`;                       // tagged template receives raw strings too

// Binary/octal literals, exponentiation and digit separators are all supported.
print(0b1010, 0o17, 2 ** 3 ** 2, 2 ** -1); // 10 15 512 0.5 (right-associative **)
var budget = 1_000_000;               // separators do not change the value
budget **= 2;                         // exponentiation assignment
print(budget);
```

```pascal
// Run each block separately; the name appears in errors and breakpoints (§2).
E.Evaluate(JS, 'syntax.js');
```

### 12.2. Classes: `extends`/`super`, static, getters/setters, computed names, fields, private brand, static blocks; primitive wrappers and non-strict boxing

```javascript
const key = 'size';
class Shape {
  static kind = 'shape';               // static field on the constructor
  static { this.registered = true; }   // static block runs once at definition
  constructor(w, h) {
    this.w = w; this.h = h;
    this[key] = w * h;                 // computed instance field name
  }
  get area() { return this[key]; }     // getter
  set area(v) { this[key] = v; }       // setter
  describe() { return 'shape'; }       // base implementation used by super
  static make(w, h) { return new Box(w, h); } // static method
}
class Box extends Shape {
  #secret = 7;                         // private instance field
  static #count = 0;                   // private static field
  constructor(w, h) { super(w, h); Box.bump(); } // super() before `this`
  static bump() { this.#count++; }     // private static access via the constructor
  peek(o) { return o.#secret; }        // brand check: only a real Box works
  has(o) { return #secret in o; }      // private-brand test
  static total() { return this.#count; }
  get area() { return super.area + 1; } // getter override through `super`
  set area(v) { super.area = v - 1; }   // setter override through `super`
  describe() { return super.describe() + ':' + this.#secret; }
}
var b = Box.make(3, 4);
print(b.describe(), b.has(b), Box.total(), Shape.registered);
try { b.peek({}); } catch (e) { print(e instanceof TypeError); } // brand failure
```

```javascript
// Calling a wrapper as a function converts; `new` creates a wrapper object.
var s = new String('ab'), n = new Number(5), f = new Boolean(false);
print(typeof s, s instanceof String, s.length, s[0], n.valueOf(), f.toString());
print(String(5), typeof Number('5'), Boolean(0)); // primitive results

// Object(primitive) performs ToObject, the same conversion as non-strict `this`.
var os = Object('xy'), on = Object(7), ob = Object(false);
print(os instanceof String, os[1], on instanceof Number, ob.valueOf());
function loose() { return typeof this; }          // boxes primitives in sloppy mode
function strict() { 'use strict'; return typeof this; } // keeps the primitive
print(loose.call(5), strict.call(5));             // object number
print(Object.prototype.toString.call(5), Object.prototype.toString.call(null));

// Base ES5.1 generic methods and exact formatting remain available.
var list = {0: 'a', 1: 'b', length: 2};
print(Array.prototype.slice.call(list).join(',')); // generic ToUint32 length
print((1.005).toFixed(2), (123.456).toPrecision(4)); // decimal-aware rounding
print('a,b,c'.split(',', 2).join('|'));           // limit is ToUint32
print([3, 1, 2].sort((a, b) => a - b).join(','), new Date(NaN).getTime());
```

```pascal
// Both blocks are ordinary scripts; no special host registration is needed.
E.Evaluate(JS, 'classes.js');
```

### 12.3. `Symbol`/iterator/`for...of`, generators (`yield`, `yield*`, `next`, `return`, `throw`), well-known symbols, `Symbol.species`

```javascript
// Symbols have identity; Symbol.for uses a per-heap string-keyed registry.
var local = Symbol('id'), same = Symbol('id'), shared = Symbol.for('id');
print(local === same, local === shared, Symbol.keyFor(shared), local.description);

// An iterable supplies a fresh iterator; `return` is called on early exit.
var closed = false;
var range = {
  from: 1, to: 3,
  [Symbol.iterator]() {
    var i = this.from, to = this.to; // state is per iterator, not per iterable
    return {
      next() { return i <= to ? {value: i++, done: false}
                              : {value: undefined, done: true}; },
      return() { closed = true; return {done: true}; }
    };
  }
};
for (var x of range) { print('x', x); if (x === 2) break; } // break calls return
print(closed, [...range].join(',')); // spread obtains a new iterator
```

```javascript
// `yield*` delegates next/return/throw to the inner generator.
function* inner() { yield 1; return 'inner-done'; }
function* outer() {
  var r = yield* inner();            // completes after the inner return value
  var received = yield r;            // value sent by the next `next(arg)`
  try { yield received; } catch (e) { yield 'caught:' + e; }
}
var it = outer();
print(JSON.stringify(it.next()));           // {value:1,done:false}
print(JSON.stringify(it.next('send')));     // yields 'inner-done'
print(JSON.stringify(it.next('again')));    // yields 'again'
print(JSON.stringify(it.throw('boom')));    // caught inside the generator

// `return` runs `finally`; generator methods and symbols work as expected.
function* cleanup() { try { yield 'a'; yield 'b'; } finally { print('finally'); } }
var c = cleanup(); c.next();
print(JSON.stringify(c.return(9)));          // finishes via return(), runs finally
var obj = {*values() { yield 10; }};
var g = obj.values();
print(g[Symbol.iterator]() === g, Object.prototype.toString.call(g));
```

```javascript
// Built-in string/array operations dispatch through well-known symbols.
var matcher = {[Symbol.match](s) { return 'M:' + s; }};
print('abc'.match(matcher));                 // custom String.prototype.match
var prim = {[Symbol.toPrimitive](hint) { return hint; }};
print(String(prim), +prim);                  // 'string' then 'number' hint
print(Object.prototype.toString.call(Promise.resolve())); // Symbol.toStringTag
var spreadable = {0: 'a', length: 1};
spreadable[Symbol.isConcatSpreadable] = true;
print([0].concat(spreadable).join(','));     // 0,a

// Built-ins derive result objects from `constructor[Symbol.species]`.
class MyArray extends Array {}
var a = new MyArray(); a.push(1, 2);
print(a.map(x => x * 2) instanceof MyArray); // true (species is inherited)
function Factory(n) { this.n = n; }
Factory[Symbol.species] = Factory;
var plain = [1, 2]; plain.constructor = Factory;
var mapped = plain.map(x => x + 1);
print(mapped instanceof Factory, mapped.n, mapped[0]); // custom species ctor
class MyPromise extends Promise {}
print(new MyPromise(r => r(1)).then(v => v) instanceof MyPromise); // Promise species
```

```pascal
// One script per block; generator results are plain JS values, no host setup.
E.Evaluate(JS, 'symbols_generators.js');
```

### 12.4. `async`/`await`, `for await...of`, `Symbol.asyncIterator`, async generators, async iterator helpers

```javascript
// An async function returns a Promise; `await` suspends without blocking.
print('before');
(async function () {
  print('start');
  var value = await Promise.resolve(3); // continuation is a microtask
  print('after-await', value);
  try { await Promise.reject('bad'); } catch (e) { print('caught', e); }
  var obj = {v: 4, async m() { return this.v + await 1; }}; // async method
  print('method', await obj.m());
})();
print('after-call');                    // runs before 'after-await'
```

```javascript
// Async iterables expose [Symbol.asyncIterator]; next() returns a Promise.
var ticks = {
  [Symbol.asyncIterator]() {
    var i = 0;
    return {
      next() { return Promise.resolve(i < 2
        ? {value: i++, done: false} : {done: true}); },
      return() { return Promise.resolve({done: true}); } // for early break
    };
  }
};
(async function () {
  for await (var x of ticks) print('async-for', x);             // async source
  for await (var x of [Promise.resolve('p'), 'q']) print('sync', x); // awaited values
  for await (var x of (function* () { yield 'g'; })()) print('sync-gen', x);
})();                                    // Async-from-Sync wraps a sync generator
```

```javascript
// Async generators yield Promises; return/throw also return Promise results.
async function* feed() {
  yield Promise.resolve(1);
  await 0;                               // suspension inside the generator
  yield 2;
}
(async function () {
  var it = feed();
  print(JSON.stringify(await it.next()));  // {value:1,done:false}
  print(JSON.stringify(await it.return(9))); // finishes the generator

  // Async iterator helpers are lazy; toArray()/reduce() consume the iterator.
  var values = await AsyncIterator.from(feed()).take(1)
    .map(async x => x * 10).toArray();   // async callbacks are awaited
  print('map/take', values.join(','));
  var tail = await AsyncIterator.from([1, 2, 3]).drop(1)
    .flatMap(x => [x, x * 10]).toArray();
  print('drop/flatMap', tail.join(','));  // 2,20,3,30
  await AsyncIterator.from([1, 2]).forEach(x => print('forEach', x));
  print('some/every/find',
    await AsyncIterator.from([1, 2]).some(x => x === 2),
    await AsyncIterator.from([1, 2]).every(x => x > 0),
    await AsyncIterator.from([1, 2]).find(x => x > 1));
  print('reduce', await AsyncIterator.from([1, 2, 3]).reduce((a, b) => a + b, 0));
})();
```

```pascal
// Microtasks drain at the end of Evaluate; host-gated work needs pumping.
E.Evaluate(JS, 'async.js');
E.ProcessDeferred;
```

### 12.5. `Promise`/`queueMicrotask`, modern Promise API, `Reflect`, prototype-cycle rejection

```javascript
// Promise callbacks are microtasks; the current script always finishes first.
var order = ['sync'];
var p = new Promise((resolve, reject) => resolve(7));
p.then(v => { order.push('then:' + v); return v + 1; }) // chained fulfillment
 .then(v => order.push('chain:' + v))
 .catch(e => order.push('error:' + e));
Promise.resolve({then(resolve) { resolve('thenable'); }}) // thenable assimilation
  .then(v => order.push(v));
Promise.all([Promise.resolve(1), 2]).then(v => order.push('all:' + v.join(',')));
Promise.race([Promise.resolve('fast')]).then(v => order.push('race:' + v));
queueMicrotask(() => order.push('microtask')); // same per-engine queue
Promise.resolve().then(() => print(order.join(',')));
```

```javascript
// ES2019-2026 additions compose without changing the base Promise contract.
(async function () {
  await Promise.resolve(1).finally(() => print('finally')); // runs either way
  var settled = await Promise.allSettled([Promise.resolve(1), Promise.reject('x')]);
  print('allSettled', settled[0].status, settled[1].status, settled[1].reason);
  print('any', await Promise.any([Promise.reject('x'), Promise.resolve(2)]));
  var deferred = Promise.withResolvers(); // {promise, resolve, reject}
  deferred.promise.then(v => print('withResolvers', v));
  deferred.resolve('ok');
  print('try/args', await Promise.try((a, b) => a + b, 2, 3));
  try { await Promise.try(() => { throw new Error('t'); }); }
  catch (e) { print('try/throws', e.message); }
})();
```

```javascript
// Reflect methods return booleans for failures and expose internal operations.
var target = {a: 1}, receiver = {a: 10};
print(Reflect.get(target, 'a', receiver), Reflect.has(target, 'a')); // 10 true
print(Reflect.set(target, 'a', 2, receiver), target.a, receiver.a); // receiver updated
print(Reflect.defineProperty(target, 'b', {value: 3, enumerable: true}));
print(Reflect.ownKeys(target).length, Object.getOwnPropertySymbols(target).length);
function Base() {} function Derived() {}
var made = Reflect.construct(Base, [], Derived); // newTarget selects the prototype
print(made instanceof Base, made instanceof Derived);
print(Reflect.apply(Math.max, null, [1, 5]));    // apply without Function.prototype

// A cyclic prototype chain is rejected by both setters with TypeError.
var a = {}, b = Object.create(a);                // b already inherits from a
try { Object.setPrototypeOf(a, b); } catch (e) { print('cycle1', e instanceof TypeError); }
try { Reflect.setPrototypeOf(a, b); } catch (e) { print('cycle2', e instanceof TypeError); }
```

```pascal
// Host-side unhandled-rejection diagnostics; the reason is a borrowed value.
type
  THost = class
  public
    procedure Rejected(AEngine: TJSEngine; const AReason: TJSValue);
  end;

procedure THost.Rejected(AEngine: TJSEngine; const AReason: TJSValue);
begin
  WriteLn('unhandled: ', AReason.ToString); // valid only during this callback
end;

var E: TJSEngine;
    Host: THost;
begin
  E := TJSEngine.Create;
  Host := THost.Create;
  try
    E.OnUnhandledRejection := @Host.Rejected;
    E.Evaluate('Promise.reject(new Error("boom"))', 'reject.js');
    WriteLn(E.UnhandledRejectionCount); // incremented after the microtask drain
  finally
    Host.Free;
    E.Free;
  end;
end;
```

### 12.6. `Map`/`Set`/`WeakMap`/`WeakSet`, `getOrInsert*`, ES2025 Set methods, `groupBy`, sync Iterator helpers

```javascript
// Map preserves insertion order and uses SameValueZero for keys.
var m = new Map([['a', 1], ['b', 2]]);
m.set('c', 3).set('a', 4);              // updating an existing key keeps its place
print(m.size, m.get('a'), m.has('nope'));
m.set(NaN, 'nan'); print(m.get(NaN));   // NaN equals NaN for Map/Set keys
for (var [k, v] of m) print('entry', k + ':' + v); // destructured entries iterator

// Set de-duplicates with the same key rule; keys() is an alias for values().
var s = new Set([1, 2, 2, NaN]);
print(s.size, s.has(NaN), s.has(-0) === s.has(0));
print([...s.keys()].join(','));

// Weak collections require object or unregistered-symbol keys and have no size.
var key = {}, other = {};
var wm = new WeakMap([[key, 'secret']]), ws = new WeakSet([key]);
print(wm.get(key), wm.has(other), wm.get(1) === undefined, ws.has(key));
wm.set(other, 2); ws.add(other);        // set/add require a valid weak key
print(wm.delete(key), ws.delete(key));
try { wm.set(Symbol.for('registered'), 1); } // registered symbols cannot be weak keys
catch (e) { print('weak', e instanceof TypeError); }
```

```javascript
// getOrInsert returns the existing value or stores the supplied default.
var counts = new Map();
counts.getOrInsert('a', 0);             // inserts 0
counts.set('a', counts.get('a') + 1);
print('count', counts.get('a'), counts.getOrInsert('b', 5)); // 1 5
counts.getOrInsertComputed('c', k => k.length); // callback only when absent
print('computed', counts.get('c'), counts.getOrInsertComputed('c', () => 99));
var wm = new WeakMap(), k = {};
print('weakDefault', wm.getOrInsert(k, 1), wm.getOrInsert(k, 2)); // 1 1

// groupBy: Object.groupBy -> null-prototype object, Map.groupBy -> Map.
var oddEven = Object.groupBy([1, 2, 3, 4], x => x % 2 ? 'odd' : 'even');
var mapGroup = Map.groupBy([1, 2, 3, 4], x => x % 2);
print(Object.getPrototypeOf(oddEven) === null, oddEven.odd.join(','),
      mapGroup instanceof Map, mapGroup.get(1).join(','));

// ES2025 Set methods also accept set-like objects (size/has/keys).
var a = new Set([1, 2, 3]), b = new Set([3, 4]);
print('setOps', a.union(b).size, a.intersection(b).size,
      a.difference(b).size, a.symmetricDifference(b).size);
print('setPred', a.isSubsetOf(new Set([1, 2])), a.isDisjointFrom(new Set([9])));

// Sync iterator helpers are lazy; toArray()/reduce() are terminal operations.
print('helpers',
  [1, 2, 3, 4].values().filter(x => x % 2 === 0).map(x => x * 10).toArray().join(','),
  Iterator.from([1, 2, 3]).take(2).reduce((x, y) => x + y));
```

```pascal
// All collection/generator helpers here are synchronous: one Evaluate is enough.
E.Evaluate(JS, 'collections.js');
```

### 12.7. ES2015-17 statics/methods, ES2019-21 syntax, ES2019-26 library, RegExp flags and Unicode, `BigInt`

```javascript
// ES2015-17 statics work on primitives and generic array-likes alike.
print(Number.isFinite(1), Number.isNaN(NaN), Number.isInteger(2),
      Number.isSafeInteger(2 ** 53), Number.parseInt('42px'),
      Number.parseFloat('3.5'));
print(Math.trunc(-1.9), Math.sign(-5), Math.cbrt(8), Math.hypot(3, 4));
print(Array.from('ab', c => c + '!').join(''), Array.of(1, 2).length);
print([1, 2, 3].find(x => x > 1), [1, 2, 3].findIndex(x => x > 1));
var arr = [1, 2, 3]; arr.fill(0, 1); arr.copyWithin(0, 2);
print([...arr.keys()].join(','), [...arr.entries()].length, arr.includes(0));
var sym = Symbol('s'), o = {[sym]: 1, a: 2};
print(Object.is(NaN, NaN), Object.assign({}, o).a, Object.values(o).join(','));
print(Object.entries(o).length, Object.getOwnPropertySymbols(o).length,
      !!Object.getOwnPropertyDescriptors(o)[sym]);
print('abc'.includes('b'), 'abc'.startsWith('a'), 'abc'.endsWith('c'),
      'x'.repeat(3), '😀'.codePointAt(0).toString(16),
      '7'.padStart(3, '0'), '7'.padEnd(3, '-'));
print(String.raw`a\nb`);                // raw text keeps the backslash-n

// ES2019-21 syntax: separators, ??, logical assignment, catch {}, optional chain.
var size = 1_000_000;                   // numeric separator
var choice = null ?? 'fallback';        // ?? only short-circuits null/undefined
var flags = {on: false};
flags.on ||= true;                      // assigns because false is falsy
flags.count ??= 0; flags.count &&= 5;   // first inserts 0, second keeps 0
try { throw 'ignored'; } catch { print('caught'); } // optional catch binding
var user = null;
print(size, choice, flags.on, flags.count,
      user?.profile?.name, user?.['x'], Math.max?.(1, 2)); // short-circuited
```

```javascript
// ES2019-26 library: non-mutating array helpers and well-formed strings.
var base = [3, 1, 2];
print(globalThis === this, base.at(-1), base.findLast(x => x < 3),
      base.findLastIndex(x => x < 3));
print(base.toSorted().join(','), base.toReversed().join(','),
      base.toSpliced(1, 1).join(','), base.with(0, 9).join(','),
      base.join(','));                 // original array is unchanged
print([1, [2, 3]].flat().join(','), [1, 2].flatMap(x => [x, x]).join(','));
print(Object.fromEntries([['a', 1]]).a, Object.hasOwn({a: 1}, 'a'));
var bad = 'a\uD800b';                   // lone surrogate
print(bad.isWellFormed(), bad.toWellFormed().length,
      '  x  '.trimStart().length, '  x  '.trimEnd().length);
print('a-b-a'.replaceAll('a', 'x'),
      [...'a1b2'.matchAll(/\d/g)].map(m => m[0]).join(','));
print(typeof Symbol.matchAll, String.fromCodePoint(0x1F600).length);

// Error, AggregateError, Math and well-formed JSON additions.
var err = new Error('bad', {cause: 42});
print(err.message, err.cause, Error.isError(err));
print(new AggregateError([1, 2], 'many').errors.join(','));
print(Math.f16round(1.337), Math.sumPrecise([0.1, 0.2, 0.3]));
print(JSON.stringify('\uD800'));       // lone surrogate becomes an escape
```

```javascript
// RegExp: `y` sticky, `s` dotAll, `d` indices, `u`/`v` Unicode sets, named groups.
var sticky = /a/y; sticky.lastIndex = 1;
print(sticky.test('ba'), sticky.lastIndex, sticky.flags, sticky.sticky); // true 2
print(/a.b/s.test('a\nb'), /(?<=A)B/.test('AB'), /(?<!A)B/.test('CB'));
var m = /(?<year>\d{4})-(?<month>\d{2})/d.exec('2026-12');
print(m.groups.year, m.indices.groups.month.join('-'), m.hasIndices);
print(/\p{L}/u.test('A'), /^[\p{L}&&\p{Lu}]$/v.test('A'),
      /^[\q{ab|cd}]$/v.test('ab'));    // property escapes, set ops, strings
print(/(?<x>a)|(?<x>b)/u.exec('b').groups.x); // duplicate names in alternatives
print(/(?<x>a)\k<x>/.test('aa'), /(?i:a)/.test('A')); // backref, inline modifier
print(RegExp.escape('a.b*c'));          // literal-safe pattern source

// BigInt is a separate type: `n` literals never mix with Number operands.
var big = 9007199254740993n;
print(typeof big, big + 1n, big / 2n, big ** 2n, 255n.toString(16));
print(BigInt.asIntN(8, 255n), BigInt.asUintN(8, -1n)); // wrapping to widths
try { print(big + 1); } catch (e) { print('mixed', e instanceof TypeError); }
```

```pascal
// Run each block separately; Promise microtasks drain at the Evaluate boundary.
E.Evaluate(JS, 'library.js');
```

### 12.8. `ArrayBuffer`/`DataView`/typed arrays, `Float16`/base64/hex, resizable/transferable, `Proxy`, proper tail calls, `using`/`await using`/`SuppressedError`

```javascript
// Typed arrays are views over a buffer; DataView is explicit about byte order.
var buf = new ArrayBuffer(8);
var u8 = new Uint8Array(buf); u8[0] = 255;
var u16 = new Uint16Array(buf, 2, 2); u16[0] = 0x1234;
var dv = new DataView(buf); dv.setUint16(4, 0xabcd);
print(u8.length, u16.byteOffset, u16[0], dv.getUint16(4),
      dv.getUint16(4, true));          // big-endian vs little-endian read
print(new BigInt64Array([1n, -1n])[1], new BigUint64Array([-1n])[0]);

// Float16, base64 and hex conversions are ES2026 additions.
var half = new Float16Array([1.5, 65504]);
var dv16 = new DataView(new ArrayBuffer(2)); dv16.setFloat16(0, 1.5);
print(half.join(','), dv16.getFloat16(0), Math.f16round(1.337));
var bytes = new Uint8Array([72, 105, 33]); // "Hi!"
print(bytes.toBase64(), Uint8Array.fromBase64('SGkh').join(','));
print(bytes.toHex(), Uint8Array.fromHex('486921').join(','));
var dest = new Uint8Array(4);
var written = dest.setFromHex('4869');   // returns {read, written}
print(written.read, written.written, dest.join(','));
```

```javascript
// Resizable buffers stay within maxByteLength; existing views follow resizes.
var b = new ArrayBuffer(4, {maxByteLength: 8});
var view = new Uint8Array(b);
b.resize(6); print(b.byteLength, view.length, b.resizable, b.maxByteLength);
b.resize(2); print(view.length);          // view shrinks with the buffer
var t = b.transfer(4);                    // detaches `b`, returns a new buffer
print(b.detached, t.byteLength, t.resizable);
var fixed = t.transferToFixedLength(4);   // fixed-length result
print(fixed.resizable, t.detached);
print(view[0]); // undefined: the view was detached with its source buffer
```

```javascript
// Proxy traps intercept internal operations; the target still holds the data.
var target = {a: 1};
var p = new Proxy(target, {
  get(t, k) { return k === 'a' ? 10 : t[k]; },   // overrides only `a`
  set(t, k, v) { t[k] = v * 2; return true; },   // must return Boolean
  has(t, k) { return k === 'hidden' || k in t; },
  ownKeys() { return ['a']; },                  // Object.keys consults it
  getOwnPropertyDescriptor(t, k) {
    return {value: t[k], writable: true, enumerable: true, configurable: true};
  },
  deleteProperty(t, k) { return delete t[k]; }
});
print(p.a, 'hidden' in p, Object.keys(p).join(','));
p.b = 4; print(target.b);                 // trap doubled the stored value
var fn = new Proxy(x => x + 1, {
  apply(t, thisArg, args) { return t(args[0]) * 2; } // callable trap
});
print(fn(3));
var Ctor = new Proxy(function (x) { this.x = x; }, {
  construct(t, args) { return {y: args[0]}; }        // `new` trap
});
print(new Ctor(7).y);
var revocable = Proxy.revocable({z: 1}, {});
revocable.revoke();                       // every subsequent trap throws
try { print(revocable.proxy.z); } catch (e) { print('revoked', e instanceof TypeError); }
```

```javascript
"use strict"; // proper tail calls are enabled only in strict mode
function walk(n) {
  if (n === 0) return 'done';
  return walk(n - 1);                     // direct tail call: constant stack
}
function even(n) { if (n === 0) return true; return odd(n - 1); } // mutual PTC
function odd(n) { if (n === 0) return false; return even(n - 1); }
print(walk(100000), even(100001));
```

```javascript
// `using` disposes in reverse order on block exit, return or throw.
var log = [];
{
  using first = {[Symbol.dispose]: function () { log.push('first'); }};
  using second = {[Symbol.dispose]: function () { log.push('second'); }};
  log.push('body');
}
print(log.join(','));                     // body,second,first
try {
  using bad = {[Symbol.dispose]: function () { throw 'dispose'; }};
  throw 'body';                           // original completion becomes `error`
} catch (e) {
  print(e instanceof SuppressedError, e.error, e.suppressed); // body, dispose
}

// `await using` awaits Symbol.asyncDispose when the async function exits.
var asyncLog = [];
async function work() {
  await using r = {[Symbol.asyncDispose]: async function () {
    await Promise.resolve(); asyncLog.push('closed'); // asynchronous cleanup
  }};
  asyncLog.push('body');
}
(async function () {
  await work();                            // disposal completes before resuming
  print(asyncLog.join(','));               // body,closed
})();
```

```pascal
// PTC and `using` are plain scripts; the async block needs the event loop.
E.Evaluate(JS, 'resources.js');
E.ProcessDeferred;
```

### 12.9. Modules: `import`/`export`, dynamic `import()`, `import.meta`, JSON modules, top-level await

```javascript
// app.js — source supplied by the host loader described in §2.
export const answer = 42;                // live, immutable import binding
export function inc(x) { return x + 1; }
export default 'app';                    // default export
```

```javascript
// main.js — static/default/namespace imports, dynamic import, TLA, import.meta.
import def, {answer, inc} from 'app.js'; // default plus named bindings
import * as ns from 'app.js';             // null-prototype namespace object
export {answer as fortyTwo} from 'app.js'; // named re-export with an alias
export * from 'app.js';                   // re-export all named exports

const lazy = await import('app.js');      // top-level await: Promise<namespace>
// The static JSON form is: import data from 'data.json' with { type: 'json' };
const data = await import('data.json', {with: {type: 'json'}}); // dynamic attributes

print(def, answer, inc(1), ns.answer, lazy.default, data.default.bonus);
print(import.meta.url, import.meta.hostTag); // filled by OnModuleImportMeta (§2)
```

```pascal
// Section 2 defines OnModuleResolve/OnModuleLoad/OnModuleImportMeta and the
// loader host: data.json is supplied there as the JSON text {"bonus":5}.
// `Evaluate` is for scripts; modules use EvaluateModule and return a Promise.
var NS: TJSValue;                        // Promise<namespace>, see §2
NS := E.EvaluateModule(JS, 'main.js');
E.ProcessDeferred;                       // settles TLA and dynamic import()
```

### 12.10. Extended `Intl` API (stub compatibility)

In addition to the base `NumberFormat`/`DateTimeFormat`/`Collator`/`PluralRules`,
a stub-compatible set is implemented: `Locale`/`RelativeTimeFormat`/`ListFormat`/
`DisplayNames`/`Segmenter`/`DurationFormat`, `supportedValuesOf`,
`Intl.__corvusStub`, `PluralRules.selectRange`, and `NumberFormat`/
`DateTimeFormat` extensions. New formatters use English data, the locale set
stays at six, `Segmenter` is simplified, and `Locale.maximize/minimize`
return `self`; there are currently no local `tests/` cases for these classes.

```js
print(typeof Intl.Locale, typeof Intl.RelativeTimeFormat,
  typeof Intl.ListFormat, typeof Intl.DisplayNames,
  typeof Intl.Segmenter, typeof Intl.DurationFormat); // function × 6
print(Intl.__corvusStub); // true
print(Intl.supportedValuesOf('calendar').length > 0); // true
var seg = new Intl.Segmenter('en-US', {granularity: 'word'}).segment('a b');
print(seg.containing(0).segment); // a
print(new Intl.Locale('en-US').maximize().toString()); // en-US
print(new Intl.PluralRules('en-US').selectRange(1, 1)); // one
```

### 12.11. Error coordinates and RegExp legacy statics

Raw coordinates of the last synchronous error are available in
`LastErrorSource`/`LastErrorLine`/`LastErrorColumn`; with a registered source
map, also in `LastErrorMappedSource`/`LastErrorMappedLine`/
`LastErrorMappedColumn`.

```pascal
try
  E.Evaluate('var x = ;', 'bad.js');
except
  on Ex: EJSSyntaxError do
  begin
    WriteLn(Ex.Message);
    WriteLn(E.LastErrorSource, ':', E.LastErrorLine, ':', E.LastErrorColumn);
  end;
end;
```

RegExp legacy statics are updated by `exec`/`test`:

```js
/a(b)/.exec('ab');
print(RegExp.lastMatch, RegExp.$1); // ab b
print(typeof RegExp.input, typeof RegExp.leftContext); // string string
```

Annex B HTML comments (`<!--`, `-->`) are allowed in Script goal only;
`Function.prototype.toString` returns the original function source (source
retention).

## 13. Lazy resolution of unknown identifiers (`OnResolveUnknownIdentifier`)

The hook lets a host create JS wrappers for Pascal objects on demand: when JS
reads an identifier that is absent from every lexical environment, `with`, and
the global object (including its prototypes), the engine invokes the callback
with the name. The host looks up the Pascal object; if found it creates or
returns a wrapper; if not it returns `False`, and the engine applies ordinary
missing-identifier semantics.

### 13.1. Public API

```pascal
type
  // AEngine — the same TJSEngine instance executing the JS code.
  // AName   — identifier text (UTF-16, UnicodeString).
  // AValue  — out value: when the result is True it must belong to this
  //           engine's heap (nil is treated as undefined).
  // Result True  — the name was found; the value is returned to JS.
  // Result False — the name was not found (AValue is ignored).
  TJSResolveUnknownIdentifierEvent = function(AEngine: TJSEngine;
    const AName: UnicodeString; out AValue: TJSValue): Boolean of object;

  TJSEngine = class
  ...
    property OnResolveUnknownIdentifier: TJSResolveUnknownIdentifierEvent
      read FOnResolveUnknownIdentifier write FOnResolveUnknownIdentifier;
  end;
```

By default the property is `nil`: the engine behaves as before, and the hook
is checked only on the unresolved-name branch (the hot path for resolved names
is unchanged).

### 13.2. Semantics

| JS operation | Behavior |
|---|---|
| `Doc` (read of an unknown name) | Hook is invoked. `True` — the value is returned and materialized as a global property; `False` — `ReferenceError: Doc is not defined`. |
| `typeof Doc` | Hook is invoked. `True` — the type string of the value; `False` — `'undefined'` without an exception. |
| `Doc()`, `new Doc()`, `Doc instanceof C`, `Doc + 1` | These are identifier reads: the hook is invoked. |
| `Doc += 1`, `++Doc`, `Doc++` | First read through the hook; after materialization the write goes to the global property. |
| `Doc` already resolved (local/param/`let`/`var`/global/`with`) | Hook is **not** invoked, even if the value is `undefined`. |
| TDZ (`let x; ... x` before initialization) | The original `ReferenceError`, no hook. |
| `Doc = 1` (plain assignment) | Hook is **not** invoked: non-strict creates an ordinary global, strict throws `ReferenceError`. |
| `delete Doc` | Hook is **not** invoked. If `Doc` was materialized, the property is deleted (`configurable = true`), and the next read invokes the hook again. |
| `globalThis.Doc`, `this.Doc` | Hook is **not** invoked: this is property access, not identifier resolution. |
| `for (Doc in obj)` / `for (Doc of it)` | Hook is **not** invoked: the loop target is a write, not a read. |
| `eval("Doc")`, `Function("return Doc")()`, module code | Hook is invoked when lookup reaches the global environment (including strict/module code). |
| `DebugGetVariable("Doc")` / `DebugVariableState` | Hook is **not** invoked. `DebugEvaluate` executes JS and may invoke the hook naturally. |

After a successful callback (`True`) the engine:

1. Checks whether the callback itself created a property with this name via
   `SetGlobal`/define. If the global object already has the property, the
   existing value is used (`AValue` does not overwrite it).
2. Otherwise creates an own global property with `writable = true`,
   `enumerable = true`, `configurable = true`. The value immediately becomes a
   GC root through the global property — no separate `Protect` is needed.
3. If the global object is non-extensible and the property could not be
   created, the value is still returned for the current read but is not cached:
   the next read invokes the hook again.

Note: a negative result is **not** cached. Repeated reads of an already
materialized name use the ordinary global object path and no longer invoke the
hook; `Doc === Doc` and `globalThis.Doc === Doc` preserve identity.

### 13.3. Callback contract

- The callback runs **synchronously on the engine thread** during VM execution.
- Calling `Evaluate`, `ExecuteFile`, `EvaluateModule`, `ProcessDeferred`, or
  `CollectGarbage` from the callback is **forbidden** (reentrancy and GC inside
  a native callback are not allowed).
- Create values only in **this** engine's heap:
  `AEngine.NewNumber/NewString/NewBoolean/NewObject/NewArray/WrapObject` etc.
  Values from another `TJSEngine` are not allowed.
- The returned `TJSValue` belongs to this engine; `nil` on `True` is treated
  as `undefined`.
- `EJSThrow` from the callback propagates as a JS exception; the property is
  **not** partially materialized. Other Pascal exceptions propagate normally.
- Recursion guard: re-entering unknown-identifier resolution during the
  callback immediately returns `False`; the flag is reset in `finally` even on
  an exception.
- Manipulate Pascal objects (create/find/free) only on the engine thread.
  Before freeing a Pascal object, ensure JS no longer references its wrapper or
  call `DetachObject`.
- The hook is per-`TJSEngine`: a second instance without the hook gets
  `ReferenceError` for the same name; worker engines do not inherit the host
  hook.

### 13.4. Example: a Pascal object registry

Below is a minimal registry created by the host application. It uses a `TList`
descendant (no generics or dynamic arrays, per project rules).

```pascal
type
  // One registered application object.
  THostEntry = class
  public
    Name: UnicodeString;      // name JS uses to access the object
    Obj: TObject;             // the Pascal object itself (owned by the app)
    Wrapper: TJSObject;       // its JS wrapper (nil until first access)
  end;

  // Entry list — a TList descendant, as required by the project architecture.
  THostEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): THostEntry;
    function FindByName(const AName: UnicodeString): THostEntry;
  end;

function THostEntryList.EntryAt(AIndex: Integer): THostEntry;
begin
  Result := THostEntry(Items[AIndex]);
end;

  THostBridge = class
  public
    Engine: TJSEngine;        // engine this bridge serves
    Entries: THostEntryList;  // owned by the bridge, freed in the destructor
    // Resolve is called by the engine when reading an unknown identifier.
    // AName  — JS identifier name (e.g. "Document" or "Doc").
    // AValue — out: put the wrapper value for JS here.
    // False  — the name is not registered: the engine throws ReferenceError.
    function Resolve(AEngine: TJSEngine; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
  end;

function THostEntryList.FindByName(const AName: UnicodeString): THostEntry;
var
  I: Integer;
begin
  Result := nil;
  // Linear search: the registry is small, O(N) is sufficient.
  for I := 0 to Count - 1 do
    if EntryAt(I).Name = AName then
      Exit(EntryAt(I));
end;
```

```pascal
function THostBridge.Resolve(AEngine: TJSEngine;
  const AName: UnicodeString; out AValue: TJSValue): Boolean;
var
  Entry: THostEntry;
begin
  // Default: not found; AValue is not filled.
  AValue := nil;
  Result := False;

  // AEngine must match the bridge engine: values from another heap are invalid.
  if AEngine <> Engine then
    Exit;

  // Look up the Pascal object by identifier name.
  Entry := Entries.FindByName(AName);
  if Entry = nil then
    Exit; // False: the engine applies ordinary missing-name semantics.

  // Create the wrapper once and register bindings if not created yet.
  // Repeated reads use the global property and do not reach this callback,
  // but the cache is also needed for delete + re-read.
  if Entry.Wrapper = nil then
  begin
    Entry.Wrapper := AEngine.WrapObject(Entry.Obj);
    // BindProperty/BindMethod register properties and methods of the Pascal
    // object here (application adapters).
  end;

  // Return the wrapper; True materializes the Document global property
  // (writable/enumerable/configurable = true).
  AValue := Entry.Wrapper;
  Result := True;
end;
```

Wiring the hook and running JS:

```pascal
Bridge := THostBridge.Create;
Bridge.Engine := E;
Bridge.Entries := THostEntryList.Create;
try
  DocEntry := THostEntry.Create;
  DocEntry.Name := 'Document';   // JS will read identifier Document
  DocEntry.Obj := AppDocument;   // owned by the application
  Bridge.Entries.Add(DocEntry);

  // The hook receives the TJSEngine context and the name; returns Boolean + out TJSValue.
  E.OnResolveUnknownIdentifier := @Bridge.Resolve;

  E.Evaluate(
    'let doc = Document;' +          // first access: hook creates the wrapper
    'doc.title = "hello";' +         // ordinary property access on the wrapper
    'print(doc.title);' +            // hello
    'print(Document === doc);' +     // true: the property is materialized
    'print(typeof MissingName);',    // undefined: hook returned False
    'lazy.js');
finally
  E.OnResolveUnknownIdentifier := nil; // clear the hook before freeing objects
  Bridge.Entries.Free;                 // free the registry and app entries
  Bridge.Free;
end;
```

### 13.5. Commented JS semantics examples

```js
// 1) Basic lazy read. The host registered Document -> wrapper.
let d1 = Document;               // hook invoked once, property created
let d2 = Document;               // hook NOT invoked: property found
print(d1 === d2);                // true — stable identity
print(globalThis.Document === d1); // true — materialized on the global object
print(Object.getOwnPropertyDescriptor(globalThis, 'Document').writable); // true
print(Object.getOwnPropertyDescriptor(globalThis, 'Document').enumerable); // true
print(Object.getOwnPropertyDescriptor(globalThis, 'Document').configurable); // true

// 2) Unknown name: the hook returns False.
try {
  let x = MissingName;           // ReferenceError: MissingName is not defined
} catch (e) {
  print(e instanceof ReferenceError); // true
}
print(typeof MissingName);       // 'undefined'; the hook was still invoked
print('MissingName' in globalThis); // false — negative results are not cached

// 3) Existing names take priority over the hook.
var local = 1;
print(local);                    // hook not invoked — var found
with ({ local: 42 }) {
  print(local);                  // 42; hook not invoked — found in with
}
{
  try {
    print(tdz);                  // ReferenceError before let initialization
  } catch (e) {}
  let tdz = 1;                   // TDZ: hook not invoked
}

// 4) Materialization and writes.
Document.value = 5;              // writes to the wrapper property, not the hook
Document;                        // hook not invoked again
Document += 1;                   // read+write of the materialized property
++Document.count;                // increment of the wrapper property

// 5) Deleting a materialized property.
print(delete Document);          // true (configurable = true)
let again = Document;            // next read invokes the hook again

// 6) Plain assignment and global property access.
// In non-strict code Unknown = 7 creates an ordinary global WITHOUT the hook.
// In strict code the same expression throws ReferenceError WITHOUT the hook.
print(globalThis.Document);      // property access: hook NOT invoked
```

```js
// 7) Hook returns True with UndefinedValue: the name exists with undefined.
// The host registered Lazy as undefined — no ReferenceError.
print(typeof Lazy);              // 'undefined'
print('Lazy' in globalThis);     // true — the property was materialized

// 8) Callback itself created the property via SetGlobal:
// the hook returned True, but the engine uses the existing value.
print(SelfMade);                 // value set by the callback

// 9) Dynamic scope (eval/with): after resolution the Reference is updated to
// the global environment, so a strict write does not throw a false ReferenceError.
eval('"use strict"; Doc.title = "via eval";');
print(Doc.title);                // via eval
```

### 13.6. Limitations and non-goals

- The hook does not turn the global object into a Proxy: `globalThis.name`,
  `Object.getOwnPropertyNames`, `in`, and similar checks do not create a
  wrapper before the first identifier read.
- Negative results are not cached; a materialized property is cached as an
  ordinary global property.
- `OnResolveUnknownIdentifier` is a per-engine setting; worker engines
  (`TJSWorker`/`TJSWorkerManager`) do not inherit it.
- Debugger `DebugGetVariable`/`DebugVariableState` do not create wrappers as a
  side effect of inspection; `DebugEvaluate` executes JS and may invoke the
  hook.
- There is no automatic synchronization of Pascal object deletion/`DetachObject`
  with the global property: deleting the property and calling `DetachObject`
  are the host's responsibility.
- If the global object is non-extensible, the value is not cached and the hook
  runs on every read (until the property appears by another path).

### 13.7. Lazy host properties, indexed properties and the wrapper cache

#### `OnResolveUnknownProperty`

```pascal
type
  // AOwner — owner wrapper (nil for a root name); AOwnerHost — its Pascal
  // object (nil for a root). AValue is a value of this engine; nil with True
  // means undefined.
  TJSResolveUnknownPropertyEvent = function(AEngine: TJSEngine;
    AOwner: TJSObject; AOwnerHost: TObject; const AName: UnicodeString;
    out AValue: TJSValue): Boolean of object;

  TJSEngine = class
  ...
    property OnResolveUnknownProperty: TJSResolveUnknownPropertyEvent
      read FOnResolveUnknownProperty write FOnResolveUnknownProperty;
  end;
```

The hook runs synchronously on the engine thread when an **ordinary** missing
property is read on a host wrapper (`TJSHostObject`), after own, prototype and
indexed properties are checked. Semantics:

- `True` + `AValue` resolves the property. If the callback created the property
  on the owner (`BindProperty`/`BindMethod`), that property is kept; otherwise
  the engine materializes `AValue` as an own data property of the owner with
  `writable=true`, `enumerable=true`, `configurable=true`. `nil` with `True`
  means `undefined`.
- `False` keeps ordinary missing-property semantics (`undefined`); the result
  is not cached.
- If the owner is non-extensible, the value is returned for the current read
  without caching; the next read calls the hook again.
- A materialized property behaves like an ordinary JS property: identity is
  stable, it participates in `in`/`Object.keys`/`delete`/IC, and it keeps the
  wrapper alive through the owner. There is no automatic synchronization with
  later Pascal object changes: dynamic properties and properties with setters
  should be bound with `BindProperty`/`BindIndexedProperty`.
- `EJSThrow` propagates as a JS exception without partial materialization;
  re-entering the hook during the callback returns `False`.
- Inside the callback `Evaluate`/`ExecuteFile`/`EvaluateModule`/`ProcessDeferred`/
  `CollectGarbage` are forbidden; values must belong to this engine's heap.

If `OnResolveUnknownIdentifier` is not assigned or returns `False`, the new hook
is called with `AOwner = nil` and `AOwnerHost = nil` for a root unknown
identifier. This lets one `OnResolveUnknownProperty` resolve the whole chain,
including `MyDocument`.

`OnResolveUnknownProperty` is invoked only for reads; writes/deletes/`in` of
missing names are not intercepted.

#### Wrapper cache

All wrappers created through `WrapObject` (including wrappers returned by
callbacks and indexed getters) are cached by the engine in a weak per-engine
cache. A repeated `WrapObject(Obj)` returns the same live non-detached wrapper;
after GC or `DetachObject`/`DetachHostObject` a new one is created. The cache is
not a GC root: a wrapper lives while a JS reference, `Protect`, or an owner
property refers to it. Call `DetachHostObject(Obj)` (or `DetachObject(Wrapper)`)
before freeing the Pascal object; if the host stores a wrapper pointer in a
Pascal field between calls, use `Protect`.

#### Indexed properties

```pascal
type
  TJSHostIndexedGetter = function(AObject: TObject;
    const AIndex: TJSValue): TJSValue of object;
  TJSHostIndexedSetter = procedure(AObject: TObject; const AIndex,
    AValue: TJSValue) of object;

procedure BindIndexedProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostIndexedGetter;
  ASetter: TJSHostIndexedSetter = nil);
```

An indexed property does not create an ordinary JS property. The special JS
syntax is:

```js
MyDocument.Content.Page[12].Text = 'This is text';
let text = MyDocument.Content.Page[12].Text;
MyDocument.Content.Page[12] = otherPage;   // when a setter is bound
let c = MyDocument.Content.Counter[1] += 2;
let old = MyDocument.Content.Counter[1]++;
let now = ++MyDocument.Content.Counter[1];
```

- `Content.Page` without an index (including `Content['Page']` and
  `var p = Content.Page`) throws `TypeError`.
- `Content.Page[12]` calls the getter with the raw `TJSValue` index (`number`
  12, string, boolean, `null`, object, BigInt, Symbol, etc.). The getter returns
  a value/wrapper; wrappers are cached by the engine.
- `Content.Page[12] = otherPage` calls the setter with the same raw index and
  value; without a setter, strict mode throws `TypeError` and sloppy mode
  ignores the assignment.
- Compound operations (`+=`, `*=`, `&&=`, `||=`, `??=`, etc.) and `++/--`
  evaluate the base and index once and call the getter/setter once each.
  `delete Content.Page[12]` is not supported.
- Ordinary objects and arrays keep standard semantics: the special path is
  enabled only for an indexed host-wrapper property.
- `in`/`Object.keys`/`for-in`/descriptors do not enumerate indexed properties;
  use ordinary properties for enumerable behavior.
- FPC does not allow published indexed properties, so `BindPublished` cannot
  bind them automatically; use `BindIndexedProperty` explicitly.

The host bridge example with indexed `Page` is below; a complete lazy DOM tree
example (`document.body.children[0]`) is in §8.3.14.

Host bridge example:

```pascal
type
  TPage = class
  public
    Text: string;
  end;

  TContent = class
  private
    FPages: TList; // TPage items
  public
    function PageAt(AIndex: Integer): TPage;
    property Pages: TList read FPages;
  end;

  TBridge = class
  public
    Engine: TJSEngine;
    function GetText(AObject: TObject): TJSValue;
    procedure SetText(AObject: TObject; const AValue: TJSValue);
    function GetPage(AObject: TObject; const AIndex: TJSValue): TJSValue;
    procedure SetPage(AObject: TObject; const AIndex, AValue: TJSValue);
    function ResolveProp(AEngine: TJSEngine; AOwner: TJSObject;
      AOwnerHost: TObject; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
  end;

function TBridge.GetPage(AObject: TObject; const AIndex: TJSValue): TJSValue;
var
  P: TPage;
  W: TJSObject;
begin
  P := TContent(AObject).PageAt(Trunc(AIndex.ToNumber));
  W := Engine.WrapObject(P);
  Engine.BindProperty(W, P, 'Text', @GetText, @SetText);
  Result := W;
end;
```

```pascal
// When creating the Content wrapper:
Engine.BindIndexedProperty(ContentWrapper, Content, 'Page',
  @Bridge.GetPage, @Bridge.SetPage);

// OnResolveUnknownProperty for Content:
// AOwnerHost = TDocument => return a wrapper for TDocument.Content with the
// indexed Page property already bound.
```

```js
MyDocument.Content.Page[12].Text = 'This is text';
print(MyDocument.Content.Page[12].Text); // This is text
```
