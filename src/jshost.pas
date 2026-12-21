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
  EN: Links: uses jscore/TypInfo; called by jsengine. }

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
  end;

  TJSHostEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSHostEntry;
    procedure AddEntry(AEntry: TJSHostEntry);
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
  public
    constructor Create(AHeap: TJSHeap; AObject: TObject);
    destructor Destroy; override;
    procedure Detach;
    function MatchesHostObject(AObject: TObject): Boolean; override;
    property HostObject: TObject read FHost;
    property Detached: Boolean read FDetached;
    property Entries: TJSHostEntryList read FEntries;
  end;

function TJSHostEntryList.EntryAt(AIndex: Integer): TJSHostEntry;
begin
  Result := TJSHostEntry(Items[AIndex]);
end;

procedure TJSHostEntryList.AddEntry(AEntry: TJSHostEntry);
begin
  inherited Add(Pointer(AEntry));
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
end;

function TJSHostObject.MatchesHostObject(AObject: TObject): Boolean;
begin
  Result := (not FDetached) and (FHost = AObject);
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
  Result := TJSHostObject.Create(AHeap, AObject);
  AHeap.Register(Result);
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
  E := TJSHostEntry.Create;
  E.Name := AName;
  E.Getter := AGetter;
  E.Setter := ASetter;
  W.Entries.AddEntry(E);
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
  E := TJSHostEntry.Create;
  E.Name := AName;
  E.Method := ACallback;
  W.Entries.AddEntry(E);
  F := TJSHostFunction.Create(W.Heap, W, E, hgmCall, AName, ALength);
  W.Heap.Register(F);
  W.DefineDataProperty(AName, F, False, False, False);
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
