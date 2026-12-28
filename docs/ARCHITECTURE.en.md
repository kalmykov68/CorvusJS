> English translation of the Russian original: [ARCHITECTURE.md](ARCHITECTURE.md).

# CorvusJS — architecture and plan

## 0. Quick orientation for a new chat

**State:** a working ES5.1 engine plus an ES2015–ES2026 subset (let/const,
classes, arrows, spread/destructuring, `Symbol`/iterator/`for-of`,
generators/`yield`/`yield*`, `async`/`await`, template literals,
`Map`/`Set`/`WeakMap`/`WeakSet`, `WeakRef`/`FinalizationRegistry` with a
post-GC cleanup queue, host-driven worker runtime (`TJSWorker`), `SharedArrayBuffer`/`Atomics`,
`String.prototype.normalize`, practical `Intl` + extended stub-compatible `Intl`
(see §15.81), `Promise`/`queueMicrotask`, `Reflect`, `**`, RegExp `y`,
and ES2015–ES2017 library statics), implemented
ES2019–ES2026 syntax/library features (`?.`, `??`, logical assignment,
numeric separators, optional catch binding, hashbang, `globalThis`,
Array/String/Object/Promise/Set/Error/Math/JSON additions, Iterator helpers,
`String.matchAll`), module top-level await (ASY-4), `BigInt` (BIN-4),
ArrayBuffer/DataView/typed arrays (BIN-1, including base64/hex,
resizable/transferable buffers and integer-indexed descriptor internals),
`Proxy`/`Proxy.revocable` (full
traps and invariant matrix), ES2025 Set methods, Promise.try/withResolvers,
`using`/`await using`, `DisposableStack`/`AsyncDisposableStack`,
`Array.fromAsync`, console/source maps/heap snapshot, RegExp legacy statics,
Annex B HTML comments in Script goal, and source retention for
`Function.prototype.toString`, and Unicode RegExp
(`s`, named groups, lookbehind,
`d`, `u`, `v`, `\p{...}`) with bytecode, a stack VM and mark & sweep GC; build and
tests are green. Test262: ES5.1 — 8087/8087 files (15269/15269 runs), curated
supported-subset — 7306/7306 (14419/14419). Full Test262 with the explicit
`$262` harness (`run_full.py --include-all`, Test262 commit
`e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2, 2026-12-28):
**86 165 passed / 17 587 failed / 103 752 runs (83.049%)**, timeout 0, crash 0,
parse-error 581, 294 fixtures excluded (0 non-fixture). This is a whole-corpus
measurement, not a 100% ES2026 claim; `$262.createRealm` is `manual_review` and
scheduled as a separate multi-realm session (rep54 classify_exclusion scan:
275 files / 533 expected runs in normal mode; 551 failed runs with createRealm
in the full run); the remaining out-of-scope/accepted debt is listed in
§24.10 and §24.10.0. W3-0, HOST-4, F12, BIN-3, HOST-1,
and HOST-3 are closed; **R-1a/R-1b are closed under ALG-3** (§24.5,
§24.10.1b): tagged Pike VM for backref-free patterns plus an explicit-stack
backtracking VM with undo log/memoization for backrefs. Per-match `RangeError`
remains only on NP-hard backref fragments and fallback cases. The engine public API is `TJSEngine`
(`src/jsengine.pas`), and the worker host API is `TJSWorker`
(`src/jsworker.pas`). Latest checkpoints: F12 (host worker runtime),
HOST-4 (`WeakRef`/`FinalizationRegistry`), W3-0 closure (Proxy, typed arrays/Base64/resizable,
Set/Promise/asyncDispose), R-1a/R-1b closure (ALG-3),
`TJSEngine.HasLiveWrapperForObject`, BIN-1 (typed arrays), BIN-4 (BigInt),
ASY-4 (top-level await), ASY-2 (`async`/`await`), ASY-1 (generators),
`5bd40b9` (documentation/handoff), `5a71a9c` (Unicode RegExp), `97bbbd6`
(ES2019–ES2026 syntax/library/iterators), `69e4b58` (roadmap).

**Verification:**
```
./compile.sh
./tests/run_tests.sh
```
`run_tests.sh` builds the CLI, runs `tests/cases/*.js` against `.expected`,
REPL/debug_cli pipe sessions, differential fuzzing against Node, and launches
`thread_test`, `workers_test`, `gc_test`, `host_test`, `deferred_test`,
`unhandled_test`, `debug_test`, `threaded_runner_test`, `budget_test`,
`events_test`, `protect_test`, `fs_test`, `intl_file_test`,
`intl_programmatic_test`, `memory_test`, `modules_test`. Test262 is run separately:
`python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000` and
`python3 tests/test262/run_es2015.py --jobs 8 --fail-samples 3000`
(curated ES2015–ES2026 supported subset; reports `tests/test262/report-es5.json`,
`report-es2015.json`). Full Test262 is a milestone-only run:
`python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262
--jobs 16 --timeout 300 --include-all` (artifacts `tmp/repro/full_after_rep53.*`,
report `bugs/rep54.txt`). Release: `./scripts/package_release.sh`. Microbenchmarks:
`python3 bench/run_compare.py --runs 3`; application-level:
`python3 bench/run_compare.py --benchmark bench/app_bench.js --runs 3`.
The practical perf reference is the application-level scenario and the gap to BESEN;
exact absolute microbenchmark numbers are not a goal of the project.

**Where to start reading the code:**
1. `AGENTS.md` — hard limitations and rules.
2. `src/jsengine.pas` — entry point and ownership of subsystems.
3. `src/jscore.pas` — values, objects, properties, environments, arena.
4. `src/jslexer.pas` → `jsparser.pas` → `jscompiler.pas` → `jsvm.pas` — the pipeline.
5. `src/jsbuiltins.pas` → `jsstdlib.pas` / `jscollections.pas` /
   `jspromise.pas` / `jsjson.pas` / `jsdate.pas` / `jsregex.pas` — built-in
   objects; `src/jsmodules.pas` — module records/linking/live bindings;
   `src/jsproxy.pas` — Proxy/revocable; `src/jstypedarray.pas` —
   ArrayBuffer/DataView/typed arrays/Base64; `src/jsbigint.pas` — BigInt;
   `src/jsunicode.pas` — generated Unicode tables
   (`python3 scripts/gen_unicode_regex.py`); `ui/` — Lazarus/LCL editor and
   debugger example (`ui/README.md`).

Stage C is closed (C3a/C3b host async, C4a/C4b Intl, C0/R-1a/R-1b/C1/C2
RegExp and SAB); C4b implemented embedded Intl data for
en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY; on 2026-12-27 an extended
stub-compatible `Intl` API was added (`Locale`/`RelativeTimeFormat`/`ListFormat`/
`DisplayNames`/`Segmenter`/`DurationFormat`/`supportedValuesOf`/`selectRange`
and NumberFormat/DateTimeFormat extensions, en-US data, six locales; §15.81).
Full CLDR is not on the plan. Stage D
(Temporal/decorators/source phase imports/browser
Worker/importScripts) is externally blocked; `$262.createRealm` is a separate
planned multi-realm session (§24.10, §24.10.7), not Stage D. Post-C
closeout on 2026-12-23 closed Waves 1–3 (function/parser, destructuring,
RegExp) and W4–W7 (residual correctness, GC/weak+host, tooling/Intl, further
perf); `Array.fromAsync`, `DisposableStack`/`AsyncDisposableStack`, `console`,
source maps, heap snapshot, module CLI, binary FS, ephemeron WeakMap, and
symbol GC are implemented. Remaining accepted debt is in §24.10. The next
unblocked track is further post-C stabilization under the canonical matrix;
Stage D is not next. Host tooling
(outside ES conformance): `TJSEngineRunner` runs a private `TJSEngine` on a
separate thread (§15.83, USER §8.5, implemented); DAP was assessed as a
separate adapter and is not scheduled now.

**Order of work on a task:** update the decision/plan in this document → implement
in `src/` → add/update a test in `tests/cases/` → `./compile.sh` and
`./tests/run_tests.sh` → update module headers, comments and the checklist.

## 1. Goal

Implement a JavaScript engine in Free Pascal compatible with **ECMA-262 5.1**
(in early drafts — ES3.1), suitable for:

- running scripts from the command line (`JScript file.js`, `JScript -e`),
  pipe REPL and CLI debugger;
- embedding into Lazarus/FPC applications via the public API `jsengine.pas`.

The engine does not depend on LCL. External dependencies — only RTL/FCL from the FPC distribution.

## 2. Design decisions

| Decision | Choice | Reason |
|---|---|---|
| Target specification | ECMA-262 5.1 in full | Customer requirement |
| Value model | `TJSValue` — a class; objects — descendants | TList stores pointers; no dynamic arrays and no generics |
| Collections | mutable — only descendants of `TList`; static arrays — for fixed tables | Hard project limitation; no dynamic arrays and no generics |
| Streams/buffers | `TMemoryStream` (bytecode), `TFileStream` (I/O) | RTL streams are not collections of objects |
| Memory | arena `TJSHeap` + exact mark & sweep GC; `Protect/Unprotect` for the host | A long-lived engine must not grow linearly; GC manages values, environments and prototypes |
| Strings | `UnicodeString` (UTF-16) inside, UTF-8 at the boundaries | ES semantics: length/indices/RegExp in UTF-16 code units |
| Execution | AST → bytecode → stack VM | Customer requirement; there is no AST interpreter |
| Bytecode | packed stream: 1 byte opcode + int32 operands, `TMemoryStream` | Compactness and speed; TMemoryStream is an RTL buffer |
| Name resolution | dynamically over `TJSEnv`; simple functions — frame slots | Needed for `with`, direct `eval`, hoisting, `arguments`; slots eliminate env for ordinary locals |
| RegExp | own backtracking engine (`jsregex.pas`) | Exact ECMAScript semantics |
| Control flow | jumps for `return/break/continue`; exceptions only for `throw` | Stack VM; `finally` is compiled inline |
| Arrays | dense `FElements` for ordinary indices + sparse `TJSPropertyMap` fallback; `Length` field | Speed of ordinary arrays with correct holes/descriptors/length |
| Sources | `src/`, CLI — root `JScript.lpr` | Clean separation of engine and CLI |
| Module comments | mandatory header with purpose and principle of operation | Quick location of causes of errors and extension points |
| Code comments | mandatory for non-trivial functions and key points | Understanding algorithms and safe extension |
| Public API | a single class `TJSEngine` | The engine is embedded as a single class |
| Concurrency | multiple instances in different threads | No global mutable state; heap/env/VM isolation |

## 3. Project layout

```
README.md                  quick start, build, CLI, API, release (EN)
README.ru.md               Russian version of the README
LICENSE                    MIT
.gitignore                 build artifacts and temporary directories
.github/workflows/ci.yml   GitHub Actions: build + run_tests + smoke benchmark
compile.sh.orig            original build script (do not modify)
compile.sh                 build CorvusJS
JScript.lpi / JScript.lpr  Lazarus project + CLI
scripts/package_release.sh release archive with date, checksum and contents
scripts/gen_unicode_regex.py Unicode table generator from UCD
AGENTS.md                  project rules
docs/ARCHITECTURE.md       this document
src/
  jscore.pas               values, objects, properties, environment, arena, GC,
                           Protect/free-list, conversions and numbers
  jslexer.pas              ES5 lexer (contextual regex literals, ASI)
  jsast.pas                AST nodes
  jsparser.pas             ES5.1 parser
  jsopcode.pas             opcodes, TJSChunk, writer/reader, pc/line table
  jscompiler.pas           AST → bytecode, jump patching, hoisting
  jsvm.pas                 stack VM: calls, closures, exceptions, eval
  jsdefer.pas              deferred call/timer queue (M13)
  jsdebug.pas              debugger state, breakpoints, source registry
  jsfs.pas                 opt-in file I/O, sandbox-root and fs.* (M16)
  jsdisasm.pas             disassembler (compiler tests, debugging)
  jsregex.pas              RegExp: pattern, backtracking matcher, exec/test,
                           u/v and property escapes
  jsunicode.pas            generated Unicode tables (GC/Script/SCX/binary)
                           for RegExp
  jsbuiltins.pas           base Object/Function/Array/String/Error
  jsstdlib.pas             String/Number/Boolean/Math/Function/Object statics,
                           Array extras, Reflect, ES2015–ES2017 statics,
                           global functions
  jscollections.pas        Map/Set/WeakMap/WeakSet and their iterators
  jspromise.pas            Promise, queueMicrotask, reactions via microtasks
  jsjson.pas               JSON.parse / JSON.stringify
  jsdate.pas               Date
  jsengine.pas             public embedding API (TJSEngine)
tests/
  cases/*.js, *.expected    functional tests
  run_tests.sh              build, JS/REPL tests and all auxiliary tests
  thread_test.lpr           isolation of several engines in threads (with auto-GC)
  gc_test.lpr               GC, Protect/Unprotect, prototypes, bound functions
  host_test.lpr             Pascal object API (M12)
  deferred_test.lpr         queue/timers/M13.4/M17
  debug_test.lpr            breakpoints/stepping/stack/variables/M14/M57
  budget_test.lpr           StepLimit/TimeLimit/Cancel/deferred budget
  events_test.lpr           host-events EmitEvent/subscribers
  protect_test.lpr          DebugValueLifetime/quarantine
  fs_test.lpr               opt-in I/O/sandbox/M16/M23
  memory_test.lpr           MemoryLimit/EJSMemoryLimitExceeded
  bench_bindings.lpr        dev measurement of the cost of binding lookup
  lexer_dump.lpr            dev utility: token dump
  parser_test.lpr           dev utility: parsing and AST checking
  compile_test.lpr          dev utility: compilation and disassembler
  test262/run_es5.py        ES5.1 Test262 runner
bench/
  bench.js                  ES5.1 set: loop/call/bindings/property/array/regexp
  app_bench.js              application-level scenario (formulas/loops/calls)
  run_compare.py            run on CorvusJS/QuickJS/Duktape/MuJS/BESEN/Node
  op_profile_report.py      analysis of JS_OP_PROFILE
docs/
  ARCHITECTURE.md           architecture and plan
  USER_API_MANUAL.md        public API guide for the host
  CROSS_ENGINE_BENCHMARKS.md     comparison with external engines
  PERFORMANCE_PROFILING.md       profiling log and hotspots
  *.en.md                        English documentation copies
```

There is no separate `jsnum.pas`: `JSNumberToString`/`JSStringToNumber` are located in
`jscore.pas`, while `parseInt`/`parseFloat`/`toFixed` etc. — in `jsstdlib.pas`.

## 4. Value model

`TJSValue = class` — the base value class. The `Kind` field:

- `jvkUndefined`, `jvkNull`, `jvkBoolean`, `jvkNumber`, `jvkString`, `jvkObject`.

Primitive values are immutable; reusing a reference is safe.
`TJSObject = class(TJSValue)` — an object; descendants: `TJSFunction`, `TJSArray`,
`TJSRegExp`, `TJSDate`. Inside the VM there is an internal `TJSForInIterator`.
Primitive wrappers — `TJSStringObject`, `TJSNumberObject`, `TJSBooleanObject`
(M58) with an internal primitive value and ES5 String indices/`length`.

All values are created through `TJSHeap` and registered in the arena (`TJSValueList`).
Release is performed only by GC (mark & sweep) or `TJSHeap.Destroy`.
Individual release of values is forbidden.

### Conversions

- `ToBoolean` — according to the ES5 table.
- `ToNumber` — numbers, strings (whitespace, 0x radix, Infinity), objects via `ToPrimitive(Number)`.
- `ToString` — according to the ES5 table; numbers — via `JSNumberToString` from `jscore`.
- `ToPrimitive(hint)` — `valueOf`/`toString` in the order of the hint.
- `ToInt32`, `ToUint32` — local VM helpers.
- `StrictEquals`/`AbstractEquals` are implemented in the VM and reused in stdlib;
  `SameValue` is not allocated separately.
- Primitive properties (`length`, string indices, methods) are resolved through
  `String.prototype`/`Number.prototype`/`Boolean.prototype` in the VM.

## 5. Objects and properties

`TJSProperty = class`:

- `Name: UnicodeString`;
- `Kind: (jpkData, jpkAccessor)`;
- for data: `Value: TJSValue`, `Writable: Boolean`;
- for accessor: `Getter`, `Setter: TJSValue`;
- `Enumerable`, `Configurable: Boolean`.

`TJSPropertyList = class(TList)` — an ordered list of properties with access by name.
`TJSPropertyMap` — a hash table on `TList` of buckets; encapsulates lookup/insertion/removal.
Traversal order — insertion order (for `for-in` and `Object.keys`).

Internal methods of an object (simplified model):

- `GetOwnProperty(Name)`, `DefineDataProperty(...)`, `DefineAccessorProperty(...)`,
  `DeleteProperty(Name, Throw)`;
- `Get(Name)`, `Put(Name, Value, Throw)`, `HasProperty(Name)`, `DefaultValue(Hint)`;
- `Extensible` — the extensibility flag (`preventExtensions/freeze/seal`);
- `Call`, `Construct` — for functions; `DefaultValue` calls `valueOf`/`toString`.

The JS path of `Object.defineProperty` uses the full `DefineOneProperty` (M18)
for ordinary objects; exotic `Array.length`/mapped `arguments` remain
limitations (see §15.8, §22).

Prototypes:

- `Object.prototype` — the root; `Function.prototype` — a callable function without a body;
- script functions have `prototype` and `length`; `name` is created for native functions;
- `TJSFunction` stores `TJSFunctionCode` (usually `TJSFunctionProto`), the closure
  environment, the strict flag, the native callback and a reference to `TJSFunctionHost` (VM);
- through `TJSFunctionHost` the object model can call script functions
  (`valueOf/toString`, getters/setters).

## 6. Functions, environments, calls

- `TJSEnv` — a chain of environments: declarative (`TJSBindingList`), object (`with`),
  functional, global.
- `TJSHeap.Names` — `TJSNameTable`: `UnicodeString -> NameId`; names
  are interned at compile time and at dynamic boundaries (`eval`/`with`/debug).
- `TJSBinding = class`: name, `NameId`, value, mutability,
  initializedness.
- `TJSBindingList` stores the order of bindings (`FOrder`) and an incremental
  sorted index by `NameId`; after a threshold of 8 lookup switches to binary search, and
  `AddBinding` inserts into the index. This matters for `CreateMutableBinding`,
  which checks for a duplicate before adding.
- `TJSEnv.ResolveBindingEx` returns the found `TJSBinding` together with the env;
  hot opcodes use `NameId` and do not perform a repeated `Find`. A Reference for an
  identifier caches the binding and the env version (`TJSEnv.Version`); after
  a binding is added/removed the cache is invalidated.
- Hoisting: the compiler builds a function prologue that creates bindings for `var`s and functions.
- `arguments` — an array-like `Arguments`: indices, `length`, `callee`;
  non-strict indices are mapped to parameters, strict — without mapping and with a poison
  `callee` (M15).
- Call: creating an environment, binding parameters and `arguments`, normalizing `this`
  (strict: as passed; non-strict: null/undefined → the global object,
  primitives are wrapped in a wrapper per M58), recursive launch of `RunFrame`.
- `new`: creating an object with the prototype `F.prototype`, calling, returning the object or `this`.
- Direct `eval(...)` uses the current environment (`FCurrentEnv`); alias/comma/
  `eval.call`/`eval.apply` — the global environment (M30).

### 6.1. Bytecode

- Instruction format: 1 byte opcode + fixed operands `int32` (little-endian).
- `TJSChunk`: code buffer (`TMemoryStream`), constant pool (`TJSConstantList` on `TList`:
  values, names, function prototypes), table `pc → line/column`.
- Jumps — absolute byte offsets; forward/backward jumps are patched
  through saved positions of the writer.
- `TJSFunctionProto`: chunk, name, parameter count, strict flag, `max stack`,
  list of exception handlers.
- `jsopcode.pas` contains opcodes, the writer/reader and the chunk/prototype structures.
- `jsdisasm.pas` prints instructions, constants, the line table and nested
  prototypes; exception handlers are not yet output in the dump.
- Basic opcode groups: loading constants/names/`this`, arithmetic and comparisons,
  properties and calls, jumps, `RETURN`/`THROW`, `FORIN_*`, `PUSH_SCOPE`/`POP_SCOPE`,
  stack operations `DUP`/`SWAP`/`POP`.

### 6.2. Stack VM

- The operand stack — `TJSValueList` (a descendant of `TList`). Frames — explicit `TJSFrame`
  in `TJSFrameList` (proto, env, this, stack base, pc); calls of script functions
  are recursive.
- Variables are resolved along the `TJSEnv` chain; the operand stack stores only temporary
  values. The current environment for direct eval is stored in `FCurrentEnv`.
- Call: stack `[this][callee][args...]` → `CALL argc`; a method call is compiled as
  `push obj; dup; getprop`, so `this` is already on the stack.
- `new`: stack `[callee][args...]` → `CONSTRUCT argc`.
- `RETURN` completes the frame; `break/continue` — ordinary jumps.
- `with` — an object environment (`PUSH_SCOPE`/`POP_SCOPE`) with a local stack
  of environments; `for-in` — an internal `TJSForInIterator` on the operand stack
  (`FORIN_INIT`/`FORIN_NEXT`).
- VM errors and JS exceptions — through `EJSThrow` with a position; script functions
  are called through `TJSFunctionHost`.

## 7. Control flow

- `return`, `break`, `continue` are compiled into jumps (`RETURN` + `JMP`),
  and not into Pascal exceptions.
- A Pascal exception is used only for JS `throw` — `EJSThrow`.
- `try/catch`: a handler table of the prototype; the VM finds the handler by `pc`,
  resets the operand stack to the frame base, pushes the exception value and jumps.
- `finally`: the body is compiled **inline** on all exit paths (normal,
  `return`, `break`, `continue`); for `throw` the compiler synthesizes a handler
  "execute finally → rethrow".
- `finally` with its own completion overrides the previous one.

Supported: `if`, `do-while`, `while`, `for`, `for-in`, `switch`, `break`,
`continue`, `return`, `throw`, `try`, `with`, `debugger`, labels, empty statement,
block, expression statement.

## 8. Strict mode

- The directive `"use strict"` at the start of a program/function.
- Forbidding `with`, octal literals and octal escapes in strict.
- Forbidding `delete` of an unqualified identifier (a parse error).
- Forbidding duplicate parameter names and `eval`/`arguments` as parameter/variable names.
- Forbidding assignment to `eval`/`arguments`.
- `this` in a strict call is not replaced by the global object.
- `arguments` in strict is not bound to parameters; `arguments.callee` in strict —
  a poison accessor with `TypeError`.
- Assignment to an undeclared variable — `ReferenceError`.

## 9. Numbers

Numbers are handled in two places:

- `jscore.pas`: `JSNumberToString` (selection of the shortest round-trip representation
  and ES5 exponential thresholds), `JSStringToNumber` (whitespace, `Infinity`, hex,
  decimal numbers), `JSArrayIndex`.
- `jsstdlib.pas`: `parseInt` (radix 2–36, 0x prefix), `parseFloat`, `isNaN`,
  `isFinite`, `Number.prototype.toString/toFixed/toExponential/toPrecision`,
  `NumberToRadix`.

`Number::toString` covers the ES5 thresholds, the shortest round-trip notation of normal/
subnormal numbers and fractional radix 2–36; for radix ≠ 10 the fractional notation is
implementation-defined (powers of two are exact, other radixes — up to 32
digits). Remaining edge cases — §22.

## 10. Strings

- Internal representation — `UnicodeString` (UTF-16, code units).
- All indices, lengths, slices, `charAt/charCodeAt/fromCharCode` — in code units.
- UTF-8 only in the CLI, files and host API (`UTF8Encode`/`UTF8Decode`).
- Methods: `charAt`, `charCodeAt`, `indexOf`, `lastIndexOf`, `substring`, `substr`, `slice`,
  `toLowerCase`, `toUpperCase`, `toLocaleLowerCase`, `toLocaleUpperCase`,
  `localeCompare`, `concat`, `split`, `replace`, `match`, `search`, `trim`,
  `toString`, `valueOf`.
- Case — RTL Unicode simple mapping + SpecialCasing for `ß`/ligatures/
  `ŉ`/`ǰ`/final sigma (M27).

## 11. RegExp

`jsregex.pas`:

- ES5 pattern parsing: literals, character classes, escapes (including
  negative `\D/\W/\S`, octal inside a class and legacy fallback outside it),
  groups and captures, single/multi-digit backreferences, `^`, `$`, `\b`, `\B`,
  quantifiers (greedy/lazy), alternation, lookahead `(?=...)` / `(?!...)`;
- flags `g`, `i`, `m`, `s`, `y`, `u`, `v`, `d`; `flags`/`sticky`/`dotAll`/
  `hasIndices` and sticky exec with exact `lastIndex`; `u`/`v`, property
  escapes, named groups and lookbehind are covered in §15.58–15.59;
- backtracking matcher over UTF-16 code units;
- `exec`/`test`, `lastIndex`, capture arrays, `index`, `input`;
- `\s/\S` cover the full ES5 WhiteSpace, class ignoreCase compares
  Unicode lower/upper without mutating the character (M26);
- backtracking continuation-passing: alternatives/groups/quantifiers
  enumerate variants, not just the first successful branch (M29).

Integration: `String.prototype.match/search/replace/split` with replacement patterns
`$$`, `$&`, `` $` ``, `$'`, `$1…$99` and a replacement function.

## 12. Date

`jsdate.pas`:

- `TJSDate` stores the time value as `Double` (ms since 1970-01-01 UTC);
- constructor: no arguments, time value, ISO string, components (local);
- UTC/local getters: `getFullYear/Month/Date/Day/Hours/...` and `getUTC*`;
- `Date.now`, `Date.parse` (basic ISO format), `Date.UTC`;
- `toString`, `toUTCString`, `toISOString`, `toJSON`, `getTimezoneOffset`;
- `setTime`, local/UTC `set*`, `setYear`; `toLocaleString`,
  `toLocaleDateString`, `toLocaleTimeString`;
- local timezone and formatting — via `DateUtils`/`FormatDateTime`
  (the result depends on the RTL locale).

## 13. Built-in objects

Mandatory for ES5.1:

- `Object`, `Function`, `Array`, `String`, `Number`, `Boolean`;
- `Math`, `JSON`, `Date`, `RegExp`, `Error` and descendants;
- global: `NaN`, `Infinity`, `undefined`, `parseInt`, `parseFloat`, `isNaN`,
  `isFinite`, `eval`, `encodeURI`, `encodeURIComponent`, `decodeURI`,
  `decodeURIComponent`, `escape`, `unescape`.

Object: `defineProperty`, `defineProperties`, `create`, `getPrototypeOf`,
`getOwnPropertyDescriptor`, `getOwnPropertyNames`, `keys`, `seal`, `freeze`,
`preventExtensions`, `isSealed`, `isFrozen`, `isExtensible`; ES2015–ES2017:
`is`, `assign`, `setPrototypeOf`, `getOwnPropertySymbols`, `values`, `entries`,
`getOwnPropertyDescriptors`.
Object.prototype: `toString`, `toLocaleString`, `valueOf`, `hasOwnProperty`,
`isPrototypeOf`, `propertyIsEnumerable`.

Array: `isArray`; prototype: `toString`, `concat`, `join`, `pop`, `push`,
`reverse`, `shift`, `slice`, `sort`, `splice`, `unshift`, `indexOf`,
`lastIndexOf`, `every`, `some`, `forEach`, `map`, `filter`, `reduce`, `reduceRight`.

Function.prototype: `toString`, `apply`, `call`, `bind`.
String: `fromCharCode`; prototype — see §10.
Number: constants; prototype: `toString`, `valueOf`, `toFixed`,
`toExponential`, `toPrecision`.
Boolean.prototype: `toString`, `valueOf`.
Math: ES5 constants and functions plus ES2015 `trunc/sign/cbrt/clz32/fround/imul/
hypot/expm1/log1p/log2/log10/acosh/asinh/atanh/cosh/sinh/tanh`.
JSON: `parse`, `stringify` (reviver/replacer, `toJSON`).
ES2015 collections: `Map`, `Set`, `WeakMap`, `WeakSet` (weak pruning in GC).
`Promise`, `queueMicrotask` (microtasks run at idle boundaries).
`Reflect` (get/set/has/ownKeys/defineProperty/apply/construct, etc.).
`Symbol.for/keyFor`, `Symbol.prototype`, well-known symbols; `Array.from/of`,
`find/findIndex/fill/copyWithin/entries/keys/values`; `String.includes/
startsWith/endsWith/repeat/codePointAt/padStart/padEnd`, `String.raw`;
`Number.isFinite/isNaN/isInteger/isSafeInteger/parseInt/parseFloat` and
`MAX/MIN_SAFE_INTEGER`; `**`/`**=` operators.

`Object.create` applies the second argument through a common path with
`Object.defineProperties`; with M18 the preservation of attributes, validation and transitions
of descriptors are implemented. `Number/Boolean.prototype.toLocaleString` and
Array/Date locale forms are implemented; exotic Array/arguments remain
limitations (see §22).

## 14. Memory and GC

Managed entities: `TJSValue` (primitives and objects), `TJSEnv` and
`TJSFunctionProto`. GC is an exact **stop-the-world mark & sweep** per engine
instance; there is no global state.

### 14.1. Arena and ownership

- `TJSHeap` maintains `FValues` (`TJSValueList`) and `FEnvs` (`TJSEnvList`).
- All values are created through `TJSHeap.New...`; individual release of
  values is forbidden.
- `TJSObject` owns `TJSPropertyMap`; `TJSProperty`/buckets are released
  by the object's destructor during sweep.
- `TJSEnv` owns `TJSBinding`; values in bindings do not belong to the environment.
- `TJSHeap` owns `TJSNameTable`; `NameId` is unique within the heap and is not
  reused.
- `TJSFunctionProto` — a separate refcount object (`TJSFunctionCode`), not a `TJSValue`.
- Native objects (`TJSForInIterator`, `TJSRegExp`, `TJSDate`, bound functions)
  release their internal buffers with destructors; there are no user
  finalizers in ES5.

### 14.2. Roots

GC marks what is reachable from:

- the global object and the global environment;
- the fixed prototypes of `TJSHeap` and the static `undefined/null/true/false`;
- values protected by the host (`Protect`);
- the VM stack and `with` environments;
- all active frames: `This`, environment, `arguments`, prototype;
- function environments (`TJSFunction.Env`) and bound fields;
- constants of live prototypes and nested prototypes;
- pending prototypes of `TJSEngine` (top-level `Evaluate`);
- `EJSThrow.Value` is not collected while the exception is active.

The roots of active frames are registered through an explicit `TJSFrame` stack; this
excludes the situation where a value lives only in a Pascal local variable
`RunFrame`.

### 14.3. Trigger and safe points

- Auto-GC is enabled by default.
- The counter `FAllocSinceGC` is incremented for values, environments and prototypes.
- The threshold is adaptive: `max(base, 2 × survivors)`; the base threshold by default is
  100,000, minimum 10,000, configurable by the host (`GCThreshold`).
- When the threshold is exceeded, `FGCRequested` is set.
- Collection is allowed only at VM safe points:
  - backward jumps of loops (`opJump`/conditional jumps with target <= PC);
  - entry into `opCall`/`opConstruct` before removing arguments from the stack;
  - entry into a script frame (`RunFrame`) after the frame is registered.
- Collection does not start while `FNativeDepth > 0` (native callbacks,
  getters/setters, JSON, etc.).
- Collection does not start while an exception is active (`FExceptionActive`).
  After entering the handler the value is already on the stack, and the flag is cleared.
- A manual `CollectGarbage` from a native callback is deferred and returns 0.

### 14.4. Sweep and free-list

- Sweep compacts `FValues` and `FEnvs`; unmarked objects/environments
  are released.
- Unmarked primitives are not destroyed but go into `FFreeValues` (at most
  10,000 objects); `NewNumber/NewString` reuse them. Static values
  do not enter the free-list.
- List capacities are reduced after sweep when necessary.
- `TJSHeap.Destroy` releases the arena, environments, free-list and protected entries.

### 14.5. Protect/Unprotect and the host contract

- `TJSEngine.Protect(Value): Int64` returns a unique token; tokens are not
  reused.
- A repeated `Protect` creates an independent protection; `Unprotect` removes exactly
  one token. An unknown token — `EArgumentException`.
- A protected value and its entire reachable graph are not collected.
- Without `Protect`, a value obtained from `Evaluate`/`GetGlobal`/callback
  is guaranteed to live only until the next `Evaluate`/GC. The host must
  protect everything it stores longer.
- `UserData` is not traced; if the host stores a `TJSValue` there, it must
  use `Protect`.
- One `TJSEngine` instance — one thread; `Protect`/`CollectGarbage` from another
  thread are forbidden.

### 14.6. Prototypes, constants and bound functions

- `TJSFunctionCode` contains a refcount (`AddRef/Release`).
- `TJSFunction` of a script function does `AddRef` on the prototype; nested prototypes
  are retained by the parent chunk and by surviving functions.
- The top-level prototype of `Evaluate` is released on the next `Evaluate`/GC.
  The prototypes of `eval`/`Function` are released after execution: closures retain
  nested prototypes through the refcount.
- `TJSConstant.Value` — primitives only. Functions and regexps are stored as separate
  kinds of constants; object literals are created by opcodes. This excludes
  sharing of objects and refcount cycles.
- Bound functions — ordinary `TJSFunction` with `Target/BoundThis/BoundArgs`;
  there is no separate external list of `TBoundFunction`, so GC can collect them.

### 14.7. Statistics and debugging

- Public counters: live values/environments, number of collections, last
  collected volume, number of protections.
- Under `{$IFDEF DEBUG_GC}`, poisoning of free primitives, checks of
  refcount/native depth underflow and the prohibition of allocations during sweep are enabled. In release
  these checks are absent.
- Limitations of the first version: STW pauses, no generations and no incrementality;
  a forgotten `Unprotect` retains a value until `Destroy`.

## 15. Public API (`jsengine.pas`)

The engine is represented by a **single public class `TJSEngine`**. Internal
classes (`TJSHeap`, `TJSObject`, `TJSVM`, ...) are not part of the public API.
A practical guide for user programs is in `docs/USER_API_MANUAL.en.md`.

```pascal
type
  TJSFunctionCallback = function(const This: TJSValue;
    const Args: TJSValueList; UserData: Pointer): TJSValue of object;

  TJSEngine = class
  public
    constructor Create;
    destructor Destroy; override;
    function Evaluate(const Source, SourceName: UnicodeString): TJSValue;
    function ExecuteFile(const FileName: UTF8String): TJSValue;
    function ParseJSON(const AJson: UnicodeString): TJSValue;
    function StringifyJSON(const AValue: TJSValue;
      ASpaces: Integer = 0): UnicodeString;
    function StringifyJSONValue(const AValue: TJSValue;
      ASpaces: Integer = 0): TJSValue;
    procedure RegisterFunction(const Name: UnicodeString;
      Callback: TJSFunctionCallback; UserData: Pointer = nil);
    function GetGlobal(const Name: UnicodeString): TJSValue;
    procedure SetGlobal(const Name: UnicodeString; const Value: TJSValue);

    function Protect(const AValue: TJSValue): Int64;
    procedure Unprotect(AToken: Int64);
    function CollectGarbage: Int64;

    property GCAutoEnabled: Boolean read GetGCAutoEnabled write SetGCAutoEnabled;
    property GCThreshold: Integer read GetGCThreshold write SetGCThreshold;
    property GCCollectionCount: Int64 read GetGCCollectionCount;
    property GCLiveValueCount: Integer read GetGCLiveValueCount;
    property GCLiveEnvCount: Integer read GetGCLiveEnvCount;
    property GCProtectedCount: Integer read GetGCProtectedCount;
    property GCLastCollectedCount: Int64 read GetGCLastCollectedCount;

    property Global: TJSObject read FGlobal;
    property LastError: UnicodeString read FLastError;
  end;
```

Values at the API boundary are passed as `TJSValue`. `Evaluate`/`ExecuteFile`
return the completion value of the program's last expression (or `undefined`);
on error, `LastError` is filled in and the exception is propagated further
(`EJSSyntaxError`, `EJSCompileError`, `EJSThrow`). `GetGlobal`/`SetGlobal`
operate on properties of the global object. JSON helpers use `JSON.parse`/
`JSON.stringify` without reviver/replacer; stringify invokes `toJSON` under the
execution budget, indentation is 0..10, and errors/cycles raise `EJSThrow`;
`StringifyJSON` returns `''` for top-level `undefined`/function while
`StringifyJSONValue` returns the canonical `undefined`. JSON methods are
rejected while the debugger is paused. The engine does not depend on the CLI
or LCL.

`Protect` returns a protection token. A value obtained by the host lives only
until the next `Evaluate`/GC unless protected; to store it between calls,
`Protect` followed by `Unprotect` is mandatory. `CollectGarbage` performs
collection manually, returns the number of collected values/environments, and
is deferred if the engine is inside a native call or an active exception.

### 15.1. Isolation and Threads

- Each `TJSEngine` owns its own heap, global object, environments,
  compiler, and VM; instances do not share mutable state.
- A single instance is not thread-safe for concurrent use from different
  threads; different threads must use different instances.
- Global mutable tables, caches, and singletons are forbidden (including the
  lexer keyword table). Keywords are an immutable constant table or
  instance data.
- RTL resources must be used in a thread-safe manner; no shared
  `TStringList`/`TList` between engines.

### 15.2. Pascal Objects API (M12, implemented)

Implemented in `src/jshost.pas`; the user guide is in
`docs/USER_API_MANUAL.en.md` §6. FPC RTTI does not provide a portable list of
class methods or invocation of an arbitrary method. Therefore the API is built
as follows:

- **methods are registered manually** through typed adapters;
- **published properties** can be wired automatically via `TypInfo`;
- the engine does not own the Pascal object: the host manages its lifetime;
- JS sees an ordinary `TJSObject`, not a raw Pascal pointer.

#### Public API

```pascal
type
  TJSHostGetter = function(AObject: TObject): TJSValue of object;
  TJSHostSetter = procedure(AObject: TObject; const AValue: TJSValue) of object;
  TJSHostMethod = function(AObject: TObject; const AThis: TJSValue;
    AArgs: TJSValueList): TJSValue of object;

  TJSEngine = class
  public
    function NewNumber(const AValue: Double): TJSValue;
    function NewString(const AValue: UnicodeString): TJSValue;
    function NewBoolean(const AValue: Boolean): TJSValue;
    function NewObject: TJSObject;
    function NewArray: TJSArray;
    function UndefinedValue: TJSValue; inline;

    function WrapObject(AObject: TObject): TJSObject;
    function HasLiveWrapperForObject(AObject: TObject): Boolean;
    procedure DetachObject(AWrapper: TJSObject);

    procedure BindProperty(AWrapper: TJSObject; AObject: TObject;
      const AName: UnicodeString; AGetter: TJSHostGetter;
      ASetter: TJSHostSetter = nil;
      AEnumerable: Boolean = True; AConfigurable: Boolean = False);

    procedure BindMethod(AWrapper: TJSObject; AObject: TObject;
      const AName: UnicodeString; ACallback: TJSHostMethod;
      ALength: Integer = 0);

    procedure BindPublished(AWrapper: TJSObject; AObject: TObject);
  end;
```

`WrapObject` creates a wrapper; `BindProperty`/`BindMethod` add properties and
methods; `DetachObject` nulls the link to the Pascal object, after which
accesses from JS yield `TypeError`. `HasLiveWrapperForObject` is an O(N) scan
of live heap values (`TJSHostObject.MatchesHostObject`) with no Protect/GC
effects and no dereference of the `TObject`. `BindPublished` is optional
automation for published properties only; methods are still registered through
`BindMethod`.

#### Contracts

- **Ownership.** The Pascal object belongs to the host. GC frees only the
  wrapper; the host must not free the object while the wrapper or an extracted
  method is alive. Before freeing, call `DetachObject` or ensure that JS
  no longer holds references.
- **GC.** The wrapper is an ordinary `TJSObject`; if the host stores it between
  calls, `Protect` or a global reference is needed. If the Pascal object stores
  a `TJSValue`, the host is obliged to protect it via `Protect`.
- **Methods.** `BindMethod` creates a native function; `AObject` is fixed in the
  binding record, `AThis` is the JS wrapper. An extracted method (`var f = obj.m`)
  must keep the wrapper alive; this is ensured by tracing the owner.
- **Errors.** Getter/setter/method raise `EJSThrow` so that JS can catch the
  exception; ordinary Pascal exceptions do not become JS exceptions.
- **Descriptors.** Properties are by default `configurable = false`; methods are
  not writable/configurable, so that a script cannot replace the binding.
- **Wrapper check.** `HasLiveWrapperForObject` only reports whether a live,
  non-detached wrapper currently exists; it does not retain or return it and
  does not replace `Protect`. Detached wrappers and the `DebugValueLifetime`
  quarantine are ignored.
- **Threads.** A binding belongs to a specific `TJSEngine`; accesses to the
  Pascal object are performed on that engine's thread.
- **Types.** Explicit adapters perform their own checking and conversion. The
  automatic `BindPublished` supports only simple published properties: Boolean,
  integers, Float/Double, string/UnicodeString, enum. `TDateTime`, records,
  collections, `TObject` properties, and `var/out` go through explicit bindings.

#### Internal Implementation

A new internal unit, `src/jshost.pas`; the public engine class remains single.

- `TJSHostObject = class(TJSObject)` stores `FHost: TObject`, a list of
  binding records, and a detached flag.
- `TJSHostFunction = class(TJSFunction)` stores the owner wrapper and the binding
  record; `TraceChildren` marks the owner, so an extracted method does not leave
  a dangling pointer to the record.
- Getter/setter/method are native functions sharing a binding record; the wrapper
  owns the records, and the functions keep the wrapper alive via GC tracing.
- `NewNumber/NewString/NewBoolean/NewObject/NewArray` give the host values without
  access to `TJSHeap`; `UndefinedValue` returns the canonical `undefined` of
  this instance. Returned values are subject to the common `Protect`
  contract.
- `BindPublished` uses `TypInfo.GetPropList`/`GetPropValue`/
  `SetPropValue`; methods are not enumerated because FPC does not provide
  portable method-RTTI.
- `HasLiveWrapperForObject` scans live `TJSHeap` values via virtual
  `TJSHostObject.MatchesHostObject` (`not Detached` and
  `HostObject = AObject`); the `DebugValueLifetime` quarantine is not in
  `FValues`, and no JS code/GC is run.

#### M12 Milestones

1. **M12.1.** Public callback types and value factory; documentation §15.2.
2. **M12.2.** `jshost.pas`: wrapper, entries, `WrapObject`, `DetachObject`,
   `BindProperty`, `BindMethod`; GC tracing of the owner.
3. **M12.3.** `BindPublished`: published properties and conversions of simple
   types; unsupported types are skipped with diagnostics/an exception.
4. **M12.4.** `tests/host_test.lpr` + integration into `tests/run_tests.sh`:
   properties, read-only, methods, extracted method, GC, `DetachObject`, `nil`,
   type errors, RTTI, multithreading.
5. **M12.5.** Update `docs/ARCHITECTURE.md`, `AGENTS.md`, headers, and
   comments; check `./compile.sh`, `./tests/run_tests.sh`, `-dDEBUG_GC`.

#### M12 Definition of Done

- JS reads/writes bound properties and calls bound methods.
- An extracted method keeps working after the JS reference to the wrapper is lost.
- `DetachObject` turns subsequent accesses into `TypeError`.
- Read-only properties and the prohibition of `delete` are upheld.
- The wrapper and the Pascal object are not freed prematurely; there are no record leaks.
- `BindPublished` works for simple published properties; methods remain
  manual.
- All tests, including `host_test`, `gc_test`, `thread_test`, are green.

### 15.2.1. Lazy resolution of unknown identifiers (implemented)

A host may assign `TJSEngine.OnResolveUnknownIdentifier` so the engine invokes
a callback when reading an identifier not found anywhere in the environment
chain (lexical bindings, `with` objects, the global object and its
prototypes). This allows lazy creation of JS wrappers for Pascal objects (DOM
and similar) without pre-populating the global object.

```pascal
type
  TJSResolveUnknownIdentifierEvent = function(AEngine: TJSEngine;
    const AName: UnicodeString; out AValue: TJSValue): Boolean of object;

  TJSEngine = class
  ...
    property OnResolveUnknownIdentifier: TJSResolveUnknownIdentifierEvent
      read FOnResolveUnknownIdentifier write FOnResolveUnknownIdentifier;
  end;
```

`TJSHeap` holds the `jsengine`-independent callback
`TJSUnknownIdentifierCallback` and the reentrancy flag
`FResolvingUnknownIdentifier`; `TryResolveUnknownIdentifier` invokes the
callback, substitutes `FUndefined` for a `nil` value on `True`, and
materializes the value. Order of operations:

1. With `OnResolveUnknownIdentifier = nil` behavior and the hot path are
   unchanged: the hook is checked only on the unresolved-name branch.
2. If the callback returns `False`, ordinary missing-identifier semantics
   apply: a read throws `ReferenceError: <name> is not defined`, `typeof
   <name>` yields `'undefined'` (the hook is still invoked for `typeof`).
3. If the callback returns `True` with `AValue = nil`, the value is treated
   as `undefined`; the name exists as a global property.
4. If the callback itself created a property with that name
   (`SetGlobal`/define), the existing value is used instead of `AValue`.
5. Otherwise the value is materialized as an own global property with
   `writable = true`, `enumerable = true`, `configurable = true`
   (`DefineDataProperty`). If the global object is non-extensible and the
   property was not created, the value is still returned for the current read
   without caching; the next read invokes the hook again.
6. Negative results are not cached. After successful materialization,
   repeated reads/writes use the ordinary global object path; `delete` is
   allowed (`configurable = true`) and the next read invokes the hook again.

The hook is invoked only when reading an identifier: a plain expression,
call, `new`, `instanceof`, unary/binary operations, `typeof`, a read in a
compound assignment or `++/--`, and direct `eval`/`Function`/module code when
lookup reaches the global environment. It is **not** invoked when the name is
found (even with value `undefined`), found in `with`, is in TDZ, on a plain
assignment (`Foo = 1`), `delete Foo`, a `for (Foo in/of ...)` target, property
access `globalThis.Foo`/`this.Foo`, or debugger inspection
`DebugGetVariable`/`DebugVariableState` (`DebugEvaluate` executes JS and may
invoke the hook naturally).

In dynamic scope (`with`/direct `eval`) a `TJSNameReference` for an unresolved
name stores `RefGlobalEnv`; after a successful hook in `opGetRefValue` the
reference is updated to the global object environment (`RefEnv :=
RefGlobalEnv`, `RefBinding := nil`, `RefVersion := RefEnv.Version`), so a
subsequent write/increment targets the materialized property. In static scope
`GetBindingValueId` materializes the property and `SetMutableBindingId` finds
it as a global. `opPutRefName`/`opPutRefKeepOld` do not invoke the hook for a
plain write.

Callback contract: it runs synchronously on the engine thread during VM
execution; calling `Evaluate`/`ExecuteFile`/`EvaluateModule`/`ProcessDeferred`/
`CollectGarbage` is forbidden; values must be created only in this engine's
heap (`NewNumber/NewString/WrapObject/NewObject` etc. are allowed);
`EJSThrow` propagates as a JS exception without partial materialization;
other Pascal exceptions propagate normally; re-entering
`TryResolveUnknownIdentifier` during the callback returns `False` (recursion
guard, the flag is reset in `finally`). The hook does not turn the global
object into a Proxy: `globalThis.name` and `Object.getOwnPropertyNames` do not
invoke it before the first identifier read. Worker engines do not inherit the
host hook (per-engine setting). Detailed guide and examples —
`docs/USER_API_MANUAL.en.md` §13; test — `tests/lazy_identifier_test.lpr`.

### 15.3. Deferred Call Queue (M13/M13.4/M17, implemented)

The engine must not run timers or background threads on its own. Instead, a
**per-engine deferred call queue** is added: JS functions are enqueued, and the
host invokes them when the engine is free.

This provides a basis for:

- `setTimeout`/`setInterval`/`clearTimeout`/`clearInterval`;
- messages and events between the host and JS (`postMessage`, event bus);
- completion callbacks for asynchronous I/O, network, DB, file operations;
- marshaling calls from worker threads onto the engine thread;
- `requestAnimationFrame`, debounce/throttle, and UI queues;
- future `queueMicrotask`/Promise jobs;
- deterministic tests with virtual time.

#### Public API

```pascal
type
  TJSEngine = class
  public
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
    property DeferredCount: Integer read ...;
    property DeferredErrorCount: Int64 read ...;
  end;
```

Semantics:

- `PostCall` enqueues a single call immediately; `PostMessage` is a special
  case with one argument.
- `SetTimeout`/`SetInterval` use monotonic time (`GetTickCount64`).
  `ADelayMs < 0` is treated as 0; an interval less than 1 ms is treated as 1 ms.
- `ProcessDeferred` executes only ready calls. `AMaxCalls = 0` means
  "all that are ready at the current moment", but does not wait for future timers.
  `ANowMs >= 0` allows substituting virtual time for tests.
- `NextDeferredDueMs` returns the absolute monotonic time of the nearest
  timer or -1 if the queue is empty; the host can use this for `select`/
  `sleep` in its event loop.
- `ProcessDeferred` may be called only when the engine is free: no active
  frames, native calls, or active exception. Otherwise — `EInvalidOp`.
- A callback error must not break the whole event loop: by default it is
  recorded in `LastError`, increments `DeferredErrorCount`, and the queue
  continues. `AStopOnError = True` stops the pass after the first
  error.
- `ClearDeferred` returns `False` for an unknown/already executed token.
- The queue does not start threads and does not sleep; the host itself calls
  `ProcessDeferred` from its event loop.

#### Ownership and GC

- Queue records contain `Callback`, `This`, and arguments. While a record is
  alive, `TJSEngine.MarkExtraRoots` marks these values as GC roots.
- The `TJSValueList` of arguments is copied into the record; the caller may free
  its list immediately after `PostCall`.
- Once a record is removed from the queue, it is no longer a root; values
  are protected from GC for the duration of the call via the normal native-depth
  mechanism.
- Tokens are unique (`Int64`) and are not reused.
- The queue belongs to a specific `TJSEngine`; there is no global state.
  Cross-thread `PostCall`/`PostMessage` enqueueing is implemented in M13.4:
  the queue is protected by a critical section. Callback/this/args must be
  created and protected with `Protect` on the engine thread; `Evaluate`,
  `ProcessDeferred`, the debugger, and events are still invoked only by the
  owning thread.

#### Internal Implementation

A new internal unit, `src/jsdefer.pas`:

- `TJSDeferredEntry` — kind (`call/timeout/interval`), callback, `this`, args,
  `DueMs`, `IntervalMs`, `Token`, `Cancelled`;
- `TJSDeferredList = class(TList)` — the queue; for timers it is stored in
  ascending `DueMs` order (insertion with linear search, no dynamic arrays);
- `TJSDeferredQueue` — per-engine: `Post`, `Clear`, `NextDue`, `PopDue`,
  `Reschedule`, `Count`;
- `TJSEngine` owns the queue, allocates tokens, marks records in
  `MarkExtraRoots`, and frees the queue in `Destroy`;
- `ProcessDeferred` removes a record, invokes the callback via
  `TJSFunction.Call`, then reschedules the interval if necessary;
- with `setInterval`, the callback may cancel its own token: after the call,
  `Cancelled` is checked; if the token was cancelled, the record is not
  returned to the queue;
- on callback error, the interval by default keeps living unless it was
  cancelled.

#### Global JS Timer Functions (M17)

`TJSEngine` installs the globals:

- `setTimeout(callback, delay, ...args)`;
- `clearTimeout(id)`;
- `setInterval(callback, interval, ...args)`;
- `clearInterval(id)`.

This is a host extension, not part of ES5. Only function callbacks are
supported; string code (`setTimeout("...")`) is not supported in the first
version. In the base implementation, the host API `SetTimeout`/`SetInterval`
uses `this = undefined`. Without calling `ProcessDeferred`, timers do not fire:
the CLI remains synchronous by default, and an embedded application manages the
event loop itself. The global JS functions `setTimeout`/`setInterval`/`clearTimeout`/
`clearInterval` were installed in M17 and work only through `ProcessDeferred`.

#### What Else This Technique Provides

- `postMessage`/UI event queue;
- `requestAnimationFrame`/`setImmediate` as host extensions;
- deferred commands "execute after the current Evaluate";
- event buses and subscriptions (host → JS and JS → host);
- asynchronous completion callbacks without changing the VM to coroutines;
- task limiting/prioritization (multiple queues or a priority in the record);
- a test event loop with virtual time.

Not included in M13: Promise/async/await, coroutines, preemptive multitasking,
and an automatic background timer thread.

#### M13 Milestones

1. **M13.1 (done).** Public types/methods, `jsdefer.pas`, immediate
   `PostCall`/`PostMessage`, GC roots, `ClearDeferred`, `ProcessDeferred` in
   the idle state.
2. **M13.2 (done, JS wrappers added in M17).** `SetTimeout`/`SetInterval`,
   `NextDeferredDueMs`, virtual time, interval rescheduling.
3. **M13.3 (done).** Error policy, `AMaxCalls` limits, protection against
   infinite self-rescheduling, `deferred_test` tests.
4. **M13.4 (done).** Cross-thread `PostCall`/`PostMessage` enqueueing
   via a per-engine lock/queue; values are protected in advance with
   `Protect`, the remaining methods stay on the owning thread.
5. **M13.5 (done).** Documentation, headers/comments, final run.
   Global timers were installed in M17.

#### M13 Definition of Done

- Deferred calls are executed only through `ProcessDeferred`, in
  readiness/enqueue order.
- The callback, `this`, and arguments are not collected by GC while the record is in the queue.
- Timers work with monotonic time and virtual `ANowMs` in tests.
- `clearTimeout`/`clearInterval` and cancellation from a callback work.
- An error in one callback does not break the queue (or stops it with
  `AStopOnError`).
- There is no infinite hang with `ProcessDeferred(0)`: the rescheduling limit/policy
  is documented and covered by tests.
- The queue is isolated per-engine; `thread_test` and `deferred_test` are green.

### 15.4. Debugger and Stepping (M14)

The debugger is built into the VM and the public `TJSEngine` API; there is no
separate public class. Debug mode is off by default and does not affect normal
execution.

#### Capabilities

- breakpoints by `sourceName:line`, by function entry, and conditional
  (`condition`);
- `ignore count`, temporary breakpoint, enable/disable;
- pause on exception (`throw`/uncaught), manual pause, pause on entry;
- stepping: step into, step over, step out, run to line;
- call stack: function name, source/line/column, `this`, frame selection;
- variable inspection: locals, closure, global, `arguments`, `with`;
- modifying variables in the selected frame;
- evaluating an expression in the selected frame (debug eval);
- watch expressions — on the host side via `DebugEvaluate`;
- debug events via a host callback.

#### Public API (implemented)

```pascal
type
  TJSDebugPauseReason = (dprBreakpoint, dprStep, dprPause, dprEntry,
    dprException, dprCall, dprReturn, dprThrow);
  TJSDebugEvent = procedure(AEngine: TJSEngine;
    AReason: TJSDebugPauseReason) of object;

  TJSEngine = class
  public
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

    function SetBreakpoint(const ASourceName: UnicodeString; ALine: Integer;
      const ACondition: UnicodeString = ''): Integer;
    function SetBreakpointEx(const ASourceName: UnicodeString; ALine: Integer;
      const ACondition: UnicodeString; AIgnoreCount: Integer;
      ATemporary: Boolean): Integer;
    function SetFunctionBreakpoint(const AFunctionName: UnicodeString;
      const ACondition: UnicodeString = ''): Integer;
    procedure SetBreakpointEnabled(AId: Integer; AEnabled: Boolean);
    procedure ClearBreakpoint(AId: Integer);
    procedure ClearAllBreakpoints;
    function DebugBreakpointCount: Integer;
    function DebugBreakpointHitCount(AId: Integer): Int64;

    procedure DebugPause;
    procedure DebugContinue;
    procedure DebugStepInto;
    procedure DebugStepOver;
    procedure DebugStepOut;
    procedure DebugRunToLine(ALine: Integer);

    function DebugSourceText(const ASourceName: UnicodeString): UnicodeString;
    function DebugFrameCount: Integer;
    function DebugFrameName(AIndex: Integer): UnicodeString;
    function DebugFrameSource(AIndex: Integer): UnicodeString;
    function DebugFrameLine(AIndex: Integer): Integer;
    function DebugFrameColumn(AIndex: Integer): Integer;
    function DebugFrameThis(AIndex: Integer): TJSValue;

    function DebugLocalCount(AIndex: Integer): Integer;
    function DebugLocalName(AIndex, AItem: Integer): UnicodeString;
    function DebugLocalValue(AIndex, AItem: Integer): TJSValue;
    function DebugGetVariable(const AName: UnicodeString;
      AFrame: Integer = 0): TJSValue;
    procedure DebugSetVariable(const AName: UnicodeString;
      const AValue: TJSValue; AFrame: Integer = 0);
    function DebugEvaluate(const ASource: UnicodeString;
      AFrame: Integer = 0): TJSValue;
  end;
```

The public engine remains a single class; the pause reason types and the callback
are available through `jsengine`.

#### Semantics

- `OnDebugPause` is called on the engine thread at a safe point; the host calls
  `DebugContinue`/`DebugStep*` from the callback. Call/return pauses
  are enabled by `DebugBreakOnCall`/`DebugBreakOnReturn`, throw — 
  `DebugBreakOnException`, uncaught — `DebugBreakOnUncaughtException`.
- While the engine is paused, `Evaluate`, `ProcessDeferred`, and `CollectGarbage`
  are forbidden; inspecting/modifying values is allowed.
- Breakpoints are checked only when `DebugEnabled`; outside debugging the VM does
  not pay for the checks.
- Step over uses frame depth: do not stop in nested
  calls; step out — until returning to the caller's frame; run-to-line — until
  the specified line of the current source.
- Conditional breakpoints are evaluated in the stop frame; an error in the condition
  causes a pause and `LastError`.
- Values obtained by the host while paused live as long as the frame/engine lives; to
  store them after `Continue`, they must be `Protect`ed.
- The debugger is single-threaded; a remote protocol/UI is a separate layer.

#### Internal Implementation

- `TJSFunctionProto` has `SourceName` and a PC→line/column table; the
  `sourceName → text` registry is stored in `TJSDebugger`.
- In `TJSVM.RunFrame`, debug hooks are placed before the instruction (line breakpoint/step/
  pause), on frame entry (function breakpoint/call event), and on `opReturn`
  (return event); `opThrow`/`ThrowError` produce a throw/uncaught pause.
- Line breakpoints are checked on entry to a line, not on every instruction;
  a backward jump (`PC <= previous`) reopens the line.
- Debugger state is fields of `TJSEngine`/`TJSVM`/`TJSDebugger`: breakpoints,
  step-frame depth, pause reason, selected frame; no global state.
- Variable inspection goes through `TJSFrame.Env` and the `TJSEnv` chain; modification
  is performed via `SetMutableBinding`/`TJSObject.Put`.
- `DebugEvaluate` compiles the expression and executes it in the environment and `this`
  of the selected frame, importing the private source→target mapping from the frame's
  prototype; therefore `this.#x` is accessible inside the class. During evaluation,
  debug hooks and GC are suppressed.
- Breakpoints are stored in a per-engine list; source/line are compared after
  `LineForPC`; conditional expressions are cached as prototypes.

#### M14 Implementation Refinements (adopted before coding)

- Debugger state is moved into an internal unit, `src/jsdebug.pas`
  (`TJSDebugger`, `TJSDebugBreakpoint`, source registry); the public class
  is still single — `TJSEngine`.
- Frame indexing: `0` is the current/top frame, then outward. For each
  frame, the `PC` of the last instruction is stored; line/column are taken from
  `TJSFunctionProto.Chunk.LineForPC`.
- `OnDebugPause` is synchronous: called in the VM hook. The host can call
  `DebugContinue`/`DebugStep*` directly from the callback; if it does not,
  execution continues as after `DebugContinue`.
- `DebugPaused = True` only for the duration of the callback. While it is active,
  `Evaluate`, `ProcessDeferred`, and `CollectGarbage` yield `EInvalidOp`; GC is not
  run. Values obtained while paused are valid until `Continue`; to
  store them after it — `Protect`.
- Breakpoint conditions are compiled lazily once into
  `TJSFunctionProto` and cached in the breakpoint; an error in the condition is treated
  as a hit, and the text is written to `LastError` via the debug callback.
- `Temporary` is implemented as one-shot: after firing, the breakpoint
  is disabled; `IgnoreCount` is decremented on each match, `HitCount`
  is incremented on all matches.
- `DebugRunToLine` remembers the source/line of the current frame and first waits for the line
  to change, then for a match with the target (protection against an immediate repeated pause).
- Pause on exception fires for `opThrow` and VM errors created
  via `ThrowError`; native exceptions outside the VM are not intercepted.

#### M14 Milestones

1. **M14.1 (done).** Enable/disable, source registry, pause/resume,
   step into/over/out, run-to-line; debug hook in the VM.
2. **M14.2 (done).** Breakpoints (line/function/conditional/temporary/ignore),
   pause on exceptions, hit count.
3. **M14.3 (done).** Call stack, locals/closures/global/arguments, get/set,
   `DebugEvaluate`, value protection on `Continue`.
4. **M14.4 (done).** Public API, event callback, `tests/debug_test.lpr`,
   documentation `docs/USER_API_MANUAL.en.md`.
5. **M14.5 (partially).** The CLI debugger is implemented in M28; the remote
   JSON/DAP protocol remains a separate task; the runtime profiler is
   implemented in `TJSEngine` (§15.84).

#### M14 Definition of Done

- A breakpoint stops execution at the required line/function.
- Step into/over/out and run-to-line behave according to frame depth.
- Exceptions can be stopped before/during unwinding.
- The stack, variables, and `this` are correct for the selected frame.
- A variable modification is visible to subsequent code; `DebugEvaluate` works in
  the frame.
- With `DebugEnabled` off, behavior and performance do not change.
- `debug_test`, `gc_test`, `thread_test`, `host_test`, `deferred_test` are green.

### 15.5. ES5 gaps: arguments, Object.create, locale (M15, implemented)

The next milestone after M14 closes three practical gaps in ES5.1.

#### arguments

- Non-strict `arguments` is an exotic `Arguments` object:
  indexed properties, `length`, `callee` (writable, non-enumerable).
- For `index < min(argc, paramCount)` the index maps to the parameter binding:
  reading/writing `arguments[index]` and the parameter see the same value.
- `delete arguments[index]` removes the property and breaks the mapping.
- `arguments.length` is an ordinary writable/configurable data property; changing
  it does not perform ArraySetLength and does not delete indices.
- Strict `arguments` is not mapped to parameters; `callee` is an accessor that
  throws `TypeError`.
- `Object.prototype.toString.call(arguments)` yields `[object Arguments]`.
- Implementation: `TJSArguments` (a descendant of `TJSArray`) in `jsvm`, with
  environment tracing and a refcount of the function prototype.
- Lazy creation: `TJSFunctionProto.NeedsArguments` is set by the compiler on
  references to `arguments` (including `typeof`, assignment, destructuring,
  delete, for-in); arrow functions inherit the owner of the outer non-arrow
  function, direct `eval`/`with` force the flag. The VM creates the object only
  when the flag is set; with an active debugger it always does so that the frame
  sees `arguments`. A parameter named `arguments` still suppresses the object.

#### Object.create / defineProperties

- `Object.create(proto, properties)` with a second argument applies descriptors
  in the same way as `Object.defineProperties`.
- All own property names of the descriptors object are enumerated, not only the
  enumerable ones; each descriptor must be an object, otherwise `TypeError`.
- A shared helper is used by `Object.create` and `Object.defineProperties`.
- Full `[[DefineOwnProperty]]` remains a separate task.

#### Locale methods

- `Array.prototype.toLocaleString`: elements go through their `toLocaleString`,
  `null/undefined` give an empty string, the separator is a comma.
- `Number.prototype.toLocaleString` and `Boolean.prototype.toLocaleString` are
  still equivalent to `toString` (without RTL formatting).
- `String.prototype.toLocaleLowerCase/toLocaleUpperCase` use RTL Unicode simple
  case mapping (M24).
- `Date.prototype.toLocale*` are already implemented via RTL `FormatDateTime`.
- Special casing and locale-specific numeric formatting remain a limitation.

#### M15 readiness criteria

- Mapped/strict arguments are covered by JS tests, including delete/length/callee.
- `Object.create` with a second argument creates properties with the given
  descriptors; `defineProperties` validates descriptors.
- Locale methods are present and give a deterministic result for the current
  implementation.
- `run_tests.sh` is green, including `debug_test`.

### 15.6. File I/O as an opt-in extension (M16, implemented)

File operations are not part of ECMA-262 5.1 and must not be part of the base
engine. This milestone is designed as an extension that the host enables only
when needed; without enabling it, the globals `fs`/`readFile`/`writeFile` are
absent.

#### Principles

- The public class remains a single one — `TJSEngine`; enabling the extension is
  done by its explicit methods, the implementation is in the internal unit
  `src/jsfs.pas`.
- The extension is per-engine: root directory, permissions and state are fields
  of the instance; there is no global state and no shared file caches.
- It is disabled by default. When enabled, an explicit sandbox-root is required;
  paths are interpreted relative to it.
- Absolute paths outside the root, `..` escapes, and symlink/junction
  components (Unix `fpReadLink`; Windows `FILE_ATTRIBUTE_REPARSE_POINT`) are
  rejected. The canonical path is checked before the operation.
- Text at the boundary is UTF-8 and `UnicodeString` inside the engine; the
  binary API passes raw bytes via `ArrayBuffer`/typed arrays/`DataView` without
  decoding.
- Errors are typed JS exceptions (`EJSThrow`), without `Halt` and without leaks
  of Pascal exceptions outward.
- File values never become implicit GC roots; the returned strings/arrays belong
  to the engine heap.

#### Public API

```pascal
type
  TJSFileSystemOptions = set of (fsoRead, fsoWrite, fsoCreate, fsoDelete,
    fsoList, fsoMeta);

  TJSEngine = class
  public
    procedure EnableFileSystem(const ARootDir: UnicodeString;
      AOptions: TJSFileSystemOptions);
    procedure DisableFileSystem;
    property FileSystemEnabled: Boolean;
    property FileSystemRoot: UnicodeString;
  end;
```

After enabling, `fs` is installed on the global object (if it is not already
occupied). The implemented set of synchronous functions:

- `fs.readFile(path[, encoding])` — text (UTF-8 by default);
- `fs.writeFile(path, data[, encoding])`, `fs.appendFile(...)` (also accept
  `ArrayBuffer`/typed arrays/`DataView`);
- `fs.readFileBinary(path)` (`ArrayBuffer`), `fs.writeFileBinary`/
  `fs.appendFileBinary` — raw bytes without UTF-8 decoding;
- `fs.exists(path)`, `fs.stat(path)` (size/mtime/isFile/isDirectory);
- `fs.remove(path)`, `fs.rename(old, new)`;
- `fs.mkdir(path)`, `fs.rmdir(path)`, `fs.readDir(path)`.

The options filter access: for example, `fsoRead` without `fsoWrite` makes a
write a `TypeError`/`Error`; `fsoList` controls `readDir`. `stat` may return an
ordinary ES5 object.

#### Asynchrony

The synchronous M16 core does not create hidden threads. The async callback forms
(M23) perform the operation immediately and place `(err, result?)` into the
per-engine deferred queue; the callback is invoked only from `ProcessDeferred`.
Success gives `err = null`, an error gives the JS exception value or a string.
F12 adds the host-driven worker runtime, but file I/O inside a worker remains
synchronous; true parallel fs I/O is outside the subset.

#### M16 milestones

1. **M16.1 (done).** `jsfs.pas`, per-engine options/root, normalization and
   sandbox path checking, `Enable/DisableFileSystem`.
2. **M16.2 (done).** Synchronous read/write/append, UTF-8, errors and tests.
3. **M16.3 (done).** `stat`, `exists`, `remove`, `rename`, directories/`readDir`.
4. **M16.4 (done as M23).** Async callback API on top of the deferred queue.
5. **M16.5 (done).** `USER_API_MANUAL` documentation, `fs_test` with a temporary
   directory inside the project, final verification.

#### M16 readiness criteria

- Without `EnableFileSystem` there are no file globals.
- Operations do not escape the sandbox-root; absolute/`..`/symlink escapes are
  rejected.
- A read-only configuration does not allow write/create/delete.
- File errors arrive as JS exceptions and do not break the engine.
- Two `TJSEngine` instances with different roots do not affect each other.
- `fs_test` uses only a directory inside the project and passes in
  `run_tests.sh`.

### 15.7. Global JS timers (M17, implemented)

On top of the M13 queue, the familiar JS functions `setTimeout`,
`setInterval`, `clearTimeout`, `clearInterval` are added. There are no background
threads: the callback is invoked only through `ProcessDeferred`, when the host
calls it in its event loop.

- `setTimeout(callback, delay[, ...args])` and
  `setInterval(callback, delay[, ...args])` return a numeric token.
- `delay` is converted to a number: NaN/negative → 0, the upper bound is
  `Integer`.
- Additional arguments are copied into the queue record (GC roots).
- `clearTimeout`/`clearInterval` accept a token; an unknown/invalid token is a
  no-op.
- A non-function callback gives `TypeError`.
- `this` for the callback remains `undefined`/global for non-strict, as in the
  current `SetTimeout`.
- CLI/REPL do not run timers themselves: for them to fire, the host must call
  `ProcessDeferred`; this preserves the single-threaded M13 model.
- Timer state is per-engine; there is no global mutable state.

Implemented in `TJSEngine`: `SetupTimerFunctions` installs four global functions,
tokens correspond to M13. The criteria are covered by `deferred_test`:
arguments, interval clearing, TypeError for a non-function, and GC roots.

### 15.8. Full DefineOwnProperty (M18, implemented)

`Object.defineProperty`/`defineProperties`/`create` use the full
`DefineOneProperty` for JS descriptors. The internal calls
`DefineDataProperty`/`DefineAccessorProperty` for built-in objects are
unchanged.

- Validation: `value/writable` cannot be mixed with `get/set`; `get/set` must
  be functions or undefined; otherwise `TypeError`.
- For a new property, missing attributes are false/undefined; for an existing
  one, they are preserved if the field is not specified.
- Non-configurable: changing enumerable/configurable, changing the
  data/accessor type, enabling writable, and changing the value when
  writable=false are forbidden; the same value/function is allowed.
- Configurable: data↔accessor transitions and changing the present fields with
  ES5 defaults are allowed.
- SameValue for values/functions (NaN equals NaN).
- Errors are `TypeError`; a failed definition must not partially modify the
  property.
- Limitations of the first version: exotic `Array.length` and mapped `arguments`
  are handled only at the level of ordinary properties; their special algorithms
  remain a separate task.

Implemented and covered by `define_property.js`: attribute preservation,
non-configurable transitions, data/accessor, invalid descriptors, and a
nonextensible object; `freeze/getset/objects` remain green.

### 15.9. Number formatting accuracy (M19, implemented)

Two practical gaps in `Number::toString`:

1. `Number.prototype.toString(radix)` currently prints only the integer part and
   loses the fraction.
2. For subnormal numbers, RTL `FloatToStrF` gives a non-shortest representation
   (`4.9e-324` instead of `5e-324`, `9.9e-324` instead of `1e-323`).

M19 fixes both cases without changing the general algorithm for normal numbers.

- Radix 2–36: the integer part is converted by long division of the decimal
  string (works for large doubles too), the fractional part by multiply-by-radix.
  For 2/4/8/16/32 the representation is exact, including subnormal; for other
  radices, up to 32 digits.
- Subnormal: digits/decimal exponent are extracted from the RTL string, then
  shorter roundings are enumerated; the first representation that reads back
  into the same `Double` (round-trip) is chosen.
- Negative sign, NaN/Infinity, and radix=10 preserve the behavior.
- Residual limitation: the "ideal" shortest representation for non-powers of
  two remains approximate.

Implemented and covered by `numbers2.js`: fractional radix 2/8/16, a long
binary fraction, `Number.MIN_VALUE`, adjacent subnormals, and a negative
subnormal.

### 15.10. RegExp: class escapes and validation (M20, implemented)

In `ParseClass`, escape classes were simplified: `\D/\W/\S` inside `[...]` lost
their complement, `\B` and `\1..\9` inside a class produced NUL, and `{m,n}`
with `m>n` was not validated.

M20 fixes:

- `\d/\w/\s` and their negated variants inside a character class produce the
  correct union of ranges; `[^\D]` works as an intersection with the complement.
- `\b` in a class is backspace; `\B` is the literal `B`; `\8/\9` are literals.
- `\0` and `\1..\7` in a class read up to three octal digits (legacy behavior).
- `{m,n}` with `n < m` gives `SyntaxError`.
- Outside a class, the current backreference semantics are preserved; multi-digit
  backreferences and the full legacy fallback for `\12` are a separate task.

Implemented and covered by `regex2.js`: negated classes, `[^\D]`, `\B`,
octal in a class, and `{2,1}`; `regex.js` remains green.

### 15.11. RegExp: multi-digit backrefs and legacy octal (M21, implemented)

Outside a character class, `\1..\9` is read as a single digit, so `\12` does not
work as a backreference to group 12 and does not fall back to legacy octal.

M21 adds a preliminary count of capturing groups and resolves decimal escapes
after the template is fully parsed:

- First the number is read as decimal (up to 3 digits). If `1 <= N <= groupCount`,
  it is backreference N.
- Otherwise the legacy fallback is enabled: `\1..\7` read up to three octal
  digits, `\8/\9` are identity; the remaining digits become ordinary literals.
- `\0` and octal inside a class are limited to three digits.
- The counting pass ignores `(?:`, lookahead, escaped parentheses, and
  parentheses inside classes.

Implemented and covered by `regex3.js`: `\12` with 12 groups, `(a)\12` as octal,
`\1234`, `\8`, `\18`, octal in a class, and the `\2` fallback;
`regex.js`/`regex2.js` remain green.

### 15.12. Exotic DefineOwnProperty: Array.length and arguments (M22, implemented)

M18 implemented the full descriptor path for ordinary objects. Two exotic cases
remained:

- `Array.length` is a non-enumerable/non-configurable data property with special
  writable and truncation behavior; it is currently absent from
  `GetOwnProperty`, and `defineProperty` creates an ordinary property without
  changing the actual length.
- mapped `arguments[index]` — after `Object.defineProperty` with a data value,
  the parameter binding must be updated; an accessor descriptor must break the
  mapping.

M22 adds:

- `TJSArray.LengthWritable`; `Put('length')` respects the flag; defineProperty
  validates value/configurable/enumerable and forbids writable=false→true.
- `Object.getOwnPropertyDescriptor(array, 'length')` and `getOwnPropertyNames`
  include length; `freeze/seal` make length non-writable.
- A virtual hook `TJSObject.PropertyDefined`; `TJSArguments` overrides it for
  mapped-index data/accessor.
- The full ArraySetLength with stopping at a non-configurable index is implemented
  in M25; a separate boolean result is still not returned outward.

Implemented and covered by `exotic.js`: defineProperty length, writable
transitions, getOwnPropertyDescriptor/getOwnPropertyNames, freeze, and
defineProperty on mapped arguments; `arguments/define_property/freeze` remain
green.

### 15.13. Async fs API on top of the deferred queue (M23, implemented)

The synchronous M16 core is ready. M23 adds callback forms without background
threads: the operation is performed immediately, the result/error is placed in
the per-engine M13 queue, and the JS callback is invoked only from
`ProcessDeferred`.

- `fs.readFile(path, callback)` / `fs.readFile(path, encoding, callback)`;
  `fs.readFileBinary(path, callback)` returns an `ArrayBuffer`.
- `fs.writeFile`/`appendFile`/`writeFileBinary`/`appendFileBinary` with the
  callback as the last argument.
- `fs.stat/readDir/remove/rename/mkdir/rmdir` with the callback last.
- The callback receives `(err, result?)`; success gives `err = null`, an error
  gives the JS value from `EJSThrow.Value` or a message string.
- If the operation/error occurred before enqueueing, the callback still receives
  err.
- `exists` remains sync (the deprecated style in Node).
- `jsfs` receives `PostCallback` from `TJSEngine`; jsfs does not know the
  deferred class directly and stores no global state.
- Limitation: the operation blocks the thread until the callback is enqueued;
  it is an async API by contract, but not parallel I/O. The F12 worker runtime
  does not make fs asynchronous: true parallel fs I/O remains outside the subset.

Implemented and covered by `fs_test`: read/write/stat/error callback, binary
API, no invocation before `ProcessDeferred`, arguments, and operation after
Disable/re-enable.

### 15.14. Unicode case mapping and locale methods (M24, implemented)

`StrUpper/StrLower` are currently ASCII-only, so `String.prototype.toUpperCase/
toLowerCase` and regex `ignoreCase` do not work with Cyrillic/Latin with
diacritics.

M24:

- On Unix the RTL manager `cwstring` is connected; `StrUpper/StrLower` use
  `UnicodeUpperCase/UnicodeLowerCase`.
- `toLocaleLowerCase/toLocaleUpperCase` follow the same path.
- `regex ignoreCase` for single characters uses a Unicode lower-case comparison
  (the ASCII branch remains the fast path).
- `localeCompare` can use `UnicodeCompareText` (the result is normalized to
  -1/0/1).
- Limitation: RTL simple case mapping does not do special casing (`ß` does not
  expand to `SS`), and locale-specific numeric formatting of Number/Boolean
  remains a separate task.

Implemented and covered by `unicode.js`: Latin-1/Cyrillic in upper/lower,
locale forms, `/i`, and `localeCompare`; `stdlib2`/`regex` remain green.

### 15.15. Full ArraySetLength (M25, implemented)

The current array truncation removes all indices `>= newLen` without regard for
non-configurable elements. ES5 ArraySetLength must go from the highest index
downward, delete configurable elements, and on the first failure stop, set
`length = failedIndex + 1`, and return failure.

M25:

- `SetLengthValue(AValue, AThrow=True)` receives a throw flag.
- First the maximum non-configurable index `>= newLen` is found; only indices
  above it are deleted, and length remains `badIndex + 1`.
- If there are none, all `>= newLen` are deleted and length is updated.
- Non-strict assignment `arr.length = n` does not throw on failure; strict/
  defineProperty throw `TypeError`.
- `TJSArguments.SetLengthValue` breaks the mapping even on a partial/failed
  truncate via `finally`.
- Known limitation: ArraySetLength still does not return a separate boolean
  outward; the JS path passes the exception through `AThrow`.

Implemented and covered by `array_length.js`: non-configurable tail,
strict/non-strict assignment, defineProperty length, and a successful truncate;
`exotic/freeze` remain green.

### 15.16. ES5 WhiteSpace and class ignoreCase (M26, implemented)

`JSTrim` and regex `\s` cover only ASCII spaces, NBSP, and line separators.
ES5 WhiteSpace includes U+1680, U+2000–U+200A, U+202F, U+205F, U+3000, U+FEFF.

M26:

- Adds `JSIsWhitespaceOrLineTerm` in jscore and uses it in `JSTrim`
  (`trim`, ToNumber/parseInt/parseFloat).
- Extends regex `\s` and complement `\S` (including inside a class) with the full
  ES5 WhiteSpace + LineTerminator.
- Fixes `CharInClass` ignoreCase: instead of mutating `CC` on each range, the
  original character and its Unicode lower/upper variants are checked.
- Residual limitation: special casing (`ß`→`SS`) is not included.

Implemented and covered by `whitespace.js`: trim/parseInt, regex `\s`/`\S` on
U+1680/U+2000/U+3000/U+FEFF, and class ignoreCase; the remaining tests are
green.

### 15.17. Unicode special casing (M27, implemented)

RTL `UnicodeUpperCase/UnicodeLowerCase` performs simple mapping, therefore:
- `ß` remains `ß` rather than `SS`;
- ligatures `ﬀﬁﬂﬃﬄﬅﬆ` are not expanded;
- Greek `Σ` in lower case is always `σ`, without final sigma.

M27 adds, on top of the RTL mapping, minimal ES5/Unicode SpecialCasing:

- upper: `ß→SS`, `ŉ→ʼN`, `ǰ→J̌`, ligatures `FB00–FB06`;
- lower: final sigma `Σ→ς` when there is a preceding cased letter and no
  following cased letter;
- other characters use simple mapping;
- regex `/i` continues to use simple case folding (as in ES5 non-unicode).

Implemented and covered by `special_case.js`: ß, ligatures, ŉ, ǰ, and three
variants of Σ; `unicode.js` and the remaining tests are green.

### 15.18. CLI debugger (M28, implemented)

M14 provided a programmatic debug API. M28 adds a minimal CLI on top of it:

- `JScript --debug file.js` (`-d`) runs the file with `DebugEnabled`, a pause on
  entry, and `DebugBreakOnException`.
- While paused, commands are read from stdin: `b line [condition]`, `d id`,
  `c/continue/run`, `s/step`, `n/next`, `o/out`, `r line`, `bt`, `l`,
  `p expr`, `q/quit`, `h/help`.
- `b` uses `DebugCurrentSource`; on a stop, the reason and source:line:column are
  printed.
- Prompts `(dbg) ` only on a TTY; pipe mode produces deterministic output.
- `q`/EOF throw an internal `EDebugQuit` and unwind execution.
- Limitation: this is a line-oriented CLI without history/remote protocol/UI.

Implemented and covered by the pipe test `debug_cli`: initial pause, breakpoint,
`p i`, breakpoint removal, and continuation; `debug_test` and the remaining
tests are green.

### 15.19. Full RegExp backtracking (M29, implemented)

The current backtracking does not continue an alternative after a successful
branch choice: `/(a|ab)c/` on `abc` first takes `a`, then cannot return to `ab`
and yields `null`. Likewise, a quantifier does not reopen alternatives inside an
atom.

M29 replaces the first-success matcher with continuation-passing:

- `TRegCont.Run(pos)` — continuation of the rest of the pattern;
- `MatchSeqCont/MatchAltCont/MatchAtomCont/MatchQuantCont` pass the continuation
  through and enumerate variants until success;
- groups/lookahead/backrefs restore captures on failure;
- the quantifier enumerates repetitions and alternatives of the atom, with
  zero-length protected against infinite loops;
- top-level `ExecAt` uses a final continuation to fix the end pos.

Implemented and covered by `regex4.js`: `(a|ab)c`, nested alternatives,
greedy/lazy quantifiers, captures/lookahead, and resetting captures between
iterations. The comparison corpus with Node shows no discrepancies in the
supported set. Simple quantifiers use the iterative path; ALG-3 is implemented —
R-1a/R-1b are closed (Pike VM plus explicit-stack VM with undo log/memoization).
The remaining R-1a fallback keeps per-match `RangeError` for NP-hard backref
fragments (see §24.5, §24.10.1b).

### 15.20. Direct/indirect eval (M30, implemented)

Currently `eval` always executes code in the current environment, so an alias and
an indirect call erroneously gain access to the caller's local variables.

M30:

- The compiler marks the `eval(...)` call site with a special opcode `opCallEval`;
  member/alias/comma calls remain ordinary `opCall`.
- `opCallEval` performs direct eval only if the callee is the original built-in
  eval function (`TJSFunction.IsEval`); otherwise it is an ordinary call.
- Direct eval uses `FCurrentEnv`; indirect eval/alias/eval.call use the global
  environment.
- A non-string argument and the absence of an argument preserve the current
  semantics.
- Residual limitation: strict inheritance of direct eval and the full specifics
  of eval code are a separate task.

Implemented and covered by `eval2.js`: direct/alias/comma/`eval.call`/`apply`/
shadow/global var; `eval.js` and the remaining tests are green.

### 15.21. Generic Array methods and holes (M31, implemented)

Array methods were tied to `TJSArray`. M31 moves them to the ES5 array-like
contract:

- `ToObject(this)` + `length` for `join/push/pop/forEach/map/filter/every/
  some/reduce/reduceRight/indexOf/lastIndexOf/slice/concat/reverse/shift/
  unshift/splice/sort/toLocaleString`;
- callback methods skip holes via `HasProperty`;
- `map/slice/concat` preserve the result's length/holes, `filter` compacts;
- `push/pop/shift/unshift/splice/sort` work through `Put/DeleteProperty` and
  writing `length`, so they apply to `arguments` and array-like objects;
- `Array.prototype.join/toString/push/pop` in `jsbuiltins` are also generic.

M58 converts length to ES5 ToUint32 (Int64 0..2^32-1) and refines `sort`: the
comparator is validated, `undefined` and holes go to the end in ES5 order.

Criteria: `array_generic.js` covers array-like/arguments/holes and mutating
methods; `stdlib2/exotic/arguments` are green.

### 15.22. let/const and block environments (M32, implemented)

ES6 lexical declarations are added on top of the current dynamic `TJSEnv` chain.

- AST/parser: `let`/`const` in statements and `for` init, `const` requires an
  initializer; `let`/`const` are lexical declarations.
- Compiler: for program/function body and explicit blocks a declarative lexical
  env is created; direct lexical declarations are declared in the TDZ at the
  start of the block and initialized at the declaration point.
- New opcodes: `opPushLexScope`, `opDeclareLexical`, `opInitializeName`.
- `TJSEnv` gains InitializeBinding; assignment before initialization and reading
  the TDZ yield ReferenceError; const assignment gives TypeError.
- Scope depth is tracked in `TLoopContext`/`TJSHandler`; break/continue/return/
  handler restore perform `opPopScope`.
- `for (let ...)` gets a lexical env around the loop; per-iteration copy is
  implemented in M36 (see §15.26).
- `var` hoisting remains function/global, lexical declarations are block.

Implemented and covered by `let_const.js`: shadowing, TDZ, const, block, for-let,
switch-let, return/break/throw cleanup. Per-iteration copy for `for (let ...)`
is implemented in M36 and covered by `let_loop.js`.

### 15.23. Classes (M33/M35, implemented)

Basic classes: declarations/expressions, constructor, prototype/static methods,
get/set, strict-by-default. `extends`/`super`/`new.target` were added in
M35/M37, class fields/private/static blocks in M46–M50/M56.

- AST: `nkClass`, `nkClassElement`; the parser supports non-computed names,
  optional `static`, `constructor`, methods/get/set.
- A class declaration is a lexical binding (TDZ like let); a named class
  expression gets an inner class scope.
- Compiler lowering into existing functions/prototypes: constructor closure,
  non-enumerable prototype/static methods via `opDefineMethod`/getter/setter;
  the class constructor is marked `IsClassConstructor` and can only be called
  with `new`.
- Methods are strict, the constructor is strict; `constructor` is not created as
  a prototype method.
- Instance/static fields, computed fields, static blocks, and private
  fields/methods were added in M46–M50/M56; see §15.36–15.39.

Implemented and covered by `classes.js`: declaration/expression, methods/static/
get/set, non-enumerable prototype methods, methods without `prototype`,
prohibition of `new method`, constructor-only-new, class TDZ. `extends/super`
are implemented in M35, `new.target` in M37, computed super/receiver getters in
M38. `extends null` is implemented; certain rare forms remain.

### 15.24. Arrow functions (M34, implemented)

- Parser: `x => expr`, `(a,b) => expr`, `() => expr`, block body; `=>` was added
  to the lexer, a newline before `=>` is forbidden.
- An arrow is `TJSFunctionNode.IsArrow`/`TJSFunctionProto.IsArrow`; the VM saves
  `ArrowThis` when creating the closure, does not create its own `arguments`,
  and uses the outer `arguments` and lexical `this`.
- An arrow has no `prototype`; `new arrow()` gives TypeError.
- Generators are implemented in ASY-1 (§15.60) and async arrows in ASY-2
  (§15.61); generator arrows are invalid by syntax. default/rest/pattern
  parameters were implemented in M54.

Criteria: `arrows.js` (expression/block body, lexical this/arguments, no new,
no prototype); the remaining tests are green.

### 15.25. class extends/super (M35, implemented)

- Parser: `extends` expression, primary `super`, `super(...)`, `super.name`.
- `TJSFunction.HomeObject` (traced): constructor → class function, method →
  prototype/static home, arrow inherits HomeObject.
- `opInitClass` binds `C.[[Prototype]]=B` and `C.prototype.[[Prototype]]=B.prototype`.
- `opCallSuper` calls `HomeObject.[[Prototype]]` as a constructor with the current
  `this`; `opLoadSuperProp` reads a property from the super-prototype.
- Derived class supports a default derived constructor; `new.target`
  was added in M37, computed super/receiver getters in M38. `extends null` is
  supported: `C.prototype` has prototype `null`, the constructor inherits
  `Function.prototype`, and `super()`/default derived throws `TypeError`.
- Class methods remain non-constructors, static inheritance goes through
  `C.[[Prototype]]`.

Implemented and covered by `classes2.js`: extends, super constructor/method/static,
default derived constructor, prototype chain, instanceof and super through an arrow.
Limitations: computed super property and super-getters with receiver.

### 15.26. Per-iteration let bindings (M36, implemented)

Before M36 `for (let ...)` used one binding per loop, so closures
saw the last value. M36 introduces copying of the loop environment on each
iteration.

- New `opRenewLexScope`: creates a new declarative env with the same outer and
  copies all bindings (value/mutable/initialized/deletable); the top of
  `Frame.EnvStack` is replaced, the old env stays alive through closures.
- In `for (let ...)`: `opRenewLexScope` is emitted before update, so the body
  closure sees the pre-update value; update executes in the new copy.
- In `for-in` with let/const: renew before assigning the next key.
- Break/continue/pop use the existing scope-depth mechanism.
- Supported: `Symbol`/iterator protocol and `for-of` for Array, String,
  arguments and user iterables; blocks/classes are not affected.

Implemented and covered by `let_loop.js`: closures in a regular for, continue,
for-in and mutation inside the body; `let_const.js` and the other tests are green.

### 15.27. new.target (M37, implemented)

- AST/parser: `new.target` as a primary expression.
- `TJSFrame.NewTarget`; `CallFunction` receives `ANewTarget`, `ConstructFunction`
  passes the constructor itself, `opCallSuper` preserves the original target.
- Arrow captures `new.target` when creating the closure (like `this`).
- `opLoadNewTarget` outside a function/call without new yields undefined.
- Derived/default constructor and super(...) preserve the target of the outer `new`.

Implemented and covered by `new_target.js`: base/derived/default derived, arrow
capture and global undefined; `classes*` green.

### 15.28. Computed super and receiver getters (M38, implemented)

- `super[name]` and `super[name]()` compile through `opLoadSuperPropDyn`.
- `TJSObject.GetWithReceiver` looks up the property along the prototype chain and calls
  the getter with the current `this` (receiver), not with the home/base object.
- `opLoadSuperProp`/Dyn use `GetWithReceiver`; data properties and methods
  are returned as before.
- Computed class method names implemented in M42; `super.x = v`/setter and
  `super[expr] = v` in M43.

Implemented and covered by `super_computed.js`: `super[expr]` method call and getter
with the correct receiver; setter/computed class names — `super_set.js`/
`class_computed.js`; `classes*` green.

### 15.29. Strict inheritance of direct eval (M39, implemented)

- `TJSParser.Create` accepts a strict-context; `Parse` does not reset it to
  false, so eval code inherits the caller's strict.
- `EvalInEnvEx` accepts `AStrict`; direct eval passes the strict flag of the current
  frame, indirect eval/Function constructor — false (own
  directives only).
- Direct eval receives the `this` of the current frame, including strict `undefined`.
- Test `eval3.js`: sloppy assignment, strict ReferenceError, strict `this`,
  indirect global var.

### 15.30. Date component normalization (M40, implemented)

- `ComponentsToMs` no longer uses `TryEncodeDate/TryEncodeTime`, which
  rejected overflow.
- Month/day/hours are normalized per ES5 MakeDay/MakeTime; `DaysFromCivil`
  is implemented for the proleptic Gregorian calendar.
- Works for `Date.UTC`, the `new Date(y,m,...)` constructor and all
  local/UTC `set*`.
- M58 validates component ranges, timezone offset and `24:00`; the basic
  ES5 Date Time String Format is covered, localized/extended strings are
  a separate task.

Criteria: `dates3.js` (month -1/12, day 0, hours 24, setUTC*, local ctor);
`dates/dates2` green.

### 15.31. Date.parse offsets/fractions (M41, implemented)

- ISO parsing accepts `Z`, `+HH:MM` and `-HH:MM`; the offset is subtracted from the
  UTC components.
- Fractional seconds longer than 3 digits no longer break parsing: extra digits
  are discarded.
- A date-only string is still interpreted as UTC; date-time without an
  offset — as local, as ES5-compatible practice requires.
- An invalid/unsupported format yields NaN.

Implemented and covered by `dates4.js`: Z, ±HH:MM, long fraction, date-only and
NaN; `dates*` green.

### 15.32. Computed class method names (M42, implemented)

- `TJSClassElement.KeyExpr` for `[expr]`; constructor remains
  non-computed only.
- Parser accepts computed methods/get/set/static.
- New opcodes `opDefineMethodDyn/GetterDyn/SetterDyn`: the key is evaluated at
  runtime and coerced to a string.
- Getter/setter for a single key preserve the other half of the accessor pair.
- `++/-- super.x` implemented in M45, class fields in M46.

Implemented and covered by `class_computed.js`: method/static/get/set with a runtime key
and computed `constructor` as a regular method; `classes*` green.

### 15.33. Super setters (M43, implemented)

- `TJSObject.SetWithReceiver` looks up the property along the super-prototype, for an accessor
  it calls the setter with receiver, for writable data it creates/changes the receiver's own
  property.
- `opPutSuperProp`/`opPutSuperPropDyn` use the current `this` as receiver.
- Compiler supports `super.x = v`, `super[k] = v`, as well as compound
  `super.x += v`/`super[k] += v`.
- `super.x++/--` implemented in M45.
- Setter errors/non-writable property go through the usual strict mechanism.

Implemented and covered by `super_set.js`: setter, computed setter, compound and
data-property on receiver; `classes*`/`super_computed` green.

### 15.34. Locale-number formatting (M44, implemented)

- `Number.prototype.toLocaleString` uses `FormatFloat` with
  `DefaultFormatSettings`: decimal and thousands separators are taken from the RTL
  locale; grouping and a fractional part up to 15 digits.
- NaN/Infinity remain `NaN`/`Infinity`.
- Boolean/Array locale forms already exist; Date uses the RTL `FormatDateTime`.
- The result depends on the system locale — this is the expected behavior of the host-REPL;
  the test checks the type/digits, not a specific separator.

Implemented and covered by `locale_number.js`; the other tests are green.

### 15.35. `++/-- super.x` (M45, implemented)

- Prefix/postfix updates for `super.x` and `super[expr]`.
- Postfix preserves the old value through `opDup`/`opSwapUnder`.
- Get/set go through `GetWithReceiver`/`SetWithReceiver`.
- `super_set.js` extended with prefix/postfix and computed variants.

### 15.36. Class fields (M46, implemented)

- Parser: `field = expr;`, `field;`, `static field = expr;`; a field without an
  initializer gets undefined.
- Instance fields are compiled into a hidden `$fields` initializer; for a base class
  the VM calls it before the constructor body, for a derived one — after `super(...)` once.
- Static fields are defined on the class through the usual `opPutProp` (enumerable).
- `constructor` cannot be a field; computed fields return CompileError.
- `class_fields.js` checks base/derived static fields, the
  field-before-constructor-body order and default derived.

### 15.37. Computed fields and static blocks (M47/M48, implemented)

- Computed instance/static field names are evaluated once when the class is defined
  in a hidden lexical scope (`$ckN_I`); the initializer/static code reads the
  ready key.
- The initializer of instance fields is launched by the VM: base — before the constructor body,
  derived — after `super(...)`; for superclass fields — in its CallFunction.
- `static { ... }` is compiled into a hidden function called with `this=class`;
  static fields/blocks execute in declaration order.
- `var` inside a static block is local and does not leak outside.
- `super`/class-name in static blocks implemented in M49, private
  fields/methods — in M50/M56. Limitation: `new.target` in a field initializer
  still yields `undefined`.

Criteria: `class_fields_computed.js`, `class_static_block.js`; `class_fields`
and `classes*` green.

### 15.38. super/class-name in static blocks (M49, implemented)

- Class binding is initialized before static fields/blocks, so `C` is available
  inside a static block and a static field initializer (given a preceding
  class binding).
- `opSetHomeObject` sets the HomeObject of the static-block function to the class itself;
  `super.x`/`super[x]` from a static block reads the superclass through the prototype chain
  with `this=class`.
- The static block remains a hidden function called immediately at definition.
- Private fields inside a static block are supported (M50/M56). `super()` in
  a static block is an early `SyntaxError` (it is not a constructor);
  `super.x` and `super[x]` are supported.

Implemented and covered by `class_static_block.js`: super static method, super
getter and class name inside a static block; the other `class*` green.

### 15.39. Private fields/methods (M50/M56, implemented)

- M50 introduced `#name` fields/methods as non-enumerable properties; M56 added
  unique per-class keys, lexical private-scope, brand markers,
  `opPrivateGet/Put/In` and prohibition of external access/`delete`.
- Private methods/get/set are stored on the prototype or constructor with an internal
  key; the instance/static brand is set before the respective initializers.
- Details and limitations — §15.45.

Implemented and covered by `class_private.js` and `class_private_brand.js`.

### 15.40. ES6 object literal enhancements (M51, implemented)

- Shorthand property `{x}`.
- Method shorthand `{m(){...}}` (function without prototype/new).
- Computed keys `{[expr]: value}` and `{[expr](){...}}`.
- Regular `get/set` and spread/destructuring remain as before/separate
  tasks; computed accessors are still rejected.
Implemented and covered by `object_literal_es6.js`: shorthand, method shorthand,
computed keys, method without prototype/new.

### 15.41. Array/object spread (M52, implemented)

- Lexer `...`, AST `nkSpread`, object property kind `opkSpread`.
- Array literal with spread compiles through `opArrayAppend/Hole/Spread`:
  arrays, arguments, strings and array-like objects are expanded element by element.
- Object spread `{...src}` copies own enumerable properties through `Get`
  (getters are called) in the source order.
- Call spread implemented in M53; rest parameters and destructuring — in M54/M55.

Implemented and covered by `spread.js`: array/arguments/string/array-like/object;
the other tests are green.

### 15.42. Call/construct spread (M53, implemented)

- `ParseArguments` accepts `...expr` (nkSpread).
- When spread is present, the compiler builds a temporary array through
  `opNewArray`/`opArrayAppend`/`opArraySpread`, then calls
  `opCallSpread`/`opConstructSpread`.
- Regular calls without spread stay on the static argc.
- `eval(...args)`/`super(...args)` with spread do not yet have special
  semantics; rest parameters and destructuring are separate tasks.

Implemented and covered by `spread_call.js`: call, method, construct and mixed args;
the other tests are green.

### 15.43. ES6 parameters: default/rest/patterns (M54)

Function parameters are extended without changing the AST shape: pattern/default/rest
are expressed by the existing `nkArrayLiteral`, `nkObjectLiteral`, `nkSpread` and
`nkAssignment`.

- Parser: `ParseBindingPattern`/`ParseBindingElement` accept an identifier,
  array/object pattern, `...rest` and `param = default`; rest must be
  last, default after rest is forbidden.
- Functions with a non-simple parameter list are marked `HasComplexParams`; the VM creates
  all parameter names (including those nested in patterns) uninitialized,
  `arguments` in this case is not mapped, `length` is counted up to the first
  default/rest.
- The compiler emits a parameter prologue with `opLoadArgument`/`opLoadRest` and
  initialization of patterns through `opInitializeName`; defaults are evaluated
  sequentially and see only already initialized parameters.
- Array pattern uses the iterator protocol (`opDestructGetIterator`/
  `opDestructStep`/`opDestructSkipStep`/`opDestructRest`) with `IteratorClose`
  on normal/abrupt completion; object pattern uses own/inherited `Get`, and
  object rest uses `opObjectRest`.
- Object rest evaluates computed keys once (via `opDestructToPropertyKey`) and
  excludes them from the result; `super.x`/`super[x]` are supported as
  assignment targets in patterns.
- `using`/`await using` in `for` heads is supported; destructuring in `using`
  is rejected by grammar with an early `SyntaxError`.
- For arrows, pattern parameters are extracted from the expression form and
  normalized by the same `ParseBindingPattern`-like transformation.
- A parameter initialized later remains uninitialized when read from a default
  and yields ReferenceError; externally this exception
  is thrown without a JS Error-value (like the engine's other TDZ errors).
- `eval(...args)`/`super(...args)` remain without special spread semantics.

Implemented and covered by `params_es6.js`: defaults, rest, array/object/nested
patterns, function length, arguments, arrows, methods and class constructors.

### 15.44. Destructuring declarations/assignments (M55)

- `TJSVariableDeclarator.Target` stores the binding pattern; `TJSVariableStatement`
  and hoisting collect all names of the pattern.
- The compiler applies a single `CompilePattern`: identifiers through
  store/initialize, arrays through the iterator protocol, objects recursively,
  defaults through an `undefined` check, rest through `opDestructRest`/
  `opObjectRest`.
- `var/let/const [..] = ...` and `({a} = ...)` use the same mechanism;
  destructuring assignment preserves the RHS as the expression result.
- `catch` supports a binding pattern through a hidden exception name and
  subsequent initialization of the pattern; `for-in` — through the common pattern-store.
- Assignment patterns support identifiers, member targets, and
  `super.x`/`super[x]`; object/key expressions are evaluated after the RHS.
- Array destructuring closes the iterator on normal completion (when not
  exhausted) and on abrupt completion, suppressing `return` errors on the
  throw path; elision consumes the entry without reading its value.

Implemented and covered by `destructuring.js`: var/let/const, assignment, defaults,
rest, nested, member targets, catch and for-in; the other tests are green.

### 15.45. Private brand-checking (M56)

- Private names get a unique per-class key `$p<id>$#name`; the compiler
  tracks a lexical stack of private names, so `obj.#x` outside the class —
  CompileError, while nested functions/arrows inside the class see the name.
- For each class with private elements a hidden brand key
  `$p<id>$#brand` is created; the instance brand is set in the hidden field initializer before the
  private fields, the static brand — on the constructor before the static fields/blocks.
- Reading/writing `.#x` and compound/update operations go through
  `opPrivateGet/opPrivatePut`: the own brand is checked, then the property.
- `#x in obj` is parsed as a separate `nkPrivateIn` and checks the own brand and
  the presence of the private slot; private `delete` is rejected.
- Limitations: the brand property is visible through `Object.getOwnPropertyNames` under
  an internal name (source code cannot name it); a private field,
  read before its field-initializer, yields `undefined`, not a separate
  TDZ error; private computed names are not part of the grammar.

Implemented and covered by `class_private_brand.js`: foreign object, inheritance,
static private, `#x in`, private methods/accessors, compound/update, external
access through `'#x'`/`hasOwnProperty`, `delete` (CompileError) and a nested class;
`class_private.js` and the other tests are green.

### 15.46. Debugger extension (M57, implemented)

M14 remains the base API, M57 extended events, private-aware inspection and the CLI.

#### M57.1. Events and private-aware debug eval

- Added `dprCall`, `dprReturn`, `dprThrow`; `dprException` means
  uncaught. `DebugPauseReason` contains the reason for the current pause.
- `DebugBreakOnCall` stops on entry to a script function (after parameter
  binding), `DebugBreakOnReturn` — before return; available
  are `DebugReturnValue`, `DebugCurrentException`, as well as locals/this on both
  events.
- `DebugBreakOnException` gives a first-chance pause on every throw
  (`dprThrow`); `DebugBreakOnUncaughtException` — only if there is no `hkCatch` in the current or
  outer frames (`dprException`).
- `TJSFunctionProto` stores a private source→target mapping. `DebugEvaluate`
  imports the mapping from the frame's prototype, so `this.#x`/private methods
  work in a debug expression inside the class. `DebugGetVariable('#x')` and
  `DebugSetVariable('#x')` read/write the private storage of the current `this`.
- `DebugSourceText` returns the registered source for the CLI `list`.

#### M57.2. Stepping and CLI

- Step over/out were tested on class methods and `finally`: step over a method
  call does not step into it; `return` inside `try` stops in `finally`,
  then at the caller frame. Frame depth remains the main criterion.
- CLI commands: `info`, `frame <n>`, `l/locals [frame]`, `list [line]`,
  `p/log <expr>`, `watch <expr>`, `unwatch <n>`, `watches`; the selected frame
  is used by `p/log/watch`.
- On call/return/throw the CLI prints the function name, return value or exception
  value; watch expressions are printed at every pause (limit 16).
- `tests/debug_test.lpr` covers call/return, first-chance/uncaught,
  private-aware eval/get/set, step over a class method and finally.
  `debug_cli` covers info/list/frame/watch/log/locals/unwatch.

Criteria met: call/return/throw/uncaught events, private-aware
eval/get/set, step over through classes/finally, new CLI commands; full
`run_tests.sh` green.

### 15.47. ES5.1 wrappers and conformance (M58, implemented)

- `TJSStringObject`/`TJSNumberObject`/`TJSBooleanObject` store a primitive
  value; `new String/Number/Boolean` return a wrapper, a call without `new` —
  a primitive. `Object(primitive)` performs ToObject.
- The String wrapper has ES5 `length` and indices (non-writable, indices
  enumerable/non-configurable), correct `Object.keys`/descriptors.
- `DefaultValue`/`ToBoolean` of wrappers do not allow recursion; `valueOf`/
  `toString` of String/Number/Boolean check the receiver and no longer coerce
  a foreign primitive.
- A non-strict call with a primitive `this` boxes it; strict preserves the primitive.
- `Object.prototype.toString` yields ES5 tags for primitive/Null/Undefined/
  wrappers, Error/TypeError, Math and JSON.
- `Object.keys/getOwnPropertyNames` on primitives yield TypeError;
  `Object.prototype.valueOf/hasOwnProperty/propertyIsEnumerable` perform
  ToObject; `preventExtensions/isSealed/isFrozen` handle non-objects per
  ES5.
- `Number.prototype.toFixed` uses exact binary double rounding;
  `toExponential/toPrecision` normalize `e`/the exponent, digit ranges and
  pad zeros per precision.
- Array-like `length`/`apply`/`split` use ES5 ToUint32 (0..2^32-1);
  `sort` moves `undefined` and holes to the end and validates the comparator.
- `Date.parse` validates component ranges, timezone offset and `24:00`.
- Remaining limitations: RegExp retains some legacy/Unicode-case
  nuances; Number fractional radix for radix ≠ 10 is
  implementation-defined and limited by bit width; `Date.parse` does not accept
  extended/shortened ISO forms outside ES5 core.

Criteria: `wrappers_es5.js` and `es5_conformance.js` (call/new, valueOf/toString,
Boolean false, length/indices, descriptors, Object(...), primitive this, tags,
exact toFixed, ToUint32 length, sort/split, Date validation) and full
`run_tests.sh` green.

### 15.48. Binding optimization: NameId, sorted-index and direct stores (implemented)

- `TJSHeap.Names` — per-heap `TJSNameTable` (`UnicodeString -> NameId`,
  hash 16 buckets, load factor 2.0); `NameId` is unique within the heap and starts at 1.
- `ckName` stores the `NameId` and text; `TJSBinding` stores the `NameId`.
- `TJSBindingList` stores the original order (`FOrder`) and an incremental
  sorted-index by `NameId`; for `N < 8` the search is linear, then binary search.
- `TJSEnv.ResolveBindingEx` returns the env and the `TJSBinding`; hot opcodes
  use `NameId` and do not do a repeated `Find`.
- `TJSNameReference` caches the binding and the env version; add/delete of a binding
  invalidates the cache. `TJSFunctionProto.ParamNameIds` and mapped `arguments`
  also use `NameId`.
- `TJSFunctionProto.HasDynamicScope` is computed by a pre-scan of the AST (taking into account
  `with` and direct `eval`, but without the bodies of nested functions). If the flag is
  not set, identifier-assignment/update compile through
  `opLoadName`/`opStoreName` without materializing a `TJSNameReference`; otherwise
  the reference path is preserved, fixing the LHS target before the RHS.
- Per `tests/bench_bindings.lpr`: lookup `N=256` — ~68 ns for
  `TJSBindingList` and ~128 ns for `env_get` (was ~3.4 µs and ~7.25 µs);
  env construction — ~72 µs (was ~655 µs); JS-level `sum N=256` — 384 ms
  instead of 2437 ms.
- Property lookup, global/with and string dynamic keys remain
  string-based; numeric array-index keys are optimized separately (§15.49).
  Methodology and limits — §22.2 item 3 and `docs/PERFORMANCE_PROFILING.md`.

### 15.49. Numeric PropertyKey (implemented)

- `TJSValue.PropertyKey` for a number that is a canonical array index
  (integer `0…2^32−2`, including `-0`) forms a string through `IntToStr`.
- For fractional, negative, `NaN`, `Infinity` and numbers outside the range
  the common `JSNumberToString` is retained: its result must match
  `ToString` per ES5.
- The optimization does not change the property map and does not bypass accessor properties:
  `TJSArray.Get/Put` still check descriptors and `length`.
- Effect: `PropertyKey` in callgrind 47.44%→5.85% (`array`) and 36.58%→5.66%
  (`property`); benchmark `array` 3.80×, `property` 3.11× over the initial
  baseline. Check — `tests/cases/numeric_keys.js`.

### 15.50. VM hot path and TList (implemented)

- `RunFrame` keeps one `try` per instruction series; `InOpcode` distinguishes
  an exception from an opcode and from debug/budget preparation, so the JS handler
  of the current frame intercepts only the former.
- `DebugActive` is inlined in the hot loop; `DebugCheckInstruction`
  is called only when the debugger is active.
- `Code.Memory`/`Code.Size` are cached on frame entry; the opcode and operand
  are read directly, without `TJSChunk.ReadOp/ReadOperand` on every instruction.
- Hot list accessors (`TJSValueList`, `TJSStringList`, `TJSBindingList`,
  `TJSPropertyList`, `TJSConstantList`, `TJSLineList`, `TJSHandlerList`)
  read elements through `List^[i]`; indices are validated by the caller code.
- `TJSChunk.LineIndexForPC` obtains the `PPointerList` once and does not call
  `LineAt`/`TList.Get` on every step of the binary search.
- `TJSVM.Push/Pop/Peek`, `TJSValueList` accessors and
  `TJSBindingList.IndexLowerBound` are marked inline.
- `TJSValueStack` (VM operand stack) uses `TList` only as a buffer,
  stores an explicit `FUsed` and caches `PPointerList` in `FData`;
  `Push`/`Pop`/`Truncate` do not call `Add`/`Delete`/`Notify`. The inherited
  `TList.Count` is not used by the stack.
- `LineIndexForPC` caches `FLineData` and checks neighboring records from
  the last index before the binary search.
- Effect: SEH in callgrind 10–13%→5–8%; final benchmark over baseline
  `loop` 7.19×, `call` 8.97×, `bindings` 3.20×, `property` 6.04×,
  `array` 7.22×, `regexp` 1.81×.

### 15.51. Dense elements Array (implemented)

- `TJSArray` has a dense mode: `FDense=True`, index elements in
  `TJSValueList` (nil = hole); the property map remains for non-index properties.
- Invariant: a dense array contains no index properties in `FProperties`;
  holes/length/descriptors/accessors are allowed only in sparse mode.
- `Properties` — getter; `GetOwnProperty`/`DefineDataProperty`/
  `DefineAccessorProperty` virtual. descriptors/keys/for-in/freeze/seal/
  spread materialize dense elements into the property map.
- Dense Put/Delete support holes and length; indices `>= 65536`,
  non-extensible hole creation, defineProperty/accessor and inspection switch
  the array to sparse mode. `TryGetDenseIndex` participates in lookup along the
  prototype chain.
- `TJSArguments` is forced sparse and overrides `GetIndex/PutIndex`;
  `TraceChildren` traces dense elements, `Destroy` frees the list.
- VM `opGetPropDyn`/`opPutPropDyn` use numeric `GetIndex/PutIndex`
  without `PropertyKey`/string property map.
- Effect: `array` +28%, `property` +17%; check —
  `tests/cases/dense_array.js`, full Test262 8087/8087 + 15269/15269.
- PLAN stage 1 (2026-12-23): dense fast paths for `push/pop/shift/unshift`
  (O(1) push/pop, shift with holes/length preserved); see §24.10.6.

### 15.52. Superinstructions (pilot implemented)

- The format remains 5 bytes: 1 byte opcode + int32 operand; a side-table for
  multiple operands is not introduced yet.
- First fused opcodes: `opPreIncName`/`opPreDecName`/`opPostIncName`/
  `opPostDecName` and `opBitAndConst`/`opBitOrConst`.
- `CompileUpdate` for an identifier without dynamic scope emits a single update-opcode
  instead of the chain `load_name/pos/dup/inc/store_name/pop`.
- `CompileBinary` for `&`/`|` with a numeric literal right operand
  uses the const-opcode without `load_const`.
- ToNumber/ToInt32 semantics, strict/global binding errors and `arguments`
  are preserved; with `with`/direct eval the old reference path remains.
- The opcode profiler shows which pairs are actually hot; new
  opcodes are added only after measurement.
- Effect: `loop` +18%, `property` +11%, `array` +12%; over baseline `loop`
  8.25×, `array` 10.04×. Check — `tests/cases/superinstructions.js`,
  full Test262 8087/8087 + 15269/15269.
- PLAN stage 4 (2026-12-23): property/call superinstructions
  `opGetThisProp`/`opGetSlotProp`/`opGetSlotPropDyn` with IC; lightweight
  `TJSRegExpResult` and tombstones+MRU — §24.10.6.

### 15.53. Frame slots for locals/params (implemented)

- Enabled only for functions with simple unique parameters and without
  nested functions/classes, `with`/direct eval, `arguments`, try/catch,
  for-in, lexical declarations and destructuring.
- `TJSFunctionProto.UseLocalSlots`, `SlotNames`, `SlotNameIds`;
  `TJSFrame.Slots` contains params (in parameter order), then hoisted var.
- `opLoadSlot`/`opStoreSlot` and fused `opPre/PostInc/DecSlot`; a nil slot
  means `undefined`.
- For a slot function `CallFunction` does not create a local `TJSEnv`; `Env`
  points to the outer environment. GC traces frame slots.
- When the debugger is enabled, the compiler conservatively disables slots so that
  `DebugLocal*`/`DebugEvaluate` continue to work through env.
- Fused slot-opcodes: `load_slot2` (two slot-indices in int32),
  `store_slot_pop`, `store_slot_const_pop`, `store_slot_completion`,
  `add_slot`, `add_slot2`, `bit_and/or_const_slot`.
- Effect: `bindings` +141% from env-slots and another +32% from fused slot,
  `call` +40%/+5%, `loop` +29%; application `18.8→27.1` ticks/s. Check —
  `tests/cases/local_slots.js`, `superinstructions.js`, full Test262
  8087/8087 + 15269/15269.

### 15.54. Memory limit (implemented)

- `TJSHeap` keeps an approximate `MemoryUsed`/`PeakMemory` and accepts
  `MemoryLimit` (0 = no limit). `TJSEngine` exports these properties and
  `EJSMemoryLimitExceeded`.
- Values/strings, env, bindings, `TJSPropertyMap` properties and
  Array dense slots are accounted. Bytecode, host memory and RTL overhead are not included.
- `NoteMemory` is called when registering values/env, changing properties,
  bindings and dense arrays; when the limit is exceeded an exception is thrown before
  adding the next portion. The exception is not an `EJSThrow` and is not
  caught by JS `catch`.
- Counters are per-engine; after the exception the host can reset the limit, call
  `CollectGarbage` and continue. Check — `tests/memory_test.lpr`.
- The cost of always-on accounting is a few percent on allocation-heavy
  benchmarks; this is a deliberate trade-off to protect the host process.

### 15.55. ES2015–ES2017 without major refactoring (M59–M61, implemented)

This milestone closes practical ES6 gaps that do not require changes to the
execution model (VM/compiler) and introduce no global state. M59 (syntax and
library statics), M60 (`Map`/`Set`/weak collections) and M61
(`Promise`/`queueMicrotask`) are implemented. Generators were added later in
ASY-1 (§15.60) and `async/await` in ASY-2 (§15.61). At that time `Proxy`,
`String.prototype.normalize`, and typed arrays remained separate large
milestones; modules are implemented in §15.64; Unicode RegExp
(practical scope) is covered by §15.59. Their backlog — dependencies, affected modules and
acceptance criteria — is in `docs/FUTURE_ES_FEATURES.md`.

**M59. Syntax and static/prototype methods (package A).**

- Lexer: binary/octal literals `0b…`/`0o…` (`jslexer.pas`, `ScanNumber`),
  modeled after `0x`; strict checks are unchanged.
- `Number`: `isFinite`, `isNaN`, `isInteger`, `isSafeInteger`, `parseInt`,
  `parseFloat`, `MAX_SAFE_INTEGER`, `MIN_SAFE_INTEGER` (`EPSILON` already existed).
- `Math`: `trunc`, `sign`, `cbrt`, `clz32`, `fround`, `imul`, `hypot`,
  `expm1`, `log1p`, `log2`, `log10`, `acosh`, `asinh`, `atanh`, `cosh`,
  `sinh`, `tanh`; the existing `TMathOp`/`MathCallback` is used.
- `String`: `includes`, `startsWith`, `endsWith`, `repeat`, `codePointAt`,
  static `String.raw`, `padStart`/`padEnd`; `TStringOp`/`StringCallback`.
- `Array`: static `from`/`of`; prototype `find`, `findIndex`, `fill`,
  `copyWithin`, `entries`, `keys`, `values`, `includes`. `TJSArrayIterator`
  gained an iteration kind; `from` uses the shared iterator protocol via
  public `TJSVM` wrappers.
- `Object`: `is`, `assign`, `setPrototypeOf`, `getOwnPropertySymbols`,
  `values`, `entries`, `getOwnPropertyDescriptors`. Symbol identity uses a
  per-heap reverse lookup `internal key -> TJSValue`; `getOwnPropertyNames`
  already filters `@@symbol:`.
- `Symbol`: `for`, `keyFor`, `description`, `Symbol.prototype.toString/valueOf`,
  well-known symbols (`iterator` already existed): `toPrimitive`, `toStringTag`,
  `hasInstance`, `match`, `replace`, `search`, `split`, `species`,
  `isConcatSpreadable`, `unscopables`. `Symbol.for` uses a per-heap `TList`
  registry that is a GC root.
- `Reflect`: `get`, `set`, `has`, `ownKeys`, `deleteProperty`, `defineProperty`,
  `getOwnPropertyDescriptor`, `getPrototypeOf`, `setPrototypeOf`,
  `isExtensible`, `preventExtensions`, `apply`, `construct`, implemented on top
  of existing object operations; `construct` uses
  `TJSVM.ConstructScriptFunction`.
- RegExp: `y` (`sticky`) and `flags`/`sticky`; `exec` in sticky mode starts
  exactly at `lastIndex` without scanning. Full `u` mode is outside the milestone.
- Well-known symbol integration: `Symbol.toPrimitive` in
  `TJSObject.DefaultValue`, `Symbol.toStringTag` in `Object.prototype.toString`,
  `Symbol.hasInstance` in `opInstanceOf`.
- ES2016/2017 without major refactoring: `**`/`**=` (lexer, parser, new `opPow`,
  VM), `Array.prototype.includes`, `Object.values`/`Object.entries`/
  `Object.getOwnPropertyDescriptors`, `String.prototype.padStart`/`padEnd`.

**M60. `Map`/`Set`/`WeakMap`/`WeakSet`.**

- New internal unit `jscollections.pas`; `Map`/`Set` are native
  `TJSObject` descendants with a `TList` entry list, `SameValueZero`, `size`,
  `forEach` and iterators on top of `Symbol.iterator`.
- `WeakMap`/`WeakSet` use a real ephemeron fixpoint in the mark phase: a
  WeakMap value is marked only when its key is live; chains/cycles are
  supported, and unmarked object/symbol keys are pruned after mark.
- Iterators and entries are ordinary GC-traced objects; there is no global state.

**M61. `Promise` and `queueMicrotask`.**

- `TJSHeap` owns a microtask queue (`TJSJob`/`TJSJobList`); queued values are
  GC roots. `TJSEngine` drains it at the end of `Evaluate`/`ExecuteFile` and
  after `ProcessDeferred` callbacks.
- New internal unit `jspromise.pas`: constructor, `then`, `catch`,
  `Promise.resolve/reject/all/race`, pending/fulfilled/rejected states,
  reactions via microtasks, thenable assimilation. `queueMicrotask` enqueues
  into the same queue.
- Unhandled-rejection diagnostics are minimal (last error in `LastError`);
  no background threads and no VM model changes.

**Implemented and covered by tests.**

- `tests/cases/es6_builtins_1.js`, `es6_builtins_2.js`: `0b/0o`, `**`/`**=`,
  Number/Math/String/Array/Object/Reflect/Symbol statics, well-known symbols,
  RegExp `y`, ES2016/2017 methods.
- `tests/cases/collections_es6.js`: `Map`/`Set`/`WeakMap`/`WeakSet`, iterators,
  SameValueZero, `size`/`forEach`, `Symbol.toStringTag`.
- `tests/cases/promise_es6.js`: `then/catch`, constructor, `all/race`, chains,
  `queueMicrotask`, recovery after a throw.
- `tests/cases/es6_robustness.js`: IteratorClose on adder errors in
  `Map`/`Set` and `constructor.resolve` errors in `Promise.all/race`, plus
  cyclic-prototype rejection.
- `tests/cases/es6_coverage.js`: combined ES2015–ES2017 checks for
  Symbol/Math/Reflect/Map.clear/weak constructors/Array.from close,
  forEach mutation, Object.entries with a deleting getter, ownKeys order,
  `y` RegExp and Promise thenable/reject.
- `tests/cases/es6_number_math.js`: all Number statics and Math
  trunc/sign/cbrt/clz32/fround/imul/hypot/expm1/log1p/log2/log10/acosh/
  asinh/atanh/cosh/sinh/tanh, including NaN/Infinity/±0.
- `tests/cases/es6_string_es2015.js`: includes/startsWith/endsWith with
  positions, repeat 0/errors, codePointAt surrogate/negative,
  padStart/padEnd and String.raw (tagged/array-like/error).
- `tests/cases/es6_array_es2015.js`: includes NaN/fromIndex, find/findIndex
  with thisArg/holes, fill/copyWithin negative indices, from
  array-like/iterator/map/thisArg, of, keys/values/entries and extracted next.
- `tests/cases/es6_object_symbol_reflect.js`: Object is/assign/symbols/
  values/entries/descriptors/setPrototypeOf (primitive/cycle), Symbol
  description/toString/valueOf/keyFor/well-known and all Reflect methods.
- `tests/cases/es6_collections_extra.js`: Map/Set constructors, clear,
  order, SameValueZero, forEach/iterators, WeakMap/WeakSet constructors,
  primitive-key errors and toStringTag.
- `tests/cases/es6_promise_extra.js`: thenable/getter/executor throw,
  self-cycle, all/race reject/non-iterable, then pass-through and microtask
  ordering.
- `tests/cases/es6_syntax_regexp.js`: 0b/0o, `\u{...}`, identifier
  `\u0061`, `**`/`**=`, RegExp `y`/flags/sticky/exec and syntax errors.
- `tests/gc_test.lpr`: weak pruning — WeakMap keys and WeakSet values are
  freed after external references are dropped.

**Limitations.**

- Symbol values are collected by GC; identity is preserved through symbolic
  property-map keys, `getOwnPropertySymbols`/`Reflect.ownKeys`, and weak
  collections. `Symbol.for` remains a per-heap GC root.
- Promise/`queueMicrotask` microtasks run at engine idle boundaries: at the end
  of `Evaluate`/`ExecuteFile` and after `ProcessDeferred` callbacks. Timers are
  still pumped by the host; the CLI/REPL do not pump them.
- `Promise` supports thenable/internal-promise assimilation; unhandled
  rejections are reported through `OnUnhandledRejection`/the counter after the
  microtask drain, while `LastError` is only the synchronous boundary.
- `Symbol.toPrimitive` receives `string`/`number`/`default` hints;
  `Symbol.hasInstance` and `Symbol.toStringTag` are honored by built-in paths.
- `Symbol.match/replace/search/split/matchAll` are dispatched by the
  corresponding String methods; `Symbol.isConcatSpreadable` is honored by
  `Array.prototype.concat`, and `Symbol.unscopables` by `with`/object
  environments. `Symbol.species` routes Array/Promise/RegExp within the OBJ-4
  scope (§15.68).
- `String.prototype.normalize` is not included; Unicode RegExp (practical
  scope) is covered by §15.59.

**Robustness after the ES2015 Test262 run (2026-12-18).**

- `Map`/`Set`/`WeakMap`/`WeakSet` constructors call the prototype `set`/`add`;
  on an abrupt adder completion they close the iterator via
  `TJSVM.IteratorCloseValue` and re-raise the original error. Without this an
  infinite iterable with an overridden adder spun until OOM.
- `Promise.all`/`race` invoke `constructor.resolve` and `then` (including
  overrides), and close the iterator plus reject the result promise on error
  instead of looping forever on `next`.
- `TJSObject.SetPrototype` validates the chain and rejects cycles; otherwise any
  lookup of a missing property (including uncaught-error printing) hung.
- Collection `forEach` tolerates entry deletion/addition by the callback;
  `Object.values/entries/getOwnPropertyDescriptors` snapshot keys and re-check
  the descriptor, so a getter may delete a not-yet-read property safely.
- `Array.from` computes array-like length via ES2015 ToLength and rejects
  `> 2^32-1` with RangeError before a multi-billion iteration loop.

**Conformance run and fixes (2026-12-18).**

- Curated ES2015–ES2026 supported-subset Test262 is green: 7306/7306 files, 14419/14419
  runs; the ES5.1 slice stays 8087/8087.
- Iterators now have real `%ArrayIteratorPrototype%`,
  `%StringIteratorPrototype%`, `%MapIteratorPrototype%`,
  `%SetIteratorPrototype%` with `next`, `@@iterator`, `Symbol.toStringTag`;
  `next` validates internal slots through `this`.
- `Map`/`Set`/`WeakMap`/`WeakSet`: prototype `Symbol.toStringTag`, Set
  `keys === values`, `@@iterator` is the same function object as
  `entries`/`values`; weak `get/has/delete` return `undefined`/`false` for
  non-objects; the adder validates weak keys; forEach is correct under
  delete/re-add.
- Promise: `NewPromiseCapability`, `constructor.resolve`, species-constructor
  in `then`, capability resolve/reject, correct built-in names/lengths,
  `catch` via `Invoke(this, "then")`, rejection for a throwing `then` getter,
  `all/race` without spurious IteratorClose.
- Parser/compiler/VM: `get()`/`set()` as ordinary method names, computed
  accessors in object literals; hoisted function declarations capture
  top-level/block `let/const`; `super()` returns the parent object (including
  built-in Promise); template substitution uses abstract ToString (string
  hint) and throws TypeError for Symbol.
- RegExp: `source/global/ignoreCase/multiline/sticky` are prototype accessors;
  only `lastIndex` is own; `flags` reads properties via Get/ToBoolean;
  `sticky` distinguishes RegExp.prototype from foreign objects.
- Math/exponentiation/Array: IEEE `±0/±Infinity/NaN`, JS-compatible `**`/
  `Math.pow`, ToLength/ArrayCreate, generic Array methods on primitives,
  fill/copyWithin with undefined end and holes, Array.from/of with a custom
  constructor and IteratorClose.
- Symbol: `Object(Symbol)` wrapper, `description/toString/valueOf`,
  `Symbol.prototype[@@toPrimitive]`, `isConstructor`, ToString(Symbol) throws
  TypeError in string contexts.

**Rules.** All new collections are `TList` descendants; no generics or dynamic
arrays. New well-known symbols/registries are fields of `TJSHeap` and
`TJSEngine`, with no global mutable state.

### 15.56. ES2019–ES2021 syntax pack and optional chaining (implemented)

First Roadmap package (levels 0/1): `??`, `||=`, `&&=`, `??=`, numeric
separators, optional catch binding, hashbang and optional chaining. Only the
lexer/parser/AST/compiler change; the VM execution model is unchanged.

- **`??`** is parsed at the `ShortCircuitExpression` level above `||`/`&&`.
  Mixing `??` with `||`/`&&` without parentheses is a `SyntaxError` (checked
  via `TJSNode.Parenthesized`). Lowering uses existing opcodes:
  `left; dup; load_null; eq; jump_if_false; pop; right`. `left == null`
  matches only `null`/`undefined` and triggers no user conversions.
- **Logical assignment** (`||=`, `&&=`, `??=`) reuses the compound-assignment
  path: the LHS reference is evaluated once, then short-circuits on
  truthiness/nullishness, and only then evaluates the RHS and stores. All LHS
  forms are supported: identifier (slot/name/dynamic ref), member, computed
  member, private `#x`, `super.x`/`super[x]`.
- **Numeric separators**: `_` is allowed only between digits in
  decimal/hex/binary/octal integers, fractions and exponents. `0_1`, `01_0`,
  `1__0`, `1_`, `1._0`, `0x_1` are rejected. Values and legacy-octal detection
  use cleaned text without `_`.
- **Optional catch binding** (`catch {}`): the parser allows a missing
  binding; the compiler does not create an empty catch environment and pops
  the exception value at handler entry.
- **Hashbang** (`#!...`) is skipped only at source position 0; BOM/whitespace
  before `#!` is not allowed (matching Node).
- **Optional chaining** uses `TJSMemberExpression.Optional` and
  `TJSCallExpression.Optional`. `JSHasOptionalChain` follows only an
  unparenthesized `ObjectExpr`/`Callee` spine, so `(a?.b).c` breaks the chain.
  The compiler uses a chain context with shared end patches and
  value/callee/delete modes. Parentheses create an isolated chain context;
  `(a?.b)()` throws `TypeError` on nullish while `a?.b()` does not.
  `super?.x`, `new a?.b()`, tagged templates on an optional chain, and
  optional-chain assignment/update targets (`a?.b = c`, `a?.b++`) are
  rejected.
- **Tests**: `es2019_2021_syntax.js`, `optional_chaining.js`, `hashbang.js`;
  negative forms are checked via `eval`/`SyntaxError`.

### 15.57. ES2019–ES2026 library batch (implemented)

Second Roadmap §11 package: core ES2019–ES2026 library methods without a major
core refactor.

- `globalThis`.
- Array: `at`, `findLast`, `findLastIndex`, `flat`, `flatMap`, `toSorted`,
  `toReversed`, `toSpliced`, `with`. New methods use ToLength and the generic
  array-like path; `flat`/`flatMap` follow iterator/hole semantics, while
  non-mutating copies preserve holes. `slice` clamps the result length to 0
  when negative bounds cross (no `RangeError`).
- Object: `fromEntries`, `hasOwn`, `groupBy` (null-prototype result).
  `Map.groupBy` returns a real `Map` of grouped arrays.
- String: `at` (UTF-16 code unit, `undefined` out of range), `trimStart`,
  `trimEnd`, `replaceAll` (a RegExp requires `g`),
  `matchAll` (RegExp String Iterator, a regexp clone with copied `lastIndex`),
  `isWellFormed`, `toWellFormed`. `split` with RegExp follows empty-subject/
  empty-match/capture rules (an empty subject with a match yields `[]`,
  otherwise `[""]`).
- Symbol: well-known `Symbol.matchAll`.
- Iterator: global `Iterator`, `Iterator.from` (GetIteratorFlattenable with
  primitive String handling, fallback to the object as iterator, returning the
  iterator itself when it is an instance of `Iterator`, otherwise a
  `%WrapForValidIteratorPrototype%` object with `[[Iterated]]`), a shared
  `%IteratorPrototype%` for Array/String/Map/Set/RegExp String iterators, and
  helper methods `map`, `filter`, `take`, `drop`, `flatMap`, `reduce`,
  `toArray`, `forEach`, `some`, `every`, `find`.
- RegExp: `RegExp.escape` (conservative syntax/control-character escaping).
- Error: constructor `cause`, `Error.isError`, `AggregateError` with `errors`.
- Math: `f16round` (binary16 round-to-nearest-even) and `sumPrecise`
  (compensated summation with overflow rescaling).
- Promise: `finally`, `allSettled`, `any` (with `AggregateError`),
  `withResolvers`, `try`.
- Set: `union`, `intersection`, `difference`, `symmetricDifference`,
  `isSubsetOf`, `isSupersetOf`, `isDisjointFrom`; Set-like objects with
  `size`/`has`/`keys` are supported.
- JSON: U+2028/U+2029 string literals and well-formed `stringify`
  (lone surrogates are escaped as `\uXXXX`).
- **Test**: `es2019_2026_library.js`, `es2024_promise_error_math_edges.js`,
  `es2020_replace_matchall_edges.js`, `es2025_iterator_set_edges.js`.
- **Deferred to the next package:** `Float16Array`, `using`/`await using`,
  `Atomics`/`SharedArrayBuffer`.
- **Limitations:** `Math.sumPrecise` uses compensated floating-point
  summation, not exact rational arithmetic; `Promise.finally` uses an internal
  Promise to await a thenable `onFinally` result, so exotic species scenarios
  may differ; `String.matchAll` calls a custom `@@matchAll`; for a RegExp
  without an override it builds a clone with a copied `lastIndex` and the
  built-in RegExp String Iterator, without the full species path.

### 15.58. RegExp: dotAll, named groups and hasIndices (implemented)

First slice of Wave 1 RegExp conformance.

- `s` flag (`dotAll`): `.` matches line terminators;
  `RegExp.prototype.dotAll` and literal/constructor flag parsing added.
- Named groups `(?<name>...)`: names are stored per capture number;
  duplicates are allowed in alternatives (see §15.59); `exec`/`match`
  results get a `groups`
  (null-prototype object), and `groups === undefined` without named groups.
- `d` flag (`hasIndices`): `RegExp.prototype.hasIndices`, an `indices` array
  of `[start,end]` per capture, and `indices.groups` for named groups.
- Lookbehind `(?<=...)`/`(?<!...)`: checks a match ending at the current
  position; captures inside a positive lookbehind are preserved.
- `dotAll`/`hasIndices` getters return `undefined` for non-RegExp objects (like
  the existing `global`/`sticky` getters), preserving `RegExp.prototype.flags`.
- **Test**: `es2019_2026_library.js`.
- Further Unicode/RegExp features are covered in §15.59.

### 15.59. Unicode RegExp: u/v, property escapes, modifiers and Symbol dispatch

- **`u` mode:** atoms and classes use code points; literal astral characters,
  `\u{...}` and `\uD800\uDC00` pairs are combined; `.` and quantifiers consume
  a code point; `lastIndex`/captures stay in code units.
- **`\p{...}`/`\P{...}`:** General_Category (including aggregates `L`, `N`, …),
  Script, Script_Extensions and code-point binary properties; also `Any`,
  `Assigned`, `ASCII`. Names/values use exact UCD aliases (no loose matching).
  Data is Unicode 15.1, generated into `src/jsunicode.pas` by
  `scripts/gen_unicode_regex.py`.
- **`v` mode:** class `&&` (intersection) and `--` (difference), nested classes
  and `\q{...}` alternatives. `\q{...}` is an ordinary ClassSetOperand: set
  operations over it are valid, a negated class with a multi-character/empty
  `\q` string is an early error (`MayContainStrings`), while a single code point
  is allowed; raw `ClassSetSyntaxCharacter` and reserved double punctuators
  (`~~`, `@@`, `!!`, ... except the `&&`/`--` operators) are SyntaxErrors, and
  `\q` without `{` in `u/v` is a SyntaxError. Matching chooses the longest
  string by code point count. In `v+i` the `\P`/`[^\p]` complement is unified
  as the complement of the case-fold closure; in `u+i` the raw-complement `\P`
  with canonicalize matching is preserved.
- **Duplicate named groups:** duplicate names are allowed only in disjoint
  alternatives; static validation runs in all modes. `groups` receives the
  first matched group, and `\k<name>` selects the matched group for duplicates.
- **Named backrefs and replacements:** `\k<name>` and `$<name>` use named
  capture groups; forward references to a group declared later are resolved;
  an invalid/unknown name in `u` mode is a SyntaxError. The pre-scan
  `CollectNamedGroupNames` admits only syntactically valid names; the string
  replace fallback uses the unified `GetSubstitutionValue` (old
  `ExpandReplacement` removed).
- **Flags:** `u` and `v` are mutually exclusive; `uv`/`vu` are SyntaxErrors.
- **Inline modifiers:** `(?ims-ims:...)` with scoped flags on a non-capturing
  group.
- **Symbol dispatch:** `String.prototype.match/search/replace/split/matchAll`
  call custom `Symbol.match/search/replace/split/matchAll` methods;
  `Array.prototype.concat` honors `Symbol.isConcatSpreadable`, and `with`
  honors `Symbol.unscopables` (including the Array.prototype set).
- **`String.fromCodePoint`** added for the Test262 harness.
- **Test:** `regexp_unicode.js`, `regexp_unicode_edges.js`,
  `regexp_wave3_named_groups.js`, `regexp_v_strings.js`, `regexp_r1_stress.js`,
  `regexp_nonbmp_fold_stress.js`.
- **Limitations:** Unicode 15.1 data (some Test262 generated tests target newer
  versions); emoji string properties (`RGI_Emoji`, `Basic_Emoji`, …) need an
  absent UCD package and remain accepted debt; simple case folding for `i` is
  implemented, including non-BMP (literals, classes, property escapes,
  lookaround/backrefs and v-mode string classes); lazy quantifiers in
  lookbehind need a backward matcher; heavy generated property tests remain
  outside the curated run.

### 15.60. Generators `function*`/`yield`/`yield*` (ASY-1, implemented)

- **Syntax/early errors:** generator declarations/expressions and
  object/class/static generator methods; `yield`/`yield*` ASI rules (`yield`
  plus newline ends the expression, `yield*` without newline); `yield` is
  rejected in parameters, as a generator-expression name, and with `"use
  strict"`/duplicate BoundNames in non-simple parameter lists. `yield` remains
  a valid generator declaration name in sloppy mode.
- **VM:** `RunFrameCore` is a resumable instruction loop. On suspend the `FStack`
  segment is copied to `TJSFrame.SuspendedStack`, the frame leaves `FFrames`,
  and absolute `TryDepths`/`Base` are shifted on resume. `TJSGenerator` owns the
  suspended frame; `TJSFrame.Trace` covers `this`, `new.target`, `arguments`,
  slots, environments, completion, delegated iterator and the generator object.
- **Semantics:** `next/return/throw`, `finally` (including `yield` inside
  finally), `for-of` iterator closing, `yield*` with cached `next`,
  `return`/`throw` forwarding, `IteratorClose`, done completion, and returning
  the iterator-result object without prematurely reading `value`.
- **Intrinsics/prototypes:** `%GeneratorPrototype%`, `%GeneratorFunction%`,
  `%GeneratorFunction.prototype%`, generator function `prototype`, the
  `generator function -> GeneratorFunction.prototype -> Function.prototype`
  chain, `Symbol.iterator`, `Symbol.toStringTag`, restricted
  `caller`/`arguments`, and dynamic `GeneratorFunction`.
- **Parameters:** parameters/defaults/hoisting run at generator call time; the
  body starts on the first `next()`; the first `next()` argument is ignored.
  `return()`/`throw()` before start do not execute the body or finally.
- **Debugger:** the generator frame is re-added to `FFrames` on resume;
  breakpoints/step-over inside the body and locals inspection work; covered by
  `debug_test`.
- **Tests:** `tests/cases/generator_es6.js`, `gc_test` (suspended frame
  survival), `debug_test` (pause/step after resume).
- **Test262:** the curated slice now includes generator paths and
  `GeneratorFunction`/`GeneratorPrototype`, including generated `dstr` cases;
  the current full slice is 7306/7306 files, 14419/14419 runs. Separate
  parameter/body environments, name inference, named function expression
  binding, early `super` errors, and strict async for-await dstr were closed
  in Waves 1–4.

### 15.61. Async functions/`await` (ASY-2, implemented)

- **Syntax:** async function declarations/expressions, object/class/static
  async methods, async arrows (`async x =>`, `async (x) =>`), contextual
  `async`/`await`, `await` rejected in parameters, escaped `async` is not a
  modifier, and `async function*` — async generators.
- **VM:** an async call creates the result Promise and starts the body
  synchronously until the first `opAwait`; `await` suspends the frame into
  `TJSAsyncContext`, subscribes to a Promise through `TJSAsyncHost`, and
  fulfilled/rejected resume runs as a microtask. A rejected `await` injects an
  exception at the await point, so ordinary `try/catch/finally` works.
- **Promise:** `TJSPromiseSupport` implements `TJSAsyncHost`; await reactions
  do not depend on user species. A body/parameter error rejects the result
  Promise instead of throwing synchronously.
- **Intrinsics:** `%AsyncFunction%`, `%AsyncFunction.prototype%`
  (`Symbol.toStringTag`, restricted caller/arguments through
  `Function.prototype`); async functions are not constructors and have no own
  `prototype`.
- **GC/debugger:** `TJSAsyncContext`/frame/Promise are traced; a breakpoint
  after await and locals inspection are covered by `debug_test`; suspended
  frame survival is covered by `gc_test`.
- **Tests:** `async_await.js`; the Test262 slice includes async functions,
  async arrows/methods and `AsyncFunction` (7306/7306 files, 14419/14419 runs).
  Async generators are §15.63; top-level await is §15.64/§24.9.

### 15.62. Async iteration (`for await...of`, `Symbol.asyncIterator`)

- **Syntax:** `for await (... of ...)` inside async functions and at module top level;
  `for await` with `in`/ordinary `for` is a SyntaxError.
- **Iterator protocol:** `Symbol.asyncIterator`; if absent, a sync iterable is
  wrapped in an Async-from-Sync iterator that awaits each result `value`.
  `GetAsyncIterator` validates callable methods and iterator objects.
- **VM/compiler:** hidden iterator variable, `await next()` via `opAwait`;
  break/return perform `await iterator.return()`. Active async loops are
  closed.
- **Tests:** `tests/cases/async_iteration.js` (sync/async iterables,
  generators, strings, arguments, promise values, break/close); the Test262
  slice includes `for-await-of`/`Symbol.asyncIterator` (7306/7306 files,
  14419/14419 runs).
- Async generators (`async function*`, async `yield`/`yield*`) are
  implemented in §15.63.

### 15.63. Async generators (`async function*`, async `yield`/`yield*`)

- **Syntax:** async generator declarations/expressions, object/class/static
  async generator methods; `yield` and `await` in the same body; `yield*`
  delegates sync/async iterables with await on each step.
- **Object/VM:** `TJSAsyncGenerator` owns the frame, the current method Promise
  and await-Promise; `next/return/throw` return Promises. The frame can suspend
  on yield (to the caller) and await (to a Promise reaction).
- **Semantics:** `return()` through finally with yield/await, `throw()` at the
  yield point, completion awaits the returned value, and next/return/throw
  requests are queued while executing.
- **Intrinsics:** `%AsyncIteratorPrototype%`, `%AsyncGeneratorPrototype%`,
  `%AsyncGeneratorFunctionPrototype%`, `%AsyncGeneratorFunction%`,
  `Symbol.asyncIterator`, `Symbol.toStringTag`; functions are not
  constructors and their `.prototype` inherits `%AsyncGeneratorPrototype%`.
- **Tests:** `async_generator.js`; the Test262 slice includes async generator
  paths (7306/7306 files, 14419/14419 runs); GC/debugger via `gc_test`/
  `debug_test`.

### 15.64. ES2015 modules: MOD-1 + MOD-2 + MOD-3 (implemented)

- **Grammar.** The parser accepts a module goal (`TJSProgram.IsModule`) and
  enables strict mode by default. It supports `import`/`export`: side-effect
  imports, default/named/namespace imports, local export declarations,
  `export {x as y}`, `export ... from`, `export * from`, and `export default`
  (expression, named/anonymous function, or class). `import()`/`import.meta`
  are implemented in MOD-4 (§15.65); top-level `await` is implemented
  (ASY-4, §24.9). Import/export are allowed
  only at the top level of the module goal.
- **AST.** New `nkImportDeclaration`, `nkExportNamed`, `nkExportDefault`, and
  `nkExportAll` nodes plus import/export specifiers. Anonymous default
  declarations use the synthetic local name `*default*`; named ones keep their
  name.
- **Module record.** New `jsmodules.pas`: a per-engine cache keyed by resolved
  specifier, holding the source, `TJSFunctionProto`, module environment,
  namespace, imports/exports, status (`jmsLoaded/jmsInstantiating/
  jmsResolving/jmsEvaluating/jmsEvaluated/jmsErrored`), and requested modules.
  Module records are GC roots via
  `MarkExtraRoots`; the record's refcount keeps the prototype alive.
- **Environment and live bindings.** The module environment is a declarative
  env whose outer is the global env; top-level `var` does not become a global
  property and module `this` is `undefined`. All top-level bindings are created
  during instantiation: `var` = `undefined`, functions are initialized
  immediately (`TJSFunctionProto.ModuleFunctionInits` metadata), and
  `let/const/class` stay in TDZ. An imported local binding is an immutable
  alias to the exporter binding (`TJSBinding.AliasBinding/AliasEnv`), so reads
  observe the current value and writes throw `TypeError`.
- **Linking and cycles.** After loading the graph, all module environments and
  bindings are created, then imports/exports are resolved with cycle guards.
  `ResolveExport`/`GetExportedNames` handle `export *`, conflicting exports, and
  missing names; cyclic dependencies follow module evaluation order
  (dependencies before the dependent module).
- **Namespace.** `TJSModuleNamespace` is a null-prototype object with
  `Symbol.toStringTag = "Module"` and non-configurable enumerable properties
  whose values are read from live bindings on access. Writes/redefinitions of
  namespace properties are rejected.
- **Public API.** `TJSEngine.EvaluateModule(ASource, ASpecifier)` returns a
  completion Promise fulfilled with the root namespace (ASY-4). Imports are
  loaded through the host `OnModuleResolve`/`OnModuleLoad` callbacks (no
  global state, no engine dependency on the filesystem); the host owns
  path/policy. Re-evaluating the same specifier returns the same cached
  Promise.
- **Errors.** Parse/load/link errors are synchronous `EJSSyntaxError`/
  `EJSCompileError`/`EJSThrow`; a missing module/export or a live-binding
  violation is `EJSThrow` with `TypeError`/`SyntaxError`. Execution errors and
  a rejected top-level await arrive as completion-Promise rejection;
  `LastError` describes only the synchronous boundary.
- **Implementation/tests.** `jsmodules.pas` (`TJSModuleRecord`,
  `TJSModuleManager`, `TJSModuleNamespace`, `TJSModuleHost`), module branches
  in lexer/parser/compiler, `ModuleFunctionInits`, block-function hoisting for
  the module goal, and alias bindings in `jscore`/`jsvm`. Host API —
  `EvaluateModule`/`OnModuleResolve`/`OnModuleLoad`. `tests/modules_test.lpr`
  covers default/named/namespace imports, `export *`, live bindings, cycles,
  specifier resolution, module namespace/descriptors, block functions, cache,
  top-level await (resolved/rejected/gated/cycle/GC),
  `this`/top-level var, and import-write rejection. The full `run_tests.sh` is
  green; ES5.1 Test262 8087/8087 (15269/15269), supported subset 7306/7306
  (14419/14419). Dynamic `import()`/`import.meta` are implemented in §15.65, import
  attributes/JSON modules are in §15.66; top-level await is in §24.9.

### 15.65. Dynamic `import()` and `import.meta` (MOD-4, implemented)

- **Syntax.** `import(expr)` is an expression available in script and module
  goals; `import.meta` is allowed only in module goal and inside functions of
  that module. `new import(...)`/`new import.meta` are rejected by the parser.
  The optional second options argument is implemented in MOD-5 (§15.66).
- **AST/compiler.** Added `TJSImportExpression`/`TJSImportMetaExpression`
  (`nkImportExpression`/`nkImportMeta`), compiled to `opImport`/`opImportMeta`.
  `TJSFunctionProto.ModuleSpecifier` stores the referrer and is inherited by
  nested functions, class field initializers, and static blocks.
- **Runtime.** `TJSModuleManager` installs the VM `OnDynamicImport`/
  `OnImportMeta` hooks. Dynamic import returns a Promise immediately and runs
  loading/evaluation in a microtask (`TJSImportJob`), so the current
  script/module finishes its synchronous part before the imported module.
  It reuses the same per-engine cache/graph
  (`Resolve` → `Load`/`CreateRecord` → `PrepareAll` → `StartEvaluation`),
  reuses the completion Promise/namespace, and converts resolve/load/link/
  parse/eval errors into a rejected Promise instead of a synchronous throw.
  Budget/memory/lifetime errors are not converted.
- **`import.meta`.** One null-prototype extensible object per module record,
  stable across accesses, inside functions, class fields, and static blocks;
  kept as a GC root. The host
  populates it through the new `OnModuleImportMeta` (`TJSModuleHost.
  PopulateImportMeta`), called once; by default the object is empty.
- **Tests.** `tests/modules_test.lpr` covers dynamic import from script and
  module, referrer, namespace reuse, `await import()`, missing/load/link/eval
  rejection, microtask evaluation order, `import.meta` identity/prototype/
  host population, class fields/static blocks, script-goal rejection, and GC
  between load and settle. The full `run_tests.sh` is green.

### 15.66. Import attributes and JSON modules (MOD-5, implemented)

- **Syntax.** Static `import`/`export ... from` accept
  `with { type: "json" }`; dynamic import accepts options:
  `import(specifier, { with: { type: "json" } })`. Only `type: "json"` is
  supported; an unknown static key/type is an early `SyntaxError`, while a
  dynamic option error rejects with `TypeError`.
- **AST/parser.** `TJSImportDeclaration.ModuleType` and
  `TJSExportDeclaration.ModuleType` hold the validated type; dynamic
  `TJSImportExpression.Options` is compiled as the second `opImport` operand.
  `ParseImportAttributes` parses `with`, string values, and rejects
  `assert`/unknown attributes.
- **Module record.** Requests/cache include `ModuleType`: JS and JSON with one
  specifier are distinct records. A JSON record (`json`) has no
  `TJSFunctionProto`: its only binding `*default*` is initialized with the
  parsed value, `default` is exported into the namespace, and evaluation
  completes with a fulfilled Promise without running a VM frame.
- **Host.** `TJSModuleHost.ParseJSON` bridges to the JSON parser; the engine
  implements it through `FJson.ParseJSON`, so `jsmodules` does not depend on
  `jsjson`. JSON parse errors are `SyntaxError`; repeated imports reuse the
  same namespace/Promise.
- **Tests.** `tests/modules_test.lpr` covers static/default/namespace/
  re-export JSON, dynamic options, invalid JSON, unknown type/attribute,
  cached namespace. The full `run_tests.sh` is green.

### 15.67. Symbols (non-registered) as WeakMap/WeakSet keys (OBJ-5, implemented)

- WeakMap/WeakSet accept object and non-registered symbol keys; `Symbol.for`
  and other primitives throw `TypeError` for `set`/`add`, while
  `get`/`has`/`delete` return `undefined`/`false`. This matches ES2023 `symbols-as-weakmap-keys`.
- A symbol lives in the ordinary entry list; identity comes from its internal
  key (`StringValue`), so two `Symbol("x")` values do not match.
- Object and non-registered symbol keys are untraced by GC and pruned after
  the mark phase; symbol values are collected with identity preserved through
  symbolic property-map keys, so `Symbol.for` remains a GC root while ordinary
  symbols do not.
- Tests: `tests/cases/es6_collections_extra.js` (set/get/has/delete, ctor,
  distinct symbols) and `tests/gc_test.lpr` (symbol entries survive GC).

### 15.68. Symbol.species routing (OBJ-4, implemented)

- `Array`, `Promise`, and `RegExp` have their own `@@species` getter returning
  `this` (`Array[Symbol.species] === Array`, etc.).
- `ArraySpeciesCreate` is used by `map/filter/slice/concat/splice/flat/
  flatMap`: for a real Array it reads `constructor[@@species]`; `null` means
  the standard Array, a non-constructor is `TypeError`, and the constructor
  result must be an object. A generic array-like creates an ordinary Array.
- The species result is filled with CreateDataProperty; length assignment uses
  throw semantics. Failure to create an index/length is `TypeError`.
- The Array-subclass prototype is also fixed: `new SubArray()` uses
  `NewTarget.prototype`, so `instanceof` and species work correctly.
- Promise `then` uses the species capability; the RegExp getter is available
  for compatibility (its split/exec do not create derived RegExps).
- Test: `tests/cases/species_es6.js` (Array/Promise/RegExp identity,
  Array subclass, custom/null/invalid species, Promise subclass).

### 15.69. Unhandled rejection and microtask order (ASY-6, implemented)

- `TJSPromiseObject.UnhandledQueued` marks a rejected Promise without reactions.
  `TJSPromiseSupport.FUnhandled` is a per-engine root list; adding any reaction
  (`then`/`catch`/await/adoption) calls `MarkHandled` and removes the entry.
- After the microtask queue drains, `DrainMicrotasks` calls
  `CheckUnhandledRejections`: each Promise is reported once, the reason is
  passed synchronously to `TJSEngine.OnUnhandledRejection`, and
  `UnhandledRejectionCount` is incremented. The reason is valid only during
  the callback; use `Protect` to retain it.
- Promise/`queueMicrotask` jobs stay FIFO; nested reactions append to the queue.
  Async body rejection now clears `TJSVM.ExceptionActive`, so drain/checkpoint
  is not skipped.
- Test `tests/unhandled_test.lpr`: direct/derived/async rejection,
  synchronous/microtask/late handling, counter/event, and FIFO order of
  Promise/queueMicrotask.

### 15.70. Async iterator helpers (LIB-19, implemented)

- The global `AsyncIterator` and `%AsyncIteratorPrototype%` now expose
  `map/filter/take/drop/flatMap` and the consumers
  `toArray/forEach/some/every/find/reduce`; `AsyncIterator.from` accepts
  async/sync iterables and wraps a sync iterator through Async-from-Sync.
- A helper object keeps source/callback/inner/counter; `next()` and `return()`
  return Promises. Callback/iterator errors reject the Promise and callback
  values are awaited. `take()` calls source `return()` when exhausted so an
  async generator is closed.
- Step/consumer states are traced `TJSObject`s; the loop uses
  `TJSAsyncHost.AsyncResolveValue/AsyncThen` with no background threads.
  `flatMap` accepts sync/async iterable results.
- Test `tests/cases/async_iterator_helpers.js`: map/filter/take/drop/flatMap,
  all consumers, async callback, async generator, `take` close, and callback
  rejection.

### 15.71. Explicit resource management: `using`/`await using` (HOST-5/HOST-6, implemented)

- The parser accepts `using x = expr;` and `await using x = expr;` in
  statement lists/blocks, script, and module top level, as well as
  `for (using ...)`/`for (await using ...)`; `await using` is allowed in async
  functions and at module top level. Multiple declarators are supported;
  destructuring in `using` is forbidden by grammar and raises an early
  `SyntaxError`.
- `for (using x = init; ...)` keeps the binding for the whole loop scope and
  disposes at the end of the statement, including subsequent initializer
  errors;   `for (using x of ...)`/`for (await using x of ...)` uses a fresh
  binding per iteration and disposes at the end of each iteration.
  `DisposableStack`/`AsyncDisposableStack` are implemented (`use`/`adopt`/
  `defer`/`dispose`/`move`/`disposeAsync`, `Symbol.dispose`/
  `Symbol.asyncDispose`, `SuppressedError`).
- The compiler lowers `using` into nested try/finally blocks in reverse order.
  The initializer is kept in a hidden binding of the current scope; the normal
  binding is `dkConst`-like and visible in the rest of the block.
  `return`/`break`/`continue`/throw run the finalizer.
- The sync finalizer calls `Symbol.dispose`; `await using` prefers
  `Symbol.asyncDispose`, then `Symbol.dispose`, and awaits the result.
  Null/undefined is a no-op; a non-object is TypeError; a missing dispose
  method is allowed.
- Dispose errors combine with the body/previous-dispose error through the new
  `SuppressedError(error, suppressed, message?)`; `Symbol.dispose`/
  `Symbol.asyncDispose` were added.
- Tests: `using_es2026.js`, `using_async_es2026.js`, and `modules_test`
  (top-level module using/await using). The full `run_tests.sh` is green.

### 15.72. Proper tail calls in strict mode (ASY-5, implemented)

- The compiler recognizes a direct `return call(...)` / `return obj.m(...)`
  in strict functions without spread/optional/super/direct eval and outside
  an active try-finally/iterator-exit, and emits `opTailCall`.
- The VM invokes it through `CreateScriptFrame` with the same `Base` and reuses
  the current frame: `RunFrameCore` finishes the old frame and `RunFrame`
  continues the new one without growing `FFrames`. Native/bound/generator/
  async/class-constructor targets use the ordinary call and their result
  becomes the frame result.
- `this`, arguments, closures, `arguments`/strict this, and callee/args
  evaluation are preserved. `try/finally` and `for-of`/`for-await` cleanup
  still run; PTC is not applied through them.
- Limitation: PTC is recognized for a direct CallExpression in return, not for
  a call inside a conditional/logical expression.
- Test: `tests/cases/proper_tail_calls.js` (100k recursion, mutual,
  member/closure/native call, finally cleanup).

### 15.73. BigInt: primitive and base arithmetic (BIN-4, implemented)

- New `TJSValueKind.jvkBigInt`; the value is stored as a canonical signed
  decimal string in `TJSValue.StringValue`. This deliberately avoids dynamic
  limb arrays: the project rules forbid `array of ...`, and string algorithms
  need no new collections.
- `jsbigint.pas` implements normalization, comparison, `+ - * / % **`, bitwise
  `& | ^ ~ << >>` via two's complement, `asIntN/asUintN`, `StringToBigInt`
  parsing (decimal and `0x/0o/0b`, sign only for decimal), and
  `toString(radix)`. Division is long division; multiplication/addition are
  schoolbook; width/shift are capped by `JSBigIntMaxWidth` to bound memory.
- The lexer accepts the `n` suffix for integer literals (hex/bin/oct/dec,
  numeric separators) and rejects fractional/exponent/legacy-octal forms; for
  very large radix literals `NumberValue` saturates so scanning cannot raise
  an FPU overflow. The parser stores BigInt literals as `lkBigInt`; the
  compiler puts the primitive into the constant pool.
- VM: `ToNumeric` distinguishes Number/BigInt; mixing them in arithmetic is a
  `TypeError`; `+` keeps string concatenation; unary `+`, `>>>`, and JSON
  serialization are rejected; relational/equality comparison of BigInt with
  Number/String preserves precision; `typeof` yields `bigint`; increment and
  decrement preserve the type.
- Stdlib: `BigInt()` (without `new`), `BigInt.prototype.toString/valueOf/
  toLocaleString`, `BigInt.asIntN/asUintN`, the `TJSBigIntObject` wrapper,
  `Object(1n)` and `[object BigInt]`, Map/Set/SameValueZero, Number(BigInt),
  and JSON TypeError. `BigInt64Array/BigUint64Array` remain in `BIN-1`.
- Public host API: `TJSEngine.NewBigInt(const AValue: UnicodeString)`.
- Tests: `tests/cases/bigint_es6.js/.expected`; the ES2015–ES2026 Test262
  slice now includes `built-ins/BigInt` and `language/literals/bigint`
  (at BIN-4 completion — 2528/2528; current typed-array slice — §15.74).


### 15.74. ArrayBuffer, DataView, and typed arrays (BIN-1, implemented)

- `TJSArrayBuffer` owns a `PByte` buffer and accounts for it in `MemoryLimit`;
  `TJSDataView`/`TJSTypedArray` are view objects that trace the buffer and
  validate offset/length. Typed arrays read/write little-endian; DataView uses
  an explicit `littleEndian` argument.
- Implemented `ArrayBuffer` (`byteLength`, `slice`, `isView`,
  `Symbol.species`), `DataView` (all Int/Uint/Float/BigInt get/set with
  endianness), and 11 constructors `Int8Array`…`BigUint64Array` plus the
  `%TypedArray%` intrinsic, shared prototype, `BYTES_PER_ELEMENT`, `from`/`of`,
  indexed access and core methods (set/subarray/slice/map/filter/reduce,
  find/index/join/sort/fill/copyWithin/at, iterator, toReversed/toSorted/with).
- Constructors support length, typed array, ArrayBuffer+offset+length,
  iterable and array-like sources; BigInt views use `ToBigInt`, Number views
  use `ToNumber`/`ToUint8Clamp`; species routing honors
  `constructor[Symbol.species]`.
- `Float16Array`/base64-hex, resizable/transferable/detached semantics and
  integer-indexed exotic `DefineOwnProperty/[[Set]]` are implemented and
  included. Fixed-length `SharedArrayBuffer`/Atomics are implemented in §15.79;
  excluded.
- Test: `tests/cases/typedarray_es6.js/.expected`; the Test262 slice now
  includes ArrayBuffer/DataView/TypedArray; the current full supported slice is
  7306/7306 files.


### 15.75. `BIN-6`/`BIN-5`/`BIN-2`: base64/hex, Float16, and resizable buffers

- `Uint8Array` gained `fromBase64`/`toBase64`, `fromHex`/`toHex`, and
  `setFromBase64`/`setFromHex`, including the base64url alphabet. They use the
  same backing store and honor receiver length/offset.
- `Float16Array` and `DataView.getFloat16/setFloat16` use binary16
  round-to-nearest-even; `Math.f16round` was implemented earlier.
- `ArrayBuffer` supports `maxByteLength`, `resizable`, `detached`, `resize`,
  `transfer`, and `transferToFixedLength`. Auto-length typed-array/DataView
  views follow the buffer; after detach their length/access becomes empty, and
  DataView throws TypeError.
- The curated slice includes resizable/detached/transfer, Base64/Hex, and
  fixed-length and growable SharedArrayBuffer/Atomics; immutable ArrayBuffer
  are excluded. Core scenarios are also covered by
  `tests/cases/typedarray_es2026.js` and `sharedarraybuffer_atomics.js`.


### 15.76. Proxy and revocable (OBJ-1/OBJ-2, fully implemented)

- `jsproxy.pas` adds `TJSProxy` and `TJSProxyFunction`; object/function proxies
  keep target/handler in `TJSProxyState`, which invokes traps through `TJSVM`.
  Ordinary objects keep their fast path.
- Implemented `get`, `set`, `has`, `deleteProperty`, `ownKeys`,
  `getOwnPropertyDescriptor`, `defineProperty`, `getPrototypeOf`,
  `setPrototypeOf`, `isExtensible`, `preventExtensions`, `apply`, `construct`;
  `Proxy.revocable` returns `{proxy, revoke}`, and all operations throw
  `TypeError` after revocation.
- Object/Reflect operations use virtual `IsExtensible`/`PreventExtensions`/
  prototype methods, so Proxy integrates without separate stdlib branches.
- W3-0: full `built-ins/Proxy` (nested target, invariants, observable/order)
  is green; core traps/revocable/apply/construct are covered by
  `tests/cases/proxy_es6.js`.

### 15.77. WeakRef and FinalizationRegistry (HOST-4, implemented)

- `TJSWeakRefObject` stores `[[Target]]` **without tracing it**. After the mark
  phase `PruneWeakEntries` clears the target when it was not marked; `deref`
  returns the live target or `undefined`. The returned target enters the
  per-heap `FKeptValues` set (KeepDuringJob) and survives until the current
  idle boundary. The WeakRef object itself, its prototype, and ordinary
  properties are traced like any other object.
- `TJSFinalizationRegistryObject` holds a strong cleanup callback and a cell
  list `{Target, HeldValue, UnregisterToken}`. The target and unregister token
  are not traced; `HeldValue` is traced while the cell is alive. `register`
  validates `CanBeHeldWeakly`, rejects `SameValue(target, heldValue)`, and
  validates the token; `unregister` removes every cell with the same token.
- `TJSHeap` gains a post-sweep `TJSFinalizationJob` queue (callback +
  `HeldValue`). A live registry moves cells with dead targets into the queue;
  queued values are GC roots. The queue never runs inside `CollectGarbage`:
  the engine drains it at an idle boundary (`DrainMicrotasks`, explicit
  `TJSEngine.CollectGarbage`) with no background threads or global state.
- A cleanup callback error does not break the queue: it is stored in
  `LastError` and remaining jobs continue. `EJSBudgetExceeded` is propagated.
- `WeakRef`/`FinalizationRegistry` are per-heap intrinsics; the constructor
  callback uses `newTarget.prototype` with a fallback to the intrinsic
  prototype and `TJSHeap.CanBeHeldWeakly`. Symbol targets participate in GC;
  `deref`/cleanup clear after strong references are lost while symbol identity
  is preserved.
- Tests: `tests/cases/weakref_finalization_es2021.js`, `tests/gc_test.lpr`
  (target collection, cleanup callback, and unregister), plus Test262
  `built-ins/WeakRef`/`built-ins/FinalizationRegistry` in the supported slice.

### 15.78. Worker runtime and event loop (F12, implemented host subset)

- The new `jsworker.pas` provides `TJSWorker` and `TJSWorkerManager`. Each
  worker is a separate `TJSEngine` on its own `TThread`; heaps never overlap.
  There is no global state: the critical section/`TEvent` belong to the worker.
- Worker JS exposes `postMessage(value[, transfer])`, `onmessage`, `close`, and
  `self` (an alias of the global object). The host sends through
  `TJSWorker.PostMessage` and receives through `OnMessage` after
  `TJSWorker.Poll`/`TJSWorkerManager.Poll` on the main thread. The callback gets
  a value already cloned into the calling engine's heap.
- The worker thread runs the script and then a host-driven event loop: it
  consumes inbox messages, invokes `onmessage({data})`, and advances
  `ProcessDeferred`/microtasks with a short event wait. Nested workers and
  `importScripts` are outside this subset.
- `TJSCloneGraph` implements structured clone between heaps: primitives,
  BigInt, strings/booleans/null/undefined, plain objects, Array, Map, Set,
  Date, RegExp, Error, ArrayBuffer, DataView, and typed arrays, including
  cycles and shared ArrayBuffer nodes. Functions, Symbol, WeakMap/WeakSet,
  WeakRef/FinalizationRegistry, Promise, and Proxy are rejected with
  `DataCloneError`. Only enumerable string-key properties are copied; the
  prototype is not preserved. ArrayBuffer transfer copies bytes and detaches
  the source after successful serialization; duplicate/detached buffers raise
  `DataCloneError`.
- `TJSWorkerManager` is a per-host worker list: `Add`, `StartAll`, `Poll`,
  `TerminateAll`, `WaitForAll`. Completion/script errors arrive as outbox
  events; the host must call `Poll` periodically. Budgets
  (`StepLimit`/`TimeLimitMs`/`MemoryLimit`) are configured before `Start`.
- Limitation: the worker event loop does not replace the host loop; timers use
  the same `ProcessDeferred`, and there is no background global scheduler.
  Test: `tests/workers_test.lpr`.

### 15.79. SharedArrayBuffer and Atomics (BIN-3/C1/C2)

- `TJSSharedBufferData` is a refcounted byte backing store with a
  `TCriticalSection` and waiter list. `TJSArrayBuffer.CreateShared` creates a
  wrapper sharing the store between heaps; the GC destructor decrements the
  refcount and the last reference frees memory. `SharedArrayBuffer` supports
  the constructor, `byteLength`, `maxByteLength`, `growable`, `grow`, and
  `slice` through `constructor[Symbol.species]`. Growable SAB keeps
  `MaxByteLength`/`Growable`, grows the store under its lock, and zeroes new
  bytes; auto-length typed arrays/DataView track `ByteLength`.
- Structured clone (`jsworker.pas`) transfers a SAB as a shared-data
  reference rather than copying bytes. Transfer lists reject SAB with
  `DataCloneError`.
- `Atomics` (`jsatomics.pas`) implements `load/store/add/sub/and/or/xor/
  exchange/compareExchange/isLockFree/notify/wait/waitAsync` for integer
  typed arrays. Operations on one store are serialized by its lock;
  `Atomics.wait` is allowed only when `AtomicsWaitAllowed` is set (the worker
  runtime enables it automatically).
- `Atomics.waitAsync` creates a Promise and waiter without a background global
  scheduler: `TJSAtomicsSupport.PumpAsync` runs from `DrainMicrotasks`, checks
  notification/deadline, and settles the Promise; queued values are GC roots.
- Tests: `tests/cases/sharedarraybuffer_atomics.js`, `tests/cases/sab_c1.js`,
  `tests/cases/sab_c2.js`, `tests/workers_test.lpr` (SAB sharing,
  `Atomics.wait`, manager), and Test262 `built-ins/Atomics` +
  fixed-length/growable `built-ins/SharedArrayBuffer` in the C1/C2 slice.
  Immutable ArrayBuffer is not included.

### 15.80. String.prototype.normalize (HOST-3, implemented)

- `src/jsunidata.pas` contains generated Unicode 15.0.0 tables: canonical and
  compatibility decompositions, combining classes, and canonical composition
  pairs; Hangul is handled algorithmically. Generator:
  `scripts/gen_unicode_normalize.py`.
- `JSUnicodeNormalize` works on code points read from UTF-16 (lone surrogates
  are preserved), recursively expands decompositions, performs canonical
  reordering, and (for NFC/NFKC) composition with blocking rules.
- `String.prototype.normalize` accepts NFC/NFD/NFKC/NFKD, defaults to NFC;
  an invalid form is `RangeError`, a Symbol form/this is `TypeError`.
- `tests/cases/normalize_es6.js` and Test262
  `built-ins/String/prototype/normalize` are in the curated slice. The data is
  Unicode 15.0.0; regenerating for 15.1 requires new tables.

### 15.81. Intl (HOST-1: practical subset + extended stub API)

- `src/jsintl.pas` provides `Intl.getCanonicalLocales`, `Intl.NumberFormat`,
  `Intl.DateTimeFormat`, `Intl.Collator`, and `Intl.PluralRules`, plus an
  extended stub-compatible API: `Intl.Locale`, `Intl.RelativeTimeFormat`,
  `Intl.ListFormat`, `Intl.DisplayNames`, `Intl.Segmenter` (with `Segments`/
  `containing`), `Intl.DurationFormat` (staging), `Intl.supportedValuesOf`,
  `Intl.__corvusStub`, `PluralRules.selectRange`, and `NumberFormat`/
  `DateTimeFormat` extensions (details below).
- Supported locales are `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`; `root` and
  canonicalization of `en`/`ru`/`de`/`fr`/`tr`/`be` map to the selected forms.
  Data is embedded in `src/jsintldata.pas` (CLDR 44/Unicode 15.1, generator
  `scripts/gen_intl_data.py`).
- NumberFormat: decimal/percent/currency, grouping, minimum integer/fraction
  digits, `currencyDisplay` (symbol/code/narrowSymbol/name; `name` provides
  one/few/many/other for the seven currencies using visible fraction digits
  and the locale's plural metadata, with an en-US currency-code fallback),
  `signDisplay` (auto/always/never/exceptZero), `numberingSystem`
  (latn/arab/arabext/deva/beng/thai/fullwide),
  `format`/`formatToParts`/`resolvedOptions`.
- DateTimeFormat: year/month/day/hour/minute/second, `timeZone: "UTC"` or
  local (no IANA database), `calendar` (gregory/iso8601; Gregorian format),
  `hour12`, `hourCycle` (h11/h12/h23/h24),
  `format`/`formatToParts`/`resolvedOptions`.
- Collator: sensitivity base/accent/variant, `numeric` (natural number order),
  `usage` sort/search, `caseFirst` false/upper/lower, `collation` (stored in
  resolvedOptions). Built-in locales without metadata use root/en fallback
  comparison; JSON/programmatic locales can supply the `CollationOrder`
  alphabet and `CollationCaseFirst`/`CollationNumeric` defaults, used when the
  JS option is omitted. PluralRules: cardinal categories en/de/fr/ru/tr,
  ordinal en-US, plus CLDR-like rules from JSON/programmatic parameters
  (operands `n/i/v/w/f/t/c/e`, `in`/`within`/`not in`/`not within`); visible
  fraction digits affect the category; without rules — en-US cardinal fallback;
  min/max digits are stored in resolvedOptions;
  select/selectRange/resolvedOptions.
- Programmatic locale parameters: `TJSEngine.RegisterIntlLocale` +
  `TJSIntlLocaleParams`/`DefaultIntlLocaleParams` (separators, percent/currency
  placement, date/time, `HourCycle`, `NumberingSystem`, `Calendar`, symbols
  for seven currencies, `PluralCardinal`/`PluralOrdinal`, `CollationOrder`/
  `CollationCaseFirst`/`CollationNumeric`); `TJSEngine.IntlDefaultLocale`
  selects the per-engine default/fallback exact→language→default→en-US.
  `LoadIntlLocale`/`RegisterIntlLocaleJSON` load UTF-8 JSON (`percentBefore`,
  `numberingSystem`, `calendar`, `hourCycle`, `plural` with cardinal/ordinal
  categories, `collation` as a string or an `order`/`caseFirst`/`numeric`
  object, and the `collationOrder` alias); an invalid plural condition raises
  `RangeError` and the locale is not registered.
- Full CLDR, the IANA timezone database, and full locale-sensitive collation
  are **not on the plan**: the data set is fixed; extensions use programmatic
  parameters/JSON (including practical plural/collation metadata; decision
  2026-12-22).
- Bound `format`/`compare` functions are traced TJSFunction descendants, so
  the owner never dangles after GC.
- Tests: `tests/cases/intl_es6.js`, `intl_c4b.js`, `intl_tr.js`, `intl_be.js`,
  `intl_options.js`, `tests/intl_file_test.lpr`,
  `tests/intl_programmatic_test.lpr`, `tests/intl_w6_test.lpr`. C4a policy and
  C4b implementation are closed (§24.10.1d); W6 extended JSON/programmatic
  plural/collation metadata and `currencyDisplay:"name"`.

#### Intl API — stub implementation (2026-12-27)

An extended `Intl` API is implemented in stub-compatible mode: programs run
without errors, with practical data/formatting (not full CLDR).

- Constructors: `Intl.NumberFormat`, `Intl.DateTimeFormat`, `Intl.Collator`,
  `Intl.PluralRules`, `Intl.Locale`, `Intl.RelativeTimeFormat`,
  `Intl.ListFormat`, `Intl.DisplayNames`, `Intl.Segmenter`,
  `Intl.DurationFormat` (staging, TC39 Stage 3).
- `Intl.supportedValuesOf(kind)` (calendar/collation/currency/numberingSystem/
  timeZone/unit) and `Intl.__corvusStub = true` — a non-standard property only
  on the `Intl` object (not on prototypes).
- The supported locale set is **not expanded**: six built-in locales
  (`en-US`, `ru-RU`, `de-DE`, `fr-FR`, `tr-TR`, `be-BY`) on CLDR 44/Unicode
  15.1. Unsupported locales format via en-US (new formatters/DurationFormat/
  RelativeTimeFormat/ListFormat/Segmenter use en-US data).
- `resolvedOptions().locale` preserves ResolveLocale: exact → by-language →
  default.
- `Intl.DisplayNames`: English language/region/currency/script names from
  `jsintldata`; unknown codes are returned as-is (fallback code).
- `Intl.Segmenter`: basic segmentation (grapheme — simplified TR29 with
  surrogate/combining/ZWJ/regional indicators; word — whitespace/punctuation;
  sentence — `.`/`!`/`?`), not full Unicode segmentation.
- `Intl.DurationFormat` — staging; en-US long/short/narrow/digital.
- `Intl.Locale.maximize()`/`minimize()` return `self` (no likely-subtags table);
  `toString()` is the canonicalized tag including options/Unicode extensions.
- `RelativeTimeFormat`/`ListFormat`/`DisplayNames`/`DurationFormat`:
  `format`/`formatToParts`/`of`/`resolvedOptions`; `Segmenter.segment` →
  iterable `Segments` with `[Symbol.iterator]` and `containing(index)`.
- `NumberFormat`: added `notation` (standard/scientific/engineering/compact),
  `compactDisplay`, `unit`/`unitDisplay`, `currencySign`
  (standard/accounting), `minimumSignificantDigits`/`maximumSignificantDigits`,
  `formatRange`/`formatRangeToParts`.
- `DateTimeFormat`: `dateStyle`/`timeStyle` (full/long/medium/short),
  `fractionalSecondDigits` (0–3), `weekday`/`era` (narrow/short/long),
  `year: "2-digit"`, `formatRange`/`formatRangeToParts`.
- `PluralRules.selectRange(start,end)` — separate callback; equal values use
  `select(start)`, otherwise the stub category `'other'`.
- Intl tests were **not** removed from `feature-not-implemented`: `intl402`
  stays outside the curated slice (normal-mode `run_full.py` after rep53
  excludes 3 421 files / 6 842 expected runs of `intl402`; total normal-mode
  scan without `--include-all` — 9 644 non-fixture files / 19 074 runs: 9 236
  feature-not-implemented, 399 host-required, 9 harness-limitation; plus
  294 fixtures). There are no local `tests/` cases for the new Intl classes
  (`Locale`/`RelativeTimeFormat`/`ListFormat`/`DisplayNames`/`Segmenter`/
  `DurationFormat`); they are covered only by their presence in
  `src/jsintl.pas` and manual checks.


### 15.82. UI example: editor and debugger (`ui/`)

- `ui/CorvusJSui.lpi` is a Lazarus/LCL project embedding `TJSEngine`.
  `OtherUnitFiles` contains `../src`; LCL and SynEdit packages are required.
- Features: JavaScript editor with highlighting, open/save, Run, Debug,
  Continue, Step Into/Over/Out, Stop, line breakpoints (persistent per full
  file/document path, with watch-expression history in `ui-state.txt` under the
  user config directory), Call Stack, Locals, Watch (DebugEvaluate in the
  selected frame), Output for `print(...)`/`console.*`/errors, and a Status Bar
  with pause reason and `source:line`. The Watch tab is visible only while
  paused and disappears after Continue/Stop.
- `Debug` arms a pending pause before `Evaluate`, so it stops at entry and
  Step buttons become active immediately. Breakpoints are editor lines copied
  to the engine via `SetBreakpoint`.
- Highlighting: breakpoint lines use a light-red background, the current
  debugger line uses light yellow; implemented via
  `SynEdit.OnSpecialLineMarkup`.
- Design: one `TJSEngine` per form; `print` is a native callback writing to
  Output. `OnDebugPause` is synchronous, so the example pumps
  `Application.ProcessMessages` until the user picks a command; Stop calls
  `RequestCancel` + `DebugContinue`. This is a simplified single-threaded
  host; a production variant should run execution in a worker.
- Build: Linux — `lazbuild --build-mode=Linux ui/CorvusJSui.lpi`; Windows
  x86_64 — `lazbuild --build-mode=Win32 ui/CorvusJSui.lpi` (verified, PE32+
  GUI). See `ui/README.md`.
- Limitations: no gutter marks, DAP/remote debugger, background execution,
  run history/recent files, or full project model; only per-file breakpoints
  and watch-expression history are persisted; `Debug` always starts paused at
  entry.

### 15.83. Host thread wrapper `TJSEngineRunner`

- Decision (2026-12-22, fixed before code): do not put a background thread
  inside `TJSEngine`. The public engine stays a single synchronous class with
  no threads of its own; GUI hosts use a separate host wrapper following the
  `TJSWorker`/`TJSWorkerManager` pattern (`src/jsworker.pas`). The wrapper is
  a thread-ownership adapter, not a second engine; simple execution in the
  caller's main thread remains unchanged.
- Implementation (`src/jsenginerunner.pas`, 2026-12-22): a private `TJSEngine`
  runs on a `TJSRunnerThread`; command inbox (`TJSRunnerCommand`,
  `TJSRunnerDebugCommand`), event outbox (`TJSRunnerEvent`),
  `TCriticalSection` + `TEvent`. The idle loop pumps `ProcessDeferred` on the
  engine thread and wakes for the nearest deferred deadline; `Shutdown`
  requests cancel, wakes pause/debug commands, and waits for the thread.
- Value boundary: **`TJSValue` never crosses the thread boundary**. Result
  `TJSRunnerResultKind = (rrText, rrClone, rrBoth)`: `rrText` fills `Text`
  (`ToString`) and `Json` (`StringifyJSON`); `rrClone` is a neutral
  `TJSStructuredClone` graph (`src/jsworker.pas`), owned by the event, and the
  receiver calls `TakeClone`/`Instantiate(AHeap)` at most once; `rrBoth`
  provides both forms. The same applies to `PostDebugEvaluate` and the
  `EJSThrow` value. For namespace objects whose `ToString` fails, `Text` falls
  back to JSON/`<unprintable>` and a successful result is not turned into an
  error.
- Notifications: `Poll(AMaxEvents)` drains the outbox on the owner thread and
  invokes `OnEvent`/`OnOutput` synchronously; when `OnEvent` is assigned, new
  events are also delivered through `TThread.Queue` (to the main thread or to
  `AOwnerThread` passed to `Start(AOwnerThread)`). There is one outbox, so
  each event is delivered exactly once via `Poll` or the queue. `OnOutput`
  receives `print` text; when it is not assigned, output goes through
  `OnEvent`. `OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta` run on the
  engine thread.
- Commands: `Start(AOwnerThread = nil)`, `Shutdown`, `PostEvaluate`,
  `PostExecuteFile`, `PostEvaluateModule`, `PostDebugEvaluate`,
  `PostDebugCommand`, `Cancel`, `Pause`, `Poll`. `Post*` calls are accepted
  only in `jrsStarting`/`jrsRunning`; `DebugEnabled` must be set before
  `Start`. `StepLimit`/`TimeLimitMs`/`MemoryLimit`/`RegExpStackLimit`/
  `RegExpStepLimit`/`GCThreshold`/`AutoGC` are applied when the engine is
  created (before `Start`). `Cancel` sets an atomic flag; the VM raises
  `EJSBudgetExceeded` and the wrapper resets the flag after the command.
- Pause flow: `Pause` requires `DebugEnabled=True` and sets the atomic
  `jsdebug` flag → the VM calls `OnDebugPause` at a safe point → the wrapper
  publishes `jrekPause` with a position/frame/locals snapshot
  (`TJSRunnerFrame`/`TJSRunnerVariable`, without `TJSValue`) and waits for
  `PostDebugCommand` on a `TEvent` → `Continue`/steps/`RunToLine`/breakpoints/
  `DebugEvaluate`/`SetVariable` unblock the engine thread. `PostDebugEvaluate`
  produces `jrekDebugResult`.
- Errors: `jrekError` carries `ErrorKind` (`Throw`, `SyntaxError`,
  `CompileError`, `BudgetExceeded`, `Cancelled`, `MemoryLimit`, `CloneError`,
  `DeferredError`, `ThreadError`, `Exception`), `Text`, `ErrorLine`,
  `ErrorColumn`; with `rrClone`/`rrBoth` an `EJSThrow` value also fills
  `Clone`. Deferred-loop errors are published as `jrekError` and do not kill
  the runner thread.
- Modules: `PostEvaluateModule(ASource, ASpecifier, ...)` calls
  `EvaluateModule`, attaches `then` callbacks to the module Promise, and
  pumps `ProcessDeferred` until it settles (including top-level await); the
  namespace result is delivered as `rrText`/`rrClone`/`rrBoth`.
- Limits: no synchronous `Evaluate` on the wrapper (it would block the
  caller), no raw `TJSValue` exported, no DAP/source maps, no merging with
  `TJSWorker`; interruption only at VM safe points, never inside long native
  calls without VM re-entry.
- Tests: `tests/threaded_runner_test.lpr` — `Poll` and `OnEvent`, all three
  `TJSRunnerResultKind` (including clone with cycles/ArrayBuffer and
  materialization in a second engine), `OnOutput`, cancelling `while(true)`,
  pause+step+breakpoint, timers/`ProcessDeferred`, `EJSThrow`/
  `EJSBudgetExceeded`, modules/top-level await, `PostExecuteFile`, `Shutdown`,
  isolation of two runners, and no duplicates with simultaneous
  `Poll`+`OnEvent`. Public API description and example:
  `docs/USER_API_MANUAL.en.md` §8.5.

### 15.84. Host tooling: console, profiler, source maps, heap snapshot (W6)

- `jstooling.pas`: a per-engine global `console` (`log/info/warn/error/debug`)
  whose methods forward arguments to the instance's global `print` (including
  a host override) and always return `undefined`; without `print` it uses the
  same UTF-8 format (space-joined arguments plus a newline). No global state.
- `jsengine.pas`: the runtime profiler (`StartProfiler`/`StopProfiler`/
  `ResetProfiler`, `ProfilerInstructionCount`, `ProfilerOpcodeCount`/`Name`,
  `ProfilerSamples`, `ProfilerSampleInterval`, `TJSProfileEvent`,
  `ProfilerSnapshotJSON`); `HeapSnapshotJSON` (`corvusjs-heap-snapshot-v1`,
  aggregate counters without pointers, does not trigger GC). Compile-time
  `-dJS_OP_PROFILE` remains a separate mechanism.
- `jssourcemap.pas`: a per-engine Source Map v3 registry (regular and indexed
  `sections`, `names`, `sourcesContent`, `sourceRoot`), 1-based coordinates,
  mapped debugger/error getters (`DebugMapped*`, `LastErrorMapped*`),
  `MapSourceLocation`/`MapSourceLocationEx`, `MapStackString`; external `url`
  sections are rejected with `EArgumentException`, and the engine does not
  synthesize `Error.stack`.
- Tests: `tooling_w6_test`, `profiler_test`, `tooling_console`.

## 16. CLI

```
JScript file.js
JScript -e "code"
JScript --debug file.js # line-oriented CLI debugger
JScript --module file.js # module goal (-m); .mjs also enables module mode
JScript                 # REPL if stdin is interactive or a pipe is supplied
JScript -h | --help
```

- The source is read as UTF-8 and converted to `UnicodeString`.
- The global `print(...)` is a host extension; output is UTF-8 with a newline.
- Exit codes: 0 — success; 1 — JS exception, compilation error, or IO;
  2 — usage error (unknown mode/no code for `-e`).
- Syntax errors are printed with the file name, line, and column; runtime errors
  output the exception value/message.
- Additional arguments after the file name are not used.
- Module mode (`--module`/`-m` or the `.mjs` extension) installs the local
  file loader: it resolves relative/absolute specifiers, `file://` URLs and
  bare packages (`node_modules`, `package.json` `main`/`module`/`index.js`,
  scoped/subpath) from the referrer, supports JSON modules/import attributes,
  and pumps the deferred/microtask queue until the completion Promise settles
  (TLA). Module rejection is printed to stderr and yields a nonzero exit code.

### CLI debugger

- `JScript --debug file.js` (`-d`) enables `DebugEnabled`, pause on entry, and
  `DebugBreakOnException`.
- During a pause, commands are read from stdin: `b line [cond]`, `d id`,
  `c/continue/run`, `s/step`, `n/next`, `o/out`, `r line`, `bt`, `info`,
  `frame n`, `l/locals [frame]`, `list [line]`, `p/log expr`, `watch expr`,
  `unwatch n`, `watches`, `q`.
- On a stop, the reason and source:line:column are printed; prompts `(dbg) `
  only on a TTY. `q`/EOF unwind execution via the internal `EDebugQuit`.

### REPL

- With no arguments, a REPL starts with one `TJSEngine` per session; global
  `var`/functions are preserved between entered fragments.
- In interactive mode, prompts `js> ` and `...> ` are printed; when a pipe is
  supplied, prompts are not printed, so the output is deterministic.
- A completed expression prints its completion value if it is not `undefined`.
- Incomplete input (open brackets, unterminated string/comment/regexp) continues
  on the next line. The incompleteness indicator is determined by a trial parse
  of the accumulated buffer and the position of `EJSSyntaxError` at the end of
  the source.
- Errors do not terminate the REPL; they are printed and the session continues.
- Commands: `.help`, `.exit`, `.quit`, `.clear` (reset the context by creating a
  new engine). An empty line is ignored.
- EOF executes the remaining buffer (if any) and ends the session with code 0.

## 17. Lexer, parser, compiler

- Lexer: UnicodeString, position, line/column; tokens are classes.
- Contextual regex literals: the parser calls `RescanRegExp` at the expression
  position when necessary so that `/` is treated as division or the start of a
  pattern.
- ASI: rules for inserting `;` based on line breaks, `}`, EOF, and grammar
  restrictions.
- Parser: recursive descent with precedence; AST — classes, lists — `TJSNodeList`.
- Compiler `jscompiler.pas` walks the AST and generates `TJSFunctionProto`:
  hoisting prologue, function bodies, jumps, and inline `finally`.
- The AST is freed after compilation; bytecode and prototypes live in the
  engine's arena.

## 18. Testing

- `tests/cases/*.js` + `*.expected`; `tests/run_tests.sh` builds the CLI,
  compares stdout/stderr against the reference outputs, and runs `thread_test`,
  `gc_test`, `host_test`, `deferred_test`, `debug_test`, `budget_test`,
  `events_test`, `protect_test`, `fs_test`, `modules_test`. The ES5.1 Test262 is run separately
  via `tests/test262/run_es5.py` (full run: 8087/8087 files, 15269/15269 runs,
  timeout 40s).
- Covered: literals/operators, functions and closures, loops, objects/arrays,
  `for-in`, `with`, `switch`, `try/catch/finally`, get/set, descriptors,
  freeze/seal, `eval`/`Function`, RegExp and string regex methods, Date (UTC),
  JSON, prototypes/`instanceof`, computed `++/--`, multi-threaded isolation.
- Dev utilities: `tests/lexer_dump.lpr`, `tests/parser_test.lpr`,
  `tests/compile_test.lpr` (built manually via `fpc`, not part of the automatic
  run).
- Date: `tests/cases/dates2.js` covers UTC setters, `getYear`, and the presence
  of locale methods; `dates3.js` — overflow normalization, `dates4.js` — ISO
  offsets/fractions.
- GC tests: threshold and auto-collection, `Protect/Unprotect`, closure
  survival, prototype release, bound functions, deferred collection in a
  callback and during an exception, plus weak target/cleanup/unregister for
  `WeakRef`/`FinalizationRegistry`, SAB/Atomics; additionally `gc_test` is run when building
  with `-dDEBUG_GC`.
- `tests/host_test.lpr` (M12): properties/methods of a Pascal object, extracted
  methods, GC, `DetachObject`, RTTI of published properties.
- `tests/deferred_test.lpr` (M13/M13.4/M17): call queue, timers, cancellation,
  errors, virtual time, GC roots, global
  `setTimeout/setInterval/clear*`, cross-thread `PostCall`/`PostMessage`.
- `arguments.js`: mapped/strict `arguments`, delete/length/callee.
- `es5_extras.js`: `Object.create` with a second argument,
  `defineProperties`, locale methods.
- `es2019_2021_syntax.js`: `??`, `||=`/`&&=`/`??=`, numeric separators,
  optional catch binding, negative forms through `eval`.
- `optional_chaining.js`: member/computed/call/delete, private/super,
  short-circuit, parentheses and forbidden assignment targets.
- `hashbang.js`: `#!` on the first source line.
- `regexp_unicode.js`: `u`/`v`, property escapes, duplicate named groups,
  inline modifiers and Symbol dispatch.
- `regexp_unicode_edges.js`: `u`+`v` rejection, invalid `\p{...}`/`\k`,
  named backreferences, `$<name>`, indices on optional groups and no-match.
- `es2020_replace_matchall_edges.js`: replaceAll callback/`$&`/`$1`/`$<name>`,
  matchAll iterator/index/input/groups/indices/lastIndex.
- `es2024_promise_error_math_edges.js`: Promise.allSettled/any on empty input,
  Error.cause `undefined`, AggregateError iterable, f16round/sumPrecise specials.
- `es2025_iterator_set_edges.js`: Iterator forEach/some/every/find/take/drop,
  Set-like receiver, NaN/-0 and incompatible receiver.
- Generated Test262 `property-escapes`/`unicodeSets` are not part of the
  curated runner: some tests build nearly whole-Unicode strings and check
  millions of code points; simple quantifiers are iterative and complex
  grouped patterns are protected by a per-match RangeError (see §22/§24).
- `es2019_2026_library.js`: `globalThis`, Array/Object/String/RegExp/Error/
  Math/Promise/Set/JSON, `matchAll` and Iterator helpers from ES2019–ES2026.
- `tests/modules_test.lpr`: modules, live bindings, namespaces, cache and
  top-level await (resolved/rejected/gated/cycle/GC).
- `tests/repl_input.txt` + `repl.expected`: a REPL pipe session with a
  multi-line function, completion value, an error, and `.exit`.
- `tests/debug_cli_input.txt` + `debug_cli.expected`: a CLI debugger pipe
  session with breakpoint/`p`/clear/continue (M28).
- `tests/fs_test.lpr` (M16/M23): opt-in `fs.*`, sandbox/absolute/symlink,
  read-only permissions, UTF-8, Disable/re-enable, extracted methods, and async
  callback forms via `ProcessDeferred`.
- `tests/budget_test.lpr`: `StepLimit`/`TimeLimitMs`/`EvalBudget`,
  `RequestCancel`, budgets for deferred/eval/debug.
- `tests/events_test.lpr`: `RegisterEventHandler`/`EmitEvent`, subscribers,
  errors, and the emit budget.
- `tests/protect_test.lpr`: `DebugValueLifetime`, quarantine, and
  `EJSValueLifetimeError`.
- `tests/bench_bindings.lpr`: dev measurement of binding lookup and structures
  (`NameId`/sorted-index/hash); not part of `run_tests.sh`.
- `iterators_es6.js`, `template_es6.js`: `Symbol`/iterator protocol/`for-of`,
  template literals/tagged templates/`strings.raw`.
- `functions.js`: additionally duplicate parameters.
- `define_property.js`: attributes, non-configurable, data/accessor,
  invalid descriptors, and nonextensible (M18).
- `numbers2.js`: fractional radix 2/8/16, binary fractions, subnormal round-trip
  (M19).
- `regex2.js`: negative class escapes, octal/`\B` in a class, and `{2,1}` (M20).
- `regex3.js`: multi-digit backrefs and legacy octal fallback (M21).
- `exotic.js`: `Array.length` and mapped `arguments` in the descriptor path (M22).
- `unicode.js`: Unicode upper/lower, locale forms, regex `/i` (M24).
- `array_length.js`: full ArraySetLength with a non-configurable tail (M25).
- `whitespace.js`: ES5 WhiteSpace in trim/regex and class ignoreCase (M26).
- `special_case.js`: ß/ligatures/ŉ/ǰ and final sigma (M27).
- `regex4.js`: full backtracking alternation/quantifier/captures (M29).
- `eval2.js`: direct/indirect eval via `opCallEval` (M30).
- `array_generic.js`: array-like/arguments/holes and generic Array methods (M31).
- `let_const.js`, `let_loop.js`, `classes.js`, `classes2.js`, `arrows.js`,
  `new_target.js`, `super_computed.js`, `super_set.js`, `class_computed.js`,
  `class_fields.js`, `class_fields_computed.js`, `class_static_block.js`,
  `class_private.js`, `eval3.js`, `locale_number.js`: ES6 lexical bindings,
  per-iteration let, classes/extends/super, arrows, `new.target`, computed super,
  and strict eval (M32–M39).
- `tests/debug_test.lpr` (M14/M57): line/function/conditional/temporary/ignore
  breakpoints, stepping/class/finally, call/return/throw/uncaught, stack,
  locals/this, private get/set, debug eval, exception pause, and the prohibition
  of `Evaluate`/GC during a pause.
- Regression tests are added for every fixed defect.

## 19. Milestones

- [x] M0. Documentation, `compile.sh`, module skeleton, `TJSValue`/objects/arena/environment.
- [x] M1. ES5 lexer.
- [x] M2. AST + ES5.1 parser (strict validation partially).
- [x] M3. Bytecode (`jsopcode.pas`), compiler, disassembler.
- [x] M4. Stack VM, calls, closures, `arguments`, `try/catch/finally`.
- [~] M5. Built-in objects: Object/Function/Array/String/Number/Boolean/Math/Error/JSON.
- [~] M6. RegExp (basic backtracking), string `match/search/replace/split`.
- [x] M7. Date, `eval`, Function constructor; Date setters/locale added later.
- [x] M8. CLI (`file`/`-e`/`-h`), REPL, `TJSEngine` API, tests.
- [x] M9. Header revision of all `src/*.pas` modules:
  `jscore`, `jslexer`, `jsast`, `jsparser`, `jsopcode`, `jscompiler`, `jsvm`,
  `jsdisasm`, `jsbuiltins`, `jsstdlib`, `jsjson`, `jsdate`, `jsregex`,
  `jsengine`, and `JScript.lpr`.
- [x] M10. Revision of comments on functions and key algorithm points
  (VM, compiler, properties/descriptors, RegExp, Unicode, memory).
- [x] M11. Memory management: mark & sweep GC, `Protect/Unprotect`,
  `CollectGarbage`, prototype refcount, traced bound functions,
  constant invariant, VM safe points.
- [x] M12. Documented Pascal object API: wrapper, manual registration of
  methods and properties, `BindPublished` for published properties, `host_test`.
- [x] M13. Deferred call queue: `PostCall`/`PostMessage`,
  `SetTimeout`/`SetInterval`, `ProcessDeferred`, queue GC roots,
  `deferred_test`.
- [x] M14. Debugger: breakpoints, step into/over/out, run-to-line, stack,
  variables/get/set, `DebugEvaluate`, exception pause, `debug_test`.
- [x] M15. ES5 gaps: mapped/strict `arguments`, `Object.create` with a second
  argument, locale methods Array/Number/Boolean/String, tests `arguments`/
  `es5_extras`.
- [x] M16. Opt-in file extension: `Enable/DisableFileSystem`, sandbox-root and
  permissions, synchronous `fs.*`, UTF-8, `fs_test`. Async callback forms
  implemented as M23.
- [x] M17. Global JS timers `setTimeout/setInterval/clearTimeout/
  clearInterval` on top of M13, tests `deferred_test`.
- [x] M18. Full `DefineOwnProperty` for JS descriptors: validation,
  attribute preservation, non-configurable and data/accessor transitions,
  `define_property.js`. Exotic Array/arguments — a separate task.
- [x] M19. Precision of `Number::toString`: fractional radix 2–36 and shortest
  subnormal representation, `numbers2.js`.
- [x] M20. RegExp: negative class escapes, `\B`/octal in a class,
  `{m,n}` validation, `regex2.js`.
- [x] M21. RegExp: multi-digit backrefs and legacy octal fallback, `regex3.js`.
- [x] M22. Exotic `Array.length`/mapped `arguments` in `DefineOwnProperty`,
  `exotic.js`.
- [x] M23. Async fs callback forms on top of the deferred queue, `fs_test`.
- [x] M24. Unicode case mapping, locale methods, and regex `/i`, `unicode.js`.
- [x] M25. Full ArraySetLength with a non-configurable tail, `array_length.js`.
- [x] M26. ES5 WhiteSpace in trim/regex and class ignoreCase, `whitespace.js`.
- [x] M27. Unicode special casing (`ß`/ligatures/final sigma), `special_case.js`.
- [x] M28. CLI debugger `--debug`, pipe test.
- [x] M29. Full RegExp backtracking via continuations, `regex4.js`.
- [x] M30. Direct/indirect eval (`opCallEval`/`IsEval`), `eval2.js`.
- [x] M31. Generic Array methods/array-like and holes, `array_generic.js`.
- [x] M32. let/const, block environments, and TDZ, `let_const.js`.
- [x] M33. Classes without `extends/super`, `classes.js`.
- [x] M34. Arrow functions, `arrows.js`.
- [x] M35. `class extends/super`, `classes2.js`.
- [x] M36. Per-iteration `let` bindings, `let_loop.js`.
- [x] M37. `new.target`, `new_target.js`.
- [x] M38. Computed super and receiver getters, `super_computed.js`.
- [x] M39. Strict inheritance of direct eval, `eval3.js`.
- [x] M40. Date component normalization, `dates3.js`.
- [x] M41. Date.parse offsets/fractions, `dates4.js`.
- [x] M42. Computed class method names, `class_computed.js`.
- [x] M43. Super setters, `super_set.js`.
- [x] M44. Locale-number formatting, `locale_number.js`.
- [x] M45. `++/-- super.x`, extended `super_set.js`.
- [x] M46. Class fields, `class_fields.js`.
- [x] M47. Computed class fields, `class_fields_computed.js`.
- [x] M48. Class static blocks, `class_static_block.js`.
- [x] M49. super/class-name in static blocks, extended `class_static_block.js`.
- [x] M50. Private fields/methods (without brand-checking), `class_private.js`.
- [x] M51. ES6 object literal shorthand/method/computed, `object_literal_es6.js`.
- [x] M52. Array/object spread, `spread.js`.
- [x] M53. Call/construct spread, `spread_call.js`.
- [x] M54. ES6 default/rest/pattern parameters, `params_es6.js`.
- [x] M55. Destructuring declarations/assignments, `destructuring.js`.
- [x] M56. Private brand-checking and lexical private-scope, `class_private_brand.js`.
- [x] M57. Debugger: call/return/throw/uncaught events, private-aware eval,
  step through class/finally, CLI info/frame/list/watch/log.
- [x] M58. ES5.1 wrappers, boxing this, object tags/ToObject, exact
  toFixed/toPrecision, ToUint32 length, sort/split/Date validation,
  `wrappers_es5.js` + `es5_conformance.js`.
- [x] Bindings performance: per-heap `TJSNameTable`/`NameId`, sorted-index,
  `ResolveBindingEx`, Reference cache, `ParamNameIds`; benchmark
  `bench_bindings`, see §15.48. ES5.1 Test262 remains green (round25).
- [x] M59. ES2015–ES2017 static/prototype methods, `0b/0o`, RegExp `y`,
  `Symbol.toPrimitive/toStringTag/hasInstance`, `**`, `Object.values/entries`,
  `padStart/padEnd`, `includes`; see §15.55.
- [x] M60. `Map`/`Set`/`WeakMap`/`WeakSet` and weak pruning in GC; see §15.55.
- [x] M61. `Promise`/`queueMicrotask` and the microtask queue; see §15.55.
- [x] W0/W1 (roadmap). ES2019–ES2026 syntax/library: `?.`/`??`/logical
  assignment/numeric separators/`catch {}`/hashbang, `globalThis`, Array/
  Object/String/Promise/Set/Error/Math/JSON additions, Iterator helpers,
  `String.matchAll`; tests `es2019_2021_syntax.js`,
  `es2019_2026_library.js`, `optional_chaining.js`, `hashbang.js`.
- [x] W1 RegExp. `s`, named groups, lookbehind, `d`, `u`/`v`, `\p{...}`,
  duplicate named groups, inline modifiers, Symbol dispatch; test
  `regexp_unicode.js`; Unicode 15.1, emoji string properties out of scope
  (see §15.58–15.59).
- [x] W2/ASY-1. Generators (`function*`, `yield`/`yield*`, next/return/throw,
  intrinsics, GC/debugger) — §15.60.
- [x] W2/ASY-2. `async`/`await`, async arrows/methods, `%AsyncFunction%`,
  Promise/microtasks, GC/debugger — §15.61/§24.6.
- [x] W2/ASY-3a. `for await...of`, `Symbol.asyncIterator`, Async-from-Sync
  iterator — §15.62/§24.7.
- [x] W2/ASY-3b. Async generators (`async function*`, async `yield`/
  `yield*`, await, next/return/throw, intrinsics) — §15.63.
- [x] ASY-4. Top-level await, async module evaluation, completion Promise,
  and host-gated resume — §15.64/§24.9; test `modules_test`.
- [x] MOD-4. Dynamic `import()`/`import.meta`, referrer, rejected Promise,
  host `OnModuleImportMeta` — §15.65; test `modules_test`.
- [x] MOD-5. Import attributes/JSON modules, type-aware cache, static and
  dynamic JSON imports — §15.66; test `modules_test`.
- [x] W3-A/OBJ-5. Symbols as WeakMap/WeakSet keys — §15.67.
- [x] W3-A/OBJ-4. Symbol.species routing — §15.68; test `species_es6`.
- [x] W3-A/ASY-6. Unhandled-rejection diagnostics and FIFO microtasks —
  §15.69; test `unhandled_test`.
- [x] W3-A/LIB-19. Async iterator helpers — §15.70; test
  `async_iterator_helpers`.
- [x] W3-A/HOST-5/HOST-6. `using`/`await using`, `Symbol.dispose`/
  `asyncDispose`, and `SuppressedError` — §15.71; tests `using_es2026`,
  `using_async_es2026`.
- [x] W3-A/ASY-5. Proper tail calls in strict mode — §15.72; test
  `proper_tail_calls`.
- [x] W3-A. Cheap independent tasks are complete; next is W3-B.
- [x] W3-0. Proxy/typed-array/base64/resizable/Set/Promise/asyncDispose debt
  is closed; `run_es2015.py` 7306/7306, `run_es5.py` 8087/8087.
- [x] W3-B/BIN-4. BigInt: primitive, literals, arithmetic/comparison/bitwise,
  `BigInt.asIntN/asUintN`, JSON/Number errors — §15.73; test `bigint_es6`.
- [x] W3-B/BIN-1. ArrayBuffer/DataView/typed arrays, including BigInt views —
  §15.74; test `typedarray_es6`.
- [x] W3-B/BIN-6/BIN-5/BIN-2. base64/hex, Float16, and resizable/transferable
  ArrayBuffer — §15.75; test `typedarray_es2026`.
- [x] W3-0/OBJ-1/OBJ-2. Proxy core + revocable and the full Test262 invariant
  matrix are green (§15.76).
- [x] W3-B/HOST-4. `WeakRef`/`FinalizationRegistry`, post-sweep cleanup queue,
  idle-boundary drain, and the Test262 slice (§15.77).
- [x] W3-B/F12. Host-driven worker runtime: a separate engine on a thread,
  `postMessage`/`onmessage`/`close`, structured clone/transfer, manager, and
  `workers_test` (§15.78).
- [x] W3-B/BIN-3/C1/C2. Fixed-length and growable `SharedArrayBuffer`,
  `Atomics` core,
  `wait`/`notify`, `waitAsync` through the idle pump, `grow`/length-tracking
  views, and worker-shared backing store — §15.79; tests
  `sharedarraybuffer_atomics`, `sab_c1`, `sab_c2`.
- [x] W3-B/HOST-3. `String.prototype.normalize` NFC/NFD/NFKC/NFKD on
  generated Unicode 15.0.0 tables — §15.80; test `normalize_es6`.
- [x] W3-B/HOST-1. Practical `Intl` (NumberFormat/DateTimeFormat/Collator/
  PluralRules, en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY; programmatic params, JSON,
  default locale and JS options) — §15.81; tests `intl_es6`, `intl_c4b`,
  `intl_tr`, `intl_be`, `intl_options`, `intl_file_test`, `intl_programmatic_test`.
- [x] W3-B (large tracks). Stage B is closed; next are post-C stabilization
  and optimizations.
- [x] W3-C (dependencies). `BigInt64Array`/`BigUint64Array` are complete in
  `BIN-1`; fixed-length and growable SAB/Atomics are complete (C1/C2);
  Stage 3 features remain external blockers. Full plan — §24.10/FUTURE §11.
- [x] R-1. C0 is closed: the iterative fast path was extended from simple
  atoms to simple branchless groups (`(a)*`, `(?:ab)*`, `(abc)+`).
  **R-1a is closed** (2026-12-22): explicit-stack VM + undo log + memoized
  continuation snapshots; `(a|aa)*$` and `b*b+` run polynomially.
  **R-1b is closed** (2026-12-22): tagged Pike VM for
  backref-free/lookaround-free/non-Unicode patterns; fallback to R-1a for
  Unicode, lookaround, backrefs, and quantifiers over a nullable body.
  Catchable `RangeError` remains for NP-hard backref fragments.
  ALG-3 is closed; all Stage C work (`C0`…`C4b`) is closed. Stage D is
  externally blocked; the unblocked remainder is post-C stabilization (§24.10).

Completion criterion for each milestone: `./compile.sh` without errors and `./tests/run_tests.sh` green.

## 20. Risks

- Precision of `Number::toString` and number parsing.
- Time zones, ISO formats, and locales in `Date`.
- RegExp completeness and performance, replacement patterns.
- Corners of strict mode, ASI, hoisting, and `arguments`.
- STW GC pauses and the absence of generations/incrementality in the first version.
- The `Protect` contract: a forgotten `Unprotect` retains a value until `Destroy`.
- M12: FPC provides no method-RTTI — methods only manually; published properties
  are limited to simple types. Risk of dangling Pascal pointers if the ownership
  contract is violated; extracted methods must retain the wrapper.
- M13/M13.4/M17: infinite re-posting of callbacks, errors in timers; cross-thread
  posting and GC roots are implemented, but the remaining methods must be called
  only from the owner thread.
- M14: accuracy of source/line and step semantics, reentrancy of debug callbacks,
  safety of modifying variables, and performance of debug hooks. The basic
  implementation is covered by `debug_test`; limitations from §15.4 remain
  (native exceptions outside the VM, UI/protocol).
- REPL: input incompleteness is determined by a heuristic based on the position
  of `EJSSyntaxError` at the end of the buffer; rare errors at EOF may require
  an additional line or `.clear`.
- M16: sandbox/symlink checking is implemented for Unix; on Windows the symlink
  escape is not yet checked. The async API (M23) defers only the callback — the
  I/O itself is synchronous; the F12 worker runtime does not change the fs
  contract. Filesystem
  differences remain (case, permissions, rename atomicity).
- Performance of linear/hash structures on TList.
- Complexity of `DefineOwnProperty` and descriptors.
- Bytecode correctness: jump patching, inline `finally`, exception handlers.
- Performance of property lookup/global/with, bytecode interpretation, and call overhead.

## 21. Decision log

- 2026-12-21 — W3-0 closed. Proxy: nested-target forwarding, partial
  `[[DefineOwnProperty]]`, invariant checks, and observable order for
  `Object.assign/entries/values/getOwnPropertyDescriptors`. Typed arrays:
  integer-indexed exotic internals, Base64/Hex (Stage 4), detached/resizable/
  transfer, `CollectOwnKeys`, `[[Set]]` with receiver, and class/super spread.
  Set methods: GetSetRecord, set-like keys/has order, live mutation,
  symmetricDifference, -0 canonicalization. Promise.try avoids-wrap,
  `%AsyncIteratorPrototype%[@@asyncDispose]`, `Object.prototype.__proto__`,
  String.includes RegExp check, and Map/WeakMap `getOrInsert*`. Test262:
  ES5.1 8087/8087 (15269/15269), supported subset 6707/6707 (13237/13237).
  R-1 at that time: iterative simple quantifiers + per-match RangeError; full
  explicit-stack rework remained a separate spike. R-1a/R-1b were later closed
  under ALG-3 (2026-12-22, §24.10.1b).
- 2026-12-21 — HOST-4 closed: `WeakRef`/`FinalizationRegistry`.
  `TJSWeakRefObject` keeps its target without tracing and clears it after
  mark; `TJSFinalizationRegistryObject` stores cells with weak target/token
  and a strong heldValue. `TJSHeap` gained the post-sweep
  `TJSFinalizationJob` queue; the engine drains it at idle boundaries, and
  cleanup errors go to `LastError`. Added `weakref_finalization_es2021.js`,
  `gc_test` coverage, and `built-ins/WeakRef`/`built-ins/FinalizationRegistry`
  to the Test262 slice. Test262: ES5.1 8087/8087 (15269/15269), supported
  subset 6707/6707 (13237/13237).
- 2026-12-21 — F12 closed in the host subset: `jsworker.pas` adds
  `TJSWorker`/`TJSWorkerManager`, a separate engine on a `TThread`, locked
  inbox/outbox, `postMessage`/`onmessage`/`close`, structured clone with
  cycles/Map/Set/BigInt/ArrayBuffer/typed arrays, and ArrayBuffer transfer.
  The worker event loop advances `ProcessDeferred`; the host calls `Poll`.
  Added `tests/workers_test.lpr` (transfer, errors, manager, multiple
  workers). Test262 is unchanged: ES5.1 8087/8087, supported subset
  6707/6707.
- 2026-12-21 — BIN-3 closed for fixed-length SharedArrayBuffer: refcounted
  backing store, `Atomics` core, `wait`/`notify`, `waitAsync` through the
  per-engine idle pump, and worker sharing. Added
  `sharedarraybuffer_atomics.js` and SAB/Atomics scenarios in `workers_test`;
  Test262: ES5.1 8087/8087 (15269/15269), supported subset 6707/6707
  (13237/13237). Growable SAB and immutable ArrayBuffer remain outside
  the slice.
- 2026-12-21 — HOST-3 and HOST-1 closed: `jsunidata.pas` (NFC/NFD/NFKC/NFKD,
  Unicode 15.0.0) and `jsintl.pas` (NumberFormat/DateTimeFormat/Collator/
  PluralRules, en-US/root). Added `normalize_es6.js`, `intl_es6.js`; the
  Test262 normalize path is included. Test262: ES5.1 8087/8087, supported
  subset 6707/6707 (13237/13237).

- 2026-12-21 — M12: added `TJSEngine.HasLiveWrapperForObject(TObject)`.
  A safe O(N) scan of live `TJSHeap` values via virtual
  `TJSObject.MatchesHostObject` was chosen over a wrapper pointer check
  (dangling after sweep) and GC callbacks (nondeterministic lifecycle). The
  `DebugValueLifetime` quarantine is not in `FValues`; detached wrappers do not
  count. Tests: `tests/host_test.lpr`; example: `USER_API_MANUAL.md` §8.3.13.
- 2026-12-11 — Goal: ECMA-262 5.1 (ES5, formerly ES3.1), full scope.
- 2026-12-11 — `TJSValue` is implemented as a class; objects are subclasses.
- 2026-12-11 — Memory: engine arena with freeing in `Destroy`; GC deferred.
- 2026-12-11 — Strings: UTF-16 internally, UTF-8 at the boundaries.
- 2026-12-11 — RegExp: custom backtracking engine.
- 2026-12-11 — Collections: only `TList` subclasses; no generics or dynamic arrays.
- 2026-12-11 — Sources in `src/`, CLI in the root `JScript.lpr`.
- 2026-12-11 — `compile.sh.orig` is preserved as the original build script.
- 2026-12-11 — Execution: compilation of AST to bytecode + stack VM; no AST interpreter.
- 2026-12-11 — Bytecode: packed stream (opcode + int32) in `TMemoryStream`.
- 2026-12-11 — Variables: dynamic resolution along the `TJSEnv` chain.
- 2026-12-11 — `finally`: inline duplication; Pascal exceptions only for `throw`.
- 2026-12-11 — Implemented `jsopcode`, `jscompiler`, `jsvm`, `jsdisasm`.
- 2026-12-11 — Public engine `TJSEngine`; added a multi-threaded isolation test.
- 2026-12-11 — Global `var`/functions create properties of the global object.
- 2026-12-11 — Implemented JSON, Date, basic RegExp, and string regex methods.
- 2026-12-11 — `finally` is also executed on `return`/`break`/`continue` (inline).
- 2026-12-11 — Implemented `eval`, the `Function` constructor, and the completion
  value of the last expression of a program.
- 2026-12-11 — `TJSFunctionHost` connects the object model to the VM: getters/setters
  and `valueOf/toString` can call script functions.
- 2026-12-11 — The compiler supports get/set in object literals.
- 2026-12-11 — Script functions receive `prototype` and `length`; fixed the order
  of creating `Function.prototype` (all functions inherit its methods).
- 2026-12-11 — Implemented `Object.freeze/seal/preventExtensions` and checks,
  as well as computed `++/--` via `opRot4`.
- 2026-12-11 — Introduced a mandatory rule: every module starts with a
  header comment; added milestone M9 (revision of all modules).
- 2026-12-11 — M9 completed: headers added to all `src/*.pas` modules
  and to `JScript.lpr`; build and tests green.
- 2026-12-11 — Introduced a rule on mandatory comments for non-trivial
  functions and key algorithm points; added milestone M10.
- 2026-12-11 — Public API: a single class `TJSEngine`; internal units hidden.
- 2026-12-11 — Multiple engine instances in different threads; prohibition of
  global mutable state.
- 2026-12-12 — Documentation updated for the new chat: quick reference,
  real module/test structure, refined method names, known
  limitations, and priorities of the next tasks.
- 2026-12-12 — Memory: adopted an exact stop-the-world mark & sweep GC; the arena
  is freed by the collector, not only in `Destroy`.
- 2026-12-12 — GC collects `TJSValue`, `TJSEnv`, and `TJSFunctionProto`; the roots are
  the global object/environment, the VM stack, explicit frames, prototypes, constants,
  and `Protect` values. There are no finalizers, only destructors.
- 2026-12-12 — Auto-GC is enabled by default, the threshold is adaptive based on the
  number of allocations; safe points are backward jumps and calls; inside native calls
  and during an active exception, collection is deferred.
- 2026-12-12 — The host stores `TJSValue` only via `Protect/Unprotect`;
  tokens are `Int64`, nested, unknown token — `EArgumentException`.
  `CollectGarbage` is public; from a callback it is deferred.
- 2026-12-12 — `TJSFunctionProto` received a refcount; `TJSFunction` retains
  the prototype. `TJSConstant.Value` — primitives only. Bound functions were moved
  into `TJSFunction` (`jfkBound`) and are traced by the GC.
- 2026-12-12 — The VM uses an explicit frame stack; this gives the GC roots for active
  `This`, environments, `arguments`, and prototypes.
- 2026-12-12 — M11 completed: added mark & sweep GC, `Protect/Unprotect`,
  `CollectGarbage`, GC statistics, prototype refcount, traced
  bound functions, and the primitive constant invariant; the `gc_test` and `thread_test`
  tests pass.
- 2026-12-12 — Adopted the M12 plan: Pascal object API via `TJSEngine`.
  Methods are registered manually (FPC has no portable method-RTTI);
  published properties can be automated via `TypInfo`. The engine does not
  own the Pascal object, the wrapper is an ordinary GC object; the lifetime contract,
  `Protect`, and owner tracing are described in §15.2.
- 2026-12-12 — Adopted the M13 plan: per-engine deferred call queue for
  timers, messages, and asynchronous callbacks. The engine does not start background
  threads; the host calls `ProcessDeferred` in its event loop. The queue is a
  GC root; callback errors do not break the loop; details — §15.3.
- 2026-12-12 — M10 completed: added comments on non-trivial functions and
  key points in `jscore`, `jslexer`, `jsast`, `jsparser`, `jsopcode`,
  `jscompiler`, `jsvm`, `jsbuiltins`, `jsstdlib`, `jsjson`, `jsdate`,
  `jsregex`, `jsdisasm`, `jsengine`; build and tests green.
- 2026-12-12 — M12 implemented: `src/jshost.pas`, `WrapObject`, `BindProperty`,
  `BindMethod`, `BindPublished`, `DetachObject`, value factory in `TJSEngine`;
  `tests/host_test.lpr` checks methods, extracted functions, read-only,
  `DetachObject`, and RTTI of published properties.
- 2026-12-12 — M13 (core) implemented: `src/jsdefer.pas`, `PostCall`,
  `PostMessage`, `SetTimeout`, `SetInterval`, `ClearDeferred`,
  `ProcessDeferred`, `NextDeferredDueMs`; the queue is a GC root;
  `tests/deferred_test.lpr` checks timers, cancellation, errors, and virtual time.
  At this milestone the global JS timer functions are not yet installed;
  they were added later in M17.
- 2026-12-12 — Adopted the M14 plan: debugger in `TJSEngine`/VM (breakpoints,
  stepping, stack, variables, `DebugEvaluate`, exception pause). Debugging
  is disabled by default; details — §15.4.
- 2026-12-12 — Date: implemented local/UTC `set*`, `setYear`, and
  `toLocaleString/toLocaleDateString/toLocaleTimeString`; `getYear` brought
  to legacy `year - 1900`; added `tests/cases/dates2.js`.
- 2026-12-12 — M14 implemented: `src/jsdebug.pas`, VM debug hooks, line/function/
  conditional breakpoints, step into/over/out, run-to-line, exception pause,
  stack/frames, locals/this, get/set, and `DebugEvaluate`; `tests/debug_test.lpr`
  is part of `run_tests.sh`. Debug hooks are disabled by default.
- 2026-12-12 — Adopted and implemented M15: mapped/strict `arguments`
  (`TJSArguments`, delete/length/callee), the second argument of `Object.create`/
  `defineProperties` (all own names and descriptor validation), and
  locale methods Array/Number/Boolean/String; added `arguments.js` and
  `es5_extras.js`. Details — §15.5.
- 2026-12-12 — Implemented the REPL: one engine per session, completion value,
  multi-line input based on incomplete parsing, `.help/.exit/.quit/.clear`,
  prompts only on a TTY; added `-h/--help` and a pipe test.
- 2026-12-12 — Adopted: true worker/async I/O is deferred by the user's decision;
  priority — ES5 gaps. The M13 queue remains without background
  threads.
- 2026-12-12 — Implemented M58: String/Number/Boolean wrappers, `Object(...)`,
  non-strict this boxing, ES5 tags/ToObject, exact toFixed/toPrecision,
  ToUint32 length/apply/split, sort holes/undefined, Date range validation;
  added `wrappers_es5.js` and `es5_conformance.js`.
- 2026-12-12 — Implemented M57: `dprCall/dprReturn/dprThrow`, uncaught-pause,
  `DebugReturnValue`/`DebugCurrentException`, private-aware `DebugEvaluate` and
  get/set, CLI info/frame/list/watch/log; extended `debug_test`/`debug_cli`.
- 2026-12-12 — Implemented M56: unique private storage/brand keys, lexical
  private-scope, `opPrivateGet/Put/In/Brand`, prohibition of external access/delete;
  added `class_private_brand.js`.
- 2026-12-12 — Implemented M54/M55: default/rest/pattern parameters,
  destructuring declarations/assignments, catch/for-in patterns; added
  `params_es6.js` and `destructuring.js`.
- 2026-12-12 — Implemented M53: call/construct spread via a temporary args
  array; added `spread_call.js`.
- 2026-12-12 — Implemented M52: `...` in array/object literals, append/spread
  opcodes, and object copy; added `spread.js`.
- 2026-12-12 — Implemented M51: object shorthand, method shorthand, and
  computed keys; added `object_literal_es6.js`.
- 2026-12-12 — Implemented M50: `#private` fields/methods as non-enumerable
  properties; added `class_private.js`.
- 2026-12-12 — Implemented M49: class binding before static blocks and
  `opSetHomeObject` for `super` from a static block.
- 2026-12-12 — Implemented M47/M48: computed fields via a hidden key scope and
  static blocks as a hidden function with this=class.
- 2026-12-12 — Implemented M46: instance/static class fields, a hidden
  `$fields` initializer; added `class_fields.js`.
- 2026-12-12 — Implemented M45: prefix/postfix `super.x`/`super[expr]`.
- 2026-12-12 — Implemented M44: locale `Number.prototype.toLocaleString`
  via RTL FormatFloat; added `locale_number.js`.
- 2026-12-12 — Implemented M43: `SetWithReceiver`, `opPutSuperProp/Dyn`,
  compound super assignment; added `super_set.js`.
- 2026-12-12 — Implemented M42: computed class method/static/get/set and
  `opDefine*Dyn`; added `class_computed.js`.
- 2026-12-12 — Implemented M41: Date.parse `Z/±HH:MM` and long fractional
  seconds; added `dates4.js`.
- 2026-12-12 — Implemented M40: ES5 MakeDay/MakeTime normalization via
  DaysFromCivil; added `dates3.js`.
- 2026-12-12 — Implemented M39: strict-context parser/eval, direct eval this;
  added `eval3.js`.
- 2026-12-12 — Implemented M38: `opLoadSuperPropDyn`, `GetWithReceiver` for
  super-getters; added `super_computed.js`.
- 2026-12-12 — Implemented M37: `new.target` via frame/arrow capture;
  added `new_target.js`.
- 2026-12-12 — Implemented M36: `opRenewLexScope`, per-iteration let in for/
  for-in; added `let_loop.js`.
- 2026-12-12 — Implemented M35: `class extends/super`, HomeObject,
  prototype-chain lowering, default derived constructor; added `classes2.js`.
- 2026-12-12 — Implemented M32/M33/M34: let/const + block env/TDZ, classes
  without extends/super, and arrow functions with lexical this/arguments; added
  `let_const.js`, `classes.js`, `arrows.js`.
- 2026-12-12 — Implemented M31: generic Array methods for array-like/arguments,
  skipping holes in callback methods, and generic push/pop/join; added
  `array_generic.js`.
- 2026-12-12 — Implemented M30: `opCallEval`, `TJSFunction.IsEval`,
  direct eval in the current env, indirect/alias/`eval.call` in the global one;
  added `eval2.js`.
- 2026-12-12 — Implemented M29: continuation-passing matcher, full
  backtracking alternatives/groups/quantifiers, resetting captures between iterations;
  added `regex4.js`.
- 2026-12-12 — Implemented M28: `JScript --debug`/`-d`, line-oriented commands
  on top of the debug API, `EDebugQuit`, pipe test `debug_cli`.
- 2026-12-12 — Implemented M27: minimal Unicode SpecialCasing
  (ß/ligatures/ŉ/ǰ/final sigma) on top of simple mapping; added
  `special_case.js`.
- 2026-12-12 — Implemented M26: full ES5 WhiteSpace in trim/ToNumber and
  regex `\s/\S`, fixed class ignoreCase; added `whitespace.js`.
- 2026-12-12 — Implemented M25: full ArraySetLength with stopping at a
  non-configurable index, partial truncate, AThrow, and updating the arguments
  mapping; added `array_length.js`.
- 2026-12-12 — Implemented M24: RTL Unicode simple case mapping
  (`cwstring`/`UnicodeUpperCase/LowerCase`), locale forms, `UnicodeCompareText`,
  and regex `/i`; added `unicode.js`.
- 2026-12-12 — Implemented M23: async callback forms of `fs.*` via the
  deferred queue, without background threads; the operation is synchronous, the callback
  is deferred. Covered by `fs_test`.
- 2026-12-12 — Implemented M22: `TJSArray.LengthWritable`, exotic
  `Array.length` in getOwnPropertyDescriptor/getOwnPropertyNames/freeze/seal,
  hook `PropertyDefined` for mapped `arguments`; added `exotic.js`.
- 2026-12-12 — Implemented M21: multi-digit backrefs and legacy octal fallback
  via preliminary counting of capturing groups; added `regex3.js`.
- 2026-12-12 — Implemented M20: negative `\D/\W/\S` inside `[...]`,
  `\B`/octal in a class, and `{m,n}` validation; added `regex2.js`. Multi-digit
  backrefs and full legacy fallback remain a separate task.
- 2026-12-12 — Implemented M19: fractional `radix` 2–36 (integer part by long
  division, exact powers of two), shortest round-trip representation of subnormal;
  added `numbers2.js`.
- 2026-12-12 — Implemented M18: full `DefineOwnProperty` for
  `Object.defineProperty/defineProperties/create` with attribute preservation,
  descriptor validation, SameValue, and ES5 transitions; test
  `define_property.js`. Exotic Array/arguments — a separate task.
- 2026-12-12 — Implemented M17: global `setTimeout/setInterval/
  clearTimeout/clearInterval` on top of the per-engine deferred queue, without background
  threads; tokens are numeric, arguments/clearing/errors covered by `deferred_test`.
  CLI/REPL do not pump callbacks — the host's `ProcessDeferred` is needed.
- 2026-12-12 — Implemented M16 (synchronous core): `src/jsfs.pas`,
  `Enable/DisableFileSystem`, per-engine sandbox-root and permissions, `fs.readFile/
  writeFile/appendFile/exists/stat/remove/rename/mkdir/rmdir/readDir`,
  UTF-8, and `fs_test`. Async callback forms were later implemented as M23; without
  enabling, there are no file globals.
- 2026-12-12 — Fixed the line table: when the PC of several labels coincides
  (block/try and the first statement), the later inner label is kept;
  this improved source/line for breakpoints and exceptions.

- 2026-12-12 — The ES5.1 Test262 subset is fully green: 8087/8087 files
  (15269/15269 runs; see `tests/test262/report-es5.json`).
  Fixed: selecting the innermost try handler by `TryStart` and the depth of the
  try stack; nested catch environments; `finally` with `return/continue`; `for-in`
  (shadowing non-enumerable, deletion during traversal); loop labels;
  Array.length/index in `defineProperty`; `SameValue` for `±0`; inheritance of
  non-writable via the prototype; strict-eval environments; `caller/arguments`
  of strict functions; `arguments`/ErrorPrototype/getPrototypeOf; `concat`
  generic semantics; postfix `++/--` ToNumber; String slice/substring/
  split/trim; unicode escape in identifiers; NBSP/line terminators;
  comments at the end of an eval source. Additionally: Reference/PutValue for
  `with`/eval, completion values of loops/eval, CreateDataProperty for literals,
  arguments length/indices, generic Array ToLength, ES remainder and order of
  ToNumber, full SpecialCasing for toUpperCase/toLowerCase, RegExp
  lastIndex/exec without arguments/SyntaxError of quantifiers, TimeClip, and
  the Date function without arguments, `\u{...}`, Test262 raw mode, timeout 20s.
  Additionally closed: extreme Date Annex B years (custom civil
  conversion), atomic positive lookahead, backreference captures, and
  stack overflow of XML regexp (reduced TRegCaps); stress tests pass
  with timeout 40s. Implemented execution budgets and cancellation
  (`StepLimit`/`EvalBudget`/`TimeLimitMs`, `EJSBudgetExceeded`,
  `RequestCancel`/`ResetCancel`) with checks at VM safe points and
  `ProcessDeferred`/`DebugEvaluate`; added `budget_test`. Implemented the
  host event API (`RegisterEventHandler`/`EmitEvent`) with `events_test`.
  Implemented debug control of value lifetime (`DebugValueLifetime`,
  quarantine, `EJSValueLifetimeError`) with `protect_test`. Implemented `Symbol`,
  the iterator protocol, and `for-of` for Array/String/arguments/custom
  iterables; added `iterators_es6.js`. Implemented template literals
  (interpolation, raw/cooked, nested and tagged) with `template_es6.js`.
  The Debug API received `DebugLocalState`/`DebugVariableState` (TDZ vs missing),
  the `DetachObject`/`UserData` contract was documented. Optimized the hot
  string path: binary search and PC->line range cache, `LineForPC` is no longer
  called on every instruction. Implemented M13.4:
  `PostCall`/`PostMessage` are protected by a critical section and allow
  cross-thread posting with prior `Protect` of values.
  Implemented the bindings optimization: per-heap `TJSNameTable`/`NameId`,
  `TJSBinding.NameId`, `TJSBindingList` with an incremental sorted-index,
  `TJSEnv.ResolveBindingEx` without repeated `Find`, a Reference cache with an env version,
  `ParamNameIds` on `TJSFunctionProto`, `TJSArguments` with NameId. According to the
  `tests/bench_bindings.lpr` benchmark, `N=256` lookup dropped from ~3.4 µs to ~68 ns for
  `TJSBindingList` and ~128 ns for `env_get`; env construction — from ~655 µs to
  ~72 µs. JS-level `sum N=256` sped up from 2437 ms to 384 ms. Test262
  remains green (8087/8087 files, 15269/15269 runs); details —
  `docs/PERFORMANCE_PROFILING.md`, §22.2 item 3.

- 2026-12-13 — Product packaging: `README.md`, MIT `LICENSE`,
  `.gitignore`, GitHub Actions CI, and `scripts/package_release.sh`
  (date version, test run, archive with `src/docs/bench/tests` and SHA-256).
  Verified `./compile.sh`, `./tests/run_tests.sh`, and the release archive
  `dist/jscript-2026.12.13-linux-x86_64.tar.gz`. Added a cross-engine
  benchmark `bench/bench.js` + `bench/run_compare.py` (loop/call/bindings/
  property/array/regexp, `ops/sec`, median across runs); verified on CorvusJS
  and Node, external engines are picked up if present. Node is used as the
  JIT upper bound, not as an honest comparison with interpreters.
- 2026-12-13 — Profiling: contamination of the first category scripts by the shared
  setup `propertyObject`/`propertyArray` was discovered; the data was re-collected
  with clean `prof2`/`cg2`. Callgrind confirmed `TJSNameReference` (36.99% in
  `loop`), `PropertyKey` (29.97% in `array`), `MakeArguments` (27.49% in
  `call`), and SEH (8.52–11.48%). Adopted candidate 0: direct binding stores without
  `TJSNameReference` for functions without `with`/direct `eval`; the dynamic
  environment is determined by a pre-scan of the AST. Details and the order of further
  optimizations — `docs/PERFORMANCE_PROFILING.md`, §22.2 item 3.
- 2026-12-13 — Candidate 0 introduced: `TJSFunctionProto.HasDynamicScope`,
  pre-scan of `with`/direct `eval`, direct `opLoadName`/`opStoreName` for
  identifier assignment/update. Benchmark median: `loop` 3.34×, `property`
  2.22×, `array` 2.02×, `call` 1.49×, `regexp` 1.48×, `bindings` 1.27×;
  the repeated callgrind contains no `TJSNameReference`. Repeated perf:
  IPC 1.57→1.72, cache-references 285.6M→173.6M, cache-misses 127.1M→55.9M
  (44.52%→32.22%). `./tests/run_tests.sh` and Test262 8087/8087 + 15269/15269
  are green.
- 2026-12-13 — Candidate 1 introduced: `TJSValue.PropertyKey` formats a
  canonical array index (`0…2^32−2`, integer, including `-0`) via
  `IntToStr`, other numbers go through `JSNumberToString`. Callgrind:
  `PropertyKey` 47.44%→5.85% (`array`) and 36.58%→5.66% (`property`).
  Benchmark: `array` +89%, `property` +40%; from baseline `array` 3.80×,
  `property` 3.11×. `tests/cases/numeric_keys.js`, `run_tests.sh`, and Test262
  are green.
- 2026-12-13 — Candidate 2 introduced: `TJSFunctionProto.NeedsArguments`,
  the compiler marks `arguments`/`typeof`/targets/delete/for-in, arrows
  inherit the owner, direct eval/with force the flag; the debugger creates
  `arguments` in the frame. `MakeArguments` disappeared from `call`/`bindings`.
  Benchmark: `call` 46 023→167 494 (3.64×), `bindings` 14 895→20 480
  (1.38×); from baseline `call` 5.42×. `tests/cases/lazy_arguments.js`,
  `run_tests.sh`, and Test262 are green.
- 2026-12-13 — Candidate 3, part 1: `RunFrame` inlines the check
  `FDebugger/Enabled/Suppress/Paused` and calls `DebugCheckInstruction`
  only when the debugger is active. Benchmark +7–10% in all categories except
  `regexp` (+3%); from baseline `loop` 3.79×, `call` 5.91×, `array` 4.17×.
  `run_tests.sh`, `debug_cli`/`debug_test`, and Test262 are green.
- 2026-12-13 — Candidate 3 completed: a single frame-level `try` instead of
  per-instruction; `InOpcode` prevents a JS handler from intercepting
  debug/budget exceptions. Callgrind SEH 10–13%→5–8%, benchmark +2…5%.
- 2026-12-13 — Hot `TList` accessors (`TJSValueList`, line/constant/handler/
  property/binding lists) read `List^[i]`; `LineIndexForPC` uses
  `PPointerList`; `RunFrame` reads the opcode/operand directly.
- 2026-12-13 — `TJSValueStack` caches `PPointerList`, line lookup received a
  hint and `FLineData`, stack methods inline. Total from baseline: `loop` 7.19×,
  `call` 8.97×, `bindings` 3.20×, `property` 6.04×, `array` 7.22×,
  `regexp` 1.81×. Final perf: IPC 1.57→1.74, cache-references
  285.6M→208.7M, cache-misses 127.1M→26.1M (44.52%→12.50%).
  `run_tests.sh` and Test262 8087/8087 + 15269/15269 green.
- 2026-12-13 — Dense elements Array: `FDense`/`FElements`, numeric
  `GetIndex/PutIndex` in the VM, materialize for descriptors/keys/for-in/freeze/
  seal and fallback to the property map; `TJSArguments` remains sparse. Benchmark
  `array` 256 000→327 680, `property` 242 846→284 444; from baseline `array`
  8.96×, `property` 6.99×. Final perf: IPC 1.57→1.76, cache-misses
  44.52%→10.49%. `dense_array.js`, `run_tests.sh`, and Test262 are green.
- 2026-12-13 — Added opt-in opcode profiler `JS_OP_PROFILE`
  (`-dJS_OP_PROFILE`, per-VM counts) and `bench/op_profile_report.py`;
  opcode/pair profiles were collected by category. A normal build contains no
  counters; Test262 remains green.
- 2026-12-13 — Superinstructions pilot: fused update opcodes and
  `bit_and/or_const` without changing the 5-byte format. Benchmark `loop` +18%,
  `property` +11%, `array` +12%; from baseline `loop` 8.25×, `array` 10.04×.
  `superinstructions.js`, `run_tests.sh`, and Test262 are green.
- 2026-12-13 — Frame slots for locals/params: `UseLocalSlots`/`SlotNames`,
  `TJSFrame.Slots`, `opLoad/StoreSlot`, and fused slot update; simple functions
  no longer create a local env/binding. Benchmark `loop` +29%, `call`
  +40%, `bindings` +141%; app 18.8→27.0 ticks/s. `local_slots.js`,
  `run_tests.sh`, and Test262 are green.
- 2026-12-13 — Fused slot opcodes: `load_slot2`, `store_slot_pop`,
  `store_slot_const_pop`, `store_slot_completion`, `add_slot`, `add_slot2`,
  `bit_and/or_const_slot`. `bindings` another +32%, `call` +5%, `loop` +3%;
  app 27.0→27.1. Fused compare/jump was tried and rolled back: unstable,
  in places a worse application-level result. `run_tests.sh` and Test262 are green.
- 2026-12-13 — Added per-engine `MemoryLimit`/`MemoryUsed`/`PeakMemory`
  and `EJSMemoryLimitExceeded`; values/strings/env/bindings/
  properties/dense slots are accounted for. The allocation-heavy benchmark slowed down by a few
  percent, but a script can no longer endlessly consume the JS heap. `memory_test`.
- 2026-12-14 — Public API: `TJSEngine.UndefinedValue` returns the canonical
  `undefined` without exposing `TJSHeap`; the README is split into English
  `README.md` and Russian `README.ru.md`, and English `*.en.md` documentation
  copies were added. `host_test`, `run_tests.sh`, and Test262 are green.
- 2026-12-18 — The project was renamed to **CorvusJS**; file names and the CLI
  binary `JScript` (`JScript.lpr`, `./JScript`) were kept for compatibility,
  and the documentation was updated without renaming artifacts.

- 2026-12-18 — M59–M61 implemented (ES2015–ES2017 without major
  refactoring): `0b/0o`, `**`/`**=`, Number/Math/String/Array/Object/Symbol/
  Reflect statics, well-known symbols, RegExp `y`, `Map`/`Set`/`WeakMap`/
  `WeakSet` with weak pruning, `Promise`/`queueMicrotask` with a per-engine
  microtask queue. Added `jscollections.pas`, `jspromise.pas`, tests
  `es6_builtins_1/2`, `collections_es6`, `promise_es6`; `gc_test` covers weak
  pruning. `./compile.sh`, `./tests/run_tests.sh` and ES5.1 Test262 are green
  (8087/8087, 15269/15269). The backlog of large features is in
  `docs/FUTURE_ES_FEATURES.md`.
- 2026-12-18 — Complete own-test coverage of implemented M59–M61: Number/Math,
  String, Array, Object/Symbol/Reflect, collections, Promise, syntax/RegExp,
  plus robustness/coverage and GC weak pruning for WeakMap/WeakSet. Fixed along
  the way: `Symbol().description` (undefined), `Object.setPrototypeOf` on a
  primitive, `Reflect.defineProperty` returning false instead of TypeError,
  Promise rejection for a throwing `then` getter/non-iterable all/race argument,
  `[object Symbol]`, and IteratorClose in `Array.from`.
- 2026-12-18 — First Roadmap package implemented: `??`, `||=`/`&&=`/`??=`,
  numeric separators, optional catch binding, hashbang and optional chaining
  (`?.`/`?.[]`/`?.()`), including `delete`, private/super, short-circuit and
  parenthesis boundaries. Added `es2019_2021_syntax.js`,
  `optional_chaining.js`, `hashbang.js`; fixed `delete` on null/undefined
  (TypeError). Test262: ES5.1 8087/8087, ES2015–ES2017 6707/6707.
- 2026-12-18 — ES2019–ES2026 library package implemented: `globalThis`, Array
  at/findLast/flat/flatMap/toSorted/toReversed/toSpliced/with, Object
  fromEntries/hasOwn/groupBy, Map.groupBy, String trimStart/trimEnd/replaceAll/
  isWellFormed/toWellFormed, `RegExp.escape`, Error.cause/isError/AggregateError,
  Math.f16round/sumPrecise, Promise finally/allSettled/any/withResolvers/try,
  Set methods, JSON superset/well-formed, `String.matchAll`/`Symbol.matchAll`,
  Iterator helpers and the global `Iterator`. Added
  `es2019_2026_library.js`.
- 2026-12-18 — RegExp robustness debt recorded: the recursive continuation
  matcher can overflow the stack on long subjects. Stage R-1 is tracked in
  checklist §19 and §24.5; it requires an analysis of options and a choice of
  a fast, error-free fix without semantic regressions (explicit stack is only
  a preliminary candidate), with per-engine depth/step limits. Implementation
  is deferred until the roadmap is complete; current tests and benchmark
  numbers are unchanged.
- 2026-12-19 — ASY-4: top-level await in modules. `EvaluateModule` now returns
  a completion Promise<namespace>; the module graph awaits dependencies,
  breaks cycle edges without awaiting, propagates rejection, and resumes a
  host-gated Promise through `ProcessDeferred`. The async module entry reuses
  `TJSAsyncContext`; pending frames/Promises are GC roots. Added TLA scenarios
  to `tests/modules_test.lpr` and ES2019–ES2026 edge tests. Fixed
  `Error.cause` with `cause: undefined`, `$<name>` in replace, named
   backreferences, `u`+`v`, and invalid `\k`. Test262: ES5.1 8087/8087,
   supported subset 6707/6707.
- 2026-12-20 — W3-B order fixed: `BIN-4` → `BIN-1` → `BIN-6`/`BIN-5`/`BIN-2` →
  `OBJ-1`/`OBJ-2` → `HOST-4` → `F12` → `BIN-3` → `HOST-1`; `HOST-3` is a side
  track. Reason: BigInt changes the primitive kind before typed-array storage;
  Proxy audits internal methods after typed arrays exist; `HOST-4` needs a
  separate post-GC queue; F12 collects the clone contract after the new value
  kinds; Intl waits for CLDR and the binary-size decision.
- 2026-12-20 — BIN-4: BigInt primitive. The value is a canonical decimal string
  (no dynamic arrays); `jsbigint.pas` implements arithmetic, comparison,
  bitwise operations, `asIntN/asUintN`, and radix ToString. Added `n` literals,
  VM operators/ToNumeric, BigInt stdlib/wrapper, and host `NewBigInt`; Test262
  `built-ins/BigInt` and BigInt literals are included. ES5.1 8087/8087,
  ES2015–ES2017 2528/2528 (4944/4944).
- 2026-12-20 — BIN-1: ArrayBuffer/DataView/typed arrays. Added
  `jstypedarray.pas`, MemoryLimit-backed storage, 11 constructors (including
  BigInt views), the `%TypedArray%` intrinsic, indexed access, methods, DataView
  endianness, and species. The Test262 slice grew to 4423/4423 files
  (8714/8714 runs); exotic descriptor internals and detached/resizable/
  SharedArrayBuffer are excluded until BIN-2/BIN-3.
- 2026-12-20 — BIN-6/BIN-5/BIN-2: `Uint8Array` base64/hex methods,
  `Float16Array` + DataView Float16, resizable/transferable/detached
  `ArrayBuffer`, and auto-length views. Test `typedarray_es2026`; current
  Test262 slice 4442/4442 files (8752/8752 runs).
- 2026-12-20 — OBJ-1/OBJ-2: Proxy core. Object/function proxies, all primary
  traps, apply/construct, and `Proxy.revocable`; stdlib now uses virtual
  IsExtensible/PreventExtensions. Test `proxy_es6`; the full Test262 invariant
  matrix is still excluded from the curated slice.

- 2026-12-22 — R-1a closed: explicit-stack VM + undo log + interned
  continuation snapshots + `(ContId, state, pos, flags, CountKey)`
  memoization; tests `regexp_r1_engine`, `regexp_r1_c0`, `budget_test`.
- 2026-12-22 — R-1b closed: tagged Pike VM, start injection for unanchored
  search, `poClear`, conservative R-1a fallback; test `regexp_r1_pike`,
  fuzz vs R-1a, 10^6 without `RangeError`.
- 2026-12-22 — C1 closed: fixed-length SAB `slice`/species,
  `maxByteLength`/`growable`, standalone SAB Test262; `sab_c1`; C1 slice
  6707/6707 (13237/13237).
- 2026-12-22 — added the `ui/` GUI example (Lazarus/LCL + SynEdit): editor,
  Run/Debug, breakpoints, stepping, Call Stack/Locals/Watch, breakpoint and
  current-line highlighting, entry pause; Linux and Windows cross-builds
  verified; guide in `ui/README.md`.
- 2026-12-22 — Windows x86_64 cross-build verified for the CLI and UI:
  `JScript_win64.exe` (PE32+ console) and `CorvusJSui.exe` (PE32+ GUI).
- 2026-12-22 — adopted the `TJSEngineRunner` host thread wrapper plan
  (ARCH §15.83, USER §8.5): a dedicated thread owns a private `TJSEngine`,
  `TJSEngine` gets no internal thread; `Poll` + `OnEvent` via
  `TThread.Queue`, results `rrText`/`rrClone`/`rrBoth` with no `TJSValue`
  crossing threads; minimal core change is atomic cancel/pause flags. DAP
  was assessed as a separate host adapter and is not scheduled now.
- 2026-12-22 — `TJSEngineRunner` implemented (`src/jsenginerunner.pas`):
  separate thread, inbox/outbox, `rrText`/`rrClone`/`rrBoth`, `Cancel`/
  `Pause`/debug commands, modules/top-level await, deferred/timers,
  `OnOutput`; atomic cancel/pause flags in `jsvm.pas`/`jsdebug.pas`; test
  `tests/threaded_runner_test.lpr`. Closed §22.2 [ ] 4: added
  `scripts/fuzz_compare.py` (differential against Node), regressions in
  `tests/cases/differential_regressions.js`, `MemoryLimit` checks with
  deferred/worker in `tests/memory_test.lpr`; also fixed
  `String.prototype.at`, negative `Array.prototype.slice` bounds, and
  `split` with an empty RegExp/subject.
- 2026-12-22 — Intl decision: full CLDR is not on the plan. Added built-in
  `tr-TR` (numbers/dates/percent `%42`/TRY `₺`/cardinal plural),
  `TJSEngine.RegisterIntlLocale` + `TJSIntlLocaleParams`/
  `DefaultIntlLocaleParams`, `TJSEngine.IntlDefaultLocale` (per-engine
  fallback exact→language→default→en-US), and practical JS options
  (`numberingSystem`, `currencyDisplay`, `signDisplay`, `calendar`,
  `hourCycle`, `timeZone`, `usage`, `caseFirst`, `collation`, `numeric`).
  Tests `intl_tr`, `intl_be`, `intl_options`, `intl_programmatic_test`; docs —
  USER_API_MANUAL §7.5.1–7.5.4.
- 2026-12-22 — added built-in `be-BY`: NBSP grouping, decimal comma,
  space before `%`, `BYN`=`Br`, `DD.MM.YYYY` dates, 24-hour time, cardinal
  one/few/many/other and ordinal few/other; updated
  `scripts/gen_intl_data.py`, test `intl_be.js`.
- 2026-12-23 — post-C Waves 1–3 closeout: separate parameter/body environments,
  early `super` errors, name inference, named function expression binding,
  `extends null`; iterator destructuring with `IteratorClose`, object rest with
  single evaluation of computed keys, `super` pattern target, `for (using ...)`;
  forward/duplicate named groups and `\q` set operations. Tests
  `wave1_semantics`, `wave2_destructuring`, `regexp_wave3_named_groups`,
  `regexp_v_strings`, `regexp_r1_stress`; Test262 7306/7306 (14419/14419).
- 2026-12-23 — W4–W7 and `Array.fromAsync`: residual semantic (direct eval/
  static-field `super`, `DisposableStack`/`AsyncDisposableStack`, strict
  async-dstr, using errors), RegExp simple folding/anchored optimization,
  ephemeron GC + symbol GC, CLI module mode, binary FS, SAB grow accounting,
  `console`/source maps/`HeapSnapshotJSON`, Intl plural/collation/
  `currencyDisplay:"name"`, inherited-property IC/shape epoch, and direct-stack
  call fast path. Full `run_tests.sh`, ES5.1 Test262 8087/8087 (15269/15269),
  and ES2015–ES2026 7306/7306 (14419/14419) are green.
- 2026-12-23 — post-C perf stages 1–4: dense fast-path Array methods,
  tombstones+MRU in `TJSPropertyMap`, lightweight `TJSRegExpResult`, and
  `opGetThisProp`/`opGetSlotProp`/`opGetSlotPropDyn` superinstructions. Full
  `run_tests.sh`, ES5 8087/8087, and ES2015–ES2026 7306/7306 are green;
  OrderBook ES5 median 8472 ticks/sec; opcode profile 52,955,762 → 47,492,184
  instructions.
- 2026-12-23 — post-C documentation synchronized: R-1a/R-1b are recorded as
  closed under ALG-3, stale "next C1"/"R-1 deferred" statements removed, and
  the canonical `Closed`/`Accepted debt`/`Out of scope` matrix added (§24.10).
  Stage D is not the next unblocked track; the unblocked remainder is post-C
  stabilization.

- 2026-12-24 — `R-01` and `R-02` closed (`docs/TEST262_REMEDIATION_PLAN.md`).
  R-01: all 82 crash runs from the full-run artifacts (44 files: 68 Access
  violation + 14 exit -11) were triaged into RegExp symbol methods (29 files),
  nil `AArgs` contract (2), shared `Handled` overwritten by `opInstanceOf` (1),
  re-entrant iterator helper (3), TCO for shadowed `eval` (4), JSON
  stringify/parse mutation and Proxy traversal (2), inline finally/IteratorClose
  handler suppression (1), Proxy `ToPrimitive` receiver/recursion (1), and
  missing catchable stack limit (1). Fixes: RegExp symbol receiver/undefined
  argument validation; `FEmptyArgs` normalization in `TJSVM.CallFunction`;
  dedicated `opInstanceOf` flag; `TJSIteratorHelper.Executing`; `opTailCall`
  distinguishes built-in `%eval%` from ordinary shadowed calls; JSON property
  key snapshots; cleanup suppression opcodes with PC-scoped regions; inherited
  `TJSProxy.DefaultValue`; `JSMaxCallDepth = 2000` with catchable `RangeError`;
  `opRenewLexScope` no longer overwrites `EnvStack` (fixed quadratic env-chain
  leak in nested `for (let)`). Targeted `run_full.py --only` rerun over all 44
  crash files: 0 `crash` (45 remaining assertion runs are semantic known
  failures). R-02: 14 `Invalid date/timestamp` process errors (7 files) fixed
  in `jsdate.pas` with Double component arithmetic, safe local conversion for
  year 0001/huge days without invalid FPC `DateUtils` ranges, `Date.UTC`
  TimeClip, and corrected local-offset sign in `MsToCivilParts`; all 7 files /
  14 runs pass. Regressions: `tests/cases/r01_crash_regressions.js`,
  `tests/cases/r02_date_overflow.js`. `run_tests.sh`, ES5.1 Test262
  8087/8087 (15269/15269), curated ES2015–ES2026 7306/7306 (14419/14419)
  green. Full Test262 was **not** rerun; the final full-run check remains stage 5.
- 2026-12-24 — `R-07`, first (largest actionable) cluster:
  `RangeError: regular expression too complex` in
  `regexp-unicode-property-escapes`/generated property tests (588 runs / 294
  files). Root cause: R-1a allocated a choice + continuation snapshot + frame
  per quantifier repetition; subjects of ~1–2.2M UTF-16 units hit
  `RegExpStackLimit = 1e6` and step overhead. General fix: in
  `jsregex.ExecProgram`, quantifiers over simple atoms
  (`rnChar/rnAny/rnClass/rnProperty`) are scanned linearly with one
  `ccSimpleQuant` backtrack point and a compact position list (greedy/lazy
  backtracking without per-character choices/continuations); patterns of the
  form `^<simple atom><quantifier>$` skip Pike and use the linear R-1a path.
  Targeted rerun of all 294 files (588 runs): 0 `regular expression too
  complex`; 578/588 passed within timeout 10s, the remaining 10 (8 files)
  passed with timeout 25s under host load (tests themselves ~5s, dominated by
  buildString). Regression: `tests/cases/regexp_large_quantifier.js`. Also
  synced `tests/modules_test.lpr` expectation for anonymous default export
  `name === "default"` (R-08). Full Test262 not run.
- 2026-12-24 — lazy resolution of unknown identifiers
  (`OnResolveUnknownIdentifier`, §15.2.1): public
  `TJSResolveUnknownIdentifierEvent = function(AEngine: TJSEngine; const
  AName: UnicodeString; out AValue: TJSValue): Boolean of object` and
  `TJSEngine.OnResolveUnknownIdentifier`. Chosen semantics: a missing
  identifier yields the ordinary `ReferenceError` (`typeof` yields
  `'undefined'` and invokes the hook); a successful result is materialized as
  an own global property with `writable/enumerable/configurable = true` (an
  existing property created by the callback is not overwritten; a
  non-extensible global does not cache the value); `Boolean + out TJSValue`
  contract with the `TJSEngine` context; `nil` on `True` means `undefined`;
  negative results and plain writes do not invoke the hook; `with`/TDZ/
  `globalThis.name`/`delete`/debug inspection also do not; dynamic-scope
  `TJSNameReference` is updated to the global environment (`RefGlobalEnv`).
  Inside `TJSHeap`: a `jsengine`-independent callback, a reentrancy flag and
  `TryResolveUnknownIdentifier`. Test `tests/lazy_identifier_test.lpr`; guide —
  `docs/USER_API_MANUAL.en.md` §13.
- 2026-12-24 — `R-07` actionable UCD aliases
  `Bidi_M`/`Bidi_Mirrored` and `CWKCF`/`Changes_When_NFKC_Casefolded`:
  `scripts/gen_unicode_regex.py` now reads `Bidi_Mirrored` from
  `extracted/DerivedBinaryProperties.txt` and
  `Changes_When_NFKC_Casefolded` from `DerivedNormalizationProps.txt` (only
  allowed ES names); `src/jsunicode.pas` regenerated (4 new sets/aliases).
  Regression: `tests/cases/regexp_property_aliases.js`. Targeted
  `--feature regexp-unicode-property-escapes` run: 681 files / 1362 runs —
  588 passed, 692 known-failure, 76 parse-error, 6 timeout, 0 crash;
  `Bidi_Mirrored.js`/`Changes_When_NFKC_Casefolded.js` no longer fail with
  `invalid property escape`, only UCD v17 assertion mismatches (documented);
  remaining parse-errors are emoji string properties and Unicode v17
  `Script=*` (documented). Full Test262 was not rerun after this micro-cluster
  (17:54 artifacts are before it: 76316 passed, 425 parse-error).
- 2026-12-24 — `R-07/global-lexical-env`: Script-goal top-level lexical
  bindings (`let`/`const`/`class`) now live in a persistent global lexical
  environment (declarative part of `FGlobalEnv`) instead of a one-shot child
  env: `jscompiler.CompileProgram` emits `opDeclareLet/Const` directly for the
  script goal (no `opPushLexScope`/`opPopScope`), while eval/module keep their
  rules; `TJSEnv.HasOwnLexicalBinding*` and global lexical/var/eval conflict
  checks added; per-engine isolation preserved. Regressions:
  `tests/cases/global_lexical_env.js`, `tests/global_lexical_env_test.lpr`.
  Targeted rerun of all 364 files (728 runs) previously failing with
  `ReferenceError: ... is not defined` from harness includes: 728 failed
  runtime → 632 passed, 96 failed (30 known-failure, 66 documented parse-error).
  Cluster deltas: class 654→652, resizable-arraybuffer 384→26,
  regexp-unicode-property-escapes known 688→568, regexp-v-flag 320→170.
  Full Test262 not rerun after the fix.
- 2026-12-24 — `R-07/derived-constructor (Iterator constructible)`:
  `FIteratorCtor`/`FAsyncIteratorCtor` in `jsstdlib.pas` now have
  `IsConstructor := True`; `IteratorConstructor`/`AsyncIteratorConstructor`
  are abstract (call without `new` or `NewTarget === Iterator`/`AsyncIterator`
  throws TypeError), while subclassing works and returns `this` (including
  explicit `super()`). Regression: `tests/cases/iterator_constructor.js`.
  Targeted rerun (200 files / 400 runs): 208 passed, 172 remaining
  known-failure (other iterator-helper semantics), 20 timeout (10 files with
  `get-next-method-only-once`/`exhaustion-does-not-call-return`, separate
  helper-next-refetch bug). `superCallOrder.js` (2 runs) is a separate root,
  untouched. Full Test262 not run.
- 2026-12-24 — `R-07/iterator-helpers hang (20 timeouts)`: sync iterator
  helpers and consumers use `GetIteratorDirect` semantics: `next` is read once
  when creating the helper/consumer (`TJSIteratorHelper.SourceNext`/
  `InnerNext`, `StepCachedIterator`) instead of on every step via
  `IteratorStepValue`; `IteratorHelperMethod` no longer rejects a non-callable
  `next` eagerly (`TypeError` occurs on the helper's first `next()`). Fixes
  hangs with getter `next` returning a fresh generator and
  `this-non-callable-next`. Regression:
  `tests/cases/iterator_helpers_cached_next.js`. Targeted 400-run
  derived-constructor rerun: 248 passed, 152 known-failure, 0 timeout (was
  208/172/20). `--feature iterator-helpers` (571 files / 1142 runs): 884
  passed, 258 known-failure, 0 timeout, 0 crash. Full Test262 not run.
- 2026-12-24 — `R-07/iterator-helpers validation order + close on validation
  failure`: callback/ToNumber(limit) and RangeError (NaN, >MAX_SAFE, negative)
  are validated before `GetIteratorDirect`; validation failure runs
  `CloseIteratorQuiet` (IteratorClose without reading `next`); consumers
  validate callbacks before reading `next`. Object-literal `__proto__: value`
  semantics implemented (Annex B/ES2015: `IsProtoSetter`, `opSetObjectProto`).
  Also helper completed state (`.return()`, abrupt `H.Done`, take exhaustion
  close), flatMap `GetIteratorFlattenable`, and drop without reading skipped
  values. Regressions: `tests/cases/iterator_helpers_validation.js`,
  `tests/cases/iterator_helpers_cached_next.js`. `--feature iterator-helpers`:
  1028 passed / 114 known-failure / 0 timeout / 0 crash (571 files / 1142
  runs). Full Test262 not run.
- 2026-12-25 — `R-07/Iterator.from + WrapForValidIterator +
  GetIteratorFlattenable`: implemented `GetIteratorFlattenable(obj,
  primitiveHandling)` (a primitive String is accepted only via
  `iterate-string-primitives`; null/undefined `@@iterator` falls back to the
  object itself; non-callable `@@iterator` and non-object results throw
  TypeError; `next` is read once), `GetValueProperty`/`TJSVM.GetPropertyValue`
  pass a primitive String receiver to getters via `GetWithReceiver` (the
  receiver stays a string, not a boxed object), and `Array.from` checks
  `@@iterator` on primitives too. `Iterator.from` returns the iterator itself
  when `OrdinaryHasInstance(%Iterator%, iterator)` (prototype walk via
  `GetPrototypeForTraversal`, including Proxy traps), otherwise creates a
  `TJSWrapForValidIterator` with `%WrapForValidIteratorPrototype%` (inherits
  `%IteratorPrototype%`): `next` calls the cached `next` with 0 args and
  returns the raw result; `return` dynamically reads
  `GetMethod(iterator, "return")`, yields `{done:true, value:undefined}` when
  missing, otherwise returns the raw call result with 0 args. Also in the
  same slice: `Error`/NativeError honor `newTarget.prototype` (`class X
  extends Error` works), `forEach`/`every`/`some`/`find`/`reduce` consumers
  perform IfAbruptCloseIterator preserving the original error,
  `Iterator.prototype.constructor` and `@@toStringTag` are accessors using
  `SetterThatIgnoresPrototypeProperties`, `Object.prototype.toString` derives
  builtinTag from internal slots (non-string tag ignored; Math/JSON gained
  `@@toStringTag`), and `ToPropertyDescriptor` reads fields in spec order
  (proxy observers). Regressions: `tests/cases/iterator_from.js`,
  `iterator_helpers_close.js`, `iterator_prototype_accessors.js`,
  `error_subclass.js`. Checks: `run_tests.sh` green; ES5.1 8087/8087
  (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419) with
  `--timeout 60`. `--feature iterator-helpers`: 1028/114 → **1142 passed /
  0 failed** (571 files / 1142 runs, 0 timeout, 0 crash;
  `tmp/repro/iter_helpers_feature10.*`). Full Test262 not run.
- 2026-12-25 — `R-07/dynamic-import triage (537 known-failure runs / 279
  files)`: fresh targeted `--feature dynamic-import` run (FPC 3.2.2, Test262
  `e4a5a93b463b02653ce963c58c9fabbfaec528d3`,
  `tmp/repro/dynamic_import_feature.*`): 593 passed, 537 known-failure, 46
  parse-error, 0 timeout, 0 crash; 381 excluded `feature-not-implemented`.
  Raw top: 202 `module not found: ./mo...`, 76 `./ev...`, 74 `./dy...`, 70
  `Test262Error Expected...`, 40 `negative-wrong-type:SyntaxError`, then tail
  groups. Verified partition (sum 537):
  1. **483 runs / 251 files** — non-module `--test262-harness` runner/CLI:
     `RunTest262File` (`JScript.lpr:137`) does not install
     `OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta` (unlike
     `RunTest262ModuleFile`), and `run_full.py:298-326` copies the test into
     `tests/.test262_tmp`; relative `./*_FIXTURE.js` files remain in the
     Test262 directory. All 483 have `async` (not `module`) flags, fixtures
     exist relative to the original test; includes 409 `module not found`, 64
     `catch/*eval-rqstd-abrupt*`, 4 `for-await-resolution-and-error*`, 2
     `import-errored-module`, 2 `import-fulfilled-member-of-errored-cycle`, 2
     `top-level-await/dynamic-import-of-waiting-module`. **actionable
     (runner/CLI), M**; residual semantics may surface once the loader is
     enabled.
  2. **40 runs / 21 files** — parser: `ParseNewExpression`
     (`jsparser.pas:3744-3754`) only checks
     `Callee.Kind = nkImportExpression`; in `new import('').prop` the member
     chain yields `nkMemberExpression`, so the invalid ImportCall in a
     new-callee slips through. **actionable, S**.
  3. **14 runs / 7 files** — dynamic import options/import attributes:
     `RunDynamicImportJob` (`jsmodules.pas:2385-2410`) processes options in a
     microtask, treats `null` as absent, reads only `.with.type` via `Get`
     (instead of synchronous EvaluateImportCall +
     EnumerableOwnPropertyNames), and validates neither all keys nor values;
     `DynamicImport` (`jsmodules.pas:2512-2547`) defers options. **actionable,
     M**.
  Outside 537: **46 parse-error / 24 files** — 44 trailing-comma-second (23
  files: parser rejects a comma after the second import argument) and 2
  `in` in for-init (1 file: `FInAllowed=False` leaks into import args despite
  the grammar requiring `+In`). Full Test262 not run; fixes not started.
- 2026-12-25 — `R-07/dynamic-import runner fix + parser/parse-error
  closeout`: the non-module Test262 harness now installs the local file loader
  (`OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta`) and evaluates the
  source with the original Test262 test as referrer (`RunTest262File` with an
  optional 4th CLI referrer argument; `run_full.py` passes `str(test_path)`),
  while `jscompiler.pas:1922` sets `ModuleSpecifier := FSourceName` for script
  code too (otherwise relative dynamic imports resolved from cwd). Parser
  fixes: `HasUnparenthesizedImportCall` rejects `new import(...).member`;
  import arguments temporarily set `FInAllowed := True` (grammar `+In`) and
  accept a trailing comma after the second argument. Regression:
  `tests/cases/dynamic_import_syntax.js`. Minimal repro
  `assignment-expression/additive-expr.js`: before —
  `module not found: ./module-code_FIXTURE.js` (2/2 fail), after — 2/2 pass.
  Module-goal: 712/712. `--feature dynamic-import`: 593 pass / 537 known /
  46 parse-error → after runner fix 1070 / 60 / 46 → after parser fix
  **1156 pass / 20 known-failure / 0 parse-error / 0 timeout / 0 crash**
  (630 files / 1176 runs, 381 excluded;
  `tmp/repro/dynamic_import_parser.*`). Remaining 20 / 10 files:
  14 options/7 (import attributes — not fixed), 2
  `for-await-resolution-and-error-agen-yield` (`yield import(...)` value in an
  async generator is not unwrapped/awaited before the next result), 2
  `import-fulfilled-member-of-errored-cycle` (cycle-root evaluation error not
  propagated on the later import of C), 2 `usage-from-eval` (direct eval is
  compiled with sourceName `<eval>`, so dynamic import resolves from cwd).
  Checks: `run_tests.sh` green; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) with `--timeout 60`. Full Test262 not
  run.
- 2026-12-25 — `R-07/dynamic-import closeout (0 known-failure)`:
  options/import attributes moved from the microtask into synchronous
  `DynamicImport`/`ParseDynamicImportOptions` (`jsmodules.pas`): `undefined`
  means absent options, `null` and other primitives reject the Promise with
  TypeError; `Get(options, "with")` and `EnumerableOwnPropertyNames` (own
  enumerable string keys, one descriptor per key) run synchronously, all
  values must be strings, and getter/ownKeys errors reject the Promise with
  the original thrown value; `TJSImportJob.ModuleType` stores the computed
  type. Direct eval keeps sourceName `<eval>` but inherits the caller
  script/module `ModuleSpecifier` (`TJSCompiler` optional `AModuleReferrer`,
  `EvalInEnvEx`/`DirectEval`), so eval dynamic import resolves from the
  referrer. Async generator yield now awaits its value
  (`TJSAsyncGenerator.AwaitingYield`, `StartAsyncGeneratorYieldAwait`), and a
  rejected yield resumes a throw at the yield point. `StartEvaluation` for a
  `jmsEvaluated` member of an errored cycle redirects to `CycleRoot` and
  rejects with its `EvalErrorValue`. Regression:
  `tests/cases/dynamic_import_options.js`. Checks: `--feature dynamic-import`
  **1176/1176 pass** (630 files / 1176 runs, 0 known, 0 parse-error, 0
  timeout, 0 crash; `tmp/repro/dynamic_import_zero.*`); 7 option files via
  `--only`: 14/14 pass; module-goal 712/712; `run_tests.sh` green; ES5.1
  8087/8087 (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419) with
  `--timeout 60`. Milestone: iterator-helpers 0, module-goal 0,
  dynamic-import 0, regexp-modifiers 460/460 runs. Full Test262 not run.
- 2026-12-25 — `R-07/class re-triage (fresh --feature class)`: 4842 files /
  9538 runs: 8746 passed, **614 known-failure / 307 files**, **178
  parse-error / 89 files**, 0 timeout, 0 crash, 77 excluded. The class-only
  partition matches rep7: **602 runs / 301 files** (20 subcauses:
  ContainsArguments 120/60, Expected TypeError 112/56, duplicate private names
  56/28, other syntax early errors 48/24, special/static method names 44/22,
  property order/own keys 40/20, escaped keywords 32/16, Expected SyntaxError
  24/12, private token escapes 20/10, static private ctor 20/10, invalid
  ident escapes 16/8, Expected Test262Error 14/7, ASI fields 12/6, other
  assertion 10/5, private getter/setter 8/4, private/super access 8/4, static
  field propname 8/4, heritage arrow/array 4/2, private field destructuring
  4/2, private brand/eval order 2/1). Cross-feature remainder 12/6:
  String.replaceAll 4/2, using name inference 4/2, Object subclass 2/1,
  destructuring pattern 2/1; derived-constructor 38/19 and global-lexical
  proxy-class 2/1 are gone. `class extends Error` did not change the
  class-feature known-failure count. Parse-error 178/89 is a separate category
  (R-05/R-06): new.target context 24, private name #m undefined 24, reserved
  word strict 32, expected property name 20, etc. Full Test262 not run.
- 2026-12-25 — `R-07/class ContainsArguments` (120 field-initializer runs +
  24 direct-eval runs = 144): added `JSHasArguments` to `jsast.pas`
  (IdentifierReference `arguments`; ordinary function forms are a boundary,
  arrows and computed class keys/field initializers are traversed; binding
  names are not counted); `ParseClassElement` checks field initializers
  (public/private/static) and static blocks; computed field keys are not
  checked (`arguments` in a key is allowed). `TJSFunctionProto`/`TJSCompiler`
  gained `InClassFieldInitializer`, inherited only by arrow functions;
  `DirectEval` passes the context to `EvalInEnvEx`, which rejects direct eval
  in a field/static initializer with SyntaxError when `JSHasArguments`.
  Regression: `tests/cases/class_field_arguments.js`. `--feature class`:
  614 / 307 known-failure → **470 / 235** (`class-only 458/229`, cross 12/6),
  parse-error unchanged 178/89, 0 timeout/crash
  (`tmp/repro/class_after_contains.*`). Parse-error 178/89 overlap with class
  known-failure files = 0; by area: escaped/ASI class fields/methods 84/42
  (yes), escaped reserved-word method names 32/16 (yes), private names
  environment 32/16 (yes), new.target direct eval 24/12 (yes, sibling of
  ContainsArguments in Additional Early Error Rules for Eval Inside
  Initializer), delete super property 6/3 (yes, super property/early errors).
  Checks: `run_tests.sh` green; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419). Full Test262 not run.
- 2026-12-25 — `R-07/class Expected TypeError closeout`: all 112/56 Expected
  TypeError runs are closed; `--feature class`: 470/235 known-failure →
  **340/170** (130/65 fixed: 112 Expected TypeError, 14 computed-name
  coercion, 2 private runtime, 2 assertion), parse-error 178/89 → **170/85**
  (4 files with private names in computed properties), 0 timeout/crash, 9028
  passed (`tmp/repro/class_after_typeerror_final.*`). Implemented: per-class-
  evaluation runtime private prefix (`opNewPrivatePrefix`) and hidden lexical
  key/brand variables; computed property names are evaluated in declaration
  order after heritage and coerced once via `ToPropertyKey`; private
  field/method/accessor use dedicated operations (`opPrivateFieldAdd`,
  `opPrivateMethodDefine`/`GetterDefine`/`SetterDefine`); `EmitPrivateGet/Put`
  select field/method/accessor semantics via `PrivateKind`; private
  get/put/access enforce brand, reject proxies, missing getter/setter, method
  writes and duplicates; `opInitClass` checks `IsConstructor(superclass)`
  before prototype lookup; the default derived constructor initializes fields
  on the object returned by `super()`. Class constructor `prototype` is now
  non-writable (`MakeConstructor(F,false)`). `TJSStdlib.MarkRoots` roots the
  internal iterator-helper/wrapper/async-helper/disposable prototypes (fixed
  a real GC root defect exposed by `sab_w5_test`). Regression:
  `tests/cases/class_evaluation_errors.js` (+ `.expected`);
  `async_generator.expected` now follows the spec/Node order after the earlier
  await-yield fix; `modules_test` expects the script referrer to be the source
  name. Checks: `run_tests.sh` green; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) with `--timeout 60`. Full Test262 not
  run. Next: consolidated parser early errors (~346).
- 2026-12-25 — `R-07/parser cluster 1a (escapes)` closed: `--feature class`
  340/170 → **200/138** (140 known-failure runs / 70 files and 32 parse-error
  runs / 16 files fixed); 0 timeout/crash, 9200 passed
  (`tmp/repro/class_parser1a_final.*`). `jslexer.pas`: `#` is no longer an
  IdentifierStart; a literal `#` starts a PrivateName while escaped `\u0023`
  and ZWJ/ZWNJ in IdentifierStart are rejected; escapes are validated against
  jsunicode `ID_Start`/`ID_Continue` (ZWNJ/ZWJ only in IdentifierPart;
  code points unassigned in UCD 15.1 are accepted for Unicode 16/17).
  `jsparser.pas`/`jsast.pas`: `TJSFunctionNode.IsMethod` excludes
  method/accessor property names from strict name checks (escaped
  reserved-word method names are allowed); early errors: non-static
  constructor cannot be async/generator/get/set, static element cannot be
  `prototype`, private name cannot be `#constructor`, static field cannot be
  `constructor`/`prototype`. Private whitespace, escaped `#`, static private
  constructor and static field propname early errors also closed. Regression:
  `tests/cases/class_parser_escapes.js` (+ `.expected`). Checks:
  `run_tests.sh` green; ES5.1 8087/8087 (15269/15269); curated ES2015–ES2026
  7306/7306 (14419/14419) with `--timeout 60`. Full Test262 not run. MarkRoots
  P1 audit: MarkRoots work is recorded in the 2026-12-25 `MarkRoots P1 closed`
  entry below.
- 2026-12-25 — `MarkRoots P1 closed`: added `TJSCollections.MarkRoots`
  (FMapPrototype/FSetPrototype/FWeakMapPrototype/FWeakSetPrototype),
  `TJSIntlSupport.MarkRoots` (NumberFormat/DateTimeFormat/Collator/PluralRules
  prototypes), `TJSTypedArrays.MarkRoots` (ArrayBuffer/SharedArrayBuffer/
  DataView/TypedArray prototypes, TypedArray ctor and FPrototypes/
  FConstructors); wired into `TJSEngine.MarkExtraRoots`. Regression in
  `tests/gc_test.lpr`: delete Map/Set/WeakMap/WeakSet/Intl/SharedArrayBuffer
  globals + CollectGarbage, then Map.groupBy/Intl/SAB. `sab_w5_test` green.
- 2026-12-25 — `R-07/parser cluster 1b (ASI/escaped fields)` closed:
  `--feature class` 200/138 → **124/62** (76 known-failure runs / 38 files,
  76 parse-error / 38; 152 runs / 76 files fixed), 0 timeout/crash, 9352
  passed (`tmp/repro/class_parser1b.*`). `jsparser.pas`: contextual
  `static`/`get`/`set` require no `HasEscape`; `get`/`set` is an accessor only
  before a ClassElementName (otherwise field/method, including
  `get\n*a(){}`); class fields require `;`, `}` or newline-before (same-line
  ASI errors). Regression: `tests/cases/class_parser_asi_fields.js` (+
  `.expected`). Checks: `run_tests.sh` green; ES5.1 8087/8087 (15269/15269);
  curated ES2015–ES2026 7306/7306 (14419/14419) with `--timeout 60`. Full
  Test262 not run. Remaining parser: 84 negative-wrong-type + 62 parse-error
  (duplicate private names 56, new.target eval 24, private direct-eval
  visibility 24, private names/object early errors 12, static field semantics
  8, private/super 8, super property 6, heritage array 4, private field
  destructuring 4).

- 2026-12-25 — `R-07/class remainder closed`: `--feature class` **124/62 →
  0/0**, **4842/4842 files, 9538/9538 runs passed**, 77 excluded (62
  feature-not-implemented + 15 host-required), 0 known/parse/timeout/crash
  (`tmp/repro/class_closed.*`). Milestone: **class 0, iterator-helpers 0,
  module-goal 0, dynamic-import 0, regexp-modifiers 230/230**. Closed:
  duplicate private names; new.target/direct-eval and private mappings with
  kinds (field/method/accessor); private direct-eval visibility; private
  names in object literals/binding patterns; private/super access; heritage
  arrow; `static`/ASI class fields; public field DefineOwnProperty (frozen/
  super setter/static computed `prototype`); computed Symbol keys; super
  property null-proto/uninitialized-this and `delete super.x` (ReferenceError);
  proxy private fields/accessors/methods via the direct property map;
  `__lookupGetter__`/`__lookupSetter__`; Object subclass constructor arg;
  using/await-using class name inference; RegExp subclass prototype and
  `Symbol.replace`/replaceAll flags/`$)` literal; parenthesized arrow
  patterns vs destructuring early errors. Regression:
  `tests/cases/class_remainder.js` (+ `.expected`).
- 2026-12-25 — `timeout investigation (rep4 76 → current 56)`: historical
  full report was overwritten by later single-test runs; used the fresh
  full artifact (56 timeout = 76 rep4 − 20
  iterator-helpers hangs fixed earlier). 28 files / 56 runs tested at
  `--timeout 60`: 7 files / 14 runs fixed (Array concat overflow → 4.1s; 3×
  RegExp CharacterClassEscapes → ~11s; String/replace-math → 8.9s;
  TypedArray sort_large_countingsort → 47.5s; WeakMap deep chain → pass);
  11 files / 22 runs passed/known-failure (<60, slow/false: copyWithin
  detached 3, decodeURI 2, Date dst 1/8, JSON mega-array, unicode-class-braced
  known, TypedArray element-setting/sort_modifications, regress-610026);
  10 files / 20 runs remain slow-heavy (3 property-escapes generated Unicode17
  — 2 known-failure ~56s, Unified_Ideograph >60s; 7 Date dst exhaustive
  >60s; not DoS hangs, documented as heavy). P0 fixes: Array concat max-safe
  check; RegExp single-simple-atom fast path; ExpandReplacement RangeError
  guard (64 MiB); TypedArray sort mergesort; hash-index lookup for
  Map/Set/WeakMap/WeakSet. Checks: `run_tests.sh` green; ES5 8087/8087
  (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419); full Test262
  not run. Next: full Test262 (~20 min) for tail and regexp-v-flag triage.

- 2026-12-26 — `full Test262 closeout + GC async-from-sync P1 + Symbol family S + spread M`:
  - Full Test262 (`--timeout 40`): **79312 passed / 5282 failed** (93.76% of
    selected, 41300/44313 files), timeout **31** (56 → 31 after P0 fixes),
    class 0. `harness-limitation: 72 → 0` was not a runner regression but an
    artifact of a parallel `JScript` rebuild at 18:55; lesson: never run
    `compile.sh` in parallel with a full Test262 run.
  - GC P1: `TJSAsyncFromSyncState.TraceChildren` now traces `AwaitPromise`
    (`src/jsvm.pas`); auditing `TraceChildren` in `jsvm.pas`/`jspromise.pas`/
    `jsstdlib.pas` found no other missing Promise fields. Regression in
    `tests/gc_test.lpr` (async-from-sync `for await` + GC). Checks:
    `run_tests.sh`, `gc_test`, `sab_w5_test` green; ES5.1 8087/8087
    (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419) with
    `--timeout 60` (at `--timeout 40`: 7303/7306 due to 3 known slow
    `TypedArray/copyWithin/*detached*` files).
  - Symbol family S: `GetMethodValue` for String `replace`/`match`/`search`/
    `split`/`replaceAll`/`matchAll` (null/undefined means absent,
    non-callable → TypeError, primitive receiver via GetV);
    `Date.prototype[@@toPrimitive]` + base ToPrimitive (Date no longer
    bypasses `@@toPrimitive` or user `valueOf`/`toString`), plus the Date
    constructor (ToPrimitive(default) for object arguments) and generic
    `Date.prototype.toJSON`; built-in iterator
    identity/names (`Array.prototype[@@iterator] === Array.prototype.values`,
    `String.prototype[@@iterator]` name `[Symbol.iterator]`, RegExp @@ methods
    names `[Symbol.*]`, arguments @@iterator uses the shared intrinsic).
    Regressions: `tests/cases/symbol_getmethod.js`, `date_to_primitive.js`,
    `builtin_iterator_identity.js`. `Symbol.prototype[@@toPrimitive]` remains
    spec-correct: hint is ignored and the symbol is returned (Test262
    `staging/sm/Symbol/toPrimitive.js`); the rep21 suggestion
    `hint="string"` → SymbolDescriptiveString was not applied.
  - Spread M: `opArraySpread`/`ExpandArgs` use the iterator protocol for all
    values except a real Array with the unmodified built-in `@@iterator`
    (new `TJSHeap.ArrayIteratorFunction`); string spread goes through the
    String iterator (code points); array-like fallback removed. Regression
    `tests/cases/spread_iterator_protocol.js`; `spread.js` updated to an
    iterable object.
  - Targeted Symbol* runs (15 features) are in `tmp/repro/symbol_features/*`;
    after the Date constructor/toJSON fix `--feature Symbol.toPrimitive` is
    412/434 passed (22 known-failure, Date tests green).
    Next-session map: RegExp @@ delegation L (~324 runs) as a separate session
    after S/M; async/generators L roots (rep22: Promise assimilation, async
    iterator record/cached next, IteratorClose in async, yield* throw) after
    Symbol family. Full Test262 was not run in this session.
- 2026-12-26 — `R-07 Symbol family L: RegExp @@ delegation closed`:
  - `jsregex.pas` implements `RegExp.prototype[@@match/@@replace/@@matchAll/
    @@split/@@search]` per spec via shared `RegExpExecValue`,
    `GetSubstitution`, `SpeciesConstructor`, `AdvanceStringIndex`, and
    `RegExp String Iterator`; the delete/restore `SymbolStringCallback`/
    `InternalReplace` hack was removed. The `RegExp` constructor uses
    `IsRegExp`/internal source/flags and returns the input RegExp only when
    `constructor` matches; `RegExp.prototype.toString` reads source/flags via
    Get; `RegExpExecArray` builds elements through CreateDataProperty without
    Array.prototype setters; Annex B `compile` reinitializes atomically.
    Unicode search never starts inside a surrogate pair; `{`/`}` and invalid
    decimal backreferences in Unicode mode are SyntaxError.
  - `jsstdlib.pas` String `match/search/matchAll/replace/replaceAll/split`
    look up @@ methods only on Objects before ToString(this), pass the
    original thisValue, and fall back to RegExpCreate + Invoke; flags/ToString
    checks reject Symbols.
  - Targeted `--feature`: `Symbol.match` 172/172, `Symbol.replace` 188/188,
    `Symbol.matchAll` 122/122, `Symbol.split` 108/108, `Symbol.search` 70/70
    runs (0 failed); `annexB/.../compile` 23/23 files. Regressions:
    `regexp_symbol_match.js`, `regexp_symbol_replace.js`,
    `regexp_symbol_matchall.js`, `regexp_symbol_split.js`,
    `regexp_symbol_search.js`, `regexp_compile.js`.
  - Checks: `run_tests.sh` green; ES5.1 8087/8087 (15269/15269); curated
    ES2015–ES2026 7306/7306 (14419/14419) with `--timeout 60`. Full Test262
    was not run — milestone after Symbol family.
    `Symbol.prototype[@@toPrimitive]` remains spec-correct (hint ignored);
    next track is async/generators L roots from rep22.

- 2026-12-26 — `R-07 named/v S/M fixes + full Test262 13:39`:
  - Full Test262 (26 Dec, 13:19→13:39, manual run): **79873 passed / 4721
    failed** (94.4% of selected, 41582/44313 files = 93.8%), +561 passed since
    08:45. Symbol family: `Symbol` 122→90, `species` 128→82, `iterator`
    78→62; `replace`/`match`/`matchAll`/`split`/`toPrimitive` left the
    top-20 (were 98/92/68/56/60). RegExp @@ delegation is closed.
  - `v` syntax: `ParseClassVSet` validates `ClassSetReservedDoublePunctuator`
    (ES2024 list, except the `&&`/`--` operators), raw
    `ClassSetSyntaxCharacter` and invalid `\q` characters; `ParseEscape`
    rejects `\q` without `{` in `u/v`; `ParseQString`/`ReadClassChar` reject
    raw `]`, `[`, `{`, `}`, `/`, `|`, `-`, `(`. `\q{...}` remains an ordinary
    ClassSetOperand; negated multi-char/empty `\q` stays an early error.
    Regressions: `regexp_v_double_punctuators.js`, `regexp_q_without_brace.js`.
  - `v` folding: `MatchClass` chooses the longest string by code points
    (`StringCodePointCount`), not UTF-16 units. Regression
    `regexp_v_q_length.js`.
  - Named groups: pre-scan `CollectNamedGroupNames` adds only valid
    `RegExpIdentifierName`; Annex B `\k` fallback (`\k<a>` without named
    groups is literal) is preserved, invalid/unknown with named groups and in
    `u` is a SyntaxError. Regression `regexp_named_group_edges.js`.
  - Replace: the `String.prototype.replace` fallback without `@@replace` now
    does spec string search (RegExp ToString), not regex fallback;
    `ExpandReplacement`/`MakeReplacement` are replaced by the unified
    `GetSubstitutionValue` (functional replacer without `groups` for a string,
    Symbol-checked result, ToString(replaceValue) before search). Regression
    `regexp_replace_substitution.js`.
  - `\P`+`i`: standalone `PropertyMatch` for `v` uses the complement of the
    case-fold closure (matching `[^\p]`/`\P` in a v class); `u` keeps the
    raw-complement/canonicalize behavior. Regression
    `regexp_property_negated_fold.js`. Also the `RegExp.prototype.unicodeSets`
    getter throws TypeError for objects without `[[OriginalFlags]]`.
  - Checks: `run_tests.sh` green; ES5.1 8087/8087 (15269/15269); curated
    ES2015–ES2026 7306/7306 (14419/14419) with `--timeout 60`. Targeted
    `--feature regexp-v-flag`: 190/380 runs passed; remaining failures are
    emoji string properties (accepted debt) and negative-parse regex-literal
    tests (early validation of v patterns in lexer/parser). Full Test262 was
    not rerun after these fixes.
  - rep25 map (`tmp/repro/regexp_named_v_analysis.md`) accepted; v-lexer
    `InClass` proper model and async/generators (rep22) are separate sessions.

- 2026-12-28 — `rep48–rep51: full Test262 baseline, Node runner, 9 in-scope + IsHTMLDDA, final verification`:
  - rep48: full JScript baseline on Test262 commit
    `e4a5a93b463b02653ce963c58c9fabbfaec528d3` (`--include-all --jobs 16
    --timeout 300`): **86 102 passed / 17 650 failed / 0 timeout / 0 crash /
    103 752 runs**, 294 fixtures excluded; `run_full.py` gained `--include-all`.
    External engines without the official `tools/run-tests.py` were not run.
  - rep49: official `test262-harness@10.0.0` installed locally in
    `tmp/repro/npm_runner`; Node.js v18.19.1 raw 80 353 / 24 240 / 104 593
    (76.82%), common subset 80 117 / 23 635 / 103 752 (77.22%); QuickJS
    2021-03-27 skipped (eshost qjs incompatibility: `-N`/`$262`).
    `missing_vs_node`: 665 paths / 1297 failed runs; `$262.createRealm` 446,
    `$262.IsHTMLDDA` 32, Intl 778, UCD 0.
  - rep50: 9 in-scope runs closed (CR/CRLF `Function.prototype.toString` — 4;
    logical assignment early SyntaxError — 5), `$262.IsHTMLDDA` 84/84
    (54 previously failed runs), `$262.createRealm` STOP B0 → `manual_review`
    (284 files / 446 runs; multi-realm `TJSRealm` refactor, L). 14 feature
    slices — 0 regressions; `run_tests.sh` green.
  - rep51: final full run (2026-12-28 10:05→10:15 UTC, 634.9 s,
    `--include-all --jobs 16 --timeout 300`, FPC 3.2.2): **86 165 passed /
    17 587 failed / 103 752 runs = 83.049%**, timeout 0, crash 0, parse-error
    581, 294 fixtures; categories `passed 86 165, known-failure 17 006,
    parse-error 581`. Delta to rep48: +63 passed / −63 failed (9 + 54),
    0 regressions. `$262.createRealm` remains 446 failed / 231 missing path.
    Artifacts `tmp/repro/full_after_scope.*`, report `bugs/rep51.txt`; no git,
    no Test262/harness changes.
  - 2026-12-28 — documentation audit: Russian primary docs synchronized with
    the full baseline, `IsHTMLDDA` removed from host-required, `createRealm`
    recorded as a planned separate session; English derivatives synchronized
    for the affected sections.
  - Backfilled journal entries (English translation of the Russian entries for 2026-12-18/22/24/27/28):
    - 2026-12-18 — RegExp robustness debt recorded: the recursive
      continuation matcher can overflow the native stack on long subjects;
      stage R-1 was moved to the checklist (§19/§24.5) and requires analysis
      of options (explicit-stack is only a preliminary candidate) plus
      per-engine depth/step limits. Implementation was deferred until after
      the roadmap; tests and benchmark numbers were unchanged.
    - 2026-12-22 — `TJSEngineRunner` implemented (`src/jsenginerunner.pas`):
      separate thread, inbox/outbox, `rrText`/`rrClone`/`rrBoth`, `Cancel`/
      `Pause`/debug commands, modules/top-level await, deferred/timers,
      `OnOutput`; atomic cancel/pause flags in `jsvm.pas`/`jsdebug.pas`;
      test `tests/threaded_runner_test.lpr`. Closed §22.2 item 4: added
      `scripts/fuzz_compare.py` (differential vs Node), regressions
      `tests/cases/differential_regressions.js`, `MemoryLimit` checks with
      deferred/worker in `tests/memory_test.lpr`; also fixed
      `String.prototype.at`, negative `Array.prototype.slice` bounds and
      `split` with an empty RegExp/subject.
    - 2026-12-22 — Intl decision: full CLDR is not on the plan. Added built-in
      `tr-TR` (numbers/dates/percent `%42`/TRY `₺`/cardinal plural),
      `TJSEngine.RegisterIntlLocale` + `TJSIntlLocaleParams`/
      `DefaultIntlLocaleParams`, `TJSEngine.IntlDefaultLocale` (per-engine
      exact→language→default→en-US fallback), practical JS options
      (`numberingSystem`, `currencyDisplay`, `signDisplay`, `calendar`,
      `hourCycle`, `timeZone`, `usage`, `caseFirst`, `collation`, `numeric`).
      Tests `intl_tr`, `intl_be`, `intl_options`, `intl_programmatic_test`;
      docs USER_API_MANUAL §7.5.1–7.5.4.
    - 2026-12-22 — built-in `be-BY` locale added: NBSP grouping, decimal comma,
      `%` with a space, `BYN`=`Br`, `DD.MM.YYYY` date, 24-hour time, cardinal
      one/few/many/other and ordinal few/other; generator
      `scripts/gen_intl_data.py` updated; test `intl_be.js`.
    - 2026-12-24 — `R-07/derived-constructor (Iterator constructible)`:
      `FIteratorCtor` and `FAsyncIteratorCtor` in `jsstdlib.pas` are now
      `IsConstructor := True`; `IteratorConstructor`/`AsyncIteratorConstructor`
      are abstract (calling without `new` or with `NewTarget === Iterator`/
      `AsyncIterator` throws `TypeError`), subclassing
      (`class X extends Iterator {}`) works and returns `this` (including an
      explicit `super()`). Regression `tests/cases/iterator_constructor.js`.
      Targeted derived-constructor run (200 files / 400 runs): 208 passed,
      172 known-failure (other iterator-helper semantics), 20 timeouts
      (`get-next-method-only-once`/`exhaustion-does-not-call-return` — helpers
      re-read `next`; separate bug). `staging/sm/class/superCallOrder.js`
      (2 runs) is a separate root. `run_tests.sh`, ES5.1 8087/8087
      (15269/15269), curated ES2015–ES2026 7306/7306 (14419/14419) green;
      full Test262 not run.
    - 2026-12-24 — `R-07/iterator-helpers hang (20 timeouts)`: sync iterator
      helpers and consumers (`toArray`/`forEach`/`some`/`every`/`find`/`reduce`)
      moved to `GetIteratorDirect` semantics: `next` is read once when the
      helper/consumer is created (`TJSIteratorHelper.SourceNext`/`InnerNext`,
      `StepCachedIterator`), not on every step; `IteratorHelperMethod` no
      longer pre-checks callable `next` — `TypeError` occurs on the first
      `next()` of the helper. Regression
      `tests/cases/iterator_helpers_cached_next.js`. Targeted 400 runs:
      248 passed, 152 known-failure, 0 timeout (was 208/172/20);
      `--feature iterator-helpers` (571 files / 1142 runs): 884 passed,
      258 known-failure, 0 timeout, 0 crash; full Test262 not run.
    - 2026-12-24 — `R-07/iterator-helpers validation order + close on
      validation failure`: `IteratorHelperMethod` validates callback/
      `ToNumber(limit)` and `RangeError` (NaN, > `MAX_SAFE_INTEGER`, negative)
      before `GetIteratorDirect` and calls `CloseIteratorQuiet` on validation
      failure; `IteratorConsumeMethod` validates callback before reading
      `next`; `take`/`drop` check Infinity/NaN/>MAX_SAFE/negative. Also
      implemented object-literal `__proto__: value` semantics
      (`IsProtoSetter`, `opSetObjectProto`, object/null only), helper completed
      state (`H.Done` on abrupt, `.return()` on helper prototype,
      `IteratorClose` on callback throw/inner step, take exhaustion close),
      `flatMap` `GetIteratorFlattenable`, `drop` skipping values. Regressions
      `iterator_helpers_validation.js`, `iterator_helpers_cached_next.js`;
      `--feature iterator-helpers` 1028 passed / 114 known-failure, 0
      timeout/crash; full Test262 not run.
    - 2026-12-27 — `R-07/Proxy cluster (JSJSON, Array-like, with-env,
      invariants)`: `--feature Proxy` 782/810 → 810/810 runs, 0 failed (417
      files; 62 excluded: 38 host-required, 24 feature-not-implemented).
      `jsjson.pas`: proxy-aware `IsArray` (virtual `IsArrayObject` with
      revoked check/recursion), `LengthOfArrayLike`
      (`ToLength(Get(obj,"length"))`), observable
      `Get`/`CollectOwnKeys`/`GetOwnProperty`/`DefineDataPropertyEx`/
      `DeleteProperty`; array branches moved from `TJSArray` to generic
      `TJSObject`. `jsstdlib.pas`: `EffectiveArrayLikeLength` not applied to
      proxies; proxy Array methods use `ArrayLikeToLength`; `flat`/`flatMap`
      check `IsArrayObject` on proxies/nested; `Array.from` reads `@@iterator`
      once and caches `next`; `DefineOneProperty` reads ToPropertyDescriptor in
      spec order without an extra `GetOwnProperty`; `ObjectGetOwnPropertyNames`
      and `getPrototypeOf`/Reflect use MOP without double observable reads;
      reverse follows Has/Get and Delete/Set order. `jscore.pas`: Object
      Environment Record performs mandatory `HasProperty` in
      `GetBindingValue`/`SetMutableBinding`; generic `ArrayIteratorNext` uses
      `Get` without `HasProperty`; strict functions no longer have own poison
      caller/arguments (kept on `Function.prototype`);
      `CheckFunctionRealm`/`GetPrototypeFromConstructor` helpers.
      `jsproxy.pas`: `IsArrayObject`/`CheckFunctionRealm` with `State.Check`
      and recursion (including `TJSProxyFunction`), proxy ClassName = `Object`,
      descriptor invariants for enumerable/kind/accessor SameValue, ownKeys via
      `CollectOwnKeys` target and ToLength, Set accepts SameValue for
      non-configurable non-writable data. `jsbuiltins.pas`: Object/Array/Error
      use `GetPrototypeFromConstructor`; `Object.prototype.toString` computes
      IsArray before `Get(@@toStringTag)`; `__proto__` getter reads
      VisiblePrototype once. `jsvm.pas`: `ConstructFunction` uses
      `GetPrototypeFromConstructor`/CheckFunctionRealm for non-defer and checks
      realm after deferred constructors; `opInitClass` validates `protoParent`
      (Object/Null, otherwise TypeError) for `class extends Proxy`. Adjacent
      proxy files (11): 21 failed runs → 2 remaining (all implemented
      constructors pass; actual `Intl.RelativeTimeFormat` state — §15.81),
      other 10 files/19 runs green. `run_tests.sh` green; full Test262 not run.
    - 2026-12-27 — `R-07/resizable-arraybuffer cluster`: `--feature
      resizable-arraybuffer` 912/954 → 954/954 runs (477 files; 3 excluded
      feature-not-implemented). `jsstdlib.pas`: `Array.prototype.lastIndexOf`
      handles negative `fromIndex` (`len + fromIndex`); `toLocaleString` gets
      the method via `GetValueProperty` for primitive receivers.
      `jsatomics.pas`: `CallIntegerArray` checks `IsOutOfBounds`
      (ValidateTypedArray); `IndexArg` captures length before index coercion;
      added `RevalidateAccess` after coercion for load/store/RMW/wait (OOB
      fixed-length → TypeError, index beyond current length → RangeError);
      `notify` uses a length snapshot without revalidation. `jstypedarray.pas`:
      `TJSTypedArray.PreventExtensions` rejects preventExtensions for views on
      resizable ArrayBuffer and length-tracking views on growable
      SharedArrayBuffer; `MaterializeIndex` uses `DefineDataPropertyDirect` so
      the internal index cache works after `PreventExtensions`. Adjacent
      slices: SharedArrayBuffer 674→680/680, ArrayBuffer 528→552/552,
      TypedArray 4689/31→4719 passed / 1 known-failure. `run_tests.sh` green;
      full Test262 not run.
    - 2026-12-27 — `R-07/explicit-resource-management cluster`: `--feature
      explicit-resource-management` 903/941 → 941/941 runs (480 files; 8
      excluded host-required). `jsstdlib.pas`: added
      `%IteratorPrototype%[@@dispose]` (`IteratorDispose`: `GetMethod(this,
      "return")`, call with `this=iterator`, result ignored; name
      `"[Symbol.dispose]"`, length 0, writable/configurable);
      `SuppressedErrorConstructor` uses `GetPrototypeFromConstructor`;
      `TJSDisposableEntry` gained `AwaitResult`, `ResolveDisposableMethod`
      distinguishes `@@asyncDispose`/sync fallback, `ContinueAsyncDisposable`
      does not await a sync-fallback result. `jscompiler.pas`: `opUsingCheck`
      gets a hint operand (sync/async), hidden `$usingN$m` (method) and
      `$usingN$a` (async flag) variables are declared/filled in
      `CompileUsingDecl`/`CompileForInLeft` for all contexts;
      `CompileUsingDispose` passes `HasPending` + error value. `jsvm.pas`:
      `opUsingCheck` resolves/validates the dispose method by hint (`@@dispose`/
      `@@asyncDispose` fallback), throws TypeError when absent/non-callable;
      `opUsingDispose`/`opUsingDisposeAsync` use the saved method, a separate
      `HasPending` (correctly suppresses `throw undefined`), sync fallback
      does not await the returned Promise; `TJSAsyncDisposeState.HasPending`;
      nested native/bound `CallFunction(AConstructing=False)` resets inherited
      `NativeConstructing`/`NativeNewTarget`. `using_es2026` aligned with Node
      v24.24.0; added `missing true`. `run_tests.sh` green; resizable 954/954
      and Proxy 810/810; full Test262 not run.
    - 2026-12-27 — `R-07/batch orchestration (15 clusters + <none> +
      parse-error)`: inventory from `full_after_proxy.jsonl` (3134 failed):
      out-of-scope excluded (430 regexp-unicode-property-escapes, 31 timeout,
      6 Symbol.toPrimitive hint); in-scope 2667 runs / 1672 files. Targeted
      run: 2592/2667 passed, 75 runs / 47 files remain (assertion 32,
      parse/compile 21, negative-wrong-type:Test262Error 10, runtime 9,
      negative-wrong-type:EvalError 3). Fixed large groups: Annex B String
      HTML methods, URI encode/decode, Number/Math (toFixed/toPrecision/radix,
      sumPrecise, hyperbolic), Array (sort/shift/unshift/splice/reverse/
      change-by-copy, species/limits), JSON wrapper/replacer/reviver/
      QuoteString, Date (MakeDay/MakeTime, ISO expanded years, set* NaN,
      lengths, newTarget), Promise all/allSettled/any/finally (AlreadyCalled,
      CreateDataProperty, SpeciesConstructor, observable then), Map/Set/WeakMap/
      WeakSet subclass/iterable/set-methods, BigInt shifts/ToDouble,
      TypedArray.from/set/slice, Atomics value coercion/detach, RegExp early
      errors/Canonicalize/lastIndex/constructor order, parser/compiler
      class/private/for/early errors/completion/Annex B, lexer escapes/
      template, Function/arguments/caller restrictions, global script
      declarations. Fixed regressions: `Proto.IsMethod := False` for class
      constructors in `jscompiler.pas`; `SuspendedStart` in
      `TJSStdlib.IteratorHelper`; iterator-helpers 20 runs regressions closed,
      slice 1218/1218. Final feature slices (jobs 8, timeout 40):
      resizable-arraybuffer 954/0, arrow-function 1374/0,
      explicit-resource-management 941/0, BigInt 2461/0, Reflect.construct
      1070/0, change-array-by-copy 274/0, Atomics 528/0, TypedArray 4714/6
      (6 pre-existing timeout), exponentiation 204/0, ArrayBuffer 552/0,
      iterator-helpers 1218/0, class-static-block 132/0,
      Promise.prototype.finally 58/0, RegExp.escape 40/0, string-trimming
      108/0; 0 new regressions. Local `tests/cases/*.expected` synced with
      Node v24.24.0. Remaining 75 runs: manual_review/conflict/accepted debt
      (HTML comments/tagged-template escapes, source retention for
      Function.prototype.toString, VM caller/arguments stack, Annex B call
      assignment/update, Unicode 16 fold tables, Error.stack staging, etc.).
      Full Test262 not run.
    - 2026-12-27 — `R-07/regression batch (35 regressions after rep43)`:
      inventory in `tmp/repro/regression_state/inventory.jsonl` (C1 13, C2 8,
      C3 6, C4 4, C5 2, C6 1, C7 1); 6 analysts → 12 RC, all fixed.
      `jscompiler.pas`: `EmitWithBaseThis` replaced by
      `EmitIdentifierCallCallee`; `ToPropertyKey`/`GetSuperBase` order for
      `super[expr] = rhs` and `obj[expr] = rhs` restored to spec; `delete
      super[expr]` throws ReferenceError without `ToPropertyKey`; strict
      assignment checks `HasProperty(globalObject, name)` after RHS.
      `jscollections.pas`: `AddIterable` checks iterable for `undefined/null`
      before reading `set`/`add`. `jsparser.pas`: duplicate `__proto__` is
      deferred and removed for ObjectAssignmentPattern (`ConvertToPattern`);
      `async of` restriction does not apply to `for await`; `IsBindingStartToken`
      treats `await`/`yield` as binding start, so `let\nawait` in async is a
      SyntaxError. `jsstdlib.pas`: `soSplit` calls `ToString(separator)` before
      early return at `Limit=0`, preserving `limit.valueOf → separator.toString`.
      `jsregex.pas`: added RegExp legacy statics (`input`, `lastMatch`,
      `leftContext`, `rightContext`, `lastParen`, `$1..$9`) and accessor
      aliases `$&`, `$``, `$'`, `$_`, `$+`; native getter names made valid
      (`$`) for NativeFunction grammar. `jsvm.pas`: direct eval in
      `opTailCall`/`opCallSpread` is `IsEval and (NeedsArguments or (IsArrow
      and HasDynamicScope))`. 35/35 regression runs passed; 15 feature slices
      (rep41) — 0 new failures vs `full_after_proxy`/`full_after_batch`;
      `run_tests.sh` green; full Test262 not run.
    - 2026-12-27 — `Intl full API (stub implementation)`:
      `jsintldata.pas` (+~973 lines): English display-name tables (languages/
      regions/currencies/scripts), `IntlSupportedValuesOf`, en-US DurationFormat/
      RelativeTimeFormat/ListFormat, simplified Segmenter Grapheme/Word/
      Sentence. `jsintl.pas` (2590 → 4745 lines): new constructors `Locale`,
      `RelativeTimeFormat`, `ListFormat`, `DisplayNames`, `Segmenter` (iterable
      `Segments` + `containing`), `DurationFormat` (staging),
      `Intl.supportedValuesOf`, `Intl.__corvusStub=true`, NumberFormat/
      DateTimeFormat extensions (`formatRange*`, notation/compact/unit/
      currencySign/significant digits, dateStyle/timeStyle/fractionalSeconds/
      weekday/era/2-digit year), separate `PluralRules.selectRange`. Locale set
      not expanded (6); Intl feature-not-implemented not removed.
      `jsengine.pas` unchanged (registration in `TJSIntlSupport.Setup`/
      `MarkRoots`). `run_tests.sh` green; excluded scan unchanged; 4 OOS runs
      passed; 15 feature slices + Proxy/Reflect.construct/class — 0 new
      failures; full Test262 not run.
    - 2026-12-27 — `R-07/in-scope batch (110 actionable runs / 60 files)`:
      inventory from `full_after_batch.jsonl`: 533 runs / 276 files left (after
      rep44/rep45); Phase1 split: 110 IN_SCOPE_BUG, 105 ACCEPTED_DEBT,
      294 OOS_UCD, 24 OOS_TIMEOUT, 0 OOS_SYMBOL_TOPRIM; 7 analytic clusters,
      RC01–RC16. `jslexer.pas`/`jsparser.pas`: goal-aware Annex B HTML comments
      (`<!--`/`-->`, Script-only line-start/LineTerminator rules, Module
      rejects; Function params/body are Script); invalid template escapes are
      deferred by a token flag until tagged context (untagged SyntaxError,
      tagged cooked=undefined + raw). `jslexer/jsast/jsparser/jscompiler/jscore/
      jsvm/jsstdlib`: unified source retention (`TToken.EndIndex`,
      `TJSFunctionNode/TJSClassNode.SourceText`, `TJSFunctionCode.SourceText`);
      `Function.prototype.toString` returns the original span for script/
      async/generator/arrow/class/method/accessor functions; dynamic
      constructors synthesize spec SourceText. `jscompiler/jsopcode/jsvm`:
      Annex B sloppy call assignment/update targets (call for effect + runtime
      ReferenceError); compile-time strict context for class heritage/computed
      keys; `opPutVarEnvName` for Annex B eval copy in Frame.VarEnv;
      `opInstanceOf` uses `GetMethod(@@hasInstance)` (null/undefined ordinary,
      non-callable TypeError, callable Call; ordinary unwraps bound).
      `jsstdlib.pas`: Math acosh/asinh/atanh/log1p use overflow-safe branches
      and `Extended(1)/N` coefficients; `Error.stack` is not synthesized.
      `scripts/gen_unicode_regex.py` + regenerated `jsunicode.pas`:
      `Script=Unknown`/`Zzzz` as complement of all explicit scripts + sc/scx
      aliases; ES binary property allowlist; non-ES properties filtered;
      824 sets / 42979 ranges. `jsbuiltins.pas`: `HasOwnProperty` evaluates
      `ToPropertyKey(V)` before `ToObject(this)`. Results: Math 8/8, HasOwn
      2/2, Unicode 46/50 (44/44 unsupported-binary + 2/2 Unknown pass; 4 runs
      reclassified OOS_UCD due to UCD 17 vs 15.1); total 107/111 actual runs
      passed; 14 feature slices 0 failed; `run_tests.sh` green; full Test262
      not run.
    - 2026-12-28 — `scope_state` (9 in-scope bugs + `$262.IsHTMLDDA`;
      `$262.createRealm` manual_review): C1 `Function.prototype.toString`
      CR/CRLF (4 runs) fixed by raw text read/write in `run_full.py`; C2
      logical assignment early SyntaxError (5 runs) fixed via
      `AAllowSloppyCall`/`CheckAssignmentTarget`; B1 `$262.IsHTMLDDA`:
      `jofIsHTMLDDA`, `IsHTMLDDAObject`/`MarkIsHTMLDDA`, `NewIsHTMLDDAFunction`,
      Annex B `ToBoolean`/`TypeOfName`, `AbstractEquals` special case,
      `opIsNullish`, harness hook; 84/84 passed (42 files; 54 previously failed
      runs). B2 `$262.createRealm`: STOP B0 — single-realm heap/VM; 284 files /
      446 runs require `TJSRealm` refactor (L, >1 session); fake realm
      prohibited → `RC04` manual_review (rep54 scan: 275 files / 533 expected
      runs in normal mode, 551 failed runs with createRealm in full run).
      9/9 inventory runs passed, 14 feature slices 0 regressions; projection
      86 165 / 17 587 / 103 752; full Test262 not run in that session.
    - 2026-12-28 — rep52/rep53 docs synchronization, `run_full.py`
      `IsHTMLDDA` classifier fix, rep54 full run and documentation
      actualization (see `tmp/repro/docs_full_actualization_20261228_after.md`).

## 22. Current implementation state (updated 2026-12-28)

Build: Linux x86_64 — `./compile.sh` → `./JScript`; Windows x86_64 —
`lazbuild --build-mode=Windows_x64 JScript.lpi` → `JScript_win64.exe`
(PE32+). UI example: `--build-mode=Linux`/`Win32` → `ui/CorvusJSui`/
`ui/CorvusJSui.exe`.

Implemented and covered by tests (`tests/run_tests.sh`):

- ES2015–ES2017 without major refactoring (M59–M61): `0b/0o`, `**`/`**=`,
  Number/Math/String/Array/Object/Reflect/Symbol statics, well-known symbols,
  RegExp `y`, `Map`/`Set`/`WeakMap`/`WeakSet`, `Promise`/`queueMicrotask`;
  verified by `es6_builtins_1.js`, `es6_builtins_2.js`, `collections_es6.js`,
  `promise_es6.js`, `gc_test`; see §15.55.
- ES2019–ES2021 syntax pack: `??`, `||=`/`&&=`/`??=`, numeric separators,
  optional catch binding, hashbang; verified by `es2019_2021_syntax.js`,
  `hashbang.js`; see §15.56.
- Optional chaining: member/computed/call/delete, private/super, short-circuit
  and parenthesis boundaries; verified by `optional_chaining.js`; see §15.56.
- F12 host worker runtime: `TJSWorker`/`TJSWorkerManager`, a separate engine
  on a thread, `postMessage`/`onmessage`/`close`, structured clone/transfer,
  and a host-driven event loop; verified by `workers_test`; see §15.78.
- BIN-3: fixed-length `SharedArrayBuffer`, `Atomics` (`wait`/`notify`/
  `waitAsync`), and a backing store shared between workers; verified by
  `sharedarraybuffer_atomics.js` and `workers_test`; see §15.79.
- HOST-3/HOST-1: `String.prototype.normalize` and practical `Intl`
  (six locales en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY, programmatic parameters/
  JSON/default locale, extended stub API §15.81); verified by
  `normalize_es6.js`, `intl_es6.js`, `intl_c4b.js`, `intl_tr.js`,
  `intl_be.js`, `intl_options.js`, `intl_file_test`, `intl_programmatic_test`,
  `intl_w6_test`; see §15.80–15.81.
- ES2019–ES2026 library batch: `globalThis`, Array at/flat/flatMap/findLast/
  toSorted/toReversed/toSpliced/with, Object fromEntries/hasOwn/groupBy,
  Map.groupBy, String at/trimStart/trimEnd/replaceAll/matchAll/isWellFormed/
  toWellFormed, `Symbol.matchAll`, Iterator helpers, `RegExp.escape`,
  Error.cause/isError/AggregateError, Math.f16round/
  sumPrecise, Promise finally/allSettled/any/withResolvers/try, Set methods,
  JSON superset/well-formed; verified by `es2019_2026_library.js`; see §15.57.
- RegExp legacy statics (`RegExp.input`/`lastMatch`/`leftContext`/
  `rightContext`/`lastParen`/`$1..$9` and accessor aliases `$&`, `` $` ``, `$'`,
  `$_`, `$+`), Annex B HTML comments in Script goal, and source retention for
  `Function.prototype.toString`; see the 2026-12-27 journal entries.
- Intl: extended stub-compatible API (`Locale`, `RelativeTimeFormat`,
  `ListFormat`, `DisplayNames`, `Segmenter`, `DurationFormat`,
  `supportedValuesOf`, `__corvusStub`, `selectRange`, `NumberFormat`/
  `DateTimeFormat` extensions); new formatter data is en-US, the locale set
  stays at six, `Segmenter` is simplified, `Locale.maximize/minimize` return
  `self`; there are no local tests for the new classes (§15.81).
- RegExp ES2018/ES2022 subset: `s`/dotAll, named groups/groups,
  `d`/hasIndices/indices, lookbehind; verified by `es2019_2026_library.js`;
  see §15.58.
- Unicode RegExp: `u`/`v`, astral/code-point matching, `\p{...}`/`\P{...}`
  (GC/Script/SCX/binary, Unicode 15.1), `v` set operations and `\q`,
  duplicate named groups, inline modifiers, Symbol dispatch and
  `String.fromCodePoint`; verified by `regexp_unicode.js` and
  `regexp_unicode_edges.js`; see §15.59.
- Template literals: interpolation, raw/cooked, nested, tagged templates with
  `strings.raw` and frozen arrays; verified by `template_es6.js`.
- Cross-thread `PostCall`/`PostMessage`: queue under a critical section,
  values must be previously protected with `Protect`; verified by
  `deferred_test`.
- `Symbol`/iterator protocol/`for-of`: primitive Symbol, `Symbol.iterator`,
  Array/String/arguments iterators, custom iterables, closing on break/return;
  verified by `iterators_es6.js`.
- ASY-1 generators: `function*`, generator methods, `yield`/`yield*`,
  `next/return/throw`, `try/finally`, `for-of`, prototypes/intrinsics,
  GC tracing of the suspended frame and debugger resume; verified by
  `generator_es6.js`, `gc_test`, `debug_test`.
- ASY-2 async: async functions/arrows/methods, `await`, fulfilled/rejected
  resume, `try/finally`, Promise adoption, `%AsyncFunction%`, GC/debugger;
  verified by `async_await.js`, `gc_test`, `debug_test`.
- ASY-3a async iteration: `for await...of`, `Symbol.asyncIterator`,
  Async-from-Sync wrapper, closing; verified by `async_iteration.js`.
- ASY-3b async generators: `async function*`, async `yield`/`yield*`,
  await, next/return/throw, `%AsyncGeneratorFunction%`; verified by
  `async_generator.js`, `gc_test`, `debug_test`.
- Debug API distinguishes `dvsValue`/`dvsMissing`/`dvsUninitialized` via
  `DebugLocalState`/`DebugVariableState`; verified by `debug_test`.
- Debug lifetime control of `TJSValue`: `DebugValueLifetime` + quarantine and
  `EJSValueLifetimeError` to detect a forgotten `Protect`; verified by
  `protect_test`.
- Host events: `RegisterEventHandler`/`UnregisterEventHandler`/`EmitEvent`/
  `ClearEventHandlers`, subscribers are GC roots; verified by `events_test`.
- Execution budgets: `StepLimit`/`EvalBudget`, `TimeLimitMs`, `EJSBudgetExceeded`,
  `RequestCancel`/`ResetCancel`; checks in VM safe points and `ProcessDeferred`/
  `DebugEvaluate`; verified by `budget_test`.
- Memory limit: `MemoryLimit`/`MemoryUsed`/`PeakMemory`,
  `EJSMemoryLimitExceeded`, per-engine approximate accounting of values/strings/env/
  bindings/properties/dense; verified by `memory_test`, including a deferred
  callback and a worker with its own limit.
- Differential fuzzing: `scripts/fuzz_compare.py` compares output with Node
  for the supported subset (arithmetic, strings, arrays, objects, Map/Set,
  BigInt, typed arrays/DataView, RegExp, JSON, classes/loops); regressions for
  discovered mismatches are in `tests/cases/differential_regressions.js`.
- Host thread wrapper `TJSEngineRunner`: `src/jsenginerunner.pas`, separate
  `TThread` with a private `TJSEngine`, inbox/outbox,
  `rrText`/`rrClone`/`rrBoth`, `Cancel`/`Pause`/breakpoints/`DebugEvaluate`,
  modules/top-level await, deferred/timers, `OnOutput`; verified by
  `threaded_runner_test`.
- Post-C closeout/W4–W7 (2026-12-23): Waves 1–3 (parameter/body environments,
  early `super`, name inference, named function binding, `extends null`,
  iterator destructuring/`IteratorClose`, object rest single-key evaluation,
  `super` pattern target, `for (using ...)`, forward/duplicate named groups,
  and `\q` set operations), W4–W7 (direct eval/static-field `super`,
  `DisposableStack`/`AsyncDisposableStack`, `Array.fromAsync`, ephemeron
  WeakMap/symbol GC, CLI module mode, binary FS, SAB grow accounting,
  `console`/source maps/`HeapSnapshotJSON`, host profiler API, UI persistent
  breakpoints, Intl plural/collation metadata/`currencyDisplay:"name"`,
  non-BMP simple case folding, inherited-property IC/shape epoch, direct-stack
  call fast path), and post-C perf stages 1–4 (dense Array fast paths,
  tombstones+MRU, lightweight `RegExpResult`, property/call superinstructions). Tests
  `wave1_*`, `wave2_*`, `regexp_wave3_named_groups`, `regexp_v_strings`,
  `regexp_nonbmp_fold_stress`, `regexp_r1_stress`, `regexp_w4_residual`,
  `w4_*`, `array_from_async`, `plan_opt`, `tooling_console`, `tooling_w6_test`,
  `intl_w6_test`, `profiler_test`, `sab_w5_test`, `module_cli_test`;
  OrderBook ES5 is the primary application-level benchmark (§24.10.6).
- ES5.1 Test262: 8087/8087 files and 15269/15269 runs;
  current report `tests/test262/report-es5.json`. Curated ES2015–ES2026
  slice: 7306/7306 files, 14419/14419 runs,
  `tests/test262/report-es2015.json`; no W3-0 debt.
  Full Test262 (rep54, 2026-12-28, confirms rep51): **86 165 passed /
  17 587 failed / 103 752 runs (83.049%)**, timeout 0, crash 0, parse-error
  581, 294 fixtures excluded; `$262.IsHTMLDDA` is implemented (84/84),
  `$262.createRealm` is `manual_review` (rep54 scan: 275 files / 533 expected
  runs in normal mode; 551 failed runs with createRealm in the full run).
  Artifacts — `tmp/repro/full_after_rep53.*`, report — `bugs/rep54.txt`,
  details §24.10.7. Further work — post-C stabilization
  per §24.10, documentation audit, and a separate multi-realm session for
  `$262.createRealm`.

- Debugger M14: `DebugEnabled`, breakpoints, step into/over/out, run-to-line,
  stack/locals/this, get/set, `DebugEvaluate`, exception pause; disabled by
  default.
- M15: mapped/strict `arguments`, `Object.create` with a second argument,
  `Object.defineProperties` over all own names, locale methods of
  Array/Number/Boolean/String; verified by `arguments.js` and `es5_extras.js`.
- M16: opt-in file I/O via `EnableFileSystem`/`DisableFileSystem`,
  `fs.*` with sandbox-root and permissions, UTF-8; verified by `fs_test`.
- M17: global JS timers `setTimeout/setInterval/clearTimeout/
  clearInterval` on top of M13; verified by `deferred_test`.
- M18: full `DefineOwnProperty` for JS descriptors; verified by
  `define_property.js`.
- M19: fractional radix 2–36 and shortest subnormal representation in
  `Number::toString`; verified by `numbers2.js`.
- M20: negative class escapes, `\B`/octal in a class and validation of
  `{m,n}`; verified by `regex2.js`.
- M21: multi-digit backrefs and legacy octal fallback; verified by `regex3.js`.
- M22: `Array.length` and mapped `arguments` in the descriptor path; verified by
  `exotic.js`.
- M23: async callback forms of `fs.*` on top of the deferred queue; verified by
  `fs_test`.
- M24: Unicode simple case mapping, locale forms and regex `/i`; verified by
  `unicode.js`.
- M25: full ArraySetLength; verified by `array_length.js`.
- M26: ES5 WhiteSpace and class ignoreCase; verified by `whitespace.js`.
- M27: Unicode SpecialCasing; verified by `special_case.js`.
- M28: CLI debugger `--debug`; verified by `debug_cli`.
- M29: full RegExp backtracking; verified by `regex4.js` and the Node corpus.
- M30: direct/indirect eval; verified by `eval2.js`.
- M31: generic Array methods and holes; verified by `array_generic.js`.
- M32: let/const and block environments; verified by `let_const.js`.
- M33: classes without extends/super; verified by `classes.js`.
- M34: arrow functions; verified by `arrows.js`.
- M35: class extends/super; verified by `classes2.js`.
- M36: per-iteration let; verified by `let_loop.js`.
- M37: `new.target`; verified by `new_target.js`.
- M38: computed super and receiver getters; verified by `super_computed.js`.
- M39: strict inheritance of direct eval; verified by `eval3.js`.
- M40: Date component normalization; verified by `dates3.js`.
- M41: Date.parse offsets/fractions; verified by `dates4.js`.
- M42: computed class methods; verified by `class_computed.js`.
- M43: super setters; verified by `super_set.js`.
- M44: locale-number formatting; verified by `locale_number.js`.
- M45: `++/-- super.x`; verified by `super_set.js`.
- M46: class fields; verified by `class_fields.js`.
- M47: computed class fields; verified by `class_fields_computed.js`.
- M48: class static blocks; verified by `class_static_block.js`.
- M49: super/class-name in static blocks; verified by `class_static_block.js`.
- M50: private fields/methods; verified by `class_private.js`.
- M51: ES6 object literal enhancements; verified by `object_literal_es6.js`.
- M52: array/object spread; verified by `spread.js`.
- M53: call/construct spread; verified by `spread_call.js`.
- M54: default/rest/pattern parameters; verified by `params_es6.js`.
- M55: destructuring declarations/assignments/catch/for-in; verified by
  `destructuring.js`.
- M56: private brand-checking, private-scope and `#x in`; verified by
  `class_private_brand.js`.
- M57: debug events, private-aware eval/get/set, CLI commands;
  verified by `debug_test`/`debug_cli`.
- M58: ES5.1 wrappers/ToObject/this boxing/tags/toFixed/ToUint32/Date/sort;
  verified by `wrappers_es5.js` and `es5_conformance.js`.
- ES5 lexer: literals, strings/escape, regex context, ASI, Unicode whitespace.
- ES5.1 parser: operators, functions, objects/arrays, get/set, `switch`,
  `try/catch/finally`, `with`, labels, `for-in`, strict checks.
- Compiler to bytecode, jump patching, hoisting, inline `finally`
  (including `return`/`break`/`continue`), get/set literals, computed `++/--`,
  disassembler.
- Stack VM: environments, closures, mapped `arguments` in non-strict and
  poison `callee` in strict, calls/constructors, exception handlers,
  `with`, `for-in`, `TJSFunctionHost` for calling script functions.
- Built-in objects: Object (descriptors, keys, create, getPrototypeOf,
  freeze/seal/preventExtensions), Function (`call/apply/bind/toString`),
  Array (core methods), String (including regex methods), Number, Boolean,
  Math, Error, JSON, Date (UTC/getters), RegExp, URI encoding,
  `escape/unescape`.
- Global functions: `parseInt`, `parseFloat`, `isNaN`, `isFinite`, `eval`,
  `print`; `Function` constructor; completion value of the last expression.
- `TJSEngine` is the only public class; instance isolation is verified by
  a multithreaded test (`tests/thread_test.lpr`).
- Pascal object API (M12): `WrapObject/BindProperty/BindMethod/BindPublished/
  DetachObject`, value factory; canonical `UndefinedValue` without heap access;
  verified by `tests/host_test.lpr`. Lazy resolution of unknown identifiers
  (`OnResolveUnknownIdentifier`) — §15.2.1, `tests/lazy_identifier_test.lpr`.
- Memory: exact mark & sweep GC of values and environments, `Protect/Unprotect`,
  `CollectGarbage`, statistics, prototype refcount, traced bound functions,
  explicit VM frame stack; `tests/gc_test.lpr` checks collection and lifetime.
- CLI: `JScript file.js`, `JScript -e "code"`, `JScript --debug file.js`,
  `JScript -h|--help`, REPL without arguments and line-oriented CLI debugger
  (pipe tests `repl`, `debug_cli`).
- All `src/*.pas` modules and the CLI have header comments; M10 completed:
  non-trivial functions and key algorithms are commented.
- String/Number/Boolean wrappers M58; `wrappers_es5.js` and
  `es5_conformance.js` are part of the suite.

Known limitations:

- Direct/indirect `eval` are distinguishable by call-site (M30), the strict
  context of direct eval is passed from the current frame (M39).
- Strict eval creates a separate declarative environment; non-strict eval
  shares the caller's/global environment according to ES5 rules.
- `Number.prototype.toLocaleString` uses RTL locale formatting;
  `Boolean.prototype.toLocaleString` is equivalent to `toString`. The numeric format
  depends on the system locale and remains implementation-defined per ES5.
- Unicode case mapping covers the main SpecialCasing (ß/ligatures/ŉ/ǰ/final
  sigma), but not the full Unicode set and not Turkish locale rules.
- Date: `set*`, locale methods, overflow normalization, ISO offsets/fractions,
  range validation and `24:00` are implemented; extended/abbreviated
  non-ES5 ISO forms of `Date.parse` remain limited.
- `Object.defineProperty`/`defineProperties`/`create` implement the full
  `DefineOneProperty`, including `Array.length`, mapped `arguments` and
  ArraySetLength with stopping at a non-configurable index.
- RegExp: not all rare ES5 corners (special casing, certain legacy escapes,
  performance on large backtracking patterns). Unicode RegExp is implemented
  in the practical scope of §15.59: UCD 15.1, emoji string properties
  (`RGI_Emoji`/`Basic_Emoji`) remain accepted debt because the UCD package is
  absent; simple case folding for `i` is implemented, including non-BMP
  (literals, classes, property escapes, lookaround/backrefs and v-mode string
  classes); lazy quantifiers inside lookbehind need a backward matcher.
  Forward named refs, duplicate named group validation, and `\q` with set
  operations/negated classes are implemented.
- RegExp: R-1a/R-1b are closed under ALG-3 (§24.5, §24.10.1b). Pike VM serves
  backref-free/lookaround-free/non-Unicode patterns without nullable-quant; the
  remaining cases use R-1a with per-match limits and a catchable
  `RangeError: regular expression too complex` instead of stack overflow.
  `RangeError` remains on NP-hard backref fragments and fallback cases. Heavy
  generated Test262 property tests (`Any`, `Assigned`, `Script_*`) remain
  outside the curated slice because of size/Unicode data; a separate audit is
  post-C work, not a pending R-1 spike.
- Generators/async/destructuring: separate parameter/body environments,
  name inference, named function expression binding, early `super` errors,
  direct eval lexical `HomeObject`/`SuperFunc`, static-field `super`,
  iterator destructuring with `IteratorClose`/elision, object rest with
  single evaluation of computed keys, strict async for-await dstr, and
  `DisposableStack`/`AsyncDisposableStack` are implemented in W4. Remaining:
  some `using` early-error edges and RegExp emoji string properties.
- `Number::toString`/`toFixed`/`toPrecision` are exact for decimal binary double;
  for fractional radix (other than 10) the representation is implementation-defined and limited
  to 32 digits.
- GC is implemented as stop-the-world mark & sweep; there are no generations
  and no incrementality (W7 accepted debt). Collection happens at safe points
  (backward jumps, call/construct); inside native calls and an active exception
  it is deferred. WeakMap/WeakSet use an ephemeron fixpoint; symbol values are
  collected with identity preserved.
- `TJSValue`/`TJSEnv` are collected by GC; `TJSFunctionProto` are accounted for by refcount
  and freed at `Evaluate`/GC boundaries; bound functions are traced.
- Primitive memory is reused via a limited free-list; large
  strings are freed when they enter the free-list.
- `WeakMap`/`WeakSet` use an ephemeron fixpoint: WeakMap values live only while
  the key is live; unmarked object/symbol keys are pruned after mark.
- Symbol values are collected by GC; identity is preserved through symbolic
  property-map keys, `getOwnPropertySymbols`/`Reflect.ownKeys`, and weak
  collections. The `Symbol.for` registry remains a per-heap GC root.
- Promise/`queueMicrotask` microtasks run at the end of
  `Evaluate`/`ExecuteFile` and after `ProcessDeferred` callbacks; timers still
  require `ProcessDeferred`. Unhandled-rejection diagnostics are minimal.
- Binding performance has been optimized: `NameId`, incremental
  sorted-index, unified lookup and Reference cache (see
  §22.2 item 3 and `docs/PERFORMANCE_PROFILING.md`). Direct binding stores (§15.48),
  numeric array-index `PropertyKey` (§15.49), lazy `arguments`, frame-level
  SEH, direct `TList` access, inline decoding, dense Array (§15.51),
  superinstructions (§15.52), frame slots (§15.53) and MemoryLimit (§15.54)
  are introduced; W7 added monomorphic/inherited ICs and a shape epoch for
  hot-path property lookup. Dynamic/string keys, global/with and host objects
  remain string-based; the main remaining limitations are GC/allocator, shape
  transitions and backtracking RegExp.

Immediate tasks (in priority order):

1. Roadmap Waves 0/1, `ASY-1`…`ASY-6`, modules, `MOD-4`/`MOD-5`, `OBJ-4`/
   `OBJ-5`, async iterator helpers, `HOST-5`/`HOST-6`, and `ASY-5` are
   complete — stage A is closed. `BIN-4`/`BIN-1`/`BIN-6`/`BIN-5`/`BIN-2` are
   complete; the core of `OBJ-1`/`OBJ-2`, `HOST-4`, F12, BIN-3, HOST-1, and
   HOST-3 are complete; stage B is closed.
   Dependencies and blockers are in §24.10.
2. R-1a/R-1b are closed (ALG-3) and the post-C Waves 1–3 closeout is closed
   (function/destructuring/RegExp). The unblocked remainder is the accepted
   debt in §24.10, then GC/allocator, shape/inline caches, and call overhead
   (see §24.3/§24.5/§24.10.1b).
3. Maintain ES5.1 and the curated ES2015–ES2026 Test262 in a green state; do
   not tune the timeout.
4. The `TJSEngineRunner` thread wrapper (§15.83, USER §8.5) is implemented;
   the host profiler API, `console`, source maps, heap snapshot, and UI
   persistent breakpoints are implemented (§15.84/§15.82); DAP/CLI remote
   remains a separate task without a current date.
6. Further ES features (`normalize` refinements) — only after a real need;
   BigInt, typed arrays, Proxy (including invariants),
   `WeakRef`/`FinalizationRegistry`, fixed/growable SAB/Atomics, the host
   worker runtime, `normalize`, and practical `Intl` (six locales +
   programmatic params/JSON/default locale; full CLDR is not on the plan)
   are implemented. The current order and blockers are in §24.10.

- `ui/` — Lazarus/LCL editor/debugger example: Run/Debug, persistent per-file
  breakpoints and watch-expression history, Step Into/Over/Out, Continue/Stop,
  Call Stack/Locals/Watch/Output, and breakpoint/current-line highlighting.
  Builds for Linux and Windows; see `ui/README.md` and §15.82.

### 22.1. Closed embedding gaps

- **[x] Execution budgets.** Add `StepLimit`, `TimeLimit`/`EvalBudget` and
  `EJSBudgetExceeded`; check the budget at VM safe points (backward jumps,
  calls, loops) and in `ProcessDeferred`/`DebugEvaluate`. Without this,
  `while(true){}` in the UI thread hangs the application.
- **[x] Execution cancellation.** An explicit `Cancel` flag/token checked at the same
  safe points; API `RequestCancel`/`ResetCancel`, document
  the interaction with budgets and re-execution.
- **[x] `Protect` contract.** Explicitly state: `TJSValue` must not be stored in a
  Pascal field between calls without `Protect`/reachability from a JS object.
  Add a debug mode/diagnostics for a forgotten `Protect` (for example, checking
  live values during GC/detecting use-after-free in a debug build).
- **[x] M13.4.** Cross-thread submission of `PostCall`/`PostMessage`: queue
  per-engine, UI↔worker marshalling without a direct call to `TJSEngine` from another
  thread; define ownership of `TJSValue` and cancellation tokens between threads.
- **[x] Host events.** API `RegisterEventHandler`/`UnregisterEventHandler`/
  `EmitEvent` (or equivalents) instead of manually building `PostCall`/`PostMessage`.
- **[x] TDZ debugging.** `DebugLocalValue`/`DebugGetVariable` must distinguish
  a missing variable from a binding in TDZ/uninitialized state;
  introduce a separate status/exception instead of `undefined`.
- **[x] `DetachObject` and `UserData`.** Define the contract: who owns
  `UserData`, whether the finalizer is called, whether the field is cleared, what the
  wrapper sees after detach; reflect this in the API and manual.
- **[x] Integration documentation.** Add sections to `USER_API_MANUAL.md`:
  "Protection against hanging / execution budgets", "Integration with the application"
  (Document/Layer/Selection, lifecycle of the wrapper when an object is deleted,
  when `TJSArray` and when an array-like host object, undo/redo, closing a
  document with live scripts, event loop without the old `HostNowMs` error);
  an extended section §8.3 "Integration with the application" has been added with a complete
  session skeleton, events, budgets, Protect/GC, collections, undo/redo,
  document closing and a checklist.
- **Maintaining Test262.** The ES5.1 slice is fully green (8087/8087 files,
  15269/15269 runs, 40s timeout). New changes are verified by a full
  run; the timeout is not tuned to individual tests.

### 22.2. External audit recommendations

Priorities are formed by impact on the engine's suitability for real
embedding, not by code volume.

- **[x] 1. Product packaging.** Added `README.md`, `LICENSE` (MIT),
  `.gitignore`, GitHub Actions CI (`build` + `run_tests` + smoke benchmark)
  and `scripts/package_release.sh` with a version based on the build date, checksum and
  contents: binary, `src/`, `docs/`, `bench/`, `tests/`, `README`,
  `LICENSE`, build scripts. Verified locally: `./compile.sh`,
  `./tests/run_tests.sh`, release archive
  `dist/jscript-2026.12.13-linux-x86_64.tar.gz` + SHA-256. The first
  GitHub Actions run will be after push; local workflow commands
  verified.
- **[x] 2. Cross-engine benchmarks.** Added ES5.1-compatible
  `bench/bench.js` and `bench/run_compare.py`: loop, call, bindings,
  property, array, regexp; the runner itself finds CorvusJS/QuickJS/Duktape/
  MuJS/BESEN/JerryScript/Node, prints a Markdown table of medians
  (`ops/sec`) and `--verbose` records the command and engine paths. The first slice
  was performed on CorvusJS, QuickJS 2021.03.27, Duktape 2.7.0, MuJS 1.3.3,
  BESEN (commit `a9985c9`, local FPC `-O2` build, JIT) and Node
  20.20.2; report, methodology and limitations —
  `docs/CROSS_ENGINE_BENCHMARKS.md`, raw output —
  `tmp/bench_compare_system.md`. Node is marked as a JIT upper bound,
  not an honest comparison with interpreters. CorvusJS is expectedly slower than
  all interpreters on basic operations; BESEN is faster than CorvusJS on
  `loop`/`call`/`bindings`/`property`/`array`/`regexp`, but slower than
  Duktape/MuJS on most measurements. The main candidates are property
  lookup, sparse arrays and call overhead.
- **[x] 3. Dense arrays, property lookup and call overhead (candidates 0–4 implemented).** A separate
  performance milestone: direct binding stores, dense elements for Array,
  `NameId`/shape for properties, inline caches for hot opcodes, call overhead.
  Profiling is complete: methodology, baseline, clean category
  callgrind data and plan — `docs/PERFORMANCE_PROFILING.md`. The old
  category figures were distorted by the shared setup `propertyObject`/
  `propertyArray` and were replaced with clean `prof2`/`cg2` measurements. Callgrind
  showed: `TJSNameReference` — 36.99% in `loop`, 22.35% in `property`,
  20.96% in `array`, 16.87% in `call`; `PropertyKey` — 29.97% in `array` and
  22.21% in `property`; `MakeArguments` — 27.49% in `call`; SEH — 8.52–11.48%
  in all categories. Candidate 0 implemented: `TJSFunctionProto.HasDynamicScope`
  is computed by pre-scanning the AST before code generation; without `with`/direct `eval`
  identifier-assignment/update use `opLoadName`/`opStoreName`, otherwise
  `TJSNameReference` is retained. Benchmark median: `loop` 3.34×, `property`
  2.22×, `array` 2.02×, `call` 1.49×, `regexp` 1.48×, `bindings` 1.27×.
  Repeated callgrind finds no `TJSNameReference`. Candidate 1 implemented:
  the canonical array index in `TJSValue.PropertyKey` is formatted via
  `IntToStr`, bypassing the shared `JSNumberToString`; `PropertyKey` dropped to 5.85%
  (`array`) and 5.66% (`property`) in callgrind. Candidate 2 implemented:
  `TJSFunctionProto.NeedsArguments` is set by the compiler, arrows
  inherit the owner, direct eval/with force the flag, the debugger preserves
  `arguments` in the frame; `MakeArguments` disappeared from `call`/`bindings`.
  `RunFrame` inlines `DebugActive`, then uses a single frame-level `try`
  instead of per-instruction SEH. Hot `TList` accessors read `List^[i]`,
  line lookup uses `PPointerList`, opcode/operand are read directly.
  `TJSValueStack` uses TList as a buffer with an explicit `FUsed` and a `PPointerList`
  cache; line lookup caches `FLineData` and checks neighboring
  entries. Dense elements Array is implemented with materialize/fallback to
  the property map, holes/length and sparse `TJSArguments`. The superinstruction pilot
  (`post/pre inc/dec name`, `bit_and/or_const`) removed part of the dispatch.
  Frame slots and fused slot opcodes removed the local env/binding and part of the
  dispatch; a per-engine JS-heap limit was added. From the original baseline:
  `loop` 10.24×, `call` 13.51×, `bindings` 9.55×, `property` 8.95×,
  `array` 11.55×, `regexp` 1.65×. Application benchmark 18.8→26.1 ticks/s.
  Final perf: IPC 1.57→1.77, cache-misses 127.1M→27.69M (44.52%→11.50%).
  Test262 8087/8087 files, 15269/15269 runs.
- **[x] 4. Untrusted code security.** The JS-heap memory limit is
  implemented (§15.54), catastrophic RegExp is protected by
  `RegExpStepLimit`/`RegExpStackLimit` and a catchable `RangeError` (R-1a/R-1b,
  §24.10.1b); differential fuzzing `scripts/fuzz_compare.py` against Node was
  added for the supported subset (arithmetic, strings, arrays, objects,
  Map/Set, BigInt, typed arrays/DataView, RegExp, JSON, classes/loops), and
  `tests/memory_test.lpr` now checks combinations of `MemoryLimit` with the
  deferred queue and a worker; `tests/cases/differential_regressions.js` pins
  discovered mismatches (`String.prototype.at`, negative-boundary
  `Array.prototype.slice`, and `split` with an empty RegExp/subject).
- **[x] 5. ES6 conformance.** `tests/test262/run_es2015.py` — curated
  supported subset: **7306/7306 files, 14419/14419 runs** (sloppy/strict,
  harness, `report-es2015.json`; includes `BigInt`, BigInt literals,
  ArrayBuffer/DataView/typed arrays, `Float16Array`, base64/hex,
  detached/resizable/transfer, Proxy, WeakRef/FinalizationRegistry,
  SharedArrayBuffer/Atomics, `String.prototype.normalize`, etc.).
  Excluded during selection: `intl402`/full CLDR-Intl, immutable ArrayBuffer,
  heavy generated RegExp property tests, cross-realm/harness, modules and
  unsupported features — reported, not counted as failures of the implemented
  subset. M59–M61 regressions are covered by `es6_builtins_1/2`,
  `collections_es6`, `promise_es6`, `es6_coverage`, `es6_robustness`,
  `gc_test`.
- **[x] 6a. Host thread wrapper.** `TJSEngineRunner` is implemented (§15.83,
  USER §8.5): separate thread, inbox/outbox, `rrText`/`rrClone`/`rrBoth`,
  `Cancel`/`Pause`/debug commands, modules/top-level await, deferred/timers,
  test `tests/threaded_runner_test.lpr`.
- **[x] 6b. Tooling.** `console`, the Source Map v3 registry, mapped
  debugger/error coordinates, `HeapSnapshotJSON`, the runtime profiler host
  API, and UI persistent breakpoints are implemented (§15.84, §15.82);
  DAP/remote remains a separate task (see §24.10).
- **[x] 7. Runtime minimum.** `Map`/`Set`/`WeakMap`/`WeakSet` and
  `Promise`/`queueMicrotask` are implemented (M60/M61, §15.55), generators in
  ASY-1 (§15.60), `async/await` in ASY-2 (§15.61) and async iteration in
  ASY-3a (§15.62), async generators — ASY-3b (§15.63), modules — MOD-1/MOD-2/MOD-3
  (§15.64), top-level await is ASY-4 (§24.9), BigInt is BIN-4 (§15.73), and
  `WeakRef`/`FinalizationRegistry` are HOST-4 (§15.77), and host workers are
  F12 (§15.78). Proxy (including the invariant matrix), BigInt and typed arrays
  are implemented; practical `Intl` is closed (six locales + programmatic
  parameters/JSON/default locale; extended stub-compatible `Intl` API —
  §15.81; full CLDR out of plan); do not try to catch up with all of ES2020.

Rule for this section: an item is moved to `[x]` only after
verification in a clean environment and updating README/manual.

## 23. Function comments and key points

- A non-trivial function/procedure is documented briefly: purpose, meaning of
  parameters and result, side effects, thrown exceptions.
- Key algorithm points are commented substantively: jump patching,
  hoisting, `finally` and completion unwinding, name and prototype resolution,
  property descriptors, `EJSThrow` handling, RegExp backtracking, UTF-16/UTF-8
  boundaries, object ownership in the arena, GC roots and safe points, `Protect`,
  prototype refcount, thread isolation.
- A comment explains **why** and **what exactly happens**, rather than repeating
  code line by line. Obvious getters/setters and one-liners are not commented.
- When the behavior of a function or algorithm changes, the comment is updated together
  with the code (milestone M10 and the task lifecycle in `AGENTS.md`).

## 24. Handoff: current state and next stage

### 24.1. Checkpoint

- Latest checkpoints: ASY-4 (top-level await), ASY-1…ASY-3b,
  MOD-1/MOD-2/MOD-3 (modules), OBJ-3/RE-10 (well-known symbols), `5bd40b9`
  (docs/handoff), `5a71a9c` (Unicode RegExp), `97bbbd6`
  (ES2019–ES2026 syntax/library/iterators), `69e4b58` (roadmap).
- Roadmap Waves 0/1, ASY-1…ASY-4, and MOD-1/MOD-2/MOD-3 are closed for the
  practical scope; TLA scenarios and ES2019–ES2026 edge tests were added. All
  standard runs are green: `./tests/run_tests.sh`, ES5.1 Test262 8087/8087
  (15269/15269), and the curated ES2015–ES2026 supported subset 7306/7306 (14419/14419).
- Unicode RegExp data: `src/jsunicode.pas`, regenerated with
  `python3 scripts/gen_unicode_regex.py`; UCD 15.1, emoji string properties
  (`RGI_Emoji`/`Basic_Emoji`) intentionally excluded.
- Current plan and blockers after ASY-4 — §24.10 and
  `FUTURE_ES_FEATURES.md` §11.

### 24.2. ASY-1…ASY-3b: generators, async/await, async iteration and async generators (implemented)

`ASY-1` (generators), `ASY-2` (`async`/`await`), `ASY-3a` (async iteration) and
`ASY-3b` (async generators) are complete. Implementation: resumable
`RunFrameCore`, `TJSFrame.SuspendedStack`, `TJSGenerator`/`TJSAsyncContext`/
`TJSAsyncGenerator`, `opGeneratorStart`/`opYield`/`opYieldStar`/
`opAsyncYieldStar`/`opYieldCheckReturn`/`opAwait`, `%GeneratorPrototype%`/
`%GeneratorFunction%`, `%AsyncFunction%`, `%AsyncGeneratorFunction%`, a
Promise host and microtask resume; details in §15.60–15.63 and §24.6–24.7,
§24.9.

Options considered:

1. **Extract the instruction loop into a resumable method.** The large `case`
   dispatcher already exists; move it to `ExecuteFrameLoop(Frame, CanSuspend)`
   and save/restore `PC`, operand stack, `EnvStack`, `TryDepths`, `Slots`,
   `Arguments`, `this`, `NewTarget`. Pro: no duplicate dispatcher. Con: a large
   mechanical `RunFrame` refactor (~1500 lines).
2. **`EJSYield` exception plus frame capture.** `opYield` raises
   `EJSYield(value, NextPC)`; `RunFrame` for a generator prototype catches it,
   transfers `TJSFrame` ownership to the generator object and does not free the
   frame. On resume the frame returns to `FFrames`, the stack is restored and
   execution continues. Pro: small changes around the existing loop. Con:
   `throw/return` through `finally` and `yield*` need separate design; GC must
   trace the suspended frame.
3. **Compiler-level state-machine transform** (function segments plus hidden
   state). Pro: no VM suspension. Con: complex control-flow/`try`/`finally`
   transformation; higher semantic risk.

**Accepted ASY-1 design (implemented).** Option 1 was chosen: a single
`RunFrameCore` that suspends normally on `yield` without exceptions. On suspend
the operand-stack segment is copied into `TJSFrame.SuspendedStack`, the frame is
removed from `FFrames` and owned by the generator object; on resume the values
are restored into `FStack`, and absolute `TryDepths`/`Base` are adjusted to the
new depth. The frame, environments, `Slots`, `Arguments`, `Completion`, `PC`,
`TryDepths` and delegated iterator are GC-traced; the suspended frame stays
reachable through the generator object.

The full ES2015 semantics are implemented: `function*` (declarations,
expressions, object/class methods), `yield`/`yield*`, `next/return/throw`,
`Symbol.iterator`, `for-of`, `try/catch/finally` across yield, forwarding
`return()`/`throw()` to the delegated iterator and closing it correctly. The
debugger supports pauses/steps inside a generator and resume without losing the
frame. Async functions and async generators are implemented in §15.61/§15.63.

### 24.3. Known RegExp limitations (R-1a/R-1b closed)

- R-1a explicit-stack VM and R-1b tagged Pike VM are implemented (§24.5,
  §24.10.1b). Pike VM serves backref-free/lookaround-free/non-Unicode patterns
  without nullable-quant; the rest (Unicode, lookaround, backrefs,
  nullable-quant) use R-1a.
- NP-hard backref fragments keep the per-match budget and a catchable
  `RangeError` (no SIGSEGV).
- Unicode 15.1 data vs Unicode 17 in some generated tests; emoji string
  properties require an absent UCD package; simple case folding for `i` is
  implemented, including non-BMP (including property escapes). Forward named
  refs, static duplicate validation, and `\q` set operations/negated classes
  are implemented.
- Further optimization: inherited ICs/shape epoch and the direct-stack call
  fast path were added in W7; remaining directions are GC/allocator, shape
  transitions, compare/jump fusion and backtracking RegExp.

### 24.4. How to continue

1. Read `AGENTS.md`, this section and `docs/FUTURE_ES_FEATURES.md` §11.
2. For a new large stage, update the design here first.
3. Implement in `src/`, add `tests/cases/*.js + .expected`.
4. Before finishing: `./compile.sh`, `./tests/run_tests.sh`, ES5/ES2015
   Test262, update `ARCHITECTURE.md`/`USER_API_MANUAL.md`/`AGENTS.md`.

### 24.5. R-1: RegExp protection and ALG-3 (closed)

**Status:** protection implemented (W3-0); C0 (2026-12-22) extended the
iterative path, then **R-1a/R-1b were closed** under ALG-3. Simple atoms and
branchless groups use the iterative path; Pike VM provides a linear path for
backref-free/lookaround-free/non-Unicode patterns, and R-1a with per-match
limits serves the remaining cases. **ALG-3 (hybrid) is implemented**: a tagged
Pike VM for the regular (backref-free) fragment plus an explicit-stack
backtracking VM with undo log + memoization for backrefs. A separate full
explicit-stack project is not required; the remaining R-1a fallback keeps the
per-match budget and catchable `RangeError` on NP-hard fragments.
**The diagnosis, options, and "target design" below are historical context
from before the ALG-3 implementation; the current design is §24.10.1b.**

**Diagnosis.** The overflow is not caused by AST depth (bounded by the
pattern) but by recursion over the subject length in the continuation matcher:

- `MatchQuantCont` (`src/jsregex.pas:2381`) creates `TRegQuantCont` and calls
  `MatchAtomCont`; `MatchAtomCont` calls `ACont.Run(pos)`, and
  `TRegQuantCont.Run` (`src/jsregex.pas:558`) re-enters `MatchQuantCont`.
  Every `*`/`+` repetition adds several native frames.
- Each frame holds a local copy of `Saved: TRegCaps` (`array[0..200]`,
  `src/jsregex.pas:112`), i.e. ~2 KB per repetition, which lowers the failure
  threshold.
- `MatchSeqCont` ↔ `TRegSeqCont.Run` (`src/jsregex.pas:2359`, `:516`) recurse
  over the number of pattern terms; nested groups/lookahead recurse over
  pattern depth.
- Lookbehind (`src/jsregex.pas:2549`) inside the continuation matcher calls
  the old recursive `MatchAlt` → `MatchSeq`/`TryQuant`
  (`src/jsregex.pas:2236`, `:2262`), so lookbehind with `a*` on a large text
  also overflows.
- `ExecAt` (`src/jsregex.pas:2641`) scans start positions in non-global mode;
  this is not a stack issue but gives O(n²) for some patterns.

Empirical check of the current binary: `/a*/` on `'a'.repeat(2000)` is ok, on
`'a'.repeat(4000)` — SIGSEGV; `/.*/`, `/[^z]*/`, `/(a)*/`, `/(ab)*/`,
`/(?=(a*))a*/` on 20000 — SIGSEGV. Merely replacing pointers in the existing
continuation objects is insufficient: their `Run` still calls the matcher
recursively. An explicit frame stack is a likely candidate, but the final
choice is made after comparing options and measurements.

**Target design (for option B, if chosen after the analysis).**

1. Keep parsing and the AST (`TRegAlternation`/`TRegSequence`/`TRegTerm`/
   `TRegNode`).
2. Replace recursive `MatchSeqCont`/`MatchQuantCont`/`MatchAtomCont`/
   `MatchAltCont` and the old `MatchSeq`/`TryQuant`/`MatchAtom`/`MatchAlt`
   with a single iterative driver. The driver keeps:
   - a continuation-frame stack (sequence, group, quantifier, lookaround,
     final);
   - a backtrack-stack of choice points (alternative/repetition) with the
     subject position and an undo-log mark.
3. Frames and choice points follow project rules: `TList` subclasses or packed
   records in `TMemoryStream`; no generics and no dynamic arrays. Repetition
   frames may be pooled/reused so `*` over 10^6 characters does not create
   10^6 objects.
4. Captures use an undo log: every `FCaps[group]` change writes the old
   `TRegCap`; a choice point stores the mark and restores by unwinding. This
   removes the whole-`TRegCaps` copy per frame.
5. Replace `ClearCapsInNode` with a compile-time list of group indices per
   atom; reset them before a quantifier retry.
6. Run lookaround by a nested driver invocation; native recursion then remains
   only over pattern nesting (bounded), not subject length. Lookbehind stops
   using the old matcher; the start-position loop stays in Pascal and, when a
   finite max width is available, candidates are limited to
   `[APos - maxWidth, APos]`.
7. Keep `TJSRegExp.ExecAt` signature and contract (`AMatchStart`, `AMatchEnd`,
   captures, `lastIndex`) so `jsstdlib`/`jsvm` do not change.
8. Positive lookahead remains atomic (current semantics), zero-length
   protection is preserved, a backreference to an unmatched group yields the
   empty string.

**Per-engine limits.** Fields live in the per-engine heap (or another
per-engine owner without global state) and are published through `TJSEngine`;
`TJSRegExp` obtains them from `AHeap` at creation:

- `RegExpStackLimit: Int64` — maximum simultaneously live frames/choice
  points per match;
- `RegExpStepLimit: Int64` — maximum matcher steps (advance/backtrack) per
  `ExecAt` call.

Proposed initial values: `RegExpStackLimit = 1_000_000`,
`RegExpStepLimit = 100_000_000`; finalize by memory/time measurements during
implementation. `0` means "no explicit limit". Exceeding a limit throws
`EJSThrow` with `RangeError: regular expression too complex` (catchable by
scripts), not SIGSEGV. Counters reset per `ExecAt`; in global
`replace`/`matchAll` loops each iteration gets its own budget.

**ALG-3 decision (2026-12-22, fixed before implementation).**
ECMAScript RegExp with backreferences is not regular: matching is NP-complete
(Meyer–Fisher). Therefore "guaranteed error-free" is stated precisely:
(1) **never crash** — no native stack overflow/SIGSEGV; (2) **never throw a
spurious RangeError or hang** on the whole regular (backref-free) subset —
a provable linear bound; (3) **only on the NP-hard backref fragment** — a
deterministic, catchable `RangeError` when a per-engine budget is exhausted
(industrial practice: V8 Irregexp, JSC YARR, SpiderMonkey, PCRE2).

Options considered independently of existing code: ALG-1 (explicit-stack
backtracking VM + capture undo log); ALG-1m (ALG-1 + memoized failures
`(continuation, position, flags)` for backref-free tails → O(m·n) time);
ALG-2 (Thompson NFA / Pike VM with tags → O(m·n) time, O(m) memory, no budget,
but backrefs impossible); ALG-3 (hybrid: ALG-2 for backref-free, ALG-1/1m for
backrefs) — **selected**; ALG-4/5 (lazy/tagged DFA and Brzozowski derivatives)
— linear only for the regular fragment, complex tag/lookaround handling.

Historical candidates A–D: A (iterative scan) shipped in C0 but does not cover
`(a|b)+`/lookbehind; B (general explicit-stack driver) is the base of ALG-1m;
C (bytecode/VM) remains a future evolution; D (recursion capping) is rejected
because it produces spurious RangeErrors. Rollout: **R-1a (ALG-1m)** →
**R-1b (ALG-2)**, §24.10.1b; C0 remains a closed prefix.

**Semantics to preserve.** Greedy/lazy quantifiers; alternative order; atomic
positive lookahead; negative lookahead/lookbehind; capture restore/reset
between iterations; backreferences; inline modifiers (`(?i:...)` etc.);
`s`/`m`/`i`/`u`/`v`; UTF-16 code-unit behavior and surrogate pairs; `d`
indices and named groups.

**Work order.**

1. Analyse and compare options A–D, build prototypes/measurements, and record
   the chosen fast option without errors/regressions; update this section/R-1
   status and, if needed, `AGENTS.md`.
2. Introduce frame/choice-point structures and the undo log in
   `src/jsregex.pas`.
3. Rewrite the existing `Match*Cont` into an iterative driver; remove
   recursive `MatchSeq`/`TryQuant`/`MatchAtom`/`MatchAlt`.
4. Move lookbehind onto the driver; preserve lookaround semantics.
5. Add per-engine limits and the `RangeError` exception; expose properties in
   `TJSEngine` and `docs/USER_API_MANUAL.md`.
6. Add a regression test with a 10^6 code-unit subject (actually
   `tests/cases/regexp_large_quantifier.js`): `.*`, `.*?`, `[^"]*`, `a*`,
   `(ab)*`, `(a|b)+`, `(?:a+b)*`, `(?<=...)`, backrefs, named groups, `d`;
   verify no crash and correct captures/indices.
7. Add a per-engine limit test (extended `tests/budget_test.lpr`): exceeding
   the limit yields `RangeError`, not a crash.
8. Run `./compile.sh`, `./tests/run_tests.sh`, ES5.1 and ES2015–ES2017
   Test262; check `bench/run_compare.py` on `regexp` and app-level so no
   regression is introduced.
9. Update `ARCHITECTURE.md` (§11, §15.19, §22/§24), `USER_API_MANUAL.md`,
   `PERFORMANCE_PROFILING.md`, checklist §19; remove the "recursive
   continuation matcher" limitation after completion.

**Risks and limitations.**

- An explicit stack moves the risk from stack overflow to heap growth:
  pathological patterns can still exhaust memory, so limits are mandatory.
- Catastrophic backtracking (`(a+)+$` etc.) does not disappear: a step limit
  bounds time but gives no polynomial guarantee.
- O(n²) start-position scanning in non-global mode remains; optimizing it
  (required literal/prefix analysis) is a separate task.
- The main risk is capture and lookahead atomicity semantics; lock it with
  tests before and after the rewrite.
- Limits must not be global: only per-engine fields, no singletons or shared
  state.

### 24.6. ASY-2: async/await (implemented)

**Status:** implemented after ASY-1. Async generators and `for await...of`
are implemented; top-level await is implemented in ASY-4 (§24.9) and was not
mixed into ASY-2/ASY-3a.

**Execution model.** An async function reuses the resumable `RunFrameCore` from
generators, but the body starts synchronously at call time and immediately
returns a Promise. `await` is a new suspension point (`opAwait`): the operand
value is passed to a Promise, the frame leaves `FFrames`, and resumption runs
from a Promise reaction through the microtask queue. On fulfillment `await`
returns the value; on rejection it injects an exception at the `await` point;
`try/catch/finally` use the ordinary VM handlers. `TJSFrame`/`TJSAsyncContext`
are GC-traced; the context holds the frame and result Promise, and reactions
hold the context.

**Promise integration.** `jsvm` does not depend on `jspromise`: introduce a
`TJSAsyncHost` (create Promise, resolve/resolve-value, add reaction, settle)
implemented by `TJSPromiseSupport`. This preserves the module order and
per-engine state. `await` on a non-Promise value still goes through a microtask
according to Promise reaction rules.

**Syntax/early errors.** Async function declarations/expressions,
object/class/static async methods, async arrows (`async x =>`,
`async (x) =>`); `await` only inside an async body, forbidden in parameters and
nested non-async functions; async generators are implemented in §15.63.
Async functions are not constructors and have no own `prototype`.

**Implementation/tests.** Async functions/arrows/methods, `await` as a
suspension point, fulfilled/rejected resume, `try/catch/finally`, await in
loops, Promise return/adoption, `%AsyncFunction%`, microtasks,
`this`/`arguments`, GC and debugger are supported. Tests:
`tests/cases/async_await.js`, `gc_test`, `debug_test`; the curated Test262
slice now includes async paths (7306/7306 files, 14419/14419 runs). Early
`super` errors in async functions/arrows and generated `dstr`, including
strict async for-await dstr, were closed in Waves 1–4.

### 24.7. ASY-3a: async iteration (implemented)

`for await...of` compiles to a hidden iterator variable, `await next()` and a
normal assignment/pattern; break/return/exiting outer loops perform
`await iterator.return()`. `Symbol.asyncIterator` is added to the heap; when
it is absent, a sync iterable is wrapped in an Async-from-Sync iterator that
awaits each result `value`. Async generators (`async function*`) are
implemented in §15.63; top-level await is in §24.9.

### 24.8. MOD-1/MOD-2/MOD-3: ES2015 modules (implemented)

The module goal (`TJSProgram.IsModule`), import/export AST, `jsmodules.pas`,
live-binding aliases, cyclic linking, per-engine cache, namespaces, and host
loader callbacks (`EvaluateModule`/`OnModuleResolve`/`OnModuleLoad`) are
implemented; details in §15.64. The test is `tests/modules_test.lpr`
(default/named/namespace imports, `export *`, live bindings, cycles, namespace
descriptors, block functions, cache, top-level `this`/var, and import-write
rejection). Dynamic `import()`/`import.meta` are implemented in MOD-4
(§15.65), import attributes/JSON modules in MOD-5 (§15.66); top-level await
is in §24.9.

### 24.9. ASY-4: top-level await (implemented)

**Contract decision.** Module evaluation moves to the ECMA asynchronous model:
`TJSEngine.EvaluateModule(ASource, ASpecifier)` keeps its name and `TJSValue`
result type, but now returns a **Promise** fulfilled with the root namespace.
A repeated call with the same specifier returns the same Promise and does not
restart evaluation. This is a deliberate breaking change; no synchronous
variant is kept. The Promise is returned for modules without top-level await
as well, making the contract uniform; parse/load/instantiate/link errors
remain synchronous (`EJSSyntaxError`/`EJSCompileError`/`EJSThrow`), while
execution/TLA errors arrive as rejection. `LastError` remains the synchronous
boundary channel and does not replace rejection.

**VM.** `TJSVM.Execute`/`RunFrame` must not be used for a TLA module:
`RunFrame` frees the frame in `finally`. An internal async-module entry is
added following `CreateAsyncCall`/`ResumeAsync`: completion Promise,
`TJSAsyncContext`, `StartAsyncAwait`, suspend/resume, a traced frame, and a
Pascal completion callback. No new opcode is needed: `opAwait` already
suspends a frame when the module proto is marked async. A module without TLA
uses the same entry and completes synchronously.

**Parser/compiler.** `await` is allowed only at module top level
(`FModuleGoal` + `FFunctionDepth = 0`), not inside nested non-async functions,
class field initializers, or the script goal. Top-level `for await` follows
the same rule. `TJSProgram.HasTopLevelAwait` and the module proto
`TJSFunctionProto.IsAsync` let `CompileAwait` accept the module.

**Module graph.** `TJSModuleRecord` gets a completion Promise, settled/rejected
flags, an error value, and a waiter list. DFS starts dependencies first;
dependencies outside the current cycle stack are awaited through their
Promises, while cycle edges are not awaited. `jmsEvaluating` no longer means
"ready": after settlement the record becomes `jmsEvaluated`/`jmsErrored`, and
waiters resume or reject. The namespace is still created before execution, so
its identity is stable.

**Execution boundaries.** Evaluation start runs under the current
`EvaluateModule` budget; continuation after `await` runs in
`DrainMicrotasks` or `ProcessDeferred`, without background threads. If a
host-gated Promise has not settled, the module Promise remains pending. A
paused debugger defers resume; one microtask error does not break the queue.
Pending contexts/Promises must be GC roots, and the frame is freed only after
settlement.

**Blockers/risks handled by the implementation.** (1) breaking API and all
examples/tests must be updated; (2) synchronous `RunFrame` does not survive a
suspend; (3) cycles + TLA require separating "in progress" from "dependency
settled"; (4) rejection must not be lost in `LastError`; (5) budget/cancel/
debugger across boundaries; (6) the host must pump `ProcessDeferred` for
external Promises; (7) at the ASY-4 stage the CLI had no module mode yet, so
TLA tests lived in `tests/modules_test.lpr` (W5 added the CLI module mode and
`module_cli_test.sh` for TLA via `--module`/`.mjs`); (8) documented status names
must match `TJSModuleStatus`.

**ASY-4 tests.** `tests/modules_test.lpr`: resolved/non-Promise await,
caught/uncaught rejection, graph order, a cycle with await, top-level
`for await`, a host-gated Promise through `ProcessDeferred`, GC between
boundaries, repeated call (same Promise), script-goal TLA rejection, nested
non-async functions, class fields, and static blocks. The same stage also adds compact
post-ES2017 edge tests for Promise/Error, String matchAll/replaceAll,
Iterator/Set, and RegExp indices/backreference.
### 24.10. Current plan and blockers

Synchronized with `docs/FUTURE_ES_FEATURES.md` §11. W3-0, stage A, stage B,
HOST-4, F12, BIN-3, HOST-1, and HOST-3 are closed. All Stage C work
(`C0`…`C4b`) is closed; after rep54 (confirms rep51) the only remaining
in-scope Test262 item is `$262.createRealm` (`manual_review`, scheduled as a
separate multi-realm session), while the other failed runs are
out-of-scope/accepted debt.
Stage D remains externally blocked. Every item requires green `./compile.sh`,
`./tests/run_tests.sh`, the relevant Test262 slice, and updated
`ARCHITECTURE.md`/`USER_API_MANUAL.md`/`AGENTS.md`/checklists.

**Status matrix (canonical):**

| Category | Scope | Rule |
|---|---|---|
| **Closed** | W3-0, stages A/B, `C0`/`R-1a`/`R-1b`/`C1`/`C2`, `C3a`/`C3b`, `C4a`/`C4b`, `HOST-4`, F12, `BIN-3`, `HOST-1`, `HOST-3`, Waves 1–2 semantic closeout, Wave 3 RegExp closeout, P1–P10 perf, post-C perf stages 1–4, W4–W7 (practical scope), rep47–rep51 in-scope fixes, `$262.IsHTMLDDA`, Intl INT-CORE (stub, 2026-12-27), and rep52–rep54 docs-only/classifier | do not reopen without regression; see §22.2 and §24.10.0 |
| **Planned / deferred (separate session)** | `$262.createRealm`: multi-realm `TJSRealm` refactor (separate global/intrinsics/env/Error prototypes, realm references on functions, `GetFunctionRealm`, cross-realm `instanceof`/prototypes/errors, `other.evalScript`), L, 2–4 sessions. Rep54 classify_exclusion scan: 275 files / 533 expected runs in normal mode; in the full `--include-all` run 551 failed runs with createRealm in source/features (394 with feature `cross-realm`) | do not fake a realm; not on the current critical path; until implemented tests remain `manual_review`/failing |
| **Accepted debt (unblocked)** | RegExp emoji string properties/lookbehind lazy/generated property tests; Windows symlink runtime untested (win64 compile ok); true parallel FS backend; DAP/remote, UI run history/open tabs; source maps external `url` sections and Error.stack synthesis; Intl practical plural/CLDR limits (including stub limits of new classes §15.81); GC generations/incremental and shape transitions | can be scheduled without external blockers; each item needs a test and explicit documentation |
| **Out of scope / external** | Stage D (`Temporal`, decorators, source phase imports, immutable AB, browser `Worker`/`importScripts`, full realm/async harness except the planned `$262.createRealm`), full CLDR/IANA tz, 100% ES2026 | not a blocker for accepted debt and not on the current critical path |

#### 24.10.0. Closed baseline (do not reopen without regression)

- W3-0 closed: Proxy/typed-array/Set/Promise/asyncDispose debt;
  R-1a/R-1b closed under ALG-3.
- Stage A closed: `MOD-4/5`, `OBJ-4/5`, `ASY-5/6`, `LIB-19`, `HOST-5/6`.
- Stage B closed: `BIN-4/1/6/5/2/3` (fixed-length), `OBJ-1/2` core, `HOST-4`,
  F12 host subset, `HOST-3` (Unicode 15.0.0), `HOST-1` + C4b
  (en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY + programmatic params/JSON/default locale).
- Baseline: `run_es5.py` 8087/8087 (15269/15269), `run_es2015.py` 7306/7306
  (14419/14419), full Test262 rep54 (confirms rep51) — **86 165 passed /
  17 587 failed / 103 752 runs (83.049%)**, timeout 0, crash 0, parse-error
  581, 294 fixtures excluded; local tests green.

**Factual out-of-scope/accepted debt counts (rep54, from
`tmp/repro/full_after_rep53.failures.csv` + Test262 metadata):** Temporal —
13 550 failed runs; full CLDR/Intl — `intl402` normal-mode exclusion
3 421 files / 6 842 expected runs, full run 5 618 failed runs with
`test/intl402/` path; emoji string properties — `generated property-escapes`
156 files / 312 failed runs (`emoji` path — 15 files / 30 runs);
source-phase-imports — 193 failed runs; decorators — 42 failed runs;
immutable ArrayBuffer — 131 failed runs; Symbol.toPrimitive — 32 failed runs;
UCD-fold (`Changes_When_*Casefolded`) — 2 files / 4 failed runs; `Atomics.wait`
`CanBlockIsTrue` — 7 files / 14 failed runs; `$262.agent` — 112 files / 224
expected runs in normal-mode exclude; `$262.AbstractModuleSource` — 12 files /
13 expected runs.

#### 24.10.1. Stage C — closed order (all items closed)

Combine items inside a stage only when they share the same module contour and
the same verification set. Do not mix RegExp VM, binary storage, Intl data, and
host async work.

| Stage | Scope | Depends on | Done when |
|---|---|---|---|
| C0 | R-1 RegExp: iterative fast path extended to simple branchless groups (`(a)*`, `(?:ab)*`, `(abc)+`); full explicit-stack in C0 — **NO-GO** (§24.10.1a) | none | **closed**: `regexp_r1_c0`, compile/run_tests, ES5/ES2015 Test262, RegExp slice vs baseline |
| R-1a | ALG-1m: defunctionalized CPS → explicit-stack VM + undo log + memoized failures for backref-free tails + per-engine limits | C0 | **closed** (2026-12-22): `regexp_r1_engine`, `regexp_r1_c0`, `budget_test`, 2·10^5 code units without SIGSEGV, RangeError only on NP-hard backref fragments, green Test262 |
| R-1b | ALG-2: Pike VM with tags for backref-free patterns, O(m·n) time/O(m) memory | R-1a | **closed** (2026-12-22): `regexp_r1_pike`, differential fuzz vs R-1a, `^a*$`/`.*`/`(ab)*` on 10^6 without RangeError, green Test262; R-1a fallback for Unicode/lookaround/backref/nullable quant |
| C1 | Binary buffer polish: fixed-length SAB slice/species, `maxByteLength`/`growable`, standalone fixed-length SAB Test262 cases; immutable ArrayBuffer deferred | BIN-1/2/3 | **closed** (2026-12-22): `sab_c1`; C1 slice at closure 6680/6680 (13183/13183) |
| C2 | Growable SharedArrayBuffer: `grow()`/`maxByteLength`, growable view length tracking, Atomics/wait/waitAsync on growable SAB, growable Test262 cases | C1 | **closed** (2026-12-22): `sab_c2`, growable SAB/Atomics/TypedArray Test262 6707/6707 (13237/13237), compile/run_tests |
| C3a | Host async contract: JS-visible non-blocking callbacks, sandbox/MemoryLimit/errors/lifecycle, ProcessDeferred/workers; no browser `Worker`/`importScripts` | F12, FS sandbox | **closed** (2026-12-22): §24.10.1c + USER_API_MANUAL §10.1 |
| C3b | Host async implementation per C3a: `fs.*` callback forms, deferred/worker delivery, sandbox invariants | C3a | **closed** (2026-12-22): `jsfs.pas`, `fs_test`, `workers_test`; true parallel I/O remains a host backend |
| C4a | Intl data policy: embedded base CLDR + optional per-engine JSON, en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY, CLDR 44/Unicode 15.1 (ICU 74.2), ≤ 4 MiB, fallback | HOST-1/HOST-3 | **closed** (2026-12-22): §24.10.1d |
| C4b | Intl expansion as one data package: `jsintldata.pas`, six locales (tr-TR/be-BY added 2026-12-22) and coordinated `NumberFormat`/`DateTimeFormat`/`Collator`/`PluralRules` options | C4a | **closed** (2026-12-22): `intl_c4b`, `intl_tr`, `intl_be`, `intl_options`, `intl_programmatic_test`, `intl_file_test`; Collator fallback; intl402 outside the curated slice |

Ordering and anti-blocking rules:
- All Stage C work (`C0`…`C4b`) is closed. Stage D covers external blockers
  only; the next unblocked track is post-C stabilization under the matrix
  above, not Stage D.
- `C1 -> C2`: do not start growable SAB before fixed-length buffer invariants are closed.
- `C3a -> C3b`: do not implement parallel/non-blocking I/O without a sandbox/lifecycle contract.
- `C4a -> C4b`: do not claim “full Intl” without a data policy; expand only listed locales.
- Safe parallelism is only `C3a`/`C4a` (docs/decisions) and `C4b` after `C4a` when it does not touch binary/RegExp/worker runtime.

**C1 result (2026-12-22).**

- `SharedArrayBuffer.prototype.slice` now uses
  `constructor[Symbol.species]` (default `%SharedArrayBuffer%`) and validates
  the shared type, identity, and minimum result length; an `undefined` end
  means `byteLength`.
- Fixed-length SAB already had `byteLength`/`maxByteLength`/`growable` and
  `slice`; species routing and the local `sab_c1` test were added.
- `run_es2015.py` now includes `built-ins/SharedArrayBuffer/` for fixed-length
  cases. It explicitly excludes C2/growable (`prototype/grow/*`, growable
  variants of `growable`/`maxByteLength`, `options-maxbytelength-*`),
  allocation-limit, realm-harness, and immutable ArrayBuffer
  (`sliceToImmutable` and related): the immutable proposal semantics are not
  fixed for the target subset.
- Verification: `./compile.sh`; `run_tests.sh` 109 ok (with `fpc` in `PATH`);
  ES5 8087/8087 (15269/15269); ES2015–ES2026 C1 slice at closure 6680/6680
  (13183/13183).



**C2 result (2026-12-22).**

- `TJSSharedBufferData` gained `MaxByteLength`/`Growable`/`Grow`: the backing
  store grows via `ReallocMem` under `Lock`, new bytes are zeroed; shrinking or
  exceeding `maxByteLength` throws `RangeError`.
- `SharedArrayBuffer(length, {maxByteLength})` creates a growable SAB;
  `growable`/`maxByteLength` reflect the store, and `prototype.grow` validates
  receiver/growable/bounds. The practical length cap is `1 shl 40` (a
  `RangeError`, not OOM); the “object → Data Block” order is preserved for
  `data-allocation-after-object-creation`.
- Shared `TJSArrayBuffer.Bytes`/`ByteLength`/`MaxByteLength` read the store
  dynamically; auto-length typed arrays and DataView track growth, and Atomics
  works on growable SAB.
- `tests/cases/sab_c2.js`; the C2 Test262 slice includes
  `built-ins/SharedArrayBuffer` grow/growable/options/maxByteLength and
  Atomics.
- Limitation: `grow` serializes store mutation with its lock, but concurrent
  byte access during growth and exact per-engine `MemoryLimit` accounting for
  grown memory remain host responsibilities/approximate; C2 tests cover JS
  semantics and worker sharing, not grow/access races.
- Verification: `./compile.sh`; `run_tests.sh` 110 ok; ES5 8087/8087
  (15269/15269); ES2015–ES2026 6707/6707 (13237/13237). Cross-realm SAB and
  immutable ArrayBuffer remain outside the slice.


#### 24.10.1c. C3a/C3b — host async contract and minimal implementation

**C3a contract (fixed).**

- Engine-level asynchrony means the JS result is delivered through a callback
  on the per-engine deferred queue, not as a blocking return. The engine
  creates no background threads or global queues.
- The host must pump `ProcessDeferred`/`Evaluate`/`Poll` (for workers); the
  callback receives `(err, data)` exactly once. `err` is `null`/`undefined` on
  success, otherwise an Error value.
- Sandbox checks happen before queueing: per-engine root, options, rejection of
  absolute/`..`/symlink paths, UTF-8 at the boundary. Async forms cannot bypass
  sandbox errors.
- Callback values and queue entries are GC roots; `Detach`/`DisableFileSystem`
  removes `fs`, but already queued callbacks may complete on the next
  `ProcessDeferred`. After engine `Destroy` the queue is gone; no background JS
  calls remain.
- Worker FS stays host-driven: the worker event loop (`Poll`) delivers
  callbacks; there is no browser `Worker` global/`importScripts`.
- C3b minimal implementation: `fs.*` keeps a synchronous core, while async
  forms perform the operation immediately, copy the result, and post the
  callback to the deferred queue. This does not promise OS-level parallel I/O;
  a truly parallel backend is the host's responsibility and can be added
  without changing the JS contract.

**C3a/C3b result (2026-12-22).**

- The contract is fixed here and in `USER_API_MANUAL` §10.
- `jsfs.pas` already provides callback forms for `readFile/writeFile/
  appendFile/stat` and `(err, data)` errors; `tests/fs_test.lpr` covers
  deferred callbacks, errors, sandboxing, and re-enabling.
- `ProcessDeferred`/worker `Poll` remain the only delivery mechanism; there
  are no background threads or global scheduler.
- Limitation: true parallel I/O and cancellation of long operations are not
  part of the engine contract; they belong to the host backend.


#### 24.10.1d. C4a — Intl data policy (closed, decision fixed)

**Decision.**

- Initial C4b locale set: **en-US, ru-RU, de-DE, fr-FR**, with **tr-TR** and
  **be-BY** added on 2026-12-22; `root` and `en-US` remain the fallback chain. Other locales
  are not claimed as supported: `supportedLocalesOf` returns only implemented
  ones.
- Base data is **embedded**: `scripts/gen_intl_data.py` generates
  `src/jsintldata.pas` (immutable Pascal tables/constants). The host may
  explicitly load additional locales from a UTF-8 JSON file
  (`TJSEngine.LoadIntlLocale`/`RegisterIntlLocaleJSON`) or supply them
  programmatically via `TJSEngine.RegisterIntlLocale` +
  `TJSIntlLocaleParams`; this is per-engine, with no directory scan, network
  loading, or global registry.
- **Decision 2026-12-22:** full CLDR is not on the plan. The built-in set is
  sufficient; instead, programmatic locale parameters, per-engine
  `IntlDefaultLocale` (default/fallback), and practical JS options
  (`numberingSystem`, `calendar`, `hourCycle`, `timeZone`, `currencyDisplay`,
  `signDisplay`, `numeric`, `caseFirst`, `usage`) were added.
- Source/version are pinned in the generator and docs: **CLDR 44 / Unicode 15.1 (ICU 74.2)** for Intl data; RegExp tables are Unicode 15.1, normalization tables in `jsunidata.pas` are Unicode 15.0.0 (see §15.80). The
  version is part of the contract; upgrading is a separate change with
  regeneration and tests.
- Size target for generated data of the six locales: **≤ 4 MiB**. If
  Collator data exceeds it, non-English `Collator` uses root/en-US fallback,
  while Number/DateTime/PluralRules get full data for the selected locales.
- Fallback: exact locale → language → `IntlDefaultLocale` → `en-US`; an
  unsupported locale is never silently presented as fully supported.
- Generated data is read-only; multiple engine instances share the same
  constants with no shared mutable state.
- C4b added tests: `intl_es6.js`, `intl_c4b.js`, `intl_tr.js`,
  `intl_be.js`, `intl_options.js`, `intl_file_test.lpr`,
  `intl_programmatic_test.lpr` —
  `supportedLocalesOf`/fallback, NumberFormat/DateTimeFormat/PluralRules,
  Collator fallback, programmatic/JSON/default locale.

**Boundaries.** Full CLDR, all locales, the timezone database, and
locale-sensitive collation outside the selected set are **not on the plan**
(decision 2026-12-22); they are neither blockers nor C4b regressions. Needed
locale parameters are set programmatically/via JSON; the default locale is
`IntlDefaultLocale`.


**C4b result (2026-12-22).**

- Added `src/jsintldata.pas` (generated by `scripts/gen_intl_data.py`):
  read-only NumberFormat/DateTimeFormat tables for
  en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY, CLDR 44/Unicode 15.1 (tr-TR adds
  `PercentBefore`, `TRY`=`₺`, `ÖÖ`/`ÖS`, and cardinal one/other; be-BY adds
  NBSP grouping, space before `%`, `BYN`=`Br`, `DD.MM.YYYY`,
  cardinal one/few/many/other, and ordinal few/other).
- `jsintl.pas` now uses locale separators/currency patterns, date order,
  12/24-hour time and AM/PM; `PluralRules` implements cardinal categories for
  en/de/fr/ru/tr (ordinal is en-US; others return `other`).
- `getCanonicalLocales`, `resolvedOptions.locale`, and
  `supportedLocalesOf` respect the supported set; fallback is
  exact→language→`IntlDefaultLocale`→`en-US`.
- Non-English `Collator` uses root/en-US behavior (locale-sensitive collation
  is outside the C4b data budget), while supporting `numeric`, `usage`,
  `caseFirst`, and `sensitivity`.
- Added loading of additional locales from JSON files:
  `TJSEngine.LoadIntlLocale`, `TJSEngine.RegisterIntlLocaleJSON`; entries go
  into a per-engine registry, and `supportedLocalesOf`/`resolvedOptions` see
  them only in that engine. Test `tests/intl_file_test.lpr`.
- Added programmatic parameters: `TJSEngine.RegisterIntlLocale`,
  `TJSIntlLocaleParams`, `DefaultIntlLocaleParams`; per-engine default locale
  `TJSEngine.IntlDefaultLocale` (unknown locale raises `EInvalidOp`). JS
  options: `numberingSystem`, `currencyDisplay`, `signDisplay`, `calendar`,
  `hourCycle`, `timeZone` (UTC/local), `usage`, `caseFirst`, `collation`,
  `numeric`, min/max digits.
- Tests: `tests/cases/intl_es6.js`, `intl_c4b.js`, `intl_tr.js`, `intl_be.js`,
  `intl_options.js`, `tests/intl_file_test.lpr`,
  `tests/intl_programmatic_test.lpr` (JSON/programmatic/default/isolation).
  The Test262 slice remains 6707/6707 (13237/13237) because intl402 is not in
  the curated subset.
- Limitations: full CLDR, the IANA timezone database, long/flexible date-time
  formats, and locale-sensitive collation are **not on the plan** (decision
  2026-12-22); locale parameters are set programmatically/via JSON. All Stage
  C work is closed; the next unblocked track is post-C stabilization (§24.10),
  while Stage D remains externally blocked.

#### 24.10.1a. C0 — detailed plan (R-1 RegExp explicit-stack spike)

**Historical plan:** C0 is closed, and ALG-3 later closed R-1a/R-1b
(§24.10.1b). This is the decision context, not active work.

**Problem.** The continuation matcher (`Match*Cont` + `RunCont`) uses native
Pascal stack depth (`FMatchDepth`); `CurrentDepthLimit` cuts long subjects
(512 when length > 2000, else 2400). Simple atoms (`rnChar/rnAny/rnClass/
rnProperty`) are already iterative in `MatchQuantCont`, but quantified groups
(`(a)*`, `(?:ab)*`, alternation inside groups) take the recursive path and hit
`RangeError` on long inputs.

**C0 goal.** Remove native-stack dependence for deterministic quantifiers over
"simple" group bodies/sequences with no internal branch choices; keep a
correct catchable `RangeError` for remaining complex cases and prototype an
explicit stack.

**Non-goals.** Full matcher bytecode VM, linear-time catastrophic-backtracking
elimination, or RegExp semantics changes.

**Implementation steps.**

1. **Baseline behavior capture (no semantic change).**
   - Add local tests for `/(a)*$/` on 100000 `a`, `/(?:ab)*$/` on a long
     string, `/(a|b)*$/` (still complex), and nested/capturing groups.
   - Add a focused regexp micro-bench/smoke.

2. **Extend iterative fast path to simple groups.**
   - Classify "simple quantifier body": simple atom OR capturing/non-capturing
     group whose body is one alternation, one sequence of simple atoms with no
     nested quantifiers/alternation/lookaround/backref branch choices.
   - Match iteratively by advancing through the body sequence; keep a position
     list (`TList`, no dynamic arrays) for greedy/lazy backtrack by positions.
   - Preserve captures: record last successful iteration start/end for
     capturing groups; clear body captures before retries.

3. **Explicit-stack prototype for remaining complex path (spike).**
   - Move continuation execution to a driver loop: replace native recursion in
     `RunCont -> Cont.Run -> ...` with an explicit task stack (`TList` of
     records/objects with kind+pos+cont+caps snapshot).
   - Keep continuation objects as transition data but remove native depth on
     long successful chains.
   - If semantics/perf regress, do not make default; keep step 2 and record a
     go/no-go decision.

4. **Verification and measurement.**
   - `./compile.sh`, `./tests/run_tests.sh`.
   - RegExp slice: `python3 tests/test262/run_es2015.py --jobs 8 --filter built-ins/RegExp --filter language/literals/regexp`.
   - Full subset should remain no worse than 6707/6707.
   - Bench: `python3 bench/run_compare.py --runs 3` and/or focused regexp bench;
     compare before/after on long `(a)*`, `(?:ab)*`, existing regexp cases.

5. **Docs and decision.**
   - Update `src/jsregex.pas` header/comments.
   - Update `docs/ARCHITECTURE*.md` R-1 status/limits/decision.
   - Update `AGENTS.md`/`FUTURE_ES_FEATURES.md` only per actual outcome
     (closed/partial/not accepted).

**Risks.** Capture reset on backtrack, lookahead/lookbehind atomicity,
backreferences, explicit-stack allocation overhead; full explicit stack may be
too invasive for C0.

**C0 result (2026-12-22) and go/no-go.**

- Steps 1, 2, 4, 5 done. Added `IsSimpleQuantAtom` and extended the iterative
  `MatchQuantCont`: end-position list (`TList`, no dynamic arrays), greedy/lazy
  backtrack by positions, capture restoration for the last accepted iteration,
  `FMatchSteps` guard, empty-match termination, `Min`/`Max` and zero-length
  guards.
- Simple body: `rnChar/rnAny/rnClass/rnProperty` plus `rnGroup` with one
  alternative/sequence of simple atoms and no inner quantifiers/alternation/
  lookaround/inline modifiers/backref branches. `(a)*`, `(?:ab)*`, `(abc)+`,
  `(ab)*(c)` now match 10^5+ code units without native-stack overflow;
  branching patterns like `(a|aa)*` keep the catchable `RangeError`.
- New regression test `tests/cases/regexp_r1_c0.js` (`.expected`).
- Verification: `./compile.sh`, `./tests/run_tests.sh`, `run_es5.py`
  8087/8087 (15269/15269), `run_es2015.py` 6707/6707 (13237/13237). On an
  expanded RegExp slice of 1087 files (2162 runs) results matched baseline
  823/1087 (1634/2162); remaining failures are outside the curated subset
  (named groups, unicode property escapes, modifiers, annexB compile, etc.).
- Focused smoke on 2000 `a`: 30 runs of `^(a)*$`, `^(?:ab)*$`, `^a*$` — 15 ms.
- **Go/no-go for full explicit-stack driver (step 3): NO-GO for C0.** Replacing
  the continuation matcher with a general explicit-stack/undo-log engine
  touches ~700 lines of `src/jsregex.pas` and lookbehind/inline-modifiers/
  backref/capture rollback with high semantic-regression risk; simple and
  branchless-group long patterns are already covered by step 2, while
  catastrophic branching patterns (`(a|aa)+`, `(a+)+`) are not solved by stack
  replacement alone and remain guarded by per-match `RangeError`. Keep full
  explicit-stack (variant B, §24.5) as a separate isolated project triggered
  by concrete demand for 10^6 code units on branching groups, without
  blocking C1/C2.
- **Revision (2026-12-22):** independent algorithm analysis showed that
  replacing the native stack alone is not a full guarantee: with NP-complete
  backrefs a budget is unavoidable, while backref-free patterns admit a
  provably linear Pike VM. **ALG-3** accepted (§24.5), implementation in
  §24.10.1b; prioritized ahead of `C1`. R-1a shipped the same day.

**R-1a result (2026-12-22).**

- `src/jsregex.pas`: recursive `Match*Cont`/`MatchSeq`/`MatchAlt`/`MatchAtom`
  replaced by `ExecProgram` (states `skCont/skAlt/skSeq/skQuant/skAtom`,
  frames `rfFinal/rfAccept/rfLookEnd/rfSeq/rfGroup/rfQuant/rfFlags`, choices
  `ccAlt/ccQuantStop/ccQuantMore`, undo log).
- Capture rollback uses `UndoSetCap`/`UndoSetFlags`/`UndoRollback`.
  Continuations are immutable `TRegCont` snapshots: frames are copied when a
  choice is created, so the forward pass may pop/recycle pooled objects while
  backtracking restores the exact frame state.
- Snapshots are interned by `TRegContTable` on full frame content; `ContId`
  is a stable memo key. A failed key is
  `(ContId, StatePtr, StateIndex, Pos, Flags, CountKey)`; `CountKey`
  canonicalizes the repetition count (`Count > Min` are equivalent when
  `Max < 0`) and is required, otherwise `b*b+` is memoized incorrectly.
- `FHasBackref` is computed from the AST; memoization is disabled when
  backrefs are present because failure may depend on captures.
- Lookaround runs nested `ExecProgram` with a shared undo log and
  `REGEXP_LOOK_DEPTH_LIMIT = 64`; positive lookahead is atomic, lookbehind
  tries candidate starts and requires ending exactly at `APos`.
- Tests: `regexp_r1_engine.js` covers long `^a*$`/`^(ab)*$`, captures,
  lookbehind, backrefs, named groups, `d` indices, lazy, `b*b+`, `(a|ab)c`,
  sticky; `regexp_r1_c0.js` now asserts successful `(a|aa)*$` on a long
  subject; `budget_test.lpr` asserts `RegExpStepLimit` and a catchable
  `RangeError` on a backref pattern with a small limit.
- Verification: `./compile.sh`; `./tests/run_tests.sh` with `fpc` available in
  `PATH` (107 ok; without it host tests are silently skipped); `run_es5.py`
  8087/8087 (15269/15269); `run_es2015.py` 6707/6707 (13237/13237).
- Limitation R-1a: very large backref-free branching with expensive
  continuation keys can still hit the step limit. R-1b (Pike VM, O(m·n), no
  budget) closes this.

**R-1b result (2026-12-22).**

- `src/jsregex.pas`: the AST is compiled to `TPikeProgram`
  (`poNode/poSplit/poJmp/poSave/poClear/poMatch`); `ExecPikeAt`/`PikeRun`
  implement leftmost-first simulation with capture and `d`-index tags.
- `PikeAddThread` resolves epsilon transitions explicitly (no native
  recursion), dedups by `(PC, pos)`, and stores caps only at terminal
  instructions; `poClear` resets quantifier-body captures before each
  iteration.
- Unanchored search does not restart the VM at every start position: start
  threads are appended to the prioritized list as matching advances, and
  `(PC, pos)` dedup keeps O(m·n); a match from an earlier start has priority.
- Engine selection: Pike only without backrefs/lookaround/Unicode and without
  quantifiers over nullable bodies; otherwise R-1a. This preserves exact ES
  RepeatMatcher empty-iteration semantics (`()?`, `(a?)*`, `(a*)*`).
- `TPikeProgram.Add` is bounded by `PIKE_MAX_INSTS = 200000`; `EPikeTooBig`
  is caught and the pattern falls back to R-1a.
- Verification: `regexp_r1_pike.js`; Pike-vs-R-1a fuzz (patterns/flags);
  `run_es5.py` 8087/8087 (15269/15269); `run_es2015.py` 6707/6707
  (13237/13237); `run_tests.sh` 108 ok.
- Stress: `^a*$`, `^.*$`, `^(ab)*$`, `^(?:a+b)*$` on 10^6 code units without
  `RangeError`; `^(a|aa)*b$` on 4000 returns a correct fast `false`.

#### 24.10.1b. R-1a/R-1b: implementing ALG-3 (closed)

**Principle.** No native backtracking stack: the CPS matcher is
defunctionalized into an iterative driver with explicit heap structures
(`TList` descendants, no generics/dynamic arrays):

- continuation frames (`rfFinal/rfAccept/rfLookEnd/rfSeq/rfGroup/rfQuant/
  rfFlags`) and choice points (`ccAlt/ccQuantStop/ccQuantMore`) are heap
  objects; a choice stores its position, `UndoMark`, state id, and an immutable
  `TRegCont` continuation snapshot;
- `TRegCont` snapshots copy frame contents and are interned by
  `TRegContTable` on full content; rollback restores the continuation by
  copying frame fields, so the forward pass may pop and recycle pooled objects;
- `UndoLog` — capture and inline-flag (`i/m/s`) changes; rollback by mark
  instead of copying `TRegCaps` (~2 KB) per frame;
- `memo` (R-1a) — failed `(ContId, StateId, Pos, Flags, CountKey)` keys for
  backref-free tails; `ContId` is the exact interned continuation id and
  `CountKey` canonicalizes the repetition count; disabled with backrefs;
- step-by-step equivalence with CPS semantics: greedy/lazy quantifiers,
  alternative order, capture reset inside quantifiers, atomic positive
  lookahead, negative lookahead/lookbehind, backrefs, inline modifiers,
  `g/i/m/y/s/d/u/v`, UTF-16 code units/surrogate pairs.

**R-1a (ALG-1m) steps.**

1. [done] Per-engine limits in `TJSHeap`: `RegExpStackLimit` (frames +
   choice points) and `RegExpStepLimit`, exposed via `TJSEngine`; `TJSRegExp`
   reads them from `AHeap` at construction; exceeding throws `EJSThrow` with
   `RangeError: regular expression too complex`, `0` = unlimited, counters
   reset on each `ExecAt`.
2. [done] In `src/jsregex.pas` added frame/choice/undo/memo/continuation
   classes and iterative `ExecProgram`; removed recursive `Match*Cont`/
   `MatchSeq`/`TryQuant`/`MatchAtom`/`MatchAlt`.
3. [done] Lookaround runs nested `ExecProgram` with its own
   `ContStack`/`ChoiceStack` and shared `UndoLog`: native recursion only by
   lookaround nesting depth (bounded by `FLookDepth`); positive lookahead
   stays atomic; lookbehind tries candidate starts and requires ending exactly
   at `APos`.
4. [done] Tests: `tests/cases/regexp_r1_engine.js` (2·10^5 code units:
   `^a*$`, `^(ab)*$`, captures, lookbehind, backrefs, named groups, `d`,
   lazy, `b*b+`, `(a|ab)c`, sticky), `regexp_r1_c0.js` (successful
   `(a|aa)*$`), `budget_test.lpr` (`RegExpStepLimit` on a backref pattern).

**R-1b (ALG-2) steps.**

5. [done] Static AST analysis (`HasBackref*`, `HasLookaround*`,
   `HasNullableQuant*`) selects the engine before `ExecAt`: Pike VM for
   backref-free/lookaround-free/non-Unicode patterns without quantifiers over
   nullable bodies, otherwise R-1a.
6. [done] Pike VM: priority thread list (leftmost-first), capture/`d`-index
   tags, ε-closure dedup by `(state, pos)`, `poClear` resets quantifier-body
   captures every iteration; O(m·n) time, O(m) memory, no budget. The program
   is bounded by `PIKE_MAX_INSTS`; exceeding it falls back to R-1a.
7. [done] Pike-vs-R-1a differential fuzz (patterns/flags), `^a*$`, `.*`,
   `(ab)*`, `(?:a+b)*` stress on 10^6 without `RangeError`,
   `(a|aa)*b$` on 4000 fast `false`; `regexp_r1_pike.js` and Test262 green.

**Done when.** `./compile.sh`, `./tests/run_tests.sh`, `run_es5.py`
8087/8087, `run_es2015.py` 6707/6707, expanded RegExp slice without
regressions, zero SIGSEGV on 10^6 stress, docs/USER_API_MANUAL updated.

#### 24.10.2. Stage D — external blockers

- `HOST-2` (`Temporal`), decorators, source phase imports —
  only after Stage 4/final semantics.
- Immutable ArrayBuffer — in C1 only if semantics are fixed; otherwise D.
- Browser `Worker` global/`importScripts` — separate product/host contract.
- Full cross-realm Test262/harness — **except the planned
  `$262.createRealm`** (separate multi-realm session, §24.10 matrix; not Stage D, not OOS).

#### 24.10.4. Post-C performance plan

The goal is to optimize the `RunFrameCore` hot loop, calls, and property lookup
without changing ECMAScript semantics. The order is topological: independent
low-risk local changes first, then object-model/cache changes, and finally the
invasive frame trampoline. Each step depends only on earlier ones; `P1`–`P5`
may run in parallel if edits to the same file are not mixed.

| Step | Work | Modules | Depends on | Risk / criterion |
|---|---|---|---|---|
| **P1** | Lazy `Line`/`Col` in `RunFrameCore`: remove per-instruction updates; compute only for debugger, `ThrowError`, `DebugExceptionStop`, `DebugReturnStop`, `EJSThrow`/`EJSBudgetExceeded` | `jsvm.pas` | — | low; line/column diagnostics and debugger stay unchanged |
| **P2** | `FArgsPool: TList` pool for `TJSValueList`: `AcquireArgsList`/`ReleaseArgsList`, replace `Create/Free` in `opCall`, `opCallEval`, `opTailCall`, `opConstruct`, `opCallSuper`, and spread variants | `jsvm.pas` | — | low; pool cap/clearing, no leaks or stale values |
| **P3** | `jvkNumber` fast paths: `opAdd`/`opAddSlot`/`opAddSlot2`, `opSub/Mul/Div`, slot `Pre/PostInc/Dec` without `AddValues`/`ToNumeric` for numbers | `jsvm.pas` | — | low-medium; non-number branches and `-0`/`NaN`/BigInt keep semantics |
| **P4** | Lazy `TJSFrame` lists (`Arguments`, `EnvStack`, `TryDepths`, `SuspendedStack`) and nil-safe `Trace`/`Destroy` | `jsvm.pas` | — | low; fewer allocations before the frame pool |
| **P5** | `TJSObject` bit flags (`jofIsArray`, `jofIsProxy`, `jofIsIntegerIndexed`, `jofIsFunction`), set in constructors, replace VMT checks in hot paths | `jscore.pas`, `jsvm.pas` | — | low-medium; all subclasses set flags, `TJSArguments` clears the array bit |
| **P6** | Peephole merge of numeric comparisons (`opLt/Gt/Le/Ge/StrictEq/StrictNe`) with a following `opJumpIfFalse`: direct `Double` branch without boolean allocation | `jsvm.pas` | P3 | medium; `NaN`, backedge/GC safe point, correct target |
| **P7** | `NameId` in `TJSProperty`/`TJSPropertyMap`: `FindById`/`BucketForId`, `GetById`/`PutById`, pass `C.NameId` from the constant pool to `opGetProp`/`opPutProp` | `jscore.pas`, `jsvm.pas` | P5 (order; technically independent) | medium; string fallback for dynamic keys and host paths |
| **P8** | Monomorphic IC for `opGetProp`/`opPutProp`: `FShapeVersion` in `TJSObject`, `TJSPropCacheEntry` in `TJSChunk`, invalidation on `Put/Delete/Clear/TrySetPrototype`, excluding array/proxy/typed | `jscore.pas`, `jsopcode.pas`, `jsvm.pas` | P5, P7 | medium-high; correct invalidation, own data properties only |
| **P9** | `FFreeFrames` pool + `TJSFrame.Reset` (AddRef/Release proto, clear lists), return frame in `finally` with a pool cap | `jsvm.pas` | P4 | medium; frame lifecycle and GC tracing |
| **P10** | Iterative Frame Trampoline for synchronous slot-based script functions: `opCall` → frame from pool, `opReturn`/exception unwind without Pascal recursion; separate stage for debugger/finally/GC | `jsvm.pas` | P2, P4, P9 | high; call, exception, debugger, and GC-root semantics |

Execution order: **P1 → P2 → P3 → P4 → P5 → P6 → P7 → P8 → P9 → P10**.
P1–P5 are simple independent work; P6 follows P3; P7–P8 cover property lookup;
P9–P10 cover the frame/call trampoline. Do not mix RegExp/Intl/binary modules
into this plan. Verification follows `AGENTS.md`: `./compile.sh` plus relevant
tests/benchmarks after each step; full `run_tests.sh`/Test262 only on explicit
request or when needed to assess risk.

**Status (2026-12-23):** P1–P10 are implemented and verified by the build,
targeted local tests, `debug_test`/`budget_test`/`gc_test`, the full ES5.1
Test262 (8087/8087, 15269/15269), and the full curated ES2015–ES2026 Test262
(7306/7306, 14419/14419). Further perf work outside this plan: generational/
incremental GC, shape transitions, and additional inline caches.

#### 24.10.5. Remaining post-C plan (combined waves)

To reduce the number of iterations, the remaining items are grouped by module
contour and safe parallelism. Tracks inside a wave may run in parallel, but
edits to one file must not be mixed and RegExp/binary/Intl/host-async tracks
must not be combined in one change.

| Wave | Combined items | Depends on |
|---|---|---|
| **W4. Residual correctness** | semantic residual (direct eval `super`, static field `super`, strict async for-await dstr, `DisposableStack`/`AsyncDisposableStack`, using early errors, `$<name>` without captures, `\u{...}` in names) + RegExp residual (emoji string properties, heavy generated-test audit, `i` property escapes) | — |
| **W5. Memory & host** | GC/weak semantics (ephemeron fixpoint, symbol GC/weak-symbol identity) + SAB grow/accounting + CLI module mode + async FS backend/binary API/Windows symlink | W4 |
| **W6. Product surface** | tooling (`console`, source maps, heap snapshot, profiler/DAP/UI) + Intl extension (plural/collation for JSON locales, `currencyDisplay:"name"`) | closed C4b/debug API; may run in parallel with W5 |
| **W7. Further performance** | additional inline caches (inherited property + shape epoch), direct-stack args for the call fast path; generational/incremental GC and shape transitions | W4, W5 |

Order: **W4 → (W5 ∥ W6) → W7**. `Stage D` remains externally blocked and is
not on the critical path. Full `run_tests.sh`/Test262 runs are performed on
explicit request or when necessary to assess risk (`AGENTS.md`).

**Status W4–W7 (2026-12-23):** W4–W7 are implemented in the practical scope:
semantic residual and `DisposableStack`/`AsyncDisposableStack`, ephemeron GC
and symbol GC, CLI module mode (bare/`file://`), binary FS, SAB grow
accounting, `console`/source maps (sections/names/sourcesContent)/heap
snapshot, host profiler API, UI persistent breakpoints, Intl plural/collation/
`currencyDisplay:"name"`, non-BMP case folding, inherited-property IC/shape
epoch, and direct-stack call fast path. Accepted debt: emoji string
properties/lookbehind lazy/generated property tests; Windows symlink runtime
untested; true parallel FS backend; DAP/remote, UI run history/open tabs;
source maps external `url` sections/Error.stack synthesis; Intl practical
plural/CLDR limits; GC generations/incremental and shape transitions.

#### 24.10.6. Post-C performance plan stages 1–4 (2026-12-23, closed)

Stages 1–4 are implemented: dense fast paths for `Array.push/pop/shift/unshift`,
O(1) tombstones in `TJSPropertyMap` + MRU cache, lightweight `TJSRegExpResult`
with lazy `index/input/groups`, and `opGetThisProp`/`opGetSlotProp`/
`opGetSlotPropDyn` superinstructions with IC. Full `run_tests.sh`, Test262
7306/7306 (14419/14419), and ES5 8087/8087 (15269/15269) are green. OrderBook
ES5 median: 8472 ticks/sec; app_bench: 82.2 ticks/s; OrderBook opcode profile:
52,955,762 → 47,492,184 instructions (about −10%). Microbenchmarks/details in
`docs/CROSS_ENGINE_BENCHMARKS.md` and `docs/PERFORMANCE_PROFILING.md`.

#### 24.10.7. Full Test262 run with an explicit `$262` harness (2026-12-23)

**Decision.** The curated `run_es5.py`/`run_es2015.py` remain regression
slices; for an honest corpus-wide measurement a separate
`tests/test262/run_full.py` walks every `test/**/*.js`, classifies each
exclusion explicitly, and publishes the report with the excluded-test list.
This is a support measurement, not a claim of 100% ES2026 conformance.

**Explicit `$262` harness.** `tests/test262/harness/262.js` defines the host
object `$262` with `global`, `evalScript`, `detachArrayBuffer` (via
`ArrayBuffer.prototype.transfer`), and `gc` (via a temporary native CLI hook).
`print` is wrapped to record `Test262:AsyncTestComplete`/
`Test262:AsyncTestFailure`. The host object also provides `IsHTMLDDA` via the
hidden hook `__corvus_test262_ishtmldda__` (implemented in rep50). Unavailable
capabilities (`createRealm`, `agent`, `AbstractModuleSource`) are not stubbed:
tests requiring them are excluded with an explicit reason; `$262.createRealm`
is `manual_review` until a separate multi-realm session.

**CLI.** `JScript --test262-harness harness.js test.js` creates an engine,
registers a temporary native `gc` (calls `TJSEngine.CollectGarbage`), evaluates
the harness as a separate script goal (so the test's `"use strict";` does not
enter the harness), then the test, and pumps the per-engine deferred/timer queue
until it is empty or the async test completes. The normal CLI mode is
unchanged.

**Exclusion classification.** Reasons are recorded in the `run_full.py` JSON
report (`exclusion_categories`, `exclusion_details`, `feature_not_implemented`,
`known_failure_by_feature`, `run_categories`, `failure_buckets`) and in the
`--results-out` (JSONL), `--excluded-out` (CSV), `--failures-out` (CSV), and
`--log-out` (LOG) artifacts. Categories/reasons: `fixture`; `host-required`
(`$262.createRealm/cross-realm`, `$262.agent`, `$262.AbstractModuleSource`);
`harness-limitation` (`flag:...`, `flag:raw+async`);
`feature-not-implemented` (`feature:...`, `feature:Intl402/full-Intl`);
`parse-error` (`decode:utf-8`). With `--include-all` all non-fixture
exclusions are lifted. `$262.IsHTMLDDA` is implemented (rep50) and since rep53
is in `SUPPORTED_FEATURES` (not `host-required`). Supported features are an
explicit list in `run_full.py` matching the
implemented subset; module/Intl/Temporal/decorators/new iterator and RegExp
proposals and other unimplemented features are listed verbatim in the report.
Module-goal tests (`flags: [module]`) run via
`JScript --test262-harness-module`: the harness is evaluated as a classic
script in the global realm, then the test as an ES module through the local
file loader (`TCLIModuleLoader`); the test file stays in place so relative
imports and `*_FIXTURE.js`/JSON resolve from its directory. `run_full.py`
supports `--flag module` and `dynamic-import`, `import.meta`,
`import-attributes`, `json-modules`, `top-level-await`,
`arbitrary-module-namespace-names`, `export-star-as-namespace-from-module`;
`import-defer`, `import-text`/`import-bytes`, `source-phase-imports`,
`ShadowRealm`, `nonextensible-applies-to-private` remain
`feature-not-implemented`, while `$262.AbstractModuleSource` is `host-required`.

**Status (2026-12-28, rep53–rep54).** `tests/test262/run_full.py` in rep53
removed `$262.IsHTMLDDA` from `host-required` and added it to
`SUPPORTED_FEATURES`; targeted `--feature IsHTMLDDA` — 42 files / 84 runs,
**84/84 passed**, 0 excluded, 0 failed. Full run rep54
(`--include-all --jobs 16 --timeout 300`, Test262 commit
`e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2, 2026-12-28
12:22→12:31 UTC, 585.7 s) produced: **86 165 passed /
17 587 failed / 103 752 runs = 83.049%**, timeout 0, crash 0, parse-error 581,
294 fixtures (0 non-fixture); comparison with historical rep51 — 0 status
differences (only timestamps in 4 messages). Rep54 artifacts:
`tmp/repro/full_after_rep53.{json,jsonl,excluded.csv,failures.csv,log}`;
delta: `tmp/repro/full_after_rep53_diff_vs_rep51.md`; report:
`bugs/rep54.txt`. Rep54 numeric refinements: `$262.createRealm` — 275 files /
533 expected runs in normal-mode exclusion and 551 failed runs with createRealm
in the full run (394 with feature `cross-realm`); Temporal — 13 550 failed
runs; `intl402` — 3 421 files / 6 842 expected runs in normal-mode exclusion.

#### 24.10.3. Closed-plan history (short)

Detailed criteria for closed items remain below as implementation history.

#### History: MOD-4 — dynamic `import()` and `import.meta` (implemented)

#### 24.10.1. MOD-4 — dynamic `import()` and `import.meta` (implemented)

**Status.** Implemented in §15.65; the plan below remains the completeness
criterion.

**Goal.** Provide async module loading for scripts/modules and standard module
metadata access.

**Semantics.**
- `import(specifier)` is an expression form, allowed in both script and module
  goals. The specifier is evaluated as a normal expression and converted with
  `ToString` inside the promise capability; coercion errors reject the returned
  Promise (`IfAbruptRejectPromise`) instead of throwing synchronously.
- `import()` returns a Promise. Fulfillment resolves to the same namespace
  object/module record as static import (`EvaluateModule` cache invariant).
- Resolve/load/link/evaluation errors reject the Promise. Synchronous throws
  are allowed only while evaluating arguments/current syntactic context, not
  for host-load failures.
- `import.meta` is a MetaProperty allowed only in module goal (script goal is a
  syntax error). Its value is one stable object per module record (null
  prototype, extensible), populated by the host.
- Referrer: current module specifier for module imports; empty/host-defined
  referrer for script/eval/REPL, passed to `OnModuleResolve`.

**Module changes.**
- `src/jsast.pas`: `TJSImportExpression`/`nkImportExpression` and
  `TJSImportMetaExpression`/`nkImportMeta`.
- `src/jsparser.pas`: parse `import(` as a call-like expression form, reject
  unsupported identifier positions, parse `import.meta`, enforce module goal.
- `src/jscompiler.pas`/`src/jsopcode.pas`: `opImport`/`opImportMeta` and
  `TJSFunctionProto.ModuleSpecifier`, inherited by nested functions.
- `src/jsvm.pas`: execute dynamic import through engine/module manager API,
  create Promise capability in the current realm/heap; no background threads.
- `src/jsmodules.pas`: `DynamicImport`/`GetImportMeta`, `TJSModuleRecord.
  ImportMeta`, the `PopulateImportMeta` host hook, and the shared cache/graph;
  resolve/load/link/parse/eval errors become rejected Promises.
- `src/jsengine.pas`: public `OnModuleImportMeta`; the bridge calls it once per
  module record; the referrer contract is documented.

**Tests.**
- `tests/modules_test.lpr`: dynamic import from script and module, same
  namespace, rejected Promise on missing module/load/link/eval failure, referrer
  passed to resolve, `import.meta` identity/stable object, `import.meta` module
  goal only, `await import()`, GC between load and settle, host-gated Promise +
  `ProcessDeferred`.
- `tests/cases/` smoke where harness allows; otherwise cover via
  `modules_test`/host tests.
- Run ES5.1 and ES2015 subset after implementation.

**Risks/blockers.** Do not throw host-load errors past the Promise; do not
create a second namespace for an already loaded module; referrers must be
correct for relative specifiers; `import.meta` must not be available in plain
script/eval.

**DoD.** `import()` and `import.meta` follow the contract, module delivery
errors surface as rejected Promises, docs/API are synchronized.

#### History: MOD-5 — import attributes / JSON modules (implemented)

**Status.** Implemented in §15.66; the plan below remains the completeness
criterion.

**Goal.** Support static and dynamic JSON module imports with an explicit type
attribute.

**Semantics.**
- `with { type: "json" }` syntax for static import/export-from and dynamic
  `import(specifier, options)`.
- Support only `type: "json"`; unknown type/attribute is an error in the
  selected mode (syntax/load error, explicitly documented).
- JSON module record: parse JSON text into a JS value and expose it as the
  module's default export/namespace record; namespace identity is stable.

**Changes.**
- `jsparser/jsast`: `ModuleType` on import/export-from and `Options` on
  `TJSImportExpression`; `ParseImportAttributes` validates `with`.
- `jscompiler/jsvm`: dynamic options are passed as the second `opImport`
  operand.
- `jsmodules/jsengine`: type-aware request/cache, synthetic JSON record with
  `*default*`, `TJSModuleHost.ParseJSON`/engine JSON parser; the host owns the
  loading policy, with no unsafe fallback.

**Tests.** static/default/namespace/re-export JSON, dynamic options, invalid
JSON, unknown type/attribute, and repeated namespace.

**Blocker status.** MOD-4 is done; `assert` is not supported, only
`with`/`type: "json"`.

#### History: cheap independent tasks after MOD-5

Stage A is complete; next are the large stage-B tracks. Each item is independent of large tracks except the
noted links.

**OBJ-5 — symbols as WeakMap/WeakSet keys (S, implemented in §15.67).**
- `jscollections.pas`: `set`/`add` accept object and non-registered symbols
  (`Symbol.for` is TypeError); `get`/`has`/`delete` return undefined/false for non-key
  primitives.
- Storage uses the ordinary entry list with symbol identity by its internal
  string key. Object keys remain untraced and are pruned by
  `PruneWeakEntries`; symbols are never collected in the current heap model.
- Tests: set/get/has/delete for symbol keys, symbol in WeakSet, distinct
  symbols, TypeError for `Symbol.for`/string/number, survival in `gc_test`.

**OBJ-4 — complete species routing (M, implemented in §15.68).**
- Audit derived-object creation sites: `Array.prototype.map/filter/slice/concat/
  splice/flat/flatMap`, typed-array-like paths later, `Promise` (partially uses
  species already) — verify all sites.
- Introduce a single `SpeciesConstructor`/`ArraySpeciesCreate` helper in
  `jsbuiltins.pas`/`jsstdlib.pas`/`jsvalue.pas` per actual architecture.
- Tests: `Symbol.species` on Array/Promise subclasses, `undefined`/invalid
  constructor fallback, no unnecessary species reads where not required.

**ASY-6 — unhandled-rejection diagnostics and exact microtask order (M, implemented in §15.69).**
- Add per-engine pending Promise rejection tracking: detect unhandled at
  microtask checkpoints when no handler is attached; handle late `then/catch`.
- Do not break existing `TJSDeferredQueue`/microtask drain; preserve existing
  Promise job and `queueMicrotask` ordering.
- CLI/host API: diagnostic event/counter/callback (through `TJSEngine` only, no
  global state), documentation.
- Tests: unhandled rejection, handled later, async/await rejection, microtask
  order relative to timers/ProcessDeferred.

**Async iterator helpers (M).**
- Implement missing async helper methods from §11.3 (sync side is done; `toAsync`
  exists; verify missing async helpers against the current project list).
- Reuse iterator close protocol and Promise/microtask path; no background
  threads.
- Tests: sync iterator -> async helper chain, rejection propagation, close on
  abrupt completion.

**HOST-5 — `using` / explicit resource management (M, implemented in §15.71).**
- Parser/AST/compiler/VM: `using`/`await using` declarations, disposal protocol
  (`Symbol.dispose`/`Symbol.asyncDispose`), suppressed errors (`SuppressedError`
  already exists).
- Scope: block/script/module scopes; correct reverse-order dispose; dispose and
  body errors combine per spec.
- Tests: sync dispose success/throw, null/undefined resource, nested disposers,
  exception suppression.

**HOST-6 — `await using` (M, implemented in §15.71).**
- Extend HOST-5 with async dispose; allow `await using` in async
  function/module/TLA contexts.
- Tests: async dispose, await in dispose, rejection/suppressed error.

**ASY-5 — proper tail calls in strict mode (M, implemented in §15.72).**
- Strict mode only, calls in tail position only per spec.
- VM/frame change: reuse current frame instead of growing the stack; preserve
  stack traces/debugger semantics in a reasonable documented form.
- Tests: deep strict recursion, mutual recursion, no PTC in non-strict/sloppy
  contexts, correct arguments/this/closure.

#### History: large tracks (stage B, fixed order)

W3-0 (§24.10.0) is closed. The dependency audit showed that
the W3-B tracks cannot all run in parallel:
several of them change the same object model, GC, or marshalling contract. The
order below minimizes repeated audits. Only data preparation can be parallel:
the HOST-3 table generator and the CLDR/locale decision for HOST-1; both are
now implemented for the practical subset.

0. Preparation contracts before code: ownership of the binary backing store and
   its MemoryLimit accounting, unified internal-method dispatch, post-GC cleanup
   queue, structured clone/transfer policy, and the minimal Intl locale set.
1. `BIN-4` — base BigInt (L, implemented in §15.73).
   - New primitive kind/string representation/arithmetic/comparisons/ToString.
   - Literal parsing (`123n`), unary/binary ops, `BigInt()` constructor, no
     mixing with Number outside explicit rules.
   - Tests: arithmetic/comparison/bitwise/TypeError mixing, JSON throws.
   - `BigInt64Array`/`BigUint64Array` move into `BIN-1`: their typed-array part
     needs BIN-1 storage, while the primitive part is already available.
2. `BIN-1` — typed arrays / ArrayBuffer / DataView (XL, implemented in §15.74).
   - New binary storage kind (`TJSArrayBufferData`/byte backing store),
     `byteLength`, detached state; transfer lists are only used by BIN-2/F12.
   - TypedArray constructors/prototypes, `BYTES_PER_ELEMENT`, indexed access,
     `%TypedArray%` intrinsic, DataView get/set, including
     `BigInt64Array`/`BigUint64Array`.
   - Species-dependent typed-array methods are implemented immediately via the
     shared helper: OBJ-4 deferred typed-array-like paths.
   - GC/MemoryLimit: account backing store in memory limit/accounting.
   - Tests: construction, view offsets, endian/DataView, detach semantics, bounds.
3. `BIN-6` → `BIN-5` → `BIN-2` — dependent continuations of BIN-1 (implemented
   in §15.75).
   - `BIN-6`: `Uint8Array.fromBase64/toBase64/fromHex/toHex`.
   - `BIN-5`: `Float16Array`; `Math.f16round` is already implemented.
   - `BIN-2`: resizable/transferable/detached `ArrayBuffer`; `postMessage`
     transfer binding belongs to F12.
4. `OBJ-1` — Proxy (L/XL), then `OBJ-2` revocable (core implemented in §15.76).
   - Internal object traps: get/set/ownKeys/defineProperty/deleteProperty/has/
     apply/construct/getPrototypeOf/setPrototypeOf/isExtensible/preventExtensions.
   - Invariant validation per spec; prevent proxy-as-prototype exotic loops where
     required.
   - Performance: fast path for ordinary `TJSObject` without a proxy flag.
   - Running after BIN-1 allows one audit of traps for array, function and
     typed-array internal methods instead of revisiting it later.
   - OBJ-2: `Proxy.revocable`, revoke state.
   - Tests: traps/invariants/revocation/array/function proxy/Reflect interaction.
5. `HOST-4` — WeakRef/FinalizationRegistry (L, implemented in §15.77).
   - `TJSHeap` now has a post-sweep `TJSFinalizationJob` queue; callback and
     `HeldValue` are GC roots until execution.
   - Finalizers never run inside `CollectGarbage` or at arbitrary native
     call/exception points; the queue is drained at an idle boundary
     (`DrainMicrotasks`, explicit `CollectGarbage`).
   - Tests: `tests/cases/weakref_finalization_es2021.js`, `tests/gc_test.lpr`
     (cleanup callback, unregister, weak target), and Test262
     `built-ins/WeakRef`/`built-ins/FinalizationRegistry`.
6. `F12` — workers/event loop (XL, implemented in §15.78, host subset).
   - Separate engine instances on threads, message passing, structured
     clone/transfer; mutable JS objects are not shared across threads.
   - Worker event loop and timers advance through host-driven
     `ProcessDeferred`; there is no global scheduler. Browser `Worker`
     global/`importScripts` is outside the subset.
7. `BIN-3`/C1/C2 — `SharedArrayBuffer`/`Atomics` (fixed-length and growable)
   are implemented in §15.79; `Atomics.wait`/`notify`/`waitAsync`, worker
   sharing, `grow`/`maxByteLength`, and length-tracking views are ready.
8. `HOST-1` — Intl (XL, practical subset implemented in §15.81).
   - `Collator`, `NumberFormat`, `DateTimeFormat`, `PluralRules`; six
     built-in locales (`en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`),
     `root`/`en-US` fallback.
   - Full CLDR is not on the plan (decision 2026-12-22): locale parameters
     are set programmatically (`RegisterIntlLocale`), from JSON, or via
     `IntlDefaultLocale`; practical JS options are supported.
   - Tests: `intl_es6`, `intl_c4b`, `intl_tr`, `intl_be`, `intl_options`,
     `intl_file_test`, `intl_programmatic_test`.

`HOST-3` is implemented in §15.80 on generated Unicode 15.0.0 tables.
- NFC/NFD/NFKC/NFKD, algorithmic Hangul, invalid form RangeError.
- Test: `normalize_es6.js`; regenerating for Unicode 15.1 is a data update.

#### History: blockers and dependencies summary

- Order: `W3-0` (debt), `HOST-4`, F12, BIN-3, HOST-1, and HOST-3 are closed;
  `W3-B`: `BIN-4`/`BIN-1`/`BIN-6`/`BIN-5`/`BIN-2` and the core of
  `OBJ-1`/`OBJ-2` are complete; stage B is complete.
- `BIN-2`/`BIN-5`/`BIN-6` after `BIN-1`; `postMessage` transfer is implemented in F12.
- `BigInt64Array`/`BigUint64Array` are complete in `BIN-1`.
- `OBJ-1` after `BIN-1`: traps must cover array/function/typed-array internal
  methods in one audit; `OBJ-2` after `OBJ-1`.
- `HOST-4` is closed: the post-sweep cleanup queue lives in `TJSHeap`, and
  finalizers never run inside `CollectGarbage`.
- F12 and BIN-3 are closed: the host worker runtime, structured clone,
  SharedArrayBuffer, and Atomics with `waitAsync` are ready. Growable SAB is a
  separate extension.
- `HOST-1`/C4b are implemented for en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY (Collator
  root/en fallback) plus programmatic params/JSON/default locale; full
  CLDR/timezone/collation are outside the plan (decision 2026-12-22).
  `HOST-3` is implemented on Unicode 15.0.0 tables.
- `HOST-2` Temporal, decorators, source phase imports — after
  specification finalization/Stage 4.
- R-1a/R-1b are closed under ALG-3 (§24.5, §24.10.1b); the remaining R-1a
  fallback keeps per-match limits on NP-hard backref fragments.

#### History: plan completion criterion

A plan item is done only when code, tests, the Test262 slice, documentation, and
checklists are synchronized; unfinished branches/stubs are not allowed.
