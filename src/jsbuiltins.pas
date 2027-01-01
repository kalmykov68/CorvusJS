unit jsbuiltins;
{$mode objfpc}{$H+}

{ jsbuiltins — базовые встроенные объекты и прототипы.
  Per-realm: Setup вызывается для каждого TJSRealm; Error-прототипы/конструкторы и ObjectCtor сохраняются в TJSRealm.
  Per-realm: Setup runs per TJSRealm; Error prototypes/constructors and ObjectCtor are stored in TJSRealm.
  Назначение: создаёт Object.prototype, Function.prototype, Array.prototype,
  конструкторы Object/Array/Function/Error и минимальные методы (toString,
  valueOf, hasOwnProperty, generic push/pop/join с ES2015 ToLength, isArray,
  print); Object.prototype.toString учитывает Symbol.toStringTag, включая
  примитивы через ToObject; __defineGetter__/__defineSetter__ — Annex B.
  Function.prototype.caller/arguments — канонический %ThrowTypeError% per-realm;
  legacy caller/arguments живут собственными свойствами non-strict script-функций
  (создаются в jsvm).
  Устройство: TJSBuiltins получает heap/global/env и создаёт нативные функции-
  замыкания; порядок важен: Function.prototype создаётся до методов Object,
  чтобы все функции наследовали call/apply/toString. ArrayConstructor сам
  создаёт TJSArray и читает NewTarget.prototype, поэтому ArrayCtor помечен
  DeferPrototypeLookup (opConstruct fast-path без лишнего receiver-объекта).
  Связи: вызывается jsengine до jsstdlib/jsjson/jsdate/jsregex.
  EN: Purpose: creates base prototypes/constructors and minimal methods.
  EN: Design: TJSBuiltins receives heap/global/env and creates native closures;
  EN: Function.prototype is created before Object methods so functions inherit them.
  EN: Links: called by jsengine before jsstdlib/jsjson/jsdate/jsregex.

  EN: jsbuiltins — base built-in objects and prototypes.
  Purpose: creates Object.prototype, Function.prototype, Array.prototype,
  Object/Array/Function/Error constructors and minimal methods (toString,
  valueOf, hasOwnProperty, generic push/pop/join, isArray, print);
  Object.prototype.toString honors Symbol.toStringTag.
  Function.prototype.caller/arguments are the per-realm canonical
  %ThrowTypeError%; legacy caller/arguments are own properties of non-strict
  script functions (created in jsvm).
  Design: TJSBuiltins receives heap/global/env and creates native closure
  functions; order matters: Function.prototype is created before Object methods so
  all functions inherit call/apply/toString. ArrayConstructor creates TJSArray
  itself and reads NewTarget.prototype, so ArrayCtor sets DeferPrototypeLookup
  (opConstruct fast path without an extra receiver object).
  Links: called by jsengine before jsstdlib/jsjson/jsdate/jsregex. }

interface

uses
  SysUtils, Math, jscore;

