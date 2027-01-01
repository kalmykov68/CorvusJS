unit jsvm;
{$mode objfpc}{$H+}

{ jsvm — стековая виртуальная машина. / Stack-based virtual machine.
  Multi-realm: CallFunction/RunFrameCore/генераторы/async/eval переключают
  TJSHeap.CurrentRealm на realm функции/кадра с восстановлением в finally;
  ошибки создаются в realm текущего кода (ErrorValueForRealm — для boundary
  derived-конструкторов); direct eval — только %eval% своего realm.
  Назначение: исполняет байт-код TJSFunctionProto в изолированном окружении;
  арифметика/сравнения/инкремент поддерживают BigInt через jsbigint.
  Direct eval наследует лексический HomeObject/SuperFunc/ThisBox/NewTarget
  вызывающего кадра (включая стрелки и derived constructor); super()
  инициализирует общий this-box и поля лексического конструктора; direct eval
  в class field/static initializer наследует InClassFieldInitializer и
  применяет ContainsArguments к eval-коду.
  EN: Direct eval inherits the caller frame's lexical HomeObject/SuperFunc/
  ThisBox/NewTarget (including arrows and derived constructors); super()
  initializes the shared this-box and lexical constructor fields.
  EN: Multi-realm: CallFunction/RunFrameCore/generators/async/eval switch
  TJSHeap.CurrentRealm to the function/frame realm with finally restoration;
  errors are created in the running code realm; direct eval only for the
  current realm's %eval%.
  EN: Executes TJSFunctionProto bytecode in an isolated environment; arithmetic,
  EN: comparison, and increment support BigInt through jsbigint.
  Name resolution uses a weak per-chunk cache (opLoadName/StoreName/update) with
  Start/Target EnvId+Version and global ShapeVersion validation; hybrid frames
  use SetupFunctionEnv plus slot TDZ/const checks (opInitializeSlot/opResetSlot).
  Property IC (GetCachedProperty) covers own/inherited data properties of
  ordinary objects and non-index TJSArray within two prototype levels, validates
  receiver/proto/holder ShapeVersion+Epoch and can reuse an inherited entry for
  fresh instances sharing the same prototype after an own-property check.
  opDupGetProp fuses dup+get_prop for method calls (leaves receiver as this);
  opIncSlotPop/opDecSlotPop fuse discarded ++/-- on slots (number/BigInt/ToNumeric)
  without pushing; opLoadSlot2 peephole fuses a following numeric comparison
  and opJumpIfFalse directly over Double slots (TryFusedSlotCompareJump), falling
  back to normal opLoadSlot2 for non-numbers/NaN/debugger.
  IteratorStep directly steps canonical Array/String/Map/Set iterators via
  TJSBuiltinIterator.TryStepDirect (no next() call, args list or {value, done});
  overridden/shadowed next falls back to the ordinary call path.
  opCall/opConstruct have native fast paths (argc 0..4, same realm, debugger
  off): FNativeArgs0..4 with per-arity busy bits avoid FArgsPool/realm switching
  and are cleared in finally; opConstruct uses it for DeferPrototypeLookup
  constructors (Date/Array/Map/Set/Error/etc.) with NativeConstructing/
  NativeNewTarget save/restore. Subclasses overriding Call are excluded via
  HasDirectNativeCallback and keep the slow virtual path.
  Strict-sensitive operations have *Strict opcode variants (class heritage and
  computed keys in a sloppy host prototype); opPutVarEnvName writes Annex B
  bindings directly into Frame.VarEnv; opInstanceOf follows GetMethod
  (@@hasInstance: null/undefined -> ordinary, non-callable -> TypeError,
  callable -> Call) with bound unwrapping for OrdinaryHasInstance.
  Устройство: операндный стек TJSValueStack (TList-буфер с явным FUsed и
  кэшем PPointerList) и явный стек TJSFrame; переменные
  разрешаются динамически через TJSEnv по NameId, а Reference кэширует binding
  до изменения версии окружения; неизвестное имя при чтении (opGetRefValue/
  opTypeOfName/GetBindingValueId) разрешается через
  TJSHeap.TryResolveUnknownIdentifier (host-хук), после чего dynamic-scope
  TJSNameReference обновляется на глобальное окружение (RefGlobalEnv) и
  последующая запись идёт в материализованное свойство; поддерживает замыкания, lazy arguments
  (создаются только при использовании функцией) с mapped-параметрами
  (non-strict) и poison callee (strict), legacy caller/arguments собственными
  accessor-свойствами non-strict script-функций (getter вычисляет caller по
  стеку кадров, пропуская eval-кадры; native boundary даёт null), вызовы/
  конструкторы, with,
  for-in, lexical scopes/TDZ, классы и arrows, default/rest/pattern-параметры,
  destructuring через pattern-opcodes, private brand-checks (private-методы и
  аксессоры копируются собственными элементами экземпляра при добавлении
  brand; добавление новых private-элементов в non-extensible объект даёт
  TypeError), генераторы
  (resumable RunFrameCore, TJSGenerator/TJSAsyncContext/TJSAsyncGenerator,
  SuspendedStack, TJSAsyncHost, очередь async-generator запросов, async
  module evaluation с completion Promise, opImport/opImportMeta через
  TJSImportEvent/TJSImportMetaEvent (ToString specifier в module manager
  отклоняет Promise), for-in через [[OwnPropertyKeys]]/[[GetOwnProperty]];
  обработчики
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
  Promise; spread/call-spread идут через iterator protocol (прямой fast-path
  только для Array с неизменённым встроенным @@iterator). Async-from-Sync
  iterator хранит iterator record с закэшированным next, передаёт аргумент
  только при его наличии и закрывает sync iterator при abrupt completion;
  TJSAsyncFromSyncState трассирует awaited Promise и sync iterator. Async
  generator AwaitReturn ждёт return value и при ошибке возобновляет тело
  throw-completion в точке yield; opReturn различает return Expression
  (операнд A<>0) и implicit/return;; yield* в async generator await-ит
  return value, но не await-ит обычное yielded value. Generator/async
  generator methods получают собственный prototype с %GeneratorPrototype%/
  %AsyncGeneratorPrototype%, eval проверяет CanDeclareGlobalFunction, а
  class method/getter/setter используют DefinePropertyOrThrow.
  Hot-path оптимизации: Line/Col вычисляются лениво, списки аргументов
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
  Explicit resource management: opUsingCheck разрешает dispose-метод
  (@@asyncDispose/@@dispose) по hint и кладёт Method+Flag; opUsingDispose/
  opUsingDisposeAsync вызывают его с this=resource и объединяют ошибки через
  SuppressedError по отдельному флагу HasPending (`throw undefined` — валидное
  исключение).
  EN: Design: TJSValueStack operand stack + TJSFrame stack; dynamic name resolution via TJSEnv/NameId,
  EN: cached references; unresolved identifier reads (opGetRefValue/opTypeOfName/
  EN: GetBindingValueId) are resolved via TJSHeap.TryResolveUnknownIdentifier
  EN: (host hook), then a dynamic-scope TJSNameReference is updated to the
  EN: global environment (RefGlobalEnv) so subsequent writes target the
  EN: materialized property; closures/lazy arguments/calls/constructors/with/for-in/lexical scopes/TDZ/
  EN: classes/arrows/generators/async/destructuring/private brands/try-catch-finally/script functions/eval/Function ctor.
  EN: GC roots from stack/frames/envs/protos; safe points at backjumps and call/construct entry.
  EN: opPow implements **, opInstanceOf honors Symbol.hasInstance, and public
  EN: GetIteratorValue/IteratorStepValue/IteratorCloseValue are reused by
  EN: Array.from/Map/Set/Promise. AbstractEquals implements Annex B
  EN: [[IsHTMLDDA]] == null/undefined; opIsNullish keeps `??`/`?.` strict.
  EN: Debug hooks handle breakpoints/stepping/pause/throw policy; debug eval runs in frame context.
  FunctionDeclarationInstantiation разделяет callee/parameter/body
  environments; eval var bindings адресуются VariableEnvironment;
  TJSThisBox реализует неинициализированный `this` производного конструктора;
  opSetFunctionName* реализуют SetFunctionName.
  Связи: использует jscore, jsopcode, jsregex, jsdebug; компиляцию для eval
  выполняет через jsparser/jscompiler; создаётся jsengine.
  EN: Links: uses jscore/jsopcode/jsregex/jsdebug; eval compilation via jsparser/jscompiler; created by jsengine.
  opGetIndexedBaseProp*/TJSIndexedPropertyRef handle indexed host properties;
  opGetPropDyn/opPutPropDyn pass raw index values to their getter/setter. }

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

  // Информация о simple catch parameter для Annex B.3.5: direct eval var с
  // тем же именем разрешён внутри простого catch.
  // EN: Simple catch parameter info for Annex B.3.5: a direct eval var with
  // the same name is allowed inside a simple catch.
  TJSSimpleCatchEntry = class
  public
    Env: TJSEnv;
    Name: UnicodeString;
  end;

  TJSSimpleCatchList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSSimpleCatchEntry;
    procedure AddEntry(AEnv: TJSEnv; const AName: UnicodeString);
    function FindEnv(AEnv: TJSEnv): TJSSimpleCatchEntry;
    function IsSimpleParam(AEnv: TJSEnv; const AName: UnicodeString): Boolean;
    procedure RemoveEnv(AEnv: TJSEnv);
    procedure ClearEntries;
  end;

  // Сохранённая super-reference для compound/update: фиксирует GetSuperBase
  // до ToPropertyKey и переиспользует тот же base/key при записи.
  // EN: Saved super reference for compound/update: freezes GetSuperBase before
  // ToPropertyKey and reuses the same base/key on write.
  TJSSuperRefEntry = class
  public
    KeyValue: TJSValue;
    BaseValue: TJSValue;
  end;

  TJSSuperRefList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSSuperRefEntry;
    procedure AddEntry(AKey, ABase: TJSValue);
    function FindEntry(AKey: TJSValue): TJSSuperRefEntry;
    function TakeBase(AKey: TJSValue; out ABase: TJSValue): Boolean;
    procedure ClearEntries;
  end;

  // Подавление обработчиков на время инлайн-cleanup (return/break/continue):
  // cskTry подавляет обработчики конкретного TryId, cskLoop — обработчики
  // try-блоков, вложенных глубже указанного индекса цикла.
  // EN: Handler suppression during inline cleanup (return/break/continue):
  // cskTry suppresses handlers of one TryId, cskLoop suppresses try blocks
  // nested deeper than the given loop index.
  TJSCleanupSuppressionKind = (cskTry, cskLoop);

  TJSCleanupSuppression = class
  public
    Kind: TJSCleanupSuppressionKind;
    Value: Integer;
    Low, High: Integer;
    constructor Create(AKind: TJSCleanupSuppressionKind; AValue: Integer);
  end;

  TJSCleanupSuppressionList = class(TList)
  public
    procedure Push(AKind: TJSCleanupSuppressionKind; AValue: Integer);
    function LastEntry: TJSCleanupSuppression;
    procedure PopEntry;
    procedure ClearEntries;
    destructor Destroy; override;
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
    // Legacy caller этого вызова: функция кадра, из байт-кода которого
    // выполнен вызов; nil для native boundary/внутренних вызовов VM.
    // EN: Legacy caller of this invocation: the function frame whose bytecode
    // performed the call; nil for native boundaries/internal VM calls.
    CallerFunction: TJSFunction;
    Realm: TJSRealm;
    Env: TJSEnv;
    VarEnv: TJSEnv;
    ThisValue: TJSValue;
    ThisBox: TJSThisBox;
    NewTarget: TJSValue;
    Arguments: TJSValueList;
    Slots: TJSValueList;
    FieldsInitialized: Boolean;
    // Derived constructor вернул primitive: TypeError бросается на границе
    // конструктора после завершения тела (не перехватывается try/catch тела).
    // EN: Derived constructor returned a primitive: TypeError is thrown at the
    // constructor boundary after body completion (not caught by body try/catch).
    DerivedReturnInvalid: Boolean;
    // GetSuperConstructor фиксируется при входе в derived constructor до
    // вычисления аргументов super(...).
    // EN: GetSuperConstructor is captured on derived-constructor entry before
    // super(...) argument evaluation.
    SuperCtor: TJSValue;
    // Между opLoadThis+opPop (проверка this для super[expr]) и
    // opDestructToPropertyKey: ключ относится к super-reference.
    // EN: Between opLoadThis+opPop (super[expr] this check) and
    // opDestructToPropertyKey the key belongs to a super reference.
    SuperKeyPending: Boolean;
    Base: Integer;
    PC: Integer;
    LastDebugPC: Integer;
    LastDebugLine: Integer;
    EnvStack: TJSEnvList;
    TryDepths: TJSTryDepthList;
    SimpleCatches: TJSSimpleCatchList;
    SuperRefs: TJSSuperRefList;
    Suppressions: TJSCleanupSuppressionList;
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
    // ReturnHasExpression: opReturn с операндом A<>0 (return Expression).
    // ReturnAwaited: значение return-completion уже await-нуто при
    // возобновлении yield/yield*, повторный Await не нужен.
    // EN: ReturnHasExpression: opReturn with operand A<>0 (return Expression).
    // ReturnAwaited: the return completion value was already awaited on
    // yield/yield* resumption, so no second Await is performed.
    ReturnHasExpression: Boolean;
    ReturnAwaited: Boolean;
    Suspended: Boolean;
    EntryChecked: Boolean;
    SuspendedStack: TJSValueList;
    YieldStarIterator: TJSValue;
    YieldStarNext: TJSValue;
    AsyncYieldStarAwaiting: Boolean;
    AsyncYieldStarAwaitReturnValue: Boolean;
    AsyncYieldStarAwaitInnerValue: Boolean;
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
  TJSImportEvent = function(const ASpecifier: TJSValue;
    const AReferrer: UnicodeString; const AOptions: TJSValue): TJSValue
    of object;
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

  // Sync iterator, обёрнутый в async iterator для for-await-of. Хранит
  // iterator record из GetIteratorFromMethod: итератор и закэшированный
  // next-метод (Get(iterator, "next") читается один раз при создании).
  // EN: A sync iterator wrapped into an async iterator for for-await-of.
  // Stores the iterator record from GetIteratorFromMethod: the iterator and
  // the cached next method (Get(iterator, "next") runs once at creation).
  TJSAsyncFromSyncIterator = class(TJSObject)
  public
    Source: TJSValue;
    NextMethod: TJSValue;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const ASource, ANextMethod: TJSValue);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние AsyncFromSyncIteratorContinuation: result promise, done flag
  // и sync iterator record для закрытия при abrupt completion.
  // EN: AsyncFromSyncIteratorContinuation state: result promise, done flag
  // and the sync iterator record used for abrupt-completion closing.
  TJSAsyncFromSyncState = class(TJSObject)
  public
    ResultPromise: TJSValue;
    AwaitPromise: TJSValue;
    SyncIterator: TJSValue;
    Done: Boolean;
    CloseOnRejection: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AResultPromise, ASyncIterator: TJSValue; ADone,
      ACloseOnRejection: Boolean);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние async dispose: признак pending body-error, само значение ошибки
  // (включая валидный undefined), result/external Promise. HasPending отделён
  // от PendingError, потому что `throw undefined` — реальное исключение.
  // EN: Async-dispose state: pending body-error flag, its value (including a
  // valid undefined), and result/external Promises. HasPending is separate
  // from PendingError because `throw undefined` is a real exception.
  TJSAsyncDisposeState = class(TJSObject)
  public
    ResultPromise: TJSValue;
    PendingError: TJSValue;
    AwaitPromise: TJSValue;
    HasPending: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AResultPromise, APendingError: TJSValue; AHasPending: Boolean);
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
    AwaitingYield: Boolean;
    // AsyncGeneratorAwaitReturn: queued return request ожидает
    // PromiseResolve(returnValue) перед возобновлением приостановленного
    // генератора (или завершением completed/suspendedStart).
    // EN: AsyncGeneratorAwaitReturn: a queued return request awaits
    // PromiseResolve(returnValue) before resuming a suspended generator.
    AwaitReturning: Boolean;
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
    // Канонический %ThrowTypeError% (один на realm/engine).
    // EN: Canonical %ThrowTypeError% (one per realm/engine).
    // Имена Annex B block-functions, отклонённых early-error проверкой
    // eval-кода, и имена function declarations активного eval (для
    // CreateGlobalFunctionBinding). Стек сохраняется/восстанавливается
    // при вложенном eval.
    // EN: Annex B block-function names rejected by the eval early-error
    // check, and function declaration names of the active eval (for
    // CreateGlobalFunctionBinding). Stack saved/restored on nested eval.
    FAnnexBSkipNames: TJSStringList;
    FCurrentEvalFnNames: TJSStringList;
    FScriptEvalGoal: Boolean;
    FAsyncHost: TJSAsyncHost;
    FCurrentCallerRealm: TJSRealm;
    FDerivedReturnInvalidFlag: Boolean;
    FOnDynamicImport: TJSImportEvent;
    FOnImportMeta: TJSImportMetaEvent;
    FHelperCounter: Integer;
    FTailFrame: TJSFrame;
    FEmptyArgs: TJSValueList;
    FArgsPool: TList;
    // Переиспользуемые списки фиксированных арностей 0..4 для прямых
    // native-вызовов/конструкторов в opCall/opConstruct: не трогают
    // FArgsPool, слоты перезаписываются и обнуляются в finally.
    // EN: Reusable fixed-arity 0..4 lists for direct native calls/constructors
    // in opCall/opConstruct: bypass FArgsPool; slots are overwritten and
    // cleared in finally.
    FNativeArgs0: TJSValueList;
    FNativeArgs1: TJSValueList;
    FNativeArgs2: TJSValueList;
    FNativeArgs3: TJSValueList;
    FNativeArgs4: TJSValueList;
    // Биты занятости FNativeArgs0..4: вложенный native callback может
    // выполнить VM-код с другой арностью (свой список), а повторное
    // использование занятого списка уходит в slow-path через FArgsPool.
    // EN: Busy bits for FNativeArgs0..4: a nested native callback may run VM
    // code with another arity (its own list), while reuse of an occupied list
    // falls back to the slow path via FArgsPool.
    FNativeArgsBusy: Byte;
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
    FOpProfileDumpEnabled: Boolean;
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
    function GetNativeArgsList(AArgc: Integer): TJSValueList; inline;
    function AcquireFrame(AProto: TJSFunctionProto; AFunction: TJSFunction;
      AEnv: TJSEnv; const AThis, ANewTarget: TJSValue; ABase: Integer;
      AArgs: TJSValueList): TJSFrame;
    procedure ReleaseFrame(AFrame: TJSFrame); inline;
    procedure ThrowError(const AMessage: AnsiString; ALine, AColumn: Integer);
    function SetupFunctionEnv(AFunction: TJSFunction;
      AArgs: TJSValueList; out ACalleeEnv: TJSEnv): TJSEnv;
    function SlotReadValue(AProto: TJSFunctionProto; AFrame: TJSFrame;
      AIndex, ALine, AColumn: Integer): TJSValue;
    procedure SlotWriteValue(AProto: TJSFunctionProto; AFrame: TJSFrame;
      AIndex, ALine, AColumn: Integer; AValue: TJSValue);
    procedure SlotInitializeValue(AProto: TJSFunctionProto; AFrame: TJSFrame;
      AIndex: Integer; AValue: TJSValue);
    function ErrorValueForMessage(const AMessage: AnsiString): TJSValue;
    function ErrorValueForRealm(ADestRealm: TJSRealm;
      const AMessage: AnsiString): TJSValue;
    function GetIterator(const AValue: TJSValue): TJSValue;
    function IteratorStep(const AIterator: TJSValue; out ADone: Boolean): TJSValue;
    function DestructGetIterator(const AValue: TJSValue): TJSValue;
    procedure DestructStep(ARecValue: TJSValue; ANeedValue: Boolean;
      out ADone: Boolean; out AValue: TJSValue);
    function DestructRestValue(ARecValue: TJSValue): TJSValue;
    procedure DestructClose(ARecValue: TJSValue; ASuppress: Boolean);
    function GetPropertyValue(const AObject: TJSValue;
      const AName: UnicodeString): TJSValue;
    // Private-операции классов: ключи хранятся в скрытых lexical-переменных,
    // brand-check и доступ к private-элементам обходят proxy и prototype-цепочку
    // только для методов/аксессоров.
    // EN: Class private operations: keys live in hidden lexical variables;
    // brand checks and private access bypass proxies and use the prototype
    // chain only for methods/accessors.
    function ResolvePrivateKey(AProto: TJSFunctionProto; AConstIndex: Integer;
      AEnv: TJSEnv): UnicodeString;
    procedure RequirePrivateObject(const AObj: TJSValue;
      ALine, AColumn: Integer);
    procedure PrivateBrandCheck(AObj: TJSObject; const AKey: UnicodeString;
      ALine, AColumn: Integer);
    function PrivateFindMember(AObj: TJSObject; const AKey: UnicodeString;
      out AOwner: TJSObject): TJSProperty;
    procedure CopyPrivateMembersForBrand(AObj: TJSObject;
      const ABrandName: UnicodeString; AFrame: TJSFrame);
    function GetCachedProperty(AProto: TJSFunctionProto;
      AConstIndex: Integer; const AObj: TJSValue): TJSValue;
    procedure SetPropertyValue(const AObject: TJSValue;
      const AName: UnicodeString; const AValue: TJSValue; AThrow: Boolean);
    procedure ArrayCreateData(AArray: TJSArray; AIndex: Int64;
      const AValue: TJSValue);
    procedure CopyDataProperties(const ATarget, AFromValue: TJSValue;
      AExcluded: TJSArray; AHasExcluded: Boolean; ALine, AColumn: Integer);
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
      const ANewTarget: TJSValue = nil;
      ACaller: TJSFunction = nil): TJSValue;
    function CallFunctionBody(AFunction: TJSFunction; const AThis: TJSValue;
      AArgs: TJSValueList; AConstructing: Boolean = False;
      const ANewTarget: TJSValue = nil;
      ACaller: TJSFunction = nil): TJSValue;
    function ConstructFunction(AFunction: TJSFunction;
      AArgs: TJSValueList; const ANewTarget: TJSValue = nil;
      ACaller: TJSFunction = nil): TJSValue;
    function MakeArguments(AArgs: TJSValueList; AFunction: TJSFunction;
      AEnv: TJSEnv; AProto: TJSFunctionProto): TJSArray;
    function CreateClosureValue(AProto: TJSFunctionProto; AConstIndex: Integer;
      AEnv: TJSEnv; AFrame: TJSFrame; const AThis: TJSValue): TJSFunction;
    function ArgumentsCalleeGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArgumentsCalleeSetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function GetThrowTypeError: TJSFunction;
    function IsLegacyOrdinaryFunction(AFunction: TJSFunction): Boolean;
    procedure EnsureLegacyGetters(ARealm: TJSRealm);
    function FindActiveFunctionFrameIndex(AFunction: TJSFunction): Integer;
    function LegacyCallerValue(AFunction: TJSFunction): TJSValue;
    function LegacyArgumentsValue(AFunction: TJSFunction): TJSValue;
    procedure AttachLegacyFunctionProperties(AFunction: TJSFunction);
    function LegacyCallerGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function LegacyArgumentsGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function GetAsyncHost: TJSAsyncHost;
    function RunFrame(AProto: TJSFunctionProto; AEnv: TJSEnv;
      const AThis: TJSValue; AFunction: TJSFunction = nil;
      const ANewTarget: TJSValue = nil;
      AArgs: TJSValueList = nil; AVarEnv: TJSEnv = nil;
      AThisBox: TJSThisBox = nil; ACaller: TJSFunction = nil): TJSValue;
    function RunFrameCore(AFrame: TJSFrame;
      AStopAtGeneratorStart: Boolean): TJSValue;
    function RunFrameCoreBody(AFrame: TJSFrame;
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
      const AArg: TJSValue; AHasArg: Boolean;
      out AResultPromise: TJSValue): TJSValue;
    function AsyncFromSyncCloseNoThrow(const AIterator: TJSValue): TJSValue;
    function AsyncFromSyncCloseThrow(const AIterator: TJSValue;
      const AError: TJSValue): TJSValue;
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
    procedure StartAsyncGeneratorYieldAwait(AGenerator: TJSAsyncGenerator);
    procedure StartAsyncGeneratorReturnAwait(AGenerator: TJSAsyncGenerator;
      const AValue: TJSValue);
    function AsyncGeneratorReturnFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function AsyncGeneratorReturnRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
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
    function IsSimpleCatchParam(AEnv: TJSEnv;
      const AName: UnicodeString): Boolean;
    function EvalInEnvEx(const ASource: UnicodeString; AEnv: TJSEnv;
      const ASourceName: UnicodeString; const AThis: TJSValue;
      AStrict: Boolean = False;
      APrivateProto: TJSFunctionProto = nil;
      AVarEnv: TJSEnv = nil;
      ALexicalFunction: TJSFunction = nil;
      ALexicalThisBox: TJSThisBox = nil;
      const ALexicalNewTarget: TJSValue = nil;
      AAllowSuperProperty: Boolean = False;
      AAllowSuperCall: Boolean = False;
      const AModuleReferrer: UnicodeString = '';
      AInClassFieldInitializer: Boolean = False;
      AScriptGoal: Boolean = False): TJSValue;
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
    function GetValueProperty(const AValue: TJSValue;
      const AName: UnicodeString): TJSValue;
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
    function DirectEval(AArgs: TJSValueList;
      AForceStrict: Boolean = False): TJSValue;
    procedure ValidateFunctionParams(const AParams: UnicodeString);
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
    {$IFDEF JS_OP_PROFILE}
    function GetProfilePairCount(AFirst, ASecond: Integer): Int64;
    procedure SetOpProfileDumpEnabled(AValue: Boolean);
    {$ENDIF}
    property ProfilingEnabled: Boolean read FProfileEnabled
      write SetProfilingEnabled;
    property ProfileSampleInterval: Integer read FProfileSampleInterval
      write FProfileSampleInterval;
    property ProfileSampleCount: Int64 read FProfileSamples;
    property OnProfileSample: TJSProfileSampleEvent read FOnProfileSample
      write FOnProfileSample;
    property AsyncHost: TJSAsyncHost read GetAsyncHost write FAsyncHost;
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
const
  // Предел глубины активных кадров VM: защищает нативный стек от
  // бесконечной рекурсии (бросается перехватываемый RangeError).
  // EN: Active VM frame depth limit: guards the native stack against infinite
  // recursion and raises a catchable RangeError.
  JSMaxCallDepth = 2000;


type
  // Внутренний Reference для identifier: фиксирует environment record,
  // найденный при вычислении LHS, и имя. На стек VM не попадает в JS-код.
  // EN: Internal Reference for identifier: captures environment record found while evaluating LHS and
  // EN: name. It never appears on VM stack as JS code.
  TJSNameReference = class(TJSObject)
  public
    RefEnv: TJSEnv;
    // Глобальное окружение текущей цепочки: нужно для неразрешённого имени
    // (RefEnv = nil), чтобы после lazy-разрешения обновить Reference.
    // EN: Global environment of the chain: needed for an unresolved name
    // (RefEnv = nil) so the Reference can be updated after lazy resolution.
    RefGlobalEnv: TJSEnv;
    RefBinding: TJSBinding;
    RefName: UnicodeString;
    RefNameId: Integer;
    RefVersion: Integer;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject; AEnv: TJSEnv;
      ABinding: TJSBinding; AVersion, ANameId: Integer;
      const AName: UnicodeString; AGlobalEnv: TJSEnv = nil);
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

  // Iterator record из GetIterator: кэширует next-метод на весь цикл/шаг.
  // EN: Iterator record from GetIterator: caches the next method for the
  // entire loop/step.
  TJSIteratorRecord = class(TJSObject)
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
    function GetOwnProperty(const AName: UnicodeString): TJSProperty; override;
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
  if AHeap.ArrayIteratorFunction is TJSFunction then
    DefineDataProperty(AHeap.SymbolIterator.StringValue,
      AHeap.ArrayIteratorFunction, True, False, True)
  else
    DefineDataProperty(AHeap.SymbolIterator.StringValue,
      AHeap.NewNativeFunction('values', 0, @AHeap.ArrayIteratorMethod, nil),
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

// Descriptor mapped-индекса должен отдавать текущее значение параметра, а не
// сохранённую копию в property map (ES5 10.6 [[GetOwnProperty]]).
// EN: A mapped index descriptor must expose the current parameter value rather
// than the stale copy stored in the property map (ES5 10.6 [[GetOwnProperty]]).
function TJSArguments.GetOwnProperty(const AName: UnicodeString): TJSProperty;
var
  Index: Int64;
  Slot: TJSArgumentSlot;
  P: TJSProperty;
begin
  P := inherited GetOwnProperty(AName);
  if (P = nil) or (P.Kind <> jpkData) or (not JSArrayIndex(AName, Index)) then
    Exit(P);
  Slot := MappedSlotFor(Index);
  if Slot = nil then
    Exit(P);
  try
    P.Value := FEnv.GetBindingValueId(Slot.NameId, False);
  except
    on EJSThrow do
      ;
  end;
  Result := P;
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
  const AName: UnicodeString; AGlobalEnv: TJSEnv);
begin
  inherited Create(AHeap, APrototype, 'Reference');
  RefEnv := AEnv;
  RefGlobalEnv := AGlobalEnv;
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
  if RefGlobalEnv <> nil then
    AHeap.MarkEnv(RefGlobalEnv);
end;

constructor TJSForInIterator.Create(AHeap: TJSHeap);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'ForInIterator');
  Names := TJSStringList.Create;
  Source := nil;
  Index := 0;
end;

destructor TJSForInIterator.Destroy;
begin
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

constructor TJSIteratorRecord.Create(AHeap: TJSHeap;
  const AIter, ANext: TJSValue);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'IteratorRecord');
  Iter := AIter;
  NextMethod := ANext;
  Done := False;
end;

procedure TJSIteratorRecord.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Iter <> nil then
    AHeap.MarkValue(Iter);
  if NextMethod <> nil then
    AHeap.MarkValue(NextMethod);
end;

procedure CollectForInNames(AObject: TJSObject; ANames: TJSStringList);
var
  I, J: Integer;
  P: TJSProperty;
  O: TJSObject;
  Seen, Keys: TJSStringList;
  Key: UnicodeString;
begin
  Seen := TJSStringList.Create;
  Keys := TJSStringList.Create;
  try
    O := AObject;
    while O <> nil do
    begin
      // [[OwnPropertyKeys]] + [[GetOwnProperty]]: для module namespace
      // GetOwnProperty читает live binding и может бросить ReferenceError TDZ.
      // EN: [[OwnPropertyKeys]] + [[GetOwnProperty]]: for module namespace
      // GetOwnProperty reads live binding and may throw TDZ ReferenceError.
      Keys.Clear;
      O.CollectOwnKeys(Keys);
      for I := 0 to Keys.Count - 1 do
      begin
        Key := Keys.NameAt(I);
        // Неперечислимое собственное свойство всё равно затеняет
        // одноимённое свойство прототипа.
        // EN: Non-enumerable own property still shadows same-named prototype property.
        if (not JSIsSymbolKey(Key)) and (not Seen.HasName(Key)) then
        begin
          Seen.AddName(Key);
          P := O.GetOwnProperty(Key);
          if (P <> nil) and P.Enumerable then
            ANames.AddName(Key);
        end;
      end;
      O := O.GetPrototypeForTraversal;
    end;
  finally
    Keys.Free;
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

// Ключ private-элемента читается из скрытой lexical-переменной; operand
// опкода — константа с NameId этой переменной, разрешаемая по Env-цепочке.
// EN: Private element key is read from a hidden lexical variable; the opcode
// operand is the constant holding that variable's NameId, resolved via Env chain.
function TJSVM.ResolvePrivateKey(AProto: TJSFunctionProto;
  AConstIndex: Integer; AEnv: TJSEnv): UnicodeString;
var
  C: TJSConstant;
  V: TJSValue;
begin
  C := AProto.Chunk.Constants.ConstantAt(AConstIndex);
  V := AEnv.GetBindingValueId(C.NameId, False);
  Result := V.StringValue;
end;

// Private-операции допустимы только над обычным объектом: proxy не имеет
// внутренних private-слотов и не должен раскрывать target.
// EN: Private operations accept only ordinary objects: a proxy has no private
// slots and must not expose its target.
procedure TJSVM.RequirePrivateObject(const AObj: TJSValue;
  ALine, AColumn: Integer);
begin
  if not AObj.IsObject then
    ThrowError('TypeError: private member access on non-object', ALine, AColumn);
end;

// Проверяет наличие brand-свойства класса на самом объекте (не в прототипе).
// EN: Checks that the class brand property exists on the object itself.
procedure TJSVM.PrivateBrandCheck(AObj: TJSObject; const AKey: UnicodeString;
  ALine, AColumn: Integer);
var
  Brand: UnicodeString;
begin
  Brand := PrivateBrandName(AKey);
  if AObj.GetOwnPropertyDirect(Brand) = nil then
    ThrowError('TypeError: cannot access private member on an object whose class did not declare it',
      ALine, AColumn);
