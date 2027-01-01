# A Thousand and One Runs: the Full Test262 Through the Eyes of Six JavaScript Engines

*A comparative measurement — with artifacts, caveats, and one instructive story about a tool that almost slandered an engine.*

## Prologue

There is an old sporting principle: if you want to know real strength, do not ask the athlete how much they lift — put the barbell on the platform and let the judge decide. In JavaScript, that barbell has been **Test262**, the official ECMA-262 conformance corpus maintained by TC39 — for over a decade. Every engine's README is full of proud percentages, but those percentages often hide different rules: some count only a “curated subset”, some exclude inconvenient sections, some check not a whole test but individual assertions.

We decided not to trust anyone's banner. We took one corpus — the same 54,111 files (excluding helper `_FIXTURE.js` files) — and ran it through every JavaScript engine installed on this machine: **CorvusJS** (this repository's engine, written in Free Pascal), **Node.js 20.20.2** (V8), **QuickJS 2021-03-27**, **Duktape**, **MuJS**, and **BESEN**. That is 103,970 runs per engine: every file in `sloppy`, `strict`, and (where metadata requires) `module` variants.

This article is neither an advertisement nor a verdict. It is a report on a real experiment: numbers, tables, uncomfortable questions, and conclusions about what the numbers actually mean.

## Six engines, one corpus

- **CorvusJS** — the hero of this repository. Pure Free Pascal (ObjFPC), no external libraries, no generics or dynamic arrays, its own bytecode, stack VM, and precise mark & sweep GC. Base: ECMA-262 5.1 plus a substantial part of ES2015–ES2026.
- **Node.js 20.20.2** — the de facto reference for production JS, V8 11.3 with full ICU. Do not be surprised when it trails later: Node 20 is a 2023 snapshot and predates many 2024–2026 features.
- **QuickJS 2021-03-27** — Fabrice Bellard's compact interpreter, famous for its density and startup speed. But this build is from 2021.
- **Duktape** — an embeddable engine with an ES5.1 focus; a well-deserved veteran.
- **MuJS** — a minimalist embeddable interpreter: ES5 core plus partial ES6.
- **BESEN** — an ES5.1 engine also written in Free Pascal/Object Pascal, interesting to us as a “relative by implementation language”. Its story deserves a chapter of its own — a ready-made case study in why automation without an honest host turns into a pumpkin.

## How we measured (and why the numbers are trustworthy — with caveats)

