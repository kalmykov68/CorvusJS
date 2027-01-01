unit jscollections;
{$mode objfpc}{$H+}

{ jscollections — ES2015 Map/Set/WeakMap/WeakSet.
  Per-realm: Map/Set/WeakMap/WeakSet прототипы создаются в Setup каждого realm и регистрируются в TJSRealm.
  Per-realm: Map/Set/WeakMap/WeakSet prototypes are created by each realm Setup and registered in TJSRealm.
  Назначение: нативные коллекции поверх TList; Map/Set поддерживают
  SameValueZero, size, forEach и iterator protocol, WeakMap/WeakSet допускают
  object/symbol-ключи; weak-ключи не трассируются, значения WeakMap
  помечаются через ephemeron-fixpoint GC только при живом ключе, а мёртвые
  записи чистятся после mark-фазы.
  Устройство: TJSCollectionObject хранит TJSMapEntryList; TJSCollectionIterator
  (наследник TJSBuiltinIterator) ссылается на коллекцию/индекс, хранит
  канонический next своего realm и реализует TryStepDirect без обёртки
  {value, done} (для entries создаётся только пара [key, value]). Конструкторы
  вызывают adder с прототипа
  (`set`/`add`) и закрывают итератор при его ошибке; forEach учитывает
  удаление/добавление записей callback-ом. ES2025 Set-операции с `has()`-путём
  обходят this живо (удаление ещё не посещённых элементов учитывается), а
  Map.groupBy сохраняет исходную ошибку callback-а, если return() итератора
  тоже бросает. Global-состояния нет: все реестры и фабрики принадлежат
  TJSCollections экземпляра движка.
  Связи: создаётся jsengine после jsstdlib; использует jscore/jsvm; weak-pruning
  вызывается из TJSHeap.CollectGarbage через TJSObject.PruneWeakEntries.
  EN: Purpose: native ES2015 collections on TList; Map/Set support SameValueZero,
  EN: size/forEach/iterator protocol; WeakMap/WeakSet accept object/symbol
  keys; object keys are untraced and pruned by GC.
  EN: Design: TJSCollectionObject owns TJSMapEntryList; TJSCollectionIterator
  EN: (a TJSBuiltinIterator) holds collection/index, its realm's canonical next
  EN: and TryStepDirect without a {value, done} wrapper (entries still allocate
  EN: the [key, value] pair). Constructors call the prototype adder
  EN: (`set`/`add`) and close the iterator on its error; forEach tolerates
  EN: deletion/addition by the callback. No global state.
  EN: Links: created by jsengine after jsstdlib; weak pruning is invoked by
  EN: TJSHeap.CollectGarbage via TJSObject.PruneWeakEntries. }

interface

uses
  SysUtils, Classes, Math, jscore, jsvm;

