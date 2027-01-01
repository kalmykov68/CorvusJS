# CorvusJS — архитектура и план

## 0. Быстрый ориентир для нового чата

**Состояние:** рабочий движок ES5.1 плюс реализованное ES2015–ES2026
подмножество (let/const, классы, стрелки, spread/destructuring, `Symbol`/
iterator/`for-of`, генераторы, `async`/`await`, async iteration/generators,
template literals, `Map`/`Set`/`WeakMap`/`WeakSet`, `WeakRef`/
`FinalizationRegistry`, host-driven worker runtime, `SharedArrayBuffer`/
`Atomics`, `String.prototype.normalize`, практическое `Intl` + расширенный
stub-совместимый API (§15.81), `Promise`/`queueMicrotask`, `Reflect`,
`Proxy`, `BigInt`, `ArrayBuffer`/`DataView`/typed arrays, ES2015-модули,
`using`/`await using`, `DisposableStack`/`AsyncDisposableStack`, Iterator
helpers, RegExp `s`/named groups/lookbehind/`d`/`u`/`v`/`\p{...}`, host
tooling и CLI module mode). Подробный состав — §15 и README.

Test262: ES5.1 — 8087/8087 файлов (15269/15269 запусков); курируемый
ES2015–ES2026 supported-subset — 7321/7321 файлов (14448/14448 запусков на текущем checkout, 2026-12-31).
Полный Test262 с `$262`-обвязкой (`run_full.py --include-all`, FPC 3.2.2):
актуальный прогон после `TJSRealm` и точечных исправлений 2026-12-31/2027-01-01
(артефакты `tmp/repro/full_after_fixes.*`) — **87 236 passed / 16 734 failed /
103 970 run (83.90%)**, timeout 0, crash 0, parse-error 553, исключено
295 fixture; ES5-бакет — **100.0% (15246/15246)**. Предыдущий baseline после
`TJSRealm` (`tmp/repro/full_after_realm.*`, 2026-12-31) — 87 213 / 16 757 /
103 970 (83.88%). Это измерение всего набора тестов, а не заявление о 100%
ES2026; `$262.createRealm` реализован через `TJSRealm` (2026-12-31, §25);
исторический baseline до TJSRealm — rep54 (86 165 / 17 587 / 103 752 = 83.049%,
`bugs/rep54.txt`). Остаток out-of-scope/accepted debt — §22 и §24.10.

Публичный API движка — `TJSEngine` (`src/jsengine.pas`), worker host-API —
`TJSWorker` (`src/jsworker.pas`); host-обёртка потока — `TJSEngineRunner`
(`src/jsenginerunner.pas`). Текущий незаблокированный трек — post-C
стабилизация и accepted debt по §24.10; Stage D остаётся внешне
заблокированным.

**Проверка:**
```
./compile.sh
./tests/run_tests.sh
```
`run_tests.sh` собирает CLI, прогоняет `tests/cases/*.js` против `.expected`,
pipe-сессии REPL/debug_cli, регрессии внешнего аудита `exttest/run_exttests.sh`
(включая heaptrc-проверки утечек парсера/компилятора), differential-фаззинг
против Node и запускает
`thread_test`, `workers_test`, `gc_test`, `host_test`, `deferred_test`,
`unhandled_test`, `debug_test`, `threaded_runner_test`, `budget_test`,
`events_test`, `protect_test`, `fs_test`, `intl_file_test`,
`intl_programmatic_test`, `intl_w6_test`, `tooling_w6_test`, `profiler_test`,
`sab_w5_test`, `memory_test`, `modules_test`. Test262 запускается отдельно:
`python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000` и
`python3 tests/test262/run_es2015.py --jobs 8 --fail-samples 3000`
(отчёты — `tests/test262/report-es5.json`, `report-es2015.json`). Полный
Test262 — только milestone: `python3 tests/test262/run_full.py --test262
/home/andrey/PROJECTS/Test262 --jobs 16 --timeout 300 --include-all`
(артефакты — `tmp/repro/full_after_rep53.*`, отчёт — `bugs/rep54.txt`).
Milestone-отчёт оформлять по `tests/test262/MILESTONE_REPORT_TEMPLATE.md`:
режим (full/subset), команда, commit Test262, версия FPC, ОС/CPU, дата, commit
CorvusJS и артефакты (`*.json`, `*.jsonl`, `*.excluded.csv`, `*.failures.csv`,
`*.log`). Итоги full и curated subset не смешивать; timeout/crash/failure — не
исключения.
Релиз: `./scripts/package_release.sh`. Микробенчмарки:
`python3 bench/run_compare.py --runs 3`; application-level:
`python3 bench/run_compare.py --benchmark bench/app_bench.js --runs 3`.
Практический perf-ориентир — application-level сценарий и отставание от BESEN;
точные абсолютные числа микробенчмарков не являются целью проекта.

**С чего читать код:**
1. `AGENTS.md` — жёсткие ограничения и правила.
2. `src/jsengine.pas` — точка входа и владение подсистемами.
3. `src/jscore.pas` — значения, объекты, свойства, окружения, арена.
4. `src/jslexer.pas` → `jsparser.pas` → `jscompiler.pas` → `jsvm.pas` — конвейер.
5. `src/jsbuiltins.pas` → `jsstdlib.pas` / `jscollections.pas` /
   `jspromise.pas` / `jsjson.pas` / `jsdate.pas` / `jsregex.pas` — встроенные
   объекты; `src/jsmodules.pas` — module records/линковка/live bindings;
   `src/jsproxy.pas` — Proxy/revocable; `src/jstypedarray.pas` —
   ArrayBuffer/DataView/typed arrays/Base64; `src/jsbigint.pas` — BigInt;
   `src/jsunicode.pas` — сгенерированные Unicode-таблицы
   (`python3 scripts/gen_unicode_regex.py`); `ui/` — Lazarus/LCL пример
   редактора/отладчика (`ui/README.md`).

**Порядок работы над задачей:** обновить решение/план в этом документе →
реализовать в `src/` → добавить/обновить тест в `tests/cases/` →
`./compile.sh` и `./tests/run_tests.sh` → обновить заголовки модулей,
комментарии и чек-лист.

## 1. Цель

Реализовать на Free Pascal движок JavaScript, совместимый с **ECMA-262 5.1**
(в ранних черновиках — ES3.1), пригодный для:

- запуска сценариев из командной строки (`JScript file.js`, `JScript -e`),
  pipe-REPL и CLI-отладчика;
- встраивания в приложения на Lazarus/FPC через публичный API `jsengine.pas`.

Движок не зависит от LCL. Внешние зависимости — только RTL/FCL из поставки FPC.

## 2. Принятые решения

| Решение | Выбор | Причина |
|---|---|---|
| Целевая спецификация | ECMA-262 5.1 полностью | Требование заказчика |
| Модель значений | `TJSValue` — класс; объекты — наследники | TList хранит указатели; нет динмассивов и дженериков |
| Коллекции | изменяемые — только наследники `TList`; статические массивы — для фиксированных таблиц | Жёсткое ограничение проекта; нет динмассивов и дженериков |
| Потоки/буферы | `TMemoryStream` (байт-код), `TFileStream` (I/O) | RTL-потоки не являются коллекциями объектов |
| Память | арена `TJSHeap` + точный mark & sweep GC; `Protect/Unprotect` для хоста | Долгоживущий движок не должен расти линейно; GC управляет значениями, окружениями и прототипами |
| Строки | `UnicodeString` (UTF-16) внутри, UTF-8 на границах | Семантика ES: длина/индексы/RegExp в кодовых единицах UTF-16 |
| Исполнение | AST → байт-код → стековая VM | Требование заказчика; AST-интерпретатора нет |
| Байт-код | упакованный поток: 1 байт опкод + int32-операнды, `TMemoryStream` | Компактность и скорость; TMemoryStream — буфер RTL |
| Разрешение имён | динамически по `TJSEnv`; простые функции — frame slots | Нужно для `with`, direct `eval`, hoisting, `arguments`; slots убирают env для обычных locals |
| RegExp | собственный backtracking-движок (`jsregex.pas`) | Точная семантика ECMAScript |
| Управление потоком | переходы для `return/break/continue`; исключения только для `throw` | Стек VM; `finally` компилируется инлайн |
| Массивы | dense `FElements` для обычных индексов + sparse `TJSPropertyMap` fallback; поле `Length` | Скорость обычных массивов при корректных holes/descriptors/length |
| Исходники | `src/`, CLI — корневой `JScript.lpr` | Чистое разделение движка и CLI |
| Комментарии модулей | обязательный заголовок с назначением и принципом работы | Быстрый поиск причин ошибок и точек расширения |
| Комментарии кода | обязательны для нетривиальных функций и ключевых точек | Понимание алгоритмов и безопасное расширение |
| Публичный API | `TJSEngine`; worker host-API — `TJSWorker` | Движок — единый класс, worker runtime — отдельный host-модуль |
| Параллелизм | несколько экземпляров в разных потоках | Нет глобального изменяемого состояния; изоляция heap/env/VM |

## 3. Структура проекта

```
README.md                  быстрый старт, сборка, CLI, API, release (EN)
README.ru.md               русская версия README
LICENSE                    MIT
.gitignore                 сборочные артефакты и временные каталоги
.github/workflows/ci.yml   GitHub Actions: сборка + run_tests + smoke benchmark
compile.sh.orig            исходный скрипт сборки (не изменять)
compile.sh                 сборка CorvusJS (Linux x86_64)
compile_windows.sh         кросс-сборка CorvusJS (Windows x86_64, JScript_win64.exe)
JScript.lpi / JScript.lpr  проект Lazarus + CLI
scripts/package_release.sh release-архив с датой, checksum и составом
scripts/gen_unicode_regex.py генератор Unicode-таблиц из UCD
AGENTS.md                  правила проекта
docs/ARCHITECTURE.md       этот документ
src/
  jscore.pas               значения, объекты, свойства, среда, арена, GC,
                           Protect/free-list, конверсии и числа
  jslexer.pas              лексер ES5 (контекстные regex-литералы, ASI)
  jsast.pas                узлы AST
  jsparser.pas             парсер ES5.1
  jsopcode.pas             опкоды, TJSChunk, writer/reader, таблица pc/строк
  jscompiler.pas           AST → байт-код, патчинг переходов, hoisting
  jsvm.pas                 стековая VM: вызовы, замыкания, исключения, eval
  jsdefer.pas              очередь отложенных вызовов/timers (M13)
  jsdebug.pas              состояние отладчика, breakpoints, source registry
  jsfs.pas                 opt-in файловый I/O, sandbox-root и fs.* (M16)
  jsdisasm.pas             дизассемблер (тесты компилятора, отладка)
  jsregex.pas              RegExp: шаблон, backtracking-матчер, exec/test,
                           u/v и property escapes
  jsunicode.pas            сгенерированные таблицы Unicode (GC/Script/SCX/
                           binary properties) для RegExp
  jsbuiltins.pas           базовые Object/Function/Array/String/Error
  jsstdlib.pas             String/Number/Boolean/Math/Function/Object statics,
                           Array extras, Reflect, ES2015–ES2017 statics,
                           глобальные функции
  jscollections.pas        Map/Set/WeakMap/WeakSet и их итераторы
  jspromise.pas            Promise, queueMicrotask, реакции через микрозадачи
  jsjson.pas               JSON.parse / JSON.stringify
  jsdate.pas               Date
  jsbigint.pas             BigInt primitive и арифметика
  jstypedarray.pas         ArrayBuffer/DataView/typed arrays, Base64/Hex,
                           resizable/transferable buffers, SharedArrayBuffer
  jsatomics.pas            Atomics, wait/notify/waitAsync
  jsunidata.pas            generated Unicode normalization tables
  jsintl.pas               NumberFormat/DateTimeFormat/Collator/PluralRules
  jsproxy.pas              Proxy/revocable, traps и invariants
  jsworker.pas             TJSWorker/TJSWorkerManager, structured clone
  jsmodules.pas            module records, линковка, live bindings, TLA
  jsengine.pas             публичный API встраивания (TJSEngine)
tests/
  cases/*.js, *.expected    функциональные тесты
  run_tests.sh              сборка, JS/REPL-тесты и все auxiliary-тесты
  thread_test.lpr           изоляция нескольких движков в потоках (с авто-GC)
  workers_test.lpr          worker runtime, structured clone/transfer, manager
  gc_test.lpr               GC, Protect/Unprotect, прототипы, bound-функции
  host_test.lpr             API Pascal-объектов (M12)
  deferred_test.lpr         очередь/timers/M13.4/M17
  debug_test.lpr            breakpoints/stepping/stack/variables/M14/M57
  budget_test.lpr           StepLimit/TimeLimit/Cancel/deferred budget
  events_test.lpr           host-events EmitEvent/подписчики
  protect_test.lpr          DebugValueLifetime/карантин
  fs_test.lpr               opt-in I/O/sandbox/M16/M23
  memory_test.lpr           MemoryLimit/EJSMemoryLimitExceeded
  bench_bindings.lpr        dev-замер стоимости поиска binding-ов
  lexer_dump.lpr            dev-утилита: дамп токенов
  parser_test.lpr           dev-утилита: разбор и проверка AST
  compile_test.lpr          dev-утилита: компиляция и дизассемблер
  test262/run_es5.py        ES5.1 Test262 runner
bench/
  bench.js                  ES5.1-набор: loop/call/bindings/property/array/regexp
  app_bench.js              application-level сценарий (формулы/циклы/вызовы)
  run_compare.py            запуск на CorvusJS/QuickJS/Duktape/MuJS/BESEN/Node
  op_profile_report.py      анализ JS_OP_PROFILE
docs/
  ARCHITECTURE.md           архитектура и план
  USER_API_MANUAL.md        руководство по публичному API для хоста
  CROSS_ENGINE_BENCHMARKS.md     сравнение с внешними движками
  PERFORMANCE_PROFILING.md       журнал профилирования и hotspots
  *.en.md                        английские копии документов
```

Отдельного `jsnum.pas` нет: `JSNumberToString`/`JSStringToNumber` находятся в
`jscore.pas`, а `parseInt`/`parseFloat`/`toFixed` и т.п. — в `jsstdlib.pas`.

## 4. Модель значений

`TJSValue = class` — базовый класс значения. Поле `Kind`:

- `jvkUndefined`, `jvkNull`, `jvkBoolean`, `jvkNumber`, `jvkString`, `jvkObject`.

Примитивные значения неизменяемы; повторное использование ссылки безопасно.
`TJSObject = class(TJSValue)` — объект; наследники: `TJSFunction`, `TJSArray`,
`TJSRegExp`, `TJSDate`. Внутри VM есть служебный `TJSForInIterator`.
Обёртки примитивов — `TJSStringObject`, `TJSNumberObject`, `TJSBooleanObject`
(M58) с внутренним primitive value и ES5 String-индексами/`length`.

Все значения создаются через `TJSHeap` и регистрируются в арене (`TJSValueList`).
Освобождение выполняет только GC (mark & sweep) или `TJSHeap.Destroy`.
Индивидуальное освобождение значений запрещено.

### Конверсии

- `ToBoolean` — по таблице ES5.
- `ToNumber` — числа, строки (пробелы, radix 0x, Infinity), объекты через `ToPrimitive(Number)`.
- `ToString` — по таблице ES5; числа — через `JSNumberToString` из `jscore`.
- `ToPrimitive(hint)` — `valueOf`/`toString` в порядке подсказки.
- `ToInt32`, `ToUint32` — локальные хелперы VM.
- `StrictEquals`/`AbstractEquals` реализованы в VM и переиспользуются в stdlib;
  `SameValue` отдельно не выделен.
- Свойства примитивов (`length`, индексы строки, методы) разрешаются через
  `String.prototype`/`Number.prototype`/`Boolean.prototype` в VM.

## 5. Объекты и свойства

`TJSProperty = class`:

- `Name: UnicodeString`;
- `Kind: (jpkData, jpkAccessor)`;
- для data: `Value: TJSValue`, `Writable: Boolean`;
- для accessor: `Getter`, `Setter: TJSValue`;
- `Enumerable`, `Configurable: Boolean`.

`TJSPropertyList = class(TList)` — упорядоченный список свойств с доступом по имени.
`TJSPropertyMap` — хэш-таблица на `TList` бакетов; инкапсулирует поиск/добавление/удаление.
Порядок обхода — порядок добавления (для `for-in` и `Object.keys`).

Внутренние методы объекта (упрощённая модель):

- `GetOwnProperty(Name)`, `DefineDataProperty(...)`, `DefineAccessorProperty(...)`,
  `DeleteProperty(Name, Throw)`;
- `Get(Name)`, `Put(Name, Value, Throw)`, `HasProperty(Name)`, `DefaultValue(Hint)`;
- `Extensible` — флаг расширяемости (`preventExtensions/freeze/seal`);
- `Call`, `Construct` — для функций; `DefaultValue` вызывает `valueOf`/`toString`.

JS-путь `Object.defineProperty` использует полный `DefineOneProperty` (M18)
для обычных объектов; exotic `Array.length`/mapped `arguments` остаются
ограничениями (см. §15.8, §22).

Прототипы:

- `Object.prototype` — корень; `Function.prototype` — вызываемая функция без тела;
- у script-функций есть `prototype` и `length`; `name` создаётся у нативных функций;
- `TJSFunction` хранит `TJSFunctionCode` (обычно `TJSFunctionProto`), окружение
  замыкания, strict-флаг, нативный колбэк и ссылку на `TJSFunctionHost` (VM);
- через `TJSFunctionHost` объектная модель может вызывать script-функции
  (`valueOf/toString`, getters/setters).

## 6. Функции, окружения, вызовы

- `TJSEnv` — цепочка окружений: декларативное (`TJSBindingList`), объектное (`with`),
  функциональное, глобальное.
- `TJSHeap.Names` — `TJSNameTable`: `UnicodeString -> NameId`; имена
  интернируются при компиляции и на динамических границах (`eval`/`with`/debug).
- `TJSBinding = class`: имя, `NameId`, значение, изменяемость,
  инициализированность.
- `TJSBindingList` хранит порядок binding-ов (`FOrder`) и инкрементальный
  sorted-index по `NameId`; после порога 8 lookup идёт binary search, а
  `AddBinding` вставляет в индекс. Это важно для `CreateMutableBinding`,
  который проверяет дубликат перед добавлением.
- `TJSEnv.ResolveBindingEx` возвращает найденный `TJSBinding` вместе с env;
  hot-опкоды используют `NameId` и не делают повторный `Find`. Reference для
  identifier кэширует binding и версию env (`TJSEnv.Version`); после
  добавления/удаления binding-а кэш инвалидируется.
- Hoisting: компилятор формирует пролог функции, создающий привязки `var` и функций.
- `arguments` — массивоподобный `Arguments`: индексы, `length`, `callee`;
  non-strict индексы mapped на параметры, strict — без mapping и с poison
  `callee` (M15).
- `Function.prototype.caller`/`arguments` — канонический per-realm
  `%ThrowTypeError%` (создаётся при `Setup`, frozen, общий с `callee` strict
  `arguments`); поздней подмены accessor-ов нет. Обычные non-strict
  script-функции (не arrow/method/class/generator/async/eval) получают
  собственные non-enumerable/non-configurable accessor-свойства `caller` и
  `arguments`: getter `caller` берёт `TJSFrame.CallerFunction` активного кадра
  (вызывающую функцию кадра, из байт-кода которого выполнен вызов; eval-кадры
  пропускаются по `TJSFunctionProto.IsEval`; native boundary и strict/новые
  виды функций дают `null`), getter `arguments` возвращает активный
  `arguments`-объект кадра или `null`; setter — `TypeError`.
- Вызов: создание окружения, биндинг параметров и `arguments`, нормализация `this`
  (strict: как передано; non-strict: null/undefined → глобальный объект,
  примитивы оборачиваются в wrapper по M58), рекурсивный запуск `RunFrame`.
- `new`: создание объекта с прототипом `F.prototype`, вызов, возврат объекта или `this`.
- Direct `eval(...)` использует текущее окружение (`FCurrentEnv`); alias/comma/
  `eval.call`/`eval.apply` — глобальное окружение (M30).

### 6.1. Байт-код

- Формат инструкции: 1 байт опкода + фиксированные операнды `int32` (little-endian).
- `TJSChunk`: буфер кода (`TMemoryStream`), пул констант (`TJSConstantList` на `TList`:
  значения, имена, прототипы функций), таблица `pc → строка/колонка`.
- Переходы — абсолютные байтовые смещения; прямые/обратные переходы патчатся
  через сохранённые позиции writer'а.
- `TJSFunctionProto`: chunk, имя, число параметров, strict-флаг, `max stack`,
  список обработчиков исключений.
- `jsopcode.pas` содержит опкоды, writer/reader и структуры chunk/прототипа.
- `jsdisasm.pas` печатает инструкции, константы, таблицу строк и вложенные
  прототипы; обработчики исключений в дамп пока не выводятся.
- Базовые группы опкодов: загрузка констант/имён/`this`, арифметика и сравнения,
  свойства и вызовы, переходы, `RETURN`/`THROW`, `FORIN_*`, `PUSH_SCOPE`/`POP_SCOPE`,
  стековые операции `DUP`/`SWAP`/`POP`.

### 6.2. Стековая VM

- Операндный стек — `TJSValueList` (наследник `TList`). Кадры — явные `TJSFrame`
  в `TJSFrameList` (proto, env, this, база стека, pc); вызовы script-функций
  рекурсивны.
- Переменные разрешаются по цепочке `TJSEnv`; операндный стек хранит только временные
  значения. Текущее окружение для direct eval хранится в `FCurrentEnv`.
- Вызов: стек `[this][callee][args...]` → `CALL argc`; вызов метода компилируется как
  `push obj; dup; getprop`, поэтому `this` уже на стеке.
- `new`: стек `[callee][args...]` → `CONSTRUCT argc`.
- `RETURN` завершает кадр; `break/continue` — обычные переходы.
- `with` — объектное окружение (`PUSH_SCOPE`/`POP_SCOPE`) с локальным стеком
  окружений; `for-in` — служебный `TJSForInIterator` на операндном стеке
  (`FORIN_INIT`/`FORIN_NEXT`).
- Ошибки VM и JS-исключения — через `EJSThrow` с позицией; script-функции
  вызываются через `TJSFunctionHost`.

## 7. Управление потоком

- `return`, `break`, `continue` компилируются в переходы (`RETURN` + `JMP`),
  а не в Pascal-исключения.
- Pascal-исключение используется только для JS `throw` — `EJSThrow`.
- `try/catch`: таблица обработчиков прототипа; VM находит обработчик по `pc`,
  сбрасывает операндный стек до базы кадра, кладёт значение исключения и прыгает.
- `finally`: тело компилируется **инлайн** на всех путях выхода (нормальный,
  `return`, `break`, `continue`); для `throw` компилятор синтезирует обработчик
  «выполнить finally → rethrow».
- `finally` с собственным завершением перекрывает предыдущее.

Поддерживаются: `if`, `do-while`, `while`, `for`, `for-in`, `switch`, `break`,
`continue`, `return`, `throw`, `try`, `with`, `debugger`, метки, пустой оператор,
блок, выражение-оператор.

## 8. Strict mode

- Директива `"use strict"` в начале программы/функции.
- Запрет `with`, octal-литералов и octal-escape в strict.
- Запрет `delete` неквалифицированного идентификатора (ошибка парсинга).
- Запрет дублирующихся имён параметров и `eval`/`arguments` как имён параметров/переменных.
- Запрет присваивания `eval`/`arguments`.
- `this` в strict-вызове не заменяется на глобальный объект.
- `arguments` в strict не связан с параметрами; `arguments.callee` в strict —
  poison accessor с `TypeError` (он же канонический `%ThrowTypeError%`,
  используемый `Function.prototype.caller/arguments`).
- Присваивание необъявленной переменной — `ReferenceError`.

## 9. Числа

Числа обрабатываются в двух местах:

- `jscore.pas`: `JSNumberToString` (подбор кратчайшего round-trip представления
  и экспоненциальные пороги ES5), `JSStringToNumber` (пробелы, `Infinity`, hex,
  десятичные числа), `JSArrayIndex`.
- `jsstdlib.pas`: `parseInt` (radix 2–36, префикс 0x), `parseFloat`, `isNaN`,
  `isFinite`, `Number.prototype.toString/toFixed/toExponential/toPrecision`,
  `NumberToRadix`.

`Number::toString` покрывает ES5-пороги, кратчайшую round-trip запись normal/
subnormal чисел и дробные radix 2–36; для radix ≠ 10 дробная запись
implementation-defined (степени двойки точные, остальные radix — до 32
разрядов). Остаточные пограничные случаи — §22.

## 10. Строки

- Внутреннее представление — `UnicodeString` (UTF-16, кодовые единицы).
- Все индексы, длины, срезы, `charAt/charCodeAt/fromCharCode` — в кодовых единицах.
- UTF-8 только в CLI, файлах и хост-API (`UTF8Encode`/`UTF8Decode`).
- Методы: `charAt`, `charCodeAt`, `indexOf`, `lastIndexOf`, `substring`, `substr`, `slice`,
  `toLowerCase`, `toUpperCase`, `toLocaleLowerCase`, `toLocaleUpperCase`,
  `localeCompare`, `concat`, `split`, `replace`, `match`, `search`, `trim`,
  `toString`, `valueOf`.
- Регистр — RTL Unicode simple mapping + SpecialCasing для `ß`/ligatures/
  `ŉ`/`ǰ`/final sigma (M27).

## 11. RegExp

`jsregex.pas`:

- парсинг шаблона ES5: литералы, классы символов, escapes (включая
  отрицательные `\D/\W/\S`, octal внутри класса и legacy-fallback вне его),
  группы и захваты, single/multi-digit backreferences, `^`, `$`, `\b`, `\B`,
  квантификаторы (жадные/ленивые), альтернатива, lookahead `(?=...)` / `(?!...)`;
- флаги `g`, `i`, `m`, `s`, `y`, `u`, `v`, `d`; `flags`/`sticky`/`dotAll`/
  `hasIndices` и sticky-exec с точным `lastIndex`; `u`/`v`, property escapes,
  named groups и lookbehind — практический объём §15.58–15.59;
- backtracking-матчер по кодовым единицам UTF-16;
- `exec`/`test`, `lastIndex`, массивы захватов, `index`, `input`;
- `\s/\S` покрывают полный ES5 WhiteSpace, class ignoreCase сравнивает
  Unicode lower/upper без мутации символа (M26);
- backtracking continuation-passing: alternatives/groups/quantifiers
  перебирают варианты, а не только первую удачную ветвь (M29).

Интеграция: `String.prototype.match/search/replace/split` с шаблонами замены
`$$`, `$&`, `` $` ``, `$'`, `$1…$99` и функцией-заменой.

## 12. Date

`jsdate.pas`:

- `TJSDate` хранит time value как `Double` (мс от 1970-01-01 UTC);
- конструктор: без аргументов, time value, ISO-строка, компоненты (local);
- геттеры UTC/local: `getFullYear/Month/Date/Day/Hours/...` и `getUTC*`;
- `Date.now`, `Date.parse` (базовый ISO-формат), `Date.UTC`;
- `toString`, `toUTCString`, `toISOString`, `toJSON`, `getTimezoneOffset`;
- `setTime`, локальные/UTC `set*`, `setYear`; `toLocaleString`,
  `toLocaleDateString`, `toLocaleTimeString`;
- локальная таймзона и форматирование — через `DateUtils`/`FormatDateTime`
  (результат зависит от locale RTL).

## 13. Встроенные объекты

Обязательные для ES5.1:

- `Object`, `Function`, `Array`, `String`, `Number`, `Boolean`;
- `Math`, `JSON`, `Date`, `RegExp`, `Error` и наследники;
- глобальные: `NaN`, `Infinity`, `undefined`, `parseInt`, `parseFloat`, `isNaN`,
  `isFinite`, `eval`, `encodeURI`, `encodeURIComponent`, `decodeURI`,
  `decodeURIComponent`, `escape`, `unescape`.

Object: `defineProperty`, `defineProperties`, `create`, `getPrototypeOf`,
`getOwnPropertyDescriptor`, `getOwnPropertyNames`, `keys`, `seal`, `freeze`,
`preventExtensions`, `isSealed`, `isFrozen`, `isExtensible`; ES2015–ES2017:
`is`, `assign`, `setPrototypeOf`, `getOwnPropertySymbols`, `values`, `entries`,
`getOwnPropertyDescriptors`.
Object.prototype: `toString`, `toLocaleString`, `valueOf`, `hasOwnProperty`,
`isPrototypeOf`, `propertyIsEnumerable`.

Array: `isArray`; prototype: `toString`, `concat`, `join`, `pop`, `push`,
`reverse`, `shift`, `slice`, `sort`, `splice`, `unshift`, `indexOf`,
`lastIndexOf`, `every`, `some`, `forEach`, `map`, `filter`, `reduce`, `reduceRight`.

Function.prototype: `toString`, `apply`, `call`, `bind`.
String: `fromCharCode`; prototype — см. §10.
Number: константы; prototype: `toString`, `valueOf`, `toFixed`,
`toExponential`, `toPrecision`.
Boolean.prototype: `toString`, `valueOf`.
Math: константы и функции ES5 плюс ES2015 `trunc/sign/cbrt/clz32/fround/imul/
hypot/expm1/log1p/log2/log10/acosh/asinh/atanh/cosh/sinh/tanh`.
JSON: `parse`, `stringify` (reviver/replacer, `toJSON`).
ES2015 коллекции: `Map`, `Set`, `WeakMap`, `WeakSet` (weak-pruning в GC).
`Promise`, `queueMicrotask` (микрозадачи выполняются на idle-границе).
`Reflect` (get/set/has/ownKeys/defineProperty/apply/construct и др.).
`Symbol.for/keyFor`, `Symbol.prototype`, well-known символы; `Array.from/of`,
`find/findIndex/fill/copyWithin/entries/keys/values`; `String.includes/
startsWith/endsWith/repeat/codePointAt/padStart/padEnd`, `String.raw`;
`Number.isFinite/isNaN/isInteger/isSafeInteger/parseInt/parseFloat` и
`MAX/MIN_SAFE_INTEGER`; оператор `**`/`**=`.

`Object.create` применяет второй аргумент через общий путь с
`Object.defineProperties`; с M18 сохранение атрибутов, валидация и переходы
descriptor-ов реализованы. `Number/Boolean.prototype.toLocaleString` и
Array/Date locale-формы реализованы; exotic Array/arguments остаются
ограничениями (см. §22).

## 14. Память и GC

Управляемые сущности: `TJSValue` (примитивы и объекты), `TJSEnv` и
`TJSFunctionProto`. GC — точный **stop-the-world mark & sweep** на экземпляр
движка; глобального состояния нет.

### 14.1. Арена и владение

- `TJSHeap` ведёт `FValues` (`TJSValueList`) и `FEnvs` (`TJSEnvList`).
- Все значения создаются через `TJSHeap.New...`; индивидуальное освобождение
  значений запрещено.
- `TJSObject` владеет `TJSPropertyMap`; `TJSProperty`/бакеты освобождаются
  деструктором объекта при sweep.
- `TJSEnv` владеет `TJSBinding`; значения в binding-ах не принадлежат окружению.
- `TJSHeap` владеет `TJSNameTable`; `NameId` уникален в пределах heap и не
  переиспользуется.
- `TJSFunctionProto` — отдельный refcount-объект (`TJSFunctionCode`), не `TJSValue`.
- Нативные объекты (`TJSForInIterator`, `TJSRegExp`, `TJSDate`, bound-функции)
  освобождают свои внутренние буферы деструкторами; пользовательских
  финализаторов в ES5 нет.

### 14.2. Корни

GC помечает достижимое из:

- глобального объекта и глобального окружения;
- фиксированных прототипов `TJSHeap` и статических `undefined/null/true/false`;
- защищённых хостом значений (`Protect`);
- стека VM и `with`-окружений;
- всех активных фреймов: `This`, окружение, `arguments`, прототип;
- окружений функций (`TJSFunction.Env`) и bound-полей;
- констант живых прототипов и вложенных прототипов;
- pending-прототипов `TJSEngine` (верхнеуровневые `Evaluate`);
- `EJSThrow.Value` не собирается, пока исключение активно.

Корни активных фреймов регистрируются через явный стек `TJSFrame`; это
исключает ситуацию, когда значение живёт только в Pascal-локальной переменной
`RunFrame`.

### 14.3. Триггер и безопасные точки

- Авто-GC включён по умолчанию.
- Счётчик `FAllocSinceGC` увеличивается на значения, окружения и прототипы.
- Порог адаптивный: `max(базовый, 2 × выживших)`; базовый порог по умолчанию
  100 000, минимум 10 000, настраивается хостом (`GCThreshold`).
- При превышении порога выставляется `FGCRequested`.
- Сборка разрешена только в безопасных точках VM:
  - обратные переходы циклов (`opJump`/условные переходы с target <= PC);
  - вход в `opCall`/`opConstruct` до снятия аргументов со стека;
  - вход в script-фрейм (`RunFrame`) после регистрации фрейма.
- Сборка не запускается, пока `FNativeDepth > 0` (нативные callbacks,
  геттеры/сеттеры, JSON и т.п.).
- Сборка не запускается, пока активно исключение (`FExceptionActive`).
  После входа в обработчик значение уже лежит на стеке, флаг снимается.
- Ручной `CollectGarbage` из нативного callback откладывается и возвращает 0.

### 14.4. Sweep и free-list

- Sweep уплотняет `FValues` и `FEnvs`; непомеченные объекты/окружения
  освобождаются.
- Непомеченные примитивы не уничтожаются, а попадают в `FFreeValues` (не более
  10 000 объектов); `NewNumber/NewString` переиспользуют их. Статические значения
  в free-list не попадают.
- Ёмкости списков при необходимости уменьшаются после sweep.
- `TJSHeap.Destroy` освобождает арену, окружения, free-list и защищённые записи.

### 14.5. Protect/Unprotect и контракт хоста

- `TJSEngine.Protect(Value): Int64` возвращает уникальный токен; токены не
  переиспользуются.
- Повторный `Protect` создаёт независимую защиту; `Unprotect` снимает ровно
  один токен. Неизвестный токен — `EArgumentException`.
- Защищённое значение и весь его достижимый граф не собираются.
- Без `Protect` значение, полученное из `Evaluate`/`GetGlobal`/callback,
  гарантированно живёт только до следующего `Evaluate`/GC. Хост обязан
  защищать всё, что хранит дольше.
- `UserData` не трассируется; если хост хранит там `TJSValue`, он обязан
  использовать `Protect`.
- Один экземпляр `TJSEngine` — один поток; `Protect`/`CollectGarbage` из другого
  потока запрещены.

### 14.6. Прототипы, константы и bound-функции

- `TJSFunctionCode` содержит refcount (`AddRef/Release`).
- `TJSFunction` script-функции делает `AddRef` на прототип; вложенные прототипы
  удерживаются родительским chunk и выжившими функциями.
