# CorvusJS — руководство по API для пользовательских программ

Документ описывает **публичный API** движка. Внутренние юниты `jscore`,
`jsvm`, `jshost` и другие не являются стабильным контрактом. Исключение —
типы, которые явно входят в сигнатуры API: `TJSValue`/`TJSObject`/`TJSArray`,
`TJSValueList`, `EJSThrow`, а также типы из `jsengine`.

### Поддерживаемый JavaScript

База — **ECMA-262 5.1**. Дополнительно реализовано подмножество ES2015–ES2026:

- `let`/`const`, блочные окружения и TDZ;
- классы: `extends/super`, methods/static/get/set, computed names, поля,
  private `#names` с brand-checking, static blocks;
- стрелочные функции;
- object/array spread, call/construct spread;
- shorthand/method/computed object literals;
- default/rest/pattern-параметры и destructuring declarations/assignments;
- ES5 primitive wrappers (`new String/Number/Boolean`, `Object(primitive)`),
  корректный non-strict boxing `this`, ES5-теги `Object.prototype.toString`,
  ToUint32 length/apply/split, точные `toFixed/toPrecision`, sort/Date
  validation;
- `Symbol`/iterator protocol, `for...of`, генераторы (`function*`,
  `yield`/`yield*`, `next/return/throw`, generator methods, `%GeneratorPrototype%`,
  `%GeneratorFunction%`), `async`/`await` (async functions/arrows/methods,
  `%AsyncFunction%`, Promise/microtask integration, `for await...of`,
  `Symbol.asyncIterator`, Async-from-Sync iterator), async generators
  (`async function*`, async `yield`/`yield*`), template literals
  (включая tagged templates и
  `strings.raw`), well-known символы (`toPrimitive`, `toStringTag`,
  `hasInstance`, `match/replace/search/split`, `species`, ...);
- `Symbol.species`-маршрутизация Array/Promise/RegExp (Array-subclass,
  custom/null/invalid species, species-aware `then`);
- `Map`/`Set`/`WeakMap`/`WeakSet` (weak-ключи чистятся GC; конструктор
  вызывает `set`/`add` и закрывает итератор при их ошибке; `WeakMap/WeakSet
  get/has/delete` для не-объектов дают `undefined`/`false`, а `set/add`
  требуют объект или незарегистрированный symbol; `Symbol.for` нельзя
  weak-ключом);
- `Promise`/`queueMicrotask` (then/catch, `resolve/reject/all/race`,
  thenable-ассимиляция; `all/race` закрывают итератор при ошибке
  `constructor.resolve`/`then`);
- proper tail calls в strict mode для прямого `return call(...)`;
- `using`/`await using` с `Symbol.dispose`/`Symbol.asyncDispose`, reverse-order
  disposal, `SuppressedError`, `for (using ...)`/`for (using ... of ...)`,
  запретом destructuring в `using`, а также `DisposableStack`/
  `AsyncDisposableStack`;
- `AsyncIterator` и async iterator helpers (`map/filter/take/drop/flatMap`,
  `toArray/forEach/some/every/find/reduce`, `AsyncIterator.from`);
- unhandled-rejection диагностика: `OnUnhandledRejection` и
  `UnhandledRejectionCount`, отчёт после drain микрозадач; reason валиден
  только во время callback-а (`Protect` для хранения);
- `Object.setPrototypeOf`/`Reflect.setPrototypeOf` отклоняют циклическую
  prototype-цепочку (`TypeError`);
- `Reflect` (`get/set/has/ownKeys/defineProperty/apply/construct` и др.);
- ES2015–ES2017 statics и методы: `Number.isFinite/isNaN/isInteger/
  isSafeInteger/parseInt/parseFloat`, `Math.trunc/sign/cbrt/...`, `Array.from/
  of/find/findIndex/fill/copyWithin/entries/keys/values/includes`,
  `Object.is/assign/setPrototypeOf/getOwnPropertySymbols/values/entries/
  getOwnPropertyDescriptors`, `String.includes/startsWith/endsWith/repeat/
  codePointAt/padStart/padEnd`, `String.raw`;
- ES2019–ES2021 синтаксис: optional catch binding `catch {}`, numeric
  separators (`1_000`), `??`, логические присваивания `||=`/`&&=`/`??=`,
  hashbang `#!` в первой строке, optional chaining `?.`/`?.[]`/`?.()`;
- ES2019–ES2026 library: `globalThis`, `Array.fromAsync`, `Array.at/findLast/findLastIndex/
  flat/flatMap/toSorted/toReversed/toSpliced/with`, `Object.fromEntries/
  hasOwn/groupBy`, `Map.groupBy`, `String.at/trimStart/trimEnd/replaceAll/
  matchAll/isWellFormed/toWellFormed`, `Symbol.matchAll`, Iterator helpers,
  `RegExp.escape`, `Error.cause/isError`, `AggregateError`, `Math.f16round/
  sumPrecise`, `Promise.finally/allSettled/any/withResolvers/try`, Set methods,
  Map/WeakMap `getOrInsert*`, well-formed JSON, `String.fromCodePoint` и RegExp `s`/named groups/
  lookbehind/`d`, `u`/`v`, `\p{...}`/`\P{...}`, duplicate named groups,
  inline modifiers и Symbol dispatch;
- top-level await в ES2015-модулях: module evaluation возвращает
  Promise<namespace>, продолжение — через микрозадачи/`ProcessDeferred`;
- dynamic `import()` и `import.meta`: Promise<namespace>, referrer,
  rejected Promise на load/link/eval-ошибках и host-заполняемый metadata;
- import attributes/JSON-модули: `with { type: "json" }`, dynamic
  options и default-export JSON-значения;
- `0b…`/`0o…`, оператор `**`/`**=`, RegExp-флаг `y` (`sticky`/`flags`);
- `BigInt` (литералы, арифметика/сравнения/битовые, `asIntN`/`asUintN`);
- `ArrayBuffer`, `DataView` и typed arrays, включая `BigInt64Array`/
  `BigUint64Array`, `Float16Array`, base64/hex-методы `Uint8Array` и
  resizable/transferable buffers;
- `Proxy`/`Proxy.revocable`: полный набор ловушек и invariant-матрица
  Test262 (nested target, observable order, defineProperty/getOwnPropertyDescriptor/set);
- `WeakRef`/`FinalizationRegistry`: слабые target-ссылки, heldValue,
  unregister-токены и cleanup callbacks на idle-границе;
- host-driven worker runtime: `TJSWorker`/`TJSWorkerManager`, structured
  clone и transfer ArrayBuffer;
- fixed-length и growable `SharedArrayBuffer` и `Atomics` (включая `waitAsync`);
- host-обёртка потока `TJSEngineRunner` (отдельный `TThread`, `Poll`/`OnEvent`,
  `rrText`/`rrClone`/`rrBoth`, `Cancel`/`Pause`, модули/top-level await);
- `String.prototype.normalize` и практическое `Intl`
  (en-US/ru-RU/de-DE/fr-FR/tr-TR/be-BY; программные параметры локали, JSON,
  `IntlDefaultLocale`, практические JS-опции, plural/collation metadata для
  JSON/программных локалей и `currencyDisplay:"name"`); расширенный
  stub-совместимый `Intl` API (`Locale`, `RelativeTimeFormat`, `ListFormat`,
  `DisplayNames`, `Segmenter` с `Segments`/`containing`, `DurationFormat`,
  `supportedValuesOf`, `__corvusStub`, `PluralRules.selectRange`,
  расширения `NumberFormat`/`DateTimeFormat` на en-US-данных; §7.5);
- RegExp legacy-статики (`RegExp.input`/`lastMatch`/`leftContext`/
  `rightContext`/`lastParen`/`$1..$9` и accessor-алиасы `$&`, `` $` ``, `$'`,
  `$_`, `$+`), Annex B HTML-комментарии в Script goal и source retention для
  `Function.prototype.toString`;
- host tooling: per-engine `console` (`log/info/warn/error/debug` через
  `print`), runtime profiler (`StartProfiler`/sampling callback), реестр
  Source Map v3 (`RegisterSourceMap`/`MapSourceLocation*`/`MapStackString`) и
  `HeapSnapshotJSON`; подробности — §8.6.

Пока **не реализованы**: браузерный `Worker` global/`importScripts` и
immutable ArrayBuffer. Полный CLDR/Intl в план не входит: достаточно
встроенных локалей + программных параметров/JSON; остаточный accepted debt
перечислен в §11 и `ARCHITECTURE.md` §24.10.
ES2015-модули (`import`/`export`)
и top-level await реализованы; актуальный статус и план — `ARCHITECTURE.md`
§24.10. Подробные примеры по каждой группе возможностей
(с комментариями и ожидаемыми результатами) — §12.

Cleanup callbacks `FinalizationRegistry` не выполняются внутри
`CollectGarbage`: движок запускает их на idle-границе после
`Evaluate`/`ProcessDeferred` и после ручного `TJSEngine.CollectGarbage`.
Ошибка callback-а попадает в `LastError` и не блокирует остальные задачи;
`EJSBudgetExceeded` пробрасывается хосту.

### Быстрый старт

```pascal
uses SysUtils, jscore, jsengine;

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

Для одного `TJSEngine` используйте один поток. Разные экземпляры полностью
изолированы и могут работать параллельно.

### Минимальный безопасный рецепт встраивания

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // Бюджеты задавайте до запуска недоверенного/тяжёлого кода.
    E.StepLimit := 1_000_000;
    E.TimeLimitMs := 100;
    E.MemoryLimit := 32 * 1024 * 1024;

    E.RegisterFunction('hostLog', @THost.Log, nil);

    try
      V := E.Evaluate(UserScript, 'user.js');
      // V живёт до следующего Evaluate/GC. Для хранения — Protect (см. §3).
      // ... использовать V ...
    except
      on Ex: EJSThrow do
        LogJS(E.LastError, E.LastErrorSource, E.LastErrorLine, E.LastErrorColumn);
      on Ex: EJSBudgetExceeded do
        begin LogBudget(Ex.Message); E.ResetCancel; end;
      on Ex: EJSMemoryLimitExceeded do
        begin
          E.MemoryLimit := 0; // или увеличить лимит
          E.CollectGarbage;
          LogMemory(Ex.Message);
        end;
      on Ex: Exception do
        LogHost(Ex.Message);
    end;

    // Таймеры/Promise-микрозадачи/cleanup финализаторов крутит хост в idle.
    E.ProcessDeferred;
  finally
    E.Free; // освобождает heap/realm/прототипы этого экземпляра
  end;
end;
```

Контракт: `TJSEngine` не потокобезопасен; все вызовы API — из потока-владельца.
`TJSValue` нельзя хранить в Pascal-полях/контейнерах без `Protect` или без
достижимости из JS. Фоновых потоков в ядре нет: таймеры и deferred-callback-и
выполняются только через `ProcessDeferred`.

## 1. Подключение

```pascal
uses
  SysUtils, jscore, jsengine;
```

Публичная точка входа — `TJSEngine`. Один экземпляр полностью изолирован:
собственные heap, глобальный объект, окружения и VM.

```pascal
var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    E.Evaluate('var x = 1 + 2;', 'init');
  finally
    E.Free;
  end;
end;
```

Один экземпляр нельзя одновременно использовать из нескольких потоков
(`PostCall`/`PostMessage` — исключение, см. §8.3.6). Разные потоки должны
создавать разные `TJSEngine`.

## 2. Выполнение кода

```pascal
function Evaluate(const Source, SourceName: UnicodeString): TJSValue;
function EvaluateModule(const Source, Specifier: UnicodeString): TJSValue;
// TJSValue — Promise; fulfillment value — namespace (см. раздел «Модули»).
function ExecuteFile(const FileName: UTF8String): TJSValue;
```

- Исходник — UTF-16 `UnicodeString`; `ExecuteFile` читает UTF-8 файл и
  использует имя файла как `SourceName`.
- `Evaluate`/`ExecuteFile` возвращают completion value последнего выражения
  или `undefined`; `EvaluateModule` возвращает Promise<namespace>.
- `Evaluate`/`ExecuteFile` могут бросить не только JS-исключения: `ExecuteFile`
  при ошибке доступа к файлу поднимает обычное Pascal IO-исключение
  (`EFOpenError` и т.п.).
- Ошибки: `EJSSyntaxError`, `EJSCompileError`, `EJSThrow`; текст также
  доступен в `LastError`.
- Сырые координаты последней ошибки: `LastErrorSource`, `LastErrorLine`,
  `LastErrorColumn`; mapped-координаты — `LastErrorMappedSource`,
  `LastErrorMappedLine`, `LastErrorMappedColumn` (§8.6).
- Глобальные `var`/function declarations становятся свойствами глобального
  объекта и сохраняются между вызовами.
- `SourceName` используется в сообщениях об ошибках, breakpoint-ах и
  `DebugFrameSource`; задавайте стабильные имена (`app.js`, `<eval>`).
- `LastError` очищается в начале `Evaluate` и заполняется при ошибке; это
  удобно для логов, но само исключение всё равно пробрасывается.
- `Evaluate` во время паузы отладчика даёт `EInvalidOp`.

Типизированные ошибки:

```pascal
try
  E.Evaluate('var x = ;', 'bad.js');
except
  on Ex: EJSSyntaxError do
    WriteLn('syntax: ', Ex.Message, ' at ', Ex.SourceName, ':',
      Ex.Line, ':', Ex.Column);
  on Ex: EJSCompileError do
    WriteLn('compile: ', Ex.Message);
  on Ex: EJSThrow do
    if Ex.Value <> nil then
      WriteLn('runtime: ', Ex.Value.ToString)
    else
      WriteLn('runtime: ', Ex.Message);
end;
```

Классы `EJSSyntaxError`/`EJSCompileError` объявлены в `jslexer`/`jscompiler`;
подключите эти юниты, если хотите ловить их отдельно. `EJSThrow` находится в
`jscore`.

Пример `ExecuteFile` с UTF-8 исходником и Pascal-ошибкой доступа:

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // Путь передаётся в UTF-8; содержимое читается как UTF-8 и
    // компилируется с SourceName, равным имени файла.
    V := E.ExecuteFile('scripts/app.js');

    // Completion value последнего выражения сохраняется; undefined —
    // обычный результат скрипта без выражения.
    if not V.IsUndefined then
      WriteLn('result: ', V.ToString);

    // Ошибки JS ловятся типизированными исключениями, а ошибки
    // файловой системы остаются обычными Pascal IO-исключениями.
    try
      E.ExecuteFile('scripts/missing.js');
    except
      on Ex: EFOpenError do
        WriteLn('cannot read script: ', Ex.Message);
    end;
  finally
    E.Free;
  end;
end;
```

### Модули (ES2015)

```pascal
function EvaluateModule(const ASource, ASpecifier: UnicodeString): TJSValue;
// TJSValue — Promise<namespace>; см. контракт ниже.

type
  TJSModuleResolveEvent = procedure(AEngine: TJSEngine;
    const ASpecifier, AReferrer: UnicodeString;
    var AResolved: UnicodeString) of object;
  TJSModuleLoadEvent = procedure(AEngine: TJSEngine;
    const ASpecifier: UnicodeString; var ASource: UnicodeString;
    var AFound: Boolean) of object;
  TJSModuleImportMetaEvent = procedure(AEngine: TJSEngine;
    const ASpecifier: UnicodeString; AMeta: TJSValue) of object;

property OnModuleResolve: TJSModuleResolveEvent;
property OnModuleLoad: TJSModuleLoadEvent;
property OnModuleImportMeta: TJSModuleImportMetaEvent;
```

- `EvaluateModule` разбирает `ASource` в module goal и запускает evaluation;
  возвращает **Promise** (JS-объект), который fulfills-ится namespace-ом
  корневого модуля. Promise возвращается и для синхронного графа; повторный
  вызов с тем же specifier возвращает тот же Promise из per-engine кэша.
- `import`/`export` (default, named, namespace, `export *`, re-export),
  `import()`, `import.meta`, import attributes/JSON-модули и top-level `await`
  поддерживаются.
- JSON-модули: `import data from "./x.json" with { type: "json" };`
  (и `export ... from`); dynamic форма —
  `import("./x.json", { with: { type: "json" } })`. Поддерживается только
  `json`; JSON-значение доступно как `default`, namespace кэшируется.
- `import(specifier)` сразу возвращает Promise<namespace>; `specifier`
  вычисляется через ToString. Загрузка/evaluation идут в микрозадаче, поэтому
  текущий script/module завершает синхронную часть раньше импортированного
  модуля. Referrer — specifier текущего модуля или `''` для script/eval.
  Ошибки resolve/load/link/eval приходят rejection-ом, а не синхронным throw. `import.meta` доступен только в module goal; это стабильный
  null-prototype объект модуля.
- Импорты загружаются только через host-события. `OnModuleResolve` задаёт
  канонический specifier (по умолчанию — исходный), `OnModuleLoad` возвращает
  исходник и `AFound`; путь и sandbox-политика — ответственность хоста.
  `OnModuleImportMeta` вызывается один раз для модуля и может наполнить
  `import.meta`. Без `OnModuleLoad` статический импорт завершается `EJSThrow`,
  а dynamic import — rejected Promise.
- `import.meta` — стабильный null-prototype объект, создаваемый движком до
  исполнения модуля. По умолчанию он пуст: обязательных полей нет. Host обычно
  наполняет его в `OnModuleImportMeta` (например, `url` из канонического
  specifier, `resolve` и собственные metadata-поля); запись в `import.meta`
  допустима и из самого модуля.
- Top-level `var` и функции модуля не становятся свойствами глобального
  объекта; `this` на верхнем уровне — `undefined`. Import bindings live и
  неизменяемы: запись в них даёт `TypeError`.
- Namespace имеет null-prototype, `Symbol.toStringTag = "Module"` и
  non-configurable enumerable свойства. Одинаковый specifier повторно не
  вычисляется: используется per-engine кэш.
- Ошибки разбора/загрузки/линковки — синхронные `EJSSyntaxError`/
  `EJSCompileError`/`EJSThrow`; ошибки исполнения и rejected top-level await
  приходят rejection-ом Promise. `LastError` описывает синхронную границу,
  а не заменяет rejection; для диагностики подпишитесь на Promise.
- Ожидание внешнего Promise (host-gated TLA) продолжается только через
  `ProcessDeferred`/следующую execution-границу; фоновых потоков нет.
  Namespace и Promise подчиняются общему контракту `Protect`.

Пример полного host-моста (статические/динамические импорты, JSON-модуль,
top-level await и заполнение `import.meta`):

```pascal
type
  TModuleHost = class
  public
    Engine: TJSEngine;
    procedure Resolve(AEngine: TJSEngine; const ASpecifier, AReferrer:
      UnicodeString; var AResolved: UnicodeString);
    procedure Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      var ASource: UnicodeString; var AFound: Boolean);
    procedure ImportMeta(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      AMeta: TJSValue);
  end;

procedure TModuleHost.Resolve(AEngine: TJSEngine; const ASpecifier,
  AReferrer: UnicodeString; var AResolved: UnicodeString);
begin
  // В реальном приложении здесь нормализуются пути и проверяется sandbox.
  AResolved := ASpecifier;
end;

procedure TModuleHost.Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
  var ASource: UnicodeString; var AFound: Boolean);
begin
  // Host сам решает, откуда брать исходник. Возвращаем ровно те модули,
  // которые разрешены; AFound=False превратит импорт в ошибку загрузки.
  AFound := True;
  if ASpecifier = 'app.js' then
    ASource := 'export const answer = 42;'
  else if ASpecifier = 'data.json' then
    ASource := '{"bonus": 5}'
  else if ASpecifier = 'async.js' then
    ASource := 'export const value = 3;'
  else
    AFound := False;
end;

procedure TModuleHost.ImportMeta(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; AMeta: TJSValue);
begin
  // import.meta по умолчанию пуст. Заполняем поля ровно один раз для модуля;
  // значения должны принадлежать этому же движку.
  TJSObject(AMeta).DefineDataProperty('url',
    AEngine.NewString('app://modules/' + ASpecifier), True, True, True);
  TJSObject(AMeta).DefineDataProperty('hostTag',
    AEngine.NewString('host'), True, True, True);
end;

E.OnModuleResolve := @Host.Resolve;
E.OnModuleLoad := @Host.Load;
E.OnModuleImportMeta := @Host.ImportMeta;

// main.js: статический import, JSON-модуль с import attributes, dynamic import,
// импорт живого binding-а и top-level await. EvaluateModule вернёт JS Promise,
// поэтому namespace читается через then/catch, а не синхронно.
E.EvaluateModule(
  'import {answer} from "app.js";' +
  'import data from "data.json" with { type: "json" };' +
  'const extra = await import("async.js");' +
  'const delayed = await Promise.resolve(10);' +
  'export const result = answer + delayed + data.bonus + extra.value;' +
  'export const metaUrl = import.meta.url;' +
  'export const metaTag = import.meta.hostTag;',
  'main.js');
// Хост подписывается на P.then/P.catch так же, как для обычного Promise:
// после settle namespace содержит result/metaUrl/metaTag. Если граф ждёт
// внешний Promise, продолжайте его через E.ProcessDeferred.
```

### JSON helpers

```pascal
function ParseJSON(const AJson: UnicodeString): TJSValue;
function StringifyJSON(const AValue: TJSValue;
  ASpaces: Integer = 0): UnicodeString;
function StringifyJSONValue(const AValue: TJSValue;
  ASpaces: Integer = 0): TJSValue;
```

- `ParseJSON` — это `JSON.parse` без `reviver`: возвращает JS-значение;
  невалидный JSON даёт `EJSThrow` и заполняет `LastError`.
- `StringifyJSON` — `JSON.stringify` без `replacer`; `ASpaces` задаёт
  числовой отступ (отрицательный → 0, больше 10 → 10). Вызывает `toJSON`,
  проверяет циклы и может исполнять пользовательский JS.
- `StringifyJSON` возвращает `''`, если `JSON.stringify` дал `undefined`
  (например, на верхнем уровне передан `undefined` или функция).
  `StringifyJSONValue` в этом случае возвращает канонический `undefined`,
  а иначе — строку как `TJSValue`.
- Оба stringify-метода работают под execution budget и опустошают
  микрозадачи после `toJSON`; ошибки `toJSON`/циклов пробрасываются как
  `EJSThrow`.
- Все три метода запрещены во время паузы отладчика (`EInvalidOp`).
  `StringifyJSON*` принимает значения только этого же `TJSEngine`.
  Возвращённые значения подчиняются общему контракту `Protect`.

#### Пример `ParseJSON`

```pascal
var
  V, Name: TJSValue;
  Arr: TJSArray;
begin
  V := E.ParseJSON('{"name":"CorvusJS","versions":[5,6],"enabled":true}');
  Name := V.AsObject.Get('name');
  Arr := TJSArray(V.AsObject.Get('versions'));
  WriteLn(Name.ToString);          // CorvusJS
  WriteLn(Arr.LengthValue);        // 2
  WriteLn(V.AsObject.Get('enabled').ToBoolean); // TRUE
end;
```

`ParseJSON` не принимает `reviver`. Невалидный JSON:

```pascal
try
  E.ParseJSON('{"name":');
except
  on Ex: EJSThrow do
    WriteLn('JSON error: ', Ex.Message, ' / ', E.LastError);
end;
```

#### Пример `StringifyJSON` (`UnicodeString`)

```pascal
var
  V: TJSValue;
  Compact, Pretty: UnicodeString;
begin
  V := E.ParseJSON('{"a":[1,2],"ok":true}');
  Compact := E.StringifyJSON(V);       // {"a":[1,2],"ok":true}
  Pretty := E.StringifyJSON(V, 2);    // отступ 2 пробела
  WriteLn(Compact);
  WriteLn(Pretty);
  WriteLn(E.StringifyJSON(V, 100));   // как 10 пробелов, clamp
end;
```

Для top-level `undefined`/function `StringifyJSON` возвращает пустую строку:
`E.StringifyJSON(E.UndefinedValue) = ''`.

#### Пример `StringifyJSONValue` (`TJSValue`)

```pascal
var
  V, S: TJSValue;
begin
  V := E.ParseJSON('{"a":1}');
  S := E.StringifyJSONValue(V);
  if not S.IsUndefined then
    WriteLn(S.ToString);
  if E.StringifyJSONValue(E.UndefinedValue).IsUndefined then
    WriteLn('JSON.stringify(undefined) -> undefined');
end;
```

`StringifyJSONValue` сохраняет точную JS-семантику: `undefined`/function на
верхнем уровне дают `undefined`, иначе — `TJSValue`-строку.

## 3. Значения `TJSValue`

`TJSValue` — базовый класс значения. Основные проверки/конверсии:

```pascal
Value.IsUndefined / IsNull / IsBoolean / IsNumber / IsString / IsObject
Value.ToBoolean / ToNumber / ToString
Value.AsObject
```

Объекты — `TJSObject`; функции — `TJSFunction`; массивы — `TJSArray`.
Primitive wrappers — `TJSStringObject`/`TJSNumberObject`/`TJSBooleanObject`:
`new String/Number/Boolean` создают их, вызов без `new` возвращает примитив,
`Object(primitive)` делает ToObject. Обычно с этими классами не нужно работать
напрямую — используйте JS-семантику.

Значения принадлежат heap движка. **Не освобождайте их вручную.**

Списки аргументов и временные коллекции значений — `TJSValueList`:

```pascal
AArgs.Count
AArgs.ValueAt(0)
AArgs.AddValue(E.NewNumber(1))
AArgs.SetValueAt(0, E.NewNumber(2))
```

Для массивов доступны `TJSArray.Get(name)`, `Put(name, value, throw)`,
`LengthValue`, `HasProperty(name)`; для объектов — `TJSObject.Get/Put`,
`DefineDataProperty`, `DefineAccessorProperty`, `GetOwnProperty`,
`HasProperty`. Это низкоуровневые операции: ошибки доступа JS-уровня лучше
проверять через сам JS-код или `EJSThrow`.

Не создавайте `TJSValue` вручную через `TJSValue.Create`: используйте
`NewNumber/NewBigInt/NewString/NewBoolean/NewObject/NewArray` или значения движка.
`UndefinedValue` возвращает канонический `undefined` этого движка — его следует
использовать в native callback-ах, когда нужно вернуть именно JS `undefined`.

### Время жизни и Protect

Значение, полученное из `Evaluate`, `GetGlobal` или callback-а, гарантированно
живёт до следующего `Evaluate`/GC, если оно не защищено.

```pascal
Token := E.Protect(Value);
try
  // значение можно хранить между вызовами
finally
  E.Unprotect(Token);
end;
```

- Токены `Int64`, вложенные, не переиспользуются.
- Неизвестный токен в `Unprotect` даёт `EArgumentException`.
- `UserData` не трассируется GC: если там хранится `TJSValue`, хост обязан
  защитить его через `Protect`.

**Когда `Protect` обязателен:**

| Ситуация | Нужен Protect |
|---|---|
| `TJSValue` сохраняется в Pascal-поле/записи/списке между вызовами движка | Да |
| Значение должно пережить `Evaluate`/`ExecuteFile`/`ProcessDeferred`/`CollectGarbage` | Да |
| `TJSValue` хранится в host-`UserData`/внешней структуре | Да |
| Значение создаётся в потоке-владельце и потом передаётся в `PostCall`/`PostMessage` из другого потока | Да (защитить до постановки; список args уже не менять) |
| Значение используется только внутри текущего native callback-а/текущего выражения | Нет |
| Значение достижимо из JS (глобал, свойство объекта, элемент массива, closure) | Нет, пока достижимо |

Неправильно (use-after-free после GC/следующего Evaluate):

```pascal
Saved := E.Evaluate('({x:1})', 'bad.js'); // не защищено
E.CollectGarbage;
WriteLn(Saved.AsObject.GetProperty('x').ToNumber); // запрещено
```

Правильно:

```pascal
Saved := E.Evaluate('({x:1})', 'ok.js');
Token := E.Protect(Saved);
try
  E.CollectGarbage;
  WriteLn(Saved.AsObject.GetProperty('x').ToNumber);
finally
  E.Unprotect(Token);
end;
```

Дополнительно: `DebugValueLifetime := True` (до создания проверяемых значений)
превращает use-after-free в `EJSValueLifetimeError` (§7.1).

## 4. Глобальные значения и функции

```pascal
function GetGlobal(const AName: UnicodeString): TJSValue;
procedure SetGlobal(const AName: UnicodeString; const AValue: TJSValue);
```

```pascal
property Global: TJSObject; // read-only

E.SetGlobal('answer', E.NewNumber(42));
```

`Global` — тот же объект, что `globalThis`/глобальная область JS. Обычно
используйте `GetGlobal`/`SetGlobal`; прямой доступ нужен для перечисления
свойств, `defineProperty` или передачи глобального объекта в native API.
Значения, добавленные в `Global`, живут до удаления свойства или уничтожения
движка; `Protect` для них не требуется, пока они достижимы из JS.

```pascal
var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    // Добавляем обычное свойство глобального объекта; оно сразу видно в JS.
    E.Global.Put('hostVersion', E.NewString('1.4.0'), False);

    // Enumeration видит глобальные var/function declarations и host-свойства.
    WriteLn(E.Evaluate(
      'Object.keys(globalThis).indexOf("hostVersion") >= 0', 'global.js')
      .ToBoolean);

    // Удаление свойства также видно обеим сторонам.
    E.Global.DeleteProperty('hostVersion', False);
    WriteLn(E.Evaluate('typeof hostVersion', 'global.js').ToString); // undefined
  finally
    E.Free;
  end;
end;
```

### Нативная функция

```pascal
type
  TJSFunctionCallback = function(const AThis: TJSValue;
    AArgs: TJSValueList; AUserData: Pointer): TJSValue of object;