end;

// Ищет private-метод/аксессор по prototype-цепочке, но не заходит в proxy и не
// использует пользовательские [[GetOwnProperty]] ловушки.
// EN: Finds a private method/accessor along the prototype chain without entering
// proxies or invoking user [[GetOwnProperty]] traps.
function TJSVM.PrivateFindMember(AObj: TJSObject; const AKey: UnicodeString;
  out AOwner: TJSObject): TJSProperty;
var
  C: TJSObject;
begin
  AOwner := nil;
  C := AObj;
  while C <> nil do
  begin
    Result := C.GetOwnPropertyDirect(AKey);
    if Result <> nil then
    begin
      AOwner := C;
      Exit;
    end;
    C := C.GetPrototypeForTraversal;
  end;
  Result := nil;
end;

// Private-методы/аксессоры определяются на прототипе класса при его оценке,
// но по спецификации InitializeInstanceElements добавляет их собственными
// элементами каждого экземпляра (важно для return-override от base-конструктора,
// чей prototype не совпадает с prototype класса). При добавлении brand
// копируем недостающие private-элементы с HomeObject скрытого initializer-а.
// EN: Private methods/accessors are created on the class prototype during class
// evaluation, but spec InitializeInstanceElements adds them as own elements of
// every instance (important for a return-override object whose prototype is not
// the class prototype). When adding the brand, copy missing private elements
// from the hidden initializer's HomeObject.
procedure TJSVM.CopyPrivateMembersForBrand(AObj: TJSObject;
  const ABrandName: UnicodeString; AFrame: TJSFrame);
var
  P: Integer;
  Prefix: UnicodeString;
  Source: TJSObject;
  Prop: TJSProperty;
  I: Integer;
begin
  P := Pos('#', ABrandName);
  if P <= 0 then
    Exit;
  Prefix := Copy(ABrandName, 1, P - 1);
  if (AFrame = nil) or (AFrame.FunctionValue = nil) then
    Exit;
  Source := AFrame.FunctionValue.HomeObject;
  if (Source = nil) or (Source = AObj) then
    Exit;
  for I := 0 to Source.Properties.Count - 1 do
  begin
    Prop := Source.Properties.PropAt(I);
    if (Length(Prop.Name) <= Length(Prefix)) or
      (Copy(Prop.Name, 1, Length(Prefix)) <> Prefix) or
      (Prop.Name = ABrandName) then
      Continue;
    if AObj.GetOwnPropertyDirect(Prop.Name) <> nil then
      Continue;
    if Prop.Kind = jpkData then
      AObj.DefineDataPropertyDirect(Prop.Name, Prop.Value, Prop.Writable,
        Prop.Enumerable, Prop.Configurable)
    else
      AObj.DefineAccessorPropertyDirect(Prop.Name, Prop.Getter, Prop.Setter,
        Prop.Enumerable, Prop.Configurable);
  end;
end;

// Выбирает самый внутренний обработчик, содержащий APC. Порядок добавления
// не подходит: внешний catch добавляется после вложенного finally, но не
// должен перехватывать исключение раньше него.
// EN: Selects innermost handler containing APC. Add order is not suitable: outer catch is added after
// EN: nested finally but must not catch exception before it.
function HandlerSuppressed(ASuppressions: TJSCleanupSuppressionList;
  AH: TJSHandler; APC: Integer): Boolean;
var
  I: Integer;
  E: TJSCleanupSuppression;
begin
  Result := False;
  if (ASuppressions = nil) or (ASuppressions.Count = 0) then
    Exit;
  for I := 0 to ASuppressions.Count - 1 do
  begin
    E := TJSCleanupSuppression(ASuppressions.List^[I]);
    if E.Kind = cskTry then
    begin
      if AH.TryId = E.Value then
        // Подавление действует только внутри PC-области инлайн-cleanup:
        // переход continue/break/return из finally выходит за High и
        // больше не должен скрывать обработчики этого try.
        // EN: Suppression applies only inside the inline-cleanup PC region:
        // a continue/break/return out of finally leaves High and must not
        // keep hiding this try's handlers.
        if (E.High = 0) or ((APC >= E.Low) and (APC < E.High)) then
          Exit(True);
    end
    else if AH.LoopDepth > E.Value then
      Exit(True);
  end;
end;

function FindHandler(AProto: TJSFunctionProto; APC: Integer;
  ASuppressions: TJSCleanupSuppressionList): TJSHandler;
var
  I: Integer;
  H: TJSHandler;
begin
  Result := nil;
  for I := 0 to AProto.Handlers.Count - 1 do
  begin
    H := AProto.Handlers.HandlerAt(I);
    if (APC >= H.TryStart) and (APC < H.TryEnd) and
      (not HandlerSuppressed(ASuppressions, H, APC)) and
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
  I, SlotIdx: Integer;
begin
  inherited Create;
  Proto := AProto;
  FunctionValue := AFunction;
  CallerFunction := nil;
  Realm := nil;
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
    begin
      SlotIdx := Proto.ParamSlotIndex(I);
      if (SlotIdx >= 0) and (AArgs <> nil) and (I < AArgs.Count) then
        Slots.SetValueAt(SlotIdx, AArgs.ValueAt(I));
    end;
  end
  else
    Slots := nil;
  FieldsInitialized := False;
  DerivedReturnInvalid := False;
  SuperCtor := nil;
  if (AFunction <> nil) and AFunction.IsDerivedConstructor and
    (not AFunction.IsDefaultDerived) and (AFunction.Prototype <> nil) then
    SuperCtor := AFunction.Prototype;
  SuperKeyPending := False;
  Base := ABase;
  PC := 0;
  LastDebugPC := -1;
  LastDebugLine := -1;
  EnvStack := nil;
  TryDepths := nil;
  SimpleCatches := nil;
  SuperRefs := nil;
  Suppressions := nil;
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
  ReturnHasExpression := False;
  ReturnAwaited := False;
  Suspended := False;
  EntryChecked := False;
  SuspendedStack := nil;
  YieldStarIterator := nil;
  YieldStarNext := nil;
  AsyncYieldStarAwaiting := False;
  AsyncYieldStarAwaitReturnValue := False;
  AsyncYieldStarAwaitInnerValue := False;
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
  I, SlotIdx: Integer;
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
  CallerFunction := nil;
  Realm := nil;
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
    for I := 0 to Slots.Count - 1 do
      Slots.SetValueAt(I, nil);
    for I := 0 to Proto.ParamNames.Count - 1 do
    begin
      SlotIdx := Proto.ParamSlotIndex(I);
      if (SlotIdx >= 0) and (AArgs <> nil) and (I < AArgs.Count) then
        Slots.SetValueAt(SlotIdx, AArgs.ValueAt(I));
    end;
  end
  else if Slots <> nil then
    Slots.Clear;
  FieldsInitialized := False;
  DerivedReturnInvalid := False;
  SuperCtor := nil;
  if (AFunction <> nil) and AFunction.IsDerivedConstructor and
    (not AFunction.IsDefaultDerived) and (AFunction.Prototype <> nil) then
    SuperCtor := AFunction.Prototype;
  SuperKeyPending := False;
  Base := ABase;
  PC := 0;
  LastDebugPC := -1;
  LastDebugLine := -1;
  if EnvStack <> nil then
    EnvStack.Clear;
  if TryDepths <> nil then
    TryDepths.Clear;
  if SimpleCatches <> nil then
    SimpleCatches.ClearEntries;
  if SuperRefs <> nil then
    SuperRefs.ClearEntries;
  if Suppressions <> nil then
    Suppressions.ClearEntries;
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
  ReturnHasExpression := False;
  ReturnAwaited := False;
  Suspended := False;
  EntryChecked := False;
  if SuspendedStack <> nil then
    SuspendedStack.Clear;
  YieldStarIterator := nil;
  YieldStarNext := nil;
  AsyncYieldStarAwaiting := False;
  AsyncYieldStarAwaitReturnValue := False;
  AsyncYieldStarAwaitInnerValue := False;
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
  if SimpleCatches <> nil then
  begin
    SimpleCatches.ClearEntries;
    SimpleCatches.Free;
  end;
  if SuperRefs <> nil then
  begin
    SuperRefs.ClearEntries;
    SuperRefs.Free;
  end;
  Suppressions.Free;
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
  if CallerFunction <> nil then
    AHeap.MarkValue(CallerFunction);
  if Completion <> nil then
    AHeap.MarkValue(Completion);
  if SuperCtor <> nil then
    AHeap.MarkValue(SuperCtor);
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
  if SuperRefs <> nil then
    for I := 0 to SuperRefs.Count - 1 do
    begin
      AHeap.MarkValue(SuperRefs.EntryAt(I).KeyValue);
      AHeap.MarkValue(SuperRefs.EntryAt(I).BaseValue);
    end;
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

function TJSSimpleCatchList.EntryAt(AIndex: Integer): TJSSimpleCatchEntry;
begin
  Result := TJSSimpleCatchEntry(Items[AIndex]);
end;

procedure TJSSimpleCatchList.AddEntry(AEnv: TJSEnv;
  const AName: UnicodeString);
var
  E: TJSSimpleCatchEntry;
begin
  E := TJSSimpleCatchEntry.Create;
  E.Env := AEnv;
  E.Name := AName;
  inherited Add(Pointer(E));
end;

function TJSSimpleCatchList.FindEnv(AEnv: TJSEnv): TJSSimpleCatchEntry;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if EntryAt(I).Env = AEnv then
      Exit(EntryAt(I));
  Result := nil;
end;

function TJSSimpleCatchList.IsSimpleParam(AEnv: TJSEnv;
  const AName: UnicodeString): Boolean;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if (EntryAt(I).Env = AEnv) and (EntryAt(I).Name = AName) then
      Exit(True);
  Result := False;
end;

procedure TJSSimpleCatchList.RemoveEnv(AEnv: TJSEnv);
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
    if EntryAt(I).Env = AEnv then
    begin
      EntryAt(I).Free;
      Delete(I);
    end;
end;

procedure TJSSimpleCatchList.ClearEntries;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    EntryAt(I).Free;
  Clear;
end;

function TJSSuperRefList.EntryAt(AIndex: Integer): TJSSuperRefEntry;
begin
  Result := TJSSuperRefEntry(Items[AIndex]);
end;

procedure TJSSuperRefList.AddEntry(AKey, ABase: TJSValue);
var
  E: TJSSuperRefEntry;
begin
  E := TJSSuperRefEntry.Create;
  E.KeyValue := AKey;
  E.BaseValue := ABase;
  inherited Add(Pointer(E));
end;

function TJSSuperRefList.FindEntry(AKey: TJSValue): TJSSuperRefEntry;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if EntryAt(I).KeyValue = AKey then
      Exit(EntryAt(I));
  Result := nil;
end;

function TJSSuperRefList.TakeBase(AKey: TJSValue;
  out ABase: TJSValue): Boolean;
var
  I: Integer;
begin
  Result := False;
  ABase := nil;
  for I := 0 to Count - 1 do
    if EntryAt(I).KeyValue = AKey then
    begin
      ABase := EntryAt(I).BaseValue;
      EntryAt(I).Free;
      Delete(I);
      Exit(True);
    end;
end;

procedure TJSSuperRefList.ClearEntries;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    EntryAt(I).Free;
  Clear;
end;

constructor TJSCleanupSuppression.Create(AKind: TJSCleanupSuppressionKind;
  AValue: Integer);
begin
  inherited Create;
  Kind := AKind;
  Value := AValue;
  Low := 0;
  High := 0;
end;

procedure TJSCleanupSuppressionList.Push(AKind: TJSCleanupSuppressionKind;
  AValue: Integer);
begin
  inherited Add(TJSCleanupSuppression.Create(AKind, AValue));
end;

function TJSCleanupSuppressionList.LastEntry: TJSCleanupSuppression;
begin
  if Count = 0 then
    Result := nil
  else
    Result := TJSCleanupSuppression(List^[Count - 1]);
end;

procedure TJSCleanupSuppressionList.PopEntry;
begin
  if Count > 0 then
  begin
    TJSCleanupSuppression(List^[Count - 1]).Free;
    Delete(Count - 1);
  end;
end;

procedure TJSCleanupSuppressionList.ClearEntries;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TJSCleanupSuppression(List^[I]).Free;
  inherited Clear;
end;

destructor TJSCleanupSuppressionList.Destroy;
begin
  ClearEntries;
  inherited Destroy;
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
  State := gsSuspendedStart;
  PendingPromise := nil;
  AwaitPromise := nil;
  AwaitingYield := False;
  AwaitReturning := False;
  Requests := TJSAsyncGeneratorRequestList.Create;
  Processing := False;
  VM := AVM;
  Frame := AFrame;
end;

destructor TJSAsyncGenerator.Destroy;
var
  I: Integer;
begin
  if Requests <> nil then
  begin
    for I := 0 to Requests.Count - 1 do
      Requests.RequestAt(I).Free;
    Requests.Free;
  end;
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
  APrototype: TJSObject; const ASource, ANextMethod: TJSValue);
begin
  inherited Create(AHeap, APrototype, 'AsyncFromSyncIterator');
  Source := ASource;
  NextMethod := ANextMethod;
end;

procedure TJSAsyncFromSyncIterator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if NextMethod <> nil then
    AHeap.MarkValue(NextMethod);
end;

constructor TJSAsyncFromSyncState.Create(AHeap: TJSHeap;
  APrototype: TJSObject; const AResultPromise, ASyncIterator: TJSValue;
  ADone, ACloseOnRejection: Boolean);
begin
  inherited Create(AHeap, APrototype, 'AsyncFromSyncState');
  ResultPromise := AResultPromise;
  AwaitPromise := nil;
  SyncIterator := ASyncIterator;
  Done := ADone;
  CloseOnRejection := ACloseOnRejection;
end;

procedure TJSAsyncFromSyncState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if AwaitPromise <> nil then
    AHeap.MarkValue(AwaitPromise);
  if SyncIterator <> nil then
    AHeap.MarkValue(SyncIterator);
end;

constructor TJSAsyncDisposeState.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const AResultPromise, APendingError: TJSValue; AHasPending: Boolean);
begin
  inherited Create(AHeap, APrototype, 'AsyncDisposeState');
  ResultPromise := AResultPromise;
  PendingError := APendingError;
  AwaitPromise := nil;
  HasPending := AHasPending;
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
var
  V: TJSValue;
begin
  inherited Create;
  FHeap := AHeap;
  FGlobalEnv := AGlobalEnv;
  FCurrentEnv := AGlobalEnv;
  FCurrentVarEnv := AGlobalEnv;
  FStack := TJSValueStack.Create;
  FFrames := TJSFrameList.Create;
  FAnnexBSkipNames := nil;
  FCurrentEvalFnNames := nil;
  FScriptEvalGoal := False;
  FAsyncHost := nil;
  FCurrentCallerRealm := nil;
  FDerivedReturnInvalidFlag := False;
  FOnDynamicImport := nil;
  FOnImportMeta := nil;
  FTailFrame := nil;
  FEmptyArgs := TJSValueList.Create;
  FArgsPool := TList.Create;
  FNativeArgs0 := TJSValueList.Create;
  FNativeArgs1 := TJSValueList.Create;
  FNativeArgs1.AddValue(nil);
  FNativeArgs2 := TJSValueList.Create;
  FNativeArgs2.AddValue(nil);
  FNativeArgs2.AddValue(nil);
  FNativeArgs3 := TJSValueList.Create;
  FNativeArgs3.AddValue(nil);
  FNativeArgs3.AddValue(nil);
  FNativeArgs3.AddValue(nil);
  FNativeArgs4 := TJSValueList.Create;
  FNativeArgs4.AddValue(nil);
  FNativeArgs4.AddValue(nil);
  FNativeArgs4.AddValue(nil);
  FNativeArgs4.AddValue(nil);
  FNativeArgsBusy := 0;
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
  FOpProfileDumpEnabled := True;
  {$ENDIF}
end;

destructor TJSVM.Destroy;
var
  F: TJSFrame;
  I: Integer;
begin
  {$IFDEF JS_OP_PROFILE}
  if FOpProfileDumpEnabled then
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
  if FEmptyArgs <> nil then
    FEmptyArgs.Free;
  if FArgsPool <> nil then
  begin
    for I := 0 to FArgsPool.Count - 1 do
      TJSValueList(FArgsPool[I]).Free;
    FArgsPool.Free;
  end;
  FNativeArgs0.Free;
  FNativeArgs1.Free;
  FNativeArgs2.Free;
  FNativeArgs3.Free;
  FNativeArgs4.Free;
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

{$IFDEF JS_OP_PROFILE}
function TJSVM.GetProfilePairCount(AFirst, ASecond: Integer): Int64;
begin
  if (AFirst < 0) or (AFirst > 255) or (ASecond < 0) or (ASecond > 255) then
    Result := 0
  else
    Result := FPairProfile[AFirst, ASecond];
end;

procedure TJSVM.SetOpProfileDumpEnabled(AValue: Boolean);
begin
  FOpProfileDumpEnabled := AValue;
end;
{$ENDIF}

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
  I, J: Integer;
  NativeArgs: array[0..4] of TJSValueList;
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
  NativeArgs[0] := FNativeArgs0;
  NativeArgs[1] := FNativeArgs1;
  NativeArgs[2] := FNativeArgs2;
  NativeArgs[3] := FNativeArgs3;
  NativeArgs[4] := FNativeArgs4;
  for I := 0 to 4 do
    if NativeArgs[I] <> nil then
      for J := 0 to NativeArgs[I].Count - 1 do
        FHeap.MarkValue(NativeArgs[I].ValueAt(J));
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

// Собирает имена FunctionDeclaration/GeneratorDeclaration (включая async
// generator), которые EvalDeclarationInstantiation создаёт в variable
// environment. Нужен для CanDeclareGlobalFunction на глобальном объекте.
// EN: Collects FunctionDeclaration/GeneratorDeclaration names (including async
// generators) created by EvalDeclarationInstantiation in the variable
// environment. Used for CanDeclareGlobalFunction on the global object.
procedure CollectEvalFunctionNames(ANode: TJSNode; ANames: TJSStringList);
var
  I: Integer;
  N: TJSNode;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkProgram:
      for I := 0 to TJSProgram(ANode).Body.Count - 1 do
        CollectEvalFunctionNames(TJSProgram(ANode).Body.NodeAt(I), ANames);
    nkFunction:
      if TJSFunctionNode(ANode).IsDeclaration and
        (TJSFunctionNode(ANode).Name <> '') and
        (not ANames.HasName(TJSFunctionNode(ANode).Name)) then
        ANames.AddName(TJSFunctionNode(ANode).Name);
    nkBlock:
      for I := 0 to TJSBlockStatement(ANode).Body.Count - 1 do
        CollectEvalFunctionNames(TJSBlockStatement(ANode).Body.NodeAt(I), ANames);
    nkIf:
      begin
        CollectEvalFunctionNames(TJSIfStatement(ANode).Consequent, ANames);
        CollectEvalFunctionNames(TJSIfStatement(ANode).Alternate, ANames);
      end;
    nkDoWhile:
      CollectEvalFunctionNames(TJSDoWhileStatement(ANode).Body, ANames);
    nkWhile:
      CollectEvalFunctionNames(TJSWhileStatement(ANode).Body, ANames);
    nkFor:
      begin
        N := TJSForStatement(ANode).Init;
        if (N <> nil) and (N.Kind = nkVarStatement) then
          CollectEvalFunctionNames(N, ANames);
        CollectEvalFunctionNames(TJSForStatement(ANode).Body, ANames);
      end;
    nkForIn:
      begin
        N := TJSForInStatement(ANode).Left;
        if (N <> nil) and (N.Kind = nkVarStatement) then
          CollectEvalFunctionNames(N, ANames);
        CollectEvalFunctionNames(TJSForInStatement(ANode).Body, ANames);
      end;
    nkWith:
      CollectEvalFunctionNames(TJSWithStatement(ANode).Body, ANames);
    nkSwitch:
      for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
        CollectEvalFunctionNames(TJSSwitchStatement(ANode).Cases.NodeAt(I), ANames);
    nkSwitchCase:
      for I := 0 to TJSSwitchCase(ANode).Statements.Count - 1 do
        CollectEvalFunctionNames(TJSSwitchCase(ANode).Statements.NodeAt(I), ANames);
    nkTry:
      begin
        CollectEvalFunctionNames(TJSTryStatement(ANode).Block, ANames);
        CollectEvalFunctionNames(TJSTryStatement(ANode).CatchBlock, ANames);
        CollectEvalFunctionNames(TJSTryStatement(ANode).FinallyBlock, ANames);
      end;
    nkLabeled:
      CollectEvalFunctionNames(TJSLabeledStatement(ANode).Body, ANames);
    nkExportNamed, nkExportDefault:
      CollectEvalFunctionNames(TJSExportDeclaration(ANode).Declaration, ANames);
  end;
end;

// Имя скрытого compiler-temp, который не является catch-параметром.
// EN: Hidden compiler temp name (not a catch parameter).
function IsEvalHiddenName(const AName: UnicodeString): Boolean;
begin
  Result := (Copy(AName, 1, 6) = '$catch') or
    (Copy(AName, 1, 6) = '$using') or
    (Copy(AName, 1, 4) = '$ret') or (Copy(AName, 1, 4) = '$exc') or
    (Copy(AName, 1, 5) = '$iter') or (Copy(AName, 1, 4) = '$keys') or
    (Copy(AName, 1, 4) = '$key') or (Copy(AName, 1, 5) = '$disc') or
    (Copy(AName, 1, 4) = '$for') or (Copy(AName, 1, 5) = '$dsrc');
end;

procedure EvalAddUniqueName(ANames: TJSStringList; const AName: UnicodeString);
begin
  if (AName <> '') and (not ANames.HasName(AName)) then
    ANames.AddName(AName);
end;

// Собирает BoundNames let/const-декларации текущего statement list.
// EN: Collects BoundNames of a let/const declaration in the current statement list.
procedure CollectEvalDeclNames(AVS: TJSVariableStatement;
  ANames: TJSStringList);
var
  I: Integer;
  D: TJSVariableDeclarator;
begin
  if not (AVS.DeclarationKind in [dkLet, dkConst]) then
    Exit;
  for I := 0 to AVS.Declarations.Count - 1 do
  begin
    D := TJSVariableDeclarator(AVS.Declarations.NodeAt(I));
    if D.Target <> nil then
      CollectEvalPatternNames(D.Target, ANames)
    else
      EvalAddUniqueName(ANames, D.Name);
  end;
end;

// Direct lexical declarations (let/const/class) текущего блока.
// EN: Direct lexical declarations (let/const/class) of the current block.
procedure CollectEvalLexicalDecls(ABody: TJSNodeList; ANames: TJSStringList);
var
  I: Integer;
  N: TJSNode;
begin
  if ABody = nil then
    Exit;
  for I := 0 to ABody.Count - 1 do
  begin
    N := ABody.NodeAt(I);
    if (N.Kind = nkVarStatement) and
      (TJSVariableStatement(N).DeclarationKind in [dkLet, dkConst]) then
      CollectEvalDeclNames(TJSVariableStatement(N), ANames)
    else if (N.Kind = nkClass) and TJSClassNode(N).IsDeclaration and
      (TJSClassNode(N).Name <> '') then
      EvalAddUniqueName(ANames, TJSClassNode(N).Name);
  end;
end;

procedure EvalPushNames(AActive, ALocal: TJSStringList);
var
  I: Integer;
begin
  for I := 0 to ALocal.Count - 1 do
    AActive.AddName(ALocal.NameAt(I));
end;

procedure EvalPopNames(AActive, ALocal: TJSStringList);
var
  I, J: Integer;
begin
  for I := 0 to ALocal.Count - 1 do
  begin
    J := AActive.Count - 1;
    while (J >= 0) and (AActive.NameAt(J) <> ALocal.NameAt(I)) do
      Dec(J);
    if J >= 0 then
    begin
      TJSStringEntry(AActive.Items[J]).Free;
      AActive.Delete(J);
    end;
  end;
end;

procedure AnalyzeAnnexBEvalNode(ANode: TJSNode; AActive,
  ASkipped: TJSStringList; AIsProgramTop: Boolean); forward;

procedure AnalyzeAnnexBEvalList(ABody: TJSNodeList; AActive,
  ASkipped: TJSStringList; AIsProgramTop: Boolean);
var
  I: Integer;
begin
  if ABody = nil then
    Exit;
  for I := 0 to ABody.Count - 1 do
    AnalyzeAnnexBEvalNode(ABody.NodeAt(I), AActive, ASkipped, AIsProgramTop);
end;

// Ищет block-level FunctionDeclaration eval-кода, для которых замена на
// `var f` даёт early error (B.3.3.3): имя конфликтует с lexical-binding-ом
// (let/const/class/for-lexical/destructuring catch) в объемлющем scope.
// Такие имена не должны получать var/global binding.
// EN: Finds block-level FunctionDeclarations of eval code whose replacement
// with `var f` would be an early error (B.3.3.3): the name conflicts with a
// lexical binding (let/const/class/for-lexical/destructuring catch) in an
// enclosing scope. Such names must not get a var/global binding.
procedure AnalyzeAnnexBEvalNode(ANode: TJSNode; AActive,
  ASkipped: TJSStringList; AIsProgramTop: Boolean);
var
  I, J: Integer;
  N: TJSNode;
  Local: TJSStringList;
  Fn: TJSFunctionNode;
  Body: TJSNodeList;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkFunction:
      begin
        Fn := TJSFunctionNode(ANode);
        if Fn.IsDeclaration and (Fn.Name <> '') and (not AIsProgramTop) and
          AActive.HasName(Fn.Name) and (not ASkipped.HasName(Fn.Name)) then
          ASkipped.AddName(Fn.Name);
      end;
    nkBlock:
      begin
        Body := TJSBlockStatement(ANode).Body;
        Local := TJSStringList.Create;
        try
          CollectEvalLexicalDecls(Body, Local);
          EvalPushNames(AActive, Local);
          try
            AnalyzeAnnexBEvalList(Body, AActive, ASkipped, False);
          finally
            EvalPopNames(AActive, Local);
          end;
        finally
          Local.Free;
        end;
      end;
    nkIf:
      begin
        AnalyzeAnnexBEvalNode(TJSIfStatement(ANode).Consequent, AActive,
          ASkipped, False);
        AnalyzeAnnexBEvalNode(TJSIfStatement(ANode).Alternate, AActive,
          ASkipped, False);
      end;
    nkDoWhile:
      AnalyzeAnnexBEvalNode(TJSDoWhileStatement(ANode).Body, AActive,
        ASkipped, False);
    nkWhile:
      AnalyzeAnnexBEvalNode(TJSWhileStatement(ANode).Body, AActive,
        ASkipped, False);
    nkFor:
      begin
        Local := TJSStringList.Create;
        try
          N := TJSForStatement(ANode).Init;
          if (N <> nil) and (N.Kind = nkVarStatement) then
            CollectEvalDeclNames(TJSVariableStatement(N), Local);
          EvalPushNames(AActive, Local);
          try
            AnalyzeAnnexBEvalNode(TJSForStatement(ANode).Body, AActive,
              ASkipped, False);
          finally
            EvalPopNames(AActive, Local);
          end;
        finally
          Local.Free;
        end;
      end;
    nkForIn:
      begin
        Local := TJSStringList.Create;
        try
          N := TJSForInStatement(ANode).Left;
          if (N <> nil) and (N.Kind = nkVarStatement) then
            CollectEvalDeclNames(TJSVariableStatement(N), Local);
          EvalPushNames(AActive, Local);
          try
            AnalyzeAnnexBEvalNode(TJSForInStatement(ANode).Body, AActive,
              ASkipped, False);
          finally
            EvalPopNames(AActive, Local);
          end;
        finally
          Local.Free;
        end;
      end;
    nkWith:
      AnalyzeAnnexBEvalNode(TJSWithStatement(ANode).Body, AActive,
        ASkipped, False);
    nkSwitch:
      begin
        Local := TJSStringList.Create;
        try
          for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
          begin
            N := TJSSwitchStatement(ANode).Cases.NodeAt(I);
            CollectEvalLexicalDecls(TJSSwitchCase(N).Statements, Local);
          end;
          EvalPushNames(AActive, Local);
          try
            for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
            begin
              N := TJSSwitchStatement(ANode).Cases.NodeAt(I);
              for J := 0 to TJSSwitchCase(N).Statements.Count - 1 do
                AnalyzeAnnexBEvalNode(TJSSwitchCase(N).Statements.NodeAt(J),
                  AActive, ASkipped, False);
            end;
          finally
            EvalPopNames(AActive, Local);
          end;
        finally
          Local.Free;
        end;
      end;
    nkSwitchCase:
      begin
        Local := TJSStringList.Create;
        try
          CollectEvalLexicalDecls(TJSSwitchCase(ANode).Statements, Local);
          EvalPushNames(AActive, Local);
          try
            AnalyzeAnnexBEvalList(TJSSwitchCase(ANode).Statements, AActive,
              ASkipped, False);
          finally
            EvalPopNames(AActive, Local);
          end;
        finally
          Local.Free;
        end;
      end;
    nkTry:
      begin
        AnalyzeAnnexBEvalNode(TJSTryStatement(ANode).Block, AActive,
          ASkipped, False);
        Local := TJSStringList.Create;
        try
          if TJSTryStatement(ANode).CatchTarget <> nil then
            CollectEvalPatternNames(TJSTryStatement(ANode).CatchTarget, Local);
          // Простой CatchParameter:BindingIdentifier разрешён B.3.5 и не
          // является конфликтом для var-replacement.
          // EN: A simple CatchParameter:BindingIdentifier is allowed by B.3.5
          // and does not conflict with var replacement.
          EvalPushNames(AActive, Local);
          try
            AnalyzeAnnexBEvalNode(TJSTryStatement(ANode).CatchBlock, AActive,
              ASkipped, False);
          finally
            EvalPopNames(AActive, Local);
          end;
        finally
          Local.Free;
        end;
        AnalyzeAnnexBEvalNode(TJSTryStatement(ANode).FinallyBlock, AActive,
          ASkipped, False);
      end;
    nkLabeled:
      AnalyzeAnnexBEvalNode(TJSLabeledStatement(ANode).Body, AActive,
        ASkipped, False);
    nkExportNamed, nkExportDefault:
      AnalyzeAnnexBEvalNode(TJSExportDeclaration(ANode).Declaration, AActive,
        ASkipped, False);
  end;
end;

procedure CollectEvalAnnexBSkipped(AProgram: TJSProgram;
  ASkipped: TJSStringList);
var
  Active, Local: TJSStringList;
begin
  if AProgram = nil then
    Exit;
  Active := TJSStringList.Create;
  Local := TJSStringList.Create;
  try
    CollectEvalLexicalDecls(AProgram.Body, Local);
    EvalPushNames(Active, Local);
    try
      AnalyzeAnnexBEvalList(AProgram.Body, Active, ASkipped, True);
    finally
      EvalPopNames(Active, Local);
    end;
  finally
    Local.Free;
    Active.Free;
  end;
end;

function TJSVM.IsSimpleCatchParam(AEnv: TJSEnv;
  const AName: UnicodeString): Boolean;
var
  Frame: TJSFrame;
begin
  Result := False;
  if (AEnv = nil) or (FFrames.Count = 0) then
    Exit;
  Frame := FFrames.LastFrame;
  if (Frame = nil) or (Frame.SimpleCatches = nil) then
    Exit;
  Result := Frame.SimpleCatches.IsSimpleParam(AEnv, AName);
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
  AAllowSuperProperty: Boolean; AAllowSuperCall: Boolean;
  const AModuleReferrer: UnicodeString;
  AInClassFieldInitializer: Boolean; AScriptGoal: Boolean): TJSValue;
var
  Parser: TJSParser;
  ProgramNode: TJSProgram;
  Compiler: TJSCompiler;
  Proto: TJSFunctionProto;
  EvalEnv, VarEnv, ThisEnv: TJSEnv;
  VarNames, SkippedNames, EvalFnNames: TJSStringList;
  PrevSkipNames, PrevFnNames: TJSStringList;
  LexNames: TJSStringList;
  Prop, OwnProp: TJSProperty;
  GObj: TJSObject;
  CanDeclare: Boolean;
  PrevScriptGoal: Boolean;
  I: Integer;
  StrictEval: Boolean;
  TargetRealm: TJSRealm;
  TargetGlobalEnv: TJSEnv;
