**Последнее обновление:** 2027-01-01

> Русская версия. English version: [README.md](README.md).

Обсуждение на форуме: https://forum.lazarus.freepascal.org/index.php/topic,75382.0.html

# CorvusJS

Движок JavaScript на Free Pascal: база **ECMA-262 5.1** плюс реализованное
ES2015–ES2026-подмножество. Используется как CLI-интерпретатор и как встраиваемый движок
в приложениях на Lazarus/FPC через публичный класс `TJSEngine`.

## Состояние

- База — **ECMA-262 5.1** полностью; ES5.1-срез Test262:
  **8087/8087 файлов, 15269/15269 запусков**.
- ES2015–ES2026 — **практическое поддерживаемое подмножество**: `let/const`,
  классы (`extends/super`, поля, private `#names`, static blocks), стрелочные
  функции, spread/destructuring, default/rest/pattern-параметры, template
  literals, `Symbol`/well-known символы, iterator/`for...of`, генераторы,
  `async`/`await`, `for await...of`, async generators и async iterator helpers,
  ES2015-модули (`import`/`export`, dynamic `import()`, `import.meta`, import
  attributes/JSON, top-level await), `Map`/`Set`/`WeakMap`/`WeakSet`,
  `Promise`/`queueMicrotask`, `Reflect`, `Proxy`, `BigInt`, `ArrayBuffer`/
  `DataView`/typed arrays (BigInt/Float16, base64/hex, resizable/transferable),
  `SharedArrayBuffer`/`Atomics` (fixed-length и growable), `WeakRef`/
  `FinalizationRegistry`, `using`/`await using`, `DisposableStack`/
  `AsyncDisposableStack`, `String.prototype.normalize`, практическое `Intl`
  (шесть локалей + программные параметры/JSON/default locale) и расширенный
  stub-совместимый `Intl` API, RegExp (`s`, named groups, lookbehind, `d`,
  `u`/`v`, `\p{...}`, inline modifiers, Symbol dispatch, legacy-статики),
  ES2015–ES2026 syntax/library-дополнения, proper tail calls,
  `TJSEngineRunner`, host-driven worker runtime (`TJSWorker`/
  `TJSWorkerManager`), CLI module mode, binary FS, host tooling (`console`,
  source maps, heap snapshot, profiler). Host-wrapper-ы кэшируются движком
  (слабый per-engine кэш), ленивое разрешение свойств — `OnResolveUnknownProperty`,
  индексированные Pascal-свойства (`Page[12]`, getter/setter, составные
  операции) — `BindIndexedProperty`.
- Курируемый Test262-срез ES2015–ES2026: **7321/7321 файлов, 14448/14448
  запусков** (текущий checkout Test262, 2026-12-31). Полный Test262 с явной
  `$262`-обвязкой (`--include-all`, FPC 3.2.2): актуальный прогон после
  `TJSRealm` и исправлений 2026-12-31/2027-01-01 (артефакты
  `tmp/repro/full_after_fixes.*`): **87 236 passed / 16 734 failed / 103 970
  run (83.90%)**, timeout 0, crash 0, parse-error 553, 295 fixture, ES5-бакет
  **100.0% (15246/15246)**, регрессий нет. Предыдущий baseline после `TJSRealm`
  (`tmp/repro/full_after_realm.*`, 2026-12-31): 87 213 passed / 16 757 failed /
  103 970 run (83.88%). Это измерение всего набора тестов, включая out-of-scope,
  а не заявление о 100% ES2026; `$262.createRealm` реализован через `TJSRealm`
  (2026-12-31, см. `docs/ARCHITECTURE.md` §25); исторический baseline до
  `TJSRealm` — rep54 (86 165 / 17 587 / 103 752 = 83.049%). Точечные
  исправления 2026-12-31 (legacy caller/arguments, UCD-генератор, private
  extensibility, TypedArray slice) отражены в `docs/ARCHITECTURE.md` §24.10.10;
  исправления утечек, блокировок и семантики 2027-01-01 (очистка
  regexp-парсера/токенов при ошибках, ограниченный кеш дескрипторов Proxy,
  снимок ключей `Set.prototype.difference`, отклонение `Promise.any([])`,
  сохранение исходной ошибки в `Map.groupBy`, unlocked-проверки DataView) — в
  §24.10.11. Исправления Intl.NumberFormat, JSON.stringify replacer и значений
  ошибок модулей 2027-01-01 — в §24.10.12.
- Не реализовано / вне плана: браузерный `Worker` global/`importScripts`,
  immutable `ArrayBuffer`, полный CLDR/Intl (вне плана: шесть встроенных
  локалей + программные параметры/JSON/default locale), Stage D (`Temporal`,
  decorators, source phase imports), полный конформанс ES2026. Multi-realm
  `TJSRealm` и `$262.createRealm` реализованы (2026-12-31), включая
  вложенные realm и realm-корректные eval/Function/модули/ошибки. Unicode RegExp — практический объём UCD 17.0 без
  emoji string properties; в `Intl` stub-ограничения (`Segmenter` упрощён,
  `Locale.maximize/minimize` → `self`). RegExp использует tagged Pike VM для
  backref-free/lookaround-free/non-Unicode паттернов и explicit-stack
  backtracking VM с undo-log/мемоизацией и per-match лимитами; на NP-трудных
  backref-фрагментах возможен перехватываемый `RangeError`. Accepted debt:
  emoji string properties/lazy lookbehind/generated property tests, true parallel
  FS backend, Windows symlink runtime untested, DAP/remote, UI run history/open
  tabs, source maps external `url` sections/Error.stack synthesis, Intl
  practical plural/CLDR limits, GC generations/incremental и shape transitions.
