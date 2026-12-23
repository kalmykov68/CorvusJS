# Кросс-движковые бенчмарки

Статус: **тринадцатый замер** (после direct stores, `PropertyKey`, lazy
`arguments`, frame-level SEH, прямого `TList`, inline-декодирования,
`TJSValueStack`, line hint, dense Array, superinstructions, frame slots и
fused slot-опкодов), не полноценный сравнительный benchmark-набор.
CorvusJS-строка обновлена после лимита памяти; внешние движки — из последнего
стабильного полного прогона (машина заметно дросселировала при повторах).
Абсолютные числа здесь индикативны: практический ориентир — application-level
сценарий и отставание от BESEN, а не точность микробенчмарков.

Функциональная проверка на 2026-12-23: ES5.1 Test262 8087/8087
(15269/15269), supported-subset 7306/7306 (14419/14419); числа замеров
ниже — исторический срез и не пересчитывались под последние изменения.

## Окружение

- Linux Mint 22.1 (Ubuntu 24.04 base), x86_64.
- FPC 3.2.2, сборка CorvusJS через `./compile.sh` (`-O1`, debug info).
- Node.js 20.20.2 (V8, JIT) — верхняя граница, не честное сравнение с
  интерпретаторами.
- QuickJS 2021.03.27 (`qjs`, Ubuntu package).
- Duktape 2.7.0 (`duk`, Ubuntu package).
- MuJS 1.3.3 (`mujs`, Ubuntu package).
- BESEN из GitHub-зеркала `BeRo1985/besen`, commit `a9985c9`; собран
  FPC 3.2.2 из `BESENShell.lpr` с `-O2`, Linux AMD64 (JIT включён).
- JerryScript не установлен: в Ubuntu-репозитории пакета нет.

Команда:

```sh
python3 bench/run_compare.py --runs 3 --verbose
```

Сырой вывод: `tmp/bench_compare_system.md`.

## Методика

`bench/bench.js` — ES5.1-совместимый набор: `loop`, `call`, `bindings`,
`property`, `array`, `regexp`. Внутри процесса каждый benchmark выполняется
примерно 250 мс, берётся лучший из трёх замеров; runner запускает процесс три
раза и берёт median. Результат — `ops/sec`, больше лучше.

Это микро-бенчмарки. Они показывают стоимость конкретных операций, но не
заменяют реальные приложения, SunSpider/JetStream/Octane и не учитывают
память, GC-паузы, startup и JIT-прогрев.

## Результаты

`ops/sec`, median трёх запусков:

| Engine | loop | call | bindings | property | array | regexp |
|---|---:|---:|---:|---:|---:|---:|
| CorvusJS (FPC, O1) | 806 299 | 417 631 | 113 328 | 364 269 | 422 603 | 37 560 |
| QuickJS 2021 | 40 468 480 | 21 250 048 | 2 308 096 | 9 699 328 | 20 086 784 | 681 984 |
| Duktape 2.7 | 9 502 720 | 5 193 728 | 2 097 152 | 1 982 464 | 2 957 312 | 241 664 |
| MuJS 1.3.3 | 6 373 376 | 5 292 032 | 800 768 | 1 703 936 | 3 022 848 | 232 542 |
| BESEN (JIT) | 2 852 550 | 1 118 776 | 912 099 | 886 953 | 1 089 449 | 37 883 |
| Node.js 20 (V8) | 1 486 405 632 | 1 487 470 592 | 909 295 616 | 31 219 712 | 370 876 416 | 4 308 992 |

BESEN запускается с относительным путём `bench/bench.js`: абсолютный путь
он воспринимает как REPL-команду, а не как файл. Runner теперь всегда
передаёт путь относительно корня проекта.

Отдельная smoke-проверка CorvusJS, собранного с `-O2` без debug info, дала
близкие значения (в пределах ~10% на этих микро-бенчмарках), поэтому разрыв
не объясняется только флагами сборки.

## Application-level benchmark

`bench/app_bench.js` имитирует полноценный тик приложения: портфельный
расчёт с функциями разной арности и типов параметров, вложенными циклами,
условиями, массивами, объектами и формулами (`sin/cos/sqrt/clamp/smoothstep`).
Один тик — 8 сценариев по 12 шагов на 12 инструментов. Внутри процесса
best-of-3 по 300 мс; runner запускает процесс 3 раза и берёт median.

```sh
python3 bench/run_compare.py --benchmark bench/app_bench.js --runs 3 --verbose
```

Сырой вывод: `tmp/profile/app_bench_system.md`.

| Engine | application, ticks/s |
|---|---:|
| CorvusJS (FPC, O1) | 82.2 |
| QuickJS | 1 153.3 |
| Duktape | 418.6 |
| MuJS | 375.4 |
| BESEN | 156.2 |
| Node.js (V8) | 28 313.3 |

Здесь CorvusJS примерно в 1.9 раза медленнее BESEN, в 4.6–5.1 раза
медленнее MuJS/Duktape и в 14 раз медленнее QuickJS; Node JIT ожидаемо на
порядки быстрее. Это ближе к реальной нагрузке, чем микро-бенчмарки, но всё
ещё синтетика: нет файлового I/O, стартапа, больших строк, сети и реального
GC-давления.

## S/M batch benchmark (2026-12-23)

`bench/bench_sm.js` измеряет новые hot paths: inherited/own property IC,
method lookup, slot call fast path и number compare+jump. Запуск:
`python3 bench/run_compare.py --benchmark bench/bench_sm.js --runs 3`.
Медианы `ops/sec`, три запуска процесса:

