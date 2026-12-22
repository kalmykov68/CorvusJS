# CorvusJS — планы на будущее: крупные ES-возможности

Документ фиксирует **backlog** возможностей за пределами уже реализованного
подмножества; текущее состояние и закрытые этапы — `ARCHITECTURE.md` §22/§24.10.
Здесь нет обязательств по срокам: пункт берётся в работу только при
подтверждённой практической потребности.

Правила проекта (см. `AGENTS.md`) действуют и для этих пунктов: только
Free Pascal/ObjFPC, без дженериков и динамических массивов, изменяемые
коллекции — наследники `TList`, строки — `UnicodeString`, отсутствие
глобального изменяемого состояния, документация пишется до реализации.

## Критерии выбора и порядок

Приоритет — не «догнать весь ES2020», а пригодность движка для встраивания.
Порядок ниже отражает зависимость этапов и риск для существующего ядра.

| № | Возможность | Зависит от | Объём | Риск |
|---|---|---|---|---|
| F1 | Генераторы (`function*`, `yield`) — **готово** (ASY-1) | — | XL | высокий |
| F2 | `async`/`await` — **готово** (ASY-2) | F1 + Promise | L | высокий |
| F3 | Модули (`import`/`export`, dynamic import, JSON/import attributes) — **готово** (MOD-1…MOD-5) | — | XL | высокий |
| F4 | `Proxy` — **готово** (OBJ-1/OBJ-2, полная invariant-матрица) | — | L | высокий |
| F5 | Typed arrays / `ArrayBuffer` / `DataView` — **готово** (BIN-1) | — | XL | средний |
| F6 | `BigInt` — **готово** (BIN-4) | — | L | высокий |
| F7 | RegExp `u`/`s`/`d`, named groups, lookbehind, `\p{...}`, `v`, inline modifiers — **готово** (практический объём) | — | M/L | средний |
| F8 | `String.prototype.normalize` — **готово** (HOST-3) | — | M | низкий |
| F9 | Proper tail calls (strict) — **готово** | — | M | средний |
| F10 | `WeakRef` / `FinalizationRegistry` — **готово** (HOST-4) | GC | M | высокий |
| F11 | `Intl` — **готово** (HOST-1/C4b, en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY; Collator fallback; программные параметры/JSON/default locale) | — | XL | средний |
| F12 | Worker-потоки / async I/O — **готово** (host subset) | F3, event loop | XL | высокий |

Декомпозиция ES2018–ES2026+ и топологический порядок без блокировок —
в разделе «Roadmap: ES2018–ES2026+», §11.

## F1. Генераторы (`function*`, `yield`, `yield*`) — реализовано

**Статус.** ASY-1 реализован: resumable `RunFrameCore`, `TJSFrame.SuspendedStack`, `opGeneratorStart/opYield/opYieldStar/opYieldCheckReturn`, `%GeneratorPrototype%`/`%GeneratorFunction%`, GC-трассировка приостановленного кадра и debugger-resume. Тесты: `generator_es6.js`, `gc_test`, `debug_test`; supported-subset 6707/6707 файлов, 13237/13237 запусков. Подробности — `ARCHITECTURE.md` §15.60/§24.2.

**Почему рефакторинг.** Сейчас `TJSVM.RunFrame` — рекурсивный вызов без
приостановки: кадр живёт только во время выполнения функции. Генератору нужен
suspension/resume: сохранение `pc`, операндного стека, окружений, `try/finally`
и обработчиков исключений между вызовами `next()`.

**Затрагиваемые модули:** `jslexer.pas` (`function*`), `jsparser.pas`,
`jsast.pas`, `jscompiler.pas` (генерация resume-таблиц/состояний),
`jsopcode.pas` (опкоды suspend/resume), `jsvm.pas` (новый вид кадра),
`jscore.pas` (объект-генератор и его трассировка).

**Ключевые вопросы:** взаимодействие с `finally`, `try/catch`, `for-of`,
`yield*` (делегирование), `return()`/`throw()` у iterator-а, GC-трассировка
приостановленного кадра, отладчик (шаги внутри генератора).

**Критерии готовности:** собственный набор `generator_es6.js`; корректная
работа `yield` в циклах/`try`; `for-of` по генератору; отладочные паузы не
ломают resume; Test262-срез ES2015 для генераторов (после F7-подобного
runner-а).

## F2. `async`/`await` — реализовано

**Статус.** ASY-2 реализован: async functions/arrows/methods, `opAwait`, `TJSAsyncContext`, `TJSAsyncHost`, микрозадачный resume, `%AsyncFunction%`, GC/debugger. Тесты: `async_await.js`, `gc_test`, `debug_test`; supported-subset 6707/6707 файлов, 13237/13237 запусков. Подробности — `ARCHITECTURE.md` §15.61/§24.6. `for await...of`/`Symbol.asyncIterator` — ASY-3a (реализовано); async generators — ASY-3b (реализовано); top-level await — ASY-4
(реализовано, §24.9).

**Почему рефакторинг.** `async`-функция — это генератор + Promise: нужна
приостановка на `await` и возобновление по микрозадаче. Без F1 реализация
потребует дублировать machinery приостановки.

**Затрагиваемые модули:** парсер/компилятор (async-функции, async arrows и
methods), VM (await как suspension point), `jspromise.pas` (интеграция
реакций), `jsengine.pas` (порядок микрозадач).

**Ключевые вопросы:** порядок микрозадач, `await` в циклах, ошибки и
`try/catch`, `async`-стрелки, `await` верхнего уровня (только с модулями),
unhandled rejection.

**Критерии готовности:** `async_await_es6.js`; цепочки/ошибки/циклы;
отсутствие регрессий Promise-тестов.

## F3. Модули (`import`/`export`, `import()`) — реализовано

**Почему рефакторинг.** Нужны новые синтаксические формы, линковка модулей,
live bindings, циклы импорта, отдельное module-окружение и host-API загрузки
(`ResolveModule`/`LoadModule`). Текущий `Evaluate` исполняет один скрипт.

**Затрагиваемые модули:** `jslexer.pas`, `jsparser.pas`, `jsast.pas`,
`jscompiler.pas`, `jsvm.pas`, `jsengine.pas` (loader/registry), документация
host-API.

**Ключевые вопросы:** static/dynamic import, default/named exports,
live bindings, циклические графы, кэш модулей per-engine, source name,
top-level await (ASY-4, реализовано), безопасность путей и sandbox.

**Критерии готовности:** host-API загрузки, тесты циклов/ошибок/повторного
импорта; отсутствие глобального состояния.

## F4. `Proxy` — реализовано (OBJ-1/OBJ-2)

**Почему рефакторинг.** Proxy требует перехвата **всех** внутренних методов
объекта: `[[Get]]`, `[[Set]]`, `[[HasProperty]]`, `[[Delete]]`,
`[[DefineOwnProperty]]`, `[[GetOwnProperty]]`, `[[OwnPropertyKeys]]`,
`[[GetPrototypeOf]]`, `[[SetPrototypeOf]]`, `[[IsExtensible]]`,
`[[PreventExtensions]]`, `[[Apply]]`, `[[Construct]]`. Сейчас эти операции
размазаны по `TJSObject`, VM hot-path и stdlib; нужна единая точка
диспетчеризации и проверка инвариантов.

