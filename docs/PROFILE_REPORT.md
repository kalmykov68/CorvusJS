# Отчёт профилирования производительности CorvusJS

Дата: 2027-01-01. Окружение: Linux x86_64, Free Pascal 3.2.2.
Инструмент: `bench/profile_runner.lpr` (сборка с `-dJS_OP_PROFILE`).
Метод: runtime-профилировщик `TJSEngine` (`ProfilerEnabled`,
`ProfilerSampleInterval=1000`, `OnProfileSample`) + счётчики опкодов и
fallthrough-пар `TJSVM`; таймер `GetTickCount64`; GC/память — публичные
счётчики `TJSEngine` (`GCCollectionCount`, `MemoryUsed`, `PeakMemory`,
`GCLiveValueCount`). Это измерение профилированных прогонов, а не чистый
benchmark: сэмплирование и подсчёт пар добавляют накладные расходы.

## 1. Инструмент и воспроизведение

```sh
# обычная сборка (без пар опкодов)
fpc -MObjFPC -O1 -Fusrc -FU/tmp/profile/lib-normal \
  -FE/tmp/profile/bin -o/tmp/profile/bin/profile_runner \
  bench/profile_runner.lpr

# сборка со счётчиками пар опкодов
fpc -MObjFPC -O1 -dJS_OP_PROFILE -Fusrc -FU/tmp/profile/lib-opprof \
  -FE/tmp/profile/bin -o/tmp/profile/bin/profile_runner_opprof \
  bench/profile_runner.lpr

./tmp/profile/bin/profile_runner_opprof --quiet --sample-interval 1000 \
  --top 15 --label bench/bench_sm.js bench/bench_sm.js

# Test262-тест с harness:
./tmp/profile/bin/profile_runner_opprof --quiet --test262 \
  --harness tmp/profile/harnesses/<test>.js --sample-interval 1000 \
  --top 15 --label <rel-test-path> /home/andrey/PROJECTS/Test262/test/<rel-test-path>
```

`profile_runner` выводит `PROFILE_BEGIN`/`PROFILE_END`, время, опкоды,
Mops/s, GC, память, ТОП опкодов, ТОП пар (при `-dJS_OP_PROFILE`), ТОП
функций и ТОП строк. Harness исполняется с выключенным профилированием,
после чего счётчики сбрасываются; для Test262 поддерживаются host-хуки
`$262` и прокрутка deferred/async-очереди. Combined-harness собирался из
`tests/test262/harness/262.js`, `assert.js`, `sta.js` и `includes` по
YAML-метаданным теста (аналогично `tests/test262/run_full.py`).

Для Test262 использованы проходящие тесты; `staging/sm/Set/difference.js`
был исключён из таблицы, так как падает на `Test262Error` в текущем
движке, вместо него взят `staging/sm/Set/intersection.js`. В Test262
категории Promise/async/generators нет по-настоящему тяжёлых тестов —
выбраны характерные представители (4–170 мс), их hot-function проценты
при малом числе сэмплов менее устойчивы.

## 2. Сводная таблица

`wall ms` — время целевого скрипта (без harness), `Mops/s` — млн
опкодов/с в профилированном прогоне, `GC` — сборки за время скрипта.
Функции из combined-harness помечены путём harness-файла (в таблице
показано только имя функции).

