# CorvusJS — архитектура и план

## 0. Быстрый ориентир для нового чата

**Состояние:** рабочий движок ES5.1 плюс ES2015–ES2026-подмножество
(let/const, классы, стрелки, spread/destructuring, `Symbol`/iterator/`for-of`,
генераторы/`yield`/`yield*`, template literals, `Map`/`Set`/`WeakMap`/
`WeakSet`, `WeakRef`/`FinalizationRegistry` с post-GC cleanup-очередью,
host-driven worker runtime (`TJSWorker`), `SharedArrayBuffer`/`Atomics`,
`String.prototype.normalize`, практическое `Intl` + расширенный stub-совместимый
`Intl` (см. §15.81), `Promise`/`queueMicrotask`, `Reflect`, `**`, RegExp `y` и
ES2015–ES2017 statics), а также реализованные ES2019–ES2026
syntax/library-возможности (`?.`, `??`, логические присваивания, numeric
separators, optional catch binding, hashbang, `globalThis`,
Array/String/Object/Promise/Set/Error/Math/JSON-дополнения, Iterator helpers,
`String.matchAll`), top-level await в модулях (ASY-4), `BigInt` (BIN-4),
`ArrayBuffer`/`DataView`/typed arrays (BIN-1, включая base64/hex,
resizable/transferable buffers и integer-indexed descriptor internals),
Unicode RegExp (`s`, named groups, lookbehind, `d`, `u`, `v`, `\p{...}`),
`Proxy`/`Proxy.revocable` (full traps and invariant matrix), ES2025 Set
methods, Promise.try/withResolvers, explicit-resource-management (`using`/
`await using`, `DisposableStack`/`AsyncDisposableStack`), `Array.fromAsync`,
REPL/CLI-модули, console/source maps/heap snapshot, RegExp legacy-статики,
Annex B HTML-комментарии в Script goal и source retention для
`Function.prototype.toString`; сборка и тесты зелёные.
Test262: ES5.1 — 8087/8087 файлов (15269/15269 запусков), полный курируемый
ES2015–ES2026 supported-subset — 7306/7306 файлов (14419/14419 запусков).
Полный Test262 с `$262`-harness (`run_full.py --include-all`, Test262 commit
`e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2, 2026-12-28):
**86 165 passed / 17 587 failed / 103 752 run (83.049%)**, timeout 0, crash 0,
parse-error 581, исключено 294 fixture (0 non-fixture). Это измерение всего
корпуса, а не заявление о 100% ES2026; `$262.createRealm` — `manual_review`,
запланирован отдельной multi-realm сессией (по сканированию classify_exclusion
rep54 в обычном режиме 275 файлов / 533 expected run; в полном прогоне
551 failed run с createRealm в source/features); остаток
out-of-scope/accepted debt перечислен в §24.10 и §24.10.0.
Публичный API движка — `TJSEngine` (`src/jsengine.pas`), worker host-API —
`TJSWorker` (`src/jsworker.pas`). W3-0: Proxy/typed-array/Set/Promise-долги
закрыты; HOST-4 (`WeakRef`/`FinalizationRegistry`) и F12 (host worker runtime)
закрыты; **R-1a/R-1b закрыты по ALG-3** (§24.5, §24.10.1b): Pike VM с тегами
для backref-free паттернов + explicit-stack backtracking VM с undo-log/
мемоизацией для backrefs. Per-match `RangeError` остаётся только на
NP-трудных backref-фрагментах и fallback-случаях.

**Проверка:**
```
./compile.sh
./tests/run_tests.sh
```
`run_tests.sh` собирает CLI, прогоняет `tests/cases/*.js` против `.expected`,
pipe-сессии REPL/debug_cli, differential-фаззинг против Node и запускает
`thread_test`, `workers_test`, `gc_test`, `host_test`, `deferred_test`,
`unhandled_test`, `debug_test`, `threaded_runner_test`, `budget_test`,
`events_test`, `protect_test`, `fs_test`, `intl_file_test`,
`intl_programmatic_test`, `memory_test`, `modules_test`. Test262 запускается отдельно:
`python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000` и
`python3 tests/test262/run_es2015.py --jobs 8 --fail-samples 3000`
(курируемый ES2015–ES2026 supported-subset; отчёты — `tests/test262/report-es5.json`,
`report-es2015.json`). Полный Test262 — только milestone:
`python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262
--jobs 16 --timeout 300 --include-all` (артефакты — `tmp/repro/full_after_rep53.*`,
отчёт — `bugs/rep54.txt`). Релиз: `./scripts/package_release.sh`. Микробенчмарки:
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

Этапы C закрыты (C3a/C3b — host async, C4a/C4b — Intl, C0/R-1a/R-1b/C1/C2 —
RegExp и SAB); C4b реализовал embedded Intl-данные для
en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY; 2026-12-27 добавлен расширенный
stub-совместимый `Intl` API (`Locale`/`RelativeTimeFormat`/`ListFormat`/
`DisplayNames`/`Segmenter`/`DurationFormat`/`supportedValuesOf`/`selectRange`
и расширения NumberFormat/DateTimeFormat, данные en-US, набор локалей — шесть;
§15.81). Полный CLDR в план не входит.
Этап D (Temporal/decorators/source phase imports/browser
Worker/importScripts) — внешний блокер; `$262.createRealm` — отдельная
запланированная multi-realm сессия (§24.10, §24.10.7), не Stage D. Post-C closeout
2026-12-23 закрыл Waves 1–3 (function/parser, destructuring, RegExp),
W4–W7 (residual correctness, GC/weak+host, tooling/Intl, further perf);
`Array.fromAsync`, `DisposableStack`/`AsyncDisposableStack`, `console`,
source maps, heap snapshot, module CLI, binary FS, ephemeron WeakMap и
symbol GC реализованы. Остаточный
accepted debt — в §24.10. Следующий незаблокированный трек — дальнейшая
post-C стабилизация по канонической матрице; Stage D не является следующим.
Инструменты хоста
(вне ES-конформанса): `TJSEngineRunner` — запуск приватного `TJSEngine` в
отдельном потоке (§15.83, USER §8.5, реализован); DAP оценён как отдельный
адаптер и в ближайшем плане не реализуется.

**Порядок работы над задачей:** обновить решение/план в этом документе → реализовать
в `src/` → добавить/обновить тест в `tests/cases/` → `./compile.sh` и
`./tests/run_tests.sh` → обновить заголовки модулей, комментарии и чек-лист.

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
  FUTURE_ES_FEATURES.md          backlog крупных ES-возможностей (вне плана)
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
  poison accessor с `TypeError`.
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

#### Этапы M12

1. **M12.1.** Публичные callback-типы и value factory; документация §15.2.
2. **M12.2.** `jshost.pas`: wrapper, entries, `WrapObject`, `DetachObject`,
   `BindProperty`, `BindMethod`; GC-трассировка owner-а.
3. **M12.3.** `BindPublished`: published-свойства и конверсии простых типов;
   неподдерживаемые типы пропускаются с диагностикой/исключением.
4. **M12.4.** `tests/host_test.lpr` + интеграция в `tests/run_tests.sh`:
   свойства, read-only, методы, извлечённый метод, GC, `DetachObject`, `nil`,
   ошибки типов, RTTI, многопоточность.
5. **M12.5.** Обновить `docs/ARCHITECTURE.md`, `AGENTS.md`, заголовки и
   комментарии; проверить `./compile.sh`, `./tests/run_tests.sh`, `-dDEBUG_GC`.

#### Критерии готовности M12

- JS читает/пишет bound-свойства и вызывает bound-методы.
- Извлечённый метод продолжает работать после потери JS-ссылки на wrapper.
- `DetachObject` превращает последующие обращения в `TypeError`.
- Read-only свойства и запрет `delete` соблюдаются.
- Wrapper и Pascal-объект не освобождаются преждевременно; нет утечек записей.
- `BindPublished` работает для простых published-свойств; методы остаются
  ручными.
- Все тесты, включая `host_test`, `gc_test`, `thread_test`, зелёные.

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

#### Этапы M13

1. **M13.1 (готово).** Публичные типы/методы, `jsdefer.pas`, immediate
   `PostCall`/`PostMessage`, GC-корни, `ClearDeferred`, `ProcessDeferred` в
   idle-состоянии.
2. **M13.2 (готово, JS-обёртки добавлены в M17).** `SetTimeout`/`SetInterval`,
   `NextDeferredDueMs`, виртуальное время, перестановка интервалов.
3. **M13.3 (готово).** Политика ошибок, лимиты `AMaxCalls`, защита от
   бесконечной самоперепостановки, тесты `deferred_test`.
4. **M13.4 (готово).** Кросс-поточная постановка `PostCall`/`PostMessage`
   через per-engine lock/очередь; значения предварительно защищаются
   `Protect`, остальные методы остаются в потоке-владельце.
5. **M13.5 (готово).** Документация, заголовки/комментарии, финальный прогон.
   Глобальные таймеры установлены в M17.

#### Критерии готовности M13

- Отложенные вызовы выполняются только через `ProcessDeferred`, в порядке
  готовности/постановки.
- Callback, `this` и аргументы не собираются GC, пока запись в очереди.
- Таймеры работают с монотонным временем и виртуальным `ANowMs` в тестах.
- `clearTimeout`/`clearInterval` и отмена из callback-а работают.
- Ошибка одного callback-а не ломает очередь (или останавливает при
  `AStopOnError`).
- Нет бесконечного зависания при `ProcessDeferred(0)`: лимит/политика
  перепостановки описаны и покрыты тестами.
- Очередь изолирована per-engine; `thread_test` и `deferred_test` зелёные.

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

#### Уточнения реализации M14 (принято до кодирования)

- Состояние отладчика вынесено во внутренний юнит `src/jsdebug.pas`
  (`TJSDebugger`, `TJSDebugBreakpoint`, реестр исходников); публичный класс
  по-прежнему один — `TJSEngine`.
- Индексация кадров: `0` — текущий/верхний кадр, далее наружу. Для каждого
  кадра хранится `PC` последней инструкции; строка/колонка берутся из
  `TJSFunctionProto.Chunk.LineForPC`.
- `OnDebugPause` синхронный: вызывается в VM-hook. Хост может вызывать
  `DebugContinue`/`DebugStep*` прямо из callback-а; если он этого не сделал,
  выполнение продолжается как после `DebugContinue`.
- `DebugPaused = True` только на время callback-а. Пока он активен,
  `Evaluate`, `ProcessDeferred` и `CollectGarbage` дают `EInvalidOp`; GC не
  запускается. Значения, полученные при паузе, валидны до `Continue`; для
  хранения после него — `Protect`.
- Условия breakpoint-ов компилируются лениво один раз в
  `TJSFunctionProto` и кэшируются в breakpoint-е; ошибка условия трактуется
  как срабатывание, текст пишется в `LastError` через debug callback.
- `Temporary` реализуется как one-shot: после срабатывания breakpoint
  выключается; `IgnoreCount` уменьшается на каждом совпадении, `HitCount`
  увеличивается на всех совпадениях.
- `DebugRunToLine` запоминает source/line текущего кадра и ждёт сначала смены
  строки, затем совпадения с целью (защита от немедленной повторной паузы).
- Пауза по исключению срабатывает для `opThrow` и VM-ошибок, создаваемых
  через `ThrowError`; нативные исключения вне VM не перехватываются.

#### Этапы M14

1. **M14.1 (готово).** Включение/выключение, source registry, pause/resume,
   step into/over/out, run-to-line; debug hook в VM.
2. **M14.2 (готово).** Breakpoints (line/function/conditional/temporary/ignore),
   пауза по исключениям, hit count.
3. **M14.3 (готово).** Стек вызовов, locals/closures/global/arguments, get/set,
   `DebugEvaluate`, защита значений при `Continue`.
4. **M14.4 (готово).** Публичный API, callback событий, `tests/debug_test.lpr`,
   документация `docs/USER_API_MANUAL.md`.
5. **M14.5 (частично).** CLI-отладчик реализован в M28; удалённый
   JSON/DAP-протокол остаётся отдельной задачей; runtime-профилировщик
   реализован в `TJSEngine` (§15.84).

#### Критерии готовности M14

- Breakpoint останавливает выполнение в нужной строке/функции.
- Step into/over/out и run-to-line ведут себя по глубине фреймов.
- Исключения можно остановить до/во время раскрутки.
- Стек, переменные и `this` корректны для выбранного кадра.
- Изменение переменной видно последующему коду; `DebugEvaluate` работает в
  кадре.
- При выключенном `DebugEnabled` поведение и производительность не меняются.
- `debug_test`, `gc_test`, `thread_test`, `host_test`, `deferred_test` зелёные.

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

#### Критерии готовности M15

- Mapped/strict arguments покрыты JS-тестами, включая delete/length/callee.
- `Object.create` со вторым аргументом создаёт свойства с заданными
  дескрипторами; `defineProperties` валидирует дескрипторы.
- Locale-методы присутствуют и дают детерминированный результат для текущей
  реализации.
- `run_tests.sh` зелёный, включая `debug_test`.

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

#### Этапы M16

1. **M16.1 (готово).** `jsfs.pas`, per-engine options/root, нормализация и
   sandbox-проверка путей, `Enable/DisableFileSystem`.
2. **M16.2 (готово).** Синхронные read/write/append, UTF-8, ошибки и тесты.
3. **M16.3 (готово).** `stat`, `exists`, `remove`, `rename`, каталоги/`readDir`.
4. **M16.4 (готово как M23).** Async callback API поверх deferred-очереди.
5. **M16.5 (готово).** Документация `USER_API_MANUAL`, `fs_test` с временным
   каталогом внутри проекта, финальная проверка.

#### Критерии готовности M16

- Без `EnableFileSystem` никаких файловых глобалов нет.
- Операции не выходят за sandbox-root; absolute/`..`/symlink-выходы отклоняются.
- Read-only конфигурация не позволяет write/create/delete.
- Файловые ошибки приходят как JS-исключения и не ломают движок.
- Два экземпляра `TJSEngine` с разными root не влияют друг на друга.
- `fs_test` использует только каталог внутри проекта и проходит в
  `run_tests.sh`.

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
Корпус сравнения с Node не даёт расхождений в поддерживаемом наборе.
Простые кванторы обрабатываются итеративно; ALG-3 реализован —
R-1a/R-1b закрыты (Pike VM + explicit-stack VM с undo-log/мемоизацией).
Остаточный fallback на R-1a сохраняет per-match `RangeError` для
NP-трудных backref-фрагментов (см. §24.5, §24.10.1b).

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
- Private методы/get/set хранятся на prototype или constructor с внутренним
  ключом; instance/static brand ставится до соответствующих initializer-ов.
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
  Методика и ограничения замеров — §22.2 п. 3 и `docs/PERFORMANCE_PROFILING.md`.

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
  (O(1) push/pop, сдвиг с учётом holes/length); см. §24.10.6.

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
  8.25×, `array` 10.04×. Проверка — `tests/cases/superinstructions.js`,
  полный Test262 8087/8087 + 15269/15269.
- PLAN stage 4 (2026-12-23): property/call superinstructions
  `opGetThisProp`/`opGetSlotProp`/`opGetSlotPropDyn` с IC; лёгкий
  `TJSRegExpResult` и tombstones+MRU — §24.10.6.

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
в §15.59.
Их backlog, зависимости, затрагиваемые модули и критерии готовности вынесены
в `docs/FUTURE_ES_FEATURES.md`.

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
  практическом объёме §15.59 (Unicode 15.1, без emoji string properties).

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
  (loose matching не применяется). Данные — Unicode 15.1, сгенерированы в
  `src/jsunicode.pas` скриптом `scripts/gen_unicode_regex.py`.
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
- **`String.fromCodePoint`** добавлен для Test262-harness.
- **Тест:** `regexp_unicode.js`, `regexp_unicode_edges.js`,
  `regexp_wave3_named_groups.js`, `regexp_v_strings.js`, `regexp_r1_stress.js`,
  `regexp_nonbmp_fold_stress.js`, `regexp_modifiers.js`; выборочный срез
  Test262 `--feature regexp-modifiers`: 230/230 файлов, 460/460 запусков
  (2026-12-24, commit `e4a5a93b463b`, FPC 3.2.2).
- **Ограничения:** Unicode-данные 15.1 (Test262 генерирует часть тестов для
  более новых версий); emoji string properties (`RGI_Emoji`, `Basic_Emoji`, …)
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
  Async generators — §15.63; top-level await — §15.64/§24.9.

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
  реализован (ASY-4, §24.9).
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
  §15.65, import attributes/JSON-модули — §15.66; top-level await — §24.9.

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
  `tests/intl_programmatic_test.lpr`, `tests/intl_w6_test.lpr`. C4a policy и
  C4b implementation закрыты (§24.10.1d); W6 расширил JSON/программные
  plural/collation metadata и `currencyDisplay:"name"`.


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
- Intl-тесты из `feature-not-implemented` **не убирались**: `intl402` остаётся
  вне курируемого среза (в обычном режиме `run_full.py` после rep53 исключает
  3 421 файл / 6 842 expected run `intl402`; суммарное сканирование normal-mode
  без `--include-all` — 9 644 non-fixture файла / 19 074 run: 9 236
  feature-not-implemented, 399 host-required, 9 harness-limitation; плюс
  294 fixture). Локальных тестов `tests/` на новые Intl-классы (`Locale`/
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
  `ProfilerSamples`, `ProfilerSampleInterval`, `TJSProfileEvent`,
  `ProfilerSnapshotJSON`); `HeapSnapshotJSON` (`corvusjs-heap-snapshot-v1`,
  агрегатные счётчики без указателей, GC не запускает). Compile-time
  `-dJS_OP_PROFILE` остаётся отдельным механизмом.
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

## 19. Этапы

- [x] M0. Документация, `compile.sh`, каркас модулей, `TJSValue`/объекты/арена/среда.
- [x] M1. Лексер ES5.
- [x] M2. AST + парсер ES5.1 (строгая валидация частично).
- [x] M3. Байт-код (`jsopcode.pas`), компилятор, дизассемблер.
- [x] M4. Стек VM, вызовы, замыкания, `arguments`, `try/catch/finally`.
- [~] M5. Встроенные объекты: Object/Function/Array/String/Number/Boolean/Math/Error/JSON.
- [~] M6. RegExp (базовый backtracking), строковые `match/search/replace/split`.
- [x] M7. Date, `eval`, Function constructor; Date-сеттеры/locale добавлены позже.
- [x] M8. CLI (`file`/`-e`/`-h`), REPL, API `TJSEngine`, тесты.
- [x] M9. Ревизия заголовков всех модулей `src/*.pas`:
  `jscore`, `jslexer`, `jsast`, `jsparser`, `jsopcode`, `jscompiler`, `jsvm`,
  `jsdisasm`, `jsbuiltins`, `jsstdlib`, `jsjson`, `jsdate`, `jsregex`,
  `jsengine` и `JScript.lpr`.
- [x] M10. Ревизия комментариев к функциям и ключевым точкам алгоритмов
  (VM, компилятор, свойства/дескрипторы, RegExp, Unicode, память).
- [x] M11. Управление памятью: mark & sweep GC, `Protect/Unprotect`,
  `CollectGarbage`, refcount прототипов, трассируемые bound-функции,
  инвариант констант, безопасные точки VM.
- [x] M12. Документированный API Pascal-объектов: wrapper, ручная регистрация
  методов и свойств, `BindPublished` для published-свойств, `host_test`.
- [x] M13. Очередь отложенных вызовов: `PostCall`/`PostMessage`,
  `SetTimeout`/`SetInterval`, `ProcessDeferred`, GC-корни очереди,
  `deferred_test`.
- [x] M14. Отладчик: breakpoints, step into/over/out, run-to-line, stack,
  переменные/get/set, `DebugEvaluate`, пауза по исключениям, `debug_test`.
- [x] M15. ES5-пробелы: mapped/strict `arguments`, `Object.create` со вторым
  аргументом, locale-методы Array/Number/Boolean/String, тесты `arguments`/
  `es5_extras`.
- [x] M16. Opt-in файловое расширение: `Enable/DisableFileSystem`, sandbox-root
  и права, синхронный `fs.*`, UTF-8, `fs_test`. Async callback-формы
  реализованы как M23.
- [x] M17. Глобальные JS-таймеры `setTimeout/setInterval/clearTimeout/
  clearInterval` поверх M13, тесты `deferred_test`.
- [x] M18. Полный `DefineOwnProperty` для JS-дескрипторов: валидация,
  сохранение атрибутов, non-configurable и data/accessor переходы,
  `define_property.js`. Exotic Array/arguments — отдельная задача.
- [x] M19. Точность `Number::toString`: дробные radix 2–36 и кратчайшая запись
  subnormal, `numbers2.js`.
- [x] M20. RegExp: отрицательные class escapes, `\B`/octal в классе,
  валидация `{m,n}`, `regex2.js`.
- [x] M21. RegExp: multi-digit backrefs и legacy octal fallback, `regex3.js`.
- [x] M22. Exotic `Array.length`/mapped `arguments` в `DefineOwnProperty`,
  `exotic.js`.
- [x] M23. Async fs callback-формы поверх deferred-очереди, `fs_test`.
- [x] M24. Unicode case mapping, locale-методы и regex `/i`, `unicode.js`.
- [x] M25. Полный ArraySetLength с non-configurable хвостом, `array_length.js`.
- [x] M26. ES5 WhiteSpace в trim/regex и class ignoreCase, `whitespace.js`.
- [x] M27. Unicode special casing (`ß`/ligatures/final sigma), `special_case.js`.
- [x] M28. CLI-отладчик `--debug`, pipe-тест.
- [x] M29. Полный RegExp backtracking через continuations, `regex4.js`.
- [x] M30. Direct/indirect eval (`opCallEval`/`IsEval`), `eval2.js`.
- [x] M31. Generic Array methods/array-like и holes, `array_generic.js`.
- [x] M32. let/const, блочные окружения и TDZ, `let_const.js`.
- [x] M33. Классы без `extends/super`, `classes.js`.
- [x] M34. Стрелочные функции, `arrows.js`.
- [x] M35. `class extends/super`, `classes2.js`.
- [x] M36. Per-iteration `let` bindings, `let_loop.js`.
- [x] M37. `new.target`, `new_target.js`.
- [x] M38. Computed super и receiver getters, `super_computed.js`.
- [x] M39. Strict-наследование direct eval, `eval3.js`.
- [x] M40. Date component normalization, `dates3.js`.
- [x] M41. Date.parse offsets/fractions, `dates4.js`.
- [x] M42. Computed class method names, `class_computed.js`.
- [x] M43. Super setters, `super_set.js`.
- [x] M44. Locale-number formatting, `locale_number.js`.
- [x] M45. `++/-- super.x`, расширен `super_set.js`.
- [x] M46. Class fields, `class_fields.js`.
- [x] M47. Computed class fields, `class_fields_computed.js`.
- [x] M48. Class static blocks, `class_static_block.js`.
- [x] M49. super/class-name в static blocks, расширен `class_static_block.js`.
- [x] M50. Private fields/methods (без brand-checking), `class_private.js`.
- [x] M51. ES6 object literal shorthand/method/computed, `object_literal_es6.js`.
- [x] M52. Array/object spread, `spread.js`.
- [x] M53. Call/construct spread, `spread_call.js`.
- [x] M54. ES6 default/rest/pattern параметры, `params_es6.js`.
- [x] M55. Destructuring declarations/assignments, `destructuring.js`.
- [x] M56. Private brand-checking и лексический private-scope, `class_private_brand.js`.
- [x] M57. Отладчик: call/return/throw/uncaught events, private-aware eval,
  step через class/finally, CLI info/frame/list/watch/log.
- [x] M58. ES5.1 wrappers, boxing this, object tags/ToObject, exact
  toFixed/toPrecision, ToUint32 length, sort/split/Date validation,
  `wrappers_es5.js` + `es5_conformance.js`.
- [x] Bindings performance: per-heap `TJSNameTable`/`NameId`, sorted-index,
  `ResolveBindingEx`, Reference-кэш, `ParamNameIds`; benchmark
  `bench_bindings`, см. §15.48. ES5.1 Test262 остаётся зелёным (round25).
- [x] M59. ES2015–ES2017 статические/прототипные методы, `0b/0o`, RegExp `y`,
  `Symbol.toPrimitive/toStringTag/hasInstance`, `**`, `Object.values/entries`,
  `padStart/padEnd`, `includes`; см. §15.55.
- [x] M60. `Map`/`Set`/`WeakMap`/`WeakSet` и weak-pruning в GC; см. §15.55.
- [x] M61. `Promise`/`queueMicrotask` и очередь микрозадач; см. §15.55.
- [x] W0/W1 (roadmap). ES2019–ES2026 syntax/library: `?.`/`??`/logical
  assignment/numeric separators/`catch {}`/hashbang, `globalThis`, Array/
  Object/String/Promise/Set/Error/Math/JSON-дополнения, Iterator helpers,
  `String.matchAll`; тесты `es2019_2021_syntax.js`,
  `es2019_2026_library.js`, `optional_chaining.js`, `hashbang.js`.
- [x] W1 RegExp. `s`, named groups, lookbehind, `d`, `u`/`v`, `\p{...}`,
  duplicate named groups, inline modifiers, Symbol dispatch; тест
  `regexp_unicode.js`; Unicode 15.1, emoji string properties вне подмножества
  (см. §15.58–15.59).
- [x] W2/ASY-1. Генераторы (`function*`, `yield`/`yield*`, next/return/throw,
  intrinsics, GC/debugger) — §15.60.
- [x] W2/ASY-2. `async`/`await`, async arrows/methods, `%AsyncFunction%`,
  Promise/микрозадачи, GC/debugger — §15.61/§24.6.
- [x] W2/ASY-3a. `for await...of`, `Symbol.asyncIterator`, Async-from-Sync
  iterator — §15.62/§24.7.
- [x] W2/ASY-3b. Async generators (`async function*`, async `yield`/
  `yield*`, await, next/return/throw, intrinsics) — §15.63, модули —
  MOD-1/MOD-2/MOD-3 (§15.64).
- [x] ASY-4. Top-level await, async module evaluation, completion Promise и
  host-gated resume — §15.64/§24.9; тест `modules_test`.
- [x] MOD-4. Dynamic `import()`/`import.meta`, referrer, rejected Promise,
  host `OnModuleImportMeta` — §15.65; тест `modules_test`.
- [x] MOD-5. Import attributes/JSON modules, type-aware cache, static and
  dynamic JSON imports — §15.66; тест `modules_test`.
- [x] W3-A/OBJ-5. Symbols как ключи WeakMap/WeakSet — §15.67.
- [x] W3-A/OBJ-4. Symbol.species-маршрутизация — §15.68; тест `species_es6`.
- [x] W3-A/ASY-6. Unhandled-rejection диагностика и FIFO микрозадач — §15.69;
  тест `unhandled_test`.
- [x] W3-A/LIB-19. Async iterator helpers — §15.70; тест
  `async_iterator_helpers`.
- [x] W3-A/HOST-5/HOST-6. `using`/`await using`, `Symbol.dispose`/
  `asyncDispose`, `SuppressedError` — §15.71; тесты `using_es2026`,
  `using_async_es2026`.
- [x] W3-A/ASY-5. Proper tail calls в strict mode — §15.72; тест
  `proper_tail_calls`.
- [x] W3-A. Дешёвые независимые задачи закрыты; далее W3-B.
- [x] W3-0. Proxy/typed-array/base64/resizable/Set/Promise/asyncDispose
  долги закрыты; `run_es2015.py` 7306/7306, `run_es5.py` 8087/8087.
- [x] W3-B/BIN-4. BigInt: primitive, литералы, арифметика/сравнения/битовые,
  `BigInt.asIntN/asUintN`, JSON/Number ошибки — §15.73; тест `bigint_es6`.
- [x] W3-B/BIN-1. ArrayBuffer/DataView/typed arrays, включая BigInt-виды —
  §15.74; тест `typedarray_es6`.
- [x] W3-B/BIN-6/BIN-5/BIN-2. base64/hex, Float16 и resizable/transferable
  ArrayBuffer — §15.75; тест `typedarray_es2026`.
- [x] W3-0/OBJ-1/OBJ-2. Ядро Proxy + revocable и полная invariant-матрица
  Test262 зелёные (§15.76).
- [x] W3-B/HOST-4. `WeakRef`/`FinalizationRegistry`, post-sweep cleanup
  queue, idle-boundary drain и Test262-срез (§15.77).
- [x] W3-B/F12. Host-driven worker runtime: отдельный engine на потоке,
  `postMessage`/`onmessage`/`close`, structured clone/transfer, manager и
  `workers_test` (§15.78).
- [x] W3-B/BIN-3/C1/C2. Fixed-length и growable `SharedArrayBuffer`,
  `Atomics` core, `Atomics.wait`/`notify`, `Atomics.waitAsync` через idle
  pump, `grow`/length-tracking views и sharing backing store между worker-ами
  — §15.79; тесты `sharedarraybuffer_atomics`, `sab_c1`, `sab_c2`.
- [x] W3-B/HOST-3. `String.prototype.normalize` NFC/NFD/NFKC/NFKD на
  generated-таблицах Unicode 15.0.0 — §15.80; тест `normalize_es6`.
- [x] W3-B/HOST-1. Практическое `Intl` (NumberFormat/DateTimeFormat/
  Collator/PluralRules, en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY; программные
  параметры, JSON, default locale и JS-опции) — §15.81; тесты
  `intl_es6`, `intl_c4b`, `intl_tr`, `intl_be`, `intl_options`,
  `intl_file_test`, `intl_programmatic_test`.
- [x] W3-B (крупные дорожки). Этап B закрыт; далее — post-C стабилизация и
  оптимизации.
- [x] W3-C (зависимости). `BigInt64Array`/`BigUint64Array` готовы в `BIN-1`;
  fixed-length и growable SharedArrayBuffer/Atomics готовы (C1/C2);
  Stage 3-фичи — внешние блокеры. Полный план — §24.10/FUTURE §11.
- [x] R-1. C0 закрыт: итеративный fast path расширен с простых атомов на
  простые branchless-группы (`(a)*`, `(?:ab)*`, `(abc)+`).
  **R-1a закрыт** (2026-12-22): explicit-stack VM + undo-log + мемоизация
  continuation-снимков; `(a|aa)*$` и `b*b+` считаются полиномиально.
  **R-1b закрыт** (2026-12-22): tagged Pike VM для
  backref-free/lookaround-free/non-Unicode паттернов; fallback на R-1a для
  Unicode, lookaround, backrefs и квантификаторов над nullable-телом.
  Catchable `RangeError` остаётся для NP-трудных backref-фрагментов.
  ALG-3 закрыт; все этапы C (`C0`…`C4b`) закрыты. Stage D внешне
  заблокирован; незаблокированный остаток — post-C стабилизация (§24.10).

Критерий завершения каждого этапа: `./compile.sh` без ошибок и `./tests/run_tests.sh` зелёный.

## 20. Риски

- Точность `Number::toString` и разбора чисел.
- Таймзоны, ISO-форматы и локали в `Date`.
- Полнота и производительность RegExp, шаблоны замены.
- Углы strict mode, ASI, hoisting и `arguments`.
- STW-паузы GC и отсутствие поколений/инкрементальности в первой версии.
- Контракт `Protect`: забытый `Unprotect` удерживает значение до `Destroy`.
- M12: FPC не даёт method-RTTI — методы только вручную; published-свойства
  ограничены простыми типами. Риск висячих Pascal-указателей при нарушении
  контракта владения; извлечённые методы должны удерживать wrapper.
- M13/M13.4/M17: бесконечная самоперепостановка callback-ов, ошибки в
  таймерах; кросс-поточная постановка и GC-корни реализованы, но остальные
  методы должны вызываться только из потока-владельца.
- M14: точность source/line и step-семантики, реентерабельность debug callback,
  безопасность изменения переменных и производительность debug hooks. Базовая
  реализация покрыта `debug_test`; остаются ограничения из §15.4 (нативные
  исключения вне VM, UI/протокол).
- REPL: незавершённость ввода определяется эвристикой по позиции
  `EJSSyntaxError` в конце буфера; редкие ошибки у EOF могут потребовать
  дополнительную строку или `.clear`.
- M16: sandbox/symlink-проверка реализована для Unix; на Windows symlink-выход
  пока не проверяется. Async API (M23) откладывает только callback — сам I/O
  синхронный; F12 worker runtime не меняет fs-контракт. Остаются различия файловых
  систем (регистр, права, атомарность rename).
- Производительность линейных/хэш-структур на TList.
- Сложность `DefineOwnProperty` и дескрипторов.
- Корректность байт-кода: патчинг переходов, инлайн-`finally`, обработчики исключений.
- Производительность property lookup/global/with, интерпретации байт-кода и call overhead.

## 21. Журнал решений

- 2026-12-11 — Цель: ECMA-262 5.1 (ES5, бывший ES3.1), полный объём.
- 2026-12-11 — `TJSValue` реализуется классом; объекты — наследники.
- 2026-12-11 — Память: арена движка с освобождением в `Destroy`; GC отложен.
- 2026-12-11 — Строки: UTF-16 внутри, UTF-8 на границах.
- 2026-12-11 — RegExp: собственный backtracking-движок.
- 2026-12-11 — Коллекции: только наследники `TList`; без дженериков и динмассивов.
- 2026-12-11 — Исходники в `src/`, CLI в корневом `JScript.lpr`.
- 2026-12-11 — `compile.sh.orig` сохраняется как исходный скрипт сборки.
- 2026-12-11 — Исполнение: компиляция AST в байт-код + стековая VM; AST-интерпретатора нет.
- 2026-12-11 — Байт-код: упакованный поток (опкод + int32) в `TMemoryStream`.
- 2026-12-11 — Переменные: динамическое разрешение по цепочке `TJSEnv`.
- 2026-12-11 — `finally`: инлайн-дублирование; Pascal-исключения только для `throw`.
- 2026-12-11 — Реализованы `jsopcode`, `jscompiler`, `jsvm`, `jsdisasm`.
- 2026-12-11 — Публичный движок `TJSEngine`; добавлен многопоточный тест изоляции.
- 2026-12-11 — Глобальные `var`/функции создают свойства глобального объекта.
- 2026-12-11 — Реализованы JSON, Date, базовый RegExp и строковые regex-методы.
- 2026-12-11 — `finally` выполняется и при `return`/`break`/`continue` (инлайн).
- 2026-12-11 — Реализованы `eval`, `Function` constructor и completion value
  последнего выражения программы.
- 2026-12-11 — `TJSFunctionHost` связывает объектную модель с VM: геттеры/сеттеры
  и `valueOf/toString` могут вызывать script-функции.
- 2026-12-11 — Компилятор поддерживает get/set в объектных литералах.
- 2026-12-11 — Script-функции получают `prototype` и `length`; исправлен порядок
  создания `Function.prototype` (все функции наследуют его методы).
- 2026-12-11 — Реализованы `Object.freeze/seal/preventExtensions` и checks,
  а также computed `++/--` через `opRot4`.
- 2026-12-11 — Введено обязательное правило: каждый модуль начинается с
  комментария-заголовка; добавлен этап M9 (ревизия всех модулей).
- 2026-12-11 — M9 выполнен: заголовки добавлены во все модули `src/*.pas`
  и в `JScript.lpr`; сборка и тесты зелёные.
- 2026-12-11 — Введено правило об обязательных комментариях к нетривиальным
  функциям и ключевым точкам алгоритмов; добавлен этап M10.
- 2026-12-11 — Публичный API: один класс `TJSEngine`; внутренние юниты скрыты.
- 2026-12-11 — Несколько экземпляров движка в разных потоках; запрет глобального
  изменяемого состояния.
- 2026-12-12 — Документация актуализирована для нового чата: быстрый ориентир,
  реальная структура модулей/тестов, уточнённые имена методов, известные
  ограничения и приоритеты следующих задач.
- 2026-12-12 — Память: принят точный stop-the-world mark & sweep GC; арена
  освобождается сборщиком, а не только в `Destroy`.
- 2026-12-12 — GC собирает `TJSValue`, `TJSEnv` и `TJSFunctionProto`; корни —
  глобальный объект/окружение, стек VM, явные фреймы, прототипы, константы,
  `Protect`-значения. Финализаторов нет, только деструкторы.
- 2026-12-12 — Авто-GC включён по умолчанию, порог адаптивный по числу
  аллокаций; safe points — обратные переходы и вызовы; внутри нативных вызовов
  и при активном исключении сборка откладывается.
- 2026-12-12 — Хост хранит `TJSValue` только через `Protect/Unprotect`;
  токены `Int64`, вложенные, неизвестный токен — `EArgumentException`.
  `CollectGarbage` публичный; из callback откладывается.
- 2026-12-12 — `TJSFunctionProto` получил refcount; `TJSFunction` удерживает
  прототип. `TJSConstant.Value` — только примитивы. Bound-функции перенесены
  в `TJSFunction` (`jfkBound`) и трассируются GC.
- 2026-12-12 — VM использует явный стек фреймов; это даёт GC корни активных
  `This`, окружений, `arguments` и прототипов.
- 2026-12-12 — M11 завершён: добавлены mark & sweep GC, `Protect/Unprotect`,
  `CollectGarbage`, статистика GC, refcount прототипов, трассируемые
  bound-функции и инвариант примитивных констант; тесты `gc_test` и `thread_test`
  проходят.
- 2026-12-12 — Принят план M12: API Pascal-объектов через `TJSEngine`.
  Методы регистрируются вручную (в FPC нет переносимого method-RTTI);
  published-свойства могут автоматизироваться через `TypInfo`. Движок не
  владеет Pascal-объектом, wrapper — обычный GC-объект; контракт времени жизни,
  `Protect` и трассировка owner-а описаны в §15.2.
- 2026-12-12 — Принят план M13: per-engine очередь отложенных вызовов для
  таймеров, сообщений и асинхронных callback-ов. Движок не запускает фоновые
  потоки; хост вызывает `ProcessDeferred` в своём event loop. Очередь является
  GC-корнем; ошибки callback-ов не ломают цикл; детали — §15.3.
- 2026-12-12 — M10 завершён: добавлены комментарии к нетривиальным функциям и
  ключевым точкам в `jscore`, `jslexer`, `jsast`, `jsparser`, `jsopcode`,
  `jscompiler`, `jsvm`, `jsbuiltins`, `jsstdlib`, `jsjson`, `jsdate`,
  `jsregex`, `jsdisasm`, `jsengine`; сборка и тесты зелёные.
- 2026-12-12 — M12 реализован: `src/jshost.pas`, `WrapObject`, `BindProperty`,
  `BindMethod`, `BindPublished`, `DetachObject`, value factory в `TJSEngine`;
  `tests/host_test.lpr` проверяет методы, извлечённые функции, read-only,
  `DetachObject` и RTTI published-свойств.
- 2026-12-12 — M13 (ядро) реализовано: `src/jsdefer.pas`, `PostCall`,
  `PostMessage`, `SetTimeout`, `SetInterval`, `ClearDeferred`,
  `ProcessDeferred`, `NextDeferredDueMs`; очередь является GC-корнем;
  `tests/deferred_test.lpr` проверяет timers, отмену, ошибки и виртуальное время.
  На этом этапе глобальные JS-функции таймеров ещё не устанавливаются;
  они добавлены позже в M17.
- 2026-12-12 — Принят план M14: отладчик в `TJSEngine`/VM (breakpoints,
  stepping, stack, variables, `DebugEvaluate`, exception pause). Отладка
  выключена по умолчанию; подробности — §15.4.
- 2026-12-12 — Date: реализованы локальные/UTC `set*`, `setYear` и
  `toLocaleString/toLocaleDateString/toLocaleTimeString`; `getYear` приведён
  к legacy `year - 1900`; добавлен `tests/cases/dates2.js`.
- 2026-12-12 — M14 реализован: `src/jsdebug.pas`, debug-hooks VM, line/function/
  conditional breakpoints, step into/over/out, run-to-line, exception pause,
  стек/кадры, locals/this, get/set и `DebugEvaluate`; `tests/debug_test.lpr`
  входит в `run_tests.sh`. Debug hooks выключены по умолчанию.
- 2026-12-12 — Принят и реализован M15: mapped/strict `arguments`
  (`TJSArguments`, delete/length/callee), второй аргумент `Object.create`/
  `defineProperties` (все собственные имена и валидация дескрипторов) и
  locale-методы Array/Number/Boolean/String; добавлены `arguments.js` и
  `es5_extras.js`. Детали — §15.5.
- 2026-12-12 — Реализован REPL: один движок на сессию, completion value,
  многострочный ввод по незавершённому парсингу, `.help/.exit/.quit/.clear`,
  prompts только на TTY; добавлены `-h/--help` и pipe-тест.
- 2026-12-12 — Принято: настоящий worker/async I/O отложен по решению
  пользователя; приоритет — ES5-пробелы. Очередь M13 остаётся без фоновых
  потоков.
- 2026-12-12 — Реализован M58: String/Number/Boolean wrappers, `Object(...)`,
  non-strict this boxing, ES5 tags/ToObject, точный toFixed/toPrecision,
  ToUint32 length/apply/split, sort holes/undefined, Date range validation;
  добавлены `wrappers_es5.js` и `es5_conformance.js`.
- 2026-12-12 — Реализован M57: `dprCall/dprReturn/dprThrow`, uncaught-pause,
  `DebugReturnValue`/`DebugCurrentException`, private-aware `DebugEvaluate` и
  get/set, CLI info/frame/list/watch/log; расширены `debug_test`/`debug_cli`.
- 2026-12-12 — Реализован M56: unique private storage/brand-ключи, lexical
  private-scope, `opPrivateGet/Put/In/Brand`, запрет внешнего доступа/delete;
  добавлен `class_private_brand.js`.
- 2026-12-12 — Реализованы M54/M55: default/rest/pattern-параметры,
  destructuring declarations/assignments, catch/for-in patterns; добавлены
  `params_es6.js` и `destructuring.js`.
- 2026-12-12 — Реализован M53: call/construct spread через временный args
  array; добавлен `spread_call.js`.
- 2026-12-12 — Реализован M52: `...` в array/object literals, append/spread
  opcodes и object copy; добавлен `spread.js`.
- 2026-12-12 — Реализован M51: object shorthand, method shorthand и
  computed keys; добавлен `object_literal_es6.js`.
- 2026-12-12 — Реализован M50: `#private` fields/methods как non-enumerable
  свойства; добавлен `class_private.js`.
- 2026-12-12 — Реализован M49: class binding до static blocks и
  `opSetHomeObject` для `super` из static block.
- 2026-12-12 — Реализованы M47/M48: computed fields через hidden key scope и
  static blocks как скрытая функция с this=class.
- 2026-12-12 — Реализован M46: instance/static class fields, скрытый
  `$fields` initializer; добавлен `class_fields.js`.
- 2026-12-12 — Реализован M45: prefix/postfix `super.x`/`super[expr]`.
- 2026-12-12 — Реализован M44: locale `Number.prototype.toLocaleString`
  через RTL FormatFloat; добавлен `locale_number.js`.
- 2026-12-12 — Реализован M43: `SetWithReceiver`, `opPutSuperProp/Dyn`,
  compound super assignment; добавлен `super_set.js`.
- 2026-12-12 — Реализован M42: computed class method/static/get/set и
  `opDefine*Dyn`; добавлен `class_computed.js`.
- 2026-12-12 — Реализован M41: Date.parse `Z/±HH:MM` и длинные дробные
  секунды; добавлен `dates4.js`.
- 2026-12-12 — Реализован M40: ES5 MakeDay/MakeTime normalization через
  DaysFromCivil; добавлен `dates3.js`.
- 2026-12-12 — Реализован M39: strict-context parser/eval, direct eval this;
  добавлен `eval3.js`.
- 2026-12-12 — Реализован M38: `opLoadSuperPropDyn`, `GetWithReceiver` для
  super-getters; добавлен `super_computed.js`.
- 2026-12-12 — Реализован M37: `new.target` через frame/arrow capture;
  добавлен `new_target.js`.
- 2026-12-12 — Реализован M36: `opRenewLexScope`, per-iteration let в for/
  for-in; добавлен `let_loop.js`.
- 2026-12-12 — Реализован M35: `class extends/super`, HomeObject,
  prototype-chain lowering, default derived constructor; добавлен `classes2.js`.
- 2026-12-12 — Реализованы M32/M33/M34: let/const + block env/TDZ, классы
  без extends/super и стрелочные функции с lexical this/arguments; добавлены
  `let_const.js`, `classes.js`, `arrows.js`.
- 2026-12-12 — Реализован M31: generic Array methods для array-like/arguments,
  пропуск holes в callback-методах и generic push/pop/join; добавлен
  `array_generic.js`.
- 2026-12-12 — Реализован M30: `opCallEval`, `TJSFunction.IsEval`,
  direct eval в текущем env, indirect/alias/`eval.call` в глобальном;
  добавлен `eval2.js`.
- 2026-12-12 — Реализован M29: continuation-passing matcher, полный
  backtracking alternatives/groups/quantifiers, сброс captures между итерациями;
  добавлен `regex4.js`.
- 2026-12-12 — Реализован M28: `JScript --debug`/`-d`, line-oriented команды
  поверх debug API, `EDebugQuit`, pipe-тест `debug_cli`.
- 2026-12-12 — Реализован M27: минимальный Unicode SpecialCasing
  (ß/ligatures/ŉ/ǰ/final sigma) поверх simple mapping; добавлен
  `special_case.js`.
- 2026-12-12 — Реализован M26: полный ES5 WhiteSpace в trim/ToNumber и
  regex `\s/\S`, исправлен class ignoreCase; добавлен `whitespace.js`.
- 2026-12-12 — Реализован M25: полный ArraySetLength с остановкой на
  non-configurable индексе, частичным truncate, AThrow и обновлением mapping
  arguments; добавлен `array_length.js`.
- 2026-12-12 — Реализован M24: RTL Unicode simple case mapping
  (`cwstring`/`UnicodeUpperCase/LowerCase`), locale-формы, `UnicodeCompareText`
  и regex `/i`; добавлен `unicode.js`.
- 2026-12-12 — Реализован M23: async callback-формы `fs.*` через
  deferred-очередь, без фоновых потоков; операция синхронная, callback
  отложенный. Покрыто `fs_test`.
- 2026-12-12 — Реализован M22: `TJSArray.LengthWritable`, exotic
  `Array.length` в getOwnPropertyDescriptor/getOwnPropertyNames/freeze/seal,
  hook `PropertyDefined` для mapped `arguments`; добавлен `exotic.js`.
- 2026-12-12 — Реализован M21: multi-digit backrefs и legacy octal fallback
  через предварительный подсчёт capturing groups; добавлен `regex3.js`.
- 2026-12-12 — Реализован M20: отрицательные `\D/\W/\S` внутри `[...]`,
  `\B`/octal в классе и валидация `{m,n}`; добавлен `regex2.js`. Multi-digit
  backrefs и полный legacy-fallback остаются отдельной задачей.
- 2026-12-12 — Реализован M19: дробные `radix` 2–36 (целая часть длинным
  делением, точные степени двойки), кратчайшая round-trip запись subnormal;
  добавлен `numbers2.js`.
- 2026-12-12 — Реализован M18: полный `DefineOwnProperty` для
  `Object.defineProperty/defineProperties/create` с сохранением атрибутов,
  валидацией дескрипторов, SameValue и ES5-переходами; тест
  `define_property.js`. Exotic Array/arguments — отдельная задача.
- 2026-12-12 — Реализован M17: глобальные `setTimeout/setInterval/
  clearTimeout/clearInterval` поверх per-engine deferred-очереди, без фоновых
  потоков; token-ы числовые, аргументы/очистка/ошибки покрыты `deferred_test`.
  CLI/REPL callback-и не крутят — нужен `ProcessDeferred` хоста.
- 2026-12-12 — Реализован M16 (синхронное ядро): `src/jsfs.pas`,
  `Enable/DisableFileSystem`, per-engine sandbox-root и права, `fs.readFile/
  writeFile/appendFile/exists/stat/remove/rename/mkdir/rmdir/readDir`,
  UTF-8 и `fs_test`. Async callback-формы позже реализованы как M23; без
  включения файловых глобалов нет.
- 2026-12-12 — Исправлена таблица строк: при совпадении PC нескольких меток
  (блок/try и первый оператор) сохраняется более поздняя внутренняя метка;
  это улучшило source/line для breakpoint-ов и исключений.

- 2026-12-12 — ES5.1-срез Test262 полностью зелёный: 8087/8087 файлов
  (15269/15269 запусков; см. `tests/test262/report-es5.json`).
  Исправлены: выбор innermost try-обработчика по `TryStart` и глубина стека
  try; вложенные catch-окружения; `finally` с `return/continue`; `for-in`
  (затенение non-enumerable, удаление во время обхода); метки циклов;
  Array.length/index в `defineProperty`; `SameValue` для `±0`; наследование
  non-writable через прототип; strict-eval-окружения; `caller/arguments`
  strict-функций; `arguments`/ErrorPrototype/getPrototypeOf; `concat`
  generic-семантика; postfix `++/--` ToNumber; String slice/substring/
  split/trim; unicode-escape в идентификаторах; NBSP/line terminators;
  комментарии в конце eval-исходника. Дополнительно: Reference/PutValue для
  `with`/eval, completion values циклов/eval, CreateDataProperty для литералов,
  arguments length/indices, generic Array ToLength, ES-остаток и порядок
  ToNumber, полный SpecialCasing для toUpperCase/toLowerCase, RegExp
  lastIndex/exec без аргументов/SyntaxError квантификаторов, TimeClip и
  Date-функция без аргументов, `\u{...}`, raw-режим Test262, timeout 20с.
  Дополнительно закрыты: экстремальные годы Date Annex B (custom civil
  conversion), атомарный positive lookahead, backreference-captures и
  stack-переполнение XML-regexp (уменьшен TRegCaps), стресс-тесты проходят
  при timeout 40с. Реализованы бюджеты исполнения и отмена
  (`StepLimit`/`EvalBudget`/`TimeLimitMs`, `EJSBudgetExceeded`,
  `RequestCancel`/`ResetCancel`) с проверками в safe points VM и
  `ProcessDeferred`/`DebugEvaluate`; добавлен `budget_test`. Реализован API
  хост-событий (`RegisterEventHandler`/`EmitEvent`) с `events_test`.
  Реализован debug-контроль жизни значений (`DebugValueLifetime`,
  карантин, `EJSValueLifetimeError`) с `protect_test`. Реализованы `Symbol`,
  iterator protocol и `for-of` для Array/String/arguments/пользовательских
  iterable; добавлен `iterators_es6.js`. Реализованы template literals
  (интерполяция, raw/cooked, nested и tagged) с `template_es6.js`.
  Debug API получил `DebugLocalState`/`DebugVariableState` (TDZ vs missing),
  задокументирован контракт `DetachObject`/`UserData`. Оптимизирован горячий
  путь строк: бинарный поиск и кэш диапазона PC->line, `LineForPC` больше не
  вызывается на каждой инструкции. Реализован M13.4:
  `PostCall`/`PostMessage` защищены критической секцией и допускают
  кросс-поточную постановку при предварительном `Protect` значений.
  Реализована оптимизация bindings: per-heap `TJSNameTable`/`NameId`,
  `TJSBinding.NameId`, `TJSBindingList` с инкрементальным sorted-index,
  `TJSEnv.ResolveBindingEx` без повторного `Find`, кэш Reference с версией env,
  `ParamNameIds` у `TJSFunctionProto`, `TJSArguments` с NameId. По benchmark
  `tests/bench_bindings.lpr` lookup `N=256` снизился с ~3.4 мкс до ~68 нс для
  `TJSBindingList` и ~128 нс для `env_get`; построение env — с ~655 мкс до
  ~72 мкс. JS-level `sum N=256` ускорился с 2437 мс до 384 мс. Test262
  остаётся зелёным (8087/8087 файлов, 15269/15269 запусков); детали —
  `docs/PERFORMANCE_PROFILING.md`, §22.2 п. 3.

- 2026-12-13 — Продуктовая обвязка: `README.md`, MIT `LICENSE`,
  `.gitignore`, GitHub Actions CI и `scripts/package_release.sh`
  (дата-версия, прогон тестов, архив с `src/docs/bench/tests` и SHA-256).
  Проверены `./compile.sh`, `./tests/run_tests.sh` и release-архив
  `dist/jscript-2026.12.13-linux-x86_64.tar.gz`. Добавлен кросс-движковый
  benchmark `bench/bench.js` + `bench/run_compare.py` (loop/call/bindings/
  property/array/regexp, `ops/sec`, median по запускам); проверен на CorvusJS
  и Node, внешние движки подхватываются при наличии. Node используется как
  JIT-верхняя граница, а не как честное сравнение с интерпретаторами.
- 2026-12-13 — Профилирование: обнаружено загрязнение первых категорийных
  скриптов общим setup `propertyObject`/`propertyArray`; данные пересняты
  чистыми `prof2`/`cg2`. Callgrind подтвердил `TJSNameReference` (36.99% в
  `loop`), `PropertyKey` (29.97% в `array`), `MakeArguments` (27.49% в
  `call`) и SEH (8.52–11.48%). Принят кандидат 0: direct binding stores без
  `TJSNameReference` для функций без `with`/direct `eval`; динамическое
  окружение определяется pre-scan-ом AST. Детали и порядок дальнейших
  оптимизаций — `docs/PERFORMANCE_PROFILING.md`, §22.2 п. 3.
- 2026-12-13 — Кандидат 0 внедрён: `TJSFunctionProto.HasDynamicScope`,
  pre-scan `with`/direct `eval`, direct `opLoadName`/`opStoreName` для
  identifier-assignment/update. Benchmark median: `loop` 3.34×, `property`
  2.22×, `array` 2.02×, `call` 1.49×, `regexp` 1.48×, `bindings` 1.27×;
  повторный callgrind не содержит `TJSNameReference`. Повторный perf:
  IPC 1.57→1.72, cache-references 285.6M→173.6M, cache-misses 127.1M→55.9M
  (44.52%→32.22%). `./tests/run_tests.sh` и Test262 8087/8087 + 15269/15269
  зелёные.
- 2026-12-13 — Кандидат 1 внедрён: `TJSValue.PropertyKey` форматирует
  канонический array index (`0…2^32−2`, целое, включая `-0`) через
  `IntToStr`, остальные числа идут через `JSNumberToString`. Callgrind:
  `PropertyKey` 47.44%→5.85% (`array`) и 36.58%→5.66% (`property`).
  Benchmark: `array` +89%, `property` +40%; от baseline `array` 3.80×,
  `property` 3.11×. `tests/cases/numeric_keys.js`, `run_tests.sh` и Test262
  зелёные.
- 2026-12-13 — Кандидат 2 внедрён: `TJSFunctionProto.NeedsArguments`,
  компилятор отмечает `arguments`/`typeof`/targets/delete/for-in, arrows
  наследуют owner, direct eval/with форсируют флаг; отладчик создаёт
  `arguments` в кадре. `MakeArguments` исчез из `call`/`bindings`.
  Benchmark: `call` 46 023→167 494 (3.64×), `bindings` 14 895→20 480
  (1.38×); от baseline `call` 5.42×. `tests/cases/lazy_arguments.js`,
  `run_tests.sh` и Test262 зелёные.
- 2026-12-13 — Кандидат 3, часть 1: `RunFrame` инлайнит проверку
  `FDebugger/Enabled/Suppress/Paused` и вызывает `DebugCheckInstruction`
  только при активном отладчике. Benchmark +7–10% во всех категориях, кроме
  `regexp` (+3%); от baseline `loop` 3.79×, `call` 5.91×, `array` 4.17×.
  `run_tests.sh`, `debug_cli`/`debug_test` и Test262 зелёные.
- 2026-12-13 — Кандидат 3 завершён: один frame-level `try` вместо
  per-instruction; `InOpcode` не даёт JS-обработчику перехватывать
  debug/budget-исключения. Callgrind SEH 10–13%→5–8%, benchmark +2…5%.
- 2026-12-13 — Hot accessors `TList` (`TJSValueList`, line/constant/handler/
  property/binding списки) читают `List^[i]`; `LineIndexForPC` использует
  `PPointerList`; `RunFrame` читает опкод/операнд напрямую.
- 2026-12-13 — `TJSValueStack` кэширует `PPointerList`, line lookup получил
  hint и `FLineData`, stack-методы inline. Итог от baseline: `loop` 7.19×,
  `call` 8.97×, `bindings` 3.20×, `property` 6.04×, `array` 7.22×,
  `regexp` 1.81×. Финальный perf: IPC 1.57→1.74, cache-references
  285.6M→208.7M, cache-misses 127.1M→26.1M (44.52%→12.50%).
  `run_tests.sh` и Test262 8087/8087 + 15269/15269 зелёные.
- 2026-12-13 — Dense elements Array: `FDense`/`FElements`, числовой
  `GetIndex/PutIndex` в VM, materialize для descriptors/keys/for-in/freeze/
  seal и fallback на property map; `TJSArguments` остаётся sparse. Benchmark
  `array` 256 000→327 680, `property` 242 846→284 444; от baseline `array`
  8.96×, `property` 6.99×. Финальный perf: IPC 1.57→1.76, cache-misses
  44.52%→10.49%. `dense_array.js`, `run_tests.sh` и Test262 зелёные.
- 2026-12-13 — Добавлен opt-in опкодный профилировщик `JS_OP_PROFILE`
  (`-dJS_OP_PROFILE`, per-VM counts) и `bench/op_profile_report.py`;
  собраны opcode/pair-профили по категориям. Обычная сборка счётчиков не
  содержит; Test262 остаётся зелёным.
- 2026-12-13 — Пилот superinstructions: fused update-opcodes и
  `bit_and/or_const` без смены 5-байтового формата. Benchmark `loop` +18%,
  `property` +11%, `array` +12%; от baseline `loop` 8.25×, `array` 10.04×.
  `superinstructions.js`, `run_tests.sh` и Test262 зелёные.
- 2026-12-13 — Frame slots для locals/params: `UseLocalSlots`/`SlotNames`,
  `TJSFrame.Slots`, `opLoad/StoreSlot` и fused slot update; простые функции
  больше не создают локальный env/binding. Benchmark `loop` +29%, `call`
  +40%, `bindings` +141%; app 18.8→27.0 ticks/s. `local_slots.js`,
  `run_tests.sh` и Test262 зелёные.
- 2026-12-13 — Fused slot-опкоды: `load_slot2`, `store_slot_pop`,
  `store_slot_const_pop`, `store_slot_completion`, `add_slot`, `add_slot2`,
  `bit_and/or_const_slot`. `bindings` ещё +32%, `call` +5%, `loop` +3%;
  app 27.0→27.1. Fused compare/jump проверен и откатан: нестабильный,
  местами худший application-результат. `run_tests.sh` и Test262 зелёные.
- 2026-12-13 — Добавлен per-engine `MemoryLimit`/`MemoryUsed`/`PeakMemory`
  и `EJSMemoryLimitExceeded`; учитываются values/strings/env/bindings/
  свойства/dense-слоты. Allocation-heavy benchmark замедлился на несколько
  процентов, зато скрипт не может бесконечно съесть JS-heap. `memory_test`.
- 2026-12-14 — Публичный API: `TJSEngine.UndefinedValue` возвращает канонический
  `undefined` без раскрытия `TJSHeap`; README разделён на английский `README.md`
  и русский `README.ru.md`, добавлены английские копии документов `*.en.md`.
  `host_test`, `run_tests.sh` и Test262 зелёные.
- 2026-12-18 — Проект переименован в **CorvusJS**; имена файлов и CLI-бинарника
  `JScript` (`JScript.lpr`, `./JScript`) сохранены для совместимости, документация
  обновлена без переименования артефактов.

- 2026-12-18 — Реализован этап M59–M61 (ES2015–ES2017 без крупного
  рефакторинга): `0b/0o`, `**`/`**=`, Number/Math/String/Array/Object/
  Symbol/Reflect statics, well-known символы, RegExp `y`, `Map`/`Set`/
  `WeakMap`/`WeakSet` с weak-pruning, `Promise`/`queueMicrotask` с
  per-engine очередью микрозадач. Добавлены `jscollections.pas`,
  `jspromise.pas`, тесты `es6_builtins_1/2`, `collections_es6`,
  `promise_es6`; `gc_test` проверяет weak-pruning. `./compile.sh`,
  `./tests/run_tests.sh` и ES5.1 Test262 зелёные (8087/8087, 15269/15269).
  Backlog крупных возможностей вынесен в `docs/FUTURE_ES_FEATURES.md`.
- 2026-12-18 — Устранены зависания/OOM, найденные при прогоне ES2015 Test262:
  конструкторы коллекций используют adder и IteratorClose, `Promise.all`/
  `race` — `constructor.resolve`/`then` с закрытием итератора, установка
  prototype отклоняет циклы; forEach и `Object.values/entries` безопасны к
  мутации callback-ом/getter-ом; `Array.from` использует ToLength и
  RangeError при length > 2^32-1.
- 2026-12-18 — Полное покрытие реализованных M59–M61 собственными тестами:
  по модулям Number/Math, String, Array, Object/Symbol/Reflect,
  collections, Promise, syntax/RegExp, плюс robustness/coverage и GC
  weak-pruning для WeakMap/WeakSet. По ходу исправлены: `Symbol().description`
  (undefined), `Object.setPrototypeOf` для примитива, `Reflect.defineProperty`
  false вместо TypeError при отказе, отклонение Promise при throwing
  `then`-getter/неитерабельном аргументе all/race, `[object Symbol]`,
  IteratorClose в `Array.from`.
- 2026-12-18 — Реализован первый пакет Roadmap: `??`, `||=`/`&&=`/`??=`,
  numeric separators, optional catch binding, hashbang и optional chaining
  (`?.`/`?.[]`/`?.()`), включая `delete`, private/super, короткое замыкание и
  разрыв скобками. Добавлены `es2019_2021_syntax.js`, `optional_chaining.js`,
  `hashbang.js`; исправлен `delete` свойства null/undefined (TypeError).
  Test262: ES5.1 8087/8087, supported-subset 6707/6707.
- 2026-12-18 — Реализован library-пакет ES2019–ES2026: `globalThis`, Array
  at/findLast/flat/flatMap/toSorted/toReversed/toSpliced/with, Object
  fromEntries/hasOwn/groupBy, Map.groupBy, String trimStart/trimEnd/replaceAll/
  isWellFormed/toWellFormed, `RegExp.escape`, Error.cause/isError/AggregateError,
  Math.f16round/sumPrecise, Promise finally/allSettled/any/withResolvers/try,
  Set methods, JSON superset/well-formed, `String.matchAll`/`Symbol.matchAll`,
  Iterator helpers и глобальный `Iterator`. Добавлен
  `es2019_2026_library.js`.
- 2026-12-18 — Зафиксирован robustness-долг RegExp: рекурсивный
  continuation-матчер может переполнять стек на длинных subject. Этап R-1
  вынесен в чек-лист §19 и §24.5; он требует анализа вариантов и выбора
  быстродействующего решения без ошибок/регрессий (explicit-stack — лишь
  предварительный кандидат), per-engine лимиты глубины/шагов. Реализация
  отложена до завершения roadmap; текущие тесты и benchmark-числа не менялись.
- 2026-12-19 — ASY-4: top-level await в модулях. `EvaluateModule` теперь
  возвращает completion Promise<namespace>; module graph ожидает зависимости,
  поддерживает цикл-edge без ожидания, rejection и host-gated Promise через
  `ProcessDeferred`. Async module entry переиспользует `TJSAsyncContext`;
  pending frame/Promise — GC-корни. Добавлены TLA-сценарии в
  `tests/modules_test.lpr` и edge-тесты ES2019–ES2026. Исправлены
  `Error.cause` при `cause: undefined`, `$<name>` в replace, named
   backreferences, `u`+`v` и invalid `\k`. Test262: ES5.1 8087/8087,
   supported-subset 6707/6707.
- 2026-12-20 — Порядок W3-B зафиксирован: `BIN-4` → `BIN-1` →
  `BIN-6`/`BIN-5`/`BIN-2` → `OBJ-1`/`OBJ-2` → `HOST-4` → `F12` → `BIN-3` →
  `HOST-1`; `HOST-3` — побочный трек. Причина: BigInt меняет primitive-kind до
  typed-array storage, Proxy аудирует internal methods после появления typed
  arrays, `HOST-4` требует отдельной post-GC очереди, F12 собирает clone-контракт
  после новых value kind, Intl ждёт CLDR/решения по размеру бинарника.
- 2026-12-20 — BIN-4: BigInt primitive. Значение — каноническая десятичная
  строка (без динмассивов), `jsbigint.pas` реализует арифметику, сравнения,
  битовые операции, `asIntN/asUintN` и radix-ToString. Добавлены литералы `n`,
  VM-операторы/ToNumeric, BigInt stdlib/wrapper и host `NewBigInt`; Test262
  `built-ins/BigInt` и BigInt-литералы включены. ES5.1 8087/8087,
  ES2015–ES2017 2528/2528 (4944/4944).
- 2026-12-20 — BIN-1: ArrayBuffer/DataView/typed arrays. Добавлен новый
  `jstypedarray.pas`, backing store учитывается в `MemoryLimit`, реализованы 11
  конструкторов (включая BigInt-виды), `%TypedArray%`, indexed access, методы,
  DataView endianness и species. Test262-срез расширен до 4423/4423 файлов
  (8714/8714 запусков); exotic descriptor internals и detached/resizable/
  SharedArrayBuffer исключены до BIN-2/BIN-3.
- 2026-12-20 — BIN-6/BIN-5/BIN-2: base64/hex-методы `Uint8Array`,
  `Float16Array` + DataView Float16, resizable/transferable/detached
  `ArrayBuffer` и auto-length views. Тест `typedarray_es2026`; текущий
  Test262-срез 4442/4442 файлов (8752/8752 запусков).
- 2026-12-20 — OBJ-1/OBJ-2: ядро Proxy. Object/function proxy, все основные
  traps, apply/construct и `Proxy.revocable`; stdlib переведён на virtual
  IsExtensible/PreventExtensions. Тест `proxy_es6`; полная invariant-матрица
  Test262 пока исключена из курируемого среза.

- 2026-12-21 — M12: добавлен `TJSEngine.HasLiveWrapperForObject(TObject)`.
  Выбран безопасный O(N)-скан живых значений `TJSHeap` через виртуальный
  `TJSObject.MatchesHostObject`, а не pointer-check wrapper-а (dangling после
  sweep) и не GC-callback (недетерминированный жизненный цикл). Карантин
  `DebugValueLifetime` в `FValues` не входит; detached wrapper не считается.
  Тесты — `tests/host_test.lpr`, пример — `USER_API_MANUAL.md` §8.3.13.

- 2026-12-21 — W3-0 закрыт. Proxy: исправлены nested-target forwarding,
  partial `[[DefineOwnProperty]]`, invariant-проверки и observable-order
  `Object.assign/entries/values/getOwnPropertyDescriptors`. Typed arrays:
  integer-indexed exotic internals, base64/hex (Stage 4), detached/resizable/
  transfer, `CollectOwnKeys`, `[[Set]]` с receiver и class/super-spread.
  Set methods: GetSetRecord, set-like keys/has order, live mutation,
  symmetricDifference, -0 canonicalization. Promise.try avoids-wrap,
  `%AsyncIteratorPrototype%[@@asyncDispose]`, `Object.prototype.__proto__`,
  String.includes RegExp-check; Map/WeakMap getOrInsert*; включены
  align-detached-buffer/globalThis/proxy-missing-checks/upsert Test262-наборы.
  Test262: ES5.1 8087/8087 (15269/15269),
  supported-subset 6707/6707 (13237/13237). R-1 на тот момент: итеративные
  простые кванторы + per-match RangeError; полная explicit-stack переработка
  оставалась отдельным spike. Позже закрыты R-1a/R-1b по ALG-3 (2026-12-22,
  §24.10.1b).
- 2026-12-21 — HOST-4 закрыт: `WeakRef`/`FinalizationRegistry`.
  `TJSWeakRefObject` хранит target без трассировки и очищает его после mark;
  `TJSFinalizationRegistryObject` ведёт ячейки с слабыми target/token и
  сильным heldValue. `TJSHeap` получил post-sweep очередь
  `TJSFinalizationJob`; движок дренирует её на idle-границе, ошибки cleanup
  попадают в `LastError`. Добавлены `weakref_finalization_es2021.js`,
  проверки в `gc_test`, `built-ins/WeakRef` и
  `built-ins/FinalizationRegistry` в Test262-срезе. Test262: ES5.1
  8087/8087 (15269/15269), supported-subset 6707/6707 (13237/13237).
- 2026-12-21 — F12 закрыт в host-подмножестве: `jsworker.pas` с
  `TJSWorker`/`TJSWorkerManager`, отдельный engine на `TThread`, inbox/outbox
  под критической секцией, `postMessage`/`onmessage`/`close`, structured
  clone с циклами/Map/Set/BigInt/ArrayBuffer/typed arrays и transfer
  ArrayBuffer. Worker event loop крутит `ProcessDeferred`; host вызывает
  `Poll`. Добавлен `tests/workers_test.lpr` (transfer, ошибки, manager и
  несколько worker-ов). Test262 не менялся: ES5.1 8087/8087,
  supported-subset 6707/6707.
- 2026-12-21 — BIN-3 закрыт для fixed-length SharedArrayBuffer: refcounted
  backing store, `Atomics` core, `wait`/`notify`, `waitAsync` через
  per-engine idle pump, sharing между worker-ами. Добавлены
  `sharedarraybuffer_atomics.js` и SAB/Atomics-сценарии в `workers_test`;
  Test262: ES5.1 8087/8087 (15269/15269), supported-subset 6707/6707
  (13237/13237). Growable SAB и immutable ArrayBuffer пока вне среза;
  fixed-length SAB slice/species входят в C1-срез.
- 2026-12-21 — HOST-3 и HOST-1 закрыты: `jsunidata.pas` (NFC/NFD/NFKC/NFKD,
  Unicode 15.0.0) и `jsintl.pas` (NumberFormat/DateTimeFormat/Collator/
  PluralRules, en-US/root). Добавлены `normalize_es6.js`, `intl_es6.js`;
  Test262 normalize-путь включён. Test262: ES5.1 8087/8087, supported-subset
  6707/6707 (13237/13237).
- 2026-12-22 — C0 закрыт: расширен итеративный RegExp-путь на простые
  branchless-группы (`IsSimpleQuantAtom` + `MatchQuantCont`), добавлен
  `regexp_r1_c0.js`; полный explicit-stack в рамках C0 — NO-GO.
- 2026-12-22 — Принят **ALG-3** для R-1 (зафиксирован до реализации):
  Pike VM с тегами на backref-free фрагменте + explicit-stack backtracking
  VM с undo-log/мемоизацией для backrefs. Обоснование: RegExp с backrefs
  NP-полон, поэтому полная гарантия возможна только для регулярного
  подмножества; на NP-фрагменте — per-engine бюджет и перехватываемый
  `RangeError` (как в V8/JSC/PCRE2). План R-1a/R-1b — §24.10.1b.
- 2026-12-22 — R-1a закрыт: explicit-stack VM + undo-log + интернированные
  continuation-снимки + мемоизация `(ContId, state, pos, flags, CountKey)`;
  тесты `regexp_r1_engine`, `regexp_r1_c0`, `budget_test`.
- 2026-12-22 — R-1b закрыт: tagged Pike VM, start-injection для unanchored
  поиска, `poClear`, conservative fallback на R-1a; тест `regexp_r1_pike`,
  fuzz vs R-1a, 10^6 без `RangeError`.
- 2026-12-22 — C1 закрыт: fixed-length SAB `slice`/species,
  `maxByteLength`/`growable`, standalone SAB Test262; `sab_c1`;
  C1-срез на момент закрытия 6680/6680 (13183/13183).
- 2026-12-22 — C2 закрыт: growable SAB (`grow`, `maxByteLength`,
  length-tracking views) и Atomics на growable SAB; `sab_c2`; Test262
  6707/6707 (13237/13237).
- 2026-12-22 — добавлен GUI-пример `ui/` (Lazarus/LCL + SynEdit):
  редактор, Run/Debug, breakpoint-ы, шаги, Call Stack/Locals/Watch,
  подсветка breakpoint/текущей строки, entry pause; Linux и Windows
  cross-build проверены, инструкция `ui/README.md`.
- 2026-12-22 — проверена кросс-сборка под Windows x86_64: CLI
  `JScript_win64.exe` (PE32+ console) и UI `CorvusJSui.exe` (PE32+ GUI).
- 2026-12-22 — принят план host-обёртки `TJSEngineRunner` (ARC §15.83,
  USER_API_MANUAL §8.5): отдельный поток владеет приватным `TJSEngine`,
  `TJSEngine` не получает поток внутри себя; `Poll` + `OnEvent` через
  `TThread.Queue`, результаты `rrText`/`rrClone`/`rrBoth` без передачи
  `TJSValue` между потоками; минимальные правки ядра — atomic-флаги отмены
  и паузы. DAP оценён как отдельный host-адаптер и в ближайшем плане не
  планируется.
- 2026-12-22 — `TJSEngineRunner` реализован (`src/jsenginerunner.pas`):
  отдельный поток, inbox/outbox, `rrText`/`rrClone`/`rrBoth`, `Cancel`/
  `Pause`/debug-команды, модули/top-level await, deferred/таймеры, `OnOutput`;
  atomic-флаги отмены/паузы в `jsvm.pas`/`jsdebug.pas`; тест
  `tests/threaded_runner_test.lpr`. Закрыт §22.2 [ ] 4: добавлены
  `scripts/fuzz_compare.py` (differential против Node), регрессии
  `tests/cases/differential_regressions.js`, проверки `MemoryLimit` с
  deferred/worker в `tests/memory_test.lpr`; попутно исправлены
  `String.prototype.at`, отрицательные границы `Array.prototype.slice` и
  `split` с пустым RegExp/пустым subject.
- 2026-12-22 — решение по Intl: полный CLDR в план не входит. Добавлена
  встроенная `tr-TR` (числа/даты/процент `%42`/TRY `₺`/cardinal plural),
  `TJSEngine.RegisterIntlLocale` + `TJSIntlLocaleParams`/
  `DefaultIntlLocaleParams`, `TJSEngine.IntlDefaultLocale` (per-engine
  fallback exact→language→default→en-US), практические JS-опции
  (`numberingSystem`, `currencyDisplay`, `signDisplay`, `calendar`,
  `hourCycle`, `timeZone`, `usage`, `caseFirst`, `collation`, `numeric`).
  Тесты `intl_tr`, `intl_be`, `intl_options`, `intl_programmatic_test`;
  документация —
  USER_API_MANUAL §7.5.1–7.5.4.
- 2026-12-22 — добавлена встроенная локаль `be-BY`: NBSP-группировка,
  десятичная запятая, `%` с пробелом, `BYN`=`Br`, дата `DD.MM.YYYY`,
  24-часовое время, cardinal one/few/many/other и ordinal few/other;
  генератор `scripts/gen_intl_data.py` обновлён, тест `intl_be.js`.
- 2026-12-23 — post-C closeout Wave 1–3: раздельные parameter/body
  environments, early errors `super`, name inference, named function expression
  binding, `extends null`; iterator destructuring с `IteratorClose`, object rest
  с однократным вычислением ключей, `super` pattern target, `for (using ...)`;
  forward/duplicate named groups и `\q` set-операции. Тесты `wave1_semantics`,
  `wave2_destructuring`, `regexp_wave3_named_groups`, `regexp_v_strings`,
  `regexp_r1_stress`; Test262 7306/7306 (14419/14419).
- 2026-12-23 — W4–W7 и `Array.fromAsync`: residual semantic (direct eval/
  static-field `super`, `DisposableStack`/`AsyncDisposableStack`, strict
  async-dstr, using errors), RegExp simple folding/anchored optimization,
  ephemeron GC + symbol GC, CLI module mode, binary FS, SAB grow accounting,
  `console`/source maps/`HeapSnapshotJSON`, Intl plural/collation/
  `currencyDisplay:"name"`, inherited-property IC/shape epoch и direct-stack
  call fast path. Полный `run_tests.sh`, ES5.1 Test262 8087/8087 (15269/15269)
  и ES2015–ES2026 7306/7306 (14419/14419) зелёные.
- 2026-12-23 — post-C perf-этапы 1–4: dense fast-path Array methods,
  tombstones+MRU в `TJSPropertyMap`, лёгкий `TJSRegExpResult`, superinstructions
  `opGetThisProp`/`opGetSlotProp`/`opGetSlotPropDyn`. Полный `run_tests.sh`,
  ES5 8087/8087 и ES2015–ES2026 7306/7306 зелёные; OrderBook ES5 median
  8472 ticks/sec; opcode-профиль 52 955 762 → 47 492 184 инструкций.
- 2026-12-23 — синхронизированы документы post-C: R-1a/R-1b считаются
  закрытыми по ALG-3, удалены устаревшие «следующий C1»/«R-1 deferred»,
  добавлена каноническая матрица `Closed`/`Accepted debt`/`Out of scope`
  (§24.10). Stage D не является следующим незаблокированным треком;
  незаблокированный остаток — post-C стабилизация.
- 2026-12-24 — по результатам аудита `bugs/` (`F-01`…`F-36`, 8500 упавших
  прогонов исторического полного прогона) принят план устранения
  `docs/TEST262_REMEDIATION_PLAN.md`: P0 — триаж 82 крашей и 14 process-ошибок
  даты; P1 — `regexp-modifiers`, полные артефакты/ключи отчёта, timeout,
  parse-error и Annex B `known-failure`; P2 — module-goal harness и единая
  терминология исключений; P3 — out-of-scope и синхронизация документации.
  Полный Test262 с `$262`-harness **не пройден**; по завершении плана отчёт
  формируется только с полным комплектом артефактов.
- 2026-12-24 — закрыт `R-03` (`regexp-modifiers`, `F-01`): исправлены early
  errors inline-модификаторов в литералах (`jslexer`) и `RegExp(...)`,
  изоляция модификаторов от внешних флагов конструктора и динамическое
  word-множество для `\b`/`\B`/`\w`/`\W`/`[\W]` при `i`. Срез
  `--feature regexp-modifiers`: было 34 assertion-падения на 100 файлах,
  стало 0 падений на 230 файлах / 460 запусков; `run_tests.sh` и ES5.1
  Test262 (8087/8087, 15269/15269) зелёные. Добавлена регрессия
  `tests/cases/regexp_modifiers.js`.
- 2026-12-24 — закрыт `R-08` (module-goal harness, `F-02`/`F-03`/`F-06`–`F-08`):
  module-goal smoke `--flag module --limit 100` — 32 падения устранены
  (escaped-ключевые слова и `await` как binding в module, `export * as`,
  строковые `ModuleExportName` и unpaired surrogate, `new.target`/дубликаты
  меток, name inference anonymous default export, `import.meta`/dynamic
  `import()` rejection вместо синхронного throw, module duplicate
  declarations, `using` в module top-level, `class extends` call expression,
  namespace `Symbol.toStringTag`/`defineProperty`/`delete`/`set`,
  `Object.keys`/`for-in` live bindings, DFS/TLA ordering и CycleRoot).
  Итог: smoke 79/79 passed, 0 failed; полный `--flag module` — 712/712
  запусков passed, 0 failed, 131 excluded (11 `host-required`, 120
  `feature-not-implemented`). `arbitrary-module-namespace-names` и
  `export-star-as-namespace-from-module` добавлены в `SUPPORTED_FEATURES`.
  `run_tests.sh`, ES5.1 (8087/8087, 15269/15269) и curated ES2015–ES2026
  (7306/7306, 14419/14419) зелёные; `modules_test` зелёный.

- 2026-12-24 — закрыты `R-01` и `R-02` (`docs/TEST262_REMEDIATION_PLAN.md`).
  `R-01`: из артефактов полного прогона извлечены все 82
  краш-прогона (44 файла: 68 `Access violation` + 14 `exit -11`), сгруппированы
  по подсистемам: RegExp symbol-methods (`@@match/@@replace/@@search/@@split`,
  29 файлов), nil-`AArgs` в native/VM-контракте (2), `opInstanceOf` затирал
  общий `Handled` (1), re-entrant iterator helper (3), TCO для shadowed `eval`
  (4), JSON stringify/parse при мутации свойств/Proxy (2), inline finally/
  IteratorClose suppression (1), Proxy `ToPrimitive` receiver и рекурсия (1),
  отсутствие перехватываемого stack-limit (1). Исправления: валидация receiver
  и undefined-аргумента в `jsregex.SymbolStringCallback`; нормализация
  `AArgs=nil` через `FEmptyArgs` в `TJSVM.CallFunction`; отдельный флаг
  `opInstanceOf`; `Executing` у `TJSIteratorHelper`; `opTailCall` различает
  встроенный `%eval%` и обычный tail call (компилятор больше не запрещает
  TCO для идентификатора `eval`); снимок ключей в JSON stringify/parse-reviver;
  опкоды `opPushTrySuppress/opPushLoopSuppress/opSetSuppressHigh/opPopSuppress`
  с PC-областью действия (исключение из inline-finally/IteratorClose не
  перехватывается тем же `try`, но ловится внешним); `TJSProxy.DefaultValue`
  использует `inherited` (receiver = proxy); предел `JSMaxCallDepth = 2000`
  с `RangeError: Maximum call stack size exceeded` (включая fast-path `opCall`);
  заодно исправлен `opRenewLexScope` (не перезаписывает `EnvStack` — устранены
  квадратичная деградация и утечка цепочки окружений в вложенных `for (let)`).
  Точечный перегон `run_full.py --only` по всем 44 crash-файлам: 0 `crash`
  (оставшиеся 45 assertion-прогонов — семантические `known-failure`, не
  падения процесса). `R-02`: 14 process-ошибок `Invalid date/timestamp`
  (7 файлов) — `jsdate.pas` переведён на Double-арифметику компонентов,
  большие/отрицательные дни не конвертируются через FPC `DateUtils` при
  выходе за безопасный диапазон (год 0001 и huge day), `Date.UTC` проходит
  `TimeClip`, исправлен знак локального смещения в `MsToCivilParts`; все
  7 файлов / 14 запусков проходят. Добавлены регрессии
  `tests/cases/r01_crash_regressions.js`, `tests/cases/r02_date_overflow.js`.
  Проверки: `./tests/run_tests.sh` зелёный; ES5.1 Test262 8087/8087
  (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419). Полный
  Test262 в этой сессии **не запускался**; финальная проверка полного
  прогона остаётся этапом 5 плана `R-04`/`R-12`.
- 2026-12-24 — `R-07`, первый (крупнейший actionable) кластер:
  `RangeError: regular expression too complex` в
  `regexp-unicode-property-escapes`/generated property tests (588 runs / 294
  файла: 582 property-escapes + 6 CharacterClassEscapes). Причина: R-1a
  создавал `choice` + continuation-снимок + кадр на каждый повтор
  квантификатора; на subject-ах ~1–2.2 млн UTF-16 units упирались в
  `RegExpStackLimit = 1e6` (и лишние шаги бюджета). Исправление в общем виде:
  в `jsregex.ExecProgram` квантификаторы над простыми атомами
  (`rnChar/rnAny/rnClass/rnProperty`) сканируются линейно с одной точкой
  возврата `ccSimpleQuant` и компактным списком позиций (backtracking
  greedy/lazy без per-character choices/continuations); для шаблонов
  `^<simple atom><quantifier>$` Pike не строится — используется линейный
  R-1a путь. Точечный перегон всех 294 файлов (588 запусков): 0
  `regular expression too complex`; 578/588 прошли в пределах timeout 10s,
  оставшиеся 10 (8 файлов) прошли при timeout 25s из-за фоновой нагрузки
  хоста (сами тесты ~5s, доминирует buildString). Регрессия:
  `tests/cases/regexp_large_quantifier.js` (+`.expected`). `run_tests.sh`
  зелёный; ES5.1 8087/8087 (15269/15269); curated ES2015–ES2026 7306/7306
  (14419/14419) при `--timeout 60` (default timeout 40 на загруженном хосте
  даёт 6 timeout на прежних тяжёлых `TypedArray/copyWithin/*detached*`,
  не связанных с RegExp). Также синхронизирован `tests/modules_test.lpr`:
  анонимный default export имеет `name === "default"` (R-08), ожидание
  обновлено с `*default*` на `default`. Полный Test262 не запускался.
- 2026-12-24 — ленивое разрешение неизвестных идентификаторов
  (`OnResolveUnknownIdentifier`, §15.2.1): публичный тип
  `TJSResolveUnknownIdentifierEvent = function(AEngine: TJSEngine; const
  AName: UnicodeString; out AValue: TJSValue): Boolean of object` и свойство
  `TJSEngine.OnResolveUnknownIdentifier`. Выбранные варианты: отсутствие
  идентификатора даёт обычный `ReferenceError` (`typeof` — `'undefined'`,
  хук вызывается); успешный результат материализуется как собственное
  свойство глобального объекта с `writable/enumerable/configurable = true`
  (существующее свойство, созданное callback-ом, не перезаписывается;
  non-extensible глобал значение не кэширует); контракт `Boolean + out
  TJSValue` с контекстом `TJSEngine`; `nil` при `True` трактуется как
  `undefined`; отрицательный результат и чистая запись хук не вызывают;
  `with`/TDZ/`globalThis.name`/`delete`/debug-инспекция также не вызывают;
  dynamic-scope `TJSNameReference` обновляется на глобальное окружение
  (`RefGlobalEnv`). Внутри `TJSHeap` — callback без зависимости от
  `jsengine`, флаг реентрантности и `TryResolveUnknownIdentifier`. Тест
  `tests/lazy_identifier_test.lpr`; руководство — `docs/USER_API_MANUAL.md`
  §13.
- 2026-12-24 — `R-07`, actionable UCD aliases `Bidi_M`/`Bidi_Mirrored` и
  `CWKCF`/`Changes_When_NFKC_Casefolded`: `scripts/gen_unicode_regex.py`
  теперь читает `Bidi_Mirrored` из `extracted/DerivedBinaryProperties.txt` и
  `Changes_When_NFKC_Casefolded` из `DerivedNormalizationProps.txt` (только
  разрешённые ES-имена); `src/jsunicode.pas` перегенерирован (4 новых
  set/alias: `Bidi_M`, `Bidi_Mirrored`, `CWKCF`,
  `Changes_When_NFKC_Casefolded`). Регрессия:
  `tests/cases/regexp_property_aliases.js`. Точечный прогон
  `--feature regexp-unicode-property-escapes`: 681 файл / 1362 запуска —
  588 passed, 692 known-failure, 76 parse-error, 6 timeout, 0 crash;
  `Bidi_Mirrored.js` и `Changes_When_NFKC_Casefolded.js` больше не
  `invalid property escape`, а падают только на assertion для новых
  codepoint-ов Unicode v17 (documented debt); оставшиеся parse-error —
  emoji string properties и новые `Script=*` v17 (documented). Полный
  Test262 после этого микро-кластера не перезапускался (артефакты 17:54 —
  до него: 76316 passed, 425 parse-error); `run_tests.sh`, ES5.1
  8087/8087 (15269/15269), curated ES2015–ES2026 7306/7306 (14419/14419)
  зелёные.
- 2026-12-24 — `R-07/global-lexical-env`: top-level lexical bindings
  (`let`/`const`/`class`) Script-goal теперь живут в постоянном global lexical
  environment (declarative-часть `FGlobalEnv`), а не в одноразовом дочернем
  окружении: `jscompiler.CompileProgram` для script-goal эмитит
  `opDeclareLet/Const` напрямую (без `opPushLexScope`/`opPopScope`), eval и
  module сохраняют прежние правила; `TJSEnv.HasOwnLexicalBinding*` и проверки
  конфликтов global lexical/var/eval добавлены; изоляция между `TJSEngine`
  сохранена (per-engine `FGlobalEnv`). Регрессии:
  `tests/cases/global_lexical_env.js` и `tests/global_lexical_env_test.lpr`
  (последовательные `Evaluate`, symbol/function bindings, eval strict/non-strict,
  redeclaration, два engine). Точечный прогон всех 364 файлов (728 runs),
  ранее падавших с `ReferenceError: ... is not defined` из harness-include
  (`ctors`/`floatCtors`, `testExtendedCharacterClass`,
  `assertToStringOrNativeFunction`, `assertNativeFunction`,
  `ONE_MINUS_EPSILON`/`ONE_PLUS_EPSILON`, `WellKnownIntrinsicObjects`):
  было 728 failed runtime → стало 632 passed, 96 failed (30 known-failure,
  66 parse-error documented UCD/emoji). В разрезе кластеров:
  `class` 654 → 652 (proxy-class 2/2 теперь pass);
  `resizable-arraybuffer` 384 → 26 (358 из 374 бывших ReferenceError прошли,
  16 вскрыли семантические lastIndexOf/toLocaleString/freeze/seal/
  preventExtensions/TypedArray.set); `regexp-unicode-property-escapes`
  known-failure 688 → 568 (из 120 ReferenceError 54 pass, 66 стали
  documented parse-error emoji/strings); `regexp-v-flag` 320 → 170.
  `run_tests.sh`, ES5.1 8087/8087 (15269/15269), curated ES2015–ES2026
  7306/7306 (14419/14419) зелёные (`--timeout 60` на загруженном хосте).
  Полный Test262 после фикса не запускался.
- 2026-12-24 — `R-07/derived-constructor (Iterator constructible)`:
  `FIteratorCtor` и `FAsyncIteratorCtor` в `jsstdlib.pas` теперь
  `IsConstructor := True`; `IteratorConstructor`/`AsyncIteratorConstructor`
  абстрактные: вызов без `new` или с `NewTarget === Iterator`/`AsyncIterator`
  даёт `TypeError`, subclassing (`class X extends Iterator {}`) работает и
  возвращает `this` (включая явный `super()`). Регрессия:
  `tests/cases/iterator_constructor.js` (+ `.expected`). Точечный прогон
  derived-constructor (200 файлов / 400 runs, `iterator-helpers` + `class
  extends Iterator`): **208 passed**, 172 остались known-failure (другие
  семантики iterator helpers), 20 стали timeout (10 файлов
  `get-next-method-only-once`/`exhaustion-does-not-call-return`: helper
  заново получает `next`/свежий генератор — отдельный баг, не constructibility).
  `staging/sm/class/superCallOrder.js` (2 runs) — отдельный корень, не
  трогали. `run_tests.sh`, ES5.1 8087/8087 (15269/15269), curated
  ES2015–ES2026 7306/7306 (14419/14419) зелёные. Полный Test262 не запускался.
- 2026-12-24 — `R-07/iterator-helpers hang (20 timeout)`: sync iterator
  helpers и consumers (`toArray`/`forEach`/`some`/`every`/`find`/`reduce`)
  переведены на `GetIteratorDirect`-семантику: `next` читается один раз при
  создании helper/consumer (`TJSIteratorHelper.SourceNext`/`InnerNext`,
  `StepCachedIterator`), а не на каждом шаге через `IteratorStepValue`;
  `IteratorHelperMethod` больше не проверяет callable `next` заранее —
  `TypeError` возникает на первом `next()` helper-а. Это устраняет hang на
  итераторах с getter `next`, возвращающим новый генератор, и
  `this-non-callable-next`. Регрессия:
  `tests/cases/iterator_helpers_cached_next.js`. Точечный прогон 400 runs
  derived-constructor: 248 passed, 152 known-failure, 0 timeout (было
  208/172/20). `--feature iterator-helpers` (571 файл / 1142 запуска):
  884 passed, 258 known-failure, 0 timeout, 0 crash (было 522 known-failure
  в полном прогоне до derived/cache фиксов). `run_tests.sh`, ES5.1
  8087/8087 (15269/15269), curated ES2015–ES2026 7306/7306 (14419/14419)
  зелёные. Полный Test262 не запускался.
- 2026-12-24 — `R-07/iterator-helpers validation order + close on validation
  failure`: `IteratorHelperMethod` теперь валидирует callback/ToNumber(limit)
  и RangeError (NaN, >Number.MAX_SAFE_INTEGER, negative) ДО `GetIteratorDirect`
  и при ошибке валидации вызывает `CloseIteratorQuiet` (IteratorClose без
  чтения `next`); `IteratorConsumeMethod` валидирует callback до чтения
  `next`; `take/drop` limit проверяет Infinity/NaN/>MAX_SAFE/negative.
  Дополнительно реализована семантика object-literal `__proto__: value`
  (Annex B/ES2015: parser `IsProtoSetter`, `opSetObjectProto`, только object/
  null) — она была нужна для 10 файлов validation-close. Также закрыты
  Helper completed state (H.Done при abrupt, `.return()` на helper-прототипе,
  IteratorClose на callback throw/inner step, take exhaustion close),
  flatMap `GetIteratorFlattenable` (iterator fallback, reject primitives),
  drop без чтения value пропускаемых результатов. Регрессии:
  `tests/cases/iterator_helpers_validation.js`,
  `tests/cases/iterator_helpers_cached_next.js`. Проверки: `run_tests.sh`
  зелёный; ES5.1 8087/8087 (15269/15269); curated ES2015–ES2026 7306/7306
  (14419/14419) при `--timeout 60`. `--feature iterator-helpers`: 920→940
  passed (validation+proto), затем 940→1028 passed / 114 known-failure,
  0 timeout, 0 crash (571 файл / 1142 запуска; из 114: 34 Iterator.from,
  8 descriptor/accessor, 8 built-in @@toStringTag cross-feature, остальные —
  IteratorClose/abrupt/proxy/drop semantics). Полный Test262 не запускался.
- 2026-12-25 — `R-07/Iterator.from + WrapForValidIterator +
  GetIteratorFlattenable`: реализован `GetIteratorFlattenable(obj,
  primitiveHandling)` (primitive String разрешён только через
  `iterate-string-primitives`; null/undefined `@@iterator` — fallback на сам
  объект; не-callable `@@iterator` и не-объектный результат — TypeError;
  `next` читается один раз), `GetValueProperty`/`TJSVM.GetPropertyValue`
  передают primitive String getter-у через `GetWithReceiver` (receiver
  остаётся string, а не boxed object), а `Array.from` проверяет
  `@@iterator` и у примитивов. `Iterator.from` возвращает сам iterator, если
  `OrdinaryHasInstance(%Iterator%, iterator)` (обход прототипа через
  `GetPrototypeForTraversal`, включая Proxy trap), иначе создаёт
  `TJSWrapForValidIterator` с `%WrapForValidIteratorPrototype%` (наследует
  `%IteratorPrototype%`): `next` вызывает закэшированный `next` с 0 args и
  возвращает сырой результат; `return` динамически читает
  `GetMethod(iterator, "return")`, при отсутствии даёт
  `{done:true, value:undefined}`, иначе возвращает сырой результат вызова
  с 0 args. Дополнительно в том же срезе: `Error`/NativeError используют
  `newTarget.prototype` (работает `class X extends Error`), потребители
  `forEach`/`every`/`some`/`find`/`reduce` делают IfAbruptCloseIterator с
  сохранением исходной ошибки, `Iterator.prototype.constructor` и
  `@@toStringTag` реализованы accessor-свойствами через
  `SetterThatIgnoresPrototypeProperties`, `Object.prototype.toString`
  вычисляет builtinTag по внутренним слотам (non-string tag игнорируется;
  Math/JSON получили `@@toStringTag`), а `ToPropertyDescriptor` читает поля
  в спековом порядке (proxy-наблюдатели). Регрессии:
  `tests/cases/iterator_from.js`, `iterator_helpers_close.js`,
  `iterator_prototype_accessors.js`, `error_subclass.js`. Проверки:
  `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`.
  `--feature iterator-helpers`: 1028/114 → **1142 passed / 0 failed**
  (571 файл / 1142 запуска, 0 timeout, 0 crash;
  `tmp/repro/iter_helpers_feature10.*`). Полный Test262 не запускался.
- 2026-12-25 — `R-07/dynamic-import triage (537 known-failure runs / 279
  files)`: свежий targeted-прогон `--feature dynamic-import` (FPC 3.2.2,
  Test262 `e4a5a93b463b02653ce963c58c9fabbfaec528d3`,
  `tmp/repro/dynamic_import_feature.*`): 593 passed, 537 known-failure,
  46 parse-error, 0 timeout, 0 crash; 381 excluded `feature-not-implemented`.
  Сырой top: 202 `module not found: ./mo...` (module-code_FIXTURE), 76
  `./ev...`, 74 `./dy...`, 70 `Test262Error Expected...`, 40
  `negative-wrong-type:SyntaxError`, далее хвост по `./em`, `./2n`, `./ge` и
  одиночным сообщениям. Проверенный partition (сумма 537):
  1. **483 runs / 251 файл** — non-module `--test262-harness` runner/CLI:
     `RunTest262File` (`JScript.lpr:137`) не устанавливает
     `OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta` (в отличие от
     `RunTest262ModuleFile`), а `run_full.py:298-326` копирует тест в
     `tests/.test262_tmp`; относительные `./*_FIXTURE.js` остаются в каталоге
     Test262. Все 483 flags `async` (не `module`), fixtures существуют
     относительно исходного теста; сюда входят 409 `module not found`, 64
     `catch/*eval-rqstd-abrupt*`, 4 `for-await-resolution-and-error*`, 2
     `import-errored-module`, 2 `import-fulfilled-member-of-errored-cycle`, 2
     `top-level-await/dynamic-import-of-waiting-module`. **actionable
     (runner/CLI), M**; после включения loader возможны остаточные
     семантические ошибки.
  2. **40 runs / 21 файл** — parser: `ParseNewExpression`
     (`jsparser.pas:3744-3754`) проверяет только
     `Callee.Kind = nkImportExpression`; в `new import('').prop` member-chain
     даёт `nkMemberExpression`, поэтому невалидный ImportCall в new-callee
     пропускается. **actionable, S**.
  3. **14 runs / 7 файлов** — dynamic import options/import attributes:
     `RunDynamicImportJob` (`jsmodules.pas:2385-2410`) обрабатывает options в
     микрозадаче, считает `null` отсутствием options, читает только
     `.with.type` через `Get` (вместо синхронного EvaluateImportCall +
     EnumerableOwnPropertyNames) и не проверяет все ключи/значения;
     `DynamicImport` (`jsmodules.pas:2512-2547`) откладывает options.
     **actionable, M**.
  Вне 537: **46 parse-error / 24 файла** — 44 trailing-comma-second (23
  файла: `ParsePrimaryExpression` не принимает запятую после второго
  аргумента import) и 2 `in` в for-init (1 файл: `FInAllowed=False`
  протекает в import args, хотя грамматика требует `+In`). Полный Test262 не
  запускался; фиксы не начинались.
- 2026-12-25 — `R-07/dynamic-import runner fix + parser/parse-error
  closeout`: non-module Test262 harness теперь ставит local file-loader
  (`OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta`) и исполняет исходник
  через `Evaluate` с referrer-ом исходного Test262-теста (`RunTest262File`,
  optional 4-й CLI-аргумент referrer; `run_full.py` передаёт
  `str(test_path)`), а `jscompiler.pas:1922` выставляет
  `ModuleSpecifier := FSourceName` и для script-кода (иначе относительный
  dynamic import резолвился от cwd). Parser-фиксы: `HasUnparenthesizedImportCall`
  отклоняет `new import(...).member`; аргументы import временно получают
  `FInAllowed := True` (грамматический `+In`) и допускают trailing comma после
  второго аргумента. Регрессия: `tests/cases/dynamic_import_syntax.js`.
  Минимальный репро `assignment-expression/additive-expr.js`: до —
  `module not found: ./module-code_FIXTURE.js` (2/2 fail), после — 2/2 pass.
  Module-goal: 712/712. `--feature dynamic-import`: 593 pass / 537 known /
  46 parse-error → после runner fix 1070 / 60 / 46 → после parser fix
  **1156 pass / 20 known-failure / 0 parse-error / 0 timeout / 0 crash**
  (630 файлов / 1176 запусков, 381 excluded;
  `tmp/repro/dynamic_import_parser.*`). Остаток 20 / 10 файлов:
  14 options/7 (import attributes — не исправлено), 2
  `for-await-resolution-and-error-agen-yield` (значение `yield import(...)` в
  async generator не разворачивается/не await-ится до результата next),
  2 `import-fulfilled-member-of-errored-cycle` (ошибка evaluation
  cycle-root не пробрасывается при последующем импорте C), 2
  `usage-from-eval` (direct eval компилируется с sourceName `<eval>`, поэтому
  dynamic import резолвится от cwd). Проверки: `run_tests.sh` зелёный; ES5.1
  8087/8087 (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419) при
  `--timeout 60`. Полный Test262 не запускался.
- 2026-12-25 — `R-07/dynamic-import closeout (0 known-failure)`:
  options/import attributes перенесены из микрозадачи в синхронный
  `DynamicImport`/`ParseDynamicImportOptions` (`jsmodules.pas`): `undefined`
  — отсутствие options, `null` и прочие primitive отклоняют Promise
  `TypeError`; `Get(options, "with")` и `EnumerableOwnPropertyNames`
  (собственные enumerable string-ключи, один descriptor на ключ) выполняются
  синхронно, все значения обязаны быть строками, ошибки getter/ownKeys
  отклоняют Promise исходным thrown value; `TJSImportJob.ModuleType`
  хранит вычисленный тип. Direct eval сохраняет sourceName `<eval>`, но
  наследует `ModuleSpecifier` вызывающего скрипта/модуля (`TJSCompiler`
  optional `AModuleReferrer`, `EvalInEnvEx`/`DirectEval`), поэтому
  dynamic import из eval резолвится от referrer-а. Async generator yield
  теперь await-ит значение (`TJSAsyncGenerator.AwaitingYield`,
  `StartAsyncGeneratorYieldAwait`), rejected yield возобновляет throw в точке
  yield. `StartEvaluation` для `jmsEvaluated`-члена errored-цикла переходит к
  `CycleRoot` и отклоняется его `EvalErrorValue`. Регрессия:
  `tests/cases/dynamic_import_options.js`. Проверки: `--feature
  dynamic-import` **1176/1176 pass** (630 файлов / 1176 запусков, 0 known,
  0 parse-error, 0 timeout, 0 crash; `tmp/repro/dynamic_import_zero.*`);
  7 option-файлов по `--only`: 14/14 pass; module-goal 712/712;
  `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`. Milestone:
  iterator-helpers 0, module-goal 0, dynamic-import 0, regexp-modifiers
  460/460 runs. Полный Test262 не запускался.
- 2026-12-25 — `R-07/class re-triage (fresh --feature class)`: 4842 файла /
  9538 запусков: 8746 passed, **614 known-failure / 307 файлов**, **178
  parse-error / 89 файлов**, 0 timeout, 0 crash, 77 excluded. Class-only
  partition совпадает с rep7: **602 runs / 301 файл** (20 подпричин:
  ContainsArguments 120/60, Expected TypeError 112/56, дубликаты private
  names 56/28, прочие syntax early errors 48/24, special/static method names
  44/22, property order/own keys 40/20, escaped keywords 32/16, Expected
  SyntaxError 24/12, private token escapes 20/10, static private ctor 20/10,
  invalid ident escapes 16/8, Expected Test262Error 14/7, ASI fields 12/6,
  прочие assertion 10/5, private getter/setter 8/4, private/super access 8/4,
  static field propname 8/4, heritage arrow/array 4/2, private field
  destructuring 4/2, private brand/eval order 2/1). Cross-feature остаток
  12/6: String.replaceAll 4/2, using name inference 4/2, Object subclass
  2/1, destructuring pattern 2/1; derived-constructor 38/19 и
  global-lexical proxy-class 2/1 ушли. `class extends Error` на class-feature
  known-failure счётчик не изменил. Parse-error 178/89 — отдельная категория
  (R-05/R-06): new.target context 24, private name #m undefined 24,
  reserved word strict 32, expected property name 20 и др. Полный Test262 не
  запускался.
- 2026-12-25 — `R-07/class ContainsArguments` (120 field-initializer runs +
  24 direct-eval runs = 144): добавлена `JSHasArguments` в `jsast.pas`
  (IdentifierReference `arguments`; обычные function forms — граница, arrow
  и computed class keys/field initializers обходятся; binding-имена не
  считаются); `ParseClassElement` проверяет field initializer (public/
  private/static) и static block; computed field key не проверяется
  (`arguments` в ключе допустим). В `TJSFunctionProto`/`TJSCompiler` добавлен
  `InClassFieldInitializer`, который наследуется только arrow-функциями;
  `DirectEval` передаёт контекст в `EvalInEnvEx`, где direct eval в field/
  static initializer отклоняется SyntaxError при `JSHasArguments`. Регрессия:
  `tests/cases/class_field_arguments.js`. `--feature class`: 614 / 307
  known-failure → **470 / 235** (`class-only 458/229`, cross 12/6),
  parse-error 178/89 без изменений, 0 timeout/crash
  (`tmp/repro/class_after_contains.*`). Overlap parse-error 178/89 с
  class known-failure по файлам = 0; по областям: escaped/ASI class
  fields/methods 84/42 (да), escaped reserved-word method names 32/16 (да),
  private names environment 32/16 (да), new.target direct eval 24/12 (да,
  sibling ContainsArguments в Additional Early Error Rules for Eval Inside
  Initializer), delete super property 6/3 (да, super property/early errors).
  Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419). Полный Test262 не запускался.
- 2026-12-25 — `R-07/class Expected TypeError closeout`: закрыты все 112/56
  Expected TypeError runs; `--feature class`: 470/235 known-failure →
  **340/170** (исправлено 130/65: 112 Expected TypeError, 14 computed-name
  coercion, 2 private runtime, 2 assertion), parse-error 178/89 → **170/85**
  (4 файла private names в computed properties), 0 timeout/crash, 9028
  passed (`tmp/repro/class_after_typeerror_final.*`). Реализовано:
  runtime-префикс private-имён на каждую оценку класса (`opNewPrivatePrefix`)
  и скрытые lexical-переменные ключей/brand; computed property names
  вычисляются в порядке объявления после heritage и один раз через
  `ToPropertyKey`; private field/method/accessor определяются раздельными
  операциями (`opPrivateFieldAdd`, `opPrivateMethodDefine`/`GetterDefine`/
  `SetterDefine`); `EmitPrivateGet/Put` выбирают field/method/accessor
  семантику по `PrivateKind`; private get/put/access проверяют brand,
  отклоняют proxy, отсутствие getter/setter, запись в method и дубликаты;
  `opInitClass` проверяет `IsConstructor(superclass)` до prototype lookup;
  default derived constructor инициализирует поля на объекте, возвращённом
  `super()`. Class constructor `prototype` стал non-writable
  (`MakeConstructor(F,false)`). `TJSStdlib.MarkRoots` добавил GC-корни
  внутренних iterator-helper/wrapper/async-helper/disposable-прототипов
  (исправлен реальный root-дефект, проявлявшийся в `sab_w5_test`).
  Регрессия: `tests/cases/class_evaluation_errors.js` (+ `.expected`);
  `async_generator.expected` приведён к spec/Node-порядку после прежнего
  await-yield фикса; `modules_test` ожидает script referrer = source name.
  Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`. Полный Test262 не
  запускался. Следующий шаг — parser early errors consolidated (~346).
- 2026-12-25 — `R-07/parser cluster 1a (escapes)` закрыт: `--feature class`
  340/170 → **200/138** (known-failure 140 runs / 70 файлов исправлено;
  parse-error 32 runs / 16 файлов); 0 timeout/crash, 9200 passed
  (`tmp/repro/class_parser1a_final.*`). `jslexer.pas`: `#` больше не
  IdentifierStart; literal `#` обрабатывается как начало PrivateName, а
  escaped `\u0023` и ZWJ/ZWNJ в IdentifierStart отклоняются; escapes
  проверяются по `ID_Start`/`ID_Continue` из jsunicode (ZWNJ/ZWJ разрешены
  только в part; unassigned в UCD 15.1 code points допускаются для
  Unicode 16/17). `jsparser.pas`/`jsast.pas`: `TJSFunctionNode.IsMethod`
  исключает property-name методы/аксессоры из strict-проверки имени
  (escaped reserved-word method names разрешены); early errors:
  non-static constructor не может быть async/generator/get/set, static
  element не может быть `prototype`, private name не может быть
  `#constructor`, static field не может быть `constructor`/`prototype`.
  Побочно закрыты private whitespace/escaped `#`/static private constructor
  и static field propname early errors. Регрессия:
  `tests/cases/class_parser_escapes.js` (+ `.expected`). Проверки:
  `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`. Полный Test262
  не запускался. P1 audit MarkRoots выполнен в записи от 2026-12-25 ниже.
- 2026-12-25 — `MarkRoots P1 закрыт`: добавлены `TJSCollections.MarkRoots`
  (FMapPrototype/FSetPrototype/FWeakMapPrototype/FWeakSetPrototype),
  `TJSIntlSupport.MarkRoots` (NumberFormat/DateTimeFormat/Collator/
  PluralRules prototypes), `TJSTypedArrays.MarkRoots` (ArrayBuffer/
  SharedArrayBuffer/DataView/TypedArray prototypes, TypedArray ctor и
  FPrototypes/FConstructors); вызовы добавлены в `TJSEngine.MarkExtraRoots`.
  Регрессия в `tests/gc_test.lpr`: удаление глобалов Map/Set/WeakMap/WeakSet/
  Intl/SharedArrayBuffer + CollectGarbage, затем Map.groupBy/Intl/SAB.
  `sab_w5_test` зелёный. Дальше — parser 1b.
- 2026-12-25 — `R-07/parser cluster 1b (ASI/escaped fields)` закрыт:
  `--feature class` 200/138 → **124/62** (known-failure 76 runs / 38 файлов,
  parse-error 76/38; всего 152 runs / 76 файлов), 0 timeout/crash, 9352
  passed (`tmp/repro/class_parser1b.*`). `jsparser.pas`: contextual
  `static`/`get`/`set` не срабатывают при `HasEscape`; `get`/`set` —
  аксессор только перед ClassElementName (иначе поле/метод, включая
  `get\n*a(){}`); class field требует `;`, `}` или newline-before
  (ASI-ошибки same-line). Регрессия: `tests/cases/class_parser_asi_fields.js`
  (+ `.expected`). Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087
  (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419) при
  `--timeout 60`. Полный Test262 не запускался. Остаток parser: 84
  negative-wrong-type + 62 parse-error (duplicates private names 56,
  new.target eval 24, private direct-eval visibility 24, private names/
  object early errors 12, static field semantics 8, private/super 8,
  super property 6, heritage array 4, private field destructuring 4).

- 2026-12-25 — `R-07/class remainder closed`: `--feature class` **124/62 →
  0/0**, **4842/4842 файлов, 9538/9538 runs passed**, 77 excluded (62
  feature-not-implemented + 15 host-required), 0 known/parse/timeout/crash
  (`tmp/repro/class_closed.*`). Milestone: **class 0, iterator-helpers 0,
  module-goal 0, dynamic-import 0, regexp-modifiers 230/230**. Закрыты:
  duplicate private names; new.target/direct-eval и private mappings с
  видами (field/method/accessor); private direct-eval visibility; private
  names в object literal/binding patterns; private/super access; heritage
  arrow; `static`/ASI class fields; public field DefineOwnProperty (включая
  frozen/super setter/static computed `prototype`); computed Symbol keys;
  super property null-proto/uninitialized-this и `delete super.x`
  (ReferenceError); proxy private fields/accessors/methods через direct
  property map; `__lookupGetter__`/`__lookupSetter__`; Object subclass
  constructor arg; using/await-using class name inference; RegExp subclass
  prototype и `Symbol.replace`/replaceAll flags/`$)` literal; parenthesized
  arrow patterns vs destructuring early errors. Регрессия:
  `tests/cases/class_remainder.js` (+ `.expected`).
- 2026-12-25 — `timeout investigation (rep4 76 → current 56)`: исторический
  полный отчёт был перезаписан последующими точечными прогонами;
  использован свежий полный артефакт (56 timeout = 76 rep4 − 20
  iterator-helpers hang, закрытых ранее). 28 файлов
  / 56 runs проверены при `--timeout 60`: 7 файлов / 14 runs закрыты
  исправлениями (Array concat overflow → 4.1s; 3× RegExp
  CharacterClassEscapes → ~11s; String/replace-math → 8.9s; TypedArray
  sort_large_countingsort → 47.5s; WeakMap deep chain → pass); 11 файлов /
  22 runs прошли/known-failure (<60, slow/false: copyWithin detached 3,
  decodeURI 2, Date dst 1/8, JSON mega-array, unicode-class-braced known,
  TypedArray element-setting/sort_modifications, regress-610026); остаются
  10 файлов / 20 runs slow-heavy (3 property-escapes generated Unicode17 —
  2 known-failure ~56s, Unified_Ideograph >60s; 7 Date dst exhaustive >60s;
  не DoS-hang, задокументированы как тяжёлые). P0-исправления: Array concat
  max-safe check; RegExp single-simple-atom fast path; ExpandReplacement
  RangeError guard (64 MiB); TypedArray sort mergesort; hash-index поиск
  Map/Set/WeakMap/WeakSet. Проверки: `run_tests.sh` зелёный; ES5 8087/8087
  (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419); полный
  Test262 не запускался. Следующий шаг — полный Test262 (~20 мин) для
  triage хвоста и regexp-v-flag.

- 2026-12-26 — `full Test262 closeout + GC async-from-sync P1 + Symbol family S + spread M`:
  - Полный Test262 (`--timeout 40`): **79312 passed / 5282 failed** (93.76% на
    selected, 41300/44313 файлов), timeout **31** (56 → 31 после P0-фиксов),
    class 0. `harness-limitation: 72 → 0`: это была не регрессия раннера, а
    артефакт параллельной пересборки `JScript` в 18:55; урок: не запускать
    `compile.sh` параллельно с полным Test262.
  - GC P1: `TJSAsyncFromSyncState.TraceChildren` теперь трассирует
    `AwaitPromise` (`src/jsvm.pas`); аудит `TraceChildren` в `jsvm.pas`/
    `jspromise.pas`/`jsstdlib.pas` других пропущенных Promise-полей не выявил.
    Регрессия в `tests/gc_test.lpr` (async-from-sync `for await` + GC).
    Проверки: `run_tests.sh`, `gc_test`, `sab_w5_test` зелёные; ES5.1
    8087/8087 (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419)
    при `--timeout 60` (при `--timeout 40` — 7303/7306 из-за 3 известных
    медленных `TypedArray/copyWithin/*detached*`).
  - Symbol family S: `GetMethodValue` для String `replace`/`match`/`search`/
    `split`/`replaceAll`/`matchAll` (null/undefined → отсутствие метода,
    non-callable → TypeError, primitive receiver через GetV);
    `Date.prototype[@@toPrimitive]` + базовый ToPrimitive (Date больше не
    обходит `@@toPrimitive` и пользовательские `valueOf`/`toString`), а также
    конструктор Date (ToPrimitive(default) для объекта) и generic
    `Date.prototype.toJSON`;
    identity/name встроенных iterator-функций (`Array.prototype[@@iterator]
    === Array.prototype.values`, `String.prototype[@@iterator]` name
    `[Symbol.iterator]`, RegExp @@-методы names `[Symbol.*]`, arguments
    @@iterator использует общий intrinsic). Регрессии:
    `tests/cases/symbol_getmethod.js`, `date_to_primitive.js`,
    `builtin_iterator_identity.js`. `Symbol.prototype[@@toPrimitive]`
    оставлен spec-correct: hint игнорируется и возвращается symbol
    (Test262 `staging/sm/Symbol/toPrimitive.js`); предложенная в rep21
    ветка `hint="string"` → SymbolDescriptiveString не применялась.
  - Spread M: `opArraySpread`/`ExpandArgs` используют iterator protocol для
    всех значений, кроме настоящего Array с неизменённым встроенным
    `@@iterator` (новый `TJSHeap.ArrayIteratorFunction`); string spread идёт
    через String iterator (code points); array-like fallback удалён.
    Регрессия `tests/cases/spread_iterator_protocol.js`; `spread.js` обновлён
    на iterable object.
  - Точечные Symbol* (15 фич) сохранены в `tmp/repro/symbol_features/*`;
    после Date constructor/toJSON `--feature Symbol.toPrimitive` — 412/434
    passed (22 known-failure, Date-тесты зелёные).
    Карта следующих сессий: RegExp @@ delegation L (~324 runs) — отдельной
    сессией после S/M; async/generators L-корни (rep22: Promise assimilation,
    async iterator record/cached next, IteratorClose в async, yield* throw) —
    после Symbol family. Полный Test262 в этой сессии не запускался.
- 2026-12-26 — `R-07 Symbol family L: RegExp @@ delegation closed`:
  - В `jsregex.pas` реализованы по спеке `RegExp.prototype[@@match/@@replace/
    @@matchAll/@@split/@@search]` через общие `RegExpExecValue`,
    `GetSubstitution`, `SpeciesConstructor`, `AdvanceStringIndex` и
    `RegExp String Iterator`; удалён delete/restore-хак
    `SymbolStringCallback`/`InternalReplace`. `RegExp` constructor использует
    `IsRegExp`/internal source/flags и возвращает входной RegExp только при
    совпадении `constructor`; `RegExp.prototype.toString` читает source/flags
    через Get; `RegExpExecArray` строит элементы через CreateDataProperty без
    Array.prototype setter-ов; Annex B `compile` перекомпилирует объект
    атомарно. Unicode-поиск не стартует внутри суррогатной пары, `{`/`}` и
    невалидные десятичные backreference в Unicode-режиме — SyntaxError.
  - В `jsstdlib.pas` String `match/search/matchAll/replace/replaceAll/split`
    ищут @@-метод только у Object до ToString(this), передают исходный
    thisValue и при отсутствии метода создают RegExp и вызывают его
    @@-метод; flags/ToString проверяются с Symbol-check.
  - Точечные `--feature`: `Symbol.match` 172/172, `Symbol.replace` 188/188,
    `Symbol.matchAll` 122/122, `Symbol.split` 108/108, `Symbol.search` 70/70
    runs (0 failed); каталог `annexB/.../compile` 23/23 файлов. Регрессии:
    `regexp_symbol_match.js`, `regexp_symbol_replace.js`,
    `regexp_symbol_matchall.js`, `regexp_symbol_split.js`,
    `regexp_symbol_search.js`, `regexp_compile.js`.
  - Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269);
    curated ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`.
    Полный Test262 не запускался — milestone после Symbol family.
    `Symbol.prototype[@@toPrimitive]` остаётся spec-correct (hint
    игнорируется); следующий трек — async/generators L-корни из rep22.

- 2026-12-26 — `R-07 named/v S/M fixes + full Test262 13:39`:
  - Полный Test262 (26 дек, 13:19→13:39, ручной запуск): **79873 passed /
    4721 failed** (94.4% на selected, 41582/44313 файлов = 93.8%), с 08:45
    +561 passed. Symbol family: `Symbol` 122→90, `species` 128→82,
    `iterator` 78→62; `replace`/`match`/`matchAll`/`split`/`toPrimitive`
    вне top-20 (были 98/92/68/56/60). RegExp @@ delegation закрыт.
  - `v`-syntax: `ParseClassVSet` проверяет `ClassSetReservedDoublePunctuator`
    (по ES2024, кроме операторов `&&`/`--`), raw `ClassSetSyntaxCharacter`
    и невалидные `\q`-символы; `ParseEscape` отвергает `\q` без `{` в `u/v`;
    `ParseQString`/`ReadClassChar` не пропускают raw `]`, `[`, `{`, `}`,
    `/`, `|`, `-`, `(`. `\q{...}` остаётся обычным ClassSetOperand; negated
    multi-char/empty `\q` по-прежнему early error. Регрессии:
    `regexp_v_double_punctuators.js`, `regexp_q_without_brace.js`.
  - `v`-folding: выбор самой длинной строки в `MatchClass` считается по
    code points (`StringCodePointCount`), не по UTF-16 units. Регрессия
    `regexp_v_q_length.js`.
  - Named groups: pre-scan `CollectNamedGroupNames` добавляет только
    валидные `RegExpIdentifierName`; `\k`-fallback Annex B (`\k<a>` без
    named-групп — литерал) сохранён, invalid/unknown при наличии named-групп
    и в `u` — SyntaxError. Регрессия `regexp_named_group_edges.js`.
  - Replace: fallback `String.prototype.replace` при отсутствии
    `@@replace` выполняет spec-строковый поиск (RegExp ToString), а не
    regex-fallback; `ExpandReplacement`/`MakeReplacement` заменены единым
    `GetSubstitutionValue` (плюс functional replacer без `groups` для строки,
    Symbol-check результата и ToString(replaceValue) до поиска). Регрессия
    `regexp_replace_substitution.js`.
  - `\P`+`i`: standalone `PropertyMatch` для `v` использует complement
    case-fold замыкания (согласовано с `[^\p]`/`\P` в v-классе), для `u`
    сохранён raw-complement/canonicalize. Регрессия
    `regexp_property_negated_fold.js`. Также `RegExp.prototype.unicodeSets`
    getter возвращает TypeError для объектов без `[[OriginalFlags]]`.
  - Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269);
    curated ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`.
    Точечный `--feature regexp-v-flag`: 190/380 runs passed; остаток —
    emoji string properties (accepted debt) и negative-parse regex-literal
    тесты (ранняя валидация v-паттернов в lexer/parser). Полный Test262
    после этих фиксов не запускался.
  - Карта rep25 (`tmp/repro/regexp_named_v_analysis.md`) принята; v-lexer
    `InClass` proper model и async/generators (rep22) — отдельные сессии.

- 2026-12-27 — `R-07/Proxy cluster (JSJSON, Array-like, with-env, invariants)`:
  - `--feature Proxy` точечный срез: **782/810 → 810/810 runs**, 0 failed
    (417/417 файлов; 62 excluded: 38 host-required, 24
    feature-not-implemented; `tmp/repro/proxy_final_orch.*`).
  - `src/jsjson.pas`: proxy-aware `IsArray` (через виртуальный
    `IsArrayObject` с revoked-check и рекурсией), `LengthOfArrayLike`
    (`ToLength(Get(obj,"length"))`), observable `Get`/`CollectOwnKeys`/
    `GetOwnProperty`/`DefineDataPropertyEx`/`DeleteProperty`; array-ветки
    Serialize/StringifyCallback/ParseRevive переведены с `TJSArray` на
    generic `TJSObject`.
  - `src/jsstdlib.pas`: `EffectiveArrayLikeLength` не применяется к proxy;
    proxy-вызовы Array-методов используют `ArrayLikeToLength` (map/slice/
    reverse); flat/flatMap проверяют `IsArrayObject` на proxy/вложенных;
    `Array.from` читает `@@iterator` один раз и кэширует `next`;
    `DefineOneProperty` читает ToPropertyDescriptor в спековом порядке и не
    делает лишний `GetOwnProperty` до proxy/exotic `[[DefineOwnProperty]]`;
    `ObjectGetOwnPropertyNames` и `getPrototypeOf`/Reflect getPrototypeOf
    используют MOP без двойного observable-чтения; reverse соблюдает Has/Get
    и Delete/Set порядок.
  - `src/jscore.pas`: Object Environment Record выполняет обязательный
    `HasProperty` в `GetBindingValue`/`SetMutableBinding` (sloppy false
    продолжает Set, strict — ReferenceError; global fast path сохранён);
    `ArrayIteratorNext` для generic object использует `Get` без
    `HasProperty`; у strict-функций убраны собственные poison
    caller/arguments (остаются на `Function.prototype`);
    `CheckFunctionRealm`/`GetPrototypeFromConstructor` helper-ы.
  - `src/jsproxy.pas`: `IsArrayObject`/`CheckFunctionRealm` с `State.Check` и
    рекурсией (включая `TJSProxyFunction`), ClassName proxy = `Object`,
    Descriptor-инварианты enumerable/kind/accessor SameValue, ownKeys через
    `CollectOwnKeys` target и ToLength длины результата, Set допускает
    SameValue для non-configurable non-writable data.
  - `src/jsbuiltins.pas`: Object/Array/Error используют
    `GetPrototypeFromConstructor`; `Object.prototype.toString` вычисляет
    IsArray до `Get(@@toStringTag)` (revoked-during-get возвращает строку);
    `__proto__` getter читает VisiblePrototype один раз.
  - `src/jsvm.pas`: `ConstructFunction` использует
    `GetPrototypeFromConstructor`/CheckFunctionRealm для non-defer и
    проверяет realm после defer-конструкторов; `opInitClass` валидирует
    `protoParent` (Object/Null, иначе TypeError) для `class extends Proxy`.
  - Смежные proxy-файлы (11): было 21 failed run, осталось 2
    (`staging/sm/Proxy/revoked-get-function-realm-typeerror.js`): все
    реализованные конструкторы проходят (актуальное состояние
    `Intl.RelativeTimeFormat` — §15.81), остальные 10 файлов/19 runs зелёные.
  - Проверки: `./tests/run_tests.sh` зелёный; полный Test262/ES5/curated не
    запускался (только точечный `--feature Proxy` и adjacent `--only`).

- 2026-12-27 — `R-07/resizable-arraybuffer cluster`:
  - `--feature resizable-arraybuffer`: **912/954 → 954/954 runs** (477/477
    файлов; 3 excluded feature-not-implemented; `tmp/repro/resizable_final_orch.*`);
    анализ — `tmp/repro/resizable_analysis.md`.
  - `src/jsstdlib.pas`: `Array.prototype.lastIndexOf` обрабатывает
    отрицательный `fromIndex` (`len + fromIndex`); `toLocaleString` получает
    метод через `GetValueProperty` для примитивных receiver-ов (Number/BigInt
    и др.).
  - `src/jsatomics.pas`: `CallIntegerArray` проверяет `IsOutOfBounds`
    (ValidateTypedArray); `IndexArg` снимает длину до coercion индекса
    (ValidateAtomicAccess); добавлен `RevalidateAccess` после coercion для
    load/store/RMW/wait (OOB fixed-length → TypeError, индекс вне текущей
    длины → RangeError); `notify` использует снимок длины без revalidate
    (non-shared shrink-to-zero возвращает 0).
  - `src/jstypedarray.pas`: `TJSTypedArray.PreventExtensions` запрещает
    preventExtensions для всех view на resizable ArrayBuffer и для
    length-tracking view на growable SharedArrayBuffer; `MaterializeIndex`
    использует `DefineDataPropertyDirect`, чтобы внутренний кэш индексов
    работал после `PreventExtensions` (иначе Object.seal/freeze на fixed
    GSAB не видели индексы).
  - Смежные срезы: SharedArrayBuffer **674 → 680/680**, ArrayBuffer
    **528 → 552/552**, TypedArray **4689/31 → 4719 passed / 1 known-failure**
    (остаток — ранее падавший вне кластера
    `with/set-mutable-binding-binding-deleted-with-typed-array-in-proto-chain-strict-mode.js`).
  - Проверки: `./tests/run_tests.sh` зелёный; полный Test262 не запускался.

- 2026-12-27 — `R-07/explicit-resource-management cluster`:
  - `--feature explicit-resource-management`: **903/941 → 941/941 runs**
    (480/480 файлов; 8 excluded host-required;
    `tmp/repro/erm_baseline_orch.*`, `tmp/repro/erm_final_orch.*`);
    анализ — `tmp/repro/erm_analysis.md`.
  - `src/jsstdlib.pas`: добавлен `%IteratorPrototype%[@@dispose]`
    (`IteratorDispose`: `GetMethod(this,"return")`, вызов с `this=iterator`,
    результат игнорируется; name `"[Symbol.dispose]"`, length 0, writable/
    configurable); `SuppressedErrorConstructor` использует
    `GetPrototypeFromConstructor(NativeNewTarget, ...)`; `TJSDisposableEntry`
    получил `AwaitResult`, `ResolveDisposableMethod` различает
    `@@asyncDispose` и sync-fallback `@@dispose`, `ContinueAsyncDisposable`
    не ожидает результат sync-fallback (await undefined сохраняется).
  - `src/jscompiler.pas`: `opUsingCheck` получает hint-операнд (sync/async),
    скрытые переменные `$usingN$m` (метод) и `$usingN$a` (async-флаг)
    объявляются и заполняются в `CompileUsingDecl`/`CompileForInLeft` для
    всех контекстов (statement list, for-head, for-of/for-await-of);
    `CompileUsingDispose` передаёт `HasPending` (bool) + значение ошибки.
  - `src/jsvm.pas`: `opUsingCheck` разрешает и валидирует dispose-метод по
    hint (`@@dispose` / `@@asyncDispose` с fallback), бросает TypeError при
    отсутствии/non-callable у объекта; `opUsingDispose`/`opUsingDisposeAsync`
    используют сохранённый метод, отдельный `HasPending` (корректно
    подавляет `throw undefined`), sync-fallback не ожидает возвращённый
    Promise; `TJSAsyncDisposeState.HasPending`; вложенный native/bound
    `CallFunction(AConstructing=False)` сбрасывает унаследованные
    `NativeConstructing`/`NativeNewTarget` (иначе `SuppressedError` внутри
    Promise-executor получал `Promise.prototype`).
  - Локальный `tests/cases/using_es2026.{js,expected}` приведён к спеке
    (подтверждено Node v24.24.0: `using x = {}` → TypeError, `null/undefined`
    допустимы); добавлена проверка `missing true`.
  - Проверки: `./tests/run_tests.sh` зелёный; дополнительно после правок
    `resizable-arraybuffer` 954/954 и `Proxy` 810/810; полный Test262 не
    запускался.

- 2026-12-27 — `R-07/batch orchestration (15 кластеров + <none> + parse-error)`:
  - Inventory из `tmp/repro/full_after_proxy.jsonl` (3134 failed): исключены
    out-of-scope (430 regexp-unicode-property-escapes, 31 timeout,
    6 Symbol.toPrimitive hint); in-scope 2667 runs / 1672 файла.
  - Точечный прогон inventory: **2592/2667 passed**, осталось 75 runs / 47
    файлов (assertion 32, parse/compile 21, negative-wrong-type:Test262Error
    10, runtime 9, negative-wrong-type:EvalError 3). Полный Test262 не
    запускался.
  - Исправлены крупные группы: Annex B String HTML-методы, URI encode/decode,
    Number/Math (toFixed/toPrecision/radix, sumPrecise, hyperbolic),
    Array (sort/shift/unshift/splice/reverse/change-by-copy, species/limits),
    JSON wrapper/replacer/reviver/QuoteString, Date (MakeDay/MakeTime, ISO
    expanded years, set* NaN, lengths, newTarget), Promise all/allSettled/any/
    finally (AlreadyCalled, CreateDataProperty, SpeciesConstructor, observable
    then), Map/Set/WeakMap/WeakSet subclass/iterable/set-methods, BigInt
    shifts/ToDouble, TypedArray.from/set/slice, Atomics value coercion/detach,
    RegExp early errors/Canonicalize/lastIndex/constructor order, parser/compiler
    class/private/for/early errors/completion/Annex B, lexer escapes/template,
    Function/arguments/caller restrictions, global script declarations.
  - Исправлены регрессии, найденные централизованной проверкой:
    `Proto.IsMethod := False` для class constructor в `jscompiler.pas`;
    `SuspendedStart` в `TJSStdlib.IteratorHelper` (return из suspended-start
    не выставляет Executing до IteratorClose) — iterator-helpers 20 runs
    регрессии закрыты, срез 1218/1218.
  - Финальные feature-срезы (jobs 8, timeout 40): resizable-arraybuffer
    954 passed/0 failed, arrow-function 1374/0, explicit-resource-management
    941/0, BigInt 2461/0, Reflect.construct 1070/0, change-array-by-copy 274/0,
    Atomics 528/0, TypedArray 4714/6 (6 pre-existing timeout), exponentiation
    204/0, ArrayBuffer 552/0, iterator-helpers 1218/0, class-static-block 132/0,
    Promise.prototype.finally 58/0, RegExp.escape 40/0, string-trimming 108/0;
    новых регрессий относительно `full_after_proxy` — 0.
  - `./tests/run_tests.sh` зелёный. Локальные `tests/cases/*.expected`
    синхронизированы с Node v24.24.0 / node@latest (arguments mapping,
    flat/RegExp.escape/JSON lowercase hex/push length, sumPrecise 0.6).
  - Остаток 75 runs — manual_review/conflict/accepted debt: HTML comments и
    tagged-template escapes (нужен goal/AST), source retention для
    Function.prototype.toString, VM caller/arguments stack, Annex B call
    assignment/update, Unicode 16 fold tables, Error.stack staging, etc.

- 2026-12-27 — `R-07/regression batch (35 регрессий после rep43)`:
  - Инвентарь `tmp/repro/regression_state/inventory.jsonl`: 35 регрессий
    относительно `full_after_proxy.jsonl` (C1 13, C2 8, C3 6, C4 4, C5 2,
    C6 1, C7 1); 6 аналитиков → 12 RC, все fixed.
  - `src/jscompiler.pas`: `EmitWithBaseThis` заменён на
    `EmitIdentifierCallCallee` (with-proxy call без лишнего has-трапа);
    порядок `ToPropertyKey`/`GetSuperBase` для `super[expr] = rhs` и
    `obj[expr] = rhs` возвращён к spec (ключ после RHS); `delete super[expr]`
    снова бросает ReferenceError без `ToPropertyKey`; strict assignment
    проверяет `HasProperty(globalObject, name)` после RHS (ReferenceError
    вместо воссоздания свойства).
  - `src/jscollections.pas`: `AddIterable` проверяет iterable на
    `undefined/null` до чтения `set`/`add` (Map/Set/WeakMap/WeakSet).
  - `src/jsparser.pas`: duplicate `__proto__` откладывается и снимается для
    ObjectAssignmentPattern (`ConvertToPattern`); `async of` запрет не
    применяется к `for await`; `IsBindingStartToken` снова считает
    `await`/`yield` binding-start, поэтому `let\nawait` в async — SyntaxError.
  - `src/jsstdlib.pas`: `soSplit` вызывает `ToString(separator)` до раннего
    выхода при `Limit=0`, сохраняя порядок `limit.valueOf → separator.toString`.
  - `src/jsregex.pas`: добавлены legacy-статики `RegExp` (`input`,
    `lastMatch`, `leftContext`, `rightContext`, `lastParen`, `$1..$9`) и
    accessor-алиасы `$&`, `$``, `$'`, `$_`, `$+`; native getter-имена
    сделаны валидными (`$`), чтобы `Function.prototype.toString` проходил
    NativeFunction grammar.
  - `src/jsvm.pas`: direct eval в `opTailCall`/`opCallSpread` определяется
    как `IsEval and (NeedsArguments or (IsArrow and HasDynamicScope))` —
    strict-стрелка с direct eval снова даёт SyntaxError.
  - Проверки: 35/35 регрессионных runs passed; 15 feature-срезов (rep41)
    — 0 новых падений относительно `full_after_proxy` и
    `full_after_batch`; `./tests/run_tests.sh` зелёный
    (`tmp/repro/regression_state/run_tests_final.log`). Полный Test262 не
    запускался.

- 2026-12-27 — `Intl full API (stub implementation)`:
  - `src/jsintldata.pas` (+~973 строки): английские display-name таблицы
    (языки/регионы/валюты/скрипты), `IntlSupportedValuesOf`, en-US
    DurationFormat/RelativeTimeFormat/ListFormat, упрощённые Segmenter
    Grapheme/Word/Sentence.
  - `src/jsintl.pas` (2590 → 4745 строк): новые конструкторы `Locale`,
    `RelativeTimeFormat`, `ListFormat`, `DisplayNames`, `Segmenter`
    (итерируемый `Segments` + `containing`), `DurationFormat` (staging),
    `Intl.supportedValuesOf`, `Intl.__corvusStub=true`, расширения
    NumberFormat/DateTimeFormat (`formatRange*`, notation/compact/unit/
    currencySign/significant digits, dateStyle/timeStyle/fractionalSeconds/
    weekday/era/2-digit year), отдельный `PluralRules.selectRange`.
  - Набор локалей не расширялся (6), Intl feature-not-implemented не
    убирались. `jsengine.pas` не изменялся (регистрация в
    `TJSIntlSupport.Setup`/`MarkRoots`).
  - Проверки: `./tests/run_tests.sh` зелёный; excluded scan совпал
    (10007/19210, 9262/441/9/295); 4 OOS runs прошли (staging Proxy revoked
    realm, quote-string NUL); 15 feature-срезов rep41 + Proxy/Reflect.construct/
    class — 0 новых падений относительно `full_after_proxy` и
    `full_after_batch`; полный Test262 не запускался.

- 2026-12-27 — `R-07/in-scope batch (110 actionable runs / 60 файлов)`:
  - Инвентарь `tmp/repro/inscope_state/` из `full_after_batch.jsonl`:
    осталось 533 runs / 276 файлов (после rep44/rep45); Phase1-разбиение:
    110 IN_SCOPE_BUG, 105 ACCEPTED_DEBT, 294 OOS_UCD, 24 OOS_TIMEOUT,
    0 OOS_SYMBOL_TOPRIM; 7 аналитических кластеров, RC01–RC16.
  - `src/jslexer.pas`/`src/jsparser.pas`: goal-aware Annex B HTML-комментарии
    (`<!--`/`-->`, Script-only правила line-start/LineTerminator, Module
    отвергает; Function params/body — Script); invalid template escapes
    откладываются флагом токена до tagged-контекста (untagged SyntaxError,
    tagged cooked=undefined + raw).
  - `src/jslexer.pas`/`src/jsast.pas`/`src/jsparser.pas`/`src/jscompiler.pas`/
    `src/jscore.pas`/`src/jsvm.pas`/`src/jsstdlib.pas`: единый source retention
    (`TToken.EndIndex`, `TJSFunctionNode/TJSClassNode.SourceText`,
    `TJSFunctionCode.SourceText`); `Function.prototype.toString` отдаёт
    исходный span для script-функций/async/generator/стрелок/классов/методов/
    аксессоров; динамические конструкторы синтезируют spec SourceText.
  - `src/jscompiler.pas`/`src/jsopcode.pas`/`src/jsvm.pas`: Annex B sloppy
    call assignment/update targets (call for effect + runtime ReferenceError);
    compile-time strict-контекст heritage/computed keys класса; `opPutVarEnvName`
    для Annex B eval-copy в Frame.VarEnv; `opInstanceOf` использует
    `GetMethod(@@hasInstance)` (null/undefined — ordinary, non-callable —
    TypeError, callable — Call; ordinary разворачивает bound).
  - `src/jsstdlib.pas`: Math acosh/asinh/atanh/log1p переведены на
    overflow-safe ветки и `Extended(1)/N`-коэффициенты (FPC компилировал
    `1.0/N` как Single); `Error.stack` не синтезируется (accepted debt).
  - `scripts/gen_unicode_regex.py` + перегенерированный `src/jsunicode.pas`:
    `Script=Unknown`/`Zzzz` как complement всех явных скриптов + sc/scx
    алиасы; ES allowlist binary properties (Table 66 + `Bidi_Mirrored` +
    `Changes_When_NFKC_Casefolded` + `ASCII_Hex_Digit`), не-ES свойства
    (`Grapheme_Link`, `Hyphen`, `Other_*`, `Prepend...` и др.) отфильтрованы;
    824 sets / 42979 ranges.
  - `src/jsbuiltins.pas`: `HasOwnProperty` вычисляет `ToPropertyKey(V)` до
    `ToObject(this)` (как `PropertyIsEnumerable`).
  - Проверки: Math RC10–RC13 8/8; HasOwn RC16 2/2; Unicode RC14–RC15 46/50
    (44/44 unsupported-binary + 2/2 special-property-value Unknown проходят;
    `Script_-_Unknown`/`Script_Extensions_-_Unknown` 4 runs исправлены на
    уровне parse, но падают assertion на U+1138B из-за UCD 17 vs 15.1 →
    переклассифицированы в OOS_UCD). Сводно 107/111 actual runs passed
    (106/110 inventory); остаток 4 — OOS_UCD. 14 feature-срезов: 0 failed,
    0 регрессий относительно `full_after_proxy`/`full_after_batch`;
    `./tests/run_tests.sh` зелёный (`tmp/repro/inscope_state/resume_run_tests.log`).
  - Полный Test262 не запускался; итоговая оценка — projection: ожидается
    84333/84760 (~99.50%) passed (427 failed: 105 ACCEPTED_DEBT + 298 OOS_UCD
    + 24 OOS_TIMEOUT). Артефакты: `tmp/repro/inscope_state/{worklist.md,
    resume_verify_110.jsonl,resume_final_*,resume_run_tests.log}`.

- 2026-12-28 — `scope_state: 9 in-scope багов + $262.IsHTMLDDA; $262.createRealm manual_review`:
  - C1 (`Function.prototype.toString` CR/CRLF, 4 runs): root cause — universal
    newline translation в `tests/test262/run_full.py` (`Path.read_text` →
    `\r`/`\r\n` → `\n`); добавлены `read_raw_text`/`write_raw_text` с
    `newline=''` для source и временных файлов; 4/4 passed.
  - C2 (logical assignment early SyntaxError, 5 runs): `CheckAssignmentTarget`
    получил `AAllowSloppyCall`; для `&&=`/`||=`/`??=` sloppy `nkCall` запрещён
    (Annex B runtime ReferenceError для `=`/compound/update сохранён);
    10/10 runs (5 файлов × sloppy/strict), annexB assignmenttargettype 7/7;
    `logical-assignment-operators` 196/198 (2 pre-existing IsHTMLDDA).
  - B1 (`$262.IsHTMLDDA`): `src/jscore.pas` — бит `jofIsHTMLDDA`,
    `IsHTMLDDAObject`/`MarkIsHTMLDDA`, `NewIsHTMLDDAFunction`/callback (null для
    no-args/`""`), Annex B `ToBoolean`/`TypeOfName`; `src/jsvm.pas` —
    `AbstractEquals` special-case для `== null/undefined`; host hook
    `__corvus_test262_ishtmldda__` в `JScript.lpr` и `tests/test262/harness/262.js`.
    Чтобы `??`/`?.`/`??=` не использовали Abstract Equality, добавлен
    `opIsNullish` (`src/jsopcode.pas`, `src/jsvm.pas`, `src/jscompiler.pas`).
    Feature `IsHTMLDDA`: **84/84 passed** (42 файла; закрыто 54 ранее failed
    runs, в т.ч. 32 missing vs Node).
  - B2 (`$262.createRealm`): STOP B0 — CorvusJS single-realm (`TJSHeap` хранит
    единственные intrinsics/global, `TJSBuiltins`/`TJSStdlib`/`TJSVM` — один
    realm; функции не имеют realm-ссылки; `GetPrototypeFromConstructor`/
    `CheckFunctionRealm` realm-unaware). 284 файла / 446 runs требуют
    `TJSRealm` refactor (L, >1 сессии); фейковый realm запрещён →
    `RC04` manual_review, описание объёма —
    `tmp/repro/scope_state/analysis/partB_architecture.md`.
  - Проверки: 9/9 inventory runs passed (14/14 actual runs); 14 feature-срезов
    (arrow-function, class, Proxy, Reflect.construct, Symbol, Symbol.species,
    generators, async-functions, async-iteration, BigInt, TypedArray, Atomics,
    resizable-arraybuffer, iterator-helpers) — **0 регрессий** относительно
    `engine_jscript_all.jsonl`; `./tests/run_tests.sh` зелёный
    (`tmp/repro/scope_state/run_tests_B.log`). Полный Test262 не запускался.
  - Projection: 86102 + 9 + 54 = **86165 passed / 17587 failed / 103752 run
    (~83.05%)**; createRealm 446 runs остаются manual_review. Артефакты:
    `tmp/repro/scope_state/{worklist.md,inventory_A.jsonl,analysis/,
    file_*.md,verify_A*,verifyB_*,verify_B_9*}`.

- 2026-12-28 — `rep48–rep51: полный Test262 baseline, Node runner, 9 in-scope + IsHTMLDDA, финальная верификация`:
  - rep48: полный baseline JScript на Test262 commit
    `e4a5a93b463b02653ce963c58c9fabbfaec528d3` (`--include-all --jobs 16
    --timeout 300`) — **86 102 passed / 17 650 failed / 0 timeout / 0 crash /
    103 752 run**, 294 fixture исключены. Внешние движки без штатного
    `tools/run-tests.py` не прогонялись; `run_full.py` получил `--include-all`.
  - rep49: восстановлен официальный `test262-harness@10.0.0` локально в
    `tmp/repro/npm_runner`; Node.js v18.19.1 raw 80 353 / 24 240 / 104 593
    (76.82%), common subset 80 117 / 23 635 / 103 752 (77.22%); QuickJS
    2021-03-27 не прогнан (несовместим с eshost qjs: `-N`/`$262`).
    `missing_vs_node`: 665 путей / 1297 failed runs; `$262.createRealm` 446,
    `$262.IsHTMLDDA` 32, Intl 778, UCD 0.
  - rep50: 9 in-scope runs закрыты (CR/CRLF `Function.prototype.toString` — 4;
    logical assignment early SyntaxError — 5), `$262.IsHTMLDDA` — 84/84
    (54 ранее failed runs), `$262.createRealm` STOP B0 → `manual_review`
    (284 файла / 446 runs; multi-realm `TJSRealm` refactor, L). 14
    feature-срезов — 0 регрессий; `run_tests.sh` зелёный.
  - rep51: финальный полный прогон (2026-12-28 10:05→10:15 UTC,
    634.9 с, `--include-all --jobs 16 --timeout 300`, FPC 3.2.2):
    **86 165 passed / 17 587 failed / 103 752 run = 83.049%**, timeout 0,
    crash 0, parse-error 581, 294 fixture; категории `passed 86 165,
    known-failure 17 006, parse-error 581`; buckets `runtime 14 143,
    assertion 2 754, parse/compile 581, async-failure 109`. Дельта к rep48:
    +63 passed / −63 failed (ровно 9 + 54), 0 регрессий. `$262.createRealm`
    остаётся 446 failed / 231 missing path. Артефакты —
    `tmp/repro/full_after_scope.*`, отчёт — `bugs/rep51.txt`; `git` не
    использовался, Test262/harness не менялись.
  - 2026-12-28 — документационный аудит rep51: русские первичные документы
    синхронизированы с full baseline, `IsHTMLDDA` убран из host-required,
    `createRealm` отмечен как запланированная отдельная сессия; английские
    производные синхронизированы по затронутым разделам.
  - 2026-12-28 — rep52/rep53: точечные docs-правки (парность baseline-сводок,
    удаление дубля в §0, вывод `$262.createRealm` из Stage D) и синхронизация
    классификатора `$262.IsHTMLDDA` в `tests/test262/run_full.py`
    (`SUPPORTED_FEATURES`, удаление ветки `host-required`); точечный срез
    `--feature IsHTMLDDA` — 42 файла / 84 runs, 84/84 passed.
  - 2026-12-28 — rep54 и полная актуализация документации: повторный полный
    Test262 подтвердил rep51 (86 165 / 17 587 / 103 752 = 83.049%, timeout 0,
    crash 0, parse-error 581, 294 fixture; дельта 0); артефакты —
    `tmp/repro/full_after_rep53.*`, отчёт — `bugs/rep54.txt`. Удалены
    упоминания отсутствующих файлов, обновлены baseline-ссылки, описан
    расширенный Intl INT-CORE и legacy-RegExp/Annex B/source retention,
    синхронизирован английский `ARCHITECTURE.en.md` (INT-CORE, журнал,
    §22.2/§11, baseline). Полный список изменений —
    `tmp/repro/docs_full_actualization_20261228_after.md`.

## 22. Текущее состояние реализации (обновлено 2026-12-28)

Сборка: Linux x86_64 — `./compile.sh` → `./JScript`; Windows x86_64 —
`lazbuild --build-mode=Windows_x64 JScript.lpi` → `JScript_win64.exe`
(PE32+). UI-пример: `--build-mode=Linux`/`Win32` → `ui/CorvusJSui`/
`ui/CorvusJSui.exe`.

Реализовано и покрыто тестами (`tests/run_tests.sh`):

- ES2015–ES2017 без крупного рефакторинга (M59–M61): `0b/0o`, `**`/`**=`,
  Number/Math/String/Array/Object/Reflect/Symbol statics, well-known символы,
  RegExp `y`, `Map`/`Set`/`WeakMap`/`WeakSet`, `Promise`/`queueMicrotask`;
  проверено `es6_builtins_1.js`, `es6_builtins_2.js`, `collections_es6.js`,
  `promise_es6.js`, `gc_test`; см. §15.55.
- ES2019–ES2021 syntax pack: `??`, `||=`/`&&=`/`??=`, numeric separators,
  optional catch binding, hashbang; проверено `es2019_2021_syntax.js`,
  `hashbang.js`; см. §15.56.
- Optional chaining: member/computed/call/delete, private/super, короткое
  замыкание и разрыв скобками; проверено `optional_chaining.js`; см. §15.56.
- ES2019–ES2026 library batch: `globalThis`, Array at/flat/flatMap/
  findLast/toSorted/toReversed/toSpliced/with, Object fromEntries/hasOwn/
  groupBy, Map.groupBy, String at/trimStart/trimEnd/replaceAll/matchAll/
  isWellFormed/toWellFormed, `Symbol.matchAll`, Iterator helpers,
  `RegExp.escape`, Error.cause/isError/AggregateError,
  Math.f16round/sumPrecise, Promise finally/allSettled/any/withResolvers/try,
  Set methods, JSON superset/well-formed; проверено
  `es2019_2026_library.js`; см. §15.57.
- RegExp legacy-статики (`RegExp.input`/`lastMatch`/`leftContext`/
  `rightContext`/`lastParen`/`$1..$9` и accessor-алиасы `$&`, `` $` ``, `$'`,
  `$_`, `$+`), Annex B HTML-комментарии (Script goal) и source retention для
  `Function.prototype.toString`; см. журнал 2026-12-27.
- Intl: расширенный stub-совместимый API (`Locale`, `RelativeTimeFormat`,
  `ListFormat`, `DisplayNames`, `Segmenter`, `DurationFormat`,
  `supportedValuesOf`, `__corvusStub`, `selectRange`, расширения
  `NumberFormat`/`DateTimeFormat`); данные новых форматтеров — en-US, набор
  локалей остаётся шесть, `Segmenter` упрощён, `Locale.maximize/minimize`
  возвращают `self`; локальных тестов на новые классы нет (§15.81).
- RegExp ES2018/ES2022 subset: `s`/dotAll, named groups/groups, `d`/
  hasIndices/indices, lookbehind; проверено `es2019_2026_library.js`;
  см. §15.58.
- Unicode RegExp: `u`/`v`, astral/code-point matching, `\p{...}`/`\P{...}`
  (GC/Script/SCX/binary, Unicode 15.1), `v` set operations и `\q`,
  duplicate named groups, inline modifiers, Symbol dispatch и
  `String.fromCodePoint`; проверено `regexp_unicode.js` и
  `regexp_unicode_edges.js`; см. §15.59.
- Template literals: interpolation, raw/cooked, nested, tagged templates с
  `strings.raw` и замороженными массивами; проверено `template_es6.js`.
- Cross-thread `PostCall`/`PostMessage`: очередь под критической секцией,
  значения должны быть предварительно защищены `Protect`; проверено
  `deferred_test`.
- `Symbol`/iterator protocol/`for-of`: primitive Symbol, `Symbol.iterator`,
  Array/String/arguments iterators, custom iterables, закрытие на break/return;
  проверено `iterators_es6.js`.
- Генераторы ASY-1: `function*`, generator methods, `yield`/`yield*`,
  `next/return/throw`, `try/finally`, `for-of`, прототипы/intrinsics,
  GC-трассировка приостановленного кадра и debugger-resume; проверено
  `generator_es6.js`, `gc_test`, `debug_test`.
- Async ASY-2: `async` functions/arrows/methods, `await`, rejected/fulfilled
  resume, `try/finally`, Promise adoption, `%AsyncFunction%`, GC/debugger;
  проверено `async_await.js`, `gc_test`, `debug_test`.
- Async iteration ASY-3a: `for await...of`, `Symbol.asyncIterator`,
  Async-from-Sync wrapper, closing; проверено `async_iteration.js`.
- Async generators ASY-3b: `async function*`, async `yield`/`yield*`, await,
  next/return/throw, `%AsyncGeneratorFunction%`; проверено
  `async_generator.js`, `gc_test`, `debug_test`.
- Top-level await ASY-4: module evaluation возвращает Promise<namespace>,
  зависимости/циклы/await, rejection и host-gated resume; проверено
  `modules_test`, `gc_test`.
- Debug API различает `dvsValue`/`dvsMissing`/`dvsUninitialized` через
  `DebugLocalState`/`DebugVariableState`; проверено `debug_test`.
- Debug-контроль жизни `TJSValue`: `DebugValueLifetime` + карантин и
  `EJSValueLifetimeError` для обнаружения забытого `Protect`; проверено
  `protect_test`.
- Хост-события: `RegisterEventHandler`/`UnregisterEventHandler`/`EmitEvent`/
  `ClearEventHandlers`, подписчики — GC-корни; проверено `events_test`.
- Бюджеты исполнения: `StepLimit`/`EvalBudget`, `TimeLimitMs`, `EJSBudgetExceeded`,
  `RequestCancel`/`ResetCancel`; проверки в safe points VM и `ProcessDeferred`/
  `DebugEvaluate`; проверено `budget_test`.
- Лимит памяти: `MemoryLimit`/`MemoryUsed`/`PeakMemory`,
  `EJSMemoryLimitExceeded`, per-engine приблизительный учёт values/strings/env/
  bindings/свойств/dense; проверено `memory_test`, включая deferred-callback и
  worker с собственным лимитом.
- Differential-фаззинг: `scripts/fuzz_compare.py` сравнивает вывод с Node для
  поддерживаемого подмножества (арифметика, строки, массивы, объекты,
  Map/Set, BigInt, typed arrays/DataView, RegExp, JSON, классы/циклы);
  регрессии найденных расхождений — `tests/cases/differential_regressions.js`.
- Host-обёртка потока `TJSEngineRunner`: `src/jsenginerunner.pas`, отдельный
  `TThread` с приватным `TJSEngine`, inbox/outbox, `rrText`/`rrClone`/`rrBoth`,
  `Cancel`/`Pause`/breakpoint-ы/`DebugEvaluate`, модули/top-level await,
  deferred/таймеры, `OnOutput`; проверено `threaded_runner_test`.
- Post-C closeout/W4–W7 (2026-12-23): Waves 1–3 (parameter/body environment,
  early `super`, name inference, named function binding, `extends null`,
  iterator destructuring/`IteratorClose`, object rest single key evaluation,
  `super` pattern target, `for (using ...)`, forward/duplicate named groups и
  `\q` set operations), W4–W7 (direct eval/static-field `super`,
  `DisposableStack`/`AsyncDisposableStack`, `Array.fromAsync`, ephemeron
  WeakMap/symbol GC, CLI module mode, binary FS, SAB grow accounting,
  `console`/source maps/`HeapSnapshotJSON`, host profiler API, UI persistent
  breakpoints, Intl plural/collation metadata/`currencyDisplay:"name"`,
  non-BMP simple case folding, inherited-property IC/shape epoch, direct-stack
  call fast path) и post-C perf-этапы 1–4 (dense Array fast paths, tombstones+MRU,
  лёгкий `RegExpResult`, property/call superinstructions). Тесты `wave1_*`,
  `wave2_*`, `regexp_wave3_named_groups`, `regexp_v_strings`,
  `regexp_nonbmp_fold_stress`, `regexp_r1_stress`, `regexp_w4_residual`,
  `w4_*`, `array_from_async`, `plan_opt`, `tooling_console`, `tooling_w6_test`,
  `intl_w6_test`, `profiler_test`, `sab_w5_test`, `module_cli_test`;
  OrderBook ES5 — основной прикладной benchmark (§24.10.6).
- ES5.1 Test262: 8087/8087 файлов и 15269/15269 запусков;
  актуальный отчёт `tests/test262/report-es5.json`. Курируемый
  supported-subset: 7306/7306 файлов, 14419/14419 запусков,
  `tests/test262/report-es2015.json`; W3-0 debt отсутствует.
  Полный Test262 (rep54, 2026-12-28, подтверждает rep51): **86 165 passed /
  17 587 failed / 103 752 run (83.049%)**, timeout 0, crash 0, parse-error 581,
  294 fixture исключены; `$262.IsHTMLDDA` реализован (84/84),
  `$262.createRealm` — `manual_review` (сканирование rep54: 275 файлов /
  533 expected run в обычном режиме; 551 failed run с createRealm в полном
  прогоне). Артефакты — `tmp/repro/full_after_rep53.*`, отчёт — `bugs/rep54.txt`,
  детали — §24.10.7. Дальнейшие работы —
  post-C стабилизация по §24.10, документационный аудит и отдельная
  multi-realm сессия для `$262.createRealm`.

- Отладчик M14: `DebugEnabled`, breakpoints, step into/over/out, run-to-line,
  stack/locals/this, get/set, `DebugEvaluate`, exception pause; выключен по
  умолчанию.
- M15: mapped/strict `arguments`, `Object.create` со вторым аргументом,
  `Object.defineProperties` по всем собственным именам, locale-методы
  Array/Number/Boolean/String; проверено `arguments.js` и `es5_extras.js`.
- M16: opt-in файловый I/O через `EnableFileSystem`/`DisableFileSystem`,
  `fs.*` с sandbox-root и правами, UTF-8; проверено `fs_test`.
- M17: глобальные JS-timers `setTimeout/setInterval/clearTimeout/
  clearInterval` поверх M13; проверено `deferred_test`.
- M18: полный `DefineOwnProperty` для JS-дескрипторов; проверено
  `define_property.js`.
- M19: дробные radix 2–36 и кратчайшая subnormal-запись в
  `Number::toString`; проверено `numbers2.js`.
- M20: отрицательные class escapes, `\B`/octal в классе и валидация
  `{m,n}`; проверено `regex2.js`.
- M21: multi-digit backrefs и legacy octal fallback; проверено `regex3.js`.
- M22: `Array.length` и mapped `arguments` в descriptor-пути; проверено
  `exotic.js`.
- M23: async callback-формы `fs.*` поверх deferred-очереди; проверено
  `fs_test`.
- M24: Unicode simple case mapping, locale-формы и regex `/i`; проверено
  `unicode.js`.
- M25: полный ArraySetLength; проверено `array_length.js`.
- M26: ES5 WhiteSpace и class ignoreCase; проверено `whitespace.js`.
- M27: Unicode SpecialCasing; проверено `special_case.js`.
- M28: CLI-отладчик `--debug`; проверено `debug_cli`.
- M29: полный RegExp backtracking; проверено `regex4.js` и Node-корпусом.
- M30: direct/indirect eval; проверено `eval2.js`.
- M31: generic Array methods и holes; проверено `array_generic.js`.
- M32: let/const и блочные окружения; проверено `let_const.js`.
- M33: классы без extends/super; проверено `classes.js`.
- M34: стрелочные функции; проверено `arrows.js`.
- M35: class extends/super; проверено `classes2.js`.
- M36: per-iteration let; проверено `let_loop.js`.
- M37: `new.target`; проверено `new_target.js`.
- M38: computed super и receiver getters; проверено `super_computed.js`.
- M39: strict-наследование direct eval; проверено `eval3.js`.
- M40: Date component normalization; проверено `dates3.js`.
- M41: Date.parse offsets/fractions; проверено `dates4.js`.
- M42: computed class methods; проверено `class_computed.js`.
- M43: super setters; проверено `super_set.js`.
- M44: locale-number formatting; проверено `locale_number.js`.
- M45: `++/-- super.x`; проверено `super_set.js`.
- M46: class fields; проверено `class_fields.js`.
- M47: computed class fields; проверено `class_fields_computed.js`.
- M48: class static blocks; проверено `class_static_block.js`.
- M49: super/class-name в static blocks; проверено `class_static_block.js`.
- M50: private fields/methods; проверено `class_private.js`.
- M51: ES6 object literal enhancements; проверено `object_literal_es6.js`.
- M52: array/object spread; проверено `spread.js`.
- M53: call/construct spread; проверено `spread_call.js`.
- M54: default/rest/pattern параметры; проверено `params_es6.js`.
- M55: destructuring declarations/assignments/catch/for-in; проверено
  `destructuring.js`.
- M56: private brand-checking, private-scope и `#x in`; проверено
  `class_private_brand.js`.
- M57: отладочные события, private-aware eval/get/set, CLI-команды;
  проверено `debug_test`/`debug_cli`.
- M58: ES5.1 wrappers/ToObject/this boxing/tags/toFixed/ToUint32/Date/sort;
  проверено `wrappers_es5.js` и `es5_conformance.js`.
- Лексер ES5: литералы, строки/escape, regex-контекст, ASI, Unicode-пробелы.
- Парсер ES5.1: операторы, функции, объекты/массивы, get/set, `switch`,
  `try/catch/finally`, `with`, метки, `for-in`, strict-проверки.
- Компилятор в байт-код, патчинг переходов, hoisting, инлайн-`finally`
  (включая `return`/`break`/`continue`), get/set-литералы, computed `++/--`,
  дизассемблер.
- Стековая VM: окружения, замыкания, mapped `arguments` в non-strict и
  poison `callee` в strict, вызовы/конструкторы, обработчики исключений,
  `with`, `for-in`, `TJSFunctionHost` для вызова script-функций.
- Встроенные объекты: Object (descriptors, keys, create, getPrototypeOf,
  freeze/seal/preventExtensions), Function (`call/apply/bind/toString`),
  Array (основные методы), String (включая regex-методы), Number, Boolean,
  Math, Error, JSON, Date (UTC/getters), RegExp, URI-кодирование,
  `escape/unescape`.
- Глобальные функции: `parseInt`, `parseFloat`, `isNaN`, `isFinite`, `eval`,
  `print`; `Function` constructor; completion value последнего выражения.
- `TJSEngine` — единственный публичный класс; изоляция экземпляров проверена
  многопоточным тестом (`tests/thread_test.lpr`).
- API Pascal-объектов (M12): `WrapObject/BindProperty/BindMethod/BindPublished/
  DetachObject`, value factory; канонический `UndefinedValue` без доступа к
  heap; проверено `tests/host_test.lpr`. Ленивое разрешение неизвестных
  идентификаторов (`OnResolveUnknownIdentifier`) — §15.2.1,
  `tests/lazy_identifier_test.lpr`.
- Память: точный mark & sweep GC значений и окружений, `Protect/Unprotect`,
  `CollectGarbage`, статистика, refcount прототипов, трассируемые bound-функции,
  явный стек фреймов VM; `tests/gc_test.lpr` проверяет сборку и время жизни.
- CLI: `JScript file.js`, `JScript -e "code"`, `JScript --debug file.js`,
  `JScript -h|--help`, REPL без аргументов и line-oriented CLI-отладчик
  (pipe-тесты `repl`, `debug_cli`).
- Все модули `src/*.pas` и CLI имеют заголовочные комментарии; M10 завершён:
  нетривиальные функции и ключевые алгоритмы прокомментированы.
- String/Number/Boolean wrappers M58; `wrappers_es5.js` и
  `es5_conformance.js` входят в suite.

Известные ограничения:

- Direct/indirect `eval` различимы по call-site (M30), strict-контекст direct
  eval передаётся из текущего frame (M39).
- Strict eval создаёт отдельное декларативное окружение; non-strict eval
  разделяет окружение вызывающего/глобальное по правилам ES5.
- `Number.prototype.toLocaleString` использует RTL locale-форматирование;
  `Boolean.prototype.toLocaleString` эквивалентен `toString`. Числовой формат
  зависит от системной locale и остаётся implementation-defined по ES5.
- Unicode case mapping покрывает основные SpecialCasing (ß/ligatures/ŉ/ǰ/final
  sigma), но не полный набор Unicode и не турецкие locale-правила.
- Date: `set*`, locale-методы, overflow-нормализация, ISO offsets/дроби,
  валидация диапазонов и `24:00` реализованы; расширенные/сокращённые
  non-ES5 ISO-формы `Date.parse` остаются ограниченными.
- `Object.defineProperty`/`defineProperties`/`create` реализуют полный
  `DefineOneProperty`, включая `Array.length`, mapped `arguments` и
  ArraySetLength с остановкой на non-configurable индексе.
- RegExp: данные UCD 15.1; emoji string properties (`RGI_Emoji`/`Basic_Emoji`)
  требуют отсутствующего UCD-пакета и остаются accepted debt; simple case
  folding для `i` реализован, включая non-BMP (литералы, классы, property
  escapes, lookaround/backrefs и v-mode string classes); ленивые квантификаторы
  внутри lookbehind требуют backward-матчера. Forward named refs, duplicate
  named group validation и `\q` с set-операциями/negated classes реализованы.
- RegExp: R-1a/R-1b закрыты по ALG-3 (§24.5, §24.10.1b). Pike VM
  обслуживает backref-free/lookaround-free/non-Unicode паттерны без
  nullable-quant; остальные случаи идут через R-1a с per-match лимитами и
  catchable `RangeError: regular expression too complex` вместо stack
  overflow. `RangeError` остаётся на NP-трудных backref-фрагментах и
  fallback-случаях. Тяжёлые generated property-тесты Test262 (`Any`,
  `Assigned`, `Script_*`) остаются вне курируемого среза из-за объёма/данных
  Unicode; их отдельный аудит — задача post-C, а не ожидающий R-1 spike.
- Генераторы/async/destructuring: раздельное parameter/body environment,
  name inference, named function expression binding, ранние ошибки `super`,
  direct eval с лексическим `HomeObject`/`SuperFunc`, `super` в static field
  initializer, iterator-деструктуризация с `IteratorClose`/elision, object rest
  с однократным вычислением ключей, strict async for-await dstr и
  `DisposableStack`/`AsyncDisposableStack` реализованы в W4. Остаются:
  отдельные early errors/края `using` и emoji string properties RegExp.
- `Number::toString`/`toFixed`/`toPrecision` точны для decimal binary double;
  для дробных radix (кроме 10) запись implementation-defined и ограничена
  32 разрядами.
- GC реализован как stop-the-world mark & sweep; поколений и инкрементальности
  нет (accepted debt W7). Сборка идёт в safe points (обратные переходы,
  call/construct), внутри нативных вызовов и активного исключения
  откладывается. WeakMap/WeakSet используют ephemeron-fixpoint, symbol-значения
  собираются с сохранением identity.
- `TJSValue`/`TJSEnv` собираются GC; `TJSFunctionProto` учитываются refcount-ом
  и освобождаются на границах `Evaluate`/GC; bound-функции трассируются.
- Память примитивов переиспользуется через ограниченный free-list; большие
  строки освобождаются при попадании в free-list.
- Производительность bindings оптимизирована: `NameId`, инкрементальный
  sorted-index, единый lookup и Reference-кэш (см. §22.2 п. 3 и
  `docs/PERFORMANCE_PROFILING.md`). Direct binding stores (§15.48),
  числовой array-index `PropertyKey` (§15.49), lazy `arguments`, frame-level
  SEH, прямой доступ к `TList`, inline-декодирование, dense Array (§15.51),
  superinstructions (§15.52), frame slots (§15.53) и MemoryLimit (§15.54)
  внедрены; W7 добавил monomorphic/inherited IC и shape epoch для hot-path
  property lookup. Dynamic/string keys, global/with и host-объекты остаются
  строковыми; главные оставшиеся ограничения — GC/allocator, shape
  transitions и backtracking RegExp.

Ближайшие задачи (в порядке приоритета):

1. Waves 0/1 roadmap, `ASY-1`…`ASY-6`, модули, `MOD-4`/`MOD-5`, `OBJ-4`/
   `OBJ-5`, async iterator helpers, `HOST-5`/`HOST-6` и `ASY-5` закрыты —
   этап A завершён. `BIN-4`/`BIN-1`/`BIN-6`/`BIN-5`/`BIN-2`, ядро
   `OBJ-1`/`OBJ-2`, `HOST-4`, F12, BIN-3, HOST-1 и HOST-3 закрыты; этап B
   завершён. Зависимости и блокеры — §24.10.
2. R-1a/R-1b закрыты (ALG-3), Wave 1–3 post-C closeout закрыты (function/
   destructuring/RegExp). Незаблокированный остаток — принятые долги из
   §24.10, затем GC/allocator, shape/inline caches, call overhead
   (см. §24.3/§24.5/§24.10.1b).
3. Поддержание ES5.1 и курируемого ES2015–ES2026 Test262 в зелёном
   состоянии; timeout не подгонять.
4. Host-обёртка потока `TJSEngineRunner` (§15.83, USER §8.5) реализована;
   host profiler API, `console`, source maps, heap snapshot и UI persistent
   breakpoints реализованы (§15.84/§15.82); DAP/CLI remote остаётся отдельной
   задачей без текущего срока.
6. ES2015–ES2017 без крупного рефакторинга (M59–M61) завершён: методы/Symbol/
   Reflect/`**`/RegExp `y`, `Map`/`Set`/weak-коллекции, `Promise`/
   `queueMicrotask`; генераторы, async/await и модули закрыты. Практическое
   `Intl` закрыто (шесть локалей + программные параметры/JSON/default
   locale; полный CLDR вне плана — решение 2026-12-22); Proxy, BigInt,
   typed arrays, `WeakRef`/`FinalizationRegistry`, host workers,
   fixed-length/growable SAB/Atomics и `normalize` закрыты —
   §15.73/§15.74/§15.76/§15.77;
   практический Unicode RegExp — §15.59.

- `ui/` — Lazarus/LCL пример редактора и отладчика: Run/Debug, persistent
  breakpoint-ы по файлам и история watch-выражений, Step Into/Over/Out,
  Continue/Stop, Call Stack/Locals/Watch/Output, подсветка breakpoint-ов и
  текущей строки. Собирается для Linux и Windows, инструкция —
  `ui/README.md`; см. §15.82.

### 22.1. Закрытые пробелы встраивания

- **[x] Бюджеты исполнения.** Добавить `StepLimit`, `TimeLimit`/`EvalBudget` и
  `EJSBudgetExceeded`; проверять бюджет в safe points VM (обратные переходы,
  вызовы, циклы) и в `ProcessDeferred`/`DebugEvaluate`. Без этого
  `while(true){}` в UI-потоке вешает приложение.
- **[x] Отмена исполнения.** Явный `Cancel`-флаг/токен, проверяемый в тех же
  safe points; API `RequestCancel`/`ResetCancel`, документировать
  взаимодействие с бюджетами и повторным запуском.
- **[x] Контракт `Protect`.** Явно зафиксировать: `TJSValue` нельзя хранить в
  Pascal-поле между вызовами без `Protect`/достижимости из JS-объекта.
  Добавить debug-режим/диагностику забытого `Protect` (например, проверка
  живых значений при GC/детект use-after-free в debug-сборке).
- **[x] M13.4.** Кросс-поточная постановка `PostCall`/`PostMessage`: очередь
  per-engine, маршалинг UI↔worker без прямого вызова `TJSEngine` из чужого
  потока; определить владение `TJSValue` и токены отмены между потоками.
- **[x] Хост-события.** API `RegisterEventHandler`/`UnregisterEventHandler`/
  `EmitEvent` (или аналоги) вместо ручной сборки `PostCall`/`PostMessage`.
- **[x] Отладка TDZ.** `DebugLocalValue`/`DebugGetVariable` должны различать
  отсутствующую переменную и binding в TDZ/неинициализированном состоянии;
  ввести отдельный статус/исключение вместо `undefined`.
- **[x] `DetachObject` и `UserData`.** Определить контракт: кто владеет
  `UserData`, вызывается ли финализатор, очищается ли поле, что видит
  wrapper после detach; отразить в API и мануале.
- **[x] Документация интеграции.** Добавить в `USER_API_MANUAL.md` разделы:
  «Защита от зависания / бюджеты исполнения», «Интеграция с приложением»
  (Document/Layer/Selection, lifecycle wrapper-а при удалении объекта,
  когда `TJSArray`, а когда array-like host-объект, undo/redo, закрытие
  документа с живыми скриптами, event loop без ошибки со старым `HostNowMs`);
  добавлен расширенный раздел §8.3 «Интеграция с приложением» с полным
  каркасом сессии, событиями, бюджетами, Protect/GC, коллекциями, undo/redo,
  закрытием документа и чек-листом.
- **Поддержание Test262.** ES5.1-срез полностью зелёный (8087/8087 файлов,
  15269/15269 запусков, timeout 40с). Новые изменения проверяются полным
  прогоном; timeout не подгоняется под отдельные тесты.

### 22.2. Рекомендации внешнего аудита

Приоритеты сформированы по влиянию на пригодность движка к реальному
встраиванию, а не по объёму кода.

- **[x] 1. Продуктовая обвязка.** Добавлены `README.md`, `LICENSE` (MIT),
  `.gitignore`, GitHub Actions CI (`build` + `run_tests` + smoke benchmark)
  и `scripts/package_release.sh` с версией по дате сборки, checksum и
  составом: бинарник, `src/`, `docs/`, `bench/`, `tests/`, `README`,
  `LICENSE`, скрипты сборки. Проверено локально: `./compile.sh`,
  `./tests/run_tests.sh`, release-архив
  `dist/jscript-2026.12.13-linux-x86_64.tar.gz` + SHA-256. Первый
  запуск GitHub Actions будет после push; локальные команды workflow
  проверены.
- **[x] 2. Кросс-движковые бенчмарки.** Добавлены ES5.1-совместимый
  `bench/bench.js` и `bench/run_compare.py`: loop, call, bindings,
  property, array, regexp; runner сам находит CorvusJS/QuickJS/Duktape/
  MuJS/BESEN/JerryScript/Node, печатает Markdown-таблицу median-ов
  (`ops/sec`) и `--verbose` фиксирует команду и пути движков. Первый срез
  выполнен на CorvusJS, QuickJS 2021.03.27, Duktape 2.7.0, MuJS 1.3.3,
  BESEN (commit `a9985c9`, локальная сборка FPC `-O2`, JIT) и Node
  20.20.2; отчёт, методика и ограничения —
  `docs/CROSS_ENGINE_BENCHMARKS.md`, сырой вывод —
  `tmp/bench_compare_system.md`. Node помечен как JIT-верхняя граница,
  а не честное сравнение с интерпретаторами. CorvusJS ожидаемо медленнее
  всех интерпретаторов на базовых операциях; BESEN быстрее CorvusJS на
  `loop`/`call`/`bindings`/`property`/`array`/`regexp`, но медленнее
  Duktape/MuJS на большинстве замеров. Главные кандидаты — property
  lookup, разреженные массивы и call overhead.
- **[x] 3. Плотные массивы, property lookup и call overhead (кандидаты 0–4 внедрены).** Отдельный
  этап производительности: direct binding stores, dense elements для Array,
  `NameId`/shape для свойств, inline caches для hot-опкодов, call overhead.
  Профилирование завершено: методика, baseline, чистые категорийные
  callgrind-данные и план — `docs/PERFORMANCE_PROFILING.md`. Старые
  категорийные цифры были искажены общим setup `propertyObject`/
  `propertyArray` и заменены чистыми `prof2`/`cg2` замерами. Callgrind
  показал: `TJSNameReference` — 36.99% в `loop`, 22.35% в `property`,
  20.96% в `array`, 16.87% в `call`; `PropertyKey` — 29.97% в `array` и
  22.21% в `property`; `MakeArguments` — 27.49% в `call`; SEH — 8.52–11.48%
  во всех категориях. Кандидат 0 реализован: `TJSFunctionProto.HasDynamicScope`
  вычисляется pre-scan-ом AST до генерации кода; без `with`/direct `eval`
  identifier-assignment/update используют `opLoadName`/`opStoreName`, иначе
  сохраняется `TJSNameReference`. Benchmark median: `loop` 3.34×, `property`
  2.22×, `array` 2.02×, `call` 1.49×, `regexp` 1.48×, `bindings` 1.27×.
  Повторный callgrind не находит `TJSNameReference`. Кандидат 1 реализован:
  канонический array index в `TJSValue.PropertyKey` форматируется через
  `IntToStr`, минуя общий `JSNumberToString`; `PropertyKey` упал до 5.85%
  (`array`) и 5.66% (`property`) в callgrind. Кандидат 2 реализован:
  `TJSFunctionProto.NeedsArguments` выставляется компилятором, arrows
  наследуют owner, direct eval/with форсируют флаг, отладчик сохраняет
  `arguments` в кадре; `MakeArguments` исчез из `call`/`bindings`.
  `RunFrame` инлайнит `DebugActive`, затем использует один frame-level `try`
  вместо per-instruction SEH. Hot accessors `TList` читают `List^[i]`,
  line lookup использует `PPointerList`, опкод/операнд читаются напрямую.
  `TJSValueStack` использует TList как буфер с явным `FUsed` и кэшем
  `PPointerList`; line lookup кэширует `FLineData` и проверяет соседние
  записи. Dense elements Array реализованы с materialize/fallback на
  property map, holes/length и sparse `TJSArguments`. Пилот superinstructions
  (`post/pre inc/dec name`, `bit_and/or_const`) убрал часть dispatch.
  Frame slots и fused slot-опкоды убрали локальный env/binding и часть
  dispatch; добавлен per-engine лимит JS-heap. От исходного baseline:
  `loop` 10.24×, `call` 13.51×, `bindings` 9.55×, `property` 8.95×,
  `array` 11.55×, `regexp` 1.65×. Application benchmark 18.8→26.1 ticks/s.
  Финальный perf: IPC 1.57→1.77, cache-misses 127.1M→27.69M (44.52%→11.50%).
  Test262 8087/8087 файлов, 15269/15269 запусков.
- **[x] 4. Безопасность недоверенного кода.** Лимит памяти JS-heap
  реализован (§15.54), катастрофический RegExp защищён `RegExpStepLimit`/
  `RegExpStackLimit` и перехватываемым `RangeError` (R-1a/R-1b, §24.10.1b);
  добавлены differential-фаззинг `scripts/fuzz_compare.py` против Node для
  поддерживаемого подмножества (арифметика, строки, массивы, объекты,
  Map/Set, BigInt, typed arrays/DataView, RegExp, JSON, классы/циклы) и
  проверки комбинаций `MemoryLimit` с deferred-очередью и worker-ом в
  `tests/memory_test.lpr`; `tests/cases/differential_regressions.js` фиксирует
  найденные расхождения (`String.prototype.at`, `Array.prototype.slice` с
  отрицательными границами, `split` с пустым RegExp).
- **[x] 5. ES6-конформанс.** `tests/test262/run_es2015.py` — курируемый
  supported-subset: **7306/7306 файлов, 14419/14419 запусков** (sloppy/strict,
  harness, отчёт `report-es2015.json`; включены `BigInt`, BigInt-литералы,
  ArrayBuffer/DataView/typed arrays, `Float16Array`, base64/hex,
  detached/resizable/transfer, Proxy, WeakRef/FinalizationRegistry,
  SharedArrayBuffer/Atomics, `String.prototype.normalize` и др.).
  Исключаются на этапе отбора: `intl402`/полный CLDR-Intl, immutable
  ArrayBuffer, тяжёлые generated property-тесты RegExp, кросс-realm/harness,
  модули и неподдерживаемые features — они учитываются в отчёте, а не
  считаются ошибками реализованного подмножества. Собственные регрессии
  M59–M61 — `es6_builtins_1/2`, `collections_es6`, `promise_es6`,
  `es6_coverage`, `es6_robustness`, `gc_test`.
- **[x] 6a. Host thread wrapper.** `TJSEngineRunner` реализован (§15.83,
  USER §8.5): отдельный поток, inbox/outbox, `rrText`/`rrClone`/`rrBoth`,
  `Cancel`/`Pause`/debug-команды, модули/top-level await, deferred/таймеры,
  тест `tests/threaded_runner_test.lpr`.
- **[x] 6b. Tooling.** Реализованы `console`, Source Map v3 registry, mapped
  debugger/error coordinates, `HeapSnapshotJSON`, runtime profiler host API и
  UI persistent breakpoints (§15.84, §15.82); DAP/remote остаётся отдельной
  задачей (см. §24.10).
- **[x] 7. Runtime-минимум.** `Map`/`Set`/`WeakMap`/`WeakSet` и
  `Promise`/`queueMicrotask` реализованы (M60/M61, §15.55), генераторы —
  ASY-1 (§15.60), `async/await` — ASY-2 (§15.61), async iteration — ASY-3a
  (§15.62), async generators — ASY-3b (§15.63), модули — MOD-1/MOD-2/MOD-3
  (§15.64), top-level await — ASY-4 (§24.9), BigInt — BIN-4 (§15.73),
  `WeakRef`/`FinalizationRegistry` — HOST-4 (§15.77), host worker runtime —
  F12 (§15.78). `Proxy`/`Proxy.revocable` реализованы полностью (ловушки и
  invariant-матрица); практическое `Intl` закрыто (шесть локалей +
  программные параметры/JSON/default locale; расширенный stub-совместимый
  `Intl` API — §15.81; полный CLDR вне плана);
  не пытаться догонять весь ES2020.

Правило для этого раздела: пункт переводится в `[x]` только после
проверки в чистом окружении и обновления README/руководства.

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

### 24.1. Чекпойнт

- Последние этапы: ASY-4 (top-level await), ASY-1…ASY-3b,
  MOD-1/MOD-2/MOD-3 (модули), OBJ-3/RE-10 (well-known symbols),
  `5bd40b9` (документация/handoff), `5a71a9c` (Unicode RegExp),
  `97bbbd6` (ES2019–ES2026 syntax/library/iterators), `69e4b58`
  (roadmap ES2018–ES2026+).
- Waves 0/1 roadmap, ASY-1…ASY-4 и MOD-1/MOD-2/MOD-3 закрыты в практическом
  объёме; добавлены TLA-сценарии и edge-тесты ES2019–ES2026. Все штатные
  прогоны зелёные: `./tests/run_tests.sh`, ES5.1 Test262 8087/8087
  (15269/15269), курируемый supported-subset 7306/7306 (14419/14419).
- Unicode-таблицы RegExp: `src/jsunicode.pas`, генератор
  `python3 scripts/gen_unicode_regex.py`; данные UCD 15.1, emoji string
  properties (`RGI_Emoji`/`Basic_Emoji`) намеренно не включены.
- Актуальный план и блокеры после ASY-4 — §24.10 и `FUTURE_ES_FEATURES.md` §11.

### 24.2. ASY-1…ASY-3b: генераторы, async/await, async iteration и async generators (реализовано)

`ASY-1` (генераторы), `ASY-2` (`async`/`await`), `ASY-3a` (async iteration) и
`ASY-3b` (async generators) закрыты. Реализация: resumable `RunFrameCore`,
`TJSFrame.SuspendedStack`, `TJSGenerator`/`TJSAsyncContext`/
`TJSAsyncGenerator`, `opGeneratorStart`/`opYield`/`opYieldStar`/
`opAsyncYieldStar`/`opYieldCheckReturn`/`opAwait`, `%GeneratorPrototype%`/
`%GeneratorFunction%`, `%AsyncFunction%`, `%AsyncGeneratorFunction%`,
Promise-host и микрозадачный resume; подробности — §15.60–15.63 и
§24.6–24.7, §24.9.

Рассмотренные варианты:

1. **Вынести instruction loop в resumable-метод.** Один большой `case`
   диспетчера уже есть; можно вынести его в `ExecuteFrameLoop(Frame,
   CanSuspend)`, сохранять/восстанавливать `PC`, операндный стек, `EnvStack`,
   `TryDepths`, `Slots`, `Arguments`, `this`, `NewTarget`. Плюс: без
   дублирования диспетчера. Минус: крупный механический рефакторинг
   `RunFrame` (~1500 строк).
2. **Исключение `EJSYield` и сохранение кадра.** `opYield` бросает
   `EJSYield(value, NextPC)`; `RunFrame` для generator-прототипа ловит его,
   передаёт владение `TJSFrame` объекту-генератору и не освобождает кадр.
   На resume кадр возвращается в `FFrames`, восстанавливается стек и
   выполнение продолжается. Плюс: минимальные правки вокруг существующего
   цикла. Минус: `throw/return` через `finally` и `yield*` требуют отдельной
   проработки; GC должен трассировать приостановленный кадр.
3. **Компиляторный state-machine transform** (сегменты функции + скрытое
   состояние). Плюс: без VM suspension. Минус: сложная трансформация
   control flow/`try`/`finally`; выше риск семантических ошибок.

**Принятое решение (ASY-1, реализовано).** Выбран вариант 1: единый
`RunFrameCore`, который штатно приостанавливается на `yield` без исключений.
При suspend сегмент операндного стека копируется в
`TJSFrame.SuspendedStack`, кадр снимается с `FFrames` и передаётся объекту-
генератору; при resume значения возвращаются в `FStack`, а абсолютные
`TryDepths`/`Base` корректируются на новую глубину. Кадр, окружения,
`Slots`, `Arguments`, `Completion`, `PC`, `TryDepths` и делегированный
итератор трассируются GC; приостановленный кадр остаётся достижимым через
объект-генератор.

Реализована полная семантика ES2015: `function*` (declarations, expressions,
object/class methods), `yield`/`yield*`, `next/return/throw`,
`Symbol.iterator`, `for-of`, `try/catch/finally` через yield, проброс
`return()`/`throw()` в делегированный итератор и корректное закрытие.
Отладчик поддерживает паузы/шаги внутри генератора и resume без потери
кадра. `async`/`async generators` реализованы в §15.61/§15.63.

### 24.3. Известные ограничения RegExp (R-1a/R-1b закрыты)

- R-1a explicit-stack VM и R-1b tagged Pike VM реализованы (§24.5,
  §24.10.1b). Pike VM обслуживает backref-free/lookaround-free/non-Unicode
  паттерны без nullable-quant; остальные (Unicode, lookaround, backrefs,
  nullable-quant) идут через R-1a.
- На NP-трудных backref-фрагментах сохраняется per-match бюджет и catchable
  `RangeError` (нет SIGSEGV).
- Unicode-данные 15.1 против Unicode 17 в части generated-тестов; emoji
  string properties требуют отсутствующего UCD-пакета; simple case folding
  для `i` реализован, включая non-BMP (включая property escapes). Forward
  named refs, static duplicate validation и `\q` set-операции/negated classes
  реализованы.
- Дальнейшая оптимизация: inherited IC/shape epoch и direct-stack call уже
  внедрены в W7; оставшиеся направления — GC/allocator, shape transitions,
  compare/jump fusion и backtracking RegExp.

### 24.4. Как продолжать

1. Прочитать `AGENTS.md`, этот раздел и `docs/FUTURE_ES_FEATURES.md` §11.
2. Для нового крупного этапа сначала обновить дизайн здесь.
3. Реализовывать в `src/`, добавлять `tests/cases/*.js + .expected`.
4. Перед завершением: `./compile.sh`, `./tests/run_tests.sh`, ES5/ES2015
   Test262, обновить `ARCHITECTURE.md`/`USER_API_MANUAL.md`/`AGENTS.md`.

### 24.5. R-1: защита RegExp и ALG-3 (закрыт)

**Статус:** защита реализована (W3-0); C0 (2026-12-22) расширил итеративный
путь, затем **R-1a/R-1b закрыты** по ALG-3. Простые атомы и branchless-группы
идут итеративным путём; Pike VM даёт линейный путь для backref-free/
lookaround-free/non-Unicode паттернов, R-1a и per-match лимиты обслуживают
остальные случаи. **ALG-3 (гибрид) реализован**: Pike VM с тегами на
регулярном (backref-free) фрагменте и explicit-stack backtracking VM с
undo-log + мемоизацией для backrefs. Полная explicit-stack переработка как
отдельный проект не требуется; остаточный fallback на R-1a сохраняет
per-match бюджет и catchable `RangeError` на NP-трудных фрагментах.
**Диагноз, варианты и «целевая схема» ниже — исторический контекст до
реализации ALG-3; актуальная схема — §24.10.1b.**

**Диагноз.** Переполнение вызывает не глубина AST (она ограничена шаблоном),
а рекурсия по длине subject в continuation-матчере:

- `MatchQuantCont` (`src/jsregex.pas:2381`) создаёт `TRegQuantCont` и вызывает
  `MatchAtomCont`; `MatchAtomCont` вызывает `ACont.Run(pos)`, а
  `TRegQuantCont.Run` (`src/jsregex.pas:558`) снова входит в
  `MatchQuantCont`. На каждый повтор `*`/`+` — несколько нативных кадров.
- В каждом кадре лежит локальная копия `Saved: TRegCaps` (`array[0..200]`,
  `src/jsregex.pas:112`), то есть ~2 КБ на повтор. Это снижает порог падения.
- `MatchSeqCont` ↔ `TRegSeqCont.Run` (`src/jsregex.pas:2359`, `:516`)
  рекурсивны по числу термов шаблона; вложенные группы/lookahead — по глубине
  шаблона.
- Lookbehind (`src/jsregex.pas:2549`) внутри continuation-матчера вызывает
  старый рекурсивный `MatchAlt` → `MatchSeq`/`TryQuant`
  (`src/jsregex.pas:2236`, `:2262`), поэтому lookbehind с `a*` по большому
  тексту также переполняет стек.
- `ExecAt` (`src/jsregex.pas:2641`) в неглобальном режиме перебирает стартовые
  позиции; это не про стек, но даёт O(n²) на части шаблонов.

Эмпирическая проверка текущего бинарника: `/a*/` на `'a'.repeat(2000)` — ok,
на `'a'.repeat(4000)` — SIGSEGV; `/.*/`, `/[^z]*/`, `/(a)*/`, `/(ab)*/`,
`/(?=(a*))a*/` на 20000 — SIGSEGV. Простая замена указателей в существующих
continuation-объектах недостаточна: их `Run` всё равно вызывает матчер
рекурсивно. Явный стек кадров — вероятный кандидат, но окончательный выбор
делается после сравнения вариантов и замеров.

**Решение ALG-3 (2026-12-22, зафиксировано до реализации).**

ECMAScript RegExp с backreferences не регулярен: задача сопоставления
NP-полна (Meyer–Fisher). Поэтому «гарантированно без ошибок» формулируется
строго: (1) **никогда не падать** — никакого нативного stack overflow /
SIGSEGV, (2) **никогда не давать ложный RangeError и не зависать** на всём
регулярном подмножестве (без backrefs) — доказательная линейная граница,
(3) **только на NP-трудном фрагменте с backrefs** — детерминированный,
перехватываемый `RangeError` при исчерпании per-engine бюджета (промышленный
стандарт: V8 Irregexp, JSC YARR, SpiderMonkey, PCRE2).

Рассмотренные варианты (без оглядки на существующий код):

- ALG-1 — explicit-stack backtracking VM + undo-log захватов: полная
  ES-семантика, никакой рекурсии по длине subject, но экспоненциальный
  худший случай на катастрофических паттернах → бюджет/`RangeError`.
- ALG-1m — ALG-1 + мемоизация провалов `(continuation, позиция, флаги)`
  для хвостов без backrefs: **O(m·n)** время, O(m·n) память; провал
  backref-free хвоста не зависит от захватов, для хвостов с backrefs
  мемоизация отключается.
- ALG-2 — Thompson NFA / Pike VM с тегами (Laurikari): **O(m·n) время,
  O(m) память** на всём backref-free фрагменте, бюджет не нужен; backrefs
  невозможны принципиально.
- ALG-3 — гибрид: статический анализ → без backrefs **ALG-2**, с backrefs
  **ALG-1/1m** с бюджетом. Полная семантика + доказательная гарантия на
  регулярном подмножестве. **Выбран.**
- ALG-4/5 — lazy/tagged DFA и производные Брзозовского: линейная гарантия
  только для регулярного фрагмента, сложные теги/lookaround/backrefs;
  не принимаются как базовый движок.

Порядок внедрения: **R-1a (ALG-1m)** → **R-1b (ALG-2)**, детали —
§24.10.1b. C0 остаётся закрытым префиксом (быстрый итеративный путь для
простых атомов/branchless-групп сохраняется как часть R-1a/R-1b).

**Целевая схема explicit-stack контура (ALG-1m).**

1. Парсинг и AST (`TRegAlternation`/`TRegSequence`/`TRegTerm`/`TRegNode`)
   сохраняются.
2. Рекурсивные `MatchSeqCont`/`MatchQuantCont`/`MatchAtomCont`/`MatchAltCont`
   и старые `MatchSeq`/`TryQuant`/`MatchAtom`/`MatchAlt` заменяются одним
   итеративным драйвером. Драйвер хранит:
   - стек кадров продолжения (последовательность, группа, квантор,
     lookaround, final);
   - стек точек возврата (альтернатива/повтор) с позицией subject и меткой
     undo-log.
3. Кадры и точки возврата — по правилам проекта: классы-наследники `TList`
   либо упакованные записи в `TMemoryStream`; без дженериков и динамических
   массивов. Для повторяющихся кадров допускается пул/переиспользование,
   чтобы `*` на 10^6 символов не создавал 10^6 объектов.
4. Захваты — undo-log: каждое изменение `FCaps[group]` пишет старую
   `TRegCap`; точка возврата хранит метку, откат идёт до метки. Это убирает
   копирование всего `TRegCaps` на каждый кадр.
5. `ClearCapsInNode` заменяется заранее вычисленным (при компиляции шаблона)
   списком индексов групп атома; сброс выполняется перед повторной попыткой
   квантора.
6. Lookaround выполняется вложенным запуском драйвера; нативная рекурсия
   остаётся только по глубине шаблона (ограничена), но не по длине subject.
   Lookbehind перестаёт использовать старый матчер; перебор стартовых позиций
   остаётся в Pascal-цикле, при наличии конечной max-width кандидаты
   ограничиваются `[APos - maxWidth, APos]`.
7. `TJSRegExp.ExecAt` сохраняет текущую сигнатуру и контракт (`AMatchStart`,
   `AMatchEnd`, захваты, `lastIndex`), чтобы `jsstdlib`/`jsvm` не менялись.
8. Positive lookahead по-прежнему атомарен (текущая семантика), zero-length
   защита повторяется, backref на несопоставленную группу даёт пустую строку.

**Per-engine лимиты.** Поля добавляются в per-engine heap (или иной
per-engine владелец без глобального состояния) и публикуются через
`TJSEngine`; `TJSRegExp` получает их при создании из `AHeap`:

- `RegExpStackLimit: Int64` — максимум одновременно живых кадров/точек
  возврата на один матч;
- `RegExpStepLimit: Int64` — максимум шагов матчера (потребление/возврат)
  на один вызов `ExecAt`.

Предлагаемые начальные значения: `RegExpStackLimit = 1_000_000`,
`RegExpStepLimit = 100_000_000`; точные значения уточнить по замерам памяти и
времени при реализации. `0` означает «без явного лимита». Превышение даёт
`EJSThrow` с `RangeError: regular expression too complex` (скрипт может
поймать), а не SIGSEGV. Счётчики сбрасываются на каждый `ExecAt`; в
глобальных `replace`/`matchAll` каждый шаг цикла получает свой лимит.

**Связь с историческими кандидатами A–D.** A (специализированный итеративный
скан) реализован в C0, но не закрывает `(a|b)+` и lookbehind; B (общий
explicit-stack драйвер поверх AST) стал основой ALG-1m; C (байткод/VM)
рассматривается как следующий шаг эволюции, но не обязателен для
детерминированного Defunctionalization CPS; D (ограничение рекурсии)
отвергнут как порождающий ложные `RangeError`. Выбор зафиксирован выше
(ALG-3); критерии — отсутствие stack overflow/SIGSEGV и семантических
ошибок, доказательная граница для backref-free, сохранение всех RegExp-режимов,
приемлемая скорость на `regexp`/app-level.

**Семантика, которую обязательно сохранить.** Жадные/ленивые кванторы;
порядок альтернатив; атомарный positive lookahead; negative lookahead/
lookbehind; восстановление/сброс захватов между итерациями; backreferences;
inline-модификаторы `(?i:...)` и т.п.; `s`/`m`/`i`/`u`/`v`; работа по
кодовым единицам UTF-16 и surrogate pairs; `d`-индексы и named groups.

**Порядок работ.**

1. Проанализировать и сравнить варианты A–D, сделать прототипы/замеры,
   зафиксировать выбранный быстродействующий вариант без ошибок/регрессий;
   обновить этот раздел/статус R-1 и при необходимости `AGENTS.md`.
2. Ввести структуры кадров/точек возврата и undo-log в `src/jsregex.pas`.
3. Переписать существующие `Match*Cont` в итеративный драйвер; удалить
   рекурсивные `MatchSeq`/`TryQuant`/`MatchAtom`/`MatchAlt`.
4. Перевести lookbehind на драйвер; сохранить lookaround-семантику.
5. Добавить per-engine лимиты и `RangeError`-исключение; опубликовать
   свойства в `TJSEngine` и `docs/USER_API_MANUAL.md`.
6. Добавить регрессионный тест на длинный subject 10^6 code units (фактически
   `tests/cases/regexp_large_quantifier.js`): `.*`, `.*?`, `[^"]*`, `a*`,
   `(ab)*`, `(a|b)+`, `(?:a+b)*`, `(?<=...)`, backrefs, named groups, `d`;
   проверить отсутствие падения и корректные захваты/индексы.
7. Добавить per-engine limit-тест (расширен `tests/budget_test.lpr`): превышение
   лимита даёт `RangeError`, а не падение.
8. Прогнать `./compile.sh`, `./tests/run_tests.sh`, ES5.1 и ES2015–ES2026
   Test262; проверить `bench/run_compare.py` на `regexp` и app-level, чтобы
   не допустить регрессии.
9. Обновить `ARCHITECTURE.md` (§11, §15.19, §22/§24), `USER_API_MANUAL.md`,
   `PERFORMANCE_PROFILING.md`, чек-лист §19; убрать формулировку о
   «рекурсивном continuation-матчере» после завершения.

**Риски и ограничения.**

- Если выбран explicit-stack, он переносит риск со stack overflow на рост
  heap: на патологических шаблонах память всё равно может закончиться,
  поэтому лимиты обязательны.
- Катастрофический backtracking (`(a+)+$` и т.п.) не исчезает: лимит шагов
  ограничивает время, но не даёт полиномиальной гарантии.
- O(n²) перебор стартовых позиций в неглобальном режиме остаётся; его
  оптимизация (анализ обязательного литерала/префикса) — отдельная задача.
- Основной риск — семантика захватов и атомарности lookahead; её нужно
  фиксировать тестами до и после переписывания.
- Лимиты не должны быть глобальными: только поля per-engine, без
  синглтонов и разделяемого состояния.

### 24.6. ASY-2: async/await (реализовано)

**Статус:** реализовано после ASY-1. Async generators, `for await...of` и
top-level await реализован в ASY-4 (§24.9); не смешивать с ASY-2/ASY-3a.

**Модель исполнения.** Async-функция использует тот же resumable
`RunFrameCore`, что и генератор, но тело стартует синхронно при вызове и
сразу возвращает Promise. `await` — новая точка приостановки (`opAwait`):
значение операнда передаётся в Promise, кадр снимается с `FFrames`, а
возобновление выполняется реакцией Promise через очередь микрозадач. При
fulfilled-реакции `await` возвращает значение, при rejected — вводит
исключение в точку `await`; `try/catch/finally` работают обычными
VM-обработчиками. `TJSFrame`/`TJSAsyncContext` трассируются GC; контекст
держит кадр и result Promise, а реакции — контекст.

**Интеграция с Promise.** `jsvm` не зависит от `jspromise`: вводится
`TJSAsyncHost` (создать Promise, resolve/resolve-value, добавить реакцию,
settle), реализация — в `TJSPromiseSupport`. Это сохраняет текущий порядок
модулей и per-engine состояние. `await` на не-Promise значении всё равно
уходит в микрозадачу по правилам Promise reaction.

**Синтаксис/ранние ошибки.** Async function declarations/expressions,
object/class/static async methods, async arrows (`async x =>`,
`async (x) =>`); `await` только внутри async-тела, запрещён в параметрах и
nested non-async функциях; async generators реализованы в §15.63.
Async-функции не конструкторы и не имеют собственного `prototype`.

**Реализация/тесты.** Поддержаны async functions/arrows/methods, `await` как
suspension point, fulfilled/rejected resume, `try/catch/finally`, await в
циклах, возврат Promise/adoption, `%AsyncFunction%`, микрозадачи,
`this`/`arguments`, GC и debugger. Тесты: `tests/cases/async_await.js`,
`gc_test`, `debug_test`; курируемый Test262-срез расширен async-путями
(7306/7306 файлов, 14419/14419 запусков). Ранние ошибки `super` в async
function/arrow и generated `dstr`, strict async for-await dstr закрыты в
Wave 1–4.

### 24.7. ASY-3a: async iteration (реализовано)

`for await...of` компилируется в скрытую переменную итератора, `await
next()` и обычное присваивание/паттерн; break/return/выход из внешних циклов
выполняют `await iterator.return()`. `Symbol.asyncIterator` добавлен в heap;
при его отсутствии sync-iterable оборачивается в Async-from-Sync iterator,
который await-ит `value` каждого результата. Async generators (`async
function*`) реализованы в §15.63; top-level await — в §24.9.

### 24.8. MOD-1/MOD-2/MOD-3: модули ES2015 (реализовано)

Module goal (`TJSProgram.IsModule`), AST/import/export, `jsmodules.pas`,
live-binding alias-ы, линковка с циклами, per-engine кэш, namespace и
host-loader callbacks (`EvaluateModule`/`OnModuleResolve`/`OnModuleLoad`)
реализованы; подробности — §15.64. Тест — `tests/modules_test.lpr`
(named/default/namespace, `export *`, live bindings, циклы, namespace
descriptors, block functions, кэш, top-level `this`/var и запрет записи в
импорт). Dynamic `import()`/`import.meta` реализованы в MOD-4 (§15.65),
import attributes/JSON-модули — в MOD-5 (§15.66); top-level await — §24.9.

### 24.9. ASY-4: top-level await (реализовано)

**Решение по контракту.** Module evaluation переведена на асинхронную
модель ECMA: `TJSEngine.EvaluateModule(ASource, ASpecifier)` сохраняет имя и
тип `TJSValue`, но теперь возвращает **Promise**, который fulfills-ится
namespace-ом корневого модуля. Один и тот же specifier при повторном вызове
возвращает тот же Promise и не перезапускает evaluation. Это осознанный
breaking change; sync-вариант не сохраняется. Promise возвращается и для
модулей без top-level await, что делает контракт единообразным; parse/load/
instantiate/link-ошибки по-прежнему синхронные (`EJSSyntaxError`/
`EJSCompileError`/`EJSThrow`), а execution/TLA-ошибки приходят rejection-ом.
`LastError` остаётся каналом синхронной границы, не заменяет rejection.

**VM.** Нельзя использовать `TJSVM.Execute`/`RunFrame` для TLA-модуля:
`RunFrame` освобождает кадр в `finally` (`jsvm.pas`). Вводится внутренний
async-module entry по образцу `CreateAsyncCall`/`ResumeAsync`: completion
Promise, `TJSAsyncContext`, `StartAsyncAwait`, suspend/resume, traced frame и
Pascal-callback о завершении. Новый опкод не нужен: `opAwait` уже
приостанавливает кадр, если module-proto помечен async. Модуль без TLA
проходит тем же entry и завершается синхронно.

**Парсер/компилятор.** `await` разрешается только на верхнем уровне module
goal (`FModuleGoal` + `FFunctionDepth = 0`), не внутри nested non-async
функций, class field initializer и не в script goal. `for await` на верхнем
уровне модуля разрешается по тем же правилам. `TJSProgram.HasTopLevelAwait`
и `TJSFunctionProto.IsAsync` для module-proto позволяют `CompileAwait`
принять модуль.

**Граф модулей.** `TJSModuleRecord` получает completion Promise, флаги
settled/rejected, error value и список ожидающих модулей. DFS сначала
запускает зависимости; зависимости вне текущего cycle-стека ожидаются через
Promise, cycle-edge не ожидается. `jmsEvaluating` больше не означает
«готово»: после settle запись становится `jmsEvaluated`/`jmsErrored`, а
ожидающие продолжаются/отклоняются. Namespace по-прежнему создаётся до
execution, поэтому его identity стабильна.

**Границы выполнения.** Старт evaluation идёт под текущим budget
`EvaluateModule`; продолжение после `await` — в `DrainMicrotasks` или
`ProcessDeferred`, без фоновых потоков. Если host-gated Promise ещё не
разрешён, module Promise остаётся pending. Paused debugger откладывает
resume; ошибка одной микрозадачи не ломает очередь. Pending context/Promise
обязаны быть GC-корнями, кадр освобождается только после settle.

**Блокировки/риски, которые учитываются в реализации.** (1) breaking API и
обновление всех примеров/тестов; (2) sync `RunFrame` не переживает suspend;
(3) циклы + TLA требуют разделения «in progress» и «dependency settled»;
(4) rejection нельзя терять в `LastError`; (5) бюджет/отмена/отладчик между
boundary; (6) host обязан крутить `ProcessDeferred` для внешних Promise;
(7) на этапе ASY-4 CLI ещё не имел module-режима, поэтому TLA-тесты жили в
`tests/modules_test.lpr` (W5 добавил CLI module mode и `module_cli_test.sh` для
TLA через `--module`/`.mjs`); (8) документальные имена статусов должны
совпадать с `TJSModuleStatus`.

**Тесты ASY-4.** `tests/modules_test.lpr`: resolved/не-Promise await,
caught/uncaught rejection, порядок графа, цикл с await, `for await`,
host-gated Promise через `ProcessDeferred`, GC между boundary, повторный
вызов (тот же Promise), запрет TLA в script goal, nested non-async функции,
class field и static block. Дополнительно в том же этапе — компактные
post-ES2017 edge-тесты для Promise/Error, String matchAll/replaceAll,
Iterator/Set и RegExp indices/backreference.
### 24.10. Актуальный план и блокеры

План синхронизирован с `docs/FUTURE_ES_FEATURES.md` §11. W3-0, этап A,
этап B, HOST-4, F12, BIN-3, HOST-1 и HOST-3 закрыты. Все этапы C
(`C0`…`C4b`) закрыты; in-scope остаток Test262 после rep54 (подтверждает
rep51) — только `$262.createRealm` (`manual_review`, запланирован отдельной
multi-realm сессией), остальные failed runs относятся к out-of-scope/accepted
debt.
Stage D остаётся внешне заблокированным. Каждый пункт завершается зелёными
`./compile.sh`, `./tests/run_tests.sh`, релевантным Test262-срезом и
обновлёнными `ARCHITECTURE.md`/`USER_API_MANUAL.md`/`AGENTS.md`/чек-листами.

**Статусная матрица (каноническая):**

| Категория | Что относится | Правило |
|---|---|---|
| **Closed** | W3-0, этапы A/B, `C0`/`R-1a`/`R-1b`/`C1`/`C2`, `C3a`/`C3b`, `C4a`/`C4b`, `HOST-4`, F12, `BIN-3`, `HOST-1`, `HOST-3`, Wave 1–2 semantic closeout, Wave 3 RegExp closeout, P1–P10 perf, post-C perf-этапы 1–4, W4–W7 (практический объём), rep47–rep51 in-scope исправления, `$262.IsHTMLDDA`, Intl INT-CORE (stub, 2026-12-27) и rep52–rep54 docs-only/классификатор | не переоткрывать без регрессии; см. §22.2 и §24.10.0 |
| **Planned / deferred (separate session)** | `$262.createRealm`: multi-realm `TJSRealm` refactor (отдельные global/intrinsics/env/Error-прототипы, realm-ссылки на функциях, `GetFunctionRealm`, cross-realm `instanceof`/прототипы/ошибки, `other.evalScript`), L, 2–4 сессии. По сканированию classify_exclusion rep54: 275 файлов / 533 expected run в обычном режиме; в полном `--include-all` 551 failed run с createRealm в source/features (394 с feature `cross-realm`) | не подменять фейковым realm; не входит в текущий критический путь; до реализации тесты остаются `manual_review`/failing |
| **Accepted debt (unblocked)** | RegExp emoji string properties/lookbehind lazy/generated property tests; Windows symlink runtime untested (win64 compile ok); true parallel FS backend; DAP/remote, UI run history/open tabs; source maps external `url` sections и Error.stack synthesis; Intl practical plural/CLDR limits (включая stub-ограничения новых классов §15.81); GC generations/incremental и shape transitions | можно планировать без внешних блокеров; каждый пункт должен иметь тест и явное описание в документации |
| **Out of scope / external** | Stage D (`Temporal`, decorators, source phase imports, immutable AB, browser `Worker`/`importScripts`, full realm/async harness кроме запланированного `$262.createRealm`), полный CLDR/IANA tz, 100% ES2026 | не является блокером для accepted debt и не входит в текущий критический путь |

#### 24.10.0. Закрытая база (не переоткрывать без регрессии)

- W3-0 закрыт: Proxy/typed-array/Set/Promise/asyncDispose долги;
  R-1a/R-1b закрыты по ALG-3.
- Этап A закрыт: `MOD-4/5`, `OBJ-4/5`, `ASY-5/6`, `LIB-19`, `HOST-5/6`.
- Этап B закрыт: `BIN-4/1/6/5/2/3` (fixed-length), `OBJ-1/2` ядро, `HOST-4`,
  F12 host subset, `HOST-3` (Unicode 15.0.0), `HOST-1` + C4b
  (en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY + программные параметры/JSON/default locale).
- Базовая линия: `run_es5.py` 8087/8087 (15269/15269), `run_es2015.py`
  7306/7306 (14419/14419), полный Test262 rep54 (подтверждает rep51) —
  **86 165 passed / 17 587 failed / 103 752 run (83.049%)**, timeout 0,
  crash 0, parse-error 581, 294 fixture исключены; локальные тесты зелёные.

**Фактические числа out-of-scope/accepted debt (rep54, по
`tmp/repro/full_after_rep53.failures.csv` + метаданным Test262):** Temporal —
13 550 failed runs; полный CLDR/Intl — `intl402` в обычном режиме 3 421 файл /
6 842 expected run, в полном прогоне 5 618 failed runs с path `test/intl402/`;
emoji string properties — `generated property-escapes` 156 файлов / 312 failed
runs (путь с `emoji` — 15 файлов / 30 runs); source-phase-imports — 193 failed
runs; decorators — 42 failed runs; immutable ArrayBuffer — 131 failed run;
Symbol.toPrimitive — 32 failed runs; UCD-fold (`Changes_When_*Casefolded`) —
2 файла / 4 failed runs; `Atomics.wait` `CanBlockIsTrue` — 7 файлов / 14 failed
runs; `$262.agent` — 112 файлов / 224 expected run в normal-mode exclude;
`$262.AbstractModuleSource` — 12 файлов / 13 expected run.

#### 24.10.1. Этап C — закрытый порядок (все пункты closed)

Задачи внутри этапа объединяются только при общем модульном контуре и общем
наборе проверок. RegExp VM, binary storage, Intl data и host async не смешивать.

| Этап | Состав | Зависимости | Критерий готовности |
|---|---|---|---|
| C0 | R-1 RegExp: итеративный fast path расширен на простые branchless-группы (`(a)*`, `(?:ab)*`, `(abc)+`); полный explicit-stack в C0 — **NO-GO** (§24.10.1a) | нет | **закрыт**: `regexp_r1_c0`, compile/run_tests, ES5/ES2015 Test262, RegExp slice vs baseline |
| R-1a | ALG-1m: дефункционализация CPS в explicit-stack VM + undo-log + мемоизация провалов для backref-free хвостов + per-engine лимиты | C0 | **закрыт** (2026-12-22): `regexp_r1_engine`, `regexp_r1_c0`, `budget_test`, 2·10^5 code units без SIGSEGV, `RangeError` только на NP-трудных backref-фрагментах, Test262 зелёные |
| R-1b | ALG-2: Pike VM с тегами для backref-free паттернов, O(m·n) время/O(m) память | R-1a | **закрыт** (2026-12-22): `regexp_r1_pike`, дифференциальный fuzz vs R-1a, `^a*$`/`.*`/`(ab)*` на 10^6 без `RangeError`, Test262 зелёные; fallback на R-1a для Unicode/lookaround/backref/nullable-quant |
| C1 | Binary buffer polish: fixed-length SAB slice/species, `maxByteLength`/`growable`, standalone fixed-length SAB Test262 cases; immutable ArrayBuffer отложен | BIN-1/2/3 | **закрыт** (2026-12-22): `sab_c1`; на момент закрытия C1-срез 6680/6680 (13183/13183) |
| C2 | Growable SharedArrayBuffer: `grow()`/`maxByteLength`, growable views length tracking, Atomics/wait/waitAsync на growable SAB, growable Test262 cases | C1 | **закрыт** (2026-12-22): `sab_c2`, growable SAB/Atomics/TypedArray Test262 6707/6707 (13237/13237), compile/run_tests |
| C3a | Host async contract: non-blocking JS-visible callbacks, sandbox/MemoryLimit/ошибки/lifecycle, ProcessDeferred/workers; без browser `Worker`/`importScripts` | F12, FS sandbox | **закрыт** (2026-12-22): §24.10.1c + USER_API_MANUAL §10.1 |
| C3b | Host async implementation по C3a: callback-формы `fs.*`, deferred/worker delivery, sandbox invariants | C3a | **закрыт** (2026-12-22): `jsfs.pas`, `fs_test`, `workers_test`; true parallel I/O остаётся host backend |
| C4a | Intl data policy: embedded base CLDR + optional per-engine JSON, en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY, CLDR 44/Unicode 15.1 (ICU 74.2), ≤ 4 MiB, fallback | HOST-1/HOST-3 | **закрыт** (2026-12-22): §24.10.1d |
| C4b | Intl expansion одним data-пакетом: `jsintldata.pas`, шесть локалей (tr-TR/be-BY добавлены 2026-12-22) и согласованные опции `NumberFormat`/`DateTimeFormat`/`Collator`/`PluralRules` | C4a | **закрыт** (2026-12-22): `intl_c4b`, `intl_tr`, `intl_be`, `intl_options`, `intl_programmatic_test`, `intl_file_test`; Collator fallback, intl402 вне курируемого среза |

Порядок и anti-blocking правила:
- Все этапы C (`C0`…`C4b`) закрыты. Stage D — только внешние блокеры;
  незаблокированный следующий трек — post-C стабилизация по матрице выше,
  не Stage D.
- `C1 -> C2`: growable SAB не начинать до закрытия fixed-length buffer инвариантов.
- `C3a -> C3b`: parallel/non-blocking I/O не реализовывать без sandbox/lifecycle контракта.
- `C4a -> C4b`: не заявлять «полный Intl» без data policy; расширять только перечисленными локалями.
- Параллелизм безопасен только для `C3a`/`C4a` (документы/решения) и для `C4b` после `C4a`, если не трогает binary/RegExp/worker runtime.

**Результат C1 (2026-12-22).**

- `SharedArrayBuffer.prototype.slice` использует
  `constructor[Symbol.species]` (по умолчанию `%SharedArrayBuffer%`),
  проверяет shared-тип результата, identity и минимальную длину; `end`
  `undefined` трактуется как `byteLength`.
- Fixed-length SAB уже имел `byteLength`/`maxByteLength`/`growable` и
  `slice`; добавлена species-маршрутизация и локальный тест `sab_c1`.
- `run_es2015.py` включает `built-ins/SharedArrayBuffer/` для fixed-length
  случаев. Явно исключены C2/growable (`prototype/grow/*`, grow-варианты
  `growable`/`maxByteLength`, `options-maxbytelength-*`), allocation-limit,
  realm-harness и immutable-ArrayBuffer (`sliceToImmutable` и связанные):
  семантика immutable proposal не зафиксирована для целевого подмножества.
- Проверка: `./compile.sh`; `run_tests.sh` 109 ok (с `fpc` в `PATH`);
  ES5 8087/8087 (15269/15269); ES2015–ES2026 C1-срез на момент закрытия 6680/6680
  (13183/13183).



**Результат C2 (2026-12-22).**

- `TJSSharedBufferData` получил `MaxByteLength`/`Growable`/`Grow`:
  backing store растёт через `ReallocMem` под `Lock`, новые байты
  зануляются; уменьшение и превышение `maxByteLength` дают `RangeError`.
- `SharedArrayBuffer(length, {maxByteLength})` создаёт growable SAB;
  `growable`/`maxByteLength` отражают состояние store, `prototype.grow`
  валидирует receiver/growable/границы. Практический лимит длины —
  `1 shl 40` (иначе `RangeError`, а не OOM); порядок «объект → Data Block»
  сохранён для `data-allocation-after-object-creation`.
- `TJSArrayBuffer.Bytes`/`ByteLength`/`MaxByteLength` для shared-буфера
  читаются из store динамически; auto-length typed arrays и DataView
  отслеживают рост, Atomics работает на growable SAB.
- `tests/cases/sab_c2.js`; C2 Test262-срез включает `built-ins/
  SharedArrayBuffer` grow/growable/options/maxByteLength и Atomics.
- Ограничение: `grow` сериализует изменение store своим lock, но конкурентный
  доступ к байтам во время роста и точный per-engine `MemoryLimit` для
  grown-памяти остаются ответственностью host-а/приблизительными; C2-тесты
  проверяют JS-семантику и worker sharing, не гонки grow/access.
- Проверка: `./compile.sh`; `run_tests.sh` 110 ok; ES5 8087/8087
  (15269/15269); ES2015–ES2026 6707/6707 (13237/13237). Cross-realm SAB
  и immutable ArrayBuffer остаются вне среза.


#### 24.10.1c. C3a/C3b — host async contract и минимальная реализация

**Контракт C3a (зафиксирован).**

- Асинхронность на уровне движка означает: JS получает результат через
  callback в per-engine deferred-очередь, а не через блокирующий возврат.
  Движок не создаёт фоновых потоков и глобальных очередей.
- Host обязан крутить `ProcessDeferred`/`Evaluate`/`Poll` (для worker-а);
  callback получает `(err, data)` и вызывается ровно один раз. `err` —
  `null`/`undefined` при успехе, иначе Error-значение.
- Sandbox проверяется до постановки callback-а: per-engine root, options,
  запрет absolute/`..`/symlink, UTF-8 на границе. Sanbox-ошибки не
  обходятся асинхронной формой.
- Значения callback-а и очередь — GC-корни; `Detach`/`DisableFileSystem`
  убирает `fs`, но уже поставленные callbacks могут завершиться на
  ближайшем `ProcessDeferred`. После `Destroy` движка очередь уничтожается;
  фоновых вызовов JS нет.
- Worker FS остаётся host-driven: worker event loop (`Poll`) доставляет
  callbacks; браузерного `Worker` global/`importScripts` нет.
- Реализация C3b минимальная: `fs.*` сохраняет синхронное ядро, но
  async-формы выполняют операцию сразу, копируют результат и ставят callback
  в deferred-очередь. Это не обещает OS-level параллельный I/O; настоящий
  параллельный backend — ответственность host-а и может быть добавлен без
  изменения JS-контракта.

**Результат C3a/C3b (2026-12-22).**

- Контракт зафиксирован в этом разделе и в `USER_API_MANUAL` §10.
- `jsfs.pas` уже предоставляет callback-формы `readFile/writeFile/appendFile/
  stat` и ошибки через `(err, data)`; `tests/fs_test.lpr` проверяет
  отложенность callback-ов, ошибки, sandbox и повторное включение.
- `ProcessDeferred`/worker `Poll` остаются единственным механизмом доставки;
  фоновых потоков и глобального scheduler-а нет.
- Ограничение: истинный параллельный I/O и отмена длинной операции не
  входят в engine contract; это host backend.


#### 24.10.1d. C4a — Intl data policy (закрыт, решение зафиксировано)

**Решение.**

- Стартовый набор C4b: **en-US, ru-RU, de-DE, fr-FR**, 2026-12-22 добавлены
  **tr-TR** и **be-BY**; `root` и `en-US` остаются fallback-цепочкой. Локали вне набора
  не заявляются как поддержанные: `supportedLocalesOf` возвращает только
  реально реализованные.
- Базовые данные **встроенные**: генератор `scripts/gen_intl_data.py`
  создаёт `src/jsintldata.pas` (immutable Pascal-таблицы/константы).
  Дополнительные локали хост может явно загрузить из UTF-8 JSON-файла
  (`TJSEngine.LoadIntlLocale`/`RegisterIntlLocaleJSON`) или задать
  программно через `TJSEngine.RegisterIntlLocale` + `TJSIntlLocaleParams`;
  это per-engine, без сканирования каталогов, сети и глобального реестра.
- **Решение 2026-12-22:** полный CLDR в план не входит. Встроенного набора
  достаточно; вместо расширения всех локалей добавлены программные параметры
  локали, `IntlDefaultLocale` (per-engine default/fallback) и практические
  JS-опции (`numberingSystem`, `calendar`, `hourCycle`, `timeZone`,
  `currencyDisplay`, `signDisplay`, `numeric`, `caseFirst`, `usage`).
- Источник и версия фиксируются в генераторе и docs: **CLDR 44 / Unicode 15.1 (ICU 74.2)** для Intl-данных; RegExp-таблицы — Unicode 15.1, normalization-таблицы `jsunidata.pas` — Unicode 15.0.0 (см. §15.80). Версия
  является частью контракта; обновление — отдельное изменение с
  перегенерацией и тестами.
- Объём: целевой предел сгенерированных данных для шести локалей —
  **≤ 4 MiB**; если Collator-данные выходят за предел, `Collator` для
  не-английских локалей использует root/en-US fallback, а
  Number/DateTime/PluralRules получают полные данные выбранных локалей.
- Политика fallback: exact locale → language → `IntlDefaultLocale` → `en-US`;
  неподдерживаемая локаль не silently превращается в «полную» поддержку.
- Генерируемые данные read-only; несколько engine instances используют одни
  и те же константы без общего mutable-состояния.
- C4b добавил тесты: `intl_es6.js`, `intl_c4b.js`, `intl_tr.js`,
  `intl_options.js`, `intl_file_test.lpr`, `intl_programmatic_test.lpr` —
  `supportedLocalesOf`/fallback, NumberFormat/DateTimeFormat/PluralRules,
  Collator-fallback, программные параметры/JSON/default locale.

**Границы.** Полный CLDR, все локали, timezone database и locale-sensitive
collation вне выбранного набора **не входят в план** (решение 2026-12-22);
это не блокер и не регрессия C4b. Нужные параметры локали задаются
программно/JSON, локаль по умолчанию — `IntlDefaultLocale`.


**Результат C4b (2026-12-22).**

- Добавлен `src/jsintldata.pas` (генерируется `scripts/gen_intl_data.py`):
  read-only таблицы NumberFormat/DateTimeFormat для
  en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY, CLDR 44/Unicode 15.1 (для tr-TR добавлены
  `PercentBefore`, `TRY`=`₺`, `ÖÖ`/`ÖS` и cardinal one/other; для be-BY —
  NBSP-группировка, `%` с пробелом после, `BYN`=`Br`, `DD.MM.YYYY`,
  cardinal one/few/many/other и ordinal few/other).
- `jsintl.pas` использует локальные разделители/валютные шаблоны, порядок
  даты, 12/24-часовой формат и AM/PM; `PluralRules` реализует cardinal
  категории en/de/fr/ru/tr (ordinal — en-US, остальные `other`).
- `getCanonicalLocales`, `resolvedOptions.locale` и
  `supportedLocalesOf` учитывают поддерживаемый набор; fallback —
  exact→language→`IntlDefaultLocale`→`en-US`.
- `Collator` для не-английских локалей использует root/en-US-поведение
  (locale-sensitive collation не входит в лимит данных C4b), но поддерживает
  `numeric`, `usage`, `caseFirst`, `sensitivity`.
- Добавлена загрузка дополнительных локалей из JSON-файла:
  `TJSEngine.LoadIntlLocale`, `TJSEngine.RegisterIntlLocaleJSON`; данные
  добавляются в per-engine реестр, `supportedLocalesOf`/`resolvedOptions`
  видят их только в этом engine. Тест `tests/intl_file_test.lpr`.
- Добавлены программные параметры: `TJSEngine.RegisterIntlLocale`,
  `TJSIntlLocaleParams`, `DefaultIntlLocaleParams`; локаль по умолчанию —
  `TJSEngine.IntlDefaultLocale` (per-engine, неизвестная локаль —
  `EInvalidOp`). JS-опции: `numberingSystem`, `currencyDisplay`,
  `signDisplay`, `calendar`, `hourCycle`, `timeZone` (UTC/local),
  `usage`, `caseFirst`, `collation`, `numeric`, min/max digits.
- Тесты: `tests/cases/intl_es6.js`, `intl_c4b.js`, `intl_tr.js`, `intl_be.js`,
  `intl_options.js`, `tests/intl_file_test.lpr`,
  `tests/intl_programmatic_test.lpr` (JSON/programmatic/default/isolation);
  Test262-срез остаётся 6707/6707 (13237/13237), потому что intl402 в
  курируемый subset не входит.
- Ограничения: полный CLDR, IANA timezone database, длинные/гибкие
  date-time форматы и locale-sensitive collation **не входят в план**
  (решение 2026-12-22); параметры локали задаются программно/JSON.
  Все этапы C закрыты; незаблокированный следующий трек — post-C
  стабилизация (§24.10), Stage D остаётся внешним блокером.

#### 24.10.1a. C0 — детальный план (R-1 RegExp explicit-stack spike)

**Исторический план:** C0 закрыт, затем ALG-3 закрыл R-1a/R-1b
(§24.10.1b). Ниже — контекст принятого решения, не активная работа.

**Проблема.** Текущий continuation-matcher (`Match*Cont` + `RunCont`) использует
нативный стек Pascal: каждое повторение/продолжение увеличивает глубину
`FMatchDepth`, а `CurrentDepthLimit` режет длинные subject (512 при длине
>2000, иначе 2400). Простые атомы (`rnChar/rnAny/rnClass/rnProperty`) уже
обходятся итеративно в `MatchQuantCont`, но квантифицированные группы
(`(a)*`, `(abc)+`, `(?:x)*`) и сложные nested patterns уходят в рекурсивный
путь и получают `RangeError` на длинных входах.

**Цель C0.** Убрать зависимость от нативного стека для детерминированных
квантификаторов над "простыми" группами/последовательностями без
backtracking-ветвлений внутри тела; для оставшихся сложных случаев сохранить
корректный catchable `RangeError` и подготовить explicit-stack prototype.

**Не цель C0.** Полная замена всего matcher на bytecode/VM, поддержка
catastrophic backtracking за линейное время, изменение RegExp semantics.

**Шаги реализации.**

1. **Базовая фиксация (без изменения поведения).**
   - Зафиксировать текущие проблемные кейсы в локальном тесте:
     `/(a)*$/` на 100000 `a`, `/(?:ab)*$/` на длинной строке,
     `/(a|b)*$/` (альтернация внутри группы — остаётся сложным),
     nested groups/captures.
   - Добавить micro-bench в `bench/` (или временный `tmp/` smoke) для
     длинных простых кванторов и текущего `regexp_bench`.

2. **Расширение итеративного fast path для простых групп.**
   - Ввести классификацию "простое тело квантификатора":
     атом простой (`char/any/class/property`) ИЛИ non-capturing/capturing
     группа, чьё тело — одна альтернатива, одна последовательность,
     состоящая только из простых атомов без кванторов/альтернаций/lookaround/
     backref с выбором веток.
   - Для такого тела матчить итеративно: на каждой итерации продвигать позицию
     через последовательность атомов; сохранять список позиций (через `TList`,
     без динамических массивов) для greedy/lazy backtrack по позициям, не по
     стеку.
   - Корректно обновлять captures: для capturing group фиксировать start/end
     последней успешной итерации; перед retry очищать captures тела группы
     (использовать существующий `ClearCapsIn*`/точечный reset).

3. **Explicit-stack prototype для сложного остатка (spike).**
   - Вынести исполнение continuation в цикл-драйвер: вместо прямой рекурсии
     `RunCont -> Cont.Run -> ... -> RunCont` использовать явный стек задач
     (`TList` записей/объектов с kind+pos+cont/caps snapshot).
   - Сохранить существующие continuation-объекты как данные перехода, но
     убрать нативную глубину на длинных успешных цепочках.
   - Если prototype ломает semantics/производительность, не включать по
     умолчанию; оставить шаг 2 как безопасный результат и зафиксировать go/no-go.

4. **Проверка и замер.**
   - `./compile.sh`.
   - `./tests/run_tests.sh`.
   - Целевой RegExp slice: `python3 tests/test262/run_es2015.py --jobs 8 --filter built-ins/RegExp --filter language/literals/regexp`.
   - При наличии корпуса — не хуже baseline 6707/6707 полного subset.
   - Bench: `python3 bench/run_compare.py --runs 3` и/или focused regexp bench;
     сравнить до/после на длинных `(a)*`, `(?:ab)*`, существующих regexp cases.

5. **Документация и решение.**
   - Обновить заголовок/комментарии `src/jsregex.pas`.
   - Обновить `docs/ARCHITECTURE.md` (R-1 статус, ограничения, решение spike).
   - Обновить `AGENTS.md`/`FUTURE_ES_FEATURES.md` только по фактическому
     результату (закрыт/частично/не принят).

**Риски.**
- Неверный reset captures на backtrack (особенно nested groups/alternation).
- Регрессии lookahead/lookbehind (atomicity) и backreferences.
- Рост аллокаций при явном стеке; нужен bench-контроль.
- Полный explicit-stack может оказаться слишком инвазивным для C0 — в этом
  случае принимается только безопасный шаг 2 + документированный остаток.

**Результат C0 (2026-12-22) и решение go/no-go.**

- Выполнены шаги 1, 2, 4, 5. Реализован `IsSimpleQuantAtom` и расширен
  итеративный путь `MatchQuantCont`: список конечных позиций (`TList`, без
  динмассивов), greedy/lazy backtrack по позициям, восстановление captures
  последней принятой итерации через `ClearCapsInNode` + повторный
  `MatchAtom`, учёт `FMatchSteps`,Terminate на пустом совпадении после первой
  итерации, `Min`/`Max` и zero-length защита.
- Класс простого тела: `rnChar/rnAny/rnClass/rnProperty` и
  `rnGroup` с одной альтернативой/последовательностью простых атомов без
  внутренних кванторов, альтернаций, lookaround, inline-модификаторов и
  backref-ветвлений. `(a)*`, `(?:ab)*`, `(abc)+`, `(ab)*(c)` на 10^5 code
  units теперь матчатся без native-stack overflow. На момент C0 `(a|aa)*`
  и другие ветвящиеся grouped-паттерны сохраняли catchable `RangeError`;
  после R-1a мемоизация делает такие backref-free паттерны полиномиальными
  (§24.10.1b).
- Новый регресс-тест `tests/cases/regexp_r1_c0.js` (`.expected`): длинные
  простые группы, captures, empty-match terminations, защита сложной
  альтернации.
- Проверка: `./compile.sh`, `./tests/run_tests.sh`, `run_es5.py`
  8087/8087 (15269/15269), `run_es2015.py` 6707/6707 (13237/13237).
  На расширенном RegExp-срезе 1087 файлов (2162 запуска) результат
  идентичен baseline 823/1087 (1634/2162) — регрессий нет; остаток
  относится к неподдерживаемым/исключённым из курируемого subset feature
  (named groups, unicode property escapes, modifiers, annexB compile и т.п.).
- Focused smoke на 2000 `a`: 30 прогонов `^(a)*$`, `^(?:ab)*$`, `^a*$` —
  15 мс.
- **go/no-go по полному explicit-stack драйверу (шаг 3): NO-GO на C0.**
  Замена continuation-матчера на общий explicit-stack/undo-log затрагивает
  весь `src/jsregex.pas` (~700 строк матчера), требует перевода lookbehind,
  inline-модификаторов, backref и capture-отката с высоким риском semantic
  регрессий; при этом простые и branchless-groupped длинные паттерны уже
  закрыты шагом 2, а сложные катастрофические паттерны (`(a|aa)+`,
  `(a+)+`) не лечатся сменой стека сами по себе — они остаются защищёнными
  per-match `RangeError`. Дальнейшую explicit-stack переработку (вариант B,
  §24.5) держать отдельным изолированным проектом с явной потребностью в
  10^6 code units на ветвящихся группах и отдельным bench/семантическим
  планом, не блокируя C1/C2.
- **Пересмотр (2026-12-22):** независимый анализ алгоритмов показал, что
  замена нативного стека сама по себе не полная гарантия: при NP-полноте
  backrefs нужен бюджет, а для backref-free паттернов доказательную
  линейность даёт Pike VM. Принят **ALG-3** (§24.5), реализация —
  §24.10.1b; это приоритетнее `C1`. R-1a реализован в тот же день.

**Результат R-1a (2026-12-22).**

- `src/jsregex.pas`: рекурсивные `Match*Cont`/`MatchSeq`/`MatchAlt`/
  `MatchAtom` заменены на `ExecProgram` (состояния `skCont/skAlt/skSeq/
  skQuant/skAtom`, кадры `rfFinal/rfAccept/rfLookEnd/rfSeq/rfGroup/rfQuant/
  rfFlags`, точки возврата `ccAlt/ccQuantStop/ccQuantMore`, undo-log).
- Capture-откат идёт через `UndoSetCap`/`UndoSetFlags`/`UndoRollback`.
  Continuation-стек хранится как снимки `TRegCont`: при создании choice
  кадры копируются, поэтому прямой проход может снимать/переиспользовать
  объекты пула, а backtracking восстанавливает точное состояние.
- Снимки интернируются `TRegContTable` по полному содержимому кадров;
  `ContId` — стабильный ключ мемоизации. Ключ провала включает
  `(ContId, StatePtr, StateIndex, Pos, Flags, CountKey)`; `CountKey`
  канонизирует счётчик (`Count > Min` эквивалентны при `Max < 0`) и
  обязателен, иначе `b*b+` ложно мемоизировался.
- `FHasBackref` вычисляется по AST; при наличии backrefs мемоизация
  выключена (провал может зависеть от захватов).
- Lookaround — вложенный `ExecProgram` с общим undo-log и лимитом
  `REGEXP_LOOK_DEPTH_LIMIT = 64`; positive lookahead атомарен, lookbehind
  перебирает стартовые позиции и требует окончания ровно на `APos`.
- `tests/cases/regexp_r1_engine.js` покрывает длинные `^a*$`/`^(ab)*$`,
  captures, lookbehind, backrefs, named groups, `d`-indices, lazy,
  `b*b+`, `(a|ab)c`, sticky; `tests/cases/regexp_r1_c0.js` теперь
  проверяет успешное завершение `(a|aa)*$` на длинной строке.
  `tests/budget_test.lpr` проверяет `RegExpStepLimit` и catchable
  `RangeError` на backref-паттерне при малом лимите.
- Проверка: `./compile.sh`; `./tests/run_tests.sh` с доступным в `PATH`
  `fpc` (107 ok; без него хостовые тесты молча пропускаются); `run_es5.py`
  8087/8087 (15269/15269); `run_es2015.py` 6707/6707 (13237/13237).
- Ограничение R-1a: на очень больших backref-free ветвлениях с дорогими
  continuation-ключами шаг может упереться в step limit. Это закрывает R-1b
  (Pike VM, O(m·n), без бюджета).

**Результат R-1b (2026-12-22).**

- `src/jsregex.pas`: AST компилируется в `TPikeProgram` (`poNode/poSplit/
  poJmp/poSave/poClear/poMatch`); `ExecPikeAt`/`PikeRun` реализуют
  leftmost-first симуляцию с тегами захватов и `d`-индексов.
- `PikeAddThread` явно (без нативной рекурсии) проходит epsilon-переходы,
  дедуплицирует по `(PC, pos)` и сохраняет caps только в терминальных
  инструкциях; `poClear` сбрасывает captures тела квантификатора перед
  каждой итерацией.
- Поиск без привязки к началу не перезапускает VM на каждой стартовой позиции:
  стартовые потоки добавляются в конец приоритетного списка по мере
  продвижения, а дедупликация по `(PC, pos)` сохраняет O(m·n); матч от
  более раннего старта имеет приоритет.
- Выбор контура: Pike только при отсутствии backrefs/lookaround/Unicode и
  квантификаторов над nullable-телом; иначе R-1a. Это сохраняет точную ES
  RepeatMatcher-семантику пустых итераций (`()?`, `(a?)*`, `(a*)*`).
- `TPikeProgram.Add` ограничен `PIKE_MAX_INSTS = 200000`; при превышении
  `EPikeTooBig` перехватывается и паттерн обслуживает R-1a.
- Проверка: `regexp_r1_pike.js`; fuzz Pike vs R-1a (паттерны/флаги);
  `run_es5.py` 8087/8087 (15269/15269); `run_es2015.py` 6707/6707
  (13237/13237); `run_tests.sh` 108 ok.
- Stress: `^a*$`, `^.*$`, `^(ab)*$`, `^(?:a+b)*$` на 10^6 code units —
  без `RangeError`; `^(a|aa)*b$` на 4000 — корректный быстрый `false`.

#### 24.10.1b. R-1a/R-1b: реализация ALG-3 (закрыт)

**Принцип.** Никакого нативного backtracking-стека: CPS-матчер
дефункционализуется в итеративный драйвер с явными структурами на куче
(наследники `TList`, без дженериков/динмассивов):

- кадры продолжения (`rfFinal/rfAccept/rfLookEnd/rfSeq/rfGroup/rfQuant/
  rfFlags`) и точки возврата (`ccAlt/ccQuantStop/ccQuantMore`) — объекты на
  куче; выбор хранит позицию, `UndoMark`, идентификатор состояния и
  неизменяемый снимок продолжения `TRegCont`;
- снимки `TRegCont` копируют содержимое кадров и интернируются
  `TRegContTable` по полному содержимому; при откате стек продолжения
  восстанавливается копированием полей, поэтому прямой проход может снимать
  и переиспользовать объекты пула;
- `UndoLog` — журнал изменений `FCaps` и inline-флагов `i/m/s`; откат по
  метке вместо копирования `TRegCaps` (~2 КБ) на каждый кадр;
- `memo` (R-1a) — множество провалов `(ContId, StateId, Pos, Flags,
  CountKey)` для backref-free хвостов; `ContId` — точный
  интернированный идентификатор продолжения, `CountKey` канонизирует счётчик
  повторов; при наличии backrefs мемоизация отключена;
- шаг за шагом сверка с текущей CPS-семантикой: жадные/ленивые кванторы,
  порядок альтернатив, сброс захватов внутри квантификатора, atomic
  positive lookahead, negative lookahead/lookbehind, backrefs, inline
  modifiers, `g/i/m/y/s/d/u/v`, UTF-16 code units/surrogate pairs.

**R-1a (ALG-1m) — шаги.**

1. [готово] Per-engine лимиты в `TJSHeap`: `RegExpStackLimit` (кадры +
   точки возврата) и `RegExpStepLimit`; публикация через `TJSEngine`;
   `TJSRegExp` берёт значения из `AHeap` при создании; превышение →
   `EJSThrow` с `RangeError: regular expression too complex`, `0` = без
   лимита, счётчики сбрасываются на каждый `ExecAt`.
2. [готово] В `src/jsregex.pas` добавлены классы кадров/точек возврата/
   undo-записей/memo-множества/continuation-снимков и итеративный
   `ExecProgram`; старые рекурсивные `Match*Cont`/`MatchSeq`/`TryQuant`/
   `MatchAtom`/`MatchAlt` удалены.
3. [готово] Lookaround — вложенный запуск `ExecProgram` с собственными
   `ContStack`/`ChoiceStack` и общим `UndoLog`: нативная рекурсия только по
   глубине вложенности lookaround (ограничена `FLookDepth`); positive
   lookahead атомарен; lookbehind перебирает стартовые позиции и требует
   окончания ровно на `APos`.
4. [готово] Тесты: `tests/cases/regexp_r1_engine.js` (2·10^5 code units:
   `^a*$`, `^(ab)*$`, captures, lookbehind, backrefs, named groups, `d`,
   lazy, `b*b+`, `(a|ab)c`, sticky), `regexp_r1_c0.js` (успешное
   `(a|aa)*$`), `budget_test.lpr` (`RegExpStepLimit` на backref-паттерне).

**R-1b (ALG-2) — шаги.**

5. [готово] Статический анализ AST (`HasBackref*`, `HasLookaround*`,
   `HasNullableQuant*`) → выбор контура до `ExecAt`: Pike VM для
   backref-free/lookaround-free/non-Unicode паттернов без квантификаторов
   над nullable-телом, иначе R-1a.
6. [готово] Pike VM: приоритетный thread-list (leftmost-first), теги
   захватов/`d`-индексов, ε-closure дедупликация по `(state, pos)`,
   `poClear` для сброса captures тела квантификатора каждую итерацию;
   O(m·n) время, O(m) память, без бюджета на backref-free. Программа
   ограничена `PIKE_MAX_INSTS`; при превышении — fallback на R-1a.
7. [готово] Дифференциальное тестирование Pike VM против R-1a (fuzz
   паттернов/флагов), stress `^a*$`, `.*`, `(ab)*`, `(?:a+b)*` на 10^6 без
   `RangeError`, `(a|aa)*b$` на 4000 — быстрый `false` вместо бюджета;
   `regexp_r1_pike.js` и Test262 зелёные.

**Критерий готовности.** `./compile.sh`, `./tests/run_tests.sh`,
`run_es5.py` 8087/8087, `run_es2015.py` 6707/6707, расширенный RegExp-срез
без регрессий, zero SIGSEGV на 10^6 stress, docs/USER_API_MANUAL
актуализированы.

#### 24.10.2. Этап D — внешние блокеры

- `HOST-2` (`Temporal`), decorators, source phase imports —
  только после Stage 4/финализации семантики.
- Immutable ArrayBuffer — в C1 только если семантика зафиксирована; иначе D.
- Browser `Worker` global/`importScripts` — отдельный product/host контракт.
- Full cross-realm Test262/harness — **кроме запланированного
  `$262.createRealm`** (он — separate multi-realm session, §24.10 matrix; не Stage D и не OOS).

#### 24.10.4. Post-C performance plan

Цель — оптимизация горячего цикла `RunFrameCore`, вызовов и поиска свойств без
изменения ECMAScript-семантики. Порядок выбран топологически: сначала
независимые локальные правки с низким риском, затем изменения объектной
модели/кэшей и в конце инвазивный frame trampoline. Каждый шаг опирается
только на предыдущие; `P1`–`P5` можно вести параллельно, если не смешивать
правки одного файла.

| Шаг | Работы | Модули | Зависит от | Риск / критерий |
|---|---|---|---|---|
| **P1** | Ленивое вычисление `Line`/`Col` в `RunFrameCore`: убрать обновление из каждой инструкции; вычислять только для debugger, `ThrowError`, `DebugExceptionStop`, `DebugReturnStop`, `EJSThrow`/`EJSBudgetExceeded` | `jsvm.pas` | — | низкий; line/column диагностики и debugger не меняются |
| **P2** | Пул `FArgsPool: TList` для `TJSValueList`: `AcquireArgsList`/`ReleaseArgsList`, замена `Create/Free` в `opCall`, `opCallEval`, `opTailCall`, `opConstruct`, `opCallSuper`, spread-вариантах | `jsvm.pas` | — | низкий; очистка/лимит пула, отсутствие утечек и stale-значений |
| **P3** | Number fast-path (`jvkNumber`): `opAdd`/`opAddSlot`/`opAddSlot2`, `opSub/Mul/Div`, slot `Pre/PostInc/Dec` без `AddValues`/`ToNumeric` для чисел | `jsvm.pas` | — | низкий-средний; не-number ветки и `-0`/`NaN`/BigInt сохраняют семантику |
| **P4** | Ленивая инициализация списков `TJSFrame` (`Arguments`, `EnvStack`, `TryDepths`, `SuspendedStack`) и nil-safe `Trace`/`Destroy` | `jsvm.pas` | — | низкий; меньше аллокаций до введения пула кадров |
| **P5** | Битовые флаги `TJSObject` (`jofIsArray`, `jofIsProxy`, `jofIsIntegerIndexed`, `jofIsFunction`), установка в конструкторах и замена VMT-проверок в горячих путях | `jscore.pas`, `jsvm.pas` | — | низкий-средний; все наследники выставляют флаги, `TJSArguments` сбрасывает array-бит |
| **P6** | Peephole-слияние числовых сравнений (`opLt/Gt/Le/Ge/StrictEq/StrictNe`) со следующей `opJumpIfFalse`: прямой `Double`-переход без создания boolean | `jsvm.pas` | P3 | средний; `NaN`, backedge/GC safe point, корректный target |
| **P7** | `NameId` в `TJSProperty`/`TJSPropertyMap`: `FindById`/`BucketForId`, `GetById`/`PutById`, передача `C.NameId` из пула констант в `opGetProp`/`opPutProp` | `jscore.pas`, `jsvm.pas` | P5 (порядок; технически независим) | средний; строковый fallback для динамических ключей и host-путей |
| **P8** | Monomorphic IC для `opGetProp`/`opPutProp`: `FShapeVersion` в `TJSObject`, `TJSPropCacheEntry` в `TJSChunk`, инвалидация на `Put/Delete/Clear/TrySetPrototype`, исключение array/proxy/typed | `jscore.pas`, `jsopcode.pas`, `jsvm.pas` | P5, P7 | средний-высокий; корректная инвалидация, только own data-свойства |
| **P9** | Пул `FFreeFrames` + `TJSFrame.Reset` (AddRef/Release proto, Clear списков), возврат кадра в `finally` с лимитом пула | `jsvm.pas` | P4 | средний; lifecycle/GC-трассировка кадров |
| **P10** | Итеративный Frame Trampoline для синхронных script-функций со слотами: `opCall` → новый кадр из пула, `opReturn`/exception unwind без рекурсии Pascal; отдельный этап для debugger/finally/GC | `jsvm.pas` | P2, P4, P9 | высокий; семантика вызовов, исключений, отладчика и GC-корней |

Порядок выполнения: **P1 → P2 → P3 → P4 → P5 → P6 → P7 → P8 → P9 → P10**.
P1–P5 — простые независимые работы; P6 идёт после P3; P7–P8 — property
lookup; P9–P10 — frame/call trampoline. RegExp/Intl/binary-модули в этот
план не смешиваются. Проверки по `AGENTS.md`: `./compile.sh` и релевантные
тесты/бенчмарки после каждого шага; полный `run_tests.sh`/Test262 — по явному
запросу или когда это необходимо для оценки риска.

**Статус (2026-12-23):** P1–P10 реализованы и проверены сборкой, целевыми
локальными тестами, `debug_test`/`budget_test`/`gc_test`, полным ES5.1
Test262 (8087/8087, 15269/15269) и полным курируемым ES2015–ES2026 Test262
(7306/7306, 14419/14419). Следующие perf-направления вне этого плана —
поколения/инкрементальность GC, shape transitions и дальнейшие inline caches.

#### 24.10.5. Оставшийся post-C план (объединённые волны)

Чтобы сократить число итераций, оставшиеся пункты сгруппированы по
модульному контуру и возможному параллелизму. Внутри волны треки можно вести
параллельно, но не смешивать изменения одного файла и не смешивать
RegExp/binary/Intl/host-async в одном изменении.

| Волна | Объединённые пункты | Зависит от |
|---|---|---|
| **W4. Residual correctness** | semantic residual (direct eval `super`, static field `super`, strict async for-await dstr, `DisposableStack`/`AsyncDisposableStack`, using early errors, `$<name>` без captures, `\u{...}` в именах) + RegExp residual (emoji string properties, аудит тяжёлых generated-тестов, `i` property escapes) | — |
| **W5. Memory & host** | GC/weak semantics (ephemeron-fixpoint, symbol GC/weak-symbol identity) + SAB grow/accounting + CLI module mode + async FS backend/бинарный API/Windows symlink | W4 |
| **W6. Product surface** | tooling (`console`, source maps, heap snapshot, profiler/DAP/UI) + Intl extension (plural/collation для JSON-локалей, `currencyDisplay:"name"`) | закрытые C4b/debug API; можно параллелить с W5 |
| **W7. Further performance** | дополнительные inline caches (inherited property + shape epoch), direct-stack args для call fast path; поколения/инкрементальный GC и shape transitions | W4, W5 |

Порядок: **W4 → (W5 ∥ W6) → W7**. `Stage D` остаётся внешне
заблокированным и в критический путь не входит. Полные `run_tests.sh`/
Test262 — по явному запросу или когда это необходимо для оценки риска
(`AGENTS.md`).

**Статус W4–W7 (2026-12-23):** W4–W7 реализованы в практическом объёме:
semantic residual и `DisposableStack`/`AsyncDisposableStack`, ephemeron GC и
symbol GC, CLI module mode (bare/`file://`), binary FS, SAB grow accounting,
`console`/source maps (sections/names/sourcesContent)/heap snapshot, host
profiler API, UI persistent breakpoints, Intl plural/collation/
`currencyDisplay:"name"`, non-BMP case folding, inherited-property IC/shape
epoch и direct-stack call fast path. Accepted debt: emoji string
properties/lookbehind lazy/generated property tests; Windows symlink runtime
untested; true parallel FS backend; DAP/remote, UI run history/open tabs;
source maps external `url` sections/Error.stack synthesis; Intl practical
plural/CLDR limits; GC generations/incremental и shape transitions.

#### 24.10.6. Post-C performance plan, этапы 1–4 (2026-12-23, закрыт)

Этапы 1–4 реализованы: dense fast-path `Array.push/pop/shift/unshift`,
O(1) tombstones в `TJSPropertyMap` + MRU-кэш, облегчённый `TJSRegExpResult`
с ленивыми `index/input/groups`, superinstructions `opGetThisProp`/
`opGetSlotProp`/`opGetSlotPropDyn` с IC. Полный `run_tests.sh`,
Test262 7306/7306 (14419/14419) и ES5 8087/8087 (15269/15269) зелёные.
OrderBook ES5 median: 8472 ticks/sec; app_bench: 82.2 ticks/s; opcode-профиль
OrderBook: 52 955 762 → 47 492 184 инструкций (около −10%).
Микробенчмарки/детали — `docs/CROSS_ENGINE_BENCHMARKS.md` и
`docs/PERFORMANCE_PROFILING.md`.

#### 24.10.7. Полный прогон Test262 с явным `$262`-harness (2026-12-23)

**Решение.** Курируемые `run_es5.py`/`run_es2015.py` остаются регрессионными
срезами; для честного измерения по всему корпусу добавлен отдельный
`tests/test262/run_full.py`, который обходит все `test/**/*.js`, явно
классифицирует каждое исключение и публикует отчёт вместе со списком
исключённых тестов. Это измерение поддержки, а не заявление о 100%
ES2026-конформансе.

**Явный `$262`-harness.** `tests/test262/harness/262.js` определяет
host-объект `$262` со свойствами `global`, `evalScript`, `detachArrayBuffer`
(через `ArrayBuffer.prototype.transfer`), `gc` (через временный native-hook
CLI) и `IsHTMLDDA` (через hidden-hook `__corvus_test262_ishtmldda__`,
реализован в rep50). `print` оборачивается для фиксации
`Test262:AsyncTestComplete`/`Test262:AsyncTestFailure`. Недоступные
возможности (`createRealm`, `agent`, `AbstractModuleSource`) не подменяются
заглушками: тесты, требующие их, исключаются с явной причиной;
`$262.createRealm` — `manual_review` до отдельной multi-realm сессии.

**CLI.** `JScript --test262-harness harness.js test.js` создаёт движок,
регистрирует временный native `gc` (вызывает `TJSEngine.CollectGarbage`),
выполняет harness отдельным script-goal (чтобы `"use strict";` теста не
попадал в harness), затем тест, и прокручивает per-engine deferred/таймеры до
пустой очереди или завершения async-теста. Обычный CLI-режим не меняется.

**Классификация исключений.** Причины фиксируются в JSON-отчёте `run_full.py`
(поля `exclusion_categories`, `exclusion_details`, `feature_not_implemented`,
`known_failure_by_feature`, `run_categories`, `failure_buckets`) и в
артефактах `--results-out` (JSONL), `--excluded-out` (CSV), `--failures-out`
(CSV), `--log-out` (LOG). Категории/причины: `fixture`; `host-required`
(`$262.createRealm/cross-realm`, `$262.agent`, `$262.AbstractModuleSource`);
`harness-limitation` (`flag:...`, `flag:raw+async`);
`feature-not-implemented` (`feature:...`, `feature:Intl402/full-Intl`);
`parse-error` (`decode:utf-8`). При `--include-all` снимаются все
не-fixture исключения. `$262.IsHTMLDDA` реализован (rep50) и с rep53 входит в
`SUPPORTED_FEATURES` (не `host-required`). Поддерживаемые фичи задаются явным
списком в `run_full.py` по реализованному
подмножеству; модульные/Intl/Temporal/decorators/новые iterator- и
RegExp-proposals и прочие нереализованные фичи перечисляются в отчёте
дословно. Module-goal тесты (`flags: [module]`) выполняются через
`JScript --test262-harness-module`: harness исполняется как classic script в
глобальном realm, затем тест — как ES-модуль через локальный file-loader
(`TCLIModuleLoader`); файл теста остаётся на месте, чтобы относительные
imports и `*_FIXTURE.js`/JSON разрешались от его каталога. `run_full.py`
поддерживает `--flag module` и фичи `dynamic-import`, `import.meta`,
`import-attributes`, `json-modules`, `top-level-await`,
`arbitrary-module-namespace-names`, `export-star-as-namespace-from-module`;
`import-defer`, `import-text`/`import-bytes`, `source-phase-imports`,
`ShadowRealm`, `nonextensible-applies-to-private` остаются
`feature-not-implemented`, `$262.AbstractModuleSource` — `host-required`.

**Статус (2026-12-28, rep53–rep54).** `tests/test262/run_full.py` в rep53
убрал `$262.IsHTMLDDA` из `host-required` и добавил его в
`SUPPORTED_FEATURES`; точечный `--feature IsHTMLDDA` — 42 файла / 84 runs,
**84/84 passed**, 0 excluded, 0 failed. Полный прогон rep54
(`--include-all --jobs 16 --timeout 300`, Test262 commit
`e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2, 2026-12-28
12:22→12:31 UTC, 585.7 с) дал: **86 165 passed /
17 587 failed / 103 752 run = 83.049%**, timeout 0, crash 0, parse-error 581,
294 fixture (0 non-fixture); сравнение с историческим rep51 — 0 отличий по
статусам (только временные метки в 4 сообщениях). Артефакты rep54:
`tmp/repro/full_after_rep53.{json,jsonl,excluded.csv,failures.csv,log}`;
дельта: `tmp/repro/full_after_rep53_diff_vs_rep51.md`; отчёт:
`bugs/rep54.txt`. Числовые уточнения rep54: `$262.createRealm` — 275 файлов /
533 expected run в normal-mode исключении и 551 failed run с createRealm в
полном прогоне (394 с feature `cross-realm`); Temporal — 13 550 failed runs;
`intl402` — 3 421 файл / 6 842 expected run в normal-mode исключении.

#### 24.10.3. История закрытых планов (кратко)

Детальные критерии закрытых пунктов сохранены ниже как история реализации.

#### История: MOD-4 — dynamic `import()` и `import.meta` (реализовано)

**Статус.** Реализовано в §15.65; план ниже сохранён как критерий полноты.

**Цель.** Дать скриптам и модулям асинхронную загрузку модулей и доступ к
метаданным модуля через стандартные конструкции ES2020.

**Семантика.**
- `import(specifier)` — expression-form, доступна и в script goal, и в module
  goal. Specifier вычисляется как обычное выражение, строковое значение
  получается через `ToString` внутри promise capability; ошибка coercion
  отклоняет возвращаемый Promise (`IfAbruptRejectPromise`), а не бросается
  синхронно.
- Результат `import()` — Promise. Успех резолвит namespace object того же
  module record, что и static import (`EvaluateModule` cache invariant).
- Ошибки resolve/load/link/evaluation приводят к reject Promise. Синхронный
  throw допустим только на фазе вычисления аргументов/текущего syntactic
  context, не на host-load.
- `import.meta` — MetaProperty, допустима только в module goal (в script goal
  — syntax error как для неразрешённого meta-property). Значение — один и тот же
  объект на module record (null prototype, extensible), наполняемый host-ом.
- Referrer: для module import — specifier текущего модуля; для script/eval/
  REPL — пустая строка/host-defined referrer, передаваемый в `OnModuleResolve`.

**Изменения по модулям.**
- `src/jsast.pas`: `TJSImportExpression`/`nkImportExpression` и
  `TJSImportMetaExpression`/`nkImportMeta`.
- `src/jsparser.pas`: разбор `import(` как CallExpression-подобной формы,
  запрет `import` как обычного идентификатора в неподдерживаемых позициях,
  разбор `import.meta`; проверка module-goal для `import.meta`.
- `src/jscompiler.pas`/`src/jsopcode.pas`: `opImport`/`opImportMeta` и
  `TJSFunctionProto.ModuleSpecifier`, наследуемый вложенными функциями.
- `src/jsvm.pas`: выполнение dynamic import через engine/module manager API,
  создание Promise capability в текущем realm/heap; отсутствие фоновых потоков.
- `src/jsmodules.pas`: `DynamicImport`/`GetImportMeta`, `TJSModuleRecord.
  ImportMeta`, host-hook `PopulateImportMeta`, общий кэш/граф; ошибки
  resolve/load/link/parse/eval превращаются в rejected Promise.
- `src/jsengine.pas`: публичный `OnModuleImportMeta`; bridge вызывает его один
  раз на module record; referrer-контракт задокументирован.

**Тесты.**
- `tests/modules_test.lpr`: dynamic import из script и из module, same namespace,
  rejected Promise на missing module/load error/link error/eval throw, referrer
  передаётся в resolve, `import.meta` identity/stable object, `import.meta`
  только в module goal, `await import()`, GC между load и settle,
  host-gated Promise + `ProcessDeferred`.
- `tests/cases/` (если CLI/module harness позволит): script-level smoke через
  существующий механизм; иначе покрыть через `modules_test`/host test.
- После реализации — прогон ES5.1 и ES2015 subset.

**Риски/блокеры.** Нельзя бросать host-load ошибку синхронно мимо Promise;
нельзя создавать второй namespace для уже загруженного модуля; нужен корректный
referrer для относительных specifier-ов; `import.meta` не должен быть доступен
в обычном script/eval.

**DoD.** `import()` и `import.meta` работают по контракту, ошибки доставки
модуля видны как rejected Promise, docs/API синхронизированы.

#### История: MOD-5 — import attributes / JSON modules (реализовано)

**Статус.** Реализовано в §15.66; план ниже сохранён как критерий полноты.

**Цель.** Поддержать статический и динамический импорт JSON-модулей с явным
атрибутом типа.

**Семантика.**
- Синтаксис `with { type: "json" }` для static import/export-from и dynamic
  `import(specifier, options)`.
- Поддерживаем только `type: "json"`; неизвестный тип/атрибут — ошибка по
  текущему выбранному режиму (syntax/load error, явно документировать).
- JSON module record: parse JSON текста в JS-значение, экспортировать как
  default export namespace/module record; namespace identity стабильна.

**Изменения.**
- `jsparser/jsast`: `ModuleType` у import/export-from и `Options` у
  `TJSImportExpression`; `ParseImportAttributes` валидирует `with`.
- `jscompiler/jsvm`: dynamic options передаются вторым операндом `opImport`.
- `jsmodules/jsengine`: type-aware request/cache, synthetic JSON-record с
  `*default*`, `TJSModuleHost.ParseJSON`/engine JSON parser; host выбирает
  политику загрузки, небезопасного fallback нет.

**Тесты.** static/default/namespace/re-export JSON, dynamic options, invalid
JSON, unknown type/attribute и повторный namespace.

**Статус блокера.** MOD-4 готов; `assert` не поддерживается, используется
только `with`/`type: "json"`.

#### История: дешёвые независимые задачи после MOD-5

Этап A завершён; далее крупные дорожки этапа B. Каждый пункт независим от крупных дорожек, кроме
указанных связок.

**OBJ-5 — symbols as WeakMap/WeakSet keys (реализовано в §15.67).**
- `jscollections.pas`: `set`/`add` принимают object и незарегистрированный
  symbol (`Symbol.for` — TypeError); `get`/`has`/`delete` для не-ключевых примитивов
  возвращают undefined/false.
- Хранение — общий entry-list, identity по внутреннему строковому ключу
  symbol. Object-ключи по-прежнему не трассируются и чистятся
  `PruneWeakEntries`; symbols в текущей модели heap не собираются.
- Тесты: set/get/has/delete для symbol key, symbol в WeakSet, разные symbol-ы,
  TypeError для `Symbol.for`/string/number, survival в `gc_test`.

**OBJ-4 — полная species-маршрутизация (реализовано в §15.68).**
- Аудит мест создания производных объектов: `Array.prototype.map/filter/
  slice/concat/splice/flat/flatMap`, typed-array-подобные пути позже, `Promise`
  уже использует species частично — проверить все точки.
- Ввести единый helper `SpeciesConstructor`/`ArraySpeciesCreate` в
  `jsbuiltins.pas`/`jsstdlib.pas`/`jsvalue.pas` по фактической архитектуре.
- Тесты: `Symbol.species` на Array/Promise subclasses, `undefined`/invalid
  constructor fallback, отсутствие лишнего чтения species где не требуется.

**ASY-6 — unhandled-rejection диагностика и точный порядок микрозадач (реализовано в §15.69).**
- Добавить per-engine tracking pending Promise rejection: detect unhandled on
  microtask checkpoint when no handler attached; обработать late `then/catch`.
- Не ломать существующий `TJSDeferredQueue`/microtask drain; порядок существующих
  Promise jobs и `queueMicrotask` сохранить.
- CLI/host API: диагностическое событие/счётчик/коллбек (только через
  `TJSEngine`, без глобального состояния), документация.
- Тесты: unhandled rejection, handled later, async/await rejection, порядок
  microtasks относительно timer/processDeferred.

**Async iterator helpers (M).**
- Реализовать методы из §11.3 (`Iterator.prototype` async аналоги там, где
  входят в текущее подмножество: `toAsync` уже есть; проверить недостающие
  async helper-методы по актуальному списку проекта).
- Переиспользовать iterator close protocol и Promise/microtask путь; не
  добавлять фоновые потоки.
- Тесты: sync iterator -> async helper chain, rejection propagation, close on
  abrupt completion.

**HOST-5 — `using` / explicit resource management (M, реализовано в §15.71).**
- Parser/AST/compiler/VM: `using`/`await using` declarations, disposal protocol
  (`Symbol.dispose`/`Symbol.asyncDispose`), suppressed errors (`SuppressedError`
  уже есть).
- Область: block/script/module scopes; корректный порядок dispose в reverse
  order; ошибки dispose и тело блока комбинируются по спецификации.
- Тесты: sync dispose success/throw, null/undefined resource, nested disposers,
  exception suppression.

**HOST-6 — `await using` (M, реализовано в §15.71).**
- Расширить HOST-5 async dispose путём; в async function/module/TLA-контексте
  разрешить `await using`.
- Тесты: async dispose, await in dispose, rejection/suppressed error.

**ASY-5 — proper tail calls в strict mode (M, реализовано в §15.72).**
- Только strict mode, только calls in tail position по спецификации.
- Изменение VM/frame: переиспользование текущего кадра вместо роста стека;
  сохранить stack traces/debugger semantics в разумном документированном виде.
- Тесты: глубокая рекурсия в strict mode, взаимная рекурсия, отсутствие PTC в
  non-strict/sloppy contexts, корректные аргументы/this/closure.

#### История: крупные дорожки этапа B (фиксированный порядок)

W3-0 (§24.10.0) закрыт. Аудит зависимостей показал, что дорожки W3-B
нельзя запускать полностью
параллельно: несколько из них меняют одну и ту же объектную модель, GC или
контракт маршалинга. Порядок ниже минимизирует повторные аудиты. Параллельно
можно только готовить данные: генератор таблиц `HOST-3` и локальный набор
данных для `HOST-1` (шесть локалей + программные параметры/JSON); в текущем
подмножестве оба реализованы. Полный CLDR в план не входит.

0. Подготовительные контракты до начала кода: владение binary backing store и
   его учёт в `MemoryLimit`, единая диспетчеризация internal methods, post-GC
   cleanup queue, structured clone/transfer policy и минимальный набор локалей
   Intl.
1. `BIN-4` — базовый BigInt (L, реализовано в §15.73).
   - Новый primitive kind/string representation/арифметика/сравнения/ToString.
   - Literal parsing (`123n`), unary/binary ops, `BigInt()` constructor, нельзя
     смешивать с Number без явных правил.
   - Тесты: arithmetic/comparison/bitwise/TypeError mixing, JSON throws.
   - `BigInt64Array`/`BigUint64Array` переносятся в `BIN-1`: typed-array-часть
     требует storage из `BIN-1`, а primitive-часть уже будет готова.
2. `BIN-1` — typed arrays / ArrayBuffer / DataView (XL, реализовано в §15.74).
   - Новый storage kind для binary data (`TJSArrayBufferData`/byte backing store),
     `byteLength`, detached state; transfer-list используется только в `BIN-2`/`F12`.
   - TypedArray constructors/prototypes, `BYTES_PER_ELEMENT`, indexed access,
     `%TypedArray%` intrinsic, DataView get/set; сразу включая
     `BigInt64Array`/`BigUint64Array`.
   - Species-зависимые typed-array методы реализуются сразу через общий helper,
     потому что `OBJ-4` оставил typed-array-подобные пути на потом.
   - GC/MemoryLimit: учитывать backing store в лимите/учёте памяти.
   - Тесты: создание, view offsets, endian/DataView, detach semantics, bounds.
3. `BIN-6` → `BIN-5` → `BIN-2` — зависимые продолжения `BIN-1` (реализовано
   в §15.75).
   - `BIN-6`: `Uint8Array.fromBase64/toBase64/fromHex/toHex`.
   - `BIN-5`: `Float16Array`; `Math.f16round` уже реализован.
   - `BIN-2`: resizable/transferable/detached `ArrayBuffer`; transfer в
     `postMessage` оформляется в `F12`.
4. `OBJ-1` — Proxy (L/XL), затем `OBJ-2` revocable (ядро реализовано в §15.76).
   - Внутренние object traps: get/set/ownKeys/defineProperty/deleteProperty/
     has/apply/construct/getPrototypeOf/setPrototypeOf/isExtensible/preventExtensions.
   - Invariant validation по спецификации; запрет proxy-as-prototype exotic loops
     там, где нужно.
   - Производительность: быстрый путь для обычных `TJSObject` без proxy flag.
   - Порядок после `BIN-1` позволяет один раз проверить traps для array, function
     и typed-array internal methods, а не переаудировать их позже.
   - OBJ-2: `Proxy.revocable`, revoke state.
   - Тесты: traps/invariants/revocation/array/function proxy/Reflect interaction.
5. `HOST-4` — WeakRef/FinalizationRegistry (L, реализовано в §15.77).
   - `TJSHeap` расширен post-sweep очередью `TJSFinalizationJob`; callback и
     `HeldValue` — GC-корни до выполнения.
   - Финализаторы не выполняются внутри `CollectGarbage` или в произвольной
     точке нативного вызова/исключения; очередь дренируется на idle-границе
     (`DrainMicrotasks`, ручной `CollectGarbage`).
   - Тесты: `tests/cases/weakref_finalization_es2021.js`, `tests/gc_test.lpr`
     (cleanup callback, unregister, weak target) и Test262
     `built-ins/WeakRef`/`built-ins/FinalizationRegistry`.
6. `F12` — workers/event loop (XL, реализовано в §15.78, host-подмножество).
   - Отдельные engine instances на потоках, message passing, structured
     clone/transfer; mutable JS-объекты между потоками не разделяются.
   - Event loop и таймеры worker-а крутятся host-driven `ProcessDeferred`;
     глобального планировщика нет. Браузерный `Worker` global/`importScripts`
     вне подмножества.
7. `BIN-3`/C1/C2 — `SharedArrayBuffer`/`Atomics` (fixed-length и growable)
   реализованы в §15.79; `Atomics.wait`/`notify`/`waitAsync`, worker sharing,
   `grow`/`maxByteLength` и length-tracking views готовы.
8. `HOST-1` — Intl (XL, практическое подмножество реализовано в §15.81).
   - `Collator`, `NumberFormat`, `DateTimeFormat`, `PluralRules`; шесть
     встроенных локалей (`en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`),
     `root`/`en-US` fallback.
   - Полный CLDR в план не входит (решение 2026-12-22): параметры локали
     задаются программно (`RegisterIntlLocale`), из JSON и через
     `IntlDefaultLocale`; поддержаны практические JS-опции.
   - Тесты: `intl_es6`, `intl_c4b`, `intl_tr`, `intl_be`, `intl_options`,
     `intl_file_test`, `intl_programmatic_test`.

`HOST-3` реализован в §15.80 на generated-таблицах Unicode 15.0.0.
- Поддержаны NFC/NFD/NFKC/NFKD, алгоритмический Hangul, reject invalid form.
- Тест: `normalize_es6`; Unicode 15.1 — обновление данных.

#### История: блокеры и зависимости этапа B (сводно)

- Порядок: `W3-0` (долги), `HOST-4`, F12, BIN-3, HOST-1 и HOST-3 закрыты;
  `W3-B`: `BIN-4`/`BIN-1`/`BIN-6`/`BIN-5`/`BIN-2` и ядро `OBJ-1`/`OBJ-2`
  готовы; этап B завершён.
- `BIN-2`/`BIN-5`/`BIN-6` после `BIN-1`; transfer в `postMessage` реализован в F12.
- `BigInt64Array`/`BigUint64Array` готовы в `BIN-1`.
- `OBJ-1` после `BIN-1`: traps должны один раз покрыть array/function/typed-array
  internal methods; `OBJ-2` после `OBJ-1`.
- `HOST-4` закрыт: post-sweep cleanup queue в `TJSHeap`, финализаторы не
  выполняются внутри `CollectGarbage`.
- `F12`/`BIN-3`/C1/C2 закрыты: host worker runtime, structured clone,
  fixed-length и growable SharedArrayBuffer, Atomics с `waitAsync` готовы.
- `HOST-1`/C4b реализованы для en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY (Collator root/en
  fallback) плюс программные параметры/JSON/default locale; полный
  CLDR/timezone/collation вне плана (решение 2026-12-22).
  `HOST-3` реализован на Unicode 15.0.0-таблицах.
- `HOST-2` Temporal, decorators, source phase imports —
  после финализации спецификации/Stage 4.
- R-1a/R-1b закрыты (ALG-3, §24.5/§24.10.1b); остаточный fallback на R-1a
  сохраняет per-match лимиты на NP-трудных backref-фрагментах.

#### История: критерий готовности плана

План считается выполненным по пункту, когда код, тесты, Test262-срез,
документация и чек-листы синхронизированы; недоделанные ветки/заглушки не
допускаются.