type
  TJSCollectionKind = (ckMap, ckSet, ckWeakMap, ckWeakSet);
  TJSCollectionIterKind = (cikKeys, cikValues, cikEntries);

  TJSMapEntry = class
  public
    Key: TJSValue;
    Value: TJSValue;
    Serial: Int64;
    Index: Integer;
    constructor Create(const AKey, AValue: TJSValue);
  end;

  TJSMapEntryBucket = class(TList)
  public
    function FindEntry(const AKey: TJSValue): TJSMapEntry;
  end;

  TJSMapEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSMapEntry;
    procedure AddEntry(AEntry: TJSMapEntry);
  end;

  TJSCollectionIterator = class(TJSBuiltinIterator)
  public
    Collection: TJSValue;
    Index: Integer;
    IterKind: TJSCollectionIterKind;
    IsMapKind: Boolean;
    Done: Boolean;
    constructor Create(AHeap: TJSHeap; const ACollection: TJSValue;
      AIterKind: TJSCollectionIterKind; APrototype: TJSObject;
      AIsMapKind: Boolean);
    function TryStepDirect(AHeap: TJSHeap; out ADone: Boolean;
      out AValue: TJSValue): Boolean; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSCollectionObject = class(TJSObject)
  private
    FKind: TJSCollectionKind;
    FEntries: TJSMapEntryList;
    FBuckets: TList;
    FNextSerial: Int64;
    function HashKey(const AKey: TJSValue): LongWord;
    function BucketFor(const AKey: TJSValue): TJSMapEntryBucket;
    procedure Rehash;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      AKind: TJSCollectionKind; const AClassName: UnicodeString);
    destructor Destroy; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
    function MarkWeakEphemerons(AHeap: TJSHeap): Boolean; override;
    procedure PruneWeakEntries; override;
    function FindIndex(const AKey: TJSValue): Integer;
    function IndexOfSerial(ASerial: Int64): Integer;
    function EntryAt(AIndex: Integer): TJSMapEntry;
    function EntryCount: Integer;
    procedure AddEntry(const AKey, AValue: TJSValue);
    procedure RemoveAt(AIndex: Integer);
    procedure ClearEntries;
    property Kind: TJSCollectionKind read FKind;
  end;

  TJSCollections = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FVM: TJSVM;
    FMapPrototype, FSetPrototype, FWeakMapPrototype, FWeakSetPrototype: TJSObject;
    function MapConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SetConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function WeakMapConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function WeakSetConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function MapCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function MapGroupBy(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SetCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function WeakMapCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function WeakSetCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IteratorCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IteratorNext(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IteratorSelf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SizeGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SpeciesGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineNative(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
    function NewConstructor(const AName: AnsiString;
      ACallback: TJSFunctionCallback; APrototype: TJSObject;
      ALength: Integer): TJSFunction;
    function NewCollection(AKind: TJSCollectionKind;
      const AClassName: AnsiString; AUseNewTarget: Boolean): TJSCollectionObject;
    function NewIterator(const ACollection: TJSValue;
      AIterKind: TJSCollectionIterKind): TJSObject;
    procedure AddIterable(ACollection: TJSCollectionObject;
      const AValue: TJSValue; AIsMap: Boolean);
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
    procedure Setup;
    // GC-корни прототипов Map/Set/WeakMap/WeakSet: support использует их при
    // создании коллекций, даже если глобальные конструкторы удалены/заменены.
    // EN: GC roots for Map/Set/WeakMap/WeakSet prototypes: support uses them
    // when constructing collections even if globals are deleted/replaced.
    procedure MarkRoots(AHeap: TJSHeap);
  end;

implementation

function ArgAt(AArgs: TJSValueList; AIndex: Integer;
  ADefault: TJSValue): TJSValue;
begin
  if (AArgs <> nil) and (AIndex >= 0) and (AIndex < AArgs.Count) then
    Result := AArgs.ValueAt(AIndex)
  else
    Result := ADefault;
end;

// SameValueZero: NaN равен NaN, +0 равен -0.
// EN: SameValueZero: NaN equals NaN, +0 equals -0.
function CollectionSameValueZero(A, B: TJSValue): Boolean;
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

constructor TJSMapEntry.Create(const AKey, AValue: TJSValue);
begin
  inherited Create;
  Key := AKey;
  Value := AValue;
  Serial := 0;
  Index := -1;
end;

function TJSMapEntryList.EntryAt(AIndex: Integer): TJSMapEntry;
begin
  Result := TJSMapEntry(Items[AIndex]);
end;

procedure TJSMapEntryList.AddEntry(AEntry: TJSMapEntry);
begin
  inherited Add(Pointer(AEntry));
end;

constructor TJSCollectionIterator.Create(AHeap: TJSHeap;
  const ACollection: TJSValue; AIterKind: TJSCollectionIterKind;
  APrototype: TJSObject; AIsMapKind: Boolean);
begin
  inherited Create(AHeap, APrototype, 'Collection Iterator');
  CanonicalNext := nil;
  Collection := ACollection;
  Index := 0;
  IterKind := AIterKind;
  IsMapKind := AIsMapKind;
  Done := False;
end;

// Прямой шаг Map/Set iterator без result-объекта {value, done}. Для entries
// по-прежнему создаётся требуемый спецификацией 2-элементный массив
// [key, value]. Мутации коллекции учитываются по текущему EntryCount/Index,
// как в IteratorNext.
// EN: Direct Map/Set iterator step without the {value, done} result object.
// Entries still allocate the spec-required two-element [key, value] array.
// Collection mutations use the current EntryCount/Index, as in IteratorNext.
function TJSCollectionIterator.TryStepDirect(AHeap: TJSHeap;
  out ADone: Boolean; out AValue: TJSValue): Boolean;
var
  C: TJSCollectionObject;
  E: TJSMapEntry;
  V: TJSValue;
  Pair: TJSArray;
begin
  Result := True;
  V := AHeap.Undefined;
  C := TJSCollectionObject(Collection);
  if (not Done) and (Index >= C.EntryCount) then
    Done := True;
  if not Done then
  begin
    E := C.EntryAt(Index);
    if C.Kind = ckSet then
    begin
      case IterKind of
        cikKeys, cikValues: V := E.Key;
        cikEntries:
          begin
            Pair := AHeap.NewArray(AHeap.ArrayPrototype);
            Pair.Put('0', E.Key, False);
            Pair.Put('1', E.Key, False);
            Pair.SetLengthValue(AHeap.NewNumber(2));
            V := Pair;
          end;
      end;
    end
    else
    begin
      case IterKind of
        cikKeys: V := E.Key;
        cikValues: V := E.Value;
        cikEntries:
          begin
            Pair := AHeap.NewArray(AHeap.ArrayPrototype);
            Pair.Put('0', E.Key, False);
            Pair.Put('1', E.Value, False);
            Pair.SetLengthValue(AHeap.NewNumber(2));
            V := Pair;
          end;
      end;
    end;
    Inc(Index);
  end;
  ADone := Done;
  AValue := V;
end;

procedure TJSCollectionIterator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Collection <> nil then
    AHeap.MarkValue(Collection);
end;

constructor TJSCollectionObject.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AKind: TJSCollectionKind; const AClassName: UnicodeString);
var
  I: Integer;
begin
  inherited Create(AHeap, APrototype, AClassName);
  FKind := AKind;
  FEntries := TJSMapEntryList.Create;
  FBuckets := TList.Create;
  for I := 0 to 15 do
    FBuckets.Add(Pointer(TJSMapEntryBucket.Create));
  FNextSerial := 0;
end;

destructor TJSCollectionObject.Destroy;
var
  I: Integer;
begin
  ClearEntries;
  for I := 0 to FBuckets.Count - 1 do
    TJSMapEntryBucket(FBuckets[I]).Free;
  FBuckets.Free;
  FEntries.Free;
  inherited Destroy;
end;

procedure TJSCollectionObject.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
  E: TJSMapEntry;
begin
  inherited TraceChildren(AHeap);
  // Weak-контейнер участвует в ephemeron-fixpoint текущей mark-фазы.
  // EN: A weak container participates in this mark phase's ephemeron fixpoint.
  if (FKind = ckWeakMap) or (FKind = ckWeakSet) then
    AHeap.RegisterWeakContainer(Self);
  for I := 0 to FEntries.Count - 1 do
  begin
    E := FEntries.EntryAt(I);
    // Map/Set сильно удерживают ключи. WeakMap/WeakSet ключи (object или
    // незарегистрированный Symbol) не трассируют. Map сильно удерживает
    // значения, а WeakMap-значение пометит MarkWeakEphemerons только после
    // того, как ключ уже помечен в fixpoint-цикле.
    // EN: Map/Set strongly retain keys. WeakMap/WeakSet keys (object or
    // unregistered Symbol) are not traced. Map strongly retains values, while
    // MarkWeakEphemerons marks a WeakMap value only once its key is marked in
    // the fixpoint loop.
    if (FKind = ckMap) or (FKind = ckSet) then
      AHeap.MarkValue(E.Key);
    if FKind = ckMap then
      AHeap.MarkValue(E.Value);
  end;
end;

// Помечает значения WeakMap для записей с уже помеченным ключом. Вызывается
// GC повторно до достижения неподвижной точки: новые значения могут через
// свои ссылки пометить ключи других WeakMap/WeakSet.
// EN: Marks WeakMap values whose key is already marked. Called repeatedly by
// GC until a fixpoint: newly marked values may reference keys of other
// WeakMap/WeakSet collections through their trace children.
function TJSCollectionObject.MarkWeakEphemerons(AHeap: TJSHeap): Boolean;
var
  I: Integer;
  E: TJSMapEntry;
begin
  Result := False;
  if FKind <> ckWeakMap then
    Exit;
  for I := 0 to FEntries.Count - 1 do
  begin
    E := FEntries.EntryAt(I);
    if (E.Key <> nil) and E.Key.IsMarked and
      (E.Value <> nil) and (not E.Value.IsMarked) then
    begin
      AHeap.MarkValue(E.Value);
      Result := True;
    end;
  end;
end;

// Удаляет записи с непомеченными ключами (object и незарегистрированный
// Symbol); вызывается GC до sweep после ephemeron-fixpoint.
// EN: Removes entries with unmarked keys (object and unregistered Symbol);
// called by GC before sweep after the ephemeron fixpoint.
procedure TJSCollectionObject.PruneWeakEntries;
var
  I: Integer;
  E: TJSMapEntry;
begin
  if (FKind <> ckWeakMap) and (FKind <> ckWeakSet) then
    Exit;
  for I := FEntries.Count - 1 downto 0 do
  begin
    E := FEntries.EntryAt(I);
    if (E.Key <> nil) and (not E.Key.IsMarked) then
    begin
      FEntries.Delete(I);
      E.Free;
    end;
  end;
end;

function TJSMapEntryBucket.FindEntry(const AKey: TJSValue): TJSMapEntry;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if CollectionSameValueZero(TJSMapEntry(Items[I]).Key, AKey) then
      Exit(TJSMapEntry(Items[I]));
  Result := nil;
end;

function TJSCollectionObject.HashKey(const AKey: TJSValue): LongWord;
var
  I: Integer;
  H: LongWord;
  Bits: QWord;
  D: Double;
  S: UnicodeString;
begin
  H := $811C9DC5;
  case AKey.Kind of
    jvkUndefined: H := H xor 1;
    jvkNull: H := H xor 2;
    jvkBoolean:
      if AKey.BoolValue then H := H xor 3 else H := H xor 4;
    jvkNumber:
      begin
        D := AKey.NumberValue;
        if IsNaN(D) or (D = 0) then
          Bits := 0
        else
          Move(D, Bits, SizeOf(D));
        H := (LongWord(Bits) xor LongWord(Bits shr 32)) * 16777619;
      end;
    jvkString, jvkBigInt:
      begin
        S := AKey.StringValue;
        for I := 1 to Length(S) do
          H := (H xor Ord(S[I])) * 16777619;
      end;
    jvkSymbol, jvkObject:
      begin
        Bits := PtrUInt(Pointer(AKey));
        H := LongWord(Bits) xor LongWord(Bits shr 32);
      end;
  end;
  Result := H;
end;

function TJSCollectionObject.BucketFor(const AKey: TJSValue): TJSMapEntryBucket;
begin
  Result := TJSMapEntryBucket(FBuckets[
    Integer(HashKey(AKey) and $7FFFFFFF) mod FBuckets.Count]);
end;

procedure TJSCollectionObject.Rehash;
var
  NewBuckets: TList;
  I: Integer;
  E: TJSMapEntry;
  B: TJSMapEntryBucket;
begin
  NewBuckets := TList.Create;
  try
    for I := 0 to FBuckets.Count * 2 - 1 do
    begin
      B := TJSMapEntryBucket.Create;
      NewBuckets.Add(Pointer(B));
    end;
    for I := 0 to FEntries.Count - 1 do
    begin
      E := FEntries.EntryAt(I);
      B := TJSMapEntryBucket(NewBuckets[
        Integer(HashKey(E.Key) and $7FFFFFFF) mod NewBuckets.Count]);
      B.Add(Pointer(E));
    end;
  except
    for I := 0 to NewBuckets.Count - 1 do
      TJSMapEntryBucket(NewBuckets[I]).Free;
    NewBuckets.Free;
    raise;
  end;
  for I := 0 to FBuckets.Count - 1 do
    TJSMapEntryBucket(FBuckets[I]).Free;
  FBuckets.Free;
  FBuckets := NewBuckets;
end;

function TJSCollectionObject.FindIndex(const AKey: TJSValue): Integer;
var
  E: TJSMapEntry;
begin
  E := BucketFor(AKey).FindEntry(AKey);
  if E = nil then
    Result := -1
  else
    Result := E.Index;
end;

function TJSCollectionObject.IndexOfSerial(ASerial: Int64): Integer;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do
    if FEntries.EntryAt(I).Serial = ASerial then
      Exit(I);
  Result := -1;
end;

function TJSCollectionObject.EntryAt(AIndex: Integer): TJSMapEntry;
begin
  Result := FEntries.EntryAt(AIndex);
end;

function TJSCollectionObject.EntryCount: Integer;
begin
  Result := FEntries.Count;
end;

procedure TJSCollectionObject.AddEntry(const AKey, AValue: TJSValue);
var
  E: TJSMapEntry;
  K: TJSValue;
begin
  // Map/Set нормализуют -0 в +0 (SameValueZero key canonicalization).
  // EN: Map/Set normalize -0 to +0 (SameValueZero key canonicalization).
  K := AKey;
  if K.IsNumber and (K.NumberValue = 0) then
    K := Heap.NewNumber(0);
  E := TJSMapEntry.Create(K, AValue);
  Inc(FNextSerial);
  E.Serial := FNextSerial;
  E.Index := FEntries.Count;
  BucketFor(K).Add(Pointer(E));
  FEntries.AddEntry(E);
  if FEntries.Count > FBuckets.Count * 2 then
    Rehash;
end;

procedure TJSCollectionObject.RemoveAt(AIndex: Integer);
var
  E: TJSMapEntry;
  I: Integer;
begin
  E := FEntries.EntryAt(AIndex);
  BucketFor(E.Key).Remove(Pointer(E));
  FEntries.Delete(AIndex);
  for I := AIndex to FEntries.Count - 1 do
    FEntries.EntryAt(I).Index := I;
  E.Free;
end;

procedure TJSCollectionObject.ClearEntries;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do
    FEntries.EntryAt(I).Free;
  FEntries.Clear;
  for I := 0 to FBuckets.Count - 1 do
    TJSMapEntryBucket(FBuckets[I]).Clear;
end;

constructor TJSCollections.Create(AHeap: TJSHeap; AGlobal: TJSObject;
  AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
  FVM := AVM;
end;

procedure TJSCollections.DefineNative(AObject: TJSObject;
  const AName: AnsiString; ACallback: TJSFunctionCallback; ALength: Integer;
  AUserData: Pointer);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    AUserData);
  AObject.DefineDataProperty(UnicodeString(AName), Fn, True, False, True);
end;

function TJSCollections.NewConstructor(const AName: AnsiString;
  ACallback: TJSFunctionCallback; APrototype: TJSObject;
  ALength: Integer): TJSFunction;
begin
  Result := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    Pointer(APrototype));
  Result.IsConstructor := True;
  // Коллекции сами читают NewTarget.prototype при создании объекта, поэтому
  // ConstructFunction не должен делать дополнительный Get(prototype).
  // EN: Collections read NewTarget.prototype themselves when creating the
  // object, so ConstructFunction must not perform an extra Get(prototype).
  Result.DeferPrototypeLookup := True;
  Result.DefineDataProperty('prototype', APrototype, False, False, False);
  APrototype.DefineDataProperty('constructor', Result, True, False, True);
end;

function TJSCollections.NewCollection(AKind: TJSCollectionKind;
  const AClassName: AnsiString; AUseNewTarget: Boolean): TJSCollectionObject;
var
  Proto: TJSObject;
begin
  case AKind of
    ckMap: Proto := FMapPrototype;
    ckSet: Proto := FSetPrototype;
    ckWeakMap: Proto := FWeakMapPrototype;
  else
    Proto := FWeakSetPrototype;
  end;
  // OrdinaryCreateFromConstructor: subclass/Reflect.construct получает
  // prototype из newTarget, иначе используется встроенный прототип.
  // EN: OrdinaryCreateFromConstructor: subclass/Reflect.construct takes its
  // prototype from newTarget, otherwise the intrinsic prototype is used.
  if AUseNewTarget and FHeap.NativeConstructing and
    (FHeap.NativeNewTarget <> nil) then
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget, Proto);
  Result := TJSCollectionObject.Create(FHeap, Proto, AKind,
    UnicodeString(AClassName));
  FHeap.Register(Result);
