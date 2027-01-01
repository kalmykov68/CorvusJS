> English translation of the Russian original: [ARCHITECTURE.md](ARCHITECTURE.md).

# CorvusJS — architecture and plan

## 0. Quick orientation for a new chat

**State:** a working ES5.1 engine plus the implemented ES2015–ES2026 subset
(let/const, classes, arrows, spread/destructuring, `Symbol`/iterator/`for-of`,
generators, `async`/`await`, async iteration/generators, template literals,
`Map`/`Set`/`WeakMap`/`WeakSet`, `WeakRef`/`FinalizationRegistry`, host-driven
worker runtime, `SharedArrayBuffer`/`Atomics`, `String.prototype.normalize`,
practical `Intl` + extended stub-compatible API (§15.81), `Promise`/
`queueMicrotask`, `Reflect`, `Proxy`, `BigInt`, `ArrayBuffer`/`DataView`/typed
arrays, ES2015 modules, `using`/`await using`, `DisposableStack`/
`AsyncDisposableStack`, Iterator helpers, RegExp `s`/named groups/lookbehind/
`d`/`u`/`v`/`\p{...}`, host tooling and CLI module mode). See §15 and README
for details.

Test262: ES5.1 — 8087/8087 files (15269/15269 runs); curated ES2015–ES2026
supported subset — 7321/7321 files (14448/14448 runs on the current checkout, 2026-12-31). Full Test262 with the
explicit `$262` harness (`run_full.py --include-all`, FPC 3.2.2): current run
after `TJSRealm` and the targeted 2026-12-31/2027-01-01 fixes (artifacts
`tmp/repro/full_after_fixes.*`) — **87 236 passed / 16 734 failed / 103 970
runs (83.90%)**, timeout 0, crash 0, parse-error 553, 295 fixtures; ES5
bucket — **100.0% (15246/15246)**. Previous baseline after `TJSRealm`
(`tmp/repro/full_after_realm.*`, 2026-12-31) — 87 213 / 16 757 / 103 970
(83.88%). This is a whole-corpus measurement, not a 100% ES2026 claim;
`$262.createRealm` is implemented through `TJSRealm` (2026-12-31, §25);
historical baseline before TJSRealm — rep54 (86 165 / 17 587 / 103 752 =
83.049%, `bugs/rep54.txt`). Remaining out-of-scope/accepted debt — §22 and
§24.10.

The engine public API is `TJSEngine` (`src/jsengine.pas`); the worker host API
is `TJSWorker` (`src/jsworker.pas`); the thread host wrapper is
`TJSEngineRunner` (`src/jsenginerunner.pas`). The current unblocked track is
post-C stabilization and accepted debt under §24.10; Stage D remains externally
blocked.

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
`intl_programmatic_test`, `intl_w6_test`, `tooling_w6_test`, `profiler_test`,
`sab_w5_test`, `memory_test`, `modules_test`. Test262 is run separately:
`python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000` and
`python3 tests/test262/run_es2015.py --jobs 8 --fail-samples 3000`
(reports `tests/test262/report-es5.json`, `report-es2015.json`). Full Test262
is a milestone-only run: `python3 tests/test262/run_full.py --test262
/home/andrey/PROJECTS/Test262 --jobs 16 --timeout 300 --include-all`
(artifacts `tmp/repro/full_after_rep53.*`, report `bugs/rep54.txt`).
Format milestone reports using `tests/test262/MILESTONE_REPORT_TEMPLATE.md`:
mode (full/subset), command, Test262 commit, FPC version, OS/CPU, date,
CorvusJS commit, and artifacts (`*.json`, `*.jsonl`, `*.excluded.csv`,
`*.failures.csv`, `*.log`). Do not mix full and curated-subset totals;
timeout/crash/failure are not exclusions.
Release: `./scripts/package_release.sh`. Microbenchmarks:
`python3 bench/run_compare.py --runs 3`; application-level:
`python3 bench/run_compare.py --benchmark bench/app_bench.js --runs 3`.
The practical perf reference is the application-level scenario and the gap to
BESEN; exact absolute microbenchmark numbers are not a goal of the project.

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
- `Function.prototype.caller`/`arguments` are the per-realm canonical
  `%ThrowTypeError%` (created during `Setup`, frozen, shared with strict
  `arguments.callee`); there is no late accessor replacement. Ordinary
  non-strict script functions (not arrow/method/class/generator/async/eval)
  get own non-enumerable/non-configurable `caller`/`arguments` accessors: the
  `caller` getter reads `TJSFrame.CallerFunction` of the active frame (the
  calling function of the frame whose bytecode performed the call; eval frames
  are skipped via `TJSFunctionProto.IsEval`; native boundaries and
  strict/newer caller kinds yield `null`); the `arguments` getter returns the
  frame's active `arguments` object or `null`; the setter throws `TypeError`.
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
  a poison accessor with `TypeError` (the same canonical `%ThrowTypeError%`
  used by `Function.prototype.caller/arguments`).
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

### 15.2.2. Lazy host properties, indexed properties and the wrapper cache (implemented)

**Decisions.**
- `OnResolveUnknownIdentifier` keeps its signature; a new per-engine
  `OnResolveUnknownProperty` callback resolves reads of missing ordinary
  properties on host wrappers. It receives `AOwner: TJSObject` (owner wrapper or
  `nil`) and `AOwnerHost: TObject` (owner Pascal object or `nil`), the property
  name and `out AValue: TJSValue`; `True` means resolved, `False` keeps the
  ordinary missing-property semantics. It is read-only: writes/deletes/`in` use
  `BindProperty`, `BindIndexedProperty` and `configurable`.
