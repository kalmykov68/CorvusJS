**Last updated:** 2026-12-28

> English version. Russian original: [README.ru.md](README.ru.md).

Forum discussion: https://forum.lazarus.freepascal.org/index.php/topic,75382.0.html

# CorvusJS

A JavaScript engine on Free Pascal: base **ECMA-262 5.1** plus the implemented
ES2015–ES2026 subset. Used as a CLI interpreter and as an embeddable engine
in Lazarus/FPC applications through the public class `TJSEngine`.

## Status

- Base standard: **ECMA-262 5.1** is complete; ES5.1 Test262 slice:
  **8087/8087 files, 15269/15269 runs**.
- ES2015–ES2026 is a **practical supported subset**, not a claim of full
  conformance to every edition. Curated Test262 slice: **7306/7306 files,
  14419/14419 runs** (typed arrays/base64/resizable, Proxy invariants,
  `WeakRef`/`FinalizationRegistry`, Set methods, explicit resource management,
  fixed-length and growable `SharedArrayBuffer`/`Atomics`, `String.prototype.normalize`,
  practical `Intl` for `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`, plus
  programmatic locale parameters/JSON/default locale and practical JS options,
  and extended stub-compatible `Intl` (`Locale`, `RelativeTimeFormat`,
  `ListFormat`, `DisplayNames`, `Segmenter`, `DurationFormat`,
  `supportedValuesOf`, `selectRange`, NumberFormat/DateTimeFormat extensions);
  immutable buffers and full CLDR/Intl are excluded/out of plan and listed in
  `docs/ARCHITECTURE.md` §22.2).
- Build, `tests/run_tests.sh` and differential fuzzing against Node are green;
  see **Verification** for the fuzzer command.
- Fixes and full verification (2026-12-28, rep50–rep51): 9 in-scope bugs closed
  (`Function.prototype.toString` CR/CRLF — 4 runs; early SyntaxError for logical
  assignment with a call-expression LHS — 5 runs) and `$262.IsHTMLDDA`
  (42 files / 84 runs; 54 previously failed runs). Full Test262 confirmed
  `86 165 passed / 17 587 failed`, 0 timeout/crash and 0 regressions against
  the rep48 baseline; report — `bugs/rep51.txt`, artifacts —
  `tmp/repro/full_after_scope.*`.
- Test262 classifier sync (2026-12-28, rep53): `tests/test262/run_full.py` no
  longer marks `$262.IsHTMLDDA` as `host-required` in normal mode (without
  `--include-all`); the targeted `--feature IsHTMLDDA` run — 42 files / 84 runs,
  **84/84 passed**, 0 failed, 0 excluded. The rep51 full baseline is unchanged.
- Repeat full Test262 (2026-12-28, rep54) confirmed the same numbers:
  **86 165 passed / 17 587 failed / 103 752 runs = 83.049%**, timeout 0,
  crash 0, parse-error 581, 294 fixtures; artifacts —
  `tmp/repro/full_after_rep53.*`, report — `bugs/rep54.txt`; delta to rep51 is
  zero (0 status differences).
- Recent additions (2026-12-23): post-C closeout Waves 1–3 — separate
  parameter/body environments, early `super` errors, name inference, named
  function expression binding, `extends null`; iterator destructuring with
  `IteratorClose`/elision, object rest with single computed-key evaluation,
  `super` pattern targets, `for (using ...)`; forward/duplicate named groups
  and `\q` string-set operations. Test262 slice: 7306/7306 files,
  14419/14419 runs.
- W4–W7 additions: direct eval/static-field `super`, `DisposableStack`/
  `AsyncDisposableStack`, `Array.fromAsync`, ephemeron WeakMap/symbol GC,
  CLI module mode, binary FS, SAB grow accounting, `console`/source maps/heap
  snapshot, host profiler API, UI persistent breakpoints, Intl
  plural/collation/`currencyDisplay:"name"`, non-BMP simple case folding,
  inherited-property IC/shape epoch and direct-stack call fast path.
