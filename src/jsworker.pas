unit jsworker;
{$mode objfpc}{$H+}

{ jsworker — host-driven worker runtime and structured clone (F12).
  Назначение: отдельный TJSEngine на TThread, message passing между heap-ами,
  structured clone/transfer и небольшой event loop для deferred-очереди.
  Устройство: TJSCloneGraph сериализует значения в нейтральное дерево
  TJSCloneNode (без TJSValue между потоками), TJSWorker держит inbox/outbox
  под критической секцией и TEvent, TJSWorkerManager опрашивает workers из
  host event loop. Worker JS получает postMessage/onmessage/close/self.
  Связи: используется хостом; зависит от jsengine/jscore/jstypedarray/
  jscollections/jsdate/jsregex. Глобального состояния нет.
  EN: Purpose: a separate TJSEngine on a TThread, message passing between
  heaps, structured clone/transfer, and a small deferred event loop.
  EN: Design: TJSCloneGraph serializes values into a neutral TJSCloneNode
  tree (no TJSValue crosses threads); TJSWorker owns a locked inbox/outbox and
  a TEvent; TJSWorkerManager polls workers from the host event loop.
  EN: Links: host-facing; depends on jsengine/jscore/jstypedarray/jscollections/
  jsdate/jsregex. No global state. }

interface

uses
  SysUtils, Classes, SyncObjs, Math, jscore, jsengine, jstypedarray,
  jscollections, jsdate, jsregex;

