unit jstypedarray;
{$mode objfpc}{$H+}

{ jstypedarray — ArrayBuffer, DataView и типизированные массивы. /
  ArrayBuffer, DataView, and typed arrays.
  Per-realm: ArrayBuffer/DataView/TypedArray прототипы и конструкторы создаются в Setup каждого realm и хранятся в TJSRealm.
  Per-realm: ArrayBuffer/DataView/TypedArray prototypes and constructors are created by each realm Setup and kept in TJSRealm.
  Назначение: ES2015 binary data и BigInt-виды BIN-4. ArrayBuffer владеет
  выделенным byte backing store; SharedArrayBuffer использует refcounted
  shared store; DataView и typed arrays — view-объекты, которые трассируют
  buffer и проверяют byteOffset/byteLength.
  EN: Purpose: ES2015 binary data and BIN-4 BigInt views. ArrayBuffer owns an
  allocated byte backing store; SharedArrayBuffer uses a refcounted shared
  store; DataView/typed arrays are views that trace the buffer and validate
  byteOffset/byteLength.
  Устройство: все чтения/записи выполняются через PByte и явный little-endian
  для typed arrays; DataView принимает littleEndian-флаг. Backing store входит
  в MemoryLimit (growable SAB списывает только фактическую дельту роста,
  проверяет лимит до ReallocMem и откатывает учёт при ошибке), а buffer
  является GC-ребёнком каждого view. Shared store учитывается один раз на heap
  (per-heap account с учётом всех wrapper-ов и снимком при росте из другого
  heap-а); доступ к shared-байтам и grow сериализуются критической секцией
  store. DataView-операции под уже взятым LockShared используют unlocked-
  проверки длины/границ без повторного входа в критическую секцию.
  TJSTypedArray выставляет битовый флаг jofIsIntegerIndexed для горячих
  проверок.
  EN: Design: reads/writes go through PByte with explicit little-endian for
  typed arrays; DataView honors littleEndian. The backing store is counted by
  MemoryLimit and each view traces its buffer. `TypedArray.prototype.slice`
  copies raw bytes when source and result share an element kind (preserving
  NaN/-0 bits; overlapping same-store copies go byte-by-byte forward per spec).
  Связи: создаётся jsengine после jsstdlib; использует jscore/jsvm/jsbigint. }

interface

uses
  SysUtils, Classes, SyncObjs, Math, jscore, jsvm, jsbigint;