- `docs/ARCHITECTURE.md` §24.10.6 post-C performance plan stages 1–4: dense
  `Array` `push/pop/shift/unshift` fast paths, property-map tombstones+MRU,
  lightweight `RegExpResult`, and property/call superinstructions. The
  OrderBook ES5 benchmark is the primary application-level reference
  (2026-12-23: 8 472 ticks/sec median; see
  `docs/CROSS_ENGINE_BENCHMARKS.md`).
- Additions (2026-12-22): `TJSEngineRunner` (threaded host wrapper with
  `Poll`/`OnEvent`, `rrText`/`rrClone`/`rrBoth`, cancel/pause/debug/modules);
  `scripts/fuzz_compare.py` and `tests/cases/differential_regressions.js`;
  Intl locales `tr-TR` and `be-BY`, `RegisterIntlLocale`/`IntlDefaultLocale` and
  JS options (`numberingSystem`, `calendar`, `hourCycle`, `timeZone`,
  `currencyDisplay`, `signDisplay`, `numeric`, `caseFirst`, `usage`);
  `String.prototype.at`, negative-boundary `Array.prototype.slice`, and
  RegExp `split` edge-case fixes.
- ES2015–ES2026 subset: `let/const`, classes (`extends/super`, fields, private
  `#names`, static blocks), arrow functions, spread, destructuring,
  default/rest parameters, object literals with computed keys/accessors,
  `Symbol`/well-known symbols (including `isConcatSpreadable`/`unscopables`,
  wrappers and `description`),
  iterators with their standard prototypes and `for...of`, generators
  (`function*`, `yield`/`yield*`, `next/return/throw`, generator methods and
  intrinsics), `async`/`await` (async functions/arrows/methods, promise
  integration and microtask ordering), async iteration (`for await...of`,
  `Symbol.asyncIterator`, Async-from-Sync wrapper), async generators
  (`async function*`, async `yield`/`yield*`), ES2015 modules
  (`import`/`export`, live bindings, loader callbacks, top-level await with
  Promise<namespace>), template literals,
  `Map`/`Set`/`WeakMap`/`WeakSet`, `WeakRef`/`FinalizationRegistry`,
  `Promise`/`queueMicrotask` (capabilities,
  `all/race`, species-aware `then`, unhandled-rejection diagnostics, async
  iterator helpers, `using`/`await using`, `SuppressedError`, strict-mode
  proper tail calls), `Reflect`, `0b/0o`, `**`, RegExp `y`, and
  many ES2015–2017 library statics/methods.
- Also ES2019–ES2026 syntax: optional chaining `?.`, `??`, logical
  assignment `||=`/`&&=`/`??=`, numeric separators, `catch {}`, hashbang,
  top-level await, RegExp inline modifiers, `using`/`await using`.
- `String.prototype.normalize` (NFC/NFD/NFKC/NFKD) and a practical `Intl`
  subset (`NumberFormat`/`DateTimeFormat`/`Collator`/`PluralRules`,
  `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`; built-in Collator uses
  root/en fallback, JSON/programmatic locales can supply collation metadata).
  Locale parameters can be set programmatically (`RegisterIntlLocale`), loaded
  per engine from UTF-8 JSON (`TJSEngine.LoadIntlLocale`), or selected as the
  per-engine default (`IntlDefaultLocale`); practical JS options include
  `numberingSystem`, `calendar`, `hourCycle`, `timeZone`, `currencyDisplay`
  (including `name`), `signDisplay`, `numeric`, `caseFirst`, and `usage`, and
  JSON/programmatic locales support plural rules and collation metadata.
