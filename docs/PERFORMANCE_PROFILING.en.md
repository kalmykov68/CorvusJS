> English translation of the Russian original: [PERFORMANCE_PROFILING.md](PERFORMANCE_PROFILING.md).

# Performance Profiling

A working log of the performance investigation. It exists so that work can
continue after context compaction without losing data already obtained.

Status: **stage complete**. Candidates 0–4, `TJSValueStack`, fast
decoding, dense Array, superinstructions, frame slots, fused slot opcodes
and the memory limit have been implemented; new major optimizations are made
only based on a real profile of an FPC application.

## Goal

Find the real hotspots of CorvusJS and assess how suitable the engine is for
a real program, rather than obtain exact absolute microbenchmark numbers.
The practical reference point is the application-level scenario (`bench/app_bench.js`)
and the gap to BESEN; exact absolute values of micro-measurements are not the
goal and must not block the stage.

## Environment

- Linux Mint 22.1, x86_64.
- `perf 6.8.12`, `kernel.perf_event_paranoid=1` (enabled manually for the session).
- `valgrind 3.22.0`, `callgrind` and `callgrind_annotate` are available.
- `gprof` is available as a fallback; FPC supports `-pg`.
- `JScript` is built via `./compile.sh`: `-O1 -gw3 -gl`, with debug info and
  `.symtab`; the symbols are sufficient for `perf report`/`perf annotate`.
- For the call graph a separate binary had to be built:
  `tmp/profile/bin/JScript-fp` with `-O1 -OoSTACKFRAME -gw3 -gl`.
  Without `-OoSTACKFRAME`, FPC at `-O1` does not preserve the frame pointer, and `perf`
  with dwarf/fp sees on average 1.2 frames per sample; with it — 7.4 frames.
  The `-pg` binary (`JScript-profile`) was built separately for gprof and was not
  used in perf, so as not to distort `mcount`.
- Artifacts: `tmp/profile/`. After consolidation the old `.data`/`.out` files and
  intermediate annotations were deleted; the final summaries were kept:
  `perf_stat_slotfuse_final.txt`, `perf_stat_memlimit.txt`,
  `bench_slotfuse_final_5.md`, `bench_memlimit.md`, `app_bench_*.md`,
  `test262_*.json`, the `prof2_*`/`cg2_*` scripts and the `JScript-fp`/
  `JScript-opprof` binaries. Historical artifact names in the log may no
  longer be present on disk.

## Commands

```sh
perf stat -e task-clock,cycles,instructions,branches,branch-misses,\
cache-references,cache-misses -o tmp/profile/perf_stat_full.txt -- \
  ./JScript bench/bench.js

perf record -F 999 -g --call-graph dwarf,8192 \
  -o tmp/profile/perf.data -- ./JScript bench/bench.js

perf report -i tmp/profile/perf.data --stdio --no-children \
  --percent-limit 0.2 --sort dso,symbol \
  > tmp/profile/perf_report_symbols.txt

perf report -i tmp/profile/perf.data --stdio -g caller \
  --percent-limit 0.2 > tmp/profile/perf_report_callgraph.txt

# call graph with frame pointer:
perf record -F 999 -g --call-graph fp -o tmp/profile/perf_fp.data -- \
  ./tmp/profile/bin/JScript-fp bench/bench.js
perf report -i tmp/profile/perf_fp.data --stdio -g caller \
  --percent-limit 0.2 > tmp/profile/perf_fp_callgraph.txt
```

For exact instruction counters:

```sh
valgrind --tool=callgrind --collect-jumps=yes \
  --callgrind-out-file=tmp/profile/callgrind.out \
  ./JScript bench/bench.js
callgrind_annotate --inclusive=yes tmp/profile/callgrind.out
```

## Category Measurement Methodology

The first `tmp/profile/prof_<cat>.js` files contained the shared setup
`propertyObject`/`propertyArray` for all categories. Because of this, the profiles
for `loop`/`call`/`bindings`/`regexp` included someone else's property code, and the
`PropertyKey` numbers were inflated. This data is kept only as history and is not
used for conclusions.

The final measurements were taken on corrected scripts:

- `tmp/profile/prof2_<cat>.js` — only the code of its own category,
  `DURATION_MS=1500`, the profiling `tmp/profile/bin/JScript-fp`;
- `tmp/profile/cg2_<cat>.js` — only the code of its own category,
  `DURATION_MS=200`, the regular `./JScript`, one run under callgrind.

## Opcode Profiler (`JS_OP_PROFILE`)

A separate profiling build was added for selecting superinstructions; the regular
`./compile.sh` does not contain the counters.

```sh
fpc JScript.lpr -MObjFPC -Scghi -Cg -O1 -OoSTACKFRAME -gw3 -gl \
  -dJS_OP_PROFILE -Fi./src -Fu./src \
  -FU./tmp/profile/lib-opprof -FE./tmp/profile/bin \
  -o./tmp/profile/bin/JScript-opprof

./tmp/profile/bin/JScript-opprof tmp/profile/cg2_loop.js \
  >/dev/null 2>tmp/profile/opprof_loop.txt
python3 bench/op_profile_report.py tmp/profile/opprof_loop.txt --top 30
```

The profiler counts opcodes and pairs only for fallthrough transitions within a single
frame; jumps/calls/exceptions do not create false pairs. Counters are per-VM,
there is no global state.

Initial data:

- `load_name + load_name` — up to 17% of pairs in `call`/`loop`;
- `load_name + load_const` — 5–9%;
- `load_const + bit_and` — 8–9% in `property`/`array`;
- `store_name + pop`, `store_name + set_completion` — 3–10%;
- update cycle `load_name + pos + dup + inc + store_name`;
- comparison `lt + jump_if_false`.

Artifacts: `tmp/profile/opprof_<cat>.txt`, the analyzer
`bench/op_profile_report.py`.

### S/M batch profile (2026-12-23)