```

```pascal
type
  THost = class
  public
    Engine: TJSEngine;
    function Add(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
  end;

function THost.Add(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := Engine.NewNumber(
    AArgs.ValueAt(0).ToNumber + AArgs.ValueAt(1).ToNumber);
end;

Host := THost.Create;
Host.Engine := E;
E.RegisterFunction('add', @Host.Add, nil);
```

- Callback — метод объекта (`of object`).
- `AThis` — текущий `this`, `AArgs` — список аргументов.
- Возврат `nil` означает `undefined`; для явного канонического значения
  используйте `E.UndefinedValue`.
- Для JS-исключения поднимайте `EJSThrow`; обычные Pascal-исключения не
  ловятся `try/catch` в JS.
- Чтобы JS получил содержательный `Error`, передайте в `EJSThrow` JS-значение
  ошибки. При `Value = nil` `catch` получит `undefined`, а текст останется в
  `Message`/`LastError`.
- `RegisterFunction` создаёт глобальную функцию с `length = 0`.
- Движок также устанавливает host-расширения `print(...)`, `setTimeout`,
  `setInterval`, `clearTimeout`, `clearInterval`; `fs.*` появляется только
  после `EnableFileSystem`. `print` пишет UTF-8 в stdout с переводом строки и
  не является частью ECMAScript.
- `UserData` не трассируется GC; храните там только не-GC данные или
  защищайте `TJSValue` через `Protect`.
- Не вызывайте `ProcessDeferred`/`CollectGarbage` из нативного callback-а;
  движок занят. Вложенный `Evaluate` из callback-а — реентерабельный запуск VM;
  без необходимости его избегайте, а отложенную работу оформляйте через
  `PostCall`/`SetTimeout`.

## 4a. Несколько realm (TJSRealm)

```pascal
type
  TJSRealm = jscore.TJSRealm; // реэкспортируется jsengine

function CreateRealm: TJSRealm;
function RealmGlobal(ARealm: TJSRealm): TJSObject;
function EvaluateInRealm(ARealm: TJSRealm;
  const ASource, ASourceName: UnicodeString): TJSValue;
function EvaluateModuleInRealm(ARealm: TJSRealm;
  const ASource, ASpecifier: UnicodeString): TJSValue;
procedure RegisterFunctionInRealm(ARealm: TJSRealm;
  const AName: UnicodeString; ACallback: TJSFunctionCallback;
  AUserData: Pointer = nil);
procedure SetRealmGlobalValue(ARealm: TJSRealm;
  const AName: UnicodeString; AValue: TJSValue);
function NewIsHTMLDDAFunctionInRealm(ARealm: TJSRealm): TJSFunction;
```

`CreateRealm` создаёт настоящий отдельный ECMAScript realm в том же heap:
свои `global`, global environment и полный стандартный набор встроенных
объектов/прототипов/конструкторов (Object, Function, Array, String, Number,
BigInt, Boolean, Symbol, RegExp, Date, Error-типы, Promise, Map/Set/WeakMap/
WeakSet, typed arrays, Intl, Iterator/async, DisposableStack и т.д.).
Well-known symbols (`Symbol.iterator` и др.) и `Symbol.for` общие на agent;
`Symbol`/`Symbol.prototype` — свои в каждом realm. Realm живёт до
`TJSEngine.Destroy` и является GC-корнем.

`Global`, `Evaluate`, `EvaluateModule`, `GetGlobal`, `SetGlobal`,
`RegisterFunction` продолжают работать с primary realm. Для нового realm
используйте `RealmGlobal`, `EvaluateInRealm`, `EvaluateModuleInRealm`,
`RegisterFunctionInRealm`, `SetRealmGlobalValue`. `EvaluateInRealm`
компилирует и исполняет script в global env указанного realm; ошибки,
`this` нестрогих функций, прямое/косвенное `eval` и `Function`-конструктор
используют realm соответствующего кода/функции. `$262.createRealm` в Test262
построен на этом API. `ShadowRealm` в публичный API не входит; реальные
realm не освобождаются до уничтожения движка.

Стандартные встроенные объекты создаются в каждом realm; host-расширения
(`setTimeout`/`setInterval`, `console`, `fs`, таймеры) остаются на primary
realm. Для нового realm их можно установить через `RegisterFunctionInRealm`/
`SetRealmGlobalValue`. Встроенный `print` присутствует в каждом realm
(host-определённый CLI/Test262-глобал).

```pascal
var
  R: TJSRealm;
begin
  R := E.CreateRealm;
  E.EvaluateInRealm(R, 'var x = 41;', 'realm.js');
  WriteLn(E.EvaluateInRealm(R, 'x + 1', 'realm.js').ToNumber); // 42
  E.SetGlobal('other', E.RealmGlobal(R));
  E.Evaluate('other.x', 'primary.js'); // 41
end;
```

## 5. Фабрика значений

```pascal
function NewNumber(const AValue: Double): TJSValue;
function NewBigInt(const AValue: UnicodeString): TJSValue;
function NewString(const AValue: UnicodeString): TJSValue;
function NewBoolean(const AValue: Boolean): TJSValue;
function NewObject: TJSObject;
function NewArray: TJSArray;
function UndefinedValue: TJSValue; inline;
```

Возвращённые значения подчиняются общему контракту `Protect`.
`NewBigInt` принимает десятичную строку со знаком; значение нормализуется.
`UndefinedValue` не создаёт новое значение: это канонический singleton
`undefined` данного экземпляра движка.

Пример:

```pascal
var
  E: TJSEngine;
  N, B, S, Flag, O, A, U: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // Число JS (Double). Подходит для обычных numeric API.
    N := E.NewNumber(3.14);

    // BigInt создаётся из десятичной строки со знаком.
    // Это удобно, когда значение не помещается точно в Double.
    B := E.NewBigInt('-9007199254740993');

    // Строка JS (UnicodeString внутри движка).
    S := E.NewString('hello');

    // Булево значение; NewBoolean позволяет получить именно false,
    // а не nil, который в callback-ах означает undefined.
    Flag := E.NewBoolean(False);

    // Обычный JS-объект и массив; их можно наполнять через Put/DefineDataProperty.
    O := E.NewObject;
    O.Put('answer', E.NewNumber(42), False); // False = не бросать в strict-стиле здесь
    A := E.NewArray;
    A.Put('0', S, False);

    // Канонический undefined этого движка (не nil и не новый объект).
    U := E.UndefinedValue;

    // Передаём значения в JS. Если значение нужно хранить между вызовами Evaluate,
    // его надо защитить через Protect (см. раздел 7).
    E.SetGlobal('n', N);
    E.SetGlobal('b', B);
    E.SetGlobal('flag', Flag);
    E.SetGlobal('obj', O);
    E.SetGlobal('arr', A);
    E.SetGlobal('u', U);

    // Проверяем типы уже на стороне JS.
    WriteLn(E.Evaluate('typeof n', 'types.js').ToString);      // number
    WriteLn(E.Evaluate('typeof b', 'types.js').ToString);      // bigint
    WriteLn(E.Evaluate('flag === false', 'types.js').ToBoolean); // TRUE
    WriteLn(E.Evaluate('obj.answer', 'types.js').ToNumber);    // 42
    WriteLn(E.Evaluate('arr[0]', 'types.js').ToString);        // hello
    WriteLn(E.Evaluate('u === undefined', 'types.js').ToBoolean); // TRUE
  finally
    // Все значения принадлежат heap движка и освобождаются здесь.
    E.Free;
  end;
end;
```

## 6. API Pascal-объектов

Движок не владеет Pascal-объектом: временем жизни управляет хост. Wrapper —
обычный `TJSObject`, который живёт по правилам GC.

```pascal
type
  TJSHostGetter = function(AObject: TObject): TJSValue of object;
  TJSHostSetter = procedure(AObject: TObject; const AValue: TJSValue) of object;
  TJSHostMethod = function(AObject: TObject; const AThis: TJSValue;
    AArgs: TJSValueList): TJSValue of object;
  TJSHostIndexedGetter = function(AObject: TObject;
    const AIndex: TJSValue): TJSValue of object;
  TJSHostIndexedSetter = procedure(AObject: TObject; const AIndex,
    AValue: TJSValue) of object;
```

```pascal
function WrapObject(AObject: TObject): TJSObject;
function HasLiveWrapperForObject(AObject: TObject): Boolean;
procedure DetachObject(AWrapper: TJSObject);
function DetachHostObject(AObject: TObject): Boolean;

procedure BindProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostGetter;
  ASetter: TJSHostSetter = nil; AEnumerable: Boolean = True;
  AConfigurable: Boolean = False);

procedure BindMethod(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; ACallback: TJSHostMethod;
  ALength: Integer = 0);

procedure BindIndexedProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostIndexedGetter;
  ASetter: TJSHostIndexedSetter = nil);

procedure BindPublished(AWrapper: TJSObject; AObject: TObject);
```

Пример:

```pascal
type
  TMyObject = class
  public
    Name: string;
    Value: Integer;
  end;

  TMyAdapter = class
  public
    Engine: TJSEngine;
    function GetName(AObject: TObject): TJSValue;
    procedure SetName(AObject: TObject; const AValue: TJSValue);
    function Add(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
  end;

function TMyAdapter.GetName(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TMyObject(AObject).Name));
end;

procedure TMyAdapter.SetName(AObject: TObject; const AValue: TJSValue);
begin
  TMyObject(AObject).Name := AnsiString(AValue.ToString);
end;

function TMyAdapter.Add(AObject: TObject; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
begin
  Result := Engine.NewNumber(TMyObject(AObject).Value +
    AArgs.ValueAt(0).ToNumber);
end;

Obj := TMyObject.Create;
Wrapper := E.WrapObject(Obj);
E.BindProperty(Wrapper, Obj, 'name', @Adapter.GetName, @Adapter.SetName);
E.BindMethod(Wrapper, Obj, 'add', @Adapter.Add, 1);
E.SetGlobal('myObj', Wrapper);
```

В JS:

```js
myObj.name;
myObj.name = 'new';
myObj.add(10);
```

### Контракты

- **Владение.** Хост не должен освобождать Pascal-объект, пока wrapper или
  извлечённый метод доступны из JS. Перед освобождением вызовите
  `DetachObject(Wrapper)` или `DetachHostObject(Obj)`: последующие обращения
  дадут `TypeError`.
- **Кэш wrapper-ов.** Движок ведёт per-engine слабый кэш `TObject -> TJSObject`.
  `WrapObject(Obj)` возвращает уже существующий живой не-detached wrapper или
  создаёт новый; wrapper-ы живут по обычным правилам GC и не удерживаются
  кэшем. `HasLiveWrapperForObject(Obj)` проверяет кэш; `DetachObject(Wrapper)`
  снимает запись из кэша, `DetachHostObject(Obj)` находит живой wrapper по
  Pascal-объекту, отцепляет его и возвращает `True`/`False`. Если хост хранит
  указатель на wrapper в Pascal-поле между вызовами, по-прежнему нужен
  `Protect`/`Unprotect`; при освобождении Pascal-объекта используйте
  `DetachHostObject(Obj)`.
- **`DetachObject` и `UserData`.** `UserData` относится к нативным функциям
  (`RegisterFunction`/callback-ам), а не к wrapper-у; движок его не
  трассирует, не освобождает и не очищает при `DetachObject`. Владелец
  `UserData` должен сам определить его жизненный цикл. `DetachObject`
  обнуляет только связь wrapper↔Pascal-объект и делает binding-и
  недействительными.
- **Проверка wrapper-а.** `HasLiveWrapperForObject(Obj)` возвращает `True`,
  пока существует живой не-detached wrapper; `DetachObject` сразу делает его
  `False`. Метод не удерживает wrapper и не возвращает его — для удержания
  используйте `Protect`; подробный пример — §8.3.13.
- **Методы.** Регистрируются только вручную: FPC не даёт переносимого
  method-RTTI.
- **Извлечённый метод.** `var f = myObj.add` удерживает wrapper живым через
  GC-трассировку owner-а.
- **Дескрипторы.** Свойства по умолчанию `configurable = false`; методы
  не writable/configurable, чтобы JS не подменил binding.
- **Ошибки.** Getter/setter/method должны поднимать `EJSThrow` для JS-ошибок.
- **Потоки.** Binding используется в потоке своего `TJSEngine`.

### RTTI: published-свойства

```pascal
{$M+}
TMyRtti = class
private
  FTitle: string;
  FCount: Integer;
published
  property Title: string read FTitle write FTitle;
  property Count: Integer read FCount write FCount;
end;
{$M-}

E.BindPublished(Wrapper, RttiObject);
```

Поддерживаются простые published-свойства: Boolean, целые, Float/Double,
string/UnicodeString, enum. Методы через RTTI не подключаются: используйте
`BindMethod`. Сложные типы (`TDateTime`, records, collections, `TObject`,
`var/out`) оформляйте явными binding-ами.

### Ленивое разрешение неизвестных идентификаторов и свойств

Если JS обращается к имени, которого нет в окружениях и глобальном объекте,
можно создать wrapper Pascal-объекта по требованию через
`TJSEngine.OnResolveUnknownIdentifier`. Для отсутствующих обычных свойств
host-wrapper-а используется `TJSEngine.OnResolveUnknownProperty`, а
индексированные Pascal-свойства привязываются через `BindIndexedProperty`
(синтаксис `obj.Name[index]`). Полное описание хуков, кэша wrapper-ов,
семантики, контракта callback-ов, ограничений и примеры — §13 и §13.7.
Совместное использование этих механизмов позволяет строить DOM-подобный API
для пользовательских скриптов: wrapper-ы узлов создаются по требованию при
обходе `document.body.children[0]`, а не регистрируются заранее; полный пример
DOM-моста и сценария — §8.3.14.

## 7. Сборка мусора

```pascal
function Protect(const AValue: TJSValue): Int64;
procedure Unprotect(AToken: Int64);
function CollectGarbage: Int64;
```

Настройки и статистика:

```pascal
GCAutoEnabled: Boolean
GCThreshold: Integer
GCCollectionCount: Int64
GCLiveValueCount: Integer
GCLiveEnvCount: Integer
GCProtectedCount: Integer
GCLastCollectedCount: Int64
MemoryLimit: Int64
MemoryUsed: Int64
PeakMemory: Int64
```

- Авто-GC включён по умолчанию (`GCAutoEnabled=True`); срабатывает по
  порогу (`GCThreshold`/адаптивный рост после sweep).
- Ручной `CollectGarbage` можно вызывать только в idle-состоянии. Он
  запрещён/неэффективен для авто-запуска внутри нативного callback-а,
  при активном исключении, во время sweep и при подавленном/паузном состоянии
  VM-отладчика (`CanCollect`).
- Корни GC: глобалы/realm-ы и их интринсики, `Protect`-список, стек VM,
  активные фреймы (`This/Env/VarEnv/args/slots`), очередь микрозадач,
  deferred-очередь, pending finalization jobs, well-known symbols/Symbol.for,
  внутренние корни движка. `UserData` и внешние Pascal-указатели GC **не
  трассирует**.
- **Контракт `Protect`:** нельзя хранить `TJSValue` в Pascal-поле, локальной
  структуре хоста или списке между вызовами `Evaluate` без `Protect` или без
  гарантированной достижимости из JS-объекта. Иначе значение может быть
  собрано GC, и обращение станет use-after-free.
- Мониторинг: `GC*`, `MemoryUsed/PeakMemory/MemoryLimit`, `HeapSnapshotJSON`.
- После `DetachObject` wrapper больше не связан с Pascal-объектом; `UserData`
  не освобождается и не очищается движком — владелец должен сам определить
  его жизненный цикл до/после detach.

Пример настройки и чтения статистики GC:

```pascal
var
  E: TJSEngine;
  Token: Int64;
  Freed: Int64;
begin
  E := TJSEngine.Create;
  try
    // Отключаем автосборку, чтобы явно увидеть эффект ручного CollectGarbage.
    E.GCAutoEnabled := False;
    // Порог автосборки влияет только при включённом GCAutoEnabled; значение
    // условное и подбирается под нагрузку приложения.
    E.GCThreshold := 4096;
    E.Evaluate(
      'var garbage = [];' +
      'for (var i = 0; i < 1000; i++) garbage.push({i: i});' +
      'garbage = null;',
      'gc-stats.js');

    // Храним одно значение от GC: защищённое значение не должно исчезнуть.
    Token := E.Protect(E.NewString('kept'));

    WriteLn('live before: ', E.GCLiveValueCount,
      ' envs: ', E.GCLiveEnvCount,
      ' protected: ', E.GCProtectedCount);
    Freed := E.CollectGarbage; // возвращает число освобождённых значений
    WriteLn('freed: ', Freed,
      ' collections: ', E.GCCollectionCount,
      ' last collected: ', E.GCLastCollectedCount);
    WriteLn('live after: ', E.GCLiveValueCount,
      ' used: ', E.MemoryUsed,
      ' peak: ', E.PeakMemory);

    // Возвращаем автосборку и снимаем защиту; после Unprotect значение
    // снова может быть собрано на следующей GC-границе.
    E.Unprotect(Token);
    E.GCAutoEnabled := True;
  finally
    E.Free;
  end;
end;
```

## 7.1. Debug-контроль жизни значений

```pascal
type
  EJSValueLifetimeError = class(Exception);

property DebugValueLifetime: Boolean;
```

- Включайте **до** создания значений, которые хотите проверять.
- В этом режиме недостижимые значения не освобождаются, а помещаются в
  карантин и помечаются мёртвыми. Любое обращение к такому `TJSValue`
  (`ToNumber`/`ToString`/`Protect` и т.п.) выбрасывает
  `EJSValueLifetimeError`.
- Это диагностика забытого `Protect`: карантин удерживает значения и их
  достижимых детей, поэтому память растёт. Не используйте режим в продакшене.
- После `Unprotect` значение снова может стать недостижимым; повторная
  попытка использовать старый указатель будет обнаружена.

## 7.2. WeakRef и FinalizationRegistry

`WeakRef` и `FinalizationRegistry` работают в heap-е движка; host не получает
указателей на внутренние ячейки. GC-поведение наблюдаемо только после
`CollectGarbage` (или автосборки), поэтому для примеров используется ручная
сборка.

### WeakRef

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // target удерживается только WeakRef-ом
    E.Evaluate(
      'var wrTarget = {id: 7};' +
      'var wr = new WeakRef(wrTarget);' +
      'wrTarget = null; 1;', 'weakref.js');
    E.CollectGarbage;
    V := E.Evaluate('wr.deref() === undefined;', 'weakref-check');
    if not V.ToBoolean then
      raise Exception.Create('WeakRef target was not collected');

    // target удерживается сильной ссылкой kept
    E.Evaluate(
      'var kept = {id: 8};' +
      'var wrKept = new WeakRef(kept); 1;', 'weakref-strong.js');
    E.CollectGarbage;
    V := E.Evaluate('wrKept.deref() === kept;', 'weakref-strong-check');
    if not V.ToBoolean then
      raise Exception.Create('WeakRef lost a strongly reachable target');
  finally
    E.Free;
  end;
end;
```

- `deref()` возвращает target или `undefined`; target, полученный из
  `deref()`, дополнительно удерживается до конца текущей idle-границы
  (KeepDuringJob).
- Symbol-значения собираются GC (identity сохраняется через символьные ключи
  property map); WeakRef на symbol очищается после потери сильных ссылок.
- Не пытайтесь удержать `TJSValue`-target в Pascal-поле без `Protect`: это
  обычная сильная ссылка хоста, а не WeakRef.

### FinalizationRegistry

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    E.Evaluate(
      'var finHits = 0, finLast = 0;' +
      'var finReg = new FinalizationRegistry(function(v) {' +
      '  finHits++; finLast = v;' +
      '});' +
      '(function(){ var t = {id: 1}; finReg.register(t, 42); })(); 1;',
      'finalization.js');
    E.CollectGarbage; // cleanup callback выполняется после sweep
    V := E.Evaluate('finHits + ":" + finLast;', 'finalization-check');
    if V.ToString <> '1:42' then
      raise Exception.Create('FinalizationRegistry callback failed');

    // unregister до сборки target-а
    E.Evaluate(
      'var finToken = {};' +
      'var finTarget = {};' +
      'finReg.register(finTarget, 99, finToken);' +
      'finTarget = null; 1;', 'finalization-unregister.js');
    V := E.Evaluate('finReg.unregister(finToken);', 'unregister');
    if not V.ToBoolean then
      raise Exception.Create('unregister returned false');
    E.CollectGarbage;
    V := E.Evaluate('finLast;', 'finalization-unregister-check');
    if V.NumberValue <> 42 then
      raise Exception.Create('unregistered target was finalized');
  finally
    E.Free;
  end;
end;
```

- Cleanup callback получает `heldValue`, `this` равен `undefined`; ошибка
  callback-а пишется в `LastError` и не останавливает остальные cleanup-задачи.
- `CollectGarbage` сам по себе не вызывает callback внутри GC: движок
  выполняет очередь на idle-границе после сборки. Явный
  `TJSEngine.CollectGarbage` является такой границей.
- Если target остаётся достижимым, callback не вызывается. `unregister`
  удаляет все ячейки с тем же token; token должен быть object или
  незарегистрированным symbol.

## 7.3. SharedArrayBuffer и Atomics

`SharedArrayBuffer` хранит байты в refcounted backing store, который может
разделяться между движками одного worker runtime. Обычные typed arrays и
DataView работают как views; `Atomics` выполняет атомарные операции над
integer views. Поддерживаются fixed-length и growable SAB (`grow`,
`maxByteLength`, length-tracking views) и Atomics на growable SAB.

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    E.Evaluate(
      'var sab = new SharedArrayBuffer(16);' +
      'var view = new Int32Array(sab); 1;', 'sab.js');

    V := E.Evaluate(
      'Atomics.store(view, 0, 41);' +
      'Atomics.add(view, 0, 1);' +
      'Atomics.load(view, 0);', 'atomics.js');
    if V.NumberValue <> 42 then
      raise Exception.Create('Atomics result mismatch');

    V := E.Evaluate(
      'var copy = sab.slice(0, 8);' +
      'copy.byteLength;', 'sab-slice.js');
    if V.NumberValue <> 8 then
      raise Exception.Create('SharedArrayBuffer.slice mismatch');

    // waitAsync не блокирует поток; notify разбудит waiter.
    E.Evaluate(
      'var waited = null;' +
      'var wa = Atomics.waitAsync(view, 0, 42, 1000);' +
      'wa.value.then(function(v){ waited = v; }); 1;', 'wait-async.js');
    E.Evaluate('Atomics.notify(view, 0, 1); 1;', 'notify.js');
    V := E.Evaluate('waited;', 'wait-result.js');
    if V.ToString <> 'ok' then
      raise Exception.Create('Atomics.waitAsync did not resolve');
  finally
    E.Free;
  end;
end;
```

- `Atomics.wait` — блокирующий вызов. На main/UI-потоке он по умолчанию
  запрещён (`TypeError`); worker включает `AtomicsWaitAllowed` автоматически.
  Для main-потока используйте `Atomics.waitAsync`.
- `Atomics.waitAsync` возвращает `{async, value}`: при `async=false` значение
  `value` — строка `'not-equal'`/`'timed-out'`, при `async=true` — Promise,
  который резолвится в `'ok'`/`'timed-out'`. Движок завершает его в
  `DrainMicrotasks`; host обязан крутить `ProcessDeferred`/`Evaluate`.
- `Atomics.notify` на не-shared ArrayBuffer возвращает `0`; для shared view
  будит до `count` waiters (по умолчанию — всех).
- SAB — shared backing store: structured clone в `TJSWorker` передаёт ссылку
  на store, а не копию байтов. Передача SAB в transfer list запрещена.
- `SharedArrayBuffer.slice` создаёт новый SAB-копию через
  `constructor[Symbol.species]` (по умолчанию `SharedArrayBuffer`), проверяет
  shared-тип, identity и достаточную длину результата. Для growable SAB
  доступны `grow(newLength)`, `maxByteLength`, `growable`; auto-length
  typed arrays/DataView отслеживают длину, Atomics работает после роста.

Управление блокирующим `Atomics.wait` задаётся свойством:

```pascal
property AtomicsWaitAllowed: Boolean; // default False на main/host-потоке
```

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    E.Evaluate(
      'var sab = new SharedArrayBuffer(4);' +
      'var view = new Int32Array(sab);' +
      'Atomics.store(view, 0, 0); 1;', 'wait-policy.js');

    // На обычном UI/main-потоке оставляем False: Atomics.wait бросит
    // TypeError, а event loop не будет заблокирован.
    E.AtomicsWaitAllowed := False;
    try
      E.Evaluate('Atomics.wait(view, 0, 1, 10);', 'wait-main.js');
    except
      on Ex: EJSThrow do
        WriteLn('main thread: ', Ex.Value.ToString);
    end;

    // Только если этот TJSEngine действительно работает на выделенном
    // worker-потоке, можно разрешить блокирующий wait. TJSWorker включает
    // это автоматически; ручное включение нужно лишь для собственного
    // host-потока.
    E.AtomicsWaitAllowed := True;
    V := E.Evaluate(
      'var started = Date.now();' +
      'var result = Atomics.wait(view, 0, 1, 10);' + // ожидание до timeout
      'result + ":" + (Date.now() - started >= 0);',
      'wait-worker.js');
    WriteLn(V.ToString);
  finally
    E.Free;
  end;
end;
```

## 7.4. String.prototype.normalize

`normalize` поддерживает NFC/NFD/NFKC/NFKD (по умолчанию NFC) на
generated-таблицах Unicode 15.0.0. Hangul обрабатывается алгоритмически.

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    V := E.Evaluate(
      '"e\\u0301".normalize("NFC").charCodeAt(0).toString(16);',
      'normalize.js');
    if V.ToString <> 'e9' then
      raise Exception.Create('NFC mismatch');

    V := E.Evaluate(
      '"\\u00e9".normalize("NFD").length;', 'normalize-nfd.js');
    if V.NumberValue <> 2 then
      raise Exception.Create('NFD mismatch');
  finally
    E.Free;
  end;
end;
```

- Неверная форма даёт `RangeError`; Symbol в `form`/`this` — `TypeError`.
- Таблицы сгенерированы скриптом `scripts/gen_unicode_normalize.py`; для
  Unicode 15.1 их нужно перегенерировать.

## 7.5. Intl (практическое подмножество + расширенный stub API)

Поддерживаются `Intl.getCanonicalLocales`, `Intl.NumberFormat`,
`Intl.DateTimeFormat`, `Intl.Collator`, `Intl.PluralRules`, а также
расширенный stub-совместимый API `Intl.Locale`, `Intl.RelativeTimeFormat`,
`Intl.ListFormat`, `Intl.DisplayNames`, `Intl.Segmenter` (с итерируемым
`Segments` и `containing`), `Intl.DurationFormat` (staging),
`Intl.supportedValuesOf`, `Intl.__corvusStub`, `PluralRules.selectRange`,
расширения `NumberFormat` (`notation`/`compact`/`unit`/`currencySign`/
`minimumSignificantDigits`/`maximumSignificantDigits`/`formatRange*`) и
`DateTimeFormat` (`dateStyle`/`timeStyle`/`fractionalSecondDigits`/`weekday`/
`era`/2-digit year/`formatRange*`). Встроенный набор
данных — CLDR 44/Unicode 15.1 (ICU 74.2) для `en-US`, `ru-RU`, `de-DE`,
`fr-FR`, `tr-TR`, `be-BY` (≤ 4 MiB, read-only Pascal-таблицы `jsintldata.pas`).
`format`/`compare` — traced bound-функции, поэтому их можно сохранять в
JS-переменной. JSON/программные локали поддерживают plural-правила (операнды `n/i/v/w/f/t/c/e`, `in`/`within`/`not in`/
`not within`) и collation-метаданные (алфавит, дефолты `caseFirst`/`numeric`),
а `NumberFormat` поддерживает `currencyDisplay:"name"` (one/few/many/other с учётом
видимых дробных разрядов и plural-метаданных локали). Новые классы
используют английские данные (`jsintldata`), набор локалей остаётся шесть,
`Intl.Segmenter` упрощён, `Locale.maximize/minimize` возвращают `self`;
локальных тестов `tests/` на новые классы пока нет.

Полный CLDR в план не входит: фиксированного набора достаточно, а параметры
конкретной локали можно задать программно (`RegisterIntlLocale`), загрузить
из JSON (`LoadIntlLocale`/`RegisterIntlLocaleJSON`) или выбрать локаль по
умолчанию для экземпляра (`IntlDefaultLocale`). Это per-engine состояние,
без глобального реестра и фоновых потоков.

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    V := E.Evaluate(
      'new Intl.NumberFormat("en-US").format(1234567.89);',
      'intl-number.js');
    if V.ToString <> '1,234,567.89' then
      raise Exception.Create('NumberFormat mismatch');

    V := E.Evaluate(
      'new Intl.NumberFormat("en-US", {style:"percent"}).format(0.42);',
      'intl-percent.js');
    if V.ToString <> '42%' then
      raise Exception.Create('percent mismatch');

    V := E.Evaluate(
      'new Intl.NumberFormat("en-US", {' +
      '  style:"currency", currency:"USD"}).format(1234.5);',
      'intl-currency.js');
    if V.ToString <> '$1,234.50' then
      raise Exception.Create('currency mismatch');

    V := E.Evaluate(
      'var d=new Date(Date.UTC(2020,0,2,3,4,5));' +
      'new Intl.DateTimeFormat("en-US", {' +
      '  timeZone:"UTC", year:"numeric", month:"numeric", day:"numeric"' +
      '}).format(d);', 'intl-date.js');
    if V.ToString <> '1/2/2020' then
      raise Exception.Create('DateTimeFormat mismatch');

    V := E.Evaluate(
      'new Intl.Collator("en-US").compare("a", "b") < 0;',
      'intl-collator.js');
    if not V.ToBoolean then
      raise Exception.Create('Collator mismatch');

    V := E.Evaluate(
      'new Intl.PluralRules("en-US").select(1);', 'intl-plural.js');
    if V.ToString <> 'one' then
      raise Exception.Create('PluralRules mismatch');
  finally
    E.Free;
  end;
end;
```

### 7.5.1. Встроенные локали и fallback

| Локаль | Числа | Дата | Процент | Валюта |
|---|---|---|---|---|
| `en-US` | `1,234.5` | `M/D/YYYY` | `42%` | `$1,234.50` |
| `ru-RU` | `1 234,5` (NBSP) | `DD.MM.YYYY` | `42 %` | `1 234,50 ₽` |
| `de-DE` | `1.234,5` | `DD.MM.YYYY` | `42 %` | `1.234,50 €` |
| `fr-FR` | `1 234,5` (NARROW NBSP) | `DD/MM/YYYY` | `42 %` | `1 234,50 €` |
| `tr-TR` | `1.234,5` | `DD.MM.YYYY` | `%42` | `₺1.234,50` |
| `be-BY` | `1 234,5` (NBSP) | `DD.MM.YYYY` | `42 %` | `1 234,50 Br` |

Порядок разрешения локали: точное совпадение → язык (`tr-CY` → `tr-TR`,
`be` → `be-BY`) →
`IntlDefaultLocale` → `en-US`. `IntlDefaultLocale` по умолчанию равен
`en-US`; изменение затрагивает только текущий `TJSEngine`. Неизвестная
локаль при установке `IntlDefaultLocale` отклоняется `EInvalidOp`.
`supportedLocalesOf` по-прежнему проверяет точное наличие локали в наборе
движка.

### 7.5.2. Программное задание параметров локали

`TJSEngine.RegisterIntlLocale` принимает запись `TJSIntlLocaleParams` и
добавляет/заменяет локаль в конкретном движке без JSON-файла. Начинайте с
`DefaultIntlLocaleParams` (значения en-US): строковые поля, оставленные
пустыми, берутся из en-US; булевы поля применяются как заданы, поэтому
`Default(TJSIntlLocaleParams)` без инициализации даст `Hour12=False` и
пустые разделители.

| Поле | Назначение |
|---|---|
| `DecimalSeparator`, `GroupSeparator`, `PercentSign` | разделители и знак процента |
| `PercentSpace`, `PercentBefore` | пробел перед процентом и позиция знака `%` |
| `CurrencyAfter`, `CurrencySpace` | позиция символа валюты и пробел перед ним |
| `DateOrder` | `'MDY'` или `'DMY'` |
| `DateSeparator`, `DateTimeSeparator` | разделители даты и даты/времени |
| `Hour12`, `HourCycle` | 12/24-часовой режим; `HourCycle` — `h11`/`h12`/`h23`/`h24`, пусто — из `Hour12` |
| `AM`, `PM` | обозначения до/после полудня |
| `NumberingSystem` | `latn`/`arab`/`arabext`/`deva`/`beng`/`thai`/`fullwide`; иначе `latn` |
| `Calendar` | `gregory`/`iso8601`; форматирование всегда григорианское |
| `CurrencyUSD/EUR/RUB/GBP/JPY/TRY/BYN` | символы семи поддерживаемых валют |
| `PluralCardinal`, `PluralOrdinal` | условия CLDR-подобных plural-правил для категорий `zero`/`one`/`two`/`few`/`many`/`other` (операнды `n/i/v/w/f/t/c/e`, `in`/`within`/`not in`/`not within`); пустое условие — встроенный fallback/en-US. Некорректный синтаксис даёт `RangeError`, локаль не регистрируется |
| `CollationOrder`, `CollationCaseFirst`, `CollationNumeric` | алфавит сортировки (строка символов), дефолт `caseFirst` (`false`/`upper`/`lower`) и дефолт `numeric` для `Collator`; пустой `CollationOrder` — root/en fallback |

```pascal
function DefaultIntlLocaleParams: TJSIntlLocaleParams;
procedure TJSEngine.RegisterIntlLocale(const ALocale: UnicodeString;
  const AParams: TJSIntlLocaleParams);
// Чтение/запись локальной локали по умолчанию для этого экземпляра.
property TJSEngine.IntlDefaultLocale: UnicodeString;
// чтение/запись через GetIntlDefaultLocale / SetIntlDefaultLocale
```

```pascal
var
  E: TJSEngine;
  P: TJSIntlLocaleParams;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // 1. Берём en-US значения за основу, чтобы задать только отличия.
    P := DefaultIntlLocaleParams;

    // 2. Итальянские разделители и позиция процента/валюты.
    P.DecimalSeparator := ',';
    P.GroupSeparator := '.';
    P.PercentSign := '%';
    P.PercentBefore := True;       // 42% → %42
    P.PercentSpace := False;
    P.CurrencyAfter := True;       // 1.234,50 EUR
    P.CurrencySpace := True;
    P.CurrencyEUR := 'EUR';

    // 3. Дата DD.MM.YYYY и 24-часовое время.
    P.DateOrder := 'DMY';
    P.DateSeparator := '.';
    P.DateTimeSeparator := ' ';
    P.Hour12 := False;
    P.HourCycle := 'h23';

    // 4. Регистрируем локаль только в этом экземпляре движка.
    E.RegisterIntlLocale('it-IT', P);

    // 5. Делаем её локалью по умолчанию: вызовы без locale используют её.
    E.IntlDefaultLocale := 'it-IT';
    V := E.Evaluate('new Intl.NumberFormat().format(1234.5);',
      'intl-programmatic-number.js');
    // V.ToString = '1.234,5'

    V := E.Evaluate(
      'new Intl.NumberFormat(undefined, {style:"percent"}).format(0.42);',
      'intl-programmatic-percent.js');
    // V.ToString = '%42'

    V := E.Evaluate(
      'new Intl.DateTimeFormat({timeZone:"UTC", year:"numeric",' +
      ' month:"numeric", day:"numeric"}).' +
      'format(new Date(Date.UTC(2020,0,2)));',
      'intl-programmatic-date.js');
    // V.ToString = '02.01.2020'

    // 6. Встроенные tr-TR и be-BY можно выбрать без регистрации.
    E.IntlDefaultLocale := 'tr';
    // E.IntlDefaultLocale теперь 'tr-TR'
    E.IntlDefaultLocale := 'be';
    // E.IntlDefaultLocale теперь 'be-BY'

    // 7. Неизвестную локаль нельзя назначить локалью по умолчанию.
    try
      E.IntlDefaultLocale := 'xx-YY';
    except
      on EInvalidOp do
        ; // ожидаемая ошибка: локаль не зарегистрирована
    end;
  finally
    E.Free;
  end;
end;
```

### 7.5.3. JS-опции Intl

Опции передаются вторым аргументом конструктора (или единственным
объектом, если локаль опущена) и отражаются в `resolvedOptions()`.
Неподдерживаемые значения откатываются к безопасному значению по умолчанию.

```js
// NumberFormat: система счисления (цифры), стиль и позиция валюты,
// знак и группировка. numberingSystem меняет только цифры, разделители
// остаются от локали.
var nf = new Intl.NumberFormat('en-US', {numberingSystem: 'arab'});
print(nf.format(1234.5)); // ١,٢٣٤.٥
print(JSON.stringify(nf.formatToParts(12.5)));
// [{"type":"integer","value":"١٢"},{"type":"decimal","value":"."},
//  {"type":"integer","value":"٥"}]

// currencyDisplay: symbol (по умолчанию), code, narrowSymbol, name.
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'code'
}).format(1234.5)); // USD 1,234.50
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'narrowSymbol'
}).format(1234.5)); // $1,234.50
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'name'
}).format(1)); // 1.00 US dollars
print(new Intl.NumberFormat('en-US', {
  style: 'currency', currency: 'USD', currencyDisplay: 'name',
  minimumFractionDigits: 0, maximumFractionDigits: 0
}).format(1)); // 1 US dollar

