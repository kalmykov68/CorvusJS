unit jsstdlib;
{$mode objfpc}{$H+}

{ jsstdlib — расширенная стандартная библиотека ES5/ES2015–ES2017.
  Назначение: String, Number, BigInt, Boolean, Math, Function.call/apply/bind,
  Object statics и дескрипторы, generic Array extras для array-like/holes,
  locale-методы, Reflect, ES2015–ES2017 statics (Number/Math/String/Array/
  Object/Symbol/RegExp-флаги), глобальные parseInt/parseFloat/isNaN/isFinite/
  encodeURI, URI-кодирование, escape/unescape, Function constructor,
  WeakRef/FinalizationRegistry, DisposableStack/AsyncDisposableStack
  (use/adopt/defer/dispose/disposeAsync/move, SuppressedError-цепочки и
  async-await disposal), Array.fromAsync (async iterator/array-like с await
  элементов и mapFn); M58 wrappers, ES5 this-value checks и точный toFixed.
  Устройство: нативные колбэки с кодами операций в UserData; доступ к прототипам
  через heap; для вызова пользовательских функций (callbacks, getters) и eval
  используется TJSVM; bound-функции — обычные TJSFunction с трассируемыми
  Target/BoundThis/BoundArgs; regex-методы строк работают через jsregex.
  Object.values/entries фиксируют ключи и перепроверяют дескрипторы, чтобы
  getter мог удалить ещё не прочитанное свойство; Array.from использует
  ES2015 ToLength/ArrayCreate. Связи: создаётся jsengine после jsvm;
  дополняет jsbuiltins.
  EN: Purpose: extended ES5/ES2015–ES2017 stdlib (String/Number/Boolean/Math/
  EN: Function/Object/Array extras/Reflect/statics/globals/URI/eval helpers,
  EN: WeakRef/FinalizationRegistry).
  EN: Design: native callbacks with op codes in UserData; TJSVM used for user callbacks/getters/eval;
  EN: bound functions are traceable TJSFunction; string regex methods use jsregex.
  EN: Object.values/entries snapshot keys and re-check descriptors so a getter
  EN: may delete a not-yet-read property; Array.from uses ES2015 ToLength/
  EN: ArrayCreate. Links: created by jsengine after jsvm; extends jsbuiltins.

  EN: jsstdlib — extended ES5 standard library.
  Purpose: String, Number, Boolean, Math, Function.call/apply/bind,
  Object statics and descriptors, generic Array extras for array-like/holes,
  Array/Number/Boolean/String locale methods, global parseInt/parseFloat/
  isNaN/isFinite/encodeURI, URI encoding, escape/unescape, Function constructor; M58
  wrappers, ES5 this-value checks, and exact toFixed.
  Design: native callbacks with operation codes in UserData; prototype access via
  heap; TJSVM is used to call user functions (callbacks, getters) and eval;
  bound functions are plain TJSFunction with traceable Target/BoundThis/BoundArgs;
  string regex methods work via jsregex.
  Links: created by jsengine after jsvm; extends jsbuiltins. }

interface

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, Math, jscore, jsvm, jsregex, jsbigint, jsunidata;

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
    soMatchAll, soNormalize, soAt);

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
    Callback: TJSValue;
    Inner: TJSValue;
    Counter: Int64;
    Remaining: Int64;
    Done: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSAsyncHelperKind = (ahMap, ahFilter, ahTake, ahDrop, ahFlatMap, ahWrap);
  TJSAsyncConsumerKind = (acToArray, acForEach, acSome, acEvery, acFind,
    acReduce);

  TJSAsyncIteratorHelper = class(TJSObject)
  public
    HelperKind: TJSAsyncHelperKind;
    Source: TJSValue;
    Callback: TJSValue;
    Inner: TJSValue;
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
    Callback: TJSValue;
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    Values: TJSValue;
    Acc: TJSValue;
    Current: TJSValue;
    Index: Int64;
    HasAcc: Boolean;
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
    MapFn: TJSValue;
    ThisArg: TJSValue;
    ResultArray: TJSObject;
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    Current: TJSValue;
    Index: Int64;
    Length: Int64;
    Stage: Integer;
    IsArrayLike: Boolean;
    Done: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSDisposableEntry = class
  public
    Value: TJSValue;
    Method: TJSValue;
    AdoptArg: Boolean;
    constructor Create(const AValue, AMethod: TJSValue; AAdoptArg: Boolean);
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
    FIteratorCtor: TJSFunction;
    FAsyncIteratorPrototype: TJSObject;
    FAsyncIteratorHelperPrototype: TJSObject;
    FAsyncIteratorCtor: TJSFunction;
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
      const AError: TJSValue);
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
    function IteratorHelperNext(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorHelperMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function IteratorConsumeMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function NewIteratorHelper(AKind: TJSIteratorHelperKind;
      const ASource, ACallback: TJSValue): TJSValue;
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
      const ASource, ACallback: TJSValue): TJSValue;
    function NewAsyncHelperStep(AHelper: TJSAsyncIteratorHelper;
      const APromise: TJSValue): TJSAsyncHelperStep;
    function NewAsyncConsumer(AKind: TJSAsyncConsumerKind;
      const ASource, ACallback: TJSValue): TJSAsyncConsumerState;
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
    function MakeReplacement(const AReplacement: TJSValue; const S, Match: UnicodeString;
      R: TJSRegExp; MStart, MEnd: Integer): UnicodeString;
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
      AAsync: Boolean): TJSValue;
    function InvokeDisposableEntry(AEntry: TJSDisposableEntry): TJSValue;
    procedure AddStackEntry(AStack: TJSDisposableStackBase;
      const AValue, AMethod: TJSValue; AAdoptArg: Boolean);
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
  end;

function StrUpper(const S: UnicodeString): UnicodeString;
function StrLower(const S: UnicodeString): UnicodeString;
function StrIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
function StrLastIndexOf(const S, ASub: UnicodeString; AStart: Integer): Integer;
function NumberToRadix(const N: Double; ARadix: Integer): UnicodeString;

implementation

type
  TJSBigInt = array[0..7] of UInt32;

constructor TJSDisposableEntry.Create(const AValue, AMethod: TJSValue;
  AAdoptArg: Boolean);
begin
  inherited Create;
  Value := AValue;
  Method := AMethod;
  AdoptArg := AAdoptArg;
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
  Callback := nil;
  Inner := nil;
  Counter := 0;
  Remaining := 0;
  Done := False;
end;

procedure TJSIteratorHelper.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if Callback <> nil then
    AHeap.MarkValue(Callback);
  if Inner <> nil then
    AHeap.MarkValue(Inner);
end;

constructor TJSAsyncIteratorHelper.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Async Iterator Helper');
  HelperKind := ahMap;
  Source := nil;
  Callback := nil;
  Inner := nil;
  Counter := 0;
  Remaining := 0;
  Done := False;
end;

procedure TJSAsyncIteratorHelper.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if Callback <> nil then
    AHeap.MarkValue(Callback);
  if Inner <> nil then
    AHeap.MarkValue(Inner);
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
  Callback := nil;
  ResultPromise := nil;
  AwaitPromise := nil;
  Values := nil;
  Acc := nil;
  Current := nil;
  Index := 0;
  HasAcc := False;
  Stage := 0;
end;

procedure TJSAsyncConsumerState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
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
end;

constructor TJSArrayFromAsyncState.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Array.fromAsync State');
  Source := nil;
  Iterator := nil;
  MapFn := nil;
  ThisArg := nil;
  ResultArray := nil;
  ResultPromise := nil;
  AwaitPromise := nil;
  Current := nil;
  Index := 0;
  Length := 0;
  Stage := 0;
  IsArrayLike := False;
  Done := False;
end;

procedure TJSArrayFromAsyncState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if Iterator <> nil then
    AHeap.MarkValue(Iterator);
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
  if (ABit < 0) or (ABit >= 256) then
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
  if Neg and (Digits <> '0') then
    Result := '-' + Digits
  else
    Result := Digits;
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

// Unicode SpecialCasing для toUpperCase (unconditional mappings).
// EN: Unicode SpecialCasing for toUpperCase (unconditional mappings).
function StrUpper(const S: UnicodeString): UnicodeString;
var
  I: Integer;
  C: WideChar;
  U: UnicodeString;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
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
      U := UnicodeUpperCase(C);
      if U = '' then
        Result := Result + C
      else
        Result := Result + U;
    end;
  end;
end;

