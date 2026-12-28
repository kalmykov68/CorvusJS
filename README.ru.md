**Последнее обновление:** 2026-12-28

> Русская версия. English version: [README.md](README.md).

Обсуждение на форуме: https://forum.lazarus.freepascal.org/index.php/topic,75382.0.html

# CorvusJS

Движок JavaScript на Free Pascal: база **ECMA-262 5.1** плюс реализованное
ES2015–ES2026-подмножество. Используется как CLI-интерпретатор и как встраиваемый движок
в приложениях на Lazarus/FPC через публичный класс `TJSEngine`.

## Состояние

- База — **ECMA-262 5.1** полностью; ES5.1-срез Test262:
  **8087/8087 файлов, 15269/15269 запусков**.
- ES2015–ES2026 — **практическое поддерживаемое подмножество**, а не заявление
  о полном конформансе каждого выпуска. Курируемый Test262-срез:
  **7306/7306 файлов, 14419/14419 запусков** (typed arrays/base64/resizable,
  инварианты Proxy, `WeakRef`/`FinalizationRegistry`, Set methods, explicit
  resource management, fixed-length и growable `SharedArrayBuffer`/`Atomics`,
  `String.prototype.normalize`, практическое `Intl` для
  `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY` + программные параметры/JSON/
  default locale и практические JS-опции; immutable buffers и полный
  CLDR/Intl исключены/вне плана и перечислены в `docs/ARCHITECTURE.md` §22.2).
- Сборка, `tests/run_tests.sh` и differential-фаззинг против Node зелёные;
  команда фаззера — в разделе **Проверка**.
- Исправления и полная верификация (2026-12-28, rep50–rep51): закрыты 9
  in-scope багов (`Function.prototype.toString` CR/CRLF — 4 runs; early
  SyntaxError для logical assignment с call-expression LHS — 5 runs) и
  `$262.IsHTMLDDA` (42 файла / 84 runs; 54 ранее failed runs). Полный
  Test262 подтвердил `86 165 passed / 17 587 failed`, 0 timeout/crash и
  0 регрессий относительно baseline rep48; отчёт —
  `bugs/rep51.txt`, артефакты — `tmp/repro/full_after_scope.*`.
- Синхронизация классификатора Test262 (2026-12-28, rep53):
  `tests/test262/run_full.py` больше не исключает `$262.IsHTMLDDA` как
  `host-required` в обычном режиме (без `--include-all`); точечный прогон
  `--feature IsHTMLDDA` — 42 файла / 84 runs, **84/84 passed**, 0 failed,
  0 excluded. Полный baseline rep51 не менялся.
- Повторный полный Test262 (2026-12-28, rep54) подтвердил те же числа:
  **86 165 passed / 17 587 failed / 103 752 run = 83.049%**, timeout 0,
  crash 0, parse-error 581, 294 fixture; артефакты —
  `tmp/repro/full_after_rep53.*`, отчёт — `bugs/rep54.txt`; дельта к rep51
  нулевая (0 отличий по статусам).
- Последние добавления (2026-12-23): post-C closeout Волн 1–3 — раздельные
  parameter/body environments, early errors `super`, name inference, named
  function expression binding, `extends null`; iterator destructuring с
  `IteratorClose`/elision, object rest с однократным вычислением ключей,
  `super` pattern target, `for (using ...)`; forward/duplicate named groups и
  `\q` string-set операции. Test262-срез: 7306/7306 файлов, 14419/14419 запусков.
- Добавления W4–W7: direct eval/static-field `super`, `DisposableStack`/
  `AsyncDisposableStack`, `Array.fromAsync`, ephemeron WeakMap/GC symbol,
  CLI module mode, binary FS, SAB grow accounting, `console`/source maps/heap
  snapshot, host profiler API, UI persistent breakpoints, Intl
  plural/collation/`currencyDisplay:"name"`, non-BMP simple case folding,
  inherited-property IC/shape epoch и direct-stack call fast path.