type
  TJSTypedArrayKind = (takInt8, takUint8, takUint8Clamped, takInt16, takUint16,
    takInt32, takUint32, takFloat16, takFloat32, takFloat64, takBigInt64,
    takBigUint64);

  // Один waiter Atomics.wait/waitAsync. Event создаётся вручную и
  // сигнализируется notify; waiter освобождает его сам.
  // EN: One Atomics.wait/waitAsync waiter. The event is manual-reset and
  // signalled by notify; the waiter frees it itself.
  TJSAtomicsWaiter = class
  public
    Event: TEvent;
    Notified: Boolean;
    constructor Create(AWithEvent: Boolean = True);
    destructor Destroy; override;
  end;

  TJSAtomicsWaiterList = class(TList)
  public
    function WaiterAt(AIndex: Integer): TJSAtomicsWaiter;
    procedure AddWaiter(AWaiter: TJSAtomicsWaiter);
    procedure RemoveWaiter(AWaiter: TJSAtomicsWaiter);
  end;

  // Учёт shared backing store в одном heap-е: один TJSSharedBufferData может
  // иметь несколько wrapper-ов в одном engine (structured clone roundtrip),
  // поэтому байты хранилища считаются один раз на heap. AccountedLength —
  // ровно та величина, которая была добавлена в MemoryUsed этого heap-а
  // (рост, инициированный другим engine, не перекладывается на этот heap).
  // EN: Accounting of a shared backing store in one heap: several wrappers in
  // one engine may reference the same store, so bytes are counted once per
  // heap. AccountedLength is the amount actually added to that heap's
  // MemoryUsed (growth initiated by another engine is not charged here).
  TJSSharedHeapAccount = class
  public
    Heap: TJSHeap;
    AccountedLength: Int64;
    WrapperCount: Integer;
  end;

  TJSSharedHeapAccountList = class(TList)
  public
    function Find(AHeap: TJSHeap): TJSSharedHeapAccount;
    procedure AddAccount(AAccount: TJSSharedHeapAccount);
    procedure RemoveAccount(AAccount: TJSSharedHeapAccount);
  end;

  // Backing store SharedArrayBuffer: байты и waiters общие для нескольких
  // движков; refcount и lock защищают доступ между worker-потоками.
  // Accounts хранит per-heap учёт под тем же Lock.
  // EN: SharedArrayBuffer backing store: bytes and waiters are shared by
  // multiple engines; refcount and lock protect cross-worker access.
  // Accounts tracks per-heap accounting under the same Lock.
  TJSSharedBufferData = class
  private
    FRefCount: Integer;
  public
    Bytes: PByte;
    ByteLength: Int64;
    MaxByteLength: Int64;
    Growable: Boolean;
    Lock: TCriticalSection;
    Waiters: TJSAtomicsWaiterList;
    Accounts: TJSSharedHeapAccountList;
    constructor Create(AByteLength: Int64; AMaxByteLength: Int64 = -1;
      AGrowable: Boolean = False);
    destructor Destroy; override;
    procedure Grow(ANewLength: Int64);
    procedure AddRef;
    procedure Release;
    // Вызываются под Lock: добавляет wrapper в учёт heap-а (AIsNew=True для
    // первого wrapper-а этого heap-а, без списания) либо снимает его.
    // EN: Called under Lock: adds a wrapper to a heap's account (AIsNew=True
    // for the heap's first wrapper, no charge yet) or releases one.
    function AcquireHeapAccount(AHeap: TJSHeap;
      out AIsNew: Boolean): TJSSharedHeapAccount;
    procedure ReleaseHeapAccount(AAccount: TJSSharedHeapAccount);
    function AddWaiter(AWithEvent: Boolean = True): TJSAtomicsWaiter;
    procedure RemoveWaiter(AWaiter: TJSAtomicsWaiter);
    function NotifyWaiters(ACount: Integer): Integer;
    property RefCount: Integer read FRefCount;
  end;

  TJSArrayBuffer = class(TJSObject)
  private
    FBytes: PByte;
    FByteLength: Int64;
    FMaxByteLength: Int64;
    FResizable: Boolean;
    FCreatedResizable: Boolean;
    FDetached: Boolean;
    FShared: TJSSharedBufferData;
    FSharedAccount: TJSSharedHeapAccount;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject; AByteLength: Int64;
      AMaxByteLength: Int64 = -1; AResizable: Boolean = False);
    constructor CreateShared(AHeap: TJSHeap; APrototype: TJSObject;
      AData: TJSSharedBufferData);
    destructor Destroy; override;
    procedure ResizeBuffer(ANewLength: Int64);
    procedure DetachBuffer;
    function GetBytes: PByte;
    function GetByteLength: Int64;
    // Длина без повторного захвата LockShared; вызывающая сторона уже
    // держит LockShared (или буфер не shared).
    // EN: Length without re-entering LockShared; the caller already holds
    // LockShared (or the buffer is not shared).
    function GetByteLengthUnlocked: Int64;
    function GetMaxByteLength: Int64;
    function GetGrowable: Boolean;
    procedure LockShared;
    procedure UnlockShared;
    procedure GrowShared(ANewLength: Int64);
    property Bytes: PByte read GetBytes;
    property ByteLength: Int64 read GetByteLength;
    property MaxByteLength: Int64 read GetMaxByteLength;
    property Resizable: Boolean read FCreatedResizable;
    property CreatedResizable: Boolean read FCreatedResizable;
    property Detached: Boolean read FDetached;
    property SharedData: TJSSharedBufferData read FShared;
    property Growable: Boolean read GetGrowable;
    function GetIsShared: Boolean;
    property IsShared: Boolean read GetIsShared;
  end;

  TJSDataView = class(TJSObject)
  private
    FBuffer: TJSArrayBuffer;
    FByteOffset: Int64;
    FByteLength: Int64;
    FAutoLength: Boolean;
    function GetByteLength: Int64;
    function GetByteLengthUnlocked: Int64;
  public
    function IsOutOfBounds: Boolean;
    // Варианты под уже взятым Buffer.LockShared (DataViewCallback).
    // EN: Variants for callers already holding Buffer.LockShared
    // (DataViewCallback).
    function IsOutOfBoundsUnlocked: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      ABuffer: TJSArrayBuffer; AByteOffset, AByteLength: Int64;
      AAutoLength: Boolean = False);
    procedure TraceChildren(AHeap: TJSHeap); override;
    property Buffer: TJSArrayBuffer read FBuffer;
    property ByteOffset: Int64 read FByteOffset;
    property ByteLength: Int64 read GetByteLength;
    property AutoLength: Boolean read FAutoLength;
  end;

  TJSTypedArray = class(TJSObject)
  private
    FBuffer: TJSArrayBuffer;
    FByteOffset: Int64;
    FLength: Int64;
    FAutoLength: Boolean;
    FKind: TJSTypedArrayKind;
    function GetLengthValue: Int64;
    procedure MaterializeIndices;
    procedure MaterializeIndex(AIndex: Int64);
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      ABuffer: TJSArrayBuffer; AKind: TJSTypedArrayKind;
      AByteOffset, ALength: Int64; AAutoLength: Boolean = False);
    function Get(const AName: UnicodeString): TJSValue; override;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); override;
    function HasProperty(const AName: UnicodeString): Boolean; override;
    function DeleteProperty(const AName: UnicodeString;
      AThrow: Boolean): Boolean; override;
    function SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
      const AReceiver: TJSValue; AThrow: Boolean): Boolean; override;
    function GetOwnProperty(const AName: UnicodeString): TJSProperty; override;
    function GetProperties: TJSPropertyMap; override;
    procedure CollectOwnKeys(AList: TJSStringList); override;
    function UsesExoticDefineOwnProperty: Boolean; override;
    function IsIntegerIndexedObject: Boolean; override;
    function PreventExtensions: Boolean; override;
    function IteratorLength: Int64; override;
    function IteratorOutOfBounds: Boolean; override;
    function DefineDataProperty(const AName: UnicodeString; AValue: TJSValue;
      AWritable, AEnumerable, AConfigurable: Boolean): Boolean; override;
    function DefineDataPropertyEx(const AName: UnicodeString; AValue: TJSValue;
      AHasValue, AWritable, AHasWritable, AEnumerable, AHasEnumerable,
      AConfigurable, AHasConfigurable: Boolean): Boolean; override;
    function DefineAccessorProperty(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
      override;
    function DefineAccessorPropertyEx(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
      AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
      override;
    procedure TraceChildren(AHeap: TJSHeap); override;
    procedure PropertyDefined(const AName: UnicodeString;
      const AValue: TJSValue; AIsAccessor: Boolean); override;
    function IsOutOfBounds: Boolean;
    function RequireValidLength: Int64;
    function GetElement(AIndex: Int64): TJSValue;
    procedure SetElement(AIndex: Int64; const AValue: TJSValue);
    function GetByteLengthValue: Int64;
    property Buffer: TJSArrayBuffer read FBuffer;
    property ByteOffset: Int64 read FByteOffset;
    property ByteLength: Int64 read GetByteLengthValue;
    property LengthValue: Int64 read GetLengthValue;
    property AutoLength: Boolean read FAutoLength;
    property Kind: TJSTypedArrayKind read FKind;
  end;

  TJSTypedArrays = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FVM: TJSVM;
    FArrayBufferPrototype: TJSObject;
    FSharedArrayBufferPrototype: TJSObject;
    FDataViewPrototype: TJSObject;
    FTypedArrayPrototype: TJSObject;
    FTypedArrayCtor: TJSFunction;
    FPrototypes: array[TJSTypedArrayKind] of TJSObject;
    FConstructors: array[TJSTypedArrayKind] of TJSFunction;
    function KindName(AKind: TJSTypedArrayKind): UnicodeString;
    function KindBytes(AKind: TJSTypedArrayKind): Integer;
    function KindIsBigInt(AKind: TJSTypedArrayKind): Boolean;
    function PrototypeForNewTarget(ADefault: TJSObject): TJSObject;
    function NewArrayBuffer(AByteLength: Int64; AMaxByteLength: Int64 = -1;
      AResizable: Boolean = False): TJSArrayBuffer;
    function NewTypedArray(APrototype: TJSObject; AKind: TJSTypedArrayKind;
      ABuffer: TJSArrayBuffer; AByteOffset, ALength: Int64;
      AAutoLength: Boolean = False): TJSTypedArray;
    function NewTypedArrayByLength(APrototype: TJSObject;
      AKind: TJSTypedArrayKind; ALength: Int64): TJSTypedArray;
    function ResolveSpecies(AThis: TJSTypedArray): TJSValue;
    function SpeciesCreate(AThis: TJSTypedArray; ALength: Int64): TJSTypedArray;
    function SpeciesCreateArgs(AThis: TJSTypedArray; ABuffer: TJSArrayBuffer;
      AOffset, ALength: Int64; AAuto: Boolean = False): TJSTypedArray;
    function ToIndexValue(const AValue: TJSValue): Int64;
    function ToLengthValue(const AValue: TJSValue): Int64;
    function ToIntegerValue(const AValue: TJSValue): Int64;
    function ArgAt(AArgs: TJSValueList; AIndex: Integer;
      const ADefault: TJSValue): TJSValue;
    // ToObject для примитивов (null/undefined → TypeError); обёртки создаются
    // с соответствующими встроенными прототипами.
    // EN: ToObject for primitives (null/undefined → TypeError); wrappers use
    // EN: the matching built-in prototypes.
    function ToObjectValue(const AValue: TJSValue): TJSObject;
    function CallbackFunction(const AValue: TJSValue): TJSFunction;
    function ConstructFromIterable(APrototype: TJSObject;
      AKind: TJSTypedArrayKind; const AValue: TJSValue): TJSTypedArray;
    function ConstructFromArrayLike(APrototype: TJSObject;
      AKind: TJSTypedArrayKind; const AValue: TJSValue): TJSTypedArray;
    function ConstructFromValues(APrototype: TJSObject;
      AKind: TJSTypedArrayKind; AValues: TJSValueList): TJSTypedArray;
    function ArrayBufferConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayBufferCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SharedArrayBufferConstructor(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SharedArrayBufferCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SharedArrayBufferGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayBufferIsView(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayBufferGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayBufferSpeciesGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayBufferSpecies(const AThis: TJSArrayBuffer;
      ALength: Int64): TJSArrayBuffer;
    function NewSharedArrayBuffer(AByteLength: Int64;
      AMaxByteLength: Int64 = -1; AGrowable: Boolean = False): TJSArrayBuffer;
    function SharedArrayBufferSpecies(const AThis: TJSArrayBuffer;
      ALength: Int64): TJSArrayBuffer;
    function DataViewConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function DataViewCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function DataViewGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function TypedArrayConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function TypedArrayCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function TypedArrayGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function TypedArrayToStringTagGetter(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function TypedArrayIterator(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function TypedArrayStaticCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function Uint8ArrayStaticCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function Uint8ArrayCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineNative(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
    procedure DefineGlobal(const AName: AnsiString; AValue: TJSValue);
    function NewConstructor(const AName: AnsiString;
      ACallback: TJSFunctionCallback; APrototype: TJSObject;
      ALength: Integer; ADefer: Boolean): TJSFunction;
    procedure SetupArrayBuffer;
    procedure SetupSharedArrayBuffer;
    procedure SetupDataView;
    procedure SetupTypedArrays;
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
    procedure Setup;
    // GC-корни прототипов/конструкторов ArrayBuffer/SharedArrayBuffer/
    // DataView/TypedArrays, используемых support-ом после удаления глобалов.
    // EN: GC roots for ArrayBuffer/SharedArrayBuffer/DataView/TypedArrays
    // prototypes/constructors used by support after globals are deleted.
    procedure MarkRoots(AHeap: TJSHeap);
  end;

implementation

type
  TArrayBufferOp = (aboSlice, aboResize, aboTransfer, aboTransferToFixed);
  TDataViewOp = (dvoGetInt8, dvoGetUint8, dvoGetInt16, dvoGetUint16,
    dvoGetInt32, dvoGetUint32, dvoGetFloat16, dvoGetFloat32, dvoGetFloat64,
    dvoGetBigInt64, dvoGetBigUint64, dvoSetInt8, dvoSetUint8, dvoSetInt16,
    dvoSetUint16, dvoSetInt32, dvoSetUint32, dvoSetFloat16, dvoSetFloat32,
    dvoSetFloat64, dvoSetBigInt64, dvoSetBigUint64);
  TTypedArrayOp = (taoSet, taoSubarray, taoSlice, taoMap, taoFilter, taoForEach,
    taoEvery, taoSome, taoReduce, taoReduceRight, taoFind, taoFindIndex,
    taoFindLast, taoFindLastIndex, taoIndexOf, taoLastIndexOf, taoIncludes,
    taoJoin, taoToLocaleString, taoToString, taoReverse, taoSort, taoFill,
    taoCopyWithin, taoAt, taoValues,
    taoKeys, taoEntries, taoToReversed, taoToSorted, taoWith);
  TTypedArrayGetterKind = (tagBuffer, tagByteLength, tagByteOffset, tagLength);
  TUint8ArrayOp = (u8FromBase64, u8ToBase64, u8FromHex, u8ToHex,
    u8SetFromBase64, u8SetFromHex);

procedure LockSharedPair(A, B: TJSArrayBuffer); forward;
procedure UnlockSharedPair(A, B: TJSArrayBuffer); forward;

function TypedArrayKindName(AKind: TJSTypedArrayKind): UnicodeString;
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

function TypedArrayKindBytes(AKind: TJSTypedArrayKind): Integer;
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

function TypedArrayKindIsBigInt(AKind: TJSTypedArrayKind): Boolean;
begin
  Result := AKind in [takBigInt64, takBigUint64];
end;



function Base64CharValue(C: WideChar; AUrl: Boolean): Integer;
begin
  if (C >= 'A') and (C <= 'Z') then Exit(Ord(C) - Ord('A'));
  if (C >= 'a') and (C <= 'z') then Exit(Ord(C) - Ord('a') + 26);
  if (C >= '0') and (C <= '9') then Exit(Ord(C) - Ord('0') + 52);
  if AUrl then
  begin
    if C = '-' then Exit(62);
    if C = '_' then Exit(63);
  end
  else
  begin
    if C = '+' then Exit(62);
    if C = '/' then Exit(63);
  end;
  Result := -1;
end;

type
  TBase64LastChunk = (b64Loose, b64Strict, b64StopBeforePartial);

function HexValue(C: WideChar): Integer; forward;

// Пропускает ASCII whitespace (TAB/LF/FF/CR/SPACE) начиная с AIndex.
// EN: Skips ASCII whitespace (TAB/LF/FF/CR/SPACE) starting at AIndex.
function Base64SkipWs(const S: UnicodeString; AIndex: Integer): Integer;
begin
  while AIndex < Length(S) do
  begin
    case S[AIndex + 1] of
      #9, #10, #12, #13, ' ': Inc(AIndex);
    else
      Break;
    end;
  end;
  Result := AIndex;
end;

// Приводит символ к стандартному алфавиту; False для символа вне алфавита.
// EN: Maps a character to the standard alphabet; False outside the alphabet.
function Base64MapChar(C: WideChar; AUrl: Boolean; out AMapped: WideChar): Boolean;
begin
  AMapped := C;
  if AUrl then
  begin
    if (C = '+') or (C = '/') then
      Exit(False);
    if C = '-' then
      AMapped := '+'
    else if C = '_' then
      AMapped := '/';
  end;
  Result := (Ord(AMapped) >= 0) and (Base64CharValue(AMapped, False) >= 0);
end;

// DecodeBase64Chunk: 2/3/4-символьный финальный chunk; возвращает байты.
// EN: DecodeBase64Chunk: 2/3/4-character final chunk; returns bytes.
function DecodeBase64Chunk(const AChunk: UnicodeString; AThrowOnExtraBits: Boolean;
  out ACount: Integer; out B0, B1, B2: Byte): Boolean;
var
  V1, V2, V3, V4: Integer;
  Bits: Cardinal;
  C1, C2, C3, C4: WideChar;
begin
  if Length(AChunk) < 2 then
    Exit(False);
  C1 := AChunk[1];
  C2 := AChunk[2];
  if Length(AChunk) >= 3 then C3 := AChunk[3] else C3 := 'A';
  if Length(AChunk) >= 4 then C4 := AChunk[4] else C4 := 'A';
  V1 := Base64CharValue(C1, False);
  V2 := Base64CharValue(C2, False);
  V3 := Base64CharValue(C3, False);
  V4 := Base64CharValue(C4, False);
  if (V1 < 0) or (V2 < 0) or (V3 < 0) or (V4 < 0) then
    Exit(False);
  Bits := (Cardinal(V1) shl 18) or (Cardinal(V2) shl 12) or
    (Cardinal(V3) shl 6) or Cardinal(V4);
  B0 := Byte(Bits shr 16);
  B1 := Byte(Bits shr 8);
  B2 := Byte(Bits);
  if Length(AChunk) = 2 then
  begin
    if AThrowOnExtraBits and (B1 <> 0) then
      Exit(False);
    ACount := 1;
  end
  else if Length(AChunk) = 3 then
  begin
    if AThrowOnExtraBits and (B2 <> 0) then
      Exit(False);
    ACount := 2;
  end
  else
    ACount := 3;
  Result := True;
end;

// FromBase64 по стадии Stage 4: возвращает False как SyntaxError; уже
// записанные байты сохраняются (нужно setFromBase64).
// EN: Stage 4 FromBase64: False means SyntaxError; already-written bytes stay
// EN: (needed by setFromBase64).
function FromBase64Impl(const S: UnicodeString; AUrl: Boolean;
  AMode: TBase64LastChunk; AMaxLen: Int64; ADest: PByte;
  out ARead, AWritten: Int64): Boolean;
var
  Index, Len, ChunkLen, ByteCount: Integer;
  Chunk: UnicodeString;
  Mapped: WideChar;
  C: WideChar;
  B0, B1, B2: Byte;
  Remaining: Int64;
  ReadPos: Int64;

  procedure AppendChunk;
  begin
    if AWritten + ByteCount > AMaxLen then
      raise EJSInternalError.Create('base64 decoder capacity');
    if ADest <> nil then
    begin
      ADest[AWritten] := B0;
      if ByteCount >= 2 then ADest[AWritten + 1] := B1;
      if ByteCount >= 3 then ADest[AWritten + 2] := B2;
    end;
    Inc(AWritten, ByteCount);
  end;

begin
  ARead := 0;
  AWritten := 0;
  if AMaxLen = 0 then
    Exit(True);
  Len := Length(S);
  Index := 0;
  Chunk := '';
  ChunkLen := 0;
  ReadPos := 0;
  while True do
  begin
    Index := Base64SkipWs(S, Index);
    if Index = Len then
    begin
      if ChunkLen > 0 then
      begin
        if AMode = b64StopBeforePartial then
        begin
          ARead := ReadPos;
          Exit(True);
        end;
        if AMode = b64Loose then
        begin
          if ChunkLen = 1 then
            Exit(False);
          if not DecodeBase64Chunk(Chunk, False, ByteCount, B0, B1, B2) then
            Exit(False);
          AppendChunk;
        end
        else
          Exit(False);
      end;
      ARead := Len;
      Exit(True);
    end;
    C := S[Index + 1];
    Inc(Index);
    if C = '=' then
    begin
      if ChunkLen < 2 then
        Exit(False);
      Index := Base64SkipWs(S, Index);
      if ChunkLen = 2 then
      begin
        if Index = Len then
        begin
          if AMode = b64StopBeforePartial then
          begin
            ARead := ReadPos;
            Exit(True);
          end;
          Exit(False);
        end;
        C := S[Index + 1];
        if C = '=' then
        begin
          Inc(Index);
          Index := Base64SkipWs(S, Index);
        end;
      end;
      if Index < Len then
        Exit(False);
      if not DecodeBase64Chunk(Chunk, AMode = b64Strict, ByteCount, B0, B1, B2) then
        Exit(False);
      AppendChunk;
      ARead := Len;
      Exit(True);
    end;
    if not Base64MapChar(C, AUrl, Mapped) then
      Exit(False);
    Remaining := AMaxLen - AWritten;
    if ((Remaining = 1) and (ChunkLen = 2)) or
      ((Remaining = 2) and (ChunkLen = 3)) then
    begin
      ARead := ReadPos;
      Exit(True);
    end;
    Chunk := Chunk + Mapped;
    Inc(ChunkLen);
    if ChunkLen = 4 then
    begin
      if not DecodeBase64Chunk(Chunk, False, ByteCount, B0, B1, B2) then
        Exit(False);
      AppendChunk;
      Chunk := '';
      ChunkLen := 0;
      ReadPos := Index;
      if AWritten = AMaxLen then
      begin
        ARead := ReadPos;
        Exit(True);
      end;
    end;
  end;
end;

// FromHex из Stage 4: нечётная длина — SyntaxError; читает до maxLength.
// EN: Stage 4 FromHex: odd length is a SyntaxError; reads up to maxLength.
function FromHexImpl(const S: UnicodeString; AMaxLen: Int64; ADest: PByte;
  out ARead, AWritten: Int64): Boolean;
var
  Len: Integer;
  H1, H2: Integer;
begin
  ARead := 0;
  AWritten := 0;
  Len := Length(S);
  if (Len mod 2) <> 0 then
    Exit(False);
  while (ARead < Len) and (AWritten < AMaxLen) do
  begin
    H1 := HexValue(S[ARead + 1]);
    H2 := HexValue(S[ARead + 2]);
    if (H1 < 0) or (H2 < 0) then
      Exit(False);
    if ADest <> nil then
      ADest[AWritten] := Byte(H1 * 16 + H2);
    Inc(ARead, 2);
    Inc(AWritten);
  end;
  Result := True;
end;

function EncodeBase64(P: PByte; AOffset, ALen: Int64; AUrl: Boolean;
  AOmitPadding: Boolean = False): UnicodeString;
const
  StdTable: AnsiString = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  UrlTable: AnsiString = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
var
  I: Int64;
  B1, B2, B3: Byte;
  Table: AnsiString;
begin
  if AUrl then Table := UrlTable else Table := StdTable;
  Result := '';
  I := 0;
  while I < ALen do
  begin
    B1 := P[AOffset + I];
    if I + 2 < ALen then
    begin
      B2 := P[AOffset + I + 1];
      B3 := P[AOffset + I + 2];
      Result := Result + UnicodeString(Table[(B1 shr 2) + 1]) +
        UnicodeString(Table[(((B1 and 3) shl 4) or (B2 shr 4)) + 1]) +
        UnicodeString(Table[(((B2 and 15) shl 2) or (B3 shr 6)) + 1]) +
        UnicodeString(Table[(B3 and 63) + 1]);
      Inc(I, 3);
    end
    else if I + 1 < ALen then
    begin
      B2 := P[AOffset + I + 1];
      Result := Result + UnicodeString(Table[(B1 shr 2) + 1]) +
        UnicodeString(Table[(((B1 and 3) shl 4) or (B2 shr 4)) + 1]) +
        UnicodeString(Table[((B2 and 15) shl 2) + 1]) + '=';
      Inc(I, 2);
    end
    else
    begin
      Result := Result + UnicodeString(Table[(B1 shr 2) + 1]) +
        UnicodeString(Table[((B1 and 3) shl 4) + 1]) + '==';
      Inc(I);
    end;
  end;
  if AOmitPadding then
    while (Length(Result) > 0) and (Result[Length(Result)] = '=') do
      Delete(Result, Length(Result), 1);
end;

function HexValue(C: WideChar): Integer;
begin
  if (C >= '0') and (C <= '9') then Exit(Ord(C) - Ord('0'));
  if (C >= 'a') and (C <= 'f') then Exit(Ord(C) - Ord('a') + 10);
  if (C >= 'A') and (C <= 'F') then Exit(Ord(C) - Ord('A') + 10);
  Result := -1;
end;

function HexEncode(P: PByte; AOffset, ALen: Int64): UnicodeString;
const
  Hex: AnsiString = '0123456789abcdef';
var
  I: Int64;
  B: Byte;
begin
  Result := '';
  for I := 0 to ALen - 1 do
  begin
    B := P[AOffset + I];
    Result := Result + UnicodeString(Hex[(B shr 4) + 1]) +
      UnicodeString(Hex[(B and 15) + 1]);
  end;
end;

function HalfToDouble(AHalf: Word): Double;
var
  Sign, Exp, Mant: Integer;
  R: Double;
begin
  Sign := (AHalf shr 15) and 1;
  Exp := (AHalf shr 10) and $1F;
  Mant := AHalf and $3FF;
  if Exp = 0 then
  begin
    if Mant = 0 then
      R := 0
    else
      R := Mant * 5.9604644775390625e-8;
  end
  else if Exp = 31 then
  begin
    if Mant = 0 then
      R := Infinity
    else
      R := NaN;
  end
  else
    R := (1024 + Mant) * Power(2, Exp - 25);
  if Sign = 1 then
    R := -R;
  Result := R;
end;

function DoubleToHalfBits(AValue: Double): Word;
var
  U, Full, Rest, HalfBit: QWord;
  Sign, Exp, E, Shift, Q, M10, HalfExp, HalfMant: Integer;
begin
  if IsNaN(AValue) then
    Exit($7E00);
  if IsInfinite(AValue) then
  begin
    if AValue < 0 then Exit($FC00) else Exit($7C00);
  end;
  if AValue = 0 then
  begin
    if (1 / AValue) < 0 then Exit($8000) else Exit(0);
  end;
  U := 0;
  Move(AValue, U, SizeOf(U));
  Sign := (U shr 63) and 1;
  Exp := (U shr 52) and $7FF;
  Full := U and $FFFFFFFFFFFFF;
  if Exp = 0 then
    Exit(Word(Sign shl 15));
  E := Exp - 1023;
  if E > 15 then
  begin
    if Sign = 1 then Exit($FC00) else Exit($7C00);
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
      if Sign = 1 then Exit($FC00) else Exit($7C00);
    end;
    HalfExp := E + 15;
    HalfMant := M10;
  end
  else
  begin
    Shift := 52 - (E + 24);
    if Shift > 53 then
      Exit(Word(Sign shl 15));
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
  Result := Word((Sign shl 15) or (HalfExp shl 10) or HalfMant);
end;

function ReadUIntAt(P: PByte; AOffset: Int64; ASize: Integer;
  ALittle: Boolean): QWord;
var
  I: Integer;
begin
  Result := 0;
  if P = nil then
    Exit;
  if ALittle then
    for I := ASize - 1 downto 0 do
      Result := (Result shl 8) or P[AOffset + I]
  else
    for I := 0 to ASize - 1 do
      Result := (Result shl 8) or P[AOffset + I];
end;

procedure WriteUIntAt(P: PByte; AOffset: Int64; ASize: Integer;
  AValue: QWord; ALittle: Boolean);
var
  I: Integer;
begin
  if P = nil then
    Exit;
  for I := 0 to ASize - 1 do
    if ALittle then
      P[AOffset + I] := Byte(AValue shr (8 * I))
    else
      P[AOffset + I] := Byte(AValue shr (8 * (ASize - 1 - I)));
end;

function ReadFloatAt(P: PByte; AOffset: Int64; ASize: Integer;
  ALittle: Boolean): Double;
var
  Q: QWord;
  S: Single;
begin
  Q := ReadUIntAt(P, AOffset, ASize, ALittle);
  if ASize = 4 then
  begin
    LongWord(S) := LongWord(Q);
    Result := S;
  end
  else
    Move(Q, Result, SizeOf(Result));
end;

procedure WriteFloatAt(P: PByte; AOffset: Int64; ASize: Integer;
  AValue: Double; ALittle: Boolean);
var
  Q: QWord;
  S: Single;
begin
  if ASize = 4 then
  begin
    S := AValue;
    Q := LongWord(S);
  end
  else
    Move(AValue, Q, SizeOf(Q));
  WriteUIntAt(P, AOffset, ASize, Q, ALittle);
end;


// CanonicalNumericIndexString: 0 — не числовой ключ (Ordinary), 1 — валидный
// целочисленный индекс, 2 — канонический, но невалидный (-0/NaN/дробный/...).
// EN: CanonicalNumericIndexString: 0 — not a numeric key (Ordinary), 1 — valid
// EN: integer index, 2 — canonical but invalid (-0/NaN/fractional/...).
function ParseTypedArrayIndex(const AName: UnicodeString; out AIndex: Int64): Byte;
var
  N: Double;
begin
  AIndex := -1;
  // "-0" — особый случай: ToString(-0) = "0", но сам ключ канонический.
  if AName = '-0' then
    Exit(2);
  N := JSStringToNumber(AName);
  if JSNumberToString(N) <> AName then
    Exit(0);
  if IsNaN(N) or IsInfinite(N) or (Int(N) <> N) or (N < 0) or
    (N > 9223372036854775807.0) then
    Exit(2);
  AIndex := Trunc(N);
  Result := 1;
end;

constructor TJSAtomicsWaiter.Create(AWithEvent: Boolean);
begin
  inherited Create;
  if AWithEvent then
    Event := TEvent.Create(nil, True, False, '')
  else
    Event := nil;
  Notified := False;
end;

destructor TJSAtomicsWaiter.Destroy;
begin
  Event.Free;
  inherited Destroy;
end;

function TJSAtomicsWaiterList.WaiterAt(AIndex: Integer): TJSAtomicsWaiter;
begin
  Result := TJSAtomicsWaiter(Items[AIndex]);
end;

procedure TJSAtomicsWaiterList.AddWaiter(AWaiter: TJSAtomicsWaiter);
begin
  inherited Add(Pointer(AWaiter));
end;

procedure TJSAtomicsWaiterList.RemoveWaiter(AWaiter: TJSAtomicsWaiter);
var
  I: Integer;
begin
  I := IndexOf(Pointer(AWaiter));
  if I >= 0 then
    Delete(I);
end;

function TJSSharedHeapAccountList.Find(AHeap: TJSHeap): TJSSharedHeapAccount;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := TJSSharedHeapAccount(Items[I]);
    if Result.Heap = AHeap then
      Exit;
  end;
  Result := nil;
end;

procedure TJSSharedHeapAccountList.AddAccount(
  AAccount: TJSSharedHeapAccount);
begin
  inherited Add(Pointer(AAccount));
end;

procedure TJSSharedHeapAccountList.RemoveAccount(
  AAccount: TJSSharedHeapAccount);
var
  I: Integer;
begin
  I := IndexOf(Pointer(AAccount));
  if I >= 0 then
    Delete(I);
end;

constructor TJSSharedBufferData.Create(AByteLength: Int64;
  AMaxByteLength: Int64; AGrowable: Boolean);
begin
  inherited Create;
  if AMaxByteLength < AByteLength then
    AMaxByteLength := AByteLength;
  if not AGrowable then
    AMaxByteLength := AByteLength;
  ByteLength := AByteLength;
  MaxByteLength := AMaxByteLength;
  Growable := AGrowable;
  Bytes := nil;
  FRefCount := 1;
  Lock := TCriticalSection.Create;
  Waiters := TJSAtomicsWaiterList.Create;
  Accounts := TJSSharedHeapAccountList.Create;
  if AByteLength > 0 then
  begin
    try
      GetMem(Bytes, AByteLength);
    except
      on EOutOfMemory do
        raise EJSThrow.Create('RangeError: SharedArrayBuffer is too large',
          nil, 0, 0);
    end;
    FillChar(Bytes^, AByteLength, 0);
  end;
end;

// Grow только увеличивает длину; вызывающая сторона уже проверила growable.
// EN: Grow only increases length; the caller has already checked growable.
procedure TJSSharedBufferData.Grow(ANewLength: Int64);
var
  OldLength: Int64;
begin
  Lock.Enter;
  try
    if ANewLength < ByteLength then
      raise EJSThrow.Create('RangeError: SharedArrayBuffer cannot shrink',
        nil, 0, 0);
    if ANewLength > MaxByteLength then
      raise EJSThrow.Create('RangeError: SharedArrayBuffer is too large',
        nil, 0, 0);
    if ANewLength = ByteLength then
      Exit;
    OldLength := ByteLength;
    try
      ReallocMem(Bytes, ANewLength);
    except
      on EOutOfMemory do
        raise EJSThrow.Create('RangeError: SharedArrayBuffer is too large',
          nil, 0, 0);
    end;
    FillChar(Bytes[OldLength], ANewLength - OldLength, 0);
    ByteLength := ANewLength;
  finally
    Lock.Leave;
  end;
end;

destructor TJSSharedBufferData.Destroy;
var
  I: Integer;
begin
  if Waiters <> nil then
  begin
    I := 0;
    while I < Waiters.Count do
    begin
      if Waiters.WaiterAt(I).Event <> nil then
        Waiters.WaiterAt(I).Event.SetEvent;
      Inc(I);
    end;
  end;
  if Bytes <> nil then
  begin
    FreeMem(Bytes);
    Bytes := nil;
  end;
  // Штатно список пуст: каждый wrapper снимает свой учёт в Destroy до
  // Release store. Оставшиеся записи освобождаем без обращения к heap-у,
  // чтобы не оставить утечку при аварийном пути.
  // EN: Normally empty: every wrapper releases its account in Destroy before
  // releasing the store. Free leftovers without touching the heap to avoid a
  // leak on an abnormal path.
  if Accounts <> nil then
  begin
    for I := 0 to Accounts.Count - 1 do
      TJSSharedHeapAccount(Accounts.Items[I]).Free;
    Accounts.Free;
    Accounts := nil;
  end;
  Waiters.Free;
  Lock.Free;
  inherited Destroy;
end;

procedure TJSSharedBufferData.AddRef;
begin
  Lock.Enter;
  try
    Inc(FRefCount);
  finally
    Lock.Leave;
  end;
end;

procedure TJSSharedBufferData.Release;
var
  FreeIt: Boolean;
begin
  Lock.Enter;
  try
    Dec(FRefCount);
    FreeIt := FRefCount <= 0;
  finally
    Lock.Leave;
  end;
  if FreeIt then
    Free;
end;

// Вызывается под Lock. Первый wrapper данного heap-а получает запись с
// AccountedLength=0 (вызывающая сторона выставляет и списывает байты после
// успешного NoteMemory); повторные wrapper-ы только увеличивают счётчик.
// EN: Called under Lock. The first wrapper for a heap gets an entry with
// AccountedLength=0 (caller charges and sets bytes after NoteMemory succeeds);
// additional wrappers only increment the count.
function TJSSharedBufferData.AcquireHeapAccount(AHeap: TJSHeap;
  out AIsNew: Boolean): TJSSharedHeapAccount;
begin
  Result := Accounts.Find(AHeap);
  if Result <> nil then
  begin
    AIsNew := False;
    Inc(Result.WrapperCount);
  end
  else
  begin
    AIsNew := True;
    Result := TJSSharedHeapAccount.Create;
    Result.Heap := AHeap;
    Result.AccountedLength := 0;
    Result.WrapperCount := 1;
    Accounts.AddAccount(Result);
  end;
end;

// Вызывается под Lock. При уходе последнего wrapper-а heap-а снимает ровно
// учтённую сумму; при ошибке первичного NoteMemory AccountedLength=0, поэтому
// списание безопасно и ничего не уводит MemoryUsed в минус.
// EN: Called under Lock. When the heap's last wrapper leaves, subtracts the
// exact accounted amount; if the initial NoteMemory failed AccountedLength=0,
// so the subtraction is safe and never underflows MemoryUsed.
procedure TJSSharedBufferData.ReleaseHeapAccount(
  AAccount: TJSSharedHeapAccount);
begin
  Dec(AAccount.WrapperCount);
  if AAccount.WrapperCount > 0 then
    Exit;
  if AAccount.AccountedLength <> 0 then
    AAccount.Heap.NoteMemory(-AAccount.AccountedLength);
  Accounts.RemoveAccount(AAccount);
  AAccount.Free;
end;

function TJSSharedBufferData.AddWaiter(AWithEvent: Boolean): TJSAtomicsWaiter;
begin
  Result := TJSAtomicsWaiter.Create(AWithEvent);
  Lock.Enter;
  try
    Waiters.AddWaiter(Result);
  finally
    Lock.Leave;
  end;
end;

procedure TJSSharedBufferData.RemoveWaiter(AWaiter: TJSAtomicsWaiter);
begin
  Lock.Enter;
  try
    Waiters.RemoveWaiter(AWaiter);
  finally
    Lock.Leave;
  end;
end;

function TJSSharedBufferData.NotifyWaiters(ACount: Integer): Integer;
var
  W: TJSAtomicsWaiter;
begin
  Result := 0;
  Lock.Enter;
  try
    while (Result < ACount) and (Waiters.Count > 0) do
    begin
      W := Waiters.WaiterAt(0);
      Waiters.Delete(0);
      W.Notified := True;
      if W.Event <> nil then
        W.Event.SetEvent;
      Inc(Result);
    end;
  finally
    Lock.Leave;
  end;
end;

function TJSArrayBuffer.GetIsShared: Boolean;
begin
  Result := FShared <> nil;
end;

// Raw pointer читается без удержания lock; для shared-буфера вызывающая
// сторона обязана держать LockShared на время работы с указателем.
// EN: The raw pointer is returned without keeping the lock; for a shared
// buffer the caller must hold LockShared while using the pointer.
function TJSArrayBuffer.GetBytes: PByte;
begin
  if FShared <> nil then
    Result := FShared.Bytes
  else
    Result := FBytes;
end;

function TJSArrayBuffer.GetByteLengthUnlocked: Int64;
begin
  if FShared <> nil then
    Result := FShared.ByteLength
  else
    Result := FByteLength;
end;

function TJSArrayBuffer.GetByteLength: Int64;
begin
  if FShared <> nil then
  begin
    FShared.Lock.Enter;
    try
      Result := FShared.ByteLength;
    finally
      FShared.Lock.Leave;
    end;
  end
  else
    Result := FByteLength;
end;

function TJSArrayBuffer.GetMaxByteLength: Int64;
begin
  if FShared <> nil then
  begin
    FShared.Lock.Enter;
    try
      Result := FShared.MaxByteLength;
    finally
      FShared.Lock.Leave;
    end;
  end
  else
    Result := FMaxByteLength;
end;

function TJSArrayBuffer.GetGrowable: Boolean;
begin
  if FShared <> nil then
    Result := FShared.Growable
  else
    Result := FCreatedResizable;
end;

// Сериализует доступ к байтам shared backing store с его grow/realloc.
// Критическая секция рекурсивна, поэтому вложенные вызовы допустимы.
// EN: Serializes access to shared backing-store bytes with grow/realloc.
// The critical section is recursive, so nested calls are safe.
procedure TJSArrayBuffer.LockShared;
begin
  if FShared <> nil then
    FShared.Lock.Enter;
end;

procedure TJSArrayBuffer.UnlockShared;
begin
  if FShared <> nil then
    FShared.Lock.Leave;
end;

// Рост shared-буфера учитывается в MemoryLimit того heap-а, который его
// инициировал: списывается только фактическая дельта store (ANewLength -
// текущая ByteLength), а не разница со снимком wrapper-а; лимит проверяется
// до ReallocMem, при ошибке рост откатывается без изменения store и учёта.
// Per-heap account один на store, поэтому несколько wrapper-ов в одном heap-е
// не дают двойного счёта; AccountedLength растёт на фактическую дельту.
// EN: Shared growth is charged to the initiating heap: only the actual store
// delta (ANewLength - current ByteLength) is charged, not the wrapper snapshot;
// the limit is checked before ReallocMem and a failed grow rolls back without
// changing the store or accounting. The per-heap account is shared by all
// wrappers in one heap, preventing double counting; AccountedLength grows by
// the actual delta.
procedure TJSArrayBuffer.GrowShared(ANewLength: Int64);
var
  Delta: Int64;
begin
  if FShared = nil then
    raise EJSThrow.Create('TypeError: not a SharedArrayBuffer', nil, 0, 0);
  if not FShared.Growable then
    raise EJSThrow.Create('TypeError: SharedArrayBuffer is not growable',
      nil, 0, 0);
  FShared.Lock.Enter;
  try
    if ANewLength < FShared.ByteLength then
      raise EJSThrow.Create('RangeError: SharedArrayBuffer cannot shrink',
        nil, 0, 0);
    if ANewLength > FShared.MaxByteLength then
      raise EJSThrow.Create('RangeError: SharedArrayBuffer is too large',
        nil, 0, 0);
    if ANewLength = FShared.ByteLength then
      Exit;
    Delta := ANewLength - FShared.ByteLength;
    if FSharedAccount = nil then
      raise EJSThrow.Create('TypeError: not a SharedArrayBuffer', nil, 0, 0);
    if Delta > 0 then
      Heap.NoteMemory(Delta);
    try
      FShared.Grow(ANewLength);
    except
      if Delta > 0 then
        Heap.NoteMemory(-Delta);
      raise;
    end;
    if Delta > 0 then
      Inc(FSharedAccount.AccountedLength, Delta);
    FByteLength := FShared.ByteLength;
  finally
    FShared.Lock.Leave;
  end;
end;

constructor TJSArrayBuffer.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AByteLength: Int64; AMaxByteLength: Int64; AResizable: Boolean);
begin
  inherited Create(AHeap, APrototype, 'ArrayBuffer');
  FShared := nil;
  FSharedAccount := nil;
  FResizable := AResizable;
  FCreatedResizable := AResizable;
  FDetached := False;
  if AMaxByteLength < AByteLength then
    AMaxByteLength := AByteLength;
  if not AResizable then
    AMaxByteLength := AByteLength;
  FMaxByteLength := AMaxByteLength;
  FByteLength := AByteLength;
  if AByteLength > 0 then
  begin
    try
      GetMem(FBytes, AByteLength);
    except
      on EOutOfMemory do
        raise EJSThrow.Create('RangeError: ArrayBuffer is too large', nil, 0, 0);
    end;
    FillChar(FBytes^, AByteLength, 0);
    try
      AHeap.NoteMemory(AByteLength);
    except
      FreeMem(FBytes);
      FBytes := nil;
      raise;
    end;
  end;
end;

constructor TJSArrayBuffer.CreateShared(AHeap: TJSHeap; APrototype: TJSObject;
  AData: TJSSharedBufferData);
var
  IsNewAccount: Boolean;
  Account: TJSSharedHeapAccount;
  SnapshotLength: Int64;
begin
  inherited Create(AHeap, APrototype, 'ArrayBuffer');
  FShared := AData;
  FShared.AddRef;
  FSharedAccount := nil;
  try
    // Снимок состояния store и per-heap учёт под одним lock: другой worker
    // мог одновременно растить store, а NoteMemory может бросить лимит.
    // EN: Snapshot store state and per-heap accounting under one lock: another
    // worker may grow the store concurrently and NoteMemory may raise a limit.
    FShared.Lock.Enter;
    try
      Account := FShared.AcquireHeapAccount(AHeap, IsNewAccount);
      FSharedAccount := Account;
      if IsNewAccount then
      begin
        SnapshotLength := FShared.ByteLength;
        try
          AHeap.NoteMemory(SnapshotLength);
        except
          // AccountedLength=0: снятие не спишет незаряженные байты.
          // EN: AccountedLength=0, so release subtracts nothing uncharged.
          FShared.ReleaseHeapAccount(Account);
          FSharedAccount := nil;
          raise;
        end;
        Account.AccountedLength := SnapshotLength;
      end;
      FBytes := AData.Bytes;
      FByteLength := AData.ByteLength;
      FMaxByteLength := AData.MaxByteLength;
      FResizable := AData.Growable;
      FCreatedResizable := AData.Growable;
    finally
      FShared.Lock.Leave;
    end;
  except
    FShared.Release;
    FShared := nil;
    FSharedAccount := nil;
    FBytes := nil;
    FByteLength := 0;
    raise;
  end;
  FDetached := False;
end;

destructor TJSArrayBuffer.Destroy;
begin
  if FShared <> nil then
  begin
    FShared.Lock.Enter;
    try
      if FSharedAccount <> nil then
      begin
        FShared.ReleaseHeapAccount(FSharedAccount);
        FSharedAccount := nil;
      end;
    finally
      FShared.Lock.Leave;
    end;
    FShared.Release;
    FShared := nil;
  end
  else if FBytes <> nil then
  begin
    Heap.NoteMemory(-FByteLength);
    FreeMem(FBytes);
  end;
  inherited Destroy;
end;

procedure TJSArrayBuffer.ResizeBuffer(ANewLength: Int64);
var
  OldLength: Int64;
begin
  if FShared <> nil then
    raise EJSThrow.Create('TypeError: SharedArrayBuffer cannot be resized',
      nil, 0, 0);
  if FDetached then
    raise EJSThrow.Create('TypeError: ArrayBuffer is detached', nil, 0, 0);
  if (not FResizable) or (ANewLength > FMaxByteLength) then
    raise EJSThrow.Create('RangeError: invalid ArrayBuffer length', nil, 0, 0);
  if ANewLength < 0 then
    raise EJSThrow.Create('RangeError: invalid ArrayBuffer length', nil, 0, 0);
  OldLength := FByteLength;
  if ANewLength > OldLength then
  begin
    try
      ReallocMem(FBytes, ANewLength);
    except
      on EOutOfMemory do
        raise EJSThrow.Create('RangeError: ArrayBuffer is too large', nil, 0, 0);
    end;
    FillChar(FBytes[OldLength], ANewLength - OldLength, 0);
    Heap.NoteMemory(ANewLength - OldLength);
  end
  else if ANewLength < OldLength then
  begin
    ReallocMem(FBytes, ANewLength);
    Heap.NoteMemory(ANewLength - OldLength);
  end;
  FByteLength := ANewLength;
end;

procedure TJSArrayBuffer.DetachBuffer;
begin
  if FShared <> nil then
    raise EJSThrow.Create('TypeError: SharedArrayBuffer cannot be detached',
      nil, 0, 0);
  if FDetached then
    Exit;
  if FBytes <> nil then
  begin
    Heap.NoteMemory(-FByteLength);
    FreeMem(FBytes);
    FBytes := nil;
  end;
  FByteLength := 0;
  FMaxByteLength := 0;
  FResizable := False;
  FDetached := True;
end;

constructor TJSDataView.Create(AHeap: TJSHeap; APrototype: TJSObject;
  ABuffer: TJSArrayBuffer; AByteOffset, AByteLength: Int64;
  AAutoLength: Boolean);
begin
  inherited Create(AHeap, APrototype, 'DataView');
  FBuffer := ABuffer;
  FByteOffset := AByteOffset;
  FByteLength := AByteLength;
  FAutoLength := AAutoLength;
end;

function TJSDataView.GetByteLengthUnlocked: Int64;
var
  BufLen: Int64;
begin
  if FBuffer = nil then
    Exit(0);
  if FBuffer.Detached then
    Exit(0);
  BufLen := FBuffer.GetByteLengthUnlocked;
  if FAutoLength then
  begin
    if BufLen <= FByteOffset then
      Exit(0);
    Exit(BufLen - FByteOffset);
  end;
  if FByteOffset + FByteLength > BufLen then
    Exit(0);
  Result := FByteLength;
end;

function TJSDataView.GetByteLength: Int64;
begin
  if FBuffer = nil then
    Exit(0);
  FBuffer.LockShared;
  try
    Result := GetByteLengthUnlocked;
  finally
    FBuffer.UnlockShared;
  end;
end;

// IsViewOutOfBounds: detached buffer или view за пределами текущего
// byteLength (resizable shrink). Auto-length view с offset == byteLength
// остаётся in-bounds (длина 0).
// EN: IsViewOutOfBounds: detached buffer or view beyond the current
// EN: byteLength (resizable shrink). An auto-length view with offset ==
// EN: byteLength stays in-bounds (length 0).
function TJSDataView.IsOutOfBoundsUnlocked: Boolean;
var
  BufLen: Int64;
begin
  if FBuffer = nil then
    Exit(True);
  if FBuffer.Detached then
    Exit(True);
  BufLen := FBuffer.GetByteLengthUnlocked;
  if FAutoLength then
    Exit(FByteOffset > BufLen);
  Result := FByteOffset + FByteLength > BufLen;
end;

function TJSDataView.IsOutOfBounds: Boolean;
begin
  if FBuffer = nil then
    Exit(True);
  FBuffer.LockShared;
  try
    Result := IsOutOfBoundsUnlocked;
  finally
    FBuffer.UnlockShared;
  end;
end;

procedure TJSDataView.TraceChildren(AHeap: TJSHeap);
begin
  AHeap.MarkValue(FBuffer);
  inherited TraceChildren(AHeap);
end;

constructor TJSTypedArray.Create(AHeap: TJSHeap; APrototype: TJSObject;
  ABuffer: TJSArrayBuffer; AKind: TJSTypedArrayKind;
  AByteOffset, ALength: Int64; AAutoLength: Boolean);
begin
  inherited Create(AHeap, APrototype, TypedArrayKindName(AKind));
  FObjFlags := FObjFlags or jofIsIntegerIndexed;
  FBuffer := ABuffer;
  FKind := AKind;
  FByteOffset := AByteOffset;
  FLength := ALength;
  FAutoLength := AAutoLength;
end;

// IsIntegerIndexedOutOfBounds: detached buffer, fixed view за пределами
// текущего buffer.byteLength или auto-length view с offset > byteLength.
// EN: IsIntegerIndexedOutOfBounds: detached buffer, a fixed view beyond the
// EN: current buffer.byteLength, or an auto-length view with offset > byteLength.
function TJSTypedArray.IsOutOfBounds: Boolean;
var
  BufLen: Int64;
begin
  if FBuffer = nil then
    Exit(True);
  FBuffer.LockShared;
  try
    if FBuffer.Detached then
      Exit(True);
    BufLen := FBuffer.ByteLength;
    if FAutoLength then
      Exit(FByteOffset > BufLen);
    Result := FByteOffset + FLength * TypedArrayKindBytes(FKind) > BufLen;
  finally
    FBuffer.UnlockShared;
  end;
end;

// ValidateTypedArray/out-of-bounds gate: TypeError до чтения аргументов.
// EN: ValidateTypedArray/out-of-bounds gate: TypeError before reading arguments.
function TJSTypedArray.RequireValidLength: Int64;
begin
  if IsOutOfBounds then
    raise EJSThrow.Create('TypeError: typed array is out of bounds', nil, 0, 0);
  Result := LengthValue;
end;

function TJSTypedArray.GetElement(AIndex: Int64): TJSValue;
var
  P: PByte;
  Q: QWord;
begin
  if (FBuffer = nil) or (AIndex < 0) then
    Exit(Heap.Undefined);
  // Lock на время чтения длины, указателя и самих байтов: конкурентный
  // SharedArrayBuffer.grow может перенести backing store через ReallocMem.
  // EN: Hold the lock while reading length, pointer, and bytes: a concurrent
  // SharedArrayBuffer.grow may move the backing store via ReallocMem.
  FBuffer.LockShared;
  try
    if FBuffer.Detached or (AIndex >= LengthValue) or
      (FBuffer.Bytes = nil) then
      Exit(Heap.Undefined);
    P := FBuffer.Bytes;
    case FKind of
      takInt8:
        Result := Heap.NewNumber(ShortInt(ReadUIntAt(P, FByteOffset + AIndex, 1, True)));
      takUint8, takUint8Clamped:
        Result := Heap.NewNumber(ReadUIntAt(P, FByteOffset + AIndex, 1, True));
      takInt16:
        Result := Heap.NewNumber(SmallInt(ReadUIntAt(P, FByteOffset + AIndex * 2, 2, True)));
      takUint16:
        Result := Heap.NewNumber(ReadUIntAt(P, FByteOffset + AIndex * 2, 2, True));
      takInt32:
        Result := Heap.NewNumber(LongInt(ReadUIntAt(P, FByteOffset + AIndex * 4, 4, True)));
      takUint32:
        Result := Heap.NewNumber(ReadUIntAt(P, FByteOffset + AIndex * 4, 4, True));
      takFloat16:
        Result := Heap.NewNumber(HalfToDouble(ReadUIntAt(P, FByteOffset + AIndex * 2, 2, True)));
      takFloat32:
        Result := Heap.NewNumber(ReadFloatAt(P, FByteOffset + AIndex * 4, 4, True));
      takFloat64:
        Result := Heap.NewNumber(ReadFloatAt(P, FByteOffset + AIndex * 8, 8, True));
      takBigInt64:
        begin
          Q := ReadUIntAt(P, FByteOffset + AIndex * 8, 8, True);
          Result := Heap.NewBigInt(UnicodeString(IntToStr(Int64(Q))));
        end;
      takBigUint64:
        begin
          Q := ReadUIntAt(P, FByteOffset + AIndex * 8, 8, True);
          Result := Heap.NewBigInt(UnicodeString(UIntToStr(Q)));
        end;
    else
      Result := Heap.Undefined;
    end;
  finally
    FBuffer.UnlockShared;
  end;
end;

function ToUint8ClampValue(N: Double): Byte;
var
  F: Int64;
begin
  if IsNaN(N) or (N <= 0) then
    Exit(0);
  if N >= 255 then
    Exit(255);
  F := Floor(N);
  if N > F + 0.5 then
    Exit(Byte(F + 1));
  if N < F + 0.5 then
    Exit(Byte(F));
  if Odd(F) then
    Result := Byte(F + 1)
  else
    Result := Byte(F);
end;

function ToIntegerModulo(N: Double; ABits: Integer): QWord;
var
  D, M: Double;
  Mask: QWord;
begin
  if IsNaN(N) or IsInfinite(N) then
    Exit(0);
  D := Int(N);
  // For the normal 32/64-bit range use exact integer masking; float modulo
  // loses low bits near 2^53.
  // EN: For the normal 32/64-bit range use exact integer masking; float
  // EN: modulo loses low bits near 2^53.
  if Abs(D) < 9.0e18 then
  begin
    if ABits >= 64 then
      Exit(QWord(Int64(Trunc(D))));
    Mask := (QWord(1) shl ABits) - 1;
    Exit(QWord(Int64(Trunc(D))) and Mask);
  end;
  M := Power(2, ABits);
  D := D - Floor(D / M) * M;
  Result := QWord(Trunc(D));
end;

procedure TJSTypedArray.SetElement(AIndex: Int64; const AValue: TJSValue);
var
  P: PByte;
  N: Double;
  Q: QWord;
  S: UnicodeString;
  I: Integer;
begin
  // IntegerIndexedElementSet: сначала ToNumber/ToBigInt (его side effects и
  // исключения видны даже для detached/out-of-bounds), затем проверка индекса.
  // EN: IntegerIndexedElementSet: ToNumber/ToBigInt first (its side effects and
  // EN: exceptions are observable even when detached/out-of-bounds), then the
  // EN: index check.
  if TypedArrayKindIsBigInt(FKind) then
  begin
    S := AValue.ToBigIntString;
    S := JSBigIntAsUintN(64, S);
    Q := 0;
    for I := 1 to Length(S) do
      Q := Q * 10 + QWord(Ord(S[I]) - Ord('0'));
  end
  else
  begin
    N := AValue.ToNumber;
    if FKind = takUint8Clamped then
      Q := ToUint8ClampValue(N)
    else
      Q := ToIntegerModulo(N, TypedArrayKindBytes(FKind) * 8);
  end;
  // ToNumber/ToBigInt могли отсоединить buffer: перечитываем состояние после
  // конверсии и не трогаем освобождённый указатель.
  // EN: ToNumber/ToBigInt may detach the buffer: re-read state after coercion
  // EN: and never touch the freed pointer.
  if FBuffer = nil then
    Exit;
  FBuffer.LockShared;
  try
    if FBuffer.Detached or (AIndex < 0) or (AIndex >= LengthValue) then
      Exit;
    P := FBuffer.Bytes;
    if P = nil then
      Exit;
    case FKind of
      takInt8, takUint8, takUint8Clamped:
        WriteUIntAt(P, FByteOffset + AIndex, 1, Q, True);
      takInt16, takUint16:
        WriteUIntAt(P, FByteOffset + AIndex * 2, 2, Q, True);
      takInt32, takUint32:
        WriteUIntAt(P, FByteOffset + AIndex * 4, 4, Q, True);
      takFloat16:
        WriteUIntAt(P, FByteOffset + AIndex * 2, 2, DoubleToHalfBits(N), True);
      takFloat32:
        WriteFloatAt(P, FByteOffset + AIndex * 4, 4, N, True);
      takFloat64:
        WriteFloatAt(P, FByteOffset + AIndex * 8, 8, N, True);
      takBigInt64, takBigUint64:
        WriteUIntAt(P, FByteOffset + AIndex * 8, 8, Q, True);
    end;
  finally
    FBuffer.UnlockShared;
  end;
  // Materialized descriptor must not go stale after an indexed write.
  // EN: Materialized descriptor must not go stale after an indexed write.
  if inherited GetProperties.Has(UnicodeString(IntToStr(AIndex))) then
    inherited GetProperties.Find(UnicodeString(IntToStr(AIndex))).Value :=
      GetElement(AIndex);
end;

function TJSTypedArray.Get(const AName: UnicodeString): TJSValue;
var
  Index: Int64;
  K: Byte;
begin
  K := ParseTypedArrayIndex(AName, Index);
  if K <> 0 then
  begin
    if (K = 1) and (Index >= 0) and (Index < LengthValue) then
      Exit(GetElement(Index));
    Exit(Heap.Undefined);
  end;
  Result := inherited Get(AName);
end;

procedure TJSTypedArray.Put(const AName: UnicodeString; AValue: TJSValue;
  AThrow: Boolean);
var
  Index: Int64;
  K: Byte;
begin
  K := ParseTypedArrayIndex(AName, Index);
  if K <> 0 then
  begin
    // Для канонического индекса (включая невалидный) всегда выполняется
    // конверсия значения; запись — только для валидного in-bounds индекса.
    // EN: For a canonical index (including invalid) value coercion always
    // EN: happens; the write only for a valid in-bounds index.
    SetElement(Index, AValue);
    Exit;
  end;
  inherited Put(AName, AValue, AThrow);
end;

// IntegerIndexed [[Set]]: канонический индекс никогда не идёт в OrdinarySet
// и не вызывает prototype-setter; запись выполняется только при
// Receiver === O, но true возвращается в любом случае.
// EN: IntegerIndexed [[Set]]: a canonical index never goes through
// EN: OrdinarySet and never calls a prototype setter; the write happens only
// EN: when Receiver === O, but true is returned either way.
function TJSTypedArray.SetWithReceiver(const AName: UnicodeString;
  AValue: TJSValue; const AReceiver: TJSValue; AThrow: Boolean): Boolean;
var
  Index: Int64;
  K: Byte;
begin
  K := ParseTypedArrayIndex(AName, Index);
  if K <> 0 then
  begin
    if AReceiver = Self then
    begin
      SetElement(Index, AValue);
      Exit(True);
    end;
    // Receiver != O: для невалидного индекса — true без конверсии и без
    // создания свойства; для валидного — OrdinarySet с DefineOwnProperty на
    // receiver (значение не конвертируется в типизированный вид).
    // EN: Receiver != O: invalid index — true without coercion and without
    // EN: creating a property; valid index — OrdinarySet with
    // EN: DefineOwnProperty on the receiver (value is not coerced here).
    if (K <> 1) or (Index < 0) or (Index >= LengthValue) then
      Exit(True);
    Exit(inherited SetWithReceiver(AName, AValue, AReceiver, AThrow));
  end;
  Result := inherited SetWithReceiver(AName, AValue, AReceiver, AThrow);
end;

function TJSTypedArray.HasProperty(const AName: UnicodeString): Boolean;
var
  Index: Int64;
  K: Byte;
begin
  K := ParseTypedArrayIndex(AName, Index);
  if K <> 0 then
    Exit((K = 1) and (Index >= 0) and (Index < LengthValue));
  Result := inherited HasProperty(AName);
end;

function TJSTypedArray.DeleteProperty(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
var
  Index: Int64;
  K: Byte;
begin
  K := ParseTypedArrayIndex(AName, Index);
  if K <> 0 then
  begin
    // Валидный индекс non-deletable через exotic [[Delete]] (несмотря на
    // configurable:true в дескрипторе); strict delete даёт TypeError.
    // EN: A valid index is non-deletable via exotic [[Delete]] (despite the
    // EN: configurable:true descriptor); strict delete throws TypeError.
    if (K <> 1) or (Index < 0) or (Index >= LengthValue) then
      Exit(True);
    if AThrow then
      raise EJSThrow.Create('TypeError: cannot delete typed array element', nil, 0, 0);
    Exit(False);
  end;
  Result := inherited DeleteProperty(AName, AThrow);
end;

procedure TJSTypedArray.MaterializeIndex(AIndex: Int64);
var
  Name: UnicodeString;
  P: TJSProperty;
  PM: TJSPropertyMap;
begin
  if (AIndex < 0) or (AIndex >= LengthValue) then
    Exit;
  Name := UnicodeString(IntToStr(AIndex));
  PM := inherited GetProperties;
  P := PM.Find(Name);
  if P = nil then
    inherited DefineDataPropertyDirect(Name, GetElement(AIndex), True, True, True)
  else
    P.Value := GetElement(AIndex);
end;

procedure TJSTypedArray.MaterializeIndices;
var
  I: Int64;
begin
  for I := 0 to LengthValue - 1 do
    MaterializeIndex(I);
end;

function TJSTypedArray.GetOwnProperty(const AName: UnicodeString): TJSProperty;
var
  Index: Int64;
  K: Byte;
begin
  K := ParseTypedArrayIndex(AName, Index);
  if K <> 0 then
  begin
    if (K <> 1) or (Index < 0) or (Index >= LengthValue) then
      Exit(nil);
    MaterializeIndex(Index);
  end;
  Result := inherited GetOwnProperty(AName);
end;

function TJSTypedArray.GetProperties: TJSPropertyMap;
begin
  MaterializeIndices;
  Result := inherited GetProperties;
end;

procedure TJSTypedArray.CollectOwnKeys(AList: TJSStringList);
var
  I: Integer;
  P: TJSProperty;
  Idx: Int64;
begin
  // Индексы 0..length-1 идут первыми; detached-buffer длины 0.
  if (FBuffer <> nil) and (not FBuffer.Detached) then
    for Idx := 0 to LengthValue - 1 do
      AList.AddName(UnicodeString(IntToStr(Idx)));
  // Materialized index-записи пропускаются, чтобы не дублировать ключи.
  // EN: Materialized index entries are skipped to avoid duplicate keys.
  for I := 0 to inherited GetProperties.Count - 1 do
  begin
    P := inherited GetProperties.PropAt(I);
    if (ParseTypedArrayIndex(P.Name, Idx) = 0) and
      (not JSIsSymbolKey(P.Name)) then
      AList.AddName(P.Name);
  end;
  for I := 0 to inherited GetProperties.Count - 1 do
  begin
    P := inherited GetProperties.PropAt(I);
    if JSIsSymbolKey(P.Name) then
      AList.AddName(P.Name);
  end;
end;

function TJSTypedArray.UsesExoticDefineOwnProperty: Boolean;
begin
  Result := True;
end;

function TJSTypedArray.IsIntegerIndexedObject: Boolean;
begin
  Result := True;
end;

// ES2024 Integer-Indexed Exotic [[PreventExtensions]]: view на resizable
// ArrayBuffer нельзя сделать нерасширяемым; у growable SharedArrayBuffer
// запрещён только length-tracking view.
// EN: ES2024 Integer-Indexed Exotic [[PreventExtensions]]: a view over a
// resizable ArrayBuffer cannot become non-extensible; on a growable
// SharedArrayBuffer only a length-tracking view is rejected.
function TJSTypedArray.PreventExtensions: Boolean;
begin
  if FBuffer <> nil then
  begin
    if FBuffer.SharedData = nil then
    begin
      // Resizable ArrayBuffer: preventExtensions запрещён для всех view.
      if FBuffer.CreatedResizable then
        Exit(False);
    end
    else
    begin
      // Growable SharedArrayBuffer: только length-tracking view запрещён.
      if FBuffer.Growable and FAutoLength then
        Exit(False);
    end;
  end;
  Result := inherited PreventExtensions;
end;

function TJSTypedArray.IteratorLength: Int64;
begin
  Result := LengthValue;
end;

function TJSTypedArray.IteratorOutOfBounds: Boolean;
begin
  Result := IsOutOfBounds;
end;

function TJSTypedArray.DefineDataProperty(const AName: UnicodeString;
  AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
begin
  Result := DefineDataPropertyEx(AName, AValue, True, AWritable, True,
    AEnumerable, True, AConfigurable, True);
end;

function TJSTypedArray.DefineDataPropertyEx(const AName: UnicodeString;
  AValue: TJSValue; AHasValue, AWritable, AHasWritable, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  Index: Int64;
  K: Byte;
begin
  K := ParseTypedArrayIndex(AName, Index);
  if K <> 0 then
  begin
    // IsValidIntegerIndex: canonical, integer, not -0, in [0, length).
    if (K <> 1) or (Index < 0) or (Index >= LengthValue) then
      Exit(False);
    // Exotic [[DefineOwnProperty]]: индексы принимают только writable/
    // enumerable/configurable === true; configurable false запрещён, поэтому
    // Object.getOwnPropertyDescriptor показывает configurable: true.
    // EN: Exotic [[DefineOwnProperty]]: indices accept only writable/
    // EN: enumerable/configurable === true; configurable false is rejected, so
    // EN: Object.getOwnPropertyDescriptor reports configurable: true.
    if AHasConfigurable and (not AConfigurable) then
      Exit(False);
    if AHasEnumerable and (not AEnumerable) then
      Exit(False);
    if AHasWritable and (not AWritable) then
      Exit(False);
    if AHasValue then
      SetElement(Index, AValue);
    Exit(True);
  end;
  Result := inherited DefineDataPropertyEx(AName, AValue, AHasValue, AWritable,
    AHasWritable, AEnumerable, AHasEnumerable, AConfigurable, AHasConfigurable);
end;

function TJSTypedArray.DefineAccessorProperty(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
begin
  Result := DefineAccessorPropertyEx(AName, AGetter, ASetter, True, True,
    AEnumerable, True, AConfigurable, True);
end;

function TJSTypedArray.DefineAccessorPropertyEx(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  Index: Int64;
begin
  if ParseTypedArrayIndex(AName, Index) <> 0 then
    Exit(False);
  Result := inherited DefineAccessorPropertyEx(AName, AGetter, ASetter,
    AHasGetter, AHasSetter, AEnumerable, AHasEnumerable, AConfigurable,
    AHasConfigurable);
end;


function TJSTypedArray.GetLengthValue: Int64;
var
  Bytes, BufLen: Int64;
begin
  if FBuffer = nil then
    Exit(0);
  FBuffer.LockShared;
  try
    if FBuffer.Detached then
      Exit(0);
    BufLen := FBuffer.ByteLength;
    if FAutoLength then
    begin
      if BufLen <= FByteOffset then
        Exit(0);
      Exit((BufLen - FByteOffset) div TypedArrayKindBytes(FKind));
    end;
    Bytes := FLength * TypedArrayKindBytes(FKind);
    if FByteOffset + Bytes > BufLen then
      Exit(0);
    Result := FLength;
  finally
    FBuffer.UnlockShared;
  end;
end;

function TJSTypedArray.GetByteLengthValue: Int64;
begin
  Result := LengthValue * TypedArrayKindBytes(FKind);
end;

procedure TJSTypedArray.TraceChildren(AHeap: TJSHeap);
begin
  AHeap.MarkValue(FBuffer);
  inherited TraceChildren(AHeap);
end;

procedure TJSTypedArray.PropertyDefined(const AName: UnicodeString;
  const AValue: TJSValue; AIsAccessor: Boolean);
var
  Index: Int64;
begin
  if (not AIsAccessor) and JSArrayIndex(AName, Index) then
    SetElement(Index, AValue);
  inherited PropertyDefined(AName, AValue, AIsAccessor);
end;

constructor TJSTypedArrays.Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
  FVM := AVM;
end;

function TJSTypedArrays.KindName(AKind: TJSTypedArrayKind): UnicodeString;
begin
  Result := TypedArrayKindName(AKind);
end;

function TJSTypedArrays.KindBytes(AKind: TJSTypedArrayKind): Integer;
begin
  Result := TypedArrayKindBytes(AKind);
end;

function TJSTypedArrays.KindIsBigInt(AKind: TJSTypedArrayKind): Boolean;
begin
  Result := TypedArrayKindIsBigInt(AKind);
end;

function TJSTypedArrays.PrototypeForNewTarget(ADefault: TJSObject): TJSObject;
begin
  Result := ADefault;
  if FHeap.NativeNewTarget <> nil then
    Result := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget, ADefault);
end;

function TJSTypedArrays.NewArrayBuffer(AByteLength: Int64;
  AMaxByteLength: Int64; AResizable: Boolean): TJSArrayBuffer;
begin
  Result := TJSArrayBuffer.Create(FHeap, FArrayBufferPrototype, AByteLength,
    AMaxByteLength, AResizable);
  FHeap.Register(Result);
end;

function TJSTypedArrays.NewSharedArrayBuffer(AByteLength: Int64;
  AMaxByteLength: Int64; AGrowable: Boolean): TJSArrayBuffer;
var
  Data: TJSSharedBufferData;
begin
  Data := TJSSharedBufferData.Create(AByteLength, AMaxByteLength, AGrowable);
  try
    Result := TJSArrayBuffer.CreateShared(FHeap, FSharedArrayBufferPrototype,
      Data);
    FHeap.Register(Result);
  finally
    Data.Release;
  end;
end;

function TJSTypedArrays.NewTypedArray(APrototype: TJSObject;
  AKind: TJSTypedArrayKind; ABuffer: TJSArrayBuffer;
  AByteOffset, ALength: Int64; AAutoLength: Boolean): TJSTypedArray;
begin
  Result := TJSTypedArray.Create(FHeap, APrototype, ABuffer, AKind, AByteOffset,
    ALength, AAutoLength);
  FHeap.Register(Result);
end;

function TJSTypedArrays.NewTypedArrayByLength(APrototype: TJSObject;
  AKind: TJSTypedArrayKind; ALength: Int64): TJSTypedArray;
var
  Bytes: Int64;
  B: TJSArrayBuffer;
begin
  if ALength < 0 then
    raise EJSThrow.Create('RangeError: invalid typed array length', nil, 0, 0);
  Bytes := ALength * TypedArrayKindBytes(AKind);
  if (ALength > 0) and (Bytes div ALength <> TypedArrayKindBytes(AKind)) then
    raise EJSThrow.Create('RangeError: typed array is too large', nil, 0, 0);
  B := NewArrayBuffer(Bytes);
  Result := NewTypedArray(APrototype, AKind, B, 0, ALength);
end;

function TJSTypedArrays.ToIndexValue(const AValue: TJSValue): Int64;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if IsNaN(N) then
    Exit(0);
  N := Int(N);
  if (N < 0) or (N > 9007199254740991.0) then
    raise EJSThrow.Create('RangeError: invalid index', nil, 0, 0);
  Result := Trunc(N);
end;

function TJSTypedArrays.ToLengthValue(const AValue: TJSValue): Int64;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if IsNaN(N) or (N <= 0) then
    Exit(0);
  if N > 9007199254740991.0 then
    raise EJSThrow.Create('RangeError: invalid length', nil, 0, 0);
  Result := Trunc(N);
end;

function TJSTypedArrays.ToIntegerValue(const AValue: TJSValue): Int64;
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

function TJSTypedArrays.ArgAt(AArgs: TJSValueList; AIndex: Integer;
  const ADefault: TJSValue): TJSValue;
begin
  if (AArgs <> nil) and (AIndex < AArgs.Count) and
    (not AArgs.ValueAt(AIndex).IsUndefined) then
    Result := AArgs.ValueAt(AIndex)
  else
    Result := ADefault;
end;

function TJSTypedArrays.ToObjectValue(const AValue: TJSValue): TJSObject;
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

function TJSTypedArrays.CallbackFunction(const AValue: TJSValue): TJSFunction;
begin
  if not (AValue is TJSFunction) then
    raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  Result := TJSFunction(AValue);
end;

function TJSTypedArrays.ResolveSpecies(AThis: TJSTypedArray): TJSValue;
var
  C, S: TJSValue;
begin
  C := AThis.Get('constructor');
  if C.IsUndefined then
    Exit(FHeap.Undefined);
  if not C.IsObject then
    raise EJSThrow.Create('TypeError: typed array constructor is not an object',
      nil, 0, 0);
  S := TJSObject(C).Get(FHeap.SymbolSpecies.StringValue);
  if S.IsUndefined or S.IsNull then
    Exit(FHeap.Undefined);
  if (not (S is TJSFunction)) or (not TJSFunction(S).IsConstructor) then
    raise EJSThrow.Create('TypeError: typed array species is not a constructor',
      nil, 0, 0);
  Result := S;
end;

function TJSTypedArrays.SpeciesCreate(AThis: TJSTypedArray;
  ALength: Int64): TJSTypedArray;
var
  S, V: TJSValue;
  Args: TJSValueList;
begin
  S := ResolveSpecies(AThis);
  if S.IsUndefined then
    Exit(NewTypedArrayByLength(AThis.Prototype, AThis.Kind, ALength));
  Args := TJSValueList.Create;
  try
    Args.AddValue(FHeap.NewNumber(ALength));
    V := FVM.ConstructScriptFunction(TJSFunction(S), Args);
  finally
    Args.Free;
  end;
  if not (V is TJSTypedArray) then
    raise EJSThrow.Create('TypeError: typed array species returned invalid object',
      nil, 0, 0);
  Result := TJSTypedArray(V);
  if Result.LengthValue < ALength then
    raise EJSThrow.Create('TypeError: typed array species returned too short array',
      nil, 0, 0);
end;

function TJSTypedArrays.SpeciesCreateArgs(AThis: TJSTypedArray;
  ABuffer: TJSArrayBuffer; AOffset, ALength: Int64;
  AAuto: Boolean): TJSTypedArray;
var
  S, V: TJSValue;
  Args: TJSValueList;
  Bytes, MaxLen, Len: Int64;
begin
  S := ResolveSpecies(AThis);
  if S.IsUndefined then
  begin
    // Default TypedArray constructor validation.
    if (ABuffer = nil) or ABuffer.Detached then
      raise EJSThrow.Create('TypeError: typed array buffer is detached', nil, 0, 0);
    Bytes := KindBytes(AThis.Kind);
    if (AOffset mod Bytes) <> 0 then
      raise EJSThrow.Create('RangeError: typed array byteOffset is not aligned',
        nil, 0, 0);
    if AOffset > ABuffer.ByteLength then
      raise EJSThrow.Create('RangeError: typed array byteOffset is out of bounds',
        nil, 0, 0);
    MaxLen := (ABuffer.ByteLength - AOffset) div Bytes;
    if AAuto then
      Len := MaxLen
    else
    begin
      Len := ALength;
      if Len > MaxLen then
        raise EJSThrow.Create('RangeError: typed array length is out of bounds',
          nil, 0, 0);
    end;
    Exit(NewTypedArray(AThis.Prototype, AThis.Kind, ABuffer, AOffset, Len,
      AAuto));
  end;
  Args := TJSValueList.Create;
  try
    Args.AddValue(ABuffer);
    Args.AddValue(FHeap.NewNumber(AOffset));
    if not AAuto then
      Args.AddValue(FHeap.NewNumber(ALength));
    V := FVM.ConstructScriptFunction(TJSFunction(S), Args);
  finally
    Args.Free;
  end;
  if not (V is TJSTypedArray) then
    raise EJSThrow.Create('TypeError: typed array species returned invalid object',
      nil, 0, 0);
  Result := TJSTypedArray(V);
end;

function TJSTypedArrays.ConstructFromValues(APrototype: TJSObject;
  AKind: TJSTypedArrayKind; AValues: TJSValueList): TJSTypedArray;
var
  I: Integer;
begin
  Result := NewTypedArrayByLength(APrototype, AKind, AValues.Count);
  for I := 0 to AValues.Count - 1 do
    Result.SetElement(I, AValues.ValueAt(I));
end;

function TJSTypedArrays.ConstructFromIterable(APrototype: TJSObject;
  AKind: TJSTypedArrayKind; const AValue: TJSValue): TJSTypedArray;
var
  Iter, V: TJSValue;
  Done: Boolean;
  Values: TJSValueList;
begin
  Values := TJSValueList.Create;
  try
    Iter := FVM.GetIteratorValue(AValue);
    repeat
      V := FVM.IteratorStepValue(Iter, Done);
      if not Done then
        Values.AddValue(V);
    until Done;
    Result := ConstructFromValues(APrototype, AKind, Values);
  finally
    Values.Free;
  end;
end;

function TJSTypedArrays.ConstructFromArrayLike(APrototype: TJSObject;
  AKind: TJSTypedArrayKind; const AValue: TJSValue): TJSTypedArray;
var
  Obj: TJSObject;
  Len, I: Int64;
  V: TJSValue;
begin
  if not AValue.IsObject then
    raise EJSThrow.Create('TypeError: invalid typed array source', nil, 0, 0);
  Obj := TJSObject(AValue);
  Len := ToLengthValue(Obj.Get('length'));
  Result := NewTypedArrayByLength(APrototype, AKind, Len);
  for I := 0 to Len - 1 do
  begin
    V := Obj.Get(UnicodeString(IntToStr(I)));
    Result.SetElement(I, V);
  end;
end;

function TJSTypedArrays.ArrayBufferConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Len, MaxLen: Int64;
  P: TJSObject;
  Opt, V: TJSValue;
  Resizable: Boolean;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: ArrayBuffer requires new', nil, 0, 0);
  if (AArgs = nil) or (AArgs.Count = 0) then
    Len := 0
  else
    Len := ToIndexValue(AArgs.ValueAt(0));
  MaxLen := Len;
  Resizable := False;
  if (AArgs <> nil) and (AArgs.Count > 1) and AArgs.ValueAt(1).IsObject then
  begin
    Opt := AArgs.ValueAt(1);
    V := TJSObject(Opt).Get('maxByteLength');
    if not V.IsUndefined then
    begin
      MaxLen := ToIndexValue(V);
      if MaxLen < Len then
        raise EJSThrow.Create('RangeError: maxByteLength is smaller than length',
          nil, 0, 0);
      // Реальный Data Block такого размера создать нельзя; ограничиваем
      // maxByteLength до практического лимита (7 PiB/2^53-1 → RangeError).
      // EN: A real Data Block of that size cannot be created; cap
      // EN: maxByteLength at a practical limit (7 PiB/2^53-1 → RangeError).
      if MaxLen > (Int64(1) shl 40) then
        raise EJSThrow.Create('RangeError: ArrayBuffer is too large', nil, 0, 0);
      Resizable := True;
    end;
  end;
  P := PrototypeForNewTarget(FArrayBufferPrototype);
  Result := NewArrayBuffer(Len, MaxLen, Resizable);
  TJSArrayBuffer(Result).Prototype := P;
end;

function TJSTypedArrays.ArrayBufferCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  B, N: TJSArrayBuffer;
  Len, StartPos, EndPos, I, NewLen, NewMax: Int64;
  Resizable: Boolean;
begin
  if not (AThis is TJSArrayBuffer) then
    raise EJSThrow.Create('TypeError: ArrayBuffer method on incompatible receiver',
      nil, 0, 0);
  B := TJSArrayBuffer(AThis);
  if B.IsShared then
    raise EJSThrow.Create('TypeError: ArrayBuffer method called on SharedArrayBuffer',
      nil, 0, 0);
  case TArrayBufferOp(PtrInt(AUserData)) of
    aboResize:
      begin
        if not B.CreatedResizable then
          raise EJSThrow.Create('TypeError: ArrayBuffer is not resizable', nil, 0,
            0);
        // Аргумент коэрцится до проверки detached: valueOf может отсоединить
        // buffer, и только после него выбрасывается TypeError.
        // EN: The argument is coerced before the detached check: valueOf may
        // EN: detach the buffer, and TypeError is thrown only afterwards.
        NewLen := ToIndexValue(ArgAt(AArgs, 0, FHeap.Undefined));
        if B.Detached then
          raise EJSThrow.Create('TypeError: ArrayBuffer is detached', nil, 0, 0);
        B.ResizeBuffer(NewLen);
        Result := FHeap.Undefined;
      end;
    aboTransfer, aboTransferToFixed:
      begin
        if B.Detached then
          raise EJSThrow.Create('TypeError: ArrayBuffer is detached', nil, 0, 0);
        NewLen := B.ByteLength;
        if (AArgs <> nil) and (AArgs.Count > 0) and
          (not AArgs.ValueAt(0).IsUndefined) then
          NewLen := ToIndexValue(AArgs.ValueAt(0));
        // transfer сохраняет resizable-статус и maxByteLength; transferToFixed
        // всегда создаёт fixed-length и допускает длину больше исходной.
        // EN: transfer preserves resizable status and maxByteLength;
        // EN: transferToFixed always creates a fixed-length buffer and allows
        // EN: a length larger than the source.
        Resizable := (TArrayBufferOp(PtrInt(AUserData)) = aboTransfer) and
          B.CreatedResizable;
        if Resizable then
        begin
          NewMax := B.MaxByteLength;
          if NewLen > NewMax then
            raise EJSThrow.Create('RangeError: invalid transfer length', nil, 0,
              0);
        end
        else
          NewMax := NewLen;
        N := NewArrayBuffer(NewLen, NewMax, Resizable);
        if (B.ByteLength > 0) and (NewLen > 0) then
        begin
          Len := B.ByteLength;
          if Len > NewLen then
            Len := NewLen;
          Move(B.Bytes[0], N.Bytes[0], Len);
        end;
        B.DetachBuffer;
        Result := N;
      end;
    aboSlice:
      begin
        if B.Detached then
          raise EJSThrow.Create('TypeError: ArrayBuffer is detached', nil, 0, 0);
        StartPos := 0;
        EndPos := B.ByteLength;
        if (AArgs <> nil) and (AArgs.Count > 0) and
          (not AArgs.ValueAt(0).IsUndefined) then
          StartPos := ToIntegerValue(AArgs.ValueAt(0));
        if (AArgs <> nil) and (AArgs.Count > 1) and
          (not AArgs.ValueAt(1).IsUndefined) then
          EndPos := ToIntegerValue(AArgs.ValueAt(1));
        // valueOf(start/end) может отсоединить buffer: после коэрции обязательна
        // повторная проверка (spec: IsDetachedBuffer после ToIntegerOrInfinity).
        // EN: valueOf(start/end) may detach the buffer: re-check after coercion
        // EN: (spec: IsDetachedBuffer after ToIntegerOrInfinity).
        if B.Detached then
          raise EJSThrow.Create('TypeError: ArrayBuffer is detached', nil, 0, 0);
        if StartPos < 0 then
          Inc(StartPos, B.ByteLength);
        if EndPos < 0 then
          Inc(EndPos, B.ByteLength);
        if StartPos < 0 then
          StartPos := 0;
        if EndPos < 0 then
          EndPos := 0;
        if StartPos > B.ByteLength then
          StartPos := B.ByteLength;
        if EndPos > B.ByteLength then
          EndPos := B.ByteLength;
        if EndPos < StartPos then
          EndPos := StartPos;
        N := ArrayBufferSpecies(B, EndPos - StartPos);
        // Species-конструктор также мог отсоединить/переместить исходник.
        // EN: The species constructor could also detach/resize the source.
        if B.Detached then
          raise EJSThrow.Create('TypeError: ArrayBuffer is detached', nil, 0, 0);
        if N.ByteLength > 0 then
          Move(B.Bytes[StartPos], N.Bytes[0], EndPos - StartPos);
        Result := N;
      end;
  end;
end;

function TJSTypedArrays.ArrayBufferIsView(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: TJSValue;
begin
  V := ArgAt(AArgs, 0, FHeap.Undefined);
  Result := FHeap.NewBoolean((V is TJSTypedArray) or (V is TJSDataView));
end;

function TJSTypedArrays.ArrayBufferGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSArrayBuffer) then
    raise EJSThrow.Create('TypeError: ArrayBuffer getter on incompatible receiver',
      nil, 0, 0);
  if TJSArrayBuffer(AThis).IsShared then
    raise EJSThrow.Create('TypeError: ArrayBuffer getter called on SharedArrayBuffer',
      nil, 0, 0);
  case PtrInt(AUserData) of
    1: Result := FHeap.NewNumber(TJSArrayBuffer(AThis).MaxByteLength);
    2: Result := FHeap.NewBoolean(TJSArrayBuffer(AThis).Resizable);
    3: Result := FHeap.NewBoolean(TJSArrayBuffer(AThis).Detached);
  else
    Result := FHeap.NewNumber(TJSArrayBuffer(AThis).ByteLength);
  end;
end;

function TJSTypedArrays.ArrayBufferSpeciesGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

function TJSTypedArrays.ArrayBufferSpecies(const AThis: TJSArrayBuffer;
  ALength: Int64): TJSArrayBuffer;
var
  C, S, V: TJSValue;
  Args: TJSValueList;
begin
  C := AThis.Get('constructor');
  if C.IsUndefined then
    Exit(NewArrayBuffer(ALength));
  if not C.IsObject then
    raise EJSThrow.Create('TypeError: ArrayBuffer species is not an object',
      nil, 0, 0);
  S := TJSObject(C).Get(FHeap.SymbolSpecies.StringValue);
  if S.IsUndefined or S.IsNull then
    Exit(NewArrayBuffer(ALength));
  if (not (S is TJSFunction)) or (not TJSFunction(S).IsConstructor) then
    raise EJSThrow.Create('TypeError: ArrayBuffer species is not a constructor',
      nil, 0, 0);
  Args := TJSValueList.Create;
  try
    Args.AddValue(FHeap.NewNumber(ALength));
    V := FVM.ConstructScriptFunction(TJSFunction(S), Args);
  finally
    Args.Free;
  end;
  if not (V is TJSArrayBuffer) then
    raise EJSThrow.Create('TypeError: ArrayBuffer species returned non-ArrayBuffer',
      nil, 0, 0);
  if TJSArrayBuffer(V) = AThis then
    raise EJSThrow.Create('TypeError: ArrayBuffer species returned the same buffer',
      nil, 0, 0);
  if TJSArrayBuffer(V).ByteLength < ALength then
    raise EJSThrow.Create('TypeError: ArrayBuffer species returned too small buffer',
      nil, 0, 0);
  Result := TJSArrayBuffer(V);
end;

function TJSTypedArrays.SharedArrayBufferSpecies(const AThis: TJSArrayBuffer;
  ALength: Int64): TJSArrayBuffer;
var
  C, S, V: TJSValue;
  Args: TJSValueList;
begin
  C := AThis.Get('constructor');
  if C.IsUndefined then
    Exit(NewSharedArrayBuffer(ALength));
  if not C.IsObject then
    raise EJSThrow.Create('TypeError: SharedArrayBuffer species is not an object',
      nil, 0, 0);
  S := TJSObject(C).Get(FHeap.SymbolSpecies.StringValue);
  if S.IsUndefined or S.IsNull then
    Exit(NewSharedArrayBuffer(ALength));
  if (not (S is TJSFunction)) or (not TJSFunction(S).IsConstructor) then
    raise EJSThrow.Create(
      'TypeError: SharedArrayBuffer species is not a constructor', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    Args.AddValue(FHeap.NewNumber(ALength));
    V := FVM.ConstructScriptFunction(TJSFunction(S), Args);
  finally
    Args.Free;
  end;
  if not (V is TJSArrayBuffer) or (not TJSArrayBuffer(V).IsShared) then
    raise EJSThrow.Create(
      'TypeError: SharedArrayBuffer species returned non-SharedArrayBuffer',
      nil, 0, 0);
  if TJSArrayBuffer(V) = AThis then
    raise EJSThrow.Create(
      'TypeError: SharedArrayBuffer species returned the same buffer', nil, 0, 0);
  if TJSArrayBuffer(V).ByteLength < ALength then
    raise EJSThrow.Create(
      'TypeError: SharedArrayBuffer species returned too small buffer', nil, 0, 0);
  Result := TJSArrayBuffer(V);
end;

function TJSTypedArrays.DataViewConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  B: TJSArrayBuffer;
  Offset, Len, BufLen: Int64;
  P: TJSObject;
  Auto: Boolean;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: DataView requires new', nil, 0, 0);
  if (AArgs = nil) or (AArgs.Count = 0) or
    (not (AArgs.ValueAt(0) is TJSArrayBuffer)) then
    raise EJSThrow.Create('TypeError: DataView requires an ArrayBuffer', nil, 0, 0);
  B := TJSArrayBuffer(AArgs.ValueAt(0));
  Offset := 0;
  if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
    Offset := ToIndexValue(AArgs.ValueAt(1));
  Auto := (AArgs.Count < 3) or AArgs.ValueAt(2).IsUndefined;
  if not Auto then
    Len := ToIndexValue(AArgs.ValueAt(2));
  // Проверка detached — после ToIndex аргументов (valueOf мог отсоединить).
  // EN: The detached check follows argument ToIndex (valueOf may detach).
  if B.Detached then
    raise EJSThrow.Create('TypeError: DataView buffer is detached', nil, 0, 0);
  BufLen := B.ByteLength;
  if Offset > BufLen then
    raise EJSThrow.Create('RangeError: DataView offset is out of bounds', nil, 0, 0);
  if Auto then
  begin
    Len := BufLen - Offset;
    Auto := B.CreatedResizable;
  end;
  if Len > BufLen - Offset then
    raise EJSThrow.Create('RangeError: DataView length is out of bounds', nil, 0,
      0);
  // prototype-доступ может снова detach/resize — финальная сверка.
  // EN: prototype access may detach/resize again — final revalidation.
  P := PrototypeForNewTarget(FDataViewPrototype);
  if B.Detached then
    raise EJSThrow.Create('TypeError: DataView buffer is detached', nil, 0, 0);
  BufLen := B.ByteLength;
  if Offset > BufLen then
    raise EJSThrow.Create('RangeError: DataView offset is out of bounds', nil, 0, 0);
  if Auto then
    Len := BufLen - Offset;
  if Len > BufLen - Offset then
    raise EJSThrow.Create('RangeError: DataView length is out of bounds', nil, 0,
      0);
  Result := TJSDataView.Create(FHeap, P, B, Offset, Len, Auto);
  FHeap.Register(Result);
end;

function TJSTypedArrays.DataViewGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  D: TJSDataView;
begin
  if not (AThis is TJSDataView) then
    raise EJSThrow.Create('TypeError: DataView getter on incompatible receiver',
      nil, 0, 0);
  D := TJSDataView(AThis);
  case PtrInt(AUserData) of
    0: Result := D.Buffer;
    1: Result := FHeap.NewNumber(D.ByteLength);
  else
    // byteOffset out-of-bounds/detached view возвращает +0.
    // EN: byteOffset of an out-of-bounds/detached view returns +0.
    if D.IsOutOfBounds then
      Result := FHeap.NewNumber(0)
    else
      Result := FHeap.NewNumber(D.ByteOffset);
  end;
end;

function TJSTypedArrays.DataViewCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  D: TJSDataView;
  Op: TDataViewOp;
  Offset: Int64;
  Size: Integer;
  Little: Boolean;
  P: PByte;
  Q: QWord;
  N: Double;
  S: UnicodeString;
begin
  if not (AThis is TJSDataView) then
    raise EJSThrow.Create('TypeError: DataView method on incompatible receiver',
      nil, 0, 0);
  D := TJSDataView(AThis);
  Op := TDataViewOp(PtrInt(AUserData));
  // GetViewValue/SetViewValue: ToIndex, затем ToNumber/ToBigInt, затем
  // ToBoolean, и только потом проверка detached/out-of-bounds.
  // EN: GetViewValue/SetViewValue: ToIndex, then ToNumber/ToBigInt, then
  // EN: ToBoolean, and only then the detached/out-of-bounds check.
  Offset := ToIndexValue(ArgAt(AArgs, 0, FHeap.Undefined));
  case Op of
    dvoGetInt8, dvoGetUint8, dvoSetInt8, dvoSetUint8: Size := 1;
    dvoGetInt16, dvoGetUint16, dvoGetFloat16, dvoSetInt16, dvoSetUint16,
      dvoSetFloat16: Size := 2;
    dvoGetInt32, dvoGetUint32, dvoGetFloat32, dvoSetInt32, dvoSetUint32,
      dvoSetFloat32: Size := 4;
  else
    Size := 8;
  end;
  if Op in [dvoSetInt8, dvoSetUint8, dvoSetInt16, dvoSetUint16, dvoSetInt32,
    dvoSetUint32, dvoSetFloat16, dvoSetFloat32, dvoSetFloat64, dvoSetBigInt64,
    dvoSetBigUint64] then
  begin
    if Op in [dvoSetBigInt64, dvoSetBigUint64] then
      S := ArgAt(AArgs, 1, FHeap.Undefined).ToBigIntString
    else
      N := ArgAt(AArgs, 1, FHeap.Undefined).ToNumber;
  end;
  if Op in [dvoSetInt8, dvoSetUint8, dvoSetInt16, dvoSetUint16, dvoSetInt32,
    dvoSetUint32, dvoSetFloat16, dvoSetFloat32, dvoSetFloat64, dvoSetBigInt64,
    dvoSetBigUint64] then
    Little := (AArgs <> nil) and (AArgs.Count > 2) and
      AArgs.ValueAt(2).ToBoolean
  else
    Little := (AArgs <> nil) and (AArgs.Count > 1) and
      AArgs.ValueAt(1).ToBoolean;
  if D.Buffer = nil then
    raise EJSThrow.Create('TypeError: DataView buffer is detached', nil, 0, 0);
  D.Buffer.LockShared;
  try
    if D.IsOutOfBoundsUnlocked then
      raise EJSThrow.Create('TypeError: DataView buffer is detached', nil, 0, 0);
    if (Offset < 0) or (Offset > D.GetByteLengthUnlocked - Size) then
      raise EJSThrow.Create('RangeError: DataView offset is out of bounds', nil,
        0, 0);
    P := D.Buffer.Bytes;
    case Op of
      dvoGetInt8:
        Result := FHeap.NewNumber(ShortInt(ReadUIntAt(P, D.ByteOffset + Offset, 1, Little)));
      dvoGetUint8:
        Result := FHeap.NewNumber(ReadUIntAt(P, D.ByteOffset + Offset, 1, Little));
      dvoGetInt16:
        Result := FHeap.NewNumber(SmallInt(ReadUIntAt(P, D.ByteOffset + Offset, 2, Little)));
      dvoGetUint16:
        Result := FHeap.NewNumber(ReadUIntAt(P, D.ByteOffset + Offset, 2, Little));
      dvoGetInt32:
        Result := FHeap.NewNumber(LongInt(ReadUIntAt(P, D.ByteOffset + Offset, 4, Little)));
      dvoGetUint32:
        Result := FHeap.NewNumber(ReadUIntAt(P, D.ByteOffset + Offset, 4, Little));
      dvoGetFloat16:
        Result := FHeap.NewNumber(HalfToDouble(ReadUIntAt(P, D.ByteOffset + Offset, 2, Little)));
      dvoGetFloat32:
        Result := FHeap.NewNumber(ReadFloatAt(P, D.ByteOffset + Offset, 4, Little));
      dvoGetFloat64:
        Result := FHeap.NewNumber(ReadFloatAt(P, D.ByteOffset + Offset, 8, Little));
      dvoGetBigInt64:
        begin
          Q := ReadUIntAt(P, D.ByteOffset + Offset, 8, Little);
          Result := FHeap.NewBigInt(UnicodeString(IntToStr(Int64(Q))));
        end;
      dvoGetBigUint64:
        begin
          Q := ReadUIntAt(P, D.ByteOffset + Offset, 8, Little);
          Result := FHeap.NewBigInt(UnicodeString(UIntToStr(Q)));
        end;
      dvoSetInt8, dvoSetUint8, dvoSetInt16, dvoSetUint16, dvoSetInt32,
      dvoSetUint32:
        begin
          Q := ToIntegerModulo(N, Size * 8);
          WriteUIntAt(P, D.ByteOffset + Offset, Size, Q, Little);
          Result := FHeap.Undefined;
        end;
      dvoSetFloat16:
        begin
          WriteUIntAt(P, D.ByteOffset + Offset, 2, DoubleToHalfBits(N), Little);
          Result := FHeap.Undefined;
        end;
      dvoSetFloat32, dvoSetFloat64:
        begin
          WriteFloatAt(P, D.ByteOffset + Offset, Size, N, Little);
          Result := FHeap.Undefined;
        end;
      dvoSetBigInt64, dvoSetBigUint64:
        begin
          S := JSBigIntAsUintN(64, S);
          Q := 0;
          while S <> '' do
          begin
            Q := Q * 10 + QWord(Ord(S[1]) - Ord('0'));
            Delete(S, 1, 1);
          end;
          WriteUIntAt(P, D.ByteOffset + Offset, 8, Q, Little);
          Result := FHeap.Undefined;
        end;
    else
      Result := FHeap.Undefined;
    end;
  finally
    D.Buffer.UnlockShared;
  end;
end;

function TJSTypedArrays.TypedArrayConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSTypedArrayKind;
  P: TJSObject;
  B: TJSArrayBuffer;
  Src: TJSValue;
  Off, Len, Rem: Int64;
  M: TJSValue;
  IsIterable, Auto: Boolean;
begin
  if PtrInt(AUserData) < 0 then
    raise EJSThrow.Create('TypeError: abstract TypedArray is not constructable',
      nil, 0, 0);
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: typed array requires new', nil, 0, 0);
  Kind := TJSTypedArrayKind(PtrInt(AUserData));
  if (AArgs = nil) or (AArgs.Count = 0) or AArgs.ValueAt(0).IsUndefined then
  begin
    P := PrototypeForNewTarget(FPrototypes[Kind]);
    Exit(NewTypedArrayByLength(P, Kind, 0));
  end;
  Src := AArgs.ValueAt(0);
  if Src is TJSArrayBuffer then
  begin
    B := TJSArrayBuffer(Src);
    Off := 0;
    if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
      Off := ToIndexValue(AArgs.ValueAt(1));
    // Длина коэрцится до проверки detached; valueOf может отсоединить buffer.
    // EN: Length is coerced before the detached check; valueOf may detach.
    Auto := ((AArgs.Count < 3) or AArgs.ValueAt(2).IsUndefined) and
      B.CreatedResizable;
    if not Auto then
      Len := ToIndexValue(ArgAt(AArgs, 2, FHeap.Undefined));
    if B.Detached then
      raise EJSThrow.Create('TypeError: typed array buffer is detached', nil, 0, 0);
    if (Off mod KindBytes(Kind)) <> 0 then
      raise EJSThrow.Create('RangeError: typed array byteOffset is not aligned',
        nil, 0, 0);
    if Off > B.ByteLength then
      raise EJSThrow.Create('RangeError: typed array byteOffset is out of bounds',
        nil, 0, 0);
    Rem := B.ByteLength - Off;
    if (AArgs.Count < 3) or AArgs.ValueAt(2).IsUndefined then
    begin
      Auto := B.CreatedResizable;
      if Auto then
        Len := Rem div KindBytes(Kind)
      else
      begin
        if (Rem mod KindBytes(Kind)) <> 0 then
          raise EJSThrow.Create('RangeError: typed array buffer size is not aligned',
            nil, 0, 0);
        Len := Rem div KindBytes(Kind);
      end;
    end;
    if Len > Rem div KindBytes(Kind) then
      raise EJSThrow.Create('RangeError: typed array length is out of bounds',
        nil, 0, 0);
    P := PrototypeForNewTarget(FPrototypes[Kind]);
    Exit(NewTypedArray(P, Kind, B, Off, Len, Auto));
  end;
  if Src.IsNumber or Src.IsString or Src.IsBoolean or Src.IsNull then
  begin
    Len := ToIndexValue(Src);
    P := PrototypeForNewTarget(FPrototypes[Kind]);
    Exit(NewTypedArrayByLength(P, Kind, Len));
  end;
  if not Src.IsObject then
    raise EJSThrow.Create('TypeError: invalid typed array source', nil, 0, 0);
  P := PrototypeForNewTarget(FPrototypes[Kind]);
  M := TJSObject(Src).Get(FHeap.SymbolIterator.StringValue);
  if M.IsUndefined or M.IsNull then
    IsIterable := False
  else if M is TJSFunction then
    IsIterable := True
  else
    raise EJSThrow.Create('TypeError: @@iterator is not callable', nil, 0, 0);
  if IsIterable then
    Exit(ConstructFromIterable(P, Kind, Src));
  Result := ConstructFromArrayLike(P, Kind, Src);
end;

function TJSTypedArrays.TypedArrayGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  T: TJSTypedArray;
begin
  if not (AThis is TJSTypedArray) then
    raise EJSThrow.Create('TypeError: typed array getter on incompatible receiver',
      nil, 0, 0);
  T := TJSTypedArray(AThis);
  case TTypedArrayGetterKind(PtrInt(AUserData)) of
    tagBuffer: Result := T.Buffer;
    tagByteLength: Result := FHeap.NewNumber(T.LengthValue * KindBytes(T.Kind));
    tagByteOffset:
      if T.IsOutOfBounds then
        Result := FHeap.NewNumber(0)
      else
        Result := FHeap.NewNumber(T.ByteOffset);
    tagLength: Result := FHeap.NewNumber(T.LengthValue);
  end;
end;


function TJSTypedArrays.TypedArrayToStringTagGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis is TJSTypedArray then
    Result := FHeap.NewString(KindName(TJSTypedArray(AThis).Kind))
  else
    Result := FHeap.Undefined;
end;

function TJSTypedArrays.TypedArrayIterator(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSArrayIterationKind;
begin
  if not (AThis is TJSTypedArray) then
    raise EJSThrow.Create('TypeError: typed array iterator on incompatible receiver',
      nil, 0, 0);
  if TJSTypedArray(AThis).IsOutOfBounds then
    raise EJSThrow.Create('TypeError: typed array is out of bounds', nil, 0, 0);
  case PtrInt(AUserData) of
    2: Kind := aikKeys;
    3: Kind := aikEntries;
  else
    Kind := aikValues;
  end;
  Result := FHeap.NewArrayIteratorEx(AThis, Kind);
end;

function TJSTypedArrays.TypedArrayStaticCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Tag, KindCode: PtrInt;
  Kind: TJSTypedArrayKind;
  P: TJSObject;
  Src, V, MapFn, ThisArg, M, Iter: TJSValue;
  SourceMethod, NextMethod, ResultObj: TJSValue;
  Fn: TJSFunction;
  Values, CallArgs: TJSValueList;
  I: Integer;
  IsIterable, Done: Boolean;
  Len: Int64;
  SrcObj: TJSObject;
begin
  Tag := PtrInt(AUserData);
  KindCode := Tag div 2;
  Kind := TJSTypedArrayKind(KindCode);
  if (not (AThis is TJSFunction)) or (not TJSFunction(AThis).IsConstructor) then
    raise EJSThrow.Create('TypeError: typed array static method requires a constructor',
      nil, 0, 0);
  P := FPrototypes[Kind];
  M := TJSFunction(AThis).Get('prototype');
  if M.IsObject then
    P := TJSObject(M);
  Values := TJSValueList.Create;
  try
    if (Tag mod 2) = 0 then
    begin
      MapFn := ArgAt(AArgs, 1, FHeap.Undefined);
      if not MapFn.IsUndefined then
        Fn := CallbackFunction(MapFn);
    end;
    if (Tag mod 2) = 1 then
    begin
      if AArgs <> nil then
        for I := 0 to AArgs.Count - 1 do
          Values.AddValue(AArgs.ValueAt(I));
    end
    else
    begin
      Src := ArgAt(AArgs, 0, FHeap.Undefined);
      // GetMethod(source, @@iterator) через GetV: примитивы читают метод с
      // прототипа, null/undefined бросают TypeError; не-callable — TypeError.
      // EN: GetMethod(source, @@iterator) through GetV: primitives read the
      // EN: method from the prototype, null/undefined throw TypeError;
      // EN: a non-callable value also throws TypeError.
      SourceMethod := FVM.GetValueProperty(Src,
        FHeap.SymbolIterator.StringValue);
      IsIterable := False;
      if not (SourceMethod.IsUndefined or SourceMethod.IsNull) then
      begin
        if not (SourceMethod is TJSFunction) then
          raise EJSThrow.Create('TypeError: @@iterator is not a function', nil,
            0, 0);
        IsIterable := True;
      end;
      if IsIterable then
      begin
        // GetIteratorFromMethod: iterator.next читается один раз; шаг
        // использует закэшированный метод и требует объектный result.
        // EN: GetIteratorFromMethod: iterator.next is read once; each step
        // EN: uses the cached method and requires an object result.
        Iter := FVM.CallScript(TJSFunction(SourceMethod), Src, nil);
        if not Iter.IsObject then
          raise EJSThrow.Create('TypeError: iterator is not object', nil, 0, 0);
        NextMethod := TJSObject(Iter).Get('next');
        if not (NextMethod is TJSFunction) then
          raise EJSThrow.Create('TypeError: iterator.next is not a function',
            nil, 0, 0);
        repeat
          ResultObj := FVM.CallScript(TJSFunction(NextMethod), Iter, nil);
          if not ResultObj.IsObject then
            raise EJSThrow.Create('TypeError: iterator result is not object',
              nil, 0, 0);
          Done := TJSObject(ResultObj).Get('done').ToBoolean;
          if not Done then
            Values.AddValue(TJSObject(ResultObj).Get('value'));
        until Done;
      end
      else
      begin
        // Array-like путь: ToObject(source) даёт обёртку для примитивов;
        // targetObj создаётся до чтения элементов (наблюдаемый порядок).
        // EN: Array-like path: ToObject(source) boxes primitives; targetObj
        // EN: is created before reading elements (observable order).
        SrcObj := ToObjectValue(Src);
        Len := ToLengthValue(SrcObj.Get('length'));
        CallArgs := TJSValueList.Create;
        try
          CallArgs.AddValue(FHeap.NewNumber(Len));
          M := FVM.ConstructScriptFunction(TJSFunction(AThis), CallArgs);
        finally
          CallArgs.Free;
        end;
        if not (M is TJSTypedArray) then
          raise EJSThrow.Create('TypeError: typed array constructor returned invalid object',
            nil, 0, 0);
        if TJSTypedArray(M).LengthValue < Len then
          raise EJSThrow.Create('TypeError: typed array constructor returned too short array',
            nil, 0, 0);
        if not MapFn.IsUndefined then
          ThisArg := ArgAt(AArgs, 2, FHeap.Undefined);
        CallArgs := TJSValueList.Create;
        try
          for I := 0 to Len - 1 do
          begin
            V := SrcObj.Get(UnicodeString(IntToStr(I)));
            if not MapFn.IsUndefined then
            begin
              CallArgs.Clear;
              CallArgs.AddValue(V);
              CallArgs.AddValue(FHeap.NewNumber(I));
              V := FVM.CallScript(Fn, ThisArg, CallArgs);
            end;
            TJSTypedArray(M).SetElement(I, V);
          end;
        finally
          CallArgs.Free;
        end;
        Result := M;
        Exit;
      end;
    end;
    // targetObj создаётся до mapper-а; Set после mapper-а игнорирует
    // out-of-bounds/detached индексы (mapper может изменить target).
    // EN: targetObj is created before the mapper; Set after the mapper ignores
    // EN: out-of-bounds/detached indices (the mapper may change the target).
    CallArgs := TJSValueList.Create;
    try
      CallArgs.AddValue(FHeap.NewNumber(Values.Count));
      M := FVM.ConstructScriptFunction(TJSFunction(AThis), CallArgs);
    finally
      CallArgs.Free;
    end;
    if not (M is TJSTypedArray) then
      raise EJSThrow.Create('TypeError: typed array constructor returned invalid object',
        nil, 0, 0);
    if TJSTypedArray(M).LengthValue < Values.Count then
      raise EJSThrow.Create('TypeError: typed array constructor returned too short array',
        nil, 0, 0);
    if (Tag mod 2) = 0 then
    begin
      if not MapFn.IsUndefined then
        ThisArg := ArgAt(AArgs, 2, FHeap.Undefined);
      CallArgs := TJSValueList.Create;
      try
        for I := 0 to Values.Count - 1 do
        begin
          V := Values.ValueAt(I);
          if not MapFn.IsUndefined then
          begin
            CallArgs.Clear;
            CallArgs.AddValue(V);
            CallArgs.AddValue(FHeap.NewNumber(I));
            V := FVM.CallScript(Fn, ThisArg, CallArgs);
          end;
          TJSTypedArray(M).SetElement(I, V);
        end;
      finally
        CallArgs.Free;
      end;
    end
    else
      for I := 0 to Values.Count - 1 do
        TJSTypedArray(M).SetElement(I, Values.ValueAt(I));
    Result := M;
  finally
    Values.Free;
  end;
end;

function SameValueZeroElement(A, B: TJSValue): Boolean;
var
  NA, NB: Double;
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
        NA := A.NumberValue;
        NB := B.NumberValue;
        Result := (IsNaN(NA) and IsNaN(NB)) or (NA = NB);
      end;
    jvkBigInt, jvkString, jvkSymbol:
      Result := A.StringValue = B.StringValue;
    jvkObject:
      Result := A = B;
  else
    Result := False;
  end;
end;

function StrictEqualElement(A, B: TJSValue): Boolean;
var
  NA, NB: Double;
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
        NA := A.NumberValue;
        NB := B.NumberValue;
        Result := (not IsNaN(NA)) and (not IsNaN(NB)) and (NA = NB);
      end;
    jvkBigInt, jvkString, jvkSymbol:
      Result := A.StringValue = B.StringValue;
    jvkObject:
      Result := A = B;
  else
    Result := False;
  end;
end;

function TJSTypedArrays.TypedArrayCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  T, Res: TJSTypedArray;
  Op: TTypedArrayOp;
  Values: TJSValueList;
  Args: TJSValueList;
  Fn: TJSFunction;
  ThisArg, Source, V, V2, Temp, Search, Acc: TJSValue;
  SrcObj: TJSObject;
  Sep: UnicodeString;
  I, J, StartPos, EndPos, Offset, Len, SrcLen, CapLen, CurLen: Int64;
  ElemBytes, NBytes, SrcOff, DstOff, ByteI: Int64;
  BS, BD: TJSArrayBuffer;
  Found, AutoEnd, RawCopied: Boolean;
  Cmp: Integer;
  N1, N2: Double;

  function CompareElements(const A, B: TJSValue): Integer;
  var
    C: Double;
  begin
    if (Fn <> nil) and (not Fn.IsUndefined) then
    begin
      Args.Clear;
      Args.AddValue(A);
      Args.AddValue(B);
      C := FVM.CallScript(Fn, FHeap.Undefined, Args).ToNumber;
      if IsNaN(C) or (C = 0) then
        Exit(0);
      if C < 0 then
        Exit(-1);
      Exit(1);
    end;
    if KindIsBigInt(T.Kind) then
      Exit(JSBigIntCompare(A.StringValue, B.StringValue));
    N1 := A.NumberValue;
    N2 := B.NumberValue;
    if IsNaN(N1) then
      if IsNaN(N2) then
        Exit(0)
      else
        Exit(1);
    if IsNaN(N2) then
      Exit(-1);
    if N1 < N2 then
      Exit(-1);
    if N1 > N2 then
      Exit(1);
    if (N1 = 0) and (N2 = 0) then
    begin
      if (1 / N1) < (1 / N2) then
        Exit(-1);
      if (1 / N1) > (1 / N2) then
        Exit(1);
    end;
    Result := 0;
  end;

  procedure SortValues;
  var
    Tmp: TJSValueList;
    P: Integer;

    procedure MergeSort(ALo, AHi: Integer);
    var
      Mid, I, J, K: Integer;
    begin
      if ALo >= AHi then
        Exit;
      Mid := (ALo + AHi) div 2;
      MergeSort(ALo, Mid);
      MergeSort(Mid + 1, AHi);
      I := ALo;
      J := Mid + 1;
      K := ALo;
      while (I <= Mid) and (J <= AHi) do
      begin
        if CompareElements(Values.ValueAt(I), Values.ValueAt(J)) <= 0 then
        begin
          Tmp.SetValueAt(K, Values.ValueAt(I));
          Inc(I);
        end
        else
        begin
          Tmp.SetValueAt(K, Values.ValueAt(J));
          Inc(J);
        end;
        Inc(K);
      end;
      while I <= Mid do
      begin
        Tmp.SetValueAt(K, Values.ValueAt(I));
        Inc(I); Inc(K);
      end;
      while J <= AHi do
      begin
        Tmp.SetValueAt(K, Values.ValueAt(J));
        Inc(J); Inc(K);
      end;
      for K := ALo to AHi do
        Values.SetValueAt(K, Tmp.ValueAt(K));
    end;

  begin
    if Values.Count <= 1 then
      Exit;
    Tmp := TJSValueList.Create;
    try
      for P := 0 to Values.Count - 1 do
        Tmp.AddValue(nil);
      MergeSort(0, Values.Count - 1);
    finally
      Tmp.Free;
    end;
  end;

  procedure NormalizeRange(out AStart, AEnd: Int64);
  begin
    AStart := 0;
    AEnd := CapLen;
    if (AArgs <> nil) and (AArgs.Count > 0) and
      (not AArgs.ValueAt(0).IsUndefined) then
      AStart := ToIntegerValue(AArgs.ValueAt(0));
    if (AArgs <> nil) and (AArgs.Count > 1) and
      (not AArgs.ValueAt(1).IsUndefined) then
      AEnd := ToIntegerValue(AArgs.ValueAt(1));
    if AStart < 0 then
      Inc(AStart, CapLen);
    if AEnd < 0 then
      Inc(AEnd, CapLen);
    if AStart < 0 then
      AStart := 0;
    if AEnd < 0 then
      AEnd := 0;
    if AStart > CapLen then
      AStart := CapLen;
    if AEnd > CapLen then
      AEnd := CapLen;
    if AEnd < AStart then
      AEnd := AStart;
  end;

begin
  if not (AThis is TJSTypedArray) then
    raise EJSThrow.Create('TypeError: typed array method on incompatible receiver',
      nil, 0, 0);
  T := TJSTypedArray(AThis);
  Op := TTypedArrayOp(PtrInt(AUserData));
  // ValidateTypedArray для всех методов, кроме subarray и set: subarray
  // допускает out-of-bounds источник (length 0), а set сначала коэрцит
  // offset/source и только затем проверяет detached target.
  // EN: ValidateTypedArray for all methods except subarray and set: subarray
  // allows an out-of-bounds source (length 0), while set coerces offset/source
  // first and only then checks the detached target.
  if (Op <> taoSubarray) and (Op <> taoSet) then
    CapLen := T.RequireValidLength
  else
    CapLen := T.LengthValue;
  Fn := nil;
  Args := nil;
  Values := nil;
  case Op of
    taoSet:
      begin
        Source := ArgAt(AArgs, 0, FHeap.Undefined);
        Offset := 0;
        if (AArgs <> nil) and (AArgs.Count > 1) and
          (not AArgs.ValueAt(1).IsUndefined) then
          Offset := ToIntegerValue(AArgs.ValueAt(1));
        // Порядок по спеке: ToInteger(offset) → RangeError(<0) →
        // ValidateTypedArray(target) → ToObject(source)/LengthOfArrayLike →
        // проверка detached source typed array → границы → копирование.
        // EN: Spec order: ToInteger(offset) → RangeError(<0) →
        // EN: ValidateTypedArray(target) → ToObject(source)/LengthOfArrayLike →
        // EN: detached source typed array check → bounds → copy.
        if Offset < 0 then
          raise EJSThrow.Create('RangeError: typed array set offset is negative',
            nil, 0, 0);
        CapLen := T.RequireValidLength;
        SrcObj := nil;
        if Source is TJSTypedArray then
        begin
          if TJSTypedArray(Source).IsOutOfBounds then
            raise EJSThrow.Create('TypeError: source typed array is out of bounds',
              nil, 0, 0);
          SrcLen := TJSTypedArray(Source).LengthValue;
        end
        else
        begin
          SrcObj := ToObjectValue(Source);
          SrcLen := ToLengthValue(SrcObj.Get('length'));
        end;
        if Offset > CapLen - SrcLen then
          raise EJSThrow.Create('RangeError: typed array set is out of bounds',
            nil, 0, 0);
        if Source is TJSTypedArray then
        begin
          Values := TJSValueList.Create;
          try
            for I := 0 to SrcLen - 1 do
              Values.AddValue(TJSTypedArray(Source).GetElement(I));
            for I := 0 to SrcLen - 1 do
              T.SetElement(Offset + I, Values.ValueAt(I));
          finally
            Values.Free;
          end;
        end
        else
          for I := 0 to SrcLen - 1 do
            T.SetElement(Offset + I,
              SrcObj.Get(UnicodeString(IntToStr(I))));
        Result := FHeap.Undefined;
      end;
    taoSubarray:
      begin
        // srcLength фиксируется до coercion (OOB source → 0). Отсутствующий
        // end у auto-length source даёт 2-аргументный species-вызов.
        // EN: srcLength is captured before coercion (OOB source → 0). A
        // EN: missing end on an auto-length source yields a 2-arg species call.
        StartPos := ToIntegerValue(ArgAt(AArgs, 0, FHeap.Undefined));
        if StartPos < 0 then
          Inc(StartPos, CapLen);
        if StartPos < 0 then
          StartPos := 0;
        if StartPos > CapLen then
          StartPos := CapLen;
        AutoEnd := (AArgs = nil) or (AArgs.Count < 2) or
          AArgs.ValueAt(1).IsUndefined;
        if AutoEnd then
          EndPos := CapLen
        else
        begin
          EndPos := ToIntegerValue(AArgs.ValueAt(1));
          if EndPos < 0 then
            Inc(EndPos, CapLen);
          if EndPos < 0 then
            EndPos := 0;
          if EndPos > CapLen then
            EndPos := CapLen;
        end;
        Offset := T.ByteOffset + StartPos * KindBytes(T.Kind);
        if T.AutoLength and AutoEnd then
          Result := SpeciesCreateArgs(T, T.Buffer, Offset, 0, True)
        else
        begin
          Len := EndPos - StartPos;
          if Len < 0 then
            Len := 0;
          Result := SpeciesCreateArgs(T, T.Buffer, Offset, Len, False);
        end;
      end;
    taoSlice:
      begin
        NormalizeRange(StartPos, EndPos);
        Len := EndPos - StartPos;
        Res := SpeciesCreate(T, Len);
        if Len > 0 then
        begin
          // Species constructor мог detach/resize источник.
          // EN: The species constructor may detach/resize the source.
          if T.IsOutOfBounds then
            raise EJSThrow.Create('TypeError: typed array is out of bounds', nil, 0, 0);
          CurLen := T.LengthValue;
          if Len > CurLen - StartPos then
            Len := CurLen - StartPos;
          if Len < 0 then
            Len := 0;
          RawCopied := False;
          if Len > 0 then
          begin
            // Одинаковый элементный тип копируется побайтно, сохраняя битовые
            // паттерны NaN/-0 (включая cross-realm views).
            // EN: Same element kind is copied byte-wise, preserving NaN/-0 bit
            // EN: patterns (including cross-realm views).
            if Res.Kind = T.Kind then
            begin
              BS := T.Buffer;
              BD := Res.Buffer;
              if (BS <> nil) and (BD <> nil) then
              begin
                LockSharedPair(BS, BD);
                try
                  if (not BS.Detached) and (not BD.Detached) and
                    (BS.Bytes <> nil) and (BD.Bytes <> nil) and
                    (Res.LengthValue >= Len) and
                    (T.LengthValue >= StartPos + Len) then
                  begin
                    ElemBytes := KindBytes(T.Kind);
                    NBytes := Len * ElemBytes;
                    SrcOff := T.ByteOffset + StartPos * ElemBytes;
                    DstOff := Res.ByteOffset;
                    if (SrcOff >= 0) and (DstOff >= 0) and (NBytes > 0) and
                      (SrcOff <= BS.ByteLength - NBytes) and
                      (DstOff <= BD.ByteLength - NBytes) then
                    begin
                      if (BS = BD) or
                        ((BS.SharedData <> nil) and
                         (BS.SharedData = BD.SharedData)) then
                      begin
                        // Общий/перекрывающийся backing store: спецификация
                        // копирует побайтно вперёд (uint8-цикл), поэтому при
                        // перекрытии изменение источника влияет на следующие
                        // байты; снимок здесь недопустим.
                        // EN: Shared/overlapping backing store: spec copies
                        // byte-by-byte forward (uint8 loop), so overlapping
                        // source mutations affect later bytes; a snapshot is
                        // not allowed.
                        for ByteI := 0 to NBytes - 1 do
                          BD.Bytes[DstOff + ByteI] := BS.Bytes[SrcOff + ByteI];
                      end
                      else
                        Move(BS.Bytes[SrcOff], BD.Bytes[DstOff], NBytes);
                      RawCopied := True;
                    end;
                  end;
                finally
                  UnlockSharedPair(BS, BD);
                end;
              end;
            end;
            if not RawCopied then
              for I := 0 to Len - 1 do
                Res.SetElement(I, T.GetElement(StartPos + I));
          end;
        end;
        Result := Res;
      end;
    taoMap:
      begin
        Fn := CallbackFunction(ArgAt(AArgs, 0, FHeap.Undefined));
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        Res := SpeciesCreate(T, CapLen);
        Args := TJSValueList.Create;
        try
          for I := 0 to CapLen - 1 do
          begin
            Args.Clear;
            Args.AddValue(T.GetElement(I));
            Args.AddValue(FHeap.NewNumber(I));
            Args.AddValue(T);
            Res.SetElement(I, FVM.CallScript(Fn, ThisArg, Args));
          end;
        finally
          Args.Free;
        end;
        Result := Res;
      end;
    taoFilter:
      begin
        Fn := CallbackFunction(ArgAt(AArgs, 0, FHeap.Undefined));
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        Values := TJSValueList.Create;
        Args := TJSValueList.Create;
        try
          for I := 0 to CapLen - 1 do
          begin
            V := T.GetElement(I);
            Args.Clear;
            Args.AddValue(V);
            Args.AddValue(FHeap.NewNumber(I));
            Args.AddValue(T);
            if FVM.CallScript(Fn, ThisArg, Args).ToBoolean then
              Values.AddValue(V);
          end;
          Res := SpeciesCreate(T, Values.Count);
          for I := 0 to Values.Count - 1 do
            Res.SetElement(I, Values.ValueAt(I));
        finally
          Args.Free;
          Values.Free;
        end;
        Result := Res;
      end;
    taoForEach, taoEvery, taoSome, taoFind, taoFindIndex, taoFindLast,
    taoFindLastIndex:
      begin
        Fn := CallbackFunction(ArgAt(AArgs, 0, FHeap.Undefined));
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        Args := TJSValueList.Create;
        Found := False;
        Result := FHeap.Undefined;
        try
          for I := 0 to CapLen - 1 do
          begin
            if Op in [taoFindLast, taoFindLastIndex] then
              J := CapLen - 1 - I
            else
              J := I;
            V := T.GetElement(J);
            Args.Clear;
            Args.AddValue(V);
            Args.AddValue(FHeap.NewNumber(J));
            Args.AddValue(T);
            Temp := FVM.CallScript(Fn, ThisArg, Args);
            if Op = taoForEach then
              Continue;
            if Op in [taoEvery, taoSome, taoFind, taoFindIndex, taoFindLast,
              taoFindLastIndex] then
            begin
              Found := Temp.ToBoolean;
              if (Op = taoEvery) and (not Found) then
                Exit(FHeap.FalseValue);
              if (Op = taoSome) and Found then
                Exit(FHeap.TrueValue);
              if (Op in [taoFind, taoFindLast]) and Found then
                Exit(V);
              if (Op in [taoFindIndex, taoFindLastIndex]) and Found then
                Exit(FHeap.NewNumber(J));
            end;
          end;
          if Op = taoEvery then
            Result := FHeap.TrueValue
          else if Op = taoSome then
            Result := FHeap.FalseValue
          else if Op in [taoFindIndex, taoFindLastIndex] then
            Result := FHeap.NewNumber(-1);
        finally
          Args.Free;
        end;
      end;
    taoReduce, taoReduceRight:
      begin
        Fn := CallbackFunction(ArgAt(AArgs, 0, FHeap.Undefined));
        if CapLen = 0 then
        begin
          if (AArgs <> nil) and (AArgs.Count > 1) then
            Exit(ArgAt(AArgs, 1, FHeap.Undefined));
          raise EJSThrow.Create('TypeError: reduce of empty typed array', nil, 0, 0);
        end;
        Args := TJSValueList.Create;
        try
          if (AArgs <> nil) and (AArgs.Count > 1) then
          begin
            Acc := AArgs.ValueAt(1);
            StartPos := 0;
          end
          else
          begin
            if Op = taoReduce then
            begin
              Acc := T.GetElement(0);
              StartPos := 1;
            end
            else
            begin
              Acc := T.GetElement(CapLen - 1);
              StartPos := 1;
            end;
          end;
          for I := StartPos to CapLen - 1 do
          begin
            if Op = taoReduce then
              J := I
            else
              J := CapLen - 1 - I;
            V := T.GetElement(J);
            Args.Clear;
            Args.AddValue(Acc);
            Args.AddValue(V);
            Args.AddValue(FHeap.NewNumber(J));
            Args.AddValue(T);
            Acc := FVM.CallScript(Fn, FHeap.Undefined, Args);
          end;
        finally
          Args.Free;
        end;
        Result := Acc;
      end;
    taoIndexOf, taoLastIndexOf, taoIncludes:
      begin
        if CapLen = 0 then
        begin
          if Op = taoIncludes then
            Exit(FHeap.FalseValue)
          else
            Exit(FHeap.NewNumber(-1));
        end;
        Search := ArgAt(AArgs, 0, FHeap.Undefined);
        if Op = taoLastIndexOf then
        begin
          StartPos := CapLen - 1;
          if (AArgs <> nil) and (AArgs.Count > 1) then
          begin
            StartPos := ToIntegerValue(AArgs.ValueAt(1));
            if StartPos < 0 then
              Inc(StartPos, CapLen);
            if StartPos < 0 then
              Exit(FHeap.NewNumber(-1));
            if StartPos >= CapLen then
              StartPos := CapLen - 1;
          end;
          if T.IsOutOfBounds then
            Exit(FHeap.NewNumber(-1));
          I := StartPos;
          while I >= 0 do
          begin
            V := T.GetElement(I);
            if (Op = taoIncludes) and SameValueZeroElement(V, Search) then
              Exit(FHeap.TrueValue);
            if (Op <> taoIncludes) and StrictEqualElement(V, Search) then
              Exit(FHeap.NewNumber(I));
            Dec(I);
          end;
          if Op = taoIncludes then
            Result := FHeap.FalseValue
          else
            Result := FHeap.NewNumber(-1);
        end
        else
        begin
          StartPos := 0;
          if (AArgs <> nil) and (AArgs.Count > 1) then
          begin
            StartPos := ToIntegerValue(AArgs.ValueAt(1));
            if StartPos < 0 then
              Inc(StartPos, CapLen);
            if StartPos < 0 then
              StartPos := 0;
          end;
          if (Op <> taoIncludes) and T.IsOutOfBounds then
            Exit(FHeap.NewNumber(-1));
          for I := StartPos to CapLen - 1 do
          begin
            V := T.GetElement(I);
            if (Op = taoIncludes) and SameValueZeroElement(V, Search) then
              Exit(FHeap.TrueValue);
            if (Op <> taoIncludes) and StrictEqualElement(V, Search) then
              Exit(FHeap.NewNumber(I));
          end;
          if Op = taoIncludes then
            Result := FHeap.FalseValue
          else
            Result := FHeap.NewNumber(-1);
        end;
      end;
    taoJoin:
      begin
        Sep := ',';
        if (AArgs <> nil) and (AArgs.Count > 0) and
          (not AArgs.ValueAt(0).IsUndefined) then
        begin
          if AArgs.ValueAt(0).IsSymbol then
            raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
              nil, 0, 0);
          Sep := AArgs.ValueAt(0).ToString;
        end;
        Result := FHeap.NewString('');
        for I := 0 to CapLen - 1 do
        begin
          if I > 0 then
            Result := FHeap.NewString(Result.ToString + Sep);
          V := T.GetElement(I);
          if V.IsUndefined or V.IsNull then
            V := FHeap.NewString('')
          else
            V := FHeap.NewString(V.ToString);
          Result := FHeap.NewString(Result.ToString + V.ToString);
        end;
      end;
    taoToString:
      begin
        Result := FHeap.NewString('');
        for I := 0 to CapLen - 1 do
        begin
          if I > 0 then
            Result := FHeap.NewString(Result.ToString + ',');
          V := T.GetElement(I);
          if V.IsUndefined or V.IsNull then
            Continue;
          Result := FHeap.NewString(Result.ToString + V.ToString);
        end;
      end;
    taoToLocaleString:
      begin
        Result := FHeap.NewString('');
        for I := 0 to CapLen - 1 do
        begin
          if I > 0 then
            Result := FHeap.NewString(Result.ToString + ',');
          V := T.GetElement(I);
          if V.IsUndefined or V.IsNull then
          begin
            Result := FHeap.NewString(Result.ToString + '');
            Continue;
          end;
          if V.IsNumber then
            V2 := FHeap.NumberPrototype.Get('toLocaleString')
          else if V.IsBigInt then
            V2 := FHeap.BigIntPrototype.Get('toLocaleString')
          else
            V2 := FHeap.Undefined;
          if V2 is TJSFunction then
            V := FVM.CallScript(TJSFunction(V2), V, nil)
          else
            V := FHeap.NewString(V.ToString);
          Result := FHeap.NewString(Result.ToString + V.ToString);
        end;
      end;
    taoReverse:
      begin
        for I := 0 to (CapLen div 2) - 1 do
        begin
          J := CapLen - 1 - I;
          V := T.GetElement(I);
          T.SetElement(I, T.GetElement(J));
          T.SetElement(J, V);
        end;
        Result := T;
      end;
    taoSort:
      begin
        Fn := nil;
        if (AArgs <> nil) and (AArgs.Count > 0) and
          (not AArgs.ValueAt(0).IsUndefined) then
          Fn := CallbackFunction(AArgs.ValueAt(0));
        Values := TJSValueList.Create;
        Args := TJSValueList.Create;
        try
          for I := 0 to CapLen - 1 do
            Values.AddValue(T.GetElement(I));
          SortValues;
          for I := 0 to Values.Count - 1 do
            T.SetElement(I, Values.ValueAt(I));
        finally
          Args.Free;
          Values.Free;
        end;
        Result := T;
      end;
    taoFill:
      begin
        V := ArgAt(AArgs, 0, FHeap.Undefined);
        if TypedArrayKindIsBigInt(T.Kind) then
          V := FHeap.NewBigInt(V.ToBigIntString)
        else
          V := FHeap.NewNumber(V.ToNumber);
        StartPos := 0;
        EndPos := CapLen;
        if (AArgs <> nil) and (AArgs.Count > 1) and
          (not AArgs.ValueAt(1).IsUndefined) then
          StartPos := ToIntegerValue(AArgs.ValueAt(1));
        if (AArgs <> nil) and (AArgs.Count > 2) and
          (not AArgs.ValueAt(2).IsUndefined) then
          EndPos := ToIntegerValue(AArgs.ValueAt(2));
        if StartPos < 0 then
          Inc(StartPos, CapLen);
        if EndPos < 0 then
          Inc(EndPos, CapLen);
        if StartPos < 0 then
          StartPos := 0;
        if EndPos < 0 then
          EndPos := 0;
        if StartPos > CapLen then
          StartPos := CapLen;
        if EndPos > CapLen then
          EndPos := CapLen;
        if T.IsOutOfBounds then
          raise EJSThrow.Create('TypeError: typed array is out of bounds', nil, 0, 0);
        for I := StartPos to EndPos - 1 do
          T.SetElement(I, V);
        Result := T;
      end;
    taoCopyWithin:
      begin
        StartPos := ToIntegerValue(ArgAt(AArgs, 0, FHeap.Undefined));
        if StartPos < 0 then
          Inc(StartPos, CapLen);
        if StartPos < 0 then
          StartPos := 0;
        if StartPos > CapLen then
          StartPos := CapLen;
        Offset := 0;
        if (AArgs <> nil) and (AArgs.Count > 1) and
          (not AArgs.ValueAt(1).IsUndefined) then
          Offset := ToIntegerValue(AArgs.ValueAt(1));
        if Offset < 0 then
          Inc(Offset, CapLen);
        if Offset < 0 then
          Offset := 0;
        if Offset > CapLen then
          Offset := CapLen;
        EndPos := CapLen;
        if (AArgs <> nil) and (AArgs.Count > 2) and
          (not AArgs.ValueAt(2).IsUndefined) then
          EndPos := ToIntegerValue(AArgs.ValueAt(2));
        if EndPos < 0 then
          Inc(EndPos, CapLen);
        if EndPos < 0 then
          EndPos := 0;
        if EndPos > CapLen then
          EndPos := CapLen;
        Len := EndPos - Offset;
        if Len > CapLen - StartPos then
          Len := CapLen - StartPos;
        if T.IsOutOfBounds then
          raise EJSThrow.Create('TypeError: typed array is out of bounds', nil, 0, 0);
        // После coercion buffer мог уменьшиться: копируем только то, что
        // осталось в текущем диапазоне источника.
        // EN: The buffer may have shrunk during coercion: copy only what
        // EN: remains in the current source range.
        CurLen := T.LengthValue;
        if Len > CurLen - Offset then
          Len := CurLen - Offset;
        if Len < 0 then
          Len := 0;
        if Len > 0 then
        begin
          Values := TJSValueList.Create;
          try
            for I := 0 to Len - 1 do
              Values.AddValue(T.GetElement(Offset + I));
            for I := 0 to Len - 1 do
              T.SetElement(StartPos + I, Values.ValueAt(I));
          finally
            Values.Free;
          end;
        end;
        Result := T;
      end;
    taoAt:
      begin
        StartPos := ToIntegerValue(ArgAt(AArgs, 0, FHeap.Undefined));
        if StartPos < 0 then
          Inc(StartPos, CapLen);
        if (StartPos < 0) or (StartPos >= CapLen) then
          Result := FHeap.Undefined
        else
          Result := T.GetElement(StartPos);
      end;
    taoValues, taoKeys, taoEntries:
      begin
        if Op = taoKeys then
          Result := FHeap.NewArrayIteratorEx(T, aikKeys)
        else if Op = taoEntries then
          Result := FHeap.NewArrayIteratorEx(T, aikEntries)
        else
          Result := FHeap.NewArrayIteratorEx(T, aikValues);
      end;
    taoToReversed:
      begin
        Res := NewTypedArrayByLength(T.Prototype, T.Kind, CapLen);
        for I := 0 to CapLen - 1 do
          Res.SetElement(I, T.GetElement(CapLen - 1 - I));
        Result := Res;
      end;
    taoToSorted:
      begin
        Fn := nil;
        if (AArgs <> nil) and (AArgs.Count > 0) and
          (not AArgs.ValueAt(0).IsUndefined) then
          Fn := CallbackFunction(AArgs.ValueAt(0));
        Values := TJSValueList.Create;
        Args := TJSValueList.Create;
        try
          for I := 0 to CapLen - 1 do
            Values.AddValue(T.GetElement(I));
          SortValues;
          Res := NewTypedArrayByLength(T.Prototype, T.Kind, Values.Count);
          for I := 0 to Values.Count - 1 do
            Res.SetElement(I, Values.ValueAt(I));
        finally
          Args.Free;
          Values.Free;
        end;
        Result := Res;
      end;
    taoWith:
      begin
        StartPos := ToIntegerValue(ArgAt(AArgs, 0, FHeap.Undefined));
        if StartPos < 0 then
          Inc(StartPos, CapLen);
        V := ArgAt(AArgs, 1, FHeap.Undefined);
        if TypedArrayKindIsBigInt(T.Kind) then
          V := FHeap.NewBigInt(V.ToBigIntString)
        else
          V := FHeap.NewNumber(V.ToNumber);
        if (StartPos < 0) or (StartPos >= T.LengthValue) then
          raise EJSThrow.Create('RangeError: typed array index is out of bounds',
            nil, 0, 0);
        Res := NewTypedArrayByLength(T.Prototype, T.Kind, CapLen);
        for I := 0 to CapLen - 1 do
          if I = StartPos then
            Res.SetElement(I, V)
          else
            Res.SetElement(I, T.GetElement(I));
        Result := Res;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

procedure TJSTypedArrays.DefineNative(AObject: TJSObject; const AName: AnsiString;
  ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    AUserData);
  AObject.DefineDataProperty(UnicodeString(AName), Fn, True, False, True);
end;

procedure TJSTypedArrays.DefineGlobal(const AName: AnsiString;
  AValue: TJSValue);
begin
  FGlobal.DefineDataProperty(UnicodeString(AName), AValue, True, False, True);
end;

function TJSTypedArrays.NewConstructor(const AName: AnsiString;
  ACallback: TJSFunctionCallback; APrototype: TJSObject;
  ALength: Integer; ADefer: Boolean): TJSFunction;
begin
  Result := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    nil);
  Result.IsConstructor := True;
  Result.DeferPrototypeLookup := ADefer;
  Result.DefineDataProperty('prototype', APrototype, False, False, False);
  APrototype.DefineDataProperty('constructor', Result, True, False, True);
end;

procedure TJSTypedArrays.SetupArrayBuffer;
var
  Fn, Ctor: TJSFunction;
begin
  FArrayBufferPrototype := FHeap.NewObjectWithClass(FHeap.ObjectPrototype,
    'ArrayBuffer');
  FHeap.ArrayBufferPrototype := FArrayBufferPrototype;
  FArrayBufferPrototype.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('ArrayBuffer'), False, False, True);
  Fn := FHeap.NewNativeFunction('get byteLength', 0, @ArrayBufferGetter, nil);
  FArrayBufferPrototype.DefineAccessorProperty('byteLength', Fn, nil, False,
    True);
  Fn := FHeap.NewNativeFunction('get maxByteLength', 0, @ArrayBufferGetter,
    Pointer(PtrInt(1)));
  FArrayBufferPrototype.DefineAccessorProperty('maxByteLength', Fn, nil, False,
    True);
  Fn := FHeap.NewNativeFunction('get resizable', 0, @ArrayBufferGetter,
    Pointer(PtrInt(2)));
  FArrayBufferPrototype.DefineAccessorProperty('resizable', Fn, nil, False,
    True);
  Fn := FHeap.NewNativeFunction('get detached', 0, @ArrayBufferGetter,
    Pointer(PtrInt(3)));
  FArrayBufferPrototype.DefineAccessorProperty('detached', Fn, nil, False,
    True);
  DefineNative(FArrayBufferPrototype, 'slice', @ArrayBufferCallback, 2,
    Pointer(PtrInt(Ord(aboSlice))));
  DefineNative(FArrayBufferPrototype, 'resize', @ArrayBufferCallback, 1,
    Pointer(PtrInt(Ord(aboResize))));
  DefineNative(FArrayBufferPrototype, 'transfer', @ArrayBufferCallback, 0,
    Pointer(PtrInt(Ord(aboTransfer))));
  DefineNative(FArrayBufferPrototype, 'transferToFixedLength',
    @ArrayBufferCallback, 0, Pointer(PtrInt(Ord(aboTransferToFixed))));
  Ctor := NewConstructor('ArrayBuffer', @ArrayBufferConstructor,
    FArrayBufferPrototype, 1, True);
  DefineNative(Ctor, 'isView', @ArrayBufferIsView, 1, nil);
  Fn := FHeap.NewNativeFunction('get [Symbol.species]', 0,
    @ArrayBufferSpeciesGetter, nil);
  Ctor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue, Fn, nil, False,
    True);
  DefineGlobal('ArrayBuffer', Ctor);
end;

function TJSTypedArrays.SharedArrayBufferConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Len, MaxLen: Int64;
  Data: TJSSharedBufferData;
  P: TJSObject;
  Opt, V: TJSValue;
  Growable: Boolean;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: SharedArrayBuffer requires new', nil, 0, 0);
  if (AArgs = nil) or (AArgs.Count = 0) then
    Len := 0
  else
    Len := ToIndexValue(AArgs.ValueAt(0));
  MaxLen := Len;
  Growable := False;
  if (AArgs <> nil) and (AArgs.Count > 1) and AArgs.ValueAt(1).IsObject then
  begin
    Opt := AArgs.ValueAt(1);
    V := TJSObject(Opt).Get('maxByteLength');
    if not V.IsUndefined then
    begin
      MaxLen := ToIndexValue(V);
      if MaxLen < Len then
        raise EJSThrow.Create('RangeError: maxByteLength is smaller than length',
          nil, 0, 0);
      if MaxLen > (Int64(1) shl 40) then
        raise EJSThrow.Create('RangeError: SharedArrayBuffer is too large',
          nil, 0, 0);
      Growable := True;
    end;
  end;
  // Создание объекта (и чтение newTarget.prototype) по спецификации идёт
  // раньше выделения Data Block, поэтому практический лимит длины проверяем
  // после PrototypeForNewTarget.
  // EN: Object creation (and newTarget.prototype lookup) precedes Data Block
  // allocation, so the practical length cap is checked after that lookup.
  P := PrototypeForNewTarget(FSharedArrayBufferPrototype);
  if Len > (Int64(1) shl 40) then
    raise EJSThrow.Create('RangeError: SharedArrayBuffer is too large', nil, 0, 0);
  Data := TJSSharedBufferData.Create(Len, MaxLen, Growable);
  try
    Result := TJSArrayBuffer.CreateShared(FHeap, P, Data);
    FHeap.Register(Result);
  finally
    Data.Release;
  end;
end;

// Парная блокировка backing store-ов в детерминированном порядке.
// EN: Pairwise backing-store locking in deterministic address order.
procedure LockSharedPair(A, B: TJSArrayBuffer);
var
  SA, SB: TJSSharedBufferData;
begin
  SA := A.SharedData;
  SB := B.SharedData;
  if (SA <> nil) and (SB <> nil) and (PtrUInt(SA) > PtrUInt(SB)) then
  begin
    B.LockShared;
    A.LockShared;
  end
  else
  begin
    A.LockShared;
    B.LockShared;
  end;
end;

procedure UnlockSharedPair(A, B: TJSArrayBuffer);
var
  SA, SB: TJSSharedBufferData;
begin
  SA := A.SharedData;
  SB := B.SharedData;
  if (SA <> nil) and (SB <> nil) and (PtrUInt(SA) > PtrUInt(SB)) then
  begin
    A.UnlockShared;
    B.UnlockShared;
  end
  else
  begin
    B.UnlockShared;
    A.UnlockShared;
  end;
end;

function TJSTypedArrays.SharedArrayBufferGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSArrayBuffer) or
    (TJSArrayBuffer(AThis).SharedData = nil) then
    raise EJSThrow.Create(
      'TypeError: SharedArrayBuffer getter on incompatible receiver', nil, 0, 0);
  case PtrInt(AUserData) of
    1: Result := FHeap.NewNumber(TJSArrayBuffer(AThis).MaxByteLength);
    2: Result := FHeap.NewBoolean(TJSArrayBuffer(AThis).Growable);
  else
    Result := FHeap.NewNumber(TJSArrayBuffer(AThis).ByteLength);
  end;
end;

function TJSTypedArrays.SharedArrayBufferCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  B: TJSArrayBuffer;
  StartPos, EndPos, Len: Int64;
begin
  if not (AThis is TJSArrayBuffer) or
    (TJSArrayBuffer(AThis).SharedData = nil) then
    raise EJSThrow.Create(
      'TypeError: SharedArrayBuffer method on incompatible receiver',
      nil, 0, 0);
  B := TJSArrayBuffer(AThis);
  if PtrInt(AUserData) = 1 then
  begin
    if (AArgs = nil) or (AArgs.Count = 0) then
      B.GrowShared(ToIndexValue(FHeap.Undefined))
    else
      B.GrowShared(ToIndexValue(AArgs.ValueAt(0)));
    Exit(FHeap.Undefined);
  end;
  if PtrInt(AUserData) <> 0 then
    raise EJSThrow.Create('TypeError: SharedArrayBuffer method is not supported',
      nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    StartPos := ToIntegerValue(AArgs.ValueAt(0))
  else
    StartPos := 0;
  if (AArgs <> nil) and (AArgs.Count > 1) and
    (not AArgs.ValueAt(1).IsUndefined) then
    EndPos := ToIntegerValue(AArgs.ValueAt(1))
  else
    EndPos := B.ByteLength;
  if StartPos < 0 then
    Inc(StartPos, B.ByteLength);
  if EndPos < 0 then
    Inc(EndPos, B.ByteLength);
  if StartPos < 0 then StartPos := 0;
  if EndPos < 0 then EndPos := 0;
  if StartPos > B.ByteLength then StartPos := B.ByteLength;
  if EndPos > B.ByteLength then EndPos := B.ByteLength;
  if EndPos < StartPos then EndPos := StartPos;
  Len := EndPos - StartPos;
  Result := SharedArrayBufferSpecies(B, Len);
  if Len > 0 then
  begin
    // Копируем под lock обоих store-ов (порядок по адресу исключает
    // взаимную блокировку при slice между двумя shared-буферами).
    // EN: Copy under both store locks (address order prevents deadlock when
    // slicing between two shared buffers).
    LockSharedPair(B, TJSArrayBuffer(Result));
    try
      if (B.Bytes <> nil) and (TJSArrayBuffer(Result).Bytes <> nil) then
        Move(B.Bytes[StartPos], TJSArrayBuffer(Result).Bytes[0], Len);
    finally
      UnlockSharedPair(B, TJSArrayBuffer(Result));
    end;
  end;
end;

procedure TJSTypedArrays.SetupSharedArrayBuffer;
var
  Fn, Ctor: TJSFunction;
begin
  FSharedArrayBufferPrototype := FHeap.NewObjectWithClass(FHeap.ObjectPrototype,
    'SharedArrayBuffer');
  FHeap.CurrentRealm.SharedArrayBufferPrototype := FSharedArrayBufferPrototype;
  FSharedArrayBufferPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('SharedArrayBuffer'),
    False, False, True);
  Fn := FHeap.NewNativeFunction('get byteLength', 0,
    @SharedArrayBufferGetter, Pointer(PtrInt(0)));
  FSharedArrayBufferPrototype.DefineAccessorProperty('byteLength', Fn, nil,
    False, True);
  Fn := FHeap.NewNativeFunction('get maxByteLength', 0,
    @SharedArrayBufferGetter, Pointer(PtrInt(1)));
  FSharedArrayBufferPrototype.DefineAccessorProperty('maxByteLength', Fn, nil,
    False, True);
  Fn := FHeap.NewNativeFunction('get growable', 0,
    @SharedArrayBufferGetter, Pointer(PtrInt(2)));
  FSharedArrayBufferPrototype.DefineAccessorProperty('growable', Fn, nil,
    False, True);
  DefineNative(FSharedArrayBufferPrototype, 'slice', @SharedArrayBufferCallback,
    2, Pointer(PtrInt(0)));
  DefineNative(FSharedArrayBufferPrototype, 'grow', @SharedArrayBufferCallback,
    1, Pointer(PtrInt(1)));
  Ctor := NewConstructor('SharedArrayBuffer', @SharedArrayBufferConstructor,
    FSharedArrayBufferPrototype, 1, True);
  Fn := FHeap.NewNativeFunction('get [Symbol.species]', 0,
    @ArrayBufferSpeciesGetter, nil);
  Ctor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue, Fn, nil, False,
    True);
  DefineGlobal('SharedArrayBuffer', Ctor);
end;

procedure TJSTypedArrays.SetupDataView;
var
  Fn, Ctor: TJSFunction;
  P: TJSObject;
begin
  P := FHeap.NewObjectWithClass(FHeap.ObjectPrototype, 'DataView');
  FDataViewPrototype := P;
  FHeap.DataViewPrototype := P;
  FHeap.CurrentRealm.DataViewPrototype := P;
  P.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('DataView'), False, False, True);
  Fn := FHeap.NewNativeFunction('get buffer', 0, @DataViewGetter,
    Pointer(PtrInt(0)));
  P.DefineAccessorProperty('buffer', Fn, nil, False, True);
  Fn := FHeap.NewNativeFunction('get byteLength', 0, @DataViewGetter,
    Pointer(PtrInt(1)));
  P.DefineAccessorProperty('byteLength', Fn, nil, False, True);
  Fn := FHeap.NewNativeFunction('get byteOffset', 0, @DataViewGetter,
    Pointer(PtrInt(2)));
  P.DefineAccessorProperty('byteOffset', Fn, nil, False, True);
  DefineNative(P, 'getInt8', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetInt8))));
  DefineNative(P, 'getUint8', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetUint8))));
  DefineNative(P, 'getInt16', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetInt16))));
  DefineNative(P, 'getUint16', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetUint16))));
  DefineNative(P, 'getInt32', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetInt32))));
  DefineNative(P, 'getUint32', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetUint32))));
  DefineNative(P, 'getFloat16', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetFloat16))));
  DefineNative(P, 'getFloat32', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetFloat32))));
  DefineNative(P, 'getFloat64', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetFloat64))));
  DefineNative(P, 'getBigInt64', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetBigInt64))));
  DefineNative(P, 'getBigUint64', @DataViewCallback, 1,
    Pointer(PtrInt(Ord(dvoGetBigUint64))));
  DefineNative(P, 'setInt8', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetInt8))));
  DefineNative(P, 'setUint8', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetUint8))));
  DefineNative(P, 'setInt16', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetInt16))));
  DefineNative(P, 'setUint16', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetUint16))));
  DefineNative(P, 'setInt32', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetInt32))));
  DefineNative(P, 'setUint32', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetUint32))));
  DefineNative(P, 'setFloat16', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetFloat16))));
  DefineNative(P, 'setFloat32', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetFloat32))));
  DefineNative(P, 'setFloat64', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetFloat64))));
  DefineNative(P, 'setBigInt64', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetBigInt64))));
  DefineNative(P, 'setBigUint64', @DataViewCallback, 2,
    Pointer(PtrInt(Ord(dvoSetBigUint64))));
  Ctor := NewConstructor('DataView', @DataViewConstructor, P, 1, True);
  DefineGlobal('DataView', Ctor);
