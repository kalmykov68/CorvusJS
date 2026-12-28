program lazy_property_test;
{$mode objfpc}{$H+}

{ lazy_property_test — проверка OnResolveUnknownProperty и кэша wrapper-ов. / Lazy property hook and wrapper cache tests. }

uses
  SysUtils, Classes, jscore, jsengine;

type
  TChild = class
  public
    Title: string;
    Value: Integer;
  end;

  THostDoc = class
  public
    Name: string;
    Child: TChild;
    constructor Create;
    destructor Destroy; override;
  end;

  TAdapter = class
  public
    Engine: TJSEngine;
    LastOwner: TJSObject;
    LastOwnerHost: TObject;
    LastName: UnicodeString;
    CallCount: Integer;
    function GetTitle(AObject: TObject): TJSValue;
    procedure SetTitle(AObject: TObject; const AValue: TJSValue);
    function GetValue(AObject: TObject): TJSValue;
    procedure SetValue(AObject: TObject; const AValue: TJSValue);
    function GetSelfMade(AObject: TObject): TJSValue;
    function ResolveIdentifier(AEngine: TJSEngine;
      const AName: UnicodeString; out AValue: TJSValue): Boolean;
    function ResolveProperty(AEngine: TJSEngine; AOwner: TJSObject;
      AOwnerHost: TObject; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
  end;

constructor THostDoc.Create;
begin
  inherited Create;
  Name := 'doc';
  Child := TChild.Create;
  Child.Title := 'child-title';
  Child.Value := 7;
end;

destructor THostDoc.Destroy;
begin
  Child.Free;
  inherited Destroy;
end;

function TAdapter.GetTitle(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TChild(AObject).Title));
end;

procedure TAdapter.SetTitle(AObject: TObject; const AValue: TJSValue);
begin
  TChild(AObject).Title := AnsiString(AValue.ToString);
end;

