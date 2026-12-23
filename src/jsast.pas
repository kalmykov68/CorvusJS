unit jsast;
{$mode objfpc}{$H+}

{ jsast — синтаксическое дерево ES5.1 и ES6-подмножества.
  Назначение: классы узлов AST для операторов, выражений, функций, объектов,
  массивов, классов, spread, binding patterns, optional chaining
  (`TJSMemberExpression.Optional`/`TJSCallExpression.Optional`,
  `JSHasOptionalChain`), generator-выражений (`TJSYieldExpression`,
  `TJSFunctionNode.IsGenerator`), `await` (`TJSAwaitExpression`,
  `TJSFunctionNode.IsAsync`), dynamic `import()`/`import.meta`
  (`TJSImportExpression`/`TJSImportMetaExpression`, options/attributes) и module items
  (`TJSImportDeclaration`/`TJSExportDeclaration`, `TJSProgram.IsModule`),
  синтетический `TJSDestructCloseNode` и `TrailingComma` у array/object literal.
  Устройство: каждый узел — класс с Kind, позицией в исходнике и флагами;
  списки детей — TJSNodeList (наследник TList); TJSProgram владеет ареной узлов
  и освобождает всё дерево в Destroy, не полагаясь на рекурсивное владение.
  Связи: создаётся jsparser, обходится jscompiler; сам AST не исполняется.
  EN: Purpose: AST node classes for statements, expressions, functions, objects,
  EN: arrays, classes, spread, binding patterns and optional chaining
  EN: (`TJSMemberExpression.Optional`/`TJSCallExpression.Optional`,
  EN: `JSHasOptionalChain`), dynamic `import()`/`import.meta` with attributes/
  EN: options, plus import/export module items and `TJSProgram.IsModule`.
  EN: Design: each node is a class with Kind/source position/flags; child lists are
  EN: TJSNodeList; TJSProgram owns node arena and frees whole tree in Destroy.
  EN: Links: created by jsparser, traversed by jscompiler; AST is not executed.

  EN: jsast — ES5.1 and ES6-subset syntax tree.
  Purpose: AST node classes for statements, expressions, functions, objects,
  arrays, classes, spread, and binding patterns.
  Design: each node is a class with Kind, source position, and flags; child lists
  are TJSNodeList (TList descendant); TJSProgram owns the node arena and frees
  the whole tree in Destroy without relying on recursive ownership.
  Links: created by jsparser, traversed by jscompiler; the AST itself is not executed. }

interface

uses
  Classes;