| Тест | wall ms | Опкодов | Mops/s | GC | TOP-3 опкода | Горячие функции (TOP-3, %) |
|---|---:|---:|---:|---:|---|---|
| `bench/bench.js` | 4601 | 45235104 | 9.832 | 626 | `store_slot_const_pop` 14.74%, `add_slot` 13.82%, `load_name` 6.46% | `bindingTarget` 29.49%, `loopBatch` 17.12%, `propertyBatch` 16.55% |
| `bench/bench_sm.js` | 3763 | 50729516 | 13.481 | 682 | `load_slot` 10.27%, `lt` 7.71%, `bit_or_const` 7.28% | `numberBatch` 33.61%, `protoBatch` 17.07%, `ownBatch` 16.58% |
| `bench/app_bench.js` | 944 | 8042787 | 8.520 | 108 | `load_const` 13.02%, `load_slot` 11.63%, `load_undefined` 7.22% | `assetReturn` 35.46%, `scenarioRun` 27.36%, `updatePrice` 11.04% |
| `bench/orderbook_bench.js` | 36452 | 44873783 | 1.231 | 191 | `load_name` 17.86%, `set_completion` 7.79%, `load_const` 7.30% | `getBestAsk` 21.42%, `getBestBid` 18.69%, `runBenchmark` 17.83% |
| `bench/orderbook_bench_es5.js` | 10369 | 51802312 | 4.996 | 119 | `load_slot` 14.73%, `load_const` 6.03%, `set_completion` 6.01% | `script` 88.63%, `runBenchmark` 11.37% |
| `test/built-ins/RegExp/property-escapes/generated/Script_-_Han.js` | 4539 | 18944943 | 4.174 | 182 | `load_name` 35.29%, `set_completion` 11.76%, `post_inc_name` 11.76% | `buildString` 99.99%, `script` 0.01% |
| `test/built-ins/RegExp/property-escapes/generated/General_Category_-_Letter.js` | 5361 | 19012683 | 3.546 | 137 | `load_name` 35.21%, `set_completion` 11.73%, `post_inc_name` 11.72% | `buildString` 99.91%, `script` 0.09% |
| `test/staging/sm/Date/two-digit-years.js` | 3862 | 6637739 | 1.719 | 143 | `load_name` 15.76%, `add` 14.22%, `load_const` 12.19% | `script` 70.11%, `script` 29.89% |
| `test/staging/sm/Date/dst-offset-caching-1-of-8.js` | 50674 | 86019899 | 1.698 | 1063 | `load_name` 19.63%, `load_slot` 10.76%, `call` 10.76% | `tzOffsetFromUnixTimestamp` 41.41%, `script` 26.67%, `runDSTOffsetCachingTestsFraction` 20.68% |
| `test/built-ins/Array/prototype/sort/stability-2048-elements.js` | 657 | 2184255 | 3.325 | 0 | `get_slot_prop` 48.22%, `return` 24.20%, `sub` 24.11% | `script` 100.00% |
| `test/staging/sm/TypedArray/map-and-filter.js` | 414 | 1862729 | 4.499 | 0 | `load_slot` 15.72%, `load_name` 12.22%, `dup` 7.86% | `script` 15.90%, `isBoxed` 13.21%, `isPrimitiveEquatable` 8.16% |
| `test/built-ins/Map/valid-keys.js` | 10 | 10329 | 1.033 | 0 | `load_name` 16.71%, `dup` 10.93%, `set_completion` 10.20% | `script` 70.00%, `script` 30.00% |
| `test/staging/sm/Set/intersection.js` | 19 | 37211 | 1.958 | 0 | `load_name` 16.16%, `load_const` 9.25%, `load_undefined` 8.82% | `script` 37.84%, `assertSetContainsExactOrderedItems` 32.43%, `script` 10.81% |
| `test/staging/sm/generators/iteration.js` | 64 | 170461 | 2.663 | 9 | `load_name` 14.62%, `load_undefined` 12.13%, `set_completion` 10.37% | `script` 55.88%, `testThrow` 11.76%, `assertIteratorResult` 10.59% |
| `test/built-ins/Promise/allSettled/resolved-then-catch-finally.js` | 4 | 2764 | 0.691 | 0 | `load_name` 12.26%, `load_const` 10.75%, `dup` 8.90% | `script` 100.00% |
| `test/staging/sm/async-functions/await-in-arrow-parameters.js` | 19 | 15556 | 0.819 | 0 | `load_name` 18.11%, `load_undefined` 11.80%, `set_completion` 9.83% | `script` 66.67%, `assertSyntaxError` 20.00%, `assertSyntaxErrorBoth` 6.67% |
| `test/staging/sm/Proxy/ownkeys-linear.js` | 5052 | 750172 | 0.148 | 2 | `load_name` 16.00%, `load_const` 12.00%, `dup` 10.00% | `script` 68.00%, `ownKeys` 32.00% |
| `test/staging/sm/Proxy/setPrototypeOf.js` | 5 | 3169 | 0.634 | 0 | `load_name` 16.76%, `set_completion` 10.60%, `load_undefined` 9.91% | `script` 33.33%, `script` 33.33%, `getPrototypeOf` 33.33% |

## 3. ТОП пары опкодов