- Сборка, `tests/run_tests.sh` и differential-фаззинг против Node зелёные;
  команда фаззера — в разделе **Проверка**.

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

### Ленивые host-объекты и индексированные свойства

Внешние Pascal-объекты можно создавать по требованию: `OnResolveUnknownIdentifier`
возвращает wrapper корневого объекта, `OnResolveUnknownProperty` — wrapper
отсутствующего свойства-объекта, а `BindIndexedProperty` привязывает
индексированные Pascal-свойства (`property Page[AIndex: ...]`):

```pascal
// wrapper для Content создаётся в OnResolveUnknownProperty с привязанным Page
E.BindIndexedProperty(ContentWrapper, Content, 'Page',
  @Bridge.GetPage, @Bridge.SetPage);
```

```js
MyDocument.Content.Page[12].Text = 'This is text';
let text = MyDocument.Content.Page[12].Text;
MyDocument.Content.Page[12] = otherPage;
```

`Content.Page` без индекса — `TypeError`; индексы сохраняют исходный тип
(`number`, `string`, `boolean`, объект и т.д.); работают составные операции и
`++/--`. Все wrapper-ы кэшируются движком (слабый per-engine кэш), для
освобождения Pascal-объекта используйте `DetachHostObject(Obj)`. Подробности и
примеры — `docs/USER_API_MANUAL.md` §6, §13.7.

Связка `OnResolveUnknownIdentifier` + `OnResolveUnknownProperty` +
`BindIndexedProperty` + кэш wrapper-ов предназначена для **ленивых объектных
графов/DOM**. С её помощью можно реализовать поддержку **DOM в пользовательских
скриптах**: wrapper-ы узлов создаются не заранее, а по мере обращения к цепочке
`document.body.children[0]`:

```js
var root = document.getElementById('root');
var p = document.createElement('p');
p.textContent = 'Hello, DOM!';
root.appendChild(p);
print(root.children[0] === p);        // true — кэш wrapper-ов движка
print(document.body.children[0].children[0].textContent); // Hello, DOM!
```

`document` разрешается через `OnResolveUnknownIdentifier`, `body`/`parentNode` —
через `OnResolveUnknownProperty`, а `children[0]` — через `BindIndexedProperty`
с созданием wrapper-а дочернего узла в getter-е. Полный пример Pascal-моста и
сценария — `docs/USER_API_MANUAL.md` §8.3.14.

## Проверка

```sh
./tests/run_tests.sh
```

Дополнительный регрессионный пакет внешнего аудита — `exttest/run_exttests.sh`
(ранние ошибки парсера/модулей, `+In`, async arrows, lookahead `using`/`get`/`set`,
предел вложенности, утечки парсера/компилятора через heaptrc). Он также
запускается из `tests/run_tests.sh`.

Test262 запускается отдельно (нужен внешний checkout Test262):

```sh
python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000
python3 tests/test262/run_es2015.py --jobs 8 --fail-samples 3000
```

`run_es2015.py` проверяет курируемое ES2015–ES2026 supported-подмножество, пишет
`tests/test262/report-es2015.json` и явно исключает неподдерживаемые
возможности, не считая их ошибками.

Полный Test262 с явной `$262`-обвязкой (только как milestone, не после каждой
правки; `--timeout 300` нужен для медленных Date/Unicode-тестов):

```sh
python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 \
  --jobs 16 --timeout 300 --include-all \
  --out tmp/repro/full_after_fixes.json \
  --results-out tmp/repro/full_after_fixes.jsonl \
  --excluded-out tmp/repro/full_after_fixes.excluded.csv \
  --failures-out tmp/repro/full_after_fixes.failures.csv \
  --log-out tmp/repro/full_after_fixes.log
```

Актуальный baseline после `TJSRealm` и исправлений 2026-12-31/2027-01-01
(2027-01-01, `--include-all --jobs 8 --timeout 300`): **87 236 passed /
16 734 failed / 103 970 run = 83.90%**, timeout 0, crash 0, parse-error 553,
исключено 295 fixture; ES5-бакет **100.0% (15246/15246)**. Это полный набор
тестов с `--include-all` (включая out-of-scope), а не 100% ES2026;
`$262.createRealm` реализован через `TJSRealm` (2026-12-31, §25
ARCHITECTURE). Артефакты — `tmp/repro/full_after_fixes.*`. Предыдущий baseline
после `TJSRealm` (`tmp/repro/full_after_realm.*`, 2026-12-31): 87 213 / 16 757 /
103 970 (83.88%). Исторический baseline до `TJSRealm` — rep54 (86 165 /
17 587 / 103 752 = 83.049%, `bugs/rep54.txt`).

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

## Лицензия

MIT. См. `LICENSE`.
