> English translation of the Russian original: [BINDING_LOOKUP_PERFORMANCE.md](BINDING_LOOKUP_PERFORMANCE.md).

# Binding lookup performance

Status: **implemented and verified**. `NameId`, the incremental sorted index,
the unified lookup, and the Reference cache have been introduced; Test262 — 8087/8087 files,
15269/15269 runs. This document records the before/after measurements, the decisions
made, and the remaining limitations.

Current addition: for simple functions without closures/`with`/direct eval/
`arguments`, local variables and parameters are now stored in
`TJSFrame.Slots` (`§15.53` ARCHITECTURE), and no local `TJSEnv` is created.
This document describes the remaining env-based paths: closures, eval/with,
global object, and complex functions.

## 1. What it was like before optimization

- `TJSBindingList` — a descendant of `TList` with linear search over `UnicodeString`;
- `TJSEnv.ResolveBinding` walked the environment chain and called `HasOwnBinding`;
- `GetBindingValue`/`SetMutableBinding`/`InitializeBinding`, after
  `ResolveBinding`, called `FBindings.Find` again;
- compound/simple assignment through `TJSNameReference` also looked up the
  binding again in `GetRefValue`/`PutRefName`;
- `TJSPropertyMap` already used a hash, but bindings did not;
- `TJSChunk.AddName` deduplicated names linearly and stored only the string.

## 2. What has been implemented

- `TJSHeap.Names` — a per-heap `TJSNameTable`:
  - `UnicodeString -> NameId` via a hash table (16 buckets, load factor 2.0);
  - `NameId -> UnicodeString`;
  - `NameId` starts at 1 and is unique within the heap.
- `TJSConstant` (ckName) stores `NameId` and the name text; hot lookup goes by
  `NameId`, the text remains for debug, `with`, global object, and errors.
- `TJSBinding` stores `NameId`.
- `TJSBindingList`:
  - `FOrder` — the original order for `BindingAt`, debug, and GC;
  - `FIndex` — the same bindings, sorted by `NameId`;
  - for `N < 8`, the search is linear over `NameId`;
  - when the threshold is reached, the index is built; after that `AddBinding` inserts
    into the sorted index;
  - `FindById` — binary search; the string-based `Find` is kept for non-hot paths.
- `TJSEnv.ResolveBindingEx` returns the env and the found `TJSBinding`; the hot opcodes
  `LOAD_NAME`/`STORE_NAME`/`DECLARE_*`/`INITIALIZE_NAME`/`DELETE_NAME`/
  `TYPEOF_NAME` use `NameId` and do not perform a second `Find`.
- `TJSNameReference` caches `RefBinding` and `TJSEnv.Version`. `Add`/`delete`
  of a binding increment the version, so a stale pointer is not used.
- `TJSFunctionProto.ParamNameIds` allows parameters to be bound by `NameId` without
  re-interning on every call.
- `TJSArguments` stores `NameId` for mapped parameters.
- The string wrappers of `TJSEnv` remain for debug, `with`, direct `eval`,
  global object, and named function expression; they intern the name and switch to
  the `NameId` path.

## 3. Measurement methodology

- benchmark: `tests/bench_bindings.lpr`;
- build: `fpc -MObjFPC -O1 -Fu./src -FE./tmp -o./tmp/bench_bindings ./tests/bench_bindings.lpr`;
- run: `taskset -c 2 ./tmp/bench_bindings`;
- 5 runs, tables show the median;
- each measurement auto-calibrates in chunks up to ~100 ms;
- `GetTickCount64` is used, so intervals no shorter than 100 ms are measured;
- in synthetic env measurements, `TJSHeap.AutoGC=False`, values are
  `Heap.Undefined`;
- the JS-level baseline (`read/readwrite/sum`) is run separately:
  `./tmp/bench_bindings js`.

The spread between runs on large linear variants reached ~20–30%;
the relative conclusions are stable.

## 4. Synthetic comparison of structures (before introduction)

Last-name lookup, ns/op, median:

