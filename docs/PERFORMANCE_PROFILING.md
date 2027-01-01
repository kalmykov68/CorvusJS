# Профилирование производительности

Рабочий журнал исследования быстродействия. Нужен, чтобы продолжать работу
после сжатия контекста и не терять уже полученные данные.

Статус: **этап завершён**. Кандидаты 0–4, `TJSValueStack`, быстрое
декодирование, dense Array, superinstructions, frame slots, fused slot-опкоды
и лимит памяти внедрены; новые крупные оптимизации — только по реальному
профилю FPC-приложения.

## Цель

Найти реальные hotspots CorvusJS и оценить, насколько движок пригоден для
реальной программы, а не получить точные абсолютные числа микробенчмарков.
Практический ориентир — application-level сценарий (`bench/app_bench.js`) и
отставание от BESEN; точные абсолютные значения микрозамеров не являются целью
и не должны блокировать этап.

## Окружение

- Linux Mint 22.1, x86_64.
- `perf 6.8.12`, `kernel.perf_event_paranoid=1` (включён вручную на сессию).
- `valgrind 3.22.0`, доступны `callgrind` и `callgrind_annotate`.
- `gprof` доступен как fallback; FPC поддерживает `-pg`.
- `JScript` собран через `./compile.sh`: `-O1 -gw3 -gl`, с debug info и
  `.symtab`; символов для `perf report`/`perf annotate` достаточно.
- Для call graph пришлось собрать отдельный бинарник:
  `tmp/profile/bin/JScript-fp` с `-O1 -OoSTACKFRAME -gw3 -gl`.
  Без `-OoSTACKFRAME` FPC на `-O1` не сохраняет frame pointer, и `perf` с
  dwarf/fp видит в среднем 1.2 кадра на sample; с ним — 7.4 кадра.
  `-pg`-бинарник (`JScript-profile`) собран отдельно для gprof, в perf не
  использовался, чтобы не искажать `mcount`.
- Артефакты: `tmp/profile/`. После консолидации старые `.data`/`.out` и
  промежуточные аннотации удалены; сохранены финальные сводки
  `perf_stat_slotfuse_final.txt`, `perf_stat_memlimit.txt`,
  `bench_slotfuse_final_5.md`, `bench_memlimit.md`, `app_bench_*.md`,
  `test262_*.json`, скрипты `prof2_*`/`cg2_*` и бинарники `JScript-fp`/
  `JScript-opprof`. Исторические имена артефактов в журнале могут уже
  отсутствовать на диске.

## Команды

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

# call graph с frame pointer:
perf record -F 999 -g --call-graph fp -o tmp/profile/perf_fp.data -- \
  ./tmp/profile/bin/JScript-fp bench/bench.js
perf report -i tmp/profile/perf_fp.data --stdio -g caller \
  --percent-limit 0.2 > tmp/profile/perf_fp_callgraph.txt
```

Для точных счётчиков инструкций:

```sh
valgrind --tool=callgrind --collect-jumps=yes \
  --callgrind-out-file=tmp/profile/callgrind.out \
  ./JScript bench/bench.js
callgrind_annotate --inclusive=yes tmp/profile/callgrind.out
```

## Методика категорийных замеров

Первые файлы `tmp/profile/prof_<cat>.js` содержали общий setup
`propertyObject`/`propertyArray` для всех категорий. Из-за этого профили
`loop`/`call`/`bindings`/`regexp` включали чужой property-код, а цифры
`PropertyKey` были завышены. Эти данные сохранены только как история и для
выводов не используются.

Итоговые замеры сняты на исправленных скриптах:

- `tmp/profile/prof2_<cat>.js` — только код своей категории,
  `DURATION_MS=1500`, профильный `tmp/profile/bin/JScript-fp`;
- `tmp/profile/cg2_<cat>.js` — только код своей категории,
  `DURATION_MS=200`, обычный `./JScript`, один запуск под callgrind.

## Опкодный профилировщик (`JS_OP_PROFILE`)

Для выбора superinstructions добавлен отдельный profiling-build; обычный
`./compile.sh` счётчики не содержит.

```sh
fpc JScript.lpr -MObjFPC -Scghi -Cg -O1 -OoSTACKFRAME -gw3 -gl \
  -dJS_OP_PROFILE -Fi./src -Fu./src \
  -FU./tmp/profile/lib-opprof -FE./tmp/profile/bin \
  -o./tmp/profile/bin/JScript-opprof

./tmp/profile/bin/JScript-opprof tmp/profile/cg2_loop.js \
  >/dev/null 2>tmp/profile/opprof_loop.txt