- Верхнеуровневый прототип `Evaluate` отпускается на следующем `Evaluate`/GC.
  Прототипы `eval`/`Function` отпускаются после выполнения: замыкания держат
  вложенные прототипы через refcount.
- `TJSConstant.Value` — только примитивы. Функции и regexp хранятся отдельными
  видами констант; объектные литералы создаются опкодами. Это исключает
  шаринг объектов и циклы refcount.
- Bound-функции — обычные `TJSFunction` с `Target/BoundThis/BoundArgs`;
  отдельного внешнего списка `TBoundFunction` нет, поэтому GC может их собирать.

### 14.7. Статистика и отладка

- Публичные счётчики: живые значения/окружения, число сборок, последний
  собранный объём, количество защит.
- Под `{$IFDEF DEBUG_GC}` включаются poison свободных примитивов, проверки
  underflow refcount/native depth и запрет аллокаций во время sweep. В release
  эти проверки отсутствуют.
- Ограничения первой версии: STW-паузы, без поколений и инкрементальности;
  забытый `Unprotect` удерживает значение до `Destroy`.

## 15. Публичный API (`jsengine.pas`)

Движок представлен **единственным публичным классом `TJSEngine`**. Внутренние
классы (`TJSHeap`, `TJSObject`, `TJSVM`, ...) не входят в публичный API.
Практическое руководство для пользовательских программ — `docs/USER_API_MANUAL.md`.

```pascal
type
  TJSFunctionCallback = function(const This: TJSValue;
    const Args: TJSValueList; UserData: Pointer): TJSValue of object;

  TJSEngine = class
  public
    constructor Create;
    destructor Destroy; override;
    function Evaluate(const Source, SourceName: UnicodeString): TJSValue;
    function ExecuteFile(const FileName: UTF8String): TJSValue;
    function ParseJSON(const AJson: UnicodeString): TJSValue;
    function StringifyJSON(const AValue: TJSValue;
      ASpaces: Integer = 0): UnicodeString;
    function StringifyJSONValue(const AValue: TJSValue;
      ASpaces: Integer = 0): TJSValue;
    procedure RegisterFunction(const Name: UnicodeString;
      Callback: TJSFunctionCallback; UserData: Pointer = nil);
    function GetGlobal(const Name: UnicodeString): TJSValue;
    procedure SetGlobal(const Name: UnicodeString; const Value: TJSValue);

    function Protect(const AValue: TJSValue): Int64;
    procedure Unprotect(AToken: Int64);
    function CollectGarbage: Int64;

    property GCAutoEnabled: Boolean read GetGCAutoEnabled write SetGCAutoEnabled;
    property GCThreshold: Integer read GetGCThreshold write SetGCThreshold;
    property GCCollectionCount: Int64 read GetGCCollectionCount;
    property GCLiveValueCount: Integer read GetGCLiveValueCount;
    property GCLiveEnvCount: Integer read GetGCLiveEnvCount;
    property GCProtectedCount: Integer read GetGCProtectedCount;
    property GCLastCollectedCount: Int64 read GetGCLastCollectedCount;

    property Global: TJSObject read FGlobal;
    property LastError: UnicodeString read FLastError;
  end;
```

Значения на границе API передаются как `TJSValue`. `Evaluate`/`ExecuteFile`
возвращают completion value последнего выражения программы (или `undefined`);
при ошибке заполняется `LastError` и исключение пробрасывается дальше
(`EJSSyntaxError`, `EJSCompileError`, `EJSThrow`). `GetGlobal`/`SetGlobal`
работают со свойствами глобального объекта. JSON helpers используют
`JSON.parse`/`JSON.stringify` без reviver/replacer; stringify вызывает
`toJSON` под execution budget, отступы 0..10, ошибки/циклы дают `EJSThrow`;
`StringifyJSON` возвращает `''` для top-level `undefined`/function, а
`StringifyJSONValue` — канонический `undefined`. JSON-методы запрещены при
паузе отладчика. Движок не зависит от CLI и LCL.

`Protect` возвращает токен защиты. Значение, полученное хостом, без защиты
живёт только до следующего `Evaluate`/GC; для хранения между вызовами обязателен
`Protect` и последующий `Unprotect`. `CollectGarbage` выполняет сборку вручную,
возвращает число собранных значений/окружений и откладывается, если движок
находится внутри нативного вызова или активного исключения.

### 15.1. Изоляция и потоки

- Каждый `TJSEngine` владеет собственными heap, глобальным объектом, окружениями,
  компилятором и VM; экземпляры не разделяют изменяемое состояние.
- Один экземпляр не потокобезопасен для одновременного использования из разных
  потоков; разные потоки должны использовать разные экземпляры.
- Запрещены глобальные изменяемые таблицы, кэши и синглтоны (включая таблицу
  ключевых слов лексера). Ключевые слова — неизменяемая константная таблица или
  данные экземпляра.
- Ресурсы RTL должны использоваться в потокобезопасном режиме; никаких общих
  `TStringList`/`TList` между движками.

### 15.2. API Pascal-объектов (M12, реализовано)

Реализовано в `src/jshost.pas`; пользовательское руководство — в
`docs/USER_API_MANUAL.md` §6. FPC RTTI не даёт переносимого списка методов
класса и вызова произвольного метода. Поэтому API строится так:

- **методы регистрируются вручную** через типизированные адаптеры;
- **published-свойства** могут автоматически подключаться через `TypInfo`;
- движок не владеет Pascal-объектом: временем жизни управляет хост;
- JS видит обычный `TJSObject`, а не сырой Pascal-указатель.

#### Публичный API

```pascal
type
  TJSHostGetter = function(AObject: TObject): TJSValue of object;
  TJSHostSetter = procedure(AObject: TObject; const AValue: TJSValue) of object;
  TJSHostMethod = function(AObject: TObject; const AThis: TJSValue;
    AArgs: TJSValueList): TJSValue of object;

  TJSEngine = class
  public
    function NewNumber(const AValue: Double): TJSValue;
    function NewString(const AValue: UnicodeString): TJSValue;
    function NewBoolean(const AValue: Boolean): TJSValue;
    function NewObject: TJSObject;
    function NewArray: TJSArray;
    function UndefinedValue: TJSValue; inline;

    function WrapObject(AObject: TObject): TJSObject;
    function HasLiveWrapperForObject(AObject: TObject): Boolean;
    procedure DetachObject(AWrapper: TJSObject);

    procedure BindProperty(AWrapper: TJSObject; AObject: TObject;
      const AName: UnicodeString; AGetter: TJSHostGetter;
      ASetter: TJSHostSetter = nil;
      AEnumerable: Boolean = True; AConfigurable: Boolean = False);

    procedure BindMethod(AWrapper: TJSObject; AObject: TObject;
      const AName: UnicodeString; ACallback: TJSHostMethod;
      ALength: Integer = 0);

    procedure BindPublished(AWrapper: TJSObject; AObject: TObject);
  end;
```

`WrapObject` создаёт wrapper; `BindProperty`/`BindMethod` добавляют свойства и
методы; `DetachObject` обнуляет связь с Pascal-объектом, после чего обращения
из JS дают `TypeError`. `HasLiveWrapperForObject` — O(N)-скан живых значений
heap (`TJSHostObject.MatchesHostObject`), без Protect/GC-эффектов и без
разыменования `TObject`. `BindPublished` — опциональная автоматизация только
published-свойств; методы всё равно регистрируются через `BindMethod`.

#### Контракты

- **Владение.** Pascal-объект принадлежит хосту. GC освобождает только wrapper;
  хост не должен освобождать объект, пока wrapper или извлечённый метод живы.
  Перед освобождением нужно вызвать `DetachObject` или гарантировать, что JS
  больше не имеет ссылок.
- **GC.** Wrapper — обычный `TJSObject`; если хост хранит его между вызовами,
  нужен `Protect` или глобальная ссылка. Если Pascal-объект хранит `TJSValue`,
  хост обязан защищать его через `Protect`.
- **Методы.** `BindMethod` создаёт нативную функцию; `AObject` фиксируется в
  binding-записи, `AThis` — JS-wrapper. Извлечённый метод (`var f = obj.m`)
  должен удерживать wrapper живым; это обеспечивается трассировкой owner-а.
- **Ошибки.** Getter/setter/method поднимают `EJSThrow`, чтобы JS мог поймать
  исключение; обычные Pascal-исключения не становятся JS-исключениями.
- **Дескрипторы.** Свойства по умолчанию `configurable = false`; методы
  не writable/configurable, чтобы скрипт не подменил binding.
- **Проверка wrapper-а.** `HasLiveWrapperForObject` отвечает только на
  текущее наличие живого не-detached wrapper-а; не удерживает его, не
  возвращает и не заменяет `Protect`. Detached wrapper и карантин
  `DebugValueLifetime` не учитываются.
- **Потоки.** Binding принадлежит конкретному `TJSEngine`; обращения к
  Pascal-объекту выполняются в потоке этого движка.
- **Типы.** Явные адаптеры сами выполняют проверку и конверсию. Автоматический
  `BindPublished` поддерживает только простые published-свойства: Boolean,
  целые, Float/Double, string/UnicodeString, enum. `TDateTime`, records,
  collections, `TObject`-свойства и `var/out` — через явные binding-и.

#### Внутренняя реализация

Новый внутренний юнит `src/jshost.pas`; публичный класс движка остаётся один.

- `TJSHostObject = class(TJSObject)` хранит `FHost: TObject`, список
  binding-записей и флаг detached.
- `TJSHostFunction = class(TJSFunction)` хранит owner-wrapper и binding-запись;
  `TraceChildren` помечает owner, поэтому извлечённый метод не оставляет
  висячий указатель на запись.
- Getter/setter/method — нативные функции с общей binding-записью; wrapper
  владеет записями, а функции удерживают wrapper через GC-трассировку.
- `NewNumber/NewString/NewBoolean/NewObject/NewArray` дают хосту значения без
  доступа к `TJSHeap`; `UndefinedValue` возвращает канонический `undefined`
  этого экземпляра. Возвращённые значения подчиняются общему контракту
  `Protect`.
- `BindPublished` использует `TypInfo.GetPropList`/`GetPropValue`/
  `SetPropValue`; методы не обходятся, потому что FPC не предоставляет
  переносимого method-RTTI.
- `HasLiveWrapperForObject` сканирует живые значения `TJSHeap` через
  виртуальный `TJSHostObject.MatchesHostObject` (`not Detached` и
  `HostObject = AObject`); quarantine `DebugValueLifetime` в `FValues` не
  входит, JS-код/GC не запускаются.

### 15.2.1. Ленивое разрешение неизвестных идентификаторов (реализовано)

Хост может назначить `TJSEngine.OnResolveUnknownIdentifier`, чтобы движок
вызывал callback при чтении идентификатора, не найденного по всей цепочке
окружений (лексические bindings, `with`-объекты, глобальный объект и его
прототипы). Это позволяет лениво создавать JS-wrapper-ы Pascal-объектов (DOM и
т.п.) без предварительного заполнения глобального объекта.

```pascal
type
  TJSResolveUnknownIdentifierEvent = function(AEngine: TJSEngine;
    const AName: UnicodeString; out AValue: TJSValue): Boolean of object;

  TJSEngine = class
  ...
    property OnResolveUnknownIdentifier: TJSResolveUnknownIdentifierEvent
      read FOnResolveUnknownIdentifier write FOnResolveUnknownIdentifier;
  end;
```

Внутри `TJSHeap` хранится не зависящий от `jsengine` callback
`TJSUnknownIdentifierCallback` и флаг реентрантности
`FResolvingUnknownIdentifier`; `TryResolveUnknownIdentifier` вызывает
callback, при `True` подставляет `FUndefined` для `nil` и материализует
значение. Порядок:

1. При `OnResolveUnknownIdentifier = nil` поведение и горячий путь не
   меняются: хук проверяется только на ветке неразрешённого имени.
2. Если callback вернул `False`, сохраняется обычная семантика отсутствующего
   идентификатора: чтение даёт `ReferenceError: <name> is not defined`,
   `typeof <name>` — `'undefined'` (при этом хук для `typeof` вызывается).
3. Если callback вернул `True`, но `AValue = nil`, значение трактуется как
   `undefined`; имя существует как глобальное свойство.
4. Если callback сам создал свойство с этим именем (`SetGlobal`/define),
   используется существующее значение, а не `AValue`.
5. Иначе значение материализуется как собственное свойство глобального
   объекта с флагами `writable = true`, `enumerable = true`,
   `configurable = true` (`DefineDataProperty`). Если глобальный объект не
   расширяемый и свойство не создано, значение возвращается для текущего
   чтения без кэширования; следующее чтение снова вызовет хук.
6. Отрицательный результат не кэшируется. После успешной материализации
   повторные чтения/записи идут обычным путём глобального объекта; `delete`
   разрешён (`configurable = true`) и следующее чтение снова вызывает хук.

Хук вызывается только при чтении идентификатора: обычное выражение, вызов,
`new`, `instanceof`, унарные/бинарные операции, `typeof`, чтение в
составном присваивании и `++/--`, direct `eval`/`Function`/module-код при
поиске до глобального окружения. Он **не** вызывается, если имя найдено
(даже со значением `undefined`), найдено в `with`, находится в TDZ,
при чистом присваивании (`Foo = 1`), `delete Foo`, цели `for (Foo in/of ...)`,
доступе к свойству `globalThis.Foo`/`this.Foo`, а также при отладочной
инспекции `DebugGetVariable`/`DebugVariableState` (`DebugEvaluate` исполняет
JS и может вызвать хук естественным образом).

В dynamic scope (`with`/direct `eval`) `TJSNameReference` для неразрешённого
имени хранит `RefGlobalEnv`; после успешного хука в `opGetRefValue` ссылка
обновляется на глобальное object-окружение (`RefEnv := RefGlobalEnv`,
`RefBinding := nil`, `RefVersion := RefEnv.Version`), поэтому последующая
запись/инкремент пишут в материализованное свойство. В static scope
`GetBindingValueId` материализует свойство, а `SetMutableBindingId` находит его
как глобальное. `opPutRefName`/`opPutRefKeepOld` не вызывают хук для чистой
записи.

Контракт callback-а: выполняется синхронно в потоке движка во время VM;
запрещено вызывать `Evaluate`/`ExecuteFile`/`EvaluateModule`/`ProcessDeferred`/
`CollectGarbage`; значения создаются только в heap-е этого движка (допустимы
`NewNumber/NewString/WrapObject/NewObject` и т.п.); `EJSThrow` пробрасывается
как JS-исключение без частичной материализации; прочие Pascal-исключения
распространяются наружу; повторный вход в `TryResolveUnknownIdentifier` во
время callback-а возвращает `False` (защита от рекурсии, флаг сбрасывается в
`finally`). Хук не превращает глобальный объект в Proxy: `globalThis.name` и
`Object.getOwnPropertyNames` не вызывают его до первого чтения идентификатора.
Worker-движки не наследуют хук хоста (per-engine настройка). Подробное
руководство и примеры — `docs/USER_API_MANUAL.md` §13; тест —
`tests/lazy_identifier_test.lpr`.

### 15.2.2. Ленивые host-свойства, индексированные свойства и кэш wrapper-ов (реализовано)

**Решения.**
- `OnResolveUnknownIdentifier` сохраняется без изменения сигнатуры; добавляется
  новый per-engine callback `OnResolveUnknownProperty` для чтения отсутствующего
  обычного свойства на host-wrapper-е. Callback получает `AOwner: TJSObject`
  (wrapper-владелец или `nil`) и `AOwnerHost: TObject` (Pascal-объект владельца
  или `nil`), имя свойства и `out AValue: TJSValue`. `True` означает, что
  свойство разрешено; `False` — обычная семантика отсутствующего свойства.
  `OnResolveUnknownProperty` работает только на чтение: запись/удаление/`in`
  идут через обычные механизмы (`BindProperty`, `BindIndexedProperty`,
  `configurable`).
- Успешный результат `OnResolveUnknownProperty` материализуется как собственное
  data-свойство владельца с флагами `writable=true`, `enumerable=true`,
  `configurable=true` (как у `OnResolveUnknownIdentifier`). Если callback уже
  создал свойство, используется оно; отрицательный результат не кэшируется;
  нерасширяемый владелец не кэширует значение; `nil` при `True` трактуется как
  `undefined`; `EJSThrow` пробрасывается без частичной материализации;
  реентрантность защищается отдельным/общим флагом в `TJSHeap`.
- Все host-wrapper-ы кэшируются движком в per-engine слабом кэше
  `TObject -> TJSObject` (наследник `TList` в `TJSHeap`). Кэш не является
  GC-корнем: записи для непомеченных wrapper-ов удаляются до `Sweep`.
  `TJSEngine.WrapObject` возвращает существующий живой не-detached wrapper или
  создаёт новый; `DetachObject` снимает запись из кэша. Добавляется
  `TJSEngine.DetachHostObject(AObject: TObject): Boolean` для отцепления без
  хранения указателя на wrapper. Host по-прежнему использует `Protect`, если
  хранит `TJSValue`/`TJSObject` в Pascal-поле между вызовами; wrapper-ы живут по
  общим правилам GC.
- Индексированные Pascal-свойства (`property Page[AIndex: ...]`) привязываются
  через `TJSEngine.BindIndexedProperty(AWrapper, AObject, AName, AGetter,
  ASetter)`. Getter/setter принимают `const AIndex: TJSValue` — индекс любого
  JS-типа сохраняется как исходное значение. Индексированные свойства хранятся
  в `TJSHostObject` отдельно от обычных:
  - обычное чтение `Content.Page` без индекса даёт `TypeError`;
  - `Content.Page[12]` вызывает indexed getter с индексом `12`;
  - `Content.Page[12] = v` вызывает indexed setter (без setter-а — обычная
    семантика read-only accessor-а; в strict — `TypeError`);
  - `Content.Page[12].Text = "..."` получает wrapper `Page[12]` и пишет обычное
    свойство `Text` его wrapper-а.
- Синтаксис `base.Name[index]` / `base[expr][index]`: компилятор в контексте
  базового member-выражения перед вычисляемым `[index]` использует специальный
  путь получения базового значения (`opGetIndexedBaseProp` и динамический
  вариант). Для host-wrapper-а с индексированным `Name` движок возвращает
  внутренний GC-объект `TJSIndexedPropertyRef`, трассирующий owner-wrapper;
  `opGetPropDyn`/`opPutPropDyn` видят этот ref и вызывают getter/setter с
  исходным `TJSValue`-индексом. Обычные объекты и обычные свойства идут прежним
  путём с сохранением порядка вычисления и side effects. `opGetIndexedBaseProp`
  не возвращает ref для обычного `Get`, поэтому `var p = Content.Page;`
  по-прежнему бросает `TypeError`.
- Поддерживаются составные операции (`+=`, `-=`, `*=`, `/=`, `%=`, `**=`,
  `<<=`, `>>=`, `>>>=`, `&=`, `|=`, `^=`, `&&=`, `||=`, `??=`) и `++/--` для
  индексированных свойств: базовый объект и индекс вычисляются один раз,
  getter и setter вызываются по одному разу. `delete Content.Page[12]` в этот
  этап не входит.
- `BindPublished` пытается автоматически привязывать published-индексированные
  свойства, если это позволяет RTTI; если FPC `TypInfo` не даёт динамический
  индекс, такие свойства пропускаются (без создания некорректного обычного
  свойства) и привязываются через `BindIndexedProperty`.

**Реализация.** Слабый кэш wrapper-ов, `WrapObject`/`DetachHostObject`/
`HasLiveWrapperForObject` и `host_test`; `OnResolveUnknownProperty` в
`TJSHeap`/`TJSEngine` с хуками в `TJSObject.Get/GetById` и материализацией
(`lazy_property_test`); `TJSHostObject` indexed entries,
`BindIndexedProperty`, `TJSIndexedPropertyRef`, opcode/компилятор/VM и
составные операции (`indexed_property_test`). FPC не допускает published
индексированные свойства, поэтому `BindPublished` их не привязывает — только
явный `BindIndexedProperty`. Проверки: `./compile.sh`, релевантные тесты
`./tests/run_tests.sh`.

Пример использования: корневой callback создаёт wrapper `MyDocument`;
`OnResolveUnknownProperty` для `Content` возвращает wrapper с привязанным
индексированным `Page` (`BindIndexedProperty`); `Page` getter возвращает
кэшированный wrapper страницы с привязанным `Text`; в JS:

```js
MyDocument.Content.Page[12].Text = 'This is text';
MyDocument.Content.Page[12] = otherPage;
```

Те же механизмы позволяют реализовать DOM-подобную объектную модель в
пользовательских скриптах: wrapper-ы узлов создаются по требованию при обходе
`document.body.children[0]`, а `OnResolveUnknownProperty` разрешает `body`,
`parentNode` и другие отсутствующие свойства; полный пример —
`docs/USER_API_MANUAL.md` §8.3.14.

### 15.3. Очередь отложенных вызовов (M13/M13.4/M17, реализовано)

Движок не должен запускать таймеры или фоновые потоки самостоятельно. Вместо
этого добавляется **per-engine очередь отложенных вызовов**: JS-функции
ставятся в очередь, а хост вызывает их, когда движок свободен.

Это даёт основу для:

- `setTimeout`/`setInterval`/`clearTimeout`/`clearInterval`;
- сообщений и событий между хостом и JS (`postMessage`, event bus);
- completion-callback асинхронного I/O, сети, БД, файловых операций;
- маршалинга вызовов из рабочих потоков в поток движка;
- `requestAnimationFrame`, debounce/throttle и UI-очередей;
- будущих `queueMicrotask`/Promise-задач;
- детерминированных тестов с виртуальным временем.

#### Публичный API

```pascal
type
  TJSEngine = class
  public
    function PostCall(const ACallback: TJSValue; const AThis: TJSValue;
      AArgs: TJSValueList): Int64;
    function PostMessage(const ACallback, AData: TJSValue): Int64;

    function SetTimeout(const ACallback: TJSValue; ADelayMs: Integer;
      AArgs: TJSValueList = nil): Int64;
    function SetInterval(const ACallback: TJSValue; AIntervalMs: Integer;
      AArgs: TJSValueList = nil): Int64;
    function ClearDeferred(AToken: Int64): Boolean;

    function ProcessDeferred(AMaxCalls: Integer = 0;
      AStopOnError: Boolean = False; ANowMs: Int64 = -1): Integer;
    function NextDeferredDueMs: Int64;
    property DeferredCount: Integer read ...;
    property DeferredErrorCount: Int64 read ...;
  end;
```

Семантика:

- `PostCall` ставит один вызов в очередь немедленно; `PostMessage` — частный
  случай с одним аргументом.
- `SetTimeout`/`SetInterval` используют монотонное время (`GetTickCount64`).
  `ADelayMs < 0` трактуется как 0; интервал меньше 1 мс — как 1 мс.
- `ProcessDeferred` выполняет только готовые вызовы. `AMaxCalls = 0` означает
  «все готовые на текущий момент», но не ждёт будущих таймеров.
  `ANowMs >= 0` позволяет подставить виртуальное время для тестов.
- `NextDeferredDueMs` возвращает абсолютное монотонное время ближайшего
  таймера или -1, если очередь пуста; хост может использовать это для `select`/
  `sleep` в своём event loop.
- `ProcessDeferred` можно вызывать только когда движок свободен: нет активных
  фреймов, нативных вызовов и активного исключения. Иначе — `EInvalidOp`.
- Ошибка callback-а не должна ломать весь event loop: по умолчанию она
  записывается в `LastError`, увеличивает `DeferredErrorCount`, очередь
  продолжает работу. `AStopOnError = True` останавливает проход после первой
  ошибки.
- `ClearDeferred` возвращает `False` для неизвестного/уже выполненного токена.
- Очередь не запускает потоки и не спит; хост сам вызывает `ProcessDeferred` из
  своего event loop.

#### Владение и GC

- Записи очереди содержат `Callback`, `This` и аргументы. Пока запись жива,
  `TJSEngine.MarkExtraRoots` помечает эти значения как GC-корни.
- `TJSValueList` аргументов копируется в запись; вызывающий может освободить
  свой список сразу после `PostCall`.
- После извлечения записи из очереди она не является корнем; значения
  защищены от GC на время вызова через обычный native-depth механизм.
- Токены уникальны (`Int64`) и не переиспользуются.
- Очередь принадлежит конкретному `TJSEngine`; глобального состояния нет.
  Кросс-поточная постановка `PostCall`/`PostMessage` реализована в M13.4:
  очередь защищена критической секцией. Callback/this/args должны быть
  созданы и защищены `Protect` в потоке движка; `Evaluate`, `ProcessDeferred`,
  отладчик и события по-прежнему вызываются только потоком-владельцем.

#### Внутренняя реализация

Новый внутренний юнит `src/jsdefer.pas`:

- `TJSDeferredEntry` — вид (`call/timeout/interval`), callback, `this`, args,
  `DueMs`, `IntervalMs`, `Token`, `Cancelled`;
- `TJSDeferredList = class(TList)` — очередь; для таймеров хранится в порядке
  возрастания `DueMs` (вставка с линейным поиском, без динмассивов);
- `TJSDeferredQueue` — per-engine: `Post`, `Clear`, `NextDue`, `PopDue`,
  `Reschedule`, `Count`;
- `TJSEngine` владеет очередью, выделяет токены, маркирует записи в
  `MarkExtraRoots`, освобождает очередь в `Destroy`;
- `ProcessDeferred` извлекает запись, выполняет callback через
  `TJSFunction.Call`, затем при необходимости переставляет interval;
- при `setInterval` callback может отменить собственный токен: после вызова
  проверяется `Cancelled`; если токен отменён, запись не возвращается в очередь;
- при ошибке callback-а interval по умолчанию продолжает жить, если не был
  отменён.

#### Глобальные JS-функции таймеров (M17)

`TJSEngine` устанавливает глобальные:

- `setTimeout(callback, delay, ...args)`;
- `clearTimeout(id)`;
- `setInterval(callback, interval, ...args)`;
- `clearInterval(id)`.

Это host-extension, не часть ES5. Поддерживаются только function-callback;
строковый код (`setTimeout("...")`) в первой версии не поддерживается.
В базовой реализации host-API `SetTimeout`/`SetInterval` использует
`this = undefined`. Без вызова `ProcessDeferred` таймеры не срабатывают: CLI по
умолчанию остаётся синхронным, а встраиваемое приложение само управляет event
loop. Глобальные JS-функции `setTimeout`/`setInterval`/`clearTimeout`/
`clearInterval` установлены в M17 и работают только через `ProcessDeferred`.

#### Что ещё даёт эта техника

- `postMessage`/очередь UI-событий;
- `requestAnimationFrame`/`setImmediate` как host-расширения;
- отложенные команды «выполнить после текущего Evaluate»;
- событийные шины и подписки (host → JS и JS → host);
- асинхронные completion-callback-и без изменения VM на корутины;
- ограничение/приоритизация задач (несколько очередей или приоритет в записи);
- тестовый event loop с виртуальным временем.

Не входит в M13: Promise/async/await, корутины, вытесняющая многозадачность и
автоматический фоновый таймер-поток.

### 15.4. Отладчик и пошаговое выполнение (M14)

Отладчик встраивается в VM и публичный API `TJSEngine`; отдельного публичного
класса нет. Режим отладки выключен по умолчанию и не влияет на обычное
исполнение.

#### Возможности

- точки останова по `sourceName:line`, по входу в функцию и условные
  (`condition`);
- `ignore count`, temporary breakpoint, включение/выключение;
- пауза по исключению (`throw`/uncaught), ручная пауза, pause on entry;
- пошаговое выполнение: step into, step over, step out, run to line;
- стек вызовов: имя функции, source/line/column, `this`, выбор кадра;
- просмотр переменных: locals, closure, global, `arguments`, `with`;
- изменение переменных в выбранном кадре;
- вычисление выражения в выбранном кадре (debug eval);
- watch-выражения — на стороне хоста через `DebugEvaluate`;
- отладочные события через callback хоста.

#### Публичный API (реализовано)

```pascal
type
  TJSDebugPauseReason = (dprBreakpoint, dprStep, dprPause, dprEntry,
    dprException, dprCall, dprReturn, dprThrow);
  TJSDebugEvent = procedure(AEngine: TJSEngine;
    AReason: TJSDebugPauseReason) of object;

  TJSEngine = class
  public
    property DebugEnabled: Boolean;
    property DebugPaused: Boolean;
    property DebugCurrentSource: UnicodeString;
    property DebugCurrentLine: Integer;
    property DebugCurrentColumn: Integer;
    property DebugBreakOnException: Boolean;
    property DebugBreakOnUncaughtException: Boolean;
    property DebugBreakOnCall: Boolean;
    property DebugBreakOnReturn: Boolean;
    property DebugPauseReason: TJSDebugPauseReason;
    property DebugCurrentException: TJSValue;
    property DebugReturnValue: TJSValue;
    property OnDebugPause: TJSDebugEvent;

    function SetBreakpoint(const ASourceName: UnicodeString; ALine: Integer;
      const ACondition: UnicodeString = ''): Integer;
    function SetBreakpointEx(const ASourceName: UnicodeString; ALine: Integer;
      const ACondition: UnicodeString; AIgnoreCount: Integer;
      ATemporary: Boolean): Integer;
    function SetFunctionBreakpoint(const AFunctionName: UnicodeString;
      const ACondition: UnicodeString = ''): Integer;
    procedure SetBreakpointEnabled(AId: Integer; AEnabled: Boolean);
    procedure ClearBreakpoint(AId: Integer);
    procedure ClearAllBreakpoints;
    function DebugBreakpointCount: Integer;
    function DebugBreakpointHitCount(AId: Integer): Int64;

    procedure DebugPause;
    procedure DebugContinue;
    procedure DebugStepInto;
    procedure DebugStepOver;
    procedure DebugStepOut;
    procedure DebugRunToLine(ALine: Integer);

    function DebugSourceText(const ASourceName: UnicodeString): UnicodeString;
    function DebugFrameCount: Integer;
    function DebugFrameName(AIndex: Integer): UnicodeString;
    function DebugFrameSource(AIndex: Integer): UnicodeString;
    function DebugFrameLine(AIndex: Integer): Integer;
    function DebugFrameColumn(AIndex: Integer): Integer;
    function DebugFrameThis(AIndex: Integer): TJSValue;

    function DebugLocalCount(AIndex: Integer): Integer;
    function DebugLocalName(AIndex, AItem: Integer): UnicodeString;
    function DebugLocalValue(AIndex, AItem: Integer): TJSValue;
    function DebugGetVariable(const AName: UnicodeString;
      AFrame: Integer = 0): TJSValue;
    procedure DebugSetVariable(const AName: UnicodeString;
      const AValue: TJSValue; AFrame: Integer = 0);
    function DebugEvaluate(const ASource: UnicodeString;
      AFrame: Integer = 0): TJSValue;
  end;
```

Публичный движок остаётся одним классом; типы причин паузы и callback
доступны через `jsengine`.

#### Семантика

- `OnDebugPause` вызывается в потоке движка в безопасной точке; хост из
  callback-а вызывает `DebugContinue`/`DebugStep*`. Call/return паузы
  включаются `DebugBreakOnCall`/`DebugBreakOnReturn`, throw — 
  `DebugBreakOnException`, uncaught — `DebugBreakOnUncaughtException`.
- Пока движок на паузе, `Evaluate`, `ProcessDeferred` и `CollectGarbage`
  запрещены; просмотр/изменение значений разрешены.
- Точки останова проверяются только при `DebugEnabled`; вне отладки VM не
  платит за проверки.
- Step over использует глубину фреймов: не останавливаться во вложенных
  вызовах; step out — до возврата в кадр вызывающего; run-to-line — до
  указанной строки текущего source.
- Условные breakpoint-ы вычисляются в кадре остановки; ошибка условия даёт
  паузу и `LastError`.
- Значения, полученные хостом при паузе, живут, пока жив кадр/движок; для
  хранения после `Continue` их нужно `Protect`.
- Отладчик однопоточный; удалённый протокол/UI — отдельный слой.

#### Внутренняя реализация

- `TJSFunctionProto` имеет `SourceName` и таблицу PC→line/column; реестр
  `sourceName → text` хранится в `TJSDebugger`.
- В `TJSVM.RunFrame` debug-hooks стоят перед инструкцией (line breakpoint/step/
  pause), при входе в кадр (function breakpoint/call event) и на `opReturn`
  (return event); `opThrow`/`ThrowError` дают throw/uncaught pause.
- Line breakpoint-ы проверяются на входе в строку, а не на каждой инструкции;
  обратный переход (`PC <= предыдущего`) снова открывает строку.
- Состояние отладчика — поля `TJSEngine`/`TJSVM`/`TJSDebugger`: breakpoint-ы,
  step-frame depth, pause reason, выбранный кадр; без глобального состояния.
- Инспекция переменных идёт по `TJSFrame.Env` и цепочке `TJSEnv`; изменение
  выполняется через `SetMutableBinding`/`TJSObject.Put`.
- `DebugEvaluate` компилирует выражение и исполняет его в окружении и `this`
  выбранного кадра, импортируя private source→target mapping из прототипа
  кадра; поэтому `this.#x` доступен внутри класса. На время вычисления debug
  hooks и GC подавлены.
- Breakpoint-ы хранятся в per-engine списке; source/line сравниваются после
  `LineForPC`; условные выражения кэшируются как прототипы.

### 15.5. ES5-пробелы: arguments, Object.create, locale (M15, реализовано)

Следующий этап после M14 закрывает три практических пробела ES5.1.

#### arguments

- Non-strict `arguments` — экзотический объект `Arguments`:
  индексированные свойства, `length`, `callee` (writable, non-enumerable).
- Для `index < min(argc, paramCount)` индекс отображается на binding параметра:
  чтение/запись `arguments[index]` и параметра видят одно значение.
- `delete arguments[index]` удаляет свойство и разрывает отображение.
- `arguments.length` — обычное writable/configurable data-свойство; его
  изменение не выполняет ArraySetLength и не удаляет индексы.
- Strict `arguments` не отображается на параметры; `callee` — accessor,
  выбрасывающий `TypeError`.
- `Object.prototype.toString.call(arguments)` даёт `[object Arguments]`.
- Реализация: `TJSArguments` (наследник `TJSArray`) в `jsvm`, с трассировкой
  окружения и refcount-ом прототипа функции.
- Ленивое создание: `TJSFunctionProto.NeedsArguments` выставляется
  компилятором при обращениях к `arguments` (включая `typeof`, assignment,
  destructuring, delete, for-in); arrow-функции наследуют owner внешней
  non-arrow функции, direct `eval`/`with` форсируют флаг. VM создаёт объект
  только при флаге; при активном отладчике — всегда, чтобы кадр видел
  `arguments`. Параметр с именем `arguments` по-прежнему подавляет объект.
- Legacy-свойства `caller`/`arguments` живут на самих non-strict
  script-функциях (см. §6), поэтому `Function.prototype.caller/arguments`
  могут быть каноническим `%ThrowTypeError%` без поздней подмены и без
  «отравления» sloppy-функций после strict `eval`/strict `arguments`.

