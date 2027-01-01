unit jsengine;
{$mode objfpc}{$H+}

{ jsengine — публичный API встраивания. / Public embedding API.
  Назначение: единственный публичный класс TJSEngine, подключаемый к
  пользовательским программам на Lazarus/FPC.
  EN: Single public TJSEngine class for embedding in Lazarus/FPC applications.
  Multi-realm: CreateRealm создаёт TJSRealm с отдельными global/env/интринсиками
  и per-realm TJSRealmServices; EvaluateInRealm/EvaluateModuleInRealm,
  RegisterFunctionInRealm/SetRealmGlobalValue/NewIsHTMLDDAFunctionInRealm;
  primary API (Global/Evaluate/RegisterFunction) остаётся для primary realm.
  Устройство: экземпляр владеет TJSHeap, глобальным объектом, TJSEnv, TJSVM и
  встроенными библиотеками (jscollections/jspromise/jstypedarray/jsatomics);
  Evaluate/
  ExecuteFile разбирают и компилируют код, исполняют программу, опустошают
  очередь микрозадач Promise/queueMicrotask, cleanup-очередь
  FinalizationRegistry на idle-границе и освобождают pending-прототипы
  на следующей границе; EvaluateModule запускает module graph и возвращает
  completion Promise<namespace> (top-level await входит в контракт);
  OnModuleImportMeta наполняет стабильный import.meta модуля; JSON-модули
  парсятся через engine JSON parser;
  RegisterFunction/GetGlobal/SetGlobal и JSON helpers (ParseJSON/
  StringifyJSON/StringifyJSONValue) дают хост-доступ. OnResolveUnknownIdentifier —
  публичный host-хук ленивого разрешения неизвестных идентификаторов (DOM/
  Pascal-объекты): вызывается только при чтении неразрешённого имени, получает
  (AEngine, AName), возвращает Boolean + out TJSValue; успех материализует
  значение как глобальное свойство, реентрантность защищена флагом heap-а.
  OnResolveUnknownProperty лениво разрешает отсутствующие обычные свойства
  host-wrapper-ов; BindIndexedProperty привязывает индексированные свойства
  (Page[12]), DetachHostObject отцепляет кэшированный wrapper по Pascal-объекту;
  WrapObject использует слабый per-engine кэш wrapper-ов.
  Protect/Unprotect
  удерживают значения хоста, CollectGarbage запускает сборку вручную,
  свойства GC* отдают статистику, HeapSnapshotJSON — агрегатный JSON-снимок
  без внутренних указателей. W6 tooling: per-engine глобальный `console`,
  маршрутизируемый через print (jstooling.pas), per-engine реестр Source Map
  v3 (jssourcemap.pas; обычные/indexed `sections`, names, sourcesContent,
  mapped-координаты кадров/ошибок, MapStackString для готовой строки стека) и
  per-engine runtime-профилировщик (счётчики опкодов и sampling callback).
  Отладчик M14/M57 владеет TJSDebugger:
  breakpoint-ы, шаги, кадры/переменные, call/return/throw/uncaught события,
  private-aware debug eval и синхронный OnDebugPause; Evaluate/ProcessDeferred/
  CollectGarbage запрещены во время паузы. Опциональное файловое расширение M16
  (`jsfs.pas`) включается EnableFileSystem и ставит sandboxed `fs`; по умолчанию
  выключено. Глобального изменяемого состояния нет, поэтому разные экземпляры
  изолированы и могут работать в разных потоках.
  EN: Multi-realm: CreateRealm creates a TJSRealm with its own global/env/
  intrinsics and per-realm TJSRealmServices; EvaluateInRealm/
  EvaluateModuleInRealm and realm host-install helpers are available; the
  primary API (Global/Evaluate/RegisterFunction) targets the primary realm.
  EN: The instance owns TJSHeap, global object, TJSEnv, TJSVM and built-in
  libraries (including typed arrays and Atomics); Evaluate/ExecuteFile parse/compile/execute code, drain Promise
  microtasks and the FinalizationRegistry cleanup queue at idle boundaries,
  and release pending prototypes on the next boundary; EvaluateModule provides the module
  goal with host loader callbacks and returns a completion Promise<namespace>
  (top-level await is supported); OnModuleImportMeta populates the module's
  stable import.meta; JSON modules use the engine JSON parser;
  RegisterFunction/GetGlobal/SetGlobal
  provide host access. OnResolveUnknownIdentifier is the public lazy
  unknown-identifier host hook (DOM/Pascal objects): invoked only when reading
  an unresolved name, receives (AEngine, AName), returns Boolean + out TJSValue;
  success materializes the value as a global property, and a heap reentrancy
  flag guards recursion. OnResolveUnknownProperty resolves missing ordinary
  properties of host wrappers; BindIndexedProperty binds indexed properties
  (Page[12]); DetachHostObject detaches a cached wrapper by Pascal object;
  WrapObject uses a weak per-engine wrapper cache. Protect/Unprotect retain host values, CollectGarbage
  triggers manual collection, GC* properties expose stats and HeapSnapshotJSON
  returns aggregate JSON without internal pointers. W6 tooling adds a per-engine
  `console` routed through print, a per-engine Source Map v3 registry (regular
  and indexed `sections`, names, sourcesContent, mapped frame/error coordinates
  and MapStackString for supplied stack text), and a per-engine runtime
  profiler (opcode counters and sampling callback). Debugger M14/M57 owns
  TJSDebugger: breakpoints, stepping, frames/variables, call/return/throw/
  uncaught events, private-aware debug eval and synchronous OnDebugPause;
  Evaluate/ProcessDeferred/CollectGarbage are forbidden while paused. Optional
  file extension M16 (`jsfs.pas`) is enabled by EnableFileSystem and sets a
  sandboxed `fs`; disabled by default. No mutable global state, so instances are
  isolated and can run in different threads.
  Связи: агрегирует jslexer/jsparser/jscompiler/jsvm/jsbuiltins/jsstdlib/
  jscollections/jspromise/jsjson/jsdate/jsregex/jsdebug/jsfs/jsmodules;
  используется JScript.lpr.
  EN: Aggregates jslexer/jsparser/jscompiler/jsvm/jsbuiltins/jsstdlib/
  jscollections/jspromise/jsjson/jsdate/jsregex/jsdebug/jsfs/jsmodules; used by
  JScript.lpr. }

interface

uses
  SysUtils, Classes, SyncObjs, Math, jscore, jslexer, jsast, jsparser, jscompiler, jsopcode,
  jsvm, jsbuiltins, jsstdlib, jscollections, jspromise, jsjson, jsdate,
  jsregex, jshost, jsdefer, jsdebug, jsfs, jsmodules, jstypedarray,
  jsatomics, jsintl, jsproxy, jstooling, jssourcemap;

type
  TJSEventHandler = class
  public
    Name: UnicodeString;
    Callback: TJSValue;
    Token: Int64;
  end;

  TJSEventHandlerList = class(TList)
  public
    function HandlerAt(AIndex: Integer): TJSEventHandler;
    procedure AddHandler(AHandler: TJSEventHandler);
  end;

  TJSEngine = class;
  TJSRealm = jscore.TJSRealm;
  TJSModuleResolveEvent = procedure(AEngine: TJSEngine;
    const ASpecifier, AReferrer: UnicodeString;
    var AResolved: UnicodeString) of object;
  TJSModuleLoadEvent = procedure(AEngine: TJSEngine;
    const ASpecifier: UnicodeString; var ASource: UnicodeString;
    var AFound: Boolean) of object;
  TJSModuleImportMetaEvent = procedure(AEngine: TJSEngine;
    const ASpecifier: UnicodeString; AMeta: TJSValue) of object;
  TJSUnhandledRejectionEvent = procedure(AEngine: TJSEngine;
    const AReason: TJSValue) of object;
  // Ленивое разрешение неизвестного идентификатора: AEngine — контекст,
  // AName — имя из JS; True и заполненный AValue (значение этого движка)
  // материализуют глобальное свойство, False даёт обычную семантику
  // отсутствующего имени. Контракт callback-а — USER_API_MANUAL §13.
  // EN: Lazy unknown-identifier resolution: AEngine is the context, AName is
  // the JS name; True with AValue (a value of this engine) materializes the
  // global property, False applies ordinary missing-name semantics. Callback
  // contract — USER_API_MANUAL §13.
  TJSResolveUnknownIdentifierEvent = function(AEngine: TJSEngine;
    const AName: UnicodeString; out AValue: TJSValue): Boolean of object;
  // Ленивое разрешение отсутствующего обычного свойства host-wrapper-а.
  // AOwner — wrapper-владелец (nil для корневого имени), AOwnerHost — его
  // Pascal-объект. True с AValue разрешает свойство и материализует его на
  // владельце; False сохраняет обычную семантику отсутствующего свойства.
  // EN: Lazy missing ordinary-property resolver for a host wrapper. AOwner is
  // the owner wrapper (nil for a root name), AOwnerHost is its Pascal object.
  // True with AValue resolves and materializes the property on the owner;
  // False keeps ordinary missing-property semantics.
  TJSResolveUnknownPropertyEvent = function(AEngine: TJSEngine;
    AOwner: TJSObject; AOwnerHost: TObject; const AName: UnicodeString;
    out AValue: TJSValue): Boolean of object;
  TJSDebugPauseReason = jsdebug.TJSDebugPauseReason;
  TJSDebugEvent = procedure(AEngine: TJSEngine;
    AReason: TJSDebugPauseReason) of object;
  // Sampling-callback runtime-профилировщика; AOpcode — индекс TJSOPCode.
  // EN: Runtime profiler sampling callback; AOpcode is a TJSOPCode index.
  TJSProfileEvent = procedure(AEngine: TJSEngine;
    const ASourceName: UnicodeString; ALine, AColumn: Integer;
    const AFunctionName: UnicodeString; AOpcode: Integer;
    ADepth: Integer) of object;
  EJSBudgetExceeded = jsvm.EJSBudgetExceeded;
  EJSValueLifetimeError = jscore.EJSValueLifetimeError;
  EJSMemoryLimitExceeded = jscore.EJSMemoryLimitExceeded;
  TJSDebugVariableState = jsvm.TJSDebugVariableState;
  TJSFileSystemOptions = jsfs.TJSFileSystemOptions;
  TJSIntlLocaleParams = jsintl.TJSIntlLocaleParams;

const
  dprBreakpoint = jsdebug.dprBreakpoint;
  dprStep = jsdebug.dprStep;
  dprPause = jsdebug.dprPause;
  dprEntry = jsdebug.dprEntry;
  dprException = jsdebug.dprException;
  dprCall = jsdebug.dprCall;
  dprReturn = jsdebug.dprReturn;
  dprThrow = jsdebug.dprThrow;
  dvsValue = jsvm.dvsValue;
  dvsMissing = jsvm.dvsMissing;
  dvsUninitialized = jsvm.dvsUninitialized;
  fsoRead = jsfs.fsoRead;
  fsoWrite = jsfs.fsoWrite;
  fsoCreate = jsfs.fsoCreate;
  fsoDelete = jsfs.fsoDelete;
  fsoList = jsfs.fsoList;
  fsoMeta = jsfs.fsoMeta;

function DefaultIntlLocaleParams: TJSIntlLocaleParams;