end;

function TJSCollections.NewIterator(const ACollection: TJSValue;
  AIterKind: TJSCollectionIterKind): TJSObject;
var
  Iter: TJSCollectionIterator;
  IsMap: Boolean;
  Proto: TJSObject;
begin
  IsMap := TJSCollectionObject(ACollection).Kind = ckMap;
  if IsMap then
  begin
    Proto := FHeap.MapIteratorPrototype;
    Iter := TJSCollectionIterator.Create(FHeap, ACollection, AIterKind, Proto,
      True);
    Iter.CanonicalNext := FHeap.CurrentRealm.MapIteratorNextFunction;
  end
  else
  begin
    Proto := FHeap.SetIteratorPrototype;
    Iter := TJSCollectionIterator.Create(FHeap, ACollection, AIterKind, Proto,
      False);
    Iter.CanonicalNext := FHeap.CurrentRealm.SetIteratorNextFunction;
  end;
  FHeap.Register(Iter);
  Result := Iter;
end;

// Добавляет элементы iterable в коллекцию. Для Map каждый элемент — объект
// с ключами 0/1 (обычно пара из встроенного entries()). Используется
// пользовательский adder (`set`/`add`) с прототипа, поэтому переопределение
// метода наблюдаемо; при abrupt completion итератор закрывается, а исходная
// ошибка пробрасывается дальше.
// EN: Adds iterable items to the collection. For Map each item is an object
// EN: with keys 0/1 (typically a pair from built-in entries()). The adder from
// EN: the prototype is used, so overrides are observable; on abrupt completion
// EN: the iterator is closed and the original error is re-raised.
procedure TJSCollections.AddIterable(ACollection: TJSCollectionObject;
  const AValue: TJSValue; AIsMap: Boolean);
var
  Iter, Adder, Key, Val: TJSValue;
  Item: TJSValue;
  Done: Boolean;
  Obj: TJSObject;
  Args: TJSValueList;
begin
  // По спецификации null/undefined iterable завершает AddEntriesFromIterable
  // до Get(adder); GetIterator поддерживает примитивы через боксинг.
  // EN: Per spec a null/undefined iterable returns from AddEntriesFromIterable
  // before Get(adder); GetIterator supports primitives via boxing.
  if AValue.IsUndefined or AValue.IsNull then
    Exit;
  if AIsMap then
    Adder := ACollection.Get('set')
  else
    Adder := ACollection.Get('add');
  if not (Adder is TJSFunction) then
    raise EJSThrow.Create('TypeError: collection adder is not a function',
      nil, 0, 0);
  Iter := FVM.GetIteratorValue(AValue);
  while True do
  begin
    // Abrupt из next/value не закрывает iterator по спецификации; ошибки
    // обработки элемента/adder-а — закрывают.
    // EN: Abrupt from next/value does not close the iterator per spec; element
    // EN: processing/adder errors do close it.
    Item := FVM.IteratorStepValue(Iter, Done);
    if Done then
      Break;
    try
      if AIsMap then
      begin
        if not Item.IsObject then
          raise EJSThrow.Create('TypeError: Map entry is not an object', nil, 0, 0);
        Obj := TJSObject(Item);
        Key := Obj.Get('0');
        Val := Obj.Get('1');
        // Проверку weak-ключа делает adder (set), чтобы переопределения
        // и порядок ошибок соответствовали спецификации.
        // EN: The adder (set) validates the weak key so overrides and error
        // EN: ordering follow the spec.
      end
      else
      begin
        Key := Item;
        Val := FHeap.Undefined;
        // См. комментарий выше: валидация weak-ключа — в add.
        // EN: See above: weak-key validation lives in add.
      end;
      Args := TJSValueList.Create;
      try
        Args.AddValue(Key);
        if AIsMap then
          Args.AddValue(Val);
        FVM.CallScript(TJSFunction(Adder), ACollection, Args);
      finally
        Args.Free;
      end;
    except
      on E: EJSThrow do
      begin
        try
          FVM.IteratorCloseValue(Iter);
        except
          on E2: EJSThrow do ;
        end;
        raise;
      end;
    end;
  end;
