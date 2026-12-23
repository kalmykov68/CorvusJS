> English translation of the Russian original: [CROSS_ENGINE_BENCHMARKS.md](CROSS_ENGINE_BENCHMARKS.md).

# Cross-engine benchmarks

Status: **thirteenth measurement** (after direct stores, `PropertyKey`, lazy
`arguments`, frame-level SEH, direct `TList`, inline decoding,
`TJSValueStack`, line hint, dense Array, superinstructions, frame slots and
fused slot opcodes), not a full comparative benchmark suite.
The CorvusJS row was updated after the memory limit; external engines are from
the last stable full run (the machine throttled noticeably during repeats).
The absolute numbers here are indicative: the practical reference point is the
application-level scenario and the gap to BESEN, not the precision of
micro-benchmarks.

Functional check on 2026-12-23: ES5.1 Test262 8087/8087 (15269/15269),
supported subset 7306/7306 (14419/14419); the measurement numbers below are a
historical slice and were not recomputed for the latest changes.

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

Command:

```sh
python3 bench/run_compare.py --runs 3 --verbose
```

Raw output: `tmp/bench_compare_system.md`.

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

`ops/sec`, median of three runs:

| Engine | loop | call | bindings | property | array | regexp |
|---|---:|---:|---:|---:|---:|---:|
| CorvusJS (FPC, O1) | 806 299 | 417 631 | 113 328 | 364 269 | 422 603 | 37 560 |
| QuickJS 2021 | 40 468 480 | 21 250 048 | 2 308 096 | 9 699 328 | 20 086 784 | 681 984 |
| Duktape 2.7 | 9 502 720 | 5 193 728 | 2 097 152 | 1 982 464 | 2 957 312 | 241 664 |
| MuJS 1.3.3 | 6 373 376 | 5 292 032 | 800 768 | 1 703 936 | 3 022 848 | 232 542 |
| BESEN (JIT) | 2 852 550 | 1 118 776 | 912 099 | 886 953 | 1 089 449 | 37 883 |
| Node.js 20 (V8) | 1 486 405 632 | 1 487 470 592 | 909 295 616 | 31 219 712 | 370 876 416 | 4 308 992 |

BESEN is launched with the relative path `bench/bench.js`: it treats an
absolute path as a REPL command rather than a file. The runner now always
passes a path relative to the project root.

A separate smoke check of CorvusJS built with `-O2` without debug info produced
close values (within ~10% on these micro-benchmarks), so the gap is not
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

Raw output: `tmp/profile/app_bench_system.md`.

| Engine | application, ticks/s |
|---|---:|
| CorvusJS (FPC, O1) | 82.2 |
| QuickJS | 1 153.3 |
| Duktape | 418.6 |
| MuJS | 375.4 |
| BESEN | 156.2 |
| Node.js (V8) | 28 313.3 |

Here CorvusJS is about 1.9× slower than BESEN, 4.6–5.1× slower than
MuJS/Duktape and 14× slower than QuickJS; Node JIT is expectedly orders of
magnitude faster. This is closer to a real load than the micro-benchmarks, but
still synthetic: there is no file I/O, startup, large strings, network or real
GC pressure.

## S/M batch benchmark (2026-12-23)

`bench/bench_sm.js` measures the new hot paths: inherited/own property IC,
method lookup, slot call fast path, and number compare+jump. Command:
`python3 bench/run_compare.py --benchmark bench/bench_sm.js --runs 3`.
Median `ops/sec`, three process runs:

| Engine | inherited_prop | own_prop | method_call | slot_call | number_branch |
|---|---:|---:|---:|---:|---:|
| JScript | 1 696 000 | 956 000 | 1 160 000 | 1 180 000 | 3 308 000 |
| QuickJS | 44 984 000 | 22 528 000 | 21 908 000 | 32 636 000 | 64 668 000 |
| Duktape | 7 984 000 | 5 408 000 | 5 748 000 | 7 488 000 | 29 932 000 |
| MuJS | 7 352 000 | 4 612 000 | 6 216 000 | 6 300 000 | 12 456 000 |
| BESEN | 5 551 197.7 | 3 202 514.5 | 1 525 699.5 | 1 644 952.7 | 15 989 642.2 |
| Node.js (V8) | 2 838 900 000 | 1 903 552 000 | 1 751 080 000 | 2 475 176 000 | 1 731 528 000 |

CorvusJS remains slower than interpreters on property/call, but inherited IC and
the slot-call fast path produce predictable values; `number_branch` shows the
expected compare+jump fusion gain.