- Этапы 1–4 post-C perf-плана (ARCHITECTURE §24.10.6): dense fast-path
  `Array.push/pop/shift/unshift`, tombstones+MRU в property map, лёгкий
  `RegExpResult` и property/call superinstructions. OrderBook ES5 — основной
  прикладной benchmark (2026-12-23: 8 472 ticks/sec median; см.
  `docs/CROSS_ENGINE_BENCHMARKS.md`).
- Добавления (2026-12-22): `TJSEngineRunner` (потоковая host-обёртка
  с `Poll`/`OnEvent`, `rrText`/`rrClone`/`rrBoth`, cancel/pause/debug/модули);
  `scripts/fuzz_compare.py` и `tests/cases/differential_regressions.js`;
  локали Intl `tr-TR` и `be-BY`, `RegisterIntlLocale`/`IntlDefaultLocale` и
  JS-опции (`numberingSystem`, `calendar`, `hourCycle`, `timeZone`,
  `currencyDisplay`, `signDisplay`, `numeric`, `caseFirst`, `usage`);
  `String.prototype.at`, отрицательные границы `Array.prototype.slice` и
  исправления `split` для RegExp.
- ES2015–ES2026-подмножество: `let/const`, классы (`extends/super`, поля,
  private `#names`, static blocks), стрелочные функции, spread, destructuring,
  default/rest-параметры, объектные литералы с вычисляемыми ключами и
  accessor-ами, `Symbol`/well-known символы (включая `isConcatSpreadable`/
  `unscopables`, wrapper-объекты и `description`), итераторы со стандартными
  прототипами и `for...of`, генераторы (`function*`, `yield`/`yield*`,
  `next/return/throw`, generator methods и интринсики), `async`/`await`
  (async functions/arrows/methods, интеграция с Promise и порядок микрозадач),
  async iteration (`for await...of`, `Symbol.asyncIterator`, Async-from-Sync
  wrapper), async generators (`async function*`, async `yield`/`yield*`),
  ES2015-модули (`import`/`export`, live bindings, loader callbacks,
  top-level await с Promise<namespace>), template literals,
  `Map`/`Set`/`WeakMap`/`WeakSet`, `WeakRef`/`FinalizationRegistry`,
  `Promise`/`queueMicrotask` (capabilities, `all/race`, species-aware `then`,
  unhandled-rejection диагностика, async iterator helpers, `using`/`await using`,
  `SuppressedError`, proper tail calls в strict mode), `Reflect`,
  `0b/0o`, `**`, RegExp `y` и многие ES2015–ES2017 statics/методы.
- Дополнительно ES2019–ES2026 syntax: optional chaining `?.`, `??`,
  логические присваивания `||=`/`&&=`/`??=`, numeric separators,
  `catch {}`, hashbang, top-level await, inline modifiers RegExp,
  `using`/`await using`.
- `String.prototype.normalize` (NFC/NFD/NFKC/NFKD) и практическое подмножество
  `Intl` (`NumberFormat`/`DateTimeFormat`/`Collator`/`PluralRules`,
  `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`; встроенный Collator
  использует root/en fallback, JSON/программные локали могут задавать
  collation-метаданные). Параметры локали задаются программно
  (`RegisterIntlLocale`), загружаются per-engine из UTF-8 JSON
  (`TJSEngine.LoadIntlLocale`) или выбираются локалью по умолчанию
  (`IntlDefaultLocale`); поддержаны практические JS-опции (`numberingSystem`,
  `calendar`, `hourCycle`, `timeZone`, `currencyDisplay` включая `name`,
  `signDisplay`, `numeric`, `caseFirst`, `usage`), а JSON/программные локали
  могут задавать plural-правила и collation-метаданные.
- Расширенный `Intl` API (stub-совместимость, en-US-данные для новых
  форматтеров; набор локалей остаётся шесть): `Intl.Locale`,
  `Intl.RelativeTimeFormat`, `Intl.ListFormat`, `Intl.DisplayNames`,
  `Intl.Segmenter` (с итерируемым `Segments` и `containing`),
  `Intl.DurationFormat` (staging), `Intl.supportedValuesOf`,
  `Intl.__corvusStub`, `PluralRules.selectRange`, расширения `NumberFormat`
  (`notation`/`compact`/`unit`/`currencySign`/significant digits/
  `formatRange*`) и `DateTimeFormat` (`dateStyle`/`timeStyle`/
  `fractionalSecondDigits`/`weekday`/`era`/2-digit year/`formatRange*`).
  Ограничения: упрощённый `Segmenter`, `Locale.maximize/minimize` возвращают
  `self`; полный CLDR/IANA tz вне плана.