#### Object.create / defineProperties

- `Object.create(proto, properties)` при наличии второго аргумента применяет
  дескрипторы так же, как `Object.defineProperties`.
- Перебираются все собственные имена свойств объекта дескрипторов, а не только
  enumerable; каждый дескриптор обязан быть объектом, иначе `TypeError`.
- Общий helper используется `Object.create` и `Object.defineProperties`.
- Полный `[[DefineOwnProperty]]` по-прежнему остаётся отдельной задачей.

#### Locale-методы

- `Array.prototype.toLocaleString`: элементы через их `toLocaleString`,
  `null/undefined` дают пустую строку, разделитель — запятая.
- `Number.prototype.toLocaleString` и `Boolean.prototype.toLocaleString`
  пока эквивалентны `toString` (без RTL-форматирования).
- `String.prototype.toLocaleLowerCase/toLocaleUpperCase` используют RTL
  Unicode simple case mapping (M24).
- `Date.prototype.toLocale*` уже реализованы через RTL `FormatDateTime`.
- Special casing и locale-специфичное числовое форматирование остаются
  ограничением.

### 15.6. Файловый ввод-вывод как opt-in расширение (M16, реализовано)

Файловые операции не входят в ECMA-262 5.1 и не должны быть частью базового
движка. Этап оформляется как расширение, которое хост подключает только при
необходимости; без подключения глобальные `fs`/`readFile`/`writeFile`
отсутствуют.

#### Принципы

- Публичный класс остаётся один — `TJSEngine`; включение расширения — его
  явные методы, реализация — внутренний юнит `src/jsfs.pas`.
- Расширение per-engine: корневой каталог, права и состояние — поля экземпляра;
  глобального состояния и общих файловых кэшей нет.
- По умолчанию выключено. При включении требуется явный sandbox-root; пути
  трактуются относительно него.
- Абсолютные пути вне root, `..`-выход и symlink/junction-компоненты
  (Unix `fpReadLink`; Windows `FILE_ATTRIBUTE_REPARSE_POINT`) отклоняются.
  Проверка канонического пути выполняется до операции.
- Текст на границе — UTF-8, внутри движка `UnicodeString`; бинарный API
  передаёт сырые байты через `ArrayBuffer`/typed array/`DataView` без
  декодирования.
- Ошибки — типизированные JS-исключения (`EJSThrow`), без `Halt` и утечек
  Pascal-исключений наружу.
- Файловые значения никогда не становятся неявными GC-корнями; возвращаемые
  строки/массивы принадлежат heap движка.

#### Публичный API

```pascal
type
  TJSFileSystemOptions = set of (fsoRead, fsoWrite, fsoCreate, fsoDelete,
    fsoList, fsoMeta);

  TJSEngine = class
  public
    procedure EnableFileSystem(const ARootDir: UnicodeString;
      AOptions: TJSFileSystemOptions);
    procedure DisableFileSystem;
    property FileSystemEnabled: Boolean;
    property FileSystemRoot: UnicodeString;
  end;
```

После включения в глобальный объект устанавливается `fs` (если он ещё не
занят). Реализованный набор синхронных функций:

- `fs.readFile(path[, encoding])` — текст (по умолчанию UTF-8);
- `fs.writeFile(path, data[, encoding])`, `fs.appendFile(...)` (также
  принимают `ArrayBuffer`/typed array/`DataView`);
- `fs.readFileBinary(path)` (`ArrayBuffer`), `fs.writeFileBinary`/
  `fs.appendFileBinary` — сырые байты без UTF-8-декодирования;
- `fs.exists(path)`, `fs.stat(path)` (size/mtime/isFile/isDirectory);
- `fs.remove(path)`, `fs.rename(old, new)`;
- `fs.mkdir(path)`, `fs.rmdir(path)`, `fs.readDir(path)`.

Опции фильтруют доступ: например, `fsoRead` без `fsoWrite` делает запись
`TypeError`/`Error`; `fsoList` управляет `readDir`. `stat` может возвращать
обычный объект ES5.

#### Асинхронность

Синхронное ядро M16 не создаёт скрытых потоков. Async callback-формы (M23)
выполняют операцию сразу, а `(err, result?)` ставят в per-engine deferred-
очередь; callback вызывается только из `ProcessDeferred`. Успех даёт
`err = null`, ошибка — JS-значение исключения или строка. F12 добавляет
host-driven worker runtime, но файловый I/O внутри worker-а по-прежнему
синхронный; настоящий параллельный fs I/O остаётся вне подмножества.

### 15.7. Глобальные JS-таймеры (M17, реализовано)

Поверх очереди M13 добавляются привычные JS-функции `setTimeout`,
`setInterval`, `clearTimeout`, `clearInterval`. Фоновых потоков нет: callback
выполняется только через `ProcessDeferred`, когда хост вызывает его в своём
event loop.

- `setTimeout(callback, delay[, ...args])` и
  `setInterval(callback, delay[, ...args])` возвращают числовой token.
- `delay` приводится к числу: NaN/negative → 0, верхняя граница — `Integer`.
- Дополнительные аргументы копируются в запись очереди (GC-корни).
- `clearTimeout`/`clearInterval` принимают token; неизвестный/некорректный
  token — no-op.
- Callback не-функция даёт `TypeError`.
- `this` для callback-а остаётся `undefined`/глобальным для non-strict, как в
  текущем `SetTimeout`.
- CLI/REPL сами таймеры не крутят: для срабатывания хост обязан вызвать
  `ProcessDeferred`; это сохраняет однопоточную модель M13.
- Состояние таймеров per-engine, глобального изменяемого состояния нет.

Реализовано в `TJSEngine`: `SetupTimerFunctions` ставит четыре глобальные
функции, token-ы соответствуют M13. Критерии покрыты `deferred_test`:
аргументы, очистка interval, TypeError для не-функции и GC-корни.

### 15.8. Полный DefineOwnProperty (M18, реализовано)

`Object.defineProperty`/`defineProperties`/`create` используют полный
`DefineOneProperty` для JS-дескрипторов. Внутренние вызовы
`DefineDataProperty`/`DefineAccessorProperty` для встроенных объектов не
изменены.

- Валидация: нельзя смешивать `value/writable` с `get/set`; `get/set` должны
  быть функциями или undefined; иначе `TypeError`.
- Для нового свойства отсутствующие атрибуты — false/undefined; для
  существующего — сохраняются, если поле не указано.
- Non-configurable: запрещены смена enumerable/configurable, смена типа
  data/accessor, включение writable и изменение значения при writable=false;
  одинаковое значение/функция допускаются.
- Configurable: разрешены переходы data↔accessor и изменение присутствующих
  полей с ES5-дефолтами.
- SameValue для значений/функций (NaN равен NaN).
- Ошибки — `TypeError`; неудачное определение не должно частично менять
  свойство.
- Ограничения первой версии: exotic `Array.length` и mapped `arguments`
  обрабатываются только на уровне обычных свойств; их специальные алгоритмы
  остаются отдельной задачей.

Реализовано и покрыто `define_property.js`: сохранение атрибутов,
non-configurable переходы, data/accessor, невалидные дескрипторы и
nonextensible-объект; `freeze/getset/objects` остаются зелёными.

### 15.9. Точность Number-форматирования (M19, реализовано)

Два практических пробела `Number::toString`:

1. `Number.prototype.toString(radix)` сейчас печатает только целую часть и
   теряет дробь.
2. Для subnormal-чисел RTL `FloatToStrF` даёт не кратчайшую запись
   (`4.9e-324` вместо `5e-324`, `9.9e-324` вместо `1e-323`).

M19 исправляет оба случая, не меняя общий алгоритм для нормальных чисел.

- Radix 2–36: целая часть переводится длинным делением decimal-строки (работает
  и для больших double), дробная — multiply-by-radix. Для 2/4/8/16/32 запись
  точная, включая subnormal; для остальных radix — до 32 разрядов.
- Subnormal: из RTL-строки извлекаются digits/decimal exponent, затем
  перебираются более короткие округления; выбирается первая запись, которая
  читается обратно в тот же `Double` (round-trip).
- Отрицательный знак, NaN/Infinity и radix=10 сохраняют поведение.
- Остаточное ограничение: «идеальная» кратчайшая запись для не-степеней
  двойки остаётся приближённой.

Реализовано и покрыто `numbers2.js`: дробные radix 2/8/16, длинная binary-
дробь, `Number.MIN_VALUE`, соседние subnormal и отрицательный subnormal.

### 15.10. RegExp: class escapes и валидация (M20, реализовано)

В `ParseClass` escape-классы упрощены: `\D/\W/\S` внутри `[...]` теряли
дополнение, `\B` и `\1..\9` внутри класса давали NUL, а `{m,n}` с `m>n` не
проверялся.

M20 исправляет:

- `\d/\w/\s` и их отрицательные варианты внутри character class дают
  корректное объединение диапазонов; `[^\D]` работает как пересечение с
  дополнением.
- `\b` в классе — backspace; `\B` — литерал `B`; `\8/\9` — литералы.
- `\0` и `\1..\7` в классе читают до трёх octal-цифр (legacy-поведение).
- `{m,n}` с `n < m` даёт `SyntaxError`.
- Вне класса сохраняется текущая семантика backreference; multi-digit
  backreference и полный legacy-fallback для `\12` — отдельная задача.

Реализовано и покрыто `regex2.js`: отрицательные классы, `[^\D]`, `\B`,
octal в классе и `{2,1}`; `regex.js` остаётся зелёным.

### 15.11. RegExp: multi-digit backrefs и legacy octal (M21, реализовано)

Вне character class `\1..\9` читается как одна цифра, поэтому `\12` не
работает как backref на группу 12 и не откатывается в legacy octal.

M21 добавляет предварительный подсчёт capturing groups и разрешает decimal
escape после полного разбора шаблона:

- Сначала число читается как decimal (до 3 цифр). Если `1 <= N <= groupCount`,
  это backref N.
- Иначе включается legacy-fallback: `\1..\7` читают до трёх octal-цифр,
  `\8/\9` — identity; оставшиеся цифры становятся обычными литералами.
- `\0` и octal внутри класса ограничиваются тремя цифрами.
- Counting pass игнорирует `(?:`, lookahead, escaped-скобки и скобки в классах.

Реализовано и покрыто `regex3.js`: `\12` при 12 группах, `(a)\12` как octal,
`\1234`, `\8`, `\18`, octal в классе и fallback `\2`; `regex.js`/`regex2.js`
остаются зелёными.

### 15.12. Exotic DefineOwnProperty: Array.length и arguments (M22, реализовано)

M18 реализовал полный descriptor-путь для обычных объектов. Остались два
exotic-случая:

- `Array.length` — non-enumerable/non-configurable data-свойство с особым
  writable и truncation-поведением; сейчас его нет в `GetOwnProperty`, а
  `defineProperty` создаёт обычное свойство, не меняя реальную длину.
- mapped `arguments[index]` — после `Object.defineProperty` с data-value
  должен обновляться binding параметра; accessor-дескриптор должен разрывать
  mapping.

M22 добавляет:

- `TJSArray.LengthWritable`; `Put('length')` уважает флаг; defineProperty
  валидирует value/configurable/enumerable и запрещает writable=false→true.
- `Object.getOwnPropertyDescriptor(array, 'length')` и `getOwnPropertyNames`
  включают length; `freeze/seal` делают length non-writable.
- Виртуальный hook `TJSObject.PropertyDefined`; `TJSArguments` переопределяет
  его для mapped-index data/accessor.
- Полный ArraySetLength с остановкой на non-configurable индексе реализован
  в M25; отдельный boolean-результат наружу по-прежнему не возвращается.

Реализовано и покрыто `exotic.js`: defineProperty length, writable transitions,
getOwnPropertyDescriptor/getOwnPropertyNames, freeze и defineProperty на
mapped arguments; `arguments/define_property/freeze` остаются зелёными.

### 15.13. Async fs API поверх deferred-очереди (M23, реализовано)

Синхронное ядро M16 готово. M23 добавляет callback-формы без фоновых потоков:
операция выполняется сразу, результат/ошибка ставятся в per-engine очередь M13,
а JS-callback вызывается только из `ProcessDeferred`.

- `fs.readFile(path, callback)` / `fs.readFile(path, encoding, callback)`;
  `fs.readFileBinary(path, callback)` возвращает `ArrayBuffer`.
- `fs.writeFile`/`appendFile`/`writeFileBinary`/`appendFileBinary` с callback
  последним аргументом.
- `fs.stat/readDir/remove/rename/mkdir/rmdir` с callback последним.
- Callback получает `(err, result?)`; успех — `err = null`, ошибка — JS-значение
  из `EJSThrow.Value` или строка сообщения.
- Если операция/ошибка возникла до постановки, callback всё равно получает err.
- `exists` остаётся sync (deprecated-style в Node).
- `jsfs` получает `PostCallback` от `TJSEngine`; jsfs не знает deferred-класс
  напрямую и не хранит глобального состояния.
- Ограничение: операция блокирует поток до постановки callback; это async API
  по контракту, но не параллельный I/O. F12 worker runtime не делает fs
  асинхронным: настоящий параллельный fs I/O остаётся вне подмножества.

Реализовано и покрыто `fs_test`: read/write/stat/error callback, binary API,
отсутствие вызова до `ProcessDeferred`, аргументы и работа после
Disable/re-enable.

### 15.14. Unicode case mapping и locale-методы (M24, реализовано)

`StrUpper/StrLower` сейчас ASCII-only, поэтому `String.prototype.toUpperCase/
toLowerCase` и regex `ignoreCase` не работают с кириллицей/латиницей с
диакритикой.

M24:

- На Unix подключается RTL-менеджер `cwstring`; `StrUpper/StrLower`
  используют `UnicodeUpperCase/UnicodeLowerCase`.
- `toLocaleLowerCase/toLocaleUpperCase` идут тем же путём.
- `regex ignoreCase` для одиночных символов использует Unicode lower-case
  сравнение (ASCII-ветка остаётся быстрым путём).
- `localeCompare` может использовать `UnicodeCompareText` (результат
  нормализуется к -1/0/1).
- Ограничение: RTL simple case mapping не делает special casing (`ß` не
  разворачивается в `SS`), а locale-специфичное числовое форматирование
  Number/Boolean остаётся отдельной задачей.

Реализовано и покрыто `unicode.js`: Latin-1/кириллица в upper/lower,
locale-формы, `/i` и `localeCompare`; `stdlib2`/`regex` остаются зелёными.

### 15.15. Полный ArraySetLength (M25, реализовано)

Текущий truncate массива удаляет все индексы `>= newLen` без учёта
non-configurable элементов. ES5 ArraySetLength должен идти от старшего индекса
вниз, удалять configurable-элементы и при первой неудаче остановиться,
выставить `length = failedIndex + 1` и вернуть failure.

M25:

- `SetLengthValue(AValue, AThrow=True)` получает флаг throw.
- Сначала ищется максимальный non-configurable индекс `>= newLen`; удаляются
  только индексы выше него, length остаётся `badIndex + 1`.
- Если таких нет — удаляются все `>= newLen` и length обновляется.
- Non-strict assignment `arr.length = n` при неудаче не бросает; strict/
  defineProperty — `TypeError`.
- `TJSArguments.SetLengthValue` разрывает mapping даже при частичном/неудачном
  truncate через `finally`.
- Известное ограничение: ArraySetLength всё ещё не возвращает отдельный
  boolean наружу; JS-путь передаёт исключение через `AThrow`.

Реализовано и покрыто `array_length.js`: non-configurable хвост,
strict/non-strict assignment, defineProperty length и успешный truncate;
`exotic/freeze` остаются зелёными.

### 15.16. ES5 WhiteSpace и class ignoreCase (M26, реализовано)

`JSTrim` и regex `\s` покрывают только ASCII-пробелы, NBSP и line separators.
ES5 WhiteSpace включает U+1680, U+2000–U+200A, U+202F, U+205F, U+3000, U+FEFF.

M26:

- Добавляет `JSIsWhitespaceOrLineTerm` в jscore и использует его в `JSTrim`
  (`trim`, ToNumber/parseInt/parseFloat).
- Расширяет regex `\s` и complement `\S` (в т.ч. внутри класса) полным ES5
  WhiteSpace + LineTerminator.
- Исправляет `CharInClass` ignoreCase: вместо мутации `CC` на каждом диапазоне
  проверяются исходный символ и его Unicode lower/upper варианты.
- Остаточное ограничение: special casing (`ß`→`SS`) не входит.

Реализовано и покрыто `whitespace.js`: trim/parseInt, regex `\s`/`\S` на
U+1680/U+2000/U+3000/U+FEFF и class ignoreCase; остальные тесты зелёные.

### 15.17. Unicode special casing (M27, реализовано)

RTL `UnicodeUpperCase/UnicodeLowerCase` делает simple mapping, поэтому:
- `ß` остаётся `ß`, а не `SS`;
- лигатуры `ﬀﬁﬂﬃﬄﬅﬆ` не разворачиваются;
- греческая `Σ` в lower-case всегда `σ`, без final sigma.

M27 добавляет поверх RTL-маппинга минимальный ES5/Unicode SpecialCasing:

- upper: `ß→SS`, `ŉ→ʼN`, `ǰ→J̌`, ligatures `FB00–FB06`;
- lower: final sigma `Σ→ς` при наличии предыдущей cased-буквы и отсутствии
  следующей cased-буквы;
- остальные символы — simple mapping;
- regex `/i` продолжает использовать simple case folding (как в ES5 non-unicode).

Реализовано и покрыто `special_case.js`: ß, ligatures, ŉ, ǰ и три варианта Σ;
`unicode.js` и остальные тесты зелёные.

### 15.18. CLI-отладчик (M28, реализовано)

M14 дал программный debug API. M28 добавляет минимальный CLI поверх него:

- `JScript --debug file.js` (`-d`) запускает файл с `DebugEnabled`, паузой на
  входе и `DebugBreakOnException`.
- В паузе читаются команды из stdin: `b line [condition]`, `d id`,
  `c/continue/run`, `s/step`, `n/next`, `o/out`, `r line`, `bt`, `l`,
  `p expr`, `q/quit`, `h/help`.
- `b` использует `DebugCurrentSource`; при остановке печатается reason и
  source:line:column.
- Prompts `(dbg) ` только на TTY; pipe-режим даёт детерминированный вывод.
- `q`/EOF бросают внутренний `EDebugQuit` и раскручивают выполнение.
- Ограничение: это line-oriented CLI без history/remote protocol/UI.

Реализовано и покрыто pipe-тестом `debug_cli`: initial pause, breakpoint,
`p i`, удаление breakpoint и продолжение; `debug_test` и остальные тесты
зелёные.

### 15.19. Полный RegExp backtracking (M29, реализовано)

Текущий backtracking не продолжает альтернативу после успешного выбора ветви:
`/(a|ab)c/` на `abc` сначала берёт `a`, затем не умеет вернуться к `ab` и даёт
`null`. Аналогично quantifier не переоткрывает альтернативы внутри атома.

M29 заменяет первый-success matcher на continuation-passing:

- `TRegCont.Run(pos)` — продолжение остатка pattern;
- `MatchSeqCont/MatchAltCont/MatchAtomCont/MatchQuantCont` пробрасывают
  continuation и перебирают варианты до успеха;
- groups/lookahead/backrefs восстанавливают captures при неудаче;
- quantifier перебирает повторы и альтернативы атома, zero-length защищён от
  бесконечности;
- top-level `ExecAt` использует final-continuation для фиксации end pos.

Реализовано и покрыто `regex4.js`: `(a|ab)c`, вложенные альтернативы,
greedy/lazy quantifiers, captures/lookahead и сброс captures между итерациями.
Сравнение с Node не даёт расхождений в поддерживаемом наборе.
Простые кванторы обрабатываются итеративно; ALG-3 реализован —
R-1a/R-1b закрыты (Pike VM + explicit-stack VM с undo-log/мемоизацией).
Остаточный fallback на R-1a сохраняет per-match `RangeError` для
NP-трудных backref-фрагментов (см. §11 и §24.10.2).

### 15.20. Direct/indirect eval (M30, реализовано)

Сейчас `eval` всегда исполняет код в текущем окружении, поэтому alias и
косвенный вызов ошибочно получают доступ к локальным переменным вызывающего.

M30:

- Compiler помечает call-site `eval(...)` специальным опкодом `opCallEval`;
  member/alias/comma-вызовы остаются обычным `opCall`.
- `opCallEval` делает direct eval только если callee — оригинальная встроенная
  eval-функция (`TJSFunction.IsEval`); иначе обычный вызов.
- Direct eval использует `FCurrentEnv`; indirect eval/alias/eval.call используют
  глобальное окружение.
- Non-string аргумент и отсутствие аргумента сохраняют текущую семантику.
- Остаточное ограничение: strict-наследование direct eval и полная специфика
  eval-кода — отдельная задача.

Реализовано и покрыто `eval2.js`: direct/alias/comma/`eval.call`/`apply`/
shadow/global var; `eval.js` и остальные тесты зелёные.

### 15.21. Generic Array methods и holes (M31, реализовано)

Array-методы были привязаны к `TJSArray`. M31 переводит их на ES5 array-like
контракт:

- `ToObject(this)` + `length` для `join/push/pop/forEach/map/filter/every/
  some/reduce/reduceRight/indexOf/lastIndexOf/slice/concat/reverse/shift/
  unshift/splice/sort/toLocaleString`;
- callback-методы пропускают holes через `HasProperty`;
- `map/slice/concat` сохраняют длину/дыры результата, `filter` уплотняет;
- `push/pop/shift/unshift/splice/sort` работают через `Put/DeleteProperty` и
  запись `length`, поэтому применимы к `arguments` и array-like объектам;
- `Array.prototype.join/toString/push/pop` в `jsbuiltins` тоже generic.

M58 переводит length на ES5 ToUint32 (Int64 0..2^32-1) и уточняет
`sort`: comparator валидируется, `undefined` и holes уходят в конец в
ES5-порядке.

Критерии: `array_generic.js` покрывает array-like/arguments/holes и mutating
методы; `stdlib2/exotic/arguments` зелёные.

### 15.22. let/const и блочные окружения (M32, реализовано)

ES6 lexical declarations добавляются поверх текущей динамической цепочки
`TJSEnv`.

- AST/parser: `let`/`const` в statement и `for` init, `const` требует
  инициализатор; `let`/`const` — lexical declarations.
- Compiler: для program/function body и явных блоков создаётся declarative
  lexical env; direct lexical declarations объявляются в TDZ в начале блока,
  инициализируются в точке объявления.
- Новые опкоды: `opPushLexScope`, `opDeclareLexical`, `opInitializeName`.
- `TJSEnv` получает InitializeBinding; assignment до инициализации и чтение
  TDZ дают ReferenceError; const assignment — TypeError.
- Scope depth отслеживается в `TLoopContext`/`TJSHandler`; break/continue/
  return/handler restore выполняют `opPopScope`.
- `for (let ...)` получает lexical env вокруг цикла; per-iteration copy
  реализован в M36 (см. §15.26).
- `var` hoisting остаётся function/global, lexical declarations — block.

Реализовано и покрыто `let_const.js`: shadowing, TDZ, const, block, for-let,
switch-let, return/break/throw cleanup. Per-iteration copy для `for (let ...)`
реализован в M36 и покрыт `let_loop.js`.

### 15.23. Классы (M33/M35, реализовано)

Базовые классы: declarations/expressions, constructor, prototype/static
methods, get/set, strict-by-default. `extends`/`super`/`new.target` добавлены в
M35/M37, class fields/private/static blocks — в M46–M50/M56.

- AST: `nkClass`, `nkClassElement`; parser поддерживает non-computed имена,
  optional `static`, `constructor`, methods/get/set.
- Class declaration — lexical binding (TDZ как let); named class expression
  получает внутренний class scope.
- Compiler lowering в существующие функции/прототипы: constructor closure,
  non-enumerable prototype/static methods через `opDefineMethod`/getter/setter;
  class constructor помечается `IsClassConstructor` и вызывается только с `new`.
- Methods strict, constructor strict; `constructor` не создаётся как метод
  prototype.
- Instance/static fields, computed fields, static blocks и private
  fields/methods добавлены в M46–M50/M56; см. §15.36–15.39.

Реализовано и покрыто `classes.js`: declaration/expression, methods/static/
get/set, non-enumerable prototype methods, methods без `prototype` и запрет
`new method`, constructor-only-new, TDZ класса. `extends/super` реализованы в
M35, `new.target` — в M37, computed super/receiver getters — в M38. `extends null`
реализован; остаются отдельные редкие формы.

### 15.24. Стрелочные функции (M34, реализовано)

- Parser: `x => expr`, `(a,b) => expr`, `() => expr`, block body; `=>` добавлен
  в лексер, newline перед `=>` запрещён.
- Arrow — `TJSFunctionNode.IsArrow`/`TJSFunctionProto.IsArrow`; VM сохраняет
  `ArrowThis` при создании closure, не создаёт свой `arguments`, использует
  внешний `arguments` и lexical `this`.
- У arrow нет `prototype`; `new arrow()` даёт TypeError.
- Генераторы реализованы в ASY-1 (§15.60), async arrows — в ASY-2 (§15.61);
  generator arrows синтаксически невозможны. default/rest/pattern параметры
  реализованы в M54.

Критерии: `arrows.js` (expression/block body, lexical this/arguments, no new,
no prototype); остальные тесты зелёные.

### 15.25. class extends/super (M35, реализовано)

- Parser: `extends` expression, primary `super`, `super(...)`, `super.name`.
- `TJSFunction.HomeObject` (traced): constructor → class function, method →
  prototype/static home, arrow наследует HomeObject.
- `opInitClass` связывает `C.[[Prototype]]=B` и `C.prototype.[[Prototype]]=B.prototype`.
- `opCallSuper` вызывает `HomeObject.[[Prototype]]` как конструктор с текущим
  `this`; `opLoadSuperProp` читает свойство с super-prototype.
- Derived class поддерживает default derived constructor; `new.target`
  добавлен в M37, computed super/receiver getters — в M38. `extends null`
  поддержан: `C.prototype` имеет prototype `null`, constructor наследует
  `Function.prototype`, а `super()`/default derived дают `TypeError`.
- Class methods остаются non-constructors, static наследование идёт через
  `C.[[Prototype]]`.

Реализовано и покрыто `classes2.js`: extends, super constructor/method/static,
default derived constructor, prototype chain, instanceof и super через arrow.
Ограничения: computed super property и super-getters с receiver.

### 15.26. Per-iteration let bindings (M36, реализовано)

До M36 `for (let ...)` использовал один binding на цикл, поэтому closures
видели последнее значение. M36 вводит копирование loop environment на каждой
итерации.

- Новый `opRenewLexScope`: создаёт новый declarative env с тем же outer и
  копирует все bindings (value/mutable/initialized/deletable); верх
  `Frame.EnvStack` заменяется, старый env остаётся жив через closures.
- В `for (let ...)`: `opRenewLexScope` эмитится перед update, поэтому body
  closure видит pre-update значение; update выполняется в новой копии.
- В `for-in` с let/const: renew перед присваиванием очередного ключа.
- Break/continue/pop используют существующий scope-depth механизм.
- Поддержано: `Symbol`/iterator protocol и `for-of` для Array, String,
  arguments и пользовательских iterable; блоки/классы не затронуты.

Реализовано и покрыто `let_loop.js`: closures в обычном for, continue,
for-in и mutation внутри body; `let_const.js` и остальные тесты зелёные.

### 15.27. new.target (M37, реализовано)

- AST/parser: `new.target` как primary expression.
- `TJSFrame.NewTarget`; `CallFunction` получает `ANewTarget`, `ConstructFunction`
  передаёт сам конструктор, `opCallSuper` сохраняет исходный target.
- Arrow захватывает `new.target` при создании closure (как `this`).
- `opLoadNewTarget` вне функции/вызова без new даёт undefined.
- Derived/default constructor и super(...) сохраняют target внешнего `new`.

Реализовано и покрыто `new_target.js`: base/derived/default derived, arrow
capture и global undefined; `classes*` зелёные.

### 15.28. Computed super и receiver getters (M38, реализовано)

- `super[name]` и `super[name]()` компилируются через `opLoadSuperPropDyn`.
- `TJSObject.GetWithReceiver` ищет свойство по prototype chain и вызывает
  getter с текущим `this` (receiver), а не с home/base объектом.
- `opLoadSuperProp`/Dyn используют `GetWithReceiver`; data-свойства и методы
  возвращаются как раньше.
- Computed class method names реализованы в M42; `super.x = v`/setter и
  `super[expr] = v` — в M43.

Реализовано и покрыто `super_computed.js`: `super[expr]` method call и getter
с корректным receiver; setter/computed class names — `super_set.js`/
`class_computed.js`; `classes*` зелёные.

### 15.29. Strict-наследование direct eval (M39, реализовано)

- `TJSParser.Create` принимает strict-context; `Parse` не сбрасывает его в
  false, поэтому eval-код наследует strict вызывающего.
- `EvalInEnvEx` принимает `AStrict`; direct eval передаёт strict-флаг текущего
  frame, indirect eval/Function constructor — false (только собственные
  директивы).
- Direct eval получает `this` текущего frame, включая strict `undefined`.
- Тест `eval3.js`: sloppy assignment, strict ReferenceError, strict `this`,
  indirect global var.

### 15.30. Date component normalization (M40, реализовано)

- `ComponentsToMs` больше не использует `TryEncodeDate/TryEncodeTime`, которые
  отвергали overflow.
- Месяц/день/часы нормализуются по ES5 MakeDay/MakeTime; реализован
  `DaysFromCivil` для пролептического григорианского календаря.
- Работает для `Date.UTC`, конструктора `new Date(y,m,...)` и всех
  локальных/UTC `set*`.
- M58 валидирует диапазоны компонентов, timezone offset и `24:00`; базовый
  ES5 Date Time String Format покрыт, локализованные/расширенные строки —
  отдельная задача.

Критерии: `dates3.js` (месяц -1/12, день 0, часы 24, setUTC*, local ctor);
`dates/dates2` зелёные.

### 15.31. Date.parse offsets/fractions (M41, реализовано)

- ISO-разбор принимает `Z`, `+HH:MM` и `-HH:MM`; смещение вычитается из
  UTC-компонентов.
- Дробные секунды длиннее 3 цифр больше не ломают разбор: лишние цифры
  отбрасываются.
- Date-only строка по-прежнему интерпретируется как UTC; date-time без
  смещения — как local, как требует ES5-совместимая практика.
- Невалидный/неподдерживаемый формат даёт NaN.

Реализовано и покрыто `dates4.js`: Z, ±HH:MM, длинная дробь, date-only и
NaN; `dates*` зелёные.

### 15.32. Computed class method names (M42, реализовано)

- `TJSClassElement.KeyExpr` для `[expr]`; constructor остаётся только
  non-computed.
- Parser принимает computed methods/get/set/static.
- Новые опкоды `opDefineMethodDyn/GetterDyn/SetterDyn`: ключ вычисляется в
  runtime и приводится к строке.
- Getter/setter для одного ключа сохраняют вторую половину accessor-пары.
- `++/-- super.x` реализованы в M45, class fields — в M46.

Реализовано и покрыто `class_computed.js`: method/static/get/set с runtime key
и computed `constructor` как обычный метод; `classes*` зелёные.

### 15.33. Super setters (M43, реализовано)

- `TJSObject.SetWithReceiver` ищет свойство по super-prototype, для accessor
  вызывает setter с receiver, для writable data создаёт/меняет собственное
  свойство receiver.
- `opPutSuperProp`/`opPutSuperPropDyn` используют текущий `this` как receiver.
- Compiler поддерживает `super.x = v`, `super[k] = v`, а также compound
  `super.x += v`/`super[k] += v`.
- `super.x++/--` реализованы в M45.
- Ошибки setter-а/не-writable свойства идут через обычный strict-механизм.

Реализовано и покрыто `super_set.js`: setter, computed setter, compound и
data-property на receiver; `classes*`/`super_computed` зелёные.

### 15.34. Locale-number formatting (M44, реализовано)

- `Number.prototype.toLocaleString` использует `FormatFloat` с
  `DefaultFormatSettings`: десятичный и тысячный разделители берутся из locale
  RTL; grouping и дробная часть до 15 знаков.
- NaN/Infinity остаются `NaN`/`Infinity`.
- Boolean/Array locale-формы уже есть; Date использует RTL `FormatDateTime`.
- Результат зависит от системной locale — это ожидаемое поведение host-REPL,
  тест проверяет тип/цифры, а не конкретный разделитель.

Реализовано и покрыто `locale_number.js`; остальные тесты зелёные.

### 15.35. `++/-- super.x` (M45, реализовано)

- Prefix/postfix обновления для `super.x` и `super[expr]`.
- Postfix сохраняет старое значение через `opDup`/`opSwapUnder`.
- Get/set идут через `GetWithReceiver`/`SetWithReceiver`.
- `super_set.js` расширен prefix/postfix и computed-вариантами.

### 15.36. Class fields (M46, реализовано)

- Parser: `field = expr;`, `field;`, `static field = expr;`; field без
  инициализатора получает undefined.
- Instance-поля компилируются в скрытый `$fields` initializer; для base class
  VM вызывает его до constructor body, для derived — после `super(...)` один раз.
- Static-поля определяются на классе через обычный `opPutProp` (enumerable).
- `constructor` не может быть полем; computed fields возвращают CompileError.
- `class_fields.js` проверяет base/derived static fields, порядок
  field-before-constructor-body и default derived.

### 15.37. Computed fields и static blocks (M47/M48, реализовано)

- Computed instance/static field names вычисляются один раз при определении
  класса в скрытом lexical scope (`$ckN_I`); initializer/static code читают
  готовый ключ.
- Initializer instance-полей запускается VM: base — до constructor body,
  derived — после `super(...)`; для superclass-полей — в её CallFunction.
- `static { ... }` компилируется в скрытую функцию, вызываемую с `this=class`;
  статические fields/blocks выполняются в порядке объявления.
- `var` внутри static block локален и не утекает наружу.
- `super`/class-name в static blocks реализованы в M49, private
  fields/methods — в M50/M56. Ограничение: `new.target` в field initializer
  пока даёт `undefined`.

Критерии: `class_fields_computed.js`, `class_static_block.js`; `class_fields`
и `classes*` зелёные.

### 15.38. super/class-name в static blocks (M49, реализовано)

- Class binding инициализируется до static fields/blocks, поэтому `C` доступен
  внутри static block и static field initializer (при наличии опережающего
  class binding).
- `opSetHomeObject` устанавливает HomeObject static-block функции в сам класс;
  `super.x`/`super[x]` из static block читает superclass через prototype chain
  с `this=class`.
- Static block остаётся скрытой функцией, вызываемой сразу при определении.
- Private fields внутри static block поддержаны (M50/M56). `super()` в static
  block — ранняя `SyntaxError` (static block не конструктор); `super.x` и
  `super[x]` поддержаны.