**Затрагиваемые модули:** `jscore.pas` (внутренние методы/инварианты),
`jsvm.pas` (property/call пути), `jsstdlib.pas` (Reflect уже готов как
спутник), `jsjson.pas` (обход свойств), GC-трассировка handler-ов.

**Ключевые вопросы:** revocable Proxy, инварианты non-configurable,
производительность hot-path (не сломать прямые пути для обычных объектов),
совместимость с `with`/for-in/descriptors.

**Критерии готовности:** `proxy_es6.js` на все ловушки и инварианты;
бенчмарки обычных объектов без регрессий.

## F5. Typed arrays, `ArrayBuffer`, `DataView` — реализовано (BIN-1/BIN-2/BIN-5/BIN-6)

**Почему рефакторинг.** Нужен новый вид объектного хранилища (бинарный
буфер), элементы с фиксированным размером и numeric conversion, а также
учёт памяти в `MemoryLimit`. `TJSObject` сейчас хранит только property map /
dense array.

**Затрагиваемые модули:** `jscore.pas` (буферы/виды), `jsbuiltins.pas` /
новый `jstypedarray.pas`, `jsjson.pas` (не сериализуются как массивы),
`jsengine.pas` (лимит памяти), `jsvm.pas` (индексация/ToNumber).

**Ключевые вопросы:** `ArrayBuffer`/`SharedArrayBuffer`, `Int8…Float64`,
`BigInt64` (зависит от F6), detached buffer, endianness в `DataView`,
`%TypedArray%.prototype` и species.

**Критерии готовности:** `typedarray_es6.js`; корректные conversion/overflow;
MemoryLimit учитывает буферы.

## F6. `BigInt` (BIN-4, реализовано)

**Почему рефакторинг.** Новый primitive-kind и арифметика над
произвольной точностью. Нужны литералы `123n`, сравнения, `typeof`,
запрет смешивания с Number, `BigInt.asIntN/asUintN`, интеграция с typed
arrays.

**Статус:** реализовано в `ARCHITECTURE.md` §15.73. Представление — знак плюс
каноническая десятичная строка (без динмассивов); typed-array-виды
`BigInt64Array/BigUint64Array` реализованы в `BIN-1`.

**Затрагиваемые модули:** новый `jsbigint.pas`, `jscore.pas` (`jvkBigInt`,
конверсии, хеширование property key), `jslexer.pas`, `jsparser.pas`,
компилятор/константы (в константах байт-кода сейчас только примитивы),
VM-арифметика, `jsstdlib.pas`, `jsjson.pas`.

**Ключевые вопросы:** представление (знак + десятичная строка), деление/
остаток, сдвиги, GC-учёт, запрет неявных Number-операций.

**Критерии готовности:** `bigint_es6.js`; точные операции; корректные ошибки
смешанной арифметики. Выполнено, включая Test262 `built-ins/BigInt`.

## F7. Полный RegExp `u` (и смежные флаги) — реализовано в практическом объёме

**Почему рефакторинг.** Текущий матчер работает по кодовым единицам UTF-16;
`u`-режим требует кодовых точек, корректной обработки surrogate pairs,
`\u{...}`, классов, кванторов и `.` по code point. Дополнительно возможны
`s` (dotAll), `d` (indices), named groups и lookbehind.

**Затрагиваемые модули:** `jslexer.pas` (regex-литералы), `jsregex.pas`
(парсер/матчер), `jsstdlib.pas` (`match/replace/split/search`).

**Ключевые вопросы:** backtracking по code points, производительность,
legacy-escape-совместимость без `u`, `lastIndex` в UTF-16/code point.

**Критерии готовности:** `regex_u_es6.js`; Node-differential по
поддерживаемому подмножеству; отсутствие регрессий ES5-regex.

## F8. `String.prototype.normalize` — реализовано (HOST-3)

**Статус.** HOST-3 реализован в §15.80: NFC/NFD/NFKC/NFKD, generated-таблицы Unicode 15.0.0, алгоритмический Hangul; тест `normalize_es6`. Полная таблица Unicode 15.1 — обновление данных.

**Почему рефакторинг.** NFC/NFD/NFKC/NFKD требуют таблиц Unicode
нормализации и декомпозиции; объём данных существенный, нужен формат
хранения без динамических массивов/дженериков.

**Затрагиваемые модули:** новый `jsunidata.pas` (или статические таблицы),
`jsstdlib.pas`.

**Ключевые вопросы:** размер бинарника, выбор подмножества Unicode,
кэширование per-engine (без глобального состояния).

**Критерии готовности:** `normalize_es6.js` на канонические примеры и
идемпотентность; документированное покрытие Unicode-версии.

## F9. Proper tail calls (strict) — реализовано

**Почему рефакторинг.** Нужно переиспользование кадра для хвостового вызова
в strict-коде; сейчас вызовы рекурсивны и растут стеком. Требует аккуратной
работы с `arguments`, `try/finally`, отладчиком и бюджетами.

**Затрагиваемые модули:** компилятор (детект tail position), VM (reuse frame),
отладчик (стек).

**Ключевые вопросы:** только strict mode, `finally`/`with`/eval, сохранение
наблюдаемого стека, лимиты.

**Критерии готовности:** `tailcalls_es6.js`; отсутствие роста стека в
хвостовой рекурсии; Test262 tail-call-срез.

## F10. `WeakRef` / `FinalizationRegistry` — реализовано (HOST-4)

**Статус.** HOST-4 реализован: `TJSWeakRefObject` с нетрассируемым target,
`TJSFinalizationRegistryObject` с ячейками и post-sweep очередью
`TJSFinalizationJob`; движок дренирует cleanup-задачи на idle-границе,
ошибки попадают в `LastError`. Тесты: `weakref_finalization_es2021.js`,
`gc_test`; Test262 `built-ins/WeakRef`/`built-ins/FinalizationRegistry`.
Подробности — `ARCHITECTURE.md` §15.77.

**Почему рефакторинг.** Нужны слабые ссылки и post-GC-очистка; текущий GC
знает только сильные корни и weak-коллекции с pruning. `FinalizationRegistry`
требует отложенных callback-ов после sweep.

**Затрагиваемые модули:** `jscore.pas` (weak refs, очередь finalizer-ов),
`jsvm.pas`/`jsengine.pas` (выполнение finalizer-ов на idle-границе).

**Ключевые вопросы:** отсутствие утечек, deterministic-тесты, порядок
относительно Promise-микрозадач, запрет во время нативного вызова.

**Критерии готовности:** `weakref_finalization_es2021.js` + Pascal GC-тест;
отсутствие падений после sweep. Выполнено для поддерживаемого подмножества.

## F11. `Intl` — реализовано (HOST-1, практическое подмножество)