- Corpus: `/home/andrey/PROJECTS/Test262/test` — **all** `.js` files except `_FIXTURE.js`; 54,111 files, 103,970 runs. No Test262 file was modified.
- The external corpus has no `.git`, so the Test262 commit cannot be recorded; we state that honestly in the artifacts instead of pretending to know a hash.
- For every engine we ran the same variant set derived from YAML metadata (`sloppy`/`strict`/`module`), with `assert.js`, `sta.js`, and `includes` loaded.
- For CorvusJS we used its own explicit Test262 host harness `tests/test262/harness/262.js` (`$262.global/evalScript/detachArrayBuffer/gc/IsHTMLDDA/createRealm`) and `doneprintHandle.js`. After implementing multi-realm `TJSRealm` (2026-12-31), `$262.createRealm` creates a real separate realm (including nested realms); there are no stubs. Unclosed host primitives (`$262.agent`, `AbstractModuleSource`) remain `host-required`.
- For Node and QuickJS we implemented real module mode: the test executes as ESM from its original directory (so relative imports and `_FIXTURE.js` resolve correctly), while the harness is preloaded into global scope. MuJS, Duktape, and BESEN have no ES module support — their 847 module runs are marked `unsupported-module`.
- One important detail: for single-entry engines, harness and test are executed **separately** (preload/`load`/multiple files) so that a `use strict` directive in the test does not make the entire harness strict. That is not a nitpick: in the old “glue everything into one file” approach, a strict harness broke BESEN and produced thousands of false `TypeError: Put failed`.
- Timeouts: base limit 10 seconds; on timeout, retry with an increased limit (40 seconds in the current runner, longer for residual cases). This is recorded in `results.jsonl` (`attempts`, `retry_timeout_sec`) and `run.log`.
- Raw artifacts of the six-engine comparison live in `tmp/test262_compare/full_run_20260505/`: per engine — `results.jsonl`, `failures.csv`, `summary.json`, `run.log`, `engine.json`; summary — `aggregate_summary_final.json/.md`.
- **CorvusJS update (2027-01-01):** after `TJSRealm` and the targeted 2026-12-31/2027-01-01 fixes, the full Test262 corpus was rerun on the same 54,111 files / 103,970 runs (`tests/test262/run_full.py --include-all --jobs 8 --timeout 300`, FPC 3.2.2, artifacts `tmp/repro/full_after_fixes.{json,jsonl,excluded.csv,failures.csv,log}`): **87 236 passed / 16 734 failed / 103 970 runs (83.90%)**, timeout 0, crash 0, parse-error 553, 295 fixtures; ES5 bucket — **100.0% (15246/15246)**. Previous baseline after `TJSRealm` (`tmp/repro/full_after_realm.*`, 2026-12-31): 87 213 passed / 16 757 failed (83.88%). CorvusJS numbers and tables below come from the new run; the other five engines' numbers come from the original comparison run. Timing tables in the performance section are historical from the original run and were not remeasured after `TJSRealm`.
- **Targeted 2026-12-31 fixes (ES5 legacy caller/arguments + UCD/private/TypedArray):** the three ES5 baseline failures — `test/built-ins/Function/15.3.5.4_2-76gs.js`, `test/language/arguments-object/10.6-13-a-2.js`, and `test/language/arguments-object/10.6-13-a-3.js` — are fixed; also fixed `scripts/gen_unicode_regex.py` (`Cn` in GC aggregates `C`/`Other`, `ScriptExtensions.txt` overriding `Scripts.txt`) with `src/jsunicode.pas` regenerated, added `IsExtensible` checks and copying of private methods/accessors onto instances, and made `TypedArray.prototype.slice` copy bytes for the same element kind. Targeted Test262 files — 16/16 runs (`tmp/repro/fix_batch_targeted.log`); ES5.1 curated — 8087/8087 files (15269/15269 runs, `tmp/repro/fix_batch_es5.json`), ES2015–ES2026 curated — 7321/7321 files (14448/14448 runs, `tmp/repro/fix_batch_es2015_2.json`). The 2026-12-31 and 2027-01-01 fixes closed 23 runs of the `full_after_realm` baseline (including 3 ES5 legacy caller/arguments, 6 RegExp property escapes, 3 private extensibility, 2 TypedArray slice and 9 staging/regression runs); the `full_after_fixes` full run confirmed the result with no regressions: **87 236 passed / 16 734 failed out of 103,970 (83.90%)**, ES5 bucket — **100.0% (15246/15246)**. Artifacts — `tmp/repro/full_after_fixes.*`, baseline — `tmp/repro/full_after_realm.*`, Set.difference regression run — `tmp/repro/fix_setdiff.json`.

## Overall table

| Engine | Passed / total | Pass % | Timeouts | Unsupported |
|---|---:|---:|---:|---:|
| CorvusJS | 87236 / 103970 | **83.90%** | 0 | 0 |
| Node.js 20.20.2 (V8 11.3) | 80727 / 103970 | **77.64%** | 0 | 0 |
| QuickJS 2021-03-27 | 77313 / 103970 | **74.36%** | 0 | 0 |
| Duktape | 34692 / 103970 | **33.37%** | 6 | 847 |
| MuJS | 27682 / 103970 | **26.62%** | 34 | 847 |
| BESEN (ES5.1, локальная сборка) | 28882 / 103970 | **27.78%** | 23 | 847 |

Already this table shows the headline: **CorvusJS takes first place by share of passed runs on the full corpus** — and that is with its module tests actually executed rather than marked `unsupported`, and with no file removed from the denominator. But do not jump to conclusions: below we break down where the percentages come from and what lies behind Node's and QuickJS's numbers.

## A journey through ECMAScript editions

