# Производительность поиска binding-ов

Статус: **реализовано и проверено**. `NameId`, инкрементальный sorted-index,
единый lookup и Reference-кэш внедрены; Test262 — 8087/8087 файлов,
15269/15269 запусков. Документ фиксирует измерения до/после, принятые решения
и оставшиеся ограничения.

Актуальное дополнение: для простых функций без замыканий/`with`/direct eval/
`arguments` локальные переменные и параметры теперь хранятся в
`TJSFrame.Slots` (`§15.53` ARCHITECTURE), и локальный `TJSEnv` не создаётся.
Этот документ описывает оставшиеся env-based пути: замыкания, eval/with,
global-object и сложные функции.

## 1. Что было до оптимизации

- `TJSBindingList` — наследник `TList` с линейным поиском по `UnicodeString`;
- `TJSEnv.ResolveBinding` шёл по цепочке окружений и вызывал `HasOwnBinding`;
- `GetBindingValue`/`SetMutableBinding`/`InitializeBinding` после
  `ResolveBinding` повторно вызывали `FBindings.Find`;
- compound/simple assignment через `TJSNameReference` также повторно искал
  binding при `GetRefValue`/`PutRefName`;
- `TJSPropertyMap` уже использовал hash, но bindings — нет;
- `TJSChunk.AddName` дедуплицировал имена линейно и хранил только строку.

## 2. Что реализовано

- `TJSHeap.Names` — per-heap `TJSNameTable`:
  - `UnicodeString -> NameId` через hash-таблицу (16 buckets, load factor 2.0);
  - `NameId -> UnicodeString`;
  - `NameId` начинается с 1 и уникален в пределах heap.
- `TJSConstant` (ckName) хранит `NameId` и текст имени; hot lookup идёт по
  `NameId`, текст остаётся для debug, `with`, global-object и ошибок.
- `TJSBinding` хранит `NameId`.
- `TJSBindingList`:
  - `FOrder` — исходный порядок для `BindingAt`, debug и GC;
  - `FIndex` — те же binding-и, отсортированные по `NameId`;
  - при `N < 8` поиск линейный по `NameId`;
  - при достижении порога строится индекс, далее `AddBinding` вставляет в
    отсортированный индекс;
  - `FindById` — binary search; строковый `Find` оставлен для не-hot путей.
- `TJSEnv.ResolveBindingEx` возвращает env и найденный `TJSBinding`; hot-опкоды
  `LOAD_NAME`/`STORE_NAME`/`DECLARE_*`/`INITIALIZE_NAME`/`DELETE_NAME`/
  `TYPEOF_NAME` используют `NameId` и не делают повторный `Find`.
- `TJSNameReference` кэширует `RefBinding` и `TJSEnv.Version`. `Add`/`delete`
  binding-а увеличивают версию, поэтому stale-указатель не используется.
- `TJSFunctionProto.ParamNameIds` позволяет связывать параметры по `NameId` без
  повторного интернирования на каждом вызове.
- `TJSArguments` хранит `NameId` для mapped-параметров.
- Строковые обёртки `TJSEnv` остались для debug, `with`, direct `eval`,
  global-object и named function expression; они интернируют имя и переходят на
  `NameId`-путь.

## 3. Методика измерений

- benchmark: `tests/bench_bindings.lpr`;
- сборка: `fpc -MObjFPC -O1 -Fu./src -FE./tmp -o./tmp/bench_bindings ./tests/bench_bindings.lpr`;
- запуск: `taskset -c 2 ./tmp/bench_bindings`;
- 5 прогонов, в таблицах — median;
- каждый замер авто-калибруется чанками до ~100 мс;
- `GetTickCount64`, поэтому измеряются интервалы не короче 100 мс;
- в синтетических env-замерах `TJSHeap.AutoGC=False`, значения —
  `Heap.Undefined`;
- JS-level baseline (`read/readwrite/sum`) запускается отдельно:
  `./tmp/bench_bindings js`.

Разброс между прогонами на больших линейных вариантах достигал ~20–30%;
относительные выводы устойчивы.

## 4. Синтетическое сравнение структур (до внедрения)

Lookup последнего имени, ns/op, median:

