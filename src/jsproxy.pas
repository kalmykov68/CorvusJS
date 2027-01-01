unit jsproxy;
{$mode objfpc}{$H+}

{ jsproxy — ECMAScript Proxy и revocable-обёртки.
  Per-realm: ProxySupport создаётся на каждый realm; GetFunctionRealm прокси делегирует target и проверяет revoked state.
  Per-realm: ProxySupport is created per realm; proxy GetFunctionRealm delegates to target and validates revoked state.
  Назначение: object/function proxy с ловушками get/set/has/deleteProperty/
  ownKeys/getOwnPropertyDescriptor/defineProperty/getPrototypeOf/
  setPrototypeOf/isExtensible/preventExtensions/apply/construct и
  `Proxy.revocable`.
  Устройство: TJSProxy/TJSProxyFunction хранят target/handler в
  TJSProxyState; property-операции делегируются в state, который вызывает
  handler-ловушки через TJSVM. Дескрипторы, выдаваемые [[GetOwnProperty]]
  прокси, кешируются по имени в TJSProxyState (обновляются на месте и
  трассируются GC); synthetic Array.length descriptor также принадлежит
  состоянию, поэтому вызывающие не освобождают TJSProperty. Обычные объекты не
  меняют fast-path; конструктор выставляет битовый флаг jofIsProxy для горячих
  проверок.
  Связи: создаётся jsengine после stdlib; использует jscore/jsvm. }

interface

uses
  SysUtils, Classes, Math, jscore, jsvm;