| Engine | CorvusJS | Node.js 20.20.2 (V8 11.3) | QuickJS 2021-03-27 | Duktape | MuJS | BESEN (ES5.1, локальная сборка) |
|---|---:|---:|---:|---:|---:|---:|
| ES5 | 100.0% (15246/15246) | 97.4% (14846/15246) | 100.0% (15246/15246) | 98.5% (15022/15246) | 83.9% (12785/15246) | 90.6% (13817/15246) |
| ES2015 | 99.2% (21193/21365) | 96.6% (20638/21365) | 97.0% (20717/21365) | 22.5% (4807/21365) | 10.7% (2279/21365) | 10.9% (2319/21365) |
| ES2016 | 99.2% (235/237) | 83.5% (198/237) | 85.2% (202/237) | 35.0% (83/237) | 11.8% (28/237) | 11.8% (28/237) |
| ES2017 | 93.1% (1263/1357) | 90.3% (1225/1357) | 91.5% (1241/1357) | 21.7% (295/1357) | 21.7% (295/1357) | 21.7% (295/1357) |
| ES2018 | 99.9% (9584/9590) | 99.3% (9520/9590) | 95.3% (9144/9590) | 13.8% (1323/9590) | 13.1% (1261/9590) | 13.8% (1321/9590) |
| ES2019 | 100.0% (297/297) | 100.0% (297/297) | 100.0% (297/297) | 6.1% (18/297) | 12.1% (36/297) | 5.4% (16/297) |
| ES2020 | 98.8% (3662/3706) | 76.1% (2819/3706) | 80.3% (2976/3706) | 10.5% (390/3706) | 9.9% (368/3706) | 9.9% (368/3706) |
| ES2021 | 100.0% (918/918) | 97.6% (896/918) | 82.8% (760/918) | 25.7% (236/918) | 25.5% (234/918) | 24.2% (222/918) |
| ES2022 | 100.0% (10624/10624) | 99.3% (10547/10624) | 93.3% (9915/10624) | 16.5% (1752/10624) | 16.5% (1750/10624) | 16.5% (1750/10624) |
| ES2023 | 100.0% (533/533) | 94.4% (503/533) | 14.8% (79/533) | 8.6% (46/533) | 5.8% (31/533) | 5.3% (28/533) |
| ES2024 | 88.1% (1529/1735) | 42.9% (744/1735) | 9.2% (159/1735) | 6.5% (112/1735) | 6.0% (104/1735) | 6.0% (104/1735) |
| ES2025 | 99.8% (2852/2859) | 23.5% (671/2859) | 20.7% (593/2859) | 12.2% (349/2859) | 5.5% (157/2859) | 11.2% (321/2859) |
| ES2026+ | 15.2% (1835/12052) | 5.6% (676/12052) | 5.6% (670/12052) | 4.9% (591/12052) | 4.9% (591/12052) | 4.9% (591/12052) |
| intl402 | 18.4% (1262/6872) | 30.2% (2072/6872) | 0.7% (46/6872) | 0.5% (34/6872) | 0.2% (14/6872) | 0.3% (24/6872) |
| annexB | 100.0% (1353/1353) | 87.4% (1183/1353) | 91.0% (1231/1353) | 29.1% (394/1353) | 26.2% (355/1353) | 20.3% (274/1353) |
| staging | — | — | — | — | — | — |
| host/annexB | 95.2% (79/83) | 24.1% (20/83) | 24.1% (20/83) | 9.6% (8/83) | 9.6% (8/83) | 9.6% (8/83) |
| unknown | 97.5% (14771/15143) | 91.6% (13872/15143) | 92.6% (14017/15143) | 61.0% (9232/15143) | 48.8% (7386/15143) | 48.8% (7396/15143) |

### ES5.1 — a nearly perfect exam