// Свойства Cased/Case_Ignorable, нужные для Final_Sigma в UTF-16.
// EN: Cased/Case_Ignorable properties needed for Final_Sigma in UTF-16.
function IsCaseIgnorableChar(C: WideChar): Boolean;
begin
  Result := (C = #$002E) or (C = #$00AD) or (C = #$0345) or
    ((C >= #$0300) and (C <= #$036F));
end;

function IsCasedCodePoint(ACode: Cardinal): Boolean;
begin
  if ACode <= $FFFF then
    Exit(IsCasedChar(WideChar(ACode)));
  // Mathematical Alphanumeric Symbols: буквы (не digits).
// EN: Mathematical Alphanumeric Symbols: letters (not digits).
  Result := (ACode >= $1D400) and (ACode <= $1D7CB);
end;

function IsIgnorableCodePoint(ACode: Cardinal): Boolean;
begin
  if ACode <= $FFFF then
    Exit(IsCaseIgnorableChar(WideChar(ACode)));
  Result := ((ACode >= $1D165) and (ACode <= $1D169)) or
    ((ACode >= $1D16D) and (ACode <= $1D172)) or
    ((ACode >= $1D17B) and (ACode <= $1D182)) or
    ((ACode >= $1D185) and (ACode <= $1D18B)) or
    ((ACode >= $1D1AA) and (ACode <= $1D1AD)) or
    ((ACode >= $1D242) and (ACode <= $1D244));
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
    begin
      L := UnicodeLowerCase(C);
      if L = '' then
        Result := Result + C
      else
        Result := Result + L;
    end;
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
  NT, P: TJSValue;
begin
  Result := ADefault;
  NT := FHeap.NativeNewTarget;
  if NT is TJSFunction then
  begin
    P := TJSFunction(NT).Get('prototype');
    if P.IsObject then
      Result := TJSObject(P);
  end;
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
procedure TJSStdlib.Setup;
var
  ObjProto, FnProto, ArrProto: TJSObject;
  StrProto, NumProto, BoolProto, SymProto, BigIntProto: TJSObject;
  StrCtor, NumCtor, BoolCtor, BigIntCtor, FnCtor, EvalFn, SymCtor,
    Getter: TJSFunction;
  ArrCtor, ErrCtor, AggCtor, SuppCtor: TJSFunction;
  MathObj, ObjCtor, ReflectObj, ErrProto, AggProto, SuppProto,
  Unscopables: TJSObject;
  I: Integer;
  UnscopableNames: array[0..16] of AnsiString;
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
  FIteratorPrototype.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('Iterator'), False, False, True);
  FIteratorPrototype.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0, @IteratorSelf, nil),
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
  FIteratorHelperPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 0, @IteratorHelperNext, nil),
    True, False, True);
  FIteratorHelperPrototype.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0,
      @IteratorSelf, nil), True, False, True);
  FIteratorCtor := FHeap.NewNativeFunction('Iterator', 0,
    @IteratorConstructor, nil);
  FIteratorCtor.DefineDataProperty('prototype', FIteratorPrototype, False,
    False, False);
  FIteratorPrototype.DefineDataProperty('constructor', FIteratorCtor, True,
    False, True);
  DefineNative(FIteratorCtor, 'from', @IteratorFrom, 1, nil);
  FGlobal.DefineDataProperty('Iterator', FIteratorCtor, True, False, True);

  // ES2025 async iterator helpers. %AsyncIteratorPrototype% уже создан VM как
  // родитель async generator-ов; helper-объекты наследуют его.
  // EN: ES2025 async iterator helpers. %AsyncIteratorPrototype% is created by
  // the VM as the async-generator parent; helper objects inherit it.
  FAsyncIteratorPrototype := FVM.GetAsyncIteratorPrototype;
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
  StrCtor.DefineDataProperty('fromCharCode',
    FHeap.NewNativeFunction('fromCharCode', 1, @StringFromCharCode, nil),
    True, False, True);
  StrCtor.DefineDataProperty('raw',
    FHeap.NewNativeFunction('raw', 1, @StringFromRaw, nil),
    True, False, True);
  StrCtor.DefineDataProperty('fromCodePoint',
    FHeap.NewNativeFunction('fromCodePoint', 1, @StringFromCodePoint, nil),
    True, False, True);
  DefineGlobal('String', StrCtor);
  SymCtor := FHeap.NewNativeFunction('Symbol', 0, @SymbolFunction, nil);
  // Symbol имеет [[Construct]], но вызов new/Super с ним запрещён в самом
  // SymbolFunction (проверка NativeConstructing).
  // EN: Symbol has [[Construct]], but new/Super is rejected inside
  // EN: SymbolFunction via NativeConstructing.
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
  UnscopableNames[16] := 'with';
  Unscopables := FHeap.NewObject(FHeap.ObjectPrototype);
  for I := 0 to High(UnscopableNames) do
    Unscopables.DefineDataProperty(UnicodeString(UnscopableNames[I]),
      FHeap.NewBoolean(True), True, False, True);
  ArrProto.DefineDataProperty(FHeap.SymbolUnscopables.StringValue,
    Unscopables, False, False, True);
  ArrProto.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('', 0, @FHeap.ArrayIteratorMethod, nil),
    True, False, True);
  StrProto.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('', 0, @FHeap.StringIteratorMethod, nil),
    True, False, True);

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
  DefineNative(NumCtor, 'parseInt', @GlobalParseInt, 2, nil);
  DefineNative(NumCtor, 'parseFloat', @GlobalParseFloat, 1, nil);
  DefineGlobal('Number', NumCtor);

  BoolProto := FHeap.NewBooleanObject(False);
  BoolProto.Prototype := ObjProto;
  FHeap.BooleanPrototype := BoolProto;
  DefineNative(BoolProto, 'toString', @BooleanCallback, 0, Pointer(PtrInt(0)));
  DefineNative(BoolProto, 'valueOf', @BooleanCallback, 0, Pointer(PtrInt(1)));
  DefineNative(BoolProto, 'toLocaleString', @BooleanCallback, 0,
    Pointer(PtrInt(2)));
  BoolCtor := NewConstructor('Boolean', @BooleanConstructor, BoolProto, 1);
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
  DefineNative(ArrProto, 'values', @ArrayValuesMethod, 0, nil);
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
  DefineGlobal('eval', EvalFn);
  FnCtor := FHeap.NewNativeFunction('Function', 1, @FunctionConstructor, nil);
  FnCtor.IsConstructor := True;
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
  DefineGlobal('parseInt', FHeap.NewNativeFunction('parseInt', 2,
    @GlobalParseInt, nil));
  DefineGlobal('parseFloat', FHeap.NewNativeFunction('parseFloat', 1,
    @GlobalParseFloat, nil));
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
  AggCtor.IsConstructor := True;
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

function TJSStdlib.SymbolFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Desc: UnicodeString;
  HasDesc: Boolean;
begin
  if FHeap.NativeConstructing then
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

function TJSStdlib.MathCallback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Op: TMathOp;
  A, B, R, Sum, C, X, T, Scale, Y: Double;
  I: Integer;
  HasNaN, HasInf, Done, PosInf, NegInf: Boolean;
  Nums: TJSValueList;
  Card1, Card2: Cardinal;
  Sng: Single;
  Iter, V: TJSValue;
begin
  Op := TMathOp(PtrInt(AUserData));
  // ES2026 Math.sumPrecise(iterable): компенсированное суммирование
  // (Neumaier) по iterator protocol; бесконечности обрабатываются отдельно.
  // EN: ES2026 Math.sumPrecise(iterable): compensated (Neumaier) summation
  // over the iterator protocol; infinities are handled separately.
  if Op = moSumPrecise then
  begin
    Sum := 0;
    C := 0;
    Scale := 1;
    PosInf := False;
    NegInf := False;
    Iter := FVM.GetIteratorValue(ArgAt(AArgs, 0, FHeap.Undefined));
    Done := False;
    try
      while not Done do
      begin
        V := FVM.IteratorStepValue(Iter, Done);
        if Done then
          Break;
        X := V.ToNumber;
        if IsNaN(X) then
        begin
          Sum := NaN;
          Break;
        end;
        if IsInfinite(X) then
        begin
          if X > 0 then PosInf := True else NegInf := True;
          Continue;
        end;
        // При переполнении промежуточной суммы уменьшаем масштаб вдвое:
        // это сохраняет точность (степень двойки) и позволяет корректно
        // обработать 1e308 + 1e308 - 1e308 - 1e308.
        // EN: On intermediate overflow halve the scale: this preserves
        // precision (a power of two) and handles large cancellation.
        repeat
          Y := X * Scale;
          T := Sum + Y;
          if IsInfinite(T) and (not IsInfinite(Sum)) and
            (not IsInfinite(Y)) then
          begin
            Scale := Scale * 0.5;
            Sum := Sum * 0.5;
            C := C * 0.5;
            Continue;
          end;
          Break;
        until False;
        if Abs(Sum) >= Abs(Y) then
          C := C + (Sum - T) + Y
        else
          C := C + (Y - T) + Sum;
        Sum := T;
      end;
    except
      on E: EJSThrow do
      begin
        FVM.IteratorCloseValue(Iter);
        raise;
      end;
    end;
    if IsNaN(Sum) then
      R := NaN
    else if PosInf and NegInf then
      R := NaN
    else if PosInf then
      R := Infinity
    else if NegInf then
      R := -Infinity
    else
      R := (Sum + C) / Scale;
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
            if B > R then R := B;
          end
          else if B < R then
            R := B;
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
      begin
        // ES2015: cbrt(±0)=±0, NaN/±Infinity возвращаются без изменений.
        // EN: ES2015: cbrt(±0)=±0; NaN/±Infinity pass through unchanged.
        if (A = 0) or IsNaN(A) or IsInfinite(A) then
          R := A
        else
        begin
          // Один шаг Ньютона убирает ошибку округления у точных кубов (27 -> 3).
          // EN: One Newton step removes rounding error for exact cubes (27 -> 3).
          if A < 0 then
            R := -Power(-A, 1.0 / 3.0)
          else
            R := Power(A, 1.0 / 3.0);
          if (R <> 0) and (not IsInfinite(R)) then
            R := (2 * R + A / (R * R)) / 3;
          // Точные кубы (8, 27, …) возвращаем как целые: убираем 1 ULP.
          // EN: Return exact cubes (8, 27, …) as integers: remove 1 ULP.
          if (Abs(R) < 1e15) and (Abs(R - Round(R)) < 1e-12) then
            R := Round(R);
        end;
      end;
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
      begin
        if A = 0 then
          R := A
        else if IsInfinite(A) then
          R := Exp(A) - 1
        else
          R := Exp(A) - 1;
      end;
    moLog1p:
      begin
        if IsNaN(A) or (A < -1) then
          R := NaN
        else if A = -1 then
          R := -Infinity
        else if A = 0 then
          R := A
        else
          R := Ln(1 + A);
      end;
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
      begin
        if A < 1 then
          R := NaN
        else if A = 1 then
          R := 0
        else
          R := Ln(A + Sqrt(A * A - 1));
      end;
    moAsinh:
      begin
        if A = 0 then
          R := A
        else if IsInfinite(A) then
          R := A
        else if A < 0 then
          R := -Ln(-A + Sqrt(A * A + 1))
        else
          R := Ln(A + Sqrt(A * A + 1));
      end;
    moAtanh:
      begin
        if A = 0 then
          R := A
        else if A = -1 then
          R := -Infinity
        else if A = 1 then
          R := Infinity
        else if (A < -1) or (A > 1) then
          R := NaN
        else
          R := 0.5 * Ln((1 + A) / (1 - A));
      end;
    moCosh:
      begin
        if IsInfinite(A) then
          R := Infinity
        else
          R := (Exp(A) + Exp(-A)) / 2;
      end;
    moSinh:
      begin
        if A = 0 then
          R := A
        else if IsInfinite(A) then
          R := A
        else
          R := (Exp(A) - Exp(-A)) / 2;
      end;
    moTanh:
      begin
        if A = 0 then
          R := A
        else if IsInfinite(A) then
        begin
          if A < 0 then R := -1 else R := 1;
        end
        else
          R := (Exp(A) - Exp(-A)) / (Exp(A) + Exp(-A));
      end;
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
  IsRe, LastEmpty: Boolean;
  Pad, RepeatText: UnicodeString;
  PadLen, FillLen, CP: Integer;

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
  if AThis.IsSymbol then
    raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
      nil, 0, 0);
  if Op in [soToString, soValueOf] then
    S := ThisStringValue(AThis)
  else
    S := AThis.ToString;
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
          V := TJSObject(SearchVal).Get(FHeap.SymbolSplit.StringValue);
          if V is TJSFunction then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(FHeap.NewString(S));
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
        Arr := FHeap.NewArray(FHeap.ArrayPrototype);
        if (AArgs.Count > 0) and (AArgs.ValueAt(0) is TJSRegExp) then
        begin
          R := TJSRegExp(AArgs.ValueAt(0));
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
          if Limit = 0 then
            Exit(Arr);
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
          AddArrayResult(Arr, 0, FHeap.NewString(S));
          Exit(Arr);
        end;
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
        // ES5: ToUint32(limit) вычисляется до ToString(separator).
