unit jsparser;
{$mode objfpc}{$H+}

{ jsparser — рекурсивный парсер ECMAScript 5.1 + ES6-подмножества.
  Назначение: строит AST по грамматике ES5.1, включая функции, объектные
  литералы с get/set, массивы, switch, try/catch/finally, with, метки и for-in;
  дополнительно let/const, class/extends/super, arrow functions, object/array
  spread, default/rest/pattern-параметры, destructuring declarations и
  генераторы (`function*`, `yield`/`yield*`, generator methods) и
  `async`/`await` (async functions/arrows/methods) с ранними ошибками
  параметров/имени/escaped-contextual-keywords.
  Дополнительно ES2019–ES2021: optional catch binding, `??` с запретом
  смешивания с `||`/`&&`, логические присваивания и optional chaining
  (`?.`/`?.[]`/`?.()`), включая запрет его использования как цели
  присваивания/update; контекстные early errors для `super`/`super()`
  (обычные/async функции, стрелки, методы, конструкторы, static blocks и
  field initializers); module goal (`TJSProgram.IsModule`) с import/export,
  dynamic `import()`/`import.meta` (MOD-4), import attributes/JSON (MOD-5) и
  top-level await (ASY-4)
  только на top-level. Разбор using/await using в statement и for-head,
  ранние ошибки rest/default и strict-целей в patterns, запрет using
  в switch-клаузах и destructuring-binding patterns.
  Устройство: один токен текущего просмотра плюс буферы FNext/FNext2 (для
  async arrows); выражения
  разбираются по приоритетам операторов; директивы "use strict" включают
  строгие проверки (octal, with, delete имени, дубли параметров); regexp-
  литералы при необходимости пересканируются лексером; ASI реализована через
  NewlineBefore и ExpectSemicolon.
  Связи: использует jslexer и jsast; результат — TJSProgram для jscompiler.
  EN: Purpose: builds AST for ES5.1 grammar plus selected ES6 features.
  EN: Design: one-token lookahead + FNext buffer; precedence parsing; strict-mode checks;
  EN: regexp rescanning when needed; ASI via NewlineBefore/ExpectSemicolon.
  EN: Links: uses jslexer/jsast; result is TJSProgram for jscompiler.

  EN: jsparser — recursive ECMAScript 5.1 + ES6-subset parser.
  Purpose: builds AST by ES5.1 grammar, including functions, object literals with
  get/set, arrays, switch, try/catch/finally, with, labels, and for-in; plus
  let/const, class/extends/super, arrow functions, object/array spread,
  default/rest/pattern parameters, and destructuring declarations.
  Also ES2019–ES2021: optional catch binding, `??` (mixing with `||`/`&&`
  without parentheses is rejected), logical assignment and optional chaining
  (`?.`/`?.[]`/`?.()`), including rejection of optional-chain assignment/
  update targets. The module goal supports top-level import/export,
  dynamic `import()`/`import.meta`, import attributes/JSON modules, and
  top-level await.
  Design: one lookahead token plus FNext buffer; expressions are parsed by
  operator precedence; "use strict" directives enable strict checks (octal, with,
  delete identifier, duplicate params); regexp literals are rescanned by lexer
  when needed; ASI is implemented via NewlineBefore and ExpectSemicolon.
  Links: uses jslexer and jsast; result is TJSProgram for jscompiler. }

interface

uses
  SysUtils, Classes, jslexer, jsast, jscore, jsbigint;

type
  TJSParser = class
  private
    FLexer: TJSLexer;
    FCurrent: TToken;
    FNext: TToken;
    FNext2: TToken;
    FArena: TJSNodeList;
    FSourceName: UnicodeString;
    FStrictMode: Boolean;
    FStrictContext: Boolean;
    FInAllowed: Boolean;
    FInGenerator: Boolean;
    FInGeneratorParams: Boolean;
    FInAsync: Boolean;
    FInAsyncParams: Boolean;
    FLastIdentifierEscaped: Boolean;
    FArgumentsTrailingComma: Boolean;
    FFunctionDepth: Integer;
    FModuleGoal: Boolean;
    FHasTopLevelAwait: Boolean;
    FInClassInitializerDepth: Integer;
    FBlockDepth: Integer;
    FInSwitchClause: Boolean;
    FInStatementListItem: Boolean;
    FAllowSuperProperty: Boolean;
    FAllowSuperCall: Boolean;
    FInitialAllowSuperProperty: Boolean;
    FInitialAllowSuperCall: Boolean;
    function IsPunct(const AText: UnicodeString): Boolean;
    function IsKeyword(const AText: UnicodeString): Boolean;
    function IsIdentifierToken: Boolean;
    function IsIdentifierNameToken: Boolean;
    function IsStrictReservedWord(const AText: UnicodeString): Boolean;
    function AcceptPunct(const AText: UnicodeString): Boolean;
    function AcceptKeyword(const AText: UnicodeString): Boolean;
    procedure ExpectPunct(const AText: UnicodeString);
    procedure ExpectKeyword(const AText: UnicodeString);
    procedure ExpectSemicolon;
    procedure Advance;
    function PeekToken: TToken;
    function PeekToken2: TToken;
    function IsAsyncFunctionStart: Boolean;
    function IsAsyncArrowSingleParamStart: Boolean;
    procedure Error(const AMessage: AnsiString);
    procedure ErrorAt(const AMessage: AnsiString; ALine, AColumn: Integer);
    function Track(ANode: TJSNode): TJSNode;
    function ParseIdentifierName: UnicodeString;
    function ParseIdentifier: UnicodeString;
    function ParseModuleItem: TJSNode;
    function ParseImportDeclaration: TJSNode;
    function ParseExportDeclaration: TJSNode;
    function ParseModuleSpecifier: UnicodeString;
    function ParseImportAttributes: UnicodeString;
    function ParseImportSpecifier: TJSNode;
    function ParseExportSpecifier: TJSNode;
    function ParseStatement: TJSNode;
    function ParseSubStatement: TJSNode;
    procedure ValidateUsingList(ABody: TJSNodeList; AParams: TJSNodeList);
    procedure ValidateUsingCatchParam(ABlock: TJSNode;
      const ACatchName: UnicodeString; ACatchTarget: TJSNode);
    function ParseBlockStatement: TJSBlockStatement;
    function ParsePlainStatementList(const AEndPunct: UnicodeString): TJSNodeList;
    function ParseDirectiveStatementList(const AEndPunct: UnicodeString;
      out ASawStrict: Boolean; AModuleItems: Boolean = False): TJSNodeList;
    function ParseVariableStatement(AExpectSemicolon: Boolean;
      AKind: TJSDeclarationKind = dkVar;
      AAllowConstNoInit: Boolean = False): TJSVariableStatement;
    function IsUsingDeclarationStart: Boolean;
    function IsAwaitUsingDeclarationStart: Boolean;
    procedure ValidateAwaitUsingContext;
    function ParseUsingStatement(AIsAwait: Boolean;
      AExpectSemicolon: Boolean = True): TJSVariableStatement;
    function ParseVariableDeclarator: TJSVariableDeclarator;
    function ParseBindingPattern: TJSNode;
    function ParseBindingElement: TJSNode;
    function ParseArrayBindingPattern: TJSNode;
    function ParseObjectBindingPattern: TJSNode;
    function ConvertToPattern(ANode: TJSNode;
      AAllowMember: Boolean = False): TJSNode;
    procedure CollectBindingNames(ANode: TJSNode; ANames: TJSNodeList);
    function BindingPatternHasName(ANode: TJSNode;
      const AName: UnicodeString): Boolean;
    function HasVarDeclaredName(ANode: TJSNode;
      const AName: UnicodeString): Boolean;
    function ParamsAreSimple(AFunction: TJSFunctionNode): Boolean;
    function ParseFunction(AIsDeclaration: Boolean;
      AIsAsync: Boolean = False; AAllowAnonymous: Boolean = False): TJSFunctionNode;
    function ParseFunctionBody(AFunction: TJSFunctionNode): TJSBlockStatement;
    function ParseClass(AIsDeclaration: Boolean;
      AAllowAnonymous: Boolean = False): TJSClassNode;
    function ParseClassElement(ADerived: Boolean): TJSClassElement;
    function ParseArrowBody(AParams: TJSNodeList; ALine,
      AColumn: Integer; AIsAsync: Boolean = False): TJSFunctionNode;
    function AsyncCallToParams(ACall: TJSCallExpression): TJSNodeList;
    procedure ArrowParamsFromExpression(AExpr: TJSNode; AParams: TJSNodeList);
    procedure ValidateFunctionStrict(AFunction: TJSFunctionNode);
    procedure ValidateNonSimpleParams(AFunction: TJSFunctionNode);
    procedure ValidateAsyncParams(AFunction: TJSFunctionNode);
    procedure ValidateAsyncFunctionEarly(AFunction: TJSFunctionNode);
    function ContainsAwaitNode(ANode: TJSNode): Boolean;
    function ParseIfStatement: TJSNode;
    function ParseDoWhileStatement: TJSNode;
    function ParseWhileStatement: TJSNode;
    function ParseForStatement: TJSNode;
    function ParseContinueStatement: TJSNode;
    function ParseBreakStatement: TJSNode;
    function ParseReturnStatement: TJSNode;
    function ParseWithStatement: TJSNode;
    function ParseSwitchStatement: TJSNode;
    function ParseThrowStatement: TJSNode;
    function ParseTryStatement: TJSNode;
    function ParseDebuggerStatement: TJSNode;
    function ParseLabeledStatement: TJSNode;
    function ParseExpressionStatement: TJSNode;
    function ParseExpression: TJSNode;
    function ParseAssignmentExpression: TJSNode;
    function ParseYieldExpression: TJSNode;
    function ParseConditionalExpression: TJSNode;
    function ParseShortCircuitExpression: TJSNode;
    function ParseLogicalOrExpression: TJSNode;
    function ParseLogicalAndExpression: TJSNode;
    function ParseBitwiseOrExpression: TJSNode;
    function ParseBitwiseXorExpression: TJSNode;
    function ParseBitwiseAndExpression: TJSNode;
    function ParseEqualityExpression: TJSNode;
    function ParseRelationalExpression: TJSNode;
    function ParseShiftExpression: TJSNode;
    function ParseAdditiveExpression: TJSNode;
    function ParseMultiplicativeExpression: TJSNode;
    function ParseExponentiationExpression: TJSNode;
    function ParseUnaryExpression: TJSNode;
    function ParsePostfixExpression: TJSNode;
    function ParseLeftHandSideExpression: TJSNode;
    function ParseNewExpression: TJSNode;
    function ParseMemberExpression: TJSNode;
    function ParsePrimaryExpression: TJSNode;
    function ParseArguments: TJSNodeList;
    function ParseArrayLiteral: TJSNode;
    function ParseTemplateLiteral(ATag: TJSNode): TJSNode;
    function ParseObjectLiteral: TJSNode;
    function ParsePropertyName: UnicodeString;
    procedure CheckAssignmentTarget(ATarget: TJSNode);
    procedure CheckStrictBindingName(const AName: UnicodeString;
      ALine, AColumn: Integer);
    function IsAssignmentOperator(const AText: UnicodeString): Boolean;
  public
    constructor Create(const ASource, ASourceName: UnicodeString;
      AStrictContext: Boolean = False; AIsModule: Boolean = False;
      AAllowSuperProperty: Boolean = False;
      AAllowSuperCall: Boolean = False);
    destructor Destroy; override;
    function Parse: TJSProgram;
  end;

implementation

constructor TJSParser.Create(const ASource, ASourceName: UnicodeString;
  AStrictContext: Boolean; AIsModule: Boolean;
  AAllowSuperProperty: Boolean; AAllowSuperCall: Boolean);
begin
  inherited Create;
  FLexer := TJSLexer.Create(ASource, ASourceName);
  FModuleGoal := AIsModule;
  FCurrent := nil;
  FNext := nil;
  FNext2 := nil;
  FArena := nil;
  FSourceName := ASourceName;
  FStrictMode := AStrictContext or AIsModule;
  FStrictContext := AStrictContext or AIsModule;
  FInAllowed := True;
  FInGenerator := False;
  FInGeneratorParams := False;
  FInAsync := False;
  FInAsyncParams := False;
  FLastIdentifierEscaped := False;
  FArgumentsTrailingComma := False;
  FFunctionDepth := 0;
  FHasTopLevelAwait := False;
  FInClassInitializerDepth := 0;
  FBlockDepth := 0;
  FInSwitchClause := False;
  FInStatementListItem := False;
  FAllowSuperProperty := AAllowSuperProperty;
  FAllowSuperCall := AAllowSuperCall;
  FInitialAllowSuperProperty := AAllowSuperProperty;
  FInitialAllowSuperCall := AAllowSuperCall;
end;

destructor TJSParser.Destroy;
begin
  if FCurrent <> nil then
    FCurrent.Free;
  if FNext <> nil then
    FNext.Free;
  if FNext2 <> nil then
    FNext2.Free;
  FLexer.Free;
  inherited Destroy;
end;

// Точка входа: создаёт TJSProgram-арену, разбирает директивный пролог
// (use strict) и тело программы, требуя EOF в конце.
// EN: Entry point: creates TJSProgram arena, parses directive prologue (use strict) and program body,
// EN: requiring EOF at end.
function TJSParser.Parse: TJSProgram;
var
  BodyList: TJSNodeList;
  SawStrict: Boolean;
begin
  Result := TJSProgram.Create;
  FArena := Result.Arena;
  Result.SourceName := FSourceName;
  Result.IsModule := FModuleGoal;
  FStrictMode := FStrictContext;
  FInAllowed := True;
  FInGenerator := False;
  FInGeneratorParams := False;
  FInAsync := False;
  FInAsyncParams := False;
  FHasTopLevelAwait := False;
  FInClassInitializerDepth := 0;
  FBlockDepth := 0;
  FInSwitchClause := False;
  FInStatementListItem := False;
  FAllowSuperProperty := FInitialAllowSuperProperty;
  FAllowSuperCall := FInitialAllowSuperCall;
  FLastIdentifierEscaped := False;
  FArgumentsTrailingComma := False;
  FCurrent := FLexer.NextToken;
  FNext := nil;
  FNext2 := nil;
  BodyList := ParseDirectiveStatementList('', SawStrict, FModuleGoal);
  Result.Body := BodyList;
  Result.HasTopLevelAwait := FHasTopLevelAwait;
  Result.IsStrict := FStrictMode;
  if FCurrent.Kind <> tkEOF then
    Error('unexpected token');
end;

function TJSParser.IsPunct(const AText: UnicodeString): Boolean;
begin
  Result := (FCurrent <> nil) and (FCurrent.Kind = tkPunctuator) and
    (FCurrent.Text = AText);
end;

function TJSParser.IsKeyword(const AText: UnicodeString): Boolean;
begin
  Result := (FCurrent <> nil) and (FCurrent.Kind = tkKeyword) and
    (FCurrent.Text = AText);
end;

function TJSParser.IsStrictReservedWord(const AText: UnicodeString): Boolean;
begin
  case FLexer.KeywordText(AText) of
    kwImplements, kwInterface, kwLet, kwPackage, kwPrivate, kwProtected,
    kwPublic, kwStatic, kwYield:
      Result := True;
  else
    Result := False;
  end;
end;

function TJSParser.IsIdentifierToken: Boolean;
begin
  Result := (FCurrent <> nil) and
    ((FCurrent.Kind = tkIdentifier) or
     ((FCurrent.Kind = tkKeyword) and (not FStrictMode) and
      IsStrictReservedWord(FCurrent.Text)));
  if Result and (FInGenerator or FInGeneratorParams) and
    (FCurrent.Text = 'yield') then
    Result := False;
  if Result and (FInAsync or FInAsyncParams) and
    (FCurrent.Text = 'await') then
    Result := False;
end;

function TJSParser.IsIdentifierNameToken: Boolean;
begin
  Result := (FCurrent <> nil) and
    ((FCurrent.Kind = tkIdentifier) or (FCurrent.Kind = tkKeyword));
end;

function TJSParser.AcceptPunct(const AText: UnicodeString): Boolean;
begin
  Result := IsPunct(AText);
  if Result then
    Advance;
end;

function TJSParser.AcceptKeyword(const AText: UnicodeString): Boolean;
begin
  Result := IsKeyword(AText);
  if Result then
    Advance;
end;

procedure TJSParser.ExpectPunct(const AText: UnicodeString);
begin
  if not IsPunct(AText) then
    Error('expected ''' + AnsiString(AText) + '''');
  Advance;
end;

procedure TJSParser.ExpectKeyword(const AText: UnicodeString);
begin
  if not IsKeyword(AText) then
    Error('expected ''' + AnsiString(AText) + '''');
  Advance;
end;

// ASI: ';' можно не писать перед '}', EOF или если между токенами был
// перевод строки (FCurrent.NewlineBefore).
// EN: ASI: ';' may be omitted before '}', EOF, or when there was a line break between tokens
// EN: (FCurrent.NewlineBefore).
procedure TJSParser.ExpectSemicolon;
begin
  if IsPunct(';') then
  begin
    Advance;
    Exit;
  end;
  if IsPunct('}') or (FCurrent.Kind = tkEOF) or FCurrent.NewlineBefore then
    Exit;
  Error('expected '';''');
end;

// Освобождает текущий токен и переходит к следующему; FNext используется
// для lookahead (метки, postfix ++/--, regex-rescan).
// EN: Frees current token and advances to next; FNext is used for lookahead (labels, postfix ++/--,
// EN: regex-rescan).
procedure TJSParser.Advance;
begin
  FCurrent.Free;
  FCurrent := nil;
  if FNext <> nil then
  begin
    FCurrent := FNext;
    FNext := FNext2;
    FNext2 := nil;
  end
  else
    FCurrent := FLexer.NextToken;
end;

function TJSParser.PeekToken: TToken;
begin
  if FNext = nil then
    FNext := FLexer.NextToken;
  Result := FNext;
end;

function TJSParser.PeekToken2: TToken;
begin
  if FNext = nil then
    FNext := FLexer.NextToken;
  if FNext2 = nil then
    FNext2 := FLexer.NextToken;
  Result := FNext2;
end;

function TJSParser.IsAsyncFunctionStart: Boolean;
begin
  Result := (FCurrent <> nil) and (FCurrent.Kind = tkIdentifier) and
    (FCurrent.Text = 'async') and (not FCurrent.HasEscape);
  if not Result then
    Exit;
  Result := (PeekToken.Kind = tkKeyword) and (PeekToken.Text = 'function') and
    (not PeekToken.NewlineBefore);