**Статус.** HOST-1 + C4b реализованы в §15.81: NumberFormat/DateTimeFormat/Collator/PluralRules для en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY (Collator root/en fallback); программные параметры локали (`RegisterIntlLocale` + `TJSIntlLocaleParams`), `IntlDefaultLocale`, JSON и практические JS-опции (`numberingSystem`, `calendar`, `hourCycle`, `timeZone`, `currencyDisplay`, `signDisplay`, `numeric`, `caseFirst`, `usage`). Тесты `intl_es6`, `intl_c4b`, `intl_tr`, `intl_be`, `intl_options`, `intl_file_test`, `intl_programmatic_test`. **Решение 2026-12-22:** полный CLDR/timezone/collation в план не входят; нужные параметры задаются программно/JSON.

**Почему рефакторинг.** Нужны locale-данные (collation, number/date
formatting), которых нет в RTL в нужном объёме; это отдельная подсистема
с большим объёмом данных.

**Затрагиваемые модули:** новый `jsintl.pas`, `jsdate.pas`, `jsstdlib.pas`.

**Ключевые вопросы:** объём данных, выбор локалей, форматирование
чисел/дат, `Collator`/`DateTimeFormat`/`NumberFormat`, отсутствие глобального
кэша.

**Критерии готовности:** базовый `intl_es6.js`; документированный список
локалей/ограничений.

## F12. Worker-потоки / async I/O — реализовано (host subset)

**Статус.** F12 реализован в host-подмножестве: `jsworker.pas`,
`TJSWorker`/`TJSWorkerManager`, отдельный engine на потоке, structured
clone/transfer и worker event loop. Браузерный `Worker` global/`importScripts`
остаются вне подмножества. Подробности — `ARCHITECTURE.md` §15.78.

**Почему рефакторинг.** Нужен event loop и маршалинг значений между
потоками/движками; сейчас есть только per-engine deferred-очередь и
`Protect`. Требуется контракт владения и отмены.

**Затрагиваемые модули:** новый `jsworker.pas`, `jsdefer.pas`/`jsengine.pas`
(для контрактов), host-API, документация.

**Ключевые вопросы:** передача `TJSValue` между heap-ами, structured clone,
`Protect`, завершение worker-а, бюджеты/лимиты, отсутствие гонок.

**Критерии готовности:** стресс-тест на нескольких потоках; отсутствие
утечек и гонок. Выполнено в `tests/workers_test.lpr` (manager, transfer,
ошибки и несколько worker-ов).

## Что уже сделано и не входит в этот backlog

M59–M61 (см. `ARCHITECTURE.md` §15.55) закрыли ES2015–ES2017 без крупного
рефакторинга: library statics, `Symbol`/well-known символы, `Reflect`,
`0b/0o`, `**`, RegExp `y`, `Map`/`Set`/`WeakMap`/`WeakSet`,
`Promise`/`queueMicrotask`. Waves 0/1 roadmap (ES2019–ES2026 syntax/library,
Iterator helpers, Unicode RegExp `u`/`v`/`\p{...}` в практическом объёме)
также реализованы. Генераторы (F1/ASY-1), `async/await` (ASY-2),
async iteration/generators (ASY-3a/3b) и модули (MOD-1/2/3) закрыты;
top-level await (ASY-4) реализован по плану `ARCHITECTURE.md` §24.9,
`BIN-4` (BigInt) реализован в §15.73, `WeakRef`/`FinalizationRegistry` —
в §15.77.
`Proxy`/`Proxy.revocable`, `WeakRef`/`FinalizationRegistry`, host worker runtime,
`normalize` и практическое `Intl` готовы; полный CLDR/Intl в план не входит
(решение 2026-12-22), остальные перечисленные выше расширения остаются в
этом документе как будущие этапы.

## Roadmap: ES2018–ES2026+ (дополнение к F1–F12)

Статус: **план/backlog**, не обязательство по срокам. Из F1–F12 остаются
только расширения (полный CLDR/Intl вне плана); генераторы,
async, модули, `BigInt`, typed arrays, `Proxy`,
`WeakRef`/`FinalizationRegistry`, host worker runtime (F12), `normalize` и
практическое `Intl` закрыты.
Этот раздел добавляет недостающий **синтаксис и library-слой ES2018–ES2026+**
и раскладывает всё по волнам с зависимостями, модулями и критериями.

**Уже выполнено:** `SYN-1…SYN-6` (optional chaining, `??`, logical
assignment, numeric separators, optional catch binding, hashbang) — см.
`ARCHITECTURE.md` §15.56 и тесты `optional_chaining.js`,
`es2019_2021_syntax.js`, `hashbang.js`. Также выполнен базовый library-пакет
уровня 0/1: `globalThis`, Array at/findLast/flat/flatMap/toSorted/toReversed/
toSpliced/with, Object fromEntries/hasOwn/groupBy, Map.groupBy, String
trimStart/trimEnd/replaceAll/isWellFormed/toWellFormed, `RegExp.escape`,
`Error.cause/isError`, `AggregateError`, `Math.f16round/sumPrecise`, Promise
finally/allSettled/any/withResolvers/try, Set methods, JSON superset и
well-formed stringify, `String.matchAll`/`Symbol.matchAll`, Iterator helpers
и глобальный `Iterator` — см. §15.57 и `es2019_2026_library.js`. Из Wave 1 выполнены `RE-1` (dotAll), `RE-2` (named groups), `RE-3`
(lookbehind), `RE-4` (`\p{...}`), `RE-5` (`u`), `RE-6` (hasIndices),
`RE-7` (`v`), `RE-8` (duplicate named groups), `RE-9` (inline modifiers) и
`RE-10` (Symbol dispatch) — в практическом объёме Unicode 15.1 без emoji
string properties. ASY-1 (генераторы), ASY-2 (`async`/`await`), ASY-3a/3b
(async iteration/generators), MOD-1/MOD-2/MOD-3 (модули), ASY-4
(top-level await), MOD-4 (`import()`/`import.meta`) и MOD-5 (import
attributes/JSON-модули), `BIN-4` (BigInt), `BIN-1` (ArrayBuffer/DataView/
typed arrays), `BIN-6`/`BIN-5`/`BIN-2`, `HOST-4`
(`WeakRef`/`FinalizationRegistry`), F12 (host workers) и `BIN-3`
(fixed-length SAB/Atomics), HOST-1 (Intl/C4b, шесть локалей + программные
параметры/JSON/default locale) и HOST-3 (normalize)
реализованы; этап A закрыт. Этап B завершён; остались R-1 spike/оптимизации
и расширения вне текущего подмножества. Полный порядок и блокеры — §11 и
`ARCHITECTURE.md` §24.10.

**Ограничения Unicode RegExp:** данные UCD 15.1; emoji string properties
(`RGI_Emoji`/`Basic_Emoji`) вне подмножества; `\q` с set-операциями и
negated-классами отклоняется; duplicate named groups без полной статической
проверки; `i` для property escapes — BMP simple case folding. Тяжёлые
generated property-тесты Test262 (`Any`/`Assigned`/`Script_*`) не входят в
курируемый прогон: простые кванторы обрабатываются итеративно, сложные
grouped-паттерны защищены per-match RangeError. Полная explicit-stack
переработка для 10^6 code units требует анализа вариантов (explicit-stack,
сегментация/лимит рекурсии, bytecode-VM и др.) и выбора быстродействующей
правки без ошибок/регрессий.

