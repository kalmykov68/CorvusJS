unit jsast;
{$mode objfpc}{$H+}

{ jsast — синтаксическое дерево ES5.1 и ES6-подмножества.
  Назначение: классы узлов AST для операторов, выражений, функций, объектов,
  массивов, классов, spread, binding patterns, optional chaining
  (`TJSMemberExpression.Optional`/`TJSCallExpression.Optional`,
  `JSHasOptionalChain`), generator-выражений (`TJSYieldExpression`,
  `TJSFunctionNode.IsGenerator`), `await` (`TJSAwaitExpression`,
  `TJSFunctionNode.IsAsync`), dynamic `import()`/`import.meta`
  `TJSImportExpression`/`TJSImportMetaExpression`, options/attributes) и module items
  (`TJSImportDeclaration`/`TJSExportDeclaration`, `TJSProgram.IsModule`),
  `JSHasArguments` для ContainsArguments class early errors,
  строковые ModuleExportName, `export * as` (`StarExportName`) и
  namespace-импорты (`IsNamespace`), синтетический `TJSDestructCloseNode` и
  `TrailingComma` у array/object literal; `TJSStringPart.IsUndefined` представляет
  cooked=undefined для части tagged template с invalid escape.
  Устройство: каждый узел — класс с Kind, позицией в исходнике и флагами;
  списки детей — TJSNodeList (наследник TList); TJSProgram владеет ареной узлов
  и освобождает всё дерево в Destroy, не полагаясь на рекурсивное владение.
  Связи: создаётся jsparser, обходится jscompiler; сам AST не исполняется.
  EN: Purpose: AST node classes for statements, expressions, functions, objects,
  EN: arrays, classes, spread, binding patterns and optional chaining
  EN: (`TJSMemberExpression.Optional`/`TJSCallExpression.Optional`,
  EN: `JSHasOptionalChain`), dynamic `import()`/`import.meta` with attributes/
  EN: options, `JSHasArguments` for ContainsArguments class early errors, plus import/export module items (`IsModule`, string
  ModuleExportName, `export * as`, namespace import flag) and `TJSProgram.IsModule`.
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
    // True для cooked-части tagged template с invalid escape (TV = undefined).
    // EN: True for a cooked part of a tagged template with an invalid escape
    // (TV = undefined).
    IsUndefined: Boolean;
  end;

  TJSStringPartList = class(TList)
  public
    function PartAt(AIndex: Integer): TJSStringPart;
    procedure AddPart(const AText: UnicodeString);
    procedure AddUndefinedPart;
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
    IsProtoSetter: Boolean;
    constructor Create(ALine, AColumn: Integer; const AKeyName: UnicodeString;
      AObjKind: TJSObjectPropertyKind; AValue: TJSNode;
      AKeyExpr: TJSNode = nil; AIsMethod: Boolean = False);
  end;

  TJSImportSpecifier = class(TJSNode)
  public
    ImportedName: UnicodeString;
    LocalName: UnicodeString;
    IsNamespace: Boolean;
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
    LocalIsString: Boolean;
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
    // `export * as name from "mod"`: имя namespace-экспорта ('' для `export *`).
    // EN: `export * as name from "mod"`: namespace export name ('' for `export *`).
    StarExportName: UnicodeString;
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
    // Function node represents a method/accessor definition: property name is
    // not a strict binding identifier (reserved words/eval/arguments allowed).
    // EN: Method/accessor definition; property name is not a strict binding
    // identifier (reserved words/eval/arguments allowed).
    IsMethod: Boolean;
    // Точный исходный срез функции/MethodDefinition (для Function.prototype.toString).
    // EN: Exact source slice of the function/MethodDefinition (for Function.prototype.toString).
    SourceText: UnicodeString;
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
    // Точный исходный срез всего класса от `class` до закрывающей `}`.
    // EN: Exact source slice of the whole class from `class` to the closing `}`.
    SourceText: UnicodeString;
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