end;

function TJSParser.IsAsyncArrowSingleParamStart: Boolean;
begin
  Result := (FCurrent <> nil) and (FCurrent.Kind = tkIdentifier) and
    (FCurrent.Text = 'async') and (not FCurrent.HasEscape);
  if not Result then
    Exit;
  Result := (PeekToken.Kind = tkIdentifier) and
    (not PeekToken.NewlineBefore) and
    (PeekToken2.Kind = tkPunctuator) and (PeekToken2.Text = '=>');
end;

procedure TJSParser.Error(const AMessage: AnsiString);
begin
  ErrorAt(AMessage, FCurrent.Line, FCurrent.Column);
end;

procedure TJSParser.ErrorAt(const AMessage: AnsiString;
  ALine, AColumn: Integer);
begin
  raise EJSSyntaxError.Create(AMessage, ALine, AColumn, FSourceName);
end;

// Все созданные узлы попадают в арену программы (TJSProgram.Arena), чтобы
// освобождать AST без рекурсивного владения.
// EN: All created nodes go to program arena (TJSProgram.Arena) to free AST without recursive
// EN: ownership.
function TJSParser.Track(ANode: TJSNode): TJSNode;
begin
  FArena.AddNode(ANode);
  Result := ANode;
end;

function TJSParser.ParseIdentifierName: UnicodeString;
begin
  if not IsIdentifierNameToken then
    Error('expected identifier name');
  Result := FCurrent.Text;
  Advance;
end;

function TJSParser.ParseIdentifier: UnicodeString;
begin
  if not IsIdentifierToken then
    Error('expected identifier');
  Result := FCurrent.Text;
  FLastIdentifierEscaped := FCurrent.HasEscape;
  Advance;
end;

procedure TJSParser.CheckStrictBindingName(const AName: UnicodeString;
  ALine, AColumn: Integer);
begin
  if (FInClassInitializerDepth > 0) and (AName = 'await') then
    ErrorAt('await is not a valid binding name in class static block',
      ALine, AColumn);
  if not FStrictMode then
    Exit;
  if (AName = 'eval') or (AName = 'arguments') then
    ErrorAt('invalid binding name in strict mode', ALine, AColumn);
  if IsStrictReservedWord(AName) then
    ErrorAt('reserved word in strict mode', ALine, AColumn);
end;

function TJSParser.ParsePlainStatementList(const AEndPunct: UnicodeString): TJSNodeList;
var
  OuterList: Boolean;
begin
  Result := TJSNodeList.Create;
  while True do
  begin
    if AEndPunct = '' then
    begin
      if FCurrent.Kind = tkEOF then
        Break;
    end
    else if IsPunct(AEndPunct) then
      Break;
    OuterList := FInStatementListItem;
    FInStatementListItem := True;
    try
      Result.AddNode(Self.ParseStatement);
    finally
      FInStatementListItem := OuterList;
    end;
  end;
  ValidateUsingList(Result, nil);
end;

// Разбирает список операторов и распознаёт директивный пролог: строковый
// литерал "use strict" без escapes включает strict; octal-escape в прологе
// проверяется после обнаружения strict.
// EN: Parses statement list and recognizes directive prologue: string literal "use strict" without
// EN: escapes enables strict; octal escape in prologue is checked after strict is detected.
function TJSParser.ParseDirectiveStatementList(const AEndPunct: UnicodeString;
  out ASawStrict: Boolean; AModuleItems: Boolean): TJSNodeList;
var
  Stmt: TJSNode;
  ExprStmt: TJSExpressionStatement;
  Lit: TJSLiteral;
  InPrologue: Boolean;
  OuterList: Boolean;
  OctalLine, OctalCol: Integer;
begin
  Result := TJSNodeList.Create;
  ASawStrict := False;
  InPrologue := True;
  OctalLine := 0;
  OctalCol := 0;
  while True do
  begin
    if AEndPunct = '' then
    begin
      if FCurrent.Kind = tkEOF then
        Break;
    end
    else if IsPunct(AEndPunct) then
      Break;
    OuterList := FInStatementListItem;
    FInStatementListItem := True;
    try
      if AModuleItems and
        (IsKeyword('import') or IsKeyword('export')) then
        Stmt := ParseModuleItem
      else
        Stmt := ParseStatement;
    finally
      FInStatementListItem := OuterList;
    end;
    Result.AddNode(Stmt);
    if InPrologue then
    begin
      if Stmt is TJSExpressionStatement then
      begin
        ExprStmt := TJSExpressionStatement(Stmt);
        if (ExprStmt.Expression is TJSLiteral) and
          (not ExprStmt.Expression.Parenthesized) then
        begin
          Lit := TJSLiteral(ExprStmt.Expression);
          if Lit.LiteralKind = lkString then
          begin
            if Lit.HasOctalEscape and (OctalLine = 0) then
            begin
              OctalLine := Lit.Line;
              OctalCol := Lit.Column;
            end;
            if (Lit.StringValue = 'use strict') and (not Lit.HasEscape) then
            begin
              FStrictMode := True;
              ASawStrict := True;
            end;
          end
          else
            InPrologue := False;
        end
        else
          InPrologue := False;
      end
      else
        InPrologue := False;
    end;
  end;
  if ASawStrict and (OctalLine <> 0) then
    ErrorAt('octal escape in strict mode', OctalLine, OctalCol);
  ValidateUsingList(Result, nil);
end;

// ModuleItem: import/export разрешены только на верхнем уровне module goal;
// вложенные операторы и script-режим их не принимают.
// EN: ModuleItem: import/export are allowed only at module top level; nested
// statements and script mode do not accept them.
function TJSParser.ParseModuleItem: TJSNode;
begin
  if IsKeyword('import') then
  begin
    // `import(` и `import.meta` — выражения, а не import declaration.
    // EN: `import(` and `import.meta` are expressions, not import declarations.
    if (PeekToken.Kind = tkPunctuator) and
      ((PeekToken.Text = '(') or (PeekToken.Text = '.')) then
      Exit(ParseStatement);
    Exit(ParseImportDeclaration);
  end;
  if IsKeyword('export') then
    Exit(ParseExportDeclaration);
  Result := ParseStatement;
end;

// Строковый module specifier: только string literal, без вычислений.
// EN: String module specifier: string literal only, no evaluation.
function TJSParser.ParseModuleSpecifier: UnicodeString;
begin
  if FCurrent.Kind <> tkString then
    Error('module specifier must be a string literal');
  Result := FCurrent.StringValue;
  Advance;
end;

// importSpecifier: IdentifierName [as BindingIdentifier].
// EN: importSpecifier: IdentifierName [as BindingIdentifier].
// MOD-5: поддерживается единственный атрибут `with { type: "json" }`.
// Неизвестный ключ/тип — ранняя SyntaxError; пустой набор допустим.
// EN: MOD-5 supports only `with { type: "json" }`; an unknown key/type is an
// early SyntaxError; an empty attribute set is allowed.
function TJSParser.ParseImportAttributes: UnicodeString;
var
  AL, AC: Integer;
  Key, Value: UnicodeString;
  Seen: Boolean;
begin
  Result := '';
  if not IsKeyword('with') then
    Exit;
  Advance;
  ExpectPunct('{');
  Seen := False;
  if not IsPunct('}') then
    repeat
      AL := FCurrent.Line;
      AC := FCurrent.Column;
      if IsIdentifierNameToken then
        Key := ParseIdentifierName
      else if FCurrent.Kind = tkString then
      begin
        Key := FCurrent.StringValue;
        Advance;
      end
      else
        Error('import attribute name expected');
      ExpectPunct(':');
      if FCurrent.Kind <> tkString then
        Error('import attribute value must be a string');
      Value := FCurrent.StringValue;
      Advance;
      if Key <> 'type' then
        ErrorAt('unsupported import attribute', AL, AC);
      if Seen then
        ErrorAt('duplicate import attribute', AL, AC);
      if Value <> 'json' then
        ErrorAt('unsupported module type', AL, AC);
      Result := Value;
      Seen := True;
      if not IsPunct('}') then
        ExpectPunct(',');
    until IsPunct('}');
  ExpectPunct('}');
end;

function TJSParser.ParseImportSpecifier: TJSNode;
var
  L, C: Integer;
  ImportedName, LocalName: UnicodeString;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ImportedName := ParseIdentifierName;
  if IsIdentifierToken and (FCurrent.Text = 'as') then
  begin
    Advance;
    LocalName := ParseIdentifier;
  end
  else
    LocalName := ImportedName;
  Result := Track(TJSImportSpecifier.Create(L, C, ImportedName, LocalName));
end;

// exportSpecifier: IdentifierName [as IdentifierName].
// EN: exportSpecifier: IdentifierName [as IdentifierName].
function TJSParser.ParseExportSpecifier: TJSNode;
var
  L, C: Integer;
  LocalName, ExportedName: UnicodeString;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  LocalName := ParseIdentifierName;
  if IsIdentifierToken and (FCurrent.Text = 'as') then
  begin
    Advance;
    ExportedName := ParseIdentifierName;
  end
  else
    ExportedName := LocalName;
  Result := Track(TJSExportSpecifier.Create(L, C, LocalName, ExportedName));
end;

// import Declaration: side-effect, default, named и namespace формы.
// EN: import Declaration: side-effect, default, named, and namespace forms.
function TJSParser.ParseImportDeclaration: TJSNode;
var
  L, C: Integer;
  Source: UnicodeString;
  Spec: TJSImportSpecifier;
  Decl: TJSImportDeclaration;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('import');
  if FCurrent.Kind = tkString then
  begin
    Source := ParseModuleSpecifier;
    Result := Track(TJSImportDeclaration.Create(L, C, Source));
    TJSImportDeclaration(Result).ModuleType := ParseImportAttributes;
    ExpectSemicolon;
    Exit;
  end;

  Decl := TJSImportDeclaration(Track(TJSImportDeclaration.Create(L, C, '')));
  if IsPunct('*') then
  begin
    Advance;
    if not (IsIdentifierToken and (FCurrent.Text = 'as')) then
      Error('as expected after namespace import');
    Advance;
    Spec := TJSImportSpecifier(Track(TJSImportSpecifier.Create(L, C,
      '*', ParseIdentifier)));
    Decl.Specifiers.AddNode(Spec);
  end
  else if IsIdentifierToken then
  begin
    Spec := TJSImportSpecifier(Track(TJSImportSpecifier.Create(L, C,
      'default', ParseIdentifier)));
    Decl.Specifiers.AddNode(Spec);
    if AcceptPunct(',') then
    begin
      if IsPunct('*') then
      begin
        Advance;
        if not (IsIdentifierToken and (FCurrent.Text = 'as')) then
          Error('as expected after namespace import');
        Advance;
        Spec := TJSImportSpecifier(Track(TJSImportSpecifier.Create(L, C,
          '*', ParseIdentifier)));
        Decl.Specifiers.AddNode(Spec);
      end
      else if IsPunct('{') then
      begin
        Advance;
        while not IsPunct('}') do
        begin
          Decl.Specifiers.AddNode(ParseImportSpecifier);
          if not IsPunct('}') then
            ExpectPunct(',');
        end;
        ExpectPunct('}');
      end
      else
        Error('import specifier expected');
    end;
  end
  else if IsPunct('{') then
  begin
    Advance;
    while not IsPunct('}') do
    begin
      Decl.Specifiers.AddNode(ParseImportSpecifier);
      if not IsPunct('}') then
        ExpectPunct(',');
    end;
    ExpectPunct('}');
  end
  else
    Error('import specifier expected');

  if not (IsIdentifierToken and (FCurrent.Text = 'from')) then
    Error('from expected');
  Advance;
  Source := ParseModuleSpecifier;
  Decl.Source := Source;
  Decl.ModuleType := ParseImportAttributes;
  ExpectSemicolon;
  Result := Decl;
end;

// export Declaration: локальные объявления, списки, re-export, star и default.
// EN: export Declaration: local declarations, specifier lists, re-exports,
// star, and default.
function TJSParser.ParseExportDeclaration: TJSNode;
var
  L, C: Integer;
  Source: UnicodeString;
  Decl: TJSExportDeclaration;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('export');

  if IsKeyword('default') then
  begin
    Advance;
    Decl := TJSExportDeclaration(Track(TJSExportDeclaration.Create(L, C,
      True, False, '')));
    if IsKeyword('function') then
      Decl.Declaration := ParseFunction(True, False, True)
    else if IsAsyncFunctionStart then
    begin
      Advance;
      Decl.Declaration := ParseFunction(True, True, True);
    end
    else if IsKeyword('class') then
      Decl.Declaration := ParseClass(True, True)
    else
    begin
      Decl.DefaultExpr := ParseAssignmentExpression;
      ExpectSemicolon;
    end;
    Exit(Decl);
  end;

  if IsPunct('*') then
  begin
    Advance;
    Decl := TJSExportDeclaration(Track(TJSExportDeclaration.Create(L, C,
      False, True, '')));
    if not (IsIdentifierToken and (FCurrent.Text = 'from')) then
      Error('from expected after export *');
    Advance;
    Decl.Source := ParseModuleSpecifier;
    Decl.ModuleType := ParseImportAttributes;
    ExpectSemicolon;
    Exit(Decl);
  end;

  if IsPunct('{') then
  begin
    Decl := TJSExportDeclaration(Track(TJSExportDeclaration.Create(L, C,
      False, False, '')));
    Advance;
    while not IsPunct('}') do
    begin
      Decl.Specifiers.AddNode(ParseExportSpecifier);
      if not IsPunct('}') then
        ExpectPunct(',');
    end;
    ExpectPunct('}');
    if IsIdentifierToken and (FCurrent.Text = 'from') then
    begin
      Advance;
      Decl.Source := ParseModuleSpecifier;
      Decl.ModuleType := ParseImportAttributes;
    end;
    ExpectSemicolon;
    Exit(Decl);
  end;

  if IsKeyword('var') or IsKeyword('let') or IsKeyword('const') or
    IsKeyword('function') or IsKeyword('class') or IsAsyncFunctionStart then
  begin
    Decl := TJSExportDeclaration(Track(TJSExportDeclaration.Create(L, C,
      False, False, '')));
    Decl.Declaration := ParseStatement;
    Exit(Decl);
  end;

  Error('invalid export declaration');
  Result := nil;
end;

// Диспетчер операторов ES5 по первому токену; всё остальное — expression
// statement (включая labeled statement, распознанный по lookahead ':').
// EN: ES5 statement dispatcher by first token; everything else is expression statement (including
// EN: labeled statement recognized by ':' lookahead).
function TJSParser.ParseStatement: TJSNode;
var
  L, C: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if IsPunct('{') then
    Exit(ParseBlockStatement);
  if IsPunct(';') then
  begin
    Advance;
    Exit(Track(TJSEmptyStatement.Create(L, C)));
  end;
  if IsKeyword('var') then
    Exit(ParseVariableStatement(True));
  if IsKeyword('let') then
  begin
    if (not FStrictMode) and (PeekToken.Kind = tkPunctuator) and
      ((PeekToken.Text = '=') or (PeekToken.Text = ';')) then
    begin
      // `let = ...` / `let;` в sloppy — expression с identifier `let`.
    end
    else
      Exit(ParseVariableStatement(True, dkLet));
  end;
  if IsKeyword('const') then
    Exit(ParseVariableStatement(True, dkConst));
  if IsAwaitUsingDeclarationStart then
  begin
    if not FInStatementListItem then
      Error('await using declaration is not allowed in this context');
    if FInSwitchClause then
      Error('await using declaration is not allowed directly in switch clause');
    ValidateAwaitUsingContext;
    Exit(ParseUsingStatement(True));
  end;
  if IsUsingDeclarationStart then
  begin
    if not FInStatementListItem then
      Error('using declaration is not allowed in this context');
    if FInSwitchClause then
      Error('using declaration is not allowed directly in switch clause');
    if (not FModuleGoal) and (FFunctionDepth = 0) and (FBlockDepth = 0) then
      Error('using declaration is not allowed at top level of script');
    Exit(ParseUsingStatement(False));
  end;
  if IsAsyncFunctionStart then
  begin
    Advance;
    Exit(ParseFunction(True, True));
  end;
  if IsKeyword('function') then
    Exit(ParseFunction(True));
  if IsKeyword('class') then
    Exit(ParseClass(True));
  if IsKeyword('if') then
    Exit(ParseIfStatement);
  if IsKeyword('do') then
    Exit(ParseDoWhileStatement);
  if IsKeyword('while') then
    Exit(ParseWhileStatement);
  if IsKeyword('for') then
    Exit(ParseForStatement);
  if IsKeyword('continue') then
    Exit(ParseContinueStatement);
  if IsKeyword('break') then
    Exit(ParseBreakStatement);
  if IsKeyword('return') then
    Exit(ParseReturnStatement);
  if IsKeyword('with') then
    Exit(ParseWithStatement);
  if IsKeyword('switch') then
    Exit(ParseSwitchStatement);
  if IsKeyword('throw') then
    Exit(ParseThrowStatement);
  if IsKeyword('try') then
    Exit(ParseTryStatement);
  if IsKeyword('debugger') then
    Exit(ParseDebuggerStatement);
  if IsIdentifierToken and (PeekToken.Kind = tkPunctuator) and
    (PeekToken.Text = ':') then
    Exit(ParseLabeledStatement);
  Result := ParseExpressionStatement;
end;

// Single-statement позиции (if/loop/label/with body) не являются
// StatementList: using-декларация там запрещена.
// EN: Single-statement positions (if/loop/label/with body) are not a
// StatementList: using declarations are forbidden there.
function TJSParser.ParseSubStatement: TJSNode;
var
  OuterList: Boolean;
begin
  OuterList := FInStatementListItem;
  FInStatementListItem := False;
  try
    Result := Self.ParseStatement;
  finally
    FInStatementListItem := OuterList;
  end;
end;

function TJSParser.ParseBlockStatement: TJSBlockStatement;
var
  L, C: Integer;
  OuterSwitch: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectPunct('{');
  Result := TJSBlockStatement(Track(TJSBlockStatement.Create(L, C)));
  Inc(FBlockDepth);
  OuterSwitch := FInSwitchClause;
  FInSwitchClause := False;
  try
    Result.Body := ParsePlainStatementList('}');
  finally
    FInSwitchClause := OuterSwitch;
    Dec(FBlockDepth);
  end;
  ExpectPunct('}');