### 1. Принципы планирования

- Цель — не «догнать весь ES2026», а пригодность движка для встраивания.
  Полный конформанс ES2026 — отдельная долгая программа, а не один этап.
- Каждая волна должна быть самостоятельно полезной и не ломать ES5.1-базу.
- Порядок определяется зависимостями: сначала дешёвый syntax/library-слой,
  затем RegExp-конформанс, затем подсистемы исполнения (generators → async →
  modules), затем объектная модель и бинарные данные.
- Действуют ограничения `AGENTS.md`: ObjFPC, без дженериков и динамических
  массивов, изменяемые коллекции — наследники `TList`, строки `UnicodeString`,
  всё состояние per-engine, документация пишется до реализации.
- Для каждой волны обязательны: `./compile.sh`, `./tests/run_tests.sh`,
  расширение Test262-среза и отдельный регрессионный тест.

Легенда объёма: **S** — дни, **M** — 1–3 недели, **L** — 3–8 недель,
**XL** — больше 8 недель (грубая оценка, не контракт).

### 2. Сводная матрица версий

| Версия | Статус в CorvusJS | Чего не хватает |
|---|---|---|
| ES2015 | да для практического подмножества (модули, typed arrays, Proxy с полной invariant-матрицей, species, proper tail calls, `normalize`, `Intl` en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY + программные параметры/JSON/default locale) | полный CLDR вне плана; полный Test262-конформанс не заявляется |
| ES2016 | да | — (`**`, `Array.includes`) |
| ES2017 | да (async/await, SharedArrayBuffer/Atomics) | — |
| ES2018 | да (`Promise.finally`, RegExp `s`/named groups/lookbehind/`\p{...}`, generators, async iteration, async generators) | — |
| ES2019 | да (optional catch binding, `Symbol.description`, `flat/flatMap`, `fromEntries`, `trimStart/trimEnd`, stable sort, JSON superset, well-formed `stringify`) | — |
| ES2020 | да (`?.`, `??`, `globalThis`, `Promise.allSettled`, `String.matchAll`, `import()`/`import.meta`, `BigInt`) | — |
| ES2021 | да (logical assignment, numeric separators, `replaceAll`, `Promise.any`/`AggregateError`, `WeakRef`/`FinalizationRegistry`) | — |
| ES2022 | да (классы/поля/private/static blocks, `Array/String/TypedArray.at`, `Object.hasOwn`, `Error.cause`, RegExp `d`, top-level await) | полный Intl/CLDR вне плана |
| ES2023 | да (hashbang, `findLast/findLastIndex`, `toSorted/toReversed/toSpliced/with`, symbols as WeakMap keys) | — |
| ES2024 | реализовано (groupBy, withResolvers, isWellFormed/toWellFormed, Math.f16round, RegExp `v`, resizable/transferable `ArrayBuffer`, `Float16Array`, `Atomics.waitAsync`, growable `SharedArrayBuffer`) | — |
| ES2025/2026 | частично/практически (Iterator helpers sync/async, Set methods, `Promise.try`, `RegExp.escape`, `Error.isError`, `Math.sumPrecise`, duplicate named groups, RegExp modifiers, import attributes, base64/hex `Uint8Array`, `using`/`await using`, `Map/WeakMap getOrInsert*`) | `Temporal`, decorators, source phase imports, `Array.fromAsync`, immutable `ArrayBuffer`; полный ES2026-конформанс не заявляется |
| вне ES | — | браузерный `Worker` global/`importScripts`, полный CLDR/Intl (вне плана), DAP/source maps/console |

### 3. Волна 0 — дешёвый syntax/library-слой (S/M)

Не требует изменения модели исполнения. Затрагивает `jslexer`, `jsparser`,
`jsast`, `jscompiler`, `jsvm`, `jsstdlib`, `jsbuiltins`, `jsjson`,
`jspromise`, `jscollections`.

Порядок строк в таблицах волн — тематический, а не порядок выполнения.
Фактическая очерёдность с учётом зависимостей — в §11.

**Статус:** `SYN-1…SYN-6`, `LIB-1…LIB-20` и `JSON-1/2` реализованы
(см. `ARCHITECTURE.md` §15.56–15.57).

| ID | Возможность | Версия | Зависит | Модули | Объём |
|---|---|---|---|---|---|
| SYN-1 | optional chaining `?.` и `?.[]`/`?.()` | ES2020 | — | lexer/parse/ast/compiler/VM | M |
| SYN-2 | nullish coalescing `??` | ES2020 | — | lexer/parse/ast/compiler | S |
| SYN-3 | logical assignment `\|\|=`, `&&=`, `??=` | ES2021 | SYN-2 | parse/ast/compiler | S |
| SYN-4 | numeric separators `1_000_000` | ES2021 | — | lexer | S |
| SYN-5 | optional catch binding `catch {}` | ES2019 | — | parser/AST/compiler | S |
| SYN-6 | hashbang `#!...` в начале файла | ES2023 | — | lexer/CLI | S |
| LIB-1 | `globalThis` | ES2020 | — | engine/global | S |
| LIB-2 | `Array.prototype.at` | ES2022 | — | stdlib | S |
| LIB-3 | `Array.prototype.flat/flatMap` | ES2019 | — | stdlib | S |
| LIB-4 | `Array.prototype.findLast/findLastIndex` | ES2023 | — | stdlib | S |
| LIB-5 | `Array.prototype.toSorted/toReversed/toSpliced/with` | ES2023 | — | stdlib | S |
| LIB-6 | `Object.fromEntries`, `Object.hasOwn` | ES2019/2022 | — | stdlib | S |
| LIB-7 | `Object.groupBy`, `Map.groupBy` | ES2024 | — | stdlib/collections | S |
| LIB-8 | `String.prototype.trimStart/trimEnd` | ES2019 | — | stdlib | S |
| LIB-9 | `String.prototype.replaceAll` | ES2021 | — | stdlib | S |
| LIB-10 | `String.prototype.matchAll` — **готово** | ES2020 | OBJ-3 (`Symbol.matchAll`) | stdlib/regex | S |
| LIB-11 | `String.prototype.isWellFormed/toWellFormed` | ES2024 | — | stdlib | S |
| LIB-12 | `Promise.prototype.finally` | ES2018 | — | jspromise | S |
| LIB-13 | `Promise.allSettled` | ES2020 | — | jspromise | S |
| LIB-14 | `Promise.any` + `AggregateError` | ES2021 | — | jspromise/error | S |
| LIB-15 | `Promise.withResolvers`, `Promise.try` | ES2024/2025 | — | jspromise | S |
| LIB-16 | `Error.cause`, `Error.isError` | ES2022/2026 | — | builtins | S |
| LIB-17 | `Math.sumPrecise`, `Math.f16round` | ES2026/2024 | — | stdlib | S |
| LIB-18 | Set methods: `union/intersection/difference/symmetricDifference/isSubsetOf/isSupersetOf/isDisjointFrom` | ES2025 | — | jscollections | M |
| LIB-19 | Iterator helpers: sync `Iterator` и async iterator helpers — **готово** | ES2025 | iterator protocol (есть) | stdlib/VM | M |
| LIB-20 | `RegExp.escape` | ES2025 | — | jsregex/stdlib | S |
| JSON-1 | JSON superset: U+2028/U+2029 в строках | ES2019 | — | lexer/json | S |
| JSON-2 | well-formed `JSON.stringify` (lone surrogates) | ES2019 | — | jsjson | S |

