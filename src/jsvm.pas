unit jsvm;
{$mode objfpc}{$H+}

{ jsvm — стековая виртуальная машина. / Stack-based virtual machine.
  Назначение: исполняет байт-код TJSFunctionProto в изолированном окружении;
  арифметика/сравнения/инкремент поддерживают BigInt через jsbigint.
  Direct eval наследует лексический HomeObject/SuperFunc/ThisBox/NewTarget
  вызывающего кадра (включая стрелки и derived constructor); super()
  инициализирует общий this-box и поля лексического конструктора.
  EN: Direct eval inherits the caller frame's lexical HomeObject/SuperFunc/
  ThisBox/NewTarget (including arrows and derived constructors); super()
  initializes the shared this-box and lexical constructor fields.
  EN: Executes TJSFunctionProto bytecode in an isolated environment; arithmetic,
  EN: comparison, and increment support BigInt through jsbigint.
  Устройство: операндный стек TJSValueStack (TList-буфер с явным FUsed и
  кэшем PPointerList) и явный стек TJSFrame; переменные
  разрешаются динамически через TJSEnv по NameId, а Reference кэширует binding
  до изменения версии окружения; поддерживает замыкания, lazy arguments
  (создаются только при использовании функцией) с mapped-параметрами
  (non-strict) и poison callee (strict), вызовы/конструкторы, with,
  for-in, lexical scopes/TDZ, классы и arrows, default/rest/pattern-параметры,
  destructuring через pattern-opcodes, private brand-checks, генераторы
  (resumable RunFrameCore, TJSGenerator/TJSAsyncContext/TJSAsyncGenerator,
  SuspendedStack, TJSAsyncHost, очередь async-generator запросов, async
  module evaluation с completion Promise, opImport/opImportMeta через
  TJSImportEvent/TJSImportMetaEvent), обработчики
  исключений (один frame-level try на серию инструкций),
  script-функции
  через TJSFunctionHost, eval и Function constructor; при ошибках поднимает
  EJSThrow с позицией из таблицы строк. GC получает корни из стека, фреймов,
  текущего/глобального окружения и прототипов; safe points — обратные переходы
  и вход в call/construct. Опкод/операнд читаются напрямую из неизменяемого
  Code.Memory, а DebugActive проверяется inline; opGetPropDyn/opPutPropDyn
  используют числовой GetIndex/PutIndex для dense-TJSArray. Fused
  update/bitwise-const opcodes сокращают dispatch; простые функции хранят
  locals/params в TJSFrame.Slots без локального env; opPow реализует **,
  opInstanceOf учитывает Symbol.hasInstance, а публичные GetIteratorValue/
  IteratorStepValue/IteratorCloseValue переиспользуются Array.from/Map/Set/
  Promise. Hot-path оптимизации: Line/Col вычисляются лениво, списки аргументов
  переиспользуются через FArgsPool, числовые операции/сравнения имеют
  fast-path, TJSFrame-списки ленивые, а числовое сравнение перед opJumpIfFalse
  сливается без создания boolean. opGetProp/opPutProp используют NameId и
  monomorphic inline cache; обычные вызовы переиспользуют TJSFrame из
  FFreeFrames, а синхронные slot-функции исполняются итеративным Frame
  Trampoline без рекурсии Pascal. Внутри нативных вызовов, при паузе отладчика и при
  активном исключении сборка откладывается. Debug-hooks M14/M57 проверяют
  line/function breakpoint-ы, call/return, step-режим, ручную паузу и
  throw/uncaught-policy; условия и DebugEvaluate исполняются в окружении кадра
  с подавлением hooks/GC и private mapping из прототипа. Деструктуризация
  использует TJSDestructIteratorRecord с кэшированным next и [[Done]],
  DestructClose реализует IteratorClose (подавление ошибок на throw-пути);
  object rest следует OwnPropertyKeys и поддерживает строки/символы.
  EN: Design: TJSValueStack operand stack + TJSFrame stack; dynamic name resolution via TJSEnv/NameId,
  EN: cached references; closures/lazy arguments/calls/constructors/with/for-in/lexical scopes/TDZ/
  EN: classes/arrows/generators/async/destructuring/private brands/try-catch-finally/script functions/eval/Function ctor.
  EN: GC roots from stack/frames/envs/protos; safe points at backjumps and call/construct entry.
  EN: opPow implements **, opInstanceOf honors Symbol.hasInstance, and public
  EN: GetIteratorValue/IteratorStepValue/IteratorCloseValue are reused by
  EN: Array.from/Map/Set/Promise.
  EN: Debug hooks handle breakpoints/stepping/pause/throw policy; debug eval runs in frame context.
  FunctionDeclarationInstantiation разделяет callee/parameter/body
  environments; eval var bindings адресуются VariableEnvironment;
  TJSThisBox реализует неинициализированный `this` производного конструктора;
  opSetFunctionName* реализуют SetFunctionName.
  Связи: использует jscore, jsopcode, jsregex, jsdebug; компиляцию для eval
  выполняет через jsparser/jscompiler; создаётся jsengine.
  EN: Links: uses jscore/jsopcode/jsregex/jsdebug; eval compilation via jsparser/jscompiler; created by jsengine. }

interface

uses
  SysUtils, Classes, Math, jscore, jsopcode, jsregex, jslexer, jsast,
  jsparser, jscompiler, jsdebug, jsbigint;

type
  // Бюджет/отмена: не EJSThrow, чтобы JS catch не мог перехватить.
// EN: Budget/cancel: not EJSThrow so JS catch cannot intercept it.
  EJSBudgetExceeded = class(Exception);

  TJSDebugVariableState = (dvsValue, dvsMissing, dvsUninitialized);

  // Глубины операндного стека на входе в try, по уникальному id попытки.
  // Хранится в кадре, поэтому не зависит от окружений и прыжков break/continue.
  // EN: Operand stack depths on try entry, keyed by unique try id. Stored in frame so it does not
  // EN: depend on envs or break/continue jumps.
  TJSTryDepthList = class(TList)
  public
    function DepthAt(AIndex: Integer): Integer;
    procedure SetDepth(AIndex, ADepth: Integer);
  end;

  // Операндный стек VM: TList предоставляет буфер, FUsed — фактическую длину.
  // Наследный TList.Count не используется (остаётся 0), поэтому Push/Pop не
  // задействуют Add/Delete/Notify и их проверки/уведомления.
  // EN: VM operand stack: TList provides buffer, FUsed is actual length. Inherited TList.Count is not
  // EN: used (stays 0), so Push/Pop avoid Add/Delete/Notify and their checks.
  TJSValueStack = class(TList)
  private
    FUsed: Integer;
    FData: PPointerList;
  public
    function Length: Integer; inline;
    function ValueAt(AIndex: Integer): TJSValue; inline;
    procedure SetValueAt(AIndex: Integer; AValue: TJSValue); inline;
    function LastValue: TJSValue; inline;
    procedure PushValue(AValue: TJSValue); inline;
    function PopValue: TJSValue; inline;
    procedure Truncate(ANewLength: Integer); inline;
  end;

  // Причина, по которой кадр покинул ExecuteFrameLoop без завершения.
  // EN: Why a frame left ExecuteFrameLoop without completing.
  TJSFrameSuspendKind = (fskNone, fskGeneratorStart, fskYield, fskYieldStar,
    fskAwait, fskAsyncYieldStarYield);
  // Значение, переданное в next()/return()/throw() при возобновлении.
  // EN: Value passed to next()/return()/throw() on resume.
  TJSGeneratorResumeKind = (grkNext, grkReturn, grkThrow);
  TJSGeneratorState = (gsSuspendedStart, gsSuspendedYield, gsExecuting,
    gsCompleted);
  TJSYieldStarResult = (ysrContinue, ysrReturn, ysrSuspend);
  TJSVM = class;

  TJSFrame = class
  public
    Proto: TJSFunctionProto;
    FunctionValue: TJSFunction;
    Env: TJSEnv;
    VarEnv: TJSEnv;
    ThisValue: TJSValue;
    ThisBox: TJSThisBox;
    NewTarget: TJSValue;
    Arguments: TJSValueList;
    Slots: TJSValueList;
    FieldsInitialized: Boolean;
    Base: Integer;
    PC: Integer;
    LastDebugPC: Integer;
    LastDebugLine: Integer;
    EnvStack: TJSEnvList;
    TryDepths: TJSTryDepthList;
    Completion: TJSValue;
    CompletionCurrent: Boolean;
    // Состояние приостановленного генератора. SuspendedStack хранит сегмент
    // FStack, снятый при suspend; YieldPC нужен для throw() в точку yield.
    // EN: Suspended generator state. SuspendedStack keeps the FStack segment
    // removed on suspend; YieldPC is needed to throw() at the yield point.
    SuspendKind: TJSFrameSuspendKind;
    SuspendPC: Integer;
    SuspendNextPC: Integer;
    YieldPC: Integer;
    ResumeKind: TJSGeneratorResumeKind;
    ResumeValue: TJSValue;
    SuspendValue: TJSValue;
    SuspendIsResult: Boolean;
    ReturnResume: Boolean;
    Suspended: Boolean;
    EntryChecked: Boolean;
    SuspendedStack: TJSValueList;
    YieldStarIterator: TJSValue;
    YieldStarNext: TJSValue;
    AsyncYieldStarAwaiting: Boolean;
    AsyncYieldStarKind: TJSGeneratorResumeKind;
    AsyncYieldStarReturnPC: Integer;
    AsyncContext: TJSValue;
    // Владелец кадра; держит generator-объект корнем, пока кадр активен.
    // EN: Frame owner; keeps the generator object rooted while the frame is active.
    GeneratorObject: TJSValue;
    constructor Create(AProto: TJSFunctionProto; AFunction: TJSFunction;
      AEnv: TJSEnv; const AThis, ANewTarget: TJSValue; ABase: Integer;
      AArgs: TJSValueList);
    procedure Reset(AProto: TJSFunctionProto; AFunction: TJSFunction;
      AEnv: TJSEnv; const AThis, ANewTarget: TJSValue; ABase: Integer;
      AArgs: TJSValueList);
    destructor Destroy; override;
    procedure Trace(AHeap: TJSHeap);
  end;

  TJSFrameList = class(TList)
  public
    function FrameAt(AIndex: Integer): TJSFrame;
    function LastFrame: TJSFrame;
    procedure AddFrame(AFrame: TJSFrame);
    procedure RemoveLast;
    procedure RemoveFrame(AFrame: TJSFrame);
  end;

  // Объект-генератор: владеет приостановленным кадром между вызовами
  // next/return/throw. Кадр трассируется как GC-корень, пока объект жив.
  // EN: Generator object: owns the suspended frame between next/return/throw
  // calls. The frame is a GC root while the object is alive.
  TJSGenerator = class(TJSObject)
  public
    Frame: TJSFrame;
    State: TJSGeneratorState;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      AFrame: TJSFrame);
    destructor Destroy; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSAsyncContext = class;

  // Вызывается после settle completion Promise. Нужен module evaluation:
  // менеджер модулей узнаёт о завершении async-кадра без зависимости jsvm от
  // jsmodules и без фоновых потоков.
  // EN: Called after the completion Promise settles. Used by module
  // evaluation so the module manager learns about async-frame completion
  // without jsvm depending on jsmodules and without background threads.
  TJSAsyncSettledEvent = procedure(AContext: TJSAsyncContext;
    const AValue: TJSValue; ARejected: Boolean) of object;

  // Dynamic import/import.meta без зависимости jsvm от jsmodules: модульный
  // менеджер назначает обработчики на VM и полностью владеет загрузкой.
  // EN: Dynamic import/import.meta without a jsvm dependency on jsmodules: the
  // module manager installs VM handlers and owns module loading.
  TJSImportEvent = function(const ASpecifier, AReferrer: UnicodeString;
    const AOptions: TJSValue): TJSValue of object;
  TJSImportMetaEvent = function(const AModuleSpecifier: UnicodeString):
    TJSValue of object;

  // Низкоуровневый sampling-callback профилировщика: вызывается VM на каждом
  // N-м байткоде, когда runtime-профилирование включено и интервал > 0.
  // Состояние и счётчики per-VM; глобального состояния нет.
  // EN: Low-level profiler sampling callback invoked by the VM every N-th
  // bytecode while runtime profiling is enabled and the interval is > 0.
  // Per-VM state; no global state.
  TJSProfileSampleEvent = procedure(const ASourceName: UnicodeString;
    ALine, AColumn: Integer; const AFunctionName: UnicodeString;
    AOpcode: TJSOPCode; ADepth: Integer) of object;

  // Хук к Promise без зависимости jsvm от jspromise. Реализация —
  // TJSPromiseSupport; состояние остаётся per-engine.
  // EN: Hook to Promise without making jsvm depend on jspromise. Implemented
  // by TJSPromiseSupport; state remains per-engine.
  TJSAsyncHost = class
  public
    function AsyncNewPromise: TJSValue; virtual; abstract;
    function AsyncResolveValue(const AValue: TJSValue): TJSValue;
      virtual; abstract;
    function AsyncThen(const APromise, AOnFulfilled,
      AOnRejected: TJSValue): TJSValue; virtual; abstract;
    procedure AsyncSettle(const APromise, AValue: TJSValue;
      ARejected: Boolean); virtual; abstract;
  end;

  // Контекст async-вызова: приостановленный кадр и result Promise. Живёт
  // между await-ами; GC-трассирует кадр и Promise.
  // EN: Async-call context: the suspended frame and the result Promise. Lives
  // between awaits; GC-traces the frame and the Promise.
  TJSAsyncContext = class(TJSObject)
  public
    Frame: TJSFrame;
    Promise: TJSValue;
    AwaitPromise: TJSValue;
    CompletionValue: TJSValue;
    HasCompletionValue: Boolean;
    VM: TJSVM;
    Running: Boolean;
    Owner: TObject;
    OnSettled: TJSAsyncSettledEvent;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      AFrame: TJSFrame; const APromise: TJSValue; AVM: TJSVM);
    destructor Destroy; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Sync iterator, обёрнутый в async iterator для for-await-of.
  // EN: A sync iterator wrapped into an async iterator for for-await-of.
  TJSAsyncFromSyncIterator = class(TJSObject)
  public
    Source: TJSValue;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const ASource: TJSValue);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние AsyncFromSyncIteratorContinuation: result promise + done flag.
  // EN: AsyncFromSyncIteratorContinuation state: result promise + done flag.
  TJSAsyncFromSyncState = class(TJSObject)
  public
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    Done: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AResultPromise: TJSValue; ADone: Boolean);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние async dispose: pending body-error, result/external Promise.
  // EN: Async-dispose state: pending body error and result/external Promises.
  TJSAsyncDisposeState = class(TJSObject)
  public
    ResultPromise: TJSValue;
    PendingError: TJSValue;
    AwaitPromise: TJSValue;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AResultPromise, APendingError: TJSValue);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Async generator object: owns a suspended frame and the current method
  // Promise. A frame can suspend on yield or await.
  // EN: Async generator object: owns a suspended frame and the current method
  // Promise. A frame can suspend on yield or await.
  TJSAsyncGeneratorRequest = class
  public
    Kind: TJSGeneratorResumeKind;
    Value: TJSValue;
    Promise: TJSValue;
    constructor Create(AKind: TJSGeneratorResumeKind; const AValue,
      APromise: TJSValue);
  end;

  TJSAsyncGeneratorRequestList = class(TList)
  public
    function RequestAt(AIndex: Integer): TJSAsyncGeneratorRequest;
    procedure AddRequest(ARequest: TJSAsyncGeneratorRequest);
    procedure RemoveFirst;
  end;

  TJSAsyncGenerator = class(TJSObject)
  public
    Frame: TJSFrame;
    State: TJSGeneratorState;
    PendingPromise: TJSValue;
    AwaitPromise: TJSValue;
    Requests: TJSAsyncGeneratorRequestList;
    Processing: Boolean;
    VM: TJSVM;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      AFrame: TJSFrame; AVM: TJSVM);
    destructor Destroy; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSVM = class(TJSFunctionHost)
  private
    FHeap: TJSHeap;
    FGlobalEnv: TJSEnv;
    FStack: TJSValueStack;
    FCurrentEnv: TJSEnv;
    FCurrentVarEnv: TJSEnv;
    FFrames: TJSFrameList;
    FGeneratorPrototype: TJSObject;
    FGeneratorFunctionPrototype: TJSObject;
    FGeneratorFunction: TJSFunction;
    FAsyncFunctionPrototype: TJSObject;
    FAsyncFunction: TJSFunction;
    FAsyncFromSyncIteratorPrototype: TJSObject;
    FAsyncIteratorPrototype: TJSObject;
    FAsyncGeneratorPrototype: TJSObject;
    FAsyncGeneratorFunctionPrototype: TJSObject;
    FAsyncGeneratorFunction: TJSFunction;
    FAsyncHost: TJSAsyncHost;
    FOnDynamicImport: TJSImportEvent;
    FOnImportMeta: TJSImportMetaEvent;
    FHelperCounter: Integer;
    FTailFrame: TJSFrame;
    FArgsPool: TList;
    FFreeFrames: TList;
    FExceptionActive: Boolean;
    FDebugger: TJSDebugger;
    FDebugSuppress: Integer;
    FDebugSkipPC: Integer;
    FDebugSkipDepth: Integer;
    FBudgetDepth: Integer;
    FStepLimit: Int64;
    FTimeLimitMs: Int64;
    FStepCount: Int64;
    FDeadlineTick: QWord;
    // Атомарный флаг отмены: host-поток выставляет его через RequestCancel,
    // VM-поток проверяет на safe point. LongInt для InterlockedExchange.
    // EN: Atomic cancel flag (LongInt for InterlockedExchange).
    FCancelRequested: LongInt;
    FBudgetActive: Boolean;
    {$IFDEF JS_OP_PROFILE}
    FOpProfile: array[0..255] of Int64;
    FPairProfile: array[0..255, 0..255] of Int64;
    FProfileTotal: Int64;
    FProfileLastOp: Integer;
    FProfileLastProto: TJSFunctionProto;
    FProfileExpectedPC: Integer;
    FProfileDepth: Integer;
    {$ENDIF}
    // Runtime-профилировщик (всегда доступен host-API, выключен по умолчанию).
    // EN: Runtime profiler (always compiled host API, disabled by default).
    FProfileEnabled: Boolean;
    FProfileTotalCount: Int64;
    FProfileOpCount: array[0..255] of Int64;
    FProfileSampleInterval: Integer;
    FProfileSampleCounter: Int64;
    FProfileSamples: Int64;
    FOnProfileSample: TJSProfileSampleEvent;
    {$IFDEF JS_OP_PROFILE}
    procedure DumpOpProfile;
    {$ENDIF}
    procedure CheckExecutionBudget(ALine, AColumn: Integer);
    function GetExecutionCancelled: Boolean;
    function Pop: TJSValue; inline;
    procedure Push(AValue: TJSValue); inline;
    function Peek(AIndex: Integer): TJSValue; inline;
    function AcquireArgsList: TJSValueList; inline;
    procedure ReleaseArgsList(AList: TJSValueList); inline;
    function AcquireFrame(AProto: TJSFunctionProto; AFunction: TJSFunction;
      AEnv: TJSEnv; const AThis, ANewTarget: TJSValue; ABase: Integer;
      AArgs: TJSValueList): TJSFrame;
    procedure ReleaseFrame(AFrame: TJSFrame); inline;
    procedure ThrowError(const AMessage: AnsiString; ALine, AColumn: Integer);
    function ErrorValueForMessage(const AMessage: AnsiString): TJSValue;
    function GetIterator(const AValue: TJSValue): TJSValue;
    function IteratorStep(const AIterator: TJSValue; out ADone: Boolean): TJSValue;
    function DestructGetIterator(const AValue: TJSValue): TJSValue;
    procedure DestructStep(ARecValue: TJSValue; ANeedValue: Boolean;
      out ADone: Boolean; out AValue: TJSValue);
    function DestructRestValue(ARecValue: TJSValue): TJSValue;
    procedure DestructClose(ARecValue: TJSValue; ASuppress: Boolean);
    function GetPropertyValue(const AObject: TJSValue;
      const AName: UnicodeString): TJSValue;
    function GetCachedProperty(AProto: TJSFunctionProto;
      AConstIndex: Integer; const AObj: TJSValue): TJSValue;
    procedure SetPropertyValue(const AObject: TJSValue;
      const AName: UnicodeString; const AValue: TJSValue; AThrow: Boolean);
    function ToUint32(const N: Double): Cardinal;
    function ToInt32(const N: Double): LongInt;
    function StrictEquals(A, B: TJSValue): Boolean;
    function AbstractEquals(A, B: TJSValue): Boolean;
    function NumericFromPrimitive(AValue: TJSValue): TJSValue;
    function ToNumeric(AValue: TJSValue): TJSValue;
    procedure ThrowBigIntError(E: EJSBigIntError; ALine, AColumn: Integer);
    function BigIntBinaryValue(A, B: TJSValue; AOp: TJSBigIntBinaryOp;
      ALine, AColumn: Integer): TJSValue;
    function BigIntAddSmall(A: TJSValue; ADelta: Integer;
      ALine, AColumn: Integer): TJSValue;
    function CompareBigIntNumber(const ABig: UnicodeString;
      ANumber: Double): Integer;
    function AddValues(A, B: TJSValue): TJSValue;
    function ModuloValues(A, B: TJSValue): Double;
    function CompareOrdered(A, B: TJSValue): Integer;
    function TypeOfValue(AValue: TJSValue): UnicodeString;
    procedure RunFieldInitializer(AFunction: TJSFunction;
      const AThis: TJSValue);
    procedure ApplyFunctionNameValue(const AValue: TJSValue;
      const AKey: TJSValue; APrefix: Integer);
    procedure ExpandArgs(const AValue: TJSValue; AArgs: TJSValueList);
    function CreateScriptFrame(AFunction: TJSFunction; const AThis: TJSValue;
      AArgs: TJSValueList; ABase: Integer): TJSFrame;
    function CallFunction(AFunction: TJSFunction; const AThis: TJSValue;
      AArgs: TJSValueList; AConstructing: Boolean = False;
      const ANewTarget: TJSValue = nil): TJSValue;
    function ConstructFunction(AFunction: TJSFunction;
      AArgs: TJSValueList; const ANewTarget: TJSValue = nil): TJSValue;
    function MakeArguments(AArgs: TJSValueList; AFunction: TJSFunction;
      AEnv: TJSEnv; AProto: TJSFunctionProto): TJSArray;
    function CreateClosureValue(AProto: TJSFunctionProto; AConstIndex: Integer;
      AEnv: TJSEnv; AFrame: TJSFrame; const AThis: TJSValue): TJSFunction;
    function ArgumentsCalleeGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArgumentsCalleeSetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function RunFrame(AProto: TJSFunctionProto; AEnv: TJSEnv;
      const AThis: TJSValue; AFunction: TJSFunction = nil;
      const ANewTarget: TJSValue = nil;
      AArgs: TJSValueList = nil; AVarEnv: TJSEnv = nil;
      AThisBox: TJSThisBox = nil): TJSValue;
    function RunFrameCore(AFrame: TJSFrame;
      AStopAtGeneratorStart: Boolean): TJSValue;
    procedure SuspendFrame(AFrame: TJSFrame; AKind: TJSFrameSuspendKind;
      APC: Integer);
    procedure RestoreFrameStack(AFrame: TJSFrame);
    procedure EnsureGeneratorPrototype;
    procedure EnsureAsyncFunctionPrototype;
    function CreateAsyncFunctionFromSource(const AParams,
      ABody: UnicodeString): TJSValue;
    function AsyncFunctionConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function CreateGeneratorFromSource(const AParams,
      ABody: UnicodeString): TJSValue;
    function CreateGenerator(AFunction: TJSFunction; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function GeneratorFunctionConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ResumeGenerator(AGenerator: TJSGenerator;
      AKind: TJSGeneratorResumeKind; const AValue: TJSValue): TJSValue;
    function MakeGeneratorResult(const AValue: TJSValue;
      ADone: Boolean): TJSValue;
    function YieldStarStep(AFrame: TJSFrame;
      out AValue: TJSValue): TJSYieldStarResult;
    function GeneratorNext(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GeneratorReturn(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GeneratorThrow(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function GeneratorSelf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CreateAsyncCall(AFunction: TJSFunction; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    procedure ResumeAsync(AContext: TJSAsyncContext; const AValue: TJSValue;
      ARejected: Boolean);
    procedure SettleAsyncContext(AContext: TJSAsyncContext;
      const AValue: TJSValue; ARejected: Boolean);
    procedure StartAsyncAwait(AContext: TJSAsyncContext);
    function AsyncFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncRejected(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure EnsureAsyncFromSyncPrototype;
    function GetAsyncIterator(const AValue: TJSValue): TJSValue;
    function AsyncFromSyncNext(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncFromSyncReturn(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncFromSyncThrow(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncFromSyncSelf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncFromSyncValue(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncFromSyncReject(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function MakeSuppressedError(const AError,
      ASuppressed: TJSValue): TJSValue;
    function AsyncDisposeFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncDisposeRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncFromSyncCall(AIterator: TJSValue; const AMethod: UnicodeString;
      const AArg: TJSValue; out AResultPromise: TJSValue): TJSValue;
    procedure EnsureAsyncGeneratorPrototype;
    function CreateAsyncGeneratorFromSource(const AParams,
      ABody: UnicodeString): TJSValue;
    function AsyncGeneratorConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function CreateAsyncGenerator(AFunction: TJSFunction;
      const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function ResumeAsyncGenerator(AGenerator: TJSAsyncGenerator;
      AKind: TJSGeneratorResumeKind; const AValue: TJSValue): TJSValue;
    procedure ProcessAsyncGeneratorQueue(AGenerator: TJSAsyncGenerator);
    procedure StartAsyncGeneratorRequest(AGenerator: TJSAsyncGenerator;
      ARequest: TJSAsyncGeneratorRequest);
    procedure CompleteAsyncGeneratorRequest(ARequest: TJSAsyncGeneratorRequest);
    procedure ResumeAsyncGeneratorFrame(AGenerator: TJSAsyncGenerator);
    procedure StartAsyncGeneratorAwait(AGenerator: TJSAsyncGenerator);
    procedure SettleAsyncGeneratorResult(const APromise, AValue: TJSValue);
    procedure ResumeAsyncGeneratorAwait(AGenerator: TJSAsyncGenerator;
      const AValue: TJSValue; ARejected: Boolean);
    function AsyncIteratorAsyncDispose(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncGeneratorNext(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncGeneratorReturn(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncGeneratorThrow(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncGeneratorSelf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AsyncGeneratorFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncGeneratorRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function EvalInEnvEx(const ASource: UnicodeString; AEnv: TJSEnv;
      const ASourceName: UnicodeString; const AThis: TJSValue;
      AStrict: Boolean = False;
      APrivateProto: TJSFunctionProto = nil;
      AVarEnv: TJSEnv = nil;
      ALexicalFunction: TJSFunction = nil;
      ALexicalThisBox: TJSThisBox = nil;
      const ALexicalNewTarget: TJSValue = nil;
      AAllowSuperProperty: Boolean = False;
      AAllowSuperCall: Boolean = False): TJSValue;
    function EvalInEnv(const ASource: UnicodeString; AEnv: TJSEnv;
      const ASourceName: UnicodeString): TJSValue;
    function CompileDebugSource(const ASource, ASourceName: UnicodeString):
      TJSFunctionProto;
    function DebugActive: Boolean;
    procedure DebugStop(AReason: TJSDebugPauseReason;
      const ASource: UnicodeString; ALine, AColumn: Integer);
    function DebugConditionTrue(ABreakpoint: TJSDebugBreakpoint;
      AEnv: TJSEnv; const AThis: TJSValue): Boolean;
    procedure DebugCheckFunctionEntry(AProto: TJSFunctionProto;
      AFrame: TJSFrame);
    procedure DebugCheckInstruction(AProto: TJSFunctionProto;
      AFrame: TJSFrame; APC, ALine, AColumn: Integer);
    function DebugExceptionHasHandler: Boolean;
    procedure DebugExceptionStop(const AValue: TJSValue;
      ALine, AColumn: Integer);
    procedure DebugReturnStop(const AValue: TJSValue;
      const ASource: UnicodeString; ALine, AColumn: Integer);
    function DebugFrameAt(AIndex: Integer): TJSFrame;
    procedure MaybeCollect;
    function GetActiveFrameCount: Integer;
    function GetCanCollect: Boolean;
  public
    constructor Create(AHeap: TJSHeap; AGlobalEnv: TJSEnv;
      ADebugger: TJSDebugger = nil);
    destructor Destroy; override;
    function Execute(AProto: TJSFunctionProto; AEnv: TJSEnv;
      const AThis: TJSValue): TJSValue;
    function CreateModuleFunction(AProto: TJSFunctionProto; AConstIndex: Integer;
      AEnv: TJSEnv): TJSValue;
    function CallScript(AFunction: TJSFunction; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    function CallScriptFunction(AFunction: TJSFunction; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue; override;
    function ConstructScriptFunction(AFunction: TJSFunction;
      AArgs: TJSValueList): TJSValue; override;
    // Reflect.construct(target, args, newTarget): newTarget определяет
    // prototype и передаётся конструктору; не-конструктор — TypeError.
    // EN: Reflect.construct(target, args, newTarget): newTarget selects the
    // EN: prototype and is passed to the constructor; non-constructor is TypeError.
    function ConstructScriptFunctionEx(AFunction: TJSFunction;
      AArgs: TJSValueList; const ANewTarget: TJSValue): TJSValue; override;
    // Публичные обёртки iterator protocol для встроенных коллекций/Array.from.
    // EN: Public iterator-protocol wrappers for built-in collections/Array.from.
    // Создаёт JS-объект ошибки по сообщению вида "TypeError: ..." для
    // отклонения promise без активного EJSThrow.Value.
    // EN: Builds a JS error object from a "TypeError: ..." message for
    // EN: rejecting a promise when EJSThrow.Value is absent.
    function MakeErrorValue(const AMessage: AnsiString): TJSValue;
    function GetIteratorValue(const AValue: TJSValue): TJSValue;
    function GetAsyncIteratorValue(const AValue: TJSValue): TJSValue;
    function GetAsyncIteratorPrototype: TJSObject;
    function IteratorStepValue(const AIterator: TJSValue;
      out ADone: Boolean): TJSValue;
    // Вызывает iterator.return() и проверяет, что он вернул объект.
    // Исходное исключение при этом сохраняет вызывающий код.
    // EN: Calls iterator.return() and validates that it returned an object.
    // EN: The caller remains responsible for preserving the original exception.
    function IteratorCloseValue(const AIterator: TJSValue): TJSValue;
    function EvalInCurrentEnv(const ASource: UnicodeString): TJSValue;
    function EvalIndirect(const ASource: UnicodeString): TJSValue;
    function DirectEval(AArgs: TJSValueList): TJSValue;
    function CreateFunctionFromSource(const AParams, ABody: UnicodeString): TJSValue;
    procedure MarkRoots;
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
    function DebugFrameThis(AIndex: Integer): TJSValue;
    function DebugLocalCount(AIndex: Integer): Integer;
    function DebugLocalName(AIndex, AItem: Integer): UnicodeString;
    function DebugLocalValue(AIndex, AItem: Integer): TJSValue;
    function DebugLocalState(AIndex, AItem: Integer): TJSDebugVariableState;
    function DebugPrivateTarget(AFrame: TJSFrame;
      const AName: UnicodeString): UnicodeString;
    function DebugGetVariable(const AName: UnicodeString;
      AFrame: Integer): TJSValue;
    function DebugVariableState(const AName: UnicodeString;
      AFrame: Integer): TJSDebugVariableState;
    procedure DebugSetVariable(const AName: UnicodeString;
      const AValue: TJSValue; AFrame: Integer);
    function DebugEvaluate(const ASource: UnicodeString;
      AFrame: Integer): TJSValue;
    property Debugger: TJSDebugger read FDebugger;
    // Runtime-профилирование опкодов/сэмплов: per-VM, без глобального
    // состояния. ProfileSampleInterval=0 отключает callback, но счётчики
    // опкодов продолжают работать при ProfilingEnabled=True.
    // EN: Per-VM runtime opcode/sampling profiler; no global state.
    // ProfileSampleInterval=0 disables callbacks while counters still run.
    procedure SetProfilingEnabled(AValue: Boolean);
    procedure ResetProfile;
    function GetProfileTotal: Int64;
    function GetProfileOpcodeCount(AIndex: Integer): Int64;
    property ProfilingEnabled: Boolean read FProfileEnabled
      write SetProfilingEnabled;
    property ProfileSampleInterval: Integer read FProfileSampleInterval
      write FProfileSampleInterval;
    property ProfileSampleCount: Int64 read FProfileSamples;
    property OnProfileSample: TJSProfileSampleEvent read FOnProfileSample
      write FOnProfileSample;
    property AsyncHost: TJSAsyncHost read FAsyncHost write FAsyncHost;
    property OnDynamicImport: TJSImportEvent read FOnDynamicImport
      write FOnDynamicImport;
    property OnImportMeta: TJSImportMetaEvent read FOnImportMeta
      write FOnImportMeta;
    function CreateAsyncModuleEvaluation(AProto: TJSFunctionProto;
      AEnv: TJSEnv; const ACompletionPromise, ACompletionValue: TJSValue;
      AOwner: TObject; AOnSettled: TJSAsyncSettledEvent): TJSValue;
    property GlobalEnv: TJSEnv read FGlobalEnv;
    property CurrentEnv: TJSEnv read FCurrentEnv;
    property ActiveFrameCount: Integer read GetActiveFrameCount;
    property CanCollect: Boolean read GetCanCollect;
    property StepLimit: Int64 read FStepLimit write FStepLimit;
    property TimeLimitMs: Int64 read FTimeLimitMs write FTimeLimitMs;
    property ExecutionCancelled: Boolean read GetExecutionCancelled;
    procedure BeginExecutionBudget;
    procedure EndExecutionBudget;
    procedure RequestCancel;
    procedure ResetCancel;
    property ExceptionActive: Boolean read FExceptionActive write FExceptionActive;
  end;

implementation

type
  // Внутренний Reference для identifier: фиксирует environment record,
  // найденный при вычислении LHS, и имя. На стек VM не попадает в JS-код.
  // EN: Internal Reference for identifier: captures environment record found while evaluating LHS and
  // EN: name. It never appears on VM stack as JS code.
  TJSNameReference = class(TJSObject)
  public
    RefEnv: TJSEnv;
    RefBinding: TJSBinding;
    RefName: UnicodeString;
    RefNameId: Integer;
    RefVersion: Integer;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject; AEnv: TJSEnv;
      ABinding: TJSBinding; AVersion, ANameId: Integer;
      const AName: UnicodeString);
    function ReadValue(AStrict: Boolean): TJSValue;
    procedure WriteValue(AValue: TJSValue; AStrict: Boolean);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSForInIterator = class(TJSObject)
  public
    Names: TJSStringList;
    Source: TJSObject;
    Index: Integer;
    constructor Create(AHeap: TJSHeap);
    destructor Destroy; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Iterator record для деструктуризации: кэширует next-метод (GetIterator
  // читает его до вычисления целей) и хранит признак [[Done]], чтобы
  // корректно пропускать IteratorClose после исчерпания.
  // EN: Destructuring iterator record caching the next method (GetIterator
  // reads it before target evaluation) and tracking [[Done]] so IteratorClose
  // is skipped after exhaustion.
  TJSDestructIteratorRecord = class(TJSObject)
  public
    Iter: TJSValue;
    NextMethod: TJSValue;
    Done: Boolean;
    constructor Create(AHeap: TJSHeap; const AIter, ANext: TJSValue);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSArgumentSlot = class
  public
    Name: UnicodeString;
    NameId: Integer;
    Mapped: Boolean;
  end;

  TJSArgumentSlotList = class(TList)
  public
    function SlotAt(AIndex: Integer): TJSArgumentSlot;
    procedure AddSlot(ASlot: TJSArgumentSlot);
  end;

  // Экзотический arguments non-strict: индексы < mappedCount читают/пишут
  // binding параметра. Слот можно разорвать через delete или уменьшение length.
  // EN: Exotic non-strict arguments: indices < mappedCount read/write parameter binding. Slot can be
  // EN: detached via delete or length reduction.
  TJSArguments = class(TJSArray)
  private
    FEnv: TJSEnv;
    FProto: TJSFunctionProto;
    FSlots: TJSArgumentSlotList;
    function MappedSlotFor(AIndex: Int64): TJSArgumentSlot;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject; AEnv: TJSEnv;
      AProto: TJSFunctionProto; AMappedCount: Integer);
    destructor Destroy; override;
    function Get(const AName: UnicodeString): TJSValue; override;
    function GetIndex(AIndex: Int64): TJSValue; override;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); override;
    procedure PutIndex(AIndex: Int64; AValue: TJSValue;
      AThrow: Boolean); override;
    function DeleteProperty(const AName: UnicodeString;
      AThrow: Boolean): Boolean; override;
    procedure SetLengthValue(const AValue: TJSValue;
      AThrow: Boolean = True); override;
    procedure PropertyDefined(const AName: UnicodeString;
      const AValue: TJSValue; AIsAccessor: Boolean); override;
    function VisiblePrototype: TJSObject; override;
    function IsArrayObject: Boolean; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

function TJSArgumentSlotList.SlotAt(AIndex: Integer): TJSArgumentSlot;
begin
  Result := TJSArgumentSlot(Items[AIndex]);
end;

procedure TJSArgumentSlotList.AddSlot(ASlot: TJSArgumentSlot);
begin
  inherited Add(Pointer(ASlot));
end;

constructor TJSArguments.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AEnv: TJSEnv; AProto: TJSFunctionProto; AMappedCount: Integer);
var
  I, J: Integer;
  Slot: TJSArgumentSlot;
begin
  inherited Create(AHeap, APrototype, 'Arguments');
  FObjFlags := (FObjFlags and not jofIsArray) or jofIsArguments;
  DisableDenseStorage;
  FEnv := AEnv;
  // length — обычное собственное data-свойство arguments (W:true, E:false, C:true).
// EN: length is an ordinary own data property of arguments (W:true, E:false, C:true).
  DefineDataProperty('length', AHeap.NewNumber(0), True, False, True);
  DefineDataProperty(AHeap.SymbolIterator.StringValue,
    AHeap.NewNativeFunction('', 0, @AHeap.ArrayIteratorMethod, nil),
    True, False, True);
  FProto := AProto;
  if FProto <> nil then
    FProto.AddRef;
  FSlots := TJSArgumentSlotList.Create;
  if AMappedCount > AProto.ParamNames.Count then
    AMappedCount := AProto.ParamNames.Count;
  for I := 0 to AMappedCount - 1 do
  begin
    Slot := TJSArgumentSlot.Create;
    Slot.Name := AProto.ParamNames.NameAt(I);
    Slot.NameId := AProto.ParamNameIdAt(I);
    // При дублирующихся параметрах отображение имеет только последнее
    // вхождение имени.
    // EN: For duplicate parameters mapping keeps only the last occurrence of the name.
    Slot.Mapped := True;
    for J := I + 1 to AProto.ParamNames.Count - 1 do
      if AProto.ParamNames.NameAt(J) = Slot.Name then
      begin
        Slot.Mapped := False;
        Break;
      end;
    FSlots.AddSlot(Slot);
  end;
end;

destructor TJSArguments.Destroy;
var
  I: Integer;
begin
  for I := 0 to FSlots.Count - 1 do
    FSlots.SlotAt(I).Free;
  FSlots.Free;
  if FProto <> nil then
    FProto.Release;
  inherited Destroy;
end;

function TJSArguments.MappedSlotFor(AIndex: Int64): TJSArgumentSlot;
begin
  if (AIndex >= 0) and (AIndex < FSlots.Count) and
    FSlots.SlotAt(Integer(AIndex)).Mapped then
    Result := FSlots.SlotAt(Integer(AIndex))
  else
    Result := nil;
end;

function TJSArguments.Get(const AName: UnicodeString): TJSValue;
var
  Index: Int64;
  Slot: TJSArgumentSlot;
  P: TJSProperty;
begin
  if AName = 'length' then
  begin
    P := GetOwnProperty('length');
    if P <> nil then
    begin
      if P.Kind = jpkData then
        Exit(P.Value);
      if P.Getter is TJSFunction then
        Exit(TJSFunction(P.Getter).Call(Self, nil));
      Exit(Heap.Undefined);
    end;
    if Prototype <> nil then
      Exit(Prototype.Get(AName));
    Exit(Heap.Undefined);
  end;
  if JSArrayIndex(AName, Index) then
  begin
    Slot := MappedSlotFor(Index);
    if Slot <> nil then
    begin
      try
        Exit(FEnv.GetBindingValueId(Slot.NameId, False));
      except
        on EJSThrow do
          ;
      end;
    end;
  end;
  Result := inherited Get(AName);
end;

function TJSArguments.GetIndex(AIndex: Int64): TJSValue;
begin
  Result := Get(UnicodeString(IntToStr(AIndex)));
end;

procedure TJSArguments.PutIndex(AIndex: Int64; AValue: TJSValue;
  AThrow: Boolean);
begin
  Put(UnicodeString(IntToStr(AIndex)), AValue, AThrow);
end;

// Запись в mapped-индекс сначала обновляет свойство (проверка writable), затем
// binding параметра; так замороженный arguments не меняет параметр.
// EN: Write to mapped index updates property first (writable check), then parameter binding; so
// EN: frozen arguments does not change parameter.
procedure TJSArguments.Put(const AName: UnicodeString; AValue: TJSValue;
  AThrow: Boolean);
var
  Index: Int64;
  Slot: TJSArgumentSlot;
  P: TJSProperty;
begin
  if AName = 'length' then
  begin
    P := GetOwnProperty('length');
    if P = nil then
    begin
      DefineDataProperty('length', AValue, True, False, True);
      Exit;
    end;
    if P.Kind = jpkAccessor then
      inherited Put(AName, AValue, AThrow)
    else if not P.Writable then
    begin
      if AThrow then
        raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
    end
    else
      P.Value := AValue;
    Exit;
  end;
  if JSArrayIndex(AName, Index) then
  begin
    Slot := MappedSlotFor(Index);
    P := GetOwnProperty(AName);
    if P = nil then
    begin
      // Собственный index создаётся напрямую: сеттер/Object.prototype[0]
      // не должен участвовать в инициализации arguments.
      // EN: Own index is created directly: setter/Object.prototype[0] must not participate in arguments
      // EN: initialization.
      DefineDataProperty(AName, AValue, True, True, True);
      if Index >= LengthValue then
        SetLengthValue(Heap.NewNumber(Index + 1));
      if Slot <> nil then
        FEnv.SetMutableBindingId(Slot.NameId, AValue, False);
      Exit;
    end;
    if Slot <> nil then
    begin
      if P.Kind = jpkAccessor then
      begin
        inherited Put(AName, AValue, AThrow);
        Exit;
      end;
      if (P.Kind = jpkData) and (not P.Writable) then
      begin
        if AThrow then
          raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
        Exit;
      end;
      inherited Put(AName, AValue, AThrow);
      FEnv.SetMutableBindingId(Slot.NameId, AValue, False);
      Exit;
    end;
  end;
  inherited Put(AName, AValue, AThrow);
end;

// delete удаляет свойство и разрывает mapping только при успешном удалении.
// EN: delete removes property and breaks mapping only on successful deletion.
function TJSArguments.DeleteProperty(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
var
  Index: Int64;
  Slot: TJSArgumentSlot;
begin
  if AName = 'length' then
  begin
    if GetOwnProperty('length') = nil then
      Exit(True);
    Properties.Delete('length');
    Exit(True);
  end;
  if JSArrayIndex(AName, Index) then
  begin
    Slot := MappedSlotFor(Index);
    if Slot <> nil then
    begin
      Result := inherited DeleteProperty(AName, AThrow);
      if Result then
        Slot.Mapped := False;
      Exit;
    end;
  end;
  Result := inherited DeleteProperty(AName, AThrow);
end;

procedure TJSArguments.SetLengthValue(const AValue: TJSValue;
  AThrow: Boolean);
var
  I: Integer;
  P: TJSProperty;
  OldLen: Int64;
begin
  OldLen := LengthValue;
  try
    inherited SetLengthValue(AValue, AThrow);
  finally
    P := GetOwnProperty('length');
    if P <> nil then
      P.Value := Heap.NewNumber(LengthValue);
    // Mapping рвётся только при сокращении, не при росте during создания.
// EN: Mapping is broken only on shrink, not on growth during creation.
    if LengthValue < OldLen then
      for I := 0 to FSlots.Count - 1 do
        if I >= LengthValue then
          FSlots.SlotAt(I).Mapped := False;
  end;
end;

// Object.defineProperty на mapped-индексе: data-value обновляет параметр,
// accessor-дескриптор разрывает mapping.
// EN: Object.defineProperty on mapped index: data value updates parameter, accessor descriptor breaks
// EN: mapping.
procedure TJSArguments.PropertyDefined(const AName: UnicodeString;
  const AValue: TJSValue; AIsAccessor: Boolean);
var
  Index: Int64;
  Slot: TJSArgumentSlot;
  P: TJSProperty;
begin
  if not JSArrayIndex(AName, Index) then
    Exit;
  Slot := MappedSlotFor(Index);
  if Slot = nil then
    Exit;
  if AIsAccessor then
    Slot.Mapped := False
  else
  begin
    if AValue <> nil then
      FEnv.SetMutableBindingId(Slot.NameId, AValue, False);
    // ES5 10.6: определение writable:false разрывает parameter map.
// EN: ES5 10.6: defining writable:false breaks parameter map.
    P := GetOwnProperty(AName);
    if (P <> nil) and (P.Kind = jpkData) and (not P.Writable) then
      Slot.Mapped := False;
  end;
end;

function TJSArguments.VisiblePrototype: TJSObject;
begin
  Result := Heap.ObjectPrototype;
end;

function TJSArguments.IsArrayObject: Boolean;
begin
  Result := False;
end;

procedure TJSArguments.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if FEnv <> nil then
    AHeap.MarkEnv(FEnv);
end;

constructor TJSNameReference.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AEnv: TJSEnv; ABinding: TJSBinding; AVersion, ANameId: Integer;
  const AName: UnicodeString);
begin
  inherited Create(AHeap, APrototype, 'Reference');
  RefEnv := AEnv;
  RefBinding := ABinding;
  RefName := AName;
  RefNameId := ANameId;
  RefVersion := AVersion;
end;

// Пока версия окружения не менялась, найденный binding можно использовать
// повторно. Add/delete увеличивает версию, поэтому stale-указатель не читается.
// EN: While environment version is unchanged, found binding can be reused. Add/delete increments
// EN: version, so stale pointer is not read.
function TJSNameReference.ReadValue(AStrict: Boolean): TJSValue;
var
  B: TJSBinding;
begin
  if RefBinding = nil then
    Exit(RefEnv.GetResolvedBindingValueId(RefNameId, AStrict));
  if RefEnv.Version <> RefVersion then
    Exit(RefEnv.GetResolvedBindingValueId(RefNameId, AStrict));
  B := RefBinding.Deref;
  if not B.Initialized then
    raise EJSThrow.Create('ReferenceError: ' + AnsiString(RefName) +
      ' is not defined', nil, 0, 0);
  Result := B.Value;
end;

procedure TJSNameReference.WriteValue(AValue: TJSValue; AStrict: Boolean);
var
  B: TJSBinding;
begin
  if RefBinding = nil then
  begin
    RefEnv.SetResolvedBindingId(RefNameId, AValue, AStrict);
    Exit;
  end;
  if RefBinding.AliasBinding <> nil then
    raise EJSThrow.Create('TypeError: assignment to import binding', nil, 0, 0);
  if RefEnv.Version <> RefVersion then
  begin
    RefEnv.SetResolvedBindingId(RefNameId, AValue, AStrict);
    Exit;
  end;
  B := RefBinding.Deref;
  if not B.Initialized then
    raise EJSThrow.Create('ReferenceError: cannot access ' + AnsiString(RefName) +
      ' before initialization', nil, 0, 0);
  if not B.Mutable then
  begin
    if (not AStrict) and B.SloppySilent then
      Exit;
    raise EJSThrow.Create('TypeError: assignment to constant binding', nil, 0, 0);
  end;
  B.Value := AValue;
end;

procedure TJSNameReference.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if RefEnv <> nil then
    AHeap.MarkEnv(RefEnv);
end;

constructor TJSForInIterator.Create(AHeap: TJSHeap);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'ForInIterator');
  Names := TJSStringList.Create;
  Source := nil;
  Index := 0;
end;

destructor TJSForInIterator.Destroy;
var
  I: Integer;
begin
  for I := 0 to Names.Count - 1 do
    TJSStringEntry(Names.Items[I]).Free;
  Names.Free;
  inherited Destroy;
end;

procedure TJSForInIterator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
end;

constructor TJSDestructIteratorRecord.Create(AHeap: TJSHeap;
  const AIter, ANext: TJSValue);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'DestructIteratorRecord');
  Iter := AIter;
  NextMethod := ANext;
  Done := False;
end;

procedure TJSDestructIteratorRecord.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Iter <> nil then
    AHeap.MarkValue(Iter);
  if NextMethod <> nil then
    AHeap.MarkValue(NextMethod);
end;

procedure CollectForInNames(AObject: TJSObject; ANames: TJSStringList);
var
  I: Integer;
  P: TJSProperty;
  O: TJSObject;
  Seen: TJSStringList;
begin
  Seen := TJSStringList.Create;
  try
    O := AObject;
    while O <> nil do
    begin
      for I := 0 to O.Properties.Count - 1 do
      begin
        P := O.Properties.PropAt(I);
        // Неперечислимое собственное свойство всё равно затеняет
        // одноимённое свойство прототипа.
        // EN: Non-enumerable own property still shadows same-named prototype property.
        if (not JSIsSymbolKey(P.Name)) and (not Seen.HasName(P.Name)) then
        begin
          Seen.AddName(P.Name);
          if P.Enumerable then
            ANames.AddName(P.Name);
        end;
      end;
      O := O.GetPrototypeForTraversal;
    end;
  finally
    for I := 0 to Seen.Count - 1 do
      TJSStringEntry(Seen.Items[I]).Free;
    Seen.Free;
  end;
end;

// Brand-ключ выводится из storage-ключа `$p<id>$#name`; prefix не содержит
// '#', поэтому первый '#' отделяет private-часть.
// EN: Brand key is derived from storage key `$p<id>$#name`; prefix has no '#', so first '#' separates
// EN: private part.
function PrivateBrandName(const AName: UnicodeString): UnicodeString;
var
  P: Integer;
begin
  P := Pos('#', AName);
  if P > 0 then
    Result := Copy(AName, 1, P - 1) + '#brand'
  else
    Result := AName + '#brand';
end;

// Выбирает самый внутренний обработчик, содержащий APC. Порядок добавления
// не подходит: внешний catch добавляется после вложенного finally, но не
// должен перехватывать исключение раньше него.
// EN: Selects innermost handler containing APC. Add order is not suitable: outer catch is added after
// EN: nested finally but must not catch exception before it.
function FindHandler(AProto: TJSFunctionProto; APC: Integer): TJSHandler;
var
  I: Integer;
  H: TJSHandler;
begin
  Result := nil;
  for I := 0 to AProto.Handlers.Count - 1 do
  begin
    H := AProto.Handlers.HandlerAt(I);
    if (APC >= H.TryStart) and (APC < H.TryEnd) and
      ((Result = nil) or (H.TryStart > Result.TryStart)) then
      Result := H;
  end;
end;

// Фрейм удерживает прототип refcount-ом и перечисляет всё, что нужно GC
// на время выполнения функции.
// EN: Frame holds prototype by refcount and enumerates everything GC needs during function execution.
constructor TJSFrame.Create(AProto: TJSFunctionProto; AFunction: TJSFunction;
  AEnv: TJSEnv; const AThis, ANewTarget: TJSValue; ABase: Integer;
  AArgs: TJSValueList);
var
  I: Integer;
begin
  inherited Create;
  Proto := AProto;
  FunctionValue := AFunction;
  if Proto <> nil then
    Proto.AddRef;
  Env := AEnv;
  VarEnv := AEnv;
  ThisValue := AThis;
  ThisBox := nil;
  NewTarget := ANewTarget;
  Arguments := nil;
  if ((AArgs <> nil) and (AArgs.Count > 0)) or
    ((Proto <> nil) and (not Proto.UseLocalSlots)) then
  begin
    Arguments := TJSValueList.Create;
    if AArgs <> nil then
      for I := 0 to AArgs.Count - 1 do
        Arguments.AddValue(AArgs.ValueAt(I));
  end;
  if (Proto <> nil) and Proto.UseLocalSlots then
  begin
    Slots := TJSValueList.Create;
    Slots.Count := Proto.SlotNames.Count;
    for I := 0 to Proto.ParamNames.Count - 1 do
      if (AArgs <> nil) and (I < AArgs.Count) then
        Slots.SetValueAt(I, AArgs.ValueAt(I));
  end
  else
    Slots := nil;
  FieldsInitialized := False;
  Base := ABase;
  PC := 0;
  LastDebugPC := -1;
  LastDebugLine := -1;
  EnvStack := nil;
  TryDepths := nil;
  Completion := nil;
  CompletionCurrent := False;
  SuspendKind := fskNone;
  SuspendPC := -1;
  SuspendNextPC := -1;
  YieldPC := -1;
  ResumeKind := grkNext;
  ResumeValue := nil;
  SuspendValue := nil;
  SuspendIsResult := False;
  ReturnResume := False;
  Suspended := False;
  EntryChecked := False;
  SuspendedStack := nil;
  YieldStarIterator := nil;
  YieldStarNext := nil;
  AsyncYieldStarAwaiting := False;
  AsyncYieldStarKind := grkNext;
  AsyncYieldStarReturnPC := -1;
  AsyncContext := nil;
  GeneratorObject := nil;
end;

// Переиспользует существующий TJSFrame из пула: меняет Proto с AddRef/Release,
// очищает списки без их освобождения и сбрасывает состояние кадра.
// EN: Reuses an existing TJSFrame from the pool: swaps Proto with
// AddRef/Release, clears lists without freeing them, and resets frame state.
procedure TJSFrame.Reset(AProto: TJSFunctionProto; AFunction: TJSFunction;
  AEnv: TJSEnv; const AThis, ANewTarget: TJSValue; ABase: Integer;
  AArgs: TJSValueList);
var
  I: Integer;
begin
  if Proto <> AProto then
  begin
    if AProto <> nil then
      AProto.AddRef;
    if Proto <> nil then
      Proto.Release;
    Proto := AProto;
  end;
  FunctionValue := AFunction;
  Env := AEnv;
  VarEnv := AEnv;
  ThisValue := AThis;
  ThisBox := nil;
  NewTarget := ANewTarget;
  if Arguments <> nil then
    Arguments.Clear
  else if ((AArgs <> nil) and (AArgs.Count > 0)) or
    ((Proto <> nil) and (not Proto.UseLocalSlots)) then
    Arguments := TJSValueList.Create;
  if (Arguments <> nil) and (AArgs <> nil) then
    for I := 0 to AArgs.Count - 1 do
      Arguments.AddValue(AArgs.ValueAt(I));
  if (Proto <> nil) and Proto.UseLocalSlots then
  begin
    if Slots = nil then
      Slots := TJSValueList.Create;
    Slots.Count := Proto.SlotNames.Count;
    for I := 0 to Proto.ParamNames.Count - 1 do
      if (AArgs <> nil) and (I < AArgs.Count) then
        Slots.SetValueAt(I, AArgs.ValueAt(I));
  end
  else if Slots <> nil then
    Slots.Clear;
  FieldsInitialized := False;
  Base := ABase;
  PC := 0;
  LastDebugPC := -1;
  LastDebugLine := -1;
  if EnvStack <> nil then
    EnvStack.Clear;
  if TryDepths <> nil then
    TryDepths.Clear;
  Completion := nil;
  CompletionCurrent := False;
  SuspendKind := fskNone;
  SuspendPC := -1;
  SuspendNextPC := -1;
  YieldPC := -1;
  ResumeKind := grkNext;
  ResumeValue := nil;
  SuspendValue := nil;
  SuspendIsResult := False;
  ReturnResume := False;
  Suspended := False;
  EntryChecked := False;
  if SuspendedStack <> nil then
    SuspendedStack.Clear;
  YieldStarIterator := nil;
  YieldStarNext := nil;
  AsyncYieldStarAwaiting := False;
  AsyncYieldStarKind := grkNext;
  AsyncYieldStarReturnPC := -1;
  AsyncContext := nil;
  GeneratorObject := nil;
end;

destructor TJSFrame.Destroy;
begin
  Arguments.Free;
  Slots.Free;
  EnvStack.Free;
  TryDepths.Free;
  SuspendedStack.Free;
  if Proto <> nil then
    Proto.Release;
  inherited Destroy;
end;

// Корни кадра: одинаково нужны активному кадру и кадру, приостановленному
// внутри объекта-генератора.
// EN: Frame roots: needed equally by an active frame and a frame suspended in
// a generator object.
procedure TJSFrame.Trace(AHeap: TJSHeap);
var
  I: Integer;
begin
  AHeap.MarkValue(ThisValue);
  if NewTarget <> nil then
    AHeap.MarkValue(NewTarget);
  if Arguments <> nil then
    for I := 0 to Arguments.Count - 1 do
      AHeap.MarkValue(Arguments.ValueAt(I));
  if Slots <> nil then
    for I := 0 to Slots.Count - 1 do
      if Slots.ValueAt(I) <> nil then
        AHeap.MarkValue(Slots.ValueAt(I));
  if FunctionValue <> nil then
    AHeap.MarkValue(FunctionValue);
  if Completion <> nil then
    AHeap.MarkValue(Completion);
  if ResumeValue <> nil then
    AHeap.MarkValue(ResumeValue);
  if SuspendValue <> nil then
    AHeap.MarkValue(SuspendValue);
  if YieldStarIterator <> nil then
    AHeap.MarkValue(YieldStarIterator);
  if YieldStarNext <> nil then
    AHeap.MarkValue(YieldStarNext);
  if AsyncContext <> nil then
    AHeap.MarkValue(AsyncContext);
  if GeneratorObject <> nil then
    AHeap.MarkValue(GeneratorObject);
  if SuspendedStack <> nil then
    for I := 0 to SuspendedStack.Count - 1 do
      AHeap.MarkValue(SuspendedStack.ValueAt(I));
  AHeap.MarkEnv(Env);
  if VarEnv <> nil then
    AHeap.MarkEnv(VarEnv);
  if ThisBox <> nil then
    AHeap.MarkValue(ThisBox);
  if EnvStack <> nil then
    for I := 0 to EnvStack.Count - 1 do
      AHeap.MarkEnv(EnvStack.EnvAt(I));
  if Proto <> nil then
    Proto.Trace(AHeap);
end;

function TJSTryDepthList.DepthAt(AIndex: Integer): Integer;
begin
  if (AIndex < 0) or (AIndex >= Count) then
    Result := 0
  else
    Result := PtrInt(Items[AIndex]);
end;

procedure TJSTryDepthList.SetDepth(AIndex, ADepth: Integer);
begin
  while Count <= AIndex do
    inherited Add(nil);
  Items[AIndex] := Pointer(PtrInt(ADepth));
end;

function TJSValueStack.Length: Integer; inline;
begin
  Result := FUsed;
end;

function TJSValueStack.ValueAt(AIndex: Integer): TJSValue; inline;
begin
  Result := TJSValue(FData^[AIndex]);
end;

procedure TJSValueStack.SetValueAt(AIndex: Integer; AValue: TJSValue); inline;
begin
  FData^[AIndex] := Pointer(AValue);
end;

function TJSValueStack.LastValue: TJSValue; inline;
begin
  if FUsed = 0 then
    Result := nil
  else
    Result := TJSValue(FData^[FUsed - 1]);
end;

procedure TJSValueStack.PushValue(AValue: TJSValue);
var
  NewCapacity: Integer;
begin
  if FUsed >= Capacity then
  begin
    NewCapacity := Capacity;
    if NewCapacity < 32 then
      NewCapacity := 32
    else
      Inc(NewCapacity, NewCapacity shr 1);
    Capacity := NewCapacity;
    FData := List;
  end;
  FData^[FUsed] := Pointer(AValue);
  Inc(FUsed);
end;

function TJSValueStack.PopValue: TJSValue; inline;
begin
  if FUsed = 0 then
    Exit(nil);
  Dec(FUsed);
  Result := TJSValue(FData^[FUsed]);
  FData^[FUsed] := nil;
end;

procedure TJSValueStack.Truncate(ANewLength: Integer); inline;
begin
  if ANewLength < 0 then
    ANewLength := 0;
  while FUsed > ANewLength do
  begin
    Dec(FUsed);
    FData^[FUsed] := nil;
  end;
end;

function TJSFrameList.FrameAt(AIndex: Integer): TJSFrame;
begin
  Result := TJSFrame(Items[AIndex]);
end;

function TJSFrameList.LastFrame: TJSFrame;
begin
  if Count = 0 then
    Exit(nil);
  Result := FrameAt(Count - 1);
end;

procedure TJSFrameList.AddFrame(AFrame: TJSFrame);
begin
  inherited Add(Pointer(AFrame));
end;

procedure TJSFrameList.RemoveLast;
begin
  if Count > 0 then
    Delete(Count - 1);
end;

procedure TJSFrameList.RemoveFrame(AFrame: TJSFrame);
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
    if Items[I] = Pointer(AFrame) then
    begin
      Delete(I);
      Exit;
    end;
end;

constructor TJSGenerator.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AFrame: TJSFrame);
begin
  inherited Create(AHeap, APrototype, 'Generator');
  Frame := AFrame;
  State := gsSuspendedStart;
end;

destructor TJSGenerator.Destroy;
begin
  Frame.Free;
  inherited Destroy;
end;

procedure TJSGenerator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Frame <> nil then
    Frame.Trace(AHeap);
end;

constructor TJSAsyncContext.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AFrame: TJSFrame; const APromise: TJSValue; AVM: TJSVM);
begin
  inherited Create(AHeap, APrototype, 'AsyncContext');
  Frame := AFrame;
  Promise := APromise;
  AwaitPromise := nil;
  CompletionValue := nil;
  HasCompletionValue := False;
  VM := AVM;
  Running := False;
  Owner := nil;
  OnSettled := nil;
end;

destructor TJSAsyncContext.Destroy;
begin
  Frame.Free;
  inherited Destroy;
end;

procedure TJSAsyncContext.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Frame <> nil then
    Frame.Trace(AHeap);
  if Promise <> nil then
    AHeap.MarkValue(Promise);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
  if CompletionValue <> nil then
    AHeap.MarkValue(CompletionValue);
end;

constructor TJSAsyncGeneratorRequest.Create(AKind: TJSGeneratorResumeKind;
  const AValue, APromise: TJSValue);
begin
  inherited Create;
  Kind := AKind;
  Value := AValue;
  Promise := APromise;
end;

function TJSAsyncGeneratorRequestList.RequestAt(AIndex: Integer):
  TJSAsyncGeneratorRequest;
begin
  Result := TJSAsyncGeneratorRequest(Items[AIndex]);
end;

procedure TJSAsyncGeneratorRequestList.AddRequest(
  ARequest: TJSAsyncGeneratorRequest);
begin
  inherited Add(Pointer(ARequest));
end;

procedure TJSAsyncGeneratorRequestList.RemoveFirst;
begin
  if Count > 0 then
    Delete(0);
end;

constructor TJSAsyncGenerator.Create(AHeap: TJSHeap;
  APrototype: TJSObject; AFrame: TJSFrame; AVM: TJSVM);
begin
  inherited Create(AHeap, APrototype, 'AsyncGenerator');
  Frame := AFrame;
  State := gsSuspendedStart;
  PendingPromise := nil;
  AwaitPromise := nil;
  Requests := TJSAsyncGeneratorRequestList.Create;
  Processing := False;
  VM := AVM;
end;

destructor TJSAsyncGenerator.Destroy;
var
  I: Integer;
begin
  for I := 0 to Requests.Count - 1 do
    Requests.RequestAt(I).Free;
  Requests.Free;
  Frame.Free;
  inherited Destroy;
end;

procedure TJSAsyncGenerator.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
  R: TJSAsyncGeneratorRequest;
begin
  inherited TraceChildren(AHeap);
  if Frame <> nil then
    Frame.Trace(AHeap);
  if PendingPromise <> nil then
    AHeap.MarkValue(PendingPromise);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
  for I := 0 to Requests.Count - 1 do
  begin
    R := Requests.RequestAt(I);
    if R.Value <> nil then
      AHeap.MarkValue(R.Value);
    if R.Promise <> nil then
      AHeap.MarkValue(R.Promise);
  end;
end;

constructor TJSAsyncFromSyncIterator.Create(AHeap: TJSHeap;
  APrototype: TJSObject; const ASource: TJSValue);
begin
  inherited Create(AHeap, APrototype, 'AsyncFromSyncIterator');
  Source := ASource;
end;

procedure TJSAsyncFromSyncIterator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
end;

constructor TJSAsyncFromSyncState.Create(AHeap: TJSHeap;
  APrototype: TJSObject; const AResultPromise: TJSValue; ADone: Boolean);
begin
  inherited Create(AHeap, APrototype, 'AsyncFromSyncState');
  ResultPromise := AResultPromise;
  AwaitPromise := nil;
  Done := ADone;
end;

procedure TJSAsyncFromSyncState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
end;

constructor TJSAsyncDisposeState.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const AResultPromise, APendingError: TJSValue);
begin
  inherited Create(AHeap, APrototype, 'AsyncDisposeState');
  ResultPromise := AResultPromise;
  PendingError := APendingError;
  AwaitPromise := nil;
end;

procedure TJSAsyncDisposeState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if PendingError <> nil then
    AHeap.MarkValue(PendingError);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
end;

constructor TJSVM.Create(AHeap: TJSHeap; AGlobalEnv: TJSEnv;
  ADebugger: TJSDebugger);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobalEnv := AGlobalEnv;
  FCurrentEnv := AGlobalEnv;
  FCurrentVarEnv := AGlobalEnv;
  FStack := TJSValueStack.Create;
  FFrames := TJSFrameList.Create;
  FGeneratorPrototype := nil;
  FGeneratorFunctionPrototype := nil;
  FGeneratorFunction := nil;
  FAsyncFunctionPrototype := nil;
  FAsyncFunction := nil;
  FAsyncFromSyncIteratorPrototype := nil;
  FAsyncIteratorPrototype := nil;
  FAsyncGeneratorPrototype := nil;
  FAsyncGeneratorFunctionPrototype := nil;
  FAsyncGeneratorFunction := nil;
  FAsyncHost := nil;
  FOnDynamicImport := nil;
  FOnImportMeta := nil;
  FTailFrame := nil;
  FArgsPool := TList.Create;
  FFreeFrames := TList.Create;
  FHelperCounter := 0;
  FExceptionActive := False;
  FDebugger := ADebugger;
  FDebugSuppress := 0;
  FDebugSkipPC := -1;
  FDebugSkipDepth := -1;
  FBudgetDepth := 0;
  FStepLimit := 0;
  FTimeLimitMs := 0;
  FStepCount := 0;
  FDeadlineTick := 0;
  InterlockedExchange(FCancelRequested, 0);
  FBudgetActive := False;
  FProfileEnabled := False;
  FProfileTotalCount := 0;
  FillChar(FProfileOpCount, SizeOf(FProfileOpCount), 0);
  FProfileSampleInterval := 0;
  FProfileSampleCounter := 0;
  FProfileSamples := 0;
  FOnProfileSample := nil;
  {$IFDEF JS_OP_PROFILE}
  FillChar(FOpProfile, SizeOf(FOpProfile), 0);
  FillChar(FPairProfile, SizeOf(FPairProfile), 0);
  FProfileTotal := 0;
  FProfileLastOp := -1;
  FProfileLastProto := nil;
  FProfileExpectedPC := -1;
  FProfileDepth := -1;
  {$ENDIF}
end;

destructor TJSVM.Destroy;
var
  F: TJSFrame;
  I: Integer;
begin
  {$IFDEF JS_OP_PROFILE}
  DumpOpProfile;
  {$ENDIF}
  while FFrames.Count > 0 do
  begin
    F := FFrames.LastFrame;
    FFrames.RemoveLast;
    F.Free;
  end;
  FFrames.Free;
  FStack.Free;
  if FArgsPool <> nil then
  begin
    for I := 0 to FArgsPool.Count - 1 do
      TJSValueList(FArgsPool[I]).Free;
    FArgsPool.Free;
  end;
  if FFreeFrames <> nil then
  begin
    for I := 0 to FFreeFrames.Count - 1 do
      TJSFrame(FFreeFrames[I]).Free;
    FFreeFrames.Free;
  end;
  inherited Destroy;
end;

{$IFDEF JS_OP_PROFILE}
procedure TJSVM.DumpOpProfile;
var
  I, J: Integer;
begin
  Writeln(ErrOutput, 'OPPROF_TOTAL ', FProfileTotal);
  for I := 0 to High(FOpProfile) do
    if FOpProfile[I] > 0 then
      Writeln(ErrOutput, 'OPPROF_OP ', JSOpName(TJSOPCode(I)), ' ',
        FOpProfile[I]);
  for I := 0 to High(FOpProfile) do
    if FOpProfile[I] > 0 then
      for J := 0 to High(FPairProfile[I]) do
        if FPairProfile[I, J] > 0 then
          Writeln(ErrOutput, 'OPPROF_PAIR ', JSOpName(TJSOPCode(I)), ' ',
            JSOpName(TJSOPCode(J)), ' ', FPairProfile[I, J]);
end;
{$ENDIF}

procedure TJSVM.SetProfilingEnabled(AValue: Boolean);
begin
  if AValue and (not FProfileEnabled) then
    FProfileSampleCounter := 0;
  FProfileEnabled := AValue;
end;

procedure TJSVM.ResetProfile;
begin
  FillChar(FProfileOpCount, SizeOf(FProfileOpCount), 0);
  FProfileTotalCount := 0;
  FProfileSampleCounter := 0;
  FProfileSamples := 0;
end;

function TJSVM.GetProfileTotal: Int64;
begin
  Result := FProfileTotalCount;
end;

function TJSVM.GetProfileOpcodeCount(AIndex: Integer): Int64;
begin
  if (AIndex < 0) or (AIndex > High(FProfileOpCount)) then
    Result := 0
  else
    Result := FProfileOpCount[AIndex];
end;

// Top-level запуск начинает новый бюджет; вложенные вызовы/eval делят его.
// EN: Top-level run starts a new budget; nested calls/eval share it.
procedure TJSVM.BeginExecutionBudget;
begin
  Inc(FBudgetDepth);
  if FBudgetDepth = 1 then
  begin
    FStepCount := 0;
    if FTimeLimitMs > 0 then
      FDeadlineTick := GetTickCount64 + QWord(FTimeLimitMs)
    else
      FDeadlineTick := 0;
    FBudgetActive := (FStepLimit > 0) or (FTimeLimitMs > 0);
  end;
end;

procedure TJSVM.EndExecutionBudget;
begin
  if FBudgetDepth > 0 then
    Dec(FBudgetDepth);
  if FBudgetDepth = 0 then
    FBudgetActive := False;
end;

function TJSVM.GetExecutionCancelled: Boolean;
begin
  Result := FCancelRequested <> 0;
end;

// Атомарная установка/сброс флага отмены: host-поток может вызвать
// RequestCancel, пока VM-поток исполняет байт-код.
// EN: Atomic cancel flag set/reset; host thread may call RequestCancel while
// the VM thread executes bytecode.
procedure TJSVM.RequestCancel;
begin
  InterlockedExchange(FCancelRequested, 1);
end;

procedure TJSVM.ResetCancel;
begin
  InterlockedExchange(FCancelRequested, 0);
end;

// Safe point: инструкции VM, вызовы и обратные переходы.
// EN: Safe point: VM instructions, calls, and backward jumps.
procedure TJSVM.CheckExecutionBudget(ALine, AColumn: Integer);
begin
  Inc(FStepCount);
  if FCancelRequested <> 0 then
    raise EJSBudgetExceeded.Create('execution cancelled');
  if (FStepLimit > 0) and (FStepCount > FStepLimit) then
    raise EJSBudgetExceeded.Create('execution budget exceeded');
  if (FTimeLimitMs > 0) and ((FStepCount and 63) = 0) and
    (GetTickCount64 >= FDeadlineTick) then
    raise EJSBudgetExceeded.Create('execution time limit exceeded');
end;

// Точка входа авто-GC из VM: сборка запрещена внутри нативных вызовов,
// при активном исключении и во время уже идущего sweep.
// EN: Auto-GC entry from VM: collection is forbidden inside native calls, during active exception,
// EN: and while sweep is already running.
procedure TJSVM.MaybeCollect;
begin
  if Assigned(FHeap.OnMarkRoots) and FHeap.AutoGC and FHeap.GCRequested and
    GetCanCollect then
    FHeap.CollectGarbage;
end;

function TJSVM.GetActiveFrameCount: Integer;
begin
  Result := FFrames.Count;
end;

function TJSVM.GetCanCollect: Boolean;
begin
  Result := (FHeap.NativeDepth = 0) and (not FExceptionActive) and
    (not FHeap.Collecting) and (FDebugSuppress = 0) and
    ((FDebugger = nil) or (not FDebugger.Paused));
end;

// Корни VM: стек, текущее/глобальное окружение, все активные фреймы
// (This, Env, with-стек, прототип).
// EN: VM roots: stack, current/global environment, all active frames (This, Env, with-stack,
// EN: prototype).
procedure TJSVM.MarkRoots;
var
  I: Integer;
begin
  if FGlobalEnv <> nil then
    FHeap.MarkEnv(FGlobalEnv);
  if FCurrentEnv <> nil then
    FHeap.MarkEnv(FCurrentEnv);
  if FCurrentVarEnv <> nil then
    FHeap.MarkEnv(FCurrentVarEnv);
  for I := 0 to FStack.Length - 1 do
    FHeap.MarkValue(FStack.ValueAt(I));
  for I := 0 to FFrames.Count - 1 do
    FFrames.FrameAt(I).Trace(FHeap);
  if FGeneratorPrototype <> nil then
    FHeap.MarkValue(FGeneratorPrototype);
  if FGeneratorFunctionPrototype <> nil then
    FHeap.MarkValue(FGeneratorFunctionPrototype);
  if FGeneratorFunction <> nil then
    FHeap.MarkValue(FGeneratorFunction);
  if FAsyncFunctionPrototype <> nil then
    FHeap.MarkValue(FAsyncFunctionPrototype);
  if FAsyncFunction <> nil then
    FHeap.MarkValue(FAsyncFunction);
  if FAsyncFromSyncIteratorPrototype <> nil then
    FHeap.MarkValue(FAsyncFromSyncIteratorPrototype);
  if FAsyncIteratorPrototype <> nil then
    FHeap.MarkValue(FAsyncIteratorPrototype);
  if FAsyncGeneratorPrototype <> nil then
    FHeap.MarkValue(FAsyncGeneratorPrototype);
  if FAsyncGeneratorFunctionPrototype <> nil then
    FHeap.MarkValue(FAsyncGeneratorFunctionPrototype);
  if FAsyncGeneratorFunction <> nil then
    FHeap.MarkValue(FAsyncGeneratorFunction);
end;

// Собирает BoundNames binding pattern-а (для VarDeclaredNames eval-кода).
// EN: Collects BoundNames of a binding pattern (for eval VarDeclaredNames).
procedure CollectEvalPatternNames(ANode: TJSNode; ANames: TJSStringList);
var
  I: Integer;
  P: TJSPropertyNode;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkIdentifier:
      if not ANames.HasName(TJSIdentifier(ANode).Name) then
        ANames.AddName(TJSIdentifier(ANode).Name);
    nkSpread:
      CollectEvalPatternNames(TJSSpreadExpression(ANode).Argument, ANames);
    nkAssignment:
      CollectEvalPatternNames(TJSAssignmentExpression(ANode).Left, ANames);
    nkArrayLiteral:
      for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
        CollectEvalPatternNames(TJSArrayLiteral(ANode).Elements.NodeAt(I),
          ANames);
    nkObjectLiteral:
      for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
      begin
        P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
        CollectEvalPatternNames(P.Value, ANames);
      end;
  end;
end;

// VarDeclaredNames тела eval: var-декларации и function declarations, не
// заходящие в тела вложенных функций.
// EN: VarDeclaredNames of an eval body: var declarations and function
// declarations without descending into nested function bodies.
procedure CollectEvalVarNames(ANode: TJSNode; ANames: TJSStringList);
var
  I: Integer;
  N: TJSNode;
  D: TJSVariableDeclarator;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkProgram:
      for I := 0 to TJSProgram(ANode).Body.Count - 1 do
        CollectEvalVarNames(TJSProgram(ANode).Body.NodeAt(I), ANames);
    nkVarStatement:
      if TJSVariableStatement(ANode).DeclarationKind = dkVar then
        for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
        begin
          D := TJSVariableDeclarator(TJSVariableStatement(ANode).Declarations.NodeAt(I));
          if D.Target <> nil then
            CollectEvalPatternNames(D.Target, ANames)
          else if (D.Name <> '') and (not ANames.HasName(D.Name)) then
            ANames.AddName(D.Name);
        end;
    nkFunction:
      if TJSFunctionNode(ANode).IsDeclaration and
        (TJSFunctionNode(ANode).Name <> '') and
        (not ANames.HasName(TJSFunctionNode(ANode).Name)) then
        ANames.AddName(TJSFunctionNode(ANode).Name);
    nkBlock:
      for I := 0 to TJSBlockStatement(ANode).Body.Count - 1 do
        CollectEvalVarNames(TJSBlockStatement(ANode).Body.NodeAt(I), ANames);
    nkIf:
      begin
        CollectEvalVarNames(TJSIfStatement(ANode).Consequent, ANames);
        CollectEvalVarNames(TJSIfStatement(ANode).Alternate, ANames);
      end;
    nkDoWhile:
      CollectEvalVarNames(TJSDoWhileStatement(ANode).Body, ANames);
    nkWhile:
      CollectEvalVarNames(TJSWhileStatement(ANode).Body, ANames);
    nkFor:
      begin
        N := TJSForStatement(ANode).Init;
        if (N <> nil) and (N.Kind = nkVarStatement) then
          CollectEvalVarNames(N, ANames);
        CollectEvalVarNames(TJSForStatement(ANode).Body, ANames);
      end;
    nkForIn:
      begin
        N := TJSForInStatement(ANode).Left;
        if (N <> nil) and (N.Kind = nkVarStatement) then
          CollectEvalVarNames(N, ANames);
        CollectEvalVarNames(TJSForInStatement(ANode).Body, ANames);
      end;
    nkWith:
      CollectEvalVarNames(TJSWithStatement(ANode).Body, ANames);
    nkSwitch:
      for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
        CollectEvalVarNames(TJSSwitchStatement(ANode).Cases.NodeAt(I), ANames);
    nkSwitchCase:
      for I := 0 to TJSSwitchCase(ANode).Statements.Count - 1 do
        CollectEvalVarNames(TJSSwitchCase(ANode).Statements.NodeAt(I), ANames);
    nkTry:
      begin
        CollectEvalVarNames(TJSTryStatement(ANode).Block, ANames);
        CollectEvalVarNames(TJSTryStatement(ANode).CatchBlock, ANames);
        CollectEvalVarNames(TJSTryStatement(ANode).FinallyBlock, ANames);
      end;
    nkLabeled:
      CollectEvalVarNames(TJSLabeledStatement(ANode).Body, ANames);
    nkExportNamed, nkExportDefault:
      CollectEvalVarNames(TJSExportDeclaration(ANode).Declaration, ANames);
  end;
end;

// Компилирует и исполняет код в заданном окружении и с заданным this
// (direct eval/Function/debug eval). Верхнеуровневый прототип освобождается
// после RunFrame; замыкания держат вложенные прототипы сами.
// EN: Compiles and executes code in given environment and this (direct eval/Function/debug eval).
// EN: Top-level prototype is released after RunFrame; closures keep nested prototypes themselves.
function TJSVM.EvalInEnvEx(const ASource: UnicodeString; AEnv: TJSEnv;
  const ASourceName: UnicodeString; const AThis: TJSValue;
  AStrict: Boolean; APrivateProto: TJSFunctionProto;
  AVarEnv: TJSEnv; ALexicalFunction: TJSFunction;
  ALexicalThisBox: TJSThisBox; const ALexicalNewTarget: TJSValue;
  AAllowSuperProperty: Boolean; AAllowSuperCall: Boolean): TJSValue;
var
  Parser: TJSParser;
  ProgramNode: TJSProgram;
  Compiler: TJSCompiler;
  Proto: TJSFunctionProto;
  EvalEnv, VarEnv, ThisEnv: TJSEnv;
  VarNames: TJSStringList;
  I: Integer;
  StrictEval: Boolean;
begin
  if FDebugger <> nil then
    FDebugger.RegisterSource(ASourceName, ASource);
  Parser := TJSParser.Create(ASource, ASourceName, AStrict, False,
    AAllowSuperProperty, AAllowSuperCall);
  ProgramNode := nil;
  try
    try
      ProgramNode := Parser.Parse;
      Compiler := TJSCompiler.Create(FHeap, ASourceName, not Self.DebugActive);
      try
        if APrivateProto <> nil then
          Compiler.ImportPrivateMappings(APrivateProto.PrivateSources,
            APrivateProto.PrivateTargets);
        Proto := Compiler.CompileEvalProgram(ProgramNode);
      finally
        Compiler.Free;
      end;
    except
      // Ошибки eval/Function должны быть ловимыми JS SyntaxError.
// EN: eval/Function errors must be catchable JS SyntaxError.
      on E: EJSSyntaxError do
        raise EJSThrow.Create('SyntaxError: ' + E.Message,
          ErrorValueForMessage('SyntaxError: ' + E.Message), E.Line, E.Column);
      on E: EJSCompileError do
        raise EJSThrow.Create('SyntaxError: ' + E.Message,
          ErrorValueForMessage('SyntaxError: ' + E.Message), E.Line, E.Column);
    end;
    StrictEval := ProgramNode.IsStrict;
    // LexicalEnvironment eval-кода всегда новый declarative env; var
    // bindings (non-strict) уходят в VariableEnvironment вызывающего.
    // EN: eval LexicalEnvironment is always a fresh declarative env; var
    // bindings (non-strict) go to the caller's VariableEnvironment.
    EvalEnv := TJSEnv.CreateDeclarative(FHeap, AEnv);
    FHeap.RegisterEnv(EvalEnv);
    if StrictEval then
      VarEnv := EvalEnv
    else if AVarEnv <> nil then
      VarEnv := AVarEnv
    else
      VarEnv := AEnv;
    if not StrictEval then
    begin
      VarNames := TJSStringList.Create;
      try
        CollectEvalVarNames(ProgramNode, VarNames);
        ThisEnv := EvalEnv;
        while (ThisEnv <> nil) and (ThisEnv <> VarEnv) do
        begin
          if ThisEnv.Kind = jekDeclarative then
            for I := 0 to VarNames.Count - 1 do
              if ThisEnv.HasOwnBinding(VarNames.NameAt(I)) then
                ThrowError('SyntaxError: Identifier ''' +
                  AnsiString(VarNames.NameAt(I)) +
                  ''' has already been declared', 0, 0);
          ThisEnv := ThisEnv.Outer;
        end;
      finally
        VarNames.Free;
      end;
    end;
    try
      Result := RunFrame(Proto, EvalEnv, AThis, ALexicalFunction,
        ALexicalNewTarget, nil, VarEnv, ALexicalThisBox);
    finally
      Proto.Release;
    end;
  finally
    FExceptionActive := False;
    if ProgramNode <> nil then
      ProgramNode.Free;
    Parser.Free;
  end;
end;

function TJSVM.EvalInEnv(const ASource: UnicodeString; AEnv: TJSEnv;
  const ASourceName: UnicodeString): TJSValue;
begin
  Result := EvalInEnvEx(ASource, AEnv, ASourceName, FHeap.Global);
end;

// Компилирует отдельное выражение (условие breakpoint-а или debug eval) в
// самостоятельный прототип; владение возвращается вызывающему.
// EN: Compiles a single expression (breakpoint condition or debug eval) into standalone prototype;
// EN: ownership is returned to caller.
function TJSVM.CompileDebugSource(const ASource, ASourceName: UnicodeString):
  TJSFunctionProto;
var
  Parser: TJSParser;
  ProgramNode: TJSProgram;
  Compiler: TJSCompiler;
begin
  Parser := TJSParser.Create(ASource, ASourceName);
  ProgramNode := nil;
  try
    ProgramNode := Parser.Parse;
    Compiler := TJSCompiler.Create(FHeap, ASourceName, not Self.DebugActive);
    try
      Result := Compiler.CompileProgram(ProgramNode);
    finally
      Compiler.Free;
    end;
  finally
    if ProgramNode <> nil then
      ProgramNode.Free;
    Parser.Free;
  end;
end;

function TJSVM.DebugActive: Boolean;
begin
  Result := (FDebugger <> nil) and FDebugger.Enabled and
    (FDebugSuppress = 0) and (not FDebugger.Paused);
end;

// Верхний кадр имеет индекс 0: отладчик нумерует стек от текущего вызова
// наружу, а внутренний TJSFrameList хранит кадры от корня к вершине.
// EN: Top frame has index 0: debugger numbers stack from current call outward, while internal
// EN: TJSFrameList stores frames from root to top.
function TJSVM.DebugFrameAt(AIndex: Integer): TJSFrame;
begin
  if (AIndex < 0) or (AIndex >= FFrames.Count) then
    Exit(nil);
  Result := FFrames.FrameAt(FFrames.Count - 1 - AIndex);
end;

// Единая точка остановки: заполняет текущую позицию, сбрасывает прежний
// step-режим и вызывает синхронный callback. Новый step-режим может быть
// выставлен хостом только из callback-а.
// EN: Single stop point: fills current position, resets previous step mode, and calls synchronous
// EN: callback. New step mode may be set by host only from callback.
procedure TJSVM.DebugStop(AReason: TJSDebugPauseReason;
  const ASource: UnicodeString; ALine, AColumn: Integer);
begin
  if FDebugger = nil then
    Exit;
  FDebugger.CurrentSource := ASource;
  FDebugger.CurrentLine := ALine;
  FDebugger.CurrentColumn := AColumn;
  FDebugger.PauseReason := AReason;
  if not (AReason in [dprThrow, dprException]) then
    FDebugger.CurrentException := nil;
  if AReason <> dprReturn then
    FDebugger.ReturnValue := nil;
  FDebugger.StepMode := dsmRun;
  FDebugger.PauseRequested := False;
  FDebugger.Paused := True;
  try
    if Assigned(FDebugger.OnPause) then
      FDebugger.OnPause(AReason);
  finally
    FDebugger.Paused := False;
    FDebugger.LastConditionError := '';
  end;
end;

// Условие компилируется один раз и исполняется в окружении остановки.
// Ошибка компиляции/исполнения трактуется как срабатывание breakpoint-а,
// текст сохраняется для LastError.
// EN: Condition is compiled once and executed in stop environment. Compile/runtime error is treated
// EN: as breakpoint hit, text is stored in LastError.
function TJSVM.DebugConditionTrue(ABreakpoint: TJSDebugBreakpoint;
  AEnv: TJSEnv; const AThis: TJSValue): Boolean;
var
  V: TJSValue;
begin
  Inc(FDebugSuppress);
  try
    try
      if ABreakpoint.ConditionProto = nil then
        ABreakpoint.ConditionProto := CompileDebugSource(
          ABreakpoint.Condition, '<breakpoint>');
      V := RunFrame(ABreakpoint.ConditionProto, AEnv, AThis);
      Result := V.ToBoolean;
    except
      on E: Exception do
      begin
        FExceptionActive := False;
        FDebugger.LastConditionError := UnicodeString(E.Message);
        Result := True;
      end;
    end;
  finally
    Dec(FDebugSuppress);
  end;
end;

// Функциональный breakpoint проверяется один раз при входе в кадр. После
// остановки на PC=0 первый instruction-hook пропускается, чтобы линейный
// breakpoint на той же строке не дал вторую паузу.
// EN: Function breakpoint is checked once on frame entry. After stop at PC=0 first instruction hook
// EN: is skipped so line breakpoint on same line does not pause twice.
procedure TJSVM.DebugCheckFunctionEntry(AProto: TJSFunctionProto;
  AFrame: TJSFrame);
var
  I, Line, Col: Integer;
  B: TJSDebugBreakpoint;
  DoStop: Boolean;
  Reason: TJSDebugPauseReason;
begin
  if not DebugActive then
    Exit;
  if not AProto.Chunk.LineForPC(0, Line, Col) then
  begin
    Line := 0;
    Col := 0;
  end;
  AFrame.PC := 0;
  DoStop := False;
  Reason := dprCall;
  // Call event имеет приоритет над function breakpoint на том же входе.
// EN: Call event has priority over function breakpoint on the same entry.
  if FDebugger.BreakOnCall and (AFrame.FunctionValue <> nil) then
    DoStop := True
  else if AProto.Name <> '' then
    for I := 0 to FDebugger.BreakpointCount - 1 do
    begin
      B := FDebugger.Breakpoints.BreakpointAt(I);
      if (not B.Enabled) or (B.Kind <> dbkFunction) then
        Continue;
      if B.FunctionName <> AProto.Name then
        Continue;
      Inc(B.HitCount);
      if B.IgnoreCount > 0 then
      begin
        Dec(B.IgnoreCount);
        Continue;
      end;
      if B.Condition <> '' then
        DoStop := DebugConditionTrue(B, AFrame.Env, AFrame.ThisValue)
      else
        DoStop := True;
      if not DoStop then
        Continue;
      if B.Temporary then
        B.Enabled := False;
      Reason := dprBreakpoint;
      Break;
    end;
  if DoStop then
  begin
    FDebugSkipPC := 0;
    FDebugSkipDepth := FFrames.Count;
    DebugStop(Reason, AProto.SourceName, Line, Col);
  end;
end;

// Проверка перед инструкцией: ручная пауза, line breakpoint-ы, step-режим.
// Все проверки выполняются только при включённом отладчике.
// EN: Pre-instruction check: manual pause, line breakpoints, step mode. All checks run only when
// EN: debugger is enabled.
procedure TJSVM.DebugCheckInstruction(AProto: TJSFunctionProto;
  AFrame: TJSFrame; APC, ALine, AColumn: Integer);
var
  I, Depth: Integer;
  B: TJSDebugBreakpoint;
  DoStop, Hit, LineBoundary: Boolean;
  Reason: TJSDebugPauseReason;
  Source: UnicodeString;
begin
  if not DebugActive then
    Exit;
  AFrame.PC := APC;
  if (FDebugSkipPC = APC) and (FDebugSkipDepth = FFrames.Count) then
  begin
    FDebugSkipPC := -1;
    FDebugSkipDepth := -1;
    AFrame.LastDebugPC := APC;
    AFrame.LastDebugLine := ALine;
    Exit;
  end;
  // Line breakpoint-ы проверяются на входе в строку, а не на каждой
  // инструкции; обратный переход (PC <= предыдущего) открывает строку снова,
  // поэтому breakpoint в однострочном цикле срабатывает каждую итерацию.
  // EN: Line breakpoints are checked on line entry, not on every instruction; backward jump (PC <=
  // EN: previous) reopens line, so breakpoint in one-line loop fires every iteration.
  LineBoundary := (ALine <> AFrame.LastDebugLine) or
    (APC <= AFrame.LastDebugPC);
  AFrame.LastDebugPC := APC;
  AFrame.LastDebugLine := ALine;
  Source := AProto.SourceName;
  Depth := FFrames.Count;
  FDebugger.CurrentSource := Source;
  FDebugger.CurrentLine := ALine;
  FDebugger.CurrentColumn := AColumn;
  DoStop := False;
  Reason := dprBreakpoint;
  if FDebugger.PauseRequested then
  begin
    DoStop := True;
    Reason := dprPause;
  end;
  if (not DoStop) and LineBoundary then
    for I := 0 to FDebugger.BreakpointCount - 1 do
    begin
      B := FDebugger.Breakpoints.BreakpointAt(I);
      if (not B.Enabled) or (B.Kind <> dbkLine) then
        Continue;
      if (B.SourceName <> Source) or (B.Line <> ALine) then
        Continue;
      Inc(B.HitCount);
      if B.IgnoreCount > 0 then
      begin
        Dec(B.IgnoreCount);
        Continue;
      end;
      if B.Condition <> '' then
        Hit := DebugConditionTrue(B, AFrame.Env, AFrame.ThisValue)
      else
        Hit := True;
      if not Hit then
        Continue;
      if B.Temporary then
        B.Enabled := False;
      DoStop := True;
      Break;
    end;
  if not DoStop and (FDebugger.StepMode <> dsmRun) then
  begin
    case FDebugger.StepMode of
      dsmInto:
        DoStop := (Depth <> FDebugger.StepFrameDepth) or
          (Source <> FDebugger.StepSource) or (ALine <> FDebugger.StepLine);
      dsmOver:
        DoStop := (Depth < FDebugger.StepFrameDepth) or
          ((Depth = FDebugger.StepFrameDepth) and
           ((Source <> FDebugger.StepSource) or
            (ALine <> FDebugger.StepLine)));
      dsmOut:
        DoStop := Depth < FDebugger.StepFrameDepth;
      dsmToLine:
        begin
          if FDebugger.StepWaitLeave then
          begin
            if (Source <> FDebugger.StepSource) or
              (ALine <> FDebugger.StepLine) then
              FDebugger.StepWaitLeave := False;
            DoStop := False;
          end
          else
            DoStop := (Source = FDebugger.StepSource) and
              (ALine = FDebugger.StepTargetLine);
        end;
    end;
    if DoStop then
      Reason := dprStep;
  end;
  if DoStop then
    DebugStop(Reason, Source, ALine, AColumn);
end;

// Ищет catch-обработчик в текущем и вызывающих кадрах. hkFinally не
// считается обработчиком: он лишь выполняет finally и повторно бросает.
// EN: Looks for catch handler in current and caller frames. hkFinally is not a handler: it only runs
// EN: finally and rethrows.
function TJSVM.DebugExceptionHasHandler: Boolean;
var
  I, J: Integer;
  F: TJSFrame;
  H: TJSHandler;
begin
  for I := FFrames.Count - 1 downto 0 do
  begin
    F := FFrames.FrameAt(I);
    if F.Proto = nil then
      Continue;
    for J := F.Proto.Handlers.Count - 1 downto 0 do
    begin
      H := F.Proto.Handlers.HandlerAt(J);
      if (H.Kind = hkCatch) and (F.PC >= H.TryStart) and
        (F.PC < H.TryEnd) then
        Exit(True);
    end;
  end;
  Result := False;
end;

// Пауза по исключению до раскрутки стека. dprThrow — first-chance
// (DebugBreakOnException), dprException — только uncaught
// EN: Pause on exception before stack unwind. dprThrow is first-chance (DebugBreakOnException),
// EN: dprException is uncaught-only.
// (DebugBreakOnUncaughtException).
procedure TJSVM.DebugExceptionStop(const AValue: TJSValue;
  ALine, AColumn: Integer);
var
  Source: UnicodeString;
  F: TJSFrame;
begin
  if (FDebugger = nil) or (not FDebugger.Enabled) or
    (FDebugSuppress > 0) then
    Exit;
  if FDebugger.BreakOnException then
    FDebugger.CurrentException := AValue
  else if FDebugger.BreakOnUncaughtException and
    (not DebugExceptionHasHandler) then
    FDebugger.CurrentException := AValue
  else
    Exit;
  Source := FDebugger.CurrentSource;
  F := FFrames.LastFrame;
  if (F <> nil) and (F.Proto <> nil) then
    Source := F.Proto.SourceName;
  if FDebugger.BreakOnException then
    DebugStop(dprThrow, Source, ALine, AColumn)
  else
    DebugStop(dprException, Source, ALine, AColumn);
end;

// Пауза перед возвратом из script-функции; кадр ещё жив, поэтому хост видит
// locals и this, а возвращаемое значение доступно в DebugReturnValue.
// EN: Pause before return from script function; frame is still alive, so host sees locals and this,
// EN: and return value is available in DebugReturnValue.
procedure TJSVM.DebugReturnStop(const AValue: TJSValue;
  const ASource: UnicodeString; ALine, AColumn: Integer);
var
  F: TJSFrame;
begin
  if (FDebugger = nil) or (not FDebugger.Enabled) or
    (not FDebugger.BreakOnReturn) or (FDebugSuppress > 0) then
    Exit;
  F := FFrames.LastFrame;
  if (F = nil) or (F.FunctionValue = nil) then
    Exit;
  FDebugger.ReturnValue := AValue;
  DebugStop(dprReturn, ASource, ALine, AColumn);
end;

function TJSVM.EvalInCurrentEnv(const ASource: UnicodeString): TJSValue;
begin
  Result := EvalInEnvEx(ASource, FCurrentEnv, '<eval>', FHeap.Global,
    False, nil, FCurrentVarEnv);
end;

// Indirect eval/alias/eval.call исполняется в глобальном окружении.
// EN: Indirect eval/alias/eval.call executes in global environment.
function TJSVM.EvalIndirect(const ASource: UnicodeString): TJSValue;
begin
  Result := EvalInEnv(ASource, FGlobalEnv, '<eval>');
end;

// Direct eval получает текущее окружение вызывающего кода.
// EN: Direct eval receives current environment of calling code.
function TJSVM.DirectEval(AArgs: TJSValueList): TJSValue;
var
  F: TJSFrame;
  StrictCtx, AllowSuperProp, AllowSuperCall: Boolean;
  ThisArg, NewTarget: TJSValue;
  LexFn, LexSuper: TJSFunction;
  LexBox: TJSThisBox;
begin
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit(FHeap.Undefined);
  if not AArgs.ValueAt(0).IsString then
    Exit(AArgs.ValueAt(0));
  F := FFrames.LastFrame;
  StrictCtx := (F <> nil) and (F.Proto <> nil) and F.Proto.IsStrict;
  AllowSuperProp := False;
  AllowSuperCall := False;
  LexFn := nil;
  LexBox := nil;
  NewTarget := nil;
  if F <> nil then
  begin
    ThisArg := F.ThisValue;
    LexFn := F.FunctionValue;
    LexBox := F.ThisBox;
    NewTarget := F.NewTarget;
    if LexFn <> nil then
    begin
      // Lexical super context наследуется от ближайшей функции/стрелки:
      // HomeObject разрешает super.x, а derived constructor (или стрелка в
      // нём) разрешает super().
      // EN: Lexical super context is inherited from the nearest function or
      // arrow: HomeObject enables super.x, and a derived constructor (or an
      // arrow inside it) enables super().
      AllowSuperProp := LexFn.HomeObject <> nil;
      if LexFn.SuperFunc <> nil then
        LexSuper := LexFn.SuperFunc
      else if LexFn.IsClassConstructor then
        LexSuper := LexFn
      else
        LexSuper := nil;
      if (LexSuper <> nil) and LexSuper.IsDerivedConstructor then
        AllowSuperCall := True;
    end;
  end
  else
    ThisArg := FHeap.Global;
  Result := EvalInEnvEx(AArgs.ValueAt(0).StringValue, FCurrentEnv, '<eval>',
    ThisArg, StrictCtx, nil, FCurrentVarEnv, LexFn, LexBox, NewTarget,
    AllowSuperProp, AllowSuperCall);
  if (F <> nil) and (F.ThisBox <> nil) and
    (not F.ThisBox.Uninitialized) then
    F.ThisValue := F.ThisBox.Value;
end;

function TJSVM.CreateFunctionFromSource(const AParams,
  ABody: UnicodeString): TJSValue;
var
  Name: UnicodeString;
  Source: UnicodeString;
begin
  Inc(FHelperCounter);
  Name := '$fn' + UnicodeString(IntToStr(FHelperCounter));
  Source := 'var ' + Name + ' = function anonymous(' + AParams + ') {' +
    ABody + '};';
  EvalInEnv(Source, FGlobalEnv, '<Function>');
  Result := FHeap.Global.Get(Name);
  FHeap.Global.DeleteProperty(Name, False);
end;

function TJSVM.Pop: TJSValue; inline;
begin
  Result := FStack.PopValue;
end;

procedure TJSVM.Push(AValue: TJSValue); inline;
begin
  FStack.PushValue(AValue);
end;

function TJSVM.Peek(AIndex: Integer): TJSValue; inline;
begin
  Result := FStack.ValueAt(FStack.Length - 1 - AIndex);
end;

// Per-VM пул списков аргументов, чтобы вызовы функций не создавали
// TJSValueList на каждом opcode. Списки всегда очищаются при возврате в пул.
// EN: Per-VM argument-list pool so calls do not allocate a TJSValueList on
// every call opcode. Lists are always cleared on release.
function TJSVM.AcquireArgsList: TJSValueList; inline;
begin
  if (FArgsPool <> nil) and (FArgsPool.Count > 0) then
  begin
    Result := TJSValueList(FArgsPool[FArgsPool.Count - 1]);
    FArgsPool.Delete(FArgsPool.Count - 1);
    Result.Clear;
  end
  else
    Result := TJSValueList.Create;
end;

procedure TJSVM.ReleaseArgsList(AList: TJSValueList); inline;
begin
  if AList = nil then
    Exit;
  AList.Clear;
  if (FArgsPool <> nil) and (FArgsPool.Count < 64) then
    FArgsPool.Add(Pointer(AList))
  else
    AList.Free;
end;

// Per-VM пул TJSFrame для обычных вызовов: переиспользует кадр через Reset.
// EN: Per-VM TJSFrame pool for ordinary calls; reuses a frame via Reset.
function TJSVM.AcquireFrame(AProto: TJSFunctionProto; AFunction: TJSFunction;
  AEnv: TJSEnv; const AThis, ANewTarget: TJSValue; ABase: Integer;
  AArgs: TJSValueList): TJSFrame;
begin
  if (FFreeFrames <> nil) and (FFreeFrames.Count > 0) then
  begin
    Result := TJSFrame(FFreeFrames[FFreeFrames.Count - 1]);
    FFreeFrames.Delete(FFreeFrames.Count - 1);
    Result.Reset(AProto, AFunction, AEnv, AThis, ANewTarget, ABase, AArgs);
  end
  else
    Result := TJSFrame.Create(AProto, AFunction, AEnv, AThis, ANewTarget,
      ABase, AArgs);
end;

procedure TJSVM.ReleaseFrame(AFrame: TJSFrame); inline;
begin
  if AFrame = nil then
    Exit;
  if (FFreeFrames <> nil) and (FFreeFrames.Count < 64) then
  begin
    AFrame.Reset(nil, nil, nil, FHeap.Undefined, nil, 0, nil);
    FFreeFrames.Add(Pointer(AFrame));
  end
  else
    AFrame.Free;
end;

function TJSVM.ErrorValueForMessage(const AMessage: AnsiString): TJSValue;
var
  Msg, Name, Rest: UnicodeString;
  Ctor, ProtoVal: TJSValue;
  Obj: TJSObject;
  P: Integer;
begin
  Msg := UnicodeString(AMessage);
  Name := 'Error';
  P := Pos(':', Msg);
  if P > 0 then
    Name := Copy(Msg, 1, P - 1);
  if not (Name = 'Error') and not (Name = 'EvalError') and
    not (Name = 'RangeError') and not (Name = 'ReferenceError') and
    not (Name = 'SyntaxError') and not (Name = 'TypeError') and
    not (Name = 'URIError') then
  begin
    Name := 'Error';
    P := 0;
  end;
  Ctor := nil;
  if FHeap.Global <> nil then
    Ctor := FHeap.Global.Get(Name);
  ProtoVal := nil;
  if Ctor is TJSFunction then
    ProtoVal := TJSFunction(Ctor).Get('prototype');
  if ProtoVal is TJSObject then
    Obj := FHeap.NewObjectWithClass(TJSObject(ProtoVal), Name)
  else
    Obj := FHeap.NewObjectWithClass(FHeap.ObjectPrototype, Name);
  if P > 0 then
    Rest := UnicodeString(Copy(AMessage, P + 2, Length(AMessage)))
  else
    Rest := Msg;
  Obj.DefineDataProperty('message', FHeap.NewString(Rest), True, False, True);
  Result := Obj;
end;

procedure TJSVM.ThrowError(const AMessage: AnsiString;
  ALine, AColumn: Integer);
var
  F: TJSFrame;
  L, C: Integer;
begin
  // В активном кадре позиция ошибки всегда соответствует текущей инструкции;
  // это позволяет не вычислять Line/Col на каждой инструкции горячего цикла.
  // EN: In an active frame the error location is the current instruction; this
  // avoids computing Line/Col on every hot-loop instruction.
  if FFrames.Count > 0 then
  begin
    F := FFrames.LastFrame;
    if (F <> nil) and (F.Proto <> nil) and
      (F.Proto.Chunk <> nil) and
      F.Proto.Chunk.LineForPC(F.PC, L, C) then
    begin
      ALine := L;
      AColumn := C;
    end;
  end;
  DebugExceptionStop(nil, ALine, AColumn);
  raise EJSThrow.Create(AMessage, nil, ALine, AColumn);
end;

// ES5 ToUint32: NaN/Inf → 0, усечение к целому и модуль 2^32.
// EN: ES5 ToUint32: NaN/Inf -> 0, truncate to integer and modulo 2^32.
function TJSVM.ToUint32(const N: Double): Cardinal;
var
  D: Double;
begin
  if IsNaN(N) or IsInfinite(N) then
    Exit(0);
  D := Int(N);
  D := D - Floor(D / 4294967296.0) * 4294967296.0;
  Result := Cardinal(Trunc(D));
end;

function TJSVM.ToInt32(const N: Double): LongInt;
begin
  Result := LongInt(ToUint32(N));
end;

function JSAShr(X: LongInt; N: Integer): LongInt;
begin
  N := N and 31;
  if N = 0 then
    Exit(X);
  if X >= 0 then
    Exit(LongInt(Cardinal(X) shr N));
  Result := LongInt((Cardinal(X) shr N) or
    (Cardinal($FFFFFFFF) shl (32 - N)));
end;

procedure TJSVM.ThrowBigIntError(E: EJSBigIntError; ALine, AColumn: Integer);
begin
  case E.Kind of
    biekSyntax:
      ThrowError('SyntaxError: ' + E.Message, ALine, AColumn);
    biekType:
      ThrowError('TypeError: ' + E.Message, ALine, AColumn);
  else
    ThrowError('RangeError: ' + E.Message, ALine, AColumn);
  end;
end;

function TJSVM.NumericFromPrimitive(AValue: TJSValue): TJSValue;
begin
  if AValue.IsNumber or AValue.IsBigInt then
    Result := AValue
  else
    Result := FHeap.NewNumber(AValue.ToNumber);
end;

function TJSVM.ToNumeric(AValue: TJSValue): TJSValue;
begin
  Result := NumericFromPrimitive(AValue.ToPrimitive(jvkNumber));
end;

function TJSVM.BigIntBinaryValue(A, B: TJSValue; AOp: TJSBigIntBinaryOp;
  ALine, AColumn: Integer): TJSValue;
begin
  try
    Result := FHeap.NewBigInt(JSBigIntBinary(A.StringValue, B.StringValue, AOp));
  except
    on E: EJSBigIntError do
      ThrowBigIntError(E, ALine, AColumn);
  end;
end;

function TJSVM.BigIntAddSmall(A: TJSValue; ADelta: Integer;
  ALine, AColumn: Integer): TJSValue;
begin
  try
    Result := FHeap.NewBigInt(JSBigIntAdd(A.StringValue, IntToStr(ADelta)));
  except
    on E: EJSBigIntError do
      ThrowBigIntError(E, ALine, AColumn);
  end;
end;

// Сравнение BigInt с Number без потери точности: целая часть Number берётся
// как точный integer-double, дробная часть уточняет равенство.
// EN: BigInt-vs-Number comparison without precision loss: the Number integer
// part is converted exactly; the fractional part breaks equality.
function TJSVM.CompareBigIntNumber(const ABig: UnicodeString;
  ANumber: Double): Integer;
var
  IntPart: Double;
  BigIntPart: UnicodeString;
  C: Integer;
begin
  if IsNaN(ANumber) then
    Exit(2);
  if IsInfinite(ANumber) then
  begin
    if ANumber > 0 then
      Exit(-1)
    else
      Exit(1);
  end;
  IntPart := Int(ANumber);
  try
    BigIntPart := JSBigIntFromDouble(IntPart);
  except
    on E: EJSBigIntError do
      ThrowBigIntError(E, 0, 0);
  end;
  C := JSBigIntCompare(ABig, BigIntPart);
  if C <> 0 then
    Exit(C);
  if ANumber > IntPart then
    Exit(-1);
  if ANumber < IntPart then
    Exit(1);
  Result := 0;
end;

function TJSVM.StrictEquals(A, B: TJSValue): Boolean;
begin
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
          Exit(False);
        Result := A.NumberValue = B.NumberValue;
      end;
    jvkBigInt:
      Result := JSBigIntCompare(A.StringValue, B.StringValue) = 0;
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

function TJSVM.AbstractEquals(A, B: TJSValue): Boolean;
var
  V: UnicodeString;
begin
  if A.Kind = B.Kind then
    Exit(StrictEquals(A, B));
  if ((A.IsUndefined or A.IsNull) and (B.IsUndefined or B.IsNull)) then
    Exit(True);
  if A.IsBigInt and B.IsBigInt then
    Exit(JSBigIntCompare(A.StringValue, B.StringValue) = 0);
  if A.IsBigInt then
  begin
    if B.IsNumber then
      Exit((not IsNaN(B.NumberValue)) and (not IsInfinite(B.NumberValue)) and
        (Frac(B.NumberValue) = 0) and
        (CompareBigIntNumber(A.StringValue, B.NumberValue) = 0));
    if B.IsString then
    begin
      if not JSBigIntTryParseString(B.StringValue, V) then
        Exit(False);
      Exit(JSBigIntCompare(A.StringValue, V) = 0);
    end;
    if B.IsBoolean then
      Exit((A.StringValue = '1') = B.BoolValue);
  end;
  if B.IsBigInt then
  begin
    if A.IsNumber then
      Exit((not IsNaN(A.NumberValue)) and (not IsInfinite(A.NumberValue)) and
        (Frac(A.NumberValue) = 0) and
        (CompareBigIntNumber(B.StringValue, A.NumberValue) = 0));
    if A.IsString then
    begin
      if not JSBigIntTryParseString(A.StringValue, V) then
        Exit(False);
      Exit(JSBigIntCompare(B.StringValue, V) = 0);
    end;
    if A.IsBoolean then
      Exit((B.StringValue = '1') = A.BoolValue);
  end;
  if A.IsNumber and B.IsString then
    Exit(A.NumberValue = B.ToNumber);
  if A.IsString and B.IsNumber then
    Exit(A.ToNumber = B.NumberValue);
  if A.IsBoolean then
    Exit(AbstractEquals(FHeap.NewNumber(A.ToNumber), B));
  if B.IsBoolean then
    Exit(AbstractEquals(A, FHeap.NewNumber(B.ToNumber)));
  if A.IsObject and (not B.IsObject) then
    Exit(AbstractEquals(A.ToPrimitive(jvkNumber), B));
  if B.IsObject and (not A.IsObject) then
    Exit(AbstractEquals(A, B.ToPrimitive(jvkNumber)));
  Result := False;
end;

// Оператор '+': если после ToPrimitive хотя бы один операнд строка —
// конкатенация, иначе числовое сложение.
// ES5 11.5.3: сначала ToNumber левого, затем правого; остаток по IEEE,
// включая сохранение знака нуля и правила с бесконечностями.
// EN: Operator '+': if after ToPrimitive any operand is string — concatenation, else numeric
// EN: addition. ES5 11.5.3: ToNumber left then right; remainder per IEEE, including signed zero and
// EN: infinities.
function TJSVM.ModuloValues(A, B: TJSValue): Double;
var
  Left, Right, R: Double;
  Bits: QWord;
begin
  Left := A.ToNumber;
  Right := B.ToNumber;
  if IsNaN(Left) or IsNaN(Right) or IsInfinite(Left) or (Right = 0) then
    Exit(NaN);
  if IsInfinite(Right) then
    Exit(Left);
  if Left = 0 then
    Exit(Left);
  R := FMod(Left, Right);
  if R = 0 then
  begin
    if Left < 0 then
    begin
      Bits := QWord(1) shl 63;
      Move(Bits, R, SizeOf(R));
    end
    else
      R := 0;
  end;
  Result := R;
end;

function TJSVM.AddValues(A, B: TJSValue): TJSValue;
var
  PA, PB: TJSValue;
begin
  PA := A.ToPrimitive(jvkUndefined);
  PB := B.ToPrimitive(jvkUndefined);
  if PA.IsString or PB.IsString then
    Exit(FHeap.NewString(PA.ToString + PB.ToString));
  PA := NumericFromPrimitive(PA);
  PB := NumericFromPrimitive(PB);
  if PA.IsBigInt or PB.IsBigInt then
  begin
    if not (PA.IsBigInt and PB.IsBigInt) then
      ThrowError('TypeError: cannot mix BigInt and other types', 0, 0);
    Exit(BigIntBinaryValue(PA, PB, jbAdd, 0, 0));
  end;
  Result := FHeap.NewNumber(PA.NumberValue + PB.NumberValue);
end;

// <,>,<=,>=: строки сравниваются лексикографически (UTF-16), иначе
// численно; NaN даёт несравнимый результат 2.
// EN: <,>,<=,>=: strings compare lexicographically (UTF-16), otherwise numerically; NaN yields
// EN: incomparable result 2.
function TJSVM.CompareOrdered(A, B: TJSValue): Integer;
var
  PA, PB: TJSValue;
  NA, NB: Double;
begin
  PA := A.ToPrimitive(jvkNumber);
  PB := B.ToPrimitive(jvkNumber);
  if PA.IsString and PB.IsString then
  begin
    if PA.StringValue < PB.StringValue then
      Exit(-1);
    if PA.StringValue > PB.StringValue then
      Exit(1);
    Exit(0);
  end;
  if PA.IsBigInt or PB.IsBigInt then
  begin
    if PA.IsBigInt and PB.IsBigInt then
      Exit(JSBigIntCompare(PA.StringValue, PB.StringValue));
    if PA.IsBigInt then
    begin
      if PB.IsString then
        NA := JSStringToNumber(PB.StringValue)
      else
        NA := PB.ToNumber;
      Exit(CompareBigIntNumber(PA.StringValue, NA));
    end;
    if PA.IsString then
      NB := JSStringToNumber(PA.StringValue)
    else
      NB := PA.ToNumber;
    Result := CompareBigIntNumber(PB.StringValue, NB);
    if Result <> 2 then
      Result := -Result;
    Exit;
  end;
  NA := PA.ToNumber;
  NB := PB.ToNumber;
  if IsNaN(NA) or IsNaN(NB) then
    Exit(2);
  if NA < NB then
    Exit(-1);
  if NA > NB then
    Exit(1);
  Result := 0;
end;

function TJSVM.TypeOfValue(AValue: TJSValue): UnicodeString;
begin
  Result := UnicodeString(AValue.TypeOfName);
end;

// Получение iterator по well-known Symbol.iterator; строки используют
// String.prototype[Symbol.iterator], аргументы — собственный iterator.
// EN: Get iterator by well-known Symbol.iterator; strings use String.prototype[Symbol.iterator],
// EN: arguments use own iterator.
function TJSVM.GetIterator(const AValue: TJSValue): TJSValue;
var
  M: TJSValue;
  Args: TJSValueList;
begin
  if AValue.IsUndefined or AValue.IsNull then
    ThrowError('TypeError: cannot iterate null/undefined', 0, 0);
  M := GetPropertyValue(AValue, FHeap.SymbolIterator.StringValue);
  if not (M is TJSFunction) then
    ThrowError('TypeError: value is not iterable', 0, 0);
  Args := TJSValueList.Create;
  try
    Result := CallFunction(TJSFunction(M), AValue, Args, False);
  finally
    Args.Free;
  end;
  if not Result.IsObject then
    ThrowError('TypeError: iterator is not object', 0, 0);
end;

function TJSVM.IteratorStep(const AIterator: TJSValue;
  out ADone: Boolean): TJSValue;
var
  M, R: TJSValue;
  Args: TJSValueList;
begin
  M := TJSObject(AIterator).Get('next');
  if not (M is TJSFunction) then
    ThrowError('TypeError: iterator.next is not a function', 0, 0);
  Args := TJSValueList.Create;
  try
    R := CallFunction(TJSFunction(M), AIterator, Args, False);
  finally
    Args.Free;
  end;
  if not R.IsObject then
    ThrowError('TypeError: iterator result is not object', 0, 0);
  ADone := TJSObject(R).Get('done').ToBoolean;
  if ADone then
    Result := FHeap.Undefined
  else
    Result := TJSObject(R).Get('value');
end;

// GetIterator для деструктуризации: читает @@iterator и next один раз,
// создавая внутренний iterator record.
// EN: Destructuring GetIterator: reads @@iterator and next once, creating an
// internal iterator record.
function TJSVM.DestructGetIterator(const AValue: TJSValue): TJSValue;
var
  M, Iter, NextMethod: TJSValue;
  Args: TJSValueList;
  Rec: TJSDestructIteratorRecord;
begin
  if (AValue = nil) or AValue.IsUndefined or AValue.IsNull then
    ThrowError('TypeError: cannot iterate null/undefined', 0, 0);
  M := GetPropertyValue(AValue, FHeap.SymbolIterator.StringValue);
  if not (M is TJSFunction) then
    ThrowError('TypeError: value is not iterable', 0, 0);
  Args := TJSValueList.Create;
  try
    Iter := CallFunction(TJSFunction(M), AValue, Args, False);
  finally
    Args.Free;
  end;
  if not Iter.IsObject then
    ThrowError('TypeError: iterator is not object', 0, 0);
  NextMethod := TJSObject(Iter).Get('next');
  Rec := TJSDestructIteratorRecord.Create(FHeap, Iter, NextMethod);
  FHeap.Register(Rec);
  Result := Rec;
end;

// Один шаг iterator record. При abrupt-завершении next/done/value
// запись помечается [[Done]], чтобы внешний close не вызывался повторно.
// EN: One step of an iterator record. An abrupt next/done/value completion
// marks [[Done]] so the outer close is skipped.
procedure TJSVM.DestructStep(ARecValue: TJSValue; ANeedValue: Boolean;
  out ADone: Boolean; out AValue: TJSValue);
var
  Rec: TJSDestructIteratorRecord;
  R: TJSValue;
  Args: TJSValueList;
begin
  ADone := True;
  AValue := FHeap.Undefined;
  if not (ARecValue is TJSDestructIteratorRecord) then
    ThrowError('internal: invalid destructuring iterator record', 0, 0);
  Rec := TJSDestructIteratorRecord(ARecValue);
  if Rec.Done then
    Exit;
  if not (Rec.NextMethod is TJSFunction) then
  begin
    Rec.Done := True;
    ThrowError('TypeError: iterator.next is not a function', 0, 0);
  end;
  Args := TJSValueList.Create;
  try
    try
      R := CallFunction(TJSFunction(Rec.NextMethod), Rec.Iter, Args, False);
    except
      on EJSThrow do
      begin
        Rec.Done := True;
        raise;
      end;
    end;
  finally
    Args.Free;
  end;
  if not R.IsObject then
  begin
    Rec.Done := True;
    ThrowError('TypeError: iterator result is not object', 0, 0);
  end;
  try
    ADone := TJSObject(R).Get('done').ToBoolean;
  except
    on EJSThrow do
    begin
      Rec.Done := True;
      raise;
    end;
  end;
  if ADone then
  begin
    Rec.Done := True;
    Exit;
  end;
  if ANeedValue then
  begin
    try
      AValue := TJSObject(R).Get('value');
    except
      on EJSThrow do
      begin
        Rec.Done := True;
        raise;
      end;
    end;
  end;
end;

// Собирает оставшиеся значения iterator-а в массив для rest-элемента.
// EN: Collects remaining iterator values into an array for a rest element.
function TJSVM.DestructRestValue(ARecValue: TJSValue): TJSValue;
var
  Rest: TJSArray;
  V: TJSValue;
  Done: Boolean;
begin
  Rest := FHeap.NewArray(FHeap.ArrayPrototype);
  while True do
  begin
    DestructStep(ARecValue, True, Done, V);
    if Done then
      Break;
    Rest.Put(IntToStr(Rest.LengthValue), V, False);
  end;
  Result := Rest;
end;

// IteratorClose (7.4.11) для деструктуризации: на throw-завершении любые
// ошибки получения/вызова return подавляются, на нормальном — пробрасываются.
// EN: IteratorClose (7.4.11) for destructuring: on a throw completion any
// return lookup/call errors are suppressed, on normal completion propagated.
procedure TJSVM.DestructClose(ARecValue: TJSValue; ASuppress: Boolean);
var
  Rec: TJSDestructIteratorRecord;
  M, R: TJSValue;
  Args: TJSValueList;
begin
  if not (ARecValue is TJSDestructIteratorRecord) then
    Exit;
  Rec := TJSDestructIteratorRecord(ARecValue);
  if Rec.Done then
    Exit;
  Rec.Done := True;
  try
    M := TJSObject(Rec.Iter).Get('return');
    if M.IsUndefined or M.IsNull then
      Exit;
    if not (M is TJSFunction) then
      ThrowError('TypeError: iterator.return is not a function', 0, 0);
    Args := TJSValueList.Create;
    try
      R := CallFunction(TJSFunction(M), Rec.Iter, Args, False);
    finally
      Args.Free;
    end;
    if not R.IsObject then
      ThrowError('TypeError: iterator.return did not return an object', 0, 0);
  except
    on EJSThrow do
      if not ASuppress then
        raise;
  end;
end;

// Числовой ключ, являющийся каноническим array index 0..2^32-2.
// EN: Numeric key that is a canonical array index 0..2^32-2.
function TryArrayIndexNumber(const AValue: TJSValue; out AIndex: Int64): Boolean;
var
  N: Double;
begin
  AIndex := 0;
  Result := False;
  if (AValue = nil) or (not AValue.IsNumber) then
    Exit;
  N := AValue.NumberValue;
  if (N < 0) or (N > 4294967294.0) then
    Exit;
  AIndex := Trunc(N);
  Result := AValue.NumberValue = AIndex;
end;

function TJSVM.GetPropertyValue(const AObject: TJSValue;
  const AName: UnicodeString): TJSValue;
var
  Index: Int64;
begin
  if AObject.IsUndefined or AObject.IsNull then
    ThrowError('TypeError: cannot read property of null/undefined', 0, 0);
  if AObject.IsObject then
    Exit(TJSObject(AObject).Get(AName));
  if AObject.IsString then
  begin
    if AName = 'length' then
      Exit(FHeap.NewNumber(Length(AObject.StringValue)));
    if JSArrayIndex(AName, Index) then
    begin
      if (Index >= 0) and (Index < Length(AObject.StringValue)) then
        Exit(FHeap.NewString(Copy(AObject.StringValue, Index + 1, 1)));
      Exit(FHeap.Undefined);
    end;
    if FHeap.StringPrototype <> nil then
      Exit(FHeap.StringPrototype.Get(AName));
  end
  else if AObject.IsNumber then
  begin
    if FHeap.NumberPrototype <> nil then
      Exit(FHeap.NumberPrototype.GetWithReceiver(AName, AObject));
  end
  else if AObject.IsBigInt then
  begin
    if FHeap.BigIntPrototype <> nil then
      Exit(FHeap.BigIntPrototype.GetWithReceiver(AName, AObject));
  end
  else if AObject.IsBoolean then
  begin
    if FHeap.BooleanPrototype <> nil then
      Exit(FHeap.BooleanPrototype.GetWithReceiver(AName, AObject));
  end
  else if AObject.IsSymbol then
  begin
    // Symbol — примитив; методы и description живут на Symbol.prototype.
    // EN: Symbol is a primitive; methods and description live on Symbol.prototype.
    if FHeap.SymbolPrototype <> nil then
      Exit(FHeap.SymbolPrototype.GetWithReceiver(AName, AObject));
  end;
  Result := FHeap.Undefined;
end;

// Чтение статического свойства с monomorphic/inherited IC по константе.
// Используется opGetProp и superinstructions opGetThisProp/opGetSlotProp.
// EN: Static property read with the monomorphic/inherited IC for a constant.
// Used by opGetProp and the opGetThisProp/opGetSlotProp superinstructions.
function TJSVM.GetCachedProperty(AProto: TJSFunctionProto;
  AConstIndex: Integer; const AObj: TJSValue): TJSValue;
var
  C: TJSConstant;
  Name: UnicodeString;
  O: TJSObject;
  Cache: TJSPropCacheEntry;
  P: TJSProperty;
begin
  C := AProto.Chunk.Constants.ConstantAt(AConstIndex);
  Name := C.Name;
  if AObj.IsObject and
    ((TJSObject(AObj).Flags and (jofIsArray or jofIsProxy or
      jofIsIntegerIndexed or jofIsArguments)) = 0) then
  begin
    O := TJSObject(AObj);
    Cache := AProto.Chunk.PropCacheAt(AConstIndex);
    if (Cache.CachedObj = Pointer(O)) and
      (Cache.CachedVersion = O.ShapeVersion) and
      (Cache.CachedEpoch = O.ShapeEpoch) and
      (Cache.CachedProp <> nil) then
    begin
      P := TJSProperty(Cache.CachedProp);
      if P.Kind = jpkData then
        Exit(P.Value);
      Exit(O.GetById(C.NameId, Name));
    end;
    Result := O.GetById(C.NameId, Name);
    P := O.FindDataPropertyById(C.NameId, Name);
    if P <> nil then
    begin
      Cache.CachedObj := Pointer(O);
      Cache.CachedVersion := O.ShapeVersion;
      Cache.CachedEpoch := O.ShapeEpoch;
      Cache.CachedProp := Pointer(P);
      Cache.PropIndex := O.GetOwnPropertyIndexById(C.NameId, Name);
    end
    else
    begin
      Cache.CachedObj := nil;
      Cache.CachedProp := nil;
      Cache.PropIndex := -1;
    end;
    Exit;
  end;
  Result := GetPropertyValue(AObj, Name);
end;

procedure TJSVM.SetPropertyValue(const AObject: TJSValue;
  const AName: UnicodeString; const AValue: TJSValue; AThrow: Boolean);
begin
  if AObject.IsUndefined or AObject.IsNull then
    ThrowError('TypeError: cannot set property of null/undefined', 0, 0);
  if AObject.IsObject then
  begin
    TJSObject(AObject).Put(AName, AValue, AThrow);
    Exit;
  end;
  if AThrow then
    ThrowError('TypeError: cannot set property on primitive value', 0, 0);
end;

// Poison accessor strict arguments.callee: чтение/запись дают TypeError.
// EN: Poison accessor for strict arguments.callee: read/write throw TypeError.
function TJSVM.ArgumentsCalleeGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  raise EJSThrow.Create('TypeError: arguments.callee is not allowed in strict mode',
    nil, 0, 0);
end;

function TJSVM.ArgumentsCalleeSetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  raise EJSThrow.Create('TypeError: arguments.callee is not allowed in strict mode',
    nil, 0, 0);
end;

// Создаёт arguments: индексы и length, mapped-параметры для non-strict,
// callee-функция либо poison accessor в strict.
// EN: Creates arguments: indices and length, mapped params for non-strict, callee function or poison
// EN: accessor in strict.
function TJSVM.MakeArguments(AArgs: TJSValueList; AFunction: TJSFunction;
  AEnv: TJSEnv; AProto: TJSFunctionProto): TJSArray;
var
  I, MappedCount: Integer;
  Args: TJSArguments;
  Getter, Setter: TJSFunction;
begin
  MappedCount := AArgs.Count;
  if MappedCount > AProto.ParamNames.Count then
    MappedCount := AProto.ParamNames.Count;
  if AFunction.StrictMode or AProto.HasComplexParams then
    MappedCount := 0;
  Args := TJSArguments.Create(FHeap, FHeap.ObjectPrototype, AEnv, AProto,
    MappedCount);
  FHeap.Register(Args);
  for I := 0 to AArgs.Count - 1 do
    Args.Put(IntToStr(I), AArgs.ValueAt(I), False);
  if AFunction.StrictMode then
  begin
    Getter := FHeap.NewNativeFunction('', 0, @ArgumentsCalleeGetter, nil);
    Setter := FHeap.NewNativeFunction('', 0, @ArgumentsCalleeSetter, nil);
    Args.DefineAccessorProperty('callee', Getter, Setter, False, False);
  end
  else
    Args.DefineDataProperty('callee', AFunction, True, False, True);
  Result := Args;
end;

// SetFunctionName по значению ключа (Symbol/строка/число) с префиксом
// get/set. Не перезаписывает уже изменённое собственное name (например,
// static name method у анонимного класса).
// EN: SetFunctionName from a key value with get/set prefix. Does not overwrite
// an already changed own name (e.g. static name method of an anonymous class).
procedure TJSVM.ApplyFunctionNameValue(const AValue: TJSValue;
  const AKey: TJSValue; APrefix: Integer);
var
  Name: UnicodeString;
  P: TJSProperty;
begin
  if not AValue.IsObject then
    Exit;
  if AKey.IsSymbol then
  begin
    if AKey.HasSymbolDescription then
      Name := '[' + AKey.SymbolDescription + ']'
    else
      Name := '';
  end
  else
  begin
    if AKey.IsString then
      Name := AKey.StringValue
    else
      Name := AKey.PropertyKey;
  end;
  if APrefix = 1 then
    Name := 'get ' + Name
  else if APrefix = 2 then
    Name := 'set ' + Name;
  P := TJSObject(AValue).GetOwnProperty('name');
  if (P = nil) or ((P.Kind = jpkData) and (not P.Writable) and
    (not P.Enumerable) and P.Configurable and P.Value.IsString and
    (P.Value.StringValue = '')) then
    TJSObject(AValue).DefineDataProperty('name', FHeap.NewString(Name),
      False, False, True);
end;

// Выполняет скрытый initializer instance-полей класса на готовом this.
// EN: Executes hidden initializer of class instance fields on ready this.
procedure TJSVM.RunFieldInitializer(AFunction: TJSFunction;
  const AThis: TJSValue);
var
  Args: TJSValueList;
begin
  if (AFunction = nil) or (AFunction.FieldInitializer = nil) then
    Exit;
  Args := TJSValueList.Create;
  try
    CallFunction(AFunction.FieldInitializer, AThis, Args, False);
  finally
    Args.Free;
  end;
end;

// Разворачивает array/array-like/string в список аргументов для call spread.
// EN: Expands array/array-like/string into argument list for call spread.
procedure TJSVM.ExpandArgs(const AValue: TJSValue; AArgs: TJSValueList);
var
  I, Len: Integer;
  O: TJSObject;
  M, Item, Iter: TJSValue;
  Done: Boolean;
begin
  if AValue is TJSArray then
  begin
    for I := 0 to Integer(TJSArray(AValue).LengthValue) - 1 do
      if TJSArray(AValue).HasProperty(IntToStr(I)) then
        AArgs.AddValue(TJSArray(AValue).Get(IntToStr(I)))
      else
        AArgs.AddValue(FHeap.Undefined);
  end
  else if AValue.IsString then
  begin
    for I := 1 to Length(AValue.StringValue) do
      AArgs.AddValue(FHeap.NewString(Copy(AValue.StringValue, I, 1)));
  end
  else if AValue.IsObject then
  begin
    O := TJSObject(AValue);
    M := O.Get(FHeap.SymbolIterator.StringValue);
    if M is TJSFunction then
    begin
      Iter := Self.GetIterator(AValue);
      while True do
      begin
        Item := Self.IteratorStep(Iter, Done);
        if Done then
          Break;
        AArgs.AddValue(Item);
      end;
    end
    else
    begin
      Len := Trunc(O.Get('length').ToNumber);
      for I := 0 to Len - 1 do
        if O.HasProperty(IntToStr(I)) then
          AArgs.AddValue(O.Get(IntToStr(I)))
        else
          AArgs.AddValue(FHeap.Undefined);
    end;
  end
  else
    ThrowError('TypeError: value is not iterable', 0, 0);
end;

// Создаёт кадр обычной script-функции для tail call: параметры/arguments/
// this/arrow-this настраиваются так же, как в CallFunction, но без нового
// рекурсивного вызова.
// EN: Creates an ordinary script frame for a tail call: parameters/arguments/
// this/arrow-this are prepared like CallFunction, without recursive invocation.
function TJSVM.CreateScriptFrame(AFunction: TJSFunction;
  const AThis: TJSValue; AArgs: TJSValueList; ABase: Integer): TJSFrame;
var
  Proto: TJSFunctionProto;
  Env: TJSEnv;
  CalleeEnv: TJSEnv;
  B: TJSBinding;
  I: Integer;
  ArgsObj: TJSArray;
  ThisValue: TJSValue;
  ThisBox: TJSThisBox;
  HasArgumentsParam: Boolean;
begin
  Proto := TJSFunctionProto(AFunction.Proto);
  ThisBox := nil;
  CalleeEnv := nil;
  if Proto.UseLocalSlots then
    Env := AFunction.Env
  else
  begin
    if Proto.HasParameterExpressions and (not AFunction.StrictMode) then
    begin
      CalleeEnv := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
      FHeap.RegisterEnv(CalleeEnv);
      Env := TJSEnv.CreateDeclarative(FHeap, CalleeEnv);
    end
    else
      Env := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
    FHeap.RegisterEnv(Env);
    HasArgumentsParam := False;
    for I := 0 to Proto.ParamNames.Count - 1 do
    begin
      if Proto.ParamNames.NameAt(I) = 'arguments' then
        HasArgumentsParam := True;
      B := Env.CreateMutableBindingId(Proto.ParamNameIdAt(I), False);
      if (not Proto.HasComplexParams) and (I < AArgs.Count) then
        B.Value := AArgs.ValueAt(I)
      else
        B.Value := FHeap.Undefined;
      B.Initialized := not Proto.HasComplexParams;
    end;
    if (not AFunction.IsArrow) and (not HasArgumentsParam) and
      (Proto.NeedsArguments or Self.DebugActive) then
    begin
      ArgsObj := MakeArguments(AArgs, AFunction, Env, Proto);
      B := Env.CreateMutableBinding('arguments', False);
      B.Value := ArgsObj;
      B.Initialized := True;
    end;
  end;
  if AFunction.IsArrow then
  begin
    ThisBox := AFunction.ArrowThisBox;
    if ThisBox <> nil then
      ThisValue := ThisBox.Value
    else
      ThisValue := AFunction.ArrowThis;
  end
  else
  begin
    ThisValue := AThis;
    if not AFunction.StrictMode then
    begin
      if ThisValue.IsUndefined or ThisValue.IsNull then
        ThisValue := FHeap.Global
      else if ThisValue.IsString then
        ThisValue := FHeap.NewStringObject(ThisValue.StringValue)
      else if ThisValue.IsNumber then
        ThisValue := FHeap.NewNumberObject(ThisValue.NumberValue)
      else if ThisValue.IsBoolean then
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue);
    end;
  end;
  if AFunction.IsArrow then
    Result := TJSFrame.Create(Proto, AFunction, Env, ThisValue,
      AFunction.ArrowNewTarget, ABase, AArgs)
  else
    Result := TJSFrame.Create(Proto, AFunction, Env, ThisValue, nil, ABase,
      AArgs);
  Result.ThisBox := ThisBox;
  if CalleeEnv <> nil then
    Result.VarEnv := CalleeEnv;
end;

// Script-вызов получает собственный TJSFrame; native/bound вызовы выполняются
// с ненулевой глубиной нативных вызовов heap, поэтому GC внутри них откладывается.
// Диспетчер вызова: native/bound выполняются с native-depth, script получает
// собственное declarative-окружение, параметры, arguments и TJSFrame.
// EN: Script call gets its own TJSFrame; native/bound calls run with non-zero heap native-call depth
// EN: so GC is deferred inside them. Call dispatcher: native/bound run with native-depth, script gets
// EN: own declarative env, params, arguments, and TJSFrame.
function TJSVM.CallFunction(AFunction: TJSFunction; const AThis: TJSValue;
  AArgs: TJSValueList; AConstructing: Boolean;
  const ANewTarget: TJSValue): TJSValue;
var
  Proto: TJSFunctionProto;
  Env: TJSEnv;
  CalleeEnv: TJSEnv;
  B: TJSBinding;
  I: Integer;
  ArgsObj: TJSArray;
  ThisValue, EffectiveNewTarget: TJSValue;
  OldConstructing, HasArgumentsParam: Boolean;
  OldNewTarget: TJSValue;
  ThisBox: TJSThisBox;
begin
  if AFunction.IsClassConstructor and (not AConstructing) then
    ThrowError('TypeError: class constructor cannot be invoked without new',
      0, 0);
  if AFunction.IsDefaultDerived then
  begin
    if (not (AFunction.Prototype is TJSFunction)) or
      (not TJSFunction(AFunction.Prototype).IsConstructor) then
      ThrowError('TypeError: invalid derived constructor', 0, 0);
    if ANewTarget <> nil then
      EffectiveNewTarget := ANewTarget
    else
      EffectiveNewTarget := AFunction;
    Result := CallFunction(TJSFunction(AFunction.Prototype), AThis,
      AArgs, True, EffectiveNewTarget);
    RunFieldInitializer(AFunction, AThis);
    if not Result.IsObject then
      Result := AThis;
    Exit;
  end;
  if AConstructing and (not AFunction.IsDerivedConstructor) then
    RunFieldInitializer(AFunction, AThis);
  if AFunction.FunctionKind in [jfkNative, jfkBound] then
  begin
    OldConstructing := FHeap.NativeConstructing;
    OldNewTarget := FHeap.NativeNewTarget;
    if AConstructing then
    begin
      FHeap.NativeConstructing := True;
      if ANewTarget <> nil then
        FHeap.NativeNewTarget := ANewTarget
      else
        FHeap.NativeNewTarget := AFunction;
    end;
    try
      Result := AFunction.Call(AThis, AArgs);
    finally
      FHeap.NativeConstructing := OldConstructing;
      FHeap.NativeNewTarget := OldNewTarget;
    end;
    Exit;
  end;
  Proto := TJSFunctionProto(AFunction.Proto);
  if Proto = nil then
    ThrowError('TypeError: function has no code', 0, 0);
  if Proto.IsGenerator and Proto.IsAsync then
    Exit(CreateAsyncGenerator(AFunction, AThis, AArgs));
  if Proto.IsGenerator then
    Exit(CreateGenerator(AFunction, AThis, AArgs));
  if Proto.IsAsync then
    Exit(CreateAsyncCall(AFunction, AThis, AArgs));
  CalleeEnv := nil;
  if Proto.UseLocalSlots then
    // Locals/params уже лежат в TJSFrame.Slots; локальный env не нужен.
// EN: Locals/params already live in TJSFrame.Slots; local env is not needed.
    Env := AFunction.Env
  else
  begin
    if Proto.HasParameterExpressions and (not AFunction.StrictMode) then
    begin
      CalleeEnv := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
      FHeap.RegisterEnv(CalleeEnv);
      Env := TJSEnv.CreateDeclarative(FHeap, CalleeEnv);
    end
    else
      Env := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
    FHeap.RegisterEnv(Env);
    HasArgumentsParam := False;
    for I := 0 to Proto.ParamNames.Count - 1 do
    begin
      if Proto.ParamNames.NameAt(I) = 'arguments' then
        HasArgumentsParam := True;
      B := Env.CreateMutableBindingId(Proto.ParamNameIdAt(I), False);
      // Complex parameter lists инициализируются прологом compiler-а: это даёт
      // TDZ для ещё не вычисленных defaults и не требует mapped arguments.
      // EN: Complex parameter lists are initialized by compiler prologue: this provides TDZ for
      // EN: not-yet-evaluated defaults and does not require mapped arguments.
      if (not Proto.HasComplexParams) and (I < AArgs.Count) then
        B.Value := AArgs.ValueAt(I)
      else
        B.Value := FHeap.Undefined;
      B.Initialized := not Proto.HasComplexParams;
    end;
    // Отладчику arguments нужен даже в функции без статических обращений:
    // DebugLocalValue/DebugEvaluate должны видеть его в кадре.
    // EN: Debugger needs arguments even in function without static references:
    // EN: DebugLocalValue/DebugEvaluate must see it in frame.
    if (not AFunction.IsArrow) and (not HasArgumentsParam) and
      (Proto.NeedsArguments or Self.DebugActive) then
    begin
      ArgsObj := MakeArguments(AArgs, AFunction, Env, Proto);
      B := Env.CreateMutableBinding('arguments', False);
      B.Value := ArgsObj;
      B.Initialized := True;
    end;
  end;
  ThisBox := nil;
  if AFunction.IsArrow then
  begin
    ThisBox := AFunction.ArrowThisBox;
    if ThisBox <> nil then
      ThisValue := ThisBox.Value
    else
      ThisValue := AFunction.ArrowThis;
  end
  else
  begin
    if AFunction.IsDerivedConstructor and AConstructing then
    begin
      ThisBox := TJSThisBox.Create(FHeap, AThis, True);
      FHeap.Register(ThisBox);
    end;
    ThisValue := AThis;
    if not AFunction.StrictMode then
    begin
      if ThisValue.IsUndefined or ThisValue.IsNull then
        ThisValue := FHeap.Global
      else if ThisValue.IsString then
        ThisValue := FHeap.NewStringObject(ThisValue.StringValue)
      else if ThisValue.IsNumber then
        ThisValue := FHeap.NewNumberObject(ThisValue.NumberValue)
      else if ThisValue.IsBoolean then
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue);
    end;
  end;
  if AFunction.IsArrow then
    EffectiveNewTarget := AFunction.ArrowNewTarget
  else if ANewTarget <> nil then
    EffectiveNewTarget := ANewTarget
  else if AConstructing then
    EffectiveNewTarget := AFunction
  else
    EffectiveNewTarget := nil;
  Result := RunFrame(Proto, Env, ThisValue, AFunction, EffectiveNewTarget,
    AArgs, CalleeEnv, ThisBox);
end;

// new: создаёт объект с prototype функции и вызывает функцию как конструктор;
// bound делегирует конструктору цели.
// EN: new: creates object with function prototype and calls function as constructor; bound delegates
// EN: to target constructor.
function TJSVM.ConstructFunction(AFunction: TJSFunction;
  AArgs: TJSValueList; const ANewTarget: TJSValue): TJSValue;
var
  ProtoVal: TJSValue;
  Obj: TJSObject;
  R: TJSValue;
  NT: TJSFunction;
begin
  if not AFunction.IsConstructor then
    ThrowError('TypeError: value is not a constructor', 0, 0);
  if AFunction.IsArrow then
    ThrowError('TypeError: arrow function is not a constructor', 0, 0);
  if AFunction.IsMethod then
    ThrowError('TypeError: method is not a constructor', 0, 0);
  if ANewTarget = nil then
    NT := AFunction
  else
  begin
    if not (ANewTarget is TJSFunction) then
      ThrowError('TypeError: newTarget is not a constructor', 0, 0);
    NT := TJSFunction(ANewTarget);
    if (not NT.IsConstructor) or NT.IsArrow or NT.IsMethod then
      ThrowError('TypeError: newTarget is not a constructor', 0, 0);
  end;
  if AFunction.FunctionKind = jfkBound then
    Exit(AFunction.ConstructWithNewTarget(AArgs, ANewTarget));
  if AFunction.DeferPrototypeLookup then
  begin
    // Встроенный конструктор проверит аргументы и создаст объект сам.
    // EN: The built-in constructor validates arguments and creates the object.
    Obj := nil;
    R := CallFunction(AFunction, FHeap.Undefined, AArgs, True, NT);
  end
  else
  begin
    ProtoVal := NT.Get('prototype');
    if ProtoVal.IsObject then
      Obj := FHeap.NewObject(TJSObject(ProtoVal))
    else
      Obj := FHeap.NewObject(FHeap.ObjectPrototype);
    R := CallFunction(AFunction, Obj, AArgs, True, NT);
  end;
  if R.IsObject then
    Result := R
  else if Obj <> nil then
    Result := Obj
  else
    Result := FHeap.Undefined;
end;

function TJSVM.Execute(AProto: TJSFunctionProto; AEnv: TJSEnv;
  const AThis: TJSValue): TJSValue;
begin
  FExceptionActive := False;
  Result := RunFrame(AProto, AEnv, AThis);
end;

function TJSVM.CallScript(AFunction: TJSFunction; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
begin
  FHeap.EnterNative;
  try
    Result := CallFunction(AFunction, AThis, AArgs);
  finally
    FExceptionActive := False;
    FHeap.LeaveNative;
  end;
end;

function TJSVM.CallScriptFunction(AFunction: TJSFunction; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
begin
  FHeap.EnterNative;
  try
    Result := CallFunction(AFunction, AThis, AArgs);
  finally
    FExceptionActive := False;
    FHeap.LeaveNative;
  end;
end;

function TJSVM.ConstructScriptFunction(AFunction: TJSFunction;
  AArgs: TJSValueList): TJSValue;
begin
  FHeap.EnterNative;
  try
    Result := ConstructFunction(AFunction, AArgs);
  finally
    FExceptionActive := False;
    FHeap.LeaveNative;
  end;
end;

function TJSVM.ConstructScriptFunctionEx(AFunction: TJSFunction;
  AArgs: TJSValueList; const ANewTarget: TJSValue): TJSValue;
begin
  FHeap.EnterNative;
  try
    Result := ConstructFunction(AFunction, AArgs, ANewTarget);
  finally
    FExceptionActive := False;
    FHeap.LeaveNative;
  end;
end;

// Публичные обёртки над внутренними GetIterator/IteratorStep: нужны нативным
// встроенным объектам (Array.from, Map/Set, Promise.all/race), которые не
// входят в TJSVM и не должны дублировать iterator protocol.
// EN: Public wrappers over internal GetIterator/IteratorStep for native
// EN: built-ins (Array.from, Map/Set, Promise.all/race) that live outside
// EN: TJSVM and must not duplicate the iterator protocol.
function TJSVM.MakeErrorValue(const AMessage: AnsiString): TJSValue;
begin
  Result := ErrorValueForMessage(AMessage);
end;

function TJSVM.MakeSuppressedError(const AError,
  ASuppressed: TJSValue): TJSValue;
var
  Ctor: TJSValue;
  Args: TJSValueList;
begin
  Ctor := nil;
  if FHeap.Global <> nil then
    Ctor := FHeap.Global.Get('SuppressedError');
  if Ctor is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(AError);
      Args.AddValue(ASuppressed);
      Exit(CallFunction(TJSFunction(Ctor), FHeap.Undefined, Args, False));
    finally
      Args.Free;
    end;
  end;
  Result := MakeErrorValue('Error: suppressed error');
end;

function TJSVM.AsyncDisposeFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncDisposeState;
begin
  State := TJSAsyncDisposeState(AUserData);
  State.AwaitPromise := nil;
  FAsyncHost.AsyncSettle(State.ResultPromise, FHeap.Undefined, False);
  Result := FHeap.Undefined;
end;

function TJSVM.AsyncDisposeRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  State: TJSAsyncDisposeState;
  Value: TJSValue;
begin
  State := TJSAsyncDisposeState(AUserData);
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  State.AwaitPromise := nil;
  if (State.PendingError = nil) or State.PendingError.IsUndefined then
    FAsyncHost.AsyncSettle(State.ResultPromise, Value, True)
  else
    FAsyncHost.AsyncSettle(State.ResultPromise,
      MakeSuppressedError(Value, State.PendingError), True);
  Result := FHeap.Undefined;
end;

function TJSVM.GetIteratorValue(const AValue: TJSValue): TJSValue;
begin
  Result := GetIterator(AValue);
end;

function TJSVM.GetAsyncIteratorValue(const AValue: TJSValue): TJSValue;
begin
  Result := GetAsyncIterator(AValue);
end;

function TJSVM.GetAsyncIteratorPrototype: TJSObject;
begin
  EnsureAsyncGeneratorPrototype;
  Result := FAsyncIteratorPrototype;
end;

function TJSVM.IteratorStepValue(const AIterator: TJSValue;
  out ADone: Boolean): TJSValue;
begin
  Result := IteratorStep(AIterator, ADone);
end;

// IteratorClose (ES2015 7.4.6) в упрощённом виде: GetMethod("return"),
// отсутствие метода — нормальное завершение; результат обязан быть объектом.
// EN: Simplified IteratorClose (ES2015 7.4.6): GetMethod("return"); a missing
// EN: method is a normal completion; the result must be an object.
function TJSVM.IteratorCloseValue(const AIterator: TJSValue): TJSValue;
var
  M, R: TJSValue;
  Args: TJSValueList;
begin
  Result := FHeap.Undefined;
  if not AIterator.IsObject then
    Exit;
  M := TJSObject(AIterator).Get('return');
  if M.IsUndefined or M.IsNull then
    Exit;
  if not (M is TJSFunction) then
    ThrowError('TypeError: iterator.return is not a function', 0, 0);
  Args := TJSValueList.Create;
  try
    R := CallFunction(TJSFunction(M), AIterator, Args, False);
  finally
    Args.Free;
  end;
  if not R.IsObject then
    ThrowError('TypeError: iterator.return did not return an object', 0, 0);
  Result := R;
end;

procedure TJSVM.DebugPause;
begin
  if FDebugger <> nil then
    FDebugger.RequestPause;
end;

procedure TJSVM.DebugContinue;
begin
  if FDebugger <> nil then
    FDebugger.ContinueRun;
end;

procedure TJSVM.DebugStepInto;
var
  F: TJSFrame;
  Line, Col: Integer;
begin
  if FDebugger = nil then
    Exit;
  F := DebugFrameAt(0);
  if F = nil then
    Exit;
  if not F.Proto.Chunk.LineForPC(F.PC, Line, Col) then
  begin
    Line := 0;
    Col := 0;
  end;
  FDebugger.ArmStep(dsmInto, FFrames.Count, F.Proto.SourceName, Line, F.PC, 0);
end;

procedure TJSVM.DebugStepOver;
var
  F: TJSFrame;
  Line, Col: Integer;
begin
  if FDebugger = nil then
    Exit;
  F := DebugFrameAt(0);
  if F = nil then
    Exit;
  if not F.Proto.Chunk.LineForPC(F.PC, Line, Col) then
  begin
    Line := 0;
    Col := 0;
  end;
  FDebugger.ArmStep(dsmOver, FFrames.Count, F.Proto.SourceName, Line, F.PC, 0);
end;

procedure TJSVM.DebugStepOut;
var
  F: TJSFrame;
begin
  if FDebugger = nil then
    Exit;
  F := DebugFrameAt(0);
  if F = nil then
    Exit;
  FDebugger.ArmStep(dsmOut, FFrames.Count, F.Proto.SourceName, 0, F.PC, 0);
end;

// Run-to-line привязан к source текущего кадра; ожидание смены строки
// защищает от повторной паузы на строке, где уже стоим.
// EN: Run-to-line is bound to current frame source; waiting for line change prevents repeated stop on
// EN: the line we are already on.
procedure TJSVM.DebugRunToLine(ALine: Integer);
var
  F: TJSFrame;
  Line, Col: Integer;
  Source: UnicodeString;
begin
  if FDebugger = nil then
    Exit;
  F := DebugFrameAt(0);
  if F <> nil then
  begin
    if not F.Proto.Chunk.LineForPC(F.PC, Line, Col) then
    begin
      Line := 0;
      Col := 0;
    end;
    Source := F.Proto.SourceName;
  end
  else
  begin
    Line := 0;
    Source := FDebugger.CurrentSource;
  end;
  if F <> nil then
    FDebugger.ArmStep(dsmToLine, FFrames.Count, Source, Line, F.PC, ALine)
  else
    FDebugger.ArmStep(dsmToLine, FFrames.Count, Source, Line, -1, ALine);
end;

function TJSVM.DebugSourceText(const ASourceName: UnicodeString): UnicodeString;
begin
  if FDebugger = nil then
    Result := ''
  else
    Result := FDebugger.SourceText(ASourceName);
end;

function TJSVM.DebugFrameCount: Integer;
begin
  Result := FFrames.Count;
end;

// Имя кадра: именованные функции — по Proto.Name; верхний уровень — <global>,
// прочие анонимные — <anonymous>.
// EN: Frame name: named functions use Proto.Name; top level is <global>, other anonymous are
// EN: <anonymous>.
function TJSVM.DebugFrameName(AIndex: Integer): UnicodeString;
var
  F: TJSFrame;
begin
  Result := '';
  F := DebugFrameAt(AIndex);
  if (F = nil) or (F.Proto = nil) then
    Exit;
  if F.Proto.Name <> '' then
    Exit(F.Proto.Name);
  if F = FFrames.FrameAt(0) then
    Result := '<global>'
  else
    Result := '<anonymous>';
end;

function TJSVM.DebugFrameSource(AIndex: Integer): UnicodeString;
var
  F: TJSFrame;
begin
  Result := '';
  F := DebugFrameAt(AIndex);
  if (F <> nil) and (F.Proto <> nil) then
    Result := F.Proto.SourceName;
end;

function TJSVM.DebugFrameLine(AIndex: Integer): Integer;
var
  F: TJSFrame;
  Col: Integer;
begin
  Result := 0;
  F := DebugFrameAt(AIndex);
  if (F = nil) or (F.Proto = nil) then
    Exit;
  if not F.Proto.Chunk.LineForPC(F.PC, Result, Col) then
    Result := 0;
end;

function TJSVM.DebugFrameColumn(AIndex: Integer): Integer;
var
  F: TJSFrame;
  Line: Integer;
begin
  Result := 0;
  F := DebugFrameAt(AIndex);
  if (F = nil) or (F.Proto = nil) then
    Exit;
  if not F.Proto.Chunk.LineForPC(F.PC, Line, Result) then
    Result := 0;
end;

function TJSVM.DebugFrameThis(AIndex: Integer): TJSValue;
var
  F: TJSFrame;
begin
  F := DebugFrameAt(AIndex);
  if F = nil then
    Result := FHeap.Undefined
  else
    Result := F.ThisValue;
end;

// Локальные — собственные binding-и окружения кадра; object/global env
// показывают свойства своего объекта.
// EN: Locals are own bindings of frame environment; object/global env show properties of their
// EN: object.
function TJSVM.DebugLocalCount(AIndex: Integer): Integer;
var
  F: TJSFrame;
begin
  Result := 0;
  F := DebugFrameAt(AIndex);
  if (F = nil) or (F.Env = nil) then
    Exit;
  if F.Env.Kind = jekDeclarative then
    Result := F.Env.BindingCount
  else if F.Env.BindingObject <> nil then
    Result := F.Env.BindingObject.Properties.Count;
end;

function TJSVM.DebugLocalName(AIndex, AItem: Integer): UnicodeString;
var
  F: TJSFrame;
  P: TJSProperty;
begin
  Result := '';
  F := DebugFrameAt(AIndex);
  if (F = nil) or (F.Env = nil) or (AItem < 0) then
    Exit;
  if F.Env.Kind = jekDeclarative then
  begin
    if AItem < F.Env.BindingCount then
      Result := F.Env.BindingAt(AItem).Name;
  end
  else if (F.Env.BindingObject <> nil) and
    (AItem < F.Env.BindingObject.Properties.Count) then
  begin
    P := F.Env.BindingObject.Properties.PropAt(AItem);
    Result := P.Name;
  end;
end;

function TJSVM.DebugLocalValue(AIndex, AItem: Integer): TJSValue;
var
  F: TJSFrame;
  B: TJSBinding;
  P: TJSProperty;
begin
  Result := FHeap.Undefined;
  F := DebugFrameAt(AIndex);
  if (F = nil) or (F.Env = nil) or (AItem < 0) then
    Exit;
  if F.Env.Kind = jekDeclarative then
  begin
    if AItem < F.Env.BindingCount then
    begin
      B := F.Env.BindingAt(AItem).Deref;
      if B.Initialized then
        Result := B.Value;
    end;
  end
  else if (F.Env.BindingObject <> nil) and
    (AItem < F.Env.BindingObject.Properties.Count) then
  begin
    P := F.Env.BindingObject.Properties.PropAt(AItem);
    if P.Kind = jpkData then
      Result := P.Value;
  end;
end;

// Отличает реальное значение от отсутствующего binding-а и TDZ.
// EN: Distinguishes a real value from missing binding and TDZ.
function TJSVM.DebugLocalState(AIndex, AItem: Integer): TJSDebugVariableState;
var
  F: TJSFrame;
  B: TJSBinding;
  P: TJSProperty;
begin
  Result := dvsMissing;
  F := DebugFrameAt(AIndex);
  if (F = nil) or (F.Env = nil) or (AItem < 0) then
    Exit;
  if F.Env.Kind = jekDeclarative then
  begin
    if AItem < F.Env.BindingCount then
    begin
      B := F.Env.BindingAt(AItem).Deref;
      if B.Initialized then
        Result := dvsValue
      else
        Result := dvsUninitialized;
    end;
  end
  else if (F.Env.BindingObject <> nil) and
    (AItem < F.Env.BindingObject.Properties.Count) then
  begin
    P := F.Env.BindingObject.Properties.PropAt(AItem);
    Result := dvsValue;
  end;
end;

// Состояние имени в окружении кадра: missing/TDZ/value.
// EN: Name state in frame environment: missing/TDZ/value.
function TJSVM.DebugVariableState(const AName: UnicodeString;
  AFrame: Integer): TJSDebugVariableState;
var
  F: TJSFrame;
  E: TJSEnv;
  B: TJSBinding;
  Target: UnicodeString;
  I: Integer;
begin
  Result := dvsMissing;
  F := DebugFrameAt(AFrame);
  if (F = nil) or (F.Env = nil) then
    Exit;
  if (Length(AName) > 0) and (AName[1] = '#') then
  begin
    Target := DebugPrivateTarget(F, AName);
    if (Target = '') or (not F.ThisValue.IsObject) or
      (TJSObject(F.ThisValue).GetOwnProperty(PrivateBrandName(Target)) = nil) then
      Exit(dvsMissing);
    Exit(dvsValue);
  end;
  E := F.Env.ResolveBinding(AName);
  if E = nil then
    Exit(dvsMissing);
  if (E.BindingObject <> nil) and E.BindingObject.HasProperty(AName) then
    Exit(dvsValue);
  for I := 0 to E.BindingCount - 1 do
  begin
    B := E.BindingAt(I);
    if B.Name = AName then
    begin
      B := B.Deref;
      if B.Initialized then
        Exit(dvsValue)
      else
        Exit(dvsUninitialized);
    end;
  end;
end;

// private source-имя кадра -> внутренний storage-ключ (для debug API).
// EN: private source name in frame -> internal storage key (for debug API).
function TJSVM.DebugPrivateTarget(AFrame: TJSFrame;
  const AName: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  if (AFrame = nil) or (AFrame.Proto = nil) then
    Exit;
  for I := AFrame.Proto.PrivateSources.Count - 1 downto 0 do
    if AFrame.Proto.PrivateSources.NameAt(I) = AName then
      Exit(AFrame.Proto.PrivateTargets.NameAt(I));
end;

// Разрешение имени по всей цепочке окружений выбранного кадра (locals,
// closure, global). Неизвестное/неинициализированное имя даёт undefined.
// Имена вида `#x` читаются из this через сохранённый private mapping.
// EN: Resolve name along whole env chain of selected frame (locals, closure, global).
// EN: Unknown/uninitialized name yields undefined. Names like `#x` are read from this via saved
// EN: private mapping.
function TJSVM.DebugGetVariable(const AName: UnicodeString;
  AFrame: Integer): TJSValue;
var
  F: TJSFrame;
  E: TJSEnv;
  Target: UnicodeString;
begin
  F := DebugFrameAt(AFrame);
  if (F = nil) or (F.Env = nil) then
    Exit(FHeap.Undefined);
  if (Length(AName) > 0) and (AName[1] = '#') then
  begin
    Target := DebugPrivateTarget(F, AName);
    if (Target = '') or (not F.ThisValue.IsObject) then
      Exit(FHeap.Undefined);
    if TJSObject(F.ThisValue).GetOwnProperty(PrivateBrandName(Target)) = nil then
      Exit(FHeap.Undefined);
    Exit(TJSObject(F.ThisValue).Get(Target));
  end;
  E := F.Env.ResolveBinding(AName);
  if E = nil then
    Exit(FHeap.Undefined);
  try
    Result := E.GetBindingValue(AName, False);
  except
    on EJSThrow do
      Result := FHeap.Undefined;
  end;
end;

// Изменяется только существующий binding; новое имя не создаётся.
// EN: Only existing binding is changed; new name is not created.
procedure TJSVM.DebugSetVariable(const AName: UnicodeString;
  const AValue: TJSValue; AFrame: Integer);
var
  F: TJSFrame;
  E: TJSEnv;
  Target: UnicodeString;
begin
  F := DebugFrameAt(AFrame);
  if (F = nil) or (F.Env = nil) then
    raise EArgumentException.Create('DebugSetVariable: invalid frame');
  if (Length(AName) > 0) and (AName[1] = '#') then
  begin
    Target := DebugPrivateTarget(F, AName);
    if (Target = '') or (not F.ThisValue.IsObject) or
      (TJSObject(F.ThisValue).GetOwnProperty(PrivateBrandName(Target)) = nil) then
      raise EArgumentException.Create('DebugSetVariable: unknown private name ' +
        AnsiString(AName));
    TJSObject(F.ThisValue).Put(Target, AValue, False);
    Exit;
  end;
  E := F.Env.ResolveBinding(AName);
  if E = nil then
    raise EArgumentException.Create('DebugSetVariable: unknown variable ' +
      AnsiString(AName));
  E.SetMutableBinding(AName, AValue, False);
end;

// Выражение исполняется в окружении и this выбранного кадра; debug-hooks и
// GC на время вычисления подавлены.
// EN: Expression is executed in selected frame env and this; debug hooks and GC are suppressed during
// EN: evaluation.
function TJSVM.DebugEvaluate(const ASource: UnicodeString;
  AFrame: Integer): TJSValue;
var
  F: TJSFrame;
begin
  F := DebugFrameAt(AFrame);
  if (F = nil) or (F.Env = nil) then
    raise EArgumentException.Create('DebugEvaluate: invalid frame');
  Inc(FDebugSuppress);
  try
    Result := EvalInEnvEx(ASource, F.Env, '<debug eval>', F.ThisValue, False,
      F.Proto, F.VarEnv);
  finally
    Dec(FDebugSuppress);
  end;
end;

// Снимает сегмент операндного стека кадра в собственный буфер и убирает кадр
// из активного стека. Вызывается только из RunFrameCore в точках
// generator-start/yield/yield*.
// EN: Copies the frame operand-stack segment into its own buffer and removes
// the frame from the active stack. Called only from ExecuteFrameLoop at
// generator-start/yield/yield* points.
procedure TJSVM.SuspendFrame(AFrame: TJSFrame;
  AKind: TJSFrameSuspendKind; APC: Integer);
var
  I: Integer;
begin
  if AFrame.SuspendedStack = nil then
    AFrame.SuspendedStack := TJSValueList.Create;
  AFrame.SuspendedStack.Clear;
  for I := AFrame.Base to FStack.Length - 1 do
    AFrame.SuspendedStack.AddValue(FStack.ValueAt(I));
  FStack.Truncate(AFrame.Base);
  AFrame.SuspendKind := AKind;
  AFrame.SuspendPC := APC;
  AFrame.Suspended := True;
  FFrames.RemoveFrame(AFrame);
end;

// Восстанавливает стек приостановленного кадра на текущей вершине FStack.
// Абсолютные TryDepths сдвигаются на разницу Base.
// EN: Restores a suspended frame stack at the current FStack top. Absolute
// TryDepths are shifted by the Base delta.
procedure TJSVM.RestoreFrameStack(AFrame: TJSFrame);
var
  I, Delta, NewBase: Integer;
begin
  NewBase := FStack.Length;
  Delta := NewBase - AFrame.Base;
  if AFrame.TryDepths <> nil then
    for I := 0 to AFrame.TryDepths.Count - 1 do
      AFrame.TryDepths.SetDepth(I, AFrame.TryDepths.DepthAt(I) + Delta);
  if AFrame.SuspendedStack <> nil then
  begin
    for I := 0 to AFrame.SuspendedStack.Count - 1 do
      FStack.PushValue(AFrame.SuspendedStack.ValueAt(I));
    AFrame.SuspendedStack.Clear;
  end;
  AFrame.Base := NewBase;
end;

// Создаёт script-функцию из ckFunction-константы. Один путь используется
// opNewClosure и module instantiation, поэтому generator/async prototypes,
// BindSelf и arrow-this настраиваются одинаково.
// EN: Creates a script function from a ckFunction constant. Single path for
// opNewClosure and module instantiation, so generator/async prototypes,
// BindSelf, and arrow-this are configured identically.
function TJSVM.CreateClosureValue(AProto: TJSFunctionProto; AConstIndex: Integer;
  AEnv: TJSEnv; AFrame: TJSFrame; const AThis: TJSValue): TJSFunction;
var
  C: TJSConstant;
  Fn: TJSFunction;
  E: TJSEnv;
  B: TJSBinding;
  V: TJSValue;
begin
  C := AProto.Chunk.Constants.ConstantAt(AConstIndex);
  if C.Kind <> ckFunction then
    raise EJSInternalError.Create('invalid closure constant');
  Fn := TJSFunction.CreateScript(FHeap, FHeap.FunctionPrototype,
    C.FunctionProto, AEnv, C.FunctionProto.IsStrict,
    C.FunctionProto.IsArrow, C.FunctionProto.IsMethod);
  if C.FunctionProto.BindSelf then
  begin
    E := TJSEnv.CreateDeclarative(FHeap, AEnv);
    FHeap.RegisterEnv(E);
    B := E.CreateMutableBinding(C.FunctionProto.Name, False);
    B.Mutable := False;
    B.SloppySilent := True;
    B.Value := Fn;
    B.Initialized := True;
    Fn.Env := E;
  end;
  Fn.Host := Self;
  Fn.IsArrow := C.FunctionProto.IsArrow;
  Fn.IsClassConstructor := C.FunctionProto.IsClassConstructor;
  Fn.IsMethod := C.FunctionProto.IsMethod;
  Fn.IsDefaultDerived := C.FunctionProto.IsDefaultDerived;
  Fn.IsDerivedConstructor := C.FunctionProto.IsDerivedConstructor;
  if C.FunctionProto.IsGenerator and C.FunctionProto.IsAsync then
  begin
    Fn.IsConstructor := False;
    Self.EnsureAsyncGeneratorPrototype;
    Fn.Prototype := FAsyncGeneratorFunctionPrototype;
    if Fn.GetOwnProperty('prototype') <> nil then
    begin
      V := Fn.Get('prototype');
      if V is TJSObject then
        TJSObject(V).Prototype := FAsyncGeneratorPrototype;
    end;
  end
  else if C.FunctionProto.IsGenerator then
  begin
    Fn.IsConstructor := False;
    Self.EnsureGeneratorPrototype;
    Fn.Prototype := FGeneratorFunctionPrototype;
    if Fn.GetOwnProperty('prototype') <> nil then
    begin
      V := Fn.Get('prototype');
      if V is TJSObject then
        TJSObject(V).Prototype := FGeneratorPrototype;
    end;
  end
  else if C.FunctionProto.IsAsync then
  begin
    Self.EnsureAsyncFunctionPrototype;
    Fn.Prototype := FAsyncFunctionPrototype;
  end;
  if Fn.IsArrow and (AFrame <> nil) and (AFrame.FunctionValue <> nil) then
  begin
    Fn.HomeObject := AFrame.FunctionValue.HomeObject;
    if AFrame.FunctionValue.SuperFunc <> nil then
      Fn.SuperFunc := AFrame.FunctionValue.SuperFunc
    else if AFrame.FunctionValue.IsClassConstructor then
      Fn.SuperFunc := AFrame.FunctionValue;
  end;
  if Fn.IsArrow then
  begin
    if (AFrame <> nil) and (AFrame.ThisBox <> nil) then
      Fn.ArrowThisBox := AFrame.ThisBox
    else
      Fn.ArrowThis := AThis;
    if AFrame <> nil then
      Fn.ArrowNewTarget := AFrame.NewTarget
    else
      Fn.ArrowNewTarget := nil;
  end;
  FHeap.Register(Fn);
  Result := Fn;
end;

// Module instantiation создаёт hoisted-функции до evaluation модуля. В этом
// контексте нет активного кадра и arrow-this не нужен.
// EN: Module instantiation creates hoisted functions before module evaluation.
// There is no active frame and arrow-this is not needed here.
function TJSVM.CreateModuleFunction(AProto: TJSFunctionProto;
  AConstIndex: Integer; AEnv: TJSEnv): TJSValue;
begin
  Result := CreateClosureValue(AProto, AConstIndex, AEnv, nil, FHeap.Undefined);
end;

function TJSVM.RunFrameCore(AFrame: TJSFrame;
  AStopAtGeneratorStart: Boolean): TJSValue;
var
  AProto: TJSFunctionProto;
  AEnv: TJSEnv;
  AThis, ANewTarget: TJSValue;
  AFunction: TJSFunction;
  Base, PC, NextPC, A, Argc, I, Line, Col, Cmp, TryDepth: Integer;
  Op: TJSOPCode;
  V, V2, V3: TJSValue;
  Name, Key, Brand: UnicodeString;
  KeyValue: TJSValue;
  C: TJSConstant;
  Args: TJSValueList;
  Fn: TJSFunction;
  B, B2: TJSBinding;
  E: TJSEnv;
  U: Cardinal;
  Obj: TJSValue;
  SourceObj: TJSObject;
  P: TJSProperty;
  Found: Boolean;
  Handled: Boolean;
  InOpcode: Boolean;
  H: TJSHandler;
  Env: TJSEnv;
  Frame: TJSFrame;
  Iter: TJSForInIterator;
  OldCurrentEnv, OldCurrentVarEnv: TJSEnv;
  OldFPU: TFPUExceptionMask;
  Rest: TJSArray;
  Keys: TJSArray;
  Src: TJSValue;
  Len, J: Integer;
  ArrIdx: Int64;
  N1, N2: Double;
  ThisVal: TJSValue;
  CodeMem: PByte;
  CodeSize: Integer;
  ThisWasInitialized: Boolean;
  Suspended: Boolean;
  PendingThrow: TJSValue;
  PendingThrowActive: Boolean;
  DisposeState: TJSAsyncDisposeState;
  DisposeR: TJSFunction;
  PromiseVal: TJSValue;
  KeyList: TJSStringList;
  KeyName: UnicodeString;
  KeyEntry: TJSStringEntry;
  OwnProp: TJSProperty;
  Excluded: Boolean;
  Target: Integer;
  Cache: TJSPropCacheEntry;
  O: TJSObject;
  PropIndex: Integer;
  InitialFramesCount: Integer;
  NewBase: Integer;
  NewThis, NewNewTarget: TJSValue;
  NewFrame: TJSFrame;
  NewThisBox: TJSThisBox;

  // Ленивое вычисление позиции текущей инструкции: в горячем цикле Line/Col
  // обновляются только для debugger, бюджета и диагностических путей.
  // EN: Lazy current-instruction location: Line/Col are updated in the hot
  // loop only for debugger, budget, and diagnostic paths.
  procedure ResolveCurrentLine(out L, C: Integer);
  begin
    if (AProto = nil) or (AProto.Chunk = nil) or
      (not AProto.Chunk.LineForPC(PC, L, C)) then
    begin
      L := 0;
      C := 0;
    end;
  end;

  // Peephole-слияние числового сравнения со следующей opJumpIfFalse:
  // вычисляет условие над Double без создания TJSValue-boolean.
  // EN: Peephole fusion of a numeric comparison with a following
  // opJumpIfFalse: computes the condition over Double without a boolean value.
  function TryFusedCompareJump(AOp: TJSOPCode; ALeft, ARight: TJSValue;
    out ANewPC: Integer): Boolean;
  var
    N1, N2: Double;
    Condition: Boolean;
    JumpTarget: Integer;
  begin
    Result := False;
    ANewPC := 0;
    if (ALeft = nil) or (ARight = nil) or
      (ALeft.Kind <> jvkNumber) or (ARight.Kind <> jvkNumber) then
      Exit;
    N1 := ALeft.NumberValue;
    N2 := ARight.NumberValue;
    if IsNaN(N1) or IsNaN(N2) then
      Exit;
    if (FDebugger <> nil) and FDebugger.Enabled then
      Exit;
    if (CodeMem = nil) or (NextPC + 4 >= CodeSize) then
      Exit;
    if TJSOPCode(CodeMem[NextPC]) <> opJumpIfFalse then
      Exit;
    case AOp of
      opStrictEq: Condition := N1 = N2;
      opStrictNe: Condition := N1 <> N2;
      opLt: Condition := N1 < N2;
      opGt: Condition := N1 > N2;
      opLe: Condition := N1 <= N2;
      opGe: Condition := N1 >= N2;
    else
      Exit;
    end;
    if not Condition then
    begin
      JumpTarget := PLongInt(PtrUInt(CodeMem) +
        PtrUInt(NextPC + 1))^;
      if JumpTarget <= PC then
        MaybeCollect;
      ANewPC := JumpTarget;
    end
    else
      ANewPC := NextPC + JSOpSize;
    Result := True;
  end;
  // Загружает локальные переменные цикла из кадра (для trampoline-переходов).
  // EN: Loads the loop locals from a frame (for trampoline transitions).
  procedure LoadFrameState(AF: TJSFrame);
  begin
    Frame := AF;
    AProto := Frame.Proto;
    AEnv := Frame.Env;
    Env := AEnv;
    AFunction := Frame.FunctionValue;
    ANewTarget := Frame.NewTarget;
    ThisVal := Frame.ThisValue;
    if Frame.ThisBox <> nil then
      ThisVal := Frame.ThisBox.Value;
    CodeMem := PByte(AProto.Chunk.Code.Memory);
    CodeSize := AProto.Chunk.Code.Size;
    Base := Frame.Base;
    FCurrentEnv := Env;
    FCurrentVarEnv := Frame.VarEnv;
  end;

begin
  Frame := AFrame;
  InitialFramesCount := FFrames.Count;
  AProto := Frame.Proto;
  AEnv := Frame.Env;
  AThis := Frame.ThisValue;
  AFunction := Frame.FunctionValue;
  ANewTarget := Frame.NewTarget;
  Result := FHeap.Undefined;
  Env := AEnv;
  OldCurrentEnv := FCurrentEnv;
  OldCurrentVarEnv := FCurrentVarEnv;
  FCurrentEnv := Env;
  if Frame.VarEnv <> nil then
    FCurrentVarEnv := Frame.VarEnv
  else
    FCurrentVarEnv := Env;
  ThisVal := AThis;
  if Frame.ThisBox <> nil then
    ThisVal := Frame.ThisBox.Value;
  // Возобновление: вернуть операндный стек генератора и скорректировать
  // абсолютные глубины try под новую позицию FStack.
  // EN: Resume: restore the generator operand stack and shift absolute try
  // depths to the new FStack position.
  if Frame.Suspended then
  begin
    Self.RestoreFrameStack(Frame);
    Frame.Suspended := False;
  end;
  Base := Frame.Base;
  Suspended := False;
  PendingThrow := nil;
  PendingThrowActive := False;
  // Байт-код неизменен во время исполнения: читаем опкод/операнд напрямую,
  // не вызывая TJSChunk.ReadOp/ReadOperand на каждой инструкции.
  // EN: Bytecode is immutable during execution: read opcode/operand directly without calling
  // EN: TJSChunk.ReadOp/ReadOperand on every instruction.
  CodeMem := PByte(AProto.Chunk.Code.Memory);
  CodeSize := AProto.Chunk.Code.Size;
  // ES5-арифметика должна давать IEEE Infinity/NaN, а не Pascal FPU traps
  // (1/0, 0/0, Math.sqrt(-1), overflow в Math.exp и т.п.).
  // EN: ES5 arithmetic must produce IEEE Infinity/NaN, not Pascal FPU traps (1/0, 0/0, Math.sqrt(-1),
  // EN: overflow in Math.exp, etc.).
  OldFPU := GetExceptionMask;
  SetExceptionMask(OldFPU + [exInvalidOp, exDenormalized, exZeroDivide,
    exOverflow, exUnderflow, exPrecision]);
  try
    if not Frame.EntryChecked then
    begin
      Frame.EntryChecked := True;
      DebugCheckFunctionEntry(AProto, Frame);
    end;
    MaybeCollect;
  PC := Frame.PC;
  // Подготовка возобновления после yield/yield*/generator-start.
  // EN: Resume preparation after yield/yield*/generator-start.
  if Frame.SuspendKind <> fskNone then
  begin
    case Frame.SuspendKind of
      fskGeneratorStart:
        begin
          PC := Frame.SuspendNextPC;
          Frame.ResumeKind := grkNext;
        end;
      fskYield:
        begin
          if Frame.ResumeKind = grkThrow then
          begin
            PC := Frame.YieldPC;
            PendingThrow := Frame.ResumeValue;
            PendingThrowActive := True;
          end
          else
          begin
            if Frame.ResumeValue <> nil then
              Push(Frame.ResumeValue)
            else
              Push(FHeap.Undefined);
            if Frame.ResumeKind = grkReturn then
              Frame.ReturnResume := True;
            PC := Frame.SuspendNextPC;
          end;
        end;
      fskYieldStar:
        PC := Frame.SuspendPC;
      fskAwait:
        begin
          if Frame.ResumeKind = grkThrow then
          begin
            PC := Frame.YieldPC;
            PendingThrow := Frame.ResumeValue;
            PendingThrowActive := True;
          end
          else
          begin
            if Frame.ResumeValue <> nil then
              Push(Frame.ResumeValue)
            else
              Push(FHeap.Undefined);
            PC := Frame.SuspendNextPC;
          end;
        end;
      fskAsyncYieldStarYield:
        begin
          if Frame.ResumeValue <> nil then
            Push(Frame.ResumeValue)
          else
            Push(FHeap.Undefined);
          PC := Frame.SuspendNextPC;
        end;
    end;
    Frame.SuspendKind := fskNone;
  end;
  Frame.PC := PC;
  while True do
  begin
    Handled := False;
    InOpcode := False;
    // Один try на серию инструкций: EJSThrow из opcode ищется по текущему PC.
    // Подготовка инструкции (debug/budget) идёт с InOpcode=False и не может
    // быть перехвачена JS-обработчиком текущего кадра.
    // EN: One try for an instruction sequence: EJSThrow from opcode is looked up by current PC.
    // EN: Instruction preparation (debug/budget) runs with InOpcode=False and cannot be caught by current
    // EN: frame JS handler.
    try
      while True do
      begin
        InOpcode := False;
        Frame.PC := PC;
        if (CodeMem = nil) or (PC < 0) or (PC >= CodeSize) then
          Op := opNop
        else
          Op := TJSOPCode(CodeMem[PC]);
        if (CodeMem = nil) or (PC + 4 >= CodeSize) then
          A := 0
        else
          A := PLongInt(PtrUInt(CodeMem) + PtrUInt(PC + 1))^;
        NextPC := PC + JSOpSize;
        {$IFDEF JS_OP_PROFILE}
        Inc(FOpProfile[Ord(Op)]);
        if (FProfileLastOp >= 0) and (FProfileLastProto = AProto) and
          (FProfileDepth = FFrames.Count) and (PC = FProfileExpectedPC) then
          Inc(FPairProfile[FProfileLastOp, Ord(Op)]);
        FProfileLastOp := Ord(Op);
        FProfileLastProto := AProto;
        FProfileExpectedPC := NextPC;
        FProfileDepth := FFrames.Count;
        Inc(FProfileTotal);
        {$ENDIF}
        if FProfileEnabled then
        begin
          Inc(FProfileOpCount[Ord(Op)]);
          Inc(FProfileTotalCount);
          if (FProfileSampleInterval > 0) and (FOnProfileSample <> nil) then
          begin
            Inc(FProfileSampleCounter);
            if FProfileSampleCounter >= FProfileSampleInterval then
            begin
              FProfileSampleCounter := 0;
              ResolveCurrentLine(Line, Col);
              Inc(FProfileSamples);
              FOnProfileSample(AProto.SourceName, Line, Col, AProto.Name,
                Op, FFrames.Count);
            end;
          end;
        end;
        // Inline-проверка вместо вызова DebugActive на каждой инструкции:
        // при выключенном отладчике достаточно проверить nil/Enabled/Suppress.
        // EN: Inline check instead of DebugActive call on every instruction: when debugger is off it is
        // EN: enough to check nil/Enabled/Suppress.
        if (FDebugger <> nil) and FDebugger.Enabled and
          (FDebugSuppress = 0) and (not FDebugger.Paused) then
        begin
          ResolveCurrentLine(Line, Col);
          DebugCheckInstruction(AProto, Frame, PC, Line, Col);
        end;
        if FBudgetActive or (FCancelRequested <> 0) then
        begin
          ResolveCurrentLine(Line, Col);
          CheckExecutionBudget(Line, Col);
        end;
        InOpcode := True;
        if PendingThrowActive then
        begin
          PendingThrowActive := False;
          ResolveCurrentLine(Line, Col);
          DebugExceptionStop(PendingThrow, Line, Col);
          FExceptionActive := True;
          raise EJSThrow.Create('uncaught exception', PendingThrow, Line, Col);
        end;
        case Op of
        opNop:
          ;
        opLoadUndefined:
          Push(FHeap.Undefined);
        opLoadNull:
          Push(FHeap.Null);
        opLoadTrue:
          Push(FHeap.TrueValue);
        opLoadFalse:
          Push(FHeap.FalseValue);
        opLoadThis:
          begin
            if (Frame.ThisBox <> nil) and Frame.ThisBox.Uninitialized then
              ThrowError('ReferenceError: this is not initialized', Line, Col);
            if Frame.ThisBox <> nil then
              Push(Frame.ThisBox.Value)
            else
              Push(ThisVal);
          end;
        opLoadArgument:
          begin
            if (Frame.Arguments <> nil) and (A >= 0) and
              (A < Frame.Arguments.Count) then
              Push(Frame.Arguments.ValueAt(A))
            else
              Push(FHeap.Undefined);
          end;
        opLoadRest:
          begin
            Rest := FHeap.NewArray(FHeap.ArrayPrototype);
            if Frame.Arguments <> nil then
              for J := A to Frame.Arguments.Count - 1 do
                Rest.Put(IntToStr(Rest.LengthValue),
                  Frame.Arguments.ValueAt(J), False);
            Push(Rest);
          end;
        opLoadSuperProp:
          begin
            if (Frame.FunctionValue = nil) or
              (Frame.FunctionValue.HomeObject = nil) then
              ThrowError('TypeError: invalid super reference', Line, Col);
            if Frame.FunctionValue.HomeObject.Prototype = nil then
              Push(FHeap.Undefined)
            else
              Push(Frame.FunctionValue.HomeObject.Prototype.GetWithReceiver(
                AProto.Chunk.Constants.ConstantAt(A).Name, ThisVal));
          end;
        opLoadSuperPropDyn:
          begin
            Key := Pop.PropertyKey;
            if (Frame.FunctionValue = nil) or
              (Frame.FunctionValue.HomeObject = nil) then
              ThrowError('TypeError: invalid super reference', Line, Col);
            if Frame.FunctionValue.HomeObject.Prototype = nil then
              Push(FHeap.Undefined)
            else
              Push(Frame.FunctionValue.HomeObject.Prototype.GetWithReceiver(
                Key, ThisVal));
          end;
        opPutSuperProp:
          begin
            V := Pop;
            if (Frame.FunctionValue = nil) or
              (Frame.FunctionValue.HomeObject = nil) or
              (Frame.FunctionValue.HomeObject.Prototype = nil) then
              ThrowError('TypeError: invalid super reference', Line, Col);
            Frame.FunctionValue.HomeObject.Prototype.SetWithReceiver(
              AProto.Chunk.Constants.ConstantAt(A).Name, V, ThisVal,
              AProto.IsStrict);
            Push(V);
          end;
        opPutSuperPropDyn:
          begin
            V := Pop;
            Key := Pop.PropertyKey;
            if (Frame.FunctionValue = nil) or
              (Frame.FunctionValue.HomeObject = nil) or
              (Frame.FunctionValue.HomeObject.Prototype = nil) then
              ThrowError('TypeError: invalid super reference', Line, Col);
            Frame.FunctionValue.HomeObject.Prototype.SetWithReceiver(Key, V,
              ThisVal, AProto.IsStrict);
            Push(V);
          end;
        opLoadNewTarget:
          begin
            if Frame.NewTarget = nil then
              Push(FHeap.Undefined)
            else
              Push(Frame.NewTarget);
          end;
        opLoadConst:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            case C.Kind of
              ckValue:
                Push(C.Value);
              ckRegExp:
                begin
                  Iter := nil;
                  V := CreateRegExp(FHeap, C.RegExpPattern, C.RegExpFlags);
                  FHeap.Register(V);
                  Push(V);
                end;
            else
              ThrowError('internal: invalid constant', Line, Col);
            end;
          end;
        opLoadName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            Push(Env.GetBindingValueId(C.NameId, AProto.IsStrict));
          end;
        opStoreName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := Pop;
            Env.SetMutableBindingId(C.NameId, V, AProto.IsStrict);
            Push(V);
          end;
        opLoadSlot:
          begin
            V := Frame.Slots.ValueAt(A);
            if V = nil then
              Push(FHeap.Undefined)
            else
              Push(V);
          end;
        opStoreSlot:
          begin
            V := Pop;
            Frame.Slots.SetValueAt(A, V);
            Push(V);
          end;
        opLoadSlot2:
          begin
            V := Frame.Slots.ValueAt(A and $FFFF);
            if V = nil then
              V := FHeap.Undefined;
            V2 := Frame.Slots.ValueAt((Cardinal(A) shr 16) and $FFFF);
            if V2 = nil then
              V2 := FHeap.Undefined;
            Push(V);
            Push(V2);
          end;
        opStoreSlotPop:
          begin
            V := Pop;
            Frame.Slots.SetValueAt(A, V);
          end;
        opStoreSlotConstPop:
          begin
            C := AProto.Chunk.Constants.ConstantAt((Cardinal(A) shr 16) and $FFFF);
            Frame.Slots.SetValueAt(A and $FFFF, C.Value);
          end;
        opStoreSlotCompletion:
          begin
            V := Pop;
            Frame.Slots.SetValueAt(A, V);
            Frame.Completion := V;
            Frame.CompletionCurrent := True;
          end;
        opAddSlot:
          begin
            V := Pop;
            V2 := Frame.Slots.ValueAt(A);
            if V2 = nil then
              V2 := FHeap.Undefined;
            if (V2.Kind = jvkNumber) and (V.Kind = jvkNumber) then
              Push(FHeap.NewNumber(V2.NumberValue + V.NumberValue))
            else
              Push(AddValues(V, V2));
          end;
        opAddSlot2:
          begin
            V := Frame.Slots.ValueAt(A and $FFFF);
            if V = nil then
              V := FHeap.Undefined;
            V2 := Frame.Slots.ValueAt((Cardinal(A) shr 16) and $FFFF);
            if V2 = nil then
              V2 := FHeap.Undefined;
            if (V2.Kind = jvkNumber) and (V.Kind = jvkNumber) then
              Push(FHeap.NewNumber(V.NumberValue + V2.NumberValue))
            else
              Push(AddValues(V, V2));
          end;
        opResolveRefName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            E := Env.ResolveBindingEx(C.NameId, B);
            if E = nil then
              V := TJSNameReference.Create(FHeap, FHeap.ObjectPrototype, nil,
                nil, 0, C.NameId, C.Name)
            else
              V := TJSNameReference.Create(FHeap, FHeap.ObjectPrototype, E, B,
                E.Version, C.NameId, C.Name);
            FHeap.Register(V);
            Push(V);
          end;
        opGetRefValue:
          begin
            V := Peek(0);
            if not (V is TJSNameReference) then
              ThrowError('internal: expected name reference', Line, Col);
            if TJSNameReference(V).RefEnv = nil then
              ThrowError('ReferenceError: ' + AnsiString(
                TJSNameReference(V).RefName) + ' is not defined', Line, Col);
            Push(TJSNameReference(V).ReadValue(AProto.IsStrict));
          end;
        opPutRefName:
          begin
            V := Pop;
            V2 := Pop;
            if not (V2 is TJSNameReference) then
              ThrowError('internal: expected name reference', Line, Col);
            if TJSNameReference(V2).RefEnv = nil then
            begin
              if AProto.IsStrict then
                ThrowError('ReferenceError: ' + AnsiString(
                  TJSNameReference(V2).RefName) + ' is not defined', Line, Col);
              FHeap.Global.Put(TJSNameReference(V2).RefName, V, False);
            end
            else
              TJSNameReference(V2).WriteValue(V, AProto.IsStrict);
            Push(V);
          end;
        opPutRefKeepOld:
          begin
            V := Pop;
            V2 := Pop;
            V3 := Pop;
            if not (V3 is TJSNameReference) then
              ThrowError('internal: expected name reference', Line, Col);
            if TJSNameReference(V3).RefEnv = nil then
            begin
              if AProto.IsStrict then
                ThrowError('ReferenceError: ' + AnsiString(
                  TJSNameReference(V3).RefName) + ' is not defined', Line, Col);
              FHeap.Global.Put(TJSNameReference(V3).RefName, V, False);
            end
            else
              TJSNameReference(V3).WriteValue(V, AProto.IsStrict);
            Push(V2);
          end;
        opDeclareVar:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            if Env.Kind = jekGlobal then
            begin
              if not Env.BindingObject.HasProperty(C.Name) then
                Env.BindingObject.DefineDataProperty(C.Name, FHeap.Undefined,
                  True, True, False);
            end
            else
            begin
              B := Env.CreateMutableBindingId(C.NameId, False);
              if not B.Initialized then
              begin
                B.Value := FHeap.Undefined;
                B.Initialized := True;
              end;
            end;
          end;
        opDeclareBodyVar:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            B := Env.CreateMutableBindingId(C.NameId, False);
            if not B.Initialized then
            begin
              if (Env.Outer <> nil) and Env.Outer.HasOwnBindingId(C.NameId) then
                B.Value := Env.Outer.GetBindingValueId(C.NameId, False)
              else
                B.Value := FHeap.Undefined;
              B.Initialized := True;
            end;
          end;
        opDeclareEvalVar:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            E := Frame.VarEnv;
            if E = nil then
              E := Env;
            if E.Kind = jekGlobal then
            begin
              if not E.BindingObject.HasProperty(C.Name) then
                E.BindingObject.DefineDataProperty(C.Name, FHeap.Undefined,
                  True, True, True);
            end
            else
            begin
              B := E.CreateMutableBindingId(C.NameId, False);
              if not B.Initialized then
              begin
                B.Value := FHeap.Undefined;
                B.Initialized := True;
              end;
            end;
          end;
        opPushLexScope:
          begin
            if Frame.EnvStack = nil then
              Frame.EnvStack := TJSEnvList.Create;
            Frame.EnvStack.AddEnv(Env);
            Env := TJSEnv.CreateDeclarative(FHeap, Env);
            FHeap.RegisterEnv(Env);
            Frame.Env := Env;
            FCurrentEnv := Env;
          end;
        opPushVarEnv:
          begin
            if Frame.EnvStack = nil then
              Frame.EnvStack := TJSEnvList.Create;
            Frame.EnvStack.AddEnv(Env);
            Env := TJSEnv.CreateDeclarative(FHeap, Env);
            FHeap.RegisterEnv(Env);
            Frame.Env := Env;
            Frame.VarEnv := Env;
            FCurrentEnv := Env;
            FCurrentVarEnv := Env;
          end;
        opRenewLexScope:
          begin
            if (Env = nil) or (Env.Kind <> jekDeclarative) then
              ThrowError('internal: renew scope without lexical env', Line, Col);
            E := TJSEnv.CreateDeclarative(FHeap, Env.Outer);
            FHeap.RegisterEnv(E);
            for I := 0 to Env.BindingCount - 1 do
            begin
              B := Env.BindingAt(I);
              B2 := E.CreateMutableBindingId(B.NameId, B.Deletable);
              B2.Value := B.Value;
              B2.Mutable := B.Mutable;
              B2.SloppySilent := B.SloppySilent;
              B2.Initialized := B.Initialized;
              B2.AliasBinding := B.AliasBinding;
              B2.AliasEnv := B.AliasEnv;
            end;
            if (Frame.EnvStack = nil) or (Frame.EnvStack.Count = 0) then
              ThrowError('internal: renew scope underflow', Line, Col);
            Frame.EnvStack.SetEnvAt(Frame.EnvStack.Count - 1, E);
            Frame.Env := E;
            FCurrentEnv := E;
            Env := E;
          end;
        opDeclareLet, opDeclareConst:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            B := Env.CreateMutableBindingId(C.NameId, False);
            B.Mutable := Op = opDeclareLet;
            B.Initialized := False;
          end;
        opInitializeName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := Pop;
            Env.InitializeBindingId(C.NameId, V);
          end;
        opDeleteName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            Push(FHeap.NewBoolean(Env.DeleteBindingId(C.NameId)));
          end;
        opPop:
          Pop;
        opDup:
          Push(Peek(0));
        opDup2:
          begin
            V := Peek(1);
            V2 := Peek(0);
            Push(V);
            Push(V2);
          end;
        opSwap:
          begin
            V := Peek(0);
            V2 := Peek(1);
            V3 := V;
            FStack.SetValueAt(FStack.Length - 1, V2);
            FStack.SetValueAt(FStack.Length - 2, V3);
          end;
        opSwapUnder:
          begin
            V := FStack.ValueAt(FStack.Length - 3);
            V2 := FStack.ValueAt(FStack.Length - 2);
            FStack.SetValueAt(FStack.Length - 3, V2);
            FStack.SetValueAt(FStack.Length - 2, V);
          end;
        opRot4:
          begin
            V := FStack.ValueAt(FStack.Length - 4);
            V2 := FStack.ValueAt(FStack.Length - 3);
            V3 := FStack.ValueAt(FStack.Length - 2);
            FStack.SetValueAt(FStack.Length - 4, V3);
            FStack.SetValueAt(FStack.Length - 3, V);
            FStack.SetValueAt(FStack.Length - 2, V2);
          end;
        opNewObject:
          Push(FHeap.NewObject(FHeap.ObjectPrototype));
        opNewArray:
          Push(FHeap.NewArray(FHeap.ArrayPrototype));
        opArrayAppend:
          begin
            V := Pop;
            Obj := Pop;
            if not (Obj is TJSArray) then
              ThrowError('internal: array append target', Line, Col);
            TJSArray(Obj).Put(IntToStr(TJSArray(Obj).LengthValue), V, False);
          end;
        opArrayHole:
          begin
            Obj := Peek(0);
            if not (Obj is TJSArray) then
              ThrowError('internal: array hole target', Line, Col);
            TJSArray(Obj).SetLengthValue(FHeap.NewNumber(
              TJSArray(Obj).LengthValue + 1));
          end;
        opArraySpread:
          begin
            V := Pop;
            Obj := Peek(0);
            if not (Obj is TJSArray) then
              ThrowError('internal: array spread target', Line, Col);
            if V is TJSArray then
            begin
              for I := 0 to Integer(TJSArray(V).LengthValue) - 1 do
                TJSArray(Obj).Put(IntToStr(TJSArray(Obj).LengthValue),
                  TJSArray(V).Get(IntToStr(I)), False);
            end
            else if V.IsString then
            begin
              for I := 1 to Length(V.StringValue) do
                TJSArray(Obj).Put(IntToStr(TJSArray(Obj).LengthValue),
                  FHeap.NewString(Copy(V.StringValue, I, 1)), False);
            end
            else if V.IsObject then
            begin
              SourceObj := TJSObject(V);
              V2 := SourceObj.Get(FHeap.SymbolIterator.StringValue);
              if V2 is TJSFunction then
              begin
                // Настоящий iterable (включая генераторы) разворачивается по
                // протоколу; array-like fallback сохранён для совместимости.
                // EN: A real iterable (including generators) is expanded via
                // the protocol; the array-like fallback is kept for
                // compatibility.
                V2 := Self.GetIterator(V);
                while True do
                begin
                  V3 := Self.IteratorStep(V2, Found);
                  if Found then
                    Break;
                  TJSArray(Obj).Put(IntToStr(TJSArray(Obj).LengthValue), V3,
                    False);
                end;
              end
              else
              begin
                Argc := Trunc(SourceObj.Get('length').ToNumber);
                for I := 0 to Argc - 1 do
                  if SourceObj.HasProperty(IntToStr(I)) then
                    TJSArray(Obj).Put(IntToStr(TJSArray(Obj).LengthValue),
                      SourceObj.Get(IntToStr(I)), False);
              end;
            end
            else
              ThrowError('TypeError: value is not iterable', Line, Col);
          end;
        opSpreadObject:
          begin
            V := Pop;
            Obj := Peek(0);
            if not (Obj is TJSObject) then
              ThrowError('internal: object spread target', Line, Col);
            if V.IsObject then
            begin
              SourceObj := TJSObject(V);
              for I := 0 to SourceObj.Properties.Count - 1 do
              begin
                P := SourceObj.Properties.PropAt(I);
                if P.Enumerable then
                  TJSObject(Obj).Put(P.Name, SourceObj.Get(P.Name), False);
              end;
            end
            else if not (V.IsUndefined or V.IsNull) then
              ThrowError('TypeError: object spread source', Line, Col);
          end;
        opArrayRest:
          begin
            Src := Pop;
            Rest := FHeap.NewArray(FHeap.ArrayPrototype);
            if Src is TJSArray then
            begin
              Len := Integer(TJSArray(Src).LengthValue);
              for J := A to Len - 1 do
              begin
                if TJSArray(Src).HasProperty(IntToStr(J)) then
                  Rest.Put(IntToStr(Rest.LengthValue),
                    TJSArray(Src).Get(IntToStr(J)), False)
                else
                  Rest.Put(IntToStr(Rest.LengthValue), FHeap.Undefined, False);
              end;
            end
            else if Src.IsString then
            begin
              Len := Length(Src.StringValue);
              for J := A to Len - 1 do
                if J < Len then
                  Rest.Put(IntToStr(Rest.LengthValue),
                    FHeap.NewString(Copy(Src.StringValue, J + 1, 1)), False);
            end
            else if Src.IsObject then
            begin
              Len := Trunc(TJSObject(Src).Get('length').ToNumber);
              for J := A to Len - 1 do
              begin
                if TJSObject(Src).HasProperty(IntToStr(J)) then
                  Rest.Put(IntToStr(Rest.LengthValue),
                    TJSObject(Src).Get(IntToStr(J)), False)
                else
                  Rest.Put(IntToStr(Rest.LengthValue), FHeap.Undefined, False);
              end;
            end
            else if (Src.IsUndefined or Src.IsNull) then
              ThrowError('TypeError: cannot destructure null or undefined',
                Line, Col)
            else
              ThrowError('TypeError: value is not iterable', Line, Col);
            Push(Rest);
          end;
        opObjectRest:
          begin
            V := Pop;
            Src := Pop;
            if not (V is TJSArray) then
              ThrowError('internal: object rest keys', Line, Col);
            Keys := TJSArray(V);
            if (Src = nil) or Src.IsUndefined or Src.IsNull then
              ThrowError('TypeError: cannot destructure null or undefined',
                Line, Col);
            Obj := FHeap.NewObject(FHeap.ObjectPrototype);
            if Src.IsString then
            begin
              // ToObject для строки: собственные enumerable-индексы.
              for I := 0 to Length(Src.StringValue) - 1 do
              begin
                KeyName := UnicodeString(IntToStr(I));
                Excluded := False;
                for J := 0 to Integer(Keys.LengthValue) - 1 do
                  if Keys.Get(IntToStr(J)).ToString = KeyName then
                  begin
                    Excluded := True;
                    Break;
                  end;
                if not Excluded then
                  TJSObject(Obj).DefineDataProperty(KeyName,
                    FHeap.NewString(Copy(Src.StringValue, I + 1, 1)),
                    True, True, True);
              end;
            end
            else if Src.IsObject then
            begin
              SourceObj := TJSObject(Src);
              KeyList := TJSStringList.Create;
              try
                SourceObj.CollectOwnKeys(KeyList);
                for I := 0 to KeyList.Count - 1 do
                begin
                  KeyName := KeyList.NameAt(I);
                  Excluded := False;
                  for J := 0 to Integer(Keys.LengthValue) - 1 do
                    if Keys.Get(IntToStr(J)).ToString = KeyName then
                    begin
                      Excluded := True;
                      Break;
                    end;
                  if Excluded then
                    Continue;
                  OwnProp := SourceObj.GetOwnProperty(KeyName);
                  if (OwnProp = nil) or (not OwnProp.Enumerable) then
                    Continue;
                  V2 := SourceObj.Get(KeyName);
                  TJSObject(Obj).DefineDataProperty(KeyName, V2, True, True,
                    True);
                end;
              finally
                for I := 0 to KeyList.Count - 1 do
                begin
                  KeyEntry := TJSStringEntry(KeyList[I]);
                  KeyEntry.Free;
                end;
                KeyList.Free;
              end;
            end;
            // Number/Boolean/BigInt/Symbol примитивы не имеют собственных
            // enumerable-свойств: результат — пустой объект.
            Push(Obj);
          end;
        opDestructGetIterator:
          begin
            V := Pop;
            Push(DestructGetIterator(V));
          end;
        opDestructStep:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := Env.GetBindingValueId(C.NameId, False);
            DestructStep(V, True, Found, V2);
            Push(V2);
          end;
        opDestructSkipStep:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := Env.GetBindingValueId(C.NameId, False);
            DestructStep(V, False, Found, V2);
          end;
        opDestructRest:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := Env.GetBindingValueId(C.NameId, False);
            Push(DestructRestValue(V));
          end;
        opDestructCloseNormal:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := Env.GetBindingValueId(C.NameId, False);
            DestructClose(V, False);
          end;
        opDestructCloseAbrupt:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := Env.GetBindingValueId(C.NameId, False);
            DestructClose(V, True);
          end;
        opDestructToPropertyKey:
          begin
            V := Pop;
            Push(FHeap.NewString(V.PropertyKey));
          end;
        opRequireCoercible:
          begin
            V := Pop;
            if (V = nil) or V.IsUndefined or V.IsNull then
              ThrowError('TypeError: cannot destructure null or undefined',
                Line, Col);
          end;
        opNewClosure:
          begin
            Fn := CreateClosureValue(AProto, A, Env, Frame, ThisVal);
            Push(Fn);
          end;
        opInitClass:
          begin
            V := Pop;
            Obj := Pop;
            if (not V.IsObject) or (not (Obj.IsObject or Obj.IsNull)) then
              ThrowError('TypeError: invalid class prototype', Line, Col);
            if Obj.IsNull then
            begin
              TJSObject(V).Prototype := FHeap.FunctionPrototype;
              V2 := TJSObject(V).Get('prototype');
              if V2.IsObject then
                TJSObject(V2).Prototype := nil;
            end
            else
            begin
              TJSObject(V).Prototype := TJSObject(Obj);
              V2 := TJSObject(Obj).Get('prototype');
              if V2.IsObject then
                TJSObject(TJSObject(V).Get('prototype')).Prototype :=
                  TJSObject(V2);
            end;
            Push(V);
          end;
        opSetClassFields:
          begin
            V := Pop;
            Obj := Pop;
            if (not Obj.IsObject) or (not (V is TJSFunction)) then
              ThrowError('TypeError: invalid class field initializer', Line, Col);
            TJSFunction(Obj).FieldInitializer := TJSFunction(V);
            V2 := TJSObject(Obj).Get('prototype');
            if V2.IsObject then
              TJSFunction(V).HomeObject := TJSObject(V2);
            Push(Obj);
          end;
        opSetClassHomeObject:
          begin
            if not (Peek(0) is TJSFunction) then
              ThrowError('TypeError: invalid class constructor home', Line, Col);
            V2 := TJSObject(Peek(0)).Get('prototype');
            if V2.IsObject then
              TJSFunction(Peek(0)).HomeObject := TJSObject(V2);
          end;
        opSetHomeObject:
          begin
            if (not Peek(1).IsObject) or (not (Peek(0) is TJSFunction)) then
              ThrowError('TypeError: invalid static block home', Line, Col);
            TJSFunction(Peek(0)).HomeObject := TJSObject(Peek(1));
          end;
        opSetFunctionNameConst:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            Self.ApplyFunctionNameValue(Peek(0), C.Value, 0);
          end;
        opSetFunctionNameUnder:
          begin
            V := Peek(0);
            V2 := Peek(1);
            Self.ApplyFunctionNameValue(V, V2, A);
          end;
        opFreezeObject:
          begin
            V := Peek(0);
            if V.IsObject then
            begin
              SourceObj := TJSObject(V);
              SourceObj.PreventExtensions;
              if SourceObj is TJSArray then
                TJSArray(SourceObj).LengthWritable := False;
              for I := 0 to SourceObj.Properties.Count - 1 do
              begin
                P := SourceObj.Properties.PropAt(I);
                P.Configurable := False;
                if P.Kind = jpkData then
                  P.Writable := False;
              end;
            end;
          end;
        opPushScope:
          begin
            Obj := Pop;
            if not Obj.IsObject then
            begin
              if Obj.IsUndefined or Obj.IsNull then
                ThrowError('TypeError: with on null/undefined', Line, Col);
              Obj := FHeap.NewObject(FHeap.ObjectPrototype);
            end;
            if Frame.EnvStack = nil then
              Frame.EnvStack := TJSEnvList.Create;
            Frame.EnvStack.AddEnv(Env);
            Env := TJSEnv.CreateObjectEnv(FHeap, TJSObject(Obj), Env);
            FHeap.RegisterEnv(Env);
            Frame.Env := Env;
            FCurrentEnv := Env;
          end;
        opPopScope:
          begin
            if (Frame.EnvStack = nil) or (Frame.EnvStack.Count = 0) then
              ThrowError('internal: scope stack underflow', Line, Col);
            if (Frame.Env <> nil) and (Frame.Env = Frame.VarEnv) then
            begin
              Frame.VarEnv := Frame.Env.Outer;
              FCurrentVarEnv := Frame.VarEnv;
            end;
            Env := Frame.EnvStack.EnvAt(Frame.EnvStack.Count - 1);
            Frame.EnvStack.Delete(Frame.EnvStack.Count - 1);
            Frame.Env := Env;
            FCurrentEnv := Env;
          end;
        opForInInit:
          begin
            Obj := Pop;
            Iter := TJSForInIterator.Create(FHeap);
            FHeap.Register(Iter);
            if Obj.IsObject then
            begin
              Iter.Source := TJSObject(Obj);
              CollectForInNames(TJSObject(Obj), Iter.Names);
            end;
            Push(Iter);
          end;
        opForInNext:
          begin
            V := Peek(0);
            if not (V is TJSForInIterator) then
              ThrowError('internal: invalid for-in iterator', Line, Col);
            Iter := TJSForInIterator(V);
            Found := False;
            while Iter.Index < Iter.Names.Count do
            begin
              // Свойство могло быть удалено во время перечисления — тогда
              // оно уже не посещается.
              // EN: Property may have been deleted during enumeration — then it must not be visited.
              if (Iter.Source = nil) or
                Iter.Source.HasProperty(Iter.Names.NameAt(Iter.Index)) then
              begin
                Push(FHeap.NewString(Iter.Names.NameAt(Iter.Index)));
                Inc(Iter.Index);
                Found := True;
                Break;
              end;
              Inc(Iter.Index);
            end;
            if not Found then
            begin
              Pop;
              PC := A;
              Continue;
            end;
          end;
        opForOfInit:
          begin
            V := Pop;
            Push(GetIterator(V));
          end;
        opForOfNext:
          begin
            V := Peek(0);
            if not V.IsObject then
              ThrowError('internal: invalid for-of iterator', Line, Col);
            V2 := IteratorStep(V, Found);
            if Found then
            begin
              Pop;
              PC := A;
              Continue;
            end;
            Push(V2);
          end;
        opForOfClose:
          begin
            V := Pop;
            if V.IsObject then
            begin
              V2 := TJSObject(V).Get('return');
              if V2 is TJSFunction then
              begin
                Args := AcquireArgsList;
                try
                  CallFunction(TJSFunction(V2), V, Args, False);
                finally
                  ReleaseArgsList(Args);
                end;
              end;
            end;
          end;
        opGetAsyncIterator:
          begin
            V := Pop;
            Push(Self.GetAsyncIterator(V));
          end;
        opAsyncIteratorClose:
          begin
            V := Pop;
            if V.IsObject then
            begin
              V2 := TJSObject(V).Get('return');
              if V2.IsUndefined or V2.IsNull then
              begin
                Obj := FHeap.NewObject(FHeap.ObjectPrototype);
                TJSObject(Obj).DefineDataProperty('done', FHeap.TrueValue, True,
                  True, True);
                Push(Obj);
              end
              else if V2 is TJSFunction then
              begin
                Args := AcquireArgsList;
                try
                  V3 := CallFunction(TJSFunction(V2), V, Args, False);
                finally
                  ReleaseArgsList(Args);
                end;
                if not V3.IsObject then
                  ThrowError('TypeError: iterator.return did not return an object',
                    Line, Col);
                Push(V3);
              end
              else
                ThrowError('TypeError: iterator.return is not a function',
                  Line, Col);
            end
            else
              Push(FHeap.Undefined);
          end;
        opPutGetter, opPutSetter:
          begin
            Name := AProto.Chunk.Constants.ConstantAt(A).Name;
            V := Pop;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('TypeError: invalid object in accessor literal', Line, Col);
            if V is TJSFunction then
              TJSFunction(V).HomeObject := TJSObject(Obj);
            P := TJSObject(Obj).GetOwnProperty(Name);
            if (P <> nil) and (P.Kind = jpkAccessor) then
            begin
              if Op = opPutGetter then
                P.Getter := V
              else
                P.Setter := V;
            end
            else if Op = opPutGetter then
              TJSObject(Obj).DefineAccessorProperty(Name, V, nil, True, True)
            else
              TJSObject(Obj).DefineAccessorProperty(Name, nil, V, True, True);
          end;
        opDefineMethod, opDefineGetter, opDefineSetter:
          begin
            Name := AProto.Chunk.Constants.ConstantAt(A).Name;
            V := Pop;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('TypeError: invalid class home object', Line, Col);
            if V is TJSFunction then
              TJSFunction(V).HomeObject := TJSObject(Obj);
            if Op = opDefineMethod then
              TJSObject(Obj).DefineDataProperty(Name, V, True, False, True)
            else
            begin
              P := TJSObject(Obj).GetOwnProperty(Name);
              if (P <> nil) and (P.Kind = jpkAccessor) then
              begin
                if Op = opDefineGetter then
                  TJSObject(Obj).DefineAccessorProperty(Name, V, P.Setter,
                    False, True)
                else
                  TJSObject(Obj).DefineAccessorProperty(Name, P.Getter, V,
                    False, True);
              end
              else if Op = opDefineGetter then
                TJSObject(Obj).DefineAccessorProperty(Name, V, nil, False, True)
              else
                TJSObject(Obj).DefineAccessorProperty(Name, nil, V, False, True);
            end;
          end;
        opDefineMethodDyn, opDefineGetterDyn, opDefineSetterDyn:
          begin
            V := Pop;
            Key := Pop.PropertyKey;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('TypeError: invalid class home object', Line, Col);
            if V is TJSFunction then
              TJSFunction(V).HomeObject := TJSObject(Obj);
            if Op = opDefineMethodDyn then
              TJSObject(Obj).DefineDataProperty(Key, V, True, False, True)
            else
            begin
              P := TJSObject(Obj).GetOwnProperty(Key);
              if (P <> nil) and (P.Kind = jpkAccessor) then
              begin
                if Op = opDefineGetterDyn then
                  TJSObject(Obj).DefineAccessorProperty(Key, V, P.Setter,
                    False, True)
                else
                  TJSObject(Obj).DefineAccessorProperty(Key, P.Getter, V,
                    False, True);
              end
              else if Op = opDefineGetterDyn then
                TJSObject(Obj).DefineAccessorProperty(Key, V, nil, False, True)
              else
                TJSObject(Obj).DefineAccessorProperty(Key, nil, V, False, True);
            end;
          end;
        opGetProp:
          begin
            Obj := Pop;
            Push(GetCachedProperty(AProto, A, Obj));
          end;
        opGetThisProp:
          begin
            if (Frame.ThisBox <> nil) and Frame.ThisBox.Uninitialized then
              ThrowError('ReferenceError: this is not initialized', Line, Col);
            if Frame.ThisBox <> nil then
              Obj := Frame.ThisBox.Value
            else
              Obj := ThisVal;
            Push(GetCachedProperty(AProto, A, Obj));
          end;
        opGetSlotProp:
          begin
            if Frame.Slots = nil then
              Obj := FHeap.Undefined
            else
              Obj := Frame.Slots.ValueAt(A and $FFFF);
            if Obj = nil then
              Obj := FHeap.Undefined;
            Push(GetCachedProperty(AProto,
              (Cardinal(A) shr 16) and $FFFF, Obj));
          end;
        opGetSlotPropDyn:
          begin
            KeyValue := Pop;
            if Frame.Slots = nil then
              Obj := FHeap.Undefined
            else
              Obj := Frame.Slots.ValueAt(A);
            if Obj = nil then
              Obj := FHeap.Undefined;
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              TryArrayIndexNumber(KeyValue, ArrIdx) then
              Push(TJSArray(Obj).GetIndex(ArrIdx))
            else
            begin
              Key := KeyValue.PropertyKey;
              Push(GetPropertyValue(Obj, Key));
            end;
          end;
        opGetPropDyn:
          begin
            KeyValue := Pop;
            Obj := Pop;
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              TryArrayIndexNumber(KeyValue, ArrIdx) then
              Push(TJSArray(Obj).GetIndex(ArrIdx))
            else
            begin
              Key := KeyValue.PropertyKey;
              Push(GetPropertyValue(Obj, Key));
            end;
          end;
        opPrivateGet:
          begin
            Name := AProto.Chunk.Constants.ConstantAt(A).Name;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('TypeError: cannot read private member from non-object',
                Line, Col);
            Brand := PrivateBrandName(Name);
            if TJSObject(Obj).GetOwnProperty(Brand) = nil then
              ThrowError('TypeError: cannot read private member from an object whose class did not declare it',
                Line, Col);
            Push(TJSObject(Obj).Get(Name));
          end;
        opPrivatePut:
          begin
            Name := AProto.Chunk.Constants.ConstantAt(A).Name;
            V := Pop;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('TypeError: cannot write private member on non-object',
                Line, Col);
            Brand := PrivateBrandName(Name);
            if TJSObject(Obj).GetOwnProperty(Brand) = nil then
              ThrowError('TypeError: cannot write private member on an object whose class did not declare it',
                Line, Col);
            TJSObject(Obj).Put(Name, V, AProto.IsStrict);
            Push(V);
          end;
        opPrivateBrand:
          begin
            Name := AProto.Chunk.Constants.ConstantAt(A).Name;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('TypeError: invalid private brand target', Line, Col);
            TJSObject(Obj).DefineDataProperty(Name, FHeap.TrueValue, False,
              False, False);
          end;
        opPrivateIn:
          begin
            Name := AProto.Chunk.Constants.ConstantAt(A).Name;
            Obj := Pop;
            if Obj.IsObject then
            begin
              Brand := PrivateBrandName(Name);
              Found := (TJSObject(Obj).GetOwnProperty(Brand) <> nil) and
                TJSObject(Obj).HasProperty(Name);
            end
            else
              Found := False;
            Push(FHeap.NewBoolean(Found));
          end;
        opPutProp:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            Name := C.Name;
            V := Pop;
            Obj := Pop;
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and (jofIsArray or jofIsProxy or
                jofIsIntegerIndexed or jofIsArguments)) = 0) then
            begin
              O := TJSObject(Obj);
              Cache := AProto.Chunk.PropCacheAt(A);
              if (Cache.CachedObj = Pointer(O)) and
                (Cache.CachedVersion = O.ShapeVersion) and
                (Cache.CachedEpoch = O.ShapeEpoch) and
                (Cache.PropIndex >= 0) then
              begin
                P := O.OwnPropertyAt(Cache.PropIndex);
                if (P <> nil) and (P.Kind = jpkData) and P.Writable then
                begin
                  P.Value := V;
                  Push(V);
                end
                else
                begin
                  O.PutById(C.NameId, Name, V, AProto.IsStrict);
                  Push(V);
                end;
              end
              else
              begin
                O.PutById(C.NameId, Name, V, AProto.IsStrict);
                Push(V);
                PropIndex := O.GetOwnPropertyIndexById(C.NameId, Name);
                if PropIndex >= 0 then
                begin
                  P := O.OwnPropertyAt(PropIndex);
                  if (P <> nil) and (P.Kind = jpkData) then
                  begin
                    Cache.CachedObj := Pointer(O);
                    Cache.CachedVersion := O.ShapeVersion;
                    Cache.CachedEpoch := O.ShapeEpoch;
                    Cache.CachedProp := Pointer(P);
                    Cache.PropIndex := PropIndex;
                  end;
                end;
              end;
            end
            else
            begin
              if Obj.IsObject then
                TJSObject(Obj).PutById(C.NameId, Name, V, AProto.IsStrict)
              else
                SetPropertyValue(Obj, Name, V, AProto.IsStrict);
              Push(V);
            end;
          end;
        opInitPropDyn:
          begin
            V := Pop;
            Key := Pop.PropertyKey;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('internal: property init on primitive', Line, Col);
            if (V is TJSFunction) and TJSFunction(V).IsMethod then
              TJSFunction(V).HomeObject := TJSObject(Obj);
            TJSObject(Obj).DefineDataProperty(Key, V, True, True, True);
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              JSArrayIndex(Key, ArrIdx) and
              (ArrIdx >= TJSArray(Obj).LengthValue) then
              TJSArray(Obj).SetLengthValue(FHeap.NewNumber(ArrIdx + 1));
            Push(V);
          end;
        opPutPropDyn:
          begin
            V := Pop;
            KeyValue := Pop;
            Obj := Pop;
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              TryArrayIndexNumber(KeyValue, ArrIdx) then
              TJSArray(Obj).PutIndex(ArrIdx, V, AProto.IsStrict)
            else
            begin
              Key := KeyValue.PropertyKey;
              SetPropertyValue(Obj, Key, V, AProto.IsStrict);
            end;
            Push(V);
          end;
        opDeleteProp:
          begin
            // ES5: delete свойства null/undefined бросает TypeError; для
            // примитивов ToObject-семантика даёт true.
            // EN: ES5: deleting a property of null/undefined throws TypeError;
            // for primitives the ToObject semantics yield true.
            Name := AProto.Chunk.Constants.ConstantAt(A).Name;
            Obj := Pop;
            if Obj.IsNull or Obj.IsUndefined then
              ThrowError('TypeError: cannot delete property of null/undefined',
                Line, Col)
            else if Obj.IsObject then
              Push(FHeap.NewBoolean(TJSObject(Obj).DeleteProperty(Name,
                AProto.IsStrict)))
            else
              Push(FHeap.TrueValue);
          end;
        opDeletePropDyn:
          begin
            Key := Pop.PropertyKey;
            Obj := Pop;
            if Obj.IsNull or Obj.IsUndefined then
              ThrowError('TypeError: cannot delete property of null/undefined',
                Line, Col)
            else if Obj.IsObject then
              Push(FHeap.NewBoolean(TJSObject(Obj).DeleteProperty(Key,
                AProto.IsStrict)))
            else
              Push(FHeap.TrueValue);
          end;
        opAdd:
          begin
            V := Pop;
            V2 := Pop;
            if (V2.Kind = jvkNumber) and (V.Kind = jvkNumber) then
              Push(FHeap.NewNumber(V2.NumberValue + V.NumberValue))
            else
              Push(AddValues(V2, V));
          end;
        opSub, opMul, opDiv, opMod, opPow, opBitAnd, opBitOr, opBitXor,
        opShl, opShr:
          begin
            V := Pop;
            V2 := Pop;
            if (Op in [opSub, opMul, opDiv]) and
              (V2.Kind = jvkNumber) and (V.Kind = jvkNumber) then
            begin
              case Op of
                opSub: Push(FHeap.NewNumber(V2.NumberValue - V.NumberValue));
                opMul: Push(FHeap.NewNumber(V2.NumberValue * V.NumberValue));
                opDiv: Push(FHeap.NewNumber(V2.NumberValue / V.NumberValue));
              end;
            end
            else
            begin
              V2 := ToNumeric(V2);
              V := ToNumeric(V);
              if V2.IsBigInt or V.IsBigInt then
              begin
                if not (V2.IsBigInt and V.IsBigInt) then
                  ThrowError('TypeError: cannot mix BigInt and other types',
                    Line, Col);
                case Op of
                  opSub: Push(BigIntBinaryValue(V2, V, jbSub, Line, Col));
                  opMul: Push(BigIntBinaryValue(V2, V, jbMul, Line, Col));
                  opDiv: Push(BigIntBinaryValue(V2, V, jbDiv, Line, Col));
                  opMod: Push(BigIntBinaryValue(V2, V, jbMod, Line, Col));
                  opPow: Push(BigIntBinaryValue(V2, V, jbPow, Line, Col));
                  opBitAnd: Push(BigIntBinaryValue(V2, V, jbAnd, Line, Col));
                  opBitOr: Push(BigIntBinaryValue(V2, V, jbOr, Line, Col));
                  opBitXor: Push(BigIntBinaryValue(V2, V, jbXor, Line, Col));
                  opShl: Push(BigIntBinaryValue(V2, V, jbShl, Line, Col));
                  opShr: Push(BigIntBinaryValue(V2, V, jbShr, Line, Col));
                end;
              end
              else
              begin
                N1 := V2.NumberValue;
                N2 := V.NumberValue;
                case Op of
                  opSub: Push(FHeap.NewNumber(N1 - N2));
                  opMul: Push(FHeap.NewNumber(N1 * N2));
                  opDiv: Push(FHeap.NewNumber(N1 / N2));
                  opMod: Push(FHeap.NewNumber(ModuloValues(V2, V)));
                  // ES2016: ** эквивалентен Math.pow, включая NaN/±Infinity и
                  // знак нуля.
                  // EN: ES2016: ** is equivalent to Math.pow, including
                  // EN: NaN/±Infinity and signed zero.
                  opPow:
                    Push(FHeap.NewNumber(JSPower(N1, N2)));
                  opBitAnd:
                    Push(FHeap.NewNumber(ToInt32(N1) and ToInt32(N2)));
                  opBitOr:
                    Push(FHeap.NewNumber(ToInt32(N1) or ToInt32(N2)));
                  opBitXor:
                    Push(FHeap.NewNumber(ToInt32(N1) xor ToInt32(N2)));
                  opShl:
                    Push(FHeap.NewNumber(LongInt(Cardinal(ToInt32(N1)) shl
                      (ToUint32(N2) and 31))));
                  opShr:
                    Push(FHeap.NewNumber(JSAShr(ToInt32(N1),
                      Integer(ToUint32(N2) and 31))));
                end;
              end;
            end;
          end;
        opBitAndConst, opBitOrConst:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := ToNumeric(Pop);
            if V.IsBigInt then
              ThrowError('TypeError: cannot mix BigInt and other types',
                Line, Col);
            if Op = opBitAndConst then
              Push(FHeap.NewNumber(ToInt32(V.NumberValue) and
                ToInt32(C.Value.NumberValue)))
            else
              Push(FHeap.NewNumber(ToInt32(V.NumberValue) or
                ToInt32(C.Value.NumberValue)));
          end;
        opBitAndConstSlot, opBitOrConstSlot:
          begin
            C := AProto.Chunk.Constants.ConstantAt(
              (Cardinal(A) shr 16) and $FFFF);
            V := Frame.Slots.ValueAt(A and $FFFF);
            if V = nil then
              V := FHeap.Undefined;
            V := ToNumeric(V);
            if V.IsBigInt then
              ThrowError('TypeError: cannot mix BigInt and other types',
                Line, Col);
            if Op = opBitAndConstSlot then
              Push(FHeap.NewNumber(ToInt32(V.NumberValue) and
                ToInt32(C.Value.NumberValue)))
            else
              Push(FHeap.NewNumber(ToInt32(V.NumberValue) or
                ToInt32(C.Value.NumberValue)));
          end;
        opUShr:
          begin
            V := Pop;
            V2 := Pop;
            V2 := ToNumeric(V2);
            V := ToNumeric(V);
            if V2.IsBigInt or V.IsBigInt then
              ThrowError('TypeError: BigInt has no unsigned right shift',
                Line, Col);
            U := ToUint32(V2.NumberValue) shr
              (ToUint32(V.NumberValue) and 31);
            Push(FHeap.NewNumber(U));
          end;
        opNeg:
          begin
            V := ToNumeric(Pop);
            if V.IsBigInt then
              Push(FHeap.NewBigInt(JSBigIntNegate(V.StringValue)))
            else
              Push(FHeap.NewNumber(-V.NumberValue));
          end;
        opPos:
          begin
            V := ToNumeric(Pop);
            if V.IsBigInt then
              ThrowError('TypeError: unary plus on BigInt is not allowed',
                Line, Col);
            Push(FHeap.NewNumber(V.NumberValue));
          end;
        opBitNot:
          begin
            V := ToNumeric(Pop);
            if V.IsBigInt then
              Push(FHeap.NewBigInt(JSBigIntNot(V.StringValue)))
            else
              Push(FHeap.NewNumber(not ToInt32(V.NumberValue)));
          end;
        opNot:
          Push(FHeap.NewBoolean(not Pop.ToBoolean));
        opInc, opDec:
          begin
            V := ToNumeric(Pop);
            if V.IsBigInt then
            begin
              if Op = opInc then
                Push(BigIntAddSmall(V, 1, Line, Col))
              else
                Push(BigIntAddSmall(V, -1, Line, Col));
            end
            else if Op = opInc then
              Push(FHeap.NewNumber(V.NumberValue + 1))
            else
              Push(FHeap.NewNumber(V.NumberValue - 1));
          end;
        opPreIncName, opPreDecName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := ToNumeric(Env.GetBindingValueId(C.NameId, AProto.IsStrict));
            if V.IsBigInt then
            begin
              if Op = opPreIncName then
                V := BigIntAddSmall(V, 1, Line, Col)
              else
                V := BigIntAddSmall(V, -1, Line, Col);
            end
            else if Op = opPreIncName then
              V := FHeap.NewNumber(V.NumberValue + 1)
            else
              V := FHeap.NewNumber(V.NumberValue - 1);
            Env.SetMutableBindingId(C.NameId, V, AProto.IsStrict);
            Push(V);
          end;
        opPostIncName, opPostDecName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := ToNumeric(Env.GetBindingValueId(C.NameId, AProto.IsStrict));
            V2 := V;
            if V2.IsBigInt then
            begin
              if Op = opPostIncName then
                V2 := BigIntAddSmall(V2, 1, Line, Col)
              else
                V2 := BigIntAddSmall(V2, -1, Line, Col);
            end
            else if Op = opPostIncName then
              V2 := FHeap.NewNumber(V2.NumberValue + 1)
            else
              V2 := FHeap.NewNumber(V2.NumberValue - 1);
            Env.SetMutableBindingId(C.NameId, V2, AProto.IsStrict);
            Push(V);
          end;
        opPreIncSlot, opPreDecSlot:
          begin
            V := Frame.Slots.ValueAt(A);
            if V = nil then
              V := FHeap.Undefined;
            if V.Kind = jvkNumber then
            begin
              if Op = opPreIncSlot then
                V := FHeap.NewNumber(V.NumberValue + 1)
              else
                V := FHeap.NewNumber(V.NumberValue - 1);
            end
            else
            begin
              V := ToNumeric(V);
              if V.IsBigInt then
              begin
                if Op = opPreIncSlot then
                  V := BigIntAddSmall(V, 1, Line, Col)
                else
                  V := BigIntAddSmall(V, -1, Line, Col);
              end
              else if Op = opPreIncSlot then
                V := FHeap.NewNumber(V.NumberValue + 1)
              else
                V := FHeap.NewNumber(V.NumberValue - 1);
            end;
            Frame.Slots.SetValueAt(A, V);
            Push(V);
          end;
        opPostIncSlot, opPostDecSlot:
          begin
            V := Frame.Slots.ValueAt(A);
            if V = nil then
              V := FHeap.Undefined;
            if V.Kind = jvkNumber then
            begin
              if Op = opPostIncSlot then
                V2 := FHeap.NewNumber(V.NumberValue + 1)
              else
                V2 := FHeap.NewNumber(V.NumberValue - 1);
            end
            else
            begin
              V := ToNumeric(V);
              V2 := V;
              if V2.IsBigInt then
              begin
                if Op = opPostIncSlot then
                  V2 := BigIntAddSmall(V2, 1, Line, Col)
                else
                  V2 := BigIntAddSmall(V2, -1, Line, Col);
              end
              else if Op = opPostIncSlot then
                V2 := FHeap.NewNumber(V2.NumberValue + 1)
              else
                V2 := FHeap.NewNumber(V2.NumberValue - 1);
            end;
            Frame.Slots.SetValueAt(A, V2);
            Push(V);
          end;
        opTypeOf:
          Push(FHeap.NewString(TypeOfValue(Pop)));
        opTypeOfName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            E := Env.ResolveBindingEx(C.NameId, B);
            if E = nil then
              Push(FHeap.NewString('undefined'))
            else if B <> nil then
            begin
              B := B.Deref;
              if not B.Initialized then
                ThrowError('ReferenceError: ' + AnsiString(C.Name) +
                  ' is not defined', Line, Col);
              Push(FHeap.NewString(TypeOfValue(B.Value)));
            end
            else
              Push(FHeap.NewString(TypeOfValue(E.BindingObject.Get(C.Name))));
          end;
        opToString:
          begin
            V := Pop;
            if V.IsSymbol then
              ThrowError('TypeError: cannot convert Symbol to string', Line, Col);
            Push(FHeap.NewString(V.ToString));
          end;
        opVoid:
          begin
            Pop;
            Push(FHeap.Undefined);
          end;
        opEq:
          begin
            V := Pop;
            V2 := Pop;
            Push(FHeap.NewBoolean(AbstractEquals(V2, V)));
          end;
        opNe:
          begin
            V := Pop;
            V2 := Pop;
            Push(FHeap.NewBoolean(not AbstractEquals(V2, V)));
          end;
        opStrictEq:
          begin
            V := Pop;
            V2 := Pop;
            if TryFusedCompareJump(Op, V2, V, Target) then
            begin
              PC := Target;
              Continue;
            end;
            Push(FHeap.NewBoolean(StrictEquals(V2, V)));
          end;
        opStrictNe:
          begin
            V := Pop;
            V2 := Pop;
            if TryFusedCompareJump(Op, V2, V, Target) then
            begin
              PC := Target;
              Continue;
            end;
            Push(FHeap.NewBoolean(not StrictEquals(V2, V)));
          end;
        opLt:
          begin
            V := Pop;
            V2 := Pop;
            if TryFusedCompareJump(Op, V2, V, Target) then
            begin
              PC := Target;
              Continue;
            end;
            Push(FHeap.NewBoolean(CompareOrdered(V2, V) = -1));
          end;
        opGt:
          begin
            V := Pop;
            V2 := Pop;
            if TryFusedCompareJump(Op, V2, V, Target) then
            begin
              PC := Target;
              Continue;
            end;
            Push(FHeap.NewBoolean(CompareOrdered(V2, V) = 1));
          end;
        opLe:
          begin
            V := Pop;
            V2 := Pop;
            if TryFusedCompareJump(Op, V2, V, Target) then
            begin
              PC := Target;
              Continue;
            end;
            Cmp := CompareOrdered(V2, V);
            Push(FHeap.NewBoolean((Cmp = -1) or (Cmp = 0)));
          end;
        opGe:
          begin
            V := Pop;
            V2 := Pop;
            if TryFusedCompareJump(Op, V2, V, Target) then
            begin
              PC := Target;
              Continue;
            end;
            Cmp := CompareOrdered(V2, V);
            Push(FHeap.NewBoolean((Cmp = 1) or (Cmp = 0)));
          end;
        opIn:
          begin
            V := Pop;
            V2 := Pop;
            if not V.IsObject then
              ThrowError('TypeError: right operand of in is not an object',
                Line, Col);
            Push(FHeap.NewBoolean(TJSObject(V).HasProperty(V2.PropertyKey)));
          end;
        opInstanceOf:
          begin
            V := Pop;
            V2 := Pop;
            Handled := False;
            // ES2015 Symbol.hasInstance: если у правого операнда есть
            // метод @@hasInstance, вызываем его вместо обхода прототипов.
            // EN: ES2015 Symbol.hasInstance: if the right operand has an
            // EN: @@hasInstance method, call it instead of walking prototypes.
            if V.IsObject and (FHeap.SymbolHasInstance <> nil) then
            begin
              V3 := TJSObject(V).Get(FHeap.SymbolHasInstance.StringValue);
              if V3 is TJSFunction then
              begin
                Args := AcquireArgsList;
                try
                  Args.AddValue(V2);
                  Push(FHeap.NewBoolean(
                    CallFunction(TJSFunction(V3), V, Args, False).ToBoolean));
                finally
                  ReleaseArgsList(Args);
                end;
                Handled := True;
              end;
            end;
            if not Handled then
            begin
            if not (V is TJSFunction) then
              ThrowError('TypeError: right operand of instanceof is not a function',
                Line, Col);
            // OrdinaryHasInstance uses Get(C, "prototype"): generator
            // methods inherit %GeneratorPrototype% from
            // %GeneratorFunction.prototype%. Ordinary methods/arrows still
            // resolve to undefined.
            // EN: OrdinaryHasInstance uses Get(C, "prototype"): generator
            // methods inherit %GeneratorPrototype% from
            // %GeneratorFunction.prototype%. Ordinary methods/arrows still
            // resolve to undefined.
            V3 := TJSObject(V).Get('prototype');
            if not V3.IsObject then
              ThrowError('TypeError: invalid prototype', Line, Col);
            Found := False;
            if V2.IsObject then
            begin
              Obj := TJSObject(V2).GetPrototypeForTraversal;
              while Obj <> nil do
              begin
                if Obj = TJSObject(V3) then
                begin
                  Found := True;
                  Break;
                end;
                Obj := TJSObject(Obj).Prototype;
              end;
            end;
            Push(FHeap.NewBoolean(Found));
            end;
          end;
        opJump:
          begin
            if A <= PC then
              MaybeCollect;
            PC := A;
            Continue;
          end;
        opJumpIfFalse:
          begin
            V := Pop;
            if not V.ToBoolean then
            begin
              if A <= PC then
                MaybeCollect;
              PC := A;
              Continue;
            end;
          end;
        opJumpIfTrue:
          begin
            V := Pop;
            if V.ToBoolean then
            begin
              if A <= PC then
                MaybeCollect;
              PC := A;
              Continue;
            end;
          end;
        opCall:
          begin
            MaybeCollect;
            Argc := A;
            // Fast path без промежуточного TJSValueList: аргументы уже лежат
            // на стеке [This, Callee, Arg0..]; копируем их прямо в Slots.
            // EN: Fast path without an intermediate TJSValueList: arguments
            // are already on the stack [This, Callee, Arg0..]; copy directly
            // into Slots.
            if (FStack.Length >= Argc + 2) and
              ((FDebugger = nil) or (not FDebugger.Enabled)) then
            begin
              NewBase := FStack.Length - Argc - 2;
              V2 := FStack.ValueAt(NewBase);
              V := FStack.ValueAt(NewBase + 1);
              if V is TJSFunction then
                Fn := TJSFunction(V)
              else
                Fn := nil;
              if (Fn <> nil) and (Fn.FunctionKind = jfkScript) and
                (Fn.Proto <> nil) and (not Fn.IsClassConstructor) and
                (not Fn.IsDerivedConstructor) and
                (not Fn.IsDefaultDerived) and
                (not TJSFunctionProto(Fn.Proto).IsGenerator) and
                (not TJSFunctionProto(Fn.Proto).IsAsync) and
                TJSFunctionProto(Fn.Proto).UseLocalSlots then
              begin
                if Fn.IsArrow then
                begin
                  NewThisBox := Fn.ArrowThisBox;
                  if NewThisBox <> nil then
                    NewThis := NewThisBox.Value
                  else
                    NewThis := Fn.ArrowThis;
                  NewNewTarget := Fn.ArrowNewTarget;
                end
                else
                begin
                  NewThisBox := nil;
                  NewThis := V2;
                  if not Fn.StrictMode then
                  begin
                    if NewThis.IsUndefined or NewThis.IsNull then
                      NewThis := FHeap.Global
                    else if NewThis.IsString then
                      NewThis := FHeap.NewStringObject(NewThis.StringValue)
                    else if NewThis.IsNumber then
                      NewThis := FHeap.NewNumberObject(NewThis.NumberValue)
                    else if NewThis.IsBoolean then
                      NewThis := FHeap.NewBooleanObject(NewThis.BoolValue);
                  end;
                  NewNewTarget := nil;
                end;
                Frame.PC := NextPC;
                NewFrame := AcquireFrame(TJSFunctionProto(Fn.Proto), Fn,
                  Fn.Env, NewThis, NewNewTarget, NewBase, nil);
                NewFrame.ThisBox := NewThisBox;
                for I := 0 to TJSFunctionProto(Fn.Proto).ParamNames.Count - 1 do
                  if I < Argc then
                    NewFrame.Slots.SetValueAt(I,
                      FStack.ValueAt(NewBase + 2 + I));
                FStack.Truncate(NewBase);
                FFrames.AddFrame(NewFrame);
                LoadFrameState(NewFrame);
                PC := 0;
                Frame.EntryChecked := False;
                Continue;
              end;
            end;
            Args := AcquireArgsList;
            try
              for I := 0 to Argc - 1 do
                Args.AddValue(nil);
              for I := Argc - 1 downto 0 do
                Args.SetValueAt(I, Pop);
              V := Pop;
              V2 := Pop;
              if not (V is TJSFunction) then
                ThrowError('TypeError: value is not a function', Line, Col);
              Fn := TJSFunction(V);
              V3 := CallFunction(Fn, V2, Args);
              Push(V3);
            finally
              ReleaseArgsList(Args);
            end;
          end;
        opCallEval:
          begin
            MaybeCollect;
            Argc := A;
            Args := AcquireArgsList;
            try
              for I := 0 to Argc - 1 do
                Args.AddValue(nil);
              for I := Argc - 1 downto 0 do
                Args.SetValueAt(I, Pop);
              V := Pop;
              V2 := Pop;
              if not (V is TJSFunction) then
                ThrowError('TypeError: value is not a function', Line, Col);
              if TJSFunction(V).IsEval then
                V3 := DirectEval(Args)
              else
                V3 := CallFunction(TJSFunction(V), V2, Args);
              Push(V3);
              if (Frame.ThisBox <> nil) and
                (not Frame.ThisBox.Uninitialized) then
                ThisVal := Frame.ThisBox.Value;
            finally
              ReleaseArgsList(Args);
            end;
          end;
        opTailCall:
          begin
            MaybeCollect;
            Argc := A;
            Args := AcquireArgsList;
            try
              for I := 0 to Argc - 1 do
                Args.AddValue(nil);
              for I := Argc - 1 downto 0 do
                Args.SetValueAt(I, Pop);
              V := Pop;
              V2 := Pop;
              if not (V is TJSFunction) then
                ThrowError('TypeError: value is not a function', Line, Col);
              // PTC only for ordinary sync script functions; other callables use
              // the normal path and return their result as this frame's result.
              if (TJSFunction(V).FunctionKind = jfkScript) and
                (TJSFunction(V).Proto <> nil) and
                (not TJSFunction(V).IsClassConstructor) and
                (not TJSFunctionProto(TJSFunction(V).Proto).IsGenerator) and
                (not TJSFunctionProto(TJSFunction(V).Proto).IsAsync) then
              begin
                FTailFrame := CreateScriptFrame(TJSFunction(V), V2, Args,
                  Frame.Base);
                Result := FHeap.Undefined;
                if FFrames.Count > InitialFramesCount then
                begin
                  FFrames.RemoveFrame(Frame);
                  ReleaseFrame(Frame);
                  NewFrame := FTailFrame;
                  FTailFrame := nil;
                  FFrames.AddFrame(NewFrame);
                  LoadFrameState(NewFrame);
                  PC := 0;
                  Frame.EntryChecked := False;
                  Continue;
                end;
              end
              else
                Result := CallFunction(TJSFunction(V), V2, Args, False);
            finally
              ReleaseArgsList(Args);
            end;
            if FFrames.Count > InitialFramesCount then
            begin
              V3 := Result;
              FFrames.RemoveFrame(Frame);
              ReleaseFrame(Frame);
              LoadFrameState(FFrames.LastFrame);
              Push(V3);
              PC := Frame.PC;
              Continue;
            end;
            Break;
          end;
        opCallSpread:
          begin
            MaybeCollect;
            V := Pop;
            V2 := Pop;
            Obj := Pop;
            if not (V2 is TJSFunction) then
              ThrowError('TypeError: value is not a function', Line, Col);
            Args := AcquireArgsList;
            try
              ExpandArgs(V, Args);
              V3 := CallFunction(TJSFunction(V2), Obj, Args);
              Push(V3);
            finally
              ReleaseArgsList(Args);
            end;
          end;
        opCallSuper:
          begin
            MaybeCollect;
            Argc := A;
            Args := AcquireArgsList;
            try
              for I := 0 to Argc - 1 do
                Args.AddValue(nil);
              for I := Argc - 1 downto 0 do
                Args.SetValueAt(I, Pop);
              Fn := Frame.FunctionValue;
              if (Fn <> nil) and (Fn.SuperFunc <> nil) then
                Fn := Fn.SuperFunc;
              if (Fn = nil) or (not (Fn.Prototype is TJSFunction)) or
                (not TJSFunction(Fn.Prototype).IsConstructor) then
                ThrowError('TypeError: invalid super constructor', Line, Col);
              ThisWasInitialized := (Frame.ThisBox <> nil) and
                (not Frame.ThisBox.Uninitialized);
              if ThisWasInitialized then
                ThrowError('ReferenceError: this is already initialized',
                  Line, Col);
              V3 := CallFunction(
                TJSFunction(Fn.Prototype),
                ThisVal, Args, True, Frame.NewTarget);
              // Derived constructor: объект, возвращённый родителем (например,
              // встроенным Promise), становится this. Без этого super() для
              // built-in конструкторов терял внутренние слоты.
              // EN: Derived constructor: an object returned by the parent
              // EN: (e.g. built-in Promise) becomes this. Without this,
              // EN: super() lost internal slots for built-in constructors.
              if V3.IsObject then
                ThisVal := V3;
              if Frame.ThisBox <> nil then
              begin
                Frame.ThisBox.Value := ThisVal;
                Frame.ThisBox.Uninitialized := False;
              end;
              Frame.ThisValue := ThisVal;
              if not Frame.FieldsInitialized then
              begin
                RunFieldInitializer(Fn, ThisVal);
                Frame.FieldsInitialized := True;
              end;
              Push(ThisVal);
            finally
              ReleaseArgsList(Args);
            end;
          end;
        opCallSuperSpread:
          begin
            MaybeCollect;
            V := Pop;
            Args := AcquireArgsList;
            try
              ExpandArgs(V, Args);
              Fn := Frame.FunctionValue;
              if (Fn <> nil) and (Fn.SuperFunc <> nil) then
                Fn := Fn.SuperFunc;
              if (Fn = nil) or (not (Fn.Prototype is TJSFunction)) or
                (not TJSFunction(Fn.Prototype).IsConstructor) then
                ThrowError('TypeError: invalid super constructor', Line, Col);
              ThisWasInitialized := (Frame.ThisBox <> nil) and
                (not Frame.ThisBox.Uninitialized);
              if ThisWasInitialized then
                ThrowError('ReferenceError: this is already initialized',
                  Line, Col);
              V3 := CallFunction(
                TJSFunction(Fn.Prototype),
                ThisVal, Args, True, Frame.NewTarget);
              if V3.IsObject then
                ThisVal := V3;
              if Frame.ThisBox <> nil then
              begin
                Frame.ThisBox.Value := ThisVal;
                Frame.ThisBox.Uninitialized := False;
              end;
              Frame.ThisValue := ThisVal;
              if not Frame.FieldsInitialized then
              begin
                RunFieldInitializer(Fn, ThisVal);
                Frame.FieldsInitialized := True;
              end;
              Push(ThisVal);
            finally
              ReleaseArgsList(Args);
            end;
          end;
        opConstructSpread:
          begin
            MaybeCollect;
            V := Pop;
            V2 := Pop;
            if not (V2 is TJSFunction) then
              ThrowError('TypeError: value is not a constructor', Line, Col);
            Args := AcquireArgsList;
            try
              ExpandArgs(V, Args);
              V3 := ConstructFunction(TJSFunction(V2), Args);
              Push(V3);
            finally
              ReleaseArgsList(Args);
            end;
          end;
        opConstruct:
          begin
            MaybeCollect;
            Argc := A;
            Args := AcquireArgsList;
            try
              for I := 0 to Argc - 1 do
                Args.AddValue(nil);
              for I := Argc - 1 downto 0 do
                Args.SetValueAt(I, Pop);
              V := Pop;
              if not (V is TJSFunction) then
                ThrowError('TypeError: value is not a constructor', Line, Col);
              V3 := ConstructFunction(TJSFunction(V), Args);
              Push(V3);
            finally
              ReleaseArgsList(Args);
            end;
          end;
        opSaveTryDepth:
          begin
            if Frame.TryDepths = nil then
              Frame.TryDepths := TJSTryDepthList.Create;
            Frame.TryDepths.SetDepth(A, FStack.Length);
          end;
        opSetCompletion:
          begin
            Frame.Completion := Pop;
            Frame.CompletionCurrent := True;
          end;
        opResetCompletion:
          Frame.CompletionCurrent := False;
        opClearCompletion:
          if not Frame.CompletionCurrent then
            Frame.Completion := nil;
        opLoadCompletion:
          if Frame.Completion <> nil then
            Push(Frame.Completion)
          else
            Push(FHeap.Undefined);
        opGeneratorStart:
          begin
            if AStopAtGeneratorStart then
            begin
              Frame.SuspendNextPC := NextPC;
              Frame.PC := NextPC;
              Frame.SuspendValue := FHeap.Undefined;
              Frame.SuspendIsResult := False;
              Self.SuspendFrame(Frame, fskGeneratorStart, PC);
              Result := FHeap.Undefined;
              Suspended := True;
              Break;
            end;
          end;
        opYield:
          begin
            V := Pop;
            Frame.YieldPC := PC;
            Frame.SuspendNextPC := NextPC;
            Frame.PC := NextPC;
            Frame.SuspendValue := V;
            Frame.SuspendIsResult := False;
            Self.SuspendFrame(Frame, fskYield, PC);
            Result := V;
            Suspended := True;
            Break;
          end;
        opAsyncYieldStar:
          begin
            if Frame.AsyncYieldStarAwaiting then
            begin
              V := Pop;
              Frame.AsyncYieldStarAwaiting := False;
              if not V.IsObject then
                ThrowError('TypeError: async iterator result is not object',
                  Line, Col);
              Found := TJSObject(V).Get('done').ToBoolean;
              V2 := TJSObject(V).Get('value');
              if Found then
              begin
                Frame.YieldStarIterator := nil;
                Frame.YieldStarNext := nil;
                Push(V2);
                if Frame.AsyncYieldStarKind = grkReturn then
                  PC := Frame.AsyncYieldStarReturnPC
                else
                  PC := NextPC;
                Continue;
              end;
              Frame.SuspendValue := V2;
              Frame.SuspendNextPC := PC;
              Frame.SuspendKind := fskAsyncYieldStarYield;
              Frame.PC := PC;
              Self.SuspendFrame(Frame, fskAsyncYieldStarYield, PC);
              Result := V2;
              Suspended := True;
              Break;
            end;
            V := FHeap.Undefined;
            if Frame.YieldStarIterator = nil then
            begin
              V2 := Self.GetAsyncIterator(Pop);
              V3 := GetPropertyValue(V2, 'next');
              if not (V3 is TJSFunction) then
                ThrowError('TypeError: async iterator.next is not a function',
                  Line, Col);
              Frame.YieldStarIterator := V2;
              Frame.YieldStarNext := V3;
              Frame.AsyncYieldStarKind := grkNext;
              V := FHeap.Undefined;
            end
            else
            begin
              Frame.AsyncYieldStarKind := Frame.ResumeKind;
              if Frame.AsyncYieldStarKind = grkReturn then
              begin
                V2 := GetPropertyValue(Frame.YieldStarIterator, 'return');
                if V2.IsUndefined or V2.IsNull then
                begin
                  V := Frame.ResumeValue;
                  Frame.YieldStarIterator := nil;
                  Frame.YieldStarNext := nil;
                  Push(V);
                  PC := Frame.AsyncYieldStarReturnPC;
                  Continue;
                end;
                if not (V2 is TJSFunction) then
                  ThrowError('TypeError: async iterator.return is not a function',
                    Line, Col);
                V3 := V2;
                V := Frame.ResumeValue;
              end
              else if Frame.AsyncYieldStarKind = grkThrow then
              begin
                V2 := GetPropertyValue(Frame.YieldStarIterator, 'throw');
                if V2.IsUndefined or V2.IsNull then
                begin
                  V3 := Frame.YieldStarIterator;
                  Frame.YieldStarIterator := nil;
                  Frame.YieldStarNext := nil;
                  Self.IteratorCloseValue(V3);
                  ThrowError('TypeError: async iterator does not have a throw method',
                    Line, Col);
                end;
                if not (V2 is TJSFunction) then
                  ThrowError('TypeError: async iterator.throw is not a function',
                    Line, Col);
                V3 := V2;
                V := Frame.ResumeValue;
              end
              else
              begin
                V3 := Frame.YieldStarNext;
                V := Frame.ResumeValue;
              end;
            end;
            Args := AcquireArgsList;
            try
              Args.AddValue(V);
              V2 := CallFunction(TJSFunction(V3), Frame.YieldStarIterator,
                Args, False);
            finally
              ReleaseArgsList(Args);
            end;
            Frame.AsyncYieldStarAwaiting := True;
            Frame.AsyncYieldStarReturnPC := A;
            Frame.SuspendValue := V2;
            Frame.SuspendNextPC := PC;
            Frame.SuspendKind := fskAwait;
            Frame.PC := PC;
            Self.SuspendFrame(Frame, fskAwait, PC);
            Result := V2;
            Suspended := True;
            Break;
          end;
        opYieldStar:
          begin
            if Frame.YieldStarIterator = nil then
            begin
              Frame.ResumeKind := grkNext;
              Frame.ResumeValue := FHeap.Undefined;
            end;
            case Self.YieldStarStep(Frame, V) of
              ysrContinue:
                begin
                  Push(V);
                  PC := NextPC;
                  Continue;
                end;
              ysrReturn:
                begin
                  Push(V);
                  PC := A;
                  Continue;
                end;
              ysrSuspend:
                begin
                  Frame.SuspendValue := V;
                  Frame.SuspendIsResult := True;
                  Frame.PC := PC;
                  Self.SuspendFrame(Frame, fskYieldStar, PC);
                  Result := V;
                  Suspended := True;
                  Break;
                end;
            end;
          end;
        opYieldCheckReturn:
          begin
            if Frame.ReturnResume then
            begin
              Frame.ReturnResume := False;
              PC := A;
              Continue;
            end;
          end;
        opAwait:
          begin
            if not AProto.IsAsync then
              ThrowError('internal: await outside async function', Line, Col);
            V := Pop;
            Frame.YieldPC := PC;
            Frame.SuspendNextPC := NextPC;
            Frame.PC := NextPC;
            Frame.SuspendValue := V;
            Frame.SuspendIsResult := False;
            Self.SuspendFrame(Frame, fskAwait, PC);
            Result := V;
            Suspended := True;
            Break;
          end;
        opImport:
          begin
            if not Assigned(FOnDynamicImport) then
              ThrowError('internal: dynamic import is not configured',
                Line, Col);
            V2 := Pop;
            V := Pop;
            if V.IsSymbol then
              ThrowError('TypeError: cannot convert Symbol to string',
                Line, Col);
            Push(FOnDynamicImport(V.ToString, AProto.ModuleSpecifier, V2));
          end;
        opImportMeta:
          begin
            if not Assigned(FOnImportMeta) then
              ThrowError('internal: import.meta is not configured',
                Line, Col);
            Push(FOnImportMeta(AProto.ModuleSpecifier));
          end;
        opUsingCheck:
          begin
            V := Pop;
            if (V <> nil) and (not V.IsUndefined) and (not V.IsNull) and
              (not V.IsObject) then
              ThrowError('TypeError: using resource is not an object', Line, Col);
          end;
        opUsingDispose:
          begin
            V := Pop; // resource
            V2 := Pop; // pending error or undefined
            if (V <> nil) and (not V.IsUndefined) and (not V.IsNull) then
            begin
              try
                if not V.IsObject then
                  ThrowError('TypeError: using resource is not an object',
                    Line, Col);
                V3 := TJSObject(V).Get(FHeap.SymbolDispose.StringValue);
                if (not V3.IsUndefined) and (not V3.IsNull) then
                begin
                  if not (V3 is TJSFunction) then
                    ThrowError('TypeError: Symbol.dispose is not a function',
                      Line, Col);
                  Args := AcquireArgsList;
                  try
                    V3 := CallFunction(TJSFunction(V3), V, Args, False);
                  finally
                    ReleaseArgsList(Args);
                  end;
                end;
              except
                on Ex: EJSThrow do
                begin
                  if (V2 = nil) or V2.IsUndefined then
                    raise;
                  if Ex.Value <> nil then
                    V3 := Ex.Value
                  else
                    V3 := ErrorValueForMessage(Ex.Message);
                  Fn := nil;
                  if (FHeap.Global <> nil) and
                    (FHeap.Global.Get('SuppressedError') is TJSFunction) then
                    Fn := TJSFunction(FHeap.Global.Get('SuppressedError'));
                  if Fn <> nil then
                  begin
                    Args := AcquireArgsList;
                    try
                      Args.AddValue(V3);
                      Args.AddValue(V2);
                      V3 := CallFunction(Fn, FHeap.Undefined, Args, False);
                    finally
                      ReleaseArgsList(Args);
                    end;
                  end;
                  ResolveCurrentLine(Line, Col);
                  raise EJSThrow.Create('uncaught exception', V3, Line, Col);
                end;
              end;
            end;
          end;
        opUsingDisposeAsync:
          begin
            V := Pop; // resource
            V2 := Pop; // pending error or undefined
            if (V = nil) or V.IsUndefined or V.IsNull then
              Push(FHeap.Undefined)
            else
            begin
              try
                if not V.IsObject then
                  ThrowError('TypeError: using resource is not an object',
                    Line, Col);
                V3 := TJSObject(V).Get(FHeap.SymbolAsyncDispose.StringValue);
                if V3.IsUndefined or V3.IsNull then
                  V3 := TJSObject(V).Get(FHeap.SymbolDispose.StringValue);
                if V3.IsUndefined or V3.IsNull then
                  Push(FHeap.Undefined)
                else
                begin
                  if not (V3 is TJSFunction) then
                    ThrowError('TypeError: Symbol.asyncDispose/dispose is not a function',
                      Line, Col);
                  Args := AcquireArgsList;
                  try
                    Obj := CallFunction(TJSFunction(V3), V, Args, False);
                  finally
                    ReleaseArgsList(Args);
                  end;
                  PromiseVal := FAsyncHost.AsyncNewPromise;
                  DisposeState := TJSAsyncDisposeState.Create(FHeap,
                    FHeap.ObjectPrototype, PromiseVal, V2);
                  FHeap.Register(DisposeState);
                  Src := FAsyncHost.AsyncResolveValue(Obj);
                  DisposeState.AwaitPromise := Src;
                  Fn := FHeap.NewNativeFunction('', 1, @AsyncDisposeFulfilled,
                    DisposeState);
                  Fn.DefineDataProperty('@@async', DisposeState, False, False,
                    False);
                  DisposeR := FHeap.NewNativeFunction('', 1,
                    @AsyncDisposeRejected, DisposeState);
                  DisposeR.DefineDataProperty('@@async', DisposeState, False,
                    False, False);
                  FAsyncHost.AsyncThen(Src, Fn, DisposeR);
                  Push(PromiseVal);
                end;
              except
                on Ex: EJSThrow do
                begin
                  if Ex.Value <> nil then
                    Obj := Ex.Value
                  else
                    Obj := ErrorValueForMessage(Ex.Message);
                  PromiseVal := FAsyncHost.AsyncNewPromise;
                  if (V2 = nil) or V2.IsUndefined then
                    FAsyncHost.AsyncSettle(PromiseVal, Obj, True)
                  else
                    FAsyncHost.AsyncSettle(PromiseVal,
                      MakeSuppressedError(Obj, V2), True);
                  Push(PromiseVal);
                end;
              end;
            end;
          end;
        opRequireObject:
          begin
            V := Pop;
            if not V.IsObject then
              ThrowError('TypeError: iterator.return did not return an object',
                Line, Col);
          end;
        opReturn:
          begin
            Result := Pop;
            // Derived constructor: undefined → this (объект, созданный super);
            // примитив — TypeError. Base-конструктор примитив игнорирует.
            // EN: Derived constructor: undefined → this (the object created by
            // EN: super); a primitive is a TypeError. A base constructor
            // EN: ignores a primitive return value.
            if AProto.IsDerivedConstructor then
            begin
              if Result.IsUndefined then
              begin
                if Frame.ThisBox <> nil then
                begin
                  if Frame.ThisBox.Uninitialized then
                    ThrowError('ReferenceError: this is not initialized',
                      Line, Col);
                  Result := Frame.ThisBox.Value;
                end
                else
                  Result := Frame.ThisValue;
              end
              else if not Result.IsObject then
                ThrowError('TypeError: derived constructor returned non-object',
                  Line, Col);
            end;
            ResolveCurrentLine(Line, Col);
            DebugReturnStop(Result, AProto.SourceName, Line, Col);
            if FFrames.Count > InitialFramesCount then
            begin
              V3 := Result;
              FFrames.RemoveFrame(Frame);
              ReleaseFrame(Frame);
              LoadFrameState(FFrames.LastFrame);
              Push(V3);
              PC := Frame.PC;
              Continue;
            end;
            Break;
          end;
        opThrow:
          begin
            V := Pop;
            ResolveCurrentLine(Line, Col);
            DebugExceptionStop(V, Line, Col);
            FExceptionActive := True;
            raise EJSThrow.Create('uncaught exception', V, Line, Col);
          end;
      else
        ThrowError('internal: unknown opcode', Line, Col);
      end;
      InOpcode := False;
      PC := NextPC;
      end;
    except
      on Ex: EJSThrow do
      begin
        if not InOpcode then
          raise;
        if Ex.Value = nil then
          Ex.Value := ErrorValueForMessage(Ex.Message);
        if Ex.Line = 0 then
        begin
          ResolveCurrentLine(Line, Col);
          Ex.SetLocation(Line, Col);
        end;
        H := FindHandler(AProto, PC);
        while H = nil do
        begin
          if FFrames.Count <= InitialFramesCount then
            raise;
          // Раскручиваем итеративный дочерний кадр без Pascal-рекурсии.
          // EN: Unwind an iterative child frame without Pascal recursion.
          FFrames.RemoveFrame(Frame);
          ReleaseFrame(Frame);
          LoadFrameState(FFrames.LastFrame);
          PC := Frame.PC - JSOpSize;
          H := FindHandler(AProto, PC);
        end;
        while (Frame.EnvStack <> nil) and
          (Frame.EnvStack.Count > H.ScopeDepth) do
        begin
          if (Frame.Env <> nil) and (Frame.Env = Frame.VarEnv) then
          begin
            Frame.VarEnv := Frame.Env.Outer;
            FCurrentVarEnv := Frame.VarEnv;
          end;
          Env := Frame.EnvStack.EnvAt(Frame.EnvStack.Count - 1);
          Frame.EnvStack.Delete(Frame.EnvStack.Count - 1);
          Frame.Env := Env;
          FCurrentEnv := Env;
        end;
        // Снимаем только временные значения, появившиеся после входа в try.
        // Внешние for-in итераторы и уже вычисленные операнды сохраняются.
        // EN: Pop only temporary values that appeared after try entry. Outer for-in iterators and already
        // EN: computed operands are preserved.
        if Frame.TryDepths <> nil then
          TryDepth := Frame.TryDepths.DepthAt(H.TryId)
        else
          TryDepth := 0;
        if TryDepth < Base then
          TryDepth := Base;
        FStack.Truncate(TryDepth);
        if Ex.Value <> nil then
          Push(Ex.Value)
        else
          Push(FHeap.Undefined);
        FExceptionActive := False;
        PC := H.HandlerPC;
        Handled := True;
      end;
    end;
    if not Handled then
      Break;
  end;
  finally
    FCurrentEnv := OldCurrentEnv;
    FCurrentVarEnv := OldCurrentVarEnv;
    if not Suspended then
    begin
      FStack.Truncate(Base);
      FFrames.RemoveFrame(Frame);
    end;
    SetExceptionMask(OldFPU);
  end;
end;

// %GeneratorPrototype%: next/return/throw/[Symbol.iterator] и toStringTag.
// Создаётся лениво, чтобы использовать уже инициализированный %IteratorPrototype%.
// EN: %GeneratorPrototype%: next/return/throw/[Symbol.iterator] and
// toStringTag. Created lazily so the initialized %IteratorPrototype% is used.
procedure TJSVM.EnsureGeneratorPrototype;
var
  Base: TJSObject;
  Ctor: TJSValue;
begin
  if FGeneratorPrototype <> nil then
    Exit;
  Base := FHeap.IteratorPrototype;
  if Base = nil then
    Base := FHeap.ObjectPrototype;
  FGeneratorPrototype := FHeap.NewObject(Base);
  FGeneratorPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 1, @GeneratorNext, nil), True, False, True);
  FGeneratorPrototype.DefineDataProperty('return',
    FHeap.NewNativeFunction('return', 1, @GeneratorReturn, nil), True, False, True);
  FGeneratorPrototype.DefineDataProperty('throw',
    FHeap.NewNativeFunction('throw', 1, @GeneratorThrow, nil), True, False, True);
  FGeneratorPrototype.DefineDataProperty(
    FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0, @GeneratorSelf, nil),
    True, False, True);
  FGeneratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('Generator'),
    False, False, True);

  // %GeneratorFunction% и %GeneratorFunction.prototype%: цепочка
  // generator-функция -> GeneratorFunction.prototype -> Function.prototype.
  // EN: %GeneratorFunction% and %GeneratorFunction.prototype%: generator
  // function -> GeneratorFunction.prototype -> Function.prototype.
  FGeneratorFunctionPrototype := FHeap.NewObject(FHeap.FunctionPrototype);
  FGeneratorFunction := FHeap.NewNativeFunction('GeneratorFunction', 1,
    @GeneratorFunctionConstructor, nil);
  FGeneratorFunction.IsConstructor := True;
  if FHeap.Global <> nil then
  begin
    Ctor := FHeap.Global.Get('Function');
    if Ctor is TJSObject then
      FGeneratorFunction.Prototype := TJSObject(Ctor);
  end;
  FGeneratorFunction.DefineDataProperty('prototype',
    FGeneratorFunctionPrototype, False, False, False);
  FGeneratorFunctionPrototype.DefineDataProperty('constructor',
    FGeneratorFunction, False, False, True);
  FGeneratorFunctionPrototype.DefineDataProperty('prototype',
    FGeneratorPrototype, False, False, True);
  FGeneratorFunctionPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('GeneratorFunction'),
    False, False, True);
  FGeneratorPrototype.DefineDataProperty('constructor',
    FGeneratorFunctionPrototype, False, False, True);
end;

// Dynamic GeneratorFunction: исходник оборачивается в generator function
// expression, компилируется eval-путём и получает обычную цепочку
// %GeneratorFunction.prototype%.
// EN: Dynamic GeneratorFunction: the source is wrapped in a generator function
// expression, compiled through the eval path and gets the regular
// %GeneratorFunction.prototype% chain.
// %AsyncFunction.prototype% и %AsyncFunction%: async-функции наследуют
// restricted caller/arguments и Symbol.toStringTag. AsyncFunction не глобальный.
// EN: %AsyncFunction.prototype% and %AsyncFunction%: async functions inherit
// restricted caller/arguments and Symbol.toStringTag. AsyncFunction is not global.
// Intrinsics async generators: %AsyncIteratorPrototype%,
// %AsyncGeneratorPrototype%, %AsyncGeneratorFunctionPrototype% и
// %AsyncGeneratorFunction%. Последний не является глобальным.
// EN: Async generator intrinsics: %AsyncIteratorPrototype%,
// %AsyncGeneratorPrototype%, %AsyncGeneratorFunctionPrototype% and
// %AsyncGeneratorFunction%. The latter is not global.
procedure TJSVM.EnsureAsyncGeneratorPrototype;
var
  Ctor: TJSValue;
begin
  if FAsyncGeneratorPrototype <> nil then
    Exit;
  FAsyncIteratorPrototype := FHeap.NewObject(FHeap.ObjectPrototype);
  FAsyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolAsyncIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.asyncIterator]', 0,
      @AsyncGeneratorSelf, nil), True, False, True);
  FAsyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolAsyncDispose.StringValue,
    FHeap.NewNativeFunction('[Symbol.asyncDispose]', 0,
      @AsyncIteratorAsyncDispose, nil), True, False, True);
  FAsyncGeneratorPrototype := FHeap.NewObject(FAsyncIteratorPrototype);
  FAsyncGeneratorPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 1, @AsyncGeneratorNext, nil),
    True, False, True);
  FAsyncGeneratorPrototype.DefineDataProperty('return',
    FHeap.NewNativeFunction('return', 1, @AsyncGeneratorReturn, nil),
    True, False, True);
  FAsyncGeneratorPrototype.DefineDataProperty('throw',
    FHeap.NewNativeFunction('throw', 1, @AsyncGeneratorThrow, nil),
    True, False, True);
  FAsyncGeneratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('AsyncGenerator'),
    False, False, True);
  FAsyncGeneratorFunctionPrototype := FHeap.NewObject(FHeap.FunctionPrototype);
  FAsyncGeneratorFunction := FHeap.NewNativeFunction('AsyncGeneratorFunction',
    1, @AsyncGeneratorConstructor, nil);
  FAsyncGeneratorFunction.IsConstructor := True;
  if FHeap.Global <> nil then
  begin
    Ctor := FHeap.Global.Get('Function');
    if Ctor is TJSObject then
      FAsyncGeneratorFunction.Prototype := TJSObject(Ctor);
  end;
  FAsyncGeneratorFunction.DefineDataProperty('prototype',
    FAsyncGeneratorFunctionPrototype, False, False, False);
  FAsyncGeneratorFunctionPrototype.DefineDataProperty('prototype',
    FAsyncGeneratorPrototype, False, False, True);
  FAsyncGeneratorFunctionPrototype.DefineDataProperty('constructor',
    FAsyncGeneratorFunction, False, False, True);
  FAsyncGeneratorFunctionPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('AsyncGeneratorFunction'),
    False, False, True);
  FAsyncGeneratorPrototype.DefineDataProperty('constructor',
    FAsyncGeneratorFunctionPrototype, False, False, True);
end;

function TJSVM.CreateAsyncGeneratorFromSource(const AParams,
  ABody: UnicodeString): TJSValue;
var
  Name: UnicodeString;
  Source: UnicodeString;
begin
  Inc(FHelperCounter);
  Name := '$asyncgenfn' + UnicodeString(IntToStr(FHelperCounter));
  Source := 'var ' + Name + ' = async function* anonymous(' + AParams + ') {' +
    ABody + '};';
  EvalInEnv(Source, FGlobalEnv, '<AsyncGeneratorFunction>');
  Result := FHeap.Global.Get(Name);
  FHeap.Global.DeleteProperty(Name, False);
end;

function TJSVM.AsyncGeneratorConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  Params, BodyText: UnicodeString;
begin
  Params := '';
  BodyText := '';
  if (AArgs <> nil) and (AArgs.Count > 0) then
  begin
    for I := 0 to AArgs.Count - 2 do
    begin
      if I > 0 then
        Params := Params + ',';
      Params := Params + AArgs.ValueAt(I).ToString;
    end;
    BodyText := AArgs.ValueAt(AArgs.Count - 1).ToString;
  end;
  Result := CreateAsyncGeneratorFromSource(Params, BodyText);
end;

procedure TJSVM.EnsureAsyncFunctionPrototype;
var
  Ctor: TJSValue;
begin
  if FAsyncFunctionPrototype <> nil then
    Exit;
  FAsyncFunctionPrototype := FHeap.NewObject(FHeap.FunctionPrototype);
  FAsyncFunction := FHeap.NewNativeFunction('AsyncFunction', 1,
    @AsyncFunctionConstructor, nil);
  FAsyncFunction.IsConstructor := True;
  if FHeap.Global <> nil then
  begin
    Ctor := FHeap.Global.Get('Function');
    if Ctor is TJSObject then
      FAsyncFunction.Prototype := TJSObject(Ctor);
  end;
  FAsyncFunction.DefineDataProperty('prototype', FAsyncFunctionPrototype,
    False, False, False);
  FAsyncFunctionPrototype.DefineDataProperty('constructor', FAsyncFunction,
    False, False, True);
  FAsyncFunctionPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('AsyncFunction'),
    False, False, True);
end;

function TJSVM.CreateAsyncFunctionFromSource(const AParams,
  ABody: UnicodeString): TJSValue;
var
  Name: UnicodeString;
  Source: UnicodeString;
begin
  Inc(FHelperCounter);
  Name := '$asyncfn' + UnicodeString(IntToStr(FHelperCounter));
  Source := 'var ' + Name + ' = async function anonymous(' + AParams + ') {' +
    ABody + '};';
  EvalInEnv(Source, FGlobalEnv, '<AsyncFunction>');
  Result := FHeap.Global.Get(Name);
  FHeap.Global.DeleteProperty(Name, False);
end;

function TJSVM.AsyncFunctionConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  Params, BodyText: UnicodeString;
begin
  Params := '';
  BodyText := '';
  if (AArgs <> nil) and (AArgs.Count > 0) then
  begin
    for I := 0 to AArgs.Count - 2 do
    begin
      if I > 0 then
        Params := Params + ',';
      Params := Params + AArgs.ValueAt(I).ToString;
    end;
    BodyText := AArgs.ValueAt(AArgs.Count - 1).ToString;
  end;
  Result := CreateAsyncFunctionFromSource(Params, BodyText);
end;

procedure TJSVM.EnsureAsyncFromSyncPrototype;
begin
  if FAsyncFromSyncIteratorPrototype <> nil then
    Exit;
  FAsyncFromSyncIteratorPrototype := FHeap.NewObject(FHeap.ObjectPrototype);
  FAsyncFromSyncIteratorPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 1, @AsyncFromSyncNext, nil), True, False, True);
  FAsyncFromSyncIteratorPrototype.DefineDataProperty('return',
    FHeap.NewNativeFunction('return', 1, @AsyncFromSyncReturn, nil), True, False, True);
  FAsyncFromSyncIteratorPrototype.DefineDataProperty('throw',
    FHeap.NewNativeFunction('throw', 1, @AsyncFromSyncThrow, nil), True, False, True);
  FAsyncFromSyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolAsyncIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.asyncIterator]', 0, @AsyncFromSyncSelf, nil),
    True, False, True);
  FAsyncFromSyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('Async-from-Sync Iterator'),
    False, False, True);
end;

function TJSVM.GetAsyncIterator(const AValue: TJSValue): TJSValue;
var
  M, Iter: TJSValue;
  Args: TJSValueList;
  Wrapper: TJSAsyncFromSyncIterator;
begin
  if AValue.IsUndefined or AValue.IsNull then
    ThrowError('TypeError: cannot iterate null/undefined', 0, 0);
  M := GetPropertyValue(AValue, FHeap.SymbolAsyncIterator.StringValue);
  if (not M.IsUndefined) and (not M.IsNull) and (not (M is TJSFunction)) then
    ThrowError('TypeError: Symbol.asyncIterator is not a function', 0, 0);
  if M is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Result := CallFunction(TJSFunction(M), AValue, Args, False);
    finally
      Args.Free;
    end;
    if not Result.IsObject then
      ThrowError('TypeError: async iterator is not object', 0, 0);
    Exit;
  end;
  M := GetPropertyValue(AValue, FHeap.SymbolIterator.StringValue);
  if (not M.IsUndefined) and (not M.IsNull) and (not (M is TJSFunction)) then
    ThrowError('TypeError: Symbol.iterator is not a function', 0, 0);
  if not (M is TJSFunction) then
    ThrowError('TypeError: value is not async or sync iterable', 0, 0);
  Args := TJSValueList.Create;
  try
    Iter := CallFunction(TJSFunction(M), AValue, Args, False);
  finally
    Args.Free;
  end;
  if not Iter.IsObject then
    ThrowError('TypeError: iterator is not object', 0, 0);
  EnsureAsyncFromSyncPrototype;
  Wrapper := TJSAsyncFromSyncIterator.Create(FHeap,
    FAsyncFromSyncIteratorPrototype, Iter);
  FHeap.Register(Wrapper);
  Result := Wrapper;
end;

function TJSVM.AsyncFromSyncCall(AIterator: TJSValue;
  const AMethod: UnicodeString; const AArg: TJSValue;
  out AResultPromise: TJSValue): TJSValue;
var
  Source, M, R, Value: TJSValue;
  Args: TJSValueList;
  State: TJSAsyncFromSyncState;
  OnValue, OnReject: TJSFunction;
begin
  AResultPromise := FAsyncHost.AsyncNewPromise;
  if not (AIterator is TJSAsyncFromSyncIterator) then
  begin
    FAsyncHost.AsyncSettle(AResultPromise,
      ErrorValueForMessage('TypeError: incompatible async iterator'), True);
    Exit(AResultPromise);
  end;
  Source := TJSAsyncFromSyncIterator(AIterator).Source;
  M := GetPropertyValue(Source, AMethod);
  if M.IsUndefined or M.IsNull then
  begin
    if AMethod = 'return' then
    begin
      R := FHeap.NewObject(FHeap.ObjectPrototype);
      R.AsObject.DefineDataProperty('value', AArg, True, True, True);
      R.AsObject.DefineDataProperty('done', FHeap.TrueValue, True, True, True);
      FAsyncHost.AsyncSettle(AResultPromise, R, False);
    end
    else
      FAsyncHost.AsyncSettle(AResultPromise,
        ErrorValueForMessage('TypeError: iterator method is not a function'), True);
    Exit(AResultPromise);
  end;
  if not (M is TJSFunction) then
  begin
    FAsyncHost.AsyncSettle(AResultPromise,
      ErrorValueForMessage('TypeError: iterator method is not a function'), True);
    Exit(AResultPromise);
  end;
  Args := TJSValueList.Create;
  try
    if AMethod <> 'next' then
      Args.AddValue(AArg);
    try
      R := CallFunction(TJSFunction(M), Source, Args, False);
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          FAsyncHost.AsyncSettle(AResultPromise, E.Value, True)
        else
          FAsyncHost.AsyncSettle(AResultPromise,
            ErrorValueForMessage(E.Message), True);
        Exit(AResultPromise);
      end;
    end;
  finally
    Args.Free;
  end;
  if not R.IsObject then
  begin
    FAsyncHost.AsyncSettle(AResultPromise,
      ErrorValueForMessage('TypeError: iterator result is not object'), True);
    Exit(AResultPromise);
  end;
  State := TJSAsyncFromSyncState.Create(FHeap, FHeap.ObjectPrototype,
    AResultPromise, R.AsObject.Get('done').ToBoolean);
  FHeap.Register(State);
  OnValue := FHeap.NewNativeFunction('', 1, @AsyncFromSyncValue, Pointer(State));
  OnValue.DefineDataProperty('@@async', State, False, False, False);
  OnReject := FHeap.NewNativeFunction('', 1, @AsyncFromSyncReject, Pointer(State));
  OnReject.DefineDataProperty('@@async', State, False, False, False);
  Value := FAsyncHost.AsyncResolveValue(R.AsObject.Get('value'));
  State.AwaitPromise := Value;
  FAsyncHost.AsyncThen(Value, OnValue, OnReject);
  Result := AResultPromise;
end;

function TJSVM.AsyncFromSyncNext(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  P: TJSValue;
begin
  Result := AsyncFromSyncCall(AThis, 'next', FHeap.Undefined, P);
end;

function TJSVM.AsyncFromSyncReturn(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value, P: TJSValue;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Result := AsyncFromSyncCall(AThis, 'return', Value, P);
end;

function TJSVM.AsyncFromSyncThrow(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value, P: TJSValue;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Result := AsyncFromSyncCall(AThis, 'throw', Value, P);
end;

function TJSVM.AsyncFromSyncSelf(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

function TJSVM.AsyncFromSyncValue(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  State: TJSAsyncFromSyncState;
  Value, R: TJSValue;
  Obj: TJSObject;
begin
  State := TJSAsyncFromSyncState(AUserData);
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  Obj.DefineDataProperty('value', Value, True, True, True);
  Obj.DefineDataProperty('done', FHeap.NewBoolean(State.Done), True, True, True);
  R := Obj;
  State.AwaitPromise := nil;
  FAsyncHost.AsyncSettle(State.ResultPromise, R, False);
  Result := FHeap.Undefined;
end;

function TJSVM.AsyncFromSyncReject(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  State: TJSAsyncFromSyncState;
  Value: TJSValue;
begin
  State := TJSAsyncFromSyncState(AUserData);
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  State.AwaitPromise := nil;
  FAsyncHost.AsyncSettle(State.ResultPromise, Value, True);
  Result := FHeap.Undefined;
end;

function TJSVM.CreateGeneratorFromSource(const AParams,
  ABody: UnicodeString): TJSValue;
var
  Name: UnicodeString;
  Source: UnicodeString;
begin
  Inc(FHelperCounter);
  Name := '$genfn' + UnicodeString(IntToStr(FHelperCounter));
  Source := 'var ' + Name + ' = function* anonymous(' + AParams + ') {' +
    ABody + '};';
  EvalInEnv(Source, FGlobalEnv, '<GeneratorFunction>');
  Result := FHeap.Global.Get(Name);
  FHeap.Global.DeleteProperty(Name, False);
end;

function TJSVM.GeneratorFunctionConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  Params, BodyText: UnicodeString;
begin
  Params := '';
  BodyText := '';
  if (AArgs <> nil) and (AArgs.Count > 0) then
  begin
    for I := 0 to AArgs.Count - 2 do
    begin
      if I > 0 then
        Params := Params + ',';
      Params := Params + AArgs.ValueAt(I).ToString;
    end;
    BodyText := AArgs.ValueAt(AArgs.Count - 1).ToString;
  end;
  Result := CreateGeneratorFromSource(Params, BodyText);
end;

function TJSVM.MakeGeneratorResult(const AValue: TJSValue;
  ADone: Boolean): TJSValue;
var
  Obj: TJSObject;
begin
  Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  Obj.DefineDataProperty('value', AValue, True, True, True);
  Obj.DefineDataProperty('done', FHeap.NewBoolean(ADone), True, True, True);
  Result := Obj;
end;

// Вызов generator-функции: параметры/hoisting выполняются сразу (до первого
// next), затем кадр приостанавливается на opGeneratorStart и переходит во
// владение объектом-генератором.
// EN: Generator function call: parameters/hoisting run immediately (before
// the first next), then the frame suspends at opGeneratorStart and is owned by
// the generator object.
function TJSVM.CreateGenerator(AFunction: TJSFunction; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  Proto: TJSFunctionProto;
  Env: TJSEnv;
  CalleeEnv: TJSEnv;
  B: TJSBinding;
  I: Integer;
  ArgsObj: TJSArray;
  ThisValue: TJSValue;
  HasArgumentsParam: Boolean;
  Frame: TJSFrame;
  Gen: TJSGenerator;
  Prototype: TJSObject;
  ProtoVal: TJSValue;
begin
  Proto := TJSFunctionProto(AFunction.Proto);
  CalleeEnv := nil;
  if Proto.UseLocalSlots then
    Env := AFunction.Env
  else
  begin
    if Proto.HasParameterExpressions and (not AFunction.StrictMode) then
    begin
      CalleeEnv := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
      FHeap.RegisterEnv(CalleeEnv);
      Env := TJSEnv.CreateDeclarative(FHeap, CalleeEnv);
    end
    else
      Env := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
    FHeap.RegisterEnv(Env);
    HasArgumentsParam := False;
    for I := 0 to Proto.ParamNames.Count - 1 do
    begin
      if Proto.ParamNames.NameAt(I) = 'arguments' then
        HasArgumentsParam := True;
      B := Env.CreateMutableBindingId(Proto.ParamNameIdAt(I), False);
      if (not Proto.HasComplexParams) and (I < AArgs.Count) then
        B.Value := AArgs.ValueAt(I)
      else
        B.Value := FHeap.Undefined;
      B.Initialized := not Proto.HasComplexParams;
    end;
    if (not AFunction.IsArrow) and (not HasArgumentsParam) and
      (Proto.NeedsArguments or Self.DebugActive) then
    begin
      ArgsObj := MakeArguments(AArgs, AFunction, Env, Proto);
      B := Env.CreateMutableBinding('arguments', False);
      B.Value := ArgsObj;
      B.Initialized := True;
    end;
  end;
  if AFunction.IsArrow then
  begin
    if AFunction.ArrowThisBox <> nil then
      ThisValue := AFunction.ArrowThisBox.Value
    else
      ThisValue := AFunction.ArrowThis;
  end
  else
  begin
    ThisValue := AThis;
    if not AFunction.StrictMode then
    begin
      if ThisValue.IsUndefined or ThisValue.IsNull then
        ThisValue := FHeap.Global
      else if ThisValue.IsString then
        ThisValue := FHeap.NewStringObject(ThisValue.StringValue)
      else if ThisValue.IsNumber then
        ThisValue := FHeap.NewNumberObject(ThisValue.NumberValue)
      else if ThisValue.IsBoolean then
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue);
    end;
  end;
  Frame := TJSFrame.Create(Proto, AFunction, Env, ThisValue, nil,
    FStack.Length, AArgs);
  Frame.ThisBox := AFunction.ArrowThisBox;
  if CalleeEnv <> nil then
    Frame.VarEnv := CalleeEnv;
  FFrames.AddFrame(Frame);
  try
    RunFrameCore(Frame, True);
  except
    Frame.Free;
    raise;
  end;
  EnsureGeneratorPrototype;
  Prototype := FGeneratorPrototype;
  ProtoVal := AFunction.Get('prototype');
  if ProtoVal is TJSObject then
    Prototype := TJSObject(ProtoVal);
  Gen := TJSGenerator.Create(FHeap, Prototype, Frame);
  Frame.GeneratorObject := Gen;
  if not Frame.Suspended then
  begin
    Gen.State := gsCompleted;
    Gen.Frame := nil;
    Frame.Free;
  end;
  FHeap.Register(Gen);
  Result := Gen;
end;

// Вызов async generator-функции: параметры/hoisting выполняются сразу,
// тело стартует на первом next(). Возвращается объект-асинхронный генератор.
// EN: Async generator function call: parameters/hoisting run immediately, the
// body starts on the first next(). Returns an async generator object.
function TJSVM.CreateAsyncGenerator(AFunction: TJSFunction;
  const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  Proto: TJSFunctionProto;
  Env: TJSEnv;
  CalleeEnv: TJSEnv;
  B: TJSBinding;
  I: Integer;
  ArgsObj: TJSArray;
  ThisValue: TJSValue;
  HasArgumentsParam: Boolean;
  Frame: TJSFrame;
  Gen: TJSAsyncGenerator;
  Prototype: TJSObject;
  ProtoVal: TJSValue;
begin
  Prototype := FAsyncGeneratorPrototype;
  Proto := TJSFunctionProto(AFunction.Proto);
  CalleeEnv := nil;
  if Proto.UseLocalSlots then
    Env := AFunction.Env
  else
  begin
    if Proto.HasParameterExpressions and (not AFunction.StrictMode) then
    begin
      CalleeEnv := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
      FHeap.RegisterEnv(CalleeEnv);
      Env := TJSEnv.CreateDeclarative(FHeap, CalleeEnv);
    end
    else
      Env := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
    FHeap.RegisterEnv(Env);
    HasArgumentsParam := False;
    for I := 0 to Proto.ParamNames.Count - 1 do
    begin
      if Proto.ParamNames.NameAt(I) = 'arguments' then
        HasArgumentsParam := True;
      B := Env.CreateMutableBindingId(Proto.ParamNameIdAt(I), False);
      if (not Proto.HasComplexParams) and (I < AArgs.Count) then
        B.Value := AArgs.ValueAt(I)
      else
        B.Value := FHeap.Undefined;
      B.Initialized := not Proto.HasComplexParams;
    end;
    if (not AFunction.IsArrow) and (not HasArgumentsParam) and
      (Proto.NeedsArguments or Self.DebugActive) then
    begin
      ArgsObj := MakeArguments(AArgs, AFunction, Env, Proto);
      B := Env.CreateMutableBinding('arguments', False);
      B.Value := ArgsObj;
      B.Initialized := True;
    end;
  end;
  if AFunction.IsArrow then
  begin
    if AFunction.ArrowThisBox <> nil then
      ThisValue := AFunction.ArrowThisBox.Value
    else
      ThisValue := AFunction.ArrowThis;
  end
  else
  begin
    ThisValue := AThis;
    if not AFunction.StrictMode then
    begin
      if ThisValue.IsUndefined or ThisValue.IsNull then
        ThisValue := FHeap.Global
      else if ThisValue.IsString then
        ThisValue := FHeap.NewStringObject(ThisValue.StringValue)
      else if ThisValue.IsNumber then
        ThisValue := FHeap.NewNumberObject(ThisValue.NumberValue)
      else if ThisValue.IsBoolean then
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue);
    end;
  end;
  Frame := TJSFrame.Create(Proto, AFunction, Env, ThisValue,
    AFunction.ArrowNewTarget, FStack.Length, AArgs);
  Frame.ThisBox := AFunction.ArrowThisBox;
  if CalleeEnv <> nil then
    Frame.VarEnv := CalleeEnv;
  FFrames.AddFrame(Frame);
  try
    RunFrameCore(Frame, True);
  except
    Frame.Free;
    raise;
  end;
  EnsureAsyncGeneratorPrototype;
  ProtoVal := AFunction.Get('prototype');
  if ProtoVal is TJSObject then
    Prototype := TJSObject(ProtoVal);
  Gen := TJSAsyncGenerator.Create(FHeap, Prototype, Frame, Self);
  FHeap.Register(Gen);
  Frame.GeneratorObject := Gen;
  if not Frame.Suspended then
  begin
    Gen.State := gsCompleted;
    Gen.Frame := nil;
    Frame.Free;
  end;
  Result := Gen;
end;

function TJSVM.ResumeAsyncGenerator(AGenerator: TJSAsyncGenerator;
  AKind: TJSGeneratorResumeKind; const AValue: TJSValue): TJSValue;
var
  P: TJSValue;
  R: TJSAsyncGeneratorRequest;
begin
  P := FAsyncHost.AsyncNewPromise;
  // Caller-visible Promise roots the generator while a request is pending.
  // EN: The caller-visible Promise roots the generator while a request is pending.
  TJSObject(P).DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
  R := TJSAsyncGeneratorRequest.Create(AKind, AValue, P);
  AGenerator.Requests.AddRequest(R);
  if AGenerator.State <> gsExecuting then
    ProcessAsyncGeneratorQueue(AGenerator);
  Result := P;
end;

procedure TJSVM.CompleteAsyncGeneratorRequest(ARequest: TJSAsyncGeneratorRequest);
begin
  if ARequest.Kind = grkThrow then
    FAsyncHost.AsyncSettle(ARequest.Promise, ARequest.Value, True)
  else if ARequest.Kind = grkReturn then
    SettleAsyncGeneratorResult(ARequest.Promise, ARequest.Value)
  else
    SettleAsyncGeneratorResult(ARequest.Promise, FHeap.Undefined);
  ARequest.Free;
end;

procedure TJSVM.ProcessAsyncGeneratorQueue(AGenerator: TJSAsyncGenerator);
var
  R: TJSAsyncGeneratorRequest;
begin
  if AGenerator.Processing or (AGenerator.State = gsExecuting) then
    Exit;
  AGenerator.Processing := True;
  try
    while (AGenerator.State <> gsExecuting) and
      (AGenerator.Requests.Count > 0) do
    begin
      R := AGenerator.Requests.RequestAt(0);
      AGenerator.Requests.RemoveFirst;
      StartAsyncGeneratorRequest(AGenerator, R);
    end;
  finally
    AGenerator.Processing := False;
  end;
end;

procedure TJSVM.StartAsyncGeneratorRequest(AGenerator: TJSAsyncGenerator;
  ARequest: TJSAsyncGeneratorRequest);
var
  Frame: TJSFrame;
begin
  if AGenerator.State = gsCompleted then
  begin
    CompleteAsyncGeneratorRequest(ARequest);
    Exit;
  end;
  if AGenerator.State = gsExecuting then
  begin
    AGenerator.Requests.AddRequest(ARequest);
    Exit;
  end;
  Frame := AGenerator.Frame;
  AGenerator.PendingPromise := ARequest.Promise;
  if (AGenerator.State = gsSuspendedStart) and
    ((ARequest.Kind = grkReturn) or (ARequest.Kind = grkThrow)) then
  begin
    AGenerator.State := gsCompleted;
    AGenerator.Frame := nil;
    AGenerator.PendingPromise := nil;
    Frame.Free;
    if ARequest.Kind = grkReturn then
      SettleAsyncGeneratorResult(ARequest.Promise, ARequest.Value)
    else
      FAsyncHost.AsyncSettle(ARequest.Promise, ARequest.Value, True);
    ARequest.Free;
    Exit;
  end;
  AGenerator.State := gsExecuting;
  Frame.ResumeKind := ARequest.Kind;
  Frame.ResumeValue := ARequest.Value;
  ARequest.Free;
  FFrames.AddFrame(Frame);
  ResumeAsyncGeneratorFrame(AGenerator);
end;

procedure TJSVM.ResumeAsyncGeneratorFrame(AGenerator: TJSAsyncGenerator);
var
  V, P: TJSValue;
  Frame: TJSFrame;
begin
  Frame := AGenerator.Frame;
  if Frame = nil then
    Exit;
  try
    V := RunFrameCore(Frame, False);
  except
    on E: EJSThrow do
    begin
      AGenerator.State := gsCompleted;
      AGenerator.Frame := nil;
      P := AGenerator.PendingPromise;
      AGenerator.PendingPromise := nil;
      Frame.Free;
      if P <> nil then
      begin
        if E.Value <> nil then
          FAsyncHost.AsyncSettle(P, E.Value, True)
        else
          FAsyncHost.AsyncSettle(P, ErrorValueForMessage(E.Message), True);
      end;
      FExceptionActive := False;
      ProcessAsyncGeneratorQueue(AGenerator);
      Exit;
    end;
    on E: Exception do
    begin
      AGenerator.State := gsCompleted;
      AGenerator.Frame := nil;
      Frame.Free;
      ProcessAsyncGeneratorQueue(AGenerator);
      raise;
    end;
  end;
  if Frame.Suspended then
  begin
    case Frame.SuspendKind of
      fskAwait:
        StartAsyncGeneratorAwait(AGenerator);
      fskYield, fskYieldStar, fskAsyncYieldStarYield:
        begin
          AGenerator.State := gsSuspendedYield;
          P := AGenerator.PendingPromise;
          AGenerator.PendingPromise := nil;
          if P <> nil then
            FAsyncHost.AsyncSettle(P,
              MakeGeneratorResult(Frame.SuspendValue, False), False);
          ProcessAsyncGeneratorQueue(AGenerator);
        end;
    end;
  end
  else
  begin
    AGenerator.State := gsCompleted;
    AGenerator.Frame := nil;
    P := AGenerator.PendingPromise;
    AGenerator.PendingPromise := nil;
    Frame.Free;
    if P <> nil then
      SettleAsyncGeneratorResult(P, V);
    ProcessAsyncGeneratorQueue(AGenerator);
  end;
end;

// Завершение async generator: значение await-ится, затем result promise
// получает {value, done:true}; rejected value отклоняет result.
// EN: Async generator completion: the value is awaited, then the result
// promise receives {value, done:true}; a rejected value rejects the result.
procedure TJSVM.SettleAsyncGeneratorResult(const APromise, AValue: TJSValue);
var
  ValuePromise: TJSValue;
  State: TJSAsyncFromSyncState;
  OnValue, OnReject: TJSFunction;
begin
  try
    ValuePromise := FAsyncHost.AsyncResolveValue(AValue);
    State := TJSAsyncFromSyncState.Create(FHeap, FHeap.ObjectPrototype,
      APromise, True);
    FHeap.Register(State);
    State.AwaitPromise := ValuePromise;
    OnValue := FHeap.NewNativeFunction('', 1, @AsyncFromSyncValue,
      Pointer(State));
    OnValue.DefineDataProperty('@@async', State, False, False, False);
    OnReject := FHeap.NewNativeFunction('', 1, @AsyncFromSyncReject,
      Pointer(State));
    OnReject.DefineDataProperty('@@async', State, False, False, False);
    FAsyncHost.AsyncThen(ValuePromise, OnValue, OnReject);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        FAsyncHost.AsyncSettle(APromise, E.Value, True)
      else
        FAsyncHost.AsyncSettle(APromise,
          ErrorValueForMessage(E.Message), True);
    end;
  end;
end;

procedure TJSVM.StartAsyncGeneratorAwait(AGenerator: TJSAsyncGenerator);
var
  AwaitPromise: TJSValue;
  OnValue, OnReject: TJSFunction;
  P: TJSValue;
begin
  try
    AwaitPromise := FAsyncHost.AsyncResolveValue(
      AGenerator.Frame.SuspendValue);
    AGenerator.AwaitPromise := AwaitPromise;
    OnValue := FHeap.NewNativeFunction('', 1, @AsyncGeneratorFulfilled,
      Pointer(AGenerator));
    OnValue.DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
    OnReject := FHeap.NewNativeFunction('', 1, @AsyncGeneratorRejected,
      Pointer(AGenerator));
    OnReject.DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
    FAsyncHost.AsyncThen(AwaitPromise, OnValue, OnReject);
  except
    on E: EJSThrow do
    begin
      P := AGenerator.PendingPromise;
      AGenerator.PendingPromise := nil;
      AGenerator.State := gsCompleted;
      AGenerator.Frame.Free;
      AGenerator.Frame := nil;
      if P <> nil then
      begin
        if E.Value <> nil then
          FAsyncHost.AsyncSettle(P, E.Value, True)
        else
          FAsyncHost.AsyncSettle(P, ErrorValueForMessage(E.Message), True);
      end;
      ProcessAsyncGeneratorQueue(AGenerator);
    end;
  end;
end;

procedure TJSVM.ResumeAsyncGeneratorAwait(AGenerator: TJSAsyncGenerator;
  const AValue: TJSValue; ARejected: Boolean);
begin
  if AGenerator.Frame = nil then
    Exit;
  AGenerator.AwaitPromise := nil;
  AGenerator.Frame.ResumeKind := grkNext;
  if ARejected then
    AGenerator.Frame.ResumeKind := grkThrow;
  AGenerator.Frame.ResumeValue := AValue;
  FFrames.AddFrame(AGenerator.Frame);
  ResumeAsyncGeneratorFrame(AGenerator);
end;

function TJSVM.AsyncGeneratorFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  ResumeAsyncGeneratorAwait(TJSAsyncGenerator(AUserData), Value, False);
  Result := FHeap.Undefined;
end;

function TJSVM.AsyncGeneratorRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  ResumeAsyncGeneratorAwait(TJSAsyncGenerator(AUserData), Value, True);
  Result := FHeap.Undefined;
end;

// %AsyncIteratorPrototype%[@@asyncDispose]: вызвать return(), дождаться его
// Promise и вернуть Promise, который resolve-ится undefined или reject-ится.
// EN: %AsyncIteratorPrototype%[@@asyncDispose]: call return(), await its
// EN: Promise and return a Promise resolved with undefined or rejected.
function TJSVM.AsyncIteratorAsyncDispose(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  O: TJSObject;
  Ret, R, Src, P, StateObj: TJSValue;
  State: TJSAsyncDisposeState;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: asyncDispose receiver is not an object',
      nil, 0, 0);
  O := TJSObject(AThis);
  if FAsyncHost = nil then
    raise EJSInternalError.Create('async host is not initialized');
  P := FAsyncHost.AsyncNewPromise;
  State := TJSAsyncDisposeState.Create(FHeap, FHeap.ObjectPrototype, P, nil);
  FHeap.Register(State);
  StateObj := State;
  try
    Ret := O.Get('return');
    if Ret.IsUndefined or Ret.IsNull then
    begin
      FAsyncHost.AsyncSettle(P, FHeap.Undefined, False);
      Exit(P);
    end;
    if not (Ret is TJSFunction) then
      raise EJSThrow.Create('TypeError: iterator.return is not a function',
        nil, 0, 0);
    R := TJSFunction(Ret).Call(O, nil);
    Src := FAsyncHost.AsyncResolveValue(R);
    FAsyncHost.AsyncThen(Src,
      FHeap.NewNativeFunction('', 1, @AsyncDisposeFulfilled, StateObj),
      FHeap.NewNativeFunction('', 1, @AsyncDisposeRejected, StateObj));
  except
    on E: EJSThrow do
      FAsyncHost.AsyncSettle(P, E.Value, True);
  end;
  Result := P;
end;

function TJSVM.AsyncGeneratorNext(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Value, P: TJSValue;
begin
  if not (AThis is TJSAsyncGenerator) then
  begin
    P := FAsyncHost.AsyncNewPromise;
    FAsyncHost.AsyncSettle(P,
      ErrorValueForMessage('TypeError: incompatible async generator receiver'),
      True);
    Exit(P);
  end;
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Result := ResumeAsyncGenerator(TJSAsyncGenerator(AThis), grkNext, Value);
end;

function TJSVM.AsyncGeneratorReturn(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Value, P: TJSValue;
begin
  if not (AThis is TJSAsyncGenerator) then
  begin
    P := FAsyncHost.AsyncNewPromise;
    FAsyncHost.AsyncSettle(P,
      ErrorValueForMessage('TypeError: incompatible async generator receiver'),
      True);
    Exit(P);
  end;
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Result := ResumeAsyncGenerator(TJSAsyncGenerator(AThis), grkReturn, Value);
end;

function TJSVM.AsyncGeneratorThrow(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Value, P: TJSValue;
begin
  if not (AThis is TJSAsyncGenerator) then
  begin
    P := FAsyncHost.AsyncNewPromise;
    FAsyncHost.AsyncSettle(P,
      ErrorValueForMessage('TypeError: incompatible async generator receiver'),
      True);
    Exit(P);
  end;
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Result := ResumeAsyncGenerator(TJSAsyncGenerator(AThis), grkThrow, Value);
end;

function TJSVM.AsyncGeneratorSelf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSAsyncGenerator) then
    ThrowError('TypeError: [Symbol.asyncIterator] called on incompatible receiver',
      0, 0);
  Result := AThis;
end;

// Settle completion Promise и, если задан, уведомляет owner (module
// evaluation). Callback вызывается после AsyncSettle; ошибки callback-а не
// являются JS-исключениями и не должны попадать в Promise reaction.
// EN: Settles the completion Promise and notifies the owner (module
// evaluation) when configured. The callback runs after AsyncSettle; callback
// failures are not JS exceptions and must not leak into a Promise reaction.
procedure TJSVM.SettleAsyncContext(AContext: TJSAsyncContext;
  const AValue: TJSValue; ARejected: Boolean);
begin
  if (not ARejected) and AContext.HasCompletionValue then
    FAsyncHost.AsyncSettle(AContext.Promise, AContext.CompletionValue, False)
  else
    FAsyncHost.AsyncSettle(AContext.Promise, AValue, ARejected);
  if Assigned(AContext.OnSettled) then
    AContext.OnSettled(AContext, AValue, ARejected);
end;

// Запускает module body как async-кадр с completion Promise. Для модуля без
// top-level await кадр завершается сразу; для TLA — через StartAsyncAwait и
// обычный ResumeAsync. Возвращается Promise, fulfilled namespace-ом.
// EN: Runs a module body as an async frame with a completion Promise. A module
// without top-level await completes immediately; a TLA module suspends through
// StartAsyncAwait and the regular ResumeAsync. The returned Promise fulfils
// with the namespace.
function TJSVM.CreateAsyncModuleEvaluation(AProto: TJSFunctionProto;
  AEnv: TJSEnv; const ACompletionPromise, ACompletionValue: TJSValue;
  AOwner: TObject; AOnSettled: TJSAsyncSettledEvent): TJSValue;
var
  Frame: TJSFrame;
  Context: TJSAsyncContext;
  V: TJSValue;
begin
  if FAsyncHost = nil then
    ThrowError('internal: async host is not configured', 0, 0);
  V := ACompletionPromise;
  if V = nil then
    V := FAsyncHost.AsyncNewPromise;
  Frame := TJSFrame.Create(AProto, nil, AEnv, FHeap.Undefined, nil,
    FStack.Length, nil);
  Context := TJSAsyncContext.Create(FHeap, FHeap.ObjectPrototype, Frame, V,
    Self);
  Context.Owner := AOwner;
  Context.CompletionValue := ACompletionValue;
  Context.HasCompletionValue := True;
  Context.OnSettled := AOnSettled;
  FHeap.Register(Context);
  Frame.AsyncContext := Context;
  FFrames.AddFrame(Frame);
  try
    V := RunFrameCore(Frame, False);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        SettleAsyncContext(Context, E.Value, True)
      else
        SettleAsyncContext(Context, ErrorValueForMessage(E.Message), True);
      FExceptionActive := False;
      Context.Frame := nil;
      Frame.Free;
      Result := Context.Promise;
      Exit;
    end;
    on E: Exception do
    begin
      Context.Frame := nil;
      Frame.Free;
      raise;
    end;
  end;
  if Frame.Suspended then
    StartAsyncAwait(Context)
  else
  begin
    SettleAsyncContext(Context, ACompletionValue, False);
    Context.Frame := nil;
    Frame.Free;
  end;
  Result := Context.Promise;
end;

// Создаёт Promise и сразу запускает тело async-функции до первого await.
// Параметры/hoisting выполняются при вызове; ошибка на любом этапе
// отклоняет result Promise, а не выбрасывается наружу.
// EN: Creates a Promise and immediately starts the async body until the first
// await. Parameters/hoisting run at call time; an error at any stage rejects
// the result Promise instead of throwing outward.
function TJSVM.CreateAsyncCall(AFunction: TJSFunction; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  Proto: TJSFunctionProto;
  Env: TJSEnv;
  CalleeEnv: TJSEnv;
  B: TJSBinding;
  I: Integer;
  ArgsObj: TJSArray;
  ThisValue: TJSValue;
  HasArgumentsParam: Boolean;
  Frame: TJSFrame;
  Context: TJSAsyncContext;
  V: TJSValue;
begin
  if FAsyncHost = nil then
    ThrowError('internal: async host is not configured', 0, 0);
  Proto := TJSFunctionProto(AFunction.Proto);
  V := FAsyncHost.AsyncNewPromise;
  CalleeEnv := nil;
  if Proto.UseLocalSlots then
    Env := AFunction.Env
  else
  begin
    if Proto.HasParameterExpressions and (not AFunction.StrictMode) then
    begin
      CalleeEnv := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
      FHeap.RegisterEnv(CalleeEnv);
      Env := TJSEnv.CreateDeclarative(FHeap, CalleeEnv);
    end
    else
      Env := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
    FHeap.RegisterEnv(Env);
    HasArgumentsParam := False;
    for I := 0 to Proto.ParamNames.Count - 1 do
    begin
      if Proto.ParamNames.NameAt(I) = 'arguments' then
        HasArgumentsParam := True;
      B := Env.CreateMutableBindingId(Proto.ParamNameIdAt(I), False);
      if (not Proto.HasComplexParams) and (I < AArgs.Count) then
        B.Value := AArgs.ValueAt(I)
      else
        B.Value := FHeap.Undefined;
      B.Initialized := not Proto.HasComplexParams;
    end;
    if (not AFunction.IsArrow) and (not HasArgumentsParam) and
      (Proto.NeedsArguments or Self.DebugActive) then
    begin
      ArgsObj := MakeArguments(AArgs, AFunction, Env, Proto);
      B := Env.CreateMutableBinding('arguments', False);
      B.Value := ArgsObj;
      B.Initialized := True;
    end;
  end;
  if AFunction.IsArrow then
  begin
    if AFunction.ArrowThisBox <> nil then
      ThisValue := AFunction.ArrowThisBox.Value
    else
      ThisValue := AFunction.ArrowThis;
  end
  else
  begin
    ThisValue := AThis;
    if not AFunction.StrictMode then
    begin
      if ThisValue.IsUndefined or ThisValue.IsNull then
        ThisValue := FHeap.Global
      else if ThisValue.IsString then
        ThisValue := FHeap.NewStringObject(ThisValue.StringValue)
      else if ThisValue.IsNumber then
        ThisValue := FHeap.NewNumberObject(ThisValue.NumberValue)
      else if ThisValue.IsBoolean then
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue);
    end;
  end;
  if AFunction.IsArrow then
    Frame := TJSFrame.Create(Proto, AFunction, Env, ThisValue,
      AFunction.ArrowNewTarget, FStack.Length, AArgs)
  else
    Frame := TJSFrame.Create(Proto, AFunction, Env, ThisValue, nil,
      FStack.Length, AArgs);
  Frame.ThisBox := AFunction.ArrowThisBox;
  if CalleeEnv <> nil then
    Frame.VarEnv := CalleeEnv;
  Context := TJSAsyncContext.Create(FHeap, FHeap.ObjectPrototype, Frame, V,
    Self);
  FHeap.Register(Context);
  Frame.AsyncContext := Context;
  FFrames.AddFrame(Frame);
  try
    V := RunFrameCore(Frame, False);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        SettleAsyncContext(Context, E.Value, True)
      else
        SettleAsyncContext(Context, ErrorValueForMessage(E.Message), True);
      FExceptionActive := False;
      Context.Frame := nil;
      Frame.Free;
      Result := Context.Promise;
      Exit;
    end;
    on E: Exception do
    begin
      Context.Frame := nil;
      Frame.Free;
      raise;
    end;
  end;
  if Frame.Suspended then
    StartAsyncAwait(Context)
  else
  begin
    SettleAsyncContext(Context, V, False);
    Context.Frame := nil;
    Frame.Free;
  end;
  Result := Context.Promise;
end;

// Подписывает приостановленный кадр на Promise, полученный из await-значения.
// Функции-реакции держат контекст через скрытое traced-свойство.
// EN: Subscribes the suspended frame to the Promise produced from the awaited
// value. Reaction functions keep the context via a hidden traced property.
procedure TJSVM.StartAsyncAwait(AContext: TJSAsyncContext);
var
  AwaitPromise: TJSValue;
  OnFulfilled, OnRejected: TJSFunction;
begin
  try
    AwaitPromise := FAsyncHost.AsyncResolveValue(AContext.Frame.SuspendValue);
    AContext.AwaitPromise := AwaitPromise;
    OnFulfilled := FHeap.NewNativeFunction('', 1, @AsyncFulfilled,
      Pointer(AContext));
    OnFulfilled.DefineDataProperty('@@async', AContext, False, False, False);
    OnRejected := FHeap.NewNativeFunction('', 1, @AsyncRejected,
      Pointer(AContext));
    OnRejected.DefineDataProperty('@@async', AContext, False, False, False);
    FAsyncHost.AsyncThen(AwaitPromise, OnFulfilled, OnRejected);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        SettleAsyncContext(AContext, E.Value, True)
      else
        SettleAsyncContext(AContext, ErrorValueForMessage(E.Message), True);
      AContext.Frame.Free;
      AContext.Frame := nil;
    end;
  end;
end;

function TJSVM.AsyncFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  ResumeAsync(TJSAsyncContext(AUserData), Value, False);
  Result := FHeap.Undefined;
end;

function TJSVM.AsyncRejected(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  ResumeAsync(TJSAsyncContext(AUserData), Value, True);
  Result := FHeap.Undefined;
end;

// Возобновляет async-кадр после settle Promise. Ошибка тела отклоняет result
// Promise; следующее await подписывает кадр на новый Promise.
// EN: Resumes the async frame after Promise settlement. A body error rejects
// the result Promise; the next await subscribes the frame to a new Promise.
procedure TJSVM.ResumeAsync(AContext: TJSAsyncContext;
  const AValue: TJSValue; ARejected: Boolean);
var
  V: TJSValue;
begin
  if AContext.Running or (AContext.Frame = nil) then
    Exit;
  AContext.AwaitPromise := nil;
  AContext.Running := True;
  try
    AContext.Frame.ResumeKind := grkNext;
    if ARejected then
      AContext.Frame.ResumeKind := grkThrow;
    AContext.Frame.ResumeValue := AValue;
    FFrames.AddFrame(AContext.Frame);
    try
      V := RunFrameCore(AContext.Frame, False);
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          SettleAsyncContext(AContext, E.Value, True)
        else
          SettleAsyncContext(AContext, ErrorValueForMessage(E.Message), True);
        FExceptionActive := False;
        AContext.Frame.Free;
        AContext.Frame := nil;
        Exit;
      end;
      on E: Exception do
      begin
        AContext.Frame.Free;
        AContext.Frame := nil;
        raise;
      end;
    end;
    if AContext.Frame.Suspended then
      StartAsyncAwait(AContext)
    else
    begin
      SettleAsyncContext(AContext, V, False);
      AContext.Frame.Free;
      AContext.Frame := nil;
    end;
  finally
    AContext.Running := False;
  end;
end;

// Возобновление/завершение генератора. Все переходы состояния выполняются
// под State=gsExecuting, поэтому повторный next() из тела — TypeError.
// EN: Generator resume/completion. All state transitions run under
// State=gsExecuting, so a re-entrant next() from the body is a TypeError.
function TJSVM.ResumeGenerator(AGenerator: TJSGenerator;
  AKind: TJSGeneratorResumeKind; const AValue: TJSValue): TJSValue;
var
  V: TJSValue;
  Frame: TJSFrame;
begin
  if AGenerator.State = gsExecuting then
    ThrowError('TypeError: generator is already running', 0, 0);
  if AGenerator.State = gsCompleted then
  begin
    if AKind = grkThrow then
      raise EJSThrow.Create('uncaught exception', AValue, 0, 0);
    if AKind = grkReturn then
      Exit(MakeGeneratorResult(AValue, True));
    Exit(MakeGeneratorResult(FHeap.Undefined, True));
  end;
  Frame := AGenerator.Frame;
  if AGenerator.State = gsSuspendedStart then
  begin
    if AKind = grkReturn then
    begin
      AGenerator.State := gsCompleted;
      AGenerator.Frame := nil;
      Frame.Free;
      Exit(MakeGeneratorResult(AValue, True));
    end;
    if AKind = grkThrow then
    begin
      AGenerator.State := gsCompleted;
      AGenerator.Frame := nil;
      Frame.Free;
      raise EJSThrow.Create('uncaught exception', AValue, 0, 0);
    end;
  end;
  Frame.ResumeKind := AKind;
  Frame.ResumeValue := AValue;
  AGenerator.State := gsExecuting;
  FFrames.AddFrame(Frame);
  try
    V := RunFrameCore(Frame, False);
  except
    AGenerator.State := gsCompleted;
    AGenerator.Frame := nil;
    Frame.Free;
    raise;
  end;
  if Frame.Suspended then
  begin
    AGenerator.State := gsSuspendedYield;
    if Frame.SuspendIsResult then
      Result := Frame.SuspendValue
    else
      Result := MakeGeneratorResult(Frame.SuspendValue, False);
    Frame.SuspendIsResult := False;
  end
  else
  begin
    AGenerator.State := gsCompleted;
    AGenerator.Frame := nil;
    Frame.Free;
    Result := MakeGeneratorResult(V, True);
  end;
end;

function TJSVM.GeneratorNext(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
begin
  if not (AThis is TJSGenerator) then
    ThrowError('TypeError: next called on incompatible receiver', 0, 0);
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Result := ResumeGenerator(TJSGenerator(AThis), grkNext, Value);
end;

function TJSVM.GeneratorReturn(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
begin
  if not (AThis is TJSGenerator) then
    ThrowError('TypeError: return called on incompatible receiver', 0, 0);
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Result := ResumeGenerator(TJSGenerator(AThis), grkReturn, Value);
end;

function TJSVM.GeneratorThrow(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
begin
  if not (AThis is TJSGenerator) then
    ThrowError('TypeError: throw called on incompatible receiver', 0, 0);
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Result := ResumeGenerator(TJSGenerator(AThis), grkThrow, Value);
end;

function TJSVM.GeneratorSelf(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSGenerator) then
    ThrowError('TypeError: [Symbol.iterator] called on incompatible receiver',
      0, 0);
  Result := AThis;
end;

// Один шаг yield*: next/return/throw во внутренний iterator, проверка
// результата и решение — продолжить, вернуться наружу или приостановиться.
// EN: One yield* step: next/return/throw into the inner iterator, result
// validation and the decision to continue, return outward, or suspend.
function TJSVM.YieldStarStep(AFrame: TJSFrame;
  out AValue: TJSValue): TJSYieldStarResult;
var
  Iter, NextMethod, M, R: TJSValue;
  Args: TJSValueList;
  Kind: TJSGeneratorResumeKind;
  Value: TJSValue;
  Done: Boolean;
begin
  AValue := FHeap.Undefined;
  Kind := AFrame.ResumeKind;
  Value := AFrame.ResumeValue;
  if AFrame.YieldStarIterator = nil then
  begin
    Iter := Self.GetIterator(Pop);
    NextMethod := GetPropertyValue(Iter, 'next');
    if not (NextMethod is TJSFunction) then
      ThrowError('TypeError: iterator.next is not a function', 0, 0);
    Kind := grkNext;
    Value := FHeap.Undefined;
  end
  else
  begin
    Iter := AFrame.YieldStarIterator;
    NextMethod := AFrame.YieldStarNext;
  end;
  // Поля очищаются до вызова пользовательского метода: если он бросит,
  // в кадре не останется устаревшего итератора.
  // EN: Fields are cleared before calling a user method: if it throws, the
  // frame keeps no stale iterator.
  AFrame.YieldStarIterator := nil;
  AFrame.YieldStarNext := nil;
  if Kind = grkReturn then
  begin
    M := GetPropertyValue(Iter, 'return');
    if M.IsUndefined or M.IsNull then
    begin
      AValue := Value;
      Exit(ysrReturn);
    end;
    if not (M is TJSFunction) then
      ThrowError('TypeError: iterator.return is not a function', 0, 0);
  end
  else if Kind = grkThrow then
  begin
    M := GetPropertyValue(Iter, 'throw');
    if M.IsUndefined or M.IsNull then
    begin
      Self.IteratorCloseValue(Iter);
      ThrowError('TypeError: iterator does not have a throw method', 0, 0);
    end;
    if not (M is TJSFunction) then
      ThrowError('TypeError: iterator.throw is not a function', 0, 0);
  end
  else
    M := NextMethod;
  Args := TJSValueList.Create;
  try
    Args.AddValue(Value);
    R := CallFunction(TJSFunction(M), Iter, Args, False);
  finally
    Args.Free;
  end;
  if not R.IsObject then
    ThrowError('TypeError: iterator result is not object', 0, 0);
  Done := TJSObject(R).Get('done').ToBoolean;
  if Done then
  begin
    AValue := TJSObject(R).Get('value');
    if Kind = grkReturn then
      Exit(ysrReturn);
    Exit(ysrContinue);
  end;
  // Спецификация GeneratorYield для yield* использует сам iterator result
  // object: value не читается, пока делегирование не завершено.
  // EN: The yield* GeneratorYield path uses the iterator result object itself:
  // value is not read until delegation completes.
  AValue := R;
  AFrame.YieldStarIterator := Iter;
  AFrame.YieldStarNext := NextMethod;
  AFrame.SuspendValue := R;
  Result := ysrSuspend;
end;

// Обычный вызов: создаёт кадр, добавляет его в активный стек и освобождает
// после завершения/исключения. Генераторы используют RunFrameCore напрямую,
// потому что их кадр переживает возврат из ExecuteFrameLoop.
// EN: Ordinary call: creates a frame, adds it to the active stack, and frees
// it after completion/exception. Generators use RunFrameCore directly because
// their frame survives the return from ExecuteFrameLoop.
function TJSVM.RunFrame(AProto: TJSFunctionProto; AEnv: TJSEnv;
  const AThis: TJSValue; AFunction: TJSFunction;
  const ANewTarget: TJSValue; AArgs: TJSValueList; AVarEnv: TJSEnv;
  AThisBox: TJSThisBox): TJSValue;
var
  Frame: TJSFrame;
  Base: Integer;
begin
  Base := FStack.Length;
  Frame := AcquireFrame(AProto, AFunction, AEnv, AThis, ANewTarget,
    Base, AArgs);
  if AVarEnv <> nil then
    Frame.VarEnv := AVarEnv;
  Frame.ThisBox := AThisBox;
  while True do
  begin
    try
      FFrames.AddFrame(Frame);
      Result := RunFrameCore(Frame, False);
    except
      ReleaseFrame(Frame);
      raise;
    end;
    if FTailFrame <> nil then
    begin
      ReleaseFrame(Frame);
      Frame := FTailFrame;
      FTailFrame := nil;
      Continue;
    end;
    ReleaseFrame(Frame);
    Exit;
  end;
end;

end.