`JScript-opprof` on `bench/bench_sm.js` (95,355,598 instructions):
`load_slot` 13.47%, `lt` 7.80%, `get_prop` 7.40%, `bit_or_const` 6.97%,
`jump` 6.74%, `add` 6.58%, `pop` 5.68%, `post_inc_slot` 5.67%.
Top fallthrough pairs: `load_slot2 + lt` 7.01%, `pop + jump` 7.00%,
`post_inc_slot + pop` 7.00%, `load_slot + load_const` 6.28%,
`get_prop + add` 6.26%. Conclusion: slots, compare/jumps, and property lookup
remain the main hot path; inherited IC/shape epoch and compare+jump fusion
removed part of the pairs, while GC/allocator, shape transitions, and remaining
string/dynamic paths are the next targets.

### OrderBook ES5 profile (2026-12-23, after P1–P4)

`JScript-opprof` on `bench/orderbook_bench_es5.js` (47,492,184 instructions;
52,955,762 before the optimizations): `load_slot` 16.06%, `get_this_prop`
8.18%, `load_const` 6.58%, `lt` 5.37%, `jump` 5.09%, `get_prop` 5.05%,
`pop` 4.49%, `get_prop_dyn` 4.07%, `store_slot_pop` 3.71%,
`reset_completion` 3.58%, `post_inc_slot` 3.47%, `get_slot_prop` 2.17%.
Top fallthrough pairs: `get_this_prop + load_slot` 4.75%,
`load_slot + get_prop_dyn` 4.72%, `pop + jump` 3.94%,
`post_inc_slot + pop` 3.94%, `load_slot + get_this_prop` 3.26%,
`get_prop + lt` 3.26%, `get_this_prop + get_prop` 3.26%,
`get_prop_dyn + load_slot` 3.22%. Conclusion: the superinstructions removed
`load_this + get_prop` from the top and cut total instructions by about 10%;
remaining targets are slots, dynamic property lookup, compare/jumps, and
GC/allocator.

## Baseline Benchmark

`perf stat` on the full `bench/bench.js`, one run:

| Metric | Value |
|---|---:|
| task-clock | 4.94 s |
| cycles | 14 891 597 408 |
| instructions | 23 358 221 635 |
| IPC | 1.57 |
| branches | 5 147 550 180 |
| branch-misses | 22 076 185 (0.43%) |
| cache-references | 285 564 448 |
| cache-misses | 127 128 514 (44.52%) |

Conclusion: the high share of cache-misses and low IPC; the profile must be examined not
only at the VM level, but also at the level of the allocator/data structures.

## General perf Profile

`perf record`: 5041 samples, event `cycles:P`, approx. 15.04B cycles.

Top self-time from `perf_report_symbols.txt`:

| Overhead | Symbol |
|---:|---|
| 10.34% | `SYSTEM_$$_SYSGETMEM_FIXED$QWORD$$POINTER` |
| 5.59% | `SYSTEM$_$TOBJECT_$__$$_FREE` |
| 4.05% | `SYSTEM_$$_SYSFREEMEM$POINTER$$QWORD` |
| 3.89% | `CLASSES$_$TFPLIST_$__$$_GET$LONGINT$$POINTER` |
| 3.70% | `SYSTEM_$$_SYSFREEMEM_FIXED$...` |
| 2.91% | `JSVM$_$TJSVM_$__$$_RUNFRAME$crc851616E9` |
| 2.56% | `CLASSES$_$TLIST_$__$$_GETCOUNT$$LONGINT` |
| 2.49% | `CLASSES$_$TLIST_$__$$_CLEAR` |
| 2.38% | `CLASSES$_$TFPLIST_$__$$_CHECKINDEX$LONGINT` |
| 2.10% | `JSOPCODE$_$TJSCHUNK_$__$$_READOP$LONGINT$$TJSOPCODE` |
| 2.02% | `SYSTEM$_$TOBJECT_$__$$_CLEANUPINSTANCE` |
| 1.98% | `fpc_pushexceptaddr` |
| 1.98% | `fpc_unicodestr_decr_ref` |
| 1.84% | `SYSTEM$_$TOBJECT_$__$$_CREATE$$TOBJECT` |
| 1.73% | `CLASSES$_$TFPLIST_$__$$_DELETE$LONGINT` |
| 1.66% | `fpc_popaddrstack` |
| 1.51% | `SYSTEM$_$TOBJECT_$__$$_NEWINSTANCE$$TOBJECT` |
| 1.43% | `CLASSES$_$TFPLIST_$__$$_ADD$POINTER$$LONGINT` |
| 1.33% | `JSOPCODE$_$TJSCHUNK_$__$$_LINEINDEXFORPC$LONGINT$$LONGINT` |
| 1.29% | `JSCORE$_$TJSHEAP_$__$$_SWEEP$$INT64` |
| 1.26% | `CLASSES$_$TLIST_$__$$_GET$LONGINT$$POINTER` |
| 1.22% | `fpc_setjmp` |
| 1.17% | `fpc_copy` |
| 1.17% | `SYSTEM_$$_FILLCHAR$formal$INT64$BYTE` |
| 1.09% | `SYSTEM_$$_SYSGETMEM$QWORD$$POINTER` |

In total, the allocator, `TObject.Create/Free/CleanupInstance`, `TList`/`TFPLIST`
and string refcount account for noticeably more than half of the samples. `RunFrame` in
the flat profile looks small because most of its work is calls to
these functions.

## Clean Category Profiles

`BENCH` — ops/s of the profiling `JScript-fp` (not the baseline of the regular binary).
`Ir` — the callgrind instruction count. The remaining columns are the inclusive share of Ir;
`SEH` — the sum of `fpc_pushexceptaddr`, `fpc_popaddrstack` and `fpc_setjmp`.

| Category | BENCH ops/s | Ir | `TJSNameReference` | `MakeArguments` | `PropertyKey` | SEH |
|---|---:|---:|---:|---:|---:|---:|
| loop | 78 978.7 | 323 217 108 | 36.99% | 0.04% | 0.00% | 11.47% |
| call | 27 624.8 | 704 041 152 | 16.87% | 27.49% | 0.00% | 10.69% |
| bindings | 13 729.2 | 228 014 992 | 6.58% | 8.20% | 0.00% | 11.48% |
| property | 49 333.3 | 405 818 631 | 22.35% | 0.03% | 22.21% | 9.13% |
| array | 43 115.8 | 428 210 319 | 20.96% | 0.03% | 29.97% | 8.52% |
| regexp | 27 143.8 | 124 042 705 | 12.12% | 0.11% | 0.00% | 9.80% |