- ES2019–ES2026 library: `globalThis`, Array at/flat/flatMap/findLast/
  toSorted/toReversed/toSpliced/with, Object fromEntries/hasOwn/groupBy,
  String at/trimStart/trimEnd/replaceAll/matchAll/isWellFormed/toWellFormed,
  `Symbol.matchAll`, Iterator helpers (sync/async), `String.fromCodePoint`,
  `RegExp.escape`, `Error.cause/isError`, `AggregateError`,
  Math.f16round/sumPrecise, Promise finally/allSettled/any/withResolvers/try,
  Set methods, Map/WeakMap `getOrInsert*`, RegExp `s`/named groups/lookbehind/
  `d`, `u`/`v`, `\p{...}`, inline modifiers и Symbol dispatch.
- RegExp legacy-статики (`RegExp.input`/`lastMatch`/`leftContext`/
  `rightContext`/`lastParen`/`$1..$9` и accessor-алиасы `$&`, `` $` ``, `$'`,
  `$_`, `$+`), Annex B HTML-комментарии (Script goal) и source retention для
  `Function.prototype.toString`.
- Защита host-процесса: `StepLimit`, `TimeLimitMs`, `RequestCancel` и
  `MemoryLimit` (приблизительный лимит JS-heap), atomic cancel/pause в
  `TJSEngine`, а также `TJSEngineRunner` для отдельного потока движка.
- JSON helpers для хоста: `ParseJSON`, `StringifyJSON` (`UnicodeString`) и
  `StringifyJSONValue` (`TJSValue`) с `toJSON`, проверкой циклов и `LastError`.
- Dynamic `import()`/`import.meta`, import attributes/JSON-модули и
  host-заполняемый module metadata.
- `BigInt`: литералы, арифметика/сравнения/битовые операторы,
  `asIntN`/`asUintN`.
- `ArrayBuffer`, `DataView` и typed arrays, включая BigInt/Float16-виды,
  base64/hex-методы `Uint8Array`, resizable/transferable buffers, а также
  fixed-length и growable `SharedArrayBuffer` и `Atomics` (включая
  `Atomics.waitAsync`).
- `Proxy`/`Proxy.revocable` (полный набор ловушек и invariant-матрица Test262),
  ES2025 Set methods, Map/WeakMap `getOrInsert*`, Promise.try/withResolvers,
  `using`/`await using`, `%AsyncIteratorPrototype%[@@asyncDispose]` и
  host-driven worker runtime (`TJSWorker`/`TJSWorkerManager`, structured clone
  и transfer ArrayBuffer).
- Host API объектов: `WrapObject`/`DetachObject`/`BindProperty`/`BindMethod`/
  `BindPublished` и `HasLiveWrapperForObject` (безопасный O(N)-запрос живого wrapper-а).
- Host tooling: per-engine `console` (`log/info/warn/error/debug` через `print`),
  реестр Source Map v3 (обычные/indexed `sections`, `names`, `sourcesContent`,
  mapped-координаты кадров/ошибок, `MapStackString`), `HeapSnapshotJSON`,
  runtime profiler API (`StartProfiler`/sampling callback/
  `ProfilerSnapshotJSON`), бинарные `fs.readFileBinary`/`writeFileBinary`/
  `appendFileBinary` и CLI module mode (`--module`/`-m` или `.mjs`; относительные,
  абсолютные, `file://` и bare `node_modules` specifier-ы, TLA).
