unit jsjson;
{$mode objfpc}{$H+}

{ jsjson — реализация JSON для ES5.
  Назначение: JSON.parse с необязательным reviver и JSON.stringify с
  replacer (функция или массив), отступами и toJSON.
  Устройство: Parse использует собственный рекурсивный разборщик строки с
  проверкой JSON-грамматики; Stringify рекурсивно сериализует значения, следит
  за циклами через стек объектов, экранирует строки и форматирует отступы.
  Публичные helper-методы ParseJSON/StringifyJSON/StringifyJSONValue
  используются TJSEngine; reviver/replacer не поддерживаются в host-API.
  Связи: регистрируется в jsengine через TJSJson.Setup; использует jscore/jsvm.
  EN: Purpose: JSON.parse (optional reviver) and JSON.stringify (replacer/spacing/toJSON).
  EN: Design: custom recursive JSON parser with grammar checks; stringify tracks cycles and escapes/formats.
  EN: Links: registered via TJSJson.Setup; uses jscore/jsvm.

  EN: jsjson — JSON implementation for ES5.
  Purpose: JSON.parse with optional reviver and JSON.stringify with replacer
  (function or array), spacing, and toJSON.
  Design: Parse uses its own recursive string parser with JSON grammar checks;
  Stringify recursively serializes values, tracks cycles via an object stack,
  escapes strings, and formats indentation.
  Links: registered in jsengine via TJSJson.Setup; uses jscore/jsvm. }

interface

uses
  SysUtils, Classes, Math, jscore, jsvm;

type
  TJSJson = class
  private
    FHeap: TJSHeap;
    FVM: TJSVM;
    FGlobal: TJSObject;
    function ParseCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StringifyCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function Serialize(const AValue: TJSValue; const AKey: UnicodeString;
      AReplacer, AHolder: TJSValue; AStack: TList; const AGap, AIndent: UnicodeString;
      AAllowed: TJSStringList): UnicodeString;
    function ApplyReplacer(const AKey: UnicodeString; const AValue: TJSValue;
      AReplacer, AHolder: TJSValue): TJSValue;
    function QuoteString(const S: UnicodeString): UnicodeString;
  public
    constructor Create(AHeap: TJSHeap; AVM: TJSVM; AGlobal: TJSObject);
    procedure Setup;
    // Публичные helper-методы для TJSEngine: без reviver/replacer.
    // EN: Public helpers for TJSEngine: no reviver/replacer.
    function ParseJSON(const AJson: UnicodeString): TJSValue;
    function StringifyJSON(const AValue: TJSValue;
      ASpaces: Integer = 0): UnicodeString;
    function StringifyJSONValue(const AValue: TJSValue;
      ASpaces: Integer = 0): TJSValue;
  end;

implementation

type
  TJsonParser = class
  private
    FSource: UnicodeString;
    FIndex: Integer;
    FHeap: TJSHeap;
    FReviver: TJSValue;
    FVM: TJSVM;
    function Peek: WideChar;
    procedure SkipWhitespace;
    procedure Error(const AMessage: AnsiString);
    function ParseStringValue: UnicodeString;
    function ParseNumberValue: TJSValue;
    function ParseValue: TJSValue;
    function ParseObjectValue: TJSValue;
    function ParseArrayValue: TJSValue;
    function ParseRevive(const AKey: UnicodeString; const AValue: TJSValue;
      AHolder: TJSObject): TJSValue;
    procedure ReviveObject(const AObject: TJSObject);
  public
    constructor Create(const ASource: UnicodeString; AHeap: TJSHeap;
      AVM: TJSVM; const AReviver: TJSValue);
    function Parse: TJSValue;
  end;

constructor TJSJson.Create(AHeap: TJSHeap; AVM: TJSVM; AGlobal: TJSObject);
begin
  inherited Create;
  FHeap := AHeap;
  FVM := AVM;
  FGlobal := AGlobal;
end;

procedure TJSJson.Setup;
var
  JsonObj: TJSObject;
begin
  JsonObj := FHeap.NewObjectWithClass(FHeap.ObjectPrototype, 'JSON');
  JsonObj.DefineDataProperty('parse', FHeap.NewNativeFunction('parse', 2,
    @ParseCallback, nil), True, False, True);
  JsonObj.DefineDataProperty('stringify', FHeap.NewNativeFunction('stringify', 3,
    @StringifyCallback, nil), True, False, True);
  FGlobal.DefineDataProperty('JSON', JsonObj, True, False, True);