| N | linear_name | linear_id | sorted_id | insert_sorted_id | hash_id |
|---:|---:|---:|---:|---:|---:|
| 8 | 117.7 | 62.9 | 33.8 | 34.4 | 31.4 |
| 16 | 183.6 | 102.0 | 40.2 | 40.6 | 31.8 |
| 32 | 384.6 | 192.3 | 48.5 | 44.8 | 40.2 |
| 64 | 815.4 | 360.7 | 53.2 | 52.6 | 40.5 |
| 128 | 1362.5 | 680.0 | 59.2 | 59.5 | 40.6 |
| 256 | 3366.7 | 1325.0 | 75.8 | 61.4 | 40.6 |

Conclusions:

- `NameId` without an index gives only ~2–2.5x;
- an index by `NameId` removes the dependence on `N`;
- a hash is faster in lookup but more expensive to build at large `N`;
- the incremental sorted index is the best compromise in terms of simplicity, memory, and
  scaling;
- a lazy sorted index is not suitable: `CreateMutableBinding` calls `Find`
  before every `Add`, and lazy rebuilding would be too expensive.

## 5. Result after introduction

### 5.1. Lookup

ns/op, median, hit, last name:

| N | binding_list (string) | binding_list_id | env_has | env_resolve | env_get | env_set |
|---:|---:|---:|---:|---:|---:|---:|
| 8 | 132.9 | 36.6 | 47.4 | 67.1 | 100.0 | 97.1 |
| 16 | 232.6 | 43.9 | 52.4 | 73.0 | 106.4 | 104.2 |
| 32 | 433.3 | 48.3 | 59.9 | 79.4 | 111.1 | 111.1 |
| 64 | 833.3 | 54.6 | 65.4 | 84.8 | 116.3 | 116.3 |
| 128 | 1400.0 | 61.4 | 73.5 | 91.7 | 122.0 | 121.7 |
| 256 | 3325.0 | 68.5 | 78.1 | 96.2 | 128.2 | 128.2 |

For comparison: before introduction, `env_get` at `N=256` was ~7250 ns,
`env_resolve` — ~3867 ns. Now `env_get` is ~128 ns, that is, a speedup
of about 56 times.

`env_get` is slightly more expensive than `env_resolve` because of the `GetBindingValueId`
wrapper, the `Initialized` check, and `NameForId`; there is no longer a repeated linear `Find`.

### 5.2. Environment construction

ns per construction, median:

| N | binding_list | env_id | env_name |
|---:|---:|---:|---:|
| 8 | 3546.1 | 2439.0 | 4950.5 |
| 16 | 6756.8 | 4444.4 | 9090.9 |
| 32 | 13698.6 | 8771.9 | 17543.9 |
| 64 | 25500.0 | 17241.4 | 37407.4 |
| 128 | 52000.0 | 35172.4 | 72142.9 |
| 256 | 107000.0 | 72142.9 | 155714.3 |

`env_id` uses pre-interned `NameId`s; `env_name` is the
string wrapper of `CreateMutableBinding` (named function expression and
dynamic paths). Before introduction, a real env at `N=256` was built in
~655000 ns; now `env_id` is ~72143 ns, a ~9x speedup.

### 5.3. "Call": build an env and perform 100 lookups

ns per call, median:

| N | env_get | linear_id | sorted_id | insert_sorted_id | hash_id |
|---:|---:|---:|---:|---:|---:|
| 8 | 12658 | 7663 | 7018 | 6623 | 9302 |
| 16 | 14706 | 15504 | 10582 | 10471 | 12903 |
| 32 | 20202 | 39216 | 28986 | 28169 | 19231 |
| 64 | 29851 | 66667 | 42083 | 42083 | 38113 |
| 128 | 49268 | 118824 | 67333 | 66667 | 75556 |
| 256 | 84167 | 224444 | 116667 | 120000 | 150000 |

Before introduction, `env_get` with 100 lookups at `N=256` cost ~1.31 ms; now
~84.2 µs, a ~15.6x speedup. For very short functions with a single lookup,
`env_id` still includes the cost of environment construction, but that has decreased too.

