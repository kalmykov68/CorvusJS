# CorvusJS: реализованные возможности ES2015–ES2017

> Актуализировано 2026-12-21: W3-0 закрыт, Proxy/typed arrays/BigInt готовы;
> актуальные цифры Test262 и полный статус — в `docs/ARCHITECTURE.md`.

## Русский

В CorvusJS завершён этап M59–M61: движок закрыл практические возможности
ES2015–ES2017, которые не требуют крупного рефакторинга VM/компилятора.
База по-прежнему ECMA-262 5.1; ES5.1-срез Test262 полностью зелёный
(8087/8087 файлов, 15269/15269 запусков).

### Что добавлено

- **Синтаксис:** `0b1010`/`0o755`, оператор `**` и `**=`, RegExp-флаг `y`.
- **Symbol:** `Symbol.for/keyFor`, `description`, `Symbol.prototype`,
  well-known символы (`toPrimitive`, `toStringTag`, `hasInstance`, `match`,
  `replace`, `search`, `split`, `species`, `isConcatSpreadable`,
  `unscopables`).
- **Коллекции:** `Map`, `Set`, `WeakMap`, `WeakSet` с итераторами, `size`,
  `forEach`, `SameValueZero`; weak-ключи очищаются GC.
- **Promise:** конструктор, `then/catch`, `Promise.resolve/reject/all/race`,
  ассимиляция thenable, `queueMicrotask`. Микрозадачи выполняются движком
  автоматически в конце `Evaluate`/`ExecuteFile` и после callback-ов
  `ProcessDeferred`.
- **Reflect:** `get/set/has/ownKeys/deleteProperty/defineProperty/
  getOwnPropertyDescriptor/getPrototypeOf/setPrototypeOf/isExtensible/
  preventExtensions/apply/construct`.
- **Number/Math:** `isFinite/isNaN/isInteger/isSafeInteger/parseInt/parseFloat`,
  `MAX/MIN_SAFE_INTEGER`, `trunc/sign/cbrt/clz32/fround/imul/hypot/expm1/
  log1p/log2/log10/acosh/asinh/atanh/cosh/sinh/tanh`.
- **String:** `includes/startsWith/endsWith/repeat/codePointAt`,
  `padStart/padEnd`, `String.raw`.
- **Array:** `from/of`, `find/findIndex/fill/copyWithin/entries/keys/values/
  includes`.
- **Object:** `is/assign/setPrototypeOf/getOwnPropertySymbols/values/entries/
  getOwnPropertyDescriptors`.

### Пример

```js
const m = new Map([["a", 1], ["b", 2]]);
m.set("c", 3);
for (const [k, v] of m) print(k, v);

const s = new Set([1, 2, 2, 3]);
print(s.size); // 3

Promise.resolve(2)
  .then(x => x ** 10)
  .then(v => print("value", v)); // value 1024

const target = { x: 1 };
Reflect.set(target, "x", 2);
print(Reflect.get(target, "x")); // 2

print(0b1010, 0o755); // 10 493
```

### Ограничения

- `WeakMap`/`WeakSet` используют упрощённую ephemeron-семантику: значения
  `WeakMap` живут, пока жива коллекция, а не только ключ.
- Symbol-значения не собираются GC (иначе терялась бы identity в
  `getOwnPropertySymbols`/`Reflect.ownKeys`).
- Promise репортит unhandled rejection через `OnUnhandledRejection` и счётчик
  после drain микрозадач; `LastError` остаётся синхронной границей.
- Таймеры по-прежнему прокручивает host через `ProcessDeferred`; CLI/REPL
  их не крутят.
- Unicode RegExp (`s`, named groups, lookbehind, `d`, `u`, `v`, `\p{...}`)
  добавлен позже в практическом объёме (UCD 15.1, без emoji string
  properties); см. `ARCHITECTURE.md` §15.58–15.59. R-1: защита внедрена
  (итеративные простые кванторы + per-match RangeError); полная
  explicit-stack переработка длинных grouped-паттернов — отдельный spike
  (§24.5).
- Генераторы (`function*`, `yield`/`yield*`, `next/return/throw`, generator
  methods, `%GeneratorPrototype%`/`%GeneratorFunction%`, GC-трассировка и
  debugger-resume) реализованы; см. `ARCHITECTURE.md` §15.60.
- `async`/`await` (async functions/arrows/methods, `%AsyncFunction%`, Promise/
  микрозадачи, GC/debugger) реализованы; см. §15.61.