end;

// JSON.parse: исходная строка + необязательный reviver; парсер полностью
// рекурсивный и не использует eval.
// EN: JSON.parse: source string + optional reviver; parser is fully
// EN: recursive and does not use eval.
function TJSJson.ParseCallback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  Parser: TJsonParser;
  Reviver: TJSValue;
begin
  if AArgs.Count = 0 then
    Parser := TJsonParser.Create('', FHeap, FVM, nil)
  else
  begin
    if AArgs.Count > 1 then Reviver := AArgs.ValueAt(1) else Reviver := nil;
    Parser := TJsonParser.Create(AArgs.ValueAt(0).ToString, FHeap, FVM, Reviver);
  end;
  try
    Result := Parser.Parse;
  finally
    Parser.Free;
  end;
end;

// JSON-строка в кавычках: обязательные escapes и \uXXXX для control-символов.
// EN: Quoted JSON string: required escapes and \uXXXX for control characters.
function TJSJson.QuoteString(const S: UnicodeString): UnicodeString;
var
  I: Integer;
  C: WideChar;
  Code: Integer;
begin
  Result := '"';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    // ES2019 well-formed JSON.stringify: одиночные surrogates экранируются
    // как \uXXXX; корректная pair копируется целиком.
    // EN: ES2019 well-formed JSON.stringify: lone surrogates are escaped as
    // \uXXXX; a valid pair is copied as a whole.
    if (Ord(C) >= $D800) and (Ord(C) <= $DBFF) then
    begin
      if (I < Length(S)) and (Ord(S[I + 1]) >= $DC00) and
        (Ord(S[I + 1]) <= $DFFF) then
      begin
        Result := Result + C + S[I + 1];
        Inc(I, 2);
        Continue;
      end;
      Result := Result + '\u' + UnicodeString(IntToHex(Ord(C), 4));
      Inc(I);
      Continue;
    end;
    if (Ord(C) >= $DC00) and (Ord(C) <= $DFFF) then
    begin
      Result := Result + '\u' + UnicodeString(IntToHex(Ord(C), 4));
      Inc(I);
      Continue;
    end;
    case C of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if Ord(C) < $20 then
      begin
        Code := Ord(C);
        Result := Result + '\u' + UnicodeString(IntToHex(Code, 4));
      end
      else
        Result := Result + C;
    end;
    Inc(I);
  end;
  Result := Result + '"';
end;

function TJSJson.ApplyReplacer(const AKey: UnicodeString;
  const AValue: TJSValue; AReplacer, AHolder: TJSValue): TJSValue;
var
  Args: TJSValueList;
begin
  if not (AReplacer is TJSFunction) then
    Exit(AValue);
  Args := TJSValueList.Create;
  try
    Args.AddValue(FHeap.NewString(AKey));
    Args.AddValue(AValue);
    Result := FVM.CallScript(TJSFunction(AReplacer), AHolder, Args);
  finally
    Args.Free;
  end;
end;

// Рекурсивная сериализация: toJSON/replacer, массивы и объекты, отступы;
// AStack отслеживает циклы, AAllowed — фильтр ключей для replacer-массива.
// EN: Recursive serialization: toJSON/replacer, arrays and objects, indentation;
// EN: AStack tracks cycles, AAllowed is the key filter for array replacer.
function TJSJson.Serialize(const AValue: TJSValue; const AKey: UnicodeString;
  AReplacer, AHolder: TJSValue; AStack: TList; const AGap, AIndent: UnicodeString;
  AAllowed: TJSStringList): UnicodeString;
var
  V, TV: TJSValue;
  Obj: TJSObject;
  Arr: TJSArray;
  I, Count: Integer;
  P: TJSProperty;
  S, ChildIndent, Sep: UnicodeString;
  KeyName: UnicodeString;
  ToJsonArgs: TJSValueList;
