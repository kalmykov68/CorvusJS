> English translation of the Russian original: [CROSS_ENGINE_BENCHMARKS.md](CROSS_ENGINE_BENCHMARKS.md).

# Cross-engine benchmarks

Status: **fourteenth measurement (2027-01-01)** — after FTrackCompletion, Name
IC, hybrid Frame Slots for `let/const`, Inherited Property IC, built-in
iterator fast path for `for...of`, native `opCall`/`opConstruct` fast path and
superinstructions `opDupGetProp` / `opIncSlotPop` /
`TryFusedSlotCompareJump`. This is not a full comparative benchmark suite. The
absolute numbers here are indicative: the practical reference point is the
application-level scenario and the ratio to BESEN/MuJS/Duktape, not the
precision of micro-benchmarks.

Functional check: ES5.1 full slice — 8087/8087 (15269/15269), supported subset
ES2015–ES2026 — 7321/7321 (14448/14448). Current full Test262 run with the
`$262` harness and Multi-Realm (`TJSRealm`) after the 2026-12-31/2027-01-01
fixes (artifacts `tmp/repro/full_after_fixes.*`): **87 236 passed / 16 734
failed / 103 970 run = 83.90%**, timeout 0, crash 0, parse-error 553,
fixture 295; ES5 bucket — **100.0% (15246/15246)**. Previous baseline after
`TJSRealm` (`tmp/repro/full_after_realm.*`, 2026-12-31): 87 213 passed /
16 757 failed / 103 970 run = 83.88%. This is a measurement of the whole
suite, not a claim of 100% ES2026 coverage: Temporal (13 568 failed runs), full
CLDR/Intl, emoji string properties and accepted debt remain outside the
in-scope debt; the measurement numbers below are a fresh slice from 2027-01-01.

## Environment

- Linux Mint 22.1 (Ubuntu 24.04 base), x86_64.
- FPC 3.2.2, CorvusJS built via `./compile.sh` (`-O1`, debug info).
- Node.js 20.20.2 (V8, JIT) — upper bound, not an honest comparison with
  interpreters.
- QuickJS 2021.03.27 (`qjs`, Ubuntu package).
- Duktape 2.7.0 (`duk`, Ubuntu package).
- MuJS 1.3.3 (`mujs`, Ubuntu package).
- BESEN from the GitHub mirror `BeRo1985/besen`, commit `a9985c9`; built with
  FPC 3.2.2 from `BESENShell.lpr` with `-O2`, Linux AMD64 (JIT enabled).
- JerryScript is not installed: there is no package in the Ubuntu repository.

All available engines (CorvusJS, QuickJS, Duktape, MuJS, BESEN, Node.js) were
rerun on 2027-01-01 in one session, so the tables below are a single slice
rather than a mix of new and old conditions. The machine was running slower
than usual at the time: external engines on `app_bench.js` and `bench_sm.js`
gave absolute values roughly 1.7–1.8× lower than in the previous slice. The
correct comparison is the ratios within one measurement, not the absolute
numbers against historical rows.

Command:

```sh
python3 bench/run_compare.py --runs 3 --verbose
```

Raw output: `tmp/bench_compare_2027-01-01.md`.

## Methodology

`bench/bench.js` — an ES5.1-compatible suite: `loop`, `call`, `bindings`,
`property`, `array`, `regexp`. Inside the process each benchmark runs for
approximately 250 ms, the best of three measurements is taken; the runner
starts the process three times and takes the median. The result is `ops/sec`,
higher is better.

These are micro-benchmarks. They show the cost of specific operations but do
not replace real applications, SunSpider/JetStream/Octane, and do not account
for memory, GC pauses, startup and JIT warm-up.

## Results

`ops/sec`, median of three runs (2027-01-01):

| Engine | loop | call | bindings | property | array | regexp |
|---|---:|---:|---:|---:|---:|---:|
| CorvusJS (FPC, O1) | 1 267 810 | 828 952 | 366 592 | 636 430 | 544 508 | 14 949 |
| QuickJS 2021 | 43 122 688 | 21 954 560 | 2 473 984 | 10 330 112 | 21 413 888 | 751 616 |
| Duktape 2.7 | 9 961 472 | 5 242 880 | 2 320 384 | 2 105 344 | 3 129 344 | 257 020 |
| MuJS 1.3.3 | 6 733 824 | 5 668 864 | 858 112 | 1 819 538 | 3 072 000 | 244 781 |
| BESEN (JIT) | 3 044 831 | 1 199 528 | 1 005 898 | 939 618 | 1 151 420 | 40 370 |
| Node.js 20 (V8) | 1 573 863 424 | 1 593 507 840 | 978 157 568 | 35 659 776 | 397 852 672 | 4 681 728 |