| Тест | TOP-3 пары опкодов |
|---|---|
| `bench/bench.js` | `store_slot_const_pop+store_slot_const_pop` 16.51%, `add_slot+add_slot` 15.44%, `pop+jump` 5.80% |
| `bench/bench_sm.js` | `load_slot2+lt` 7.17%, `pop+jump` 7.16%, `post_inc_slot+pop` 7.16% |
| `bench/app_bench.js` | `load_undefined+set_completion` 5.19%, `load_const+mul` 4.91%, `load_slot+load_const` 3.54% |
| `bench/orderbook_bench.js` | `initialize_name+load_name` 5.30%, `load_name+load_name` 5.17%, `load_undefined+set_completion` 4.90% |
| `bench/orderbook_bench_es5.js` | `load_undefined+set_completion` 4.92%, `load_slot+get_prop_dyn` 4.33%, `load_this+get_indexed_base_prop` 4.32% |
| `test/built-ins/RegExp/property-escapes/generated/Script_-_Han.js` | `load_name+load_name` 14.28%, `set_completion+load_name` 7.14%, `load_undefined+set_completion` 7.14% |
| `test/built-ins/RegExp/property-escapes/generated/General_Category_-_Letter.js` | `load_name+load_name` 14.24%, `set_completion+load_name` 7.12%, `load_undefined+set_completion` 7.11% |
| `test/staging/sm/Date/two-digit-years.js` | `load_const+add` 9.90%, `load_name+load_const` 7.69%, `add+add` 5.62% |
| `test/staging/sm/Date/dst-offset-caching-1-of-8.js` | `load_name+load_name` 9.57%, `dup+get_prop` 8.91%, `load_slot+dup` 6.36% |
| `test/built-ins/Array/prototype/sort/stability-2048-elements.js` | `get_slot_prop+get_slot_prop` 31.81%, `get_slot_prop+sub` 31.81%, `sub+return` 31.81% |
| `test/staging/sm/TypedArray/map-and-filter.js` | `dup+jump_if_true` 5.38%, `load_slot+load_slot` 5.04%, `load_slot+call` 4.21% |
| `test/built-ins/Map/valid-keys.js` | `load_undefined+set_completion` 8.25%, `load_name+dup` 7.90%, `dup+get_prop` 7.90% |
| `test/staging/sm/Set/intersection.js` | `load_name+load_name` 6.72%, `load_undefined+set_completion` 5.63%, `dup+load_const` 3.22% |
| `test/staging/sm/generators/iteration.js` | `load_undefined+set_completion` 8.07%, `dup+get_prop` 5.69%, `load_name+dup` 4.93% |
| `test/built-ins/Promise/allSettled/resolved-then-catch-finally.js` | `load_undefined+set_completion` 6.78%, `dup+get_prop` 6.29%, `load_name+dup` 4.75% |
| `test/staging/sm/async-functions/await-in-arrow-parameters.js` | `load_undefined+set_completion` 7.83%, `set_completion+load_name` 5.00%, `load_name+load_name` 4.18% |
| `test/staging/sm/Proxy/ownkeys-linear.js` | `dup+get_prop` 6.67%, `call+set_completion` 6.67%, `load_name+load_name` 4.44% |
| `test/staging/sm/Proxy/setPrototypeOf.js` | `load_undefined+set_completion` 7.81%, `set_completion+load_name` 5.89%, `load_name+dup` 5.82% |

Агрегирование TOP-15 по 13 основным профилям (сумма 336 266 383
опкодов; для опкодов вне TOP-15 каждого теста это нижняя оценка):
`load_name` 13.47%, `load_slot` 7.79%, `set_completion` 6.62%,
`load_undefined` 5.31%, `get_prop` 4.06%, `load_const` 3.77%, `jump`
3.73%, `dup` 3.51%, `call` 3.37%, `pop` 3.20%. Лидирующие пары:
`load_name+load_name`, `load_undefined+set_completion`, `dup+get_prop`,
`pop+jump`, `post_inc_slot+pop`.

## 4. Наблюдения по группам

### 4.1 Прикладные бенчмарки `bench/`

- `bench/bench_sm.js` — самый быстрый по Mops/s (13.48): слоты и
  сравнения (`load_slot` 10.27%, `lt` 7.71%, `bit_or_const` 7.28%)
  работают на локальных слотах; топ-пары `load_slot2+lt` 7.17%,
  `pop+jump` 7.16%, `post_inc_slot+pop` 7.16%. `numberBatch` даёт 33.61%
  сэмплов.
- `bench/bench.js` — 9.83 Mops/s, 626 GC. `bindingTarget` 29.49%
  сэмплов; 32 локальных `var` инициализируются и суммируются, отсюда
  доминирующие `store_slot_const_pop` 14.74% и `add_slot` 13.82%, а пары
  `store_slot_const_pop+store_slot_const_pop` 16.51% и
  `add_slot+add_slot` 15.44%. `propertyBatch`/`arrayBatch` добавляют
  `get_prop_dyn`/`bit_and_const_slot` (3.14% и 6.42%).
- `bench/app_bench.js` — 8.52 Mops/s; 35.46% сэмплов в `assetReturn`,
  27.36% в `scenarioRun`, 11.04% в `updatePrice`; топ-опкоды
  `load_const` 13.02%, `load_slot` 11.63%, `mul` 6.80%,
  `get_slot_prop` 6.48%, `call` 3.89%. Основное — арифметика и чтение
  свойств объектов активов; `clamp` и `hash01` дают заметные горячие
  строки.