// EN: ES5: ToUint32(limit) is computed before ToString(separator).
        Sep := AArgs.ValueAt(0).ToString;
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
        I := UnicodeCompareText(S, Sub);
        if I < 0 then Result := FHeap.NewNumber(-1)
        else if I > 0 then Result := FHeap.NewNumber(1)
        else Result := FHeap.NewNumber(0);
      end;
    soMatch:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        if SearchVal.IsObject then
        begin
          V := TJSObject(SearchVal).Get(FHeap.SymbolMatch.StringValue);
          if V is TJSFunction then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(FHeap.NewString(S));
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        if SearchVal is TJSRegExp then
          R := TJSRegExp(SearchVal)
        else
        begin
          if SearchVal.IsUndefined then
            SearchText := ''
          else
            SearchText := SearchVal.ToString;
          R := CreateRegExp(FHeap, SearchText, '');
          FHeap.Register(R);
        end;
        if R.Global then
        begin
          Arr := FHeap.NewArray(FHeap.ArrayPrototype);
          Count := 0;
          StartPos := 0;
          while R.ExecAt(S, StartPos, MS, ME) do
          begin
            AddArrayResult(Arr, Count, FHeap.NewString(Copy(S, MS + 1, ME - MS)));
            Inc(Count);
            if ME = MS then StartPos := ME + 1 else StartPos := ME;
            if StartPos > Length(S) then Break;
          end;
          if Count = 0 then Result := FHeap.Null else Result := Arr;
        end
        else
        begin
          R.LastIndex := 0;
          Temp := RegExpExecArray(FHeap, R, S, MS, ME);
          if Temp = nil then Result := FHeap.Null else Result := Temp;
        end;
      end;
    soSearch:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        if SearchVal.IsObject then
        begin
          V := TJSObject(SearchVal).Get(FHeap.SymbolSearch.StringValue);
          if V is TJSFunction then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(FHeap.NewString(S));
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        if SearchVal is TJSRegExp then
          R := TJSRegExp(SearchVal)
        else
        begin
          if SearchVal.IsUndefined then
            SearchText := ''
          else
            SearchText := SearchVal.ToString;
          R := CreateRegExp(FHeap, SearchText, '');
          FHeap.Register(R);
        end;
        if R.ExecAt(S, 0, MS, ME) then
          Result := FHeap.NewNumber(MS)
        else
          Result := FHeap.NewNumber(-1);
      end;
    soReplace:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        ReplVal := ArgAt(AArgs, 1, FHeap.Undefined);
        if SearchVal.IsObject then
        begin
          V := TJSObject(SearchVal).Get(FHeap.SymbolReplace.StringValue);
          if V is TJSFunction then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(FHeap.NewString(S));
              CallArgs.AddValue(ReplVal);
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        IsRe := SearchVal is TJSRegExp;
        if IsRe then
          R := TJSRegExp(SearchVal)
        else
        begin
          SearchText := SearchVal.ToString;
          R := CreateRegExp(FHeap, SearchText, '');
          FHeap.Register(R);
        end;
        if IsRe then
        begin
          if R.Global then
          begin
            Res := '';
            StartPos := 0;
            LastEnd := 0;
            while R.ExecAt(S, StartPos, MS, ME) do
            begin
              Res := Res + Copy(S, LastEnd + 1, MS - LastEnd);
              Match := Copy(S, MS + 1, ME - MS);
              Res := Res + MakeReplacement(ReplVal, S, Match, R, MS, ME);
              LastEnd := ME;
              if ME = MS then StartPos := ME + 1 else StartPos := ME;
              if StartPos > Length(S) then Break;
            end;
            Res := Res + Copy(S, LastEnd + 1, MaxInt);
          end
          else if R.ExecAt(S, 0, MS, ME) then
          begin
            Match := Copy(S, MS + 1, ME - MS);
            Res := Copy(S, 1, MS) + MakeReplacement(ReplVal, S, Match, R, MS, ME) +
              Copy(S, ME + 1, MaxInt);
          end
          else
            Res := S;
        end
        else
        begin
          SearchText := SearchVal.ToString;
          Idx := StrIndexOf(S, SearchText, 0);
          if Idx >= 0 then
            Res := Copy(S, 1, Idx) + MakeReplacement(ReplVal, S, SearchText, nil,
              Idx, Idx + Length(SearchText)) +
              Copy(S, Idx + Length(SearchText) + 1, MaxInt)
          else
            Res := S;
        end;
        Result := FHeap.NewString(Res);
      end;
    // ES2021 String.prototype.replaceAll.
    soReplaceAll:
      begin
        SearchVal := ArgAt(AArgs, 0, FHeap.Undefined);
        ReplVal := ArgAt(AArgs, 1, FHeap.Undefined);
        if SearchVal is TJSRegExp then
        begin
          R := TJSRegExp(SearchVal);
          if not R.Global then
            raise EJSThrow.Create(
              'TypeError: replaceAll requires a global RegExp', nil, 0, 0);
          Res := '';
          StartPos := 0;
          LastEnd := 0;
          while R.ExecAt(S, StartPos, MS, ME) do
          begin
            Res := Res + Copy(S, LastEnd + 1, MS - LastEnd);
            Match := Copy(S, MS + 1, ME - MS);
            Res := Res + MakeReplacement(ReplVal, S, Match, R, MS, ME);
            LastEnd := ME;
            if ME = MS then StartPos := ME + 1 else StartPos := ME;
            if StartPos > Length(S) then Break;
          end;
          Res := Res + Copy(S, LastEnd + 1, MaxInt);
        end
        else
        begin
          SearchText := SearchVal.ToString;
          if SearchText = '' then
          begin
            Res := MakeReplacement(ReplVal, S, '', nil, 0, 0);
            for I := 1 to Length(S) do
              Res := Res + Copy(S, I, 1) +
                MakeReplacement(ReplVal, S, '', nil, I, I);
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
              Res := Res + MakeReplacement(ReplVal, S, SearchText, nil, Idx,
                Idx + Length(SearchText));
              LastEnd := Idx + Length(SearchText);
              StartPos := LastEnd;
            end;
            Res := Res + Copy(S, LastEnd + 1, MaxInt);
          end;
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
          V := TJSObject(SearchVal).Get(FHeap.SymbolMatchAll.StringValue);
          if V is TJSFunction then
          begin
            CallArgs := TJSValueList.Create;
            try
              CallArgs.AddValue(FHeap.NewString(S));
              Exit(FVM.CallScript(TJSFunction(V), SearchVal, CallArgs));
            finally
              CallArgs.Free;
            end;
          end;
        end;
        if SearchVal is TJSRegExp then
        begin
          R := TJSRegExp(SearchVal);
          if not R.Global then
            raise EJSThrow.Create(
              'TypeError: matchAll requires a global RegExp', nil, 0, 0);
          V := R.Get('lastIndex');
          R := CreateRegExp(FHeap, R.Source, R.Flags);
          R.Put('lastIndex', V, False);
          FHeap.Register(R);
        end
        else
        begin
          if SearchVal.IsUndefined or SearchVal.IsNull then
            SearchText := ''
          else
            SearchText := SearchVal.ToString;
          R := CreateRegExp(FHeap, SearchText, 'g');
          FHeap.Register(R);
        end;
        Result := CreateRegExpStringIterator(FHeap, R, S);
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
        for I := 1 to Count do
          Res := Res + S;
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
begin
  if AArgs.Count = 0 then
    S := ''
  else
    S := AArgs.ValueAt(0).ToString;
  if FHeap.NativeConstructing then
    Result := FHeap.NewStringObject(S)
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
        if FHeap.GlobalSymbolName(Sym) = '' then
          Result := FHeap.Undefined
        else
          Result := FHeap.NewString(FHeap.GlobalSymbolName(Sym));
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
        try
          while not Done do
          begin
            Entry := FVM.IteratorStepValue(Iter, Done);
            if Done then
              Break;
            if not Entry.IsObject then
              raise EJSThrow.Create(
                'TypeError: Object.fromEntries entry is not an object',
                nil, 0, 0);
            KeyVal := TJSObject(Entry).Get('0');
            V := TJSObject(Entry).Get('1');
            ResultObj.DefineDataProperty(KeyVal.PropertyKey, V,
              True, True, True);
          end;
        except
          on E: EJSThrow do
          begin
            FVM.IteratorCloseValue(Iter);
            raise;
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
            FVM.IteratorCloseValue(Iter);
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
  Arr: TJSArray;
  AObj, Obj: TJSObject;
  Len, I: Int64;
  Done: Boolean;
  CallArgs, CtorArgs: TJSValueList;
  HasIter, IsCtor: Boolean;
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
    // Prefer the iterator protocol when Symbol.iterator is callable; otherwise
    // fall back to the array-like length/index path. Strings are iterable too,
    // but their iterator lives on String.prototype.
    // EN: Prefer the iterator protocol when Symbol.iterator is callable; strings
    // EN: are iterable via String.prototype.
    HasIter := False;
    if Items.IsString then
      HasIter := FHeap.StringPrototype.Get(FHeap.SymbolIterator.StringValue)
        is TJSFunction
    else if Items.IsObject then
      HasIter := TJSObject(Items).Get(FHeap.SymbolIterator.StringValue)
        is TJSFunction;
    if HasIter then
    begin
      CtorArgs := TJSValueList.Create;
      InitResult(0, CtorArgs);
      Iter := FVM.GetIteratorValue(Items);
      I := 0;
      while True do
      begin
        V := FVM.IteratorStepValue(Iter, Done);
        if Done then
          Break;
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
  AState.AwaitPromise := nil;
  if (not ARejected) and (AState.ResultArray <> nil) then
  begin
    if (AState.ResultArray is TJSArray) and
      AState.ResultArray.IsArrayObject then
      TJSArray(AState.ResultArray).SetLengthValue(
        FHeap.NewNumber(AState.Index))
    else
      AState.ResultArray.Put('length', FHeap.NewNumber(AState.Index), True);
  end;
  FVM.AsyncHost.AsyncSettle(AState.ResultPromise, AValue, ARejected);
end;

procedure TJSStdlib.FailArrayFromAsync(AState: TJSArrayFromAsyncState;
  const AError: TJSValue);
var
  M: TJSValue;
  Args: TJSValueList;
begin
  if AState.Done then
    Exit;
  if (AState.Iterator <> nil) and AState.Iterator.IsObject then
  begin
    try
      M := TJSObject(AState.Iterator).Get('return');
      if M is TJSFunction then
      begin
        Args := TJSValueList.Create;
        try
          Args.AddValue(FHeap.Undefined);
          FVM.CallScript(TJSFunction(M), AState.Iterator, Args);
        finally
          Args.Free;
        end;
      end;
    except
      on EJSThrow do ;
    end;
  end;
  SettleArrayFromAsync(AState, AError, True);
end;

procedure TJSStdlib.StartArrayFromAsync(AState: TJSArrayFromAsyncState);
var
  V, P: TJSValue;
begin
  if AState.Done then
    Exit;
  if AState.IsArrayLike then
  begin
    if AState.Index >= AState.Length then
    begin
      SettleArrayFromAsync(AState, AState.ResultArray, False);
      Exit;
    end;
    try
      V := TJSObject(AState.Source).Get(IntToStr(AState.Index));
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          FailArrayFromAsync(AState, E.Value)
        else
          FailArrayFromAsync(AState, FVM.MakeErrorValue(E.Message));
        Exit;
      end;
    end;
    AState.Current := V;
    P := FVM.AsyncHost.AsyncResolveValue(V);
    ArrayFromAsyncAttach(AState, P, 1);
    Exit;
  end;
  CallAsyncIteratorMethod(AState.Iterator, 'next', FHeap.Undefined, P);
  ArrayFromAsyncAttach(AState, P, 0);
end;

function TJSStdlib.ArrayFromAsyncFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSArrayFromAsyncState;
  V, P, Mapped: TJSValue;
  Done: Boolean;
  Args: TJSValueList;