- Extended `Intl` API (stub compatibility, en-US data for new formatters; the
  locale set stays at six): `Intl.Locale`, `Intl.RelativeTimeFormat`,
  `Intl.ListFormat`, `Intl.DisplayNames`, `Intl.Segmenter` (with iterable
  `Segments` and `containing`), `Intl.DurationFormat` (staging),
  `Intl.supportedValuesOf`, `Intl.__corvusStub`, `PluralRules.selectRange`,
  `NumberFormat` extensions (`notation`/`compact`/`unit`/`currencySign`/
  significant digits/`formatRange*`) and `DateTimeFormat` extensions
  (`dateStyle`/`timeStyle`/`fractionalSecondDigits`/`weekday`/`era`/2-digit
  year/`formatRange*`). Limits: simplified `Segmenter`,
  `Locale.maximize/minimize` return `self`; full CLDR/IANA tz is out of plan.
- ES2019–ES2026 library: `globalThis`, Array at/flat/flatMap/findLast/
  toSorted/toReversed/toSpliced/with, Object fromEntries/hasOwn/groupBy,
  String at/trimStart/trimEnd/replaceAll/matchAll/isWellFormed/toWellFormed,
  `Symbol.matchAll`, Iterator helpers (sync/async), `String.fromCodePoint`, `RegExp.escape`,
  `Error.cause/isError`, `AggregateError`, Math.f16round/sumPrecise, Promise
  finally/allSettled/any/withResolvers/try, Set methods, Map/WeakMap
  `getOrInsert*`, RegExp `s`/named groups/lookbehind/`d`, `u`/`v`, `\p{...}`,
  inline modifiers and Symbol dispatch.
- RegExp legacy statics (`RegExp.input`/`lastMatch`/`leftContext`/
  `rightContext`/`lastParen`/`$1..$9` and accessor aliases `$&`, `` $` ``, `$'`,
  `$_`, `$+`), Annex B HTML comments in Script goal, and source retention for
  `Function.prototype.toString`.
- Host process protection: `StepLimit`, `TimeLimitMs`, `RequestCancel` and
  `MemoryLimit` (approximate JS-heap limit), atomic cancel/pause in
  `TJSEngine`, and `TJSEngineRunner` for a separate engine thread.
- Host JSON helpers: `ParseJSON`, `StringifyJSON` (`UnicodeString`) and
  `StringifyJSONValue` (`TJSValue`) with `toJSON`, cycle checks and `LastError`.
- Dynamic `import()`/`import.meta`, import attributes/JSON modules, and
  host-populated module metadata.
- `BigInt` literals, arithmetic/comparison/bitwise operators,
  `asIntN`/`asUintN`.
- `ArrayBuffer`, `DataView` and typed arrays, including BigInt/Float16 views,
  base64/hex `Uint8Array` methods, resizable/transferable buffers, plus
  fixed-length and growable `SharedArrayBuffer` and `Atomics` (including
  `Atomics.waitAsync`).
- `Proxy`/`Proxy.revocable` (full trap set and Test262 invariant matrix),
  ES2025 Set methods, Map/WeakMap `getOrInsert*`, Promise.try/withResolvers,
  `using`/`await using`, `%AsyncIteratorPrototype%[@@asyncDispose]`, and a
  host-driven worker runtime (`TJSWorker`/`TJSWorkerManager`, structured clone
  and ArrayBuffer transfer).
- Host object API: `WrapObject`/`DetachObject`/`BindProperty`/`BindMethod`/
  `BindPublished` and `HasLiveWrapperForObject` (safe O(N) live-wrapper query).
- Host tooling: per-engine `console` (`log/info/warn/error/debug` routed through
  `print`), Source Map v3 registry (regular/indexed `sections`, `names`,
  `sourcesContent`, mapped frame/error coordinates, `MapStackString`),
  `HeapSnapshotJSON`, runtime profiler API (`StartProfiler`/sampling callback/
  `ProfilerSnapshotJSON`), binary `fs.readFileBinary`/`writeFileBinary`/
  `appendFileBinary`, and CLI module mode (`--module`/`-m` or `.mjs`; relative,
  absolute, `file://` and bare `node_modules` resolution, TLA).