end;

function TJSCollections.MapConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSCollectionObject;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: constructor requires new', nil, 0, 0);
  C := NewCollection(ckMap, 'Map', True);
  AddIterable(C, ArgAt(AArgs, 0, FHeap.Undefined), True);
  Result := C;
end;

function TJSCollections.SetConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSCollectionObject;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: constructor requires new', nil, 0, 0);
  C := NewCollection(ckSet, 'Set', True);
  AddIterable(C, ArgAt(AArgs, 0, FHeap.Undefined), False);
  Result := C;
end;

function TJSCollections.WeakMapConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSCollectionObject;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: constructor requires new', nil, 0, 0);
  C := NewCollection(ckWeakMap, 'WeakMap', True);
  AddIterable(C, ArgAt(AArgs, 0, FHeap.Undefined), True);
  Result := C;
end;

function TJSCollections.WeakSetConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  C: TJSCollectionObject;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: constructor requires new', nil, 0, 0);
  C := NewCollection(ckWeakSet, 'WeakSet', True);
  AddIterable(C, ArgAt(AArgs, 0, FHeap.Undefined), False);
  Result := C;
end;

function TJSCollections.MapCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: Integer;
  C: TJSCollectionObject;
  Key, Val: TJSValue;
  Idx, I: Integer;
  E: TJSMapEntry;
  Serial: Int64;
  Fn, ThisArg: TJSValue;
  Args: TJSValueList;

  function CanonicalKey(const K: TJSValue): TJSValue;
  begin
    if K.IsNumber and (K.NumberValue = 0) then
      Result := FHeap.NewNumber(0)
    else
      Result := K;
  end;
begin
  if not (AThis is TJSCollectionObject) or
    (TJSCollectionObject(AThis).Kind <> ckMap) then
    raise EJSThrow.Create('TypeError: Map method on incompatible receiver',
      nil, 0, 0);
  C := TJSCollectionObject(AThis);
  Op := PtrInt(AUserData);
  case Op of
    0: // get
      begin
        Key := ArgAt(AArgs, 0, FHeap.Undefined);
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          Result := FHeap.Undefined
        else
          Result := C.EntryAt(Idx).Value;
      end;
    1: // set
      begin
        Key := ArgAt(AArgs, 0, FHeap.Undefined);
        Val := ArgAt(AArgs, 1, FHeap.Undefined);
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          C.AddEntry(Key, Val)
        else
          C.EntryAt(Idx).Value := Val;
        Result := C;
      end;
    2: // has
      Result := FHeap.NewBoolean(C.FindIndex(ArgAt(AArgs, 0, FHeap.Undefined)) >= 0);
    3: // delete
      begin
        Idx := C.FindIndex(ArgAt(AArgs, 0, FHeap.Undefined));
        if Idx < 0 then
          Result := FHeap.FalseValue
        else
        begin
          C.RemoveAt(Idx);
          Result := FHeap.TrueValue;
        end;
      end;
    4: // clear
      begin
        C.ClearEntries;
        Result := FHeap.Undefined;
      end;
    5: // forEach(value, key, map)
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        // Callback может удалять/добавлять записи. Индекс не фиксируем заранее:
        // после вызова продолжаем с позиции текущей записи (или с той же
        // позиции, если она удалена, — следующая сдвинулась на её место).
        // EN: The callback may delete/add entries. Do not precompute the end
        // EN: index: after the call continue from the current entry's position
        // EN: (or stay in place when it was deleted, as the next entry shifts).
        I := 0;
        while I < C.EntryCount do
        begin
          E := C.EntryAt(I);
          Serial := E.Serial;
          Args := TJSValueList.Create;
          try
            Args.AddValue(E.Value);
            Args.AddValue(E.Key);
            Args.AddValue(C);
            FVM.CallScript(TJSFunction(Fn), ThisArg, Args);
          finally
            Args.Free;
          end;
          Idx := C.IndexOfSerial(Serial);
          if Idx >= 0 then
            I := Idx + 1;
        end;
        Result := FHeap.Undefined;
      end;
    6: // keys
      Result := NewIterator(C, cikKeys);
    7: // values
      Result := NewIterator(C, cikValues);
    8: // entries / Symbol.iterator
      Result := NewIterator(C, cikEntries);
    9: // getOrInsert
      begin
        Key := CanonicalKey(ArgAt(AArgs, 0, FHeap.Undefined));
        Val := ArgAt(AArgs, 1, FHeap.Undefined);
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          C.AddEntry(Key, Val)
        else
          Val := C.EntryAt(Idx).Value;
        Result := Val;
      end;
    10: // getOrInsertComputed
      begin
        Key := CanonicalKey(ArgAt(AArgs, 0, FHeap.Undefined));
        Fn := ArgAt(AArgs, 1, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callbackfn is not a function',
            nil, 0, 0);
        Idx := C.FindIndex(Key);
        if Idx >= 0 then
          Exit(C.EntryAt(Idx).Value);
        Args := TJSValueList.Create;
        try
          Args.AddValue(Key);
          Val := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, Args);
        finally
          Args.Free;
        end;
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          C.AddEntry(Key, Val)
        else
          C.EntryAt(Idx).Value := Val;
        Result := Val;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