Примечания:

- `?.`/`??` компилируются в существующие условные переходы; новые опкоды не
  обязательны, но для короткого замыкания нужно аккуратно сохранить порядок
  вычисления и `this` у `obj?.method()`.
- `Array.prototype.at` и `flat` должны быть generic по array-like контракту,
  как остальные Array-методы (M31).
- `Iterator` helpers требуют объекта-обёртки и прототипов, но не меняют VM;
  проверять на sync/async iterable (async — после ASY-3b).
- `AggregateError` добавляется как наследник `Error` с `errors`.

### 4. Волна 1 — RegExp-конформанс (M/L)

Затрагивает `jsregex.pas`, `jslexer.pas`, `jsstdlib.pas`; частично зависит от
`u`-режима (RE-5).

**Статус:** `RE-1…RE-10` реализованы в практическом объёме Unicode 15.1
(см. `ARCHITECTURE.md` §15.58–15.59); emoji string properties и полный
Test262-набор Unicode 17 не входят.

| ID | Возможность | Версия | Зависит | Объём |
|---|---|---|---|---|
| RE-1 | флаг `s` (dotAll) | ES2018 | — | S |
| RE-2 | named groups `(?<name>...)` + `groups` | ES2018 | — | M |
| RE-3 | lookbehind `(?<=...)`/`(?<!...)` | ES2018 | — | L |
| RE-5 | полный `u`-режим (code points, `\u{...}`, surrogate pairs) | ES2015 | — | L |
| RE-4 | Unicode property escapes `\p{...}`/`\P{...}` | ES2018 | RE-5 + Unicode-таблицы | M |
| RE-6 | флаг `d` (`hasIndices`, `indices`) | ES2022 | — | M |
| RE-7 | флаг `v` (`unicodeSets`) | ES2024 | RE-5 | L |
| RE-8 | duplicate named groups | ES2025 | RE-2 | S |
| RE-9 | inline modifiers `(?i:...)`, `(?-i:...)` | ES2026 | — | M |
| RE-10 | `Symbol.match/replace/search/split` dispatch в String-методах — **готово** | ES2015 | OBJ-3 | M |

Примечания:

- `u`-режим меняет `lastIndex`, `.`, классы, квантификаторы и escapes на
  code points. RE-5 уже реализован; R-1 должен сохранить code-point режим и
  не вернуть регрессии code-unit semantics.
- `RE-3` не блокируется: continuation matcher уже реализован в M29.
- `v`-режим дополнительно вводит set-нотацию классов (`[[...]]`, `&&`, `--`).
- `Symbol.match/...` уже объявлены, но String-методы должны сначала проверять
  метод по well-known символу, затем встроенный путь. `OBJ-3` не требует
  `Proxy` и делается на уровне 0, поэтому `RE-10` не ждёт волну 4.

### 5. Волна 2 — приостановка исполнения и async (L/XL)

Ключевой рефакторинг VM: `RunFrame` сейчас рекурсивный и не умеет сохранять
состояние между вызовами. Затрагивает `jsvm`, `jscompiler`, `jsopcode`,
`jscore`, `jspromise`, `jsengine`.

| ID | Возможность | Версия | Зависит | Объём |
|---|---|---|---|---|
| ASY-1 | генераторы `function*`, `yield`, `yield*` — **готово** | ES2015 (F1) | — | XL |
| ASY-2 | `async`/`await`, async arrows/methods — **готово** | ES2017 (F2) | ASY-1 | L |
| ASY-3a | async iteration, `for await...of`, `Symbol.asyncIterator` — **готово** | ES2018 | ASY-2 | L |
| ASY-3b | async generators `async function*`/`yield`/`yield*` — **готово** | ES2018 | ASY-3a | L |
| ASY-4 | top-level await — **готово** (`ARCHITECTURE.md` §24.9) | ES2022 | ASY-2 + MOD-1 | M |
| ASY-5 | proper tail calls (strict) — **готово** | ES2015 (F9) | — | M |
| ASY-6 | unhandled-rejection диагностика и порядок микрозадач по спеке — **готово** | ES2015+ | — | M |

Примечания:

- Генератору нужны suspension/resume: `pc`, операндный стек, окружения,
  `try/finally`, обработчики исключений, GC-трассировка приостановленного кадра.
- `yield*` — делегирование с корректной обработкой `return`/`throw` у iterator-а.
- `await` — точка приостановки на микрозадаче; `jspromise` даёт реакции.
- Отладчик должен корректно шагать внутри генератора и не ломать resume.
- `ASY-1`, `ASY-2`, `ASY-3a`, `ASY-3b`, `MOD-1`/`MOD-2`/`MOD-3` и `ASY-4`
  реализованы; этап A закрыт, далее крупные дорожки.
- `ASY-4` использует `MOD-1`; top-level await и module graph сходятся в
  completion Promise (§24.9).
- `ASY-5` реализован; PTC распознаётся для прямого `return call(...)`.

### 6. Волна 3 — модули (XL)

| ID | Возможность | Версия | Зависит | Модули | Объём |
|---|---|---|---|---|---|
| MOD-1 | `import`/`export`, module-окружение и live bindings — **готово** | ES2015 (F3) | — | lexer/parse/ast/comp/VM/engine + новый `jsmodules.pas` | XL |
| MOD-2 | линковка, циклы импорта, кэш модулей per-engine — **готово** | ES2015 | MOD-1 | jsmodules/engine | L |
| MOD-3 | host-API загрузки (`ResolveModule`/`LoadModule`) — **готово** | ES2015 | MOD-1 | jsengine | M |
| MOD-4 | dynamic `import()` и `import.meta` — **готово** | ES2020 | MOD-1 | parser/compiler/VM | M |
| MOD-5 | import attributes (`with { type: 'json' }`) и JSON-модули — **готово** | ES2025 | MOD-1 | jsmodules/jsjson | M |

Примечания:

- Top-level await — это `ASY-4`, отдельной задачи `MOD-6` нет: иначе она
  дублировала бы работу и создавала ложную зависимость.
- `MOD-1`/`MOD-2`/`MOD-3`, `MOD-4` (`import()`/`import.meta`) и `MOD-5`
  (import attributes/JSON-модули) реализованы.
- Loader API следует sandbox-подходу fs-расширения: пути задаёт хост,
  глобального реестра нет.
- Live bindings, циклы и namespace реализованы; `tests/modules_test.lpr`
  покрывает ключевые сценарии.

### 7. Волна 4 — объектная модель (L/XL)

