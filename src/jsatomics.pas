unit jsatomics;
{$mode objfpc}{$H+}

{ jsatomics — SharedArrayBuffer/Atomics (BIN-3).
  Per-realm: AtomicsSupport создаётся на каждый realm; async-wait очереди и PumpAsync обходятся по всем realm.
  Per-realm: AtomicsSupport is created per realm; async-wait queues and PumpAsync are processed across all realms.
  Назначение: атомарные операции над integer typed arrays и ожидание/notify
  для общих буферов. Backing store делится между движками через
  TJSSharedBufferData в jstypedarray; операции над одним store сериализуются
  его критической секцией.
  EN: Purpose: atomic operations on integer typed arrays plus wait/notify for
  shared buffers. The backing store is shared between engines via
  TJSSharedBufferData in jstypedarray; operations on one store are serialized
  by its critical section.
  Связи: создаётся jsengine после jstypedarray; использует jscore/jsvm/jsbigint.
  EN: Links: created by jsengine after jstypedarray; uses jscore/jsvm/jsbigint. }

interface

uses
  SysUtils, Classes, SyncObjs, Math, jscore, jsvm, jsbigint, jstypedarray;

type
  TJSAtomicsOp = (jaoLoad, jaoStore, jaoAdd, jaoSub, jaoAnd, jaoOr, jaoXor,
    jaoExchange, jaoCompareExchange, jaoIsLockFree, jaoNotify, jaoWait,
    jaoWaitAsync);

  TJSAtomicsAsyncWait = class
  public
    Data: TJSSharedBufferData;
    Waiter: TJSAtomicsWaiter;
    Promise: TJSValue;
    OkValue: TJSValue;
    TimeoutValue: TJSValue;
    Deadline: QWord;
    constructor Create(AData: TJSSharedBufferData; AWaiter: TJSAtomicsWaiter;
      const APromise, AOkValue, ATimeoutValue: TJSValue; ADeadline: QWord);
    destructor Destroy; override;
  end;

  TJSAtomicsAsyncWaitList = class(TList)
  public
    function WaitAt(AIndex: Integer): TJSAtomicsAsyncWait;
    procedure AddWait(AWait: TJSAtomicsAsyncWait);
    procedure RemoveWait(AWait: TJSAtomicsAsyncWait);
  end;

  TJSAtomicsSupport = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FVM: TJSVM;
    FAllowWait: Boolean;
    FAsyncWaits: TJSAtomicsAsyncWaitList;
    function Callback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CallIntegerArray(const AValue: TJSValue;
      out AArray: TJSTypedArray): Boolean;
    function IndexArg(AArgs: TJSValueList; AArray: TJSTypedArray;
      AIndex: Integer): Int64;
    procedure RevalidateAccess(AArray: TJSTypedArray; AIndex: Int64);
    function IntArg(AArgs: TJSValueList; AIndex: Integer): Int64;
    function TimeoutArg(AArgs: TJSValueList; AIndex: Integer): Cardinal;
    procedure LockArray(AArray: TJSTypedArray);
    procedure UnlockArray(AArray: TJSTypedArray);
    function WaitResultOk(AArray: TJSTypedArray; AIndex: Int64;
      const AExpected: TJSValue): Boolean;
    function DoWait(AArray: TJSTypedArray; AIndex: Int64;
      const AExpected: TJSValue; ATimeout: Cardinal): TJSValue;
    function WaitAsyncResult(const AAsyncValue: TJSValue): TJSObject;
    function DoWaitAsync(AArray: TJSTypedArray; AIndex: Int64;
      const AExpected: TJSValue; ATimeout: Cardinal): TJSValue;
    procedure Setup;
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
    destructor Destroy; override;
    procedure MarkRoots(AHeap: TJSHeap);
    function PumpAsync: Boolean;
    property AllowWait: Boolean read FAllowWait write FAllowWait;
  end;

implementation

const
  JSAtomicsInfinite = Cardinal($FFFFFFFF);

function IsIntegerKind(AKind: TJSTypedArrayKind): Boolean;
begin
  Result := AKind in [takInt8, takUint8, takInt16, takUint16, takInt32,
    takUint32, takBigInt64, takBigUint64];