type
  TJSNodeKind = (nkProgram, nkBlock, nkVarStatement, nkVariableDeclarator,
    nkEmptyStatement, nkExpressionStatement, nkIf, nkDoWhile, nkWhile, nkFor,
    nkForIn, nkContinue, nkBreak, nkReturn, nkWith, nkSwitch, nkSwitchCase,
    nkThrow, nkTry, nkDebugger, nkLabeled, nkUsingDispose, nkDestructClose, nkClass,
    nkClassElement,
    nkIdentifier, nkLiteral, nkThis, nkSuper, nkNewTarget,
    nkArrayLiteral, nkObjectLiteral, nkProperty, nkFunction, nkSequence,
    nkUnary, nkBinary, nkLogical, nkAssignment, nkConditional, nkUpdate,
    nkCall, nkNew, nkMember, nkSpread, nkPrivateIn, nkTemplate,
    nkTaggedTemplate, nkYield, nkAwait, nkImportExpression, nkImportMeta,
    nkImportDeclaration, nkImportSpecifier, nkExportNamed, nkExportDefault,
    nkExportAll, nkExportSpecifier);

  TJSLiteralKind = (lkNull, lkBoolean, lkNumber, lkBigInt, lkString, lkRegExp);

  TJSObjectPropertyKind = (opkInit, opkGet, opkSet, opkSpread);
  TJSDeclarationKind = (dkVar, dkLet, dkConst);
  TJSClassElementKind = (cekMethod, cekGet, cekSet, cekConstructor, cekField,
    cekStaticBlock);

  TJSNode = class
  public
    Kind: TJSNodeKind;
    Line: Integer;
    Column: Integer;
    Parenthesized: Boolean;
    constructor Create(AKind: TJSNodeKind; ALine, AColumn: Integer);
  end;

  TJSNodeList = class(TList)
  public
    function NodeAt(AIndex: Integer): TJSNode;
    procedure AddNode(ANode: TJSNode);
    procedure FreeNodes;
  end;

  TJSStringPart = class
  public
    Text: UnicodeString;
  end;

  TJSStringPartList = class(TList)
  public
    function PartAt(AIndex: Integer): TJSStringPart;
    procedure AddPart(const AText: UnicodeString);
    destructor Destroy; override;
  end;

  TJSProgram = class(TJSNode)
  public
    Body: TJSNodeList;
    Arena: TJSNodeList;
    IsStrict: Boolean;
    IsModule: Boolean;
    HasTopLevelAwait: Boolean;
    SourceName: UnicodeString;
    constructor Create;
    destructor Destroy; override;
  end;

  TJSBlockStatement = class(TJSNode)
  public
    Body: TJSNodeList;
    // Синтетический блок для using-lowering не создаёт новый scope.
    // EN: Synthetic using-lowering block that does not create a new scope.
    NoLexicalScope: Boolean;
    constructor Create(ALine, AColumn: Integer);
    destructor Destroy; override;
  end;

  TJSVariableStatement = class(TJSNode)
  public
    Declarations: TJSNodeList;
    DeclarationKind: TJSDeclarationKind;
    IsUsing: Boolean;
    IsAwaitUsing: Boolean;
    constructor Create(ALine, AColumn: Integer);
    destructor Destroy; override;
  end;

  TJSVariableDeclarator = class(TJSNode)
  public
    Name: UnicodeString;
    Target: TJSNode;
    Init: TJSNode;
    HiddenName: UnicodeString;
    constructor Create(ALine, AColumn: Integer; const AName: UnicodeString;
      AInit: TJSNode);
  end;

  TJSUsingDisposeStatement = class(TJSNode)
  public
    HiddenName: UnicodeString;
    IsAwait: Boolean;
    constructor Create(ALine, AColumn: Integer; const AHiddenName: UnicodeString;
      AIsAwait: Boolean = False);
  end;

  // Синтетический узел для закрытия iterator-а деструктуризации на путях
  // нелокального завершения (yield/return/break/continue), где VM не
  // проходит через обычный hkFinally-обработчик.
  // EN: Synthetic node closing a destructuring iterator on non-local
  // completion paths (yield/return/break/continue) that bypass the ordinary
  // hkFinally handler.
  TJSDestructCloseNode = class(TJSNode)
  public
    HiddenName: UnicodeString;
    constructor Create(const AHiddenName: UnicodeString);
  end;

  TJSEmptyStatement = class(TJSNode)
  public
    constructor Create(ALine, AColumn: Integer);
  end;

  TJSExpressionStatement = class(TJSNode)
  public
    Expression: TJSNode;
    constructor Create(ALine, AColumn: Integer; AExpression: TJSNode);
  end;

  TJSIfStatement = class(TJSNode)
  public
    Test: TJSNode;
    Consequent: TJSNode;
    Alternate: TJSNode;
    constructor Create(ALine, AColumn: Integer; ATest, AConsequent,
      AAlternate: TJSNode);
  end;

  TJSDoWhileStatement = class(TJSNode)
  public
    Body: TJSNode;
    Test: TJSNode;
    constructor Create(ALine, AColumn: Integer; ABody, ATest: TJSNode);
  end;

  TJSWhileStatement = class(TJSNode)
  public
    Test: TJSNode;
    Body: TJSNode;
    constructor Create(ALine, AColumn: Integer; ATest, ABody: TJSNode);
  end;

  TJSForStatement = class(TJSNode)
  public
    Init: TJSNode;
    Test: TJSNode;
    Update: TJSNode;
    Body: TJSNode;
    constructor Create(ALine, AColumn: Integer; AInit, ATest, AUpdate,
      ABody: TJSNode);
  end;

  TJSForInStatement = class(TJSNode)
  public
    Left: TJSNode;
    Right: TJSNode;
    Body: TJSNode;
    IsOf: Boolean;
    IsAwait: Boolean;
    constructor Create(ALine, AColumn: Integer; ALeft, ARight, ABody: TJSNode;
      AIsOf: Boolean = False);
  end;

  TJSContinueStatement = class(TJSNode)
  public
    LabelName: UnicodeString;
    constructor Create(ALine, AColumn: Integer; const ALabelName: UnicodeString);
  end;

  TJSBreakStatement = class(TJSNode)
  public
    LabelName: UnicodeString;
    constructor Create(ALine, AColumn: Integer; const ALabelName: UnicodeString);
  end;

  TJSReturnStatement = class(TJSNode)
  public
    Argument: TJSNode;
    constructor Create(ALine, AColumn: Integer; AArgument: TJSNode);
  end;

  TJSWithStatement = class(TJSNode)
  public
    ObjectExpr: TJSNode;
    Body: TJSNode;
    constructor Create(ALine, AColumn: Integer; AObjectExpr, ABody: TJSNode);
  end;

  TJSSwitchStatement = class(TJSNode)
  public
    Discriminant: TJSNode;
    Cases: TJSNodeList;
    constructor Create(ALine, AColumn: Integer; ADiscriminant: TJSNode);
    destructor Destroy; override;
  end;

  TJSSwitchCase = class(TJSNode)
  public
    Test: TJSNode;
    Statements: TJSNodeList;
    constructor Create(ALine, AColumn: Integer; ATest: TJSNode);
    destructor Destroy; override;
  end;

  TJSThrowStatement = class(TJSNode)
  public
    Argument: TJSNode;
    constructor Create(ALine, AColumn: Integer; AArgument: TJSNode);
  end;

  TJSTryStatement = class(TJSNode)
  public
    Block: TJSNode;
    CatchParam: UnicodeString;
    CatchTarget: TJSNode;
    CatchBlock: TJSNode;
    FinallyBlock: TJSNode;
    constructor Create(ALine, AColumn: Integer; ABlock: TJSNode);
  end;

  TJSDebuggerStatement = class(TJSNode)
  public
    constructor Create(ALine, AColumn: Integer);
  end;

  TJSLabeledStatement = class(TJSNode)
  public
    LabelName: UnicodeString;
    Body: TJSNode;
    constructor Create(ALine, AColumn: Integer; const ALabelName: UnicodeString;
      ABody: TJSNode);
  end;

  TJSIdentifier = class(TJSNode)
  public
    Name: UnicodeString;
    // Идентификатор записан через Unicode escape; contextual keywords
    // (async/await/yield) не должны распознаваться.
    // EN: The identifier was written with a Unicode escape; contextual
    // keywords (async/await/yield) must not be recognized.
    HasEscape: Boolean;
    constructor Create(ALine, AColumn: Integer; const AName: UnicodeString);
  end;

  TJSLiteral = class(TJSNode)
  public
    LiteralKind: TJSLiteralKind;
    BoolValue: Boolean;
    NumberValue: Double;
    StringValue: UnicodeString;
    RegExpPattern: UnicodeString;
    RegExpFlags: UnicodeString;
    IsLegacyOctal: Boolean;
    HasEscape: Boolean;
    HasOctalEscape: Boolean;
    constructor Create(ALine, AColumn: Integer; ALiteralKind: TJSLiteralKind);
  end;

  TJSThisExpression = class(TJSNode)
  public
    constructor Create(ALine, AColumn: Integer);
  end;

  TJSSuperExpression = class(TJSNode)
  public
    constructor Create(ALine, AColumn: Integer);
  end;

  TJSNewTargetExpression = class(TJSNode)
  public
    constructor Create(ALine, AColumn: Integer);
  end;

  // import(expr) — dynamic import. Source is the evaluated specifier.
  // EN: import(expr) — dynamic import. Source is the evaluated specifier.
  TJSImportExpression = class(TJSNode)
  public
    Source: TJSNode;
    Options: TJSNode;
    constructor Create(ALine, AColumn: Integer; ASource: TJSNode;
      AOptions: TJSNode = nil);
  end;

  // import.meta — module metadata object; parser permits it only in module goal.
  // EN: import.meta — module metadata object; parser permits it only in module goal.
  TJSImportMetaExpression = class(TJSNode)
  public
    constructor Create(ALine, AColumn: Integer);
  end;

  TJSArrayLiteral = class(TJSNode)
  public
    Elements: TJSNodeList;
    TrailingComma: Boolean;
    constructor Create(ALine, AColumn: Integer);
    destructor Destroy; override;
  end;

  TJSObjectLiteral = class(TJSNode)
  public
    Properties: TJSNodeList;
    TrailingComma: Boolean;
    constructor Create(ALine, AColumn: Integer);
    destructor Destroy; override;
  end;

  TJSPropertyNode = class(TJSNode)
  public
    KeyName: UnicodeString;
    KeyExpr: TJSNode;
    ObjKind: TJSObjectPropertyKind;
    Value: TJSNode;
    IsMethod: Boolean;
    constructor Create(ALine, AColumn: Integer; const AKeyName: UnicodeString;
      AObjKind: TJSObjectPropertyKind; AValue: TJSNode;
      AKeyExpr: TJSNode = nil; AIsMethod: Boolean = False);
  end;

  TJSImportSpecifier = class(TJSNode)
  public
    ImportedName: UnicodeString;
    LocalName: UnicodeString;
    constructor Create(ALine, AColumn: Integer; const AImportedName,
      ALocalName: UnicodeString);
  end;

  TJSImportDeclaration = class(TJSNode)
  public
    Source: UnicodeString;
    ModuleType: UnicodeString;
    Specifiers: TJSNodeList;
    constructor Create(ALine, AColumn: Integer; const ASource: UnicodeString);
    destructor Destroy; override;
  end;

  TJSExportSpecifier = class(TJSNode)
  public
    LocalName: UnicodeString;
    ExportedName: UnicodeString;
    constructor Create(ALine, AColumn: Integer; const ALocalName,
      AExportedName: UnicodeString);
  end;

  TJSExportDeclaration = class(TJSNode)
  public
    Source: UnicodeString;
    ModuleType: UnicodeString;
    Specifiers: TJSNodeList;
    Declaration: TJSNode;
    DefaultExpr: TJSNode;
    IsDefault: Boolean;
    IsAll: Boolean;
    constructor Create(ALine, AColumn: Integer; AIsDefault, AIsAll: Boolean;
      const ASource: UnicodeString);
    destructor Destroy; override;
  end;

  TJSFunctionNode = class(TJSNode)
  public
    Name: UnicodeString;
    Params: TJSNodeList;
    Body: TJSNode;
    IsDeclaration: Boolean;
    IsStrict: Boolean;
    IsArrow: Boolean;
    IsGenerator: Boolean;
    IsAsync: Boolean;
    constructor Create(ALine, AColumn: Integer; const AName: UnicodeString;
      AIsDeclaration: Boolean);
    destructor Destroy; override;
  end;

  TJSClassElement = class(TJSNode)
  public
    ElementKind: TJSClassElementKind;
    KeyName: UnicodeString;
    KeyExpr: TJSNode;
    IsStatic: Boolean;
    Value: TJSFunctionNode;
    FieldInit: TJSNode;
    BodyBlock: TJSBlockStatement;
    constructor Create(ALine, AColumn: Integer;
      AElementKind: TJSClassElementKind; const AKeyName: UnicodeString;
      AKeyExpr: TJSNode; AIsStatic: Boolean; AValue: TJSFunctionNode;
      AFieldInit: TJSNode = nil; ABodyBlock: TJSBlockStatement = nil);
  end;

  TJSClassNode = class(TJSNode)
  public
    Name: UnicodeString;
    SuperClass: TJSNode;
    Elements: TJSNodeList;
    IsDeclaration: Boolean;
    HasExplicitConstructor: Boolean;
    constructor Create(ALine, AColumn: Integer; const AName: UnicodeString;
      AIsDeclaration: Boolean);
    destructor Destroy; override;
  end;

  TJSSequenceExpression = class(TJSNode)
  public
    Expressions: TJSNodeList;
    constructor Create(ALine, AColumn: Integer);
    destructor Destroy; override;
  end;

  TJSUnaryExpression = class(TJSNode)
  public
    Op: UnicodeString;
    Argument: TJSNode;
    constructor Create(ALine, AColumn: Integer; const AOperator: UnicodeString;
      AArgument: TJSNode);
  end;

  // ES2015 yield/yield*: значение приходит из next(arg); Delegate включает
  // делегирование внешнему iterator-у (yield*).
  // EN: ES2015 yield/yield*: value comes from next(arg); Delegate enables
  // delegation to an outer iterator (yield*).
  TJSYieldExpression = class(TJSNode)
  public
    Argument: TJSNode;
    Delegate: Boolean;
    constructor Create(ALine, AColumn: Integer; AArgument: TJSNode;
      ADelegate: Boolean);
  end;

  // ES2017 await: приостанавливает async-функцию до settle Promise.
  // EN: ES2017 await: suspends an async function until the Promise settles.
  TJSAwaitExpression = class(TJSNode)
  public
    Argument: TJSNode;
    constructor Create(ALine, AColumn: Integer; AArgument: TJSNode);
  end;

  TJSBinaryExpression = class(TJSNode)
  public
    Op: UnicodeString;
    Left: TJSNode;
    Right: TJSNode;
    constructor Create(ALine, AColumn: Integer; const AOperator: UnicodeString;
      ALeft, ARight: TJSNode);
  end;

  TJSLogicalExpression = class(TJSNode)
  public
    Op: UnicodeString;
    Left: TJSNode;
    Right: TJSNode;
    constructor Create(ALine, AColumn: Integer; const AOperator: UnicodeString;
      ALeft, ARight: TJSNode);
  end;

  TJSAssignmentExpression = class(TJSNode)
  public
    Op: UnicodeString;
    Left: TJSNode;
    Right: TJSNode;
    constructor Create(ALine, AColumn: Integer; const AOperator: UnicodeString;
      ALeft, ARight: TJSNode);
  end;

  TJSConditionalExpression = class(TJSNode)
  public
    Test: TJSNode;
    Consequent: TJSNode;
    Alternate: TJSNode;
    constructor Create(ALine, AColumn: Integer; ATest, AConsequent,
      AAlternate: TJSNode);
  end;

  TJSUpdateExpression = class(TJSNode)
  public
    Op: UnicodeString;
    Argument: TJSNode;
    Prefix: Boolean;
    constructor Create(ALine, AColumn: Integer; const AOperator: UnicodeString;
      AArgument: TJSNode; APrefix: Boolean);
  end;

  TJSCallExpression = class(TJSNode)
  public
    Callee: TJSNode;
    Arguments: TJSNodeList;
    // ES2020: `callee?.(...)`.
    Optional: Boolean;
    // Был ли перевод строки перед `(`; нужен для отличия async arrow.
    // EN: Whether a newline preceded `(`; needed to distinguish async arrows.
    ParenNewline: Boolean;
    TrailingComma: Boolean;
    constructor Create(ALine, AColumn: Integer; ACallee: TJSNode);
    destructor Destroy; override;
  end;

  TJSNewExpression = class(TJSNode)
  public
    Callee: TJSNode;
    Arguments: TJSNodeList;
    constructor Create(ALine, AColumn: Integer; ACallee: TJSNode);
    destructor Destroy; override;
  end;

  TJSTemplateLiteral = class(TJSNode)
  public
    Quasis: TJSStringPartList;
    Raws: TJSStringPartList;
    Expressions: TJSNodeList;
    constructor Create(ALine, AColumn: Integer);
    destructor Destroy; override;
  end;

  TJSTaggedTemplateExpression = class(TJSNode)
  public
    Tag: TJSNode;
    Template: TJSTemplateLiteral;
    constructor Create(ALine, AColumn: Integer; ATag: TJSNode;
      ATemplate: TJSTemplateLiteral);
  end;

  TJSSpreadExpression = class(TJSNode)
  public
    Argument: TJSNode;
    constructor Create(ALine, AColumn: Integer; AArgument: TJSNode);
  end;

  TJSMemberExpression = class(TJSNode)
  public
    ObjectExpr: TJSNode;
    PropertyExpr: TJSNode;
    Computed: Boolean;
    // ES2020: `obj?.prop` / `obj?.[key]`.
    Optional: Boolean;
    constructor Create(ALine, AColumn: Integer; AObjectExpr, APropertyExpr: TJSNode;
      AComputed: Boolean);
  end;

  TJSPrivateInExpression = class(TJSNode)
  public
    Name: UnicodeString;
    ObjectExpr: TJSNode;
    constructor Create(ALine, AColumn: Integer; const AName: UnicodeString;
      AObjectExpr: TJSNode);
  end;

