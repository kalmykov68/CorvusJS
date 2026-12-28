program indexed_property_test;
{$mode objfpc}{$H+}

{ indexed_property_test — индексированные host-свойства и ленивые wrapper-ы. / Indexed host properties and lazy wrappers. }

uses
  SysUtils, Classes, jscore, jsengine;

type
  TPage = class
  public
    Id: Integer;
    Text: string;
  end;

  TContent = class
  public
    Pages: TList;
    Counter: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  TDocRoot = class
  public
    Content: TContent;
    constructor Create;
    destructor Destroy; override;
  end;

  TAdapter = class
  public
    Engine: TJSEngine;
    Doc: TDocRoot;
    LastIndex: TJSValue;
    LastOwnerHost: TObject;
    LastName: UnicodeString;
    CounterGetCount: Integer;
    CounterSetCount: Integer;
    CounterIndexEvalCount: Integer;
    OtherPage: TPage;
    OtherWrapper: TJSObject;
    function GetPageText(AObject: TObject): TJSValue;
    procedure SetPageText(AObject: TObject; const AValue: TJSValue);
    function GetPage(AObject: TObject; const AIndex: TJSValue): TJSValue;
    procedure SetPage(AObject: TObject; const AIndex, AValue: TJSValue);
    function GetEcho(AObject: TObject; const AIndex: TJSValue): TJSValue;
    function GetCounter(AObject: TObject; const AIndex: TJSValue): TJSValue;
    procedure SetCounter(AObject: TObject; const AIndex, AValue: TJSValue);
    function ResolveIdentifier(AEngine: TJSEngine;
      const AName: UnicodeString; out AValue: TJSValue): Boolean;
    function ResolveProperty(AEngine: TJSEngine; AOwner: TJSObject;
      AOwnerHost: TObject; const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
  end;

constructor TContent.Create;
var
  I: Integer;
  P: TPage;
begin
  inherited Create;
  Pages := TList.Create;
  Counter := 0;
  for I := 0 to 31 do
  begin
    P := TPage.Create;
    P.Id := I;
    P.Text := 'page-' + IntToStr(I);
    Pages.Add(P);
  end;
end;

destructor TContent.Destroy;
var
  I: Integer;
begin
  for I := 0 to Pages.Count - 1 do
    TObject(Pages[I]).Free;
  Pages.Free;
  inherited Destroy;
end;

constructor TDocRoot.Create;
begin
  inherited Create;
  Content := TContent.Create;
end;

destructor TDocRoot.Destroy;
begin
  Content.Free;
  inherited Destroy;
end;

function TAdapter.GetPageText(AObject: TObject): TJSValue;
begin
  Result := Engine.NewString(UnicodeString(TPage(AObject).Text));
end;

procedure TAdapter.SetPageText(AObject: TObject; const AValue: TJSValue);
begin
  TPage(AObject).Text := AnsiString(AValue.ToString);
end;

function TAdapter.GetPage(AObject: TObject; const AIndex: TJSValue): TJSValue;
var
  C: TContent;
  Idx: Integer;
  P: TPage;
  W: TJSObject;
begin
  C := TContent(AObject);
  LastIndex := AIndex;
  if not AIndex.IsNumber then
    raise EJSThrow.Create('TypeError: Page index must be a number', nil, 0, 0);
  Idx := Trunc(AIndex.NumberValue);
  if (Idx < 0) or (Idx >= C.Pages.Count) then
    raise EJSThrow.Create('RangeError: Page index out of range', nil, 0, 0);
  P := TPage(C.Pages[Idx]);
  W := Engine.WrapObject(P);
  Engine.BindProperty(W, P, 'Text', @GetPageText, @SetPageText);
  Result := W;
end;

procedure TAdapter.SetPage(AObject: TObject; const AIndex, AValue: TJSValue);
var
  C: TContent;
  Idx: Integer;
begin
  C := TContent(AObject);
  LastIndex := AIndex;
  if not AIndex.IsNumber then
    raise EJSThrow.Create('TypeError: Page index must be a number', nil, 0, 0);
  Idx := Trunc(AIndex.NumberValue);
  if (Idx < 0) or (Idx >= C.Pages.Count) then
    raise EJSThrow.Create('RangeError: Page index out of range', nil, 0, 0);
  if (AValue = OtherWrapper) and (OtherPage <> nil) then
    C.Pages[Idx] := OtherPage
  else
    raise EJSThrow.Create('TypeError: unsupported page value', nil, 0, 0);
end;

function TAdapter.GetEcho(AObject: TObject; const AIndex: TJSValue): TJSValue;
var
  S: UnicodeString;
begin
  LastIndex := AIndex;
  if AIndex.IsUndefined then
    S := 'undefined'
  else if AIndex.IsNull then
    S := 'null'
  else if AIndex.IsBoolean then
    S := 'boolean:' + UnicodeString(LowerCase(BoolToStr(AIndex.BoolValue, True)))
  else if AIndex.IsNumber then
    S := 'number:' + AIndex.ToString
  else if AIndex.IsString then
    S := 'string:' + AIndex.StringValue
  else if AIndex.IsBigInt then
    S := 'bigint:' + AIndex.ToString
  else if AIndex.IsSymbol then
    S := 'symbol'
  else
    S := 'object';
  Result := Engine.NewString(S);
end;

function TAdapter.GetCounter(AObject: TObject; const AIndex: TJSValue): TJSValue;
begin
  LastIndex := AIndex;
  Inc(CounterGetCount);
  Result := Engine.NewNumber(TContent(AObject).Counter);
end;

procedure TAdapter.SetCounter(AObject: TObject; const AIndex, AValue: TJSValue);
begin
  LastIndex := AIndex;
  Inc(CounterSetCount);
  TContent(AObject).Counter := Trunc(AValue.ToNumber);
end;

function TAdapter.ResolveIdentifier(AEngine: TJSEngine;
  const AName: UnicodeString; out AValue: TJSValue): Boolean;
begin
  if AName = 'MyDocument' then
  begin
    LastName := AName;
    AValue := AEngine.WrapObject(Doc);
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
  C: TContent;
begin
  AValue := nil;
  LastOwnerHost := AOwnerHost;
  LastName := AName;
  if (AName = 'Content') and (AOwnerHost is TDocRoot) then
  begin
    C := TDocRoot(AOwnerHost).Content;
    W := AEngine.WrapObject(C);
    AEngine.BindIndexedProperty(W, C, 'Page', @GetPage, @SetPage);
    AEngine.BindIndexedProperty(W, C, 'Echo', @GetEcho);
    AEngine.BindIndexedProperty(W, C, 'Counter', @GetCounter, @SetCounter);
    AValue := W;
    Exit(True);
  end;
  Result := False;
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('indexed_property failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E: TJSEngine;
  Adapter: TAdapter;
  Doc: TDocRoot;
  OtherPage: TPage;
  OtherWrapper: TJSObject;
  OldPage: TPage;
  V: TJSValue;
begin
  E := TJSEngine.Create;
  Adapter := TAdapter.Create;
  Adapter.Engine := E;
  Doc := TDocRoot.Create;
  Adapter.Doc := Doc;
  OtherPage := TPage.Create;
  OtherPage.Id := 99;
  OtherPage.Text := 'other text';
  OtherWrapper := nil;
  try
    E.OnResolveUnknownIdentifier := @Adapter.ResolveIdentifier;
    E.OnResolveUnknownProperty := @Adapter.ResolveProperty;
    OtherWrapper := E.WrapObject(OtherPage);
    E.BindProperty(OtherWrapper, OtherPage, 'Text', @Adapter.GetPageText,
      @Adapter.SetPageText);
    Adapter.OtherPage := OtherPage;
    Adapter.OtherWrapper := OtherWrapper;
    E.SetGlobal('other', OtherWrapper);

    // A. Пример цепочки: MyDocument.Content.Page[12].Text = ...
    V := E.Evaluate(
      'MyDocument.Content.Page[12].Text = "This is text";' +
      'MyDocument.Content.Page[12].Text;', 'I1');
    Check(V.ToString = 'This is text', 'indexed property read/write');
    Check(TPage(Doc.Content.Pages[12]).Text = 'This is text',
      'Pascal page text updated');
    Check(TPage(Doc.Content.Pages[12]) = TPage(Doc.Content.Pages[12]),
      'page object identity');

    V := E.Evaluate(
      'MyDocument.Content.Page[12] === MyDocument.Content.Page[12]', 'I2');
    Check(V.ToBoolean, 'wrapper cache keeps indexed page identity');

    // B. Ошибка без индекса.
    V := E.Evaluate(
      '(function(){ try { return MyDocument.Content.Page; }' +
      ' catch (e) { return e.name; } })()', 'I3');
    Check(V.ToString = 'TypeError', 'plain indexed property throws');
    V := E.Evaluate(
      '(function(){ try { var p = MyDocument.Content.Page; return "no"; }' +
      ' catch (e) { return e.name; } })()', 'I4');
    Check(V.ToString = 'TypeError', 'stored plain indexed property throws');
    V := E.Evaluate(
      '(function(){ try { return MyDocument.Content["Page"]; }' +
      ' catch (e) { return e.name; } })()', 'I5');
    Check(V.ToString = 'TypeError', 'bracket indexed property throws');

    // C. Bracket-база и изменение индексированного свойства.
    V := E.Evaluate(
      'MyDocument.Content["Page"][1].Text = "bracket";' +
      'MyDocument.Content["Page"][1].Text;', 'I6');
    Check(V.ToString = 'bracket', 'bracket indexed base works');
    Check(TPage(Doc.Content.Pages[1]).Text = 'bracket', 'bracket Pascal write');

    OldPage := TPage(Doc.Content.Pages[3]);
    V := E.Evaluate(
      'MyDocument.Content.Page[3] = other;' +
      'MyDocument.Content.Page[3] === other &&' +
      'MyDocument.Content.Page[3].Text;', 'I7');
    Check(V.ToString = 'other text', 'indexed setter replaces page');
    Check(TPage(Doc.Content.Pages[3]) = OtherPage, 'Pascal setter applied');
    OldPage.Free;
    OtherPage := nil;

    // D. Индексы всех типов.
    V := E.Evaluate(
      'var objIdx = {a: 1};' +
      'var bi = 10n;' +
      'var sym = Symbol("s");' +
      '[MyDocument.Content.Echo[42],' +
      ' MyDocument.Content.Echo["s"],' +
      ' MyDocument.Content.Echo[true],' +
      ' MyDocument.Content.Echo[null],' +
      ' MyDocument.Content.Echo[undefined],' +
      ' MyDocument.Content.Echo[objIdx],' +
      ' MyDocument.Content.Echo[bi],' +
      ' MyDocument.Content.Echo[sym]].join("|");', 'I8');
    Check(V.ToString = 'number:42|string:s|boolean:true|null|undefined|object|bigint:10|symbol',
      'all index types preserved');

    // E. Составные операции и ++/--.
    Doc.Content.Counter := 0;
    Adapter.CounterGetCount := 0;
    Adapter.CounterSetCount := 0;
    V := E.Evaluate(
      'var n = 0;' +
      'function nextIdx(){ n++; return 5; }' +
      'var r = [];' +
      'r.push(MyDocument.Content.Counter[nextIdx()] += 3);' +
      'r.push(MyDocument.Content.Counter[5] *= 2);' +
      'r.push(MyDocument.Content.Counter[5]++);' +
      'r.push(++MyDocument.Content.Counter[5]);' +
      'r.push(MyDocument.Content.Counter[5] -= 1);' +
      'r.push(n);' +
      'r.join(",");', 'I9');
    Check(V.ToString = '3,6,6,8,7,1', 'compound/update indexed operations');
    Check(Doc.Content.Counter = 7, 'compound result stored');
    Check(Adapter.CounterGetCount = 5, 'getter called once per operation');
    Check(Adapter.CounterSetCount = 5, 'setter called once per operation');

    Doc.Content.Counter := 0;
    Adapter.CounterGetCount := 0;
    Adapter.CounterSetCount := 0;
    V := E.Evaluate(
      'var a = (MyDocument.Content.Counter[5] ||= 12);' +
      'var b = (MyDocument.Content.Counter[5] &&= 20);' +
      'var c = (MyDocument.Content.Counter[5] ??= 30);' +
      '[a, b, c].join(",");', 'I9b');
    Check(V.ToString = '12,20,20', 'logical assignments on indexed property');
    Check(Doc.Content.Counter = 20, 'logical assignment result stored');
    Check(Adapter.CounterGetCount = 3, 'logical getter calls');
    Check(Adapter.CounterSetCount = 2, 'logical setter calls');

    // F. Read-only индексированное свойство.
    V := E.Evaluate(
      '(function(){ "use strict"; try {' +
      ' MyDocument.Content.Echo[1] = 5; return "no"; }' +
      ' catch (e) { return e.name; } })()', 'I10');
    Check(V.ToString = 'TypeError', 'read-only indexed property throws in strict');

    // G. Обычные объекты и массивы сохраняют семантику.
    V := E.Evaluate(
      'var normal = { arr: [1, 2, 3] };' +
      'normal.arr[1] += 4;' +
      'var k = "arr";' +
      'normal[k][0] = 9;' +
      'normal.arr[1] + ":" + normal.arr[0];', 'I11');
    Check(V.ToString = '6:9', 'normal object fallback semantics');

    // H. Detach индексированного владельца.
    Check(E.DetachHostObject(Doc.Content), 'detach content wrapper');
    V := E.Evaluate(
      '(function(){ try { return MyDocument.Content.Page[1]; }' +
      ' catch (e) { return e.name; } })()', 'I12');
    Check(V.ToString = 'TypeError', 'detached indexed owner throws');

    E.OnResolveUnknownProperty := nil;
    E.OnResolveUnknownIdentifier := nil;
    WriteLn('indexed_property ok');
  finally
    if E <> nil then
      E.Free;
    if Doc <> nil then
      Doc.Free;
    if OtherPage <> nil then
      OtherPage.Free;
    if Adapter <> nil then
      Adapter.Free;
  end;
end.
