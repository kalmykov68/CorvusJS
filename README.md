**Last updated:** 2026-12-22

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
  conformance to every edition. Curated Test262 slice: **6707/6707 files,
  13237/13237 runs** (typed arrays/base64/resizable, Proxy invariants,
  `WeakRef`/`FinalizationRegistry`, Set methods, explicit resource management,
  fixed-length and growable `SharedArrayBuffer`/`Atomics`, `String.prototype.normalize`,
  practical `Intl` for `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`, plus
  programmatic locale parameters/JSON/default locale and practical JS options;
  immutable buffers and full CLDR/Intl are excluded/out of plan and listed in
  `docs/ARCHITECTURE.md` §22.2).
- Build, `tests/run_tests.sh` and differential fuzzing against Node are green;
  see **Verification** for the fuzzer command.
- Recent additions (2026-12-22): `TJSEngineRunner` (threaded host wrapper with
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
  `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`; Collator root/en fallback).
  Locale parameters can be set programmatically (`RegisterIntlLocale`), loaded
  per engine from UTF-8 JSON (`TJSEngine.LoadIntlLocale`), or selected as the
  per-engine default (`IntlDefaultLocale`); practical JS options such as
  `numberingSystem`, `calendar`, `hourCycle`, `timeZone`, `currencyDisplay`
  and `signDisplay` are supported.
- ES2019–ES2026 library: `globalThis`, Array at/flat/flatMap/findLast/
  toSorted/toReversed/toSpliced/with, Object fromEntries/hasOwn/groupBy,
  String at/trimStart/trimEnd/replaceAll/matchAll/isWellFormed/toWellFormed,
  `Symbol.matchAll`, Iterator helpers (sync/async), `String.fromCodePoint`, `RegExp.escape`,
  `Error.cause/isError`, `AggregateError`, Math.f16round/sumPrecise, Promise
  finally/allSettled/any/withResolvers/try, Set methods, Map/WeakMap
  `getOrInsert*`, RegExp `s`/named groups/lookbehind/`d`, `u`/`v`, `\p{...}`,
  inline modifiers and Symbol dispatch.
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
- Not implemented / not planned: browser `Worker` global/`importScripts`,
  immutable `ArrayBuffer`, full CLDR/Intl (not planned: six built-in locales +
  programmatic parameters/JSON/default locale), Stage 3 proposals (`Temporal`,
  decorators, source phase imports, `Array.fromAsync`), full cross-realm/async
  Test262 harness and full ES2026 conformance. Symbols are GC roots, so
  weak-symbol collection semantics are simplified; very heavy backreference
  RegExp patterns may raise a catchable `RangeError` under the step budget.
  Unicode RegExp uses UCD 15.1 in the practical scope (no emoji string
  properties); R-1a uses an iterative explicit-stack matcher with an undo log
  and memoization, so long subjects and typical backref-free branching
  quantifiers (`(a)*`, `(?:ab)*`, `(abc)+`, `(a|aa)*`, `b*b+`) avoid
  native-stack overflow and complete without a spurious `RangeError`; the
  tagged Pike VM (R-1b) covers backref-free/lookaround-free/non-Unicode
  patterns linearly, while NP-hard backreference fragments remain protected by
  a catchable `RangeError` (see `docs/ARCHITECTURE.md` §24.5/§24.10.1b).
  Large-stage backlog: `docs/FUTURE_ES_FEATURES.md`.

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
lazbuild --build-mode=Windows_x64 JScript.lpi
```

Result: `JScript_win64.exe` (PE32+ console executable).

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
./JScript
```

Without arguments, the REPL starts. Timers/deferred queue in the CLI and REPL
are not pumped automatically — this is the responsibility of the embedding application.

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

The current slice and methodology — in `docs/CROSS_ENGINE_BENCHMARKS.en.md`; details
about the runner — in `bench/run_compare.py --help`. For practical evaluation, the
application-level scenario and the gap to BESEN matter more than exact absolute
values of microbenchmarks.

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
- `docs/BINDING_LOOKUP_PERFORMANCE.en.md` — performance study of
  bindings and current limits of lookup/env.
- `docs/CROSS_ENGINE_BENCHMARKS.en.md` — comparison with Duktape/QuickJS/MuJS/BESEN/Node.
- `docs/PERFORMANCE_PROFILING.en.md` — profiling log and identified hotspots.
- `docs/FUTURE_ES_FEATURES.md` — roadmap/backlog beyond the implemented subset.

## License

MIT. See `LICENSE`.