// True, если узел содержит optional link в своей непарентезированной
// цепочке ObjectExpr/Callee. Флаг Parenthesized самого узла не скрывает его
// собственный Optional: `(a?.b)` всё ещё требует optional-lowering.
// EN: True if the node contains an optional link in its unparenthesized
// ObjectExpr/Callee spine. The node's own Parenthesized flag does not hide its
// own Optional: `(a?.b)` still needs optional lowering.
function JSHasOptionalChain(ANode: TJSNode): Boolean;

implementation

constructor TJSNode.Create(AKind: TJSNodeKind; ALine, AColumn: Integer);
begin
  inherited Create;
  Kind := AKind;
  Line := ALine;
  Column := AColumn;
  Parenthesized := False;
end;

function JSHasOptionalChain(ANode: TJSNode): Boolean;
begin
  if ANode = nil then
    Exit(False);
  case ANode.Kind of
    nkMember:
      Result := TJSMemberExpression(ANode).Optional or
        ((TJSMemberExpression(ANode).ObjectExpr <> nil) and
         (not TJSMemberExpression(ANode).ObjectExpr.Parenthesized) and
         JSHasOptionalChain(TJSMemberExpression(ANode).ObjectExpr));
    nkCall:
      Result := TJSCallExpression(ANode).Optional or
        ((TJSCallExpression(ANode).Callee <> nil) and
         (not TJSCallExpression(ANode).Callee.Parenthesized) and
         JSHasOptionalChain(TJSCallExpression(ANode).Callee));
  else
    Result := False;
  end;