| N | linear_name | linear_id | sorted_id | insert_sorted_id | hash_id |
|---:|---:|---:|---:|---:|---:|
| 8 | 117.7 | 62.9 | 33.8 | 34.4 | 31.4 |
| 16 | 183.6 | 102.0 | 40.2 | 40.6 | 31.8 |
| 32 | 384.6 | 192.3 | 48.5 | 44.8 | 40.2 |
| 64 | 815.4 | 360.7 | 53.2 | 52.6 | 40.5 |
| 128 | 1362.5 | 680.0 | 59.2 | 59.5 | 40.6 |
| 256 | 3366.7 | 1325.0 | 75.8 | 61.4 | 40.6 |

Выводы:

- `NameId` без индекса даёт только ~2–2.5x;
- индекс по `NameId` убирает зависимость от `N`;
- hash быстрее в lookup, но дороже в построении на больших `N`;
- инкрементальный sorted-index — лучший компромисс по простоте, памяти и
  масштабированию;
- ленивый sorted-index не подходит: `CreateMutableBinding` вызывает `Find`
  перед каждым `Add`, и ленивая перестройка была бы слишком дорогой.

## 5. Результат после внедрения

### 5.1. Lookup

ns/op, median, hit, последнее имя:

| N | binding_list (string) | binding_list_id | env_has | env_resolve | env_get | env_set |
|---:|---:|---:|---:|---:|---:|---:|
| 8 | 132.9 | 36.6 | 47.4 | 67.1 | 100.0 | 97.1 |
| 16 | 232.6 | 43.9 | 52.4 | 73.0 | 106.4 | 104.2 |
| 32 | 433.3 | 48.3 | 59.9 | 79.4 | 111.1 | 111.1 |
| 64 | 833.3 | 54.6 | 65.4 | 84.8 | 116.3 | 116.3 |
| 128 | 1400.0 | 61.4 | 73.5 | 91.7 | 122.0 | 121.7 |
| 256 | 3325.0 | 68.5 | 78.1 | 96.2 | 128.2 | 128.2 |

Для сравнения: до внедрения `env_get` на `N=256` был ~7250 ns,
`env_resolve` — ~3867 ns. Сейчас `env_get` — ~128 ns, то есть ускорение
примерно в 56 раз.

`env_get` немного дороже `env_resolve` из-за обёртки `GetBindingValueId`,
проверки `Initialized` и `NameForId`; повторного линейного `Find` больше нет.

### 5.2. Построение окружения

ns на одно построение, median:

| N | binding_list | env_id | env_name |
|---:|---:|---:|---:|
| 8 | 3546.1 | 2439.0 | 4950.5 |
| 16 | 6756.8 | 4444.4 | 9090.9 |
| 32 | 13698.6 | 8771.9 | 17543.9 |
| 64 | 25500.0 | 17241.4 | 37407.4 |
| 128 | 52000.0 | 35172.4 | 72142.9 |
| 256 | 107000.0 | 72142.9 | 155714.3 |

`env_id` использует предварительно интернированные `NameId`; `env_name` —
строковую обёртку `CreateMutableBinding` (named function expression и
динамические пути). До внедрения реальный env на `N=256` строился за
~655000 ns; теперь `env_id` — ~72143 ns, ускорение ~9x.

### 5.3. «Вызов»: построить env и сделать 100 lookup-ов

ns на вызов, median:

| N | env_get | linear_id | sorted_id | insert_sorted_id | hash_id |
|---:|---:|---:|---:|---:|---:|
| 8 | 12658 | 7663 | 7018 | 6623 | 9302 |
| 16 | 14706 | 15504 | 10582 | 10471 | 12903 |
| 32 | 20202 | 39216 | 28986 | 28169 | 19231 |
| 64 | 29851 | 66667 | 42083 | 42083 | 38113 |
| 128 | 49268 | 118824 | 67333 | 66667 | 75556 |
| 256 | 84167 | 224444 | 116667 | 120000 | 150000 |

До внедрения `env_get` при 100 lookup-ах на `N=256` стоил ~1.31 ms; сейчас
~84.2 мкс, ускорение ~15.6x. Для очень коротких функций с одним lookup-ом
`env_id` всё ещё включает стоимость построения окружения, но и она снизилась.

### 5.4. Глубина цепочки окружений