The BENCH values are not directly comparable with the regular `bench/bench.js`: a different
binary (`-OoSTACKFRAME`), a different duration and only one category.
They are needed for attributing instructions, not for final numbers.

## Initial Category Picture (before optimizations)

- **loop**: the main hotspot is `TJSNameReference.Create` (36.99%). It is
  created in `CompileAssignment`/`CompileUpdate` for every identifier via
  `opResolveRefName`, although for local names in a function without `with`/direct
  `eval` the reference need not be materialized. This also explains the allocator,
  `TObject.Create/Free`, `CleanupInstance` and `TList.Add` in the flat profile.
- **array**: `PropertyKey` — 29.97% of instructions: a numeric array index is
  converted to a `UnicodeString` (`ToString` → `TryStrToFloat`/
  `FloatToStrF`/`ValReal`), then a string property map follows.
  `TJSNameReference` adds another 20.96%.
- **property**: `PropertyKey` — 22.21%, but this is mostly not the string
  lookup of `propertyObject`, but `propertyKeys[i & 63]` for the numeric index;
  `TJSNameReference` — 22.35%.
- **call**: `MakeArguments` — 27.49%: `TJSArguments` is created on every
  non-arrow call, even if `arguments` is not used.
  `TJSNameReference` — 16.87%.
- **bindings**: after optimizing `NameId`/sorted-index, the share of
  `TJSNameReference` is lower (6.58%), but `MakeArguments` is still 8.20%;
  the rest is environment creation and binding lookup.
- **regexp**: dominated by backtracking and allocation of strings/values;
  `TJSNameReference` — 12.12%, `MakeArguments` has almost no effect.
- **SEH**: the per-instruction `try` in `RunFrame` gives 8.52–11.48% Ir in all
  categories, including regexp; this is a separate major candidate.

## Working Conclusions

- `TJSNameReference`, expensive numeric `PropertyKey`, unnecessary `TJSArguments`,
  per-instruction `DebugActive/SEH`, unnecessary `TList` operations of the VM stack, dense
  Array, frame slots and part of dispatch have been eliminated.
- In the remaining profile, the dominant items are `RunFrame`, allocator/GC, shape/property
  lookup and backtracking RegExp; TList/decoding are already noticeably cheaper.
- SEH, TList push/pop, line lookup and decoding were optimized earlier.
- Fused compare/jump was tested but not kept: unstable/worse app result.
- The stage of major optimizations is complete; further work is only based on a real
  profile of the embedding scenario.

## Optimization Candidates

| Priority | Change | Expected effect | Risk |
|---|---|---|---|
| 0 (done) | Direct `opLoadName`/`opStoreName` for identifier-assignment/update, if the function has no `with`/direct `eval`; otherwise the current `opResolveRefName` | loop/array/property/bindings/call; removes `TJSNameReference` | medium: LHS/RHS order, global/with/eval, TDZ |
| 1 (done) | Canonical array index in `TJSValue.PropertyKey` formatted via `IntToStr`, bypassing the common `JSNumberToString`; other numbers — the old path | array/property −15…35% | low: only numbers 0…2^32−2 with a zero fractional part |
| 2 (done) | Do not create `arguments` if the function does not use it: `NeedsArguments` is set during compilation of identifier/pattern/delete, arrows inherit the owner, direct eval/with force the flag | call −20% and more, bindings | medium: mapped params, arrows, direct eval, `arguments` as a parameter |
| 3 (done) | Inline `DebugActive` and a single frame-level `try` instead of per-instruction SEH | all categories +5…10% | medium/high: throw handling, finally, debug hooks |
| 4 (done) | Direct `TList.List^`, inline `Push`/`Pop`/`Peek`/`TJSValueList`, `IndexLowerBound` and a separate `TJSValueStack` with an explicit `FUsed`; `Add`/`Delete` for the VM stack are no longer used | loop/call +10…20% | low/medium: TList buffer, observers not involved |
| 5 (tested, rejected) | Cache/slots for local bindings; direct-mapped `NameId -> TJSBinding` worsened `bindings` and was rolled back | bindings −? | high: with/eval/hoisting/closure |
| 6 (done) | Direct `PPointerList` in line lookup and inline reading of the opcode/operand in `RunFrame` | all categories +5…15% | low: only immutable bytecode |
| 7 (done) | Dense storage of Array elements + fallback to the property map | `array` +24%, `property` +15% | high: ES5 length/holes/descriptors |

The table above is the historical order of implementation. In fact, dense Array,
superinstructions, frame slots, fused slot opcodes and MemoryLimit were also implemented;
new major items are added only based on a real profile.

## Candidate 0 Result

Implemented: `TJSFunctionProto.HasDynamicScope`; an AST pre-scan finds
`with` and direct `eval` in the current function without descending into the bodies of nested functions.
Without dynamic scope, identifier-assignment/update is compiled via
`opLoadName`/`opStoreName`, otherwise `opResolveRefName` +
`opPutRefName`/`opPutRefKeepOld` is retained. A regression test
`tests/cases/direct_store.js` was added.

Benchmark `bench/run_compare.py --runs 3`, median ops/s; raw output —
`tmp/profile/bench_after_direct_store.md`:

| Category | Before | After | Speedup |
|---|---:|---:|---:|
| loop | 78 769 | 262 762 | 3.34× |
| call | 30 913 | 46 196 | 1.49× |
| bindings | 11 861 | 15 004 | 1.27× |
| property | 40 689 | 90 353 | 2.22× |
| array | 36 571 | 73 728 | 2.02× |
| regexp | 22 756 | 33 606 | 1.48× |