end;

function TJSNodeList.NodeAt(AIndex: Integer): TJSNode;
begin
  Result := TJSNode(Items[AIndex]);
end;

procedure TJSNodeList.AddNode(ANode: TJSNode);
begin
  inherited Add(Pointer(ANode));
end;

// Освобождает узлы в обратном порядке. Используется ареной TJSProgram;
// обычные списки детей (Body/Params/...) только хранят указатели.
// EN: Frees nodes in reverse order. Used by TJSProgram arena; regular child lists
// EN: (Body/Params/...) only store pointers.
procedure TJSNodeList.FreeNodes;
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
    if NodeAt(I) <> nil then
      NodeAt(I).Free;
  Clear;
end;

constructor TJSProgram.Create;
begin
  inherited Create(nkProgram, 1, 1);
  Body := TJSNodeList.Create;
  Arena := TJSNodeList.Create;
  IsStrict := False;
  IsModule := False;
  HasTopLevelAwait := False;
  SourceName := '';
end;

// Владелец всего AST: Arena содержит все узлы, поэтому дерево освобождается
// одним проходом без рекурсивного владения дочерними ссылками.
// EN: Owner of the whole AST: Arena contains all nodes, so the tree is freed in one pass without
// EN: recursive ownership of child references.
destructor TJSProgram.Destroy;
begin
  Arena.FreeNodes;
  Arena.Free;
  Body.Free;
  inherited Destroy;