- `for await...of`, `Symbol.asyncIterator`, Async-from-Sync iterator и async
  generators (`async function*`, async `yield`/`yield*`) реализованы.
- ES2015-модули (`import`/`export`, live bindings, namespace, циклы и кэш)
  и top-level await реализованы; host-API — `EvaluateModule`
  (Promise<namespace>), loader-callbacks, `import.meta`, dynamic `import()` и
  import attributes/JSON-модули реализованы.
- Для хоста добавлены `TJSEngine.ParseJSON`, `StringifyJSON` и
  `StringifyJSONValue`; см. `USER_API_MANUAL.md`.
- `Proxy`, typed arrays/ArrayBuffer/BigInt, `WeakRef`/`FinalizationRegistry`
  и host-driven worker runtime (`TJSWorker`/`TJSWorkerManager`) теперь
  реализованы. Пока нет `Intl`, `String.prototype.normalize`,
  браузерного `Worker` global/`importScripts` и growable `SharedArrayBuffer`; fixed-length SAB/Atomics готовы.
  Планы — `docs/FUTURE_ES_FEATURES.md`.

### Проверка

```sh
./compile.sh
./tests/run_tests.sh
```

Курируемый ES2015–ES2026 supported-subset Test262 зелёный: **6604/6604 файлов,
13031/13031 запусков** (поддерживаемое подмножество; неподдерживаемые
возможности исключены). ES5.1-срез: 8087/8087 файлов, 15269/15269 запусков.
Добавлены тесты `es6_builtins_1/2`, `es6_number_math`, `es6_string_es2015`,
`es6_array_es2015`, `es6_object_symbol_reflect`, `es6_syntax_regexp`,
`collections_es6`, `es6_collections_extra`, `promise_es6`,
`es6_promise_extra`, `es6_coverage`, `es6_robustness`, `generator_es6`,
`async_await`, `async_iteration`, `async_generator`, `wellknown_symbols`,
`es2020_replace_matchall_edges`, `es2024_promise_error_math_edges`,
`es2025_iterator_set_edges`, `regexp_unicode_edges`, `modules_test`,
`weakref_finalization_es2021`, `sharedarraybuffer_atomics`, `normalize_es6`,
`intl_es6`, `workers_test`;
`gc_test` проверяет weak-pruning, WeakRef/FinalizationRegistry и suspended frames. Документация:
`docs/USER_API_MANUAL.md`, `docs/ARCHITECTURE.md`. Обсуждение:
https://forum.lazarus.freepascal.org/index.php/topic,75382.0.html

---

## English

The M59–M61 milestone is complete: CorvusJS now covers practical ES2015–ES2017
features that do not require a large VM/compiler refactoring. The base is still
ECMA-262 5.1; the ES5.1 Test262 slice is fully green (8087/8087 files,
15269/15269 runs).

### What was added

- **Syntax:** `0b1010`/`0o755` literals, `**` and `**=` operators, RegExp `y`.
- **Symbol:** `Symbol.for/keyFor`, `description`, `Symbol.prototype`,
  well-known symbols (`toPrimitive`, `toStringTag`, `hasInstance`, `match`,
  `replace`, `search`, `split`, `species`, `isConcatSpreadable`,
  `unscopables`).
- **Collections:** `Map`, `Set`, `WeakMap`, `WeakSet` with iterators, `size`,
  `forEach`, `SameValueZero`; weak keys are pruned by GC.
- **Promise:** constructor, `then/catch`, `Promise.resolve/reject/all/race`,
  thenable assimilation, `queueMicrotask`. The engine drains microtasks
  automatically at the end of `Evaluate`/`ExecuteFile` and after
  `ProcessDeferred` callbacks.
- **Reflect:** `get/set/has/ownKeys/deleteProperty/defineProperty/
  getOwnPropertyDescriptor/getPrototypeOf/setPrototypeOf/isExtensible/
  preventExtensions/apply/construct`.
- **Number/Math:** `isFinite/isNaN/isInteger/isSafeInteger/parseInt/parseFloat`,
  `MAX/MIN_SAFE_INTEGER`, `trunc/sign/cbrt/clz32/fround/imul/hypot/expm1/
  log1p/log2/log10/acosh/asinh/atanh/cosh/sinh/tanh`.
- **String:** `includes/startsWith/endsWith/repeat/codePointAt`,
  `padStart/padEnd`, `String.raw`.
- **Array:** `from/of`, `find/findIndex/fill/copyWithin/entries/keys/values/
  includes`.