type
  // Per-realm набор встроенных библиотек. Каждый TJSRealm владеет своими
  // экземплярами support-классов, поэтому их FGlobal/прототипы/конструкторы
  // относятся именно к этому realm; engine хранит список для GC-корней,
  // ProcessDeferred и Intl-конфигурации.
  // EN: Per-realm built-in library set. Each TJSRealm owns its support
  // instances, so their FGlobal/prototypes/constructors belong to that realm;
  // engine keeps the list for GC roots, ProcessDeferred and Intl configuration.
  TJSRealmServices = class
  public
    Realm: TJSRealm;
    Builtins: TJSBuiltins;
    Stdlib: TJSStdlib;
    Collections: TJSCollections;
    TypedArrays: TJSTypedArrays;
    Atomics: TJSAtomicsSupport;
    Proxy: TJSProxySupport;
    Promise: TJSPromiseSupport;
    Json: TJSJson;
    Date: TJSDateSupport;
    Intl: TJSIntlSupport;
    RegExp: TRegExpSupport;
    Modules: TJSModuleManager;
    procedure FreeAll;
  end;

  TJSEngine = class
  private
    FHeap: TJSHeap;
    FPrimaryRealm: TJSRealm;
    FGlobal: TJSObject;
    FGlobalEnv: TJSEnv;
    FVM: TJSVM;
    FBuiltins: TJSBuiltins;
    FStdlib: TJSStdlib;
    FCollections: TJSCollections;
    FTypedArrays: TJSTypedArrays;
    FAtomics: TJSAtomicsSupport;
    FIntl: TJSIntlSupport;
    FConsole: TJSConsoleSupport;
    FSourceMaps: TJSSourceMapRegistry;
    FProxy: TJSProxySupport;
    FPromise: TJSPromiseSupport;
    FJson: TJSJson;
    FDate: TJSDateSupport;
    FRegExp: TRegExpSupport;
    FProtos: TList;
    FServices: TList;
    FPrimaryServices: TJSRealmServices;
    FDeferred: TJSDeferredList;
    FDeferredLock: TCriticalSection;
    FCurrentDeferred: TJSDeferredEntry;
    FNextDeferredToken: Int64;
    FDeferredErrors: Int64;
    FMicrotaskDepth: Integer;
    FFinalizationDepth: Integer;
    FEventHandlers: TJSEventHandlerList;
    FNextEventToken: Int64;
    FEventCallbacks: TJSValueList;
    FEventArgs: TJSValueList;
    FLastError: UnicodeString;
    FLastErrorSource: UnicodeString;
    FLastErrorLine: Integer;
    FLastErrorColumn: Integer;
    FLastErrorMappedSource: UnicodeString;
    FLastErrorMappedLine: Integer;
    FLastErrorMappedColumn: Integer;
    FDebugger: TJSDebugger;
    FOnDebugPause: TJSDebugEvent;
    FFileSystem: TJSFileSystem;
    FModules: TJSModuleManager;
    FModuleHost: TJSModuleHost;
    FOnModuleResolve: TJSModuleResolveEvent;
    FOnModuleLoad: TJSModuleLoadEvent;
    FOnModuleImportMeta: TJSModuleImportMetaEvent;
    FOnUnhandledRejection: TJSUnhandledRejectionEvent;
    FUnhandledRejectionCount: Int64;
    FOnProfileSample: TJSProfileEvent;
    FOnResolveUnknownIdentifier: TJSResolveUnknownIdentifierEvent;
    FOnResolveUnknownProperty: TJSResolveUnknownPropertyEvent;
    // Трамплин между TJSHeap-хуком (без зависимости от jsengine) и публичным
    // событием; инициализирует AValue := nil перед вызовом.
    // EN: Trampoline between the TJSHeap hook (independent of jsengine) and
    // the public event; initializes AValue := nil before the call.
    function CreateRealmServices(ARealm: TJSRealm): TJSRealmServices;
    function ServicesForRealm(ARealm: TJSRealm): TJSRealmServices;
    function CurrentServices: TJSRealmServices;
    function VMOnDynamicImport(const ASpecifier: TJSValue;
      const AReferrer: UnicodeString; const AOptions: TJSValue): TJSValue;
    function VMOnImportMeta(const AModuleSpecifier: UnicodeString): TJSValue;
    function PumpAllAtomics: Boolean;
    procedure CheckAllUnhandledRejections;
    function ResolveUnknownIdentifierHook(const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
    function ResolveUnknownPropertyHook(AOwner: TJSObject;
      AOwnerHost: TObject; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
    procedure VMProfileSample(const ASourceName: UnicodeString;
      ALine, AColumn: Integer; const AFunctionName: UnicodeString;
      AOpcode: TJSOPCode; ADepth: Integer);
    function GetProfilerEnabled: Boolean;
    procedure SetProfilerEnabled(AValue: Boolean);
    function GetProfilerSampleInterval: Integer;
    procedure SetProfilerSampleInterval(AValue: Integer);
    function GetProfilerSamples: Int64;
    procedure SetOnProfileSample(AValue: TJSProfileEvent);
    procedure PromiseUnhandled(const AReason: TJSValue);
    procedure SetLastError(const AMessage: UnicodeString);
    procedure SetLastErrorAt(const AMessage: UnicodeString;
      const ASourceName: UnicodeString; ALine, AColumn: Integer);
    function GetDebugMappedCurrentSource: UnicodeString;
    function GetDebugMappedCurrentLine: Integer;
    function GetDebugMappedCurrentColumn: Integer;
    procedure DebugPauseNotify(AReason: TJSDebugPauseReason);
    function GetAtomicsWaitAllowed: Boolean;
    procedure SetAtomicsWaitAllowed(AValue: Boolean);
    function GetDebugEnabled: Boolean;
    procedure SetDebugEnabled(AValue: Boolean);
    function GetDebugPaused: Boolean;
    function GetDebugCurrentSource: UnicodeString;
    function GetDebugCurrentLine: Integer;
    function GetDebugCurrentColumn: Integer;
    function GetDebugBreakOnException: Boolean;
    procedure SetDebugBreakOnException(AValue: Boolean);
    function GetDebugBreakOnUncaughtException: Boolean;
    procedure SetDebugBreakOnUncaughtException(AValue: Boolean);
    function GetDebugBreakOnCall: Boolean;
    procedure SetDebugBreakOnCall(AValue: Boolean);
    function GetDebugBreakOnReturn: Boolean;
    procedure SetDebugBreakOnReturn(AValue: Boolean);
    function GetDebugPauseReason: TJSDebugPauseReason;
    function GetDebugCurrentException: TJSValue;
    function GetDebugReturnValue: TJSValue;
    function GetFileSystemEnabled: Boolean;
    function GetFileSystemRoot: UnicodeString;
    function FileSystemPostCallback(const ACallback: TJSValue;
      AArgs: TJSValueList): Boolean;
    procedure SetupTimerFunctions;
    function TimerDelay(AArgs: TJSValueList; AIndex: Integer): Integer;
    function TimerToken(AArgs: TJSValueList): Int64;
    function JSSetTimeoutCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function JSSetIntervalCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function JSClearTimerCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure MarkExtraRoots(AHeap: TJSHeap);
    procedure ReleasePendingProtos;
    // Выполняет очередь микрозадач (Promise/queueMicrotask) до опустошения.
    // EN: Runs the microtask queue (Promise/queueMicrotask) until empty.
    procedure DrainMicrotasks;
    // Выполняет post-GC cleanup callbacks FinalizationRegistry. Возвращает
    // True, если была выполнена хотя бы одна задача.
    // EN: Runs FinalizationRegistry post-GC cleanup callbacks. Returns True
    // when at least one job was executed.
    function DrainFinalizationJobs: Boolean;
    procedure MarkDeferredRoots(AHeap: TJSHeap);
    function GetDeferredCount: Integer;
    function GetDeferredErrorCount: Int64;
    function GetGCAutoEnabled: Boolean;
    procedure SetGCAutoEnabled(AValue: Boolean);
    function GetGCThreshold: Integer;
    procedure SetGCThreshold(AValue: Integer);
    function GetGCCollectionCount: Int64;
    function GetGCLiveValueCount: Integer;
    function GetGCLiveEnvCount: Integer;
    function GetGCProtectedCount: Integer;
    function GetGCLastCollectedCount: Int64;
    function GetMemoryLimit: Int64;
    procedure SetMemoryLimit(AValue: Int64);
    function GetRegExpStackLimit: Int64;
    procedure SetRegExpStackLimit(AValue: Int64);
    function GetRegExpStepLimit: Int64;
    procedure SetRegExpStepLimit(AValue: Int64);
    function GetMemoryUsed: Int64;
    function GetPeakMemory: Int64;
    function GetStepLimit: Int64;
    procedure SetStepLimit(AValue: Int64);
    function GetEvalBudget: Int64;
    procedure SetEvalBudget(AValue: Int64);
    function GetTimeLimitMs: Int64;
    procedure SetTimeLimitMs(AValue: Int64);
    function GetExecutionCancelled: Boolean;
    function GetEventHandlerCount: Integer;
    function GetDebugValueLifetime: Boolean;
    procedure SetDebugValueLifetime(AValue: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    // Создаёт новый realm с полным стандартным набором встроенных объектов;
    // realm живёт до Destroy движка и участвует в GC-корнях.
    // EN: Creates a new realm with a full standard intrinsic set; the realm
    // lives until engine destruction and participates in GC roots.
    function CreateRealm: TJSRealm;
    function RealmGlobal(ARealm: TJSRealm): TJSObject;
    function EvaluateInRealm(ARealm: TJSRealm;
      const ASource, ASourceName: UnicodeString): TJSValue;
    function EvaluateModuleInRealm(ARealm: TJSRealm;
      const ASource, ASpecifier: UnicodeString): TJSValue;
    function Evaluate(const ASource, ASourceName: UnicodeString): TJSValue;
    function EvaluateModule(const ASource, ASpecifier: UnicodeString): TJSValue;
    function ExecuteFile(const AFileName: UTF8String): TJSValue;
    function ParseJSON(const AJson: UnicodeString): TJSValue;
    // Загружает дополнительную Intl-локаль из JSON-файла (UTF-8) в текущий
    // engine. Ошибка разбора/чтения пробрасывается. Формат — USER_API_MANUAL §7.5.
    // EN: Loads an additional Intl locale from a UTF-8 JSON file into this
    // engine. Parse/read errors propagate. Format: USER_API_MANUAL §7.5.
    procedure LoadIntlLocale(const AFileName: UnicodeString);
    procedure RegisterIntlLocaleJSON(const AJson: UnicodeString);
    procedure RegisterIntlLocale(const ALocale: UnicodeString;
      const AParams: TJSIntlLocaleParams);
    function GetIntlDefaultLocale: UnicodeString;
    procedure SetIntlDefaultLocale(const AValue: UnicodeString);

    // Host-facing heap snapshot/statistics (W6): JSON-строка с агрегатными
    // счётчиками без внутренних указателей. Не запускает GC.
    // EN: Host-facing heap snapshot/statistics (W6): JSON aggregate counters,
    // no internal pointers; does not trigger GC.
    function HeapSnapshotJSON: UnicodeString;

    // Source Map v3 (W6 tooling): generated line/column — 1-based, как в
    // отладчике; original source/line/column — 1-based. При отсутствии карты
    // MapSourceLocation/Ex возвращают False, DebugMapped*/LastErrorMapped*
    // сохраняют исходные координаты. Поддерживаются обычные и indexed
    // (`sections`) карты, names и sourcesContent (MapSourceLocationEx).
    // MapStackString отображает ссылки `generated:line:col` в произвольной
    // строке стека (движок сам Error.stack не создаёт).
    // EN: Source Map v3 (W6 tooling): 1-based generated and original
    // coordinates; mapped getters fall back to raw coordinates when no map.
    // Supports regular and indexed (`sections`) maps, names and sourcesContent
    // (MapSourceLocationEx). MapStackString rewrites `generated:line:col`
    // references in a supplied stack text (the engine does not synthesize
    // Error.stack itself).
    procedure RegisterSourceMap(const AGeneratedSource,
      ASourceMapJSON: UnicodeString);
    procedure ClearSourceMaps;
    function MapSourceLocation(const AGeneratedSource: UnicodeString;
      AGeneratedLine, AGeneratedColumn: Integer;
      out AOriginalSource: UnicodeString;
      out AOriginalLine, AOriginalColumn: Integer): Boolean;
    function MapSourceLocationEx(const AGeneratedSource: UnicodeString;
      AGeneratedLine, AGeneratedColumn: Integer;
      out AOriginalSource: UnicodeString;
      out AOriginalLine, AOriginalColumn: Integer;
      out AOriginalName, AOriginalContent: UnicodeString): Boolean;
    function MapStackString(const AStack: UnicodeString): UnicodeString;

    // Runtime-профилировщик (W6 tooling): per-engine счётчики опкодов и
    // low-overhead sampling callback (интервал в инструкциях; 0 — только
    // счётчики). Не заменяет compile-time -dJS_OP_PROFILE (jsvm), но всегда
    // доступен host-у и не использует глобального состояния.
    // EN: Per-engine runtime opcode counters and low-overhead sampling
    // callback; compile-time -dJS_OP_PROFILE remains supported separately.
    procedure StartProfiler;
    procedure StopProfiler;
    procedure ResetProfiler;
    function ProfilerInstructionCount: Int64;
    function ProfilerOpcodeCount(AOpcode: Integer): Int64;
    function ProfilerOpcodeName(AOpcode: Integer): UnicodeString;
    // Счётчики fallthrough-пар опкодов доступны только при сборке с
    // -dJS_OP_PROFILE; без него возвращается 0.
    // EN: Fallthrough opcode-pair counters are available only with
    // -dJS_OP_PROFILE; without it this returns 0.
    function ProfilerPairCount(AFirst, ASecond: Integer): Int64;
    procedure ProfilerSetOpProfileDumpEnabled(AValue: Boolean);
    function ProfilerSnapshotJSON: UnicodeString;
    property ProfilerEnabled: Boolean read GetProfilerEnabled
      write SetProfilerEnabled;
    property ProfilerSampleInterval: Integer read GetProfilerSampleInterval
      write SetProfilerSampleInterval;
    property ProfilerSamples: Int64 read GetProfilerSamples;
    property OnProfileSample: TJSProfileEvent read FOnProfileSample
      write SetOnProfileSample;
    function StringifyJSON(const AValue: TJSValue;
      ASpaces: Integer = 0): UnicodeString;
    function StringifyJSONValue(const AValue: TJSValue;
      ASpaces: Integer = 0): TJSValue;
    procedure RegisterFunction(const AName: UnicodeString;
      ACallback: TJSFunctionCallback; AUserData: Pointer = nil);
    // Установка host-функции/значения в конкретном realm (текущий realm
    // временно переключается и восстанавливается).
    // EN: Installs a host function/value in a specific realm (current realm
    // is temporarily switched and restored).
    procedure RegisterFunctionInRealm(ARealm: TJSRealm;
      const AName: UnicodeString; ACallback: TJSFunctionCallback;
      AUserData: Pointer = nil);
    procedure SetRealmGlobalValue(ARealm: TJSRealm;
      const AName: UnicodeString; AValue: TJSValue);
    function NewIsHTMLDDAFunctionInRealm(ARealm: TJSRealm): TJSFunction;
    function GetGlobal(const AName: UnicodeString): TJSValue;
    procedure SetGlobal(const AName: UnicodeString; const AValue: TJSValue);

    function NewNumber(const AValue: Double): TJSValue;
    function NewBigInt(const AValue: UnicodeString): TJSValue;
    function NewString(const AValue: UnicodeString): TJSValue;
    function NewBoolean(const AValue: Boolean): TJSValue;
    function NewObject: TJSObject;
    function NewArray: TJSArray;
    function UndefinedValue: TJSValue; inline;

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

    function Protect(const AValue: TJSValue): Int64;
    procedure Unprotect(AToken: Int64);
    function CollectGarbage: Int64;

    property DebugEnabled: Boolean read GetDebugEnabled write SetDebugEnabled;
    property DebugPaused: Boolean read GetDebugPaused;
    property DebugCurrentSource: UnicodeString read GetDebugCurrentSource;
    property DebugCurrentLine: Integer read GetDebugCurrentLine;
    property DebugCurrentColumn: Integer read GetDebugCurrentColumn;
    property DebugBreakOnException: Boolean read GetDebugBreakOnException
      write SetDebugBreakOnException;
    property DebugBreakOnUncaughtException: Boolean
      read GetDebugBreakOnUncaughtException
      write SetDebugBreakOnUncaughtException;
    property DebugBreakOnCall: Boolean read GetDebugBreakOnCall
      write SetDebugBreakOnCall;
    property DebugBreakOnReturn: Boolean read GetDebugBreakOnReturn
      write SetDebugBreakOnReturn;
    property DebugPauseReason: TJSDebugPauseReason read GetDebugPauseReason;
    property DebugCurrentException: TJSValue read GetDebugCurrentException;
    property DebugReturnValue: TJSValue read GetDebugReturnValue;
    property DebugMappedCurrentSource: UnicodeString
      read GetDebugMappedCurrentSource;
    property DebugMappedCurrentLine: Integer read GetDebugMappedCurrentLine;
    property DebugMappedCurrentColumn: Integer read GetDebugMappedCurrentColumn;
    property OnDebugPause: TJSDebugEvent read FOnDebugPause write FOnDebugPause;

    function SetBreakpoint(const ASourceName: UnicodeString; ALine: Integer;
      const ACondition: UnicodeString = ''): Integer;
    function SetBreakpointEx(const ASourceName: UnicodeString; ALine: Integer;
      const ACondition: UnicodeString; AIgnoreCount: Integer;
      ATemporary: Boolean): Integer;
    function SetFunctionBreakpoint(const AFunctionName: UnicodeString;
      const ACondition: UnicodeString = ''): Integer;
    procedure SetBreakpointEnabled(AId: Integer; AEnabled: Boolean);
    procedure ClearBreakpoint(AId: Integer);
    procedure ClearAllBreakpoints;
    function DebugBreakpointCount: Integer;
    function DebugBreakpointHitCount(AId: Integer): Int64;

    procedure DebugPause;
    procedure DebugContinue;
    procedure DebugStepInto;
    procedure DebugStepOver;
    procedure DebugStepOut;
    procedure DebugRunToLine(ALine: Integer);

    function DebugSourceText(const ASourceName: UnicodeString): UnicodeString;
    function DebugFrameCount: Integer;
    function DebugFrameName(AIndex: Integer): UnicodeString;
    function DebugFrameSource(AIndex: Integer): UnicodeString;
    function DebugFrameLine(AIndex: Integer): Integer;
    function DebugFrameColumn(AIndex: Integer): Integer;
    function DebugMappedFrameSource(AIndex: Integer): UnicodeString;
    function DebugMappedFrameLine(AIndex: Integer): Integer;
    function DebugMappedFrameColumn(AIndex: Integer): Integer;
    function DebugFrameThis(AIndex: Integer): TJSValue;
    function DebugLocalCount(AIndex: Integer): Integer;
    function DebugLocalName(AIndex, AItem: Integer): UnicodeString;
    function DebugLocalValue(AIndex, AItem: Integer): TJSValue;
    function DebugLocalState(AIndex, AItem: Integer): TJSDebugVariableState;
    function DebugGetVariable(const AName: UnicodeString;
      AFrame: Integer = 0): TJSValue;
    function DebugVariableState(const AName: UnicodeString;
      AFrame: Integer = 0): TJSDebugVariableState;
    procedure DebugSetVariable(const AName: UnicodeString;
      const AValue: TJSValue; AFrame: Integer = 0);
    function DebugEvaluate(const ASource: UnicodeString;
      AFrame: Integer = 0): TJSValue;

    procedure EnableFileSystem(const ARootDir: UnicodeString;
      AOptions: TJSFileSystemOptions);
    procedure DisableFileSystem;
    property FileSystemEnabled: Boolean read GetFileSystemEnabled;
    property FileSystemRoot: UnicodeString read GetFileSystemRoot;
    property OnModuleResolve: TJSModuleResolveEvent read FOnModuleResolve
      write FOnModuleResolve;
    property OnModuleLoad: TJSModuleLoadEvent read FOnModuleLoad
      write FOnModuleLoad;
    property OnModuleImportMeta: TJSModuleImportMetaEvent
      read FOnModuleImportMeta write FOnModuleImportMeta;
    property OnUnhandledRejection: TJSUnhandledRejectionEvent
      read FOnUnhandledRejection write FOnUnhandledRejection;
    property UnhandledRejectionCount: Int64 read FUnhandledRejectionCount;
    property OnResolveUnknownIdentifier: TJSResolveUnknownIdentifierEvent
      read FOnResolveUnknownIdentifier write FOnResolveUnknownIdentifier;
    property OnResolveUnknownProperty: TJSResolveUnknownPropertyEvent
      read FOnResolveUnknownProperty write FOnResolveUnknownProperty;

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

    function RegisterEventHandler(const AName: UnicodeString;
      const ACallback: TJSValue): Int64;
    function UnregisterEventHandler(AToken: Int64): Boolean;
    function EmitEvent(const AName: UnicodeString;
      AArgs: TJSValueList = nil): Integer;
    procedure ClearEventHandlers;
    property EventHandlerCount: Integer read GetEventHandlerCount;

    property GCAutoEnabled: Boolean read GetGCAutoEnabled write SetGCAutoEnabled;
    property DebugValueLifetime: Boolean read GetDebugValueLifetime
      write SetDebugValueLifetime;
    property GCThreshold: Integer read GetGCThreshold write SetGCThreshold;
    property GCCollectionCount: Int64 read GetGCCollectionCount;
    property GCLiveValueCount: Integer read GetGCLiveValueCount;
    property GCLiveEnvCount: Integer read GetGCLiveEnvCount;
    property GCProtectedCount: Integer read GetGCProtectedCount;
    property GCLastCollectedCount: Int64 read GetGCLastCollectedCount;
    property MemoryLimit: Int64 read GetMemoryLimit write SetMemoryLimit;
    property RegExpStackLimit: Int64 read GetRegExpStackLimit write SetRegExpStackLimit;
    property RegExpStepLimit: Int64 read GetRegExpStepLimit write SetRegExpStepLimit;
    property MemoryUsed: Int64 read GetMemoryUsed;
    property PeakMemory: Int64 read GetPeakMemory;
    property DeferredCount: Integer read GetDeferredCount;
    property DeferredErrorCount: Int64 read GetDeferredErrorCount;
    property StepLimit: Int64 read GetStepLimit write SetStepLimit;
    property EvalBudget: Int64 read GetEvalBudget write SetEvalBudget;
    property TimeLimitMs: Int64 read GetTimeLimitMs write SetTimeLimitMs;
    property ExecutionCancelled: Boolean read GetExecutionCancelled;
    property IntlDefaultLocale: UnicodeString read GetIntlDefaultLocale
      write SetIntlDefaultLocale;
    procedure RequestCancel;
    procedure ResetCancel;

    property Global: TJSObject read FGlobal;
    // Атомарный wait разрешён только на worker-потоке (или если host явно
    // включил его); на UI/main-потоке он блокирует event loop.
    // EN: Atomics.wait is allowed only on a worker thread (or when the host
    // explicitly enables it); it would block the UI/main event loop.
    property AtomicsWaitAllowed: Boolean read GetAtomicsWaitAllowed
      write SetAtomicsWaitAllowed;
    property LastError: UnicodeString read FLastError;
    property LastErrorSource: UnicodeString read FLastErrorSource;
    property LastErrorLine: Integer read FLastErrorLine;
    property LastErrorColumn: Integer read FLastErrorColumn;
    property LastErrorMappedSource: UnicodeString read FLastErrorMappedSource;
    property LastErrorMappedLine: Integer read FLastErrorMappedLine;
    property LastErrorMappedColumn: Integer read FLastErrorMappedColumn;
  end;

implementation

function TJSEventHandlerList.HandlerAt(AIndex: Integer): TJSEventHandler;
begin
  Result := TJSEventHandler(Items[AIndex]);
end;

procedure TJSEventHandlerList.AddHandler(AHandler: TJSEventHandler);
begin
  inherited Add(Pointer(AHandler));
end;

// Верхнеуровневые прототипы отпускаются на следующей границе Evaluate/GC;
// выжившие замыкания удерживают свои вложенные прототипы сами.
// EN: Top-level prototypes are released at the next Evaluate/GC boundary; surviving closures
// EN: keep their nested prototypes themselves.
procedure TJSEngine.ReleasePendingProtos;
var
  I: Integer;
begin
  for I := 0 to FProtos.Count - 1 do
    TJSFunctionProto(FProtos[I]).Release;
  FProtos.Clear;
end;

function TJSEngine.GetGCAutoEnabled: Boolean;
begin
  Result := FHeap.AutoGC;
end;

procedure TJSEngine.SetGCAutoEnabled(AValue: Boolean);
begin
  FHeap.AutoGC := AValue;
end;

function TJSEngine.GetGCThreshold: Integer;
begin
  Result := FHeap.GCThreshold;
end;

procedure TJSEngine.SetGCThreshold(AValue: Integer);
begin
  FHeap.GCThreshold := AValue;
end;

function TJSEngine.GetGCCollectionCount: Int64;
begin
  Result := FHeap.CollectionCount;
end;

function TJSEngine.GetGCLiveValueCount: Integer;
begin
  Result := FHeap.LiveValueCount;
end;

function TJSEngine.GetGCLiveEnvCount: Integer;
begin
  Result := FHeap.LiveEnvCount;
end;

function TJSEngine.GetGCProtectedCount: Integer;
begin
  Result := FHeap.ProtectedCount;
end;

function TJSEngine.GetMemoryLimit: Int64;
begin
  Result := FHeap.MemoryLimit;
end;

procedure TJSEngine.SetMemoryLimit(AValue: Int64);
begin
  FHeap.MemoryLimit := AValue;
end;

function TJSEngine.GetRegExpStackLimit: Int64;
begin
  Result := FHeap.RegExpStackLimit;
end;

procedure TJSEngine.SetRegExpStackLimit(AValue: Int64);
begin
  FHeap.RegExpStackLimit := AValue;
end;

function TJSEngine.GetRegExpStepLimit: Int64;
begin
  Result := FHeap.RegExpStepLimit;
end;

procedure TJSEngine.SetRegExpStepLimit(AValue: Int64);
begin
  FHeap.RegExpStepLimit := AValue;
end;

function TJSEngine.GetMemoryUsed: Int64;
begin
  Result := FHeap.MemoryUsed;
end;

function TJSEngine.GetPeakMemory: Int64;
begin
  Result := FHeap.PeakMemory;
end;

function TJSEngine.GetStepLimit: Int64;
begin
  Result := FVM.StepLimit;
end;

procedure TJSEngine.SetStepLimit(AValue: Int64);
begin
  FVM.StepLimit := AValue;
end;

function TJSEngine.GetEvalBudget: Int64;
begin
  Result := FVM.StepLimit;
end;

procedure TJSEngine.SetEvalBudget(AValue: Int64);
begin
  FVM.StepLimit := AValue;
end;

function TJSEngine.GetTimeLimitMs: Int64;
begin
  Result := FVM.TimeLimitMs;
end;

procedure TJSEngine.SetTimeLimitMs(AValue: Int64);
begin
  FVM.TimeLimitMs := AValue;
end;

function TJSEngine.GetExecutionCancelled: Boolean;
begin
  Result := FVM.ExecutionCancelled;
end;

procedure TJSEngine.RequestCancel;
begin
  FVM.RequestCancel;
end;

procedure TJSEngine.ResetCancel;
begin
  FVM.ResetCancel;
end;

function TJSEngine.GetGCLastCollectedCount: Int64;
begin
  Result := FHeap.LastCollectedCount;
end;

function TJSEngine.Protect(const AValue: TJSValue): Int64;
begin
  Result := FHeap.Protect(AValue);
end;

procedure TJSEngine.Unprotect(AToken: Int64);
begin
  FHeap.Unprotect(AToken);
end;

// Ручная сборка разрешена только вне нативного вызова/активного исключения
// и вне паузы отладчика. Если сборка сейчас невозможна (нативный callback),
// запрос откладывается до следующей безопасной точки VM (нужно для
// `$262.gc`), а немедленная сборка возвращает 0.
// EN: Manual collection is allowed only outside a native call/active exception
// and outside debugger pause. If collection is currently impossible (native
// callback), the request is deferred to the next VM safe point (needed by
// `$262.gc`), and the immediate call returns 0.
function TJSEngine.CollectGarbage: Int64;
begin
  if FDebugger.Paused then
    raise EInvalidOp.Create('CollectGarbage: engine is paused in debugger');
  if not FVM.CanCollect then
  begin
    FHeap.RequestGC;
    Exit(0);
  end;
  ReleasePendingProtos;
  Result := FHeap.CollectGarbage;
  // Cleanup callbacks не выполняются внутри CollectGarbage; ручная сборка —
  // idle-граница, поэтому очередь можно опустошить сразу после sweep.
  // EN: Cleanup callbacks never run inside CollectGarbage; manual collection
  // is an idle boundary, so the queue can be drained right after sweep.
  DrainFinalizationJobs;
end;

function TJSEngine.SetBreakpoint(const ASourceName: UnicodeString;
  ALine: Integer; const ACondition: UnicodeString): Integer;
begin
  Result := FDebugger.SetBreakpoint(ASourceName, ALine, ACondition);
end;

function TJSEngine.SetBreakpointEx(const ASourceName: UnicodeString;
  ALine: Integer; const ACondition: UnicodeString; AIgnoreCount: Integer;
  ATemporary: Boolean): Integer;
begin
  Result := FDebugger.SetBreakpointEx(ASourceName, ALine, ACondition,
    AIgnoreCount, ATemporary);
end;

function TJSEngine.SetFunctionBreakpoint(const AFunctionName: UnicodeString;
  const ACondition: UnicodeString): Integer;
begin
  Result := FDebugger.SetFunctionBreakpoint(AFunctionName, ACondition);
end;

procedure TJSEngine.SetBreakpointEnabled(AId: Integer; AEnabled: Boolean);
begin
  FDebugger.SetBreakpointEnabled(AId, AEnabled);
end;

procedure TJSEngine.ClearBreakpoint(AId: Integer);
begin
  FDebugger.ClearBreakpoint(AId);
end;

procedure TJSEngine.ClearAllBreakpoints;
begin
  FDebugger.ClearAllBreakpoints;
end;

function TJSEngine.DebugBreakpointCount: Integer;
begin
  Result := FDebugger.BreakpointCount;
end;

function TJSEngine.DebugBreakpointHitCount(AId: Integer): Int64;
begin
  Result := FDebugger.BreakpointHitCount(AId);
end;

procedure TJSEngine.DebugPause;
begin
  FVM.DebugPause;
end;

procedure TJSEngine.DebugContinue;
begin
  FVM.DebugContinue;
end;

procedure TJSEngine.DebugStepInto;
begin
  FVM.DebugStepInto;
end;

procedure TJSEngine.DebugStepOver;
begin
  FVM.DebugStepOver;
end;

procedure TJSEngine.DebugStepOut;
begin
  FVM.DebugStepOut;
end;

procedure TJSEngine.DebugRunToLine(ALine: Integer);
begin
  FVM.DebugRunToLine(ALine);
end;

function TJSEngine.DebugSourceText(
  const ASourceName: UnicodeString): UnicodeString;
begin
  Result := FVM.DebugSourceText(ASourceName);
end;

function TJSEngine.DebugFrameCount: Integer;
begin
  Result := FVM.DebugFrameCount;
end;

function TJSEngine.DebugFrameName(AIndex: Integer): UnicodeString;
begin
  Result := FVM.DebugFrameName(AIndex);
end;

function TJSEngine.DebugFrameSource(AIndex: Integer): UnicodeString;
begin
  Result := FVM.DebugFrameSource(AIndex);
end;

function TJSEngine.DebugFrameLine(AIndex: Integer): Integer;
begin
  Result := FVM.DebugFrameLine(AIndex);
end;

function TJSEngine.DebugFrameColumn(AIndex: Integer): Integer;
begin
  Result := FVM.DebugFrameColumn(AIndex);
end;

function TJSEngine.DebugMappedFrameSource(AIndex: Integer): UnicodeString;
var
  Src, OrigSource: UnicodeString;
  Line, Col, OrigLine, OrigColumn: Integer;
begin
  Src := FVM.DebugFrameSource(AIndex);
  Line := FVM.DebugFrameLine(AIndex);
  Col := FVM.DebugFrameColumn(AIndex);
  if FSourceMaps.Map(Src, Line, Col, OrigSource, OrigLine, OrigColumn) then
    Result := OrigSource
  else
    Result := Src;
end;

function TJSEngine.DebugMappedFrameLine(AIndex: Integer): Integer;
var
  Src, OrigSource: UnicodeString;
  Line, Col, OrigLine, OrigColumn: Integer;
begin
  Src := FVM.DebugFrameSource(AIndex);
  Line := FVM.DebugFrameLine(AIndex);
  Col := FVM.DebugFrameColumn(AIndex);
  if FSourceMaps.Map(Src, Line, Col, OrigSource, OrigLine, OrigColumn) then
    Result := OrigLine
  else
    Result := Line;
end;

function TJSEngine.DebugMappedFrameColumn(AIndex: Integer): Integer;
var
  Src, OrigSource: UnicodeString;
  Line, Col, OrigLine, OrigColumn: Integer;
begin
  Src := FVM.DebugFrameSource(AIndex);
  Line := FVM.DebugFrameLine(AIndex);
  Col := FVM.DebugFrameColumn(AIndex);
  if FSourceMaps.Map(Src, Line, Col, OrigSource, OrigLine, OrigColumn) then
    Result := OrigColumn
  else
    Result := Col;
end;

function TJSEngine.DebugFrameThis(AIndex: Integer): TJSValue;
begin
  Result := FVM.DebugFrameThis(AIndex);
end;

function TJSEngine.DebugLocalCount(AIndex: Integer): Integer;
begin
  Result := FVM.DebugLocalCount(AIndex);
end;

function TJSEngine.DebugLocalName(AIndex, AItem: Integer): UnicodeString;
begin
  Result := FVM.DebugLocalName(AIndex, AItem);
end;

function TJSEngine.DebugLocalValue(AIndex, AItem: Integer): TJSValue;
begin
  Result := FVM.DebugLocalValue(AIndex, AItem);
end;

function TJSEngine.DebugLocalState(AIndex, AItem: Integer): TJSDebugVariableState;
begin
  Result := FVM.DebugLocalState(AIndex, AItem);
end;

function TJSEngine.DebugVariableState(const AName: UnicodeString;
  AFrame: Integer): TJSDebugVariableState;
begin
  Result := FVM.DebugVariableState(AName, AFrame);
end;

function TJSEngine.DebugGetVariable(const AName: UnicodeString;
  AFrame: Integer): TJSValue;
begin
  Result := FVM.DebugGetVariable(AName, AFrame);
end;

procedure TJSEngine.DebugSetVariable(const AName: UnicodeString;
  const AValue: TJSValue; AFrame: Integer);
begin
  FVM.DebugSetVariable(AName, AValue, AFrame);
end;

function TJSEngine.DebugEvaluate(const ASource: UnicodeString;
  AFrame: Integer): TJSValue;
begin
  FVM.BeginExecutionBudget;
  try
    Result := FVM.DebugEvaluate(ASource, AFrame);
  finally
    FVM.EndExecutionBudget;
  end;
end;

// Включает/перенастраивает opt-in файловое расширение. При повторном вызове
// старый fs отцепляется; при ошибке Attach новый экземпляр освобождается.
// EN: Enables/reconfigures the opt-in file extension. On repeated call old fs is detached; on
// EN: Attach error the new instance is freed.
procedure TJSEngine.EnableFileSystem(const ARootDir: UnicodeString;
  AOptions: TJSFileSystemOptions);
var
  NewExt: Boolean;
begin
  if FDebugger.Paused then
    raise EInvalidOp.Create('EnableFileSystem: engine is paused in debugger');
  NewExt := FFileSystem = nil;
  try
    if NewExt then
      FFileSystem := TJSFileSystem.Create(FHeap, ARootDir, AOptions)
    else
    begin
      if FFileSystem.Enabled then
        FFileSystem.Detach(FGlobal);
      FFileSystem.Reconfigure(ARootDir, AOptions);
    end;
    FFileSystem.PostCallback := @FileSystemPostCallback;
    FFileSystem.Attach(FGlobal);
  except
    if NewExt and (FFileSystem <> nil) then
    begin
      FFileSystem.Free;
      FFileSystem := nil;
    end;
    raise;
  end;
end;

procedure TJSEngine.DisableFileSystem;
begin
  if FFileSystem <> nil then
    FFileSystem.Detach(FGlobal);
end;

// delay по правилам host-timers: NaN/negative → 0, верхняя граница Integer.
// EN: Delay by host-timer rules: NaN/negative -> 0, upper bound is Integer.
function TJSEngine.TimerDelay(AArgs: TJSValueList; AIndex: Integer): Integer;
var
  D: Double;
begin
  if (AArgs = nil) or (AIndex >= AArgs.Count) then
    Exit(0);
  D := AArgs.ValueAt(AIndex).ToNumber;
  if IsNaN(D) or (D < 0) then
    Exit(0);
  if D > High(Integer) then
    Exit(High(Integer));
  Result := Trunc(D);
end;

// Token — положительное целое из JS Number; 0 означает "нечего отменять".
// EN: Token is a positive integer from JS Number; 0 means "nothing to cancel".
function TJSEngine.TimerToken(AArgs: TJSValueList): Int64;
var
  D: Double;
begin
  Result := 0;
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit;
  D := AArgs.ValueAt(0).ToNumber;
  if IsNaN(D) or (D < 1) or (D > 9.0e18) then
    Exit;
  Result := Int64(Trunc(D));
end;

function TJSEngine.JSSetTimeoutCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Args: TJSValueList;
  I: Integer;
begin
  if (AArgs = nil) or (AArgs.Count = 0) or
    (not (AArgs.ValueAt(0) is TJSFunction)) then
    raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    for I := 2 to AArgs.Count - 1 do
      Args.AddValue(AArgs.ValueAt(I));
    Result := FHeap.NewNumber(SetTimeout(AArgs.ValueAt(0),
      TimerDelay(AArgs, 1), Args));
  finally
    Args.Free;
  end;
end;

function TJSEngine.JSSetIntervalCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Args: TJSValueList;
  I: Integer;
begin
  if (AArgs = nil) or (AArgs.Count = 0) or
    (not (AArgs.ValueAt(0) is TJSFunction)) then
    raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    for I := 2 to AArgs.Count - 1 do
      Args.AddValue(AArgs.ValueAt(I));
    Result := FHeap.NewNumber(SetInterval(AArgs.ValueAt(0),
      TimerDelay(AArgs, 1), Args));
  finally
    Args.Free;
  end;
end;

function TJSEngine.JSClearTimerCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Token: Int64;
begin
  Token := TimerToken(AArgs);
  if Token > 0 then
    ClearDeferred(Token);
  Result := FHeap.Undefined;
end;

// Устанавливает глобальные JS-timers; сами callback-и исполняет только
// ProcessDeferred, поэтому CLI/REPL и host event loop остаются однопоточными.
// EN: Installs global JS timers; callbacks are executed only by ProcessDeferred, so CLI/REPL and
// EN: host event loop remain single-threaded.
procedure TJSEngine.SetupTimerFunctions;
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction('setTimeout', 2, @JSSetTimeoutCallback, nil);
  FGlobal.DefineDataProperty('setTimeout', Fn, True, False, True);
  Fn := FHeap.NewNativeFunction('setInterval', 2, @JSSetIntervalCallback, nil);
  FGlobal.DefineDataProperty('setInterval', Fn, True, False, True);
  Fn := FHeap.NewNativeFunction('clearTimeout', 1, @JSClearTimerCallback, nil);
  FGlobal.DefineDataProperty('clearTimeout', Fn, True, False, True);
  Fn := FHeap.NewNativeFunction('clearInterval', 1, @JSClearTimerCallback, nil);
  FGlobal.DefineDataProperty('clearInterval', Fn, True, False, True);
end;

type
  // Мост от публичных event-ов движка к abstract TJSModuleHost.
  // EN: Bridge from public engine events to abstract TJSModuleHost.
  TEngineModuleHost = class(TJSModuleHost)
  private
    FEngine: TJSEngine;
  public
    constructor Create(AEngine: TJSEngine);
    function Resolve(const ASpecifier, AReferrer: UnicodeString): UnicodeString;
      override;
    function Load(const ASpecifier: UnicodeString;
      out AFound: Boolean): UnicodeString; override;
    procedure PopulateImportMeta(const ASpecifier: UnicodeString;
      const AMeta: TJSValue); override;
    function ParseJSON(const ASource: UnicodeString): TJSValue; override;
  end;

constructor TEngineModuleHost.Create(AEngine: TJSEngine);
begin
  inherited Create;
  FEngine := AEngine;
end;

function TEngineModuleHost.Resolve(const ASpecifier,
  AReferrer: UnicodeString): UnicodeString;
begin
  Result := ASpecifier;
  if Assigned(FEngine.FOnModuleResolve) then
    FEngine.FOnModuleResolve(FEngine, ASpecifier, AReferrer, Result);
end;

function TEngineModuleHost.Load(const ASpecifier: UnicodeString;
  out AFound: Boolean): UnicodeString;
begin
  Result := '';
  AFound := False;
  if Assigned(FEngine.FOnModuleLoad) then
    FEngine.FOnModuleLoad(FEngine, ASpecifier, Result, AFound);
end;

procedure TEngineModuleHost.PopulateImportMeta(
  const ASpecifier: UnicodeString; const AMeta: TJSValue);
begin
  if Assigned(FEngine.FOnModuleImportMeta) then
    FEngine.FOnModuleImportMeta(FEngine, ASpecifier, AMeta);
end;

function TEngineModuleHost.ParseJSON(const ASource: UnicodeString): TJSValue;
var
  S: TJSRealmServices;
begin
  S := FEngine.CurrentServices;
  if (S <> nil) and (S.Json <> nil) then
    Result := S.Json.ParseJSON(ASource)
  else
    Result := FEngine.FJson.ParseJSON(ASource);
end;

procedure TJSRealmServices.FreeAll;
begin
  if Modules <> nil then Modules.Free;
  if RegExp <> nil then RegExp.Free;
  if Intl <> nil then Intl.Free;
  if Date <> nil then Date.Free;
  if Json <> nil then Json.Free;
  if Promise <> nil then Promise.Free;
  if Proxy <> nil then Proxy.Free;
  if Atomics <> nil then Atomics.Free;
  if TypedArrays <> nil then TypedArrays.Free;
  if Collections <> nil then Collections.Free;
  if Stdlib <> nil then Stdlib.Free;
  if Builtins <> nil then Builtins.Free;
end;

function TJSEngine.ServicesForRealm(ARealm: TJSRealm): TJSRealmServices;
begin
  if (ARealm <> nil) and (ARealm.Services <> nil) then
    Result := TJSRealmServices(ARealm.Services)
  else
    Result := FPrimaryServices;
end;

function TJSEngine.CurrentServices: TJSRealmServices;
begin
  Result := ServicesForRealm(FHeap.CurrentRealm);
end;

function TJSEngine.PumpAllAtomics: Boolean;
var
  I: Integer;
  S: TJSRealmServices;
begin
  Result := False;
  if FServices = nil then
    Exit;
  for I := 0 to FServices.Count - 1 do
  begin
    S := TJSRealmServices(FServices[I]);
    if (S.Atomics <> nil) and S.Atomics.PumpAsync then
      Result := True;
  end;
end;

procedure TJSEngine.CheckAllUnhandledRejections;
var
  I: Integer;
  S: TJSRealmServices;
begin
  if FServices = nil then
    Exit;
  for I := 0 to FServices.Count - 1 do
  begin
    S := TJSRealmServices(FServices[I]);
    if S.Promise <> nil then
      S.Promise.CheckUnhandledRejections;
  end;
end;

function TJSEngine.VMOnDynamicImport(const ASpecifier: TJSValue;
  const AReferrer: UnicodeString; const AOptions: TJSValue): TJSValue;
var
  S: TJSRealmServices;
begin
  S := CurrentServices;
  if (S = nil) or (S.Modules = nil) then
    raise EJSThrow.Create('TypeError: module loader is unavailable', nil, 0, 0);
  Result := S.Modules.HandleDynamicImport(ASpecifier, AReferrer, AOptions);
end;

function TJSEngine.VMOnImportMeta(const AModuleSpecifier: UnicodeString): TJSValue;
var
  S: TJSRealmServices;
begin
  S := CurrentServices;
  if (S = nil) or (S.Modules = nil) then
    raise EJSThrow.Create('TypeError: module metadata is unavailable', nil, 0, 0);
  Result := S.Modules.HandleImportMeta(AModuleSpecifier);
end;

function TJSEngine.CreateRealmServices(ARealm: TJSRealm): TJSRealmServices;
var
  OldRealm: TJSRealm;
begin
  Result := TJSRealmServices.Create;
  Result.Realm := ARealm;
  ARealm.Services := Result;
  FServices.Add(Result);
  OldRealm := FHeap.CurrentRealm;
  FHeap.CurrentRealm := ARealm;
  try
    Result.Builtins := TJSBuiltins.Create(FHeap, ARealm.GlobalEnv, ARealm.Global);
    Result.Builtins.Setup;
    Result.Stdlib := TJSStdlib.Create(FHeap, ARealm.GlobalEnv, ARealm.Global, FVM);
    Result.Stdlib.Setup;
    Result.Collections := TJSCollections.Create(FHeap, ARealm.Global, FVM);
    Result.Collections.Setup;
    Result.TypedArrays := TJSTypedArrays.Create(FHeap, ARealm.Global, FVM);
    Result.TypedArrays.Setup;
    Result.Atomics := TJSAtomicsSupport.Create(FHeap, ARealm.Global, FVM);
    if (FPrimaryServices <> nil) and (FPrimaryServices.Atomics <> nil) then
      Result.Atomics.AllowWait := FPrimaryServices.Atomics.AllowWait;
    Result.Proxy := TJSProxySupport.Create(FHeap, ARealm.Global, FVM);
    Result.Proxy.Setup;
    Result.Promise := TJSPromiseSupport.Create(FHeap, ARealm.Global, FVM);
    Result.Promise.Setup;
    Result.Promise.OnUnhandledRejection := @PromiseUnhandled;
    ARealm.AsyncHost := Result.Promise;
    Result.Json := TJSJson.Create(FHeap, FVM, ARealm.Global);
    Result.Json.Setup;
    Result.Date := TJSDateSupport.Create(FHeap, ARealm.Global);
    Result.Date.Setup;
    Result.Intl := TJSIntlSupport.Create(FHeap, ARealm.Global, FVM);
    Result.RegExp := TRegExpSupport.Create(FHeap, ARealm.Global);
    Result.RegExp.Host := FVM;
    Result.RegExp.Setup;
    Result.Modules := TJSModuleManager.Create(FHeap, FVM, ARealm.GlobalEnv,
      FModuleHost);
    if FPrimaryServices <> nil then
      Result.Intl.CopyLocalesFrom(FPrimaryServices.Intl);
  finally
    FHeap.CurrentRealm := OldRealm;
  end;
end;

constructor TJSEngine.Create;
begin
  inherited Create;
  FProtos := TList.Create;
  FDeferred := TJSDeferredList.Create;
  FDeferredLock := TCriticalSection.Create;
  FCurrentDeferred := nil;
  FNextDeferredToken := 0;
  FDeferredErrors := 0;
  FMicrotaskDepth := 0;
  FFinalizationDepth := 0;
  FEventHandlers := TJSEventHandlerList.Create;
  FNextEventToken := 0;
  FEventCallbacks := nil;
  FEventArgs := nil;
  FDebugger := TJSDebugger.Create;
  FDebugger.OnPause := @DebugPauseNotify;
  FOnDebugPause := nil;
  FFileSystem := nil;
  FOnResolveUnknownIdentifier := nil;
  FOnResolveUnknownProperty := nil;
  FHeap := TJSHeap.Create;
  FHeap.OnResolveUnknownIdentifier := @ResolveUnknownIdentifierHook;
  FHeap.OnResolveUnknownProperty := @ResolveUnknownPropertyHook;
  FServices := TList.Create;
  FPrimaryRealm := FHeap.CreateRealm;
  FGlobal := FPrimaryRealm.Global;
  FGlobalEnv := FPrimaryRealm.GlobalEnv;
  FVM := TJSVM.Create(FHeap, FGlobalEnv, FDebugger);
  FOnModuleResolve := nil;
  FOnModuleLoad := nil;
  FOnModuleImportMeta := nil;
  FOnUnhandledRejection := nil;
  FUnhandledRejectionCount := 0;
  FOnProfileSample := nil;
  FModuleHost := TEngineModuleHost.Create(Self);
  FPrimaryServices := CreateRealmServices(FPrimaryRealm);
  FBuiltins := FPrimaryServices.Builtins;
  FStdlib := FPrimaryServices.Stdlib;
  FCollections := FPrimaryServices.Collections;
  FTypedArrays := FPrimaryServices.TypedArrays;
  FAtomics := FPrimaryServices.Atomics;
  FProxy := FPrimaryServices.Proxy;
  FPromise := FPrimaryServices.Promise;
  FJson := FPrimaryServices.Json;
  FDate := FPrimaryServices.Date;
  FIntl := FPrimaryServices.Intl;
  FRegExp := FPrimaryServices.RegExp;
  FModules := FPrimaryServices.Modules;
  FVM.AsyncHost := FPromise;
  FVM.OnDynamicImport := @VMOnDynamicImport;
  FVM.OnImportMeta := @VMOnImportMeta;
  FConsole := TJSConsoleSupport.Create(FHeap, FGlobal, FVM);
  FConsole.Setup;
  FSourceMaps := TJSSourceMapRegistry.Create;
  SetupTimerFunctions;
  FHeap.OnMarkRoots := @MarkExtraRoots;
  FLastError := '';
end;

destructor TJSEngine.Destroy;
var
  I: Integer;
begin
  FHeap.OnMarkRoots := nil;
  FHeap.OnResolveUnknownIdentifier := nil;
  FHeap.OnResolveUnknownProperty := nil;
  while FDeferred.Count > 0 do
  begin
    FDeferred.EntryAt(FDeferred.Count - 1).Free;
    FDeferred.Delete(FDeferred.Count - 1);
  end;
  FDeferred.Free;
  FDeferredLock.Free;
  for I := 0 to FEventHandlers.Count - 1 do
    TJSEventHandler(FEventHandlers[I]).Free;
  FEventHandlers.Free;
  FConsole.Free;
  FSourceMaps.Free;
  if FServices <> nil then
  begin
    for I := FServices.Count - 1 downto 0 do
      TJSRealmServices(FServices[I]).FreeAll;
    for I := 0 to FServices.Count - 1 do
      TJSRealmServices(FServices[I]).Free;
    FServices.Free;
  end;
  FModuleHost.Free;
  FVM.Free;
  FDebugger.Free;
  if FFileSystem <> nil then
    FFileSystem.Free;
  for I := 0 to FProtos.Count - 1 do
    TJSFunctionProto(FProtos[I]).Release;
  FProtos.Free;
  FHeap.Free;
  inherited Destroy;
end;

// Трамплин к публичному событию OnResolveUnknownIdentifier. AValue
// обнуляется до вызова, чтобы отсутствие записи/исключение callback-а не
// оставляло мусорное значение. Контракт callback-а — USER_API_MANUAL §13.
// EN: Trampoline to the public OnResolveUnknownIdentifier event. AValue is
// cleared before the call so an unwritten value/exception leaves no garbage.
// Callback contract — USER_API_MANUAL §13.
function TJSEngine.ResolveUnknownIdentifierHook(const AName: UnicodeString;
  out AValue: TJSValue): Boolean;
begin
  AValue := nil;
  Result := False;
  if Assigned(FOnResolveUnknownIdentifier) then
    Result := FOnResolveUnknownIdentifier(Self, AName, AValue);
end;

// Трамплин к публичному событию OnResolveUnknownProperty. AValue обнуляется
// до вызова; контракт callback-а совпадает с OnResolveUnknownIdentifier.
// EN: Trampoline to the public OnResolveUnknownProperty event. AValue is
// cleared before the call; the callback contract matches
// OnResolveUnknownIdentifier.
function TJSEngine.ResolveUnknownPropertyHook(AOwner: TJSObject;
  AOwnerHost: TObject; const AName: UnicodeString;
  out AValue: TJSValue): Boolean;
begin
  AValue := nil;
  Result := False;
  if Assigned(FOnResolveUnknownProperty) then
    Result := FOnResolveUnknownProperty(Self, AOwner, AOwnerHost, AName,
      AValue);
end;

procedure TJSEngine.SetLastError(const AMessage: UnicodeString);
begin
  FLastError := AMessage;
  FLastErrorSource := '';
  FLastErrorLine := 0;
  FLastErrorColumn := 0;
  FLastErrorMappedSource := '';
  FLastErrorMappedLine := 0;
  FLastErrorMappedColumn := 0;
end;

// Сохраняет ошибку с генеральной позицией и сразу вычисляет mapped-позицию
// (если для исходника зарегистрирована source map).
// EN: Stores an error with generated location and computes the mapped
// location when a source map is registered for the source.
procedure TJSEngine.SetLastErrorAt(const AMessage: UnicodeString;
  const ASourceName: UnicodeString; ALine, AColumn: Integer);
var
  OrigSource: UnicodeString;
  OrigLine, OrigColumn: Integer;
begin
  SetLastError(AMessage);
  FLastErrorSource := ASourceName;
  FLastErrorLine := ALine;
  FLastErrorColumn := AColumn;
  FLastErrorMappedSource := ASourceName;
  FLastErrorMappedLine := ALine;
  FLastErrorMappedColumn := AColumn;
  if (ALine > 0) and FSourceMaps.Map(ASourceName, ALine, AColumn,
    OrigSource, OrigLine, OrigColumn) then
  begin
    FLastErrorMappedSource := OrigSource;
    FLastErrorMappedLine := OrigLine;
    FLastErrorMappedColumn := OrigColumn;
  end;
end;

// Синхронный callback VM: ошибка условия breakpoint-а попадает в LastError,
// затем управление передаётся хосту. Пока callback активен, DebugPaused=True.
// EN: Synchronous VM callback: breakpoint condition error goes to LastError, then control is
// EN: passed to host. While callback is active, DebugPaused=True.
// Хост-диагностика unhandled rejection: значение валидно только во время
// callback-а; для хранения используйте Protect.
// EN: Host unhandled-rejection diagnostic: the value is valid only during the
// callback; use Protect to retain it.
procedure TJSEngine.PromiseUnhandled(const AReason: TJSValue);
begin
  Inc(FUnhandledRejectionCount);
  if Assigned(FOnUnhandledRejection) then
    FOnUnhandledRejection(Self, AReason);
end;

procedure TJSEngine.DebugPauseNotify(AReason: TJSDebugPauseReason);
begin
  if FDebugger.LastConditionError <> '' then
    SetLastError(FDebugger.LastConditionError);
  if Assigned(FOnDebugPause) then
    FOnDebugPause(Self, AReason);
end;

function TJSEngine.GetAtomicsWaitAllowed: Boolean;
begin
  Result := FAtomics.AllowWait;
end;

procedure TJSEngine.SetAtomicsWaitAllowed(AValue: Boolean);
var
  I: Integer;
begin
  FAtomics.AllowWait := AValue;
  if FServices <> nil then
    for I := 0 to FServices.Count - 1 do
      if TJSRealmServices(FServices[I]).Atomics <> nil then
        TJSRealmServices(FServices[I]).Atomics.AllowWait := AValue;
end;

function TJSEngine.GetDebugEnabled: Boolean;
begin
  Result := FDebugger.Enabled;
end;

procedure TJSEngine.SetDebugEnabled(AValue: Boolean);
begin
  FDebugger.Enabled := AValue;
  if not AValue then
    FDebugger.ContinueRun;
end;

function TJSEngine.GetDebugPaused: Boolean;
begin
  Result := FDebugger.Paused;
end;

function TJSEngine.GetDebugCurrentSource: UnicodeString;
begin
  Result := FDebugger.CurrentSource;
end;

function TJSEngine.GetDebugCurrentLine: Integer;
begin
  Result := FDebugger.CurrentLine;
end;

function TJSEngine.GetDebugCurrentColumn: Integer;
begin
  Result := FDebugger.CurrentColumn;
end;

function TJSEngine.GetDebugMappedCurrentSource: UnicodeString;
var
  OrigSource: UnicodeString;
  OrigLine, OrigColumn: Integer;
begin
  if FSourceMaps.Map(FDebugger.CurrentSource, FDebugger.CurrentLine,
    FDebugger.CurrentColumn, OrigSource, OrigLine, OrigColumn) then
    Result := OrigSource
  else
    Result := FDebugger.CurrentSource;
end;

function TJSEngine.GetDebugMappedCurrentLine: Integer;
var
  OrigSource: UnicodeString;
  OrigLine, OrigColumn: Integer;
begin
  if FSourceMaps.Map(FDebugger.CurrentSource, FDebugger.CurrentLine,
    FDebugger.CurrentColumn, OrigSource, OrigLine, OrigColumn) then
    Result := OrigLine
  else
    Result := FDebugger.CurrentLine;
end;

function TJSEngine.GetDebugMappedCurrentColumn: Integer;
var
  OrigSource: UnicodeString;
  OrigLine, OrigColumn: Integer;
begin
  if FSourceMaps.Map(FDebugger.CurrentSource, FDebugger.CurrentLine,
    FDebugger.CurrentColumn, OrigSource, OrigLine, OrigColumn) then
    Result := OrigColumn
  else
    Result := FDebugger.CurrentColumn;
end;

function TJSEngine.GetDebugBreakOnException: Boolean;
begin
  Result := FDebugger.BreakOnException;
end;

procedure TJSEngine.SetDebugBreakOnException(AValue: Boolean);
begin
  FDebugger.BreakOnException := AValue;
end;

function TJSEngine.GetDebugBreakOnUncaughtException: Boolean;
begin
  Result := FDebugger.BreakOnUncaughtException;
end;

procedure TJSEngine.SetDebugBreakOnUncaughtException(AValue: Boolean);
begin
  FDebugger.BreakOnUncaughtException := AValue;
end;

function TJSEngine.GetDebugBreakOnCall: Boolean;
begin
  Result := FDebugger.BreakOnCall;
end;

procedure TJSEngine.SetDebugBreakOnCall(AValue: Boolean);
begin
  FDebugger.BreakOnCall := AValue;
end;

function TJSEngine.GetDebugBreakOnReturn: Boolean;
begin
  Result := FDebugger.BreakOnReturn;
end;

procedure TJSEngine.SetDebugBreakOnReturn(AValue: Boolean);
begin
  FDebugger.BreakOnReturn := AValue;
end;

function TJSEngine.GetDebugPauseReason: TJSDebugPauseReason;
begin
  Result := FDebugger.PauseReason;
end;

function TJSEngine.GetDebugCurrentException: TJSValue;
begin
  Result := FDebugger.CurrentException;
end;

function TJSEngine.GetDebugReturnValue: TJSValue;
begin
  Result := FDebugger.ReturnValue;
end;

function TJSEngine.GetFileSystemEnabled: Boolean;
begin
  Result := (FFileSystem <> nil) and FFileSystem.Enabled;
end;

function TJSEngine.GetFileSystemRoot: UnicodeString;
begin
  if FFileSystem = nil then
    Result := ''
  else
    Result := FFileSystem.Root;
end;

// Adapter jsfs -> M13: async fs callback становится обычной deferred-записью.
// EN: Adapter jsfs -> M13: async fs callback becomes a regular deferred entry.
function TJSEngine.FileSystemPostCallback(const ACallback: TJSValue;
  AArgs: TJSValueList): Boolean;
begin
  try
    PostCall(ACallback, FHeap.Undefined, AArgs);
    Result := True;
  except
    Result := False;
  end;
end;

// Дополнительные корни движка: глобальное окружение, pending-прототипы и
// активные фреймы VM.
// EN: Additional engine roots: global environment, pending prototypes, and active VM frames.
procedure TJSEngine.MarkExtraRoots(AHeap: TJSHeap);
var
  I: Integer;
  S: TJSRealmServices;
begin
  AHeap.MarkEnv(FGlobalEnv);
  for I := 0 to FProtos.Count - 1 do
    TJSFunctionProto(FProtos[I]).Trace(AHeap);
  if FServices <> nil then
    for I := 0 to FServices.Count - 1 do
    begin
      S := TJSRealmServices(FServices[I]);
      if S.Stdlib <> nil then S.Stdlib.MarkRoots(AHeap);
      if S.Collections <> nil then S.Collections.MarkRoots(AHeap);
      if S.Intl <> nil then S.Intl.MarkRoots(AHeap);
      if S.TypedArrays <> nil then S.TypedArrays.MarkRoots(AHeap);
      if S.Modules <> nil then S.Modules.MarkRoots(AHeap);
      if S.Promise <> nil then S.Promise.MarkRoots(AHeap);
      if S.Atomics <> nil then S.Atomics.MarkRoots(AHeap);
    end;
  if FVM <> nil then
    FVM.MarkRoots;
  if FFileSystem <> nil then
    FFileSystem.Trace(AHeap);
  MarkDeferredRoots(AHeap);
  for I := 0 to FEventHandlers.Count - 1 do
    AHeap.MarkValue(TJSEventHandler(FEventHandlers[I]).Callback);
  if FEventCallbacks <> nil then
    for I := 0 to FEventCallbacks.Count - 1 do
      AHeap.MarkValue(FEventCallbacks.ValueAt(I));
  if FEventArgs <> nil then
    for I := 0 to FEventArgs.Count - 1 do
      AHeap.MarkValue(FEventArgs.ValueAt(I));
end;

// Полный цикл: освободить pending-прототипы на idle-границе, разобрать,
// скомпилировать, выполнить в глобальном окружении и сохранить прототип до
// следующего Evaluate/GC.
// EN: Full cycle: release pending prototypes at idle boundary, parse, compile, execute in global
// EN: environment, and keep prototype until next Evaluate/GC.
procedure TJSEngine.MarkDeferredRoots(AHeap: TJSHeap);
var
  I, J: Integer;
  E: TJSDeferredEntry;
begin
  FDeferredLock.Enter;
  try
    for I := 0 to FDeferred.Count - 1 do
    begin
      E := FDeferred.EntryAt(I);
    AHeap.MarkValue(E.Callback);
    AHeap.MarkValue(E.ThisValue);
      for J := 0 to E.Args.Count - 1 do
        AHeap.MarkValue(E.Args.ValueAt(J));
    end;
    if FCurrentDeferred <> nil then
    begin
      AHeap.MarkValue(FCurrentDeferred.Callback);
      AHeap.MarkValue(FCurrentDeferred.ThisValue);
      for J := 0 to FCurrentDeferred.Args.Count - 1 do
        AHeap.MarkValue(FCurrentDeferred.Args.ValueAt(J));
    end;
  finally
    FDeferredLock.Leave;
  end;
end;

// Микрозадачи выполняются на idle-границе после Evaluate/ExecuteFile и после
// каждого callback-а ProcessDeferred. Ошибка одной задачи не ломает очередь:
// она пишется в LastError, остальные задачи продолжают выполняться.
// EN: Microtasks run at idle boundaries after Evaluate/ExecuteFile and after
// EN: each ProcessDeferred callback. An error in one task does not break the
// EN: queue: it is stored in LastError and remaining tasks still run.
procedure TJSEngine.DrainMicrotasks;
var
  Job: TJSJob;
begin
  if FMicrotaskDepth > 0 then
    Exit;
  if FDebugger.Paused or (not FVM.CanCollect) then
    Exit;
  Inc(FMicrotaskDepth);
  try
    // Cleanup callbacks могут планировать Promise-микрозадачи, а микрозадачи
    // могут вызвать GC и породить новые cleanup-задачи. Дренируем до
    // устойчивого состояния на этой idle-границе.
    // EN: Cleanup callbacks may enqueue Promise jobs, and jobs may trigger GC
    // and produce more cleanup work. Drain until stable at this idle boundary.
    repeat
      while FHeap.HasMicrotasks do
      begin
        Job := FHeap.TakeMicrotask;
        if Job = nil then
          Break;
        try
          try
            if Job.Callback is TJSFunction then
              FVM.CallScript(TJSFunction(Job.Callback), Job.ThisValue, Job.Args);
          except
            on E: EJSBudgetExceeded do
              raise;
            on E: EJSThrow do
            begin
              if E.Value <> nil then
                SetLastError(E.Value.ToString)
              else
                SetLastError(UnicodeString(E.Message));
              FVM.ExceptionActive := False;
            end;
            on E: Exception do
            begin
              SetLastError(UnicodeString(E.Message));
              FVM.ExceptionActive := False;
            end;
          end;
        finally
          Job.Free;
        end;
      end;
      CheckAllUnhandledRejections;
    until (not PumpAllAtomics) and (not DrainFinalizationJobs);
  finally
    // Все KeptObjects из WeakRef.deref действуют только до конца job.
    // EN: All WeakRef.deref KeptObjects live only until the end of the job.
    FHeap.ClearKeptValues;
    Dec(FMicrotaskDepth);
  end;
end;

// Cleanup callback вызывается как обычная host-задача: this = undefined,
// единственный аргумент — heldValue. Ошибка не ломает очередь; бюджет
// исполнения пробрасывается хосту.
// EN: Cleanup callbacks run as ordinary host jobs: this = undefined and the
// only argument is heldValue. Errors do not break the queue; the execution
// budget is propagated to the host.
function TJSEngine.DrainFinalizationJobs: Boolean;
var
  Job: TJSFinalizationJob;
  Args: TJSValueList;
begin
  Result := False;
  if FFinalizationDepth > 0 then
    Exit;
  if FDebugger.Paused or (not FVM.CanCollect) then
    Exit;
  Inc(FFinalizationDepth);
  try
    while FHeap.HasFinalizationJobs do
    begin
      Job := FHeap.TakeFinalizationJob;
      if Job = nil then
        Break;
      Result := True;
      Args := TJSValueList.Create;
      try
        if Job.HeldValue <> nil then
          Args.AddValue(Job.HeldValue)
        else
          Args.AddValue(FHeap.Undefined);
        try
          FVM.BeginExecutionBudget;
          try
            if Job.Callback is TJSFunction then
              FVM.CallScript(TJSFunction(Job.Callback), FHeap.Undefined, Args);
          finally
            FVM.EndExecutionBudget;
          end;
        except
          on E: EJSBudgetExceeded do
            raise;
          on E: EJSThrow do
          begin
            if E.Value <> nil then
              SetLastError(E.Value.ToString)
            else
              SetLastError(UnicodeString(E.Message));
            FVM.ExceptionActive := False;
          end;
          on E: Exception do
          begin
            SetLastError(UnicodeString(E.Message));
            FVM.ExceptionActive := False;
          end;
        end;
      finally
        Args.Free;
        Job.Free;
      end;
    end;
  finally
    Dec(FFinalizationDepth);
  end;
end;

function TJSEngine.GetDebugValueLifetime: Boolean;
begin
  Result := FHeap.DebugValueLifetime;
end;
procedure TJSEngine.SetDebugValueLifetime(AValue: Boolean);
begin
  FHeap.DebugValueLifetime := AValue;
end;

function TJSEngine.GetEventHandlerCount: Integer;
begin
  Result := FEventHandlers.Count;
end;

// Подписка хоста: callback хранится как GC-корень до Unregister/Clear.
// EN: Host subscription: callback is kept as a GC root until Unregister/Clear.
function TJSEngine.RegisterEventHandler(const AName: UnicodeString;
  const ACallback: TJSValue): Int64;
var
  H: TJSEventHandler;
begin
  if not (ACallback is TJSFunction) then
    raise EArgumentException.Create('RegisterEventHandler: callback is not a function');
  Inc(FNextEventToken);
  H := TJSEventHandler.Create;
  H.Name := AName;
  H.Callback := ACallback;
  H.Token := FNextEventToken;
  FEventHandlers.AddHandler(H);
  Result := H.Token;
end;

function TJSEngine.UnregisterEventHandler(AToken: Int64): Boolean;
var
  I: Integer;
  H: TJSEventHandler;
begin
  for I := 0 to FEventHandlers.Count - 1 do
  begin
    H := TJSEventHandler(FEventHandlers[I]);
    if H.Token = AToken then
    begin
      FEventHandlers.Delete(I);
      H.Free;
      Exit(True);
    end;
  end;
  Result := False;
end;

procedure TJSEngine.ClearEventHandlers;
var
  I: Integer;
begin
  for I := 0 to FEventHandlers.Count - 1 do
    TJSEventHandler(FEventHandlers[I]).Free;
  FEventHandlers.Clear;
end;

// Синхронный вызов всех подписчиков события. Набор подписчиков фиксируется
// на входе; Unregister во время emit влияет на следующие вызовы.
// EN: Synchronous call of all event subscribers. Subscriber set is fixed on entry; Unregister
// EN: during emit affects next calls.
function TJSEngine.EmitEvent(const AName: UnicodeString;
  AArgs: TJSValueList): Integer;
var
  I, J: Integer;
  H: TJSEventHandler;
  Callbacks, Args: TJSValueList;
begin
  if FEventCallbacks <> nil then
    raise EInvalidOp.Create('EmitEvent: reentrant emit is not allowed');
  if not FVM.CanCollect then
    raise EInvalidOp.Create('EmitEvent: engine is busy or paused');
  Callbacks := TJSValueList.Create;
  Args := TJSValueList.Create;
  try
    for I := 0 to FEventHandlers.Count - 1 do
    begin
      H := TJSEventHandler(FEventHandlers[I]);
      if H.Name = AName then
        Callbacks.AddValue(H.Callback);
    end;
    if AArgs <> nil then
      for I := 0 to AArgs.Count - 1 do
        Args.AddValue(AArgs.ValueAt(I));
    FEventCallbacks := Callbacks;
    FEventArgs := Args;
    try
      FVM.BeginExecutionBudget;
      try
        for J := 0 to Callbacks.Count - 1 do
          TJSFunction(Callbacks.ValueAt(J)).Call(FHeap.Undefined, Args);
      finally
        FVM.EndExecutionBudget;
      end;
    finally
      FEventCallbacks := nil;
      FEventArgs := nil;
    end;
    Result := Callbacks.Count;
  finally
    Args.Free;
    Callbacks.Free;
  end;
end;

function TJSEngine.GetDeferredCount: Integer;
begin
  FDeferredLock.Enter;
  try
    Result := FDeferred.Count;
  finally
    FDeferredLock.Leave;
  end;
end;

function TJSEngine.GetDeferredErrorCount: Int64;
begin
  Result := FDeferredErrors;
end;

// Немедленный отложенный вызов; запись становится GC-корнем до выполнения.
// EN: Immediate deferred call; entry becomes a GC root until execution.
function TJSEngine.PostCall(const ACallback: TJSValue; const AThis: TJSValue;
  AArgs: TJSValueList): Int64;
var
  E: TJSDeferredEntry;
begin
  if not (ACallback is TJSFunction) then
    raise EArgumentException.Create('PostCall: callback is not a function');
  FDeferredLock.Enter;
  try
    Inc(FNextDeferredToken);
    E := TJSDeferredEntry.Create(jdkCall, FNextDeferredToken, ACallback, AThis,
      AArgs, jsdefer.JSMonotonicMs, 0);
    FDeferred.AddEntry(E);
    Result := E.Token;
  finally
    FDeferredLock.Leave;
  end;
end;

function TJSEngine.PostMessage(const ACallback, AData: TJSValue): Int64;
var
  Args: TJSValueList;
begin
  Args := TJSValueList.Create;
  try
    Args.AddValue(AData);
    Result := PostCall(ACallback, FHeap.Undefined, Args);
  finally
    Args.Free;
  end;
end;

// Однократный timer; DueMs считается от монотонного времени.
// EN: One-shot timer; DueMs is calculated from monotonic time.
function TJSEngine.SetTimeout(const ACallback: TJSValue; ADelayMs: Integer;
  AArgs: TJSValueList): Int64;
var
  E: TJSDeferredEntry;
begin
  if not (ACallback is TJSFunction) then
    raise EArgumentException.Create('SetTimeout: callback is not a function');
  if ADelayMs < 0 then ADelayMs := 0;
  FDeferredLock.Enter;
  try
    Inc(FNextDeferredToken);
    E := TJSDeferredEntry.Create(jdkTimeout, FNextDeferredToken, ACallback,
      FHeap.Undefined, AArgs, jsdefer.JSMonotonicMs + ADelayMs, 0);
    FDeferred.AddEntry(E);
    Result := E.Token;
  finally
    FDeferredLock.Leave;
  end;
end;

// Повторяющийся timer; после callback запись переставляется на следующий срок,
// если не отменена из самого callback-а.
// EN: Repeating timer; after callback the entry is rescheduled for next due time unless
// EN: cancelled from the callback itself.
function TJSEngine.SetInterval(const ACallback: TJSValue;
  AIntervalMs: Integer; AArgs: TJSValueList): Int64;
var
  E: TJSDeferredEntry;
begin
  if not (ACallback is TJSFunction) then
    raise EArgumentException.Create('SetInterval: callback is not a function');
  if AIntervalMs < 1 then AIntervalMs := 1;
  FDeferredLock.Enter;
  try
    Inc(FNextDeferredToken);
    E := TJSDeferredEntry.Create(jdkInterval, FNextDeferredToken, ACallback,
      FHeap.Undefined, AArgs, jsdefer.JSMonotonicMs + AIntervalMs, AIntervalMs);
    FDeferred.AddEntry(E);
    Result := E.Token;
  finally
    FDeferredLock.Leave;
  end;
end;

// Снимает queued timer или помечает текущий interval cancelled.
// EN: Removes queued timer or marks current interval as cancelled.
function TJSEngine.ClearDeferred(AToken: Int64): Boolean;
var
  I: Integer;
  E: TJSDeferredEntry;
begin
  FDeferredLock.Enter;
  try
    if (FCurrentDeferred <> nil) and (FCurrentDeferred.Token = AToken) then
    begin
      FCurrentDeferred.Cancelled := True;
      Exit(True);
    end;
    for I := 0 to FDeferred.Count - 1 do
    begin
      E := FDeferred.EntryAt(I);
      if E.Token = AToken then
      begin
        FDeferred.Delete(I);
        E.Free;
        Exit(True);
      end;
    end;
    Result := False;
  finally
    FDeferredLock.Leave;
  end;
end;

function TJSEngine.NextDeferredDueMs: Int64;
var
  I: Integer;
  E: TJSDeferredEntry;
  Found: Boolean;
begin
  Result := -1;
  Found := False;
  FDeferredLock.Enter;
  try
    for I := 0 to FDeferred.Count - 1 do
    begin
      E := FDeferred.EntryAt(I);
      if E.Cancelled then Continue;
      if (not Found) or (E.DueMs < Result) then
      begin
        Result := E.DueMs;
        Found := True;
      end;
    end;
  finally
    FDeferredLock.Leave;
  end;
end;

// Выполняет только готовые записи в idle-состоянии. ANowMs позволяет
// подставить виртуальное время в тестах; ошибки callback-ов не ломают цикл,
// если AStopOnError=False.
// EN: Executes only ready entries in idle state. ANowMs allows virtual time in tests; callback
// EN: errors do not break the loop if AStopOnError=False.
function TJSEngine.ProcessDeferred(AMaxCalls: Integer;
  AStopOnError: Boolean; ANowMs: Int64): Integer;
var
  I, FoundIndex, Processed, Limit: Integer;
  E: TJSDeferredEntry;
  NowMs: Int64;
  Stop: Boolean;
begin
  if FDebugger.Paused then
    raise EInvalidOp.Create('ProcessDeferred: engine is paused in debugger');
  if not FVM.CanCollect then
    raise EInvalidOp.Create('ProcessDeferred: engine is busy');
  if ANowMs >= 0 then
    NowMs := ANowMs
  else
    NowMs := jsdefer.JSMonotonicMs;
  Limit := AMaxCalls;
  if Limit <= 0 then
    Limit := 100000;
  Result := 0;
  Processed := 0;
  Stop := False;
  while (Processed < Limit) and (not Stop) do
  begin
    FDeferredLock.Enter;
    try
      FoundIndex := -1;
      for I := 0 to FDeferred.Count - 1 do
      begin
        E := FDeferred.EntryAt(I);
        if (not E.Cancelled) and (E.DueMs <= NowMs) and
          ((FoundIndex < 0) or (E.DueMs < FDeferred.EntryAt(FoundIndex).DueMs)) then
          FoundIndex := I;
      end;
      if FoundIndex < 0 then
        Break;
      E := FDeferred.EntryAt(FoundIndex);
      FDeferred.Delete(FoundIndex);
      FCurrentDeferred := E;
    finally
      FDeferredLock.Leave;
    end;
    try
      try
        FVM.BeginExecutionBudget;
        try
          TJSFunction(E.Callback).Call(E.ThisValue, E.Args);
        finally
          FVM.EndExecutionBudget;
        end;
      except
        on Ex: EJSBudgetExceeded do
          raise;
        on Ex: EJSThrow do
        begin
          if Ex.Value <> nil then
            SetLastError(Ex.Value.ToString)
          else
            SetLastError(UnicodeString(Ex.Message));
          Inc(FDeferredErrors);
          if AStopOnError then
            Stop := True;
        end;
        on Ex: Exception do
        begin
          SetLastError(UnicodeString(Ex.Message));
          Inc(FDeferredErrors);
          if AStopOnError then
            Stop := True;
        end;
      end;
    finally
      FDeferredLock.Enter;
      try
        FCurrentDeferred := nil;
        if (E.Kind = jdkInterval) and (not E.Cancelled) then
        begin
          E.DueMs := NowMs + E.IntervalMs;
          FDeferred.AddEntry(E);
        end
        else
          E.Free;
      finally
        FDeferredLock.Leave;
      end;
    end;
    Inc(Processed);
  end;
  // Promise/queueMicrotask, запланированные таймерами, выполняются после
  // готовых deferred-записей.
  // EN: Promise/queueMicrotask jobs scheduled by timers run after ready
  // EN: deferred entries.
  DrainMicrotasks;
  Result := Processed;
end;

function TJSEngine.CreateRealm: TJSRealm;
var
  OldRealm: TJSRealm;
begin
  OldRealm := FHeap.CurrentRealm;
  Result := FHeap.CreateRealm;
  try
    FHeap.CurrentRealm := Result;
    CreateRealmServices(Result);
  finally
    FHeap.CurrentRealm := OldRealm;
  end;
end;

function TJSEngine.RealmGlobal(ARealm: TJSRealm): TJSObject;
begin
  if ARealm = nil then
    Result := FGlobal
  else
    Result := ARealm.Global;
end;

function TJSEngine.Evaluate(const ASource, ASourceName: UnicodeString): TJSValue;
begin
  Result := EvaluateInRealm(FPrimaryRealm, ASource, ASourceName);
end;

function TJSEngine.EvaluateInRealm(ARealm: TJSRealm;
  const ASource, ASourceName: UnicodeString): TJSValue;
var
  Parser: TJSParser;
  ProgramNode: TJSProgram;
  Compiler: TJSCompiler;
  Proto: TJSFunctionProto;
  TargetRealm: TJSRealm;
  TargetEnv: TJSEnv;
  TargetGlobal: TJSObject;
  OldRealm: TJSRealm;
begin
  TargetRealm := ARealm;
  if TargetRealm = nil then TargetRealm := FPrimaryRealm;
  TargetEnv := TargetRealm.GlobalEnv;
  TargetGlobal := TargetRealm.Global;
  OldRealm := FHeap.CurrentRealm;
  FHeap.CurrentRealm := TargetRealm;
  Parser := nil;
  ProgramNode := nil;
  try
    if FDebugger.Paused then
      raise EInvalidOp.Create('Evaluate: engine is paused in debugger');
    SetLastError('');
    if FVM.CanCollect then
      ReleasePendingProtos;
    FDebugger.RegisterSource(ASourceName, ASource);
    Parser := TJSParser.Create(ASource, ASourceName);
    try
      ProgramNode := Parser.Parse;
      Compiler := TJSCompiler.Create(FHeap, ASourceName, not FDebugger.Enabled);
      try
        Proto := Compiler.CompileProgram(ProgramNode);
      finally
        Compiler.Free;
      end;
      FProtos.Add(Pointer(Proto));
      FVM.BeginExecutionBudget;
      try
        Result := FVM.Execute(Proto, TargetEnv, TargetGlobal);
        DrainMicrotasks;
      finally
        FVM.EndExecutionBudget;
      end;
    except
      on E: EJSSyntaxError do
      begin
        SetLastErrorAt(UnicodeString(E.Message), E.SourceName, E.Line,
          E.Column);
        raise;
      end;
      on E: EJSCompileError do
      begin
        SetLastErrorAt(UnicodeString(E.Message), ASourceName, E.Line,
          E.Column);
        raise;
      end;
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          SetLastErrorAt(E.Value.ToString, ASourceName, E.Line, E.Column)
        else
          SetLastErrorAt(UnicodeString(E.Message), ASourceName, E.Line,
            E.Column);
        FVM.ExceptionActive := False;
        raise;
      end;
      on E: Exception do
      begin
        SetLastErrorAt(UnicodeString(E.Message), ASourceName, 0, 0);
        raise;
      end;
    end;
  finally
    if ProgramNode <> nil then
      ProgramNode.Free;
    if Parser <> nil then
      Parser.Free;
    FHeap.ClearKeptValues;
    FHeap.CurrentRealm := OldRealm;
  end;
end;

// Публичная точка входа module goal. Возвращает completion Promise, который
// fulfills-ится namespace-ом корневого модуля; top-level await и host-gated
// Promise продолжаются через DrainMicrotasks/ProcessDeferred. Parse/link
// ошибки синхронны, execution/TLA-ошибки приходят rejection-ом.
// EN: Public module-goal entry point. Returns a completion Promise fulfilled
// with the root namespace; top-level await and host-gated Promises continue
// through DrainMicrotasks/ProcessDeferred. Parse/link errors are synchronous;
// execution/TLA errors arrive as rejection.
function TJSEngine.EvaluateModule(const ASource,
  ASpecifier: UnicodeString): TJSValue;
begin
  Result := EvaluateModuleInRealm(FPrimaryRealm, ASource, ASpecifier);
end;

function TJSEngine.EvaluateModuleInRealm(ARealm: TJSRealm;
  const ASource, ASpecifier: UnicodeString): TJSValue;
var
  TargetRealm: TJSRealm;
  S: TJSRealmServices;
  OldRealm: TJSRealm;
begin
  if ARealm = nil then TargetRealm := FPrimaryRealm else TargetRealm := ARealm;
  S := ServicesForRealm(TargetRealm);
  OldRealm := FHeap.CurrentRealm;
  FHeap.CurrentRealm := TargetRealm;
  try
    if FDebugger.Paused then
      raise EInvalidOp.Create('EvaluateModule: engine is paused in debugger');
    SetLastError('');
    if FVM.CanCollect then
      ReleasePendingProtos;
    try
      FVM.BeginExecutionBudget;
      try
        Result := S.Modules.EvaluateModule(ASource, ASpecifier);
        DrainMicrotasks;
      finally
        FVM.EndExecutionBudget;
      end;
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          SetLastErrorAt(E.Value.ToString, ASpecifier, E.Line, E.Column)
        else
          SetLastErrorAt(UnicodeString(E.Message), ASpecifier, E.Line,
            E.Column);
        FVM.ExceptionActive := False;
        raise;
      end;
      on E: Exception do
      begin
        SetLastErrorAt(UnicodeString(E.Message), ASpecifier, 0, 0);
        raise;
      end;
    end;
  finally
    FHeap.CurrentRealm := OldRealm;
  end;
end;

function TJSEngine.ExecuteFile(const AFileName: UTF8String): TJSValue;
var
  Stream: TFileStream;
  Raw: AnsiString;
  Size: Int64;
  Source: UnicodeString;
begin
  Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    Size := Stream.Size;
    if Size > 0 then
    begin
      SetLength(Raw, Size);
      Stream.ReadBuffer(Raw[1], Size);
    end
    else
      Raw := '';
  finally
    Stream.Free;
  end;
  Source := UTF8Decode(Raw);
  Result := Evaluate(Source, UnicodeString(AFileName));
end;

// Регистрирует native-функцию как глобальное свойство (writable/enumerable/
// configurable); UserData не трассируется GC.
// EN: Registers a native function as a global property (writable/enumerable/configurable);
// EN: UserData is not traced by GC.
procedure TJSEngine.RegisterFunction(const AName: UnicodeString;
  ACallback: TJSFunctionCallback; AUserData: Pointer);
begin
  RegisterFunctionInRealm(FPrimaryRealm, AName, ACallback, AUserData);
end;

procedure TJSEngine.RegisterFunctionInRealm(ARealm: TJSRealm;
  const AName: UnicodeString; ACallback: TJSFunctionCallback;
  AUserData: Pointer);
var
  Fn: TJSFunction;
  TargetRealm: TJSRealm;
  OldRealm: TJSRealm;
begin
  if ARealm = nil then TargetRealm := FPrimaryRealm else TargetRealm := ARealm;
  OldRealm := FHeap.CurrentRealm;
  FHeap.CurrentRealm := TargetRealm;
  try
    Fn := FHeap.NewNativeFunction(AName, 0, ACallback, AUserData);
    TargetRealm.Global.DefineDataProperty(AName, Fn, True, True, True);
  finally
    FHeap.CurrentRealm := OldRealm;
  end;
end;

procedure TJSEngine.SetRealmGlobalValue(ARealm: TJSRealm;
  const AName: UnicodeString; AValue: TJSValue);
var
  TargetRealm: TJSRealm;
begin
  if ARealm = nil then TargetRealm := FPrimaryRealm else TargetRealm := ARealm;
  TargetRealm.Global.DefineDataProperty(AName, AValue, True, False, True);
end;

function TJSEngine.NewIsHTMLDDAFunctionInRealm(ARealm: TJSRealm): TJSFunction;
var
  TargetRealm: TJSRealm;
  OldRealm: TJSRealm;
begin
  if ARealm = nil then TargetRealm := FPrimaryRealm else TargetRealm := ARealm;
  OldRealm := FHeap.CurrentRealm;
  FHeap.CurrentRealm := TargetRealm;
  try
    Result := FHeap.NewIsHTMLDDAFunction;
  finally
    FHeap.CurrentRealm := OldRealm;
  end;
end;

// Host JSON.parse: ошибки парсера приходят как EJSThrow и попадают в LastError.
// EN: Host JSON.parse: parser errors arrive as EJSThrow and are stored in LastError.
procedure TJSEngine.RegisterIntlLocaleJSON(const AJson: UnicodeString);
var
  I: Integer;
begin
  if FDebugger.Paused then
    raise EInvalidOp.Create('RegisterIntlLocaleJSON: engine is paused in debugger');
  FIntl.RegisterLocaleJSON(AJson);
  if FServices <> nil then
    for I := 0 to FServices.Count - 1 do
      if TJSRealmServices(FServices[I]) <> FPrimaryServices then
        TJSRealmServices(FServices[I]).Intl.RegisterLocaleJSON(AJson);
end;

procedure TJSEngine.RegisterIntlLocale(const ALocale: UnicodeString;
  const AParams: TJSIntlLocaleParams);
var
  I: Integer;
begin
  if FDebugger.Paused then
    raise EInvalidOp.Create('RegisterIntlLocale: engine is paused in debugger');
  FIntl.RegisterLocale(ALocale, AParams);
  if FServices <> nil then
    for I := 0 to FServices.Count - 1 do
      if TJSRealmServices(FServices[I]) <> FPrimaryServices then
        TJSRealmServices(FServices[I]).Intl.RegisterLocale(ALocale, AParams);
end;

function DefaultIntlLocaleParams: TJSIntlLocaleParams;
begin
  Result := jsintl.DefaultIntlLocaleParams;
end;

function TJSEngine.GetIntlDefaultLocale: UnicodeString;
begin
  Result := FIntl.GetDefaultLocale;
end;

procedure TJSEngine.SetIntlDefaultLocale(const AValue: UnicodeString);
var
  I: Integer;
begin
  FIntl.SetDefaultLocale(AValue);
  if FServices <> nil then
    for I := 0 to FServices.Count - 1 do
      if TJSRealmServices(FServices[I]) <> FPrimaryServices then
        TJSRealmServices(FServices[I]).Intl.SetDefaultLocale(AValue);
end;

procedure TJSEngine.LoadIntlLocale(const AFileName: UnicodeString);
var
  FS: TFileStream;
  Raw: AnsiString;
begin
  FS := TFileStream.Create(UTF8Encode(AFileName), fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Raw, FS.Size);
    if Length(Raw) > 0 then
      FS.ReadBuffer(Raw[1], Length(Raw));
  finally
    FS.Free;
  end;
  RegisterIntlLocaleJSON(UTF8Decode(Raw));
end;

// Агрегатный JSON-снимок heap/очередей без внутренних указателей. Поля
// читаются из публичных счётчиков TJSHeap/TJSDebugger; GC не запускается.
// EN: Aggregate JSON heap snapshot without internal pointers; reads public
// counters only and does not trigger GC.
function TJSEngine.HeapSnapshotJSON: UnicodeString;
begin
  Result := '{"format":"corvusjs-heap-snapshot-v1"' +
    ',"memoryUsed":' + IntToStr(FHeap.MemoryUsed) +
    ',"peakMemory":' + IntToStr(FHeap.PeakMemory) +
    ',"memoryLimit":' + IntToStr(FHeap.MemoryLimit) +
    ',"liveValues":' + IntToStr(FHeap.LiveValueCount) +
    ',"liveEnvs":' + IntToStr(FHeap.LiveEnvCount) +
    ',"protectedValues":' + IntToStr(FHeap.ProtectedCount) +
    ',"collections":' + IntToStr(FHeap.CollectionCount) +
    ',"lastCollected":' + IntToStr(FHeap.LastCollectedCount) +
    ',"gcAutoEnabled":' + LowerCase(BoolToStr(FHeap.AutoGC, True)) +
    ',"gcThreshold":' + IntToStr(FHeap.GCThreshold) +
    ',"deferredCount":' + IntToStr(FDeferred.Count) +
    ',"deferredErrors":' + IntToStr(FDeferredErrors) +
    ',"unhandledRejections":' + IntToStr(FUnhandledRejectionCount) +
    ',"breakpoints":' + IntToStr(FDebugger.BreakpointCount) + '}';
end;

procedure TJSEngine.VMProfileSample(const ASourceName: UnicodeString;
  ALine, AColumn: Integer; const AFunctionName: UnicodeString;
  AOpcode: TJSOPCode; ADepth: Integer);
begin
  if Assigned(FOnProfileSample) then
    FOnProfileSample(Self, ASourceName, ALine, AColumn, AFunctionName,
      Ord(AOpcode), ADepth);
end;

function TJSEngine.GetProfilerEnabled: Boolean;
begin
  Result := FVM.ProfilingEnabled;
end;

procedure TJSEngine.SetProfilerEnabled(AValue: Boolean);
begin
  FVM.ProfilingEnabled := AValue;
end;

function TJSEngine.GetProfilerSampleInterval: Integer;
begin
  Result := FVM.ProfileSampleInterval;
end;

procedure TJSEngine.SetProfilerSampleInterval(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  FVM.ProfileSampleInterval := AValue;
end;

function TJSEngine.GetProfilerSamples: Int64;
begin
  Result := FVM.ProfileSampleCount;
end;

procedure TJSEngine.SetOnProfileSample(AValue: TJSProfileEvent);
begin
  FOnProfileSample := AValue;
  if Assigned(FOnProfileSample) then
    FVM.OnProfileSample := @VMProfileSample
  else
    FVM.OnProfileSample := nil;
end;

procedure TJSEngine.StartProfiler;
begin
  FVM.ProfilingEnabled := True;
end;

procedure TJSEngine.StopProfiler;
begin
  FVM.ProfilingEnabled := False;
end;

procedure TJSEngine.ResetProfiler;
begin
  FVM.ResetProfile;
end;

function TJSEngine.ProfilerInstructionCount: Int64;
begin
  Result := FVM.GetProfileTotal;
end;

function TJSEngine.ProfilerOpcodeCount(AOpcode: Integer): Int64;
begin
  Result := FVM.GetProfileOpcodeCount(AOpcode);
end;

function TJSEngine.ProfilerOpcodeName(AOpcode: Integer): UnicodeString;
begin
  if (AOpcode < 0) or (AOpcode > 255) then
    Result := ''
  else
    Result := UnicodeString(JSOpName(TJSOPCode(AOpcode)));
end;

function TJSEngine.ProfilerPairCount(AFirst, ASecond: Integer): Int64;
begin
  {$IFDEF JS_OP_PROFILE}
  Result := FVM.GetProfilePairCount(AFirst, ASecond);
  {$ELSE}
  if (AFirst = ASecond) then ;
  Result := 0;
  {$ENDIF}
end;

procedure TJSEngine.ProfilerSetOpProfileDumpEnabled(AValue: Boolean);
begin
  {$IFDEF JS_OP_PROFILE}
  FVM.SetOpProfileDumpEnabled(AValue);
  {$ELSE}
  if AValue then ;
  {$ENDIF}
end;

function TJSEngine.ProfilerSnapshotJSON: UnicodeString;
var
  I: Integer;
  N: Int64;
  First: Boolean;
begin
  Result := '{"enabled":' +
    LowerCase(BoolToStr(FVM.ProfilingEnabled, True)) +
    ',"instructions":' + IntToStr(FVM.GetProfileTotal) +
    ',"samples":' + IntToStr(FVM.ProfileSampleCount) +
    ',"sampleInterval":' + IntToStr(FVM.ProfileSampleInterval) +
    ',"opcodes":{';
  First := True;
  for I := 0 to 255 do
  begin
    N := FVM.GetProfileOpcodeCount(I);
    if N > 0 then
    begin
      if not First then
        Result := Result + ',';
      Result := Result + '"' + UnicodeString(JSOpName(TJSOPCode(I))) +
        '":' + IntToStr(N);
      First := False;
    end;
  end;
  Result := Result + '}}';
end;

procedure TJSEngine.RegisterSourceMap(const AGeneratedSource,
  ASourceMapJSON: UnicodeString);
begin
  if FDebugger.Paused then
    raise EInvalidOp.Create('RegisterSourceMap: engine is paused in debugger');
  if FVM.ExceptionActive then
    raise EInvalidOp.Create('RegisterSourceMap: engine has an active exception');
  FSourceMaps.RegisterMapJSON(AGeneratedSource, ASourceMapJSON, FJson);
end;

procedure TJSEngine.ClearSourceMaps;
begin
  FSourceMaps.Clear;
end;

function TJSEngine.MapSourceLocation(const AGeneratedSource: UnicodeString;
  AGeneratedLine, AGeneratedColumn: Integer;
  out AOriginalSource: UnicodeString; out AOriginalLine,
  AOriginalColumn: Integer): Boolean;
begin
  Result := FSourceMaps.Map(AGeneratedSource, AGeneratedLine,
    AGeneratedColumn, AOriginalSource, AOriginalLine, AOriginalColumn);
end;

function TJSEngine.MapSourceLocationEx(const AGeneratedSource: UnicodeString;
  AGeneratedLine, AGeneratedColumn: Integer;
  out AOriginalSource: UnicodeString; out AOriginalLine,
  AOriginalColumn: Integer; out AOriginalName,
  AOriginalContent: UnicodeString): Boolean;
begin
  Result := FSourceMaps.MapEx(AGeneratedSource, AGeneratedLine,
    AGeneratedColumn, AOriginalSource, AOriginalLine, AOriginalColumn,
    AOriginalName, AOriginalContent);
end;

function TJSEngine.MapStackString(const AStack: UnicodeString): UnicodeString;
begin
  Result := FSourceMaps.MapStack(AStack);
end;

function TJSEngine.ParseJSON(const AJson: UnicodeString): TJSValue;
begin
  if FDebugger.Paused then
    raise EInvalidOp.Create('ParseJSON: engine is paused in debugger');
  SetLastError('');
  try
    Result := FJson.ParseJSON(AJson);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        SetLastError(E.Value.ToString)
      else
        SetLastError(UnicodeString(E.Message));
      FVM.ExceptionActive := False;
      raise;
    end;
    on E: Exception do
    begin
      SetLastError(UnicodeString(E.Message));
      raise;
    end;
  end;
end;

// Host JSON.stringify: toJSON может исполнять JS, поэтому работает под
// execution budget и опустошает микрозадачи на границе вызова.
// EN: Host JSON.stringify: toJSON may run JS, so it uses the execution budget
// and drains microtasks at the call boundary.
function TJSEngine.StringifyJSON(const AValue: TJSValue;
  ASpaces: Integer): UnicodeString;
begin
  if FDebugger.Paused then
    raise EInvalidOp.Create('StringifyJSON: engine is paused in debugger');
  SetLastError('');
  try
    FVM.BeginExecutionBudget;
    try
      Result := FJson.StringifyJSON(AValue, ASpaces);
      DrainMicrotasks;
    finally
      FVM.EndExecutionBudget;
    end;
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        SetLastError(E.Value.ToString)
      else
        SetLastError(UnicodeString(E.Message));
      FVM.ExceptionActive := False;
      raise;
    end;
    on E: Exception do
    begin
      SetLastError(UnicodeString(E.Message));
      raise;
    end;
  end;
end;

// Точный JS-результат: undefined при top-level undefined/function.
// EN: Exact JS result: undefined for a top-level undefined/function.
function TJSEngine.StringifyJSONValue(const AValue: TJSValue;
  ASpaces: Integer): TJSValue;
var
  S: UnicodeString;
begin
  S := StringifyJSON(AValue, ASpaces);
  if S = '' then
    Result := FHeap.Undefined
  else
    Result := FHeap.NewString(S);
end;

function TJSEngine.GetGlobal(const AName: UnicodeString): TJSValue;
begin
  Result := FGlobal.Get(AName);
end;

procedure TJSEngine.SetGlobal(const AName: UnicodeString;
  const AValue: TJSValue);
begin
  FGlobal.Put(AName, AValue, False);
end;

function TJSEngine.NewNumber(const AValue: Double): TJSValue;
begin
  Result := FHeap.NewNumber(AValue);
end;

function TJSEngine.NewBigInt(const AValue: UnicodeString): TJSValue;
begin
  Result := FHeap.NewBigInt(AValue);
end;

function TJSEngine.NewString(const AValue: UnicodeString): TJSValue;
begin
  Result := FHeap.NewString(AValue);
end;

function TJSEngine.NewBoolean(const AValue: Boolean): TJSValue;
begin
  Result := FHeap.NewBoolean(AValue);
end;

function TJSEngine.NewObject: TJSObject;
begin
  Result := FHeap.NewObject(FHeap.ObjectPrototype);
end;

function TJSEngine.NewArray: TJSArray;
begin
  Result := FHeap.NewArray(FHeap.ArrayPrototype);
end;

function TJSEngine.UndefinedValue: TJSValue;
begin
  Result := FHeap.Undefined;
end;

function TJSEngine.WrapObject(AObject: TObject): TJSObject;
begin
  Result := jshost.WrapObject(FHeap, AObject);
end;

// Проверяет только текущее состояние heap; не защищает wrapper и не меняет GC.
// EN: Checks the current heap state only; does not protect the wrapper or alter GC.
function TJSEngine.HasLiveWrapperForObject(AObject: TObject): Boolean;
begin
  Result := FHeap.HasLiveHostWrapper(AObject);
end;

procedure TJSEngine.DetachObject(AWrapper: TJSObject);
begin
  jshost.DetachObject(AWrapper);
end;

// Отцепляет живой wrapper Pascal-объекта без хранения указателя на wrapper.
// Возвращает True, если живой wrapper был найден и отцеплен.
// EN: Detaches a live wrapper of a Pascal object without requiring a wrapper
// pointer. Returns True when a live wrapper was found and detached.
function TJSEngine.DetachHostObject(AObject: TObject): Boolean;
var
  W: TJSObject;
begin
  Result := False;
  if AObject = nil then
    Exit;
  W := FHeap.FindHostWrapper(AObject);
  if W = nil then
    Exit;
  jshost.DetachObject(W);
  Result := True;
end;

procedure TJSEngine.BindProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostGetter;
  ASetter: TJSHostSetter; AEnumerable: Boolean; AConfigurable: Boolean);
begin
  jshost.BindProperty(AWrapper, AObject, AName, AGetter, ASetter, AEnumerable,
    AConfigurable);
end;

procedure TJSEngine.BindMethod(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; ACallback: TJSHostMethod; ALength: Integer);
begin
  jshost.BindMethod(AWrapper, AObject, AName, ACallback, ALength);
end;

procedure TJSEngine.BindIndexedProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostIndexedGetter;
  ASetter: TJSHostIndexedSetter);
begin
  jshost.BindIndexedProperty(AWrapper, AObject, AName, AGetter, ASetter);
end;

procedure TJSEngine.BindPublished(AWrapper: TJSObject; AObject: TObject);
begin
  jshost.BindPublished(AWrapper, AObject);
end;

end.