end;

constructor TJSBlockStatement.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkBlock, ALine, AColumn);
  Body := TJSNodeList.Create;
  NoLexicalScope := False;
end;

destructor TJSBlockStatement.Destroy;
begin
  Body.Free;
  inherited Destroy;
end;

constructor TJSVariableStatement.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkVarStatement, ALine, AColumn);
  Declarations := TJSNodeList.Create;
  DeclarationKind := dkVar;
  IsUsing := False;
  IsAwaitUsing := False;
end;

destructor TJSVariableStatement.Destroy;
begin
  Declarations.Free;
  inherited Destroy;
end;

constructor TJSVariableDeclarator.Create(ALine, AColumn: Integer;
  const AName: UnicodeString; AInit: TJSNode);
begin
  inherited Create(nkVariableDeclarator, ALine, AColumn);
  Name := AName;
  Target := nil;
  Init := AInit;
  HiddenName := '';
end;

constructor TJSUsingDisposeStatement.Create(ALine, AColumn: Integer;
  const AHiddenName: UnicodeString; AIsAwait: Boolean);
begin
  inherited Create(nkUsingDispose, ALine, AColumn);
  HiddenName := AHiddenName;
  IsAwait := AIsAwait;
end;

constructor TJSDestructCloseNode.Create(const AHiddenName: UnicodeString);
begin
  inherited Create(nkDestructClose, 0, 0);
  HiddenName := AHiddenName;
end;