- **Object:** `is/assign/setPrototypeOf/getOwnPropertySymbols/values/entries/
  getOwnPropertyDescriptors`.

### Example

```js
const m = new Map([["a", 1], ["b", 2]]);
m.set("c", 3);
for (const [k, v] of m) print(k, v);

const s = new Set([1, 2, 2, 3]);
print(s.size); // 3

Promise.resolve(2)
  .then(x => x ** 10)
  .then(v => print("value", v)); // value 1024

const target = { x: 1 };
Reflect.set(target, "x", 2);
print(Reflect.get(target, "x")); // 2

print(0b1010, 0o755); // 10 493
```

### Limitations

- `WeakMap`/`WeakSet` use simplified ephemeron semantics: WeakMap values live
  while the collection itself lives, not only while the key lives.
- Symbol values are never collected (otherwise identity would be lost in
  `getOwnPropertySymbols`/`Reflect.ownKeys`).
- Promise reports unhandled rejections through `OnUnhandledRejection`/the
  counter after microtask drain; `LastError` is the synchronous boundary.
- Timers are still pumped by the host through `ProcessDeferred`; CLI/REPL do
  not pump them.
- Unicode RegExp (`s`, named groups, lookbehind, `d`, `u`, `v`, `\p{...}`)
  was added later in the practical scope (UCD 15.1, no emoji string
  properties); see `ARCHITECTURE.md` §15.58–15.59. R-1 protection is implemented
  (iterative simple quantifiers + per-match RangeError); full explicit-stack
  rework for long grouped patterns remains a spike (§24.5).
- Generators (`function*`, `yield`/`yield*`, `next/return/throw`, generator
  methods, `%GeneratorPrototype%`/`%GeneratorFunction%`, GC tracing and
  debugger resume) are implemented; see `ARCHITECTURE.md` §15.60.
- `async`/`await` (async functions/arrows/methods, `%AsyncFunction%`, Promise/
  microtasks, GC/debugger) are implemented; see §15.61.
- `for await...of`, `Symbol.asyncIterator`, the Async-from-Sync iterator and
  async generators (`async function*`, async `yield`/`yield*`) are implemented.
- ES2015 modules (`import`/`export`, live bindings, namespace, cycles and
  cache) and top-level await are implemented; the host API is
  `EvaluateModule` (Promise<namespace>) plus loader callbacks; dynamic
  `import()`, `import.meta`, and import attributes/JSON modules are implemented.
- Host JSON helpers `TJSEngine.ParseJSON`, `StringifyJSON` and
  `StringifyJSONValue` were added; see `USER_API_MANUAL.en.md`.
- `Proxy`, typed arrays/ArrayBuffer, `BigInt`,
  `WeakRef`/`FinalizationRegistry`, and the host-driven worker runtime
  (`TJSWorker`/`TJSWorkerManager`) are now implemented.
  `Intl`, `String.prototype.normalize`, browser `Worker` global/`importScripts`,
  and growable `SharedArrayBuffer` are not implemented yet; fixed-length SAB/Atomics are ready.
  Plans — `docs/FUTURE_ES_FEATURES.md`.

### Verification

```sh
./compile.sh
./tests/run_tests.sh
```

The curated ES2015–ES2026 supported-subset Test262 slice is green: **6604/6604 files,
13031/13031 runs** (supported subset; unsupported features are excluded). The
ES5.1 slice is 8087/8087 files, 15269/15269 runs. Added tests:
`es6_builtins_1/2`, `es6_number_math`, `es6_string_es2015`,
`es6_array_es2015`, `es6_object_symbol_reflect`, `es6_syntax_regexp`,
`collections_es6`, `es6_collections_extra`, `promise_es6`,
`es6_promise_extra`, `es6_coverage`, `es6_robustness`, `generator_es6`,
`async_await`, `async_iteration`, `async_generator`, `wellknown_symbols`,
`es2020_replace_matchall_edges`, `es2024_promise_error_math_edges`,
`es2025_iterator_set_edges`, `regexp_unicode_edges`, `modules_test`,
`weakref_finalization_es2021`, `sharedarraybuffer_atomics`, `normalize_es6`,
`intl_es6`, `workers_test`;
`gc_test` covers weak pruning, WeakRef/FinalizationRegistry, and suspended frames. Documentation:
`docs/USER_API_MANUAL.md`, `docs/ARCHITECTURE.md`.
Discussion:
https://forum.lazarus.freepascal.org/index.php/topic,75382.0.html