- `bench/orderbook_bench.js` (ES6) — всего 1.23 Mops/s и 36.5 с против
  5.00 Mops/s и 10.4 с у `orderbook_bench_es5.js` при близком числе
  опкодов (44.9M против 51.8M). В ES6-версии 17.86% — `load_name`, 5.09%
  — `initialize_name`, 3.12% — `renew_lex_scope`, 2.98% — `for_of_next`;
  топ-пары `initialize_name+load_name` 5.30% и `load_name+load_name`
  5.17%. Горячие функции — `getBestAsk` 21.42% и `getBestBid` 18.69%
  (строки `for (const price of this.bids.keys())` / `if (price < best)`),
  далее `runBenchmark` 17.83%. В ES5-версии вместо этого `load_slot`
  14.73%, `load_this` 4.67%, `get_prop_dyn` 3.73%,
  `get_indexed_base_prop` 3.71%. Разница показывает, что ES6-путь с
  `for...of`/лексическими `const` в горячем цикле попадает в динамическое
  разрешение имён/лексические окружения, а не в слоты.

### 4.2 RegExp property-escapes (`Script_-_Han`, `General_Category_-_Letter`)

Оба теста почти целиком проводят время в JS-функции `buildString` из
harness (`99.99%` / `99.91%` сэмплов), а не в самом RegExp-матчинге.
`load_name` занимает 35.29%/35.21%, `set_completion` — 11.76%/11.73%,
`post_inc_name` — 11.76%/11.72%; топ-пара `load_name+load_name` —
14.28%/14.24%. Горячие строки — цикл по `ranges`/`range[0]`/`range[1]`/
`codePoint`/`length` в `buildString`. То есть узкое место — динамическое
разрешение имён и лексические переменные в горячем JS-цикле, а не
`\p{...}`. GC: 182/137, memory delta ~81/104 МБ.

### 4.3 Date

- `staging/sm/Date/dst-offset-caching-1-of-8.js` — 50.7 с, 86.0M
  опкодов, 1.70 Mops/s, 1063 GC. 41.41% сэмплов в
  `tzOffsetFromUnixTimestamp`; горячие строки 340–342:
  `new Date(NaN)`, `d.setTime(timestamp)`, `d.getTimezoneOffset()`.
  Опкоды: `load_name` 19.63%, `load_slot` 10.76%, `call` 10.76%,
  `set_completion` 9.13%, `dup` 8.82%; пары: `load_name+load_name`
  9.57%, `dup+get_prop` 8.91%, `load_slot+dup` 6.36%,
  `load_slot+call` 6.36%. `clearDSTOffsetCache` — 11.24% сэмплов.
  Кэш `LocalOffsetMs` уже убран из горячего пути, но на каждый вызов
  создаётся новый `TJSDate`, выполняются два нативных вызова
  (`setTime`, `getTimezoneOffset`) и property lookup методов; это
  доминирует над арифметикой смещения.
- `staging/sm/Date/two-digit-years.js` — 3.86 с, 6.64M опкодов,
  1.72 Mops/s, 143 GC. `load_name` 15.76%, `add` 14.22%, `load_const`
  12.19%; топ-пары `load_const+add` 9.90%, `load_name+load_const` 7.69%,
  `add+add` 5.62%. Заметная доля сэмплов — harness `assert._isSameValue`
  (строки 177/182) и строковые шаблоны/парсинг дат в тесте; здесь
  преобладают арифметика/конкатенация и вызовы `new Date(string)`.

### 4.4 Array / TypedArray / Map / Set

- `stability-2048-elements.js` — 657 мс, 2.18M опкодов, 3.33 Mops/s.
  96.43% сэмплов на строке `array.sort((a, b) => b.rating - a.rating)`;
  опкоды `get_slot_prop` 48.22%, `return` 24.20%, `sub` 24.11%, пары
  `get_slot_prop+get_slot_prop`, `get_slot_prop+sub`, `sub+return` по
  31.81%. Счётчики показывают 526 580 вызовов компаратора на 2048
  элементов (~257 на элемент): высокая стоимость не только вызова
  JS-компаратора из нативного `sort`, но и большого числа сравнений.
- `TypedArray/map-and-filter.js` — 414 мс, 1.86M опкодов, 4.50 Mops/s;
  заметная доля сэмплов в harness-функциях `isBoxed` 13.21%,
  `isPrimitiveEquatable` 8.16%, `compareIf` 8.00%; опкоды `load_slot`
  15.72%, `load_name` 12.22%, `dup` 7.86%, пары `dup+jump_if_true` 5.38%,
  `load_slot+load_slot` 5.04%, `load_slot+call` 4.21%.
- `Map/valid-keys.js` (10 мс, 10.3k опкодов) и
  `Set/intersection.js` (19 мс, 37.2k опкодов) слишком коротки для
  устойчивых сэмплов (10 и 37), но показывают типичный профиль:
  `load_name` 16–17%, `dup` ~9–11%, `set_completion` ~9–10%, пары
  `load_undefined+set_completion`, `load_name+dup`, `dup+get_prop`.

### 4.5 Promise / async-await / генераторы