- Not implemented / not planned: browser `Worker` global/`importScripts`,
  immutable `ArrayBuffer`, full CLDR/Intl (not planned: six built-in locales +
  programmatic parameters/JSON/default locale), Stage 3 proposals (`Temporal`,
  decorators, source phase imports), full cross-realm/async
  Test262 harness and full ES2026 conformance. Symbols are collected by GC with
  identity preserved through symbolic property-map keys; WeakMap/WeakSet use
  ephemeron-fixpoint semantics and `Symbol.for` remains a GC root; very heavy
  backreference RegExp patterns may raise a catchable `RangeError` under the
  step budget.
  Unicode RegExp uses UCD 15.1 in the practical scope (no emoji string
  properties); R-1a uses an iterative explicit-stack matcher with an undo log
  and memoization, so long subjects and typical backref-free branching
  quantifiers (`(a)*`, `(?:ab)*`, `(abc)+`, `(a|aa)*`, `b*b+`) avoid
  native-stack overflow and complete without a spurious `RangeError`; the
  tagged Pike VM (R-1b) covers backref-free/lookaround-free/non-Unicode
  patterns linearly, while NP-hard backreference fragments remain protected by
  a catchable `RangeError` (see `docs/ARCHITECTURE.md` §24.5/§24.10.1b).
  Accepted post-C debt: emoji string properties/lazy lookbehind/generated
  property tests, true parallel FS backend, Windows symlink runtime untested,
  DAP/remote, UI run history/open tabs, source maps external `url` sections/
  Error.stack synthesis, Intl practical plural/CLDR limits, GC
  generations/incremental and shape transitions. Large-stage backlog:
  `docs/FUTURE_ES_FEATURES.md`.

Details and current limitations — in `docs/ARCHITECTURE.en.md` and
`docs/USER_API_MANUAL.en.md`.

## UI example

A Lazarus/LCL editor and debugger example lives in `ui/`:

```sh
lazbuild --build-mode=Linux ui/CorvusJSui.lpi
./ui/CorvusJSui
```

It requires Lazarus with LCL and SynEdit. The window provides a JavaScript
editor, Output/Call Stack/Locals/Watch tabs, and toolbar/menu actions for
Run, Debug, Continue, Step Into/Over/Out, Stop and breakpoint toggling.
`F5` runs, `F9` starts debugging, `F8`/`F7`/`Shift+F8` step, and
`Ctrl+F8` toggles a breakpoint at the caret. Watch is shown only while the
debugger is paused; see [`ui/README.md`](ui/README.md) for the detailed guide.
The `TJSEngineRunner` host wrapper for running the engine on a separate thread
is described in [`docs/USER_API_MANUAL.md`](docs/USER_API_MANUAL.md) §8.5.

## Requirements

- Free Pascal 3.2.2+ in ObjFPC mode.
- Linux x86_64 is the primary build configuration; the engine uses RTL/FCL
  without LCL.
- Windows x86_64 is supported by cross-compilation: the CLI and the UI example
  both build successfully (see **Build**).
- No external libraries required.

## Build

```sh
./compile.sh
```

The result is the executable file `./JScript`.

Windows x86_64 cross-build (verified):

```sh
./compile_windows.sh
```

The result is `JScript_win64.exe` (PE32+ console executable). The Lazarus build
mode is equivalent:

```sh
lazbuild --build-mode=Windows_x64 JScript.lpi
```

The UI example also has a Windows build mode:

```sh
lazbuild --build-mode=Win32 ui/CorvusJSui.lpi
```

Result: `ui/CorvusJSui.exe` (PE32+ GUI executable).

## CLI

```sh
./JScript script.js
./JScript -e 'print(1 + 2)'
./JScript --debug script.js
./JScript --module script.mjs   # or -m; .mjs enables module mode automatically
./JScript
```