end;

function TJSParser.ParseExpressionStatement: TJSNode;
begin
  Result := Track(TJSExpressionStatement.Create(FCurrent.Line, FCurrent.Column,
    ParseExpression));
  ExpectSemicolon;
end;

function TJSParser.ParseVariableDeclarator: TJSVariableDeclarator;
var
  L, C: Integer;
  Name: UnicodeString;
  Target, Init: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  Name := '';
  Target := nil;
  if IsPunct('[') or IsPunct('{') then
    Target := ParseBindingPattern
  else
  begin
    Name := ParseIdentifier;
    CheckStrictBindingName(Name, L, C);
  end;
  Init := nil;
  if AcceptPunct('=') then
    Init := ParseAssignmentExpression;
  Result := TJSVariableDeclarator(Track(TJSVariableDeclarator.Create(L, C,
    Name, Init)));
  Result.Target := Target;
end;

// Разбирает binding pattern: identifier, array или object. Default и rest
// обрабатываются вызывающим ParseBindingElement/ParseBindingArrayPattern.
// EN: Parses binding pattern: identifier, array, or object. Default and rest are handled by caller
// EN: ParseBindingElement/ParseBindingArrayPattern.
function TJSParser.ParseBindingPattern: TJSNode;
var
  L, C: Integer;
  Name: UnicodeString;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if IsPunct('[') then
    Exit(ParseArrayBindingPattern);
  if IsPunct('{') then
    Exit(ParseObjectBindingPattern);
  if not IsIdentifierToken then
    Error('binding identifier expected');
  Name := ParseIdentifier;
  CheckStrictBindingName(Name, L, C);
  Result := Track(TJSIdentifier.Create(L, C, Name));
end;

// BindingElement: pattern с необязательным `= default`.
// EN: BindingElement: pattern with optional `= default`.
function TJSParser.ParseBindingElement: TJSNode;
var
  L, C: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  Result := ParseBindingPattern;
  if AcceptPunct('=') then
    Result := Track(TJSAssignmentExpression.Create(L, C, '=', Result,
      ParseAssignmentExpression));
end;

// Array binding pattern: holes, вложенные patterns, defaults и rest.
// EN: Array binding pattern: holes, nested patterns, defaults, and rest.
function TJSParser.ParseArrayBindingPattern: TJSNode;
var
  L, C: Integer;
  Arr: TJSNodeList;
  Elem: TJSNode;
  OuterIn: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectPunct('[');
  Arr := TJSNodeList.Create;
  OuterIn := FInAllowed;
  FInAllowed := True;
  try
    try
      while not IsPunct(']') do
      begin
        if IsPunct(',') then
        begin
          Arr.AddNode(nil);
          Advance;
          Continue;
        end;
        if IsPunct('...') then
        begin
          Elem := Track(TJSSpreadExpression.Create(FCurrent.Line,
            FCurrent.Column, nil));
          Advance;
          TJSSpreadExpression(Elem).Argument := ParseBindingPattern;
          Arr.AddNode(Elem);
          if not IsPunct(']') then
            Error('rest element must be last');
          Break;
        end;
        Arr.AddNode(ParseBindingElement);
        if not IsPunct(']') then
          ExpectPunct(',');
      end;
    except
      Arr.Free;
      raise;
    end;
  finally
    FInAllowed := OuterIn;
  end;
  ExpectPunct(']');
  Result := Track(TJSArrayLiteral.Create(L, C));
  TJSArrayLiteral(Result).Elements := Arr;
end;

// Object binding pattern: shorthand, computed keys, defaults и rest.
// EN: Object binding pattern: shorthand, computed keys, defaults, and rest.
function TJSParser.ParseObjectBindingPattern: TJSNode;
var
  L, C, KL, KC: Integer;
  Props: TJSNodeList;
  Prop: TJSPropertyNode;
  KeyName: UnicodeString;
  KeyExpr, Target: TJSNode;
  OuterIn: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectPunct('{');
  Props := TJSNodeList.Create;
  OuterIn := FInAllowed;
  FInAllowed := True;
  try
    try
      while not IsPunct('}') do
      begin
      KL := FCurrent.Line;
      KC := FCurrent.Column;
      if IsPunct('...') then
      begin
        Advance;
        Prop := TJSPropertyNode(Track(TJSPropertyNode.Create(KL, KC, '',
          opkSpread, ParseBindingPattern)));
        Props.AddNode(Prop);
        if not IsPunct('}') then
          Error('rest property must be last');
        Break;
      end;
      KeyExpr := nil;
      if IsPunct('[') then
      begin
        Advance;
        KeyExpr := ParseExpression;
        ExpectPunct(']');
        KeyName := '';
      end
      else
        KeyName := ParsePropertyName;
      if AcceptPunct(':') then
        Target := ParseBindingPattern
      else
      begin
        if (KeyExpr <> nil) or (KeyName = '') then
          Error('expected binding target');
        CheckStrictBindingName(KeyName, KL, KC);
        Target := Track(TJSIdentifier.Create(KL, KC, KeyName));
      end;
      if AcceptPunct('=') then
        Target := Track(TJSAssignmentExpression.Create(KL, KC, '=', Target,
          ParseAssignmentExpression));
      Props.AddNode(Track(TJSPropertyNode.Create(KL, KC, KeyName, opkInit,
        Target, KeyExpr)));
      if not IsPunct('}') then
        ExpectPunct(',');
    end;
    except
      Props.Free;
      raise;
    end;
  finally
    FInAllowed := OuterIn;
  end;
  ExpectPunct('}');
  Result := Track(TJSObjectLiteral.Create(L, C));
  TJSObjectLiteral(Result).Properties := Props;
end;

// Преобразует expression-форму (array/object literal, assignment, spread)
// в binding pattern. Используется для arrow-параметров и assignment patterns.
// EN: Converts expression form (array/object literal, assignment, spread) to binding pattern. Used
// EN: for arrow parameters and assignment patterns.
function TJSParser.ConvertToPattern(ANode: TJSNode;
  AAllowMember: Boolean): TJSNode;
var
  I: Integer;
  E: TJSNode;
  P: TJSPropertyNode;
  RestSeen: Boolean;
begin
  if ANode = nil then
    Exit(nil);
  case ANode.Kind of
    nkIdentifier:
      begin
        CheckStrictBindingName(TJSIdentifier(ANode).Name, ANode.Line,
          ANode.Column);
        Result := ANode;
      end;
    nkMember:
      if AAllowMember and (not JSHasOptionalChain(ANode)) then
        Result := ANode
      else
        ErrorAt('invalid binding pattern', ANode.Line, ANode.Column);
    nkSpread:
      begin
        E := TJSSpreadExpression(ANode).Argument;
        if (E <> nil) and (E.Kind = nkAssignment) then
          ErrorAt('rest element cannot have an initializer', E.Line, E.Column);
        TJSSpreadExpression(ANode).Argument := ConvertToPattern(E,
          AAllowMember);
        Result := ANode;
      end;
    nkAssignment:
      begin
        if TJSAssignmentExpression(ANode).Op <> '=' then
          ErrorAt('invalid binding pattern', ANode.Line, ANode.Column);
        TJSAssignmentExpression(ANode).Left := ConvertToPattern(
          TJSAssignmentExpression(ANode).Left, AAllowMember);
        Result := ANode;
      end;
    nkArrayLiteral:
      begin
        RestSeen := False;
        for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
        begin
          E := TJSArrayLiteral(ANode).Elements.NodeAt(I);
          if E = nil then
          begin
            if RestSeen then
              ErrorAt('rest element must be last', ANode.Line, ANode.Column);
            Continue;
          end;
          if E.Kind = nkSpread then
          begin
            if RestSeen then
              ErrorAt('rest element must be last', E.Line, E.Column);
            RestSeen := True;
            TJSArrayLiteral(ANode).Elements.Items[I] := Pointer(
              ConvertToPattern(E, AAllowMember));
          end
          else
          begin
            if RestSeen then
              ErrorAt('rest element must be last', E.Line, E.Column);
            TJSArrayLiteral(ANode).Elements.Items[I] := Pointer(
              ConvertToPattern(E, AAllowMember));
          end;
        end;
        if RestSeen and TJSArrayLiteral(ANode).TrailingComma then
          ErrorAt('rest element must be last', ANode.Line, ANode.Column);
        Result := ANode;
      end;
    nkObjectLiteral:
      begin
        RestSeen := False;
        for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
        begin
          P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
          if P.ObjKind = opkSpread then
          begin
            if RestSeen then
              ErrorAt('rest property must be last', P.Line, P.Column);
            if (P.Value <> nil) and (P.Value.Kind = nkAssignment) then
              ErrorAt('rest property cannot have an initializer', P.Line,
                P.Column);
            RestSeen := True;
            P.Value := ConvertToPattern(P.Value, AAllowMember);
          end
          else
          begin
            if RestSeen then
              ErrorAt('rest property must be last', P.Line, P.Column);
            if P.IsMethod or (P.ObjKind in [opkGet, opkSet]) then
              ErrorAt('invalid binding pattern', P.Line, P.Column);
            P.Value := ConvertToPattern(P.Value, AAllowMember);
          end;
        end;
        if RestSeen and TJSObjectLiteral(ANode).TrailingComma then
          ErrorAt('rest property must be last', ANode.Line, ANode.Column);
        Result := ANode;
      end;
  else
    ErrorAt('invalid binding pattern', ANode.Line, ANode.Column);
  end;
end;

// Собирает identifier-узлы binding pattern-а в порядке появления.
// EN: Collects identifier nodes of binding pattern in order of appearance.
procedure TJSParser.CollectBindingNames(ANode: TJSNode; ANames: TJSNodeList);
var
  I: Integer;
  P: TJSPropertyNode;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkIdentifier:
      ANames.AddNode(ANode);
    nkSpread:
      CollectBindingNames(TJSSpreadExpression(ANode).Argument, ANames);
    nkAssignment:
      CollectBindingNames(TJSAssignmentExpression(ANode).Left, ANames);
    nkArrayLiteral:
      for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
        CollectBindingNames(TJSArrayLiteral(ANode).Elements.NodeAt(I), ANames);
    nkObjectLiteral:
      for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
      begin
        P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
        CollectBindingNames(P.Value, ANames);
      end;
  end;
end;

function TJSParser.BindingPatternHasName(ANode: TJSNode;
  const AName: UnicodeString): Boolean;
var
  I: Integer;
  P: TJSPropertyNode;
begin
  if ANode = nil then
    Exit(False);
  case ANode.Kind of
    nkIdentifier:
      Exit(TJSIdentifier(ANode).Name = AName);
    nkSpread:
      Exit(BindingPatternHasName(TJSSpreadExpression(ANode).Argument, AName));
    nkAssignment:
      Exit(BindingPatternHasName(TJSAssignmentExpression(ANode).Left, AName));
    nkArrayLiteral:
      for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
        if BindingPatternHasName(TJSArrayLiteral(ANode).Elements.NodeAt(I),
          AName) then
          Exit(True);
    nkObjectLiteral:
      for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
      begin
        P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
        if BindingPatternHasName(P.Value, AName) then
          Exit(True);
      end;
  end;
  Result := False;
end;

// Ищет var-объявление с данным именем в Statement (не заходя во вложенные
// функции/классы) для early error ForDeclaration vs VarDeclaredNames.
// EN: Searches for a var declaration with the given name in a Statement
// without entering nested functions/classes (ForDeclaration early error).
function TJSParser.HasVarDeclaredName(ANode: TJSNode;
  const AName: UnicodeString): Boolean;
var
  I: Integer;
  N: TJSNode;
  D: TJSVariableDeclarator;
begin
  if ANode = nil then
    Exit(False);
  case ANode.Kind of
    nkVarStatement:
      if TJSVariableStatement(ANode).DeclarationKind = dkVar then
        for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
        begin
          D := TJSVariableDeclarator(
            TJSVariableStatement(ANode).Declarations.NodeAt(I));
          if D.Target <> nil then
          begin
            if BindingPatternHasName(D.Target, AName) then
              Exit(True);
          end
          else if D.Name = AName then
            Exit(True);
        end;
    nkBlock:
      for I := 0 to TJSBlockStatement(ANode).Body.Count - 1 do
        if HasVarDeclaredName(TJSBlockStatement(ANode).Body.NodeAt(I),
          AName) then
          Exit(True);
    nkIf:
      Exit(HasVarDeclaredName(TJSIfStatement(ANode).Consequent, AName) or
        HasVarDeclaredName(TJSIfStatement(ANode).Alternate, AName));
    nkDoWhile:
      Exit(HasVarDeclaredName(TJSDoWhileStatement(ANode).Body, AName));
    nkWhile:
      Exit(HasVarDeclaredName(TJSWhileStatement(ANode).Body, AName));
    nkFor:
      begin
        N := TJSForStatement(ANode).Init;
        if (N <> nil) and (N.Kind = nkVarStatement) and
          (TJSVariableStatement(N).DeclarationKind = dkVar) and
          HasVarDeclaredName(N, AName) then
          Exit(True);
        Exit(HasVarDeclaredName(TJSForStatement(ANode).Body, AName));
      end;
    nkForIn:
      begin
        N := TJSForInStatement(ANode).Left;
        if (N <> nil) and (N.Kind = nkVarStatement) and
          (TJSVariableStatement(N).DeclarationKind = dkVar) and
          HasVarDeclaredName(N, AName) then
          Exit(True);
        Exit(HasVarDeclaredName(TJSForInStatement(ANode).Body, AName));
      end;
    nkSwitch:
      for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
      begin
        N := TJSSwitchStatement(ANode).Cases.NodeAt(I);
        if (N.Kind = nkSwitchCase) and
          HasVarDeclaredName(N, AName) then
          Exit(True);
      end;
    nkSwitchCase:
      for I := 0 to TJSSwitchCase(ANode).Statements.Count - 1 do
        if HasVarDeclaredName(TJSSwitchCase(ANode).Statements.NodeAt(I),
          AName) then
          Exit(True);
    nkLabeled:
      Exit(HasVarDeclaredName(TJSLabeledStatement(ANode).Body, AName));
    nkTry:
      Exit(HasVarDeclaredName(TJSTryStatement(ANode).Block, AName) or
        HasVarDeclaredName(TJSTryStatement(ANode).CatchBlock, AName) or
        HasVarDeclaredName(TJSTryStatement(ANode).FinallyBlock, AName));
  end;
  Result := False;
end;

// Ранние ошибки using/await using в StatementList: дубликаты BindingNames,
// конфликты с другими лексическими объявлениями, параметрами функции и
// VarDeclaredNames этого же списка.
// EN: Early errors for using/await using in a StatementList: duplicate
// BindingNames, conflicts with other lexical declarations, function parameters,
// and VarDeclaredNames of the same list.
procedure TJSParser.ValidateUsingList(ABody: TJSNodeList;
  AParams: TJSNodeList);
var
  UsingNames, OtherNames, ParamNames: TJSStringList;
  I, J: Integer;
  N: TJSNode;
  VS: TJSVariableStatement;
  D: TJSVariableDeclarator;

  procedure AddPatternNames(ANode: TJSNode; AList: TJSStringList);
  var
    K: Integer;
    LNodes: TJSNodeList;
  begin
    if ANode = nil then
      Exit;
    LNodes := TJSNodeList.Create;
    try
      CollectBindingNames(ANode, LNodes);
      for K := 0 to LNodes.Count - 1 do
        AList.AddName(TJSIdentifier(LNodes.NodeAt(K)).Name);
    finally
      LNodes.Free;
    end;
  end;

begin
  if ABody = nil then
    Exit;
  UsingNames := TJSStringList.Create;
  OtherNames := TJSStringList.Create;
  ParamNames := TJSStringList.Create;
  try
    if AParams <> nil then
      for I := 0 to AParams.Count - 1 do
        AddPatternNames(AParams.NodeAt(I), ParamNames);
    for I := 0 to ABody.Count - 1 do
    begin
      N := ABody.NodeAt(I);
      if N.Kind = nkVarStatement then
      begin
        VS := TJSVariableStatement(N);
        for J := 0 to VS.Declarations.Count - 1 do
        begin
          D := TJSVariableDeclarator(VS.Declarations.NodeAt(J));
          if VS.IsUsing then
          begin
            if UsingNames.HasName(D.Name) then
              ErrorAt('duplicate using binding', D.Line, D.Column);
            UsingNames.AddName(D.Name);
          end
          else if VS.DeclarationKind in [dkLet, dkConst] then
          begin
            if D.Target <> nil then
              AddPatternNames(D.Target, OtherNames)
            else
              OtherNames.AddName(D.Name);
          end;
        end;
      end
      else if (N.Kind = nkClass) and TJSClassNode(N).IsDeclaration then
        OtherNames.AddName(TJSClassNode(N).Name)
      else if (N.Kind = nkFunction) and TJSFunctionNode(N).IsDeclaration then
      begin
        if TJSFunctionNode(N).Name <> '' then
          OtherNames.AddName(TJSFunctionNode(N).Name);
      end;
    end;
    for I := 0 to UsingNames.Count - 1 do
    begin
      if OtherNames.HasName(UsingNames.NameAt(I)) then
        Error('using binding conflicts with lexical declaration');
      if ParamNames.HasName(UsingNames.NameAt(I)) then
        Error('using binding conflicts with parameter');
      for J := 0 to ABody.Count - 1 do
        if HasVarDeclaredName(ABody.NodeAt(J), UsingNames.NameAt(I)) then
          Error('using binding conflicts with var declaration');
    end;
  finally
    UsingNames.Free;
    OtherNames.Free;
    ParamNames.Free;
  end;
end;

// CatchClause: using-binding в теле catch не может совпадать с catch-параметром.
// EN: CatchClause: a using binding in the catch body cannot match the catch parameter.
procedure TJSParser.ValidateUsingCatchParam(ABlock: TJSNode;
  const ACatchName: UnicodeString; ACatchTarget: TJSNode);
var
  I, J: Integer;
  Body: TJSNodeList;
  N: TJSNode;
  VS: TJSVariableStatement;
  D: TJSVariableDeclarator;