Repeated callgrind (`cg2_*`, 200 ms): `TJSNameReference` is absent in
all six profiles. Remaining inclusive shares: `PropertyKey` — 47.44% in
`array` and 36.58% in `property`; `MakeArguments` — 39.23% in `call` and 9.30% in
`bindings`; SEH — 12.70% in `loop`, 10.65% in `call`, 11.57% in `bindings`,
8.06% in `property`, 7.21% in `array`, 9.55% in `regexp`. Absolute Ir over
a fixed 200 ms are not compared directly: the number of iterations changed.

Checks: `./compile.sh`, `./tests/run_tests.sh`, Test262
8087/8087 files and 15269/15269 runs.

## Repeated perf after Candidate 0

`tmp/profile/bin/JScript-fp` was rebuilt with `-OoSTACKFRAME`; the full
`bench/bench.js` and the category `prof2_*` were captured in `perf3_*`. Kernel symbols
are unavailable (`kptr_restrict`), but CorvusJS user symbols are resolved.

`perf stat` on the full benchmark, one run:

| Metric | Before | After Candidate 0 | Final |
|---|---:|---:|---:|
| task-clock | 4.94 s | 4.66 s | 4.57 s |
| cycles | 14.89 B | 14.05 B | 13.65 B |
| instructions | 23.36 B | 24.19 B | 24.12 B |
| IPC | 1.57 | 1.72 | 1.77 |
| cache-references | 285.56 M | 173.62 M | 240.74 M |
| cache-misses | 127.13 M (44.52%) | 55.94 M (32.22%) | 27.69 M (11.50%) |

`instructions` cannot be compared directly: the benchmark ends by time,
so faster code manages to execute more iterations. What is meaningful is
the IPC growth (1.57→1.77) and the drop in cache-misses (127.1M→27.69M,
44.52%→11.50%): the optimizations removed `TJSNameReference`, expensive numeric
`PropertyKey`, unnecessary `arguments`, part of SEH, the overhead of `TList`,
string access to Array elements, part of the dispatch-es via fused opcodes and
the creation of local env/bindings.

Category perf, inclusive share of cycles:

| Category | `RunFrame` | `MakeArguments` | `PropertyKey` | `Debug*` | `SYSGETMEM_FIXED` |
|---|---:|---:|---:|---:|---:|
| loop | 21.74% | — | — | 5.89% | — |
| call | 6.58% | 33.76% | — | 1.01% | 13.31% |
| bindings | 18.41% | 8.45% | — | 3.78% | 4.75% |
| property | 15.30% | — | 31.71% | 4.11% | 0.57% |
| array | 11.20% | — | 47.93% | 2.41% | 1.56% |
| regexp | 4.83% | — | — | 1.70% | 7.56% |

`Debug*` — the sum of `DebugActive` and `DebugCheckInstruction`. `TJSNameReference`
does not appear in any profile. The main remaining targets: `PropertyKey`
(47.93% in `array`, 31.71% in `property`), `MakeArguments` (33.76% in `call`),
`RunFrame`/SEH/`Debug*` and the cost of `TList`/`TFPLIST` in `loop`/`bindings`.

Artifacts: `tmp/profile/perf_stat_after_direct.txt`,
`tmp/profile/perf_stat_final.txt`, `tmp/profile/perf3_full_*`,
`tmp/profile/perf3_<cat>_*`, `tmp/profile/callgrind3_*`,
`tmp/profile/cg3_*`.

## Candidate 1 Result

`TJSValue.PropertyKey` for a number that is a canonical array index
(an integer `0…2^32−2`, including `-0`) forms the decimal string via
`IntToStr` without calling the common `JSNumberToString`. For fractional, negative,
`NaN`/`Infinity` numbers and numbers outside the range, the old path is kept. Added
`tests/cases/numeric_keys.js`: `-0`, `1.0`, `1.5`, `-1`, `4294967295`,
`NaN`, `Infinity`, an accessor on an index.

CorvusJS-only benchmark, median ops/s; raw output —
`tmp/profile/bench_after_numeric_key.md`:

| Category | After Candidate 0 | After Candidate 1 | Gain |
|---|---:|---:|---:|
| property | 90 353 | 126 517 | 1.40× |
| array | 73 728 | 139 109 | 1.89× |
| loop | 262 762 | 268 849 | 1.02× |
| call | 46 196 | 46 023 | 1.00× |
| bindings | 15 004 | 14 895 | 0.99× |
| regexp | 33 606 | 33 606 | 1.00× |

From the initial baseline: `array` 3.80×, `property` 3.11×, `loop` 3.41×.
Repeated callgrind: `PropertyKey` dropped from 47.44% to 5.85% in `array` and from
36.58% to 5.66% in `property` (inclusive Ir). Perf cycles: `PropertyKey` —
0.26% in `array` and 1.22% in `property`. After the optimization, in `array`/`property`
the dominant items are `RunFrame` (18.96%/22.05%), `TList`/`TFPLIST`,
`ReadOp`/`LineIndexForPC`, `Debug*` and SEH.

Checks: `./tests/run_tests.sh`, Test262 8087/8087 files and 15269/15269
runs. Artifacts: `tmp/profile/callgrind4_*`, `cg4_*`,
`perf4_*`, `bench_after_numeric_key.md`.

## Candidate 2 Result

`TJSFunctionProto.NeedsArguments` is set during compilation of any
reference to the identifier `arguments` (including `typeof`, assignment/update,
destructuring, `delete`, `for-in`); arrow functions inherit the owner of the outer
non-arrow function, direct `eval`/`with` force the flag. The VM creates
`TJSArguments` only when `NeedsArguments`; when the debugger is active, the object is
always created so that `DebugLocalValue`/`DebugEvaluate` see `arguments`
in the frame. If a parameter is named `arguments`, the object is not created. Added
`tests/cases/lazy_arguments.js`: direct eval, arrow capture, nested function,
eval in an arrow, assignment, parameter `arguments`, with and `typeof`.

CorvusJS-only benchmark, median ops/s; raw output —
`tmp/profile/bench_after_lazy_arguments.md`:

| Category | After Candidate 1 | After Candidate 2 | Gain |
|---|---:|---:|---:|
| call | 46 023 | 167 494 | 3.64× |
| bindings | 14 895 | 20 480 | 1.38× |
| loop | 268 849 | 273 067 | 1.02× |
| property | 126 517 | 128 502 | 1.02× |
| array | 139 109 | 139 636 | 1.00× |
| regexp | 33 606 | 35 860 | 1.07× |