end;

procedure TJSTypedArrays.SetupTypedArrays;
var
  Kind: TJSTypedArrayKind;
  P: TJSObject;
  Ctor, Fn: TJSFunction;
begin
  P := FHeap.NewObjectWithClass(FHeap.ObjectPrototype, 'TypedArray');
  FTypedArrayPrototype := P;
  FHeap.TypedArrayPrototype := P;
  FHeap.CurrentRealm.TypedArrayPrototype := P;
  FTypedArrayCtor := FHeap.NewNativeFunction('TypedArray', 0,
    @TypedArrayConstructor, Pointer(PtrInt(-1)));
  FTypedArrayCtor.IsConstructor := True;
  FTypedArrayCtor.DefineDataProperty('prototype', P, False, False, False);
  P.DefineDataProperty('constructor', FTypedArrayCtor, True, False, True);
  Fn := FHeap.NewNativeFunction('get [Symbol.toStringTag]', 0,
    @TypedArrayToStringTagGetter, nil);
  P.DefineAccessorProperty(FHeap.SymbolToStringTag.StringValue, Fn, nil, False,
    True);
  FHeap.CurrentRealm.TypedArrayCtor := FTypedArrayCtor;
  Fn := FHeap.NewNativeFunction('get buffer', 0, @TypedArrayGetter,
    Pointer(PtrInt(Ord(tagBuffer))));
  P.DefineAccessorProperty('buffer', Fn, nil, False, True);
  Fn := FHeap.NewNativeFunction('get byteLength', 0, @TypedArrayGetter,
    Pointer(PtrInt(Ord(tagByteLength))));
  P.DefineAccessorProperty('byteLength', Fn, nil, False, True);
  Fn := FHeap.NewNativeFunction('get byteOffset', 0, @TypedArrayGetter,
    Pointer(PtrInt(Ord(tagByteOffset))));
  P.DefineAccessorProperty('byteOffset', Fn, nil, False, True);
  Fn := FHeap.NewNativeFunction('get length', 0, @TypedArrayGetter,
    Pointer(PtrInt(Ord(tagLength))));
  P.DefineAccessorProperty('length', Fn, nil, False, True);

  DefineNative(P, 'set', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoSet))));
  DefineNative(P, 'subarray', @TypedArrayCallback, 2,
    Pointer(PtrInt(Ord(taoSubarray))));
  DefineNative(P, 'slice', @TypedArrayCallback, 2,
    Pointer(PtrInt(Ord(taoSlice))));
  DefineNative(P, 'map', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoMap))));
  DefineNative(P, 'filter', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoFilter))));
  DefineNative(P, 'forEach', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoForEach))));
  DefineNative(P, 'every', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoEvery))));
  DefineNative(P, 'some', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoSome))));
  DefineNative(P, 'reduce', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoReduce))));
  DefineNative(P, 'reduceRight', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoReduceRight))));
  DefineNative(P, 'find', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoFind))));
  DefineNative(P, 'findIndex', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoFindIndex))));
  DefineNative(P, 'findLast', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoFindLast))));
  DefineNative(P, 'findLastIndex', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoFindLastIndex))));
  DefineNative(P, 'indexOf', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoIndexOf))));
  DefineNative(P, 'lastIndexOf', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoLastIndexOf))));
  DefineNative(P, 'includes', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoIncludes))));
  DefineNative(P, 'join', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoJoin))));
  P.DefineDataProperty('toString', FHeap.ArrayPrototype.Get('toString'), True,
    False, True);
  DefineNative(P, 'toLocaleString', @TypedArrayCallback, 0,
    Pointer(PtrInt(Ord(taoToLocaleString))));
  DefineNative(P, 'reverse', @TypedArrayCallback, 0,
    Pointer(PtrInt(Ord(taoReverse))));
  DefineNative(P, 'sort', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoSort))));
  DefineNative(P, 'fill', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoFill))));
  DefineNative(P, 'copyWithin', @TypedArrayCallback, 2,
    Pointer(PtrInt(Ord(taoCopyWithin))));
  DefineNative(P, 'at', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoAt))));
  Fn := FHeap.NewNativeFunction('values', 0, @TypedArrayCallback,
    Pointer(PtrInt(Ord(taoValues))));
  P.DefineDataProperty('values', Fn, True, False, True);
  P.DefineDataProperty(FHeap.SymbolIterator.StringValue, Fn, True, False, True);
  DefineNative(P, 'keys', @TypedArrayCallback, 0,
    Pointer(PtrInt(Ord(taoKeys))));
  DefineNative(P, 'entries', @TypedArrayCallback, 0,
    Pointer(PtrInt(Ord(taoEntries))));
  DefineNative(P, 'toReversed', @TypedArrayCallback, 0,
    Pointer(PtrInt(Ord(taoToReversed))));
  DefineNative(P, 'toSorted', @TypedArrayCallback, 1,
    Pointer(PtrInt(Ord(taoToSorted))));
  DefineNative(P, 'with', @TypedArrayCallback, 2,
    Pointer(PtrInt(Ord(taoWith))));
  DefineNative(FTypedArrayCtor, 'from', @TypedArrayStaticCallback, 1,
    Pointer(PtrInt(0)));
  DefineNative(FTypedArrayCtor, 'of', @TypedArrayStaticCallback, 0,
    Pointer(PtrInt(1)));
  Fn := FHeap.NewNativeFunction('get [Symbol.species]', 0,
    @ArrayBufferSpeciesGetter, nil);
  FTypedArrayCtor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue, Fn,
    nil, False, True);
  for Kind := Low(TJSTypedArrayKind) to High(TJSTypedArrayKind) do
  begin
    P := FHeap.NewObjectWithClass(FTypedArrayPrototype, KindName(Kind));
    FPrototypes[Kind] := P;
    P.DefineDataProperty('BYTES_PER_ELEMENT', FHeap.NewNumber(KindBytes(Kind)),
      False, False, False);
    Ctor := NewConstructor(KindName(Kind), @TypedArrayConstructor, P, 3, True);
    Ctor.UserData := Pointer(PtrInt(Ord(Kind)));
    Ctor.Prototype := FTypedArrayCtor;
    Ctor.DefineDataProperty('BYTES_PER_ELEMENT',
      FHeap.NewNumber(KindBytes(Kind)), False, False, False);
    FConstructors[Kind] := Ctor;
    DefineGlobal(KindName(Kind), Ctor);
    FHeap.CurrentRealm.TypedArrayPrototypes.AddValue(P);
    FHeap.CurrentRealm.TypedArrayConstructors.AddValue(Ctor);
  end;
  P := FPrototypes[takUint8];
  Ctor := FConstructors[takUint8];
  DefineNative(Ctor, 'fromBase64', @Uint8ArrayStaticCallback, 1,
    Pointer(PtrInt(Ord(u8FromBase64))));
  DefineNative(Ctor, 'fromHex', @Uint8ArrayStaticCallback, 1,
    Pointer(PtrInt(Ord(u8FromHex))));
  DefineNative(P, 'toBase64', @Uint8ArrayCallback, 0,
    Pointer(PtrInt(Ord(u8ToBase64))));
  DefineNative(P, 'toHex', @Uint8ArrayCallback, 0,
    Pointer(PtrInt(Ord(u8ToHex))));
  DefineNative(P, 'setFromBase64', @Uint8ArrayCallback, 1,
    Pointer(PtrInt(Ord(u8SetFromBase64))));
  DefineNative(P, 'setFromHex', @Uint8ArrayCallback, 1,
    Pointer(PtrInt(Ord(u8SetFromHex))));