### 5.4. Environment chain depth

`N=32`, the sought name is the first in the root env, a chain of empty envs, ns/op:

| depth | env_resolve | env_get | env_set |
|---:|---:|---:|---:|
| 1 | 82.6 | 113.6 | 111.1 |
| 2 | 89.3 | 118.8 | 120.5 |
| 4 | 103.1 | 133.3 | 131.6 |
| 8 | 124.7 | 155.4 | 153.8 |

An empty environment in the chain costs about 6–7 ns per level. After
indexing bindings, depth has become more noticeable, but it is not yet
the main limitation.

## 6. JS-level baseline before/after

The same benchmark, `TJSEngine`, ms (median of three runs after
optimization; "before" — saved results of the previous run):

| N | read before | read after | readwrite before | readwrite after | sum before | sum after |
|---:|---:|---:|---:|---:|---:|---:|
| 8 | 2898 | 2430 | 1991 | 1697 | 31 | 26 |
| 16 | 2987 | 2360 | 2183 | 1712 | 52 | 37 |
| 32 | 3307 | 2335 | 2446 | 1734 | 101 | 57 |
| 64 | 4147 | 2373 | 3095 | 1724 | 264 | 114 |
| 128 | 5720 | 2445 | 4115 | 1740 | 734 | 204 |
| 256 | 9829 | 2429 | 6922 | 1753 | 2437 | 384 |

`read` and `readwrite` are now practically independent of `N`; `sum` still
grows because of arithmetic/allocations/VM, but at `N=256` it sped up by about 6.3x.

## 7. Final conclusions

1. The main gain came not from `NameId` itself, but from the **index by `NameId`**: linear
   search by string was the real bottleneck.
2. `TJSBindingList` with the incremental sorted index:
   - lookup 37–69 ns at `N=8..256`;
   - environment construction — 2.4–72 µs;
   - preserves binding order for debug/GC.
3. Removing the repeated `Find` gave an independent gain for `env_get`/`env_set`.
4. The Reference cache with the env version sped up assignment/update without the risk of a stale
   pointer.
5. Hashing by `NameId` remains faster in lookup (~29–39 ns) and better at
   `N≈32`, but at large `N` it is more expensive to build and requires buckets/resize.
   For the current 30–100 names, the sorted index is sufficient.
6. A tree (AVL/red-black) was not needed.
7. `TJSPropertyMap`, global/with, and dynamic property keys still
   use strings — this is the next separate candidate for optimization.

## 8. Remaining limitations and possible next steps

- For simple functions, frame slots already bypass `TJSBindingList` when accessing
  locals/params; env remains for closures/eval/with/global and complex forms.
- `TJSBindingList.Find` by string remains linear; it is used only in
  non-hot/debug paths.
- The `env_name` path (the string wrapper of `CreateMutableBinding`) still interns
  the name; parameters have already been switched to `ParamNameIds`, but named function expression
  and some dynamic paths remain string-based.
- For `N≈32`, a hash may be slightly faster; if a real application's
  profile shows such environments in a hot path, a hash variant can be added
  without changing semantics.
- Property lookup/global object/with have not been switched to `NameId`.
- For env paths, the residual cost is the creation of `TJSBindingList`/bindings;
  for slot functions it has been eliminated. `TJSNameTable` stores all names of the heap until
  its destruction.
- `TJSEngine.MemoryLimit` accounts for bindings/env approximately; see
  `docs/USER_API_MANUAL.en.md` §8.1.1.

## Appendix: reproduction

```sh
fpc -MObjFPC -O1 -Fu./src -FU./tests/lib -FE./tmp \
  -o./tmp/bench_bindings ./tests/bench_bindings.lpr
taskset -c 2 ./tmp/bench_bindings
taskset -c 2 ./tmp/bench_bindings js
```

Raw results:
`tmp/bench_synthetic_round*.txt` (before introduction),
`tmp/bench_final_round*.txt` (after introduction),
`tmp/bench_js_final_*.txt` (JS-level after introduction).