begin
  State := TJSArrayFromAsyncState(AUserData);
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  Result := FHeap.Undefined;
  case State.Stage of
    0:
      begin
        try
          if not V.IsObject then
            raise EJSThrow.Create(
              'TypeError: async iterator result is not an object', nil, 0, 0);
          Done := TJSObject(V).Get('done').ToBoolean;
          State.Current := TJSObject(V).Get('value');
        except
          on E: EJSThrow do
          begin
            if E.Value <> nil then
              FailArrayFromAsync(State, E.Value)
            else
              FailArrayFromAsync(State, FVM.MakeErrorValue(E.Message));
            Exit;
          end;
        end;
        if Done then
        begin
          SettleArrayFromAsync(State, State.ResultArray, False);
          Exit;
        end;
        P := FVM.AsyncHost.AsyncResolveValue(State.Current);
        ArrayFromAsyncAttach(State, P, 1);
      end;
    1:
      begin
        State.Current := V;
        if not State.MapFn.IsUndefined then
        begin
          Args := TJSValueList.Create;
          try
            Args.AddValue(V);
            Args.AddValue(FHeap.NewNumber(State.Index));
            try
              Mapped := FVM.CallScript(TJSFunction(State.MapFn),
                State.ThisArg, Args);
            except
              on E: EJSThrow do
              begin
                if E.Value <> nil then
                  FailArrayFromAsync(State, E.Value)
                else
                  FailArrayFromAsync(State, FVM.MakeErrorValue(E.Message));
                Exit;
              end;
            end;
          finally
            Args.Free;
          end;
          P := FVM.AsyncHost.AsyncResolveValue(Mapped);
          ArrayFromAsyncAttach(State, P, 2);
        end
        else
        begin
          try
            StoreArrayFromAsync(State.ResultArray, State.Index, V);
          except
            on E: EJSThrow do
            begin
              if E.Value <> nil then
                FailArrayFromAsync(State, E.Value)
              else
                FailArrayFromAsync(State, FVM.MakeErrorValue(E.Message));
              Exit;
            end;
          end;
          Inc(State.Index);
          StartArrayFromAsync(State);
        end;
      end;
    2:
      begin
        try
          StoreArrayFromAsync(State.ResultArray, State.Index, V);
        except
          on E: EJSThrow do
          begin
            if E.Value <> nil then
              FailArrayFromAsync(State, E.Value)
            else
              FailArrayFromAsync(State, FVM.MakeErrorValue(E.Message));
            Exit;
          end;
        end;
        Inc(State.Index);
        StartArrayFromAsync(State);
      end;
  end;
end;

function TJSStdlib.ArrayFromAsyncRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  FailArrayFromAsync(TJSArrayFromAsyncState(AUserData),
    ArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

function TJSStdlib.ArrayFromAsyncCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Items, MapFn, ThisArg, V: TJSValue;
  State: TJSArrayFromAsyncState;
  IsCtor, HasIter: Boolean;
  CtorArgs: TJSValueList;
  Obj: TJSObject;
begin
  Result := FVM.AsyncHost.AsyncNewPromise;
  State := TJSArrayFromAsyncState.Create(FHeap, FHeap.ObjectPrototype);
  State.ResultPromise := Result;
  FHeap.Register(State);
  try
    Items := ArgAt(AArgs, 0, FHeap.Undefined);
    if Items.IsUndefined or Items.IsNull then
      raise EJSThrow.Create(
        'TypeError: Array.fromAsync requires an array-like or iterable',
        nil, 0, 0);
    MapFn := ArgAt(AArgs, 1, FHeap.Undefined);
    if (not MapFn.IsUndefined) and (not (MapFn is TJSFunction)) then
      raise EJSThrow.Create(
        'TypeError: Array.fromAsync mapFn is not a function', nil, 0, 0);
    ThisArg := ArgAt(AArgs, 2, FHeap.Undefined);
    IsCtor := (AThis is TJSFunction) and TJSFunction(AThis).IsConstructor and
      (not TJSFunction(AThis).IsArrow) and (not TJSFunction(AThis).IsMethod);
    if IsCtor then
    begin
      CtorArgs := TJSValueList.Create;
      try
        State.ResultArray := TJSObject(FVM.ConstructScriptFunction(
          TJSFunction(AThis), CtorArgs));
      finally
        CtorArgs.Free;
      end;
    end
    else
      State.ResultArray := FHeap.NewArray(FHeap.ArrayPrototype);

    HasIter := False;
    if Items.IsString then
      HasIter := True
    else if Items.IsObject then
    begin
      V := TJSObject(Items).Get(FHeap.SymbolAsyncIterator.StringValue);
      if V is TJSFunction then
        HasIter := True
      else
      begin
        V := TJSObject(Items).Get(FHeap.SymbolIterator.StringValue);
        HasIter := V is TJSFunction;
      end;
    end;
    State.MapFn := MapFn;
    State.ThisArg := ThisArg;
    State.IsArrayLike := not HasIter;
    if HasIter then
      State.Iterator := FVM.GetAsyncIteratorValue(Items)
    else
    begin
      Obj := ToObjectValue(Items);
      State.Source := Obj;
      State.Length := ArrayLikeLength(Obj);
    end;
    StartArrayFromAsync(State);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        FailArrayFromAsync(State, E.Value)
      else
        FailArrayFromAsync(State, FVM.MakeErrorValue(E.Message));
    end;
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

function TJSStdlib.NewIteratorHelper(AKind: TJSIteratorHelperKind;
  const ASource, ACallback: TJSValue): TJSValue;
var
  H: TJSIteratorHelper;
begin
  H := TJSIteratorHelper.Create(FHeap, FIteratorHelperPrototype);
  H.HelperKind := AKind;
  H.Source := ASource;
  H.Callback := ACallback;
  FHeap.Register(H);
  Result := H;
end;

function TJSStdlib.IteratorConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  raise EJSThrow.Create('TypeError: Iterator is not a constructor', nil, 0, 0);
end;

function TJSStdlib.IteratorSelf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

// Iterator.from(obj): по @@iterator либо по наличию next создаёт helper-wrap.
// EN: Iterator.from(obj): creates a helper wrap from @@iterator or a next method.
function TJSStdlib.IteratorFrom(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V, Iter, IterFn: TJSValue;
begin
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  if V.IsUndefined or V.IsNull or (not V.IsObject) then
    raise EJSThrow.Create('TypeError: Iterator.from argument is not iterable',
      nil, 0, 0);
  IterFn := TJSObject(V).Get(FHeap.SymbolIterator.StringValue);
  if IterFn is TJSFunction then
    Iter := FVM.GetIteratorValue(V)
  else if TJSObject(V).Get('next') is TJSFunction then
    Iter := V
  else
    raise EJSThrow.Create('TypeError: Iterator.from argument is not iterable',
      nil, 0, 0);
  Result := NewIteratorHelper(ihWrap, Iter, FHeap.Undefined);
end;

function TJSStdlib.IteratorHelperMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSIteratorHelperKind;
  Callback, NextFn: TJSValue;
  H: TJSIteratorHelper;
begin
  Kind := TJSIteratorHelperKind(PtrInt(AUserData));
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: iterator helper on non-object', nil, 0, 0);
  NextFn := TJSObject(AThis).Get('next');
  if not (NextFn is TJSFunction) then
    raise EJSThrow.Create('TypeError: iterator has no next method', nil, 0, 0);
  Callback := FHeap.Undefined;
  if Kind in [ihMap, ihFilter, ihFlatMap] then
  begin
    Callback := ArgAt(AArgs, 0, FHeap.Undefined);
    if not (Callback is TJSFunction) then
      raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  end;
  H := TJSIteratorHelper(NewIteratorHelper(Kind, AThis, Callback));
  if Kind in [ihTake, ihDrop] then
  begin
    H.Remaining := ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0)));
    if H.Remaining < 0 then
      H.Remaining := 0;
  end;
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
  if H.Done then
    Exit(MakeIteratorResult(FHeap.Undefined, True));
  case H.HelperKind of
    ihWrap:
      begin
        V := FVM.IteratorStepValue(H.Source, Done);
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
        V := FVM.IteratorStepValue(H.Source, Done);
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
          Mapped := FVM.CallScript(TJSFunction(H.Callback), FHeap.Undefined,
            Args);
        finally
          Args.Free;
        end;
        Result := MakeIteratorResult(Mapped, False);
      end;
    ihFilter:
      begin
        while True do
        begin
          V := FVM.IteratorStepValue(H.Source, Done);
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
            Pred := FVM.CallScript(TJSFunction(H.Callback), FHeap.Undefined,
              Args);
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
          Exit(MakeIteratorResult(FHeap.Undefined, True));
        end;
        V := FVM.IteratorStepValue(H.Source, Done);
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
          V := FVM.IteratorStepValue(H.Source, Done);
          if Done then
          begin
            H.Done := True;
            Exit(MakeIteratorResult(FHeap.Undefined, True));
          end;
          Dec(H.Remaining);
        end;
        V := FVM.IteratorStepValue(H.Source, Done);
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
            V := FVM.IteratorStepValue(H.Inner, Done);
            if not Done then
              Exit(MakeIteratorResult(V, False));
            H.Inner := nil;
          end;
          V := FVM.IteratorStepValue(H.Source, Done);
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
            Mapped := FVM.CallScript(TJSFunction(H.Callback), FHeap.Undefined,
              Args);
          finally
            Args.Free;
          end;
          H.Inner := FVM.GetIteratorValue(Mapped);
        end;
      end;
  else
    Result := MakeIteratorResult(FHeap.Undefined, True);
  end;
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
  NextFn := TJSObject(AThis).Get('next');
  if not (NextFn is TJSFunction) then
    raise EJSThrow.Create('TypeError: iterator has no next method', nil, 0, 0);
  Fn := FHeap.Undefined;
  if Op <> 0 then
  begin
    Fn := ArgAt(AArgs, 0, FHeap.Undefined);
    if not (Fn is TJSFunction) then
      raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  end;
  if Op = 0 then
  begin
    Arr := FHeap.NewArray(FHeap.ArrayPrototype);
    while True do
    begin
      V := FVM.IteratorStepValue(AThis, Done);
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
      V := FVM.IteratorStepValue(AThis, Done);
      if Done then
        Break;
      Args := TJSValueList.Create;
      try
        Args.AddValue(V);
        Args.AddValue(FHeap.NewNumber(Index));
        FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, Args);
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
      V := FVM.IteratorStepValue(AThis, Done);
      if Done then
        Break;
      Args := TJSValueList.Create;
      try
        Args.AddValue(V);
        Args.AddValue(FHeap.NewNumber(Index));
        Pred := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, Args);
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
    V := FVM.IteratorStepValue(AThis, Done);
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
        Acc := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, Args);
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
// Promise; состояния шага/потребителя держат source/callback/result и
// трассируются GC. Ошибки iterator/callback превращаются в rejection.
// EN: async iterator helpers: every helper/consumer next() returns a Promise;
// step/consumer state keeps and traces source/callback/result. Iterator/callback
// errors become rejections.
function TJSStdlib.CallAsyncIteratorMethod(const AIterator: TJSValue;
  const AMethod: UnicodeString; const AValue: TJSValue;
  out AResultPromise: TJSValue): Boolean;
var
  M, R: TJSValue;
  Args: TJSValueList;
  P: TJSValue;
begin
  Result := True;
  P := FVM.AsyncHost.AsyncNewPromise;
  AResultPromise := P;
  if not AIterator.IsObject then
  begin
    FVM.AsyncHost.AsyncSettle(P,
      FVM.MakeErrorValue('TypeError: async iterator is not an object'), True);
    Exit;
  end;
  M := TJSObject(AIterator).Get(AMethod);
  if not (M is TJSFunction) then
  begin
    FVM.AsyncHost.AsyncSettle(P,
      FVM.MakeErrorValue('TypeError: ' + AnsiString(AMethod) +
        ' is not a function'), True);
    Exit;
  end;
  Args := TJSValueList.Create;
  try
    if AMethod <> 'next' then
      Args.AddValue(AValue);
    try
      R := FVM.CallScript(TJSFunction(M), AIterator, Args);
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
  finally
    Args.Free;
  end;
  AResultPromise := FVM.AsyncHost.AsyncResolveValue(R);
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
  P, M: TJSValue;
  Args: TJSValueList;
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
    M := TJSObject(H.Source).Get('return');
    if M is TJSFunction then
    begin
      Args := TJSValueList.Create;
      try
        Args.AddValue(FHeap.Undefined);
        try
          P := FVM.AsyncHost.AsyncResolveValue(
            FVM.CallScript(TJSFunction(M), H.Source, Args));
        except
          on E: EJSThrow do
          begin
            if E.Value <> nil then
              SettleAsyncHelperError(AState, E.Value)
            else
              SettleAsyncHelperError(AState, FVM.MakeErrorValue(E.Message));
            Exit;
          end;
        end;
      finally
        Args.Free;
      end;
      AttachAsyncHelperStep(AState, P, 4);
    end
    else
      SettleAsyncHelper(AState, FHeap.Undefined, True);
    Exit;
  end;
  if (H.HelperKind = ahFlatMap) and (H.Inner <> nil) then
  begin
    CallAsyncIteratorMethod(H.Inner, 'next', FHeap.Undefined, P);
    AttachAsyncHelperStep(AState, P, 1);
    Exit;
  end;
  CallAsyncIteratorMethod(H.Source, 'next', FHeap.Undefined, P);
  AttachAsyncHelperStep(AState, P, 0);