end;

function SameTypedValue(const ALeft, ARight: TJSValue): Boolean;
begin
  if ALeft.Kind <> ARight.Kind then
    Exit(False);
  case ALeft.Kind of
    jvkBigInt, jvkString:
      Result := ALeft.StringValue = ARight.StringValue;
    jvkNumber:
      Result := ALeft.NumberValue = ARight.NumberValue;
  else
    Result := False;
  end;
end;

function ToIntegerNumber(const AValue: TJSValue): Int64;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if IsNaN(N) or (N = 0) then
    Exit(0);
  if N >= 9223372036854775807.0 then
    Exit(High(Int64));
  if N <= -9223372036854775808.0 then
    Exit(Low(Int64));
  Result := Trunc(N);
end;

function AtomicKindBytes(AKind: TJSTypedArrayKind): Integer;
begin
  case AKind of
    takInt8, takUint8, takUint8Clamped: Result := 1;
    takInt16, takUint16: Result := 2;
    takInt32, takUint32, takFloat32: Result := 4;
    takFloat16: Result := 2;
  else
    Result := 8;
  end;
end;

function TypedArrayBits(AArray: TJSTypedArray): Integer;
begin
  Result := AtomicKindBytes(AArray.Kind) * 8;
end;

function TypedArrayMask(AArray: TJSTypedArray): QWord;
var
  Bits: Integer;
begin
  Bits := TypedArrayBits(AArray);
  if Bits >= 64 then
    Result := High(QWord)
  else
    Result := (QWord(1) shl Bits) - 1;
end;

function DoubleToBits(N: Double; AArray: TJSTypedArray): QWord;
var
  I: Int64;
begin
  if IsNaN(N) or IsInfinite(N) then
    Exit(0);
  I := Trunc(N);
  Result := QWord(I) and TypedArrayMask(AArray);
end;

function NumberToBits(const AValue: TJSValue; AArray: TJSTypedArray): QWord;
begin
  Result := DoubleToBits(AValue.ToNumber, AArray);
end;

constructor TJSAtomicsSupport.Create(AHeap: TJSHeap; AGlobal: TJSObject;
  AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
  FVM := AVM;
  FAllowWait := False;
  FAsyncWaits := TJSAtomicsAsyncWaitList.Create;
  Setup;
end;

procedure TJSAtomicsSupport.Setup;
var
  Obj: TJSObject;

  procedure Def(const AName: AnsiString; ALength: Integer; AOp: TJSAtomicsOp);
  begin
    Obj.DefineDataProperty(UnicodeString(AName),
      FHeap.NewNativeFunction(UnicodeString(AName), ALength, @Callback,
        Pointer(PtrInt(Ord(AOp)))), True, False, True);
  end;

begin
  Obj := FHeap.NewObjectWithClass(FHeap.ObjectPrototype, 'Atomics');
  Obj.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('Atomics'), False, False, True);
  Def('load', 2, jaoLoad);
  Def('store', 3, jaoStore);
  Def('add', 3, jaoAdd);
  Def('sub', 3, jaoSub);
  Def('and', 3, jaoAnd);
  Def('or', 3, jaoOr);
  Def('xor', 3, jaoXor);
  Def('exchange', 3, jaoExchange);
  Def('compareExchange', 4, jaoCompareExchange);
  Def('isLockFree', 1, jaoIsLockFree);
  Def('notify', 3, jaoNotify);
  Def('wait', 4, jaoWait);
  Def('waitAsync', 4, jaoWaitAsync);
  FGlobal.DefineDataProperty('Atomics', Obj, True, False, True);
end;

function TJSAtomicsSupport.CallIntegerArray(const AValue: TJSValue;
  out AArray: TJSTypedArray): Boolean;