From the initial baseline: `call` 5.42×, `bindings` 1.73×, `loop` 3.47×,
`property` 3.16×, `array` 3.82×, `regexp` 1.58×. Callgrind: `MakeArguments`
disappeared from the `call`/`bindings` profiles; inclusive Ir `call` 492.9M→172.1M,
`bindings` 201.4M→166.7M (absolute Ir over a fixed time cannot be compared,
but the disappearance of the function is unambiguous). In perf for `call`/`bindings`
the dominant items are now `RunFrame` (23.75%/22.19%), SEH, `Debug*` (about 4.5%),
`TList`/`TFPLIST`, `LineIndexForPC`/`ReadOp`.

Checks: `./tests/run_tests.sh`, Test262 8087/8087 files and 15269/15269
runs. Artifacts: `tmp/profile/callgrind5_*`, `cg5_*`, `perf5_*`,
`bench_after_lazy_arguments.md`.

## Candidate 3: inline DebugActive

`RunFrame` no longer calls `DebugActive` on every instruction: the check
`FDebugger <> nil/Enabled/Suppress/Paused` is inlined, and
`DebugCheckInstruction` is called only when the debugger is active. The behavior of
debug hooks has not changed; `debug_cli` and `debug_test` are green.

CorvusJS-only benchmark, median ops/s; raw output —
`tmp/profile/bench_after_debug_inline.md`:

| Category | After Candidate 2 | After inline DebugActive | Gain |
|---|---:|---:|---:|
| loop | 273 067 | 298 176 | 1.09× |
| call | 167 494 | 182 721 | 1.09× |
| bindings | 20 480 | 21 914 | 1.07× |
| property | 128 502 | 140 702 | 1.10× |
| array | 139 636 | 152 596 | 1.09× |
| regexp | 35 860 | 36 849 | 1.03× |

From the initial baseline: `loop` 3.79×, `call` 5.91×, `bindings` 1.85×,
`property` 3.46×, `array` 4.17×, `regexp` 1.62×. In perf, `DebugActive`
has almost disappeared (0.25% in `call`, below the threshold in the rest). The main one remains
`RunFrame` (19–25%), as well as SEH, `TList`/`TFPLIST`,
`ReadOp`/`LineIndexForPC`.

## Candidate 3, part 2: frame-level SEH

The per-instruction `try` is replaced by a single `try` around a series of instructions. The exception
is caught only when `InOpcode=True`; the preparation of the instruction (debug/budget)
is still not intercepted by the JS handler of the current frame. By the current
`PC`, the `TJSHandler` is found, the stack/environments are cleaned up as before.

Benchmark after frame-level SEH (`tmp/profile/bench_after_frame_seh.md`):
`loop` 308 825, `call` 191 253, `bindings` 22 756, `property` 144 000,
`array` 160 000, `regexp` 36 427 ops/s — another +2…5% over inline DebugActive.
Callgrind SEH decreased from about 10–13% to 5–8% inclusive Ir.
`run_tests.sh`, `finally.js`, `errors.js`, the debug tests and Test262 are green.

## TList accessors, line lookup, and decoding

- `TJSValueList`, `TJSStringList`, `TJSBindingList`, `TJSPropertyList`,
  `TJSConstantList`, `TJSLineList`, `TJSHandlerList` read elements via
  `List^[i]`, without `Items`/`CheckIndex`/`Get` on every access.
- `TJSChunk.LineIndexForPC` fetches `PPointerList` once per binary search;
  `LineForPC`/`LineRangeForPC` use the same direct access.
- `RunFrame` caches `Code.Memory`/`Code.Size` and reads the opcode/operand
  directly, without calling `ReadOp`/`ReadOperand` on every instruction.

CorvusJS-only benchmark, median ops/s:

| Category | After frame SEH | + direct TList | + line lookup | + inline decode | + inline VM | + TJSValueStack | + FData/hint/inline stack |
|---|---:|---:|---:|---:|---:|---:|---:|
| loop | 308 825 | 357 587 | 370 898 | 407 968 | 440 606 | 522 199 | 566 640 |
| call | 191 253 | 213 175 | 213 970 | 227 556 | 239 066 | 260 064 | 277 418 |
| bindings | 22 756 | 24 836 | 26 308 | 27 783 | 30 598 | 35 860 | 38 000 |
| property | 144 000 | 164 782 | 174 636 | 181 169 | 195 048 | 227 556 | 245 760 |
| array | 160 000 | 176 000 | 190 512 | 200 000 | 208 816 | 243 810 | 264 000 |
| regexp | 36 427 | 36 141 | 36 717 | 39 385 | 39 537 | 40 157 | 41 195 |

Raw outputs: `bench_after_list_direct.md`, `bench_after_lineindex.md`,
`bench_after_decode.md`, `bench_inline_test.md`, `bench_valuestack_test.md`,
`bench_stackinline_test2.md`. `TJSValueStack` caches `PPointerList`,
line lookup uses a hint + the `FLineData` cache, and stack methods are inline.
From the original baseline, the total is: `loop` 7.19×, `call` 8.97×,
`bindings` 3.20×, `property` 6.04×, `array` 7.22×, `regexp` 1.81×. Final
`perf stat`: IPC 1.57→1.74, cache-misses 127.1M→26.1M (44.52%→12.50%).

Checks: `./tests/run_tests.sh`, Test262 8087/8087 files and 15269/15269
runs. Artifacts: `tmp/profile/perf_stat_final2.txt`,
`bench_stackinline_test2.md`, `perf9_*`, `callgrind6_*`, `cg6_*`.

## Dense elements Array

`TJSArray` gained dense storage with a fallback to the property map:

- `FDense`/`FElements`; `nil` means hole, `length` remains separate.
- `GetIndex/PutIndex` serve numeric keys; the VM uses them from
  `opGetPropDyn`/`opPutPropDyn` without a string `PropertyKey`.