python3 bench/op_profile_report.py tmp/profile/opprof_loop.txt --top 30
```

Профилировщик считает opcode и пары только для fallthrough-переходов в одном
кадре; прыжки/вызовы/исключения не создают ложных пар. Счётчики per-VM,
глобального состояния нет.

Первые данные:

- `load_name + load_name` — до 17% пар в `call`/`loop`;
- `load_name + load_const` — 5–9%;
- `load_const + bit_and` — 8–9% в `property`/`array`;
- `store_name + pop`, `store_name + set_completion` — 3–10%;
- update-цикл `load_name + pos + dup + inc + store_name`;
- сравнение `lt + jump_if_false`.

Артефакты: `tmp/profile/opprof_<cat>.txt`, анализатор
`bench/op_profile_report.py`.

### Профиль S/M batch (2026-12-23)

`JScript-opprof` на `bench/bench_sm.js` (95 355 598 инструкций):
`load_slot` 13.47%, `lt` 7.80%, `get_prop` 7.40%, `bit_or_const` 6.97%,
`jump` 6.74%, `add` 6.58%, `pop` 5.68%, `post_inc_slot` 5.67%.
Топ fallthrough-пар: `load_slot2 + lt` 7.01%, `pop + jump` 7.00%,
`post_inc_slot + pop` 7.00%, `load_slot + load_const` 6.28%,
`get_prop + add` 6.26%. Вывод: основной оставшийся hot path — слоты,
сравнение/переходы и property lookup; inherited IC/shape epoch и
compare+jump fusion уже сняли часть пар, но GC/allocator, shape transitions
и оставшиеся строковые/dynamic-path остаются следующими целями.

### Профиль OrderBook ES5 (2026-12-23, после P1–P4)

`JScript-opprof` на `bench/orderbook_bench_es5.js` (47 492 184 инструкций;
было 52 955 762 до оптимизаций): `load_slot` 16.06%, `get_this_prop` 8.18%,
`load_const` 6.58%, `lt` 5.37%, `jump` 5.09%, `get_prop` 5.05%,
`pop` 4.49%, `get_prop_dyn` 4.07%, `store_slot_pop` 3.71%,
`reset_completion` 3.58%, `post_inc_slot` 3.47%, `get_slot_prop` 2.17%.
Топ fallthrough-пар: `get_this_prop + load_slot` 4.75%,
`load_slot + get_prop_dyn` 4.72%, `pop + jump` 3.94%,
`post_inc_slot + pop` 3.94%, `load_slot + get_this_prop` 3.26%,
`get_prop + lt` 3.26%, `get_this_prop + get_prop` 3.26%,
`get_prop_dyn + load_slot` 3.22%. Вывод: superinstructions убрали
`load_this + get_prop` из топа, сократили общее число инструкций примерно
на 10%; оставшиеся цели — слоты, dynamic property lookup, сравнения/переходы
и GC/allocator.

## Runtime CLI-профилировщик (`bench/profile_runner.lpr`)

Помимо `JScript-opprof` с stderr-дампом, есть консольный профилировщик на
публичном runtime-профилировщике `TJSEngine`:

```sh
fpc -MObjFPC -O1 -dJS_OP_PROFILE -Fusrc -FU/tmp/profile/lib-opprof \
  -FE/tmp/profile/bin -o/tmp/profile/bin/profile_runner_opprof \
  bench/profile_runner.lpr
./tmp/profile/bin/profile_runner_opprof --quiet --sample-interval 1000 \
  --top 15 --label bench/bench_sm.js bench/bench_sm.js