begin
  TargetRealm := FHeap.GetEnvRealm(AEnv);
  if TargetRealm <> nil then TargetGlobalEnv := TargetRealm.GlobalEnv
  else TargetGlobalEnv := FGlobalEnv;
  if FDebugger <> nil then
    FDebugger.RegisterSource(ASourceName, ASource);
  Parser := TJSParser.Create(ASource, ASourceName, AStrict, False,
    AAllowSuperProperty, AAllowSuperCall,
    AInClassFieldInitializer or ((ALexicalFunction <> nil) and
      ((not ALexicalFunction.IsArrow) or
       (ALexicalFunction.ArrowNewTarget <> nil))));
  ProgramNode := nil;
  Proto := nil;
  SkippedNames := nil;
  EvalFnNames := nil;
  try
    try
      ProgramNode := Parser.Parse;
      // Additional Early Error Rules for Eval Inside Initializer:
      // direct eval в field/static initializer (и в лексически вложенных
      // стрелках) не может содержать IdentifierReference `arguments`.
      // EN: Additional Early Error Rules for Eval Inside Initializer:
      // direct eval in a field/static initializer (and lexically nested
      // arrows) must not contain the IdentifierReference `arguments`.
      if AInClassFieldInitializer and JSHasArguments(ProgramNode) then
        raise EJSSyntaxError.Create(
          'arguments is not allowed in class field initializer',
          ProgramNode.Line, ProgramNode.Column, ASourceName);
      Compiler := TJSCompiler.Create(FHeap, ASourceName, not Self.DebugActive,
        False, AModuleReferrer);
      try
        if APrivateProto <> nil then
          Compiler.ImportPrivateMappings(APrivateProto.PrivateSources,
            APrivateProto.PrivateTargets, APrivateProto.PrivateKinds);
        if AScriptGoal then
          Proto := Compiler.CompileProgram(ProgramNode)
        else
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
    try
    StrictEval := ProgramNode.IsStrict;
    // B.3.3.3: block-level function declarations, для которых замена на var
    // даёт early error, не создают var/global binding.
    // EN: B.3.3.3: block-level function declarations whose replacement with var
    // would be an early error do not create a var/global binding.
    SkippedNames := TJSStringList.Create;
    if (not StrictEval) and (not AScriptGoal) then
      CollectEvalAnnexBSkipped(ProgramNode, SkippedNames);
    EvalFnNames := TJSStringList.Create;
    CollectEvalFunctionNames(ProgramNode, EvalFnNames);
    for I := EvalFnNames.Count - 1 downto 0 do
      if SkippedNames.HasName(EvalFnNames.NameAt(I)) then
      begin
        TJSStringEntry(EvalFnNames.Items[I]).Free;
        EvalFnNames.Delete(I);
      end;
    // LexicalEnvironment eval-кода всегда новый declarative env; var
    // bindings (non-strict) уходят в VariableEnvironment вызывающего.
    // Для Script goal (Test262 evalScript) используется постоянный global
    // environment, а lexical bindings сохраняются в нём.
    // EN: eval LexicalEnvironment is always a fresh declarative env; var
    // bindings (non-strict) go to the caller's VariableEnvironment.
    // Script goal uses the persistent global environment and keeps lexical
    // bindings there.
    if AScriptGoal then
    begin
      EvalEnv := TargetGlobalEnv;
      VarEnv := TargetGlobalEnv;
    end
    else
    begin
      EvalEnv := TJSEnv.CreateDeclarative(FHeap, AEnv);
      FHeap.RegisterEnv(EvalEnv);
      if StrictEval then
        VarEnv := EvalEnv
      else if AVarEnv <> nil then
        VarEnv := AVarEnv
      else
        VarEnv := AEnv;
    end;
    if AScriptGoal then
    begin
      // GlobalDeclarationInstantiation (Script goal).
      GObj := TargetGlobalEnv.BindingObject;
      LexNames := TJSStringList.Create;
      try
        CollectEvalLexicalDecls(ProgramNode.Body, LexNames);
        for I := 0 to LexNames.Count - 1 do
        begin
          if TargetGlobalEnv.HasOwnLexicalBinding(LexNames.NameAt(I)) then
            ThrowError('SyntaxError: Identifier ''' +
              AnsiString(LexNames.NameAt(I)) +
              ''' has already been declared', 0, 0);
          Prop := GObj.GetOwnProperty(LexNames.NameAt(I));
          if (Prop <> nil) and (not Prop.Configurable) then
            ThrowError('SyntaxError: Identifier ''' +
              AnsiString(LexNames.NameAt(I)) +
              ''' has already been declared', 0, 0);
        end;
      finally
        LexNames.Free;
      end;
      VarNames := TJSStringList.Create;
      try
        CollectEvalVarNames(ProgramNode, VarNames);
        for I := VarNames.Count - 1 downto 0 do
          if SkippedNames.HasName(VarNames.NameAt(I)) then
          begin
            TJSStringEntry(VarNames.Items[I]).Free;
            VarNames.Delete(I);
          end;
        for I := 0 to VarNames.Count - 1 do
        begin
          if TargetGlobalEnv.HasOwnLexicalBinding(VarNames.NameAt(I)) then
            ThrowError('SyntaxError: Identifier ''' +
              AnsiString(VarNames.NameAt(I)) +
              ''' has already been declared', 0, 0);
          OwnProp := GObj.GetOwnProperty(VarNames.NameAt(I));
          if (OwnProp = nil) and (not GObj.IsExtensible) then
            ThrowError('TypeError: cannot declare global variable ''' +
              AnsiString(VarNames.NameAt(I)) + '''', 0, 0);
        end;
      finally
        VarNames.Free;
      end;
    end
    else if not StrictEval then
    begin
      VarNames := TJSStringList.Create;
      try
        CollectEvalVarNames(ProgramNode, VarNames);
        for I := VarNames.Count - 1 downto 0 do
          if SkippedNames.HasName(VarNames.NameAt(I)) then
          begin
            TJSStringEntry(VarNames.Items[I]).Free;
            VarNames.Delete(I);
          end;
        ThisEnv := EvalEnv;
        while (ThisEnv <> nil) and (ThisEnv <> VarEnv) do
        begin
          if ThisEnv.Kind = jekDeclarative then
            for I := 0 to VarNames.Count - 1 do
              if ThisEnv.HasOwnBinding(VarNames.NameAt(I)) and
                (not IsSimpleCatchParam(ThisEnv, VarNames.NameAt(I))) then
                ThrowError('SyntaxError: Identifier ''' +
                  AnsiString(VarNames.NameAt(I)) +
                  ''' has already been declared', 0, 0);
          ThisEnv := ThisEnv.Outer;
        end;
        // Верхнеуровневый eval var во всём realm-е конфликтует с global
        // lexical bindings (они живут в declarative-части global env, а не
        // в отдельном дочернем окружении).
        // EN: Top-level eval var in the realm conflicts with global lexical
        // bindings (stored in the global env's declarative part rather than a
        // separate child environment).
        if (VarEnv <> nil) and (VarEnv.Kind = jekGlobal) then
        begin
          for I := 0 to VarNames.Count - 1 do
            if VarEnv.HasOwnLexicalBinding(VarNames.NameAt(I)) then
              ThrowError('SyntaxError: Identifier ''' +
                AnsiString(VarNames.NameAt(I)) +
                ''' has already been declared', 0, 0);
          // EvalDeclarationInstantiation: CanDeclareGlobalVar — отсутствующее
          // собственное свойство на non-extensible global object даёт TypeError.
          // EN: EvalDeclarationInstantiation: CanDeclareGlobalVar — a missing
          // own property on a non-extensible global object throws TypeError.
          GObj := VarEnv.BindingObject;
          for I := 0 to VarNames.Count - 1 do
          begin
            OwnProp := GObj.GetOwnProperty(VarNames.NameAt(I));
            if (OwnProp = nil) and (not GObj.IsExtensible) then
              ThrowError('TypeError: cannot declare global variable ''' +
                AnsiString(VarNames.NameAt(I)) + '''', 0, 0);
          end;
        end;
      finally
        VarNames.Free;
      end;
    end;
    // EvalDeclarationInstantiation: CanDeclareGlobalFunction для
    // FunctionDeclaration/GeneratorDeclaration; non-configurable
    // глобальное свойство (например, NaN) даёт TypeError.
    // EN: EvalDeclarationInstantiation: CanDeclareGlobalFunction for
    // FunctionDeclaration/GeneratorDeclaration; a non-configurable global
    // property (e.g. NaN) throws TypeError.
    if (VarEnv <> nil) and (VarEnv.Kind = jekGlobal) then
    begin
      GObj := VarEnv.BindingObject;
      for I := 0 to EvalFnNames.Count - 1 do
      begin
        Prop := GObj.GetOwnProperty(EvalFnNames.NameAt(I));
        if Prop = nil then
          CanDeclare := GObj.IsExtensible
        else if Prop.Configurable then
          CanDeclare := True
        else
          CanDeclare := (Prop.Kind = jpkData) and Prop.Writable and
            Prop.Enumerable;
        if not CanDeclare then
          ThrowError('TypeError: cannot declare global function ''' +
            AnsiString(EvalFnNames.NameAt(I)) + '''', 0, 0);
      end;
    end;
    PrevSkipNames := FAnnexBSkipNames;
    PrevFnNames := FCurrentEvalFnNames;
    PrevScriptGoal := FScriptEvalGoal;
    FAnnexBSkipNames := SkippedNames;
    FCurrentEvalFnNames := EvalFnNames;
    FScriptEvalGoal := AScriptGoal;
    try
      Result := RunFrame(Proto, EvalEnv, AThis, ALexicalFunction,
        ALexicalNewTarget, nil, VarEnv, ALexicalThisBox);
    finally
      FAnnexBSkipNames := PrevSkipNames;
      FCurrentEvalFnNames := PrevFnNames;
      FScriptEvalGoal := PrevScriptGoal;
    end;
    finally
      Proto.Release;
    end;
  finally
    FExceptionActive := False;
    if ProgramNode <> nil then
      ProgramNode.Free;
    Parser.Free;
    SkippedNames.Free;
    EvalFnNames.Free;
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
var
  F: TJSFrame;
  ScriptGoal: Boolean;
  TargetGE: TJSEnv;
begin
  // Test262 host harness реализует $262.evalScript как JS-обёртку
  // `(0, eval)(source)`; для неё требуется Script goal (persistent global
  // lexical bindings и GlobalDeclarationInstantiation), а не Eval goal.
  // EN: The Test262 host harness implements $262.evalScript as a JS wrapper
  // around `(0, eval)(source)`; it requires Script goal (persistent global
  // lexical bindings and GlobalDeclarationInstantiation), not Eval goal.
  ScriptGoal := False;
  if FFrames.Count > 0 then
  begin
    F := FFrames.LastFrame;
    if (F <> nil) and (F.Proto <> nil) and
      (F.Proto.Name = 'evalScript') then
      ScriptGoal := True;
  end;
  if FHeap.CurrentRealm <> nil then
    TargetGE := FHeap.CurrentRealm.GlobalEnv
  else
    TargetGE := FGlobalEnv;
  if ScriptGoal then
    Result := EvalInEnvEx(ASource, TargetGE, '<eval>', FHeap.Global,
      False, nil, TargetGE, nil, nil, nil, False, False, '', False, True)
  else
    Result := EvalInEnv(ASource, TargetGE, '<eval>');
end;

// Direct eval получает текущее окружение вызывающего кода.
// EN: Direct eval receives current environment of calling code.
function TJSVM.DirectEval(AArgs: TJSValueList;
  AForceStrict: Boolean): TJSValue;
var
  F: TJSFrame;
  StrictCtx, AllowSuperProp, AllowSuperCall: Boolean;
  ThisArg, NewTarget: TJSValue;
  LexFn, LexSuper: TJSFunction;
  LexBox: TJSThisBox;
  ModuleReferrer: UnicodeString;
  InFieldInitializer: Boolean;
  PrivateProto: TJSFunctionProto;
begin
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit(FHeap.Undefined);
  if not AArgs.ValueAt(0).IsString then
    Exit(AArgs.ValueAt(0));
  F := FFrames.LastFrame;
  StrictCtx := AForceStrict or
    ((F <> nil) and (F.Proto <> nil) and F.Proto.IsStrict);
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
  ModuleReferrer := '';
  InFieldInitializer := False;
  PrivateProto := nil;
  if (F <> nil) and (F.Proto <> nil) then
  begin
    ModuleReferrer := F.Proto.ModuleSpecifier;
    if ModuleReferrer = '' then
      ModuleReferrer := F.Proto.SourceName;
    InFieldInitializer := F.Proto.InClassFieldInitializer;
    PrivateProto := F.Proto;
  end;
  Result := EvalInEnvEx(AArgs.ValueAt(0).StringValue, FCurrentEnv, '<eval>',
    ThisArg, StrictCtx, PrivateProto, FCurrentVarEnv, LexFn, LexBox, NewTarget,
    AllowSuperProp, AllowSuperCall, ModuleReferrer, InFieldInitializer);
  if (F <> nil) and (F.ThisBox <> nil) and
    (not F.ThisBox.Uninitialized) then
    F.ThisValue := F.ThisBox.Value;
end;

// Проверяет FormalParameters отдельно от FunctionBody: граница параметров и
// тела не должна «склеиваться» через незакрытый комментарий/шаблон/скобки.
// EN: Validates FormalParameters separately from FunctionBody: the params/body
// boundary must not be bridged by an unterminated comment/template/paren.
procedure TJSVM.ValidateFunctionParams(const AParams: UnicodeString);
var
  Parser: TJSParser;
  ProgramNode: TJSProgram;
begin
  Parser := TJSParser.Create('(function anonymous(' + AParams + #10 + ') {})',
    '<Function>', False, False, False, False, False);
  ProgramNode := nil;
  try
    try
      ProgramNode := Parser.Parse;
    except
      on E: EJSSyntaxError do
        raise EJSThrow.Create('SyntaxError: ' + E.Message,
          ErrorValueForMessage('SyntaxError: ' + E.Message), E.Line, E.Column);
      on E: EJSCompileError do
        raise EJSThrow.Create('SyntaxError: ' + E.Message,
          ErrorValueForMessage('SyntaxError: ' + E.Message), E.Line, E.Column);
    end;
  finally
    if ProgramNode <> nil then
      ProgramNode.Free;
    Parser.Free;
  end;
end;

// Создаёт анонимную function expression и выставляет name='anonymous' без
// лексического binding `anonymous` (Function constructor semantics).
// EN: Creates an anonymous function expression and sets name='anonymous'
// without a lexical `anonymous` binding (Function constructor semantics).
function TJSVM.CreateFunctionFromSource(const AParams,
  ABody: UnicodeString): TJSValue;
var
  Name: UnicodeString;
  Source: UnicodeString;
  Fn: TJSValue;
  Proto: TJSFunctionCode;
begin
  ValidateFunctionParams(AParams);
  Inc(FHelperCounter);
  Name := '$fn' + UnicodeString(IntToStr(FHelperCounter));
  Source := 'var ' + Name + ' = function(' + AParams + #10 + ') {' +
    #10 + ABody + #10 + '};';
  if FHeap.CurrentRealm <> nil then
    EvalInEnv(Source, FHeap.CurrentRealm.GlobalEnv, '<Function>')
  else
    EvalInEnv(Source, FGlobalEnv, '<Function>');
  Fn := FHeap.Global.Get(Name);
  if Fn is TJSFunction then
  begin
    TJSFunction(Fn).DefineDataProperty('name', FHeap.NewString('anonymous'),
      False, False, True);
    Proto := TJSFunction(Fn).Proto;
    if Proto <> nil then
      Proto.SourceText := 'function anonymous(' + AParams + #10 + ') {' +
        #10 + ABody + #10 + '}';
  end;
  Result := Fn;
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

// Возвращает переиспользуемый список аргументов фиксированной арности 0..4.
// Вызывающий заполняет слоты и обнуляет их в finally; Count не меняется.
// EN: Returns the reusable fixed-arity 0..4 argument list. The caller fills
// slots and clears them in finally; Count stays fixed.
function TJSVM.GetNativeArgsList(AArgc: Integer): TJSValueList; inline;
begin
  case AArgc of
    0: Result := FNativeArgs0;
    1: Result := FNativeArgs1;
    2: Result := FNativeArgs2;
    3: Result := FNativeArgs3;
    4: Result := FNativeArgs4;
  else
    Result := nil;
  end;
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

// Создаёт локальное окружение вызова (для non-slot и hybrid-функций):
// параметры, попадающие в слоты, пропускаются, остальные получают bindings;
// arguments создаётся при необходимости. Для pure-slot функции возвращает
// внешнее окружение замыкания без аллокации.
// EN: Creates the call-local environment for non-slot and hybrid functions:
// parameters stored in slots are skipped, others get bindings; arguments is
// created when needed. Pure-slot functions return the closure env unchanged.
function TJSVM.SetupFunctionEnv(AFunction: TJSFunction;
  AArgs: TJSValueList; out ACalleeEnv: TJSEnv): TJSEnv;
var
  Proto: TJSFunctionProto;
  Env: TJSEnv;
  B: TJSBinding;
  I, SlotIdx: Integer;
  ArgsObj: TJSArray;
  HasArgumentsParam: Boolean;
  Args: TJSValueList;
begin
  ACalleeEnv := nil;
  Proto := TJSFunctionProto(AFunction.Proto);
  if Proto.UseLocalSlots and (not Proto.HasLocalEnv) then
    Exit(AFunction.Env);
  Args := AArgs;
  if Args = nil then
    Args := FEmptyArgs;
  if Proto.HasParameterExpressions and (not AFunction.StrictMode) then
  begin
    ACalleeEnv := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
    FHeap.RegisterEnv(ACalleeEnv);
    Env := TJSEnv.CreateDeclarative(FHeap, ACalleeEnv);
  end
  else
    Env := TJSEnv.CreateDeclarative(FHeap, AFunction.Env);
  FHeap.RegisterEnv(Env);
  HasArgumentsParam := False;
  for I := 0 to Proto.ParamNames.Count - 1 do
  begin
    if Proto.ParamNames.NameAt(I) = 'arguments' then
      HasArgumentsParam := True;
    if Proto.UseLocalSlots then
    begin
      SlotIdx := Proto.ParamSlotIndex(I);
      if SlotIdx >= 0 then
        Continue;
    end;
    B := Env.CreateMutableBindingId(Proto.ParamNameIdAt(I), False);
    if (not Proto.HasComplexParams) and (I < Args.Count) then
      B.Value := Args.ValueAt(I)
    else
      B.Value := FHeap.Undefined;
    B.Initialized := not Proto.HasComplexParams;
  end;
  if (not AFunction.IsArrow) and (not HasArgumentsParam) and
    (Proto.NeedsArguments or Self.DebugActive) then
  begin
    ArgsObj := MakeArguments(Args, AFunction, Env, Proto);
    B := Env.CreateMutableBinding('arguments', False);
    B.Value := ArgsObj;
    B.Initialized := True;
  end;
  Result := Env;
end;

function TJSVM.SlotReadValue(AProto: TJSFunctionProto; AFrame: TJSFrame;
  AIndex, ALine, AColumn: Integer): TJSValue;
begin
  if (AFrame.Slots = nil) or (AIndex < 0) or (AIndex >= AFrame.Slots.Count) then
  begin
    if (AProto <> nil) and AProto.SlotIsLexical(AIndex) then
      ThrowError('ReferenceError: cannot access ' +
        AnsiString(AProto.SlotNames.NameAt(AIndex)) + ' before initialization',
        ALine, AColumn);
    Exit(FHeap.Undefined);
  end;
  Result := AFrame.Slots.ValueAt(AIndex);
  if Result = nil then
  begin
    if (AProto <> nil) and AProto.SlotIsLexical(AIndex) then
      ThrowError('ReferenceError: cannot access ' +
        AnsiString(AProto.SlotNames.NameAt(AIndex)) + ' before initialization',
        ALine, AColumn);
    Result := FHeap.Undefined;
  end;
end;

procedure TJSVM.SlotWriteValue(AProto: TJSFunctionProto; AFrame: TJSFrame;
  AIndex, ALine, AColumn: Integer; AValue: TJSValue);
begin
  if (AProto <> nil) and AProto.SlotIsLexical(AIndex) then
  begin
    if (AFrame.Slots = nil) or (AFrame.Slots.ValueAt(AIndex) = nil) then
      ThrowError('ReferenceError: cannot access ' +
        AnsiString(AProto.SlotNames.NameAt(AIndex)) + ' before initialization',
        ALine, AColumn);
    if AProto.SlotIsConst(AIndex) then
      ThrowError('TypeError: assignment to constant binding', ALine, AColumn);
  end;
  if AFrame.Slots = nil then
    ThrowError('internal: slot write without frame slots', ALine, AColumn);
  AFrame.Slots.SetValueAt(AIndex, AValue);
end;

procedure TJSVM.SlotInitializeValue(AProto: TJSFunctionProto; AFrame: TJSFrame;
  AIndex: Integer; AValue: TJSValue);
begin
  if AFrame.Slots = nil then
    raise EJSInternalError.Create('slot initialize without frame slots');
  if AValue = nil then
    AValue := FHeap.Undefined;
  AFrame.Slots.SetValueAt(AIndex, AValue);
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
  ProtoVal := nil;
  if FHeap.CurrentRealm <> nil then
  begin
    if Name = 'EvalError' then ProtoVal := FHeap.CurrentRealm.EvalErrorPrototype
    else if Name = 'RangeError' then ProtoVal := FHeap.CurrentRealm.RangeErrorPrototype
    else if Name = 'ReferenceError' then ProtoVal := FHeap.CurrentRealm.ReferenceErrorPrototype
    else if Name = 'SyntaxError' then ProtoVal := FHeap.CurrentRealm.SyntaxErrorPrototype
    else if Name = 'TypeError' then ProtoVal := FHeap.CurrentRealm.TypeErrorPrototype
    else if Name = 'URIError' then ProtoVal := FHeap.CurrentRealm.URIErrorPrototype
    else ProtoVal := FHeap.CurrentRealm.ErrorPrototype;
  end;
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

function TJSVM.ErrorValueForRealm(ADestRealm: TJSRealm;
  const AMessage: AnsiString): TJSValue;
var
  OldRealm: TJSRealm;
begin
  if ADestRealm = nil then
    Exit(ErrorValueForMessage(AMessage));
  OldRealm := FHeap.CurrentRealm;
  FHeap.CurrentRealm := ADestRealm;
  try
    Result := ErrorValueForMessage(AMessage);
  finally
    FHeap.CurrentRealm := OldRealm;
  end;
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
  // Annex B [[IsHTMLDDA]]: object is loosely equal to null/undefined in both
  // operand orders; strict equality is intentionally unaffected.
  // EN: Annex B [[IsHTMLDDA]]: object is loosely equal to null/undefined in
  // both operand orders; strict equality is unaffected.
  if (A.IsObject and TJSObject(A).IsHTMLDDAObject and
      (B.IsNull or B.IsUndefined)) or
     (B.IsObject and TJSObject(B).IsHTMLDDAObject and
      (A.IsNull or A.IsUndefined)) then
    Exit(True);
  // Объект никогда не равен null/undefined через Abstract Equality
  // (ToPrimitive для этого сравнения не вызывается).
  // EN: An object is never loosely equal to null/undefined (ToPrimitive is not
  // called for this comparison).
  if (A.IsObject and (B.IsNull or B.IsUndefined)) or
    (B.IsObject and (A.IsNull or A.IsUndefined)) then
    Exit(False);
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
      Exit(CompareBigIntNumber(A.StringValue, B.ToNumber) = 0);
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
      Exit(CompareBigIntNumber(B.StringValue, A.ToNumber) = 0);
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
    Exit(AbstractEquals(A.ToPrimitive(jvkUndefined), B));
  if B.IsObject and (not A.IsObject) then
    Exit(AbstractEquals(A, B.ToPrimitive(jvkUndefined)));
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
  V: UnicodeString;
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
      begin
        if not JSBigIntTryParseString(PB.StringValue, V) then
          Exit(2);
        Exit(JSBigIntCompare(PA.StringValue, V));
      end;
      NA := PB.ToNumber;
      Exit(CompareBigIntNumber(PA.StringValue, NA));
    end;
    if PA.IsString then
    begin
      if not JSBigIntTryParseString(PA.StringValue, V) then
        Exit(2);
      Result := JSBigIntCompare(PB.StringValue, V);
      if Result <> 2 then
        Result := -Result;
      Exit;
    end;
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
  M, Iter, NextMethod: TJSValue;
  Args: TJSValueList;
  Rec: TJSIteratorRecord;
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
  Rec := TJSIteratorRecord.Create(FHeap, Iter, NextMethod);
  FHeap.Register(Rec);
  Result := Rec;
end;

function TJSVM.IteratorStep(const AIterator: TJSValue;
  out ADone: Boolean): TJSValue;
var
  Rec: TJSIteratorRecord;
  IterObj, M, R: TJSValue;
  Args: TJSValueList;
begin
  if AIterator is TJSIteratorRecord then
  begin
    Rec := TJSIteratorRecord(AIterator);
    if Rec.Done then
    begin
      ADone := True;
      Exit(FHeap.Undefined);
    end;
    IterObj := Rec.Iter;
    M := Rec.NextMethod;
  end
  else
  begin
    Rec := nil;
    IterObj := AIterator;
    if (IterObj = nil) or (not IterObj.IsObject) then
      ThrowError('TypeError: iterator is not object', 0, 0);
    M := TJSObject(IterObj).Get('next');
  end;
  if not (M is TJSFunction) then
    ThrowError('TypeError: iterator.next is not a function', 0, 0);
  // Fast-path встроенных итераторов: если iterator record хранит
  // канонический (немодифицированный) next Array/String/Map/Set-итератора,
  // шагаем напрямую без вызова функции, списка аргументов и временного
  // объекта {value, done}. Переопределённый next или собственный next
  // не совпадает с CanonicalNext и уходит в обычный путь.
  // EN: Built-in iterator fast path: when the iterator record holds the
  // canonical (unmodified) next of an Array/String/Map/Set iterator, step
  // directly without calling the function, allocating an arguments list, or
  // creating a temporary {value, done} object. An overridden or own next does
  // not match CanonicalNext and takes the normal path.
  if (IterObj is TJSBuiltinIterator) and
    TJSBuiltinIterator(IterObj).IsCanonicalNext(M) and
    TJSBuiltinIterator(IterObj).TryStepDirect(FHeap, ADone, Result) then
  begin
    if ADone and (Rec <> nil) then
      Rec.Done := True;
    Exit;
  end;
  Args := TJSValueList.Create;
  try
    R := CallFunction(TJSFunction(M), IterObj, Args, False);
  finally
    Args.Free;
  end;
  if not R.IsObject then
    ThrowError('TypeError: iterator result is not object', 0, 0);
  ADone := TJSObject(R).Get('done').ToBoolean;
  if ADone then
  begin
    if Rec <> nil then
      Rec.Done := True;
    Result := FHeap.Undefined;
  end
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
    ArrayCreateData(Rest, Rest.LengthValue, V);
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
      Exit(FHeap.StringPrototype.GetWithReceiver(AName, AObject));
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
  Holder, Node, Proto1, P1, P2: TJSObject;
  Depth: Integer;
  Index: Int64;
begin
  C := AProto.Chunk.Constants.ConstantAt(AConstIndex);
  Name := C.Name;
  if AObj.IsObject and (C.NameId > 0) then
  begin
    O := TJSObject(AObj);
    // TJSArray кэшируется только для неиндексных/не-length свойств: методы
    // Array.prototype и унаследованные data-свойства идут через IC. Exotic
    // proxy/typed-array/arguments и TJSRegExpResult (ленивые метаданные)
    // остаются на медленном пути.
    // EN: TJSArray is cached only for non-index/non-length properties:
    // Array.prototype methods and inherited data properties use the IC.
    // Exotic proxy/typed-array/arguments and TJSRegExpResult (lazy metadata)
    // stay on the slow path.
    if ((O.Flags and (jofIsProxy or jofIsIntegerIndexed or
      jofIsArguments)) = 0) and
      (((O.Flags and jofIsArray) = 0) or
       ((O is TJSArray) and (not (O is TJSRegExpResult)) and
        (Name <> 'length') and (not JSArrayIndex(Name, Index)))) then
    begin
      Cache := AProto.Chunk.PropCacheAt(AConstIndex);
      if (Cache.CachedObj = Pointer(O)) and
        (Cache.CachedVersion = O.ShapeVersion) and
        (Cache.CachedEpoch = O.ShapeEpoch) and
        (Cache.CachedProp <> nil) then
      begin
        P := TJSProperty(Cache.CachedProp);
        if P.Kind = jpkData then
        begin
          if Cache.HolderObj = Pointer(O) then
            Exit(P.Value);
          if (Cache.HolderObj <> nil) and (Cache.ProtoObj <> nil) then
          begin
            P1 := O.Prototype;
            if (P1 <> nil) and (Pointer(P1) = Cache.ProtoObj) and
              (P1.ShapeVersion = Cache.ProtoVersion) and
              (P1.ShapeEpoch = Cache.ProtoEpoch) then
            begin
              if Cache.HolderObj = Cache.ProtoObj then
                Exit(P.Value);
              P2 := P1.Prototype;
              if (P2 <> nil) and (Pointer(P2) = Cache.HolderObj) and
                (P2.ShapeVersion = Cache.HolderVersion) and
                (P2.ShapeEpoch = Cache.HolderEpoch) then
                Exit(P.Value);
            end;
          end;
        end;
      end;
      // Переиспользование inherited-записи для другого экземпляра с тем же
      // prototype: свежие объекты (new Date, new Order и т.п.) имеют другой
      // адрес и ShapeVersion, но тот же прототип. Собственное свойство
      // проверяется до возврата, поэтому shadowing не теряется.
      // EN: Reuse an inherited entry for another instance sharing the same
      // prototype: fresh objects (new Date, new Order, etc.) have a different
      // address and ShapeVersion but the same prototype. Own-property absence
      // is checked before returning, so shadowing is preserved.
      if (Cache.CachedProp <> nil) and (Cache.HolderObj <> nil) and
        (Cache.ProtoObj <> nil) and
        (Cache.HolderObj <> Cache.CachedObj) and
        O.AllowsPrototypePropertyCache then
      begin
        P := TJSProperty(Cache.CachedProp);
        if P.Kind = jpkData then
        begin
          P1 := O.Prototype;
          if (P1 <> nil) and (Pointer(P1) = Cache.ProtoObj) and
            (P1.ShapeVersion = Cache.ProtoVersion) and
            (P1.ShapeEpoch = Cache.ProtoEpoch) and
            (O.FindOwnPropertyById(C.NameId) = nil) then
          begin
            if Cache.HolderObj = Cache.ProtoObj then
            begin
              Cache.CachedObj := Pointer(O);
              Cache.CachedVersion := O.ShapeVersion;
              Cache.CachedEpoch := O.ShapeEpoch;
              Exit(P.Value);
            end;
            P2 := P1.Prototype;
            if (P2 <> nil) and (Pointer(P2) = Cache.HolderObj) and
              (P2.ShapeVersion = Cache.HolderVersion) and
              (P2.ShapeEpoch = Cache.HolderEpoch) then
            begin
              Cache.CachedObj := Pointer(O);
              Cache.CachedVersion := O.ShapeVersion;
              Cache.CachedEpoch := O.ShapeEpoch;
              Exit(P.Value);
            end;
          end;
        end;
      end;
      Result := O.GetById(C.NameId, Name);
      // Поиск держателя data-свойства по цепочке прототипов (не более двух
      // уровней). Proxy/exotic-звено или accessor обрывают кэширование.
      // EN: Find the data-property holder along the prototype chain (at most
      // two levels). A proxy/exotic link or accessor stops caching.
      Holder := nil;
      P := nil;
      Proto1 := nil;
      Depth := 0;
      Node := O;
      while Node <> nil do
      begin
        if Node <> O then
        begin
          if (Node.Flags and (jofIsProxy or jofIsIntegerIndexed or
            jofIsArguments)) <> 0 then
            Break;
          if ((Node.Flags and jofIsArray) <> 0) and
            ((Name = 'length') or JSArrayIndex(Name, Index)) then
            Break;
          if Node is TJSRegExpResult then
            Break;
        end;
        P := Node.FindOwnPropertyById(C.NameId);
        if P <> nil then
        begin
          if P.Kind = jpkData then
            Holder := Node;
          Break;
        end;
        if Depth >= 2 then
          Break;
        Node := Node.Prototype;
        if Node = nil then
          Break;
        Inc(Depth);
        if Depth = 1 then
          Proto1 := Node;
      end;
      if (Holder <> nil) and (P <> nil) and (P.Kind = jpkData) then
      begin
        Cache.CachedObj := Pointer(O);
        Cache.CachedVersion := O.ShapeVersion;
        Cache.CachedEpoch := O.ShapeEpoch;
        Cache.CachedProp := Pointer(P);
        Cache.PropIndex := O.GetOwnPropertyIndexById(C.NameId, Name);
        Cache.HolderObj := Pointer(Holder);
        Cache.HolderVersion := Holder.ShapeVersion;
        Cache.HolderEpoch := Holder.ShapeEpoch;
        if Holder = O then
        begin
          Cache.ProtoObj := nil;
          Cache.ProtoVersion := 0;
          Cache.ProtoEpoch := 0;
        end
        else
        begin
          Cache.ProtoObj := Pointer(Proto1);
          Cache.ProtoVersion := Proto1.ShapeVersion;
          Cache.ProtoEpoch := Proto1.ShapeEpoch;
        end;
      end
      else
      begin
        Cache.CachedObj := nil;
        Cache.CachedVersion := 0;
        Cache.CachedEpoch := 0;
        Cache.CachedProp := nil;
        Cache.PropIndex := -1;
        Cache.HolderObj := nil;
        Cache.HolderVersion := 0;
        Cache.HolderEpoch := 0;
        Cache.ProtoObj := nil;
        Cache.ProtoVersion := 0;
        Cache.ProtoEpoch := 0;
      end;
      Exit;
    end;
  end;
  Result := GetPropertyValue(AObj, Name);
end;

procedure TJSVM.SetPropertyValue(const AObject: TJSValue;
  const AName: UnicodeString; const AValue: TJSValue; AThrow: Boolean);
var
  BaseObj: TJSObject;
  ValToken, ObjToken: Int64;
begin
  if (AObject = nil) or AObject.IsUndefined or AObject.IsNull then
    ThrowError('TypeError: cannot set property of null/undefined', 0, 0);
  if AObject.IsObject then
  begin
    TJSObject(AObject).Put(AName, AValue, AThrow);
    Exit;
  end;
  ValToken := FHeap.Protect(AObject);
  try
    if AObject.IsString then
      BaseObj := FHeap.NewStringObject(AObject.StringValue)
    else if AObject.IsNumber then
      BaseObj := FHeap.NewNumberObject(AObject.NumberValue)
    else if AObject.IsBoolean then
      BaseObj := FHeap.NewBooleanObject(AObject.BoolValue)
    else if AObject.IsSymbol then
      BaseObj := FHeap.NewSymbolObject(AObject)
    else if AObject.IsBigInt then
      BaseObj := FHeap.NewBigIntObject(AObject.StringValue)
    else
    begin
      if AThrow then
        ThrowError('TypeError: cannot set property on primitive value', 0, 0);
      Exit;
    end;
    ObjToken := FHeap.Protect(BaseObj);
    try
      BaseObj.SetWithReceiver(AName, AValue, AObject, AThrow);
    finally
      FHeap.Unprotect(ObjToken);
    end;
  finally
    FHeap.Unprotect(ValToken);
  end;
end;

// CreateDataProperty для rest/array-конструкции: не запускает унаследованные
// setter-ы Array.prototype и обновляет length.
// EN: CreateDataProperty for rest/array construction: bypasses inherited
// Array.prototype setters and updates length.
procedure TJSVM.ArrayCreateData(AArray: TJSArray; AIndex: Int64;
  const AValue: TJSValue);
begin
  AArray.DefineDataProperty(UnicodeString(IntToStr(AIndex)), AValue,
    True, True, True);
  if AIndex >= AArray.LengthValue then
    AArray.SetLengthValue(FHeap.NewNumber(AIndex + 1));
end;

// CopyDataProperties(target, fromValue, excludedNames): снимок
// [[OwnPropertyKeys]], затем для каждого не исключённого ключа
// GetOwnProperty/Get и CreateDataPropertyOrThrow; примитивы приводятся
// к объекту (строки дают собственные enumerable-индексы).
// EN: CopyDataProperties(target, fromValue, excludedNames): snapshot of
// [[OwnPropertyKeys]], then GetOwnProperty/Get and CreateDataPropertyOrThrow
// for each non-excluded key; primitives are coerced to objects (strings yield
// own enumerable indices).
procedure TJSVM.CopyDataProperties(const ATarget, AFromValue: TJSValue;
  AExcluded: TJSArray; AHasExcluded: Boolean; ALine, AColumn: Integer);
var
  SourceObj: TJSObject;
  KeyList: TJSStringList;
  KeyName: UnicodeString;
  KeyVal, V2: TJSValue;
  OwnProp: TJSProperty;
  I, J: Integer;
  Excluded: Boolean;
  SrcToken, TgtToken: Int64;
begin
  if (AFromValue = nil) or AFromValue.IsUndefined or AFromValue.IsNull then
    Exit;
  if AFromValue.IsObject then
    SourceObj := TJSObject(AFromValue)
  else if AFromValue.IsString then
    SourceObj := FHeap.NewStringObject(AFromValue.StringValue)
  else if AFromValue.IsNumber then
    SourceObj := FHeap.NewNumberObject(AFromValue.NumberValue)
  else if AFromValue.IsBoolean then
    SourceObj := FHeap.NewBooleanObject(AFromValue.BoolValue)
  else if AFromValue.IsSymbol then
    SourceObj := FHeap.NewSymbolObject(AFromValue)
  else if AFromValue.IsBigInt then
    SourceObj := FHeap.NewBigIntObject(AFromValue.StringValue)
  else
    Exit;
  SrcToken := FHeap.Protect(SourceObj);
  TgtToken := FHeap.Protect(ATarget);
  KeyList := TJSStringList.Create;
  try
    try
      SourceObj.CollectOwnKeys(KeyList);
      for I := 0 to KeyList.Count - 1 do
      begin
        KeyName := KeyList.NameAt(I);
        Excluded := False;
        if AHasExcluded and (AExcluded <> nil) then
          for J := 0 to Integer(AExcluded.LengthValue) - 1 do
          begin
            KeyVal := AExcluded.Get(IntToStr(J));
            if KeyVal.PropertyKey = KeyName then
            begin
              Excluded := True;
              Break;
            end;
          end;
        if Excluded then
          Continue;
        OwnProp := SourceObj.GetOwnProperty(KeyName);
        if (OwnProp = nil) or (not OwnProp.Enumerable) then
          Continue;
        V2 := SourceObj.Get(KeyName);
        if not TJSObject(ATarget).DefineDataProperty(KeyName, V2, True, True,
          True) then
          ThrowError('TypeError: cannot define property', ALine, AColumn);
      end;
    finally
      KeyList.Free;
    end;
  finally
    FHeap.Unprotect(TgtToken);
    FHeap.Unprotect(SrcToken);
  end;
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

// Возвращает канонический %ThrowTypeError%: frozen-функцию с
// length/name {writable:false,enumerable:false,configurable:false}; она же
// используется как get/set restricted-свойств Function.prototype.caller/
// arguments и callee unmapped arguments.
// EN: Returns the canonical %ThrowTypeError%: a frozen function with
// length/name {writable:false,enumerable:false,configurable:false}; it is
// also used as get/set for Function.prototype.caller/arguments and callee of
// unmapped arguments.
function TJSVM.GetAsyncHost: TJSAsyncHost;
begin
  if (FHeap.CurrentRealm <> nil) and
    (FHeap.CurrentRealm.AsyncHost <> nil) then
    Result := TJSAsyncHost(FHeap.CurrentRealm.AsyncHost)
  else
    Result := FAsyncHost;
end;

function TJSVM.GetThrowTypeError: TJSFunction;
var
  I: Integer;
  P: TJSProperty;
begin
  // Обычно %ThrowTypeError% уже создан при Setup realm (jsbuiltins).
  // Fallback нужен только для defensive-случаев без полного Setup; при этом
  // Function.prototype accessors не подменяются — они с самого начала
  // указывают на этот же канонический thrower.
  // EN: Usually %ThrowTypeError% is already created during realm Setup
  // (jsbuiltins). The fallback is only defensive; Function.prototype
  // accessors are not replaced — they point to this canonical thrower from
  // the start.
  if FHeap.CurrentRealm.ThrowTypeError <> nil then
    Exit(FHeap.CurrentRealm.ThrowTypeError);
  FHeap.CurrentRealm.ThrowTypeError := FHeap.NewNativeFunction('', 0,
    @FHeap.RestrictedFunctionThrower, nil);
  FHeap.CurrentRealm.ThrowTypeError.PreventExtensions;
  for I := 0 to FHeap.CurrentRealm.ThrowTypeError.Properties.Count - 1 do
  begin
    P := FHeap.CurrentRealm.ThrowTypeError.Properties.PropAt(I);
    P.Configurable := False;
    if P.Kind = jpkData then
      P.Writable := False;
  end;
  Result := FHeap.CurrentRealm.ThrowTypeError;
end;

// Legacy caller/arguments применяются только к обычным non-strict script-
// функциям (не strict/arrow/method/class/generator/async/eval).
// EN: Legacy caller/arguments apply only to ordinary non-strict script
// functions (not strict/arrow/method/class/generator/async/eval).
function TJSVM.IsLegacyOrdinaryFunction(AFunction: TJSFunction): Boolean;
var
  Proto: TJSFunctionProto;
begin
  Result := False;
  if AFunction = nil then
    Exit;
  if AFunction.FunctionKind <> jfkScript then
    Exit;
  if AFunction.StrictMode or AFunction.IsArrow or AFunction.IsMethod or
    AFunction.IsClassConstructor or (AFunction.HomeObject <> nil) then
    Exit;
  if not (AFunction.Proto is TJSFunctionProto) then
    Exit;
  Proto := TJSFunctionProto(AFunction.Proto);
  if Proto.IsStrict or Proto.IsGenerator or Proto.IsAsync or
    Proto.IsClassConstructor or Proto.IsEval then
    Exit;
  Result := True;
end;

// Создаёт per-realm getter-функции legacy caller/arguments один раз.
// EN: Lazily creates per-realm legacy caller/arguments getter functions.
procedure TJSVM.EnsureLegacyGetters(ARealm: TJSRealm);
var
  OldRealm: TJSRealm;
begin
  if (ARealm = nil) or
    ((ARealm.LegacyCallerGetter <> nil) and
     (ARealm.LegacyArgumentsGetter <> nil)) then
    Exit;
  OldRealm := FHeap.CurrentRealm;
  FHeap.CurrentRealm := ARealm;
  try
    if ARealm.LegacyCallerGetter = nil then
      ARealm.LegacyCallerGetter := FHeap.NewNativeFunction('get caller', 0,
        @LegacyCallerGetter, nil);
    if ARealm.LegacyArgumentsGetter = nil then
      ARealm.LegacyArgumentsGetter := FHeap.NewNativeFunction('get arguments', 0,
        @LegacyArgumentsGetter, nil);
  finally
    FHeap.CurrentRealm := OldRealm;
  end;
end;

// Ищет верхний активный кадр реального вызова AFunction, пропуская eval-
// кадры (у них FunctionValue указывает на лексическую функцию).
// EN: Finds the topmost active real call frame of AFunction, skipping eval
// frames (their FunctionValue points to the lexical function).
function TJSVM.FindActiveFunctionFrameIndex(AFunction: TJSFunction): Integer;
var
  I: Integer;
  F: TJSFrame;
begin
  Result := -1;
  for I := FFrames.Count - 1 downto 0 do
  begin
    F := FFrames.FrameAt(I);
    if F.FunctionValue <> AFunction then
      Continue;
    if (F.Proto <> nil) and (F.Proto is TJSFunctionProto) and
      TJSFunctionProto(F.Proto).IsEval then
      Continue;
    Exit(I);
  end;
end;

// Вычисляет legacy fn.caller по стеку кадров: вызывающая функция кадра ниже
// активного вызова, но только если она сама является legacy-функцией.
// Вызовы через native boundary (map/apply/bind/async/generator/host) дают null.
// EN: Computes legacy fn.caller from the frame stack: the caller function of
// the frame below the active call, only if it is itself a legacy function.
// Calls through a native boundary (map/apply/bind/async/generator/host) yield null.
function TJSVM.LegacyCallerValue(AFunction: TJSFunction): TJSValue;
var
  I: Integer;
  Caller: TJSFunction;
begin
  Result := FHeap.Null;
  I := FindActiveFunctionFrameIndex(AFunction);
  if I < 0 then
    Exit;
  Caller := FFrames.FrameAt(I).CallerFunction;
  if (Caller <> nil) and IsLegacyOrdinaryFunction(Caller) then
    Result := Caller;
end;

// Legacy fn.arguments: активный arguments-объект кадра, если он уже создан
// в собственном окружении вызова; вне вызова или без материализации — null.
// EN: Legacy fn.arguments: the frame's active arguments object if already
// created in the call's own environment; null outside a call or if unmaterialized.
function TJSVM.LegacyArgumentsValue(AFunction: TJSFunction): TJSValue;
var
  I: Integer;
  F: TJSFrame;
begin
  Result := FHeap.Null;
  I := FindActiveFunctionFrameIndex(AFunction);
  if I < 0 then
    Exit;
  F := FFrames.FrameAt(I);
  // Slot-функции не имеют собственного declarative env; не читаем arguments
  // из внешнего замыкания.
  // EN: Slot functions have no own declarative env; do not read arguments
  // from the outer closure.
  if (F.Proto is TJSFunctionProto) and
    TJSFunctionProto(F.Proto).UseLocalSlots and
    (not TJSFunctionProto(F.Proto).HasLocalEnv) then
    Exit;
  if (F.Env <> nil) and F.Env.HasOwnBinding('arguments') then
  begin
    try
      Result := F.Env.GetBindingValue('arguments', False);
    except
      on EJSThrow do
        Result := FHeap.Null;
    end;
    if Result = nil then
      Result := FHeap.Null;
  end;
end;

// Вешает на legacy-функцию собственные non-enumerable/non-configurable
// accessors caller/arguments; setter — канонический %ThrowTypeError%.
// EN: Defines own non-enumerable/non-configurable caller/arguments accessors
// on a legacy function; the setter is the canonical %ThrowTypeError%.
procedure TJSVM.AttachLegacyFunctionProperties(AFunction: TJSFunction);
var
  Realm: TJSRealm;
  Setter: TJSValue;
begin
  if not IsLegacyOrdinaryFunction(AFunction) then
    Exit;
  Realm := AFunction.Realm;
  if Realm = nil then
    Realm := FHeap.CurrentRealm;
  if Realm = nil then
    Exit;
  EnsureLegacyGetters(Realm);
  Setter := Realm.ThrowTypeError;
  if Setter = nil then
    Setter := GetThrowTypeError;
  AFunction.DefineAccessorProperty('caller', Realm.LegacyCallerGetter, Setter,
    False, False);
  AFunction.DefineAccessorProperty('arguments', Realm.LegacyArgumentsGetter,
    Setter, False, False);
end;

function TJSVM.LegacyCallerGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis is TJSFunction) and
    IsLegacyOrdinaryFunction(TJSFunction(AThis)) then
    Result := LegacyCallerValue(TJSFunction(AThis))
  else
    raise EJSThrow.Create('TypeError: restricted function property', nil, 0, 0);
end;

function TJSVM.LegacyArgumentsGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis is TJSFunction) and
    IsLegacyOrdinaryFunction(TJSFunction(AThis)) then
    Result := LegacyArgumentsValue(TJSFunction(AThis))
  else
    raise EJSThrow.Create('TypeError: restricted function property', nil, 0, 0);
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
  Unmapped: Boolean;
begin
  MappedCount := AArgs.Count;
  if MappedCount > AProto.ParamNames.Count then
    MappedCount := AProto.ParamNames.Count;
  Unmapped := AFunction.StrictMode or AProto.HasComplexParams;
  if Unmapped then
    MappedCount := 0;
  Args := TJSArguments.Create(FHeap, FHeap.ObjectPrototype, AEnv, AProto,
    MappedCount);
  FHeap.Register(Args);
  for I := 0 to AArgs.Count - 1 do
    Args.Put(IntToStr(I), AArgs.ValueAt(I), False);
  Args.SetLengthValue(FHeap.NewNumber(AArgs.Count));
  if Unmapped then
  begin
    // Unmapped arguments (strict или non-simple параметры) используют
    // канонический %ThrowTypeError% как callee accessor.
    // EN: Unmapped arguments (strict or non-simple parameters) use the
    // canonical %ThrowTypeError% as the callee accessor.
    Getter := GetThrowTypeError;
    Args.DefineAccessorProperty('callee', Getter, Getter, False, False);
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

// Разворачивает iterable в список аргументов для call spread; встроенный
// fast path для настоящего Array с неизменённым @@iterator сохраняет
// порядок/значения, остальные значения идут через iterator protocol.
// EN: Expands an iterable into the argument list for call spread; the built-in
// fast path for a real Array with an unmodified @@iterator preserves
// order/values, other values go through the iterator protocol.
procedure TJSVM.ExpandArgs(const AValue: TJSValue; AArgs: TJSValueList);
var
  I: Integer;
  M, Item, Iter: TJSValue;
  Done: Boolean;
begin
  if (AValue is TJSArray) and TJSObject(AValue).IsArrayObject then
  begin
    M := TJSObject(AValue).Get(FHeap.SymbolIterator.StringValue);
    if (M is TJSFunction) and (FHeap.ArrayIteratorFunction <> nil) and
      (M = FHeap.ArrayIteratorFunction) then
    begin
      for I := 0 to Integer(TJSArray(AValue).LengthValue) - 1 do
        if TJSArray(AValue).HasProperty(IntToStr(I)) then
          AArgs.AddValue(TJSArray(AValue).Get(IntToStr(I)))
        else
          AArgs.AddValue(FHeap.Undefined);
      Exit;
    end;
  end;
  Iter := Self.GetIterator(AValue);
  while True do
  begin
    Item := Self.IteratorStep(Iter, Done);
    if Done then
      Break;
    AArgs.AddValue(Item);
  end;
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
  Env := SetupFunctionEnv(AFunction, AArgs, CalleeEnv);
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
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue)
      else if ThisValue.IsSymbol then
        ThisValue := FHeap.NewSymbolObject(ThisValue)
      else if ThisValue.IsBigInt then
        ThisValue := FHeap.NewBigIntObject(ThisValue.StringValue);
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
  const ANewTarget: TJSValue; ACaller: TJSFunction): TJSValue;
var
  OldRealm, CalleeRealm, SavedCallerRealm: TJSRealm;
begin
  OldRealm := FHeap.CurrentRealm;
  // Proxy/bound [[Call]]/[[Construct]] сами не меняют realm: их внутренние
  // операции (например, создание arguments-массива для trap) выполняются в
  // realm текущего execution context, а target/trap переключают realm при
  // собственном вызове.
  // EN: Proxy/bound [[Call]]/[[Construct]] do not switch realm by themselves:
  // their internal operations (e.g. creating the trap arguments array) run in
  // the current execution context realm; target/trap switch on their own call.
  if (AFunction.FunctionKind <> jfkBound) and
    ((AFunction.Flags and jofIsProxy) = 0) then
  begin
    CalleeRealm := AFunction.GetFunctionRealm;
    if CalleeRealm = nil then
      CalleeRealm := OldRealm;
    if CalleeRealm <> nil then
      FHeap.CurrentRealm := CalleeRealm;
  end;
  SavedCallerRealm := FCurrentCallerRealm;
  FCurrentCallerRealm := OldRealm;
  try
    try
      FDerivedReturnInvalidFlag := False;
      Result := CallFunctionBody(AFunction, AThis, AArgs, AConstructing,
        ANewTarget, ACaller);
    except
      on E: EJSThrow do
      begin
        // Ошибка без готового Value получает Error-объект realm вызываемой
        // функции, пока CurrentRealm ещё не восстановлен.
        // EN: An error without a prepared Value gets an Error object of the
        // callee realm while CurrentRealm has not been restored yet.
        if E.Value = nil then
          E.Value := ErrorValueForMessage(E.Message);
        raise;
      end;
    end;
  finally
    FCurrentCallerRealm := SavedCallerRealm;
    FHeap.CurrentRealm := OldRealm;
  end;
end;

function TJSVM.CallFunctionBody(AFunction: TJSFunction; const AThis: TJSValue;
  AArgs: TJSValueList; AConstructing: Boolean;
  const ANewTarget: TJSValue; ACaller: TJSFunction): TJSValue;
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
  // Native-вызовы (Array.prototype.toString, asyncDispose, getters и т.п.)
  // могут передать AArgs=nil; весь VM-контракт ожидает пустой список, а не nil.
  // EN: Native callers may pass AArgs=nil; the VM contract expects an empty list.
  if AArgs = nil then
    AArgs := FEmptyArgs;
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
      AArgs, True, EffectiveNewTarget, ACaller);
    // Default derived constructor использует this, возвращённый super():
    // поля/brand инициализируются на нём, а не на исходном this.
    // EN: The default derived constructor uses the this returned by super():
    // fields/brand are initialized on it, not on the original this.
    if Result.IsObject then
      ThisValue := Result
    else
      ThisValue := AThis;
    RunFieldInitializer(AFunction, ThisValue);
    Result := ThisValue;
    Exit;
  end;
  if AConstructing and (not AFunction.IsDerivedConstructor) then
    RunFieldInitializer(AFunction, AThis);
  if AFunction.FunctionKind in [jfkNative, jfkBound] then
  begin
    // Вложенный native/bound call (например, из executor другого
    // конструктора) не должен наследовать внешние NativeConstructing/
    // NativeNewTarget: иначе new SuppressedError() внутри executor-а Promise
    // увидит newTarget=Promise. При AConstructing=True устанавливаем
    // newTarget как раньше; finally восстанавливает оба поля в обоих случаях.
    // EN: A nested native/bound call (e.g. from another constructor's
    // executor) must not inherit the outer NativeConstructing/NativeNewTarget:
    // otherwise new SuppressedError() inside a Promise executor sees
    // newTarget=Promise. With AConstructing=True newTarget is set as before;
    // finally restores both fields in either case.
    OldConstructing := FHeap.NativeConstructing;
    OldNewTarget := FHeap.NativeNewTarget;
    if AConstructing then
    begin
      FHeap.NativeConstructing := True;
      if ANewTarget <> nil then
        FHeap.NativeNewTarget := ANewTarget
      else
        FHeap.NativeNewTarget := AFunction;
    end
    else
    begin
      FHeap.NativeConstructing := False;
      FHeap.NativeNewTarget := nil;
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
  Env := SetupFunctionEnv(AFunction, AArgs, CalleeEnv);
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
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue)
      else if ThisValue.IsSymbol then
        ThisValue := FHeap.NewSymbolObject(ThisValue)
      else if ThisValue.IsBigInt then
        ThisValue := FHeap.NewBigIntObject(ThisValue.StringValue);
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
    AArgs, CalleeEnv, ThisBox, ACaller);
  if FDerivedReturnInvalidFlag then
  begin
    FDerivedReturnInvalidFlag := False;
    raise EJSThrow.Create('TypeError: derived constructor returned non-object',
      ErrorValueForRealm(FCurrentCallerRealm,
        'TypeError: derived constructor returned non-object'), 0, 0);
  end;
end;

// new: создаёт объект с prototype функции и вызывает функцию как конструктор;
// bound делегирует конструктору цели.
// EN: new: creates object with function prototype and calls function as constructor; bound delegates
// EN: to target constructor.
function TJSVM.ConstructFunction(AFunction: TJSFunction;
  AArgs: TJSValueList; const ANewTarget: TJSValue;
  ACaller: TJSFunction): TJSValue;
var
  ProtoObj: TJSObject;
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
  // Proxy function сам делегирует [[Construct]] цели с newTarget; не читаем
  // newTarget.prototype предварительно, иначе observable Get дублируется.
  // EN: A proxy function delegates [[Construct]] to its target with newTarget;
  // do not pre-read newTarget.prototype or the observable Get is duplicated.
  if AFunction.DeferPrototypeLookup or
    ((AFunction.Flags and jofIsProxy) <> 0) then
  begin
    // Встроенный конструктор проверит аргументы и создаст объект сам.
    // EN: The built-in constructor validates arguments and creates the object.
    Obj := nil;
    R := CallFunction(AFunction, FHeap.Undefined, AArgs, True, NT, ACaller);
    // Встроенный конструктор мог сам читать newTarget.prototype (например
    // Promise), поэтому дополнительный Get здесь не делаем — только
    // валидацию realm/revoked proxy по спеке GetFunctionRealm.
    // EN: The built-in constructor may read newTarget.prototype itself (e.g.
    // Promise), so no extra Get here — only realm/revoked-proxy validation per
    // GetFunctionRealm.
    if NT <> nil then
      NT.CheckFunctionRealm;
  end
  else
  begin
    ProtoObj := FHeap.GetPrototypeFromConstructor(NT, FHeap.ObjectPrototype);
    Obj := FHeap.NewObject(ProtoObj);
    R := CallFunction(AFunction, Obj, AArgs, True, NT, ACaller);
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
  if (FHeap.CurrentRealm <> nil) and
    (FHeap.CurrentRealm.SuppressedErrorCtor <> nil) then
    Ctor := FHeap.CurrentRealm.SuppressedErrorCtor
  else if FHeap.Global <> nil then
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
  AsyncHost.AsyncSettle(State.ResultPromise, FHeap.Undefined, False);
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
  if not State.HasPending then
    AsyncHost.AsyncSettle(State.ResultPromise, Value, True)
  else if State.PendingError <> nil then
    AsyncHost.AsyncSettle(State.ResultPromise,
      MakeSuppressedError(Value, State.PendingError), True)
  else
    AsyncHost.AsyncSettle(State.ResultPromise,
      MakeSuppressedError(Value, FHeap.Undefined), True);
  Result := FHeap.Undefined;
end;

function TJSVM.GetIteratorValue(const AValue: TJSValue): TJSValue;
begin
  Result := GetIterator(AValue);
end;

function TJSVM.GetValueProperty(const AValue: TJSValue;
  const AName: UnicodeString): TJSValue;
begin
  Result := GetPropertyValue(AValue, AName);
end;

function TJSVM.GetAsyncIteratorValue(const AValue: TJSValue): TJSValue;
begin
  Result := GetAsyncIterator(AValue);
end;

function TJSVM.GetAsyncIteratorPrototype: TJSObject;
begin
  EnsureAsyncGeneratorPrototype;
  Result := FHeap.CurrentRealm.AsyncIteratorPrototype;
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
  Rec: TJSIteratorRecord;
  IterObj, M, R: TJSValue;
  Args: TJSValueList;
begin
  Result := FHeap.Undefined;
  if AIterator is TJSIteratorRecord then
  begin
    Rec := TJSIteratorRecord(AIterator);
    if Rec.Done then
      Exit;
    Rec.Done := True;
    IterObj := Rec.Iter;
  end
  else
  begin
    Rec := nil;
    IterObj := AIterator;
  end;
  if (IterObj = nil) or (not IterObj.IsObject) then
    Exit;
  M := TJSObject(IterObj).Get('return');
  if M.IsUndefined or M.IsNull then
    Exit;
  if not (M is TJSFunction) then
    ThrowError('TypeError: iterator.return is not a function', 0, 0);
  Args := TJSValueList.Create;
  try
    R := CallFunction(TJSFunction(M), IterObj, Args, False);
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
    begin
      Result := AFrame.Proto.PrivateTargets.NameAt(I);
      // Target mapping хранит имя скрытой lexical-переменной; для debug-API
      // возвращаем её runtime-значение (фактический storage-ключ).
      // EN: Target mapping stores the hidden lexical variable name; the debug
      // API returns its runtime value (the actual storage key).
      if (Result <> '') and (AFrame.Env <> nil) then
        try
          Result := AFrame.Env.GetBindingValue(Result, False).StringValue;
        except
          on EJSThrow do
            Result := '';
        end;
      Exit;
    end;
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
  AllowedNewTarget: Boolean;
begin
  C := AProto.Chunk.Constants.ConstantAt(AConstIndex);
  if C.Kind <> ckFunction then
    raise EJSInternalError.Create('invalid closure constant');
  Fn := TJSFunction.CreateScript(FHeap, FHeap.FunctionPrototype,
    C.FunctionProto, AEnv, C.FunctionProto.IsStrict,
    C.FunctionProto.IsArrow, C.FunctionProto.IsMethod);
  try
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
    Fn.Prototype := FHeap.CurrentRealm.AsyncGeneratorFunctionPrototype;
    if Fn.GetOwnProperty('prototype') = nil then
    begin
      // Generator/async-generator methods тоже имеют собственный prototype
      // (writable, non-enumerable, non-configurable) с [[Prototype]]
      // %AsyncGeneratorPrototype%.
      // EN: Generator/async-generator methods also have an own prototype
      // (writable, non-enumerable, non-configurable) whose [[Prototype]] is
      // %AsyncGeneratorPrototype%.
      V := FHeap.NewObject(FHeap.CurrentRealm.AsyncGeneratorPrototype);
      Fn.DefineDataProperty('prototype', V, True, False, False);
    end
    else
    begin
      V := Fn.Get('prototype');
      if V is TJSObject then
        TJSObject(V).Prototype := FHeap.CurrentRealm.AsyncGeneratorPrototype;
    end;
  end
  else if C.FunctionProto.IsGenerator then
  begin
    Fn.IsConstructor := False;
    Self.EnsureGeneratorPrototype;
    Fn.Prototype := FHeap.CurrentRealm.GeneratorFunctionPrototype;
    if Fn.GetOwnProperty('prototype') = nil then
    begin
      V := FHeap.NewObject(FHeap.CurrentRealm.GeneratorPrototype);
      Fn.DefineDataProperty('prototype', V, True, False, False);
    end
    else
    begin
      V := Fn.Get('prototype');
      if V is TJSObject then
        TJSObject(V).Prototype := FHeap.CurrentRealm.GeneratorPrototype;
    end;
  end
  else if C.FunctionProto.IsAsync then
  begin
    Self.EnsureAsyncFunctionPrototype;
    Fn.Prototype := FHeap.CurrentRealm.AsyncFunctionPrototype;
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
    // Стрелка наследует маркер direct-eval/arguments владельца: нужен
    // VM-детектору direct eval в хвостовой позиции/со spread.
    // EN: The arrow inherits the owner's direct-eval/arguments marker: needed
    // by the VM detector for direct eval in tail position / with spread.
    if (AFrame <> nil) and (AFrame.Proto <> nil) and
      AFrame.Proto.NeedsArguments and (Fn.Proto is TJSFunctionProto) then
      TJSFunctionProto(Fn.Proto).NeedsArguments := True;
    if (AFrame <> nil) and (AFrame.ThisBox <> nil) then
      Fn.ArrowThisBox := AFrame.ThisBox
    else
      Fn.ArrowThis := AThis;
    // new.target разрешён в стрелке, только если она лексически вложена в
    // non-arrow функцию или class field initializer. Для разрешённой стрелки
    // ArrowNewTarget всегда non-nil (Undefined, если new.target нет), поэтому
    // это же значение служит флагом для вложенных стрелок и eval.
    // EN: new.target is allowed in an arrow only when lexically nested in a
    // non-arrow function or class field initializer. For an allowed arrow
    // ArrowNewTarget is always non-nil (Undefined when no new.target), so the
    // same value doubles as the flag for nested arrows and eval.
    AllowedNewTarget := False;
    if AFrame <> nil then
    begin
      if AFrame.FunctionValue <> nil then
      begin
        if not AFrame.FunctionValue.IsArrow then
          AllowedNewTarget := True
        else
          AllowedNewTarget := AFrame.FunctionValue.ArrowNewTarget <> nil;
      end;
      if (AFrame.Proto <> nil) and AFrame.Proto.InClassFieldInitializer then
        AllowedNewTarget := True;
    end;
    if AllowedNewTarget then
    begin
      if AFrame.NewTarget <> nil then
        Fn.ArrowNewTarget := AFrame.NewTarget
      else
        Fn.ArrowNewTarget := FHeap.Undefined;
    end
    else
      Fn.ArrowNewTarget := nil;
  end;
  except
    Fn.Free;
    raise;
  end;
  FHeap.Register(Fn);
  Self.AttachLegacyFunctionProperties(Fn);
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

// Слабый per-chunk кэш разрешения имени для нединамических функций.
// Проверка начинается со StartEnv (который всегда жив в текущем кадре) и его
// EnvId/Version, поэтому освобождённые TargetEnv/Binding/GlobalProp не
// разыменовываются при промахе; для глобального свойства дополнительно
// сверяется ShapeVersion глобального объекта.
// EN: Weak per-chunk name-resolution cache for non-dynamic functions. The
// check starts with the live StartEnv and its EnvId/Version, so stale
// TargetEnv/Binding/GlobalProp pointers are never dereferenced on a miss; a
// global property additionally checks the global object's ShapeVersion.
function NameCacheTryGet(const AC: TJSConstant; AEnv: TJSEnv;
  out AValue: TJSValue): Boolean;
var
  E: TJSEnv;
  B: TJSBinding;
  Obj: TJSObject;
  P: TJSProperty;
begin
  Result := False;
  AValue := nil;
  if (AC = nil) or (AEnv = nil) then
    Exit;
  if (AC.NameCache.StartEnv <> Pointer(AEnv)) or
    (AC.NameCache.StartEnvId <> AEnv.EnvId) or
    (AC.NameCache.StartEnvVersion <> AEnv.Version) then
    Exit;
  if AC.NameCache.TargetEnv = nil then
    Exit;
  E := TJSEnv(AC.NameCache.TargetEnv);
  if (E.EnvId <> AC.NameCache.TargetEnvId) or
    (E.Version <> AC.NameCache.TargetVersion) then
    Exit;
  if AC.NameCache.IsGlobalObjProp then
  begin
    Obj := TJSObject(AC.NameCache.GlobalObj);
    if (Obj = nil) or (Obj <> E.BindingObject) or
      (Obj.ShapeVersion <> AC.NameCache.GlobalObjVersion) then
      Exit;
    P := TJSProperty(AC.NameCache.GlobalProp);
    if (P = nil) or (P.Kind <> jpkData) then
      Exit;
    AValue := P.Value;
    if AValue = nil then
      AValue := E.Heap.Undefined;
    Exit(True);
  end;
  B := TJSBinding(AC.NameCache.Binding);
  if (B = nil) or (B.AliasBinding <> nil) or (not B.Initialized) then
    Exit;
  AValue := B.Value;
  if AValue = nil then
    AValue := E.Heap.Undefined;
  Result := True;
end;

function NameCacheTrySet(const AC: TJSConstant; AEnv: TJSEnv;
  const AValue: TJSValue): Boolean;
var
  E: TJSEnv;
  B: TJSBinding;
  Obj: TJSObject;
  P: TJSProperty;
begin
  Result := False;
  if (AC = nil) or (AEnv = nil) then
    Exit;
  if (AC.NameCache.StartEnv <> Pointer(AEnv)) or
    (AC.NameCache.StartEnvId <> AEnv.EnvId) or
    (AC.NameCache.StartEnvVersion <> AEnv.Version) then
    Exit;
  if AC.NameCache.TargetEnv = nil then
    Exit;
  E := TJSEnv(AC.NameCache.TargetEnv);
  if (E.EnvId <> AC.NameCache.TargetEnvId) or
    (E.Version <> AC.NameCache.TargetVersion) then
    Exit;
  if AC.NameCache.IsGlobalObjProp then
  begin
    Obj := TJSObject(AC.NameCache.GlobalObj);
    if (Obj = nil) or (Obj <> E.BindingObject) or
      (Obj.ShapeVersion <> AC.NameCache.GlobalObjVersion) then
      Exit;
    P := TJSProperty(AC.NameCache.GlobalProp);
    if (P = nil) or (P.Kind <> jpkData) or (not P.Writable) then
      Exit;
    P.Value := AValue;
    Exit(True);
  end;
  B := TJSBinding(AC.NameCache.Binding);
  if (B = nil) or (B.AliasBinding <> nil) or (not B.Initialized) or
    (not B.Mutable) then
    Exit;
  B.Value := AValue;
  Result := True;
end;

procedure NameCacheRemember(const AC: TJSConstant; AEnv: TJSEnv);
var
  E: TJSEnv;
  B: TJSBinding;
  Obj: TJSObject;
  P: TJSProperty;
begin
  if (AC = nil) or (AEnv = nil) then
    Exit;
  E := AEnv.ResolveBindingEx(AC.NameId, B);
  if E = nil then
  begin
    AC.NameCache.StartEnv := nil;
    Exit;
  end;
  AC.NameCache.StartEnv := Pointer(AEnv);
  AC.NameCache.StartEnvId := AEnv.EnvId;
  AC.NameCache.StartEnvVersion := AEnv.Version;
  AC.NameCache.TargetEnv := Pointer(E);
  AC.NameCache.TargetEnvId := E.EnvId;
  AC.NameCache.TargetVersion := E.Version;
  if B <> nil then
  begin
    AC.NameCache.Binding := Pointer(B);
    AC.NameCache.IsGlobalObjProp := False;
    AC.NameCache.GlobalObj := nil;
    AC.NameCache.GlobalObjVersion := 0;
    AC.NameCache.GlobalProp := nil;
    Exit;
  end;
  if (E.Kind = jekGlobal) and (E.BindingObject <> nil) then
  begin
    Obj := E.BindingObject;
    P := Obj.GetOwnProperty(AC.Name);
    if (P <> nil) and (P.Kind = jpkData) then
    begin
      AC.NameCache.Binding := nil;
      AC.NameCache.IsGlobalObjProp := True;
      AC.NameCache.GlobalObj := Pointer(Obj);
      AC.NameCache.GlobalObjVersion := Obj.ShapeVersion;
      AC.NameCache.GlobalProp := Pointer(P);
      Exit;
    end;
  end;
  AC.NameCache.StartEnv := nil;
end;

function TJSVM.RunFrameCore(AFrame: TJSFrame;
  AStopAtGeneratorStart: Boolean): TJSValue;
var
  OldRealm: TJSRealm;
begin
  if AFrame.Realm = nil then
  begin
    if AFrame.FunctionValue <> nil then
      AFrame.Realm := AFrame.FunctionValue.GetFunctionRealm
    else
      AFrame.Realm := FHeap.GetEnvRealm(AFrame.Env);
    if AFrame.Realm = nil then
      AFrame.Realm := FHeap.CurrentRealm;
  end;
  OldRealm := FHeap.CurrentRealm;
  if AFrame.Realm <> nil then
    FHeap.CurrentRealm := AFrame.Realm;
  try
    Result := RunFrameCoreBody(AFrame, AStopAtGeneratorStart);
  finally
    FHeap.CurrentRealm := OldRealm;
  end;
end;

function TJSVM.RunFrameCoreBody(AFrame: TJSFrame;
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
  SetArgs: TJSValueList;
  NativeArgs: TJSValueList;
  NativeOldConstructing: Boolean;
  NativeOldNewTarget: TJSValue;
  NativeCallDone: Boolean;
  Fn: TJSFunction;
  B, B2: TJSBinding;
  E: TJSEnv;
  U: Cardinal;
  Obj: TJSValue;
  SourceObj: TJSObject;
  P: TJSProperty;
  Found: Boolean;
  Ok: Boolean;
  StrictOp: Boolean;
  Handled: Boolean;
  HasInstanceCustom: Boolean;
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
  HasPendingVal: TJSValue;
  HasPending: Boolean;
  UsingFlag: Boolean;
  KeyList: TJSStringList;
  KeyName: UnicodeString;
  OwnProp: TJSProperty;
  Excluded: Boolean;
  Target: Integer;
  PrevOp: TJSOPCode;
  Cache: TJSPropCacheEntry;
  O: TJSObject;
  SupEntry: TJSCleanupSuppression;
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

  // Peephole-слияние opLoadSlot2 + числовое сравнение + opJumpIfFalse:
  // читает слоты напрямую, вычисляет условие над Double и не трогает FStack.
  // При не-числах/NaN/отладчике возвращает False — вызывающий выполняет
  // обычный opLoadSlot2 и последующие опкоды.
  // EN: Peephole fusion of opLoadSlot2 + numeric comparison + opJumpIfFalse:
  // reads slots directly, computes the condition over Double without touching
  // FStack. Returns False for non-numbers/NaN/debugger so the caller runs the
  // regular opLoadSlot2 and following opcodes.
  function TryFusedSlotCompareJump(AOperand: Integer;
    out ANewPC: Integer): Boolean;
  var
    V1, V2: TJSValue;
    NextOp: TJSOPCode;
    N1, N2: Double;
    Condition: Boolean;
    JumpTarget: Integer;
  begin
    Result := False;
    ANewPC := 0;
    if (FDebugger <> nil) and FDebugger.Enabled then
      Exit;
    if (CodeMem = nil) or (NextPC + 2 * JSOpSize > CodeSize) then
      Exit;
    NextOp := TJSOPCode(CodeMem[NextPC]);
    if not (NextOp in [opLt, opLe, opGt, opGe, opStrictEq, opStrictNe]) then
      Exit;
    if TJSOPCode(CodeMem[NextPC + JSOpSize]) <> opJumpIfFalse then
      Exit;
    if AProto.HasLexicalSlots then
    begin
      V1 := SlotReadValue(AProto, Frame, AOperand and $FFFF, Line, Col);
      V2 := SlotReadValue(AProto, Frame,
        (Cardinal(AOperand) shr 16) and $FFFF, Line, Col);
    end
    else
    begin
      V1 := Frame.Slots.ValueAt(AOperand and $FFFF);
      if V1 = nil then
        V1 := FHeap.Undefined;
      V2 := Frame.Slots.ValueAt((Cardinal(AOperand) shr 16) and $FFFF);
      if V2 = nil then
        V2 := FHeap.Undefined;
    end;
    if (V1.Kind <> jvkNumber) or (V2.Kind <> jvkNumber) then
      Exit;
    N1 := V1.NumberValue;
    N2 := V2.NumberValue;
    if IsNaN(N1) or IsNaN(N2) then
      Exit;
    Condition := False;
    case NextOp of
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
        PtrUInt(NextPC + JSOpSize + 1))^;
      if JumpTarget <= PC then
        MaybeCollect;
      ANewPC := JumpTarget;
    end
    else
      ANewPC := NextPC + 2 * JSOpSize;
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
            Frame.AsyncYieldStarAwaitReturnValue := False;
            Frame.AsyncYieldStarAwaitInnerValue := False;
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
  PrevOp := opNop;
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
            if (NextPC < CodeSize) and
              (TJSOPCode(CodeMem[NextPC]) = opPop) and
              (Frame.FunctionValue <> nil) and
              (Frame.FunctionValue.HomeObject <> nil) then
              Frame.SuperKeyPending := True;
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
                ArrayCreateData(Rest, Rest.LengthValue,
                  Frame.Arguments.ValueAt(J));
            Push(Rest);
          end;
        opLoadSuperProp:
          begin
            if (Frame.FunctionValue = nil) or
              (Frame.FunctionValue.HomeObject = nil) then
              ThrowError('ReferenceError: invalid super reference', Line, Col);
            if (Frame.ThisBox <> nil) and Frame.ThisBox.Uninitialized then
              ThrowError('ReferenceError: this is not initialized', Line, Col);
            if Frame.FunctionValue.HomeObject.Prototype = nil then
              ThrowError('TypeError: super base is not object-coercible', Line, Col);
            Push(Frame.FunctionValue.HomeObject.Prototype.GetWithReceiver(
              AProto.Chunk.Constants.ConstantAt(A).Name, ThisVal));
          end;
        opLoadSuperPropDyn:
          begin
            KeyValue := Pop;
            if (Frame.FunctionValue = nil) or
              (Frame.FunctionValue.HomeObject = nil) then
              ThrowError('ReferenceError: invalid super reference', Line, Col);
            if (Frame.ThisBox <> nil) and Frame.ThisBox.Uninitialized then
              ThrowError('ReferenceError: this is not initialized', Line, Col);
            SourceObj := nil;
            Ok := False;
            if Frame.SuperRefs <> nil then
            begin
              if Frame.SuperRefs.FindEntry(KeyValue) <> nil then
              begin
                if PrevOp = opDup then
                begin
                  // compound/update: base остаётся сохранённым для Put.
                  Obj := Frame.SuperRefs.FindEntry(KeyValue).BaseValue;
                  if (Obj <> nil) and Obj.IsObject then
                    SourceObj := TJSObject(Obj);
                  Ok := True;
                end
                else if Frame.SuperRefs.TakeBase(KeyValue, Obj) then
                begin
                  if (Obj <> nil) and Obj.IsObject then
                    SourceObj := TJSObject(Obj);
                  Ok := True;
                end;
              end;
            end;
            if Ok then
            begin
              if SourceObj = nil then
                ThrowError('TypeError: super base is not object-coercible',
                  Line, Col);
            end
            else
            begin
              SourceObj := Frame.FunctionValue.HomeObject.Prototype;
              if SourceObj = nil then
                ThrowError('TypeError: super base is not object-coercible',
                  Line, Col);
              if (PrevOp = opDup) and (FStack.Length > 0) and
                (FStack.LastValue = KeyValue) then
              begin
                // compound/update без opDestructToPropertyKey: ключ
                // конвертируется один раз, base фиксируется здесь.
                // EN: Compound/update without opDestructToPropertyKey: key is
                // converted once and base is frozen here.
                if KeyValue.IsObject then
                begin
                  Key := KeyValue.PropertyKey;
                  V3 := FHeap.NewString(Key);
                  FStack.SetValueAt(FStack.Length - 1, V3);
                  KeyValue := V3;
                end;
                if Frame.SuperRefs = nil then
                  Frame.SuperRefs := TJSSuperRefList.Create;
                Frame.SuperRefs.AddEntry(KeyValue, SourceObj);
              end;
            end;
            Key := KeyValue.PropertyKey;
            Push(SourceObj.GetWithReceiver(Key, ThisVal));
          end;
        opPutSuperProp, opPutSuperPropStrict:
          begin
            StrictOp := (Op = opPutSuperPropStrict) or AProto.IsStrict;
            V := Pop;
            if (Frame.FunctionValue = nil) or
              (Frame.FunctionValue.HomeObject = nil) then
              ThrowError('ReferenceError: invalid super reference', Line, Col);
            if (Frame.ThisBox <> nil) and Frame.ThisBox.Uninitialized then
              ThrowError('ReferenceError: this is not initialized', Line, Col);
            if Frame.FunctionValue.HomeObject.Prototype = nil then
              ThrowError('TypeError: super base is not object-coercible', Line, Col);
            Frame.FunctionValue.HomeObject.Prototype.SetWithReceiver(
              AProto.Chunk.Constants.ConstantAt(A).Name, V, ThisVal,
              StrictOp);
            Push(V);
          end;
        opPutSuperPropDyn, opPutSuperPropDynStrict:
          begin
            StrictOp := (Op = opPutSuperPropDynStrict) or AProto.IsStrict;
            V := Pop;
            KeyValue := Pop;
            if (Frame.FunctionValue = nil) or
              (Frame.FunctionValue.HomeObject = nil) then
              ThrowError('ReferenceError: invalid super reference', Line, Col);
            if (Frame.ThisBox <> nil) and Frame.ThisBox.Uninitialized then
              ThrowError('ReferenceError: this is not initialized', Line, Col);
            SourceObj := nil;
            Ok := False;
            if (Frame.SuperRefs <> nil) and
              Frame.SuperRefs.TakeBase(KeyValue, Obj) then
            begin
              if (Obj <> nil) and Obj.IsObject then
                SourceObj := TJSObject(Obj);
              Ok := True;
            end;
            if Ok then
            begin
              if SourceObj = nil then
                ThrowError('TypeError: super base is not object-coercible',
                  Line, Col);
            end
            else
            begin
              SourceObj := Frame.FunctionValue.HomeObject.Prototype;
              if SourceObj = nil then
                ThrowError('TypeError: super base is not object-coercible',
                  Line, Col);
            end;
            Key := KeyValue.PropertyKey;
            SourceObj.SetWithReceiver(Key, V, ThisVal, StrictOp);
            Push(V);
          end;
        opThrowSuperDelete:
          begin
            if (Frame.ThisBox <> nil) and Frame.ThisBox.Uninitialized then
              ThrowError('ReferenceError: this is not initialized', Line, Col);
            ThrowError('ReferenceError: super property cannot be deleted', Line, Col);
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
        opLoadName, opLoadNameStrict:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            StrictOp := (Op = opLoadNameStrict) or AProto.IsStrict;
            if (not AProto.HasDynamicScope) and
              NameCacheTryGet(C, Env, V) then
              Push(V)
            else
            begin
              V := Env.GetBindingValueId(C.NameId, StrictOp);
              if not AProto.HasDynamicScope then
                NameCacheRemember(C, Env);
              Push(V);
            end;
          end;
        opStoreName, opStoreNameStrict:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            StrictOp := (Op = opStoreNameStrict) or AProto.IsStrict;
            V := Pop;
            Ok := False;
            if (V is TJSFunction) and (PrevOp = opNewClosure) and
              (FCurrentEvalFnNames <> nil) and
              FCurrentEvalFnNames.HasName(C.Name) then
            begin
              B := nil;
              E := Env.ResolveBindingEx(C.NameId, B);
              if (E <> nil) and (E.Kind = jekGlobal) and (B = nil) then
              begin
                // CreateGlobalFunctionBinding: для отсутствующего или
                // configurable свойства выставляем W/E/C=true.
                // EN: CreateGlobalFunctionBinding: for a missing or configurable
                // property set W/E/C=true.
                P := E.BindingObject.GetOwnProperty(C.Name);
                if (P = nil) or P.Configurable then
                begin
                  if not E.BindingObject.DefineDataProperty(C.Name, V,
                    True, True, not FScriptEvalGoal) then
                    ThrowError('TypeError: cannot define global function ''' +
                      AnsiString(C.Name) + '''', Line, Col);
                end
                else
                  E.SetMutableBindingId(C.NameId, V, StrictOp);
                Push(V);
                Ok := True;
              end;
            end;
            if not Ok then
            begin
              if (FAnnexBSkipNames <> nil) and
                FAnnexBSkipNames.HasName(C.Name) and
                (PrevOp = opNewClosure) then
              begin
                // Пропускаем prologue-hoist отклонённой Annex B функции, если
                // имя не разрешается в уже инициализированный binding (например,
                // block-scoped function внутри блока остаётся инициализированным).
                // EN: Skip the prologue hoist of a rejected Annex B function when
                // the name does not resolve to an already initialized binding (a
                // block-scoped function inside its block stays initialized).
                B := nil;
                E := Env.ResolveBindingEx(C.NameId, B);
                if (E <> nil) and (B <> nil) and B.Initialized then
                  Env.SetMutableBindingId(C.NameId, V, StrictOp);
                Push(V);
              end
              else
              begin
                Ok := (not AProto.HasDynamicScope) and
                  NameCacheTrySet(C, Env, V);
                if not Ok then
                begin
                  Env.SetMutableBindingId(C.NameId, V, StrictOp);
                  if not AProto.HasDynamicScope then
                    NameCacheRemember(C, Env);
                end;
                Push(V);
              end;
            end;
          end;
        opLoadSlot:
          begin
            if AProto.HasLexicalSlots then
              Push(SlotReadValue(AProto, Frame, A, Line, Col))
            else
            begin
              V := Frame.Slots.ValueAt(A);
              if V = nil then
                Push(FHeap.Undefined)
              else
                Push(V);
            end;
          end;
        opStoreSlot:
          begin
            V := Pop;
            if AProto.HasLexicalSlots then
              SlotWriteValue(AProto, Frame, A, Line, Col, V)
            else
              Frame.Slots.SetValueAt(A, V);
            Push(V);
          end;
        opLoadSlot2:
          begin
            if TryFusedSlotCompareJump(A, Target) then
            begin
              PC := Target;
              Continue;
            end;
            if AProto.HasLexicalSlots then
            begin
              V := SlotReadValue(AProto, Frame, A and $FFFF, Line, Col);
              V2 := SlotReadValue(AProto, Frame,
                (Cardinal(A) shr 16) and $FFFF, Line, Col);
            end
            else
            begin
              V := Frame.Slots.ValueAt(A and $FFFF);
              if V = nil then
                V := FHeap.Undefined;
              V2 := Frame.Slots.ValueAt((Cardinal(A) shr 16) and $FFFF);
              if V2 = nil then
                V2 := FHeap.Undefined;
            end;
            Push(V);
            Push(V2);
          end;
        opStoreSlotPop:
          begin
            V := Pop;
            if AProto.HasLexicalSlots then
              SlotWriteValue(AProto, Frame, A, Line, Col, V)
            else
              Frame.Slots.SetValueAt(A, V);
          end;
        opStoreSlotConstPop:
          begin
            C := AProto.Chunk.Constants.ConstantAt((Cardinal(A) shr 16) and $FFFF);
            if AProto.HasLexicalSlots then
              SlotWriteValue(AProto, Frame, A and $FFFF, Line, Col, C.Value)
            else
              Frame.Slots.SetValueAt(A and $FFFF, C.Value);
          end;
        opStoreSlotCompletion:
          begin
            V := Pop;
            if AProto.HasLexicalSlots then
              SlotWriteValue(AProto, Frame, A, Line, Col, V)
            else
              Frame.Slots.SetValueAt(A, V);
            Frame.Completion := V;
            Frame.CompletionCurrent := True;
          end;
        opInitializeSlot:
          begin
            V := Pop;
            SlotInitializeValue(AProto, Frame, A, V);
          end;
        opResetSlot:
          begin
            if (Frame.Slots <> nil) and (A >= 0) and (A < Frame.Slots.Count) then
              Frame.Slots.SetValueAt(A, nil);
          end;
        opAddSlot:
          begin
            V := Pop;
            if AProto.HasLexicalSlots then
              V2 := SlotReadValue(AProto, Frame, A, Line, Col)
            else
            begin
              V2 := Frame.Slots.ValueAt(A);
              if V2 = nil then
                V2 := FHeap.Undefined;
            end;
            if (V2.Kind = jvkNumber) and (V.Kind = jvkNumber) then
              Push(FHeap.NewNumber(V2.NumberValue + V.NumberValue))
            else
              Push(AddValues(V, V2));
          end;
        opAddSlot2:
          begin
            if AProto.HasLexicalSlots then
            begin
              V := SlotReadValue(AProto, Frame, A and $FFFF, Line, Col);
              V2 := SlotReadValue(AProto, Frame,
                (Cardinal(A) shr 16) and $FFFF, Line, Col);
            end
            else
            begin
              V := Frame.Slots.ValueAt(A and $FFFF);
              if V = nil then
                V := FHeap.Undefined;
              V2 := Frame.Slots.ValueAt((Cardinal(A) shr 16) and $FFFF);
              if V2 = nil then
                V2 := FHeap.Undefined;
            end;
            if (V2.Kind = jvkNumber) and (V.Kind = jvkNumber) then
              Push(FHeap.NewNumber(V2.NumberValue + V.NumberValue))
            else
              Push(AddValues(V, V2));
          end;
        opResolveRefName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            E := Env.ResolveBindingEx(C.NameId, B);
            if E = nil then
              // Неразрешённое имя: запоминаем глобальное окружение цепочки,
              // чтобы после lazy-разрешения перевести Reference на него.
              // EN: Unresolved name: remember the chain's global environment so
              // the Reference can be retargeted after lazy resolution.
              V := TJSNameReference.Create(FHeap, FHeap.ObjectPrototype, nil,
                nil, 0, C.NameId, C.Name, Env.FindGlobalEnv)
            else
              V := TJSNameReference.Create(FHeap, FHeap.ObjectPrototype, E, B,
                E.Version, C.NameId, C.Name, E.FindGlobalEnv);
            FHeap.Register(V);
            Push(V);
          end;
        opGetRefValue, opGetRefValueStrict:
          begin
            StrictOp := (Op = opGetRefValueStrict) or AProto.IsStrict;
            V := Peek(0);
            if not (V is TJSNameReference) then
              ThrowError('internal: expected name reference', Line, Col);
            if TJSNameReference(V).RefEnv = nil then
            begin
              // Чтение неразрешённого идентификатора — единственная точка,
              // где вызывается host-хук. При успехе значение уже
              // материализовано в глобальном объекте; обновляем Reference,
              // чтобы последующая запись/инкремент шли в свойство.
              // EN: Reading an unresolved identifier is the only point where
              // the host hook runs. On success the value is already
              // materialized on the global object; retarget the Reference so
              // subsequent writes/increments hit the property.
              if FHeap.TryResolveUnknownIdentifier(
                TJSNameReference(V).RefName, V2) then
              begin
                TJSNameReference(V).RefEnv :=
                  TJSNameReference(V).RefGlobalEnv;
                TJSNameReference(V).RefBinding := nil;
                if TJSNameReference(V).RefEnv <> nil then
                  TJSNameReference(V).RefVersion :=
                    TJSNameReference(V).RefEnv.Version;
                Push(V2);
              end
              else
                ThrowError('ReferenceError: ' + AnsiString(
                  TJSNameReference(V).RefName) + ' is not defined',
                  Line, Col);
            end
            else
              Push(TJSNameReference(V).ReadValue(StrictOp));
          end;
        opPutRefName, opPutRefNameStrict:
          begin
            StrictOp := (Op = opPutRefNameStrict) or AProto.IsStrict;
            V := Pop;
            V2 := Pop;
            if not (V2 is TJSNameReference) then
              ThrowError('internal: expected name reference', Line, Col);
            if TJSNameReference(V2).RefEnv = nil then
            begin
              if StrictOp then
                ThrowError('ReferenceError: ' + AnsiString(
                  TJSNameReference(V2).RefName) + ' is not defined', Line, Col);
              FHeap.Global.Put(TJSNameReference(V2).RefName, V, False);
            end
            else
              TJSNameReference(V2).WriteValue(V, StrictOp);
            Push(V);
          end;
        opPutRefKeepOld, opPutRefKeepOldStrict:
          begin
            StrictOp := (Op = opPutRefKeepOldStrict) or AProto.IsStrict;
            V := Pop;
            V2 := Pop;
            V3 := Pop;
            if not (V3 is TJSNameReference) then
              ThrowError('internal: expected name reference', Line, Col);
            if TJSNameReference(V3).RefEnv = nil then
            begin
              if StrictOp then
                ThrowError('ReferenceError: ' + AnsiString(
                  TJSNameReference(V3).RefName) + ' is not defined', Line, Col);
              FHeap.Global.Put(TJSNameReference(V3).RefName, V, False);
            end
            else
              TJSNameReference(V3).WriteValue(V, StrictOp);
            Push(V2);
          end;
        opPutVarEnvName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            V := Pop;
            if (FAnnexBSkipNames <> nil) and
              FAnnexBSkipNames.HasName(C.Name) then
            begin
              // B.3.3.3: отклонённая block-level функция не получает
              // var-binding в VariableEnvironment.
              // EN: B.3.3.3: a rejected block-level function gets no
              // var-binding in the VariableEnvironment.
            end
            else
            begin
              E := Frame.VarEnv;
              if E = nil then
                E := Env;
              if E.Kind = jekGlobal then
              begin
                P := E.BindingObject.GetOwnProperty(C.Name);
                if P = nil then
                begin
                  if not E.BindingObject.DefineDataProperty(C.Name, V,
                    True, True, True) then
                    ThrowError('TypeError: cannot define global variable ''' +
                      AnsiString(C.Name) + '''', Line, Col);
                end
                else
                  E.BindingObject.Put(C.Name, V, False);
              end
              else if E.HasOwnLexicalBindingId(C.NameId) then
                E.SetResolvedBindingId(C.NameId, V, False)
              else
              begin
                B := E.CreateMutableBindingId(C.NameId, True);
                B.Value := V;
                B.Initialized := True;
              end;
            end;
            Push(V);
          end;
        opDeclareVar:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            if Env.Kind = jekGlobal then
            begin
              if Env.HasOwnLexicalBindingId(C.NameId) then
                ThrowError('SyntaxError: Identifier ''' +
                  AnsiString(C.Name) + ''' has already been declared',
                  Line, Col);
              // Глобальный var проверяет собственное свойство, а не
              // унаследованный Object.prototype.__proto__ accessor.
              // EN: A global var checks the own property, not the inherited
              // Object.prototype.__proto__ accessor.
              P := Env.BindingObject.GetOwnProperty(C.Name);
              if P = nil then
              begin
                if not Env.BindingObject.IsExtensible then
                  ThrowError('TypeError: cannot declare global variable ''' +
                    AnsiString(C.Name) + '''', Line, Col);
                if not Env.BindingObject.DefineDataProperty(C.Name,
                  FHeap.Undefined, True, True, False) then
                  ThrowError('TypeError: cannot declare global variable ''' +
                    AnsiString(C.Name) + '''', Line, Col);
              end;
            end
            else
            begin
              // Simple catch parameter (Annex B.3.5): compiler emits
              // opDeclareVar <param> непосредственно перед opStoreName.
              // EN: Simple catch parameter (Annex B.3.5): the compiler emits
              // opDeclareVar <param> directly before opStoreName.
              if (Env.Kind = jekDeclarative) and (Env <> Frame.VarEnv) and
                (Frame.EnvStack <> nil) and (Frame.EnvStack.Count > 0) and
                (NextPC < CodeSize) and
                (TJSOPCode(CodeMem[NextPC]) = opStoreName) then
              begin
                if Frame.SimpleCatches = nil then
                  Frame.SimpleCatches := TJSSimpleCatchList.Create;
                if Frame.SimpleCatches.FindEnv(Env) = nil then
                begin
                  if IsEvalHiddenName(C.Name) then
                    Frame.SimpleCatches.AddEntry(Env, '')
                  else
                    Frame.SimpleCatches.AddEntry(Env, C.Name);
                end;
              end;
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
            if (FAnnexBSkipNames <> nil) and
              FAnnexBSkipNames.HasName(C.Name) then
            begin
              // Rejected Annex B block-function: no var/global binding.
            end
            else
            begin
              E := Frame.VarEnv;
              if E = nil then
                E := Env;
              if E.Kind = jekGlobal then
              begin
                if E.HasOwnLexicalBindingId(C.NameId) then
                  ThrowError('SyntaxError: Identifier ''' +
                    AnsiString(C.Name) + ''' has already been declared',
                    Line, Col);
                P := E.BindingObject.GetOwnProperty(C.Name);
                if P = nil then
                begin
                  if not E.BindingObject.IsExtensible then
                    ThrowError('TypeError: cannot declare global variable ''' +
                      AnsiString(C.Name) + '''', Line, Col);
                  if not E.BindingObject.DefineDataProperty(C.Name,
                    FHeap.Undefined, True, True, True) then
                    ThrowError('TypeError: cannot declare global variable ''' +
                      AnsiString(C.Name) + '''', Line, Col);
                end;
              end
              else
              begin
                // Новые bindings eval-кода deletable (ES5 10.5).
                // EN: New eval-code bindings are deletable (ES5 10.5).
                B := E.CreateMutableBindingId(C.NameId, True);
                if not B.Initialized then
                begin
                  B.Value := FHeap.Undefined;
                  B.Initialized := True;
                end;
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
            if (Frame.SimpleCatches <> nil) then
              Frame.SimpleCatches.RemoveEnv(Env);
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
            // EnvStack хранит внешние окружения для восстановления при
            // opPopScope; текущее loop-окружение заменяется только в Env/Frame.Env.
            // Запись нового scope в EnvStack теряла внешнее окружение и
            // порождала растущую цепочку env (квадратичное время/утечку).
            // EN: EnvStack keeps outer environments for opPopScope restoration;
            // the current loop scope is replaced only in Env/Frame.Env. Writing
            // the renewed scope into EnvStack lost the outer env and grew an
            // unbounded chain (quadratic time/leak).
            Frame.Env := E;
            FCurrentEnv := E;
            Env := E;
          end;
        opDeclareLet, opDeclareConst:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            if Env.Kind = jekGlobal then
            begin
              if Env.HasOwnLexicalBindingId(C.NameId) then
                ThrowError('SyntaxError: Identifier ''' +
                  AnsiString(C.Name) + ''' has already been declared',
                  Line, Col);
              if Env.BindingObject <> nil then
              begin
                P := Env.BindingObject.GetOwnProperty(C.Name);
                if (P <> nil) and (not P.Configurable) then
                  ThrowError('SyntaxError: Identifier ''' +
                    AnsiString(C.Name) + ''' has already been declared',
                    Line, Col);
              end;
            end;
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
        opSetObjectProto:
          begin
            V := Pop;
            Obj := Peek(0);
            if Obj.IsObject then
            begin
              if V.IsNull then
                TJSObject(Obj).TrySetPrototype(nil)
              else if V.IsObject then
                TJSObject(Obj).TrySetPrototype(TJSObject(V));
            end;
          end;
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
            // Fast path только для настоящего Array с неизменённым встроенным
            // @@iterator; иначе всегда используется iterator protocol.
            // EN: Fast path only for a real Array with the unmodified built-in
            // @@iterator; otherwise always use the iterator protocol.
            if (V is TJSArray) and TJSObject(V).IsArrayObject then
            begin
              V2 := TJSObject(V).Get(FHeap.SymbolIterator.StringValue);
              if (V2 is TJSFunction) and
                (FHeap.ArrayIteratorFunction <> nil) and
                (V2 = FHeap.ArrayIteratorFunction) then
              begin
                for I := 0 to Integer(TJSArray(V).LengthValue) - 1 do
                  TJSArray(Obj).Put(IntToStr(TJSArray(Obj).LengthValue),
                    TJSArray(V).Get(IntToStr(I)), False);
                PC := NextPC;
                Continue;
              end;
            end;
            V2 := Self.GetIterator(V);
            while True do
            begin
              V3 := Self.IteratorStep(V2, Found);
              if Found then
                Break;
              TJSArray(Obj).Put(IntToStr(TJSArray(Obj).LengthValue), V3,
                False);
            end;
          end;
        opSpreadObject:
          begin
            V := Pop;
            Obj := Peek(0);
            if not (Obj is TJSObject) then
              ThrowError('internal: object spread target', Line, Col);
            CopyDataProperties(Obj, V, nil, False, Line, Col);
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
                  ArrayCreateData(Rest, Rest.LengthValue,
                    TJSArray(Src).Get(IntToStr(J)))
                else
                  ArrayCreateData(Rest, Rest.LengthValue, FHeap.Undefined);
              end;
            end
            else if Src.IsString then
            begin
              Len := Length(Src.StringValue);
              for J := A to Len - 1 do
                if J < Len then
                  ArrayCreateData(Rest, Rest.LengthValue,
                    FHeap.NewString(Copy(Src.StringValue, J + 1, 1)));
            end
            else if Src.IsObject then
            begin
              Len := Trunc(TJSObject(Src).Get('length').ToNumber);
              for J := A to Len - 1 do
              begin
                if TJSObject(Src).HasProperty(IntToStr(J)) then
                  ArrayCreateData(Rest, Rest.LengthValue,
                    TJSObject(Src).Get(IntToStr(J)))
                else
                  ArrayCreateData(Rest, Rest.LengthValue, FHeap.Undefined);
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
            if (Src = nil) or Src.IsUndefined or Src.IsNull then
              ThrowError('TypeError: cannot destructure null or undefined',
                Line, Col);
            Obj := FHeap.NewObject(FHeap.ObjectPrototype);
            CopyDataProperties(Obj, Src, TJSArray(V), True, Line, Col);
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
            if Frame.SuperKeyPending then
            begin
              Frame.SuperKeyPending := False;
              // GetSuperBase фиксируется до ToPropertyKey; тот же base будет
              // использован последующим Get/Put super-reference.
              // EN: GetSuperBase is frozen before ToPropertyKey; the same base
              // is reused by the following super-reference Get/Put.
              if (Frame.FunctionValue = nil) or
                (Frame.FunctionValue.HomeObject = nil) then
                ThrowError('ReferenceError: invalid super reference', Line, Col);
              if (Frame.ThisBox <> nil) and Frame.ThisBox.Uninitialized then
                ThrowError('ReferenceError: this is not initialized', Line, Col);
              SourceObj := Frame.FunctionValue.HomeObject.Prototype;
              V2 := V.ToPrimitive(jvkString);
              if V2.IsSymbol then
                V3 := V2
              else
                V3 := FHeap.NewString(V2.PropertyKey);
              if Frame.SuperRefs = nil then
                Frame.SuperRefs := TJSSuperRefList.Create;
              // nil base сохраняется как Null: TypeError возникает позже в
              // Get/Put super-reference (после RHS простого присваивания).
              // EN: a nil base is saved as Null: TypeError is raised later by
              // the super-reference Get/Put (after simple assignment RHS).
              if SourceObj = nil then
                Frame.SuperRefs.AddEntry(V3, FHeap.Null)
              else
                Frame.SuperRefs.AddEntry(V3, SourceObj);
              Push(V3);
            end
            else
            begin
              // Member compound/update/logical: RequireObjectCoercible(base)
              // выполняется до ToPropertyKey(key).
              // EN: Member compound/update/logical: RequireObjectCoercible(base)
              // runs before ToPropertyKey(key).
              if (NextPC < CodeSize) and
                (TJSOPCode(CodeMem[NextPC]) = opDup2) and
                (FStack.Length > 0) and
                ((FStack.LastValue = nil) or FStack.LastValue.IsNull or
                 FStack.LastValue.IsUndefined) then
                ThrowError('TypeError: cannot read property of null/undefined',
                  Line, Col);
              // Индексированное свойство host-wrapper: индекс-токен хранит
              // исходное значение ключа, не приводим его к PropertyKey.
              // EN: Indexed host property: the token keeps the raw key value,
              // do not coerce it to PropertyKey.
              if (FStack.Length > 0) and FStack.LastValue.IsObject and
                ((TJSObject(FStack.LastValue).Flags and jofIsIndexedRef) <> 0) then
                Push(V)
              else
              begin
                V2 := V.ToPrimitive(jvkString);
                if V2.IsSymbol then
                  Push(V2)
                else
                  Push(FHeap.NewString(V2.PropertyKey));
              end;
            end;
          end;
        opRequireCoercible:
          begin
            V := Pop;
            if (V = nil) or V.IsUndefined or V.IsNull then
              ThrowError('TypeError: cannot destructure null or undefined',
                Line, Col);
          end;
        opNewPrivatePrefix:
          begin
            Push(FHeap.NewString(UnicodeString('$p') +
              UnicodeString(IntToStr(FHeap.NewPrivateId)) + '$'));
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
            // IsConstructor(superclass) проверяется до Get(superclass, "prototype")
            // и до вычисления computed property names.
            // EN: IsConstructor(superclass) is checked before
            // Get(superclass, "prototype") and computed property names.
            if (not Obj.IsNull) and
              ((not (Obj is TJSFunction)) or
               (not TJSFunction(Obj).IsConstructor)) then
              ThrowError('TypeError: class extends value is not a constructor',
                Line, Col);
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
              // Класс spec 14.5.14: protoParent обязан быть Object или Null,
              // иначе TypeError (например, extends Proxy с undefined).
              // EN: Class spec 14.5.14: protoParent must be Object or Null,
              // otherwise TypeError (e.g. extends Proxy with undefined).
              if V2.IsObject then
                TJSObject(TJSObject(V).Get('prototype')).Prototype :=
                  TJSObject(V2)
              else if V2.IsNull then
                TJSObject(TJSObject(V).Get('prototype')).Prototype := nil
              else
                ThrowError('TypeError: class extends value has invalid prototype',
                  Line, Col);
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
            if (Frame.SimpleCatches <> nil) and (Frame.Env <> nil) then
              Frame.SimpleCatches.RemoveEnv(Frame.Env);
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
            end
            else if (Obj <> nil) and (not Obj.IsNull) and (not Obj.IsUndefined) then
            begin
              // for-in по примитиву выполняет ToObject(R): строка даёт
              // enumerable-индексы, остальные примитивы — пустой набор.
              // EN: for-in over a primitive performs ToObject(R): a string
              // yields enumerable indices, other primitives yield nothing.
              if Obj.IsString then
              begin
                // String wrapper не хранит exotic-индексы в property map;
                // для for-in материализуем их как enumerable own-свойства.
                // EN: The String wrapper does not keep exotic indices in its
                // property map; materialize them as enumerable own properties
                // for for-in.
                SourceObj := FHeap.NewStringObject(Obj.StringValue);
                for J := 0 to Length(Obj.StringValue) - 1 do
                  SourceObj.DefineDataProperty(IntToStr(J),
                    FHeap.NewString(Copy(Obj.StringValue, J + 1, 1)),
                    False, True, False);
              end
              else if Obj.IsNumber then
                SourceObj := FHeap.NewNumberObject(Obj.NumberValue)
              else if Obj.IsBoolean then
                SourceObj := FHeap.NewBooleanObject(Obj.BoolValue)
              else if Obj.IsSymbol then
                SourceObj := FHeap.NewSymbolObject(Obj)
              else if Obj.IsBigInt then
                SourceObj := FHeap.NewBigIntObject(Obj.StringValue)
              else
                SourceObj := nil;
              if SourceObj <> nil then
              begin
                Iter.Source := SourceObj;
                CollectForInNames(SourceObj, Iter.Names);
              end;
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
            IteratorCloseValue(V);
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
                // AsyncIteratorClose: результат return() сначала await-ится
                // (opAwait), и только затем opRequireObject проверяет
                // объектность; до await primitive не является ошибкой.
                // EN: AsyncIteratorClose awaits the result of return() first
                // (opAwait); objectness is checked afterward by opRequireObject.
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
            begin
              if not TJSObject(Obj).DefineDataProperty(Name, V, True, False,
                True) then
                ThrowError('TypeError: cannot redefine property ''' +
                  AnsiString(Name) + '''', Line, Col);
            end
            else
            begin
              P := TJSObject(Obj).GetOwnProperty(Name);
              if (P <> nil) and (P.Kind = jpkAccessor) then
              begin
                if Op = opDefineGetter then
                  Ok := TJSObject(Obj).DefineAccessorProperty(Name, V,
                    P.Setter, False, True)
                else
                  Ok := TJSObject(Obj).DefineAccessorProperty(Name, P.Getter,
                    V, False, True);
              end
              else if Op = opDefineGetter then
                Ok := TJSObject(Obj).DefineAccessorProperty(Name, V, nil,
                  False, True)
              else
                Ok := TJSObject(Obj).DefineAccessorProperty(Name, nil, V,
                  False, True);
              if not Ok then
                ThrowError('TypeError: cannot redefine property ''' +
                  AnsiString(Name) + '''', Line, Col);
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
            begin
              if not TJSObject(Obj).DefineDataProperty(Key, V, True, False,
                True) then
                ThrowError('TypeError: cannot redefine property ''' +
                  AnsiString(Key) + '''', Line, Col);
            end
            else
            begin
              P := TJSObject(Obj).GetOwnProperty(Key);
              if (P <> nil) and (P.Kind = jpkAccessor) then
              begin
                if Op = opDefineGetterDyn then
                  Ok := TJSObject(Obj).DefineAccessorProperty(Key, V,
                    P.Setter, False, True)
                else
                  Ok := TJSObject(Obj).DefineAccessorProperty(Key, P.Getter,
                    V, False, True);
              end
              else if Op = opDefineGetterDyn then
                Ok := TJSObject(Obj).DefineAccessorProperty(Key, V, nil,
                  False, True)
              else
                Ok := TJSObject(Obj).DefineAccessorProperty(Key, nil, V,
                  False, True);
              if not Ok then
                ThrowError('TypeError: cannot redefine property ''' +
                  AnsiString(Key) + '''', Line, Col);
            end;
          end;
        opGetIndexedBaseProp:
          begin
            Obj := Pop;
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofHasIndexedProps) <> 0) and
              TJSObject(Obj).TryGetIndexedPropertyRef(
                AProto.Chunk.Constants.ConstantAt(A).Name, V) then
              Push(V)
            else
              Push(GetCachedProperty(AProto, A, Obj));
          end;
        opGetIndexedBasePropDyn:
          begin
            KeyValue := Pop;
            Obj := Pop;
            if (Obj = nil) or Obj.IsNull or Obj.IsUndefined then
              ThrowError('TypeError: cannot read property of null/undefined',
                Line, Col);
            Key := KeyValue.PropertyKey;
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofHasIndexedProps) <> 0) and
              TJSObject(Obj).TryGetIndexedPropertyRef(Key, V) then
              Push(V)
            else if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              TryArrayIndexNumber(KeyValue, ArrIdx) then
              Push(TJSArray(Obj).GetIndex(ArrIdx))
            else
              Push(GetPropertyValue(Obj, Key));
          end;
        opGetProp:
          begin
            Obj := Pop;
            Push(GetCachedProperty(AProto, A, Obj));
          end;
        opDupGetProp:
          begin
            Obj := Peek(0);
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
            else if AProto.HasLexicalSlots then
              Obj := SlotReadValue(AProto, Frame, A and $FFFF, Line, Col)
            else
            begin
              Obj := Frame.Slots.ValueAt(A and $FFFF);
              if Obj = nil then
                Obj := FHeap.Undefined;
            end;
            Push(GetCachedProperty(AProto,
              (Cardinal(A) shr 16) and $FFFF, Obj));
          end;
        opGetSlotPropDyn:
          begin
            KeyValue := Pop;
            if Frame.Slots = nil then
              Obj := FHeap.Undefined
            else if AProto.HasLexicalSlots then
              Obj := SlotReadValue(AProto, Frame, A, Line, Col)
            else
            begin
              Obj := Frame.Slots.ValueAt(A);
              if Obj = nil then
                Obj := FHeap.Undefined;
            end;
            if Obj.IsNull or Obj.IsUndefined then
              ThrowError('TypeError: cannot read property of null/undefined',
                Line, Col);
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
            if (Obj = nil) or Obj.IsNull or Obj.IsUndefined then
              ThrowError('TypeError: cannot read property of null/undefined',
                Line, Col);
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsIndexedRef) <> 0) then
              Push(TJSObject(Obj).GetIndexedRef(KeyValue))
            else if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              TryArrayIndexNumber(KeyValue, ArrIdx) then
              Push(TJSArray(Obj).GetIndex(ArrIdx))
            else
            begin
              Key := KeyValue.PropertyKey;
              if KeyValue.IsObject and (PrevOp = opDup2) and
                (FStack.Length > 0) and (FStack.LastValue = KeyValue) then
                // compound/update/reference: не конвертируем ключ повторно при
                // последующей записи в тот же reference.
                // EN: compound/update/reference: do not convert the key again
                // when writing through the same reference.
                FStack.SetValueAt(FStack.Length - 1, FHeap.NewString(Key));
              Push(GetPropertyValue(Obj, Key));
            end;
          end;
        opPrivateFieldGet:
          begin
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            P := TJSObject(Obj).GetOwnPropertyDirect(Name);
            if P = nil then
              ThrowError('TypeError: cannot read private field from an object whose class did not declare it',
                Line, Col);
            if P.Kind <> jpkData then
              ThrowError('TypeError: private field is not a data property', Line, Col);
            Push(P.Value);
          end;
        opPrivateMethodGet:
          begin
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            PrivateBrandCheck(TJSObject(Obj), Name, Line, Col);
            P := PrivateFindMember(TJSObject(Obj), Name, SourceObj);
            if (P = nil) or (P.Kind <> jpkData) then
              ThrowError('TypeError: cannot read private method', Line, Col);
            Push(P.Value);
          end;
        opPrivateAccessorGet:
          begin
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            PrivateBrandCheck(TJSObject(Obj), Name, Line, Col);
            P := PrivateFindMember(TJSObject(Obj), Name, SourceObj);
            if (P = nil) or (P.Kind <> jpkAccessor) or
              (not (P.Getter is TJSFunction)) then
              ThrowError('TypeError: private accessor has no getter', Line, Col);
            // Getter вызывается напрямую с this=Obj: private-аксессор на
            // proxy-объекте не должен проходить через пользовательскую
            // get-ловушку Proxy.
            // EN: Invoke the getter directly with this=Obj: a private accessor
            // on a proxy object must not go through the Proxy get trap.
            Push(CallFunction(TJSFunction(P.Getter), Obj, nil, False));
          end;
        opPrivateFieldPut:
          begin
            V := Pop;
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            P := TJSObject(Obj).GetOwnPropertyDirect(Name);
            if P = nil then
              ThrowError('TypeError: cannot write private field on an object whose class did not declare it',
                Line, Col);
            if (P.Kind <> jpkData) or (not P.Writable) then
              ThrowError('TypeError: private field is not writable', Line, Col);
            P.Value := V;
            Push(V);
          end;
        opPrivateMethodPut:
          begin
            V := Pop;
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            ThrowError('TypeError: cannot assign to private method', Line, Col);
          end;
        opPrivateAccessorPut:
          begin
            V := Pop;
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            PrivateBrandCheck(TJSObject(Obj), Name, Line, Col);
            P := PrivateFindMember(TJSObject(Obj), Name, SourceObj);
            if (P = nil) or (P.Kind <> jpkAccessor) or
              (not (P.Setter is TJSFunction)) then
              ThrowError('TypeError: private accessor has no setter', Line, Col);
            // Setter вызывается напрямую с this=Obj (без Proxy set-ловушки).
            // EN: Invoke the setter directly with this=Obj (without Proxy set trap).
            SetArgs := TJSValueList.Create;
            try
              SetArgs.AddValue(V);
              CallFunction(TJSFunction(P.Setter), Obj, SetArgs, False);
            finally
              SetArgs.Free;
            end;
            Push(V);
          end;
        opPrivateFieldAdd:
          begin
            V := Pop;
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            // Новое private-поле нельзя добавить в нерасширяемый объект
            // (PrivateFieldAdd); изменение уже существующего разрешено.
            // EN: A new private field cannot be added to a non-extensible
            // object (PrivateFieldAdd); modifying an existing one is allowed.
            if not TJSObject(Obj).IsExtensible then
              ThrowError('TypeError: cannot add private field to a non-extensible object',
                Line, Col);
            if TJSObject(Obj).GetOwnPropertyDirect(Name) <> nil then
              ThrowError('TypeError: private field already initialized', Line, Col);
            TJSObject(Obj).DefineDataPropertyDirect(Name, V, True, False, False);
          end;
        opPrivateMethodDefine:
          begin
            V := Pop;
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            // PrivateMethodOrAccessorAdd: новое private-свойство требует
            // расширяемый объект.
            // EN: PrivateMethodOrAccessorAdd: a new private element requires
            // an extensible object.
            if not TJSObject(Obj).IsExtensible then
              ThrowError('TypeError: cannot add private method to a non-extensible object',
                Line, Col);
            if TJSObject(Obj).GetOwnPropertyDirect(Name) <> nil then
              ThrowError('TypeError: private method already defined', Line, Col);
            if V is TJSFunction then
              TJSFunction(V).HomeObject := TJSObject(Obj);
            TJSObject(Obj).DefineDataPropertyDirect(Name, V, False, False, False);
          end;
        opPrivateGetterDefine, opPrivateSetterDefine:
          begin
            V := Pop;
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            P := TJSObject(Obj).GetOwnPropertyDirect(Name);
            if P = nil then
            begin
              // Новая private-аксессорная пара требует расширяемый объект;
              // вторая половина уже существующего аксессора — нет.
              // EN: A new private accessor pair requires an extensible object;
              // the second half of an existing accessor does not.
              if not TJSObject(Obj).IsExtensible then
                ThrowError('TypeError: cannot add private accessor to a non-extensible object',
                  Line, Col);
              if V is TJSFunction then
                TJSFunction(V).HomeObject := TJSObject(Obj);
              if Op = opPrivateGetterDefine then
                TJSObject(Obj).DefineAccessorPropertyDirect(Name, V, nil, False, False)
              else
                TJSObject(Obj).DefineAccessorPropertyDirect(Name, nil, V, False, False);
            end
            else
            begin
              if P.Kind <> jpkAccessor then
                ThrowError('TypeError: duplicate private accessor', Line, Col);
              if V is TJSFunction then
                TJSFunction(V).HomeObject := TJSObject(Obj);
              if Op = opPrivateGetterDefine then
                P.Getter := V
              else
                P.Setter := V;
            end;
          end;
        opPrivateBrand:
          begin
            Obj := Pop;
            RequirePrivateObject(Obj, Line, Col);
            Name := ResolvePrivateKey(AProto, A, Env);
            // Brand — тоже новый private-элемент, эквивалентный полю.
            // EN: The brand is also a new private element, equivalent to a field.
            if not TJSObject(Obj).IsExtensible then
              ThrowError('TypeError: cannot add private brand to a non-extensible object',
                Line, Col);
            if TJSObject(Obj).GetOwnPropertyDirect(Name) <> nil then
              ThrowError('TypeError: private brand already initialized', Line, Col);
            CopyPrivateMembersForBrand(TJSObject(Obj), Name, Frame);
            TJSObject(Obj).DefineDataPropertyDirect(Name, FHeap.TrueValue, False,
              False, False);
          end;
        opPrivateIn:
          begin
            Obj := Pop;
            Name := ResolvePrivateKey(AProto, A, Env);
            if Obj.IsObject then
            begin
              Brand := PrivateBrandName(Name);
              Found := (TJSObject(Obj).GetOwnPropertyDirect(Brand) <> nil) and
                ((TJSObject(Obj).GetOwnPropertyDirect(Name) <> nil) or
                 (PrivateFindMember(TJSObject(Obj), Name, SourceObj) <> nil));
            end
            else
              ThrowError('TypeError: right-hand side of ''in'' is not an object',
                Line, Col);
            Push(FHeap.NewBoolean(Found));
          end;
        opPutProp, opPutPropStrict:
          begin
            StrictOp := (Op = opPutPropStrict) or AProto.IsStrict;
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
                  O.PutById(C.NameId, Name, V, StrictOp);
                  Push(V);
                end;
              end
              else
              begin
                O.PutById(C.NameId, Name, V, StrictOp);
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
                    Cache.HolderObj := Pointer(O);
                    Cache.HolderVersion := O.ShapeVersion;
                    Cache.HolderEpoch := O.ShapeEpoch;
                    Cache.ProtoObj := nil;
                    Cache.ProtoVersion := 0;
                    Cache.ProtoEpoch := 0;
                  end;
                end;
              end;
            end
            else
            begin
              if Obj.IsObject then
                TJSObject(Obj).PutById(C.NameId, Name, V, StrictOp)
              else
                SetPropertyValue(Obj, Name, V, StrictOp);
              Push(V);
            end;
          end;
        opDefineField:
          begin
            V := Pop;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('internal: field init on primitive', Line, Col);
            Name := AProto.Chunk.Constants.ConstantAt(A).Name;
            if not TJSObject(Obj).DefineDataProperty(Name, V, True, True, True) then
              ThrowError('TypeError: cannot define class field', Line, Col);
            if ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              JSArrayIndex(Name, ArrIdx) and
              (ArrIdx >= TJSArray(Obj).LengthValue) then
              TJSArray(Obj).SetLengthValue(FHeap.NewNumber(ArrIdx + 1));
          end;
        opDefineFieldDyn:
          begin
            V := Pop;
            KeyValue := Pop;
            Obj := Pop;
            if not Obj.IsObject then
              ThrowError('internal: field init on primitive', Line, Col);
            Key := KeyValue.PropertyKey;
            if not TJSObject(Obj).DefineDataProperty(Key, V, True, True, True) then
              ThrowError('TypeError: cannot define class field', Line, Col);
            if ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              JSArrayIndex(Key, ArrIdx) and
              (ArrIdx >= TJSArray(Obj).LengthValue) then
              TJSArray(Obj).SetLengthValue(FHeap.NewNumber(ArrIdx + 1));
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
        opPutPropDyn, opPutPropDynStrict:
          begin
            StrictOp := (Op = opPutPropDynStrict) or AProto.IsStrict;
            V := Pop;
            KeyValue := Pop;
            Obj := Pop;
            if (Obj = nil) or Obj.IsNull or Obj.IsUndefined then
              ThrowError('TypeError: cannot set property of null/undefined',
                Line, Col);
            if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsIndexedRef) <> 0) then
              TJSObject(Obj).PutIndexedRef(KeyValue, V, StrictOp)
            else if Obj.IsObject and
              ((TJSObject(Obj).Flags and jofIsArray) <> 0) and
              TryArrayIndexNumber(KeyValue, ArrIdx) then
              TJSArray(Obj).PutIndex(ArrIdx, V, StrictOp)
            else
            begin
              Key := KeyValue.PropertyKey;
              SetPropertyValue(Obj, Key, V, StrictOp);
            end;
            Push(V);
          end;
        opDeleteProp, opDeletePropStrict:
          begin
            StrictOp := (Op = opDeletePropStrict) or AProto.IsStrict;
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
                StrictOp)))
            else if Obj.IsString and ((Name = 'length') or
              (JSArrayIndex(Name, ArrIdx) and (ArrIdx >= 0) and
               (ArrIdx < Length(Obj.StringValue)))) then
            begin
              // length и индексы String wrapper — non-configurable own-свойства.
              // EN: String wrapper length and indices are non-configurable own properties.
              if StrictOp then
                ThrowError('TypeError: property is non-configurable', Line, Col);
              Push(FHeap.FalseValue);
            end
            else
              Push(FHeap.TrueValue);
          end;
        opDeletePropDyn, opDeletePropDynStrict:
          begin
            StrictOp := (Op = opDeletePropDynStrict) or AProto.IsStrict;
            KeyValue := Pop;
            Obj := Pop;
            if Obj.IsNull or Obj.IsUndefined then
              ThrowError('TypeError: cannot delete property of null/undefined',
                Line, Col)
            else
            begin
              Key := KeyValue.PropertyKey;
              if Obj.IsObject then
                Push(FHeap.NewBoolean(TJSObject(Obj).DeleteProperty(Key,
                  StrictOp)))
              else if Obj.IsString and ((Key = 'length') or
                (JSArrayIndex(Key, ArrIdx) and (ArrIdx >= 0) and
                 (ArrIdx < Length(Obj.StringValue)))) then
              begin
                if StrictOp then
                  ThrowError('TypeError: property is non-configurable', Line, Col);
                Push(FHeap.FalseValue);
              end
              else
                Push(FHeap.TrueValue);
            end;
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
            if AProto.HasLexicalSlots then
              V := SlotReadValue(AProto, Frame, A and $FFFF, Line, Col)
            else
            begin
              V := Frame.Slots.ValueAt(A and $FFFF);
              if V = nil then
                V := FHeap.Undefined;
            end;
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
        opPreIncName, opPreDecName, opPreIncNameStrict, opPreDecNameStrict:
          begin
            StrictOp := (Op in [opPreIncNameStrict, opPreDecNameStrict]) or
              AProto.IsStrict;
            C := AProto.Chunk.Constants.ConstantAt(A);
            if (not AProto.HasDynamicScope) and
              NameCacheTryGet(C, Env, V) then
            begin
              V := ToNumeric(V);
              if V.IsBigInt then
              begin
                if Op in [opPreIncName, opPreIncNameStrict] then
                  V := BigIntAddSmall(V, 1, Line, Col)
                else
                  V := BigIntAddSmall(V, -1, Line, Col);
              end
              else if Op in [opPreIncName, opPreIncNameStrict] then
                V := FHeap.NewNumber(V.NumberValue + 1)
              else
                V := FHeap.NewNumber(V.NumberValue - 1);
              if not NameCacheTrySet(C, Env, V) then
              begin
                Env.SetMutableBindingId(C.NameId, V, StrictOp);
                NameCacheRemember(C, Env);
              end;
              Push(V);
            end
            else
            begin
              V := ToNumeric(Env.GetBindingValueId(C.NameId, StrictOp));
              if V.IsBigInt then
              begin
                if Op in [opPreIncName, opPreIncNameStrict] then
                  V := BigIntAddSmall(V, 1, Line, Col)
                else
                  V := BigIntAddSmall(V, -1, Line, Col);
              end
              else if Op in [opPreIncName, opPreIncNameStrict] then
                V := FHeap.NewNumber(V.NumberValue + 1)
              else
                V := FHeap.NewNumber(V.NumberValue - 1);
              Env.SetMutableBindingId(C.NameId, V, StrictOp);
              if not AProto.HasDynamicScope then
                NameCacheRemember(C, Env);
              Push(V);
            end;
          end;
        opPostIncName, opPostDecName, opPostIncNameStrict, opPostDecNameStrict:
          begin
            StrictOp := (Op in [opPostIncNameStrict, opPostDecNameStrict]) or
              AProto.IsStrict;
            C := AProto.Chunk.Constants.ConstantAt(A);
            if (not AProto.HasDynamicScope) and
              NameCacheTryGet(C, Env, V) then
            begin
              V := ToNumeric(V);
              V2 := V;
              if V2.IsBigInt then
              begin
                if Op in [opPostIncName, opPostIncNameStrict] then
                  V2 := BigIntAddSmall(V2, 1, Line, Col)
                else
                  V2 := BigIntAddSmall(V2, -1, Line, Col);
              end
              else if Op in [opPostIncName, opPostIncNameStrict] then
                V2 := FHeap.NewNumber(V2.NumberValue + 1)
              else
                V2 := FHeap.NewNumber(V2.NumberValue - 1);
              if not NameCacheTrySet(C, Env, V2) then
              begin
                Env.SetMutableBindingId(C.NameId, V2, StrictOp);
                NameCacheRemember(C, Env);
              end;
              Push(V);
            end
            else
            begin
              V := ToNumeric(Env.GetBindingValueId(C.NameId, StrictOp));
              V2 := V;
              if V2.IsBigInt then
              begin
                if Op in [opPostIncName, opPostIncNameStrict] then
                  V2 := BigIntAddSmall(V2, 1, Line, Col)
                else
                  V2 := BigIntAddSmall(V2, -1, Line, Col);
              end
              else if Op in [opPostIncName, opPostIncNameStrict] then
                V2 := FHeap.NewNumber(V2.NumberValue + 1)
              else
                V2 := FHeap.NewNumber(V2.NumberValue - 1);
              Env.SetMutableBindingId(C.NameId, V2, StrictOp);
              if not AProto.HasDynamicScope then
                NameCacheRemember(C, Env);
              Push(V);
            end;
          end;
        opPreIncSlot, opPreDecSlot:
          begin
            if AProto.HasLexicalSlots then
              V := SlotReadValue(AProto, Frame, A, Line, Col)
            else
            begin
              V := Frame.Slots.ValueAt(A);
              if V = nil then
                V := FHeap.Undefined;
            end;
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
            if AProto.HasLexicalSlots then
              SlotWriteValue(AProto, Frame, A, Line, Col, V)
            else
              Frame.Slots.SetValueAt(A, V);
            Push(V);
          end;
        opPostIncSlot, opPostDecSlot:
          begin
            if AProto.HasLexicalSlots then
              V := SlotReadValue(AProto, Frame, A, Line, Col)
            else
            begin
              V := Frame.Slots.ValueAt(A);
              if V = nil then
                V := FHeap.Undefined;
            end;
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
            if AProto.HasLexicalSlots then
              SlotWriteValue(AProto, Frame, A, Line, Col, V2)
            else
              Frame.Slots.SetValueAt(A, V2);
            Push(V);
          end;
        opIncSlotPop, opDecSlotPop:
          begin
            if AProto.HasLexicalSlots then
              V := SlotReadValue(AProto, Frame, A, Line, Col)
            else
            begin
              V := Frame.Slots.ValueAt(A);
              if V = nil then
                V := FHeap.Undefined;
            end;
            if V.Kind = jvkNumber then
            begin
              if Op = opIncSlotPop then
                V := FHeap.NewNumber(V.NumberValue + 1)
              else
                V := FHeap.NewNumber(V.NumberValue - 1);
            end
            else
            begin
              V := ToNumeric(V);
              if V.IsBigInt then
              begin
                if Op = opIncSlotPop then
                  V := BigIntAddSmall(V, 1, Line, Col)
                else
                  V := BigIntAddSmall(V, -1, Line, Col);
              end
              else if Op = opIncSlotPop then
                V := FHeap.NewNumber(V.NumberValue + 1)
              else
                V := FHeap.NewNumber(V.NumberValue - 1);
            end;
            if AProto.HasLexicalSlots then
              SlotWriteValue(AProto, Frame, A, Line, Col, V)
            else
              Frame.Slots.SetValueAt(A, V);
          end;
        opTypeOf:
          Push(FHeap.NewString(TypeOfValue(Pop)));
        opTypeOfName:
          begin
            C := AProto.Chunk.Constants.ConstantAt(A);
            E := Env.ResolveBindingEx(C.NameId, B);
            if E = nil then
            begin
              // typeof не бросает ReferenceError, но хук всё равно вызывается,
              // чтобы ленивый глобал получил корректный тип.
              // EN: typeof never throws ReferenceError, but the hook still runs
              // so a lazy global yields the correct type.
              if FHeap.TryResolveUnknownIdentifier(C.Name, V) then
                Push(FHeap.NewString(TypeOfValue(V)))
              else
                Push(FHeap.NewString('undefined'));
            end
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
        opIsNullish:
          begin
            // IsNullOrUndefined for `??`/`?.`: strictly null or undefined,
            // unlike Abstract Equality which treats [[IsHTMLDDA]] as nullish.
            V := Pop;
            Push(FHeap.NewBoolean((V = nil) or V.IsUndefined or V.IsNull));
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
            HasInstanceCustom := False;
            // InstanceofOperator: RHS должен быть Object; GetMethod(@@hasInstance)
            // с null/undefined -> OrdinaryHasInstance, не-callable -> TypeError,
            // callable -> Call(this=RHS, [LHS]) -> ToBoolean.
            // EN: InstanceofOperator: RHS must be an Object; GetMethod(@@hasInstance)
            // null/undefined -> OrdinaryHasInstance, non-callable -> TypeError,
            // callable -> Call(this=RHS, [LHS]) -> ToBoolean.
            // Не использовать общий Handled: он принадлежит внешнему
            // циклу обработки исключений и его перезапись ломает return.
            // EN: Do not reuse the shared Handled flag; it belongs to the
            // outer exception loop and overwriting it corrupts return.
            if not V.IsObject then
              ThrowError('TypeError: right operand of instanceof is not an object',
                Line, Col);
            if FHeap.SymbolHasInstance <> nil then
            begin
              V3 := TJSObject(V).Get(FHeap.SymbolHasInstance.StringValue);
              if not ((V3 = nil) or V3.IsNull or V3.IsUndefined) then
              begin
                if not (V3 is TJSFunction) then
                  ThrowError('TypeError: Symbol.hasInstance is not a function',
                    Line, Col);
                Args := AcquireArgsList;
                try
                  Args.AddValue(V2);
                  Push(FHeap.NewBoolean(
                    CallFunction(TJSFunction(V3), V, Args, False).ToBoolean));
                finally
                  ReleaseArgsList(Args);
                end;
                HasInstanceCustom := True;
              end;
            end;
            if not HasInstanceCustom then
            begin
              if not (V is TJSFunction) then
                ThrowError('TypeError: right operand of instanceof is not a function',
                  Line, Col);
              // OrdinaryHasInstance: bound-функции разворачиваются до
              // [[BoundTargetFunction]] (UserData хранит target, как в
              // FunctionHasInstance), затем Get('prototype') и обход цепочки LHS.
              // EN: OrdinaryHasInstance: bound functions unwrap to
              // [[BoundTargetFunction]] (UserData stores the target, as in
              // FunctionHasInstance), then Get('prototype') and walk the LHS chain.
              Fn := TJSFunction(V);
              while (Fn.FunctionKind = jfkBound) and (Fn.UserData <> nil) do
                Fn := TJSFunction(Fn.UserData);
              // OrdinaryHasInstance uses Get(C, "prototype"): generator
              // methods inherit %GeneratorPrototype% from
              // %GeneratorFunction.prototype%. Ordinary methods/arrows still
              // resolve to undefined.
              // EN: OrdinaryHasInstance uses Get(C, "prototype"): generator
              // methods inherit %GeneratorPrototype% from
              // %GeneratorFunction.prototype%. Ordinary methods/arrows still
              // resolve to undefined.
              V3 := Fn.Get('prototype');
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
                  Obj := TJSObject(Obj).GetPrototypeForTraversal;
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
            NativeCallDone := False;
            // Fast path без промежуточного TJSValueList: аргументы уже лежат
            // на стеке [This, Callee, Arg0..]; копируем их прямо в Slots или
            // в переиспользуемый список фиксированной арности для native.
            // EN: Fast path without an intermediate TJSValueList: arguments
            // are already on the stack [This, Callee, Arg0..]; copy them
            // directly into Slots or a reusable fixed-arity native list.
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
              // Прямой native-вызов при совпадении realm: не трогаем FArgsPool
              // и не переключаем CurrentRealm; аргументы 0..4 лежат в
              // FNativeArgsN и обнуляются в finally. Бит занятости списка
              // защищает от reentrancy, когда native callback рекурсивно
              // запускает VM-код с той же арностью.
              // EN: Direct native call when realms match: bypass FArgsPool and
              // realm switching; 0..4 args use FNativeArgsN and are cleared in
              // finally. A busy bit prevents reentrancy when a native callback
              // recursively runs VM code with the same arity.
              if (Fn <> nil) and Fn.HasDirectNativeCallback and
                (Argc >= 0) and (Argc <= 4) and
                ((FNativeArgsBusy and (1 shl Argc)) = 0) and
                (not Fn.IsClassConstructor) and
                ((Fn.Flags and jofIsProxy) = 0) and
                (Fn.GetFunctionRealm = FHeap.CurrentRealm) then
              begin
                NativeArgs := GetNativeArgsList(Argc);
                FNativeArgsBusy := FNativeArgsBusy or (1 shl Argc);
                for I := 0 to Argc - 1 do
                  NativeArgs.SetValueAt(I, FStack.ValueAt(NewBase + 2 + I));
                FStack.Truncate(NewBase);
                NativeOldConstructing := FHeap.NativeConstructing;
                if NativeOldConstructing then
                begin
                  NativeOldNewTarget := FHeap.NativeNewTarget;
                  FHeap.NativeConstructing := False;
                  FHeap.NativeNewTarget := nil;
                end;
                try
                  V3 := Fn.CallNativeDirect(V2, NativeArgs);
                finally
                  for I := 0 to Argc - 1 do
                    NativeArgs.SetValueAt(I, nil);
                  FNativeArgsBusy := FNativeArgsBusy and not (1 shl Argc);
                  if NativeOldConstructing then
                  begin
                    FHeap.NativeConstructing := True;
                    FHeap.NativeNewTarget := NativeOldNewTarget;
                  end;
                end;
                Push(V3);
                NativeCallDone := True;
              end
              else if (Fn <> nil) and (Fn.FunctionKind = jfkScript) and
                (Fn.GetFunctionRealm = FHeap.CurrentRealm) and
                (Fn.Proto <> nil) and (not Fn.IsClassConstructor) and
                (not Fn.IsDerivedConstructor) and
                (not Fn.IsDefaultDerived) and
                (not TJSFunctionProto(Fn.Proto).IsGenerator) and
                (not TJSFunctionProto(Fn.Proto).IsAsync) and
                TJSFunctionProto(Fn.Proto).UseLocalSlots and
                (not TJSFunctionProto(Fn.Proto).HasLocalEnv) then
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
                      NewThis := FHeap.NewBooleanObject(NewThis.BoolValue)
                    else if NewThis.IsSymbol then
                      NewThis := FHeap.NewSymbolObject(NewThis)
                    else if NewThis.IsBigInt then
                      NewThis := FHeap.NewBigIntObject(NewThis.StringValue);
                  end;
                  NewNewTarget := nil;
                end;
                if FFrames.Count >= JSMaxCallDepth then
                  ThrowError('RangeError: Maximum call stack size exceeded',
                    Line, Col);
                Frame.PC := NextPC;
                NewFrame := AcquireFrame(TJSFunctionProto(Fn.Proto), Fn,
                  Fn.Env, NewThis, NewNewTarget, NewBase, nil);
                NewFrame.CallerFunction := Frame.FunctionValue;
                NewFrame.ThisBox := NewThisBox;
                for I := 0 to TJSFunctionProto(Fn.Proto).ParamNames.Count - 1 do
                  if (I < Argc) and
                    (TJSFunctionProto(Fn.Proto).ParamSlotIndex(I) >= 0) then
                    NewFrame.Slots.SetValueAt(
                      TJSFunctionProto(Fn.Proto).ParamSlotIndex(I),
                      FStack.ValueAt(NewBase + 2 + I));
                FStack.Truncate(NewBase);
                FFrames.AddFrame(NewFrame);
                LoadFrameState(NewFrame);
                PC := 0;
                Frame.EntryChecked := False;
                Continue;
              end;
            end;
            if not NativeCallDone then
            begin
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
                V3 := CallFunction(Fn, V2, Args, False, nil,
                  Frame.FunctionValue);
                Push(V3);
              finally
                ReleaseArgsList(Args);
              end;
            end;
          end;
        opCallEval, opCallEvalStrict:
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
              if TJSFunction(V).IsEval and
                (V = FHeap.CurrentRealm.EvalFunction) then
                V3 := DirectEval(Args, Op = opCallEvalStrict)
              else
                V3 := CallFunction(TJSFunction(V), V2, Args, False, nil,
                  Frame.FunctionValue);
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
                (TJSFunction(V).GetFunctionRealm = FHeap.CurrentRealm) and
                (TJSFunction(V).Proto <> nil) and
                (not TJSFunction(V).IsClassConstructor) and
                (not TJSFunctionProto(TJSFunction(V).Proto).IsGenerator) and
                (not TJSFunctionProto(TJSFunction(V).Proto).IsAsync) then
              begin
                FTailFrame := CreateScriptFrame(TJSFunction(V), V2, Args,
                  Frame.Base);
                FTailFrame.CallerFunction := Frame.CallerFunction;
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
              else if TJSFunction(V).IsEval and
                (V = FHeap.CurrentRealm.EvalFunction) and
                (AProto.NeedsArguments or
                 (AProto.IsArrow and AProto.HasDynamicScope)) then
                // Compiler помечает direct eval через NeedsArguments
                // (NoteArgumentsUse); alias eval (например, ieval) в хвостовой
                // позиции должен идти обычным путём как indirect eval.
                // У стрелки на верхнем уровне NoteArgumentsUse не имеет
                // non-arrow владельца, поэтому direct eval определяется по
                // HasDynamicScope самого прототипа стрелки.
                // EN: The compiler marks direct eval via NeedsArguments
                // (NoteArgumentsUse); an eval alias (e.g. ieval) in tail position
                // must take the normal indirect-eval path. A top-level arrow has
                // no non-arrow owner for NoteArgumentsUse, so use the arrow's own
                // HasDynamicScope as the direct-eval marker.
                Result := DirectEval(Args)
              else
                Result := CallFunction(TJSFunction(V), V2, Args, False, nil,
                  Frame.FunctionValue);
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
        opCallSpread, opCallSpreadStrict:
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
              if TJSFunction(V2).IsEval and
                (V2 = FHeap.CurrentRealm.EvalFunction) and
                ((Op = opCallSpreadStrict) or AProto.NeedsArguments or
                 (AProto.IsArrow and AProto.HasDynamicScope)) then
                V3 := DirectEval(Args, Op = opCallSpreadStrict)
              else
                V3 := CallFunction(TJSFunction(V2), Obj, Args, False, nil,
                  Frame.FunctionValue);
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
              Obj := nil;
              if (Fn <> nil) and (Fn = Frame.FunctionValue) and
                (Frame.SuperCtor <> nil) then
                Obj := Frame.SuperCtor
              else if Fn <> nil then
                Obj := Fn.Prototype;
              if (Obj = nil) or (not (Obj is TJSFunction)) or
                (not TJSFunction(Obj).IsConstructor) then
                ThrowError('TypeError: invalid super constructor', Line, Col);
              ThisWasInitialized := (Frame.ThisBox <> nil) and
                (not Frame.ThisBox.Uninitialized);
              // Construct(super) выполняется до BindThisValue: повторный super()
              // вызывает родительский конструктор, затем бросает ReferenceError.
              // EN: Construct(super) runs before BindThisValue: a duplicate
              // super() invokes the parent constructor and then throws ReferenceError.
              V3 := CallFunction(
                TJSFunction(Obj),
                ThisVal, Args, True, Frame.NewTarget, Frame.FunctionValue);
              if ThisWasInitialized then
                ThrowError('ReferenceError: this is already initialized',
                  Line, Col);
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
              Obj := nil;
              if (Fn <> nil) and (Fn = Frame.FunctionValue) and
                (Frame.SuperCtor <> nil) then
                Obj := Frame.SuperCtor
              else if Fn <> nil then
                Obj := Fn.Prototype;
              if (Obj = nil) or (not (Obj is TJSFunction)) or
                (not TJSFunction(Obj).IsConstructor) then
                ThrowError('TypeError: invalid super constructor', Line, Col);
              ThisWasInitialized := (Frame.ThisBox <> nil) and
                (not Frame.ThisBox.Uninitialized);
              V3 := CallFunction(
                TJSFunction(Obj),
                ThisVal, Args, True, Frame.NewTarget, Frame.FunctionValue);
              if ThisWasInitialized then
                ThrowError('ReferenceError: this is already initialized',
                  Line, Col);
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
              V3 := ConstructFunction(TJSFunction(V2), Args, nil,
                Frame.FunctionValue);
              Push(V3);
            finally
              ReleaseArgsList(Args);
            end;
          end;
        opConstruct:
          begin
            MaybeCollect;
            Argc := A;
            NativeCallDone := False;
            // Fast path для нативных конструкторов с DeferPrototypeLookup:
            // они сами создают результат и читают NewTarget.prototype, поэтому
            // не нужны AcquireArgsList, ConstructFunction и предварительный
            // Get(prototype). new Date(NaN)/new Array()/new Map()/new Set()
            // идут сюда при совпадении realm и свободном FNativeArgsN.
            // EN: Fast path for native constructors with DeferPrototypeLookup:
            // they create the result and read NewTarget.prototype themselves,
            // so AcquireArgsList, ConstructFunction, and the preliminary
            // Get(prototype) are unnecessary. new Date(NaN)/new Array()/new
            // Map()/new Set() take this path when realms match and FNativeArgsN
            // is not busy.
            if (Argc >= 0) and (Argc <= 4) and
              (FStack.Length >= Argc + 1) and
              ((FDebugger = nil) or (not FDebugger.Enabled)) then
            begin
              NewBase := FStack.Length - Argc - 1;
              V := FStack.ValueAt(NewBase);
              if V is TJSFunction then
                Fn := TJSFunction(V)
              else
                Fn := nil;
              if (Fn <> nil) and Fn.HasDirectNativeCallback and
                Fn.IsConstructor and Fn.DeferPrototypeLookup and
                ((FNativeArgsBusy and (1 shl Argc)) = 0) and
                (not Fn.IsClassConstructor) and (not Fn.IsArrow) and
                (not Fn.IsMethod) and
                ((Fn.Flags and jofIsProxy) = 0) and
                (Fn.GetFunctionRealm = FHeap.CurrentRealm) then
              begin
                NativeArgs := GetNativeArgsList(Argc);
                FNativeArgsBusy := FNativeArgsBusy or (1 shl Argc);
                for I := 0 to Argc - 1 do
                  NativeArgs.SetValueAt(I, FStack.ValueAt(NewBase + 1 + I));
                FStack.Truncate(NewBase);
                NativeOldConstructing := FHeap.NativeConstructing;
                NativeOldNewTarget := FHeap.NativeNewTarget;
                FHeap.NativeConstructing := True;
                FHeap.NativeNewTarget := Fn;
                try
                  V3 := Fn.CallNativeDirect(FHeap.Undefined, NativeArgs);
                finally
                  for I := 0 to Argc - 1 do
                    NativeArgs.SetValueAt(I, nil);
                  FNativeArgsBusy := FNativeArgsBusy and not (1 shl Argc);
                  FHeap.NativeConstructing := NativeOldConstructing;
                  FHeap.NativeNewTarget := NativeOldNewTarget;
                end;
                if not V3.IsObject then
                  V3 := FHeap.Undefined;
                Push(V3);
                NativeCallDone := True;
              end;
            end;
            if not NativeCallDone then
            begin
              Args := AcquireArgsList;
              try
                for I := 0 to Argc - 1 do
                  Args.AddValue(nil);
                for I := Argc - 1 downto 0 do
                  Args.SetValueAt(I, Pop);
                V := Pop;
                if not (V is TJSFunction) then
                  ThrowError('TypeError: value is not a constructor',
                    Line, Col);
                V3 := ConstructFunction(TJSFunction(V), Args, nil,
                  Frame.FunctionValue);
                Push(V3);
              finally
                ReleaseArgsList(Args);
              end;
            end;
          end;
        opSaveTryDepth:
          begin
            if Frame.TryDepths = nil then
              Frame.TryDepths := TJSTryDepthList.Create;
            Frame.TryDepths.SetDepth(A, FStack.Length);
          end;
        opPushTrySuppress:
          begin
            if Frame.Suppressions = nil then
              Frame.Suppressions := TJSCleanupSuppressionList.Create;
            Frame.Suppressions.Push(cskTry, A);
            Frame.Suppressions.LastEntry.Low := PC;
          end;
        opPushLoopSuppress:
          begin
            if Frame.Suppressions = nil then
              Frame.Suppressions := TJSCleanupSuppressionList.Create;
            Frame.Suppressions.Push(cskLoop, A);
            Frame.Suppressions.LastEntry.Low := PC;
          end;
        opSetSuppressHigh:
          begin
            if (Frame.Suppressions <> nil) and
              (Frame.Suppressions.Count > 0) then
              Frame.Suppressions.LastEntry.High := A;
          end;
        opPopSuppress:
          begin
            if Frame.Suppressions <> nil then
              Frame.Suppressions.PopEntry;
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
            // Возобновление после Await полученного return-value в ветке
            // отсутствующего iterator.return или после Await value при
            // завершённом делегировании return (done=true).
            // EN: Resume after awaiting the received return value (missing
            // iterator.return) or the done-true return value.
            if Frame.AsyncYieldStarAwaitReturnValue then
            begin
              V := Pop;
              Frame.AsyncYieldStarAwaitReturnValue := False;
              Frame.ReturnAwaited := True;
              Push(V);
              PC := Frame.AsyncYieldStarReturnPC;
              Continue;
            end;
            if Frame.AsyncYieldStarAwaitInnerValue then
            begin
              V := Pop;
              Frame.AsyncYieldStarAwaitInnerValue := False;
              Frame.ReturnAwaited := True;
              Push(V);
              PC := Frame.AsyncYieldStarReturnPC;
              Continue;
            end;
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
                if Frame.AsyncYieldStarKind = grkReturn then
                begin
                  // Return branch (done=true): для async generator значение
                  // await-ится перед return completion.
                  // EN: Return branch (done=true): for an async generator the
                  // value is awaited before the return completion.
                  Frame.YieldPC := PC;
                  Frame.AsyncYieldStarReturnPC := A;
                  Frame.AsyncYieldStarAwaitInnerValue := True;
                  Frame.SuspendValue := V2;
                  Frame.SuspendNextPC := PC;
                  Frame.SuspendKind := fskAwait;
                  Frame.PC := PC;
                  Self.SuspendFrame(Frame, fskAwait, PC);
                  Result := V2;
                  Suspended := True;
                  Break;
                end;
                Push(V2);
                PC := NextPC;
                Continue;
              end;
              // yield* не await-ит value (в отличие от обычного yield):
              // значение отдаётся наружу как есть.
              // EN: yield* does not await the value (unlike plain yield):
              // the value is yielded as-is.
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
                  // Нет return: AsyncGeneratorUnwrapYieldResumption уже
                  // await-нул значение при возобновлении; ветка yield* по
                  // спеке await-ит received.Value ещё раз перед возвратом.
                  // EN: Missing return: the yield* branch awaits the received
                  // value once more before returning the completion.
                  V := Frame.ResumeValue;
                  Frame.YieldStarIterator := nil;
                  Frame.YieldStarNext := nil;
                  Frame.YieldPC := PC;
                  Frame.AsyncYieldStarReturnPC := A;
                  Frame.AsyncYieldStarAwaitReturnValue := True;
                  Frame.SuspendValue := V;
                  Frame.SuspendNextPC := PC;
                  Frame.SuspendKind := fskAwait;
                  Frame.PC := PC;
                  Self.SuspendFrame(Frame, fskAwait, PC);
                  Result := V;
                  Suspended := True;
                  Break;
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
            // ToString(specifier) выполняется внутри менеджера модулей:
            // ошибка конверсии должна отклонить возвращаемый Promise
            // (IfAbruptRejectPromise), а не бросить синхронно.
            // EN: ToString(specifier) runs inside the module manager: a
            // conversion error must reject the returned Promise
            // (IfAbruptRejectPromise), not throw synchronously.
            Push(FOnDynamicImport(V, AProto.ModuleSpecifier, V2));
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
            // Снять resource, разрешить метод по hint (A=0 sync @@dispose,
            // A<>0 async @@asyncDispose с fallback на @@dispose) и положить
            // Method, Flag (True — выбран @@asyncDispose).
            // EN: Pop resource, resolve dispose method by hint (A=0 sync
            // @@dispose, A<>0 async @@asyncDispose with @@dispose fallback)
            // and push Method, Flag (True when @@asyncDispose was selected).
            V := Pop;
            if (V = nil) or V.IsUndefined or V.IsNull then
            begin
              V3 := FHeap.Undefined;
              UsingFlag := False;
            end
            else
            begin
              if not V.IsObject then
                ThrowError('TypeError: using resource is not an object', Line,
                  Col);
              if A = 0 then
              begin
                V3 := TJSObject(V).Get(FHeap.SymbolDispose.StringValue);
                if (V3 = nil) or V3.IsUndefined or V3.IsNull then
                  ThrowError('TypeError: using resource has no Symbol.dispose method',
                    Line, Col);
                if not (V3 is TJSFunction) then
                  ThrowError('TypeError: Symbol.dispose is not a function',
                    Line, Col);
                UsingFlag := False;
              end
              else
              begin
                V2 := TJSObject(V).Get(FHeap.SymbolAsyncDispose.StringValue);
                if (V2 <> nil) and (not V2.IsUndefined) and (not V2.IsNull) then
                begin
                  if not (V2 is TJSFunction) then
                    ThrowError('TypeError: Symbol.asyncDispose is not a function',
                      Line, Col);
                  V3 := V2;
                  UsingFlag := True;
                end
                else
                begin
                  V2 := TJSObject(V).Get(FHeap.SymbolDispose.StringValue);
                  if (V2 = nil) or V2.IsUndefined or V2.IsNull then
                    ThrowError('TypeError: using resource has no dispose method',
                      Line, Col);
                  if not (V2 is TJSFunction) then
                    ThrowError('TypeError: Symbol.dispose is not a function',
                      Line, Col);
                  V3 := V2;
                  UsingFlag := False;
                end;
              end;
            end;
            Push(V3);
            Push(FHeap.NewBoolean(UsingFlag));
          end;
        opUsingDispose:
          begin
            // Стек: HasPending, PendingError, Resource, Method, Flag (сверху).
            // EN: Stack: HasPending, PendingError, Resource, Method, Flag (top).
            V := Pop; // Flag (ignored for sync dispose)
            V3 := Pop; // Method
            Obj := Pop; // Resource
            V2 := Pop; // PendingError
            HasPendingVal := Pop;
            HasPending := (HasPendingVal <> nil) and HasPendingVal.ToBoolean;
            if HasPending and (V2 = nil) then
              V2 := FHeap.Undefined;
            if (Obj <> nil) and (not Obj.IsUndefined) and (not Obj.IsNull) then
            begin
              try
                if not (V3 is TJSFunction) then
                  ThrowError('TypeError: Symbol.dispose is not a function',
                    Line, Col);
                Args := AcquireArgsList;
                try
                  V3 := CallFunction(TJSFunction(V3), Obj, Args, False);
                finally
                  ReleaseArgsList(Args);
                end;
              except
                on Ex: EJSThrow do
                begin
                  if not HasPending then
                    raise;
                  if Ex.Value <> nil then
                    V := Ex.Value
                  else
                    V := ErrorValueForMessage(Ex.Message);
                  V := MakeSuppressedError(V, V2);
                  ResolveCurrentLine(Line, Col);
                  raise EJSThrow.Create('uncaught exception', V, Line, Col);
                end;
              end;
            end;
          end;
        opUsingDisposeAsync:
          begin
            // Стек: HasPending, PendingError, Resource, Method, Flag (сверху).
            // Flag=True — await результата @@asyncDispose; False — sync
            // fallback @@dispose, результат игнорируется (компилятор ждёт
            // undefined через opAwait).
            // EN: Stack: HasPending, PendingError, Resource, Method, Flag (top).
            // Flag=True awaits the @@asyncDispose result; False is the sync
            // @@dispose fallback whose result is ignored (the compiler awaits
            // undefined via opAwait).
            V := Pop; // Flag
            V3 := Pop; // Method
            Obj := Pop; // Resource
            V2 := Pop; // PendingError
            HasPendingVal := Pop;
            HasPending := (HasPendingVal <> nil) and HasPendingVal.ToBoolean;
            if HasPending and (V2 = nil) then
              V2 := FHeap.Undefined;
            if (Obj = nil) or Obj.IsUndefined or Obj.IsNull then
              Push(FHeap.Undefined)
            else
            begin
              try
                if not (V3 is TJSFunction) then
                  ThrowError('TypeError: Symbol.dispose is not a function',
                    Line, Col);
                Args := AcquireArgsList;
                try
                  Src := CallFunction(TJSFunction(V3), Obj, Args, False);
                finally
                  ReleaseArgsList(Args);
                end;
                if (V <> nil) and V.ToBoolean then
                begin
                  PromiseVal := AsyncHost.AsyncNewPromise;
                  DisposeState := TJSAsyncDisposeState.Create(FHeap,
                    FHeap.ObjectPrototype, PromiseVal, V2, HasPending);
                  FHeap.Register(DisposeState);
                  Src := AsyncHost.AsyncResolveValue(Src);
                  DisposeState.AwaitPromise := Src;
                  Fn := FHeap.NewNativeFunction('', 1, @AsyncDisposeFulfilled,
                    DisposeState);
                  Fn.DefineDataProperty('@@async', DisposeState, False, False,
                    False);
                  DisposeR := FHeap.NewNativeFunction('', 1,
                    @AsyncDisposeRejected, DisposeState);
                  DisposeR.DefineDataProperty('@@async', DisposeState, False,
                    False, False);
                  AsyncHost.AsyncThen(Src, Fn, DisposeR);
                  Push(PromiseVal);
                end
                else
                begin
                  // Sync fallback: результат @@dispose не ожидается.
                  // EN: Sync fallback: the @@dispose result is not awaited.
                  Push(FHeap.Undefined);
                end;
              except
                on Ex: EJSThrow do
                begin
                  if Ex.Value <> nil then
                    Obj := Ex.Value
                  else
                    Obj := ErrorValueForMessage(Ex.Message);
                  PromiseVal := AsyncHost.AsyncNewPromise;
                  if not HasPending then
                    AsyncHost.AsyncSettle(PromiseVal, Obj, True)
                  else
                    AsyncHost.AsyncSettle(PromiseVal,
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
            Frame.ReturnHasExpression := A <> 0;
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
                    raise EJSThrow.Create(
                      'ReferenceError: this is not initialized',
                      ErrorValueForRealm(FCurrentCallerRealm,
                        'ReferenceError: this is not initialized'), Line, Col);
                  Result := Frame.ThisBox.Value;
                end
                else
                  Result := Frame.ThisValue;
              end
              else if not Result.IsObject then
                Frame.DerivedReturnInvalid := True;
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
      PrevOp := Op;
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
        H := FindHandler(AProto, PC, Frame.Suppressions);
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
          H := FindHandler(AProto, PC, Frame.Suppressions);
        end;
        // Исключение покинуло cleanup-контекст, если обработчик внешний:
        // снимаем соответствующие записи подавления, чтобы не влиять на
        // последующие try/catch в этом же кадре.
        // EN: An outer handler means the exception left the cleanup context;
        // drop escaped suppression entries so later try/catch are unaffected.
        if Frame.Suppressions <> nil then
          while Frame.Suppressions.Count > 0 do
          begin
            SupEntry := Frame.Suppressions.LastEntry;
            if SupEntry.Kind = cskLoop then
              Frame.Suppressions.PopEntry
            else if H.TryId < SupEntry.Value then
              Frame.Suppressions.PopEntry
            else
              Break;
          end;
        while (Frame.EnvStack <> nil) and
          (Frame.EnvStack.Count > H.ScopeDepth) do
        begin
          if (Frame.SimpleCatches <> nil) and (Frame.Env <> nil) then
            Frame.SimpleCatches.RemoveEnv(Frame.Env);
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
  if FHeap.CurrentRealm.GeneratorPrototype <> nil then
    Exit;
  Base := FHeap.IteratorPrototype;
  if Base = nil then
    Base := FHeap.ObjectPrototype;
  FHeap.CurrentRealm.GeneratorPrototype := FHeap.NewObject(Base);
  FHeap.CurrentRealm.GeneratorPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 1, @GeneratorNext, nil), True, False, True);
  FHeap.CurrentRealm.GeneratorPrototype.DefineDataProperty('return',
    FHeap.NewNativeFunction('return', 1, @GeneratorReturn, nil), True, False, True);
  FHeap.CurrentRealm.GeneratorPrototype.DefineDataProperty('throw',
    FHeap.NewNativeFunction('throw', 1, @GeneratorThrow, nil), True, False, True);
  FHeap.CurrentRealm.GeneratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('Generator'),
    False, False, True);

  // %GeneratorFunction% и %GeneratorFunction.prototype%: цепочка
  // generator-функция -> GeneratorFunction.prototype -> Function.prototype.
  // EN: %GeneratorFunction% and %GeneratorFunction.prototype%: generator
  // function -> GeneratorFunction.prototype -> Function.prototype.
  FHeap.CurrentRealm.GeneratorFunctionPrototype := FHeap.NewObject(FHeap.FunctionPrototype);
  FHeap.CurrentRealm.GeneratorFunction := FHeap.NewNativeFunction('GeneratorFunction', 1,
    @GeneratorFunctionConstructor, nil);
  FHeap.CurrentRealm.GeneratorFunction.IsConstructor := True;
  FHeap.CurrentRealm.GeneratorFunction.DeferPrototypeLookup := True;
  if FHeap.Global <> nil then
  begin
    Ctor := FHeap.Global.Get('Function');
    if Ctor is TJSObject then
      FHeap.CurrentRealm.GeneratorFunction.Prototype := TJSObject(Ctor);
  end;
  FHeap.CurrentRealm.GeneratorFunction.DefineDataProperty('prototype',
    FHeap.CurrentRealm.GeneratorFunctionPrototype, False, False, False);
  FHeap.CurrentRealm.GeneratorFunctionPrototype.DefineDataProperty('constructor',
    FHeap.CurrentRealm.GeneratorFunction, False, False, True);
  FHeap.CurrentRealm.GeneratorFunctionPrototype.DefineDataProperty('prototype',
    FHeap.CurrentRealm.GeneratorPrototype, False, False, True);
  FHeap.CurrentRealm.GeneratorFunctionPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('GeneratorFunction'),
    False, False, True);
  FHeap.CurrentRealm.GeneratorPrototype.DefineDataProperty('constructor',
    FHeap.CurrentRealm.GeneratorFunctionPrototype, False, False, True);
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
  if FHeap.CurrentRealm.AsyncGeneratorPrototype <> nil then
    Exit;
  FHeap.CurrentRealm.AsyncIteratorPrototype := FHeap.NewObject(FHeap.ObjectPrototype);
  FHeap.CurrentRealm.AsyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolAsyncIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.asyncIterator]', 0,
      @AsyncGeneratorSelf, nil), True, False, True);
  FHeap.CurrentRealm.AsyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolAsyncDispose.StringValue,
    FHeap.NewNativeFunction('[Symbol.asyncDispose]', 0,
      @AsyncIteratorAsyncDispose, nil), True, False, True);
  FHeap.CurrentRealm.AsyncGeneratorPrototype := FHeap.NewObject(FHeap.CurrentRealm.AsyncIteratorPrototype);
  FHeap.CurrentRealm.AsyncGeneratorPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 1, @AsyncGeneratorNext, nil),
    True, False, True);
  FHeap.CurrentRealm.AsyncGeneratorPrototype.DefineDataProperty('return',
    FHeap.NewNativeFunction('return', 1, @AsyncGeneratorReturn, nil),
    True, False, True);
  FHeap.CurrentRealm.AsyncGeneratorPrototype.DefineDataProperty('throw',
    FHeap.NewNativeFunction('throw', 1, @AsyncGeneratorThrow, nil),
    True, False, True);
  FHeap.CurrentRealm.AsyncGeneratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('AsyncGenerator'),
    False, False, True);
  FHeap.CurrentRealm.AsyncGeneratorFunctionPrototype := FHeap.NewObject(FHeap.FunctionPrototype);
  FHeap.CurrentRealm.AsyncGeneratorFunction := FHeap.NewNativeFunction('AsyncGeneratorFunction',
    1, @AsyncGeneratorConstructor, nil);
  FHeap.CurrentRealm.AsyncGeneratorFunction.IsConstructor := True;
  FHeap.CurrentRealm.AsyncGeneratorFunction.DeferPrototypeLookup := True;
  if FHeap.Global <> nil then
  begin
    Ctor := FHeap.Global.Get('Function');
    if Ctor is TJSObject then
      FHeap.CurrentRealm.AsyncGeneratorFunction.Prototype := TJSObject(Ctor);
  end;
  FHeap.CurrentRealm.AsyncGeneratorFunction.DefineDataProperty('prototype',
    FHeap.CurrentRealm.AsyncGeneratorFunctionPrototype, False, False, False);
  FHeap.CurrentRealm.AsyncGeneratorFunctionPrototype.DefineDataProperty('prototype',
    FHeap.CurrentRealm.AsyncGeneratorPrototype, False, False, True);
  FHeap.CurrentRealm.AsyncGeneratorFunctionPrototype.DefineDataProperty('constructor',
    FHeap.CurrentRealm.AsyncGeneratorFunction, False, False, True);
  FHeap.CurrentRealm.AsyncGeneratorFunctionPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('AsyncGeneratorFunction'),
    False, False, True);
  FHeap.CurrentRealm.AsyncGeneratorPrototype.DefineDataProperty('constructor',
    FHeap.CurrentRealm.AsyncGeneratorFunctionPrototype, False, False, True);
end;

function TJSVM.CreateAsyncGeneratorFromSource(const AParams,
  ABody: UnicodeString): TJSValue;
var
  Name: UnicodeString;
  Source: UnicodeString;
  Proto: TJSFunctionCode;
begin
  ValidateFunctionParams(AParams);
  Inc(FHelperCounter);
  Name := '$asyncgenfn' + UnicodeString(IntToStr(FHelperCounter));
  Source := 'var ' + Name + ' = async function*(' + AParams +
    #10 + ') {' + #10 + ABody + #10 + '};';
  if FHeap.CurrentRealm <> nil then
    EvalInEnv(Source, FHeap.CurrentRealm.GlobalEnv, '<AsyncGeneratorFunction>')
  else
    EvalInEnv(Source, FGlobalEnv, '<AsyncGeneratorFunction>');
  Result := FHeap.Global.Get(Name);
  if Result is TJSFunction then
  begin
    TJSFunction(Result).DefineDataProperty('name',
      FHeap.NewString('anonymous'), False, False, True);
    Proto := TJSFunction(Result).Proto;
    if Proto <> nil then
      Proto.SourceText := 'async function* anonymous(' + AParams + #10 +
        ') {' + #10 + ABody + #10 + '}';
  end;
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
  if FHeap.NativeConstructing and (Result is TJSFunction) then
    TJSObject(Result).Prototype := FHeap.GetPrototypeFromConstructor(
      FHeap.NativeNewTarget, TJSObject(Result).Prototype);
end;

procedure TJSVM.EnsureAsyncFunctionPrototype;
var
  Ctor: TJSValue;
begin
  if FHeap.CurrentRealm.AsyncFunctionPrototype <> nil then
    Exit;
  FHeap.CurrentRealm.AsyncFunctionPrototype := FHeap.NewObject(FHeap.FunctionPrototype);
  FHeap.CurrentRealm.AsyncFunction := FHeap.NewNativeFunction('AsyncFunction', 1,
    @AsyncFunctionConstructor, nil);
  FHeap.CurrentRealm.AsyncFunction.IsConstructor := True;
  FHeap.CurrentRealm.AsyncFunction.DeferPrototypeLookup := True;
  if FHeap.Global <> nil then
  begin
    Ctor := FHeap.Global.Get('Function');
    if Ctor is TJSObject then
      FHeap.CurrentRealm.AsyncFunction.Prototype := TJSObject(Ctor);
  end;
  FHeap.CurrentRealm.AsyncFunction.DefineDataProperty('prototype', FHeap.CurrentRealm.AsyncFunctionPrototype,
    False, False, False);
  FHeap.CurrentRealm.AsyncFunctionPrototype.DefineDataProperty('constructor', FHeap.CurrentRealm.AsyncFunction,
    False, False, True);
  FHeap.CurrentRealm.AsyncFunctionPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('AsyncFunction'),
    False, False, True);
end;

function TJSVM.CreateAsyncFunctionFromSource(const AParams,
  ABody: UnicodeString): TJSValue;
var
  Name: UnicodeString;
  Source: UnicodeString;
  Proto: TJSFunctionCode;
begin
  ValidateFunctionParams(AParams);
  Inc(FHelperCounter);
  Name := '$asyncfn' + UnicodeString(IntToStr(FHelperCounter));
  Source := 'var ' + Name + ' = async function(' + AParams +
    #10 + ') {' + #10 + ABody + #10 + '};';
  if FHeap.CurrentRealm <> nil then
    EvalInEnv(Source, FHeap.CurrentRealm.GlobalEnv, '<AsyncFunction>')
  else
    EvalInEnv(Source, FGlobalEnv, '<AsyncFunction>');
  Result := FHeap.Global.Get(Name);
  if Result is TJSFunction then
  begin
    TJSFunction(Result).DefineDataProperty('name',
      FHeap.NewString('anonymous'), False, False, True);
    Proto := TJSFunction(Result).Proto;
    if Proto <> nil then
      Proto.SourceText := 'async function anonymous(' + AParams + #10 +
        ') {' + #10 + ABody + #10 + '}';
  end;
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
  if FHeap.NativeConstructing and (Result is TJSFunction) then
    TJSObject(Result).Prototype := FHeap.GetPrototypeFromConstructor(
      FHeap.NativeNewTarget, TJSObject(Result).Prototype);
end;

procedure TJSVM.EnsureAsyncFromSyncPrototype;
begin
  if FHeap.CurrentRealm.AsyncFromSyncIteratorPrototype <> nil then
    Exit;
  FHeap.CurrentRealm.AsyncFromSyncIteratorPrototype := FHeap.NewObject(FHeap.ObjectPrototype);
  FHeap.CurrentRealm.AsyncFromSyncIteratorPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 1, @AsyncFromSyncNext, nil), True, False, True);
  FHeap.CurrentRealm.AsyncFromSyncIteratorPrototype.DefineDataProperty('return',
    FHeap.NewNativeFunction('return', 1, @AsyncFromSyncReturn, nil), True, False, True);
  FHeap.CurrentRealm.AsyncFromSyncIteratorPrototype.DefineDataProperty('throw',
    FHeap.NewNativeFunction('throw', 1, @AsyncFromSyncThrow, nil), True, False, True);
  FHeap.CurrentRealm.AsyncFromSyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolAsyncIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.asyncIterator]', 0, @AsyncFromSyncSelf, nil),
    True, False, True);
  FHeap.CurrentRealm.AsyncFromSyncIteratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('Async-from-Sync Iterator'),
    False, False, True);
end;

function TJSVM.GetAsyncIterator(const AValue: TJSValue): TJSValue;
var
  M, Iter, NextMethod: TJSValue;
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
  // GetIteratorFromMethod: next читается и валидируется один раз; обёртка
  // хранит iterator record и использует его на каждом шаге AsyncFromSyncCall.
  // EN: GetIteratorFromMethod reads and validates next once; the wrapper stores
  // the iterator record and AsyncFromSyncCall uses it on every step.
  NextMethod := GetPropertyValue(Iter, 'next');
  if not (NextMethod is TJSFunction) then
    ThrowError('TypeError: iterator.next is not a function', 0, 0);
  EnsureAsyncFromSyncPrototype;
  Wrapper := TJSAsyncFromSyncIterator.Create(FHeap,
    FHeap.CurrentRealm.AsyncFromSyncIteratorPrototype, Iter, NextMethod);
  FHeap.Register(Wrapper);
  Result := Wrapper;
end;

// Закрывает sync-iterator при throw-completion (IteratorClose): ошибка
// get/вызова return или не-объектный результат возврата заменяют исходную
// ошибку только когда это предусмотрено IteratorClose.
// EN: Closes a sync iterator for a throw completion (IteratorClose): errors
// while getting/calling return or a non-object result replace the original
// error only as prescribed by IteratorClose.
function TJSVM.AsyncFromSyncCloseThrow(const AIterator: TJSValue;
  const AError: TJSValue): TJSValue;
var
  M, R: TJSValue;
  Args: TJSValueList;
begin
  Result := AError;
  if (AIterator = nil) or (not AIterator.IsObject) then
    Exit;
  try
    M := GetPropertyValue(AIterator, 'return');
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        Exit(E.Value);
      Exit(ErrorValueForMessage(E.Message));
    end;
  end;
  if M.IsUndefined or M.IsNull then
    Exit;
  if not (M is TJSFunction) then
    Exit(ErrorValueForMessage('TypeError: iterator.return is not a function'));
  Args := TJSValueList.Create;
  try
    try
      R := CallFunction(TJSFunction(M), AIterator, Args, False);
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          Exit(E.Value);
        Exit(ErrorValueForMessage(E.Message));
      end;
    end;
  finally
    Args.Free;
  end;
  // Throw-completion возвращает исходную ошибку до проверки объектности
  // результата return().
  // EN: A throw completion returns the original error before the result of
  // return() is checked for objectness.
  if not R.IsObject then
    Exit(AError);
end;

// Закрывает sync-iterator при normal-completion (IteratorClose). Возвращает
// nil при успешном закрытии либо JS-значение ошибки.
// EN: Closes a sync iterator for a normal completion (IteratorClose). Returns
// nil on success or the JS error value.
function TJSVM.AsyncFromSyncCloseNoThrow(const AIterator: TJSValue): TJSValue;
var
  M, R: TJSValue;
  Args: TJSValueList;
begin
  Result := nil;
  if (AIterator = nil) or (not AIterator.IsObject) then
    Exit;
  try
    M := GetPropertyValue(AIterator, 'return');
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        Exit(E.Value);
      Exit(ErrorValueForMessage(E.Message));
    end;
  end;
  if M.IsUndefined or M.IsNull then
    Exit;
  if not (M is TJSFunction) then
    Exit(ErrorValueForMessage('TypeError: iterator.return is not a function'));
  Args := TJSValueList.Create;
  try
    try
      R := CallFunction(TJSFunction(M), AIterator, Args, False);
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          Exit(E.Value);
        Exit(ErrorValueForMessage(E.Message));
      end;
    end;
  finally
    Args.Free;
  end;
  if not R.IsObject then
    Exit(ErrorValueForMessage('TypeError: iterator.return did not return an object'));
end;

// %AsyncFromSyncIteratorPrototype%.next/return/throw:
// - next использует закэшированный syncIteratorRecord.[[NextMethod]];
// - return/throw читают метод динамически через GetMethod;
// - аргумент передаётся только когда он присутствует (AHasArg);
// - любая abrupt completion отклоняет result Promise, а не бросает синхронно;
// - при abrupt completion continuation с done=false и closeOnRejection
//   закрывает sync iterator (IteratorClose).
// EN: %AsyncFromSyncIteratorPrototype%.next/return/throw: next uses the cached
// next method; return/throw read their method dynamically; the argument is
// passed only when present; abrupt completions reject the result Promise
// instead of throwing synchronously; continuation failures with done=false
// close the sync iterator.
function TJSVM.AsyncFromSyncCall(AIterator: TJSValue;
  const AMethod: UnicodeString; const AArg: TJSValue; AHasArg: Boolean;
  out AResultPromise: TJSValue): TJSValue;
var
  Source, NextMethod, M, R, Value, ErrVal: TJSValue;
  Args: TJSValueList;
  State: TJSAsyncFromSyncState;
  OnValue, OnReject: TJSFunction;
  Done: Boolean;
  HasMethod: Boolean;
begin
  AResultPromise := AsyncHost.AsyncNewPromise;
  if not (AIterator is TJSAsyncFromSyncIterator) then
  begin
    AsyncHost.AsyncSettle(AResultPromise,
      ErrorValueForMessage('TypeError: incompatible async iterator'), True);
    Exit(AResultPromise);
  end;
  Source := TJSAsyncFromSyncIterator(AIterator).Source;
  NextMethod := TJSAsyncFromSyncIterator(AIterator).NextMethod;
  M := nil;
  HasMethod := False;
  try
    if AMethod = 'next' then
    begin
      M := NextMethod;
      HasMethod := True;
    end
    else
    begin
      M := GetPropertyValue(Source, AMethod);
      HasMethod := True;
    end;
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        AsyncHost.AsyncSettle(AResultPromise, E.Value, True)
      else
        AsyncHost.AsyncSettle(AResultPromise,
          ErrorValueForMessage(E.Message), True);
      Exit(AResultPromise);
    end;
  end;
  if HasMethod and (M.IsUndefined or M.IsNull) then
  begin
    if AMethod = 'return' then
    begin
      R := MakeGeneratorResult(AArg, True);
      if not AHasArg then
        R := MakeGeneratorResult(FHeap.Undefined, True);
      AsyncHost.AsyncSettle(AResultPromise, R, False);
    end
    else if AMethod = 'throw' then
    begin
      // Нет throw: закрыть итератор с normal completion и отклонить TypeError
      // либо ошибкой закрытия (IteratorClose).
      // EN: Missing throw: close the iterator with a normal completion and
      // reject with TypeError or the closing error (IteratorClose).
      ErrVal := AsyncFromSyncCloseNoThrow(Source);
      if ErrVal = nil then
        ErrVal := ErrorValueForMessage(
          'TypeError: iterator does not have a throw method');
      AsyncHost.AsyncSettle(AResultPromise, ErrVal, True);
    end
    else
      AsyncHost.AsyncSettle(AResultPromise,
        ErrorValueForMessage('TypeError: iterator method is not a function'), True);
    Exit(AResultPromise);
  end;
  if not (M is TJSFunction) then
  begin
    AsyncHost.AsyncSettle(AResultPromise,
      ErrorValueForMessage('TypeError: iterator method is not a function'), True);
    Exit(AResultPromise);
  end;
  Args := TJSValueList.Create;
  try
    if AHasArg then
      Args.AddValue(AArg);
    try
      R := CallFunction(TJSFunction(M), Source, Args, False);
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          AsyncHost.AsyncSettle(AResultPromise, E.Value, True)
        else
          AsyncHost.AsyncSettle(AResultPromise,
            ErrorValueForMessage(E.Message), True);
        Exit(AResultPromise);
      end;
    end;
  finally
    Args.Free;
  end;
  if not R.IsObject then
  begin
    AsyncHost.AsyncSettle(AResultPromise,
      ErrorValueForMessage('TypeError: iterator result is not object'), True);
    Exit(AResultPromise);
  end;
  try
    Done := TJSObject(R).Get('done').ToBoolean;
    Value := TJSObject(R).Get('value');
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        AsyncHost.AsyncSettle(AResultPromise, E.Value, True)
      else
        AsyncHost.AsyncSettle(AResultPromise,
          ErrorValueForMessage(E.Message), True);
      Exit(AResultPromise);
    end;
  end;
  State := TJSAsyncFromSyncState.Create(FHeap, FHeap.ObjectPrototype,
    AResultPromise, Source, Done, True);
  FHeap.Register(State);
  OnValue := FHeap.NewNativeFunction('', 1, @AsyncFromSyncValue, Pointer(State));
  OnValue.DefineDataProperty('@@async', State, False, False, False);
  OnReject := FHeap.NewNativeFunction('', 1, @AsyncFromSyncReject, Pointer(State));
  OnReject.DefineDataProperty('@@async', State, False, False, False);
  try
    ErrVal := AsyncHost.AsyncResolveValue(Value);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        ErrVal := E.Value
      else
        ErrVal := ErrorValueForMessage(E.Message);
      if (not Done) and State.CloseOnRejection then
        ErrVal := AsyncFromSyncCloseThrow(Source, ErrVal);
      AsyncHost.AsyncSettle(AResultPromise, ErrVal, True);
      Exit(AResultPromise);
    end;
  end;
  State.AwaitPromise := ErrVal;
  AsyncHost.AsyncThen(ErrVal, OnValue, OnReject);
  Result := AResultPromise;
end;

function TJSVM.AsyncFromSyncNext(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value, P: TJSValue;
  HasArg: Boolean;
begin
  HasArg := (AArgs <> nil) and (AArgs.Count > 0);
  Value := FHeap.Undefined;
  if HasArg then
    Value := AArgs.ValueAt(0);
  Result := AsyncFromSyncCall(AThis, 'next', Value, HasArg, P);
end;

function TJSVM.AsyncFromSyncReturn(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value, P: TJSValue;
  HasArg: Boolean;
begin
  HasArg := (AArgs <> nil) and (AArgs.Count > 0);
  Value := FHeap.Undefined;
  if HasArg then
    Value := AArgs.ValueAt(0);
  Result := AsyncFromSyncCall(AThis, 'return', Value, HasArg, P);
end;

function TJSVM.AsyncFromSyncThrow(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Value, P: TJSValue;
  HasArg: Boolean;
begin
  HasArg := (AArgs <> nil) and (AArgs.Count > 0);
  Value := FHeap.Undefined;
  if HasArg then
    Value := AArgs.ValueAt(0);
  Result := AsyncFromSyncCall(AThis, 'throw', Value, HasArg, P);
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
  AsyncHost.AsyncSettle(State.ResultPromise, R, False);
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
  if (not State.Done) and State.CloseOnRejection then
    Value := AsyncFromSyncCloseThrow(State.SyncIterator, Value);
  State.AwaitPromise := nil;
  AsyncHost.AsyncSettle(State.ResultPromise, Value, True);
  Result := FHeap.Undefined;
end;

function TJSVM.CreateGeneratorFromSource(const AParams,
  ABody: UnicodeString): TJSValue;
var
  Name: UnicodeString;
  Source: UnicodeString;
  Proto: TJSFunctionCode;
begin
  ValidateFunctionParams(AParams);
  Inc(FHelperCounter);
  Name := '$genfn' + UnicodeString(IntToStr(FHelperCounter));
  Source := 'var ' + Name + ' = function*(' + AParams + #10 + ') {' +
    #10 + ABody + #10 + '};';
  if FHeap.CurrentRealm <> nil then
    EvalInEnv(Source, FHeap.CurrentRealm.GlobalEnv, '<GeneratorFunction>')
  else
    EvalInEnv(Source, FGlobalEnv, '<GeneratorFunction>');
  Result := FHeap.Global.Get(Name);
  if Result is TJSFunction then
  begin
    TJSFunction(Result).DefineDataProperty('name',
      FHeap.NewString('anonymous'), False, False, True);
    Proto := TJSFunction(Result).Proto;
    if Proto <> nil then
      Proto.SourceText := 'function* anonymous(' + AParams + #10 + ') {' +
        #10 + ABody + #10 + '}';
  end;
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
  if FHeap.NativeConstructing and (Result is TJSFunction) then
    TJSObject(Result).Prototype := FHeap.GetPrototypeFromConstructor(
      FHeap.NativeNewTarget, TJSObject(Result).Prototype);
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
  Env := SetupFunctionEnv(AFunction, AArgs, CalleeEnv);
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
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue)
      else if ThisValue.IsSymbol then
        ThisValue := FHeap.NewSymbolObject(ThisValue)
      else if ThisValue.IsBigInt then
        ThisValue := FHeap.NewBigIntObject(ThisValue.StringValue);
    end;
  end;
  Frame := TJSFrame.Create(Proto, AFunction, Env, ThisValue, nil,
    FStack.Length, AArgs);
  try
    Frame.ThisBox := AFunction.ArrowThisBox;
    if CalleeEnv <> nil then
      Frame.VarEnv := CalleeEnv;
    FFrames.AddFrame(Frame);
    RunFrameCore(Frame, True);
    EnsureGeneratorPrototype;
    Prototype := FHeap.CurrentRealm.GeneratorPrototype;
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
      Frame := nil;
    end;
  except
    Frame.Free;
    raise;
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
  Prototype := FHeap.CurrentRealm.AsyncGeneratorPrototype;
  Proto := TJSFunctionProto(AFunction.Proto);
  CalleeEnv := nil;
  Env := SetupFunctionEnv(AFunction, AArgs, CalleeEnv);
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
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue)
      else if ThisValue.IsSymbol then
        ThisValue := FHeap.NewSymbolObject(ThisValue)
      else if ThisValue.IsBigInt then
        ThisValue := FHeap.NewBigIntObject(ThisValue.StringValue);
    end;
  end;
  Frame := TJSFrame.Create(Proto, AFunction, Env, ThisValue,
    AFunction.ArrowNewTarget, FStack.Length, AArgs);
  try
    Frame.ThisBox := AFunction.ArrowThisBox;
    if CalleeEnv <> nil then
      Frame.VarEnv := CalleeEnv;
    FFrames.AddFrame(Frame);
    RunFrameCore(Frame, True);
    EnsureAsyncGeneratorPrototype;
    ProtoVal := AFunction.Get('prototype');
    if ProtoVal is TJSObject then
      Prototype := TJSObject(ProtoVal);
    Gen := TJSAsyncGenerator.Create(FHeap, Prototype, Frame, Self);
    Frame.GeneratorObject := Gen;
    if not Frame.Suspended then
    begin
      Gen.State := gsCompleted;
      Gen.Frame := nil;
      Frame.Free;
      Frame := nil;
    end;
  except
    Frame.Free;
    raise;
  end;
  FHeap.Register(Gen);
  Result := Gen;
end;

function TJSVM.ResumeAsyncGenerator(AGenerator: TJSAsyncGenerator;
  AKind: TJSGeneratorResumeKind; const AValue: TJSValue): TJSValue;
var
  P: TJSValue;
  R: TJSAsyncGeneratorRequest;
begin
  P := AsyncHost.AsyncNewPromise;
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
    AsyncHost.AsyncSettle(ARequest.Promise, ARequest.Value, True)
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
  PendingValue: TJSValue;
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
      AsyncHost.AsyncSettle(ARequest.Promise, ARequest.Value, True);
    ARequest.Free;
    Exit;
  end;
  // AsyncGeneratorAwaitReturn: return-запрос к приостановленному генератору
  // сначала await-ит своё значение; ошибка/отказ возобновляют генератор
  // throw-completion в точке yield (ловится try/catch внутри тела).
  // EN: AsyncGeneratorAwaitReturn: a return request to a suspended generator
  // awaits its value first; rejection/abrupt completion resumes the generator
  // with a throw completion at the yield point (catchable inside the body).
  if (AGenerator.State = gsSuspendedYield) and
    (ARequest.Kind = grkReturn) then
  begin
    AGenerator.State := gsExecuting;
    PendingValue := ARequest.Value;
    ARequest.Free;
    StartAsyncGeneratorReturnAwait(AGenerator, PendingValue);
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
  Ready: Boolean;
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
          AsyncHost.AsyncSettle(P, E.Value, True)
        else
          AsyncHost.AsyncSettle(P, ErrorValueForMessage(E.Message), True);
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
      fskYield:
        StartAsyncGeneratorYieldAwait(AGenerator);
      fskYieldStar, fskAsyncYieldStarYield:
        begin
          AGenerator.State := gsSuspendedYield;
          P := AGenerator.PendingPromise;
          AGenerator.PendingPromise := nil;
          if P <> nil then
            AsyncHost.AsyncSettle(P,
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
    Ready := (Frame.ReturnAwaited) or
      ((not Frame.ReturnHasExpression) and V.IsUndefined);
    Frame.Free;
    if P <> nil then
    begin
      if Ready then
        AsyncHost.AsyncSettle(P, MakeGeneratorResult(V, True), False)
      else
        SettleAsyncGeneratorResult(P, V);
    end;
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
    ValuePromise := AsyncHost.AsyncResolveValue(AValue);
    State := TJSAsyncFromSyncState.Create(FHeap, FHeap.ObjectPrototype,
      APromise, nil, True, False);
    FHeap.Register(State);
    State.AwaitPromise := ValuePromise;
    OnValue := FHeap.NewNativeFunction('', 1, @AsyncFromSyncValue,
      Pointer(State));
    OnValue.DefineDataProperty('@@async', State, False, False, False);
    OnReject := FHeap.NewNativeFunction('', 1, @AsyncFromSyncReject,
      Pointer(State));
    OnReject.DefineDataProperty('@@async', State, False, False, False);
    AsyncHost.AsyncThen(ValuePromise, OnValue, OnReject);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        AsyncHost.AsyncSettle(APromise, E.Value, True)
      else
        AsyncHost.AsyncSettle(APromise,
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
    AwaitPromise := AsyncHost.AsyncResolveValue(
      AGenerator.Frame.SuspendValue);
    AGenerator.AwaitPromise := AwaitPromise;
    OnValue := FHeap.NewNativeFunction('', 1, @AsyncGeneratorFulfilled,
      Pointer(AGenerator));
    OnValue.DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
    OnReject := FHeap.NewNativeFunction('', 1, @AsyncGeneratorRejected,
      Pointer(AGenerator));
    OnReject.DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
    AsyncHost.AsyncThen(AwaitPromise, OnValue, OnReject);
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
          AsyncHost.AsyncSettle(P, E.Value, True)
        else
          AsyncHost.AsyncSettle(P, ErrorValueForMessage(E.Message), True);
      end;
      ProcessAsyncGeneratorQueue(AGenerator);
    end;
  end;
end;

procedure TJSVM.StartAsyncGeneratorYieldAwait(AGenerator: TJSAsyncGenerator);
var
  AwaitPromise: TJSValue;
  OnValue, OnReject: TJSFunction;
  P: TJSValue;
begin
  try
    AwaitPromise := AsyncHost.AsyncResolveValue(
      AGenerator.Frame.SuspendValue);
    AGenerator.AwaitPromise := AwaitPromise;
    AGenerator.AwaitingYield := True;
    OnValue := FHeap.NewNativeFunction('', 1, @AsyncGeneratorFulfilled,
      Pointer(AGenerator));
    OnValue.DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
    OnReject := FHeap.NewNativeFunction('', 1, @AsyncGeneratorRejected,
      Pointer(AGenerator));
    OnReject.DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
    AsyncHost.AsyncThen(AwaitPromise, OnValue, OnReject);
  except
    on E: EJSThrow do
    begin
      P := AGenerator.PendingPromise;
      AGenerator.PendingPromise := nil;
      AGenerator.State := gsCompleted;
      AGenerator.Frame.Free;
      AGenerator.Frame := nil;
      AGenerator.AwaitingYield := False;
      AGenerator.AwaitPromise := nil;
      if P <> nil then
      begin
        if E.Value <> nil then
          AsyncHost.AsyncSettle(P, E.Value, True)
        else
          AsyncHost.AsyncSettle(P, ErrorValueForMessage(E.Message), True);
      end;
      ProcessAsyncGeneratorQueue(AGenerator);
    end;
  end;
end;

// AsyncGeneratorAwaitReturn для приостановленного генератора: резолвит
// return value через PromiseResolve(%Promise%, value) и возобновляет кадр
// return- или throw-completion. Синхронная abrupt completion PromiseResolve
// (например, poisoned constructor) тоже становится throw в точке yield.
// EN: AsyncGeneratorAwaitReturn for a suspended generator: resolves the return
// value via PromiseResolve(%Promise%, value) and resumes the frame with a
// return or throw completion. A synchronous abrupt PromiseResolve (e.g. a
// poisoned constructor) also becomes a throw at the yield point.
procedure TJSVM.StartAsyncGeneratorReturnAwait(AGenerator: TJSAsyncGenerator;
  const AValue: TJSValue);
var
  AwaitPromise, ErrVal: TJSValue;
  OnValue, OnReject: TJSFunction;
begin
  AGenerator.AwaitReturning := True;
  try
    AwaitPromise := AsyncHost.AsyncResolveValue(AValue);
    AGenerator.AwaitPromise := AwaitPromise;
    OnValue := FHeap.NewNativeFunction('', 1,
      @AsyncGeneratorReturnFulfilled, Pointer(AGenerator));
    OnValue.DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
    OnReject := FHeap.NewNativeFunction('', 1,
      @AsyncGeneratorReturnRejected, Pointer(AGenerator));
    OnReject.DefineDataProperty('@@asyncgen', AGenerator, False, False, False);
    AsyncHost.AsyncThen(AwaitPromise, OnValue, OnReject);
  except
    on E: EJSThrow do
    begin
      AGenerator.AwaitReturning := False;
      AGenerator.AwaitPromise := nil;
      if E.Value <> nil then
        ErrVal := E.Value
      else
        ErrVal := ErrorValueForMessage(E.Message);
      if AGenerator.Frame <> nil then
      begin
        AGenerator.Frame.ResumeKind := grkThrow;
        AGenerator.Frame.ResumeValue := ErrVal;
        FFrames.AddFrame(AGenerator.Frame);
        ResumeAsyncGeneratorFrame(AGenerator);
      end;
    end;
  end;
end;

function TJSVM.AsyncGeneratorReturnFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
  Gen: TJSAsyncGenerator;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Gen := TJSAsyncGenerator(AUserData);
  if (not Gen.AwaitReturning) or (Gen.Frame = nil) then
  begin
    Result := FHeap.Undefined;
    Exit;
  end;
  Gen.AwaitReturning := False;
  Gen.AwaitPromise := nil;
  Gen.Frame.ResumeKind := grkReturn;
  Gen.Frame.ResumeValue := Value;
  Gen.Frame.ReturnAwaited := True;
  FFrames.AddFrame(Gen.Frame);
  ResumeAsyncGeneratorFrame(Gen);
  Result := FHeap.Undefined;
end;

function TJSVM.AsyncGeneratorReturnRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
  Gen: TJSAsyncGenerator;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Gen := TJSAsyncGenerator(AUserData);
  if (not Gen.AwaitReturning) or (Gen.Frame = nil) then
  begin
    Result := FHeap.Undefined;
    Exit;
  end;
  Gen.AwaitReturning := False;
  Gen.AwaitPromise := nil;
  Gen.Frame.ResumeKind := grkThrow;
  Gen.Frame.ResumeValue := Value;
  Gen.Frame.ReturnAwaited := False;
  FFrames.AddFrame(Gen.Frame);
  ResumeAsyncGeneratorFrame(Gen);
  Result := FHeap.Undefined;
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
  Value, P: TJSValue;
  Gen: TJSAsyncGenerator;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Gen := TJSAsyncGenerator(AUserData);
  if Gen.AwaitingYield then
  begin
    Gen.AwaitingYield := False;
    Gen.AwaitPromise := nil;
    P := Gen.PendingPromise;
    Gen.PendingPromise := nil;
    Gen.State := gsSuspendedYield;
    if P <> nil then
      AsyncHost.AsyncSettle(P, MakeGeneratorResult(Value, False), False);
    ProcessAsyncGeneratorQueue(Gen);
  end
  else
    ResumeAsyncGeneratorAwait(Gen, Value, False);
  Result := FHeap.Undefined;
end;

function TJSVM.AsyncGeneratorRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Value: TJSValue;
  Gen: TJSAsyncGenerator;
begin
  Value := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Value := AArgs.ValueAt(0);
  Gen := TJSAsyncGenerator(AUserData);
  if Gen.AwaitingYield then
  begin
    Gen.AwaitingYield := False;
    Gen.AwaitPromise := nil;
    if Gen.Frame <> nil then
    begin
      Gen.Frame.ResumeKind := grkThrow;
      Gen.Frame.ResumeValue := Value;
      FFrames.AddFrame(Gen.Frame);
      ResumeAsyncGeneratorFrame(Gen);
    end;
  end
  else
    ResumeAsyncGeneratorAwait(Gen, Value, True);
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
  if AsyncHost = nil then
    raise EJSInternalError.Create('async host is not initialized');
  P := AsyncHost.AsyncNewPromise;
  State := TJSAsyncDisposeState.Create(FHeap, FHeap.ObjectPrototype, P, nil,
    False);
  FHeap.Register(State);
  StateObj := State;
  try
    Ret := O.Get('return');
    if Ret.IsUndefined or Ret.IsNull then
    begin
      AsyncHost.AsyncSettle(P, FHeap.Undefined, False);
      Exit(P);
    end;
    if not (Ret is TJSFunction) then
      raise EJSThrow.Create('TypeError: iterator.return is not a function',
        nil, 0, 0);
    R := TJSFunction(Ret).Call(O, nil);
    Src := AsyncHost.AsyncResolveValue(R);
    AsyncHost.AsyncThen(Src,
      FHeap.NewNativeFunction('', 1, @AsyncDisposeFulfilled, StateObj),
      FHeap.NewNativeFunction('', 1, @AsyncDisposeRejected, StateObj));
  except
    on E: EJSThrow do
      AsyncHost.AsyncSettle(P, E.Value, True);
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
    P := AsyncHost.AsyncNewPromise;
    AsyncHost.AsyncSettle(P,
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
    P := AsyncHost.AsyncNewPromise;
    AsyncHost.AsyncSettle(P,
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
    P := AsyncHost.AsyncNewPromise;
    AsyncHost.AsyncSettle(P,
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
    AsyncHost.AsyncSettle(AContext.Promise, AContext.CompletionValue, False)
  else
    AsyncHost.AsyncSettle(AContext.Promise, AValue, ARejected);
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
  if AsyncHost = nil then
    ThrowError('internal: async host is not configured', 0, 0);
  V := ACompletionPromise;
  if V = nil then
    V := AsyncHost.AsyncNewPromise;
  Frame := TJSFrame.Create(AProto, nil, AEnv, FHeap.Undefined, nil,
    FStack.Length, nil);
  try
    Context := TJSAsyncContext.Create(FHeap, FHeap.ObjectPrototype, Frame, V,
      Self);
    Context.Owner := AOwner;
    Context.CompletionValue := ACompletionValue;
    Context.HasCompletionValue := True;
    Context.OnSettled := AOnSettled;
  except
    Frame.Free;
    raise;
  end;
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
  if AsyncHost = nil then
    ThrowError('internal: async host is not configured', 0, 0);
  Proto := TJSFunctionProto(AFunction.Proto);
  V := AsyncHost.AsyncNewPromise;
  CalleeEnv := nil;
  Env := SetupFunctionEnv(AFunction, AArgs, CalleeEnv);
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
        ThisValue := FHeap.NewBooleanObject(ThisValue.BoolValue)
      else if ThisValue.IsSymbol then
        ThisValue := FHeap.NewSymbolObject(ThisValue)
      else if ThisValue.IsBigInt then
        ThisValue := FHeap.NewBigIntObject(ThisValue.StringValue);
    end;
  end;
  if AFunction.IsArrow then
    Frame := TJSFrame.Create(Proto, AFunction, Env, ThisValue,
      AFunction.ArrowNewTarget, FStack.Length, AArgs)
  else
    Frame := TJSFrame.Create(Proto, AFunction, Env, ThisValue, nil,
      FStack.Length, AArgs);
  try
    Frame.ThisBox := AFunction.ArrowThisBox;
    if CalleeEnv <> nil then
      Frame.VarEnv := CalleeEnv;
    Context := TJSAsyncContext.Create(FHeap, FHeap.ObjectPrototype, Frame, V,
      Self);
  except
    Frame.Free;
    raise;
  end;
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
    AwaitPromise := AsyncHost.AsyncResolveValue(AContext.Frame.SuspendValue);
    AContext.AwaitPromise := AwaitPromise;
    OnFulfilled := FHeap.NewNativeFunction('', 1, @AsyncFulfilled,
      Pointer(AContext));
    OnFulfilled.DefineDataProperty('@@async', AContext, False, False, False);
    OnRejected := FHeap.NewNativeFunction('', 1, @AsyncRejected,
      Pointer(AContext));
    OnRejected.DefineDataProperty('@@async', AContext, False, False, False);
    AsyncHost.AsyncThen(AwaitPromise, OnFulfilled, OnRejected);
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
  IterRec: TJSIteratorRecord;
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
    R := Self.GetIterator(Pop);
    if R is TJSIteratorRecord then
    begin
      IterRec := TJSIteratorRecord(R);
      Iter := IterRec.Iter;
      NextMethod := IterRec.NextMethod;
    end
    else
    begin
      Iter := R;
      NextMethod := GetPropertyValue(Iter, 'next');
    end;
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
  AThisBox: TJSThisBox; ACaller: TJSFunction): TJSValue;
var
  Frame: TJSFrame;
  Base: Integer;
begin
  // Защита от бесконечной рекурсии: вместо нативного stack overflow/segfault
  // бросаем перехватываемый RangeError (как в V8/JSC/SpiderMonkey).
  // EN: Infinite recursion guard: throw a catchable RangeError instead of a
  // native stack overflow/segfault (matching V8/JSC/SpiderMonkey).
  if FFrames.Count >= JSMaxCallDepth then
    raise EJSThrow.Create('RangeError: Maximum call stack size exceeded',
      nil, 0, 0);
  Base := FStack.Length;
  Frame := AcquireFrame(AProto, AFunction, AEnv, AThis, ANewTarget,
    Base, AArgs);
  Frame.CallerFunction := ACaller;
  if AVarEnv <> nil then
    Frame.VarEnv := AVarEnv;
  Frame.ThisBox := AThisBox;
  while True do
  begin
    try
      FFrames.AddFrame(Frame);
      Result := RunFrameCore(Frame, False);
      if Frame.DerivedReturnInvalid then
      begin
        FDerivedReturnInvalidFlag := True;
        Result := FHeap.Undefined;
      end;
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