- `Properties` became a getter; `GetOwnProperty`/`DefineDataProperty`/
  `DefineAccessorProperty` are virtual. Inspection/descriptors/keys/for-in/
  freeze/seal materialize dense into a `TJSPropertyMap`.
- Dense→sparse fallback: large indices, non-extensible creation of new
  elements, defineProperty/accessor, materialize on inspection.
- `TJSArguments` is forced to sparse and overrides `GetIndex/PutIndex`.
- `TraceChildren` traces dense elements, `Destroy` frees the list.

CorvusJS-only benchmark (`tmp/profile/bench_dense1_5.md`):

| Category | Before dense | After dense | Gain |
|---|---:|---:|---:|
| loop | 550 451 | 550 451 | 1.00× |
| call | 278 528 | 278 528 | 1.00× |
| bindings | 37 560 | 37 560 | 1.00× |
| property | 242 846 | 284 444 | 1.17× |
| array | 256 000 | 327 680 | 1.28× |
| regexp | 39 385 | 40 315 | 1.02× |

From the original baseline, the total is: `loop` 6.99×, `call` 9.01×,
`bindings` 3.17×, `property` 6.99×, `array` 8.96×, `regexp` 1.77×. Final
`perf stat`: IPC 1.57→1.76, cache-misses 127.1M→19.5M (44.52%→10.49%).

Checks: `./tests/run_tests.sh`, `tests/cases/dense_array.js`, Test262
8087/8087 files and 15269/15269 runs. Artifacts:
`tmp/profile/perf_stat_dense.txt`, `bench_dense1_5.md`.

## Superinstructions: pilot

The format is kept at 5 bytes. The first fused opcodes were added:

- `opPreIncName`/`opPreDecName`/`opPostIncName`/`opPostDecName`;
- `opBitAndConst`/`opBitOrConst`.

`CompileUpdate` for an identifier without `with`/direct eval emits a single
update-opcode instead of the chain
`load_name/pos/dup/inc/store_name/pop`. `CompileBinary` for `&`/`|` with a
numeric literal uses the const-opcode without `load_const`.
Dynamic scope, ToNumber/ToInt32, strict/global errors, and `arguments` are
preserved; verified by `tests/cases/superinstructions.js`.

CorvusJS-only benchmark (`tmp/profile/bench_super1_5.md`):

| Category | Before super | After super | Gain |
|---|---:|---:|---:|
| loop | 550 451 | 650 159 | 1.18× |
| call | 278 528 | 290 268 | 1.04× |
| bindings | 37 560 | 37 852 | 1.01× |
| property | 284 444 | 315 700 | 1.11× |
| array | 327 680 | 367 171 | 1.12× |
| regexp | 40 315 | 40 635 | 1.01× |

From the original baseline: `loop` 8.25×, `call` 9.39×, `bindings` 3.19×,
`property` 7.76×, `array` 10.04×, `regexp` 1.79×. `perf stat`: IPC 1.57→1.78,
cache-misses 127.1M→21.9M (44.52%→10.93%).

A repeated opcode profile shows the following targets:
- `load_name + load_name` — 14–23% of pairs;
- `load_name + bit_and_const` — 11–13%;
- `lt + jump_if_false` and `load_name + lt`;
- `store_name + set_completion`;
- `post_inc_name + pop`.

Checks: `./tests/run_tests.sh`, `tests/cases/superinstructions.js`,
Test262 8087/8087 and 15269/15269. Artifacts: `opprof2_*`,
`bench_super1_5.md`, `perf_stat_super1.txt`.

## Frame slots for locals/params

For functions without closures, `with`/direct eval, `arguments`, lexical
declarations, try/catch, for-in, and destructuring, locals/params are
stored in `TJSFrame.Slots` rather than in `TJSEnv`/`TJSBinding`:

- `TJSFunctionProto.UseLocalSlots`, `SlotNames`, `SlotNameIds`;
- `TJSFrame.Slots: TJSValueList`; nil = undefined;
- `opLoadSlot`/`opStoreSlot` and fused `opPre/PostInc/DecSlot`;
- `CallFunction` for a slot-function does not create a local env;
- GC traces slots, and debug compilation with the debugger enabled
  conservatively disables slots.

CorvusJS-only benchmark (`tmp/profile/bench_slots1_5.md`):

| Category | Before slots | After slots | Gain |
|---|---:|---:|---:|
| loop | 650 159 | 838 551 | 1.29× |
| call | 290 268 | 406 349 | 1.40× |
| bindings | 37 852 | 91 429 | 2.42× |
| property | 315 700 | 369 443 | 1.17× |
| array | 367 171 | 427 339 | 1.16× |
| regexp | 40 635 | 39 844 | 0.98× |

Application benchmark: `18.8 → 27.0` ticks/s. From the original baseline:
`loop` 10.65×, `call` 13.14×, `bindings` 7.71×, `property` 9.08×,
`array` 11.69×, `regexp` 1.75×. `perf stat`: IPC 1.57→1.80,
cache-misses 127.1M→17.35M (44.52%→7.88%).

Checks: `./tests/run_tests.sh`, `tests/cases/local_slots.js`, Test262
8087/8087 and 15269/15269. Artifacts: `bench_slots1_5.md`,
`app_bench_slots1.md`, `perf_stat_slots1.txt`, `opprof3_*`.

## Fused slot-opcodes

Based on the `opprof3_*` data, the following were added:
- `opLoadSlot2` — two slot indices packed into an int32;
- `opStoreSlotPop`, `opStoreSlotConstPop`, and `opStoreSlotCompletion`;
- `opAddSlot`/`opAddSlot2`, `opBitAndConstSlot`/`opBitOrConstSlot`.

`CompileStatement` for `var x = <literal>` emits a single
`opStoreSlotConstPop` instead of `load_const/store_slot/pop`. `CompileBinary`
uses slot-opcodes when the right side or both sides are local slots.
Fallback remains for other expressions.

CorvusJS-only benchmark (`tmp/profile/bench_slotfuse1_5.md`):