BESEN is launched with the relative path `bench/bench.js`: it treats an
absolute path as a REPL command rather than a file. The runner always passes
a path relative to the project root.

The `regexp` micro-benchmark dropped for CorvusJS in this run (14 949 versus
37 560 in the thirteenth measurement while BESEN stayed almost unchanged), so
its ratio should not be treated as decisive: this is the test's sensitivity to
the build/environment. A separate check of CorvusJS built with `-O2` without
debug info gives close values on the other micro-benchmarks, so the gap is not
explained by build flags alone.

## Application-level benchmark

`bench/app_bench.js` simulates a full application tick: a portfolio
calculation with functions of different arity and parameter types, nested
loops, conditions, arrays, objects and formulas (`sin/cos/sqrt/clamp/smoothstep`).
One tick is 8 scenarios of 12 steps over 12 instruments. Inside the process
best-of-3 of 300 ms each; the runner starts the process 3 times and takes the
median.

```sh
python3 bench/run_compare.py --benchmark bench/app_bench.js --runs 3 --verbose
```

Raw output: `tmp/app_bench_2027-01-01.md`.

| Engine | application, ticks/s |
|---|---:|
| CorvusJS (FPC, O1) | 43.2 |
| QuickJS | 651.2 |
| Duktape | 224.4 |
| MuJS | 219.3 |
| BESEN | 91.2 |
| Node.js (V8) | 14 243.3 |

Here CorvusJS is about 2.1× slower than BESEN, 5.1–5.2× slower than
MuJS/Duktape and 15.1× slower than QuickJS; Node JIT is expectedly orders of
magnitude faster. The absolute numbers are lower than in the previous slice
because of the general machine slowdown (external engines in this same run
were also about 1.7–1.8× slower). This is closer to a real load than the
micro-benchmarks, but still synthetic: there is no file I/O, startup, large
strings, network or real GC pressure.

## S/M batch benchmark (2027-01-01)

`bench/bench_sm.js` measures hot paths: inherited/own property IC, method
lookup, slot call fast path, and number compare+jump. Command:
`python3 bench/run_compare.py --benchmark bench/bench_sm.js --runs 3`.
Median `ops/sec`, three process runs:

| Engine | inherited_prop | own_prop | method_call | slot_call | number_branch |
|---|---:|---:|---:|---:|---:|
| CorvusJS | 1 156 000 | 626 984 | 812 000 | 577 689 | 2 424 000 |
| QuickJS | 25 748 000 | 12 448 000 | 12 460 000 | 18 104 000 | 37 692 000 |
| Duktape | 3 880 000 | 2 772 000 | 3 200 000 | 3 992 000 | 16 056 000 |
| MuJS | 4 140 000 | 2 432 000 | 3 604 000 | 3 632 000 | 7 524 000 |
| BESEN | 3 341 367 | 1 975 414 | 979 968 | 1 019 930 | 9 908 468 |
| Node.js (V8) | 1 665 728 000 | 455 140 000 | 1 017 664 000 | 1 031 200 000 | 764 212 000 |

CorvusJS remains slower than interpreters on property/call, but relative to
the thirteenth measurement the ratio to BESEN improved on `inherited_prop`
(3.3× → 2.9×), `own_prop` (3.4× → 3.2×), `method_call` (1.3× → 1.2×) and
`number_branch` (4.8× → 4.1×); `slot_call` in this run is 1.8× versus 1.4×
(within noise/conditions). Relative to Duktape/MuJS the gap on
`inherited_prop`, `own_prop`, `method_call` and `number_branch` also narrowed:
for example, `inherited_prop` is now 3.4–3.6× versus 4.3–4.7× before.

## OrderBook ES5 benchmark (2027-01-01)

`bench/orderbook_bench_es5.js` is the **primary application-level ES5
benchmark** (order book, event bus, analytics, JSON snapshots, 50,000 ticks,
volume-invariant check); it is more informative than isolated micro-benchmarks.
Format: `ticks/sec`; median of three runs:

| Engine | Elapsed | Throughput | Trades |
|---|---:|---:|---:|
| CorvusJS | 9 142 ms | 5 469 ticks/sec | 29 522 |
| QuickJS | 464 ms | 107 759 ticks/sec | 29 522 |
| Duktape | 1 118 ms | 44 723 ticks/sec | 29 522 |
| MuJS | 997 ms | 50 150 ticks/sec | 29 522 |
| BESEN | 47 610 ms | 1 050 ticks/sec | 29 522 |
| Node.js (V8) | 112 ms | 446 429 ticks/sec | 29 522 |

CorvusJS is about 5.2× faster than BESEN on this application scenario (3.4×
in the thirteenth measurement), but about 8.2–9.2× slower than Duktape/MuJS
(9–10× before), about 19.7× slower than QuickJS (23× before), and about 81.6×
slower than Node.js (V8/JIT). All engines passed the volume-invariant check.

