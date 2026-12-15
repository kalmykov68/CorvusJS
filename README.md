> English version. Russian original: [README.ru.md](README.ru.md).

# PasJS

The project is **PasJS**. For compatibility, the CLI binary and source file names
remain `JScript` (`JScript.lpr`, `./JScript`); file names are intentionally unchanged.

A JavaScript engine on Free Pascal: base **ECMA-262 5.1** plus the implemented
ES6 subset. Used as a CLI interpreter and as an embeddable engine
in Lazarus/FPC applications through the public class `TJSEngine`.

## Status

- ES5.1 Test262 slice: **8087/8087 files, 15269/15269 runs**.
- Build and `tests/run_tests.sh` are green.
- ES6 subset: `let/const`, classes (`extends/super`, fields, private
  `#names`, static blocks), arrow functions, spread, destructuring,
  default/rest parameters, `Symbol`/iterators/`for...of`, template literals.
- Host process protection: `StepLimit`, `TimeLimitMs`, `RequestCancel` and
  `MemoryLimit` (approximate JS-heap limit).
- Not yet available: `Map`/`Set`, `Promise`/`async/await`, generators, modules,
  typed arrays, `Proxy`/`Reflect`, `BigInt` and worker threads.

Details and current limitations — in `docs/ARCHITECTURE.en.md` and
`docs/USER_API_MANUAL.en.md`.

## Requirements

- Free Pascal 3.2.2+ in ObjFPC mode.
- Linux for the current build configuration; the engine uses RTL/FCL without LCL.
- No external libraries required.

## Build

```sh
./compile.sh
```

The result is the executable file `./JScript`.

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
`PostCall`/`PostMessage` requires a prior `Protect`.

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

ES5.1 Test262 runs separately (requires an external Test262 checkout):

```sh
python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000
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

## License

MIT. See `LICENSE`.