type
  TJSBuiltins = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FGlobalEnv: TJSEnv;
    FObjectCtor: TJSFunction;
    function EmptyFunction(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function FunctionRestrictedProperty(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function PrintFunction(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ToObjectValue(const AValue: TJSValue): TJSObject;
    function ObjectConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectToString(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectValueOf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectProtoGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectProtoSetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function HasOwnProperty(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function IsPrototypeOf(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function PropertyIsEnumerable(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectProtoLookupGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectProtoLookupSetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectProtoDefineGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ObjectProtoDefineSetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SetPropertyOrThrow(AObject: TJSObject; const AName: UnicodeString;
      AValue: TJSValue): Boolean;
    function ArrayConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayPush(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayPop(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayJoin(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayToString(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ArrayIsArray(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ErrorConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ErrorIsError(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ErrorToString(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineMethod(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer);
    procedure DefineGlobal(const AName: AnsiString; AValue: TJSValue;
      AWritable: Boolean; AConfigurable: Boolean = True);
    function NewConstructor(const AName: AnsiString;
      ACallback: TJSFunctionCallback; APrototype: TJSObject;
      ALength: Integer): TJSFunction;
    procedure SetupErrorType(const AName: AnsiString; APrototype,
      AParentCtor: TJSObject);
  public
    constructor Create(AHeap: TJSHeap; AGlobalEnv: TJSEnv; AGlobal: TJSObject);
    procedure Setup;
  end;

implementation

// ES2015 ToLength: NaN/отрицательные -> 0, Infinity/большие -> 2^53-1.
// EN: ES2015 ToLength: NaN/negative -> 0, Infinity/large -> 2^53-1.
function ToLengthValue(const AValue: TJSValue): Int64;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if IsNaN(N) or (N <= 0) then
    Exit(0);
  if IsInfinite(N) or (N >= 9007199254740991.0) then
    Exit(9007199254740991);
  Result := Trunc(N);
end;

// Длина array-like объекта через ES2015 ToLength (generic Array-методы).
// EN: Array-like length via ES2015 ToLength (generic Array methods).
function BuiltinArrayLength(AObject: TJSObject): Int64;
begin
  Result := ToLengthValue(AObject.Get('length'));
end;

// Set(O, P, V, true) с полной семантикой OrdinarySet. Для Array.length
// отдельно проверяем writable: jscore ArraySetLength считает запись того же
// значения успешной даже при non-writable length, тогда как [[Set]] обязан
// вернуть false и бросить TypeError.
// EN: Set(O, P, V, true) with full OrdinarySet semantics. Array.length is
// checked separately: jscore ArraySetLength treats writing the same value as
// success even when length is non-writable, while [[Set]] must fail and throw.
function TJSBuiltins.SetPropertyOrThrow(AObject: TJSObject;
  const AName: UnicodeString; AValue: TJSValue): Boolean;
begin
  if (AObject is TJSArray) and AObject.IsArrayObject and (AName = 'length') and
    (not TJSArray(AObject).LengthWritable) then
    raise EJSThrow.Create('TypeError: array length is read-only', nil, 0, 0);
  Result := AObject.SetWithReceiver(AName, AValue, AObject, True);
  if not Result then
    raise EJSThrow.Create('TypeError: cannot set property', nil, 0, 0);
end;

constructor TJSBuiltins.Create(AHeap: TJSHeap; AGlobalEnv: TJSEnv;
  AGlobal: TJSObject);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobalEnv := AGlobalEnv;
  FGlobal := AGlobal;
end;

// Методы прототипов: writable, non-enumerable, configurable.
// EN: Prototype methods: writable, non-enumerable, configurable.
procedure TJSBuiltins.DefineMethod(AObject: TJSObject; const AName: AnsiString;
  ACallback: TJSFunctionCallback; ALength: Integer);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback, nil);
  AObject.DefineDataProperty(UnicodeString(AName), Fn, True, False, True);
end;

procedure TJSBuiltins.DefineGlobal(const AName: AnsiString; AValue: TJSValue;
  AWritable: Boolean; AConfigurable: Boolean);
begin
  FGlobal.DefineDataProperty(UnicodeString(AName), AValue, AWritable, False,
    AConfigurable);
end;

// Создаёт native-конструктор, связывает его с prototype и ставит обратный
// constructor на прототип.
// EN: Creates a native constructor, links it with prototype, and sets reverse constructor on the
// EN: prototype.
function TJSBuiltins.NewConstructor(const AName: AnsiString;
  ACallback: TJSFunctionCallback; APrototype: TJSObject;
  ALength: Integer): TJSFunction;
begin
  Result := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback,
    Pointer(APrototype));
  Result.IsConstructor := True;
  Result.DefineDataProperty('prototype', APrototype, False, False, False);
  APrototype.DefineDataProperty('constructor', Result, True, False, True);
end;

procedure TJSBuiltins.SetupErrorType(const AName: AnsiString;
  APrototype, AParentCtor: TJSObject);
var
  Proto: TJSObject;
  Fn: TJSFunction;
begin
  Proto := FHeap.NewObject(APrototype);
  Proto.DefineDataProperty('name', FHeap.NewString(UnicodeString(AName)),
    True, False, True);
  Proto.DefineDataProperty('message', FHeap.NewString(''), True, False, True);
  DefineMethod(Proto, 'toString', @ErrorToString, 0);
  Fn := NewConstructor(AName, @ErrorConstructor, Proto, 1);
  // Error конструкторы сами читают newTarget.prototype после конверсии
  // message; VM не должен делать дополнительный observable Get.
  // EN: Error constructors read newTarget.prototype only after message
  // conversion; the VM must not perform an extra observable Get.
  Fn.DeferPrototypeLookup := True;
  // Конструкторы подтипов наследуют от Error (ES5 15.11.3).
  // EN: Subtype constructors inherit from Error (ES5 15.11.3).
  Fn.Prototype := AParentCtor;
  if AName = 'EvalError' then
  begin
    FHeap.CurrentRealm.EvalErrorPrototype := Proto;
    FHeap.CurrentRealm.EvalErrorCtor := Fn;
  end
  else if AName = 'RangeError' then
  begin
    FHeap.CurrentRealm.RangeErrorPrototype := Proto;
    FHeap.CurrentRealm.RangeErrorCtor := Fn;
  end
  else if AName = 'ReferenceError' then
  begin
    FHeap.CurrentRealm.ReferenceErrorPrototype := Proto;
    FHeap.CurrentRealm.ReferenceErrorCtor := Fn;
  end
  else if AName = 'SyntaxError' then
  begin
    FHeap.CurrentRealm.SyntaxErrorPrototype := Proto;
    FHeap.CurrentRealm.SyntaxErrorCtor := Fn;
  end
  else if AName = 'TypeError' then
  begin
    FHeap.CurrentRealm.TypeErrorPrototype := Proto;
    FHeap.CurrentRealm.TypeErrorCtor := Fn;
  end
  else if AName = 'URIError' then
  begin
    FHeap.CurrentRealm.URIErrorPrototype := Proto;
    FHeap.CurrentRealm.URIErrorCtor := Fn;
  end;
  DefineGlobal(AName, Fn, True);
end;

// Порядок критичен: сначала Object.prototype и Function.prototype, затем
// методы Object и только потом конструкторы остальных встроенных объектов.
// EN: Order is critical: first Object.prototype and Function.prototype, then Object methods, and
// EN: only then constructors of remaining built-ins.
procedure TJSBuiltins.Setup;
var
  ObjProto, ArrProto, ErrProto: TJSObject;
  FnProto, Thrower: TJSFunction;
  ObjCtor, ArrCtor, FnCtor: TJSFunction;
  ErrCtor: TJSFunction;
  P: TJSProperty;
  I: Integer;
begin
  ObjProto := FHeap.NewObject(nil);
  FHeap.ObjectPrototype := ObjProto;

  FnProto := FHeap.NewNativeFunction('', 0, @EmptyFunction, nil);
  FnProto.Prototype := ObjProto;
  // FunctionPrototype должен быть установлен до создания getter/setter-
  // функций: иначе их [[Prototype]] равен nil и ToPrimitive/toString падает.
  // EN: FunctionPrototype must be set before creating getter/setter functions,
  // otherwise their [[Prototype]] is nil and ToPrimitive/toString fails.
  FHeap.FunctionPrototype := FnProto;
  // Канонический %ThrowTypeError% создаётся сразу при Setup realm:
  // Function.prototype.caller/arguments и strict arguments.callee используют
  // одну и ту же frozen-функцию; никакой поздней подмены accessor-ов нет.
  // EN: The canonical %ThrowTypeError% is created eagerly during realm Setup:
  // Function.prototype.caller/arguments and strict arguments.callee share the
  // same frozen function; there is no late accessor replacement.
  Thrower := FHeap.NewNativeFunction('', 0, @FunctionRestrictedProperty, nil);
  FHeap.CurrentRealm.ThrowTypeError := Thrower;
  Thrower.PreventExtensions;
  for I := 0 to Thrower.Properties.Count - 1 do
  begin
    P := Thrower.Properties.PropAt(I);
    P.Configurable := False;
    if P.Kind = jpkData then
      P.Writable := False;
  end;
  FnProto.DefineAccessorProperty('caller', Thrower, Thrower, False, True);
  FnProto.DefineAccessorProperty('arguments', Thrower, Thrower, False, True);

  DefineMethod(ObjProto, 'toString', @ObjectToString, 0);
  DefineMethod(ObjProto, 'toLocaleString', @ObjectToString, 0);
  DefineMethod(ObjProto, 'valueOf', @ObjectValueOf, 0);
  ObjProto.DefineAccessorProperty('__proto__',
    FHeap.NewNativeFunction('get __proto__', 0, @ObjectProtoGetter, nil),
    FHeap.NewNativeFunction('set __proto__', 1, @ObjectProtoSetter, nil),
    False, True);
  DefineMethod(ObjProto, 'hasOwnProperty', @HasOwnProperty, 1);
  DefineMethod(ObjProto, 'isPrototypeOf', @IsPrototypeOf, 1);
  DefineMethod(ObjProto, 'propertyIsEnumerable', @PropertyIsEnumerable, 1);
  DefineMethod(ObjProto, '__lookupGetter__', @ObjectProtoLookupGetter, 1);
  DefineMethod(ObjProto, '__lookupSetter__', @ObjectProtoLookupSetter, 1);
  DefineMethod(ObjProto, '__defineGetter__', @ObjectProtoDefineGetter, 2);
  DefineMethod(ObjProto, '__defineSetter__', @ObjectProtoDefineSetter, 2);

  ArrProto := FHeap.NewArray(ObjProto);
  FHeap.ArrayPrototype := ArrProto;
  DefineMethod(ArrProto, 'push', @ArrayPush, 1);
  DefineMethod(ArrProto, 'pop', @ArrayPop, 0);
  DefineMethod(ArrProto, 'join', @ArrayJoin, 1);
  DefineMethod(ArrProto, 'toString', @ArrayToString, 0);

  FGlobal.Prototype := ObjProto;
  FHeap.Global := FGlobal;

  DefineGlobal('undefined', FHeap.Undefined, False, False);
  DefineGlobal('NaN', FHeap.NewNumber(NaN), False, False);
  DefineGlobal('Infinity', FHeap.NewNumber(Infinity), False, False);
  DefineGlobal('print', FHeap.NewNativeFunction('print', 1, @PrintFunction, nil),
    True);

  ObjCtor := NewConstructor('Object', @ObjectConstructor, ObjProto, 1);
  FObjectCtor := ObjCtor;
  FHeap.CurrentRealm.ObjectCtor := ObjCtor;
  DefineGlobal('Object', ObjCtor, True);

  ArrCtor := NewConstructor('Array', @ArrayConstructor, ArrProto, 1);
  // ArrayConstructor сам создаёт TJSArray и читает NewTarget.prototype.
  // EN: ArrayConstructor creates TJSArray itself and reads NewTarget.prototype.
  ArrCtor.DeferPrototypeLookup := True;
  FHeap.CurrentRealm.ArrayCtor := ArrCtor;
  ArrCtor.DefineDataProperty('isArray',
    FHeap.NewNativeFunction('isArray', 1, @ArrayIsArray, nil), True, False, True);
  DefineGlobal('Array', ArrCtor, True);

  FnCtor := NewConstructor('Function', @EmptyFunction, FnProto, 1);
  FHeap.CurrentRealm.FunctionCtor := FnCtor;
  DefineGlobal('Function', FnCtor, True);

  ErrProto := FHeap.NewObject(ObjProto);
  ErrProto.DefineDataProperty('name', FHeap.NewString('Error'), True, False, True);
  ErrProto.DefineDataProperty('message', FHeap.NewString(''), True, False, True);
  DefineMethod(ErrProto, 'toString', @ErrorToString, 0);
  ErrCtor := NewConstructor('Error', @ErrorConstructor, ErrProto, 1);
  ErrCtor.DeferPrototypeLookup := True;
  FHeap.CurrentRealm.ErrorPrototype := ErrProto;
  FHeap.CurrentRealm.ErrorCtor := ErrCtor;
  ErrCtor.DefineDataProperty('isError',
    FHeap.NewNativeFunction('isError', 1, @ErrorIsError, nil),
    True, False, True);
  DefineGlobal('Error', ErrCtor, True);

  SetupErrorType('EvalError', ErrProto, ErrCtor);
  SetupErrorType('RangeError', ErrProto, ErrCtor);
  SetupErrorType('ReferenceError', ErrProto, ErrCtor);
  SetupErrorType('SyntaxError', ErrProto, ErrCtor);
  SetupErrorType('TypeError', ErrProto, ErrCtor);
  SetupErrorType('URIError', ErrProto, ErrCtor);
end;

function TJSBuiltins.EmptyFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.Undefined;
end;

// %ThrowTypeError%: всегда бросает TypeError при вызове/чтении/записи.
// Legacy non-strict функции перекрывают caller/arguments собственными
// accessor-свойствами (см. jsvm.AttachLegacyFunctionProperties).
// EN: %ThrowTypeError%: always throws TypeError on call/get/set. Legacy
// non-strict functions shadow caller/arguments with own accessors (see
// jsvm.AttachLegacyFunctionProperties).
function TJSBuiltins.FunctionRestrictedProperty(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  raise EJSThrow.Create('TypeError: restricted function property', nil, 0, 0);
end;

function TJSBuiltins.PrintFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  I: Integer;
  S: UnicodeString;
begin
  S := '';
  for I := 0 to AArgs.Count - 1 do
  begin
    if I > 0 then
      S := S + ' ';
    S := S + AArgs.ValueAt(I).ToString;
  end;
  WriteLn(UTF8Encode(S));
  Result := FHeap.Undefined;
end;

// ES5 ToObject для Object.prototype методов; null/undefined дают TypeError.
// EN: ES5 ToObject for Object.prototype methods; null/undefined throw TypeError.
function TJSBuiltins.ToObjectValue(const AValue: TJSValue): TJSObject;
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

function TJSBuiltins.ObjectConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: TJSValue;
  Proto: TJSObject;
begin
  // Object called as a superclass/Reflect.construct with NewTarget != Object:
  // OrdinaryCreateFromConstructor(NewTarget, "%Object.prototype%"), ignore arg.
  // EN: Object called as a superclass/Reflect.construct with NewTarget != Object.
  if FHeap.NativeConstructing and (FHeap.NativeNewTarget <> nil) and
    (FHeap.NativeNewTarget <> FObjectCtor) then
  begin
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      FHeap.ObjectPrototype);
    Exit(FHeap.NewObject(Proto));
  end;
  if AArgs.Count = 0 then
    Exit(FHeap.NewObject(FHeap.ObjectPrototype));
  V := AArgs.ValueAt(0);
  if V.IsObject then
    Exit(V);
  if V.IsString then
    Exit(FHeap.NewStringObject(V.StringValue));
  if V.IsNumber then
    Exit(FHeap.NewNumberObject(V.NumberValue));
  if V.IsBigInt then
    Exit(FHeap.NewBigIntObject(V.StringValue));
  if V.IsBoolean then
    Exit(FHeap.NewBooleanObject(V.BoolValue));
  if V.IsSymbol then
    Exit(FHeap.NewSymbolObject(V));
  Result := FHeap.NewObject(FHeap.ObjectPrototype);
end;

function TJSBuiltins.ObjectToString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Tag: TJSValue;
  BuiltinTag: UnicodeString;
  C: UnicodeString;
  IsArr: Boolean;
  Obj: TJSObject;
begin
  if AThis.IsNull then
    Exit(FHeap.NewString('[object Null]'));
  if AThis.IsUndefined then
    Exit(FHeap.NewString('[object Undefined]'));
  // Все примитивы, кроме null/undefined, проходят через ToObject: так
  // @@toStringTag читается с prototype-а соответствующей обёртки.
  // EN: Every primitive except null/undefined goes through ToObject so that
  // @@toStringTag is read from the wrapper's prototype.
  if AThis.IsObject then
    Obj := TJSObject(AThis)
  else
    Obj := ToObjectValue(AThis);
  // IsArray (шаг 4) вычисляется до Get(@@toStringTag): Get-trap может
  // ревокировать proxy, и повторный IsArrayObject уже бросил бы TypeError.
  // EN: IsArray (step 4) is computed before Get(@@toStringTag): the Get trap
  // may revoke the proxy, so a repeated IsArrayObject would throw TypeError.
  IsArr := Obj.IsArrayObject;
  // ES2015 Symbol.toStringTag переопределяет класс объекта для тега.
  // EN: ES2015 Symbol.toStringTag overrides the object class in the tag.
  Tag := Obj.Get(FHeap.SymbolToStringTag.StringValue);
  if Tag.IsString then
    Exit(FHeap.NewString('[object ' + Tag.StringValue + ']'));
  // ES2024 Object.prototype.toString: non-string @@toStringTag игнорируется,
  // а builtinTag определяется внутренними слотами, а не ClassName
  // (Map/Set/итераторы без тега дают Object; Error-виды — Error). BigInt и
  // Symbol не входят в builtinTag: их тег задаётся только @@toStringTag.
  // EN: ES2024 Object.prototype.toString: a non-string @@toStringTag is
  // ignored, and builtinTag comes from internal slots rather than ClassName
  // (untagged Map/Set/iterators yield Object; error kinds yield Error).
  // BigInt/Symbol are not builtinTag cases; their tag comes from @@toStringTag.
  C := Obj.ClassName;
  if IsArr then
    BuiltinTag := 'Array'
  else if Obj is TJSFunction then
    BuiltinTag := 'Function'
  else if C = 'Arguments' then
    BuiltinTag := 'Arguments'
  else if C = 'Date' then
    BuiltinTag := 'Date'
  else if C = 'RegExp' then
    BuiltinTag := 'RegExp'
  else if (C = 'Error') or (C = 'EvalError') or (C = 'RangeError') or
    (C = 'ReferenceError') or (C = 'SyntaxError') or
    (C = 'TypeError') or (C = 'URIError') then
    BuiltinTag := 'Error'
  else if (C = 'Number') or (C = 'String') or (C = 'Boolean') then
    BuiltinTag := C
  else
    BuiltinTag := 'Object';
  Result := FHeap.NewString('[object ' + BuiltinTag + ']');
end;

function TJSBuiltins.ObjectValueOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
begin
  Obj := ToObjectValue(AThis);
  Result := Obj;
end;

// Object.prototype.__proto__ getter/setter (Annex B).
// EN: Object.prototype.__proto__ getter/setter (Annex B).
function TJSBuiltins.ObjectProtoGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  O: TJSObject;
  Proto: TJSObject;
begin
  O := ToObjectValue(AThis);
  // Однократное чтение VisiblePrototype: у proxy getter может ревокировать
  // между обращениями, а MOP требует один внутренний вызов [[GetPrototypeOf]].
  // EN: Single VisiblePrototype read: a proxy getter may revoke between reads,
  // and the MOP requires one [[GetPrototypeOf]] call.
  Proto := O.VisiblePrototype;
  if Proto = nil then
    Result := FHeap.Null
  else
    Result := Proto;
end;

function TJSBuiltins.ObjectProtoSetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  O: TJSObject;
  V: TJSValue;
  Status: Boolean;
begin
  Result := FHeap.Undefined;
  // B.2.2.1.2: сначала RequireObjectCoercible(this), затем проверка proto.
  // EN: B.2.2.1.2: RequireObjectCoercible(this) first, then proto checks.
  if AThis.IsNull or AThis.IsUndefined then
    raise EJSThrow.Create('TypeError: cannot convert null or undefined to object',
      nil, 0, 0);
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit;
  V := AArgs.ValueAt(0);
  if not (V.IsNull or V.IsObject) then
    Exit;
  if not AThis.IsObject then
    Exit;
  O := TJSObject(AThis);
  if V.IsNull then
    Status := O.TrySetPrototype(nil)
  else
    Status := O.TrySetPrototype(TJSObject(V));
  if not Status then
    raise EJSThrow.Create('TypeError: cannot set prototype', nil, 0, 0);
end;

function TJSBuiltins.HasOwnProperty(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Key: UnicodeString;
begin
  // ES2017: ToPropertyKey(V) вычисляется до ToObject(this), поэтому ошибка
  // ключа (ReferenceError/SyntaxError/RangeError) имеет приоритет над
  // TypeError для null/undefined this.
  // EN: ES2017: ToPropertyKey(V) runs before ToObject(this), so a key error
  // takes priority over the TypeError for a null/undefined this.
  if (AArgs <> nil) and (AArgs.Count > 0) then
    // PropertyKey сохраняет identity Symbol-ключей.
    // EN: PropertyKey preserves Symbol key identity.
    Key := AArgs.ValueAt(0).PropertyKey
  else
    Key := 'undefined';
  Obj := ToObjectValue(AThis);
  // length массива — собственное экзотическое свойство, не хранится в карте.
  // EN: Array length is an own exotic property, not stored in the property map.
  if (Obj is TJSArray) and Obj.IsArrayObject and (Key = 'length') then
    Result := FHeap.TrueValue
  else
    Result := FHeap.NewBoolean(Obj.GetOwnProperty(Key) <> nil);
end;

function TJSBuiltins.IsPrototypeOf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj, ThisObj: TJSObject;
begin
  Result := FHeap.FalseValue;
  if (AArgs.Count = 0) or (not AArgs.ValueAt(0).IsObject) then
    Exit;
  ThisObj := ToObjectValue(AThis);
  Obj := TJSObject(AArgs.ValueAt(0)).GetPrototypeForTraversal;
  while Obj <> nil do
  begin
    if Obj = ThisObj then
      Exit(FHeap.TrueValue);
    Obj := Obj.GetPrototypeForTraversal;
  end;
end;

function TJSBuiltins.PropertyIsEnumerable(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  P: TJSProperty;
  Obj: TJSObject;
  Key: UnicodeString;
begin
  // ES2017: ToPropertyKey(V) вычисляется до ToObject(this), поэтому ошибка
  // ключа (ReferenceError/SyntaxError/RangeError) имеет приоритет над
  // TypeError для null/undefined this.
  // EN: ES2017: ToPropertyKey(V) runs before ToObject(this), so a key error
  // takes priority over the TypeError for a null/undefined this.
  if (AArgs <> nil) and (AArgs.Count > 0) then
    Key := AArgs.ValueAt(0).PropertyKey
  else
    Key := 'undefined';
  Obj := ToObjectValue(AThis);
  P := Obj.GetOwnProperty(Key);
  Result := FHeap.NewBoolean((P <> nil) and P.Enumerable);
end;

function TJSBuiltins.ObjectProtoLookupGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  P: TJSProperty;
  Key: UnicodeString;
begin
  Result := FHeap.Undefined;
  Obj := ToObjectValue(AThis);
  if AArgs.Count = 0 then
    Exit;
  Key := AArgs.ValueAt(0).PropertyKey;
  while Obj <> nil do
  begin
    P := Obj.GetOwnProperty(Key);
    if P <> nil then
    begin
      if (P.Kind = jpkAccessor) and (P.Getter is TJSFunction) then
        Result := P.Getter;
      Exit;
    end;
    Obj := Obj.GetPrototypeForTraversal;
  end;
end;

function TJSBuiltins.ObjectProtoLookupSetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  P: TJSProperty;
  Key: UnicodeString;
begin
  Result := FHeap.Undefined;
  Obj := ToObjectValue(AThis);
  if AArgs.Count = 0 then
    Exit;
  Key := AArgs.ValueAt(0).PropertyKey;
  while Obj <> nil do
  begin
    P := Obj.GetOwnProperty(Key);
    if P <> nil then
    begin
      if (P.Kind = jpkAccessor) and (P.Setter is TJSFunction) then
        Result := P.Setter;
      Exit;
    end;
    Obj := Obj.GetPrototypeForTraversal;
  end;
end;

// Annex B Object.prototype.__defineGetter__/__defineSetter__: ToObject(this),
// проверка callable, ToPropertyKey и частичный accessor-дескриптор с
// enumerable/configurable=true (вторая половина существующего accessor-а
// сохраняется).
// EN: Annex B __defineGetter__/__defineSetter__: ToObject(this), callable
// check, ToPropertyKey and a partial accessor descriptor with
// enumerable/configurable=true (the other accessor half is preserved).
function TJSBuiltins.ObjectProtoDefineGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Getter: TJSValue;
  Key: UnicodeString;
begin
  Result := FHeap.Undefined;
  Obj := ToObjectValue(AThis);
  if (AArgs = nil) or (AArgs.Count < 2) or
    (not (AArgs.ValueAt(1) is TJSFunction)) then
    raise EJSThrow.Create('TypeError: getter is not callable', nil, 0, 0);
  Getter := AArgs.ValueAt(1);
  Key := AArgs.ValueAt(0).PropertyKey;
  if not Obj.DefineAccessorPropertyEx(Key, Getter, FHeap.Undefined,
    True, False, True, True, True, True) then
    raise EJSThrow.Create('TypeError: cannot define getter', nil, 0, 0);
end;

function TJSBuiltins.ObjectProtoDefineSetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Setter: TJSValue;
  Key: UnicodeString;
begin
  Result := FHeap.Undefined;
  Obj := ToObjectValue(AThis);
  if (AArgs = nil) or (AArgs.Count < 2) or
    (not (AArgs.ValueAt(1) is TJSFunction)) then
    raise EJSThrow.Create('TypeError: setter is not callable', nil, 0, 0);
  Setter := AArgs.ValueAt(1);
  Key := AArgs.ValueAt(0).PropertyKey;
  if not Obj.DefineAccessorPropertyEx(Key, FHeap.Undefined, Setter,
    False, True, True, True, True, True) then
    raise EJSThrow.Create('TypeError: cannot define setter', nil, 0, 0);
end;

function TJSBuiltins.ArrayConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Arr: TJSArray;
  I: Integer;
  Proto: TJSObject;
begin
  // Array subclass: NewTarget.prototype выбирает прототип создаваемого array.
  // EN: Array subclass: NewTarget.prototype selects the created array prototype.
  Proto := FHeap.ArrayPrototype;
  if FHeap.NativeConstructing and (FHeap.NativeNewTarget <> nil) then
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      FHeap.ArrayPrototype);
  Arr := FHeap.NewArray(Proto);
  if (AArgs.Count = 1) and AArgs.ValueAt(0).IsNumber then
    Arr.SetLengthValue(AArgs.ValueAt(0))
  else
    for I := 0 to AArgs.Count - 1 do
      Arr.Put(IntToStr(I), AArgs.ValueAt(I), False);
  Result := Arr;
end;

function TJSBuiltins.ArrayPush(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  I: Integer;
  Len: Int64;
begin
  Obj := ToObjectValue(AThis);
  Len := BuiltinArrayLength(Obj);
  if (AArgs <> nil) and (Len + AArgs.Count > 9007199254740991) then
    raise EJSThrow.Create('TypeError: invalid array length', nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) and (Obj is TJSArray) and
    ((Obj.Flags and jofIsArray) <> 0) and TJSArray(Obj).CanUseDenseFastPath and
    (TJSArray(Obj).LengthValue + AArgs.Count < JSDenseArrayMaxLength) then
  begin
    for I := 0 to AArgs.Count - 1 do
      TJSArray(Obj).DensePush(AArgs.ValueAt(I));
    Exit(FHeap.NewNumber(TJSArray(Obj).LengthValue));
  end;
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
    begin
      SetPropertyOrThrow(Obj, IntToStr(Len), AArgs.ValueAt(I));
      Inc(Len);
    end;
  SetPropertyOrThrow(Obj, 'length', FHeap.NewNumber(Len));
  Result := FHeap.NewNumber(Len);
end;

function TJSBuiltins.ArrayPop(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Len: Int64;
  Key: UnicodeString;
  V: TJSValue;
begin
  Obj := ToObjectValue(AThis);
  if (Obj is TJSArray) and ((Obj.Flags and jofIsArray) <> 0) and
    TJSArray(Obj).CanUseDenseFastPath then
  begin
    if TJSArray(Obj).DensePop(V) then
      Exit(V);
  end;
  Len := BuiltinArrayLength(Obj);
  if Len = 0 then
  begin
    SetPropertyOrThrow(Obj, 'length', FHeap.NewNumber(0));
    Exit(FHeap.Undefined);
  end;
  Key := IntToStr(Len - 1);
  // ES2024 pop: Get(O, index) без предварительного HasProperty, затем
  // DeletePropertyOrThrow и Set(length) с Throw=true.
  // EN: ES2024 pop: Get(O, index) without a prior HasProperty, then
  // DeletePropertyOrThrow and Set(length) with Throw=true.
  Result := Obj.Get(Key);
  Obj.DeleteProperty(Key, True);
  SetPropertyOrThrow(Obj, 'length', FHeap.NewNumber(Len - 1));
end;

function TJSBuiltins.ArrayJoin(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Sep, S: UnicodeString;
  I, Len: Int64;
  V: TJSValue;
begin
  Obj := ToObjectValue(AThis);
  Len := BuiltinArrayLength(Obj);
  if (AArgs <> nil) and (AArgs.Count > 0) and
    (not AArgs.ValueAt(0).IsUndefined) then
    Sep := AArgs.ValueAt(0).ToString
  else
    Sep := ',';
  S := '';
  for I := 0 to Len - 1 do
  begin
    if I > 0 then
      S := S + Sep;
    V := Obj.Get(IntToStr(I));
    if not (V.IsUndefined or V.IsNull) then
      S := S + V.ToString;
  end;
  Result := FHeap.NewString(S);
end;

function TJSBuiltins.ArrayToString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  O: TJSObject;
  M: TJSValue;
begin
  // Array.prototype.toString: Get(O,"join"); если callable — вызвать,
  // иначе Object.prototype.toString. Это даёт TypedArray.prototype.toString
  // то же function object и корректный TypeError для detached view.
  // EN: Array.prototype.toString: Get(O,"join"); call it if callable, else
  // EN: Object.prototype.toString. This gives TypedArray.prototype.toString
  // EN: the same function object and a TypeError for detached views.
  O := ToObjectValue(AThis);
  M := O.Get('join');
  if M is TJSFunction then
    Result := TJSFunction(M).Call(O, nil)
  else
    Result := ObjectToString(O, AArgs, AUserData);
end;

function TJSBuiltins.ArrayIsArray(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := FHeap.NewBoolean((AArgs.Count > 0) and AArgs.ValueAt(0).IsObject and
    TJSObject(AArgs.ValueAt(0)).IsArrayObject);
end;

function TJSBuiltins.ErrorConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Obj: TJSObject;
  Proto: TJSObject;
  ErrName: UnicodeString;
  Opt, Cause: TJSValue;
begin
  Proto := TJSObject(AUserData);
  // OrdinaryCreateFromConstructor: при newTarget (включая class X extends
  // Error) прототип берётся из newTarget.prototype.
  // EN: OrdinaryCreateFromConstructor: with a newTarget (including class X
  // extends Error) the prototype comes from newTarget.prototype.
  if FHeap.NativeConstructing and (FHeap.NativeNewTarget <> nil) then
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget, Proto);
  ErrName := Proto.Get('name').ToString;
  if ErrName = '' then
    ErrName := 'Error';
  Obj := FHeap.NewObjectWithClass(Proto, ErrName);
  // ES2015 ErrorConstructor: message определяется только для не-undefined.
  // EN: ES2015 ErrorConstructor: message is only defined for non-undefined.
  if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) then
    Obj.DefineDataProperty('message', FHeap.NewString(AArgs.ValueAt(0).ToString),
      True, False, True);
  // ES2022 Error.cause: options = ToObject(options); own/inherited 'cause'
  // is installed even when its value is undefined. Primitive/null options are
  // ignored.
  // EN: ES2022 Error.cause: options = ToObject(options); a present 'cause'
  // (even undefined) is installed. Primitive/null options are ignored.
  if AArgs.Count > 1 then
  begin
    Opt := AArgs.ValueAt(1);
    if Opt.IsObject and TJSObject(Opt).HasProperty('cause') then
    begin
      Cause := TJSObject(Opt).Get('cause');
      Obj.DefineDataProperty('cause', Cause, True, False, True);
    end;
  end;
  Result := Obj;
end;

// ES2026 Error.isError: проверяет внутренний Error-класс объектов движка.
// EN: ES2026 Error.isError: checks the engine's internal Error class name.
function TJSBuiltins.ErrorIsError(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: TJSValue;
  N: UnicodeString;
begin
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit(FHeap.FalseValue);
  V := AArgs.ValueAt(0);
  if not V.IsObject then
    Exit(FHeap.FalseValue);
  N := TJSObject(V).ClassName;
  Result := FHeap.NewBoolean(
    (N = 'Error') or (N = 'EvalError') or (N = 'RangeError') or
    (N = 'ReferenceError') or (N = 'SyntaxError') or (N = 'TypeError') or
    (N = 'URIError') or (N = 'AggregateError'));
end;

// ES2015 Error.prototype.toString: non-object this -> TypeError; undefined
// name подменяется на "Error", undefined message — на "".
// EN: ES2015 Error.prototype.toString: non-object this -> TypeError;
// undefined name becomes "Error", undefined message becomes "".
function TJSBuiltins.ErrorToString(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Name, Message: TJSValue;
  S, M: UnicodeString;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: Error.prototype.toString on non-object',
      nil, 0, 0);
  Name := TJSObject(AThis).Get('name');
  if Name.IsUndefined then
    S := 'Error'
  else
    S := Name.ToString;
  Message := TJSObject(AThis).Get('message');
  if Message.IsUndefined then
    M := ''
  else
    M := Message.ToString;
  if S = '' then
    Result := FHeap.NewString(M)
  else if M = '' then
    Result := FHeap.NewString(S)
  else
    Result := FHeap.NewString(S + ': ' + M);
end;

end.
