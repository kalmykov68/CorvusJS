program host_test;
{$mode objfpc
  EN: host_test — Pascal object API check (M12).
  Purpose: manual TObject property/method registration, extracted method,
  read-only/delete, DetachObject, BindPublished via RTTI, and value factory.}{$H+}

{ host_test — проверка API Pascal-объектов (M12). / Pascal-object API tests.
  EN: Manual TObject property/method registration, native-object extraction, GC root behavior, per-engine isolation, JSON host helpers.
  Назначение: ручная регистрация свойств/методов TObject, извлечённый метод,
  read-only/delete, DetachObject, BindPublished через RTTI и value factory.
  EN: Purpose: manual TObject property/method registration, extracted method,
  EN: read-only/delete, DetachObject, BindPublished via RTTI, value factory and
  EN: ParseJSON/StringifyJSON host helpers. }

uses
  SysUtils, jscore, jsengine;

type
  TTestHostObject = class
  public
    Name: string;
    Value: Integer;
  end;

  {$M+}
  TTestRTTI = class
  private
    FTitle: string;
    FCount: Integer;
  published
    property Title: string read FTitle write FTitle;
    property Count: Integer read FCount write FCount;
  end;
  {$M-}

  THostAdapter = class
  public
    Engine: TJSEngine;
    function GetName(AObject: TObject): TJSValue;
    procedure SetName(AObject: TObject; const AValue: TJSValue);
    function GetId(AObject: TObject): TJSValue;
    function Add(AObject: TObject; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
  end;

function THostAdapter.GetName(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TTestHostObject(AObject).Name));
end;

procedure THostAdapter.SetName(AObject: TObject; const AValue: TJSValue);
begin
  TTestHostObject(AObject).Name := AnsiString(AValue.ToString);
end;