begin
  if (ABlock = nil) or (ABlock.Kind <> nkBlock) then
    Exit;
  Body := TJSBlockStatement(ABlock).Body;
  if Body = nil then
    Exit;
  for I := 0 to Body.Count - 1 do
  begin
    N := Body.NodeAt(I);
    if (N.Kind <> nkVarStatement) or
      (not TJSVariableStatement(N).IsUsing) then
      Continue;
    VS := TJSVariableStatement(N);
    for J := 0 to VS.Declarations.Count - 1 do
    begin
      D := TJSVariableDeclarator(VS.Declarations.NodeAt(J));
      if (ACatchTarget <> nil) and
        BindingPatternHasName(ACatchTarget, D.Name) then
        ErrorAt('using binding conflicts with catch parameter',
          D.Line, D.Column);
      if (ACatchTarget = nil) and (D.Name = ACatchName) then
        ErrorAt('using binding conflicts with catch parameter',
          D.Line, D.Column);
    end;
  end;
end;

// Простой parameter list — только identifiers без default/rest/patterns.
// EN: Simple parameter list — identifiers only, no default/rest/patterns.
function TJSParser.ParamsAreSimple(AFunction: TJSFunctionNode): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to AFunction.Params.Count - 1 do
    if AFunction.Params.NodeAt(I).Kind <> nkIdentifier then
      Exit(False);
end;

function TJSParser.ParseVariableStatement(AExpectSemicolon: Boolean;
  AKind: TJSDeclarationKind; AAllowConstNoInit: Boolean): TJSVariableStatement;
var
  L, C: Integer;
  I: Integer;
  Decl: TJSVariableDeclarator;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  case AKind of
    dkLet: ExpectKeyword('let');
    dkConst: ExpectKeyword('const');
  else
    ExpectKeyword('var');
  end;
  Result := TJSVariableStatement(Track(TJSVariableStatement.Create(L, C)));
  Result.DeclarationKind := AKind;
  repeat
    Result.Declarations.AddNode(ParseVariableDeclarator);
  until not AcceptPunct(',');
  if (AKind = dkConst) and (not AAllowConstNoInit) then
    for I := 0 to Result.Declarations.Count - 1 do
    begin
      Decl := TJSVariableDeclarator(Result.Declarations.NodeAt(I));
      if Decl.Init = nil then
        ErrorAt('const declaration requires initializer', Decl.Line, Decl.Column);
    end;
  if AExpectSemicolon then
    ExpectSemicolon;
end;

// using [no newline] BindingIdentifier = Initializer [, ...];
// await using разрешён в async function и module top level.
// EN: using [no newline] BindingIdentifier = Initializer [, ...]; await using
// is allowed in async functions and at module top level.
function TJSParser.IsUsingDeclarationStart: Boolean;
begin
  Result := IsIdentifierToken and (FCurrent.Text = 'using') and
    (not FCurrent.HasEscape) and (PeekToken.Kind = tkIdentifier) and
    (not PeekToken.NewlineBefore);
end;

function TJSParser.IsAwaitUsingDeclarationStart: Boolean;
begin
  Result := (FCurrent <> nil) and (FCurrent.Kind = tkIdentifier) and
    (FCurrent.Text = 'await') and (not FCurrent.HasEscape) and
    (PeekToken.Kind = tkIdentifier) and
    (PeekToken.Text = 'using') and (not PeekToken.HasEscape) and
    (not PeekToken.NewlineBefore) and (PeekToken2.Kind = tkIdentifier) and
    (not PeekToken2.NewlineBefore);
end;

procedure TJSParser.ValidateAwaitUsingContext;
begin
  if FInClassInitializerDepth > 0 then
    Error('await using is not allowed in class static initialization');
  if not (FInAsync or (FModuleGoal and (FFunctionDepth = 0) and
    (not FInAsyncParams) and (FInClassInitializerDepth = 0))) then
    Error('await using is only allowed in async functions and module top level');
  if FModuleGoal and (not FInAsync) and (FFunctionDepth = 0) then
    FHasTopLevelAwait := True;
end;

function TJSParser.ParseUsingStatement(AIsAwait: Boolean;
  AExpectSemicolon: Boolean): TJSVariableStatement;
var
  L, C, DL, DC: Integer;
  Name: UnicodeString;
  Init: TJSNode;
  Decl: TJSVariableDeclarator;
  J: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if AIsAwait then
  begin
    Advance;
    if not (IsIdentifierToken and (FCurrent.Text = 'using') and
      (not FCurrent.HasEscape)) then
      Error('using expected after await');
  end;
  Advance;
  Result := TJSVariableStatement(Track(TJSVariableStatement.Create(L, C)));
  Result.DeclarationKind := dkConst;
  Result.IsUsing := True;
  Result.IsAwaitUsing := AIsAwait;
  repeat
    DL := FCurrent.Line;
    DC := FCurrent.Column;
    if not IsIdentifierToken then
      Error('using requires a binding identifier');
    Name := ParseIdentifier;
    if Name = 'let' then
      ErrorAt('using binding cannot be named let', DL, DC);
    CheckStrictBindingName(Name, DL, DC);
    for J := 0 to Result.Declarations.Count - 1 do
      if TJSVariableDeclarator(Result.Declarations.NodeAt(J)).Name = Name then
        ErrorAt('duplicate using binding', DL, DC);
    Init := nil;
    if AcceptPunct('=') then
      Init := ParseAssignmentExpression
    else if AExpectSemicolon then
      Error('using declaration requires an initializer');
    Decl := TJSVariableDeclarator(Track(TJSVariableDeclarator.Create(DL, DC,
      Name, Init)));
    Result.Declarations.AddNode(Decl);
  until not AcceptPunct(',');
  if AExpectSemicolon then
    ExpectSemicolon;
end;

// FunctionDeclaration/FunctionExpression: имя, параметры и тело. Проверки
// strict выполняются как при разборе имён, так и после тела (ValidateFunctionStrict).
// EN: FunctionDeclaration/FunctionExpression: name, params, and body. Strict checks run both while
// EN: parsing names and after body (ValidateFunctionStrict).
function TJSParser.ParseFunction(AIsDeclaration: Boolean;
  AIsAsync: Boolean; AAllowAnonymous: Boolean): TJSFunctionNode;
var
  L, C: Integer;
  Name: UnicodeString;
  ParamNode: TJSNode;
  RestSeen, IsGenerator, OuterGenerator, OuterGeneratorParams: Boolean;
  OuterAsync, OuterAsyncParams, OuterAllowSuperProp, OuterAllowSuperCall: Boolean;
  OuterClassInit: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('function');
  // Имя и параметры функции разбираются в её собственном контексте, а не в
  // контексте объемлющего генератора: `(function yield(){})` внутри
  // generator body допустим в sloppy-режиме.
  // EN: Function name and parameters are parsed in the function's own context,
  // not the surrounding generator: `(function yield(){})` inside a generator
  // body is allowed in sloppy mode.
  OuterGenerator := FInGenerator;
  OuterGeneratorParams := FInGeneratorParams;
  OuterAsync := FInAsync;
  OuterAsyncParams := FInAsyncParams;
  OuterAllowSuperProp := FAllowSuperProperty;
  OuterAllowSuperCall := FAllowSuperCall;
  OuterClassInit := FInClassInitializerDepth;
  FInGenerator := False;
  FInGeneratorParams := False;
  FInAsync := False;
  FInAsyncParams := False;
  FAllowSuperProperty := False;
  FAllowSuperCall := False;
  // Вложенная функция — граница для ContainsAwait static block: `await`
  // допустим как имя/параметр внутри неё.
  // EN: A nested function is a ContainsAwait boundary for a static block:
  // `await` is allowed as its name/parameter.
  FInClassInitializerDepth := 0;
  IsGenerator := IsPunct('*');
  if IsGenerator then
    Advance;
  Name := '';
  if AIsDeclaration then
  begin
    if not IsIdentifierToken then
    begin
      if not AAllowAnonymous then
        Error('function name expected');
      Name := '*default*';
    end
    else
    begin
      Name := ParseIdentifier;
      if FStrictMode then
        CheckStrictBindingName(Name, L, C);
    end;
  end
  else if IsIdentifierToken then
  begin
    Name := ParseIdentifier;
    if FStrictMode then
      CheckStrictBindingName(Name, L, C);
  end;
  if IsGenerator and (not AIsDeclaration) and (Name = 'yield') then
    ErrorAt('yield is not allowed as generator expression name', L, C);
  if IsGenerator and AIsAsync and (not AIsDeclaration) and (Name = 'await') then
    ErrorAt('await is not allowed as async generator expression name', L, C);
  Result := TJSFunctionNode(Track(TJSFunctionNode.Create(L, C, Name,
    AIsDeclaration)));
  Result.IsGenerator := IsGenerator;
  Result.IsAsync := AIsAsync;
  FInGeneratorParams := IsGenerator;
  FInAsyncParams := AIsAsync;
  ExpectPunct('(');
  RestSeen := False;
  if not IsPunct(')') then
  begin
    repeat
      if IsPunct('...') then
      begin
        ParamNode := Track(TJSSpreadExpression.Create(FCurrent.Line,
          FCurrent.Column, nil));
        Advance;
        TJSSpreadExpression(ParamNode).Argument := ParseBindingPattern;
        Result.Params.AddNode(ParamNode);
        RestSeen := True;
        if IsPunct(',') then
          Error('rest parameter must be last');
      end
      else
      begin
        if RestSeen then
          Error('rest parameter must be last');
        Result.Params.AddNode(ParseBindingElement);
      end;
      if not IsPunct(')') then
        ExpectPunct(',');
    until IsPunct(')');
  end;
  ExpectPunct(')');
  FInGeneratorParams := False;
  FInAsyncParams := False;
  ParseFunctionBody(Result);
  FInGenerator := OuterGenerator;
  FInGeneratorParams := OuterGeneratorParams;
  FInAsync := OuterAsync;
  FInAsyncParams := OuterAsyncParams;
  FAllowSuperProperty := OuterAllowSuperProp;
  FAllowSuperCall := OuterAllowSuperCall;
  FInClassInitializerDepth := OuterClassInit;
end;

// Тело функции имеет собственный strict-контекст и FInAllowed=True;
// директива use strict внутри тела делает strict всю функцию.
// EN: Function body has its own strict context and FInAllowed=True; use strict directive inside body
// EN: makes the whole function strict.
function TJSParser.ParseFunctionBody(
  AFunction: TJSFunctionNode): TJSBlockStatement;
var
  L, C: Integer;
  OuterStrict, OuterIn, OuterGenerator, OuterAsync, OuterSwitch: Boolean;
  OuterClassInit: Integer;
  BodyList: TJSNodeList;
  SawStrict: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectPunct('{');
  OuterStrict := FStrictMode;
  OuterIn := FInAllowed;
  OuterGenerator := FInGenerator;
  OuterAsync := FInAsync;
  OuterClassInit := FInClassInitializerDepth;
  OuterSwitch := FInSwitchClause;
  FInAllowed := True;
  FInGenerator := AFunction.IsGenerator;
  FInAsync := AFunction.IsAsync;
  FInClassInitializerDepth := 0;
  FInSwitchClause := False;
  Inc(FFunctionDepth);
  Inc(FBlockDepth);
  try
    BodyList := ParseDirectiveStatementList('}', SawStrict);
    ValidateUsingList(BodyList, AFunction.Params);
  finally
    Dec(FBlockDepth);
    Dec(FFunctionDepth);
    FInAllowed := OuterIn;
    FStrictMode := OuterStrict;
    FInGenerator := OuterGenerator;
    FInAsync := OuterAsync;
    FInClassInitializerDepth := OuterClassInit;
    FInSwitchClause := OuterSwitch;
  end;
  ExpectPunct('}');
  Result := TJSBlockStatement(Track(TJSBlockStatement.Create(L, C)));
  Result.Body := BodyList;
  AFunction.Body := Result;
  AFunction.IsStrict := OuterStrict or SawStrict;
  if AFunction.IsStrict then
    ValidateFunctionStrict(AFunction);
  if not ParamsAreSimple(AFunction) then
  begin
    if SawStrict then
      ErrorAt('use strict is not allowed with non-simple parameters',
        AFunction.Line, AFunction.Column);
    ValidateNonSimpleParams(AFunction);
  end;
  if AFunction.IsAsync then
    ValidateAsyncFunctionEarly(AFunction);
end;

// await запрещён в параметрах async-функции/стрелки, включая defaults.
// EN: await is forbidden in async function/arrow parameters, including defaults.
function TJSParser.ContainsAwaitNode(ANode: TJSNode): Boolean;
var
  I: Integer;
  P: TJSPropertyNode;
begin
  Result := False;
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkAwait:
      Exit(True);
    nkIdentifier:
      Exit(TJSIdentifier(ANode).Name = 'await');
    nkAssignment:
      Exit(ContainsAwaitNode(TJSAssignmentExpression(ANode).Left) or
        ContainsAwaitNode(TJSAssignmentExpression(ANode).Right));
    nkSpread:
      Exit(ContainsAwaitNode(TJSSpreadExpression(ANode).Argument));
    nkImportExpression:
      Exit(ContainsAwaitNode(TJSImportExpression(ANode).Source));
    nkArrayLiteral:
      for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
        if ContainsAwaitNode(TJSArrayLiteral(ANode).Elements.NodeAt(I)) then
          Exit(True);
    nkObjectLiteral:
      for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
      begin
        P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
        if ContainsAwaitNode(P.KeyExpr) or ContainsAwaitNode(P.Value) then
          Exit(True);
      end;
    nkUnary:
      Exit(ContainsAwaitNode(TJSUnaryExpression(ANode).Argument));
    nkBinary:
      Exit(ContainsAwaitNode(TJSBinaryExpression(ANode).Left) or
        ContainsAwaitNode(TJSBinaryExpression(ANode).Right));
    nkLogical:
      Exit(ContainsAwaitNode(TJSLogicalExpression(ANode).Left) or
        ContainsAwaitNode(TJSLogicalExpression(ANode).Right));
    nkConditional:
      Exit(ContainsAwaitNode(TJSConditionalExpression(ANode).Test) or
        ContainsAwaitNode(TJSConditionalExpression(ANode).Consequent) or
        ContainsAwaitNode(TJSConditionalExpression(ANode).Alternate));
    nkSequence:
      for I := 0 to TJSSequenceExpression(ANode).Expressions.Count - 1 do
        if ContainsAwaitNode(TJSSequenceExpression(ANode).Expressions.NodeAt(I)) then
          Exit(True);
    nkCall:
      begin
        if ContainsAwaitNode(TJSCallExpression(ANode).Callee) then
          Exit(True);
        for I := 0 to TJSCallExpression(ANode).Arguments.Count - 1 do
          if ContainsAwaitNode(TJSCallExpression(ANode).Arguments.NodeAt(I)) then
            Exit(True);
      end;
    nkNew:
      begin
        if ContainsAwaitNode(TJSNewExpression(ANode).Callee) then
          Exit(True);
        for I := 0 to TJSNewExpression(ANode).Arguments.Count - 1 do
          if ContainsAwaitNode(TJSNewExpression(ANode).Arguments.NodeAt(I)) then
            Exit(True);
      end;
    nkMember:
      Exit(ContainsAwaitNode(TJSMemberExpression(ANode).ObjectExpr) or
        ContainsAwaitNode(TJSMemberExpression(ANode).PropertyExpr));
    nkFunction:
      for I := 0 to TJSFunctionNode(ANode).Params.Count - 1 do
        if ContainsAwaitNode(TJSFunctionNode(ANode).Params.NodeAt(I)) then
          Exit(True);
  end;
end;

procedure TJSParser.ValidateAsyncParams(AFunction: TJSFunctionNode);
var
  I: Integer;
begin
  for I := 0 to AFunction.Params.Count - 1 do
    if ContainsAwaitNode(AFunction.Params.NodeAt(I)) then
      ErrorAt('await is not allowed in async parameters',
        AFunction.Params.NodeAt(I).Line, AFunction.Params.NodeAt(I).Column);
end;

// Async functions use UniqueFormalParameters: duplicates and conflicts with
// top-level let/const/class declarations are SyntaxError even in sloppy mode.
// EN: Async functions use UniqueFormalParameters: duplicates and conflicts with
// top-level let/const/class declarations are SyntaxError even in sloppy mode.
procedure TJSParser.ValidateAsyncFunctionEarly(AFunction: TJSFunctionNode);
var
  I, J: Integer;
  Params, Lex, Temp: TJSStringList;
  Nodes: TJSNodeList;
  N, D: TJSNode;

  procedure AddPatternNames(ANode: TJSNode; ATarget: TJSStringList);
  var
    K: Integer;
  begin
    if ANode = nil then
      Exit;
    Nodes.Clear;
    CollectBindingNames(ANode, Nodes);
    for K := 0 to Nodes.Count - 1 do
      ATarget.AddName(TJSIdentifier(Nodes.NodeAt(K)).Name);
  end;

begin
  Params := TJSStringList.Create;
  Lex := TJSStringList.Create;
  Nodes := TJSNodeList.Create;
  try
    for I := 0 to AFunction.Params.Count - 1 do
      AddPatternNames(AFunction.Params.NodeAt(I), Params);
    for I := 0 to Params.Count - 1 do
      for J := 0 to I - 1 do
        if Params.NameAt(I) = Params.NameAt(J) then
          ErrorAt('duplicate parameter name', AFunction.Line, AFunction.Column);
    if (AFunction.Body <> nil) and (AFunction.Body.Kind = nkBlock) then
    begin
      for I := 0 to TJSBlockStatement(AFunction.Body).Body.Count - 1 do
      begin
        N := TJSBlockStatement(AFunction.Body).Body.NodeAt(I);
        if (N.Kind = nkVarStatement) and
          (TJSVariableStatement(N).DeclarationKind in [dkLet, dkConst]) then
          for J := 0 to TJSVariableStatement(N).Declarations.Count - 1 do
          begin
            D := TJSVariableStatement(N).Declarations.NodeAt(J);
            if TJSVariableDeclarator(D).Target <> nil then
              AddPatternNames(TJSVariableDeclarator(D).Target, Lex)
            else
              Lex.AddName(TJSVariableDeclarator(D).Name);
          end
        else if (N.Kind = nkClass) and TJSClassNode(N).IsDeclaration then
          Lex.AddName(TJSClassNode(N).Name);
      end;
    end;
    for I := 0 to Lex.Count - 1 do
      if Params.HasName(Lex.NameAt(I)) then
        ErrorAt('lexical declaration conflicts with parameter',
          AFunction.Line, AFunction.Column);
  finally
    Nodes.Free;
    Lex.Free;
    Params.Free;
  end;
end;