| Category | Before fused slot | After fused slot | Gain |
|---|---:|---:|---:|
| loop | 838 551 | 861 460 | 1.03× |
| call | 406 349 | 425 354 | 1.05× |
| bindings | 91 429 | 120 832 | 1.32× |
| property | 369 443 | 387 024 | 1.05× |
| array | 427 339 | 456 924 | 1.07× |
| regexp | 39 844 | 39 537 | 0.99× |

Application: `27.0 → 27.1` ticks/s. From the original baseline: `loop` 10.94×,
`call` 13.76×, `bindings` 10.19×, `property` 9.51×, `array` 12.49×,
`regexp` 1.74×. `perf stat`: IPC 1.57→1.77, cache-misses
127.1M→22.66M (44.52%→9.20%).

Checks: `run_tests.sh`, `local_slots.js`, `superinstructions.js`, Test262
8087/8087 and 15269/15269. Artifacts: `bench_slotfuse1_5.md`,
`app_bench_slotfuse1.md`, `perf_stat_slotfuse1.txt`.

## Memory limit

`TJSEngine.MemoryLimit`/`MemoryUsed`/`PeakMemory` and
`EJSMemoryLimitExceeded`; `TJSHeap` accounts for values/strings/env/bindings/
properties/dense slots. The limit is per-engine, 0 = no limit; JS `catch` does
not intercept the exception. Added `tests/memory_test.lpr`; artifact
`tmp/profile/perf_stat_memlimit.txt`.

The cost of always-on accounting:

| Category | Before limit | With limit |
|---|---:|---:|
| loop | 861 460 | 806 299 |
| call | 425 354 | 417 631 |
| bindings | 120 832 | 113 328 |
| property | 387 024 | 364 269 |
| array | 456 924 | 422 603 |
| regexp | 39 537 | 37 560 |
| application | 27.1 | 26.1 |

From the original baseline, the total is: `loop` 10.24×, `call` 13.51×, `bindings` 9.55×,
`property` 8.95×, `array` 11.55×, `regexp` 1.65×. `perf stat`: IPC 1.57→1.77,
cache-misses 127.1M→27.69M (44.52%→11.50%). This is a deliberate trade-off:
a few percent of performance in exchange for protecting the host process from
memory leaks by a script.

## Next steps

1. Complete consolidation: final tests/Test262/release and documentation.
2. New major optimizations — only from a real FPC application profile;
   no synthetic experiments on the ISA/GC.
3. After any change: `./compile.sh`, `./tests/run_tests.sh`,
   `python3 bench/run_compare.py --runs 3`, Test262.

## Log

- 2026-12-13: log created; a general `perf stat` and `perf record` were taken;
  top self-time was recorded. `JScript-fp` was built with a frame pointer and the
  first category profiles were taken.
- 2026-12-13: contamination of `prof_<cat>.js` by the shared setup
  `propertyObject`/`propertyArray` was discovered; the old numbers were excluded from the conclusions.
  Clean `prof2_*` were re-taken (3 measurements, `JScript-fp`) and `cg2_*`
  (callgrind, regular `JScript`).
- 2026-12-13: clean callgrind showed `TJSNameReference` 36.99% in `loop`,
  29.97% `PropertyKey` in `array`, 27.49% `MakeArguments` in `call`, SEH
  8.52–11.48% in all categories. Candidate 0 was chosen — direct binding stores
  with a per-function `with`/direct `eval` flag.
- 2026-12-13: candidate 0 implemented (`HasDynamicScope` + AST pre-scan,
  `opLoadName`/`opStoreName`). Benchmark: loop 3.34×, property 2.22×,
  array 2.02×, call 1.49×, regexp 1.48×, bindings 1.27×. In the repeated
  callgrind, `TJSNameReference` is absent. Tests and Test262 green.
- 2026-12-13: `JScript-fp` rebuilt and a repeated perf was taken. `perf stat`:
  IPC 1.57→1.72, cache-references 285.6M→173.6M, cache-misses
  127.1M→55.9M (44.52%→32.22%). In the category perf, `PropertyKey`
  remained at 47.93% (`array`) / 31.71% (`property`), `MakeArguments` 33.76% (`call`),
  `RunFrame`/SEH/`Debug*` and `TList`/`TFPLIST`.
- 2026-12-13: candidate 1 implemented: the canonical array index in
  `TJSValue.PropertyKey` goes through `IntToStr`; other numbers — through
  `JSNumberToString`. `PropertyKey` in callgrind dropped to 5.85% (`array`) and
  5.66% (`property`); benchmark: `array` +89%, `property` +40%, from baseline
  `array` 3.80×, `property` 3.11×. Tests and Test262 green.
- 2026-12-13: candidate 2 implemented: `NeedsArguments`, owner for arrows,
  debug forcing, and direct eval/with. `MakeArguments` disappeared from
  `call`/`bindings`; benchmark `call` 46 023→167 494 (3.64×), `bindings`
  14 895→20 480 (1.38×), from baseline `call` 5.42×. Tests and Test262 green.
- 2026-12-13: inline `DebugActive` in `RunFrame`: field checks instead of a
  call on every instruction. Benchmark +7–10% in all categories except
  `regexp` (+3%); `DebugActive` in perf almost disappeared. From baseline: `loop`
  3.79×, `call` 5.91×, `array` 4.17×. Tests and Test262 green. Per-instruction SEH
  remained.
- 2026-12-13: frame-level SEH: one `try` around a series of instructions instead of
  per-instruction; `InOpcode` preserves debug/budget semantics. Benchmark
  +2…5%; callgrind SEH 10–13%→5–8%. Tests/Test262 green.
- 2026-12-13: direct `TList.List^` in hot accessors, `PPointerList` in line
  lookup, and inline reading of opcode/operand in `RunFrame`. Total from baseline:
  `loop` 5.18×, `call` 7.36×, `bindings` 2.34×, `property` 4.45×, `array`
  5.47×, `regexp` 1.73×. Tests/Test262 green.
- 2026-12-13: inline `TJSVM.Push/Pop/Peek`, `TJSValueList` accessors, and
  direct `PPointerList` in `TJSBindingList.IndexLowerBound`. Benchmark +3…8%;
  total from baseline: `loop` 5.55×, `call` 7.62×, `bindings` 2.58×,
  `property` 4.86×, `array` 5.71×, `regexp` 1.74×. Manual push via
  `Count`/`Capacity` gave no gain and was rolled back.