begin
  Result := False;
  if not (AValue is TJSTypedArray) then
    Exit;
  AArray := TJSTypedArray(AValue);
  if not IsIntegerKind(AArray.Kind) then
    Exit;
  if (AArray.Buffer = nil) or AArray.Buffer.Detached then
    Exit;
  // ValidateTypedArray: fixed-length view за пределами buffer.byteLength
  // (или auto-length с offset > byteLength) даёт TypeError до coercion аргументов.
  // EN: ValidateTypedArray: a fixed-length view beyond buffer.byteLength (or
  // EN: auto-length with offset > byteLength) throws TypeError before coercion.
  if AArray.IsOutOfBounds then
    Exit;
  Result := True;
end;

function TJSAtomicsSupport.IndexArg(AArgs: TJSValueList;
  AArray: TJSTypedArray; AIndex: Integer): Int64;
var
  V: TJSValue;
  Len: Int64;
begin
  if (AArgs = nil) or (AIndex >= AArgs.Count) then
    V := FHeap.Undefined
  else
    V := AArgs.ValueAt(AIndex);
  // TypedArrayLength(taRecord) снимается ДО ToIndex: valueOf индекса может
  // вызвать resize backing store. / EN: snapshot length before index coercion.
  Len := AArray.LengthValue;
  Result := ToIntegerNumber(V);
  if (Result < 0) or (Result >= Len) then
    raise EJSThrow.Create('RangeError: typed array index out of bounds', nil, 0, 0);
end;

// RevalidateAtomicAccess: после coercion индекса проверяем, что view всё ещё
// в пределах буфера (resize мог сделать fixed-length view out-of-bounds), а
// индекс — в текущей длине (shrink мог уменьшить auto-length view).
// EN: RevalidateAtomicAccess after index coercion: view must still be in
// bounds and the index within the current typed array length.
procedure TJSAtomicsSupport.RevalidateAccess(AArray: TJSTypedArray; AIndex: Int64);
begin
  if AArray.IsOutOfBounds then
    raise EJSThrow.Create('TypeError: typed array is out of bounds', nil, 0, 0);
  if (AIndex < 0) or (AIndex >= AArray.LengthValue) then
    raise EJSThrow.Create('RangeError: typed array index out of bounds', nil, 0, 0);
end;

function TJSAtomicsSupport.IntArg(AArgs: TJSValueList;
  AIndex: Integer): Int64;
begin
  if (AArgs = nil) or (AIndex >= AArgs.Count) then
    Exit(0);
  Result := ToIntegerNumber(AArgs.ValueAt(AIndex));
end;

function TJSAtomicsSupport.TimeoutArg(AArgs: TJSValueList;
  AIndex: Integer): Cardinal;
var
  N: Double;
begin
  if (AArgs = nil) or (AIndex >= AArgs.Count) or AArgs.ValueAt(AIndex).IsUndefined then
    Exit(JSAtomicsInfinite);
  N := AArgs.ValueAt(AIndex).ToNumber;
  if IsNaN(N) or IsInfinite(N) then
    Exit(JSAtomicsInfinite);
  if N <= 0 then
    Exit(0);
  if N >= 4294967295.0 then
    Exit(JSAtomicsInfinite);
  Result := Cardinal(Trunc(N));
end;

procedure TJSAtomicsSupport.LockArray(AArray: TJSTypedArray);
begin
  if (AArray.Buffer <> nil) and (AArray.Buffer.SharedData <> nil) then
    AArray.Buffer.SharedData.Lock.Enter;
end;

procedure TJSAtomicsSupport.UnlockArray(AArray: TJSTypedArray);
begin
  if (AArray.Buffer <> nil) and (AArray.Buffer.SharedData <> nil) then
    AArray.Buffer.SharedData.Lock.Leave;
end;

function TJSAtomicsSupport.WaitResultOk(AArray: TJSTypedArray; AIndex: Int64;
  const AExpected: TJSValue): Boolean;
var
  Current, Expected: TJSValue;
begin
  Current := AArray.GetElement(AIndex);
  if AArray.Kind in [takBigInt64, takBigUint64] then
  begin
    Expected := FHeap.NewBigInt(AExpected.ToBigIntString);
    if AArray.Kind = takBigInt64 then
      Expected := FHeap.NewBigInt(JSBigIntAsIntN(64, Expected.StringValue));
  end
  else
    Expected := FHeap.NewNumber(AExpected.ToNumber);
  Result := SameTypedValue(Current, Expected);