function TAdapter.GetValue(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(TChild(AObject).Value);
end;

procedure TAdapter.SetValue(AObject: TObject; const AValue: TJSValue);
begin
  TChild(AObject).Value := Trunc(AValue.ToNumber);
end;

function TAdapter.GetSelfMade(AObject: TObject): TJSValue;
begin
  Result := Engine.NewNumber(77);
end;

function TAdapter.ResolveIdentifier(AEngine: TJSEngine;
  const AName: UnicodeString; out AValue: TJSValue): Boolean;
var
  W: TJSObject;
begin
  if AName = 'Doc' then
  begin
    W := AEngine.WrapObject(LastOwnerHost);
    AValue := W;
    Exit(True);
  end;
  AValue := nil;
  Result := False;
end;

function TAdapter.ResolveProperty(AEngine: TJSEngine; AOwner: TJSObject;
  AOwnerHost: TObject; const AName: UnicodeString;
  out AValue: TJSValue): Boolean;
var
  W: TJSObject;
begin
  AValue := nil;
  Inc(CallCount);
  LastOwner := AOwner;
  LastOwnerHost := AOwnerHost;
  LastName := AName;
  if AName = 'Content' then
  begin
    if AOwnerHost = nil then
      Exit(False);
    W := AEngine.WrapObject(THostDoc(AOwnerHost).Child);
    AEngine.BindProperty(W, THostDoc(AOwnerHost).Child, 'title',
      @GetTitle, @SetTitle);
    AEngine.BindProperty(W, THostDoc(AOwnerHost).Child, 'value',
      @GetValue, @SetValue);
    AValue := W;
    Exit(True);
  end;
  if AName = 'UndefinedProp' then
  begin
    AValue := nil;
    Exit(True);
  end;
  if AName = 'SelfMade' then
  begin
    AEngine.BindProperty(AOwner, AOwnerHost, 'SelfMade', @GetSelfMade);
    AValue := AEngine.NewNumber(1);
    Exit(True);
  end;
  if AName = 'Boom' then
    raise EJSThrow.Create('hook failure', nil, 0, 0);
  if AName = 'Recursion' then
  begin
    if not AOwner.Get('InnerMissing').IsUndefined then
      AValue := AOwner.Get('InnerMissing')
    else
      AValue := AEngine.NewNumber(5);
    Exit(True);
  end;
  if AName = 'RootOnly' then
  begin
    if AOwner <> nil then
      Exit(False);
    AValue := AEngine.WrapObject(LastOwnerHost);
    Exit(True);
  end;
  Result := False;
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('lazy_property failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E, E2: TJSEngine;
  Adapter, Adapter2: TAdapter;
  DocObj: THostDoc;
  W, W2, TempW1, TempW2: TJSObject;
  V: TJSValue;
  TempObj: THostDoc;
begin
  E := TJSEngine.Create;
  E2 := nil;
  Adapter := TAdapter.Create;
  Adapter.Engine := E;
  DocObj := THostDoc.Create;
  Adapter.LastOwnerHost := DocObj;
  W := nil;
  try
    // A. Кэш wrapper-ов.
    W := E.WrapObject(DocObj);
    W2 := E.WrapObject(DocObj);
    Check(W = W2, 'WrapObject returns cached live wrapper');
    Check(E.HasLiveWrapperForObject(DocObj), 'wrapper is live');

    TempObj := THostDoc.Create;
    TempW1 := E.WrapObject(TempObj);
    Check(E.WrapObject(TempObj) = TempW1, 'temp wrapper cached');
    TempW1 := nil;
    E.CollectGarbage;
    Check(not E.HasLiveWrapperForObject(TempObj),
      'weak cache drops collected wrapper');
    TempW2 := E.WrapObject(TempObj);
    Check(TempW2 <> nil, 'new wrapper after GC');
    Check(E.DetachHostObject(TempObj), 'DetachHostObject detaches');
    Check(not E.HasLiveWrapperForObject(TempObj),
      'DetachHostObject clears live state');
    TempObj.Free;
    TempObj := nil;

    // B. Ленивое разрешение свойства-объекта и материализация.
    E.OnResolveUnknownIdentifier := @Adapter.ResolveIdentifier;
    E.OnResolveUnknownProperty := @Adapter.ResolveProperty;
    Adapter.CallCount := 0;
    V := E.Evaluate('Doc', 'P1');
    Check(V.IsObject, 'root resolved');
    Check(V = W, 'root uses cached wrapper');
    Check(Adapter.CallCount = 0, 'root identifier does not call property hook');

    Adapter.CallCount := 0;
    V := E.Evaluate('Doc.Content.title', 'P2');
    Check(V.ToString = 'child-title', 'lazy property wrapper read');
    Check(Adapter.CallCount = 1, 'property hook called once');
    Check(Adapter.LastOwner = W, 'owner wrapper passed');
    Check(Adapter.LastOwnerHost = DocObj, 'owner host object passed');
    Check(Adapter.LastName = 'Content', 'property name passed');

    V := E.Evaluate('Doc.Content === Doc.Content', 'P3');
    Check(V.ToBoolean, 'materialized property keeps identity');
    Check(Adapter.CallCount = 1, 'materialized property does not re-enter hook');

    V := E.Evaluate(
      '(function(){ var d = Object.getOwnPropertyDescriptor(Doc, "Content");' +
      ' return d.writable && d.enumerable && d.configurable; })()', 'P4');
    Check(V.ToBoolean, 'materialized descriptor flags');

    V := E.Evaluate('Doc.Content.value = 42; Doc.Content.value', 'P5');
    Check(V.NumberValue = 42, 'bound property on resolved wrapper');
    Check(DocObj.Child.Value = 42, 'Pascal object updated');

    // C. delete и повторное разрешение.
    Adapter.CallCount := 0;
    V := E.Evaluate('delete Doc.Content; Doc.Content === Doc.Content', 'P6');
    Check(V.ToBoolean, 're-resolved property identity');
    Check(Adapter.CallCount = 1, 'delete allows re-resolution');

    // D. Отрицательный результат, undefined и self-created property.
    Adapter.CallCount := 0;
    V := E.Evaluate('typeof Doc.Missing', 'P7');
    Check(V.ToString = 'undefined', 'missing property yields undefined');
    Check(Adapter.CallCount = 1, 'missing property invokes hook');
    V := E.Evaluate('"Missing" in Doc', 'P8');
    Check(not V.ToBoolean, 'negative result is not materialized');

    Adapter.CallCount := 0;
    V := E.Evaluate('Doc.UndefinedProp', 'P9');
    Check(V.IsUndefined, 'True with nil means undefined');
    V := E.Evaluate('"UndefinedProp" in Doc', 'P10');
    Check(V.ToBoolean, 'undefined result is materialized');

    Adapter.CallCount := 0;
    V := E.Evaluate('Doc.SelfMade', 'P11');
    Check(V.NumberValue = 77, 'callback-created property is kept');
    Check(Adapter.CallCount = 1, 'self-made property invokes hook');

    // E. Исключение и реентрантность.
    Adapter.CallCount := 0;
    V := E.Evaluate(
      '(function(){ try { Doc.Boom; return "no"; } catch (e) { return e.message; } })()',
      'P12');
    Check(Pos('hook failure', V.ToString) > 0, 'hook error propagates');
    Check(Adapter.CallCount = 1, 'throw hook called once');
    V := E.Evaluate('"Boom" in Doc', 'P13');
    Check(not V.ToBoolean, 'throw does not materialize property');
    Adapter.CallCount := 0;
    V := E.Evaluate('Doc.Recursion', 'P14');
    Check(V.NumberValue = 5, 'recursion guard');
    Check(Adapter.CallCount = 1, 'nested hook skipped');

    // F. Не расширяемый владелец не кэширует.
    E.Evaluate('delete Doc.Content; Object.preventExtensions(Doc)', 'P15');
    Adapter.CallCount := 0;
    V := E.Evaluate('Doc.Content', 'P16');
    Check(V.IsObject, 'non-extensible read returns value');
    V := E.Evaluate('Doc.Content', 'P17');
    Check(V.IsObject, 'non-extensible second read returns value');
    Check(Adapter.CallCount = 2, 'non-extensible property is not cached');

    // G. Root fallback нового callback-а с owner=nil.
    E2 := TJSEngine.Create;
    Adapter2 := TAdapter.Create;
    Adapter2.Engine := E2;
    Adapter2.LastOwnerHost := DocObj;
    try
      E2.OnResolveUnknownProperty := @Adapter2.ResolveProperty;
      Adapter2.CallCount := 0;
      V := E2.Evaluate('RootOnly; RootOnly === RootOnly', 'P18');
      Check(V.ToBoolean, 'new hook resolves root identifier');
      Check(Adapter2.CallCount = 1, 'root fallback materializes global');
      Check(Adapter2.LastOwner = nil, 'root callback owner nil');
      Check(Adapter2.LastOwnerHost = nil, 'root callback host nil');
      V := E2.Evaluate(
        '(function(){ try { MissingRoot; return "no"; } catch (e) { return e.name; } })()',
        'P19');
      Check(V.ToString = 'ReferenceError', 'missing root gives ReferenceError');
    finally
      Adapter2.Free;
      Adapter2 := nil;
    end;

    E.OnResolveUnknownProperty := nil;
    E.OnResolveUnknownIdentifier := nil;
    WriteLn('lazy_property ok');
  finally
    if TempObj <> nil then
      TempObj.Free;
    if E2 <> nil then
      E2.Free;
    if E <> nil then
      E.Free;
    if DocObj <> nil then
      DocObj.Free;
    if Adapter <> nil then
      Adapter.Free;
  end;
end.