constructor TJSEmptyStatement.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkEmptyStatement, ALine, AColumn);
end;

constructor TJSExpressionStatement.Create(ALine, AColumn: Integer;
  AExpression: TJSNode);
begin
  inherited Create(nkExpressionStatement, ALine, AColumn);
  Expression := AExpression;
end;

constructor TJSIfStatement.Create(ALine, AColumn: Integer;
  ATest, AConsequent, AAlternate: TJSNode);
begin
  inherited Create(nkIf, ALine, AColumn);
  Test := ATest;
  Consequent := AConsequent;
  Alternate := AAlternate;
end;

constructor TJSDoWhileStatement.Create(ALine, AColumn: Integer;
  ABody, ATest: TJSNode);
begin
  inherited Create(nkDoWhile, ALine, AColumn);
  Body := ABody;
  Test := ATest;
end;

constructor TJSWhileStatement.Create(ALine, AColumn: Integer;
  ATest, ABody: TJSNode);
begin
  inherited Create(nkWhile, ALine, AColumn);
  Test := ATest;
  Body := ABody;
end;

constructor TJSForStatement.Create(ALine, AColumn: Integer;
  AInit, ATest, AUpdate, ABody: TJSNode);
begin
  inherited Create(nkFor, ALine, AColumn);
  Init := AInit;
  Test := ATest;
  Update := AUpdate;
  Body := ABody;
end;

constructor TJSForInStatement.Create(ALine, AColumn: Integer;
  ALeft, ARight, ABody: TJSNode; AIsOf: Boolean);
begin
  inherited Create(nkForIn, ALine, AColumn);
  Left := ALeft;
  Right := ARight;
  Body := ABody;
  IsOf := AIsOf;
  IsAwait := False;
end;

constructor TJSContinueStatement.Create(ALine, AColumn: Integer;
  const ALabelName: UnicodeString);
begin
  inherited Create(nkContinue, ALine, AColumn);
  LabelName := ALabelName;
end;

constructor TJSBreakStatement.Create(ALine, AColumn: Integer;
  const ALabelName: UnicodeString);
begin
  inherited Create(nkBreak, ALine, AColumn);
  LabelName := ALabelName;
end;

constructor TJSReturnStatement.Create(ALine, AColumn: Integer;
  AArgument: TJSNode);
begin
  inherited Create(nkReturn, ALine, AColumn);
  Argument := AArgument;
end;

constructor TJSWithStatement.Create(ALine, AColumn: Integer;
  AObjectExpr, ABody: TJSNode);
begin
  inherited Create(nkWith, ALine, AColumn);
  ObjectExpr := AObjectExpr;
  Body := ABody;
end;

constructor TJSSwitchStatement.Create(ALine, AColumn: Integer;
  ADiscriminant: TJSNode);
begin
  inherited Create(nkSwitch, ALine, AColumn);
  Discriminant := ADiscriminant;
  Cases := TJSNodeList.Create;
end;

destructor TJSSwitchStatement.Destroy;
begin
  Cases.Free;
  inherited Destroy;
end;

constructor TJSSwitchCase.Create(ALine, AColumn: Integer; ATest: TJSNode);
begin
  inherited Create(nkSwitchCase, ALine, AColumn);
  Test := ATest;
  Statements := TJSNodeList.Create;
end;

destructor TJSSwitchCase.Destroy;
begin
  Statements.Free;
  inherited Destroy;
end;

constructor TJSThrowStatement.Create(ALine, AColumn: Integer;
  AArgument: TJSNode);
begin
  inherited Create(nkThrow, ALine, AColumn);
  Argument := AArgument;
end;

constructor TJSTryStatement.Create(ALine, AColumn: Integer; ABlock: TJSNode);
begin
  inherited Create(nkTry, ALine, AColumn);
  Block := ABlock;
  CatchParam := '';
  CatchTarget := nil;
  CatchBlock := nil;
  FinallyBlock := nil;
end;

constructor TJSDebuggerStatement.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkDebugger, ALine, AColumn);
end;

constructor TJSLabeledStatement.Create(ALine, AColumn: Integer;
  const ALabelName: UnicodeString; ABody: TJSNode);
begin
  inherited Create(nkLabeled, ALine, AColumn);
  LabelName := ALabelName;
  Body := ABody;
end;

constructor TJSIdentifier.Create(ALine, AColumn: Integer;
  const AName: UnicodeString);
begin
  inherited Create(nkIdentifier, ALine, AColumn);
  Name := AName;
  HasEscape := False;
end;

constructor TJSLiteral.Create(ALine, AColumn: Integer;
  ALiteralKind: TJSLiteralKind);
begin
  inherited Create(nkLiteral, ALine, AColumn);
  LiteralKind := ALiteralKind;
  BoolValue := False;
  NumberValue := 0;
  StringValue := '';
  RegExpPattern := '';
  RegExpFlags := '';
  IsLegacyOctal := False;
  HasEscape := False;
  HasOctalEscape := False;
end;

constructor TJSThisExpression.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkThis, ALine, AColumn);
end;

constructor TJSSuperExpression.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkSuper, ALine, AColumn);
end;