On classic ES5.1 a quiet drama unfolds. **QuickJS — 100.00%**, **CorvusJS — 100.00%** (15246 of 15246): both finish without a single failure. CorvusJS's three previous failures (legacy `caller`/`arguments` in `Function/15.3.5.4_2-76gs.js` and `arguments-object/10.6-13-a-2/a-3`) were fixed on 2026-12-31, and the ES5.1 slice is 8087/8087 files (15269/15269 runs). **Duktape — 98.53%**, **Node.js — 97.38%**. Meanwhile **BESEN — 90.63%** and **MuJS — 83.86%**. That does not mean BESEN and MuJS do not know ES5.1: modern Test262 is not an ES5 museum. Many tests even inside the `ES5` bucket use later-edition syntax in the test body itself (arrows, `let`, template literals, newer object methods). BESEN pays for its own incomplete ES5 implementation: thousands of `TypeError: Put failed` remain even after we fixed the strict harness mode — those are the engine's own limits, not the harness's.

### ES2015–ES2025: even maturity

Across the long range from ES2015 to ES2025 the picture is expected. CorvusJS holds 99.2% on ES2015, 99.9% on ES2018, 98.8% on ES2020, 100% on ES2021–ES2023 and 99.8% on ES2025; after `TJSRealm`, cross-realm prototype/constructor checks including `Symbol.species` and `proto-from-ctor-realm` pass. It dips on ES2024 (88.1%), where RegExp `v`-flag and `Atomics.waitAsync` agent tests cluster. QuickJS shines on ES2015–ES2022 but falls off on ES2023–ES2024 (14.8% and 9.2% — the 2021 build simply does not know newer APIs). Node 20 is strong in older and middle editions but noticeably lower in ES2025 (23.5%) and ES2026+ (5.6%): V8 11.3 in Node 20 is a snapshot from before those features existed.

### ES2026+, Temporal, and intl402: where the giant numbers live

The largest source of divergence is **ES2026+**: here CorvusJS stands at 15.2%, Node at 5.6%, QuickJS at 5.6%. One reason: in 2026 Test262 is packed with **Temporal** tests — a huge date/time/calendar/time-zone API absent from Node 20, QuickJS 2021, and CorvusJS alike. In absolute terms, Temporal accounts for 13568 of CorvusJS's 16734 failed runs (81.0%).

A similar story with **intl402**: 18.4% for CorvusJS, 30.2% for Node, 0.7% for QuickJS. CorvusJS deliberately implements a practical `Intl` subset for six built-in locales (en-US, ru-RU, de-DE, fr-FR, tr-TR, be-BY) plus stub-compatible extensions; full CLDR is out of scope by a 2026-12-22 decision. Node has full ICU, but its older V8 and the comparative harness without `$262.agent`/`createRealm` trim some results; QuickJS from 2021 barely supports Intl. CorvusJS still has 1306 `intl402` failures — CLDR/API coverage and stub limits, not realm.

## Performance: not only pass/fail

> **Note (2026-12-31):** the timing tables below are historical measurements from the original six-engine comparison run (before `TJSRealm`); performance was not remeasured after `TJSRealm`, while coverage/pass percentages were updated by the full run `tmp/repro/full_after_fixes.*` (2027-01-01).

A separate story is time. Every run in `results.jsonl` stores `duration_ms` (a per-process measurement including process startup and harness load; rows that ended in `timeout` are excluded from speed stats because their duration is just the configured limit, not real work). This is not a pure-core microbenchmark, but it is a fair indicator of how expensive one Test262 run is for each engine.

### Classic ES5.1: short tests, clean speed

| Engine | ES5 runs | Mean, ms | Median, ms | p95, ms | Total, min |
|---|---:|---:|---:|---:|---:|
| CorvusJS | 15246 | 36.4 | 24 | 48 | 9.24 |
| Node.js 20.20.2 (V8 11.3) | 15246 | 61.4 | 59 | 78 | 15.60 |
| QuickJS 2021-03-27 | 15246 | 5.6 | 5 | 8 | 1.43 |
| Duktape | 15242 | 7.8 | 6 | 12 | 1.99 |
| MuJS | 15246 | 5.0 | 4 | 7 | 1.28 |
| BESEN (ES5.1, локальная сборка) | 15242 | 34.3 | 26 | 52 | 8.72 |

