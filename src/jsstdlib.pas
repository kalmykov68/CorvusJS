unit jsstdlib;
{$mode objfpc}{$H+}

{ jsstdlib — расширенная стандартная библиотека ES5/ES2015–ES2017.
  Per-realm: TJSStdlib создаётся на каждый realm через TJSRealmServices; его прототипы/итераторы/конструкторы принадлежат своему realm и отмечаются в TJSRealm.
  Per-realm: TJSStdlib is created per realm through TJSRealmServices; its prototypes/iterators/constructors belong to their realm and are recorded in TJSRealm.
  Назначение: String, Number, BigInt, Boolean, Math, Function.call/apply/bind,
  Object statics и дескрипторы, generic Array extras для array-like/holes,
  locale-методы, Reflect, ES2015–ES2017 statics (Number/Math/String/Array/
  Object/Symbol/RegExp-флаги), глобальные parseInt/parseFloat/isNaN/isFinite/
  encodeURI, URI-кодирование, escape/unescape, Function constructor,
  WeakRef/FinalizationRegistry, DisposableStack/AsyncDisposableStack
  (use/adopt/defer/dispose/disposeAsync/move, SuppressedError-цепочки,
  async-await disposal и sync fallback @@dispose без ожидания результата),
  %IteratorPrototype%[Symbol.dispose]; ES2019–ES2026 library-возможности,
  в том числе
  Iterator helpers, Iterator.from с GetIteratorFlattenable и
  %WrapForValidIteratorPrototype%; async iterator helpers/consumers с
  закэшированным SourceNext/InnerNext (GetIteratorDirect), async
  AsyncIteratorClose (await return, исходная ошибка важнее) и валидацией
  callback/limit до чтения next; AsyncIterator.from принимает primitive
  string; Array.fromAsync (однократный GetMethod @@asyncIterator/@@iterator,
  cached next, раздельные async/sync/array-like await-пути, mapFn thisArg
  boxing и асинхронное закрытие итератора при ошибках); M58 wrappers,
  ES5 this-value checks и точный toFixed.
  Устройство: нативные колбэки с кодами операций в UserData; доступ к прототипам
  через heap; для вызова пользовательских функций (callbacks, getters) и eval
  используется TJSVM; bound-функции — обычные TJSFunction с трассируемыми
  Target/BoundThis/BoundArgs; regex-методы строк работают через jsregex.
  Object.values/entries фиксируют ключи и перепроверяют дескрипторы, чтобы
  getter мог удалить ещё не прочитанное свойство; Object.keys идёт через
  [[OwnPropertyKeys]]/[[GetOwnProperty]] (namespace/proxy), а
  Object.freeze/isFrozen учитывают exotic namespace; Array.from использует
  ES2015 ToLength/ArrayCreate. AggregateError закрывает итератор errors при
  аварийной итерации, а Object.groupBy сохраняет исходную ошибку callback-а,
  если return() итератора тоже бросает. String symbol-методы используют GetMethodValue
  (null/undefined → отсутствие, non-callable → TypeError) и ищут @@-метод у
  Object до ToString(this); для match/search/matchAll/replace/replaceAll/split
  @-вызов получает исходный thisValue, а без метода создаётся RegExp и
  вызывается его @@-метод; Array.prototype[@@iterator] разделяет function
  object с values. Fallback строкового replace после отсутствия @@replace
  выполняет spec-строковый поиск и единый GetSubstitutionValue (без старого
  ExpandReplacement), с функциональным replacer без groups-аргумента.
  Связи: создаётся jsengine после jsvm; дополняет jsbuiltins.
  Дополнительно: Annex B HTML-методы String и trimLeft/trimRight; простые
  Unicode case-таблицы (BMP+supplementary) с Final_Sigma; точное форматирование
  Number (toFixed/toExponential/toPrecision до 100 цифр); строгая валидация
  encodeURI/decodeURI (%XX/UTF-8/surrogates); Array sort/splice/shift/unshift/
  reverse и change-by-copy по спеке; subclass-прототипы конструкторов;
  Symbol.keyFor с пустым именем; Function.prototype.apply/bind/hasInstance.
  EN: Extra: Annex B String HTML methods and trimLeft/trimRight; simple Unicode
  case tables (BMP+supplementary) with Final_Sigma; exact Number formatting
  (toFixed/toExponential/toPrecision up to 100 digits); strict
  encodeURI/decodeURI validation (%XX/UTF-8/surrogates); spec-correct Array
  sort/splice/shift/unshift/reverse and change-by-copy; subclass prototypes for
  built-in constructors; Symbol.keyFor with empty name; Function
  apply/bind/hasInstance.
  EN: Purpose: extended ES5/ES2015–ES2017 stdlib (String/Number/Boolean/Math/
  EN: Function/Object/Array extras/Reflect/statics/globals/URI/eval helpers,
  EN: WeakRef/FinalizationRegistry).
  EN: Design: native callbacks with op codes in UserData; TJSVM used for user callbacks/getters/eval;
  EN: bound functions are traceable TJSFunction; string regex methods use jsregex.
  EN: Object.values/entries snapshot keys and re-check descriptors so a getter
  EN: may delete a not-yet-read property; Array.from uses ES2015 ToLength/
  EN: ArrayCreate. String symbol methods use GetMethodValue (null/undefined →
  absent, non-callable → TypeError) and look up @@ methods only on Objects
  before coercing this; match/search/matchAll/replace/replaceAll/split pass
  the original thisValue and fall back to RegExpCreate + Invoke. The string
  replace fallback uses spec string search and the unified
  GetSubstitutionValue (old ExpandReplacement removed). Async iterator
  helpers/consumers cache SourceNext/InnerNext (GetIteratorDirect), close
  the underlying iterator with awaited AsyncIteratorClose (original error
  wins) on callback/await failures, and validate callback/limit before
  reading next; AsyncIterator.from accepts primitive strings.
  Array.fromAsync resolves @@asyncIterator/@@iterator once (non-callable →
  TypeError), caches next, uses distinct async/sync/array-like await paths,
  boxes sloppy mapFn thisArg and closes iterators asynchronously on errors.
  Links: created by jsengine after jsvm; extends jsbuiltins.

  EN: jsstdlib — extended ES5 standard library.
  Purpose: String, Number, Boolean, Math, Function.call/apply/bind,
  Object statics and descriptors, generic Array extras for array-like/holes,
  Array/Number/Boolean/String locale methods, global parseInt/parseFloat/
  isNaN/isFinite/encodeURI, URI encoding, escape/unescape, Function constructor;
  ES2019–ES2026 library features including Iterator helpers,
  %IteratorPrototype%[Symbol.dispose] (calls return() and ignores its result),
  Iterator.from with GetIteratorFlattenable and
  %WrapForValidIteratorPrototype%; AsyncDisposableStack sync @@dispose
  fallback ignores the call result while preserving the microtask await; async iterator
  helpers/consumers cache SourceNext/InnerNext, close via awaited
  AsyncIteratorClose on callback/await failures, and validate callback/limit
  before reading next; AsyncIterator.from accepts primitive strings;
  Array.fromAsync resolves @@asyncIterator/@@iterator once, caches next,
  separates async/sync/array-like await paths and closes iterators
  asynchronously on errors; M58 wrappers, ES5 this-value checks, and exact
  toFixed.
  Design: native callbacks with operation codes in UserData; prototype access via
  heap; TJSVM is used to call user functions (callbacks, getters) and eval;
  bound functions are plain TJSFunction with traceable Target/BoundThis/BoundArgs;
  string regex methods work via jsregex.
  Links: created by jsengine after jsvm; extends jsbuiltins. }

interface

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, Math, jscore, jsvm, jsproxy, jsregex, jsbigint, jsunidata,
  jsunicode;

type
  TMathOp = (moAbs, moFloor, moCeil, moRound, moSqrt, moPow, moMax, moMin,
    moExp, moLog, moSin, moCos, moTan, moAsin, moAcos, moAtan, moAtan2,
    moRandom, moTrunc, moSign, moCbrt, moClz32, moFround, moImul, moHypot,
    moExpm1, moLog1p, moLog2, moLog10, moAcosh, moAsinh, moAtanh, moCosh,
    moSinh, moTanh, moF16Round, moSumPrecise);

  TStringOp = (soCharAt, soCharCodeAt, soIndexOf, soLastIndexOf, soSubstring,
    soSubstr, soSlice, soToUpperCase, soToLowerCase, soTrim, soConcat, soSplit,
    soToString, soValueOf, soLocaleCompare, soMatch, soSearch, soReplace,
    soToLocaleUpperCase, soToLocaleLowerCase, soIncludes, soStartsWith,
    soEndsWith, soRepeat, soCodePointAt, soPadStart, soPadEnd,
    soTrimStart, soTrimEnd, soIsWellFormed, soToWellFormed, soReplaceAll,
    soMatchAll, soNormalize, soAt,
    soAnchor, soBig, soBlink, soBold, soFixed, soFontColor, soFontSize,
    soItalics, soLink, soSmall, soStrike, soSub, soSup);

  TNumberOp = (noToString, noValueOf, noToFixed, noToExponential,
    noToPrecision, noToLocaleString);

  TBigIntOp = (bioToString, bioValueOf, bioToLocaleString);

  TArrayOp = (aoIndexOf, aoLastIndexOf, aoSlice, aoForEach, aoMap, aoFilter,
    aoConcat, aoReverse, aoShift, aoUnshift, aoSplice, aoEvery, aoSome,
    aoReduce, aoReduceRight, aoSort, aoToLocaleString, aoFind, aoFindIndex,
    aoFill, aoCopyWithin, aoIncludes, aoAt, aoFindLast, aoFindLastIndex,
    aoFlat, aoFlatMap, aoToSorted, aoToReversed, aoToSpliced, aoWith);

  TNumberStaticOp = (nsoIsFinite, nsoIsNaN, nsoIsInteger, nsoIsSafeInteger);

  TObjectStaticOp = (osoIs, osoAssign, osoSetPrototypeOf,
    osoGetOwnPropertySymbols, osoValues, osoEntries,
    osoGetOwnPropertyDescriptors, osoFromEntries, osoHasOwn, osoGroupBy);

  TArrayStaticOp = (asoFrom, asoOf);

  TReflectOp = (roGet, roSet, roHas, roOwnKeys, roDeleteProperty,
    roDefineProperty, roGetOwnPropertyDescriptor, roGetPrototypeOf,
    roSetPrototypeOf, roIsExtensible, roPreventExtensions, roApply,
    roConstruct);

  TSymbolProtoOp = (spoToString, spoValueOf, spoDescription, spoToPrimitive);

  TSymbolStaticOp = (ssoFor, ssoKeyFor);

  TJSIteratorHelperKind = (ihWrap, ihMap, ihFilter, ihTake, ihDrop,
    ihFlatMap);

  TJSIteratorHelper = class(TJSObject)
  public
    HelperKind: TJSIteratorHelperKind;
    Source: TJSValue;
    SourceNext: TJSValue;
    Callback: TJSValue;
    Inner: TJSValue;
    InnerNext: TJSValue;
    Counter: Int64;
    Remaining: Int64;
    Done: Boolean;
    Executing: Boolean;
    SuspendedStart: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Внутренний слот [[Iterated]] для %WrapForValidIteratorPrototype%:
  // хранит iterator и однажды прочитанный next; оба поля трассируются GC.
  // EN: [[Iterated]] internal slot for %WrapForValidIteratorPrototype%:
  // stores the iterator and the once-read next method; both are GC-traced.
  TJSWrapForValidIterator = class(TJSObject)
  public
    Iter: TJSValue;
    NextMethod: TJSValue;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AIter, ANext: TJSValue);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSAsyncHelperKind = (ahMap, ahFilter, ahTake, ahDrop, ahFlatMap, ahWrap);
  TJSAsyncConsumerKind = (acToArray, acForEach, acSome, acEvery, acFind,
    acReduce);

  TJSAsyncIteratorHelper = class(TJSObject)
  public
    HelperKind: TJSAsyncHelperKind;
    Source: TJSValue;
    SourceNext: TJSValue;
    Callback: TJSValue;
    Inner: TJSValue;
    InnerNext: TJSValue;
    Counter: Int64;
    Remaining: Int64;
    Done: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSAsyncHelperStep = class(TJSObject)
  public
    Helper: TJSAsyncIteratorHelper;
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    Stage: Integer;
    Current: TJSValue;
    Index: Int64;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSAsyncConsumerState = class(TJSObject)
  public
    ConsumerKind: TJSAsyncConsumerKind;
    Source: TJSValue;
    SourceNext: TJSValue;
    Callback: TJSValue;
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    Values: TJSValue;
    Acc: TJSValue;
    Current: TJSValue;
    FinishValue: TJSValue;
    Index: Int64;
    HasAcc: Boolean;
    Done: Boolean;
    Closing: Boolean;
    Stage: Integer;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние Array.fromAsync: асинхронный итератор/array-like, результат-
  // массив, mapFn и текущий awaited элемент; поля трассируются GC.
  // EN: Array.fromAsync state: async iterator/array-like, result array,
  // mapFn, and current awaited element; fields are traced by GC.
  TJSArrayFromAsyncState = class(TJSObject)
  public
    Source: TJSValue;
    Iterator: TJSValue;
    IteratorNext: TJSValue;
    MapFn: TJSValue;
    ThisArg: TJSValue;
    ResultArray: TJSObject;
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    Current: TJSValue;
    PendingError: TJSValue;
    Index: Int64;
    Length: Int64;
    Stage: Integer;
    IsArrayLike: Boolean;
    IsSyncIterator: Boolean;
    NextDone: Boolean;
    Closing: Boolean;
    Done: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние асинхронного AsyncIteratorClose: ждёт результат return() и
  // затем завершает promise исходной ошибкой (throw-completion) либо
  // проверяет объектность результата (normal-completion).
  // EN: AsyncIteratorClose state: awaits the return() result, then settles the
  // promise with the original error (throw completion) or validates objectness
  // (normal completion).
  TJSAsyncCloseState = class(TJSObject)
  public
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    ErrorValue: TJSValue;
    HasThrow: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const APromise, AError: TJSValue; AHasThrow: Boolean);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSDisposableEntry = class
  public
    Value: TJSValue;
    Method: TJSValue;
    AdoptArg: Boolean;
    // True — результат disposer-вызова нужно await-ить (async @@asyncDispose,
    // adopt/defer и undefined-запись); False — sync fallback @@dispose,
    // вызов выполняется, но его результат игнорируется.
    // EN: True — the disposer call result must be awaited (async
    // @@asyncDispose, adopt/defer and the undefined entry); False — sync
    // fallback @@dispose: call still runs but its result is ignored.
    AwaitResult: Boolean;
    constructor Create(const AValue, AMethod: TJSValue; AAdoptArg,
      AAwaitResult: Boolean);
  end;

  TJSDisposableEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSDisposableEntry;
    procedure AddEntry(AEntry: TJSDisposableEntry);
    procedure FreeEntries;
    destructor Destroy; override;
  end;

  TJSDisposableStackBase = class(TJSObject)
  public
    Entries: TJSDisposableEntryList;
    Disposed: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AClassName: UnicodeString);
    destructor Destroy; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
    procedure ClearEntries;
  end;

  TJSDisposableStack = class(TJSDisposableStackBase)
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
  end;

  TJSAsyncDisposableStack = class(TJSDisposableStackBase)
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
  end;

  TJSAsyncDisposableStackState = class(TJSObject)
  public
    Stack: TJSAsyncDisposableStack;
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    PendingError: TJSValue;
    HasPending: Boolean;
    Index: Integer;
    constructor Create(AHeap: TJSHeap; AStack: TJSAsyncDisposableStack;
      const APromise: TJSValue);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSStdlib = class
  private
    FHeap: TJSHeap;
    FIteratorPrototype: TJSObject;
    FIteratorHelperPrototype: TJSObject;
    FWrapForValidIteratorPrototype: TJSObject;
    FIteratorCtor: TJSFunction;
    FAsyncIteratorPrototype: TJSObject;
    FAsyncIteratorHelperPrototype: TJSObject;
    FAsyncIteratorCtor: TJSFunction;
    FSymbolCtor: TJSFunction;
    FGlobalEnv: TJSEnv;
    FGlobal: TJSObject;
    FVM: TJSVM;
    FSeed: Cardinal;
    FDisposableStackPrototype: TJSObject;
    FAsyncDisposableStackPrototype: TJSObject;
    function MathCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SymbolFunction(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringFromCharCode(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringFromRaw(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringFromCodePoint(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SymbolProtoCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SymbolStaticCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function NumberStaticCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectStaticCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayStaticCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayFromAsyncCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayFromAsyncFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayFromAsyncRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure ArrayFromAsyncAttach(AState: TJSArrayFromAsyncState;
      const APromise: TJSValue; AStage: Integer);
    procedure StartArrayFromAsync(AState: TJSArrayFromAsyncState);
    procedure SettleArrayFromAsync(AState: TJSArrayFromAsyncState;
      const AValue: TJSValue; ARejected: Boolean);
    procedure FailArrayFromAsync(AState: TJSArrayFromAsyncState;
      const AError: TJSValue; ACloseIterator: Boolean);
    procedure CompleteArrayFromAsync(AState: TJSArrayFromAsyncState);
    procedure StoreArrayFromAsync(AObject: TJSObject; AIndex: Int64;
      const AValue: TJSValue);
    function ArrayKeysMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayValuesMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayEntriesMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IteratorFrom(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IteratorSelf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IteratorDispose(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IteratorPrototypeCtorGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorPrototypeCtorSetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorPrototypeTagGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorPrototypeTagSetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure SetterThatIgnoresPrototypeProperties(const AThis: TJSValue;
      AHome: TJSObject; const AName: UnicodeString; const AValue: TJSValue);
    function IteratorHelperNext(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorHelperReturn(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function WrapForValidIteratorNext(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function WrapForValidIteratorReturn(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorHelperMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorConsumeMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure CloseIteratorQuiet(const AObject: TJSValue);
    procedure CloseIteratorOnThrow(const AIterator: TJSValue);
    function ErrorValueOf(E: EJSThrow): TJSValue;
    function AsyncNoopCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure IgnoreAsyncPromise(const APromise: TJSValue);
    function AsyncIteratorClosePromise(const AIterator, AValue: TJSValue;
      AHasThrow, AHasArg: Boolean): TJSValue;
    function AsyncCloseFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncCloseRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure AsyncCloseIteratorQuiet(const AObject: TJSValue);
    function MapFnThisArg(const AMapFn, AThisArg: TJSValue): TJSValue;
    function SymbolIsConstructing: Boolean;
    procedure FailAsyncHelperWithClose(AState: TJSAsyncHelperStep;
      const AError: TJSValue);
    procedure FailAsyncConsumerWithClose(AState: TJSAsyncConsumerState;
      const AError: TJSValue);
    procedure StartAsyncConsumerFinish(AState: TJSAsyncConsumerState;
      const AValue: TJSValue);
    function GetValueProperty(const AValue: TJSValue;
      const AName: UnicodeString): TJSValue;
    function GetMethodValue(const AValue: TJSValue;
      const AName: UnicodeString): TJSValue;
    function ToStringValue(const AValue: TJSValue): UnicodeString;
    function IsIteratorInstance(const AValue: TJSValue): Boolean;
    procedure GetIteratorFlattenable(const AValue: TJSValue;
      AAllowString: Boolean; out AIter, ANext: TJSValue);
    procedure GetIteratorFlattenableForFlatMap(const AValue: TJSValue;
      out AIter, ANext: TJSValue);
    function StepCachedIterator(const AIter, ANext: TJSValue;
      out ADone: Boolean; AReadValue: Boolean = True): TJSValue;
    function NewIteratorHelper(AKind: TJSIteratorHelperKind;
      const ASource, ASourceNext, ACallback: TJSValue): TJSValue;
    function AsyncIteratorSelf(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncIteratorConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncIteratorFrom(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncIteratorHelperMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncIteratorHelperNext(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncIteratorHelperReturn(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncIteratorConsumeMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function NewAsyncIteratorHelper(AKind: TJSAsyncHelperKind;
      const ASource, ASourceNext, ACallback: TJSValue): TJSValue;
    function NewAsyncHelperStep(AHelper: TJSAsyncIteratorHelper;
      const APromise: TJSValue): TJSAsyncHelperStep;
    function NewAsyncConsumer(AKind: TJSAsyncConsumerKind;
      const ASource, ASourceNext, ACallback: TJSValue): TJSAsyncConsumerState;
    procedure StartAsyncHelperNext(AState: TJSAsyncHelperStep);
    procedure StartAsyncHelperReturn(AState: TJSAsyncHelperStep; const AValue: TJSValue);
    procedure StartAsyncConsumerNext(AState: TJSAsyncConsumerState);
    function AsyncHelperFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncHelperRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncConsumerFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncConsumerRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure RunAsyncIteratorMethod(const AIterator, AMethodValue: TJSValue;
      const AValue: TJSValue; AHasValue: Boolean; const P: TJSValue;
      out AResultPromise: TJSValue);
    function CallCachedAsyncIteratorMethod(const AIterator,
      AMethodValue: TJSValue; const AValue: TJSValue; AHasValue: Boolean;
      out AResultPromise: TJSValue): Boolean;
    function CallAsyncIteratorMethod(const AIterator: TJSValue;
      const AMethod: UnicodeString; const AValue: TJSValue;
      out AResultPromise: TJSValue): Boolean;
    procedure AttachAsyncHelperStep(AState: TJSAsyncHelperStep;
      const APromise: TJSValue; AStage: Integer);
    procedure AttachAsyncConsumer(AState: TJSAsyncConsumerState;
      const APromise: TJSValue; AStage: Integer);
    procedure SettleAsyncHelper(AState: TJSAsyncHelperStep;
      const AValue: TJSValue; ADone: Boolean);
    procedure SettleAsyncHelperError(AState: TJSAsyncHelperStep;
      const AValue: TJSValue);
    procedure SettleAsyncConsumer(AState: TJSAsyncConsumerState;
      const AValue: TJSValue; ARejected: Boolean);
    function MakeIteratorResult(const AValue: TJSValue;
      ADone: Boolean): TJSObject;
    function ReflectCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function NumberCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function NumberConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function BigIntCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function BigIntConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function BigIntStaticCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function BooleanCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function BooleanConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AggregateErrorConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SuppressedErrorConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function FunctionCall(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionApply(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionBind(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionHasInstance(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function RestrictedFunctionProperty(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectKeys(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectToLocaleString(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectGetOwnPropertyNames(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectGetPrototypeOf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectCreate(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectDefineProperty(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IsConcatSpreadable(const AValue: TJSValue): Boolean;
    function ArraySpeciesCreate(const AObject: TJSObject;
      ALength: Int64): TJSObject;
    procedure SetSpeciesResultLength(AObject: TJSObject; ALen: Int64);
    procedure AddArrayLikeResult(AObject: TJSObject; AIndex: Int64;
      AValue: TJSValue);
    procedure FlattenInto(const AValue: TJSValue; ADepth: Int64;
      ATarget: TJSObject; var AIndex: Int64);
    function GlobalParseInt(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalParseFloat(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalIsNaN(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalIsFinite(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function MakeReplacement(const AReplacement: TJSValue; const S,
      Match: UnicodeString; MStart: Int64): UnicodeString;
    function EvalFunction(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionToString(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalEncodeComponent(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalEncodeURI(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalDecodeComponent(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalDecodeURI(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalEscape(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GlobalUnescape(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectDefineProperties(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectGetOwnPropertyDescriptor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ObjectPreventExtensions(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectIsExtensible(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectSeal(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectFreeze(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectIsSealed(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectIsFrozen(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineOneProperty(AObject: TJSObject; const AName: UnicodeString;
      ADesc: TJSObject);
    function BuildDescriptorObject(AObject: TJSObject;
      P: TJSProperty): TJSObject;
    procedure DefinePropertiesFromObject(AObject, AProps: TJSObject);
    procedure CollectSparseReversePairs(AObject: TJSObject; ALen: Int64;
      AList: TJSValueList);
    function FunctionConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function LifetimePrototype(ADefault: TJSObject): TJSObject;
    function WeakRefConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function WeakRefDeref(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FinalizationRegistryConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function FinalizationRegistryCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisposableStackConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisposableStackDisposedGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisposableStackUse(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisposableStackAdopt(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisposableStackDefer(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisposableStackDispose(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DisposableStackMove(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStackConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStackDisposedGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStackUse(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStackAdopt(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStackDefer(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStackDisposeAsync(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStackMove(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStepFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposableStepRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function FirstDisposeMethod(const AValue: TJSValue;
      const AName: UnicodeString): TJSValue;
    function ResolveDisposableMethod(const AValue: TJSValue;
      AAsync: Boolean; out AMethodIsAsync: Boolean): TJSValue;
    function InvokeDisposableEntry(AEntry: TJSDisposableEntry): TJSValue;
    procedure AddStackEntry(AStack: TJSDisposableStackBase;
      const AValue, AMethod: TJSValue; AAdoptArg,
      AAwaitResult: Boolean);
    function MakeSuppressedErrorValue(const AError,
      ASuppressed: TJSValue): TJSValue;
    procedure CombinePendingDisposeError(var APending: TJSValue;
      var AHasPending: Boolean; const AError: TJSValue);
    procedure ContinueAsyncDisposable(AState: TJSAsyncDisposableStackState);
    procedure SetupDisposableStacks;
    procedure SetupLifetimeObjects;
    procedure DefineNative(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
    procedure DefineGlobal(const AName: AnsiString; AValue: TJSValue);
    function NewConstructor(const AName: AnsiString;
      ACallback: TJSFunctionCallback; APrototype: TJSObject;
      ALength: Integer): TJSFunction;
    function ToObjectValue(const AValue: TJSValue): TJSObject;
    procedure AddArrayResult(AArray: TJSArray; AIndex: Int64;
      AValue: TJSValue);
  public
    constructor Create(AHeap: TJSHeap; AGlobalEnv: TJSEnv; AGlobal: TJSObject;
      AVM: TJSVM);
    destructor Destroy; override;
    procedure Setup;
    // Корни внутренних прототипов/конструкторов, недостижимых из global
    // (iterator helper wrappers, async iterator helpers, disposable stack).
    // EN: Roots for internal prototypes/constructors not reachable from global
    // (iterator helper wrappers, async iterator helpers, disposable stack).
    procedure MarkRoots(AHeap: TJSHeap);
  end;

function StrUpper(const S: UnicodeString): UnicodeString;
function StrLower(const S: UnicodeString): UnicodeString;
function StrIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
function StrLastIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
function NumberToRadix(const N: Double; ARadix: Integer): UnicodeString;

implementation

type
  // 2560-битный буфер для точного форматирования double (toFixed/toExponential/
  // toPrecision): хватает на полное разложение subnormal (2^53 * 5^1074) и
  // 100 цифр после точки.
  // EN: 2560-bit buffer for exact double formatting (toFixed/toExponential/
  // toPrecision): enough for the full subnormal expansion (2^53 * 5^1074) and
  // 100 fractional digits.
  TJSBigInt = array[0..79] of UInt32;

constructor TJSDisposableEntry.Create(const AValue, AMethod: TJSValue;
  AAdoptArg, AAwaitResult: Boolean);
begin
  inherited Create;
  Value := AValue;
  Method := AMethod;
  AdoptArg := AAdoptArg;
  AwaitResult := AAwaitResult;
end;

function TJSDisposableEntryList.EntryAt(AIndex: Integer): TJSDisposableEntry;
begin
  Result := TJSDisposableEntry(Items[AIndex]);
end;

procedure TJSDisposableEntryList.AddEntry(AEntry: TJSDisposableEntry);
begin
  Add(Pointer(AEntry));
end;

procedure TJSDisposableEntryList.FreeEntries;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TJSDisposableEntry(Items[I]).Free;
  Clear;
end;

destructor TJSDisposableEntryList.Destroy;
begin
  FreeEntries;
  inherited Destroy;
end;

constructor TJSDisposableStackBase.Create(AHeap: TJSHeap;
  APrototype: TJSObject; const AClassName: UnicodeString);
begin
  inherited Create(AHeap, APrototype, AClassName);
  Entries := TJSDisposableEntryList.Create;
  Disposed := False;
end;

destructor TJSDisposableStackBase.Destroy;
begin
  Entries.Free;
  inherited Destroy;
end;

procedure TJSDisposableStackBase.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
  E: TJSDisposableEntry;
begin
  inherited TraceChildren(AHeap);
  for I := 0 to Entries.Count - 1 do
  begin
    E := Entries.EntryAt(I);
    if E.Value <> nil then
      AHeap.MarkValue(E.Value);
    if E.Method <> nil then
      AHeap.MarkValue(E.Method);
  end;
end;

procedure TJSDisposableStackBase.ClearEntries;
begin
  Entries.FreeEntries;
end;

constructor TJSDisposableStack.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'DisposableStack');
end;

constructor TJSAsyncDisposableStack.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'AsyncDisposableStack');
end;

constructor TJSAsyncDisposableStackState.Create(AHeap: TJSHeap;
  AStack: TJSAsyncDisposableStack; const APromise: TJSValue);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'Async Disposable Stack State');
  Stack := AStack;
  ResultPromise := APromise;
  AwaitPromise := nil;
  PendingError := nil;
  HasPending := False;
  Index := -1;
end;

procedure TJSAsyncDisposableStackState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Stack <> nil then
    AHeap.MarkValue(Stack);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
  if PendingError <> nil then
    AHeap.MarkValue(PendingError);
end;

constructor TJSIteratorHelper.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Iterator Helper');
  HelperKind := ihWrap;
  Source := nil;
  SourceNext := nil;
  Callback := nil;
  Inner := nil;
  InnerNext := nil;
  Counter := 0;
  Remaining := 0;
  Done := False;
  Executing := False;
  SuspendedStart := True;
end;

procedure TJSIteratorHelper.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if SourceNext <> nil then
    AHeap.MarkValue(SourceNext);
  if Callback <> nil then
    AHeap.MarkValue(Callback);
  if Inner <> nil then
    AHeap.MarkValue(Inner);
  if InnerNext <> nil then
    AHeap.MarkValue(InnerNext);
end;

constructor TJSWrapForValidIterator.Create(AHeap: TJSHeap;
  APrototype: TJSObject; const AIter, ANext: TJSValue);
begin
  inherited Create(AHeap, APrototype, 'Wrap For Valid Iterator');
  Iter := AIter;
  NextMethod := ANext;
end;

procedure TJSWrapForValidIterator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Iter <> nil then
    AHeap.MarkValue(Iter);
  if NextMethod <> nil then
    AHeap.MarkValue(NextMethod);
end;

constructor TJSAsyncIteratorHelper.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Async Iterator Helper');
  HelperKind := ahMap;
  Source := nil;
  SourceNext := nil;
  Callback := nil;
  Inner := nil;
  InnerNext := nil;
  Counter := 0;
  Remaining := 0;
  Done := False;
end;

procedure TJSAsyncIteratorHelper.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if SourceNext <> nil then
    AHeap.MarkValue(SourceNext);
  if Callback <> nil then
    AHeap.MarkValue(Callback);
  if Inner <> nil then
    AHeap.MarkValue(Inner);
  if InnerNext <> nil then
    AHeap.MarkValue(InnerNext);
end;

constructor TJSAsyncHelperStep.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Async Iterator Helper Step');
  Helper := nil;
  ResultPromise := nil;
  AwaitPromise := nil;
  Stage := 0;
  Current := nil;
  Index := 0;
end;

procedure TJSAsyncHelperStep.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Helper <> nil then
    AHeap.MarkValue(Helper);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
  if Current <> nil then
    AHeap.MarkValue(Current);
end;

constructor TJSAsyncConsumerState.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Async Iterator Consumer');
  ConsumerKind := acToArray;
  Source := nil;
  SourceNext := nil;
  Callback := nil;
  ResultPromise := nil;
  AwaitPromise := nil;
  Values := nil;
  Acc := nil;
  Current := nil;
  FinishValue := nil;
  Index := 0;
  HasAcc := False;
  Done := False;
  Closing := False;
  Stage := 0;
end;

procedure TJSAsyncConsumerState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if SourceNext <> nil then
    AHeap.MarkValue(SourceNext);
  if Callback <> nil then
    AHeap.MarkValue(Callback);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
  if Values <> nil then
    AHeap.MarkValue(Values);
  if Acc <> nil then
    AHeap.MarkValue(Acc);
  if Current <> nil then
    AHeap.MarkValue(Current);
  if FinishValue <> nil then
    AHeap.MarkValue(FinishValue);
end;

constructor TJSArrayFromAsyncState.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Array.fromAsync State');
  Source := nil;
  Iterator := nil;
  IteratorNext := nil;
  MapFn := nil;
  ThisArg := nil;
  ResultArray := nil;
  ResultPromise := nil;
  AwaitPromise := nil;
  Current := nil;
  PendingError := nil;
  Index := 0;
  Length := 0;
  Stage := 0;
  IsArrayLike := False;
  IsSyncIterator := False;
  NextDone := False;
  Closing := False;
  Done := False;
end;

procedure TJSArrayFromAsyncState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if Iterator <> nil then
    AHeap.MarkValue(Iterator);
  if IteratorNext <> nil then
    AHeap.MarkValue(IteratorNext);
  if MapFn <> nil then
    AHeap.MarkValue(MapFn);
  if ThisArg <> nil then
    AHeap.MarkValue(ThisArg);
  if ResultArray <> nil then
    AHeap.MarkValue(ResultArray);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
  if Current <> nil then
    AHeap.MarkValue(Current);
  if PendingError <> nil then
    AHeap.MarkValue(PendingError);
end;

constructor TJSAsyncCloseState.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const APromise, AError: TJSValue; AHasThrow: Boolean);
begin
  inherited Create(AHeap, APrototype, 'Async Iterator Close State');
  ResultPromise := APromise;
  AwaitPromise := nil;
  ErrorValue := AError;
  HasThrow := AHasThrow;
end;

procedure TJSAsyncCloseState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
  if ErrorValue <> nil then
    AHeap.MarkValue(ErrorValue);
end;

function ArgAt(AArgs: TJSValueList; AIndex: Integer; ADefault: TJSValue): TJSValue; forward;
function ArrayLikeLength(AObject: TJSObject): Int64; forward;

// SameValueZero: как SameValue, но +0 и -0 считаются равными; NaN = NaN.
// Используется Array.includes и (в jscollections) ключами Map/Set.
// EN: SameValueZero: like SameValue but +0 and -0 are equal; NaN = NaN.
// EN: Used by Array.includes and (in jscollections) by Map/Set keys.
function JSSameValueZero(A, B: TJSValue): Boolean;
var
  NA, NB: Double;
begin
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    jvkUndefined, jvkNull: Result := True;
    jvkBoolean: Result := A.BoolValue = B.BoolValue;
    jvkNumber:
      begin
        NA := A.NumberValue;
        NB := B.NumberValue;
        if IsNaN(NA) and IsNaN(NB) then
          Result := True
        else
          Result := NA = NB;
      end;
    jvkBigInt, jvkString, jvkSymbol: Result := A.StringValue = B.StringValue;
    jvkObject: Result := A = B;
  else
    Result := False;
  end;
end;

// SameValue для Object.is: различает +0/-0.
// EN: SameValue for Object.is: distinguishes +0/-0.
function JSSameValue(A, B: TJSValue): Boolean;
var
  NA, NB: Double;
begin
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    jvkNumber:
      begin
        NA := A.NumberValue;
        NB := B.NumberValue;
        if IsNaN(NA) and IsNaN(NB) then
          Exit(True);
        if NA = 0 then
          Exit(((1 / NA) = (1 / NB)));
        Result := NA = NB;
      end;
  else
    Result := JSSameValueZero(A, B);
  end;
end;

// --- точное toFixed: арифметика над битами double в 256-битном целочисленном
// буфере. Это нужно, чтобы 1.005.toFixed(2) учитывал реальное binary value.
// EN: Exact toFixed: arithmetic over double bits in a 256-bit integer buffer.
// EN: Needed so 1.005.toFixed(2) accounts for the real binary value.
procedure BigSet(var A: TJSBigInt; AValue: QWord);
var
  I: Integer;
begin
  for I := 0 to High(A) do
    A[I] := 0;
  A[0] := UInt32(AValue and $FFFFFFFF);
  A[1] := UInt32(AValue shr 32);
end;

procedure BigMulSmall(var A: TJSBigInt; AMul: UInt32);
var
  I: Integer;
  Carry, Cur: QWord;
begin
  Carry := 0;
  for I := 0 to High(A) do
  begin
    Cur := QWord(A[I]) * AMul + Carry;
    A[I] := UInt32(Cur and $FFFFFFFF);
    Carry := Cur shr 32;
  end;
end;

procedure BigShiftLeft(var A: TJSBigInt; ABits: Integer);
var
  Tmp: TJSBigInt;
  LimbShift, BitShift, I, Src: Integer;
  V: UInt32;
begin
  if ABits <= 0 then Exit;
  LimbShift := ABits div 32;
  BitShift := ABits mod 32;
  for I := 0 to High(Tmp) do
    Tmp[I] := 0;
  for I := High(A) downto 0 do
  begin
    Src := I - LimbShift;
    if Src < 0 then Continue;
    V := A[Src];
    Tmp[I] := Tmp[I] or UInt32(QWord(V) shl BitShift);
    if (BitShift > 0) and (I + 1 <= High(Tmp)) then
      Tmp[I + 1] := Tmp[I + 1] or UInt32(QWord(V) shr (32 - BitShift));
  end;
  A := Tmp;
end;

function BigBit(const A: TJSBigInt; ABit: Integer): Boolean;
begin
  if (ABit < 0) or (ABit > High(A) * 32 + 31) then
    Exit(False);
  Result := ((A[ABit div 32] shr (ABit mod 32)) and 1) <> 0;
end;

procedure BigShiftRightRound(var A: TJSBigInt; ABits: Integer);
var
  Tmp: TJSBigInt;
  LimbShift, BitShift, I, Src: Integer;
  V: UInt32;
  RoundUp: Boolean;
  Carry: QWord;
begin
  if ABits <= 0 then Exit;
  RoundUp := BigBit(A, ABits - 1);
  LimbShift := ABits div 32;
  BitShift := ABits mod 32;
  for I := 0 to High(Tmp) do
    Tmp[I] := 0;
  for I := 0 to High(A) do
  begin
    Src := I + LimbShift;
    if Src > High(A) then Break;
    V := A[Src];
    Tmp[I] := Tmp[I] or UInt32(QWord(V) shr BitShift);
    if (BitShift > 0) and (Src + 1 <= High(A)) then
      Tmp[I] := Tmp[I] or UInt32(QWord(A[Src + 1]) shl (32 - BitShift));
  end;
  A := Tmp;
  if RoundUp then
  begin
    Carry := 1;
    for I := 0 to High(A) do
    begin
      Carry := Carry + A[I];
      A[I] := UInt32(Carry and $FFFFFFFF);
      Carry := Carry shr 32;
      if Carry = 0 then Break;
    end;
  end;
end;

function BigIsZero(const A: TJSBigInt): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(A) do
    if A[I] <> 0 then
      Exit(False);
  Result := True;
end;

function BigDivSmall(var A: TJSBigInt; ADiv: UInt32): UInt32;
var
  I: Integer;
  Cur: QWord;
begin
  Cur := 0;
  for I := High(A) downto 0 do
  begin
    Cur := (Cur shl 32) or A[I];
    A[I] := UInt32(Cur div ADiv);
    Cur := Cur mod ADiv;
  end;
  Result := UInt32(Cur);
end;

function BigToDecimal(const A: TJSBigInt): UnicodeString;
var
  T: TJSBigInt;
  D: UInt32;
  Ch: UnicodeString;
begin
  T := A;
  Result := '';
  if BigIsZero(T) then
    Exit('0');
  while not BigIsZero(T) do
  begin
    D := BigDivSmall(T, 10);
    Ch := WideChar(Ord('0') + D);
    Result := Ch + Result;
  end;
end;

procedure BigAdd(var A: TJSBigInt; const B: TJSBigInt);
var
  I: Integer;
  Carry, Cur: QWord;
begin
  Carry := 0;
  for I := 0 to High(A) do
  begin
    Cur := QWord(A[I]) + QWord(B[I]) + Carry;
    A[I] := UInt32(Cur and $FFFFFFFF);
    Carry := Cur shr 32;
  end;
end;

// A := A - B (предполагается A >= B).
procedure BigSub(var A: TJSBigInt; const B: TJSBigInt);
var
  I: Integer;
  Borrow: Int64;
  Cur: Int64;
begin
  Borrow := 0;
  for I := 0 to High(A) do
  begin
    Cur := Int64(A[I]) - Int64(B[I]) - Borrow;
    if Cur < 0 then
    begin
      Cur := Cur + Int64($100000000);
      Borrow := 1;
    end
    else
      Borrow := 0;
    A[I] := UInt32(Cur);
  end;
end;

function BigCompare(const A, B: TJSBigInt): Integer;
var
  I: Integer;
begin
  for I := High(A) downto 0 do
  begin
    if A[I] < B[I] then
      Exit(-1);
    if A[I] > B[I] then
      Exit(1);
  end;
  Result := 0;
end;

function BigHighestBit(const A: TJSBigInt): Integer;
var
  I, Bits: Integer;
  V: UInt32;
begin
  for I := High(A) downto 0 do
    if A[I] <> 0 then
    begin
      V := A[I];
      Bits := 0;
      while V <> 0 do
      begin
        Inc(Bits);
        V := V shr 1;
      end;
      Exit(I * 32 + Bits - 1);
    end;
  Result := -1;
end;

// Точное значение |A| * 2^-1074 (сумма double-слагаемых в единицах 2^-1074)
// округляется к ближайшему double (round-to-nearest-even), включая subnormal
// и переполнение в ±Infinity.
// EN: Exact |A| * 2^-1074 (sum of double terms in 2^-1074 units) is rounded
// to the nearest double (round-to-nearest-even), including subnormals and
// overflow to ±Infinity.
function BigToDoubleSigned(const A: TJSBigInt; ANegative: Boolean): Double;
var
  P, K, E, I: Integer;
  R, Bits: QWord;
  D: Double;
  Guard, Sticky: Boolean;
begin
  P := BigHighestBit(A);
  if P < 0 then
    Exit(0);
  if P <= 51 then
  begin
    // Subnormal: fraction = A (52-bit field).
    R := (QWord(A[1] and $FFFFF) shl 32) or QWord(A[0]);
    Bits := R;
    if ANegative then
      Bits := Bits or (QWord(1) shl 63);
    Move(Bits, D, SizeOf(D));
    Exit(D);
  end;
  K := P - 52;
  R := 0;
  for I := 0 to 52 do
    if BigBit(A, K + I) then
      R := R or (QWord(1) shl I);
  if K > 0 then
  begin
    Guard := BigBit(A, K - 1);
    if Guard then
    begin
      Sticky := False;
      for I := 0 to K - 2 do
        if BigBit(A, I) then
        begin
          Sticky := True;
          Break;
        end;
      if Sticky or ((R and 1) <> 0) then
      begin
        Inc(R);
        if R = (QWord(1) shl 53) then
        begin
          R := R shr 1;
          Inc(K);
        end;
      end;
    end;
  end;
  E := K + 1;
  if E >= 2047 then
  begin
    if ANegative then
      Exit(-Infinity)
    else
      Exit(Infinity);
  end;
  Bits := (QWord(E) shl 52) or (R and QWord($FFFFFFFFFFFFF));
  if ANegative then
    Bits := Bits or (QWord(1) shl 63);
  Move(Bits, D, SizeOf(D));
  Result := D;
end;

// Добавляет конечное ненулевое double X в точную сумму (раздельно
// положительные и отрицательные слагаемые в единицах 2^-1074).
// EN: Adds a finite nonzero double X to the exact sum (separate positive and
// negative terms in units of 2^-1074).
procedure AccumulateDoubleTerm(var APos, ANeg: TJSBigInt; X: Double);
var
  BitsVal: QWord;
  ExpField, Shift: Integer;
  Mantissa: QWord;
  Term: TJSBigInt;
  Neg: Boolean;
  AbsVal: Double;
begin
  Neg := X < 0;
  AbsVal := Abs(X);
  Move(AbsVal, BitsVal, SizeOf(BitsVal));
  ExpField := Integer((BitsVal shr 52) and $7FF);
  Mantissa := BitsVal and QWord($000FFFFFFFFFFFFF);
  if ExpField = 0 then
    Shift := 0
  else
  begin
    Mantissa := Mantissa or (QWord(1) shl 52);
    Shift := ExpField - 1;
  end;
  BigSet(Term, Mantissa);
  if Shift > 0 then
    BigShiftLeft(Term, Shift);
  if Neg then
    BigAdd(ANeg, Term)
  else
    BigAdd(APos, Term);
end;

function ExactToFixed(ANumber: Double; ADigits: Integer): UnicodeString;
var
  BitsVal: QWord;
  AbsVal: Double;
  ExpField: Integer;
  Mantissa: QWord;
  E2: Integer;
  Big: TJSBigInt;
  I, Len, FracPos: Integer;
  Neg: Boolean;
  Digits: UnicodeString;
begin
  Neg := ANumber < 0;
  AbsVal := Abs(ANumber);
  Move(AbsVal, BitsVal, SizeOf(BitsVal));
  ExpField := Integer((BitsVal shr 52) and $7FF);
  Mantissa := BitsVal and QWord($000FFFFFFFFFFFFF);
  if ExpField = 0 then
    E2 := -1022 - 52
  else
  begin
    Mantissa := Mantissa or QWord(1) shl 52;
    E2 := ExpField - 1023 - 52;
  end;
  BigSet(Big, Mantissa);
  for I := 1 to ADigits do
    BigMulSmall(Big, 10);
  if E2 >= 0 then
    BigShiftLeft(Big, E2)
  else
    BigShiftRightRound(Big, -E2);
  Digits := BigToDecimal(Big);
  if ADigits > 0 then
  begin
    if Length(Digits) <= ADigits then
      Digits := StringOfChar('0', ADigits - Length(Digits) + 1) + Digits;
    FracPos := Length(Digits) - ADigits;
    Digits := Copy(Digits, 1, FracPos) + '.' +
      Copy(Digits, FracPos + 1, ADigits);
  end;
  if Neg then
    Result := '-' + Digits
  else
    Result := Digits;
end;

// Точные десятичные цифры ненулевого конечного положительного double:
// ADigits — значащие цифры без ведущих нулей, AExp — степень 10 первой цифры.
// EN: Exact decimal digits of a nonzero finite positive double: ADigits are
// significant digits without leading zeros, AExp is the base-10 exponent of
// the first digit.
procedure GetExactDecimal(AAbsNumber: Double; out ADigits: UnicodeString;
  out AExp: Integer);
var
  BitsVal: QWord;
  ExpField, E2, I: Integer;
  Mantissa: QWord;
  Big: TJSBigInt;
begin
  Move(AAbsNumber, BitsVal, SizeOf(BitsVal));
  ExpField := Integer((BitsVal shr 52) and $7FF);
  Mantissa := BitsVal and QWord($000FFFFFFFFFFFFF);
  if ExpField = 0 then
    E2 := -1022 - 52
  else
  begin
    Mantissa := Mantissa or (QWord(1) shl 52);
    E2 := ExpField - 1023 - 52;
  end;
  BigSet(Big, Mantissa);
  if E2 >= 0 then
  begin
    BigShiftLeft(Big, E2);
    ADigits := BigToDecimal(Big);
    AExp := Length(ADigits) - 1;
  end
  else
  begin
    // x = Mantissa * 2^E2 = (Mantissa * 5^-E2) / 10^-E2.
    // EN: x = Mantissa * 2^E2 = (Mantissa * 5^-E2) / 10^-E2.
    for I := 1 to -E2 do
      BigMulSmall(Big, 5);
    ADigits := BigToDecimal(Big);
    AExp := Length(ADigits) - (-E2) - 1;
  end;
end;

// Округляет точные цифры до APrecision значащих (half away from zero),
// дополняет нулями и корректирует экспоненту при переносе 999 -> 1000.
// EN: Rounds exact digits to APrecision significant digits (half away from
// zero), pads with zeros, and adjusts the exponent on 999 -> 1000 carry.
procedure RoundSignificantDigits(var ADigits: UnicodeString;
  APrecision: Integer; var AExp: Integer);
var
  I, Carry: Integer;
  S: UnicodeString;
begin
  if Length(ADigits) > APrecision then
  begin
    if ADigits[APrecision + 1] >= '5' then
    begin
      S := Copy(ADigits, 1, APrecision);
      Carry := 1;
      for I := APrecision downto 1 do
      begin
        if S[I] = '9' then
        begin
          S[I] := '0';
          Carry := 1;
        end
        else
        begin
          S[I] := WideChar(Ord(S[I]) + 1);
          Carry := 0;
          Break;
        end;
      end;
      if Carry <> 0 then
      begin
        S := '1' + StringOfChar('0', APrecision - 1);
        Inc(AExp);
      end;
      ADigits := S;
    end
    else
      ADigits := Copy(ADigits, 1, APrecision);
  end
  else if Length(ADigits) < APrecision then
    ADigits := ADigits + StringOfChar('0', APrecision - Length(ADigits));
end;

// Сборка экспоненциальной записи из округлённых значащих цифр и экспоненты.
// EN: Builds exponential notation from rounded significant digits and exponent.
function FormatExponentialDigits(const ADigits: UnicodeString;
  AExp: Integer; ANeg: Boolean): UnicodeString;
var
  S: UnicodeString;
begin
  S := '';
  if ANeg then
    S := '-';
  S := S + ADigits[1];
  if Length(ADigits) > 1 then
    S := S + '.' + Copy(ADigits, 2, Length(ADigits) - 1);
  S := S + 'e';
  if AExp >= 0 then
    S := S + '+' + UnicodeString(IntToStr(AExp))
  else
    S := S + UnicodeString(IntToStr(AExp));
  Result := S;
end;

// ES5 this-value checks для String/Number/Boolean prototypes: методы
// valueOf/toString не должны молча коэрсить чужой primitive/object.
// EN: ES5 this-value checks for String/Number/Boolean prototypes: valueOf/toString
// EN: must not silently coerce a foreign primitive/object.
function ThisStringValue(const AValue: TJSValue): UnicodeString;
begin
  if AValue is TJSStringObject then
    Exit(TJSStringObject(AValue).Value);
  if AValue.IsString then
    Exit(AValue.StringValue);
  raise EJSThrow.Create('TypeError: String method called on incompatible receiver',
    nil, 0, 0);
end;

function ThisNumberValue(const AValue: TJSValue): Double;
begin
  if AValue is TJSNumberObject then
    Exit(TJSNumberObject(AValue).Value);
  if AValue.IsNumber then
    Exit(AValue.NumberValue);
  raise EJSThrow.Create('TypeError: Number method called on incompatible receiver',
    nil, 0, 0);
end;

function ThisBigIntValue(const AValue: TJSValue): UnicodeString;
begin
  if AValue is TJSBigIntObject then
    Exit(TJSBigIntObject(AValue).Value);
  if AValue.IsBigInt then
    Exit(AValue.StringValue);
  raise EJSThrow.Create('TypeError: BigInt method called on incompatible receiver',
    nil, 0, 0);
end;

function ThisBooleanValue(const AValue: TJSValue): Boolean;
begin
  if AValue is TJSBooleanObject then
    Exit(TJSBooleanObject(AValue).Value);
  if AValue.IsBoolean then
    Exit(AValue.BoolValue);
  raise EJSThrow.Create('TypeError: Boolean method called on incompatible receiver',
    nil, 0, 0);
end;

// Cased-символ для правила final sigma; simple mapping у ß/ligatures совпадает,
// поэтому они добавляются явно.
// EN: Cased character for final-sigma rule; simple mapping of ß/ligatures matches,
// EN: so they are added explicitly.
function IsCasedChar(C: WideChar): Boolean;
begin
  if (C = #$00DF) or ((C >= #$FB00) and (C <= #$FB06)) then
    Exit(True);
  Result := UnicodeUpperCase(C) <> UnicodeLowerCase(C);
end;

// Приводит экспоненциальную запись к ES5-виду: нижний 'e', без ведущих
// нулей в экспоненте, с явным знаком.
// EN: Normalizes exponential notation to ES5 form: lowercase 'e', no leading
// EN: zeros in exponent, with explicit sign.
function NormalizeExponent(const S: UnicodeString): UnicodeString;
var
  P, I: Integer;
  Mant, Exp, Sign, Digits: UnicodeString;
begin
  P := Pos('E', S);
  if P = 0 then
    P := Pos('e', S);
  if P = 0 then
    Exit(S);
  Mant := Copy(S, 1, P - 1);
  Exp := Copy(S, P + 1, Length(S));
  Sign := '+';
  if (Exp <> '') and ((Exp[1] = '+') or (Exp[1] = '-')) then
  begin
    Sign := Exp[1];
    Delete(Exp, 1, 1);
  end;
  I := 0;
  while (I < Length(Exp)) and (Exp[I + 1] = '0') do
    Inc(I);
  Digits := Copy(Exp, I + 1, Length(Exp));
  if Digits = '' then
    Digits := '0';
  Result := Mant + 'e' + Sign + Digits;
end;

// Преобразует обычную десятичную запись JSNumberToString в экспоненциальную
// без потери цифр (используется toExponential без fractionDigits).
// EN: Converts plain decimal JSNumberToString output to exponential without losing
// EN: digits (used by toExponential without fractionDigits).
function DecimalToExponential(const S: UnicodeString): UnicodeString;
var
  T, IntPart, Frac, Digits, Mant: UnicodeString;
  I, First, Exp: Integer;
  Neg: Boolean;
begin
  if Pos('e', S) > 0 then
    Exit(NormalizeExponent(S));
  if Pos('E', S) > 0 then
    Exit(NormalizeExponent(S));
  T := S;
  Neg := (T <> '') and (T[1] = '-');
  if Neg then
    Delete(T, 1, 1);
  I := Pos('.', T);
  if I = 0 then
  begin
    IntPart := T;
    Frac := '';
  end
  else
  begin
    IntPart := Copy(T, 1, I - 1);
    Frac := Copy(T, I + 1, Length(T));
  end;
  Digits := IntPart + Frac;
  First := 1;
  while (First <= Length(Digits)) and (Digits[First] = '0') do
    Inc(First);
  if First > Length(Digits) then
    Exit('0e+0');
  Exp := Length(IntPart) - First;
  Mant := Copy(Digits, First, Length(Digits));
  while (Length(Mant) > 1) and (Mant[Length(Mant)] = '0') do
    Delete(Mant, Length(Mant), 1);
  if Length(Mant) > 1 then
    Mant := Mant[1] + '.' + Copy(Mant, 2, Length(Mant));
  if Neg then
    Mant := '-' + Mant;
  if Exp >= 0 then
    Result := Mant + 'e+' + UnicodeString(IntToStr(Exp))
  else
    Result := Mant + 'e-' + UnicodeString(IntToStr(-Exp));
end;

function CodePointAt(const S: UnicodeString; APos: Integer;
  out ALen: Integer): Cardinal; forward;

// Добавляет code point в UTF-16 строку (суррогатная пара для > U+FFFF).
// EN: Appends a code point to a UTF-16 string (surrogate pair above U+FFFF).
procedure AppendCodePoint(var AResult: UnicodeString; ACode: Cardinal);
var
  Hi, Lo: Cardinal;
begin
  if ACode <= $FFFF then
    AResult := AResult + WideChar(ACode)
  else
  begin
    Hi := $D800 + ((ACode - $10000) shr 10);
    Lo := $DC00 + ((ACode - $10000) and $3FF);
    AResult := AResult + WideChar(Hi) + WideChar(Lo);
  end;
end;

// Сгенерированные таблицы простого case mapping (BMP + supplementary,
// Unicode 17): диапазон [start..end] с линейным отображением в targetStart.
// Упаковка QWord: start (21 бит) | end (21 бит) | targetStart (21 бит).
// Многосимвольные SpecialCasing-отображения обрабатываются отдельно в
// StrUpper/StrLower.
// EN: Generated simple case-mapping tables (BMP + supplementary, Unicode 17):
// range [start..end] linearly mapping to targetStart. QWord packing:
// start (21 bits) | end (21 bits) | targetStart (21 bits). Multi-character
// SpecialCasing mappings are handled separately in StrUpper/StrLower.
const
  JSSimpleUpperRanges: array[0..686] of QWord = (
    $000E700016A000B5, $000300001EC000E0, $000360001FC000F8, $0005E0001FE000FF, $0004000020200101, $0004080020600103,
    $0004100020A00105, $0004180020E00107, $0004200021200109, $000428002160010B, $0004300021A0010D, $0004380021E0010F,
    $0004400022200111, $0004480022600113, $0004500022A00115, $0004580022E00117, $0004600023200119, $000468002360011B,
    $0004700023A0011D, $0004780023E0011F, $0004800024200121, $0004880024600123, $0004900024A00125, $0004980024E00127,
    $0004A00025200129, $0004A8002560012B, $0004B00025A0012D, $0004B80025E0012F, $0001240026200131, $0004C80026600133,
    $0004D00026A00135, $0004D80026E00137, $0004E4002740013A, $0004EC002780013C, $0004F40027C0013E, $0004FC0028000140,
    $0005040028400142, $00050C0028800144, $0005140028C00146, $00051C0029000148, $000528002960014B, $0005300029A0014D,
    $0005380029E0014F, $000540002A200151, $000548002A600153, $000550002AA00155, $000558002AE00157, $000560002B200159,
    $000568002B60015B, $000570002BA0015D, $000578002BE0015F, $000580002C200161, $000588002C600163, $000590002CA00165,
    $000598002CE00167, $0005A0002D200169, $0005A8002D60016B, $0005B0002DA0016D, $0005B8002DE0016F, $0005C0002E200171,
    $0005C8002E600173, $0005D0002EA00175, $0005D8002EE00177, $0005E4002F40017A, $0005EC002F80017C, $0005F4002FC0017E,
    $00014C002FE0017F, $00090C0030000180, $0006080030600183, $0006100030A00185, $00061C0031000188, $00062C003180018C,
    $0006440032400192, $0007D80032A00195, $0006600033200199, $0008F4003340019A, $029F70003360019B, $0008800033C0019E,
    $00068000342001A1, $00068800346001A3, $0006900034A001A5, $00069C00350001A8, $0006B00035A001AD, $0006BC00360001B0,
    $0006CC00368001B4, $0006D40036C001B6, $0006E000372001B9, $0006F00037A001BD, $0007DC0037E001BF, $0007100038A001C5,
    $0007100038C001C6, $00071C00390001C8, $00071C00392001C9, $00072800396001CB, $00072800398001CC, $0007340039C001CE,
    $00073C003A0001D0, $000744003A4001D2, $00074C003A8001D4, $000754003AC001D6, $00075C003B0001D8, $000764003B4001DA,
    $00076C003B8001DC, $000638003BA001DD, $000778003BE001DF, $000780003C2001E1, $000788003C6001E3, $000790003CA001E5,
    $000798003CE001E7, $0007A0003D2001E9, $0007A8003D6001EB, $0007B0003DA001ED, $0007B8003DE001EF, $0007C4003E4001F2,
    $0007C4003E6001F3, $0007D0003EA001F5, $0007E0003F2001F9, $0007E8003F6001FB, $0007F0003FA001FD, $0007F8003FE001FF,
    $0008000040200201, $0008080040600203, $0008100040A00205, $0008180040E00207, $0008200041200209, $000828004160020B,
    $0008300041A0020D, $0008380041E0020F, $0008400042200211, $0008480042600213, $0008500042A00215, $0008580042E00217,
    $0008600043200219, $000868004360021B, $0008700043A0021D, $0008780043E0021F, $0008880044600223, $0008900044A00225,
    $0008980044E00227, $0008A00045200229, $0008A8004560022B, $0008B00045A0022D, $0008B80045E0022F, $0008C00046200231,
    $0008C80046600233, $0008EC004780023C, $00B1F8004800023F, $0009040048400242, $0009180048E00247, $0009200049200249,
    $000928004960024B, $0009300049A0024D, $0009380049E0024F, $00B1BC004A000250, $00B1B4004A200251, $00B1C0004A400252,
    $000604004A600253, $000618004A800254, $000624004AE00256, $00063C004B200259, $000640004B60025B, $029EAC004B80025C,
    $00064C004C000260, $029EB0004C200261, $000650004C600263, $029F2C004C800264, $029E34004CA00265, $029EA8004CC00266,
    $00065C004D000268, $000658004D200269, $029EB8004D40026A, $00B188004D60026B, $029EB4004D80026C, $000670004DE0026F,
    $00B1B8004E200271, $000674004E400272, $00067C004EA00275, $00B190004FA0027D, $0006980050000280, $029F140050400282,
    $0006A40050600283, $029EC40050E00287, $0006B80051000288, $0009100051200289, $0006C4005160028A, $000914005180028C,
    $0006DC0052400292, $029EC80053A0029D, $029EC00053C0029E, $000E640068A00345, $000DC0006E200371, $000DC8006E600373,
    $000DD8006EE00377, $000FF4006FA0037B, $000E1800758003AC, $000E200075E003AD, $000E4400782003B1, $000E8C00784003C2,
    $000E8C00796003C3, $000E3000798003CC, $000E380079C003CD, $000E48007A0003D0, $000E60007A2003D1, $000E98007AA003D5,
    $000E80007AC003D6, $000F3C007AE003D7, $000F60007B2003D9, $000F68007B6003DB, $000F70007BA003DD, $000F78007BE003DF,
    $000F80007C2003E1, $000F88007C6003E3, $000F90007CA003E5, $000F98007CE003E7, $000FA0007D2003E9, $000FA8007D6003EB,
    $000FB0007DA003ED, $000FB8007DE003EF, $000E68007E0003F0, $000E84007E2003F1, $000FE4007E4003F2, $000DFC007E6003F3,
    $000E54007EA003F5, $000FDC007F0003F8, $000FE8007F6003FB, $0010400089E00430, $001000008BE00450, $001180008C200461,
    $001188008C600463, $001190008CA00465, $001198008CE00467, $0011A0008D200469, $0011A8008D60046B, $0011B0008DA0046D,
    $0011B8008DE0046F, $0011C0008E200471, $0011C8008E600473, $0011D0008EA00475, $0011D8008EE00477, $0011E0008F200479,
    $0011E8008F60047B, $0011F0008FA0047D, $0011F8008FE0047F, $0012000090200481, $001228009160048B, $0012300091A0048D,
    $0012380091E0048F, $0012400092200491, $0012480092600493, $0012500092A00495, $0012580092E00497, $0012600093200499,
    $001268009360049B, $0012700093A0049D, $0012780093E0049F, $00128000942004A1, $00128800946004A3, $0012900094A004A5,
    $0012980094E004A7, $0012A000952004A9, $0012A800956004AB, $0012B00095A004AD, $0012B80095E004AF, $0012C000962004B1,
    $0012C800966004B3, $0012D00096A004B5, $0012D80096E004B7, $0012E000972004B9, $0012E800976004BB, $0012F00097A004BD,
    $0012F80097E004BF, $00130400984004C2, $00130C00988004C4, $0013140098C004C6, $00131C00990004C8, $00132400994004CA,
    $00132C00998004CC, $0013340099C004CE, $0013000099E004CF, $001340009A2004D1, $001348009A6004D3, $001350009AA004D5,
    $001358009AE004D7, $001360009B2004D9, $001368009B6004DB, $001370009BA004DD, $001378009BE004DF, $001380009C2004E1,
    $001388009C6004E3, $001390009CA004E5, $001398009CE004E7, $0013A0009D2004E9, $0013A8009D6004EB, $0013B0009DA004ED,
    $0013B8009DE004EF, $0013C0009E2004F1, $0013C8009E6004F3, $0013D0009EA004F5, $0013D8009EE004F7, $0013E0009F2004F9,
    $0013E8009F6004FB, $0013F0009FA004FD, $0013F8009FE004FF, $00140000A0200501, $00140800A0600503, $00141000A0A00505,
    $00141800A0E00507, $00142000A1200509, $00142800A160050B, $00143000A1A0050D, $00143800A1E0050F, $00144000A2200511,
    $00144800A2600513, $00145000A2A00515, $00145800A2E00517, $00146000A3200519, $00146800A360051B, $00147000A3A0051D,
    $00147800A3E0051F, $00148000A4200521, $00148800A4600523, $00149000A4A00525, $00149800A4E00527, $0014A000A5200529,
    $0014A800A560052B, $0014B000A5A0052D, $0014B800A5E0052F, $0014C400B0C00561, $007240021F4010D0, $0072F4021FE010FD,
    $004FC0027FA013F8, $0010480390001C80, $0010500390201C81, $0010780390401C82, $0010840390801C83, $0010880390A01C85,
    $0010A80390C01C86, $0011880390E01C87, $0299280391001C88, $0072240391401C8A, $029DF403AF201D79, $00B18C03AFA01D7D,
    $029F1803B1C01D8E, $00780003C0201E01, $00780803C0601E03, $00781003C0A01E05, $00781803C0E01E07, $00782003C1201E09,
    $00782803C1601E0B, $00783003C1A01E0D, $00783803C1E01E0F, $00784003C2201E11, $00784803C2601E13, $00785003C2A01E15,
    $00785803C2E01E17, $00786003C3201E19, $00786803C3601E1B, $00787003C3A01E1D, $00787803C3E01E1F, $00788003C4201E21,
    $00788803C4601E23, $00789003C4A01E25, $00789803C4E01E27, $0078A003C5201E29, $0078A803C5601E2B, $0078B003C5A01E2D,
    $0078B803C5E01E2F, $0078C003C6201E31, $0078C803C6601E33, $0078D003C6A01E35, $0078D803C6E01E37, $0078E003C7201E39,
    $0078E803C7601E3B, $0078F003C7A01E3D, $0078F803C7E01E3F, $00790003C8201E41, $00790803C8601E43, $00791003C8A01E45,
    $00791803C8E01E47, $00792003C9201E49, $00792803C9601E4B, $00793003C9A01E4D, $00793803C9E01E4F, $00794003CA201E51,
    $00794803CA601E53, $00795003CAA01E55, $00795803CAE01E57, $00796003CB201E59, $00796803CB601E5B, $00797003CBA01E5D,
    $00797803CBE01E5F, $00798003CC201E61, $00798803CC601E63, $00799003CCA01E65, $00799803CCE01E67, $0079A003CD201E69,
    $0079A803CD601E6B, $0079B003CDA01E6D, $0079B803CDE01E6F, $0079C003CE201E71, $0079C803CE601E73, $0079D003CEA01E75,
    $0079D803CEE01E77, $0079E003CF201E79, $0079E803CF601E7B, $0079F003CFA01E7D, $0079F803CFE01E7F, $007A0003D0201E81,
    $007A0803D0601E83, $007A1003D0A01E85, $007A1803D0E01E87, $007A2003D1201E89, $007A2803D1601E8B, $007A3003D1A01E8D,
    $007A3803D1E01E8F, $007A4003D2201E91, $007A4803D2601E93, $007A5003D2A01E95, $00798003D3601E9B, $007A8003D4201EA1,
    $007A8803D4601EA3, $007A9003D4A01EA5, $007A9803D4E01EA7, $007AA003D5201EA9, $007AA803D5601EAB, $007AB003D5A01EAD,
    $007AB803D5E01EAF, $007AC003D6201EB1, $007AC803D6601EB3, $007AD003D6A01EB5, $007AD803D6E01EB7, $007AE003D7201EB9,
    $007AE803D7601EBB, $007AF003D7A01EBD, $007AF803D7E01EBF, $007B0003D8201EC1, $007B0803D8601EC3, $007B1003D8A01EC5,
    $007B1803D8E01EC7, $007B2003D9201EC9, $007B2803D9601ECB, $007B3003D9A01ECD, $007B3803D9E01ECF, $007B4003DA201ED1,
    $007B4803DA601ED3, $007B5003DAA01ED5, $007B5803DAE01ED7, $007B6003DB201ED9, $007B6803DB601EDB, $007B7003DBA01EDD,
    $007B7803DBE01EDF, $007B8003DC201EE1, $007B8803DC601EE3, $007B9003DCA01EE5, $007B9803DCE01EE7, $007BA003DD201EE9,
    $007BA803DD601EEB, $007BB003DDA01EED, $007BB803DDE01EEF, $007BC003DE201EF1, $007BC803DE601EF3, $007BD003DEA01EF5,
    $007BD803DEE01EF7, $007BE003DF201EF9, $007BE803DF601EFB, $007BF003DFA01EFD, $007BF803DFE01EFF, $007C2003E0E01F00,
    $007C6003E2A01F10, $007CA003E4E01F20, $007CE003E6E01F30, $007D2003E8A01F40, $007D6403EA201F51, $007D6C03EA601F53,
    $007D7403EAA01F55, $007D7C03EAE01F57, $007DA003ECE01F60, $007EE803EE201F70, $007F2003EEA01F72, $007F6803EEE01F76,
    $007FE003EF201F78, $007FA803EF601F7A, $007FE803EFA01F7C, $007EE003F6201FB0, $000E6403F7C01FBE, $007F6003FA201FD0,
    $007FA003FC201FE0, $007FB003FCA01FE5, $0084C80429C0214E, $008580042FE02170, $00860C0430802184, $0092D8049D2024D0,
    $00B000058BE02C30, $00B180058C202C61, $0008E8058CA02C65, $0008F8058CC02C66, $00B19C058D002C68, $00B1A4058D402C6A,
    $00B1AC058D802C6C, $00B1C8058E602C73, $00B1D4058EC02C76, $00B2000590202C81, $00B2080590602C83, $00B2100590A02C85,
    $00B2180590E02C87, $00B2200591202C89, $00B2280591602C8B, $00B2300591A02C8D, $00B2380591E02C8F, $00B2400592202C91,
    $00B2480592602C93, $00B2500592A02C95, $00B2580592E02C97, $00B2600593202C99, $00B2680593602C9B, $00B2700593A02C9D,
    $00B2780593E02C9F, $00B2800594202CA1, $00B2880594602CA3, $00B2900594A02CA5, $00B2980594E02CA7, $00B2A00595202CA9,
    $00B2A80595602CAB, $00B2B00595A02CAD, $00B2B80595E02CAF, $00B2C00596202CB1, $00B2C80596602CB3, $00B2D00596A02CB5,
    $00B2D80596E02CB7, $00B2E00597202CB9, $00B2E80597602CBB, $00B2F00597A02CBD, $00B2F80597E02CBF, $00B3000598202CC1,
    $00B3080598602CC3, $00B3100598A02CC5, $00B3180598E02CC7, $00B3200599202CC9, $00B3280599602CCB, $00B3300599A02CCD,
    $00B3380599E02CCF, $00B340059A202CD1, $00B348059A602CD3, $00B350059AA02CD5, $00B358059AE02CD7, $00B360059B202CD9,
    $00B368059B602CDB, $00B370059BA02CDD, $00B378059BE02CDF, $00B380059C202CE1, $00B388059C602CE3, $00B3AC059D802CEC,
    $00B3B4059DC02CEE, $00B3C8059E602CF3, $00428005A4A02D00, $00431C05A4E02D27, $00433405A5A02D2D, $02990014C820A641,
    $02990814C860A643, $02991014C8A0A645, $02991814C8E0A647, $02992014C920A649, $02992814C960A64B, $02993014C9A0A64D,
    $02993814C9E0A64F, $02994014CA20A651, $02994814CA60A653, $02995014CAA0A655, $02995814CAE0A657, $02996014CB20A659,
    $02996814CB60A65B, $02997014CBA0A65D, $02997814CBE0A65F, $02998014CC20A661, $02998814CC60A663, $02999014CCA0A665,
    $02999814CCE0A667, $0299A014CD20A669, $0299A814CD60A66B, $0299B014CDA0A66D, $029A0014D020A681, $029A0814D060A683,
    $029A1014D0A0A685, $029A1814D0E0A687, $029A2014D120A689, $029A2814D160A68B, $029A3014D1A0A68D, $029A3814D1E0A68F,
    $029A4014D220A691, $029A4814D260A693, $029A5014D2A0A695, $029A5814D2E0A697, $029A6014D320A699, $029A6814D360A69B,
    $029C8814E460A723, $029C9014E4A0A725, $029C9814E4E0A727, $029CA014E520A729, $029CA814E560A72B, $029CB014E5A0A72D,
    $029CB814E5E0A72F, $029CC814E660A733, $029CD014E6A0A735, $029CD814E6E0A737, $029CE014E720A739, $029CE814E760A73B,
    $029CF014E7A0A73D, $029CF814E7E0A73F, $029D0014E820A741, $029D0814E860A743, $029D1014E8A0A745, $029D1814E8E0A747,
    $029D2014E920A749, $029D2814E960A74B, $029D3014E9A0A74D, $029D3814E9E0A74F, $029D4014EA20A751, $029D4814EA60A753,
    $029D5014EAA0A755, $029D5814EAE0A757, $029D6014EB20A759, $029D6814EB60A75B, $029D7014EBA0A75D, $029D7814EBE0A75F,
    $029D8014EC20A761, $029D8814EC60A763, $029D9014ECA0A765, $029D9814ECE0A767, $029DA014ED20A769, $029DA814ED60A76B,
    $029DB014EDA0A76D, $029DB814EDE0A76F, $029DE414EF40A77A, $029DEC14EF80A77C, $029DF814EFE0A77F, $029E0014F020A781,
    $029E0814F060A783, $029E1014F0A0A785, $029E1814F0E0A787, $029E2C14F180A78C, $029E4014F220A791, $029E4814F260A793,
    $029F1014F280A794, $029E5814F2E0A797, $029E6014F320A799, $029E6814F360A79B, $029E7014F3A0A79D, $029E7814F3E0A79F,
    $029E8014F420A7A1, $029E8814F460A7A3, $029E9014F4A0A7A5, $029E9814F4E0A7A7, $029EA014F520A7A9, $029ED014F6A0A7B5,
    $029ED814F6E0A7B7, $029EE014F720A7B9, $029EE814F760A7BB, $029EF014F7A0A7BD, $029EF814F7E0A7BF, $029F0014F820A7C1,
    $029F0814F860A7C3, $029F1C14F900A7C8, $029F2414F940A7CA, $029F3014F9A0A7CD, $029F3814F9E0A7CF, $029F4014FA20A7D1,
    $029F4814FA60A7D3, $029F5014FAA0A7D5, $029F5814FAE0A7D7, $029F6014FB20A7D9, $029F6814FB60A7DB, $029FD414FEC0A7F6,
    $029ECC156A60AB53, $004E801577E0AB70, $03FC841FEB40FF41, $0410002089E10428, $0412C0209F6104D8, $0415C020B4210597,
    $0415F020B62105A3, $04163020B72105B3, $04165020B78105BB, $043200219E410CC0, $04354021B0A10D70, $046280231BE118C0,
    $05B9002DCFE16E60, $05BA802DDA616EBB, $07A4003D2861E922
  );
  JSSimpleLowerRanges: array[0..675] of QWord = (
    $000380001AC000C0, $0003E0001BC000D8, $0004040020000100, $00040C0020400102, $0004140020800104, $00041C0020C00106,
    $0004240021000108, $00042C002140010A, $000434002180010C, $00043C0021C0010E, $0004440022000110, $00044C0022400112,
    $0004540022800114, $00045C0022C00116, $0004640023000118, $00046C002340011A, $000474002380011C, $00047C0023C0011E,
    $0004840024000120, $00048C0024400122, $0004940024800124, $00049C0024C00126, $0004A40025000128, $0004AC002540012A,
    $0004B4002580012C, $0004BC0025C0012E, $0004CC0026400132, $0004D40026800134, $0004DC0026C00136, $0004E80027200139,
    $0004F0002760013B, $0004F80027A0013D, $0005000027E0013F, $0005080028200141, $0005100028600143, $0005180028A00145,
    $0005200028E00147, $00052C002940014A, $000534002980014C, $00053C0029C0014E, $000544002A000150, $00054C002A400152,
    $000554002A800154, $00055C002AC00156, $000564002B000158, $00056C002B40015A, $000574002B80015C, $00057C002BC0015E,
    $000584002C000160, $00058C002C400162, $000594002C800164, $00059C002CC00166, $0005A4002D000168, $0005AC002D40016A,
    $0005B4002D80016C, $0005BC002DC0016E, $0005C4002E000170, $0005CC002E400172, $0005D4002E800174, $0005DC002EC00176,
    $0003FC002F000178, $0005E8002F200179, $0005F0002F60017B, $0005F8002FA0017D, $00094C0030200181, $00060C0030400182,
    $0006140030800184, $0009500030C00186, $0006200030E00187, $0009580031400189, $000630003160018B, $0007740031C0018E,
    $0009640031E0018F, $00096C0032000190, $0006480032200191, $0009800032600193, $00098C0032800194, $0009A40032C00196,
    $0009A00032E00197, $0006640033000198, $0009BC003380019C, $0009C80033A0019D, $0009D40033E0019F, $00068400340001A0,
    $00068C00344001A2, $00069400348001A4, $000A000034C001A6, $0006A00034E001A7, $000A0C00352001A9, $0006B400358001AC,
    $000A200035C001AE, $0006C00035E001AF, $000A2800364001B1, $0006D000366001B3, $0006D80036A001B5, $000A480036E001B7,
    $0006E400370001B8, $0006F400378001BC, $00071800388001C4, $0007180038A001C5, $0007240038E001C7, $00072400390001C8,
    $00073000394001CA, $00073000396001CB, $0007380039A001CD, $0007400039E001CF, $000748003A2001D1, $000750003A6001D3,
    $000758003AA001D5, $000760003AE001D7, $000768003B2001D9, $000770003B6001DB, $00077C003BC001DE, $000784003C0001E0,
    $00078C003C4001E2, $000794003C8001E4, $00079C003CC001E6, $0007A4003D0001E8, $0007AC003D4001EA, $0007B4003D8001EC,
    $0007BC003DC001EE, $0007CC003E2001F1, $0007CC003E4001F2, $0007D4003E8001F4, $000654003EC001F6, $0006FC003EE001F7,
    $0007E4003F0001F8, $0007EC003F4001FA, $0007F4003F8001FC, $0007FC003FC001FE, $0008040040000200, $00080C0040400202,
    $0008140040800204, $00081C0040C00206, $0008240041000208, $00082C004140020A, $000834004180020C, $00083C0041C0020E,
    $0008440042000210, $00084C0042400212, $0008540042800214, $00085C0042C00216, $0008640043000218, $00086C004340021A,
    $000874004380021C, $00087C0043C0021E, $0006780044000220, $00088C0044400222, $0008940044800224, $00089C0044C00226,
    $0008A40045000228, $0008AC004540022A, $0008B4004580022C, $0008BC0045C0022E, $0008C40046000230, $0008CC0046400232,
    $00B194004740023A, $0008F0004760023B, $0006680047A0023D, $00B1980047C0023E, $0009080048200241, $0006000048600243,
    $000A240048800244, $000A300048A00245, $00091C0048C00246, $0009240049000248, $00092C004940024A, $000934004980024C,
    $00093C0049C0024E, $000DC4006E000370, $000DCC006E400372, $000DDC006EC00376, $000FCC006FE0037F, $000EB00070C00386,
    $000EB40071400388, $000F30007180038C, $000F340071E0038E, $000EC40074200391, $000F0C00756003A3, $000F5C0079E003CF,
    $000F64007B0003D8, $000F6C007B4003DA, $000F74007B8003DC, $000F7C007BC003DE, $000F84007C0003E0, $000F8C007C4003E2,
    $000F94007C8003E4, $000F9C007CC003E6, $000FA4007D0003E8, $000FAC007D4003EA, $000FB4007D8003EC, $000FBC007DC003EE,
    $000EE0007E8003F4, $000FE0007EE003F7, $000FC8007F2003F9, $000FEC007F4003FA, $000DEC007FE003FD, $0011400081E00400,
    $0010C00085E00410, $001184008C000460, $00118C008C400462, $001194008C800464, $00119C008CC00466, $0011A4008D000468,
    $0011AC008D40046A, $0011B4008D80046C, $0011BC008DC0046E, $0011C4008E000470, $0011CC008E400472, $0011D4008E800474,
    $0011DC008EC00476, $0011E4008F000478, $0011EC008F40047A, $0011F4008F80047C, $0011FC008FC0047E, $0012040090000480,
    $00122C009140048A, $001234009180048C, $00123C0091C0048E, $0012440092000490, $00124C0092400492, $0012540092800494,
    $00125C0092C00496, $0012640093000498, $00126C009340049A, $001274009380049C, $00127C0093C0049E, $00128400940004A0,
    $00128C00944004A2, $00129400948004A4, $00129C0094C004A6, $0012A400950004A8, $0012AC00954004AA, $0012B400958004AC,
    $0012BC0095C004AE, $0012C400960004B0, $0012CC00964004B2, $0012D400968004B4, $0012DC0096C004B6, $0012E400970004B8,
    $0012EC00974004BA, $0012F400978004BC, $0012FC0097C004BE, $00133C00980004C0, $00130800982004C1, $00131000986004C3,
    $0013180098A004C5, $0013200098E004C7, $00132800992004C9, $00133000996004CB, $0013380099A004CD, $001344009A0004D0,
    $00134C009A4004D2, $001354009A8004D4, $00135C009AC004D6, $001364009B0004D8, $00136C009B4004DA, $001374009B8004DC,
    $00137C009BC004DE, $001384009C0004E0, $00138C009C4004E2, $001394009C8004E4, $00139C009CC004E6, $0013A4009D0004E8,
    $0013AC009D4004EA, $0013B4009D8004EC, $0013BC009DC004EE, $0013C4009E0004F0, $0013CC009E4004F2, $0013D4009E8004F4,
    $0013DC009EC004F6, $0013E4009F0004F8, $0013EC009F4004FA, $0013F4009F8004FC, $0013FC009FC004FE, $00140400A0000500,
    $00140C00A0400502, $00141400A0800504, $00141C00A0C00506, $00142400A1000508, $00142C00A140050A, $00143400A180050C,
    $00143C00A1C0050E, $00144400A2000510, $00144C00A2400512, $00145400A2800514, $00145C00A2C00516, $00146400A3000518,
    $00146C00A340051A, $00147400A380051C, $00147C00A3C0051E, $00148400A4000520, $00148C00A4400522, $00149400A4800524,
    $00149C00A4C00526, $0014A400A5000528, $0014AC00A540052A, $0014B400A580052C, $0014BC00A5C0052E, $00158400AAC00531,
    $00B4000218A010A0, $00B49C0218E010C7, $00B4B40219A010CD, $02ADC0027DE013A0, $004FE0027EA013F0, $0072280391201C89,
    $0043400397401C90, $0043F40397E01CBD, $00780403C0001E00, $00780C03C0401E02, $00781403C0801E04, $00781C03C0C01E06,
    $00782403C1001E08, $00782C03C1401E0A, $00783403C1801E0C, $00783C03C1C01E0E, $00784403C2001E10, $00784C03C2401E12,
    $00785403C2801E14, $00785C03C2C01E16, $00786403C3001E18, $00786C03C3401E1A, $00787403C3801E1C, $00787C03C3C01E1E,
    $00788403C4001E20, $00788C03C4401E22, $00789403C4801E24, $00789C03C4C01E26, $0078A403C5001E28, $0078AC03C5401E2A,
    $0078B403C5801E2C, $0078BC03C5C01E2E, $0078C403C6001E30, $0078CC03C6401E32, $0078D403C6801E34, $0078DC03C6C01E36,
    $0078E403C7001E38, $0078EC03C7401E3A, $0078F403C7801E3C, $0078FC03C7C01E3E, $00790403C8001E40, $00790C03C8401E42,
    $00791403C8801E44, $00791C03C8C01E46, $00792403C9001E48, $00792C03C9401E4A, $00793403C9801E4C, $00793C03C9C01E4E,
    $00794403CA001E50, $00794C03CA401E52, $00795403CA801E54, $00795C03CAC01E56, $00796403CB001E58, $00796C03CB401E5A,
    $00797403CB801E5C, $00797C03CBC01E5E, $00798403CC001E60, $00798C03CC401E62, $00799403CC801E64, $00799C03CCC01E66,
    $0079A403CD001E68, $0079AC03CD401E6A, $0079B403CD801E6C, $0079BC03CDC01E6E, $0079C403CE001E70, $0079CC03CE401E72,
    $0079D403CE801E74, $0079DC03CEC01E76, $0079E403CF001E78, $0079EC03CF401E7A, $0079F403CF801E7C, $0079FC03CFC01E7E,
    $007A0403D0001E80, $007A0C03D0401E82, $007A1403D0801E84, $007A1C03D0C01E86, $007A2403D1001E88, $007A2C03D1401E8A,
    $007A3403D1801E8C, $007A3C03D1C01E8E, $007A4403D2001E90, $007A4C03D2401E92, $007A5403D2801E94, $00037C03D3C01E9E,
    $007A8403D4001EA0, $007A8C03D4401EA2, $007A9403D4801EA4, $007A9C03D4C01EA6, $007AA403D5001EA8, $007AAC03D5401EAA,
    $007AB403D5801EAC, $007ABC03D5C01EAE, $007AC403D6001EB0, $007ACC03D6401EB2, $007AD403D6801EB4, $007ADC03D6C01EB6,
    $007AE403D7001EB8, $007AEC03D7401EBA, $007AF403D7801EBC, $007AFC03D7C01EBE, $007B0403D8001EC0, $007B0C03D8401EC2,
    $007B1403D8801EC4, $007B1C03D8C01EC6, $007B2403D9001EC8, $007B2C03D9401ECA, $007B3403D9801ECC, $007B3C03D9C01ECE,
    $007B4403DA001ED0, $007B4C03DA401ED2, $007B5403DA801ED4, $007B5C03DAC01ED6, $007B6403DB001ED8, $007B6C03DB401EDA,
    $007B7403DB801EDC, $007B7C03DBC01EDE, $007B8403DC001EE0, $007B8C03DC401EE2, $007B9403DC801EE4, $007B9C03DCC01EE6,
    $007BA403DD001EE8, $007BAC03DD401EEA, $007BB403DD801EEC, $007BBC03DDC01EEE, $007BC403DE001EF0, $007BCC03DE401EF2,
    $007BD403DE801EF4, $007BDC03DEC01EF6, $007BE403DF001EF8, $007BEC03DF401EFA, $007BF403DF801EFC, $007BFC03DFC01EFE,
    $007C0003E1E01F08, $007C4003E3A01F18, $007C8003E5E01F28, $007CC003E7E01F38, $007D0003E9A01F48, $007D4403EB201F59,
    $007D4C03EB601F5B, $007D5403EBA01F5D, $007D5C03EBE01F5F, $007D8003EDE01F68, $007E0003F1E01F88, $007E4003F3E01F98,
    $007E8003F5E01FA8, $007EC003F7201FB8, $007DC003F7601FBA, $007ECC03F7801FBC, $007DC803F9601FC8, $007F0C03F9801FCC,
    $007F4003FB201FD8, $007DD803FB601FDA, $007F8003FD201FE8, $007DE803FD601FEA, $007F9403FD801FEC, $007DE003FF201FF8,
    $007DF003FF601FFA, $007FCC03FF801FFC, $000F240424C02126, $0001AC042540212A, $000394042560212B, $0085380426402132,
    $0085C0042DE02160, $0086100430602183, $0093400499E024B6, $00B0C00585E02C00, $00B184058C002C60, $0009AC058C402C62,
    $0075F4058C602C63, $0009F4058C802C64, $00B1A0058CE02C67, $00B1A8058D202C69, $00B1B0058D602C6B, $000944058DA02C6D,
    $0009C4058DC02C6E, $000940058DE02C6F, $000948058E002C70, $00B1CC058E402C72, $00B1D8058EA02C75, $0008FC058FE02C7E,
    $00B2040590002C80, $00B20C0590402C82, $00B2140590802C84, $00B21C0590C02C86, $00B2240591002C88, $00B22C0591402C8A,
    $00B2340591802C8C, $00B23C0591C02C8E, $00B2440592002C90, $00B24C0592402C92, $00B2540592802C94, $00B25C0592C02C96,
    $00B2640593002C98, $00B26C0593402C9A, $00B2740593802C9C, $00B27C0593C02C9E, $00B2840594002CA0, $00B28C0594402CA2,
    $00B2940594802CA4, $00B29C0594C02CA6, $00B2A40595002CA8, $00B2AC0595402CAA, $00B2B40595802CAC, $00B2BC0595C02CAE,
    $00B2C40596002CB0, $00B2CC0596402CB2, $00B2D40596802CB4, $00B2DC0596C02CB6, $00B2E40597002CB8, $00B2EC0597402CBA,
    $00B2F40597802CBC, $00B2FC0597C02CBE, $00B3040598002CC0, $00B30C0598402CC2, $00B3140598802CC4, $00B31C0598C02CC6,
    $00B3240599002CC8, $00B32C0599402CCA, $00B3340599802CCC, $00B33C0599C02CCE, $00B344059A002CD0, $00B34C059A402CD2,
    $00B354059A802CD4, $00B35C059AC02CD6, $00B364059B002CD8, $00B36C059B402CDA, $00B374059B802CDC, $00B37C059BC02CDE,
    $00B384059C002CE0, $00B38C059C402CE2, $00B3B0059D602CEB, $00B3B8059DA02CED, $00B3CC059E402CF2, $02990414C800A640,
    $02990C14C840A642, $02991414C880A644, $02991C14C8C0A646, $02992414C900A648, $02992C14C940A64A, $02993414C980A64C,
    $02993C14C9C0A64E, $02994414CA00A650, $02994C14CA40A652, $02995414CA80A654, $02995C14CAC0A656, $02996414CB00A658,
    $02996C14CB40A65A, $02997414CB80A65C, $02997C14CBC0A65E, $02998414CC00A660, $02998C14CC40A662, $02999414CC80A664,
    $02999C14CCC0A666, $0299A414CD00A668, $0299AC14CD40A66A, $0299B414CD80A66C, $029A0414D000A680, $029A0C14D040A682,
    $029A1414D080A684, $029A1C14D0C0A686, $029A2414D100A688, $029A2C14D140A68A, $029A3414D180A68C, $029A3C14D1C0A68E,
    $029A4414D200A690, $029A4C14D240A692, $029A5414D280A694, $029A5C14D2C0A696, $029A6414D300A698, $029A6C14D340A69A,
    $029C8C14E440A722, $029C9414E480A724, $029C9C14E4C0A726, $029CA414E500A728, $029CAC14E540A72A, $029CB414E580A72C,
    $029CBC14E5C0A72E, $029CCC14E640A732, $029CD414E680A734, $029CDC14E6C0A736, $029CE414E700A738, $029CEC14E740A73A,
    $029CF414E780A73C, $029CFC14E7C0A73E, $029D0414E800A740, $029D0C14E840A742, $029D1414E880A744, $029D1C14E8C0A746,
    $029D2414E900A748, $029D2C14E940A74A, $029D3414E980A74C, $029D3C14E9C0A74E, $029D4414EA00A750, $029D4C14EA40A752,
    $029D5414EA80A754, $029D5C14EAC0A756, $029D6414EB00A758, $029D6C14EB40A75A, $029D7414EB80A75C, $029D7C14EBC0A75E,
    $029D8414EC00A760, $029D8C14EC40A762, $029D9414EC80A764, $029D9C14ECC0A766, $029DA414ED00A768, $029DAC14ED40A76A,
    $029DB414ED80A76C, $029DBC14EDC0A76E, $029DE814EF20A779, $029DF014EF60A77B, $0075E414EFA0A77D, $029DFC14EFC0A77E,
    $029E0414F000A780, $029E0C14F040A782, $029E1414F080A784, $029E1C14F0C0A786, $029E3014F160A78B, $00099414F1A0A78D,
    $029E4414F200A790, $029E4C14F240A792, $029E5C14F2C0A796, $029E6414F300A798, $029E6C14F340A79A, $029E7414F380A79C,
    $029E7C14F3C0A79E, $029E8414F400A7A0, $029E8C14F440A7A2, $029E9414F480A7A4, $029E9C14F4C0A7A6, $029EA414F500A7A8,
    $00099814F540A7AA, $00097014F560A7AB, $00098414F580A7AC, $0009B014F5A0A7AD, $0009A814F5C0A7AE, $000A7814F600A7B0,
    $000A1C14F620A7B1, $000A7414F640A7B2, $02AD4C14F660A7B3, $029ED414F680A7B4, $029EDC14F6C0A7B6, $029EE414F700A7B8,
    $029EEC14F740A7BA, $029EF414F780A7BC, $029EFC14F7C0A7BE, $029F0414F800A7C0, $029F0C14F840A7C2, $029E5014F880A7C4,
    $000A0814F8A0A7C5, $00763814F8C0A7C6, $029F2014F8E0A7C7, $029F2814F920A7C9, $00099014F960A7CB, $029F3414F980A7CC,
    $029F3C14F9C0A7CE, $029F4414FA00A7D0, $029F4C14FA40A7D2, $029F5414FA80A7D4, $029F5C14FAC0A7D6, $029F6414FB00A7D8,
    $029F6C14FB40A7DA, $00066C14FB80A7DC, $029FD814FEA0A7F5, $03FD041FE740FF21, $0410A02084E10400, $041360209A6104B0,
    $04165C20AF410570, $04168C20B141057C, $0416CC20B241058C, $0416EC20B2A10594, $0433002196410C80, $0435C021ACA10D50,
    $0463002317E118A0, $05B9802DCBE16E40, $05BAEC2DD7016EA0, $07A4883D2421E900
  );

function JSSimpleUpper(CP: Cardinal): Cardinal;
var
  L, R, M: Integer;
  V: QWord;
  S, E, T: Cardinal;
begin
  if CP < 128 then
  begin
    if (CP >= Ord('a')) and (CP <= Ord('z')) then
      Exit(CP - 32);
    Exit(CP);
  end;
  L := 0;
  R := High(JSSimpleUpperRanges);
  while L <= R do
  begin
    M := (L + R) div 2;
    V := JSSimpleUpperRanges[M];
    S := Cardinal(V and $1FFFFF);
    E := Cardinal((V shr 21) and $1FFFFF);
    if CP < S then
      R := M - 1
    else if CP > E then
      L := M + 1
    else
    begin
      T := Cardinal((V shr 42) and $1FFFFF);
      Exit(T + (CP - S));
    end;
  end;
  Result := CP;
end;

function JSSimpleLower(CP: Cardinal): Cardinal;
var
  L, R, M: Integer;
  V: QWord;
  S, E, T: Cardinal;
begin
  if CP < 128 then
  begin
    if (CP >= Ord('A')) and (CP <= Ord('Z')) then
      Exit(CP + 32);
    Exit(CP);
  end;
  L := 0;
  R := High(JSSimpleLowerRanges);
  while L <= R do
  begin
    M := (L + R) div 2;
    V := JSSimpleLowerRanges[M];
    S := Cardinal(V and $1FFFFF);
    E := Cardinal((V shr 21) and $1FFFFF);
    if CP < S then
      R := M - 1
    else if CP > E then
      L := M + 1
    else
    begin
      T := Cardinal((V shr 42) and $1FFFFF);
      Exit(T + (CP - S));
    end;
  end;
  Result := CP;
end;

// Unicode SpecialCasing для toUpperCase (unconditional mappings) с поддержкой
// supplementary plane через code-point итерацию.
// EN: Unicode SpecialCasing for toUpperCase (unconditional mappings) with
// supplementary-plane support via code-point iteration.
function StrUpper(const S: UnicodeString): UnicodeString;
var
  I, Adv: Integer;
  C: WideChar;
  U: UnicodeString;
  CP: Cardinal;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    CP := CodePointAt(S, I, Adv);
    if CP > $FFFF then
    begin
      AppendCodePoint(Result, JSSimpleUpper(CP));
      Inc(I, Adv);
      Continue;
    end;
    C := S[I];
    case C of
      #$00DF: Result := Result + WideChar(#$0053) + WideChar(#$0053);
      #$0130: Result := Result + WideChar(#$0130);
      #$0149: Result := Result + WideChar(#$02BC) + WideChar(#$004E);
      #$01F0: Result := Result + WideChar(#$004A) + WideChar(#$030C);
      #$0390: Result := Result + WideChar(#$0399) + WideChar(#$0308) + WideChar(#$0301);
      #$03B0: Result := Result + WideChar(#$03A5) + WideChar(#$0308) + WideChar(#$0301);
      #$0587: Result := Result + WideChar(#$0535) + WideChar(#$0552);
      #$1E96: Result := Result + WideChar(#$0048) + WideChar(#$0331);
      #$1E97: Result := Result + WideChar(#$0054) + WideChar(#$0308);
      #$1E98: Result := Result + WideChar(#$0057) + WideChar(#$030A);
      #$1E99: Result := Result + WideChar(#$0059) + WideChar(#$030A);
      #$1E9A: Result := Result + WideChar(#$0041) + WideChar(#$02BE);
      #$1F50: Result := Result + WideChar(#$03A5) + WideChar(#$0313);
      #$1F52: Result := Result + WideChar(#$03A5) + WideChar(#$0313) + WideChar(#$0300);
      #$1F54: Result := Result + WideChar(#$03A5) + WideChar(#$0313) + WideChar(#$0301);
      #$1F56: Result := Result + WideChar(#$03A5) + WideChar(#$0313) + WideChar(#$0342);
      #$1F80: Result := Result + WideChar(#$1F08) + WideChar(#$0399);
      #$1F81: Result := Result + WideChar(#$1F09) + WideChar(#$0399);
      #$1F82: Result := Result + WideChar(#$1F0A) + WideChar(#$0399);
      #$1F83: Result := Result + WideChar(#$1F0B) + WideChar(#$0399);
      #$1F84: Result := Result + WideChar(#$1F0C) + WideChar(#$0399);
      #$1F85: Result := Result + WideChar(#$1F0D) + WideChar(#$0399);
      #$1F86: Result := Result + WideChar(#$1F0E) + WideChar(#$0399);
      #$1F87: Result := Result + WideChar(#$1F0F) + WideChar(#$0399);
      #$1F88: Result := Result + WideChar(#$1F08) + WideChar(#$0399);
      #$1F89: Result := Result + WideChar(#$1F09) + WideChar(#$0399);
      #$1F8A: Result := Result + WideChar(#$1F0A) + WideChar(#$0399);
      #$1F8B: Result := Result + WideChar(#$1F0B) + WideChar(#$0399);
      #$1F8C: Result := Result + WideChar(#$1F0C) + WideChar(#$0399);
      #$1F8D: Result := Result + WideChar(#$1F0D) + WideChar(#$0399);
      #$1F8E: Result := Result + WideChar(#$1F0E) + WideChar(#$0399);
      #$1F8F: Result := Result + WideChar(#$1F0F) + WideChar(#$0399);
      #$1F90: Result := Result + WideChar(#$1F28) + WideChar(#$0399);
      #$1F91: Result := Result + WideChar(#$1F29) + WideChar(#$0399);
      #$1F92: Result := Result + WideChar(#$1F2A) + WideChar(#$0399);
      #$1F93: Result := Result + WideChar(#$1F2B) + WideChar(#$0399);
      #$1F94: Result := Result + WideChar(#$1F2C) + WideChar(#$0399);
      #$1F95: Result := Result + WideChar(#$1F2D) + WideChar(#$0399);
      #$1F96: Result := Result + WideChar(#$1F2E) + WideChar(#$0399);
      #$1F97: Result := Result + WideChar(#$1F2F) + WideChar(#$0399);
      #$1F98: Result := Result + WideChar(#$1F28) + WideChar(#$0399);
      #$1F99: Result := Result + WideChar(#$1F29) + WideChar(#$0399);
      #$1F9A: Result := Result + WideChar(#$1F2A) + WideChar(#$0399);
      #$1F9B: Result := Result + WideChar(#$1F2B) + WideChar(#$0399);
      #$1F9C: Result := Result + WideChar(#$1F2C) + WideChar(#$0399);
      #$1F9D: Result := Result + WideChar(#$1F2D) + WideChar(#$0399);
      #$1F9E: Result := Result + WideChar(#$1F2E) + WideChar(#$0399);
      #$1F9F: Result := Result + WideChar(#$1F2F) + WideChar(#$0399);
      #$1FA0: Result := Result + WideChar(#$1F68) + WideChar(#$0399);
      #$1FA1: Result := Result + WideChar(#$1F69) + WideChar(#$0399);
      #$1FA2: Result := Result + WideChar(#$1F6A) + WideChar(#$0399);
      #$1FA3: Result := Result + WideChar(#$1F6B) + WideChar(#$0399);
      #$1FA4: Result := Result + WideChar(#$1F6C) + WideChar(#$0399);
      #$1FA5: Result := Result + WideChar(#$1F6D) + WideChar(#$0399);
      #$1FA6: Result := Result + WideChar(#$1F6E) + WideChar(#$0399);
      #$1FA7: Result := Result + WideChar(#$1F6F) + WideChar(#$0399);
      #$1FA8: Result := Result + WideChar(#$1F68) + WideChar(#$0399);
      #$1FA9: Result := Result + WideChar(#$1F69) + WideChar(#$0399);
      #$1FAA: Result := Result + WideChar(#$1F6A) + WideChar(#$0399);
      #$1FAB: Result := Result + WideChar(#$1F6B) + WideChar(#$0399);
      #$1FAC: Result := Result + WideChar(#$1F6C) + WideChar(#$0399);
      #$1FAD: Result := Result + WideChar(#$1F6D) + WideChar(#$0399);
      #$1FAE: Result := Result + WideChar(#$1F6E) + WideChar(#$0399);
      #$1FAF: Result := Result + WideChar(#$1F6F) + WideChar(#$0399);
      #$1FB2: Result := Result + WideChar(#$1FBA) + WideChar(#$0399);
      #$1FB3: Result := Result + WideChar(#$0391) + WideChar(#$0399);
      #$1FB4: Result := Result + WideChar(#$0386) + WideChar(#$0399);
      #$1FB6: Result := Result + WideChar(#$0391) + WideChar(#$0342);
      #$1FB7: Result := Result + WideChar(#$0391) + WideChar(#$0342) + WideChar(#$0399);
      #$1FBC: Result := Result + WideChar(#$0391) + WideChar(#$0399);
      #$1FC2: Result := Result + WideChar(#$1FCA) + WideChar(#$0399);
      #$1FC3: Result := Result + WideChar(#$0397) + WideChar(#$0399);
      #$1FC4: Result := Result + WideChar(#$0389) + WideChar(#$0399);
      #$1FC6: Result := Result + WideChar(#$0397) + WideChar(#$0342);
      #$1FC7: Result := Result + WideChar(#$0397) + WideChar(#$0342) + WideChar(#$0399);
      #$1FCC: Result := Result + WideChar(#$0397) + WideChar(#$0399);
      #$1FD2: Result := Result + WideChar(#$0399) + WideChar(#$0308) + WideChar(#$0300);
      #$1FD3: Result := Result + WideChar(#$0399) + WideChar(#$0308) + WideChar(#$0301);
      #$1FD6: Result := Result + WideChar(#$0399) + WideChar(#$0342);
      #$1FD7: Result := Result + WideChar(#$0399) + WideChar(#$0308) + WideChar(#$0342);
      #$1FE2: Result := Result + WideChar(#$03A5) + WideChar(#$0308) + WideChar(#$0300);
      #$1FE3: Result := Result + WideChar(#$03A5) + WideChar(#$0308) + WideChar(#$0301);
      #$1FE4: Result := Result + WideChar(#$03A1) + WideChar(#$0313);
      #$1FE6: Result := Result + WideChar(#$03A5) + WideChar(#$0342);
      #$1FE7: Result := Result + WideChar(#$03A5) + WideChar(#$0308) + WideChar(#$0342);
      #$1FF2: Result := Result + WideChar(#$1FFA) + WideChar(#$0399);
      #$1FF3: Result := Result + WideChar(#$03A9) + WideChar(#$0399);
      #$1FF4: Result := Result + WideChar(#$038F) + WideChar(#$0399);
      #$1FF6: Result := Result + WideChar(#$03A9) + WideChar(#$0342);
      #$1FF7: Result := Result + WideChar(#$03A9) + WideChar(#$0342) + WideChar(#$0399);
      #$1FFC: Result := Result + WideChar(#$03A9) + WideChar(#$0399);
      #$FB00: Result := Result + WideChar(#$0046) + WideChar(#$0046);
      #$FB01: Result := Result + WideChar(#$0046) + WideChar(#$0049);
      #$FB02: Result := Result + WideChar(#$0046) + WideChar(#$004C);
      #$FB03: Result := Result + WideChar(#$0046) + WideChar(#$0046) + WideChar(#$0049);
      #$FB04: Result := Result + WideChar(#$0046) + WideChar(#$0046) + WideChar(#$004C);
      #$FB05: Result := Result + WideChar(#$0053) + WideChar(#$0054);
      #$FB06: Result := Result + WideChar(#$0053) + WideChar(#$0054);
      #$FB13: Result := Result + WideChar(#$0544) + WideChar(#$0546);
      #$FB14: Result := Result + WideChar(#$0544) + WideChar(#$0535);
      #$FB15: Result := Result + WideChar(#$0544) + WideChar(#$053B);
      #$FB16: Result := Result + WideChar(#$054E) + WideChar(#$0546);
      #$FB17: Result := Result + WideChar(#$0544) + WideChar(#$053D);
    else
      AppendCodePoint(Result, JSSimpleUpper(Ord(C)));
    end;
    Inc(I);
  end;
end;

// Свойства Cased/Case_Ignorable из UCD 15.1 (jsunicode), нужные для
// Final_Sigma и обхода игнорируемых code points.
// EN: Cased/Case_Ignorable from UCD 15.1 (jsunicode), needed for Final_Sigma
// and skipping ignorable code points.
function IsCasedCodePoint(ACode: Cardinal): Boolean;
var
  SetId: Integer;
begin
  if JSUnicodeResolveProperty('', 'Cased', SetId) then
    Result := JSUnicodeSetHas(SetId, ACode)
  else
    Result := False;
end;

function IsIgnorableCodePoint(ACode: Cardinal): Boolean;
var
  SetId: Integer;
begin
  if JSUnicodeResolveProperty('', 'Case_Ignorable', SetId) then
    Result := JSUnicodeSetHas(SetId, ACode)
  else
    Result := False;
end;

function CodePointAt(const S: UnicodeString; APos: Integer;
  out ALen: Integer): Cardinal;
begin
  Result := Ord(S[APos]);
  ALen := 1;
  if (Result >= $D800) and (Result <= $DBFF) and (APos < Length(S)) and
    (Ord(S[APos + 1]) >= $DC00) and (Ord(S[APos + 1]) <= $DFFF) then
  begin
    Result := $10000 + ((Result - $D800) shl 10) +
      (Ord(S[APos + 1]) - $DC00);
    ALen := 2;
  end;
end;

// Simple lower + final sigma Σ→ς перед не-cased концом слова.
// EN: Simple lowercasing + final sigma Σ->ς before non-cased word end.
function StrLower(const S: UnicodeString): UnicodeString;
var
  I, P, Adv: Integer;
  C: WideChar;
  L: UnicodeString;
  CP: Cardinal;
  PrevCased, NextCased: Boolean;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    CP := CodePointAt(S, I, Adv);
    if CP > $FFFF then
    begin
      AppendCodePoint(Result, JSSimpleLower(CP));
      Inc(I, Adv);
      Continue;
    end;
    C := S[I];
    if C = #$0130 then
    begin
      Result := Result + 'i' + WideChar(#$0307);
      Inc(I);
      Continue;
    end;
    if C = #$03A3 then
    begin
      PrevCased := False;
      P := I - 1;
      while P >= 1 do
      begin
        if (Ord(S[P]) >= $DC00) and (Ord(S[P]) <= $DFFF) and (P > 1) and
          (Ord(S[P - 1]) >= $D800) and (Ord(S[P - 1]) <= $DBFF) then
        begin
          CP := $10000 + ((Cardinal(Ord(S[P - 1])) - $D800) shl 10) +
            (Cardinal(Ord(S[P])) - $DC00);
          Adv := 2;
        end
        else
        begin
          CP := Cardinal(Ord(S[P]));
          Adv := 1;
        end;
        if IsIgnorableCodePoint(CP) then
          Dec(P, Adv)
        else
        begin
          PrevCased := IsCasedCodePoint(CP);
          Break;
        end;
      end;
      NextCased := False;
      P := I + 1;
      while P <= Length(S) do
      begin
        CP := CodePointAt(S, P, Adv);
        if IsIgnorableCodePoint(CP) then
          Inc(P, Adv)
        else
        begin
          NextCased := IsCasedCodePoint(CP);
          Break;
        end;
      end;
      if PrevCased and (not NextCased) then
        Result := Result + WideChar(#$03C2)
      else
        Result := Result + WideChar(#$03C3);
    end
    else
      AppendCodePoint(Result, JSSimpleLower(Ord(C)));
    Inc(I);
  end;
end;

// Поиск подстроки по кодовым единицам UTF-16; AStart уже нормализован
// вызывающим методом String.
// EN: Substring search by UTF-16 code units; AStart is already normalized
// EN: by the calling String method.
function StrIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
var
  I, J: Integer;
begin
  if ASub = '' then
    Exit(AStart);
  if AStart < 0 then
    AStart := 0;
  for I := AStart to Length(S) - Length(ASub) do
  begin
    J := 1;
    while (J <= Length(ASub)) and (S[I + J] = ASub[J]) do
      Inc(J);
    if J > Length(ASub) then
      Exit(I);
  end;
  Result := -1;
end;

// Обратный поиск; стартовая позиция по ES5 сначала зажимается в [0, len].
// EN: Backward search; ES5 start position is clamped to [0, len] first.
function StrLastIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
var
  I, J: Integer;
begin
  if AStart < 0 then
    AStart := 0;
  if AStart > Length(S) then
    AStart := Length(S);
  if ASub = '' then
    Exit(AStart);
  if AStart > Length(S) - Length(ASub) then
    AStart := Length(S) - Length(ASub);
  if AStart < 0 then
    Exit(-1);
  for I := AStart downto 0 do
  begin
    J := 1;
    while (J <= Length(ASub)) and (S[I + J] = ASub[J]) do
      Inc(J);
    if J > Length(ASub) then
      Exit(I);
  end;
  Result := -1;
end;

const
  RadixDigits: AnsiString = '0123456789abcdefghijklmnopqrstuvwxyz';

// Перевод десятичной строки целого в заданную систему счисления длинным
// делением; работает и для double > Int64.
// EN: Convert decimal integer string to given radix by long division;
// EN: works for double > Int64 too.
function DecimalToRadix(const ADecimal: AnsiString; ARadix: Integer): UnicodeString;
var
  Cur, Next: AnsiString;
  I, Carry, Value, Digit: Integer;
begin
  Result := '';
  Cur := ADecimal;
  if Cur = '' then
    Cur := '0';
  while Cur <> '0' do
  begin
    Carry := 0;
    Next := '';
    for I := 1 to Length(Cur) do
    begin
      Value := Carry * 10 + (Ord(Cur[I]) - Ord('0'));
      Carry := Value mod ARadix;
      Value := Value div ARadix;
      if (Next <> '') or (Value <> 0) then
        Next := Next + Chr(Ord('0') + Value);
    end;
    if Next = '' then
      Next := '0';
    Result := UnicodeString(RadixDigits[Carry + 1]) + Result;
    Cur := Next;
  end;
  if Result = '' then
    Result := '0';
end;

// Number.prototype.toString(radix): целая часть переводится точно, дробная —
// multiply-by-radix. Для степеней двойки запись точная (до 1100 разрядов,
// включая subnormal), для остальных radix — ограниченное приближение.
// EN: Number.prototype.toString(radix): integer part is converted exactly, fraction
// EN: by multiply-by-radix. For powers of two representation is exact (up to 1100
// EN: digits, including subnormal), for other radixes it is a bounded approximation.
function NumberToRadix(const N: Double; ARadix: Integer): UnicodeString;
var
  A, IntPart, F: Double;
  DecInt: AnsiString;
  Neg: Boolean;
  D, Count, MaxDigits: Integer;
  S: UnicodeString;
  FS: TFormatSettings;
begin
  if ARadix = 10 then
    Exit(JSNumberToString(N));
  if (ARadix < 2) or (ARadix > 36) then
    raise EJSThrow.Create('RangeError: invalid radix', nil, 0, 0);
  if IsNaN(N) or IsInfinite(N) then
    Exit(JSNumberToString(N));
  Neg := N < 0;
  A := Abs(N);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  IntPart := Int(A);
  DecInt := FloatToStrF(IntPart, ffFixed, 0, 0, FS);
  S := DecimalToRadix(DecInt, ARadix);
  F := A - IntPart;
  if F > 0 then
  begin
    S := S + '.';
    if (ARadix = 2) or (ARadix = 4) or (ARadix = 8) or (ARadix = 16) or
      (ARadix = 32) then
      MaxDigits := 1100
    else
      MaxDigits := 32;
    Count := 0;
    while (F > 0) and (Count < MaxDigits) do
    begin
      F := F * ARadix;
      D := Trunc(F);
      if D >= ARadix then
        D := ARadix - 1;
      S := S + UnicodeString(RadixDigits[D + 1]);
      F := F - D;
      Inc(Count);
    end;
  end;
  if Neg then
    S := '-' + S;
  Result := S;
end;

// ES2015 ToUint32 для Math.clz32/imul: модульная редукция без range-check
// исключений FPC на огромных/отрицательных значениях.
// EN: ES2015 ToUint32 for Math.clz32/imul: modular reduction without FPC
// EN: range-check exceptions for huge/negative values.
function JSMathToUint32(N: Double): Cardinal;
var
  M: Double;
begin
  if IsNaN(N) or IsInfinite(N) or (N = 0) then
    Exit(0);
  M := Int(N);
  M := M - Floor(M / 4294967296.0) * 4294967296.0;
  if M < 0 then
    M := M + 4294967296.0;
  Result := Cardinal(Trunc(M));
end;

// ToInt32 от Double по ES5: NaN/±Infinity/±0 -> 0, иначе модульная редукция
// по 2^32 и знаковое представление Int32 в Int64.
// EN: ES5 ToInt32 from Double: NaN/±Infinity/±0 -> 0, otherwise modular
// reduction modulo 2^32 and signed Int32 in Int64.
function JSStdToInt32(N: Double): Int64;
var
  U: Cardinal;
begin
  U := JSMathToUint32(N);
  if (U shr 31) <> 0 then
    Result := Int64(U) - Int64(4294967296)
  else
    Result := Int64(U);
end;

function ToIntValue(AValue: TJSValue): Int64;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if IsNaN(N) then
    Exit(0);
  if N >= 9223372036854775807.0 then
    Exit(High(Int64));
  if N <= -9223372036854775808.0 then
    Exit(Low(Int64));
  Result := Trunc(N);
end;

// ToInteger с насыщением в заданном диапазоне: защищает Integer-переменные
// от переполнения при Infinity/огромных числах.
// EN: ToInteger with saturation in given range: protects Integer variables
// EN: from overflow on Infinity/huge numbers.
function ToIntInRange(AValue: TJSValue; ALow, AHigh: Int64): Integer;
var
  N: Double;
  I: Int64;
begin
  N := AValue.ToNumber;
  if IsNaN(N) then
    Exit(0);
  if N <= ALow then
    Exit(Integer(ALow));
  if N >= AHigh then
    Exit(Integer(AHigh));
  I := Trunc(N);
  if I < ALow then
    I := ALow
  else if I > AHigh then
    I := AHigh;
  Result := Integer(I);
end;

function IsNegativeZero(const N: Double): Boolean;
var
  Bits: QWord;
begin
  Move(N, Bits, SizeOf(Bits));
  Result := Bits = (QWord(1) shl 63);
end;

function NegativeZero: Double;
var
  Bits: QWord;
begin
  Bits := QWord(1) shl 63;
  Move(Bits, Result, SizeOf(Result));
end;

function StrictEq(A, B: TJSValue): Boolean;
begin
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    jvkUndefined, jvkNull: Result := True;
    jvkBoolean: Result := A.BoolValue = B.BoolValue;
    jvkNumber:
      begin
        if IsNaN(A.NumberValue) or IsNaN(B.NumberValue) then
          Exit(False);
        Result := A.NumberValue = B.NumberValue;
      end;
    jvkBigInt: Result := A.StringValue = B.StringValue;
    jvkString: Result := A.StringValue = B.StringValue;
    jvkSymbol: Result := A.StringValue = B.StringValue;
    jvkObject: Result := A = B;
  else
    Result := False;
  end;
end;

constructor TJSStdlib.Create(AHeap: TJSHeap; AGlobalEnv: TJSEnv;
  AGlobal: TJSObject; AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobalEnv := AGlobalEnv;
  FGlobal := AGlobal;
  FVM := AVM;
  FSeed := Cardinal(PtrUInt(Self)) xor Cardinal(GetTickCount64);
  FSymbolCtor := nil;
end;

destructor TJSStdlib.Destroy;
begin
  inherited Destroy;
end;

procedure TJSStdlib.DefineNative(AObject: TJSObject; const AName: AnsiString;
  ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    AUserData);
  AObject.DefineDataProperty(UnicodeString(AName), Fn, True, False, True);
end;

procedure TJSStdlib.DefineGlobal(const AName: AnsiString; AValue: TJSValue);
begin
  FGlobal.DefineDataProperty(UnicodeString(AName), AValue, True, False, True);
end;

function TJSStdlib.NewConstructor(const AName: AnsiString;
  ACallback: TJSFunctionCallback; APrototype: TJSObject;
  ALength: Integer): TJSFunction;
begin
  Result := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    nil);
  Result.IsConstructor := True;
  Result.DefineDataProperty('prototype', APrototype, False, False, False);
  APrototype.DefineDataProperty('constructor', Result, True, False, True);
end;

// OrdinaryCreateFromConstructor: новый объект использует prototype из
// newTarget, а при не-объектном значении — встроенный прототип. Конструкторы
// WeakRef/FinalizationRegistry выставляют DeferPrototypeLookup, чтобы не
// читать prototype до проверки аргументов.
// EN: OrdinaryCreateFromConstructor: the new object uses newTarget.prototype,
// EN: falling back to the intrinsic prototype for non-object values.
// EN: WeakRef/FinalizationRegistry constructors set DeferPrototypeLookup so
// EN: the prototype is not read before argument validation.
function TJSStdlib.LifetimePrototype(ADefault: TJSObject): TJSObject;
var
  NT: TJSValue;
begin
  Result := ADefault;
  NT := FHeap.NativeNewTarget;
  if NT <> nil then
    Result := FHeap.GetPrototypeFromConstructor(NT, ADefault);
end;

function TJSStdlib.WeakRefConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Target: TJSValue;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: constructor requires new', nil, 0, 0);
  Target := ArgAt(AArgs, 0, FHeap.Undefined);
  if not FHeap.CanBeHeldWeakly(Target) then
    raise EJSThrow.Create('TypeError: WeakRef target cannot be held weakly',
      nil, 0, 0);
  Result := FHeap.NewWeakRef(LifetimePrototype(FHeap.WeakRefPrototype),
    Target);
end;

function TJSStdlib.WeakRefDeref(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSWeakRefObject) then
    raise EJSThrow.Create('TypeError: WeakRef.deref on incompatible receiver',
      nil, 0, 0);
  Result := TJSWeakRefObject(AThis).Deref;
  if Result = nil then
    Result := FHeap.Undefined;
end;

function TJSStdlib.FinalizationRegistryConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Cleanup: TJSValue;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: constructor requires new', nil, 0, 0);
  Cleanup := ArgAt(AArgs, 0, FHeap.Undefined);
  if not (Cleanup is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: FinalizationRegistry cleanup callback is not callable',
      nil, 0, 0);
  Result := FHeap.NewFinalizationRegistry(
    LifetimePrototype(FHeap.FinalizationRegistryPrototype), Cleanup);
end;

function TJSStdlib.FinalizationRegistryCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Registry: TJSFinalizationRegistryObject;
  Target, HeldValue, Token: TJSValue;
begin
  if not (AThis is TJSFinalizationRegistryObject) then
    raise EJSThrow.Create(
      'TypeError: FinalizationRegistry method on incompatible receiver',
      nil, 0, 0);
  Registry := TJSFinalizationRegistryObject(AThis);
  if PtrInt(AUserData) = 0 then
  begin
    Target := ArgAt(AArgs, 0, FHeap.Undefined);
    if not FHeap.CanBeHeldWeakly(Target) then
      raise EJSThrow.Create(
        'TypeError: FinalizationRegistry target cannot be held weakly',
        nil, 0, 0);
    HeldValue := ArgAt(AArgs, 1, FHeap.Undefined);
    if JSSameValue(Target, HeldValue) then
      raise EJSThrow.Create(
        'TypeError: target and heldValue must not be the same value',
        nil, 0, 0);
    Token := ArgAt(AArgs, 2, FHeap.Undefined);
    if Token.IsUndefined then
      Token := nil
    else if not FHeap.CanBeHeldWeakly(Token) then
      raise EJSThrow.Create(
        'TypeError: unregister token cannot be held weakly', nil, 0, 0);
    Registry.Register(Target, HeldValue, Token);
    Result := FHeap.Undefined;
  end
  else
  begin
    Token := ArgAt(AArgs, 0, FHeap.Undefined);
    if not FHeap.CanBeHeldWeakly(Token) then
      raise EJSThrow.Create(
        'TypeError: unregister token cannot be held weakly', nil, 0, 0);
    Result := FHeap.NewBoolean(Registry.Unregister(Token));
  end;
end;

// Создаёт per-heap интринсики DisposableStack/AsyncDisposableStack:
// прототипы, методы, @@dispose/@@asyncDispose aliases и конструкторы.
// EN: Creates the per-heap DisposableStack/AsyncDisposableStack intrinsics:
// prototypes, methods, @@dispose/@@asyncDispose aliases, and constructors.
procedure TJSStdlib.SetupDisposableStacks;
var
  DSProto, ADSProto: TJSObject;
  DSCtor, ADSCtor, DisposeFn, DisposeAsyncFn: TJSFunction;
begin
  DSProto := FHeap.NewObject(FHeap.ObjectPrototype);
  FDisposableStackPrototype := DSProto;
  FHeap.CurrentRealm.DisposableStackPrototype := DSProto;
  DSProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('DisposableStack'), False, False, True);
  DSProto.DefineAccessorProperty('disposed',
    FHeap.NewNativeFunction('get disposed', 0,
      @DisposableStackDisposedGetter, nil), nil, False, True);
  DefineNative(DSProto, 'use', @DisposableStackUse, 1, nil);
  DefineNative(DSProto, 'adopt', @DisposableStackAdopt, 2, nil);
  DefineNative(DSProto, 'defer', @DisposableStackDefer, 1, nil);
  DisposeFn := FHeap.NewNativeFunction('dispose', 0,
    @DisposableStackDispose, nil);
  DSProto.DefineDataProperty('dispose', DisposeFn, True, False, True);
  DSProto.DefineDataProperty(FHeap.SymbolDispose.StringValue, DisposeFn,
    True, False, True);
  DefineNative(DSProto, 'move', @DisposableStackMove, 0, nil);
  DSCtor := NewConstructor('DisposableStack', @DisposableStackConstructor,
    DSProto, 0);
  DSCtor.DeferPrototypeLookup := True;
  FGlobal.DefineDataProperty('DisposableStack', DSCtor, True, False, True);

  ADSProto := FHeap.NewObject(FHeap.ObjectPrototype);
  FAsyncDisposableStackPrototype := ADSProto;
  FHeap.CurrentRealm.AsyncDisposableStackPrototype := ADSProto;
  ADSProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('AsyncDisposableStack'), False, False, True);
  ADSProto.DefineAccessorProperty('disposed',
    FHeap.NewNativeFunction('get disposed', 0,
      @AsyncDisposableStackDisposedGetter, nil), nil, False, True);
  DefineNative(ADSProto, 'use', @AsyncDisposableStackUse, 1, nil);
  DefineNative(ADSProto, 'adopt', @AsyncDisposableStackAdopt, 2, nil);
  DefineNative(ADSProto, 'defer', @AsyncDisposableStackDefer, 1, nil);
  DisposeAsyncFn := FHeap.NewNativeFunction('disposeAsync', 0,
    @AsyncDisposableStackDisposeAsync, nil);
  ADSProto.DefineDataProperty('disposeAsync', DisposeAsyncFn, True, False,
    True);
  ADSProto.DefineDataProperty(FHeap.SymbolAsyncDispose.StringValue,
    DisposeAsyncFn, True, False, True);
  DefineNative(ADSProto, 'move', @AsyncDisposableStackMove, 0, nil);
  ADSCtor := NewConstructor('AsyncDisposableStack',
    @AsyncDisposableStackConstructor, ADSProto, 0);
  ADSCtor.DeferPrototypeLookup := True;
  FGlobal.DefineDataProperty('AsyncDisposableStack', ADSCtor, True, False,
    True);
end;

// Создаёт per-heap интринсики WeakRef/FinalizationRegistry: прототипы,
// методы, toStringTag и глобальные конструкторы с DeferPrototypeLookup.
// EN: Creates the per-heap WeakRef/FinalizationRegistry intrinsics: prototypes,
// methods, toStringTag, and global constructors with DeferPrototypeLookup.
procedure TJSStdlib.SetupLifetimeObjects;
var
  WRProto, FRProto: TJSObject;
  WRCtor, FRCtor: TJSFunction;
begin
  WRProto := FHeap.NewObject(FHeap.ObjectPrototype);
  FHeap.WeakRefPrototype := WRProto;
  DefineNative(WRProto, 'deref', @WeakRefDeref, 0, nil);
  WRProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('WeakRef'), False, False, True);
  WRCtor := NewConstructor('WeakRef', @WeakRefConstructor, WRProto, 1);
  WRCtor.DeferPrototypeLookup := True;
  FGlobal.DefineDataProperty('WeakRef', WRCtor, True, False, True);

  FRProto := FHeap.NewObject(FHeap.ObjectPrototype);
  FHeap.FinalizationRegistryPrototype := FRProto;
  DefineNative(FRProto, 'register', @FinalizationRegistryCallback, 2,
    Pointer(PtrInt(0)));
  DefineNative(FRProto, 'unregister', @FinalizationRegistryCallback, 1,
    Pointer(PtrInt(1)));
  FRProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('FinalizationRegistry'), False, False, True);
  FRCtor := NewConstructor('FinalizationRegistry',
    @FinalizationRegistryConstructor, FRProto, 1);
  FRCtor.DeferPrototypeLookup := True;
  FGlobal.DefineDataProperty('FinalizationRegistry', FRCtor, True, False, True);
end;

procedure TJSStdlib.AddArrayResult(AArray: TJSArray; AIndex: Int64;
  AValue: TJSValue);
begin
  // Внутренняя сборка результата не должна попадать под setter-ы
  // Array.prototype для числовых имён.
  // EN: Internal result construction must not hit Array.prototype setters
  // EN: for numeric property names.
  AArray.DefineDataProperty(IntToStr(AIndex), AValue, True, True, True);
  if AIndex >= AArray.LengthValue then
    AArray.SetLengthValue(FHeap.NewNumber(AIndex + 1));
end;

// Достраивает стандартную библиотеку поверх jsbuiltins: прототипы String/
// Number/Boolean, Math, Function.call/apply/bind, Object statics, Array extras,
// глобальные функции и URI/eval helpers.
// EN: Extends standard library on top of jsbuiltins: String/Number/Boolean
// EN: prototypes, Math, Function methods, Object statics/defineProperty,
// EN: global functions and URI/eval helpers.
procedure TJSStdlib.MarkRoots(AHeap: TJSHeap);
begin
  AHeap.MarkValue(FIteratorPrototype);
  AHeap.MarkValue(FIteratorHelperPrototype);
  AHeap.MarkValue(FWrapForValidIteratorPrototype);
  AHeap.MarkValue(FIteratorCtor);
  AHeap.MarkValue(FAsyncIteratorPrototype);
  AHeap.MarkValue(FAsyncIteratorHelperPrototype);
  AHeap.MarkValue(FAsyncIteratorCtor);
  AHeap.MarkValue(FSymbolCtor);
  AHeap.MarkValue(FDisposableStackPrototype);
  AHeap.MarkValue(FAsyncDisposableStackPrototype);
end;

procedure TJSStdlib.Setup;
var
  ObjProto, FnProto, ArrProto: TJSObject;
  StrProto, NumProto, BoolProto, SymProto, BigIntProto: TJSObject;
  StrCtor, NumCtor, BoolCtor, BigIntCtor, FnCtor, EvalFn, SymCtor,
    Getter, Setter, ValuesFn, ParseFn: TJSFunction;
  ArrCtor, ErrCtor, AggCtor, SuppCtor: TJSFunction;
  MathObj, ObjCtor, ReflectObj, ErrProto, AggProto, SuppProto,
  Unscopables: TJSObject;
  I: Integer;
  UnscopableNames: array[0..15] of AnsiString;
  Names: array[0..8] of AnsiString;
  Values: array[0..8] of Double;
  MethodNames: array[0..19] of AnsiString;
  MethodLengths: array[0..19] of Integer;
  MathNames: array[0..17] of AnsiString;
  MathLengths: array[0..17] of Integer;
  ArrayNames: array[0..16] of AnsiString;
  ArrayLengths: array[0..16] of Integer;
begin
  ObjProto := FHeap.ObjectPrototype;
  FnProto := FHeap.FunctionPrototype;
  ArrProto := FHeap.ArrayPrototype;

  // ES2025 Iterator: общий %IteratorPrototype% и helper-методы.
  // EN: ES2025 Iterator: shared %IteratorPrototype% and helper methods.
  FIteratorPrototype := FHeap.NewObject(ObjProto);
  FHeap.IteratorPrototype := FIteratorPrototype;
  FHeap.CurrentRealm.IteratorPrototype := FIteratorPrototype;
  Getter := FHeap.NewNativeFunction('get [Symbol.toStringTag]', 0,
    @IteratorPrototypeTagGetter, nil);
  Setter := FHeap.NewNativeFunction('set [Symbol.toStringTag]', 1,
    @IteratorPrototypeTagSetter, nil);
  FIteratorPrototype.DefineAccessorProperty(
    FHeap.SymbolToStringTag.StringValue, Getter, Setter, False, True);
  FIteratorPrototype.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0, @IteratorSelf, nil),
    True, False, True);
  FIteratorPrototype.DefineDataProperty(FHeap.SymbolDispose.StringValue,
    FHeap.NewNativeFunction('[Symbol.dispose]', 0, @IteratorDispose, nil),
    True, False, True);
  DefineNative(FIteratorPrototype, 'map', @IteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ihMap))));
  DefineNative(FIteratorPrototype, 'filter', @IteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ihFilter))));
  DefineNative(FIteratorPrototype, 'take', @IteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ihTake))));
  DefineNative(FIteratorPrototype, 'drop', @IteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ihDrop))));
  DefineNative(FIteratorPrototype, 'flatMap', @IteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ihFlatMap))));
  DefineNative(FIteratorPrototype, 'reduce', @IteratorConsumeMethod, 1,
    Pointer(PtrInt(5)));
  DefineNative(FIteratorPrototype, 'toArray', @IteratorConsumeMethod, 0,
    Pointer(PtrInt(0)));
  DefineNative(FIteratorPrototype, 'forEach', @IteratorConsumeMethod, 1,
    Pointer(PtrInt(1)));
  DefineNative(FIteratorPrototype, 'some', @IteratorConsumeMethod, 1,
    Pointer(PtrInt(2)));
  DefineNative(FIteratorPrototype, 'every', @IteratorConsumeMethod, 1,
    Pointer(PtrInt(3)));
  DefineNative(FIteratorPrototype, 'find', @IteratorConsumeMethod, 1,
    Pointer(PtrInt(4)));
  FIteratorHelperPrototype := FHeap.NewObject(FIteratorPrototype);
  FHeap.CurrentRealm.IteratorHelperPrototype := FIteratorHelperPrototype;
  FIteratorHelperPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 0, @IteratorHelperNext, nil),
    True, False, True);
  FIteratorHelperPrototype.DefineDataProperty('return',
    FHeap.NewNativeFunction('return', 0, @IteratorHelperReturn, nil),
    True, False, True);
  FIteratorHelperPrototype.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0,
      @IteratorSelf, nil), True, False, True);
  FWrapForValidIteratorPrototype := FHeap.NewObject(FIteratorPrototype);
  FHeap.CurrentRealm.WrapForValidIteratorPrototype := FWrapForValidIteratorPrototype;
  DefineNative(FWrapForValidIteratorPrototype, 'next',
    @WrapForValidIteratorNext, 0, nil);
  DefineNative(FWrapForValidIteratorPrototype, 'return',
    @WrapForValidIteratorReturn, 0, nil);
  FIteratorCtor := FHeap.NewNativeFunction('Iterator', 0,
    @IteratorConstructor, nil);
  FHeap.CurrentRealm.IteratorCtor := FIteratorCtor;
  FIteratorCtor.IsConstructor := True;
  FIteratorCtor.DeferPrototypeLookup := True;
  FIteratorCtor.DefineDataProperty('prototype', FIteratorPrototype, False,
    False, False);
  Getter := FHeap.NewNativeFunction('get constructor', 0,
    @IteratorPrototypeCtorGetter, nil);
  Setter := FHeap.NewNativeFunction('set constructor', 1,
    @IteratorPrototypeCtorSetter, nil);
  FIteratorPrototype.DefineAccessorProperty('constructor', Getter, Setter,
    False, True);
  DefineNative(FIteratorCtor, 'from', @IteratorFrom, 1, nil);
  FGlobal.DefineDataProperty('Iterator', FIteratorCtor, True, False, True);

  // ES2025 async iterator helpers. %AsyncIteratorPrototype% уже создан VM как
  // родитель async generator-ов; helper-объекты наследуют его.
  // EN: ES2025 async iterator helpers. %AsyncIteratorPrototype% is created by
  // the VM as the async-generator parent; helper objects inherit it.
  FAsyncIteratorPrototype := FVM.GetAsyncIteratorPrototype;
  FHeap.CurrentRealm.AsyncIteratorPrototype := FAsyncIteratorPrototype;
  FAsyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolAsyncIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.asyncIterator]', 0, @AsyncIteratorSelf,
      nil), True, False, True);
  DefineNative(FAsyncIteratorPrototype, 'map', @AsyncIteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ahMap))));
  DefineNative(FAsyncIteratorPrototype, 'filter', @AsyncIteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ahFilter))));
  DefineNative(FAsyncIteratorPrototype, 'take', @AsyncIteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ahTake))));
  DefineNative(FAsyncIteratorPrototype, 'drop', @AsyncIteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ahDrop))));
  DefineNative(FAsyncIteratorPrototype, 'flatMap', @AsyncIteratorHelperMethod, 1,
    Pointer(PtrInt(Ord(ahFlatMap))));
  DefineNative(FAsyncIteratorPrototype, 'reduce', @AsyncIteratorConsumeMethod, 1,
    Pointer(PtrInt(Ord(acReduce))));
  DefineNative(FAsyncIteratorPrototype, 'toArray', @AsyncIteratorConsumeMethod, 0,
    Pointer(PtrInt(Ord(acToArray))));
  DefineNative(FAsyncIteratorPrototype, 'forEach', @AsyncIteratorConsumeMethod, 1,
    Pointer(PtrInt(Ord(acForEach))));
  DefineNative(FAsyncIteratorPrototype, 'some', @AsyncIteratorConsumeMethod, 1,
    Pointer(PtrInt(Ord(acSome))));
  DefineNative(FAsyncIteratorPrototype, 'every', @AsyncIteratorConsumeMethod, 1,
    Pointer(PtrInt(Ord(acEvery))));
  DefineNative(FAsyncIteratorPrototype, 'find', @AsyncIteratorConsumeMethod, 1,
    Pointer(PtrInt(Ord(acFind))));
  FAsyncIteratorHelperPrototype := FHeap.NewObject(FAsyncIteratorPrototype);
  FHeap.CurrentRealm.AsyncIteratorHelperPrototype := FAsyncIteratorHelperPrototype;
  FAsyncIteratorHelperPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 0, @AsyncIteratorHelperNext, nil),
    True, False, True);
  FAsyncIteratorHelperPrototype.DefineDataProperty('return',
    FHeap.NewNativeFunction('return', 1, @AsyncIteratorHelperReturn, nil),
    True, False, True);
  FAsyncIteratorHelperPrototype.DefineDataProperty(
    FHeap.SymbolAsyncIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.asyncIterator]', 0, @AsyncIteratorSelf,
      nil), True, False, True);
  FAsyncIteratorCtor := FHeap.NewNativeFunction('AsyncIterator', 0,
    @AsyncIteratorConstructor, nil);
  FHeap.CurrentRealm.AsyncIteratorCtor := FAsyncIteratorCtor;
  FAsyncIteratorCtor.IsConstructor := True;
  FAsyncIteratorCtor.DeferPrototypeLookup := True;
  FAsyncIteratorCtor.DefineDataProperty('prototype', FAsyncIteratorPrototype,
    False, False, False);
  FAsyncIteratorPrototype.DefineDataProperty('constructor', FAsyncIteratorCtor,
    True, False, True);
  DefineNative(FAsyncIteratorCtor, 'from', @AsyncIteratorFrom, 1, nil);
  FGlobal.DefineDataProperty('AsyncIterator', FAsyncIteratorCtor, True, False,
    True);

  // String.prototype сам является String-объектом с [[StringData]] = "";

  // иначе Object.prototype.toString и удалённый toString дают неверный тег.
  // EN: String.prototype itself is a String object with [[StringData]] = "";
  // EN: otherwise Object.prototype.toString and deleted toString produce wrong tag.
  StrProto := FHeap.NewStringObject('');
  StrProto.Prototype := ObjProto;
  FHeap.StringPrototype := StrProto;
  MethodNames[0] := 'charAt';
  MethodNames[1] := 'charCodeAt';
  MethodNames[2] := 'indexOf';
  MethodNames[3] := 'lastIndexOf';
  MethodNames[4] := 'substring';
  MethodNames[5] := 'substr';
  MethodNames[6] := 'slice';
  MethodNames[7] := 'toUpperCase';
  MethodNames[8] := 'toLowerCase';
  MethodNames[9] := 'trim';
  MethodNames[10] := 'concat';
  MethodNames[11] := 'split';
  MethodNames[12] := 'toString';
  MethodNames[13] := 'valueOf';
  MethodNames[14] := 'localeCompare';
  MethodNames[15] := 'match';
  MethodNames[16] := 'search';
  MethodNames[17] := 'replace';
  MethodNames[18] := 'toLocaleUpperCase';
  MethodNames[19] := 'toLocaleLowerCase';
  MethodLengths[0] := 1;  // charAt
  MethodLengths[1] := 1;  // charCodeAt
  MethodLengths[2] := 1;  // indexOf
  MethodLengths[3] := 1;  // lastIndexOf
  MethodLengths[4] := 2;  // substring
  MethodLengths[5] := 2;  // substr
  MethodLengths[6] := 2;  // slice
  MethodLengths[7] := 0;  // toUpperCase
  MethodLengths[8] := 0;  // toLowerCase
  MethodLengths[9] := 0;  // trim
  MethodLengths[10] := 1; // concat
  MethodLengths[11] := 2; // split
  MethodLengths[12] := 0; // toString
  MethodLengths[13] := 0; // valueOf
  MethodLengths[14] := 1; // localeCompare
  MethodLengths[15] := 1; // match
  MethodLengths[16] := 1; // search
  MethodLengths[17] := 2; // replace
  MethodLengths[18] := 0; // toLocaleUpperCase
  MethodLengths[19] := 0; // toLocaleLowerCase
  for I := 0 to 19 do
    DefineNative(StrProto, MethodNames[I], @StringCallback,
      MethodLengths[I], Pointer(PtrInt(I)));
  DefineNative(StrProto, 'includes', @StringCallback, 1,
    Pointer(PtrInt(Ord(soIncludes))));
  DefineNative(StrProto, 'startsWith', @StringCallback, 1,
    Pointer(PtrInt(Ord(soStartsWith))));
  DefineNative(StrProto, 'endsWith', @StringCallback, 1,
    Pointer(PtrInt(Ord(soEndsWith))));
  DefineNative(StrProto, 'repeat', @StringCallback, 1,
    Pointer(PtrInt(Ord(soRepeat))));
  DefineNative(StrProto, 'codePointAt', @StringCallback, 1,
    Pointer(PtrInt(Ord(soCodePointAt))));
  DefineNative(StrProto, 'padStart', @StringCallback, 1,
    Pointer(PtrInt(Ord(soPadStart))));
  DefineNative(StrProto, 'padEnd', @StringCallback, 1,
    Pointer(PtrInt(Ord(soPadEnd))));
  DefineNative(StrProto, 'trimStart', @StringCallback, 0,
    Pointer(PtrInt(Ord(soTrimStart))));
  DefineNative(StrProto, 'trimEnd', @StringCallback, 0,
    Pointer(PtrInt(Ord(soTrimEnd))));
  // Annex B trimLeft/trimRight — те же function object, что trimStart/trimEnd.
  // EN: Annex B trimLeft/trimRight are the same function objects as
  // trimStart/trimEnd.
  StrProto.DefineDataProperty('trimLeft', StrProto.Get('trimStart'), True,
    False, True);
  StrProto.DefineDataProperty('trimRight', StrProto.Get('trimEnd'), True,
    False, True);
  DefineNative(StrProto, 'anchor', @StringCallback, 1,
    Pointer(PtrInt(Ord(soAnchor))));
  DefineNative(StrProto, 'big', @StringCallback, 0,
    Pointer(PtrInt(Ord(soBig))));
  DefineNative(StrProto, 'blink', @StringCallback, 0,
    Pointer(PtrInt(Ord(soBlink))));
  DefineNative(StrProto, 'bold', @StringCallback, 0,
    Pointer(PtrInt(Ord(soBold))));
  DefineNative(StrProto, 'fixed', @StringCallback, 0,
    Pointer(PtrInt(Ord(soFixed))));
  DefineNative(StrProto, 'fontcolor', @StringCallback, 1,
    Pointer(PtrInt(Ord(soFontColor))));
  DefineNative(StrProto, 'fontsize', @StringCallback, 1,
    Pointer(PtrInt(Ord(soFontSize))));
  DefineNative(StrProto, 'italics', @StringCallback, 0,
    Pointer(PtrInt(Ord(soItalics))));
  DefineNative(StrProto, 'link', @StringCallback, 1,
    Pointer(PtrInt(Ord(soLink))));
  DefineNative(StrProto, 'small', @StringCallback, 0,
    Pointer(PtrInt(Ord(soSmall))));
  DefineNative(StrProto, 'strike', @StringCallback, 0,
    Pointer(PtrInt(Ord(soStrike))));
  DefineNative(StrProto, 'sub', @StringCallback, 0,
    Pointer(PtrInt(Ord(soSub))));
  DefineNative(StrProto, 'sup', @StringCallback, 0,
    Pointer(PtrInt(Ord(soSup))));
  DefineNative(StrProto, 'isWellFormed', @StringCallback, 0,
    Pointer(PtrInt(Ord(soIsWellFormed))));
  DefineNative(StrProto, 'toWellFormed', @StringCallback, 0,
    Pointer(PtrInt(Ord(soToWellFormed))));
  DefineNative(StrProto, 'replaceAll', @StringCallback, 2,
    Pointer(PtrInt(Ord(soReplaceAll))));
  DefineNative(StrProto, 'matchAll', @StringCallback, 1,
    Pointer(PtrInt(Ord(soMatchAll))));
  DefineNative(StrProto, 'normalize', @StringCallback, 0,
    Pointer(PtrInt(Ord(soNormalize))));
  DefineNative(StrProto, 'at', @StringCallback, 1,
    Pointer(PtrInt(Ord(soAt))));
  StrCtor := NewConstructor('String', @StringConstructor, StrProto, 1);
  FHeap.CurrentRealm.StringCtor := StrCtor;
  StrCtor.DefineDataProperty('fromCharCode',
    FHeap.NewNativeFunction('fromCharCode', 1, @StringFromCharCode, nil),
    True, False, True);
  StrCtor.DeferPrototypeLookup := True;
  StrCtor.DefineDataProperty('raw',
    FHeap.NewNativeFunction('raw', 1, @StringFromRaw, nil),
    True, False, True);
  StrCtor.DefineDataProperty('fromCodePoint',
    FHeap.NewNativeFunction('fromCodePoint', 1, @StringFromCodePoint, nil),
    True, False, True);
  DefineGlobal('String', StrCtor);
  SymCtor := FHeap.NewNativeFunction('Symbol', 0, @SymbolFunction, nil);
  FSymbolCtor := SymCtor;
  FHeap.CurrentRealm.SymbolCtor := SymCtor;
  // Symbol имеет [[Construct]], но вызов new/Super с ним запрещён в самом
  // SymbolFunction; проверяем, что конструкция относится к Symbol/его
  // наследнику, а не к внешнему native-конструктору (например Promise,
  // вызывающему executor), чтобы Symbol() внутри executor оставался call.
  // EN: Symbol has [[Construct]], but new/Super is rejected inside
  // EN: SymbolFunction; check that construction targets Symbol/its subclass
  // rather than an outer native constructor (e.g. Promise running its
  // executor), so Symbol() inside the executor remains a call.
  SymCtor.IsConstructor := True;
  SymProto := FHeap.NewObject(ObjProto);
  FHeap.SymbolPrototype := SymProto;
  SymCtor.DefineDataProperty('prototype', SymProto, False, False, False);
  SymProto.DefineDataProperty('constructor', SymCtor, True, False, True);
  SymProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('Symbol'), False, False, True);
  SymProto.DefineDataProperty(FHeap.SymbolToPrimitive.StringValue,
    FHeap.NewNativeFunction('[Symbol.toPrimitive]', 1,
      @SymbolProtoCallback, Pointer(PtrInt(Ord(spoToPrimitive)))),
    False, False, True);
  DefineNative(SymProto, 'toString', @SymbolProtoCallback, 0,
    Pointer(PtrInt(Ord(spoToString))));
  DefineNative(SymProto, 'valueOf', @SymbolProtoCallback, 0,
    Pointer(PtrInt(Ord(spoValueOf))));
  Getter := FHeap.NewNativeFunction('get description', 0,
    @SymbolProtoCallback, Pointer(PtrInt(Ord(spoDescription))));
  SymProto.DefineAccessorProperty('description', Getter, nil, False, True);
  DefineNative(SymCtor, 'for', @SymbolStaticCallback, 1,
    Pointer(PtrInt(Ord(ssoFor))));
  DefineNative(SymCtor, 'keyFor', @SymbolStaticCallback, 1,
    Pointer(PtrInt(Ord(ssoKeyFor))));
  SymCtor.DefineDataProperty('iterator', FHeap.SymbolIterator, False, False,
    False);
  SymCtor.DefineDataProperty('asyncIterator', FHeap.SymbolAsyncIterator, False,
    False, False);
  SymCtor.DefineDataProperty('toPrimitive', FHeap.SymbolToPrimitive, False,
    False, False);
  SymCtor.DefineDataProperty('toStringTag', FHeap.SymbolToStringTag, False,
    False, False);
  SymCtor.DefineDataProperty('hasInstance', FHeap.SymbolHasInstance, False,
    False, False);
  SymCtor.DefineDataProperty('match', FHeap.SymbolMatch, False, False, False);
  SymCtor.DefineDataProperty('matchAll', FHeap.SymbolMatchAll, False, False,
    False);
  SymCtor.DefineDataProperty('replace', FHeap.SymbolReplace, False, False,
    False);
  SymCtor.DefineDataProperty('search', FHeap.SymbolSearch, False, False, False);
  SymCtor.DefineDataProperty('split', FHeap.SymbolSplit, False, False, False);
  SymCtor.DefineDataProperty('species', FHeap.SymbolSpecies, False, False,
    False);
  SymCtor.DefineDataProperty('isConcatSpreadable',
    FHeap.SymbolIsConcatSpreadable, False, False, False);
  SymCtor.DefineDataProperty('unscopables', FHeap.SymbolUnscopables, False,
    False, False);
  SymCtor.DefineDataProperty('dispose', FHeap.SymbolDispose, False, False,
    False);
  SymCtor.DefineDataProperty('asyncDispose', FHeap.SymbolAsyncDispose, False,
    False, False);
  DefineGlobal('Symbol', SymCtor);
  // ES2015 Array.prototype[@@unscopables]: with(array) не должен
  // перекрывать эти методы.
  // EN: ES2015 Array.prototype[@@unscopables]: with(array) must not shadow
  // these methods.
  UnscopableNames[0] := 'at';
  UnscopableNames[1] := 'copyWithin';
  UnscopableNames[2] := 'entries';
  UnscopableNames[3] := 'fill';
  UnscopableNames[4] := 'find';
  UnscopableNames[5] := 'findIndex';
  UnscopableNames[6] := 'findLast';
  UnscopableNames[7] := 'findLastIndex';
  UnscopableNames[8] := 'flat';
  UnscopableNames[9] := 'flatMap';
  UnscopableNames[10] := 'includes';
  UnscopableNames[11] := 'keys';
  UnscopableNames[12] := 'toReversed';
  UnscopableNames[13] := 'toSorted';
  UnscopableNames[14] := 'toSpliced';
  UnscopableNames[15] := 'values';
  // ObjectCreate(null): прототип null, свойства enumerable/writable/configurable.
  // EN: ObjectCreate(null): null prototype, enumerable/writable/configurable.
  Unscopables := FHeap.NewObject(nil);
  for I := 0 to High(UnscopableNames) do
    Unscopables.DefineDataProperty(UnicodeString(UnscopableNames[I]),
      FHeap.NewBoolean(True), True, True, True);
  ArrProto.DefineDataProperty(FHeap.SymbolUnscopables.StringValue,
    Unscopables, False, False, True);
  StrProto.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0, @FHeap.StringIteratorMethod,
      nil), True, False, True);

  NumProto := FHeap.NewNumberObject(0);
  NumProto.Prototype := ObjProto;
  FHeap.NumberPrototype := NumProto;
  DefineNative(NumProto, 'toString', @NumberCallback, 1, Pointer(PtrInt(0)));
  DefineNative(NumProto, 'valueOf', @NumberCallback, 0, Pointer(PtrInt(1)));
  DefineNative(NumProto, 'toFixed', @NumberCallback, 1, Pointer(PtrInt(2)));
  DefineNative(NumProto, 'toExponential', @NumberCallback, 1, Pointer(PtrInt(3)));
  DefineNative(NumProto, 'toPrecision', @NumberCallback, 1, Pointer(PtrInt(4)));
  DefineNative(NumProto, 'toLocaleString', @NumberCallback, 0,
    Pointer(PtrInt(5)));
  NumCtor := NewConstructor('Number', @NumberConstructor, NumProto, 1);
  NumCtor.DeferPrototypeLookup := True;
  NumCtor.DefineDataProperty('MAX_VALUE',
    FHeap.NewNumber(1.7976931348623157e308), False, False, False);
  NumCtor.DefineDataProperty('MIN_VALUE', FHeap.NewNumber(5.0e-324), False,
    False, False);
  NumCtor.DefineDataProperty('EPSILON',
    FHeap.NewNumber(2.220446049250313e-16), False, False, False);
  NumCtor.DefineDataProperty('NaN', FHeap.NewNumber(NaN), False, False, False);
  NumCtor.DefineDataProperty('POSITIVE_INFINITY', FHeap.NewNumber(Infinity),
    False, False, False);
  NumCtor.DefineDataProperty('NEGATIVE_INFINITY', FHeap.NewNumber(-Infinity),
    False, False, False);
  NumCtor.DefineDataProperty('MAX_SAFE_INTEGER',
    FHeap.NewNumber(9007199254740991.0), False, False, False);
  NumCtor.DefineDataProperty('MIN_SAFE_INTEGER',
    FHeap.NewNumber(-9007199254740991.0), False, False, False);
  DefineNative(NumCtor, 'isFinite', @NumberStaticCallback, 1,
    Pointer(PtrInt(Ord(nsoIsFinite))));
  DefineNative(NumCtor, 'isNaN', @NumberStaticCallback, 1,
    Pointer(PtrInt(Ord(nsoIsNaN))));
  DefineNative(NumCtor, 'isInteger', @NumberStaticCallback, 1,
    Pointer(PtrInt(Ord(nsoIsInteger))));
  DefineNative(NumCtor, 'isSafeInteger', @NumberStaticCallback, 1,
    Pointer(PtrInt(Ord(nsoIsSafeInteger))));
  // Number.parseInt/parseFloat — те же function object, что глобальные.
  // EN: Number.parseInt/parseFloat are the same function objects as the
  // globals.
  ParseFn := FHeap.NewNativeFunction('parseInt', 2, @GlobalParseInt, nil);
  NumCtor.DefineDataProperty('parseInt', ParseFn, True, False, True);
  DefineGlobal('parseInt', ParseFn);
  ParseFn := FHeap.NewNativeFunction('parseFloat', 1, @GlobalParseFloat, nil);
  NumCtor.DefineDataProperty('parseFloat', ParseFn, True, False, True);
  DefineGlobal('parseFloat', ParseFn);
  DefineGlobal('Number', NumCtor);

  BoolProto := FHeap.NewBooleanObject(False);
  BoolProto.Prototype := ObjProto;
  FHeap.BooleanPrototype := BoolProto;
  DefineNative(BoolProto, 'toString', @BooleanCallback, 0, Pointer(PtrInt(0)));
  DefineNative(BoolProto, 'valueOf', @BooleanCallback, 0, Pointer(PtrInt(1)));
  // Boolean.prototype наследует Object.prototype.toLocaleString (вызывает
  // переопределяемый toString с primitive receiver).
  // EN: Boolean.prototype inherits Object.prototype.toLocaleString (calls the
  // overridable toString with a primitive receiver).
  BoolCtor := NewConstructor('Boolean', @BooleanConstructor, BoolProto, 1);
  BoolCtor.DeferPrototypeLookup := True;
  DefineGlobal('Boolean', BoolCtor);

  BigIntProto := FHeap.NewObjectWithClass(ObjProto, 'BigInt');
  BigIntProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('BigInt'), False, False, True);
  FHeap.BigIntPrototype := BigIntProto;
  DefineNative(BigIntProto, 'toString', @BigIntCallback, 0,
    Pointer(PtrInt(Ord(bioToString))));
  DefineNative(BigIntProto, 'valueOf', @BigIntCallback, 0,
    Pointer(PtrInt(Ord(bioValueOf))));
  DefineNative(BigIntProto, 'toLocaleString', @BigIntCallback, 0,
    Pointer(PtrInt(Ord(bioToLocaleString))));
  BigIntCtor := FHeap.NewNativeFunction('BigInt', 1, @BigIntConstructor, nil);
  BigIntCtor.IsConstructor := True;
  BigIntCtor.DefineDataProperty('prototype', BigIntProto, False, False, False);
  BigIntProto.DefineDataProperty('constructor', BigIntCtor, True, False, True);
  DefineNative(BigIntCtor, 'asIntN', @BigIntStaticCallback, 2, Pointer(PtrInt(0)));
  DefineNative(BigIntCtor, 'asUintN', @BigIntStaticCallback, 2,
    Pointer(PtrInt(1)));
  DefineGlobal('BigInt', BigIntCtor);

  MathObj := FHeap.NewObjectWithClass(ObjProto, 'Math');
  MathObj.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('Math'), False, False, True);
  Names[0] := 'PI'; Values[0] := Pi;
  Names[1] := 'E'; Values[1] := Exp(1);
  Names[2] := 'LN2'; Values[2] := Ln(2);
  Names[3] := 'LN10'; Values[3] := Ln(10);
  Names[4] := 'LOG2E'; Values[4] := 1 / Ln(2);
  Names[5] := 'LOG10E'; Values[5] := 1 / Ln(10);
  Names[6] := 'SQRT1_2'; Values[6] := Sqrt(0.5);
  Names[7] := 'SQRT2'; Values[7] := Sqrt(2);
  for I := 0 to 7 do
    MathObj.DefineDataProperty(UnicodeString(Names[I]), FHeap.NewNumber(Values[I]),
      False, False, False);
  MathNames[0] := 'abs'; MathNames[1] := 'floor'; MathNames[2] := 'ceil';
  MathNames[3] := 'round'; MathNames[4] := 'sqrt'; MathNames[5] := 'pow';
  MathNames[6] := 'max'; MathNames[7] := 'min'; MathNames[8] := 'exp';
  MathNames[9] := 'log'; MathNames[10] := 'sin'; MathNames[11] := 'cos';
  MathNames[12] := 'tan'; MathNames[13] := 'asin'; MathNames[14] := 'acos';
  MathNames[15] := 'atan'; MathNames[16] := 'atan2'; MathNames[17] := 'random';
  for I := 0 to 17 do
    MathLengths[I] := 1;
  MathLengths[5] := 2;  // pow
  MathLengths[6] := 2;  // max
  MathLengths[7] := 2;  // min
  MathLengths[16] := 2; // atan2
  MathLengths[17] := 0; // random
  for I := 0 to 17 do
    DefineNative(MathObj, MathNames[I], @MathCallback, MathLengths[I],
      Pointer(PtrInt(I)));
  // ES2015 Math additions.
  DefineNative(MathObj, 'trunc', @MathCallback, 1, Pointer(PtrInt(Ord(moTrunc))));
  DefineNative(MathObj, 'sign', @MathCallback, 1, Pointer(PtrInt(Ord(moSign))));
  DefineNative(MathObj, 'cbrt', @MathCallback, 1, Pointer(PtrInt(Ord(moCbrt))));
  DefineNative(MathObj, 'clz32', @MathCallback, 1, Pointer(PtrInt(Ord(moClz32))));
  DefineNative(MathObj, 'fround', @MathCallback, 1,
    Pointer(PtrInt(Ord(moFround))));
  DefineNative(MathObj, 'imul', @MathCallback, 2, Pointer(PtrInt(Ord(moImul))));
  DefineNative(MathObj, 'hypot', @MathCallback, 2,
    Pointer(PtrInt(Ord(moHypot))));
  DefineNative(MathObj, 'expm1', @MathCallback, 1,
    Pointer(PtrInt(Ord(moExpm1))));
  DefineNative(MathObj, 'log1p', @MathCallback, 1,
    Pointer(PtrInt(Ord(moLog1p))));
  DefineNative(MathObj, 'log2', @MathCallback, 1, Pointer(PtrInt(Ord(moLog2))));
  DefineNative(MathObj, 'log10', @MathCallback, 1,
    Pointer(PtrInt(Ord(moLog10))));
  DefineNative(MathObj, 'acosh', @MathCallback, 1,
    Pointer(PtrInt(Ord(moAcosh))));
  DefineNative(MathObj, 'asinh', @MathCallback, 1,
    Pointer(PtrInt(Ord(moAsinh))));
  DefineNative(MathObj, 'atanh', @MathCallback, 1,
    Pointer(PtrInt(Ord(moAtanh))));
  DefineNative(MathObj, 'cosh', @MathCallback, 1, Pointer(PtrInt(Ord(moCosh))));
  DefineNative(MathObj, 'sinh', @MathCallback, 1, Pointer(PtrInt(Ord(moSinh))));
  DefineNative(MathObj, 'tanh', @MathCallback, 1, Pointer(PtrInt(Ord(moTanh))));
  DefineNative(MathObj, 'f16round', @MathCallback, 1,
    Pointer(PtrInt(Ord(moF16Round))));
  DefineNative(MathObj, 'sumPrecise', @MathCallback, 1,
    Pointer(PtrInt(Ord(moSumPrecise))));
  DefineGlobal('Math', MathObj);

  DefineNative(FnProto, 'call', @FunctionCall, 1, nil);
  DefineNative(FnProto, 'apply', @FunctionApply, 2, nil);
  DefineNative(FnProto, 'bind', @FunctionBind, 1, nil);
  DefineNative(FnProto, 'toString', @FunctionToString, 0, nil);
  FnProto.DefineDataProperty(FHeap.SymbolHasInstance.StringValue,
    FHeap.NewNativeFunction('[Symbol.hasInstance]', 1,
      @FunctionHasInstance, nil), False, False, False);

  ObjCtor := TJSObject(FGlobal.Get('Object'));
  DefineNative(ObjProto, 'toLocaleString', @ObjectToLocaleString, 0, nil);
  DefineNative(ObjCtor, 'keys', @ObjectKeys, 1, nil);
  DefineNative(ObjCtor, 'getOwnPropertyNames', @ObjectGetOwnPropertyNames, 1, nil);
  DefineNative(ObjCtor, 'getPrototypeOf', @ObjectGetPrototypeOf, 1, nil);
  DefineNative(ObjCtor, 'create', @ObjectCreate, 2, nil);
  DefineNative(ObjCtor, 'defineProperty', @ObjectDefineProperty, 3, nil);
  DefineNative(ObjCtor, 'defineProperties', @ObjectDefineProperties, 2, nil);
  DefineNative(ObjCtor, 'getOwnPropertyDescriptor',
    @ObjectGetOwnPropertyDescriptor, 2, nil);
  DefineNative(ObjCtor, 'preventExtensions', @ObjectPreventExtensions, 1, nil);
  DefineNative(ObjCtor, 'isExtensible', @ObjectIsExtensible, 1, nil);
  DefineNative(ObjCtor, 'seal', @ObjectSeal, 1, nil);
  DefineNative(ObjCtor, 'freeze', @ObjectFreeze, 1, nil);
  DefineNative(ObjCtor, 'isSealed', @ObjectIsSealed, 1, nil);
  DefineNative(ObjCtor, 'isFrozen', @ObjectIsFrozen, 1, nil);
  DefineNative(ObjCtor, 'is', @ObjectStaticCallback, 2,
    Pointer(PtrInt(Ord(osoIs))));
  DefineNative(ObjCtor, 'assign', @ObjectStaticCallback, 2,
    Pointer(PtrInt(Ord(osoAssign))));
  DefineNative(ObjCtor, 'setPrototypeOf', @ObjectStaticCallback, 2,
    Pointer(PtrInt(Ord(osoSetPrototypeOf))));
  DefineNative(ObjCtor, 'getOwnPropertySymbols', @ObjectStaticCallback, 1,
    Pointer(PtrInt(Ord(osoGetOwnPropertySymbols))));
  DefineNative(ObjCtor, 'values', @ObjectStaticCallback, 1,
    Pointer(PtrInt(Ord(osoValues))));
  DefineNative(ObjCtor, 'entries', @ObjectStaticCallback, 1,
    Pointer(PtrInt(Ord(osoEntries))));
  DefineNative(ObjCtor, 'getOwnPropertyDescriptors', @ObjectStaticCallback, 1,
    Pointer(PtrInt(Ord(osoGetOwnPropertyDescriptors))));
  DefineNative(ObjCtor, 'fromEntries', @ObjectStaticCallback, 1,
    Pointer(PtrInt(Ord(osoFromEntries))));
  DefineNative(ObjCtor, 'hasOwn', @ObjectStaticCallback, 2,
    Pointer(PtrInt(Ord(osoHasOwn))));
  DefineNative(ObjCtor, 'groupBy', @ObjectStaticCallback, 2,
    Pointer(PtrInt(Ord(osoGroupBy))));

  ArrayNames[0] := 'indexOf'; ArrayNames[1] := 'lastIndexOf';
  ArrayNames[2] := 'slice'; ArrayNames[3] := 'forEach';
  ArrayNames[4] := 'map'; ArrayNames[5] := 'filter';
  ArrayNames[6] := 'concat'; ArrayNames[7] := 'reverse';
  ArrayNames[8] := 'shift'; ArrayNames[9] := 'unshift';
  ArrayNames[10] := 'splice'; ArrayNames[11] := 'every';
  ArrayNames[12] := 'some'; ArrayNames[13] := 'reduce';
  ArrayNames[14] := 'reduceRight'; ArrayNames[15] := 'sort';
  ArrayNames[16] := 'toLocaleString';
  ArrayLengths[0] := 1;  // indexOf
  ArrayLengths[1] := 1;  // lastIndexOf
  ArrayLengths[2] := 2;  // slice
  ArrayLengths[3] := 1;  // forEach
  ArrayLengths[4] := 1;  // map
  ArrayLengths[5] := 1;  // filter
  ArrayLengths[6] := 1;  // concat
  ArrayLengths[7] := 0;  // reverse
  ArrayLengths[8] := 0;  // shift
  ArrayLengths[9] := 1;  // unshift
  ArrayLengths[10] := 2; // splice
  ArrayLengths[11] := 1; // every
  ArrayLengths[12] := 1; // some
  ArrayLengths[13] := 1; // reduce
  ArrayLengths[14] := 1; // reduceRight
  ArrayLengths[15] := 1; // sort
  ArrayLengths[16] := 0; // toLocaleString
  for I := 0 to 16 do
    DefineNative(ArrProto, ArrayNames[I], @ArrayCallback, ArrayLengths[I],
      Pointer(PtrInt(I)));
  DefineNative(ArrProto, 'find', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoFind))));
  DefineNative(ArrProto, 'findIndex', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoFindIndex))));
  DefineNative(ArrProto, 'fill', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoFill))));
  DefineNative(ArrProto, 'copyWithin', @ArrayCallback, 2,
    Pointer(PtrInt(Ord(aoCopyWithin))));
  DefineNative(ArrProto, 'includes', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoIncludes))));
  DefineNative(ArrProto, 'at', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoAt))));
  DefineNative(ArrProto, 'findLast', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoFindLast))));
  DefineNative(ArrProto, 'findLastIndex', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoFindLastIndex))));
  DefineNative(ArrProto, 'flat', @ArrayCallback, 0,
    Pointer(PtrInt(Ord(aoFlat))));
  DefineNative(ArrProto, 'flatMap', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoFlatMap))));
  DefineNative(ArrProto, 'toSorted', @ArrayCallback, 1,
    Pointer(PtrInt(Ord(aoToSorted))));
  DefineNative(ArrProto, 'toReversed', @ArrayCallback, 0,
    Pointer(PtrInt(Ord(aoToReversed))));
  DefineNative(ArrProto, 'toSpliced', @ArrayCallback, 2,
    Pointer(PtrInt(Ord(aoToSpliced))));
  DefineNative(ArrProto, 'with', @ArrayCallback, 2,
    Pointer(PtrInt(Ord(aoWith))));
  DefineNative(ArrProto, 'keys', @ArrayKeysMethod, 0, nil);
  ValuesFn := FHeap.NewNativeFunction('values', 0, @ArrayValuesMethod, nil);
  ArrProto.DefineDataProperty('values', ValuesFn, True, False, True);
  ArrProto.DefineDataProperty(FHeap.SymbolIterator.StringValue, ValuesFn,
    True, False, True);
  FHeap.ArrayIteratorFunction := ValuesFn;
  DefineNative(ArrProto, 'entries', @ArrayEntriesMethod, 0, nil);
  ArrCtor := TJSFunction(FGlobal.Get('Array'));
  ArrCtor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue,
    FHeap.NewNativeFunction('get [Symbol.species]', 0, @IteratorSelf, nil),
    nil, False, True);
  DefineNative(ArrCtor, 'from', @ArrayStaticCallback, 1,
    Pointer(PtrInt(Ord(asoFrom))));
  DefineNative(ArrCtor, 'fromAsync', @ArrayFromAsyncCallback, 1, nil);
  DefineNative(ArrCtor, 'of', @ArrayStaticCallback, 0,
    Pointer(PtrInt(Ord(asoOf))));

  EvalFn := FHeap.NewNativeFunction('eval', 1, @EvalFunction, nil);
  EvalFn.IsEval := True;
  FHeap.CurrentRealm.EvalFunction := EvalFn;
  DefineGlobal('eval', EvalFn);
  FnCtor := FHeap.NewNativeFunction('Function', 1, @FunctionConstructor, nil);
  FnCtor.IsConstructor := True;
  FnCtor.DeferPrototypeLookup := True;
  FnCtor.DefineDataProperty('prototype', FnProto, False, False, False);
  FnProto.DefineDataProperty('constructor', FnCtor, True, False, True);
  DefineGlobal('Function', FnCtor);
  DefineGlobal('encodeURIComponent', FHeap.NewNativeFunction('encodeURIComponent',
    1, @GlobalEncodeComponent, nil));
  DefineGlobal('encodeURI', FHeap.NewNativeFunction('encodeURI', 1,
    @GlobalEncodeURI, nil));
  DefineGlobal('decodeURIComponent', FHeap.NewNativeFunction('decodeURIComponent',
    1, @GlobalDecodeComponent, nil));
  DefineGlobal('decodeURI', FHeap.NewNativeFunction('decodeURI', 1,
    @GlobalDecodeURI, nil));
  DefineGlobal('escape', FHeap.NewNativeFunction('escape', 1, @GlobalEscape, nil));
  DefineGlobal('unescape', FHeap.NewNativeFunction('unescape', 1,
    @GlobalUnescape, nil));
  DefineGlobal('isNaN', FHeap.NewNativeFunction('isNaN', 1, @GlobalIsNaN, nil));
  DefineGlobal('isFinite', FHeap.NewNativeFunction('isFinite', 1,
    @GlobalIsFinite, nil));
  // ES2020 globalThis: ссылка на глобальный объект (writable/configurable).
  // EN: ES2020 globalThis: a reference to the global object (writable/configurable).
  FGlobal.DefineDataProperty('globalThis', FGlobal, True, False, True);

  // ES2021 AggregateError: наследник Error с массивом errors.
  // EN: ES2021 AggregateError: an Error descendant with an errors array.
  ErrCtor := TJSFunction(FGlobal.Get('Error'));
  ErrProto := TJSObject(ErrCtor.Get('prototype'));
  AggProto := FHeap.NewObject(ErrProto);
  AggProto.DefineDataProperty('name', FHeap.NewString('AggregateError'),
    True, False, True);
  AggProto.DefineDataProperty('message', FHeap.NewString(''), True, False, True);
  AggCtor := FHeap.NewNativeFunction('AggregateError', 2,
    @AggregateErrorConstructor, Pointer(AggProto));
  FHeap.CurrentRealm.AggregateErrorPrototype := AggProto;
  FHeap.CurrentRealm.AggregateErrorCtor := AggCtor;
  AggCtor.IsConstructor := True;
  AggCtor.DeferPrototypeLookup := True;
  AggCtor.DefineDataProperty('prototype', AggProto, False, False, False);
  AggProto.DefineDataProperty('constructor', AggCtor, True, False, True);
  AggCtor.Prototype := ErrCtor;
  FGlobal.DefineDataProperty('AggregateError', AggCtor, True, False, True);

  // ES2026 SuppressedError: ошибка dispose, подавленная ошибкой тела/другого
  // dispose. EN: ES2026 SuppressedError: a dispose error suppressed by the
  // body/another dispose error.
  SuppProto := FHeap.NewObject(ErrProto);
  SuppProto.DefineDataProperty('name', FHeap.NewString('SuppressedError'),
    True, False, True);
  SuppProto.DefineDataProperty('message', FHeap.NewString(''), True, False,
    True);
  SuppCtor := FHeap.NewNativeFunction('SuppressedError', 3,
    @SuppressedErrorConstructor, Pointer(SuppProto));
  FHeap.CurrentRealm.SuppressedErrorPrototype := SuppProto;
  FHeap.CurrentRealm.SuppressedErrorCtor := SuppCtor;
  SuppCtor.DeferPrototypeLookup := True;
  SuppCtor.IsConstructor := True;
  SuppCtor.DefineDataProperty('prototype', SuppProto, False, False, False);
  SuppProto.DefineDataProperty('constructor', SuppCtor, True, False, True);
  SuppCtor.Prototype := ErrCtor;
  FGlobal.DefineDataProperty('SuppressedError', SuppCtor, True, False, True);

  // ES2015 Reflect: отдельный namespace-объект, операции — тонкие обёртки.
  // EN: ES2015 Reflect: a separate namespace object, operations are thin wrappers.
  ReflectObj := FHeap.NewObjectWithClass(ObjProto, 'Reflect');
  ReflectObj.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('Reflect'), False, False, True);
  DefineNative(ReflectObj, 'get', @ReflectCallback, 2,
    Pointer(PtrInt(Ord(roGet))));
  DefineNative(ReflectObj, 'set', @ReflectCallback, 3,
    Pointer(PtrInt(Ord(roSet))));
  DefineNative(ReflectObj, 'has', @ReflectCallback, 2,
    Pointer(PtrInt(Ord(roHas))));
  DefineNative(ReflectObj, 'ownKeys', @ReflectCallback, 1,
    Pointer(PtrInt(Ord(roOwnKeys))));
  DefineNative(ReflectObj, 'deleteProperty', @ReflectCallback, 2,
    Pointer(PtrInt(Ord(roDeleteProperty))));
  DefineNative(ReflectObj, 'defineProperty', @ReflectCallback, 3,
    Pointer(PtrInt(Ord(roDefineProperty))));
  DefineNative(ReflectObj, 'getOwnPropertyDescriptor', @ReflectCallback, 2,
    Pointer(PtrInt(Ord(roGetOwnPropertyDescriptor))));
  DefineNative(ReflectObj, 'getPrototypeOf', @ReflectCallback, 1,
    Pointer(PtrInt(Ord(roGetPrototypeOf))));
  DefineNative(ReflectObj, 'setPrototypeOf', @ReflectCallback, 2,
    Pointer(PtrInt(Ord(roSetPrototypeOf))));
  DefineNative(ReflectObj, 'isExtensible', @ReflectCallback, 1,
    Pointer(PtrInt(Ord(roIsExtensible))));
  DefineNative(ReflectObj, 'preventExtensions', @ReflectCallback, 1,
    Pointer(PtrInt(Ord(roPreventExtensions))));
  DefineNative(ReflectObj, 'apply', @ReflectCallback, 3,
    Pointer(PtrInt(Ord(roApply))));
  DefineNative(ReflectObj, 'construct', @ReflectCallback, 2,
    Pointer(PtrInt(Ord(roConstruct))));
  DefineGlobal('Reflect', ReflectObj);

  SetupLifetimeObjects;
  SetupDisposableStacks;
end;

// Floor/Ceil из RTL возвращают 32-битный Integer и ломаются на больших
// doubles; здесь результат остаётся Double и корректен для |x| > 2^31.
// EN: RTL Floor/Ceil return 32-bit Integer and break on large doubles;
// EN: here result stays Double and is correct for |x| > 2^31.
function ESFloor(const N: Double): Double;
var
  I: Int64;
begin
  if IsNaN(N) or IsInfinite(N) or (Abs(N) >= 9223372036854775808.0) then
    Exit(N);
  I := Trunc(N);
  if I > N then
    Dec(I);
  Result := I;
end;

function ESCeil(const N: Double): Double;
var
  I: Int64;
begin
  if IsNaN(N) or IsInfinite(N) or (Abs(N) >= 9223372036854775808.0) then
    Exit(N);
  I := Trunc(N);
  if I < N then
    Inc(I);
  Result := I;
end;

// Отличает реальную конструкцию Symbol/его наследника от вызова Symbol()
// внутри executor другого native-конструктора (там NativeConstructing ещё
// взведён, но newTarget — внешний конструктор).
// EN: Distinguishes real construction of Symbol/its subclass from a Symbol()
// call inside another native constructor's executor (NativeConstructing is
// still set there, but newTarget is the outer constructor).
function TJSStdlib.SymbolIsConstructing: Boolean;
var
  NT, P: TJSValue;
  O: TJSObject;
begin
  Result := False;
  if not FHeap.NativeConstructing then
    Exit;
  NT := FHeap.NativeNewTarget;
  if NT = nil then
    Exit(True);
  if NT = FSymbolCtor then
    Exit(True);
  if NT is TJSFunction then
  begin
    try
      P := TJSFunction(NT).Get('prototype');
    except
      on EJSThrow do
        Exit(False);
    end;
    if P.IsObject then
    begin
      O := TJSObject(P);
      while O <> nil do
      begin
        if O = FHeap.SymbolPrototype then
          Exit(True);
        O := O.GetPrototypeForTraversal;
      end;
    end;
  end;
end;

function TJSStdlib.SymbolFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Desc: UnicodeString;
  HasDesc: Boolean;
begin
  if SymbolIsConstructing then
    raise EJSThrow.Create('TypeError: Symbol is not a constructor', nil, 0, 0);
  HasDesc := (AArgs <> nil) and (AArgs.Count > 0) and
    (not AArgs.ValueAt(0).IsUndefined);
  if HasDesc then
  begin
    if AArgs.ValueAt(0).IsSymbol then
      raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
        nil, 0, 0);
    Desc := AArgs.ValueAt(0).ToString;
  end
  else
    Desc := '';
  Result := FHeap.NewSymbol(Desc, HasDesc);
end;

// ES2024 Math.f16round: округление Double до binary16 (round-to-nearest-even).
// EN: ES2024 Math.f16round: round Double to binary16 (round-to-nearest-even).
function JSFloat16Round(X: Double): Double;
var
  U, Full, Rest, HalfBit: QWord;
  Sign, Exp, E, Shift, Q, M10, HalfExp, HalfMant: Integer;
  R: Double;
begin
  if IsNaN(X) then
    Exit(NaN);
  if IsInfinite(X) then
    Exit(X);
  if X = 0 then
    Exit(X);
  U := 0;
  Move(X, U, SizeOf(U));
  Sign := (U shr 63) and 1;
  Exp := (U shr 52) and $7FF;
  Full := U and $FFFFFFFFFFFFF;
  if Exp = 0 then
  begin
    if Sign = 1 then
      Exit(-0.0)
    else
      Exit(0.0);
  end;
  E := Exp - 1023;
  if E > 15 then
  begin
    if Sign = 1 then
      Exit(-Infinity)
    else
      Exit(Infinity);
  end;
  HalfExp := 0;
  HalfMant := 0;
  if E >= -14 then
  begin
    M10 := Integer((Full shr 42) and $3FF);
    Rest := Full and ((QWord(1) shl 42) - 1);
    HalfBit := QWord(1) shl 41;
    if (Rest > HalfBit) or ((Rest = HalfBit) and ((M10 and 1) = 1)) then
    begin
      Inc(M10);
      if M10 = 1024 then
      begin
        M10 := 0;
        Inc(E);
      end;
    end;
    if E > 15 then
    begin
      if Sign = 1 then
        Exit(-Infinity)
      else
        Exit(Infinity);
    end;
    HalfExp := E + 15;
    HalfMant := M10;
  end
  else
  begin
    Shift := 52 - (E + 24);
    if Shift > 53 then
    begin
      if Sign = 1 then
        Exit(-0.0)
      else
        Exit(0.0);
    end;
    Full := (QWord(1) shl 52) or (U and $FFFFFFFFFFFFF);
    Q := Integer(Full shr Shift);
    Rest := Full and ((QWord(1) shl Shift) - 1);
    HalfBit := QWord(1) shl (Shift - 1);
    if (Rest > HalfBit) or ((Rest = HalfBit) and ((Q and 1) = 1)) then
      Inc(Q);
    if Q >= 1024 then
    begin
      HalfExp := 1;
      HalfMant := 0;
    end
    else
    begin
      HalfExp := 0;
      HalfMant := Q;
    end;
  end;
  if HalfExp = 0 then
  begin
    if HalfMant = 0 then
      R := 0
    else
      R := HalfMant * 5.9604644775390625e-8;
  end
  else
  begin
    U := (QWord(HalfExp - 15 + 1023) shl 52) or (QWord(HalfMant) shl 42);
    R := 0;
    Move(U, R, SizeOf(R));
  end;
  if Sign = 1 then
    R := -R;
  Result := R;
end;

// Устойчивые expm1/log1p: ряд для малых |x| (без потери точности при
// Exp(x)-1 или Ln(1+x)), а для log1p около нуля — atanh-преобразование
// z=x/(2+x). Точность в пределах нескольких ULP на всём диапазоне double.
// EN: Stable expm1/log1p: series for small |x| (no precision loss in
// Exp(x)-1 or Ln(1+x)) and an atanh transform z=x/(2+x) for log1p near zero.
// Accuracy within a few ULPs across the double range.
function JSExpm1Ext(X: Extended): Extended;
var
  Term, Sum: Extended;
  K: Integer;
begin
  if Abs(X) < 0.5 then
  begin
    Term := X;
    Sum := X;
    for K := 2 to 24 do
    begin
      Term := Term * X / K;
      Sum := Sum + Term;
    end;
    Exit(Sum);
  end;
  if X > 709 then
    Exit(Infinity);
  if X < -40 then
    Exit(-1);
  Result := Exp(X) - 1;
end;

function JSLog1pExt(X: Extended): Extended;
var
  Z, Z2, S: Extended;
begin
  if Abs(X) < 1.0e-4 then
  begin
    Result := X * (1 + X * (-0.5 + X * (Extended(1) / 3 + X * (-0.25 + X *
      (0.2 + X * (-Extended(1) / 6 + X * (Extended(1) / 7 + X * (-0.125))))))));
    Exit;
  end;
  Z := X / (2 + X);
  if Abs(Z) <= 0.25 then
  begin
    Z2 := Z * Z;
    S := Extended(1) / 25;
    S := Extended(1) / 23 + Z2 * S;
    S := Extended(1) / 21 + Z2 * S;
    S := Extended(1) / 19 + Z2 * S;
    S := Extended(1) / 17 + Z2 * S;
    S := Extended(1) / 15 + Z2 * S;
    S := Extended(1) / 13 + Z2 * S;
    S := Extended(1) / 11 + Z2 * S;
    S := Extended(1) / 9 + Z2 * S;
    S := Extended(1) / 7 + Z2 * S;
    S := Extended(1) / 5 + Z2 * S;
    S := Extended(1) / 3 + Z2 * S;
    Result := 2 * Z * (1 + Z2 * S);
  end
  else
    Result := Ln(1 + X);
end;

function JSExpm1(X: Double): Double;
var
  Xe: Extended;
begin
  if IsNaN(X) or (X = 0) then
    Exit(X);
  if IsInfinite(X) then
  begin
    if X > 0 then Exit(Infinity) else Exit(-1);
  end;
  Xe := X;
  Result := JSExpm1Ext(Xe);
end;

function JSLog1p(X: Double): Double;
var
  Xe: Extended;
begin
  if IsNaN(X) or (X < -1) then
    Exit(NaN);
  if X = -1 then
    Exit(-Infinity);
  if X = 0 then
    Exit(X);
  if IsInfinite(X) then
    Exit(Infinity);
  Xe := X;
  Result := JSLog1pExt(Xe);
end;

function JSCbrt(X: Double): Double;
var
  AX, R: Double;
  K: Integer;
begin
  if (X = 0) or IsNaN(X) or IsInfinite(X) then
    Exit(X);
  AX := Abs(X);
  R := Power(AX, 1.0 / 3.0);
  for K := 1 to 3 do
    R := (2 * R + AX / (R * R)) / 3;
  if X < 0 then
    Result := -R
  else
    Result := R;
end;

function JSAcosh(X: Double): Double;
var
  Xe, T: Extended;
begin
  if IsNaN(X) or (X < 1) then
    Exit(NaN);
  if X = 1 then
    Exit(0);
  if IsInfinite(X) then
    Exit(Infinity);
  Xe := X;
  if Xe > 1.0e8 then
    Exit(Ln(Xe) + 0.693147180559945309417232121458176568);
  if Xe <= 2 then
  begin
    T := Xe - 1;
    Exit(JSLog1pExt(T + Sqrt(T * (T + 2))));
  end;
  Result := Ln(Xe + Sqrt(Xe * Xe - 1));
end;

function JSAsinh(X: Double): Double;
var
  Xe, AX, R: Extended;
begin
  if IsNaN(X) or IsInfinite(X) or (X = 0) then
    Exit(X);
  Xe := X;
  AX := Abs(Xe);
  if AX > 1.0e8 then
    R := Ln(AX) + 0.693147180559945309417232121458176568
  else
    R := JSLog1pExt(AX + (AX * AX) / (1 + Sqrt(AX * AX + 1)));
  if Xe < 0 then
    R := -R;
  Result := R;
end;

function JSAtanh(X: Double): Double;
var
  Xe: Extended;
begin
  if IsNaN(X) or (X < -1) or (X > 1) then
    Exit(NaN);
  if X = -1 then
    Exit(-Infinity);
  if X = 1 then
    Exit(Infinity);
  if X = 0 then
    Exit(X);
  Xe := X;
  Result := 0.5 * (JSLog1pExt(Xe) - JSLog1pExt(-Xe));
end;

function JSSinh(X: Double): Double;
var
  Xe: Extended;
begin
  if IsNaN(X) or IsInfinite(X) or (X = 0) then
    Exit(X);
  Xe := X;
  Result := 0.5 * (JSExpm1Ext(Xe) - JSExpm1Ext(-Xe));
end;

function JSTanh(X: Double): Double;
var
  Xe, AX, R, T, E: Extended;
begin
  if IsNaN(X) or (X = 0) then
    Exit(X);
  if IsInfinite(X) then
  begin
    if X < 0 then Exit(-1) else Exit(1);
  end;
  Xe := X;
  AX := Abs(Xe);
  if AX < 0.5 then
  begin
    T := JSExpm1Ext(-2 * AX);
    R := -T / (2 + T);
  end
  else
  begin
    E := Exp(-2 * AX);
    R := (1 - E) / (1 + E);
  end;
  if Xe < 0 then
    R := -R;
  Result := R;
end;

function TJSStdlib.MathCallback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Op: TMathOp;
  A, B, R, Sum, C, X, T, Scale, Y: Double;
  I: Integer;
  HasNaN, HasInf, Done, PosInf, NegInf: Boolean;
  HasNonZero, HasPosZero: Boolean;
  PosSum, NegSum: TJSBigInt;
  BigCmp: Integer;
  Nums: TJSValueList;
  Card1, Card2: Cardinal;
  Sng: Single;
  Iter, V: TJSValue;
begin
  Op := TMathOp(PtrInt(AUserData));
  // ES2026 Math.sumPrecise(iterable): точное суммирование по iterator protocol
  // с одним финальным округлением; бесконечности и NaN обрабатываются отдельно.
  // EN: ES2026 Math.sumPrecise(iterable): exact summation over the iterator
  // protocol with a single final rounding; infinities and NaN are handled
  // separately.
  if Op = moSumPrecise then
  begin
    // Точное суммирование: все конечные слагаемые накапливаются как целые
    // в единицах 2^-1074 (2560-битный буфер), затем результат один раз
    // округляется к ближайшему double (round-to-nearest-even).
    // EN: Exact summation: all finite terms accumulate as integers in units of
    // 2^-1074 (2560-bit buffer), then the result is rounded once to the
    // nearest double (round-to-nearest-even).
    BigSet(PosSum, 0);
    BigSet(NegSum, 0);
    PosInf := False;
    NegInf := False;
    HasNaN := False;
    HasNonZero := False;
    HasPosZero := False;
    Iter := FVM.GetIteratorValue(ArgAt(AArgs, 0, FHeap.Undefined));
    Done := False;
    try
      while not Done do
      begin
        V := FVM.IteratorStepValue(Iter, Done);
        if Done then
          Break;
        // Элемент обязан быть Number: без ToNumber/valueOf; иначе TypeError
        // (внешний except один раз закроет iterator).
        // EN: The element must be a Number: no ToNumber/valueOf; otherwise
        // TypeError (the outer except closes the iterator exactly once).
        if not V.IsNumber then
          raise EJSThrow.Create(
            'TypeError: Math.sumPrecise requires number elements', nil, 0, 0);
        X := V.NumberValue;
        if IsNaN(X) then
        begin
          HasNaN := True;
          Continue;
        end;
        if IsInfinite(X) then
        begin
          if X > 0 then PosInf := True else NegInf := True;
          Continue;
        end;
        if X = 0 then
        begin
          if not IsNegativeZero(X) then
            HasPosZero := True;
          Continue;
        end;
        HasNonZero := True;
        AccumulateDoubleTerm(PosSum, NegSum, X);
      end;
    except
      on E: EJSThrow do
      begin
        // IteratorClose ровно один раз; ошибка return() не важнее исходной.
        // EN: IteratorClose exactly once; a return() error does not mask the
        // original exception.
        try
          FVM.IteratorCloseValue(Iter);
        except
          on E2: EJSThrow do ;
        end;
        raise;
      end;
    end;
    if HasNaN or (PosInf and NegInf) then
      R := NaN
    else if PosInf then
      R := Infinity
    else if NegInf then
      R := -Infinity
    else
    begin
      BigCmp := BigCompare(PosSum, NegSum);
      if BigCmp = 0 then
      begin
        if HasNonZero or HasPosZero then
          R := 0
        else
          R := NegativeZero;
      end
      else if BigCmp > 0 then
      begin
        BigSub(PosSum, NegSum);
        R := BigToDoubleSigned(PosSum, False);
      end
      else
      begin
        BigSub(NegSum, PosSum);
        R := BigToDoubleSigned(NegSum, True);
      end;
    end;
    Result := FHeap.NewNumber(R);
    Exit;
  end;
  // ToNumber(undefined) = NaN: Math.floor()/ceil()/round() без аргумента
  // должны вернуть NaN, а не 0.
  // EN: ToNumber(undefined) = NaN: Math.floor()/ceil()/round() with no argument
  // EN: must return NaN, not 0.
  A := NaN;
  if AArgs.Count > 0 then
    A := AArgs.ValueAt(0).ToNumber;
  case Op of
    moAbs: R := Abs(A);
    moFloor:
      begin
        if IsNaN(A) or IsInfinite(A) then
          R := A
        else
        begin
          R := ESFloor(A);
          if IsNegativeZero(A) then
            R := NegativeZero;
        end;
      end;
    moCeil:
      begin
        if IsNaN(A) or IsInfinite(A) then
          R := A
        else
        begin
          R := ESCeil(A);
          if IsNegativeZero(A) or ((R = 0) and (A < 0)) then
            R := NegativeZero;
        end;
      end;
    moRound:
      begin
        if IsNaN(A) or IsInfinite(A) then
          R := A
        else
        begin
          if A = Int(A) then
            R := A
          else if (A > 0) and (A < 0.5) then
            R := 0
          else if (A < 0) and (A >= -0.5) then
            R := NegativeZero
          else
            R := ESFloor(A + 0.5);
          if (R = 0) and ((A < 0) or IsNegativeZero(A)) then
            R := NegativeZero;
        end;
      end;
    moSqrt: R := Sqrt(A);
    moPow:
      begin
        B := NaN;
        if AArgs.Count > 1 then
          B := AArgs.ValueAt(1).ToNumber;
        R := JSPower(A, B);
      end;
    moMax, moMin:
      begin
        if Op = moMax then
          R := -Infinity
        else
          R := Infinity;
        HasNaN := False;
        for I := 0 to AArgs.Count - 1 do
        begin
          B := AArgs.ValueAt(I).ToNumber;
          if IsNaN(B) then
            HasNaN := True
          else if Op = moMax then
          begin
            if B > R then
              R := B
            else if (B = 0) and (R = 0) and (not IsNegativeZero(B)) then
              R := B;
          end
          else
          begin
            if B < R then
              R := B
            else if (B = 0) and (R = 0) and IsNegativeZero(B) then
              R := B;
          end;
        end;
        if HasNaN then
          R := NaN;
      end;
    moExp: R := Exp(A);
    moLog: R := Ln(A);
    moSin: R := Sin(A);
    moCos: R := Cos(A);
    moTan: R := Tan(A);
    moAsin: R := ArcSin(A);
    moAcos: R := ArcCos(A);
    moAtan: R := ArcTan(A);
    moAtan2:
      begin
        B := NaN;
        if AArgs.Count > 1 then
          B := AArgs.ValueAt(1).ToNumber;
        R := ArcTan2(A, B);
      end;
    moRandom:
      begin
        FSeed := FSeed * 1103515245 + 12345;
        R := (FSeed shr 16) / 65536.0;
      end;
    // ES2015 Math additions.
    moTrunc:
      begin
        if IsNaN(A) or IsInfinite(A) then
          R := A
        else
        begin
          R := Int(A);
          if (R = 0) and (A < 0) then
            R := NegativeZero;
        end;
      end;
    moSign:
      begin
        if IsNaN(A) or (A = 0) then
          R := A
        else if A < 0 then
          R := -1
        else
          R := 1;
      end;
    moCbrt:
      R := JSCbrt(A);
    moClz32:
      begin
        Card1 := JSMathToUint32(A);
        R := 32;
        for I := 31 downto 0 do
          if (Card1 and (Cardinal(1) shl I)) <> 0 then
          begin
            R := 31 - I;
            Break;
          end;
      end;
    moFround:
      begin
        Sng := A;
        R := Sng;
      end;
    moF16Round:
      R := JSFloat16Round(A);
    moImul:
      begin
        B := 0;
        if AArgs.Count > 1 then
          B := AArgs.ValueAt(1).ToNumber;
        Card1 := JSMathToUint32(A);
        Card2 := JSMathToUint32(B);
        R := LongInt(Card1 * Card2);
      end;
    moHypot:
      begin
        // Сначала ToNumber для всех аргументов, затем анализ: иначе Infinity
        // или NaN раньше времени скрывали бы побочный эффект/throw в
        // последующих valueOf.
        // EN: Coerce all arguments first, then inspect: otherwise Infinity or
        // EN: NaN would mask side effects/throws from later valueOf calls.
        Nums := TJSValueList.Create;
        try
          for I := 0 to AArgs.Count - 1 do
            Nums.AddValue(FHeap.NewNumber(AArgs.ValueAt(I).ToNumber));
          B := 0;
          HasNaN := False;
          HasInf := False;
          for I := 0 to Nums.Count - 1 do
          begin
            A := Nums.ValueAt(I).NumberValue;
            if IsInfinite(A) then
              HasInf := True
            else if IsNaN(A) then
              HasNaN := True
            else
              B := B + A * A;
          end;
          if HasInf then
            R := Infinity
          else if HasNaN then
            R := NaN
          else
            R := Sqrt(B);
        finally
          Nums.Free;
        end;
      end;
    moExpm1:
      R := JSExpm1(A);
    moLog1p:
      R := JSLog1p(A);
    moLog2:
      begin
        if IsNaN(A) then
          R := NaN
        else if A = 0 then
          R := -Infinity
        else if A < 0 then
          R := NaN
        else
          R := Ln(A) / Ln(2);
      end;
    moLog10:
      begin
        if IsNaN(A) then
          R := NaN
        else if A = 0 then
          R := -Infinity
        else if A < 0 then
          R := NaN
        else
          R := Ln(A) / Ln(10);
      end;
    moAcosh:
      R := JSAcosh(A);
    moAsinh:
      R := JSAsinh(A);
    moAtanh:
      R := JSAtanh(A);
    moCosh:
      begin
        if IsInfinite(A) then
          R := Infinity
        else
          R := (Exp(A) + Exp(-A)) / 2;
      end;
    moSinh:
      R := JSSinh(A);
    moTanh:
      R := JSTanh(A);
  else
    R := NaN;
  end;
  Result := FHeap.NewNumber(R);
end;

function TJSStdlib.StringCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TStringOp;
  S, Sub, Sep, Res, Match, SearchText: UnicodeString;
  I, J, StartPos, EndPos, Len, MS, ME, LastEnd, GS, GE, Idx: Integer;
  Count, Limit: Int64;
  Arr, Temp: TJSArray;
  R: TJSRegExp;
  SearchVal, ReplVal, V: TJSValue;
  CallArgs: TJSValueList;
  N, D: Double;
  LastEmpty: Boolean;
  Pad, RepeatText: UnicodeString;
  PadLen, FillLen, CP: Integer;
  TagName, AttrName, AttrVal: UnicodeString;

  // ES2015 IsRegExp: @@match имеет приоритет, затем [[RegExpMatcher]].
  // EN: ES2015 IsRegExp: @@match takes priority, then [[RegExpMatcher]].
  function IsRegExpValue(const V: TJSValue): Boolean;
  var
    M: TJSValue;
  begin
    Result := False;
    if not V.IsObject then
      Exit;
    M := TJSObject(V).Get(FHeap.SymbolMatch.StringValue);
    if not M.IsUndefined then
      Exit(M.ToBoolean);
    Result := V is TJSRegExp;
  end;

begin
  Op := TStringOp(PtrInt(AUserData));
  // Все String.prototype-методы требуют ObjectCoercible(this).
// EN: All String.prototype methods require ObjectCoercible(this).
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: String method called on null or undefined',
      nil, 0, 0);
  // Абстрактный ToString(Symbol) бросает TypeError; String(sym) обрабатывается
  // отдельно в конструкторе String.
  // EN: abstract ToString(Symbol) throws TypeError; String(sym) is handled
  // EN: separately by the String constructor.
  if Op in [soMatch, soSearch, soReplace, soReplaceAll, soMatchAll, soSplit] then
    S := ''
  else
  begin
    if AThis.IsSymbol then
      raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
        nil, 0, 0);
    if Op in [soToString, soValueOf] then
      S := ThisStringValue(AThis)
    else
      S := AThis.ToString;
  end;
  case Op of
    soCharAt:
      begin
        I := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if (I < 0) or (I >= Length(S)) then
          Result := FHeap.NewString('')
        else
          Result := FHeap.NewString(Copy(S, I + 1, 1));
      end;
    soAt:
      begin
        I := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if I < 0 then
          I := I + Length(S);
        if (I < 0) or (I >= Length(S)) then
          Result := FHeap.Undefined
        else
          Result := FHeap.NewString(Copy(S, I + 1, 1));
      end;
    // Annex B String.prototype HTML-методы: CreateHTML(tag, attribute, value)
    // после ToString(this) (S уже вычислен выше); атрибут приводится к строке
    // и экранирует только двойные кавычки.
    // EN: Annex B String.prototype HTML methods: CreateHTML(tag, attribute,
    // value) after ToString(this) (S computed above); the attribute is
    // stringified and only double quotes are escaped.
    soAnchor, soBig, soBlink, soBold, soFixed, soFontColor, soFontSize,
    soItalics, soLink, soSmall, soStrike, soSub, soSup:
      begin
        AttrName := '';
        case Op of
          soAnchor: begin TagName := 'a'; AttrName := 'name'; end;
          soBig: begin TagName := 'big'; end;
          soBlink: begin TagName := 'blink'; end;
          soBold: begin TagName := 'b'; end;
          soFixed: begin TagName := 'tt'; end;
          soFontColor: begin TagName := 'font'; AttrName := 'color'; end;
          soFontSize: begin TagName := 'font'; AttrName := 'size'; end;
          soItalics: begin TagName := 'i'; end;
          soLink: begin TagName := 'a'; AttrName := 'href'; end;
          soSmall: begin TagName := 'small'; end;
          soStrike: begin TagName := 'strike'; end;
          soSub: begin TagName := 'sub'; end;
        else
          TagName := 'sup';
        end;
        Res := '<' + TagName;
        if AttrName <> '' then
        begin
          AttrVal := ToStringValue(ArgAt(AArgs, 0, FHeap.Undefined));
          Sub := '';
          for I := 1 to Length(AttrVal) do
            if AttrVal[I] = '"' then
              Sub := Sub + '&quot;'
            else
              Sub := Sub + AttrVal[I];
          Res := Res + ' ' + AttrName + '="' + Sub + '"';
        end;
        Result := FHeap.NewString(Res + '>' + S + '</' + TagName + '>');
      end;
    soCharCodeAt:
      begin
        I := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if (I < 0) or (I >= Length(S)) then
          Result := FHeap.NewNumber(NaN)
        else
          Result := FHeap.NewNumber(Ord(S[I + 1]));
      end;
    soIndexOf:
      begin
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        StartPos := 0;
        if AArgs.Count > 1 then
          StartPos := ToIntInRange(AArgs.ValueAt(1), 0, Length(S));
        if StartPos < 0 then StartPos := 0;
        Result := FHeap.NewNumber(StrIndexOf(S, Sub, StartPos));
      end;
    soLastIndexOf:
      begin
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        StartPos := Length(S);
        if AArgs.Count > 1 then
        begin
          N := AArgs.ValueAt(1).ToNumber;
          if not IsNaN(N) then
            StartPos := ToIntInRange(AArgs.ValueAt(1), 0, Length(S));
        end;
        Result := FHeap.NewNumber(StrLastIndexOf(S, Sub, StartPos));
      end;
    soSubstring:
      begin
        StartPos := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined), 0,
          Length(S));
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          EndPos := ToIntInRange(AArgs.ValueAt(1), 0, Length(S))
        else
          EndPos := Length(S);
        if StartPos < 0 then StartPos := 0;
        if EndPos < 0 then EndPos := 0;
        if StartPos > Length(S) then StartPos := Length(S);
        if EndPos > Length(S) then EndPos := Length(S);
        if StartPos > EndPos then
        begin
          I := StartPos; StartPos := EndPos; EndPos := I;
        end;
        Result := FHeap.NewString(Copy(S, StartPos + 1, EndPos - StartPos));
      end;
    soSubstr:
      begin
        StartPos := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)), Length(S));
        if StartPos < 0 then StartPos := Length(S) + StartPos;
        if StartPos < 0 then StartPos := 0;
        if StartPos > Length(S) then StartPos := Length(S);
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          Len := ToIntInRange(AArgs.ValueAt(1), 0, Length(S))
        else
          Len := Length(S) - StartPos;
        if Len < 0 then Len := 0;
        if StartPos + Len > Length(S) then Len := Length(S) - StartPos;
        Result := FHeap.NewString(Copy(S, StartPos + 1, Len));
      end;
    soSlice:
      begin
        StartPos := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)), Length(S));
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          EndPos := ToIntInRange(AArgs.ValueAt(1), -Int64(Length(S)), Length(S))
        else
          EndPos := Length(S);
        if StartPos < 0 then StartPos := Length(S) + StartPos;
        if EndPos < 0 then EndPos := Length(S) + EndPos;
        if StartPos < 0 then StartPos := 0;
        if EndPos < 0 then EndPos := 0;
        if StartPos > Length(S) then StartPos := Length(S);
        if EndPos > Length(S) then EndPos := Length(S);
        if EndPos < StartPos then EndPos := StartPos;
        Result := FHeap.NewString(Copy(S, StartPos + 1, EndPos - StartPos));
      end;
    soToUpperCase, soToLocaleUpperCase:
      Result := FHeap.NewString(StrUpper(S));
    soToLowerCase, soToLocaleLowerCase:
      Result := FHeap.NewString(StrLower(S));
    soTrim:
      Result := FHeap.NewString(JSTrim(S));
    soTrimStart:
      begin
        I := 1;
        while (I <= Length(S)) and JSIsWhitespaceChar(S[I]) do
          Inc(I);
        Result := FHeap.NewString(Copy(S, I, MaxInt));
      end;
    soTrimEnd:
      begin
        I := Length(S);
        while (I >= 1) and JSIsWhitespaceChar(S[I]) do
          Dec(I);
        Result := FHeap.NewString(Copy(S, 1, I));
      end;
    soIsWellFormed:
      begin
        I := 1;
        Result := FHeap.TrueValue;
        while I <= Length(S) do
        begin
          if (Ord(S[I]) >= $D800) and (Ord(S[I]) <= $DBFF) then
          begin
            if (I < Length(S)) and (Ord(S[I + 1]) >= $DC00) and
              (Ord(S[I + 1]) <= $DFFF) then
              Inc(I, 2)
            else
            begin
              Result := FHeap.FalseValue;
              Break;
            end;
          end
          else if (Ord(S[I]) >= $DC00) and (Ord(S[I]) <= $DFFF) then
          begin
            Result := FHeap.FalseValue;
            Break;
          end
          else
            Inc(I);
        end;
      end;
    soToWellFormed:
      begin
        Res := '';
        I := 1;
        while I <= Length(S) do
        begin
          if (Ord(S[I]) >= $D800) and (Ord(S[I]) <= $DBFF) then
          begin
            if (I < Length(S)) and (Ord(S[I + 1]) >= $DC00) and
              (Ord(S[I + 1]) <= $DFFF) then
            begin
              Res := Res + S[I] + S[I + 1];
              Inc(I, 2);
            end
            else
            begin
              Res := Res + #$FFFD;
              Inc(I);
            end;
          end
          else if (Ord(S[I]) >= $DC00) and (Ord(S[I]) <= $DFFF) then
          begin
            Res := Res + #$FFFD;
            Inc(I);
          end
          else
          begin
            Res := Res + S[I];
            Inc(I);
          end;
        end;
        Result := FHeap.NewString(Res);
      end;
    soConcat:
      begin
        Res := S;
        for I := 0 to AArgs.Count - 1 do
          Res := Res + AArgs.ValueAt(I).ToString;
        Result := FHeap.NewString(Res);
      end;
    soSplit:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        if SearchVal.IsObject then
        begin
          V := GetMethodValue(SearchVal, FHeap.SymbolSplit.StringValue);
          if not V.IsUndefined then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(AThis);
              if AArgs.Count > 1 then
                CallArgs.AddValue(AArgs.ValueAt(1))
              else
                CallArgs.AddValue(FHeap.Undefined);
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        S := ToStringValue(AThis);
        Arr := FHeap.NewArray(FHeap.ArrayPrototype);
        // ToUint32(limit) вычисляется до ToString(separator); для не-regexp
        // separator ToString должен вызываться даже при limit=0, но после
        // приведения limit (порядок: limit.valueOf -> separator.toString).
        // EN: ToUint32(limit) is computed before ToString(separator); for a
        // non-regexp separator ToString must run even when limit=0, but after
        // limit coercion (order: limit.valueOf -> separator.toString).
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
        begin
          N := AArgs.ValueAt(1).ToNumber;
          if IsNaN(N) or IsInfinite(N) or (N = 0) then
            Limit := 0
          else
          begin
            D := Int(N);
            D := D - Floor(D / 4294967296.0) * 4294967296.0;
            if D < 0 then
              D := D + 4294967296.0;
            Limit := Int64(Trunc(D));
          end;
        end
        else
          Limit := 4294967295;
        if (AArgs.Count > 0) and (AArgs.ValueAt(0) is TJSRegExp) then
        begin
          if Limit = 0 then
            Exit(Arr);
          R := TJSRegExp(AArgs.ValueAt(0));
          // ES: пустая строка при совпадении разделителя даёт [], иначе [""];
          // захваты при этом не добавляются.
          // EN: An empty subject with a matching separator yields [], otherwise [""];
          // EN: capture groups are not appended in this case.
          if Length(S) = 0 then
          begin
            if R.ExecAt(S, 0, MS, ME) then
              Exit(Arr);
            AddArrayResult(Arr, 0, FHeap.NewString(''));
            Exit(Arr);
          end;
          Count := 0;
          StartPos := 0;
          LastEnd := 0;
          LastEmpty := False;
          while (Count < Limit) and (StartPos < Length(S)) and
            R.ExecAt(S, StartPos, MS, ME) do
          begin
            // Пустое совпадение в текущей позиции не создаёт пустой префикс;
            // пустой regexp должен резать строку посимвольно. Захваты
            // добавляются только вместе с реально созданным сегментом.
            // EN: Empty match at current position does not create empty prefix;
            // EN: empty regexp must split string character by character. Captures
            // EN: are appended only together with an emitted segment.
            if (ME <> MS) or (MS > LastEnd) then
            begin
              AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, LastEnd + 1,
                MS - LastEnd)));
              Inc(Count);
              for I := 1 to R.GroupCount do
              begin
                if Count >= Limit then Break;
                GS := R.GroupStart(I);
                GE := R.GroupEnd(I);
                if GS < 0 then
                  AddArrayResult(Arr, Count, FHeap.Undefined)
                else
                  AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, GS + 1,
                    GE - GS)));
                Inc(Count);
              end;
            end;
            LastEnd := ME;
            LastEmpty := ME = MS;
            if ME = MS then StartPos := ME + 1 else StartPos := ME;
          end;
          if (Count < Limit) and
            not (LastEmpty and (LastEnd >= Length(S))) then
            AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, LastEnd + 1,
              Length(S) - LastEnd)));
          Exit(Arr);
        end;
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
        begin
          if Limit = 0 then
            Exit(Arr);
          AddArrayResult(Arr, 0, FHeap.NewString(S));
          Exit(Arr);
        end;
        Sep := ToStringValue(AArgs.ValueAt(0));
        if Limit = 0 then
          Exit(Arr);
        if Sep = '' then
        begin
          Count := 0;
          for I := 1 to Length(S) do
          begin
            if Count >= Limit then Break;
            AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, I, 1)));
            Inc(Count);
          end;
          Exit(Arr);
        end;
        Count := 0;
        StartPos := 0;
        while (Count < Limit) and (StartPos <= Length(S)) do
        begin
          I := StrIndexOf(S, Sep, StartPos);
          if I < 0 then Break;
          AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, StartPos + 1,
            I - StartPos)));
          Inc(Count);
          StartPos := I + Length(Sep);
        end;
        if Count < Limit then
          AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, StartPos + 1,
            Length(S) - StartPos)));
        Result := Arr;
      end;
    soToString, soValueOf:
      Result := FHeap.NewString(S);
    soLocaleCompare:
      begin
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        // Каноническая эквивалентность Unicode: NFC с обеих сторон.
        // EN: Unicode canonical equivalence: NFC on both sides.
        I := UnicodeCompareText(JSUnicodeNormalize(S, unfNFC),
          JSUnicodeNormalize(Sub, unfNFC));
        if I < 0 then Result := FHeap.NewNumber(-1)
        else if I > 0 then Result := FHeap.NewNumber(1)
        else Result := FHeap.NewNumber(0);
      end;
    soMatch:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        // 22.1.3.13: @@match ищется только у Object; для примитивов
        // сразу RegExpCreate(pattern, undefined) и Invoke(@@match).
        // EN: 22.1.3.13: @@match is looked up only on Objects; primitives go
        // straight to RegExpCreate(pattern, undefined) and Invoke(@@match).
        if SearchVal.IsObject then
        begin
          V := GetMethodValue(SearchVal, FHeap.SymbolMatch.StringValue);
          if not V.IsUndefined then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(AThis);
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        S := ToStringValue(AThis);
        if SearchVal.IsUndefined then
          SearchText := ''
        else
          SearchText := ToStringValue(SearchVal);
        R := CreateRegExp(FHeap, SearchText, '');
        FHeap.Register(R);
        V := R.Get(FHeap.SymbolMatch.StringValue);
        if not (V is TJSFunction) then
          raise EJSThrow.Create('TypeError: match method is not callable', nil,
            0, 0);
        CallArgs := TJSValueList.Create;
        try
          CallArgs.AddValue(FHeap.NewString(S));
          Result := FVM.CallScript(TJSFunction(V), R, CallArgs);
        finally
          CallArgs.Free;
        end;
      end;
    soSearch:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        if SearchVal.IsObject then
        begin
          V := GetMethodValue(SearchVal, FHeap.SymbolSearch.StringValue);
          if not V.IsUndefined then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(AThis);
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        S := ToStringValue(AThis);
        if SearchVal.IsUndefined then
          SearchText := ''
        else
          SearchText := ToStringValue(SearchVal);
        R := CreateRegExp(FHeap, SearchText, '');
        FHeap.Register(R);
        V := R.Get(FHeap.SymbolSearch.StringValue);
        if not (V is TJSFunction) then
          raise EJSThrow.Create('TypeError: search method is not callable', nil,
            0, 0);
        CallArgs := TJSValueList.Create;
        try
          CallArgs.AddValue(FHeap.NewString(S));
          Result := FVM.CallScript(TJSFunction(V), R, CallArgs);
        finally
          CallArgs.Free;
        end;
      end;
    soReplace:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        ReplVal := ArgAt(AArgs, 1, FHeap.Undefined);
        if SearchVal.IsObject then
        begin
          V := GetMethodValue(SearchVal, FHeap.SymbolReplace.StringValue);
          if not V.IsUndefined then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(AThis);
              CallArgs.AddValue(ReplVal);
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        S := ToStringValue(AThis);
        SearchText := ToStringValue(SearchVal);
        if not (ReplVal is TJSFunction) then
          ReplVal := FHeap.NewString(ToStringValue(ReplVal));
        Idx := StrIndexOf(S, SearchText, 0);
        if Idx >= 0 then
          Res := Copy(S, 1, Idx) + MakeReplacement(ReplVal, S, SearchText, Idx) +
            Copy(S, Idx + Length(SearchText) + 1, MaxInt)
        else
          Res := S;
        Result := FHeap.NewString(Res);
      end;
    // ES2021 String.prototype.replaceAll.
    soReplaceAll:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        ReplVal := ArgAt(AArgs, 1, FHeap.Undefined);
        // ES2021: IsRegExp(searchValue) -> flags check (require "g"), затем
        // GetMethod(@@replace) (вызывается даже для RegExp); только при
        // отсутствии replacer — string-search fallback.
        // EN: ES2021: IsRegExp(searchValue) -> flags check (must contain "g"),
        // then GetMethod(@@replace) (invoked even for RegExp); string-search
        // fallback only when replacer is absent.
        if SearchVal.IsObject then
        begin
          if IsRegExpValue(SearchVal) then
          begin
            V := TJSObject(SearchVal).Get('flags');
            if V.IsUndefined or V.IsNull then
              raise EJSThrow.Create(
                'TypeError: RegExp flags are not object-coercible', nil, 0, 0);
            if Pos('g', ToStringValue(V)) = 0 then
              raise EJSThrow.Create(
                'TypeError: replaceAll requires a global RegExp', nil, 0, 0);
          end;
          V := GetMethodValue(SearchVal, FHeap.SymbolReplace.StringValue);
          if not V.IsUndefined then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(AThis);
              CallArgs.AddValue(ReplVal);
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        S := ToStringValue(AThis);
        SearchText := ToStringValue(SearchVal);
        if not (ReplVal is TJSFunction) then
          ReplVal := FHeap.NewString(ToStringValue(ReplVal));
        if SearchText = '' then
        begin
          Res := MakeReplacement(ReplVal, S, '', 0);
          for I := 1 to Length(S) do
            Res := Res + Copy(S, I, 1) +
              MakeReplacement(ReplVal, S, '', I);
        end
        else
        begin
          Res := '';
          LastEnd := 0;
          StartPos := 0;
          while True do
          begin
            Idx := StrIndexOf(S, SearchText, StartPos);
            if Idx < 0 then
              Break;
            Res := Res + Copy(S, LastEnd + 1, Idx - LastEnd);
            Res := Res + MakeReplacement(ReplVal, S, SearchText, Idx);
            LastEnd := Idx + Length(SearchText);
            StartPos := LastEnd;
          end;
          Res := Res + Copy(S, LastEnd + 1, MaxInt);
        end;
        Result := FHeap.NewString(Res);
      end;
    // ES2020 String.prototype.matchAll: возвращает RegExp String Iterator.
    // Для RegExp требуется global; итератор работает с клоном, копируя
    // исходный lastIndex, поэтому оригинальный regexp не мутируется.
    // EN: ES2020 String.prototype.matchAll: returns a RegExp String Iterator.
    // A RegExp requires global; the iterator works on a clone copying the
    // original lastIndex, so the original regexp is not mutated.
    soMatchAll:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        if SearchVal.IsObject then
        begin
          if IsRegExpValue(SearchVal) then
          begin
            V := TJSObject(SearchVal).Get('flags');
            if V.IsUndefined or V.IsNull then
              raise EJSThrow.Create(
                'TypeError: RegExp flags are not object-coercible', nil, 0, 0);
            if Pos('g', ToStringValue(V)) = 0 then
              raise EJSThrow.Create(
                'TypeError: matchAll requires a global RegExp', nil, 0, 0);
          end;
          V := GetMethodValue(SearchVal, FHeap.SymbolMatchAll.StringValue);
          if not V.IsUndefined then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(AThis);
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        S := ToStringValue(AThis);
        if SearchVal.IsUndefined then
          SearchText := ''
        else
          SearchText := ToStringValue(SearchVal);
        R := CreateRegExp(FHeap, SearchText, 'g');
        FHeap.Register(R);
        V := R.Get(FHeap.SymbolMatchAll.StringValue);
        if not (V is TJSFunction) then
          raise EJSThrow.Create('TypeError: matchAll method is not callable',
            nil, 0, 0);
        CallArgs := TJSValueList.Create;
        try
          CallArgs.AddValue(FHeap.NewString(S));
          Result := FVM.CallScript(TJSFunction(V), R, CallArgs);
        finally
          CallArgs.Free;
        end;
      end;
    soNormalize:
      begin
        if (AArgs = nil) or (AArgs.Count = 0) or
          AArgs.ValueAt(0).IsUndefined then
          Res := 'NFC'
        else if AArgs.ValueAt(0).IsSymbol then
          raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
            nil, 0, 0)
        else
          Res := AArgs.ValueAt(0).ToString;
        if Res = 'NFC' then
          Result := FHeap.NewString(JSUnicodeNormalize(S, unfNFC))
        else if Res = 'NFD' then
          Result := FHeap.NewString(JSUnicodeNormalize(S, unfNFD))
        else if Res = 'NFKC' then
          Result := FHeap.NewString(JSUnicodeNormalize(S, unfNFKC))
        else if Res = 'NFKD' then
          Result := FHeap.NewString(JSUnicodeNormalize(S, unfNFKD))
        else
          raise EJSThrow.Create('RangeError: invalid normalization form',
            nil, 0, 0);
      end;
    // ES2015 String.prototype additions.
    soIncludes:
      begin
        if IsRegExpValue(ArgAt(AArgs, 0, FHeap.Undefined)) then
          raise EJSThrow.Create('TypeError: searchString must not be a RegExp',
            nil, 0, 0);
        if ArgAt(AArgs, 0, FHeap.Undefined).IsSymbol then
          raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
            nil, 0, 0);
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        StartPos := ToIntInRange(ArgAt(AArgs, 1, FHeap.NewNumber(0)),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if StartPos < 0 then
          StartPos := 0;
        if StartPos > Length(S) then
          StartPos := Length(S);
        Result := FHeap.NewBoolean(StrIndexOf(S, Sub, StartPos) >= 0);
      end;
    soStartsWith:
      begin
        if ArgAt(AArgs, 0, FHeap.Undefined).IsSymbol then
          raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
            nil, 0, 0);
        if IsRegExpValue(ArgAt(AArgs, 0, FHeap.Undefined)) then
          raise EJSThrow.Create('TypeError: searchString must not be a RegExp',
            nil, 0, 0);
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        StartPos := ToIntInRange(ArgAt(AArgs, 1, FHeap.NewNumber(0)),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if StartPos < 0 then
          StartPos := 0;
        if StartPos > Length(S) then
          StartPos := Length(S);
        Result := FHeap.NewBoolean(
          (Length(Sub) <= Length(S) - StartPos) and
          (Copy(S, StartPos + 1, Length(Sub)) = Sub));
      end;
    soEndsWith:
      begin
        if ArgAt(AArgs, 0, FHeap.Undefined).IsSymbol then
          raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
            nil, 0, 0);
        if IsRegExpValue(ArgAt(AArgs, 0, FHeap.Undefined)) then
          raise EJSThrow.Create('TypeError: searchString must not be a RegExp',
            nil, 0, 0);
        Sub := ArgAt(AArgs, 0, FHeap.Undefined).ToString;
        EndPos := ToIntInRange(ArgAt(AArgs, 1, FHeap.NewNumber(Length(S))),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if EndPos < 0 then
          EndPos := 0;
        if EndPos > Length(S) then
          EndPos := Length(S);
        Result := FHeap.NewBoolean(
          (Length(Sub) <= EndPos) and
          (Copy(S, EndPos - Length(Sub) + 1, Length(Sub)) = Sub));
      end;
    soRepeat:
      begin
        N := ArgAt(AArgs, 0, FHeap.Undefined).ToNumber;
        // Infinity и отрицательные значения дают RangeError даже для "".
        // EN: Infinity and negative values throw RangeError even for "".
        if IsInfinite(N) or (N < 0) then
          raise EJSThrow.Create('RangeError: invalid count value', nil, 0, 0);
        Count := ToIntValue(ArgAt(AArgs, 0, FHeap.Undefined));
        // Для конечного count пустая строка всегда даёт "".
        // EN: For a finite count the empty string always yields "".
        if S = '' then
          Exit(FHeap.NewString(''));
        if Count > 100000000 then
          raise EJSThrow.Create('RangeError: repeat count too large', nil, 0, 0);
        Res := '';
        RepeatText := S;
        while Count > 0 do
        begin
          if (Count and 1) <> 0 then
            Res := Res + RepeatText;
          Count := Count shr 1;
          if Count > 0 then
            RepeatText := RepeatText + RepeatText;
        end;
        Result := FHeap.NewString(Res);
      end;
    soCodePointAt:
      begin
        I := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined),
          -Int64(Length(S)) - 1, Int64(Length(S)) + 1);
        if (I < 0) or (I >= Length(S)) then
          Exit(FHeap.Undefined);
        CP := Ord(S[I + 1]);
        if (CP >= $D800) and (CP <= $DBFF) and (I + 1 < Length(S)) and
          (Ord(S[I + 2]) >= $DC00) and (Ord(S[I + 2]) <= $DFFF) then
          CP := $10000 + ((CP - $D800) shl 10) + (Ord(S[I + 2]) - $DC00);
        Result := FHeap.NewNumber(CP);
      end;
    soPadStart, soPadEnd:
      begin
        FillLen := ToIntInRange(ArgAt(AArgs, 0, FHeap.Undefined), 0, 100000000);
        if FillLen <= Length(S) then
          Exit(FHeap.NewString(S));
        Pad := ' ';
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
        begin
          if AArgs.ValueAt(1).IsSymbol then
            raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
              nil, 0, 0);
          Pad := AArgs.ValueAt(1).ToString;
        end;
        if Pad = '' then
          Exit(FHeap.NewString(S));
        FillLen := FillLen - Length(S);
        PadLen := Length(Pad);
        RepeatText := '';
        while Length(RepeatText) < FillLen do
          RepeatText := RepeatText + Pad;
        RepeatText := Copy(RepeatText, 1, FillLen);
        if Op = soPadStart then
          Result := FHeap.NewString(RepeatText + S)
        else
          Result := FHeap.NewString(S + RepeatText);
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

function TJSStdlib.StringConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
  Proto: TJSObject;
  Obj: TJSStringObject;
  I: Integer;
begin
  if AArgs.Count = 0 then
    S := ''
  else if AArgs.ValueAt(0).IsSymbol then
  begin
    if FHeap.NativeConstructing then
      raise EJSThrow.Create('TypeError: cannot convert Symbol to string', nil,
        0, 0);
    Result := FHeap.NewString('Symbol(' +
      AArgs.ValueAt(0).SymbolDescription + ')');
    Exit;
  end
  else
    S := ToStringValue(AArgs.ValueAt(0));
  if FHeap.NativeConstructing then
  begin
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      FHeap.StringPrototype);
    if Proto = FHeap.StringPrototype then
      Result := FHeap.NewStringObject(S)
    else
    begin
      Obj := TJSStringObject.Create(FHeap, Proto, S);
      FHeap.Register(Obj);
      Obj.DefineDataProperty('length', FHeap.NewNumber(Length(S)), False,
        False, False);
      for I := 1 to Length(S) do
        Obj.DefineDataProperty(IntToStr(I - 1),
          FHeap.NewString(Copy(S, I, 1)), False, True, False);
      Result := Obj;
    end;
  end
  else
    Result := FHeap.NewString(S);
end;

function TJSStdlib.StringFromCharCode(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  S: UnicodeString;
begin
  S := '';
  for I := 0 to AArgs.Count - 1 do
    S := S + WideChar(Trunc(AArgs.ValueAt(I).ToNumber) and $FFFF);
  Result := FHeap.NewString(S);
end;

// String.raw(template, ...subs): ES2015 tagged-template helper.
// EN: String.raw(template, ...subs): ES2015 tagged-template helper.
function TJSStdlib.StringFromRaw(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Template, RawObj: TJSObject;
  Raw: TJSValue;
  Len, I: Int64;
  S: UnicodeString;
begin
  if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined or
    AArgs.ValueAt(0).IsNull then
    raise EJSThrow.Create('TypeError: String.raw requires a template object',
      nil, 0, 0);
  Template := ToObjectValue(AArgs.ValueAt(0));
  Raw := Template.Get('raw');
  if not Raw.IsObject then
    raise EJSThrow.Create('TypeError: String.raw template.raw is not an object',
      nil, 0, 0);
  RawObj := TJSObject(Raw);
  Len := ArrayLikeLength(RawObj);
  S := '';
  for I := 0 to Len - 1 do
  begin
    if RawObj.Get(IntToStr(I)).IsSymbol then
      raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
        nil, 0, 0);
    S := S + RawObj.Get(IntToStr(I)).ToString;
    if (I + 1 < Len) and (I + 1 < AArgs.Count) then
    begin
      if AArgs.ValueAt(I + 1).IsSymbol then
        raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
          nil, 0, 0);
      S := S + AArgs.ValueAt(I + 1).ToString;
    end;
  end;
  Result := FHeap.NewString(S);
end;

// ES2015 String.fromCodePoint: code points -> UTF-16 строка.
// EN: ES2015 String.fromCodePoint: code points -> UTF-16 string.
function TJSStdlib.StringFromCodePoint(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I, N: Integer;
  D: Double;
  Res: UnicodeString;
  CP: LongWord;
begin
  Res := '';
  for I := 0 to AArgs.Count - 1 do
  begin
    D := AArgs.ValueAt(I).ToNumber;
    if IsNaN(D) or IsInfinite(D) or (D <> Floor(D)) or (D < 0) or
      (D > 1114111) then
      raise EJSThrow.Create('RangeError: invalid code point', nil, 0, 0);
    CP := LongWord(Trunc(D));
    if CP <= $FFFF then
      Res := Res + WideChar(CP)
    else
    begin
      Dec(CP, $10000);
      Res := Res + WideChar($D800 + (CP shr 10));
      Res := Res + WideChar($DC00 + (CP and $3FF));
    end;
  end;
  Result := FHeap.NewString(Res);
end;


// Symbol.prototype.toString/valueOf/description.
// EN: Symbol.prototype.toString/valueOf/description.
function TJSStdlib.SymbolProtoCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TSymbolProtoOp;
  Sym: TJSValue;
begin
  Op := TSymbolProtoOp(PtrInt(AUserData));
  if AThis.IsSymbol then
    Sym := AThis
  else if AThis is TJSymbolObject then
    Sym := TJSymbolObject(AThis).Value
  else
    raise EJSThrow.Create('TypeError: Symbol.prototype method on non-symbol',
      nil, 0, 0);
  case Op of
    spoToString:
      Result := FHeap.NewString('Symbol(' + Sym.SymbolDescription + ')');
    spoValueOf:
      Result := Sym;
    spoDescription:
      if Sym.HasSymbolDescription then
        Result := FHeap.NewString(Sym.SymbolDescription)
      else
        Result := FHeap.Undefined;
    spoToPrimitive:
      Result := Sym;
  else
    Result := FHeap.Undefined;
  end;
end;

// Symbol.for / Symbol.keyFor.
// EN: Symbol.for / Symbol.keyFor.
function TJSStdlib.SymbolStaticCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TSymbolStaticOp;
  Name: UnicodeString;
  Sym: TJSValue;
begin
  Op := TSymbolStaticOp(PtrInt(AUserData));
  case Op of
    ssoFor:
      begin
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
          Name := 'undefined'
        else
        begin
          if AArgs.ValueAt(0).IsSymbol then
            raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
              nil, 0, 0);
          Name := AArgs.ValueAt(0).ToString;
        end;
        Result := FHeap.SymbolFor(Name);
      end;
    ssoKeyFor:
      begin
        if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsSymbol) then
          raise EJSThrow.Create('TypeError: Symbol.keyFor requires a symbol',
            nil, 0, 0);
        Sym := AArgs.ValueAt(0);
        Name := FHeap.GlobalSymbolName(Sym);
        if Name <> '' then
          Result := FHeap.NewString(Name)
        else if Sym.SymbolDescription <> '' then
          // Непустое описание, но не найдено в реестре -> локальный Symbol.
          // EN: Non-empty description absent from the registry -> local Symbol.
          Result := FHeap.Undefined
        else
        begin
          // Пустое описание неоднозначно: Symbol.for("") тоже имеет имя ''.
          // Сравниваем identity с реестровым символом для пустого описания.
          // EN: Empty description is ambiguous: Symbol.for("") is also named ''.
          // Compare identity with the registry symbol for the empty description.
          if FHeap.SymbolFor('') = Sym then
            Result := FHeap.NewString('')
          else
            Result := FHeap.Undefined;
        end;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

// Number.isFinite/isNaN/isInteger/isSafeInteger: без приведения типов.
// EN: Number.isFinite/isNaN/isInteger/isSafeInteger: no type coercion.
function TJSStdlib.NumberStaticCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TNumberStaticOp;
  V: TJSValue;
  N: Double;
begin
  Op := TNumberStaticOp(PtrInt(AUserData));
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  case Op of
    nsoIsFinite:
      begin
        N := 0;
        if V.IsNumber then
          N := V.NumberValue;
        Result := FHeap.NewBoolean(V.IsNumber and (not IsNaN(N)) and
          (not IsInfinite(N)));
      end;
    nsoIsNaN:
      begin
        N := 0;
        if V.IsNumber then
          N := V.NumberValue;
        Result := FHeap.NewBoolean(V.IsNumber and IsNaN(N));
      end;
    nsoIsInteger:
      begin
        N := 0;
        if V.IsNumber then
          N := V.NumberValue;
        Result := FHeap.NewBoolean(V.IsNumber and (not IsNaN(N)) and
          (not IsInfinite(N)) and (Int(N) = N));
      end;
    nsoIsSafeInteger:
      begin
        N := 0;
        if V.IsNumber then
          N := V.NumberValue;
        Result := FHeap.NewBoolean(V.IsNumber and (not IsNaN(N)) and
          (not IsInfinite(N)) and (Int(N) = N) and (Abs(N) <= 9007199254740991.0));
      end;
  else
    Result := FHeap.FalseValue;
  end;
end;

// Собирает descriptor-объект для одного собственного свойства.
// EN: Builds a descriptor object for one own property.
function TJSStdlib.BuildDescriptorObject(AObject: TJSObject;
  P: TJSProperty): TJSObject;
begin
  Result := FHeap.NewObject(FHeap.ObjectPrototype);
  if P.Kind = jpkData then
  begin
    Result.DefineDataProperty('value', P.Value, True, True, True);
    Result.DefineDataProperty('writable', FHeap.NewBoolean(P.Writable),
      True, True, True);
  end
  else
  begin
    if P.Getter <> nil then
      Result.DefineDataProperty('get', P.Getter, True, True, True)
    else
      Result.DefineDataProperty('get', FHeap.Undefined, True, True, True);
    if P.Setter <> nil then
      Result.DefineDataProperty('set', P.Setter, True, True, True)
    else
      Result.DefineDataProperty('set', FHeap.Undefined, True, True, True);
  end;
  Result.DefineDataProperty('enumerable', FHeap.NewBoolean(P.Enumerable),
    True, True, True);
  Result.DefineDataProperty('configurable', FHeap.NewBoolean(P.Configurable),
    True, True, True);
end;

// Object.is/assign/setPrototypeOf/getOwnPropertySymbols/values/entries/
// getOwnPropertyDescriptors (ES2015–ES2017).
// EN: Object.is/assign/setPrototypeOf/getOwnPropertySymbols/values/entries/
// EN: getOwnPropertyDescriptors (ES2015–ES2017).
function TJSStdlib.ObjectStaticCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TObjectStaticOp;
  Target, Src, Obj, Desc, ResultObj, ProtoObj: TJSObject;
  P: TJSProperty;
  I, J, Pass: Integer;
  V: TJSValue;
  Arr: TJSArray;
  Pair: TJSArray;
  GroupArr: TJSArray;
  Key: UnicodeString;
  Count, Index: Int64;
  Names: TJSStringList;
  PM: TJSPropertyMap;
  Iter, Entry, KeyVal, Callback, GroupVal: TJSValue;
  CallArgs: TJSValueList;
  Done: Boolean;
begin
  Op := TObjectStaticOp(PtrInt(AUserData));
  case Op of
    osoIs:
      Result := FHeap.NewBoolean(JSSameValue(
        ArgAt(AArgs, 0, FHeap.Undefined),
        ArgAt(AArgs, 1, FHeap.Undefined)));
    osoAssign:
      begin
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined or
          AArgs.ValueAt(0).IsNull then
          raise EJSThrow.Create('TypeError: Object.assign target is null/undefined',
            nil, 0, 0);
        Target := ToObjectValue(AArgs.ValueAt(0));
        for J := 1 to AArgs.Count - 1 do
        begin
          if AArgs.ValueAt(J).IsUndefined or AArgs.ValueAt(J).IsNull then
            Continue;
          Src := ToObjectValue(AArgs.ValueAt(J));
          // Object.assign: [[OwnPropertyKeys]], затем для каждого ключа
          // [[GetOwnProperty]] и [[Get]]. Через CollectOwnKeys список ключей
          // берётся без лишнего чтения дескрипторов, а GetOwnProperty ловит
          // ошибки proxy-ловушки в правильном порядке.
          // EN: Object.assign: [[OwnPropertyKeys]], then [[GetOwnProperty]] and
          // EN: [[Get]] for each key. CollectOwnKeys obtains the key list
          // EN: without extra descriptor reads; GetOwnProperty surfaces proxy
          // EN: trap errors in the correct order.
          Names := TJSStringList.Create;
          try
            Src.CollectOwnKeys(Names);
            for I := 0 to Names.Count - 1 do
            begin
              Key := Names.NameAt(I);
              P := Src.GetOwnProperty(Key);
              if (P = nil) or (not P.Enumerable) then
                Continue;
              V := Src.Get(Key);
              Target.Put(Key, V, True);
            end;
          finally
            Names.Free;
          end;
        end;
        Result := Target;
      end;
    osoSetPrototypeOf:
      begin
        // ES2015 19.1.2.18: RequireObjectCoercible(O); для примитива O
        // возвращается как есть, но proto обязан быть object/null.
        // EN: ES2015 19.1.2.18: RequireObjectCoercible(O); a primitive O is
        // EN: returned as is, but proto must be object/null.
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined or
          AArgs.ValueAt(0).IsNull then
          raise EJSThrow.Create(
            'TypeError: Object.setPrototypeOf target is null/undefined',
            nil, 0, 0);
        V := AArgs.ValueAt(0);
        if (AArgs.Count < 2) or AArgs.ValueAt(1).IsUndefined then
          raise EJSThrow.Create('TypeError: prototype must be an object or null',
            nil, 0, 0)
        else if AArgs.ValueAt(1).IsNull then
          ProtoObj := nil
        else if AArgs.ValueAt(1).IsObject then
          ProtoObj := TJSObject(AArgs.ValueAt(1))
        else
          raise EJSThrow.Create('TypeError: prototype must be an object or null',
            nil, 0, 0);
        if not V.IsObject then
          Result := V
        else
        begin
          Target := TJSObject(V);
          Target.Prototype := ProtoObj;
          Result := Target;
        end;
      end;
    osoGetOwnPropertySymbols:
      begin
        Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
        Arr := FHeap.NewArray(FHeap.ArrayPrototype);
        Count := 0;
        Names := TJSStringList.Create;
        try
          Obj.CollectOwnKeys(Names);
          for I := 0 to Names.Count - 1 do
          begin
            Key := Names.NameAt(I);
            if JSIsSymbolKey(Key) then
            begin
              V := FHeap.SymbolByKey(Key);
              if V <> nil then
              begin
                AddArrayResult(Arr, Count, V);
                Inc(Count);
              end;
            end;
          end;
        finally
          Names.Free;
        end;
        Result := Arr;
      end;
    osoValues, osoEntries:
      begin
        Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
        Arr := FHeap.NewArray(FHeap.ArrayPrototype);
        Count := 0;
        // Сначала фиксируем список ключей: getter может удалить ещё не
        // прочитанное свойство, и обычный for по изменяемой карте выходил
        // за границы или пропускал элементы.
        // EN: Snapshot the key list first: a getter may delete a not-yet-read
        // EN: property; iterating the mutable map directly went out of bounds.
        Names := TJSStringList.Create;
        try
          Obj.CollectOwnKeys(Names);
          for J := 0 to Names.Count - 1 do
          begin
            Key := Names.NameAt(J);
            if JSIsSymbolKey(Key) then
              Continue;
            // Ключ мог быть удалён getter-ом предыдущего свойства: проверяем
            // дескриптор заново на момент обработки; для proxy это ровно один
            // getOwnPropertyDescriptor на ключ.
            // EN: The key may have been deleted by a previous getter: re-check
            // EN: the descriptor at processing time; for a proxy this is exactly
            // EN: one getOwnPropertyDescriptor per key.
            P := Obj.GetOwnProperty(Key);
            if (P = nil) or (not P.Enumerable) then
              Continue;
            if Op = osoValues then
              AddArrayResult(Arr, Count, Obj.Get(Key))
            else
            begin
              V := Obj.Get(Key);
              Pair := FHeap.NewArray(FHeap.ArrayPrototype);
              Pair.Put('0', FHeap.NewString(Key), False);
              Pair.Put('1', V, False);
              Pair.SetLengthValue(FHeap.NewNumber(2));
              AddArrayResult(Arr, Count, Pair);
            end;
            Inc(Count);
          end;
        finally
          Names.Free;
        end;
        Result := Arr;
      end;
    osoGetOwnPropertyDescriptors:
      begin
        Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
        ResultObj := FHeap.NewObject(FHeap.ObjectPrototype);
        if (Obj is TJSArray) and Obj.IsArrayObject then
        begin
          Desc := FHeap.NewObject(FHeap.ObjectPrototype);
          Desc.DefineDataProperty('value',
            FHeap.NewNumber(TJSArray(Obj).LengthValue), True, True, True);
          Desc.DefineDataProperty('writable',
            FHeap.NewBoolean(TJSArray(Obj).LengthWritable), True, True, True);
          Desc.DefineDataProperty('enumerable', FHeap.FalseValue, True, True, True);
          Desc.DefineDataProperty('configurable', FHeap.FalseValue, True, True, True);
          ResultObj.DefineDataProperty('length', Desc, True, True, True);
        end;
        Names := TJSStringList.Create;
        try
          Obj.CollectOwnKeys(Names);
          for J := 0 to Names.Count - 1 do
          begin
            Key := Names.NameAt(J);
            if (Obj is TJSArray) and Obj.IsArrayObject and
              (Key = 'length') then
              Continue;
            P := Obj.GetOwnProperty(Key);
            if P = nil then
              Continue;
            Desc := BuildDescriptorObject(Obj, P);
            ResultObj.DefineDataProperty(Key, Desc, True, True, True);
          end;
        finally
          Names.Free;
        end;
        Result := ResultObj;
      end;
    // ES2019 Object.fromEntries: iterable из [key, value] -> data-свойства.
    // EN: ES2019 Object.fromEntries: iterable of [key, value] -> data properties.
    osoFromEntries:
      begin
        ResultObj := FHeap.NewObject(FHeap.ObjectPrototype);
        Iter := FVM.GetIteratorValue(ArgAt(AArgs, 0, FHeap.Undefined));
        Done := False;
        while not Done do
        begin
          Entry := FVM.IteratorStepValue(Iter, Done);
          if Done then
            Break;
          if not Entry.IsObject then
          begin
            Self.CloseIteratorOnThrow(Iter);
            raise EJSThrow.Create(
              'TypeError: Object.fromEntries entry is not an object',
              nil, 0, 0);
          end;
          try
            KeyVal := TJSObject(Entry).Get('0');
            V := TJSObject(Entry).Get('1');
            if not ResultObj.DefineDataProperty(KeyVal.PropertyKey, V,
              True, True, True) then
              raise EJSThrow.Create(
                'TypeError: Object.fromEntries property definition failed',
                nil, 0, 0);
          except
            on E: EJSThrow do
            begin
              Self.CloseIteratorOnThrow(Iter);
              raise;
            end;
          end;
        end;
        Result := ResultObj;
      end;
    // ES2022 Object.hasOwn: ToObject(O) и только собственное свойство.
    // EN: ES2022 Object.hasOwn: ToObject(O) and own property only.
    osoHasOwn:
      begin
        Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
        Result := FHeap.NewBoolean(Obj.GetOwnProperty(
          ArgAt(AArgs, 1, FHeap.Undefined).PropertyKey) <> nil);
      end;
    // ES2024 Object.groupBy: null-prototype объект, ключи -> массивы элементов.
    // EN: ES2024 Object.groupBy: null-prototype object, keys -> arrays of items.
    osoGroupBy:
      begin
        Callback := ArgAt(AArgs, 1, FHeap.Undefined);
        if not (Callback is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        ResultObj := FHeap.NewObject(nil);
        Iter := FVM.GetIteratorValue(ArgAt(AArgs, 0, FHeap.Undefined));
        Index := 0;
        Done := False;
        try
          while not Done do
          begin
            V := FVM.IteratorStepValue(Iter, Done);
            if Done then
              Break;
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(V);
              CallArgs.AddValue(FHeap.NewNumber(Index));
              KeyVal := FVM.CallScript(TJSFunction(Callback), FHeap.Undefined,
                CallArgs);
            finally
              CallArgs.Free;
            end;
            Key := KeyVal.PropertyKey;
            GroupVal := ResultObj.Get(Key);
            if GroupVal.IsObject and (GroupVal is TJSArray) then
              GroupArr := TJSArray(GroupVal)
            else
            begin
              GroupArr := FHeap.NewArray(FHeap.ArrayPrototype);
              ResultObj.DefineDataProperty(Key, GroupArr, True, True, True);
            end;
            GroupArr.Put(IntToStr(GroupArr.LengthValue), V, False);
            Inc(Index);
          end;
        except
          on E: EJSThrow do
          begin
            // Исходная ошибка важнее ошибки закрытия итератора.
            // EN: The original error wins over an iterator-close failure.
            try
              FVM.IteratorCloseValue(Iter);
            except
              on E2: EJSThrow do ;
            end;
            raise;
          end;
        end;
        Result := ResultObj;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

// Array.from / Array.of (ES2015).
// EN: Array.from / Array.of (ES2015).
function TJSStdlib.ArrayStaticCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TArrayStaticOp;
  Items, Iter, V, MapFn, ThisArg, Mapped: TJSValue;
  Method, NextMethod, IterResult: TJSValue;
  Arr: TJSArray;
  AObj, Obj: TJSObject;
  Len, I: Int64;
  Done: Boolean;
  CallArgs, CtorArgs: TJSValueList;
  IsCtor: Boolean;
  N, D: Double;

  // CreateDataPropertyOrThrow для результата: игнорирует prototype setter-ы
  // (как спецификация) и учитывает экзотическую длину Array.
  // EN: CreateDataPropertyOrThrow for the result: ignores prototype setters
  // EN: (per spec) and maintains the exotic Array length.
  procedure StoreElement(AObject: TJSObject; AIndex: Int64;
    AValue: TJSValue);
  var
    Existing: TJSProperty;
    Key: UnicodeString;
  begin
    Key := IntToStr(AIndex);
    // CreateDataProperty всегда просит configurable:true, поэтому
    // существующее non-configurable свойство делает операцию неуспешной.
    // EN: CreateDataProperty always requests configurable:true, so an existing
    // EN: non-configurable property makes the operation fail.
    Existing := AObject.GetOwnProperty(Key);
    if (Existing <> nil) and (not Existing.Configurable) then
      raise EJSThrow.Create('TypeError: cannot define array element', nil, 0, 0);
    if not AObject.DefineDataProperty(Key, AValue, True, True, True) then
      raise EJSThrow.Create('TypeError: cannot define array element', nil, 0, 0);
    if (AObject is TJSArray) and AObject.IsArrayObject and
      (AIndex >= TJSArray(AObject).LengthValue) then
      TJSArray(AObject).SetLengthValue(FHeap.NewNumber(AIndex + 1));
  end;

  function ConstructResult(const ACtor: TJSValue;
    AArgsList: TJSValueList): TJSObject;
  begin
    Result := TJSObject(FVM.ConstructScriptFunction(TJSFunction(ACtor),
      AArgsList));
  end;

  procedure InitResult(ACount: Int64; const ACtorArgs: TJSValueList);
  begin
    if IsCtor then
      AObj := ConstructResult(AThis, ACtorArgs)
    else
    begin
      Arr := FHeap.NewArray(FHeap.ArrayPrototype);
      Arr.SetLengthValue(FHeap.NewNumber(ACount));
      AObj := Arr;
    end;
  end;

begin
  Op := TArrayStaticOp(PtrInt(AUserData));
  CtorArgs := nil;
  try
    IsCtor := (AThis is TJSFunction) and TJSFunction(AThis).IsConstructor and
      (not TJSFunction(AThis).IsArrow) and (not TJSFunction(AThis).IsMethod);
    if Op = asoOf then
    begin
      Len := AArgs.Count;
      CtorArgs := TJSValueList.Create;
      CtorArgs.AddValue(FHeap.NewNumber(Len));
      InitResult(0, CtorArgs);
      for I := 0 to Len - 1 do
        StoreElement(AObj, I, AArgs.ValueAt(I));
      AObj.Put('length', FHeap.NewNumber(Len), True);
      Exit(AObj);
    end;

    Items := ArgAt(AArgs, 0, FHeap.Undefined);
    if Items.IsUndefined or Items.IsNull then
      raise EJSThrow.Create(
        'TypeError: Array.from requires an array-like or iterable', nil, 0, 0);
    MapFn := ArgAt(AArgs, 1, FHeap.Undefined);
    if (not MapFn.IsUndefined) and (not (MapFn is TJSFunction)) then
      raise EJSThrow.Create('TypeError: Array.from mapFn is not a function',
        nil, 0, 0);
    ThisArg := ArgAt(AArgs, 2, FHeap.Undefined);
    // GetMethod(items, @@iterator): Symbol.iterator читается ровно один раз;
    // null/undefined означает array-like путь, не-callable — TypeError.
    // Strings are iterable too via String.prototype[Symbol.iterator].
    // EN: GetMethod(items, @@iterator): Symbol.iterator is read exactly once;
    // EN: null/undefined selects the array-like path, non-callable throws.
    Method := GetValueProperty(Items, FHeap.SymbolIterator.StringValue);
    if not (Method.IsUndefined or Method.IsNull) then
    begin
      if not (Method is TJSFunction) then
        raise EJSThrow.Create('TypeError: value is not iterable', nil, 0, 0);
      CtorArgs := TJSValueList.Create;
      InitResult(0, CtorArgs);
      Iter := FVM.CallScript(TJSFunction(Method), Items, nil);
      if not Iter.IsObject then
        raise EJSThrow.Create('TypeError: iterator is not object', nil, 0, 0);
      NextMethod := TJSObject(Iter).Get('next');
      if not (NextMethod is TJSFunction) then
        raise EJSThrow.Create('TypeError: iterator.next is not a function',
          nil, 0, 0);
      I := 0;
      while True do
      begin
        IterResult := FVM.CallScript(TJSFunction(NextMethod), Iter, nil);
        if not IterResult.IsObject then
          raise EJSThrow.Create('TypeError: iterator result is not object',
            nil, 0, 0);
        Done := TJSObject(IterResult).Get('done').ToBoolean;
        if Done then
          Break;
        V := TJSObject(IterResult).Get('value');
        try
          if not MapFn.IsUndefined then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(V);
              CallArgs.AddValue(FHeap.NewNumber(I));
              Mapped := FVM.CallScript(TJSFunction(MapFn), ThisArg, CallArgs);
            finally
              CallArgs.Free;
            end;
            StoreElement(AObj, I, Mapped);
          end
          else
            StoreElement(AObj, I, V);
        except
          on E: EJSThrow do
          begin
            // Array.from: abrupt completion при mapFn/создании элемента
            // закрывает исходный iterator; ошибка из return() не важнее.
            // EN: Array.from: abrupt completion in mapFn/element creation closes
            // EN: the source iterator; a return() error does not mask it.
            try
              FVM.IteratorCloseValue(Iter);
            except
              on E2: EJSThrow do ;
            end;
            raise;
          end;
        end;
        Inc(I);
      end;
      AObj.Put('length', FHeap.NewNumber(I), True);
      Exit(AObj);
    end;

    Obj := ToObjectValue(Items);
    // Array.from использует ES2015 ToLength (а не ES5 ToUint32): огромные
    // length сохраняются, но ArrayCreate отклоняет > 2^32-1. RTL Floor
    // возвращает 32-битный Integer, поэтому берём ESFloor.
    // EN: Array.from uses ES2015 ToLength (not ES5 ToUint32): huge lengths are
    // EN: preserved, but ArrayCreate rejects > 2^32-1. RTL Floor returns a
    // EN: 32-bit Integer, hence ESFloor.
    N := Obj.Get('length').ToNumber;
    if IsNaN(N) or (N <= 0) then
      Len := 0
    else if IsInfinite(N) then
      Len := 9007199254740991
    else
    begin
      D := ESFloor(N);
      if D > 9007199254740991.0 then
        D := 9007199254740991.0;
      Len := Int64(Trunc(D));
    end;
    if Len > 4294967295 then
      raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
    CtorArgs := TJSValueList.Create;
    CtorArgs.AddValue(FHeap.NewNumber(Len));
    InitResult(Len, CtorArgs);
    for I := 0 to Len - 1 do
    begin
      V := Obj.Get(IntToStr(I));
      if not MapFn.IsUndefined then
      begin
        CallArgs := TJSValueList.Create;
        try
          CallArgs.AddValue(V);
          CallArgs.AddValue(FHeap.NewNumber(I));
          Mapped := FVM.CallScript(TJSFunction(MapFn), ThisArg, CallArgs);
        finally
          CallArgs.Free;
        end;
        StoreElement(AObj, I, Mapped);
      end
      else
        StoreElement(AObj, I, V);
    end;
    // Array.from array-like path: Set(A, "length", len, true) как в iterable
    // ветке; без этого у результата-конструктора length оставался undefined.
    // EN: Array.from array-like path: Set(A, "length", len, true) like the
    // iterable branch; without it a constructor result had length undefined.
    AObj.Put('length', FHeap.NewNumber(Len), True);
    Result := AObj;
  finally
    CtorArgs.Free;
  end;
end;

procedure TJSStdlib.ArrayFromAsyncAttach(AState: TJSArrayFromAsyncState;
  const APromise: TJSValue; AStage: Integer);
var
  OnFulfilled, OnRejected: TJSFunction;
begin
  AState.Stage := AStage;
  AState.AwaitPromise := APromise;
  OnFulfilled := FHeap.NewNativeFunction('', 1, @ArrayFromAsyncFulfilled,
    AState);
  OnFulfilled.DefineDataProperty('@@async', AState, False, False, False);
  OnRejected := FHeap.NewNativeFunction('', 1, @ArrayFromAsyncRejected,
    AState);
  OnRejected.DefineDataProperty('@@async', AState, False, False, False);
  FVM.AsyncHost.AsyncThen(APromise, OnFulfilled, OnRejected);
end;

procedure TJSStdlib.StoreArrayFromAsync(AObject: TJSObject;
  AIndex: Int64; const AValue: TJSValue);
var
  Existing: TJSProperty;
  Key: UnicodeString;
begin
  Key := IntToStr(AIndex);
  Existing := AObject.GetOwnProperty(Key);
  if (Existing <> nil) and (not Existing.Configurable) then
    raise EJSThrow.Create('TypeError: cannot define array element', nil, 0, 0);
  if not AObject.DefineDataProperty(Key, AValue, True, True, True) then
    raise EJSThrow.Create('TypeError: cannot define array element', nil, 0, 0);
  if (AObject is TJSArray) and AObject.IsArrayObject and
    (AIndex >= TJSArray(AObject).LengthValue) then
    TJSArray(AObject).SetLengthValue(FHeap.NewNumber(AIndex + 1));
end;

procedure TJSStdlib.SettleArrayFromAsync(AState: TJSArrayFromAsyncState;
  const AValue: TJSValue; ARejected: Boolean);
begin
  if AState.Done then
    Exit;
  AState.Done := True;
  AState.Closing := False;
  AState.AwaitPromise := nil;
  FVM.AsyncHost.AsyncSettle(AState.ResultPromise, AValue, ARejected);
end;

// Завершает Array.fromAsync: выставляет length результата (Set с throw=true,
// как в спеке) и выполняет result promise; ошибка Set отклоняет promise.
// EN: Finishes Array.fromAsync: sets the result length (Set with throw=true as
// in the spec) and settles the result promise; a Set failure rejects it.
procedure TJSStdlib.CompleteArrayFromAsync(AState: TJSArrayFromAsyncState);
var
  Len: Int64;
begin
  if AState.Done or AState.Closing then
    Exit;
  if AState.ResultArray <> nil then
  begin
    if AState.IsArrayLike then
      Len := AState.Length
    else
      Len := AState.Index;
    try
      AState.ResultArray.Put('length', FHeap.NewNumber(Len), True);
    except
      on E: EJSThrow do
      begin
        FailArrayFromAsync(AState, ErrorValueOf(E), False);
        Exit;
      end;
    end;
  end;
  SettleArrayFromAsync(AState, AState.ResultArray, False);
end;

// Отклоняет Array.fromAsync; при ACloseIterator итератор закрывается
// асинхронно (AsyncIteratorClose await-ит return), исходная ошибка
// сохраняется после завершения закрытия.
// EN: Rejects Array.fromAsync; with ACloseIterator the iterator is closed
// asynchronously (AsyncIteratorClose awaits return), preserving the original
// error after the close completes.
procedure TJSStdlib.FailArrayFromAsync(AState: TJSArrayFromAsyncState;
  const AError: TJSValue; ACloseIterator: Boolean);
var
  CP: TJSValue;
begin
  if AState.Done or AState.Closing then
    Exit;
  if ACloseIterator and (not AState.IsArrayLike) and
    (AState.Iterator <> nil) and AState.Iterator.IsObject then
  begin
    AState.Closing := True;
    AState.PendingError := AError;
    CP := AsyncIteratorClosePromise(AState.Iterator, AError, True, False);
    ArrayFromAsyncAttach(AState, CP, 4);
    Exit;
  end;
  SettleArrayFromAsync(AState, AError, True);
end;

procedure TJSStdlib.StartArrayFromAsync(AState: TJSArrayFromAsyncState);
var
  V, P, R, SyncRes: TJSValue;
  Done: Boolean;
  Args: TJSValueList;
begin
  if AState.Done or AState.Closing then
    Exit;
  try
    if AState.IsArrayLike then
    begin
      if AState.Index >= AState.Length then
      begin
        CompleteArrayFromAsync(AState);
        Exit;
      end;
      V := TJSObject(AState.Source).Get(IntToStr(AState.Index));
      AState.Current := V;
      try
        P := FVM.AsyncHost.AsyncResolveValue(V);
      except
        on E: EJSThrow do
        begin
          FailArrayFromAsync(AState, ErrorValueOf(E), False);
          Exit;
        end;
      end;
      ArrayFromAsyncAttach(AState, P, 1);
      Exit;
    end;
    if AState.IsSyncIterator then
    begin
      if not (AState.IteratorNext is TJSFunction) then
        raise EJSThrow.Create('TypeError: iterator.next is not a function', nil,
          0, 0);
      SyncRes := FVM.CallScript(TJSFunction(AState.IteratorNext), AState.Iterator,
        nil);
      if not SyncRes.IsObject then
        raise EJSThrow.Create('TypeError: iterator result is not an object',
          nil, 0, 0);
      Done := TJSObject(SyncRes).Get('done').ToBoolean;
      V := TJSObject(SyncRes).Get('value');
      AState.NextDone := Done;
      AState.Current := V;
      try
        P := FVM.AsyncHost.AsyncResolveValue(V);
      except
        on E: EJSThrow do
        begin
          FailArrayFromAsync(AState, ErrorValueOf(E), not Done);
          Exit;
        end;
      end;
      ArrayFromAsyncAttach(AState, P, 3);
      Exit;
    end;
    CallCachedAsyncIteratorMethod(AState.Iterator, AState.IteratorNext,
      FHeap.Undefined, False, P);
    ArrayFromAsyncAttach(AState, P, 0);
  except
    on E: EJSThrow do
      FailArrayFromAsync(AState, ErrorValueOf(E), False);
  end;
end;

function TJSStdlib.ArrayFromAsyncFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSArrayFromAsyncState;
  V, R, P: TJSValue;
  Done: Boolean;
  Args: TJSValueList;
begin
  State := TJSArrayFromAsyncState(AUserData);
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  Result := FHeap.Undefined;
  if State.Done then
    Exit;
  try
    case State.Stage of
      0: // direct async iterator next() result
        begin
          try
            if not V.IsObject then
              raise EJSThrow.Create(
                'TypeError: async iterator result is not an object', nil, 0, 0);
            Done := TJSObject(V).Get('done').ToBoolean;
            if not Done then
              State.Current := TJSObject(V).Get('value');
          except
            on E: EJSThrow do
            begin
              FailArrayFromAsync(State, ErrorValueOf(E), False);
              Exit;
            end;
          end;
          if Done then
          begin
            CompleteArrayFromAsync(State);
            Exit;
          end;
          if not State.MapFn.IsUndefined then
          begin
            Args := TJSValueList.Create;
            try
              Args.AddValue(State.Current);
              Args.AddValue(FHeap.NewNumber(State.Index));
              try
                R := FVM.CallScript(TJSFunction(State.MapFn),
                  MapFnThisArg(State.MapFn, State.ThisArg), Args);
              except
                on E: EJSThrow do
                begin
                  FailArrayFromAsync(State, ErrorValueOf(E), True);
                  Exit;
                end;
              end;
            finally
              Args.Free;
            end;
            try
              P := FVM.AsyncHost.AsyncResolveValue(R);
            except
              on E: EJSThrow do
              begin
                FailArrayFromAsync(State, ErrorValueOf(E), True);
                Exit;
              end;
            end;
            ArrayFromAsyncAttach(State, P, 2);
          end
          else
          begin
            try
              StoreArrayFromAsync(State.ResultArray, State.Index,
                State.Current);
            except
              on E: EJSThrow do
              begin
                FailArrayFromAsync(State, ErrorValueOf(E), True);
                Exit;
              end;
            end;
            Inc(State.Index);
            StartArrayFromAsync(State);
          end;
        end;
      1: // array-like awaited element value
        begin
          if not State.MapFn.IsUndefined then
          begin
            Args := TJSValueList.Create;
            try
              Args.AddValue(V);
              Args.AddValue(FHeap.NewNumber(State.Index));
              try
                R := FVM.CallScript(TJSFunction(State.MapFn),
                  MapFnThisArg(State.MapFn, State.ThisArg), Args);
              except
                on E: EJSThrow do
                begin
                  FailArrayFromAsync(State, ErrorValueOf(E), False);
                  Exit;
                end;
              end;
            finally
              Args.Free;
            end;
            try
              P := FVM.AsyncHost.AsyncResolveValue(R);
            except
              on E: EJSThrow do
              begin
                FailArrayFromAsync(State, ErrorValueOf(E), False);
                Exit;
              end;
            end;
            ArrayFromAsyncAttach(State, P, 2);
          end
          else
          begin
            try
              StoreArrayFromAsync(State.ResultArray, State.Index, V);
            except
              on E: EJSThrow do
              begin
                FailArrayFromAsync(State, ErrorValueOf(E), False);
                Exit;
              end;
            end;
            Inc(State.Index);
            StartArrayFromAsync(State);
          end;
        end;
      2: // awaited mapfn result
        begin
          try
            StoreArrayFromAsync(State.ResultArray, State.Index, V);
          except
            on E: EJSThrow do
            begin
              FailArrayFromAsync(State, ErrorValueOf(E),
                not State.IsArrayLike);
              Exit;
            end;
          end;
          Inc(State.Index);
          StartArrayFromAsync(State);
        end;
      3: // sync-iterator result value awaited once
        begin
          if State.NextDone then
          begin
            CompleteArrayFromAsync(State);
            Exit;
          end;
          if not State.MapFn.IsUndefined then
          begin
            Args := TJSValueList.Create;
            try
              Args.AddValue(V);
              Args.AddValue(FHeap.NewNumber(State.Index));
              try
                R := FVM.CallScript(TJSFunction(State.MapFn),
                  MapFnThisArg(State.MapFn, State.ThisArg), Args);
              except
                on E: EJSThrow do
                begin
                  FailArrayFromAsync(State, ErrorValueOf(E), True);
                  Exit;
                end;
              end;
            finally
              Args.Free;
            end;
            try
              P := FVM.AsyncHost.AsyncResolveValue(R);
            except
              on E: EJSThrow do
              begin
                FailArrayFromAsync(State, ErrorValueOf(E), True);
                Exit;
              end;
            end;
            ArrayFromAsyncAttach(State, P, 2);
          end
          else
          begin
            try
              StoreArrayFromAsync(State.ResultArray, State.Index, V);
            except
              on E: EJSThrow do
              begin
                FailArrayFromAsync(State, ErrorValueOf(E), True);
                Exit;
              end;
            end;
            Inc(State.Index);
            StartArrayFromAsync(State);
          end;
        end;
      4: // close-after-error completed (original error still wins)
        SettleArrayFromAsync(State, State.PendingError, True);
    end;
  except
    on E: EJSThrow do
    begin
      if not State.Done then
        FailArrayFromAsync(State, ErrorValueOf(E), not State.IsArrayLike);
    end;
  end;
end;

function TJSStdlib.ArrayFromAsyncRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSArrayFromAsyncState;
  Reason: TJSValue;
begin
  State := TJSArrayFromAsyncState(AUserData);
  Reason := ArgAt(AArgs, 0, FHeap.Undefined);
  Result := FHeap.Undefined;
  if State.Done then
    Exit;
  if State.Stage = 4 then
  begin
    SettleArrayFromAsync(State, State.PendingError, True);
    Exit;
  end;
  case State.Stage of
    0: // async iterator next() rejection is a step error: no close
      FailArrayFromAsync(State, Reason, False);
    1: // array-like element await rejection: no iterator
      FailArrayFromAsync(State, Reason, False);
    2: // mapfn result rejection: close iterator inputs
      FailArrayFromAsync(State, Reason, not State.IsArrayLike);
    3: // sync iterator value rejection: close unless done result
      FailArrayFromAsync(State, Reason,
        (not State.IsArrayLike) and (not State.NextDone));
  else
    FailArrayFromAsync(State, Reason, False);
  end;
end;

function TJSStdlib.ArrayFromAsyncCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Items, MapFn, ThisArg, V, Iter, NextFn: TJSValue;
  State: TJSArrayFromAsyncState;
  IsCtor: Boolean;
  CtorArgs: TJSValueList;
  Obj: TJSObject;
begin
  Result := FVM.AsyncHost.AsyncNewPromise;
  State := TJSArrayFromAsyncState.Create(FHeap, FHeap.ObjectPrototype);
  State.ResultPromise := Result;
  FHeap.Register(State);
  try
    Items := ArgAt(AArgs, 0, FHeap.Undefined);
    MapFn := ArgAt(AArgs, 1, FHeap.Undefined);
    if (not MapFn.IsUndefined) and (not (MapFn is TJSFunction)) then
      raise EJSThrow.Create(
        'TypeError: Array.fromAsync mapFn is not a function', nil, 0, 0);
    ThisArg := ArgAt(AArgs, 2, FHeap.Undefined);
    State.MapFn := MapFn;
    State.ThisArg := ThisArg;
    if Items.IsUndefined or Items.IsNull then
      raise EJSThrow.Create(
        'TypeError: Array.fromAsync requires an array-like or iterable',
        nil, 0, 0);
    // GetMethod(@@asyncIterator) ровно один раз; non-callable — TypeError,
    // а не fallback на array-like. При отсутствии обоих методов — array-like.
    // EN: GetMethod(@@asyncIterator) exactly once; non-callable is a TypeError,
    // not an array-like fallback. With neither method present, array-like.
    V := GetValueProperty(Items, FHeap.SymbolAsyncIterator.StringValue);
    if (not V.IsUndefined) and (not V.IsNull) then
    begin
      if not (V is TJSFunction) then
        raise EJSThrow.Create(
          'TypeError: Symbol.asyncIterator is not a function', nil, 0, 0);
      Iter := FVM.CallScript(TJSFunction(V), Items, nil);
      if not Iter.IsObject then
        raise EJSThrow.Create('TypeError: async iterator is not an object',
          nil, 0, 0);
      NextFn := TJSObject(Iter).Get('next');
      State.Iterator := Iter;
      State.IteratorNext := NextFn;
      State.IsSyncIterator := False;
      State.IsArrayLike := False;
    end
    else
    begin
      V := GetValueProperty(Items, FHeap.SymbolIterator.StringValue);
      if (not V.IsUndefined) and (not V.IsNull) then
      begin
        if not (V is TJSFunction) then
          raise EJSThrow.Create(
            'TypeError: Symbol.iterator is not a function', nil, 0, 0);
        Iter := FVM.CallScript(TJSFunction(V), Items, nil);
        if not Iter.IsObject then
          raise EJSThrow.Create('TypeError: iterator is not an object', nil, 0,
            0);
        NextFn := TJSObject(Iter).Get('next');
        State.Iterator := Iter;
        State.IteratorNext := NextFn;
        State.IsSyncIterator := True;
        State.IsArrayLike := False;
      end
      else
      begin
        Obj := ToObjectValue(Items);
        State.Source := Obj;
        State.IsArrayLike := True;
        State.Length := ArrayLikeLength(Obj);
      end;
    end;
    IsCtor := (AThis is TJSFunction) and TJSFunction(AThis).IsConstructor and
      (not TJSFunction(AThis).IsArrow) and (not TJSFunction(AThis).IsMethod);
    if IsCtor then
    begin
      CtorArgs := TJSValueList.Create;
      try
        if State.IsArrayLike then
          CtorArgs.AddValue(FHeap.NewNumber(State.Length));
        V := FVM.ConstructScriptFunction(TJSFunction(AThis), CtorArgs);
      finally
        CtorArgs.Free;
      end;
      if not V.IsObject then
        raise EJSThrow.Create('TypeError: constructor did not return an object',
          nil, 0, 0);
      State.ResultArray := TJSObject(V);
    end
    else
    begin
      if State.IsArrayLike then
      begin
        if State.Length > 4294967295 then
          raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
        State.ResultArray := FHeap.NewArray(FHeap.ArrayPrototype);
        TJSArray(State.ResultArray).SetLengthValue(
          FHeap.NewNumber(State.Length));
      end
      else
        State.ResultArray := FHeap.NewArray(FHeap.ArrayPrototype);
    end;
    StartArrayFromAsync(State);
  except
    on E: EJSThrow do
      FailArrayFromAsync(State, ErrorValueOf(E), False);
  end;
end;

function TJSStdlib.ArrayKeysMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: Array iterator on null/undefined', nil, 0, 0);
  Result := FHeap.NewArrayIteratorEx(AThis, aikKeys);
end;

function TJSStdlib.ArrayValuesMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: Array iterator on null/undefined', nil, 0, 0);
  Result := FHeap.NewArrayIteratorEx(AThis, aikValues);
end;

function TJSStdlib.ArrayEntriesMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: Array iterator on null/undefined', nil, 0, 0);
  Result := FHeap.NewArrayIteratorEx(AThis, aikEntries);
end;

function TJSStdlib.MakeIteratorResult(const AValue: TJSValue;
  ADone: Boolean): TJSObject;
begin
  Result := FHeap.NewObject(FHeap.ObjectPrototype);
  Result.DefineDataProperty('value', AValue, True, True, True);
  Result.DefineDataProperty('done', FHeap.NewBoolean(ADone), True, True, True);
end;

// Закрывает underlying iterator при ошибке валидации аргументов/прочего
// abrupt-пути: читает и вызывает return, подавляя ошибку close, чтобы исходная
// ошибка (TypeError/RangeError/user throw) сохранилась.
// EN: Closes the underlying iterator on argument-validation/abrupt errors:
// reads and calls return, suppressing close errors so the original error wins.
procedure TJSStdlib.CloseIteratorQuiet(const AObject: TJSValue);
var
  Ret: TJSValue;
begin
  if (AObject = nil) or (not AObject.IsObject) then
    Exit;
  try
    Ret := TJSObject(AObject).Get('return');
    if Ret is TJSFunction then
      FVM.CallScript(TJSFunction(Ret), AObject, nil);
  except
    // Исходная ошибка важнее ошибки закрытия (IteratorClose с throw completion).
    // EN: Original error wins over a close error (IteratorClose with throw).
  end;
end;

procedure TJSStdlib.CloseIteratorOnThrow(const AIterator: TJSValue);
begin
  if AIterator = nil then
    Exit;
  try
    FVM.IteratorCloseValue(AIterator);
  except
    // For throw completions, errors and non-object results from return are
    // suppressed; the original abrupt completion is propagated.
  end;
end;

// Значение брошенного исключения: E.Value, иначе созданный Error по
// сообщению (для rejection/rethrow без активного значения).
// EN: Thrown value: E.Value, or an Error built from the message.
function TJSStdlib.ErrorValueOf(E: EJSThrow): TJSValue;
begin
  if E.Value <> nil then
    Result := E.Value
  else
    Result := FVM.MakeErrorValue(E.Message);
end;

// Приводит thisArg для вызова mapfn в Array.fromAsync: для не-strict функции
// примитив должен быть обёрнут ToObject (включая BigInt/Symbol, которые
// native-вызов иначе передаёт как primitive); null/undefined обрабатывает
// обычный sloppy-binding вызывающей стороны.
// EN: Coerces thisArg for Array.fromAsync mapfn calls: for a non-strict
// function a primitive is boxed with ToObject (including BigInt/Symbol that the
// native call would otherwise pass as a primitive); null/undefined are left to
// normal sloppy binding.
function TJSStdlib.MapFnThisArg(const AMapFn, AThisArg: TJSValue): TJSValue;
begin
  Result := AThisArg;
  if (AThisArg = nil) or AThisArg.IsUndefined or AThisArg.IsNull or
    AThisArg.IsObject then
    Exit;
  if not (AMapFn is TJSFunction) then
    Exit;
  if TJSFunction(AMapFn).StrictMode then
    Exit;
  if AThisArg.IsBigInt then
    Result := FHeap.NewBigIntObject(AThisArg.StringValue)
  else if AThisArg.IsSymbol then
    Result := FHeap.NewSymbolObject(AThisArg)
  else
    Result := ToObjectValue(AThisArg);
end;

function TJSStdlib.AsyncNoopCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.Undefined;
end;

// Прикрепляет пустые обработчики к внутреннему Promise, чтобы ошибки
// закрытия/игнорируемых операций не попадали в unhandled rejections.
// EN: Attaches no-op handlers to an internal Promise so close/ignored
// failures do not surface as unhandled rejections.
procedure TJSStdlib.IgnoreAsyncPromise(const APromise: TJSValue);
begin
  if (APromise = nil) or (not APromise.IsObject) then
    Exit;
  try
    FVM.AsyncHost.AsyncThen(APromise,
      FHeap.NewNativeFunction('', 1, @AsyncNoopCallback, nil),
      FHeap.NewNativeFunction('', 1, @AsyncNoopCallback, nil));
  except
    on EJSThrow do ;
  end;
end;

function TJSStdlib.AsyncCloseFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncCloseState;
  V: TJSValue;
begin
  State := TJSAsyncCloseState(AUserData);
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  State.AwaitPromise := nil;
  if State.HasThrow then
    FVM.AsyncHost.AsyncSettle(State.ResultPromise, State.ErrorValue, True)
  else if (V <> nil) and V.IsObject then
    FVM.AsyncHost.AsyncSettle(State.ResultPromise, FHeap.Undefined, False)
  else
    FVM.AsyncHost.AsyncSettle(State.ResultPromise,
      FVM.MakeErrorValue('TypeError: iterator.return did not return an object'),
      True);
  Result := FHeap.Undefined;
end;

function TJSStdlib.AsyncCloseRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncCloseState;
begin
  State := TJSAsyncCloseState(AUserData);
  State.AwaitPromise := nil;
  if State.HasThrow then
    FVM.AsyncHost.AsyncSettle(State.ResultPromise, State.ErrorValue, True)
  else
    FVM.AsyncHost.AsyncSettle(State.ResultPromise,
      ArgAt(AArgs, 0, FHeap.Undefined), True);
  Result := FHeap.Undefined;
end;

// AsyncIteratorClose как Promise: динамически читает return, вызывает его
// (с аргументом только для helper.return), await-ит результат. При throw
// completion исходная ошибка всегда побеждает (promise отклоняется ею после
// завершения await); при normal completion не-объектный результат даёт
// TypeError. Ошибки Get/call/await не вылетают синхронно.
// EN: AsyncIteratorClose as a Promise: dynamically reads return, calls it
// (with an argument only for helper.return), awaits the result. For a throw
// completion the original error always wins (the promise rejects with it after
// the await finishes); for a normal completion a non-object result yields
// TypeError. Get/call/await failures never escape synchronously.
function TJSStdlib.AsyncIteratorClosePromise(const AIterator,
  AValue: TJSValue; AHasThrow, AHasArg: Boolean): TJSValue;
var
  P, M, R: TJSValue;
  State: TJSAsyncCloseState;
  Args: TJSValueList;
  OnF, OnR: TJSFunction;
begin
  P := FVM.AsyncHost.AsyncNewPromise;
  State := TJSAsyncCloseState.Create(FHeap, FHeap.ObjectPrototype, P, AValue,
    AHasThrow);
  FHeap.Register(State);
  Result := P;
  try
    if (AIterator = nil) or (not AIterator.IsObject) then
    begin
      if AHasThrow then
        FVM.AsyncHost.AsyncSettle(P, AValue, True)
      else
        FVM.AsyncHost.AsyncSettle(P, FHeap.Undefined, False);
      Exit;
    end;
    M := TJSObject(AIterator).Get('return');
  except
    on E: EJSThrow do
    begin
      if AHasThrow then
        FVM.AsyncHost.AsyncSettle(P, AValue, True)
      else
        FVM.AsyncHost.AsyncSettle(P, ErrorValueOf(E), True);
      Exit;
    end;
  end;
  if M.IsUndefined or M.IsNull then
  begin
    if AHasThrow then
      FVM.AsyncHost.AsyncSettle(P, AValue, True)
    else
      FVM.AsyncHost.AsyncSettle(P, FHeap.Undefined, False);
    Exit;
  end;
  if not (M is TJSFunction) then
  begin
    if AHasThrow then
      FVM.AsyncHost.AsyncSettle(P, AValue, True)
    else
      FVM.AsyncHost.AsyncSettle(P,
        FVM.MakeErrorValue('TypeError: iterator.return is not a function'),
        True);
    Exit;
  end;
  try
    if AHasArg then
    begin
      Args := TJSValueList.Create;
      try
        Args.AddValue(AValue);
        R := FVM.CallScript(TJSFunction(M), AIterator, Args);
      finally
        Args.Free;
      end;
    end
    else
      R := FVM.CallScript(TJSFunction(M), AIterator, nil);
  except
    on E: EJSThrow do
    begin
      if AHasThrow then
        FVM.AsyncHost.AsyncSettle(P, AValue, True)
      else
        FVM.AsyncHost.AsyncSettle(P, ErrorValueOf(E), True);
      Exit;
    end;
  end;
  try
    State.AwaitPromise := FVM.AsyncHost.AsyncResolveValue(R);
  except
    on E: EJSThrow do
    begin
      if AHasThrow then
        FVM.AsyncHost.AsyncSettle(P, AValue, True)
      else
        FVM.AsyncHost.AsyncSettle(P, ErrorValueOf(E), True);
      Exit;
    end;
  end;
  OnF := FHeap.NewNativeFunction('', 1, @AsyncCloseFulfilled, State);
  OnF.DefineDataProperty('@@async', State, False, False, False);
  OnR := FHeap.NewNativeFunction('', 1, @AsyncCloseRejected, State);
  OnR.DefineDataProperty('@@async', State, False, False, False);
  FVM.AsyncHost.AsyncThen(State.AwaitPromise, OnF, OnR);
end;

procedure TJSStdlib.AsyncCloseIteratorQuiet(const AObject: TJSValue);
var
  CP: TJSValue;
begin
  if (AObject = nil) or (not AObject.IsObject) then
    Exit;
  CP := AsyncIteratorClosePromise(AObject, FHeap.Undefined, False, False);
  IgnoreAsyncPromise(CP);
end;

// Один шаг iterator record с закэшированным next-методом (GetIteratorDirect):
// next читается один раз при создании helper/consumer, а не на каждом шаге.
// EN: One step of an iterator record with a cached next method (GetIteratorDirect):
// next is read once when creating the helper/consumer, not on every step.
function TJSStdlib.StepCachedIterator(const AIter, ANext: TJSValue;
  out ADone: Boolean; AReadValue: Boolean): TJSValue;
var
  R: TJSValue;
begin
  if not (ANext is TJSFunction) then
    raise EJSThrow.Create('TypeError: iterator.next is not a function', nil, 0,
      0);
  R := FVM.CallScript(TJSFunction(ANext), AIter, nil);
  if not R.IsObject then
    raise EJSThrow.Create('TypeError: iterator result is not object', nil, 0, 0);
  ADone := TJSObject(R).Get('done').ToBoolean;
  if ADone or (not AReadValue) then
    Result := FHeap.Undefined
  else
    Result := TJSObject(R).Get('value');
end;

// Чтение свойства с учётом примитивного receiver (GetV в спеке): для
// primitive String/Number/etc. getter получает исходный примитив, а поиск
// идёт по соответствующему встроенному прототипу.
// EN: Property read honoring a primitive receiver (spec GetV): for primitive
// String/Number/etc. the getter receives the original primitive while lookup
// uses the corresponding built-in prototype.
function TJSStdlib.GetValueProperty(const AValue: TJSValue;
  const AName: UnicodeString): TJSValue;
begin
  if (AValue = nil) or AValue.IsUndefined or AValue.IsNull then
    Exit(FHeap.Undefined);
  if AValue.IsObject then
    Exit(TJSObject(AValue).Get(AName));
  if AValue.IsString then
  begin
    if AName = 'length' then
      Exit(FHeap.NewNumber(Length(AValue.StringValue)));
    if FHeap.StringPrototype <> nil then
      Exit(FHeap.StringPrototype.GetWithReceiver(AName, AValue));
  end
  else if AValue.IsNumber then
  begin
    if FHeap.NumberPrototype <> nil then
      Exit(FHeap.NumberPrototype.GetWithReceiver(AName, AValue));
  end
  else if AValue.IsBigInt then
  begin
    if FHeap.BigIntPrototype <> nil then
      Exit(FHeap.BigIntPrototype.GetWithReceiver(AName, AValue));
  end
  else if AValue.IsBoolean then
  begin
    if FHeap.BooleanPrototype <> nil then
      Exit(FHeap.BooleanPrototype.GetWithReceiver(AName, AValue));
  end
  else if AValue.IsSymbol then
  begin
    if FHeap.SymbolPrototype <> nil then
      Exit(FHeap.SymbolPrototype.GetWithReceiver(AName, AValue));
  end;
  Result := FHeap.Undefined;
end;

// GetMethod(V, P): null/undefined-результат трактуется как отсутствие метода,
// не-callable значение — TypeError; primitive receiver поддерживается через GetV.
// EN: GetMethod(V, P): a null/undefined result means the method is absent, a
// non-callable value throws TypeError; primitive receivers use GetV.
function TJSStdlib.GetMethodValue(const AValue: TJSValue;
  const AName: UnicodeString): TJSValue;
begin
  if (AValue = nil) or AValue.IsUndefined or AValue.IsNull then
    Exit(FHeap.Undefined);
  Result := GetValueProperty(AValue, AName);
  if Result.IsUndefined or Result.IsNull then
    Exit(FHeap.Undefined);
  if not (Result is TJSFunction) then
    raise EJSThrow.Create('TypeError: method is not a function', nil, 0, 0);
end;

// ToString с проверкой Symbol: абстрактный ToString(Symbol) бросает TypeError.
// EN: ToString with Symbol check: abstract ToString(Symbol) throws TypeError.
function TJSStdlib.ToStringValue(const AValue: TJSValue): UnicodeString;
var
  Prim: TJSValue;
begin
  if AValue.IsSymbol then
    raise EJSThrow.Create('TypeError: cannot convert Symbol to string', nil, 0,
      0);
  if AValue.IsObject then
  begin
    Prim := AValue.ToPrimitive(jvkString);
    if Prim.IsSymbol then
      raise EJSThrow.Create('TypeError: cannot convert Symbol to string', nil, 0,
        0);
    Result := Prim.ToString;
  end
  else
    Result := AValue.ToString;
end;

// OrdinaryHasInstance(%Iterator%, iterator): обход цепочки от прототипа
// iterator (для Proxy это вызывает getPrototypeOf trap).
// EN: OrdinaryHasInstance(%Iterator%, iterator): walk the chain starting at
// the iterator's prototype (a Proxy triggers its getPrototypeOf trap).
function TJSStdlib.IsIteratorInstance(const AValue: TJSValue): Boolean;
var
  O: TJSObject;
begin
  Result := False;
  if (AValue = nil) or (not AValue.IsObject) or
    (FIteratorPrototype = nil) then
    Exit;
  O := TJSObject(AValue).GetPrototypeForTraversal;
  while O <> nil do
  begin
    if O = FIteratorPrototype then
      Exit(True);
    O := O.GetPrototypeForTraversal;
  end;
end;

// GetIteratorFlattenable(obj, primitiveHandling): primitive разрешён только
// для String (и только когда AAllowString); при @@iterator null/undefined
// iterator — сам объект, иначе @@iterator обязан быть callable и вернуть
// объект; next кэшируется один раз (GetIteratorDirect).
// EN: GetIteratorFlattenable(obj, primitiveHandling): only String primitives
// are allowed (only when AAllowString); a null/undefined @@iterator falls back
// to the object itself, otherwise @@iterator must be callable and return an
// object; next is cached once (GetIteratorDirect).
procedure TJSStdlib.GetIteratorFlattenable(const AValue: TJSValue;
  AAllowString: Boolean; out AIter, ANext: TJSValue);
var
  Method: TJSValue;
begin
  AIter := nil;
  ANext := nil;
  if (AValue = nil) or AValue.IsUndefined or AValue.IsNull then
    raise EJSThrow.Create('TypeError: value is not iterable', nil, 0, 0);
  if (not AValue.IsObject) and
    (not (AAllowString and AValue.IsString)) then
    raise EJSThrow.Create('TypeError: value is not iterable', nil, 0, 0);
  Method := GetValueProperty(AValue, FHeap.SymbolIterator.StringValue);
  if Method.IsUndefined or Method.IsNull then
    AIter := AValue
  else
  begin
    if not (Method is TJSFunction) then
      raise EJSThrow.Create('TypeError: value is not iterable', nil, 0, 0);
    AIter := FVM.CallScript(TJSFunction(Method), AValue, nil);
  end;
  if not AIter.IsObject then
    raise EJSThrow.Create('TypeError: iterator is not object', nil, 0, 0);
  ANext := TJSObject(AIter).Get('next');
end;

// GetIteratorFlattenable(mapped) для flatMap: mapper-result обязан быть
// объектом (primitive string/число запрещены), при @@iterator null/undefined
// используется сам объект как iterator (fallback), иначе @@iterator обязан
// быть callable и вернуть объект; next кэшируется один раз.
// EN: GetIteratorFlattenable(mapped) for flatMap: mapper result must be an
// object (primitive string/number rejected), null/undefined @@iterator falls
// back to the object itself, otherwise @@iterator must be callable and return
// an object; next is cached once.
procedure TJSStdlib.GetIteratorFlattenableForFlatMap(const AValue: TJSValue;
  out AIter, ANext: TJSValue);
begin
  GetIteratorFlattenable(AValue, False, AIter, ANext);
end;

function TJSStdlib.NewIteratorHelper(AKind: TJSIteratorHelperKind;
  const ASource, ASourceNext, ACallback: TJSValue): TJSValue;
var
  H: TJSIteratorHelper;
begin
  H := TJSIteratorHelper.Create(FHeap, FIteratorHelperPrototype);
  H.HelperKind := AKind;
  H.Source := ASource;
  H.SourceNext := ASourceNext;
  H.Callback := ACallback;
  FHeap.Register(H);
  Result := H;
end;

function TJSStdlib.IteratorConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  // Iterator — конструктор (IsConstructor = True), но абстрактный: вызов без
  // new или с NewTarget === Iterator даёт TypeError; subclassable через
  // class X extends Iterator {}.
  // EN: Iterator is a constructor (IsConstructor = True) but abstract: call
  // without new or with NewTarget === Iterator throws TypeError; it is
  // subclassable via class X extends Iterator {}.
  if (not FHeap.NativeConstructing) or (FHeap.NativeNewTarget = nil) or
    (FHeap.NativeNewTarget = FIteratorCtor) then
    raise EJSThrow.Create('TypeError: Iterator is not a constructor', nil, 0, 0);
  Result := FHeap.NewObject(FHeap.GetPrototypeFromConstructor(
    FHeap.NativeNewTarget, FHeap.CurrentRealm.IteratorPrototype));
end;

function TJSStdlib.IteratorSelf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

// %IteratorPrototype%[@@dispose](): GetMethod(this, "return") и вызов
// return() с this=iterator (результат игнорируется). undefined/null this
// приводит TypeError, как ToObject в GetMethod.
// EN: %IteratorPrototype%[@@dispose](): GetMethod(this, "return") and call
// return() with this=iterator (result ignored). undefined/null this throws
// TypeError, matching ToObject inside GetMethod.
function TJSStdlib.IteratorDispose(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  M: TJSValue;
begin
  if (AThis = nil) or AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: Iterator.dispose called on null or undefined',
      nil, 0, 0);
  M := GetMethodValue(AThis, 'return');
  if not M.IsUndefined then
    FVM.CallScript(TJSFunction(M), AThis, nil);
  Result := FHeap.Undefined;
end;

// SetterThatIgnoresPrototypeProperties(%Iterator.prototype%, P, V): сеттер
// constructor/@@toStringTag; не позволяет менять home, но создаёт/меняет
// собственное свойство на другом object-receiver.
// EN: SetterThatIgnoresPrototypeProperties(%Iterator.prototype%, P, V):
// setter for constructor/@@toStringTag; it rejects changing home but creates
// or updates an own property on another object receiver.
procedure TJSStdlib.SetterThatIgnoresPrototypeProperties(const AThis: TJSValue;
  AHome: TJSObject; const AName: UnicodeString; const AValue: TJSValue);
var
  O: TJSObject;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: setter receiver is not an object', nil,
      0, 0);
  O := TJSObject(AThis);
  if O = AHome then
    raise EJSThrow.Create('TypeError: cannot set property on Iterator.prototype',
      nil, 0, 0);
  if O.GetOwnProperty(AName) = nil then
  begin
    if not O.DefineDataProperty(AName, AValue, True, True, True) then
      raise EJSThrow.Create('TypeError: cannot create property', nil, 0, 0);
  end
  else
    O.Put(AName, AValue, True);
end;

function TJSStdlib.IteratorPrototypeCtorGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FIteratorCtor;
end;

function TJSStdlib.IteratorPrototypeCtorSetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  SetterThatIgnoresPrototypeProperties(AThis, FIteratorPrototype,
    'constructor', ArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

function TJSStdlib.IteratorPrototypeTagGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString('Iterator');
end;

function TJSStdlib.IteratorPrototypeTagSetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  SetterThatIgnoresPrototypeProperties(AThis, FIteratorPrototype,
    FHeap.SymbolToStringTag.StringValue,
    ArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

// Iterator.from(obj): получить iterator record через
// GetIteratorFlattenable(obj, iterate-string-primitives); если полученный
// iterator является instance of Iterator — вернуть его, иначе обернуть в
// объект с %WrapForValidIteratorPrototype% и [[Iterated]].
// EN: Iterator.from(obj): obtain an iterator record via
// GetIteratorFlattenable(obj, iterate-string-primitives); if the resulting
// iterator is an instance of Iterator return it, otherwise wrap it in an
// object with %WrapForValidIteratorPrototype% and [[Iterated]].
function TJSStdlib.IteratorFrom(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V, Iter, NextFn: TJSValue;
  W: TJSWrapForValidIterator;
begin
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  GetIteratorFlattenable(V, True, Iter, NextFn);
  if IsIteratorInstance(Iter) then
    Exit(Iter);
  W := TJSWrapForValidIterator.Create(FHeap, FWrapForValidIteratorPrototype,
    Iter, NextFn);
  FHeap.Register(W);
  Result := W;
end;

// %WrapForValidIteratorPrototype%.next: вызывает закэшированный next
// underlying iterator без аргументов и возвращает сырой результат.
// EN: %WrapForValidIteratorPrototype%.next: calls the cached underlying
// next with no arguments and returns the raw result.
function TJSStdlib.WrapForValidIteratorNext(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  W: TJSWrapForValidIterator;
begin
  if not (AThis is TJSWrapForValidIterator) then
    raise EJSThrow.Create(
      'TypeError: wrap iterator next on incompatible receiver', nil, 0, 0);
  W := TJSWrapForValidIterator(AThis);
  if not (W.NextMethod is TJSFunction) then
    raise EJSThrow.Create('TypeError: iterator.next is not a function', nil, 0,
      0);
  Result := FVM.CallScript(TJSFunction(W.NextMethod), W.Iter, nil);
end;

// %WrapForValidIteratorPrototype%.return: GetMethod(iterator, "return")
// читается динамически; отсутствующий метод даёт {done: true, value:
// undefined}, иначе вызывается без аргументов и возвращается сырой результат.
// EN: %WrapForValidIteratorPrototype%.return: GetMethod(iterator, "return")
// is read dynamically; a missing method yields {done: true, value: undefined},
// otherwise call it with no arguments and return the raw result.
function TJSStdlib.WrapForValidIteratorReturn(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  W: TJSWrapForValidIterator;
  M: TJSValue;
begin
  if not (AThis is TJSWrapForValidIterator) then
    raise EJSThrow.Create(
      'TypeError: wrap iterator return on incompatible receiver', nil, 0, 0);
  W := TJSWrapForValidIterator(AThis);
  M := TJSObject(W.Iter).Get('return');
  if M.IsUndefined or M.IsNull then
    Exit(MakeIteratorResult(FHeap.Undefined, True));
  if not (M is TJSFunction) then
    raise EJSThrow.Create('TypeError: iterator.return is not a function', nil,
      0, 0);
  Result := FVM.CallScript(TJSFunction(M), W.Iter, nil);
end;

function TJSStdlib.IteratorHelperMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSIteratorHelperKind;
  Callback, NextFn, LimitArg: TJSValue;
  H: TJSIteratorHelper;
  N: Double;
  LimitI: Int64;
begin
  Kind := TJSIteratorHelperKind(PtrInt(AUserData));
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: iterator helper on non-object', nil, 0, 0);
  // Порядок по спеке: валидация callback/ToNumber(limit) и RangeError ДО
  // GetIteratorDirect; при ошибке валидации — IteratorClose без чтения next.
  // EN: Spec order: validate callback/ToNumber(limit) and RangeError BEFORE
  // GetIteratorDirect; on validation failure IteratorClose without reading next.
  Callback := FHeap.Undefined;
  LimitI := 0;
  try
    if Kind in [ihMap, ihFilter, ihFlatMap] then
    begin
      Callback := ArgAt(AArgs, 0, FHeap.Undefined);
      if not (Callback is TJSFunction) then
        raise EJSThrow.Create('TypeError: callback is not a function', nil, 0,
          0);
    end
    else if Kind in [ihTake, ihDrop] then
    begin
      LimitArg := ArgAt(AArgs, 0, FHeap.Undefined);
      N := LimitArg.ToNumber;
      if IsNaN(N) then
        raise EJSThrow.Create('RangeError: invalid iterator limit', nil, 0, 0);
      if IsInfinite(N) then
      begin
        if N < 0 then
          raise EJSThrow.Create('RangeError: invalid iterator limit', nil, 0, 0);
        LimitI := High(Int64);
      end
      else
      begin
        if N > 9007199254740991.0 then
          raise EJSThrow.Create('RangeError: invalid iterator limit', nil, 0, 0);
        LimitI := Trunc(N);
        if LimitI < 0 then
          raise EJSThrow.Create('RangeError: invalid iterator limit', nil, 0, 0);
      end;
    end;
  except
    on E: EJSThrow do
    begin
      CloseIteratorQuiet(AThis);
      raise;
    end;
  end;
  // GetIteratorDirect читает next один раз, но не требует его вызываемости
  // до первого шага helper-а (TypeError возникнет при next()).
  // EN: GetIteratorDirect reads next once but only requires callability at the
  // first helper step (TypeError is thrown from next()).
  NextFn := TJSObject(AThis).Get('next');
  H := TJSIteratorHelper(NewIteratorHelper(Kind, AThis, NextFn, Callback));
  if Kind in [ihTake, ihDrop] then
    H.Remaining := LimitI;
  Result := H;
end;

function TJSStdlib.IteratorHelperNext(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  H: TJSIteratorHelper;
  V, Mapped, Pred: TJSValue;
  Done: Boolean;
  Args: TJSValueList;
begin
  if not (AThis is TJSIteratorHelper) then
    raise EJSThrow.Create('TypeError: iterator helper next on incompatible receiver',
      nil, 0, 0);
  H := TJSIteratorHelper(AThis);
  // Вспомогательный итератор исполняет собственный generator-контекст:
  // повторный next() из callback/тела обязан дать TypeError, а не рекурсию.
  // EN: An iterator helper runs its own generator context: a re-entrant
  // next() from a callback/body must throw TypeError, not recurse.
  if H.Executing then
    raise EJSThrow.Create('TypeError: iterator helper is already running',
      nil, 0, 0);
  if H.Done then
    Exit(MakeIteratorResult(FHeap.Undefined, True));
  H.Executing := True;
  H.SuspendedStart := False;
  try
  try
  case H.HelperKind of
    ihWrap:
      begin
        V := StepCachedIterator(H.Source, H.SourceNext, Done);
        if Done then
        begin
          H.Done := True;
          Result := MakeIteratorResult(FHeap.Undefined, True);
        end
        else
          Result := MakeIteratorResult(V, False);
      end;
    ihMap:
      begin
        V := StepCachedIterator(H.Source, H.SourceNext, Done);
        if Done then
        begin
          H.Done := True;
          Exit(MakeIteratorResult(FHeap.Undefined, True));
        end;
        Args := TJSValueList.Create;
        try
          Args.AddValue(V);
          Args.AddValue(FHeap.NewNumber(H.Counter));
          Inc(H.Counter);
          try
            Mapped := FVM.CallScript(TJSFunction(H.Callback), FHeap.Undefined,
              Args);
          except
            on E: EJSThrow do
            begin
              H.Done := True;
              CloseIteratorQuiet(H.Source);
              raise;
            end;
          end;
        finally
          Args.Free;
        end;
        Result := MakeIteratorResult(Mapped, False);
      end;
    ihFilter:
      begin
        while True do
        begin
          V := StepCachedIterator(H.Source, H.SourceNext, Done);
          if Done then
          begin
            H.Done := True;
            Exit(MakeIteratorResult(FHeap.Undefined, True));
          end;
          Args := TJSValueList.Create;
          try
            Args.AddValue(V);
            Args.AddValue(FHeap.NewNumber(H.Counter));
            Inc(H.Counter);
            try
              Pred := FVM.CallScript(TJSFunction(H.Callback), FHeap.Undefined,
                Args);
            except
              on E: EJSThrow do
              begin
                H.Done := True;
                CloseIteratorQuiet(H.Source);
                raise;
              end;
            end;
          finally
            Args.Free;
          end;
          if Pred.ToBoolean then
            Exit(MakeIteratorResult(V, False));
        end;
      end;
    ihTake:
      begin
        if H.Remaining <= 0 then
        begin
          H.Done := True;
          FVM.IteratorCloseValue(H.Source);
          Exit(MakeIteratorResult(FHeap.Undefined, True));
        end;
        V := StepCachedIterator(H.Source, H.SourceNext, Done);
        if Done then
        begin
          H.Done := True;
          Exit(MakeIteratorResult(FHeap.Undefined, True));
        end;
        Dec(H.Remaining);
        Result := MakeIteratorResult(V, False);
      end;
    ihDrop:
      begin
        while H.Remaining > 0 do
        begin
          V := StepCachedIterator(H.Source, H.SourceNext, Done, False);
          if Done then
          begin
            H.Done := True;
            Exit(MakeIteratorResult(FHeap.Undefined, True));
          end;
          Dec(H.Remaining);
        end;
        V := StepCachedIterator(H.Source, H.SourceNext, Done);
        if Done then
        begin
          H.Done := True;
          Exit(MakeIteratorResult(FHeap.Undefined, True));
        end;
        Result := MakeIteratorResult(V, False);
      end;
    ihFlatMap:
      begin
        while True do
        begin
          if H.Inner <> nil then
          begin
            try
              V := StepCachedIterator(H.Inner, H.InnerNext, Done);
            except
              on E: EJSThrow do
              begin
                H.Done := True;
                CloseIteratorQuiet(H.Source);
                raise;
              end;
            end;
            if not Done then
              Exit(MakeIteratorResult(V, False));
            H.Inner := nil;
            H.InnerNext := nil;
          end;
          V := StepCachedIterator(H.Source, H.SourceNext, Done);
          if Done then
          begin
            H.Done := True;
            Exit(MakeIteratorResult(FHeap.Undefined, True));
          end;
          Args := TJSValueList.Create;
          try
            Args.AddValue(V);
            Args.AddValue(FHeap.NewNumber(H.Counter));
            Inc(H.Counter);
            try
              Mapped := FVM.CallScript(TJSFunction(H.Callback), FHeap.Undefined,
                Args);
            except
              on E: EJSThrow do
              begin
                H.Done := True;
                CloseIteratorQuiet(H.Source);
                raise;
              end;
            end;
          finally
            Args.Free;
          end;
          try
            GetIteratorFlattenableForFlatMap(Mapped, H.Inner, H.InnerNext);
          except
            on E: EJSThrow do
            begin
              H.Done := True;
              CloseIteratorQuiet(H.Source);
              raise;
            end;
          end;
        end;
      end;
  else
    Result := MakeIteratorResult(FHeap.Undefined, True);
  end;
  except
    on E: EJSThrow do
    begin
      H.Done := True;
      raise;
    end;
  end;
  finally
    H.Executing := False;
  end;
end;

// IteratorHelper.prototype.return: завершает helper и закрывает underlying
// (inner для flatMap, затем source), если helper ещё не завершён; повторный
// вызов/после завершения — no-op.
// EN: IteratorHelper.prototype.return: completes the helper and closes the
// underlying (inner for flatMap, then source) unless already completed;
// repeated calls/after completion are no-ops.
function TJSStdlib.IteratorHelperReturn(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  H: TJSIteratorHelper;
begin
  if not (AThis is TJSIteratorHelper) then
    raise EJSThrow.Create('TypeError: iterator helper return on incompatible receiver',
      nil, 0, 0);
  H := TJSIteratorHelper(AThis);
  if H.Executing then
    raise EJSThrow.Create('TypeError: iterator helper is already running',
      nil, 0, 0);
  if H.Done then
    Exit(MakeIteratorResult(FHeap.Undefined, True));
  // return() из suspended-start переводит generator в completed до
  // IteratorClose: reentrant next() из underlying.return() видит completed
  // (done=true), а не executing. Из suspended-yield (после первого next)
  // состояние executing, поэтому reentrant next() обязан дать TypeError.
  // EN: return() from suspended-start moves the generator to completed before
  // IteratorClose: a reentrant next() from underlying.return() sees completed
  // (done=true), not executing. From suspended-yield (after first next) the
  // state is executing, so a reentrant next() must throw TypeError.
  if not H.SuspendedStart then
    H.Executing := True;
  try
    H.Done := True;
    if H.Inner <> nil then
    begin
      try
        FVM.IteratorCloseValue(H.Inner);
      finally
        H.Inner := nil;
        H.InnerNext := nil;
      end;
    end;
    FVM.IteratorCloseValue(H.Source);
  finally
    H.Executing := False;
  end;
  Result := MakeIteratorResult(FHeap.Undefined, True);
end;

// Синхронные потребители iterator helper: toArray/forEach/some/every/find/reduce.
// EN: Synchronous iterator helper consumers: toArray/forEach/some/every/find/reduce.
function TJSStdlib.IteratorConsumeMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op, I: Integer;
  Fn, V, Acc, Pred, NextFn, ResultArrValue: TJSValue;
  Arr: TJSArray;
  Done, HasAcc: Boolean;
  Args: TJSValueList;
  Index: Int64;
begin
  Op := PtrInt(AUserData);
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: iterator consumer on non-object',
      nil, 0, 0);
  // Валидация callback до GetIteratorDirect; при ошибке — IteratorClose без
  // чтения next.
  // EN: Validate callback before GetIteratorDirect; on failure close iterator
  // without reading next.
  Fn := FHeap.Undefined;
  if Op <> 0 then
  begin
    Fn := ArgAt(AArgs, 0, FHeap.Undefined);
    if not (Fn is TJSFunction) then
    begin
      CloseIteratorQuiet(AThis);
      raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
    end;
  end;
  NextFn := TJSObject(AThis).Get('next');
  if Op = 0 then
  begin
    Arr := FHeap.NewArray(FHeap.ArrayPrototype);
    while True do
    begin
      V := StepCachedIterator(AThis, NextFn, Done);
      if Done then
        Break;
      Arr.Put(IntToStr(Arr.LengthValue), V, False);
    end;
    Exit(Arr);
  end;
  if Op = 1 then
  begin
    Index := 0;
    while True do
    begin
      V := StepCachedIterator(AThis, NextFn, Done);
      if Done then
        Break;
      Args := TJSValueList.Create;
      try
        Args.AddValue(V);
        Args.AddValue(FHeap.NewNumber(Index));
        try
          FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, Args);
        except
          on E: EJSThrow do
          begin
            // IfAbruptCloseIterator: ошибка callback закрывает iterator,
            // но исходное исключение важнее ошибки закрытия.
            // EN: IfAbruptCloseIterator: a callback error closes the iterator,
            // while the original exception wins over a close error.
            CloseIteratorQuiet(AThis);
            raise;
          end;
        end;
      finally
        Args.Free;
      end;
      Inc(Index);
    end;
    Exit(FHeap.Undefined);
  end;
  if Op in [2, 3, 4] then
  begin
    Index := 0;
    while True do
    begin
      V := StepCachedIterator(AThis, NextFn, Done);
      if Done then
        Break;
      Args := TJSValueList.Create;
      try
        Args.AddValue(V);
        Args.AddValue(FHeap.NewNumber(Index));
        try
          Pred := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, Args);
        except
          on E: EJSThrow do
          begin
            CloseIteratorQuiet(AThis);
            raise;
          end;
        end;
      finally
        Args.Free;
      end;
      Inc(Index);
      if (Op = 2) and Pred.ToBoolean then
      begin
        FVM.IteratorCloseValue(AThis);
        Exit(FHeap.TrueValue);
      end;
      if (Op = 3) and (not Pred.ToBoolean) then
      begin
        FVM.IteratorCloseValue(AThis);
        Exit(FHeap.FalseValue);
      end;
      if (Op = 4) and Pred.ToBoolean then
      begin
        FVM.IteratorCloseValue(AThis);
        Exit(V);
      end;
    end;
    if Op = 2 then
      Result := FHeap.FalseValue
    else if Op = 3 then
      Result := FHeap.TrueValue
    else
      Result := FHeap.Undefined;
    Exit;
  end;
  // reduce (Op = 5)
  HasAcc := AArgs.Count > 1;
  if HasAcc then
    Acc := AArgs.ValueAt(1);
  Index := 0;
  while True do
  begin
    V := StepCachedIterator(AThis, NextFn, Done);
    if Done then
      Break;
    if not HasAcc then
    begin
      Acc := V;
      HasAcc := True;
    end
    else
    begin
      Args := TJSValueList.Create;
      try
        Args.AddValue(Acc);
        Args.AddValue(V);
        Args.AddValue(FHeap.NewNumber(Index));
        try
          Acc := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, Args);
        except
          on E: EJSThrow do
          begin
            CloseIteratorQuiet(AThis);
            raise;
          end;
        end;
      finally
        Args.Free;
      end;
    end;
    Inc(Index);
  end;
  if not HasAcc then
    raise EJSThrow.Create(
      'TypeError: reduce of empty iterator with no initial value', nil, 0, 0);
  Result := Acc;
end;

// async iterator helpers: next() каждого helper-а и consumer-а возвращает
// Promise; состояния шага/потребителя держат source/закэшированный next/
// callback/result и трассируются GC. Get/call/getter-ошибки становятся
// rejection; callback/await-ошибки закрывают underlying iterator через
// AsyncIteratorClose (с await return) и сохраняют исходную ошибку.
// EN: async iterator helpers: every helper/consumer next() returns a Promise;
// step/consumer state keeps and traces source/cached next/callback/result.
// Get/call/getter failures become rejections; callback/await failures close
// the underlying iterator via AsyncIteratorClose (awaiting return) and keep the
// original error.
procedure TJSStdlib.RunAsyncIteratorMethod(const AIterator, AMethodValue: TJSValue;
  const AValue: TJSValue; AHasValue: Boolean; const P: TJSValue;
  out AResultPromise: TJSValue);
var
  R: TJSValue;
  Args: TJSValueList;
begin
  AResultPromise := P;
  try
    if (AIterator = nil) or (not AIterator.IsObject) then
      raise EJSThrow.Create('TypeError: async iterator is not an object', nil,
        0, 0);
    if not (AMethodValue is TJSFunction) then
      raise EJSThrow.Create('TypeError: async iterator method is not a function',
        nil, 0, 0);
    if AHasValue then
    begin
      Args := TJSValueList.Create;
      try
        Args.AddValue(AValue);
        R := FVM.CallScript(TJSFunction(AMethodValue), AIterator, Args);
      finally
        Args.Free;
      end;
    end
    else
      R := FVM.CallScript(TJSFunction(AMethodValue), AIterator, nil);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        FVM.AsyncHost.AsyncSettle(P, E.Value, True)
      else
        FVM.AsyncHost.AsyncSettle(P, FVM.MakeErrorValue(E.Message), True);
      Exit;
    end;
  end;
  try
    AResultPromise := FVM.AsyncHost.AsyncResolveValue(R);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        FVM.AsyncHost.AsyncSettle(P, E.Value, True)
      else
        FVM.AsyncHost.AsyncSettle(P, FVM.MakeErrorValue(E.Message), True);
      AResultPromise := P;
    end;
  end;
end;

function TJSStdlib.CallCachedAsyncIteratorMethod(const AIterator,
  AMethodValue: TJSValue; const AValue: TJSValue; AHasValue: Boolean;
  out AResultPromise: TJSValue): Boolean;
var
  P: TJSValue;
begin
  Result := True;
  P := FVM.AsyncHost.AsyncNewPromise;
  AResultPromise := P;
  RunAsyncIteratorMethod(AIterator, AMethodValue, AValue, AHasValue, P,
    AResultPromise);
end;

function TJSStdlib.CallAsyncIteratorMethod(const AIterator: TJSValue;
  const AMethod: UnicodeString; const AValue: TJSValue;
  out AResultPromise: TJSValue): Boolean;
var
  M, P: TJSValue;
begin
  Result := True;
  P := FVM.AsyncHost.AsyncNewPromise;
  AResultPromise := P;
  try
    if (AIterator = nil) or (not AIterator.IsObject) then
      raise EJSThrow.Create('TypeError: async iterator is not an object', nil,
        0, 0);
    M := TJSObject(AIterator).Get(AMethod);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        FVM.AsyncHost.AsyncSettle(P, E.Value, True)
      else
        FVM.AsyncHost.AsyncSettle(P, FVM.MakeErrorValue(E.Message), True);
      Exit;
    end;
  end;
  RunAsyncIteratorMethod(AIterator, M, AValue, AMethod <> 'next', P,
    AResultPromise);
end;

procedure TJSStdlib.AttachAsyncHelperStep(AState: TJSAsyncHelperStep;
  const APromise: TJSValue; AStage: Integer);
var
  OnFulfilled, OnRejected: TJSFunction;
begin
  AState.Stage := AStage;
  AState.AwaitPromise := APromise;
  OnFulfilled := FHeap.NewNativeFunction('', 1, @AsyncHelperFulfilled, AState);
  OnFulfilled.DefineDataProperty('@@async', AState, False, False, False);
  OnRejected := FHeap.NewNativeFunction('', 1, @AsyncHelperRejected, AState);
  OnRejected.DefineDataProperty('@@async', AState, False, False, False);
  FVM.AsyncHost.AsyncThen(APromise, OnFulfilled, OnRejected);
end;

procedure TJSStdlib.AttachAsyncConsumer(AState: TJSAsyncConsumerState;
  const APromise: TJSValue; AStage: Integer);
var
  OnFulfilled, OnRejected: TJSFunction;
begin
  AState.Stage := AStage;
  AState.AwaitPromise := APromise;
  OnFulfilled := FHeap.NewNativeFunction('', 1, @AsyncConsumerFulfilled, AState);
  OnFulfilled.DefineDataProperty('@@async', AState, False, False, False);
  OnRejected := FHeap.NewNativeFunction('', 1, @AsyncConsumerRejected, AState);
  OnRejected.DefineDataProperty('@@async', AState, False, False, False);
  FVM.AsyncHost.AsyncThen(APromise, OnFulfilled, OnRejected);
end;

procedure TJSStdlib.SettleAsyncHelper(AState: TJSAsyncHelperStep;
  const AValue: TJSValue; ADone: Boolean);
var
  R: TJSObject;
begin
  R := MakeIteratorResult(AValue, ADone);
  AState.AwaitPromise := nil;
  FVM.AsyncHost.AsyncSettle(AState.ResultPromise, R, False);
end;

procedure TJSStdlib.SettleAsyncHelperError(AState: TJSAsyncHelperStep;
  const AValue: TJSValue);
begin
  AState.AwaitPromise := nil;
  FVM.AsyncHost.AsyncSettle(AState.ResultPromise, AValue, True);
end;

// Завершает helper после ошибки callback/внутреннего шага: помечает Done и
// запускает AsyncIteratorClose с throw completion (исходная ошибка побеждает
// после await return); stage 6 затем отклоняет result promise.
// EN: Completes a helper after a callback/inner-step failure: marks Done and
// starts AsyncIteratorClose with a throw completion (the original error wins
// after awaiting return); stage 6 then rejects the result promise.
procedure TJSStdlib.FailAsyncHelperWithClose(AState: TJSAsyncHelperStep;
  const AError: TJSValue);
var
  H: TJSAsyncIteratorHelper;
  P: TJSValue;
begin
  H := AState.Helper;
  H.Done := True;
  AState.Current := AError;
  P := AsyncIteratorClosePromise(H.Source, AError, True, False);
  AttachAsyncHelperStep(AState, P, 6);
end;

function TJSStdlib.NewAsyncHelperStep(AHelper: TJSAsyncIteratorHelper;
  const APromise: TJSValue): TJSAsyncHelperStep;
begin
  Result := TJSAsyncHelperStep.Create(FHeap, FHeap.ObjectPrototype);
  Result.Helper := AHelper;
  Result.ResultPromise := APromise;
  FHeap.Register(Result);
end;

procedure TJSStdlib.StartAsyncHelperNext(AState: TJSAsyncHelperStep);
var
  H: TJSAsyncIteratorHelper;
  P: TJSValue;
begin
  H := AState.Helper;
  if H.Done then
  begin
    SettleAsyncHelper(AState, FHeap.Undefined, True);
    Exit;
  end;
  if (H.HelperKind = ahTake) and (H.Remaining <= 0) then
  begin
    H.Done := True;
    P := AsyncIteratorClosePromise(H.Source, FHeap.Undefined, False, False);
    AttachAsyncHelperStep(AState, P, 4);
    Exit;
  end;
  if (H.HelperKind = ahFlatMap) and (H.Inner <> nil) then
  begin
    CallCachedAsyncIteratorMethod(H.Inner, H.InnerNext, FHeap.Undefined, False,
      P);
    AttachAsyncHelperStep(AState, P, 1);
    Exit;
  end;
  CallCachedAsyncIteratorMethod(H.Source, H.SourceNext, FHeap.Undefined, False,
    P);
  AttachAsyncHelperStep(AState, P, 0);
end;

procedure TJSStdlib.StartAsyncHelperReturn(AState: TJSAsyncHelperStep;
  const AValue: TJSValue);
var
  H: TJSAsyncIteratorHelper;
  P: TJSValue;
begin
  H := AState.Helper;
  if H.Done then
  begin
    SettleAsyncHelper(AState, FHeap.Undefined, True);
    Exit;
  end;
  H.Done := True;
  AState.Current := AValue;
  if H.Inner <> nil then
  begin
    P := AsyncIteratorClosePromise(H.Inner, FHeap.Undefined, False, False);
    AttachAsyncHelperStep(AState, P, 5);
    Exit;
  end;
  P := AsyncIteratorClosePromise(H.Source, AValue, False, True);
  AttachAsyncHelperStep(AState, P, 3);
end;

function TJSStdlib.AsyncHelperFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncHelperStep;
  H: TJSAsyncIteratorHelper;
  V, R, P: TJSValue;
  Done: Boolean;
  Args: TJSValueList;
begin
  State := TJSAsyncHelperStep(AUserData);
  H := State.Helper;
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  Result := FHeap.Undefined;
  case State.Stage of
    0: // source.next() result
      begin
        try
          if not V.IsObject then
            raise EJSThrow.Create(
              'TypeError: iterator result is not an object', nil, 0, 0);
          Done := V.AsObject.Get('done').ToBoolean;
          if not Done then
            State.Current := V.AsObject.Get('value');
        except
          on E: EJSThrow do
          begin
            H.Done := True;
            SettleAsyncHelperError(State, ErrorValueOf(E));
            Exit;
          end;
        end;
        if Done then
        begin
          H.Done := True;
          SettleAsyncHelper(State, FHeap.Undefined, True);
          Exit;
        end;
        case H.HelperKind of
          ahMap, ahFilter, ahFlatMap:
            begin
              State.Index := H.Counter;
              Inc(H.Counter);
              Args := TJSValueList.Create;
              try
                Args.AddValue(State.Current);
                Args.AddValue(FHeap.NewNumber(State.Index));
                try
                  R := FVM.CallScript(TJSFunction(H.Callback), FHeap.Undefined,
                    Args);
                except
                  on E: EJSThrow do
                  begin
                    FailAsyncHelperWithClose(State, ErrorValueOf(E));
                    Exit;
                  end;
                end;
              finally
                Args.Free;
              end;
              try
                P := FVM.AsyncHost.AsyncResolveValue(R);
              except
                on E: EJSThrow do
                begin
                  FailAsyncHelperWithClose(State, ErrorValueOf(E));
                  Exit;
                end;
              end;
              AttachAsyncHelperStep(State, P, 2);
            end;
          ahTake:
            begin
              if H.Remaining > 0 then
                Dec(H.Remaining);
              SettleAsyncHelper(State, State.Current, False);
            end;
          ahDrop:
            begin
              if H.Remaining > 0 then
              begin
                Dec(H.Remaining);
                StartAsyncHelperNext(State);
              end
              else
                SettleAsyncHelper(State, State.Current, False);
            end;
          ahWrap: SettleAsyncHelper(State, State.Current, False);
        end;
      end;
    1: // inner.next() result
      begin
        try
          if not V.IsObject then
            raise EJSThrow.Create(
              'TypeError: iterator result is not an object', nil, 0, 0);
          Done := V.AsObject.Get('done').ToBoolean;
          if not Done then
            State.Current := V.AsObject.Get('value');
        except
          on E: EJSThrow do
          begin
            FailAsyncHelperWithClose(State, ErrorValueOf(E));
            Exit;
          end;
        end;
        if Done then
        begin
          H.Inner := nil;
          H.InnerNext := nil;
          StartAsyncHelperNext(State);
        end
        else
          SettleAsyncHelper(State, State.Current, False);
      end;
    2: // callback result
      begin
        case H.HelperKind of
          ahMap: SettleAsyncHelper(State, V, False);
          ahFilter:
            if V.ToBoolean then
              SettleAsyncHelper(State, State.Current, False)
            else
              StartAsyncHelperNext(State);
          ahFlatMap:
            begin
              try
                H.Inner := FVM.GetAsyncIteratorValue(V);
                H.InnerNext := TJSObject(H.Inner).Get('next');
              except
                on E: EJSThrow do
                begin
                  FailAsyncHelperWithClose(State, ErrorValueOf(E));
                  Exit;
                end;
              end;
              StartAsyncHelperNext(State);
            end;
        end;
      end;
    3: // helper.return() source close completed
      SettleAsyncHelper(State, FHeap.Undefined, True);
    4: // take(): underlying close completed, now done
      SettleAsyncHelper(State, FHeap.Undefined, True);
    5: // flatMap inner closed; now close source with the original value
      begin
        H.Inner := nil;
        H.InnerNext := nil;
        P := AsyncIteratorClosePromise(H.Source, State.Current, False, True);
        AttachAsyncHelperStep(State, P, 3);
      end;
    6: // throw-completion close completed (unexpected fulfilment)
      SettleAsyncHelperError(State, State.Current);
  end;
end;

function TJSStdlib.AsyncHelperRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncHelperStep;
  H: TJSAsyncIteratorHelper;
  Reason: TJSValue;
begin
  State := TJSAsyncHelperStep(AUserData);
  H := State.Helper;
  Reason := ArgAt(AArgs, 0, FHeap.Undefined);
  Result := FHeap.Undefined;
  case State.Stage of
    0: // source step failure: no IteratorClose per spec, complete helper
      begin
        H.Done := True;
        SettleAsyncHelperError(State, Reason);
      end;
    1, 2: // inner step or awaited callback failure: close source
      FailAsyncHelperWithClose(State, Reason);
    5: // inner close failed: clear inner, error wins (sync finally parity)
      begin
        H.Inner := nil;
        H.InnerNext := nil;
        SettleAsyncHelperError(State, Reason);
      end;
  else
    begin
      H.Done := True;
      SettleAsyncHelperError(State, Reason);
    end;
  end;
end;

function TJSStdlib.NewAsyncIteratorHelper(AKind: TJSAsyncHelperKind;
  const ASource, ASourceNext, ACallback: TJSValue): TJSValue;
var
  H: TJSAsyncIteratorHelper;
begin
  H := TJSAsyncIteratorHelper.Create(FHeap, FAsyncIteratorHelperPrototype);
  H.HelperKind := AKind;
  H.Source := ASource;
  H.SourceNext := ASourceNext;
  H.Callback := ACallback;
  FHeap.Register(H);
  Result := H;
end;

function TJSStdlib.AsyncIteratorHelperMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSAsyncHelperKind;
  Callback, LimitArg, NextFn: TJSValue;
  H: TJSAsyncIteratorHelper;
  N: Double;
  LimitI: Int64;
begin
  Kind := TJSAsyncHelperKind(PtrInt(AUserData));
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: async iterator helper on non-object', nil,
      0, 0);
  // Валидация callback/limit и RangeError до GetIteratorDirect; ошибка
  // валидации закрывает underlying iterator без чтения next.
  // EN: Validate callback/limit and RangeError before GetIteratorDirect; a
  // validation failure closes the underlying iterator without reading next.
  Callback := FHeap.Undefined;
  LimitI := 0;
  try
    if Kind in [ahMap, ahFilter, ahFlatMap] then
    begin
      Callback := ArgAt(AArgs, 0, FHeap.Undefined);
      if not (Callback is TJSFunction) then
        raise EJSThrow.Create('TypeError: callback is not a function', nil, 0,
          0);
    end
    else if Kind in [ahTake, ahDrop] then
    begin
      LimitArg := ArgAt(AArgs, 0, FHeap.Undefined);
      N := LimitArg.ToNumber;
      if IsNaN(N) then
        raise EJSThrow.Create('RangeError: invalid iterator limit', nil, 0, 0);
      if IsInfinite(N) then
      begin
        if N < 0 then
          raise EJSThrow.Create('RangeError: invalid iterator limit', nil, 0, 0);
        LimitI := High(Int64);
      end
      else
      begin
        if N > 9007199254740991.0 then
          raise EJSThrow.Create('RangeError: invalid iterator limit', nil, 0, 0);
        LimitI := Trunc(N);
        if LimitI < 0 then
          raise EJSThrow.Create('RangeError: invalid iterator limit', nil, 0, 0);
      end;
    end;
  except
    on E: EJSThrow do
    begin
      AsyncCloseIteratorQuiet(AThis);
      raise;
    end;
  end;
  // GetIteratorDirect: next читается один раз; вызываемость проверяется при
  // первом шаге (ошибка -> rejection, как в sync helpers).
  // EN: GetIteratorDirect: next is read once; callability is checked on the
  // first step (failure becomes a rejection, matching sync helpers).
  NextFn := TJSObject(AThis).Get('next');
  H := TJSAsyncIteratorHelper(NewAsyncIteratorHelper(Kind, AThis, NextFn,
    Callback));
  if Kind in [ahTake, ahDrop] then
    H.Remaining := LimitI;
  Result := H;
end;

function TJSStdlib.AsyncIteratorHelperNext(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  H: TJSAsyncIteratorHelper;
  State: TJSAsyncHelperStep;
  P: TJSValue;
begin
  if not (AThis is TJSAsyncIteratorHelper) then
    raise EJSThrow.Create('TypeError: async iterator helper next on incompatible receiver',
      nil, 0, 0);
  H := TJSAsyncIteratorHelper(AThis);
  P := FVM.AsyncHost.AsyncNewPromise;
  State := NewAsyncHelperStep(H, P);
  StartAsyncHelperNext(State);
  Result := P;
end;

function TJSStdlib.AsyncIteratorHelperReturn(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  H: TJSAsyncIteratorHelper;
  State: TJSAsyncHelperStep;
  P, V: TJSValue;
begin
  if not (AThis is TJSAsyncIteratorHelper) then
    raise EJSThrow.Create('TypeError: async iterator helper return on incompatible receiver',
      nil, 0, 0);
  H := TJSAsyncIteratorHelper(AThis);
  P := FVM.AsyncHost.AsyncNewPromise;
  State := NewAsyncHelperStep(H, P);
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  StartAsyncHelperReturn(State, V);
  Result := P;
end;

function TJSStdlib.AsyncIteratorSelf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

function TJSStdlib.AsyncIteratorConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  // См. IteratorConstructor: абстрактный конструктор, subclassable.
  // EN: Same as IteratorConstructor: abstract constructor, subclassable.
  if (not FHeap.NativeConstructing) or (FHeap.NativeNewTarget = nil) or
    (FHeap.NativeNewTarget = FAsyncIteratorCtor) then
    raise EJSThrow.Create('TypeError: AsyncIterator is not a constructor', nil,
      0, 0);
  Result := FHeap.NewObject(FHeap.GetPrototypeFromConstructor(
    FHeap.NativeNewTarget, FHeap.CurrentRealm.AsyncIteratorPrototype));
end;

function TJSStdlib.AsyncIteratorFrom(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V, Iter, NextFn: TJSValue;
begin
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  // Primitive string допускается через String iterator; прочие primitive
  // (кроме object) дают TypeError.
  // EN: A primitive string is allowed through the String iterator; other
  // primitives (non-objects) throw TypeError.
  if V.IsUndefined or V.IsNull or
    ((not V.IsObject) and (not V.IsString)) then
    raise EJSThrow.Create('TypeError: AsyncIterator.from argument is not iterable',
      nil, 0, 0);
  Iter := FVM.GetAsyncIteratorValue(V);
  NextFn := TJSObject(Iter).Get('next');
  Result := NewAsyncIteratorHelper(ahWrap, Iter, NextFn, FHeap.Undefined);
end;

function TJSStdlib.NewAsyncConsumer(AKind: TJSAsyncConsumerKind;
  const ASource, ASourceNext, ACallback: TJSValue): TJSAsyncConsumerState;
begin
  Result := TJSAsyncConsumerState.Create(FHeap, FHeap.ObjectPrototype);
  Result.ConsumerKind := AKind;
  Result.Source := ASource;
  Result.SourceNext := ASourceNext;
  Result.Callback := ACallback;
  FHeap.Register(Result);
end;

procedure TJSStdlib.StartAsyncConsumerNext(AState: TJSAsyncConsumerState);
var
  P: TJSValue;
begin
  CallCachedAsyncIteratorMethod(AState.Source, AState.SourceNext,
    FHeap.Undefined, False, P);
  AttachAsyncConsumer(AState, P, 0);
end;

procedure TJSStdlib.SettleAsyncConsumer(AState: TJSAsyncConsumerState;
  const AValue: TJSValue; ARejected: Boolean);
begin
  if AState.Done then
    Exit;
  AState.Done := True;
  AState.Closing := False;
  AState.AwaitPromise := nil;
  FVM.AsyncHost.AsyncSettle(AState.ResultPromise, AValue, ARejected);
end;

procedure TJSStdlib.FailAsyncConsumerWithClose(AState: TJSAsyncConsumerState;
  const AError: TJSValue);
var
  P: TJSValue;
begin
  AState.Closing := True;
  AState.FinishValue := AError;
  P := AsyncIteratorClosePromise(AState.Source, AError, True, False);
  AttachAsyncConsumer(AState, P, 5);
end;

procedure TJSStdlib.StartAsyncConsumerFinish(AState: TJSAsyncConsumerState;
  const AValue: TJSValue);
var
  P: TJSValue;
begin
  AState.Closing := True;
  AState.FinishValue := AValue;
  P := AsyncIteratorClosePromise(AState.Source, FHeap.Undefined, False, False);
  AttachAsyncConsumer(AState, P, 4);
end;

function TJSStdlib.AsyncConsumerFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncConsumerState;
  V, R, P: TJSValue;
  Done, Pred: Boolean;
  Args: TJSValueList;
  Arr: TJSArray;
begin
  State := TJSAsyncConsumerState(AUserData);
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  Result := FHeap.Undefined;
  if State.Done then
    Exit;
  try
    case State.Stage of
      0: // source.next() result
        begin
          try
            if not V.IsObject then
              raise EJSThrow.Create(
                'TypeError: iterator result is not an object', nil, 0, 0);
            Done := V.AsObject.Get('done').ToBoolean;
            if not Done then
              State.Current := V.AsObject.Get('value');
          except
            on E: EJSThrow do
            begin
              SettleAsyncConsumer(State, ErrorValueOf(E), True);
              Exit;
            end;
          end;
          if Done then
          begin
            case State.ConsumerKind of
              acToArray: SettleAsyncConsumer(State, State.Values, False);
              acForEach, acFind:
                SettleAsyncConsumer(State, FHeap.Undefined, False);
              acSome: SettleAsyncConsumer(State, FHeap.FalseValue, False);
              acEvery: SettleAsyncConsumer(State, FHeap.TrueValue, False);
              acReduce:
                if State.HasAcc then
                  SettleAsyncConsumer(State, State.Acc, False)
                else
                  SettleAsyncConsumer(State, FVM.MakeErrorValue(
                    'TypeError: reduce of empty iterator with no initial value'),
                    True);
            end;
            Exit;
          end;
          case State.ConsumerKind of
            acToArray:
              begin
                try
                  Arr := TJSArray(State.Values);
                  AddArrayResult(Arr, State.Index, State.Current);
                except
                  on E: EJSThrow do
                  begin
                    SettleAsyncConsumer(State, ErrorValueOf(E), True);
                    Exit;
                  end;
                end;
                Inc(State.Index);
                StartAsyncConsumerNext(State);
              end;
            acForEach, acSome, acEvery, acFind:
              begin
                Args := TJSValueList.Create;
                try
                  Args.AddValue(State.Current);
                  Args.AddValue(FHeap.NewNumber(State.Index));
                  Inc(State.Index);
                  try
                    R := FVM.CallScript(TJSFunction(State.Callback),
                      FHeap.Undefined, Args);
                  except
                    on E: EJSThrow do
                    begin
                      FailAsyncConsumerWithClose(State, ErrorValueOf(E));
                      Exit;
                    end;
                  end;
                finally
                  Args.Free;
                end;
                try
                  P := FVM.AsyncHost.AsyncResolveValue(R);
                except
                  on E: EJSThrow do
                  begin
                    FailAsyncConsumerWithClose(State, ErrorValueOf(E));
                    Exit;
                  end;
                end;
                if State.ConsumerKind = acForEach then
                  AttachAsyncConsumer(State, P, 1)
                else
                  AttachAsyncConsumer(State, P, 2);
              end;
            acReduce:
              if not State.HasAcc then
              begin
                State.Acc := State.Current;
                State.HasAcc := True;
                Inc(State.Index);
                StartAsyncConsumerNext(State);
              end
              else
              begin
                Args := TJSValueList.Create;
                try
                  Args.AddValue(State.Acc);
                  Args.AddValue(State.Current);
                  Args.AddValue(FHeap.NewNumber(State.Index));
                  Inc(State.Index);
                  try
                    R := FVM.CallScript(TJSFunction(State.Callback),
                      FHeap.Undefined, Args);
                  except
                    on E: EJSThrow do
                    begin
                      FailAsyncConsumerWithClose(State, ErrorValueOf(E));
                      Exit;
                    end;
                  end;
                finally
                  Args.Free;
                end;
                try
                  P := FVM.AsyncHost.AsyncResolveValue(R);
                except
                  on E: EJSThrow do
                  begin
                    FailAsyncConsumerWithClose(State, ErrorValueOf(E));
                    Exit;
                  end;
                end;
                AttachAsyncConsumer(State, P, 3);
              end;
          end;
        end;
      1: StartAsyncConsumerNext(State); // forEach callback awaited
      2: // predicate result
        begin
          Pred := V.ToBoolean;
          case State.ConsumerKind of
            acSome:
              if Pred then
                StartAsyncConsumerFinish(State, FHeap.TrueValue)
              else
                StartAsyncConsumerNext(State);
            acEvery:
              if not Pred then
                StartAsyncConsumerFinish(State, FHeap.FalseValue)
              else
                StartAsyncConsumerNext(State);
            acFind:
              if Pred then
                StartAsyncConsumerFinish(State, State.Current)
              else
                StartAsyncConsumerNext(State);
          else
            StartAsyncConsumerNext(State);
          end;
        end;
      3: // reduce callback result awaited
        begin
          State.Acc := V;
          StartAsyncConsumerNext(State);
        end;
      4: // normal-completion close fulfilled
        SettleAsyncConsumer(State, State.FinishValue, False);
      5: // throw-completion close fulfilled unexpectedly: reject original
        SettleAsyncConsumer(State, State.FinishValue, True);
    end;
  except
    on E: EJSThrow do
    begin
      if State.Done then
        Exit;
      if State.Closing then
        SettleAsyncConsumer(State, ErrorValueOf(E), True)
      else if State.Stage in [1, 2, 3] then
        FailAsyncConsumerWithClose(State, ErrorValueOf(E))
      else
        SettleAsyncConsumer(State, ErrorValueOf(E), True);
    end;
  end;
end;

function TJSStdlib.AsyncConsumerRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncConsumerState;
  Reason: TJSValue;
begin
  State := TJSAsyncConsumerState(AUserData);
  Reason := ArgAt(AArgs, 0, FHeap.Undefined);
  Result := FHeap.Undefined;
  if State.Done then
    Exit;
  if State.Closing then
  begin
    SettleAsyncConsumer(State, Reason, True);
    Exit;
  end;
  case State.Stage of
    0: // source step failure: no close per spec
      SettleAsyncConsumer(State, Reason, True);
    1, 2, 3: // callback/predicate/reduce rejection: close source
      FailAsyncConsumerWithClose(State, Reason);
  else
    SettleAsyncConsumer(State, Reason, True);
  end;
end;

function TJSStdlib.AsyncIteratorConsumeMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSAsyncConsumerKind;
  Callback, NextFn: TJSValue;
  State: TJSAsyncConsumerState;
begin
  Kind := TJSAsyncConsumerKind(PtrInt(AUserData));
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: async iterator consumer on non-object',
      nil, 0, 0);
  // Валидация callback до GetIteratorDirect; ошибка закрывает iterator.
  // EN: Validate callback before GetIteratorDirect; failure closes iterator.
  Callback := FHeap.Undefined;
  if Kind <> acToArray then
  begin
    try
      Callback := ArgAt(AArgs, 0, FHeap.Undefined);
      if not (Callback is TJSFunction) then
        raise EJSThrow.Create('TypeError: callback is not a function', nil, 0,
          0);
    except
      on E: EJSThrow do
      begin
        AsyncCloseIteratorQuiet(AThis);
        raise;
      end;
    end;
  end;
  NextFn := TJSObject(AThis).Get('next');
  State := NewAsyncConsumer(Kind, AThis, NextFn, Callback);
  State.ResultPromise := FVM.AsyncHost.AsyncNewPromise;
  if Kind = acToArray then
    State.Values := FHeap.NewArray(FHeap.ArrayPrototype);
  if Kind = acReduce then
  begin
    State.HasAcc := AArgs.Count > 1;
    State.Acc := ArgAt(AArgs, 1, FHeap.Undefined);
  end;
  StartAsyncConsumerNext(State);
  Result := State.ResultPromise;
end;

// Reflect: тонкие обёртки над существующими объектными операциями.
// EN: Reflect: thin wrappers over existing object operations.
function TJSStdlib.ReflectCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TReflectOp;
  Target, Proto, ProtoObj: TJSObject;
  Key: UnicodeString;
  V, ArgsArr, NewTarget: TJSValue;
  Arr: TJSArray;
  Len, I: Int64;
  Idx, LastIdx, BestIdx: Int64;
  ArgList: TJSValueList;
  Names: TJSStringList;
  P, BestProp: TJSProperty;
  Desc: TJSObject;
  Fn: TJSFunction;
begin
  Op := TReflectOp(PtrInt(AUserData));
  if Op = roApply then
  begin
    if (AArgs.Count = 0) or (not (AArgs.ValueAt(0) is TJSFunction)) then
      raise EJSThrow.Create('TypeError: Reflect.apply target is not a function',
        nil, 0, 0);
    Fn := TJSFunction(AArgs.ValueAt(0));
    V := ArgAt(AArgs, 1, FHeap.Undefined);
    ArgsArr := ArgAt(AArgs, 2, FHeap.Undefined);
    if not ArgsArr.IsObject then
      raise EJSThrow.Create('TypeError: argumentsList is not an object',
        nil, 0, 0);
    ArgList := TJSValueList.Create;
    try
      Len := ArrayLikeLength(TJSObject(ArgsArr));
      for I := 0 to Len - 1 do
        ArgList.AddValue(TJSObject(ArgsArr).Get(IntToStr(I)));
      Result := FVM.CallScript(Fn, V, ArgList);
    finally
      ArgList.Free;
    end;
    Exit;
  end;
  if Op = roConstruct then
  begin
    if (AArgs.Count = 0) or (not (AArgs.ValueAt(0) is TJSFunction)) then
      raise EJSThrow.Create('TypeError: Reflect.construct target is not a function',
        nil, 0, 0);
    Fn := TJSFunction(AArgs.ValueAt(0));
    ArgsArr := ArgAt(AArgs, 1, FHeap.Undefined);
    NewTarget := ArgAt(AArgs, 2, FHeap.Undefined);
    if not ArgsArr.IsObject then
      raise EJSThrow.Create('TypeError: argumentsList is not an object',
        nil, 0, 0);
    ArgList := TJSValueList.Create;
    try
      Len := ArrayLikeLength(TJSObject(ArgsArr));
      for I := 0 to Len - 1 do
        ArgList.AddValue(TJSObject(ArgsArr).Get(IntToStr(I)));
      if NewTarget.IsUndefined then
        Result := FVM.ConstructScriptFunction(Fn, ArgList)
      else
        Result := FVM.ConstructScriptFunctionEx(Fn, ArgList, NewTarget);
    finally
      ArgList.Free;
    end;
    Exit;
  end;
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    raise EJSThrow.Create('TypeError: Reflect target is not an object', nil, 0, 0);
  Target := TJSObject(AArgs.ValueAt(0));
  case Op of
    roGet:
      begin
        Key := ArgAt(AArgs, 1, FHeap.Undefined).PropertyKey;
        if AArgs.Count > 2 then
          Result := Target.GetWithReceiver(Key, AArgs.ValueAt(2))
        else
          Result := Target.Get(Key);
      end;
    roSet:
      begin
        Key := ArgAt(AArgs, 1, FHeap.Undefined).PropertyKey;
        V := ArgAt(AArgs, 2, FHeap.Undefined);
        if AArgs.Count > 3 then
          Result := FHeap.NewBoolean(Target.SetWithReceiver(Key, V,
            AArgs.ValueAt(3), False))
        else
          Result := FHeap.NewBoolean(Target.SetWithReceiver(Key, V, Target,
            False));
      end;
    roHas:
      Result := FHeap.NewBoolean(Target.HasProperty(
        ArgAt(AArgs, 1, FHeap.Undefined).PropertyKey));
    roDeleteProperty:
      Result := FHeap.NewBoolean(Target.DeleteProperty(
        ArgAt(AArgs, 1, FHeap.Undefined).PropertyKey, False));
    roDefineProperty:
      begin
        // ToPropertyKey выполняется до проверки дескриптора.
        // EN: ToPropertyKey runs before descriptor validation.
        Key := ArgAt(AArgs, 1, FHeap.Undefined).PropertyKey;
        if (AArgs.Count < 3) or (not AArgs.ValueAt(2).IsObject) then
          raise EJSThrow.Create('TypeError: invalid property descriptor', nil, 0, 0);
        // Reflect.defineProperty возвращает false, когда [[DefineOwnProperty]]
        // отвергает операцию; TypeError остаётся только для невалидного
        // дескриптора/неприводимых значений.
        // EN: Reflect.defineProperty returns false when [[DefineOwnProperty]]
        // EN: rejects the operation; TypeError is reserved for an invalid
        // EN: descriptor/coercion failures.
        try
          DefineOneProperty(Target, Key, TJSObject(AArgs.ValueAt(2)));
          Result := FHeap.TrueValue;
        except
          on E: EJSThrow do
            if (Pos('array length', E.Message) > 0) or
              (Pos('cannot ', E.Message) > 0) or
              (Pos('object is not extensible', E.Message) > 0) then
              Result := FHeap.FalseValue
            else
              raise;
        end;
      end;
    roGetOwnPropertyDescriptor:
      Result := ObjectGetOwnPropertyDescriptor(AThis, AArgs, nil);
    roGetPrototypeOf:
      begin
        // VisiblePrototype читается один раз: trap может ревокировать proxy.
        // EN: VisiblePrototype is read once: the trap may revoke the proxy.
        Proto := Target.VisiblePrototype;
        if Proto = nil then
          Result := FHeap.Null
        else
          Result := Proto;
      end;
    roSetPrototypeOf:
      begin
        if (AArgs.Count < 2) or AArgs.ValueAt(1).IsUndefined then
          raise EJSThrow.Create('TypeError: prototype must be an object or null',
            nil, 0, 0)
        else if AArgs.ValueAt(1).IsNull then
          ProtoObj := nil
        else if AArgs.ValueAt(1).IsObject then
          ProtoObj := TJSObject(AArgs.ValueAt(1))
        else
          raise EJSThrow.Create('TypeError: prototype must be an object or null',
            nil, 0, 0);
        Result := FHeap.NewBoolean(Target.TrySetPrototype(ProtoObj));
      end;
    roIsExtensible:
      Result := FHeap.NewBoolean(Target.IsExtensible);
    roPreventExtensions:
      Result := FHeap.NewBoolean(Target.PreventExtensions);
    roOwnKeys:
      begin
        Arr := FHeap.NewArray(FHeap.ArrayPrototype);
        Len := 0;
        Names := TJSStringList.Create;
        try
          Target.CollectOwnKeys(Names);
          for I := 0 to Names.Count - 1 do
          begin
            Key := Names.NameAt(I);
            if JSIsSymbolKey(Key) then
            begin
              V := FHeap.SymbolByKey(Key);
              if V <> nil then
                AddArrayResult(Arr, Len, V);
            end
            else
              AddArrayResult(Arr, Len, FHeap.NewString(Key));
            Inc(Len);
          end;
        finally
          Names.Free;
        end;
        Result := Arr;
      end;

  else
    Result := FHeap.Undefined;
  end;
end;


function TJSStdlib.NumberCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TNumberOp;
  N, D, AbsN: Double;
  Radix, Digits, E, FracDigits, ExactExp: Integer;
  Radix64, Digits64: Int64;
  FS: TFormatSettings;
  SA: AnsiString;
  ExactDigits, NumStr: UnicodeString;
  Neg: Boolean;
begin
  Op := TNumberOp(PtrInt(AUserData));
  N := ThisNumberValue(AThis);
  case Op of
    noToString:
      begin
        Radix := 10;
        if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) then
        begin
          // ToIntegerOrInfinity(radix): без 32-битного усечения, иначе
          // 2^32+10 превращалось в 10 вместо RangeError.
          // EN: ToIntegerOrInfinity(radix): no 32-bit truncation, otherwise
          // 2^32+10 wrapped to 10 instead of throwing RangeError.
          Radix64 := ToIntValue(AArgs.ValueAt(0));
          if (Radix64 < 2) or (Radix64 > 36) then
            raise EJSThrow.Create('RangeError: invalid radix', nil, 0, 0);
          Radix := Integer(Radix64);
        end;
        Result := FHeap.NewString(NumberToRadix(N, Radix));
      end;
    noValueOf:
      Result := FHeap.NewNumber(N);
    noToLocaleString:
      begin
        if IsNaN(N) or IsInfinite(N) then
          Result := FHeap.NewString(JSNumberToString(N))
        else
        begin
          FS := DefaultFormatSettings;
          Result := FHeap.NewString(UnicodeString(FormatFloat(
            '#,##0.###############', N, FS)));
        end;
      end;
    noToFixed:
      begin
        Digits64 := 0;
        if AArgs.Count > 0 then
          Digits64 := ToIntValue(AArgs.ValueAt(0));
        if (Digits64 < 0) or (Digits64 > 100) then
          raise EJSThrow.Create('RangeError: invalid digits', nil, 0, 0);
        Digits := Integer(Digits64);
        if IsNaN(N) or IsInfinite(N) or (Abs(N) >= 1.0e21) then
        begin
          Result := FHeap.NewString(JSNumberToString(N));
          Exit;
        end;
        Result := FHeap.NewString(ExactToFixed(N, Digits));
      end;
    noToExponential:
      begin
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
        begin
          if IsNaN(N) or IsInfinite(N) then
            Exit(FHeap.NewString(JSNumberToString(N)));
          Exit(FHeap.NewString(DecimalToExponential(JSNumberToString(N))));
        end;
        Digits64 := ToIntValue(AArgs.ValueAt(0));
        // Non-finite проверяется до диапазона fractionDigits.
        // EN: Non-finite is checked before the fractionDigits range.
        if IsNaN(N) or IsInfinite(N) then
          Exit(FHeap.NewString(JSNumberToString(N)));
        if (Digits64 < 0) or (Digits64 > 100) then
          raise EJSThrow.Create('RangeError: invalid digits', nil, 0, 0);
        Digits := Integer(Digits64);
        if N = 0 then
        begin
          ExactDigits := '0' + StringOfChar('0', Digits);
          Result := FHeap.NewString(FormatExponentialDigits(ExactDigits, 0,
            False));
        end
        else
        begin
          Neg := N < 0;
          if Neg then AbsN := -N else AbsN := N;
          GetExactDecimal(AbsN, ExactDigits, ExactExp);
          RoundSignificantDigits(ExactDigits, Digits + 1, ExactExp);
          Result := FHeap.NewString(FormatExponentialDigits(ExactDigits,
            ExactExp, Neg));
        end;
      end;
    noToPrecision:
      begin
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
          Exit(FHeap.NewString(JSNumberToString(N)));
        Digits64 := ToIntValue(AArgs.ValueAt(0));
        if IsNaN(N) or IsInfinite(N) then
          Exit(FHeap.NewString(JSNumberToString(N)));
        if (Digits64 < 1) or (Digits64 > 100) then
          raise EJSThrow.Create('RangeError: invalid precision', nil, 0, 0);
        Digits := Integer(Digits64);
        if N = 0 then
        begin
          if Digits = 1 then
            Exit(FHeap.NewString('0'));
          Exit(FHeap.NewString('0.' + StringOfChar('0', Digits - 1)));
        end;
        Neg := N < 0;
        if Neg then AbsN := -N else AbsN := N;
        GetExactDecimal(AbsN, ExactDigits, ExactExp);
        RoundSignificantDigits(ExactDigits, Digits, ExactExp);
        if (ExactExp < -6) or (ExactExp >= Digits) then
          Result := FHeap.NewString(FormatExponentialDigits(ExactDigits,
            ExactExp, Neg))
        else
        begin
          NumStr := '';
          if Neg then
            NumStr := '-';
          if ExactExp >= 0 then
          begin
            if Digits > ExactExp + 1 then
              NumStr := NumStr + Copy(ExactDigits, 1, ExactExp + 1) + '.' +
                Copy(ExactDigits, ExactExp + 2, Digits - ExactExp - 1)
            else
              NumStr := NumStr + ExactDigits;
          end
          else
            NumStr := NumStr + '0.' + StringOfChar('0', -ExactExp - 1) +
              ExactDigits;
          Result := FHeap.NewString(NumStr);
        end;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

function TJSStdlib.NumberConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  N: Double;
  V: TJSValue;
  Proto: TJSObject;
  Obj: TJSNumberObject;
begin
  if AArgs.Count = 0 then
    N := 0
  else
  begin
    V := AArgs.ValueAt(0);
    if V.IsObject then
      V := V.ToPrimitive(jvkNumber);
    if V.IsBigInt then
      N := JSBigIntToDouble(V.StringValue)
    else
      N := V.ToNumber;
  end;
  if FHeap.NativeConstructing then
  begin
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      FHeap.NumberPrototype);
    if Proto = FHeap.NumberPrototype then
      Result := FHeap.NewNumberObject(N)
    else
    begin
      Obj := TJSNumberObject.Create(FHeap, Proto, N);
      FHeap.Register(Obj);
      Result := Obj;
    end;
  end
  else
    Result := FHeap.NewNumber(N);
end;

function TJSStdlib.BigIntCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TBigIntOp;
  S: UnicodeString;
  Radix: Int64;
begin
  Op := TBigIntOp(PtrInt(AUserData));
  S := ThisBigIntValue(AThis);
  case Op of
    bioToString:
      begin
        Radix := 10;
        if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) then
          Radix := ToIntValue(AArgs.ValueAt(0));
        try
          Result := FHeap.NewString(JSBigIntToStringRadix(S, Integer(Radix)));
        except
          on E: EJSBigIntError do
            raise EJSThrow.Create('RangeError: ' + E.Message, nil, 0, 0);
        end;
      end;
    bioValueOf:
      Result := FHeap.NewBigInt(S);
  else
    Result := FHeap.NewString(S);
  end;
end;

function TJSStdlib.BigIntConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
  V: TJSValue;
begin
  if FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: BigInt is not a constructor', nil, 0, 0);
  if AArgs.Count = 0 then
    raise EJSThrow.Create('TypeError: cannot convert undefined to BigInt', nil,
      0, 0);
  V := AArgs.ValueAt(0);
  if V.IsObject then
    V := V.ToPrimitive(jvkNumber);
  if V.IsNumber then
  begin
    try
      S := JSBigIntFromDouble(V.NumberValue);
    except
      on E: EJSBigIntError do
        raise EJSThrow.Create('RangeError: ' + E.Message, nil, 0, 0);
    end;
  end
  else
    S := V.ToBigIntString;
  Result := FHeap.NewBigInt(S);
end;

// BigInt.asIntN/asUintN: ToIndex(bits) и ToBigInt(value), затем усечение.
// EN: BigInt.asIntN/asUintN: ToIndex(bits) and ToBigInt(value), then width
// truncation.
function TJSStdlib.BigIntStaticCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  NBits: Double;
  Bits: Int64;
  S, V: UnicodeString;
  Arg: TJSValue;
begin
  if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
    NBits := 0
  else
    NBits := AArgs.ValueAt(0).ToNumber;
  if IsNaN(NBits) then
    NBits := 0;
  NBits := Int(NBits);
  if (NBits < 0) or (NBits > 9007199254740991.0) then
    raise EJSThrow.Create('RangeError: invalid BigInt width', nil, 0, 0);
  Bits := Trunc(NBits);
  if AArgs.Count > 1 then
    Arg := AArgs.ValueAt(1)
  else
    Arg := FHeap.Undefined;
  S := Arg.ToBigIntString;
  try
    if PtrInt(AUserData) = 0 then
      V := JSBigIntAsIntN(Bits, S)
    else
      V := JSBigIntAsUintN(Bits, S);
  except
    on E: EJSBigIntError do
      raise EJSThrow.Create('RangeError: ' + E.Message, nil, 0, 0);
  end;
  Result := FHeap.NewBigInt(V);
end;

function TJSStdlib.BooleanCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  B: Boolean;
begin
  B := ThisBooleanValue(AThis);
  if PtrInt(AUserData) = 1 then
    Result := FHeap.NewBoolean(B)
  else if B then
    Result := FHeap.NewString('true')
  else
    Result := FHeap.NewString('false');
end;

function TJSStdlib.BooleanConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  B: Boolean;
  Proto: TJSObject;
  Obj: TJSBooleanObject;
begin
  if AArgs.Count = 0 then
    B := False
  else
    B := AArgs.ValueAt(0).ToBoolean;
  if FHeap.NativeConstructing then
  begin
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      FHeap.BooleanPrototype);
    if Proto = FHeap.BooleanPrototype then
      Result := FHeap.NewBooleanObject(B)
    else
    begin
      Obj := TJSBooleanObject.Create(FHeap, Proto, B);
      FHeap.Register(Obj);
      Result := Obj;
    end;
  end
  else
    Result := FHeap.NewBoolean(B);
end;

// ES2021 AggregateError(errors, message?, options?).
// EN: ES2021 AggregateError(errors, message?, options?).
function TJSStdlib.AggregateErrorConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Proto, Obj, Opt: TJSObject;
  ErrorsArr: TJSArray;
  Iter, V, Cause: TJSValue;
  Done: Boolean;
begin
  // AggregateError можно вызывать без new: newTarget по умолчанию — сама
  // функция (прототип из AUserData). При new/subclass используется
  // GetPrototypeFromConstructor.
  // EN: AggregateError is callable without new: default newTarget is the
  // function itself (prototype from AUserData); with new/subclass use
  // GetPrototypeFromConstructor.
  Proto := TJSObject(AUserData);
  if FHeap.NativeConstructing and (FHeap.NativeNewTarget <> nil) then
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget, Proto);
  Obj := FHeap.NewObjectWithClass(Proto, 'Error');
  if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
    Obj.DefineDataProperty('message',
      FHeap.NewString(ToStringValue(AArgs.ValueAt(1))), True, False, True);
  if AArgs.Count > 0 then
  begin
    ErrorsArr := FHeap.NewArray(FHeap.ArrayPrototype);
    Iter := FVM.GetIteratorValue(AArgs.ValueAt(0));
    Done := False;
    try
      while not Done do
      begin
        V := FVM.IteratorStepValue(Iter, Done);
        if Done then
          Break;
        ErrorsArr.Put(IntToStr(ErrorsArr.LengthValue), V, False);
      end;
    except
      on E: EJSThrow do
      begin
        // Аварийное завершение итерации errors закрывает открытый итератор.
        // EN: Abrupt iteration of errors closes the open iterator.
        CloseIteratorOnThrow(Iter);
        raise;
      end;
    end;
    Obj.DefineDataProperty('errors', ErrorsArr, True, False, True);
  end
  else
    raise EJSThrow.Create('TypeError: AggregateError errors is required',
      nil, 0, 0);
  if (AArgs.Count > 2) and AArgs.ValueAt(2).IsObject and
    TJSObject(AArgs.ValueAt(2)).HasProperty('cause') then
  begin
    Opt := TJSObject(AArgs.ValueAt(2));
    Cause := Opt.Get('cause');
    Obj.DefineDataProperty('cause', Cause, True, False, True);
  end;
  Result := Obj;
end;

// ES2026 SuppressedError(error, suppressed, message?).
// EN: ES2026 SuppressedError(error, suppressed, message?).
function TJSStdlib.SuppressedErrorConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Proto, Obj: TJSObject;
begin
  Proto := TJSObject(AUserData);
  if FHeap.NativeConstructing and (FHeap.NativeNewTarget <> nil) then
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget, Proto);
  Obj := FHeap.NewObjectWithClass(Proto, 'Error');
  if (AArgs.Count > 2) and (not AArgs.ValueAt(2).IsUndefined) then
    Obj.DefineDataProperty('message',
      FHeap.NewString(ToStringValue(AArgs.ValueAt(2))), True, False, True);
  Obj.DefineDataProperty('error', ArgAt(AArgs, 0, FHeap.Undefined), True,
    False, True);
  Obj.DefineDataProperty('suppressed', ArgAt(AArgs, 1, FHeap.Undefined), True,
    False, True);
  Result := Obj;
end;

// GetMethod для disposal-протокола: null/undefined превращаются в undefined,
// не-callable значение — TypeError.
// EN: GetMethod for the disposal protocol: null/undefined become undefined,
// a non-callable value throws TypeError.
function TJSStdlib.FirstDisposeMethod(const AValue: TJSValue;
  const AName: UnicodeString): TJSValue;
begin
  if AValue.IsNull or AValue.IsUndefined then
    Exit(FHeap.Undefined);
  Result := TJSObject(AValue).Get(AName);
  if Result.IsNull or Result.IsUndefined then
    Exit(FHeap.Undefined);
  if not (Result is TJSFunction) then
    raise EJSThrow.Create('TypeError: dispose method is not callable', nil,
      0, 0);
end;

// Разрешает sync/async dispose-метод по hint: для async сначала
// @@asyncDispose, затем fallback на @@dispose. AMethodIsAsync=True, только
// если выбран callable @@asyncDispose; fallback и sync-режим дают False.
// EN: Resolves the sync/async dispose method by hint: for async, @@asyncDispose
// first, then fallback to @@dispose. AMethodIsAsync is True only when a
// callable @@asyncDispose was chosen; fallback and sync mode yield False.
function TJSStdlib.ResolveDisposableMethod(const AValue: TJSValue;
  AAsync: Boolean; out AMethodIsAsync: Boolean): TJSValue;
begin
  AMethodIsAsync := False;
  if AAsync then
  begin
    Result := FirstDisposeMethod(AValue,
      FHeap.SymbolAsyncDispose.StringValue);
    if Result.IsUndefined then
      Result := FirstDisposeMethod(AValue, FHeap.SymbolDispose.StringValue)
    else
      AMethodIsAsync := True;
  end
  else
    Result := FirstDisposeMethod(AValue, FHeap.SymbolDispose.StringValue);
end;

// Вызывает disposer записи стека: use передаёт resource как this, adopt
// передаёт захваченное value единственным аргументом при this=undefined.
// EN: Invokes a stack entry disposer: use passes the resource as `this`,
// adopt passes the captured value as the sole argument with `this=undefined`.
function TJSStdlib.InvokeDisposableEntry(
  AEntry: TJSDisposableEntry): TJSValue;
var
  Args: TJSValueList;
begin
  Args := TJSValueList.Create;
  try
    if AEntry.AdoptArg then
    begin
      Args.AddValue(AEntry.Value);
      Result := FVM.CallScript(TJSFunction(AEntry.Method),
        FHeap.Undefined, Args);
    end
    else
      Result := FVM.CallScript(TJSFunction(AEntry.Method),
        AEntry.Value, Args);
  finally
    Args.Free;
  end;
end;

procedure TJSStdlib.AddStackEntry(AStack: TJSDisposableStackBase;
  const AValue, AMethod: TJSValue; AAdoptArg, AAwaitResult: Boolean);
begin
  AStack.Entries.AddEntry(TJSDisposableEntry.Create(AValue, AMethod,
    AAdoptArg, AAwaitResult));
end;

function TJSStdlib.MakeSuppressedErrorValue(const AError,
  ASuppressed: TJSValue): TJSValue;
var
  Ctor: TJSValue;
  Args: TJSValueList;
begin
  Ctor := FGlobal.Get('SuppressedError');
  if Ctor is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(AError);
      Args.AddValue(ASuppressed);
      Result := FVM.CallScript(TJSFunction(Ctor), FHeap.Undefined, Args);
    finally
      Args.Free;
    end;
  end
  else
    Result := FVM.MakeErrorValue('Error: suppressed error');
end;

// Комбинирует ошибки disposal в порядке SuppressedError(new, previous).
// EN: Combines disposal errors as SuppressedError(new, previous).
procedure TJSStdlib.CombinePendingDisposeError(var APending: TJSValue;
  var AHasPending: Boolean; const AError: TJSValue);
begin
  if AHasPending then
    APending := MakeSuppressedErrorValue(AError, APending)
  else
  begin
    APending := AError;
    AHasPending := True;
  end;
end;

function TJSStdlib.DisposableStackConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSDisposableStack;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: DisposableStack requires new', nil, 0,
      0);
  Obj := TJSDisposableStack.Create(FHeap,
    LifetimePrototype(FDisposableStackPrototype));
  FHeap.Register(Obj);
  Result := Obj;
end;

function TJSStdlib.DisposableStackDisposedGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: DisposableStack method on incompatible receiver', nil, 0, 0);
  Result := FHeap.NewBoolean(TJSDisposableStack(AThis).Disposed);
end;

function TJSStdlib.DisposableStackUse(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack: TJSDisposableStack;
  Value, Method: TJSValue;
  MethodIsAsync: Boolean;
begin
  if not (AThis is TJSDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: DisposableStack method on incompatible receiver', nil, 0, 0);
  Stack := TJSDisposableStack(AThis);
  if Stack.Disposed then
    raise EJSThrow.Create('ReferenceError: DisposableStack is disposed', nil,
      0, 0);
  Value := ArgAt(AArgs, 0, FHeap.Undefined);
  if Value.IsNull or Value.IsUndefined then
    Exit(Value);
  if not Value.IsObject then
    raise EJSThrow.Create('TypeError: DisposableStack.use value is not an object',
      nil, 0, 0);
  Method := ResolveDisposableMethod(Value, False, MethodIsAsync);
  if Method.IsUndefined then
    raise EJSThrow.Create(
      'TypeError: value has no Symbol.dispose method', nil, 0, 0);
  AddStackEntry(Stack, Value, Method, False, False);
  Result := Value;
end;

function TJSStdlib.DisposableStackAdopt(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack: TJSDisposableStack;
  Value, OnDispose: TJSValue;
begin
  if not (AThis is TJSDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: DisposableStack method on incompatible receiver', nil, 0, 0);
  Stack := TJSDisposableStack(AThis);
  if Stack.Disposed then
    raise EJSThrow.Create('ReferenceError: DisposableStack is disposed', nil,
      0, 0);
  Value := ArgAt(AArgs, 0, FHeap.Undefined);
  OnDispose := ArgAt(AArgs, 1, FHeap.Undefined);
  if not (OnDispose is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: DisposableStack.adopt onDispose is not callable', nil, 0, 0);
  AddStackEntry(Stack, Value, OnDispose, True, False);
  Result := Value;
end;

function TJSStdlib.DisposableStackDefer(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack: TJSDisposableStack;
  OnDispose: TJSValue;
begin
  if not (AThis is TJSDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: DisposableStack method on incompatible receiver', nil, 0, 0);
  Stack := TJSDisposableStack(AThis);
  if Stack.Disposed then
    raise EJSThrow.Create('ReferenceError: DisposableStack is disposed', nil,
      0, 0);
  OnDispose := ArgAt(AArgs, 0, FHeap.Undefined);
  if not (OnDispose is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: DisposableStack.defer onDispose is not callable', nil, 0, 0);
  AddStackEntry(Stack, FHeap.Undefined, OnDispose, False, False);
  Result := FHeap.Undefined;
end;

function TJSStdlib.DisposableStackDispose(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack: TJSDisposableStack;
  I: Integer;
  Entry: TJSDisposableEntry;
  Pending, Err: TJSValue;
  HasPending: Boolean;
begin
  if not (AThis is TJSDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: DisposableStack method on incompatible receiver', nil, 0, 0);
  Stack := TJSDisposableStack(AThis);
  if Stack.Disposed then
    Exit(FHeap.Undefined);
  Stack.Disposed := True;
  Pending := nil;
  HasPending := False;
  for I := Stack.Entries.Count - 1 downto 0 do
  begin
    Entry := Stack.Entries.EntryAt(I);
    if (Entry.Method = nil) or Entry.Method.IsUndefined then
      Continue;
    try
      InvokeDisposableEntry(Entry);
    except
      on Ex: EJSThrow do
      begin
        if Ex.Value <> nil then
          Err := Ex.Value
        else
          Err := FVM.MakeErrorValue(Ex.Message);
        CombinePendingDisposeError(Pending, HasPending, Err);
      end;
    end;
  end;
  Stack.ClearEntries;
  if HasPending then
    raise EJSThrow.Create('uncaught exception', Pending, 0, 0);
  Result := FHeap.Undefined;
end;

function TJSStdlib.DisposableStackMove(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack, NewStack: TJSDisposableStack;
  Temp: TJSDisposableEntryList;
begin
  if not (AThis is TJSDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: DisposableStack method on incompatible receiver', nil, 0, 0);
  Stack := TJSDisposableStack(AThis);
  if Stack.Disposed then
    raise EJSThrow.Create('ReferenceError: DisposableStack is disposed', nil,
      0, 0);
  NewStack := TJSDisposableStack.Create(FHeap, FDisposableStackPrototype);
  FHeap.Register(NewStack);
  Temp := Stack.Entries;
  Stack.Entries := NewStack.Entries;
  NewStack.Entries := Temp;
  Stack.Disposed := True;
  Result := NewStack;
end;

function TJSStdlib.AsyncDisposableStackConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSAsyncDisposableStack;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: AsyncDisposableStack requires new',
      nil, 0, 0);
  Obj := TJSAsyncDisposableStack.Create(FHeap,
    LifetimePrototype(FAsyncDisposableStackPrototype));
  FHeap.Register(Obj);
  Result := Obj;
end;

function TJSStdlib.AsyncDisposableStackDisposedGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSAsyncDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack method on incompatible receiver',
      nil, 0, 0);
  Result := FHeap.NewBoolean(TJSAsyncDisposableStack(AThis).Disposed);
end;

function TJSStdlib.AsyncDisposableStackUse(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack: TJSAsyncDisposableStack;
  Value, Method: TJSValue;
  MethodIsAsync: Boolean;
begin
  if not (AThis is TJSAsyncDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack method on incompatible receiver',
      nil, 0, 0);
  Stack := TJSAsyncDisposableStack(AThis);
  if Stack.Disposed then
    raise EJSThrow.Create('ReferenceError: AsyncDisposableStack is disposed',
      nil, 0, 0);
  Value := ArgAt(AArgs, 0, FHeap.Undefined);
  if Value.IsNull or Value.IsUndefined then
  begin
    // Для async-dispose null/undefined всё равно создаёт ресурс, чтобы
    // disposeAsync выполнил хотя бы один Await.
    // EN: For async-dispose null/undefined still creates a resource so
    // disposeAsync performs at least one Await.
    AddStackEntry(Stack, FHeap.Undefined, FHeap.Undefined, False, True);
    Exit(Value);
  end;
  if not Value.IsObject then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack.use value is not an object', nil, 0, 0);
  Method := ResolveDisposableMethod(Value, True, MethodIsAsync);
  if Method.IsUndefined then
    raise EJSThrow.Create(
      'TypeError: value has no Symbol.asyncDispose or Symbol.dispose method',
      nil, 0, 0);
  AddStackEntry(Stack, Value, Method, False, MethodIsAsync);
  Result := Value;
end;

function TJSStdlib.AsyncDisposableStackAdopt(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack: TJSAsyncDisposableStack;
  Value, OnDispose: TJSValue;
begin
  if not (AThis is TJSAsyncDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack method on incompatible receiver',
      nil, 0, 0);
  Stack := TJSAsyncDisposableStack(AThis);
  if Stack.Disposed then
    raise EJSThrow.Create('ReferenceError: AsyncDisposableStack is disposed',
      nil, 0, 0);
  Value := ArgAt(AArgs, 0, FHeap.Undefined);
  OnDispose := ArgAt(AArgs, 1, FHeap.Undefined);
  if not (OnDispose is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack.adopt onDispose is not callable',
      nil, 0, 0);
  AddStackEntry(Stack, Value, OnDispose, True, True);
  Result := Value;
end;

function TJSStdlib.AsyncDisposableStackDefer(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack: TJSAsyncDisposableStack;
  OnDispose: TJSValue;
begin
  if not (AThis is TJSAsyncDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack method on incompatible receiver',
      nil, 0, 0);
  Stack := TJSAsyncDisposableStack(AThis);
  if Stack.Disposed then
    raise EJSThrow.Create('ReferenceError: AsyncDisposableStack is disposed',
      nil, 0, 0);
  OnDispose := ArgAt(AArgs, 0, FHeap.Undefined);
  if not (OnDispose is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack.defer onDispose is not callable',
      nil, 0, 0);
  AddStackEntry(Stack, FHeap.Undefined, OnDispose, False, True);
  Result := FHeap.Undefined;
end;

procedure TJSStdlib.ContinueAsyncDisposable(
  AState: TJSAsyncDisposableStackState);
var
  Stack: TJSAsyncDisposableStack;
  Entry: TJSDisposableEntry;
  R, P, Err: TJSValue;
  OnF, OnR: TJSFunction;
begin
  Stack := AState.Stack;
  while True do
  begin
    if AState.Index < 0 then
    begin
      Stack.ClearEntries;
      AState.AwaitPromise := nil;
      if AState.HasPending then
        FVM.AsyncHost.AsyncSettle(AState.ResultPromise,
          AState.PendingError, True)
      else
        FVM.AsyncHost.AsyncSettle(AState.ResultPromise, FHeap.Undefined,
          False);
      Exit;
    end;
    Entry := Stack.Entries.EntryAt(AState.Index);
    Dec(AState.Index);
    if (Entry.Method = nil) or Entry.Method.IsUndefined then
      R := FHeap.Undefined
    else
    begin
      try
        R := InvokeDisposableEntry(Entry);
      except
        on Ex: EJSThrow do
        begin
          if Ex.Value <> nil then
            Err := Ex.Value
          else
            Err := FVM.MakeErrorValue(Ex.Message);
          CombinePendingDisposeError(AState.PendingError,
            AState.HasPending, Err);
          Continue;
        end;
      end;
      // Sync fallback @@dispose: вызов выполнен, но его результат
      // игнорируется (await микротаска для undefined сохраняется).
      // EN: Sync fallback @@dispose: the call ran but its result is ignored
      // (the microtask await of undefined is preserved).
      if not Entry.AwaitResult then
        R := FHeap.Undefined;
    end;
    P := FVM.AsyncHost.AsyncResolveValue(R);
    AState.AwaitPromise := P;
    OnF := FHeap.NewNativeFunction('', 1, @AsyncDisposableStepFulfilled,
      AState);
    OnF.DefineDataProperty('@@async', AState, False, False, False);
    OnR := FHeap.NewNativeFunction('', 1, @AsyncDisposableStepRejected,
      AState);
    OnR.DefineDataProperty('@@async', AState, False, False, False);
    FVM.AsyncHost.AsyncThen(P, OnF, OnR);
    Exit;
  end;
end;

function TJSStdlib.AsyncDisposableStepFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncDisposableStackState;
begin
  State := TJSAsyncDisposableStackState(AUserData);
  State.AwaitPromise := nil;
  ContinueAsyncDisposable(State);
  Result := FHeap.Undefined;
end;

function TJSStdlib.AsyncDisposableStepRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncDisposableStackState;
  Err: TJSValue;
begin
  State := TJSAsyncDisposableStackState(AUserData);
  State.AwaitPromise := nil;
  Err := ArgAt(AArgs, 0, FHeap.Undefined);
  CombinePendingDisposeError(State.PendingError, State.HasPending, Err);
  ContinueAsyncDisposable(State);
  Result := FHeap.Undefined;
end;

function TJSStdlib.AsyncDisposableStackDisposeAsync(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  P: TJSValue;
  Stack: TJSAsyncDisposableStack;
  State: TJSAsyncDisposableStackState;
begin
  P := FVM.AsyncHost.AsyncNewPromise;
  if not (AThis is TJSAsyncDisposableStack) then
  begin
    FVM.AsyncHost.AsyncSettle(P,
      FVM.MakeErrorValue(
        'TypeError: AsyncDisposableStack method on incompatible receiver'),
      True);
    Exit(P);
  end;
  Stack := TJSAsyncDisposableStack(AThis);
  if Stack.Disposed then
  begin
    FVM.AsyncHost.AsyncSettle(P, FHeap.Undefined, False);
    Exit(P);
  end;
  Stack.Disposed := True;
  State := TJSAsyncDisposableStackState.Create(FHeap, Stack, P);
  FHeap.Register(State);
  State.Index := Stack.Entries.Count - 1;
  ContinueAsyncDisposable(State);
  Result := P;
end;

function TJSStdlib.AsyncDisposableStackMove(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Stack, NewStack: TJSAsyncDisposableStack;
  Temp: TJSDisposableEntryList;
begin
  if not (AThis is TJSAsyncDisposableStack) then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack method on incompatible receiver',
      nil, 0, 0);
  Stack := TJSAsyncDisposableStack(AThis);
  if Stack.Disposed then
    raise EJSThrow.Create('ReferenceError: AsyncDisposableStack is disposed',
      nil, 0, 0);
  NewStack := TJSAsyncDisposableStack.Create(FHeap,
    FAsyncDisposableStackPrototype);
  FHeap.Register(NewStack);
  Temp := Stack.Entries;
  Stack.Entries := NewStack.Entries;
  NewStack.Entries := Temp;
  Stack.Disposed := True;
  Result := NewStack;
end;

// Function.prototype.call: thisArg + остальные аргументы; вызов идёт через
// FVM, поэтому script-функции получают нормальный кадр.
// EN: Function.prototype.call: thisArg + remaining args; call goes through
// EN: FVM so script functions get a normal frame.
function TJSStdlib.FunctionHasInstance(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V, P: TJSValue;
  O, Target: TJSObject;
  Fn: TJSFunction;
begin
  if not (AThis is TJSFunction) then
    Exit(FHeap.FalseValue);
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  if not V.IsObject then
    Exit(FHeap.FalseValue);
  // OrdinaryHasInstance: bound-функция разворачивается к [[BoundTargetFunction]]
  // (FunctionBind сохраняет цель в UserData, поскольку поле FBoundTarget
  // закрыто в jscore).
  // EN: OrdinaryHasInstance: a bound function unwraps to its
  // [[BoundTargetFunction]] (FunctionBind stores the target in UserData because
  // FBoundTarget is private in jscore).
  Fn := TJSFunction(AThis);
  while (Fn.FunctionKind = jfkBound) and (Fn.UserData <> nil) do
    Fn := TJSFunction(Fn.UserData);
  P := Fn.Get('prototype');
  if not P.IsObject then
    raise EJSThrow.Create('TypeError: prototype is not an object', nil, 0, 0);
  Target := TJSObject(P);
  O := TJSObject(V).GetPrototypeForTraversal;
  while O <> nil do
  begin
    if O = Target then
      Exit(FHeap.TrueValue);
    O := O.GetPrototypeForTraversal;
  end;
  Result := FHeap.FalseValue;
end;

function TJSStdlib.FunctionCall(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Fn: TJSFunction;
  ThisVal: TJSValue;
  CallArgs: TJSValueList;
  I: Integer;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create('TypeError: Function.prototype.call on non-function', nil, 0, 0);
  Fn := TJSFunction(AThis);
  if AArgs.Count > 0 then ThisVal := AArgs.ValueAt(0) else ThisVal := FHeap.Undefined;
  CallArgs := TJSValueList.Create;
  try
    for I := 1 to AArgs.Count - 1 do
      CallArgs.AddValue(AArgs.ValueAt(I));
    Result := FVM.CallScript(Fn, ThisVal, CallArgs);
  finally
    CallArgs.Free;
  end;
end;

// Function.prototype.apply: второй аргумент — массивоподобный объект;
// элементы копируются в TJSValueList.
// EN: Function.prototype.apply: second arg is array-like object;
// EN: elements are copied into TJSValueList.
function TJSStdlib.FunctionApply(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Fn: TJSFunction;
  ThisVal, ArrayValue, V: TJSValue;
  CallArgs: TJSValueList;
  I, Len: Int64;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create('TypeError: Function.prototype.apply on non-function', nil, 0, 0);
  Fn := TJSFunction(AThis);
  if AArgs.Count > 0 then ThisVal := AArgs.ValueAt(0) else ThisVal := FHeap.Undefined;
  CallArgs := TJSValueList.Create;
  try
    if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) and
      (not AArgs.ValueAt(1).IsNull) then
    begin
      ArrayValue := AArgs.ValueAt(1);
      // CreateListFromArrayLike требует Object (кроме undefined/null).
      // EN: CreateListFromArrayLike requires an Object (except undefined/null).
      if not ArrayValue.IsObject then
        raise EJSThrow.Create(
          'TypeError: CreateListFromArrayLike called on non-object', nil, 0, 0);
      Len := ArrayLikeLength(TJSObject(ArrayValue));
      for I := 0 to Len - 1 do
      begin
        V := TJSObject(ArrayValue).Get(IntToStr(I));
        CallArgs.AddValue(V);
      end;
    end;
    Result := FVM.CallScript(Fn, ThisVal, CallArgs);
  finally
    CallArgs.Free;
  end;
end;

// bind создаёт TJSFunction(jfkBound) с Target/BoundThis/BoundArgs; отдельного
// внешнего TBoundFunction больше нет.
// EN: bind creates TJSFunction(jfkBound) with Target/BoundThis/BoundArgs;
// EN: there is no separate external TBoundFunction anymore.
function TJSStdlib.FunctionBind(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  BoundArgs: TJSValueList;
  Fn: TJSFunction;
  I: Integer;
  BoundThis: TJSValue;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create('TypeError: Function.prototype.bind on non-function', nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    BoundThis := AArgs.ValueAt(0)
  else
    BoundThis := FHeap.Undefined;
  BoundArgs := TJSValueList.Create;
  try
    if AArgs <> nil then
      for I := 1 to AArgs.Count - 1 do
        BoundArgs.AddValue(AArgs.ValueAt(I));
    Fn := TJSFunction.CreateBound(FHeap, TJSFunction(AThis), BoundThis,
      BoundArgs);
  finally
    BoundArgs.Free;
  end;
  // ES2015+: собственных caller/arguments у bound-функции нет — poison
  // аксессоры наследуются от Function.prototype. UserData хранит цель для
  // разворачивания в FunctionHasInstance (FBoundTarget закрыт в jscore).
  // EN: ES2015+: a bound function has no own caller/arguments; poison
  // accessors are inherited from Function.prototype. UserData stores the
  // target for unwrapping in FunctionHasInstance (FBoundTarget is private in
  // jscore).
  Fn.UserData := Pointer(AThis);
  Fn.Host := FVM;
  FHeap.Register(Fn);
  Result := Fn;
end;

// Thrower для caller/arguments bound-функции.
// EN: Thrower for bound-function caller/arguments.
function TJSStdlib.RestrictedFunctionProperty(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  raise EJSThrow.Create('TypeError: restricted function property', nil, 0, 0);
end;

// ToObject для Object.*: null/undefined дают TypeError, примитивы оборачиваются.
// EN: ToObject for Object.*: null/undefined throw TypeError, primitives are wrapped.
function TJSStdlib.ToObjectValue(const AValue: TJSValue): TJSObject;
begin
  if AValue.IsObject then
    Exit(TJSObject(AValue));
  if AValue.IsString then
    Exit(FHeap.NewStringObject(AValue.StringValue));
  if AValue.IsNumber then
    Exit(FHeap.NewNumberObject(AValue.NumberValue));
  if AValue.IsBigInt then
    Exit(FHeap.NewBigIntObject(AValue.StringValue));
  if AValue.IsBoolean then
    Exit(FHeap.NewBooleanObject(AValue.BoolValue));
  if AValue.IsSymbol then
    Exit(FHeap.NewSymbolObject(AValue));
  raise EJSThrow.Create('TypeError: cannot convert null or undefined to object',
    nil, 0, 0);
end;

function TJSStdlib.ObjectKeys(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Arr: TJSArray;
  I, Count: Integer;
  P: TJSProperty;
  Names: TJSStringList;
  Key: UnicodeString;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  Count := 0;
  // Object.keys использует [[OwnPropertyKeys]] и [[GetOwnProperty]] для
  // каждого ключа (важно для proxy и module namespace live bindings).
  // EN: Object.keys uses [[OwnPropertyKeys]] and [[GetOwnProperty]] for each
  // key (important for proxy and module namespace live bindings).
  Names := TJSStringList.Create;
  try
    Obj.CollectOwnKeys(Names);
    for I := 0 to Names.Count - 1 do
    begin
      Key := Names.NameAt(I);
      if JSIsSymbolKey(Key) then
        Continue;
      P := Obj.GetOwnProperty(Key);
      if (P <> nil) and P.Enumerable then
      begin
        AddArrayResult(Arr, Count, FHeap.NewString(Key));
        Inc(Count);
      end;
    end;
  finally
    Names.Free;
  end;
  Result := Arr;
end;

function TJSStdlib.ObjectToLocaleString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  M: TJSValue;
  Args: TJSValueList;
begin
  // RequireObjectCoercible + GetV(this, "toString") + Call с исходным this,
  // без боксинга примитива (strict getter/toString видит primitive receiver).
  // EN: RequireObjectCoercible + GetV(this, "toString") + Call with the
  // original this, without boxing the primitive.
  if (AThis = nil) or AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: cannot convert null or undefined to object',
      nil, 0, 0);
  M := GetValueProperty(AThis, 'toString');
  if not (M is TJSFunction) then
    raise EJSThrow.Create('TypeError: toString is not callable', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    Result := FVM.CallScript(TJSFunction(M), AThis, Args);
  finally
    Args.Free;
  end;
end;

function TJSStdlib.ObjectGetOwnPropertyNames(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Arr: TJSArray;
  I: Integer;
  Names: TJSStringList;
  Key: UnicodeString;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  // [[OwnPropertyKeys]] без чтения дескрипторов: для proxy это только ownKeys
  // trap (descriptor для каждого ключа не запрашивается).
  // EN: [[OwnPropertyKeys]] without reading descriptors: for a proxy this is
  // only the ownKeys trap (no descriptor read per key).
  Names := TJSStringList.Create;
  try
    Obj.CollectOwnKeys(Names);
    for I := 0 to Names.Count - 1 do
    begin
      Key := Names.NameAt(I);
      if JSIsSymbolKey(Key) then
        Continue;
      // length у String-обёртки экзотическое и должно идти последним.
      // EN: length of String wrapper is exotic and must go last.
      if (Obj is TJSStringObject) and (Key = 'length') then
        Continue;
      AddArrayResult(Arr, Arr.LengthValue, FHeap.NewString(Key));
    end;
  finally
    Names.Free;
  end;
  // CollectOwnKeys для Array уже включает length в нужном порядке; для
  // String-обёртки экзотический length добавляем в конец.
  // EN: CollectOwnKeys for Array already includes length in order; for a
  // String wrapper append the exotic length at the end.
  if Obj is TJSStringObject then
    AddArrayResult(Arr, Arr.LengthValue, FHeap.NewString('length'));
  Result := Arr;
end;

function TJSStdlib.ObjectGetPrototypeOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Proto: TJSObject;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  // VisiblePrototype читается один раз: trap может ревокировать proxy.
  // EN: VisiblePrototype is read once: the trap may revoke the proxy.
  Proto := Obj.VisiblePrototype;
  if Proto = nil then
    Result := FHeap.Null
  else
    Result := Proto;
end;

function TJSStdlib.ObjectCreate(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Proto: TJSObject;
  Obj: TJSObject;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject and
    not AArgs.ValueAt(0).IsNull) then
    raise EJSThrow.Create('TypeError: invalid prototype', nil, 0, 0);
  if AArgs.ValueAt(0).IsNull then
    Proto := nil
  else
    Proto := TJSObject(AArgs.ValueAt(0));
  Obj := FHeap.NewObject(Proto);
  if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
    DefinePropertiesFromObject(Obj, ToObjectValue(AArgs.ValueAt(1)));
  Result := Obj;
end;

function TJSStdlib.ObjectDefineProperty(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Name: UnicodeString;
  Desc: TJSObject;
begin
  if (AArgs.Count < 3) or (not AArgs.ValueAt(0).IsObject) or
    (not AArgs.ValueAt(2).IsObject) then
    raise EJSThrow.Create('TypeError: invalid arguments to defineProperty', nil, 0, 0);
  Obj := TJSObject(AArgs.ValueAt(0));
  Name := AArgs.ValueAt(1).PropertyKey;
  Desc := TJSObject(AArgs.ValueAt(2));
  DefineOneProperty(Obj, Name, Desc);
  Result := Obj;
end;

function TJSStdlib.MakeReplacement(const AReplacement: TJSValue;
  const S, Match: UnicodeString; MStart: Int64): UnicodeString;
var
  Args: TJSValueList;
begin
  if AReplacement is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(FHeap.NewString(Match));
      Args.AddValue(FHeap.NewNumber(MStart));
      Args.AddValue(FHeap.NewString(S));
      Result := ToStringValue(FVM.CallScript(TJSFunction(AReplacement),
        FHeap.Undefined, Args));
    finally
      Args.Free;
    end;
  end
  else
    Result := GetSubstitutionValue(Match, S, MStart, nil, FHeap.Undefined,
      ToStringValue(AReplacement));
end;

function HexVal(C: WideChar; out V: Integer): Boolean;
begin
  if (C >= '0') and (C <= '9') then begin V := Ord(C) - Ord('0'); Exit(True); end;
  if (C >= 'a') and (C <= 'f') then begin V := Ord(C) - Ord('a') + 10; Exit(True); end;
  if (C >= 'A') and (C <= 'F') then begin V := Ord(C) - Ord('A') + 10; Exit(True); end;
  V := 0;
  Result := False;
end;

function IsUnreserved(B: Byte): Boolean;
begin
  Result := ((B >= Ord('a')) and (B <= Ord('z'))) or
    ((B >= Ord('A')) and (B <= Ord('Z'))) or
    ((B >= Ord('0')) and (B <= Ord('9'))) or
    (B = Ord('-')) or (B = Ord('_')) or (B = Ord('.')) or (B = Ord('!')) or
    (B = Ord('~')) or (B = Ord('*')) or (B = Ord('''')) or (B = Ord('(')) or
    (B = Ord(')'));
end;

function IsURIReserved(B: Byte): Boolean;
begin
  Result := (B = Ord(';')) or (B = Ord('/')) or (B = Ord('?')) or
    (B = Ord(':')) or (B = Ord('@')) or (B = Ord('&')) or (B = Ord('=')) or
    (B = Ord('+')) or (B = Ord('$')) or (B = Ord(',')) or (B = Ord('#'));
end;

procedure EmitPercentByte(var AResult: UnicodeString; B: Byte;
  AComponent: Boolean);
begin
  if IsUnreserved(B) or ((not AComponent) and IsURIReserved(B)) then
    AResult := AResult + WideChar(B)
  else
    AResult := AResult + '%' + UnicodeString(IntToHex(B, 2));
end;

// PercentEncode по ES5: итерация по UTF-16 code units с явной проверкой
// суррогатных пар; одиночный суррогат -> URIError. Непарные пары кодируются
// в 4-байтовый UTF-8 вручную (UTF8Encode молча заменяет их).
// EN: ES5 PercentEncode: iterate UTF-16 code units with explicit surrogate
// pair validation; a lone surrogate throws URIError. Pairs are encoded into
// 4-byte UTF-8 manually (UTF8Encode silently substitutes them).
function PercentEncode(const S: UnicodeString; AComponent: Boolean): UnicodeString;
var
  I: Integer;
  C, Next: Cardinal;
  CP: Cardinal;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := Ord(S[I]);
    if (C >= $D800) and (C <= $DBFF) then
    begin
      if (I < Length(S)) and (Ord(S[I + 1]) >= $DC00) and
        (Ord(S[I + 1]) <= $DFFF) then
      begin
        Next := Ord(S[I + 1]);
        CP := $10000 + ((C - $D800) shl 10) + (Next - $DC00);
        Inc(I, 2);
      end
      else
        raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0);
    end
    else if (C >= $DC00) and (C <= $DFFF) then
      raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0)
    else
    begin
      CP := C;
      Inc(I);
    end;
    if CP <= $7F then
      EmitPercentByte(Result, Byte(CP), AComponent)
    else if CP <= $7FF then
    begin
      EmitPercentByte(Result, Byte($C0 or (CP shr 6)), AComponent);
      EmitPercentByte(Result, Byte($80 or (CP and $3F)), AComponent);
    end
    else if CP <= $FFFF then
    begin
      EmitPercentByte(Result, Byte($E0 or (CP shr 12)), AComponent);
      EmitPercentByte(Result, Byte($80 or ((CP shr 6) and $3F)), AComponent);
      EmitPercentByte(Result, Byte($80 or (CP and $3F)), AComponent);
    end
    else
    begin
      EmitPercentByte(Result, Byte($F0 or (CP shr 18)), AComponent);
      EmitPercentByte(Result, Byte($80 or ((CP shr 12) and $3F)), AComponent);
      EmitPercentByte(Result, Byte($80 or ((CP shr 6) and $3F)), AComponent);
      EmitPercentByte(Result, Byte($80 or (CP and $3F)), AComponent);
    end;
  end;
end;

// PercentDecode с полной валидацией %XX и UTF-8 (ES5 15.1.3.1/15.1.3.2):
// неполная/невалидная escape-последовательность, overlong, surrogate или
// code point > U+10FFFF -> URIError. Для decodeURI (AComponent=False)
// зарезервированные ASCII-символы сохраняются в исходном %XX-виде.
// EN: PercentDecode with full %XX and UTF-8 validation (ES5 15.1.3.1/2):
// malformed escapes, overlong forms, surrogates, or code points > U+10FFFF
// throw URIError. For decodeURI (AComponent=False), reserved ASCII characters
// are kept as the original %XX escape (case preserved).
function PercentDecode(const S: UnicodeString; AComponent: Boolean): UnicodeString;
var
  I, J, H1, H2, N: Integer;
  C: WideChar;
  Lead: Byte;
  Bytes: array[0..3] of Byte;
  V: Cardinal;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if C <> '%' then
    begin
      Result := Result + C;
      Inc(I);
      Continue;
    end;
    if (I + 2 > Length(S)) or (not HexVal(S[I + 1], H1)) or
      (not HexVal(S[I + 2], H2)) then
      raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0);
    Lead := Byte(H1 * 16 + H2);
    if Lead < $80 then
      N := 1
    else if (Lead and $E0) = $C0 then
      N := 2
    else if (Lead and $F0) = $E0 then
      N := 3
    else if (Lead and $F8) = $F0 then
      N := 4
    else
      raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0);
    if (N = 1) and (not AComponent) and IsURIReserved(Lead) then
    begin
      Result := Result + Copy(S, I, 3);
      Inc(I, 3);
      Continue;
    end;
    Bytes[0] := Lead;
    for J := 1 to N - 1 do
    begin
      if (I + 3 * J + 2 > Length(S)) or (S[I + 3 * J] <> '%') or
        (not HexVal(S[I + 3 * J + 1], H1)) or
        (not HexVal(S[I + 3 * J + 2], H2)) then
        raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0);
      Bytes[J] := Byte(H1 * 16 + H2);
      if (Bytes[J] and $C0) <> $80 then
        raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0);
    end;
    if N = 2 then
    begin
      if Lead < $C2 then
        raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0);
    end
    else if N = 3 then
    begin
      if ((Lead = $E0) and (Bytes[1] < $A0)) or
        ((Lead = $ED) and (Bytes[1] > $9F)) then
        raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0);
    end
    else if N = 4 then
    begin
      if (Lead > $F4) or
        ((Lead = $F0) and (Bytes[1] < $90)) or
        ((Lead = $F4) and (Bytes[1] > $8F)) then
        raise EJSThrow.Create('URIError: URI malformed', nil, 0, 0);
    end;
    case N of
      1: V := Lead;
      2: V := (Cardinal(Lead and $1F) shl 6) or
           Cardinal(Bytes[1] and $3F);
      3: V := (Cardinal(Lead and $0F) shl 12) or
           (Cardinal(Bytes[1] and $3F) shl 6) or
           Cardinal(Bytes[2] and $3F);
    else
      V := (Cardinal(Lead and $07) shl 18) or
        (Cardinal(Bytes[1] and $3F) shl 12) or
        (Cardinal(Bytes[2] and $3F) shl 6) or
        Cardinal(Bytes[3] and $3F);
    end;
    AppendCodePoint(Result, V);
    Inc(I, 3 * N);
  end;
end;

function EscapeString(const S: UnicodeString): UnicodeString;
var
  I, Code: Integer;
  C: WideChar;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    Code := Ord(C);
    if ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or
      ((C >= '0') and (C <= '9')) or (C = '@') or (C = '*') or (C = '_') or
      (C = '+') or (C = '-') or (C = '.') or (C = '/') then
      Result := Result + C
    else if Code <= 255 then
      Result := Result + '%' + UnicodeString(IntToHex(Code, 2))
    else
      Result := Result + '%u' + UnicodeString(IntToHex(Code, 4));
  end;
end;

function UnescapeString(const S: UnicodeString): UnicodeString;
var
  I, Code, H: Integer;
  C: WideChar;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if (C = '%') and (I + 5 <= Length(S)) and (S[I + 1] = 'u') then
    begin
      Code := 0;
      H := 0;
      if HexVal(S[I + 2], Code) and HexVal(S[I + 3], H) then
      begin
        Code := Code * 16 + H;
        if HexVal(S[I + 4], H) then
        begin
          Code := Code * 16 + H;
          if HexVal(S[I + 5], H) then
          begin
            Code := Code * 16 + H;
            Result := Result + WideChar(Code);
            Inc(I, 6);
            Continue;
          end;
        end;
      end;
    end;
    if (C = '%') and (I + 2 <= Length(S)) and
      HexVal(S[I + 1], Code) and HexVal(S[I + 2], H) then
    begin
      Result := Result + WideChar(Code * 16 + H);
      Inc(I, 3);
      Continue;
    end;
    Result := Result + C;
    Inc(I);
  end;
end;

function SameValueJS(A, B: TJSValue): Boolean;
begin
  if A = nil then
    Exit(B = nil);
  if B = nil then
    Exit(False);
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    jvkUndefined, jvkNull:
      Result := True;
    jvkBoolean:
      Result := A.BoolValue = B.BoolValue;
    jvkNumber:
      begin
        if IsNaN(A.NumberValue) or IsNaN(B.NumberValue) then
          Result := IsNaN(A.NumberValue) and IsNaN(B.NumberValue)
        else if (A.NumberValue = 0) and (B.NumberValue = 0) then
          Result := IsNegativeZero(A.NumberValue) = IsNegativeZero(B.NumberValue)
        else
          Result := A.NumberValue = B.NumberValue;
      end;
    jvkBigInt:
      Result := A.StringValue = B.StringValue;
    jvkString:
      Result := A.StringValue = B.StringValue;
    jvkSymbol:
      Result := A.StringValue = B.StringValue;
    jvkObject:
      Result := A = B;
  else
    Result := False;
  end;
end;

procedure DefineTypeError(const AMessage: AnsiString);
begin
  raise EJSThrow.Create('TypeError: ' + AMessage, nil, 0, 0);
end;

// ES5 [[DefineOwnProperty]] для JS-дескрипторов. Для существующего свойства
// отсутствующие в дескрипторе поля сохраняются; non-configurable проверки
// выполняются до любых изменений. Exotic Array/arguments сюда не входят.
// EN: ES5 [[DefineOwnProperty]] for JS descriptors. For existing property missing
// EN: descriptor fields are preserved; non-configurable checks run before any changes.
// EN: Exotic Array/arguments are not handled here.
procedure TJSStdlib.DefineOneProperty(AObject: TJSObject;
  const AName: UnicodeString; ADesc: TJSObject);
var
  HasValue, HasWritable, HasGet, HasSet, HasEnumerable, HasConfigurable: Boolean;
  IsData, IsAccessor, IsGeneric, IsArrIndex: Boolean;
  V, G, S, PG, PS: TJSValue;
  W, E, C: Boolean;
  P: TJSProperty;
  ArrIndex: Int64;
  N1, N2: Double;
  U: Cardinal;
  NewLen: Int64;

  // После определения индекса массива длина растёт до index+1.
// EN: After defining an array index, length grows to index+1.
  procedure SyncArrayLength;
  begin
    if IsArrIndex and (ArrIndex >= TJSArray(AObject).LengthValue) then
      TJSArray(AObject).SetLengthValue(FHeap.NewNumber(ArrIndex + 1));
  end;

begin
  // ToPropertyDescriptor: поля читаются в спековом порядке, чередуя
  // HasProperty и Get (наблюдаемо для Proxy-дескрипторов).
  // EN: ToPropertyDescriptor: fields are read in spec order, interleaving
  // EN: HasProperty and Get (observable for Proxy descriptors).
  V := FHeap.Undefined;
  G := FHeap.Undefined;
  S := FHeap.Undefined;
  W := False;
  E := False;
  C := False;
  HasEnumerable := ADesc.HasProperty('enumerable');
  if HasEnumerable then
    E := ADesc.Get('enumerable').ToBoolean;
  HasConfigurable := ADesc.HasProperty('configurable');
  if HasConfigurable then
    C := ADesc.Get('configurable').ToBoolean;
  HasValue := ADesc.HasProperty('value');
  if HasValue then
    V := ADesc.Get('value');
  HasWritable := ADesc.HasProperty('writable');
  if HasWritable then
    W := ADesc.Get('writable').ToBoolean;
  HasGet := ADesc.HasProperty('get');
  if HasGet then
  begin
    G := ADesc.Get('get');
    if (not G.IsUndefined) and (not (G is TJSFunction)) then
      DefineTypeError('getter must be a function');
  end;
  HasSet := ADesc.HasProperty('set');
  if HasSet then
  begin
    S := ADesc.Get('set');
    if (not S.IsUndefined) and (not (S is TJSFunction)) then
      DefineTypeError('setter must be a function');
  end;

  if (HasValue or HasWritable) and (HasGet or HasSet) then
    DefineTypeError('invalid property descriptor (data and accessor fields)');
  IsData := HasValue or HasWritable;
  IsAccessor := HasGet or HasSet;
  IsGeneric := (not IsData) and (not IsAccessor);

  // Exotic Array.length: non-enumerable/non-configurable, особый writable.
  // Порядок ES5 15.4.5.1: при наличии value сначала выполняются два
  // наблюдаемых ToNumber (ToUint32/ToNumber) и проверка RangeError, и только
  // затем валидация configurable/enumerable/writable.
  // EN: Exotic Array.length: non-enumerable/non-configurable, special writable
  // semantics. ES5 15.4.5.1 order: with value, the two observable ToNumber
  // calls (ToUint32/ToNumber) and the RangeError check run first, then
  // configurable/enumerable/writable validation.
  if (AObject is TJSArray) and AObject.IsArrayObject and (AName = 'length') then
  begin
    if IsAccessor then
      DefineTypeError('array length cannot be accessor');
    if HasValue then
    begin
      N1 := V.ToNumber;
      N2 := V.ToNumber;
      U := JSMathToUint32(N1);
      if IsNaN(N2) or IsInfinite(N2) or (Double(U) <> N2) then
        raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
      NewLen := Int64(U);
      if HasConfigurable and C then
        DefineTypeError('array length is not configurable');
      if HasEnumerable and E then
        DefineTypeError('array length is not enumerable');
      if NewLen >= TJSArray(AObject).LengthValue then
      begin
        if not TJSArray(AObject).LengthWritable then
        begin
          if NewLen <> TJSArray(AObject).LengthValue then
            DefineTypeError('cannot change read-only array length');
          if HasWritable and W then
            DefineTypeError('cannot make read-only array length writable');
          Exit;
        end;
        TJSArray(AObject).ApplyArrayLength(NewLen, True);
        if HasWritable then
          TJSArray(AObject).LengthWritable := W;
      end
      else
      begin
        if not TJSArray(AObject).LengthWritable then
          DefineTypeError('cannot change read-only array length');
        try
          TJSArray(AObject).ApplyArrayLength(NewLen, True);
        except
          // При неудачном сокращении дескриптор с writable:false всё равно
          // применяется к length перед пробросом TypeError (ES5 15.4.5.1).
          // EN: On failed shrink, descriptor with writable:false is still applied to length
          // EN: before throwing TypeError (ES5 15.4.5.1).
          if HasWritable then
            TJSArray(AObject).LengthWritable := W;
          raise;
        end;
        if HasWritable then
          TJSArray(AObject).LengthWritable := W;
      end;
      Exit;
    end;
    if HasConfigurable and C then
      DefineTypeError('array length is not configurable');
    if HasEnumerable and E then
      DefineTypeError('array length is not enumerable');
    if HasWritable then
    begin
      if W and (not TJSArray(AObject).LengthWritable) then
        DefineTypeError('cannot make read-only array length writable');
      TJSArray(AObject).LengthWritable := W;
    end;
    Exit;
  end;

  IsArrIndex := (AObject is TJSArray) and JSArrayIndex(AName, ArrIndex);
  if IsArrIndex and (ArrIndex >= TJSArray(AObject).LengthValue) and
    (not TJSArray(AObject).LengthWritable) then
    DefineTypeError('cannot add array index beyond read-only length');

  if AObject.IsProxyObject or AObject.UsesExoticDefineOwnProperty then
  begin
    if IsAccessor then
    begin
      if not AObject.DefineAccessorPropertyEx(AName, G, S, HasGet, HasSet,
        E, HasEnumerable, C, HasConfigurable) then
        DefineTypeError('cannot define accessor property');
    end
    else
    begin
      if not AObject.DefineDataPropertyEx(AName, V, HasValue, W, HasWritable,
        E, HasEnumerable, C, HasConfigurable) then
        DefineTypeError('cannot define data property');
    end;
    Exit;
  end;
  // GetOwnProperty читается только на generic-пути: proxy/exotic ветка выше
  // не должна делать лишний observable GetOwnProperty до [[DefineOwnProperty]].
  // EN: GetOwnProperty is read only on the generic path: the proxy/exotic branch
  // EN: above must not perform an extra observable GetOwnProperty before
  // EN: [[DefineOwnProperty]].
  P := AObject.GetOwnProperty(AName);
  if P = nil then
  begin
    if not AObject.IsExtensible then
      DefineTypeError('object is not extensible');
    if IsAccessor then
    begin
      if not AObject.DefineAccessorProperty(AName, G, S, E, C) then
        DefineTypeError('cannot define accessor property');
      AObject.PropertyDefined(AName, nil, True);
    end
    else
    begin
      if not AObject.DefineDataPropertyEx(AName, V, HasValue, W, HasWritable,
        E, HasEnumerable, C, HasConfigurable) then
        DefineTypeError('cannot define data property');
      AObject.PropertyDefined(AName, V, False);
    end;
    SyncArrayLength;
    Exit;
  end;

  if not P.Configurable then
  begin
    if HasConfigurable and C then
      DefineTypeError('cannot redefine non-configurable property');
    if HasEnumerable and (E <> P.Enumerable) then
      DefineTypeError('cannot change enumerable of non-configurable property');
    if IsGeneric then
      Exit;
    if IsData and (P.Kind <> jpkData) then
      DefineTypeError('cannot change accessor property to data');
    if IsAccessor and (P.Kind <> jpkAccessor) then
      DefineTypeError('cannot change data property to accessor');
    if P.Kind = jpkData then
    begin
      if not P.Writable then
      begin
        if HasWritable and W then
          DefineTypeError('cannot make non-writable property writable');
        if HasValue and (not SameValueJS(P.Value, V)) then
          DefineTypeError('cannot change value of non-writable property');
      end;
      if HasValue then
        P.Value := V;
      if HasWritable then
        P.Writable := W;
      // mapped arguments: value обновляет параметр, writable:false рвёт map.
      // EN: mapped arguments: value updates the parameter, writable:false
      // breaks the map.
      if HasValue then
        AObject.PropertyDefined(AName, V, False)
      else if HasWritable then
        AObject.PropertyDefined(AName, nil, False);
    end
    else
    begin
      PG := P.Getter;
      PS := P.Setter;
      if PG = nil then
        PG := FHeap.Undefined;
      if PS = nil then
        PS := FHeap.Undefined;
      if HasGet and (not SameValueJS(PG, G)) then
        DefineTypeError('cannot change getter of non-configurable property');
      if HasSet and (not SameValueJS(PS, S)) then
        DefineTypeError('cannot change setter of non-configurable property');
    end;
    Exit;
  end;

  if IsData and (P.Kind = jpkAccessor) then
  begin
    P.Kind := jpkData;
    P.Getter := nil;
    P.Setter := nil;
    P.Writable := False;
    P.Value := FHeap.Undefined;
  end
  else if IsAccessor and (P.Kind = jpkData) then
  begin
    P.Kind := jpkAccessor;
    P.Value := nil;
    P.Writable := False;
    P.Getter := FHeap.Undefined;
    P.Setter := FHeap.Undefined;
  end;

  if IsData then
  begin
    if HasValue then
      P.Value := V;
    if HasWritable then
      P.Writable := W;
    if HasValue then
      AObject.PropertyDefined(AName, V, False)
    else if HasWritable then
      AObject.PropertyDefined(AName, nil, False);
  end
  else if IsAccessor then
  begin
    if HasGet then
      P.Getter := G;
    if HasSet then
      P.Setter := S;
    AObject.PropertyDefined(AName, nil, True);
  end;
  if HasEnumerable then
    P.Enumerable := E;
  if HasConfigurable then
    P.Configurable := C;
  SyncArrayLength;
end;

// Общий путь Object.create(Object, props) и Object.defineProperties: все
// собственные имена props, каждый descriptor обязан быть объектом.
// EN: Common path for Object.create(Object, props) and Object.defineProperties:
// EN: all own prop names, each descriptor must be an object.
procedure TJSStdlib.DefinePropertiesFromObject(AObject, AProps: TJSObject);
var
  I: Integer;
  P: TJSProperty;
  Desc: TJSValue;
  Keys: TJSStringList;
  Key: UnicodeString;
begin
  Keys := TJSStringList.Create;
  try
    AProps.CollectOwnKeys(Keys);
    for I := 0 to Keys.Count - 1 do
    begin
      Key := Keys.NameAt(I);
      P := AProps.GetOwnProperty(Key);
      if P = nil then
        Continue;
      if not P.Enumerable then
        Continue;
      Desc := AProps.Get(Key);
      if not Desc.IsObject then
        raise EJSThrow.Create('TypeError: property descriptor must be an object',
          nil, 0, 0);
      DefineOneProperty(AObject, Key, TJSObject(Desc));
    end;
  finally
    Keys.Free;
  end;
end;

function TJSStdlib.FunctionToString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Name: UnicodeString;
  Fn: TJSFunction;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: Function.prototype.toString on non-function', nil, 0, 0);
  Fn := TJSFunction(AThis);
  // Bound-функция: NativeFunction string без имени (имя "bound fn" содержит
  // пробел и нарушает NativeFunction grammar).
  // EN: Bound function: an unnamed NativeFunction string (the name "bound fn"
  // contains a space and violates NativeFunction grammar).
  if Fn.FunctionKind = jfkBound then
    Exit(FHeap.NewString('function () { [native code] }'));
  // Script-функция/метод/аксессор/конструктор класса возвращает точный
  // исходный срез; native/bound/без SourceText — валидный NativeFunction.
  // EN: A script function/method/accessor/class constructor returns its exact
  // source slice; native/bound/without SourceText use a valid NativeFunction.
  if (Fn.Proto <> nil) and (Fn.Proto.SourceText <> '') then
    Exit(FHeap.NewString(Fn.Proto.SourceText));
  Name := Fn.Get('name').ToString;
  if Name = 'undefined' then Name := '';
  // Private-имена (#f) не входят в NativeFunction grammar; без сохранённого
  // source span отдаём валидную безымянную NativeFunction-строку.
  // EN: Private names (#f) are not valid NativeFunction identifiers; without a
  // retained source span emit a valid unnamed NativeFunction string.
  if (Name <> '') and (Name[1] = '#') then
    Name := '';
  Result := FHeap.NewString('function ' + Name + '() { [native code] }');
end;

function TJSStdlib.GlobalEncodeComponent(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentEncode(ArgAt(AArgs, 0, FHeap.Undefined).ToString, True));
end;

function TJSStdlib.GlobalEncodeURI(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentEncode(ArgAt(AArgs, 0, FHeap.Undefined).ToString, False));
end;

function TJSStdlib.GlobalDecodeComponent(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentDecode(
    ArgAt(AArgs, 0, FHeap.Undefined).ToString, True));
end;

function TJSStdlib.GlobalDecodeURI(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentDecode(
    ArgAt(AArgs, 0, FHeap.Undefined).ToString, False));
end;

function TJSStdlib.GlobalEscape(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(EscapeString(ArgAt(AArgs, 0, FHeap.Undefined).ToString));
end;

function TJSStdlib.GlobalUnescape(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(UnescapeString(ArgAt(AArgs, 0, FHeap.Undefined).ToString));
end;

function TJSStdlib.ObjectDefineProperties(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
begin
  if (AArgs.Count < 2) or (not AArgs.ValueAt(0).IsObject) then
    raise EJSThrow.Create('TypeError: invalid arguments to defineProperties', nil, 0, 0);
  Obj := TJSObject(AArgs.ValueAt(0));
  DefinePropertiesFromObject(Obj, ToObjectValue(AArgs.ValueAt(1)));
  Result := Obj;
end;

function TJSStdlib.ObjectGetOwnPropertyDescriptor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  P: TJSProperty;
  Desc: TJSObject;
  Key: UnicodeString;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  Key := ArgAt(AArgs, 1, FHeap.Undefined).PropertyKey;
  if (Obj is TJSArray) and Obj.IsArrayObject and (Key = 'length') then
  begin
    Desc := FHeap.NewObject(FHeap.ObjectPrototype);
    Desc.DefineDataProperty('value', FHeap.NewNumber(TJSArray(Obj).LengthValue),
      True, True, True);
    Desc.DefineDataProperty('writable',
      FHeap.NewBoolean(TJSArray(Obj).LengthWritable), True, True, True);
    Desc.DefineDataProperty('enumerable', FHeap.FalseValue, True, True, True);
    Desc.DefineDataProperty('configurable', FHeap.FalseValue, True, True, True);
    Exit(Desc);
  end;
  P := Obj.GetOwnProperty(Key);
  if P = nil then
    Exit(FHeap.Undefined);
  Desc := FHeap.NewObject(FHeap.ObjectPrototype);
  if P.Kind = jpkData then
  begin
    Desc.DefineDataProperty('value', P.Value, True, True, True);
    Desc.DefineDataProperty('writable', FHeap.NewBoolean(P.Writable), True, True, True);
  end
  else
  begin
    if P.Getter <> nil then
      Desc.DefineDataProperty('get', P.Getter, True, True, True)
    else
      Desc.DefineDataProperty('get', FHeap.Undefined, True, True, True);
    if P.Setter <> nil then
      Desc.DefineDataProperty('set', P.Setter, True, True, True)
    else
      Desc.DefineDataProperty('set', FHeap.Undefined, True, True, True);
  end;
  Desc.DefineDataProperty('enumerable', FHeap.NewBoolean(P.Enumerable), True, True, True);
  Desc.DefineDataProperty('configurable', FHeap.NewBoolean(P.Configurable), True, True, True);
  Result := Desc;
end;


function TJSStdlib.ObjectPreventExtensions(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.Undefined);
  if not AArgs.ValueAt(0).IsObject then
    Exit(AArgs.ValueAt(0));
  if not TJSObject(AArgs.ValueAt(0)).PreventExtensions then
    raise EJSThrow.Create('TypeError: cannot prevent extensions', nil, 0, 0);
  Result := AArgs.ValueAt(0);
end;

function TJSStdlib.ObjectIsExtensible(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(FHeap.FalseValue);
  Result := FHeap.NewBoolean(TJSObject(AArgs.ValueAt(0)).IsExtensible);
end;

function TJSStdlib.ObjectSeal(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  P: TJSProperty;
  Names: TJSStringList;
  Key: UnicodeString;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(ArgAt(AArgs, 0, FHeap.Undefined));
  Obj := TJSObject(AArgs.ValueAt(0));
  if not Obj.PreventExtensions then
    raise EJSThrow.Create('TypeError: cannot seal object', nil, 0, 0);
  if Obj is TJSArray then
    TJSArray(Obj).LengthWritable := False;
  Names := TJSStringList.Create;
  try
    Obj.CollectOwnKeys(Names);
    for I := 0 to Names.Count - 1 do
    begin
      Key := Names.NameAt(I);
      P := Obj.GetOwnProperty(Key);
      if P = nil then
        Continue;
      if P.Kind = jpkData then
      begin
        if not Obj.DefineDataPropertyEx(Key, FHeap.Undefined, False, False,
          False, False, False, False, True) then
          DefineTypeError('cannot seal object');
      end
      else if not Obj.DefineAccessorPropertyEx(Key, FHeap.Undefined,
        FHeap.Undefined, False, False, False, False, False, True) then
        DefineTypeError('cannot seal object');
    end;
  finally
    Names.Free;
  end;
  Result := Obj;
end;

function TJSStdlib.ObjectFreeze(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  P: TJSProperty;
  Names: TJSStringList;
  Key: UnicodeString;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(ArgAt(AArgs, 0, FHeap.Undefined));
  Obj := TJSObject(AArgs.ValueAt(0));
  if not Obj.PreventExtensions then
    raise EJSThrow.Create('TypeError: cannot freeze object', nil, 0, 0);
  if Obj is TJSArray then
    TJSArray(Obj).LengthWritable := False;
  // Module namespace — exotic [[DefineOwnProperty]]: попытка сделать
  // export-свойство non-writable обязана дать TypeError.
  // EN: Module namespace has exotic [[DefineOwnProperty]]: attempting to make
  // an export property non-writable must throw TypeError.
  if Obj.UsesExoticDefineOwnProperty and (Obj.ClassName = 'Module') then
  begin
    Names := TJSStringList.Create;
    try
      Obj.CollectOwnKeys(Names);
      for I := 0 to Names.Count - 1 do
      begin
        Key := Names.NameAt(I);
        P := Obj.GetOwnProperty(Key);
        if P = nil then
          Continue;
        if P.Kind = jpkData then
        begin
          if not Obj.DefineDataPropertyEx(Key, P.Value, False, False, True,
            P.Enumerable, True, False, True) then
            DefineTypeError('cannot freeze module namespace');
        end
        else if not Obj.DefineAccessorPropertyEx(Key, P.Getter, P.Setter,
          False, False, P.Enumerable, True, False, True) then
          DefineTypeError('cannot freeze module namespace');
      end;
    finally
      Names.Free;
    end;
    Result := Obj;
    Exit;
  end;
  Names := TJSStringList.Create;
  try
    Obj.CollectOwnKeys(Names);
    for I := 0 to Names.Count - 1 do
    begin
      Key := Names.NameAt(I);
      P := Obj.GetOwnProperty(Key);
      if P = nil then
        Continue;
      if P.Kind = jpkData then
      begin
        if not Obj.DefineDataPropertyEx(Key, FHeap.Undefined, False, False,
          True, False, False, False, True) then
          DefineTypeError('cannot freeze object');
      end
      else if not Obj.DefineAccessorPropertyEx(Key, FHeap.Undefined,
        FHeap.Undefined, False, False, False, False, False, True) then
        DefineTypeError('cannot freeze object');
    end;
  finally
    Names.Free;
  end;
  Result := Obj;
end;

function TJSStdlib.ObjectIsSealed(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  P: TJSProperty;
  Names: TJSStringList;
  Key: UnicodeString;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(FHeap.TrueValue);
  Obj := TJSObject(AArgs.ValueAt(0));
  if Obj.IsExtensible then
    Exit(FHeap.FalseValue);
  Names := TJSStringList.Create;
  try
    Obj.CollectOwnKeys(Names);
    for I := 0 to Names.Count - 1 do
    begin
      Key := Names.NameAt(I);
      P := Obj.GetOwnProperty(Key);
      if P = nil then
        Continue;
      if P.Configurable then
        Exit(FHeap.FalseValue);
    end;
  finally
    Names.Free;
  end;
  Result := FHeap.TrueValue;
end;

function TJSStdlib.ObjectIsFrozen(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  P: TJSProperty;
  Names: TJSStringList;
  Key: UnicodeString;
  Frozen: Boolean;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(FHeap.TrueValue);
  Obj := TJSObject(AArgs.ValueAt(0));
  if Obj.IsExtensible then
    Exit(FHeap.FalseValue);
  if (Obj is TJSArray) and TJSArray(Obj).LengthWritable then
    Exit(FHeap.FalseValue);
  if Obj.UsesExoticDefineOwnProperty and (Obj.ClassName = 'Module') then
  begin
    Frozen := True;
    Names := TJSStringList.Create;
    try
      Obj.CollectOwnKeys(Names);
      for I := 0 to Names.Count - 1 do
      begin
        Key := Names.NameAt(I);
        P := Obj.GetOwnProperty(Key);
        if P = nil then
          Continue;
        if P.Configurable or ((P.Kind = jpkData) and P.Writable) then
        begin
          Frozen := False;
          Break;
        end;
      end;
    finally
      Names.Free;
    end;
    if Frozen then
      Exit(FHeap.TrueValue)
    else
      Exit(FHeap.FalseValue);
  end;
  Frozen := True;
  Names := TJSStringList.Create;
  try
    Obj.CollectOwnKeys(Names);
    for I := 0 to Names.Count - 1 do
    begin
      Key := Names.NameAt(I);
      P := Obj.GetOwnProperty(Key);
      if P = nil then
        Continue;
      if P.Configurable or ((P.Kind = jpkData) and P.Writable) then
      begin
        Frozen := False;
        Break;
      end;
    end;
  finally
    Names.Free;
  end;
  Result := FHeap.NewBoolean(Frozen);
end;

function TJSStdlib.EvalFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.Undefined);
  if not AArgs.ValueAt(0).IsString then
    Exit(AArgs.ValueAt(0));
  Result := FVM.EvalIndirect(AArgs.ValueAt(0).StringValue);
end;

function TJSStdlib.FunctionConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  Params, BodyText, Sep: UnicodeString;
  Fn: TJSFunction;
  Proto: TJSObject;
begin
  Params := '';
  BodyText := '';
  if AArgs.Count > 0 then
  begin
    for I := 0 to AArgs.Count - 2 do
    begin
      if I > 0 then
        Params := Params + ',';
      Params := Params + AArgs.ValueAt(I).ToString;
    end;
    BodyText := AArgs.ValueAt(AArgs.Count - 1).ToString;
  end;
  Result := FVM.CreateFunctionFromSource(Params, BodyText);
  // prototype читается только после успешного парсинга (DeferPrototypeLookup
  // на конструкторе) и учитывает subclass newTarget.
  // EN: prototype is read only after successful parsing (DeferPrototypeLookup
  // on the constructor) and honors a subclass newTarget.
  if FHeap.NativeConstructing and (Result is TJSFunction) then
  begin
    Fn := TJSFunction(Result);
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      FHeap.FunctionPrototype);
    Fn.Prototype := Proto;
  end;
end;

function TJSStdlib.GlobalParseInt(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
  I, Radix, Digit, Sign: Integer;
  R64: Int64;
  Value: Double;
  HasDigit, Neg: Boolean;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.NewNumber(NaN));
  S := JSTrim(AArgs.ValueAt(0).ToString);
  Neg := False;
  I := 1;
  if (S <> '') and ((S[1] = '+') or (S[1] = '-')) then
  begin
    Neg := S[1] = '-';
    Inc(I);
  end;
  Radix := 0;
  if AArgs.Count > 1 then
  begin
    // Radix приводится по ToInt32: NaN/Infinity -> 0, огромные значения
    // редуцируются по модулю 2^32 (parseInt("11", Infinity) -> radix 10).
    // EN: Radix uses ToInt32: NaN/Infinity -> 0, huge values wrap modulo
    // 2^32 (parseInt("11", Infinity) -> radix 10).
    R64 := JSStdToInt32(AArgs.ValueAt(1).ToNumber);
    if (R64 <> 0) and ((R64 < 2) or (R64 > 36)) then
      Exit(FHeap.NewNumber(NaN));
    Radix := Integer(R64);
  end;
  if (I + 1 <= Length(S)) and (S[I] = '0') and ((S[I + 1] = 'x') or (S[I + 1] = 'X')) then
  begin
    if Radix = 0 then
      Radix := 16;
    if Radix = 16 then
      Inc(I, 2);
  end
  else if Radix = 0 then
    Radix := 10;
  Value := 0;
  HasDigit := False;
  while I <= Length(S) do
  begin
    if (S[I] >= '0') and (S[I] <= '9') then
      Digit := Ord(S[I]) - Ord('0')
    else if (S[I] >= 'a') and (S[I] <= 'z') then
      Digit := Ord(S[I]) - Ord('a') + 10
    else if (S[I] >= 'A') and (S[I] <= 'Z') then
      Digit := Ord(S[I]) - Ord('A') + 10
    else
      Break;
    if Digit >= Radix then
      Break;
    Value := Value * Radix + Digit;
    HasDigit := True;
    Inc(I);
  end;
  if not HasDigit then
    Exit(FHeap.NewNumber(NaN));
  if Neg then
    Value := -Value;
  Result := FHeap.NewNumber(Value);
end;

function TJSStdlib.GlobalParseFloat(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, T: UnicodeString;
  I, Start, SaveI, ExpStart: Integer;
  FS: TFormatSettings;
  V: Double;
  HasDigit: Boolean;
begin
  if AArgs.Count = 0 then
    Exit(FHeap.NewNumber(NaN));
  S := JSTrim(AArgs.ValueAt(0).ToString);
  if S = '' then
    Exit(FHeap.NewNumber(NaN));
  Start := 1;
  if (S[1] = '+') or (S[1] = '-') then
    Start := 2;
  if Copy(S, Start, 8) = 'Infinity' then
  begin
    if S[1] = '-' then
      Exit(FHeap.NewNumber(-Infinity));
    Exit(FHeap.NewNumber(Infinity));
  end;
  I := Start;
  HasDigit := False;
  while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do
  begin
    HasDigit := True;
    Inc(I);
  end;
  if (I <= Length(S)) and (S[I] = '.') then
  begin
    Inc(I);
    while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do
    begin
      HasDigit := True;
      Inc(I);
    end;
  end;
  if HasDigit and (I <= Length(S)) and ((S[I] = 'e') or (S[I] = 'E')) then
  begin
    // Экспонента поглощается только при наличии хотя бы одной цифры после
    // необязательного знака; иначе позиция откатывается к 'e' (parseFloat("1ex") = 1).
    // EN: The exponent is consumed only when at least one digit follows the
    // optional sign; otherwise roll back to 'e' (parseFloat("1ex") = 1).
    SaveI := I;
    Inc(I);
    if (I <= Length(S)) and ((S[I] = '+') or (S[I] = '-')) then
      Inc(I);
    ExpStart := I;
    while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do
      Inc(I);
    if I = ExpStart then
      I := SaveI;
  end;
  if not HasDigit then
    Exit(FHeap.NewNumber(NaN));
  T := Copy(S, 1, I - 1);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  if TryStrToFloat(UTF8Encode(T), V, FS) then
    Result := FHeap.NewNumber(V)
  else
    Result := FHeap.NewNumber(NaN);
end;

function TJSStdlib.GlobalIsNaN(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: Double;
begin
  if AArgs.Count = 0 then
    V := NaN
  else
    V := AArgs.ValueAt(0).ToNumber;
  Result := FHeap.NewBoolean(IsNaN(V));
end;

function TJSStdlib.GlobalIsFinite(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: Double;
begin
  if AArgs.Count = 0 then
    V := NaN
  else
    V := AArgs.ValueAt(0).ToNumber;
  Result := FHeap.NewBoolean((not IsNaN(V)) and (not IsInfinite(V)));
end;

function ArgAt(AArgs: TJSValueList; AIndex: Integer; ADefault: TJSValue): TJSValue;
begin
  if AIndex < AArgs.Count then
    Result := AArgs.ValueAt(AIndex)
  else
    Result := ADefault;
end;

// ES5 ToUint32 для length array-like объектов (0..2^32-1).
// ToLength для generic Array-методов: отрицательное/NaN -> 0, Infinity
// ограничивается безопасным максимумом.
// EN: ES5 ToUint32 for array-like length (0..2^32-1).
// EN: ToLength for generic Array methods: negative/NaN -> 0, Infinity
// EN: is clamped to a safe maximum.
function ArrayLikeLength(AObject: TJSObject): Int64;
var
  N, D: Double;
begin
  N := AObject.Get('length').ToNumber;
  if IsNaN(N) or (N <= 0) then
    Exit(0);
  if IsInfinite(N) then
    Exit(9007199254740991);
  D := ESFloor(N);
  if D > 9007199254740991.0 then
    D := 9007199254740991.0;
  Result := Int64(Trunc(D));
end;

// ES2015 ToLength для новых Array-методов: значения до 2^53-1 сохраняются
// (в отличие от ES5 ToUint32), Infinity ограничивается максимумом.
// EN: ES2015 ToLength for new Array methods: values up to 2^53-1 are preserved
// EN: (unlike ES5 ToUint32); Infinity is clamped to the maximum.
function ArrayLikeToLength(AObject: TJSObject): Int64;
var
  N, D: Double;
begin
  N := AObject.Get('length').ToNumber;
  if IsNaN(N) or (N <= 0) then
    Exit(0);
  if IsInfinite(N) then
    Exit(9007199254740991);
  D := ESFloor(N);
  if D > 9007199254740991.0 then
    D := 9007199254740991.0;
  Result := Int64(Trunc(D));
end;

// Для разреженных array-like с огромным length итерация только по реально
// существующим индексам сохраняет наблюдаемое поведение и не зависает.
// EN: For sparse array-like with huge length, iterating only over actually existing
// EN: indices preserves observable behavior and avoids hanging.
// Разбирает каноническое десятичное имя индекса в Int64 (включая значения
// больше 2^32-2): нужно для разреженных array-like с length вплоть до 2^53-1.
// EN: Parses a canonical decimal index name into Int64 (including values above
// EN: 2^32-2): needed for sparse array-likes with length up to 2^53-1.
function ParseIndexKey(const AName: UnicodeString; out AIndex: Int64): Boolean;
var
  I, D: Integer;
begin
  AIndex := 0;
  if AName = '' then
    Exit(False);
  if (Length(AName) > 1) and (AName[1] = '0') then
    Exit(False);
  for I := 1 to Length(AName) do
  begin
    if (AName[I] < '0') or (AName[I] > '9') then
      Exit(False);
    D := Ord(AName[I]) - Ord('0');
    if AIndex > (9007199254740991 - D) div 10 then
      Exit(False);
    AIndex := AIndex * 10 + D;
  end;
  Result := True;
end;

function EffectiveArrayLikeLength(AObject: TJSObject; ALen: Int64): Int64;
var
  I: Integer;
  MaxIdx: Int64;
  Idx: Int64;
  P: TJSProperty;
  O: TJSObject;
begin
  if ALen <= 1000000 then
    Exit(ALen);
  // Proxy не хранит собственные Properties (они на target), поэтому
  // спарсенная эвристика к нему неприменима: длина должна пройти через
  // ToLength, иначе map/slice/reverse получат Len=0 и не дойдут до trap-ов.
  // EN: A Proxy has no own Properties (they live on the target), so the sparse
  // EN: heuristic does not apply: length must go through ToLength, otherwise
  // EN: map/slice/reverse get Len=0 and never reach the traps.
  if AObject.IsProxyObject then
    Exit(ALen);
  // Dense-элементы не видны в Properties: материализуем их перед скан-ом
  // (только для объектов с length > 1e6, поэтому обычные массивы не затронуты).
  // EN: Dense elements are invisible in Properties: materialize them before
  // scanning (only for objects with length > 1e6, so normal arrays are unaffected).
  if (AObject is TJSArray) and TJSArray(AObject).DenseStorage then
    TJSArray(AObject).DisableDenseStorage;
  MaxIdx := -1;
  O := AObject;
  while O <> nil do
  begin
    for I := 0 to O.Properties.Count - 1 do
    begin
      P := O.Properties.PropAt(I);
      if ParseIndexKey(P.Name, Idx) and (Idx > MaxIdx) then
        MaxIdx := Idx;
    end;
    O := O.GetPrototypeForTraversal;
  end;
  if MaxIdx + 1 < ALen then
    Result := MaxIdx + 1
  else
    Result := ALen;
end;

// Array.prototype.flat: рекурсивно копирует элементы массивов, удаляя holes;
// не-массивы добавляются как есть. ADepth=0 означает «не раскрывать».
// EN: Array.prototype.flat: recursively copies array elements, removing holes;
// non-arrays are appended as-is. ADepth=0 means "do not flatten".
// ArraySpeciesCreate: для настоящего Array учитывает constructor[Symbol.species];
// иначе (generic array-like) создаёт обычный Array. Результат конструктора
// обязан быть объектом.
// EN: ArraySpeciesCreate: for a real Array it honors
// constructor[Symbol.species]; for a generic array-like it creates an ordinary
// Array. The constructor result must be an object.
function TJSStdlib.ArraySpeciesCreate(const AObject: TJSObject;
  ALength: Int64): TJSObject;
var
  C, S, V: TJSValue;
  Args: TJSValueList;
  RealmC: TJSRealm;
begin
  if not AObject.IsArrayObject then
  begin
    if ALength > 4294967295 then
      raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
    Exit(FHeap.NewArray(FHeap.ArrayPrototype));
  end;
  C := AObject.Get('constructor');
  if C.IsObject then
  begin
    if (C is TJSFunction) and TJSFunction(C).IsConstructor then
    begin
      RealmC := FHeap.GetFunctionRealm(C);
      if (RealmC <> nil) and (RealmC <> FHeap.CurrentRealm) and
        (C = RealmC.ArrayCtor) then
        C := FHeap.Undefined;
    end;
    if not C.IsUndefined then
    begin
      S := TJSObject(C).Get(FHeap.SymbolSpecies.StringValue);
      if S.IsNull then
        C := FHeap.Undefined
      else
        C := S;
    end;
  end;
  if C.IsUndefined then
  begin
    if ALength > 4294967295 then
      raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
    Exit(FHeap.NewArray(FHeap.ArrayPrototype));
  end;
  if (not (C is TJSFunction)) or (not TJSFunction(C).IsConstructor) then
    raise EJSThrow.Create('TypeError: array species constructor is not a constructor',
      nil, 0, 0);
  Args := TJSValueList.Create;
  try
    Args.AddValue(FHeap.NewNumber(ALength));
    V := FVM.ConstructScriptFunction(TJSFunction(C), Args);
  finally
    Args.Free;
  end;
  if not V.IsObject then
    raise EJSThrow.Create('TypeError: array species constructor returned non-object',
      nil, 0, 0);
  Result := TJSObject(V);
end;

// Собирает уникальные lower-индексы пар (i, Len-1-i) для разреженного
// reverse: только пары, где у объекта/прототипа есть свойство хотя бы с одной
// стороны. Список отсортирован по возрастанию lower.
// EN: Collects unique lower indices of (i, Len-1-i) pairs for sparse reverse:
// only pairs where the object/prototype has a property on at least one side.
// The list is sorted by ascending lower.
procedure TJSStdlib.CollectSparseReversePairs(AObject: TJSObject;
  ALen: Int64; AList: TJSValueList);
var
  O: TJSObject;
  I, K: Integer;
  Idx, Lower: Int64;
  P: TJSProperty;
  Cur: Double;
  V: TJSValue;
begin
  O := AObject;
  while O <> nil do
  begin
    for I := 0 to O.Properties.Count - 1 do
    begin
      P := O.Properties.PropAt(I);
      if not ParseIndexKey(P.Name, Idx) then
        Continue;
      if Idx >= ALen then
        Continue;
      Lower := Idx;
      if ALen - 1 - Idx < Lower then
        Lower := ALen - 1 - Idx;
      if Lower >= ALen div 2 then
        Continue;
      K := 0;
      while K < AList.Count do
      begin
        Cur := AList.ValueAt(K).NumberValue;
        if Cur = Double(Lower) then
          Break;
        if Cur > Double(Lower) then
        begin
          V := FHeap.NewNumber(Lower);
          AList.Insert(K, Pointer(V));
          Break;
        end;
        Inc(K);
      end;
      if K = AList.Count then
      begin
        V := FHeap.NewNumber(Lower);
        AList.AddValue(V);
      end;
    end;
    O := O.GetPrototypeForTraversal;
  end;
end;

procedure TJSStdlib.SetSpeciesResultLength(AObject: TJSObject; ALen: Int64);
var
  V, Fn, R: TJSValue;
  State: TJSProxyState;
  Args: TJSValueList;
  P, P2: TJSProperty;
begin
  V := FHeap.NewNumber(ALen);
  if AObject is TJSProxy then
  begin
    State := TJSProxy(AObject).State;
    State.Check;
    Fn := State.Trap('set');
    if Fn is TJSFunction then
    begin
      Args := TJSValueList.Create;
      try
        Args.AddValue(State.Target);
        Args.AddValue(FHeap.NewString('length'));
        Args.AddValue(V);
        Args.AddValue(AObject);
        R := State.VM.CallScript(TJSFunction(Fn), State.Handler, Args);
      finally
        Args.Free;
      end;
      if not R.ToBoolean then
        raise EJSThrow.Create('TypeError: proxy set returned false', nil, 0, 0);
      P := State.TargetOwnProperty('length');
      if (P <> nil) and (not P.Configurable) then
      begin
        if (P.Kind = jpkData) and (not P.Writable) then
          raise EJSThrow.Create('TypeError: proxy set violates non-writable property',
            nil, 0, 0);
        if (P.Kind = jpkAccessor) and
          ((P.Setter = nil) or P.Setter.IsUndefined) then
          raise EJSThrow.Create('TypeError: proxy set violates accessor property',
            nil, 0, 0);
      end;
      Exit;
    end;
    P := State.TargetOwnProperty('length');
    if (P <> nil) and (P.Kind = jpkData) and P.Writable then
    begin
      P2 := AObject.GetOwnProperty('length');
      if P2 = nil then
      begin
        if not AObject.DefineDataProperty('length', V, True, True, True) then
          raise EJSThrow.Create('TypeError: cannot set array result length',
            nil, 0, 0);
      end
      else if not AObject.DefineDataProperty('length', V, P2.Writable,
        P2.Enumerable, P2.Configurable) then
        raise EJSThrow.Create('TypeError: cannot set array result length',
          nil, 0, 0);
      Exit;
    end;
    State.Put('length', V, AObject, True);
    Exit;
  end;
  AObject.Put('length', V, True);
end;

// CreateDataProperty для результата species; не задевает prototype setters.
// EN: CreateDataProperty for a species result; bypasses prototype setters.
procedure TJSStdlib.AddArrayLikeResult(AObject: TJSObject; AIndex: Int64;
  AValue: TJSValue);
begin
  if not AObject.DefineDataPropertyEx(IntToStr(AIndex), AValue, True,
    True, True, True, True, True, True) then
    raise EJSThrow.Create('TypeError: cannot create array result property',
      nil, 0, 0);
end;

procedure TJSStdlib.FlattenInto(const AValue: TJSValue; ADepth: Int64;
  ATarget: TJSObject; var AIndex: Int64);
var
  I, Len: Int64;
  V: TJSValue;
  O: TJSObject;
begin
  // depth=0 означает «не раскрывать»: элемент (даже массив) добавляется как есть.
  // EN: depth=0 means "do not flatten": the element (even an array) is appended as-is.
  if ADepth = 0 then
  begin
    AddArrayLikeResult(ATarget, AIndex, AValue);
    Inc(AIndex);
    Exit;
  end;
  if not (AValue.IsObject and TJSObject(AValue).IsArrayObject) then
  begin
    AddArrayLikeResult(ATarget, AIndex, AValue);
    Inc(AIndex);
    Exit;
  end;
  O := TJSObject(AValue);
  Len := ArrayLikeToLength(O);
  for I := 0 to Len - 1 do
  begin
    if not O.HasProperty(IntToStr(I)) then
      Continue;
    V := O.Get(IntToStr(I));
    if (ADepth > 0) and V.IsObject and TJSObject(V).IsArrayObject then
      Self.FlattenInto(V, ADepth - 1, ATarget, AIndex)
    else
    begin
      AddArrayLikeResult(ATarget, AIndex, V);
      Inc(AIndex);
    end;
  end;
end;

// ES2015 IsConcatSpreadable: explicit @@isConcatSpreadable wins over Array.isArray.
// EN: ES2015 IsConcatSpreadable: explicit @@isConcatSpreadable wins over Array.isArray.
function TJSStdlib.IsConcatSpreadable(const AValue: TJSValue): Boolean;
var
  V: TJSValue;
begin
  if not AValue.IsObject then
    Exit(False);
  V := TJSObject(AValue).Get(FHeap.SymbolIsConcatSpreadable.StringValue);
  if not V.IsUndefined then
    Exit(V.ToBoolean);
  Result := TJSObject(AValue).IsArrayObject;
end;

function TJSStdlib.ArrayCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TArrayOp;
  Obj: TJSObject;
  OutArr, OtherArr: TJSArray;
  OutObj: TJSObject;
  OtherObj: TJSObject;
  OtherLen: Int64;
  IterLen, SearchLen: Int64;
  SparseList: TJSValueList;
  SparseN: Integer;
  Fn, ThisArg, V, V2, Acc, Key: TJSValue;
  I, J, StartPos, EndPos, Len, OutCount, DelCount, ItemCount, NewLen: Int64;
  UndefinedCount, Depth: Int64;
  CallArgs: TJSValueList;
  Keep: Boolean;
  CallResult, M: TJSValue;
  SortVals: TJSValueList;
  TempVals: TJSValueList;
  Cmp: Int64;
  S: UnicodeString;
  HasLower, HasUpper: Boolean;
begin
  Op := TArrayOp(PtrInt(AUserData));
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: array method on null/undefined', nil, 0, 0);
  // comparefn валидируется до ToObject/LengthOfArrayLike (toSorted/comparefn-
  // not-a-function ожидает TypeError раньше доступа к length).
  // EN: comparefn is validated before ToObject/LengthOfArrayLike (toSorted's
  // comparefn-not-a-function expects TypeError before length access).
  if (Op in [aoSort, aoToSorted]) and (AArgs.Count > 0) and
    (not AArgs.ValueAt(0).IsUndefined) and
    (not (AArgs.ValueAt(0) is TJSFunction)) then
    raise EJSThrow.Create('TypeError: comparator is not a function', nil, 0, 0);
  // Generic Array-методы применяют ToObject к примитивному this.
  // EN: Generic Array methods apply ToObject to a primitive this.
  Obj := ToObjectValue(AThis);
  Len := ArrayLikeToLength(Obj);
  // Разреженная оптимизация только для не-proxy объектов: IterLen не меняет
  // наблюдаемую длину Len, а ограничивает обход диапазоном до максимального
  // существующего индекса.
  // EN: Sparse optimization for non-proxy objects only: IterLen does not change
  // the observable Len and bounds iteration by the highest existing index.
  IterLen := EffectiveArrayLikeLength(Obj, Len);
  case Op of
    // ES2015 Array.prototype.find/findIndex: callback вызывается для каждого
    // индекса, включая holes (значение undefined), с thisArg.
    // EN: ES2015 Array.prototype.find/findIndex: callback runs for every index,
    // EN: including holes (value undefined), with thisArg.
    aoFind, aoFindIndex:
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        for I := 0 to Len - 1 do
        begin
          V := Obj.Get(IntToStr(I));
          CallArgs := TJSValueList.Create;
          try
            CallArgs.AddValue(V);
            CallArgs.AddValue(FHeap.NewNumber(I));
            CallArgs.AddValue(Obj);
            V2 := FVM.CallScript(TJSFunction(Fn), ThisArg, CallArgs);
          finally
            CallArgs.Free;
          end;
          if V2.ToBoolean then
          begin
            if Op = aoFind then
              Result := V
            else
              Result := FHeap.NewNumber(I);
            Exit;
          end;
        end;
        if Op = aoFind then
          Result := FHeap.Undefined
        else
          Result := FHeap.NewNumber(-1);
      end;
    // ES2022 Array.prototype.at: относительный индекс, отрицательные — с конца.
    // EN: ES2022 Array.prototype.at: relative index, negative from the end.
    aoAt:
      begin
        if Len = 0 then
          Exit(FHeap.Undefined);
        I := ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0)));
        if I < 0 then
          I := Len + I;
        if (I < 0) or (I >= Len) then
          Result := FHeap.Undefined
        else
          Result := Obj.Get(IntToStr(I));
      end;
    // ES2023 findLast/findLastIndex: обход с конца, holes дают undefined.
    // EN: ES2023 findLast/findLastIndex: iterate from the end, holes yield undefined.
    aoFindLast, aoFindLastIndex:
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        I := Len - 1;
        while I >= 0 do
        begin
          V := Obj.Get(IntToStr(I));
          CallArgs := TJSValueList.Create;
          try
            CallArgs.AddValue(V);
            CallArgs.AddValue(FHeap.NewNumber(I));
            CallArgs.AddValue(Obj);
            V2 := FVM.CallScript(TJSFunction(Fn), ThisArg, CallArgs);
          finally
            CallArgs.Free;
          end;
          if V2.ToBoolean then
          begin
            if Op = aoFindLast then
              Result := V
            else
              Result := FHeap.NewNumber(I);
            Exit;
          end;
          Dec(I);
        end;
        if Op = aoFindLast then
          Result := FHeap.Undefined
        else
          Result := FHeap.NewNumber(-1);
      end;
    aoIncludes:
      begin
        // ToLength проверяется до ToInteger(fromIndex).
        // EN: ToLength is checked before ToInteger(fromIndex).
        if Len = 0 then
        begin
          Result := FHeap.FalseValue;
          Exit;
        end;
        StartPos := 0;
        if (AArgs.Count > 1) and
          (not AArgs.ValueAt(1).IsUndefined) then
          StartPos := ToIntValue(AArgs.ValueAt(1));
        if StartPos < 0 then
          StartPos := Len + StartPos;
        if StartPos < 0 then
          StartPos := 0;
        if StartPos >= Len then
        begin
          Result := FHeap.FalseValue;
          Exit;
        end;
        V := ArgAt(AArgs, 0, FHeap.Undefined);
        SearchLen := IterLen;
        for I := StartPos to SearchLen - 1 do
          if JSSameValueZero(Obj.Get(IntToStr(I)), V) then
          begin
            Result := FHeap.TrueValue;
            Exit;
          end;
        // За пределами IterLen у не-proxy нет свойств: дырка читается как
        // undefined и совпадает с искомым undefined.
        // EN: Beyond IterLen a non-proxy has no properties: a hole reads as
        // undefined and matches a searched undefined.
        if V.IsUndefined and (StartPos < Len) and (IterLen < Len) then
        begin
          Result := FHeap.TrueValue;
          Exit;
        end;
        Result := FHeap.FalseValue;
      end;
    // ES2019 flat/flatMap.
    aoFlat:
      begin
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
          Depth := 1
        else
          Depth := ToIntValue(AArgs.ValueAt(0));
        if Depth < 0 then
          Depth := 0;
        OutObj := Self.ArraySpeciesCreate(Obj, 0);
        OutCount := 0;
        for I := 0 to IterLen - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            Self.FlattenInto(Obj.Get(IntToStr(I)), Depth, OutObj, OutCount);
        Result := OutObj;
      end;
    aoFlatMap:
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        OutObj := Self.ArraySpeciesCreate(Obj, 0);
        OutCount := 0;
        for I := 0 to IterLen - 1 do
        begin
          if not Obj.HasProperty(IntToStr(I)) then
            Continue;
          V := Obj.Get(IntToStr(I));
          CallArgs := TJSValueList.Create;
          try
            CallArgs.AddValue(V);
            CallArgs.AddValue(FHeap.NewNumber(I));
            CallArgs.AddValue(Obj);
            V2 := FVM.CallScript(TJSFunction(Fn), ThisArg, CallArgs);
          finally
            CallArgs.Free;
          end;
          Self.FlattenInto(V2, 1, OutObj, OutCount);
        end;
        Result := OutObj;
      end;
    // ES2023 non-mutating array copies.
    aoToSorted:
      begin
        // ArrayCreate(len): при len > 2^32-1 бросаем RangeError до обхода.
        // EN: ArrayCreate(len): len > 2^32-1 throws RangeError before iteration.
        if Len > 4294967295 then
          raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        for I := 0 to Len - 1 do
          Self.AddArrayLikeResult(OutArr, I, Obj.Get(IntToStr(I)));
        OutArr.SetLengthValue(FHeap.NewNumber(Len));
        Self.ArrayCallback(OutArr, AArgs, Pointer(PtrInt(Ord(aoSort))));
        Result := OutArr;
      end;
    aoToReversed:
      begin
        if Len > 4294967295 then
          raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        // Get выполняется в убывающем порядке исходных индексов; holes дают
        // undefined и становятся собственными свойствами результата.
        // EN: Get runs in descending source index order; holes yield undefined
        // and become own properties of the result.
        for I := 0 to Len - 1 do
          Self.AddArrayLikeResult(OutArr, I,
            Obj.Get(IntToStr(Len - 1 - I)));
        OutArr.SetLengthValue(FHeap.NewNumber(Len));
        Result := OutArr;
      end;
    aoToSpliced:
      begin
        if AArgs.Count = 0 then
        begin
          StartPos := 0;
          DelCount := 0;
        end
        else
        begin
          StartPos := ToIntValue(AArgs.ValueAt(0));
          if StartPos < 0 then
            StartPos := Len + StartPos;
          if StartPos < 0 then
            StartPos := 0;
          if StartPos > Len then
            StartPos := Len;
          if AArgs.Count = 1 then
            DelCount := Len - StartPos
          else
            // Явный undefined -> ToInteger(undefined)=0 (не «отсутствие»).
            // EN: Explicit undefined -> ToInteger(undefined)=0 (not "absent").
            DelCount := ToIntValue(AArgs.ValueAt(1));
        end;
        if DelCount < 0 then
          DelCount := 0;
        if DelCount > Len - StartPos then
          DelCount := Len - StartPos;
        ItemCount := AArgs.Count - 2;
        if ItemCount < 0 then
          ItemCount := 0;
        NewLen := Len - DelCount + ItemCount;
        if NewLen > 9007199254740991 then
          raise EJSThrow.Create('TypeError: array length exceeds 2^53-1',
            nil, 0, 0);
        if NewLen > 4294967295 then
          raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        // Копирование через Get/CreateDataProperty: holes -> undefined,
        // результат не зависит от prototype setters.
        // EN: Copy via Get/CreateDataProperty: holes -> undefined, result is
        // independent of prototype setters.
        for I := 0 to StartPos - 1 do
          Self.AddArrayLikeResult(OutArr, I, Obj.Get(IntToStr(I)));
        for J := 0 to ItemCount - 1 do
          Self.AddArrayLikeResult(OutArr, StartPos + J,
            AArgs.ValueAt(J + 2));
        for I := StartPos + DelCount to Len - 1 do
          Self.AddArrayLikeResult(OutArr, I - DelCount + ItemCount,
            Obj.Get(IntToStr(I)));
        OutArr.SetLengthValue(FHeap.NewNumber(NewLen));
        Result := OutArr;
      end;
    aoWith:
      begin
        I := ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0)));
        if I < 0 then
          I := Len + I;
        if (I < 0) or (I >= Len) then
          raise EJSThrow.Create('RangeError: Array.prototype.with index out of range',
            nil, 0, 0);
        if Len > 4294967295 then
          raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        for J := 0 to Len - 1 do
          if J = I then
            Self.AddArrayLikeResult(OutArr, J,
              ArgAt(AArgs, 1, FHeap.Undefined))
          else
            Self.AddArrayLikeResult(OutArr, J, Obj.Get(IntToStr(J)));
        OutArr.SetLengthValue(FHeap.NewNumber(Len));
        Result := OutArr;
      end;
    aoFill:
      begin
        V := ArgAt(AArgs, 0, FHeap.Undefined);
        StartPos := ToIntValue(ArgAt(AArgs, 1, FHeap.NewNumber(0)));
        if (AArgs.Count > 2) and (not AArgs.ValueAt(2).IsUndefined) then
          EndPos := ToIntValue(AArgs.ValueAt(2))
        else
          EndPos := Len;
        if StartPos < 0 then
          StartPos := Len + StartPos;
        if StartPos < 0 then
          StartPos := 0;
        if StartPos > Len then
          StartPos := Len;
        if EndPos < 0 then
          EndPos := Len + EndPos;
        if EndPos < 0 then
          EndPos := 0;
        if EndPos > Len then
          EndPos := Len;
        for I := StartPos to EndPos - 1 do
          Obj.Put(IntToStr(I), V, True);
        Result := Obj;
      end;
    aoCopyWithin:
      begin
        StartPos := ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0)));
        if StartPos < 0 then
          StartPos := Len + StartPos;
        if StartPos < 0 then
          StartPos := 0;
        if StartPos > Len then
          StartPos := Len;
        EndPos := ToIntValue(ArgAt(AArgs, 1,
          FHeap.NewNumber(0)));
        if EndPos < 0 then
          EndPos := Len + EndPos;
        if EndPos < 0 then
          EndPos := 0;
        if EndPos > Len then
          EndPos := Len;
        if (AArgs.Count > 2) and (not AArgs.ValueAt(2).IsUndefined) then
          ItemCount := ToIntValue(AArgs.ValueAt(2))
        else
          ItemCount := Len;
        if ItemCount < 0 then
          ItemCount := Len + ItemCount;
        if ItemCount < 0 then
          ItemCount := 0;
        if ItemCount > Len then
          ItemCount := Len;
        ItemCount := ItemCount - EndPos;
        if ItemCount > Len - StartPos then
          ItemCount := Len - StartPos;
        TempVals := TJSValueList.Create;
        try
          // Сохраняем не только значения, но и наличие свойства: отсутствующий
          // источник должен удалить целевой индекс, а не записать undefined.
          // EN: Preserve presence as well as values: a missing source deletes
          // EN: the target index instead of writing undefined.
          for I := 0 to ItemCount - 1 do
            if Obj.HasProperty(IntToStr(EndPos + I)) then
              TempVals.AddValue(Obj.Get(IntToStr(EndPos + I)))
            else
              TempVals.AddValue(nil);
          for I := 0 to ItemCount - 1 do
          begin
            if TempVals.ValueAt(I) = nil then
              Obj.DeleteProperty(IntToStr(StartPos + I), True)
            else
              Obj.Put(IntToStr(StartPos + I), TempVals.ValueAt(I), True);
          end;
        finally
          TempVals.Free;
        end;
        Result := Obj;
      end;
    aoToLocaleString:
      begin
        S := '';
        for I := 0 to Len - 1 do
        begin
          if I > 0 then
            S := S + ',';
          V := Obj.Get(IntToStr(I));
          if V.IsUndefined or V.IsNull then
            Continue;
          M := GetValueProperty(V, 'toLocaleString');
          if not (M is TJSFunction) then
            raise EJSThrow.Create('TypeError: toLocaleString is not callable',
              nil, 0, 0);
          CallArgs := TJSValueList.Create;
          try
            V := FVM.CallScript(TJSFunction(M), V, CallArgs);
          finally
            CallArgs.Free;
          end;
          S := S + V.ToString;
        end;
        Result := FHeap.NewString(S);
      end;
    aoIndexOf:
      begin
        // len=0 проверяется до ToInteger(fromIndex).
        // EN: len=0 is checked before ToInteger(fromIndex).
        if Len = 0 then
        begin
          Result := FHeap.NewNumber(-1);
          Exit;
        end;
        StartPos := 0;
        if AArgs.Count > 1 then
          StartPos := ToIntValue(AArgs.ValueAt(1));
        if StartPos >= Len then
        begin
          Result := FHeap.NewNumber(-1);
          Exit;
        end;
        if StartPos < 0 then
        begin
          StartPos := Len + StartPos;
          if StartPos < 0 then
            StartPos := 0;
        end;
        Result := FHeap.NewNumber(-1);
        SearchLen := IterLen;
        for I := StartPos to SearchLen - 1 do
          if Obj.HasProperty(IntToStr(I)) and
            StrictEq(Obj.Get(IntToStr(I)), ArgAt(AArgs, 0, FHeap.Undefined)) then
          begin
            Result := FHeap.NewNumber(I);
            Break;
          end;
      end;
    aoLastIndexOf:
      begin
        if Len = 0 then
        begin
          Result := FHeap.NewNumber(-1);
          Exit;
        end;
        StartPos := Len - 1;
        if AArgs.Count > 1 then
        begin
          StartPos := ToIntValue(AArgs.ValueAt(1));
          if StartPos >= 0 then
          begin
            if StartPos >= Len then StartPos := Len - 1;
          end
          else
          begin
            // Отрицательный fromIndex отсчитывается от снимка Len до coercion.
            // EN: Negative fromIndex counts from the pre-coercion Len snapshot.
            Inc(StartPos, Len);
            if StartPos < 0 then
            begin
              Result := FHeap.NewNumber(-1);
              Exit;
            end;
          end;
        end;
        Result := FHeap.NewNumber(-1);
        if StartPos < 0 then Exit;
        SearchLen := IterLen;
        if SearchLen < StartPos + 1 then
          StartPos := SearchLen - 1;
        if StartPos < 0 then Exit;
        for I := StartPos downto 0 do
          if Obj.HasProperty(IntToStr(I)) and
            StrictEq(Obj.Get(IntToStr(I)), ArgAt(AArgs, 0, FHeap.Undefined)) then
          begin
            Result := FHeap.NewNumber(I);
            Break;
          end;
      end;
    aoSlice:
      begin
        StartPos := 0;
        EndPos := Len;
        if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) then
          StartPos := ToIntValue(AArgs.ValueAt(0));
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          EndPos := ToIntValue(AArgs.ValueAt(1));
        if StartPos < 0 then StartPos := Len + StartPos;
        if EndPos < 0 then EndPos := Len + EndPos;
        if StartPos < 0 then StartPos := 0;
        if EndPos < 0 then EndPos := 0;
        if StartPos > Len then StartPos := Len;
        if EndPos > Len then EndPos := Len;
        NewLen := EndPos - StartPos;
        if NewLen < 0 then
          NewLen := 0;
        OutObj := Self.ArraySpeciesCreate(Obj, NewLen);
        OutCount := 0;
        for I := StartPos to EndPos - 1 do
          if Obj.HasProperty(IntToStr(I)) then
          begin
            Self.AddArrayLikeResult(OutObj, I - StartPos, Obj.Get(IntToStr(I)));
            Inc(OutCount);
          end;
        OutObj.Put('length', FHeap.NewNumber(NewLen), True);
        Result := OutObj;
      end;
    aoForEach, aoMap, aoFilter, aoEvery, aoSome:
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        if Op = aoMap then
          OutObj := Self.ArraySpeciesCreate(Obj, Len)
        else if Op = aoFilter then
          OutObj := Self.ArraySpeciesCreate(Obj, 0)
        else
          OutObj := nil;
        OutCount := 0;
        if Op = aoEvery then
          Keep := True
        else
          Keep := False;
        CallArgs := TJSValueList.Create;
        try
          for I := 0 to IterLen - 1 do
          begin
            if not Obj.HasProperty(IntToStr(I)) then
              Continue;
            V := Obj.Get(IntToStr(I));
            CallArgs.Clear;
            CallArgs.AddValue(V);
            CallArgs.AddValue(FHeap.NewNumber(I));
            CallArgs.AddValue(Obj);
            CallResult := FVM.CallScript(TJSFunction(Fn), ThisArg, CallArgs);
            if (Op = aoEvery) and (not CallResult.ToBoolean) then
            begin
              Keep := False;
              Break;
            end;
            if (Op = aoSome) and CallResult.ToBoolean then
            begin
              Keep := True;
              Break;
            end;
            if Op = aoMap then
              Self.AddArrayLikeResult(OutObj, I, CallResult)
            else if (Op = aoFilter) and CallResult.ToBoolean then
            begin
              Self.AddArrayLikeResult(OutObj, OutCount, V);
              Inc(OutCount);
            end;
          end;
        finally
          CallArgs.Free;
        end;
        if Op = aoMap then
          OutObj.Put('length', FHeap.NewNumber(Len), True)
        else if Op = aoFilter then
          OutObj.Put('length', FHeap.NewNumber(OutCount), True);
        case Op of
          aoForEach: Result := FHeap.Undefined;
          aoEvery: Result := FHeap.NewBoolean(Keep);
          aoSome: Result := FHeap.NewBoolean(Keep);
          aoFilter, aoMap: Result := OutObj;
        else
          Result := FHeap.Undefined;
        end;
      end;
    aoConcat:
      begin
        OutObj := Self.ArraySpeciesCreate(Obj, 0);
        OutCount := 0;
        // @@isConcatSpreadable имеет приоритет; иначе раскрываются только
        // настоящие Array. Длины вычисляются через ToLength.
        // EN: @@isConcatSpreadable wins; otherwise only real Arrays spread.
        // Lengths use ToLength.
        if IsConcatSpreadable(Obj) then
        begin
          if Len > 9007199254740991 then
            raise EJSThrow.Create('TypeError: concat result exceeds max safe integer',
              nil, 0, 0);
          for I := 0 to Len - 1 do
          begin
            if Obj.HasProperty(IntToStr(I)) then
              Self.AddArrayLikeResult(OutObj, OutCount, Obj.Get(IntToStr(I)));
            Inc(OutCount);
          end;
        end
        else
        begin
          Self.AddArrayLikeResult(OutObj, 0, Obj);
          OutCount := 1;
        end;
        for I := 0 to AArgs.Count - 1 do
        begin
          V := AArgs.ValueAt(I);
          if IsConcatSpreadable(V) then
          begin
            OtherObj := TJSObject(V);
            OtherLen := ArrayLikeToLength(OtherObj);
            if OutCount > 9007199254740991 - OtherLen then
              raise EJSThrow.Create('TypeError: concat result exceeds max safe integer',
                nil, 0, 0);
            for J := 0 to OtherLen - 1 do
            begin
              if OtherObj.HasProperty(IntToStr(J)) then
                Self.AddArrayLikeResult(OutObj, OutCount,
                  OtherObj.Get(IntToStr(J)));
              Inc(OutCount);
            end;
          end
          else
          begin
            if OutCount >= 9007199254740991 then
              raise EJSThrow.Create('TypeError: concat result exceeds max safe integer',
                nil, 0, 0);
            Self.AddArrayLikeResult(OutObj, OutCount, V);
            Inc(OutCount);
          end;
        end;
        OutObj.Put('length', FHeap.NewNumber(OutCount), True);
        Result := OutObj;
      end;
    aoReverse:
      begin
        // Для разреженных не-proxy объектов с огромной длиной обрабатываем
        // только пары, где хотя бы одна сторона существует (порядок lower по
        // возрастанию сохраняется).
        // EN: For sparse non-proxy objects with huge length process only pairs
        // where at least one side exists (ascending lower order preserved).
        if (Len > 1000000) and (not Obj.IsProxyObject) then
        begin
          SparseList := TJSValueList.Create;
          try
            Self.CollectSparseReversePairs(Obj, Len, SparseList);
            for SparseN := 0 to SparseList.Count - 1 do
            begin
              I := Int64(Trunc(SparseList.ValueAt(SparseN).NumberValue));
              J := Len - 1 - I;
              HasLower := Obj.HasProperty(IntToStr(I));
              if HasLower then
                V := Obj.Get(IntToStr(I));
              HasUpper := Obj.HasProperty(IntToStr(J));
              if HasUpper then
                V2 := Obj.Get(IntToStr(J));
              if HasLower and HasUpper then
              begin
                Obj.Put(IntToStr(I), V2, True);
                Obj.Put(IntToStr(J), V, True);
              end
              else if HasLower then
              begin
                Obj.DeleteProperty(IntToStr(I), True);
                Obj.Put(IntToStr(J), V, True);
              end
              else if HasUpper then
              begin
                Obj.Put(IntToStr(I), V2, True);
                Obj.DeleteProperty(IntToStr(J), True);
              end;
            end;
          finally
            SparseList.Free;
          end;
          Result := Obj;
          Exit;
        end;
        for I := 0 to (Len div 2) - 1 do
        begin
          // Спековый порядок: Has/Get для lower, затем Has/Get для upper.
          // EN: Spec order: Has/Get for lower, then Has/Get for upper.
          HasLower := Obj.HasProperty(IntToStr(I));
          if HasLower then
            V := Obj.Get(IntToStr(I));
          HasUpper := Obj.HasProperty(IntToStr(Len - 1 - I));
          if HasUpper then
            V2 := Obj.Get(IntToStr(Len - 1 - I));
          if HasLower and HasUpper then
          begin
            Obj.Put(IntToStr(I), V2, True);
            Obj.Put(IntToStr(Len - 1 - I), V, True);
          end
          else if HasLower then
          begin
            // По спеке Delete нижнего индекса выполняется до Set верхнего.
            // EN: Per spec delete the lower index before setting the upper.
            Obj.DeleteProperty(IntToStr(I), True);
            Obj.Put(IntToStr(Len - 1 - I), V, True);
          end
          else if HasUpper then
          begin
            Obj.Put(IntToStr(I), V2, True);
            Obj.DeleteProperty(IntToStr(Len - 1 - I), True);
          end;
        end;
        Result := Obj;
      end;
    aoShift:
      begin
        if (Obj is TJSArray) and ((Obj.Flags and jofIsArray) <> 0) and
          TJSArray(Obj).CanUseDenseFastPath and
          TJSArray(Obj).DenseShift(V) then
        begin
          Result := V;
          Exit;
        end;
        if Len = 0 then
        begin
          // Set(O,"length",+0,true) на non-writable/frozen array обязан упасть
          // даже при совпадающем значении (OrdinarySet проверяет writable).
          // EN: Set(O,"length",+0,true) on a non-writable/frozen array must fail
          // even for the same value (OrdinarySet checks writable).
          if (Obj is TJSArray) and TJSArray(Obj).IsArrayObject and
            (not TJSArray(Obj).LengthWritable) then
            raise EJSThrow.Create('TypeError: cannot assign to read only array length',
              nil, 0, 0);
          Obj.Put('length', FHeap.NewNumber(0), True);
          Exit(FHeap.Undefined);
        end;
        Result := Obj.Get('0');
        for I := 1 to IterLen - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            Obj.Put(IntToStr(I - 1), Obj.Get(IntToStr(I)), True)
          else
            Obj.DeleteProperty(IntToStr(I - 1), True);
        Obj.DeleteProperty(IntToStr(Len - 1), True);
        Obj.Put('length', FHeap.NewNumber(Len - 1), True);
      end;
    aoUnshift:
      begin
        if (Obj is TJSArray) and ((Obj.Flags and jofIsArray) <> 0) and
          TJSArray(Obj).CanUseDenseFastPath and
          TJSArray(Obj).DenseUnshift(AArgs, NewLen) then
        begin
          Result := FHeap.NewNumber(NewLen);
          Exit;
        end;
        if AArgs.Count > 0 then
        begin
          if Len > 9007199254740991 - AArgs.Count then
            raise EJSThrow.Create('TypeError: array length exceeds 2^53-1',
              nil, 0, 0);
          for I := IterLen - 1 downto 0 do
            if Obj.HasProperty(IntToStr(I)) then
              Obj.Put(IntToStr(I + AArgs.Count), Obj.Get(IntToStr(I)), True)
            else
              Obj.DeleteProperty(IntToStr(I + AArgs.Count), True);
          for I := 0 to AArgs.Count - 1 do
            Obj.Put(IntToStr(I), AArgs.ValueAt(I), True);
        end;
        if (Obj is TJSArray) and TJSArray(Obj).IsArrayObject and
          (not TJSArray(Obj).LengthWritable) then
          raise EJSThrow.Create('TypeError: cannot assign to read only array length',
            nil, 0, 0);
        Obj.Put('length', FHeap.NewNumber(Len + AArgs.Count), True);
        Result := FHeap.NewNumber(Len + AArgs.Count);
      end;
    aoSplice:
      begin
        StartPos := ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0)));
        if StartPos < 0 then StartPos := Len + StartPos;
        if StartPos < 0 then StartPos := 0;
        if StartPos > Len then StartPos := Len;
        if AArgs.Count = 0 then
          DelCount := 0
        else if AArgs.Count = 1 then
          DelCount := Len - StartPos
        else
          DelCount := ToIntValue(AArgs.ValueAt(1));
        if DelCount < 0 then DelCount := 0;
        if DelCount > Len - StartPos then DelCount := Len - StartPos;
        ItemCount := AArgs.Count - 2;
        if ItemCount < 0 then ItemCount := 0;
        if ItemCount > 9007199254740991 - (Len - DelCount) then
          raise EJSThrow.Create('TypeError: array length exceeds 2^53-1',
            nil, 0, 0);
        OutObj := Self.ArraySpeciesCreate(Obj, DelCount);
        for I := 0 to DelCount - 1 do
          if Obj.HasProperty(IntToStr(StartPos + I)) then
            Self.AddArrayLikeResult(OutObj, I, Obj.Get(IntToStr(StartPos + I)));
        Self.SetSpeciesResultLength(OutObj, DelCount);
        if ItemCount > DelCount then
        begin
          for I := Len - 1 downto StartPos + DelCount do
            if Obj.HasProperty(IntToStr(I)) then
              Obj.Put(IntToStr(I + ItemCount - DelCount), Obj.Get(IntToStr(I)), True)
            else
              Obj.DeleteProperty(IntToStr(I + ItemCount - DelCount), True);
        end
        else if ItemCount < DelCount then
        begin
          for I := StartPos + DelCount to Len - 1 do
            if Obj.HasProperty(IntToStr(I)) then
              Obj.Put(IntToStr(I + ItemCount - DelCount), Obj.Get(IntToStr(I)), True)
            else
              Obj.DeleteProperty(IntToStr(I + ItemCount - DelCount), True);
          for I := Len - (DelCount - ItemCount) to Len - 1 do
            Obj.DeleteProperty(IntToStr(I), True);
        end;
        for I := 0 to ItemCount - 1 do
          Obj.Put(IntToStr(StartPos + I), AArgs.ValueAt(I + 2), True);
        NewLen := Len - DelCount + ItemCount;
        Obj.Put('length', FHeap.NewNumber(NewLen), True);
        Result := OutObj;
      end;
    aoReduce, aoReduceRight:
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        CallArgs := TJSValueList.Create;
        try
          if AArgs.Count > 1 then
          begin
            Acc := AArgs.ValueAt(1);
            if Op = aoReduce then StartPos := 0 else StartPos := Len - 1;
          end
          else
          begin
            if Op = aoReduce then
            begin
              StartPos := 0;
              while (StartPos < Len) and (not Obj.HasProperty(IntToStr(StartPos))) do
                Inc(StartPos);
              if StartPos >= Len then
                raise EJSThrow.Create('TypeError: reduce of empty array', nil, 0, 0);
              Acc := Obj.Get(IntToStr(StartPos));
              Inc(StartPos);
            end
            else
            begin
              StartPos := Len - 1;
              while (StartPos >= 0) and (not Obj.HasProperty(IntToStr(StartPos))) do
                Dec(StartPos);
              if StartPos < 0 then
                raise EJSThrow.Create('TypeError: reduce of empty array', nil, 0, 0);
              Acc := Obj.Get(IntToStr(StartPos));
              Dec(StartPos);
            end;
          end;
          if Op = aoReduce then
          begin
            for I := StartPos to Len - 1 do
            begin
              if not Obj.HasProperty(IntToStr(I)) then
                Continue;
              CallArgs.Clear;
              CallArgs.AddValue(Acc);
              CallArgs.AddValue(Obj.Get(IntToStr(I)));
              CallArgs.AddValue(FHeap.NewNumber(I));
              CallArgs.AddValue(Obj);
              Acc := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, CallArgs);
            end;
          end
          else
          begin
            for I := StartPos downto 0 do
            begin
              if not Obj.HasProperty(IntToStr(I)) then
                Continue;
              CallArgs.Clear;
              CallArgs.AddValue(Acc);
              CallArgs.AddValue(Obj.Get(IntToStr(I)));
              CallArgs.AddValue(FHeap.NewNumber(I));
              CallArgs.AddValue(Obj);
              Acc := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, CallArgs);
            end;
          end;
          Result := Acc;
        finally
          CallArgs.Free;
        end;
      end;
    aoSort:
      begin
        // len<=1: спецификация не читает и не пишет элементы.
        // EN: len<=1: the spec does not read or write elements.
        if Len <= 1 then
        begin
          Result := Obj;
          Exit;
        end;
        SortVals := TJSValueList.Create;
        UndefinedCount := 0;
        try
          // Фаза чтения: HasProperty/Get для индексов 0..Len-1 по снимку len.
          // EN: Read phase: HasProperty/Get for indices 0..Len-1 over the len snapshot.
          SearchLen := IterLen;
          for I := 0 to SearchLen - 1 do
            if Obj.HasProperty(IntToStr(I)) then
            begin
              V := Obj.Get(IntToStr(I));
              if V.IsUndefined then
                Inc(UndefinedCount)
              else
                SortVals.AddValue(V);
            end;
          for I := 1 to SortVals.Count - 1 do
          begin
            Key := SortVals.ValueAt(Integer(I));
            J := I - 1;
            while J >= 0 do
            begin
              if (AArgs.Count > 0) and (AArgs.ValueAt(0) is TJSFunction) then
              begin
                CallArgs := TJSValueList.Create;
                try
                  CallArgs.AddValue(SortVals.ValueAt(Integer(J)));
                  CallArgs.AddValue(Key);
                  Cmp := ToIntValue(FVM.CallScript(TJSFunction(
                    AArgs.ValueAt(0)), FHeap.Undefined, CallArgs));
                finally
                  CallArgs.Free;
                end;
              end
              else if SortVals.ValueAt(Integer(J)).ToString > Key.ToString then
                Cmp := 1
              else if SortVals.ValueAt(Integer(J)).ToString < Key.ToString then
                Cmp := -1
              else
                Cmp := 0;
              if Cmp <= 0 then
                Break;
              SortVals.SetValueAt(Integer(J + 1), SortVals.ValueAt(Integer(J)));
              Dec(J);
            end;
            SortVals.SetValueAt(Integer(J + 1), Key);
          end;
          // Фаза записи: Set(..., true), затем DeletePropertyOrThrow для хвоста.
          // length не перезаписывается: getter/setter могли его изменить.
          // EN: Write phase: Set(..., true), then DeletePropertyOrThrow for the
          // tail. length is not overwritten: getters/setters may have changed it.
          OutCount := 0;
          for I := 0 to SortVals.Count - 1 do
          begin
            Obj.Put(IntToStr(OutCount), SortVals.ValueAt(Integer(I)), True);
            Inc(OutCount);
          end;
          for I := 1 to UndefinedCount do
          begin
            Obj.Put(IntToStr(OutCount), FHeap.Undefined, True);
            Inc(OutCount);
          end;
          while OutCount < SearchLen do
          begin
            Obj.DeleteProperty(IntToStr(OutCount), True);
            Inc(OutCount);
          end;
          Result := Obj;
        finally
          SortVals.Free;
        end;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;


end.