- A successful `OnResolveUnknownProperty` result is materialized as an own data
  property of the owner with `writable=true`, `enumerable=true`,
  `configurable=true` (same as `OnResolveUnknownIdentifier`). If the callback
  created the property itself, it is kept; negative results are not cached; a
  non-extensible owner does not cache the value; `nil` with `True` means
  `undefined`; `EJSThrow` propagates without partial materialization; recursion
  is guarded in `TJSHeap`.
- All host wrappers are cached by the engine in a per-engine weak
  `TObject -> TJSObject` cache (`TList` descendant in `TJSHeap`). The cache is
  not a GC root: entries for unmarked wrappers are removed before `Sweep`.
  `TJSEngine.WrapObject` returns an existing live non-detached wrapper or creates
  a new one; `DetachObject` removes the entry. `TJSEngine.DetachHostObject(AObject: TObject): Boolean`
  detaches by host object without requiring a wrapper pointer. The host still
  uses `Protect` when storing `TJSValue`/`TJSObject` in a Pascal field between
  calls; wrappers follow ordinary GC rules.
- Indexed Pascal properties (`property Page[AIndex: ...]`) are bound with
  `TJSEngine.BindIndexedProperty(AWrapper, AObject, AName, AGetter, ASetter)`.
  Getter/setter take `const AIndex: TJSValue` (any JS index type is preserved).
  Indexed entries live separately in `TJSHostObject`: plain `Content.Page`
  without an index throws `TypeError`; `Content.Page[12]` calls the indexed
  getter; `Content.Page[12] = v` calls the setter (no setter follows ordinary
  read-only accessor semantics, strict `TypeError`); `Content.Page[12].Text = "..."`
  gets the `Page[12]` wrapper and writes its ordinary `Text` property.
- Syntax `base.Name[index]` / `base[expr][index]`: in the context of a base
  member expression before a computed `[index]`, the compiler uses a special
  base path (`opGetIndexedBaseProp` and its dynamic variant). For a host wrapper
  with indexed `Name`, the engine returns an internal GC `TJSIndexedPropertyRef`
  tracing the owner wrapper; `opGetPropDyn`/`opPutPropDyn` recognize it and call
  the getter/setter with the raw `TJSValue` index. Ordinary objects and
  properties keep the old path, evaluation order and side effects.
  `opGetIndexedBaseProp` is not a normal `Get`, so `var p = Content.Page;` still
  throws `TypeError`.
- Compound operations (`+=`, `-=`, `*=`, `/=`, `%=`, `**=`, `<<=`, `>>=`,
  `>>>=`, `&=`, `|=`, `^=`, `&&=`, `||=`, `??=`) and `++/--` on indexed
  properties evaluate base and index once and call getter/setter once each.
  `delete Content.Page[12]` is out of this stage.
- `BindPublished` tries to bind published indexed properties automatically when
  RTTI allows it; if FPC `TypInfo` cannot supply a dynamic index, such properties
  are skipped and bound manually via `BindIndexedProperty`.

**Implementation.** Weak wrapper cache, `WrapObject`/`DetachHostObject`/
`HasLiveWrapperForObject` and `host_test`; `OnResolveUnknownProperty` in
`TJSHeap`/`TJSEngine` with hooks in `TJSObject.Get/GetById` and materialization
(`lazy_property_test`); `TJSHostObject` indexed entries, `BindIndexedProperty`,
`TJSIndexedPropertyRef`, opcodes/compiler/VM and compound operations
(`indexed_property_test`). FPC rejects published indexed properties, so
`BindPublished` does not bind them automatically — use explicit
`BindIndexedProperty`. Checks: `./compile.sh`, relevant `./tests/run_tests.sh`
tests.

Usage example: the root callback creates the `MyDocument` wrapper;
`OnResolveUnknownProperty` for `Content` returns a wrapper with indexed `Page`
bound via `BindIndexedProperty`; the `Page` getter returns a cached page wrapper
with `Text` bound; in JS:

```js
MyDocument.Content.Page[12].Text = 'This is text';
MyDocument.Content.Page[12] = otherPage;
```