end;

procedure TJSStdlib.StartAsyncHelperReturn(AState: TJSAsyncHelperStep;
  const AValue: TJSValue);
var
  H: TJSAsyncIteratorHelper;
  M, R, P: TJSValue;
  Args: TJSValueList;
begin
  H := AState.Helper;
  H.Done := True;
  M := TJSObject(H.Source).Get('return');
  if not (M is TJSFunction) then
  begin
    SettleAsyncHelper(AState, FHeap.Undefined, True);
    Exit;
  end;
  Args := TJSValueList.Create;
  try
    Args.AddValue(AValue);
    try
      R := FVM.CallScript(TJSFunction(M), H.Source, Args);
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          SettleAsyncHelperError(AState, E.Value)
        else
          SettleAsyncHelperError(AState, FVM.MakeErrorValue(E.Message));
        Exit;
      end;
    end;
  finally
    Args.Free;
  end;
  P := FVM.AsyncHost.AsyncResolveValue(R);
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
        if not V.IsObject then
        begin
          SettleAsyncHelperError(State,
            FVM.MakeErrorValue('TypeError: iterator result is not an object'));
          Exit;
        end;
        Done := V.AsObject.Get('done').ToBoolean;
        if Done then
        begin
          H.Done := True;
          SettleAsyncHelper(State, FHeap.Undefined, True);
          Exit;
        end;
        State.Current := V.AsObject.Get('value');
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
                    if E.Value <> nil then
                      SettleAsyncHelperError(State, E.Value)
                    else
                      SettleAsyncHelperError(State, FVM.MakeErrorValue(E.Message));
                    Exit;
                  end;
                end;
              finally
                Args.Free;
              end;
              P := FVM.AsyncHost.AsyncResolveValue(R);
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
        if not V.IsObject then
        begin
          SettleAsyncHelperError(State,
            FVM.MakeErrorValue('TypeError: iterator result is not an object'));
          Exit;
        end;
        Done := V.AsObject.Get('done').ToBoolean;
        if Done then
        begin
          H.Inner := nil;
          StartAsyncHelperNext(State);
        end
        else
          SettleAsyncHelper(State, V.AsObject.Get('value'), False);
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
              except
                on E: EJSThrow do
                begin
                  if E.Value <> nil then
                    SettleAsyncHelperError(State, E.Value)
                  else
                    SettleAsyncHelperError(State, FVM.MakeErrorValue(E.Message));
                  Exit;
                end;
              end;
              StartAsyncHelperNext(State);
            end;
        end;
      end;
    3: // return()
      begin
        State.AwaitPromise := nil;
        FVM.AsyncHost.AsyncSettle(State.ResultPromise, V, False);
      end;
    4: // take(): underlying return() completed, now done
      SettleAsyncHelper(State, FHeap.Undefined, True);
  end;
end;

function TJSStdlib.AsyncHelperRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  SettleAsyncHelperError(TJSAsyncHelperStep(AUserData),
    ArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

function TJSStdlib.NewAsyncIteratorHelper(AKind: TJSAsyncHelperKind;
  const ASource, ACallback: TJSValue): TJSValue;
var
  H: TJSAsyncIteratorHelper;
begin
  H := TJSAsyncIteratorHelper.Create(FHeap, FAsyncIteratorHelperPrototype);
  H.HelperKind := AKind;
  H.Source := ASource;
  H.Callback := ACallback;
  FHeap.Register(H);
  Result := H;
end;

function TJSStdlib.AsyncIteratorHelperMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSAsyncHelperKind;
  Callback: TJSValue;
  H: TJSAsyncIteratorHelper;
begin
  Kind := TJSAsyncHelperKind(PtrInt(AUserData));
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: async iterator helper on non-object', nil, 0, 0);
  if not (TJSObject(AThis).Get('next') is TJSFunction) then
    raise EJSThrow.Create('TypeError: async iterator has no next method', nil, 0, 0);
  Callback := FHeap.Undefined;
  if Kind in [ahMap, ahFilter, ahFlatMap] then
  begin
    Callback := ArgAt(AArgs, 0, FHeap.Undefined);
    if not (Callback is TJSFunction) then
      raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  end;
  H := TJSAsyncIteratorHelper(NewAsyncIteratorHelper(Kind, AThis, Callback));
  if Kind in [ahTake, ahDrop] then
  begin
    H.Remaining := ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0)));
    if H.Remaining < 0 then
      H.Remaining := 0;
  end;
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
  raise EJSThrow.Create('TypeError: AsyncIterator is not a constructor', nil, 0, 0);
end;

function TJSStdlib.AsyncIteratorFrom(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V, Iter: TJSValue;
begin
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  if V.IsUndefined or V.IsNull or (not V.IsObject) then
    raise EJSThrow.Create('TypeError: AsyncIterator.from argument is not iterable',
      nil, 0, 0);
  Iter := FVM.GetAsyncIteratorValue(V);
  Result := NewAsyncIteratorHelper(ahWrap, Iter, FHeap.Undefined);
end;

function TJSStdlib.NewAsyncConsumer(AKind: TJSAsyncConsumerKind;
  const ASource, ACallback: TJSValue): TJSAsyncConsumerState;
begin
  Result := TJSAsyncConsumerState.Create(FHeap, FHeap.ObjectPrototype);
  Result.ConsumerKind := AKind;
  Result.Source := ASource;
  Result.Callback := ACallback;
  FHeap.Register(Result);
end;

procedure TJSStdlib.StartAsyncConsumerNext(AState: TJSAsyncConsumerState);
var
  P: TJSValue;
begin
  CallAsyncIteratorMethod(AState.Source, 'next', FHeap.Undefined, P);
  AttachAsyncConsumer(AState, P, 0);
end;

procedure TJSStdlib.SettleAsyncConsumer(AState: TJSAsyncConsumerState;
  const AValue: TJSValue; ARejected: Boolean);
begin
  AState.AwaitPromise := nil;
  FVM.AsyncHost.AsyncSettle(AState.ResultPromise, AValue, ARejected);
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
  if State.Stage = 0 then
  begin
    if not V.IsObject then
    begin
      SettleAsyncConsumer(State, FVM.MakeErrorValue(
        'TypeError: iterator result is not an object'), True);
      Exit;
    end;
    Done := V.AsObject.Get('done').ToBoolean;
    if Done then
    begin
      case State.ConsumerKind of
        acToArray: SettleAsyncConsumer(State, State.Values, False);
        acForEach, acFind: SettleAsyncConsumer(State, FHeap.Undefined, False);
        acSome: SettleAsyncConsumer(State, FHeap.FalseValue, False);
        acEvery: SettleAsyncConsumer(State, FHeap.TrueValue, False);
        acReduce:
          if State.HasAcc then
            SettleAsyncConsumer(State, State.Acc, False)
          else
            SettleAsyncConsumer(State, FVM.MakeErrorValue(
              'TypeError: reduce of empty iterator with no initial value'), True);
      end;
      Exit;
    end;
    State.Current := V.AsObject.Get('value');
    case State.ConsumerKind of
      acToArray:
        begin
          Arr := TJSArray(State.Values);
          AddArrayResult(Arr, State.Index, State.Current);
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
              R := FVM.CallScript(TJSFunction(State.Callback), FHeap.Undefined,
                Args);
            except
              on E: EJSThrow do
              begin
                if E.Value <> nil then
                  SettleAsyncConsumer(State, E.Value, True)
                else
                  SettleAsyncConsumer(State, FVM.MakeErrorValue(E.Message), True);
                Exit;
              end;
            end;
          finally
            Args.Free;
          end;
          P := FVM.AsyncHost.AsyncResolveValue(R);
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
              R := FVM.CallScript(TJSFunction(State.Callback), FHeap.Undefined,
                Args);
            except
              on E: EJSThrow do
              begin
                if E.Value <> nil then
                  SettleAsyncConsumer(State, E.Value, True)
                else
                  SettleAsyncConsumer(State, FVM.MakeErrorValue(E.Message), True);
                Exit;
              end;
            end;
          finally
            Args.Free;
          end;
          P := FVM.AsyncHost.AsyncResolveValue(R);
          AttachAsyncConsumer(State, P, 3);
        end;
    end;
    Exit;
  end;
  case State.Stage of
    1: StartAsyncConsumerNext(State); // forEach callback
    2: // predicate
      begin
        Pred := V.ToBoolean;
        case State.ConsumerKind of
          acSome:
            if Pred then
              SettleAsyncConsumer(State, FHeap.TrueValue, False)
            else
              StartAsyncConsumerNext(State);
          acEvery:
            if not Pred then
              SettleAsyncConsumer(State, FHeap.FalseValue, False)
            else
              StartAsyncConsumerNext(State);
          acFind:
            if Pred then
              SettleAsyncConsumer(State, State.Current, False)
            else
              StartAsyncConsumerNext(State);
        end;
      end;
    3: // reduce callback
      begin
        State.Acc := V;
        StartAsyncConsumerNext(State);
      end;
  end;
end;

function TJSStdlib.AsyncConsumerRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  SettleAsyncConsumer(TJSAsyncConsumerState(AUserData),
    ArgAt(AArgs, 0, FHeap.Undefined), True);
  Result := FHeap.Undefined;
end;

function TJSStdlib.AsyncIteratorConsumeMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSAsyncConsumerKind;
  Callback: TJSValue;
  State: TJSAsyncConsumerState;
begin
  Kind := TJSAsyncConsumerKind(PtrInt(AUserData));
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: async iterator consumer on non-object',
      nil, 0, 0);
  if not (TJSObject(AThis).Get('next') is TJSFunction) then
    raise EJSThrow.Create('TypeError: async iterator has no next method',
      nil, 0, 0);
  Callback := FHeap.Undefined;
  if Kind <> acToArray then
  begin
    Callback := ArgAt(AArgs, 0, FHeap.Undefined);
    if not (Callback is TJSFunction) then
      raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  end;
  State := NewAsyncConsumer(Kind, AThis, Callback);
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
        if Target.VisiblePrototype = nil then
          Result := FHeap.Null
        else
          Result := Target.VisiblePrototype;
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
  N, D: Double;
  Radix, Digits, E, FracDigits: Integer;
  FS: TFormatSettings;
  SA: AnsiString;