Реализовано и покрыто `class_static_block.js`: super static method, super
getter и class name внутри static block; остальные `class*` зелёные.

### 15.39. Private fields/methods (M50/M56, реализовано)

- M50 ввёл `#name` fields/methods как non-enumerable свойства; M56 добавил
  уникальные per-class ключи, лексический private-scope, brand-маркеры,
  `opPrivateGet/Put/In` и запрет внешнего доступа/`delete`.
- Private методы/get/set создаются на prototype/constructor с внутренним
  ключом; instance/static brand ставится до соответствующих initializer-ов.
  При добавлении instance-brand недостающие private-методы/аксессоры
  копируются собственными элементами экземпляра (InitializeInstanceElements),
  поэтому работают и на return-override объектах; добавление нового
  private-поля/метода/аксессора/brand в non-extensible объект даёт TypeError.
- Подробности и ограничения — §15.45.

Реализовано и покрыто `class_private.js` и `class_private_brand.js`.

### 15.40. ES6 object literal enhancements (M51, реализовано)

- Shorthand property `{x}`.
- Method shorthand `{m(){...}}` (function без prototype/new).
- Computed keys `{[expr]: value}` и `{[expr](){...}}`.
- Обычные `get/set` и spread/destructuring остаются как были/отдельными
  задачами; computed accessors пока отклоняются.
Реализовано и покрыто `object_literal_es6.js`: shorthand, method shorthand,
computed keys, method без prototype/new.

### 15.41. Array/object spread (M52, реализовано)

- Lexer `...`, AST `nkSpread`, object property kind `opkSpread`.
- Array literal с spread компилируется через `opArrayAppend/Hole/Spread`:
  массивы, arguments, строки и array-like объекты раскрываются по элементам.
- Object spread `{...src}` копирует own enumerable свойства через `Get`
  (getter-ы вызываются) в порядке исходника.
- Call spread реализован в M53; rest-параметры и destructuring — в M54/M55.

Реализовано и покрыто `spread.js`: array/arguments/string/array-like/object;
остальные тесты зелёные.

### 15.42. Call/construct spread (M53, реализовано)

- `ParseArguments` принимает `...expr` (nkSpread).
- Compiler при наличии spread собирает временный array через
  `opNewArray`/`opArrayAppend`/`opArraySpread`, затем вызывает
  `opCallSpread`/`opConstructSpread`.
- Обычные вызовы без spread остаются на статическом argc.
- `eval(...args)`/`super(...args)` со spread пока не имеют специальной
  семантики; rest-параметры и destructuring — отдельные задачи.

Реализовано и покрыто `spread_call.js`: call, method, construct и mixed args;
остальные тесты зелёные.

### 15.43. ES6 parameters: default/rest/patterns (M54)

Параметры функций расширяются без изменения AST-вида: pattern/default/rest
выражаются существующими `nkArrayLiteral`, `nkObjectLiteral`, `nkSpread` и
`nkAssignment`.

- Parser: `ParseBindingPattern`/`ParseBindingElement` принимают identifier,
  array/object pattern, `...rest` и `param = default`; rest обязан быть
  последним, default после rest запрещён.
- Функции с non-simple parameter list помечаются `HasComplexParams`; VM создаёт
  все имена параметров (включая вложенные в patterns) неинициализированными,
  `arguments` в таком случае не mapped, `length` считается до первого
  default/rest.
- Compiler прологом параметров эмитит `opLoadArgument`/`opLoadRest` и
  инициализацию pattern-ов через `opInitializeName`; defaults вычисляются
  последовательно и видят только уже инициализированные параметры.
- Array pattern использует iterator protocol (`opDestructGetIterator`/
  `opDestructStep`/`opDestructSkipStep`/`opDestructRest`) с корректным
  `IteratorClose` на normal/abrupt completion; object pattern использует
  own/inherited `Get`, object rest — `opObjectRest`.
- Object rest вычисляет computed keys один раз (через `opDestructToPropertyKey`)
  и исключает их из результата; `super.x`/`super[x]` поддержаны как
  assignment targets в patterns.
- `using`/`await using` в `for`-head поддержаны; destructuring в `using`
  отклоняется как ранняя `SyntaxError` по грамматике спецификации.
- Для стрелок pattern-параметры извлекаются из expression-формы и
  нормализуются тем же `ParseBindingPattern`-подобным преобразованием.
- Параметр, инициализируемый позже, при чтении из default остаётся
  неинициализированным и даёт ReferenceError; наружу это исключение
  выбрасывается без JS Error-value (как и другие TDZ-ошибки движка).
- `eval(...args)`/`super(...args)` остаются без специальной spread-семантики.

Реализовано и покрыто `params_es6.js`: defaults, rest, array/object/nested
patterns, function length, arguments, arrows, методы и конструкторы классов.

### 15.44. Destructuring declarations/assignments (M55)

- `TJSVariableDeclarator.Target` хранит binding pattern; `TJSVariableStatement`
  и hoisting собирают все имена pattern-а.
- Compiler применяет единый `CompilePattern`: identifiers через
  store/initialize, массивы через iterator protocol, объекты рекурсивно,
  defaults через проверку `undefined`, rest через `opDestructRest`/`opObjectRest`.
- `var/let/const [..] = ...` и `({a} = ...)` используют тот же механизм;
  destructuring assignment сохраняет RHS как результат выражения.
- `catch` поддерживает binding pattern через скрытое имя исключения и
  последующую инициализацию pattern-а; `for-in` — через общий pattern-store.
- Assignment patterns поддерживают identifiers, member targets и
  `super.x`/`super[x]`; object/key вычисляются после RHS.
- Array destructuring закрывает итератор при normal completion (если он не
  исчерпан) и при abrupt completion с подавлением ошибки `return` на
  throw-пути; elision потребляет элемент без чтения значения.

Реализовано и покрыто `destructuring.js`: var/let/const, assignment, defaults,
rest, nested, member targets, catch и for-in; остальные тесты зелёные.

### 15.45. Private brand-checking (M56)

- Private names получают уникальный per-class ключ `$p<id>$#name`; compiler
  отслеживает лексический стек private-имён, поэтому `obj.#x` вне класса —
  CompileError, а вложенные функции/стрелки внутри класса видят имя.
- Для каждого класса с private-элементами создаётся скрытый brand-ключ
  `$p<id>$#brand`; instance-brand ставится в скрытом field initializer до
  private-полей, static-brand — на constructor до static-полей/блоков.
- Чтение/запись `.#x` и compound/update операции идут через
  `opPrivateGet/opPrivatePut`: проверяется own brand, затем свойство.
- `#x in obj` разбирается как отдельный `nkPrivateIn` и проверяет own brand и
  наличие private-slot; private `delete` отклоняется.
- PrivateFieldAdd/PrivateMethodOrAccessorAdd требуют расширяемый объект:
  добавление нового private-элемента/brand в non-extensible объект даёт
  `TypeError`, изменение уже существующего private-поля на sealed/frozen
  объекте разрешено. Private-методы/аксессоры являются собственными
  элементами каждого экземпляра (копируются с HomeObject при добавлении
  brand), поэтому доступны и через return-override.
- Ограничения: brand-свойство видно через `Object.getOwnPropertyNames` под
  внутренним именем (source-код не может его назвать); приватное поле,
  прочитанное до его field-initializer, даёт `undefined`, а не отдельную
  TDZ-ошибку; private computed names не являются частью грамматики.

Реализовано и покрыто `class_private_brand.js`: чужой объект, наследование,
static private, `#x in`, private methods/accessors, compound/update, внешний
доступ через `'#x'`/`hasOwnProperty`, `delete` (CompileError) и вложенный класс;
`class_private.js` и остальные тесты зелёные.

### 15.46. Расширение отладчика (M57, реализовано)

M14 остаётся базовым API, M57 расширил события, private-aware inspection и CLI.

#### M57.1. События и private-aware debug eval

- Добавлены `dprCall`, `dprReturn`, `dprThrow`; `dprException` означает
  uncaught. `DebugPauseReason` содержит причину текущей паузы.
- `DebugBreakOnCall` останавливает на входе в script-функцию (после binding
  параметров), `DebugBreakOnReturn` — перед возвратом; доступны
  `DebugReturnValue`, `DebugCurrentException`, а также locals/this на обоих
  событиях.
- `DebugBreakOnException` даёт first-chance паузу на каждом throw
  (`dprThrow`); `DebugBreakOnUncaughtException` — только если ни в текущем,
  ни во внешних кадрах нет `hkCatch` (`dprException`).
- `TJSFunctionProto` хранит private source→target mapping. `DebugEvaluate`
  импортирует mapping из прототипа кадра, поэтому `this.#x`/private methods
  работают в debug expression внутри класса. `DebugGetVariable('#x')` и
  `DebugSetVariable('#x')` читают/пишут private storage текущего `this`.
- `DebugSourceText` отдаёт зарегистрированный исходник для CLI `list`.

#### M57.2. Stepping и CLI

- Step over/out проверены на class methods и `finally`: step over вызова
  метода не входит в него; `return` внутри `try` останавливается в `finally`,
  затем у вызывающего кадра. Глубина фреймов остаётся основным критерием.
- CLI-команды: `info`, `frame <n>`, `l/locals [frame]`, `list [line]`,
  `p/log <expr>`, `watch <expr>`, `unwatch <n>`, `watches`; выбранный кадр
  используется `p/log/watch`.
- При call/return/throw CLI печатает имя функции, return value или exception
  value; watch-выражения печатаются на каждой паузе (лимит 16).
- `tests/debug_test.lpr` покрывает call/return, first-chance/uncaught,
  private-aware eval/get/set, step over class method и finally.
  `debug_cli` покрывает info/list/frame/watch/log/locals/unwatch.

Критерии выполнены: события call/return/throw/uncaught, private-aware
eval/get/set, step over через классы/finally, новые CLI-команды; полный
`run_tests.sh` зелёный.

### 15.47. ES5.1 wrappers и совместимость (M58, реализовано)

- `TJSStringObject`/`TJSNumberObject`/`TJSBooleanObject` хранят primitive
  value; `new String/Number/Boolean` возвращают обёртку, вызов без `new` —
  примитив. `Object(primitive)` делает ToObject.
- String-обёртка имеет ES5 `length` и индексы (non-writable, индексы
  enumerable/non-configurable), корректный `Object.keys`/descriptors.
- `DefaultValue`/`ToBoolean` wrapper-ов не допускают рекурсию; `valueOf`/
  `toString` String/Number/Boolean проверяют receiver и больше не коэрсят
  чужой primitive.
- Non-strict вызов с primitive `this` боксит его; strict сохраняет primitive.
- `Object.prototype.toString` даёт ES5-теги для primitive/Null/Undefined/
  wrappers, Error/TypeError, Math и JSON.
- `Object.keys/getOwnPropertyNames` на примитивах дают TypeError;
  `Object.prototype.valueOf/hasOwnProperty/propertyIsEnumerable` выполняют
  ToObject; `preventExtensions/isSealed/isFrozen` обрабатывают non-object по
  ES5.
- `Number.prototype.toFixed` использует точное округление binary double;
  `toExponential/toPrecision` нормализуют `e`/экспоненту, диапазоны digits и
  дополняют нули по precision.
- Array-like `length`/`apply`/`split` используют ES5 ToUint32 (0..2^32-1);
  `sort` выносит `undefined` и holes в конец и валидирует comparator.
- `Date.parse` валидирует диапазоны компонентов, timezone offset и `24:00`.
- Остаточные ограничения: RegExp сохраняет отдельные legacy/Unicode-case
  нюансы; Number fractional radix для radix ≠ 10 является
  implementation-defined и ограничен разрядностью; `Date.parse` не принимает
  расширенные/сокращённые ISO-формы вне ES5 core.

Критерии: `wrappers_es5.js` и `es5_conformance.js` (call/new, valueOf/toString,
Boolean false, length/индексы, descriptors, Object(...), primitive this, tags,
exact toFixed, ToUint32 length, sort/split, Date validation) и полный
`run_tests.sh` зелёный.

### 15.48. Оптимизация bindings: NameId, sorted-index и direct stores (реализовано)

- `TJSHeap.Names` — per-heap `TJSNameTable` (`UnicodeString -> NameId`,
  hash 16 buckets, load factor 2.0); `NameId` уникален в heap и начинается с 1.
- `ckName` хранит `NameId` и текст; `TJSBinding` хранит `NameId`.
- `TJSBindingList` хранит исходный порядок (`FOrder`) и инкрементальный
  sorted-index по `NameId`; при `N < 8` поиск линейный, затем binary search.
- `TJSEnv.ResolveBindingEx` возвращает env и `TJSBinding`; hot-опкоды
  используют `NameId` и не делают повторный `Find`.
- `TJSNameReference` кэширует binding и версию env; add/delete binding-а
  инвалидируют кэш. `TJSFunctionProto.ParamNameIds` и mapped `arguments`
  также используют `NameId`.
- `TJSFunctionProto.HasDynamicScope` вычисляется pre-scan-ом AST (с учётом
  `with` и direct `eval`, но без тел вложенных функций). Если флаг не
  установлен, identifier-assignment/update компилируются через
  `opLoadName`/`opStoreName` без материализации `TJSNameReference`; иначе
  сохраняется reference-путь, фиксирующий цель LHS до RHS.
- По `tests/bench_bindings.lpr`: lookup `N=256` — ~68 нс для
  `TJSBindingList` и ~128 нс для `env_get` (было ~3.4 мкс и ~7.25 мкс);
  построение env — ~72 мкс (было ~655 мкс); JS-level `sum N=256` — 384 мс
  вместо 2437 мс.
- Property lookup, global/with и строковые динамические ключи остаются
  строковыми; числовые array-index ключи оптимизированы отдельно (§15.49).
  Методика и ограничения замеров — `docs/PERFORMANCE_PROFILING.md`.

### 15.49. Числовой PropertyKey (реализовано)

- `TJSValue.PropertyKey` для числа, являющегося каноническим array index
  (целое `0…2^32−2`, включая `-0`), формирует строку через `IntToStr`.
- Для дробных, отрицательных, `NaN`, `Infinity` и чисел вне диапазона
  сохраняется общий `JSNumberToString`: его результат должен совпадать с
  `ToString` по ES5.
- Оптимизация не меняет property map и не обходит accessor-свойства:
  `TJSArray.Get/Put` по-прежнему проверяют дескрипторы и `length`.
- Эффект: `PropertyKey` в callgrind 47.44%→5.85% (`array`) и 36.58%→5.66%
  (`property`); benchmark `array` 3.80×, `property` 3.11× от исходного
  baseline. Проверка — `tests/cases/numeric_keys.js`.

### 15.50. VM hot path и TList (реализовано)

- `RunFrame` держит один `try` на серию инструкций; `InOpcode` различает
  исключение из opcode и из debug/budget-подготовки, поэтому JS-обработчик
  текущего кадра перехватывает только первые.
- `DebugActive` инлайнится в горячем цикле; `DebugCheckInstruction`
  вызывается только при активном отладчике.
- `Code.Memory`/`Code.Size` кэшируются на входе в кадр; опкод и операнд
  читаются напрямую, без `TJSChunk.ReadOp/ReadOperand` на каждой инструкции.
- Hot accessors списков (`TJSValueList`, `TJSStringList`, `TJSBindingList`,
  `TJSPropertyList`, `TJSConstantList`, `TJSLineList`, `TJSHandlerList`)
  читают элементы через `List^[i]`; индексы валидируются вызывающим кодом.
- `TJSChunk.LineIndexForPC` получает `PPointerList` один раз и не вызывает
  `LineAt`/`TList.Get` на каждом шаге бинарного поиска.
- `TJSVM.Push/Pop/Peek`, `TJSValueList` accessors и
  `TJSBindingList.IndexLowerBound` помечены inline.
- `TJSValueStack` (VM operand stack) использует `TList` только как буфер,
  хранит явный `FUsed` и кэширует `PPointerList` в `FData`;
  `Push`/`Pop`/`Truncate` не вызывают `Add`/`Delete`/`Notify`. Наследный
  `TList.Count` у стека не используется.
- `LineIndexForPC` кэширует `FLineData` и проверяет соседние записи от
  последнего индекса перед бинарным поиском.
- Эффект: SEH в callgrind 10–13%→5–8%; итоговый benchmark от baseline
  `loop` 7.19×, `call` 8.97×, `bindings` 3.20×, `property` 6.04×,
  `array` 7.22×, `regexp` 1.81×.

### 15.51. Dense elements Array (реализовано)

- `TJSArray` имеет dense-режим: `FDense=True`, элементы индексов в
  `TJSValueList` (nil = hole); property map остаётся для неиндексных свойств.
- Инвариант: dense-массив не содержит индексных свойств в `FProperties`;
  holes/length/descriptors/accessors разрешены только в sparse-режиме.
- `Properties` — getter; `GetOwnProperty`/`DefineDataProperty`/
  `DefineAccessorProperty` virtual. descriptors/keys/for-in/freeze/seal/
  spread materialize-ят dense-элементы в property map.
- Dense Put/Delete поддерживают holes и length; индексы `>= 65536`,
  non-extensible создание дыр, defineProperty/accessor и инспекция переводят
  массив в sparse-режим. `TryGetDenseIndex` участвует в поиске по цепочке
  прототипов.
- `TJSArguments` принудительно sparse и переопределяет `GetIndex/PutIndex`;
  `TraceChildren` трассирует dense-элементы, `Destroy` освобождает список.
- VM `opGetPropDyn`/`opPutPropDyn` используют числовой `GetIndex/PutIndex`
  без `PropertyKey`/строкового property map.
- Эффект: `array` +28%, `property` +17%; проверка —
  `tests/cases/dense_array.js`, полный Test262 8087/8087 + 15269/15269.
- PLAN stage 1 (2026-12-23): dense fast-path для `push/pop/shift/unshift`
  (O(1) push/pop, сдвиг с учётом holes/length); см. §24.10.4.

### 15.52. Superinstructions (пилот реализован)

- Формат остаётся 5 байт: 1 байт opcode + int32 operand; side-table для
  нескольких операндов пока не вводится.
- Первые fused-опкоды: `opPreIncName`/`opPreDecName`/`opPostIncName`/
  `opPostDecName` и `opBitAndConst`/`opBitOrConst`.
- `CompileUpdate` для identifier без dynamic scope эмитит один update-opcode
  вместо цепочки `load_name/pos/dup/inc/store_name/pop`.
- `CompileBinary` для `&`/`|` с числовым литеральным правым операндом
  использует const-opcode без `load_const`.
- Семантика ToNumber/ToInt32, strict/global binding errors и `arguments`
  сохраняется; при `with`/direct eval остаётся старый reference-путь.
- Опкодный профилировщик показывает, какие пары реально горячие; новые
  opcodes добавляются только после замера.
- Эффект: `loop` +18%, `property` +11%, `array` +12%; от baseline `loop`
  8.25×, `array` 10.04×. Проверка — `tests/cases/superinstructions_fused.js`,
  полный Test262 8087/8087 + 15269/15269.
- PLAN stage 4 (2026-12-23): property/call superinstructions
  `opGetThisProp`/`opGetSlotProp`/`opGetSlotPropDyn` с IC; лёгкий
  `TJSRegExpResult` и tombstones+MRU — §24.10.4.

### 15.53. Frame slots для locals/params (реализовано)

- Включается только для функций с простыми уникальными параметрами и без
  вложенных функций/классов, `with`/direct eval, `arguments`, try/catch,
  for-in, lexical declarations и destructuring.
- `TJSFunctionProto.UseLocalSlots`, `SlotNames`, `SlotNameIds`;
  `TJSFrame.Slots` содержит params (в порядке параметров), затем hoisted var.
- `opLoadSlot`/`opStoreSlot` и fused `opPre/PostInc/DecSlot`; nil-слот
  означает `undefined`.
- Для slot-функции `CallFunction` не создаёт локальный `TJSEnv`; `Env`
  указывает на внешнее окружение. GC трассирует слоты кадра.
- При включённом отладчике компилятор консервативно отключает slots, чтобы
  `DebugLocal*`/`DebugEvaluate` продолжали работать через env.
- Fused slot-опкоды: `load_slot2` (два slot-индекса в int32),
  `store_slot_pop`, `store_slot_const_pop`, `store_slot_completion`,
  `add_slot`, `add_slot2`, `bit_and/or_const_slot`.
- Эффект: `bindings` +141% от env-slots и ещё +32% от fused slot,
  `call` +40%/+5%, `loop` +29%; application `18.8→27.1` ticks/s. Проверка —
  `tests/cases/local_slots.js`, `superinstructions.js`, полный Test262
  8087/8087 + 15269/15269.

### 15.54. Лимит памяти (реализовано)

- `TJSHeap` ведёт приблизительный `MemoryUsed`/`PeakMemory` и принимает
  `MemoryLimit` (0 = без лимита). `TJSEngine` экспортирует эти свойства и
  `EJSMemoryLimitExceeded`.
- Учитываются значения/строки, env, bindings, свойства `TJSPropertyMap` и
  dense-слоты Array. Байт-код, host-память и RTL-накладные расходы не входят.
- `NoteMemory` вызывается при регистрации значений/env, изменении свойств,
  bindings и dense-массивов; при превышении лимита бросается исключение до
  добавления очередной порции. Исключение не является `EJSThrow` и не
  перехватывается JS `catch`.
- Счётчики per-engine; после исключения host может сбросить лимит, вызвать
  `CollectGarbage` и продолжить работу. Проверка — `tests/memory_test.lpr`.
- Цена всегда включённого учёта — несколько процентов на allocation-heavy
  benchmark; это осознанный trade-off ради защиты host-процесса.

### 15.55. ES2015–ES2017 без крупного рефакторинга (M59–M61, реализовано)

Этап закрывает практические ES6-пробелы, которые не требуют изменения модели
исполнения (VM/компилятор) и не вводят глобального состояния. Реализованы
M59 (синтаксис и library statics), M60 (`Map`/`Set`/weak-коллекции) и M61
(`Promise`/`queueMicrotask`). Генераторы, `async/await` и модули реализованы
позже (§15.60–15.64), BigInt — BIN-4 (§15.73), proper tail calls — ASY-5
(§15.72). На тот момент `Proxy`, `String.prototype.normalize` и typed arrays
оставались отдельными крупными этапами; практический `u`/`v`-режим RegExp реализован
в §15.59. Их реализация и текущий статус — в §15 и §24.10.

**M59. Синтаксис и статические/прототипные методы (пакет A).**

- Лексер: двоичные/восьмеричные литералы `0b…`/`0o…` (`jslexer.pas`,
  `ScanNumber`), по образцу `0x`; strict-проверки не меняются.
- `Number`: `isFinite`, `isNaN`, `isInteger`, `isSafeInteger`, `parseInt`,
  `parseFloat`, `MAX_SAFE_INTEGER`, `MIN_SAFE_INTEGER` (`EPSILON` уже есть).
- `Math`: `trunc`, `sign`, `cbrt`, `clz32`, `fround`, `imul`, `hypot`,
  `expm1`, `log1p`, `log2`, `log10`, `acosh`, `asinh`, `atanh`, `cosh`,
  `sinh`, `tanh`; `Math` использует существующий `TMathOp`/`MathCallback`.
- `String`: `includes`, `startsWith`, `endsWith`, `repeat`, `codePointAt`,
  static `String.raw`; существующий `TStringOp`/`StringCallback`.
- `Array`: static `from`/`of`; prototype `find`, `findIndex`, `fill`,
  `copyWithin`, `entries`, `keys`, `values`. Для `entries/keys/values`
  расширяется `TJSArrayIterator` видом итерации; для `from` используется
  общий iterator protocol (нужен публичный доступ к `GetIterator`/`IteratorStep`
  либо их тонкая обёртка в `TJSVM`).
- `Object`: `is`, `assign`, `setPrototypeOf`, `getOwnPropertySymbols`.
  Для символов per-heap ведётся обратный поиск `internal key -> TJSValue`
  (без глобального состояния); `getOwnPropertyNames` уже отфильтровывает
  `@@symbol:`.
- `Symbol`: `for`, `keyFor`, `description`, `Symbol.prototype.toString/valueOf`,
  well-known символы (`iterator` уже есть) — `toPrimitive`, `toStringTag`,
  `hasInstance`, `match`, `replace`, `search`, `split`, `species`,
  `isConcatSpreadable`, `unscopables`. `Symbol.for` использует per-heap
  реестр на `TList`, реестр — GC-корень.
- `Reflect`: `get`, `set`, `has`, `ownKeys`, `deleteProperty`, `defineProperty`,
  `getOwnPropertyDescriptor`, `getPrototypeOf`, `setPrototypeOf`,
  `isExtensible`, `preventExtensions`, `apply`, `construct`. Реализуется
  поверх существующих операций; `construct` — через публичный
  `TJSVM.ConstructScriptFunction`.
- RegExp: флаг `y` (`sticky`) и свойства `flags`/`sticky`; `exec` при `y`
  стартует ровно с `lastIndex` без перебора позиций. Полный `u`-режим
  остаётся вне этапа.
- Интеграция well-known символов: `Symbol.toPrimitive` в
  `TJSObject.DefaultValue`, `Symbol.toStringTag` в
  `Object.prototype.toString`, `Symbol.hasInstance` в `opInstanceOf`.
- ES2016/2017 без крупного рефакторинга: оператор `**`/`**=` (лексер, парсер,
  новый `opPow`, VM), `Array.prototype.includes`,
  `Object.values`/`Object.entries`/`Object.getOwnPropertyDescriptors`,
  `String.prototype.padStart`/`padEnd`.

**M60. Коллекции `Map`/`Set`/`WeakMap`/`WeakSet`.**

- Новый внутренний юнит `jscollections.pas`; `Map`/`Set` — нативные
  `TJSObject`-наследники с `TList`-списком записей, `SameValueZero`,
  `size`, `forEach` и итераторами по существующему `Symbol.iterator`.
- `WeakMap`/`WeakSet` используют полноценный ephemeron-fixpoint в mark-фазе:
  значение `WeakMap` помечается только при живом ключе; цепочки/циклы
  поддерживаются, непомеченные object/symbol-ключи чистятся после mark.
- Итераторы и записи — обычные GC-трассируемые объекты; глобального состояния
  нет.

**M61. `Promise` и `queueMicrotask`.**

- В `TJSHeap` добавляется очередь микрозадач (`TJSJob`/`TJSJobList`),
  значения очереди — GC-корни; `TJSEngine` опустошает её в конце
  `Evaluate`/`ExecuteFile` и после callback-ов `ProcessDeferred`.
- Новый внутренний юнит `jspromise.pas`: конструктор, `then`, `catch`,
  `Promise.resolve/reject/all/race`, состояния pending/fulfilled/rejected,
  реакции через микрозадачи. `queueMicrotask` ставит задачу в ту же очередь.
- Unhandled rejection-диагностика минимальная (последняя ошибка в
  `LastError`), без фоновых потоков и без изменения модели VM.

**Реализовано и покрыто тестами.**

- `tests/cases/es6_builtins_1.js`, `es6_builtins_2.js`: `0b/0o`, `**`/`**=`,
  Number/Math/String/Array/Object/Reflect/Symbol statics, well-known символы,
  RegExp `y`, ES2016/2017 методы.
- `tests/cases/collections_es6.js`: `Map`/`Set`/`WeakMap`/`WeakSet`, итераторы,
  SameValueZero, `size`/`forEach`, `Symbol.toStringTag`.
- `tests/cases/promise_es6.js`: `then/catch`, constructor, `all/race`,
  цепочки, `queueMicrotask`, восстановление после throw.
- `tests/cases/es6_robustness.js`: IteratorClose при ошибке adder-а
  `Map`/`Set` и `constructor.resolve` в `Promise.all/race`, запрет
  циклического prototype.
- `tests/cases/es6_coverage.js`: сводные ES2015–ES2017-проверки
  Symbol/Math/Reflect/Map.clear/weak-конструкторов/Array.from close,
  forEach-мутаций, Object.entries с удаляющим getter-ом, ownKeys-порядка,
  `y`-RegExp и Promise thenable/reject.
- `tests/cases/es6_number_math.js`: все Number statics и Math
  trunc/sign/cbrt/clz32/fround/imul/hypot/expm1/log1p/log2/log10/acosh/
  asinh/atanh/cosh/sinh/tanh, включая NaN/Infinity/±0.
- `tests/cases/es6_string_es2015.js`: includes/startsWith/endsWith с
  позициями, repeat 0/ошибки, codePointAt surrogate/negative,
  padStart/padEnd и String.raw (tagged/array-like/ошибка).
- `tests/cases/es6_array_es2015.js`: includes NaN/fromIndex, find/findIndex
  с thisArg/holes, fill/copyWithin с отрицательными индексами,
  from array-like/iterator/map/thisArg, of, keys/values/entries и
  извлечённый next.
- `tests/cases/es6_object_symbol_reflect.js`: Object is/assign/symbols/
  values/entries/descriptors/setPrototypeOf (primitive/cycle), Symbol
  description/toString/valueOf/keyFor/well-known и все Reflect-методы.
- `tests/cases/es6_collections_extra.js`: Map/Set конструкторы, clear,
  порядок, SameValueZero, forEach/итераторы, WeakMap/WeakSet constructors,
  ошибки примитивных ключей и toStringTag.
- `tests/cases/es6_promise_extra.js`: thenable/getter/executor throw,
  self-cycle, all/race reject/non-iterable, then pass-through и порядок
  микрозадач.
- `tests/cases/es6_syntax_regexp.js`: 0b/0o, `\u{...}`, идентификатор
  `\u0061`, `**`/`**=`, RegExp `y`/flags/sticky/exec и ошибки синтаксиса.
- `tests/gc_test.lpr`: weak-pruning — ключи `WeakMap` и значения
  `WeakSet` освобождаются после потери внешних ссылок.

**Ограничения.**

- Symbol-значения собираются GC; identity сохраняется через символьные ключи
  property map, `getOwnPropertySymbols`/`Reflect.ownKeys` и weak-коллекции.
  `Symbol.for` остаётся per-heap GC-корнем.
- Микрозадачи Promise/`queueMicrotask` выполняются движком на idle-границе:
  в конце `Evaluate`/`ExecuteFile` и после callback-ов `ProcessDeferred`.
  Таймеры по-прежнему прокручивает host; CLI/REPL их не крутят.
- `Promise` поддерживает ассимиляцию thenable и внутренних promise;
  unhandled rejection репортится через `OnUnhandledRejection`/счётчик после
  drain микрозадач, `LastError` — только синхронная граница.
- `Symbol.toPrimitive` получает подсказки `string`/`number`/`default`;
  `Symbol.hasInstance` и `Symbol.toStringTag` учитываются встроенными путями.
- `Symbol.match/replace/search/split/matchAll` вызываются String-методами;
  `Symbol.isConcatSpreadable` учитывается `Array.prototype.concat`, а
  `Symbol.unscopables` — `with`/object environment. `Symbol.species`
  маршрутизирует Array/Promise/RegExp в объёме OBJ-4 (§15.68).
- `String.prototype.normalize` реализован в §15.80; Unicode RegExp — в
  практическом объёме §15.59 (Unicode 17.0, без emoji string properties).

**Устойчивость после прогона ES2015 Test262 (2026-12-18).**

- `Map`/`Set`/`WeakMap`/`WeakSet` конструкторы вызывают `set`/`add` с
  прототипа; при abrupt completion adder-а итератор закрывается через
  `TJSVM.IteratorCloseValue`, исходная ошибка пробрасывается. Без этого
  бесконечный iterable с переопределённым adder-ом крутился до OOM.
- `Promise.all`/`race` вызывают `constructor.resolve` и `then` (с
  переопределениями), а при ошибке закрывают итератор и отклоняют result
  promise вместо бесконечного цикла на `next`.
- `TJSObject.SetPrototype` проверяет цепочку и запрещает цикл: иначе любой
  поиск отсутствующего свойства (включая печать uncaught-ошибки) зависал.
- `forEach` коллекций учитывает удаление/добавление записей callback-ом;
  `Object.values/entries/getOwnPropertyDescriptors` фиксируют ключи и
  перепроверяют дескриптор, поэтому getter может безопасно удалять ещё не
  прочитанное свойство.
- `Array.from` считает array-like length через ES2015 ToLength и отклоняет
  `> 2^32-1` (RangeError) до многомиллиардного цикла.

**Конформанс-прогон и исправления (2026-12-18).**

- Курируемый ES2015–ES2026 Test262-срез зелёный: 7306/7306 файлов,
  14419/14419 запусков; ES5.1-срез остаётся 8087/8087.
- Итераторы получили настоящие `%ArrayIteratorPrototype%`,
  `%StringIteratorPrototype%`, `%MapIteratorPrototype%`,
  `%SetIteratorPrototype%` с `next`, `@@iterator` и `Symbol.toStringTag`;
  `next` проверяет internal slots через `this`.
- `Map`/`Set`/`WeakMap`/`WeakSet`: `Symbol.toStringTag` на прототипах,
  `keys === values` у Set, `@@iterator` — тот же function object, что
  `entries`/`values`; `WeakMap/WeakSet.get/has/delete` для не-объектов дают
  `undefined`/`false`; weak-ключи проверяет adder; forEach корректен при
  удалении/повторном добавлении записей.
- Promise: `NewPromiseCapability`, `constructor.resolve`, species-constructor
  в `then`, capability-resolve/reject, корректные имена/длины встроенных
  функций, `catch` через `Invoke(this, "then")`, отклонение при throwing
  `then`-getter, `all/race` без лишнего IteratorClose.
- Парсер/компилятор/VM: `get()`/`set()` как обычные имена методов, вычисляемые
  accessor-ы в объектных литералах; hoisted function declarations захватывают
  top-level/block `let/const`; `super()` возвращает объект родителя (включая
  built-in Promise); template substitution использует abstract ToString
  (string hint) и бросает TypeError для Symbol.
- RegExp: `source/global/ignoreCase/multiline/sticky` — accessor-свойства
  прототипа, own остаётся только `lastIndex`; `flags` читает свойства через
  Get/ToBoolean; `sticky` различает RegExp.prototype и чужие объекты.
- Math/exponentiation/Array: IEEE-особенности `±0/±Infinity/NaN`, JS-совместимый
  `**`/`Math.pow`, ToLength/ArrayCreate, generic Array-методы на примитивах,
  fill/copyWithin с undefined-end и дырками, Array.from/of с пользовательским
  конструктором и IteratorClose.
- Symbol: `Object(Symbol)` wrapper, `description/toString/valueOf`,
  `Symbol.prototype[@@toPrimitive]`, `isConstructor`, ToString(Symbol)
  бросает TypeError в строковых контекстах.

**Правила.** Все новые коллекции — наследники `TList`; без дженериков и
динамических массивов. Новые well-known символы/реестры — поля `TJSHeap` и
`TJSEngine`, без глобального изменяемого состояния.

### 15.56. ES2019–ES2021 syntax pack и optional chaining (реализовано)

