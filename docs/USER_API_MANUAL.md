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
  disposal и `SuppressedError`;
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
- ES2019–ES2026 library: `globalThis`, `Array.at/findLast/findLastIndex/
  flat/flatMap/toSorted/toReversed/toSpliced/with`, `Object.fromEntries/
  hasOwn/groupBy`, `Map.groupBy`, `String.trimStart/trimEnd/replaceAll/
  matchAll/isWellFormed/toWellFormed`, `Symbol.matchAll`, Iterator helpers,
  `RegExp.escape`, `Error.cause/isError`, `AggregateError`, `Math.f16round/
  sumPrecise`, `Promise.finally/allSettled/any/withResolvers/try`, Set methods,
  Map/WeakMap `getOrInsert*`, well-formed JSON, `String.fromCodePoint` и RegExp `s`/named groups/
  lookbehind/`d`, `u`/`v`, `\p{...}`/`\P{...}`, duplicate named groups,
  inline modifiers и Symbol dispatch;
- top-level await в ES2015-модулях (ASY-4): module evaluation возвращает
  Promise<namespace>, продолжение — через микрозадачи/`ProcessDeferred`;
- dynamic `import()` и `import.meta` (MOD-4): Promise<namespace>, referrer,
  rejected Promise на load/link/eval-ошибках и host-заполняемый metadata;
- import attributes/JSON-модули (MOD-5): `with { type: "json" }`, dynamic
  options и default-export JSON-значения;
- `0b…`/`0o…`, оператор `**`/`**=`, RegExp-флаг `y` (`sticky`/`flags`);
- `BigInt` (литералы, арифметика/сравнения/битовые, `asIntN`/`asUintN`);
- `ArrayBuffer`, `DataView` и typed arrays, включая `BigInt64Array`/
  `BigUint64Array`, `Float16Array`, base64/hex-методы `Uint8Array` и
  resizable/transferable buffers;
- `Proxy`/`Proxy.revocable`: полный набор ловушек и invariant-матрица
  Test262 (nested target, observable order, defineProperty/getOwnPropertyDescriptor/set).

Пока **не реализованы**: `Intl`, `String.prototype.normalize`,
`WeakRef`/`FinalizationRegistry`, worker-потоки, `SharedArrayBuffer`/`Atomics`
и immutable ArrayBuffer. ES2015-модули (`import`/`export`)
и top-level await реализованы; backlog крупных этапов —
`docs/FUTURE_ES_FEATURES.md`.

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

Пример:

```pascal
type
  TModuleHost = class
  public
    Engine: TJSEngine;
    procedure Resolve(AEngine: TJSEngine; const ASpecifier, AReferrer:
      UnicodeString; var AResolved: UnicodeString);
    procedure Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      var ASource: UnicodeString; var AFound: Boolean);
  end;

procedure TModuleHost.Resolve(AEngine: TJSEngine; const ASpecifier,
  AReferrer: UnicodeString; var AResolved: UnicodeString);
begin
  AResolved := ASpecifier;
end;

procedure TModuleHost.Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
  var ASource: UnicodeString; var AFound: Boolean);
begin
  AFound := ASpecifier = 'app.js';
  if AFound then
    ASource := 'export const answer = 42;';
end;

E.OnModuleResolve := @Host.Resolve;
E.OnModuleLoad := @Host.Load;
P := E.EvaluateModule(
  'import {answer} from "app.js"; export const result = answer + 1;',
  'main.js');
// P — Promise<namespace>. Подписка на then/catch, затем E.ProcessDeferred.
// Для асинхронного графа namespace появится после settle Promise.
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

## 4. Глобальные значения и функции

```pascal
function GetGlobal(const AName: UnicodeString): TJSValue;
procedure SetGlobal(const AName: UnicodeString; const AValue: TJSValue);
```

```pascal
E.SetGlobal('answer', E.NewNumber(42));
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

## 6. API Pascal-объектов

Движок не владеет Pascal-объектом: временем жизни управляет хост. Wrapper —
обычный `TJSObject`, который живёт по правилам GC.

```pascal
type
  TJSHostGetter = function(AObject: TObject): TJSValue of object;
  TJSHostSetter = procedure(AObject: TObject; const AValue: TJSValue) of object;
  TJSHostMethod = function(AObject: TObject; const AThis: TJSValue;
    AArgs: TJSValueList): TJSValue of object;
```