On ES5.1 CorvusJS shows a mean of 36.4 ms and a median of 24 ms — faster than Node.js's median (59 ms, dominated by ~60 ms process startup) and on par with BESEN (26 ms). Still, compact QuickJS (5 ms), Duktape (6 ms), and MuJS (4 ms) are several times faster on short tests — their startup and harness overhead is lighter. For a pure Free Pascal engine with no JIT, CorvusJS's ES5.1 result is respectable: 9.2 min total vs 15.6 min for Node.js.

### Whole corpus, timeouts excluded: the long tail decides

| Engine | Runs | Mean, ms | Median, ms | p95, ms | p99, ms | Max, ms | Total, min | Runs/s |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| CorvusJS | 103970 | 186.2 | 27 | 95 | 403 | 273401 | 322.6 | 5.4 |
| Node.js 20.20.2 (V8 11.3) | 103970 | 66.6 | 62 | 84 | 150 | 4903 | 115.3 | 15.0 |
| QuickJS 2021-03-27 | 103970 | 11.3 | 6 | 11 | 20 | 19606 | 19.6 | 88.6 |
| Duktape | 103099 | 15.0 | 7 | 13 | 22 | 47374 | 25.8 | 66.7 |
| MuJS | 103079 | 6.4 | 5 | 8 | 11 | 7685 | 11.0 | 155.7 |
| BESEN (ES5.1, локальная сборка) | 103100 | 31.4 | 25 | 51 | 64 | 36819 | 54.0 | 31.8 |

Here the main gap appears. CorvusJS's median (27 ms) is still better than Node.js (62 ms), but the mean grows to 186.2 ms, p99 to 403 ms, and total process time to 322.6 min (5.4 runs/s). QuickJS spends 19.6 min (88.6 runs/s), Duktape 25.8 min, MuJS 11.0 min, BESEN 54.0 min, Node.js 115.3 min. The reason is not a generally slow engine but specific heavy areas of CorvusJS:

| CorvusJS test directory | Total, min | Runs | Share of total time |
|---|---:|---:|---:|
| `test/built-ins/RegExp/property-escapes` | 173.1 | 1226 | 53.7% |
| `test/staging/sm/Date` | 59.1 | 56 | 18.3% |
| `test/built-ins/TypedArray/prototype` | 10.1 | 2806 | 3.1% |
| `test/language/statements/class` | 4.0 | 8830 | 1.2% |
| `test/language/expressions/class` | 3.6 | 8191 | 1.1% |
| `test/staging/sm/TypedArray` | 3.2 | 185 | 1.0% |
| `test/built-ins/Array/prototype` | 2.7 | 5591 | 0.9% |
| `test/built-ins/RegExp/CharacterClassEscapes` | 2.2 | 24 | 0.7% |

`test/built-ins/RegExp/property-escapes` alone eats 173.1 min — almost 54% of all CorvusJS runtime; another 59.1 min is DST stress tests in `staging/sm/Date`. Outside these two areas the engine is fast: classes/expressions, arrays, strings, and quickly failing Temporal files stay within tens of milliseconds, while the recovered `Ideographic`/`Script_-_Han` tests took tens to hundreds of seconds each after the timeout was raised.

### Fair comparison on a shared set: CorvusJS vs Node.js vs QuickJS

To remove the effect of different passes and test weights, compare the three strong engines on the same 75900 runs that all three passed:

| Engine | Runs | Mean, ms | Median, ms | p95, ms | Total, s |
|---|---:|---:|---:|---:|---:|
| CorvusJS | 75900 | 187.2 | 25 | 63 | 14209.3 |
| Node.js 20.20.2 (V8 11.3) | 75900 | 63.9 | 60 | 79 | 4846.3 |
| QuickJS 2021-03-27 | 75900 | 12.4 | 5 | 11 | 939.0 |

The shared set tells the same story: CorvusJS's median (25 ms) is lower than Node.js (60 ms), but the mean (187.2 ms vs 63.9 ms) and total time (14209 s vs 4846 s) are several times worse — again because of the RegExp/Unicode and DST long tail. QuickJS finishes the same set in 939 s with a 5 ms median — partly because it fails unsupported constructs fast: a parse error is cheaper than execution.