| Engine | inherited_prop | own_prop | method_call | slot_call | number_branch |
|---|---:|---:|---:|---:|---:|
| JScript | 1 696 000 | 956 000 | 1 160 000 | 1 180 000 | 3 308 000 |
| QuickJS | 44 984 000 | 22 528 000 | 21 908 000 | 32 636 000 | 64 668 000 |
| Duktape | 7 984 000 | 5 408 000 | 5 748 000 | 7 488 000 | 29 932 000 |
| MuJS | 7 352 000 | 4 612 000 | 6 216 000 | 6 300 000 | 12 456 000 |
| BESEN | 5 551 197.7 | 3 202 514.5 | 1 525 699.5 | 1 644 952.7 | 15 989 642.2 |
| Node.js (V8) | 2 838 900 000 | 1 903 552 000 | 1 751 080 000 | 2 475 176 000 | 1 731 528 000 |

CorvusJS по-прежнему медленнее интерпретаторов на property/call, но inherited
IC и slot-call fast path дают предсказуемые значения; `number_branch`
показывает ожидаемый выигрыш compare+jump fusion.

## OrderBook ES5 benchmark (2026-12-23)

`bench/orderbook_bench_es5.js` — **основной прикладной ES5-benchmark**
(стакан заявок, событийная шина, аналитика, JSON-снимки, 50 000 тиков,
проверка инвариантов объёма); он информативнее изолированных
микро-бенчмарков. Формат: `ticks/sec`; медиана трёх запусков (2026-12-23):

| Engine | Elapsed | Throughput | Trades |
|---|---:|---:|---:|
| JScript | 5902 ms | 8 472 ticks/sec | 29 522 |
| QuickJS | 261 ms | 191 571 ticks/sec | 29 522 |
| Duktape | 654 ms | 76 453 ticks/sec | 29 522 |
| MuJS | 593 ms | 84 317 ticks/sec | 29 522 |
| BESEN | 20 150 ms | 2 481 ticks/sec | 29 522 |
| Node.js (V8) | 73 ms | 684 932 ticks/sec | 29 522 |

JScript быстрее BESEN примерно в 3.4× на этом прикладном сценарии, но
медленнее Duktape/MuJS примерно в 9–10×, QuickJS — примерно в 23×, Node.js
(V8/JIT) — примерно в 81×. Все движки прошли проверку инварианта объёма.

## Post-P1–P4 microbenchmark (2026-12-23)

`python3 bench/run_compare.py --runs 3` после dense fast-path, tombstones/MRU,
лёгкого `RegExp.exec` и superinstructions (`ops/sec`, median трёх запусков):

| Engine | loop | call | bindings | property | array | regexp |
|---|---:|---:|---:|---:|---:|---:|
| JScript | 1 925 610 | 1 687 552 | 282 624 | 794 624 | 873 052 | 30 118 |
| QuickJS | 83 410 944 | 37 289 984 | 3 950 592 | 17 580 032 | 35 790 848 | 1 085 440 |
| Duktape | 16 613 376 | 9 371 648 | 4 196 352 | 3 497 984 | 5 382 144 | 448 765 |
| MuJS | 10 928 128 | 9 699 328 | 1 411 072 | 2 859 008 | 5 586 944 | 417 792 |
| BESEN | 4 328 601 | 1 928 498 | 1 475 952 | 1 419 689 | 1 706 715 | 71 917 |
| Node.js (V8) | 2 394 079 232 | 2 657 730 560 | 2 536 476 672 | 69 083 136 | 1 162 264 576 | 7 034 880 |

Микробенчмарки остаются вспомогательными: для прикладных решений используйте
OrderBook ES5 и `app_bench.js`; на `regexp` разрыв с BESEN изменился на
противоположный, что показывает чувствительность микро-теста к версии
сборки/окружению.

## Интерпретация

- CorvusJS всё ещё медленнее всех интерпретаторов на базовых операциях:
  примерно в 5.4–18.5 раза относительно Duktape (хуже всего `bindings`,
  лучше всего `property`).
- Оптимизации заметно сократили разрыв: относительно первого замера CorvusJS
  ускорился в 11.10× на `loop`, 13.97× на `call`, 9.78× на `bindings`,
  9.07× на `property`, 11.56× на `array` и 1.66× на `regexp`.
- BESEN (тоже Object Pascal, с x86-64 JIT) быстрее CorvusJS примерно в 3.5 раза
  на `loop`, 2.7 раза на `call`, 8.1 раза на `bindings`, 2.4 раза на
  `property`, 2.6 раза на `array`; на `regexp` CorvusJS уже быстрее.
  Наличие JIT само по себе не гарантирует высокий результат: BESEN медленнее
  Duktape/MuJS почти везде.
- После оптимизаций главные ограничения — `RunFrame`, GC/allocator,
  shape/inline caches, fused compare/jump и backtracking RegExp;
  `MakeArguments`, `PropertyKey`, `DebugActive`, декодирование, VM-stack и
  локальные env/binding-и больше не доминируют.
- Обычные индексы Array теперь dense; holes/descriptors/freeze/seal и
  большие разреженные индексы уходят в property map.
- Node.js с JIT ожидаемо на порядки быстрее; его цифры полезны как верхняя
  граница, но не как цель для интерпретатора.
- Старые стабильные версии QuickJS/Duktape/MuJS выбраны сознательно для
  первого среза; при следующих замерах версии нужно фиксировать отдельно.
- BESEN — сторонний LGPL-проект; его исходники не входят в релиз CorvusJS,
  для benchmark-а он собирается локально в `tmp/engines/besen`.

## Следующие шаги

1. Плотные массивы и property lookup/IC — см. `ARCHITECTURE.md`, §22.2 п. 3.
2. Добавить реальные сценарии: startup, память, GC-паузы, JSON, строки.
3. По возможности добавить JerryScript и свежий QuickJS отдельными
   прогонами, не смешивая версии в одной таблице.