constructor TJSNewTargetExpression.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkNewTarget, ALine, AColumn);
end;

constructor TJSImportExpression.Create(ALine, AColumn: Integer;
  ASource, AOptions: TJSNode);
begin
  inherited Create(nkImportExpression, ALine, AColumn);
  Source := ASource;
  Options := AOptions;
end;

constructor TJSImportMetaExpression.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkImportMeta, ALine, AColumn);
end;

constructor TJSArrayLiteral.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkArrayLiteral, ALine, AColumn);
  Elements := TJSNodeList.Create;
  TrailingComma := False;
end;

destructor TJSArrayLiteral.Destroy;
begin
  Elements.Free;
  inherited Destroy;
end;

constructor TJSObjectLiteral.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkObjectLiteral, ALine, AColumn);
  Properties := TJSNodeList.Create;
  TrailingComma := False;
end;

destructor TJSObjectLiteral.Destroy;
begin
  Properties.Free;
  inherited Destroy;
end;

constructor TJSPropertyNode.Create(ALine, AColumn: Integer;
  const AKeyName: UnicodeString; AObjKind: TJSObjectPropertyKind;
  AValue: TJSNode; AKeyExpr: TJSNode; AIsMethod: Boolean);
begin
  inherited Create(nkProperty, ALine, AColumn);
  KeyName := AKeyName;
  KeyExpr := AKeyExpr;
  ObjKind := AObjKind;
  Value := AValue;
  IsMethod := AIsMethod;
end;

constructor TJSImportSpecifier.Create(ALine, AColumn: Integer;
  const AImportedName, ALocalName: UnicodeString);
begin
  inherited Create(nkImportSpecifier, ALine, AColumn);
  ImportedName := AImportedName;
  LocalName := ALocalName;
end;

constructor TJSImportDeclaration.Create(ALine, AColumn: Integer;
  const ASource: UnicodeString);
begin
  inherited Create(nkImportDeclaration, ALine, AColumn);
  Source := ASource;
  ModuleType := '';
  Specifiers := TJSNodeList.Create;
end;

destructor TJSImportDeclaration.Destroy;
begin
  Specifiers.Free;
  inherited Destroy;
end;

constructor TJSExportSpecifier.Create(ALine, AColumn: Integer;
  const ALocalName, AExportedName: UnicodeString);
begin
  inherited Create(nkExportSpecifier, ALine, AColumn);
  LocalName := ALocalName;
  ExportedName := AExportedName;
end;

constructor TJSExportDeclaration.Create(ALine, AColumn: Integer;
  AIsDefault, AIsAll: Boolean; const ASource: UnicodeString);
begin
  inherited Create(nkExportNamed, ALine, AColumn);
  if AIsDefault then
    Kind := nkExportDefault
  else if AIsAll then
    Kind := nkExportAll;
  Specifiers := TJSNodeList.Create;
  Declaration := nil;
  DefaultExpr := nil;
  IsDefault := AIsDefault;
  IsAll := AIsAll;
  Source := ASource;
  ModuleType := '';
end;

destructor TJSExportDeclaration.Destroy;
begin
  Specifiers.Free;
  inherited Destroy;
end;

constructor TJSFunctionNode.Create(ALine, AColumn: Integer;
  const AName: UnicodeString; AIsDeclaration: Boolean);
begin
  inherited Create(nkFunction, ALine, AColumn);
  Name := AName;
  Params := TJSNodeList.Create;
  Body := nil;
  IsDeclaration := AIsDeclaration;
  IsStrict := False;
  IsArrow := False;
  IsGenerator := False;
  IsAsync := False;
end;

destructor TJSFunctionNode.Destroy;
begin
  Params.Free;
  inherited Destroy;
end;

constructor TJSClassElement.Create(ALine, AColumn: Integer;
  AElementKind: TJSClassElementKind; const AKeyName: UnicodeString;
  AKeyExpr: TJSNode; AIsStatic: Boolean; AValue: TJSFunctionNode;
  AFieldInit: TJSNode; ABodyBlock: TJSBlockStatement);
begin
  inherited Create(nkClassElement, ALine, AColumn);
  ElementKind := AElementKind;
  KeyName := AKeyName;
  KeyExpr := AKeyExpr;
  IsStatic := AIsStatic;
  Value := AValue;
  FieldInit := AFieldInit;
  BodyBlock := ABodyBlock;
end;

constructor TJSClassNode.Create(ALine, AColumn: Integer;
  const AName: UnicodeString; AIsDeclaration: Boolean);
begin
  inherited Create(nkClass, ALine, AColumn);
  Name := AName;
  SuperClass := nil;
  Elements := TJSNodeList.Create;
  IsDeclaration := AIsDeclaration;
  HasExplicitConstructor := False;
end;

destructor TJSClassNode.Destroy;
begin
  Elements.Free;
  inherited Destroy;
end;

constructor TJSSequenceExpression.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkSequence, ALine, AColumn);
  Expressions := TJSNodeList.Create;
end;

destructor TJSSequenceExpression.Destroy;
begin
  Expressions.Free;
  inherited Destroy;
end;