// Постпроверки strict-функции: запрет eval/arguments и reserved words в
// имени/параметрах, а также дубликатов параметров.
// EN: Post-checks for strict function: forbid eval/arguments and reserved words in name/params, and
// EN: duplicate parameters.
procedure TJSParser.ValidateFunctionStrict(AFunction: TJSFunctionNode);
var
  I, J: Integer;
  Names: TJSNodeList;
  P, Q: TJSIdentifier;
  Simple: Boolean;
begin
  if (AFunction.Name = 'eval') or (AFunction.Name = 'arguments') then
    ErrorAt('invalid function name in strict mode', AFunction.Line,
      AFunction.Column);
  if IsStrictReservedWord(AFunction.Name) then
    ErrorAt('reserved word in strict mode', AFunction.Line, AFunction.Column);
  Simple := ParamsAreSimple(AFunction);
  Names := TJSNodeList.Create;
  try
    for I := 0 to AFunction.Params.Count - 1 do
      CollectBindingNames(AFunction.Params.NodeAt(I), Names);
    for I := 0 to Names.Count - 1 do
    begin
      P := TJSIdentifier(Names.NodeAt(I));
      if (P.Name = 'eval') or (P.Name = 'arguments') then
        ErrorAt('invalid parameter name in strict mode', P.Line, P.Column);
      if IsStrictReservedWord(P.Name) then
        ErrorAt('reserved word in strict mode', P.Line, P.Column);
      if AFunction.IsStrict or (not Simple) then
        for J := 0 to I - 1 do
        begin
          Q := TJSIdentifier(Names.NodeAt(J));
          if Q.Name = P.Name then
            ErrorAt('duplicate parameter name in strict mode', P.Line, P.Column);
        end;
    end;
  finally
    Names.Free;
  end;
end;

// Не-simple parameter list запрещает дубликаты BoundNames даже вне strict.
// EN: A non-simple parameter list forbids duplicate BoundNames even outside
// strict mode.
procedure TJSParser.ValidateNonSimpleParams(AFunction: TJSFunctionNode);
var
  I, J: Integer;
  Names: TJSNodeList;
  P, Q: TJSIdentifier;
begin
  Names := TJSNodeList.Create;
  try
    for I := 0 to AFunction.Params.Count - 1 do
      CollectBindingNames(AFunction.Params.NodeAt(I), Names);
    for I := 0 to Names.Count - 1 do
    begin
      P := TJSIdentifier(Names.NodeAt(I));
      for J := 0 to I - 1 do
      begin
        Q := TJSIdentifier(Names.NodeAt(J));
        if Q.Name = P.Name then
          ErrorAt('duplicate parameter name', P.Line, P.Column);
      end;
    end;
  finally
    Names.Free;
  end;
end;

function TJSParser.ParseClass(AIsDeclaration: Boolean;
  AAllowAnonymous: Boolean): TJSClassNode;
var
  L, C, EL, EC: Integer;
  Name: UnicodeString;
  Element: TJSClassElement;
  HasCtor: Boolean;
  Fn: TJSFunctionNode;
  Body: TJSBlockStatement;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('class');
  Name := '';
  if IsIdentifierToken then
    Name := ParseIdentifier;
  if AIsDeclaration and (Name = '') then
  begin
    if not AAllowAnonymous then
      Error('class name expected');
    Name := '*default*';
  end;
  Result := TJSClassNode(Track(TJSClassNode.Create(L, C, Name,
    AIsDeclaration)));
  if AcceptKeyword('extends') then
    Result.SuperClass := ParseMemberExpression;
  ExpectPunct('{');
  HasCtor := False;
  while not IsPunct('}') do
  begin
    if IsPunct(';') then
    begin
      Advance;
      Continue;
    end;
    EL := FCurrent.Line;
    EC := FCurrent.Column;
    Element := ParseClassElement(Result.SuperClass <> nil);
    if Element.ElementKind = cekConstructor then
    begin
      if HasCtor then
        ErrorAt('duplicate constructor', EL, EC);
      HasCtor := True;
    end;
    Result.Elements.AddNode(Element);
  end;
  ExpectPunct('}');
  Result.HasExplicitConstructor := HasCtor;
  if not HasCtor then
  begin
    Fn := TJSFunctionNode(Track(TJSFunctionNode.Create(L, C, Name, False)));
    Fn.IsStrict := True;
    Body := TJSBlockStatement(Track(TJSBlockStatement.Create(L, C)));
    Fn.Body := Body;
    Element := TJSClassElement(Track(TJSClassElement.Create(L, C,
      cekConstructor, '', nil, False, Fn)));
    Result.Elements.AddNode(Element);
  end;
end;

function TJSParser.ParseClassElement(ADerived: Boolean): TJSClassElement;
var
  L, C, PL, PC: Integer;
  IsStatic, IsAccessor, IsGenerator, IsAsync: Boolean;
  AccessorKind, KeyName: UnicodeString;
  Peek: TToken;
  Fn: TJSFunctionNode;
  ParamNode: TJSNode;
  RestSeen: Boolean;
  Kind: TJSClassElementKind;
  KeyExpr, FieldInit: TJSNode;
  Body: TJSBlockStatement;
  IsComputed: Boolean;
  SaveStrict: Boolean;
  OuterGenerator, OuterGeneratorParams, OuterAsync, OuterAsyncParams: Boolean;
  OuterAllowSuperProp, OuterAllowSuperCall: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  IsStatic := False;
  if ((FCurrent.Kind = tkIdentifier) or (FCurrent.Kind = tkKeyword)) and
    (FCurrent.Text = 'static') then
  begin
    Peek := PeekToken;
    if not ((Peek.Kind = tkPunctuator) and (Peek.Text = '(')) then
    begin
      IsStatic := True;
      Advance;
    end;
  end;
  if IsStatic and IsPunct('{') then
  begin
    OuterAllowSuperProp := FAllowSuperProperty;
    OuterAllowSuperCall := FAllowSuperCall;
    OuterGenerator := FInGenerator;
    OuterGeneratorParams := FInGeneratorParams;
    OuterAsync := FInAsync;
    OuterAsyncParams := FInAsyncParams;
    FAllowSuperProperty := True;
    FAllowSuperCall := False;
    FInGenerator := False;
    FInGeneratorParams := False;
    FInAsync := False;
    FInAsyncParams := False;
    Inc(FInClassInitializerDepth);
    try
      Body := ParseBlockStatement;
    finally
      Dec(FInClassInitializerDepth);
      FInGenerator := OuterGenerator;
      FInGeneratorParams := OuterGeneratorParams;
      FInAsync := OuterAsync;
      FInAsyncParams := OuterAsyncParams;
      FAllowSuperProperty := OuterAllowSuperProp;
      FAllowSuperCall := OuterAllowSuperCall;
    end;
    Exit(TJSClassElement(Track(TJSClassElement.Create(L, C, cekStaticBlock,
      '', nil, True, nil, nil, Body))));
  end;
  IsAsync := False;
  if (FCurrent.Kind = tkIdentifier) and (FCurrent.Text = 'async') and
    (not FCurrent.HasEscape) then
  begin
    Peek := PeekToken;
    if not ((Peek.Kind = tkPunctuator) and
      ((Peek.Text = '(') or (Peek.Text = '=') or (Peek.Text = ';') or
       (Peek.Text = '}'))) then
    begin
      IsAsync := True;
      Advance;
    end;
  end;
  IsGenerator := IsPunct('*');
  if IsGenerator then
    Advance;
  IsAccessor := False;
  AccessorKind := '';
  if (not IsGenerator) and (not IsAsync) and
    ((FCurrent.Kind = tkIdentifier) or (FCurrent.Kind = tkKeyword)) and
    ((FCurrent.Text = 'get') or (FCurrent.Text = 'set')) then
  begin
    Peek := PeekToken;
    if not ((Peek.Kind = tkPunctuator) and (Peek.Text = '(')) then
    begin
      IsAccessor := True;
      AccessorKind := FCurrent.Text;
      Advance;
    end;
  end;
  if IsAccessor then
    Kind := cekMethod
  else
    Kind := cekMethod;
  IsComputed := False;
  KeyExpr := nil;
  if IsPunct('[') then
  begin
    IsComputed := True;
    Advance;
    KeyExpr := ParseAssignmentExpression;
    ExpectPunct(']');
    KeyName := '';
  end
  else
    KeyName := ParsePropertyName;
  if IsAsync and (not IsStatic) and (not IsComputed) and
    (KeyName = 'constructor') then
    Error('constructor cannot be async');
  if IsAccessor then
  begin
    if AccessorKind = 'get' then
      Kind := cekGet
    else
      Kind := cekSet;
  end
  else if (not IsGenerator) and (not IsStatic) and (not IsComputed) and
    (KeyName = 'constructor') then
    Kind := cekConstructor;
  if IsGenerator and (not IsPunct('(')) then
    Error('generator marker requires a method');
  if IsAsync and (not IsPunct('(')) then
    Error('async marker requires a method');
  if (not IsAccessor) and (not IsPunct('(')) then
  begin
    if Kind = cekConstructor then
      Error('constructor cannot be a field');
    if IsPunct('=') then
    begin
      Advance;
      OuterAllowSuperProp := FAllowSuperProperty;
      OuterAllowSuperCall := FAllowSuperCall;
      OuterGenerator := FInGenerator;
      OuterGeneratorParams := FInGeneratorParams;
      OuterAsync := FInAsync;
      OuterAsyncParams := FInAsyncParams;
      FAllowSuperProperty := True;
      FAllowSuperCall := False;
      FInGenerator := False;
      FInGeneratorParams := False;
      FInAsync := False;
      FInAsyncParams := False;
      Inc(FInClassInitializerDepth);
      try
        FieldInit := ParseAssignmentExpression;
      finally
        Dec(FInClassInitializerDepth);
        FInGenerator := OuterGenerator;
        FInGeneratorParams := OuterGeneratorParams;
        FInAsync := OuterAsync;
        FInAsyncParams := OuterAsyncParams;
        FAllowSuperProperty := OuterAllowSuperProp;
        FAllowSuperCall := OuterAllowSuperCall;
      end;
    end
    else
      FieldInit := nil;
    if IsPunct(';') then
      Advance;
    Exit(TJSClassElement(Track(TJSClassElement.Create(L, C, cekField,
      KeyName, KeyExpr, IsStatic, nil, FieldInit))));
  end;
  Fn := TJSFunctionNode(Track(TJSFunctionNode.Create(L, C, KeyName, False)));
  Fn.IsGenerator := IsGenerator;
  Fn.IsAsync := IsAsync;
  OuterGenerator := FInGenerator;
  OuterGeneratorParams := FInGeneratorParams;
  OuterAsync := FInAsync;
  OuterAsyncParams := FInAsyncParams;
  FInGenerator := False;
  FInGeneratorParams := IsGenerator;
  FInAsync := False;
  FInAsyncParams := IsAsync;
  OuterAllowSuperProp := FAllowSuperProperty;
  OuterAllowSuperCall := FAllowSuperCall;
  FAllowSuperProperty := True;
  FAllowSuperCall := (Kind = cekConstructor) and ADerived;
  ExpectPunct('(');
  if IsAccessor and (AccessorKind = 'get') then
  begin
    if not IsPunct(')') then
      Error('getter must have no parameters');
  end
  else if IsAccessor then
  begin
    if IsPunct(')') then
      Error('setter must have exactly one parameter');
    ParamNode := ParseBindingElement;
    Fn.Params.AddNode(ParamNode);
    if not IsPunct(')') then
      Error('setter must have exactly one parameter');
  end
  else if not IsPunct(')') then
  begin
    RestSeen := False;
    repeat
      if IsPunct('...') then
      begin
        ParamNode := Track(TJSSpreadExpression.Create(FCurrent.Line,
          FCurrent.Column, nil));
        Advance;
        TJSSpreadExpression(ParamNode).Argument := ParseBindingPattern;
        Fn.Params.AddNode(ParamNode);
        RestSeen := True;
        if IsPunct(',') then
          Error('rest parameter must be last');
      end
      else
      begin
        if RestSeen then
          Error('rest parameter must be last');
        Fn.Params.AddNode(ParseBindingElement);
      end;
      if not IsPunct(')') then
        ExpectPunct(',');
    until IsPunct(')');
  end;
  ExpectPunct(')');
  FInGenerator := OuterGenerator;
  FInGeneratorParams := OuterGeneratorParams;
  FInAsync := OuterAsync;
  FInAsyncParams := OuterAsyncParams;
  SaveStrict := FStrictMode;
  FStrictMode := True;
  try
    ParseFunctionBody(Fn);
  finally
    FStrictMode := SaveStrict;
  end;
  FAllowSuperProperty := OuterAllowSuperProp;
  FAllowSuperCall := OuterAllowSuperCall;
  Fn.IsStrict := True;
  Result := TJSClassElement(Track(TJSClassElement.Create(L, C, Kind, KeyName,
    KeyExpr, IsStatic, Fn)));
end;

function TJSParser.ParseIfStatement: TJSNode;
var
  L, C: Integer;
  Test, Consequent, Alternate: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('if');
  ExpectPunct('(');
  Test := ParseExpression;
  ExpectPunct(')');
  Consequent := Self.ParseSubStatement;
  Alternate := nil;
  if AcceptKeyword('else') then
    Alternate := Self.ParseSubStatement;
  Result := Track(TJSIfStatement.Create(L, C, Test, Consequent, Alternate));
end;

function TJSParser.ParseDoWhileStatement: TJSNode;
var
  L, C: Integer;
  Body, Test: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('do');
  Body := Self.ParseSubStatement;
  ExpectKeyword('while');
  ExpectPunct('(');
  Test := ParseExpression;
  ExpectPunct(')');
  ExpectSemicolon;
  Result := Track(TJSDoWhileStatement.Create(L, C, Body, Test));
end;

function TJSParser.ParseWhileStatement: TJSNode;
var
  L, C: Integer;
  Test, Body: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('while');
  ExpectPunct('(');
  Test := ParseExpression;
  ExpectPunct(')');
  Body := Self.ParseSubStatement;
  Result := Track(TJSWhileStatement.Create(L, C, Test, Body));
end;

// for и for-in: при разборе init временно отключается 'in', чтобы
// 'var x in y' не был принят за бинарный оператор; затем проверяется for-in.
// EN: for and for-in: while parsing init 'in' is temporarily disabled so 'var x in y' is not parsed
// EN: as binary operator; then for-in is checked.
function TJSParser.ParseForStatement: TJSNode;
var
  L, C: Integer;
  Init, Test, Update, Body, Right: TJSNode;
  ForNode: TJSForInStatement;
  SaveIn, IsAwait: Boolean;
  I: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('for');
  IsAwait := (FCurrent.Kind = tkIdentifier) and (FCurrent.Text = 'await') and
    (not FCurrent.HasEscape);
  if IsAwait then
  begin
    if not (FInAsync or (FModuleGoal and (FFunctionDepth = 0) and
    (not FInAsyncParams) and (FInClassInitializerDepth = 0))) then
      Error('for await is only allowed in async functions and module top level');
    if FModuleGoal and (not FInAsync) and (FFunctionDepth = 0) then
      FHasTopLevelAwait := True;
    Advance;
  end;
  ExpectPunct('(');
  Init := nil;
  if IsPunct(';') then
  begin
    Advance;
  end
  else
  begin
    if IsAwaitUsingDeclarationStart then
    begin
      ValidateAwaitUsingContext;
      SaveIn := FInAllowed;
      FInAllowed := False;
      try
        Init := ParseUsingStatement(True, False);
      finally
        FInAllowed := SaveIn;
      end;
    end
    else if IsUsingDeclarationStart and
      not ((PeekToken.Text = 'of') and (PeekToken2.Kind = tkIdentifier) and
        (PeekToken2.Text = 'of')) then
    begin
      SaveIn := FInAllowed;
      FInAllowed := False;
      try
        Init := ParseUsingStatement(False, False);
      finally
        FInAllowed := SaveIn;
      end;
    end
    else if IsKeyword('var') or IsKeyword('let') or IsKeyword('const') then
    begin
      SaveIn := FInAllowed;
      FInAllowed := False;
      try
        if IsKeyword('let') then
          Init := ParseVariableStatement(False, dkLet, True)
        else if IsKeyword('const') then
          Init := ParseVariableStatement(False, dkConst, True)
        else
          Init := ParseVariableStatement(False);
      finally
        FInAllowed := SaveIn;
      end;
    end
    else
    begin
      SaveIn := FInAllowed;
      FInAllowed := False;
      try
        Init := ParseExpression;
      finally
        FInAllowed := SaveIn;
      end;
    end;
    if IsKeyword('in') then
    begin
      if IsAwait then
        Error('for await requires of');
      if (Init <> nil) and (Init.Kind = nkVarStatement) and
        TJSVariableStatement(Init).IsUsing then
        Error('using declaration is not allowed in for-in');
      Advance;
      if (Init <> nil) and (Init.Kind in [nkArrayLiteral, nkObjectLiteral]) then
        Init := ConvertToPattern(Init, True);
      if (Init <> nil) and (Init.Kind = nkVarStatement) then
        for I := 0 to TJSVariableStatement(Init).Declarations.Count - 1 do
          if TJSVariableDeclarator(TJSVariableStatement(Init).Declarations.NodeAt(I)).Init <> nil then
            Error('for-in declaration cannot have initializer');
      Right := ParseExpression;
      ExpectPunct(')');
      Body := Self.ParseSubStatement;
      Exit(Track(TJSForInStatement.Create(L, C, Init, Right, Body)));
    end;
    if (FCurrent.Kind = tkIdentifier) and (FCurrent.Text = 'of') and
      (not FCurrent.HasEscape) then
    begin
      Advance;
      if (Init <> nil) and (Init.Kind in [nkArrayLiteral, nkObjectLiteral]) then
        Init := ConvertToPattern(Init, True);
      if (Init <> nil) and (Init.Kind = nkVarStatement) then
      begin
        if TJSVariableStatement(Init).IsUsing and
          (TJSVariableStatement(Init).Declarations.Count <> 1) then
          Error('for-of using declaration must have one binding');
        for I := 0 to TJSVariableStatement(Init).Declarations.Count - 1 do
          if TJSVariableDeclarator(TJSVariableStatement(Init).Declarations.NodeAt(I)).Init <> nil then
            Error('for-of declaration cannot have initializer');
      end;
      Right := ParseExpression;
      ExpectPunct(')');
      Body := Self.ParseSubStatement;
      if (Init <> nil) and (Init.Kind = nkVarStatement) and
        TJSVariableStatement(Init).IsUsing then
      begin
        for I := 0 to TJSVariableStatement(Init).Declarations.Count - 1 do
          if HasVarDeclaredName(Body,
            TJSVariableDeclarator(TJSVariableStatement(Init).Declarations.NodeAt(I)).Name) then
            Error('for-of using binding conflicts with var in body');
      end;
      ForNode := TJSForInStatement(Track(TJSForInStatement.Create(L, C, Init,
        Right, Body, True)));
      ForNode.IsAwait := IsAwait;
      Exit(ForNode);
    end;
    if IsAwait then
      Error('for await requires of');
    if (Init <> nil) and (Init.Kind = nkVarStatement) and
      (TJSVariableStatement(Init).DeclarationKind = dkConst) then
      for I := 0 to TJSVariableStatement(Init).Declarations.Count - 1 do
        if TJSVariableDeclarator(TJSVariableStatement(Init).Declarations.NodeAt(I)).Init = nil then
          Error('const declaration requires initializer');
    ExpectPunct(';');
  end;
  Test := nil;
  if not IsPunct(';') then
    Test := ParseExpression;
  ExpectPunct(';');
  Update := nil;
  if not IsPunct(')') then
    Update := ParseExpression;
  ExpectPunct(')');
  Body := Self.ParseSubStatement;
  if (Init <> nil) and (Init.Kind = nkVarStatement) and
    TJSVariableStatement(Init).IsUsing then
    for I := 0 to TJSVariableStatement(Init).Declarations.Count - 1 do
      if HasVarDeclaredName(Body,
        TJSVariableDeclarator(TJSVariableStatement(Init).Declarations.NodeAt(I)).Name) then
        Error('for using binding conflicts with var in body');
  Result := Track(TJSForStatement.Create(L, C, Init, Test, Update, Body));