begin
  Op := TNumberOp(PtrInt(AUserData));
  N := ThisNumberValue(AThis);
  case Op of
    noToString:
      begin
        Radix := 10;
        if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) then
          Radix := Integer(ToIntValue(AArgs.ValueAt(0)));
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
        Digits := 0;
        if AArgs.Count > 0 then
          Digits := Integer(ToIntValue(AArgs.ValueAt(0)));
        if (Digits < 0) or (Digits > 20) then
          raise EJSThrow.Create('RangeError: invalid digits', nil, 0, 0);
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
          Digits := -1
        else
          Digits := Integer(ToIntValue(AArgs.ValueAt(0)));
        if (Digits < -1) or (Digits > 20) then
          raise EJSThrow.Create('RangeError: invalid digits', nil, 0, 0);
        if IsNaN(N) or IsInfinite(N) then
          Exit(FHeap.NewString(JSNumberToString(N)));
        FS := DefaultFormatSettings;
        FS.DecimalSeparator := '.';
        FS.ThousandSeparator := #0;
        if Digits < 0 then
          Result := FHeap.NewString(DecimalToExponential(JSNumberToString(N)))
        else
        begin
          if Digits > 0 then
            SA := FormatFloat('0.' + StringOfChar('0', Digits) + 'E+0', N, FS)
          else
            SA := FormatFloat('0E+0', N, FS);
          Result := FHeap.NewString(UnicodeString(NormalizeExponent(SA)));
        end;
      end;
    noToPrecision:
      begin
        if (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
          Exit(FHeap.NewString(JSNumberToString(N)));
        Digits := Integer(ToIntValue(AArgs.ValueAt(0)));
        if (Digits < 1) or (Digits > 21) then
          raise EJSThrow.Create('RangeError: invalid precision', nil, 0, 0);
        if IsNaN(N) or IsInfinite(N) then
          Exit(FHeap.NewString(JSNumberToString(N)));
        if N = 0 then
        begin
          if Digits = 1 then
            Exit(FHeap.NewString('0'));
          Exit(FHeap.NewString('0.' + StringOfChar('0', Digits - 1)));
        end;
        FS := DefaultFormatSettings;
        FS.DecimalSeparator := '.';
        FS.ThousandSeparator := #0;
        E := Floor(Log10(Abs(N)));
        if Abs(N) < Power(10, E) then
          Dec(E)
        else if Abs(N) >= Power(10, E + 1) then
          Inc(E);
        if (E < -6) or (E >= Digits) then
        begin
          SA := FormatFloat('0.' + StringOfChar('0', Digits - 1) + 'E+0', N, FS);
          Result := FHeap.NewString(UnicodeString(NormalizeExponent(SA)));
        end
        else
        begin
          FracDigits := Digits - (E + 1);
          if FracDigits < 0 then
            FracDigits := 0;
          SA := ExactToFixed(N, FracDigits);
          // Округление могло увеличить экспоненту (999.9 -> 1000).
// EN: Rounding may have increased exponent (999.9 -> 1000).
          if Abs(StrToFloat(UTF8Encode(SA), FS)) >= Power(10, Digits) then
          begin
            Inc(E);
            SA := FormatFloat('0.' + StringOfChar('0', Digits - 1) + 'E+0', N,
              FS);
            Result := FHeap.NewString(UnicodeString(NormalizeExponent(SA)));
          end
          else
            Result := FHeap.NewString(UnicodeString(SA));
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
    Result := FHeap.NewNumberObject(N)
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
begin
  if AArgs.Count = 0 then
    B := False
  else
    B := AArgs.ValueAt(0).ToBoolean;
  if FHeap.NativeConstructing then
    Result := FHeap.NewBooleanObject(B)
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
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: AggregateError requires new', nil, 0, 0);
  Proto := TJSObject(AUserData);
  Obj := FHeap.NewObjectWithClass(Proto, 'Error');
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
        FVM.IteratorCloseValue(Iter);
        raise;
      end;
    end;
    Obj.DefineDataProperty('errors', ErrorsArr, True, False, True);
  end
  else
    raise EJSThrow.Create('TypeError: AggregateError errors is required',
      nil, 0, 0);
  if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
    Obj.DefineDataProperty('message', FHeap.NewString(AArgs.ValueAt(1).ToString),
      True, False, True);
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
  Obj := FHeap.NewObjectWithClass(Proto, 'Error');
  Obj.DefineDataProperty('error', ArgAt(AArgs, 0, FHeap.Undefined), True,
    False, True);
  Obj.DefineDataProperty('suppressed', ArgAt(AArgs, 1, FHeap.Undefined), True,
    False, True);
  if (AArgs.Count > 2) and (not AArgs.ValueAt(2).IsUndefined) then
    Obj.DefineDataProperty('message', FHeap.NewString(AArgs.ValueAt(2).ToString),
      True, False, True);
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
// @@asyncDispose, затем fallback на @@dispose.
// EN: Resolves the sync/async dispose method by hint: for async, @@asyncDispose
// first, then fallback to @@dispose.
function TJSStdlib.ResolveDisposableMethod(const AValue: TJSValue;
  AAsync: Boolean): TJSValue;
begin
  if AAsync then
  begin
    Result := FirstDisposeMethod(AValue,
      FHeap.SymbolAsyncDispose.StringValue);
    if Result.IsUndefined then
      Result := FirstDisposeMethod(AValue, FHeap.SymbolDispose.StringValue);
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
  const AValue, AMethod: TJSValue; AAdoptArg: Boolean);
begin
  AStack.Entries.AddEntry(TJSDisposableEntry.Create(AValue, AMethod,
    AAdoptArg));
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
  Method := ResolveDisposableMethod(Value, False);
  if Method.IsUndefined then
    raise EJSThrow.Create(
      'TypeError: value has no Symbol.dispose method', nil, 0, 0);
  AddStackEntry(Stack, Value, Method, False);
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
  AddStackEntry(Stack, Value, OnDispose, True);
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
  AddStackEntry(Stack, FHeap.Undefined, OnDispose, False);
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
    AddStackEntry(Stack, FHeap.Undefined, FHeap.Undefined, False);
    Exit(Value);
  end;
  if not Value.IsObject then
    raise EJSThrow.Create(
      'TypeError: AsyncDisposableStack.use value is not an object', nil, 0, 0);
  Method := ResolveDisposableMethod(Value, True);
  if Method.IsUndefined then
    raise EJSThrow.Create(
      'TypeError: value has no Symbol.asyncDispose or Symbol.dispose method',
      nil, 0, 0);
  AddStackEntry(Stack, Value, Method, False);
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
  AddStackEntry(Stack, Value, OnDispose, True);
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
  AddStackEntry(Stack, FHeap.Undefined, OnDispose, False);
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
      Len := 0;
      if ArrayValue.IsObject then
        Len := ArrayLikeLength(TJSObject(ArrayValue));
      for I := 0 to Len - 1 do
      begin
        if ArrayValue.IsObject then
          V := TJSObject(ArrayValue).Get(IntToStr(I))
        else
          V := FHeap.Undefined;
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
  // ES5 15.3.4.5 шаг 20: у bound-функции caller/arguments — poison accessor-ы.
// EN: ES5 15.3.4.5 step 20: bound function has poison accessors for caller/arguments.
  Fn.DefineAccessorProperty('caller',
    FHeap.NewNativeFunction('', 0, @RestrictedFunctionProperty, nil),
    FHeap.NewNativeFunction('', 0, @RestrictedFunctionProperty, nil),
    False, False);
  Fn.DefineAccessorProperty('arguments',
    FHeap.NewNativeFunction('', 0, @RestrictedFunctionProperty, nil),
    FHeap.NewNativeFunction('', 0, @RestrictedFunctionProperty, nil),
    False, False);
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
  PM: TJSPropertyMap;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  Count := 0;
  PM := Obj.Properties;
  for I := 0 to PM.Count - 1 do
  begin
    P := PM.PropAt(I);
    if P.Enumerable and (not JSIsSymbolKey(P.Name)) then
    begin
      AddArrayResult(Arr, Count, FHeap.NewString(P.Name));
      Inc(Count);
    end;
  end;
  Result := Arr;
end;

function TJSStdlib.ObjectToLocaleString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  M: TJSValue;
  Args: TJSValueList;