// signDisplay: auto, always, never, exceptZero.
print(new Intl.NumberFormat('en-US', {signDisplay: 'always'}).format(12.5));
// +12.5
print(new Intl.NumberFormat('en-US', {signDisplay: 'never'}).format(-12.5));
// 12.5
print(new Intl.NumberFormat('en-US', {signDisplay: 'exceptZero'}).format(0));
// 0

// DateTimeFormat: timeZone (UTC без учёта регистра или локальный),
// calendar (gregory/iso8601), hour12 и hourCycle (h11/h12/h23/h24).
var d0 = new Date(Date.UTC(2020, 0, 2, 0, 4, 5));
var d3 = new Date(Date.UTC(2020, 0, 2, 3, 4, 5));
function dt(d, hc) {
  return new Intl.DateTimeFormat('en-US', {
    timeZone: 'UTC', hour: 'numeric', minute: 'numeric', hourCycle: hc
  }).format(d);
}
print(dt(d0, 'h11'), dt(d3, 'h11')); // 0:04 AM 3:04 AM
print(dt(d0, 'h12'), dt(d3, 'h12')); // 12:04 AM 3:04 AM
print(dt(d0, 'h23'), dt(d3, 'h23')); // 00:04 03:04
print(dt(d0, 'h24'), dt(d3, 'h24')); // 24:04 03:04
print(new Intl.DateTimeFormat('en-US', {
  timeZone: 'UTC', hour: 'numeric', minute: 'numeric',
  hourCycle: 'h23', hour12: true
}).format(d3)); // 3:04 AM — hour12 имеет приоритет

// Collator: numeric включает естественный порядок чисел,
// sensitivity — base/accent/variant, caseFirst — false/upper/lower.
// Для JSON/программных локалей с metadata алфавит/дефолты caseFirst и
// numeric берутся из метаданных; встроенные локали без metadata используют
// root/en fallback, а явные опции его переопределяют.
var col = new Intl.Collator('en-US', {numeric: true});
print(col.compare('a2', 'a10') < 0); // true
print(new Intl.Collator('en-US', {caseFirst: 'lower'}).compare('a', 'A') < 0);
// true
print(JSON.stringify(new Intl.Collator('en-US', {
  usage: 'search', numeric: true, caseFirst: 'upper', collation: 'default'
}).resolvedOptions()));

// PluralRules: type cardinal/ordinal и min/max digits сохраняются
// в resolvedOptions(); правила категорий — для встроенных локалей и
// JSON/программных локалей с metadata; видимые дробные разряды влияют на
// категорию (например, minFractionDigits:2 делает 1 → other); без правил
// используется en-US cardinal.
print(JSON.stringify(new Intl.PluralRules('en-US', {
  type: 'ordinal', minimumIntegerDigits: 2,
  minimumFractionDigits: 1, maximumFractionDigits: 2
}).resolvedOptions()));
```

Ограничения опций: `numberingSystem` поддерживает только перечисленные
системы цифр; `currencyDisplay:"name"` реализован для семи валют и
встроенных локалей (для неизвестных имён — en-US-строка того же кода валюты);
`calendar` влияет на `resolvedOptions`, но форматирование даты всегда
григорианское; `timeZone` поддерживает `UTC` и локальное время (базы IANA
timezone нет); `collation` сохраняется в `resolvedOptions`; для встроенных
локалей сортировка использует root/en fallback (или metadata-алфавит из
программных/JSON-параметров); plural-правила поддерживают практическое
CLDR-подмножество условий; полный набор данных/локальных опций вне
подмножества, а расширенный stub API описан в начале §7.5 (`Segmenter`
упрощён, `Locale.maximize/minimize` возвращают `self`, новые форматтеры —
en-US-данные).

### 7.5.4. Загрузка дополнительных Intl-локалей из JSON

Встроенный набор — `en-US`/`ru-RU`/`de-DE`/`fr-FR`/`tr-TR`/`be-BY`. Для загрузки
внешней локали из UTF-8 JSON-файла в конкретный engine (удобно для
локализации из ресурсов/конфигурации; программный аналог — `RegisterIntlLocale`):

```pascal
E.LoadIntlLocale('locales/it-IT.json');
// или передать JSON строкой:
E.RegisterIntlLocaleJSON(JsonText);
```

Загруженная локаль сразу видна в `Intl.*`, `supportedLocalesOf` и
`resolvedOptions().locale` этого engine и не влияет на другие экземпляры.
Локаль по умолчанию задаётся отдельно: `E.IntlDefaultLocale := 'it-IT'`.

```json
{
  "locale": "it-IT",
  "numberingSystem": "latn",
  "calendar": "gregory",
  "number": {
    "decimal": ",", "group": ".", "percent": "%",
    "percentSpace": false, "percentBefore": true,
    "currencyAfter": true, "currencySpace": true
  },
  "date": {
    "order": "DMY", "dateSeparator": ".", "dateTimeSeparator": " ",
    "hour12": false, "hourCycle": "h23", "am": "AM", "pm": "PM"
  },
  "currencies": { "EUR": "€", "USD": "$" },
  "plural": {
    "cardinal": {
      "one": "n = 1",
      "few": "n % 10 in 2..4 and n % 100 not in 12..14"
    },
    "ordinal": { "one": "n % 10 = 1 and n % 100 != 11" }
  },
  "collation": {
    "order": "zyxwvutsrqponmlkjihgfedcba",
    "caseFirst": "lower",
    "numeric": true
  }
}
```

- `number`/`date`/`currencies`/`plural`/`collation` необязательны;
  отсутствующие поля берутся из en-US. Для булевых полей отсутствие означает
  en-US default; чтобы получить `percentBefore`/`hour12:false`, задайте поле
  явно.
- Поддерживаемые `currencies` в JSON: USD/EUR/RUB/GBP/JPY/TRY/BYN; для остальных
  используется код.
- `numberingSystem` и `calendar` — необязательные поля верхнего уровня;
  допустимые значения те же, что у JS-опций и `TJSIntlLocaleParams`.
- `plural` принимает `cardinal`/`ordinal` с категориями
  `zero`/`one`/`two`/`few`/`many`/`other`; условия используют операнды
  `n/i/v/w/f/t/c/e` и операторы `=`, `!=`, `%`, `in`, `not in`, `within`,
  `not within`, `and`/`or`. Некорректное условие даёт JS `RangeError`, локаль
  не регистрируется. Локаль без правил использует встроенный/en-US fallback.
- `collation` можно задать строкой алфавита (`"collation": "zyx..."`) или
  объектом `order`/`caseFirst`/`numeric` (также поддерживается алиас
  `collationOrder` верхнего уровня). Пустой `order` означает root/en
  fallback; metadata служит дефолтом для `Collator`, если JS-опция не задана.
- PluralRules для загруженной локали без правил использует en-US cardinal;
  Collator без `collation.order` — root/en fallback.
- Файлы читает host по явному пути; автоматического сканирования каталогов,
  загрузки из сети и глобального реестра нет. Ошибки чтения/JSON
  пробрасываются вызывающему.

## 8. Очередь отложенных вызовов и timers

Очередь per-engine; движок не запускает фоновые потоки. Хост сам вызывает
`ProcessDeferred` в своём event loop, когда движок свободен.

```pascal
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

property DeferredCount: Integer;
property DeferredErrorCount: Int64;
```

- Callback должен быть функцией; аргументы копируются в запись.
- `PostCall`/`SetTimeout` являются GC-корнями до выполнения/отмены.
- `ProcessDeferred` выполняет только готовые вызовы. `ANowMs >= 0` подставляет
  виртуальное время для тестов; `NextDeferredDueMs` возвращает абсолютный срок
  ближайшего timer-а или -1.
- `ClearDeferred` снимает queued timer или отменяет текущий interval.
- Callback-ошибка не ломает очередь, если `AStopOnError = False`; текст
  пишется в `LastError`, счётчик — в `DeferredErrorCount`.
- `this` для `SetTimeout`/`SetInterval` сейчас `undefined` (в non-strict
  callback получает глобальный объект).
- Установлены глобальные JS-функции `setTimeout(callback, delay, ...args)`,
  `setInterval(...)`, `clearTimeout(token)`, `clearInterval(token)`; token —
  число. Как и Pascal API, они срабатывают только через `ProcessDeferred`.
- `Promise`/`queueMicrotask` используют отдельную per-engine очередь
  микрозадач. Движок опустошает её автоматически в конце
  `Evaluate`/`ExecuteFile` и после callback-ов `ProcessDeferred`; host не
  обязан её прокручивать. Таймеры при этом по-прежнему требуют
  `ProcessDeferred`.
- Порядок на idle-границе: sync JS → микрозадачи Promise/`queueMicrotask` →
  проверка unhandled rejections → cleanup `FinalizationRegistry` (может
  поставить новые микрозадачи, поэтому цикл дренируется до устойчивого
  состояния). Фоновых потоков в ядре нет.
- `ProcessDeferred` разрешён только в idle-состоянии: запрещён при паузе
  отладчика, активных VM-фреймах, активном нативном вызове или активном
  исключении (будет `EInvalidOp('ProcessDeferred: ...')`).
- Ошибка callback-а: при `AStopOnError=False` ошибка сохраняется в
  `LastError`, счётчик `DeferredErrorCount` растёт, очередь продолжается;
  при `AStopOnError=True` обработка останавливается на этой ошибке.
  `EJSBudgetExceeded` пробрасывается хосту (это не «обычная» ошибка callback-а).
- `PostMessage(callback, data)` эквивалентен отложенному вызову с одним
  аргументом `data`; возвращает token для `ClearDeferred`.
- **Cross-thread:** `PostCall`/`PostMessage` можно вызывать из
  другого потока после того, как callback/this/args созданы и защищены
  (`Protect`) в потоке движка, а переданный `TJSValueList` больше не
  изменяется. Очередь защищена критической секцией; остальные методы
  `TJSEngine` (`Evaluate`, `ProcessDeferred`, отладчик, события) по-прежнему
  должны вызываться только из потока-владельца движка.

Пример: Promise/queueMicrotask/timer с точки зрения хоста:

```pascal
var
  E: TJSEngine;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  try
    // queueMicrotask и Promise-реакции ставятся в очередь микрозадач движка.
    // Evaluate сам опустошает микрозадачи перед возвратом, поэтому результат
    // уже виден без отдельного вызова ProcessDeferred.
    V := E.Evaluate(
      'var log = [];' +
      'queueMicrotask(function(){ log.push("micro"); });' +
      'Promise.resolve("p").then(function(v){ log.push(v); });' +
      'log.push("sync");' +
      'log.join(",")', 'microtasks.js');
    // Сначала выполнился синхронный JS, затем микрозадачи в порядке очереди.
    WriteLn(V.ToString); // sync,micro,p

    // Таймеры — это не микрозадачи: callback попадёт в deferred-очередь.
    // Его нужно выполнить явно через ProcessDeferred.
    E.Evaluate(
      'var fired = false;' +
      'setTimeout(function(){ fired = true; }, 0);',
      'timer.js');
    WriteLn(E.Evaluate('fired', 'timer.js').ToBoolean); // FALSE, ещё не прокрутили host loop

    // Передаём "текущее время" явно, чтобы пример был детерминированным.
    // В реальном приложении передавайте HostClockMs (Unix epoch ms).
    E.ProcessDeferred(0, False, 1000);
    WriteLn(E.Evaluate('fired', 'timer.js').ToBoolean); // TRUE
  finally
    E.Free;
  end;