end;

function TJSParser.ParseContinueStatement: TJSNode;
var
  L, C: Integer;
  Name: UnicodeString;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('continue');
  Name := '';
  if (not FCurrent.NewlineBefore) and IsIdentifierToken then
    Name := ParseIdentifier;
  ExpectSemicolon;
  Result := Track(TJSContinueStatement.Create(L, C, Name));
end;

function TJSParser.ParseBreakStatement: TJSNode;
var
  L, C: Integer;
  Name: UnicodeString;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('break');
  Name := '';
  if (not FCurrent.NewlineBefore) and IsIdentifierToken then
    Name := ParseIdentifier;
  ExpectSemicolon;
  Result := Track(TJSBreakStatement.Create(L, C, Name));
end;

function TJSParser.ParseReturnStatement: TJSNode;
var
  L, C: Integer;
  Arg: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if FFunctionDepth = 0 then
    Error('return outside of function');
  ExpectKeyword('return');
  Arg := nil;
  if (not FCurrent.NewlineBefore) and (not IsPunct(';')) and
    (not IsPunct('}')) and (FCurrent.Kind <> tkEOF) then
    Arg := ParseExpression;
  ExpectSemicolon;
  Result := Track(TJSReturnStatement.Create(L, C, Arg));
end;

function TJSParser.ParseWithStatement: TJSNode;
var
  L, C: Integer;
  ObjExpr, Body: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if FStrictMode then
    Error('with is not allowed in strict mode');
  ExpectKeyword('with');
  ExpectPunct('(');
  ObjExpr := ParseExpression;
  ExpectPunct(')');
  Body := Self.ParseSubStatement;
  Result := Track(TJSWithStatement.Create(L, C, ObjExpr, Body));
end;

function TJSParser.ParseSwitchStatement: TJSNode;
var
  L, C: Integer;
  Disc: TJSNode;
  ResultNode: TJSSwitchStatement;
  CaseNode: TJSSwitchCase;
  Test: TJSNode;
  DefaultSeen, OuterSwitch, OuterList: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('switch');
  ExpectPunct('(');
  Disc := ParseExpression;
  ExpectPunct(')');
  ExpectPunct('{');
  ResultNode := TJSSwitchStatement(Track(TJSSwitchStatement.Create(L, C, Disc)));
  DefaultSeen := False;
  OuterSwitch := FInSwitchClause;
  FInSwitchClause := True;
  try
  while not IsPunct('}') do
  begin
    if IsKeyword('case') then
    begin
      Advance;
      Test := ParseExpression;
      ExpectPunct(':');
      CaseNode := TJSSwitchCase(Track(TJSSwitchCase.Create(L, C, Test)));
    end
    else if IsKeyword('default') then
    begin
      if DefaultSeen then
        Error('duplicate default clause');
      DefaultSeen := True;
      Advance;
      ExpectPunct(':');
      CaseNode := TJSSwitchCase(Track(TJSSwitchCase.Create(L, C, nil)));
    end
    else
      Error('expected case or default');
    while not (IsKeyword('case') or IsKeyword('default') or IsPunct('}')) do
    begin
      OuterList := FInStatementListItem;
      FInStatementListItem := True;
      try
        CaseNode.Statements.AddNode(Self.ParseStatement);
      finally
        FInStatementListItem := OuterList;
      end;
    end;
    ResultNode.Cases.AddNode(CaseNode);
  end;
  finally
    FInSwitchClause := OuterSwitch;
  end;
  ExpectPunct('}');
  Result := ResultNode;
end;

function TJSParser.ParseThrowStatement: TJSNode;
var
  L, C: Integer;
  Arg: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('throw');
  if FCurrent.NewlineBefore then
    Error('line terminator is not allowed after throw');
  Arg := ParseExpression;
  ExpectSemicolon;
  Result := Track(TJSThrowStatement.Create(L, C, Arg));
end;

// try/catch/finally: нужен хотя бы один из catch/finally; catch-параметр
// проверяется как binding (strict).
// EN: try/catch/finally: at least one of catch/finally is required; catch parameter is checked as
// EN: binding (strict).
function TJSParser.ParseTryStatement: TJSNode;
var
  L, C: Integer;
  Block, CatchBlock, FinallyBlock, CatchTarget: TJSNode;
  ParamName: UnicodeString;
  PL, PC: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('try');
  Block := ParseBlockStatement;
  CatchBlock := nil;
  FinallyBlock := nil;
  ParamName := '';
  CatchTarget := nil;
  if IsKeyword('catch') then
  begin
    Advance;
    // ES2019: catch binding необязателен: `catch {}`.
    // EN: ES2019: the catch binding is optional: `catch {}`.
    if IsPunct('(') then
    begin
      Advance;
      PL := FCurrent.Line;
      PC := FCurrent.Column;
      if IsPunct('[') or IsPunct('{') then
        CatchTarget := ParseBindingPattern
      else
      begin
        ParamName := ParseIdentifier;
        CheckStrictBindingName(ParamName, PL, PC);
      end;
      ExpectPunct(')');
    end;
    CatchBlock := ParseBlockStatement;
    if (CatchBlock <> nil) and ((ParamName <> '') or (CatchTarget <> nil)) then
      ValidateUsingCatchParam(CatchBlock, ParamName, CatchTarget);
  end;
  if IsKeyword('finally') then
  begin
    Advance;
    FinallyBlock := ParseBlockStatement;
  end;
  if (CatchBlock = nil) and (FinallyBlock = nil) then
    Error('try requires catch or finally');
  Result := TJSTryStatement(Track(TJSTryStatement.Create(L, C, Block)));
  TJSTryStatement(Result).CatchParam := ParamName;
  TJSTryStatement(Result).CatchTarget := CatchTarget;
  TJSTryStatement(Result).CatchBlock := CatchBlock;
  TJSTryStatement(Result).FinallyBlock := FinallyBlock;
end;

function TJSParser.ParseDebuggerStatement: TJSNode;
begin
  Result := Track(TJSDebuggerStatement.Create(FCurrent.Line, FCurrent.Column));
  ExpectKeyword('debugger');
  ExpectSemicolon;
end;

function TJSParser.ParseLabeledStatement: TJSNode;
var
  L, C: Integer;
  Name: UnicodeString;
  Body: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  Name := ParseIdentifier;
  ExpectPunct(':');
  Body := Self.ParseSubStatement;
  Result := Track(TJSLabeledStatement.Create(L, C, Name, Body));
end;

function TJSParser.ParseExpression: TJSNode;
var
  First: TJSNode;
  Seq: TJSSequenceExpression;
  L, C: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  First := ParseAssignmentExpression;
  if not IsPunct(',') then
    Exit(First);
  Seq := TJSSequenceExpression(Track(TJSSequenceExpression.Create(L, C)));
  Seq.Expressions.AddNode(First);
  while AcceptPunct(',') do
    Seq.Expressions.AddNode(ParseAssignmentExpression);
  Result := Seq;
end;

function TJSParser.IsAssignmentOperator(const AText: UnicodeString): Boolean;
begin
  Result := (AText = '=') or (AText = '+=') or (AText = '-=') or
    (AText = '*=') or (AText = '/=') or (AText = '%=') or (AText = '**=') or
    (AText = '<<=') or
    (AText = '>>=') or (AText = '>>>=') or (AText = '&=') or (AText = '|=') or
    (AText = '^=') or (AText = '&&=') or (AText = '||=') or (AText = '??=');
end;

// Цель присваивания — identifier или member expression; в strict нельзя
// присваивать eval/arguments.
// EN: Assignment target is identifier or member expression; in strict mode assigning to
// EN: eval/arguments is forbidden.
procedure TJSParser.CheckAssignmentTarget(ATarget: TJSNode);
begin
  if not (ATarget.Kind in [nkIdentifier, nkMember, nkArrayLiteral,
    nkObjectLiteral]) then
    ErrorAt('invalid assignment target', ATarget.Line, ATarget.Column);
  // Optional chain нельзя использовать как цель присваивания/update,
  // включая парентезированную форму `(a?.b) = ...`.
  // EN: An optional chain cannot be an assignment/update target, including
  // the parenthesized form `(a?.b) = ...`.
  if JSHasOptionalChain(ATarget) then
    ErrorAt('invalid assignment target', ATarget.Line, ATarget.Column);
  if FStrictMode and (ATarget.Kind = nkIdentifier) then
  begin
    if (TJSIdentifier(ATarget).Name = 'eval') or
      (TJSIdentifier(ATarget).Name = 'arguments') then
      ErrorAt('invalid assignment target in strict mode', ATarget.Line,
        ATarget.Column);
  end;
end;

// Преобразует expression-форму параметров `(a,b)` / `a` в список identifier.
// EN: Converts expression-form params `(a,b)` / `a` into identifier list.
procedure TJSParser.ArrowParamsFromExpression(AExpr: TJSNode;
  AParams: TJSNodeList);
var
  I: Integer;
  E: TJSNode;
  RestSeen: Boolean;
begin
  if AExpr = nil then
    Exit;
  if AExpr.Kind = nkSequence then
  begin
    if not AExpr.Parenthesized then
      ErrorAt('invalid arrow parameter list', AExpr.Line, AExpr.Column);
    RestSeen := False;
    for I := 0 to TJSSequenceExpression(AExpr).Expressions.Count - 1 do
    begin
      E := TJSSequenceExpression(AExpr).Expressions.NodeAt(I);
      if E.Kind = nkSpread then
      begin
        TJSSpreadExpression(E).Argument := ConvertToPattern(
          TJSSpreadExpression(E).Argument, False);
        AParams.AddNode(E);
        RestSeen := True;
        if I <> TJSSequenceExpression(AExpr).Expressions.Count - 1 then
          ErrorAt('rest parameter must be last', E.Line, E.Column);
      end
      else
      begin
        if RestSeen then
          ErrorAt('rest parameter must be last', E.Line, E.Column);
        AParams.AddNode(ConvertToPattern(E, False));
      end;
    end;
    Exit;
  end;
  E := ConvertToPattern(AExpr, False);
  AParams.AddNode(E);
end;

// Преобразует аргументы вызова `async(...)` в список параметров
// async-стрелки. Обычный вызов без `=>` остаётся CallExpression.
// EN: Converts `async(...)` call arguments into async-arrow parameters. A
// normal call without `=>` remains a CallExpression.
function TJSParser.AsyncCallToParams(ACall: TJSCallExpression): TJSNodeList;
var
  I: Integer;
  E: TJSNode;
  RestSeen: Boolean;
begin
  Result := TJSNodeList.Create;
  try
    RestSeen := False;
    if ACall.TrailingComma and (ACall.Arguments.Count > 0) and
      (ACall.Arguments.NodeAt(ACall.Arguments.Count - 1).Kind = nkSpread) then
      ErrorAt('rest parameter must be last',
        ACall.Arguments.NodeAt(ACall.Arguments.Count - 1).Line,
        ACall.Arguments.NodeAt(ACall.Arguments.Count - 1).Column);
    for I := 0 to ACall.Arguments.Count - 1 do
    begin
      E := ACall.Arguments.NodeAt(I);
      if E.Kind = nkSpread then
      begin
        if TJSSpreadExpression(E).Argument.Kind = nkAssignment then
          ErrorAt('rest parameter cannot have a default', E.Line, E.Column);
        TJSSpreadExpression(E).Argument := ConvertToPattern(
          TJSSpreadExpression(E).Argument, False);
        Result.AddNode(E);
        RestSeen := True;
        if I <> ACall.Arguments.Count - 1 then
          ErrorAt('rest parameter must be last', E.Line, E.Column);
      end
      else
      begin
        if RestSeen then
          ErrorAt('rest parameter must be last', E.Line, E.Column);
        Result.AddNode(ConvertToPattern(E, False));
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

// Текущий токен — `=>`. AParams переходит во владение FunctionNode.
// EN: Current token is `=>`. AParams ownership is transferred to FunctionNode.
function TJSParser.ParseArrowBody(AParams: TJSNodeList; ALine,
  AColumn: Integer; AIsAsync: Boolean): TJSFunctionNode;
var
  Fn: TJSFunctionNode;
  Body: TJSBlockStatement;
  Ret: TJSReturnStatement;
  Expr: TJSNode;
  OuterGenerator, OuterAsync, OuterAsyncParams: Boolean;
  OuterClassInit: Integer;
begin
  ExpectPunct('=>');
  Fn := TJSFunctionNode(Track(TJSFunctionNode.Create(ALine, AColumn, '', False)));
  Fn.Params.Free;
  Fn.Params := AParams;
  Fn.IsArrow := True;
  Fn.IsAsync := AIsAsync;
  if IsPunct('{') then
    ParseFunctionBody(Fn)
  else
  begin
    OuterGenerator := FInGenerator;
    OuterAsync := FInAsync;
    OuterAsyncParams := FInAsyncParams;
    OuterClassInit := FInClassInitializerDepth;
    FInGenerator := False;
    FInAsync := AIsAsync;
    FInAsyncParams := False;
    FInClassInitializerDepth := 0;
    try
      Expr := ParseAssignmentExpression;
    finally
      FInGenerator := OuterGenerator;
      FInAsync := OuterAsync;
      FInAsyncParams := OuterAsyncParams;
      FInClassInitializerDepth := OuterClassInit;
    end;
    Body := TJSBlockStatement(Track(TJSBlockStatement.Create(ALine, AColumn)));
    Ret := TJSReturnStatement(Track(TJSReturnStatement.Create(Expr.Line,
      Expr.Column, Expr)));
    Body.Body.AddNode(Ret);
    Fn.Body := Body;
    Fn.IsStrict := FStrictMode;
  end;
  if Fn.IsAsync then
  begin
    ValidateAsyncParams(Fn);
    ValidateAsyncFunctionEarly(Fn);
  end;
  Result := Fn;
end;

// YieldExpression: `yield`, `yield expr`, `yield* expr`. Перевод строки
// после yield завершает выражение; между yield и * перевод строки запрещён.
// EN: YieldExpression: `yield`, `yield expr`, `yield* expr`. A line break
// after yield ends the expression; a line break between yield and * is
// forbidden.
function TJSParser.ParseYieldExpression: TJSNode;
var
  L, C: Integer;
  Arg: TJSNode;
  Delegate: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('yield');
  Delegate := False;
  Arg := nil;
  if not FCurrent.NewlineBefore then
  begin
    if IsPunct('*') then
    begin
      Delegate := True;
      Advance;
      Arg := ParseAssignmentExpression;
    end
    else if not ((FCurrent.Kind = tkEOF) or
      (IsPunct(';') or IsPunct(')') or IsPunct(']') or IsPunct('}') or
       IsPunct(',') or IsPunct(':') or IsPunct('?') or IsPunct('=>'))) then
      Arg := ParseAssignmentExpression;
  end;
  Result := Track(TJSYieldExpression.Create(L, C, Arg, Delegate));
end;

function TJSParser.ParseAssignmentExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
  Op: UnicodeString;
  Params: TJSNodeList;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if IsAsyncArrowSingleParamStart then
  begin
    Advance;
    Params := TJSNodeList.Create;
    Params.AddNode(Track(TJSIdentifier.Create(FCurrent.Line, FCurrent.Column,
      ParseIdentifier)));
    Exit(ParseArrowBody(Params, L, C, True));
  end;
  if FInGenerator and IsKeyword('yield') then
    Exit(ParseYieldExpression);
  if IsPunct('...') then
  begin
    Advance;
    // После `...` допустим только binding pattern; conditional-expression
    // достаточно для identifier/array/object без default.
    // EN: After `...` only binding pattern is allowed; conditional-expression is enough for
    // EN: identifier/array/object without default.
    Exit(Track(TJSSpreadExpression.Create(L, C,
      ParseConditionalExpression)));
  end;
  Left := ParseConditionalExpression;
  if IsPunct('=>') then
  begin
    if FCurrent.NewlineBefore then
      Error('line terminator is not allowed before =>');
    if (Left.Kind = nkCall) and
      (not TJSCallExpression(Left).ParenNewline) and
      (TJSCallExpression(Left).Callee.Kind = nkIdentifier) and
      (TJSIdentifier(TJSCallExpression(Left).Callee).Name = 'async') and
      (not TJSIdentifier(TJSCallExpression(Left).Callee).HasEscape) then
    begin
      Params := AsyncCallToParams(TJSCallExpression(Left));
      try
        Exit(ParseArrowBody(Params, L, C, True));
      except
        Params.Free;
        raise;
      end;
    end;
    Params := TJSNodeList.Create;
    try
      ArrowParamsFromExpression(Left, Params);
      Exit(ParseArrowBody(Params, L, C));
    except
      Params.Free;
      raise;
    end;
  end;
  if (FCurrent.Kind = tkPunctuator) and IsAssignmentOperator(FCurrent.Text) then
  begin
    Op := FCurrent.Text;
    if (Op = '=') and (Left.Kind in [nkArrayLiteral, nkObjectLiteral]) then
      Left := ConvertToPattern(Left, True);
    CheckAssignmentTarget(Left);
    Advance;
    Right := Self.ParseAssignmentExpression;
    Exit(Track(TJSAssignmentExpression.Create(L, C, Op, Left, Right)));
  end;
  Result := Left;