## OrderBook ES5 benchmark (2026-12-23)

`bench/orderbook_bench_es5.js` is the **primary application-level ES5
benchmark** (order book, event bus, analytics, JSON snapshots, 50,000 ticks,
volume-invariant check); it is more informative than isolated micro-benchmarks.
Format: `ticks/sec`; median of three runs (2026-12-23):

| Engine | Elapsed | Throughput | Trades |
|---|---:|---:|---:|
| JScript | 5902 ms | 8 472 ticks/sec | 29 522 |
| QuickJS | 261 ms | 191 571 ticks/sec | 29 522 |
| Duktape | 654 ms | 76 453 ticks/sec | 29 522 |
| MuJS | 593 ms | 84 317 ticks/sec | 29 522 |
| BESEN | 20 150 ms | 2 481 ticks/sec | 29 522 |
| Node.js (V8) | 73 ms | 684 932 ticks/sec | 29 522 |

JScript is about 3.4× faster than BESEN on this application scenario, but
about 9–10× slower than Duktape/MuJS, about 23× slower than QuickJS, and about
81× slower than Node.js (V8/JIT). All engines passed the volume-invariant check.

## Post-P1–P4 microbenchmark (2026-12-23)

`python3 bench/run_compare.py --runs 3` after dense fast paths, tombstones/MRU,
lightweight `RegExp.exec`, and property/call superinstructions (`ops/sec`,
median of three runs):

| Engine | loop | call | bindings | property | array | regexp |
|---|---:|---:|---:|---:|---:|---:|
| JScript | 1 925 610 | 1 687 552 | 282 624 | 794 624 | 873 052 | 30 118 |
| QuickJS | 83 410 944 | 37 289 984 | 3 950 592 | 17 580 032 | 35 790 848 | 1 085 440 |
| Duktape | 16 613 376 | 9 371 648 | 4 196 352 | 3 497 984 | 5 382 144 | 448 765 |
| MuJS | 10 928 128 | 9 699 328 | 1 411 072 | 2 859 008 | 5 586 944 | 417 792 |
| BESEN | 4 328 601 | 1 928 498 | 1 475 952 | 1 419 689 | 1 706 715 | 71 917 |
| Node.js (V8) | 2 394 079 232 | 2 657 730 560 | 2 536 476 672 | 69 083 136 | 1 162 264 576 | 7 034 880 |

Microbenchmarks remain auxiliary: use OrderBook ES5 and `app_bench.js` for
application decisions; on `regexp` the gap to BESEN changed direction, showing
the sensitivity of the micro-test to the build/environment version.

## Interpretation

- CorvusJS is still slower than all interpreters on basic operations:
  approximately 5.4–18.5× relative to Duktape (worst on `bindings`, best on
  `property`).
- The optimizations have noticeably narrowed the gap: relative to the first
  measurement CorvusJS became 11.10× faster on `loop`, 13.97× on `call`, 9.78×
  on `bindings`, 9.07× on `property`, 11.56× on `array` and 1.66× on `regexp`.
- BESEN (also Object Pascal, with an x86-64 JIT) is about 3.5× faster than
  CorvusJS on `loop`, 2.7× on `call`, 8.1× on `bindings`, 2.4× on `property`,
  2.6× on `array`; on `regexp` CorvusJS is already faster.
  The presence of a JIT does not by itself guarantee a high result: BESEN is
  slower than Duktape/MuJS almost everywhere.
- After the optimizations, the main limitations are `RunFrame`, GC/allocator,
  shape/inline caches, fused compare/jump and backtracking RegExp;
  `MakeArguments`, `PropertyKey`, `DebugActive`, decoding, VM stack and local
  env/binding resolution no longer dominate.
- Regular Array indices are now dense; holes/descriptors/freeze/seal and
  large sparse indices go to the property map.
- Node.js with JIT is expectedly orders of magnitude faster; its numbers are
  useful as an upper bound, but not as a goal for an interpreter.
- The old stable versions of QuickJS/Duktape/MuJS were chosen deliberately for
  the first slice; in subsequent measurements the versions must be pinned
  separately.
- BESEN is a third-party LGPL project; its sources are not part of the CorvusJS
  release, for the benchmark it is built locally in `tmp/engines/besen`.

## Next steps

1. Dense arrays and property lookup/IC — see `ARCHITECTURE.md`, §22.2 item 3.
2. Add real scenarios: startup, memory, GC pauses, JSON, strings.
3. If possible, add JerryScript and a fresh QuickJS as separate
   runs, without mixing versions in one table.