| ID | Возможность | Версия | Зависит | Модули | Объём |
|---|---|---|---|---|---|
| OBJ-3 | полная диспетчеризация well-known символов (включая `Symbol.matchAll`, `isConcatSpreadable`, `unscopables`) — **готово** | ES2015 | — | VM/stdlib/regex | M |
| OBJ-4 | `Symbol.species` в Array/Promise/RegExp — **готово** | ES2015 | — | stdlib/promise | M |
| OBJ-5 | symbols (non-registered) как ключи `WeakMap`/`WeakSet` — **готово** | ES2023 | — | jscollections/GC | S |
| OBJ-1 | `Proxy` (ловушки/ядро + invariants) — **готово** (полная invariant-матрица) | ES2015 (F4) | — | jscore/VM/stdlib/json | XL |
| OBJ-2 | revocable `Proxy` — **готово** | ES2015 | OBJ-1 | jscore/stdlib | S |

Примечания:

- `OBJ-3`, `OBJ-4`, `OBJ-5` реализованы и не зависят от `Proxy`.
  Это разблокирует `RE-10`, `LIB-10` (`Symbol.matchAll`) и species-поведение
  задолго до волны с `Proxy`.
- `Proxy` требует единой точки диспетчеризации внутренних методов; сейчас они
  размазаны по `TJSObject`, VM и stdlib. Нужен дизайн до реализации.
- Инварианты non-configurable/non-extensible обязательны и проверяются тестами.
- `OBJ-1` — долгая независимая задача: стартует на уровне 0, но завершает
  только `OBJ-2`.

### 8. Волна 5 — бинарные данные и BigInt (L/XL)

| ID | Возможность | Версия | Зависит | Модули | Объём |
|---|---|---|---|---|---|
| BIN-1 | `ArrayBuffer`, `DataView`, typed arrays — **готово** | ES2015 (F5) | BIN-4 (для BigInt-видов) | новый `jstypedarray.pas`, jscore/VM/engine | XL |
| BIN-4 | `BigInt` как primitive, литералы `123n`, арифметика — **готово** | ES2020 (F6) | — | jscore/lexer/parse/comp/VM/stdlib/json | L |
| BIN-2 | resizable/transferable/detached `ArrayBuffer` — **готово** | ES2024 | BIN-1 | jstypedarray | L |
| BIN-5 | `Float16Array` и `Math.f16round` — **готово** | ES2025/2024 | BIN-1 | jstypedarray/stdlib | M |
| BIN-6 | `Uint8Array.fromBase64/toBase64/fromHex/toHex` — **готово** | ES2026 | BIN-1 | jstypedarray | S |
| BIN-3 | `SharedArrayBuffer`, `Atomics`, `Atomics.waitAsync` — **готово** (fixed-length) | ES2017/2024 | BIN-1 + F12 | jstypedarray/engine | L |

Примечания:

- `BIN-4` и `BIN-1` реализованы, включая `BigInt64Array`/`BigUint64Array`.
  Typed-array storage учитывается в `MemoryLimit`; detached/resizable/
  fixed-length и growable SharedArrayBuffer/Atomics реализованы в `BIN-3`/
  C1/C2.
- `BigInt` — новый `jvk` (реализовано), отдельная арифметика, запрет смешивания
  с Number, `BigInt.asIntN/asUintN`; typed-array-интеграция (`BigInt64Array`)
  остаётся в `BIN-1`.
- `MemoryLimit` должен учитывать буферы; detached buffer — отдельное состояние.
- `BIN-3` реализован: fixed-length SAB/Atomics опираются на host worker
  runtime и per-engine idle pump, без глобального планировщика.

### 9. Волна 6 — locale, время, lifetime, ресурсы (L/XL)

| ID | Возможность | Версия | Зависит | Модули | Объём |
|---|---|---|---|---|---|
| HOST-3 | `String.prototype.normalize` (NFC/NFD/NFKC/NFKD) — **готово** | ES2015 (F8) | — | `jsunidata.pas`, stdlib | M |
| HOST-4 | `WeakRef`/`FinalizationRegistry` — **готово** | ES2021 (F10) | — | jscore/VM/engine | L |
| HOST-5 | `using` (sync Explicit Resource Management) — **готово** | ES2026 | — | lexer/parse/ast/comp/VM | M |
| HOST-1 | `Intl` (Collator/NumberFormat/DateTimeFormat/PluralRules) — **готово** (C4b: en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY; Collator fallback; программные параметры/JSON/default locale) | ES2015+ (F11) | — | `jsintl.pas`, `jsintldata.pas`, jsdate/stdlib | XL |
| HOST-6 | `await using` — **готово** | ES2026 | HOST-5 + ASY-2 | lexer/parse/ast/comp/VM | M |
| HOST-2 | `Temporal` | Stage 3 | финализация спецификации | новый `jstemporal.pas` | XL |

Примечания:

- `HOST-5` (`using`) **не зависит от async** и делается на уровне 0;
  `HOST-6` (`await using`) добавляет асинхронный dispose после `ASY-2`.
- `Temporal` не зависит от `Intl`; включать только после финализации
  спецификации, до этого держать в разделе «вне ES».
- `normalize` требует таблиц Unicode; объём данных — основной риск.
- `using` требует `Symbol.dispose`/`Symbol.asyncDispose`, scope-семантики и
  корректного взаимодействия с `try/finally`, `break`/`return`/`throw`.
- `WeakRef`/`FinalizationRegistry` — post-GC колбэки на idle-границе, без
  фоновых потоков; GC уже реализован, поэтому отдельного блокера нет.

### 10. Сквозные работы (обязательны для каждого уровня)

| ID | Работа | Когда |
|---|---|---|
| CONF-1 | расширение Test262-runner на ES2018+ по мере реализации | после каждого уровня |
| CONF-2 | differential-тесты против Node для поддерживаемого подмножества | после каждого уровня |
| CONF-3 | fuzzing парсера/RegExp/JSON | после уровней 0–2 |
| CONF-4 | benchmark-регрессии (`bench/app_bench.js` + профиль) | после каждого уровня |
| CONF-5 | поведенческий конформанс: порядок coercion, stable sort, property order, JSON superset, Annex B | постоянно |
| CONF-6 | распределение памяти в `MemoryLimit` для новых видов хранения | BIN/HOST |

### 11. Порядок работ с учётом блокировок

Ниже — топологическая сортировка. Задача берётся только когда закрыты её
зависимости. Внутри одного этапа задачи можно объединять, если они меняют
один и тот же модульный контур и проверяются одним набором тестов; risky/крупные
дорожки (RegExp VM, binary storage, Intl data, host async) не смешивать.

`W3-0`, этап A, этап B, `HOST-4`, F12, `BIN-3`, `HOST-1` и `HOST-3` закрыты.
Актуальный план — этап C (без внешних блокеров) и этап D (внешние блокеры).

#### 11.0. Закрытые этапы (не переоткрывать без регрессии)

- **W3-0** — Proxy/typed-array/Set/Promise/asyncDispose долги закрыты;
  R-1 защита внедрена (итеративные простые кванторы + per-match RangeError).
- **Этап A** — `MOD-4`, `MOD-5`, `OBJ-5`, `OBJ-4`, `ASY-6`, `LIB-19`,
  `HOST-5`/`HOST-6`, `ASY-5` закрыты.