constructor TJSUnaryExpression.Create(ALine, AColumn: Integer;
  const AOperator: UnicodeString; AArgument: TJSNode);
begin
  inherited Create(nkUnary, ALine, AColumn);
  Op := AOperator;
  Argument := AArgument;
end;

constructor TJSYieldExpression.Create(ALine, AColumn: Integer;
  AArgument: TJSNode; ADelegate: Boolean);
begin
  inherited Create(nkYield, ALine, AColumn);
  Argument := AArgument;
  Delegate := ADelegate;
end;

constructor TJSAwaitExpression.Create(ALine, AColumn: Integer;
  AArgument: TJSNode);
begin
  inherited Create(nkAwait, ALine, AColumn);
  Argument := AArgument;
end;

constructor TJSBinaryExpression.Create(ALine, AColumn: Integer;
  const AOperator: UnicodeString; ALeft, ARight: TJSNode);
begin
  inherited Create(nkBinary, ALine, AColumn);
  Op := AOperator;
  Left := ALeft;
  Right := ARight;
end;

constructor TJSLogicalExpression.Create(ALine, AColumn: Integer;
  const AOperator: UnicodeString; ALeft, ARight: TJSNode);
begin
  inherited Create(nkLogical, ALine, AColumn);
  Op := AOperator;
  Left := ALeft;
  Right := ARight;
end;

constructor TJSAssignmentExpression.Create(ALine, AColumn: Integer;
  const AOperator: UnicodeString; ALeft, ARight: TJSNode);
begin
  inherited Create(nkAssignment, ALine, AColumn);
  Op := AOperator;
  Left := ALeft;
  Right := ARight;
end;

constructor TJSConditionalExpression.Create(ALine, AColumn: Integer;
  ATest, AConsequent, AAlternate: TJSNode);
begin
  inherited Create(nkConditional, ALine, AColumn);
  Test := ATest;
  Consequent := AConsequent;
  Alternate := AAlternate;
end;

constructor TJSUpdateExpression.Create(ALine, AColumn: Integer;
  const AOperator: UnicodeString; AArgument: TJSNode; APrefix: Boolean);
begin
  inherited Create(nkUpdate, ALine, AColumn);
  Op := AOperator;
  Argument := AArgument;
  Prefix := APrefix;
end;

constructor TJSCallExpression.Create(ALine, AColumn: Integer; ACallee: TJSNode);
begin
  inherited Create(nkCall, ALine, AColumn);
  Callee := ACallee;
  ParenNewline := False;
  TrailingComma := False;
  Arguments := TJSNodeList.Create;
  Optional := False;
end;

destructor TJSCallExpression.Destroy;
begin
  Arguments.Free;
  inherited Destroy;
end;

constructor TJSNewExpression.Create(ALine, AColumn: Integer; ACallee: TJSNode);
begin
  inherited Create(nkNew, ALine, AColumn);
  Callee := ACallee;
  Arguments := TJSNodeList.Create;
end;

destructor TJSNewExpression.Destroy;
begin
  Arguments.Free;
  inherited Destroy;
end;

function TJSStringPartList.PartAt(AIndex: Integer): TJSStringPart;
begin
  Result := TJSStringPart(Items[AIndex]);
end;

procedure TJSStringPartList.AddPart(const AText: UnicodeString);
var
  P: TJSStringPart;
begin
  P := TJSStringPart.Create;
  P.Text := AText;
  inherited Add(Pointer(P));
end;

destructor TJSStringPartList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TJSStringPart(Items[I]).Free;
  inherited Destroy;
end;

constructor TJSTemplateLiteral.Create(ALine, AColumn: Integer);
begin
  inherited Create(nkTemplate, ALine, AColumn);
  Quasis := TJSStringPartList.Create;
  Raws := TJSStringPartList.Create;
  Expressions := TJSNodeList.Create;
end;

destructor TJSTemplateLiteral.Destroy;
begin
  Expressions.Free;
  Raws.Free;
  Quasis.Free;
  inherited Destroy;
end;

constructor TJSTaggedTemplateExpression.Create(ALine, AColumn: Integer;
  ATag: TJSNode; ATemplate: TJSTemplateLiteral);
begin
  inherited Create(nkTaggedTemplate, ALine, AColumn);
  Tag := ATag;
  Template := ATemplate;
end;

constructor TJSSpreadExpression.Create(ALine, AColumn: Integer;
  AArgument: TJSNode);
begin
  inherited Create(nkSpread, ALine, AColumn);
  Argument := AArgument;
end;

constructor TJSMemberExpression.Create(ALine, AColumn: Integer;
  AObjectExpr, APropertyExpr: TJSNode; AComputed: Boolean);
begin
  inherited Create(nkMember, ALine, AColumn);
  ObjectExpr := AObjectExpr;
  PropertyExpr := APropertyExpr;
  Computed := AComputed;
  Optional := False;
end;

constructor TJSPrivateInExpression.Create(ALine, AColumn: Integer;
  const AName: UnicodeString; AObjectExpr: TJSNode);
begin
  inherited Create(nkPrivateIn, ALine, AColumn);
  Name := AName;
  ObjectExpr := AObjectExpr;
end;

end.
