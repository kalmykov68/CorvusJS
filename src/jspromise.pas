unit jspromise;
{$mode objfpc}{$H+}

{ jspromise — ES2015 Promise и queueMicrotask.
  Per-realm: PromiseSupport создаётся на каждый realm (PromisePrototype/Ctor в TJSRealm, AsyncHost realm); unhandled-очередь проверяется по всем realm.
  Per-realm: PromiseSupport is created per realm (PromisePrototype/Ctor in TJSRealm, realm AsyncHost); unhandled queue is checked across all realms.
  Назначение: конструктор Promise, then/catch, Promise.resolve/reject/all/race;
  реакции и queueMicrotask выполняются через очередь микрозадач TJSHeap,
  которую движок опустошает на idle-границе (Evaluate/ProcessDeferred).
  Устройство: TJSPromiseObject хранит состояние/значение/список реакций;
  TJSPromiseReaction — TJSObject (GC-трассируется); TJSPromiseClosure держит
  payload нативного callback (promise/реакция/агрегатор) в traced StateObj.
  Resolving functions разделяют [[AlreadyResolved]]; ассимиляция thenable идёт
  через microtask NewPromiseResolveThenableJob (Get(then) синхронно, вызов then
  в очереди), а PromiseResolve(C,x) читает constructor только у Promise и
  переиспользует x при SameValue конструктора. SpeciesConstructor общий для
  then/finally; finally наблюдаемо вызывает then с Then/Catch Finally
  функциями и valueThunk/thrower, а all/allSettled/any пишут индексы через
  CreateDataProperty (без prototype setter-ов) с guard-ом AlreadyCalled.
  `all`/`race` вызывают constructor.resolve и then с прототипа/конструктора,
  а при ошибке закрывают итератор и отклоняют result promise; `any([])`
  отклоняет result promise и при abrupt-ошибке конструирования AggregateError.
  Дополнительно реализует TJSAsyncHost для async/await (реакции без species).
  Связи: создаётся jsengine после jsstdlib; использует jscore/jsvm; без
  фоновых потоков и глобального состояния.
  EN: Purpose: ES2015 Promise constructor, then/catch, Promise.resolve/reject/
  EN: all/race; reactions and queueMicrotask run through TJSHeap's microtask
  EN: queue drained by the engine at idle boundaries.
  EN: Design: TJSPromiseObject holds state/value/reactions; TJSPromiseReaction
  EN: is a traced TJSObject; TJSPromiseClosure keeps native callback payload in
  EN: traced StateObj. Resolving functions share [[AlreadyResolved]]; thenable
  EN: assimilation uses a microtask NewPromiseResolveThenableJob (Get(then) is
  EN: synchronous, the then call is queued), and PromiseResolve(C,x) reads
  EN: constructor only for a Promise and reuses x when the constructor is
  EN: SameValue. SpeciesConstructor is shared by then/finally; finally
  EN: observably invokes then with Then/Catch Finally functions and a
  EN: valueThunk/thrower, while all/allSettled/any create result elements via
  EN: CreateDataProperty (bypassing prototype setters) with AlreadyCalled
  EN: guards. `all`/`race` invoke constructor.resolve and then, closing the
  EN: iterator and rejecting the result promise on abrupt completion.
  EN: Links: created by jsengine after jsstdlib; uses jscore/jsvm; no
  EN: background threads and no global state. }

interface

uses
  SysUtils, Classes, jscore, jsvm;