Первый пакет Roadmap §11 (уровень 0/1): `??`, `||=`, `&&=`, `??=`, numeric
separators, optional catch binding, hashbang и optional chaining. Изменения
затрагивают только lexer/parser/AST/compiler; VM и модель исполнения не
меняются.

- **`??`** разбирается на уровне `ShortCircuitExpression` над `||`/`&&`.
  Смешивание `??` с `||`/`&&` без скобок — `SyntaxError`; проверка идёт по
  флагу `TJSNode.Parenthesized`. Lowering — существующие опкоды:
  `left; dup; load_null; eq; jump_if_false; pop; right`. Отдельный opcode не
  вводится. `left == null` покрывает и `null`, и `undefined` без пользовательских
  конверсий.
- **Логические присваивания** (`||=`, `&&=`, `??=`) используют общий путь
  compound assignment: LHS-reference вычисляется один раз, затем короткое
  замыкание по truthiness/nullishness, и только при необходимости вычисляется
  RHS и выполняется запись. Поддержаны identifier (slot/name/dynamic ref),
  member, computed member, private `#x`, `super.x`/`super[x]`. Для member
  объект/ключ сохраняются на стеке (`dup`/`dup2`/`swap`/`swapUnder`), поэтому
  getter/setter и побочные эффекты не дублируются.
- **Numeric separators**: `_` разрешён только между цифрами в
  decimal/hex/binary/octal integer, fraction и exponent. Запрещены `0_1`,
  `01_0`, `1__0`, `1_`, `1._0`, `0x_1`. Значение и legacy-octal detection
  используют очищенный текст без `_`.
- **Optional catch binding** (`catch {}`): парсер допускает отсутствие
  `(`...`)`; компилятор не создаёт пустое catch-окружение, а на входе
  обработчика снимает значение исключения через `opPop`.
- **Hashbang** (`#!...`) пропускается только в позиции 0 источника; BOM и
  пробелы перед `#!` не допускаются (как в Node).
- **Optional chaining** представлен флагами `TJSMemberExpression.Optional` и
  `TJSCallExpression.Optional`. `JSHasOptionalChain` следует только по
  непарентезированной цепочке `ObjectExpr`/`Callee`, поэтому `(a?.b).c`
  разрывает цепочку. Компилятор использует chain-context с общим списком
  патчей на конец выражения и режимами value/callee/delete:
  - value: nullish-ветка очищает стек, кладёт `undefined` и прыгает в конец;
  - callee: сохраняет пару `[this, callee]`, включая `this` для методов;
  - delete: nullish-ветка даёт `true`, иначе выполняется `delete`.
  Скобки создают изолированный chain-context (для callee — с парой
  `undefined/undefined`), поэтому `(a?.b)()` бросает `TypeError` при nullish,
  а `a?.b()` — нет. Запрещены `super?.x`, `new a?.b()`, tagged template на
  optional chain, а также optional chain как цель assignment/update
  (`a?.b = c`, `a?.b++`).
- **Тесты**: `es2019_2021_syntax.js`, `optional_chaining.js`, `hashbang.js`;
  негативные формы проверяются через `eval`/`SyntaxError`.

### 15.57. ES2019–ES2026 library batch (реализовано)

Второй пакет Roadmap §11: базовые library-методы ES2019–ES2026 без крупного
рефакторинга ядра.

- `globalThis`.
- Array: `at`, `findLast`, `findLastIndex`, `flat`, `flatMap`, `toSorted`,
  `toReversed`, `toSpliced`, `with`. Новые методы используют ToLength и
  generic array-like путь; `flat`/`flatMap` работают по iterator/hole-семантике,
  non-mutating копии сохраняют holes. `slice` при отрицательных границах
  клампит итоговую длину до 0 (без `RangeError`).
- Object: `fromEntries`, `hasOwn`, `groupBy` (null-prototype результат).
  `Map.groupBy` возвращает настоящий `Map` с массивами групп.
- String: `at` (кодовая единица UTF-16, вне диапазона — `undefined`),
  `trimStart`, `trimEnd`, `replaceAll` (regexp требует `g`),
  `matchAll` (RegExp String Iterator, клон regexp с копией `lastIndex`),
  `isWellFormed`, `toWellFormed`. `split` с RegExp соблюдает правила пустого
  subject/пустого совпадения и захватов (пустой subject с совпадением — `[]`,
  иначе `[""]`).
- Symbol: well-known `Symbol.matchAll`.
- Iterator: глобальный `Iterator`, `Iterator.from` (GetIteratorFlattenable с
  primitive String handling, fallback на объект как iterator и возвратом
  самого iterator, если он instance of `Iterator`, иначе
  `%WrapForValidIteratorPrototype%` с `[[Iterated]]`), общий
  `%IteratorPrototype%` для Array/String/Map/Set/RegExp String итераторов и
  helper-методы `map`, `filter`, `take`, `drop`, `flatMap`, `reduce`,
  `toArray`, `forEach`, `some`, `every`, `find`.
- RegExp: `RegExp.escape` (консервативный escape синтаксиса и control-символов).
- Error: `cause` в конструкторе, `Error.isError`, `AggregateError` с `errors`.
- Math: `f16round` (binary16 round-to-nearest-even) и `sumPrecise`
  (компенсированное суммирование с масштабированием при переполнении).
- Promise: `finally`, `allSettled`, `any` (с `AggregateError`),
  `withResolvers`, `try`.
- Set: `union`, `intersection`, `difference`, `symmetricDifference`,
  `isSubsetOf`, `isSupersetOf`, `isDisjointFrom`; поддерживаются Set-like
  объекты с `size`/`has`/`keys`.
- JSON: superset-строки с U+2028/U+2029 и well-formed `stringify`
  (lone surrogates экранируются как `\uXXXX`).
- **Тест**: `es2019_2026_library.js`, `es2024_promise_error_math_edges.js`,
  `es2020_replace_matchall_edges.js`, `es2025_iterator_set_edges.js`.
- **Отложено до следующего пакета:** `Float16Array`, `using`/`await using`,
  `Atomics`/`SharedArrayBuffer`.
- **Ограничения:** `Math.sumPrecise` использует compensated floating-point
  суммирование, а не точную рациональную арифметику; `Promise.finally`
  использует внутренний Promise для ожидания thenable-результата
  `onFinally`, поэтому экзотические species-сценарии могут отличаться;
  `String.matchAll` вызывает пользовательский `@@matchAll`; для RegExp без
  переопределения строится клон с копией `lastIndex` и встроенный RegExp
  String Iterator, без полного species-пути.

### 15.58. RegExp: dotAll, named groups и hasIndices (реализовано)

Первый срез Wave 1 RegExp-конформанса.

- Флаг `s` (`dotAll`): `.` матчит line terminators; добавлены
  `RegExp.prototype.dotAll` и разбор флага в литералах/конструкторе.
- Named groups `(?<name>...)`: имена хранятся по номеру capture; дубликаты
  разрешены в альтернативах (см. §15.59); в результате `exec`/`match`
  появляется `groups`
  (null-prototype объект), а без именованных групп `groups === undefined`.
- Флаг `d` (`hasIndices`): `RegExp.prototype.hasIndices`, `indices`-массив
  `[start,end]` для каждого capture и `indices.groups` для именованных групп.
- Lookbehind `(?<=...)`/`(?<!...)`: проверка совпадения, заканчивающегося
  в текущей позиции; captures внутри положительного lookbehind сохраняются.
- Getter-ы `dotAll`/`hasIndices` возвращают `undefined` для не-RegExp объектов
  (как существующие `global`/`sticky`), что сохраняет корректный
  `RegExp.prototype.flags`.
- **Тест**: `es2019_2026_library.js`.
- Остальные Unicode/RegExp-возможности — §15.59.

### 15.59. Unicode RegExp: u/v, property escapes, modifiers и Symbol dispatch

- **`u`-режим:** атомы и классы работают с code points; литеральные astral
  символы, `\u{...}` и пары `\uD800\uDC00` объединяются; `.` и квантификаторы
  потребляют code point; `lastIndex`/captures остаются в code units.
- **`\p{...}`/`\P{...}`:** General_Category (включая агрегаты `L`, `N`, …),
  Script, Script_Extensions и code-point binary properties; также `Any`,
  `Assigned`, `ASCII`. Имена и значения сопоставляются точными алиасами UCD
  (loose matching не применяется). Данные — Unicode 17.0, сгенерированы в
  `src/jsunicode.pas` скриптом `scripts/gen_unicode_regex.py --ucd tmp/ucd-17.0.0 --ucd-version 17.0.0`.
  Генератор вычисляет `Cn`/`Assigned` до агрегации GC-групп (`C`/`Other`
  включает `Cn`) и трактует явные диапазоны `ScriptExtensions.txt` как
  перекрытие `Script`-значения по умолчанию (а не как дополнение к нему).
- **`v`-режим:** операции классов `&&` (intersection) и `--` (difference),
  вложенные классы и `\q{...}`-альтернативы. `\q{...}` — обычный
  ClassSetOperand: set-операции над ним валидны, negated-класс с
  multi-char/пустой строкой из `\q` отвергается early error (`MayContainStrings`),
  одиночный code point допустим; raw `ClassSetSyntaxCharacter` и reserved
  double punctuators (`~~`, `@@`, `!!`, ... кроме операторов `&&`/`--`) —
  SyntaxError, `\q` без `{` в `u/v` — SyntaxError. Выбор — самая длинная
  подходящая строка по числу code points. В `v+i` complement `\P`/`[^\p]`
  унифицирован как complement case-fold замыкания; в `u+i` сохранён
  raw-complement `\P` с canonicalize-сопоставлением.
- **Duplicate named groups:** одинаковые имена допустимы только в
  непересекающихся альтернативах; статическая проверка выполняется во всех
  режимах. `groups` получает первую совпавшую группу, а `\k<name>` при
  дубликатах выбирает сматчившуюся группу.
- **Named backrefs и replacements:** `\k<name>` и `$<name>` используют
  именованные capture-группы; forward-reference на группу, объявленную позже,
  разрешается; invalid/unknown имя в `u`-режиме — SyntaxError. Pre-scan
  `CollectNamedGroupNames` пропускает только синтаксически валидные имена;
  fallback строкового replace использует единый `GetSubstitutionValue`
  (старый `ExpandReplacement` удалён).
- **Флаги:** `u` и `v` взаимоисключающие; `uv`/`vu` — SyntaxError.
- **Inline modifiers:** `(?ims-ims:...)` с scoped-флагами; применяются к
  non-capturing группе. Ранние ошибки (дубликаты внутри add/remove,
  пересечение add и remove, обе половины пусты, повтор `-`, посторонние
  code points) проверяются в `jslexer.ValidateRegExpModifiers` для литералов
  до вычисления и в `TRegParser.ParseAtom` для `RegExp(...)`. Конструктор
  `RegExp(re, flags)` берёт `re.source`, а не `re.toString()`, поэтому
  внешние флаги не «запекают» модификаторы группы. Динамика `i` для
  `GetWordCharacters` (`\b`/`\B`/`\w`/`\W`, включая ſ/K при `u`, и
  `[\W]` в `iu`) обеспечивается вычислением word-принадлежности в
  `IsWordCodePoint` и отложенным `WordComplement` вместо запекания
  `CaseCloseRanges` на этапе разбора.
- **Symbol dispatch:** `String.prototype.match/search/replace/split/matchAll`
  вызывают пользовательские `Symbol.match/search/replace/split/matchAll`;
  `Array.prototype.concat` учитывает `Symbol.isConcatSpreadable`, а
  `with` — `Symbol.unscopables` (включая Array.prototype-набор).
- **`String.fromCodePoint`** добавлен для тестовой обвязки Test262.
- **Тест:** `regexp_unicode.js`, `regexp_unicode_edges.js`,
  `regexp_wave3_named_groups.js`, `regexp_v_strings.js`, `regexp_r1_stress.js`,
  `regexp_nonbmp_fold_stress.js`, `regexp_modifiers.js`; выборочный срез
  Test262 `--feature regexp-modifiers`: 230/230 файлов, 460/460 запусков
  (2026-12-24, commit `e4a5a93b463b`, FPC 3.2.2).
- **Ограничения:** Unicode-данные 17.0 (актуальная UCD; при переходе Test262 на новую версию таблицы нужно перегенерировать); emoji string properties (`RGI_Emoji`, `Basic_Emoji`, …)
  требуют отсутствующего UCD-пакета и остаются accepted debt; simple case
  folding для `i` реализован, включая non-BMP (литералы, классы, property
  escapes, lookaround/backrefs и v-mode string classes); ленивые квантификаторы
  в lookbehind требуют backward-матчера; тяжёлые generated property-тесты
  остаются вне курируемого прогона.

### 15.60. Генераторы `function*`/`yield`/`yield*` (ASY-1, реализовано)

- **Синтаксис/ранние ошибки:** generator declarations/expressions,
  object/class/static generator methods, `yield`/`yield*` с ASI-правилами
  (`yield` + newline завершает выражение, `yield*` без newline), запрет
  `yield` в параметрах, generator-expression имени `yield`, `"use strict"`
  с non-simple параметрами и дубликатов BoundNames. `yield` остаётся
  допустимым именем generator declaration в sloppy-режиме.
- **VM:** `RunFrameCore` — resumable instruction loop. На suspend сегмент
  `FStack` копируется в `TJSFrame.SuspendedStack`, кадр снимается с
  `FFrames`, а абсолютные `TryDepths`/`Base` сдвигаются при resume. Объект
  `TJSGenerator` владеет приостановленным кадром; `TJSFrame.Trace` покрывает
  `this`, `new.target`, `arguments`, slots, окружения, completion,
  делегированный iterator и сам generator object.
- **Семантика:** `next/return/throw`, `finally` (включая `yield` в finally),
  `for-of` с закрытием итератора, `yield*` с кэшированным `next`, пробросом
  `return/throw`, `IteratorClose`, завершением по `done` и возвратом
  iterator-result object без преждевременного чтения `value`.
- **Интринсики/прототипы:** `%GeneratorPrototype%`, `%GeneratorFunction%`,
  `%GeneratorFunction.prototype%`, `prototype` generator-функции, цепочка
  `generator function -> GeneratorFunction.prototype -> Function.prototype`,
  `Symbol.iterator`, `Symbol.toStringTag`, restricted `caller`/`arguments`,
  динамический `GeneratorFunction`.
- **Параметры:** параметры/defaults/hoisting выполняются при вызове
  generator-функции; тело стартует только на первом `next()`; первый
  аргумент `next()` игнорируется. `return()`/`throw()` до старта не выполняют
  тело/finally.
- **Отладчик:** кадр generator повторно добавляется в `FFrames` на resume;
  breakpoints/step-over внутри тела и просмотр locals работают; проверено
  `debug_test`.
- **Тесты:** `tests/cases/generator_es6.js`, `gc_test` (выживание
  приостановленного кадра), `debug_test` (пауза/шаг после resume).
- **Test262:** курируемый срез расширен generator-путями и
  `GeneratorFunction/GeneratorPrototype`, включая generated `dstr`-кейсы;
  текущий полный срез — 7306/7306 файлов, 14419/14419 запусков.
  Раздельное parameter/body environment, name inference, named function
  expression binding, ранние ошибки `super` и strict async for-await dstr
  закрыты в Wave 1–4.

### 15.61. Async functions/`await` (ASY-2, реализовано)

- **Синтаксис:** async function declarations/expressions, object/class/static
  async methods, async arrows (`async x =>`, `async (x) =>`), контекстный
  `async`/`await`, запрет `await` в параметрах, escaped `async` не является
  модификатором, `async function*` — async generators.
- **VM:** async-вызов создаёт result Promise и синхронно запускает тело до
  первого `opAwait`; `await` снимает кадр в `TJSAsyncContext`, подписывается
  на Promise через `TJSAsyncHost`, а fulfilled/rejected resume идут
  микрозадачей. Rejected `await` вводит исключение в точку await, поэтому
  работают обычные `try/catch/finally`.
- **Promise:** `TJSPromiseSupport` реализует `TJSAsyncHost`; await-реакции не
  зависят от пользовательского species. Ошибка тела/параметров отклоняет
  result Promise, а не выбрасывается синхронно.
- **Интринсики:** `%AsyncFunction%`, `%AsyncFunction.prototype%`
  (`Symbol.toStringTag`, restricted caller/arguments через `Function.prototype`),
  async-функции не конструкторы и не имеют своего `prototype`.
- **GC/debugger:** `TJSAsyncContext`/кадр/Promise трассируются; breakpoint
  после await и просмотр locals проверены `debug_test`; GC-выживание
  приостановленного кадра — `gc_test`.
- **Тесты:** `async_await.js`; Test262-срез расширен async-функциями, async
  arrows/methods и `AsyncFunction` (7306/7306 файлов, 14419/14419 запусков).
  Async generators — §15.63; top-level await — §15.64.

### 15.62. Async iteration (`for await...of`, `Symbol.asyncIterator`)

- **Синтаксис:** `for await (... of ...)` в async-функциях и на module top level;
  `for await` с `in`/обычным `for` — SyntaxError.
- **Iterator protocol:** `Symbol.asyncIterator`; если его нет, sync iterable
  оборачивается в Async-from-Sync iterator, который await-ит `value` каждого
  результата. `GetAsyncIterator` проверяет callable-методы и объектность
  итератора.
- **VM/компилятор:** скрытая переменная итератора, `await next()` через
  `opAwait`; break/return выполняют `await iterator.return()`. Итератор
  закрывается для активных async-циклов.
- **Тесты:** `tests/cases/async_iteration.js` (sync/async iterables,
  generators, strings, arguments, promise values, break/close);
  Test262-срез расширен `for-await-of`/`Symbol.asyncIterator`
  (7306/7306 файлов, 14419/14419 запусков).
- Async generators (`async function*`, async `yield`/`yield*`) реализованы
  в §15.63.

### 15.63. Async generators (`async function*`, async `yield`/`yield*`)

- **Синтаксис:** async generator declarations/expressions, object/class/static
  async generator methods; `yield` и `await` в одном теле; `yield*` делегирует
  sync/async iterables с await каждого шага.
- **Объект/VM:** `TJSAsyncGenerator` владеет кадром, очередным method Promise
  и await-Promise; `next/return/throw` возвращают Promise. Кадр может
  приостанавливаться на yield (к вызывающему) и await (к Promise-реакции).
- **Семантика:** `return()` через finally с yield/await, `throw()` в точку
  yield, завершение с await-ом возвращаемого значения, очередь запросов
  next/return/throw во время выполнения.
- **Интринсики:** `%AsyncIteratorPrototype%`, `%AsyncGeneratorPrototype%`,
  `%AsyncGeneratorFunctionPrototype%`, `%AsyncGeneratorFunction%`,
  `Symbol.asyncIterator`, `Symbol.toStringTag`; функции не конструкторы,
  их `.prototype` наследует `%AsyncGeneratorPrototype%`.
- **Тесты:** `async_generator.js`; Test262-срез расширен async generator
  путями (7306/7306 файлов, 14419/14419 запусков); GC/debugger — `gc_test`/
  `debug_test`.

### 15.64. Модули ES2015: MOD-1 + MOD-2 + MOD-3 (реализовано)

- **Грамматика.** Парсер получает module goal (`TJSProgram.IsModule`), строгий
  режим включается по умолчанию. Поддерживаются `import`/`export`:
  `import 'm'`, default/named/namespace-импорты, `export` локальных
  объявлений, `export {x as y}`, `export ... from`, `export * from`,
  `export default` (выражение, именованная/анонимная функция или класс).
  `import()`/`import.meta` реализованы в MOD-4 (§15.65); top-level `await`
  реализован (ASY-4).
  Import/export допустимы только на верхнем уровне module goal.
- **AST.** Новые узлы `nkImportDeclaration`, `nkExportNamed`,
  `nkExportDefault`, `nkExportAll`, спецификаторы импорта/экспорта. Для
  анонимного default-объявления используется синтетическое локальное имя
  `*default*`; именованное сохраняет своё имя.
- **Module record.** Новый `jsmodules.pas`: per-engine кэш записей по
  разрешённому specifier, исходник, `TJSFunctionProto`, module environment,
  namespace, импорты/экспорты, статус (`jmsLoaded/jmsInstantiating/
  jmsResolving/jmsEvaluating/jmsEvaluated/jmsErrored`), список запрошенных
  модулей. Module record — GC-корень
  через `MarkExtraRoots`; прототип удерживается refcount-ом записи.
- **Окружение и live bindings.** Module environment — declarative env с outer =
  global env; top-level `var` не попадает на глобальный объект, `this` в
  модуле — `undefined`. Все top-level bindings создаются на этапе
  инстанцирования: `var` = `undefined`, функции инициализируются сразу
  (метаданные `TJSFunctionProto.ModuleFunctionInits`), `let/const/class`
  остаются в TDZ. Импортируемая локальная привязка — неизменяемый alias на
  binding экспортёра (`TJSBinding.AliasBinding/AliasEnv`), поэтому чтение
  всегда видит актуальное значение, а запись даёт `TypeError`.
- **Линковка и циклы.** После загрузки графа создаются окружения и bindings
  всех модулей, затем разрешаются импорты/экспорты с защитой от циклов.
  `ResolveExport`/`GetExportedNames` обрабатывают `export *`, конфликтующие
  экспорты и отсутствующие имена; циклические зависимости вычисляются по
  правилам module evaluation (зависимости — до зависимого модуля).
- **Namespace.** `TJSModuleNamespace` — объект с null-prototype,
  `Symbol.toStringTag = "Module"`, non-configurable enumerable свойствами;
  значения читаются из live bindings при доступе. Запись/переопределение
  свойств namespace запрещены.
- **Публичный API.** `TJSEngine.EvaluateModule(ASource, ASpecifier)` возвращает
  completion Promise, fulfilled namespace-ом корневого модуля (ASY-4).
  Загрузка импортов идёт через host-callbacks `OnModuleResolve`/
  `OnModuleLoad` (без глобального состояния и без привязки движка к файловой
  системе); путь/политику задаёт хост. Повторный `EvaluateModule` с тем же
  specifier возвращает тот же Promise из per-engine кэша.
- **Ошибки.** Синтаксис/загрузка/линковка — синхронные `EJSSyntaxError`/
  `EJSCompileError`/`EJSThrow`; отсутствующий модуль/экспорт и нарушение
  live binding — `EJSThrow` с `TypeError`/`SyntaxError`. Ошибки execution и
  rejected top-level await приходят rejection-ом completion Promise;
  `LastError` описывает только синхронную границу.
- **Реализация/тесты.** `jsmodules.pas` (`TJSModuleRecord`,
  `TJSModuleManager`, `TJSModuleNamespace`, `TJSModuleHost`), module-ветки
  lexer/parser/compiler, `ModuleFunctionInits`, block-function hoisting для
  module goal, alias-bindings в `jscore`/`jsvm`. Host API —
  `EvaluateModule`/`OnModuleResolve`/`OnModuleLoad`. `tests/modules_test.lpr`
  покрывает default/named/namespace, `export *`, live bindings, циклы,
  разрешение specifier-а, module namespace/descriptor, block functions,
  кэш, `this`/top-level var и запрет записи в импорт. Полный `run_tests.sh`
  зелёный; ES5.1 Test262 8087/8087 (15269/15269), supported-subset
  7306/7306 (14419/14419). Dynamic `import()`/`import.meta` реализованы в
  §15.65, import attributes/JSON-модули — §15.66; top-level await — §15.64.

### 15.65. Dynamic `import()` и `import.meta` (MOD-4, реализовано)

- **Синтаксис.** `import(expr)` разбирается как expression и доступен в script
  и module goal; `import.meta` разрешён только в module goal и внутри функций
  этого модуля. `new import(...)`/`new import.meta` отклоняются парсером.
  Второй аргумент options реализован в MOD-5 (§15.66).
- **AST/compiler.** Добавлены `TJSImportExpression`/`TJSImportMetaExpression`
  (`nkImportExpression`/`nkImportMeta`), компилируемые в `opImport`/
  `opImportMeta`. `TJSFunctionProto.ModuleSpecifier` хранит referrer и
  наследуется вложенными функциями, class field initializer и static block.
- **Runtime.** `TJSModuleManager` назначает VM-хуки `OnDynamicImport`/
  `OnImportMeta`. Dynamic import сразу возвращает Promise, а загрузку/evaluation
  выполняет в микрозадаче (`TJSImportJob`), поэтому текущий script/module
  завершает синхронную часть раньше импортированного модуля. Используется тот
  же per-engine кэш/граф
  (`Resolve` → `Load`/`CreateRecord` → `PrepareAll` → `StartEvaluation`),
  переиспользует completion Promise/namespace и превращает resolve/load/link/
  parse/eval-ошибки в rejected Promise, не покидая JS синхронным throw.
  Бюджет/память/lifetime не подменяются Promise.
- **`import.meta`.** Один null-prototype extensible объект на module record,
  стабильный при повторном доступе, внутри функций, class fields и static
  blocks; хранится как GC-корень.
  Host наполняет его через новый `OnModuleImportMeta` (`TJSModuleHost.
  PopulateImportMeta`), вызываемый один раз; по умолчанию объект пуст.
- **Тесты.** `tests/modules_test.lpr` покрывает dynamic import из script и
  module, referrer, повторный namespace, `await import()`, missing/load/link/
  eval rejection, порядок evaluation в микрозадаче, `import.meta` identity/
  prototype/host-populate, class fields/static blocks, запрет в script goal и
  GC между load и settle. Полный `run_tests.sh` зелёный.

### 15.66. Import attributes и JSON-модули (MOD-5, реализовано)

- **Синтаксис.** Статические `import`/`export ... from` принимают
  `with { type: "json" }`; dynamic import принимает options:
  `import(specifier, { with: { type: "json" } })`. Поддерживается только
  `type: "json"`; неизвестный ключ/тип в статическом коде — ранняя
  `SyntaxError`, в dynamic options — rejected `TypeError`.
- **AST/parser.** `TJSImportDeclaration.ModuleType` и
  `TJSExportDeclaration.ModuleType` хранят проверенный тип; dynamic
  `TJSImportExpression.Options` компилируется вторым операндом `opImport`.
  `ParseImportAttributes` разбирает `with`, строковые значения и отклоняет
  `assert`/неизвестные атрибуты.
- **Module record.** Запрос/кэш модулей учитывает `ModuleType`: JS и JSON с
  одним specifier — разные записи. JSON-запись (`json`) не имеет
  `TJSFunctionProto`: её единственный binding `*default*` инициализируется
  распарсенным значением, `default` экспортируется в namespace, evaluation
  завершается fulfilled Promise без запуска VM-кадра.
- **Host.** `TJSModuleHost.ParseJSON` — мост к JSON-парсеру; engine
  реализует его через `FJson.ParseJSON`, поэтому JSON-модули не требуют
  зависимости `jsmodules` от `jsjson`. Ошибки JSON parse — `SyntaxError`;
  повторный импорт возвращает тот же namespace/Promise.
- **Тесты.** `tests/modules_test.lpr` покрывает static/default/namespace/
  re-export JSON, dynamic options, invalid JSON, unknown type/attribute,
  cached namespace. Полный `run_tests.sh` зелёный.

### 15.67. Symbols (non-registered) как ключи WeakMap/WeakSet (OBJ-5, реализовано)

- WeakMap/WeakSet принимают object- и незарегистрированные symbol-ключи;
  `Symbol.for` и остальные примитивы для `set`/`add` дают `TypeError`, а
  `get`/`has`/`delete` возвращают `undefined`/`false`. Это соответствует ES2023 `symbols-as-weakmap-keys`.
- Symbol хранится в обычном entry-list, identity определяется внутренним
  ключом (`StringValue`), поэтому два `Symbol("x")` не совпадают.
- Object- и незарегистрированные symbol-ключи не удерживаются GC и
  вычищаются после mark-фазы; symbol-значения собираются GC с сохранением
  identity через символьные ключи property map, поэтому `Symbol.for`-реестр
  остаётся GC-корнем, а обычные symbol-ы — нет.
- Тесты: `tests/cases/es6_collections_extra.js` (set/get/has/delete, ctor,
  разные symbol-ы) и `tests/gc_test.lpr` (symbol-записи переживают GC).

### 15.68. Symbol.species-маршрутизация (OBJ-4, реализовано)

- `Array`, `Promise` и `RegExp` имеют собственный `@@species` getter,
  возвращающий `this` (`Array[Symbol.species] === Array` и т.д.).
- `ArraySpeciesCreate` используется в `map/filter/slice/concat/splice/flat/
  flatMap`: для настоящего Array читается `constructor[@@species]`; `null`
  означает стандартный Array, не-конструктор — `TypeError`, результат
  конструктора обязан быть объектом. Generic array-like создаёт обычный
  Array.
- Результат species заполняется через CreateDataProperty; длина выставляется
  с throw-семантикой. Ошибка создания индекса/длины — `TypeError`.
- Заодно исправлен прототип Array-subclass: `new SubArray()` использует
  `NewTarget.prototype`, поэтому `instanceof` и species работают корректно.
- Promise `then` использует species capability; RegExp getter доступен для
  совместимости (его split/exec не создают derived RegExp).
- Тест: `tests/cases/species_es6.js` (Array/Promise/RegExp identity,
  Array-subclass, custom/null/invalid species, Promise subclass).

### 15.69. Unhandled rejection и порядок микрозадач (ASY-6, реализовано)

- `TJSPromiseObject.UnhandledQueued` отмечает rejected Promise без реакций.
  `TJSPromiseSupport.FUnhandled` — per-engine список-корень; при добавлении
  любой реакции (`then`/`catch`/await/adoption) `MarkHandled` снимает запись.
- После опустошения очереди микрозадач `DrainMicrotasks` вызывает
  `CheckUnhandledRejections`: каждый Promise репортится ровно один раз,
  reason передаётся синхронно в `TJSEngine.OnUnhandledRejection`, счётчик —
  `UnhandledRejectionCount`. Значение reason валидно только во время callback;
  для хранения нужен `Protect`.
- Promise/`queueMicrotask` jobs остаются FIFO; вложенные реакции добавляются
  в конец очереди. Async body rejection теперь сбрасывает
  `TJSVM.ExceptionActive`, поэтому drain/checkpoint не пропускается.
- Тест `tests/unhandled_test.lpr`: direct/derived/async rejection,
  synchronous/microtask/late handling, счётчик/event и FIFO-порядок
  Promise/queueMicrotask.

### 15.70. Async iterator helpers (LIB-19, реализовано)

- `AsyncIterator` (global) и `%AsyncIteratorPrototype%` получили
  `map/filter/take/drop/flatMap` и потребители
  `toArray/forEach/some/every/find/reduce`; `AsyncIterator.from` принимает
  async/sync iterable и оборачивает sync iterator через Async-from-Sync.
- Helper-объект хранит source/callback/inner/counter; `next()` и `return()`
  возвращают Promise. Callback/iterator ошибки отклоняют Promise, значения
  callback-ов await-ятся. `take()` при исчерпании вызывает `return()` source,
  чтобы закрыть async generator.
- Состояния шага/потребителя — traced `TJSObject`; цикл идёт через
  `TJSAsyncHost.AsyncResolveValue/AsyncThen`, без фоновых потоков.
  `flatMap` принимает sync/async iterable результата.
- Тест `tests/cases/async_iterator_helpers.js`: map/filter/take/drop/flatMap,
  все потребители, async callback, async generator, закрытие `take` и
  rejection callback-а.

### 15.71. Explicit resource management: `using`/`await using` (HOST-5/HOST-6, реализовано)

- Parser понимает `using x = expr;` и `await using x = expr;` в statement
  list/block, script и module top level, а также `for (using ...)`/
  `for (await using ...)`; `await using` разрешён в async function и module
  top level. Несколько declarators допускаются; destructuring в `using`
  запрещён грамматикой и даёт раннюю `SyntaxError`.
- `for (using x = init; ...)` держит binding на scope всего цикла и
  освобождает в конце оператора, включая ошибки последующих инициализаторов;
  `for (using x of ...)`/`for (await using x of ...)` создаёт fresh binding
  на итерацию и освобождает в конце каждой итерации. Реализованы
  `DisposableStack`/`AsyncDisposableStack` (`use`/`adopt`/`defer`/`dispose`/
  `move`/`disposeAsync`, `Symbol.dispose`/`Symbol.asyncDispose`, `SuppressedError`).
- Compiler понижает `using` в вложенные try/finally в обратном порядке.
  Инициализатор хранится в скрытой binding-переменной текущего scope; обычная
  binding создаётся как `let`-подобная (`dkConst`) и видна в остатке блока.
  `return`/`break`/`continue`/throw проходят через finalizer.
- Sync finalizer вызывает `Symbol.dispose`; `await using` предпочитает
  `Symbol.asyncDispose`, затем `Symbol.dispose`, и await-ит результат.
  Null/undefined — no-op; не-объект — TypeError; отсутствующий
  dispose-метод — допустим.
- Ошибки dispose комбинируются с ошибкой тела/предыдущего dispose через
  новый `SuppressedError(error, suppressed, message?)`; добавлены
  `Symbol.dispose`/`Symbol.asyncDispose`.
- Тесты: `using_es2026.js`, `using_async_es2026.js`, `modules_test` (top-level
  module using/await using). Полный `run_tests.sh` зелёный.

### 15.72. Proper tail calls в strict mode (ASY-5, реализовано)

- Compiler в strict-функциях распознаёт прямой `return call(...)` /
  `return obj.m(...)` без spread/optional/super/direct eval и вне
  активного try-finally/iterator-exit. Вместо `opCall` эмитится `opTailCall`.
- VM выполняет такой вызов через `CreateScriptFrame` с тем же `Base` и
  переиспользует текущий кадр: `RunFrameCore` завершает старый кадр, а
  `RunFrame` продолжает новый без роста `FFrames`. Для native/bound/
  generator/async/class-constructor применяется обычный вызов, его результат
  становится результатом кадра.
- Сохраняются `this`, аргументы, closures, `arguments`/strict-this и
  вычисление callee/args до передачи управления. `try/finally` и
  `for-of`/`for-await` cleanup по-прежнему выполняются; PTC через них не
  применяется.
- Ограничение: PTC распознаётся для прямого CallExpression в return, но не
  для call внутри conditional/logical expression.
- Тест: `tests/cases/proper_tail_calls.js` (100k recursion, mutual,
  member/closure/native call, finally cleanup).

### 15.73. BigInt: primitive и базовая арифметика (BIN-4, реализовано)

- Новый `TJSValueKind.jvkBigInt`; значение хранится канонической десятичной
  строкой со знаком в `TJSValue.StringValue`. Это сознательно выбрано вместо
  динмассивов лимбов: правила проекта запрещают `array of ...`, а строковые
  алгоритмы не требуют новых коллекций.
- `jsbigint.pas` реализует нормализацию, сравнение, `+ - * / % **`, битовые
  `& | ^ ~ << >>` через two's-complement, `asIntN/asUintN`, разбор
  `StringToBigInt` (десятичные и `0x/0o/0b`, sign только для decimal) и
  `toString(radix)`. Деление — длинное; умножение/сложение — школьные
  алгоритмы; ширина/сдвиг ограничены `JSBigIntMaxWidth` для защиты от
  неконтролируемой памяти.