end;

function TJSAtomicsSupport.DoWait(AArray: TJSTypedArray; AIndex: Int64;
  const AExpected: TJSValue; ATimeout: Cardinal): TJSValue;
var
  Data: TJSSharedBufferData;
  W: TJSAtomicsWaiter;
  R: TWaitResult;
begin
  Data := AArray.Buffer.SharedData;
  Data.Lock.Enter;
  try
    if not WaitResultOk(AArray, AIndex, AExpected) then
      Exit(FHeap.NewString('not-equal'));
  finally
    Data.Lock.Leave;
  end;
  if not FAllowWait then
    raise EJSThrow.Create('TypeError: Atomics.wait is not allowed here',
      nil, 0, 0);
  W := Data.AddWaiter;
  try
    R := W.Event.WaitFor(ATimeout);
    if R = wrSignaled then
      Result := FHeap.NewString('ok')
    else
      Result := FHeap.NewString('timed-out');
  finally
    Data.RemoveWaiter(W);
    W.Free;
  end;
end;

constructor TJSAtomicsAsyncWait.Create(AData: TJSSharedBufferData;
  AWaiter: TJSAtomicsWaiter; const APromise, AOkValue, ATimeoutValue: TJSValue;
  ADeadline: QWord);
begin
  inherited Create;
  Data := AData;
  Data.AddRef;
  Waiter := AWaiter;
  Promise := APromise;
  OkValue := AOkValue;
  TimeoutValue := ATimeoutValue;
  Deadline := ADeadline;
end;

destructor TJSAtomicsAsyncWait.Destroy;
begin
  Data.Release;
  inherited Destroy;
end;

function TJSAtomicsAsyncWaitList.WaitAt(AIndex: Integer): TJSAtomicsAsyncWait;
begin
  Result := TJSAtomicsAsyncWait(Items[AIndex]);
end;

procedure TJSAtomicsAsyncWaitList.AddWait(AWait: TJSAtomicsAsyncWait);
begin
  inherited Add(Pointer(AWait));
end;

procedure TJSAtomicsAsyncWaitList.RemoveWait(AWait: TJSAtomicsAsyncWait);
var
  I: Integer;
begin
  I := IndexOf(Pointer(AWait));
  if I >= 0 then
    Delete(I);
end;

destructor TJSAtomicsSupport.Destroy;
var
  I: Integer;
begin
  if FAsyncWaits <> nil then
  begin
    for I := 0 to FAsyncWaits.Count - 1 do
    begin
      FAsyncWaits.WaitAt(I).Data.RemoveWaiter(FAsyncWaits.WaitAt(I).Waiter);
      FAsyncWaits.WaitAt(I).Waiter.Free;
      FAsyncWaits.WaitAt(I).Free;
    end;
    FAsyncWaits.Free;
  end;
  inherited Destroy;
end;

procedure TJSAtomicsSupport.MarkRoots(AHeap: TJSHeap);
var
  I: Integer;
begin
  if FAsyncWaits = nil then
    Exit;
  for I := 0 to FAsyncWaits.Count - 1 do
  begin
    AHeap.MarkValue(FAsyncWaits.WaitAt(I).Promise);
    AHeap.MarkValue(FAsyncWaits.WaitAt(I).OkValue);
    AHeap.MarkValue(FAsyncWaits.WaitAt(I).TimeoutValue);
  end;
end;

function TJSAtomicsSupport.PumpAsync: Boolean;
var
  I: Integer;
  W: TJSAtomicsAsyncWait;
  NowMs: QWord;
  V: TJSValue;
begin
  Result := False;
  if FAsyncWaits = nil then
    Exit;
  NowMs := GetTickCount64;
  for I := FAsyncWaits.Count - 1 downto 0 do
  begin
    W := FAsyncWaits.WaitAt(I);
    if W.Waiter.Notified then
      V := W.OkValue
    else if (W.Deadline <> 0) and (NowMs >= W.Deadline) then
      V := W.TimeoutValue
    else
      Continue;
    FAsyncWaits.Delete(I);
    if not W.Waiter.Notified then
      W.Data.RemoveWaiter(W.Waiter);
    FVM.AsyncHost.AsyncSettle(W.Promise, V, False);
    W.Waiter.Free;
    W.Free;
    Result := True;
  end;
