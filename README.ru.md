> Русская версия. English version: [README.md](README.md).

# PasJS

Проект называется **PasJS**. Для совместимости имена CLI-бинарника и исходных
файлов оставлены прежними — `JScript` (`JScript.lpr`, `./JScript`); имена файлов
намеренно не меняются.

Движок JavaScript на Free Pascal: база **ECMA-262 5.1** плюс реализованное
ES6-подмножество. Используется как CLI-интерпретатор и как встраиваемый движок
в приложениях на Lazarus/FPC через публичный класс `TJSEngine`.

## Состояние

- ES5.1-срез Test262: **8087/8087 файлов, 15269/15269 запусков**.
- Сборка и `tests/run_tests.sh` зелёные.
- ES6-подмножество: `let/const`, классы (`extends/super`, поля, private
  `#names`, static blocks), стрелочные функции, spread, destructuring,
  default/rest-параметры, `Symbol`/iterators/`for...of`, template literals.
- Защита host-процесса: `StepLimit`, `TimeLimitMs`, `RequestCancel` и
  `MemoryLimit` (приблизительный лимит JS-heap).
- Пока нет `Map`/`Set`, `Promise`/`async/await`, генераторов, modules,
  typed arrays, `Proxy`/`Reflect`, `BigInt` и worker-потоков.

Подробности и актуальные ограничения — в `docs/ARCHITECTURE.md` и
`docs/USER_API_MANUAL.md`.

## Требования

- Free Pascal 3.2.2+ в режиме ObjFPC.
- Linux для текущей конфигурации сборки; движок использует RTL/FCL без LCL.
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
`PostCall`/`PostMessage` требует предварительного `Protect`.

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

ES5.1 Test262 запускается отдельно (нужен внешний checkout Test262):

```sh
python3 tests/test262/run_es5.py --jobs 8 --fail-samples 3000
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