Тесты короткие: `generators/iteration.js` — 170k опкодов, 64 мс, 2.66
Mops/s, 9 GC; `Promise/allSettled/...` — 2.8k опкодов, 4 мс;
`async-functions/await-in-arrow-parameters.js` — 15.6k опкодов, 19 мс.
Доминируют `load_name` (12–18%), `load_undefined` (12–13%),
`set_completion` (10–12%), `dup`; в генераторах 55.88% сэмплов в
`<script>` (harness/инициализация) и 11.76% в `testThrow`. Для
Promise/async-тестов сэмплов слишком мало для выводов о нативных
Promise-операциях; основной измеримый сигнал — общий overhead
`load_name`/`set_completion`/`load_undefined` на коротких функциях.

### 4.6 Proxy / Reflect / объекты и прототипы

- `staging/sm/Proxy/ownkeys-linear.js` — 5.05 с при всего 750k опкодов
  (0.148 Mops/s, в 90 раз медленнее `bench_sm.js` по Mops/s). 68%
  сэмплов — циклы `Object.defineProperty` (строки 28 и 30, по 20%),
  32% — `ownKeys` (строки 39–43, по 8%). Опкоды `load_name` 16%,
  `load_const` 12%, `dup` 10%, `set_completion` 6%, `pop` 6%; пары
  `dup+get_prop` 6.67%, `call+set_completion` 6.67%,
  `load_name+load_name` 4.44%. При таком низком Mops/s основное время
  уходит внутрь нативных операций (вставка свойств в property map и
  проверка результата `ownKeys` прокси, где тест специально создаёт
  худший порядок ключей), а не в JS-опкоды.
- `staging/sm/Proxy/setPrototypeOf.js` — 5 мс, 3.2k опкодов (3 сэмпла);
  типичный профиль короткого теста: `load_name` 16.76%,
  `set_completion` 10.60%, `load_undefined` 9.91%, `dup`/`get_prop`.

## 5. Главные причины потери скорости (по данным профилировщика)

1. **Динамическое разрешение имён и лексические окружения в горячих
   циклах (`load_name`, `initialize_name`, `renew_lex_scope`,
   `post_inc_name`, `set_completion`).** В `Script_-_Han` и
   `General_Category_-_Letter` `load_name` — 35% опкодов, пара
   `load_name+load_name` — 14%, при этом 99.9% сэмплов в `buildString`.
   В ES6 `orderbook_bench.js` `load_name` 17.86% + `initialize_name` 5.09%
   + `renew_lex_scope` 3.12% + `for_of_next` 2.98%, и он в 4 раза
   медленнее ES5-версии на близком числе опкодов. Приоритет: переводить
   `let/const` и `for...of` в горячих функциях на frame slots без
   создания окружения на итерацию, убрать лишние `load_name`/`set_completion`
   для локальных/блочных переменных.
2. **Накладные расходы property lookup и вызова методов
   (`get_prop`, `get_slot_prop`, `get_prop_dyn`, `dup+get_prop`,
   `call`).** В `Array.sort` 96.4% сэмплов в компараторе
   `b.rating - a.rating` с `get_slot_prop` 48.22% и парами
   `get_slot_prop+get_slot_prop`/`get_slot_prop+sub` по 31.81%; в
   `Date/dst-offset-caching` 41.41% в `tzOffsetFromUnixTimestamp` с
   `dup+get_prop` 8.91% и `load_slot+call` 6.36%; в `bench_sm`
   `protoBatch`/`ownBatch`/`methodBatch` дают 47.5% сэмплов при
   `load_slot` 10.27% и `get_prop`/`get_slot_prop` в топе. Нужны более
   быстрый monomorphic IC для прототипных/слот-свойств и снижение
   стоимости перехода native↔JS на вызовах компараторов/методов.
3. **Аллокация объектов и нативные границы в Date/Proxy-нагрузках.**
   `dst-offset-caching-1-of-8` тратит 50.7 с и 1063 GC; горячие строки —
   `new Date(NaN)` + `setTime` + `getTimezoneOffset` (41.4% сэмплов), при
   этом `call` — 10.76% опкодов. В `Proxy/ownkeys-linear` 5.05 с на
   750k опкодов (0.148 Mops/s): 68% сэмплов в циклах
   `Object.defineProperty`, 32% в `ownKeys`; узкое место внутри
   property map/проверки `ownKeys` (вероятно, квадратичная проверка
   присутствия ключей в худшем порядке). Нужны оптимизация
   `Array.prototype.sort`/вызовов компаратора (в т.ч. проверка числа
   сравнений), снижение стоимости `new Date`/нативных вызовов Date и
   ускорение property-map/`ownKeys`-валидации для Proxy.