### Performance conclusions

- **Short tests:** CorvusJS is competitive — median 24–27 ms, and on ES5.1 its median beats Node.js; only the compact QuickJS/Duktape/MuJS interpreters are several times faster (5–7 ms).
- **Long tail:** CorvusJS's total time is dominated by Unicode `RegExp` (generated classes over hundreds of thousands of code points) and `staging/sm/Date` DST stress tests. This is not general interpreter slowness but specific algorithms with quadratic/linear scans worth optimizing (interval trees for RegExp classes, cached DST offsets).
- **Node.js** pays a fixed ~60 ms process startup per test, making its median slower than CorvusJS on short ES5 tests even though V8 itself is fast.
- **QuickJS/Duktape/MuJS** are fast on short tests and partly on long ones, but their totals should not be read as pure execution speed: a large share of their runs are cheap early exits on parse errors or missing APIs.
- **Residual timeouts** (Duktape 6, MuJS 34, BESEN 23) are not random: they are concrete engine bugs/limits on huge array lengths (2^32/2^53, `"-Infinity"`), a BESEN `parseInt` bug for radix 11/12, and heavy stress loops; they are documented below and in the aggregate report.

### Residual timeouts and crashes

Even after re-running with larger timeouts, some tests still did not complete normally; we neither hide nor remove them from the denominator:

- **QuickJS 2021-03-27**: timeouts — 0, crashes — 1.
- **Duktape**: timeouts — 6, crashes — 0.
- **MuJS**: timeouts — 34, crashes — 0.
- **BESEN (ES5.1, локальная сборка)**: timeouts — 23, crashes — 29.

The causes of residual timeouts were confirmed by minimal harness-free probes (so they are not a harness artifact):

- **Duktape** (6): `Array.prototype.unshift`/`reduceRight` on array-like objects with lengths 2^53-1 and MAX_SAFE_INTEGER — the engine runs an effectively unbounded index scan; `Array.prototype.unshift.call({length: 2**53-1})` hangs without the harness.
- **MuJS** (34): `Array.prototype.lastIndexOf/map/reduceRight/reverse/slice/splice` on array-like objects with `length: -Infinity`, negative values, or 2^32 — a `ToLength`/`ArrayCreate` bug leads to a huge loop; the same calls hang without the harness.
- **BESEN** (23): a `parseInt` bug for radix 11/12 on long strings (`parseInt("3456789a", 11)` hangs without the harness), sparse arrays with indices 2^32-2/2^32-1 and `length` truncation, plus heavy stress loops in `decodeURI`/`decodeURIComponent`/`JSON.parse`/`String` mapping.
- **QuickJS**: 1 crash (`staging/sm/Proxy/proxy-no-receiver-overwrite.js`: assertion `list_empty(&rt->gc_obj_list)` in `JS_FreeRuntime`). **BESEN**: 29 SIGSEGVs on TCO tests and `replace-math`.

For external engines (Duktape, MuJS, BESEN) these are their own bugs/performance limits; we do not patch third-party engines, we document the outcome as `timeout`/`crash` with a cause. CorvusJS completed both `Unified_Ideograph.js` runs in ~128 s with `failed/assertion` (a Unicode property-set mismatch, not a timeout or crash).

## Dissecting CorvusJS

The key question for any engine is: **what exactly did it fail, and was it claimed among its features?** For CorvusJS we sorted all its failures into mutually exclusive buckets using Test262 YAML `features`, test sources, and paths:

| Layer | Runs | Share of failures |
|---|---:|---:|
| Temporal (out of scope, Stage D) | 13568 | 81.0% |
| Intl402 / full CLDR (out of scope since 2026-12-22) | 1306 | 7.8% |
| Other unimplemented proposals (Promise.allKeyed, new Iterator methods, import defer/source, ShadowRealm, immutable ArrayBuffer, JSON.rawJSON, error-stack-accessor, decorators, Atomics.pause, etc.) | 1495 | 8.9% |
| Host limitations in Test262 (`$262.agent`, `AbstractModuleSource`, main-thread `Atomics.wait`; `$262.createRealm` is now implemented) | 232 | 1.4% |
| RegExp Unicode property escapes / `v`-flag / UCD version | 100 | 0.6% |
| Remaining claimed/core layer (Annex B, global declarations, TypedArray/DataView edges, staging/performance, etc.) | 33 | 0.3% |
| **Total** | **16734** | **100%** |