- Лексер принимает суффикс `n` для целых литералов (hex/bin/oct/dec,
  numeric separators), отклоняет дробные/экспоненциальные/legacy-octal формы;
  `NumberValue` для очень больших radix-литералов насыщается, чтобы сканер не
  поднимал FPU overflow. Parser сохраняет BigInt-литерал в `lkBigInt`, compiler
  кладёт primitive в пул констант.
- VM: `ToNumeric` различает Number/BigInt, смешивание в арифметике даёт
  `TypeError`; `+` сохраняет string-concatenation; unary `+`/`>>>`/`JSON`
  запрещены; relational/equality сравнения BigInt с Number/String реализованы
  без потери точности; `typeof` — `bigint`; инкремент/декремент сохраняют тип.
- Stdlib: `BigInt()` (без `new`), `BigInt.prototype.toString/valueOf/
  toLocaleString`, `BigInt.asIntN/asUintN`, wrapper `TJSBigIntObject`,
  `Object(1n)` и `[object BigInt]`, Map/Set/SameValueZero, Number(BigInt) и
  JSON TypeError. `BigInt64Array/BigUint64Array` остаются в `BIN-1`.
- Публичный host API: `TJSEngine.NewBigInt(const AValue: UnicodeString)`.
- Тесты: `tests/cases/bigint_es6.js/.expected`; ES2015–ES2026 Test262-срез
  расширен `built-ins/BigInt` и `language/literals/bigint` (на момент BIN-4 —
  2528/2528; текущий срез с typed arrays — §15.74).


### 15.74. ArrayBuffer, DataView и typed arrays (BIN-1, реализовано)

- `TJSArrayBuffer` владеет `PByte`-буфером и учитывает его в `MemoryLimit`;
  `TJSDataView`/`TJSTypedArray` — view-объекты, которые трассируют buffer и
  проверяют offset/длину. Типизированные массивы читают/пишут little-endian,
  DataView использует явный `littleEndian`-аргумент.
- Реализованы `ArrayBuffer` (`byteLength`, `slice`, `isView`,
  `Symbol.species`), `DataView` (все get/set Int/Uint/Float/BigInt, включая
  endianness), и 11 конструкторов `Int8Array`…`BigUint64Array` плюс
  `%TypedArray%` intrinsic, общий prototype, `BYTES_PER_ELEMENT`, `from`/`of`,
  indexed access и основные методы (set/subarray/slice/map/filter/reduce,
  find/index/join/sort/fill/copyWithin/at, iterator, toReversed/toSorted/with).
- `TypedArray.prototype.slice` при совпадении element kind источника и
  результата копирует сырые байты (сохраняя битовые паттерны NaN/-0, включая
  cross-realm views); при перекрывающемся backing store копирование идёт
  побайтно вперёд, как требует uint8-цикл спецификации.
- Конструкторы поддерживают length, typed array, ArrayBuffer+offset+length,
  iterable и array-like источники; BigInt-виды используют `ToBigInt`, Number-
  виды — `ToNumber`/`ToUint8Clamp`; species-маршрутизация учитывает
  `constructor[Symbol.species]`.
- `Float16Array`/base64-hex и базовые resizable/transferable/detached
  semantics реализованы; fixed-length и growable `SharedArrayBuffer`/
  `Atomics` — в §15.79. Immutable ArrayBuffer остаётся вне среза;
  fixed-length SAB `slice`/species реализован в C1, growable — в C2;
  integer-indexed exotic `DefineOwnProperty/[[Set]]` покрыт отдельно.
- Тест: `tests/cases/typedarray_es6.js/.expected`; Test262-срез расширен
  ArrayBuffer/DataView/TypedArray; текущий полный срез — 7306/7306
  файлов.


### 15.75. `BIN-6`/`BIN-5`/`BIN-2`: base64/hex, Float16 и resizable buffers

- `Uint8Array` получил `fromBase64`/`toBase64`, `fromHex`/`toHex`,
  `setFromBase64`/`setFromHex`, включая base64url-alphabet. Методы работают
  через тот же backing store и учитывают длину/offset receiver-а.
- `Float16Array` и `DataView.getFloat16/setFloat16` используют binary16
  round-to-nearest-even; `Math.f16round` был реализован ранее.
- `ArrayBuffer` поддерживает `maxByteLength`, `resizable`, `detached`,
  `resize`, `transfer` и `transferToFixedLength`. Typed-array/DataView views
  без явной длины автоматически следуют за buffer; при detach их длина/доступ
  становятся пустыми, DataView бросает TypeError.
- В курируемый срез входят resizable/detached/transfer, Base64/Hex,
  fixed-length и growable SharedArrayBuffer/Atomics; исключён immutable
  ArrayBuffer. Базовые сценарии также покрыты `tests/cases/typedarray_es2026.js`,
  `sharedarraybuffer_atomics.js`, `sab_c1.js`, `sab_c2.js`.


### 15.76. Proxy и revocable (OBJ-1/OBJ-2, реализовано полностью)

- `jsproxy.pas` добавляет `TJSProxy` и `TJSProxyFunction`; object/function
  proxy хранят target/handler в `TJSProxyState`, который вызывает ловушки
  через `TJSVM`. Обычные объекты не меняют fast-path.
- Реализованы `get`, `set`, `has`, `deleteProperty`, `ownKeys`,
  `getOwnPropertyDescriptor`, `defineProperty`, `getPrototypeOf`,
  `setPrototypeOf`, `isExtensible`, `preventExtensions`, `apply`, `construct`;
  `Proxy.revocable` возвращает `{proxy, revoke}` и после revoke все операции
  дают `TypeError`.
- Object/Reflect-операции используют virtual `IsExtensible`/
  `PreventExtensions`/prototype-методы, поэтому proxy подключается без
  отдельной ветки в stdlib.
- W3-0: полный `built-ins/Proxy` (nested target, invariants,
  observable/order `Object.assign/entries/values/getOwnPropertyDescriptors`)
  зелёный; traps/revocable/apply/construct покрыты `tests/cases/proxy_es6.js`.

### 15.77. WeakRef и FinalizationRegistry (HOST-4, реализовано)

- `TJSWeakRefObject` хранит `[[Target]]` **без трассировки**. После mark-фазы
  `PruneWeakEntries` очищает target, если он не был помечен; `deref` возвращает
  живой target или `undefined`. Возвращённый target попадает в per-heap
  `FKeptValues` (KeepDuringJob) и доживает до конца текущей idle-границы. Сам
  объект WeakRef, его прототип и обычные свойства трассируются как у обычного
  объекта.
- `TJSFinalizationRegistryObject` хранит callback (сильная ссылка), список
  ячеек `{Target, HeldValue, UnregisterToken}`. Target и unregister token не
  трассируются, `HeldValue` трассируется, пока ячейка жива. `register`
  проверяет `CanBeHeldWeakly`, запрещает `SameValue(target, heldValue)` и
  валидирует token; `unregister` удаляет все ячейки с тем же token.
- `TJSHeap` получает post-sweep очередь `TJSFinalizationJob` (callback +
  `HeldValue`). `PruneWeakEntries` живого registry переносит ячейки с мёртвым
  target в очередь; значения очереди — GC-корни. Очередь не выполняется внутри
  `CollectGarbage`: движок опустошает её на idle-границе (`DrainMicrotasks`,
  ручной `TJSEngine.CollectGarbage`), без фоновых потоков и глобального
  состояния.
- Ошибка cleanup callback не ломает очередь: она попадает в `LastError`,
  остальные задачи продолжают выполняться. `EJSBudgetExceeded` пробрасывается.
- `WeakRef`/`FinalizationRegistry` — per-heap intrinsics; constructor callback
  использует `newTarget.prototype` с fallback на встроенный прототип и
  `CanBeHeldWeakly` из `TJSHeap`. Symbol-цели участвуют в GC; `deref`/cleanup
  очищаются после потери сильных ссылок с сохранением identity символов.
- Тесты: `tests/cases/weakref_finalization_es2021.js`, `tests/gc_test.lpr`
  (сборка target, очистка, callback и unregister) и Test262
  `built-ins/WeakRef`/`built-ins/FinalizationRegistry` в поддерживаемом срезе.

### 15.78. Worker runtime и event loop (F12, реализовано в host-подмножестве)

- Новый `jsworker.pas` даёт `TJSWorker` и `TJSWorkerManager`. Каждый worker —
  отдельный `TJSEngine` на собственном `TThread`; heap-ы не пересекаются.
  Глобального состояния нет, критическая секция/`TEvent` принадлежат worker-у.
- JS-сторона worker-а: `postMessage(value[, transfer])`, `onmessage`, `close`
  и `self` (alias глобального объекта). Host отправляет сообщения через
  `TJSWorker.PostMessage`, получает — через `OnMessage` после
  `TJSWorker.Poll`/`TJSWorkerManager.Poll` на main-потоке. Callback получает
  значение, уже клонированное в heap вызывающего движка.
- Worker thread выполняет скрипт, затем крутит host-driven event loop:
  принимает inbox-сообщения, вызывает `onmessage({data})`, прокручивает
  `ProcessDeferred`/микрозадачи с коротким ожиданием события. Вложенные
  worker-ы и `importScripts` не входят в это подмножество.
- `TJSCloneGraph` реализует structured clone между heap-ами: primitives,
  BigInt, строка/boolean/null/undefined, обычные объекты, Array, Map, Set,
  Date, RegExp, Error, ArrayBuffer, DataView и typed arrays, включая циклы и
  общие ArrayBuffer-узлы. Функции, Symbol, boxed primitives, WeakMap/WeakSet, WeakRef/
  FinalizationRegistry, Promise и Proxy отклоняются `DataCloneError`.
  Переносятся только enumerable string-key properties; prototype не
  сохраняется. Передача ArrayBuffer (`transfer`) копирует байты и после
  успешной сериализации detached-ит источник; duplicate/отсоединённый buffer
  дают `DataCloneError`.
- `TJSWorkerManager` — per-host список worker-ов: `Add`, `StartAll`, `Poll`,
  `TerminateAll`, `WaitForAll`. Завершение/ошибка скрипта приходят как
  outbox-события; host обязан периодически вызывать `Poll`. Бюджеты
  (`StepLimit`/`TimeLimitMs`/`MemoryLimit`) задаются до `Start`.
- Ограничение: событийный цикл worker-а не заменяет host-loop; таймеры
  используют тот же `ProcessDeferred`, фоновых глобальных планировщиков нет.
  Тест: `tests/workers_test.lpr`.

### 15.79. SharedArrayBuffer и Atomics (BIN-3/C1/C2)

- `TJSSharedBufferData` — refcounted byte backing store с `TCriticalSection`
  и waiter-list. `TJSArrayBuffer.CreateShared` создаёт wrapper, который
  разделяет store между heap-ами; GC-деструктор уменьшает refcount, последний
  ref освобождает память. `SharedArrayBuffer` поддерживает конструктор,
  `byteLength`, `maxByteLength`, `growable`, `grow` и `slice` через
  `constructor[Symbol.species]`. Growable SAB хранит `MaxByteLength`/
  `Growable`, растит store под lock и зануляет новые байты; auto-length
  typed arrays/DataView отслеживают `ByteLength`.
- Structured clone (`jsworker.pas`) передаёт SAB как shared-data reference, а
  не копирует байты. Transfer list отклоняет SAB (`DataCloneError`).
- `Atomics` (`jsatomics.pas`) реализует `load/store/add/sub/and/or/xor/
  exchange/compareExchange/isLockFree/notify/wait/waitAsync` для integer
  typed arrays. Операции над одним store сериализуются его lock; `Atomics.wait`
  разрешён только при `AtomicsWaitAllowed` (worker включает автоматически).
- `Atomics.waitAsync` создаёт Promise и waiter без фонового глобального
  планировщика: `TJSAtomicsSupport.PumpAsync` вызывается из
  `DrainMicrotasks`, проверяет notify/deadline и завершает Promise; значения
  очереди — GC-корни.
- Тесты: `tests/cases/sharedarraybuffer_atomics.js`, `tests/cases/sab_c1.js`,
  `tests/cases/sab_c2.js`, `tests/workers_test.lpr` (SAB sharing,
  `Atomics.wait`, manager) и Test262 `built-ins/Atomics` +
  fixed-length/growable `built-ins/SharedArrayBuffer` в C1/C2-срезе.
  Immutable ArrayBuffer не входит.

### 15.80. String.prototype.normalize (HOST-3, реализовано)

- `src/jsunidata.pas` — generated-таблицы Unicode 15.0.0: декомпозиция
  (canonical/compatibility), combining class и пары канонической композиции;
  Hangul обрабатывается алгоритмически. Генератор —
  `scripts/gen_unicode_normalize.py`.
- `JSUnicodeNormalize` работает с code points из UTF-16 (lone surrogates
  сохраняются), рекурсивно раскрывает decomposition, делает canonical
  reorder и (для NFC/NFKC) composition с blocking-правилами.
- `String.prototype.normalize` принимает NFC/NFD/NFKC/NFKD, по умолчанию NFC;
  неверная форма — `RangeError`, Symbol form/this — `TypeError`.
- Тест `tests/cases/normalize_es6.js` и Test262 `built-ins/String/prototype/
  normalize` входят в курируемый срез. Данные Unicode 15.0.0; при обновлении
  до 15.1 нужно перегенерировать таблицы.

### 15.81. Intl (HOST-1: практическое подмножество + расширенный stub API)

- `src/jsintl.pas` даёт `Intl.getCanonicalLocales`, `Intl.NumberFormat`,
  `Intl.DateTimeFormat`, `Intl.Collator`, `Intl.PluralRules`, а также
  расширенный stub-совместимый API `Intl.Locale`, `Intl.RelativeTimeFormat`,
  `Intl.ListFormat`, `Intl.DisplayNames`, `Intl.Segmenter` (+ `Segments`/
  `containing`), `Intl.DurationFormat` (staging), `Intl.supportedValuesOf`,
  `Intl.__corvusStub`, `PluralRules.selectRange` и расширения
  `NumberFormat`/`DateTimeFormat` (подробности ниже).
- Поддерживаемые локали — `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`; `root` и
  canonicalization `en`/`ru`/`de`/`fr`/`tr`/`be` приводят к выбранным формам.
  Данные встроены в `src/jsintldata.pas` (CLDR 44/Unicode 15.1, генератор
  `scripts/gen_intl_data.py`).
- NumberFormat: decimal/percent/currency, grouping, min integer/fraction
  digits, `currencyDisplay` (symbol/code/narrowSymbol/name; `name` — one/few/
  many/other для семи валют с учётом видимых дробных разрядов и plural-
  метаданных локали, fallback — en-US-строка кода валюты), `signDisplay`
  (auto/always/never/exceptZero), `numberingSystem` (latn/arab/arabext/deva/
  beng/thai/fullwide), `format`/`formatToParts`/`resolvedOptions`.
- DateTimeFormat: year/month/day/hour/minute/second, `timeZone: "UTC"` или
  local (без IANA database), `calendar` (gregory/iso8601; формат
  григорианский), `hour12`, `hourCycle` (h11/h12/h23/h24),
  `format`/`formatToParts`/`resolvedOptions`.
- Collator: sensitivity base/accent/variant, `numeric` (естественный порядок
  чисел), `usage` sort/search, `caseFirst` false/upper/lower, `collation`
  (сохраняется в resolvedOptions). Встроенные локали без metadata используют
  root/en fallback сравнения; JSON/программные локали могут задать алфавит
  `CollationOrder` и дефолты `CollationCaseFirst`/`CollationNumeric`, которые
  применяются, если JS-опция не задана. PluralRules: cardinal categories
  en/de/fr/ru/tr, ordinal — en-US, а также CLDR-подобные правила из JSON/
  программных параметров (операнды `n/i/v/w/f/t/c/e`, `in`/`within`/`not in`/
  `not within`); видимые дробные разряды влияют на категорию; без правил —
  en-US cardinal fallback; min/max digits сохраняются в resolvedOptions;
  select/selectRange/resolvedOptions.
- Программные параметры локали: `TJSEngine.RegisterIntlLocale` +
  `TJSIntlLocaleParams`/`DefaultIntlLocaleParams` (разделители, позиция
  процента/валюты, дата/время, `HourCycle`, `NumberingSystem`, `Calendar`,
  символы семи валют, `PluralCardinal`/`PluralOrdinal`, `CollationOrder`/
  `CollationCaseFirst`/`CollationNumeric`); `TJSEngine.IntlDefaultLocale`
  задаёт локаль по умолчанию per-engine, fallback
  exact→language→default→en-US. `LoadIntlLocale`/`RegisterIntlLocaleJSON`
  загружают UTF-8 JSON (`percentBefore`, `numberingSystem`, `calendar`,
  `hourCycle`, `plural` с cardinal/ordinal по категориям, `collation` —
  строка или объект `order`/`caseFirst`/`numeric`, алиас `collationOrder`);
  некорректное plural-условие даёт `RangeError` и локаль не регистрируется.
- Полный CLDR, IANA timezone database и полный locale-sensitive collation
  **не входят в план**: набор данных фиксирован, расширение — программная
  настройка параметров/JSON (включая практические plural/collation metadata);
  решение зафиксировано 2026-12-22.
- Bound `format`/`compare` — traced TJSFunction-наследник, owner не
  становится dangling после GC.
- Тесты `tests/cases/intl_es6.js`, `intl_c4b.js`, `intl_tr.js`, `intl_be.js`,
  `intl_options.js`, `tests/intl_file_test.lpr`,
  `tests/intl_programmatic_test.lpr`, `tests/intl_w6_test.lpr`. Практические plural/collation metadata для JSON/программных локалей и
  `currencyDisplay:"name"` поддерживаются.


#### Intl API — stub implementation (2026-12-27)

Реализован расширенный `Intl` API в режиме stub-совместимости: программы
работают без ошибок, данные и форматирование практические (не полный CLDR).

- Конструкторы: `Intl.NumberFormat`, `Intl.DateTimeFormat`, `Intl.Collator`,
  `Intl.PluralRules`, `Intl.Locale`, `Intl.RelativeTimeFormat`,
  `Intl.ListFormat`, `Intl.DisplayNames`, `Intl.Segmenter`,
  `Intl.DurationFormat` (staging, TC39 Stage 3).
- `Intl.supportedValuesOf(kind)` (calendar/collation/currency/numberingSystem/
  timeZone/unit) и `Intl.__corvusStub = true` — нестандартное свойство только
  на объекте `Intl` (не на прототипах).
- Поддерживаемый набор локалей **не расширен**: 6 встроенных локалей
  (`en-US`, `ru-RU`, `de-DE`, `fr-FR`, `tr-TR`, `be-BY`) на CLDR 44/Unicode
  15.1. Для не-supported локалей форматирование идёт по en-US (новые
  formatters/DurationFormat/RelativeTimeFormat/ListFormat/Segmenter — en-US).
- `resolvedOptions().locale` сохраняет текущее правило ResolveLocale:
  exact → by-language → default.
- `Intl.DisplayNames`: английские имена языков/регионов/валют/скриптов из
  `jsintldata`; неизвестные коды возвращаются как есть (fallback code).
- `Intl.Segmenter`: базовая сегментация (grapheme — упрощённо TR29 с
  surrogate/combining/ZWJ/regional indicators; word — по пробелам/пунктуации;
  sentence — по `.`/`!`/`?`), не полная Unicode-сегментация.
- `Intl.DurationFormat` — staging; en-US long/short/narrow/digital.
- `Intl.Locale.maximize()`/`minimize()` возвращают `self` (таблица
  likely-subtags не реализована); `toString()` — канонизированный тег с
  учётом options/Unicode extensions.
- `RelativeTimeFormat`/`ListFormat`/`DisplayNames`/`DurationFormat`:
  `format`/`formatToParts`/`of`/`resolvedOptions`; `Segmenter.segment` →
  итерируемый `Segments` с `[Symbol.iterator]` и `containing(index)`.
- `NumberFormat`: добавлены `notation` (standard/scientific/engineering/
  compact), `compactDisplay`, `unit`/`unitDisplay`, `currencySign`
  (standard/accounting), `minimumSignificantDigits`/`maximumSignificantDigits`,
  `formatRange`/`formatRangeToParts`.
- `DateTimeFormat`: `dateStyle`/`timeStyle` (full/long/medium/short),
  `fractionalSecondDigits` (0–3), `weekday`/`era` (narrow/short/long),
  `year: "2-digit"`, `formatRange`/`formatRangeToParts`.
- `PluralRules.selectRange(start,end)` — отдельный callback; равные значения
  дают `select(start)`, иначе stub-категория `'other'`.
- `intl402` остаётся вне курируемого среза: в обычном режиме `run_full.py`
  исключает 3 421 файл / 6 842 expected run `intl402`; суммарное сканирование
  normal-mode без `--include-all` — 9 644 non-fixture файла / 19 074 run:
  9 236 feature-not-implemented, 399 host-required, 9 harness-limitation; плюс
  294 fixture. Локальных тестов `tests/` на новые Intl-классы (`Locale`/
  `RelativeTimeFormat`/`ListFormat`/`DisplayNames`/`Segmenter`/`DurationFormat`)
  нет — они покрываются только наличием в `src/jsintl.pas` и ручной проверкой.

### 15.82. UI-пример: редактор и отладчик (`ui/`)

- `ui/CorvusJSui.lpi` — Lazarus/LCL-проект, использующий `TJSEngine`.
  `OtherUnitFiles` содержит `../src`; требуются пакеты LCL и SynEdit.
- Возможности: редактор JavaScript с подсветкой, открытие/сохранение,
  Run, Debug, Continue, Step Into/Over/Out, Stop, breakpoint-ы по строкам
  (persistent по полному пути файла/документа и история watch-выражений в
  `ui-state.txt` в пользовательском каталоге конфигурации), Call Stack,
  Locals, Watch (DebugEvaluate в выбранном кадре), Output для
  `print(...)`/`console.*`/ошибок, Status Bar с причиной паузы и
  `source:line`. Вкладка Watch видна только на паузе и исчезает после
  Continue/Stop.
- `Debug` всегда ставит pending pause до `Evaluate`, поэтому останавливается
  на входе; Step-кнопки активны сразу. Breakpoint-ы задаются в строках
  редактора и переносятся в движок через `SetBreakpoint`.
- Подсветка: breakpoint-строки — light-red фон, текущая строка отладчика —
  light-yellow; реализовано через `SynEdit.OnSpecialLineMarkup`.
- Устройство: один `TJSEngine` на форму; `print` — native-callback,
  пишущий в Output. `OnDebugPause` синхронный, поэтому пример прокручивает
  `Application.ProcessMessages`, пока пользователь не выберет команду; Stop
  вызывает `RequestCancel` + `DebugContinue`. Это упрощённый однопоточный
  host; production-вариант должен выносить выполнение в worker.
- Сборка: Linux — `lazbuild --build-mode=Linux ui/CorvusJSui.lpi`;
  Windows x86_64 — `lazbuild --build-mode=Win32 ui/CorvusJSui.lpi`
  (проверено, PE32+ GUI). Инструкция — `ui/README.md`.
- Ограничения: нет gutter-марок, DAP/remote debugger, фонового выполнения,
  истории запусков/недавних файлов и полноценного проекта; сохраняются только
  breakpoint-ы по файлам и история watch-выражений; `Debug` всегда стартует с
  паузой на входе.

### 15.83. Host-обёртка потока `TJSEngineRunner`

- Решение (2026-12-22, зафиксировано до кода): не добавлять фоновый поток
  внутрь `TJSEngine`. Публичный движок остаётся одним синхронным классом без
  собственных потоков; для GUI-хостов введена отдельная host-обёртка по
  образцу `TJSWorker`/`TJSWorkerManager` (`src/jsworker.pas`). Обёртка не
  второй движок, а адаптер владения потоком; простой запуск в основном потоке
  сохраняется без изменений.
- Реализация (`src/jsenginerunner.pas`, 2026-12-22): приватный `TJSEngine`
  живёт на `TJSWorker`-подобном `TJSRunnerThread`; inbox команд
  (`TJSRunnerCommand`, `TJSRunnerDebugCommand`), outbox событий
  (`TJSRunnerEvent`), `TCriticalSection` + `TEvent`. Idle-цикл вызывает
  `ProcessDeferred` в потоке движка и будит deferred-очередь по ближайшему
  сроку; `Shutdown` выставляет `Cancel`, будит паузу/debug-команды и ждёт
  завершения потока.
- Граница значений: **`TJSValue` не пересекает границу потока**. Результат
  `TJSRunnerResultKind = (rrText, rrClone, rrBoth)`: `rrText` заполняет
  `Text` (`ToString`) и `Json` (`StringifyJSON`); `rrClone` — нейтральный
  граф `TJSStructuredClone` (`src/jsworker.pas`), владение передаётся
  событию, получатель вызывает `TakeClone`/`Instantiate(AHeap)` не более
  одного раза; `rrBoth` выдаёт обе формы. То же для `PostDebugEvaluate` и
  значения `EJSThrow`. `Text` для namespace-объекта при сбое `ToString`
  заменяется на JSON/`<unprintable>`; успешный результат не становится
  ошибкой из-за текстовой формы.
- Уведомления: `Poll(AMaxEvents)` забирает события из outbox на потоке
  владельца и синхронно вызывает `OnEvent`/`OnOutput`; при назначенном
  `OnEvent` новые события дополнительно ставятся в `TThread.Queue` (в
  главный поток или в `AOwnerThread` из `Start(AOwnerThread)`). Outbox один:
  каждое событие доставляется ровно один раз либо через `Poll`, либо через
  очередь. `OnOutput` получает текст `print`; если он не назначен, output
  приходит в `OnEvent`. `OnModuleResolve`/`OnModuleLoad`/
  `OnModuleImportMeta` вызываются в потоке движка.
- Команды: `Start(AOwnerThread = nil)`, `Shutdown`, `PostEvaluate`,
  `PostExecuteFile`, `PostEvaluateModule`, `PostDebugEvaluate`,
  `PostDebugCommand`, `Cancel`, `Pause`, `Poll`. `Post*` допустимы только в
  состояниях `jrsStarting`/`jrsRunning`; `DebugEnabled` задаётся до `Start`.
  Лимиты `StepLimit`/`TimeLimitMs`/`MemoryLimit`/`RegExpStackLimit`/
  `RegExpStepLimit`/`GCThreshold`/`AutoGC` применяются при создании движка
  (до `Start`). `Cancel` потокобезопасно выставляет atomic-флаг; VM бросает
  `EJSBudgetExceeded`, после команды обёртка сбрасывает флаг.
- Схема паузы: `Pause` требует `DebugEnabled=True`, выставляет atomic-флаг
  `jsdebug` → VM на safe point вызывает `OnDebugPause` → обёртка публикует
  `jrekPause` со snapshot позиции/кадров/локальных (`TJSRunnerFrame`/
  `TJSRunnerVariable`, без `TJSValue`) и ждёт `PostDebugCommand` на
  `TEvent` → `Continue`/шаги/`RunToLine`/breakpoint-ы/`DebugEvaluate`/
  `SetVariable` разблокируют поток движка. `PostDebugEvaluate` возвращает
  `jrekDebugResult`.
- Ошибки: `jrekError` содержит `ErrorKind` (`Throw`, `SyntaxError`,
  `CompileError`, `BudgetExceeded`, `Cancelled`, `MemoryLimit`, `CloneError`,
  `DeferredError`, `ThreadError`, `Exception`), `Text`, `ErrorLine`,
  `ErrorColumn`; при `rrClone`/`rrBoth` у `EJSThrow` также заполняется
  `Clone`. Ошибки deferred-цикла публикуются событием `jrekError` и не
  роняют поток.
- Модули: `PostEvaluateModule(ASource, ASpecifier, ...)` вызывает
  `EvaluateModule`, навешивает `then`-callbacks на Promise модуля и крутит
  `ProcessDeferred` до settle (включая top-level await); namespace-результат
  передаётся в `rrText`/`rrClone`/`rrBoth`.
- Ограничения: без синхронного `Evaluate` на обёртке (блокирует вызывающий
  поток), без передачи `TJSValue` наружу, без DAP/source maps, без
  совмещения с `TJSWorker`; остановка только на safe points VM, не внутри
  долгих нативных вызовов без реентера в VM.
- Тесты: `tests/threaded_runner_test.lpr` — `Poll` и `OnEvent`, все три
  `TJSRunnerResultKind` (включая clone с циклами/ArrayBuffer и материализацию
  во втором engine), `OnOutput`, отмена `while(true)`, пауза+step+breakpoint,
  таймеры/`ProcessDeferred`, `EJSThrow`/`EJSBudgetExceeded`, модули/top-level
  await, `PostExecuteFile`, `Shutdown`, изоляция двух runner-ов и отсутствие
  дублей при одновременных `Poll`+`OnEvent`. Публичное описание API и пример —
  `docs/USER_API_MANUAL.md` §8.5.

### 15.84. Host tooling: console, profiler, source maps, heap snapshot (W6)

- `jstooling.pas`: per-engine глобальный `console` (`log/info/warn/error/
  debug`), методы пересылают аргументы в глобальный `print` экземпляра
  (включая host-override) и всегда возвращают `undefined`; без `print` —
  тот же UTF-8 формат (аргументы через пробел + перевод строки). Глобального
  состояния нет.
- `jsengine.pas`: runtime-профилировщик (`StartProfiler`/`StopProfiler`/
  `ResetProfiler`, `ProfilerInstructionCount`, `ProfilerOpcodeCount`/`Name`,
  `ProfilerPairCount`, `ProfilerSetOpProfileDumpEnabled`, `ProfilerSamples`,
  `ProfilerSampleInterval`, `TJSProfileEvent`, `ProfilerSnapshotJSON`);
  `HeapSnapshotJSON` (`corvusjs-heap-snapshot-v1`, агрегатные счётчики без
  указателей, GC не запускает). Compile-time `-dJS_OP_PROFILE` остаётся
  отдельным механизмом; CLI-профилировщик `bench/profile_runner.lpr`.
- `jssourcemap.pas`: per-engine реестр Source Map v3 (обычные и indexed
  `sections`, `names`, `sourcesContent`, `sourceRoot`), 1-based координаты,
  mapped-геттеры отладчика/ошибок (`DebugMapped*`, `LastErrorMapped*`),
  `MapSourceLocation`/`MapSourceLocationEx`, `MapStackString`; внешние
  `url`-секции отклоняются `EArgumentException`, `Error.stack` движок не
  синтезирует.
- Тесты: `tooling_w6_test`, `profiler_test`, `tooling_console`.

## 16. CLI

```
JScript file.js
JScript -e "code"
JScript --debug file.js # line-oriented CLI debugger
JScript --module file.js # module goal (-m); .mjs также включает module mode
JScript                 # REPL, если stdin интерактивный или подан pipe
JScript -h | --help
```

- Исходник читается как UTF-8 и преобразуется в `UnicodeString`.
- Глобальный `print(...)` — host-расширение, вывод UTF-8 с переводом строки.
- Коды выхода: 0 — успех; 1 — JS-исключение, ошибка компиляции или IO;
  2 — ошибка использования (неизвестный режим/нет кода для `-e`).
- Синтаксические ошибки печатаются с именем файла, строкой и колонкой; ошибки
  выполнения выводят значение/сообщение исключения.
- Дополнительные аргументы после имени файла не используются.
- Module mode (`--module`/`-m` или расширение `.mjs`) ставит локальный
  file-loader: разрешает относительные/абсолютные specifier-ы, `file://` URL и
  bare-пакеты (`node_modules`, `package.json` `main`/`module`/`index.js`,
  scoped/subpath) от referrer-а, поддерживает JSON-модули/import attributes и
  крутит deferred/microtask очередь до settle completion Promise (TLA).
  Rejection модуля печатается в stderr и даёт ненулевой exit code.

### CLI debugger

- `JScript --debug file.js` (`-d`) включает `DebugEnabled`, паузу на входе и
  `DebugBreakOnException`.
- В паузе читаются команды stdin: `b line [cond]`, `d id`, `c/continue/run`,
  `s/step`, `n/next`, `o/out`, `r line`, `bt`, `info`, `frame n`,
  `l/locals [frame]`, `list [line]`, `p/log expr`, `watch expr`,
  `unwatch n`, `watches`, `q`.
- При остановке печатается reason и source:line:column; prompts `(dbg) ` только
  на TTY. `q`/EOF раскручивают выполнение через внутренний `EDebugQuit`.

### REPL

- Без аргументов запускается REPL с одним `TJSEngine` на сессию; глобальные
  `var`/функции сохраняются между введёнными фрагментами.
- В интерактивном режиме печатаются prompts `js> ` и `...> `; при поданном
  pipe prompts не печатаются, поэтому вывод детерминирован.
- Завершённое выражение печатает completion value, если это не `undefined`.
- Незавершённый ввод (открытые скобки, незакрытые строка/комментарий/regexp)
  продолжается на следующей строке. Признак незавершённости определяется
  пробным парсингом накопленного буфера и позицией `EJSSyntaxError` в конце
  источника.
- Ошибки не завершают REPL; они печатаются и сессия продолжается.
- Команды: `.help`, `.exit`, `.quit`, `.clear` (сбросить контекст, создав новый
  движок). Пустая строка игнорируется.
- EOF исполняет оставшийся буфер (если он есть) и завершает сессию с кодом 0.

## 17. Лексер, парсер, компилятор

- Лексер: UnicodeString, позиция, строка/колонка; токены — классы.
- Контекстные regex-литералы: парсер при необходимости вызывает `RescanRegExp`
  в позиции выражения, чтобы `/` трактовался как деление или начало шаблона.
- ASI: правила вставки `;` на основе переводов строк, `}`, EOF и ограничений грамматики.
- Парсер: рекурсивный спуск с приоритетами; AST — классы, списки — `TJSNodeList`.
- Компилятор `jscompiler.pas` обходит AST и генерирует `TJSFunctionProto`:
  пролог hoisting, тела функций, переходы и инлайн-`finally`.
- AST освобождается после компиляции; байт-код и прототипы живут в арене движка.

## 18. Тестирование

- `tests/cases/*.js` + `*.expected`; `tests/run_tests.sh` собирает CLI, сравнивает
  stdout/stderr с эталонами, запускает `thread_test`, `gc_test`, `host_test`,
  `deferred_test`, `debug_test`, `budget_test`, `events_test`, `protect_test`,
  `fs_test`, `modules_test`. ES5.1 Test262 запускается отдельно через
  `tests/test262/run_es5.py` (полный прогон: 8087/8087 файлов,
  15269/15269 запусков, timeout 40с).
- Покрыто: литералы/операторы, функции и замыкания, циклы, объекты/массивы,
  `for-in`, `with`, `switch`, `try/catch/finally`, get/set, дескрипторы,
  freeze/seal, `eval`/`Function`, RegExp и строковые regex-методы, Date (UTC),
  JSON, прототипы/`instanceof`, computed `++/--`, многопоточная изоляция.