4. **Избыточная запись completion value (`load_undefined+set_completion`,
   `set_completion`).** В агрегате TOP-15 это 6.62% опкодов и самая
   частая пара `load_undefined+set_completion` (11.89M вхождений);
   в `Script_-_Han` `set_completion` 11.76%, `load_undefined+set_completion`
   7.14%, в `generators/iteration` — 10.37%/8.07%, в `Map/valid-keys` —
   10.20%/8.25%, в `Promise/allSettled` — 6.78% пары. Для функций, чей
   completion value не наблюдаем (обычные function bodies вне eval),
   эту книгу можно устранить или свести к одному дешёвому опкоду.
5. **GC и аллокации в объектно-ориентированных нагрузках.** Число GC
   велико в `bench.js` (626 за 4.6 с), `bench_sm` (682 за 3.8 с),
   `Date/dst` (1063 за 50.7 с), `RegExp` (137–182 за 4.5–5.4 с); пик
   памяти — 34 МБ в `orderbook_bench.js` и 25 МБ в ES5-версии. Малые
   целые/ASCII-строки уже кэшируются per-heap, но аллокации `TJSDate`,
   объектов заказов, строк и замыканий остаются заметной нагрузкой;
   сокращение аллокаций в горячих native-путях и уменьшение объёма
   временных значений снизит частоту mark&sweep и улучшит Mops/s.

## 6. Рекомендации по приоритетам

1. Убрать `load_name`/`renew_lex_scope`/`set_completion` из горячих
   function/for-of/let-циклов (эффект виден на RegExp-generator-тестах и
   ES6 OrderBook: потенциал 2–4× на этих сценариях).
2. Оптимизировать property IC и вызовы JS-компараторов/методов
   (`get_slot_prop`, `dup+get_prop`, `call`): проверить число сравнений
   в `Array.prototype.sort`, добавить/ускорить fast-path вызова
   script-функции из нативного `sort`, улучшить IC для прототипных
   свойств.
3. Ускорить native-пути Date (переиспользование/более дешёвое создание
   `TJSDate`, прямые вызовы setTime/getTimezoneOffset) и property
   map/Proxy `ownKeys`-валидацию (устранить квадратичный поиск ключей).
4. Сократить `set_completion`/`load_undefined` в function body и
   уменьшить аллокации временных значений/GC-давление в объектных
   сценариях.
5. После изменений повторить этот же прогон `profile_runner_opprof`
   (интервал 1000, `-dJS_OP_PROFILE`) и сравнить Mops/s, GC и ТОП
   опкодов/пар; полный Test262-прогон не входит в этот отчёт.

## 7. Артефакты

- `bench/profile_runner.lpr` — CLI-профилировщик.
- `tmp/profile/results/*.txt` — сырые выводы профилировщика по всем
  тестам; `tmp/profile/logs/*.err` — stderr; `tmp/profile/harnesses/*` —
  combined Test262 harness-файлы.
- Изменения API: `TJSEngine.ProfilerPairCount`/
  `ProfilerSetOpProfileDumpEnabled`, `TJSVM.GetProfilePairCount`/
  `SetOpProfileDumpEnabled` (под `-dJS_OP_PROFILE`), сброс
  compile-time счётчиков в `ResetProfiler`.
- Полный Test262 не перезапускался; отчёт основан на выбранной
  репрезентативной выборке и профилированных прогонах.

## 8. Пост-оптимизационные замеры (2027-01-01)

После отключения completion tracking внутри функций и замены линейных
поисков в ownKeys/строковых списках на хеш-индекс:

- `test/staging/sm/Proxy/ownkeys-linear.js` (`profile_runner_opprof`,
  интервал 1000): `5052 → 515 мс`, `0.148 → 1.457 Mops/s` (≈9,8×);
  отдельный замер `Object.getOwnPropertyNames(proxy)`:
  `4724 → 110 мс` на 15 000 ключей. Число опкодов сохранилось (~750k),
  исчез O(N^2) поиск в валидации `ownKeys`.
- `bench/app_bench.js`: инструкций `9.77M → 9.13M` (−6.5%), скорость
  `36.9 → 39.5 ticks/s` (+7.0%).
- `bench/bench_sm.js`: инструкций `56.59M → 54.43M` (−3.8%);
  `number_branch` `1.612M → 1.836M` ops/s (+13.9%), `own_prop` +4.6%,
  `inherited_prop` +1.3%, `method_call` +0.5%.
- `bench/bench.js` (time-bounded микрозамеры, поэтому итоговое число
  инструкций зависит от числа итераций): `property` +2.4%, `call` +2.3%,
  `bindings` +0.4%; `loop`/`array`/`regexp` в пределах шума ±2–8%.
  Основной эффект отключения completion проявляется в branching/loop
  конструкциях (`number_branch`, `app_bench`), тогда как простые
  straight-line микрозамеры почти не меняются.