end;

function TJSAtomicsSupport.WaitAsyncResult(const AAsyncValue: TJSValue): TJSObject;
begin
  Result := FHeap.NewObject(FHeap.ObjectPrototype);
  Result.DefineDataProperty('async', FHeap.TrueValue, True, True, True);
  Result.DefineDataProperty('value', AAsyncValue, True, True, True);
end;

// Atomics.waitAsync: Promise/строки/waiter готовятся до взятия Data.Lock, а
// проверка значения и постановка waiter в очередь выполняются в одной
// критической секции — иначе notify между ними терялся бы (lost wakeup).
// EN: Atomics.waitAsync: Promise/strings/waiter are prepared before taking
// Data.Lock, and the value check plus waiter enqueue run under one critical
// section — otherwise a notify between them would be lost.
function TJSAtomicsSupport.DoWaitAsync(AArray: TJSTypedArray; AIndex: Int64;
  const AExpected: TJSValue; ATimeout: Cardinal): TJSValue;
var
  Data: TJSSharedBufferData;
  W: TJSAtomicsWaiter;
  Promise, OkValue, TimeoutValue: TJSValue;
  Deadline: QWord;
  ResultObj: TJSObject;
  NotEqual, TimedOut: Boolean;
  AsyncWait: TJSAtomicsAsyncWait;
begin
  Data := AArray.Buffer.SharedData;
  Promise := nil;
  OkValue := nil;
  TimeoutValue := nil;
  W := nil;
  if ATimeout <> 0 then
  begin
    Promise := FVM.AsyncHost.AsyncNewPromise;
    OkValue := FHeap.NewString('ok');
    TimeoutValue := FHeap.NewString('timed-out');
    W := TJSAtomicsWaiter.Create(False);
  end;
  NotEqual := False;
  TimedOut := False;
  try
    Data.Lock.Enter;
    try
      if not WaitResultOk(AArray, AIndex, AExpected) then
        NotEqual := True
      else if ATimeout = 0 then
        TimedOut := True
      else
        Data.Waiters.AddWaiter(W);
    finally
      Data.Lock.Leave;
    end;
  except
    W.Free;
    raise;
  end;
  if NotEqual then
  begin
    W.Free;
    ResultObj := FHeap.NewObject(FHeap.ObjectPrototype);
    ResultObj.DefineDataProperty('async', FHeap.FalseValue, True, True, True);
    ResultObj.DefineDataProperty('value', FHeap.NewString('not-equal'),
      True, True, True);
    Exit(ResultObj);
  end;
  if TimedOut then
  begin
    W.Free;
    ResultObj := FHeap.NewObject(FHeap.ObjectPrototype);
    ResultObj.DefineDataProperty('async', FHeap.FalseValue, True, True, True);
    ResultObj.DefineDataProperty('value', FHeap.NewString('timed-out'),
      True, True, True);
    Exit(ResultObj);
  end;
  if ATimeout = JSAtomicsInfinite then
    Deadline := 0
  else
    Deadline := GetTickCount64 + ATimeout;
  try
    AsyncWait := TJSAtomicsAsyncWait.Create(Data, W, Promise, OkValue,
      TimeoutValue, Deadline);
  except
    Data.RemoveWaiter(W);
    W.Free;
    raise;
  end;
  try
    FAsyncWaits.AddWait(AsyncWait);
  except
    AsyncWait.Free;
    Data.RemoveWaiter(W);
    W.Free;
    raise;
  end;
  try
    ResultObj := WaitAsyncResult(Promise);
  except
    FAsyncWaits.RemoveWait(AsyncWait);
    Data.RemoveWaiter(W);
    W.Free;
    AsyncWait.Free;
    raise;
  end;
  Result := ResultObj;
end;