- **Этап B** — `BIN-4`, `BIN-1`, `BIN-6`/`BIN-5`/`BIN-2`, ядро `OBJ-1`/`OBJ-2`,
  `HOST-4`, F12, fixed-length `BIN-3`, `HOST-1` (позже расширен C4b), `HOST-3` закрыты.

Базовая линия: `./compile.sh`, `./tests/run_tests.sh`, `run_es5.py` 8087/8087
(15269/15269), `run_es2015.py` 6707/6707 (13237/13237).

#### 11.1. Этап C — актуальный порядок (без внешних блокеров)

| Этап | Что входит (можно объединять) | Зависит от | Блокирует | Проверка |
|---|---|---|---|---|
| C0 | R-1 RegExp: итеративный fast path расширен на простые branchless-группы (`(a)*`, `(?:ab)*`, `(abc)+`); полный explicit-stack в C0 — **NO-GO** (ARCH §24.10.1a) | нет | **закрыт** | `regexp_r1_c0`, compile, run_tests, RegExp slice, baseline-сравнение |
| R-1a | ALG-1m: explicit-stack backtracking VM + undo-log + мемоизация провалов для backref-free хвостов + continuation-снимки/интернирование + per-engine лимиты (`RegExpStackLimit`/`RegExpStepLimit`); ARCH §24.10.1b | C0 | **закрыт** (2026-12-22) | `regexp_r1_engine`, `regexp_r1_c0`, `budget_test`, 2·10^5 code units без SIGSEGV, RangeError только на NP-трудных backref-фрагментах, ES5/ES2015 Test262 |
| R-1b | ALG-2: Pike VM с тегами для backref-free/lookaround-free/non-Unicode паттернов без nullable-quant (O(m·n) время, O(m) память, без бюджета); fallback на R-1a для остального; ARCH §24.10.1b | R-1a | **закрыт** (2026-12-22) | `regexp_r1_pike`, differential fuzz vs R-1a, 10^6 без RangeError, ES5/ES2015 Test262 |
| C1 | Binary buffer conformance: fixed-length SAB slice/species, `maxByteLength`/`growable`, standalone fixed-length SAB Test262 cases; immutable ArrayBuffer отложен; без growable SAB | BIN-1/BIN-2/BIN-3 | **закрыт** (2026-12-22) | `sab_c1`, C1 Test262 на момент закрытия 6680/6680 (13183/13183), compile/run_tests |
| C2 | Growable SharedArrayBuffer: `grow()`/`maxByteLength`, growable views length tracking, Atomics/wait/waitAsync на growable SAB, growable Test262 cases | C1 | **закрыт** (2026-12-22) | `sab_c2`, C2 Test262 6707/6707 (13237/13237), compile/run_tests |
| C3a | Host async contract: JS-visible non-blocking callbacks, sandbox/MemoryLimit/ошибки/lifecycle, ProcessDeferred/workers; без browser `Worker`/importScripts | F12, FS sandbox | **закрыт** (2026-12-22) | §24.10.1c, USER_API_MANUAL §10.1 |
| C3b | Host async implementation: callback-формы `fs.*`, deferred/worker delivery, sandbox invariants | C3a | **закрыт** (2026-12-22) | `jsfs.pas`, `fs_test`, `workers_test`; true parallel I/O — host backend |
| C4a | Intl data policy: embedded base CLDR + optional per-engine JSON, en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY, CLDR 44/Unicode 15.1 (ICU 74.2), ≤ 4 MiB | HOST-1/HOST-3 | **закрыт** (2026-12-22) | ARCH §24.10.1d |
| C4b | Intl expansion: `jsintldata.pas`, шесть локалей (tr-TR/be-BY добавлены 2026-12-22), программные параметры/JSON/default locale и опции `NumberFormat`/`DateTimeFormat`/`Collator`/`PluralRules` | C4a | **закрыт** (2026-12-22) | `intl_c4b`, `intl_tr`, `intl_be`, `intl_options`, `intl_programmatic_test`, `intl_file_test`; intl402 вне курируемого среза |

Порядок и правила:
- Все этапы C (`C0`…`C4b`) закрыты; **ALG-3**, host async contract и Intl
  data policy реализованы. Следующий — Stage D (внешние блокеры).
- `C1` → `C2` закрыто; growable SAB реализован после стабилизации fixed-length buffer/typed-array инвариантов.
- `C3a` → `C3b` закрыто: callback-формы `fs.*` используют deferred-доставку и sandbox; true parallel I/O остаётся host backend.
- `C4a` → `C4b`: решение по упаковке данных зафиксировано (embedded Pascal,
  CLDR 44/Unicode 15.1 (ICU 74.2), en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY, ≤ 4 MiB).
  Решение 2026-12-22: полный CLDR в план не входит; нужные параметры задаются
  программно (`RegisterIntlLocale`), JSON и `IntlDefaultLocale`.
- `C3` можно вести параллельно с `C1`/`C2` только после C3a и при отсутствии пересечений по binary/RegExp; реально безопасный параллелизм — документация/дизайн, не код.
- `C4` независим от `C1`-`C3` по коду, но блокирован продуктовым решением по данным.

#### 11.2. Этап D — внешние блокеры / после стабилизации спеки

| Пункт | Условие старта | Почему не сейчас |
|---|---|---|
| `Temporal` (HOST-2) | Stage 4 / финальная семантика + объём данных/алгоритмов приемлем | большой объём и высокий риск churn |
| Decorators | Stage 4 / стабильный синтаксис и semantics | синтаксис/семантика менялись |
| Source phase imports | финализация спецификации module phases | зависит от module-loading semantics |
| `Array.fromAsync` / другие Stage 3 | Stage 4 или явное решение о поддержке stage-3 subset | внешний churn спецификации |
| Immutable ArrayBuffer | если не вошёл в C1 как зафиксированный subset | проверить статус/семантику перед реализацией |
| Full cross-realm Test262 / async harness / 100% ES2026 | после harness/realm архитектуры и закрытия целевых gaps | требует отдельной инфраструктуры, не одной фичи |
| Browser `Worker` global / `importScripts` | отдельный host/product контракт | текущий runtime — host-driven subset, не browser API |

#### 11.3. Критерии перехода между этапами

- Этап закрыт только при зелёных `./compile.sh`, `./tests/run_tests.sh`,
  релевантном Test262-срезе и обновлённых `ARCHITECTURE.md`,
  `USER_API_MANUAL.md`, `AGENTS.md`, `FUTURE_ES_FEATURES.md`.
- Для `C0` benchmark/go-no-go зафиксирован в ARCH §24.10.1a: branchless-группы
  итеративны, сложные ветвящиеся паттерны защищены per-match RangeError.
  Для `R-1a`/`R-1b` принят ALG-3 (ARCH §24.5, §24.10.1b): доказательная
  линейность на backref-free (Pike VM), на backrefs — explicit-stack +
  бюджет + catchable RangeError (NP-полнота).
- `C2` закрыт: growable SAB включён в runner только после зелёных growable
  Atomics/TypedArray/Test262 кейсов (6707/6707, 13237/13237).
- Для `C3b` любой async FS API обязан сохранять sandbox-root, UTF-8 границы,
  per-engine состояние и отсутствие фоновых глобальных очередей.