- `./tests/run_tests.sh` — зелёный (включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test`); heaptrc-прогон
  профилировщика на `ownkeys-linear` — 0 unfreed. Полный Test262 не
  перезапускался.

## 9. Name IC и гибридные Frame Slots (2027-01-01)

- `Script_-_Han.js`: 4539→~2.6–2.9 с, 18 944 943→13 373 692 опкода (−29.4%),
  `load_name` 35.3% исчез из TOP-10 (заменён `load_slot`/`load_slot2`/
  `post_inc_slot`), Mops/s ~4.17→~4.5–5.2.
- `bench/orderbook_bench.js`: 36.45→~22.1 с, 44 873 783→32 171 492 опкода
  (−28.3%), `load_name` 17.9%, `renew_lex_scope` 3.1% и `initialize_name` 5.1%
  ушли из TOP-10; в TOP-10 остались `load_slot` 10.0%, `initialize_slot`
  6.3%, `for_of_next` 4.2%, `load_slot2` 4.6%.
- `bench/run_compare.py --runs 3 --engine JScript=./JScript bench/bench.js`:
  bindings 338 613 ops/sec (исторический ориентир 282k, +20%), loop
  1 089 016, call 718 024, property 562 996, array 497 721, regexp 13 785.
- Новый регрессионный тест `tests/cases/hybrid_slots_ic.js`; полный
  `run_tests.sh` зелёный. Полный Test262 не перезапускался.

## 10. Inherited Property IC и прямой шаг встроенных итераторов (2027-01-01)

- **IC (jsopcode/jscore/jsvm):** `TJSPropCacheEntry` хранит
  `HolderObj`/`HolderVersion`/`HolderEpoch` и
  `ProtoObj`/`ProtoVersion`/`ProtoEpoch`; `GetCachedProperty` кэширует
  собственные и унаследованные data-свойства обычных объектов и
  `TJSArray` (кроме `length`/индексов), обходит не более двух уровней
  прототипов, проверяет версии получателя/промежуточного прототипа/
  держателя и переиспользует inherited-запись для свежих экземпляров с тем
  же prototype после проверки отсутствия собственного свойства. Proxy,
  typed-array, arguments, `TJSRegExpResult`, module namespace и host-wrapper
  остаются на медленном пути.
- **Итераторы (jscore/jscollections/jsvm):** `TJSBuiltinIterator` с
  `CanonicalNext`/`TryStepDirect` для Array/String и Map/Set;
  `TJSVM.IteratorStep` при каноническом `next` шагает без вызова функции,
  списка аргументов и объекта `{value, done}` (entries по-прежнему создают
  пару `[key, value]`). Переопределённый/собственный `next` идёт обычным
  путём; мутации коллекций и `IteratorClose` сохраняют семантику.
- **Замеры (baseline — та же рабочая копия до этого этапа):**
  - `bench/orderbook_bench.js`: прямой прогон 21.31→11.38 с,
    2346→4392 ticks/s (≈1.87×); `profile_runner`: wall 21521→11711 мс,
    32 171 492 опкода без изменений, 1.495→2.747 Mops/s, GC 130→96
    (меньше аллокаций result-объектов).
  - `bench/bench_sm.js`: inherited_prop 1 124 000→1 140 000,
    own_prop 628 000→637 450, method_call 792 000→796 000,
    slot_call 564 000→572 000, number_branch 2 204 000→2 232 000 ops/s
    (изменения в пределах шума; inherited IC для уже кэшированного объекта
    теперь корректно валидирует прототип, без регресса).
  - `test/staging/sm/Date/dst-offset-caching-1-of-8.js`: исторический
    baseline 50.7 с; локально 44.56→44.25 с (≈0.7%), 77 665 209 опкодов и
    GC 1063 без изменений — доминируют нативные вызовы/аллокации Date,
    тогда как IC-поиск методов теперь переиспользуется между свежими
    экземплярами.
- **Проверки:** `./tests/run_tests.sh` зелёный (включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test`); добавлен
  регрессионный тест `tests/cases/ic_iterator_fastpath.js`. Полный Test262
  не перезапускался.

## 11. Native fast-path вызовов и конструкторов (2027-01-01)

- **opCall (jsvm/jscore):** `TJSFunction.CallNativeDirect` +
  `HasDirectNativeCallback`; для `Argc=0..4`, debugger off и совпадения realm
  native-функция вызывается напрямую через `FNativeArgs0..4` (без
  `AcquireArgsList`/`FArgsPool` и переключения `CurrentRealm`); слоты и
  `FNativeArgsBusy`-биты очищаются в `finally`, `NativeConstructing`
  сбрасывается только при `True`. Подклассы с переопределённым `Call`
  (Intl bound format/compare, host-функции, proxy) идут обычным путём.
