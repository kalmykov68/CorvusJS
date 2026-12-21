> Русская версия. English version: [README.md](README.md).

Обсуждение на форуме: https://forum.lazarus.freepascal.org/index.php/topic,75382.0.html

# CorvusJS

Движок JavaScript на Free Pascal: база **ECMA-262 5.1** плюс реализованное
ES2015–ES2026-подмножество. Используется как CLI-интерпретатор и как встраиваемый движок
в приложениях на Lazarus/FPC через публичный класс `TJSEngine`.

## Состояние

- ES5.1-срез Test262: **8087/8087 файлов, 15269/15269 запусков**.
- Курируемый ES2015–ES2026 supported-subset Test262: **6604/6604 файлов,
  13031/13031 запусков** (включая typed arrays/base64/resizable, Proxy,
  `WeakRef`/`FinalizationRegistry`, Set methods, explicit resource management;
  fixed-length `SharedArrayBuffer`/`Atomics`, `String.prototype.normalize`,
  практическое `Intl` (en-US/root); неподдерживаемые полный CLDR/Intl,
  growable SAB/immutable buffers исключены и перечислены в
  `docs/ARCHITECTURE.md` §22.2).
- Сборка и `tests/run_tests.sh` зелёные.
- ES2015–ES2026-подмножество: `let/const`, классы (`extends/super`, поля,
  private `#names`, static blocks), стрелочные функции, spread, destructuring,
  default/rest-параметры, объектные литералы с вычисляемыми ключами и
  accessor-ами, `Symbol`/well-known символы (включая `isConcatSpreadable`/
  `unscopables`, wrapper-объекты и `description`), итераторы со стандартными прототипами и `for...of`,
  генераторы (`function*`, `yield`/`yield*`, `next/return/throw`, generator
  methods и интринсики), `async`/`await` (async functions/arrows/methods,
  интеграция с Promise и порядок микрозадач), async iteration
  (`for await...of`, `Symbol.asyncIterator`, Async-from-Sync wrapper),
  async generators (`async function*`, async `yield`/`yield*`), ES2015-модули
  (`import`/`export`, live bindings, loader callbacks, top-level await с
  Promise<namespace>), template literals, `Map`/`Set`/`WeakMap`/`WeakSet`,
  `WeakRef`/`FinalizationRegistry`, `Promise`/
  `queueMicrotask` (capabilities, `all/race`, species-aware `then`,
  unhandled-rejection диагностика, async iterator helpers, `using`/`await using`,
  `SuppressedError`, proper tail calls в strict mode), `Reflect`,
  `0b/0o`, `**`, RegExp `y` и многие ES2015–ES2017 statics/методы.
- Дополнительно ES2019–ES2021 syntax: optional chaining `?.`, `??`,
  логические присваивания `||=`/`&&=`/`??=`, numeric separators,
  `catch {}` и hashbang.
- `String.prototype.normalize` (NFC/NFD/NFKC/NFKD) и практическое подмножество
  `Intl` (`NumberFormat`/`DateTimeFormat`/`Collator`/`PluralRules`, en-US/root).
- ES2019–ES2026 library: `globalThis`, Array at/flat/flatMap/findLast/
  toSorted/toReversed/toSpliced/with, Object fromEntries/hasOwn/groupBy,
  String trimStart/trimEnd/replaceAll/matchAll/isWellFormed/toWellFormed,
  `Symbol.matchAll`, Iterator helpers (sync/async), `String.fromCodePoint`, `RegExp.escape`,
  `Error.cause/isError`, `AggregateError`, Math.f16round/sumPrecise, Promise
  finally/allSettled/any/withResolvers/try, Set methods, RegExp
  `s`/named groups/lookbehind/`d`, `u`/`v`, `\p{...}`, inline modifiers
  и Symbol dispatch.
- Защита host-процесса: `StepLimit`, `TimeLimitMs`, `RequestCancel` и
  `MemoryLimit` (приблизительный лимит JS-heap).
- JSON helpers для хоста: `ParseJSON`, `StringifyJSON` (`UnicodeString`) и
  `StringifyJSONValue` (`TJSValue`) с `toJSON`, проверкой циклов и `LastError`.
- Dynamic `import()`/`import.meta`, import attributes/JSON-модули и
  host-заполняемый module metadata.
- `BigInt`: литералы, арифметика/сравнения/битовые операторы,
  `asIntN`/`asUintN`.
- `ArrayBuffer`, `DataView` и typed arrays, включая BigInt/Float16-виды,
  base64/hex-методы `Uint8Array`, resizable/transferable buffers, а также
  fixed-length `SharedArrayBuffer` и `Atomics` (включая `Atomics.waitAsync`).
- `Proxy`/`Proxy.revocable`, ES2025 Set methods, Map/WeakMap `getOrInsert*`, Promise.try/withResolvers,
  `using`/`await using`, `%AsyncIteratorPrototype%[@@asyncDispose]` и
  host-driven worker runtime (`TJSWorker`/`TJSWorkerManager`, structured clone
  и transfer ArrayBuffer).
- Host API объектов: `WrapObject`/`DetachObject`/`BindProperty`/`BindMethod`/
  `BindPublished` и `HasLiveWrapperForObject` (безопасный O(N)-запрос живого wrapper-а).
- Пока нет браузерного `Worker` global/`importScripts`, growable
  `SharedArrayBuffer`, полного CLDR/Intl и immutable ArrayBuffer. Unicode RegExp
  реализован в практическом объёме (UCD 15.1, без emoji string properties).
  R-1: простые кванторы на длинных subject обрабатываются итеративно;
  сложные grouped-паттерны защищены catchable `RangeError` вместо
  stack overflow. Полная explicit-stack переработка — отдельный spike,
  см. `docs/ARCHITECTURE.md` §24.5. Backlog — `docs/FUTURE_ES_FEATURES.md`.

Подробности и актуальные ограничения — в `docs/ARCHITECTURE.md` и
`docs/USER_API_MANUAL.md`.

## Требования

- Free Pascal 3.2.2+ в режиме ObjFPC.
- Linux для текущей конфигурации сборки; движок использует RTL/FCL без LCL. Хотя должно компилироваться и для других ОС.
- Внешние библиотеки не требуются.

## Сборка

```sh
./compile.sh
```

Результат — исполняемый файл `./JScript`.

## CLI

```sh
./JScript script.js
./JScript -e 'print(1 + 2)'
./JScript --debug script.js
./JScript
```

Без аргументов запускается REPL. Таймеры/deferred-очередь в CLI и REPL
автоматически не прокручиваются — это обязанность встраивающего приложения.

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

Актуальный срез и методика — в `docs/CROSS_ENGINE_BENCHMARKS.md`; подробности
runner-а — в `bench/run_compare.py --help`. Для практической оценки важнее
application-level сценарий и отставание от BESEN, чем точные абсолютные
значения микробенчмарков.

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
- `docs/BINDING_LOOKUP_PERFORMANCE.md` — исследование производительности
  bindings и актуальные ограничения lookup/env.
- `docs/CROSS_ENGINE_BENCHMARKS.md` — сравнение с Duktape/QuickJS/MuJS/BESEN/Node.
- `docs/PERFORMANCE_PROFILING.md` — журнал профилирования и найденные hotspots.

## Лицензия

MIT. См. `LICENSE`.