// ES2024 Map.groupBy(items, callback): Map ключ -> массив элементов.
// EN: ES2024 Map.groupBy(items, callback): Map key -> array of items.
function TJSCollections.MapGroupBy(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Callback, Items, Iter, V, KeyVal, GroupVal: TJSValue;
  GroupArr: TJSArray;
  MapObj: TJSCollectionObject;
  Idx: Integer;
  Index: Int64;
  Done: Boolean;
  CallArgs: TJSValueList;
begin
  Callback := ArgAt(AArgs, 1, FHeap.Undefined);
  if not (Callback is TJSFunction) then
    raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
  MapObj := NewCollection(ckMap, 'Map', False);
  Items := ArgAt(AArgs, 0, FHeap.Undefined);
  Iter := FVM.GetIteratorValue(Items);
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
      Idx := MapObj.FindIndex(KeyVal);
      if Idx < 0 then
      begin
        GroupArr := FHeap.NewArray(FHeap.ArrayPrototype);
        MapObj.AddEntry(KeyVal, GroupArr);
      end
      else
        GroupArr := TJSArray(MapObj.EntryAt(Idx).Value);
      GroupArr.Put(IntToStr(GroupArr.LengthValue), V, False);
      Inc(Index);
    end;
  except
    on E: EJSThrow do
    begin
      try
        FVM.IteratorCloseValue(Iter);
      except
        on E2: EJSThrow do ;
      end;
      raise;
    end;
  end;
  Result := MapObj;
end;

function TJSCollections.SetCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: Integer;
  C: TJSCollectionObject;
  Val, Fn, ThisArg: TJSValue;
  Idx, I: Integer;
  E: TJSMapEntry;
  Serial: Int64;
  Args: TJSValueList;
  Keys: TJSValueList;
  OtherValue, HasFn, KeysFn, Iter, Item: TJSValue;
  OtherHasFn, OtherKeysFn, KeyVal: TJSValue;
  OtherSizeVal: Int64;
  Done: Boolean;
  NewSet: TJSCollectionObject;

  function AsSet(const V: TJSValue): TJSCollectionObject;
  begin
    if (V is TJSCollectionObject) and
      (TJSCollectionObject(V).Kind = ckSet) then
      Result := TJSCollectionObject(V)
    else
      Result := nil;
  end;

  // GetSetRecord: size -> has -> keys, значения фиксируются один раз.
  // EN: GetSetRecord: size -> has -> keys, captured once.
  procedure GetSetRecord(const V: TJSValue);
  var
    N: Double;
  begin
    if not V.IsObject then
      raise EJSThrow.Create('TypeError: Set-like value is not an object',
        nil, 0, 0);
    N := TJSObject(V).Get('size').ToNumber;
    if IsNaN(N) or (N < 0) then
      raise EJSThrow.Create('TypeError: invalid Set-like size', nil, 0, 0);
    if N > 9007199254740991.0 then
      OtherSizeVal := 9007199254740991
    else
      OtherSizeVal := Trunc(N);
    OtherHasFn := TJSObject(V).Get('has');
    if not (OtherHasFn is TJSFunction) then
      raise EJSThrow.Create('TypeError: Set-like has is not a function',
        nil, 0, 0);
    OtherKeysFn := TJSObject(V).Get('keys');
    if not (OtherKeysFn is TJSFunction) then
      raise EJSThrow.Create('TypeError: Set-like keys is not a function',
        nil, 0, 0);
  end;

  function OtherHas(const V: TJSValue; const AKey: TJSValue): Boolean;
  var
    CallArgs: TJSValueList;
  begin
    CallArgs := TJSValueList.Create;
    try
      CallArgs.AddValue(AKey);
      Result := FVM.CallScript(TJSFunction(OtherHasFn), V, CallArgs).ToBoolean;
    finally
      CallArgs.Free;
    end;
  end;

  // Set-like keys: Call(keys), затем итерация по next напрямую
  // (GetIteratorFromMethod), без требования @@iterator.
  // EN: Set-like keys: Call(keys), then iterate next directly
  // EN: (GetIteratorFromMethod), without requiring @@iterator.
  procedure CollectKeys(const V: TJSValue; AList: TJSValueList);
  var
    J: Integer;
    CallArgs: TJSValueList;
    IterObj, NextFn, R, Ret: TJSValue;
  begin
    CallArgs := TJSValueList.Create;
    try
      IterObj := FVM.CallScript(TJSFunction(OtherKeysFn), V, CallArgs);
    finally
      CallArgs.Free;
    end;
    if not IterObj.IsObject then
      raise EJSThrow.Create('TypeError: Set-like keys returned non-object',
        nil, 0, 0);
    NextFn := TJSObject(IterObj).Get('next');
    if not (NextFn is TJSFunction) then
      raise EJSThrow.Create('TypeError: Set-like iterator.next is not a function',
        nil, 0, 0);
    try
      while True do
      begin
        CallArgs := TJSValueList.Create;
        try
          R := FVM.CallScript(TJSFunction(NextFn), IterObj, CallArgs);
        finally
          CallArgs.Free;
        end;
        if not R.IsObject then
          raise EJSThrow.Create('TypeError: Set-like iterator result is not an object',
            nil, 0, 0);
        if TJSObject(R).Get('done').ToBoolean then
          Break;
        AList.AddValue(TJSObject(R).Get('value'));
      end;
    except
      on E: EJSThrow do
      begin
        Ret := TJSObject(IterObj).Get('return');
        if Ret is TJSFunction then
        begin
          CallArgs := TJSValueList.Create;
          try
            FVM.CallScript(TJSFunction(Ret), IterObj, CallArgs);
          finally
            CallArgs.Free;
          end;
        end;
        raise;
      end;
    end;
  end;

  procedure CollectOwnKeys(A: TJSCollectionObject; AList: TJSValueList);
  var
    J: Integer;
  begin
    for J := 0 to A.EntryCount - 1 do
      AList.AddValue(A.EntryAt(J).Key);
  end;

  procedure StartOtherKeys(const V: TJSValue; out AIter, ANext: TJSValue);
  var
    CallArgs: TJSValueList;
  begin
    CallArgs := TJSValueList.Create;
    try
      AIter := FVM.CallScript(TJSFunction(OtherKeysFn), V, CallArgs);
    finally
      CallArgs.Free;
    end;
    if not AIter.IsObject then
      raise EJSThrow.Create('TypeError: Set-like keys returned non-object',
        nil, 0, 0);
    ANext := TJSObject(AIter).Get('next');
    if not (ANext is TJSFunction) then
      raise EJSThrow.Create('TypeError: Set-like iterator.next is not a function',
        nil, 0, 0);
  end;

  function OtherKeysNext(const AIter, ANext: TJSValue;
    out AValue: TJSValue): Boolean;
  var
    CallArgs: TJSValueList;
    R: TJSValue;
  begin
    CallArgs := TJSValueList.Create;
    try
      R := FVM.CallScript(TJSFunction(ANext), AIter, CallArgs);
    finally
      CallArgs.Free;
    end;
    if not R.IsObject then
      raise EJSThrow.Create('TypeError: Set-like iterator result is not an object',
        nil, 0, 0);
    Result := TJSObject(R).Get('done').ToBoolean;
    if not Result then
      AValue := TJSObject(R).Get('value');
  end;

  procedure CloseOtherKeys(const AIter: TJSValue);
  var
    Ret: TJSValue;
    CallArgs: TJSValueList;
  begin
    if not AIter.IsObject then
      Exit;
    Ret := TJSObject(AIter).Get('return');
    if Ret is TJSFunction then
    begin
      CallArgs := TJSValueList.Create;
      try
        FVM.CallScript(TJSFunction(Ret), AIter, CallArgs);
      finally
        CallArgs.Free;
      end;
    end;
  end;

  function NewResult: TJSCollectionObject;
  begin
    Result := TJSCollectionObject.Create(FHeap, FSetPrototype, ckSet, 'Set');
    FHeap.Register(Result);
  end;

  procedure AddKey(A: TJSCollectionObject; const K: TJSValue);
  begin
    if A.FindIndex(K) < 0 then
      A.AddEntry(K, FHeap.Undefined);
  end;

  procedure AddOwnKeysTo(A: TJSCollectionObject; B: TJSCollectionObject);
  var
    J: Integer;
  begin
    for J := 0 to B.EntryCount - 1 do
      AddKey(A, B.EntryAt(J).Key);
  end;

begin
  if not (AThis is TJSCollectionObject) or
    (TJSCollectionObject(AThis).Kind <> ckSet) then
    raise EJSThrow.Create('TypeError: Set method on incompatible receiver',
      nil, 0, 0);
  C := TJSCollectionObject(AThis);
  Op := PtrInt(AUserData);
  case Op of
    0: // add
      begin
        Val := ArgAt(AArgs, 0, FHeap.Undefined);
        if C.FindIndex(Val) < 0 then
          C.AddEntry(Val, FHeap.Undefined);
        Result := C;
      end;
    1: // has
      Result := FHeap.NewBoolean(C.FindIndex(ArgAt(AArgs, 0, FHeap.Undefined)) >= 0);
    2: // delete
      begin
        Idx := C.FindIndex(ArgAt(AArgs, 0, FHeap.Undefined));
        if Idx < 0 then
          Result := FHeap.FalseValue
        else
        begin
          C.RemoveAt(Idx);
          Result := FHeap.TrueValue;
        end;
      end;
    3: // clear
      begin
        C.ClearEntries;
        Result := FHeap.Undefined;
      end;
    4: // forEach(value, value, set)
      begin
        Fn := ArgAt(AArgs, 0, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callback is not a function', nil, 0, 0);
        ThisArg := ArgAt(AArgs, 1, FHeap.Undefined);
        I := 0;
        while I < C.EntryCount do
        begin
          E := C.EntryAt(I);
          Serial := E.Serial;
          Args := TJSValueList.Create;
          try
            Args.AddValue(E.Key);
            Args.AddValue(E.Key);
            Args.AddValue(C);
            FVM.CallScript(TJSFunction(Fn), ThisArg, Args);
          finally
            Args.Free;
          end;
          Idx := C.IndexOfSerial(Serial);
          if Idx >= 0 then
            I := Idx + 1;
        end;
        Result := FHeap.Undefined;
      end;
    5: // keys/values
      Result := NewIterator(C, cikValues);
    6: // entries
      Result := NewIterator(C, cikEntries);
    // ES2025 Set methods: поддерживают как настоящий Set, так и Set-like
    // объекты с size/has/keys.
    // EN: ES2025 Set methods: support both a real Set and Set-like objects
    // with size/has/keys.
    7: // union
      begin
        OtherValue := ArgAt(AArgs, 0, FHeap.Undefined);
        GetSetRecord(OtherValue);
        // Сначала берём iterator/next у other (наблюдаемо до копирования this),
        // затем копируем текущие ключи this и потоково добавляем keys other.
        // EN: Start other's iterator/next first (observable before copying
        // this), then copy this's current keys and stream other's keys.
        StartOtherKeys(OtherValue, Iter, Item);
        NewSet := NewResult;
        try
          AddOwnKeysTo(NewSet, C);
          while not OtherKeysNext(Iter, Item, KeyVal) do
            AddKey(NewSet, KeyVal);
        except
          on E: EJSThrow do
          begin
            CloseOtherKeys(Iter);
            raise;
          end;
        end;
        Result := NewSet;
      end;
    8: // intersection
      begin
        OtherValue := ArgAt(AArgs, 0, FHeap.Undefined);
        GetSetRecord(OtherValue);
        NewSet := NewResult;
        if C.EntryCount <= OtherSizeVal then
        begin
          // Live-обход this: has() может удалять/переставлять элементы.
          // EN: Live iteration over this: has() may delete/reinsert elements.
          I := 0;
          while I < C.EntryCount do
          begin
            E := C.EntryAt(I);
            Serial := E.Serial;
            KeyVal := E.Key;
            if OtherHas(OtherValue, KeyVal) then
              AddKey(NewSet, KeyVal);
            Idx := C.IndexOfSerial(Serial);
            if Idx >= 0 then
              I := Idx + 1;
          end;
        end
        else
        begin
          // Потоковый обход other.keys: мутация this во время итерации
          // должна учитываться на каждом шаге.
          // EN: Stream other.keys: mutation of this during iteration is
          // reflected on every step.
          StartOtherKeys(OtherValue, Iter, Item);
          try
            while not OtherKeysNext(Iter, Item, KeyVal) do
              if C.FindIndex(KeyVal) >= 0 then
                AddKey(NewSet, KeyVal);
          except
            on E: EJSThrow do
            begin
              CloseOtherKeys(Iter);
              raise;
            end;
          end;
        end;
        Result := NewSet;
      end;
    9: // difference
      begin
        OtherValue := ArgAt(AArgs, 0, FHeap.Undefined);
        GetSetRecord(OtherValue);
        NewSet := NewResult;
        Keys := TJSValueList.Create;
        try
          if C.EntryCount <= OtherSizeVal then
          begin
            // Live-обход this: other.has() может удалить ещё не посещённые
            // элементы, и они не должны попасть в результат.
            // EN: Live iteration over this: other.has() may delete
            // not-yet-visited elements, which must not enter the result.
            I := 0;
            while I < C.EntryCount do
            begin
              E := C.EntryAt(I);
              Serial := E.Serial;
              KeyVal := E.Key;
              if not OtherHas(OtherValue, KeyVal) then
                AddKey(NewSet, KeyVal);
              Idx := C.IndexOfSerial(Serial);
              if Idx >= 0 then
                I := Idx + 1;
            end;
          end
          else
          begin
            CollectOwnKeys(C, Keys);
            for I := 0 to Keys.Count - 1 do
              AddKey(NewSet, Keys.ValueAt(I));
            Keys.Clear;
            CollectKeys(OtherValue, Keys);
            for I := 0 to Keys.Count - 1 do
            begin
              Idx := NewSet.FindIndex(Keys.ValueAt(I));
              if Idx >= 0 then
                NewSet.RemoveAt(Idx);
            end;
          end;
        finally
          Keys.Free;
        end;
        Result := NewSet;
      end;
    10: // symmetricDifference
      begin
        OtherValue := ArgAt(AArgs, 0, FHeap.Undefined);
        GetSetRecord(OtherValue);
        // Iterator/next other берутся до копирования this; keys other
        // обрабатываются потоково.
        // EN: Other's iterator/next are obtained before copying this; other's
        // keys are processed incrementally.
        StartOtherKeys(OtherValue, Iter, Item);
        NewSet := NewResult;
        try
          AddOwnKeysTo(NewSet, C);
          while not OtherKeysNext(Iter, Item, KeyVal) do
          begin
            Idx := NewSet.FindIndex(KeyVal);
            if C.FindIndex(KeyVal) >= 0 then
            begin
              if Idx >= 0 then
                NewSet.RemoveAt(Idx);
            end
            else if Idx < 0 then
              AddKey(NewSet, KeyVal);
          end;
        except
          on E: EJSThrow do
          begin
            CloseOtherKeys(Iter);
            raise;
          end;
        end;
        Result := NewSet;
      end;
    11: // isSubsetOf
      begin
        OtherValue := ArgAt(AArgs, 0, FHeap.Undefined);
        GetSetRecord(OtherValue);
        Result := FHeap.TrueValue;
        if C.EntryCount > OtherSizeVal then
        begin
          Result := FHeap.FalseValue;
          Exit;
        end;
        // Live iteration: has() может удалять ещё не посещённые элементы.
        // EN: Live iteration: has() may delete not-yet-visited elements.
        I := 0;
        while I < C.EntryCount do
        begin
          E := C.EntryAt(I);
          Serial := E.Serial;
          if not OtherHas(OtherValue, E.Key) then
          begin
            Result := FHeap.FalseValue;
            Break;
          end;
          Idx := C.IndexOfSerial(Serial);
          if Idx >= 0 then
            I := Idx + 1;
        end;
      end;
    12: // isSupersetOf
      begin
        OtherValue := ArgAt(AArgs, 0, FHeap.Undefined);
        GetSetRecord(OtherValue);
        if C.EntryCount < OtherSizeVal then
        begin
          Result := FHeap.FalseValue;
          Exit;
        end;
        StartOtherKeys(OtherValue, Iter, Item);
        Result := FHeap.TrueValue;
        try
          while not OtherKeysNext(Iter, Item, KeyVal) do
          begin
            if C.FindIndex(KeyVal) < 0 then
            begin
              Result := FHeap.FalseValue;
              CloseOtherKeys(Iter);
              Exit;
            end;
          end;
        except
          on E: EJSThrow do
          begin
            CloseOtherKeys(Iter);
            raise;
          end;
        end;
      end;
    13: // isDisjointFrom
      begin
        OtherValue := ArgAt(AArgs, 0, FHeap.Undefined);
        GetSetRecord(OtherValue);
        Result := FHeap.TrueValue;
        if C.EntryCount <= OtherSizeVal then
        begin
          I := 0;
          while I < C.EntryCount do
          begin
            E := C.EntryAt(I);
            Serial := E.Serial;
            if OtherHas(OtherValue, E.Key) then
            begin
              Result := FHeap.FalseValue;
              Break;
            end;
            Idx := C.IndexOfSerial(Serial);
            if Idx >= 0 then
              I := Idx + 1;
          end;
        end
        else
        begin
          StartOtherKeys(OtherValue, Iter, Item);
          try
            while not OtherKeysNext(Iter, Item, KeyVal) do
            begin
              if C.FindIndex(KeyVal) >= 0 then
              begin
                Result := FHeap.FalseValue;
                CloseOtherKeys(Iter);
                Exit;
              end;
            end;
          except
            on E: EJSThrow do
            begin
              CloseOtherKeys(Iter);
              raise;
            end;
          end;
        end;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

function TJSCollections.WeakMapCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: Integer;
  C: TJSCollectionObject;
  Key, Val, Fn: TJSValue;
  Idx: Integer;
  Args: TJSValueList;
begin
  if not (AThis is TJSCollectionObject) or
    (TJSCollectionObject(AThis).Kind <> ckWeakMap) then
    raise EJSThrow.Create('TypeError: WeakMap method on incompatible receiver',
      nil, 0, 0);
  C := TJSCollectionObject(AThis);
  Key := ArgAt(AArgs, 0, FHeap.Undefined);
  Op := PtrInt(AUserData);
  // WeakMap принимает object и незарегистрированный symbol; остальные
  // примитивы (включая Symbol.for) не могут быть ключом. get/has/delete для
  // них возвращают undefined/false.
  // EN: WeakMap accepts object and non-registered symbol keys; other
  // primitives (including Symbol.for) cannot be keys. get/has/delete return
  // undefined/false for them.
  if (Op in [1, 4, 5]) and (not FHeap.CanBeHeldWeakly(Key)) then
    raise EJSThrow.Create('TypeError: WeakMap key cannot be held weakly',
      nil, 0, 0);
  case Op of
    0: // get
      begin
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          Result := FHeap.Undefined
        else
          Result := C.EntryAt(Idx).Value;
      end;
    1: // set
      begin
        Val := ArgAt(AArgs, 1, FHeap.Undefined);
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          C.AddEntry(Key, Val)
        else
          C.EntryAt(Idx).Value := Val;
        Result := C;
      end;
    2: // has
      Result := FHeap.NewBoolean(C.FindIndex(Key) >= 0);
    3: // delete
      begin
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          Result := FHeap.FalseValue
        else
        begin
          C.RemoveAt(Idx);
          Result := FHeap.TrueValue;
        end;
      end;
    4: // getOrInsert
      begin
        Val := ArgAt(AArgs, 1, FHeap.Undefined);
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          C.AddEntry(Key, Val)
        else
          Val := C.EntryAt(Idx).Value;
        Result := Val;
      end;
    5: // getOrInsertComputed
      begin
        Fn := ArgAt(AArgs, 1, FHeap.Undefined);
        if not (Fn is TJSFunction) then
          raise EJSThrow.Create('TypeError: callbackfn is not a function',
            nil, 0, 0);
        Idx := C.FindIndex(Key);
        if Idx >= 0 then
          Exit(C.EntryAt(Idx).Value);
        Args := TJSValueList.Create;
        try
          Args.AddValue(Key);
          Val := FVM.CallScript(TJSFunction(Fn), FHeap.Undefined, Args);
        finally
          Args.Free;
        end;
        Idx := C.FindIndex(Key);
        if Idx < 0 then
          C.AddEntry(Key, Val)
        else
          C.EntryAt(Idx).Value := Val;
        Result := Val;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

function TJSCollections.WeakSetCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Op: Integer;
  C: TJSCollectionObject;
  Val: TJSValue;
  Idx: Integer;
begin
  if not (AThis is TJSCollectionObject) or
    (TJSCollectionObject(AThis).Kind <> ckWeakSet) then
    raise EJSThrow.Create('TypeError: WeakSet method on incompatible receiver',
      nil, 0, 0);
  C := TJSCollectionObject(AThis);
  Op := PtrInt(AUserData);
  if Op = 0 then
  begin
    Val := ArgAt(AArgs, 0, FHeap.Undefined);
    if not FHeap.CanBeHeldWeakly(Val) then
      raise EJSThrow.Create('TypeError: WeakSet value cannot be held weakly',
        nil, 0, 0);
  end
  else
    Val := ArgAt(AArgs, 0, FHeap.Undefined);
  case Op of
    0: // add
      begin
        if C.FindIndex(Val) < 0 then
          C.AddEntry(Val, FHeap.Undefined);
        Result := C;
      end;
    1: // has
      Result := FHeap.NewBoolean(C.FindIndex(Val) >= 0);
    2: // delete
      begin
        Idx := C.FindIndex(Val);
        if Idx < 0 then
          Result := FHeap.FalseValue
        else
        begin
          C.RemoveAt(Idx);
          Result := FHeap.TrueValue;
        end;
      end;
  else
    Result := FHeap.Undefined;
  end;
end;

function TJSCollections.IteratorCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSCollectionObject) then
    raise EJSThrow.Create('TypeError: iterator method on incompatible receiver',
      nil, 0, 0);
  Result := NewIterator(AThis, TJSCollectionIterKind(PtrInt(AUserData)));
end;

function TJSCollections.IteratorSelf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

function TJSCollections.IteratorNext(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Iter: TJSCollectionIterator;
  V: TJSValue;
  Done: Boolean;
  Res: TJSObject;
begin
  if not (AThis is TJSCollectionIterator) then
    raise EJSThrow.Create('TypeError: collection iterator next on incompatible receiver',
      nil, 0, 0);
  Iter := TJSCollectionIterator(AThis);
  if Iter.IsMapKind <> (AUserData <> nil) then
    raise EJSThrow.Create('TypeError: collection iterator next on incompatible receiver',
      nil, 0, 0);
  Iter.TryStepDirect(FHeap, Done, V);
  Res := FHeap.NewObject(FHeap.ObjectPrototype);
  Res.DefineDataProperty('value', V, True, True, True);
  Res.DefineDataProperty('done', FHeap.NewBoolean(Done), True, True, True);
  Result := Res;
end;


function TJSCollections.SpeciesGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

function TJSCollections.SizeGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Kind: TJSCollectionKind;
begin
  if not (AThis is TJSCollectionObject) then
    raise EJSThrow.Create('TypeError: size on incompatible receiver', nil, 0, 0);
  Kind := TJSCollectionObject(AThis).Kind;
  // Map.prototype.size и Set.prototype.size проверяют свой internal slot.
  // EN: Map.prototype.size and Set.prototype.size check their own internal slot.
  if (PtrInt(AUserData) = 0) and (Kind <> ckMap) then
    raise EJSThrow.Create('TypeError: size on incompatible receiver', nil, 0, 0);
  if (PtrInt(AUserData) = 1) and (Kind <> ckSet) then
    raise EJSThrow.Create('TypeError: size on incompatible receiver', nil, 0, 0);
  Result := FHeap.NewNumber(TJSCollectionObject(AThis).EntryCount);
end;

procedure TJSCollections.MarkRoots(AHeap: TJSHeap);
begin
  AHeap.MarkValue(FMapPrototype);
  AHeap.MarkValue(FSetPrototype);
  AHeap.MarkValue(FWeakMapPrototype);
  AHeap.MarkValue(FWeakSetPrototype);
end;

procedure TJSCollections.Setup;
var
  MapProto, SetProto, WeakMapProto, WeakSetProto, BaseProto: TJSObject;
  MapCtor, SetCtor, WeakMapCtor, WeakSetCtor, Fn: TJSFunction;
  NextFn: TJSFunction;
  Getter: TJSFunction;
begin
  if FHeap.IteratorPrototype <> nil then
    BaseProto := FHeap.IteratorPrototype
  else
    BaseProto := FHeap.ObjectPrototype;
  FHeap.MapIteratorPrototype := FHeap.NewObject(BaseProto);
  FHeap.MapIteratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('Map Iterator'),
    False, False, True);
  NextFn := FHeap.NewNativeFunction('next', 0, @IteratorNext, Pointer(1));
  FHeap.MapIteratorPrototype.DefineDataProperty('next', NextFn,
    True, False, True);
  FHeap.CurrentRealm.MapIteratorNextFunction := NextFn;
  FHeap.MapIteratorPrototype.DefineDataProperty(
    FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0, @IteratorSelf, nil),
    True, False, True);
  FHeap.SetIteratorPrototype := FHeap.NewObject(BaseProto);
  FHeap.SetIteratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue, FHeap.NewString('Set Iterator'),
    False, False, True);
  NextFn := FHeap.NewNativeFunction('next', 0, @IteratorNext, nil);
  FHeap.SetIteratorPrototype.DefineDataProperty('next', NextFn,
    True, False, True);
  FHeap.CurrentRealm.SetIteratorNextFunction := NextFn;
  FHeap.SetIteratorPrototype.DefineDataProperty(
    FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0, @IteratorSelf, nil),
    True, False, True);
  MapProto := FHeap.NewObject(FHeap.ObjectPrototype);
  FMapPrototype := MapProto;
  FHeap.CurrentRealm.MapPrototype := MapProto;
  DefineNative(MapProto, 'get', @MapCallback, 1, Pointer(PtrInt(0)));
  DefineNative(MapProto, 'set', @MapCallback, 2, Pointer(PtrInt(1)));
  DefineNative(MapProto, 'has', @MapCallback, 1, Pointer(PtrInt(2)));
  DefineNative(MapProto, 'delete', @MapCallback, 1, Pointer(PtrInt(3)));
  DefineNative(MapProto, 'clear', @MapCallback, 0, Pointer(PtrInt(4)));
  DefineNative(MapProto, 'forEach', @MapCallback, 1, Pointer(PtrInt(5)));
  DefineNative(MapProto, 'keys', @MapCallback, 0, Pointer(PtrInt(6)));
  DefineNative(MapProto, 'values', @MapCallback, 0, Pointer(PtrInt(7)));
  DefineNative(MapProto, 'entries', @MapCallback, 0, Pointer(PtrInt(8)));
  DefineNative(MapProto, 'getOrInsert', @MapCallback, 2, Pointer(PtrInt(9)));
  DefineNative(MapProto, 'getOrInsertComputed', @MapCallback, 2,
    Pointer(PtrInt(10)));
  MapProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('Map'), False, False, True);
  // @@iterator — тот же function object, что и entries().
  // EN: @@iterator is the same function object as entries().
  MapProto.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    MapProto.Get('entries'), True, False, True);
  Getter := FHeap.NewNativeFunction('get size', 0, @SizeGetter, Pointer(0));
  MapProto.DefineAccessorProperty('size', Getter, nil, False, True);
  MapCtor := NewConstructor('Map', @MapConstructor, MapProto, 0);
  MapCtor.DefineDataProperty('groupBy',
    FHeap.NewNativeFunction('groupBy', 2, @MapGroupBy, nil),
    True, False, True);
  Fn := FHeap.NewNativeFunction('get [Symbol.species]', 0, @SpeciesGetter, nil);
  MapCtor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue, Fn, nil,
    False, True);
  FGlobal.DefineDataProperty('Map', MapCtor, True, False, True);

  SetProto := FHeap.NewObject(FHeap.ObjectPrototype);
  FSetPrototype := SetProto;
  FHeap.CurrentRealm.SetPrototype := SetProto;
  DefineNative(SetProto, 'add', @SetCallback, 1, Pointer(PtrInt(0)));
  DefineNative(SetProto, 'has', @SetCallback, 1, Pointer(PtrInt(1)));
  DefineNative(SetProto, 'delete', @SetCallback, 1, Pointer(PtrInt(2)));
  DefineNative(SetProto, 'clear', @SetCallback, 0, Pointer(PtrInt(3)));
  DefineNative(SetProto, 'forEach', @SetCallback, 1, Pointer(PtrInt(4)));
  DefineNative(SetProto, 'keys', @SetCallback, 0, Pointer(PtrInt(5)));
  DefineNative(SetProto, 'values', @SetCallback, 0, Pointer(PtrInt(5)));
  DefineNative(SetProto, 'entries', @SetCallback, 0, Pointer(PtrInt(6)));
  DefineNative(SetProto, 'union', @SetCallback, 1, Pointer(PtrInt(7)));
  DefineNative(SetProto, 'intersection', @SetCallback, 1, Pointer(PtrInt(8)));
  DefineNative(SetProto, 'difference', @SetCallback, 1, Pointer(PtrInt(9)));
  DefineNative(SetProto, 'symmetricDifference', @SetCallback, 1,
    Pointer(PtrInt(10)));
  DefineNative(SetProto, 'isSubsetOf', @SetCallback, 1, Pointer(PtrInt(11)));
  DefineNative(SetProto, 'isSupersetOf', @SetCallback, 1, Pointer(PtrInt(12)));
  DefineNative(SetProto, 'isDisjointFrom', @SetCallback, 1,
    Pointer(PtrInt(13)));
  SetProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('Set'), False, False, True);
  // keys === values, @@iterator === values.
  // EN: keys === values, @@iterator === values.
  SetProto.DefineDataProperty('keys', SetProto.Get('values'), True, False, True);
  SetProto.DefineDataProperty(FHeap.SymbolIterator.StringValue,
    SetProto.Get('values'), True, False, True);
  Getter := FHeap.NewNativeFunction('get size', 0, @SizeGetter, Pointer(1));
  SetProto.DefineAccessorProperty('size', Getter, nil, False, True);
  SetCtor := NewConstructor('Set', @SetConstructor, SetProto, 0);
  Fn := FHeap.NewNativeFunction('get [Symbol.species]', 0, @SpeciesGetter, nil);
  SetCtor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue, Fn, nil,
    False, True);
  FGlobal.DefineDataProperty('Set', SetCtor, True, False, True);

  WeakMapProto := FHeap.NewObject(FHeap.ObjectPrototype);
  FWeakMapPrototype := WeakMapProto;
  FHeap.CurrentRealm.WeakMapPrototype := WeakMapProto;
  DefineNative(WeakMapProto, 'get', @WeakMapCallback, 1, Pointer(PtrInt(0)));
  DefineNative(WeakMapProto, 'set', @WeakMapCallback, 2, Pointer(PtrInt(1)));
  DefineNative(WeakMapProto, 'has', @WeakMapCallback, 1, Pointer(PtrInt(2)));
  DefineNative(WeakMapProto, 'delete', @WeakMapCallback, 1, Pointer(PtrInt(3)));
  DefineNative(WeakMapProto, 'getOrInsert', @WeakMapCallback, 2,
    Pointer(PtrInt(4)));
  DefineNative(WeakMapProto, 'getOrInsertComputed', @WeakMapCallback, 2,
    Pointer(PtrInt(5)));
  WeakMapProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('WeakMap'), False, False, True);
  WeakMapCtor := NewConstructor('WeakMap', @WeakMapConstructor, WeakMapProto, 0);
  Fn := FHeap.NewNativeFunction('get [Symbol.species]', 0, @SpeciesGetter, nil);
  WeakMapCtor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue, Fn,
    nil, False, True);
  FGlobal.DefineDataProperty('WeakMap', WeakMapCtor, True, False, True);

  WeakSetProto := FHeap.NewObject(FHeap.ObjectPrototype);
  FWeakSetPrototype := WeakSetProto;
  FHeap.CurrentRealm.WeakSetPrototype := WeakSetProto;
  DefineNative(WeakSetProto, 'add', @WeakSetCallback, 1, Pointer(PtrInt(0)));
  DefineNative(WeakSetProto, 'has', @WeakSetCallback, 1, Pointer(PtrInt(1)));
  DefineNative(WeakSetProto, 'delete', @WeakSetCallback, 1, Pointer(PtrInt(2)));
  WeakSetProto.DefineDataProperty(FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('WeakSet'), False, False, True);
  WeakSetCtor := NewConstructor('WeakSet', @WeakSetConstructor, WeakSetProto, 0);
  Fn := FHeap.NewNativeFunction('get [Symbol.species]', 0, @SpeciesGetter, nil);
  WeakSetCtor.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue, Fn,
    nil, False, True);
  FGlobal.DefineDataProperty('WeakSet', WeakSetCtor, True, False, True);
end;

end.