The same mechanisms support a DOM-like object model in user scripts: node
wrappers are created on demand while walking `document.body.children[0]`, and
`OnResolveUnknownProperty` resolves `body`, `parentNode` and other missing
properties; the complete example is in `docs/USER_API_MANUAL.en.md` §8.3.14.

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
- Legacy `caller`/`arguments` properties live on non-strict script functions
  themselves (see §6), so `Function.prototype.caller/arguments` can remain the
  canonical `%ThrowTypeError%` without late replacement and without poisoning
  sloppy functions after strict `eval`/strict `arguments`.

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
fragments (see §11 and §24.10.2).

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
- Private methods/get/set are created on the prototype/constructor with an
  internal key; the instance/static brand is set before the respective
  initializers. When the instance brand is added, missing private
  methods/accessors are copied as own elements of the instance
  (InitializeInstanceElements), so they also work on return-override objects;
  adding a new private field/method/accessor/brand to a non-extensible object
  throws TypeError.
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
- PrivateFieldAdd/PrivateMethodOrAccessorAdd require an extensible object:
  adding a new private element/brand to a non-extensible object throws
  `TypeError`, while modifying an existing private field on a sealed/frozen
  object is allowed. Private methods/accessors are own elements of each
  instance (copied from HomeObject when the brand is added), so they work on
  return-override objects too.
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
  Methodology and limits — `docs/PERFORMANCE_PROFILING.md`.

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
  (O(1) push/pop, shift with holes/length preserved); see §24.10.4.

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
  `TJSRegExpResult` and tombstones+MRU — §24.10.4.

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
(practical scope) is covered by §15.59. Their implementation and current
status are in §15 and §24.10.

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
  Data is Unicode 17.0, generated into `src/jsunicode.pas` by
  `scripts/gen_unicode_regex.py --ucd tmp/ucd-17.0.0 --ucd-version 17.0.0`.
  The generator materializes `Cn`/`Assigned` before aggregating GC groups
  (`C`/`Other` includes `Cn`) and treats explicit `ScriptExtensions.txt` ranges
  as overriding the default `Script` value rather than appending to it.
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
- **Limitations:** Unicode 17.0 data (regenerate tables when Test262 moves to a newer UCD); emoji string properties (`RGI_Emoji`, `Basic_Emoji`, …) need an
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
  Async generators are §15.63; top-level await is §15.64.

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
  (ASY-4). Import/export are allowed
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
  attributes/JSON modules are in §15.66; top-level await is in §15.64.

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
- `TypedArray.prototype.slice` copies raw bytes when source and result share an
  element kind (preserving NaN/-0 bit patterns, including cross-realm views);
  overlapping backing stores are copied byte-by-byte forward as required by the
  spec's uint8 loop.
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
  Practical plural/collation metadata for JSON/programmatic locales and
  `currencyDisplay:"name"` are supported.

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
  stays outside the curated slice (normal-mode `run_full.py`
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
- `tests/lazy_property_test.lpr`: `OnResolveUnknownProperty`, property
  materialization, owner/host arguments, wrapper cache, `DetachHostObject`,
  recursion, exceptions and root fallback with owner=nil.
- `tests/indexed_property_test.lpr`: `BindIndexedProperty`, `Page[12]`,
  no-index error, all index types, getter/setter, compound operations and
  `++/--`, ordinary object fallback, detaching an indexed owner.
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

## 20. Risks

- Accuracy of `Number::toString` and number parsing; implementation-defined radix ≠ 10.
- Timezones, ISO formats, and locales in `Date`.
- RegExp completeness and performance, replacement patterns, heavy backtracking
  and generated property tests.
- Corners of strict mode, ASI, hoisting, and `arguments`.
- STW GC pauses and the absence of generations/incrementality (accepted debt).
- The `Protect` contract: a forgotten `Unprotect` retains a value until `Destroy`.
- Pascal objects: FPC provides no method-RTTI — methods only manually; published
  properties are limited to simple types. Risk of dangling Pascal pointers if the
  ownership contract is violated; extracted methods must retain the wrapper.
- Deferred/timers: infinite re-posting of callbacks and errors in timers;
  cross-thread posting and GC roots are implemented, but the remaining methods
  must be called only from the owner thread.
- Debugger: accuracy of source/line and step semantics, reentrancy of debug
  callbacks, safety of modifying variables, and performance of debug hooks;
  native exceptions outside the VM are not caught; remote/UI is a separate layer.
- REPL: input incompleteness is determined by a heuristic based on the position
  of `EJSSyntaxError` at the end of the buffer; rare errors at EOF may require
  an additional line or `.clear`.
- FS: sandbox/symlink checking is implemented for Unix; on Windows the symlink
  escape is not checked at runtime. Async forms defer only the callback — the
  I/O itself is synchronous, and a parallel backend remains a host task.
  Filesystem differences remain (case, permissions, rename atomicity).
- Performance of linear/hash structures on TList.
- Complexity of `DefineOwnProperty` and descriptors.
- Bytecode correctness: jump patching, inline `finally`, exception handlers.
- Performance of property lookup/global/with, bytecode interpretation, and call overhead.

## 22. Current implementation state (updated 2026-12-28)

Build: Linux x86_64 — `./compile.sh` → `./JScript`; Windows x86_64 —
`lazbuild --build-mode=Windows_x64 JScript.lpi` → `JScript_win64.exe`
(PE32+). UI example: `--build-mode=Linux`/`Win32` → `ui/CorvusJSui`/
`ui/CorvusJSui.exe`.

Base: ECMA-262 5.1; ES2015–ES2026 are implemented to the extent described in
§15 and README. Current checks:

- `tests/run_tests.sh` — JS regressions, CLI/REPL/debugger, host/deferred/
  workers/GC/fs/modules/budget/memory/threaded runner and differential fuzzing.
- ES5.1 Test262: 8087/8087 files, 15269/15269 runs
  (`tests/test262/report-es5.json`).
- Curated ES2015–ES2026 supported subset: 7321/7321 files, 14448/14448 runs
  (`tests/test262/report-es2015.json`).
- Full Test262 with the `$262` harness (`--include-all`, FPC 3.2.2): current
  run after `TJSRealm` and the targeted 2026-12-31/2027-01-01 fixes (artifacts
  `tmp/repro/full_after_fixes.*`) — **87 236 passed / 16 734 failed / 103 970
  runs (83.90%)**, timeout 0, crash 0, parse-error 553, 295 fixtures excluded;
  ES5 bucket — **100.0% (15246/15246)**. Previous baseline after `TJSRealm`
  (`tmp/repro/full_after_realm.*`, 2026-12-31) — 87 213 / 16 757 / 103 970
  (83.88%). Historical baseline before `TJSRealm` — rep54 (86 165 / 17 587 /
  103 752 = 83.049%, `bugs/rep54.txt`). This is a whole-corpus measurement
  including out-of-scope tests, not a 100% ES2026 claim; details and limits —
  §24.10 and §25.

Limits and accepted debt:

- RegExp: UCD 17.0, emoji string properties (`RGI_Emoji`/`Basic_Emoji`) are not
  included; lazy quantifiers inside lookbehind are limited; heavy generated
  property tests are outside the curated Test262 slice. Backref-free/
  lookaround-free/non-Unicode patterns use the tagged Pike VM; the rest use an
  explicit-stack backtracking VM with undo log/memoization and per-match
  limits; NP-hard backref fragments may raise a catchable
  `RangeError: regular expression too complex`.
- Intl: six built-in locales + programmatic parameters/JSON/default locale;
  the extended API is stub-compatible on en-US data, `Segmenter` is simplified,
  `Locale.maximize/minimize` return `self`; full CLDR/IANA tz is out of plan.
- GC is stop-the-world mark & sweep (ephemeron-fixpoint for WeakMap/WeakSet,
  symbol GC); generations/incremental and shape transitions are accepted debt.
- Number: fractional radix ≠ 10 is implementation-defined and limited to 32
  digits; `Number.prototype.toLocaleString` depends on the system locale.
- Date.parse: extended/short non-ES5 ISO forms are limited.
- Unicode case mapping: basic SpecialCasing, but not the full set and not
  Turkish locale rules.
- FS: sandbox/symlink checks are implemented; Windows symlink runtime is
  untested; the true parallel FS backend remains a host backend; async forms
  defer only the callback through `ProcessDeferred`.
- Host tooling: source maps do not load external `url` sections and do not
  synthesize `Error.stack`; DAP/remote and UI run history/open tabs are not
  implemented.
- Out of the subset: browser `Worker`/`importScripts`, immutable
  `ArrayBuffer`, Stage D (`Temporal`, decorators, source phase imports),
  full CLDR/Intl, full cross-realm/async Test262 harness.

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

### 24.1. How to continue

1. Read `AGENTS.md`, §0, §22 and §24.10.
2. For a new large stage, update the design here first.
3. Implement in `src/`, add `tests/cases/*.js + .expected`.
4. Before finishing: `./compile.sh`, `./tests/run_tests.sh`, relevant Test262
   slices, update `ARCHITECTURE.md`/`USER_API_MANUAL.md`/`AGENTS.md`.

### 24.10. Current plan and blockers

The current base (ES5.1,
ES2015–ES2026 subset, stage C, W4–W7, post-C performance and in-scope Test262
fixes) is closed and is not reopened without a regression. The unblocked track
is post-C stabilization and accepted debt; Stage D remains externally blocked.

**Status matrix (canonical):**

| Category | Scope | Rule |
|---|---|---|
| **Closed / current base** | implemented features from §15 and green slices from §22 | do not reopen without regression |
| **Closed / current base (TJSRealm, 2026-12-31)** | multi-realm `TJSRealm`: separate global/intrinsics/env/Error prototypes, realm references on functions, `GetFunctionRealm`, cross-realm `instanceof`/prototypes/errors, `other.evalScript`, `$262.createRealm` (§25, `plan/TJSRealm.md`) | do not reopen without a regression; targeted cross-realm 388/398 (remainder: ShadowRealm/Error.stack out of subset) |
| **Accepted debt (unblocked)** | RegExp emoji string properties/lookbehind lazy/generated property tests; Windows symlink runtime untested (win64 compile ok); true parallel FS backend; DAP/remote, UI run history/open tabs; source maps external `url` sections and Error.stack synthesis; Intl practical plural/CLDR limits (including stub limits of new classes §15.81); GC generations/incremental and shape transitions | can be scheduled without external blockers; each item needs a test and explicit documentation |
| **Out of scope / external** | Stage D (`Temporal`, decorators, source phase imports, immutable AB, browser `Worker`/`importScripts`, full realm/async harness except the planned `$262.createRealm`), full CLDR/IANA tz, 100% ES2026 | not a blocker for accepted debt and not on the current critical path |

#### 24.10.2. Stage D — external blockers

- `Temporal`, decorators, source phase imports — unfinalized or outside the
  subset specification.
- Browser `Worker` global/`importScripts` and immutable `ArrayBuffer` — outside
  the subset; host worker runtime and transferable buffers are implemented.
- Full CLDR/Intl — out of plan (decision 2026-12-22); built-in locales,
  programmatic parameters/JSON and `IntlDefaultLocale` are used.
- `$262.createRealm` is implemented through `TJSRealm` (§25); ShadowRealm
  remains out of subset.

#### 24.10.4. Post-C performance: current state

Implemented: lazy Line/Col, argument pool, number fast paths, lazy `TJSFrame`,
object flags, compare/jump fusion, `NameId`, monomorphic and inherited inline
caches with shape epoch, frame pool/trampoline, dense Array fast paths,
tombstones+MRU in the property map, lightweight `RegExpResult`, property/call
superinstructions, direct-stack call fast path. The primary application-level
benchmark is `bench/orderbook_bench_es5.js`; details and current numbers are in
`docs/CROSS_ENGINE_BENCHMARKS.md` and `docs/PERFORMANCE_PROFILING.md`.
Remaining directions: GC/allocator (generations/incremental), shape transitions
and backtracking RegExp.

#### 24.10.5. Remaining post-C plan (accepted debt)

Unblocked items are grouped by area:

| Area | What remains | Condition |
|---|---|---|
| **RegExp** | emoji string properties (needs a UCD package), lazy lookbehind, audit of heavy generated property tests | dedicated tests and explicit documentation of limits |
| **Host/FS** | true parallel FS backend, Windows symlink runtime check, DAP/remote, UI run history/open tabs | host adapter/tests; does not block the core |
| **Tooling** | external `url` sections of source maps and `Error.stack` synthesis | source map registry/errors; dedicated tests |
| **Intl** | practical plural/collation/CLDR limits and stub limits of new classes | decision 2026-12-22: full CLDR out of plan |
| **GC/perf** | generations/incremental GC, shape transitions | separate session driven by the perf profile |

Order: RegExp/GC-perf as needed for application scenarios; Host/FS and Tooling
in parallel without mixing edits of one file; Intl only within the accepted
six-locale decision. Full `run_tests.sh`/Test262 runs are on explicit request
or when needed to assess risk (`AGENTS.md`).

#### 24.10.7. Full Test262 run with an explicit `$262` harness

**Purpose.** Curated `run_es5.py`/`run_es2015.py` remain regression slices;
`tests/test262/run_full.py` walks all `test/**/*.js`, classifies exclusions and
publishes a report with artifacts. This is a support measurement, not a 100%
ES2026 conformance claim.

**Explicit `$262` harness.** `tests/test262/harness/262.js` defines the host
object `$262` with `global`, `evalScript`, `detachArrayBuffer` (via
`ArrayBuffer.prototype.transfer`), `gc` (via a temporary CLI native hook) and
`IsHTMLDDA` (via the hidden hook `__corvus_test262_ishtmldda__`). `print` is
wrapped to capture `Test262:AsyncTestComplete`/`Test262:AsyncTestFailure`.
Unavailable capabilities (`createRealm`, `agent`, `AbstractModuleSource`) are
not faked: tests requiring them are excluded with an explicit reason;
`$262.createRealm` is implemented through `TJSRealm` (§25) and is no longer excluded.

**CLI.** `JScript --test262-harness harness.js test.js` creates an engine,
registers a temporary native `gc` (`TJSEngine.CollectGarbage`), runs the harness
as a separate script goal (so the test's `"use strict";` does not leak into the
harness), then runs the test, and pumps the per-engine deferred/timers until
the queue is empty or the async test completes. Normal CLI mode is unchanged.

**Exclusion classification.** Reasons are recorded in the `run_full.py` JSON
report (fields `exclusion_categories`, `exclusion_details`,
`feature_not_implemented`, `known_failure_by_feature`, `run_categories`,
`failure_buckets`) and in the `--results-out` (JSONL), `--excluded-out` (CSV),
`--failures-out` (CSV), `--log-out` (LOG) artifacts. Categories/reasons:
`fixture`; `host-required` (`$262.agent`,
`$262.AbstractModuleSource`); `harness-limitation` (`flag:...`,
`flag:raw+async`); `feature-not-implemented` (`feature:...`,
`feature:Intl402/full-Intl`); `parse-error` (`decode:utf-8`). With
`--include-all` all non-fixture exclusions are lifted. `$262.IsHTMLDDA` is
implemented and included in `SUPPORTED_FEATURES`. Supported features are listed
explicitly in `run_full.py` for the implemented subset; module/Intl/Temporal/
decorators/new iterator and RegExp proposals and other unimplemented features
are listed verbatim in the report. Module-goal tests (`flags: [module]`) run
through `JScript --test262-harness-module`: the harness runs as a classic script
in the global realm, then the test runs as an ES module through the local
file loader (`TCLIModuleLoader`); the test file stays in place so relative
imports and `*_FIXTURE.js`/JSON resolve from its directory. `run_full.py`
supports `--flag module` and the features `dynamic-import`, `import.meta`,
`import-attributes`, `json-modules`, `top-level-await`,
`arbitrary-module-namespace-names`, `export-star-as-namespace-from-module`;
`import-defer`, `import-text`/`import-bytes`, `source-phase-imports`,
`ShadowRealm` remain `feature-not-implemented`, and
`$262.AbstractModuleSource` is `host-required`;
`nonextensible-applies-to-private` is implemented and included in
`SUPPORTED_FEATURES`.

**Historical baseline before TJSRealm (rep54, 2026-12-28).** The full run
`--include-all --jobs 16 --timeout 300` (Test262 commit
`e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2, 2026-12-28
12:22→12:31 UTC, 585.7 s): **86 165 passed / 17 587 failed / 103 752 runs =
83.049%**, timeout 0, crash 0, parse-error 581, 294 fixtures (0 non-fixture).
Artifacts: `tmp/repro/full_after_rep53.{json,jsonl,excluded.csv,failures.csv,log}`;
report: `bugs/rep54.txt`. Rep54 numerical details: `$262.createRealm` —
275 files / 533 expected runs in normal-mode exclusion and 551 failed runs with
createRealm in the full run (394 with feature `cross-realm`); Temporal —
13 550 failed runs; `intl402` — 3 421 files / 6 842 expected runs in
normal-mode exclusion.

**Current measurement (2027-01-01).** The full run
`--include-all --jobs 8 --timeout 300` (Test262 dir without git metadata,
FPC 3.2.2) after `TJSRealm` and the 2026-12-31/2027-01-01 fixes:
**87 236 passed / 16 734 failed / 103 970 runs (83.90%)**, timeout 0, crash 0,
parse-error 553, 295 fixtures; ES5 bucket — **100.0% (15246/15246)**; artifacts
`tmp/repro/full_after_fixes.*` (§25). Previous baseline after `TJSRealm`
(2026-12-31, `tmp/repro/full_after_realm.*`): 87 213 / 16 757 / 103 970
(83.88%); the fixes closed 23 baseline runs with no regressions.

#### 24.10.8. Test262 remediation: results and lessons learned (2026-12-24…26)

The historical remediation plan (2026-12-24) was removed; tasks `R-01…R-12`
are either closed or superseded by the rep54 baseline. Preserved technical
outcomes:

- **GC/roots:** `TJSAsyncFromSyncState.TraceChildren` traces `AwaitPromise`;
  `TJSCollections`/`TJSIntlSupport`/`TJSTypedArrays.MarkRoots` are wired into
  `TJSEngine.MarkExtraRoots` (collection, Intl, SAB/TypedArray prototypes);
  regressions in `gc_test`, `sab_w5_test`.
- **Classes/parser:** `ContainsArguments` early error in field initializers,
  static blocks and direct eval inside them (`JSHasArguments`,
  `InClassFieldInitializer`); runtime private-name prefixes and `opPrivate*`
  operations with brand checks; early errors for escaped keywords, ASI class
  fields, private names/new.target/super/heritage. Regressions:
  `class_field_arguments`, `class_evaluation_errors`,
  `class_parser_escapes`, `class_parser_asi_fields`, `class_remainder`.
- **Dynamic import:** script code gets `ModuleSpecifier` as referrer; options
  are parsed synchronously (`undefined`/`null`/`with`/string values); direct
  eval inherits the referrer; async generators await the value of
  `yield import(...)`; errored cycles use `CycleRoot`. Regressions:
  `dynamic_import_syntax`, `dynamic_import_options`, `modules_test`.
- **Iterator helpers:** `next` is read once; validation order and
  IteratorClose on error; `GetIteratorFlattenable`/`%WrapForValidIterator%`;
  `Error` subclasses honor `newTarget.prototype`; accessors
  `Iterator.prototype.constructor`/`@@toStringTag`; `Object.prototype.toString`
  uses builtinTag by internal slots. Regressions:
  `iterator_helpers_cached_next`, `iterator_helpers_close`,
  `iterator_prototype_accessors`, `iterator_from`, `error_subclass`.
- **Symbol/spread:** String methods use GetMethod for
  `@@match/search/replace/split/replaceAll/matchAll`; added
  `Date.prototype[@@toPrimitive]` and identity/names of built-in iterator
  functions. Spread uses the iterator protocol for all values except a real
  Array with an unmodified built-in `@@iterator` (`ArrayIteratorFunction`);
  string spread goes through the String iterator, array-like fallback removed.
  Regressions: `symbol_getmethod`, `date_to_primitive`,
  `builtin_iterator_identity`, `spread_iterator_protocol`.
- **RegExp:** `@@match/@@replace/@@matchAll/@@split/@@search` are implemented
  as generic methods without the `SymbolStringCallback` delegation hack; Annex B
  `RegExp.prototype.compile` restored; v/named/replace/`\P`+`i` fixes are in
  §15.59. Regressions: `regexp_symbol_*`, `regexp_compile`,
  `regexp_v_*`, `regexp_named_group_edges`, `regexp_replace_substitution`,
  `regexp_property_negated_fold`.
- **Process:** never run the full Test262 in parallel with `compile.sh` (it
  causes false `harness-limitation`); run curated ES2015–ES2026 with
  `--timeout 60` (3 known slow `TypedArray/copyWithin/*detached*` tests at
  40 s); slow property-escape/Date-DST tests are classified as slow-heavy, not
  hangs.

#### 24.10.9. External parser/memory audit and exttest regressions (2026-12-31)

Closed all findings of `bugs/bugrep.txt` plus additional hidden defects found
during the audit:

- **Parser/early errors:** `FInAllowed` (+In) is restored in call/new arguments,
  computed members (including `?.[...]`) and template substitutions; `get`/`set`
  lookahead excludes `=`; `for (using of ...)` is for-of with `using` LHS except
  C-style `using of = ...` (also for-await); arrow expression bodies increment
  `FFunctionDepth`; async single-param validates BindingIdentifier and accepts
  sloppy strict-reserved names (including escaped); `(async(x))`/`(async)(x)`/
  `async?.(x)` are not async arrows; assignment target patterns are allowed only
  for `=`; destructuring requires an initializer for var/let and C-style for-head;
  `delete` of a private member is rejected by the parser; `import {if}`/
  `{default}`/`{class}` without `as` are rejected; import/export declarations
  participate in lexical/var conflict checks; case/default positions fixed;
  `PARSER_MAX_DEPTH = 1000` bounds recursion.
- **Memory:** `Parse` frees `TJSProgram`/temporary lists on errors; `ParseArrowBody`
  owns `AParams` (no double free in callers); constructor-created list overwrite
  leaks fixed (Program/Body/Elements/Properties/Arguments and synthetic
  using-blocks); `TJSStringList` owns `TJSStringEntry` via Clear/Destroy;
  `TJSFunctionProto.Destroy` frees `PrivateKinds`; `TJSProxyState` caches and
  traces [[GetOwnProperty]]/Array.length descriptors instead of leaking them.
- **Regressions:** `exttest/cases/*.js`, `exttest/modules/*.mjs`,
  `exttest/parser_ext_test.lpr`, `exttest/parser_mem_test.lpr`,
  `exttest/engine_mem_test.lpr`; `exttest/run_exttests.sh` is part of
  `tests/run_tests.sh`.
- **Verification (2026-12-31):** `./tests/run_tests.sh` green (including exttest
  and differential fuzzing); curated ES5.1 — 8087/8087 files (15269/15269 runs);
  curated ES2015–ES2026 on the current checkout — 7321/7321 files (14448/14448
  runs) with `--timeout 120`; targeted Test262 using/module/delete files passed.
  Full Test262 was not rerun; rep54 (2026-12-28) remains the latest full-suite
  baseline.



#### 24.10.10. Targeted Test262 fixes (2026-12-31)

Closed the following defects in the claimed subset:

- **Legacy caller/arguments:** `Function.prototype.caller/arguments` are the
  per-realm canonical `%ThrowTypeError%`; own accessor properties on non-strict
  script functions compute `caller` from `TJSFrame.CallerFunction` (eval frames
  are skipped, native boundaries yield `null`). Closes 3 ES5 runs and staging
  caller regressions.
- **Unicode RegExp:** `scripts/gen_unicode_regex.py` now computes `Cn`/GC
  aggregates in the right order and makes `ScriptExtensions.txt` override
  `Scripts.txt`; `src/jsunicode.pas` was regenerated from UCD 17.0.0. Closes
  `General_Category_-_Other`, `Script_Extensions_-_Common`,
  `Script_Extensions_-_Inherited`.
- **Private elements:** added `IsExtensible` checks for new private
  fields/methods/accessors/brand; private methods/accessors are copied as own
  instance elements when the brand is added (including return-override).
  Closes `private-class-field-on-nonextensible-*` and
  `staging/sm/PrivateName/modify-non-extensible.js`.
- **TypedArray.prototype.slice:** same element kinds copy raw bytes preserving
  NaN/-0; overlapping stores copy byte-by-byte forward per spec. Closes
  `staging/sm/TypedArray/slice-bitwise-same.js`.

Verification (2026-12-31): targeted files — 16/16 runs; `./tests/run_tests.sh`
green; ES5.1 curated — 8087/8087 files (15269/15269 runs); ES2015–ES2026
curated — 7321/7321 files (14448/14448 runs). Artifacts:
`tmp/repro/fix_batch_targeted.log`, `tmp/repro/fix_batch_es5.json`, `tmp/repro/fix_batch_es2015_2.json`,
`tmp/repro/fix_batch_local_tests3.log`. These fixes closed 14 runs of the
`full_after_realm` baseline (87 213 / 16 757 / 103 970, 83.88%):
3 ES5 legacy caller/arguments + 11 UCD/private/TypedArray; ES5 bucket —
**100.0% (15246/15246)**. The full run after all 2026-12-31/2027-01-01 fixes
(`tmp/repro/full_after_fixes.*`, 2027-01-01) produced **87 236 passed /
16 734 failed / 103 970 runs (83.90%)** with no regressions.

#### 24.10.11. Leak, locking and semantics fixes (2027-01-01)

- **jsregex:** `ParseClassVSet` frees `TRegClassSet` on every `Error`
  (including an unterminated class and negated strings), and
  `ParseAlternation`/`ParseSequence`/`ParseTerm`/`ParseUnionSet` free the
  partial tree on error; `jslexer.NextToken`/`RescanRegExp` free the partially
  created `TToken` on a lexical error. `exttest/parser_mem_test.lpr` and
  `exttest/engine_mem_test.lpr` now include invalid v-regexes `/[abc/v`,
  `/[^\q{ab}]/v` (plus `new RegExp` for `[abc`/`[^\q{ab}]` in the engine
  test); both pass with 0 leaks.
- **jsproxy:** the `TJSProxyState.FDescriptorCache` descriptor cache is capped
  at 256 entries; adding a new entry past the cap clears the cache (`Clear`),
  while in-place updates of existing entries are preserved.
- **jscollections:** `Map.groupBy` closes the iterator inside `try..except` so
  a failing `return()` does not replace the original exception;
  `Set.prototype.difference` first snapshots `this`'s `[[SetData]]`
  (`resultSetData` per spec), so mutations of `this` from `other.has()` or
  `other.keys()` do not alter the captured key set.
- **jspromise:** `Promise.any([])` rejects the returned promise on an abrupt
  `AggregateError`/reject-capability failure instead of throwing synchronously
  (matching `AllCallback`/`AllSettledCallback`).
- **jstypedarray:** added `TJSArrayBuffer.GetByteLengthUnlocked` and
  `TJSDataView.GetByteLengthUnlocked`/`IsOutOfBoundsUnlocked`;
  `DataViewCallback` uses them under the already-held `Buffer.LockShared`,
  removing the triple critical-section entry.

Regressions: `tests/cases/semantics_fixes_regression.js` (`difference` key
snapshot under `this` mutation, overridden `AggregateError` in
`Promise.any([])`, 1000 dynamic Proxy descriptor reads, `Map.groupBy` error
preservation). Verification: `./tests/run_tests.sh` (including exttest with
heaptrc) is green; full Test262 was rerun (2027-01-01,
`tmp/repro/full_after_fixes.*`): **87 236 passed / 16 734 failed / 103 970 runs
(83.90%)**, ES5 bucket 100.0% (15246/15246), timeout 0, crash 0, parse-error
553, 295 fixtures, no regressions. The intermediate run exposed 2 regressions
in `staging/sm/Set/difference.js` caused by live iteration in `difference`;
fixed by restoring the spec's `[[SetData]]` snapshot (`tmp/repro/fix_setdiff.json`
— 2/2 passed).

#### 24.10.12. Leaks/iterator exceptions, Intl.NumberFormat and JSON (2027-01-01)

- **jsstdlib:** `AggregateErrorConstructor` closes the `errors` iterator on an
  abrupt iteration (`IteratorStepValue`/`Put`); `Object.groupBy` preserves the
  original callback error when the iterator's `return()` also throws.
- **jsintl:** `NumberFormat.formatToParts` performs the argument's `ToNumber`
  once (`FormatNumberDouble`), without calling `valueOf`/`Symbol.toPrimitive`
  twice; `minimumIntegerDigits` also pads scientific/engineering (mantissa
  before `E`) and significant-digits output; the unit suffix is emitted only
  for `style:'unit'` (both in `format` and `resolvedOptions`), and
  `signDisplay:'exceptZero'` does not prepend `+` to `NaN`.
- **jsjson:** `BigInt` and `BigIntObject` entries of a replacer array are no
  longer included in PropertyList; the unused `TJsonParser.ReviveObject` was
  removed.
- **jsmodules:** `TJSModuleRecord.ErrorValue` stores the JS error value for
  parse/load/link failures (traced in `MarkRoots`); a repeated `EvaluateModule`
  (and dynamic import) of an errored record with `EvalPromise = nil` rethrows
  `EJSThrow` with the saved value (`SyntaxError` for syntax/link errors)
  instead of losing the error type.

Regressions: `tests/cases/semantics_fixes_regression.js` (`AggregateError`
iterator close, single `valueOf` in `formatToParts`, `minimumIntegerDigits` in
scientific/significant formats, `NaN` under `exceptZero`, ignoring
`BigInt`/`Object(1n)` in the replacer, `percent+unit`) and
`tests/modules_test.lpr` (a repeated `EvaluateModule` after parse and link
errors preserves `SyntaxError`). Verification: `./tests/run_tests.sh`
(including exttest with heaptrc) is green; full Test262 was not rerun.

## 25. Multi-realm TJSRealm (2026-12-31)

Multi-realm support in one `TJSEngine`/heap (plan and summary: `plan/TJSRealm.md`):

- `TJSRealm` (`src/jscore.pas`) owns `Global`, `GlobalEnv` and the complete
  realm intrinsic set (Object/Function/Array/String/Number/BigInt/Boolean/
  Symbol/RegExp/Date/Error types/collections/Promise/TypedArrays/Intl/Iterator/
  generator/async prototypes and constructors). `TJSHeap` keeps `PrimaryRealm`,
  `CurrentRealm` and a realm list; legacy `ObjectPrototype`/`FunctionPrototype`/
  ... properties alias `CurrentRealm`. Well-known symbols and `Symbol.for`
  remain agent/heap-wide.
- `TJSFunction` has `FRealm`; global `TJSEnv` and `TJSFrame` carry their realm;
  `GetFunctionRealm` follows bound/proxy chains and validates revoked proxies.
  `GetPrototypeFromConstructor` selects the fallback prototype from the
  `newTarget` realm (`FindEquivalentIntrinsic`), not the caller builtin realm.
- `TJSEngine` creates per-realm services (`TJSRealmServices`: Builtins, Stdlib,
  Collections, TypedArrays, Atomics, Proxy, Promise, Json, Date, Intl, RegExp,
  Modules), so their `FGlobal`/prototypes/constructors belong to that realm;
  Intl locales are synchronized across realms; Promise unhandled rejections and
  Atomics async pump iterate all realms. Host extensions (timers/console/fs)
  stay on the primary realm; standard intrinsics exist in every realm.
- Execution switches `CurrentRealm` with `try/finally` restoration for
  script/native calls (proxy/bound internal operations stay in the current
  execution context realm), `ConstructFunction`, generators/async contexts,
  eval, Function constructors and modules. Direct eval is recognized only for
  the current realm's `%eval%`; indirect eval and Function use their realm's
  global env; errors are created in the running code/function realm
  (`ErrorValueForRealm` for derived-constructor boundary errors).
- Modules: per-realm `TJSModuleManager`; dynamic import/import.meta/TLA use the
  caller realm; `EvaluateModuleInRealm` selects a realm explicitly.
- RegExp legacy statics are accessor properties with per-realm state and exact
  receiver validation; `ArraySpeciesCreate` handles cross-realm `%Array%`; Intl
  constructors honor the `newTarget` realm.
- Public `TJSEngine` API: `CreateRealm`, `RealmGlobal`, `EvaluateInRealm`,
  `EvaluateModuleInRealm`, `RegisterFunctionInRealm`, `SetRealmGlobalValue`,
  `NewIsHTMLDDAFunctionInRealm`; `Global`/`Evaluate`/`EvaluateModule`/
  `GetGlobal`/`SetGlobal` remain primary-realm. Documentation:
  `docs/USER_API_MANUAL.md` §4a.
- Test262: `tests/test262/harness/262.js` implements real `$262.createRealm`
  (including nested realms, `evalScript`, gc, IsHTMLDDA, detachArrayBuffer);
  `run_full.py` no longer excludes createRealm/cross-realm. Targeted
  `--feature cross-realm --include-all`: 388/398 runs; remaining failures are
  `ShadowRealm` (out of subset) and the `Error.stack` accessor (accepted tooling
  debt). `exttest/realm_ext_test.lpr` and `exttest/realm_mem_test.lpr`
  (heaptrc) are part of `exttest/run_exttests.sh`. Full Test262 after TJSRealm
  (2026-12-31, `--include-all --jobs 8 --timeout 300`, Test262 dir without git
  metadata, FPC 3.2.2): **87 213 passed / 16 757 failed / 103 970 runs
  (83.88%)**, timeout 0, crash 0, parse-error 553, 295 fixtures; artifacts
  `tmp/repro/full_after_realm.*`. On 103 722 runs common with rep54 there are
  0 regressions and 870 fixed; 248 new runs are Test262 drift (40 failed: new
  RegExp buffer-boundaries/Intl/Temporal tests outside the subset). The
  targeted 2026-12-31 fixes (§24.10.10) close 14 runs of that baseline
  (including all 3 ES5 legacy caller/arguments): ES5 bucket — **100.0%
  (15246/15246)**. The full run after all 2026-12-31/2027-01-01 fixes
  (`tmp/repro/full_after_fixes.*`, 2027-01-01): **87 236 passed / 16 734 failed /
  103 970 runs (83.90%)**, timeout 0, crash 0, parse-error 553, 295 fixtures;
  no regressions. rep54 remains the historical pre-TJSRealm baseline.
- Out of scope: `ShadowRealm` and destroying/collecting individual realms while
  the engine lives (realms live until `TJSEngine.Destroy` and are GC roots).