end;

function TJSParser.ParseConditionalExpression: TJSNode;
var
  L, C: Integer;
  Test, Consequent, Alternate: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  Test := ParseShortCircuitExpression;
  if not AcceptPunct('?') then
    Exit(Test);
  Consequent := ParseAssignmentExpression;
  ExpectPunct(':');
  Alternate := ParseAssignmentExpression;
  Result := Track(TJSConditionalExpression.Create(L, C, Test, Consequent,
    Alternate));
end;

// ES2020: `??` живёт над `||`/`&&`, но смешивать их без скобок запрещено.
// EN: ES2020: `??` sits above `||`/`&&`, but mixing them without parentheses
// is a SyntaxError.
function TJSParser.ParseShortCircuitExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;

  function IsForbiddenMix(N: TJSNode): Boolean;
  begin
    Result := (N <> nil) and (N.Kind = nkLogical) and
      (not N.Parenthesized) and
      (TJSLogicalExpression(N).Op <> '??');
  end;

begin
  Left := ParseLogicalOrExpression;
  while IsPunct('??') do
  begin
    if IsForbiddenMix(Left) then
      Error('cannot mix ?? with || or && without parentheses');
    L := FCurrent.Line;
    C := FCurrent.Column;
    Advance;
    Right := ParseLogicalOrExpression;
    if IsForbiddenMix(Right) then
      Error('cannot mix ?? with || or && without parentheses');
    Left := Track(TJSLogicalExpression.Create(L, C, '??', Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseLogicalOrExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
begin
  Left := ParseLogicalAndExpression;
  while IsPunct('||') do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Advance;
    Right := ParseLogicalAndExpression;
    Left := Track(TJSLogicalExpression.Create(L, C, '||', Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseLogicalAndExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
begin
  Left := ParseBitwiseOrExpression;
  while IsPunct('&&') do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Advance;
    Right := ParseBitwiseOrExpression;
    Left := Track(TJSLogicalExpression.Create(L, C, '&&', Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseBitwiseOrExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
begin
  Left := ParseBitwiseXorExpression;
  while IsPunct('|') do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Advance;
    Right := ParseBitwiseXorExpression;
    Left := Track(TJSBinaryExpression.Create(L, C, '|', Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseBitwiseXorExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
begin
  Left := ParseBitwiseAndExpression;
  while IsPunct('^') do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Advance;
    Right := ParseBitwiseAndExpression;
    Left := Track(TJSBinaryExpression.Create(L, C, '^', Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseBitwiseAndExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
begin
  Left := ParseEqualityExpression;
  while IsPunct('&') do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Advance;
    Right := ParseEqualityExpression;
    Left := Track(TJSBinaryExpression.Create(L, C, '&', Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseEqualityExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
  Op: UnicodeString;
begin
  Left := ParseRelationalExpression;
  while (FCurrent.Kind = tkPunctuator) and
    ((FCurrent.Text = '==') or (FCurrent.Text = '!=') or
     (FCurrent.Text = '===') or (FCurrent.Text = '!==')) do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Op := FCurrent.Text;
    Advance;
    Right := ParseRelationalExpression;
    Left := Track(TJSBinaryExpression.Create(L, C, Op, Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseRelationalExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
  Op: UnicodeString;
begin
  Left := ParseShiftExpression;
  while True do
  begin
    Op := '';
    if (FCurrent.Kind = tkPunctuator) and
      ((FCurrent.Text = '<') or (FCurrent.Text = '>') or
       (FCurrent.Text = '<=') or (FCurrent.Text = '>=')) then
      Op := FCurrent.Text
    else if IsKeyword('instanceof') then
      Op := 'instanceof'
    else if IsKeyword('in') and FInAllowed then
      Op := 'in';
    if Op = '' then
      Break;
    L := FCurrent.Line;
    C := FCurrent.Column;
    Advance;
    Right := ParseShiftExpression;
    if (Op = 'in') and (Left.Kind = nkIdentifier) and
      (Length(TJSIdentifier(Left).Name) > 0) and
      (TJSIdentifier(Left).Name[1] = '#') then
      Left := Track(TJSPrivateInExpression.Create(L, C,
        TJSIdentifier(Left).Name, Right))
    else
      Left := Track(TJSBinaryExpression.Create(L, C, Op, Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseShiftExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
  Op: UnicodeString;
begin
  Left := ParseAdditiveExpression;
  while (FCurrent.Kind = tkPunctuator) and
    ((FCurrent.Text = '<<') or (FCurrent.Text = '>>') or
     (FCurrent.Text = '>>>')) do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Op := FCurrent.Text;
    Advance;
    Right := ParseAdditiveExpression;
    Left := Track(TJSBinaryExpression.Create(L, C, Op, Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseAdditiveExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
  Op: UnicodeString;
begin
  Left := ParseMultiplicativeExpression;
  while (FCurrent.Kind = tkPunctuator) and
    ((FCurrent.Text = '+') or (FCurrent.Text = '-')) do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Op := FCurrent.Text;
    Advance;
    Right := ParseMultiplicativeExpression;
    Left := Track(TJSBinaryExpression.Create(L, C, Op, Left, Right));
  end;
  Result := Left;
end;

function TJSParser.ParseMultiplicativeExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
  Op: UnicodeString;
begin
  Left := ParseExponentiationExpression;
  while (FCurrent.Kind = tkPunctuator) and
    ((FCurrent.Text = '*') or (FCurrent.Text = '/') or
     (FCurrent.Text = '%')) do
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Op := FCurrent.Text;
    Advance;
    Right := ParseExponentiationExpression;
    Left := Track(TJSBinaryExpression.Create(L, C, Op, Left, Right));
  end;
  Result := Left;
end;

// ES2016 `**` право-ассоциативен и связывает сильнее умножения. Унарный
// оператор слева (`-2 ** 2`) по спецификации является SyntaxError; справа
// (`2 ** -2`) допустим.
// EN: ES2016 `**` is right-associative and binds tighter than multiplication.
// EN: A unary operator on the left (`-2 ** 2`) is a SyntaxError per spec;
// EN: on the right (`2 ** -2`) it is allowed.
function TJSParser.ParseExponentiationExpression: TJSNode;
var
  L, C: Integer;
  Left, Right: TJSNode;
  U: TJSUnaryExpression;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  Left := ParseUnaryExpression;
  if (FCurrent.Kind = tkPunctuator) and (FCurrent.Text = '**') then
  begin
    if ((Left is TJSUnaryExpression) or (Left.Kind = nkAwait)) and
      (not Left.Parenthesized) then
    begin
      if Left is TJSUnaryExpression then
      begin
        U := TJSUnaryExpression(Left);
        if (U.Op = '+') or (U.Op = '-') or (U.Op = '~') or (U.Op = '!') or
          (U.Op = 'delete') or (U.Op = 'void') or (U.Op = 'typeof') then
          ErrorAt('unary operator is not allowed on the left of **', L, C);
      end
      else
        ErrorAt('await is not allowed on the left of **', L, C);
    end;
    Advance;
    Right := Self.ParseExponentiationExpression;
    Result := Track(TJSBinaryExpression.Create(L, C, '**', Left, Right));
  end
  else
    Result := Left;
end;

function TJSParser.ParseUnaryExpression: TJSNode;
var
  L, C: Integer;
  Op: UnicodeString;
  Arg: TJSNode;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if FInAsync and (FCurrent.Kind = tkIdentifier) and
    (FCurrent.Text = 'await') and (not FCurrent.HasEscape) then
  begin
    Advance;
    Arg := Self.ParseUnaryExpression;
    Exit(Track(TJSAwaitExpression.Create(L, C, Arg)));
  end;
  if FModuleGoal and (not FInAsync) and (not FInAsyncParams) and
    (FCurrent.Kind = tkIdentifier) and (FCurrent.Text = 'await') and
    (not FCurrent.HasEscape) then
  begin
    if (FFunctionDepth = 0) and (FInClassInitializerDepth = 0) then
    begin
      FHasTopLevelAwait := True;
      Advance;
      Arg := Self.ParseUnaryExpression;
      Exit(Track(TJSAwaitExpression.Create(L, C, Arg)));
    end;
    Error('await is only valid at module top level or inside async functions');
  end;
  if (FCurrent.Kind = tkPunctuator) and
    ((FCurrent.Text = '+') or (FCurrent.Text = '-') or
     (FCurrent.Text = '~') or (FCurrent.Text = '!') or
     (FCurrent.Text = '++') or (FCurrent.Text = '--')) then
  begin
    Op := FCurrent.Text;
    Advance;
    Arg := Self.ParseUnaryExpression;
    if (Op = '++') or (Op = '--') then
    begin
      CheckAssignmentTarget(Arg);
      Exit(Track(TJSUpdateExpression.Create(L, C, Op, Arg, True)));
    end;
    Exit(Track(TJSUnaryExpression.Create(L, C, Op, Arg)));
  end;
  if (FCurrent.Kind = tkKeyword) and
    ((FCurrent.Text = 'delete') or (FCurrent.Text = 'void') or
     (FCurrent.Text = 'typeof')) then
  begin
    Op := FCurrent.Text;
    Advance;
    Arg := Self.ParseUnaryExpression;
    if (Op = 'delete') and FStrictMode and (Arg.Kind = nkIdentifier) then
      ErrorAt('delete of an unqualified identifier in strict mode', L, C);
    Exit(Track(TJSUnaryExpression.Create(L, C, Op, Arg)));
  end;
  Result := ParsePostfixExpression;
end;

function TJSParser.ParsePostfixExpression: TJSNode;
var
  Expr: TJSNode;
  Op: UnicodeString;
  L, C: Integer;
begin
  Expr := ParseLeftHandSideExpression;
  if (not FCurrent.NewlineBefore) and (FCurrent.Kind = tkPunctuator) and
    ((FCurrent.Text = '++') or (FCurrent.Text = '--')) then
  begin
    L := FCurrent.Line;
    C := FCurrent.Column;
    Op := FCurrent.Text;
    CheckAssignmentTarget(Expr);
    Advance;
    Exit(Track(TJSUpdateExpression.Create(L, C, Op, Expr, False)));
  end;
  Result := Expr;
end;

function TJSParser.ParseLeftHandSideExpression: TJSNode;
var
  Expr: TJSNode;
  Prop: TJSNode;
  Args: TJSNodeList;
  Name: UnicodeString;
  L, C: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if IsKeyword('new') then
    Expr := Self.ParseNewExpression
  else
    Expr := Self.ParsePrimaryExpression;
  while True do
  begin
    if IsPunct('?.') then
    begin
      if Expr.Kind = nkSuper then
        Error('optional chain on super is not allowed');
      L := FCurrent.Line;
      C := FCurrent.Column;
      Advance;
      if IsPunct('[') then
      begin
        Advance;
        Prop := ParseExpression;
        ExpectPunct(']');
        Expr := Track(TJSMemberExpression.Create(L, C, Expr, Prop, True));
        TJSMemberExpression(Expr).Optional := True;
      end
      else if IsPunct('(') then
      begin
        Args := ParseArguments;
        Expr := TJSCallExpression(Track(
          TJSCallExpression.Create(L, C, Expr)));
        TJSCallExpression(Expr).Arguments := Args;
        TJSCallExpression(Expr).Optional := True;
      end
      else if FCurrent.Kind in [tkTemplateHead, tkNoSubTemplate] then
        Error('tagged template on optional chain is not allowed')
      else
      begin
        Name := ParseIdentifierName;
        Prop := Track(TJSIdentifier.Create(L, C, Name));
        Expr := Track(TJSMemberExpression.Create(L, C, Expr, Prop, False));
        TJSMemberExpression(Expr).Optional := True;
      end;
    end
    else if IsPunct('.') then
    begin
      L := FCurrent.Line;
      C := FCurrent.Column;
      Advance;
      Name := ParseIdentifierName;
      Prop := Track(TJSIdentifier.Create(L, C, Name));
      Expr := Track(TJSMemberExpression.Create(L, C, Expr, Prop, False));
    end
    else if IsPunct('[') then
    begin
      L := FCurrent.Line;
      C := FCurrent.Column;
      Advance;
      Prop := ParseExpression;
      ExpectPunct(']');
      Expr := Track(TJSMemberExpression.Create(L, C, Expr, Prop, True));
    end
    else if IsPunct('(') then
    begin
      L := FCurrent.Line;
      C := FCurrent.Column;
      Expr := TJSCallExpression(Track(TJSCallExpression.Create(L, C, Expr)));
      TJSCallExpression(Expr).ParenNewline := FCurrent.NewlineBefore;
      Args := ParseArguments;
      TJSCallExpression(Expr).Arguments := Args;
      TJSCallExpression(Expr).TrailingComma := FArgumentsTrailingComma;
    end
    else if FCurrent.Kind in [tkTemplateHead, tkNoSubTemplate] then
    begin
      if (not Expr.Parenthesized) and JSHasOptionalChain(Expr) then
        Error('tagged template on optional chain is not allowed');
      Expr := Self.ParseTemplateLiteral(Expr);
    end
    else
      Break;
  end;
  Result := Expr;
end;

function TJSParser.ParseNewExpression: TJSNode;
var
  L, C: Integer;
  Callee: TJSNode;
  Args: TJSNodeList;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectKeyword('new');
  if IsPunct('.') then
  begin
    Advance;
    if ParseIdentifierName <> 'target' then
      Error('expected target after new.');
    Exit(Track(TJSNewTargetExpression.Create(L, C)));
  end;
  Callee := Self.ParseMemberExpression;
  // `new a?.b()` запрещён; `new (a?.b)()` допустим.
  // EN: `new a?.b()` is forbidden; `new (a?.b)()` is allowed.
  if (not Callee.Parenthesized) and JSHasOptionalChain(Callee) then
    Error('optional chain is not allowed in a new callee');
  // ImportCall/MetaProperty не являются MemberExpression.
  // EN: ImportCall/MetaProperty are not MemberExpressions.
  if (not Callee.Parenthesized) and
    ((Callee.Kind = nkImportExpression) or (Callee.Kind = nkImportMeta)) then
    Error('import expression is not allowed in a new callee');
  if IsPunct('(') then
    Args := ParseArguments
  else
    Args := TJSNodeList.Create;
  Result := TJSNewExpression(Track(TJSNewExpression.Create(L, C, Callee)));
  TJSNewExpression(Result).Arguments := Args;
end;

function TJSParser.ParseMemberExpression: TJSNode;
var
  Expr: TJSNode;
  Prop: TJSNode;
  Name: UnicodeString;
  L, C: Integer;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  if IsKeyword('new') then
    Expr := Self.ParseNewExpression
  else
    Expr := Self.ParsePrimaryExpression;
  while True do
  begin
    if IsPunct('?.') then
    begin
      if Expr.Kind = nkSuper then
        Error('optional chain on super is not allowed');
      L := FCurrent.Line;
      C := FCurrent.Column;
      Advance;
      if IsPunct('[') then
      begin
        Advance;
        Prop := ParseExpression;
        ExpectPunct(']');
        Expr := Track(TJSMemberExpression.Create(L, C, Expr, Prop, True));
        TJSMemberExpression(Expr).Optional := True;
      end
      else if IsPunct('(') then
        Error('optional call is not allowed in a member expression')
      else
      begin
        Name := ParseIdentifierName;
        Prop := Track(TJSIdentifier.Create(L, C, Name));
        Expr := Track(TJSMemberExpression.Create(L, C, Expr, Prop, False));
        TJSMemberExpression(Expr).Optional := True;
      end;
    end
    else if IsPunct('.') then
    begin
      L := FCurrent.Line;
      C := FCurrent.Column;
      Advance;
      Name := ParseIdentifierName;
      Prop := Track(TJSIdentifier.Create(L, C, Name));
      Expr := Track(TJSMemberExpression.Create(L, C, Expr, Prop, False));
    end
    else if IsPunct('[') then
    begin
      L := FCurrent.Line;
      C := FCurrent.Column;
      Advance;
      Prop := ParseExpression;
      ExpectPunct(']');
      Expr := Track(TJSMemberExpression.Create(L, C, Expr, Prop, True));
    end
    else
      Break;
  end;
  Result := Expr;
end;

// Первичные выражения и литералы. Если текущий токен '/' был распознан как
// деление, но стоит в позиции выражения, он перечитывается как regexp через
// RescanRegExp; FNext при этом сбрасывается.
// EN: Primary expressions and literals. If current '/' token was recognized as division but stands in
// EN: expression position, it is rescanned as regexp via RescanRegExp; FNext is reset.
function TJSParser.ParsePrimaryExpression: TJSNode;
var
  L, C: Integer;
  Expr: TJSNode;
  Lit: TJSLiteral;
  NewToken: TToken;
  Name: UnicodeString;
  Options: TJSNode;
  OuterIn: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  Result := nil;
  if (FCurrent.Kind = tkPunctuator) and
    ((FCurrent.Text = '/') or (FCurrent.Text = '/=')) then
  begin
    if FNext <> nil then
    begin
      FNext.Free;
      FNext := nil;
    end;
    if FNext2 <> nil then
    begin
      FNext2.Free;
      FNext2 := nil;
    end;
    NewToken := FLexer.RescanRegExp(FCurrent);
    FCurrent.Free;
    FCurrent := NewToken;
  end;
  case FCurrent.Kind of
    tkNumber:
      begin
        if FCurrent.IsBigInt then
        begin
          Lit := TJSLiteral(Track(TJSLiteral.Create(L, C, lkBigInt)));
          try
            Lit.StringValue := JSBigIntParseString(FCurrent.Text);
          except
            on E: EJSBigIntError do
              ErrorAt(E.Message, L, C);
          end;
          Advance;
          Exit(Lit);
        end;
        Lit := TJSLiteral(Track(TJSLiteral.Create(L, C, lkNumber)));
        Lit.NumberValue := FCurrent.NumberValue;
        Lit.IsLegacyOctal := FCurrent.IsLegacyOctal;
        if FStrictMode and Lit.IsLegacyOctal then
          ErrorAt('octal literal in strict mode', L, C);
        Advance;
        Exit(Lit);
      end;
    tkString:
      begin
        Lit := TJSLiteral(Track(TJSLiteral.Create(L, C, lkString)));
        Lit.StringValue := FCurrent.StringValue;
        Lit.HasEscape := FCurrent.HasEscape;
        Lit.HasOctalEscape := FCurrent.HasOctalEscape;
        if FStrictMode and Lit.HasOctalEscape then
          ErrorAt('octal escape in strict mode', L, C);
        Advance;
        Exit(Lit);
      end;
    tkTemplateHead, tkNoSubTemplate:
      begin
        Result := Self.ParseTemplateLiteral(nil);
        Exit;
      end;
    tkRegExp:
      begin
        Lit := TJSLiteral(Track(TJSLiteral.Create(L, C, lkRegExp)));
        Lit.RegExpPattern := FCurrent.RegExpPattern;
        Lit.RegExpFlags := FCurrent.RegExpFlags;
        Advance;
        Exit(Lit);
      end;
    tkIdentifier:
      begin
        if (FCurrent.Text = 'async') and (not FCurrent.HasEscape) and
          (PeekToken.Kind = tkKeyword) and (PeekToken.Text = 'function') and
          (not PeekToken.NewlineBefore) then
        begin
          Advance;
          Exit(ParseFunction(False, True));
        end;
        Name := ParseIdentifier;
        Result := Track(TJSIdentifier.Create(L, C, Name));
        TJSIdentifier(Result).HasEscape := FLastIdentifierEscaped;
        Exit;
      end;
    tkKeyword:
      begin
        if FCurrent.Text = 'import' then
        begin
          Advance;
          if IsPunct('.') then
          begin
            Advance;
            if ParseIdentifierName <> 'meta' then
              Error('expected meta after import.');
            if not FModuleGoal then
              ErrorAt('import.meta is only valid in modules', L, C);
            Exit(Track(TJSImportMetaExpression.Create(L, C)));
          end;
          if IsPunct('(') then
          begin
            Advance;
            // MOD-4 принимает один expression-аргумент; options добавятся в
            // MOD-5 вместе с import attributes.
            // EN: MOD-4 accepts one expression argument; options arrive in
            // EN: MOD-5 together with import attributes.
            Expr := ParseAssignmentExpression;
            Options := nil;
            if AcceptPunct(',') and (not IsPunct(')')) then
              Options := ParseAssignmentExpression;
            ExpectPunct(')');
            Exit(Track(TJSImportExpression.Create(L, C, Expr, Options)));
          end;
          Error('unexpected import');
        end;
        if FCurrent.Text = 'this' then
        begin
          Advance;
          Exit(Track(TJSThisExpression.Create(L, C)));
        end;
        if FCurrent.Text = 'super' then
        begin
          Advance;
          if IsPunct('(') then
          begin
            if not FAllowSuperCall then
              ErrorAt('super() is not allowed in this context', L, C);
          end
          else if not FAllowSuperProperty then
            ErrorAt('super property is not allowed in this context', L, C);
          Exit(Track(TJSSuperExpression.Create(L, C)));
        end;
        if FCurrent.Text = 'true' then
        begin
          Lit := TJSLiteral(Track(TJSLiteral.Create(L, C, lkBoolean)));
          Lit.BoolValue := True;
          Advance;
          Exit(Lit);
        end;
        if FCurrent.Text = 'false' then
        begin
          Lit := TJSLiteral(Track(TJSLiteral.Create(L, C, lkBoolean)));
          Lit.BoolValue := False;
          Advance;
          Exit(Lit);
        end;
        if FCurrent.Text = 'null' then
        begin
          Advance;
          Exit(Track(TJSLiteral.Create(L, C, lkNull)));
        end;
        if FCurrent.Text = 'function' then
          Exit(ParseFunction(False));
        if FCurrent.Text = 'class' then
          Exit(ParseClass(False));
        if FInGeneratorParams and (FCurrent.Text = 'yield') then
          Error('yield is not allowed in generator parameters');
        if (not FStrictMode) and IsStrictReservedWord(FCurrent.Text) then
        begin
          Name := ParseIdentifier;
          Exit(Track(TJSIdentifier.Create(L, C, Name)));
        end;
        Error('unexpected keyword');
      end;
    tkPunctuator:
      begin
        if FCurrent.Text = '(' then
        begin
          Advance;
          if IsPunct(')') then
          begin
            if (PeekToken.Kind = tkPunctuator) and (PeekToken.Text = '=>') then
            begin
              Advance;
              Exit(ParseArrowBody(TJSNodeList.Create, L, C));
            end;
            Error('unexpected token');
          end;
          OuterIn := FInAllowed;
          FInAllowed := True;
          try
            Expr := ParseExpression;
          finally
            FInAllowed := OuterIn;
          end;
          ExpectPunct(')');
          Expr.Parenthesized := True;
          Exit(Expr);
        end;
        if FCurrent.Text = '[' then
          Exit(ParseArrayLiteral);
        if FCurrent.Text = '{' then
          Exit(ParseObjectLiteral);
        Error('unexpected token');
      end;
  else
    Error('unexpected end of input');
  end;
end;

function TJSParser.ParseArguments: TJSNodeList;
var
  ArgL, ArgC: Integer;
begin
  Result := TJSNodeList.Create;
  FArgumentsTrailingComma := False;
  ExpectPunct('(');
  if not IsPunct(')') then
  begin
    repeat
      if IsPunct('...') then
      begin
        ArgL := FCurrent.Line;
        ArgC := FCurrent.Column;
        Advance;
        Result.AddNode(Track(TJSSpreadExpression.Create(ArgL, ArgC,
          ParseAssignmentExpression)));
      end
      else
        Result.AddNode(ParseAssignmentExpression);
      if not IsPunct(')') then
      begin
        ExpectPunct(',');
        if IsPunct(')') then
          FArgumentsTrailingComma := True;
      end;
    until IsPunct(')');
  end;
  ExpectPunct(')');
end;

// Template literal после backtick/`${`. ATag <> nil для tagged template.
// EN: Template literal after backtick/`${`. ATag <> nil for tagged template.
function TJSParser.ParseTemplateLiteral(ATag: TJSNode): TJSNode;
var
  L, C: Integer;
  Tpl: TJSTemplateLiteral;
  Expr: TJSNode;
  NewToken: TToken;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  Tpl := TJSTemplateLiteral(Track(TJSTemplateLiteral.Create(L, C)));
  if FCurrent.Kind = tkNoSubTemplate then
  begin
    Tpl.Quasis.AddPart(FCurrent.StringValue);
    Tpl.Raws.AddPart(FCurrent.Text);
    Advance;
  end
  else if FCurrent.Kind = tkTemplateHead then
  begin
    Tpl.Quasis.AddPart(FCurrent.StringValue);
    Tpl.Raws.AddPart(FCurrent.Text);
    Advance;
    while True do
    begin
      Expr := ParseExpression;
      Tpl.Expressions.AddNode(Expr);
      if (FCurrent.Kind <> tkPunctuator) or (FCurrent.Text <> '}') then
        Error('expected } in template literal');
      if FNext <> nil then
      begin
        FNext.Free;
        FNext := nil;
      end;
      if FNext2 <> nil then
      begin
        FNext2.Free;
        FNext2 := nil;
      end;
      NewToken := FLexer.RescanTemplate(FCurrent);
      FCurrent.Free;
      FCurrent := NewToken;
      Tpl.Quasis.AddPart(NewToken.StringValue);
      Tpl.Raws.AddPart(NewToken.Text);
      if NewToken.Kind = tkTemplateMiddle then
        Advance
      else if NewToken.Kind = tkTemplateTail then
      begin
        Advance;
        Break;
      end
      else
        Error('invalid template literal');
    end;
  end
  else
    Error('expected template literal');
  if ATag <> nil then
    Result := Track(TJSTaggedTemplateExpression.Create(L, C, ATag, Tpl))
  else
    Result := Tpl;
end;

function TJSParser.ParseArrayLiteral: TJSNode;
var
  L, C: Integer;
  Arr: TJSArrayLiteral;
  OuterIn: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectPunct('[');
  Arr := TJSArrayLiteral(Track(TJSArrayLiteral.Create(L, C)));
  OuterIn := FInAllowed;
  FInAllowed := True;
  try
    while not IsPunct(']') do
    begin
      if IsPunct(',') then
      begin
        Arr.Elements.AddNode(nil);
        Advance;
        Continue;
      end;
      if IsPunct('...') then
      begin
        L := FCurrent.Line;
        C := FCurrent.Column;
        Advance;
        Arr.Elements.AddNode(Track(TJSSpreadExpression.Create(L, C,
          ParseAssignmentExpression)));
      end
      else
        Arr.Elements.AddNode(ParseAssignmentExpression);
      if not IsPunct(']') then
      begin
        ExpectPunct(',');
        if IsPunct(']') then
          Arr.TrailingComma := True;
      end;
    end;
  finally
    FInAllowed := OuterIn;
  end;
  ExpectPunct(']');
  Result := Arr;
end;

function TJSParser.ParsePropertyName: UnicodeString;
begin
  Result := '';
  case FCurrent.Kind of
    tkIdentifier, tkKeyword:
      begin
        Result := FCurrent.Text;
        Advance;
      end;
    tkString:
      begin
        Result := FCurrent.StringValue;
        Advance;
      end;
    tkNumber:
      begin
        if FCurrent.IsBigInt then
        begin
          try
            Result := JSBigIntParseString(FCurrent.Text);
          except
            on E: EJSBigIntError do
              Error(E.Message);
          end;
        end
        else
          Result := JSNumberToString(FCurrent.NumberValue);
        Advance;
      end;
  else
    Error('expected property name');
  end;
end;

function TJSParser.ParseObjectLiteral: TJSNode;
var
  L, C, KL, KC: Integer;
  Obj: TJSObjectLiteral;
  Prop: TJSPropertyNode;
  Fn: TJSFunctionNode;
  KeyName: UnicodeString;
  KeyExpr, Value: TJSNode;
  IsAccessor, IsMethod, IsGenerator, IsAsync, ShorthandPossible,
    RestSeen: Boolean;
  OuterGenerator, OuterGeneratorParams, OuterAsync, OuterAsyncParams: Boolean;
  OuterAllowSuperProp, OuterAllowSuperCall: Boolean;
  AccessorKind: UnicodeString;
  Peek: TToken;
  PL, PC: Integer;
  ParamNode: TJSNode;
  OuterIn: Boolean;
begin
  L := FCurrent.Line;
  C := FCurrent.Column;
  ExpectPunct('{');
  Obj := TJSObjectLiteral(Track(TJSObjectLiteral.Create(L, C)));
  OuterIn := FInAllowed;
  FInAllowed := True;
  while not IsPunct('}') do
  begin
    KL := FCurrent.Line;
    KC := FCurrent.Column;
    if IsPunct('...') then
    begin
      Advance;
      Value := ParseAssignmentExpression;
      Prop := TJSPropertyNode(Track(TJSPropertyNode.Create(KL, KC, '',
        opkSpread, Value)));
      Obj.Properties.AddNode(Prop);
      if not IsPunct('}') then
      begin
        ExpectPunct(',');
        if IsPunct('}') then
          Obj.TrailingComma := True;
      end;
      Continue;
    end;
    IsAsync := False;
    if (FCurrent.Kind = tkIdentifier) and (FCurrent.Text = 'async') and
      (not FCurrent.HasEscape) then
    begin
      Peek := PeekToken;
      if not ((Peek.Kind = tkPunctuator) and
        ((Peek.Text = ':') or (Peek.Text = ',') or (Peek.Text = '}') or
         (Peek.Text = '(') or (Peek.Text = '='))) then
      begin
        IsAsync := True;
        Advance;
      end;
    end;
    IsGenerator := IsPunct('*');
    if IsGenerator then
      Advance;
    IsAccessor := False;
    AccessorKind := '';
    if (not IsGenerator) and (not IsAsync) and
      ((FCurrent.Kind = tkIdentifier) or (FCurrent.Kind = tkKeyword)) and
      ((FCurrent.Text = 'get') or (FCurrent.Text = 'set')) then
    begin
      Peek := PeekToken;
      if not ((Peek.Kind = tkPunctuator) and
        ((Peek.Text = ':') or (Peek.Text = ',') or (Peek.Text = '}') or
         (Peek.Text = '('))) then
      begin
        IsAccessor := True;
        AccessorKind := FCurrent.Text;
      end;
    end;
    if IsAccessor then
    begin
      Advance;
      KeyExpr := nil;
      if IsPunct('[') then
      begin
        Advance;
        KeyExpr := ParseExpression;
        ExpectPunct(']');
        KeyName := '';
      end
      else
        KeyName := ParsePropertyName;
      Fn := TJSFunctionNode(Track(TJSFunctionNode.Create(KL, KC, '',
        False)));
      OuterGenerator := FInGenerator;
      OuterGeneratorParams := FInGeneratorParams;
      OuterAsync := FInAsync;
      OuterAsyncParams := FInAsyncParams;
      FInGenerator := False;
      FInGeneratorParams := False;
      FInAsync := False;
      FInAsyncParams := False;
      OuterAllowSuperProp := FAllowSuperProperty;
      OuterAllowSuperCall := FAllowSuperCall;
      FAllowSuperProperty := True;
      FAllowSuperCall := False;
      ExpectPunct('(');
      if AccessorKind = 'get' then
      begin
        if not IsPunct(')') then
          Error('getter must have no parameters');
      end
      else
      begin
        if IsPunct(')') then
          Error('setter must have exactly one parameter');
        Fn.Params.AddNode(ParseBindingElement);
        if not IsPunct(')') then
          Error('setter must have exactly one parameter');
      end;
      ExpectPunct(')');
      FInGenerator := OuterGenerator;
      FInGeneratorParams := OuterGeneratorParams;
      FInAsync := OuterAsync;
      FInAsyncParams := OuterAsyncParams;
      ParseFunctionBody(Fn);
      FAllowSuperProperty := OuterAllowSuperProp;
      FAllowSuperCall := OuterAllowSuperCall;
      if AccessorKind = 'get' then
        Prop := TJSPropertyNode(Track(TJSPropertyNode.Create(KL, KC, KeyName,
          opkGet, Fn, KeyExpr)))
      else
        Prop := TJSPropertyNode(Track(TJSPropertyNode.Create(KL, KC, KeyName,
          opkSet, Fn, KeyExpr)));
    end
    else
    begin
      KeyExpr := nil;
      ShorthandPossible := False;
      if IsPunct('[') then
      begin
        Advance;
        KeyExpr := ParseExpression;
        ExpectPunct(']');
        KeyName := '';
      end
      else
      begin
        ShorthandPossible := IsIdentifierToken;
        KeyName := ParsePropertyName;
      end;
      IsMethod := False;
      if AcceptPunct(':') then
      begin
        if IsGenerator then
          Error('generator marker requires a method');
        if IsAsync then
          Error('async marker requires a method');
        Value := ParseAssignmentExpression;
      end
      else if IsPunct('(') then
      begin
        IsMethod := True;
        Fn := TJSFunctionNode(Track(TJSFunctionNode.Create(KL, KC, KeyName,
          False)));
        Fn.IsGenerator := IsGenerator;
        Fn.IsAsync := IsAsync;
        OuterGenerator := FInGenerator;
        OuterGeneratorParams := FInGeneratorParams;
        OuterAsync := FInAsync;
        OuterAsyncParams := FInAsyncParams;
        FInGenerator := False;
        FInGeneratorParams := IsGenerator;
        FInAsync := False;
        FInAsyncParams := IsAsync;
        OuterAllowSuperProp := FAllowSuperProperty;
        OuterAllowSuperCall := FAllowSuperCall;
        FAllowSuperProperty := True;
        FAllowSuperCall := False;
        ExpectPunct('(');
        if not IsPunct(')') then
        begin
          RestSeen := False;
          repeat
            if IsPunct('...') then
            begin
              ParamNode := Track(TJSSpreadExpression.Create(FCurrent.Line,
                FCurrent.Column, nil));
              Advance;
              TJSSpreadExpression(ParamNode).Argument := ParseBindingPattern;
              Fn.Params.AddNode(ParamNode);
              RestSeen := True;
              if IsPunct(',') then
                Error('rest parameter must be last');
            end
            else
            begin
              if RestSeen then
                Error('rest parameter must be last');
              Fn.Params.AddNode(ParseBindingElement);
            end;
            if not IsPunct(')') then
              ExpectPunct(',');
          until IsPunct(')');
        end;
        ExpectPunct(')');
        FInGenerator := OuterGenerator;
        FInGeneratorParams := OuterGeneratorParams;
        FInAsync := OuterAsync;
        FInAsyncParams := OuterAsyncParams;
        ParseFunctionBody(Fn);
        FAllowSuperProperty := OuterAllowSuperProp;
        FAllowSuperCall := OuterAllowSuperCall;
        Value := Fn;
      end
      else
      begin
        if IsGenerator then
          Error('generator marker requires a method');
        if IsAsync then
          Error('async marker requires a method');
        if (not ShorthandPossible) or (KeyExpr <> nil) then
          Error('expected property value');
        if (FInAsync or FInAsyncParams) and (KeyName = 'await') then
          Error('await is not a valid shorthand property in async code');
        Value := Track(TJSIdentifier.Create(KL, KC, KeyName));
        // CoverInitializedName: `{a = 1}` допустим только как pattern, но
        // expression parser не может знать контекст до `=>`/`=`.
        // EN: CoverInitializedName: `{a = 1}` is allowed only as pattern, but expression parser cannot know
        // EN: context before `=>`/`=` .
        if AcceptPunct('=') then
          Value := Track(TJSAssignmentExpression.Create(KL, KC, '=', Value,
            ParseAssignmentExpression));
      end;
      Prop := TJSPropertyNode(Track(TJSPropertyNode.Create(KL, KC, KeyName,
        opkInit, Value, KeyExpr, IsMethod)));
    end;
    Obj.Properties.AddNode(Prop);
    if not IsPunct('}') then
    begin
      ExpectPunct(',');
      if IsPunct('}') then
        Obj.TrailingComma := True;
    end;
  end;
  FInAllowed := OuterIn;
  ExpectPunct('}');
  Result := Obj;
end;

end.