type
  TJSPromiseState = (jpsPending, jpsFulfilled, jpsRejected);

  TJSPromiseSupport = class;
  TJSPromiseObject = class;

  // per-engine diagnostic: rejected Promise remained unhandled at checkpoint.
  // EN: per-engine diagnostic: a rejected Promise remained unhandled at the
  // checkpoint.
  TJSPromiseUnhandledEvent = procedure(const AReason: TJSValue) of object;

  TJSPromiseReaction = class(TJSObject)
  public
    Source: TJSPromiseObject;
    OnFulfilled: TJSValue;
    OnRejected: TJSValue;
    ResultPromise: TJSValue;
    ResultResolve: TJSValue;
    ResultReject: TJSValue;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSPromiseReactionList = class(TList)
  public
    function ReactionAt(AIndex: Integer): TJSPromiseReaction;
    procedure AddReaction(AReaction: TJSPromiseReaction);
  end;

  TJSPromiseObject = class(TJSObject)
  public
    Owner: TJSPromiseSupport;
    State: TJSPromiseState;
    Value: TJSValue;
    Reactions: TJSPromiseReactionList;
    UnhandledQueued: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    destructor Destroy; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние Promise.all/race: result promise, значения по индексам и
  // счётчик оставшихся. Отдельный TJSObject нужен для трассировки.
  // EN: Promise.all/race state: result promise, indexed values and remaining
  // EN: counter. A dedicated TJSObject makes it traceable.
  TJSPromiseAllState = class(TJSObject)
  public
    ResultPromise: TJSValue;
    Values: TJSValue;
    ResolveFn: TJSValue;
    RejectFn: TJSValue;
    Remaining: Integer;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // NewPromiseCapability(C): result promise/value + captured resolve/reject.
  // EN: NewPromiseCapability(C): result promise/value plus captured resolve/reject.
  TJSPromiseCapability = class(TJSObject)
  public
    Promise: TJSValue;
    Resolve: TJSValue;
    Reject: TJSValue;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние for finally(): onFinally, SpeciesConstructor C и/или исходное
  // value/reason для thunk-функции.
  // EN: finally() state: onFinally, SpeciesConstructor C and/or the original
  // value/reason for the thunk function.
  TJSPromiseFinallyState = class(TJSObject)
  public
    OnFinally: TJSValue;
    Ctor: TJSValue;
    Value: TJSValue;
    Rejected: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSPromiseClosure = class(TJSObject)
  public
    Owner: TJSPromiseSupport;
    StateObj: TJSValue;
    Index: Integer;
    ClosureKind: Integer;
    AlreadyCalled: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Состояние resolving functions promise: общий [[AlreadyResolved]] для
  // resolve/reject, создаваемых CreateResolvingFunctions.
  // EN: Promise resolving-functions state: shared [[AlreadyResolved]] for
  // EN: resolve/reject created by CreateResolvingFunctions.
  TJSPromiseResolvingState = class(TJSObject)
  public
    Promise: TJSValue;
    AlreadyResolved: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // NewPromiseResolveThenableJob: promise, ассимилируемый thenable и его then.
  // EN: NewPromiseResolveThenableJob: promise, thenable being assimilated and
  // EN: its then method.
  TJSPromiseThenableState = class(TJSObject)
  public
    Promise: TJSValue;
    Thenable: TJSValue;
    ThenFn: TJSValue;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSCollectionsPromise = class
  end;

  TJSPromiseSupport = class(TJSAsyncHost)
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FVM: TJSVM;
    FPromisePrototype: TJSObject;
    FCtor: TJSFunction;
    FUnhandled: TJSValueList;
    FOnUnhandledRejection: TJSPromiseUnhandledEvent;
    function SpeciesGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function PromiseConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ThenCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CatchCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ResolveCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RejectCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AllCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RaceCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ExecutorResolve(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ExecutorReject(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CapabilityExecutor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ReactionTask(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ThenableJobTask(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AllFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AllRejected(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RaceFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RaceRejected(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FinallyCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FinallyHandler(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FinallyReturn(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AllSettledCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AllSettledFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AllSettledRejected(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AnyCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AnyFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AnyRejected(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function WithResolversCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function TryCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function QueueMicrotaskCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure DefineNative(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
    function NewConstructor(const AName: AnsiString;
      ACallback: TJSFunctionCallback; APrototype: TJSObject;
      ALength: Integer): TJSFunction;
    function NewPromise: TJSPromiseObject;
    function NewReaction(ASource: TJSPromiseObject;
      const AOnFulfilled, AOnRejected, AResultPromise: TJSValue):
      TJSPromiseReaction;
    function MakeClosure(AKind, AIndex: Integer; const AStateObj: TJSValue;
      ACallback: TJSFunctionCallback; ALength: Integer = 1): TJSFunction;
    procedure EnqueueReaction(AReaction: TJSPromiseReaction);
    procedure RunReaction(AReaction: TJSPromiseReaction);
    procedure TrackUnhandled(APromise: TJSPromiseObject);
    procedure MarkHandled(APromise: TJSPromiseObject);
    procedure FulfillPromise(APromise: TJSPromiseObject;
      const AValue: TJSValue);
    procedure RejectPromise(APromise: TJSPromiseObject;
      const AReason: TJSValue);
    procedure ResolvePromise(APromise: TJSPromiseObject;
      const AResolution: TJSValue);
    procedure CreateResolvingFunctions(APromise: TJSPromiseObject;
      out AResolve, AReject: TJSValue);
    procedure EnqueueThenableJob(APromise: TJSPromiseObject;
      const AThenable, AThenFn: TJSValue);
    function ThenInternal(APromise: TJSPromiseObject;
      const AOnFulfilled, AOnRejected: TJSValue): TJSValue;
    function SpeciesConstructor(AObject: TJSObject): TJSValue;
    function PromiseResolveValue(const ACtor, AValue: TJSValue): TJSValue;
    // NewPromiseCapability(C) по ES2015 25.4.1.5.
    // EN: ES2015 25.4.1.5 NewPromiseCapability(C).
    function NewCapability(const ACtor: TJSValue;
      out ACapability: TJSPromiseCapability): TJSValue;
    function CallCapability(const AFn, AValue: TJSValue): TJSValue;
    function CallCapability2(const AFn, AFirst, ASecond: TJSValue): TJSValue;
    function MakeAggregateError(const AErrors: TJSValue): TJSValue;
    procedure SetResultElement(AArray: TJSArray; AIndex: Integer;
      const AValue: TJSValue);
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
    destructor Destroy; override;
    procedure Setup;
    procedure CheckUnhandledRejections;
    procedure MarkRoots(AHeap: TJSHeap);
    property OnUnhandledRejection: TJSPromiseUnhandledEvent
      read FOnUnhandledRejection write FOnUnhandledRejection;
    function AsyncNewPromise: TJSValue; override;
    function AsyncResolveValue(const AValue: TJSValue): TJSValue; override;
    function AsyncThen(const APromise, AOnFulfilled,
      AOnRejected: TJSValue): TJSValue; override;
    procedure AsyncSettle(const APromise, AValue: TJSValue;
      ARejected: Boolean); override;
  end;

function PromiseArgAt(AArgs: TJSValueList; AIndex: Integer;
  ADefault: TJSValue): TJSValue;

implementation

function PromiseArgAt(AArgs: TJSValueList; AIndex: Integer;
  ADefault: TJSValue): TJSValue;
begin
  if (AArgs <> nil) and (AIndex >= 0) and (AIndex < AArgs.Count) then
    Result := AArgs.ValueAt(AIndex)
  else
    Result := ADefault;
end;

constructor TJSPromiseReaction.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'PromiseReaction');
  Source := nil;
  OnFulfilled := nil;
  OnRejected := nil;
  ResultPromise := nil;
  ResultResolve := nil;
  ResultReject := nil;
end;

procedure TJSPromiseReaction.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Source <> nil then
    AHeap.MarkValue(Source);
  if OnFulfilled <> nil then
    AHeap.MarkValue(OnFulfilled);
  if OnRejected <> nil then
    AHeap.MarkValue(OnRejected);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if ResultResolve <> nil then
    AHeap.MarkValue(ResultResolve);
  if ResultReject <> nil then
    AHeap.MarkValue(ResultReject);
end;

function TJSPromiseReactionList.ReactionAt(AIndex: Integer):
  TJSPromiseReaction;
begin
  Result := TJSPromiseReaction(Items[AIndex]);
end;

procedure TJSPromiseReactionList.AddReaction(AReaction: TJSPromiseReaction);
begin
  inherited Add(Pointer(AReaction));
end;

constructor TJSPromiseObject.Create(AHeap: TJSHeap; APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'Promise');
  Owner := nil;
  State := jpsPending;
  Value := nil;
  Reactions := TJSPromiseReactionList.Create;
  UnhandledQueued := False;
end;

destructor TJSPromiseObject.Destroy;
begin
  // Реакции принадлежат heap и освобождаются GC; список — только индексы.
  // EN: Reactions belong to the heap and are freed by GC; the list only holds
  // EN: pointers.
  Reactions.Free;
  inherited Destroy;
end;

procedure TJSPromiseObject.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
begin
  inherited TraceChildren(AHeap);
  if Value <> nil then
    AHeap.MarkValue(Value);
  for I := 0 to Reactions.Count - 1 do
    AHeap.MarkValue(Reactions.ReactionAt(I));
end;

constructor TJSPromiseAllState.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'PromiseAllState');
  ResultPromise := nil;
  Values := nil;
  ResolveFn := nil;
  RejectFn := nil;
  Remaining := 0;
end;

procedure TJSPromiseAllState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if ResultPromise <> nil then
    AHeap.MarkValue(ResultPromise);
  if Values <> nil then
    AHeap.MarkValue(Values);
  if ResolveFn <> nil then
    AHeap.MarkValue(ResolveFn);
  if RejectFn <> nil then
    AHeap.MarkValue(RejectFn);
end;

constructor TJSPromiseCapability.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'PromiseCapability');
  Promise := nil;
  Resolve := nil;
  Reject := nil;
end;

procedure TJSPromiseCapability.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Promise <> nil then
    AHeap.MarkValue(Promise);
  if Resolve <> nil then
    AHeap.MarkValue(Resolve);
  if Reject <> nil then
    AHeap.MarkValue(Reject);
end;

constructor TJSPromiseFinallyState.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'PromiseFinallyState');
  OnFinally := nil;
  Ctor := nil;
  Value := nil;
  Rejected := False;
end;

procedure TJSPromiseFinallyState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if OnFinally <> nil then
    AHeap.MarkValue(OnFinally);
  if Ctor <> nil then
    AHeap.MarkValue(Ctor);
  if Value <> nil then
    AHeap.MarkValue(Value);
end;

constructor TJSPromiseClosure.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'PromiseClosure');
  Owner := nil;
  StateObj := nil;
  Index := 0;
  ClosureKind := 0;
  AlreadyCalled := False;
end;

procedure TJSPromiseClosure.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if StateObj <> nil then
    AHeap.MarkValue(StateObj);
end;

constructor TJSPromiseResolvingState.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'PromiseResolvingState');
  Promise := nil;
  AlreadyResolved := False;
end;

procedure TJSPromiseResolvingState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Promise <> nil then
    AHeap.MarkValue(Promise);
end;

constructor TJSPromiseThenableState.Create(AHeap: TJSHeap;
  APrototype: TJSObject);
begin
  inherited Create(AHeap, APrototype, 'PromiseThenableState');
  Promise := nil;
  Thenable := nil;
  ThenFn := nil;
end;

procedure TJSPromiseThenableState.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Promise <> nil then
    AHeap.MarkValue(Promise);
  if Thenable <> nil then
    AHeap.MarkValue(Thenable);
  if ThenFn <> nil then
    AHeap.MarkValue(ThenFn);
end;

constructor TJSPromiseSupport.Create(AHeap: TJSHeap; AGlobal: TJSObject;
  AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
  FVM := AVM;
  FUnhandled := TJSValueList.Create;
  FOnUnhandledRejection := nil;
end;

destructor TJSPromiseSupport.Destroy;
begin
  FUnhandled.Free;
  inherited Destroy;
end;

procedure TJSPromiseSupport.DefineNative(AObject: TJSObject;
  const AName: AnsiString; ACallback: TJSFunctionCallback; ALength: Integer;
  AUserData: Pointer);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    AUserData);
  AObject.DefineDataProperty(UnicodeString(AName), Fn, True, False, True);
end;

function TJSPromiseSupport.NewConstructor(const AName: AnsiString;
  ACallback: TJSFunctionCallback; APrototype: TJSObject;
  ALength: Integer): TJSFunction;
begin
  Result := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    Pointer(APrototype));
  Result.IsConstructor := True;
  Result.DefineDataProperty('prototype', APrototype, False, False, False);
  APrototype.DefineDataProperty('constructor', Result, True, False, True);
end;

function TJSPromiseSupport.NewPromise: TJSPromiseObject;
begin
  Result := TJSPromiseObject.Create(FHeap, FPromisePrototype);
  Result.Owner := Self;
  FHeap.Register(Result);
end;

function TJSPromiseSupport.NewReaction(ASource: TJSPromiseObject;
  const AOnFulfilled, AOnRejected, AResultPromise: TJSValue):
  TJSPromiseReaction;
begin
  Result := TJSPromiseReaction.Create(FHeap, FHeap.ObjectPrototype);
  Result.Source := ASource;
  Result.OnFulfilled := AOnFulfilled;
  Result.OnRejected := AOnRejected;
  Result.ResultPromise := AResultPromise;
  FHeap.Register(Result);
end;

// Создаёт нативную функцию с traced-closure в UserData. Скрытое свойство
// @@closure удерживает closure живым, пока жива функция.
// EN: Creates a native function with a traced closure in UserData. The hidden
// EN: @@closure property keeps the closure alive while the function is alive.
function TJSPromiseSupport.MakeClosure(AKind, AIndex: Integer;
  const AStateObj: TJSValue; ACallback: TJSFunctionCallback;
  ALength: Integer): TJSFunction;
var
  Closure: TJSPromiseClosure;
  Fn: TJSFunction;
begin
  Closure := TJSPromiseClosure.Create(FHeap, FHeap.ObjectPrototype);
  Closure.Owner := Self;
  Closure.StateObj := AStateObj;
  Closure.Index := AIndex;
  Closure.ClosureKind := AKind;
  FHeap.Register(Closure);
  Fn := FHeap.NewNativeFunction('', ALength, ACallback, Closure);
  Fn.DefineDataProperty('@@closure', Closure, False, False, False);
  Result := Fn;
end;

procedure TJSPromiseSupport.EnqueueReaction(AReaction: TJSPromiseReaction);
var
  Fn: TJSFunction;
begin
  Fn := MakeClosure(2, 0, AReaction, @ReactionTask);
  FHeap.EnqueueMicrotask(Fn, FHeap.Undefined, nil);
end;

procedure TJSPromiseSupport.RunReaction(AReaction: TJSPromiseReaction);
var
  Cb, V: TJSValue;
  Args: TJSValueList;
  Failed: Boolean;
begin
  if (AReaction.ResultPromise = nil) and (AReaction.ResultResolve = nil) then
    Exit;
  if AReaction.Source.State = jpsFulfilled then
    Cb := AReaction.OnFulfilled
  else
    Cb := AReaction.OnRejected;
  if Cb is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(AReaction.Source.Value);
      Failed := False;
      try
        V := FVM.CallScript(TJSFunction(Cb), FHeap.Undefined, Args);
      except
        on E: EJSThrow do
        begin
          V := E.Value;
          if V = nil then
            V := FVM.MakeErrorValue(E.Message);
          Failed := True;
        end;
      end;
    finally
      Args.Free;
    end;
  end
  else
  begin
    V := AReaction.Source.Value;
    Failed := AReaction.Source.State = jpsRejected;
  end;
  if AReaction.ResultResolve <> nil then
  begin
    if Failed then
      CallCapability(AReaction.ResultReject, V)
    else
      CallCapability(AReaction.ResultResolve, V);
  end
  else if Failed then
    RejectPromise(TJSPromiseObject(AReaction.ResultPromise), V)
  else
    FulfillPromise(TJSPromiseObject(AReaction.ResultPromise), V);
end;

// Rejected Promise без реакций сохраняется как корень до checkpoint; после
// отчёта/добавления обработчика запись снимается.
// EN: A rejected Promise without reactions is kept as a root until the
// checkpoint; after reporting or attaching a handler the entry is removed.
procedure TJSPromiseSupport.TrackUnhandled(APromise: TJSPromiseObject);
begin
  if APromise.UnhandledQueued then
    Exit;
  APromise.UnhandledQueued := True;
  FUnhandled.AddValue(APromise);
end;

procedure TJSPromiseSupport.MarkHandled(APromise: TJSPromiseObject);
var
  I: Integer;
begin
  if not APromise.UnhandledQueued then
    Exit;
  APromise.UnhandledQueued := False;
  for I := 0 to FUnhandled.Count - 1 do
    if FUnhandled.ValueAt(I) = APromise then
    begin
      FUnhandled.Delete(I);
      Exit;
    end;
end;

// Прямое завершение pending Promise значением (FulfillPromise): без Get(then)
// и без ассимиляции. Реакции переводятся в очередь микрозадач.
// EN: Direct completion of a pending Promise with a value (FulfillPromise):
// EN: no Get(then) and no assimilation. Reactions are queued as microtasks.
procedure TJSPromiseSupport.FulfillPromise(APromise: TJSPromiseObject;
  const AValue: TJSValue);
var
  I: Integer;
begin
  if APromise.State <> jpsPending then
    Exit;
  APromise.State := jpsFulfilled;
  APromise.Value := AValue;
  for I := 0 to APromise.Reactions.Count - 1 do
    EnqueueReaction(APromise.Reactions.ReactionAt(I));
  APromise.Reactions.Clear;
end;

// Прямое отклонение pending Promise (RejectPromise): reason не ассимилируется.
// EN: Direct rejection of a pending Promise (RejectPromise): the reason is not
// EN: assimilated.
procedure TJSPromiseSupport.RejectPromise(APromise: TJSPromiseObject;
  const AReason: TJSValue);
var
  I: Integer;
begin
  if APromise.State <> jpsPending then
    Exit;
  APromise.State := jpsRejected;
  APromise.Value := AReason;
  if APromise.Reactions.Count = 0 then
    TrackUnhandled(APromise);
  for I := 0 to APromise.Reactions.Count - 1 do
    EnqueueReaction(APromise.Reactions.ReactionAt(I));
  APromise.Reactions.Clear;
end;

// Promise Resolve Functions (27.2.1.3.2): разрешение pending Promise.
// Эквивалентность promise отклоняется, примитивы выполняют Promise, а объект
// проходит Get(then); callable then планирует NewPromiseResolveThenableJob, а
// не вызывается синхронно. Ошибка Get(then) отклоняет promise исходным
// значением.
// EN: Promise Resolve Functions (27.2.1.3.2): resolving a pending Promise.
// EN: Self-resolution rejects, primitives fulfill, and an object runs
// EN: Get(then); a callable then schedules NewPromiseResolveThenableJob rather
// EN: than being called synchronously. A Get(then) throw rejects the promise
// EN: with the original thrown value.
procedure TJSPromiseSupport.ResolvePromise(APromise: TJSPromiseObject;
  const AResolution: TJSValue);
var
  Res, ThenFn: TJSValue;
begin
  if APromise.State <> jpsPending then
    Exit;
  Res := AResolution;
  if Res = nil then
    Res := FHeap.Undefined;
  if Res = APromise then
  begin
    RejectPromise(APromise, FVM.MakeErrorValue(
      'TypeError: chaining cycle detected for promise'));
    Exit;
  end;
  if not Res.IsObject then
  begin
    FulfillPromise(APromise, Res);
    Exit;
  end;
  try
    ThenFn := TJSObject(Res).Get('then');
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        RejectPromise(APromise, E.Value)
      else
        RejectPromise(APromise, FVM.MakeErrorValue(E.Message));
      Exit;
    end;
  end;
  if ThenFn is TJSFunction then
    EnqueueThenableJob(APromise, Res, ThenFn)
  else
    FulfillPromise(APromise, Res);
end;

// CreateResolvingFunctions: resolve/reject с общим [[AlreadyResolved]].
// EN: CreateResolvingFunctions: resolve/reject sharing [[AlreadyResolved]].
procedure TJSPromiseSupport.CreateResolvingFunctions(
  APromise: TJSPromiseObject; out AResolve, AReject: TJSValue);
var
  S: TJSPromiseResolvingState;
begin
  S := TJSPromiseResolvingState.Create(FHeap, FHeap.ObjectPrototype);
  S.Promise := APromise;
  FHeap.Register(S);
  AResolve := MakeClosure(0, 0, S, @ExecutorResolve, 1);
  AReject := MakeClosure(1, 0, S, @ExecutorReject, 1);
end;

// Ставит NewPromiseResolveThenableJob в FIFO-очередь микрозадач.
// EN: Enqueues NewPromiseResolveThenableJob on the FIFO microtask queue.
procedure TJSPromiseSupport.EnqueueThenableJob(APromise: TJSPromiseObject;
  const AThenable, AThenFn: TJSValue);
var
  S: TJSPromiseThenableState;
  Fn: TJSFunction;
begin
  S := TJSPromiseThenableState.Create(FHeap, FHeap.ObjectPrototype);
  S.Promise := APromise;
  S.Thenable := AThenable;
  S.ThenFn := AThenFn;
  FHeap.Register(S);
  Fn := MakeClosure(3, 0, S, @ThenableJobTask, 0);
  FHeap.EnqueueMicrotask(Fn, FHeap.Undefined, nil);
end;

// SpeciesConstructor(O, %Promise%) (7.3.20): Get(constructor) -> Get(@@species);
// отсутствующий/равный null species даёт %Promise%, не-object constructor
// или не-конструктор species — TypeError.
// EN: SpeciesConstructor(O, %Promise%) (7.3.20): Get(constructor) ->
// Get(@@species); a missing/null species falls back to %Promise%, a
// non-object constructor or non-constructor species throws TypeError.
function TJSPromiseSupport.SpeciesConstructor(AObject: TJSObject): TJSValue;
var
  Ctor, Species: TJSValue;
begin
  Ctor := AObject.Get('constructor');
  if Ctor.IsUndefined then
    Exit(FCtor);
  if (not Ctor.IsObject) or Ctor.IsNull then
    raise EJSThrow.Create('TypeError: promise constructor is not an object',
      nil, 0, 0);
  Species := TJSObject(Ctor).Get(FHeap.SymbolSpecies.StringValue);
  if Species.IsUndefined or Species.IsNull then
    Result := FCtor
  else
    Result := Species;
  if not (Result is TJSFunction) then
    raise EJSThrow.Create('TypeError: promise constructor is not a constructor',
      nil, 0, 0);
  if not TJSFunction(Result).IsConstructor then
    raise EJSThrow.Create('TypeError: promise constructor is not a constructor',
      nil, 0, 0);
end;

function TJSPromiseSupport.ThenInternal(APromise: TJSPromiseObject;
  const AOnFulfilled, AOnRejected: TJSValue): TJSValue;
var
  Ctor, ResultPromise: TJSValue;
  R: TJSPromiseReaction;
  Cap: TJSPromiseCapability;
begin
  // SpeciesConstructor(promise, %Promise%): constructor/species определяют
  // capability результата then().
  // EN: SpeciesConstructor(promise, %Promise%): constructor/species select the
  // EN: capability of the then() result.
  Ctor := SpeciesConstructor(TJSObject(APromise));
  ResultPromise := NewCapability(Ctor, Cap);
  MarkHandled(APromise);
  R := NewReaction(APromise, AOnFulfilled, AOnRejected, ResultPromise);
  R.ResultResolve := Cap.Resolve;
  R.ResultReject := Cap.Reject;
  if APromise.State = jpsPending then
    APromise.Reactions.AddReaction(R)
  else
    EnqueueReaction(R);
  Result := ResultPromise;
end;

// PromiseResolve(C, x) (27.2.4.7.1): если x — Promise с конструктором C,
// возвращает x как есть; иначе создаёт capability(C) и вызывает resolve(x).
// Get(x, "constructor") выполняется только для Promise и может бросить.
// EN: PromiseResolve(C, x) (27.2.4.7.1): if x is a Promise whose constructor
// EN: is C, returns x; otherwise creates capability(C) and calls resolve(x).
// EN: Get(x, "constructor") runs only for a Promise and may throw.
function TJSPromiseSupport.PromiseResolveValue(const ACtor,
  AValue: TJSValue): TJSValue;
var
  Cap: TJSPromiseCapability;
begin
  if AValue is TJSPromiseObject then
    if TJSObject(AValue).Get('constructor') = ACtor then
      Exit(AValue);
  Result := NewCapability(ACtor, Cap);
  CallCapability(Cap.Resolve, AValue);
end;

function TJSPromiseSupport.NewCapability(const ACtor: TJSValue;
  out ACapability: TJSPromiseCapability): TJSValue;
var
  Cap: TJSPromiseCapability;
  Executor: TJSValue;
  Args: TJSValueList;
  P: TJSValue;
begin
  if not (ACtor is TJSFunction) then
    raise EJSThrow.Create('TypeError: Promise capability constructor is not a function',
      nil, 0, 0);
  Cap := TJSPromiseCapability.Create(FHeap, FHeap.ObjectPrototype);
  FHeap.Register(Cap);
  Executor := MakeClosure(7, 0, Cap, @CapabilityExecutor, 2);
  Args := TJSValueList.Create;
  try
    Args.AddValue(Executor);
    P := FVM.ConstructScriptFunction(TJSFunction(ACtor), Args);
  finally
    Args.Free;
  end;
  if not P.IsObject then
    raise EJSThrow.Create('TypeError: Promise capability result is not an object',
      nil, 0, 0);
  Cap.Promise := P;
  if not (Cap.Resolve is TJSFunction) or not (Cap.Reject is TJSFunction) then
    raise EJSThrow.Create('TypeError: Promise capability executor did not provide functions',
      nil, 0, 0);
  ACapability := Cap;
  Result := P;
end;

function TJSPromiseSupport.CallCapability(const AFn, AValue: TJSValue): TJSValue;
var
  Args: TJSValueList;
begin
  Args := TJSValueList.Create;
  try
    Args.AddValue(AValue);
    Result := FVM.CallScript(TJSFunction(AFn), FHeap.Undefined, Args);
  finally
    Args.Free;
  end;
end;

function TJSPromiseSupport.CallCapability2(const AFn, AFirst,
  ASecond: TJSValue): TJSValue;
var
  Args: TJSValueList;
begin
  Args := TJSValueList.Create;
  try
    Args.AddValue(AFirst);
    Args.AddValue(ASecond);
    Result := FVM.CallScript(TJSFunction(AFn), FHeap.Undefined, Args);
  finally
    Args.Free;
  end;
end;

// Создаёт AggregateError(errors, 'All promises were rejected') для Promise.any.
// EN: Creates AggregateError(errors, 'All promises were rejected') for Promise.any.
function TJSPromiseSupport.MakeAggregateError(
  const AErrors: TJSValue): TJSValue;
var
  Ctor: TJSValue;
  Args: TJSValueList;
begin
  Ctor := FGlobal.Get('AggregateError');
  if not (Ctor is TJSFunction) then
    Exit(FVM.MakeErrorValue('AggregateError'));
  Args := TJSValueList.Create;
  try
    Args.AddValue(AErrors);
    Args.AddValue(FHeap.NewString('All promises were rejected'));
    Result := FVM.ConstructScriptFunction(TJSFunction(Ctor), Args);
  finally
    Args.Free;
  end;
end;

// CreateDataProperty для индексного элемента результата агрегатора: не
// вызывает inherited setter-ы Array.prototype (TJSArray.DefineDataProperty
// materialize-ит dense-массив и пишет own data-property) и обновляет length.
// EN: CreateDataProperty for an aggregator result element: bypasses inherited
// Array.prototype setters (TJSArray.DefineDataProperty materializes dense
// storage and writes an own data property) and grows the array length.
procedure TJSPromiseSupport.SetResultElement(AArray: TJSArray;
  AIndex: Integer; const AValue: TJSValue);
begin
  if not AArray.DefineDataProperty(UnicodeString(IntToStr(AIndex)), AValue,
    True, True, True) then
    raise EJSThrow.Create('TypeError: cannot create array element', nil, 0, 0);
  if AIndex >= AArray.LengthValue then
    AArray.SetLengthValue(FHeap.NewNumber(AIndex + 1));
end;

function TJSPromiseSupport.PromiseConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  P: TJSPromiseObject;
  Executor, ResolveFn, RejectFn, ProtoVal: TJSValue;
  Args: TJSValueList;
  Proto: TJSObject;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: Promise constructor requires new', nil, 0, 0);
  Executor := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  // Executor проверяется до Get(newTarget.prototype).
  // EN: Executor is checked before Get(newTarget.prototype).
  if not (Executor is TJSFunction) then
    raise EJSThrow.Create('TypeError: Promise executor is not a function',
      nil, 0, 0);
  Proto := FPromisePrototype;
  if FHeap.NativeNewTarget <> nil then
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      FPromisePrototype);
  P := TJSPromiseObject.Create(FHeap, Proto);
  P.Owner := Self;
  FHeap.Register(P);
  CreateResolvingFunctions(P, ResolveFn, RejectFn);
  Args := TJSValueList.Create;
  try
    Args.AddValue(ResolveFn);
    Args.AddValue(RejectFn);
    try
      FVM.CallScript(TJSFunction(Executor), FHeap.Undefined, Args);
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          CallCapability(RejectFn, E.Value)
        else
          CallCapability(RejectFn, FVM.MakeErrorValue(E.Message));
      end;
    end;
  finally
    Args.Free;
  end;
  Result := P;
end;

function TJSPromiseSupport.ThenCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSPromiseObject) then
    raise EJSThrow.Create('TypeError: Promise.prototype.then on incompatible receiver',
      nil, 0, 0);
  Result := ThenInternal(TJSPromiseObject(AThis),
    PromiseArgAt(AArgs, 0, FHeap.Undefined),
    PromiseArgAt(AArgs, 1, FHeap.Undefined));
end;

function TJSPromiseSupport.CatchCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  ThenFn: TJSValue;
  Recv: TJSObject;
  Args: TJSValueList;
begin
  // ES2015 catch: Invoke(this, "then", «undefined, onRejected»); приёмник не
  // обязан иметь [[PromiseState]].
  // EN: ES2015 catch: Invoke(this, "then", «undefined, onRejected»); the
  // EN: receiver need not have [[PromiseState]].
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: Promise.prototype.catch on null/undefined',
      nil, 0, 0);
  if AThis.IsObject then
    Recv := TJSObject(AThis)
  else if AThis.IsBoolean then
    Recv := FHeap.NewBooleanObject(AThis.BoolValue)
  else if AThis.IsNumber then
    Recv := FHeap.NewNumberObject(AThis.NumberValue)
  else if AThis.IsBigInt then
    Recv := FHeap.NewBigIntObject(AThis.StringValue)
  else if AThis.IsString then
    Recv := FHeap.NewStringObject(AThis.StringValue)
  else if AThis.IsSymbol then
    Recv := FHeap.NewSymbolObject(AThis)
  else
    raise EJSThrow.Create('TypeError: Promise.prototype.catch on non-object',
      nil, 0, 0);
  ThenFn := Recv.Get('then');
  if not (ThenFn is TJSFunction) then
    raise EJSThrow.Create('TypeError: then is not a function', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    Args.AddValue(FHeap.Undefined);
    Args.AddValue(PromiseArgAt(AArgs, 0, FHeap.Undefined));
    Result := FVM.CallScript(TJSFunction(ThenFn), Recv, Args);
  finally
    Args.Free;
  end;
end;

// ES2018 Promise.prototype.finally: SpeciesConstructor(C) и Invoke(promise,
// "then", «thenFinally, catchFinally»); для не-callable onFinally оба
// аргумента равны onFinally.
// EN: ES2018 Promise.prototype.finally: SpeciesConstructor(C) and
// Invoke(promise, "then", «thenFinally, catchFinally»); for a non-callable
// onFinally both arguments are onFinally.
function TJSPromiseSupport.FinallyCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  OnFinally, ThenFn, Ctor: TJSValue;
  Recv: TJSObject;
  Args: TJSValueList;
  SF, SR: TJSPromiseFinallyState;
  FnF, FnR: TJSFunction;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: Promise.prototype.finally on non-object',
      nil, 0, 0);
  Recv := TJSObject(AThis);
  // SpeciesConstructor выполняется до Get("then") и создания обработчиков.
  // EN: SpeciesConstructor runs before Get("then") and handler creation.
  Ctor := SpeciesConstructor(Recv);
  OnFinally := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  if OnFinally is TJSFunction then
  begin
    SF := TJSPromiseFinallyState.Create(FHeap, FHeap.ObjectPrototype);
    SF.OnFinally := OnFinally;
    SF.Ctor := Ctor;
    SF.Rejected := False;
    FHeap.Register(SF);
    SR := TJSPromiseFinallyState.Create(FHeap, FHeap.ObjectPrototype);
    SR.OnFinally := OnFinally;
    SR.Ctor := Ctor;
    SR.Rejected := True;
    FHeap.Register(SR);
    FnF := MakeClosure(8, 0, SF, @FinallyHandler, 1);
    FnR := MakeClosure(9, 1, SR, @FinallyHandler, 1);
  end;
  ThenFn := Recv.Get('then');
  if not (ThenFn is TJSFunction) then
    raise EJSThrow.Create('TypeError: then is not a function', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    if not (OnFinally is TJSFunction) then
    begin
      Args.AddValue(OnFinally);
      Args.AddValue(OnFinally);
    end
    else
    begin
      Args.AddValue(FnF);
      Args.AddValue(FnR);
    end;
    Result := FVM.CallScript(TJSFunction(ThenFn), Recv, Args);
  finally
    Args.Free;
  end;
end;

// Then/Catch Finally Function: вызывает onFinally, получает
// PromiseResolve(C, result) и наблюдаемо вызывает promise.then(thunk) с
// valueThunk (length 0) или thrower (length 0).
// EN: Then/Catch Finally Function: calls onFinally, computes
// PromiseResolve(C, result) and observably invokes promise.then(thunk) with a
// valueThunk (length 0) or thrower (length 0).
function TJSPromiseSupport.FinallyHandler(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S, ReturnState: TJSPromiseFinallyState;
  R, PromiseVal, ThenFn, ThunkFn: TJSValue;
  EmptyArgs, ThenArgs: TJSValueList;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseFinallyState(C.StateObj);
  EmptyArgs := TJSValueList.Create;
  try
    R := FVM.CallScript(TJSFunction(S.OnFinally), FHeap.Undefined, EmptyArgs);
  finally
    EmptyArgs.Free;
  end;
  PromiseVal := PromiseResolveValue(S.Ctor, R);
  ReturnState := TJSPromiseFinallyState.Create(FHeap, FHeap.ObjectPrototype);
  ReturnState.Value := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  ReturnState.Rejected := S.Rejected;
  FHeap.Register(ReturnState);
  ThunkFn := MakeClosure(10, 0, ReturnState, @FinallyReturn, 0);
  // Invoke(promise, "then", « thunk ») должен наблюдаемо вызвать
  // переопределённый then, а не внутренний ThenInternal.
  // EN: Invoke(promise, "then", « thunk ») must observably call an overridden
  // then instead of internal ThenInternal.
  ThenFn := TJSObject(PromiseVal).Get('then');
  if not (ThenFn is TJSFunction) then
    raise EJSThrow.Create('TypeError: then is not a function', nil, 0, 0);
  ThenArgs := TJSValueList.Create;
  try
    ThenArgs.AddValue(ThunkFn);
    Result := FVM.CallScript(TJSFunction(ThenFn), PromiseVal, ThenArgs);
  finally
    ThenArgs.Free;
  end;
end;

function TJSPromiseSupport.FinallyReturn(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseFinallyState;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseFinallyState(C.StateObj);
  if S.Rejected then
    raise EJSThrow.Create('', S.Value, 0, 0);
  Result := S.Value;
end;

function TJSPromiseSupport.ResolveCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: Promise.resolve receiver is not an object',
      nil, 0, 0);
  Result := PromiseResolveValue(AThis,
    PromiseArgAt(AArgs, 0, FHeap.Undefined));
end;

function TJSPromiseSupport.RejectCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  P: TJSValue;
  Cap: TJSPromiseCapability;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: Promise.reject receiver is not an object',
      nil, 0, 0);
  P := NewCapability(AThis, Cap);
  CallCapability(Cap.Reject, PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Result := P;
end;

// ES2024 Promise.withResolvers(): { promise, resolve, reject }.
// EN: ES2024 Promise.withResolvers(): { promise, resolve, reject }.
function TJSPromiseSupport.WithResolversCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  P: TJSValue;
  Cap: TJSPromiseCapability;
  Obj: TJSObject;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create(
      'TypeError: Promise.withResolvers receiver is not a constructor',
      nil, 0, 0);
  P := NewCapability(AThis, Cap);
  Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  Obj.DefineDataProperty('promise', P, True, True, True);
  Obj.DefineDataProperty('resolve', Cap.Resolve, True, True, True);
  Obj.DefineDataProperty('reject', Cap.Reject, True, True, True);
  Result := Obj;
end;

// ES2025 Promise.try(fn, ...args): синхронный вызов, результат через promise.
// EN: ES2025 Promise.try(fn, ...args): synchronous call, result through a promise.
function TJSPromiseSupport.TryCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  P, Fn, V: TJSValue;
  Cap: TJSPromiseCapability;
  CallArgs: TJSValueList;
  I: Integer;
begin
  if not (AThis is TJSFunction) then
    raise EJSThrow.Create('TypeError: Promise.try receiver is not a constructor',
      nil, 0, 0);
  P := NewCapability(AThis, Cap);
  Fn := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  if not (Fn is TJSFunction) then
    raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  CallArgs := TJSValueList.Create;
  try
    for I := 1 to AArgs.Count - 1 do
      CallArgs.AddValue(AArgs.ValueAt(I));
    try
      V := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, CallArgs);
      // ES2026 Promise.try: Promise того же конструктора возвращается как есть.
      // EN: ES2026 Promise.try: a Promise of the same constructor is returned
      // EN: unchanged.
      if (V is TJSPromiseObject) and
        (TJSObject(V).Get('constructor') = AThis) then
        Exit(V)
      else
        CallCapability(Cap.Resolve, V);
    except
      on E: EJSThrow do
      begin
        V := E.Value;
        if V = nil then
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(Cap.Reject, V);
      end;
    end;
  finally
    CallArgs.Free;
  end;
  Result := P;
end;

function TJSPromiseSupport.ExecutorResolve(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseResolvingState;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseResolvingState(C.StateObj);
  if S.AlreadyResolved then
  begin
    Result := FHeap.Undefined;
    Exit;
  end;
  S.AlreadyResolved := True;
  ResolvePromise(TJSPromiseObject(S.Promise),
    PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.ExecutorReject(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseResolvingState;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseResolvingState(C.StateObj);
  if S.AlreadyResolved then
  begin
    Result := FHeap.Undefined;
    Exit;
  end;
  S.AlreadyResolved := True;
  RejectPromise(TJSPromiseObject(S.Promise),
    PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.CapabilityExecutor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  Cap: TJSPromiseCapability;
begin
  C := TJSPromiseClosure(AUserData);
  Cap := TJSPromiseCapability(C.StateObj);
  if (Cap.Resolve <> nil) or (Cap.Reject <> nil) then
    raise EJSThrow.Create('TypeError: Promise capability executor called twice',
      nil, 0, 0);
  // undefined аргументы не считаются установленными capability-функциями.
  // EN: undefined arguments do not count as installed capability functions.
  if not PromiseArgAt(AArgs, 0, FHeap.Undefined).IsUndefined then
    Cap.Resolve := AArgs.ValueAt(0);
  if not PromiseArgAt(AArgs, 1, FHeap.Undefined).IsUndefined then
    Cap.Reject := AArgs.ValueAt(1);
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.ReactionTask(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
begin
  C := TJSPromiseClosure(AUserData);
  RunReaction(TJSPromiseReaction(C.StateObj));
  Result := FHeap.Undefined;
end;

// NewPromiseResolveThenableJob: один раз вызывает thenable.then с новыми
// resolving functions promise; ошибка вызова отклоняет promise через
// reject-функцию (с учётом AlreadyResolved).
// EN: NewPromiseResolveThenableJob: calls thenable.then once with fresh
// resolving functions for the promise; a thrown call rejects the promise via
// the reject function (respecting AlreadyResolved).
function TJSPromiseSupport.ThenableJobTask(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseThenableState;
  ResolveFn, RejectFn, V: TJSValue;
  Args: TJSValueList;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseThenableState(C.StateObj);
  CreateResolvingFunctions(TJSPromiseObject(S.Promise), ResolveFn, RejectFn);
  Args := TJSValueList.Create;
  try
    Args.AddValue(ResolveFn);
    Args.AddValue(RejectFn);
    try
      FVM.CallScript(TJSFunction(S.ThenFn), S.Thenable, Args);
    except
      on E: EJSThrow do
      begin
        if E.Value <> nil then
          V := E.Value
        else
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(RejectFn, V);
      end;
    end;
  finally
    Args.Free;
  end;
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.QueueMicrotaskCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Fn: TJSValue;
begin
  Fn := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  if not (Fn is TJSFunction) then
    raise EJSThrow.Create('TypeError: queueMicrotask callback is not a function',
      nil, 0, 0);
  FHeap.EnqueueMicrotask(Fn, FHeap.Undefined, nil);
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.AllFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseAllState;
  Arr: TJSArray;
begin
  C := TJSPromiseClosure(AUserData);
  if C.AlreadyCalled then
  begin
    Result := FHeap.Undefined;
    Exit;
  end;
  C.AlreadyCalled := True;
  S := TJSPromiseAllState(C.StateObj);
  Arr := TJSArray(S.Values);
  SetResultElement(Arr, C.Index, PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Dec(S.Remaining);
  if S.Remaining = 0 then
    CallCapability(S.ResolveFn, S.Values);
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.AllRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseAllState;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseAllState(C.StateObj);
  CallCapability(S.RejectFn, PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.AllSettledFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseAllState;
  Arr: TJSArray;
  Obj: TJSObject;
begin
  C := TJSPromiseClosure(AUserData);
  if C.AlreadyCalled then
  begin
    Result := FHeap.Undefined;
    Exit;
  end;
  C.AlreadyCalled := True;
  S := TJSPromiseAllState(C.StateObj);
  Arr := TJSArray(S.Values);
  Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  Obj.DefineDataProperty('status', FHeap.NewString('fulfilled'),
    True, True, True);
  Obj.DefineDataProperty('value', PromiseArgAt(AArgs, 0, FHeap.Undefined),
    True, True, True);
  SetResultElement(Arr, C.Index, Obj);
  Dec(S.Remaining);
  if S.Remaining = 0 then
    CallCapability(S.ResolveFn, S.Values);
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.AllSettledRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseAllState;
  Arr: TJSArray;
  Obj: TJSObject;
begin
  C := TJSPromiseClosure(AUserData);
  if C.AlreadyCalled then
  begin
    Result := FHeap.Undefined;
    Exit;
  end;
  C.AlreadyCalled := True;
  S := TJSPromiseAllState(C.StateObj);
  Arr := TJSArray(S.Values);
  Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  Obj.DefineDataProperty('status', FHeap.NewString('rejected'),
    True, True, True);
  Obj.DefineDataProperty('reason', PromiseArgAt(AArgs, 0, FHeap.Undefined),
    True, True, True);
  SetResultElement(Arr, C.Index, Obj);
  Dec(S.Remaining);
  if S.Remaining = 0 then
    CallCapability(S.ResolveFn, S.Values);
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.AnyFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseAllState;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseAllState(C.StateObj);
  CallCapability(S.ResolveFn, PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.AnyRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseAllState;
  Arr: TJSArray;
begin
  C := TJSPromiseClosure(AUserData);
  if C.AlreadyCalled then
  begin
    Result := FHeap.Undefined;
    Exit;
  end;
  C.AlreadyCalled := True;
  S := TJSPromiseAllState(C.StateObj);
  Arr := TJSArray(S.Values);
  SetResultElement(Arr, C.Index, PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Dec(S.Remaining);
  if S.Remaining = 0 then
    CallCapability(S.RejectFn, MakeAggregateError(S.Values));
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.RaceFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseAllState;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseAllState(C.StateObj);
  CallCapability(S.ResolveFn, PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

function TJSPromiseSupport.RaceRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSPromiseClosure;
  S: TJSPromiseAllState;
begin
  C := TJSPromiseClosure(AUserData);
  S := TJSPromiseAllState(C.StateObj);
  CallCapability(S.RejectFn, PromiseArgAt(AArgs, 0, FHeap.Undefined));
  Result := FHeap.Undefined;
end;

// Promise.all: агрегирует значения по индексам; Promise.race: первое
// завершение определяет результат. Оба используют iterator protocol.
// EN: Promise.all aggregates indexed values; Promise.race settles on the first
// EN: completion. Both use the iterator protocol.
// Invoke(constructor.resolve, constructor, «item») и затем
// Invoke(nextPromise.then, nextPromise, «onOk, onErr»). Ошибки Get/Call не
// проглатываются: вызывающий закрывает итератор и отклоняет result promise.
// EN: Invoke(constructor.resolve, constructor, «item»), then
// EN: Invoke(nextPromise.then, nextPromise, «onOk, onErr»). Get/Call errors are
// EN: propagated so the caller can close the iterator and reject the result.
function TJSPromiseSupport.AllCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Items, Iter, Item, ResolveFn, NextPromise, ThenFn: TJSValue;
  Done: Boolean;
  Arr: TJSArray;
  S: TJSPromiseAllState;
  P: TJSValue;
  Cap: TJSPromiseCapability;
  OnOk, OnErr, V: TJSValue;
  Index: Integer;
  CallArgs, ThenArgs: TJSValueList;
begin
  Items := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: Promise.all receiver is not an object',
      nil, 0, 0);
  P := NewCapability(AThis, Cap);
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  S := TJSPromiseAllState.Create(FHeap, FHeap.ObjectPrototype);
  S.Values := Arr;
  S.ResultPromise := P;
  S.ResolveFn := Cap.Resolve;
  S.RejectFn := Cap.Reject;
  FHeap.Register(S);
  try
    ResolveFn := TJSObject(AThis).Get('resolve');
    if not (ResolveFn is TJSFunction) then
      raise EJSThrow.Create('TypeError: Promise.resolve is not a function',
        nil, 0, 0);
  except
    on E: EJSThrow do
    begin
      V := E.Value;
      if V = nil then
        V := FVM.MakeErrorValue(E.Message);
      CallCapability(Cap.Reject, V);
      Exit(P);
    end;
  end;
  // GetIterator может выбросить: Promise.all отклоняет result promise.
  // EN: GetIterator may throw: Promise.all rejects the result promise.
  try
    Iter := FVM.GetIteratorValue(Items);
  except
    on E: EJSThrow do
    begin
      V := E.Value;
      if V = nil then
        V := FVM.MakeErrorValue(E.Message);
      CallCapability(Cap.Reject, V);
      Exit(P);
    end;
  end;
  Index := 0;
  S.Remaining := 1;
  while True do
  begin
    // Abrupt из IteratorStep/IteratorValue отклоняет promise без IteratorClose.
    // EN: Abrupt from IteratorStep/IteratorValue rejects without IteratorClose.
    try
      Item := FVM.IteratorStepValue(Iter, Done);
    except
      on E: EJSThrow do
      begin
        V := E.Value;
        if V = nil then
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(Cap.Reject, V);
        Exit(P);
      end;
    end;
    if Done then
      Break;
    CallArgs := TJSValueList.Create;
    ThenArgs := TJSValueList.Create;
    try
      CallArgs.AddValue(Item);
      try
        NextPromise := FVM.CallScript(TJSFunction(ResolveFn), AThis, CallArgs);
        if not NextPromise.IsObject then
          raise EJSThrow.Create(
            'TypeError: Promise.resolve did not return an object', nil, 0, 0);
        ThenFn := TJSObject(NextPromise).Get('then');
        if not (ThenFn is TJSFunction) then
          raise EJSThrow.Create('TypeError: then is not a function', nil, 0, 0);
        Inc(S.Remaining);
        OnOk := MakeClosure(3, Index, S, @AllFulfilled);
        OnErr := S.RejectFn;
        ThenArgs.AddValue(OnOk);
        ThenArgs.AddValue(OnErr);
        FVM.CallScript(TJSFunction(ThenFn), NextPromise, ThenArgs);
      except
        on E: EJSThrow do
        begin
          // PerformPromiseAll: abrupt completion закрывает итератор, после
          // чего result promise отклоняется исходной ошибкой.
          // EN: PerformPromiseAll: abrupt completion closes the iterator and
          // EN: then rejects the result promise with the original error.
          try
            FVM.IteratorCloseValue(Iter);
          except
            on E2: EJSThrow do ;
          end;
          V := E.Value;
          if V = nil then
            V := FVM.MakeErrorValue(E.Message);
          CallCapability(Cap.Reject, V);
          Exit(P);
        end;
      end;
    finally
      ThenArgs.Free;
      CallArgs.Free;
    end;
    Inc(Index);
  end;
  Arr.SetLengthValue(FHeap.NewNumber(Index));
  Dec(S.Remaining);
  if S.Remaining = 0 then
  begin
    // Abrupt от resolve capability отклоняет result promise, iterator уже
    // завершён и не закрывается.
    // EN: An abrupt resolve capability rejects the result promise; the
    // EN: iterator is already done and is not closed.
    try
      CallCapability(Cap.Resolve, Arr);
    except
      on E: EJSThrow do
      begin
        V := E.Value;
        if V = nil then
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(Cap.Reject, V);
      end;
    end;
  end;
  Result := P;
end;

function TJSPromiseSupport.AllSettledCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Items, Iter, Item, ResolveFn, NextPromise, ThenFn: TJSValue;
  Done: Boolean;
  Arr: TJSArray;
  S: TJSPromiseAllState;
  P: TJSValue;
  Cap: TJSPromiseCapability;
  OnOk, OnErr, V: TJSValue;
  Index: Integer;
  CallArgs, ThenArgs: TJSValueList;
begin
  Items := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  if not AThis.IsObject then
    raise EJSThrow.Create(
      'TypeError: Promise.allSettled receiver is not an object', nil, 0, 0);
  P := NewCapability(AThis, Cap);
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  S := TJSPromiseAllState.Create(FHeap, FHeap.ObjectPrototype);
  S.Values := Arr;
  S.ResultPromise := P;
  S.ResolveFn := Cap.Resolve;
  S.RejectFn := Cap.Reject;
  FHeap.Register(S);
  try
    ResolveFn := TJSObject(AThis).Get('resolve');
    if not (ResolveFn is TJSFunction) then
      raise EJSThrow.Create('TypeError: Promise.resolve is not a function',
        nil, 0, 0);
  except
    on E: EJSThrow do
    begin
      V := E.Value;
      if V = nil then
        V := FVM.MakeErrorValue(E.Message);
      CallCapability(Cap.Reject, V);
      Exit(P);
    end;
  end;
  try
    Iter := FVM.GetIteratorValue(Items);
  except
    on E: EJSThrow do
    begin
      V := E.Value;
      if V = nil then
        V := FVM.MakeErrorValue(E.Message);
      CallCapability(Cap.Reject, V);
      Exit(P);
    end;
  end;
  Index := 0;
  S.Remaining := 1;
  while True do
  begin
    try
      Item := FVM.IteratorStepValue(Iter, Done);
    except
      on E: EJSThrow do
      begin
        V := E.Value;
        if V = nil then
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(Cap.Reject, V);
        Exit(P);
      end;
    end;
    if Done then
      Break;
    CallArgs := TJSValueList.Create;
    ThenArgs := TJSValueList.Create;
    try
      CallArgs.AddValue(Item);
      try
        NextPromise := FVM.CallScript(TJSFunction(ResolveFn), AThis, CallArgs);
        if not NextPromise.IsObject then
          raise EJSThrow.Create(
            'TypeError: Promise.resolve did not return an object', nil, 0, 0);
        ThenFn := TJSObject(NextPromise).Get('then');
        if not (ThenFn is TJSFunction) then
          raise EJSThrow.Create('TypeError: then is not a function', nil, 0, 0);
        Inc(S.Remaining);
        OnOk := MakeClosure(11, Index, S, @AllSettledFulfilled);
        OnErr := MakeClosure(12, Index, S, @AllSettledRejected);
        ThenArgs.AddValue(OnOk);
        ThenArgs.AddValue(OnErr);
        FVM.CallScript(TJSFunction(ThenFn), NextPromise, ThenArgs);
      except
        on E: EJSThrow do
        begin
          try
            FVM.IteratorCloseValue(Iter);
          except
            on E2: EJSThrow do ;
          end;
          V := E.Value;
          if V = nil then
            V := FVM.MakeErrorValue(E.Message);
          CallCapability(Cap.Reject, V);
          Exit(P);
        end;
      end;
    finally
      ThenArgs.Free;
      CallArgs.Free;
    end;
    Inc(Index);
  end;
  Arr.SetLengthValue(FHeap.NewNumber(Index));
  Dec(S.Remaining);
  if S.Remaining = 0 then
  begin
    try
      CallCapability(Cap.Resolve, Arr);
    except
      on E: EJSThrow do
      begin
        V := E.Value;
        if V = nil then
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(Cap.Reject, V);
      end;
    end;
  end;
  Result := P;
end;

function TJSPromiseSupport.AnyCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Items, Iter, Item, ResolveFn, NextPromise, ThenFn: TJSValue;
  Done: Boolean;
  Arr: TJSArray;
  S: TJSPromiseAllState;
  P: TJSValue;
  Cap: TJSPromiseCapability;
  OnOk, OnErr, V: TJSValue;
  Index: Integer;
  CallArgs, ThenArgs: TJSValueList;
begin
  Items := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: Promise.any receiver is not an object',
      nil, 0, 0);
  P := NewCapability(AThis, Cap);
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  S := TJSPromiseAllState.Create(FHeap, FHeap.ObjectPrototype);
  S.Values := Arr;
  S.ResultPromise := P;
  S.ResolveFn := Cap.Resolve;
  S.RejectFn := Cap.Reject;
  FHeap.Register(S);
  try
    ResolveFn := TJSObject(AThis).Get('resolve');
    if not (ResolveFn is TJSFunction) then
      raise EJSThrow.Create('TypeError: Promise.resolve is not a function',
        nil, 0, 0);
  except
    on E: EJSThrow do
    begin
      V := E.Value;
      if V = nil then
        V := FVM.MakeErrorValue(E.Message);
      CallCapability(Cap.Reject, V);
      Exit(P);
    end;
  end;
  try
    Iter := FVM.GetIteratorValue(Items);
  except
    on E: EJSThrow do
    begin
      V := E.Value;
      if V = nil then
        V := FVM.MakeErrorValue(E.Message);
      CallCapability(Cap.Reject, V);
      Exit(P);
    end;
  end;
  Index := 0;
  S.Remaining := 1;
  while True do
  begin
    try
      Item := FVM.IteratorStepValue(Iter, Done);
    except
      on E: EJSThrow do
      begin
        V := E.Value;
        if V = nil then
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(Cap.Reject, V);
        Exit(P);
      end;
    end;
    if Done then
      Break;
    CallArgs := TJSValueList.Create;
    ThenArgs := TJSValueList.Create;
    try
      CallArgs.AddValue(Item);
      try
        NextPromise := FVM.CallScript(TJSFunction(ResolveFn), AThis, CallArgs);
        if not NextPromise.IsObject then
          raise EJSThrow.Create(
            'TypeError: Promise.resolve did not return an object', nil, 0, 0);
        ThenFn := TJSObject(NextPromise).Get('then');
        if not (ThenFn is TJSFunction) then
          raise EJSThrow.Create('TypeError: then is not a function', nil, 0, 0);
        Inc(S.Remaining);
        OnOk := MakeClosure(13, Index, S, @AnyFulfilled);
        OnErr := MakeClosure(14, Index, S, @AnyRejected);
        ThenArgs.AddValue(OnOk);
        ThenArgs.AddValue(OnErr);
        FVM.CallScript(TJSFunction(ThenFn), NextPromise, ThenArgs);
      except
        on E: EJSThrow do
        begin
          try
            FVM.IteratorCloseValue(Iter);
          except
            on E2: EJSThrow do ;
          end;
          V := E.Value;
          if V = nil then
            V := FVM.MakeErrorValue(E.Message);
          CallCapability(Cap.Reject, V);
          Exit(P);
        end;
      end;
    finally
      ThenArgs.Free;
      CallArgs.Free;
    end;
    Inc(Index);
  end;
  Arr.SetLengthValue(FHeap.NewNumber(Index));
  Dec(S.Remaining);
  if S.Remaining = 0 then
  begin
    // Abrupt от AggregateError/CallCapability отклоняет result promise, а не
    // выбрасывается синхронно (PerformPromiseAny: IfAbruptRejectPromise).
    // EN: Abrupt completion from AggregateError/CallCapability rejects the
    // result promise instead of throwing synchronously.
    try
      CallCapability(Cap.Reject, MakeAggregateError(Arr));
    except
      on E: EJSThrow do
      begin
        V := E.Value;
        if V = nil then
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(Cap.Reject, V);
      end;
    end;
  end;
  Result := P;
end;

function TJSPromiseSupport.RaceCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Items, Iter, Item, ResolveFn, NextPromise, ThenFn: TJSValue;
  V: TJSValue;
  Done: Boolean;
  P: TJSValue;
  Cap: TJSPromiseCapability;
  CallArgs, ThenArgs: TJSValueList;
begin
  Items := PromiseArgAt(AArgs, 0, FHeap.Undefined);
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: Promise.race receiver is not an object',
      nil, 0, 0);
  P := NewCapability(AThis, Cap);
  try
    ResolveFn := TJSObject(AThis).Get('resolve');
    if not (ResolveFn is TJSFunction) then
      raise EJSThrow.Create('TypeError: Promise.resolve is not a function',
        nil, 0, 0);
  except
    on E: EJSThrow do
    begin
      V := E.Value;
      if V = nil then
        V := FVM.MakeErrorValue(E.Message);
      CallCapability(Cap.Reject, V);
      Exit(P);
    end;
  end;
  try
    Iter := FVM.GetIteratorValue(Items);
  except
    on E: EJSThrow do
    begin
      V := E.Value;
      if V = nil then
        V := FVM.MakeErrorValue(E.Message);
      CallCapability(Cap.Reject, V);
      Exit(P);
    end;
  end;
  while True do
  begin
    try
      Item := FVM.IteratorStepValue(Iter, Done);
    except
      on E: EJSThrow do
      begin
        V := E.Value;
        if V = nil then
          V := FVM.MakeErrorValue(E.Message);
        CallCapability(Cap.Reject, V);
        Exit(P);
      end;
    end;
    if Done then
      Break;
    CallArgs := TJSValueList.Create;
    ThenArgs := TJSValueList.Create;
    try
      CallArgs.AddValue(Item);
      try
        NextPromise := FVM.CallScript(TJSFunction(ResolveFn), AThis, CallArgs);
        if not NextPromise.IsObject then
          raise EJSThrow.Create(
            'TypeError: Promise.resolve did not return an object', nil, 0, 0);
        ThenFn := TJSObject(NextPromise).Get('then');
        if not (ThenFn is TJSFunction) then
          raise EJSThrow.Create('TypeError: then is not a function', nil, 0, 0);
        ThenArgs.AddValue(Cap.Resolve);
        ThenArgs.AddValue(Cap.Reject);
        FVM.CallScript(TJSFunction(ThenFn), NextPromise, ThenArgs);
      except
        on E: EJSThrow do
        begin
          try
            FVM.IteratorCloseValue(Iter);
          except
            on E2: EJSThrow do ;
          end;
          V := E.Value;
          if V = nil then
            V := FVM.MakeErrorValue(E.Message);
          CallCapability(Cap.Reject, V);
          Exit(P);
        end;
      end;
    finally
      ThenArgs.Free;
      CallArgs.Free;
    end;
  end;
  Result := P;
end;

function TJSPromiseSupport.SpeciesGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

procedure TJSPromiseSupport.Setup;
var
  Proto: TJSObject;
begin
  Proto := FHeap.NewObject(FHeap.ObjectPrototype);
  FPromisePrototype := Proto;
  FHeap.CurrentRealm.PromisePrototype := Proto;
  DefineNative(Proto, 'then', @ThenCallback, 2, nil);
  DefineNative(Proto, 'catch', @CatchCallback, 1, nil);
  DefineNative(Proto, 'finally', @FinallyCallback, 1, nil);
  Proto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('Promise'), False, False, True);
  FCtor := NewConstructor('Promise', @PromiseConstructor, Proto, 1);
  FHeap.CurrentRealm.PromiseCtor := FCtor;
  FCtor.DeferPrototypeLookup := True;
  FCtor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue,
    FHeap.NewNativeFunction('get [Symbol.species]', 0,
      @SpeciesGetter, nil), nil, False, True);
  DefineNative(FCtor, 'resolve', @ResolveCallback, 1, nil);
  DefineNative(FCtor, 'reject', @RejectCallback, 1, nil);
  DefineNative(FCtor, 'all', @AllCallback, 1, nil);
  DefineNative(FCtor, 'race', @RaceCallback, 1, nil);
  DefineNative(FCtor, 'allSettled', @AllSettledCallback, 1, nil);
  DefineNative(FCtor, 'any', @AnyCallback, 1, nil);
  DefineNative(FCtor, 'withResolvers', @WithResolversCallback, 0, nil);
  DefineNative(FCtor, 'try', @TryCallback, 1, nil);
  FGlobal.DefineDataProperty('Promise', FCtor, True, False, True);
  FGlobal.DefineDataProperty('queueMicrotask',
    FHeap.NewNativeFunction('queueMicrotask', 1, @QueueMicrotaskCallback, nil),
    True, False, True);
end;


// Вызывается engine после опустошения микрозадач. Каждый rejected Promise
// репортится один раз; host-event получает reason synchronously.
// EN: Called by the engine after the microtask queue drains. Each rejected
// Promise is reported once; the host event receives the reason synchronously.
procedure TJSPromiseSupport.CheckUnhandledRejections;
var
  I: Integer;
  P: TJSPromiseObject;
begin
  I := 0;
  while I < FUnhandled.Count do
  begin
    P := TJSPromiseObject(FUnhandled.ValueAt(I));
    if not P.UnhandledQueued then
    begin
      FUnhandled.Delete(I);
      Continue;
    end;
    P.UnhandledQueued := False;
    if Assigned(FOnUnhandledRejection) then
      FOnUnhandledRejection(P.Value);
    if (I < FUnhandled.Count) and (FUnhandled.ValueAt(I) = P) then
      FUnhandled.Delete(I)
    else
      Inc(I);
  end;
end;

procedure TJSPromiseSupport.MarkRoots(AHeap: TJSHeap);
var
  I: Integer;
begin
  for I := 0 to FUnhandled.Count - 1 do
    AHeap.MarkValue(FUnhandled.ValueAt(I));
end;

function TJSPromiseSupport.AsyncNewPromise: TJSValue;
begin
  Result := NewPromise;
end;

function TJSPromiseSupport.AsyncResolveValue(
  const AValue: TJSValue): TJSValue;
begin
  Result := PromiseResolveValue(FCtor, AValue);
end;

// Await-реакция не должна зависеть от пользовательского species: создаём
// внутренний result Promise и обычную реакцию, результат игнорируется.
// EN: The await reaction must not depend on user species: create an internal
// result Promise and a regular reaction; its result is ignored.
function TJSPromiseSupport.AsyncThen(const APromise, AOnFulfilled,
  AOnRejected: TJSValue): TJSValue;
var
  P: TJSPromiseObject;
  R: TJSPromiseReaction;
begin
  P := TJSPromiseObject(APromise);
  Result := NewPromise;
  MarkHandled(P);
  R := NewReaction(P, AOnFulfilled, AOnRejected, Result);
  if P.State = jpsPending then
    P.Reactions.AddReaction(R)
  else
    EnqueueReaction(R);
end;

procedure TJSPromiseSupport.AsyncSettle(const APromise, AValue: TJSValue;
  ARejected: Boolean);
begin
  if ARejected then
    RejectPromise(TJSPromiseObject(APromise), AValue)
  else
    ResolvePromise(TJSPromiseObject(APromise), AValue);
end;

end.