end;

procedure TJSTypedArrays.MarkRoots(AHeap: TJSHeap);
var
  Kind: TJSTypedArrayKind;
begin
  AHeap.MarkValue(FArrayBufferPrototype);
  AHeap.MarkValue(FSharedArrayBufferPrototype);
  AHeap.MarkValue(FDataViewPrototype);
  AHeap.MarkValue(FTypedArrayPrototype);
  AHeap.MarkValue(FTypedArrayCtor);
  for Kind := Low(TJSTypedArrayKind) to High(TJSTypedArrayKind) do
  begin
    AHeap.MarkValue(FPrototypes[Kind]);
    AHeap.MarkValue(FConstructors[Kind]);
  end;
end;

procedure TJSTypedArrays.Setup;
begin
  SetupArrayBuffer;
  SetupSharedArrayBuffer;
  SetupDataView;
  SetupTypedArrays;
end;


procedure GetBase64DecodeOptions(const AOptions: TJSValue;
  out AUrl: Boolean; out AMode: TBase64LastChunk);
var
  Obj: TJSObject;
  V: TJSValue;
  S: UnicodeString;
begin
  AUrl := False;
  AMode := b64Loose;
  if AOptions.IsUndefined then
    Exit;
  if not AOptions.IsObject then
    raise EJSThrow.Create('TypeError: options must be an object', nil, 0, 0);
  Obj := TJSObject(AOptions);
  V := Obj.Get('alphabet');
  if not V.IsUndefined then
  begin
    if not V.IsString then
      raise EJSThrow.Create('TypeError: invalid alphabet option', nil, 0, 0);
    S := V.StringValue;
    if S = 'base64' then
      AUrl := False
    else if S = 'base64url' then
      AUrl := True
    else
      raise EJSThrow.Create('TypeError: invalid alphabet option', nil, 0, 0);
  end;
  V := Obj.Get('lastChunkHandling');
  if not V.IsUndefined then
  begin
    if not V.IsString then
      raise EJSThrow.Create('TypeError: invalid lastChunkHandling option', nil, 0, 0);
    S := V.StringValue;
    if S = 'loose' then
      AMode := b64Loose
    else if S = 'strict' then
      AMode := b64Strict
    else if S = 'stop-before-partial' then
      AMode := b64StopBeforePartial
    else
      raise EJSThrow.Create('TypeError: invalid lastChunkHandling option', nil, 0, 0);
  end;