function TJSAtomicsSupport.Callback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TJSAtomicsOp;
  T: TJSTypedArray;
  Idx: Int64;
  Old, Arg, Expected, Replacement: TJSValue;
  N: Double;
  OldQ, V, RepQ, Res, Mask: QWord;
  OldS, ArgRawS, ArgS, RepS, NewS: UnicodeString;
  Count, Notified: Integer;
  Data: TJSSharedBufferData;
begin
  Op := TJSAtomicsOp(PtrInt(AUserData));
  if Op = jaoIsLockFree then
  begin
    Count := Trunc(IntArg(AArgs, 0));
    Result := FHeap.NewBoolean(Count in [1, 2, 4, 8]);
    Exit;
  end;
  if (AArgs = nil) or (AArgs.Count = 0) or
    (not CallIntegerArray(AArgs.ValueAt(0), T)) then
    raise EJSThrow.Create('TypeError: Atomics requires an integer typed array',
      nil, 0, 0);
  if Op in [jaoWait, jaoWaitAsync, jaoNotify] then
  begin
    if not (T.Kind in [takInt32, takBigInt64]) then
      raise EJSThrow.Create('TypeError: Atomics.wait requires Int32Array or BigInt64Array',
        nil, 0, 0);
    if (Op in [jaoWait, jaoWaitAsync]) and (T.Buffer.SharedData = nil) then
      raise EJSThrow.Create('TypeError: Atomics.wait requires SharedArrayBuffer',
        nil, 0, 0);
  end;
  Data := T.Buffer.SharedData;
  if Op = jaoNotify then
  begin
    Idx := IndexArg(AArgs, T, 1);
    if (AArgs.Count < 3) or AArgs.ValueAt(2).IsUndefined then
      Count := MaxInt
    else
      Count := Trunc(IntArg(AArgs, 2));
    if Count <= 0 then
      Exit(FHeap.NewNumber(0));
    Data := T.Buffer.SharedData;
    if Data = nil then
      Exit(FHeap.NewNumber(0));
    Notified := Data.NotifyWaiters(Count);
    Exit(FHeap.NewNumber(Notified));
  end;
  Idx := IndexArg(AArgs, T, 1);
  // Снимок длины в IndexArg сделан до coercion индекса; resize во время
  // coercion требует повторной проверки до чтения/записи элементов.
  // EN: IndexArg snapshots length before coercion; resize during coercion
  // requires revalidation before element access.
  RevalidateAccess(T, Idx);
  if (Op = jaoWait) or (Op = jaoWaitAsync) then
  begin
    if (AArgs = nil) or (AArgs.Count < 3) then
      Expected := FHeap.Undefined
    else
      Expected := AArgs.ValueAt(2);
    // ToInt32/ToBigInt для value выполняется до coercion timeout.
    // EN: ToInt32/ToBigInt for value happens before timeout coercion.
    if T.Kind in [takBigInt64, takBigUint64] then
      Expected := FHeap.NewBigInt(Expected.ToBigIntString)
    else
      Expected := FHeap.NewNumber(Expected.ToNumber);
    if Op = jaoWait then
      Exit(DoWait(T, Idx, Expected, TimeoutArg(AArgs, 3)))
    else
      Exit(DoWaitAsync(T, Idx, Expected, TimeoutArg(AArgs, 3)));
  end;
  if Op = jaoLoad then
  begin
    LockArray(T);
    try
      Result := T.GetElement(Idx);
    finally
      UnlockArray(T);
    end;
    Exit;
  end;
  if (AArgs = nil) or (AArgs.Count < 3) then
    Arg := FHeap.Undefined
  else
    Arg := AArgs.ValueAt(2);
  if Op = jaoCompareExchange then
  begin
    if (AArgs = nil) or (AArgs.Count < 4) then
      Replacement := FHeap.Undefined
    else
      Replacement := AArgs.ValueAt(3);
  end;
  // Coercion value-аргументов выполняется до блокировки и чтения элемента:
  // valueOf может отсоединить/resize буфер, тогда после coercion нужна
  // повторная проверка (TypeError для detached/out-of-bounds, RangeError для
  // индекса вне текущей длины). / EN: value arguments are coerced before
  // locking/reading the element: valueOf may detach/resize the buffer, so the
  // buffer must be revalidated after coercion (TypeError when detached or out
  // of bounds, RangeError when the index is beyond the current length).
  if T.Kind in [takBigInt64, takBigUint64] then
  begin
    ArgRawS := Arg.ToBigIntString;
    ArgS := JSBigIntAsUintN(64, ArgRawS);
    if Op = jaoCompareExchange then
    begin
      if T.Kind = takBigInt64 then
        NewS := JSBigIntAsIntN(64, ArgRawS)
      else
        NewS := JSBigIntAsUintN(64, ArgRawS);
      RepS := Replacement.ToBigIntString;
    end;
  end
  else
  begin
    N := Arg.ToNumber;
    V := DoubleToBits(N, T);
    if Op = jaoCompareExchange then
    begin
      N := Replacement.ToNumber;
      RepQ := DoubleToBits(N, T);
    end;
  end;
  RevalidateAccess(T, Idx);
  LockArray(T);
  try
    Old := T.GetElement(Idx);
    if T.Kind in [takBigInt64, takBigUint64] then
    begin
      OldS := Old.StringValue;
      case Op of
        jaoStore:
          begin
            T.SetElement(Idx, FHeap.NewBigInt(ArgS));
            Result := FHeap.NewBigInt(ArgRawS);
          end;
        jaoAdd:
          begin
            NewS := JSBigIntAsUintN(64, JSBigIntAdd(OldS, ArgS));
            T.SetElement(Idx, FHeap.NewBigInt(NewS));
            Result := Old;
          end;
        jaoSub:
          begin
            NewS := JSBigIntAsUintN(64, JSBigIntSub(OldS, ArgS));
            T.SetElement(Idx, FHeap.NewBigInt(NewS));
            Result := Old;
          end;
        jaoAnd:
          begin
            NewS := JSBigIntAsUintN(64, JSBigIntBinary(OldS, ArgS, jbAnd));
            T.SetElement(Idx, FHeap.NewBigInt(NewS));
            Result := Old;
          end;
        jaoOr:
          begin
            NewS := JSBigIntAsUintN(64, JSBigIntBinary(OldS, ArgS, jbOr));
            T.SetElement(Idx, FHeap.NewBigInt(NewS));
            Result := Old;
          end;
        jaoXor:
          begin
            NewS := JSBigIntAsUintN(64, JSBigIntBinary(OldS, ArgS, jbXor));
            T.SetElement(Idx, FHeap.NewBigInt(NewS));
            Result := Old;
          end;
        jaoExchange:
          begin
            T.SetElement(Idx, FHeap.NewBigInt(ArgS));
            Result := Old;
          end;
        jaoCompareExchange:
          begin
            if JSBigIntCompare(OldS, NewS) = 0 then
              T.SetElement(Idx, FHeap.NewBigInt(JSBigIntAsUintN(64, RepS)));
            Result := Old;
          end;
      else
        Result := Old;
      end;
    end
    else
    begin
      OldQ := NumberToBits(Old, T);
      Mask := TypedArrayMask(T);
      case Op of
        jaoStore:
          begin
            if IsNaN(N) then
              N := 0;
            if N = 0 then
              N := 0;
            T.SetElement(Idx, FHeap.NewNumber(N));
            if IsInfinite(N) then
              Result := FHeap.NewNumber(N)
            else
              Result := FHeap.NewNumber(Trunc(N));
          end;
        jaoAdd: Res := (OldQ + V) and Mask;
        jaoSub: Res := (OldQ - V) and Mask;
        jaoAnd: Res := OldQ and V;
        jaoOr: Res := OldQ or V;
        jaoXor: Res := OldQ xor V;
        jaoExchange: Res := V;
        jaoCompareExchange:
          begin
            if OldQ = V then
              Res := RepQ
            else
              Res := OldQ;
          end;
      else
        Res := OldQ;
      end;
      if Op in [jaoAdd, jaoSub, jaoAnd, jaoOr, jaoXor, jaoExchange,
        jaoCompareExchange] then
        T.SetElement(Idx, FHeap.NewNumber(Res));
      if Op <> jaoStore then
        Result := Old;
    end;
  finally
    UnlockArray(T);
  end;
end;

end.
