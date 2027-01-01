**Last updated:** 2027-01-01

> English version. Russian original: [README.ru.md](README.ru.md).

Forum discussion: https://forum.lazarus.freepascal.org/index.php/topic,75382.0.html

# CorvusJS

A JavaScript engine on Free Pascal: base **ECMA-262 5.1** plus the implemented
ES2015–ES2026 subset. Used as a CLI interpreter and as an embeddable engine
in Lazarus/FPC applications through the public class `TJSEngine`.

## Status

- Base standard: **ECMA-262 5.1** is complete; ES5.1 Test262 slice:
  **8087/8087 files, 15269/15269 runs**.
- ES2015–ES2026 is a **practical supported subset**: `let/const`, classes
  (`extends/super`, fields, private `#names`, static blocks), arrow functions,
  spread/destructuring, default/rest/pattern parameters, template literals,
  `Symbol`/well-known symbols, iterator/`for...of`, generators, `async`/`await`,
  `for await...of`, async generators and async iterator helpers, ES2015 modules
  (`import`/`export`, dynamic `import()`, `import.meta`, import attributes/JSON,
  top-level await), `Map`/`Set`/`WeakMap`/`WeakSet`, `Promise`/`queueMicrotask`,
  `Reflect`, `Proxy`, `BigInt`, `ArrayBuffer`/`DataView`/typed arrays
  (BigInt/Float16, base64/hex, resizable/transferable), `SharedArrayBuffer`/
  `Atomics` (fixed-length and growable), `WeakRef`/`FinalizationRegistry`,
  `using`/`await using`, `DisposableStack`/`AsyncDisposableStack`,
  `String.prototype.normalize`, practical `Intl` (six locales + programmatic
  parameters/JSON/default locale) and the extended stub-compatible `Intl` API,
  RegExp (`s`, named groups, lookbehind, `d`, `u`/`v`, `\p{...}`, inline
  modifiers, Symbol dispatch, legacy statics), ES2015–ES2026 syntax/library
  additions, proper tail calls, `TJSEngineRunner`, host-driven worker runtime
  (`TJSWorker`/`TJSWorkerManager`), CLI module mode, binary FS, host tooling
  (`console`, source maps, heap snapshot, profiler). Host wrappers are cached
  by the engine (weak per-engine cache), lazy property resolution uses
  `OnResolveUnknownProperty`, and indexed Pascal properties (`Page[12]`,
  getter/setter, compound operations) use `BindIndexedProperty`.
- Curated ES2015–ES2026 Test262 slice: **7321/7321 files, 14448/14448 runs** (current Test262 checkout, 2026-12-31).
  Full Test262 with the explicit `$262` harness (`--include-all`, FPC 3.2.2):
  current run after `TJSRealm` and the 2026-12-31/2027-01-01 fixes (artifacts
  `tmp/repro/full_after_fixes.*`): **87 236 passed / 16 734 failed / 103 970
  runs (83.90%)**, timeout 0, crash 0, parse-error 553, 295 fixtures excluded,
  ES5 bucket **100.0% (15246/15246)**, no regressions. Previous baseline after
  `TJSRealm` (`tmp/repro/full_after_realm.*`, 2026-12-31): 87 213 passed /
  16 757 failed / 103 970 runs (83.88%). This is a whole-corpus measurement
  including out-of-scope tests, not a 100% ES2026 claim; `$262.createRealm` is
  implemented through `TJSRealm` (2026-12-31, see `docs/ARCHITECTURE.md` §25);
  historical baseline before `TJSRealm` — rep54 (86 165 / 17 587 / 103 752 =
  83.049%). Targeted fixes on 2026-12-31 (legacy caller/arguments, UCD
  generator, private extensibility, TypedArray slice) are documented in
  `docs/ARCHITECTURE.md` §24.10.10; leak, locking and semantics fixes on
  2027-01-01 (regexp parse/token cleanup, bounded Proxy descriptor cache,
  `Set.prototype.difference` key snapshot, `Promise.any([])` rejection,
  `Map.groupBy` iterator-close preservation, DataView unlocked checks) are
  documented in §24.10.11. Intl.NumberFormat, JSON.stringify replacer and
  module error-value fixes on 2027-01-01 are documented in §24.10.12.