- 2026-12-13: `TJSValueStack` — a TList buffer with an explicit `FUsed`; the VM no longer
  uses `Add`/`Delete`/`Notify` for the operand stack. Benchmark
  +9…18% (except `regexp` +1.6%). Total from baseline: `loop` 6.40×, `call`
  8.66×, `bindings` 3.07×, `property` 5.72×, `array` 6.78×, `regexp` 1.77×.
  Tests and Test262 green.
- 2026-12-13: `TJSValueStack` caches `PPointerList` in `FData`;
  `LineIndexForPC` got a hint based on neighboring records and the `FLineData` cache;
  stack methods are marked inline. Benchmark +1.5…6%, total from baseline:
  `loop` 7.19×, `call` 8.97×, `bindings` 3.20×, `property` 6.04×,
  `array` 7.22×, `regexp` 1.81×. Tests/Test262 green.
- 2026-12-13: final `perf stat`: IPC 1.57→1.74, cache-references
  285.6M→208.7M, cache-misses 127.1M→26.1M (44.52%→12.50%). The remaining
  hotspot is `RunFrame`, non-VM `TList`, GC/allocator, and backtracking RegExp.
- 2026-12-13: a trial direct-mapped `NameId -> TJSBinding` cache in
  `TJSBindingList` worsened the `bindings` benchmark (invalidation on Add/Remove
  is more expensive than the lookup) and was rolled back; the current `FindById` uses a sorted index.
- 2026-12-13: dense elements Array: `FDense`/`FElements`, `GetIndex`/
  `PutIndex`, materialize on descriptors/keys/for-in/freeze/seal, and fallback
  to the property map. `TJSArguments` remains sparse. Added
  `tests/cases/dense_array.js`; full Test262 8087/8087 and 15269/15269.
- 2026-12-13: benchmark after dense: `array` 256 000→327 680 (+28%),
  `property` 242 846→284 444 (+17%), the rest without regression. From baseline:
  `loop` 6.99×, `call` 9.01×, `bindings` 3.17×, `property` 6.99×,
  `array` 8.96×, `regexp` 1.77×. Final perf: IPC 1.57→1.76,
  cache-misses 44.52%→10.49%.
- 2026-12-13: added the opcode profiler `JS_OP_PROFILE` and
  `bench/op_profile_report.py`; category opcode/pair profiles were collected.
  Explicit candidates for superinstructions: `load_name+load_name`,
  `load_name+load_const`, `load_const+bit_and`, update sequences, and
  `store_name+pop/set_completion`.
- 2026-12-13: superinstructions pilot: `opPre/PostInc/DecName` and
  `opBitAnd/OrConst` in the 5-byte format. Benchmark: `loop` +18%, `property`
  +11%, `array` +12%, the rest +1…4%. From baseline `loop` 8.25×,
  `array` 10.04×; perf IPC 1.78, cache-misses 10.93%. The profile was updated,
  the next targets are fused `load_name+load_name`, `load_name+bit_and_const`,
  compare+jump, and `store_name+set_completion`.
- 2026-12-13: frame slots for locals/params: `UseLocalSlots`, `SlotNames`,
  `TJSFrame.Slots`, `opLoad/StoreSlot`, and fused slot update. Slot-functions
  no longer create a local env/binding. Benchmark `loop` +29%, `call`
  +40%, `bindings` +141%, `property` +17%, `array` +16%; application
  `18.8→27.0`. From baseline `loop` 10.65×, `bindings` 7.71×,
  `array` 11.69×; perf IPC 1.80, cache-misses 7.88%.
- 2026-12-13: fused slot-opcodes: `load_slot2`, `store_slot_pop`,
  `store_slot_const_pop`, `store_slot_completion`, `add_slot`, `add_slot2`,
  `bit_and/or_const_slot`. Benchmark `bindings` 91 429→120 832 (+32%),
  `call` +5%, `loop` +3%; app 27.0→27.1. The fused compare+jump was tested and gave
  an unstable/worse application result and was rolled back. Tests/Test262 green.
- 2026-12-13: added MemoryLimit/MemoryUsed/PeakMemory and
  EJSMemoryLimitExceeded; accounting for values/strings/env/bindings/properties/dense.
  The allocation-heavy benchmark slowed by 4…6%, but a script can no longer
  grow the JS-heap indefinitely. memory_test, run_tests, and Test262 green.
- 2026-12-18 (historical entry; R-1 was deferred at the time): the major optimization stage is frozen until the roadmap is
  complete (Waves 0/1, ASY-1…ASY-4, and MOD-1/MOD-2/MOD-3 are done; the next small
  stage is BIN-1 (typed arrays), followed by the large
  `Proxy`/typed arrays/BigInt/`Intl` tracks; blockers — `ARCHITECTURE.md`
  §24.10). Known RegExp robustness debt at that time: the continuation
  matcher is recursive and can overflow the stack on a subject with millions
  of code units (`+`/`*`); heavy generated Test262 property tests
  (`Any`/`Assigned`/`Script_*`) are therefore not part of the curated run.
  Rework R-1 is deferred; it requires an analysis of options (explicit stack,
  recursion limiting/segmentation, bytecode VM, etc.) and a choice of a fast
  fix without errors/regressions, plus per-engine limits
  (`ARCHITECTURE.md` §24.5). Current benchmark numbers are unchanged.
  **Current status:** R-1a/R-1b are closed under ALG-3 (2026-12-22,
  `ARCHITECTURE.md` §24.10.1b); this entry is kept as history.

- 2026-12-21 (historical entry): W3-0 is closed. Functional runs: ES5.1 8087/8087
  (15269/15269), supported subset 6604/6604 (13031/13031), local tests green.
  R-1: simple quantifiers are iterative and complex grouped patterns are
  protected by a per-match RangeError; at that time the full explicit-stack
  rework remained a separate spike. Benchmark numbers were not recomputed.
  **Current status:** R-1a/R-1b are closed on 2026-12-22 under ALG-3
  (`ARCHITECTURE.md` §24.10.1b).
