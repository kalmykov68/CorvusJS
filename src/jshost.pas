unit jshost;
{$mode objfpc}{$H+}

{ jshost — внутренняя реализация API Pascal-объектов (M12). / Internal Pascal-object API.
  EN: Wraps TObject as TJSObject; manual property/method registration, optional BindPublished via TypInfo.
  Назначение: wrapper TJSObject вокруг TObject, ручная регистрация свойств и
  методов, опциональный BindPublished через TypInfo.
  Устройство: TJSHostObject хранит TObject и список binding-записей;
  свойства/методы — TJSHostFunction, которые трассируют owner-wrapper, поэтому
  извлечённый метод не оставляет висячий указатель. Движок не владеет
  Pascal-объектом; хосту нужно вызывать DetachObject перед его освобождением.
  Связи: использует jscore/TypInfo; вызывается jsengine.
  EN: Purpose: wrap TObject as TJSObject with manual property/method registration and optional BindPublished.
  EN: Design: TJSHostObject stores TObject and bindings; host functions trace owner wrapper.
  EN: Engine does not own TObject; host must call DetachObject before freeing it.
  EN: Links: uses jscore/TypInfo; called by jsengine.
  Host wrappers are cached by the engine; BindIndexedProperty registers
  indexed properties with raw TJSValue indexes and TJSIndexedPropertyRef tokens. }

interface

uses
  SysUtils, Classes, TypInfo, jscore;

function WrapObject(AHeap: TJSHeap; AObject: TObject): TJSObject;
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
procedure DetachObject(AWrapper: TJSObject);

implementation

type
  TJSHostMode = (hgmGet, hgmSet, hgmCall, hgmRTTIGet, hgmRTTISet);

  TJSHostEntry = class
  public
    Name: UnicodeString;
    Mode: TJSHostMode;
    Getter: TJSHostGetter;
    Setter: TJSHostSetter;
    Method: TJSHostMethod;
    PropInfo: PPropInfo;
    Indexed: Boolean;
    IndexedGetter: TJSHostIndexedGetter;
    IndexedSetter: TJSHostIndexedSetter;
  end;

  TJSHostEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSHostEntry;
    procedure AddEntry(AEntry: TJSHostEntry);
    function FindByName(const AName: UnicodeString): TJSHostEntry;
  end;

  TJSHostFunction = class(TJSFunction)
  private
    FOwner: TJSObject;
    FEntry: TJSHostEntry;
    FMode: TJSHostMode;
  public
    constructor Create(AHeap: TJSHeap; AOwner: TJSObject; AEntry: TJSHostEntry;
      AMode: TJSHostMode; const AName: UnicodeString; ALength: Integer);
    function Call(const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSHostObject = class(TJSObject)
  private
    FHost: TObject;
    FEntries: TJSHostEntryList;
    FDetached: Boolean;
    function FindIndexedEntry(const AName: UnicodeString): TJSHostEntry;
  public
    constructor Create(AHeap: TJSHeap; AObject: TObject);
    destructor Destroy; override;
    procedure Detach;
    function MatchesHostObject(AObject: TObject): Boolean; override;
    function GetResolvedHostObject: TObject; override;
    function SupportsUnknownPropertyResolution: Boolean; override;
    function AllowsPrototypePropertyCache: Boolean; override;
    function Get(const AName: UnicodeString): TJSValue; override;
    function GetById(ANameId: Integer; const AName: UnicodeString): TJSValue; override;
    function GetWithReceiver(const AName: UnicodeString;
      const AReceiver: TJSValue): TJSValue; override;
    function TryGetIndexedPropertyRef(const AName: UnicodeString;
      out ARef: TJSValue): Boolean; override;
    property HostObject: TObject read FHost;
    property Detached: Boolean read FDetached;
    property Entries: TJSHostEntryList read FEntries;
  end;

  // Внутренний GC-токен индексированного свойства: создаётся при чтении
  // базового member-выражения перед `[index]` и потребляется следующим
  // Get/Put computed property. Трассирует owner-wrapper, поэтому его записи
  // и Pascal-объект живы на время вычисления индекса.
  // EN: Internal GC token of an indexed property: created for the base member
  // expression before `[index]` and consumed by the next computed Get/Put.
  // Traces the owner wrapper so its entries and Pascal object stay alive while
  // the index expression is evaluated.
  TJSHostIndexedRef = class(TJSObject)
  private
    FOwner: TJSHostObject;
    FEntry: TJSHostEntry;
  public
    constructor Create(AHeap: TJSHeap; AOwner: TJSHostObject;
      AEntry: TJSHostEntry);
    procedure TraceChildren(AHeap: TJSHeap); override;
    function GetIndexedRef(const AIndex: TJSValue): TJSValue; override;
    procedure PutIndexedRef(const AIndex, AValue: TJSValue;
      AThrow: Boolean); override;
  end;

function TJSHostEntryList.EntryAt(AIndex: Integer): TJSHostEntry;
begin
  Result := TJSHostEntry(Items[AIndex]);
end;

procedure TJSHostEntryList.AddEntry(AEntry: TJSHostEntry);
begin
  inherited Add(Pointer(AEntry));
end;

function TJSHostEntryList.FindByName(const AName: UnicodeString): TJSHostEntry;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if EntryAt(I).Name = AName then
      Exit(EntryAt(I));
  Result := nil;
end;

constructor TJSHostObject.Create(AHeap: TJSHeap; AObject: TObject);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'Object');
  FHost := AObject;
  FEntries := TJSHostEntryList.Create;
  FDetached := False;