begin
  V := AValue;
  if V.IsObject then
  begin
    TV := TJSObject(V).Get('toJSON');
    if TV is TJSFunction then
    begin
      ToJsonArgs := TJSValueList.Create;
      try
        ToJsonArgs.AddValue(FHeap.NewString(AKey));
        V := FVM.CallScript(TJSFunction(TV), V, ToJsonArgs);
      finally
        ToJsonArgs.Free;
      end;
    end;
  end;
  if AReplacer is TJSFunction then
    V := ApplyReplacer(AKey, V, AReplacer, AHolder);
  if V.IsUndefined or (V is TJSFunction) then
    Exit('');
  if V.IsNull then
    Exit('null');
  if V.IsBoolean then
  begin
    if V.BoolValue then Exit('true') else Exit('false');
  end;
  if V.IsNumber then
  begin
    if IsNaN(V.NumberValue) or IsInfinite(V.NumberValue) then
      Exit('null');
    Exit(V.ToString);
  end;
  if V.IsString then
    Exit(QuoteString(V.StringValue));
  if V.IsBigInt or (V is TJSBigIntObject) then
    raise EJSThrow.Create('TypeError: Do not know how to serialize a BigInt',
      nil, 0, 0);
  if V.IsObject then
  begin
    if AStack.IndexOf(Pointer(V)) >= 0 then
      raise EJSThrow.Create('TypeError: cyclic object value', nil, 0, 0);
    AStack.Add(Pointer(V));
    try
      ChildIndent := AIndent + AGap;
      if V is TJSArray then
      begin
        Arr := TJSArray(V);
        Count := Integer(Arr.LengthValue);
        Result := '[';
        for I := 0 to Count - 1 do
        begin
          if I > 0 then Result := Result + ',';
          if AGap <> '' then Result := Result + #10 + ChildIndent;
          S := Serialize(Arr.Get(IntToStr(I)), IntToStr(I), AReplacer, V,
            AStack, AGap, ChildIndent, AAllowed);
          if S = '' then S := 'null';
          Result := Result + S;
        end;
        if (Count > 0) and (AGap <> '') then Result := Result + #10 + AIndent;
        Result := Result + ']';
      end
      else
      begin
        Obj := TJSObject(V);
        Count := 0;
        Result := '{';
        for I := 0 to Obj.Properties.Count - 1 do
        begin
          P := Obj.Properties.PropAt(I);
          if (not P.Enumerable) or JSIsSymbolKey(P.Name) then Continue;
          KeyName := P.Name;
          if (AAllowed <> nil) and (not AAllowed.HasName(KeyName)) then Continue;
          S := Serialize(Obj.Get(KeyName), KeyName, AReplacer, V, AStack, AGap,
            ChildIndent, AAllowed);
          if S = '' then Continue;
          if Count > 0 then Result := Result + ',';
          if AGap <> '' then Result := Result + #10 + ChildIndent;
          Result := Result + QuoteString(KeyName) + ':' ;
          if AGap <> '' then Result := Result + ' ';
          Result := Result + S;
          Inc(Count);
        end;
        if (Count > 0) and (AGap <> '') then Result := Result + #10 + AIndent;
        Result := Result + '}';
      end;
    finally
      AStack.Delete(AStack.Count - 1);
    end;
    Exit;
  end;
  Result := '';
end;

function TJSJson.StringifyCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Replacer, Holder, V: TJSValue;
  Gap, Indent, S: UnicodeString;
  Stack: TList;
  Allowed: TJSStringList;
  I: Integer;
  Space: TJSValue;
begin
  if (AArgs.Count = 0) then
    Exit(FHeap.Undefined);
  Holder := FHeap.NewObject(FHeap.ObjectPrototype);
  TJSObject(Holder).Put('', AArgs.ValueAt(0), False);
  if AArgs.Count > 1 then Replacer := AArgs.ValueAt(1) else Replacer := FHeap.Undefined;
  Allowed := nil;
  if Replacer is TJSArray then
  begin
    Allowed := TJSStringList.Create;
    for I := 0 to Integer(TJSArray(Replacer).LengthValue) - 1 do
    begin
      V := TJSArray(Replacer).Get(IntToStr(I));
      if V.IsString or V.IsNumber or V.IsBigInt then
        if not Allowed.HasName(V.ToString) then
          Allowed.AddName(V.ToString);
    end;
    Replacer := FHeap.Undefined;
  end;
  Gap := '';
  if AArgs.Count > 2 then
  begin
    Space := AArgs.ValueAt(2);
    if Space.IsNumber then
    begin
      I := Integer(Trunc(Space.NumberValue));
      if I > 10 then I := 10;
      while I > 0 do
      begin
        Gap := Gap + ' ';
        Dec(I);
      end;
    end
    else if Space.IsString then
    begin
      Gap := Copy(Space.StringValue, 1, 10);
    end;
  end;
  Stack := TList.Create;
  try
    S := Serialize(AArgs.ValueAt(0), '', Replacer, Holder, Stack, Gap, Indent, Allowed);
  finally
    Stack.Free;
    if Allowed <> nil then
    begin
      for I := 0 to Allowed.Count - 1 do
        TJSStringEntry(Allowed.Items[I]).Free;
      Allowed.Free;
    end;
  end;
  if S = '' then
    Result := FHeap.Undefined
  else
    Result := FHeap.NewString(S);