In other words, **only about 133 runs out of 103,970 remain in the claimed/in-scope layer** — and that includes the RegExp UCD version gap and a few legacy debts. That is under 0.15% of the corpus. For an engine written in pure Free Pascal, without external libraries, that is a result worth stating explicitly. The full run after `TJSRealm` and the 2026-12-31/2027-01-01 fixes produced **87,236 passed / 16,734 failed out of 103,970 (83.90%)**, 0 timeout, 0 crash; ES5 bucket — 100.0% (15246/15246); relative to the previous `full_after_realm` baseline (87,213 / 16,757) 23 runs were fixed with no regressions (including 509 cross-realm after `TJSRealm` and 292 RegExp UCD/`v` on 103,722 runs common with rep54, 870 fixed).

One instructive story about our own measurement: in the first version of the comparison runner we used a minimal custom `$262` preamble and forgot to define `$262.IsHTMLDDA`, even though the engine itself (`JScript.lpr` → `__corvus_test262_ishtmldda__`) and its official harness `tests/test262/harness/262.js` implement it. As a result, all `emulates-undefined` tests failed with `TypeError: value is not a function` or “wrong” `===`/`??` — and we could have written that CorvusJS poorly implements `[[IsHTMLDDA]]`. After switching to the project's own harness, all 54 runs passed: `[[IsHTMLDDA]]` is a proper object flag (`jofIsHTMLDDA`), and strict comparisons, `??`, and `Object.is` behave per spec. **Moral: before measuring someone else's engine, make sure your measuring instrument is not lying.**

As for the real debts in the claimed layer, there are few and they are concrete: RegExp Unicode property escapes / `v`-flag / UCD and emoji string properties (100 runs); `GlobalDeclarationInstantiation` subtleties when `var`/`let`/`function` mix in global code and direct `eval`; a few `TypedArray`/`DataView`/`ArrayBuffer` edges, slow DST loops in `staging/sm/Date` and vendor-specific `staging` tests (33 core-layer runs). Legacy `RegExp` statics are now accessor properties with per-realm state and receiver validation; multi-realm `TJSRealm` and `$262.createRealm` are implemented (2026-12-31), and cross-realm checks pass. Details, artifacts and the current plan live in `tmp/repro/full_after_fixes.*`, `tmp/repro/full_after_realm.*`, `plan/TJSRealm.md`, and `docs/ARCHITECTURE.md` §25.

## A study of BESEN: how a REPL ate 103,970 tests

The first BESEN run produced exactly zero passes out of 103,970 — every run marked `unsupported`. The temptation was strong: write “BESEN does not support Test262”. That would have been a lie. `BESENShell` is an interactive shell: an absolute file path starting with `/` is parsed as a command-line option, `FileName` stays empty, and the shell drops into an endless REPL printing `>undefined`. There is no `quit()` in the language (there is `exit()`), and on a JS exception the shell prints the error and returns exit code 0, so automated pass/fail detection is impossible.

We wrote a separate host runner `tmp/engines/besen/BESENTest262Runner.pas` against the BESEN Pascal API: it executes harness and test separately, prints `Name: message` for `EBESENThrowException` (taking `name`/`message` from `E.Value`), and returns honest exit codes. Only then did BESEN reveal its real result — and the first runs exposed another trap: gluing harness and a strict test into one file turned the whole harness strict and produced thousands of `TypeError: Put failed` that do not really exist. After separating harness and test, BESEN reached 90.63% on ES5.1, with an overall result of 28882 / 103970 (27.78%).

## What it all means