```pascal
function WrapObject(AObject: TObject): TJSObject;
function HasLiveWrapperForObject(AObject: TObject): Boolean;
procedure DetachObject(AWrapper: TJSObject);

procedure BindProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostGetter;
  ASetter: TJSHostSetter = nil; AEnumerable: Boolean = True;
  AConfigurable: Boolean = False);

procedure BindMethod(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; ACallback: TJSHostMethod;
  ALength: Integer = 0);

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
  `DetachObject(Wrapper)`: последующие обращения дадут `TypeError`.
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

- Авто-GC включён по умолчанию.
- `CollectGarbage` откладывается внутри нативного callback-а и активного
  исключения.
- **Контракт `Protect`:** нельзя хранить `TJSValue` в Pascal-поле, локальной
  структуре хоста или списке между вызовами `Evaluate` без `Protect` или без
  гарантированной достижимости из JS-объекта. Иначе значение может быть
  собрано GC, и обращение станет use-after-free. `UserData` не защищает
  значение и не является GC-корнем.
- После `DetachObject` wrapper больше не связан с Pascal-объектом; `UserData`
  не освобождается и не очищается движком — владелец должен сам определить
  его жизненный цикл до/после detach.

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

## 8. Очередь отложенных вызовов и timers (M13/M13.4/M17)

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
- `ProcessDeferred` нельзя вызывать при активных фреймах/нативном вызове или
  исключении: будет `EInvalidOp`.
- `PostMessage(callback, data)` эквивалентен отложенному вызову с одним
  аргументом `data`; возвращает token для `ClearDeferred`.
- **M13.4 / cross-thread:** `PostCall`/`PostMessage` можно вызывать из
  другого потока после того, как callback/this/args созданы и защищены
  (`Protect`) в потоке движка, а переданный `TJSValueList` больше не
  изменяется. Очередь защищена критической секцией; остальные методы
  `TJSEngine` (`Evaluate`, `ProcessDeferred`, отладчик, события) по-прежнему
  должны вызываться только из потока-владельца движка.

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
- `RequestCancel` — асинхронный флаг: UI может выставить его из другого потока,
  а исполняющий поток получит исключение на ближайшем safe point. После
  отмены вызовите `ResetCancel` перед следующим запуском.
- Бюджет — не замена event loop: долгий скрипт всё равно занимает поток, пока
  не сработает лимит. Для UI рекомендуется worker-поток или малый TimeLimitMs.
- `ProcessDeferred` проверяет бюджет для каждого callback и не оставляет
  очередь в некорректном состоянии при отмене.

### 8.1.1. Лимит памяти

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
- Для обмена UI ↔ worker используйте `PostCall`/`PostMessage`: callback,
  `this` и аргументы должны быть созданы и защищены `Protect` в потоке
  движка; очередь защищена критической секцией. Остальные методы движка из
  worker-потока не вызывайте.
- Результаты, которые worker должен вернуть в UI, не передавайте как
  `TJSValue` между разными движками. Сериализуйте их в строку/число/структуру
  хоста или создайте значения в целевом движке заново.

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
- [ ] Для длинных операций/поиска используется отдельный worker-движок и
  сериализованный обмен, а не прямой вызов одного `TJSEngine` из двух потоков.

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
- `WeakRef`/`FinalizationRegistry` — их в движке нет и они не эмулируются.

#### Полный пример: реестр документов

Ниже — самодостаточный каркас моста. `TDocBridge` хранит соответствие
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

## 9. Отладчик (M14/M57)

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
```

`OnDebugPause` вызывается синхронно из VM с причиной `dprBreakpoint`,
`dprStep`, `dprPause`, `dprEntry`, `dprCall`, `dprReturn`, `dprThrow` или
`dprException` (uncaught). В callback-е доступны кадры и переменные; хост
должен вызвать `DebugContinue`/`DebugStepInto`/`DebugStepOver`/
`DebugStepOut`/`DebugRunToLine`, иначе выполнение продолжится как после
`DebugContinue`. Если `OnDebugPause` не назначен, пауза сразу завершается.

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

Текущие ограничения: отладчик однопоточный, remote/DAP-протокол и
профилировщик не реализованы; пауза по нативным исключениям вне VM не
реализована.

## 10. Файловое расширение (M16/M23)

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
  отклоняются.
- `fs.exists(path)`, `fs.stat(path)` — `stat` отдаёт `size`, `mtime` (мс Unix
  epoch), `isFile`, `isDirectory`.
- `fs.remove(path)`, `fs.rename(old, new)`.
- `fs.mkdir(path)`, `fs.rmdir(path)`, `fs.readDir(path)`.