- Не реализовано / вне плана: браузерный `Worker` global/`importScripts`,
  immutable `ArrayBuffer`, полный CLDR/Intl (вне плана: шесть встроенных
  локалей + программные параметры/JSON/default locale), Stage 3 (`Temporal`,
  decorators, source phase imports), полный cross-realm/
  async harness Test262 и полный конформанс ES2026. Symbol-значения собираются
  GC с сохранением identity через символьные ключи property map;
  WeakMap/WeakSet используют ephemeron-fixpoint, `Symbol.for` остаётся
  GC-корнем; очень тяжёлые backreference-паттерны RegExp могут дать
  перехватываемый `RangeError` по бюджету шагов.
  Unicode RegExp реализован в практическом объёме UCD 15.1 (без emoji string
  properties); R-1a — итеративный explicit-stack-матчер с undo-log и
  мемоизацией, поэтому длинные subject и типовые backref-free ветвления
  (`(a)*`, `(?:ab)*`, `(abc)+`, `(a|aa)*`, `b*b+`) не переполняют нативный
  стек и завершаются без ложного `RangeError`; tagged Pike VM (R-1b) линейно
  обрабатывает backref-free/lookaround-free/non-Unicode паттерны, а NP-трудные
  backref-фрагменты по-прежнему защищены перехватываемым `RangeError`
  (см. `docs/ARCHITECTURE.md` §24.5/§24.10.1b). Accepted debt post-C:
  emoji string properties/lazy lookbehind/generated property tests, true
  parallel FS backend, Windows symlink runtime untested, DAP/remote, UI run
  history/open tabs, source maps external `url` sections/Error.stack synthesis,
  Intl practical plural/CLDR limits, GC generations/incremental и shape
  transitions. Backlog — `docs/FUTURE_ES_FEATURES.md`.

Подробности и актуальные ограничения — в `docs/ARCHITECTURE.md` и
`docs/USER_API_MANUAL.md`.

## Пример UI

В `ui/` находится Lazarus/LCL-пример редактора и отладчика:

```sh
lazbuild --build-mode=Linux ui/CorvusJSui.lpi
./ui/CorvusJSui
```

Нужен Lazarus с LCL и SynEdit. Окно содержит редактор JavaScript, вкладки
Output/Call Stack/Locals/Watch и кнопки/меню Run, Debug, Continue,
Step Into/Over/Out, Stop и переключения breakpoint-а. `F5` — запуск,
`F9` — отладка, `F8`/`F7`/`Shift+F8` — шаги, `Ctrl+F8` — breakpoint
в текущей строке. Watch виден только на паузе отладчика. Подробная
инструкция: [`ui/README.md`](ui/README.md). Host-обёртка `TJSEngineRunner`
для запуска движка в отдельном потоке описана в
[`docs/USER_API_MANUAL.md`](docs/USER_API_MANUAL.md) §8.5.

## Требования

- Free Pascal 3.2.2+ в режиме ObjFPC.
- Linux x86_64 — основная конфигурация сборки; движок использует RTL/FCL без
  LCL.
- Windows x86_64 поддерживается кросс-компиляцией: CLI и UI-пример успешно
  собираются (см. **Сборка**).
- Внешние библиотеки не требуются.

## Сборка

```sh
./compile.sh
```

Результат — исполняемый файл `./JScript`.

Кросс-сборка под Windows x86_64 (проверена):

```sh
./compile_windows.sh
```

Результат — `JScript_win64.exe` (PE32+ console executable). Эквивалент через
Lazarus build mode:

```sh
lazbuild --build-mode=Windows_x64 JScript.lpi
```

UI-пример также имеет Windows build mode:

```sh
lazbuild --build-mode=Win32 ui/CorvusJSui.lpi
```

Результат: `ui/CorvusJSui.exe` (PE32+ GUI executable).

## CLI

```sh
./JScript script.js
./JScript -e 'print(1 + 2)'
./JScript --debug script.js
./JScript --module script.mjs   # или -m; расширение .mjs включает module mode
./JScript
```

Без аргументов запускается REPL. Таймеры/deferred-очередь в CLI и REPL
автоматически не прокручиваются — это обязанность встраивающего приложения.