begin
  Obj := ToObjectValue(AThis);
  M := Obj.Get('toString');
  if not (M is TJSFunction) then
    raise EJSThrow.Create('TypeError: toString is not callable', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    Result := FVM.CallScript(TJSFunction(M), Obj, Args);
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
  PM: TJSPropertyMap;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  PM := Obj.Properties;
  for I := 0 to PM.Count - 1 do
  begin
    // length у String-обёртки экзотическое и должно идти последним.
// EN: length of String wrapper is exotic and must go last.
    if (Obj is TJSStringObject) and
      (PM.PropAt(I).Name = 'length') then
      Continue;
    if JSIsSymbolKey(PM.PropAt(I).Name) then
      Continue;
    AddArrayResult(Arr, Arr.LengthValue,
      FHeap.NewString(PM.PropAt(I).Name));
  end;
  if Obj is TJSArray then
    AddArrayResult(Arr, Arr.LengthValue, FHeap.NewString('length'))
  else if Obj is TJSStringObject then
    AddArrayResult(Arr, Arr.LengthValue, FHeap.NewString('length'));
  Result := Arr;
end;

function TJSStdlib.ObjectGetPrototypeOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
begin
  Obj := ToObjectValue(ArgAt(AArgs, 0, FHeap.Undefined));
  if Obj.VisiblePrototype = nil then
    Result := FHeap.Null
  else
    Result := Obj.VisiblePrototype;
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
  begin
    if not AArgs.ValueAt(1).IsObject then
      raise EJSThrow.Create('TypeError: properties must be an object', nil, 0, 0);
    DefinePropertiesFromObject(Obj, TJSObject(AArgs.ValueAt(1)));
  end;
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

function ExpandReplacement(const Tmpl, S, Match: UnicodeString; R: TJSRegExp;
  MStart, MEnd: Integer): UnicodeString;
var
  I, J, K, GS, GE: Integer;
  C: WideChar;
  Name: UnicodeString;
begin
  Result := '';
  I := 1;
  while I <= Length(Tmpl) do
  begin
    C := Tmpl[I];
    if C <> '$' then
    begin
      Result := Result + C;
      Inc(I);
      Continue;
    end;
    Inc(I);
    if I > Length(Tmpl) then
    begin
      Result := Result + '$';
      Break;
    end;
    C := Tmpl[I];
    case C of
      '$': begin Result := Result + '$'; Inc(I); end;
      '&': begin Result := Result + Match; Inc(I); end;
      '<':
        begin
          J := I + 1;
          while (J <= Length(Tmpl)) and (Tmpl[J] <> '>') do
            Inc(J);
          if (R <> nil) and R.HasNamedGroups and (J <= Length(Tmpl)) then
          begin
            Name := Copy(Tmpl, I + 1, J - I - 1);
            GS := 0;
            for K := 1 to R.GroupCount do
              if R.GroupName(K) = Name then
              begin
                GS := K;
                Break;
              end;
            if GS > 0 then
            begin
              GE := R.GroupStart(GS);
              if GE >= 0 then
                Result := Result + Copy(S, GE + 1,
                  R.GroupEnd(GS) - GE);
            end;
            I := J + 1;
          end
          else
          begin
            // Нет named captures или нет закрывающего '>': '$<' остаётся
            // литералом; '<' будет обработан на следующей итерации.
            // EN: No named captures or no closing '>': '$<' stays literal;
            // '<' is handled on the next iteration.
            Result := Result + '$';
          end;
        end;
      '`': begin Result := Result + Copy(S, 1, MStart); Inc(I); end;
      '''': begin Result := Result + Copy(S, MEnd + 1, MaxInt); Inc(I); end;
      '0'..'9':
        begin
          J := Ord(C) - Ord('0');
          Inc(I);
          if (I <= Length(Tmpl)) and (Tmpl[I] >= '0') and (Tmpl[I] <= '9') then
          begin
            if (R <> nil) and (J * 10 + (Ord(Tmpl[I]) - Ord('0')) <= R.GroupCount) then
            begin
              J := J * 10 + (Ord(Tmpl[I]) - Ord('0'));
              Inc(I);
            end;
          end;
          if (R <> nil) and (J > 0) and (J <= R.GroupCount) then
          begin
            GS := R.GroupStart(J);
            GE := R.GroupEnd(J);
            if GS >= 0 then
              Result := Result + Copy(S, GS + 1, GE - GS);
          end
          else
            Result := Result + '$' + UnicodeString(IntToStr(J));
        end;
    else
      Result := Result + C;
      Inc(I);
    end;
  end;
end;

function TJSStdlib.MakeReplacement(const AReplacement: TJSValue;
  const S, Match: UnicodeString; R: TJSRegExp; MStart, MEnd: Integer): UnicodeString;
var
  Args: TJSValueList;
  I, GS, GE: Integer;
begin
  if AReplacement is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(FHeap.NewString(Match));
      if R <> nil then
        for I := 1 to R.GroupCount do
        begin
          GS := R.GroupStart(I);
          GE := R.GroupEnd(I);
          if GS < 0 then
            Args.AddValue(FHeap.Undefined)
          else
            Args.AddValue(FHeap.NewString(Copy(S, GS + 1, GE - GS)));
        end;
      Args.AddValue(FHeap.NewNumber(MStart));
      Args.AddValue(FHeap.NewString(S));
      Result := FVM.CallScript(TJSFunction(AReplacement), FHeap.Undefined,
        Args).ToString;
    finally
      Args.Free;
    end;
  end
  else
    Result := ExpandReplacement(AReplacement.ToString, S, Match, R, MStart, MEnd);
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

function PercentEncode(const S: UnicodeString; AComponent: Boolean): UnicodeString;
var
  U: UTF8String;
  I: Integer;
  B: Byte;
begin
  U := UTF8Encode(S);
  Result := '';
  for I := 1 to Length(U) do
  begin
    B := Ord(U[I]);
    if IsUnreserved(B) or ((not AComponent) and IsURIReserved(B)) then
      Result := Result + WideChar(B)
    else
      Result := Result + '%' + UnicodeString(IntToHex(B, 2));
  end;
end;

function PercentDecode(const S: UnicodeString): UnicodeString;
var
  Bytes: AnsiString;
  I, H1, H2: Integer;
  C: WideChar;
begin
  Bytes := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if (C = '%') and (I + 2 <= Length(S)) and
      HexVal(S[I + 1], H1) and HexVal(S[I + 2], H2) then
    begin
      Bytes := Bytes + AnsiChar(Byte(H1 * 16 + H2));
      Inc(I, 3);
    end
    else
    begin
      Bytes := Bytes + UTF8Encode(C);
      Inc(I);
    end;
  end;
  Result := UTF8Decode(Bytes);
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

  // После определения индекса массива длина растёт до index+1.
// EN: After defining an array index, length grows to index+1.
  procedure SyncArrayLength;
  begin
    if IsArrIndex and (ArrIndex >= TJSArray(AObject).LengthValue) then
      TJSArray(AObject).SetLengthValue(FHeap.NewNumber(ArrIndex + 1));
  end;

begin
  HasValue := ADesc.HasProperty('value');
  HasWritable := ADesc.HasProperty('writable');
  HasGet := ADesc.HasProperty('get');
  HasSet := ADesc.HasProperty('set');
  HasEnumerable := ADesc.HasProperty('enumerable');
  HasConfigurable := ADesc.HasProperty('configurable');

  if (HasValue or HasWritable) and (HasGet or HasSet) then
    DefineTypeError('invalid property descriptor (data and accessor fields)');
  IsData := HasValue or HasWritable;
  IsAccessor := HasGet or HasSet;
  IsGeneric := (not IsData) and (not IsAccessor);

  V := FHeap.Undefined;
  G := FHeap.Undefined;
  S := FHeap.Undefined;
  W := False;
  E := False;
  C := False;
  if HasValue then
    V := ADesc.Get('value');
  if HasWritable then
    W := ADesc.Get('writable').ToBoolean;
  if HasGet then
  begin
    G := ADesc.Get('get');
    if (not G.IsUndefined) and (not (G is TJSFunction)) then
      DefineTypeError('getter must be a function');
  end;
  if HasSet then
  begin
    S := ADesc.Get('set');
    if (not S.IsUndefined) and (not (S is TJSFunction)) then
      DefineTypeError('setter must be a function');
  end;
  if HasEnumerable then
    E := ADesc.Get('enumerable').ToBoolean;
  if HasConfigurable then
    C := ADesc.Get('configurable').ToBoolean;

  // Exotic Array.length: non-enumerable/non-configurable, особый writable.
// EN: Exotic Array.length: non-enumerable/non-configurable, special writable semantics.
  if (AObject is TJSArray) and AObject.IsArrayObject and (AName = 'length') then
  begin
    if IsAccessor then
      DefineTypeError('array length cannot be accessor');
    if HasConfigurable and C then
      DefineTypeError('array length is not configurable');
    if HasEnumerable and E then
      DefineTypeError('array length is not enumerable');
    if HasWritable and W and (not TJSArray(AObject).LengthWritable) then
      DefineTypeError('cannot make read-only array length writable');
    if HasValue then
    begin
      if (not TJSArray(AObject).LengthWritable) and
        (V.ToNumber <> TJSArray(AObject).LengthValue) then
        DefineTypeError('cannot change read-only array length');
      try
        TJSArray(AObject).SetLengthValue(V);
      except
        // При неудачном сокращении дескриптор с writable:false всё равно
        // применяется к length перед пробросом TypeError (ES5 15.4.5.1).
        // EN: On failed shrink, descriptor with writable:false is still applied to length
        // EN: before throwing TypeError (ES5 15.4.5.1).
        if HasWritable then
          TJSArray(AObject).LengthWritable := W;
        raise;
      end;
    end;
    if HasWritable then
      TJSArray(AObject).LengthWritable := W;
    Exit;
  end;

  IsArrIndex := (AObject is TJSArray) and JSArrayIndex(AName, ArrIndex);
  if IsArrIndex and (ArrIndex >= TJSArray(AObject).LengthValue) and
    (not TJSArray(AObject).LengthWritable) then
    DefineTypeError('cannot add array index beyond read-only length');

  P := AObject.GetOwnProperty(AName);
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
      if HasValue then
        AObject.PropertyDefined(AName, V, False);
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
      AObject.PropertyDefined(AName, V, False);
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
begin
  for I := 0 to AProps.Properties.Count - 1 do
  begin
    P := AProps.Properties.PropAt(I);
    if not P.Enumerable then
      Continue;
    Desc := AProps.Get(P.Name);
    if not Desc.IsObject then
      raise EJSThrow.Create('TypeError: property descriptor must be an object',
        nil, 0, 0);
    DefineOneProperty(AObject, P.Name, TJSObject(Desc));
  end;
end;

function TJSStdlib.FunctionToString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Name: UnicodeString;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: Function.prototype.toString on non-function', nil, 0, 0);
  Name := TJSFunction(AThis).Get('name').ToString;
  if Name = 'undefined' then Name := '';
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
  Result := FHeap.NewString(PercentDecode(ArgAt(AArgs, 0, FHeap.Undefined).ToString));
end;

function TJSStdlib.GlobalDecodeURI(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewString(PercentDecode(ArgAt(AArgs, 0, FHeap.Undefined).ToString));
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
begin
  if AArgs.Count < 2 then
    raise EJSThrow.Create('TypeError: invalid arguments to getOwnPropertyDescriptor', nil, 0, 0);
  Obj := ToObjectValue(AArgs.ValueAt(0));
  if (Obj is TJSArray) and Obj.IsArrayObject and
    (AArgs.ValueAt(1).PropertyKey = 'length') then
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
  P := Obj.GetOwnProperty(AArgs.ValueAt(1).PropertyKey);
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
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(ArgAt(AArgs, 0, FHeap.Undefined));
  Obj := TJSObject(AArgs.ValueAt(0));
  Obj.PreventExtensions;
  if Obj is TJSArray then
    TJSArray(Obj).LengthWritable := False;
  for I := 0 to Obj.Properties.Count - 1 do
    Obj.Properties.PropAt(I).Configurable := False;
  Result := Obj;
end;

function TJSStdlib.ObjectFreeze(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  P: TJSProperty;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(ArgAt(AArgs, 0, FHeap.Undefined));
  Obj := TJSObject(AArgs.ValueAt(0));
  Obj.PreventExtensions;
  if Obj is TJSArray then
    TJSArray(Obj).LengthWritable := False;
  for I := 0 to Obj.Properties.Count - 1 do
  begin
    P := Obj.Properties.PropAt(I);
    P.Configurable := False;
    if P.Kind = jpkData then
      P.Writable := False;
  end;
  Result := Obj;
end;

function TJSStdlib.ObjectIsSealed(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(FHeap.TrueValue);
  Obj := TJSObject(AArgs.ValueAt(0));
  if Obj.IsExtensible then
    Exit(FHeap.FalseValue);
  for I := 0 to Obj.Properties.Count - 1 do
    if Obj.Properties.PropAt(I).Configurable then
      Exit(FHeap.FalseValue);
  Result := FHeap.TrueValue;
end;

function TJSStdlib.ObjectIsFrozen(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  P: TJSProperty;
begin
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit(FHeap.TrueValue);
  Obj := TJSObject(AArgs.ValueAt(0));
  if Obj.IsExtensible then
    Exit(FHeap.FalseValue);
  if (Obj is TJSArray) and TJSArray(Obj).LengthWritable then
    Exit(FHeap.FalseValue);
  for I := 0 to Obj.Properties.Count - 1 do
  begin
    P := Obj.Properties.PropAt(I);
    if P.Configurable then
      Exit(FHeap.FalseValue);
    if (P.Kind = jpkData) and P.Writable then
      Exit(FHeap.FalseValue);
  end;
  Result := FHeap.TrueValue;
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
end;

function TJSStdlib.GlobalParseInt(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
  I, Radix, Digit, Sign: Integer;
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
    Radix := Integer(ToIntValue(AArgs.ValueAt(1)));
  if (Radix <> 0) and ((Radix < 2) or (Radix > 36)) then
    Exit(FHeap.NewNumber(NaN));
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
  I, Start: Integer;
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
    Inc(I);
    if (I <= Length(S)) and ((S[I] = '+') or (S[I] = '-')) then
      Inc(I);
    while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do
      Inc(I);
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
  D := Floor(N);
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
begin
  if not AObject.IsArrayObject then
    Exit(FHeap.NewArray(FHeap.ArrayPrototype));
  C := AObject.Get('constructor');
  if (C is TJSFunction) and TJSFunction(C).IsConstructor then
  begin
    S := TJSObject(C).Get(FHeap.SymbolSpecies.StringValue);
    if S.IsNull then
      C := FHeap.Undefined
    else
      C := S;
  end;
  if C.IsUndefined then
    Exit(FHeap.NewArray(FHeap.ArrayPrototype));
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

// CreateDataProperty для результата species; не задевает prototype setters.
// EN: CreateDataProperty for a species result; bypasses prototype setters.
procedure TJSStdlib.AddArrayLikeResult(AObject: TJSObject; AIndex: Int64;
  AValue: TJSValue);
begin
  if not AObject.DefineDataProperty(IntToStr(AIndex), AValue, True, True, True) then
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
  if not ((AValue is TJSArray) and TJSObject(AValue).IsArrayObject) then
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
    if (ADepth > 0) and (V is TJSArray) and TJSObject(V).IsArrayObject then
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
  Fn, ThisArg, V, V2, Acc, Key: TJSValue;
  I, J, StartPos, EndPos, Len, OutCount, DelCount, ItemCount, NewLen: Int64;
  UndefinedCount, Depth: Int64;
  CallArgs: TJSValueList;
  Keep: Boolean;
  CallResult, M: TJSValue;
  SortVals: TJSValueList;
  TempVals: TJSValueList;
  Cmp: Integer;
  S: UnicodeString;
  HasLower, HasUpper: Boolean;
begin
  Op := TArrayOp(PtrInt(AUserData));
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: array method on null/undefined', nil, 0, 0);
  // Generic Array-методы применяют ToObject к примитивному this.
  // EN: Generic Array methods apply ToObject to a primitive this.
  Obj := ToObjectValue(AThis);
  // Новые ES2015-методы используют ToLength; старые ES5-методы сохраняют
  // историческое ToUint32-поведение (см. es5_conformance).
  // EN: New ES2015 methods use ToLength; old ES5 methods keep the historical
  // EN: ToUint32 behavior (see es5_conformance).
  if Op in [aoFind, aoFindIndex, aoFill, aoCopyWithin, aoIncludes, aoAt,
    aoFindLast, aoFindLastIndex, aoFlat, aoFlatMap, aoToSorted,
    aoToReversed, aoToSpliced, aoWith, aoConcat] then
    Len := ArrayLikeToLength(Obj)
  else
    Len := EffectiveArrayLikeLength(Obj, ArrayLikeLength(Obj));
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
        V := ArgAt(AArgs, 0, FHeap.Undefined);
        for I := StartPos to Len - 1 do
          if JSSameValueZero(Obj.Get(IntToStr(I)), V) then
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
        for I := 0 to Len - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            Self.FlattenInto(Obj.Get(IntToStr(I)), Depth, OutObj, OutCount);
        OutObj.Put('length', FHeap.NewNumber(OutCount), True);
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
        for I := 0 to Len - 1 do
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
          if (V2 is TJSArray) and TJSObject(V2).IsArrayObject then
            Self.FlattenInto(V2, 1, OutObj, OutCount)
          else
          begin
            Self.AddArrayLikeResult(OutObj, OutCount, V2);
            Inc(OutCount);
          end;
        end;
        OutObj.Put('length', FHeap.NewNumber(OutCount), True);
        Result := OutObj;
      end;
    // ES2023 non-mutating array copies.
    aoToSorted:
      begin
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        for I := 0 to Len - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            OutArr.Put(IntToStr(I), Obj.Get(IntToStr(I)), False);
        OutArr.SetLengthValue(FHeap.NewNumber(Len));
        Self.ArrayCallback(OutArr, AArgs,
          Pointer(PtrInt(Ord(aoSort))));
        Result := OutArr;
      end;
    aoToReversed:
      begin
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        for I := 0 to Len - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            OutArr.Put(IntToStr(Len - 1 - I), Obj.Get(IntToStr(I)), False);
        OutArr.SetLengthValue(FHeap.NewNumber(Len));
        Result := OutArr;
      end;
    aoToSpliced:
      begin
        StartPos := ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0)));
        if StartPos < 0 then
          StartPos := Len + StartPos;
        if StartPos < 0 then
          StartPos := 0;
        if StartPos > Len then
          StartPos := Len;
        if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
          DelCount := ToIntValue(AArgs.ValueAt(1))
        else
          DelCount := Len - StartPos;
        if DelCount < 0 then
          DelCount := 0;
        if DelCount > Len - StartPos then
          DelCount := Len - StartPos;
        ItemCount := AArgs.Count - 2;
        if ItemCount < 0 then
          ItemCount := 0;
        NewLen := Len - DelCount + ItemCount;
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        for I := 0 to StartPos - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            OutArr.Put(IntToStr(I), Obj.Get(IntToStr(I)), False);
        for J := 0 to ItemCount - 1 do
          OutArr.Put(IntToStr(StartPos + J), AArgs.ValueAt(J + 2), False);
        for I := StartPos + DelCount to Len - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            OutArr.Put(IntToStr(I - DelCount + ItemCount),
              Obj.Get(IntToStr(I)), False);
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
        OutArr := FHeap.NewArray(FHeap.ArrayPrototype);
        for J := 0 to Len - 1 do
          if Obj.HasProperty(IntToStr(J)) then
            OutArr.Put(IntToStr(J), Obj.Get(IntToStr(J)), False);
        OutArr.Put(IntToStr(I), ArgAt(AArgs, 1, FHeap.Undefined), False);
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
          if V.IsObject then
          begin
            M := TJSObject(V).Get('toLocaleString');
            if M is TJSFunction then
            begin
              CallArgs := TJSValueList.Create;
              try
                V := FVM.CallScript(TJSFunction(M), V, CallArgs);
              finally
                CallArgs.Free;
              end;
            end;
          end;
          S := S + V.ToString;
        end;
        Result := FHeap.NewString(S);
      end;
    aoIndexOf:
      begin
        StartPos := 0;
        if AArgs.Count > 1 then
          StartPos := Integer(ToIntValue(AArgs.ValueAt(1)));
        if StartPos < 0 then StartPos := Len + StartPos;
        if StartPos < 0 then StartPos := 0;
        Result := FHeap.NewNumber(-1);
        for I := StartPos to Len - 1 do
          if Obj.HasProperty(IntToStr(I)) and
            StrictEq(Obj.Get(IntToStr(I)), ArgAt(AArgs, 0, FHeap.Undefined)) then
          begin
            Result := FHeap.NewNumber(I);
            Break;
          end;
      end;
    aoLastIndexOf:
      begin
        StartPos := Len - 1;
        if AArgs.Count > 1 then
          StartPos := Integer(ToIntValue(AArgs.ValueAt(1)));
        if StartPos >= Len then StartPos := Len - 1;
        Result := FHeap.NewNumber(-1);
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
        if AArgs.Count > 0 then
          StartPos := Integer(ToIntValue(ArgAt(AArgs, 0, FHeap.Undefined)));
        if AArgs.Count > 1 then
          EndPos := Integer(ToIntValue(AArgs.ValueAt(1)));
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
          for I := 0 to Len - 1 do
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
            Self.AddArrayLikeResult(OutObj, OutCount, V);
            Inc(OutCount);
          end;
        end;
        OutObj.Put('length', FHeap.NewNumber(OutCount), True);
        Result := OutObj;
      end;
    aoReverse:
      begin
        for I := 0 to (Len div 2) - 1 do
        begin
          HasLower := Obj.HasProperty(IntToStr(I));
          HasUpper := Obj.HasProperty(IntToStr(Len - 1 - I));
          if HasLower and HasUpper then
          begin
            V := Obj.Get(IntToStr(I));
            V2 := Obj.Get(IntToStr(Len - 1 - I));
            Obj.Put(IntToStr(I), V2, False);
            Obj.Put(IntToStr(Len - 1 - I), V, False);
          end
          else if HasLower then
          begin
            Obj.Put(IntToStr(Len - 1 - I), Obj.Get(IntToStr(I)), False);
            Obj.DeleteProperty(IntToStr(I), False);
          end
          else if HasUpper then
          begin
            Obj.Put(IntToStr(I), Obj.Get(IntToStr(Len - 1 - I)), False);
            Obj.DeleteProperty(IntToStr(Len - 1 - I), False);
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
          Obj.Put('length', FHeap.NewNumber(0), False);
          Exit(FHeap.Undefined);
        end;
        Result := Obj.Get('0');
        for I := 1 to Len - 1 do
          if Obj.HasProperty(IntToStr(I)) then
            Obj.Put(IntToStr(I - 1), Obj.Get(IntToStr(I)), False)
          else
            Obj.DeleteProperty(IntToStr(I - 1), False);
        Obj.DeleteProperty(IntToStr(Len - 1), False);
        Obj.Put('length', FHeap.NewNumber(Len - 1), False);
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
        for I := Len - 1 downto 0 do
          if Obj.HasProperty(IntToStr(I)) then
            Obj.Put(IntToStr(I + AArgs.Count), Obj.Get(IntToStr(I)), False)
          else
            Obj.DeleteProperty(IntToStr(I + AArgs.Count), False);
        for I := 0 to AArgs.Count - 1 do
          Obj.Put(IntToStr(I), AArgs.ValueAt(I), False);
        Obj.Put('length', FHeap.NewNumber(Len + AArgs.Count), False);
        Result := FHeap.NewNumber(Len + AArgs.Count);
      end;
    aoSplice:
      begin
        StartPos := Integer(ToIntValue(ArgAt(AArgs, 0, FHeap.NewNumber(0))));
        if StartPos < 0 then StartPos := Len + StartPos;
        if StartPos < 0 then StartPos := 0;
        if StartPos > Len then StartPos := Len;
        if AArgs.Count > 1 then
          DelCount := Integer(ToIntValue(AArgs.ValueAt(1)))
        else
          DelCount := Len - StartPos;
        if DelCount < 0 then DelCount := 0;
        if StartPos + DelCount > Len then DelCount := Len - StartPos;
        ItemCount := AArgs.Count - 2;
        if ItemCount < 0 then ItemCount := 0;
        OutObj := Self.ArraySpeciesCreate(Obj, DelCount);
        for I := 0 to DelCount - 1 do
          if Obj.HasProperty(IntToStr(StartPos + I)) then
            Self.AddArrayLikeResult(OutObj, I, Obj.Get(IntToStr(StartPos + I)));
        OutObj.Put('length', FHeap.NewNumber(DelCount), True);
        if ItemCount > DelCount then
        begin
          for I := Len - 1 downto StartPos + DelCount do
            if Obj.HasProperty(IntToStr(I)) then
              Obj.Put(IntToStr(I + ItemCount - DelCount), Obj.Get(IntToStr(I)), False)
            else
              Obj.DeleteProperty(IntToStr(I + ItemCount - DelCount), False);
        end
        else if ItemCount < DelCount then
        begin
          for I := StartPos + DelCount to Len - 1 do
            if Obj.HasProperty(IntToStr(I)) then
              Obj.Put(IntToStr(I + ItemCount - DelCount), Obj.Get(IntToStr(I)), False)
            else
              Obj.DeleteProperty(IntToStr(I + ItemCount - DelCount), False);
          for I := Len - (DelCount - ItemCount) to Len - 1 do
            Obj.DeleteProperty(IntToStr(I), False);
        end;
        for I := 0 to ItemCount - 1 do
          Obj.Put(IntToStr(StartPos + I), AArgs.ValueAt(I + 2), False);
        NewLen := Len - DelCount + ItemCount;
        Obj.Put('length', FHeap.NewNumber(NewLen), False);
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
        if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) and
          (not (AArgs.ValueAt(0) is TJSFunction)) then
          raise EJSThrow.Create('TypeError: comparator is not a function',
            nil, 0, 0);
        SortVals := TJSValueList.Create;
        UndefinedCount := 0;
        try
          for I := 0 to Len - 1 do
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
                  Cmp := Integer(ToIntValue(FVM.CallScript(TJSFunction(
                    AArgs.ValueAt(0)), FHeap.Undefined, CallArgs)));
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
          OutCount := 0;
          for I := 0 to SortVals.Count - 1 do
          begin
            Obj.Put(IntToStr(OutCount), SortVals.ValueAt(Integer(I)), False);
            Inc(OutCount);
          end;
          for I := 1 to UndefinedCount do
          begin
            Obj.Put(IntToStr(OutCount), FHeap.Undefined, False);
            Inc(OutCount);
          end;
          while OutCount < Len do
          begin
            Obj.DeleteProperty(IntToStr(OutCount), False);
            Inc(OutCount);
          end;
          Obj.Put('length', FHeap.NewNumber(Len), False);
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