end;

procedure GetBase64EncodeOptions(const AOptions: TJSValue; out AUrl,
  AOmitPadding: Boolean);
var
  Obj: TJSObject;
  V: TJSValue;
  S: UnicodeString;
begin
  AUrl := False;
  AOmitPadding := False;
  if AOptions.IsUndefined then
    Exit;
  if not AOptions.IsObject then
    raise EJSThrow.Create('TypeError: options must be an object', nil, 0, 0);
  Obj := TJSObject(AOptions);
  V := Obj.Get('alphabet');
  if not V.IsUndefined then
  begin
    if not V.IsString then
      raise EJSThrow.Create('TypeError: invalid alphabet option', nil, 0, 0);
    S := V.StringValue;
    if S = 'base64' then
      AUrl := False
    else if S = 'base64url' then
      AUrl := True
    else
      raise EJSThrow.Create('TypeError: invalid alphabet option', nil, 0, 0);
  end;
  AOmitPadding := Obj.Get('omitPadding').ToBoolean;
end;

function TJSTypedArrays.Uint8ArrayStaticCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: TUint8ArrayOp;
  OptVal: TJSValue;
  S: UnicodeString;
  Bytes: PByte;
  Len, ReadCount, Written: Int64;
  Url, Omit: Boolean;
  Mode: TBase64LastChunk;
  // Intrinsic %Uint8Array.prototype%: receiver игнорируется по спецификации.
  // EN: Intrinsic %Uint8Array.prototype%: the receiver is ignored per spec.
  P: TJSObject;