- **opConstruct (jsvm):** для `Argc=0..4`, debugger off и нативных
  конструкторов с `DeferPrototypeLookup` (Date/Array/Map/Set/Error/RegExp/…)
  прямой вызов с `NativeConstructing=True` и `NativeNewTarget=Fn`
  (save/restore в finally) без `AcquireArgsList`/`ConstructFunction`; Date и
  Array дополнительно помечены `DeferPrototypeLookup=True`, что убирает
  лишний предварительный receiver-объект и повторное чтение prototype.
- **Замеры (локальный baseline до этого этапа и final):**
  - `Date/dst-offset-caching-1-of-8.js`: 44.33→27.01 с (−39.1%, ≈1.64×),
    77 665 209 опкодов без изменений, 1.752→2.876 Mops/s, GC 1063→825.
    Микрозамер: `new Date(j).getTime()` 4.08→2.38 с (≈42%), `Math.sin`
    1178→990 мс (≈16%).
  - `bench/bench_sm.js` (median 3 запусков): method_call 808k→800k ops/s
    (в пределах шума; `add` — script-функция, native fast path не
    задействован).
  - `bench/app_bench.js` (median 3 запусков): 44.3→44.3 ticks/s (шумный
    макробенчмарк; ускорение Math-вызовов видно в микрозамере выше).
  - `bench/bench.js` (median 3 запусков): call 848.6k→822.4k, array
    581.6k→565.2k (time-bounded микрозамеры script-вызовов/dense-array
    property доступа, native-путь не задействован; разброс ±5–10%).
- **Проверки:** `./tests/run_tests.sh` зелёный, включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test`;
  `exttest/realm_ext_test` (cross-realm native method/constructor Error в
  realm цели + GC), `exttest/engine_mem_test` (native fast-path под heaptrc),
  `tests/cases/ic_iterator_fastpath.js` (native исключения 0..4 аргументов,
  reentrancy, GC). Полный Test262 не перезапускался.

## 12. Superinstructions opDupGetProp/opIncSlotPop/opDecSlotPop и fused slot-compare (2027-01-01)

- **opDupGetProp:** `Peek(0)` + `GetCachedProperty` в одном опкоде; эмитится
  для статических не-private вызовов методов в `CompileCall`,
  `CompileTailCall`, `CompileTailTaggedTemplate`, `nkTaggedTemplate` при
  `FStrictExprDepth=0`.
- **opIncSlotPop/opDecSlotPop:** ++/-- слота без Push, полная семантика
  number/BigInt/ToNumeric и lexical TDZ/const; эмитятся в discarded
  expression statements и `for` update при `not FTrackCompletion`.
- **opLoadSlot2 peephole:** `TryFusedSlotCompareJump` для пар слотов и
  `opLt/opLe/opGt/opGe/opStrictEq/opStrictNe + opJumpIfFalse`: прямое
  сравнение Double без Push/Pop, fallback для NaN/нечисел/debugger.
- **Замеры (`run_compare.py --runs 3`, медиана; baseline — локальная копия
  без superinstructions):**
  - `bench/bench_sm.js`: inherited_prop 908 000→1 096 000 (+20.7%),
    own_prop 533 864→593 625 (+11.2%), method_call 748 000→780 876
    (+4.4%), slot_call 529 880→549 801 (+3.8%), number_branch
    2 023 904→2 248 000 (+11.1%).
  - `bench/bench.js`: loop 1 179 648→1 230 419 (+4.3%), call
    753 664→806 299 (+7.0%), bindings 342 693→366 592 (+7.0%); property,
    array, regexp — в пределах шума.
  - `bench/app_bench.js`: 41.1→40.8 ticks/s (шум).
  - `bench/orderbook_bench.js` (run_compare неприменим: нет BENCH-строк;
    прямой median 3 прогонов): 12 236→12 070 мс, 4086→4143 ticks/s (+1.4%);
    `profile_runner_opprof`: 32 171 492→29 632 615 опкодов (−7.9%),
    `dup_get_prop` 1 122 599 (3.79%), GC 96.
  - `profile_runner_opprof` по time-bounded бенчмаркам: `bench_sm`
    52 157 653→41 186 551 инструкций (−21.0%), GC 722→678, `inc_slot_pop`
    3 009 015 (7.31%), пара `inc_slot_pop+jump` 3 009 015 (9.64%);
    `bench.js` 45 332 223→39 276 977 (−13.4%), GC 619→591;
    `app_bench` 8 870 114→8 252 903 (−7.0%), GC 133→129.
- **Проверки:** `./tests/run_tests.sh` зелёный (heaptrc включён); новый
  `tests/cases/superinstructions_fused.js` покрывает методы/прототипы/tail/
  tagged/private/strict-depth, numeric/BigInt/object valueOf/const/throwing
  ++/-- и сравнения чисел/NaN/строк/BigInt/объектов/TDZ. Полный Test262 не
  перезапускался.