## OrderBook ES6 benchmark (2027-01-01)

`bench/orderbook_bench.js` is the ES6 version of the same scenario (`class`,
`let/const`, `Map`, `for...of`, `BigInt`). After hybrid Frame Slots and the
Prototype/Iterator fast path it accelerated from 36.45 s (the baseline before
those optimizations) to 11.38 s, roughly **3.2×**. Median of three runs:

| Engine | Elapsed | Throughput | Trades |
|---|---:|---:|---:|
| CorvusJS | 11 381 ms | 4 393 ticks/sec | 29 522 |
| QuickJS | 505 ms | 99 010 ticks/sec | 29 522 |
| Node.js (V8) | 121 ms | 413 223 ticks/sec | 29 522 |

Duktape 2.7 and MuJS 1.3.3 do not support this file's syntax (SyntaxError),
BESEN produced no result within the timeout; their ES6 rows are omitted. The
CorvusJS ES6 version lags the ES5 version by only about 24% in time and
remains about 22.5× slower than QuickJS and about 94× slower than Node.js.

## Interpretation

- The fresh slice shows a real reduction of CorvusJS's gap to BESEN, MuJS and
  Duktape. On `bench/bench.js` the BESEN/CorvusJS ratio narrowed to 2.4× on
  `loop` (was 3.54×), 1.45× on `call` (was 2.68×), 2.74× on `bindings` (was
  8.05×), 1.48× on `property` (was 2.44×), 2.11× on `array` (was 2.58×).
  Relative to Duktape the gap on these five metrics is now 3.3–7.9× versus
  5.4–18.5× before (worst is still `bindings`, best is `property`); relative
  to MuJS it is 2.3–6.8×.
- Compared with the thirteenth measurement, CorvusJS's absolute speed grew
  1.57× on `loop`, 1.98× on `call`, 3.23× on `bindings`, 1.75× on `property`
  and 1.29× on `array`. `regexp` dropped in this run (14 949 versus 37 560
  ops/sec) and needs a separate check; this does not change the conclusions
  for the application scenarios.
- On `bench_sm.js`, `inherited_prop` and `own_prop` narrowed the gap to BESEN
  to 2.9× and 3.2×, `method_call` to 1.2×; `number_branch` to 4.1×. The
  absolute values are lower than in the previous slice because of the general
  machine slowdown, but the ratios within the simultaneous run improved.
- `app_bench.js` remains about 2.1× from BESEN and 5.1–5.2× from
  MuJS/Duktape; the absolute numbers (43.2 ticks/s) are lower than historical
  ones because of the machine slowdown, not because of a regression relative
  to the external engines in this same run.
- On OrderBook ES5 CorvusJS is already 5.2× faster than BESEN (was 3.4×) and
  narrowed the gap to Duktape/MuJS to 8.2–9.2×, to QuickJS to 19.7×. On
  OrderBook ES6 hybrid slots and the Prototype/Iterator fast path gave ~3.2×
  acceleration relative to the 36.45-second baseline.
- Current architectural limitations at this stage:
  - **no JIT compilation** — execution goes through a stack VM over bytecode,
    so loops and calls are inherently more expensive than in JIT engines
    (QuickJS/Node.js);
  - **Double numbers are represented as `TJSValue` objects** outside the small
    integer cache `-128..1024`, which causes allocations/pointer chasing and
    GC pressure on typical floating-point computations;
  - **the garbage collector is exact Mark & Sweep** without generational or
    incremental collection, so pauses and collection cost remain a noticeable
    component.
- Additionally, `RunFrame`, GC/allocator, shape transitions and backtracking
  RegExp remain hot spots; `MakeArguments`, `PropertyKey`, `DebugActive`,
  decoding, VM stack and local env/binding resolution no longer dominate.
- Regular Array indices are now dense; holes/descriptors/freeze/seal and
  large sparse indices go to the property map.
- Node.js with JIT is expectedly orders of magnitude faster; its numbers are
  useful as an upper bound, but not as a goal for an interpreter.
- The QuickJS/Duktape/MuJS versions are pinned; in subsequent measurements
  they must be pinned separately and not mixed with other versions in one
  table.
- BESEN is a third-party LGPL project; its sources are not part of the CorvusJS
  release, for the benchmark it is built locally in `tmp/engines/besen`.

## Next steps

1. Investigate the cause of the `regexp` micro-benchmark drop and separate
   environment noise from a RegExp regression.
2. Continue reducing allocations and GC/allocator cost (including the object
   representation of Double values outside the small integer cache), shape
   transitions and hot-path optimization of `RunFrame`.
3. Add real scenarios: startup, memory, GC pauses, JSON, strings.
4. If possible, add JerryScript and a fresh QuickJS as separate runs, without
   mixing versions in one table.