function THostAdapter.GetId(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(99);
end;

function THostAdapter.Add(AObject: TObject; const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
begin
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit(Engine.NewNumber(TTestHostObject(AObject).Value));
  Result := Engine.NewNumber(TTestHostObject(AObject).Value +
    AArgs.ValueAt(0).ToNumber);
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('host failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E: TJSEngine;
  Adapter: THostAdapter;
  HostObj: TTestHostObject;
  RttiObj: TTestRTTI;
  Wrapper, RttiWrapper: TJSObject;
  V: TJSValue;
  S, S2: UnicodeString;
  DetachRaised, JsonRaised: Boolean;
begin
  E := TJSEngine.Create;
  Adapter := THostAdapter.Create;
  Adapter.Engine := E;
  HostObj := TTestHostObject.Create;
  HostObj.Name := 'init';
  HostObj.Value := 10;
  RttiObj := TTestRTTI.Create;
  try
    Check(E.NewNumber(2).NumberValue = 2, 'NewNumber');
    Check(E.NewString('x').ToString = 'x', 'NewString');
    Check(E.NewBoolean(True).ToBoolean, 'NewBoolean');
    Check(E.NewObject <> nil, 'NewObject');
    Check(E.NewArray <> nil, 'NewArray');
    Check(E.UndefinedValue.IsUndefined, 'UndefinedValue');
    Check(E.Evaluate('void 0;', 'undefined-value') = E.UndefinedValue,
      'UndefinedValue must be the canonical undefined');

    Wrapper := E.WrapObject(HostObj);
    E.BindProperty(Wrapper, HostObj, 'name', @Adapter.GetName, @Adapter.SetName);
    E.BindProperty(Wrapper, HostObj, 'id', @Adapter.GetId);
    E.BindMethod(Wrapper, HostObj, 'add', @Adapter.Add, 1);
    E.SetGlobal('hostObj', Wrapper);

    V := E.Evaluate(
      'hostObj.name = "abc";' +
      'var ro = hostObj.id;' +
      'var del = delete hostObj.id;' +
      'hostObj.name + ":" + hostObj.add(5) + ":" + ro + ":" + del;',
      'host-basic');
    Check(V.ToString = 'abc:15:99:false', 'properties/methods/read-only/delete');

    E.Evaluate('var saved = hostObj.add; hostObj = null;', 'extract');
    E.CollectGarbage;
    V := E.Evaluate('saved(4);', 'extracted-call');
    Check(V.NumberValue = 14, 'extracted method keeps wrapper alive');

    E.DetachObject(Wrapper);
    DetachRaised := False;
    try
      E.Evaluate('saved(1);', 'detached');
    except
      on Ex: EJSThrow do
        DetachRaised := True;
    end;
    Check(DetachRaised, 'DetachObject must invalidate bindings');

    RttiWrapper := E.WrapObject(RttiObj);
    E.BindPublished(RttiWrapper, RttiObj);
    E.SetGlobal('rtti', RttiWrapper);
    V := E.Evaluate(
      'rtti.Title = "T"; rtti.Title + ":" + rtti.Count;', 'rtti-set');
    Check(V.ToString = 'T:0', 'RTTI set string/read number');
    E.Evaluate('rtti.Title = "X"; rtti.Count = 7;', 'rtti-set2');
    Check(RttiObj.Title = 'X', 'RTTI string setter');
    Check(RttiObj.Count = 7, 'RTTI integer setter');
    V := E.Evaluate('rtti.Title + ":" + rtti.Count;', 'rtti-get');
    Check(V.ToString = 'X:7', 'RTTI getters');

    V := E.ParseJSON('{"a":1,"b":[true,null,"x"]}');
    Check(V.IsObject, 'ParseJSON object');
    Check(V.AsObject.Get('a').NumberValue = 1, 'ParseJSON number');
    Check(TJSArray(V.AsObject.Get('b')).LengthValue = 3, 'ParseJSON array');
    Check(V.AsObject.Get('b').AsObject.Get('1').IsNull, 'ParseJSON null');
    Check(E.LastError = '', 'ParseJSON clears LastError');

    S := E.StringifyJSON(V);
    Check(S = '{"a":1,"b":[true,null,"x"]}', 'StringifyJSON compact');
    S2 := E.StringifyJSON(V, 2);
    Check(Pos(#10 + '  "a": 1', S2) > 0, 'StringifyJSON spaces');
    Check(E.StringifyJSON(V, -1) = S, 'StringifyJSON negative spaces');
    Check(Pos(#10 + '          "a": 1', E.StringifyJSON(V, 20)) > 0,
      'StringifyJSON spaces clamped');
    Check(E.StringifyJSON(E.UndefinedValue) = '', 'StringifyJSON undefined');
    Check(E.StringifyJSONValue(E.UndefinedValue).IsUndefined,
      'StringifyJSONValue undefined');
    Check(E.StringifyJSONValue(E.ParseJSON('"x"')).ToString = '"x"',
      'StringifyJSONValue exact string');

    V := E.Evaluate('({toJSON: function(){ return {x:1}; }})', 'json-tojson');
    Check(E.StringifyJSON(V) = '{"x":1}', 'StringifyJSON toJSON');

    V := E.Evaluate('var cyc={}; cyc.self=cyc; cyc;', 'json-cycle');
    JsonRaised := False;
    try
      E.StringifyJSON(V);
    except
      on Ex: EJSThrow do
        JsonRaised := True;
    end;
    Check(JsonRaised, 'StringifyJSON cycle raises');
    Check(E.LastError <> '', 'StringifyJSON cycle LastError');

    JsonRaised := False;
    try
      E.ParseJSON('{"a":');
    except
      on Ex: EJSThrow do
        JsonRaised := True;
    end;
    Check(JsonRaised, 'ParseJSON invalid raises');
    Check(E.LastError <> '', 'ParseJSON invalid LastError');
    Check(E.ParseJSON('null').IsNull, 'ParseJSON success after error');
    Check(E.LastError = '', 'ParseJSON clears LastError after success');

    V := E.Evaluate('(function(){})', 'json-function');
    Check(E.StringifyJSONValue(V).IsUndefined,
      'StringifyJSONValue top-level function');

    V := E.Evaluate(
      'var jsonOrder=""; var jsonToJson={toJSON:function(){' +
      'Promise.resolve().then(function(){jsonOrder="microtask";});' +
      'return {x:1}; }}; jsonToJson;', 'json-microtask');
    Check(E.StringifyJSON(V) = '{"x":1}', 'StringifyJSON toJSON result');
    Check(E.GetGlobal('jsonOrder').ToString = 'microtask',
      'StringifyJSON drains toJSON microtasks');

    E.CollectGarbage;
    WriteLn('host ok');
  finally
    E.Free;
    Adapter.Free;
    HostObj.Free;
    RttiObj.Free;
  end;
end.