- Для `C4b` нельзя заявлять «полный Intl»: только явно перечисленные локали,
  данные и опции.

#### 11.4. Внешние и архитектурные блокеры

- **Proxy (`OBJ-1`)**: нужна единая диспетчеризация внутренних методов и
  защита hot-path обычных объектов; риск замедления базовых операций.
- **Typed arrays (`BIN-1`)**: новый вид хранения, detached/transferable
  состояние, MemoryLimit и интеграция с BigInt/Atomics.
- **BigInt (`BIN-4`)**: реализовано — primitive-kind, литералы, арифметика,
  сравнения, битовые операции, `asIntN/asUintN`, JSON/Number ошибки; остаётся
  только typed-array-интеграция (`BigInt64Array/BigUint64Array`) в `BIN-1`.
- **R-1 RegExp**: простые кванторы итеративны, сложные grouped-паттерны
  защищены per-match RangeError; полный explicit-stack spike для 10^6 code
  units и тяжёлых generated Test262 остаётся отдельной задачей.
- **Proper tail calls (`ASY-5`)**: реализовано; PTC только для прямого
  `return call(...)` в strict mode, без conditional/logical.
- **`HOST-2`/Stage 3**: внешний блокер — незафинализированная спецификация.
- **Данные**: `normalize` реализован на Unicode 15.0.0-таблицах; `Intl`
  реализован для en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY (C4b) плюс программные
  параметры/JSON/default locale. Полный CLDR/locale-набор в план не входит
  (решение 2026-12-22).
- **Dynamic import (`MOD-4`)**: реализовано — referrer для script/eval,
  rejected Promise на load/link-ошибках и per-module `import.meta`.
- **JSON modules (`MOD-5`)**: реализовано — type-aware cache, synthetic
  `default` export и host ParseJSON bridge.
- **Workers (`F12`)**: host runtime, event loop, structured clone/маршалинг и
  transfer реализованы; браузерный `Worker` global/`importScripts` и
  параллельный fs I/O остаются вне подмножества.

#### 11.5. Инструменты хоста (вне ES-конформанса)

- **`TJSEngineRunner` (2026-12-22, реализован):** host-обёртка с приватным
  `TJSEngine` на отдельном `TThread`; `TJSEngine` остаётся синхронным классом
  без собственных потоков. `Poll` + `OnEvent` через `TThread.Queue`;
  результаты `rrText`/`rrClone`/`rrBoth` без передачи `TJSValue` между
  потоками; `Cancel`/`Pause`/`PostDebugCommand`, модули/top-level await,
  `ProcessDeferred` в потоке обёртки; atomic-флаги отмены/паузы в ядре.
  Тест `tests/threaded_runner_test.lpr`. Детали — ARCH §15.83,
  USER_API_MANUAL §8.5.
- **Differential-фаззинг:** `scripts/fuzz_compare.py` сравнивает вывод с Node
  для поддерживаемого подмножества; регрессии — `tests/cases/differential_regressions.js`.
- **DAP/remote:** оценён как отдельный host-адаптер поверх отладочного API;
  в текущем плане не реализуется и не блокирует `TJSEngineRunner`.

Правило: уровень считается завершённым только при зелёных `./compile.sh`,
`./tests/run_tests.sh`, соответствующем Test262-срезе и обновлённых
`ARCHITECTURE.md` / `USER_API_MANUAL.md` / `AGENTS.md` / чек-листах.

### 12. Затрагиваемые модули (сводка)

- **Лексер/парсер/AST:** новые токены `?.`, `??`, `_` в числах; уже
  реализованы `function*`/`yield`, `await`, `import`/`export` и узлы
  modules. Остаются `using`, dynamic `import()`, resource management.
- **Компилятор/опкоды:** short-circuit chaining, logical assignment, suspend/
  resume, await и module linking уже реализованы; новые опкоды только после
  замера профиля для `import()`/`using`.
- **VM:** suspension/resume кадров, async/await, internal-method dispatch для
  `Proxy`, модульные окружения, `using`-cleanup на всех путях выхода.
- **jscore/GC:** `jvkBigInt`, typed-array storage, `Proxy` handler-ы,
  `WeakRef`/`FinalizationRegistry` и post-GC queue, symbols-as-weak-keys.
- **jsstdlib/jsbuiltins:** десятки новых методов и статиков, `globalThis`,
  `Iterator`, `AggregateError`, `Error.cause`.
- **jsregex:** `s`, named groups, lookbehind, `\p{}`, `u`, `d`, `v`,
  duplicate names, inline modifiers, `RegExp.escape`.
- **jspromise:** `finally`, `allSettled`, `any`, `withResolvers`, `try`,
  диагностика rejection.
- **jscollections:** Set methods, `Map.groupBy`, symbols-as-weak-keys.
- **jsjson:** JSON superset, well-formed stringify, JSON-модули.
- **jsengine:** loader модулей, top-level await (ASY-4), dynamic `import()`,
  import attributes/JSON-модули и completion Promise готовы; остаются новые
  исключения/лимиты.
- **Новые юниты:** `jsmodules.pas`, `jstypedarray.pas`, `jsbigint.pas`,
  `jsintl.pas`, `jstemporal.pas`, `jsunidata.pas`.

### 13. Критерии готовности и риски

Общие критерии для любого уровня:

- нет регрессий ES5.1 Test262 (8087/8087 файлов, 15269/15269 запусков);
- расширенный ES2018+-срез зелёный для реализованного подмножества;
- нет глобального изменяемого состояния, всё per-engine;
- новые коллекции — только `TList`-наследники, без дженериков/динмассивов;
- MemoryLimit учитывает новые виды хранения;
- документация и заголовки модулей обновлены в том же изменении.

Главные риски:

- **Приостановка VM** (генераторы/async/`await using`) — самый инвазивный этап;
  ошибки в `finally`/GC-корнях/отладчике дорого исправлять.
- **`Proxy`** — инварианты и hot-path обычных объектов; нельзя замедлить
  базовые пути.
- **`u`/`v` RegExp** — переписать matcher на code points без регрессий ES5.
- **RegExp R-1** — полная explicit-stack переработка сложных grouped-паттернов
  на 10^6 code units; защита от SIGSEGV/per-match лимиты уже внедрены.
- **Модули** — live bindings, циклы, loader-API и top-level await реализованы.
- **Полный `Intl`/`Temporal`** — `Temporal` ждёт стабилизации спецификации;
  полный CLDR вне плана (решение 2026-12-22), практическое `Intl` реализовано.
- **Typed arrays** — новый вид хранения и учёт памяти; BigInt (BIN-4) уже
  реализован.

### 14. Что остаётся вне ECMAScript

Не входит в ES-конформанс и решается отдельно: браузерный `structuredClone`,
`console`, `fetch`/сеть, `Worker` global/`importScripts`, `require`/`process`, `TextEncoder`/
`TextDecoder` как host-API, source maps, DAP/remote-отладка (отдельный
host-адаптер, не в текущем плане); запуск в отдельном потоке реализован через
`TJSEngineRunner` (§11.5). `Array.fromAsync`,
decorators и source phase imports остаются в статусе Stage 3 и берутся только
после стандартизации.