`N=32`, искомое имя — первое в корневом env, цепочка пустых env, ns/op:

| depth | env_resolve | env_get | env_set |
|---:|---:|---:|---:|
| 1 | 82.6 | 113.6 | 111.1 |
| 2 | 89.3 | 118.8 | 120.5 |
| 4 | 103.1 | 133.3 | 131.6 |
| 8 | 124.7 | 155.4 | 153.8 |

Пустое окружение в цепочке стоит примерно 6–7 ns на уровень. После
индексирования binding-ов глубина стала более заметной, но пока не является
главным ограничением.

## 6. JS-level baseline до/после

Один и тот же benchmark, `TJSEngine`, ms (median трёх прогонов после
оптимизации; до — сохранённые результаты прошлого прогона):

| N | read до | read после | readwrite до | readwrite после | sum до | sum после |
|---:|---:|---:|---:|---:|---:|---:|
| 8 | 2898 | 2430 | 1991 | 1697 | 31 | 26 |
| 16 | 2987 | 2360 | 2183 | 1712 | 52 | 37 |
| 32 | 3307 | 2335 | 2446 | 1734 | 101 | 57 |
| 64 | 4147 | 2373 | 3095 | 1724 | 264 | 114 |
| 128 | 5720 | 2445 | 4115 | 1740 | 734 | 204 |
| 256 | 9829 | 2429 | 6922 | 1753 | 2437 | 384 |

`read` и `readwrite` теперь практически не зависят от `N`; `sum` всё ещё
растёт из-за арифметики/аллокаций/VM, но на `N=256` ускорился примерно в 6.3x.

## 7. Итоговые выводы

1. Главный выигрыш дал не сам `NameId`, а **индекс по `NameId`**: линейный
   поиск по строке был реальным узким местом.
2. `TJSBindingList` с инкрементальным sorted-index:
   - lookup 37–69 ns на `N=8..256`;
   - построение env — 2.4–72 мкс;
   - сохраняет порядок binding-ов для debug/GC.
3. Удаление повторного `Find` дало независимый выигрыш для `env_get`/`env_set`.
4. Reference-кэш с версией env ускорил assignment/update без риска stale-
   указателя.
5. Hash по `NameId` остаётся более быстрым в lookup (~29–39 ns) и лучше на
   `N≈32`, но на больших `N` дороже в построении и требует buckets/resize.
   Для текущих 30–100 имён sorted-index достаточно.
6. Дерево (AVL/красно-чёрное) не понадобилось.
7. `TJSPropertyMap`, global/with и динамические property keys по-прежнему
   используют строки — это следующий отдельный кандидат на оптимизацию.

## 8. Оставшиеся ограничения и возможные следующие шаги

- Для простых функций frame slots уже обходят `TJSBindingList` при доступе к
  locals/params; env остаётся для closures/eval/with/global и сложных форм.
- `TJSBindingList.Find` по строке остаётся линейным; он используется только в
  не-hot/debug-путях.
- `env_name`-путь (строковая обёртка `CreateMutableBinding`) ещё интернирует
  имя; параметры уже переведены на `ParamNameIds`, но named function expression
  и некоторые динамические пути остаются строковыми.
- Для `N≈32` hash может быть немного быстрее; если профиль реального
  приложения покажет такие окружения в hot path, можно добавить hash-вариант
  без изменения семантики.
- Property lookup/global object/with не переведены на `NameId`.
- Для env-путей остаточная стоимость — создание `TJSBindingList`/bindings;
  для slot-функций она устранена. `TJSNameTable` хранит все имена heap-а до
  его уничтожения.
- `TJSEngine.MemoryLimit` учитывает bindings/env приблизительно; см.
  `docs/USER_API_MANUAL.md` §8.1.1.

## Приложение: воспроизведение

```sh
fpc -MObjFPC -O1 -Fu./src -FU./tests/lib -FE./tmp \
  -o./tmp/bench_bindings ./tests/bench_bindings.lpr
taskset -c 2 ./tmp/bench_bindings
taskset -c 2 ./tmp/bench_bindings js
```

Сырые результаты:
`tmp/bench_synthetic_round*.txt` (до внедрения),
`tmp/bench_final_round*.txt` (после внедрения),
`tmp/bench_js_final_*.txt` (JS-level после внедрения).