Module mode использует локальный file-loader CLI: относительные/абсолютные
specifier-ы, `file://` URL и bare-пакеты (`node_modules`, `package.json`
`main`/`module`/`index.js`, scoped-пакеты и subpath) разрешаются от
referrer-а, поддерживаются JSON-модули/import attributes, а deferred/microtask
очередь прокручивается до settle completion Promise (top-level await).
Rejection модуля печатается в stderr и даёт ненулевой код выхода.

## Встраивание

```pascal
uses
  SysUtils, jscore, jsengine;

var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    E.SetGlobal('hostValue', E.NewNumber(10));
    E.Evaluate(
      'function twice(x) { return x * 2; }' + #10 +
      'twice(hostValue);', 'example.js');
  finally
    E.Free;
  end;
end;
```

Один экземпляр `TJSEngine` используется одним потоком. Разные экземпляры
полностью изолированы и могут работать параллельно. Кросс-поточная постановка
`PostCall`/`PostMessage` требует предварительного `Protect`. `TJSWorker`
запускает отдельный engine в своём потоке; `TJSWorker.Poll`/
`TJSWorkerManager.Poll` вызываются из host event loop. Память
`SharedArrayBuffer` общая для worker-engine-ов, доступ сериализуется
`Atomics`; глобального планировщика нет.

Для недоверенных скриптов задайте лимиты до `Evaluate`:

```pascal
E.StepLimit := 5_000_000;
E.TimeLimitMs := 500;
E.MemoryLimit := 64 * 1024 * 1024; // 0 = без лимита
try
  E.Evaluate(Source, 'user.js');
except
  on EJSBudgetExceeded do ;
  on EJSMemoryLimitExceeded do ;
end;
```

## Проверка

```sh
./tests/run_tests.sh
```

Test262 запускается отдельно (нужен внешний checkout Test262):

```sh
python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000
python3 tests/test262/run_es2015.py --jobs 8 --fail-samples 3000
```

`run_es2015.py` проверяет курируемое ES2015–ES2026 supported-подмножество, пишет
`tests/test262/report-es2015.json` и явно исключает неподдерживаемые
возможности, не считая их ошибками.

Полный Test262 с явным `$262`-harness (только как milestone, не после каждой
правки; `--timeout 300` нужен для медленных Date/Unicode-тестов):

```sh
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 \
  --jobs 16 --timeout 300 --include-all \
  --out tmp/repro/full_after_rep53.json \
  --results-out tmp/repro/full_after_rep53.jsonl \
  --excluded-out tmp/repro/full_after_rep53.excluded.csv \
  --failures-out tmp/repro/full_after_rep53.failures.csv \
  --log-out tmp/repro/full_after_rep53.log
```

Актуальный baseline rep54 (2026-12-28, подтверждает rep51): **86 165 passed /
17 587 failed / 103 752 run = 83.049%**, timeout 0, crash 0, parse-error 581,
исключено 294 fixture. Это полный корпус с `--include-all` (включая
out-of-scope), а не 100% ES2026; `$262.createRealm` остаётся `manual_review`.
Артефакты — `tmp/repro/full_after_rep53.*`, отчёт — `bugs/rep54.txt`.

Точечная проверка `$262.IsHTMLDDA` в обычном режиме (без `--include-all`):

```sh
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 \
  --feature IsHTMLDDA --jobs 8 --timeout 60
```

Ожидается 42 файла / 84 runs (sloppy + strict), **84/84 passed**, 0 excluded,
0 failed. Это feature-срез, не полный Test262.