- Dev-утилиты: `tests/lexer_dump.lpr`, `tests/parser_test.lpr`,
  `tests/compile_test.lpr` (собираются вручную через `fpc`, не входят в
  автоматический прогон).
- Date: `tests/cases/dates2.js` покрывает UTC-сеттеры, `getYear` и наличие
  locale-методов; `dates3.js` — overflow-нормализацию, `dates4.js` — ISO
  offsets/дроби.
- GC-тесты: порог и авто-сборка, `Protect/Unprotect`, выживание замыканий,
  освобождение прототипов, bound-функции, отложенная сборка в callback и при
  исключении, weak target/cleanup/unregister для `WeakRef`/
  `FinalizationRegistry`; отдельно `gc_test` прогоняется при сборке с
  `-dDEBUG_GC`.
- `tests/host_test.lpr` (M12): свойства/методы Pascal-объекта, извлечённые
  методы, GC, `DetachObject`, RTTI published-свойств.
- `tests/lazy_property_test.lpr`: `OnResolveUnknownProperty`, материализация
  свойств, owner/host-параметры, кэш wrapper-ов, `DetachHostObject`,
  реентрантность, исключения и root-fallback с owner=nil.
- `tests/indexed_property_test.lpr`: `BindIndexedProperty`, `Page[12]`,
  ошибка без индекса, все типы индексов, getter/setter, составные операции
  и `++/--`, обычные объекты fallback, detach индексированного владельца.
- `tests/deferred_test.lpr` (M13/M13.4/M17): очередь вызовов, timers,
  отмена, ошибки, виртуальное время, GC-корни, глобальные
  `setTimeout/setInterval/clear*`, cross-thread `PostCall`/`PostMessage`.
- `arguments.js`: mapped/strict `arguments`, delete/length/callee.
- `es5_extras.js`: `Object.create` со вторым аргументом,
  `defineProperties`, locale-методы.
- `es2019_2021_syntax.js`: `??`, `||=`/`&&=`/`??=`, numeric separators,
  optional catch binding, негативные формы через `eval`.
- `optional_chaining.js`: member/computed/call/delete, private/super,
  короткое замыкание, скобки и запрещённые цели присваивания.
- `hashbang.js`: `#!` в первой строке источника.
- `regexp_unicode.js`: `u`/`v`, property escapes, duplicate named groups,
  inline modifiers и Symbol dispatch.
- `regexp_unicode_edges.js`: `u`+`v` rejection, invalid `\p{...}`/`\k`,
  named backreferences, `$<name>`, indices на optional group и no-match.
- `es2020_replace_matchall_edges.js`: replaceAll callback/`$&`/`$1`/`$<name>`,
  matchAll iterator/index/input/groups/indices/lastIndex.
- `es2024_promise_error_math_edges.js`: Promise.allSettled/any на пустом,
  Error.cause `undefined`, AggregateError iterable, f16round/sumPrecise specials.
- `es2025_iterator_set_edges.js`: Iterator forEach/some/every/find/take/drop,
  Set-like receiver, NaN/-0 и incompatible receiver.
- Generated Test262 `property-escapes`/`unicodeSets` не входят в курируемый
  runner: часть тестов строит строки почти на весь Unicode и проверяет
  миллионы code points; простые кванторы итеративны, сложные grouped
  паттерны защищены RangeError (см. §22/§24).
- `es2019_2026_library.js`: `globalThis`, Array/Object/String/RegExp/Error/
  Math/Promise/Set/JSON, `matchAll` и Iterator helpers ES2019–ES2026.
- `tests/modules_test.lpr`: modules, live bindings, namespace, кэш и
  top-level await (resolved/rejected/gated/cycle/GC).
- `tests/repl_input.txt` + `repl.expected`: pipe-сессия REPL с многострочной
  функцией, completion value, ошибкой и `.exit`.
- `tests/debug_cli_input.txt` + `debug_cli.expected`: pipe-сессия CLI-отладчика
  с breakpoint/`p`/clear/continue (M28).
- `tests/fs_test.lpr` (M16/M23): opt-in `fs.*`, sandbox/absolute/symlink,
  read-only права, UTF-8, Disable/re-enable, извлечённые методы и async
  callback-формы через `ProcessDeferred`.
- `tests/budget_test.lpr`: `StepLimit`/`TimeLimitMs`/`EvalBudget`,
  `RequestCancel`, бюджеты deferred/eval/debug.
- `tests/events_test.lpr`: `RegisterEventHandler`/`EmitEvent`, подписчики,
  ошибки и бюджет emit.
- `tests/protect_test.lpr`: `DebugValueLifetime`, карантин и
  `EJSValueLifetimeError`.
- `tests/bench_bindings.lpr`: dev-замер binding lookup и структур
  (`NameId`/sorted-index/hash); не входит в `run_tests.sh`.
- `iterators_es6.js`, `template_es6.js`: `Symbol`/iterator protocol/`for-of`,
  template literals/tagged templates/`strings.raw`.
- `functions.js`: дополнительно duplicate parameters.
- `define_property.js`: атрибуты, non-configurable, data/accessor,
  невалидные дескрипторы и nonextensible (M18).
- `numbers2.js`: дробные radix 2/8/16, binary-дробь, subnormal round-trip
  (M19).
- `regex2.js`: отрицательные class escapes, octal/`\B` в классе и `{2,1}` (M20).
- `regex3.js`: multi-digit backrefs и legacy octal fallback (M21).
- `exotic.js`: `Array.length` и mapped `arguments` в descriptor-пути (M22).
- `unicode.js`: Unicode upper/lower, locale-формы, regex `/i` (M24).
- `array_length.js`: полный ArraySetLength с non-configurable хвостом (M25).
- `whitespace.js`: ES5 WhiteSpace в trim/regex и class ignoreCase (M26).
- `special_case.js`: ß/ligatures/ŉ/ǰ и final sigma (M27).
- `regex4.js`: полный backtracking alternation/quantifier/captures (M29).
- `eval2.js`: direct/indirect eval через `opCallEval` (M30).
- `array_generic.js`: array-like/arguments/holes и generic Array methods (M31).
- `let_const.js`, `let_loop.js`, `classes.js`, `classes2.js`, `arrows.js`,
  `new_target.js`, `super_computed.js`, `super_set.js`, `class_computed.js`,
  `class_fields.js`, `class_fields_computed.js`, `class_static_block.js`,
  `class_private.js`, `eval3.js`, `locale_number.js`: ES6 lexical bindings,
  per-iteration let, classes/extends/super, arrows, `new.target`, computed super
  и strict eval (M32–M39).
- `tests/debug_test.lpr` (M14/M57): line/function/conditional/temporary/ignore
  breakpoints, stepping/class/finally, call/return/throw/uncaught, stack,
  locals/this, private get/set, debug eval,
  exception pause и запрет `Evaluate`/GC во время паузы.
- Регрессионные тесты добавляются на каждый исправленный дефект.

## 20. Риски

- Точность `Number::toString` и разбора чисел, implementation-defined radix ≠ 10.
- Таймзоны, ISO-форматы и локали в `Date`.
- Полнота и производительность RegExp, шаблоны замены, тяжёлые backtracking- и
  generated property-тесты.
- Углы strict mode, ASI, hoisting и `arguments`.
- STW-паузы GC и отсутствие поколений/инкрементальности (accepted debt).
- Контракт `Protect`: забытый `Unprotect` удерживает значение до `Destroy`.
- Pascal-объекты: FPC не даёт method-RTTI — методы только вручную;
  published-свойства ограничены простыми типами. Риск висячих Pascal-указателей
  при нарушении контракта владения; извлечённые методы должны удерживать wrapper.
- Deferred/timers: бесконечная самоперепостановка callback-ов и ошибки в
  таймерах; кросс-поточная постановка и GC-корни реализованы, но остальные
  методы должны вызываться только из потока-владельца.
- Отладчик: точность source/line и step-семантики, реентерабельность debug
  callback, безопасность изменения переменных и производительность debug hooks;
  нативные исключения вне VM не перехватываются; remote/UI — отдельный слой.
- REPL: незавершённость ввода определяется эвристикой по позиции
  `EJSSyntaxError` в конце буфера; редкие ошибки у EOF могут потребовать
  дополнительную строку или `.clear`.
- FS: sandbox/symlink-проверка реализована для Unix; на Windows symlink-выход
  runtime не проверялся. Async-формы откладывают только callback — сам I/O
  синхронный, параллельный backend остаётся задачей host-а. Остаются различия
  файловых систем (регистр, права, атомарность rename).
- Производительность линейных/хэш-структур на TList.
- Сложность `DefineOwnProperty` и дескрипторов.
- Корректность байт-кода: патчинг переходов, инлайн-`finally`, обработчики исключений.
- Производительность property lookup/global/with, интерпретации байт-кода и call overhead.

## 22. Текущее состояние реализации (обновлено 2026-12-28)

Сборка: Linux x86_64 — `./compile.sh` → `./JScript`; Windows x86_64 —
`lazbuild --build-mode=Windows_x64 JScript.lpi` → `JScript_win64.exe`
(PE32+). UI-пример: `--build-mode=Linux`/`Win32` → `ui/CorvusJSui`/
`ui/CorvusJSui.exe`.

База — ECMA-262 5.1; ES2015–ES2026 реализованы в объёме, описанном в §15 и
README. Текущие проверки:

- `tests/run_tests.sh` — JS-регрессии, CLI/REPL/отладчик, host/deferred/
  workers/GC/fs/modules/budget/memory/threaded runner и differential-фаззинг.
- ES5.1 Test262: 8087/8087 файлов, 15269/15269 запусков
  (`tests/test262/report-es5.json`).
- Курируемый ES2015–ES2026 supported-subset: 7321/7321 файлов,
  14448/14448 запусков (`tests/test262/report-es2015.json`).
- Полный Test262 с `$262`-обвязкой (`--include-all`, FPC 3.2.2): актуальный
  прогон после `TJSRealm` и точечных исправлений 2026-12-31/2027-01-01
  (артефакты `tmp/repro/full_after_fixes.*`) — **87 236 passed / 16 734 failed /
  103 970 run (83.90%)**, timeout 0, crash 0, parse-error 553, исключено
  295 fixture; ES5-бакет — **100.0% (15246/15246)**. Предыдущий baseline после
  `TJSRealm` (`tmp/repro/full_after_realm.*`, 2026-12-31) — 87 213 / 16 757 /
  103 970 (83.88%). Исторический baseline до `TJSRealm` — rep54 (86 165 /
  17 587 / 103 752 = 83.049%, `bugs/rep54.txt`). Это измерение всего набора
  тестов, включая out-of-scope, а не заявление о 100% ES2026; подробности и
  ограничения — §24.10 и §25.

Ограничения и принятый долг:

- RegExp: UCD 17.0, emoji string properties (`RGI_Emoji`/`Basic_Emoji`) не
  включены; ленивые квантификаторы внутри lookbehind ограничены; тяжёлые
  generated property-тесты Test262 вне курируемого среза. Backref-free/
  lookaround-free/non-Unicode паттерны обслуживает tagged Pike VM; остальные —
  explicit-stack backtracking VM с undo-log/мемоизацией и per-match лимитами;
  на NP-трудных backref-фрагментах возможен перехватываемый
  `RangeError: regular expression too complex`.
- Intl: шесть встроенных локалей + программные параметры/JSON/default locale;
  расширенный API — stub-совместимый на en-US-данных, `Segmenter` упрощён,
  `Locale.maximize/minimize` возвращают `self`; полный CLDR/IANA tz вне плана.
- GC — stop-the-world mark & sweep (ephemeron-fixpoint для WeakMap/WeakSet,
  symbol GC); generations/incremental и shape transitions — accepted debt.
- Number: дробные radix ≠ 10 implementation-defined и ограничены 32 разрядами;
  `Number.prototype.toLocaleString` зависит от системной locale.
- Date.parse: расширенные/сокращённые non-ES5 ISO-формы ограничены.
- Unicode case mapping: основные SpecialCasing, но не полный набор и не
  турецкие locale-правила.
- FS: sandbox/symlink-проверка реализована; Windows symlink runtime не
  проверялся; true parallel FS backend остаётся host backend; async-формы
  откладывают callback через `ProcessDeferred`.
- Host tooling: source maps не загружают внешние `url`-секции и не синтезируют
  `Error.stack`; DAP/remote и UI run history/open tabs не реализованы.
- Вне подмножества: браузерный `Worker`/`importScripts`, immutable
  `ArrayBuffer`, Stage D (`Temporal`, decorators, source phase imports),
  полный CLDR/Intl, полная cross-realm/async тестовая обвязка Test262.

## 23. Комментарии к функциям и ключевым точкам

- Нетривиальная функция/процедура документируется кратко: назначение, смысл
  параметров и результата, побочные эффекты, выбрасываемые исключения.
- Ключевые точки алгоритмов комментируются по существу: патчинг переходов,
  hoisting, `finally` и размотка завершений, разрешение имён и прототипов,
  дескрипторы свойств, обработка `EJSThrow`, backtracking RegExp, границы
  UTF-16/UTF-8, владение объектами в арене, GC-корни и safe points, `Protect`,
  refcount прототипов, изоляция потоков.
- Комментарий объясняет **почему** и **что именно происходит**, а не повторяет
  код построчно. Очевидные геттеры/сеттеры и однострочники не комментируются.
- При изменении поведения функции или алгоритма комментарий обновляется вместе
  с кодом (этап M10 и жизненный цикл задачи в `AGENTS.md`).

## 24. Handoff: состояние и следующий этап

### 24.1. Как продолжать

1. Прочитать `AGENTS.md`, §0, §22 и §24.10.
2. Для нового крупного этапа сначала обновить дизайн здесь.
3. Реализовывать в `src/`, добавлять `tests/cases/*.js + .expected`.
4. Перед завершением: `./compile.sh`, `./tests/run_tests.sh`, релевантные
   Test262-срезы, обновить `ARCHITECTURE.md`/`USER_API_MANUAL.md`/`AGENTS.md`.

### 24.10. Актуальный план и блокеры

Текущая база
(ES5.1, ES2015–ES2026 подмножество, этапы C, W4–W7, post-C performance и
in-scope исправления Test262) закрыта и не переоткрывается без регрессии.
Незаблокированный трек — post-C стабилизация и accepted debt; Stage D остаётся
внешне заблокированным.

**Статусная матрица:**

| Категория | Что относится | Правило |
|---|---|---|
| **Closed / текущая база** | реализованные возможности из §15 и зелёные срезы из §22 | не переоткрывать без регрессии |
| **Closed / текущая база (TJSRealm, 2026-12-31)** | multi-realm `TJSRealm`: отдельные global/intrinsics/env/Error-прототипы, realm-ссылки на функциях, `GetFunctionRealm`, cross-realm `instanceof`/прототипы/ошибки, `other.evalScript`, `$262.createRealm` (§25, `plan/TJSRealm.md`) | не переоткрывать без регрессии; targeted cross-realm 388/398 (остаток — ShadowRealm/Error.stack вне подмножества) |
| **Accepted debt (unblocked)** | RegExp emoji string properties/lookbehind lazy/generated property tests; Windows symlink runtime untested (win64 compile ok); true parallel FS backend; DAP/remote, UI run history/open tabs; source maps external `url` sections и Error.stack synthesis; Intl practical plural/CLDR limits (включая stub-ограничения новых классов §15.81); GC generations/incremental и shape transitions | можно планировать без внешних блокеров; каждый пункт должен иметь тест и явное описание в документации |
| **Out of scope / external** | Stage D (`Temporal`, decorators, source phase imports, immutable AB, browser `Worker`/`importScripts`, полная realm/async тестовая обвязка кроме запланированного `$262.createRealm`), полный CLDR/IANA tz, 100% ES2026 | не является блокером для accepted debt и не входит в текущий критический путь |

#### 24.10.2. Этап D — внешние блокеры

- `Temporal`, decorators, source phase imports — незафинализированные или
  выходящие за рамки подмножества спецификации.
- Браузерный `Worker` global/`importScripts` и immutable `ArrayBuffer` — вне
  подмножества; host worker runtime и transferable buffers реализованы.
- Полный CLDR/Intl — вне плана (решение 2026-12-22); используются встроенные
  локали, программные параметры/JSON и `IntlDefaultLocale`.
- `$262.createRealm` реализован через `TJSRealm` (§25); ShadowRealm остаётся
  вне подмножества.

#### 24.10.4. Post-C performance: текущее состояние

Внедрены: lazy Line/Col, пул аргументов, number fast paths, ленивые
`TJSFrame`, object flags, compare/jump fusion, `NameId`, monomorphic и
inherited inline caches с shape epoch, frame pool/trampoline, dense Array
fast paths, tombstones+MRU в property map, облегчённый `RegExpResult`,
property/call superinstructions, direct-stack call fast path. Основной
прикладной benchmark — `bench/orderbook_bench_es5.js`; детали и актуальные
числа — `docs/CROSS_ENGINE_BENCHMARKS.md` и `docs/PERFORMANCE_PROFILING.md`.
Остаточные направления — GC/allocator (поколения/инкрементальность),
shape transitions и backtracking RegExp.

#### 24.10.5. Оставшийся post-C план (accepted debt)

Незаблокированные пункты сгруппированы по контурам:

| Контур | Что остаётся | Условие |
|---|---|---|
| **RegExp** | emoji string properties (нужен UCD-пакет), lazy lookbehind, аудит тяжёлых generated property-тестов | отдельные тесты и явное описание ограничений |
| **Host/FS** | true parallel FS backend, проверка Windows symlink runtime, DAP/remote, UI run history/open tabs | host-адаптер/тесты; не блокирует ядро |
| **Tooling** | внешние `url`-секции source maps и синтез `Error.stack` | реестр source maps/ошибки; отдельные тесты |
| **Intl** | практические plural/collation/CLDR-лимиты и stub-ограничения новых классов | решение 2026-12-22: полный CLDR вне плана |
| **GC/perf** | поколения/инкрементальный GC, shape transitions | отдельная сессия по perf-профилю |

Порядок: RegExp/GC-perf — по мере необходимости для прикладных сценариев;
Host/FS и Tooling — параллельно, не смешивая изменения одного файла;
Intl — только в рамках принятого решения о шести локалях. Полные
`run_tests.sh`/Test262 — по явному запросу или при необходимости оценки риска
(`AGENTS.md`).

#### 24.10.7. Полный прогон Test262 с явной `$262`-обвязкой

**Назначение.** Курируемые `run_es5.py`/`run_es2015.py` остаются
регрессионными срезами; `tests/test262/run_full.py` обходит все
`test/**/*.js`, классифицирует исключения и публикует отчёт с артефактами.
Это измерение поддержки, а не заявление о 100% ES2026-конформансе.

**Явная `$262`-обвязка.** `tests/test262/harness/262.js` определяет
host-объект `$262` со свойствами `global`, `evalScript`,
`detachArrayBuffer` (через `ArrayBuffer.prototype.transfer`), `gc` (через
временный native-hook CLI) и `IsHTMLDDA` (через hidden-hook
`__corvus_test262_ishtmldda__`). `print` оборачивается для фиксации
`Test262:AsyncTestComplete`/`Test262:AsyncTestFailure`. Недоступные
возможности (`agent`, `AbstractModuleSource`) не подменяются заглушками:
тесты, требующие их, исключаются с явной причиной. `$262.createRealm`
реализован через `TJSRealm` (§25) и в исключения больше не попадает.

**CLI.** `JScript --test262-harness harness.js test.js` создаёт движок,
регистрирует временный native `gc` (`TJSEngine.CollectGarbage`), выполняет
обвязка отдельным script-goal (чтобы `"use strict";` теста не попадал в
обвязка), затем тест, и прокручивает per-engine deferred/таймеры до пустой
очереди или завершения async-теста. Обычный CLI-режим не меняется.

**Классификация исключений.** Причины фиксируются в JSON-отчёте `run_full.py`
(поля `exclusion_categories`, `exclusion_details`, `feature_not_implemented`,
`known_failure_by_feature`, `run_categories`, `failure_buckets`) и в
артефактах `--results-out` (JSONL), `--excluded-out` (CSV),
`--failures-out` (CSV), `--log-out` (LOG). Категории/причины: `fixture`;
`host-required` (`$262.agent`,
`$262.AbstractModuleSource`); `harness-limitation` (`flag:...`,
`flag:raw+async`); `feature-not-implemented` (`feature:...`,
`feature:Intl402/full-Intl`); `parse-error` (`decode:utf-8`). При
`--include-all` снимаются все не-fixture исключения. `$262.IsHTMLDDA`
реализован и входит в `SUPPORTED_FEATURES`. Поддерживаемые фичи задаются
явным списком в `run_full.py` по реализованному подмножеству; модульные/
Intl/Temporal/decorators/новые iterator- и RegExp-proposals и прочие
нереализованные фичи перечисляются в отчёте дословно. Module-goal тесты
(`flags: [module]`) выполняются через `JScript --test262-harness-module`:
тестовая обвязка исполняется как classic script в глобальном realm, затем тест — как
ES-модуль через локальный file-loader (`TCLIModuleLoader`); файл теста
остаётся на месте, чтобы относительные imports и `*_FIXTURE.js`/JSON
разрешались от его каталога. `run_full.py` поддерживает `--flag module` и
фичи `dynamic-import`, `import.meta`, `import-attributes`, `json-modules`,
`top-level-await`, `arbitrary-module-namespace-names`,
`export-star-as-namespace-from-module`; `import-defer`,
`import-text`/`import-bytes`, `source-phase-imports`, `ShadowRealm`
остаются `feature-not-implemented`, `$262.AbstractModuleSource` —
`host-required`; `nonextensible-applies-to-private` реализован и включён в
`SUPPORTED_FEATURES`.