Пути относительны `FileSystemRoot`; absolute, `..`-выход и Unix-symlink-выходы
отклоняются. `writeFile`/`appendFile` требуют `fsoWrite`, создание нового файла
— ещё и `fsoCreate`; удаление — `fsoDelete`; список каталога — `fsoList`;
`exists/stat` — `fsoMeta`. Ошибки приходят как JS-исключения (`EJSThrow`).

`EnableFileSystem` можно вызвать повторно: старый `fs` отцепляется, root и
права заменяются. После `DisableFileSystem` глобальный `fs` удаляется, а уже
извлечённые JS-методы начинают выбрасывать «extension is disabled» (не падают
в нативном коде).

Async-формы принимают callback последним аргументом:

```javascript
fs.readFile('a.txt', function (err, data) { /* err === null при успехе */ });
fs.writeFile('b.txt', 'x', function (err) {});
fs.stat('b.txt', function (err, st) {});
```

Операция выполняется сразу, но callback ставится в per-engine deferred-очередь
и вызывается только из `ProcessDeferred`. Это async API по контракту, но не
параллельный I/O: настоящий worker I/O пока не реализован.

Ограничения текущей версии: текст UTF-8 без бинарного API; на Windows
symlink-проверка не реализована. Глобальных `require`, `process` или
`readFile/writeFile` вне `fs` нет.

## 11. Ограничения и рекомендации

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
  не API и не средство безопасности.
- Отладчик не является remote-сервером: `OnDebugPause` синхронный и
  однопоточный. Для UI/сетевого протокола нужен собственный слой.
- FS async-формы не создают фоновых потоков: callback-и выполняются только
  через `ProcessDeferred` в event loop хоста.
- Локальные bindings оптимизированы (`NameId` + sorted-index, единый lookup,
  Reference-кэш); публичный API при этом не менялся. Property lookup,
  global/with и host-объекты по-прежнему используют строковые ключи; для
  чувствительных к скорости мест проверяйте профиль.
  Ориентир внутреннего benchmark (`-O1`, машина разработки): lookup
  `TJSBindingList` на `N=256` — ~68 нс, `env_get` — ~128 нс, построение env —
  ~72 мкс, JS-level `sum N=256` — ~384 мс. Это не контракт API; подробности —
  `docs/BINDING_LOOKUP_PERFORMANCE.md`.
- Остаточные ES5.1-нюансы: RegExp имеет отдельные legacy/Unicode-case
  ограничения; дробный `Number.toString` для radix ≠ 10 является
  implementation-defined и ограничен 32 разрядами; `Date.parse` не принимает
  расширенные/сокращённые non-ES5 ISO-формы.
- `WeakMap`/`WeakSet` используют упрощённую ephemeron-семантику: значения
  `WeakMap` удерживаются, пока жива сама коллекция, а не только ключ.
  Незарегистрированные symbol-ключи разрешены и сохраняют identity; в текущей
  модели heap symbol-ы не собираются, поэтому их записи живут до `delete`/
  уничтожения коллекции.
- Symbol-значения не собираются GC: property map хранит внутренний строковый
  ключ, поэтому иначе терялась бы identity в `getOwnPropertySymbols`/
  `Reflect.ownKeys`. `Symbol.for`-реестр также является GC-корнем.
- `Symbol.match/replace/search/split/matchAll` вызываются соответствующими
  String-методами; `species` маршрутизирует Array/Promise/RegExp,
  `isConcatSpreadable`/`unscopables` учитываются встроенными путями.
- `Promise` репортит unhandled rejection через `OnUnhandledRejection`/счётчик
  после drain микрозадач; `LastError` остаётся каналом синхронной границы.
- Unicode RegExp: данные UCD 15.1; emoji string properties (`RGI_Emoji`,
  `Basic_Emoji`) не входят; `\q` с set-операциями/negated-классами
  отклоняется; duplicate named groups принимаются без полной статической
  проверки; именованные backrefs/`$<name>` требуют группы, объявленной
  раньше; forward-reference не разрешается; `u` и `v` взаимоисключающие;
  `i` для property escapes — BMP simple case folding.
- Continuation-матчер RegExp: простые кванторы (`a*`, `.*`, `[^z]*` и т.п.)
  обрабатываются итеративно и матчат 10^5+ code units; сложные
  grouped/alternation/lookbehind-паттерны защищены per-match лимитами и дают
  catchable `RangeError: regular expression too complex` вместо stack
  overflow. Полная explicit-stack переработка для 10^6 code units и тяжёлых
  generated property-тестов Test262 — отдельный spike (§24.5).
- `String.prototype.normalize`, `Intl`, `WeakRef`/
  `FinalizationRegistry` и worker-потоки остаются вне текущего подмножества.