type
  TJSProxyState = class
  public
    Heap: TJSHeap;
    VM: TJSVM;
    Target, Handler: TJSValue;
    Revoked: Boolean;
  // Дескрипторы, возвращаемые [[GetOwnProperty]] прокси, принадлежат
  // состоянию (кеш по имени), а не вызывающему: обычные объекты отдают
  // внутренний TJSProperty без владения. Кеш ограничен по размеру, чтобы
  // динамические ключи не удерживали значения бесконечно.
  // EN: Descriptors returned by proxy [[GetOwnProperty]] are owned by the
  // state (cached by name), not by callers: ordinary objects return internal
  // TJSProperty pointers without ownership transfer. The cache is bounded so
  // dynamic keys do not retain values indefinitely.
  FDescriptorCache: TJSPropertyMap;
    FArrayLengthProp: TJSProperty;
    constructor Create(AHeap: TJSHeap; AVM: TJSVM; const ATarget,
      AHandler: TJSValue);
    destructor Destroy; override;
    procedure Trace(AHeap: TJSHeap);
    function CacheDescriptor(const AName: UnicodeString;
      AProp: TJSProperty): TJSProperty;
    procedure Check;
    function Trap(const AName: UnicodeString): TJSValue;
    function KeyValueFor(const AName: UnicodeString): TJSValue;
    // [[GetOwnProperty]] цели с учётом exotic Array.length, который хранится
    // в полях, а не в property map.
    // EN: Target [[GetOwnProperty]] including exotic Array.length, which is
    // EN: stored in fields rather than the property map.
    function TargetOwnProperty(const AName: UnicodeString): TJSProperty;
    // [[OwnPropertyKeys]] цели/ловушки без чтения дескрипторов.
    // EN: Target/trap [[OwnPropertyKeys]] without reading descriptors.
    procedure CollectOwnKeys(AList: TJSStringList);
    function CallTrap(const AName: UnicodeString; AArgs: TJSValueList): TJSValue;
    function Get(const AName: UnicodeString; const AReceiver: TJSValue): TJSValue;
    function Put(const AName: UnicodeString; AValue: TJSValue;
      const AReceiver: TJSValue; AThrow: Boolean): Boolean;
    function Has(const AName: UnicodeString): Boolean;
    function Delete(const AName: UnicodeString; AThrow: Boolean): Boolean;
    function Descriptor(const AName: UnicodeString): TJSProperty;
    function FillOwnProperties(APM: TJSPropertyMap): Boolean;
    function DefineData(const AName: UnicodeString; AValue: TJSValue;
      AHasValue, AWritable, AHasWritable, AEnumerable, AHasEnumerable,
      AConfigurable, AHasConfigurable: Boolean): Boolean;
    function DefineAccessor(const AName: UnicodeString; AGetter,
      ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable, AHasEnumerable,
      AConfigurable, AHasConfigurable: Boolean): Boolean;
    function Proto: TJSObject;
    function SetProto(APrototype: TJSObject): Boolean;
    function Extensible: Boolean;
    function Prevent: Boolean;
    function Apply(const AThis: TJSValue; AArgs: TJSValueList;
      const AProxy: TJSValue): TJSValue;
    function Construct(AArgs: TJSValueList; const AProxy,
      ANewTarget: TJSValue): TJSValue;
  end;

  TJSProxy = class(TJSObject)
  private
    FState: TJSProxyState;
  public
    constructor Create(AHeap: TJSHeap; AVM: TJSVM; ATarget, AHandler: TJSObject);
    destructor Destroy; override;
    function Get(const AName: UnicodeString): TJSValue; override;
    function GetWithReceiver(const AName: UnicodeString;
      const AReceiver: TJSValue): TJSValue; override;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); override;
    function SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
      const AReceiver: TJSValue; AThrow: Boolean): Boolean; override;
    function HasProperty(const AName: UnicodeString): Boolean; override;
    function DeleteProperty(const AName: UnicodeString;
      AThrow: Boolean): Boolean; override;
    function GetOwnProperty(const AName: UnicodeString): TJSProperty; override;
    function GetProperties: TJSPropertyMap; override;
    procedure CollectOwnKeys(AList: TJSStringList); override;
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
    function DefaultValue(AHint: TJSValueKind): TJSValue; override;
    function VisiblePrototype: TJSObject; override;
    function GetPrototypeForTraversal: TJSObject; override;
    function IsProxyObject: Boolean; override;
    function TrySetPrototype(APrototype: TJSObject): Boolean; override;
    procedure SetPrototype(APrototype: TJSObject); override;
    function IsExtensible: Boolean; override;
    function PreventExtensions: Boolean; override;
    function IsArrayObject: Boolean; override;
    procedure CheckFunctionRealm; override;
    function GetFunctionRealm: TJSRealm; override;
    procedure PropertyDefined(const AName: UnicodeString;
      const AValue: TJSValue; AIsAccessor: Boolean); override;
    procedure TraceChildren(AHeap: TJSHeap); override;
    property State: TJSProxyState read FState;
  end;

  TJSProxyFunction = class(TJSFunction)
  private
    FState: TJSProxyState;
    FInitializing: Boolean;
  public
    constructor Create(AHeap: TJSHeap; AVM: TJSVM; ATarget: TJSFunction;
      AHandler: TJSObject);
    destructor Destroy; override;
    function Call(const AThis: TJSValue; AArgs: TJSValueList): TJSValue; override;
    function Construct(AArgs: TJSValueList): TJSValue; override;
    function Get(const AName: UnicodeString): TJSValue; override;
    function GetWithReceiver(const AName: UnicodeString;
      const AReceiver: TJSValue): TJSValue; override;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); override;
    function SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
      const AReceiver: TJSValue; AThrow: Boolean): Boolean; override;
    function HasProperty(const AName: UnicodeString): Boolean; override;
    function DeleteProperty(const AName: UnicodeString;
      AThrow: Boolean): Boolean; override;
    function GetOwnProperty(const AName: UnicodeString): TJSProperty; override;
    function GetProperties: TJSPropertyMap; override;
    procedure CollectOwnKeys(AList: TJSStringList); override;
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
    function DefaultValue(AHint: TJSValueKind): TJSValue; override;
    function VisiblePrototype: TJSObject; override;
    function GetPrototypeForTraversal: TJSObject; override;
    function IsProxyObject: Boolean; override;
    function TrySetPrototype(APrototype: TJSObject): Boolean; override;
    procedure SetPrototype(APrototype: TJSObject); override;
    function IsExtensible: Boolean; override;
    function PreventExtensions: Boolean; override;
    function IsArrayObject: Boolean; override;
    procedure CheckFunctionRealm; override;
    function GetFunctionRealm: TJSRealm; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
    property State: TJSProxyState read FState;
  end;

  TJSProxySupport = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FVM: TJSVM;
    FCtor: TJSFunction;
    function ProxyConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProxyRevocable(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProxyRevoke(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineNative(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
    procedure Setup;
  end;

function ProxyStateOf(const AValue: TJSValue): TJSProxyState;

implementation

const
  // Предел числа закешированных дескрипторов Proxy: при переполнении кеш
  // очищается, чтобы динамические ключи не удерживали значения и аксессоры.
  // EN: Bound on cached Proxy descriptors: on overflow the cache is cleared so
  // dynamic keys do not retain values and accessors.
  ProxyDescriptorCacheLimit = 256;

function SameValueValue(const A, B: TJSValue): Boolean; forward;

constructor TJSProxyState.Create(AHeap: TJSHeap; AVM: TJSVM;
  const ATarget, AHandler: TJSValue);
begin
  inherited Create;
  Heap := AHeap;
  VM := AVM;
  Target := ATarget;
  Handler := AHandler;
  Revoked := False;
  FDescriptorCache := TJSPropertyMap.Create(nil, nil);
  FArrayLengthProp := nil;
end;

destructor TJSProxyState.Destroy;
begin
  FArrayLengthProp.Free;
  FDescriptorCache.Free;
  inherited Destroy;
end;

procedure TJSProxyState.Trace(AHeap: TJSHeap);
var
  I: Integer;
  P: TJSProperty;
begin
  AHeap.MarkValue(Target);
  AHeap.MarkValue(Handler);
  if FArrayLengthProp <> nil then
    AHeap.MarkValue(FArrayLengthProp.Value);
  for I := 0 to FDescriptorCache.Count - 1 do
  begin
    P := FDescriptorCache.PropAt(I);
    if P <> nil then
    begin
      AHeap.MarkValue(P.Value);
      AHeap.MarkValue(P.Getter);
      AHeap.MarkValue(P.Setter);
    end;
  end;
end;

function TJSProxyState.CacheDescriptor(const AName: UnicodeString;
  AProp: TJSProperty): TJSProperty;
var
  Existing: TJSProperty;
begin
  if AProp = nil then
    Exit(nil);
  Existing := FDescriptorCache.Find(AName);
  if Existing = nil then
  begin
    if FDescriptorCache.Count >= ProxyDescriptorCacheLimit then
      FDescriptorCache.Clear;
    FDescriptorCache.Put(AProp);
    Exit(AProp);
  end;
  // Обновляем существующий объект на месте, чтобы ранее выданный указатель
  // оставался валидным до конца нативного вызова.
  // EN: Update in place so a previously returned pointer stays valid for the
  // current native call.
  Existing.Kind := AProp.Kind;
  Existing.Value := AProp.Value;
  Existing.Getter := AProp.Getter;
  Existing.Setter := AProp.Setter;
  Existing.Writable := AProp.Writable;
  Existing.Enumerable := AProp.Enumerable;
  Existing.Configurable := AProp.Configurable;
  Existing.NameId := AProp.NameId;
  AProp.Free;
  Result := Existing;
end;

procedure TJSProxyState.Check;
begin
  if Revoked then
    raise EJSThrow.Create('TypeError: proxy has been revoked', nil, 0, 0);
end;

function TJSProxyState.KeyValueFor(const AName: UnicodeString): TJSValue;
begin
  if JSIsSymbolKey(AName) then
  begin
    Result := Heap.SymbolByKey(AName);
    if Result <> nil then
      Exit;
  end;
  Result := Heap.NewString(AName);
end;

function TJSProxyState.TargetOwnProperty(const AName: UnicodeString): TJSProperty;
var
  Idx: Int64;
begin
  if (Target is TJSArray) and TJSArray(Target).IsArrayObject and
    (AName = 'length') and (not JSArrayIndex(AName, Idx)) then
  begin
    if FArrayLengthProp = nil then
      FArrayLengthProp := TJSProperty.CreateData('length', nil, True, False,
        False);
    FArrayLengthProp.Value := Heap.NewNumber(TJSArray(Target).LengthValue);
    FArrayLengthProp.Writable := TJSArray(Target).LengthWritable;
    FArrayLengthProp.Enumerable := False;
    FArrayLengthProp.Configurable := False;
    FArrayLengthProp.Kind := jpkData;
    FArrayLengthProp.Getter := nil;
    FArrayLengthProp.Setter := nil;
    Exit(FArrayLengthProp);
  end;
  Result := TJSObject(Target).GetOwnProperty(AName);
end;

function TJSProxyState.Trap(const AName: UnicodeString): TJSValue;
begin
  Result := TJSObject(Handler).Get(AName);
  if Result.IsUndefined or Result.IsNull then
    Result := Heap.Undefined
  else if not (Result is TJSFunction) then
    raise EJSThrow.Create('TypeError: proxy trap is not callable', nil, 0, 0);
end;

function TJSProxyState.CallTrap(const AName: UnicodeString;
  AArgs: TJSValueList): TJSValue;
var
  Fn: TJSValue;
begin
  Fn := Trap(AName);
  if not (Fn is TJSFunction) then
    raise EJSThrow.Create('TypeError: proxy trap is not callable', nil, 0, 0);
  Result := VM.CallScript(TJSFunction(Fn), Handler, AArgs);
end;

function TJSProxyState.Get(const AName: UnicodeString;
  const AReceiver: TJSValue): TJSValue;
var
  Args: TJSValueList;
  Fn: TJSValue;
  P: TJSProperty;
begin
  Check;
  Fn := Trap('get');
  if Fn is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(Target);
      Args.AddValue(KeyValueFor(AName));
      Args.AddValue(AReceiver);
      Result := VM.CallScript(TJSFunction(Fn), Handler, Args);
    finally
      Args.Free;
    end;
    P := TargetOwnProperty(AName);
    if (P <> nil) and (not P.Configurable) then
    begin
      if (P.Kind = jpkData) and (not P.Writable) and
        (not SameValueValue(Result, P.Value)) then
        raise EJSThrow.Create('TypeError: proxy get violates non-writable property',
          nil, 0, 0);
      if (P.Kind = jpkAccessor) and ((P.Getter = nil) or P.Getter.IsUndefined) and
        (not Result.IsUndefined) then
        raise EJSThrow.Create('TypeError: proxy get violates accessor property',
          nil, 0, 0);
    end;
  end
  else
    Result := TJSObject(Target).GetWithReceiver(AName, AReceiver);
end;

function TJSProxyState.Put(const AName: UnicodeString; AValue: TJSValue;
  const AReceiver: TJSValue; AThrow: Boolean): Boolean;
var
  Args: TJSValueList;
  Fn, R, V: TJSValue;
  P, P2: TJSProperty;
begin
  Check;
  Fn := Trap('set');
  if Fn is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(Target);
      Args.AddValue(KeyValueFor(AName));
      Args.AddValue(AValue);
      Args.AddValue(AReceiver);
      R := VM.CallScript(TJSFunction(Fn), Handler, Args);
    finally
      Args.Free;
    end;
    Result := R.ToBoolean;
    if (not Result) and AThrow then
      raise EJSThrow.Create('TypeError: proxy set returned false', nil, 0, 0);
    P := TargetOwnProperty(AName);
    if Result and (P <> nil) and (not P.Configurable) then
    begin
      if (P.Kind = jpkData) and (not P.Writable) and
        (not SameValueValue(AValue, P.Value)) then
        raise EJSThrow.Create('TypeError: proxy set violates non-writable property',
          nil, 0, 0);
      if (P.Kind = jpkAccessor) and ((P.Setter = nil) or P.Setter.IsUndefined) then
        raise EJSThrow.Create('TypeError: proxy set violates accessor property',
          nil, 0, 0);
    end;
  end
  else
  begin
    if TJSObject(Target).IsProxyObject then
      Exit(TJSObject(Target).SetWithReceiver(AName, AValue, AReceiver, AThrow));
    if (Target is TJSArray) and (AName = 'length') then
    begin
      TJSArray(Target).SetLengthValue(AValue, AThrow);
      Exit(True);
    end;
    P := TargetOwnProperty(AName);
    if P <> nil then
    begin
      if P.Kind = jpkAccessor then
      begin
        if (P.Setter <> nil) and (not P.Setter.IsUndefined) then
        begin
          Args := TJSValueList.Create;
          try
            Args.AddValue(AValue);
            VM.CallScript(TJSFunction(P.Setter), AReceiver, Args);
          finally
            Args.Free;
          end;
          Exit(True);
        end;
        if AThrow then
          raise EJSThrow.Create('TypeError: property has no setter', nil, 0, 0);
        Exit(False);
      end;
      if not P.Writable then
      begin
        if AThrow then
          raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
        Exit(False);
      end;
      if AReceiver.IsObject then
      begin
        P2 := TJSObject(AReceiver).GetOwnProperty(AName);
        if P2 <> nil then
        begin
          if (P2.Kind = jpkAccessor) or (not P2.Writable) then
          begin
            if AThrow then
              raise EJSThrow.Create('TypeError: receiver property is read-only',
                nil, 0, 0);
            Exit(False);
          end;
          Exit(TJSObject(AReceiver).DefineDataProperty(AName, AValue,
            P2.Writable, P2.Enumerable, P2.Configurable));
        end;
        Exit(TJSObject(AReceiver).DefineDataProperty(AName, AValue, True, True,
          True));
      end;
      Exit(False);
    end;
    if TJSObject(Target).GetPrototypeForTraversal <> nil then
      Exit(TJSObject(Target).GetPrototypeForTraversal.SetWithReceiver(AName,
        AValue, AReceiver, AThrow));
    if AReceiver.IsObject then
      Exit(TJSObject(AReceiver).DefineDataProperty(AName, AValue, True, True,
        True));
    Result := False;
  end;
end;

function TJSProxyState.Has(const AName: UnicodeString): Boolean;
var
  Args: TJSValueList;
  Fn: TJSValue;
  P: TJSProperty;
begin
  Check;
  Fn := Trap('has');
  if Fn is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(Target);
      Args.AddValue(KeyValueFor(AName));
      Result := VM.CallScript(TJSFunction(Fn), Handler, Args).ToBoolean;
    finally
      Args.Free;
    end;
    P := TargetOwnProperty(AName);
    if (not Result) and (P <> nil) and (not P.Configurable) then
      raise EJSThrow.Create('TypeError: proxy has violates non-configurable property',
        nil, 0, 0);
    if (not Result) and (P <> nil) and (not TJSObject(Target).IsExtensible) then
      raise EJSThrow.Create('TypeError: proxy has violates non-extensible target',
        nil, 0, 0);
  end
  else
    Result := TJSObject(Target).HasProperty(AName);
end;

function TJSProxyState.Delete(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
var
  Args: TJSValueList;
  Fn: TJSValue;
  P: TJSProperty;
begin
  Check;
  Fn := Trap('deleteProperty');
  if Fn is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(Target);
      Args.AddValue(KeyValueFor(AName));
      Result := VM.CallScript(TJSFunction(Fn), Handler, Args).ToBoolean;
    finally
      Args.Free;
    end;
    if (not Result) and AThrow then
      raise EJSThrow.Create('TypeError: proxy delete returned false', nil, 0, 0);
    P := TargetOwnProperty(AName);
    if Result and (P <> nil) and (not P.Configurable) then
      raise EJSThrow.Create('TypeError: proxy delete violates non-configurable property',
        nil, 0, 0);
    // Существующее свойство у non-extensible target удалить нельзя.
    // EN: An existing property of a non-extensible target cannot be deleted.
    if Result and (P <> nil) and (not TJSObject(Target).IsExtensible) then
      raise EJSThrow.Create('TypeError: proxy delete violates non-extensible target',
        nil, 0, 0);
  end
  else
    Result := TJSObject(Target).DeleteProperty(AName, AThrow);
end;


function SameValueValue(const A, B: TJSValue): Boolean;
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
          Exit(True);
        if NA = 0 then
          Exit((1 / NA) = (1 / NB));
        Result := NA = NB;
      end;
    jvkBigInt, jvkString, jvkSymbol:
      Result := A.StringValue = B.StringValue;
  else
    Result := A = B;
  end;
end;

function CloneProperty(AHeap: TJSHeap; P: TJSProperty): TJSProperty;
begin
  if P = nil then
    Exit(nil);
  if P.Kind = jpkAccessor then
    Result := TJSProperty.CreateAccessor(P.Name, P.Getter, P.Setter,
      P.Enumerable, P.Configurable)
  else
    Result := TJSProperty.CreateData(P.Name, P.Value, P.Writable, P.Enumerable,
      P.Configurable);
end;

function DescriptorProperty(AHeap: TJSHeap; const AName: UnicodeString;
  ADesc: TJSObject): TJSProperty;
var
  HasValue, HasWritable, HasGet, HasSet, HasEnumerable, HasConfigurable: Boolean;
  Enumerable, Configurable, Writable: Boolean;
  V, G, S: TJSValue;
begin
  // ToPropertyDescriptor: поля читаются в спековом порядке enumerable,
  // configurable, value, writable, get, set; это важно для proxy-наблюдателей.
  // EN: ToPropertyDescriptor reads fields in spec order enumerable,
  // configurable, value, writable, get, set; this matters for proxy observers.
  Enumerable := False;
  Configurable := False;
  Writable := False;
  V := AHeap.Undefined;
  G := AHeap.Undefined;
  S := AHeap.Undefined;
  HasEnumerable := ADesc.HasProperty('enumerable');
  if HasEnumerable then
    Enumerable := ADesc.Get('enumerable').ToBoolean;
  HasConfigurable := ADesc.HasProperty('configurable');
  if HasConfigurable then
    Configurable := ADesc.Get('configurable').ToBoolean;
  HasValue := ADesc.HasProperty('value');
  if HasValue then
    V := ADesc.Get('value');
  HasWritable := ADesc.HasProperty('writable');
  if HasWritable then
    Writable := ADesc.Get('writable').ToBoolean;
  HasGet := ADesc.HasProperty('get');
  if HasGet then
  begin
    G := ADesc.Get('get');
    if (not G.IsUndefined) and (not (G is TJSFunction)) then
      raise EJSThrow.Create('TypeError: descriptor getter is not callable', nil,
        0, 0);
  end;
  HasSet := ADesc.HasProperty('set');
  if HasSet then
  begin
    S := ADesc.Get('set');
    if (not S.IsUndefined) and (not (S is TJSFunction)) then
      raise EJSThrow.Create('TypeError: descriptor setter is not callable', nil,
        0, 0);
  end;
  if (HasGet or HasSet) and (HasValue or HasWritable) then
    raise EJSThrow.Create(
      'TypeError: descriptor cannot be both accessor and data', nil, 0, 0);
  if HasGet or HasSet then
    Result := TJSProperty.CreateAccessor(AName, G, S, HasEnumerable and
      Enumerable, HasConfigurable and Configurable)
  else
    Result := TJSProperty.CreateData(AName, V, HasWritable and Writable,
      HasEnumerable and Enumerable, HasConfigurable and Configurable);
end;

function TJSProxyState.Descriptor(const AName: UnicodeString): TJSProperty;
var
  Args: TJSValueList;
  Fn, R, G, S, RG, RS: TJSValue;
  P: TJSProperty;
begin
  Check;
  Fn := Trap('getOwnPropertyDescriptor');
  if not (Fn is TJSFunction) then
    Exit(CacheDescriptor(AName,
      CloneProperty(Heap, TargetOwnProperty(AName))));
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    Args.AddValue(KeyValueFor(AName));
    R := VM.CallScript(TJSFunction(Fn), Handler, Args);
  finally
    Args.Free;
  end;
  P := TargetOwnProperty(AName);
  if R.IsUndefined then
  begin
    if (P <> nil) and ((not P.Configurable) or
      (not TJSObject(Target).IsExtensible)) then
      raise EJSThrow.Create('TypeError: proxy descriptor trap omits target property',
        nil, 0, 0);
    Exit(nil);
  end;
  if not R.IsObject then
    raise EJSThrow.Create('TypeError: proxy descriptor trap returned non-object',
      nil, 0, 0);
  Result := CacheDescriptor(AName,
    DescriptorProperty(Heap, AName, TJSObject(R)));
  if (P = nil) and (not TJSObject(Target).IsExtensible) then
    raise EJSThrow.Create('TypeError: proxy descriptor violates non-extensible target',
      nil, 0, 0);
  if (not Result.Configurable) and ((P = nil) or P.Configurable) then
    raise EJSThrow.Create('TypeError: proxy descriptor is non-configurable',
      nil, 0, 0);
  // resultDesc non-configurable + явно writable:false, а targetDesc writable.
  // EN: resultDesc non-configurable + explicit writable:false while targetDesc
  // EN: is writable.
  if (not Result.Configurable) and (P <> nil) and (P.Kind = jpkData) and
    P.Writable and TJSObject(R).HasProperty('writable') and
    (not TJSObject(R).Get('writable').ToBoolean) then
    raise EJSThrow.Create('TypeError: proxy descriptor violates writable target',
      nil, 0, 0);
  if (P <> nil) and (not P.Configurable) then
  begin
    if Result.Configurable then
      raise EJSThrow.Create('TypeError: proxy descriptor made configurable',
        nil, 0, 0);
    // Non-configurable target property: enumerable, kind and (for data/accessor)
    // values must match the target descriptor.
    if Result.Enumerable <> P.Enumerable then
      raise EJSThrow.Create('TypeError: proxy descriptor changes enumerable',
        nil, 0, 0);
    if Result.Kind <> P.Kind then
      raise EJSThrow.Create('TypeError: proxy descriptor changes property kind',
        nil, 0, 0);
    if P.Kind = jpkData then
    begin
      if (not P.Writable) and (Result.Writable or
        (not SameValueValue(Result.Value, P.Value))) then
        raise EJSThrow.Create('TypeError: proxy descriptor violates data property',
          nil, 0, 0);
    end
    else
    begin
      if P.Getter <> nil then
        G := P.Getter
      else
        G := Heap.Undefined;
      if P.Setter <> nil then
        S := P.Setter
      else
        S := Heap.Undefined;
      if Result.Getter <> nil then
        RG := Result.Getter
      else
        RG := Heap.Undefined;
      if Result.Setter <> nil then
        RS := Result.Setter
      else
        RS := Heap.Undefined;
      if (not SameValueValue(RG, G)) or (not SameValueValue(RS, S)) then
        raise EJSThrow.Create('TypeError: proxy descriptor violates accessor property',
          nil, 0, 0);
    end;
  end;
end;

// ToLength для результата ownKeys-ловушки: NaN/<=0 -> 0, Infinity и значения
// больше 2^53-1 -> 9007199254740991, иначе floor.
// EN: ToLength for the ownKeys trap result.
function ProxyToLength(const AValue: TJSValue): Int64;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if IsNaN(N) or (N <= 0) then
    Exit(0);
  if N >= 9007199254740991.0 then
    Exit(9007199254740991);
  Result := Trunc(N);
end;

procedure TJSProxyState.CollectOwnKeys(AList: TJSStringList);
var
  Args: TJSValueList;
  Fn, Keys, Key: TJSValue;
  Arr: TJSObject;
  P: TJSProperty;
  TrapKeys, TargetKeys: TJSStringList;
  I, Len: Int64;
  TargetExtensible: Boolean;
  KeyName: UnicodeString;
begin
  Check;
  Fn := Trap('ownKeys');
  if not (Fn is TJSFunction) then
  begin
    TJSObject(Target).CollectOwnKeys(AList);
    Exit;
  end;
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    Keys := VM.CallScript(TJSFunction(Fn), Handler, Args);
  finally
    Args.Free;
  end;
  if not Keys.IsObject then
    raise EJSThrow.Create('TypeError: proxy ownKeys returned non-object', nil, 0,
      0);
  Arr := TJSObject(Keys);
  Len := ProxyToLength(Arr.Get('length'));
  TrapKeys := TJSStringList.Create;
  TargetKeys := TJSStringList.Create;
  try
    // TrapKeys/TargetKeys используют ленивый хеш-индекс TJSStringList
    // (Count >= 32), поэтому проверка дубликатов и наличие ключей target
    // выполняются в среднем за O(1), а не за O(N^2) линейным поиском.
    // EN: TrapKeys/TargetKeys use the lazy TJSStringList hash index
    // (Count >= 32), so duplicate and target-key membership checks are O(1)
    // average instead of O(N^2) linear scans.
    for I := 0 to Len - 1 do
    begin
      Key := Arr.Get(UnicodeString(IntToStr(I)));
      if not (Key.IsString or Key.IsSymbol) then
        raise EJSThrow.Create('TypeError: proxy ownKeys returned non-string key',
          nil, 0, 0);
      if TrapKeys.HasName(Key.PropertyKey) then
        raise EJSThrow.Create('TypeError: proxy ownKeys contains duplicate keys',
          nil, 0, 0);
      TrapKeys.AddName(Key.PropertyKey);
      AList.AddName(Key.PropertyKey);
    end;
    // [[OwnPropertyKeys]] цели виртуален: учитывает Array.length, typed arrays
    // и вложенные proxy.
    // EN: Target [[OwnPropertyKeys]] is virtual: includes Array.length, typed
    // arrays and nested proxies.
    TJSObject(Target).CollectOwnKeys(TargetKeys);
    TargetExtensible := TJSObject(Target).IsExtensible;
    if (not TargetExtensible) and (TrapKeys.Count <> TargetKeys.Count) then
      raise EJSThrow.Create('TypeError: proxy ownKeys violates non-extensible target',
        nil, 0, 0);
    for I := 0 to TargetKeys.Count - 1 do
    begin
      KeyName := TargetKeys.NameAt(I);
      if not TrapKeys.HasName(KeyName) then
      begin
        if not TargetExtensible then
          raise EJSThrow.Create('TypeError: proxy ownKeys omits target key',
            nil, 0, 0);
        P := TargetOwnProperty(KeyName);
        if (P <> nil) and (not P.Configurable) then
          raise EJSThrow.Create('TypeError: proxy ownKeys omits non-configurable key',
            nil, 0, 0);
      end;
    end;
  finally
    TargetKeys.Free;
    TrapKeys.Free;
  end;
end;

function TJSProxyState.FillOwnProperties(APM: TJSPropertyMap): Boolean;
var
  AList: TJSStringList;
  P: TJSProperty;
  I: Integer;
begin
  Check;
  APM.Clear;
  AList := TJSStringList.Create;
  try
    CollectOwnKeys(AList);
    for I := 0 to AList.Count - 1 do
    begin
      P := Descriptor(AList.NameAt(I));
      if P = nil then
        APM.Put(TJSProperty.CreateData(AList.NameAt(I), Heap.Undefined,
          True, False, True))
      else
        APM.Put(CloneProperty(Heap, P));
    end;
  finally
    AList.Free;
  end;
  Result := True;
end;

function TJSProxyState.DefineData(const AName: UnicodeString; AValue: TJSValue;
  AHasValue, AWritable, AHasWritable, AEnumerable, AHasEnumerable,
  AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  Args: TJSValueList;
  Fn, Desc: TJSValue;
  D: TJSObject;
  P: TJSProperty;
begin
  Check;
  Fn := Trap('defineProperty');
  if not (Fn is TJSFunction) then
    // Полный Desc (включая отсутствующие поля) уходит в target.[[DefineOwnProperty]]
    // без пересборки: иначе теряются inherited-атрибуты и exotic Array.length.
    // EN: The full Desc (including absent fields) is forwarded to
    // EN: target.[[DefineOwnProperty]] unchanged; rebuilding it would lose
    // EN: inherited attributes and exotic Array.length.
    Exit(TJSObject(Target).DefineDataPropertyEx(AName, AValue, AHasValue,
      AWritable, AHasWritable, AEnumerable, AHasEnumerable, AConfigurable,
      AHasConfigurable));
  D := Heap.NewObject(Heap.ObjectPrototype);
  if AHasValue then
    D.DefineDataProperty('value', AValue, True, True, True);
  if AHasWritable then
    D.DefineDataProperty('writable', Heap.NewBoolean(AWritable), True, True, True);
  if AHasEnumerable then
    D.DefineDataProperty('enumerable', Heap.NewBoolean(AEnumerable), True, True,
      True);
  if AHasConfigurable then
    D.DefineDataProperty('configurable', Heap.NewBoolean(AConfigurable), True,
      True, True);
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    Args.AddValue(KeyValueFor(AName));
    Args.AddValue(D);
    Desc := VM.CallScript(TJSFunction(Fn), Handler, Args);
  finally
    Args.Free;
  end;
  Result := Desc.ToBoolean;
  if not Result then
    Exit;
  // Инварианты 9.5.6: проверяем только поля, реально присутствующие в Desc.
  // EN: 9.5.6 invariants: validate only fields actually present in Desc.
  P := TargetOwnProperty(AName);
  if AHasConfigurable and (not AConfigurable) then
  begin
    if (P = nil) or P.Configurable then
      raise EJSThrow.Create('TypeError: proxy defineProperty set configurable false',
        nil, 0, 0);
  end;
  if P = nil then
  begin
    // 9.5.6 step 19: targetDesc undefined + non-extensible target — TypeError
    // для любого Desc, включая generic {}.
    if not TJSObject(Target).IsExtensible then
      raise EJSThrow.Create('TypeError: proxy defineProperty on non-extensible target',
        nil, 0, 0);
  end
  else
  begin
    // 9.5.6 step 20: IsCompatiblePropertyDescriptor для non-configurable target.
    if (not P.Configurable) and AHasConfigurable and AConfigurable then
      raise EJSThrow.Create('TypeError: proxy defineProperty made configurable',
        nil, 0, 0);
    if (not P.Configurable) and AHasEnumerable and
      (AEnumerable <> P.Enumerable) then
      raise EJSThrow.Create('TypeError: proxy defineProperty changed enumerable',
        nil, 0, 0);
    if AHasValue or AHasWritable then
    begin
      if P.Kind = jpkAccessor then
        raise EJSThrow.Create('TypeError: proxy defineProperty changed accessor to data',
          nil, 0, 0);
      if (not P.Configurable) and P.Writable and AHasWritable and
        (not AWritable) then
        raise EJSThrow.Create('TypeError: proxy defineProperty made writable target read-only',
          nil, 0, 0);
      if (not P.Configurable) and (not P.Writable) then
      begin
        if AHasWritable and AWritable then
          raise EJSThrow.Create('TypeError: proxy defineProperty made property writable',
            nil, 0, 0);
        if AHasValue and (not SameValueValue(AValue, P.Value)) then
          raise EJSThrow.Create('TypeError: proxy defineProperty violates data property',
            nil, 0, 0);
      end;
    end;
  end;
end;

function TJSProxyState.DefineAccessor(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  Args: TJSValueList;
  Fn, Desc: TJSValue;
  D: TJSObject;
  P: TJSProperty;
  G, S: TJSValue;
begin
  Check;
  Fn := Trap('defineProperty');
  if not (Fn is TJSFunction) then
    Exit(TJSObject(Target).DefineAccessorPropertyEx(AName, AGetter, ASetter,
      AHasGetter, AHasSetter, AEnumerable, AHasEnumerable, AConfigurable,
      AHasConfigurable));
  D := Heap.NewObject(Heap.ObjectPrototype);
  if AHasGetter then
    D.DefineDataProperty('get', AGetter, True, True, True);
  if AHasSetter then
    D.DefineDataProperty('set', ASetter, True, True, True);
  if AHasEnumerable then
    D.DefineDataProperty('enumerable', Heap.NewBoolean(AEnumerable), True, True,
      True);
  if AHasConfigurable then
    D.DefineDataProperty('configurable', Heap.NewBoolean(AConfigurable), True,
      True, True);
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    Args.AddValue(KeyValueFor(AName));
    Args.AddValue(D);
    Desc := VM.CallScript(TJSFunction(Fn), Handler, Args);
  finally
    Args.Free;
  end;
  Result := Desc.ToBoolean;
  if not Result then
    Exit;
  P := TargetOwnProperty(AName);
  if AHasConfigurable and (not AConfigurable) then
  begin
    if (P = nil) or P.Configurable then
      raise EJSThrow.Create('TypeError: proxy defineProperty set configurable false',
        nil, 0, 0);
  end;
  if P = nil then
  begin
    if not TJSObject(Target).IsExtensible then
      raise EJSThrow.Create('TypeError: proxy defineProperty on non-extensible target',
        nil, 0, 0);
  end
  else
  begin
    if (not P.Configurable) and AHasConfigurable and AConfigurable then
      raise EJSThrow.Create('TypeError: proxy defineProperty made configurable',
        nil, 0, 0);
    if (not P.Configurable) and AHasEnumerable and
      (AEnumerable <> P.Enumerable) then
      raise EJSThrow.Create('TypeError: proxy defineProperty changed enumerable',
        nil, 0, 0);
    if AHasGetter or AHasSetter then
    begin
      if P.Kind = jpkData then
      begin
        if not P.Configurable then
          raise EJSThrow.Create('TypeError: proxy defineProperty changed data to accessor',
            nil, 0, 0);
      end
      else if not P.Configurable then
      begin
        if P.Getter <> nil then
          G := P.Getter
        else
          G := Heap.Undefined;
        if P.Setter <> nil then
          S := P.Setter
        else
          S := Heap.Undefined;
        if AHasGetter and (not SameValueValue(AGetter, G)) then
          raise EJSThrow.Create('TypeError: proxy defineProperty changed getter',
            nil, 0, 0);
        if AHasSetter and (not SameValueValue(ASetter, S)) then
          raise EJSThrow.Create('TypeError: proxy defineProperty changed setter',
            nil, 0, 0);
      end;
    end;
  end;
end;

function TJSProxyState.Proto: TJSObject;
var
  Args: TJSValueList;
  Fn, R: TJSValue;
begin
  Check;
  Fn := Trap('getPrototypeOf');
  if not (Fn is TJSFunction) then
    Exit(TJSObject(Target).VisiblePrototype);
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    R := VM.CallScript(TJSFunction(Fn), Handler, Args);
  finally
    Args.Free;
  end;
  if R.IsNull then
    Result := nil
  else if R.IsObject then
    Result := TJSObject(R)
  else
    raise EJSThrow.Create('TypeError: proxy getPrototypeOf returned non-object',
      nil, 0, 0);
  if (not TJSObject(Target).IsExtensible) and
    (TJSObject(Target).VisiblePrototype <> Result) then
    raise EJSThrow.Create('TypeError: proxy getPrototypeOf violates non-extensible target',
      nil, 0, 0);
end;

function TJSProxyState.SetProto(APrototype: TJSObject): Boolean;
var
  Args: TJSValueList;
  Fn, R: TJSValue;
begin
  Check;
  Fn := Trap('setPrototypeOf');
  if not (Fn is TJSFunction) then
    Exit(TJSObject(Target).TrySetPrototype(APrototype));
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    if APrototype = nil then
      Args.AddValue(Heap.Null)
    else
      Args.AddValue(APrototype);
    R := VM.CallScript(TJSFunction(Fn), Handler, Args);
  finally
    Args.Free;
  end;
  Result := R.ToBoolean;
  if not Result then
    Exit;
  if TJSObject(Target).IsExtensible then
    Exit;
  if TJSObject(Target).GetPrototypeForTraversal <> APrototype then
    raise EJSThrow.Create('TypeError: proxy setPrototypeOf violates target prototype',
      nil, 0, 0);
  Result := True;
end;

function TJSProxyState.Extensible: Boolean;
var
  Args: TJSValueList;
  Fn: TJSValue;
begin
  Check;
  Fn := Trap('isExtensible');
  if not (Fn is TJSFunction) then
    Exit(TJSObject(Target).IsExtensible);
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    Result := VM.CallScript(TJSFunction(Fn), Handler, Args).ToBoolean;
  finally
    Args.Free;
  end;
  if Result <> TJSObject(Target).IsExtensible then
    raise EJSThrow.Create('TypeError: proxy isExtensible trap result mismatch',
      nil, 0, 0);
end;

function TJSProxyState.Prevent: Boolean;
var
  Args: TJSValueList;
  Fn: TJSValue;
begin
  Check;
  Fn := Trap('preventExtensions');
  if not (Fn is TJSFunction) then
    Exit(TJSObject(Target).PreventExtensions);
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    Result := VM.CallScript(TJSFunction(Fn), Handler, Args).ToBoolean;
  finally
    Args.Free;
  end;
  if Result and TJSObject(Target).IsExtensible then
    raise EJSThrow.Create('TypeError: proxy preventExtensions violated target',
      nil, 0, 0);
end;

function MakeArgsArray(AHeap: TJSHeap; AArgs: TJSValueList): TJSArray;
var
  I: Integer;
begin
  Result := AHeap.NewArray(AHeap.ArrayPrototype);
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
      Result.DefineDataProperty(UnicodeString(IntToStr(I)), AArgs.ValueAt(I),
        True, True, True);
  Result.SetLengthValue(AHeap.NewNumber(AArgs.Count));
end;

function TJSProxyState.Apply(const AThis: TJSValue; AArgs: TJSValueList;
  const AProxy: TJSValue): TJSValue;
var
  Args, CallArgs: TJSValueList;
  Fn, R: TJSValue;
begin
  Check;
  Fn := Trap('apply');
  if not (Fn is TJSFunction) then
  begin
    if not (Target is TJSFunction) then
      raise EJSThrow.Create('TypeError: proxy target is not callable', nil, 0, 0);
    if TJSFunction(Target).Host <> nil then
      Exit(TJSFunction(Target).Host.CallScriptFunction(TJSFunction(Target),
        AThis, AArgs));
    Exit(TJSFunction(Target).Call(AThis, AArgs));
  end;
  Args := TJSValueList.Create;
  CallArgs := TJSValueList.Create;
  try
    Args.AddValue(Target);
    Args.AddValue(AThis);
    Args.AddValue(MakeArgsArray(Heap, AArgs));
    R := VM.CallScript(TJSFunction(Fn), Handler, Args);
  finally
    Args.Free;
    CallArgs.Free;
  end;
  Result := R;
end;

function TJSProxyState.Construct(AArgs: TJSValueList; const AProxy,
  ANewTarget: TJSValue): TJSValue;
var
  Args: TJSValueList;
  Fn, R: TJSValue;
begin
  Check;
  Fn := Trap('construct');
  if not (Fn is TJSFunction) then
  begin
    if (not (Target is TJSFunction)) or (not TJSFunction(Target).IsConstructor) then
      raise EJSThrow.Create('TypeError: proxy target is not a constructor', nil,
        0, 0);
    if VM <> nil then
      Exit(VM.ConstructScriptFunctionEx(TJSFunction(Target), AArgs, ANewTarget));
    Exit(TJSFunction(Target).Construct(AArgs));
  end;
  Args := TJSValueList.Create;
  try
    Args.AddValue(Target);
    Args.AddValue(MakeArgsArray(Heap, AArgs));
    Args.AddValue(ANewTarget);
    R := VM.CallScript(TJSFunction(Fn), Handler, Args);
  finally
    Args.Free;
  end;
  if not R.IsObject then
    raise EJSThrow.Create('TypeError: proxy construct returned non-object', nil,
      0, 0);
  Result := R;
end;

function ProxyStateOf(const AValue: TJSValue): TJSProxyState;
begin
  if AValue is TJSProxy then
    Exit(TJSProxy(AValue).State);
  if AValue is TJSProxyFunction then
    Exit(TJSProxyFunction(AValue).State);
  Result := nil;
end;

constructor TJSProxy.Create(AHeap: TJSHeap; AVM: TJSVM;
  ATarget, AHandler: TJSObject);
begin
  // ClassName не наследуется от target: object.prototype.toString должен
  // давать [object Object] (Array/Function определяются через IsArrayObject и
  // проверку TJSFunction).
  inherited Create(AHeap, ATarget.Prototype, 'Object');
  FObjFlags := FObjFlags or jofIsProxy;
  FState := TJSProxyState.Create(AHeap, AVM, ATarget, AHandler);
end;

destructor TJSProxy.Destroy;
begin
  FState.Free;
  inherited Destroy;
end;

function TJSProxy.Get(const AName: UnicodeString): TJSValue;
begin
  Result := FState.Get(AName, Self);
end;

function TJSProxy.GetWithReceiver(const AName: UnicodeString;
  const AReceiver: TJSValue): TJSValue;
begin
  Result := FState.Get(AName, AReceiver);
end;

procedure TJSProxy.Put(const AName: UnicodeString; AValue: TJSValue;
  AThrow: Boolean);
begin
  FState.Put(AName, AValue, Self, AThrow);
end;

function TJSProxy.SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
  const AReceiver: TJSValue; AThrow: Boolean): Boolean;
begin
  Result := FState.Put(AName, AValue, AReceiver, AThrow);
end;

function TJSProxy.HasProperty(const AName: UnicodeString): Boolean;
begin
  Result := FState.Has(AName);
end;

function TJSProxy.DeleteProperty(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
begin
  Result := FState.Delete(AName, AThrow);
end;

function TJSProxy.GetOwnProperty(const AName: UnicodeString): TJSProperty;
begin
  Result := FState.Descriptor(AName);
end;


function TJSProxy.DefineDataPropertyEx(const AName: UnicodeString;
  AValue: TJSValue; AHasValue, AWritable, AHasWritable, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
begin
  Result := FState.DefineData(AName, AValue, AHasValue, AWritable, AHasWritable,
    AEnumerable, AHasEnumerable, AConfigurable, AHasConfigurable);
end;

function TJSProxy.DefineAccessorPropertyEx(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
begin
  Result := FState.DefineAccessor(AName, AGetter, ASetter, AHasGetter,
    AHasSetter, AEnumerable, AHasEnumerable, AConfigurable, AHasConfigurable);
end;

function TJSProxy.GetProperties: TJSPropertyMap;
var
  PM: TJSPropertyMap;
begin
  PM := inherited GetProperties;
  FState.FillOwnProperties(PM);
  Result := PM;
end;

procedure TJSProxy.CollectOwnKeys(AList: TJSStringList);
begin
  FState.CollectOwnKeys(AList);
end;

function TJSProxy.DefineDataProperty(const AName: UnicodeString; AValue: TJSValue;
  AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
begin
  Result := FState.DefineData(AName, AValue, True, AWritable, True, AEnumerable,
    True, AConfigurable, True);
end;

function TJSProxy.DefineAccessorProperty(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
begin
  Result := FState.DefineAccessor(AName, AGetter, ASetter, True, True,
    AEnumerable, True, AConfigurable, True);
end;

function TJSProxy.DefaultValue(AHint: TJSValueKind): TJSValue;
begin
  // ToPrimitive должен вызывать @@toPrimitive с this = proxy, а Get получать
  // свойства через прокси-ловушки; делегирование target теряло receiver.
  // EN: ToPrimitive must call @@toPrimitive with this = proxy and perform Gets
  // through proxy traps; delegating to target lost the receiver.
  Result := inherited DefaultValue(AHint);
end;

function TJSProxy.VisiblePrototype: TJSObject;
begin
  Result := FState.Proto;
end;

function TJSProxy.GetPrototypeForTraversal: TJSObject;
begin
  Result := FState.Proto;
end;

function TJSProxy.IsProxyObject: Boolean;
begin
  Result := True;
end;

function TJSProxy.TrySetPrototype(APrototype: TJSObject): Boolean;
begin
  Result := FState.SetProto(APrototype);
end;

procedure TJSProxy.SetPrototype(APrototype: TJSObject);
begin
  if not FState.SetProto(APrototype) then
    raise EJSThrow.Create('TypeError: cannot set proxy prototype', nil, 0, 0);
end;

function TJSProxy.IsExtensible: Boolean;
begin
  Result := FState.Extensible;
end;

function TJSProxy.PreventExtensions: Boolean;
begin
  Result := FState.Prevent;
end;

function TJSProxy.IsArrayObject: Boolean;
begin
  FState.Check;
  Result := TJSObject(FState.Target).IsArrayObject;
end;

procedure TJSProxy.CheckFunctionRealm;
begin
  GetFunctionRealm;
end;

function TJSProxy.GetFunctionRealm: TJSRealm;
begin
  FState.Check;
  if FState.Target is TJSObject then
    Result := TJSObject(FState.Target).GetFunctionRealm
  else
    Result := nil;
end;

procedure TJSProxy.PropertyDefined(const AName: UnicodeString;
  const AValue: TJSValue; AIsAccessor: Boolean);
begin
  TJSObject(FState.Target).PropertyDefined(AName, AValue, AIsAccessor);
end;

procedure TJSProxy.TraceChildren(AHeap: TJSHeap);
begin
  if FState <> nil then
    FState.Trace(AHeap);
  inherited TraceChildren(AHeap);
end;

constructor TJSProxyFunction.Create(AHeap: TJSHeap; AVM: TJSVM;
  ATarget: TJSFunction; AHandler: TJSObject);
begin
  FState := TJSProxyState.Create(AHeap, AVM, ATarget, AHandler);
  FInitializing := True;
  try
    inherited CreateNative(AHeap, 'Proxy', 0, nil, nil);
  except
    FState.Free;
    FState := nil;
    raise;
  end;
  FInitializing := False;
  FObjFlags := FObjFlags or jofIsProxy;
  IsConstructor := ATarget.IsConstructor;
end;

destructor TJSProxyFunction.Destroy;
begin
  FState.Free;
  inherited Destroy;
end;

function TJSProxyFunction.Call(const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
begin
  if Heap.NativeConstructing then
  begin
    if Heap.NativeNewTarget <> nil then
      Result := FState.Construct(AArgs, Self, Heap.NativeNewTarget)
    else
      Result := FState.Construct(AArgs, Self, Self);
  end
  else
    Result := FState.Apply(AThis, AArgs, Self);
end;

function TJSProxyFunction.Construct(AArgs: TJSValueList): TJSValue;
begin
  Result := FState.Construct(AArgs, Self, Self);
end;

function TJSProxyFunction.Get(const AName: UnicodeString): TJSValue;
begin
  Result := FState.Get(AName, Self);
end;

function TJSProxyFunction.GetWithReceiver(const AName: UnicodeString;
  const AReceiver: TJSValue): TJSValue;
begin
  Result := FState.Get(AName, AReceiver);
end;

procedure TJSProxyFunction.Put(const AName: UnicodeString; AValue: TJSValue;
  AThrow: Boolean);
begin
  FState.Put(AName, AValue, Self, AThrow);
end;

function TJSProxyFunction.SetWithReceiver(const AName: UnicodeString;
  AValue: TJSValue; const AReceiver: TJSValue; AThrow: Boolean): Boolean;
begin
  Result := FState.Put(AName, AValue, AReceiver, AThrow);
end;

function TJSProxyFunction.HasProperty(const AName: UnicodeString): Boolean;
begin
  Result := FState.Has(AName);
end;

function TJSProxyFunction.DeleteProperty(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
begin
  Result := FState.Delete(AName, AThrow);
end;

function TJSProxyFunction.GetOwnProperty(const AName: UnicodeString): TJSProperty;
begin
  Result := FState.Descriptor(AName);
end;


function TJSProxyFunction.DefineDataPropertyEx(const AName: UnicodeString;
  AValue: TJSValue; AHasValue, AWritable, AHasWritable, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
begin
  Result := FState.DefineData(AName, AValue, AHasValue, AWritable, AHasWritable,
    AEnumerable, AHasEnumerable, AConfigurable, AHasConfigurable);
end;

function TJSProxyFunction.DefineAccessorPropertyEx(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
begin
  Result := FState.DefineAccessor(AName, AGetter, ASetter, AHasGetter,
    AHasSetter, AEnumerable, AHasEnumerable, AConfigurable, AHasConfigurable);
end;

function TJSProxyFunction.GetProperties: TJSPropertyMap;
var
  PM: TJSPropertyMap;
begin
  PM := inherited GetProperties;
  FState.FillOwnProperties(PM);
  Result := PM;
end;

procedure TJSProxyFunction.CollectOwnKeys(AList: TJSStringList);
begin
  FState.CollectOwnKeys(AList);
end;

function TJSProxyFunction.DefineDataProperty(const AName: UnicodeString;
  AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
begin
  if FInitializing then
    Exit(inherited DefineDataProperty(AName, AValue, AWritable, AEnumerable,
      AConfigurable));
  Result := FState.DefineData(AName, AValue, True, AWritable, True, AEnumerable,
    True, AConfigurable, True);
end;

function TJSProxyFunction.DefineAccessorProperty(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
begin
  if FInitializing then
    Exit(inherited DefineAccessorProperty(AName, AGetter, ASetter, AEnumerable,
      AConfigurable));
  Result := FState.DefineAccessor(AName, AGetter, ASetter, True, True,
    AEnumerable, True, AConfigurable, True);
end;

function TJSProxyFunction.DefaultValue(AHint: TJSValueKind): TJSValue;
begin
  Result := inherited DefaultValue(AHint);
end;

function TJSProxyFunction.VisiblePrototype: TJSObject;
begin
  Result := FState.Proto;
end;

function TJSProxyFunction.GetPrototypeForTraversal: TJSObject;
begin
  Result := FState.Proto;
end;

function TJSProxyFunction.IsProxyObject: Boolean;
begin
  Result := True;
end;

function TJSProxyFunction.TrySetPrototype(APrototype: TJSObject): Boolean;
begin
  Result := FState.SetProto(APrototype);
end;

procedure TJSProxyFunction.SetPrototype(APrototype: TJSObject);
begin
  if not FState.SetProto(APrototype) then
    raise EJSThrow.Create('TypeError: cannot set proxy prototype', nil, 0, 0);
end;

function TJSProxyFunction.IsExtensible: Boolean;
begin
  Result := FState.Extensible;
end;

function TJSProxyFunction.PreventExtensions: Boolean;
begin
  Result := FState.Prevent;
end;

function TJSProxyFunction.IsArrayObject: Boolean;
begin
  FState.Check;
  Result := TJSObject(FState.Target).IsArrayObject;
end;

procedure TJSProxyFunction.CheckFunctionRealm;
begin
  GetFunctionRealm;
end;

function TJSProxyFunction.GetFunctionRealm: TJSRealm;
begin
  FState.Check;
  if FState.Target is TJSObject then
    Result := TJSObject(FState.Target).GetFunctionRealm
  else
    Result := nil;
end;

procedure TJSProxyFunction.TraceChildren(AHeap: TJSHeap);
begin
  if FState <> nil then
    FState.Trace(AHeap);
  inherited TraceChildren(AHeap);
end;

constructor TJSProxySupport.Create(AHeap: TJSHeap; AGlobal: TJSObject;
  AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
  FVM := AVM;
end;

procedure TJSProxySupport.DefineNative(AObject: TJSObject;
  const AName: AnsiString; ACallback: TJSFunctionCallback; ALength: Integer;
  AUserData: Pointer);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    AUserData);
  AObject.DefineDataProperty(UnicodeString(AName), Fn, True, False, True);
end;

function MakeProxy(AHeap: TJSHeap; AVM: TJSVM; const ATarget,
  AHandler: TJSValue): TJSValue;
begin
  if (not ATarget.IsObject) or (not AHandler.IsObject) then
    raise EJSThrow.Create('TypeError: Proxy target and handler must be objects',
      nil, 0, 0);
  if ATarget is TJSFunction then
    Result := TJSProxyFunction.Create(AHeap, AVM, TJSFunction(ATarget),
      TJSObject(AHandler))
  else
    Result := TJSProxy.Create(AHeap, AVM, TJSObject(ATarget),
      TJSObject(AHandler));
  AHeap.Register(Result.AsObject);
end;

function TJSProxySupport.ProxyConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not FHeap.NativeConstructing then
    raise EJSThrow.Create('TypeError: Proxy requires new', nil, 0, 0);
  if (AArgs = nil) or (AArgs.Count < 2) then
    raise EJSThrow.Create('TypeError: Proxy requires target and handler', nil, 0,
      0);
  Result := MakeProxy(FHeap, FVM, AArgs.ValueAt(0), AArgs.ValueAt(1));
end;

function TJSProxySupport.ProxyRevocable(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  P, Revoke: TJSValue;
  Obj: TJSObject;
  Args: TJSValueList;
begin
  if (AArgs = nil) or (AArgs.Count < 2) then
    raise EJSThrow.Create('TypeError: Proxy.revocable requires target and handler',
      nil, 0, 0);
  P := MakeProxy(FHeap, FVM, AArgs.ValueAt(0), AArgs.ValueAt(1));
  Revoke := FHeap.NewNativeFunction('', 0, @ProxyRevoke,
    Pointer(P));
  TJSFunction(Revoke).DefineDataProperty('__proxy', P, False, False, False);
  Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  Obj.DefineDataProperty('proxy', P, True, True, True);
  Obj.DefineDataProperty('revoke', Revoke, True, True, True);
  Result := Obj;
end;

function TJSProxySupport.ProxyRevoke(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: TJSProxyState;
begin
  if AUserData <> nil then
  begin
    S := ProxyStateOf(TJSValue(AUserData));
    if S <> nil then
      S.Revoked := True;
  end;
  Result := FHeap.Undefined;
end;

procedure TJSProxySupport.Setup;
begin
  FCtor := FHeap.NewNativeFunction('Proxy', 2, @ProxyConstructor, nil);
  FCtor.IsConstructor := True;
  FCtor.DeferPrototypeLookup := True;
  DefineNative(FCtor, 'revocable', @ProxyRevocable, 2, nil);
  FGlobal.DefineDataProperty('Proxy', FCtor, True, False, True);
end;

end.