**Исторический baseline до TJSRealm (rep54, 2026-12-28).** Полный прогон
`--include-all --jobs 16 --timeout 300` (Test262 commit
`e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2, 2026-12-28
12:22→12:31 UTC, 585.7 с): **86 165 passed / 17 587 failed / 103 752 run =
83.049%**, timeout 0, crash 0, parse-error 581, 294 fixture (0 non-fixture).
Артефакты: `tmp/repro/full_after_rep53.{json,jsonl,excluded.csv,failures.csv,log}`;
отчёт: `bugs/rep54.txt`. Числовые уточнения rep54: `$262.createRealm` —
275 файлов / 533 expected run в normal-mode исключении и 551 failed run с
createRealm в полном прогоне (394 с feature `cross-realm`); Temporal —
13 550 failed runs; `intl402` — 3 421 файл / 6 842 expected run в
normal-mode исключении.

**Текущее измерение (2027-01-01).** Полный прогон
`--include-all --jobs 8 --timeout 300` (Test262 dir без git-метаданных,
FPC 3.2.2) после `TJSRealm` и исправлений 2026-12-31/2027-01-01:
**87 236 passed / 16 734 failed / 103 970 run (83.90%)**, timeout 0, crash 0,
parse-error 553, 295 fixture; ES5-бакет — **100.0% (15246/15246)**; артефакты
`tmp/repro/full_after_fixes.*` (§25). Предыдущий baseline после `TJSRealm`
(2026-12-31, `tmp/repro/full_after_realm.*`): 87 213 / 16 757 / 103 970
(83.88%); исправления закрыли 23 запуска baseline без регрессий.

#### 24.10.8. Test262 remediation: итоги и извлечённые уроки (2026-12-24…26)

Исторический план remediation (2026-12-24) удалён; задачи `R-01…R-12`
закрыты либо поглощены baseline rep54. Сохранённые технические итоги:

- **GC/корни:** `TJSAsyncFromSyncState.TraceChildren` трассирует
  `AwaitPromise`; `TJSCollections`/`TJSIntlSupport`/`TJSTypedArrays.MarkRoots`
  подключены в `TJSEngine.MarkExtraRoots` (прототипы коллекций, Intl,
  SAB/TypedArray); регрессии `gc_test`, `sab_w5_test`.
- **Классы/парсер:** early error `ContainsArguments` в field initializer,
  static block и direct eval внутри них (`JSHasArguments`,
  `InClassFieldInitializer`); runtime-префиксы private-имён и
  `opPrivate*`-операции с brand-check; ранние ошибки escaped keywords,
  ASI class fields, private names/new.target/super/heritage. Регрессии:
  `class_field_arguments`, `class_evaluation_errors`,
  `class_parser_escapes`, `class_parser_asi_fields`, `class_remainder`.
- **Dynamic import:** script-код получает `ModuleSpecifier` для referrer;
  options разбираются синхронно (`undefined`/`null`/`with`/строковые
  значения); direct eval наследует referrer; async generator await-ит
  значение `yield import(...)`; errored-cycle использует `CycleRoot`.
  Регрессии: `dynamic_import_syntax`, `dynamic_import_options`,
  `modules_test`.
- **Iterator helpers:** `next` читается один раз; validation order и
  IteratorClose при ошибке; `GetIteratorFlattenable`/`%WrapForValidIterator%`;
  `Error`-подклассы учитывают `newTarget.prototype`; accessors
  `Iterator.prototype.constructor`/`@@toStringTag`; `Object.prototype.toString`
  использует builtinTag по internal slots. Регрессии:
  `iterator_helpers_cached_next`, `iterator_helpers_close`,
  `iterator_prototype_accessors`, `iterator_from`, `error_subclass`.
- **Symbol/spread:** String-методы используют GetMethod для
  `@@match/search/replace/split/replaceAll/matchAll`; добавлены
  `Date.prototype[@@toPrimitive]` и identity/names встроенных iterator-функций.
  Spread использует iterator protocol для всех значений, кроме настоящего
  Array с неизменённым встроенным `@@iterator` (`ArrayIteratorFunction`);
  string spread идёт через String iterator, array-like fallback удалён.
  Регрессии: `symbol_getmethod`, `date_to_primitive`,
  `builtin_iterator_identity`, `spread_iterator_protocol`.
- **RegExp:** `@@match/@@replace/@@matchAll/@@split/@@search` реализованы
  generic-методами без delegation-хака `SymbolStringCallback`; Annex B
  `RegExp.prototype.compile` восстановлен; v/named/replace/`\P`+`i`-правки —
  §15.59. Регрессии: `regexp_symbol_*`, `regexp_compile`,
  `regexp_v_*`, `regexp_named_group_edges`, `regexp_replace_substitution`,
  `regexp_property_negated_fold`.
- **Процесс:** полный Test262 нельзя запускать параллельно с `compile.sh`
  (даёт ложные `harness-limitation`); curated ES2015–ES2026 прогонять с
  `--timeout 60` (3 известных медленных `TypedArray/copyWithin/*detached*`
  при 40 s); медленные property-escape/Date-DST тесты классифицированы как
  slow-heavy, а не зависания.

#### 24.10.9. Внешний аудит парсера/памяти и регрессии exttest (2026-12-31)

Закрыты замечания `bugs/bugrep.txt` и дополнительные скрытые дефекты,
найденные при аудите:

- **Парсер/early errors:** `FInAllowed` (+In) восстанавливается в call/new
  arguments, computed member (включая `?.[...]`) и template substitutions;
  lookahead `get`/`set` учитывает `=`; `for (using of ...)` трактуется как
  for-of с LHS `using`, кроме C-style `using of = ...` (включая for-await);
  expression-body стрелки увеличивает `FFunctionDepth` (module top-level
  await); async single-param валидирует BindingIdentifier и принимает
  strict-reserved имена в sloppy (включая escaped); `(async(x))`/`(async)(x)`/
  `async?.(x)` не считаются async arrow; `CheckAssignmentTarget` запрещает
  array/object patterns для compound/logical/update; destructuring требует
  initializer для var/let и C-style for-head; `delete` private member запрещён
  в парсере; `import {if}`/`{default}`/`{class}` без `as` отклоняются;
  import/export declarations участвуют в проверках конфликтов lexical/var;
  позиции case/default исправлены; добавлен `PARSER_MAX_DEPTH = 1000`.
- **Память:** `Parse` освобождает `TJSProgram`/временные списки при ошибке;
  `ParseArrowBody` владеет `AParams` и освобождает их до передачи, вызывающие
  больше не делают double free; устранены перезаписи списков, созданных
  конструкторами (Program/Body/Elements/Properties/Arguments, synthetic
  using-blocks); `TJSStringList` владеет `TJSStringEntry` (Clear/Destroy);
  `TJSFunctionProto.Destroy` освобождает `PrivateKinds`; `TJSProxyState` кеширует
  и трассирует descriptors [[GetOwnProperty]] и synthetic Array.length, не
  отдавая владение вызывающим.
- **Регрессии:** `exttest/cases/*.js`, `exttest/modules/*.mjs`,
  `exttest/parser_ext_test.lpr`, `exttest/parser_mem_test.lpr`,
  `exttest/engine_mem_test.lpr`; `exttest/run_exttests.sh` включён в
  `tests/run_tests.sh`.
- **Проверка (2026-12-31):** `./tests/run_tests.sh` зелёный (включая exttest и
  differential-фаззинг); ES5.1 curated — 8087/8087 файлов (15269/15269 запусков);
  курируемый ES2015–ES2026 на текущем checkout — 7321/7321 файлов
  (14448/14448 запусков) с `--timeout 120`; точечные Test262-файлы using/
  module/delete прошли. Полный Test262 не перезапускался; baseline rep54
  (2026-12-28) остаётся актуальным измерением полного набора.



#### 24.10.10. Точечные исправления Test262 (2026-12-31)

Закрыты следующие дефекты заявленного подмножества:

- **Legacy caller/arguments:** `Function.prototype.caller/arguments` —
  канонический per-realm `%ThrowTypeError%`; собственные accessor-свойства
  non-strict script-функций вычисляют `caller` через
  `TJSFrame.CallerFunction` (eval-кадры пропускаются, native boundary даёт
  `null`). Закрыты 3 ES5-запуска и staging caller-регрессии.
- **Unicode RegExp:** в `scripts/gen_unicode_regex.py` исправлены порядок
  вычисления `Cn`/GC-агрегатов и перекрытие `ScriptExtensions.txt` над
  `Scripts.txt`; таблицы `src/jsunicode.pas` перегенерированы из UCD 17.0.0.
  Закрыты `General_Category_-_Other`, `Script_Extensions_-_Common`,
  `Script_Extensions_-_Inherited`.
- **Private-элементы:** добавлены проверки `IsExtensible` для новых private
  полей/методов/аксессоров/brand; private-методы/аксессоры копируются
  собственными элементами экземпляра при добавлении brand (включая
  return-override). Закрыты `private-class-field-on-nonextensible-*` и
  `staging/sm/PrivateName/modify-non-extensible.js`.
- **TypedArray.prototype.slice:** для одинакового element kind выполняется
  побайтовое копирование с сохранением NaN/-0; перекрывающийся store копируется
  побайтно вперёд по спецификации. Закрыт `staging/sm/TypedArray/slice-bitwise-same.js`.

Проверка (2026-12-31): целевые файлы — 16/16 запусков; `./tests/run_tests.sh`
зелёный; ES5.1 curated — 8087/8087 файлов (15269/15269 запусков); ES2015–ES2026
curated — 7321/7321 файлов (14448/14448 запусков). Артефакты:
`tmp/repro/fix_batch_targeted.log`, `tmp/repro/fix_batch_es5.json`, `tmp/repro/fix_batch_es2015_2.json`,
`tmp/repro/fix_batch_local_tests3.log`. Эти исправления закрыли 14 запусков
baseline `full_after_realm` (87 213 / 16 757 / 103 970, 83.88%):
3 ES5 legacy caller/arguments + 11 UCD/private/TypedArray; ES5-бакет —
**100.0% (15246/15246)**. Полный прогон после всех исправлений
2026-12-31/2027-01-01 (`tmp/repro/full_after_fixes.*`, 2027-01-01) дал
**87 236 passed / 16 734 failed / 103 970 run (83.90%)** без регрессий.

#### 24.10.11. Исправления утечек, блокировок и семантики (2027-01-01)

- **jsregex:** `ParseClassVSet` освобождает `TRegClassSet` при любом
  `Error` (включая незакрытый класс и negated-строки), а
  `ParseAlternation`/`ParseSequence`/`ParseTerm`/`ParseUnionSet` освобождают
  частичное дерево при ошибке; `jslexer.NextToken`/`RescanRegExp` освобождают
  частично созданный `TToken` при лексической ошибке. В
  `exttest/parser_mem_test.lpr` и `exttest/engine_mem_test.lpr` добавлены
  невалидные v-регулярки `/[abc/v`, `/[^\q{ab}]/v` (и `new RegExp` для
  `[abc`/`[^\q{ab}]` в engine-тесте); оба проходят с 0 утечек.
- **jsproxy:** кеш дескрипторов `TJSProxyState.FDescriptorCache` ограничен
  256 записями; при добавлении новой записи сверх лимита кеш очищается
  (`Clear`), обновление существующей записи на месте сохранено.
- **jscollections:** `Map.groupBy` при ошибке закрывает итератор в
  `try..except`, не перекрывая исходное исключение ошибкой `return()`;
  `Set.prototype.difference` сначала снимает снимок `[[SetData]]` `this`
  (`resultSetData` по спецификации), поэтому мутация `this` из `other.has()`
  или `other.keys()` не меняет уже захваченный набор ключей.
- **jspromise:** `Promise.any([])` при abrupt-ошибке
  `AggregateError`/reject-capability отклоняет возвращаемый promise, а не
  выбрасывает синхронно (как `AllCallback`/`AllSettledCallback`).
- **jstypedarray:** добавлены `TJSArrayBuffer.GetByteLengthUnlocked`,
  `TJSDataView.GetByteLengthUnlocked`/`IsOutOfBoundsUnlocked`;
  `DataViewCallback` использует их под уже взятым `Buffer.LockShared`, убирая
  тройной вход в критическую секцию.

Регрессии: `tests/cases/semantics_fixes_regression.js` (снимок ключей
`difference` при мутации `this`, переопределённый `AggregateError` в
`Promise.any([])`, 1000 динамических дескрипторов Proxy, сохранение ошибки
`Map.groupBy`). Проверка: `./tests/run_tests.sh` (включая exttest с heaptrc) —
зелёный; полный Test262 перезапущен (2027-01-01, `tmp/repro/full_after_fixes.*`):
**87 236 passed / 16 734 failed / 103 970 run (83.90%)**, ES5-бакет 100.0%
(15246/15246), timeout 0, crash 0, parse-error 553, 295 fixture, регрессий нет.
При этом промежуточный прогон выявил 2 регрессии `staging/sm/Set/difference.js`
из-за живого обхода `difference`; исправлено возвратом к снимку `[[SetData]]`
по спецификации (`tmp/repro/fix_setdiff.json` — 2/2 passed).

#### 24.10.12. Утечки/исключения итераторов, Intl.NumberFormat и JSON (2027-01-01)

- **jsstdlib:** `AggregateErrorConstructor` закрывает итератор `errors` при
  аварийной итерации (`IteratorStepValue`/`Put`); `Object.groupBy` не
  перекрывает исходную ошибку callback-а ошибкой `return()` итератора.
- **jsintl:** `NumberFormat.formatToParts` выполняет `ToNumber` аргумента
  однократно (`FormatNumberDouble`), не повторяя `valueOf`/`Symbol.toPrimitive`;
  `minimumIntegerDigits` применяется также к scientific/engineering (мантисса
  до `E`) и significant-digits форматам; `unit`-суффикс выводится только при
  `style:'unit'` (в `format` и `resolvedOptions`), а `signDisplay:'exceptZero'`
  не добавляет `+` к `NaN`.
- **jsjson:** элементы массива replacer `BigInt` и `BigIntObject` больше не
  включаются в PropertyList; удалён неиспользуемый `TJsonParser.ReviveObject`.
- **jsmodules:** `TJSModuleRecord.ErrorValue` хранит JS-значение ошибки
  parse/load/link (трассируется в `MarkRoots`); повторный `EvaluateModule`
  (и dynamic import) errored-записи с `EvalPromise = nil` пробрасывает
  `EJSThrow` с сохранённым значением (`SyntaxError` для синтаксических/
  линковочных ошибок) вместо потери типа.

Регрессии: `tests/cases/semantics_fixes_regression.js` (закрытие итератора
`AggregateError`, однократный `valueOf` в `formatToParts`,
`minimumIntegerDigits` в scientific/significant, `NaN` при `exceptZero`,
игнорирование `BigInt`/`Object(1n)` в replacer, `percent+unit`) и
`tests/modules_test.lpr` (повторный `EvaluateModule` при parse- и link-ошибке
сохраняет `SyntaxError`). Проверка: `./tests/run_tests.sh` (включая exttest с
heaptrc) — зелёный; полный Test262 не перезапускался.

#### 24.10.13. Утечки async/generator/eval/using, Atomics.waitAsync и structured clone (2027-01-01)

- **jsvm:** `CreateClosureValue` освобождает `Fn` при исключении до
  `FHeap.Register(Fn)`; `CreateGenerator`/`CreateAsyncGenerator`/
  `CreateAsyncCall`/`CreateAsyncModuleEvaluation` освобождают `Frame` при
  сбое создания контекста/генератора до регистрации (после регистрации
  владение переходит heap-у/объекту). `EvalInEnvEx` держит `Proto.Release` в
  `try..finally` с момента компиляции, поэтому early errors
  `EvalDeclarationInstantiation`/`CanDeclareGlobalFunction` не утекают
  прототипом. `TJSAsyncGenerator.Create` назначает `Frame` после создания
  `Requests`, а `Destroy` терпит nil `Requests`.
- **jscompiler:** `CompileUsingTry` принимает владение `ABody` и освобождает
  все узлы/блоки в `finally` при ошибке на любой стадии; `CompileUsingDecl`
  освобождает `Rest`, если ошибка возникла до передачи владения. В
  `CompileForAwait` `TryStart` перенесён перед чтением `.value` результата
  `next()`, поэтому исключение из геттера `.value` запускает
  `AsyncIteratorClose`.
- **jsatomics:** `DoWaitAsync` готовит Promise/строки/waiter до входа в
  `Data.Lock`, а проверку `WaitResultOk` и постановку waiter в `Data.Waiters`
  выполняет в одной критической секции (устранён lost wakeup); при ошибках до
  регистрации waiter снимается и освобождается, `Timeout=0` возвращает
  `timed-out` без создания waiter-а.
- **jsworker:** `TJSStructuredClone.SerializeObject` отвергает
  out-of-bounds `DataView`/typed array (`DataCloneError`), сохраняет
  `AutoLength` DataView и передаёт его в `TJSDataView.Create` при
  `Instantiate`; повторная материализация графа сбрасывает кэш `Node.Value`
  и строит значения в целевом heap-е. `TJSStructuredClone.Create` больше не
  вызывает `Free` в `except` (FPC сам разрушает объект с упавшим
  конструктором — устранён double-free при `DataCloneError`).
- **Регрессии:** `tests/cases/semantics_fixes_regression.js` (TypeError
  `CanDeclareGlobalFunction` в `eval`, закрытие async-итератора при ошибке
  геттера `.value` в `for await`), `exttest/engine_mem_test.lpr` (heaptrc:
  eval-ошибка и structured clone с out-of-bounds/auto-length/повторной
  материализацией).

#### 24.10.14. Оптимизация RegExp: нормализованные диапазоны, кэш свойств, predecode (2027-01-01)

- **TRegRangeList (jsregex):** после `NormalizeRanges` список строго
  отсортирован и объединён (без пересечений/смежных диапазонов), хранит
  `FNormalized`, `FAsciiMaskLo`/`FAsciiMaskHi` (0..127) и `Contains`:
  ASCII — O(1) по маске, остальные — O(log N) бинарным поиском; `Add/Insert/
  Delete/Clear/AddRange` сбрасывают флаг, `NormalizeRanges` не сортирует
  повторно уже нормализованный список. `Intersect/Subtract/Complement`
  сохраняют флаг для нормализованных входов; `CharInClass` использует
  `Contains` вместо линейного перебора.
- **Case folding:** замыкание `CaseCloseRanges` уже идёт по сгруппированным
  парам Source→Target таблицы jsunicode (BMP и non-BMP) и проверяет
  представителей через `Contains`, без посимвольного сканирования
  0..$10FFFF; семантика `Canonicalize` для ASCII/non-Unicode и simple fold
  для u/v не менялась.
- **Кэш свойств:** `TRegRangeCache` — per-heap LRU (64 записи) в
  `TJSHeap.RegExpCache`; `TJSHeap.Destroy` освобождает его. Ключ — канонический
  SetId (алиасы `Property=Value` и `gc/sc/scx` сводятся к нему
  `JSUnicodeResolveProperty`), значение — нормализованный `TRegRangeList`.
  При попадании диапазоны копируются (`AssignNormalized`) или сливаются за
  O(N+M) (`MergeNormalized`) без повторного разбора таблиц и `Sort`;
  `ValidateRegExpLiteral` без heap строит временный список без кэша.
- **Predecode subject:** для `u`/`v` и длины строки >64 при повторных
  обращениях/откатах (>=64 чтений и >=8 backtracks) строится плоский
  `TMemoryStream` буфер LongWord code points по UTF-16 offset; линейные
  проходы и быстрые отказы не платят за копирование. `SubjectAt` читает
  code point/units из буфера, `SubjectBefore` сохраняет прежнюю семантику
  суррогатных пар.
- **Утечка TJSRegExpResult:** результат `RegExpExecArray` создаётся напрямую
  и теперь регистрируется в heap (`AHeap.Register(Arr)`), поэтому property map
  результата освобождается при Destroy/GC (ранее успешный `exec`/`test`
  давал 44 unfreed-блока на результат в heaptrc).
- **Проверки:** `./tests/run_tests.sh` зелёный (включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test` и fuzz_compare);
  heaptrc-прогон компиляции/матчинга ~190 классов `\p{...}` в 30 heap-ах —
  0 unfreed; targeted Test262 `property-escapes/generated` (Han, Letter,
  Latin) — 2/2 runs каждый. Микрозамеры: 1140 компиляций `\p{...}`/v-классов
  91→47 мс, локальные regexp-тесты 7.44→~6.8–7.1 с; генераторный тест
  Script_-_Han 14.2→13.3 с (большая часть времени — JS `buildString`, не
  движок). Полный Test262 не перезапускался.

#### 24.10.15. Оптимизация Date-смещения и строковых сканеров лексера (2027-01-01)

- **jsdate:** `LocalOffsetMs` для фиксированной эпохи 1970-01-01 кэшируется
  один раз на процесс через атомарный state (0/1/2, `InterlockedCompareExchange`/
  `InterlockedExchange`), поэтому `EncodeDateTime`/`LocalTimeToUniversal`/
  `DateTimeToUnix` больше не вызываются на каждый `getHours`/`toString`/
  `ComponentsToMs`. Введён `MsToCivilPartsOffset`, и `JSDateToString`/
  `doToTimeString` вычисляют смещение один раз на операцию. `DateConstructor`
  берёт `DefaultProto` напрямую из `FHeap.CurrentRealm.DatePrototype` (поиск в
  `FGlobal` только при `CurrentRealm = nil`).
- **jslexer:** `ScanString`, `ScanTemplate`, `ScanRegExp`, `ScanIdentifier`
  накапливают результат в локальном буфере `UnicodeString` (`LexBufEnsure`/
  `LexBufAppendChar`/`LexBufAppendSegment`/`LexBufFinish`): ёмкость растёт
  удвоением, непрерывные сегменты источника копируются одним `Move`, в конце
  длина обрезается `SetLength`. Семантика escape-последовательностей,
  line continuation, CR/CRLF/LF-нормализации шаблонов и U+2028/U+2029
  сохранена; глобального состояния и утечек нет.
- **Проверки:** `./tests/run_tests.sh` зелёный (включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test` и fuzz_compare);
  heaptrc-прогон `lexer_dump` на 1M-литералах — 0 unfreed. Микрозамер Date
  (1M `getFullYear`/`getHours`/`getTimezoneOffset`, 200k `toString`,
  1M `new Date`): 23.78→21.62 с; 1M строковый литерал 0.085→0.019 с,
  1M шаблон 0.147→0.028 с; лексирование 1M regexp через `lexer_dump` ~0.04 с
  (в JScript-замере доминирует компиляция regexp). Targeted Test262
  `Script_-_Han.js` (2 прогона, `--jobs 1`): 12.5→12.0 с (основное время —
  JS `buildString`/исполнение regexp, не лексер). Полный Test262 не
  перезапускался.

#### 24.10.16. Per-heap кэши малых целых и односимвольных ASCII-строк (2027-01-01)

- **jscore/TJSHeap:** добавлены `FSmallInts: array[-128..1024] of TJSValue`,
  `FEmptyString` и `FAsciiChars: array[0..127] of TJSValue` (примитивы
  представлены единым `TJSValue`, как и остальные Number/String). Кэши
  создаются в `TJSHeap.Create`, регистрируются как обычные значения heap-а,
  помечаются в `MarkFixedRoots` и потому никогда не попадают в `Sweep`;
  `Destroy` освобождает их ровно один раз через общий цикл по `FValues`.
  Глобального состояния нет — кэши изолированы внутри экземпляра heap-а.
- **NewNumber:** целые в диапазоне `[-128..1024]` возвращаются из
  `FSmallInts` без аллокации и без `NoteAllocation`; `-0.0` исключается по
  знаковому биту (`PInt64(@AValue)^ < 0` при `IntVal = 0`), поэтому
  `Object.is(-0, 0)` остаётся `false`, а `1 / (-0) === -Infinity`; NaN/Inf
  отсекаются по экспоненте до FPU-сравнений (на части платформ сравнение с
  NaN поднимает `EInvalidOp`).
- **NewString:** пустая строка и односимвольные строки с кодом `< 128`
  возвращаются из `FEmptyString`/`FAsciiChars` без аллокации.
- **Аудит мутаций:** прямая запись в `FNumberValue`/`FStringValue` есть
  только в `jscore.pas` и только для вновь созданных или взятых из
  free-list значений (`NewNumber`/`NewBigInt`/`NewString`/`NewSymbol` и
  сброс в `Sweep`); публичные свойства `NumberValue`/`StringValue` —
  read-only, внешние модули закэшированные объекты не мутируют.
- **Тесты и замеры:** добавлен `tests/cases/small_value_cache.js`
  (`-0`, диапазон кэша, ASCII-строки, цикл с аллокациями); `protect_test`
  проверяет lifetime непротектированного значения на числах вне кэша, так
  как элементы кэша намеренно бессмертны. `./tests/run_tests.sh` зелёный
  (включая heaptrc `parser_mem_test`/`realm_mem_test`/`engine_mem_test`);
  heaptrc-прогон `gc_bench` — 0 unfreed. Дата-микробенчмарк (1M
  `getFullYear`/`getHours`/`getTimezoneOffset`, 200k `toString`, 1M
  `new Date`): GC-сборки 1570→1350 (−14%), live values 11498→9121, время
  21.2→21.6 с (в пределах шума CPU, доминирует не аллокация примитивов);
  отдельный микробенчмарк 2M малых целых + 200k односимвольных строк:
  4.53→4.15 с (−8%), GC-сборки 711→431 (−39%). Полный Test262 не
  перезапускался.

#### 24.10.17. CLI-профилировщик и отчёт по узким местам (2027-01-01)

- **bench/profile_runner.lpr:** консольная утилита на базе
  `TJSEngine.StartProfiler`/`ProfilerSampleInterval`/`OnProfileSample` и
  счётчиков опкодов; выводит время, опкоды, Mops/s, GC, память, TOP-15
  опкодов, пар (`-dJS_OP_PROFILE`) и горячих функций/строк. Поддерживает
  `--harness` (Test262 combined harness), `--test262` (`$262`-хуки и
  async/deferred pump), `--quiet`, `--sample-interval`, `--top`. Сэмплы
  агрегируются в локальных `TList`-картах; heaptrc-прогон — 0 unfreed.
- **API:** добавлены `TJSVM.GetProfilePairCount`/`SetOpProfileDumpEnabled`
  и обёртки `TJSEngine.ProfilerPairCount`/
  `ProfilerSetOpProfileDumpEnabled` (без `-dJS_OP_PROFILE` возвращают 0/
  no-op); `ResetProfile` очищает и compile-time счётчики/пары.
- **Прогон и отчёт:** профилированы все 5 `bench/*.js` и 13 Test262-тестов
  (RegExp property-escapes, Date, Array/TypedArray/Map/Set,
  Promise/async/generators, Proxy/Reflect) при интервале сэмплирования
  1000. Результаты и анализ 5 главных узких мест (динамические имена/
  лексические окружения, property IC/вызовы, native Date/Proxy-property
  map, `set_completion`, GC/аллокации) — `docs/PROFILE_REPORT.md`.
  Артефакты — `tmp/profile/results/`. Полный Test262 не перезапускался.

#### 24.10.18. Completion tracking только в script/eval и O(1) ownKeys/строковые списки (2027-01-01)

- **jscompiler:** добавлены `FTrackCompletion`/`FStoreSlotPop`.
  `CompileProgram` включает `FTrackCompletion := not FIsModule` (script и
  eval — True, module — False); `CompileFunctionNode`,
  `CompileClassFieldInitializer`, `CompileStaticBlock`,
  `CompileStaticFieldInitializer` выключают его. При False
  `EmitCompletionUndefined`/`SaveCompletion`/`RestoreCompletion` ничего не
  эмитят, `nkExpressionStatement` использует `opPop` (или fused
  `opStoreSlotPop` для присваивания в локальный слот), а
  `opSetCompletion`/`opLoadCompletion`/`opStoreSlotCompletion` внутри тел
  функций не генерируются. Completion script/eval и `finally` сохранены.
- **jscore:** `TJSStringList` получил ленивый хеш-индекс (FNV-1a buckets при
  `Count >= 32`, rehash при load factor > 2), поэтому `HasName` и проверка
  дубликатов в `TJSProxyState.CollectOwnKeys` (jsproxy) стали O(1) вместо
  O(N^2). `TJSObject`/`TJSArray.CollectOwnKeys` собирают числовые индексы
  один раз и сортируют `TList.Sort` O(N log N) вместо повторного
  сканирования property map. `TJSPropertyMap` проверен: для больших
  объектов поиск/вставка идут через bucket-таблицу по NameId/хешу
  (load factor <= 2), не линейным списком.
- **Проверки:** `./tests/run_tests.sh` зелёный (включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test` и eval completion
  тесты); heaptrc-прогон профилировщика на `ownkeys-linear` — 0 unfreed.
  `ownkeys-linear`: 5052→515 мс, 0.148→1.457 Mops/s (проверка ownKeys
  4724→110 мс); app_bench: 9.77M→9.13M опкодов (−6.5%), 36.9→39.5 ticks/s
  (+7%); bench_sm: 56.59M→54.43M опкодов (−3.8%), number_branch
  1.612M→1.836M (+13.9%), own_prop +4.6%; bench.js (time-bounded
  микрозамеры) в пределах шума, property +2.4%/call +2.3%. Полный Test262
  не   перезапускался.

#### 24.10.19. Inline Cache имён и гибридные Frame Slots (2027-01-01)

- **Name IC (jsopcode/jscore/jsvm):** `TJSConstant.NameCache`
  (`TJSNameCacheEntry`) хранит слабые `StartEnv`/`TargetEnv`/`Binding`/
  `GlobalProp` и версии; `TJSEnv.EnvId` — монотонный per-heap счётчик
  (ABA-защита). Для `not HasDynamicScope` `opLoadName`/`opStoreName`/
  `opPreIncName`/`opPostIncName` (и dec/strict варианты) проверяют
  StartEnv pointer+EnvId+Version, TargetEnv EnvId+Version, для глобального
  собственного data-свойства — `ShapeVersion` и `Kind=jpkData`, после чего
  читают/пишут `B.Value`/`P.Value` за O(1); промах идёт через обычный
  `ResolveBindingEx` и заполняет кэш. Dynamic-scope функции кэш не используют.
- **Гибридные слоты (jscompiler/jsopcode/jsvm):** `FTrackCompletion`-независимо
  `CompileFunctionNode` собирает захваченные имена (`WalkAstIdentifiers`),
  lexical-декларации (`CollectLexicalSlotInfo`), исключает захваченные,
  конфликтующие/дублирующиеся lexical-имена, for-let с замыканиями и
  функции с with/direct eval (включая вложенные)/arguments/try; остальные
  параметры/var/let/const (включая for-счётчики) идут в `SlotNames` с
  флагами `JSSlotFlagLexical/JSSlotFlagConst`. `TJSFunctionProto.HasLocalEnv`
  заставляет VM создать локальный env для оставшихся имён; `SlotRead/Write`
  обеспечивают TDZ (`opResetSlot`/`opInitializeSlot`, nil-слот) и TypeError
  для const; `SlotIndex` учитывает активные binding-scope'ы, чтобы block
  lexical не утекали наружу. Pure-slot функции сохраняют быстрый путь.
- **Проверки и замеры:** `./tests/run_tests.sh` зелёный (включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test`); добавлен
  `tests/cases/hybrid_slots_ic.js` (TDZ/const/for-of/closure/nested eval/
  global IC invalidation). Профилировщик: `Script_-_Han.js` 4539→~2.6–2.9 с,
  18.94M→13.37M опкодов (−29%, `load_name` исчез из TOP-10, остались
  `load_slot`/`load_slot2`/`post_inc_slot`); `orderbook_bench.js`
  36.45→~22.1 с, 44.87M→32.17M опкодов (−28%, `load_name`/`renew_lex_scope`
  ушли из TOP-10); `bench/run_compare.py --runs 3 bench/bench.js`:
  bindings 338.6k ops/sec (исторический ориентир 282k, +20%),
  loop 1.089M, call 718k, property 563k, array 498k. Полный Test262 не
  перезапускался.

#### 24.10.20. Inherited Property IC и прямой шаг встроенных итераторов (2027-01-01)

- **Inherited property IC (jsopcode/jscore/jsvm):** `TJSPropCacheEntry`
  расширен `HolderObj`/`HolderVersion`/`HolderEpoch` и
  `ProtoObj`/`ProtoVersion`/`ProtoEpoch`. `TJSVM.GetCachedProperty` теперь
  кэширует обычные объекты и `TJSArray` (кроме `length` и канонических
  индексов; proxy/typed-array/arguments и `TJSRegExpResult` исключены),
  ищет data-свойство по prototype-цепочке не глубже двух уровней
  (`Instance -> Prototype -> Holder`), останавливается на accessor/proxy/
  exotic-звене и сохраняет держателя и версии промежуточного прототипа/
  держателя. На попадании проверяются адрес и `ShapeVersion`/`ShapeEpoch`
  получателя, промежуточного прототипа и держателя, после чего значение
  возвращается O(1) без поиска по property map. Для свежих экземпляров с тем
  же prototype (например, `new Date`/`new Order`) inherited-запись
  переиспользуется после проверки отсутствия собственного свойства;
  `AllowsPrototypePropertyCache` отключает это для module namespace и
  host-wrapper-ов. `opPutProp` при заполнении кэша сбрасывает holder-поля на
  собственное свойство.
- **Прямой шаг встроенных итераторов (jscore/jscollections/jsvm):**
  добавлен `TJSBuiltinIterator` (`CanonicalNext`, `IsCanonicalNext`,
  `TryStepDirect`) — общая база `TJSArrayIterator` (Array/String) и
  `TJSCollectionIterator` (Map/Set). `TJSRealm` хранит канонические
  next-функции Array/String/Map/Set-итераторов (GC-корни); каждый итератор
  запоминает свою `CanonicalNext`. `TJSArrayIterator.TryStepDirect` повторяет
  семантику `ArrayIteratorNext` (индекс до `Get(length)`, дыры, typed-array
  bounds, code points), `TJSCollectionIterator.TryStepDirect` — семантику
  `IteratorNext` (мутации по `EntryCount`/`Index`, для entries создаётся
  только 2-элементный массив). `TJSVM.IteratorStep` при совпадении
  `Rec.NextMethod` с `CanonicalNext` шагает напрямую, минуя `CallFunction`,
  список аргументов и временный `{value, done}`; переопределённый или
  собственный `next` уходит в обычный путь, `IteratorCloseValue`/`Rec.Done`
  сохранены.
- **Проверки:** `./tests/run_tests.sh` зелёный (включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test`); добавлен
  `tests/cases/ic_iterator_fastpath.js` (инвалидация inherited IC при
  переопределении/удалении/добавлении свойства, shadowing, смена prototype,
  два уровня цепочки, Array IC, свежие экземпляры, мутации Array/Map/Set в
  `for...of`, переопределение `%ArrayIteratorPrototype%.next`/
  `%MapIteratorPrototype%.next`/`%SetIteratorPrototype%.next` до и во время
  цикла, собственный `next`, `break`/`return` с `IteratorClose`).
- **Замеры (локальный baseline до этого этапа и после):**
  `bench/orderbook_bench.js` 21.31→11.38 с, 2346→4392 ticks/s (≈1.87×),
  профилировщик: 32 171 492 опкода без изменений, 1.495→2.747 Mops/s,
  GC 130→96; `bench/bench_sm.js` (прямой прогон) inherited_prop
  1.124M→1.140M, own_prop 0.628M→0.637M, method_call 0.792M→0.796M,
  slot_call 0.564M→0.572M, number_branch 2.204M→2.232M ops/s (в пределах
  шума/без регрессии); `Date/dst-offset-caching-1-of-8.js` 50.7 с
  (исторический baseline до предыдущих этапов) → 44.25 с, локально
  44.56→44.25 с (≈0.7%, доминируют нативные Date-вызовы и аллокации,
  77 665 209 опкодов, GC 1063 без изменений). Полный Test262 не
  перезапускался.

#### 24.10.21. Native fast-path вызовов и конструкторов (2027-01-01)

- **jscore:** добавлены `TJSFunction.CallNativeDirect` (прямой вызов
  `FNative` под `EnterNative`/`LeaveNative`, без переключения realm;
  `EJSThrow` с `Value=nil` получает Error текущего realm) и
  `HasDirectNativeCallback` (`FunctionKind=jfkNative` и `FNative<>nil`).
  `TJSFunction.Call` использует `CallNativeDirect` после переключения realm.
  Подклассы `TJSIntlBoundFunction`/`TJSHostFunction`/`TJSProxyFunction`
  переопределяют `Call` и имеют `FNative=nil`, поэтому в fast-path не
  попадают и идут обычным виртуальным путём.
- **jsvm opCall:** для `Argc=0..4`, без активного отладчика, при совпадении
  `Fn.GetFunctionRealm = FHeap.CurrentRealm`, без proxy/class-constructor
  нативная функция вызывается через `CallNativeDirect` с переиспользуемыми
  `FNativeArgs0..4`; слоты перезаписываются и обнуляются в `finally`, биты
  `FNativeArgsBusy` защищают от reentrancy при вложенном VM-вызове с той же
  арностью. `NativeConstructing` сбрасывается только если был `True` (с
  восстановлением `NativeNewTarget` в finally). `FNativeArgsN` трассируются
  GC как корни.
- **jsvm opConstruct:** для `Argc=0..4`, без отладчика, при
  `Fn.HasDirectNativeCallback and Fn.IsConstructor and Fn.DeferPrototypeLookup`
  (без proxy/arrow/method/class-constructor и при совпадении realm)
  конструктор вызывается напрямую с `NativeConstructing=True`,
  `NativeNewTarget=Fn` (save/restore в finally), без `AcquireArgsList` и
  `ConstructFunction`; primitive-результат превращается в `undefined`, как в
  `ConstructFunction`. `Date` и `Array` получили `DeferPrototypeLookup=True`
  (их конструкторы сами создают объект и читают `NewTarget.prototype`, ранее
  VM выделяла неиспользуемый receiver и читала prototype дважды); `Map`/`Set`/
  `Error`/`RegExp` и др. уже имели флаг.
- **Проверки:** `./tests/run_tests.sh` зелёный, включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test`; `exttest/realm_ext_test`
  проверяет cross-realm native method/constructor ошибки (slow-path, Error в
  realm целевой функции) и GC; `exttest/engine_mem_test` — нативные
  вызовы/исключения/reentrancy под heaptrc; `tests/cases/ic_iterator_fastpath.js`
  дополнен исключениями native-методов/конструкторов для арностей 0..4,
  reentrancy (`Array.map` callback → `Math.abs`/`Math.max`/`new Date`) и
  GC-нагрузкой после ошибок.
- **Замеры (локальный baseline до этого этапа и final):**
  `Date/dst-offset-caching-1-of-8.js` 44.33→27.01 с (−39.1%, ≈1.64×),
  77 665 209 опкодов без изменений, 1.752→2.876 Mops/s, GC 1063→825;
  микро `new Date(j).getTime()` 4.08→2.38 с (≈42%), `Math.sin`-цикл
  1178→990 мс (≈16%). `bench/bench_sm.js` median method_call 808k→800k
  ops/s (в пределах шума: метод `add` — script-функция), `app_bench.js`
  median 44.3→44.3 ticks/s (макробенчмарк шумный, доминируют не-native
  участки); `bench/bench.js` median call 848.6k→822.4k, array
  581.6k→565.2k (time-bounded микрозамеры без native-вызовов, разброс
  ±5–10%). Полный Test262 не перезапускался.

#### 24.10.22. Superinstructions opDupGetProp/opIncSlotPop/opDecSlotPop и fused slot-compare (2027-01-01)

- **jsopcode/jscompiler/jsvm opDupGetProp:** новый опкод (операнд — индекс
  ckName-константы) выполняет `Obj := Peek(0)` и
  `Push(GetCachedProperty(AProto, A, Obj))`, оставляя receiver как `this`.
  Компилятор эмитит его вместо `opDup; opGetProp` в `CompileCall`,
  `CompileTailCall`, `CompileTailTaggedTemplate` и `nkTaggedTemplate` при
  `FStrictExprDepth = 0` для не-private статического имени; private/computed/
  strict-expression оставлены на прежнем пути. `jsdisasm` печатает имя
  константы для нового опкода.
- **jsopcode/jscompiler/jsvm opIncSlotPop/opDecSlotPop:** ++/-- слота без
  результата на стеке. Семантика идентична `opPreIncSlot`/`opPreDecSlot`
  (number fast-path, `ToNumeric`, `BigIntAddSmall`, lexical TDZ/const через
  `SlotReadValue`/`SlotWriteValue`), но без `Push`. Компилятор использует их в
  `nkExpressionStatement` и `CompileFor(Update)` при `FTrackCompletion=False`
  для `nkUpdate` над identifier-слотом (`SlotIndex >= 0`), сохраняя
  `NoteArgumentsUse` для имени `arguments`.
- **jsvm fused opLoadSlot2:** `TryFusedSlotCompareJump` при выключенном
  отладчике и следующей паре `opLt/opLe/opGt/opGe/opStrictEq/opStrictNe` +
  `opJumpIfFalse` читает оба слота напрямую; если оба — не-NaN `jvkNumber`,
  вычисляет условие над `Double` без Push/Pop и переходит либо на
  `JumpTarget` (с `MaybeCollect` на обратном переходе), либо на
  `NextPC + 2 * JSOpSize`. Нечисла/NaN/отладчик/другие опкоды откатываются
  на обычный `opLoadSlot2`, сохраняя `CompareOrdered`/BigInt/ToPrimitive.
- **Проверки:** `./tests/run_tests.sh` зелёный, включая heaptrc
  `parser_mem_test`/`realm_mem_test`/`engine_mem_test`; добавлен
  `tests/cases/superinstructions_fused.js` (методы/прототипы/tail/tagged/private/
  strict-depth, числовой/BigInt/object valueOf/const/throwing ++/-- в
  expression statement и for-update, сравнения чисел/NaN/строк/BigInt/
  объектов/TDZ).
- **Замеры (`run_compare.py --runs 3`, median, baseline — копия без
  superinstructions):** `bench_sm`: inherited_prop 908k→1.096M (+20.7%),
  own_prop 533.9k→593.6k (+11.2%), method_call 748.0k→780.9k (+4.4%),
  slot_call 529.9k→549.8k (+3.8%), number_branch 2.024M→2.248M (+11.1%);
  `bench.js`: loop 1.180M→1.230M (+4.3%), call 753.7k→806.3k (+7.0%),
  bindings 342.7k→366.6k (+7.0%), property/array/regexp в пределах шума;
  `app_bench`: 41.1→40.8 ticks/s (шум); `orderbook_bench.js` прямой median
  12.24→12.07 с (4086→4143 ticks/s, +1.4%), профилировщик —
  32 171 492→29 632 615 опкодов (−7.9%), `dup_get_prop` 3.79%, GC 96 без
  изменений. `profile_runner_opprof`: `bench_sm` 52.16M→41.19M опкодов
  (−21.0%, `inc_slot_pop` 7.31%, пара `inc_slot_pop+jump` 9.64%), `bench.js`
  45.33M→39.28M (−13.4%), `app_bench` 8.87M→8.25M (−7.0%). Полный Test262
  не перезапускался.

## 25. Multi-realm TJSRealm (2026-12-31)

Реализована поддержка нескольких ECMAScript realm в одном `TJSEngine`/heap
(план и итог — `plan/TJSRealm.md`):

- `TJSRealm` (`src/jscore.pas`) владеет `Global`, `GlobalEnv` и полным набором
  realm-интринсиков (прототипы/конструкторы Object/Function/Array/String/
  Number/BigInt/Boolean/Symbol/RegExp/Date/Error-типов/коллекций/Promise/
  TypedArrays/Intl/Iterator/generator/async и др.). `TJSHeap` хранит
  `PrimaryRealm`, `CurrentRealm` и список realm; старые свойства
  `ObjectPrototype`/`FunctionPrototype`/... являются алиасами `CurrentRealm`.
  Well-known symbols и `Symbol.for` остаются общими на agent/heap.
- `TJSFunction` имеет `FRealm`; `TJSEnv` (global) и `TJSFrame` — realm;
  `GetFunctionRealm` проходит bound/proxy-цепочку и валидирует revoked proxy.
  `GetPrototypeFromConstructor` берёт fallback-прототип из realm `newTarget`
  (`FindEquivalentIntrinsic`), а не из realm вызывающего builtin.
- `TJSEngine` создаёт per-realm сервисы (`TJSRealmServices`: Builtins, Stdlib,
  Collections, TypedArrays, Atomics, Proxy, Promise, Json, Date, Intl, RegExp,
  Modules) — их `FGlobal`/прототипы/конструкторы принадлежат своему realm;
  `Intl`-локали синхронизируются между realm; Promise unhandled и Atomics
  async pump обходятся по всем realm. Хост-расширения (таймеры/console/fs)
  устанавливаются на primary realm; стандартные встроенные объекты создаются
  в каждом realm.
- Выполнение переключает `CurrentRealm` с восстановлением в `try/finally`:
  script/native-вызовы (кроме proxy/bound, чьи внутренние операции идут в
  текущем execution context), `ConstructFunction`, генераторы/async-контексты,
  eval, `Function`-конструкторы, модули. Direct eval распознаётся только для
  `%eval%` своего realm; косвенный eval и `Function` используют global env
  своего realm; ошибки создаются в realm выполняющегося кода/функции
  (`ErrorValueForRealm` для boundary-ошибок derived-конструкторов).
- Модули: `TJSModuleManager` per-realm; dynamic import/import.meta/TLA
  используют realm вызывающего кода; `EvaluateModuleInRealm` — явный realm.
- RegExp legacy-статики стали accessor-свойствами с per-realm состоянием и
  проверкой точного receiver; `ArraySpeciesCreate` учитывает cross-realm
  `%Array%`; Intl-конструкторы honor `newTarget` realm.
- Публичный API `TJSEngine`: `CreateRealm`, `RealmGlobal`, `EvaluateInRealm`,
  `EvaluateModuleInRealm`, `RegisterFunctionInRealm`, `SetRealmGlobalValue`,
  `NewIsHTMLDDAFunctionInRealm`; `Global`/`Evaluate`/`EvaluateModule`/
  `GetGlobal`/`SetGlobal` остаются primary realm. Документация —
  `docs/USER_API_MANUAL.md` §4a.
- Test262: `tests/test262/harness/262.js` реализует настоящий
  `$262.createRealm` (включая вложенный, `evalScript`, gc, IsHTMLDDA,
  detachArrayBuffer), `run_full.py` больше не исключает createRealm/cross-realm.
  Targeted `--feature cross-realm --include-all`: 388/398 runs; остаток —
  `ShadowRealm` (вне подмножества) и `Error.stack` accessor (accepted debt
  tooling). `exttest/realm_ext_test.lpr` и `exttest/realm_mem_test.lpr`
  (heaptrc) входят в `exttest/run_exttests.sh`. Полный Test262 после TJSRealm
  (2026-12-31, `--include-all --jobs 8 --timeout 300`, Test262 dir без
  git-метаданных, FPC 3.2.2): **87 213 passed / 16 757 failed / 103 970 run
  (83.88%)**, timeout 0, crash 0, parse-error 553, 295 fixture; артефакты
  `tmp/repro/full_after_realm.*`. На общих с rep54 103 722 запусках регрессий
  0, исправлено 870; 248 новых запусков — дрейф Test262 (40 failed: новые
  RegExp buffer-boundaries/Intl/Temporal вне подмножества). Точечные
  исправления 2026-12-31 (§24.10.10) закрывают 14 запусков этого baseline
  (включая все 3 ES5 legacy caller/arguments): ES5-бакет — **100.0%
  (15246/15246)**. Полный прогон после всех исправлений 2026-12-31/2027-01-01
  (`tmp/repro/full_after_fixes.*`, 2027-01-01): **87 236 passed / 16 734 failed /
  103 970 run (83.90%)**, timeout 0, crash 0, parse-error 553, 295 fixture;
  регрессий нет. rep54 остаётся историческим baseline до TJSRealm.
- Вне этой задачи: `ShadowRealm`, сборка/освобождение отдельных realm во время
  жизни движка (realm живут до `TJSEngine.Destroy` и являются GC-корнями).