type
  TJSCloneKind = (jckUndefined, jckNull, jckBoolean, jckNumber, jckBigInt,
    jckString, jckObject, jckArray, jckMap, jckSet, jckDate, jckRegExp,
    jckError, jckArrayBuffer, jckSharedArrayBuffer, jckTypedArray, jckDataView);

  TJSCloneNode = class;
  TJSCloneEntry = class;

  TJSCloneEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSCloneEntry;
    procedure AddEntry(AEntry: TJSCloneEntry);
  end;

  TJSCloneNodeList = class(TList)
  public
    function NodeAt(AIndex: Integer): TJSCloneNode;
    procedure AddNode(ANode: TJSCloneNode);
  end;

  TJSCloneNode = class
  public
    Kind: TJSCloneKind;
    Id: Integer;
    BoolValue: Boolean;
    NumberValue: Double;
    IntValue: Int64;
    StringValue: UnicodeString;
    NameValue: UnicodeString;
    TypedArrayKind: TJSTypedArrayKind;
    ByteOffset: Int64;
    ByteLength: Int64;
    AutoLength: Boolean;
    Resizable: Boolean;
    MaxByteLength: Int64;
    Transferred: Boolean;
    BufferNode: TJSCloneNode;
    SharedData: TJSSharedBufferData;
    Entries: TJSCloneEntryList;
    Data: TMemoryStream;
    Value: TJSValue;
    constructor Create(AKind: TJSCloneKind; AId: Integer);
    destructor Destroy; override;
  end;

  TJSCloneEntry = class
  public
    Key: UnicodeString;
    KeyNode: TJSCloneNode;
    ValueNode: TJSCloneNode;
  end;

  TJSCloneSource = class
  public
    Source: TJSValue;
    Node: TJSCloneNode;
  end;

  TJSCloneSourceList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSCloneSource;
    procedure AddEntry(AEntry: TJSCloneSource);
    function Find(const AValue: TJSValue): TJSCloneNode;
  end;

  TJSCloneTransfer = class
  public
    Buffer: TJSArrayBuffer;
  end;

  TJSCloneTransferList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSCloneTransfer;
    procedure AddEntry(AEntry: TJSCloneTransfer);
    function Has(ABuffer: TJSArrayBuffer): Boolean;
  end;

  // Нейтральное дерево structured clone. Создаётся на heap-е источника и
  // материализуется в heap-е получателя; TJSValue между потоками не ходят.
  // EN: Neutral structured-clone tree. Built on the source heap and
  // materialized on the receiver heap; TJSValue never crosses threads.
  TJSStructuredClone = class
  private
    FNodes: TJSCloneNodeList;
    FSources: TJSCloneSourceList;
    FTransfers: TJSCloneTransferList;
    FRoot: TJSCloneNode;
    FNextId: Integer;
    function Serialize(const AValue: TJSValue): TJSCloneNode;
    function SerializeObject(AObject: TJSObject): TJSCloneNode;
    function AddNode(AKind: TJSCloneKind): TJSCloneNode;
    function ExistingNode(const AValue: TJSValue): TJSCloneNode;
    procedure RememberSource(const AValue: TJSValue; ANode: TJSCloneNode);
    function IsTransferred(ABuffer: TJSArrayBuffer): Boolean;
    function Materialize(const ANode: TJSCloneNode; AHeap: TJSHeap): TJSValue;
    function NewPrimitive(const ANode: TJSCloneNode; AHeap: TJSHeap): TJSValue;
    procedure FillNode(const ANode: TJSCloneNode; AHeap: TJSHeap);
    procedure ValidateTransferList(ATransfer: TJSValueList);
  public
    constructor Create(const AValue: TJSValue; ATransfer: TJSValueList = nil);
    destructor Destroy; override;
    // Создаёт значения в AHeap. Граф можно материализовать только один раз
    // на данном дереве; для повторной отправки создаётся новый граф.
    // EN: Creates values in AHeap. A graph is materialized once; a new graph is
    // built for another send.
    function Instantiate(AHeap: TJSHeap): TJSValue;
    property Root: TJSCloneNode read FRoot;
  end;

  TJSWorkerStatus = (jwsCreated, jwsStarting, jwsRunning, jwsStopped,
    jwsFailed);

  TJSWorker = class;
  TJSWorkerMessageEvent = procedure(AWorker: TJSWorker;
    const AData: TJSValue) of object;
  TJSWorkerErrorEvent = procedure(AWorker: TJSWorker;
    const AMessage: UnicodeString) of object;

  TJSWorkerEventKind = (jwekMessage, jwekError);

  TJSWorkerEvent = class
  public
    Kind: TJSWorkerEventKind;
    Graph: TJSStructuredClone;
    MessageText: UnicodeString;
    constructor Create(AKind: TJSWorkerEventKind;
      AGraph: TJSStructuredClone; const AMessageText: UnicodeString);
    destructor Destroy; override;
  end;

  TJSWorkerEventList = class(TList)
  public
    function EventAt(AIndex: Integer): TJSWorkerEvent;
    procedure AddEvent(AEvent: TJSWorkerEvent);
    function TakeFirst: TJSWorkerEvent;
  end;

  TJSWorker = class
  private
    FSource: UnicodeString;
    FSourceName: UnicodeString;
    FLock: TCriticalSection;
    FInboxEvent: TEvent;
    FInbox: TList;
    FOutbox: TJSWorkerEventList;
    FThread: TThread;
    FStatus: TJSWorkerStatus;
    FStopRequested: Boolean;
    FStarted: Boolean;
    FLastError: UnicodeString;
    FOnMessage: TJSWorkerMessageEvent;
    FOnError: TJSWorkerErrorEvent;
    FStepLimit: Int64;
    FTimeLimitMs: Int64;
    FMemoryLimit: Int64;
    FGCThreshold: Integer;
    FAutoGC: Boolean;
    FWorkerEngine: TJSEngine;
    procedure SetStatus(AStatus: TJSWorkerStatus);
    procedure RequestStop;
    function GetStatus: TJSWorkerStatus;
    function GetLastError: UnicodeString;
    procedure PushOutbox(AEvent: TJSWorkerEvent);
    function TakeInbox: TJSStructuredClone;
    procedure ThreadMain;
    function WorkerPostMessage(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function WorkerClose(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DispatchMessage(AGraph: TJSStructuredClone);
    procedure ProcessEventLoop;
  public
    constructor Create(const ASource: UnicodeString;
      const ASourceName: UnicodeString = 'worker');
    destructor Destroy; override;
    procedure Start;
    procedure Terminate;
    procedure WaitFor;
    // AValue принадлежит heap-у вызывающего потока. После успешной отправки
    // переданные ArrayBuffer detached-ятся, как в structured clone.
    // EN: AValue belongs to the caller's heap. After a successful send the
    // transferred ArrayBuffers are detached, as in structured clone.
    procedure PostMessage(const AValue: TJSValue;
      ATransfer: TJSValueList = nil);
    // Материализует готовые сообщения в AEngine и вызывает OnMessage/OnError.
    // Вызывать из main-потока владельца AEngine.
    // EN: Materializes ready messages into AEngine and invokes OnMessage/OnError.
    // Call from the main thread that owns AEngine.
    function Poll(const AEngine: TJSEngine): Integer;
    property Status: TJSWorkerStatus read GetStatus;
    property LastError: UnicodeString read GetLastError;
    property OnMessage: TJSWorkerMessageEvent read FOnMessage
      write FOnMessage;
    property OnError: TJSWorkerErrorEvent read FOnError write FOnError;
    property StepLimit: Int64 read FStepLimit write FStepLimit;
    property TimeLimitMs: Int64 read FTimeLimitMs write FTimeLimitMs;
    property MemoryLimit: Int64 read FMemoryLimit write FMemoryLimit;
    property GCThreshold: Integer read FGCThreshold write FGCThreshold;
    property AutoGC: Boolean read FAutoGC write FAutoGC;
  end;

  TJSWorkerList = class(TList)
  public
    function WorkerAt(AIndex: Integer): TJSWorker;
    procedure AddWorker(AWorker: TJSWorker);
  end;

  TJSWorkerManager = class
  private
    FWorkers: TJSWorkerList;
    function GetCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function Add(const ASource: UnicodeString;
      const ASourceName: UnicodeString = 'worker'): TJSWorker;
    procedure StartAll;
    procedure TerminateAll;
    procedure WaitForAll;
    function Poll(const AEngine: TJSEngine): Integer;
    property Count: Integer read GetCount;
  end;

  EJSWorkerError = class(Exception);

implementation

type
  TJSWorkerThread = class(TThread)
  private
    FWorker: TJSWorker;
  protected
    procedure Execute; override;
  public
    constructor Create(AWorker: TJSWorker);
  end;

function CloneError(const AMessage: AnsiString): EJSThrow;
begin
  Result := EJSThrow.Create('DataCloneError: ' + AMessage, nil, 0, 0);
end;

function GlobalPrototype(AHeap: TJSHeap;
  const AName: UnicodeString): TJSObject;
var
  C, P: TJSValue;
begin
  Result := AHeap.ObjectPrototype;
  if (AHeap.Global = nil) then
    Exit;
  C := AHeap.Global.Get(AName);
  if C is TJSFunction then
  begin
    P := TJSFunction(C).Get('prototype');
    if P.IsObject then
      Result := TJSObject(P);
  end;
end;

function CloneTypedArrayName(AKind: TJSTypedArrayKind): UnicodeString;
begin
  case AKind of
    takInt8: Result := 'Int8Array';
    takUint8: Result := 'Uint8Array';
    takUint8Clamped: Result := 'Uint8ClampedArray';
    takInt16: Result := 'Int16Array';
    takUint16: Result := 'Uint16Array';
    takInt32: Result := 'Int32Array';
    takUint32: Result := 'Uint32Array';
    takFloat16: Result := 'Float16Array';
    takFloat32: Result := 'Float32Array';
    takFloat64: Result := 'Float64Array';
    takBigInt64: Result := 'BigInt64Array';
    takBigUint64: Result := 'BigUint64Array';
  else
    Result := 'TypedArray';
  end;
end;

function IsErrorClass(const AName: UnicodeString): Boolean;
begin
  Result := (AName = 'Error') or (AName = 'EvalError') or
    (AName = 'RangeError') or (AName = 'ReferenceError') or
    (AName = 'SyntaxError') or (AName = 'TypeError') or
    (AName = 'URIError') or (AName = 'AggregateError') or
    (AName = 'SuppressedError');
end;

function TransferListFromValue(const AValue: TJSValue): TJSValueList;
var
  Obj: TJSObject;
  LenValue, Item: TJSValue;
  I, Len: Integer;
begin
  Result := TJSValueList.Create;
  if (AValue = nil) or AValue.IsUndefined or AValue.IsNull then
    Exit;
  if not AValue.IsObject then
  begin
    Result.Free;
    raise CloneError('transfer list is not an object');
  end;
  Obj := TJSObject(AValue);
  LenValue := Obj.Get('length');
  if not LenValue.IsNumber or IsNaN(LenValue.NumberValue) or
    (LenValue.NumberValue <= 0) then
    Exit;
  if LenValue.NumberValue > 1000000 then
  begin
    Result.Free;
    raise CloneError('transfer list is too large');
  end;
  Len := Trunc(LenValue.NumberValue);
  for I := 0 to Len - 1 do
  begin
    Item := Obj.Get(UnicodeString(IntToStr(I)));
    Result.AddValue(Item);
  end;
end;

constructor TJSCloneNode.Create(AKind: TJSCloneKind; AId: Integer);
begin
  inherited Create;
  Kind := AKind;
  Id := AId;
  BoolValue := False;
  NumberValue := 0;
  IntValue := 0;
  StringValue := '';
  NameValue := '';
  TypedArrayKind := takUint8;
  ByteOffset := 0;
  ByteLength := 0;
  AutoLength := False;
  Resizable := False;
  MaxByteLength := -1;
  Transferred := False;
  BufferNode := nil;
  SharedData := nil;
  Data := nil;
  Value := nil;
  if Kind in [jckObject, jckArray, jckMap, jckSet, jckError] then
    Entries := TJSCloneEntryList.Create
  else
    Entries := nil;
end;

destructor TJSCloneNode.Destroy;
var
  I: Integer;
begin
  if Entries <> nil then
  begin
    for I := 0 to Entries.Count - 1 do
      Entries.EntryAt(I).Free;
    Entries.Free;
  end;
  if SharedData <> nil then
    SharedData.Release;
  Data.Free;
  inherited Destroy;
end;

function TJSCloneEntryList.EntryAt(AIndex: Integer): TJSCloneEntry;
begin
  Result := TJSCloneEntry(Items[AIndex]);
end;

procedure TJSCloneEntryList.AddEntry(AEntry: TJSCloneEntry);
begin
  inherited Add(Pointer(AEntry));
end;

function TJSCloneNodeList.NodeAt(AIndex: Integer): TJSCloneNode;
begin
  Result := TJSCloneNode(Items[AIndex]);
end;

procedure TJSCloneNodeList.AddNode(ANode: TJSCloneNode);
begin
  inherited Add(Pointer(ANode));
end;

function TJSCloneSourceList.EntryAt(AIndex: Integer): TJSCloneSource;
begin
  Result := TJSCloneSource(Items[AIndex]);
end;

procedure TJSCloneSourceList.AddEntry(AEntry: TJSCloneSource);
begin
  inherited Add(Pointer(AEntry));
end;

function TJSCloneSourceList.Find(const AValue: TJSValue): TJSCloneNode;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to Count - 1 do
    if EntryAt(I).Source = AValue then
      Exit(EntryAt(I).Node);
end;

function TJSCloneTransferList.EntryAt(AIndex: Integer): TJSCloneTransfer;
begin
  Result := TJSCloneTransfer(Items[AIndex]);
end;

procedure TJSCloneTransferList.AddEntry(AEntry: TJSCloneTransfer);
begin
  inherited Add(Pointer(AEntry));
end;

function TJSCloneTransferList.Has(ABuffer: TJSArrayBuffer): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Count - 1 do
    if EntryAt(I).Buffer = ABuffer then
      Exit(True);
end;

constructor TJSStructuredClone.Create(const AValue: TJSValue;
  ATransfer: TJSValueList);
var
  I: Integer;
  E: TJSCloneTransfer;
begin
  inherited Create;
  FNodes := TJSCloneNodeList.Create;
  FSources := TJSCloneSourceList.Create;
  FTransfers := TJSCloneTransferList.Create;
  FRoot := nil;
  FNextId := 0;
  try
    ValidateTransferList(ATransfer);
    FRoot := Serialize(AValue);
    // Detach только после успешной сериализации: источник не должен
    // потерять буфер при DataCloneError.
    // EN: Detach only after successful serialization: the source must not
    // lose a buffer on DataCloneError.
    for I := 0 to FTransfers.Count - 1 do
    begin
      E := FTransfers.EntryAt(I);
      E.Buffer.DetachBuffer;
    end;
  except
    // FPC автоматически вызывает Destroy для объекта, чей конструктор
    // завершился исключением; повторный Free здесь даёт double-free.
    // EN: FPC automatically calls Destroy for an object whose constructor
    // raised; an explicit Free here would double-free.
    raise;
  end;
end;

destructor TJSStructuredClone.Destroy;
var
  I: Integer;
begin
  if FNodes <> nil then
  begin
    for I := 0 to FNodes.Count - 1 do
      FNodes.NodeAt(I).Free;
    FNodes.Free;
  end;
  if FSources <> nil then
  begin
    for I := 0 to FSources.Count - 1 do
      FSources.EntryAt(I).Free;
    FSources.Free;
  end;
  if FTransfers <> nil then
  begin
    for I := 0 to FTransfers.Count - 1 do
      FTransfers.EntryAt(I).Free;
    FTransfers.Free;
  end;
  inherited Destroy;
end;

procedure TJSStructuredClone.ValidateTransferList(ATransfer: TJSValueList);
var
  I: Integer;
  B: TJSArrayBuffer;
  E: TJSCloneTransfer;
begin
  if ATransfer = nil then
    Exit;
  for I := 0 to ATransfer.Count - 1 do
  begin
    if not (ATransfer.ValueAt(I) is TJSArrayBuffer) then
      raise CloneError('transfer list contains a non-ArrayBuffer');
    B := TJSArrayBuffer(ATransfer.ValueAt(I));
    if B.Detached then
      raise CloneError('transfer list contains a detached ArrayBuffer');
    if B.IsShared then
      raise CloneError('SharedArrayBuffer cannot be transferred');
    if FTransfers.Has(B) then
      raise CloneError('duplicate ArrayBuffer in transfer list');
    E := TJSCloneTransfer.Create;
    E.Buffer := B;
    FTransfers.AddEntry(E);
  end;
end;

function TJSStructuredClone.AddNode(AKind: TJSCloneKind): TJSCloneNode;
begin
  Result := TJSCloneNode.Create(AKind, FNextId);
  Inc(FNextId);
  FNodes.AddNode(Result);
end;

function TJSStructuredClone.ExistingNode(const AValue: TJSValue): TJSCloneNode;
begin
  if AValue.IsObject then
    Result := FSources.Find(AValue)
  else
    Result := nil;
end;

procedure TJSStructuredClone.RememberSource(const AValue: TJSValue;
  ANode: TJSCloneNode);
var
  S: TJSCloneSource;
begin
  S := TJSCloneSource.Create;
  S.Source := AValue;
  S.Node := ANode;
  FSources.AddEntry(S);
end;

function TJSStructuredClone.IsTransferred(ABuffer: TJSArrayBuffer): Boolean;
begin
  Result := FTransfers.Has(ABuffer);
end;

function TJSStructuredClone.Serialize(const AValue: TJSValue): TJSCloneNode;
var
  B: TJSArrayBuffer;
  Stream: TMemoryStream;
begin
  if AValue = nil then
  begin
    Result := AddNode(jckUndefined);
    Exit;
  end;
  case AValue.Kind of
    jvkUndefined: Result := AddNode(jckUndefined);
    jvkNull: Result := AddNode(jckNull);
    jvkBoolean:
      begin
        Result := AddNode(jckBoolean);
        Result.BoolValue := AValue.BoolValue;
      end;
    jvkNumber:
      begin
        Result := AddNode(jckNumber);
        Result.NumberValue := AValue.NumberValue;
      end;
    jvkBigInt:
      begin
        Result := AddNode(jckBigInt);
        Result.StringValue := AValue.StringValue;
      end;
    jvkString:
      begin
        Result := AddNode(jckString);
        Result.StringValue := AValue.StringValue;
      end;
    jvkSymbol:
      raise CloneError('Symbol values are not cloneable');
    jvkObject:
      begin
        Result := ExistingNode(AValue);
        if Result <> nil then
          Exit;
        if AValue is TJSFunction then
          raise CloneError('functions are not cloneable');
        if TJSObject(AValue).IsProxyObject then
          raise CloneError('Proxy values are not cloneable');
        if (AValue is TJSWeakRefObject) or
          (AValue is TJSFinalizationRegistryObject) then
          raise CloneError('weak references are not cloneable');
        if (AValue is TJSStringObject) or (AValue is TJSNumberObject) or
          (AValue is TJSBooleanObject) or (AValue is TJSBigIntObject) or
          (AValue is TJSymbolObject) then
          raise CloneError('boxed primitive values are not cloneable');
        if TJSObject(AValue).ClassName = 'Promise' then
          raise CloneError('Promise values are not cloneable');
        if AValue is TJSArrayBuffer then
        begin
          B := TJSArrayBuffer(AValue);
          if B.Detached then
            raise CloneError('detached ArrayBuffer');
          if B.IsShared then
          begin
            Result := AddNode(jckSharedArrayBuffer);
            Result.IntValue := B.ByteLength;
            Result.SharedData := B.SharedData;
            Result.SharedData.AddRef;
            RememberSource(AValue, Result);
            Exit;
          end;
          Result := AddNode(jckArrayBuffer);
          Result.IntValue := B.ByteLength;
          Result.MaxByteLength := B.MaxByteLength;
          Result.Resizable := B.Resizable;
          Result.Transferred := IsTransferred(B);
          if B.ByteLength > 0 then
          begin
            Stream := TMemoryStream.Create;
            try
              Stream.WriteBuffer(B.Bytes^, B.ByteLength);
              Stream.Position := 0;
            except
              Stream.Free;
              raise;
            end;
            Result.Data := Stream;
          end;
          RememberSource(AValue, Result);
          Exit;
        end;
        Result := SerializeObject(TJSObject(AValue));
      end;
  else
    raise CloneError('unsupported value');
  end;
end;

function TJSStructuredClone.SerializeObject(
  AObject: TJSObject): TJSCloneNode;
var
  Keys: TJSStringList;
  I: Integer;
  Key: UnicodeString;
  P: TJSProperty;
  Child: TJSValue;
  E: TJSCloneEntry;
  B: TJSArrayBuffer;
  T: TJSTypedArray;
  D: TJSDataView;
  C: TJSCollectionObject;
  R: TJSRegExp;
  BufferedNode: TJSCloneNode;
  MessageValue, CauseValue: TJSValue;
begin
  Result := ExistingNode(AObject);
  if Result <> nil then
    Exit;

  if AObject is TJSArray then
  begin
    Result := AddNode(jckArray);
    Result.IntValue := TJSArray(AObject).LengthValue;
    RememberSource(AObject, Result);
  end
  else if AObject is TJSCollectionObject then
  begin
    C := TJSCollectionObject(AObject);
    if C.Kind in [ckWeakMap, ckWeakSet] then
      raise CloneError('WeakMap/WeakSet values are not cloneable');
    if C.Kind = ckMap then
      Result := AddNode(jckMap)
    else
      Result := AddNode(jckSet);
    RememberSource(AObject, Result);
    for I := 0 to C.EntryCount - 1 do
    begin
      E := TJSCloneEntry.Create;
      E.KeyNode := Serialize(C.EntryAt(I).Key);
      if C.Kind = ckMap then
        E.ValueNode := Serialize(C.EntryAt(I).Value)
      else
        E.ValueNode := nil;
      Result.Entries.AddEntry(E);
    end;
    Exit;
  end
  else if AObject is TJSDate then
  begin
    Result := AddNode(jckDate);
    Result.NumberValue := TJSDate(AObject).TimeMs;
    RememberSource(AObject, Result);
    Exit;
  end
  else if AObject is TJSRegExp then
  begin
    R := TJSRegExp(AObject);
    Result := AddNode(jckRegExp);
    Result.StringValue := R.Source;
    Result.NameValue := R.Flags;
    RememberSource(AObject, Result);
    Exit;
  end
  else if AObject is TJSTypedArray then
  begin
    T := TJSTypedArray(AObject);
    B := T.Buffer;
    if (B = nil) or B.Detached then
      raise CloneError('typed array has a detached buffer');
    if T.IsOutOfBounds then
      raise CloneError('typed array is out of bounds');
    Result := AddNode(jckTypedArray);
    Result.TypedArrayKind := T.Kind;
    Result.ByteOffset := T.ByteOffset;
    Result.ByteLength := T.LengthValue;
    Result.AutoLength := T.AutoLength;
    BufferedNode := Serialize(B);
    Result.BufferNode := BufferedNode;
    RememberSource(AObject, Result);
    Exit;
  end
  else if AObject is TJSDataView then
  begin
    D := TJSDataView(AObject);
    B := D.Buffer;
    if (B = nil) or B.Detached then
      raise CloneError('DataView has a detached buffer');
    if D.IsOutOfBounds then
      raise CloneError('DataView is out of bounds');
    Result := AddNode(jckDataView);
    Result.ByteOffset := D.ByteOffset;
    Result.ByteLength := D.ByteLength;
    Result.AutoLength := D.AutoLength;
    BufferedNode := Serialize(B);
    Result.BufferNode := BufferedNode;
    RememberSource(AObject, Result);
    Exit;
  end
  else if IsErrorClass(AObject.ClassName) then
  begin
    Result := AddNode(jckError);
    Result.NameValue := AObject.ClassName;
    MessageValue := AObject.Get('message');
    Result.StringValue := MessageValue.ToString;
    CauseValue := AObject.Get('cause');
    if (CauseValue <> nil) and (not CauseValue.IsUndefined) then
      Result.BufferNode := Serialize(CauseValue);
    RememberSource(AObject, Result);
    Exit;
  end
  else
  begin
    Result := AddNode(jckObject);
    RememberSource(AObject, Result);
  end;

  Keys := TJSStringList.Create;
  try
    AObject.CollectOwnKeys(Keys);
    for I := 0 to Keys.Count - 1 do
    begin
      Key := Keys.NameAt(I);
      if (AObject is TJSArray) and (Key = 'length') then
        Continue;
      if JSIsSymbolKey(Key) then
        Continue;
      P := AObject.GetOwnProperty(Key);
      if (P = nil) or (not P.Enumerable) then
        Continue;
      Child := AObject.Get(Key);
      E := TJSCloneEntry.Create;
      E.Key := Key;
      E.ValueNode := Serialize(Child);
      Result.Entries.AddEntry(E);
    end;
  finally
    Keys.Free;
  end;
end;

function TJSStructuredClone.NewPrimitive(const ANode: TJSCloneNode;
  AHeap: TJSHeap): TJSValue;
begin
  case ANode.Kind of
    jckUndefined: Result := AHeap.Undefined;
    jckNull: Result := AHeap.Null;
    jckBoolean: Result := AHeap.NewBoolean(ANode.BoolValue);
    jckNumber: Result := AHeap.NewNumber(ANode.NumberValue);
    jckBigInt: Result := AHeap.NewBigInt(ANode.StringValue);
    jckString: Result := AHeap.NewString(ANode.StringValue);
  else
    Result := AHeap.Undefined;
  end;
end;

function TJSStructuredClone.Materialize(const ANode: TJSCloneNode;
  AHeap: TJSHeap): TJSValue;
begin
  if ANode.Value <> nil then
    Exit(ANode.Value);
  Result := NewPrimitive(ANode, AHeap);
end;

procedure TJSStructuredClone.FillNode(const ANode: TJSCloneNode;
  AHeap: TJSHeap);
var
  I: Integer;
  E: TJSCloneEntry;
  V: TJSValue;
  Arr: TJSArray;
  C: TJSCollectionObject;
begin
  case ANode.Kind of
    jckObject:
      for I := 0 to ANode.Entries.Count - 1 do
      begin
        E := ANode.Entries.EntryAt(I);
        V := Materialize(E.ValueNode, AHeap);
        TJSObject(ANode.Value).DefineDataProperty(E.Key, V, True, True, True);
      end;
    jckArray:
      begin
        Arr := TJSArray(ANode.Value);
        for I := 0 to ANode.Entries.Count - 1 do
        begin
          E := ANode.Entries.EntryAt(I);
          V := Materialize(E.ValueNode, AHeap);
          Arr.DefineDataProperty(E.Key, V, True, True, True);
        end;
        Arr.SetLengthValue(AHeap.NewNumber(ANode.IntValue), False);
      end;
    jckMap:
      begin
        C := TJSCollectionObject(ANode.Value);
        for I := 0 to ANode.Entries.Count - 1 do
        begin
          E := ANode.Entries.EntryAt(I);
          C.AddEntry(Materialize(E.KeyNode, AHeap),
            Materialize(E.ValueNode, AHeap));
        end;
      end;
    jckSet:
      begin
        C := TJSCollectionObject(ANode.Value);
        for I := 0 to ANode.Entries.Count - 1 do
        begin
          E := ANode.Entries.EntryAt(I);
          C.AddEntry(Materialize(E.KeyNode, AHeap), AHeap.Undefined);
        end;
      end;
  end;
end;

function TJSStructuredClone.Instantiate(AHeap: TJSHeap): TJSValue;
var
  I: Integer;
  Node, BufferNode: TJSCloneNode;
  B, BufferValue: TJSArrayBuffer;
  T: TJSTypedArray;
  D: TJSDataView;
  C: TJSCollectionObject;
  DateObj: TJSDate;
  R: TJSRegExp;
  ErrObj: TJSObject;
  Proto: TJSObject;
begin
  // Повторная материализация должна создавать значения в новом heap-е;
  // кэш Value от предыдущего прохода не должен переиспользоваться.
  // EN: Re-materialization must create values in the target heap; the Value
  // cache from a previous pass must not be reused.
  for I := 0 to FNodes.Count - 1 do
    FNodes.NodeAt(I).Value := nil;

  // Pass 1: ArrayBuffer-ы, чтобы views могли ссылаться на уже созданный объект.
  // EN: Pass 1: ArrayBuffers, so views can reference an existing object.
  for I := 0 to FNodes.Count - 1 do
  begin
    Node := FNodes.NodeAt(I);
    if Node.Kind = jckSharedArrayBuffer then
    begin
      Proto := GlobalPrototype(AHeap, 'SharedArrayBuffer');
      B := TJSArrayBuffer.CreateShared(AHeap, Proto, Node.SharedData);
      AHeap.Register(B);
      Node.Value := B;
      Continue;
    end;
    if Node.Kind <> jckArrayBuffer then
      Continue;
    Proto := GlobalPrototype(AHeap, 'ArrayBuffer');
    B := TJSArrayBuffer.Create(AHeap, Proto, Node.IntValue,
      Node.MaxByteLength, Node.Resizable);
    AHeap.Register(B);
    if (Node.IntValue > 0) and (Node.Data <> nil) and (B.Bytes <> nil) then
    begin
      Node.Data.Position := 0;
      Node.Data.ReadBuffer(B.Bytes^, Node.IntValue);
    end;
    Node.Value := B;
  end;

  // Pass 2: остальные объекты/примитивы-контейнеры.
  // EN: Pass 2: remaining objects/containers.
  for I := 0 to FNodes.Count - 1 do
  begin
    Node := FNodes.NodeAt(I);
    if Node.Value <> nil then
      Continue;
    case Node.Kind of
      jckObject:
        Node.Value := AHeap.NewObject(AHeap.ObjectPrototype);
      jckArray:
        Node.Value := AHeap.NewArray(AHeap.ArrayPrototype);
      jckMap:
        begin
          Proto := GlobalPrototype(AHeap, 'Map');
          C := TJSCollectionObject.Create(AHeap, Proto, ckMap, 'Map');
          AHeap.Register(C);
          Node.Value := C;
        end;
      jckSet:
        begin
          Proto := GlobalPrototype(AHeap, 'Set');
          C := TJSCollectionObject.Create(AHeap, Proto, ckSet, 'Set');
          AHeap.Register(C);
          Node.Value := C;
        end;
      jckDate:
        begin
          Proto := GlobalPrototype(AHeap, 'Date');
          DateObj := TJSDate.Create(AHeap, Proto, Node.NumberValue);
          AHeap.Register(DateObj);
          Node.Value := DateObj;
        end;
      jckRegExp:
        begin
          R := CreateRegExp(AHeap, Node.StringValue, Node.NameValue);
          AHeap.Register(R);
          Node.Value := R;
        end;
      jckError:
        begin
          Proto := GlobalPrototype(AHeap, Node.NameValue);
          if not IsErrorClass(Node.NameValue) then
            Proto := AHeap.ObjectPrototype;
          ErrObj := AHeap.NewObjectWithClass(Proto, Node.NameValue);
          Node.Value := ErrObj;
          ErrObj.DefineDataProperty('message', AHeap.NewString(Node.StringValue),
            True, False, True);
          if Node.BufferNode <> nil then
            ErrObj.DefineDataProperty('cause',
              Materialize(Node.BufferNode, AHeap), True, False, True);
        end;
      jckTypedArray:
        begin
          BufferNode := Node.BufferNode;
          if (BufferNode = nil) or not (BufferNode.Value is TJSArrayBuffer) then
            raise CloneError('typed array buffer is missing');
          BufferValue := TJSArrayBuffer(BufferNode.Value);
          Proto := GlobalPrototype(AHeap,
            CloneTypedArrayName(Node.TypedArrayKind));
          T := TJSTypedArray.Create(AHeap, Proto, BufferValue,
            Node.TypedArrayKind, Node.ByteOffset, Node.ByteLength,
            Node.AutoLength);
          AHeap.Register(T);
          Node.Value := T;
        end;
      jckDataView:
        begin
          BufferNode := Node.BufferNode;
          if (BufferNode = nil) or not (BufferNode.Value is TJSArrayBuffer) then
            raise CloneError('DataView buffer is missing');
          BufferValue := TJSArrayBuffer(BufferNode.Value);
          Proto := GlobalPrototype(AHeap, 'DataView');
          D := TJSDataView.Create(AHeap, Proto, BufferValue, Node.ByteOffset,
            Node.ByteLength, Node.AutoLength);
          AHeap.Register(D);
          Node.Value := D;
        end;
    end;
  end;

  // Pass 3: свойства/элементы коллекций.
  // EN: Pass 3: properties/collection entries.
  for I := 0 to FNodes.Count - 1 do
    FillNode(FNodes.NodeAt(I), AHeap);

  if FRoot.Value <> nil then
    Result := FRoot.Value
  else
    Result := NewPrimitive(FRoot, AHeap);
end;

constructor TJSWorkerEvent.Create(AKind: TJSWorkerEventKind;
  AGraph: TJSStructuredClone; const AMessageText: UnicodeString);
begin
  inherited Create;
  Kind := AKind;
  Graph := AGraph;
  MessageText := AMessageText;
end;

destructor TJSWorkerEvent.Destroy;
begin
  Graph.Free;
  inherited Destroy;
end;

function TJSWorkerEventList.EventAt(AIndex: Integer): TJSWorkerEvent;
begin
  Result := TJSWorkerEvent(Items[AIndex]);
end;

procedure TJSWorkerEventList.AddEvent(AEvent: TJSWorkerEvent);
begin
  inherited Add(Pointer(AEvent));
end;

function TJSWorkerEventList.TakeFirst: TJSWorkerEvent;
begin
  if Count = 0 then
    Exit(nil);
  Result := EventAt(0);
  Delete(0);
end;

constructor TJSWorkerThread.Create(AWorker: TJSWorker);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FWorker := AWorker;
end;

procedure TJSWorkerThread.Execute;
begin
  FWorker.ThreadMain;
end;

constructor TJSWorker.Create(const ASource: UnicodeString;
  const ASourceName: UnicodeString);
begin
  inherited Create;
  FSource := ASource;
  FSourceName := ASourceName;
  FLock := TCriticalSection.Create;
  FInboxEvent := TEvent.Create(nil, False, False, '');
  FInbox := TList.Create;
  FOutbox := TJSWorkerEventList.Create;
  FThread := nil;
  FStatus := jwsCreated;
  FStopRequested := False;
  FStarted := False;
  FLastError := '';
  FOnMessage := nil;
  FOnError := nil;
  FStepLimit := 0;
  FTimeLimitMs := 0;
  FMemoryLimit := 0;
  FGCThreshold := 0;
  FAutoGC := True;
  FWorkerEngine := nil;
end;

destructor TJSWorker.Destroy;
begin
  Terminate;
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FThread.Free;
  end;
  while FInbox.Count > 0 do
  begin
    TJSStructuredClone(FInbox[0]).Free;
    FInbox.Delete(0);
  end;
  FInbox.Free;
  while FOutbox.Count > 0 do
    FOutbox.TakeFirst.Free;
  FOutbox.Free;
  FInboxEvent.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TJSWorker.SetStatus(AStatus: TJSWorkerStatus);
begin
  FLock.Enter;
  try
    FStatus := AStatus;
  finally
    FLock.Leave;
  end;
end;

function TJSWorker.GetStatus: TJSWorkerStatus;
begin
  FLock.Enter;
  try
    Result := FStatus;
  finally
    FLock.Leave;
  end;
end;

function TJSWorker.GetLastError: UnicodeString;
begin
  FLock.Enter;
  try
    Result := FLastError;
  finally
    FLock.Leave;
  end;
end;

procedure TJSWorker.RequestStop;
begin
  FLock.Enter;
  try
    FStopRequested := True;
  finally
    FLock.Leave;
  end;
  FInboxEvent.SetEvent;
end;

procedure TJSWorker.PushOutbox(AEvent: TJSWorkerEvent);
begin
  FLock.Enter;
  try
    FOutbox.AddEvent(AEvent);
  finally
    FLock.Leave;
  end;
end;

function TJSWorker.TakeInbox: TJSStructuredClone;
begin
  Result := nil;
  FLock.Enter;
  try
    if FInbox.Count > 0 then
    begin
      Result := TJSStructuredClone(FInbox[0]);
      FInbox.Delete(0);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TJSWorker.Start;
begin
  if FStarted then
    raise EJSWorkerError.Create('TJSWorker: already started');
  FStarted := True;
  SetStatus(jwsStarting);
  FThread := TJSWorkerThread.Create(Self);
  FThread.Start;
end;

procedure TJSWorker.Terminate;
begin
  RequestStop;
end;

procedure TJSWorker.WaitFor;
begin
  if FThread <> nil then
    FThread.WaitFor;
end;

procedure TJSWorker.PostMessage(const AValue: TJSValue;
  ATransfer: TJSValueList);
var
  Graph: TJSStructuredClone;
begin
  if GetStatus in [jwsStopped, jwsFailed] then
    raise EJSWorkerError.Create('TJSWorker: worker is not running');
  Graph := TJSStructuredClone.Create(AValue, ATransfer);
  FLock.Enter;
  try
    FInbox.Add(Pointer(Graph));
  finally
    FLock.Leave;
  end;
  FInboxEvent.SetEvent;
end;

function TJSWorker.Poll(const AEngine: TJSEngine): Integer;
var
  E: TJSWorkerEvent;
  V: TJSValue;
  Token: Int64;
begin
  Result := 0;
  if AEngine = nil then
    raise EJSWorkerError.Create('TJSWorker.Poll: engine is nil');
  while True do
  begin
    FLock.Enter;
    try
      E := FOutbox.TakeFirst;
    finally
      FLock.Leave;
    end;
    if E = nil then
      Break;
    try
      if E.Kind = jwekError then
      begin
        FLock.Enter;
        try
          FLastError := E.MessageText;
        finally
          FLock.Leave;
        end;
        if Assigned(FOnError) then
          FOnError(Self, E.MessageText);
      end
      else
      begin
        if Assigned(FOnMessage) then
        begin
          V := E.Graph.Instantiate(AEngine.Global.Heap);
          // Callback может вызвать Evaluate/GC; защищаем значение на всё
          // время callback-а, чтобы контракт «valid until return» выполнялся.
          // EN: The callback may call Evaluate/GC; protect the value for the
          // whole callback so "valid until return" holds.
          Token := AEngine.Protect(V);
          try
            FOnMessage(Self, V);
          finally
            AEngine.Unprotect(Token);
          end;
        end;
      end;
      Inc(Result);
    finally
      E.Free;
    end;
  end;
end;

function TJSWorker.WorkerPostMessage(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: TJSValue;
  Transfer: TJSValueList;
  Graph: TJSStructuredClone;
begin
  if (AArgs = nil) or (AArgs.Count = 0) then
    V := FWorkerEngine.Global.Heap.Undefined
  else
    V := AArgs.ValueAt(0);
  if (AArgs <> nil) and (AArgs.Count > 1) then
    Transfer := TransferListFromValue(AArgs.ValueAt(1))
  else
    Transfer := nil;
  try
    Graph := TJSStructuredClone.Create(V, Transfer);
  finally
    Transfer.Free;
  end;
  PushOutbox(TJSWorkerEvent.Create(jwekMessage, Graph, ''));
  Result := FWorkerEngine.Global.Heap.Undefined;
end;

function TJSWorker.WorkerClose(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  RequestStop;
  Result := FWorkerEngine.Global.Heap.Undefined;
end;

procedure TJSWorker.DispatchMessage(AGraph: TJSStructuredClone);
var
  Data, Handler, EventValue: TJSValue;
  EventObj: TJSObject;
  Args: TJSValueList;
begin
  Data := AGraph.Instantiate(FWorkerEngine.Global.Heap);
  EventObj := FWorkerEngine.NewObject;
  EventObj.DefineDataProperty('data', Data, True, True, True);
  EventValue := EventObj;
  Handler := FWorkerEngine.GetGlobal('onmessage');
  if Handler is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(EventValue);
      TJSFunction(Handler).Call(FWorkerEngine.Global, Args);
    finally
      Args.Free;
    end;
  end;
end;

procedure TJSWorker.ProcessEventLoop;
var
  Graph: TJSStructuredClone;
  Started: Boolean;
begin
  Started := False;
  while GetStatus <> jwsStopped do
  begin
    FLock.Enter;
    try
      if FStopRequested then
        Break;
    finally
      FLock.Leave;
    end;
    Graph := TakeInbox;
    if Graph <> nil then
    begin
      if not Started then
      begin
        SetStatus(jwsRunning);
        Started := True;
      end;
      try
        try
          DispatchMessage(Graph);
        except
          on E: EJSThrow do
            PushOutbox(TJSWorkerEvent.Create(jwekError,
              nil, UnicodeString(E.Message)));
          on E: Exception do
            PushOutbox(TJSWorkerEvent.Create(jwekError,
              nil, UnicodeString(E.Message)));
        end;
        FWorkerEngine.ProcessDeferred(0, False, -1);
      finally
        Graph.Free;
      end;
    end
    else
    begin
      if not Started then
      begin
        SetStatus(jwsRunning);
        Started := True;
      end;
      FWorkerEngine.ProcessDeferred(0, False, -1);
      FInboxEvent.WaitFor(1);
    end;
  end;
end;

procedure TJSWorker.ThreadMain;
var
  Msg: UnicodeString;
begin
  FWorkerEngine := TJSEngine.Create;
  try
    if FStepLimit > 0 then
      FWorkerEngine.StepLimit := FStepLimit;
    if FTimeLimitMs > 0 then
      FWorkerEngine.TimeLimitMs := FTimeLimitMs;
    if FMemoryLimit > 0 then
      FWorkerEngine.MemoryLimit := FMemoryLimit;
    if FGCThreshold > 0 then
      FWorkerEngine.GCThreshold := FGCThreshold;
    FWorkerEngine.GCAutoEnabled := FAutoGC;
    FWorkerEngine.AtomicsWaitAllowed := True;
    FWorkerEngine.SetGlobal('self', FWorkerEngine.Global);
    FWorkerEngine.RegisterFunction('postMessage', @WorkerPostMessage);
    FWorkerEngine.RegisterFunction('close', @WorkerClose);
    FWorkerEngine.Evaluate(FSource, FSourceName);
    SetStatus(jwsRunning);
    ProcessEventLoop;
    SetStatus(jwsStopped);
  except
    on E: EJSThrow do
    begin
      if E.Value <> nil then
        Msg := E.Value.ToString
      else
        Msg := UnicodeString(E.Message);
      FLock.Enter;
      try
        FLastError := Msg;
      finally
        FLock.Leave;
      end;
      PushOutbox(TJSWorkerEvent.Create(jwekError, nil, Msg));
      SetStatus(jwsFailed);
    end;
    on E: Exception do
    begin
      Msg := UnicodeString(E.Message);
      FLock.Enter;
      try
        FLastError := Msg;
      finally
        FLock.Leave;
      end;
      PushOutbox(TJSWorkerEvent.Create(jwekError, nil, Msg));
      SetStatus(jwsFailed);
    end;
  end;
  FreeAndNil(FWorkerEngine);
end;

function TJSWorkerList.WorkerAt(AIndex: Integer): TJSWorker;
begin
  Result := TJSWorker(Items[AIndex]);
end;

procedure TJSWorkerList.AddWorker(AWorker: TJSWorker);
begin
  inherited Add(Pointer(AWorker));
end;

constructor TJSWorkerManager.Create;
begin
  inherited Create;
  FWorkers := TJSWorkerList.Create;
end;

destructor TJSWorkerManager.Destroy;
var
  I: Integer;
begin
  TerminateAll;
  WaitForAll;
  for I := 0 to FWorkers.Count - 1 do
    FWorkers.WorkerAt(I).Free;
  FWorkers.Free;
  inherited Destroy;
end;

function TJSWorkerManager.GetCount: Integer;
begin
  Result := FWorkers.Count;
end;

function TJSWorkerManager.Add(const ASource: UnicodeString;
  const ASourceName: UnicodeString): TJSWorker;
begin
  Result := TJSWorker.Create(ASource, ASourceName);
  FWorkers.AddWorker(Result);
end;

procedure TJSWorkerManager.StartAll;
var
  I: Integer;
begin
  for I := 0 to FWorkers.Count - 1 do
    if FWorkers.WorkerAt(I).Status = jwsCreated then
      FWorkers.WorkerAt(I).Start;
end;

procedure TJSWorkerManager.TerminateAll;
var
  I: Integer;
begin
  for I := 0 to FWorkers.Count - 1 do
    FWorkers.WorkerAt(I).Terminate;
end;

procedure TJSWorkerManager.WaitForAll;
var
  I: Integer;
begin
  for I := 0 to FWorkers.Count - 1 do
    FWorkers.WorkerAt(I).WaitFor;
end;

function TJSWorkerManager.Poll(const AEngine: TJSEngine): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FWorkers.Count - 1 do
    Inc(Result, FWorkers.WorkerAt(I).Poll(AEngine));
end;

end.