begin
  Op := TUint8ArrayOp(PtrInt(AUserData));
  P := FPrototypes[takUint8];
  if (AArgs = nil) or (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsString) then
    raise EJSThrow.Create('TypeError: argument must be a string', nil, 0, 0);
  S := AArgs.ValueAt(0).StringValue;
  OptVal := ArgAt(AArgs, 1, FHeap.Undefined);
  if Op = u8FromBase64 then
  begin
    GetBase64DecodeOptions(OptVal, Url, Mode);
    Len := ((Length(S) + 3) div 4) * 3 + 3;
    if Len > 0 then
      GetMem(Bytes, Len)
    else
      Bytes := nil;
    try
      if not FromBase64Impl(S, Url, Mode, Len, Bytes, ReadCount, Written) then
        raise EJSThrow.Create('SyntaxError: invalid base64 string', nil, 0, 0);
      Result := NewTypedArrayByLength(P, takUint8, Written);
      if Written > 0 then
        Move(Bytes[0], TJSTypedArray(Result).Buffer.Bytes[0], Written);
    finally
      if Bytes <> nil then
        FreeMem(Bytes);
    end;
    Exit;
  end;
  // fromHex
  Len := Length(S) div 2;
  if Len > 0 then
    GetMem(Bytes, Len)
  else
    Bytes := nil;
  try
    if not FromHexImpl(S, Len, Bytes, ReadCount, Written) then
      raise EJSThrow.Create('SyntaxError: invalid hex string', nil, 0, 0);
    Result := NewTypedArrayByLength(P, takUint8, Written);
    if Written > 0 then
      Move(Bytes[0], TJSTypedArray(Result).Buffer.Bytes[0], Written);
  finally
    if Bytes <> nil then
      FreeMem(Bytes);
  end;