end;

destructor TJSHostObject.Destroy;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do
    FEntries.EntryAt(I).Free;
  FEntries.Free;
  inherited Destroy;
end;

procedure TJSHostObject.Detach;
begin
  FDetached := True;
  FHost := nil;
  Heap.UnregisterHostWrapper(Self);
end;

function TJSHostObject.MatchesHostObject(AObject: TObject): Boolean;
begin
  Result := (not FDetached) and (FHost = AObject);
end;

function TJSHostObject.GetResolvedHostObject: TObject;
begin
  if FDetached then
    Result := nil
  else
    Result := FHost;
end;

function TJSHostObject.SupportsUnknownPropertyResolution: Boolean;
begin
  Result := (not FDetached) and (FHost <> nil);
end;

function TJSHostObject.AllowsPrototypePropertyCache: Boolean;
begin
  Result := False;
end;

function TJSHostObject.FindIndexedEntry(const AName: UnicodeString): TJSHostEntry;
var
  I: Integer;
  E: TJSHostEntry;
begin
  for I := 0 to FEntries.Count - 1 do
  begin
    E := FEntries.EntryAt(I);
    if E.Indexed and (E.Name = AName) then
      Exit(E);
  end;
  Result := nil;
end;

function TJSHostObject.Get(const AName: UnicodeString): TJSValue;
begin
  if FindIndexedEntry(AName) <> nil then
    raise EJSThrow.Create('TypeError: indexed property ''' +
      AnsiString(AName) + ''' requires an index', nil, 0, 0);
  Result := inherited Get(AName);
end;

function TJSHostObject.GetById(ANameId: Integer;
  const AName: UnicodeString): TJSValue;
begin
  if FindIndexedEntry(AName) <> nil then
    raise EJSThrow.Create('TypeError: indexed property ''' +
      AnsiString(AName) + ''' requires an index', nil, 0, 0);
  Result := inherited GetById(ANameId, AName);
end;

function TJSHostObject.GetWithReceiver(const AName: UnicodeString;
  const AReceiver: TJSValue): TJSValue;
begin
  if FindIndexedEntry(AName) <> nil then
    raise EJSThrow.Create('TypeError: indexed property ''' +
      AnsiString(AName) + ''' requires an index', nil, 0, 0);
  Result := inherited GetWithReceiver(AName, AReceiver);
end;

function TJSHostObject.TryGetIndexedPropertyRef(const AName: UnicodeString;
  out ARef: TJSValue): Boolean;
var
  E: TJSHostEntry;
  R: TJSHostIndexedRef;
begin
  ARef := nil;
  Result := False;
  E := FindIndexedEntry(AName);
  if E = nil then
    Exit;
  R := TJSHostIndexedRef.Create(Heap, Self, E);
  Heap.Register(R);
  ARef := R;
  Result := True;
end;

constructor TJSHostIndexedRef.Create(AHeap: TJSHeap; AOwner: TJSHostObject;
  AEntry: TJSHostEntry);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'Object');
  FObjFlags := FObjFlags or jofIsIndexedRef;
  FOwner := AOwner;
  FEntry := AEntry;
end;

procedure TJSHostIndexedRef.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if FOwner <> nil then
    AHeap.MarkValue(FOwner);
end;

function TJSHostIndexedRef.GetIndexedRef(const AIndex: TJSValue): TJSValue;
begin
  if (FOwner = nil) or FOwner.Detached or (FOwner.HostObject = nil) then
    raise EJSThrow.Create('TypeError: detached host object', nil, 0, 0);
  if not Assigned(FEntry.IndexedGetter) then
    raise EJSThrow.Create('TypeError: property has no getter', nil, 0, 0);
  Heap.EnterNative;
  try
    Result := FEntry.IndexedGetter(FOwner.HostObject, AIndex);
    if Result = nil then
      Result := Heap.Undefined;
  finally
    Heap.LeaveNative;
  end;
end;

procedure TJSHostIndexedRef.PutIndexedRef(const AIndex, AValue: TJSValue;
  AThrow: Boolean);
begin
  if (FOwner = nil) or FOwner.Detached or (FOwner.HostObject = nil) then
    raise EJSThrow.Create('TypeError: detached host object', nil, 0, 0);
  if not Assigned(FEntry.IndexedSetter) then
  begin
    if AThrow then
      raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
    Exit;
  end;
  Heap.EnterNative;
  try
    if AValue = nil then
      FEntry.IndexedSetter(FOwner.HostObject, AIndex, Heap.Undefined)
    else
      FEntry.IndexedSetter(FOwner.HostObject, AIndex, AValue);
  finally
    Heap.LeaveNative;
  end;
end;

constructor TJSHostFunction.Create(AHeap: TJSHeap; AOwner: TJSObject;
  AEntry: TJSHostEntry; AMode: TJSHostMode; const AName: UnicodeString;
  ALength: Integer);
begin
  inherited CreateNative(AHeap, AName, ALength, nil, nil);
  FOwner := AOwner;
  FEntry := AEntry;
  FMode := AMode;
end;

// RTTI getter для простых published-свойств; неподдерживаемые типы дают
// undefined, чтобы их можно было заменить явным binding-ом.
// EN: RTTI getter for simple published properties; unsupported types yield undefined so they can
// EN: be replaced by an explicit binding.
function RTTIGetValue(AHeap: TJSHeap; AObject: TObject;
  AProp: PPropInfo): TJSValue;
var
  T: TTypeKind;
  I: Int64;
begin
  if AProp = nil then
    Exit(AHeap.Undefined);
  T := AProp^.PropType^.Kind;
  case T of
    tkInteger, tkInt64, tkQWord:
      begin
        I := GetOrdProp(AObject, AProp);
        Result := AHeap.NewNumber(I);
      end;
    tkFloat:
      Result := AHeap.NewNumber(GetFloatProp(AObject, AProp));
    tkBool:
      Result := AHeap.NewBoolean(GetOrdProp(AObject, AProp) <> 0);
    tkSString, tkLString, tkAString, tkWString, tkUString:
      Result := AHeap.NewString(UnicodeString(GetStrProp(AObject, AProp)));
    tkEnumeration:
      Result := AHeap.NewString(UnicodeString(GetEnumName(AProp^.PropType,
        GetOrdProp(AObject, AProp))));
  else
    Result := AHeap.Undefined;
  end;
end;

// RTTI setter: числа/строки/boolean/enum; ошибки конверсии — EJSThrow.
// EN: RTTI setter: numbers/strings/boolean/enum; conversion errors are EJSThrow.
procedure RTTISetValue(AObject: TObject; AProp: PPropInfo;
  const AValue: TJSValue);
var
  T: TTypeKind;
  S: UnicodeString;
  E: Integer;
begin
  if AProp = nil then
    raise EJSThrow.Create('TypeError: invalid published property', nil, 0, 0);
  T := AProp^.PropType^.Kind;
  case T of
    tkInteger, tkInt64, tkQWord:
      SetOrdProp(AObject, AProp, Trunc(AValue.ToNumber));
    tkFloat:
      SetFloatProp(AObject, AProp, AValue.ToNumber);
    tkBool:
      SetOrdProp(AObject, AProp, Ord(AValue.ToBoolean));
    tkSString, tkLString, tkAString, tkWString, tkUString:
      begin
        S := AValue.ToString;
        SetStrProp(AObject, AProp, S);
      end;
    tkEnumeration:
      begin
        if AValue.IsString then
        begin
          E := GetEnumValue(AProp^.PropType, AnsiString(AValue.ToString));
          if E < 0 then
            raise EJSThrow.Create('TypeError: invalid enum value', nil, 0, 0);
        end
        else
          E := Trunc(AValue.ToNumber);
        SetOrdProp(AObject, AProp, E);
      end;
  else
    raise EJSThrow.Create('TypeError: unsupported published property', nil, 0, 0);
  end;
end;

// Вызов binding-функции. Native-depth запрещает GC во время пользовательского
// getter/setter/method; DetachObject превращает вызов в TypeError.
// EN: Binding function call. Native-depth forbids GC during user getter/setter/method;
// EN: DetachObject turns call into TypeError.
function TJSHostFunction.Call(const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  H: TJSHostObject;
begin
  if (FOwner = nil) or (FEntry = nil) then
    raise EJSThrow.Create('TypeError: detached host object', nil, 0, 0);
  H := TJSHostObject(FOwner);
  if H.Detached or (H.HostObject = nil) then
    raise EJSThrow.Create('TypeError: detached host object', nil, 0, 0);
  Heap.EnterNative;
  try
    case FMode of
      hgmGet:
        begin
          if not Assigned(FEntry.Getter) then
            raise EJSThrow.Create('TypeError: property has no getter', nil, 0, 0);
          Result := FEntry.Getter(H.HostObject);
        end;
      hgmSet:
        begin
          if not Assigned(FEntry.Setter) then
            raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
          if (AArgs = nil) or (AArgs.Count = 0) then
            FEntry.Setter(H.HostObject, Heap.Undefined)
          else
            FEntry.Setter(H.HostObject, AArgs.ValueAt(0));
          Result := Heap.Undefined;
        end;
      hgmCall:
        begin
          if not Assigned(FEntry.Method) then
            raise EJSThrow.Create('TypeError: method is not bound', nil, 0, 0);
          Result := FEntry.Method(H.HostObject, AThis, AArgs);
        end;
      hgmRTTIGet:
        Result := RTTIGetValue(Heap, H.HostObject, FEntry.PropInfo);
      hgmRTTISet:
        begin
          if (AArgs = nil) or (AArgs.Count = 0) then
            RTTISetValue(H.HostObject, FEntry.PropInfo, Heap.Undefined)
          else
            RTTISetValue(H.HostObject, FEntry.PropInfo, AArgs.ValueAt(0));
          Result := Heap.Undefined;
        end;
    end;
    if Result = nil then
      Result := Heap.Undefined;
  finally
    Heap.LeaveNative;
  end;
end;

// Извлечённый метод должен удерживать wrapper живым: отмечаем owner, чтобы
// записи binding-ов и TObject не остались с висячим указателем.
// EN: Extracted method must keep wrapper alive: mark owner so binding records and TObject do not
// EN: become dangling pointers.
procedure TJSHostFunction.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if FOwner <> nil then
    AHeap.MarkValue(FOwner);
end;

// Создаёт GC-wrapper вокруг TObject; объект не становится собственностью
// движка и не освобождается автоматически.
// EN: Creates a GC wrapper around TObject; object does not become engine-owned and is not freed
// EN: automatically.
function WrapObject(AHeap: TJSHeap; AObject: TObject): TJSObject;
begin
  if AObject <> nil then
  begin
    Result := AHeap.FindHostWrapper(AObject);
    if Result <> nil then
      Exit;
  end;
  Result := TJSHostObject.Create(AHeap, AObject);
  AHeap.Register(Result);
  if AObject <> nil then
    AHeap.RegisterHostWrapper(AObject, Result);
end;

function AsHostWrapper(AWrapper: TJSObject): TJSHostObject;
begin
  if not (AWrapper is TJSHostObject) then
    raise EArgumentException.Create('wrapper was not created by WrapObject');
  Result := TJSHostObject(AWrapper);
end;

// Accessor-свойство: getter/setter — методы хоста; отсутствие setter-а
// делает свойство read-only.
// EN: Accessor property: getter/setter are host methods; missing setter makes the property
// EN: read-only.
procedure BindProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostGetter;
  ASetter: TJSHostSetter; AEnumerable: Boolean; AConfigurable: Boolean);
var
  W: TJSHostObject;
  E: TJSHostEntry;
  G, S: TJSFunction;
begin
  W := AsHostWrapper(AWrapper);
  if W.Detached then
    raise EArgumentException.Create('host object is detached');
  E := W.Entries.FindByName(AName);
  if E <> nil then
  begin
    if E.Indexed then
      raise EArgumentException.Create('host property is already indexed');
    E.Getter := AGetter;
    E.Setter := ASetter;
    E.Method := nil;
    E.PropInfo := nil;
  end
  else
  begin
    E := TJSHostEntry.Create;
    E.Name := AName;
    E.Getter := AGetter;
    E.Setter := ASetter;
    W.Entries.AddEntry(E);
  end;
  G := TJSHostFunction.Create(W.Heap, W, E, hgmGet, AName, 0);
  W.Heap.Register(G);
  S := nil;
  if Assigned(ASetter) then
  begin
    S := TJSHostFunction.Create(W.Heap, W, E, hgmSet, AName, 1);
    W.Heap.Register(S);
  end;
  W.DefineAccessorProperty(AName, G, S, AEnumerable, AConfigurable);
end;

// Метод — обычная native-функция с owner-wrapper; FPC не даёт method-RTTI,
// поэтому список методов задаётся хостом явно.
// EN: Method is a plain native function with owner wrapper; FPC provides no method RTTI, so
// EN: method list is specified explicitly by host.
procedure BindMethod(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; ACallback: TJSHostMethod; ALength: Integer);
var
  W: TJSHostObject;
  E: TJSHostEntry;
  F: TJSFunction;
begin
  W := AsHostWrapper(AWrapper);
  if W.Detached then
    raise EArgumentException.Create('host object is detached');
  E := W.Entries.FindByName(AName);
  if E <> nil then
  begin
    if E.Indexed then
      raise EArgumentException.Create('host property is already indexed');
    E.Method := ACallback;
    E.Getter := nil;
    E.Setter := nil;
    E.PropInfo := nil;
  end
  else
  begin
    E := TJSHostEntry.Create;
    E.Name := AName;
    E.Method := ACallback;
    W.Entries.AddEntry(E);
  end;
  F := TJSHostFunction.Create(W.Heap, W, E, hgmCall, AName, ALength);
  W.Heap.Register(F);
  W.DefineDataProperty(AName, F, False, False, False);
end;

// Индексированное свойство: Host wrapper получает отдельный entry, не
// создающий обычного JS-свойства. Доступ к нему возможен только через
// синтаксис `obj.Name[index]`; plain `obj.Name` даёт TypeError.
// EN: Indexed property: the host wrapper gets a separate entry without a normal
// JS property. It is accessible only through `obj.Name[index]`; plain
// `obj.Name` throws TypeError.
procedure BindIndexedProperty(AWrapper: TJSObject; AObject: TObject;
  const AName: UnicodeString; AGetter: TJSHostIndexedGetter;
  ASetter: TJSHostIndexedSetter);
var
  W: TJSHostObject;
  E: TJSHostEntry;
begin
  if not Assigned(AGetter) then
    raise EArgumentException.Create('BindIndexedProperty: getter is nil');
  W := AsHostWrapper(AWrapper);
  if W.Detached then
    raise EArgumentException.Create('host object is detached');
  E := W.Entries.FindByName(AName);
  if E <> nil then
  begin
    if not E.Indexed then
      raise EArgumentException.Create('host property already exists');
    E.IndexedGetter := AGetter;
    E.IndexedSetter := ASetter;
  end
  else
  begin
    if W.GetOwnPropertyDirect(AName) <> nil then
      raise EArgumentException.Create('host property already exists');
    E := TJSHostEntry.Create;
    E.Name := AName;
    E.Indexed := True;
    E.IndexedGetter := AGetter;
    E.IndexedSetter := ASetter;
    W.Entries.AddEntry(E);
    W.FObjFlags := W.FObjFlags or jofHasIndexedProps;
  end;
end;

// Автоматически подключает published-свойства через TypInfo; методы не
// обходятся. PropList выделяется через GetMem и освобождается после привязки.
// EN: Automatically binds published properties via TypInfo; methods are not traversed. PropList
// EN: is allocated via GetMem and freed after binding.
procedure BindPublished(AWrapper: TJSObject; AObject: TObject);
var
  W: TJSHostObject;
  PropList: PPropList;
  Count, I: Integer;
  P: PPropInfo;
  E: TJSHostEntry;
  G, S: TJSFunction;
begin
  W := AsHostWrapper(AWrapper);
  if AObject = nil then
    raise EArgumentException.Create('BindPublished: object is nil');
  if AObject.ClassInfo = nil then
    Exit;
  Count := GetTypeData(PTypeInfo(AObject.ClassInfo))^.PropCount;
  if Count = 0 then
    Exit;
  GetMem(PropList, Count * SizeOf(Pointer));
  try
    Count := GetPropList(AObject, PropList);
    for I := 0 to Count - 1 do
    begin
      P := PropList^[I];
      E := TJSHostEntry.Create;
      E.Name := UnicodeString(P^.Name);
      E.PropInfo := P;
      W.Entries.AddEntry(E);
      G := TJSHostFunction.Create(W.Heap, W, E, hgmRTTIGet, E.Name, 0);
      W.Heap.Register(G);
      S := TJSHostFunction.Create(W.Heap, W, E, hgmRTTISet, E.Name, 1);
      W.Heap.Register(S);
      W.DefineAccessorProperty(E.Name, G, S, True, False);
    end;
  finally
    FreeMem(PropList);
  end;
end;

procedure DetachObject(AWrapper: TJSObject);
begin
  AsHostWrapper(AWrapper).Detach;
end;

end.