Without arguments, the REPL starts. Timers/deferred queue in the CLI and REPL
are not pumped automatically — this is the responsibility of the embedding application.

Module mode uses the CLI's local file loader: relative/absolute specifiers,
`file://` URLs and bare packages (`node_modules`, `package.json` `main`/
`module`/`index.js`, scoped packages and subpaths) are resolved from the
referrer, JSON modules/import attributes are supported, and the deferred/
microtask queue is pumped until the completion Promise settles (top-level
await). A module evaluation rejection is reported on stderr and exits with a
nonzero status.

## Embedding

```pascal
uses
  SysUtils, jscore, jsengine;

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

A single instance of `TJSEngine` is used by one thread. Different instances
are fully isolated and can run in parallel. Cross-thread posting of
`PostCall`/`PostMessage` requires a prior `Protect`. `TJSWorker` runs a separate
engine on its own thread; `TJSWorker.Poll`/`TJSWorkerManager.Poll` must be
called from the host event loop. `SharedArrayBuffer` storage is shared between
worker engines and serialized by `Atomics`; no global scheduler is used.

For untrusted scripts, set limits before `Evaluate`:

```pascal
E.StepLimit := 5_000_000;
E.TimeLimitMs := 500;
E.MemoryLimit := 64 * 1024 * 1024; // 0 = no limit
try
  E.Evaluate(Source, 'user.js');
except
  on EJSBudgetExceeded do ;
  on EJSMemoryLimitExceeded do ;
end;
```

## Verification

```sh
./tests/run_tests.sh
```

Test262 runs separately (requires an external Test262 checkout):

```sh
python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000
python3 tests/test262/run_es2015.py --jobs 8 --fail-samples 3000
```

`run_es2015.py` covers the curated ES2015–ES2026 supported subset, writes
`tests/test262/report-es2015.json`, and explicitly excludes unsupported
features instead of counting them as failures.

Full Test262 with the explicit `$262` harness (milestone runs only, not after
every change; `--timeout 300` is needed for slow Date/Unicode tests):

```sh
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 \
  --jobs 16 --timeout 300 --include-all \
  --out tmp/repro/full_after_rep53.json \
  --results-out tmp/repro/full_after_rep53.jsonl \
  --excluded-out tmp/repro/full_after_rep53.excluded.csv \
  --failures-out tmp/repro/full_after_rep53.failures.csv \
  --log-out tmp/repro/full_after_rep53.log
```

Current rep54 baseline (2026-12-28, confirms rep51): **86 165 passed /
17 587 failed / 103 752 runs = 83.049%**, timeout 0, crash 0, parse-error 581,
294 fixtures excluded. This is the whole corpus with `--include-all` (including
out-of-scope tests), not 100% ES2026; `$262.createRealm` remains
`manual_review`. Artifacts — `tmp/repro/full_after_rep53.*`, report —
`bugs/rep54.txt`.

Targeted `$262.IsHTMLDDA` check in normal mode (without `--include-all`):

```sh
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 \
  --feature IsHTMLDDA --jobs 8 --timeout 60
```

Expected: 42 files / 84 runs (sloppy + strict), **84/84 passed**, 0 excluded,
0 failed. This is a feature slice, not a full Test262 run.

RegExp inline modifiers (`(?ims-ims:...)`, including early errors, isolation
from constructor flags and `i`-sensitive `\b`/`\B`/`\w`/`\W`) are verified on
the dedicated Test262 subset (230 files, 460 runs, **460/460 passed**;
Test262 commit `e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2):

```sh
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 --feature regexp-modifiers --jobs 8 --timeout 10
```

This is a feature-filtered subset, **not** a full Test262 run.