- Not implemented / out of plan: browser `Worker` global/`importScripts`,
  immutable `ArrayBuffer`, full CLDR/Intl (out of plan: six built-in locales +
  programmatic parameters/JSON/default locale), Stage D (`Temporal`,
  decorators, source phase imports), and full ES2026 conformance. Multi-realm
  `TJSRealm` and `$262.createRealm` are implemented (2026-12-31), including
  nested realms and realm-correct eval/Function/modules/errors. Unicode RegExp is implemented to the practical
  UCD 17.0 scope without emoji string properties; `Intl` has stub limits
  (`Segmenter` is simplified, `Locale.maximize/minimize` → `self`). RegExp uses
  the tagged Pike VM for backref-free/lookaround-free/non-Unicode patterns and
  an explicit-stack backtracking VM with undo log/memoization and per-match
  limits; NP-hard backref fragments may raise a catchable `RangeError`.
  Accepted debt: emoji string properties/lazy lookbehind/generated property
  tests, true parallel FS backend, Windows symlink runtime untested, DAP/remote,
  UI run history/open tabs, source maps external `url` sections/Error.stack
  synthesis, Intl practical plural/CLDR limits, GC generations/incremental and
  shape transitions.
- Build, `tests/run_tests.sh` and differential fuzzing against Node are green;
  see **Verification** for the fuzzer command.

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

### Lazy host objects and indexed properties

External Pascal objects can be created on demand: `OnResolveUnknownIdentifier`
returns the root object wrapper, `OnResolveUnknownProperty` returns a wrapper
for a missing object property, and `BindIndexedProperty` binds indexed Pascal
properties (`property Page[AIndex: ...]`):

```pascal
// the Content wrapper is created in OnResolveUnknownProperty with Page bound
E.BindIndexedProperty(ContentWrapper, Content, 'Page',
  @Bridge.GetPage, @Bridge.SetPage);
```

```js
MyDocument.Content.Page[12].Text = 'This is text';
let text = MyDocument.Content.Page[12].Text;
MyDocument.Content.Page[12] = otherPage;
```

`Content.Page` without an index throws `TypeError`; indexes preserve their raw
type (`number`, `string`, `boolean`, object, etc.); compound operations and
`++/--` are supported. All wrappers are cached by the engine (weak per-engine
cache); use `DetachHostObject(Obj)` before freeing a Pascal object. Details and
examples — `docs/USER_API_MANUAL.en.md` §6, §13.7.

The combination of `OnResolveUnknownIdentifier` + `OnResolveUnknownProperty` +
`BindIndexedProperty` + the wrapper cache is intended for **lazy object
graphs/DOM**. It can implement **DOM support in user scripts**: node wrappers are
created lazily while walking `document.body.children[0]`, not registered upfront:

```js
var root = document.getElementById('root');
var p = document.createElement('p');
p.textContent = 'Hello, DOM!';
root.appendChild(p);
print(root.children[0] === p);        // true — engine wrapper cache
print(document.body.children[0].children[0].textContent); // Hello, DOM!
```

`document` is resolved by `OnResolveUnknownIdentifier`, `body`/`parentNode` by
`OnResolveUnknownProperty`, and `children[0]` by `BindIndexedProperty` whose
getter creates the child wrapper on demand. The complete Pascal bridge and script
example is in `docs/USER_API_MANUAL.en.md` §8.3.14.

## Verification

```sh
./tests/run_tests.sh
```

The external-audit regression suite is `exttest/run_exttests.sh` (parser/module
early errors, `+In`, async arrows, `using`/`get`/`set` lookahead, nesting
limit, parser/compiler leaks checked with heaptrc). It is also invoked by
`tests/run_tests.sh`.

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
  --out tmp/repro/full_after_fixes.json \
  --results-out tmp/repro/full_after_fixes.jsonl \
  --excluded-out tmp/repro/full_after_fixes.excluded.csv \
  --failures-out tmp/repro/full_after_fixes.failures.csv \
  --log-out tmp/repro/full_after_fixes.log
```

Current baseline after `TJSRealm` and the 2026-12-31/2027-01-01 fixes
(2027-01-01, `--include-all --jobs 8 --timeout 300`): **87 236 passed /
16 734 failed / 103 970 runs = 83.90%**, timeout 0, crash 0, parse-error 553,
295 fixtures excluded; ES5 bucket **100.0% (15246/15246)**. This is the whole
corpus with `--include-all` (including out-of-scope tests), not 100% ES2026;
`$262.createRealm` is implemented through `TJSRealm` (2026-12-31, §25
ARCHITECTURE). Artifacts — `tmp/repro/full_after_fixes.*`. Previous baseline
after `TJSRealm` (`tmp/repro/full_after_realm.*`, 2026-12-31): 87 213 / 16 757 /
103 970 (83.88%). Historical pre-TJSRealm baseline — rep54 (86 165 / 17 587 /
103 752 = 83.049%, `bugs/rep54.txt`).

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