// Static semantics ContainsArguments: true, если в выражении/теле есть
// IdentifierReference с именем arguments. Обычные function forms — граница
// (у них свой arguments), arrow functions и computed class keys/field
// initializers обходятся.
// EN: ContainsArguments static semantics: true when an IdentifierReference
// named arguments occurs. Ordinary function forms are a boundary (they own
// arguments); arrow functions and computed class keys/field initializers are
// traversed.
function JSHasArguments(ANode: TJSNode): Boolean;

implementation

constructor TJSNode.Create(AKind: TJSNodeKind; ALine, AColumn: Integer);
begin
  inherited Create;
  Kind := AKind;
  Line := ALine;
  Column := AColumn;
  Parenthesized := False;
end;

function JSNodeListHasArguments(AList: TJSNodeList): Boolean; forward;
function JSPatternHasArguments(ANode: TJSNode): Boolean; forward;

function JSNodeListHasArguments(AList: TJSNodeList): Boolean;
var
  I: Integer;
begin
  Result := False;
  if AList = nil then
    Exit;
  for I := 0 to AList.Count - 1 do
    if JSHasArguments(AList.NodeAt(I)) then
      Exit(True);
end;

// Binding-паттерн: имена binding-ов не являются IdentifierReference, но
// defaults/computed keys/rest-аргументы могут содержать arguments.
// EN: Binding pattern: binding names are not IdentifierReferences, but
// defaults/computed keys/rest arguments may contain arguments.
function JSPatternHasArguments(ANode: TJSNode): Boolean;
var
  I: Integer;
  P: TJSPropertyNode;
begin
  Result := False;
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkIdentifier:
      Exit(False);
    nkArrayLiteral:
      for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
        if JSPatternHasArguments(TJSArrayLiteral(ANode).Elements.NodeAt(I)) then
          Exit(True);
    nkObjectLiteral:
      for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
      begin
        P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
        if (P.KeyExpr <> nil) and JSHasArguments(P.KeyExpr) then
          Exit(True);
        if JSPatternHasArguments(P.Value) then
          Exit(True);
      end;
    nkSpread:
      Exit(JSPatternHasArguments(TJSSpreadExpression(ANode).Argument));
    nkAssignment:
      Exit(JSHasArguments(TJSAssignmentExpression(ANode).Right));
  else
    Result := JSHasArguments(ANode);
  end;
end;

function JSHasArguments(ANode: TJSNode): Boolean;
var
  I: Integer;
  P: TJSPropertyNode;