end;

constructor TJsonParser.Create(const ASource: UnicodeString; AHeap: TJSHeap;
  AVM: TJSVM; const AReviver: TJSValue);
begin
  inherited Create;
  FSource := ASource;
  FIndex := 1;
  FHeap := AHeap;
  FVM := AVM;
  FReviver := AReviver;
end;

function TJsonParser.Peek: WideChar;
begin
  if FIndex <= Length(FSource) then
    Result := FSource[FIndex]
  else
    Result := #0;
end;

procedure TJsonParser.SkipWhitespace;
begin
  while (FIndex <= Length(FSource)) and
    ((FSource[FIndex] = ' ') or (FSource[FIndex] = #9) or
     (FSource[FIndex] = #10) or (FSource[FIndex] = #13)) do
    Inc(FIndex);
end;

procedure TJsonParser.Error(const AMessage: AnsiString);
begin
  raise EJSThrow.Create('SyntaxError: ' + AMessage, nil, 0, 0);
end;

function TJsonParser.ParseStringValue: UnicodeString;
var
  C: WideChar;
  Code, I: Integer;
begin
  Result := '';
  if Peek <> '"' then
    Error('expected string');
  Inc(FIndex);
  while FIndex <= Length(FSource) do
  begin
    C := FSource[FIndex];
    Inc(FIndex);
    if C = '"' then
      Exit;
    if C = '\' then
    begin
      if FIndex > Length(FSource) then
        Error('unterminated string');
      C := FSource[FIndex];
      Inc(FIndex);
      case C of
        '"', '\', '/': Result := Result + C;
        'b': Result := Result + #8;
        'f': Result := Result + #12;
        'n': Result := Result + #10;
        'r': Result := Result + #13;
        't': Result := Result + #9;
        'u':
          begin
            if FIndex + 3 > Length(FSource) then
              Error('invalid unicode escape');
            Code := 0;
            for I := 1 to 4 do
            begin
              C := FSource[FIndex];
              Inc(FIndex);
              if (C >= '0') and (C <= '9') then
                Code := Code * 16 + (Ord(C) - Ord('0'))
              else if (C >= 'a') and (C <= 'f') then
                Code := Code * 16 + (Ord(C) - Ord('a') + 10)
              else if (C >= 'A') and (C <= 'F') then
                Code := Code * 16 + (Ord(C) - Ord('A') + 10)
              else
                Error('invalid unicode escape');
            end;
            Result := Result + WideChar(Code);
          end;
      else
        Error('invalid escape');
      end;
    end
    else
    begin
      if Ord(C) < $20 then
        Error('invalid control character');
      Result := Result + C;
    end;
  end;
  Error('unterminated string');
end;

function TJsonParser.ParseNumberValue: TJSValue;
var
  Start: Integer;
  S: UnicodeString;
  FS: TFormatSettings;
  V: Double;
begin
  Start := FIndex;
  if Peek = '-' then Inc(FIndex);
  if (Peek < '0') or (Peek > '9') then
    Error('invalid number');
  if Peek = '0' then
    Inc(FIndex)
  else
    while (Peek >= '0') and (Peek <= '9') do Inc(FIndex);
  if Peek = '.' then
  begin
    Inc(FIndex);
    if (Peek < '0') or (Peek > '9') then
      Error('invalid number');
    while (Peek >= '0') and (Peek <= '9') do Inc(FIndex);
  end;
  if (Peek = 'e') or (Peek = 'E') then
  begin
    Inc(FIndex);
    if (Peek = '+') or (Peek = '-') then Inc(FIndex);
    if (Peek < '0') or (Peek > '9') then
      Error('invalid number');
    while (Peek >= '0') and (Peek <= '9') do Inc(FIndex);
  end;
  S := Copy(FSource, Start, FIndex - Start);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  if not TryStrToFloat(UTF8Encode(S), V, FS) then
    Error('invalid number');
  Result := FHeap.NewNumber(V);
end;

// JSON-массив: элементы добавляются в TJSArray, length обновляется Put.
// EN: JSON array: elements are added to TJSArray, length is updated by Put.
function TJsonParser.ParseArrayValue: TJSValue;
var
  Arr: TJSArray;
  Count: Integer;
  V: TJSValue;
begin
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  Inc(FIndex);
  SkipWhitespace;
  if Peek = ']' then
  begin
    Inc(FIndex);
    Exit(Arr);
  end;
  Count := 0;
  while True do
  begin
    V := ParseValue;
    Arr.Put(IntToStr(Count), V, False);
    Inc(Count);
    SkipWhitespace;
    if Peek = ',' then
    begin
      Inc(FIndex);
      SkipWhitespace;
      Continue;
    end;
    if Peek = ']' then
    begin
      Inc(FIndex);
      Break;
    end;
    Error('expected , or ]');
  end;
  Result := Arr;
end;

// JSON-объект: имена строковые, значения рекурсивно; порядок ключей сохраняется.
// EN: JSON object: string names, values recursively; key order is preserved.
function TJsonParser.ParseObjectValue: TJSValue;
var
  Obj: TJSObject;
  Name: UnicodeString;
  V: TJSValue;
begin
  Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  Inc(FIndex);
  SkipWhitespace;
  if Peek = '}' then
  begin
    Inc(FIndex);
    Exit(Obj);
  end;
  while True do
  begin
    SkipWhitespace;
    Name := ParseStringValue;
    SkipWhitespace;
    if Peek <> ':' then
      Error('expected :');
    Inc(FIndex);
    SkipWhitespace;
    V := ParseValue;
    Obj.DefineDataProperty(Name, V, True, True, True);
    SkipWhitespace;
    if Peek = ',' then
    begin
      Inc(FIndex);
      Continue;
    end;
    if Peek = '}' then
    begin
      Inc(FIndex);
      Break;
    end;
    Error('expected , or }');
  end;
  Result := Obj;
end;

// Диспетчер JSON-значений: object/array/string/number/true/false/null.
// EN: JSON value dispatcher: object/array/string/number/true/false/null.
function TJsonParser.ParseValue: TJSValue;
begin
  SkipWhitespace;
  case Peek of
    '{': Result := ParseObjectValue;
    '[': Result := ParseArrayValue;
    '"': Result := FHeap.NewString(ParseStringValue);
    't':
      begin
        if Copy(FSource, FIndex, 4) = 'true' then
        begin
          Inc(FIndex, 4);
          Result := FHeap.TrueValue;
        end
        else
          Error('invalid literal');
      end;
    'f':
      begin
        if Copy(FSource, FIndex, 5) = 'false' then
        begin
          Inc(FIndex, 5);
          Result := FHeap.FalseValue;
        end
        else
          Error('invalid literal');
      end;
    'n':
      begin
        if Copy(FSource, FIndex, 4) = 'null' then
        begin
          Inc(FIndex, 4);
          Result := FHeap.Null;
        end
        else
          Error('invalid literal');
      end;
    '-', '0'..'9':
      Result := ParseNumberValue;
  else
    Error('unexpected token');
  end;
end;

// Reviver обходит массив/объект в обратном порядке и вызывает reviver для
// каждого ключа; undefined удаляет свойство.
// EN: Reviver walks array/object in reverse order and calls reviver for
// EN: each key; undefined deletes the property.
function TJsonParser.ParseRevive(const AKey: UnicodeString;
  const AValue: TJSValue; AHolder: TJSObject): TJSValue;
var
  Obj: TJSObject;
  Arr: TJSArray;
  I: Integer;
  P: TJSProperty;
  Child: TJSValue;
  Args: TJSValueList;
begin
  if AValue is TJSArray then
  begin
    Arr := TJSArray(AValue);
    for I := 0 to Integer(Arr.LengthValue) - 1 do
    begin
      Child := ParseRevive(IntToStr(I), Arr.Get(IntToStr(I)), TJSObject(AValue));
      Arr.Put(IntToStr(I), Child, False);
    end;
  end
  else if AValue.IsObject then
  begin
    Obj := TJSObject(AValue);
    for I := Obj.Properties.Count - 1 downto 0 do
    begin
      P := Obj.Properties.PropAt(I);
      if (not P.Enumerable) or JSIsSymbolKey(P.Name) then Continue;
      Child := ParseRevive(P.Name, P.Value, Obj);
      if Child.IsUndefined then
        Obj.DeleteProperty(P.Name, False)
      else
        Obj.Put(P.Name, Child, False);
    end;
  end;
  if FReviver is TJSFunction then
  begin
    Args := TJSValueList.Create;
    try
      Args.AddValue(FHeap.NewString(AKey));
      Args.AddValue(AValue);
      Result := FVM.CallScript(TJSFunction(FReviver), AHolder, Args);
    finally
      Args.Free;
    end;
  end
  else
    Result := AValue;
end;

// Применяет reviver к корневому объекту через фиктивный holder с ключом ''.
// EN: Applies reviver to the root object via a dummy holder with key ''.
procedure TJsonParser.ReviveObject(const AObject: TJSObject);
var
  V: TJSValue;
  Holder: TJSObject;
  Args: TJSValueList;
begin
  if not (FReviver is TJSFunction) then
    Exit;
  Holder := FHeap.NewObject(FHeap.ObjectPrototype);
  Holder.Put('', AObject, False);
  V := ParseRevive('', AObject, Holder);
  Holder.Put('', V, False);
  Args := TJSValueList.Create;
  try
    Args.AddValue(FHeap.NewString(''));
    Args.AddValue(V);
    FVM.CallScript(TJSFunction(FReviver), Holder, Args);
  finally
    Args.Free;
  end;
end;

// Разбирает ровно одно значение и проверяет отсутствие мусора в конце;
// при наличии reviver строит root-holder и обходит дерево снизу вверх.
// EN: Parses exactly one value and checks there is no trailing garbage;
// EN: with reviver builds a root holder and walks the tree bottom-up.
function TJsonParser.Parse: TJSValue;
var
  RootObj: TJSObject;
begin
  SkipWhitespace;
  Result := ParseValue;
  SkipWhitespace;
  if FIndex <= Length(FSource) then
    Error('unexpected trailing characters');
  if FReviver is TJSFunction then
  begin
    RootObj := FHeap.NewObject(FHeap.ObjectPrototype);
    RootObj.Put('', Result, False);
    Result := ParseRevive('', Result, RootObj);
  end;
end;


// Host API: JSON.parse без reviver.
// EN: Host API: JSON.parse without a reviver.
function TJSJson.ParseJSON(const AJson: UnicodeString): TJSValue;
var
  Parser: TJsonParser;
begin
  Parser := TJsonParser.Create(AJson, FHeap, FVM, nil);
  try
    Result := Parser.Parse;
  finally
    Parser.Free;
  end;
end;

// Host API: JSON.stringify с числовыми отступами 0..10.
// EN: Host API: JSON.stringify with 0..10 numeric indentation.
function TJSJson.StringifyJSON(const AValue: TJSValue;
  ASpaces: Integer): UnicodeString;
var
  Stack: TList;
  Gap: UnicodeString;
  V: TJSValue;
begin
  if AValue = nil then
    V := FHeap.Undefined
  else
    V := AValue;
  if ASpaces < 0 then
    ASpaces := 0;
  if ASpaces > 10 then
    ASpaces := 10;
  Gap := StringOfChar(' ', ASpaces);
  Stack := TList.Create;
  try
    Result := Serialize(V, '', nil, nil, Stack, Gap, '', nil);
  finally
    Stack.Free;
  end;
end;

// Точная JS-семантика: undefined/function на верхнем уровне дают undefined.
// EN: Exact JS semantics: a top-level undefined/function yields undefined.
function TJSJson.StringifyJSONValue(const AValue: TJSValue;
  ASpaces: Integer): TJSValue;
var
  S: UnicodeString;
begin
  S := StringifyJSON(AValue, ASpaces);
  if S = '' then
    Result := FHeap.Undefined
  else
    Result := FHeap.NewString(S);
end;

end.