Module-goal tests (`flags: [module]`) are verified on the module-goal slice
(Test262 commit `e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2):

```sh
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 --flag module --limit 100 --jobs 8 --timeout 10
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 --flag module --jobs 8 --timeout 10
```

Smoke: 100 matched files, 79 selected runs, **79/79 passed**, 0 failed
(21 excluded: 8 `host-required`, 13 `feature-not-implemented`).
Full `--flag module` slice: 843 matched files, 712 selected runs,
**712/712 passed**, 0 failed, 131 excluded (11 `host-required`,
120 `feature-not-implemented`: `import-defer`, `import-text`/`import-bytes`,
`ShadowRealm`, `source-phase-imports`, `nonextensible-applies-to-private`).
Implemented module features include `dynamic-import`, `import.meta`,
`import-attributes`, `json-modules`, `top-level-await`,
`arbitrary-module-namespace-names`, and
`export-star-as-namespace-from-module`. This is a goal-filtered slice,
**not** a full Test262 run.

Differential fuzzing against Node (skipped if `node` is absent):

```sh
python3 scripts/fuzz_compare.py --cases 200
```

## Benchmarks

Cross-engine ES5.1 suite:

```sh
python3 bench/run_compare.py --runs 5
```

The runner automatically looks for `./JScript`, `qjs`/`quickjs`, `duk`/`duktape`,
`mujs`, `besen`, `jerry`/`jerryscript` and `node`. On Ubuntu/Mint, stable
versions can be installed like this:

```sh
sudo apt-get install -y duktape quickjs mujs
```

BESEN (LGPL) is built from the GitHub mirror into `tmp/engines/besen`:

```sh
mkdir -p tmp/engines
git clone --depth 1 https://github.com/BeRo1985/besen.git tmp/engines/besen
mkdir -p tmp/engines/besen/build
fpc tmp/engines/besen/src/BESENShell.lpr -Mdelphi -O2 \
  -Fi./tmp/engines/besen/src -Fu./tmp/engines/besen/src \
  -FU./tmp/engines/besen/build -FE./tmp/engines/besen/build \
  -o./tmp/engines/besen/build/BESENShell
```

The runner will pick up `tmp/engines/besen/build/BESENShell`. Engines can be specified
explicitly:

```sh
python3 bench/run_compare.py --runs 5 --engine ./JScript --engine qjs
```

Node.js is V8 with JIT; it is useful as an upper bound but is not a
fair comparison with interpreters. The benchmark measures `ops/sec` over
intervals of ~250 ms to avoid getting zeros on fast JIT engines.
There is also an application-level scenario with formulas, loops and
function calls:

```sh
python3 bench/run_compare.py --benchmark bench/app_bench.js --runs 3
```

For the most informative application-level comparison use the ES5 order-book
stress benchmark (order book, event bus, analytics, JSON snapshots, invariant
checks):

```sh
python3 bench/run_compare.py --benchmark bench/orderbook_bench_es5.js --runs 3
```

The current slice and methodology — in `docs/CROSS_ENGINE_BENCHMARKS.en.md`; details
about the runner — in `bench/run_compare.py --help`. For practical evaluation, the
OrderBook ES5 / application-level scenario and the gap to BESEN matter more than
exact absolute values of microbenchmarks.

## Release

```sh
./scripts/package_release.sh
```

The script builds the engine, runs `tests/run_tests.sh`, creates an archive in
`dist/` with the binary, sources, documentation, tests, benchmark suite
and build/release scripts.
The default version is the build date `YYYY.MM.DD`; it can be overridden:

```sh
VERSION=2026.12.13 ./scripts/package_release.sh
SKIP_TESTS=1 ./scripts/package_release.sh
```

## Documentation

- `docs/USER_API_MANUAL.en.md` — public API and integration.
- `docs/ARCHITECTURE.en.md` — architecture, decisions, current state and plan.
- `docs/CROSS_ENGINE_BENCHMARKS.en.md` — comparison with Duktape/QuickJS/MuJS/BESEN/Node.
- `docs/PERFORMANCE_PROFILING.en.md` — profiling log and identified hotspots.

## License

MIT. See `LICENSE`.