end;
```

Пример Pascal API `PostCall`/`PostMessage`/`SetTimeout`/`SetInterval` с
отменой и статистикой очереди:

```pascal
type
  TDeferredHost = class
  public
    Engine: TJSEngine;
    Hits: Integer;
    function OnDeferred(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  end;

function TDeferredHost.OnDeferred(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Inc(Hits);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    WriteLn('deferred arg: ', AArgs.ValueAt(0).ToString);
  // Возврат канонического undefined, а не nil: nil в callback-е тоже
  // означает undefined, но UndefinedValue делает намерение явным.
  Result := Engine.UndefinedValue;
end;

var
  E: TJSEngine;
  Host: TDeferredHost;
  Args: TJSValueList;
  CallToken, TimerToken, IntervalToken: Int64;
  NowMs: Int64;
begin
  E := TJSEngine.Create;
  Host := TDeferredHost.Create;
  try
    Host.Engine := E;

    // Регистрируем JS- и host-функции, которые будут вызваны позже.
    E.Evaluate('function onDeferred(v) { print("js deferred:" + v); }',
      'deferred.js');
    E.RegisterFunction('__hostDeferred', @Host.OnDeferred);

    // PostCall: немедленный вызов с произвольным this и списком аргументов.
    Args := TJSValueList.Create;
    try
      Args.AddValue(E.NewNumber(1));
      CallToken := E.PostCall(E.GetGlobal('__hostDeferred'),
        E.UndefinedValue, Args);
    finally
      Args.Free; // запись очереди уже скопировала аргументы
    end;

    // PostMessage: удобная форма с одним аргументом data.
    E.PostMessage(E.GetGlobal('__hostDeferred'), E.NewNumber(2));

    // SetTimeout/SetInterval ставят timer-ы; токены нужны для отмены.
    TimerToken := E.SetTimeout(E.GetGlobal('onDeferred'), 10, nil);
    IntervalToken := E.SetInterval(E.GetGlobal('onDeferred'), 5, nil);

    // Выполняем готовые записи. Явное NowMs делает пример детерминированным;
    // в реальном цикле передавайте текущее время хоста. Абсолютный срок
    // ближайшей записи возвращает NextDeferredDueMs.
    NowMs := E.NextDeferredDueMs;
    if NowMs >= 0 then
      E.ProcessDeferred(0, False, NowMs);
    WriteLn('queue: ', E.DeferredCount,
      ' errors: ', E.DeferredErrorCount,
      ' host hits: ', Host.Hits);

    // Снимаем ещё не выполненные timer/interval по токенам.
    if not E.ClearDeferred(TimerToken) then
      WriteLn('timer already fired');
    if not E.ClearDeferred(IntervalToken) then
      WriteLn('interval already fired');

    // После ClearDeferred очередь пуста; DeferredCount не включает
    // выполненные/отменённые записи.
    WriteLn('queue after clear: ', E.DeferredCount);
  finally
    Host.Free;
    E.Free;
  end;
end;
```

Схема host event loop (время хоста в мс Unix epoch передаётся явно):

```pascal
// HostClockMs — функция хоста: текущее время в мс Unix epoch.
while True do
begin
  HostNowMs := HostClockMs;
  Due := E.NextDeferredDueMs;
  if Due < 0 then
    Break;
  if Due > HostNowMs then
  begin
    Sleep(Due - HostNowMs);
    // После Sleep время изменилось: иначе дозревший timer ждал бы
    // следующую итерацию event loop.
    HostNowMs := HostClockMs;
  end;
  E.ProcessDeferred(0, False, HostNowMs);
end;
```

`ProcessDeferred` выполняет только готовые записи; при `AStopOnError = False`
ошибка одного callback-а не останавливает остальные. В реальном приложении
цикл также обрабатывает внешние события и условие остановки.

## 8.1. Бюджеты исполнения и отмена

`Evaluate`/`ExecuteFile`/`ProcessDeferred`/`DebugEvaluate` синхронны. Для
защиты UI-потока от `while(true){}` и тяжёлых скриптов задаются бюджеты:

```pascal
type
  EJSBudgetExceeded = class(Exception);

property StepLimit: Int64;      // инструкций VM на один top-level запуск, 0 = без лимита
property EvalBudget: Int64;     // алиас StepLimit для совместимости с хостами
property TimeLimitMs: Int64;    // миллисекунд на один top-level запуск, 0 = без лимита
property ExecutionCancelled: Boolean; // только чтение
procedure RequestCancel;        // можно вызывать из другого потока
procedure ResetCancel;
```

- Бюджет начинается заново для каждого top-level `Evaluate`/`ExecuteFile`/
  `ProcessDeferred`/`DebugEvaluate`; вложенные функции/eval делят его.
- Проверки выполняются в safe points VM: инструкции, обратные переходы,
  вызовы/конструкторы. При превышении StepLimit/TimeLimit или установленном
  Cancel выбрасывается `EJSBudgetExceeded`; JS `catch` его не перехватывает.
- `RequestCancel` — атомарный асинхронный флаг: UI/другой поток может
  выставить его во время исполнения. Исполняющий поток получит
  `EJSBudgetExceeded('execution cancelled')` на ближайшем safe point.
  Флаг липкий: он остаётся установленным, пока хост не вызовет `ResetCancel`.
  Следующий top-level запуск тоже остановится на safe point, если флаг не
  сброшен.
- `ProcessDeferred` начинает budget для каждого callback и проверяет его на
  safe points; при `EJSBudgetExceeded` исключение пробрасывается хосту,
  текущая запись уже снята из очереди, остальные записи остаются в очереди.
- Бюджет — не замена event loop: долгий скрипт всё равно занимает поток, пока
  не сработает лимит. Для UI рекомендуется отдельный поток или малый
  TimeLimitMs; `TJSEngineRunner` (§8.5) инкапсулирует запуск в отдельном
  потоке вместе с `Cancel`/`Pause`.

#### Сводка лимитов

| Лимит | По умолчанию | Что считается | Когда проверяется | Ошибка/сигнал | После ошибки |
|---|---:|---|---|---|---|
| `StepLimit` / `EvalBudget` | 0 (без лимита) | счётчик инструкций VM за top-level запуск | safe points: инструкции, обратные переходы, вызовы/конструкторы | `EJSBudgetExceeded` (не ловится JS) | выполнение прервано; движок пригоден для следующего запуска |
| `TimeLimitMs` | 0 (без лимита) | wall-clock миллисекунды от начала top-level запуска | периодически на safe points (не на каждой инструкции) | `EJSBudgetExceeded` | как выше; поток был занят до срабатывания |
| `RequestCancel` / `ExecutionCancelled` | false | внешний флаг отмены | ближайший safe point | `EJSBudgetExceeded('execution cancelled')` | флаг липкий до `ResetCancel` |
| `MemoryLimit` | 0 (без лимита) | приблизительный JS-heap: значения, строки, env, bindings, свойства, dense-слоты Array | при учёте/выделении | `EJSMemoryLimitExceeded` (не ловится JS) | снять/увеличить лимит, `CollectGarbage`, затем новый запуск |
| `RegExpStackLimit` / `RegExpStepLimit` | 1000000 / 100000000 | кадры+точки возврата / шаги матчера за один `ExecAt` | в explicit-stack/backtracking/fallback путях RegExp | `EJSThrow` с `RangeError('regular expression too complex')` (ловится JS) | ошибка только текущего match/exec; движок жив |

Примечания: bytecode, host-аллокации и накладные расходы RTL не входят в
`MemoryLimit`; tagged Pike VM для backref-free/lookaround-free/non-Unicode
паттернов работает без step/stack-бюджета RegExp (O(m*n) время, O(m) память).

Пример:

```pascal
var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    // Ограничиваем число VM-инструкций для одного top-level запуска.
    // 0 означает "без лимита".
    E.StepLimit := 1000;
    WriteLn('eval budget alias: ', E.EvalBudget); // EvalBudget читает/пишет StepLimit
    try
      // Бесконечный цикл остановится на ближайшем safe point VM.
      E.Evaluate('while (true) {}', 'budget.js');
    except
      on Ex: EJSBudgetExceeded do
        // JS catch это не перехватит; исключение приходит хосту.
        WriteLn('budget: ', Ex.Message);
    end;

    // Лимит по wall-clock времени (миллисекунды). Полезен для UI-сценариев,
    // но не заменяет worker-поток: поток всё равно занят до срабатывания лимита.
    E.StepLimit := 0;
    E.TimeLimitMs := 10;
    try
      E.Evaluate('while (true) {}', 'time-budget.js');
    except
      on Ex: EJSBudgetExceeded do
        WriteLn('time budget hit');
    end;

    // Асинхронная отмена: флаг можно выставить из другого потока.
    // После отмены обязательно сбросьте флаг перед следующим запуском.
    E.TimeLimitMs := 0;
    E.RequestCancel;
    WriteLn('cancelled flag: ', E.ExecutionCancelled); // True до ResetCancel
    try
      E.Evaluate('1 + 1', 'cancel.js'); // проверка сработает на safe point
    except
      on Ex: EJSBudgetExceeded do
        WriteLn('cancelled');
    end;
    E.ResetCancel;
    WriteLn(E.Evaluate('2 + 2', 'after-cancel.js').ToNumber); // 4
  finally
    E.Free;
  end;
end;
```

### 8.1.1. Лимиты RegExp

Per-engine лимиты сложности сопоставления RegExp (без глобального состояния):

```pascal
property RegExpStackLimit: Int64; // кадры+точки возврата на один ExecAt, 0 = без лимита
property RegExpStepLimit: Int64;  // шаги матчера на один ExecAt, 0 = без лимита
```

- Значения хранятся в `TJSHeap` и читаются каждым `TJSRegExp` при создании;
  по умолчанию `RegExpStackLimit = 1000000`, `RegExpStepLimit = 100000000`.
- Счётчики сбрасываются на каждый вызов `ExecAt` (в циклах `g`/`matchAll`
  каждый шаг получает собственный бюджет).
- Explicit-stack backtracking VM с undo-log и мемоизацией не растит нативный
  стек с длиной subject; типовые ветвящиеся backref-free кванторы
  (`(a|aa)*`, `b*b+`) считаются полиномиально и завершаются без ошибки.
- Превышение лимита (на NP-трудном фрагменте с backreferences и в
  fallback-случаях, включая очень большие backref-free ветвления вне Pike VM)
  выбрасывает `EJSThrow` с `RangeError: regular expression too complex` — это
  перехватываемое исключение JavaScript, а не падение процесса/SIGSEGV
  (поведение V8/JSC/PCRE2).
- Tagged Pike VM обслуживает backref-free/lookaround-free/non-Unicode
  паттерны без квантификаторов над nullable-телом: время O(m·n), память
  O(m), без бюджета. Для Unicode, lookaround, backrefs и nullable-quant
  используется explicit-stack VM; NP-трудные backref-фрагменты по-прежнему
  дают перехватываемый `RangeError`.

### 8.1.2. Лимит памяти

```pascal
type
  EJSMemoryLimitExceeded = class(Exception);

property MemoryLimit: Int64;  // приблизительный лимит JS-heap в байтах, 0 = без лимита
property MemoryUsed: Int64;   // текущее учтённое потребление
property PeakMemory: Int64;   // пик учтённого потребления
```

- Учитываются значения, строки, env, bindings, свойства объектов и dense-слоты
  Array. Байт-код, host-аллокации и накладные расходы RTL не входят; лимит
  приблизительный, но не позволяет скрипту бесконечно наращивать JS-heap.
- При превышении выбрасывается `EJSMemoryLimitExceeded`; JS `catch` его не
  перехватывает. Host может поймать исключение, освободить ссылки и вызвать
  `CollectGarbage`.
- `MemoryLimit` задаётся до запуска тяжёлого сценария. После исключения
  рекомендуется `MemoryLimit := 0` или увеличить лимит, затем `CollectGarbage`
  и `Evaluate` снова.
- Лимит per-engine; несколько `TJSEngine` не делят счётчик.

Пример:

```pascal
var
  E: TJSEngine;
begin
  E := TJSEngine.Create;
  try
    // Жёстко ограничиваем approximate JS-heap.
    // 1 МБ достаточно для небольшого скрипта, но быстро исчерпывается массивом.
    E.MemoryLimit := 1024 * 1024;

    try
      E.Evaluate(
        'var a = [];' +
        'while (true) { a.push(new Array(1000).fill("x")); }',
        'oom.js');
    except
      on Ex: EJSMemoryLimitExceeded do
      begin
        // Снимаем лимит и собираем мусор, чтобы движок остался пригодным
        // для диагностики и следующих запусков.
        E.MemoryLimit := 0;
        WriteLn('memory limit hit: ', Ex.Message);
        WriteLn('peak used: ', E.PeakMemory);
        E.CollectGarbage;
      end;
    end;

    // Движок работает после recover: лимит снят, мусор собран.
    WriteLn(E.Evaluate('1 + 1', 'after-oom.js').ToNumber); // 2
  finally
    E.Free;
  end;
end;
```

## 8.2. Хост-события → JavaScript

```pascal
function RegisterEventHandler(const AName: UnicodeString;
  const ACallback: TJSValue): Int64;
function UnregisterEventHandler(AToken: Int64): Boolean;
function EmitEvent(const AName: UnicodeString;
  AArgs: TJSValueList = nil): Integer;
procedure ClearEventHandlers;
property EventHandlerCount: Integer;
```

- `RegisterEventHandler` подписывает JS-функцию на именованное событие.
  Callback — GC-корень до `UnregisterEventHandler`/`ClearEventHandlers`.
- `EmitEvent` синхронно вызывает подписчиков, зарегистрированных на момент
  входа; `this` = `undefined`, аргументы передаются как есть. Возвращает число
  вызовов.
- `EmitEvent` разрешён только в idle-состоянии (не в нативном callback,
  не на паузе отладчика). Повторный/reentrant emit запрещён.
- Ошибка callback-а или превышение бюджета пробрасывается хосту; бюджет
  применяется ко всему `EmitEvent`.
- `UnregisterEventHandler`/`ClearEventHandlers` влияют на последующие emit;
  уже начатый emit использует зафиксированный набор подписчиков.

Пример:

```pascal
var
  E: TJSEngine;
  Token: Int64;
  Args: TJSValueList;
begin
  E := TJSEngine.Create;
  try
    // Регистрируем JS-обработчик. JS-код подписывается на событие "tick".
    // Обработчик получает аргументы EmitEvent в том же порядке.
    E.Evaluate(
      'var ticks = [];' +
      'function onTick(value) { ticks.push(value); }',
      'events.js');

    // Передаём саму JS-функцию как callback. Callback становится GC-корнем,
    // пока не будет снят UnregisterEventHandler/ClearEventHandlers.
    Token := E.RegisterEventHandler('tick', E.GetGlobal('onTick'));

    // Готовим список аргументов для одного emit. TJSValueList владеет хост,
    // но значения внутри должны относиться к этому же движку.
    Args := TJSValueList.Create;
    try
      Args.AddValue(E.NewNumber(1));
      // EmitEvent вызывает подписчиков синхронно, в потоке владельца движка.
      // Возвращает число фактически вызванных обработчиков.
      WriteLn(E.EmitEvent('tick', Args)); // 1
    finally
      Args.Free; // список аргументов больше не нужен после EmitEvent
    end;

    // Можно emit-ить без аргументов.
    E.Evaluate('function onTick0() { ticks.push(0); }', 'events.js');
    E.RegisterEventHandler('tick', E.GetGlobal('onTick0'));
    WriteLn(E.EmitEvent('tick')); // 2 обработчика

    // Снимаем конкретный обработчик по токену.
    if not E.UnregisterEventHandler(Token) then
      raise Exception.Create('handler was not registered');

    // Теперь первый обработчик не вызывается, остаётся только onTick0.
    WriteLn(E.EmitEvent('tick')); // 1
    WriteLn(E.Evaluate('ticks.join(",")', 'events.js').ToString); // 1,0,0,0

    // Полная очистка всех подписок (например, при закрытии документа).
    E.ClearEventHandlers;
    WriteLn(E.EventHandlerCount); // 0
  finally
    E.Free;
  end;
end;
```

### 8.2.1. Необработанные rejection-ы Promise

```pascal
type
  TJSUnhandledRejectionEvent = procedure(AEngine: TJSEngine;
    const AReason: TJSValue) of object;

property OnUnhandledRejection: TJSUnhandledRejectionEvent;
property UnhandledRejectionCount: Int64; // read-only, накопительный счётчик
```

Движок сообщает о rejected Promise, у которого нет обработчика, после drain
микрозадач. `AReason` — заимствованное значение: оно валидно только во время
callback-а; для хранения используйте `Protect`. Полный пример с обработчиком —
§12.5.

## 8.3. Интеграция с приложением

Ниже — практический сценарий встраивания: документ, слои, выделение, события,
таймеры, бюджеты, отмена, GC и закрытие документа. Примеры не обязаны
компилироваться одним куском: это шаблоны, которые нужно адаптировать под
модель приложения.

### 8.3.1. Базовая модель владения

1. **Один `TJSEngine` — один документ/изолированный контекст.** Не
   переиспользуйте один движок для двух документов: глобальные JS-переменные,
   прототипы и таймеры станут общими.
2. **Один движок — один поток.** `Evaluate`, `ProcessDeferred`, отладчик,
   `EmitEvent` и GC вызываются в потоке-владельце. `PostCall`/`PostMessage`
   можно вызывать из другого потока только после `Protect` значений.
3. **Движок не владеет Pascal-объектами.** Владелец — приложение. Перед
   освобождением объекта вызывайте `DetachObject` для его wrapper-а.
4. **`TJSValue` не хранится в Pascal-полях без `Protect`.** Иначе GC может
   освободить значение; включите `DebugValueLifetime`, чтобы ловить такие
   ошибки на этапе разработки.
5. **JS не должен напрямую менять внутренние структуры документа.** Все
   изменения идут через зарегистрированные wrapper-методы, чтобы приложение
   контролировало инварианты, undo/redo и перерисовку.

Рекомендуемая схема:

| Слой | Кто владеет | Комментарий |
|---|---|---|
| Pascal-объект (`TDocument`, `TLayer`) | приложение | движок не освобождает |
| JS-wrapper (`TJSObject`) | GC движка | хост хранит `Protect`-токен, если нужен доступ между вызовами |
| `TJSValue` в Pascal | хост | только под `Protect` или через JS-ссылку |
| `TJSEngine` | документ/сессия | создаётся и освобождается вместе с документом |

### 8.3.2. Минимальный мост Document → JS

```pascal
type
  TLayer = class
  public
    Name: string;
    Visible: Boolean;
    constructor Create(const AName: string);
  end;

  TDocument = class
  public
    Title: string;
    Layers: TList;     // TList хранит TLayer; это не TJSValue
    Selected: TLayer;
    Modified: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  TDocumentAdapter = class
  public
    Engine: TJSEngine;
    function GetTitle(AObject: TObject): TJSValue;
    procedure SetTitle(AObject: TObject; const AValue: TJSValue);
    function LayerCount(AObject: TObject): TJSValue;
    function AddLayer(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function SelectLayer(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
  end;

constructor TLayer.Create(const AName: string);
begin
  inherited Create;
  Name := AName;
  Visible := True;
end;

constructor TDocument.Create;
begin
  inherited Create;
  Layers := TList.Create;
  Title := 'Untitled';
end;

destructor TDocument.Destroy;
var
  I: Integer;
begin
  for I := 0 to Layers.Count - 1 do
    TLayer(Layers[I]).Free;
  Layers.Free;
  inherited Destroy;
end;

function TDocumentAdapter.GetTitle(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDocument(AObject).Title));
end;

procedure TDocumentAdapter.SetTitle(AObject: TObject;
  const AValue: TJSValue);
begin
  TDocument(AObject).Title := AnsiString(AValue.ToString);
  TDocument(AObject).Modified := True;
end;

function TDocumentAdapter.LayerCount(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(TDocument(AObject).Layers.Count);
end;

function TDocumentAdapter.AddLayer(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  D: TDocument;
  L: TLayer;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: addLayer(name)', nil, 0, 0);
  D := TDocument(AObject);
  L := TLayer.Create(AnsiString(AArgs.ValueAt(0).ToString));
  D.Layers.Add(L);
  D.Modified := True;
  // Возвращаем индекс, а не Pascal-указатель: JS-код не должен видеть адрес.
  Result := Engine.NewNumber(D.Layers.Count - 1);
end;

function TDocumentAdapter.SelectLayer(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  D: TDocument;
  Index: Integer;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: selectLayer(index)', nil, 0, 0);
  D := TDocument(AObject);
  Index := Trunc(AArgs.ValueAt(0).ToNumber);
  if (Index < 0) or (Index >= D.Layers.Count) then
    raise EJSThrow.Create('RangeError: layer index', nil, 0, 0);
  D.Selected := TLayer(D.Layers[Index]);
  Result := Engine.NewNumber(Index);
end;
```

Установка моста:

```pascal
var
  Doc: TDocument;
  Adapter: TDocumentAdapter;
  Wrapper: TJSObject;
  WrapperToken: Int64;
begin
  Doc := TDocument.Create;
  Adapter := TDocumentAdapter.Create;
  Adapter.Engine := E;
  try
    Wrapper := E.WrapObject(Doc);
    // token нужен, чтобы хост мог гарантированно дожить до DetachObject/Free.
    WrapperToken := E.Protect(Wrapper);

    E.BindProperty(Wrapper, Doc, 'title',
      @Adapter.GetTitle, @Adapter.SetTitle);
    E.BindProperty(Wrapper, Doc, 'layerCount', @Adapter.LayerCount);
    E.BindMethod(Wrapper, Doc, 'addLayer', @Adapter.AddLayer, 1);
    E.BindMethod(Wrapper, Doc, 'selectLayer', @Adapter.SelectLayer, 1);
    E.SetGlobal('document', Wrapper);

    E.Evaluate(
      'document.title = "Scene";' + #10 +
      'var i = document.addLayer("Background");' + #10 +
      'document.selectLayer(i);' + #10 +
      'document.title + ":" + document.layerCount;', 'document-init');

    E.DetachObject(Wrapper); // только после того, как JS больше не использует wrapper
    E.Unprotect(WrapperToken);
    Doc.Free;
  finally
    Adapter.Free;
    // E.Free — отдельно, когда закрывается документ/сессия.
  end;
end;
```

В этом примере `DocumentAdapter` — долгоживущий объект сессии. Если
adapter освобождается раньше движка, callback-и станут висячими. Храните
adapter и engine вместе в одном объекте сессии.

### 8.3.3. Полный каркас сессии документа

```pascal
type
  TDocumentSession = class
  private
    FEngine: TJSEngine;
    FDocument: TDocument;
    FAdapter: TDocumentAdapter;
    FWrappers: TList;       // TJSObject*, защищены токенами ниже
    FProtectTokens: TList;  // PtrInt
    FTimerTokens: TList;    // Int64 в Pointer
    procedure TrackWrapper(AWrapper: TJSObject);
  public
    constructor Create;
    destructor Destroy; override;
    procedure CloseDocument;
    property Engine: TJSEngine read FEngine;
    property Document: TDocument read FDocument;
  end;

constructor TDocumentSession.Create;
var
  W: TJSObject;
begin
  inherited Create;
  FEngine := TJSEngine.Create;
  FDocument := TDocument.Create;
  FAdapter := TDocumentAdapter.Create;
  FAdapter.Engine := FEngine;
  FWrappers := TList.Create;
  FProtectTokens := TList.Create;
  FTimerTokens := TList.Create;

  W := FEngine.WrapObject(FDocument);
  TrackWrapper(W);
  FEngine.BindProperty(W, FDocument, 'title',
    @FAdapter.GetTitle, @FAdapter.SetTitle);
  FEngine.BindMethod(W, FDocument, 'addLayer', @FAdapter.AddLayer, 1);
  FEngine.BindMethod(W, FDocument, 'selectLayer', @FAdapter.SelectLayer, 1);
  FEngine.SetGlobal('document', W);
end;

procedure TDocumentSession.TrackWrapper(AWrapper: TJSObject);
begin
  FWrappers.Add(Pointer(AWrapper));
  FProtectTokens.Add(Pointer(PtrInt(FEngine.Protect(AWrapper))));
end;

destructor TDocumentSession.Destroy;
begin
  CloseDocument;
  FAdapter.Free;
  FDocument.Free;
  FEngine.Free;
  FTimerTokens.Free;
  FProtectTokens.Free;
  FWrappers.Free;
  inherited Destroy;
end;

procedure TDocumentSession.CloseDocument;
var
  I: Integer;
begin
  // 1. Останавливаем исполнение, если оно ещё идёт в фоновом worker-е.
  FEngine.RequestCancel;

  // 2. Убираем подписки UI → JS.
  FEngine.ClearEventHandlers;

  // 3. Отменяем известные таймеры. Если токены не хранились — просто
  //    уничтожьте движок: очередь освободится вместе с ним.
  for I := 0 to FTimerTokens.Count - 1 do
    FEngine.ClearDeferred(Int64(PtrInt(FTimerTokens[I])));

  // 4. Отцепляем все wrapper-ы; после этого JS-ссылки дают TypeError.
  for I := 0 to FWrappers.Count - 1 do
    FEngine.DetachObject(TJSObject(FWrappers[I]));

  // 5. Снимаем Protect-токены. Только после этого wrapper-ы могут быть
  //    собраны GC; движок всё ещё нужен для Unprotect.
  for I := 0 to FProtectTokens.Count - 1 do
    FEngine.Unprotect(PtrInt(FProtectTokens[I]));
  FWrappers.Clear;
  FProtectTokens.Clear;
end;
```

Порядок важен: нельзя освобождать `TDocument` раньше `DetachObject`.
Нельзя вызывать `Unprotect` после `TJSEngine.Free`.

### 8.3.4. События UI → JavaScript

```pascal
var
  SelectionSub: Int64;
  Args: TJSValueList;
begin
  SelectionSub := E.RegisterEventHandler('selectionChanged',
    E.Evaluate('(function (index, name) {' + #10 +
      '  // this === undefined; аргументы — обычные JS-значения' + #10 +
      '  log("selected " + index + ": " + name);' + #10 +
      '})', 'ui-events'));

  // Вызывается из UI-потока, когда движок свободен.
  Args := TJSValueList.Create;
  try
    Args.AddValue(E.NewNumber(2));
    Args.AddValue(E.NewString('foreground'));
    E.EmitEvent('selectionChanged', Args);
  finally
    Args.Free;
  end;

  E.UnregisterEventHandler(SelectionSub);
end;
```

`EmitEvent` синхронный: не вызывайте его изнутри нативного callback-а или
пока отладчик на паузе. Для асинхронной доставки используйте
`PostCall`/`PostMessage` и `ProcessDeferred`.

### 8.3.5. Event loop и таймеры

```pascal
// Вызывать периодически из UI-цикла (например, из таймера 10–50 мс).
procedure PumpEngine(E: TJSEngine);
var
  NowMs, Due: Int64;
begin
  NowMs := Int64(GetTickCount64);
  Due := E.NextDeferredDueMs;
  if (Due >= 0) and (Due <= NowMs) then
    E.ProcessDeferred(0, False, NowMs)
  else if Due >= 0 then
  begin
    // Не блокируйте UI: просто вернитесь, следующий Pump сработает позже.
    // Sleep(Due - NowMs) допустим только в отдельном event-loop потоке.
  end;
end;
```

Если нужен блокирующий loop:

```pascal
while Running do
begin
  NowMs := Int64(GetTickCount64);
  Due := E.NextDeferredDueMs;
  if Due < 0 then
    Break;
  if Due > NowMs then
  begin
    Sleep(Due - NowMs);
    // После Sleep время изменилось: иначе дозревший timer сработает только
    // на следующей итерации.
    NowMs := Int64(GetTickCount64);
  end;
  E.ProcessDeferred(0, False, NowMs);
end;
```

`ProcessDeferred` выполняет callback-и вне критической секции очереди. Ошибка
одного callback-а не ломает очередь при `AStopOnError=False`; бюджет и отмена
пробрасываются как `EJSBudgetExceeded`.

### 8.3.6. Бюджеты, отмена и worker-поток

```pascal
E.StepLimit := 5000000;   // максимум инструкций VM на top-level запуск
E.TimeLimitMs := 500;     // максимум миллисекунд на top-level запуск
try
  E.Evaluate('while (true) {}', 'budgeted.js');
except
  on Ex: EJSBudgetExceeded do
    Log('script stopped: ' + Ex.Message);
end;
E.StepLimit := 0;
E.TimeLimitMs := 0;
E.ResetCancel;
```

- `StepLimit`/`EvalBudget` и `TimeLimitMs` задаются на каждый top-level
  `Evaluate`/`ExecuteFile`/`ProcessDeferred` callback/`DebugEvaluate`.
- `RequestCancel` можно выставить из другого потока; выполнение остановится
  на ближайшем safe point. После этого вызовите `ResetCancel`.
- Если `Evaluate` идёт в UI-потоке, кнопка Cancel в этом же потоке не успеет
  обработаться. Для интерактивной отмены запускайте скрипт в worker-потоке с
  отдельным `TJSEngine`, а UI-поток выставляет флаг/вызывает `RequestCancel`.
- Для обмена UI ↔ worker используйте `TJSWorker`/`TJSWorkerManager`
  (см. §8.4): structured clone и transfer выполняются на границе worker-а.
  `PostCall`/`PostMessage` остаются для маршалинга в один и тот же engine.
- Не передавайте `TJSValue` между разными движками напрямую; worker API
  клонирует/переносит значения в целевой heap.

### 8.3.7. Protect и диагностика GC

```pascal
type
  TScriptHandle = class
  private
    FEngine: TJSEngine;
    FValue: TJSValue;
    FToken: Int64;
  public
    constructor Create(AEngine: TJSEngine; const AValue: TJSValue);
    destructor Destroy; override;
    property Value: TJSValue read FValue;
  end;

constructor TScriptHandle.Create(AEngine: TJSEngine; const AValue: TJSValue);
begin
  inherited Create;
  FEngine := AEngine;
  FValue := AValue;
  FToken := FEngine.Protect(FValue);
end;

destructor TScriptHandle.Destroy;
begin
  FEngine.Unprotect(FToken);
  inherited Destroy;
end;
```

`TScriptHandle` должен умирать раньше `TJSEngine`. Для диагностики включайте:

```pascal
E.DebugValueLifetime := True; // только в debug-сборке
```

После GC обращение к незащищённому `TJSValue` даст `EJSValueLifetimeError`.
#### Что ловить хосту

| Исключение/сигнал | Когда возникает | Ловится JS `catch` | Что делать хосту |
|---|---|:---:|---|
| `EJSThrow` | JS `throw` | Да | читать `Ex.Value`/`ToString`, `LastError*`, mapped-поля |
| `EJSBudgetExceeded` | Step/Time/Cancel лимит | Нет | залогировать, `ResetCancel` при cancel, решить: повторить/остановить |
| `EJSMemoryLimitExceeded` | превышен `MemoryLimit` | Нет | снять/увеличить лимит, `CollectGarbage`, залогировать `MemoryUsed/PeakMemory` |
| `EInvalidOp` | неверное состояние API (pause/busy/reentrancy) | Нет | исправить протокол вызовов |
| `EArgumentException` | неверный аргумент API (напр. неизвестный Protect token) | Нет | исправить код хоста |
| `EJSValueLifetimeError` | доступ к quarantined `TJSValue` при `DebugValueLifetime` | Нет | добавить `Protect`/исправить владение |
| обычное Pascal `Exception` | ошибка host-кода/окружения | Нет | обработать как host-ошибку; не ожидать перехвата в JS |

Диагностика: после ошибки используйте `LastError`, `LastErrorSource`,
`LastErrorLine`, `LastErrorColumn` и mapped-поля (`LastErrorMapped*`) при
подключённых source maps. Для `EJSThrow` предпочтительно брать объект из
`EJSThrow.Value`/`ExceptionObject`.

Режим держит освобождённые значения в карантине, поэтому память растёт; в
production его не включайте.

### 8.3.8. Коллекции и итераторы

- Для передачи набора в JS создайте `TJSArray` и заполните его числами/
  строками/объектами; GC и `length` движок ведёт сам.
- Для больших host-коллекций не копируйте всё без нужды: expose методы
  `count`, `at(index)`, `add(...)`, `remove(index)` через `BindMethod`.
- Если JS нужен `for-of`, верните снимок в `TJSArray` или зарегистрируйте
  host-метод, возвращающий iterable. Не отдавайте внутренний `TList` как
  `TJSValue`.
- `TJSArray`/`TJSValue`, сохранённые в host-полях, защищайте `Protect`.
- Пользовательские iterable в JS работают через `Symbol.iterator`; для
  host-объекта проще вернуть `TJSArray`-снимок, если коллекция небольшая.

```pascal
function TDocumentAdapter.GetLayerNames(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  D: TDocument;
  A: TJSArray;
  I: Integer;
begin
  D := TDocument(AObject);
  A := Engine.NewArray;
  for I := 0 to D.Layers.Count - 1 do
    A.Put(IntToStr(I), Engine.NewString(
      UnicodeString(TLayer(D.Layers[I]).Name)), False);
  Result := A;
end;
```

### 8.3.9. Undo/redo и транзакции

Храните undo/redo на стороне хоста, а не в JS. JS-команды должны вызывать
транзакционные методы:

```pascal
function TDocumentAdapter.BeginEdit(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  TDocument(AObject).BeginTransaction;
  Result := Engine.GetGlobal('undefined');
end;

function TDocumentAdapter.EndEdit(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  TDocument(AObject).CommitTransaction;
  Result := Engine.GetGlobal('undefined');
end;
```

В JS:

```js
document.beginEdit();
try {
  document.title = 'New title';
  document.addLayer('Foreground');
} finally {
  document.endEdit();
}
```

Не позволяйте скрипту напрямую мутировать undo-стек. Долгую операцию
запускайте с `TimeLimitMs`, а отмену пользователя передавайте через
`RequestCancel`.

### 8.3.10. Ошибки и логирование

```pascal
try
  E.Evaluate(Source, 'user-script');
except
  on Ex: EJSSyntaxError do
    Log('syntax: ' + Ex.Message);
  on Ex: EJSCompileError do
    Log('compile: ' + Ex.Message);
  on Ex: EJSBudgetExceeded do
    Log('stopped: ' + Ex.Message);
  on Ex: EJSMemoryLimitExceeded do
    Log('memory limit: ' + Ex.Message);
  on Ex: EJSValueLifetimeError do
    Log('host bug: unprotected TJSValue');
  on Ex: EJSThrow do
  begin
    if Ex.Value <> nil then
      Log('js: ' + Ex.Value.ToString)
    else
      Log('js: ' + Ex.Message);
  end;
end;
```

Нативные callback-и должны поднимать `EJSThrow` для JS-ошибок
(`TypeError`, `RangeError` и т.п.), а не `Exception`/`Halt`. Ошибки
`EJSBudgetExceeded`, `EJSMemoryLimitExceeded` и `EJSValueLifetimeError` не
перехватываются JS-кодом.

### 8.3.11. Файловый доступ и безопасность

Файловый API выключен по умолчанию. Включайте его только для доверенных
сценариев:

```pascal
E.EnableFileSystem('/path/to/document/sandbox', [fsoRead, fsoWrite]);
```

Пути вне sandbox-root, absolute/`..`/symlink-выходы отклоняются. Не включайте
`fsoWrite`/`fsoDelete`, если скрипт не должен менять данные. Для
пользовательских скриптов ограничивайте `TimeLimitMs`, `StepLimit` и набор
host-функций.

### 8.3.12. Чек-лист интеграции

- [ ] Один движок на документ; нет общих `TJSValue` между движками.
- [ ] Все `TJSValue` между вызовами под `Protect` или достижимы из JS.
- [ ] Wrapper-ы отслеживаются; `DetachObject` вызывается до `Free`;
  `HasLiveWrapperForObject` используется для проверки/очистки реестра.
- [ ] Callback-адаптеры и `TJSEngine` живут дольше JS-ссылок.
- [ ] Ошибки нативных методов — `EJSThrow`.
- [ ] `ProcessDeferred` крутится в UI/event-loop, `NextDeferredDueMs`
  перечитывается после `Sleep`.
- [ ] Для UI-скриптов выставлены `TimeLimitMs`/`StepLimit`/`MemoryLimit`; есть Cancel.
- [ ] Отладчик выключен в production; `DebugValueLifetime` только в debug.
- [ ] При закрытии документа: cancel → снять события → отменить таймеры →
  detach wrappers → unprotect → освободить engine/objects.
- [ ] Для длинных операций/поиска используется `TJSWorker` (§8.4) и
  structured clone, а не прямой вызов одного `TJSEngine` из двух потоков.

### 8.3.13. Проверка живого host-wrapper-а

`TJSEngine.HasLiveWrapperForObject(AObject: TObject): Boolean` отвечает на
вопрос: «есть ли **сейчас** в heap движка хотя бы один живой, не-detached
wrapper `TJSHostObject`, ссылающийся на этот Pascal-объект?».

Метод нужен хосту для редких проверок владения и очистки реестров. Он
специально не пытается вернуть wrapper или продлить его жизнь: wrapper — это
обычный `TJSObject`, которым управляет GC, и после sweep сырой указатель на
него может быть уже недействителен.

#### Точная семантика

| Ситуация | Результат |
|---|---|
| `WrapObject(Doc)` создан, wrapper достижим из JS или защищён `Protect` | `True` |
| wrapper жив только потому, что извлечённый метод (`var f = obj.m`) держит owner | `True` |
| для `Doc` вызван `DetachObject` (даже если сам wrapper ещё жив) | `False` |
| несколько wrapper-ов на один `Doc`, хотя бы один жив и не detached | `True` |
| все wrapper-ы для `Doc` detached или собраны GC | `False` |
| `AObject = nil` | `False` |
| передан другой `TObject` (даже если у него есть свой wrapper) | `False` |
| wrapper уже собран sweep-ом | `False` (он не входит в список живых значений) |
| wrapper находится в карантине `DebugValueLifetime` | `False` |

Дополнительные свойства:

- метод не вызывает getter/setter/методы wrapper-а и не выполняет JS-код;
- не делает wrapper достижимым, не меняет граф GC и не заменяет `Protect`;
- не разыменовывает `AObject`: сравнивается только значение указателя;
- сложность O(N) по живым значениям heap; это не hot-path API;
- вызывать в потоке владельца `TJSEngine`, как и остальной host-API.

`HasLiveWrapperForObject` не заменяет:

- `Protect`/`Unprotect` — удержание конкретного `TJSValue` от GC;
- `DetachObject` — отвязывание Pascal-объекта от wrapper-а;
- `DebugValueLifetime` — диагностический карантин;
- `WeakRef`/`FinalizationRegistry` — это JS-механизмы слабых ссылок и
  post-GC cleanup; `HasLiveWrapperForObject` не создаёт weak-ссылку и не
  регистрирует finalizer.

#### Полный пример: реестр документов

Ниже — самодостаточный каркас моста. Начиная с текущей версии движок сам
кэширует wrapper-ы (`WrapObject`/`DetachHostObject`), поэтому собственный кэш
`TDocBridge` не обязателен; пример оставлен как иллюстрация ручного моста и
явного контроля `Protect`/`DetachObject`. `TDocBridge` хранит соответствие
`TDocument -> wrapper` и использует проверку, чтобы:
1) не создавать второй wrapper, если старый ещё жив;
2) безопасно закрывать документ, не разыменовывая его после освобождения;
3) чистить записи, чей wrapper уже собран GC (для незащищённых записей).

```pascal
uses
  SysUtils, Classes, jscore, jsengine;

type
  TDocument = class
  public
    Title: string;
    Modified: Boolean;
  end;

  TDocEntry = class
  public
    Doc: TDocument;
    Wrapper: TJSObject;   // может стать dangling после GC, если Token = 0
    Token: Int64;         // 0 = wrapper не защищён
    Active: Boolean;
  end;

  TDocBridge = class
  private
    FEngine: TJSEngine;
    FEntries: TList;
    function FindEntry(ADoc: TDocument): TDocEntry;
    procedure RemoveEntry(AEntry: TDocEntry);
  public
    constructor Create(AEngine: TJSEngine);
    destructor Destroy; override;
    function EnsureWrapper(ADoc: TDocument): TJSObject;
    procedure CloseDocument(ADoc: TDocument);
    procedure RemoveUnreachable;
  end;

constructor TDocBridge.Create(AEngine: TJSEngine);
begin
  inherited Create;
  FEngine := AEngine;
  FEntries := TList.Create;
end;

destructor TDocBridge.Destroy;
var
  I: Integer;
begin
  for I := FEntries.Count - 1 downto 0 do
    RemoveEntry(TDocEntry(FEntries[I]));
  FEntries.Free;
  inherited Destroy;
end;

function TDocBridge.FindEntry(ADoc: TDocument): TDocEntry;
var
  I: Integer;
  E: TDocEntry;
begin
  for I := 0 to FEntries.Count - 1 do
  begin
    E := TDocEntry(FEntries[I]);
    if E.Doc = ADoc then
      Exit(E);
  end;
  Result := nil;
end;

procedure TDocBridge.RemoveEntry(AEntry: TDocEntry);
begin
  if AEntry.Token <> 0 then
  begin
    FEngine.Unprotect(AEntry.Token);
    AEntry.Token := 0;
  end;
  FEntries.Remove(Pointer(AEntry));
  AEntry.Free;
end;

function TDocBridge.EnsureWrapper(ADoc: TDocument): TJSObject;
var
  Entry: TDocEntry;
begin
  if ADoc = nil then
    raise Exception.Create('EnsureWrapper: document is nil');

  Entry := FindEntry(ADoc);
  if Entry <> nil then
  begin
    // Живой не-detached wrapper уже есть — переиспользуем его.
    if Entry.Active and FEngine.HasLiveWrapperForObject(ADoc) then
      Exit(Entry.Wrapper);

    // Запись устарела: wrapper собран GC или был detached. Старый указатель
    // может быть dangling, поэтому не разыменовываем его: сначала снимаем
    // Protect, затем создаём новый wrapper.
    if Entry.Token <> 0 then
    begin
      FEngine.Unprotect(Entry.Token);
      Entry.Token := 0;
    end;
    Entry.Wrapper := nil;
    Entry.Active := False;
  end
  else
  begin
    Entry := TDocEntry.Create;
    Entry.Doc := ADoc;
    FEntries.Add(Entry);
  end;

  Entry.Wrapper := FEngine.WrapObject(ADoc);
  // Пока хост хранит указатель на wrapper, удерживаем его от GC.
  Entry.Token := FEngine.Protect(Entry.Wrapper);
  Entry.Active := True;
  Result := Entry.Wrapper;
end;

procedure TDocBridge.CloseDocument(ADoc: TDocument);
var
  Entry: TDocEntry;
begin
  Entry := FindEntry(ADoc);
  if Entry = nil then
    Exit;

  // Detach только если wrapper ещё жив. HasLive не разыменовывает ADoc.
  if FEngine.HasLiveWrapperForObject(ADoc) then
    FEngine.DetachObject(Entry.Wrapper);

  // Теперь wrapper больше не считается живым для этого документа, даже если
  // извлечённая JS-функция продолжает держать его до следующего GC.
  RemoveEntry(Entry);
end;

procedure TDocBridge.RemoveUnreachable;
var
  I: Integer;
  Entry: TDocEntry;
begin
  // Полезно для записей, которые хост сознательно не защищает (Token = 0).
  // Если Token <> 0, wrapper не может быть собран, пока токен не снят.
  for I := FEntries.Count - 1 downto 0 do
  begin
    Entry := TDocEntry(FEntries[I]);
    if (Entry.Token = 0) and
      (not FEngine.HasLiveWrapperForObject(Entry.Doc)) then
      RemoveEntry(Entry);
  end;
end;
```

#### Как это работает по шагам

1. **Создание.** `EnsureWrapper(Doc)` вызывает `WrapObject`, сохраняет wrapper
   в реестре и защищает его `Protect`. Пока токен жив и `DetachObject` не
   вызывался, `HasLiveWrapperForObject(Doc)` возвращает `True`, даже если из JS
   на wrapper больше нет ссылок.
2. **Повторная регистрация.** Если запись уже есть, но wrapper был собран GC,
   проверка даёт `False`. `EnsureWrapper` снимает старый токен (если он был),
   обнуляет потенциально dangling-указатель и создаёт новый wrapper. Старый
   wrapper не «оживает» и не переиспользуется.
3. **Закрытие документа.** `CloseDocument` сначала проверяет наличие живого
   wrapper-а. Если он жив — вызывает `DetachObject`; после этого все
   getter/setter/method дают `TypeError`, а `HasLiveWrapperForObject` сразу
   возвращает `False`. Затем снимается `Protect` и запись удаляется.
4. **Извлечённые методы.** Если скрипт сделал `var f = document.open`, функция
   `f` продолжает трассировать owner-wrapper и не даёт ему исчезнуть. Но после
   `DetachObject` wrapper detached, поэтому проверка возвращает `False`;
   вызов `f` даст `TypeError`. После того как JS отпустит `f`, wrapper сможет
   собрать GC.
5. **Недостижимый wrapper без Host-защиты.** Если хост не делал `Protect` и
   единственная ссылка была из JS, после её удаления и `CollectGarbage`
   проверка вернёт `False`. Указатель в реестре после этого нельзя
   разыменовывать — только сравнить и обнулить.

#### Сценарии и ожидаемые результаты

```pascal
var
  E: TJSEngine;
  Bridge: TDocBridge;
  Doc: TDocument;
  W1, W2: TJSObject;
  Token: Int64;
begin
  E := TJSEngine.Create;
  Bridge := TDocBridge.Create(E);
  Doc := TDocument.Create;
  try
    // 1. Создали wrapper и отдали его в JS.
    W1 := Bridge.EnsureWrapper(Doc);
    E.SetGlobal('document', W1);
    Assert(E.HasLiveWrapperForObject(Doc));       // True

    // 2. Второй wrapper на тот же TObject.
    W2 := E.WrapObject(Doc);
    Token := E.Protect(W2);
    Assert(E.HasLiveWrapperForObject(Doc));       // True: W1/W2 живы

    // 3. Detach одного wrapper-а: второй продолжает давать True.
    E.DetachObject(W2);
    Assert(E.HasLiveWrapperForObject(Doc));       // True: W1 ещё live

    // 4. Detach второго: подходящих wrapper-ов больше нет.
    E.DetachObject(W1);
    Assert(not E.HasLiveWrapperForObject(Doc));   // False

    E.Unprotect(Token);
    E.SetGlobal('document', E.UndefinedValue);
  finally
    Bridge.Free;
    Doc.Free;
    E.Free;
  end;
end;
```

Если объединить это с `TDocBridge`, то после `CloseDocument(Doc)` и
`RemoveUnreachable` в реестре не остаётся записей с мёртвыми wrapper-ами.

#### Частые ошибки

- **Хранить `TJSObject` без `Protect` и считать проверку гарантией.** Между
  вызовом `HasLiveWrapperForObject` и следующим действием может пройти GC.
  Если wrapper нужен дальше — `Protect` или держите его в JS-графе.
- **Использовать `HasLiveWrapperForObject` как `WeakRef`.** Метод не даёт
  callback-а об уничтожении и не возвращает объект. Для реакции на сборку
  используйте собственную политику очистки (`RemoveUnreachable`) или
  `DebugValueLifetime` в debug-сборке.
- **Освобождать `TDocument` при живом wrapper-е.** Проверка этого не
  предотвращает. Сначала `DetachObject`, затем освобождение Pascal-объекта.
- **Проверять `AObject` после `Free`.** Метод сравнивает только адрес, но
  передача уже освобождённого указателя — ошибка хоста, как и в любом Pascal-коде.
- **Считать, что `False` означает «wrapper точно освобождён».** `False` также
  возвращается для detached wrapper-а, который ещё жив и удерживается
  извлечённым методом.

#### Потоки и производительность

- Вызывайте метод только в потоке владельца `TJSEngine`; при использовании
  `PostCall`/`PostMessage` проверку выполняйте после маршалинга, в потоке
  движка.
- O(N) по `LiveValueCount`; для больших heap и частых вызовов кэшируйте
  результат в своём реестре, но не полагайтесь на него как на гарантию жизни.
- Метод не запускает GC и не меняет `MemoryUsed`; его можно вызывать между
  `Evaluate`, в host-callback-ах и при обработке `ProcessDeferred`.

### 8.3.14. Пример: DOM-мост с ленивым созданием wrapper-ов

Показанная выше связка `OnResolveUnknownIdentifier` +
`OnResolveUnknownProperty` + `BindIndexedProperty` позволяет реализовать
DOM-подобный API без предварительной регистрации всех узлов и свойств.
Wrapper создаётся только в момент фактического обращения:

```js
document.body.children[0].textContent
```

1. `document` — неизвестный идентификатор; `OnResolveUnknownIdentifier`
   создаёт wrapper только для `TDomDocument`.
2. `document.body` — свойство `body` намеренно не привязано; чтение вызывает
   `OnResolveUnknownProperty(owner=wrapper документа, ownerHost=TDomDocument,
   name='body')`, который создаёт wrapper для `Body`.
3. `.children[0]` — у wrapper-а элемента привязано индексированное свойство
   `children`; getter вызывается только при обращении к `[0]` и создаёт wrapper
   дочернего узла через `WrapObject`.
4. `.parentNode` — отсутствующее обычное свойство; resolver возвращает wrapper
   родителя, а кэш движка — тот же wrapper, что уже есть у `document.body`.
5. Создание wrapper-а родителя не создаёт wrapper-ы детей; они появляются
   только при обращении к `children[i]` или ленивому свойству.

Минимальная модель DOM:

```pascal
uses
  SysUtils, Classes, jscore, jsengine;

type
  TDomNode = class
  public
    Parent: TDomNode;
    NodeType: Integer;
  end;

  TDomElement = class(TDomNode)
  private
    FChildren: TList; // содержит TDomElement
    function GetChildCount: Integer;
    function GetChild(AIndex: Integer): TDomElement;
  public
    TagName: string;
    Id: string;
    ClassName: string;
    Text: string;
    constructor Create(const ATagName: string);
    destructor Destroy; override;
    function AppendChild(AChild: TDomElement): TDomElement;
    procedure RemoveChild(AChild: TDomElement);
    property Children[AIndex: Integer]: TDomElement read GetChild;
    property ChildCount: Integer read GetChildCount;
  end;

  TDomDocument = class(TDomNode)
  private
    FAllNodes: TList; // содержит TDomNode; владелец всех узлов документа
    function FindById(ANode: TDomNode; const AId: string): TDomElement;
  public
    Body: TDomElement;
    constructor Create;
    destructor Destroy; override;
    function CreateElement(const ATagName: string): TDomElement;
    function GetElementById(const AId: string): TDomElement;
    property AllNodes: TList read FAllNodes;
  end;

constructor TDomElement.Create(const ATagName: string);
begin
  inherited Create;
  NodeType := 1;
  TagName := ATagName;
  FChildren := TList.Create;
end;

destructor TDomElement.Destroy;
begin
  FChildren.Free;
  inherited Destroy;
end;

function TDomElement.GetChildCount: Integer;
begin
  Result := FChildren.Count;
end;

function TDomElement.GetChild(AIndex: Integer): TDomElement;
begin
  if (AIndex < 0) or (AIndex >= FChildren.Count) then
    Result := nil
  else
    Result := TDomElement(FChildren[AIndex]);
end;

function TDomElement.AppendChild(AChild: TDomElement): TDomElement;
begin
  if AChild.Parent <> nil then
    TDomElement(AChild.Parent).RemoveChild(AChild);
  FChildren.Add(AChild);
  AChild.Parent := Self;
  Result := AChild;
end;

procedure TDomElement.RemoveChild(AChild: TDomElement);
var
  I: Integer;
begin
  for I := 0 to FChildren.Count - 1 do
    if FChildren[I] = AChild then
    begin
      FChildren.Delete(I);
      AChild.Parent := nil;
      Exit;
    end;
end;

constructor TDomDocument.Create;
var
  Root: TDomElement;
begin
  inherited Create;
  NodeType := 9;
  FAllNodes := TList.Create;
  Body := CreateElement('body');
  Body.Parent := Self;
  Root := CreateElement('div');
  Root.Id := 'root';
  Body.AppendChild(Root);
end;

destructor TDomDocument.Destroy;
var
  I: Integer;
begin
  for I := 0 to FAllNodes.Count - 1 do
    TObject(FAllNodes[I]).Free;
  FAllNodes.Free;
  inherited Destroy;
end;

function TDomDocument.CreateElement(const ATagName: string): TDomElement;
begin
  Result := TDomElement.Create(ATagName);
  FAllNodes.Add(Result);
end;

function TDomDocument.FindById(ANode: TDomNode; const AId: string): TDomElement;
var
  I: Integer;
  E: TDomElement;
begin
  Result := nil;
  if not (ANode is TDomElement) then
    Exit;
  E := TDomElement(ANode);
  if E.Id = AId then
    Exit(E);
  for I := 0 to E.ChildCount - 1 do
  begin
    Result := FindById(E.Children[I], AId);
    if Result <> nil then
      Exit;
  end;
end;

function TDomDocument.GetElementById(const AId: string): TDomElement;
begin
  Result := FindById(Body, AId);
end;
```

Мост создаёт wrapper-ы по требованию и привязывает свойства/методы только
созданному узлу (без рекурсивного обхода детей):

```pascal
type
  TDomBridge = class
  public
    Engine: TJSEngine;
    Document: TDomDocument;
    function WrapNode(ANode: TDomNode): TJSObject;
    function NodeFromValue(const AValue: TJSValue): TDomNode;
    function ResolveIdentifier(AEngine: TJSEngine;
      const AName: UnicodeString; out AValue: TJSValue): Boolean;
    function ResolveProperty(AEngine: TJSEngine; AOwner: TJSObject;
      AOwnerHost: TObject; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
    function GetNodeType(AObject: TObject): TJSValue;
    function GetTagName(AObject: TObject): TJSValue;
    function GetId(AObject: TObject): TJSValue;
    procedure SetId(AObject: TObject; const AValue: TJSValue);
    function GetClassName(AObject: TObject): TJSValue;
    procedure SetClassName(AObject: TObject; const AValue: TJSValue);
    function GetTextContent(AObject: TObject): TJSValue;
    procedure SetTextContent(AObject: TObject; const AValue: TJSValue);
    function GetChildCount(AObject: TObject): TJSValue;
    function GetChild(AObject: TObject; const AIndex: TJSValue): TJSValue;
    function AppendChild(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function RemoveChild(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function CreateElement(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function GetElementById(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    procedure Close;
  end;

function TDomBridge.WrapNode(ANode: TDomNode): TJSObject;
var
  IsNew: Boolean;
begin
  IsNew := not Engine.HasLiveWrapperForObject(ANode);
  Result := Engine.WrapObject(ANode);
  if not IsNew then
    Exit;
  if ANode is TDomElement then
  begin
    Engine.BindProperty(Result, ANode, 'nodeType', @GetNodeType);
    Engine.BindProperty(Result, ANode, 'tagName', @GetTagName);
    Engine.BindProperty(Result, ANode, 'id', @GetId, @SetId);
    Engine.BindProperty(Result, ANode, 'className', @GetClassName,
      @SetClassName);
    Engine.BindProperty(Result, ANode, 'textContent', @GetTextContent,
      @SetTextContent);
    Engine.BindProperty(Result, ANode, 'childCount', @GetChildCount);
    Engine.BindIndexedProperty(Result, ANode, 'children', @GetChild);
    Engine.BindMethod(Result, ANode, 'appendChild', @AppendChild, 1);
    Engine.BindMethod(Result, ANode, 'removeChild', @RemoveChild, 1);
  end
  else if ANode is TDomDocument then
  begin
    Engine.BindProperty(Result, ANode, 'nodeType', @GetNodeType);
    Engine.BindMethod(Result, ANode, 'createElement', @CreateElement, 1);
    Engine.BindMethod(Result, ANode, 'getElementById', @GetElementById, 1);
    // body намеренно не привязан: его разрешает OnResolveUnknownProperty
  end;
end;

function TDomBridge.NodeFromValue(const AValue: TJSValue): TDomNode;
var
  I: Integer;
  N: TDomNode;
begin
  Result := nil;
  if (Document = nil) or (not AValue.IsObject) then
    Exit;
  for I := 0 to Document.AllNodes.Count - 1 do
  begin
    N := TDomNode(Document.AllNodes[I]);
    if Engine.HasLiveWrapperForObject(N) and
      (Engine.WrapObject(N) = AValue) then
      Exit(N);
  end;
end;

function TDomBridge.ResolveIdentifier(AEngine: TJSEngine;
  const AName: UnicodeString; out AValue: TJSValue): Boolean;
begin
  if AName = 'document' then
  begin
    AValue := WrapNode(Document);
    Exit(True);
  end;
  AValue := nil;
  Result := False;
end;

function TDomBridge.ResolveProperty(AEngine: TJSEngine; AOwner: TJSObject;
  AOwnerHost: TObject; const AName: UnicodeString;
  out AValue: TJSValue): Boolean;
begin
  AValue := nil;
  if (AName = 'body') and (AOwnerHost is TDomDocument) then
  begin
    AValue := WrapNode(TDomDocument(AOwnerHost).Body);
    Exit(True);
  end;
  if (AName = 'parentNode') and (AOwnerHost is TDomNode) and
    (TDomNode(AOwnerHost).Parent <> nil) then
  begin
    AValue := WrapNode(TDomNode(AOwnerHost).Parent);
    Exit(True);
  end;
  if (AName = 'firstChild') and (AOwnerHost is TDomElement) and
    (TDomElement(AOwnerHost).ChildCount > 0) then
  begin
    AValue := WrapNode(TDomElement(AOwnerHost).Children[0]);
    Exit(True);
  end;
  Result := False;
end;

function TDomBridge.GetNodeType(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(TDomNode(AObject).NodeType);
end;

function TDomBridge.GetTagName(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDomElement(AObject).TagName));
end;

function TDomBridge.GetId(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDomElement(AObject).Id));
end;

procedure TDomBridge.SetId(AObject: TObject; const AValue: TJSValue);
begin
  TDomElement(AObject).Id := AnsiString(AValue.ToString);
end;

function TDomBridge.GetClassName(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDomElement(AObject).ClassName));
end;

procedure TDomBridge.SetClassName(AObject: TObject;
  const AValue: TJSValue);
begin
  TDomElement(AObject).ClassName := AnsiString(AValue.ToString);
end;

function TDomBridge.GetTextContent(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TDomElement(AObject).Text));
end;

procedure TDomBridge.SetTextContent(AObject: TObject;
  const AValue: TJSValue);
begin
  TDomElement(AObject).Text := AnsiString(AValue.ToString);
end;

function TDomBridge.GetChildCount(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(TDomElement(AObject).ChildCount);
end;

function TDomBridge.GetChild(AObject: TObject;
  const AIndex: TJSValue): TJSValue;
var
  Idx: Integer;
  Child: TDomElement;
begin
  if not AIndex.IsNumber then
    raise EJSThrow.Create('TypeError: children index must be a number',
      nil, 0, 0);
  Idx := Trunc(AIndex.NumberValue);
  Child := TDomElement(AObject).Children[Idx];
  if Child = nil then
    Result := Engine.UndefinedValue
  else
    Result := WrapNode(Child);
end;

function TDomBridge.AppendChild(AObject: TObject; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  Child: TDomNode;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: appendChild(node)', nil, 0, 0);
  Child := NodeFromValue(AArgs.ValueAt(0));
  if not (Child is TDomElement) then
    raise EJSThrow.Create('TypeError: appendChild expects an element',
      nil, 0, 0);
  TDomElement(AObject).AppendChild(TDomElement(Child));
  Result := WrapNode(Child);
end;

function TDomBridge.RemoveChild(AObject: TObject; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  Child: TDomNode;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: removeChild(node)', nil, 0, 0);
  Child := NodeFromValue(AArgs.ValueAt(0));
  if not (Child is TDomElement) then
    raise EJSThrow.Create('TypeError: removeChild expects an element',
      nil, 0, 0);
  TDomElement(AObject).RemoveChild(TDomElement(Child));
  Result := Engine.UndefinedValue;
end;

function TDomBridge.CreateElement(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  N: TDomElement;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: createElement(tagName)', nil, 0, 0);
  N := Document.CreateElement(AnsiString(AArgs.ValueAt(0).ToString));
  Result := WrapNode(N);
end;

function TDomBridge.GetElementById(AObject: TObject;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  N: TDomElement;
begin
  if (AArgs = nil) or (AArgs.Count <> 1) then
    raise EJSThrow.Create('TypeError: getElementById(id)', nil, 0, 0);
  N := Document.GetElementById(AnsiString(AArgs.ValueAt(0).ToString));
  if N = nil then
    Result := Engine.UndefinedValue
  else
    Result := WrapNode(N);
end;

procedure TDomBridge.Close;
var
  I: Integer;
begin
  Engine.OnResolveUnknownProperty := nil;
  Engine.OnResolveUnknownIdentifier := nil;
  for I := 0 to Document.AllNodes.Count - 1 do
    Engine.DetachHostObject(Document.AllNodes[I]);
  Engine.DetachHostObject(Document);
end;
```

Подключение и сценарий:

```pascal
E := TJSEngine.Create;
Doc := TDomDocument.Create;
Bridge := TDomBridge.Create;
Bridge.Engine := E;
Bridge.Document := Doc;
try
  E.OnResolveUnknownIdentifier := @Bridge.ResolveIdentifier;
  E.OnResolveUnknownProperty := @Bridge.ResolveProperty;
  E.Evaluate(Script, 'dom-demo.js');
finally
  Bridge.Close;
  Bridge.Free;
  Doc.Free;
  E.Free;
end;
```

```js
var root = document.getElementById('root');       // wrapper root создан здесь
var p = document.createElement('p');              // wrapper p создан здесь
p.id = 'greeting';
p.className = 'note';
p.textContent = 'Hello, DOM!';
root.appendChild(p);

print(root.children[0] === p);                    // true — кэш wrapper-ов
print(root.children[0].id);                       // greeting
print(root.children[0].textContent);              // Hello, DOM!
print(document.body.children[0].children[0].textContent); // Hello, DOM!
print(root.children[0].parentNode === root);      // true — parentNode ленивый
root.children[0].textContent = 'Updated';
print(p.textContent);                             // Updated
```

Ожидаемый вывод:

```text
true
greeting
Hello, DOM!
Hello, DOM!
true
Updated
```

Здесь `document.body` и `parentNode` создают wrapper-ы через
`OnResolveUnknownProperty` только при чтении, `children[0]` — через
`BindIndexedProperty` только при индексации, а `root.children[0] === p`
подтверждает, что кэш движка возвращает один и тот же wrapper для одного
Pascal-объекта, пока он жив. При закрытии документа `Close` снимает хуки и
отцепляет все созданные wrapper-ы через `DetachHostObject`; после этого
Pascal-узлы можно безопасно освобождать.

## 8.4. Worker runtime

Модуль `jsworker` добавляет host-driven worker runtime: каждый
`TJSWorker` владеет отдельным `TJSEngine` на собственном потоке. Значения
между heap-ами передаются только через structured clone; `TJSValue` из
чужого движка использовать нельзя. На Unix программе нужен `cthreads`.

### 8.4.1. Request/response

Worker-скрипт:

```javascript
onmessage = function (e) {
  if (e.data.type === 'ping') {
    postMessage({type: 'pong', value: e.data.value * 2});
  }
};
```

Host-класс и цикл опроса:

```pascal
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes, jscore, jsengine, jsworker;

type
  TWorkerHost = class
  public
    Engine: TJSEngine;
    Worker: TJSWorker;
    Replied: Boolean;
    Reply: UnicodeString;
    procedure OnMessage(AWorker: TJSWorker; const AData: TJSValue);
    procedure OnError(AWorker: TJSWorker; const AMessage: UnicodeString);
  end;

procedure TWorkerHost.OnMessage(AWorker: TJSWorker;
  const AData: TJSValue);
var
  Obj: TJSObject;
begin
  if not AData.IsObject then
    Exit;
  Obj := TJSObject(AData);
  if Obj.Get('type').ToString = 'pong' then
  begin
    Replied := True;
    Reply := Engine.StringifyJSON(AData);
  end;
end;

procedure TWorkerHost.OnError(AWorker: TJSWorker;
  const AMessage: UnicodeString);
begin
  Replied := True;
  Reply := 'ERROR: ' + UnicodeString(AMessage);
end;

var
  E: TJSEngine;
  H: TWorkerHost;
  Deadline: QWord;
begin
  E := TJSEngine.Create;
  H := TWorkerHost.Create;
  try
    H.Engine := E;
    H.Worker := TJSWorker.Create(
      'onmessage=function(e){' +
      '  if(e.data.type==="ping")' +
      '    postMessage({type:"pong",value:e.data.value*2});' +
      '};', 'ping-worker');
    H.Worker.StepLimit := 5_000_000;
    H.Worker.OnMessage := @H.OnMessage;
    H.Worker.OnError := @H.OnError;
    H.Worker.Start;

    H.Worker.PostMessage(E.Evaluate(
      '({type:"ping", value:21})', 'ping-message'));

    Deadline := GetTickCount64 + 5000;
    while (not H.Replied) and (GetTickCount64 < Deadline) do
    begin
      H.Worker.Poll(E);
      Sleep(1);
    end;
    if not H.Replied then
      raise Exception.Create('worker timeout');
    // Reply: {"type":"pong","value":42}
    WriteLn(H.Reply);

    H.Worker.Terminate;
    H.Worker.WaitFor;
    H.Worker.Poll(E); // забрать оставшиеся события
  finally
    H.Worker.Free;
    H.Free;
    E.Free;
  end;
end;
```

- `Start` запускает поток, `Terminate` просит worker завершиться, `WaitFor`
  ждёт завершения. Для скрипта без `close`/`Terminate` worker остаётся в
  host-driven event loop.
- `OnMessage` вызывается из `Poll` в main-потоке; `AData` уже находится в
  heap-е `E` и защищён движком на время callback-а. Для хранения после
  callback-а используйте `E.Protect(AData)`.
- `onmessage` вызывается с объектом `{data: value}`. `self` — alias
  глобального объекта worker-а.

### 8.4.2. ArrayBuffer transfer

Worker-скрипт:

```javascript
onmessage = function (e) {
  if (e.data.type === 'bytes') {
    var u = new Uint8Array(e.data.buf);
    postMessage({type: 'sum', value: u[0] + u[1] + u[2] + u[3]});
  }
};
```

Host:

```pascal
var
  Buf, Msg: TJSValue;
  Transfer: TJSValueList;
begin
  E.Evaluate(
    'var xfer = new ArrayBuffer(4);' +
    'new Uint8Array(xfer).set([1,2,3,4]); 1;', 'xfer');
  Buf := E.GetGlobal('xfer'); // используется сразу, без GC между вызовами
  Msg := E.Evaluate('({type:"bytes", buf:xfer})', 'bytes-message');

  Transfer := TJSValueList.Create;
  try
    Transfer.AddValue(Buf);
    H.Worker.PostMessage(Msg, Transfer);
  finally
    Transfer.Free;
  end;

  if not E.Evaluate('xfer.detached', 'xfer-detached').ToBoolean then
    raise Exception.Create('source ArrayBuffer was not detached');
end;
```

- Transfer-list принимает только `TJSArrayBuffer`; duplicate, detached или
  не-ArrayBuffer дают `DataCloneError`.
- После успешной отправки источник detached-ится. Если structured clone
  завершился ошибкой, detachment не выполняется.
- Typed arrays и DataView клонируются вместе со своим ArrayBuffer; общий
  buffer сохраняет identity внутри одного сообщения.

### 8.4.3. Несколько workers через manager

```pascal
type
  TSquareHost = class
  public
    Count, Sum: Integer;
    procedure OnMessage(AWorker: TJSWorker; const AData: TJSValue);
  end;

procedure TSquareHost.OnMessage(AWorker: TJSWorker;
  const AData: TJSValue);
begin
  if AData.IsNumber then
  begin
    Inc(Count);
    Sum := Sum + Trunc(AData.NumberValue);
  end;
end;

var
  M: TJSWorkerManager;
  Workers: array[0..3] of TJSWorker;
  Square: TSquareHost;
  Deadline: QWord;
  I: Integer;
begin
  M := TJSWorkerManager.Create;
  Square := TSquareHost.Create;
  try
    for I := 0 to High(Workers) do
    begin
      Workers[I] := M.Add(
        'onmessage=function(e){postMessage(e.data*e.data)};',
        'square-' + IntToStr(I));
      Workers[I].OnMessage := @Square.OnMessage;
    end;
    M.StartAll;
    for I := 0 to High(Workers) do
      Workers[I].PostMessage(E.NewNumber(I + 1));

    Deadline := GetTickCount64 + 5000;
    while (Square.Count < Length(Workers)) and
      (GetTickCount64 < Deadline) do
    begin
      M.Poll(E);
      Sleep(1);
    end;
    if Square.Count <> Length(Workers) then
      raise Exception.Create('manager timeout');
    // 1 + 4 + 9 + 16 = 30
    if Square.Sum <> 30 then
      raise Exception.Create('unexpected manager result');

    M.TerminateAll;
    M.WaitForAll;
    M.Poll(E);
  finally
    Square.Free;
    M.Free;
  end;
end;
```

`TJSWorkerManager` — per-host список worker-ов: `Add`, `StartAll`, `Poll`,
`TerminateAll`, `WaitForAll`. `Poll` manager-а вызывает `Poll` всех worker-ов.

### 8.4.4. Ошибки, timers и завершение

Worker-скрипт:

```javascript
onmessage = function (e) {
  if (e.data.type === 'throw')
    throw new Error('worker boom');
  if (e.data.type === 'timer')
    setTimeout(function () {
      postMessage({type: 'timer', value: 1});
    }, 10);
};
```

- Ошибка `onmessage` приходит в `OnError`/`LastError`, но worker продолжает
  event loop.
- Ошибка начального `Evaluate` переводит worker в `jwsFailed` и завершает
  поток; `Poll` доставляет `OnError` после `WaitFor`.
- `setTimeout`/`setInterval` внутри worker-а обслуживаются его
  `ProcessDeferred`; host по-прежнему обязан вызывать `Worker.Poll`/
  `Manager.Poll`.
- `Terminate` не прерывает уже выполняющийся JS: задавайте
  `StepLimit`/`TimeLimitMs`/`MemoryLimit` до `Start`.
- `close()` из JS worker-а завершает его event loop; после этого `WaitFor` и
  `Poll` забирают оставшиеся сообщения.

### 8.4.5. Правила structured clone

Поддерживаются primitives, BigInt, обычные объекты, Array, Map, Set, Date,
RegExp, Error, ArrayBuffer, DataView и typed arrays, включая циклы и общие
ArrayBuffer-узлы. Функции, Symbol, boxed primitives, WeakMap/WeakSet, WeakRef/
FinalizationRegistry, Promise и Proxy дают `DataCloneError`.

Ограничения: нет браузерного `Worker` global/`importScripts`, вложенных
worker-ов и отдельного сетевого/fetch API; файловый I/O внутри worker-а
синхронный; worker event loop не заменяет host event loop.

## 8.5. Запуск движка в отдельном потоке: `TJSEngineRunner`

`TJSEngine` остаётся синхронным классом без собственных потоков: простой
запуск в основном потоке не меняется. Для GUI-хостов `TJSEngineRunner`
(`src/jsenginerunner.pas`, ARCH §15.83) владеет приватным `TJSEngine` на
отдельном `TThread` и сериализует все обращения к нему через inbox/outbox по
образцу `TJSWorker`. `TJSValue` **не пересекает границу потока**.

```pascal
type
  TJSRunnerResultKind = (rrText, rrClone, rrBoth);
  TJSRunnerStatus = (jrsCreated, jrsStarting, jrsRunning, jrsStopped, jrsFailed);
  TJSRunnerEventKind = (jrekReady, jrekResult, jrekError, jrekPause,
    jrekDebugResult, jrekOutput, jrekBreakpoint);
  TJSRunnerDebugCommandKind = (jrdcContinue, jrdcStepInto, jrdcStepOver,
    jrdcStepOut, jrdcRunToLine, jrdcSetBreakpoint, jrdcSetBreakpointEx,
    jrdcSetFunctionBreakpoint, jrdcClearBreakpoint,
    jrdcSetBreakpointEnabled, jrdcClearAllBreakpoints, jrdcDebugEvaluate,
    jrdcSetVariable);

  TJSEngineRunner = class
    constructor Create;
    destructor Destroy; override;
    procedure Start(AOwnerThread: TThread = nil);
    procedure Shutdown;
    function PostEvaluate(const ASource, ASourceName: UnicodeString;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostExecuteFile(const AFileName: UTF8String;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostEvaluateModule(const ASource, ASpecifier: UnicodeString;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    function PostDebugEvaluate(const AExpr: UnicodeString; AFrame: Integer;
      AResultKind: TJSRunnerResultKind = rrText; ATag: Int64 = 0): Int64;
    procedure PostDebugCommand(ACommand: TJSRunnerDebugCommand);
    procedure Cancel;
    procedure Pause;
    function Poll(AMaxEvents: Integer = 0): Integer;
    property Status: TJSRunnerStatus read ...;
    property LastError: UnicodeString read ...;
    property OnEvent: TJSRunnerEventEvent read ... write ...;
    property OnOutput: TJSRunnerOutputEvent read ... write ...;
    property OnModuleResolve/OnModuleLoad/OnModuleImportMeta ...;
    property DebugEnabled: Boolean read ... write ...; // только до Start
    property StepLimit/TimeLimitMs/MemoryLimit/RegExpStackLimit/
      RegExpStepLimit/GCThreshold/AutoGC ...;         // до Start
  end;
```

- **Запуск и завершение.** `Start` вызывается один раз; `Shutdown`
  потокобезопасно отменяет выполнение, разблокирует паузу/debug-команды и
  ждёт завершения потока. `PostEvaluate`, `PostExecuteFile`,
  `PostEvaluateModule`, `PostDebugEvaluate` и `PostDebugCommand` допустимы
  только в состояниях `jrsStarting`/`jrsRunning`. `Start(AOwnerThread)`
  задаёт поток для `TThread.Queue`; при `nil` используется главный поток
  (FPC 3.2.2).
- **Уведомления.** `Poll` забирает готовые события на потоке владельца и
  синхронно вызывает `OnEvent`/`OnOutput`; при назначенном `OnEvent` события
  также доставляются через `TThread.Queue`. Outbox один, поэтому событие
  доставляется ровно один раз — либо через `Poll`, либо через очередь.
  `OnOutput` получает текст `print`; без него output приходит в `OnEvent`.
  Модульные callbacks `OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta`
  вызываются в потоке движка.
- **События.** `TJSRunnerEvent` содержит `Kind`, `CommandId`, `Tag`,
  `ResultKind`, `Text`, `Json`, `Clone`, `ErrorKind`, `ErrorLine`,
  `ErrorColumn`, `PauseReason`, `SourceName/Line/Column`, `Frames`,
  `BreakpointId`, `OutputText`. `Frames` — снимок кадров с `ThisText` и
  `Locals` (`Name`, `State`, `Text`) без `TJSValue`. Для `rrText` заполняются
  `Text` (`ToString`) и `Json` (`StringifyJSON`); для `rrClone`/`rrBoth` —
  `Clone` (`TJSStructuredClone`), который хост забирает через `TakeClone` или
  материализует в своём engine вызовом `Instantiate(AHeap)` не более одного
  раза. `ErrorKind`: `Throw`, `SyntaxError`, `CompileError`,
  `BudgetExceeded`, `Cancelled`, `MemoryLimit`, `CloneError`, `DeferredError`,
  `ThreadError`, `Exception`.
- **Остановка и пауза.** `Cancel` потокобезопасно выставляет atomic-флаг;
  VM бросает `EJSBudgetExceeded` на ближайшем safe point, после команды
  обёртка вызывает `ResetCancel`. `Pause` требует `DebugEnabled=True`
  (задаётся до `Start`); пауза публикует `jrekPause` со snapshot и ждёт
  `PostDebugCommand` (`Continue`, шаги, `RunToLine`, breakpoint-ы,
  `DebugEvaluate`, `SetVariable`), не блокируя UI.
- **Модули.** `PostEvaluateModule` запускает `EvaluateModule`, навешивает
  `then`-callbacks на Promise модуля и крутит `ProcessDeferred` до settle,
  включая top-level await; namespace-результат приходит как обычный
  `jrekResult`.
- **Потоки и `TJSValue`.** Все вызовы `Evaluate`, `ProcessDeferred`,
  `Debug*`, `Protect`, `CollectGarbage` выполняются только внутри потока
  обёртки; `ProcessDeferred` и таймеры крутятся там же, хост не обязан их
  прокручивать. `StepLimit`/`TimeLimitMs`/`MemoryLimit`/`RegExpStackLimit`/
  `RegExpStepLimit`/`GCThreshold`/`AutoGC` применяются при создании движка.
- **Ограничения.** Нет синхронного `Evaluate` на обёртке, DAP, source maps и
  совмещения с `TJSWorker`; остановка только на safe points VM, не внутри
  долгих нативных вызовов. Проверка — `tests/threaded_runner_test.lpr`.

Пример:

```pascal
Runner := TJSEngineRunner.Create;
try
  Runner.DebugEnabled := True;
  Runner.OnEvent := @HandleRunnerEvent;
  Runner.Start;
  Runner.PostEvaluate('1 + 2', 'sample.js', rrBoth, 42);
  // В GUI: CheckSynchronize в главном потоке или Runner.Poll в цикле хоста.
finally
  Runner.Free;
end;
```

## 8.6. Profiler, source maps и heap snapshot

- `console`: per-engine глобальный объект с методами `log`/`info`/`warn`/
  `error`/`debug`. Каждый метод пересылает аргументы в глобальный `print`
  этого экземпляра (включая host-override `print`), поэтому вывод идёт через
  штатный канал CLI/UI/runner; возвращается всегда `undefined`. Если `print`
  отсутствует или не функция, используется тот же UTF-8 формат (аргументы
  через пробел + перевод строки). Общего состояния `console` между
  экземплярами нет.
- Runtime-профилировщик: `TJSEngine.StartProfiler`/`StopProfiler`/`ResetProfiler`
  включают per-engine счётчики опкодов и sampling callback. Доступны
  `ProfilerEnabled`, `ProfilerSampleInterval` (интервал в инструкциях; `0` —
  только счётчики), `ProfilerSamples`, `OnProfileSample` (`TJSProfileEvent`:
  `ASourceName`, `ALine`, `AColumn`, `AFunctionName`, `AOpcode`, `ADepth`),
  `ProfilerInstructionCount`, `ProfilerOpcodeCount`/`ProfilerOpcodeName` и
  `ProfilerSnapshotJSON` (`enabled`, `instructions`, `samples`,
  `sampleInterval`, `opcodes`). Глобального состояния нет; callback-значения
  валидны только во время вызова. Compile-time `-dJS_OP_PROFILE` продолжает
  работать отдельно: `ProfilerPairCount(a, b)` возвращает счётчик
  fallthrough-пары опкодов (0 без define), `ProfilerSetOpProfileDumpEnabled`
  включает/выключает stderr-дамп `TJSVM` при Destroy, `ResetProfiler` также
  очищает compile-time счётчики/пары. Консольный профилировщик —
  `bench/profile_runner.lpr`; методика и отчёт — `docs/PROFILE_REPORT.md`.
- Source maps (Source Map v3): `RegisterSourceMap(GeneratedSource, JSON)`
  регистрирует обычную или indexed-карту (`sections`, `names`,
  `sourcesContent`, `sourceRoot`); `ClearSourceMaps` очищает реестр
  per-engine. `MapSourceLocation`/`MapSourceLocationEx` принимают 1-based
  generated line/column и возвращают 1-based original координаты (и
  оригинальные имя/содержимое исходника в `Ex`); при отсутствии карты
  возвращается `False`. Внешние `url`-секции не загружаются (исключение
  `EArgumentException`). Mapped-координаты доступны через
  `DebugMappedCurrentSource/Line/Column`,
  `DebugMappedFrameSource/Line/Column` и
  `LastErrorMappedSource/Line/Column`; без карты они совпадают с исходными.
  `MapStackString` переписывает ссылки `source:line:col` в готовой строке
  стека; движок сам `Error.stack` не синтезирует.
- `HeapSnapshotJSON` возвращает агрегатный JSON формата
  `corvusjs-heap-snapshot-v1` (`memoryUsed`, `peakMemory`, `memoryLimit`,
  `liveValues`, `liveEnvs`, `protectedValues`, `collections`,
  `lastCollected`, `gcAutoEnabled`, `gcThreshold`, `deferredCount`,
  `deferredErrors`, `unhandledRejections`, `breakpoints`) без внутренних
  указателей; GC не запускает.

## 9. Отладчик

Готовый пример встраивания с редактором, breakpoint-ами, шагами, Call Stack,
Locals, Watch и подсветкой строк — `ui/` (`ui/README.md`).

Отладчик встроен в `TJSEngine`; режим выключен по умолчанию. Включение:

```pascal
E.DebugEnabled := True;
E.OnDebugPause := @HandlePause;
```

Основные возможности:

```pascal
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

function SetBreakpointEx(const ASourceName: UnicodeString; ALine: Integer;
  const ACondition: UnicodeString; AIgnoreCount: Integer;
  ATemporary: Boolean): Integer;
function DebugBreakpointCount: Integer;
function DebugBreakpointHitCount(AId: Integer): Int64;
```

`OnDebugPause` вызывается синхронно из VM с причиной `dprBreakpoint`,
`dprStep`, `dprPause`, `dprEntry`, `dprCall`, `dprReturn`, `dprThrow` или
`dprException` (uncaught). В callback-е доступны кадры и переменные; хост
должен вызвать `DebugContinue`/`DebugStepInto`/`DebugStepOver`/
`DebugStepOut`/`DebugRunToLine`, иначе выполнение продолжится как после
`DebugContinue`. Если `OnDebugPause` не назначен, пауза сразу завершается.

**Ограничения во время паузы:** `Evaluate`/`ExecuteFile`/`ProcessDeferred` и
другие обычные входы выполнения запрещены (`EInvalidOp`). Разрешены
debug-операции (`Debug*`, инспекция кадров/переменных, `DebugEvaluate` по
правилам отладчика). Безопасный сценарий: получить причину/кадры/значения →
вызвать `DebugContinue`/`DebugStep*`/`DebugRunToLine`. Значения, полученные
на паузе, хранить только через `Protect`.

Пример обработчика:

```pascal
procedure TApp.HandlePause(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
begin
  case AReason of
    dprCall:
      WriteLn('call ', AEngine.DebugFrameName(0));
    dprReturn:
      if AEngine.DebugReturnValue <> nil then
        WriteLn('return ', AEngine.DebugReturnValue.ToString)
      else
        WriteLn('return undefined');
    dprThrow, dprException:
      if AEngine.DebugCurrentException <> nil then
        WriteLn('exception ', AEngine.DebugCurrentException.ToString)
      else
        WriteLn('exception <internal>');
  else
    WriteLn('pause at ', AEngine.DebugCurrentLine);
  end;
  AEngine.DebugContinue;
end;
```

Причина паузы также доступна в `DebugPauseReason`; `DebugBreakOnException`
даёт first-chance (`dprThrow`), `DebugBreakOnUncaughtException` — только
uncaught (`dprException`).

| Причина | Когда возникает |
|---|---|
| `dprBreakpoint` | line/function breakpoint, включая conditional/temporary |
| `dprStep` | step into/over/out или run-to-line |
| `dprPause` | `DebugPause` из хоста |
| `dprEntry` | зарезервировано; текущий CLI использует `dprPause` |
| `dprCall` | вход в script-функцию при `DebugBreakOnCall` |
| `dprReturn` | возврат из script-функции при `DebugBreakOnReturn` |
| `dprThrow` | любой throw/VM error при `DebugBreakOnException` |
| `dprException` | uncaught throw при `DebugBreakOnUncaughtException` |

```pascal
Id := E.SetBreakpoint('app.js', 10, 'i == 3');
E.SetBreakpointEnabled(Id, False);
E.ClearBreakpoint(Id);
E.ClearAllBreakpoints;
E.SetFunctionBreakpoint('foo');
E.DebugPause;
```

Расширенный пример: conditional/temporary breakpoint, счётчики попаданий,
остановка на throw/call/return и пошаговое управление:

```pascal
var
  E: TJSEngine;
  Id: Integer;
begin
  E := TJSEngine.Create;
  try
    E.DebugEnabled := True; // отладчик выключен по умолчанию
    E.OnDebugPause := @App.HandlePause; // хост обязан продолжить/шагнуть

    // One-shot breakpoint: после двух пропусков остановиться только при i > 0.
    // Temporary=True снимает breakpoint автоматически после первого попадания.
    Id := E.SetBreakpointEx('app.js', 10, 'i > 0', 2, True);

    // First-chance throw и вход/выход функций; в OnDebugPause причины
    // приходят как dprThrow/dprException/dprCall/dprReturn.
    E.DebugBreakOnException := True;
    E.DebugBreakOnUncaughtException := True;
    E.DebugBreakOnCall := True;
    E.DebugBreakOnReturn := True;

    try
      E.Evaluate(
        'function step(n) { return n > 0 ? step(n - 1) : 0; }' +
        'for (var i = 0; i < 3; i++) step(i);',
        'app.js');
    except
      on Ex: EJSThrow do
        WriteLn('script failed: ', Ex.Message);
    end;

    // В обработчике паузы можно вызвать DebugStepInto/DebugStepOver/
    // DebugStepOut/DebugRunToLine; здесь показан только счётчик.
    WriteLn('breakpoints: ', E.DebugBreakpointCount);
    WriteLn('hits of Id: ', E.DebugBreakpointHitCount(Id));

    E.ClearAllBreakpoints;
    E.DebugBreakOnException := False;
    E.DebugBreakOnUncaughtException := False;
    E.DebugBreakOnCall := False;
    E.DebugBreakOnReturn := False;
  finally
    E.Free;
  end;
end;
```

Шаговый обработчик паузы (вызывается синхронно из VM):

```pascal
procedure TApp.HandlePause(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
begin
  case AReason of
    dprBreakpoint:
      // Шаг с заходом в вызываемую функцию.
      AEngine.DebugStepInto;
    dprPause:
      // Шаг через текущую строку; вложенные вызовы не останавливают.
      AEngine.DebugStepOver;
    dprException:
      // Выход из текущего кадра после uncaught-исключения.
      AEngine.DebugStepOut;
    dprCall:
      // Выполнить до конкретной строки того же SourceName.
      AEngine.DebugRunToLine(42);
  else
    // Продолжить без остановки; обязательно вызвать один из Continue/Step,
    // иначе пауза будет автоматически завершена как DebugContinue.
    AEngine.DebugContinue;
  end;
end;
```

- Source/line сравниваются по `SourceName`, переданному в `Evaluate`.
- `SetFunctionBreakpoint` сравнивает `TJSFunctionProto.Name`; анонимные
  функции и стрелки не имеют стабильного имени для такого breakpoint-а.
- `SetBreakpointEx` задаёт `IgnoreCount` и `Temporary` (one-shot).
- `DebugSourceText` возвращает последний текст, зарегистрированный для
  `SourceName` (его использует CLI `list`).
- Условие вычисляется в кадре остановки; ошибка условия даёт паузу и
  `LastError`.
- `DebugBreakOnException` останавливает каждый `throw`/VM-ошибку до раскрутки
  (reason `dprThrow`); `DebugBreakOnUncaughtException` — только если catch-
  обработчика нет ни в одном кадре (reason `dprException`).
- `DebugBreakOnCall`/`DebugBreakOnReturn` дают паузы на входе в функцию и перед
  возвратом; return value доступен в `DebugReturnValue`, throw — в
  `DebugCurrentException`.

Стек и переменные (индекс `0` — текущий кадр):

```pascal
SrcText := E.DebugSourceText('app.js');
N := E.DebugFrameCount;
Name := E.DebugFrameName(0);
Src := E.DebugFrameSource(0);
Line := E.DebugFrameLine(0);
Col := E.DebugFrameColumn(0);
This := E.DebugFrameThis(0);

Count := E.DebugLocalCount(0);
LocalName := E.DebugLocalName(0, I);
LocalValue := E.DebugLocalValue(0, I);
LocalState := E.DebugLocalState(0, I);
V := E.DebugGetVariable('x', 0);
VarState := E.DebugVariableState('x', 0);
E.DebugSetVariable('x', E.NewNumber(42), 0);
V := E.DebugEvaluate('x + this.delta', 0);
P := E.DebugGetVariable('#privateField', 0);
E.DebugSetVariable('#privateField', E.NewNumber(7), 0);
```

- Локальные — собственные binding-и текущего окружения кадра; глобальный
  кадр и `with` показывают свойства своего объекта.
- `DebugGetVariable` разрешает имя по цепочке окружений кадра; неизвестное
  имя возвращает `undefined`.
- `DebugSetVariable` меняет существующий binding; неизвестное имя даёт
  `EArgumentException`. Private-имя `#x` ищется в `this` и требует
  соответствующего brand; неизвестное/чужое private-имя даёт исключение.
- `DebugLocalValue` для неинициализированного binding-а возвращает
  `undefined`; `DebugGetVariable` по неизвестному имени тоже даёт `undefined`.
  Для различения используйте `DebugLocalState`/`DebugVariableState`:
  `dvsValue`, `dvsMissing`, `dvsUninitialized` (TDZ/неинициализированный
  binding).
- `DebugEvaluate` исполняет выражение в окружении и `this` выбранного кадра;
  private source→target mapping импортируется из прототипа кадра, поэтому
  `this.#x` работает в debug expression внутри класса.
- `DebugGetVariable`/`DebugSetVariable` с именем `#x` читают/пишут private
  storage текущего `this`; `DebugSourceText` возвращает зарегистрированный
  исходник.
- Пока `DebugPaused = True`, `Evaluate`, `ProcessDeferred` и `CollectGarbage`
  запрещены (`EInvalidOp`); значения при паузе живут до `Continue`, для
  хранения после — `Protect`.

CLI-отладчик (`JScript --debug file.js`) поддерживает `b/d/c/s/n/o/r/bt`,
`info`, `frame n`, `l/locals [frame]`, `list [line]`, `p/log expr`,
`watch/unwatch/watches`, `q`; call/return/throw печатают имя функции,
return/exception value.

Текущие ограничения: отладчик однопоточный, remote/DAP-протокол не
реализован; host profiler API (`StartProfiler`/`StopProfiler`/sampling
callback/`ProfilerSnapshotJSON`) встроен в `TJSEngine`; пауза по нативным
исключениям вне VM не реализована.

## 10. Файловое расширение

Файловые операции не входят в ES5 и по умолчанию отсутствуют. Хост включает их
явно и задаёт sandbox-каталог:

```pascal
type
  TJSFileSystemOptions = set of (fsoRead, fsoWrite, fsoCreate, fsoDelete,
    fsoList, fsoMeta);

E.EnableFileSystem('data', [fsoRead, fsoWrite, fsoCreate, fsoMeta]);
// после этого доступен глобальный fs.*
E.FileSystemEnabled;      // True
E.FileSystemRoot;         // канонический root
E.DisableFileSystem;
```

После включения доступны синхронные функции:

- `fs.readFile(path[, encoding])` / `fs.writeFile(path, data[, encoding])` /
  `fs.appendFile(path, data[, encoding])` — текст UTF-8; другие encoding
  отклоняются. `writeFile`/`appendFile` также принимают бинарные значения
  (`ArrayBuffer`, typed array, `DataView`) и записывают сырые байты.
- `fs.readFileBinary(path)` — возвращает `ArrayBuffer` с сырыми байтами;
  `fs.writeFileBinary(path, data)` / `fs.appendFileBinary(path, data)`
  принимают `ArrayBuffer`/typed array/`DataView` без UTF-8-декодирования.
- `fs.exists(path)`, `fs.stat(path)` — `stat` отдаёт `size`, `mtime` (мс Unix
  epoch), `isFile`, `isDirectory`.
- `fs.remove(path)`, `fs.rename(old, new)`.
- `fs.mkdir(path)`, `fs.rmdir(path)`, `fs.readDir(path)`.

Пути относительны `FileSystemRoot`; absolute, `..`-выход и symlink/junction-
компоненты отклоняются (Unix `fpReadLink`; на Windows проверка
`FILE_ATTRIBUTE_REPARSE_POINT`). `writeFile`/`appendFile` (и их Binary-формы)
требуют `fsoWrite`, создание нового файла — ещё и `fsoCreate`; удаление —
`fsoDelete`; список каталога — `fsoList`; `exists/stat` — `fsoMeta`. Ошибки
приходят как JS-исключения (`EJSThrow`).

`EnableFileSystem` можно вызвать повторно: старый `fs` отцепляется, root и
права заменяются. После `DisableFileSystem` глобальный `fs` удаляется, а уже
извлечённые JS-методы начинают выбрасывать «extension is disabled» (не падают
в нативном коде).

Async-формы принимают callback последним аргументом:

```javascript
fs.readFile('a.txt', function (err, data) { /* err === null при успехе */ });
fs.writeFile('b.txt', 'x', function (err) {});
fs.stat('b.txt', function (err, st) {});
fs.readFileBinary('a.bin', function (err, buf) { /* buf — ArrayBuffer */ });
fs.writeFileBinary('b.bin', new Uint8Array([1, 2, 3]), function (err) {});
```

### 10.1. Контракт async-форм

- Async-форма — последний аргумент-функция: `callback(err, data)`, ровно один
  вызов. Успех — `err === null`/`undefined`, ошибка — Error-значение.
- Операция и sandbox-проверки выполняются до постановки callback-а; результат
  копируется, callback ставится в per-engine deferred-очередь.
- Host обязан вызвать `ProcessDeferred` (в worker — `Poll`); без этого
  callback не выполнится. Фоновых потоков и глобального scheduler-а нет.
- Очередь и значения callback-а — GC-корни. После `DisableFileSystem` уже
  поставленные callbacks могут завершиться на ближайшем `ProcessDeferred`.
- Это JS-видимая асинхронность, а не гарантия OS-level параллельного I/O;
  параллельный backend — ответственность host-а.


Операция выполняется сразу, но callback ставится в per-engine deferred-очередь
и вызывается только из `ProcessDeferred`. Это async API по контракту, но не
параллельный I/O: worker runtime не делает `fs` асинхронным.

Ограничения текущей версии: текст по умолчанию UTF-8, бинарный API работает с
сырыми байтами без декодирования; на Windows symlink/junction-компоненты
отклоняются через `FILE_ATTRIBUTE_REPARSE_POINT` (ветка собрана под win64,
runtime на Windows не проверялся). Async-формы — JS-видимая асинхронность
через deferred-очередь, а не OS-level параллельный I/O; истинный параллельный
backend остаётся ответственностью host-а. Глобальных `require`, `process` или
`readFile/writeFile` вне `fs` нет.

## 11. Ограничения и рекомендации

Каноническая статусная матрица (`Closed` / `Accepted debt` / `Out of scope`) —
`ARCHITECTURE.md` §24.10; пункты ниже относятся к принятым ограничениям и
внешним/внеплановым возможностям.

- Не создавайте `TJSValue` через `TJSValue.Create` напрямую: используйте
  `NewNumber/NewString/...`, `UndefinedValue` или значения движка.
- Не освобождайте `TJSValue`/`TJSObject` вручную.
- Не используйте внутренние `TJSHeap`/`jshost` как стабильный API.
- Один `TJSEngine` — один поток.
- Для долгоживущих JS-значений в Pascal-полях используйте `Protect`.
- Для Pascal-объектов явно управляйте временем жизни и вызывайте
  `DetachObject` перед освобождением.
- Не полагайтесь на внутренние имена private storage/brand (`$p...$#x`):
  синтаксис `#x` к ним не привязан, но строковый доступ и
  `Object.getOwnPropertyNames` могут их показать. Это диагностическая деталь,
  не API и не средство безопасности. Private-методы/аксессоры являются
  собственными элементами каждого экземпляра; добавление нового
  private-элемента/brand в non-extensible объект бросает `TypeError`,
  изменение существующего private-поля на sealed/frozen объекте разрешено.
- Отладчик не является remote-сервером: `OnDebugPause` синхронный и
  однопоточный. `TJSEngineRunner` (§8.5) выносит движок в отдельный поток;
  для сетевого протокола нужен собственный host-адаптер (DAP не реализован).
- FS async-формы не создают фоновых потоков: callback-и выполняются только
  через `ProcessDeferred` в event loop хоста.
- Локальные bindings оптимизированы (`NameId` + sorted-index, единый lookup,
  Reference-кэш); публичный API при этом не менялся. Property lookup hot-path
  использует monomorphic/inherited IC и shape epoch; динамические/строковые
  ключи, global/with и host-объекты по-прежнему идут строковым путём; для
  чувствительных к скорости мест проверяйте профиль.
  Ориентир внутреннего benchmark (`-O1`, машина разработки): lookup
  `TJSBindingList` на `N=256` — ~68 нс, `env_get` — ~128 нс, построение env —
  ~72 мкс, JS-level `sum N=256` — ~384 мс. Это не контракт API; подробности —
  `docs/PERFORMANCE_PROFILING.md`.
- Остаточные ES5.1-нюансы: RegExp имеет отдельные legacy/Unicode-case
  ограничения; дробный `Number.toString` для radix ≠ 10 является
  implementation-defined и ограничен 32 разрядами; `Date.parse` не принимает
  расширенные/сокращённые non-ES5 ISO-формы.
- `WeakMap`/`WeakSet` используют ephemeron-fixpoint: значения `WeakMap`
  удерживаются только при живом ключе; object- и незарегистрированные
  symbol-ключи чистятся после mark. Symbol-значения собираются GC с
  сохранением identity через символьные ключи property map; `Symbol.for` —
  per-heap GC-корень.
- `Symbol.match/replace/search/split/matchAll` вызываются соответствующими
  String-методами; `species` маршрутизирует Array/Promise/RegExp,
  `isConcatSpreadable`/`unscopables` учитываются встроенными путями.
- `Promise` репортит unhandled rejection через `OnUnhandledRejection`/счётчик
  после drain микрозадач; `LastError` остаётся каналом синхронной границы.
- Unicode RegExp: данные UCD 17.0; генератор корректно включает `Cn` в
  GC-агрегаты (`Other`) и трактует явные `Script_Extensions` как перекрытие
  `Script`; emoji string properties (`RGI_Emoji`, `Basic_Emoji`) требуют
  отсутствующего UCD-пакета и не входят; `u` и `v`
  взаимоисключающие; simple case folding для `i` реализован, включая non-BMP
  (литералы, классы, property escapes, lookaround/backrefs и v-mode string
  classes). Forward named references, статическая проверка duplicate named
  groups и `\q` с set-операциями/negated-классами реализованы. RegExp
  legacy-статики (`input`/`lastMatch`/`leftContext`/`rightContext`/`lastParen`/
  `$1..$9` и accessor-алиасы) — Annex B-совместимость.
- RegExp: tagged Pike VM обслуживает backref-free/lookaround-free/non-Unicode
  паттерны (O(m·n) время, O(m) память); остальные случаи идут через
  explicit-stack backtracking VM с undo-log/мемоизацией и per-match лимитами
  (`RegExpStackLimit`/`RegExpStepLimit`). Превышение лимита на NP-трудных
  backref-фрагментах и fallback-случаях даёт перехватываемый `RangeError:
  regular expression too complex`, а не stack overflow. Тяжёлые generated
  property-тесты Test262 остаются вне курируемого среза и требуют отдельного
  аудита.
- Остаточные ограничения: RegExp emoji string properties требуют
  отсутствующего UCD-пакета; lazy quantifiers внутри lookbehind ограничены;
  Windows symlink runtime не проверялся (сборка win64 ok); true parallel FS
  I/O остаётся host backend; DAP/remote и UI run history/open tabs не
  реализованы; source maps не загружают внешние `url`-секции и не синтезируют
  Error.stack; Intl practical plural/collation/CLDR limits, расширенный Intl
  API — stub (английские данные новых форматтеров, 6 локалей, упрощённый
  `Segmenter`, `Locale.maximize/minimize` → `self`, локальных тестов на новые
  классы нет); GC generations/incremental и shape transitions — accepted debt.
- Браузерный `Worker` global/`importScripts` остаётся вне подмножества;
  полный CLDR/Intl в план не входит (используйте встроенные локали,
  `RegisterIntlLocale`/JSON и `IntlDefaultLocale`).

## 12. Подробные примеры реализованных возможностей JavaScript

Раздел закрывает пробелы между списком «Поддерживаемый JavaScript» в начале
руководства и уже приведёнными примерами host API. В блоках `js` ниже `JS` — это
текст скрипта (`UnicodeString`), который реальный хост выполняет как
`V := E.Evaluate(JS, 'name.js')`; completion value последнего выражения
доступен в `V`. `print` — host-расширение из раздела 4, поэтому его можно
использовать в этих скриптах. Микрозадачи `Promise`/`queueMicrotask` движок
опустошает сам в конце `Evaluate`; таймеры и внешние Promise по-прежнему
требуют host event loop (`ProcessDeferred`, раздел 8). Для WeakRef,
FinalizationRegistry, SharedArrayBuffer/Atomics, `normalize`, `Intl`,
worker-ов, FS, JSON helpers, GC и отладчика сохраняются подробные примеры из
разделов 2, 7.2–7.5, 8, 9 и 10.

### 12.1. Базовый синтаксис ES2015+: области, destructuring, spread, стрелки, шаблоны, числа, hashbang

`JS` выполняется как `V := E.Evaluate(JS, 'es6-syntax.js');`.

```js
// `let`/`const` живут в блочной области; обращение до инициализации даёт TDZ
// ReferenceError, а запись в const — TypeError. Оба перехватываются JS catch.
let outer = 1;
{
  try { print(early); } catch (e) { print(e.name); } // ReferenceError
  let early = 2;
  const fixed = 3;
  try { fixed = 4; } catch (e) { print(e.name); } // TypeError
  print(outer + ':' + early + ':' + fixed); // 1:2:3
}
print(outer); // 1: блочное `let` не перекрывает внешнее за пределами блока

// `for (let ...)` создаёт binding на итерацию, поэтому замыкания видят 0,1,2.
var closures = [];
for (let i = 0; i < 3; i++) closures.push(function () { return i; });
print(closures.map(function (f) { return f(); }).join(',')); // 0,1,2

// Destructuring: массивы, объекты, вложенные pattern-ы, rest и значения по
// умолчанию; присваивание и параметры catch используют тот же механизм.
let [first, second = 2, ...tail] = [1, undefined, 3, 4];
let { a, b: { c = 9 } = {}, ...other } = { a: 1, b: {}, x: 2, y: 3 };
print(first + ':' + second + ':' + tail.join(',')); // 1:2:3,4
print(a + ':' + c + ':' + Object.keys(other).join(',')); // 1:9:x,y
var pair = [0, 0];
[pair[0], pair[1]] = [8, 9]; // assignment target может быть выражением
try {
  throw { code: 7, info: [8, 9] };
} catch ({ code, info: [left, right] }) {
  print('catch:' + code + ':' + left + ':' + right);
}

// Default/rest/pattern-параметры: `length` функции считается до первого
// параметра со значением по умолчанию и не включает rest.
function join(head, sep = ':', ...rest) {
  return head + sep + rest.join(sep) + ':' + join.length;
}
print(join(1, '-', 2, 3)); // 1-2-3:1
function pattern({ a: pa, b = 3 }, [c, ...d]) {
  return pa + ':' + b + ':' + c + ':' + d.join(',');
}
print(pattern({ a: 4 }, [5, 6, 7])); // 4:3:5:6,7

// Spread: массив в массив/вызов/construct и объект в объект. Construct-spread
// работает с тем же синтаксисом, что и обычный `new`.
var combined = [0, ...pair, 3];
var literalCopy = { head: 1, ...{ mid: 2 }, tail: 3 };
function three(x, y, z) { return x + ':' + y + ':' + z; }
function Box(x, y) { this.sum = x + y; }
print(combined.join(',')); // 0,8,9,3
print(Object.keys(literalCopy).join(',')); // head,mid,tail
print(three(...[1, 2, 3])); // 1:2:3
print(new Box(...[4, 5]).sum); // 9

// Стрелочные функции лексически захватывают `this`/`arguments`, не имеют
// `prototype` и не пригодны как construct.
var makeAdder = base => x => base + x;
var holder = {
  x: 3,
  read: function () { var inner = () => this.x; return inner(); }
};
print(makeAdder(10)(5), holder.read()); // 15 3
try { new (() => 1)(); } catch (e) { print(e.name); } // TypeError

// Shorthand, method, computed key, computed get/set: ключ вычисляется в
// момент создания литерала, а method-синтаксис не является конструктором.
var key = 'dyn', accKey = 'acc';
var obj = {
  first,
  m() { return this.first; },
  [key]: 5,
  get [accKey]() { return this.saved; },
  set [accKey](v) { this.saved = v; }
};
obj[accKey] = 7;
print(obj.m(), obj[key], obj[accKey]); // 1 5 7

// Шаблоны: подстановки, вложенные шаблоны и tagged template с `strings.raw`
// (raw хранит исходные escape-последовательности без интерпретации).
var who = 'Corvus';
print(`hi ${who} ${1 + 2}`); // hi Corvus 3
print(`outer ${`inner ${who}`} end`);
var tag = function (strings, value) {
  return strings.raw[0] + '|' + value;
};
print(tag`a\nb${7}`); // a\nb|7

// Двоичные/восьмеричные литералы, **/**= и разделители разрядов.
var power = 2;
power **= 3;
print(0b1010, 0o17, 2 ** 3 ** 2, (2 ** 3) ** 2, 2 ** -1, power, 1_000_000);
```

Hashbang — отдельный случай: он допустим только самой первой строкой исходника
и обрабатывается лексером до обычного разбора.

```js
#!/usr/bin/env corvus
// Первая строка выше — комментарий для CLI, движок её пропускает.
print('hashbang ok');
```

### 12.2. Классы, private brand, static blocks и ES5 primitive wrappers

`JS` выполняется как `V := E.Evaluate(JS, 'classes-es5.js');`.

```js
// Базовый класс: конструктор, accessor-ы, обычный и static метод.
class Base {
  constructor(x) { this.x = x; }
  get value() { return this.x; }
  set value(v) { this.x = v; }
  m() { return 'Base'; }
  static tag() { return 'B'; }
}

// Производный класс: super в конструкторе/методе/static-методе, поля
// экземпляра и static-поля, private #name с brand-check, computed-имя,
// static block и private static-поле.
var methodName = 'm2';
class Child extends Base {
  #secret = 3;
  static #s = 5;
  field = this.value + 1;      // после super(x) this.value уже доступен
  static sfield = 10;
  static { this.ready = this.sfield + 1; }
  constructor(x) { super(x); this.#secret += x; }
  [methodName]() { return this.m() + ':' + this.#secret; }
  static tag() { return super.tag() + 'C'; }
  static get secret() { return this.#s; }
  hasSecret(o) { return #secret in o; }
  readSecret(o) { return o.#secret; }
}

var child = new Child(4);
print(child.x, child.value, child.field); // 4 4 5
print(child[methodName](), Child.tag(), Child.ready, Child.secret); // Base:7 BC 11 5
print(child instanceof Base, Object.getPrototypeOf(Child) === Base);
print(child.hasSecret(child), child.hasSecret({})); // true false
try { child.readSecret({}); } catch (e) { print(e.name); } // TypeError: brand
print(Object.keys(child).join(',')); // x,field — private storage не виден

// Computed get/set в классе имеют тот же протокол, что и в объектном литерале.
var propKey = 'label';
class Named {
  get [propKey]() { return this.stored; }
  set [propKey](v) { this.stored = v; }
}
var named = new Named();
named[propKey] = 'ok';
print(named[propKey]); // ok

// ES5 wrappers: `new String/Number/Boolean` создают объекты, вызов без `new`
// даёт примитив, `Object(primitive)` делает ToObject. В non-strict функции
// примитивный `this` боксится, в strict — остаётся примитивом.
var s = new String('ab'), n = new Number(5), b = new Boolean(false);
print(typeof s, s instanceof String, s.length, s[0], Object.keys(s).join(','));
print(n.valueOf(), b.valueOf(), typeof String(5), typeof Number('5'));
print(Object('xy').length, Object(7).valueOf(), Object(false).valueOf());
function looseThis() { return typeof this; }
function strictThis() { 'use strict'; return typeof this; }
print(looseThis.call(5), strictThis.call(5)); // object number
print(Object.prototype.toString.call(s), Object.prototype.toString.call(Math));

// ES5-нюансы-generic: ToUint32 для `length`, `apply(array-like)` и `split(limit)`,
// точные toFixed/toPrecision, сортировка hole-ов и валидация Date.parse.
var arrayLike = { length: -1 };
print(Array.prototype.push.call(arrayLike, 'x'), arrayLike.length,
  arrayLike[4294967295]); // 4294967296 4294967296 x
function add(a, c) { return a + c; }
print(add.apply(null, { length: 2, 0: 3, 1: 4 })); // 7
print('a,b,c'.split(',', 2.9).join('|')); // a|b
print((1.005).toFixed(2), (1e-7).toPrecision(3)); // 1.00 1.00e-7
var sorted = [undefined, 3, , 1];
sorted.sort();
print(sorted[0], sorted[1], sorted.hasOwnProperty(3)); // 1 3 false
print(isNaN(Date.parse('2016-13-01'))); // true
```

### 12.3. Symbol, iterator/`for...of`, генераторы, well-known символы и `Symbol.species`

`JS` выполняется как `V := E.Evaluate(JS, 'iterators-generators.js');`.

```js
// Symbol имеет identity, `Symbol.for` использует per-heap реестр.
var tag = Symbol('tag'), shared = Symbol.for('shared');
print(String(tag), tag === Symbol('tag'), shared === Symbol.for('shared'),
  Symbol.keyFor(shared)); // Symbol(tag) false shared true shared
var withSymbol = {};
withSymbol[tag] = 1;
print(Object.getOwnPropertySymbols(withSymbol)[0] === tag);

// Итератор: `for...of` вызывает next(), а при break/return — return().
var closed = false;
var iterable = {
  [Symbol.iterator]: function () {
    var i = 0;
    return {
      next: function () {
        return i < 3 ? { value: i++, done: false } : { done: true };
      },
      return: function () { closed = true; return { done: true }; }
    };
  }
};
for (var value of iterable) {
  if (value === 1) break;
  print('of:' + value);
}
print('closed:' + closed); // true

// Well-known символы меняют протоколы встроенных операций: приведение,
// toStringTag, instanceof, concat, with, dispatch строковых методов.
var primitive = {
  [Symbol.toPrimitive]: function (hint) { return hint === 'string' ? 'S' : 7; }
};
var tagged = { [Symbol.toStringTag]: 'Custom' };
function Marker() {}
Marker[Symbol.hasInstance] = function (v) { return v === 42; };
var spreadable = {
  0: 'a', 1: 'b', length: 2,
  [Symbol.isConcatSpreadable]: true
};
var matcher = {
  [Symbol.match]: function (str) { return 'M:' + str; },
  [Symbol.replace]: function (str, repl) { return repl + ':' + str; },
  [Symbol.search]: function (str) { return str.length; },
  [Symbol.split]: function (str) { return ['L', str]; },
  [Symbol.matchAll]: function (str) { return 'MA:' + str; }
};
print(String(primitive), +primitive); // S 7
print(Object.prototype.toString.call(tagged), 42 instanceof Marker);
print([0].concat(spreadable).join(',')); // 0,a,b
print('abc'.match(matcher), 'abc'.search(matcher),
  'abc'.split(matcher).join('|'), 'abc'.replace(matcher, 'X'),
  'abc'.matchAll(matcher)); // M:abc 3 L|abc X:abc MA:abc
var x = 10, scope = { x: 1, [Symbol.unscopables]: { x: true } };
with (scope) { print(x); } // 10: unscopables скрывает x из with
```

Генераторы и их протокол: `next(value)` передаёт значение в `yield`,
`return(value)`/`throw(value)` завершают или пробрасываются в генератор,
`yield*` делегирует iterable и возвращает его `return value`.

```js
function* basic() {
  var got = yield 1;
  yield 2;
  return 'done:' + got;
}
var it = basic();
print(JSON.stringify(it.next()), JSON.stringify(it.next(10)),
  JSON.stringify(it.next())); // {"value":1,...} {"value":2,...} {"value":"done:10",...}

function* inner() { yield 'a'; return 'inner'; }
function* outer() {
  var result = yield* inner();   // вернёт return value делегированного генератора
  yield result;
  yield* [1, 2];                  // delegation работает и с обычным iterable
}
print([...outer()].join(',')); // a,inner,1,2

function* catcher() {
  try { yield 1; } catch (e) { yield 'caught:' + e; }
}
var c = catcher();
c.next();
print(c.throw('boom').value); // caught:boom

// generator methods, %GeneratorFunction%, self-iterator и spread/call-spread.
var methods = { *values() { yield 5; } };
class Box {
  *values() { yield 6; }
  static *values() { yield 7; }
}
var p = basic();
print(methods.values().next().value, new Box().values().next().value,
  Box.values().next().value, p[Symbol.iterator]() === p);
try { new basic(); } catch (e) { print(e.name); } // TypeError
function concat(x, y) { return x + y; }
var g = inner(); g.next();
print(concat(...inner())); // aundefined: spread вычитал генератор до конца
print(JSON.stringify(g.return(9)).done); // true: return закрывает генератор
```

`Symbol.species` маршрутизирует производные объекты Array/Promise/RegExp;
`null` означает fallback на базовый конструктор, неконструктор даёт TypeError.

```js
class A extends Array {}
var a = new A();
a.push(1, 2);
print(a.map(function (v) { return v * 2; }) instanceof A); // true

function Custom(n) { this.n = n; }
Custom[Symbol.species] = Custom;
var source = [1, 2, 3];
source.constructor = Custom;
var mapped = source.map(function (v) { return v + 1; });
print(mapped.n, mapped.length, mapped[2]); // 3 3 4

function NullSpecies(n) { this.n = n; }
NullSpecies[Symbol.species] = null;
source.constructor = NullSpecies;
print(source.filter(function (v) { return v > 1; }) instanceof Array); // true

function BadSpecies(n) { this.n = n; }
BadSpecies[Symbol.species] = {};
source.constructor = BadSpecies;
try { source.map(function (v) { return v; }); }
catch (e) { print(e.name); } // TypeError

class P extends Promise {}
var p = new P(function (resolve) { resolve(1); });
var q = p.then(function (v) { return v + 1; });
print(q instanceof P, q instanceof Promise); // true true: species-aware then
```

### 12.4. `async`/`await`, `for await...of`, async iterators, async генераторы и helpers

`JS` выполняется как `V := E.Evaluate(JS, 'async-js.js');`. Completion
`Evaluate` уже включает дренаж микрозадач; если async-функция ждёт внешнего
Promise, хост продолжает её через `ProcessDeferred` (раздел 8).

```js
// async function/arrow/method: возвращают Promise, `await` приостанавливает
// продолжение и ассимилирует thenable; throw становится rejection.
var trace = [];
async function work(v) {
  trace.push('start');
  var result = await Promise.resolve(v);
  trace.push('got');
  return result + 1;
}
var obj = {
  value: 3,
  async method() { return this.value + await 2; }
};
class Box {
  constructor() { this.value = 5; }
  async method() { return this.value + await 1; }
  static async method() { return await 7; }
}
var arrow = async x => await x * 2;

async function flow() {
  print(await work(5)); // 6
  try { await Promise.reject('bad'); } catch (e) { print('caught:' + e); }
  print(await obj.method(), await new Box().method(), await Box.method(),
    await arrow(4)); // 5 6 7 8

  // Пользовательский async iterable: `next` возвращает Promise<result>.
  var asyncIterable = {
    [Symbol.asyncIterator]: function () {
      var i = 0;
      return {
        next: function () {
          return Promise.resolve(i < 3 ?
            { value: i++, done: false } : { done: true });
        },
        return: function () { return Promise.resolve({ done: true }); }
      };
    }
  };
  for await (var value of asyncIterable) print('async:' + value); // 0 1 2

  // Async-from-Sync: `for await` работает и с синхронным iterable, при этом
  // каждое значение (включая Promise) ассимилируется через await.
  function* syncValues() { yield 's1'; yield 's2'; }
  for await (var value of syncValues()) print('from-sync:' + value);
  for await (var value of [Promise.resolve('p'), 'q']) print('value:' + value);
}

// async function*: `yield`/`yield*` и `await` внутри; next/return/throw
// возвращают Promise<IteratorResult>. Несколько next() обрабатываются по очереди,
// без параллельного исполнения тела генератора.
async function* inner() {
  yield await Promise.resolve(1);
  yield* [2, 3];
  return 'inner-done';
}
async function* outer() {
  var result = yield* inner();
  yield result;
}
var holder = { async *values() { yield 9; } };

// Async iterator helpers: ленивые map/filter/take/drop/flatMap и терминальные
// toArray/forEach/some/every/find/reduce; `AsyncIterator.from` адаптирует iterable.
(async function () {
  await flow();
  for await (var value of outer()) print('ag:' + value); // 1 2 3 inner-done
  print((await holder.values().next()).value); // 9
  var it = outer();
  print(JSON.stringify(await it.next())); // {"value":1,"done":false}
  print((await it.return(99)).done); // true: return закрыл генератор

  var rolled = await AsyncIterator.from([1, 2, 3])
    .map(function (v) { return v * 2; })
    .filter(function (v) { return v > 2; })
    .take(1).toArray();
  print(rolled.join(',')); // 4
  print(await AsyncIterator.from([1, 2]).some(function (v) { return v === 2; }),
    await AsyncIterator.from([1, 2]).reduce(function (a, b) { return a + b; }, 0));
})().catch(function (e) { print('unexpected:' + e); });
```

### 12.5. `Promise`, `queueMicrotask`, современные Promise API, `Reflect` и unhandled rejection

`JS` выполняется как `V := E.Evaluate(JS, 'promise-reflect.js');`.

```js
// queueMicrotask и Promise-реакции — FIFO-очередь микрозадач движка.
// Evaluate дренирует её перед возвратом, поэтому print-ы ниже уже в порядке.
queueMicrotask(function () { print('micro'); });
Promise.resolve('p').then(function (v) { return v + '!'; })
  .then(function (v) { print('then:' + v); })
  .catch(function (e) { print('never:' + e); });
Promise.reject('bad').catch(function (e) { print('catch:' + e); });
new Promise(function (resolve) { resolve(3); })
  .then(function (v) { print('ctor:' + v); });

// thenable-ассимиляция: `then` вызывается один раз с resolve/reject.
Promise.resolve({ then: function (resolve) { resolve(8); } })
  .then(function (v) { print('thenable:' + v); });

// Современные комбинаторы и утилиты: all/race/allSettled/any, finally,
// withResolvers, try. rejected any без успеха даёт AggregateError.
Promise.all([Promise.resolve(1), 2]).then(function (v) { print('all:' + v.join(',')); });
Promise.race([Promise.resolve('first'), new Promise(function () {})])
  .then(function (v) { print('race:' + v); });
Promise.resolve(1).finally(function () { print('finally:fulfilled'); });
Promise.allSettled([Promise.resolve(1), Promise.reject(2)])
  .then(function (r) { print('settled:' + r[0].status + ',' + r[1].status); });
Promise.any([Promise.reject(1), Promise.resolve(2)])
  .then(function (v) { print('any:' + v); });
var wr = Promise.withResolvers();
wr.promise.then(function (v) { print('withResolvers:' + v); });
wr.resolve(7);
Promise.try(function (x, y) { return x + y; }, 3, 4)
  .then(function (v) { print('try:' + v); });
```

`Reflect` предоставляет те же внутренние операции, что и Object API, но в
виде булевых результатов/значений; `setPrototypeOf` отклоняет цикл.

```js
// Reflect.get/set с явным receiver: чтение/запись идут через прототип receiver-а.
var target = { a: 1 }, receiver = { a: 10 };
print(Reflect.get(target, 'a', receiver)); // 10
print(Reflect.set(target, 'a', 5, receiver), target.a, receiver.a); // true 1 5

// Остальные ловушки: has/ownKeys/descriptor/defineProperty/apply/construct,
// get/setPrototypeOf и deleteProperty.
var sym = Symbol('r');
var obj = { x: 1 };
obj[sym] = 2;
print(Reflect.has(obj, 'x'), Reflect.ownKeys(obj).indexOf(sym) >= 0);
print(Reflect.defineProperty(obj, 'y', { value: 3, enumerable: true }), obj.y);
print(Reflect.getOwnPropertyDescriptor(obj, 'x').value);
function sum(a, b) { this.result = a + b; }
print(Reflect.apply(function (a, b) { return a + b; }, null, [2, 3])); // 5
var made = Reflect.construct(sum, [4, 5]);
print(made.result, made instanceof sum); // 9 true
print(Reflect.getPrototypeOf(obj) === Object.prototype);
print(Reflect.setPrototypeOf(obj, { tag: true }), obj.tag);
print(Reflect.deleteProperty(obj, 'y'), Reflect.has(obj, 'y')); // true false

// Оба API отклоняют циклическую prototype-цепочку TypeError.
var left = {}, right = Object.create(left);
try { Object.setPrototypeOf(left, right); } catch (e) { print(e.name); }
try { Reflect.setPrototypeOf(left, right); } catch (e) { print(e.name); }
```

Unhandled rejection — host-событие, а не JS-метод: движок сообщает после drain
микрозадач. `reason` валиден только внутри callback-а; для сохранения — `Protect`.

```pascal
type
  TUnhandledProbe = class
  public
    Calls: Integer;
    LastReason: UnicodeString;
    procedure Handle(AEngine: TJSEngine; const AReason: TJSValue);
  end;

procedure TUnhandledProbe.Handle(AEngine: TJSEngine; const AReason: TJSValue);
begin
  Inc(Calls);
  // Причину нельзя хранить как TJSValue после выхода: она не защищена GC.
  if AReason <> nil then
    LastReason := AReason.ToString;
end;

var
  E: TJSEngine;
  Probe: TUnhandledProbe;
begin
  E := TJSEngine.Create;
  Probe := TUnhandledProbe.Create;
  try
    E.OnUnhandledRejection := @Probe.Handle;
    E.Evaluate('Promise.reject("boom");', 'unhandled.js');
    // После Evaluate: Probe.Calls = 1, E.UnhandledRejectionCount = 1,
    // Probe.LastReason = 'boom'.
  finally
    Probe.Free;
    E.Free;
  end;
end;
```

### 12.6. `Map`/`Set`/Weak-коллекции, `getOrInsert*`, Set methods, groupBy и Iterator helpers

`JS` выполняется как `V := E.Evaluate(JS, 'collections-modern.js');`.

```js
// Map/Set: вставка, поиск, удаление, итерация entries/keys/values; NaN и -0
// каноникализуются по SameValueZero.
var map = new Map([['a', 1], ['b', 2]]);
map.set('c', 3);
print(map.size, map.get('a'), map.has('z'), map.delete('b')); // 3 1 false true
var entries = [];
for (var entry of map) entries.push(entry[0] + ':' + entry[1]);
print(entries.join(',')); // a:1,c:3

var set = new Set([1, 2, 2, NaN]);
set.add(-0);
print(set.size, set.has(NaN), set.has(0)); // 3 true true

// Weak-коллекции требуют object или незарегистрированный symbol; `Symbol.for`
// нельзя использовать как weak-ключ. WeakMap использует ephemeron-семантику:
// значение живёт только пока жив ключ.
var key = {};
var weakMap = new WeakMap([[key, 5]]);
var weakSet = new WeakSet([key]);
var symKey = Symbol('wk');
weakMap.set(symKey, 1);
weakSet.add(symKey);
print(weakMap.get(key), weakSet.has(key), weakMap.get(symKey)); // 5 true 1
try { weakMap.set(Symbol.for('r'), 1); }
catch (e) { print(e.name); } // TypeError

// getOrInsert возвращает существующее значение или вставляет аргумент;
// getOrInsertComputed вызывает callback(key) только при отсутствии ключа.
print(map.getOrInsert('a', 99), map.getOrInsert('d', 4),
  map.getOrInsertComputed('e', function (k) { return k.length; })); // 1 4 1
print(weakMap.getOrInsert(key, 50),
  weakMap.getOrInsertComputed(symKey, function () { return 'computed'; })); // 5 1

// ES2024 groupBy: Object.groupBy даёт null-prototype объект, Map.groupBy — Map.
var people = [{ age: 17 }, { age: 20 }, { age: 17 }];
var grouped = Object.groupBy(people, function (p) { return p.age; });
var mapGrouped = Map.groupBy(people, function (p) { return p.age; });
print(grouped[17].length, Object.getPrototypeOf(grouped) === null);
print(mapGrouped.get(17).length, mapGrouped instanceof Map); // 2 true

// ES2025 Set methods: теоретико-множественные операции и set-like объекты.
var sa = new Set([1, 2, 3]), sb = new Set([3, 4]);
print(sa.union(sb).size, sa.intersection(sb).size,
  sa.difference(sb).size, sa.symmetricDifference(sb).size); // 4 1 2 3
print(sa.isSubsetOf(sa), sa.isSupersetOf(new Set([1, 2])),
  sa.isDisjointFrom(new Set([9]))); // true true true

// Синхронные Iterator helpers: map/filter/take/drop/flatMap и терминальные
// toArray/forEach/some/every/find/reduce. Iterator.from адаптирует iterable.
var piped = [1, 2, 3].values()
  .map(function (v) { return v * 2; })
  .filter(function (v) { return v > 2; })
  .take(1).toArray();
print(piped.join(',')); // 4
print(Iterator.from([4, 5]).toArray().join(','),
  [1, 2].values().reduce(function (a, b) { return a + b; })); // 4,5 3
```

### 12.7. ES2015–2017 statics, ES2019–2021 syntax, ES2019–2026 library, RegExp и BigInt

`JS` выполняется как `V := E.Evaluate(JS, 'library-modern.js');`.

Статики ES2015–2017 и синтаксис ES2019–2021 (numeric separators/hashbang уже
показаны в 12.1):

```js
// Number: строгие проверки и парсеры без неявного ToNumber.
print(Number.isFinite(1), Number.isFinite('1'), Number.isNaN(NaN),
  Number.isNaN('NaN'));
print(Number.isInteger(5), Number.isInteger(5.5),
  Number.isSafeInteger(9007199254740992)); // true false false
print(Number.parseInt('  -42px'), Number.parseInt('11', 2),
  Number.parseFloat('-1.25e2x')); // -42 3 -125

// Math: ES2015-дополнения; clz32/imul используют ToUint32.
print(Math.trunc(-4.7), Math.sign(-3), Math.cbrt(-27), Math.hypot(3, 4));
print(Math.log2(1024), Math.log10(1000), Math.expm1(0), Math.log1p(0),
  Math.clz32(1), Math.imul(2, 4), Math.fround(1.337));

// Array: from/of, поиск, заполнение, копирование и новые итераторы.
print(Array.from('ab').join(','), Array.of(1, 2, 3).join(','));
print([1, 2, 3].find(function (v) { return v > 1; }),
  [1, 2, 3].findIndex(function (v) { return v > 1; }));
print([1, 2, 3].fill(7, 1, 2).join(','),
  [1, 2, 3].copyWithin(0, 2).join(','));
print([1, 2].entries().next().value.join(','),
  [1, 2].keys().next().value, [1, 2].values().next().value,
  [NaN].includes(NaN));

// Object и String: ES2015-статики и методы.
var target = Object.assign({ a: 1 }, { b: 2 });
var sym = Symbol('s');
target[sym] = 3;
print(Object.is(NaN, NaN), Object.is(0, -0), Object.keys(target).join(','));
print(Object.values(target).join(','), Object.entries(target).length,
  Object.getOwnPropertySymbols(target)[0] === sym);
print(Object.getOwnPropertyDescriptors(target).a.value);
var proto = { y: 2 };
Object.setPrototypeOf(target, proto);
print(Object.getPrototypeOf(target) === proto);
print('abcabc'.includes('bc'), 'abc'.startsWith('ab'), 'abc'.endsWith('bc'),
  'ab'.repeat(2), '😀'.codePointAt(0), '5'.padStart(3, '0'),
  '5'.padEnd(3, '0'));
print(String.raw`a\n${1}b`); // a\nb с буквальным backslash-n

// ES2019–2021 syntax: optional catch binding, ??, логические присваивания,
// optional chaining (member/computed/call).
try { throw null; } catch { print('caught-without-binding'); }
var missing = null;
print(missing?.x, missing?.['x'], (missing?.f)?.(), missing ?? 'fallback');
var on = false, count = 1, empty = null;
on ||= true;
count &&= 2;
empty ??= 3;
print(on, count, empty); // true 2 3
```

Библиотека ES2019–2026 (кроме Promise/Set/Iterator/groupBy, показанных выше):

```js
// globalThis и неизменяющие Array-методы: исходный массив остаётся прежним.
print(globalThis === this);
var arr = [3, 1, 2, 4];
print(arr.at(-1), arr.findLast(function (v) { return v % 2; }),
  arr.findLastIndex(function (v) { return v % 2; }));
print(arr.toSorted().join(','), arr.toReversed().join(','),
  arr.toSpliced(1, 2, 9).join(','), arr.with(0, 8).join(','),
  arr.join(','));
print([1, [2, [3, 4]]].flat().join(','),
  [1, 2].flatMap(function (v) { return [v, v * 2]; }).join(','));

// Object/String: fromEntries/hasOwn, well-formed строки, replaceAll, matchAll.
print(Object.fromEntries([['a', 1], ['b', 2]]).a,
  Object.hasOwn({ x: 1 }, 'x'), Object.hasOwn(Object.create({ y: 1 }), 'y'));
var broken = 'a\uD800b';
print(broken.isWellFormed(), broken.toWellFormed().length,
  JSON.stringify(broken)); // false ... "\ud800" в JSON
print('  x  '.trimStart() + '|', '  x  '.trimEnd(),
  'a.b'.replaceAll('.', '-'),
  Array.from('a1a2'.matchAll(/\d/g)).map(function (m) { return m[0]; }).join(','));
print(String.fromCodePoint(0x1F600).length, Symbol.matchAll !== undefined);

// Error/AggregateError/Math: cause, bucket ошибок, f16 и точная сумма.
var err = new Error('message', { cause: 42 });
var agg = new AggregateError([1, 2], 'agg');
print(err.cause, Error.isError(err), agg.errors.join(','), agg instanceof Error);
print(Math.f16round(1.337), Math.sumPrecise([0.1, 0.2, 0.3]));
```

RegExp: sticky `y`, `s`, named groups, `d`, lookbehind, `u`/`v`, property
escapes, duplicate groups, inline modifiers и `RegExp.escape`.

```js
// `y` привязан к lastIndex; при неудаче lastIndex сбрасывается в 0.
var sticky = /a/y;
sticky.lastIndex = 1;
print(sticky.exec('ba')[0], sticky.lastIndex, sticky.flags); // a 2 y

// `s` заставляет '.' матчить перевод строки; `d` добавляет indices.
print(/a.b/s.test('a\nb'), /a.b/.test('a\nb'));
var match = /(?<year>\d{4})-(?<month>\d{2})/d.exec('2026-12');
print(match.groups.year, match.indices.groups.month.join('-')); // 2026 4-6

// Lookbehind, Unicode code point, property escapes, v-наборы и inline-модификаторы.
print(/(?<=a)b/.test('ab'), /(?<!a)b/.test('cb'));
print(/^.$/u.test('😀'), /\p{Script=Greek}/u.test('α'),
  /^[\p{L}&&\p{Lu}]$/v.test('A'), /(?i:a)/.test('A'));
print(/(?<x>a)|(?<x>b)/u.exec('b').groups.x); // b: duplicate named groups
print(RegExp.escape('a.b*c(d)')); // a\.b\*c\(d\)
```

BigInt: литералы, арифметика/сравнения/битовые операции, приведение и wrap.

```js
// BigInt не смешивается с Number в арифметике; `==` допускает сравнение,
// `===` — нет. `asIntN`/`asUintN` отрезают до N бит.
var big = 9007199254740993n;
print(0b101n, 0o17n, 1_000n, typeof 1n, big > 9007199254740992);
print(7n / 2n, 7n % 3n, 2n ** 8n, 6n & 3n, 6n | 3n, ~5n, 1n << 5n);
print(1n == 1, 1n === 1, BigInt('0x1f'), BigInt.asIntN(8, 255n),
  BigInt.asUintN(8, -1n)); // true false 31 -1 255
try { 1n + 1; } catch (e) { print(e.name); } // TypeError
```

### 12.8. Буферы/typed arrays, Proxy, proper tail calls, `using`/`await using`

`JS` выполняется как `V := E.Evaluate(JS, 'binary-proxy-resources.js');`.

```js
// ArrayBuffer + DataView: байты, multibyte, BigInt и Float16.
var buffer = new ArrayBuffer(8);
var u8 = new Uint8Array(buffer);
u8[0] = 255; u8[1] = 128;
var view = new DataView(buffer);
view.setUint16(2, 0x1234);
view.setBigInt64(0, -1n);
print(u8.length, u8[0], u8[1], view.getUint16(2), view.getBigInt64(0));
print(new Int8Array([255, -1]).join(','),
  new Uint8ClampedArray([300, -1]).join(','),
  new BigInt64Array([1n, -1n]).join(','),
  new BigUint64Array([-1n])[0]);
var f16 = new Float16Array([1.5, -2.25, 65504]);
var dv16 = new DataView(new ArrayBuffer(2));
dv16.setFloat16(0, 1.5);
print(f16.join(','), Float16Array.BYTES_PER_ELEMENT, dv16.getFloat16(0));

// base64/hex: toBase64/fromBase64/toHex/fromHex и in-place setFrom* с отчётом
// `{read, written}`.
var bytes = new Uint8Array([72, 105, 33]);
var target = new Uint8Array(4);
print(bytes.toBase64(), Uint8Array.fromBase64('SGkh').join(','),
  bytes.toHex(), Uint8Array.fromHex('486921').join(','));
var report = target.setFromBase64('SGkh');
print(report.read, report.written, target.join(',')); // 3 3 72,105,33,0

// Resizable/transferable: resize меняет byteLength и length view; transfer
// делает исходный buffer detached; transferToFixedLength снимает resizable.
var resizable = new ArrayBuffer(4, { maxByteLength: 8 });
var aligned = new Uint8Array(resizable);
resizable.resize(6);
var moved = resizable.transfer(5);
var fixed = moved.transferToFixedLength(3);
print(resizable.byteLength, resizable.resizable, resizable.detached,
  aligned.byteLength, moved.byteLength, fixed.byteLength, fixed.resizable);
print(aligned[0]); // undefined: view detached вместе с исходным buffer-ом
```

`Proxy` перехватывает полный набор операций; обработчик обязан соблюдать
invariants (например, `get`/`set` возвращают корректные значения,
`ownKeys`/`getOwnPropertyDescriptor` не скрывают non-configurable свойства).

```js
var target = { a: 1 };
var p = new Proxy(target, {
  get: function (t, k) { return k === 'a' ? 10 : t[k]; },
  set: function (t, k, v) { t[k] = v * 2; return true; },
  has: function (t, k) { return k === 'virtual' || k in t; },
  deleteProperty: function (t, k) { delete t[k]; return true; },
  ownKeys: function () { return ['a', 'b']; },
  getOwnPropertyDescriptor: function (t, k) {
    return { value: t[k], writable: true, enumerable: true, configurable: true };
  },
  defineProperty: function (t, k, desc) {
    return Reflect.defineProperty(t, k, desc);
  },
  getPrototypeOf: function () { return Object.prototype; },
  isExtensible: function () { return true; },
  apply: function (t, thisArg, args) { return t(args[0]) * 2; },
  construct: function (t, args) { return { y: args[0] }; }
});
print(p.a, Object.keys(p).join(','), 'virtual' in p); // 10 a,b true
p.c = 3;
print(target.c); // 6: set-ловушка удвоила значение
var fn = new Proxy(function (x) { return x + 1; }, {
  apply: function (t, th, args) { return t(args[0]) * 2; }
});
var Ctor = new Proxy(function (x) { this.x = x; }, {
  construct: function (t, args) { return { y: args[0] }; }
});
print(fn(3), new Ctor(7).y); // 8 7
var revocable = Proxy.revocable({ z: 1 }, {});
print(revocable.proxy.z, typeof revocable.revoke);
revocable.revoke();
try { print(revocable.proxy.z); } catch (e) { print(e.name); } // TypeError
```

Proper tail calls работают в strict mode для прямого `return call(...)` —
глубокий рекурсивный цикл не растёт стек.

```js
'use strict';
function count(n) {
  if (n <= 0) return 'done';
  return count(n - 1); // хвостовой вызов: стек не растёт
}
function even(n) { if (n === 0) return true; return odd(n - 1); }
function odd(n) { if (n === 0) return false; return even(n - 1); }
print(count(100000), even(100001)); // done true
```

`using` вызывает `Symbol.dispose` в reverse-order при выходе из блока,
включая return/throw; при ошибке disposal и тела создаётся `SuppressedError`.
`await using` только в async-контексте и ждёт `Symbol.asyncDispose`.

```js
var log = [];
{
  using first = { [Symbol.dispose]: function () { log.push('first'); } };
  using second = { [Symbol.dispose]: function () { log.push('second'); } };
  log.push('body');
}
print(log.join(',')); // body,second,first: disposal в обратном порядке

try {
  {
    using q = { [Symbol.dispose]: function () { throw 'dispose'; } };
    throw 'body';
  }
} catch (e) {
  print(e instanceof SuppressedError, e.error, e.suppressed);
  // true body dispose: error — исходная ошибка, suppressed — ошибка disposal
}

(async function () {
  var asyncLog = [];
  async function f() {
    await using a = {
      [Symbol.asyncDispose]: async function () {
        await Promise.resolve();
        asyncLog.push('a');
      }
    };
    await using b = { [Symbol.dispose]: function () { asyncLog.push('b'); } };
    asyncLog.push('body');
  }
  await f();
  print(asyncLog.join(',')); // body,b,a
  try {
    await (async function () {
      await using q = {
        [Symbol.asyncDispose]: function () { throw 'async-dispose'; }
      };
      throw 'body';
    })();
  } catch (e) {
    print(e instanceof SuppressedError, e.error, e.suppressed);
  }
})().catch(function (e) { print('unexpected:' + e); });
```

### 12.9. ES2015 modules: `import`/`export`, dynamic `import()`, `import.meta`, JSON, TLA

Host API модулей (`EvaluateModule`, `OnModuleResolve`, `OnModuleLoad`,
`OnModuleImportMeta`, подписка на Promise<namespace>) описан в разделе 2;
здесь показана только JS-часть графа. Хост должен вернуть исходники для
`dep.js`, `extra.js` и `config.json` из `OnModuleLoad`, заполнить metadata в
`OnModuleImportMeta` (в примере — `url = "app://modules/" + specifier` и
`hostTag = "host"`) и вызвать:

```pascal
P := E.EvaluateModule(MainSource, 'main.js'); // P — Promise<namespace>
```

```js
// main.js: статический import live binding-ов, import attributes/JSON,
// dynamic import() и top-level await.
import { answer, inc, counter } from './dep.js';
import config from './config.json' with { type: 'json' };
const extra = await import('./extra.js');              // Promise<namespace>
const delayed = await Promise.resolve(1);
inc();                                                  // live binding counter
export const result = answer + delayed + counter + extra.value + config.bonus;
export const meta = {
  url: import.meta.url,                                 // заполняется в OnModuleImportMeta
  hostTag: import.meta.hostTag                          // заполняется в OnModuleImportMeta
};
print(result, meta.url, meta.hostTag);                  // 52 app://modules/main.js host
```

```js
// dep.js: `counter` — живой binding; импортёр увидит инкремент после inc().
export const answer = 42;
export let counter = 0;
export function inc() { counter++; }
```

```js
// extra.js: namespace dynamic import() доступен как объект с `value`.
export const value = 3;
```

```json
{ "bonus": 5 }
```

`import.meta` — стабильный null-prototype объект модуля; запись в него
допустима. Namespace тоже null-prototype и кэшируется по каноническому
specifier. Ошибки загрузки/link/evaluations dynamic import приходят rejection,
статические — синхронными исключениями; top-level await продолжается через
микрозадачи/`ProcessDeferred`. Подробности и полный host-код — раздел 2.

### 12.10. Расширенный `Intl` API (stub-совместимость)

Кроме базовых `NumberFormat`/`DateTimeFormat`/`Collator`/`PluralRules`,
реализован stub-совместимый набор `Locale`/`RelativeTimeFormat`/`ListFormat`/
`DisplayNames`/`Segmenter`/`DurationFormat`, `supportedValuesOf`,
`Intl.__corvusStub`, `PluralRules.selectRange` и расширения
`NumberFormat`/`DateTimeFormat`. Новые форматтеры используют английские
данные, набор локалей остаётся шесть, `Segmenter` упрощён,
`Locale.maximize/minimize` возвращают `self`; локальных тестов на эти классы
в `tests/` пока нет.

```js
print(typeof Intl.Locale, typeof Intl.RelativeTimeFormat,
  typeof Intl.ListFormat, typeof Intl.DisplayNames,
  typeof Intl.Segmenter, typeof Intl.DurationFormat); // function × 6
print(Intl.__corvusStub); // true
print(Intl.supportedValuesOf('calendar').length > 0); // true
var seg = new Intl.Segmenter('en-US', {granularity: 'word'}).segment('a b');
print(seg.containing(0).segment); // a
print(new Intl.Locale('en-US').maximize().toString()); // en-US
print(new Intl.PluralRules('en-US').selectRange(1, 1)); // one
```

### 12.11. Координаты ошибки и RegExp legacy-статики

Сырые координаты последней синхронной ошибки доступны в
`LastErrorSource`/`LastErrorLine`/`LastErrorColumn`; при зарегистрированной
source map — в `LastErrorMappedSource`/`LastErrorMappedLine`/
`LastErrorMappedColumn`.

```pascal
try
  E.Evaluate('var x = ;', 'bad.js');
except
  on Ex: EJSSyntaxError do
  begin
    WriteLn(Ex.Message);
    WriteLn(E.LastErrorSource, ':', E.LastErrorLine, ':', E.LastErrorColumn);
  end;
end;
```

RegExp legacy-статики обновляются при `exec`/`test`:

```js
/a(b)/.exec('ab');
print(RegExp.lastMatch, RegExp.$1); // ab b
print(typeof RegExp.input, typeof RegExp.leftContext); // string string
```

Annex B HTML-комментарии (`<!--`, `-->`) разрешены только в Script goal;
`Function.prototype.toString` возвращает исходный текст функции (source
retention).

## 13. Ленивое разрешение неизвестных идентификаторов (`OnResolveUnknownIdentifier`)

Хук позволяет создавать JS-wrapper-ы Pascal-объектов по требованию: когда JS
читает идентификатор, которого нет ни в одном лексическом окружении, ни в
`with`, ни в глобальном объекте (включая его прототипы), движок вызывает
callback и передаёт ему имя. Хост ищет Pascal-объект; если находит — создаёт
или возвращает wrapper; если нет — возвращает `False`, и движок применяет
обычную семантику отсутствующего имени.

### 13.1. Публичный API

```pascal
type
  // AEngine — тот же экземпляр TJSEngine, в котором исполняется JS.
  // AName   — текст идентификатора (UTF-16, UnicodeString).
  // AValue  — out-значение: при результате True должно принадлежать heap-у
  //           этого движка (nil трактуется как undefined).
  // Результат True  — имя найдено, значение возвращается JS-коду.
  // Результат False — имя не найдено (AValue игнорируется).
  TJSResolveUnknownIdentifierEvent = function(AEngine: TJSEngine;
    const AName: UnicodeString; out AValue: TJSValue): Boolean of object;

  TJSEngine = class
  ...
    property OnResolveUnknownIdentifier: TJSResolveUnknownIdentifierEvent
      read FOnResolveUnknownIdentifier write FOnResolveUnknownIdentifier;
  end;
```

По умолчанию свойство равно `nil`: движок ведёт себя как обычно, а проверка
хука выполняется только на ветке неразрешённого имени (горячий путь
разрешения найденных имён не меняется).

### 13.2. Семантика

| Операция в JS | Поведение |
|---|---|
| `Doc` (чтение неизвестного имени) | Хук вызывается. `True` — значение возвращается и материализуется в глобальном свойстве; `False` — `ReferenceError: Doc is not defined`. |
| `typeof Doc` | Хук вызывается. `True` — строка типа значения; `False` — `'undefined'` без исключения. |
| `Doc()`, `new Doc()`, `Doc instanceof C`, `Doc + 1` | Это чтения имени: хук вызывается. |
| `Doc += 1`, `++Doc`, `Doc++` | Сначала чтение через хук; после материализации запись идёт в глобальное свойство. |
| `Doc` уже найден (local/param/`let`/`var`/global/`with`) | Хук **не** вызывается, даже если значение `undefined`. |
| TDZ (`let x; ... x` до инициализации) | Прежний `ReferenceError` без хука. |
| `Doc = 1` (чистое присваивание) | Хук **не** вызывается: в non-strict создаётся обычный глобал, в strict — `ReferenceError`. |
| `delete Doc` | Хук **не** вызывается. Если `Doc` уже материализован, свойство удаляется (`configurable = true`), и следующее чтение снова вызывает хук. |
| `globalThis.Doc`, `this.Doc` | Хук **не** вызывается: это доступ к свойству, а не разрешение идентификатора. |
| `for (Doc in obj)` / `for (Doc of it)` | Хук **не** вызывается: цель цикла — запись, а не чтение. |
| `eval("Doc")`, `Function("return Doc")()`, module-код | Хук вызывается, если поиск дошёл до глобального окружения (включая strict/модули). |
| `DebugGetVariable("Doc")` / `DebugVariableState` | Хук **не** вызывается. `DebugEvaluate` исполняет JS и может вызвать хук естественно. |

После успешного вызова (`True`) движок:

1. Проверяет, не создал ли callback сам свойство с этим именем через
   `SetGlobal`/define. Если свойство уже есть в глобальном объекте,
   используется существующее значение (значение `AValue` не перезаписывает
   его).
2. Иначе создаёт собственное свойство глобального объекта с
   `writable = true`, `enumerable = true`, `configurable = true`. Значение
   сразу становится GC-корнем через свойство глобального объекта — отдельный
   `Protect` не нужен.
3. Если глобальный объект не расширяемый и свойство создать не удалось,
   значение всё равно возвращается для текущего чтения, но не кэшируется:
   следующее чтение снова вызовет хук.

Отметим: отрицательный результат **не** кэшируется. Повторные чтения уже
материализованного имени идут обычным путём глобального объекта и хук больше
не вызывают; `Doc === Doc` и `globalThis.Doc === Doc` сохраняют identity.

### 13.3. Контракт callback-а

- Callback выполняется **синхронно в потоке движка** во время исполнения VM.
- **Запрещено** вызывать из callback-а `Evaluate`, `ExecuteFile`,
  `EvaluateModule`, `ProcessDeferred`, `CollectGarbage` (реентрантность и GC
  во время нативного callback-а недопустимы).
- Создавайте значения только в heap-е **этого** движка:
  `AEngine.NewNumber/NewString/NewBoolean/NewObject/NewArray/WrapObject`
  и т.п. Значения из другого `TJSEngine` недопустимы.
- Возвращаемый `TJSValue` принадлежит этому движку; `nil` при `True`
  трактуется как `undefined`.
- `EJSThrow` из callback-а пробрасывается как JS-исключение; свойство при
  этом **не** материализуется частично. Прочие Pascal-исключения
  распространяются наружу как обычно.
- Защита от рекурсии: повторный вход в разрешение неизвестного имени во время
  выполнения callback-а сразу возвращает `False`; флаг сбрасывается в
  `finally` даже при исключении.
- Манипуляции с Pascal-объектом (создание/поиск/освобождение) выполняйте
  только на потоке движка. Перед освобождением Pascal-объекта гарантируйте,
  что JS больше не имеет ссылок на wrapper, или вызовите `DetachObject`.
- Хук связан с конкретным `TJSEngine`: второй экземпляр без хука для того же
  имени получает `ReferenceError`; worker-движки хук хоста не наследуют.

### 13.4. Пример: реестр Pascal-объектов

Ниже — минимальный реестр, создаваемый хост-приложением. Он использует
наследник `TList` (без дженериков и динамических массивов — правила проекта).

```pascal
type
  // Описание одного зарегистрированного объекта приложения.
  THostEntry = class
  public
    Name: UnicodeString;      // имя, по которому к объекту обращается JS
    Obj: TObject;             // сам Pascal-объект (владелец — приложение)
    Wrapper: TJSObject;       // его JS-wrapper (nil до первого обращения)
  end;

  // Список записей — наследник TList, как требуется архитектурой проекта.
  THostEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): THostEntry;
    function FindByName(const AName: UnicodeString): THostEntry;
  end;

function THostEntryList.EntryAt(AIndex: Integer): THostEntry;
begin
  Result := THostEntry(Items[AIndex]);
end;

  THostBridge = class
  public
    Engine: TJSEngine;        // движок, для которого работает мост
    Entries: THostEntryList;  // принадлежит мосту, освобождается в деструкторе
    // Resolve вызывается движком при чтении неизвестного идентификатора.
    // AName  — имя идентификатора из JS (например, "Document" или "Doc").
    // AValue — out: сюда кладём wrapper-значение для JS.
    // False  — имя не зарегистрировано: движок выдаст ReferenceError.
    function Resolve(AEngine: TJSEngine; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
  end;

function THostEntryList.FindByName(const AName: UnicodeString): THostEntry;
var
  I: Integer;
begin
  Result := nil;
  // Линейный поиск: реестр небольшой, O(N) достаточен.
  for I := 0 to Count - 1 do
    if EntryAt(I).Name = AName then
      Exit(EntryAt(I));
end;
```

```pascal
function THostBridge.Resolve(AEngine: TJSEngine;
  const AName: UnicodeString; out AValue: TJSValue): Boolean;
var
  Entry: THostEntry;
begin
  // По умолчанию — не найдено; AValue не заполняем.
  AValue := nil;
  Result := False;

  // AEngine должен совпадать с движком моста: значения из чужого heap-а
  // возвращать нельзя.
  if AEngine <> Engine then
    Exit;

  // Ищем Pascal-объект по имени идентификатора.
  Entry := Entries.FindByName(AName);
  if Entry = nil then
    Exit; // False: движок применит обычную семантику отсутствующего имени.

  // Если wrapper ещё не создан — создаём и один раз регистрируем bindings.
  // Повторные чтения уже пойдут по глобальному свойству и сюда не попадут,
  // но кэш нужен и для случая delete + повторного чтения.
  if Entry.Wrapper = nil then
  begin
    Entry.Wrapper := AEngine.WrapObject(Entry.Obj);
    // BindProperty/BindMethod регистрируют свойства и методы Pascal-объекта.
    // ... (адаптеры приложения) ...
  end;

  // Возвращаем wrapper; True приведёт к материализации свойства Document
  // в глобальном объекте (writable/enumerable/configurable = true).
  AValue := Entry.Wrapper;
  Result := True;
end;
```

Подключение хука и запуск JS:

```pascal
Bridge := THostBridge.Create;
Bridge.Engine := E;
Bridge.Entries := THostEntryList.Create;
try
  DocEntry := THostEntry.Create;
  DocEntry.Name := 'Document';   // JS будет читать идентификатор Document
  DocEntry.Obj := AppDocument;   // владелец — приложение
  Bridge.Entries.Add(DocEntry);

  // Хук получает контекст TJSEngine и имя; возвращает Boolean + out TJSValue.
  E.OnResolveUnknownIdentifier := @Bridge.Resolve;

  E.Evaluate(
    'let doc = Document;' +          // первый доступ: хук создаёт wrapper
    'doc.title = "hello";' +         // обычный доступ к свойству wrapper-а
    'print(doc.title);' +            // hello
    'print(Document === doc);' +     // true: свойство уже материализовано
    'print(typeof MissingName);',    // undefined: хук вернул False
    'lazy.js');
finally
  E.OnResolveUnknownIdentifier := nil; // снять хук до освобождения объектов
  Bridge.Entries.Free;                 // освободить реестр и записи приложения
  Bridge.Free;
end;
```

### 13.5. Комментированные примеры JS-семантики

```js
// 1) Базовое ленивое чтение. Хост зарегистрировал Document -> wrapper.
let d1 = Document;               // хук вызван один раз, свойство создано
let d2 = Document;               // хук НЕ вызывается: свойство найдено
print(d1 === d2);                // true — стабильная identity
print(globalThis.Document === d1); // true — материализовано в глобальном объекте
print(Object.getOwnPropertyDescriptor(globalThis, 'Document').writable); // true
print(Object.getOwnPropertyDescriptor(globalThis, 'Document').enumerable); // true
print(Object.getOwnPropertyDescriptor(globalThis, 'Document').configurable); // true

// 2) Неизвестное имя: хук возвращает False.
try {
  let x = MissingName;           // ReferenceError: MissingName is not defined
} catch (e) {
  print(e instanceof ReferenceError); // true
}
print(typeof MissingName);       // 'undefined'; хук при этом вызывался
print('MissingName' in globalThis); // false — отрицательный результат не кэширован

// 3) Существующие имена имеют приоритет над хуком.
var local = 1;
print(local);                    // хук не вызывается — найден var
with ({ local: 42 }) {
  print(local);                  // 42; хук не вызывается — найдено в with
}
{
  try {
    print(tdz);                  // ReferenceError до инициализации let
  } catch (e) {}
  let tdz = 1;                   // TDZ: хук не вызывается
}

// 4) Материализация и запись.
Document.value = 5;              // пишет в свойство wrapper-а, не в хук
Document;                        // хук снова не вызывается
Document += 1;                   // чтение+запись уже материализованного свойства
++Document.count;                // инкремент свойства wrapper-а

// 5) Удаление материализованного свойства.
print(delete Document);          // true (configurable = true)
let again = Document;            // следующее чтение снова вызывает хук

// 6) Чистое присваивание и доступ к свойству глобального объекта.
// В non-strict Unknown = 7 создаёт обычный глобал БЕЗ вызова хука.
// В strict то же выражение бросает ReferenceError БЕЗ вызова хука.
print(globalThis.Document);      // доступ к свойству: хук НЕ вызывается
```

```js
// 7) Хук возвращает True с UndefinedValue: имя существует, значение undefined.
// Хост зарегистрировал Lazy как undefined — ReferenceError не возникает.
print(typeof Lazy);              // 'undefined'
print('Lazy' in globalThis);     // true — свойство материализовано

// 8) Callback сам создал свойство через SetGlobal:
// хук вернул True, но движок берёт уже существующее значение.
print(SelfMade);                 // значение, установленное callback-ом

// 9) Dynamic scope (eval/with): после разрешения Reference обновляется
// на глобальное окружение, поэтому strict-запись не даёт ложный ReferenceError.
eval('"use strict"; Doc.title = "via eval";');
print(Doc.title);                // via eval
```

### 13.6. Ограничения и не-цели

- Хук не превращает глобальный объект в Proxy: `globalThis.name`,
  `Object.getOwnPropertyNames`, `in` и подобные проверки не создают wrapper
  до первого чтения идентификатора.
- Отрицательные результаты не кэшируются; материализованное свойство
  кэшируется обычным глобальным свойством.
- `OnResolveUnknownIdentifier` — per-engine настройка; worker-движки
  (`TJSWorker`/`TJSWorkerManager`) её не наследуют.
- Отладочные `DebugGetVariable`/`DebugVariableState` не создают wrapper-ы
  как побочный эффект инспекции; `DebugEvaluate` исполняет JS и может вызвать
  хук.
- Автоматической синхронизации удаления/`DetachObject` Pascal-объекта с
  глобальным свойством нет: удаление свойства и вызов `DetachObject` —
  ответственность хоста.
- Если глобальный объект не расширяемый, значение не кэшируется и хук будет
  вызываться при каждом чтении (пока свойство не появится другим путём).

### 13.7. Ленивые host-свойства, индексированные свойства и кэш wrapper-ов

#### `OnResolveUnknownProperty`

```pascal
type
  // AOwner — wrapper-владелец (nil для корневого имени); AOwnerHost — его
  // Pascal-объект (nil для корня). AValue — значение этого движка; nil при
  // True трактуется как undefined.
  TJSResolveUnknownPropertyEvent = function(AEngine: TJSEngine;
    AOwner: TJSObject; AOwnerHost: TObject; const AName: UnicodeString;
    out AValue: TJSValue): Boolean of object;

  TJSEngine = class
  ...
    property OnResolveUnknownProperty: TJSResolveUnknownPropertyEvent
      read FOnResolveUnknownProperty write FOnResolveUnknownProperty;
  end;
```

Хук вызывается синхронно в потоке движка при чтении отсутствующего **обычного**
свойства на host-wrapper-е (`TJSHostObject`), после проверки собственных,
прототипных и индексированных свойств. Семантика:

- `True` + `AValue` — свойство разрешено. Если callback сам создал свойство на
  владельце (`BindProperty`/`BindMethod`), используется существующее свойство;
  иначе движок материализует `AValue` как собственное data-свойство владельца с
  `writable=true`, `enumerable=true`, `configurable=true`. `nil` при `True`
  трактуется как `undefined`.
- `False` — обычная семантика отсутствующего свойства (`undefined`); результат
  не кэшируется.
- Если владелец не расширяем, значение возвращается для текущего чтения без
  кэширования; следующее чтение снова вызывает хук.
- Материализованное свойство ведёт себя как обычное JS-свойство: сохраняет
  identity, участвует в `in`/`Object.keys`/`delete`/IC и удерживает wrapper
  через объект-владелец. Автоматической синхронизации с изменением
  Pascal-объекта нет: динамические свойства и свойства с setter-ом привязывайте
  через `BindProperty`/`BindIndexedProperty`.
- `EJSThrow` пробрасывается как JS-исключение без частичной материализации;
  реентрантный вызов во время callback-а возвращает `False`.
- Внутри callback-а запрещены `Evaluate`/`ExecuteFile`/`EvaluateModule`/
  `ProcessDeferred`/`CollectGarbage`; создавайте значения только в heap-е этого
  движка.

Если `OnResolveUnknownIdentifier` не назначен или вернул `False`, новый хук
вызывается с `AOwner = nil` и `AOwnerHost = nil` для корневого неизвестного
идентификатора. Это позволяет использовать один `OnResolveUnknownProperty` для
всей цепочки, включая `MyDocument`.

`OnResolveUnknownProperty` вызывается только при чтении; `set`/`delete`/`in`
для отсутствующих имён не перехватываются.

#### Кэш wrapper-ов

Все wrapper-ы, созданные через `WrapObject` (в том числе возвращённые
callback-ами и индексированными getter-ами), кэшируются движком в слабом
per-engine кэше. Повторный `WrapObject(Obj)` возвращает тот же живой
не-detached wrapper; после GC или `DetachObject`/`DetachHostObject` создаётся
новый. Кэш не является GC-корнем: wrapper жив, пока на него есть JS-ссылка,
`Protect` или свойство-владелец. Перед освобождением Pascal-объекта вызывайте
`DetachHostObject(Obj)` (или `DetachObject(Wrapper)`); если хост хранит
указатель на wrapper в Pascal-поле между вызовами, используйте `Protect`.

#### Индексированные свойства

```pascal
type
  TJSHostIndexedGetter = function(AObject: TObject;
    const AIndex: TJSValue): TJSValue of object;
  TJSHostIndexedSetter = procedure(AObject: TObject; const AIndex,
    AValue: TJSValue) of object;

procedure BindIndexedProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostIndexedGetter;
  ASetter: TJSHostIndexedSetter = nil);
```

Индексированное свойство не создаёт обычного JS-свойства. Для него работает
специальный синтаксис JS:

```js
MyDocument.Content.Page[12].Text = 'This is text';
let text = MyDocument.Content.Page[12].Text;
MyDocument.Content.Page[12] = otherPage;   // если задан setter
let c = MyDocument.Content.Counter[1] += 2;
let old = MyDocument.Content.Counter[1]++;
let now = ++MyDocument.Content.Counter[1];
```

- `Content.Page` без индекса (включая `Content['Page']` и `var p = Content.Page`)
  бросает `TypeError`.
- `Content.Page[12]` вызывает getter с `AIndex`, равным исходному
  `TJSValue`-значению (`number` 12, строка, boolean, `null`, объект, BigInt,
  Symbol и т.д.). Getter возвращает значение/wrapper; обёртка кэшируется
  движком.
- `Content.Page[12] = otherPage` вызывает setter с тем же исходным индексом и
  значением; если setter не задан, в strict-режиме бросается `TypeError`, в
  sloppy присваивание игнорируется.
- Составные операции (`+=`, `*=`, `&&=`, `||=`, `??=` и т.п.) и `++/--`
  вычисляют базовый объект и индекс один раз, вызывают getter и setter по
  одному разу. `delete Content.Page[12]` не поддерживается.
- Обычные объекты и массивы сохраняют стандартную семантику: специальный путь
  включается только для индексированного свойства host-wrapper-а.
- `in`/`Object.keys`/`for-in`/дескрипторы не перечисляют индексированные
  свойства; для перечислимого поведения используйте обычные свойства.
- В FPC published-индексированные свойства не допускаются компилятором, поэтому
  `BindPublished` не привязывает их автоматически — используйте
  `BindIndexedProperty` явно.

Пример host-моста с индексированным свойством `Page` приведён ниже; полный
пример ленивого DOM-дерева (`document.body.children[0]`) — в §8.3.14.

Пример host-моста:

```pascal
type
  TPage = class
  public
    Text: string;
  end;

  TContent = class
  private
    FPages: TList; // содержит TPage
  public
    function PageAt(AIndex: Integer): TPage;
    property Pages: TList read FPages;
  end;

  TBridge = class
  public
    Engine: TJSEngine;
    function GetText(AObject: TObject): TJSValue;
    procedure SetText(AObject: TObject; const AValue: TJSValue);
    function GetPage(AObject: TObject; const AIndex: TJSValue): TJSValue;
    procedure SetPage(AObject: TObject; const AIndex, AValue: TJSValue);
    function ResolveProp(AEngine: TJSEngine; AOwner: TJSObject;
      AOwnerHost: TObject; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
  end;

function TBridge.GetPage(AObject: TObject; const AIndex: TJSValue): TJSValue;
var
  P: TPage;
  W: TJSObject;
begin
  P := TContent(AObject).PageAt(Trunc(AIndex.ToNumber));
  W := Engine.WrapObject(P);
  Engine.BindProperty(W, P, 'Text', @GetText, @SetText);
  Result := W;
end;
```

```pascal
// При создании wrapper-а Content:
Engine.BindIndexedProperty(ContentWrapper, Content, 'Page',
  @Bridge.GetPage, @Bridge.SetPage);

// OnResolveUnknownProperty для Content:
// AOwnerHost = TDocument => возвращаем wrapper TDocument.Content с уже
// привязанным индексированным свойством Page.
```

```js
MyDocument.Content.Page[12].Text = 'This is text';
print(MyDocument.Content.Page[12].Text); // This is text
```