begin
  Result := False;
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkIdentifier:
      Exit(TJSIdentifier(ANode).Name = 'arguments');
    nkProgram:
      Exit(JSNodeListHasArguments(TJSProgram(ANode).Body));
    nkBlock:
      Exit(JSNodeListHasArguments(TJSBlockStatement(ANode).Body));
    nkVarStatement:
      for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
      begin
        if TJSVariableStatement(ANode).Declarations.NodeAt(I).Kind =
          nkVariableDeclarator then
        begin
          if JSHasArguments(TJSVariableDeclarator(
            TJSVariableStatement(ANode).Declarations.NodeAt(I)).Init) then
            Exit(True);
          if JSPatternHasArguments(TJSVariableDeclarator(
            TJSVariableStatement(ANode).Declarations.NodeAt(I)).Target) then
            Exit(True);
        end;
      end;
    nkExpressionStatement:
      Exit(JSHasArguments(TJSExpressionStatement(ANode).Expression));
    nkIf:
      Exit(JSHasArguments(TJSIfStatement(ANode).Test) or
        JSHasArguments(TJSIfStatement(ANode).Consequent) or
        JSHasArguments(TJSIfStatement(ANode).Alternate));
    nkDoWhile:
      Exit(JSHasArguments(TJSDoWhileStatement(ANode).Body) or
        JSHasArguments(TJSDoWhileStatement(ANode).Test));
    nkWhile:
      Exit(JSHasArguments(TJSWhileStatement(ANode).Test) or
        JSHasArguments(TJSWhileStatement(ANode).Body));
    nkFor:
      Exit(JSHasArguments(TJSForStatement(ANode).Init) or
        JSHasArguments(TJSForStatement(ANode).Test) or
        JSHasArguments(TJSForStatement(ANode).Update) or
        JSHasArguments(TJSForStatement(ANode).Body));
    nkForIn:
      Exit(JSHasArguments(TJSForInStatement(ANode).Left) or
        JSHasArguments(TJSForInStatement(ANode).Right) or
        JSHasArguments(TJSForInStatement(ANode).Body));
    nkReturn:
      Exit(JSHasArguments(TJSReturnStatement(ANode).Argument));
    nkWith:
      Exit(JSHasArguments(TJSWithStatement(ANode).ObjectExpr) or
        JSHasArguments(TJSWithStatement(ANode).Body));
    nkSwitch:
      begin
        if JSHasArguments(TJSSwitchStatement(ANode).Discriminant) then
          Exit(True);
        for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
          if JSHasArguments(TJSSwitchStatement(ANode).Cases.NodeAt(I)) then
            Exit(True);
      end;
    nkSwitchCase:
      begin
        if JSHasArguments(TJSSwitchCase(ANode).Test) then
          Exit(True);
        Exit(JSNodeListHasArguments(TJSSwitchCase(ANode).Statements));
      end;
    nkThrow:
      Exit(JSHasArguments(TJSThrowStatement(ANode).Argument));
    nkTry:
      begin
        if JSHasArguments(TJSTryStatement(ANode).Block) then
          Exit(True);
        if JSPatternHasArguments(TJSTryStatement(ANode).CatchTarget) then
          Exit(True);
        if JSHasArguments(TJSTryStatement(ANode).CatchBlock) then
          Exit(True);
        if JSHasArguments(TJSTryStatement(ANode).FinallyBlock) then
          Exit(True);
      end;
    nkLabeled:
      Exit(JSHasArguments(TJSLabeledStatement(ANode).Body));
    nkClass:
      begin
        if JSHasArguments(TJSClassNode(ANode).SuperClass) then
          Exit(True);
        for I := 0 to TJSClassNode(ANode).Elements.Count - 1 do
        begin
          if TJSClassNode(ANode).Elements.NodeAt(I).Kind = nkClassElement then
          begin
            if JSHasArguments(TJSClassElement(
              TJSClassNode(ANode).Elements.NodeAt(I)).KeyExpr) then
              Exit(True);
            if JSHasArguments(TJSClassElement(
              TJSClassNode(ANode).Elements.NodeAt(I)).FieldInit) then
              Exit(True);
            if JSHasArguments(TJSClassElement(
              TJSClassNode(ANode).Elements.NodeAt(I)).BodyBlock) then
              Exit(True);
          end;
        end;
      end;
    nkFunction:
      begin
        // Обычные function forms имеют собственный arguments; стрелки
        // лексически наследуют arguments и обходятся.
        // EN: Ordinary function forms own arguments; arrows lexically inherit
        // arguments and are traversed.
        if not TJSFunctionNode(ANode).IsArrow then
          Exit(False);
        for I := 0 to TJSFunctionNode(ANode).Params.Count - 1 do
          if JSPatternHasArguments(TJSFunctionNode(ANode).Params.NodeAt(I)) then
            Exit(True);
        Exit(JSHasArguments(TJSFunctionNode(ANode).Body));
      end;
    nkArrayLiteral:
      Exit(JSNodeListHasArguments(TJSArrayLiteral(ANode).Elements));
    nkObjectLiteral:
      for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
      begin
        P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
        if (P.KeyExpr <> nil) and JSHasArguments(P.KeyExpr) then
          Exit(True);
        if JSHasArguments(P.Value) then
          Exit(True);
      end;
    nkProperty:
      begin
        P := TJSPropertyNode(ANode);
        Exit(((P.KeyExpr <> nil) and JSHasArguments(P.KeyExpr)) or
          JSHasArguments(P.Value));
      end;
    nkSequence:
      Exit(JSNodeListHasArguments(TJSSequenceExpression(ANode).Expressions));
    nkUnary:
      Exit(JSHasArguments(TJSUnaryExpression(ANode).Argument));
    nkUpdate:
      Exit(JSHasArguments(TJSUpdateExpression(ANode).Argument));
    nkYield:
      Exit(JSHasArguments(TJSYieldExpression(ANode).Argument));
    nkAwait:
      Exit(JSHasArguments(TJSAwaitExpression(ANode).Argument));
    nkBinary:
      Exit(JSHasArguments(TJSBinaryExpression(ANode).Left) or
        JSHasArguments(TJSBinaryExpression(ANode).Right));
    nkLogical:
      Exit(JSHasArguments(TJSLogicalExpression(ANode).Left) or
        JSHasArguments(TJSLogicalExpression(ANode).Right));
    nkAssignment:
      Exit(JSHasArguments(TJSAssignmentExpression(ANode).Left) or
        JSHasArguments(TJSAssignmentExpression(ANode).Right));
    nkConditional:
      Exit(JSHasArguments(TJSConditionalExpression(ANode).Test) or
        JSHasArguments(TJSConditionalExpression(ANode).Consequent) or
        JSHasArguments(TJSConditionalExpression(ANode).Alternate));
    nkCall:
      begin
        if JSHasArguments(TJSCallExpression(ANode).Callee) then
          Exit(True);
        Exit(JSNodeListHasArguments(TJSCallExpression(ANode).Arguments));
      end;
    nkNew:
      begin
        if JSHasArguments(TJSNewExpression(ANode).Callee) then
          Exit(True);
        Exit(JSNodeListHasArguments(TJSNewExpression(ANode).Arguments));
      end;
    nkMember:
      begin
        if JSHasArguments(TJSMemberExpression(ANode).ObjectExpr) then
          Exit(True);
        if TJSMemberExpression(ANode).Computed and
          JSHasArguments(TJSMemberExpression(ANode).PropertyExpr) then
          Exit(True);
      end;
    nkSpread:
      Exit(JSHasArguments(TJSSpreadExpression(ANode).Argument));
    nkPrivateIn:
      Exit(JSHasArguments(TJSPrivateInExpression(ANode).ObjectExpr));
    nkTemplate:
      Exit(JSNodeListHasArguments(TJSTemplateLiteral(ANode).Expressions));
    nkTaggedTemplate:
      Exit(JSHasArguments(TJSTaggedTemplateExpression(ANode).Tag) or
        JSHasArguments(TJSTaggedTemplateExpression(ANode).Template));
    nkImportExpression:
      Exit(JSHasArguments(TJSImportExpression(ANode).Source) or
        JSHasArguments(TJSImportExpression(ANode).Options));
  else
    Result := False;
  end;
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
  IsProtoSetter := False;
end;

constructor TJSImportSpecifier.Create(ALine, AColumn: Integer;
  const AImportedName, ALocalName: UnicodeString);
begin
  inherited Create(nkImportSpecifier, ALine, AColumn);
  ImportedName := AImportedName;
  LocalName := ALocalName;
  IsNamespace := False;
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
  LocalIsString := False;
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
  StarExportName := '';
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
  IsMethod := False;
  SourceText := '';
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
  SourceText := '';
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

// Добавляет часть с cooked=undefined (tagged template invalid escape);
// Text остаётся пустым, а raw хранится в параллельном списке Raws.
// EN: Adds a part with cooked=undefined (tagged template invalid escape);
// Text remains empty while raw is stored in the parallel Raws list.
procedure TJSStringPartList.AddUndefinedPart;
var
  P: TJSStringPart;
begin
  P := TJSStringPart.Create;
  P.Text := '';
  P.IsUndefined := True;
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