end;

function TJSTypedArrays.Uint8ArrayCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  T: TJSTypedArray;
  Op: TUint8ArrayOp;
  S: UnicodeString;
  Url, Omit: Boolean;
  Mode: TBase64LastChunk;
  OptVal, Arg0: TJSValue;
  ReadCount, Written, MaxLen: Int64;
  Dest: PByte;
  ResultObj: TJSObject;
begin
  if not (AThis is TJSTypedArray) or (TJSTypedArray(AThis).Kind <> takUint8) then
    raise EJSThrow.Create('TypeError: Uint8Array method on incompatible receiver',
      nil, 0, 0);
  T := TJSTypedArray(AThis);
  Op := TUint8ArrayOp(PtrInt(AUserData));
  if (Op = u8ToBase64) or (Op = u8ToHex) then
  begin
    if Op = u8ToHex then
    begin
      if T.Buffer.Detached then
        raise EJSThrow.Create('TypeError: typed array is detached', nil, 0, 0);
      T.Buffer.LockShared;
      try
        Exit(FHeap.NewString(HexEncode(T.Buffer.Bytes, T.ByteOffset,
          T.LengthValue)));
      finally
        T.Buffer.UnlockShared;
      end;
    end;
    // Порядок важен: getters опций выполняются до проверки detached.
    // EN: Order matters: option getters run before the detached check.
    GetBase64EncodeOptions(ArgAt(AArgs, 0, FHeap.Undefined), Url, Omit);
    if T.Buffer.Detached then
      raise EJSThrow.Create('TypeError: typed array is detached', nil, 0, 0);
    T.Buffer.LockShared;
    try
      Exit(FHeap.NewString(EncodeBase64(T.Buffer.Bytes, T.ByteOffset,
        T.LengthValue, Url, Omit)));
    finally
      T.Buffer.UnlockShared;
    end;
  end;
  if (AArgs = nil) or (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsString) then
    raise EJSThrow.Create('TypeError: argument must be a string', nil, 0, 0);
  S := AArgs.ValueAt(0).StringValue;
  OptVal := ArgAt(AArgs, 1, FHeap.Undefined);
  if Op = u8SetFromBase64 then
    GetBase64DecodeOptions(OptVal, Url, Mode);
  // Options getters могут отсоединить buffer — проверка после них.
  // EN: Option getters may detach the buffer — check after them.
  if T.Buffer.Detached then
    raise EJSThrow.Create('TypeError: typed array is detached', nil, 0, 0);
  T.Buffer.LockShared;
  try
    MaxLen := T.LengthValue;
    Dest := nil;
    if (MaxLen > 0) and (T.Buffer.Bytes <> nil) then
      Dest := T.Buffer.Bytes + T.ByteOffset;
    if Op = u8SetFromBase64 then
    begin
      if not FromBase64Impl(S, Url, Mode, MaxLen, Dest, ReadCount, Written) then
        raise EJSThrow.Create('SyntaxError: invalid base64 string', nil, 0, 0);
    end
    else
    begin
      if not FromHexImpl(S, MaxLen, Dest, ReadCount, Written) then
        raise EJSThrow.Create('SyntaxError: invalid hex string', nil, 0, 0);
    end;
  finally
    T.Buffer.UnlockShared;
  end;
  ResultObj := FHeap.NewObject(FHeap.ObjectPrototype);
  ResultObj.DefineDataProperty('read', FHeap.NewNumber(ReadCount), True, True,
    True);
  ResultObj.DefineDataProperty('written', FHeap.NewNumber(Written), True, True,
    True);
  Result := ResultObj;
end;

end.