RegExp inline modifiers (`(?ims-ims:...)`, включая ранние ошибки, изоляцию
от флагов конструктора и `i`-зависимые `\b`/`\B`/`\w`/`\W`) проверены на
отдельном срезе Test262 (230 файлов, 460 запусков, **460/460 passed**;
Test262 commit `e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2):

```sh
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 \
  --feature regexp-modifiers --jobs 8 --timeout 10
```

Это feature-срез, а не полный Test262.

Module-goal-тесты (`flags: [module]`) проверены на срезе:
100 файлов smoke — 79/79 запусков passed, 0 failed (21 excluded: 8
`host-required`, 13 `feature-not-implemented`); полный `--flag module` —
843 matched files, 712/712 запусков passed, 0 failed, 131 excluded
(11 `host-required`, 120 `feature-not-implemented`: `import-defer`,
`import-text`/`import-bytes`, `ShadowRealm`, `source-phase-imports`,
`nonextensible-applies-to-private`). Реализованы `dynamic-import`,
`import.meta`, `import-attributes`, `json-modules`, `top-level-await`,
`arbitrary-module-namespace-names`, `export-star-as-namespace-from-module`.
Это goal-срез, а не полный Test262.

Differential-фаззинг против Node (пропускается при отсутствии `node`):

```sh
python3 scripts/fuzz_compare.py --cases 200
```

## Бенчмарки

Кросс-движковый ES5.1-набор:

```sh
python3 bench/run_compare.py --runs 5
```

Runner автоматически ищет `./JScript`, `qjs`/`quickjs`, `duk`/`duktape`,
`mujs`, `besen`, `jerry`/`jerryscript` и `node`. На Ubuntu/Mint стабильные
версии можно поставить так:

```sh
sudo apt-get install -y duktape quickjs mujs
```

BESEN (LGPL) собирается из GitHub-зеркала в `tmp/engines/besen`:

```sh
mkdir -p tmp/engines
git clone --depth 1 https://github.com/BeRo1985/besen.git tmp/engines/besen
mkdir -p tmp/engines/besen/build
fpc tmp/engines/besen/src/BESENShell.lpr -Mdelphi -O2 \
  -Fi./tmp/engines/besen/src -Fu./tmp/engines/besen/src \
  -FU./tmp/engines/besen/build -FE./tmp/engines/besen/build \
  -o./tmp/engines/besen/build/BESENShell
```

Runner подхватит `tmp/engines/besen/build/BESENShell`. Можно указать
движки явно:

```sh
python3 bench/run_compare.py --runs 5 --engine ./JScript --engine qjs
```

Node.js — это V8 с JIT; он полезен как верхняя граница, но не является
честным сравнением с интерпретаторами. Benchmark измеряет `ops/sec` на
интервалах ~250 мс, чтобы не получать нули на быстрых JIT-движках.
Есть также application-level сценарий с формулами, циклами и вызовами
функций:

```sh
python3 bench/run_compare.py --benchmark bench/app_bench.js --runs 3
```

Для наиболее информативного прикладного сравнения используйте ES5
order-book stress benchmark (стакан заявок, событийная шина, аналитика,
JSON-снимки, проверка инвариантов):

```sh
python3 bench/run_compare.py --benchmark bench/orderbook_bench_es5.js --runs 3
```

Актуальный срез и методика — в `docs/CROSS_ENGINE_BENCHMARKS.md`; подробности
runner-а — в `bench/run_compare.py --help`. Для практической оценки важнее
OrderBook ES5 / application-level сценарий и отставание от BESEN, чем точные
абсолютные значения микробенчмарков.

## Release

```sh
./scripts/package_release.sh
```

Скрипт собирает движок, прогоняет `tests/run_tests.sh`, создаёт архив в
`dist/` с бинарником, исходниками, документацией, тестами, benchmark-набором
и скриптами сборки/релиза.
Версия по умолчанию — дата сборки `YYYY.MM.DD`; можно переопределить:

```sh
VERSION=2026.12.13 ./scripts/package_release.sh
SKIP_TESTS=1 ./scripts/package_release.sh
```

## Документация

- `docs/USER_API_MANUAL.md` — публичный API и интеграция.
- `docs/ARCHITECTURE.md` — архитектура, решения, текущее состояние и план.
- `docs/CROSS_ENGINE_BENCHMARKS.md` — сравнение с Duktape/QuickJS/MuJS/BESEN/Node.
- `docs/PERFORMANCE_PROFILING.md` — журнал профилирования и найденные hotspots.
- `docs/FUTURE_ES_FEATURES.md` — план/backlog за пределами реализованного подмножества.

## Лицензия

MIT. См. `LICENSE`.