```

Он выводит wall ms, опкоды, Mops/s, GC, память, TOP-15 опкодов/пар и
горячие функции/строки по сэмплам `OnProfileSample`; поддерживает
`--harness`/`--test262` для combined-harness и deferred/async pump.
Результаты прогонов по `bench/*.js` и выборке Test262 и анализ узких мест —
`docs/PROFILE_REPORT.md`.

## Baseline benchmark

`perf stat` на полном `bench/bench.js`, один запуск:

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

Вывод: высокая доля cache-misses и низкий IPC; профиль нужно смотреть не
только на уровне VM, но и на уровне аллокатора/структур данных.

## Общий perf-профиль

`perf record`: 5041 sample, event `cycles:P`, approx. 15.04B cycles.

Top self-time из `perf_report_symbols.txt`:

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

Суммарно аллокатор, `TObject.Create/Free/CleanupInstance`, `TList`/`TFPLIST`
и строковый refcount дают заметно больше половины сэмплов. `RunFrame` в
flat-профиле выглядит небольшим, потому что большая часть его работы — вызовы
этих функций.

## Чистые категорийные профили

`BENCH` — ops/s профильного `JScript-fp` (не baseline обычного бинарника).
`Ir` — число инструкций callgrind. Остальные колонки — inclusive-доля Ir;
`SEH` — сумма `fpc_pushexceptaddr`, `fpc_popaddrstack` и `fpc_setjmp`.

| Категория | BENCH ops/s | Ir | `TJSNameReference` | `MakeArguments` | `PropertyKey` | SEH |
|---|---:|---:|---:|---:|---:|---:|
| loop | 78 978.7 | 323 217 108 | 36.99% | 0.04% | 0.00% | 11.47% |
| call | 27 624.8 | 704 041 152 | 16.87% | 27.49% | 0.00% | 10.69% |
| bindings | 13 729.2 | 228 014 992 | 6.58% | 8.20% | 0.00% | 11.48% |
| property | 49 333.3 | 405 818 631 | 22.35% | 0.03% | 22.21% | 9.13% |
| array | 43 115.8 | 428 210 319 | 20.96% | 0.03% | 29.97% | 8.52% |
| regexp | 27 143.8 | 124 042 705 | 12.12% | 0.11% | 0.00% | 9.80% |

Значения BENCH несопоставимы с обычным `bench/bench.js` напрямую: другой
бинарник (`-OoSTACKFRAME`), другая длительность и только одна категория.
Они нужны для атрибуции инструкций, а не для итоговых цифр.

## Исходная картина по категориям (до оптимизаций)

- **loop**: главный hotspot — `TJSNameReference.Create` (36.99%). Он
  создаётся в `CompileAssignment`/`CompileUpdate` на каждый identifier через
  `opResolveRefName`, хотя для локальных имён в функции без `with`/direct
  `eval` ссылку можно не материализовать. Это же объясняет allocator,
  `TObject.Create/Free`, `CleanupInstance` и `TList.Add` в flat-профиле.
- **array**: `PropertyKey` — 29.97% инструкций: числовой индекс массива
  превращается в `UnicodeString` (`ToString` → `TryStrToFloat`/
  `FloatToStrF`/`ValReal`), затем идёт строковый property map.
  `TJSNameReference` добавляет ещё 20.96%.
- **property**: `PropertyKey` — 22.21%, но это в основном не строковый
  lookup `propertyObject`, а `propertyKeys[i & 63]` для числового индекса;
  `TJSNameReference` — 22.35%.
- **call**: `MakeArguments` — 27.49%: `TJSArguments` создаётся на каждом
  не-arrow вызове, даже если `arguments` не используется.
  `TJSNameReference` — 16.87%.
- **bindings**: после оптимизации `NameId`/sorted-index доля
  `TJSNameReference` ниже (6.58%), но `MakeArguments` всё ещё 8.20%;
  остальное — создание окружений и binding lookup.
- **regexp**: доминирует backtracking и аллокации строк/значений;
  `TJSNameReference` — 12.12%, `MakeArguments` почти не влияет.
- **SEH**: per-instruction `try` в `RunFrame` даёт 8.52–11.48% Ir во всех
  категориях, включая regexp; это отдельный крупный кандидат.

## Рабочие выводы

- `TJSNameReference`, дорогой числовой `PropertyKey`, лишние `TJSArguments`,
  per-instruction `DebugActive/SEH`, лишние `TList`-операции VM-стека, dense
  Array, frame slots и часть dispatch устранены.
- В оставшемся профиле доминируют `RunFrame`, allocator/GC, shape/property
  lookup и backtracking RegExp; TList/декодирование уже заметно дешевле.
- SEH, TList push/pop, line lookup и декодирование оптимизированы ранее.
- Fused compare/jump проверен, но не оставлен: нестабильный/худший app-результат.
- Этап крупных оптимизаций завершён; дальнейшие работы — только по реальному
  профилю embedding-сценария.

## Кандидаты на оптимизацию

| Приоритет | Изменение | Ожидаемый эффект | Риск |
|---|---|---|---|
| 0 (готово) | Прямые `opLoadName`/`opStoreName` для identifier-assignment/update, если в функции нет `with`/direct `eval`; иначе текущий `opResolveRefName` | loop/array/property/bindings/call; убирает `TJSNameReference` | средний: порядок LHS/RHS, global/with/eval, TDZ |
| 1 (готово) | Канонический array index в `TJSValue.PropertyKey` форматировать через `IntToStr`, минуя общий `JSNumberToString`; остальные number — старый путь | array/property −15…35% | низкий: только числа 0…2^32−2 с нулевой дробной частью |
| 2 (готово) | Не создавать `arguments`, если функция его не использует: `NeedsArguments` выставляется при компиляции identifier/pattern/delete, arrows наследуют owner, direct eval/with форсируют флаг | call −20% и больше, bindings | средний: mapped params, arrows, direct eval, `arguments` как параметр |
| 3 (готово) | Inline `DebugActive` и один frame-level `try` вместо per-instruction SEH | все категории +5…10% | средний/высокий: обработка throw, finally, debug hooks |
| 4 (готово) | Прямой `TList.List^`, inline `Push`/`Pop`/`Peek`/`TJSValueList`, `IndexLowerBound` и отдельный `TJSValueStack` с явным `FUsed`; `Add`/`Delete` для VM-стека больше не используются | loop/call +10…20% | низкий/средний: буфер TList, наблюдатели не задействованы |
| 5 (проверен, отклонён) | Кэш/слоты для локальных binding-ов; direct-mapped `NameId -> TJSBinding` ухудшил `bindings` и откатан | bindings −? | высокий: with/eval/hoisting/closure |
| 6 (готово) | Прямой `PPointerList` в line lookup и inline-чтение опкода/операнда в `RunFrame` | все категории +5…15% | низкий: только неизменяемый байт-код |
| 7 (готово) | Dense-хранение элементов Array + fallback на property map | `array` +24%, `property` +15% | высокий: ES5 length/holes/descriptors |

Таблица выше — исторический порядок внедрения. Фактически выполнены также
dense Array, superinstructions, frame slots, fused slot-опкоды и MemoryLimit;
новые крупные пункты добавляются только по реальному профилю.

## Результат кандидата 0

Реализовано: `TJSFunctionProto.HasDynamicScope`; pre-scan AST находит
`with` и direct `eval` в текущей функции, не заходя в тела вложенных функций.
Без dynamic scope identifier-assignment/update компилируются через
`opLoadName`/`opStoreName`, иначе сохраняется `opResolveRefName` +
`opPutRefName`/`opPutRefKeepOld`. Добавлен регрессионный
`tests/cases/direct_store.js`.

Benchmark `bench/run_compare.py --runs 3`, median ops/s; сырой вывод —
`tmp/profile/bench_after_direct_store.md`:

| Категория | До | После | Ускорение |
|---|---:|---:|---:|
| loop | 78 769 | 262 762 | 3.34× |
| call | 30 913 | 46 196 | 1.49× |
| bindings | 11 861 | 15 004 | 1.27× |
| property | 40 689 | 90 353 | 2.22× |
| array | 36 571 | 73 728 | 2.02× |
| regexp | 22 756 | 33 606 | 1.48× |

Повторный callgrind (`cg2_*`, 200 мс): `TJSNameReference` отсутствует во
всех шести профилях. Оставшиеся inclusive-доли: `PropertyKey` — 47.44% в
`array` и 36.58% в `property`; `MakeArguments` — 39.23% в `call` и 9.30% в
`bindings`; SEH — 12.70% в `loop`, 10.65% в `call`, 11.57% в `bindings`,
8.06% в `property`, 7.21% в `array`, 9.55% в `regexp`. Абсолютные Ir за
фиксированные 200 мс не сравниваются напрямую: изменилось число итераций.

Проверки: `./compile.sh`, `./tests/run_tests.sh`, Test262
8087/8087 файлов и 15269/15269 запусков.

## Повторный perf после кандидата 0

`tmp/profile/bin/JScript-fp` пересобран с `-OoSTACKFRAME`; полный
`bench/bench.js` и категорийные `prof2_*` сняты в `perf3_*`. Kernel-символы
недоступны (`kptr_restrict`), но пользовательские символы CorvusJS разрешаются.

`perf stat` на полном benchmark, один запуск:

| Metric | До | После кандидата 0 | Финал |
|---|---:|---:|---:|
| task-clock | 4.94 s | 4.66 s | 4.57 s |
| cycles | 14.89 B | 14.05 B | 13.65 B |
| instructions | 23.36 B | 24.19 B | 24.12 B |
| IPC | 1.57 | 1.72 | 1.77 |
| cache-references | 285.56 M | 173.62 M | 240.74 M |
| cache-misses | 127.13 M (44.52%) | 55.94 M (32.22%) | 27.69 M (11.50%) |

`instructions` нельзя сравнивать напрямую: benchmark завершается по времени,
поэтому более быстрый код успевает выполнить больше итераций. Содержательны
рост IPC (1.57→1.77) и падение cache-misses (127.1M→27.69M,
44.52%→11.50%): оптимизации убрали `TJSNameReference`, дорогой числовой
`PropertyKey`, лишние `arguments`, часть SEH, накладные расходы `TList`,
строковый доступ к элементам Array, часть dispatch-ов через fused-опкоды и
создание локальных env/binding-ов.

Категорийный perf, inclusive-доля cycles:

| Категория | `RunFrame` | `MakeArguments` | `PropertyKey` | `Debug*` | `SYSGETMEM_FIXED` |
|---|---:|---:|---:|---:|---:|
| loop | 21.74% | — | — | 5.89% | — |
| call | 6.58% | 33.76% | — | 1.01% | 13.31% |
| bindings | 18.41% | 8.45% | — | 3.78% | 4.75% |
| property | 15.30% | — | 31.71% | 4.11% | 0.57% |
| array | 11.20% | — | 47.93% | 2.41% | 1.56% |
| regexp | 4.83% | — | — | 1.70% | 7.56% |

`Debug*` — сумма `DebugActive` и `DebugCheckInstruction`. `TJSNameReference`
не встречается ни в одном профиле. Главные оставшиеся цели: `PropertyKey`
(47.93% в `array`, 31.71% в `property`), `MakeArguments` (33.76% в `call`),
`RunFrame`/SEH/`Debug*` и стоимость `TList`/`TFPLIST` в `loop`/`bindings`.

Артефакты: `tmp/profile/perf_stat_after_direct.txt`,
`tmp/profile/perf_stat_final.txt`, `tmp/profile/perf3_full_*`,
`tmp/profile/perf3_<cat>_*`, `tmp/profile/callgrind3_*`,
`tmp/profile/cg3_*`.

## Результат кандидата 1

`TJSValue.PropertyKey` для числа, которое является каноническим array index
(целое `0…2^32−2`, включая `-0`), формирует десятичную строку через
`IntToStr`, не вызывая общий `JSNumberToString`. Для дробных, отрицательных,
`NaN`/`Infinity` и чисел вне диапазона сохранён старый путь. Добавлен
`tests/cases/numeric_keys.js`: `-0`, `1.0`, `1.5`, `-1`, `4294967295`,
`NaN`, `Infinity`, accessor на индексе.

CorvusJS-only benchmark, median ops/s; сырой вывод —
`tmp/profile/bench_after_numeric_key.md`:

| Категория | После кандидата 0 | После кандидата 1 | Прирост |
|---|---:|---:|---:|
| property | 90 353 | 126 517 | 1.40× |
| array | 73 728 | 139 109 | 1.89× |
| loop | 262 762 | 268 849 | 1.02× |
| call | 46 196 | 46 023 | 1.00× |
| bindings | 15 004 | 14 895 | 0.99× |
| regexp | 33 606 | 33 606 | 1.00× |

От исходного baseline: `array` 3.80×, `property` 3.11×, `loop` 3.41×.
Повторный callgrind: `PropertyKey` упал с 47.44% до 5.85% в `array` и с
36.58% до 5.66% в `property` (inclusive Ir). Perf cycles: `PropertyKey` —
0.26% в `array` и 1.22% в `property`. После оптимизации в `array`/`property`
доминируют `RunFrame` (18.96%/22.05%), `TList`/`TFPLIST`,
`ReadOp`/`LineIndexForPC`, `Debug*` и SEH.

Проверки: `./tests/run_tests.sh`, Test262 8087/8087 файлов и 15269/15269
запусков. Артефакты: `tmp/profile/callgrind4_*`, `cg4_*`,
`perf4_*`, `bench_after_numeric_key.md`.

## Результат кандидата 2

`TJSFunctionProto.NeedsArguments` выставляется при компиляции любого
обращения к identifier `arguments` (включая `typeof`, assignment/update,
destructuring, `delete`, `for-in`); arrow-функции наследуют owner внешней
non-arrow функции, direct `eval`/`with` форсируют флаг. VM создаёт
`TJSArguments` только при `NeedsArguments`; при активном отладчике объект
создаётся всегда, чтобы `DebugLocalValue`/`DebugEvaluate` видели `arguments`
в кадре. Если параметр назван `arguments`, объект не создаётся. Добавлен
`tests/cases/lazy_arguments.js`: direct eval, arrow capture, nested function,
eval в arrow, присваивание, параметр `arguments`, with и `typeof`.

CorvusJS-only benchmark, median ops/s; сырой вывод —
`tmp/profile/bench_after_lazy_arguments.md`:

| Категория | После кандидата 1 | После кандидата 2 | Прирост |
|---|---:|---:|---:|
| call | 46 023 | 167 494 | 3.64× |
| bindings | 14 895 | 20 480 | 1.38× |
| loop | 268 849 | 273 067 | 1.02× |
| property | 126 517 | 128 502 | 1.02× |
| array | 139 109 | 139 636 | 1.00× |
| regexp | 33 606 | 35 860 | 1.07× |

От исходного baseline: `call` 5.42×, `bindings` 1.73×, `loop` 3.47×,
`property` 3.16×, `array` 3.82×, `regexp` 1.58×. Callgrind: `MakeArguments`
исчез из профилей `call`/`bindings`; inclusive Ir `call` 492.9M→172.1M,
`bindings` 201.4M→166.7M (абсолютные Ir за фиксированное время сравнивать
нельзя, но исчезновение функции однозначно). В perf по `call`/`bindings`
теперь доминируют `RunFrame` (23.75%/22.19%), SEH, `Debug*` (около 4.5%),
`TList`/`TFPLIST`, `LineIndexForPC`/`ReadOp`.

Проверки: `./tests/run_tests.sh`, Test262 8087/8087 файлов и 15269/15269
запусков. Артефакты: `tmp/profile/callgrind5_*`, `cg5_*`, `perf5_*`,
`bench_after_lazy_arguments.md`.

## Кандидат 3: inline DebugActive

`RunFrame` больше не вызывает `DebugActive` на каждой инструкции: проверка
`FDebugger <> nil/Enabled/Suppress/Paused` инлайнится, а
`DebugCheckInstruction` вызывается только при активном отладчике. Поведение
debug hooks не изменилось; `debug_cli` и `debug_test` зелёные.

CorvusJS-only benchmark, median ops/s; сырой вывод —
`tmp/profile/bench_after_debug_inline.md`:

| Категория | После кандидата 2 | После inline DebugActive | Прирост |
|---|---:|---:|---:|
| loop | 273 067 | 298 176 | 1.09× |
| call | 167 494 | 182 721 | 1.09× |
| bindings | 20 480 | 21 914 | 1.07× |
| property | 128 502 | 140 702 | 1.10× |
| array | 139 636 | 152 596 | 1.09× |
| regexp | 35 860 | 36 849 | 1.03× |

От исходного baseline: `loop` 3.79×, `call` 5.91×, `bindings` 1.85×,
`property` 3.46×, `array` 4.17×, `regexp` 1.62×. В perf `DebugActive`
почти исчез (0.25% в `call`, ниже порога в остальных). Главным остаётся
`RunFrame` (19–25%), а также SEH, `TList`/`TFPLIST`,
`ReadOp`/`LineIndexForPC`.

## Кандидат 3, часть 2: frame-level SEH

Per-instruction `try` заменён одним `try` вокруг серии инструкций. Исключение
ловится только при `InOpcode=True`; подготовка инструкции (debug/budget)
по-прежнему не перехватывается JS-обработчиком текущего кадра. По текущему
`PC` находится `TJSHandler`, стек/окружения очищаются как раньше.

Benchmark после frame-level SEH (`tmp/profile/bench_after_frame_seh.md`):
`loop` 308 825, `call` 191 253, `bindings` 22 756, `property` 144 000,
`array` 160 000, `regexp` 36 427 ops/s — ещё +2…5% к inline DebugActive.
Callgrind SEH снизился примерно с 10–13% до 5–8% inclusive Ir.
`run_tests.sh`, `finally.js`, `errors.js`, debug-тесты и Test262 зелёные.

## TList accessors, line lookup и декодирование

- `TJSValueList`, `TJSStringList`, `TJSBindingList`, `TJSPropertyList`,
  `TJSConstantList`, `TJSLineList`, `TJSHandlerList` читают элементы через
  `List^[i]`, без `Items`/`CheckIndex`/`Get` на каждом обращении.
- `TJSChunk.LineIndexForPC` берёт `PPointerList` один раз на бинарный поиск;
  `LineForPC`/`LineRangeForPC` используют тот же прямой доступ.
- `RunFrame` кэширует `Code.Memory`/`Code.Size` и читает опкод/операнд
  напрямую, не вызывая `ReadOp`/`ReadOperand` на каждой инструкции.

CorvusJS-only benchmark, median ops/s:

| Категория | После frame SEH | + прямой TList | + line lookup | + inline decode | + inline VM | + TJSValueStack | + FData/hint/inline stack |
|---|---:|---:|---:|---:|---:|---:|---:|
| loop | 308 825 | 357 587 | 370 898 | 407 968 | 440 606 | 522 199 | 566 640 |
| call | 191 253 | 213 175 | 213 970 | 227 556 | 239 066 | 260 064 | 277 418 |
| bindings | 22 756 | 24 836 | 26 308 | 27 783 | 30 598 | 35 860 | 38 000 |
| property | 144 000 | 164 782 | 174 636 | 181 169 | 195 048 | 227 556 | 245 760 |
| array | 160 000 | 176 000 | 190 512 | 200 000 | 208 816 | 243 810 | 264 000 |
| regexp | 36 427 | 36 141 | 36 717 | 39 385 | 39 537 | 40 157 | 41 195 |

Сырые выводы: `bench_after_list_direct.md`, `bench_after_lineindex.md`,
`bench_after_decode.md`, `bench_inline_test.md`, `bench_valuestack_test.md`,
`bench_stackinline_test2.md`. `TJSValueStack` кэширует `PPointerList`,
line lookup использует hint + кэш `FLineData`, stack-методы inline. От
исходного baseline итог: `loop` 7.19×, `call` 8.97×, `bindings` 3.20×,
`property` 6.04×, `array` 7.22×, `regexp` 1.81×. Финальный `perf stat`:
IPC 1.57→1.74, cache-misses 127.1M→26.1M (44.52%→12.50%).

Проверки: `./tests/run_tests.sh`, Test262 8087/8087 файлов и 15269/15269
запусков. Артефакты: `tmp/profile/perf_stat_final2.txt`,
`bench_stackinline_test2.md`, `perf9_*`, `callgrind6_*`, `cg6_*`.

## Dense elements Array

`TJSArray` получил dense-хранилище с fallback на property map:

- `FDense`/`FElements`; `nil` означает hole, `length` остаётся отдельным.
- `GetIndex/PutIndex` обслуживают числовые ключи, VM использует их из
  `opGetPropDyn`/`opPutPropDyn` без строкового `PropertyKey`.
- `Properties` стал getter-ом; `GetOwnProperty`/`DefineDataProperty`/
  `DefineAccessorProperty` — virtual. Инспекция/descriptors/keys/for-in/
  freeze/seal materialize-ят dense в `TJSPropertyMap`.
- Dense→sparse fallback: большие индексы, non-extensible создание новых
  элементов, defineProperty/accessor, materialize при инспекции.
- `TJSArguments` принудительно sparse и переопределяет `GetIndex/PutIndex`.
- `TraceChildren` трассирует dense-элементы, `Destroy` освобождает список.

Benchmark CorvusJS-only (`tmp/profile/bench_dense1_5.md`):

| Категория | До dense | После dense | Прирост |
|---|---:|---:|---:|
| loop | 550 451 | 550 451 | 1.00× |
| call | 278 528 | 278 528 | 1.00× |
| bindings | 37 560 | 37 560 | 1.00× |
| property | 242 846 | 284 444 | 1.17× |
| array | 256 000 | 327 680 | 1.28× |
| regexp | 39 385 | 40 315 | 1.02× |

От исходного baseline итог: `loop` 6.99×, `call` 9.01×, `bindings` 3.17×,
`property` 6.99×, `array` 8.96×, `regexp` 1.77×. Финальный `perf stat`:
IPC 1.57→1.76, cache-misses 127.1M→19.5M (44.52%→10.49%).

Проверки: `./tests/run_tests.sh`, `tests/cases/dense_array.js`, Test262
8087/8087 файлов и 15269/15269 запусков. Артефакты:
`tmp/profile/perf_stat_dense.txt`, `bench_dense1_5.md`.

## Superinstructions: пилот

Формат оставлен 5-байтовым. Добавлены первые fused-опкоды:

- `opPreIncName`/`opPreDecName`/`opPostIncName`/`opPostDecName`;
- `opBitAndConst`/`opBitOrConst`.

`CompileUpdate` для identifier без `with`/direct eval эмитит один update-opcode
вместо цепочки `load_name/pos/dup/inc/store_name/pop`. `CompileBinary` для
`&`/`|` с числовым литералом использует const-opcode без `load_const`.
Dynamic scope, ToNumber/ToInt32, strict/global errors и `arguments`
сохранены; проверено `tests/cases/superinstructions.js`.

Benchmark CorvusJS-only (`tmp/profile/bench_super1_5.md`):

| Категория | До super | После super | Прирост |
|---|---:|---:|---:|
| loop | 550 451 | 650 159 | 1.18× |
| call | 278 528 | 290 268 | 1.04× |
| bindings | 37 560 | 37 852 | 1.01× |
| property | 284 444 | 315 700 | 1.11× |
| array | 327 680 | 367 171 | 1.12× |
| regexp | 40 315 | 40 635 | 1.01× |

От исходного baseline: `loop` 8.25×, `call` 9.39×, `bindings` 3.19×,
`property` 7.76×, `array` 10.04×, `regexp` 1.79×. `perf stat`: IPC 1.57→1.78,
cache-misses 127.1M→21.9M (44.52%→10.93%).

Повторный opcode-профиль показывает следующие цели:
- `load_name + load_name` — 14–23% пар;
- `load_name + bit_and_const` — 11–13%;
- `lt + jump_if_false` и `load_name + lt`;
- `store_name + set_completion`;
- `post_inc_name + pop`.

Проверки: `./tests/run_tests.sh`, `tests/cases/superinstructions.js`,
Test262 8087/8087 и 15269/15269. Артефакты: `opprof2_*`,
`bench_super1_5.md`, `perf_stat_super1.txt`.

## Frame slots для locals/params

Для функций без замыканий, `with`/direct eval, `arguments`, lexical
declarations, try/catch, for-in и destructuring локальные/параметры
хранятся в `TJSFrame.Slots`, а не в `TJSEnv`/`TJSBinding`:

- `TJSFunctionProto.UseLocalSlots`, `SlotNames`, `SlotNameIds`;
- `TJSFrame.Slots: TJSValueList`; nil = undefined;
- `opLoadSlot`/`opStoreSlot` и fused `opPre/PostInc/DecSlot`;
- `CallFunction` для slot-функции не создаёт локальный env;
- GC трассирует slots, debug-компиляция с включённым отладчиком
  консервативно отключает slots.

Benchmark CorvusJS-only (`tmp/profile/bench_slots1_5.md`):

| Категория | До slots | После slots | Прирост |
|---|---:|---:|---:|
| loop | 650 159 | 838 551 | 1.29× |
| call | 290 268 | 406 349 | 1.40× |
| bindings | 37 852 | 91 429 | 2.42× |
| property | 315 700 | 369 443 | 1.17× |
| array | 367 171 | 427 339 | 1.16× |
| regexp | 40 635 | 39 844 | 0.98× |

Application benchmark: `18.8 → 27.0` ticks/s. От исходного baseline:
`loop` 10.65×, `call` 13.14×, `bindings` 7.71×, `property` 9.08×,
`array` 11.69×, `regexp` 1.75×. `perf stat`: IPC 1.57→1.80,
cache-misses 127.1M→17.35M (44.52%→7.88%).

Проверки: `./tests/run_tests.sh`, `tests/cases/local_slots.js`, Test262
8087/8087 и 15269/15269. Артефакты: `bench_slots1_5.md`,
`app_bench_slots1.md`, `perf_stat_slots1.txt`, `opprof3_*`.

## Fused slot-опкоды

По данным `opprof3_*` добавлены:
- `opLoadSlot2` — два slot-индекса упакованы в int32;
- `opStoreSlotPop`, `opStoreSlotConstPop` и `opStoreSlotCompletion`;
- `opAddSlot`/`opAddSlot2`, `opBitAndConstSlot`/`opBitOrConstSlot`.

`CompileStatement` для `var x = <literal>` эмитит один
`opStoreSlotConstPop` вместо `load_const/store_slot/pop`. `CompileBinary`
использует slot-опкоды, когда правая или обе стороны — локальные слоты.
Fallback остаётся для остальных выражений.

Benchmark CorvusJS-only (`tmp/profile/bench_slotfuse1_5.md`):

| Категория | До fused slot | После fused slot | Прирост |
|---|---:|---:|---:|
| loop | 838 551 | 861 460 | 1.03× |
| call | 406 349 | 425 354 | 1.05× |
| bindings | 91 429 | 120 832 | 1.32× |
| property | 369 443 | 387 024 | 1.05× |
| array | 427 339 | 456 924 | 1.07× |
| regexp | 39 844 | 39 537 | 0.99× |

Application: `27.0 → 27.1` ticks/s. От исходного baseline: `loop` 10.94×,
`call` 13.76×, `bindings` 10.19×, `property` 9.51×, `array` 12.49×,
`regexp` 1.74×. `perf stat`: IPC 1.57→1.77, cache-misses
127.1M→22.66M (44.52%→9.20%).

Проверки: `run_tests.sh`, `local_slots.js`, `superinstructions.js`, Test262
8087/8087 и 15269/15269. Артефакты: `bench_slotfuse1_5.md`,
`app_bench_slotfuse1.md`, `perf_stat_slotfuse1.txt`.

## Лимит памяти

`TJSEngine.MemoryLimit`/`MemoryUsed`/`PeakMemory` и
`EJSMemoryLimitExceeded`; `TJSHeap` учитывает values/strings/env/bindings/
свойства/dense-слоты. Лимит per-engine, 0 = без лимита; JS `catch` исключение
не перехватывает. Добавлен `tests/memory_test.lpr`; артефакт
`tmp/profile/perf_stat_memlimit.txt`.

Цена всегда включённого учёта:

| Категория | До лимита | С лимитом |
|---|---:|---:|
| loop | 861 460 | 806 299 |
| call | 425 354 | 417 631 |
| bindings | 120 832 | 113 328 |
| property | 387 024 | 364 269 |
| array | 456 924 | 422 603 |
| regexp | 39 537 | 37 560 |
| application | 27.1 | 26.1 |

От исходного baseline итог: `loop` 10.24×, `call` 13.51×, `bindings` 9.55×,
`property` 8.95×, `array` 11.55×, `regexp` 1.65×. `perf stat`: IPC 1.57→1.77,
cache-misses 127.1M→27.69M (44.52%→11.50%). Это осознанный trade-off:
несколько процентов производительности за защиту host-процесса от утечки
памяти скриптом.

## Следующие шаги

1. Завершить консолидацию: финальные тесты/Test262/release и документация.
2. Новые крупные оптимизации — только по реальному профилю FPC-приложения;
   без синтетических экспериментов над ISA/GC.
3. После любого изменения: `./compile.sh`, `./tests/run_tests.sh`,
   `python3 bench/run_compare.py --runs 3`, Test262.

## Журнал

- 2026-12-13: создан журнал; снят общий `perf stat` и `perf record`;
  зафиксирован top self-time. Собран `JScript-fp` с frame pointer и сняты
  первые категорийные профили.
- 2026-12-13: обнаружено загрязнение `prof_<cat>.js` общим setup
  `propertyObject`/`propertyArray`; старые цифры исключены из выводов.
  Пересняты чистые `prof2_*` (3 замера, `JScript-fp`) и `cg2_*`
  (callgrind, обычный `JScript`).
- 2026-12-13: чистый callgrind показал `TJSNameReference` 36.99% в `loop`,
  29.97% `PropertyKey` в `array`, 27.49% `MakeArguments` в `call`, SEH
  8.52–11.48% во всех категориях. Выбран кандидат 0 — direct binding stores
  с per-function флагом `with`/direct `eval`.
- 2026-12-13: кандидат 0 реализован (`HasDynamicScope` + AST pre-scan,
  `opLoadName`/`opStoreName`). Benchmark: loop 3.34×, property 2.22×,
  array 2.02×, call 1.49×, regexp 1.48×, bindings 1.27×. В повторном
  callgrind `TJSNameReference` отсутствует. Тесты и Test262 зелёные.
- 2026-12-13: пересобраны `JScript-fp` и снят повторный perf. `perf stat`:
  IPC 1.57→1.72, cache-references 285.6M→173.6M, cache-misses
  127.1M→55.9M (44.52%→32.22%). В категорийном perf остались `PropertyKey`
  47.93% (`array`) / 31.71% (`property`), `MakeArguments` 33.76% (`call`),
  `RunFrame`/SEH/`Debug*` и `TList`/`TFPLIST`.
- 2026-12-13: кандидат 1 реализован: канонический array index в
  `TJSValue.PropertyKey` идёт через `IntToStr`; остальные числа — через
  `JSNumberToString`. `PropertyKey` в callgrind упал до 5.85% (`array`) и
  5.66% (`property`); benchmark: `array` +89%, `property` +40%, от baseline
  `array` 3.80×, `property` 3.11×. Тесты и Test262 зелёные.
- 2026-12-13: кандидат 2 реализован: `NeedsArguments`, owner для arrows,
  отладочное форсирование и direct eval/with. `MakeArguments` исчез из
  `call`/`bindings`; benchmark `call` 46 023→167 494 (3.64×), `bindings`
  14 895→20 480 (1.38×), от baseline `call` 5.42×. Тесты и Test262 зелёные.
- 2026-12-13: inline `DebugActive` в `RunFrame`: проверка полей вместо
  вызова на каждой инструкции. Benchmark +7–10% во всех категориях, кроме
  `regexp` (+3%); `DebugActive` в perf почти исчез. От baseline: `loop`
  3.79×, `call` 5.91×, `array` 4.17×. Тесты и Test262 зелёные. Остался
  per-instruction SEH.
- 2026-12-13: frame-level SEH: один `try` вокруг серии инструкций вместо
  per-instruction; `InOpcode` сохраняет семантику debug/budget. Benchmark
  +2…5%; callgrind SEH 10–13%→5–8%. Тесты/Test262 зелёные.
- 2026-12-13: прямой `TList.List^` в hot accessors, `PPointerList` в line
  lookup и inline-чтение опкода/операнда в `RunFrame`. Итог от baseline:
  `loop` 5.18×, `call` 7.36×, `bindings` 2.34×, `property` 4.45×, `array`
  5.47×, `regexp` 1.73×. Тесты/Test262 зелёные.
- 2026-12-13: inline `TJSVM.Push/Pop/Peek`, `TJSValueList` accessors и
  прямой `PPointerList` в `TJSBindingList.IndexLowerBound`. Benchmark +3…8%;
  итог от baseline: `loop` 5.55×, `call` 7.62×, `bindings` 2.58×,
  `property` 4.86×, `array` 5.71×, `regexp` 1.74×. Ручной push через
  `Count`/`Capacity` выигрыша не дал и откатан.
- 2026-12-13: `TJSValueStack` — TList-буфер с явным `FUsed`; VM больше не
  использует `Add`/`Delete`/`Notify` для операндного стека. Benchmark
  +9…18% (кроме `regexp` +1.6%). Итог от baseline: `loop` 6.40×, `call`
  8.66×, `bindings` 3.07×, `property` 5.72×, `array` 6.78×, `regexp` 1.77×.
  Тесты и Test262 зелёные.
- 2026-12-13: `TJSValueStack` кэширует `PPointerList` в `FData`;
  `LineIndexForPC` получил hint по соседним записям и кэш `FLineData`;
  stack-методы помечены inline. Benchmark +1.5…6%, итог от baseline:
  `loop` 7.19×, `call` 8.97×, `bindings` 3.20×, `property` 6.04×,
  `array` 7.22×, `regexp` 1.81×. Тесты/Test262 зелёные.
- 2026-12-13: финальный `perf stat`: IPC 1.57→1.74, cache-references
  285.6M→208.7M, cache-misses 127.1M→26.1M (44.52%→12.50%). Оставшиеся
  hotspot — `RunFrame`, не-VM `TList`, GC/allocator и backtracking RegExp.
- 2026-12-13: пробный direct-mapped кэш `NameId -> TJSBinding` в
  `TJSBindingList` ухудшил `bindings` benchmark (инвалидация на Add/Remove
  дороже lookup-а) и откатан; текущий `FindById` использует sorted-index.
- 2026-12-13: dense elements Array: `FDense`/`FElements`, `GetIndex`/
  `PutIndex`, materialize при descriptors/keys/for-in/freeze/seal и fallback
  на property map. `TJSArguments` остаётся sparse. Добавлен
  `tests/cases/dense_array.js`; полный Test262 8087/8087 и 15269/15269.
- 2026-12-13: benchmark после dense: `array` 256 000→327 680 (+28%),
  `property` 242 846→284 444 (+17%), остальные без регрессии. От baseline:
  `loop` 6.99×, `call` 9.01×, `bindings` 3.17×, `property` 6.99×,
  `array` 8.96×, `regexp` 1.77×. Финальный perf: IPC 1.57→1.76,
  cache-misses 44.52%→10.49%.
- 2026-12-13: добавлен опкодный профилировщик `JS_OP_PROFILE` и
  `bench/op_profile_report.py`; собраны категорийные opcode/pair-профили.
  Явные кандидаты для superinstructions: `load_name+load_name`,
  `load_name+load_const`, `load_const+bit_and`, update-последовательности и
  `store_name+pop/set_completion`.
- 2026-12-13: пилот superinstructions: `opPre/PostInc/DecName` и
  `opBitAnd/OrConst` в формате 5 байт. Benchmark: `loop` +18%, `property`
  +11%, `array` +12%, остальные +1…4%. От baseline `loop` 8.25×,
  `array` 10.04×; perf IPC 1.78, cache-misses 10.93%. Профиль обновлён,
  следующие цели — fused `load_name+load_name`, `load_name+bit_and_const`,
  compare+jump и `store_name+set_completion`.
- 2026-12-13: frame slots для locals/params: `UseLocalSlots`, `SlotNames`,
  `TJSFrame.Slots`, `opLoad/StoreSlot` и fused slot update. Slot-функции
  больше не создают локальный env/binding. Benchmark `loop` +29%, `call`
  +40%, `bindings` +141%, `property` +17%, `array` +16%; application
  `18.8→27.0`. От baseline `loop` 10.65×, `bindings` 7.71×,
  `array` 11.69×; perf IPC 1.80, cache-misses 7.88%.
- 2026-12-13: fused slot-опкоды: `load_slot2`, `store_slot_pop`,
  `store_slot_const_pop`, `store_slot_completion`, `add_slot`, `add_slot2`,
  `bit_and/or_const_slot`. Benchmark `bindings` 91 429→120 832 (+32%),
  `call` +5%, `loop` +3%; app 27.0→27.1. Fused compare+jump проверен, дал
  нестабильный/худший application-результат и откатан. Тесты/Test262 зелёные.
- 2026-12-13: добавлен MemoryLimit/MemoryUsed/PeakMemory и
  EJSMemoryLimitExceeded; учёт values/strings/env/bindings/свойств/dense.
  Allocation-heavy benchmark замедлился на 4…6%, но скрипт больше не может
  бесконечно наращивать JS-heap. memory_test, run_tests и Test262 зелёные.
- 2026-12-18: этап крупных оптимизаций заморожен до завершения roadmap
  (Waves 0/1, ASY-1…ASY-4, MOD-1/MOD-2/MOD-3 закрыты; ближайший малый этап —
  BIN-1 (typed arrays), затем крупные `Proxy`/typed arrays/BigInt/
  `Intl`; блокеры — `ARCHITECTURE.md` §24.10).
- 2026-12-20 (историческая запись; R-1 тогда был отложен): BIN-4 (BigInt), BIN-1 (ArrayBuffer/DataView/typed arrays) и
  BIN-6/BIN-5/BIN-2 (base64/hex, Float16, resizable buffers), ядро Proxy и
  HOST-4 (`WeakRef`/`FinalizationRegistry`), F12 (host worker runtime) и
  BIN-3 (fixed-length SAB/Atomics) и HOST-1/HOST-3 (Intl/normalize)
  реализованы; этап B закрыт, следующий трек — R-1/оптимизации; общий порядок — §24.10.
  Известный на тот момент robustness-долг RegExp: continuation-матчер рекурсивен и на
  subject в миллионы code units (`+`/`*`) может переполнять стек; тяжёлые
  generated property-тесты Test262 (`Any`/`Assigned`/`Script_*`) поэтому не
  входят в курируемый прогон. Переработка R-1 отложена; она требует анализа
  вариантов (explicit-stack, сегментация/лимит рекурсии, bytecode-VM и др.)
  и выбора быстродействующей правки без ошибок/регрессий, и per-engine
  лимиты (`ARCHITECTURE.md` §24.5). Текущие benchmark-числа не менялись.
  **Актуально:** R-1a/R-1b закрыты по ALG-3 (2026-12-22, `ARCHITECTURE.md`
  §24.10.1b); эта запись сохранена как история.

- 2026-12-21 (историческая запись): W3-0 закрыт, функциональные прогоны: ES5.1 8087/8087
  (15269/15269), supported-subset 6604/6604 (13031/13031), локальные тесты
  зелёные. R-1: простые кванторы обрабатываются итеративно, сложные
  grouped-паттерны защищены per-match RangeError; на тот момент полная
  explicit-stack переработка оставалась отдельным spike. Benchmark-числа не
  пересчитывались. **Актуально:** R-1a/R-1b закрыты 2026-12-22 по ALG-3
  (`ARCHITECTURE.md` §24.10.1b).