**1. CorvusJS is far more serious than “a teaching engine in Pascal”.** For an implementation with no external dependencies, its own bytecode, stack VM, and precise GC, to reach 100% on ES5.1, 99.2% on ES2015, 100% on ES2021–ES2023 and 99.8% on ES2025 — and 87,236 of 103,970 full-corpus runs (83.90%) — is a level few embeddable engines in 2026 can show. Its weaknesses are concentrated in three understandable places: (1) the huge out-of-plan Temporal (81% of failures) and full-CLDR clusters; (2) `ShadowRealm`, `error-stack-accessor` and other unclaimed proposals remain out of subset; (3) concrete debts in claimed features (RegExp UCD/`v`/emoji string properties, global declarations, a few edges of newer APIs). Multi-realm (`TJSRealm`/`$262.createRealm`) was implemented on 2026-12-31 and is no longer a weakness; on 103,722 runs common with the previous baseline there are 0 regressions and 870 fixed.

**2. Node.js 20 is not the universal winner on current Test262.** Its 77.64% is a 2023 snapshot: full ICU does not compensate for missing ES2025/ES2026 features and older APIs, and the comparative harness without `$262.agent`/`createRealm` trims host-dependent tests further. Even on ES5.1, V8 is not perfect (97.38%): some legacy tests probe corners that V8 considers history. CorvusJS now has a real `$262.createRealm` through `TJSRealm`, so the cross-realm cluster is no longer a source of failures there.

**3. QuickJS 2021 is a density champion for its slice and hostage to its age.** 100.00% ES5.1, strong ES2015–ES2022, but ES2023–ES2024 at 14.8% and 9.2%, and intl402 at 0.67%: it honestly does not know what appeared after its release. A 2026 QuickJS-ng build would look different — but we measured what is installed.

**4. Duktape, MuJS, and BESEN are the historical ES5 guard.** Their percentages on modern Test262 (33%, 27%, 28%) should not be read as “ES5 quality”: own limitations, modern harness host requirements, no modules, and bugs like MuJS hangs on `length: -Infinity` all contribute. They are fine for their embedding niches, not for an ES2026 race.

**5. Full Test262 in 2026 is about the host, not only the language.** Huge parts of the corpus (`$262.agent`, `ShadowRealm`, module fixtures, main-thread `Atomics.wait`) test the engine–host contract rather than syntax; CorvusJS now implements `$262.createRealm` through `TJSRealm` (2026-12-31). That is why honest classification is a separate layer of work: without it, a raw percentage becomes a meaningless number.

## Where the artifacts live

- All six-engine comparison runs: `tmp/test262_compare/full_run_20260505/<engine>/<engine>/` (`results.jsonl`, `failures.csv`, `summary.json`, `run.log`, `engine.json`).
- Comparison summary: `tmp/test262_compare/full_run_20260505/aggregate_summary_final.json` and `aggregate_summary_final.md`.
- Current full CorvusJS run after `TJSRealm` and the targeted fixes: `tmp/repro/full_after_fixes.{json,jsonl,excluded.csv,failures.csv,log}` (87,236 passed / 16,734 failed / 103,970 runs, timeout 0, crash 0, parse-error 553, 295 fixtures; ES5 — 15246/15246). Previous baseline: `tmp/repro/full_after_realm.*` (87,213 / 16,757, 83.88%).
- `TJSRealm` plan and summary: `plan/TJSRealm.md`, `docs/ARCHITECTURE.md` §25.
- Russian opinion piece: `docs/CORVUSJS_ASSESSMENT.md`.
- Reproduce full Test262: `python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 --jobs 8 --timeout 300 --include-all --out tmp/repro/full_after_fixes.json --results-out tmp/repro/full_after_fixes.jsonl --excluded-out tmp/repro/full_after_fixes.excluded.csv --failures-out tmp/repro/full_after_fixes.failures.csv --log-out tmp/repro/full_after_fixes.log`.
- Reproduce six-engine comparison: `python3 scripts/run_test262_compare.py --engines corvus,node-v20,qjs,duktape,mujs,besen --timeout 10 --retry-mult 4 --workers 8 --out-dir <dir>`.

*The author is an engineer, not a fan; every number came from real execution and is preserved in the artifacts.*
