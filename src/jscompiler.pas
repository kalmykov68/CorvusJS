unit jscompiler;
{$mode objfpc}{$H+}

{ jscompiler — компилятор AST в байт-код. / Compiler from AST to bytecode.
  Назначение: обход TJSProgram/TJSNode и генерация TJSFunctionProto для VM;
  module goal пропускает top-level lexical scope, экспортирует function-init
  metadata, поддерживает block function hoisting и компилирует dynamic
  `import()`/`import.meta` в opImport/opImportMeta с module specifier-ом и
  options для import attributes.
  EN: the module goal also compiles dynamic `import()`/`import.meta` into
  opImport/opImportMeta with the owning module specifier.
  EN: Purpose: walks TJSProgram/TJSNode and generates TJSFunctionProto for the
  VM; the module goal skips the top-level lexical scope, records function-init
  metadata, and handles block function hoisting.
  Устройство: эмитит инструкции через TJSChunk, интернирует имена в
  TJSHeap.Names и кладёт NameId в ckName; собирает hoisting var/function,
  патчит прямые и обратные переходы, компилирует циклы, switch, for-in, with,
  try/catch/finally (finally дублируется инлайн на путях return/break/continue);
  создаёт вложенные прототипы функций, lexical scopes для let/const, lowering
  классов/arrows/генераторов (`opGeneratorStart`/`opYield`/`opYieldStar`,
  return-путь через активные finally) и async (`opAwait`, `IsAsync`),
  раздельные parameter/body/variable environments, eval var bindings,
  function name inference (static/dynamic/computed), parameter prologue/
  pattern-binding, уникальные private
  storage/brand-ключи и lexical private-scope; экспортирует private mapping в
  прототип для debug eval; проксирует ошибки через EJSCompileError.
  Identifier-assignment/update в функциях без with/direct eval компилируются
  через opLoadName/opStoreName или fused update-opcodes; dynamic scope
  определяется pre-scan-ом AST. Bitwise-литералы справа от &/| используют
  opBitAndConst/opBitOrConst. Простые функции без замыканий/динамики
  компилируют locals и params в frame slots (opLoadSlot/opStoreSlot).
  Флаг NeedsArguments выставляется при компиляции обращений к arguments;
  arrow-функции наследуют owner внешней non-arrow функции. ES2019–ES2021:
  optional catch binding без пустого окружения; `??` через dup/load_null/eq;
  логические присваивания с однократным LHS-reference; optional chaining
  через chain-context с режимами value/callee/delete и общими патчами конца
  цепочки. Деструктуризация использует iterator protocol (opDestruct*,
  IteratorClose на normal/abrupt путях), object rest копирует оставшиеся
  enumerable-свойства, super-цели разрешены в assignment patterns; static
  field initializer компилируется в скрытую функцию с HomeObject=class
  (instance fields — HomeObject=prototype); using
  поддержан в for-head/for-of с disposal в нужный момент.
  EN: Design: emits instructions via TJSChunk, interns names in TJSHeap.Names and stores NameId in ckName;
  EN: collects var/function hoisting, patches forward/back jumps, compiles loops/switch/for-in/with/
  EN: try/catch/finally (finally is inlined on return/break/continue paths); creates nested function protos,
  EN: lexical scopes for let/const, class/arrow lowering, parameter prologue/pattern binding, unique private
  EN: storage/brand keys and lexical private scope; exports private mapping for debug eval; wraps errors as EJSCompileError.
  EN: Identifier assignment/update in functions without with/direct eval uses opLoadName/opStoreName or fused
  EN: update opcodes; dynamic scope is detected by AST pre-scan. Bitwise literals on &/| right side use const opcodes.
  EN: Simple functions without closures/dynamics compile locals/params to frame slots (opLoadSlot/opStoreSlot).
  EN: NeedsArguments is set when compiling `arguments` access; arrows inherit outer non-arrow owner.
  EN: ES2019–ES2021: optional catch binding without an empty environment; `??` via dup/load_null/eq;
  EN: logical assignment with a single LHS reference; optional chaining via chain contexts with
  EN: value/callee/delete modes and shared end patches.
  Владение: CompileProgram/CompileFunctionNode возвращают owned-прототип;
  TJSChunk.AddFunction забирает владение вложенным прототипом.
  EN: Ownership: CompileProgram/CompileFunctionNode return an owned proto; TJSChunk.AddFunction takes ownership of nested proto.
  Связи: использует jsast, jsopcode и jscore; результат исполняет jsvm.
  EN: Links: uses jsast, jsopcode and jscore; result is executed by jsvm. }

interface

uses
  SysUtils, Classes, jsast, jscore, jsopcode;

type
  EJSCompileError = class(Exception)
  private
    FLine: Integer;
    FColumn: Integer;
  public
    constructor Create(const AMessage: AnsiString; ALine, AColumn: Integer);
    property Line: Integer read FLine;
    property Column: Integer read FColumn;
  end;

  TJSNameEntry = class
  public
    Name: UnicodeString;
    IsConst: Boolean;
  end;

  TJSNameList = class(TList)
  public
    function NameAt(AIndex: Integer): UnicodeString;
    function IsConstAt(AIndex: Integer): Boolean;
    function HasName(const AName: UnicodeString): Boolean;
    procedure AddUnique(const AName: UnicodeString);
    procedure AddLexical(const AName: UnicodeString; AIsConst: Boolean);
  end;

  TJSBindingMode = (bmInitialize, bmStore, bmAssign);
  TJSChainMode = (cmValue, cmCallee, cmDelete);

  TJSCompiler = class
  private
    FHeap: TJSHeap;
    FProto: TJSFunctionProto;
    // Прототип ближайшей non-arrow функции, которой принадлежит arguments.
    // Для arrow он наследуется от родителя; для program/обычной функции
    // совпадает с FProto либо равен nil на верхнем уровне.
    // EN: Prototype of the nearest non-arrow function owning arguments. For arrows it is inherited
    // EN: from parent; for program/ordinary function it matches FProto or is nil at top level.
    // EN: Prototype of the nearest non-arrow function owning arguments. For arrows it is inherited
    // EN: from parent; for program/ordinary function it matches FProto or is nil at top level.
    // EN: Prototype of the nearest non-arrow function owning arguments. For arrows it is inherited
    // EN: from parent; for program/ordinary function it matches FProto or is nil at top level.
    FArgumentsOwner: TJSFunctionProto;
    FSlotNames: TJSNameList;
    FEnableLocalSlots: Boolean;
    FIsModule: Boolean;
    FCompletionStoreSlot: Boolean;
    FCompletionEmitted: Boolean;
    FSourceName: UnicodeString;
    FLoops: TList;
    FFinallyStack: TList;
    FCurrentFinallyErrorName: UnicodeString;
    FLabelStack: TStringList;
    FTempCounter: Integer;
    FClassKeyCounter: Integer;
    FPrivateNames: TList;
    FPrivateBrand: UnicodeString;
    FScopeDepth: Integer;
    FIsEvalCode: Boolean;
    FBodyVarEnvActive: Boolean;
    function Here: Integer;
    procedure Emit(AOp: TJSOPCode; AOperand: Integer = 0);
    function EmitJump(AOp: TJSOPCode): Integer;
    procedure Patch(APosition, AValue: Integer);
    procedure AddPatch(AList: TList; APosition: Integer);
    procedure PatchAll(AList: TList; ATarget: Integer);
    function AddName(const AName: UnicodeString): Integer;
    function AddValue(AValue: TJSValue): Integer;
    procedure CollectHoists(ANode: TJSNode; ANames: TList; AFuncs: TList);
    procedure CollectTopLevelFunctions(ABody: TJSNodeList; AFuncs: TList);
    procedure CollectDirectFunctions(ABody: TJSNodeList; AFuncs: TList);
    function HasDirectFunctions(ABody: TJSNodeList): Boolean;
    procedure EmitDirectFunctionHoists(ABody: TJSNodeList);
    procedure CollectPatternNames(ANode: TJSNode; ANames: TJSNameList;
      AIsConst: Boolean);
    procedure PushPrivateClass(ANode: TJSClassNode);
    procedure PopPrivateClass(ACount: Integer;
      const ASavedBrand: UnicodeString);
    procedure CopyPrivateState(ACompiler: TJSCompiler);
    function PrivateTarget(const AName: UnicodeString;
      ALine, AColumn: Integer): UnicodeString;
    function ClassHasPrivate(ANode: TJSClassNode; AStatic: Boolean): Boolean;
    procedure CompilePattern(ANode: TJSNode; AMode: TJSBindingMode);
    procedure CompileArrayPattern(ANode: TJSNode; AMode: TJSBindingMode);
    procedure CompileObjectPattern(ANode: TJSNode; AMode: TJSBindingMode);
    procedure EmitPatternTargetRef(ANode: TJSNode; AMode: TJSBindingMode);
    procedure EmitPatternTargetStore(ANode: TJSNode; AMode: TJSBindingMode;
      APrepared: Boolean);
    procedure EmitPatternDefaultIfAny(ANode: TJSNode);
    procedure CompileForUsingInit(ANode: TJSForStatement);
    procedure CompileLoopUsingBody(ABody: TJSNode;
      const AHiddenName: UnicodeString; AIsAwait: Boolean);
    procedure EmitParameterInitializers(AFunction: TJSFunctionNode);
    function ParamsAreSimple(AFunction: TJSFunctionNode): Boolean;
    function FunctionParamLength(AFunction: TJSFunctionNode): Integer;
    procedure EmitPrologue(ABody: TJSNodeList);
    procedure EmitVarDeclarations(ABody: TJSNodeList);
    procedure EmitFunctionHoists(ABody: TJSNodeList);
    procedure CompileStatements(ABody: TJSNodeList);
    procedure CompileStatementsFrom(ABody: TJSNodeList; AStart: Integer);
    procedure CompileUsingStatement(ABody: TJSNodeList; AIndex: Integer);
    procedure CompileUsingDecl(ABody: TJSNodeList; AIndex, ADeclIndex: Integer);
    procedure CompileUsingTry(ABody: TJSNodeList; const AHiddenName: UnicodeString;
      AIsAwait: Boolean);
    procedure CompileUsingDispose(ANode: TJSUsingDisposeStatement);
    procedure CompileStatement(ANode: TJSNode);
    procedure CompileExportDeclaration(ANode: TJSExportDeclaration);
    procedure CollectLexicalDecls(ABody: TJSNodeList; ANames: TJSNameList);
    function BeginLexicalScope(ABody: TJSNodeList): Boolean;
    procedure EndLexicalScope(AUsed: Boolean);
    procedure EmitPopScopes(ATargetDepth: Integer);
    procedure CompileLexicalStatement(ANode: TJSVariableStatement);
    procedure CompileClassNode(ANode: TJSClassNode; AAsStatement: Boolean;
      const AInferredName: UnicodeString = '');
    function CompileClassFieldInitializer(ANode: TJSClassNode;
      AKeyPrefix: Integer): TJSFunctionProto;
    function CompileStaticBlock(AElement: TJSClassElement): TJSFunctionProto;
    function CompileStaticFieldInitializer(ANode: TJSClassNode;
      AKeyPrefix, AIndex: Integer): TJSFunctionProto;
    procedure CompileExpression(ANode: TJSNode);
    procedure CompileExpressionNamed(ANode: TJSNode;
      const AName: UnicodeString);
    function IsAnonymousFunctionDefinitionNode(ANode: TJSNode): Boolean;
    function NodeContainsParameterExpression(ANode: TJSNode): Boolean;
    function HasParameterExpressions(AFunction: TJSFunctionNode): Boolean;
    procedure CompileYield(ANode: TJSYieldExpression);
    procedure CompileAwait(ANode: TJSAwaitExpression);
    procedure CompileBinary(ANode: TJSBinaryExpression);
    procedure CompileLogical(ANode: TJSLogicalExpression);
    procedure CompileAssignment(ANode: TJSAssignmentExpression);
    procedure CompileLogicalAssignment(ANode: TJSAssignmentExpression);
    procedure CompileUpdate(ANode: TJSUpdateExpression);
    procedure CompileCall(ANode: TJSCallExpression);
    function IsTailCallCandidate(ANode: TJSNode): Boolean;
    procedure CompileTailCall(ANode: TJSCallExpression);
    procedure CompileNew(ANode: TJSNewExpression);
    procedure CompileMemberGet(ANode: TJSMemberExpression);
    procedure CompileChainValue(ANode: TJSNode);
    procedure CompileChainIsolatedValue(ANode: TJSNode);
    procedure CompileChainIsolatedCallee(ANode: TJSNode);
    procedure CompileChainCallee(ACallee: TJSNode; AJumps: TList;
      AShortCircuitTrue, AShortCircuitPair: Boolean);
    procedure CompileChainNode(ANode: TJSNode; AMode: TJSChainMode;
      AJumps: TList; AShortCircuitTrue, AShortCircuitPair: Boolean);
    procedure CompileDelete(ANode: TJSNode);
    procedure CompileArguments(AArgs: TJSNodeList);
    procedure CompileTemplateArray(AParts: TJSStringPartList);
    function ArgsHaveSpread(AArgs: TJSNodeList): Boolean;
    function NodeHasDynamicScope(ANode: TJSNode): Boolean;
    function ListHasDynamicScope(ANodes: TJSNodeList): Boolean;
    procedure NoteArgumentsUse;
    function SlotIndex(const AName: UnicodeString): Integer;
    function NodeAllowsLocalSlots(ANode: TJSNode): Boolean;
    function ListAllowsLocalSlots(ANodes: TJSNodeList): Boolean;
    procedure CompileArgArray(AArgs: TJSNodeList);
    function CompileFunctionNode(AFunction: TJSFunctionNode): TJSFunctionProto;
    function PushLoop(const ALabelName: UnicodeString): TObject;
    procedure PopLoop;
    function FindBreakLoop(const ALabelName: UnicodeString): TObject;
    function FindContinueLoop(const ALabelName: UnicodeString): TObject;
    procedure CompileBreak(ANode: TJSBreakStatement);
    procedure CompileContinue(ANode: TJSContinueStatement);
    procedure CompileWhile(ANode: TJSWhileStatement);
    procedure CompileDoWhile(ANode: TJSDoWhileStatement);
    procedure CompileFor(ANode: TJSForStatement);
    procedure CompileTry(ANode: TJSTryStatement);
    procedure CompileSwitch(ANode: TJSSwitchStatement);
    procedure CompileForIn(ANode: TJSForInStatement);
    procedure CompileForAwait(ANode: TJSForInStatement);
    procedure CompileForOf(ANode: TJSForInStatement);
    procedure CompileWithNode(ANode: TJSWithStatement);
    procedure CompileLabeled(ANode: TJSLabeledStatement);
    function IsIterationNode(ANode: TJSNode): Boolean;
    procedure CompileFinallyRethrow(ABody: TJSNode);
    procedure EmitActiveFinallys(ATargetDepth: Integer);
    procedure EmitIteratorExit(ATarget: TObject; AIncludeTarget: Boolean);
    procedure EmitAsyncIteratorClose(const AName: UnicodeString);
    procedure CompileForInLeft(ALeft: TJSNode);
    function MapBinaryOp(const AOp: UnicodeString): TJSOPCode;
    function MapCompoundOp(const AOp: UnicodeString): TJSOPCode;
  public
    constructor Create(AHeap: TJSHeap; const ASourceName: UnicodeString;
      AEnableLocalSlots: Boolean = True; AIsModule: Boolean = False);
    destructor Destroy; override;
    procedure ImportPrivateMappings(ASources, ATargets: TJSStringList);
    procedure ExportPrivateState;
    function CompileProgram(AProgram: TJSProgram): TJSFunctionProto;
    function CompileEvalProgram(AProgram: TJSProgram): TJSFunctionProto;
    function CompileModule(AProgram: TJSProgram): TJSFunctionProto;
  end;

implementation

type
  TLoopContext = class
  public
    BreakPatches: TList;
    ContinuePatches: TList;
    ContinueTarget: Integer;
    LabelName: UnicodeString;
    Labels: TStringList;
    IsLoop: Boolean;
    IsBreakable: Boolean;
    FinallyDepth: Integer;
    ScopeDepth: Integer;
    ContinueScopeDepth: Integer;
    PushesIterator: Boolean;
    IsForOf: Boolean;
    IsForAwait: Boolean;
    AsyncIteratorName: UnicodeString;
    constructor Create(const ALabelName: UnicodeString; AIsLoop: Boolean);
    destructor Destroy; override;
  end;

  TPrivateEntry = class
  public
    Source: UnicodeString;
    Target: UnicodeString;
  end;

constructor EJSCompileError.Create(const AMessage: AnsiString;
  ALine, AColumn: Integer);
begin
  inherited Create(AMessage);
  FLine := ALine;
  FColumn := AColumn;
end;

function TJSNameList.NameAt(AIndex: Integer): UnicodeString;
begin
  Result := TJSNameEntry(Items[AIndex]).Name;
end;

function TJSNameList.IsConstAt(AIndex: Integer): Boolean;
begin
  Result := TJSNameEntry(Items[AIndex]).IsConst;
end;

function TJSNameList.HasName(const AName: UnicodeString): Boolean;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if NameAt(I) = AName then
      Exit(True);
  Result := False;
end;

procedure TJSNameList.AddUnique(const AName: UnicodeString);
var
  E: TJSNameEntry;
begin
  if HasName(AName) then
    Exit;
  E := TJSNameEntry.Create;
  E.Name := AName;
  E.IsConst := False;
  inherited Add(Pointer(E));
end;

procedure TJSNameList.AddLexical(const AName: UnicodeString; AIsConst: Boolean);
var
  E: TJSNameEntry;
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if NameAt(I) = AName then
    begin
      if AIsConst then
        TJSNameEntry(Items[I]).IsConst := True;
      Exit;
    end;
  E := TJSNameEntry.Create;
  E.Name := AName;
  E.IsConst := AIsConst;
  inherited Add(Pointer(E));
end;

constructor TLoopContext.Create(const ALabelName: UnicodeString;
  AIsLoop: Boolean);
begin
  inherited Create;
  BreakPatches := TList.Create;
  ContinuePatches := TList.Create;
  Labels := TStringList.Create;
  ContinueTarget := -1;
  LabelName := ALabelName;
  IsLoop := AIsLoop;
  IsBreakable := AIsLoop;
  FinallyDepth := 0;
  ScopeDepth := 0;
  ContinueScopeDepth := 0;
  PushesIterator := False;
  IsForOf := False;
end;

destructor TLoopContext.Destroy;
begin
  BreakPatches.Free;
  ContinuePatches.Free;
  Labels.Free;
  inherited Destroy;
end;

constructor TJSCompiler.Create(AHeap: TJSHeap; const ASourceName: UnicodeString;
  AEnableLocalSlots: Boolean; AIsModule: Boolean = False);
begin
  inherited Create;
  FHeap := AHeap;
  FProto := nil;
  FArgumentsOwner := nil;
  FSlotNames := TJSNameList.Create;
  FEnableLocalSlots := AEnableLocalSlots;
  FIsModule := AIsModule;
  FCompletionStoreSlot := False;
  FCompletionEmitted := False;
  FSourceName := ASourceName;
  FLoops := TList.Create;
  FFinallyStack := TList.Create;
  FCurrentFinallyErrorName := '';
  FLabelStack := TStringList.Create;
  FTempCounter := 0;
  FClassKeyCounter := 0;
  FPrivateNames := TList.Create;
  FPrivateBrand := '';
  FScopeDepth := 0;
  FIsEvalCode := False;
  FBodyVarEnvActive := False;
end;

destructor TJSCompiler.Destroy;
var
  I: Integer;
begin
  if FProto <> nil then
    FProto.Release;
  for I := 0 to FLoops.Count - 1 do
    TLoopContext(FLoops[I]).Free;
  FLoops.Free;
  FFinallyStack.Free;
  FLabelStack.Free;
  for I := 0 to FPrivateNames.Count - 1 do
    TPrivateEntry(FPrivateNames[I]).Free;
  FPrivateNames.Free;
  for I := 0 to FSlotNames.Count - 1 do
    TJSNameEntry(FSlotNames[I]).Free;
  FSlotNames.Free;
  inherited Destroy;
end;

// Восстанавливает private-scope для debug expression из сохранённого
// прототипа кадра.
// EN: Restores private scope for debug expression from saved frame prototype.
// EN: Restores private scope for debug expression from saved frame prototype.
// EN: Restores private scope for debug expression from saved frame prototype.
procedure TJSCompiler.ImportPrivateMappings(ASources, ATargets: TJSStringList);
var
  I: Integer;
  E: TPrivateEntry;
begin
  for I := 0 to FPrivateNames.Count - 1 do
    TPrivateEntry(FPrivateNames[I]).Free;
  FPrivateNames.Clear;
  FPrivateBrand := '';
  if (ASources = nil) or (ATargets = nil) then
    Exit;
  for I := 0 to ASources.Count - 1 do
  begin
    E := TPrivateEntry.Create;
    E.Source := ASources.NameAt(I);
    E.Target := ATargets.NameAt(I);
    FPrivateNames.Add(Pointer(E));
  end;
end;

// Сохраняет lexical private mapping в прототип функции для DebugEvaluate
// после того, как compile-time scope уже раскручен.
// EN: Stores lexical private mapping in function prototype for DebugEvaluate after compile-time
// EN: scope has been unwound.
// EN: Stores lexical private mapping in function prototype for DebugEvaluate after compile-time
// EN: scope has been unwound.
// EN: Stores lexical private mapping in function prototype for DebugEvaluate after compile-time
// EN: scope has been unwound.
procedure TJSCompiler.ExportPrivateState;
var
  I: Integer;
  E: TPrivateEntry;
begin
  if FProto = nil then
    Exit;
  for I := 0 to FPrivateNames.Count - 1 do
  begin
    E := TPrivateEntry(FPrivateNames[I]);
    FProto.PrivateSources.AddName(E.Source);
    FProto.PrivateTargets.AddName(E.Target);
  end;
end;

// Текущее байтовое смещение в chunk-е; все переходы патчатся абсолютно.
// EN: Current byte offset in chunk; all jumps are patched absolutely.
// EN: Current byte offset in chunk; all jumps are patched absolutely.
// EN: Current byte offset in chunk; all jumps are patched absolutely.
function TJSCompiler.Here: Integer;
begin
  Result := FProto.Chunk.Position;
end;

procedure TJSCompiler.Emit(AOp: TJSOPCode; AOperand: Integer);
begin
  FProto.Chunk.Emit(AOp, AOperand);
end;

// Эмитит переход с нулевым операндом и возвращает позицию для Patch/PatchAll.
// EN: Emits a jump with zero operand and returns position for Patch/PatchAll.
// EN: Emits a jump with zero operand and returns position for Patch/PatchAll.
// EN: Emits a jump with zero operand and returns position for Patch/PatchAll.
function TJSCompiler.EmitJump(AOp: TJSOPCode): Integer;
begin
  Result := FProto.Chunk.Position;
  FProto.Chunk.Emit(AOp, 0);
end;

procedure TJSCompiler.Patch(APosition, AValue: Integer);
begin
  FProto.Chunk.Patch(APosition, AValue);
end;

// Списки патчей хранят абсолютные позиции как Pointer(PtrInt), чтобы не
// заводить отдельный класс для каждой ветви break/continue.
// EN: Patch lists store absolute positions as Pointer(PtrInt) to avoid a separate class for each
// EN: break/continue branch.
// EN: Patch lists store absolute positions as Pointer(PtrInt) to avoid a separate class for each
// EN: break/continue branch.
// EN: Patch lists store absolute positions as Pointer(PtrInt) to avoid a separate class for each
// EN: break/continue branch.
procedure TJSCompiler.AddPatch(AList: TList; APosition: Integer);
begin
  AList.Add(Pointer(PtrInt(APosition)));
end;

// Патчит все накопленные переходы на одну цель (конец цикла/switch).
// EN: Patches all accumulated jumps to one target (end of loop/switch).
// EN: Patches all accumulated jumps to one target (end of loop/switch).
// EN: Patches all accumulated jumps to one target (end of loop/switch).
procedure TJSCompiler.PatchAll(AList: TList; ATarget: Integer);
var
  I: Integer;
begin
  for I := 0 to AList.Count - 1 do
    Patch(PtrInt(AList[I]), ATarget);
end;

function TJSCompiler.AddName(const AName: UnicodeString): Integer;
begin
  Result := FProto.Chunk.AddName(AName, FHeap.Names.InternName(AName));
end;

function TJSCompiler.AddValue(AValue: TJSValue): Integer;
begin
  Result := FProto.Chunk.AddValue(AValue);
end;

// Собирает var-имена и function declarations по всему телу функции,
// включая вложенные блоки/циклы/try, но не входя в тела функций.
// EN: Collects var names and function declarations across the whole function body, including
// EN: nested blocks/loops/try, but not entering function bodies.
// EN: Collects var names and function declarations across the whole function body, including
// EN: nested blocks/loops/try, but not entering function bodies.
// EN: Collects var names and function declarations across the whole function body, including
// EN: nested blocks/loops/try, but not entering function bodies.
procedure TJSCompiler.CollectHoists(ANode: TJSNode; ANames, AFuncs: TList);
var
  I: Integer;
  N: TJSNode;
  D: TJSVariableDeclarator;
  Fn: TJSFunctionNode;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkVarStatement:
      if TJSVariableStatement(ANode).DeclarationKind = dkVar then
        for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
        begin
          D := TJSVariableDeclarator(TJSVariableStatement(ANode).Declarations.NodeAt(I));
          if D.Target <> nil then
            CollectPatternNames(D.Target, TJSNameList(ANames), False)
          else
            TJSNameList(ANames).AddUnique(D.Name);
        end;
    nkFunction:
      begin
        Fn := TJSFunctionNode(ANode);
        if Fn.IsDeclaration then
        begin
          // В module goal функции создаются module instantiation-ом; в
          // variable environment они не попадают.
          // EN: In module goal functions are created by module instantiation;
          // they do not enter the variable environment.
          if not FIsModule then
            TJSNameList(ANames).AddUnique(Fn.Name);
          AFuncs.Add(Pointer(Fn));
        end;
      end;
    nkBlock:
      for I := 0 to TJSBlockStatement(ANode).Body.Count - 1 do
        Self.CollectHoists(TJSBlockStatement(ANode).Body.NodeAt(I), ANames, AFuncs);
    nkIf:
      begin
        Self.CollectHoists(TJSIfStatement(ANode).Consequent, ANames, AFuncs);
        Self.CollectHoists(TJSIfStatement(ANode).Alternate, ANames, AFuncs);
      end;
    nkDoWhile:
      Self.CollectHoists(TJSDoWhileStatement(ANode).Body, ANames, AFuncs);
    nkWhile:
      Self.CollectHoists(TJSWhileStatement(ANode).Body, ANames, AFuncs);
    nkFor:
      begin
        N := TJSForStatement(ANode).Init;
        if (N <> nil) and (N.Kind = nkVarStatement) and
          (TJSVariableStatement(N).DeclarationKind = dkVar) then
          Self.CollectHoists(N, ANames, AFuncs);
        Self.CollectHoists(TJSForStatement(ANode).Body, ANames, AFuncs);
      end;
    nkForIn:
      begin
        N := TJSForInStatement(ANode).Left;
        if (N <> nil) and (N.Kind = nkVarStatement) and
          (TJSVariableStatement(N).DeclarationKind = dkVar) then
          Self.CollectHoists(N, ANames, AFuncs);
        Self.CollectHoists(TJSForInStatement(ANode).Body, ANames, AFuncs);
      end;
    nkWith:
      Self.CollectHoists(TJSWithStatement(ANode).Body, ANames, AFuncs);
    nkSwitch:
      for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
      begin
        N := TJSSwitchStatement(ANode).Cases.NodeAt(I);
        Self.CollectHoists(N, ANames, AFuncs);
      end;
    nkSwitchCase:
      for I := 0 to TJSSwitchCase(ANode).Statements.Count - 1 do
        Self.CollectHoists(TJSSwitchCase(ANode).Statements.NodeAt(I), ANames, AFuncs);
    nkTry:
      begin
        Self.CollectHoists(TJSTryStatement(ANode).Block, ANames, AFuncs);
        Self.CollectHoists(TJSTryStatement(ANode).CatchBlock, ANames, AFuncs);
        Self.CollectHoists(TJSTryStatement(ANode).FinallyBlock, ANames, AFuncs);
      end;
    nkLabeled:
      Self.CollectHoists(TJSLabeledStatement(ANode).Body, ANames, AFuncs);
    nkExportNamed, nkExportDefault:
      if TJSExportDeclaration(ANode).Declaration <> nil then
        Self.CollectHoists(TJSExportDeclaration(ANode).Declaration,
          ANames, AFuncs);
  end;
end;

// Ищет with/direct eval в выражениях текущей функции. Тела вложенных
// функций и class-методов/field initializer-ов пропускаются: у них своё
// окружение, поэтому их eval не может перенацелить identifier-LHS снаружи.
// EN: Looks for with/direct eval in current function expressions. Nested function bodies and
// EN: class methods/field initializers are skipped: they have their own environment, so their
// EN: eval cannot retarget an outer identifier LHS.
// EN: Looks for with/direct eval in current function expressions. Nested function bodies and
// EN: class methods/field initializers are skipped: they have their own environment, so their
// EN: eval cannot retarget an outer identifier LHS.
// EN: Looks for with/direct eval in current function expressions. Nested function bodies and
// EN: class methods/field initializers are skipped: they have their own environment, so their
// EN: eval cannot retarget an outer identifier LHS.
function TJSCompiler.ListHasDynamicScope(ANodes: TJSNodeList): Boolean;
var
  I: Integer;
begin
  Result := False;
  if ANodes = nil then
    Exit;
  for I := 0 to ANodes.Count - 1 do
    if Self.NodeHasDynamicScope(ANodes.NodeAt(I)) then
      Exit(True);
end;

function TJSCompiler.NodeHasDynamicScope(ANode: TJSNode): Boolean;
var
  I: Integer;
  Cl: TJSClassNode;
  El: TJSClassElement;
  P: TJSPropertyNode;
begin
  Result := False;
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkWith:
      Exit(True);
    nkCall:
      begin
        if (TJSCallExpression(ANode).Callee <> nil) and
          (TJSCallExpression(ANode).Callee.Kind = nkIdentifier) and
          (TJSIdentifier(TJSCallExpression(ANode).Callee).Name = 'eval') then
          Exit(True);
        if Self.NodeHasDynamicScope(TJSCallExpression(ANode).Callee) or
          Self.ListHasDynamicScope(TJSCallExpression(ANode).Arguments) then
          Exit(True);
      end;
    nkFunction:
      // Вложенная функция имеет собственное variable environment.
      // EN: Nested function has its own variable environment.
      // EN: Nested function has its own variable environment.
      // EN: Nested function has its own variable environment.
      Exit(False);
    nkProgram:
      Result := Self.ListHasDynamicScope(TJSProgram(ANode).Body);
    nkBlock:
      Result := Self.ListHasDynamicScope(TJSBlockStatement(ANode).Body);
    nkVarStatement:
      Result := Self.ListHasDynamicScope(TJSVariableStatement(ANode).Declarations);
    nkVariableDeclarator:
      Result := Self.NodeHasDynamicScope(TJSVariableDeclarator(ANode).Target) or
        Self.NodeHasDynamicScope(TJSVariableDeclarator(ANode).Init);
    nkExpressionStatement:
      Result := Self.NodeHasDynamicScope(TJSExpressionStatement(ANode).Expression);
    nkIf:
      Result := Self.NodeHasDynamicScope(TJSIfStatement(ANode).Test) or
        Self.NodeHasDynamicScope(TJSIfStatement(ANode).Consequent) or
        Self.NodeHasDynamicScope(TJSIfStatement(ANode).Alternate);
    nkDoWhile:
      Result := Self.NodeHasDynamicScope(TJSDoWhileStatement(ANode).Body) or
        Self.NodeHasDynamicScope(TJSDoWhileStatement(ANode).Test);
    nkWhile:
      Result := Self.NodeHasDynamicScope(TJSWhileStatement(ANode).Test) or
        Self.NodeHasDynamicScope(TJSWhileStatement(ANode).Body);
    nkFor:
      Result := Self.NodeHasDynamicScope(TJSForStatement(ANode).Init) or
        Self.NodeHasDynamicScope(TJSForStatement(ANode).Test) or
        Self.NodeHasDynamicScope(TJSForStatement(ANode).Update) or
        Self.NodeHasDynamicScope(TJSForStatement(ANode).Body);
    nkForIn:
      Result := Self.NodeHasDynamicScope(TJSForInStatement(ANode).Left) or
        Self.NodeHasDynamicScope(TJSForInStatement(ANode).Right) or
        Self.NodeHasDynamicScope(TJSForInStatement(ANode).Body);
    nkReturn:
      Result := Self.NodeHasDynamicScope(TJSReturnStatement(ANode).Argument);
    nkThrow:
      Result := Self.NodeHasDynamicScope(TJSThrowStatement(ANode).Argument);
    nkSwitch:
      begin
        if Self.NodeHasDynamicScope(TJSSwitchStatement(ANode).Discriminant) then
          Exit(True);
        Result := Self.ListHasDynamicScope(TJSSwitchStatement(ANode).Cases);
      end;
    nkSwitchCase:
      Result := Self.NodeHasDynamicScope(TJSSwitchCase(ANode).Test) or
        Self.ListHasDynamicScope(TJSSwitchCase(ANode).Statements);
    nkTry:
      Result := Self.NodeHasDynamicScope(TJSTryStatement(ANode).Block) or
        Self.NodeHasDynamicScope(TJSTryStatement(ANode).CatchTarget) or
        Self.NodeHasDynamicScope(TJSTryStatement(ANode).CatchBlock) or
        Self.NodeHasDynamicScope(TJSTryStatement(ANode).FinallyBlock);
    nkLabeled:
      Result := Self.NodeHasDynamicScope(TJSLabeledStatement(ANode).Body);
    nkExportNamed, nkExportDefault:
      Result := Self.NodeHasDynamicScope(TJSExportDeclaration(ANode).Declaration) or
        ((TJSExportDeclaration(ANode).DefaultExpr <> nil) and
         Self.NodeHasDynamicScope(TJSExportDeclaration(ANode).DefaultExpr));
    nkClass:
      begin
        Cl := TJSClassNode(ANode);
        if Self.NodeHasDynamicScope(Cl.SuperClass) then
          Exit(True);
        // Методы, field initializer-ы и static blocks исполняются в своих
        // прототипах; в текущем окружении вычисляются только ключи.
        // EN: Methods, field initializers, and static blocks execute in their own prototypes; only keys
        // EN: are evaluated in the current environment.
        // EN: Methods, field initializers, and static blocks execute in their own prototypes; only keys
        // EN: are evaluated in the current environment.
        // EN: Methods, field initializers, and static blocks execute in their own prototypes; only keys
        // EN: are evaluated in the current environment.
        for I := 0 to Cl.Elements.Count - 1 do
        begin
          El := TJSClassElement(Cl.Elements.NodeAt(I));
          if Self.NodeHasDynamicScope(El.KeyExpr) then
            Exit(True);
        end;
      end;
    nkClassElement:
      Result := Self.NodeHasDynamicScope(TJSClassElement(ANode).KeyExpr);
    nkProperty:
      begin
        P := TJSPropertyNode(ANode);
        Result := Self.NodeHasDynamicScope(P.KeyExpr) or
          Self.NodeHasDynamicScope(P.Value);
      end;
    nkArrayLiteral:
      Result := Self.ListHasDynamicScope(TJSArrayLiteral(ANode).Elements);
    nkObjectLiteral:
      Result := Self.ListHasDynamicScope(TJSObjectLiteral(ANode).Properties);
    nkSequence:
      Result := Self.ListHasDynamicScope(TJSSequenceExpression(ANode).Expressions);
    nkUnary:
      Result := Self.NodeHasDynamicScope(TJSUnaryExpression(ANode).Argument);
    nkBinary:
      Result := Self.NodeHasDynamicScope(TJSBinaryExpression(ANode).Left) or
        Self.NodeHasDynamicScope(TJSBinaryExpression(ANode).Right);
    nkLogical:
      Result := Self.NodeHasDynamicScope(TJSLogicalExpression(ANode).Left) or
        Self.NodeHasDynamicScope(TJSLogicalExpression(ANode).Right);
    nkAssignment:
      Result := Self.NodeHasDynamicScope(TJSAssignmentExpression(ANode).Left) or
        Self.NodeHasDynamicScope(TJSAssignmentExpression(ANode).Right);
    nkConditional:
      Result := Self.NodeHasDynamicScope(TJSConditionalExpression(ANode).Test) or
        Self.NodeHasDynamicScope(TJSConditionalExpression(ANode).Consequent) or
        Self.NodeHasDynamicScope(TJSConditionalExpression(ANode).Alternate);
    nkUpdate:
      Result := Self.NodeHasDynamicScope(TJSUpdateExpression(ANode).Argument);
    nkNew:
      Result := Self.NodeHasDynamicScope(TJSNewExpression(ANode).Callee) or
        Self.ListHasDynamicScope(TJSNewExpression(ANode).Arguments);
    nkSpread:
      Result := Self.NodeHasDynamicScope(TJSSpreadExpression(ANode).Argument);
    nkMember:
      Result := Self.NodeHasDynamicScope(TJSMemberExpression(ANode).ObjectExpr) or
        Self.NodeHasDynamicScope(TJSMemberExpression(ANode).PropertyExpr);
    nkPrivateIn:
      Result := Self.NodeHasDynamicScope(TJSPrivateInExpression(ANode).ObjectExpr);
    nkTemplate:
      Result := Self.ListHasDynamicScope(TJSTemplateLiteral(ANode).Expressions);
    nkTaggedTemplate:
      Result := Self.NodeHasDynamicScope(
        TJSTaggedTemplateExpression(ANode).Tag) or
        Self.NodeHasDynamicScope(TJSTaggedTemplateExpression(ANode).Template);
    nkYield:
      Result := Self.NodeHasDynamicScope(TJSYieldExpression(ANode).Argument);
    nkAwait:
      Result := Self.NodeHasDynamicScope(TJSAwaitExpression(ANode).Argument);
  else
    // Листовые узлы (identifier/literal/this/super/new.target, break,
    // continue, debugger) и empty expressions не содержат окружений.
    // EN: Leaf nodes (identifier/literal/this/super/new.target, break, continue, debugger) and empty
    // EN: expressions contain no environments.
    // EN: Leaf nodes (identifier/literal/this/super/new.target, break, continue, debugger) and empty
    // EN: expressions contain no environments.
    // EN: Leaf nodes (identifier/literal/this/super/new.target, break, continue, debugger) and empty
    // EN: expressions contain no environments.
    Result := False;
  end;
end;

// Отмечает использование arguments у ближайшей non-arrow функции. Для arrow
// FArgumentsOwner указывает на внешнюю функцию; на верхнем уровне он nil.
// EN: Marks arguments usage for the nearest non-arrow function. For arrows FArgumentsOwner
// EN: points to outer function; at top level it is nil.
// EN: Marks arguments usage for the nearest non-arrow function. For arrows FArgumentsOwner
// EN: points to outer function; at top level it is nil.
// EN: Marks arguments usage for the nearest non-arrow function. For arrows FArgumentsOwner
// EN: points to outer function; at top level it is nil.
procedure TJSCompiler.NoteArgumentsUse;
begin
  if FArgumentsOwner <> nil then
    FArgumentsOwner.NeedsArguments := True;
end;

function TJSCompiler.SlotIndex(const AName: UnicodeString): Integer;
var
  I: Integer;
begin
  for I := 0 to FSlotNames.Count - 1 do
    if FSlotNames.NameAt(I) = AName then
      Exit(I);
  Result := -1;
end;

// Ограниченный slot-режим: только функции без замыканий, with/eval,
// arguments, try/catch, lexical declarations и destructuring. В этих
// случаях локальное имя однозначно принадлежит текущему кадру.
// EN: Limited slot mode: only functions without closures, with/eval, arguments, try/catch,
// EN: lexical declarations, and destructuring. In these cases a local name unambiguously belongs
// EN: to the current frame.
// EN: Limited slot mode: only functions without closures, with/eval, arguments, try/catch,
// EN: lexical declarations, and destructuring. In these cases a local name unambiguously belongs
// EN: to the current frame.
// EN: Limited slot mode: only functions without closures, with/eval, arguments, try/catch,
// EN: lexical declarations, and destructuring. In these cases a local name unambiguously belongs
// EN: to the current frame.
function TJSCompiler.NodeAllowsLocalSlots(ANode: TJSNode): Boolean;
var
  I: Integer;
  P: TJSPropertyNode;
begin
  Result := False;
  if ANode = nil then
    Exit(True);
  case ANode.Kind of
    nkFunction, nkClass, nkWith, nkTry, nkForIn, nkClassElement:
      Exit(False);
    nkIdentifier:
      Exit(TJSIdentifier(ANode).Name <> 'arguments');
    nkCall:
      begin
        if (TJSCallExpression(ANode).Callee <> nil) and
          (TJSCallExpression(ANode).Callee.Kind = nkIdentifier) and
          (TJSIdentifier(TJSCallExpression(ANode).Callee).Name = 'eval') then
          Exit(False);
        if not Self.NodeAllowsLocalSlots(TJSCallExpression(ANode).Callee) then
          Exit(False);
        Result := Self.ListAllowsLocalSlots(TJSCallExpression(ANode).Arguments);
      end;
    nkVarStatement:
      begin
        if TJSVariableStatement(ANode).DeclarationKind <> dkVar then
          Exit(False);
        for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
        begin
          P := nil;
          if not Self.NodeAllowsLocalSlots(
            TJSVariableStatement(ANode).Declarations.NodeAt(I)) then
            Exit(False);
        end;
        Result := True;
      end;
    nkVariableDeclarator:
      begin
        if TJSVariableDeclarator(ANode).Target <> nil then
          Exit(False);
        Result := Self.NodeAllowsLocalSlots(TJSVariableDeclarator(ANode).Init);
      end;
    nkAssignment:
      begin
        if TJSAssignmentExpression(ANode).Left.Kind in
          [nkArrayLiteral, nkObjectLiteral] then
          Exit(False);
        Result := Self.NodeAllowsLocalSlots(TJSAssignmentExpression(ANode).Left) and
          Self.NodeAllowsLocalSlots(TJSAssignmentExpression(ANode).Right);
      end;
    nkUnary:
      begin
        if (TJSUnaryExpression(ANode).Op = 'delete') and
          (TJSUnaryExpression(ANode).Argument <> nil) and
          (TJSUnaryExpression(ANode).Argument.Kind = nkIdentifier) then
          Exit(False);
        Result := Self.NodeAllowsLocalSlots(TJSUnaryExpression(ANode).Argument);
      end;
    nkProgram:
      Result := Self.ListAllowsLocalSlots(TJSProgram(ANode).Body);
    nkBlock:
      Result := Self.ListAllowsLocalSlots(TJSBlockStatement(ANode).Body);
    nkExpressionStatement:
      Result := Self.NodeAllowsLocalSlots(TJSExpressionStatement(ANode).Expression);
    nkIf:
      Result := Self.NodeAllowsLocalSlots(TJSIfStatement(ANode).Test) and
        Self.NodeAllowsLocalSlots(TJSIfStatement(ANode).Consequent) and
        Self.NodeAllowsLocalSlots(TJSIfStatement(ANode).Alternate);
    nkDoWhile:
      Result := Self.NodeAllowsLocalSlots(TJSDoWhileStatement(ANode).Body) and
        Self.NodeAllowsLocalSlots(TJSDoWhileStatement(ANode).Test);
    nkWhile:
      Result := Self.NodeAllowsLocalSlots(TJSWhileStatement(ANode).Test) and
        Self.NodeAllowsLocalSlots(TJSWhileStatement(ANode).Body);
    nkFor:
      Result := Self.NodeAllowsLocalSlots(TJSForStatement(ANode).Init) and
        Self.NodeAllowsLocalSlots(TJSForStatement(ANode).Test) and
        Self.NodeAllowsLocalSlots(TJSForStatement(ANode).Update) and
        Self.NodeAllowsLocalSlots(TJSForStatement(ANode).Body);
    nkReturn:
      Result := Self.NodeAllowsLocalSlots(TJSReturnStatement(ANode).Argument);
    nkThrow:
      Result := Self.NodeAllowsLocalSlots(TJSThrowStatement(ANode).Argument);
    nkSwitch:
      begin
        if not Self.NodeAllowsLocalSlots(TJSSwitchStatement(ANode).Discriminant) then
          Exit(False);
        Result := Self.ListAllowsLocalSlots(TJSSwitchStatement(ANode).Cases);
      end;
    nkSwitchCase:
      Result := Self.NodeAllowsLocalSlots(TJSSwitchCase(ANode).Test) and
        Self.ListAllowsLocalSlots(TJSSwitchCase(ANode).Statements);
    nkLabeled:
      Result := Self.NodeAllowsLocalSlots(TJSLabeledStatement(ANode).Body);
    nkExportNamed, nkExportDefault:
      Result := Self.NodeAllowsLocalSlots(TJSExportDeclaration(ANode).Declaration) and
        ((TJSExportDeclaration(ANode).DefaultExpr = nil) or
         Self.NodeAllowsLocalSlots(TJSExportDeclaration(ANode).DefaultExpr));
    nkProperty:
      begin
        P := TJSPropertyNode(ANode);
        Result := Self.NodeAllowsLocalSlots(P.KeyExpr) and
          Self.NodeAllowsLocalSlots(P.Value);
      end;
    nkArrayLiteral:
      Result := Self.ListAllowsLocalSlots(TJSArrayLiteral(ANode).Elements);
    nkObjectLiteral:
      Result := Self.ListAllowsLocalSlots(TJSObjectLiteral(ANode).Properties);
    nkSequence:
      Result := Self.ListAllowsLocalSlots(TJSSequenceExpression(ANode).Expressions);
    nkBinary:
      Result := Self.NodeAllowsLocalSlots(TJSBinaryExpression(ANode).Left) and
        Self.NodeAllowsLocalSlots(TJSBinaryExpression(ANode).Right);
    nkLogical:
      Result := Self.NodeAllowsLocalSlots(TJSLogicalExpression(ANode).Left) and
        Self.NodeAllowsLocalSlots(TJSLogicalExpression(ANode).Right);
    nkConditional:
      Result := Self.NodeAllowsLocalSlots(TJSConditionalExpression(ANode).Test) and
        Self.NodeAllowsLocalSlots(TJSConditionalExpression(ANode).Consequent) and
        Self.NodeAllowsLocalSlots(TJSConditionalExpression(ANode).Alternate);
    nkUpdate:
      Result := Self.NodeAllowsLocalSlots(TJSUpdateExpression(ANode).Argument);
    nkNew:
      Result := Self.NodeAllowsLocalSlots(TJSNewExpression(ANode).Callee) and
        Self.ListAllowsLocalSlots(TJSNewExpression(ANode).Arguments);
    nkSpread:
      Result := Self.NodeAllowsLocalSlots(TJSSpreadExpression(ANode).Argument);
    nkMember:
      Result := Self.NodeAllowsLocalSlots(TJSMemberExpression(ANode).ObjectExpr) and
        Self.NodeAllowsLocalSlots(TJSMemberExpression(ANode).PropertyExpr);
    nkPrivateIn:
      Result := Self.NodeAllowsLocalSlots(
        TJSPrivateInExpression(ANode).ObjectExpr);
    nkTemplate:
      Result := Self.ListAllowsLocalSlots(
        TJSTemplateLiteral(ANode).Expressions);
    nkTaggedTemplate:
      Result := Self.NodeAllowsLocalSlots(
        TJSTaggedTemplateExpression(ANode).Tag) and
        Self.NodeAllowsLocalSlots(TJSTaggedTemplateExpression(ANode).Template);
    nkYield:
      Result := Self.NodeAllowsLocalSlots(TJSYieldExpression(ANode).Argument);
    nkAwait:
      Result := Self.NodeAllowsLocalSlots(TJSAwaitExpression(ANode).Argument);
  else
    Result := True;
  end;
end;

function TJSCompiler.ListAllowsLocalSlots(ANodes: TJSNodeList): Boolean;
var
  I: Integer;
begin
  Result := True;
  if ANodes = nil then
    Exit;
  for I := 0 to ANodes.Count - 1 do
    if not Self.NodeAllowsLocalSlots(ANodes.NodeAt(I)) then
      Exit(False);
end;

// Открывает private-scope класса: source-имена `#x` получают уникальные
// storage-ключи, а FPrivateBrand задаёт brand-ключ для instance/static.
// EN: Opens class private scope: source names `#x` get unique storage keys, and FPrivateBrand
// EN: sets the brand key for instance/static.
// EN: Opens class private scope: source names `#x` get unique storage keys, and FPrivateBrand
// EN: sets the brand key for instance/static.
// EN: Opens class private scope: source names `#x` get unique storage keys, and FPrivateBrand
// EN: sets the brand key for instance/static.
procedure TJSCompiler.PushPrivateClass(ANode: TJSClassNode);
var
  I: Integer;
  E: TJSClassElement;
  Entry: TPrivateEntry;
  Prefix: UnicodeString;
begin
  Prefix := UnicodeString('$p') + UnicodeString(IntToStr(FHeap.NewPrivateId)) + '$';
  FPrivateBrand := Prefix + '#brand';
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if (E.KeyExpr <> nil) or (Length(E.KeyName) = 0) or
      (E.KeyName[1] <> '#') then
      Continue;
    Entry := TPrivateEntry.Create;
    Entry.Source := E.KeyName;
    Entry.Target := Prefix + E.KeyName;
    FPrivateNames.Add(Pointer(Entry));
  end;
end;

procedure TJSCompiler.PopPrivateClass(ACount: Integer;
  const ASavedBrand: UnicodeString);
var
  I: Integer;
begin
  for I := 0 to ACount - 1 do
  begin
    TPrivateEntry(FPrivateNames[FPrivateNames.Count - 1]).Free;
    FPrivateNames.Delete(FPrivateNames.Count - 1);
  end;
  FPrivateBrand := ASavedBrand;
end;

// Дочерний compiler функции внутри класса наследует лексически видимые
// private-имена и brand; собственный класс добавит свои записи поверх.
// EN: Child compiler of a function inside class inherits lexically visible private names and
// EN: brand; its own class adds its entries on top.
// EN: Child compiler of a function inside class inherits lexically visible private names and
// EN: brand; its own class adds its entries on top.
// EN: Child compiler of a function inside class inherits lexically visible private names and
// EN: brand; its own class adds its entries on top.
procedure TJSCompiler.CopyPrivateState(ACompiler: TJSCompiler);
var
  I: Integer;
  Src, Dst: TPrivateEntry;
begin
  for I := 0 to FPrivateNames.Count - 1 do
  begin
    Src := TPrivateEntry(FPrivateNames[I]);
    Dst := TPrivateEntry.Create;
    Dst.Source := Src.Source;
    Dst.Target := Src.Target;
    ACompiler.FPrivateNames.Add(Pointer(Dst));
  end;
  ACompiler.FPrivateBrand := FPrivateBrand;
end;

// Разрешает `#name` через лексический private-scope; вне класса — ошибка.
// EN: Resolves `#name` via lexical private scope; outside class it is an error.
// EN: Resolves `#name` via lexical private scope; outside class it is an error.
// EN: Resolves `#name` via lexical private scope; outside class it is an error.
function TJSCompiler.PrivateTarget(const AName: UnicodeString;
  ALine, AColumn: Integer): UnicodeString;
var
  I: Integer;
  E: TPrivateEntry;
begin
  for I := FPrivateNames.Count - 1 downto 0 do
  begin
    E := TPrivateEntry(FPrivateNames[I]);
    if E.Source = AName then
      Exit(E.Target);
  end;
  raise EJSCompileError.Create('private name ' + AnsiString(AName) +
    ' is not defined', ALine, AColumn);
end;

// Есть ли у класса private-элементы выбранного вида (instance/static).
// EN: Whether the class has private elements of the selected kind (instance/static).
// EN: Whether the class has private elements of the selected kind (instance/static).
// EN: Whether the class has private elements of the selected kind (instance/static).
function TJSCompiler.ClassHasPrivate(ANode: TJSClassNode;
  AStatic: Boolean): Boolean;
var
  I: Integer;
  E: TJSClassElement;
begin
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if (E.ElementKind = cekConstructor) or (E.IsStatic <> AStatic) then
      Continue;
    if (E.ElementKind = cekStaticBlock) then
      Continue;
    if (E.KeyExpr = nil) and (Length(E.KeyName) > 0) and
      (E.KeyName[1] = '#') then
      Exit(True);
  end;
  Result := False;
end;

// Собирает имена binding pattern-а в порядке появления; для lexical
// declarations все имена получают признак const.
// EN: Collects binding-pattern names in order of appearance; for lexical declarations all names
// EN: get the const flag.
// EN: Collects binding-pattern names in order of appearance; for lexical declarations all names
// EN: get the const flag.
// EN: Collects binding-pattern names in order of appearance; for lexical declarations all names
// EN: get the const flag.
procedure TJSCompiler.CollectPatternNames(ANode: TJSNode;
  ANames: TJSNameList; AIsConst: Boolean);
var
  I: Integer;
  P: TJSPropertyNode;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkIdentifier:
      ANames.AddLexical(TJSIdentifier(ANode).Name, AIsConst);
    nkSpread:
      CollectPatternNames(TJSSpreadExpression(ANode).Argument, ANames,
        AIsConst);
    nkAssignment:
      CollectPatternNames(TJSAssignmentExpression(ANode).Left, ANames,
        AIsConst);
    nkArrayLiteral:
      for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
        CollectPatternNames(TJSArrayLiteral(ANode).Elements.NodeAt(I), ANames,
          AIsConst);
    nkObjectLiteral:
      for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
      begin
        P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
        CollectPatternNames(P.Value, ANames, AIsConst);
      end;
  end;
end;

// Связывает значение, лежащее на стеке, с pattern-ом и потребляет его.
// bmInitialize используется для params/let/const/catch, bmStore — для var,
// bmAssign — для destructuring assignment (цели-ссылки вычисляются до
// получения значения из iterator/свойства). Defaults проверяют strict
// equality с undefined.
// EN: Binds the value on stack to a pattern and consumes it. bmInitialize is
// used for params/let/const/catch, bmStore for var, bmAssign for destructuring
// assignment (target references are evaluated before iterator/property value).
// Defaults check strict equality with undefined.
procedure TJSCompiler.EmitPatternTargetRef(ANode: TJSNode;
  AMode: TJSBindingMode);
var
  M: TJSMemberExpression;
begin
  if (ANode = nil) or
    (not (AMode in [bmAssign, bmStore])) then
    Exit;
  if ANode.Kind = nkIdentifier then
  begin
    if TJSIdentifier(ANode).Name = 'arguments' then
      NoteArgumentsUse;
    if FProto.HasDynamicScope then
      Emit(opResolveRefName, AddName(TJSIdentifier(ANode).Name));
  end
  else if (ANode.Kind = nkMember) and (AMode = bmAssign) then
  begin
    M := TJSMemberExpression(ANode);
    if M.ObjectExpr.Kind = nkSuper then
    begin
      if M.Computed then
        Self.CompileExpression(M.PropertyExpr);
    end
    else
    begin
      Self.CompileExpression(M.ObjectExpr);
      if M.Computed then
        Self.CompileExpression(M.PropertyExpr);
    end;
  end;
end;

// Завершает сохранение значения с вершины стека в цель pattern-а. Если
// APrepared=true, ссылка цели уже лежит на стеке под значением.
// EN: Completes storing the top-of-stack value into a pattern target. If
// APrepared=true the target reference is already below the value.
procedure TJSCompiler.EmitPatternTargetStore(ANode: TJSNode;
  AMode: TJSBindingMode; APrepared: Boolean);
var
  Name: UnicodeString;
  M: TJSMemberExpression;
begin
  if ANode = nil then
    Exit;
  if ANode.Kind = nkIdentifier then
  begin
    Name := TJSIdentifier(ANode).Name;
    if Name = 'arguments' then
      NoteArgumentsUse;
    if AMode = bmInitialize then
      Emit(opInitializeName, AddName(Name))
    else if (AMode in [bmAssign, bmStore]) and FProto.HasDynamicScope then
    begin
      if APrepared then
      begin
        Emit(opPutRefName);
        Emit(opPop);
      end
      else
      begin
        Emit(opResolveRefName, AddName(Name));
        Emit(opSwap);
        Emit(opPutRefName);
        Emit(opPop);
      end;
    end
    else
    begin
      Emit(opStoreName, AddName(Name));
      Emit(opPop);
    end;
    Exit;
  end;
  if ANode.Kind = nkMember then
  begin
    if AMode = bmInitialize then
      raise EJSCompileError.Create('invalid binding target', ANode.Line,
        ANode.Column);
    M := TJSMemberExpression(ANode);
    if M.ObjectExpr.Kind = nkSuper then
    begin
      if M.Computed then
      begin
        if APrepared then
        begin
          Emit(opPutSuperPropDyn);
          Emit(opPop);
        end
        else
        begin
          Self.CompileExpression(M.PropertyExpr);
          Emit(opSwap);
          Emit(opPutSuperPropDyn);
          Emit(opPop);
        end;
      end
      else
      begin
        Name := TJSIdentifier(M.PropertyExpr).Name;
        Emit(opPutSuperProp, AddName(Name));
        Emit(opPop);
      end;
      Exit;
    end;
    if M.Computed then
    begin
      if APrepared then
      begin
        Emit(opPutPropDyn);
        Emit(opPop);
      end
      else
      begin
        Self.CompileExpression(M.ObjectExpr);
        Self.CompileExpression(M.PropertyExpr);
        Emit(opSwapUnder);
        Emit(opSwap);
        Emit(opPutPropDyn);
        Emit(opPop);
      end;
    end
    else
    begin
      Name := TJSIdentifier(M.PropertyExpr).Name;
      if APrepared then
      begin
        Emit(opPutProp, AddName(Name));
        Emit(opPop);
      end
      else
      begin
        Self.CompileExpression(M.ObjectExpr);
        Emit(opSwap);
        Emit(opPutProp, AddName(Name));
        Emit(opPop);
      end;
    end;
    Exit;
  end;
  raise EJSCompileError.Create('unsupported binding pattern', ANode.Line,
    ANode.Column);
end;

// Применяет default-инициализатор к значению на вершине стека, если оно
// undefined. Для identifier-target сохраняет function name inference.
// EN: Applies a default initializer to the top-of-stack value when undefined.
// Preserves function name inference for identifier targets.
procedure TJSCompiler.EmitPatternDefaultIfAny(ANode: TJSNode);
var
  JF: Integer;
  Left, Right: TJSNode;
begin
  if (ANode = nil) or (ANode.Kind <> nkAssignment) then
    Exit;
  if TJSAssignmentExpression(ANode).Op <> '=' then
    raise EJSCompileError.Create('invalid destructuring default',
      ANode.Line, ANode.Column);
  Left := TJSAssignmentExpression(ANode).Left;
  Right := TJSAssignmentExpression(ANode).Right;
  Emit(opDup);
  Emit(opLoadUndefined);
  Emit(opStrictEq);
  JF := EmitJump(opJumpIfFalse);
  Emit(opPop);
  if (Left.Kind = nkIdentifier) and (not Left.Parenthesized) then
    Self.CompileExpressionNamed(Right,
      TJSIdentifier(Left).Name)
  else
    Self.CompileExpression(Right);
  Patch(JF, Here);
end;

// Array pattern: GetIterator по протоколу (без индексного fast-path),
// IteratorStepValue/IteratorStep для элементов и elision, rest через
// iterator, закрытие iterator на нормальном и abrupt-завершении.
// EN: Array pattern: protocol GetIterator (no index fast-path),
// IteratorStepValue/IteratorStep for elements and elision, iterator-based
// rest, and IteratorClose on normal and abrupt completion.
procedure TJSCompiler.CompileArrayPattern(ANode: TJSNode;
  AMode: TJSBindingMode);
var
  I, TryId, TryStart, NormalCloseStart, HandlerStart, JmpOver, AfterPC: Integer;
  Item, TargetNode: TJSNode;
  RecName, ExcName: UnicodeString;
  CloseNode: TJSDestructCloseNode;
  Elems: TJSNodeList;
begin
  Elems := TJSArrayLiteral(ANode).Elements;
  Inc(FTempCounter);
  RecName := UnicodeString('$dstr') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(RecName));
  Emit(opDestructGetIterator);
  Emit(opStoreName, AddName(RecName));
  Emit(opPop);

  TryStart := Here;
  Inc(FTempCounter);
  TryId := FTempCounter;
  Emit(opSaveTryDepth, TryId);
  CloseNode := TJSDestructCloseNode.Create(RecName);
  FFinallyStack.Add(Pointer(CloseNode));
  try
    for I := 0 to Elems.Count - 1 do
    begin
      Item := Elems.NodeAt(I);
      if Item = nil then
      begin
        Emit(opDestructSkipStep, AddName(RecName));
        Continue;
      end;
      if Item.Kind = nkSpread then
      begin
        TargetNode := TJSSpreadExpression(Item).Argument;
        if AMode = bmAssign then
          EmitPatternTargetRef(TargetNode, AMode);
        Emit(opDestructRest, AddName(RecName));
        if TargetNode.Kind in [nkIdentifier, nkMember] then
          EmitPatternTargetStore(TargetNode, AMode, AMode in [bmAssign, bmStore])
        else
          CompilePattern(TargetNode, AMode);
        Continue;
      end;
      TargetNode := Item;
      if Item.Kind = nkAssignment then
        TargetNode := TJSAssignmentExpression(Item).Left;
      if AMode in [bmAssign, bmStore] then
        EmitPatternTargetRef(TargetNode, AMode);
      Emit(opDestructStep, AddName(RecName));
      EmitPatternDefaultIfAny(Item);
      if TargetNode.Kind in [nkIdentifier, nkMember] then
        EmitPatternTargetStore(TargetNode, AMode, AMode in [bmAssign, bmStore])
      else
        CompilePattern(TargetNode, AMode);
    end;

    NormalCloseStart := Here;
    Emit(opDestructCloseNormal, AddName(RecName));
    JmpOver := EmitJump(opJump);
    HandlerStart := Here;
    FProto.Handlers.AddHandler(TJSHandler.Create(hkFinally, TryStart,
      NormalCloseStart, HandlerStart, '', FScopeDepth, TryId));
    Inc(FTempCounter);
    ExcName := UnicodeString('$exc') + UnicodeString(IntToStr(FTempCounter));
    Emit(opDeclareVar, AddName(ExcName));
    Emit(opStoreName, AddName(ExcName));
    Emit(opPop);
    Emit(opDestructCloseAbrupt, AddName(RecName));
    Emit(opLoadName, AddName(ExcName));
    Emit(opThrow);
    AfterPC := Here;
    Patch(JmpOver, AfterPC);
  finally
    if (FFinallyStack.Count > 0) and
      (FFinallyStack.Last = Pointer(CloseNode)) then
      FFinallyStack.Delete(FFinallyStack.Count - 1)
    else
    begin
      I := FFinallyStack.IndexOf(Pointer(CloseNode));
      if I >= 0 then
        FFinallyStack.Delete(I);
    end;
    CloseNode.Free;
  end;
end;

// Object pattern: ключи вычисляются один раз (computed key ToPropertyKey до
// target reference и GetV), rest получает список исключённых ключей и
// копирует оставшиеся собственные enumerable-свойства.
// EN: Object pattern: keys are evaluated once (computed key ToPropertyKey
// before target reference and GetV), rest gets excluded keys and copies the
// remaining own enumerable properties.
procedure TJSCompiler.CompileObjectPattern(ANode: TJSNode;
  AMode: TJSBindingMode);
var
  I: Integer;
  P: TJSPropertyNode;
  Props: TJSNodeList;
  TargetNode: TJSNode;
  SourceName, KeysName, KeyVar: UnicodeString;
  HasRest: Boolean;
begin
  Props := TJSObjectLiteral(ANode).Properties;
  HasRest := False;
  for I := 0 to Props.Count - 1 do
    if TJSPropertyNode(Props.NodeAt(I)).ObjKind = opkSpread then
      HasRest := True;

  Inc(FTempCounter);
  SourceName := UnicodeString('$dsrc') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(SourceName));
  Emit(opStoreName, AddName(SourceName));
  Emit(opPop);
  Emit(opLoadName, AddName(SourceName));
  Emit(opRequireCoercible);

  KeysName := '';
  if HasRest then
  begin
    Inc(FTempCounter);
    KeysName := UnicodeString('$dkeys') + UnicodeString(IntToStr(FTempCounter));
    Emit(opDeclareVar, AddName(KeysName));
    Emit(opNewArray);
    Emit(opStoreName, AddName(KeysName));
    Emit(opPop);
  end;

  for I := 0 to Props.Count - 1 do
  begin
    P := TJSPropertyNode(Props.NodeAt(I));
    if P.ObjKind = opkSpread then
    begin
      TargetNode := P.Value;
      if (TargetNode <> nil) and (TargetNode.Kind = nkAssignment) then
        TargetNode := TJSAssignmentExpression(TargetNode).Left;
      if AMode in [bmAssign, bmStore] then
        EmitPatternTargetRef(TargetNode, AMode);
      Emit(opLoadName, AddName(SourceName));
      Emit(opLoadName, AddName(KeysName));
      Emit(opObjectRest);
      if (TargetNode <> nil) and
        (TargetNode.Kind in [nkIdentifier, nkMember]) then
        EmitPatternTargetStore(TargetNode, AMode, AMode in [bmAssign, bmStore])
      else
        CompilePattern(P.Value, AMode);
      Continue;
    end;

    Inc(FTempCounter);
    KeyVar := UnicodeString('$dkey') + UnicodeString(IntToStr(FTempCounter));
    Emit(opDeclareVar, AddName(KeyVar));
    if P.KeyExpr = nil then
      Emit(opLoadConst, AddValue(FHeap.NewString(P.KeyName)))
    else
    begin
      Self.CompileExpression(P.KeyExpr);
      Emit(opDestructToPropertyKey);
    end;
    Emit(opStoreName, AddName(KeyVar));
    if HasRest then
    begin
      Emit(opDup);
      Emit(opLoadName, AddName(KeysName));
      Emit(opSwap);
      Emit(opArrayAppend);
    end;
    Emit(opPop);

    TargetNode := P.Value;
    if (TargetNode <> nil) and (TargetNode.Kind = nkAssignment) then
      TargetNode := TJSAssignmentExpression(TargetNode).Left;
    if AMode in [bmAssign, bmStore] then
      EmitPatternTargetRef(TargetNode, AMode);
    Emit(opLoadName, AddName(SourceName));
    Emit(opLoadName, AddName(KeyVar));
    Emit(opGetPropDyn);
    EmitPatternDefaultIfAny(P.Value);
    if (TargetNode <> nil) and
      (TargetNode.Kind in [nkIdentifier, nkMember]) then
      EmitPatternTargetStore(TargetNode, AMode, AMode in [bmAssign, bmStore])
    else
      CompilePattern(P.Value, AMode);
  end;
end;

procedure TJSCompiler.CompilePattern(ANode: TJSNode; AMode: TJSBindingMode);
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkIdentifier:
      EmitPatternTargetStore(ANode, AMode, False);
    nkAssignment:
      begin
        if TJSAssignmentExpression(ANode).Op <> '=' then
          raise EJSCompileError.Create('invalid destructuring default',
            ANode.Line, ANode.Column);
        EmitPatternDefaultIfAny(ANode);
        CompilePattern(TJSAssignmentExpression(ANode).Left, AMode);
      end;
    nkArrayLiteral:
      CompileArrayPattern(ANode, AMode);
    nkObjectLiteral:
      CompileObjectPattern(ANode, AMode);
    nkMember:
      begin
        if AMode = bmInitialize then
          raise EJSCompileError.Create('invalid binding target', ANode.Line,
            ANode.Column);
        EmitPatternTargetStore(ANode, AMode, False);
      end;
  else
    raise EJSCompileError.Create('unsupported binding pattern', ANode.Line,
      ANode.Column);
  end;
end;

// Проверяет, содержит ли binding pattern/default параметра выражение
// (ContainsExpression): от этого зависит отдельное окружение тела функции.
// EN: Checks whether a parameter pattern/default contains an expression
// (ContainsExpression); controls separate body environment creation.
function TJSCompiler.NodeContainsParameterExpression(ANode: TJSNode): Boolean;
var
  I: Integer;
  P: TJSPropertyNode;
begin
  if ANode = nil then
    Exit(False);
  case ANode.Kind of
    nkIdentifier:
      Exit(False);
    nkAssignment:
      Exit(True);
    nkSpread:
      Exit(Self.NodeContainsParameterExpression(
        TJSSpreadExpression(ANode).Argument));
    nkArrayLiteral:
      begin
        for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
          if Self.NodeContainsParameterExpression(
            TJSArrayLiteral(ANode).Elements.NodeAt(I)) then
            Exit(True);
        Exit(False);
      end;
    nkObjectLiteral:
      begin
        for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
        begin
          P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
          if (P.KeyExpr <> nil) or
            Self.NodeContainsParameterExpression(P.Value) then
            Exit(True);
        end;
        Exit(False);
      end;
  else
    Result := True;
  end;
end;

function TJSCompiler.HasParameterExpressions(
  AFunction: TJSFunctionNode): Boolean;
var
  I: Integer;
begin
  for I := 0 to AFunction.Params.Count - 1 do
    if Self.NodeContainsParameterExpression(AFunction.Params.NodeAt(I)) then
      Exit(True);
  Result := False;
end;

function TJSCompiler.IsAnonymousFunctionDefinitionNode(
  ANode: TJSNode): Boolean;
begin
  Result := False;
  if ANode = nil then
    Exit;
  if (ANode.Kind = nkFunction) then
    Result := (not TJSFunctionNode(ANode).IsDeclaration) and
      (TJSFunctionNode(ANode).Name = '')
  else if (ANode.Kind = nkClass) then
    Result := (not TJSClassNode(ANode).IsDeclaration) and
      (TJSClassNode(ANode).Name = '');
end;

// Компилирует выражение с inferred name для анонимной функции/класса.
// EN: Compiles an expression with an inferred name for an anonymous
// function/class definition.
procedure TJSCompiler.CompileExpressionNamed(ANode: TJSNode;
  const AName: UnicodeString);
var
  Fn: TJSFunctionNode;
  FuncProto: TJSFunctionProto;
  Idx: Integer;
begin
  if Self.IsAnonymousFunctionDefinitionNode(ANode) then
  begin
    if ANode.Kind = nkFunction then
    begin
      Fn := TJSFunctionNode(ANode);
      FuncProto := Self.CompileFunctionNode(Fn);
      if AName <> '' then
        FuncProto.Name := AName;
      Idx := FProto.Chunk.AddFunction(FuncProto);
      Emit(opNewClosure, Idx);
      Exit;
    end;
    if ANode.Kind = nkClass then
    begin
      Self.CompileClassNode(TJSClassNode(ANode), False, AName);
      Exit;
    end;
  end;
  Self.CompileExpression(ANode);
end;

// Параметры без patterns/defaults/rest VM связывает напрямую. Для complex
// списка compiler сам загружает аргументы и инициализирует bindings, поэтому
// порядок и TDZ соответствуют последовательному вычислению defaults.
// EN: Parameters without patterns/defaults/rest are bound directly by VM. For a complex list the
// EN: compiler loads arguments and initializes bindings itself, so order and TDZ match
// EN: sequential default evaluation.
// EN: Parameters without patterns/defaults/rest are bound directly by VM. For a complex list the
// EN: compiler loads arguments and initializes bindings itself, so order and TDZ match
// EN: sequential default evaluation.
// EN: Parameters without patterns/defaults/rest are bound directly by VM. For a complex list the
// EN: compiler loads arguments and initializes bindings itself, so order and TDZ match
// EN: sequential default evaluation.
procedure TJSCompiler.EmitParameterInitializers(AFunction: TJSFunctionNode);
var
  I: Integer;
  P: TJSNode;
begin
  for I := 0 to AFunction.Params.Count - 1 do
  begin
    P := AFunction.Params.NodeAt(I);
    if P.Kind = nkSpread then
    begin
      Emit(opLoadRest, I);
      CompilePattern(TJSSpreadExpression(P).Argument, bmInitialize);
      Exit;
    end;
    Emit(opLoadArgument, I);
    CompilePattern(P, bmInitialize);
  end;
end;

function TJSCompiler.ParamsAreSimple(AFunction: TJSFunctionNode): Boolean;
var
  I: Integer;
begin
  for I := 0 to AFunction.Params.Count - 1 do
    if AFunction.Params.NodeAt(I).Kind <> nkIdentifier then
      Exit(False);
  Result := True;
end;

// ES Function.length: число параметров до первого default/rest.
// EN: ES Function.length: number of parameters before first default/rest.
// EN: ES Function.length: number of parameters before first default/rest.
// EN: ES Function.length: number of parameters before first default/rest.
function TJSCompiler.FunctionParamLength(AFunction: TJSFunctionNode): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AFunction.Params.Count - 1 do
  begin
    if AFunction.Params.NodeAt(I).Kind in [nkAssignment, nkSpread] then
      Break;
    Inc(Result);
  end;
end;

// Пролог hoisting: сначала объявляет все var (undefined), затем создаёт и
// сохраняет function declarations; порядок соответствует ES5.
// EN: Hoisting prologue: first declares all vars (undefined), then creates and stores function
// EN: declarations; order follows ES5.
// EN: Hoisting prologue: first declares all vars (undefined), then creates and stores function
// EN: declarations; order follows ES5.
// EN: Hoisting prologue: first declares all vars (undefined), then creates and stores function
// EN: declarations; order follows ES5.
procedure TJSCompiler.EmitVarDeclarations(ABody: TJSNodeList);
var
  Names: TJSNameList;
  Funcs: TList;
  I: Integer;
begin
  if FProto.UseLocalSlots then
    Exit;
  Names := TJSNameList.Create;
  Funcs := TList.Create;
  try
    for I := 0 to ABody.Count - 1 do
      Self.CollectHoists(ABody.NodeAt(I), Names, Funcs);
    for I := 0 to Names.Count - 1 do
      if FIsEvalCode then
        Emit(opDeclareEvalVar, AddName(Names.NameAt(I)))
      else if FBodyVarEnvActive then
        Emit(opDeclareBodyVar, AddName(Names.NameAt(I)))
      else
        Emit(opDeclareVar, AddName(Names.NameAt(I)));
  finally
    for I := 0 to Names.Count - 1 do
      TJSNameEntry(Names[I]).Free;
    Names.Free;
    Funcs.Free;
  end;
end;

// Только direct top-level function declarations (включая export-обёртки).
// Block-level functions в module goal остаются блочными.
// EN: Only direct top-level function declarations (including export wrappers).
// Block-level functions remain block-scoped in the module goal.
procedure TJSCompiler.CollectTopLevelFunctions(ABody: TJSNodeList;
  AFuncs: TList);
var
  I: Integer;
  N: TJSNode;
begin
  for I := 0 to ABody.Count - 1 do
  begin
    N := ABody.NodeAt(I);
    if (N.Kind = nkFunction) and TJSFunctionNode(N).IsDeclaration then
      AFuncs.Add(Pointer(N))
    else if (N.Kind in [nkExportNamed, nkExportDefault]) and
      (TJSExportDeclaration(N).Declaration <> nil) and
      (TJSExportDeclaration(N).Declaration.Kind = nkFunction) and
      TJSFunctionNode(TJSExportDeclaration(N).Declaration).IsDeclaration then
      AFuncs.Add(Pointer(TJSExportDeclaration(N).Declaration));
  end;
end;

// Прямые function declarations блока; для module goal блок получает
// собственный function-hoisting, а не module-wide.
// EN: Direct block function declarations; module goal blocks get their own
// function hoisting instead of module-wide hoisting.
procedure TJSCompiler.CollectDirectFunctions(ABody: TJSNodeList; AFuncs: TList);
var
  I: Integer;
begin
  for I := 0 to ABody.Count - 1 do
    if (ABody.NodeAt(I).Kind = nkFunction) and
      TJSFunctionNode(ABody.NodeAt(I)).IsDeclaration then
      AFuncs.Add(Pointer(ABody.NodeAt(I)));
end;

function TJSCompiler.HasDirectFunctions(ABody: TJSNodeList): Boolean;
var
  I: Integer;
begin
  for I := 0 to ABody.Count - 1 do
    if (ABody.NodeAt(I).Kind = nkFunction) and
      TJSFunctionNode(ABody.NodeAt(I)).IsDeclaration then
      Exit(True);
  Result := False;
end;

// Block function hoisting для module goal (в текущем block env).
// EN: Block function hoisting for the module goal (in the current block env).
procedure TJSCompiler.EmitDirectFunctionHoists(ABody: TJSNodeList);
var
  Funcs: TList;
  I, Idx: Integer;
  Fn: TJSFunctionNode;
  Proto: TJSFunctionProto;
begin
  Funcs := TList.Create;
  try
    CollectDirectFunctions(ABody, Funcs);
    for I := 0 to Funcs.Count - 1 do
    begin
      Fn := TJSFunctionNode(Funcs[I]);
      Emit(opDeclareVar, AddName(Fn.Name));
      Proto := Self.CompileFunctionNode(Fn);
      Idx := FProto.Chunk.AddFunction(Proto);
      Emit(opNewClosure, Idx);
      Emit(opStoreName, AddName(Fn.Name));
      Emit(opPop);
    end;
  finally
    Funcs.Free;
  end;
end;

procedure TJSCompiler.EmitFunctionHoists(ABody: TJSNodeList);
var
  Names: TJSNameList;
  Funcs: TList;
  I, Idx: Integer;
  Fn: TJSFunctionNode;
  Proto: TJSFunctionProto;
begin
  if FProto.UseLocalSlots then
    Exit;
  Names := TJSNameList.Create;
  Funcs := TList.Create;
  try
    if FIsModule then
      CollectTopLevelFunctions(ABody, Funcs)
    else
      for I := 0 to ABody.Count - 1 do
        Self.CollectHoists(ABody.NodeAt(I), Names, Funcs);
    // Hoisted closures создаются уже внутри lexical scope, чтобы захватить
    // top-level/block let/const.
    // EN: Hoisted closures are created inside the lexical scope to capture
    // EN: top-level/block let/const.
    for I := 0 to Funcs.Count - 1 do
    begin
      Fn := TJSFunctionNode(Funcs[I]);
      Proto := Self.CompileFunctionNode(Fn);
      Idx := FProto.Chunk.AddFunction(Proto);
      if FIsModule then
        FProto.ModuleFunctionInits.AddInit(TJSModuleFunctionInit.Create(
          Fn.Name, FHeap.Names.InternName(Fn.Name), Idx))
      else
      begin
        Emit(opNewClosure, Idx);
        Emit(opStoreName, AddName(Fn.Name));
        Emit(opPop);
      end;
    end;
  finally
    for I := 0 to Names.Count - 1 do
      TJSNameEntry(Names[I]).Free;
    Names.Free;
    Funcs.Free;
  end;
end;

procedure TJSCompiler.EmitPrologue(ABody: TJSNodeList);
begin
  EmitVarDeclarations(ABody);
  EmitFunctionHoists(ABody);
end;

// Компилирует программу в верхнеуровневый прототип; completion value —
// результат последнего expression statement, иначе undefined.
// EN: Compiles program into top-level prototype; completion value is the result of the last
// EN: expression statement, otherwise undefined.
// EN: Compiles program into top-level prototype; completion value is the result of the last
// EN: expression statement, otherwise undefined.
// EN: Compiles program into top-level prototype; completion value is the result of the last
// EN: expression statement, otherwise undefined.
function TJSCompiler.CompileProgram(AProgram: TJSProgram): TJSFunctionProto;
var
  I: Integer;
  UsedScope: Boolean;
begin
  FProto := TJSFunctionProto.Create('', 0, AProgram.IsStrict);
  FProto.IsModule := FIsModule;
  if FIsModule then
    FProto.ModuleSpecifier := FSourceName;
  if FIsModule and AProgram.HasTopLevelAwait then
    FProto.IsAsync := True;
  FProto.HasDynamicScope := Self.ListHasDynamicScope(AProgram.Body);
  FHeap.NoteAllocation;
  FProto.SourceName := FSourceName;
  FProto.Chunk.MarkLine(0, 1, 1);
  Self.EmitVarDeclarations(AProgram.Body);
  // Module top-level bindings уже созданы на instantiation; отдельный
  // lexical scope здесь сломал бы live bindings экспортов.
  // EN: Module top-level bindings are already created at instantiation; a
  // separate lexical scope here would break live export bindings.
  if FIsModule then
    UsedScope := False
  else
    UsedScope := Self.BeginLexicalScope(AProgram.Body);
  Self.EmitFunctionHoists(AProgram.Body);
  if (AProgram.Body.Count > 0) and
    (AProgram.Body.NodeAt(AProgram.Body.Count - 1).Kind = nkExpressionStatement) then
  begin
    if AProgram.Body.Count > 1 then
      for I := 0 to AProgram.Body.Count - 2 do
        Self.CompileStatement(AProgram.Body.NodeAt(I));
    Self.CompileExpression(TJSExpressionStatement(
      AProgram.Body.NodeAt(AProgram.Body.Count - 1)).Expression);
    Self.EndLexicalScope(UsedScope);
    Emit(opReturn);
  end
  else
  begin
    Self.CompileStatements(AProgram.Body);
    Emit(opLoadCompletion);
    Self.EndLexicalScope(UsedScope);
    Emit(opReturn);
  end;
  Result := FProto;
  FProto := nil;
end;

// Module goal компилируется тем же путём, но без top-level lexical scope:
// bindings создаёт module instantiation, а не prologue выполнения.
// EN: The module goal uses the same pipeline without a top-level lexical
// scope: module instantiation creates bindings, not the execution prologue.
function TJSCompiler.CompileModule(AProgram: TJSProgram): TJSFunctionProto;
begin
  FIsModule := True;
  Result := CompileProgram(AProgram);
end;

// eval-код: var/function bindings размещаются в VariableEnvironment, а не в
// свежем LexicalEnvironment (см. EvalDeclarationInstantiation).
// EN: eval code: var/function bindings go to VariableEnvironment, not the new
// LexicalEnvironment (see EvalDeclarationInstantiation).
function TJSCompiler.CompileEvalProgram(
  AProgram: TJSProgram): TJSFunctionProto;
begin
  FIsEvalCode := True;
  Result := CompileProgram(AProgram);
end;

// Компилирует тело функции в отдельный TJSFunctionProto. Вложенные
// прототипы складываются в chunk родителя через AddFunction (владение).
// EN: Compiles function body into a separate TJSFunctionProto. Nested prototypes are added to
// EN: parent chunk via AddFunction (ownership transfer).
// EN: Compiles function body into a separate TJSFunctionProto. Nested prototypes are added to
// EN: parent chunk via AddFunction (ownership transfer).
// EN: Compiles function body into a separate TJSFunctionProto. Nested prototypes are added to
// EN: parent chunk via AddFunction (ownership transfer).
function TJSCompiler.CompileFunctionNode(
  AFunction: TJSFunctionNode): TJSFunctionProto;
var
  C: TJSCompiler;
  Body: TJSBlockStatement;
  I: Integer;
  UsedScope, Simple, ParamsUnique, UseSlots: Boolean;
  Names: TJSNameList;
  Funcs: TList;
begin
  C := TJSCompiler.Create(FHeap, FSourceName, FEnableLocalSlots);
  try
    CopyPrivateState(C);
    Simple := ParamsAreSimple(AFunction);
    C.FProto := TJSFunctionProto.Create(AFunction.Name,
      FunctionParamLength(AFunction), AFunction.IsStrict);
    C.FProto.IsArrow := AFunction.IsArrow;
    C.FProto.IsGenerator := AFunction.IsGenerator;
    C.FProto.IsAsync := AFunction.IsAsync;
    if FProto <> nil then
      C.FProto.ModuleSpecifier := FProto.ModuleSpecifier;
    C.FProto.HasComplexParams := not Simple;
    C.FProto.HasParameterExpressions := C.HasParameterExpressions(AFunction);
    C.FProto.HasDynamicScope :=
      C.ListHasDynamicScope(AFunction.Params) or
      C.NodeHasDynamicScope(AFunction.Body);
    if AFunction.IsArrow then
      C.FArgumentsOwner := Self.FArgumentsOwner
    else
      C.FArgumentsOwner := C.FProto;
    FHeap.NoteAllocation;
    C.FProto.SourceName := FSourceName;
    if Simple then
      for I := 0 to AFunction.Params.Count - 1 do
        C.FProto.AddParamName(
          TJSIdentifier(AFunction.Params.NodeAt(I)).Name,
          FHeap.Names.InternName(TJSIdentifier(AFunction.Params.NodeAt(I)).Name))
    else
    begin
      Names := TJSNameList.Create;
      try
        for I := 0 to AFunction.Params.Count - 1 do
          CollectPatternNames(AFunction.Params.NodeAt(I), Names, False);
        for I := 0 to Names.Count - 1 do
          C.FProto.AddParamName(Names.NameAt(I),
            FHeap.Names.InternName(Names.NameAt(I)));
      finally
        for I := 0 to Names.Count - 1 do
          TJSNameEntry(Names[I]).Free;
        Names.Free;
      end;
    end;
    C.FProto.Chunk.MarkLine(0, AFunction.Line, AFunction.Column);
    Body := TJSBlockStatement(AFunction.Body);
    ParamsUnique := Simple;
    if ParamsUnique then
    begin
      Names := TJSNameList.Create;
      try
        for I := 0 to AFunction.Params.Count - 1 do
        begin
          if Names.HasName(TJSIdentifier(AFunction.Params.NodeAt(I)).Name) then
          begin
            ParamsUnique := False;
            Break;
          end;
          Names.AddUnique(TJSIdentifier(AFunction.Params.NodeAt(I)).Name);
        end;
      finally
        for I := 0 to Names.Count - 1 do
          TJSNameEntry(Names[I]).Free;
        Names.Free;
      end;
    end;
    UseSlots := C.FEnableLocalSlots and ParamsUnique and
      C.ListAllowsLocalSlots(AFunction.Params) and
      C.NodeAllowsLocalSlots(AFunction.Body);
    if UseSlots then
    begin
      Names := TJSNameList.Create;
      Funcs := TList.Create;
      try
        for I := 0 to Body.Body.Count - 1 do
          C.CollectHoists(Body.Body.NodeAt(I), Names, Funcs);
        for I := 0 to C.FProto.ParamNames.Count - 1 do
        begin
          C.FSlotNames.AddUnique(C.FProto.ParamNames.NameAt(I));
          C.FProto.AddSlotName(C.FProto.ParamNames.NameAt(I),
            C.FProto.ParamNameIdAt(I));
        end;
        for I := 0 to Names.Count - 1 do
          if not C.FSlotNames.HasName(Names.NameAt(I)) then
          begin
            C.FSlotNames.AddUnique(Names.NameAt(I));
            C.FProto.AddSlotName(Names.NameAt(I),
              FHeap.Names.InternName(Names.NameAt(I)));
          end;
        C.FProto.UseLocalSlots := True;
      finally
        for I := 0 to Names.Count - 1 do
          TJSNameEntry(Names[I]).Free;
        Names.Free;
        Funcs.Free;
      end;
    end;
    if not Simple then
      C.EmitParameterInitializers(AFunction);
    if C.HasParameterExpressions(AFunction) then
    begin
      C.Emit(opPushVarEnv);
      Inc(C.FScopeDepth);
      C.FBodyVarEnvActive := True;
    end;
    C.EmitVarDeclarations(Body.Body);
    UsedScope := C.BeginLexicalScope(Body.Body);
    C.EmitFunctionHoists(Body.Body);
    // Граница генератора: параметры/hoisting уже выполнены при вызове,
    // тело начнёт исполняться только с первого next().
    // EN: Generator boundary: parameters/hoisting already ran at call time,
    // the body starts only on the first next().
    if C.FProto.IsGenerator then
      C.Emit(opGeneratorStart);
    C.CompileStatements(Body.Body);
    C.Emit(opLoadUndefined);
    C.EndLexicalScope(UsedScope);
    if C.FBodyVarEnvActive then
    begin
      C.Emit(opPopScope);
      Dec(C.FScopeDepth);
    end;
    C.Emit(opReturn);
    C.ExportPrivateState;
    Result := C.FProto;
    C.FProto := nil;
  finally
    C.Free;
  end;
end;

procedure TJSCompiler.CompileStatements(ABody: TJSNodeList);
var
  I, J: Integer;
  N: TJSNode;
  D: TJSVariableDeclarator;
begin
  // Hidden disposer vars живут в текущем block env и доступны finalizer-у.
  // EN: Hidden disposer vars live in the current block env and are visible to
  // the finalizer.
  for I := 0 to ABody.Count - 1 do
  begin
    N := ABody.NodeAt(I);
    if (N.Kind = nkVarStatement) and TJSVariableStatement(N).IsUsing then
      for J := 0 to TJSVariableStatement(N).Declarations.Count - 1 do
      begin
        D := TJSVariableDeclarator(TJSVariableStatement(N).Declarations.NodeAt(J));
        if D.HiddenName = '' then
        begin
          Inc(FTempCounter);
          D.HiddenName := UnicodeString('$using') +
            UnicodeString(IntToStr(FTempCounter));
          Emit(opDeclareVar, AddName(D.HiddenName));
        end;
      end;
  end;
  Self.CompileStatementsFrom(ABody, 0);
end;

procedure TJSCompiler.CompileStatementsFrom(ABody: TJSNodeList;
  AStart: Integer);
var
  I: Integer;
begin
  I := AStart;
  while I < ABody.Count do
  begin
    if (ABody.NodeAt(I).Kind = nkVarStatement) and
      TJSVariableStatement(ABody.NodeAt(I)).IsUsing then
    begin
      Self.CompileUsingStatement(ABody, I);
      Exit;
    end;
    Self.CompileStatement(ABody.NodeAt(I));
    Inc(I);
  end;
end;

procedure TJSCompiler.CompileUsingTry(ABody: TJSNodeList;
  const AHiddenName: UnicodeString; AIsAwait: Boolean);
var
  Block, FinBlock: TJSBlockStatement;
  TryNode: TJSTryStatement;
  DisposeNode: TJSUsingDisposeStatement;
begin
  Block := TJSBlockStatement.Create(0, 0);
  Block.NoLexicalScope := True;
  Block.Body := ABody;
  FinBlock := TJSBlockStatement.Create(0, 0);
  FinBlock.NoLexicalScope := True;
  FinBlock.Body := TJSNodeList.Create;
  DisposeNode := TJSUsingDisposeStatement.Create(0, 0, AHiddenName, AIsAwait);
  FinBlock.Body.AddNode(DisposeNode);
  TryNode := TJSTryStatement.Create(0, 0, Block);
  TryNode.FinallyBlock := FinBlock;
  try
    Self.CompileTry(TryNode);
  finally
    TryNode.Block := nil;
    TryNode.FinallyBlock := nil;
    TryNode.Free;
    Block.Free;
    FinBlock.Free;
    DisposeNode.Free;
  end;
end;

procedure TJSCompiler.CompileUsingDispose(ANode: TJSUsingDisposeStatement);
begin
  if FCurrentFinallyErrorName <> '' then
    Emit(opLoadName, AddName(FCurrentFinallyErrorName))
  else
    Emit(opLoadUndefined);
  Emit(opLoadName, AddName(ANode.HiddenName));
  if ANode.IsAwait then
  begin
    Emit(opUsingDisposeAsync);
    Emit(opAwait);
    Emit(opPop);
  end
  else
    Emit(opUsingDispose);
end;

procedure TJSCompiler.CompileUsingDecl(ABody: TJSNodeList;
  AIndex, ADeclIndex: Integer);
var
  U: TJSVariableStatement;
  Decl: TJSVariableDeclarator;
  SynthU: TJSVariableStatement;
  Rest: TJSNodeList;
  I: Integer;
begin
  U := TJSVariableStatement(ABody.NodeAt(AIndex));
  Decl := TJSVariableDeclarator(U.Declarations.NodeAt(ADeclIndex));
  if Decl.Target <> nil then
    raise EJSCompileError.Create('using destructuring is not supported',
      Decl.Line, Decl.Column);
  if Decl.Init = nil then
    raise EJSCompileError.Create('using declaration requires an initializer',
      Decl.Line, Decl.Column);
  Self.CompileExpression(Decl.Init);
  Emit(opDup);
  Emit(opUsingCheck);
  Emit(opDup);
  Emit(opStoreName, AddName(Decl.HiddenName));
  Emit(opInitializeName, AddName(Decl.Name));
  Emit(opPop);

  Rest := TJSNodeList.Create;
  SynthU := nil;
  try
    if ADeclIndex + 1 < U.Declarations.Count then
    begin
      SynthU := TJSVariableStatement.Create(U.Line, U.Column);
      SynthU.DeclarationKind := dkConst;
      SynthU.IsUsing := True;
      SynthU.IsAwaitUsing := U.IsAwaitUsing;
      for I := ADeclIndex + 1 to U.Declarations.Count - 1 do
        SynthU.Declarations.AddNode(U.Declarations.NodeAt(I));
      Rest.AddNode(SynthU);
    end;
    for I := AIndex + 1 to ABody.Count - 1 do
      Rest.AddNode(ABody.NodeAt(I));
    Self.CompileUsingTry(Rest, Decl.HiddenName, U.IsAwaitUsing);
  finally
    SynthU.Free;
  end;
end;

procedure TJSCompiler.CompileUsingStatement(ABody: TJSNodeList;
  AIndex: Integer);
begin
  Self.CompileUsingDecl(ABody, AIndex, 0);
end;

// Собирает только direct lexical declarations текущего блока; вложенные
// блоки имеют собственные env.
// EN: Collects only direct lexical declarations of current block; nested blocks have their own
// EN: env.
// EN: Collects only direct lexical declarations of current block; nested blocks have their own
// EN: env.
// EN: Collects only direct lexical declarations of current block; nested blocks have their own
// EN: env.
procedure TJSCompiler.CollectLexicalDecls(ABody: TJSNodeList;
  ANames: TJSNameList);
var
  I, J: Integer;
  N: TJSNode;
  D: TJSVariableDeclarator;
begin
  for I := 0 to ABody.Count - 1 do
  begin
    N := ABody.NodeAt(I);
    if (N.Kind = nkVarStatement) and
      (TJSVariableStatement(N).DeclarationKind in [dkLet, dkConst]) then
    begin
      for J := 0 to TJSVariableStatement(N).Declarations.Count - 1 do
      begin
        D := TJSVariableDeclarator(TJSVariableStatement(N).Declarations.NodeAt(J));
        if D.Target <> nil then
          CollectPatternNames(D.Target, ANames,
            TJSVariableStatement(N).DeclarationKind = dkConst)
        else
          ANames.AddLexical(D.Name,
            TJSVariableStatement(N).DeclarationKind = dkConst);
      end;
    end
    else if (N.Kind = nkClass) and TJSClassNode(N).IsDeclaration and
      (TJSClassNode(N).Name <> '') then
      ANames.AddLexical(TJSClassNode(N).Name, False);
  end;
end;

function TJSCompiler.BeginLexicalScope(ABody: TJSNodeList): Boolean;
var
  Names: TJSNameList;
  I: Integer;
begin
  Names := TJSNameList.Create;
  try
    CollectLexicalDecls(ABody, Names);
    Result := Names.Count > 0;
    if not Result then
      Exit;
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    for I := 0 to Names.Count - 1 do
      if Names.IsConstAt(I) then
        Emit(opDeclareConst, AddName(Names.NameAt(I)))
      else
        Emit(opDeclareLet, AddName(Names.NameAt(I)));
  finally
    for I := 0 to Names.Count - 1 do
      TJSNameEntry(Names[I]).Free;
    Names.Free;
  end;
end;

procedure TJSCompiler.EndLexicalScope(AUsed: Boolean);
begin
  if not AUsed then
    Exit;
  Emit(opPopScope);
  Dec(FScopeDepth);
end;

procedure TJSCompiler.EmitPopScopes(ATargetDepth: Integer);
begin
  while FScopeDepth > ATargetDepth do
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
end;

// В точке объявления lexical binding уже создан в TDZ; остаётся вычислить
// инициализатор и вызвать opInitializeName.
// EN: At declaration point lexical binding is already created in TDZ; only initializer
// EN: evaluation and opInitializeName remain.
// EN: At declaration point lexical binding is already created in TDZ; only initializer
// EN: evaluation and opInitializeName remain.
// EN: At declaration point lexical binding is already created in TDZ; only initializer
// EN: evaluation and opInitializeName remain.
procedure TJSCompiler.CompileLexicalStatement(ANode: TJSVariableStatement);
var
  I: Integer;
  Decl: TJSVariableDeclarator;
begin
  for I := 0 to ANode.Declarations.Count - 1 do
  begin
    Decl := TJSVariableDeclarator(ANode.Declarations.NodeAt(I));
    if Decl.Target <> nil then
    begin
      if Decl.Init = nil then
        raise EJSCompileError.Create('destructuring declaration requires initializer',
          Decl.Line, Decl.Column);
      Self.CompileExpression(Decl.Init);
      CompilePattern(Decl.Target, bmInitialize);
    end
    else
    begin
      if Decl.Init <> nil then
        Self.CompileExpressionNamed(Decl.Init, Decl.Name)
      else
        Emit(opLoadUndefined);
      Emit(opInitializeName, AddName(Decl.Name));
    end;
  end;
end;

// export-обёртка не создаёт runtime-кода, кроме вычисления default expression;
// объявления внутри неё компилируются обычным путём.
// EN: An export wrapper emits no runtime code except for evaluating a default
// expression; declarations inside are compiled normally.
procedure TJSCompiler.CompileExportDeclaration(ANode: TJSExportDeclaration);
begin
  if ANode.Declaration <> nil then
    Self.CompileStatement(ANode.Declaration)
  else if ANode.DefaultExpr <> nil then
  begin
    Self.CompileExpression(ANode.DefaultExpr);
    Emit(opInitializeName, AddName('*default*'));
  end;
end;

procedure TJSCompiler.CompileStatement(ANode: TJSNode);
var
  Decl: TJSVariableDeclarator;
  I, JF, JEnd, SavedDepth, Slot, ConstIdx: Integer;
  UsedScope, HasIter: Boolean;
begin
  if ANode = nil then
    Exit;
  FProto.Chunk.MarkLine(Here, ANode.Line, ANode.Column);
  case ANode.Kind of
    nkBlock:
      begin
        if TJSBlockStatement(ANode).NoLexicalScope then
        begin
          Self.CompileStatements(TJSBlockStatement(ANode).Body);
          Exit;
        end;
        UsedScope := BeginLexicalScope(TJSBlockStatement(ANode).Body);
        if (not UsedScope) and
          HasDirectFunctions(TJSBlockStatement(ANode).Body) then
        begin
          // Block function declarations создаются в собственном блоковом env,
          // чтобы замыкание видело block let/const.
          // EN: Block function declarations are created in their own block env
          // EN: so the closure sees block let/const.
          Emit(opPushLexScope);
          Inc(FScopeDepth);
          UsedScope := True;
        end;
        if HasDirectFunctions(TJSBlockStatement(ANode).Body) then
          Self.EmitDirectFunctionHoists(TJSBlockStatement(ANode).Body);
        Self.CompileStatements(TJSBlockStatement(ANode).Body);
        EndLexicalScope(UsedScope);
      end;
    nkUsingDispose:
      Self.CompileUsingDispose(TJSUsingDisposeStatement(ANode));
    nkDestructClose:
      Emit(opDestructCloseNormal,
        AddName(TJSDestructCloseNode(ANode).HiddenName));
    nkClass:
      Self.CompileClassNode(TJSClassNode(ANode), True, '');
    nkVarStatement:
      begin
        if TJSVariableStatement(ANode).IsUsing then
          raise EJSCompileError.Create(
            'using declaration must be in a statement list/block',
            ANode.Line, ANode.Column);
        if TJSVariableStatement(ANode).DeclarationKind in [dkLet, dkConst] then
          Self.CompileLexicalStatement(TJSVariableStatement(ANode))
        else
          for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
          begin
            Decl := TJSVariableDeclarator(TJSVariableStatement(ANode).Declarations.NodeAt(I));
            if Decl.Target <> nil then
            begin
              if Decl.Init = nil then
                raise EJSCompileError.Create('destructuring declaration requires initializer',
                  Decl.Line, Decl.Column);
              Self.CompileExpression(Decl.Init);
              CompilePattern(Decl.Target, bmStore);
            end
            else if Decl.Init <> nil then
            begin
              Slot := SlotIndex(Decl.Name);
              if Slot >= 0 then
              begin
                ConstIdx := -1;
                if Decl.Init.Kind = nkLiteral then
                begin
                  if TJSLiteral(Decl.Init).LiteralKind = lkNumber then
                    ConstIdx := AddValue(FHeap.NewNumber(
                      TJSLiteral(Decl.Init).NumberValue))
                  else if TJSLiteral(Decl.Init).LiteralKind = lkString then
                    ConstIdx := AddValue(FHeap.NewString(
                      TJSLiteral(Decl.Init).StringValue));
                end;
                if (ConstIdx >= 0) and (ConstIdx <= 65535) then
                  Emit(opStoreSlotConstPop, Slot or (ConstIdx shl 16))
                else
                begin
                  Self.CompileExpressionNamed(Decl.Init, Decl.Name);
                  Emit(opStoreSlotPop, Slot);
                end;
              end
              else
              begin
                Self.CompileExpressionNamed(Decl.Init, Decl.Name);
                Emit(opStoreName, AddName(Decl.Name));
                Emit(opPop);
              end;
            end;
          end;
      end;
    nkEmptyStatement:
      ;
    nkExpressionStatement:
      begin
        FCompletionEmitted := False;
        if (TJSExpressionStatement(ANode).Expression <> nil) and
          (TJSExpressionStatement(ANode).Expression.Kind = nkAssignment) and
          (TJSAssignmentExpression(
            TJSExpressionStatement(ANode).Expression).Left.Kind = nkIdentifier) and
          (SlotIndex(TJSIdentifier(TJSAssignmentExpression(
            TJSExpressionStatement(ANode).Expression).Left).Name) >= 0) then
        begin
          FCompletionStoreSlot := True;
          try
            Self.CompileAssignment(TJSAssignmentExpression(
              TJSExpressionStatement(ANode).Expression));
          finally
            FCompletionStoreSlot := False;
          end;
          if not FCompletionEmitted then
            Emit(opSetCompletion);
        end
        else
        begin
          Self.CompileExpression(TJSExpressionStatement(ANode).Expression);
          // Запоминаем completion value для eval/циклов.
          // EN: Remember completion value for eval/loops.
          // EN: Remember completion value for eval/loops.
          // EN: Remember completion value for eval/loops.
          Emit(opSetCompletion);
        end;
      end;
    nkIf:
      begin
        Self.CompileExpression(TJSIfStatement(ANode).Test);
        JF := EmitJump(opJumpIfFalse);
        Self.CompileStatement(TJSIfStatement(ANode).Consequent);
        JEnd := EmitJump(opJump);
        Patch(JF, Here);
        Self.CompileStatement(TJSIfStatement(ANode).Alternate);
        Patch(JEnd, Here);
      end;
    nkWhile:
      Self.CompileWhile(TJSWhileStatement(ANode));
    nkDoWhile:
      Self.CompileDoWhile(TJSDoWhileStatement(ANode));
    nkFor:
      Self.CompileFor(TJSForStatement(ANode));
    nkBreak:
      Self.CompileBreak(TJSBreakStatement(ANode));
    nkContinue:
      Self.CompileContinue(TJSContinueStatement(ANode));
    nkReturn:
      begin
        HasIter := False;
        for I := 0 to FLoops.Count - 1 do
          if TLoopContext(FLoops[I]).PushesIterator then
            HasIter := True;
        if (FFinallyStack.Count = 0) and (not HasIter) then
        begin
          if FProto.IsStrict and
            IsTailCallCandidate(TJSReturnStatement(ANode).Argument) then
            Self.CompileTailCall(TJSCallExpression(
              TJSReturnStatement(ANode).Argument))
          else
          begin
            if TJSReturnStatement(ANode).Argument <> nil then
              Self.CompileExpression(TJSReturnStatement(ANode).Argument)
            else
              Emit(opLoadUndefined);
            SavedDepth := FScopeDepth;
            Self.EmitPopScopes(0);
            Emit(opReturn);
            FScopeDepth := SavedDepth;
          end;
        end
        else
        begin
          Inc(FTempCounter);
          if TJSReturnStatement(ANode).Argument <> nil then
          begin
            Self.CompileExpression(TJSReturnStatement(ANode).Argument);
            Emit(opDeclareVar, AddName('$ret' + UnicodeString(IntToStr(FTempCounter))));
            Emit(opStoreName, AddName('$ret' + UnicodeString(IntToStr(FTempCounter))));
            Emit(opPop);
          end;
          Self.EmitActiveFinallys(0);
          Self.EmitIteratorExit(nil, False);
          if TJSReturnStatement(ANode).Argument <> nil then
            Emit(opLoadName, AddName('$ret' + UnicodeString(IntToStr(FTempCounter))))
          else
            Emit(opLoadUndefined);
          SavedDepth := FScopeDepth;
          Self.EmitPopScopes(0);
          Emit(opReturn);
          FScopeDepth := SavedDepth;
        end;
      end;
    nkThrow:
      begin
        Self.CompileExpression(TJSThrowStatement(ANode).Argument);
        Emit(opThrow);
      end;
    nkFunction:
      ;
    nkImportDeclaration, nkExportAll:
      ;
    nkExportNamed, nkExportDefault:
      Self.CompileExportDeclaration(TJSExportDeclaration(ANode));
    nkDebugger:
      ;
    nkTry:
      Self.CompileTry(TJSTryStatement(ANode));
    nkSwitch:
      Self.CompileSwitch(TJSSwitchStatement(ANode));
    nkForIn:
      if TJSForInStatement(ANode).IsAwait then
        Self.CompileForAwait(TJSForInStatement(ANode))
      else
        Self.CompileForIn(TJSForInStatement(ANode));
    nkWith:
      Self.CompileWithNode(TJSWithStatement(ANode));
    nkLabeled:
      Self.CompileLabeled(TJSLabeledStatement(ANode));
  else
    raise EJSCompileError.Create('unsupported statement',
      ANode.Line, ANode.Column);
  end;
end;

function TJSCompiler.PushLoop(const ALabelName: UnicodeString): TObject;
var
  Ctx: TLoopContext;
begin
  Ctx := TLoopContext.Create(ALabelName, True);
  Ctx.Labels.Assign(FLabelStack);
  // Метки относятся только к этому циклу; вложенные циклы не должны
  // наследовать внешние метки.
  // EN: Labels apply only to this loop; nested loops must not inherit outer labels.
  // EN: Labels apply only to this loop; nested loops must not inherit outer labels.
  // EN: Labels apply only to this loop; nested loops must not inherit outer labels.
  FLabelStack.Clear;
  Ctx.FinallyDepth := FFinallyStack.Count;
  FLoops.Add(Pointer(Ctx));
  Result := Ctx;
end;

procedure TJSCompiler.PopLoop;
var
  Ctx: TLoopContext;
begin
  Ctx := TLoopContext(FLoops.Last);
  FLoops.Delete(FLoops.Count - 1);
  Ctx.Free;
end;

function TJSCompiler.FindBreakLoop(const ALabelName: UnicodeString): TObject;
var
  I: Integer;
  Ctx: TLoopContext;
begin
  for I := FLoops.Count - 1 downto 0 do
  begin
    Ctx := TLoopContext(FLoops[I]);
    if ALabelName <> '' then
    begin
      if (Ctx.LabelName = ALabelName) or
        (Ctx.Labels.IndexOf(ALabelName) >= 0) then
        Exit(Ctx);
    end
    else if Ctx.IsBreakable then
      Exit(Ctx);
  end;
  Result := nil;
end;

function TJSCompiler.FindContinueLoop(const ALabelName: UnicodeString): TObject;
var
  I: Integer;
  Ctx: TLoopContext;
begin
  for I := FLoops.Count - 1 downto 0 do
  begin
    Ctx := TLoopContext(FLoops[I]);
    if Ctx.IsLoop then
    begin
      if (ALabelName = '') or (Ctx.LabelName = ALabelName) or
        (Ctx.Labels.IndexOf(ALabelName) >= 0) then
        Exit(Ctx);
    end;
  end;
  Result := nil;
end;

procedure TJSCompiler.CompileBreak(ANode: TJSBreakStatement);
var
  Ctx: TLoopContext;
  P, SavedDepth: Integer;
begin
  Ctx := TLoopContext(Self.FindBreakLoop(ANode.LabelName));
  if Ctx = nil then
    raise EJSCompileError.Create('break outside of loop', ANode.Line,
      ANode.Column);
  Self.EmitActiveFinallys(Ctx.FinallyDepth);
  Self.EmitIteratorExit(Ctx, True);
  // Break завершает цикл с empty completion value (важно для eval).
  // EN: Break exits loop with empty completion value (important for eval).
  // EN: Break exits loop with empty completion value (important for eval).
  // EN: Break exits loop with empty completion value (important for eval).
  if Ctx.IsLoop then
    Emit(opClearCompletion);
  SavedDepth := FScopeDepth;
  Self.EmitPopScopes(Ctx.ScopeDepth);
  P := Self.EmitJump(opJump);
  FScopeDepth := SavedDepth;
  Self.AddPatch(Ctx.BreakPatches, P);
end;

procedure TJSCompiler.CompileContinue(ANode: TJSContinueStatement);
var
  Ctx: TLoopContext;
  P, SavedDepth: Integer;
begin
  Ctx := TLoopContext(Self.FindContinueLoop(ANode.LabelName));
  if Ctx = nil then
    raise EJSCompileError.Create('continue outside of loop', ANode.Line,
      ANode.Column);
  Self.EmitActiveFinallys(Ctx.FinallyDepth);
  Self.EmitIteratorExit(Ctx, False);
  SavedDepth := FScopeDepth;
  Self.EmitPopScopes(Ctx.ContinueScopeDepth);
  P := Self.EmitJump(opJump);
  FScopeDepth := SavedDepth;
  Self.AddPatch(Ctx.ContinuePatches, P);
end;

// while: тест в начале, обратный переход в конце; continue патчится на тест.
// EN: while: test at start, backward jump at end; continue is patched to test.
// EN: while: test at start, backward jump at end; continue is patched to test.
// EN: while: test at start, backward jump at end; continue is patched to test.
procedure TJSCompiler.CompileWhile(ANode: TJSWhileStatement);
var
  LoopStart, JF, EndPC: Integer;
  Ctx: TLoopContext;
begin
  LoopStart := Here;
  Self.CompileExpression(ANode.Test);
  JF := Self.EmitJump(opJumpIfFalse);
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  Ctx.ContinueTarget := LoopStart;
  Emit(opResetCompletion);
  Self.CompileStatement(ANode.Body);
  Emit(opJump, LoopStart);
  EndPC := Here;
  Patch(JF, EndPC);
  Self.PatchAll(Ctx.BreakPatches, EndPC);
  Self.PatchAll(Ctx.ContinuePatches, LoopStart);
  Self.PopLoop;
end;

// do-while: тело выполняется хотя бы раз; continue ведёт на проверку условия.
// EN: do-while: body runs at least once; continue goes to condition check.
// EN: do-while: body runs at least once; continue goes to condition check.
// EN: do-while: body runs at least once; continue goes to condition check.
procedure TJSCompiler.CompileDoWhile(ANode: TJSDoWhileStatement);
var
  LoopStart, EndPC: Integer;
  Ctx: TLoopContext;
begin
  LoopStart := Here;
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  Emit(opResetCompletion);
  Self.CompileStatement(ANode.Body);
  Ctx.ContinueTarget := Here;
  Self.CompileExpression(ANode.Test);
  Emit(opJumpIfTrue, LoopStart);
  EndPC := Here;
  Self.PatchAll(Ctx.BreakPatches, EndPC);
  Self.PatchAll(Ctx.ContinuePatches, Ctx.ContinueTarget);
  Self.PopLoop;
end;

// Обёртка тела итерации/цикла с using: синтетический try/finally вызывает
// dispose ресурса на нормальном, abrupt-, return- и break/continue-путях.
// EN: Wraps a loop iteration/body with using: a synthetic try/finally disposes
// the resource on normal, abrupt, return, and break/continue paths.
procedure TJSCompiler.CompileLoopUsingBody(ABody: TJSNode;
  const AHiddenName: UnicodeString; AIsAwait: Boolean);
var
  BlockNode, FinBlock: TJSBlockStatement;
  TryNode: TJSTryStatement;
  DisposeNode: TJSUsingDisposeStatement;
begin
  BlockNode := TJSBlockStatement.Create(0, 0);
  BlockNode.NoLexicalScope := True;
  BlockNode.Body := TJSNodeList.Create;
  BlockNode.Body.AddNode(ABody);
  FinBlock := TJSBlockStatement.Create(0, 0);
  FinBlock.NoLexicalScope := True;
  FinBlock.Body := TJSNodeList.Create;
  DisposeNode := TJSUsingDisposeStatement.Create(0, 0, AHiddenName,
    AIsAwait);
  FinBlock.Body.AddNode(DisposeNode);
  TryNode := TJSTryStatement.Create(0, 0, BlockNode);
  TryNode.FinallyBlock := FinBlock;
  try
    Self.CompileTry(TryNode);
  finally
    TryNode.Block := nil;
    TryNode.FinallyBlock := nil;
    TryNode.Free;
    BlockNode.Free;
    FinBlock.Free;
    DisposeNode.Free;
  end;
end;

// for (using x = init; test; update) body: using-объявление живёт в
// loopEnv и освобождается в конце всего for-оператора (включая ошибку
// последующего инициализатора). Lowering переиспользует CompileUsingDecl
// с синтетическим for без init внутри try/finally.
// EN: for (using x = init; test; update) body: the using declaration lives in
// loopEnv and is disposed at the end of the whole for statement (including a
// later initializer failure). Lowering reuses CompileUsingDecl with a
// synthetic init-less for inside try/finally.
procedure TJSCompiler.CompileForUsingInit(ANode: TJSForStatement);
var
  VS: TJSVariableStatement;
  I: Integer;
  D: TJSVariableDeclarator;
  SynthFor: TJSForStatement;
  BodyList: TJSNodeList;
begin
  VS := TJSVariableStatement(ANode.Init);
  Emit(opPushLexScope);
  Inc(FScopeDepth);
  for I := 0 to VS.Declarations.Count - 1 do
  begin
    D := TJSVariableDeclarator(VS.Declarations.NodeAt(I));
    if D.Target <> nil then
      raise EJSCompileError.Create('using destructuring is not supported',
        D.Line, D.Column);
    Emit(opDeclareConst, AddName(D.Name));
    if D.HiddenName = '' then
    begin
      Inc(FTempCounter);
      D.HiddenName := UnicodeString('$using') +
        UnicodeString(IntToStr(FTempCounter));
    end;
    Emit(opDeclareVar, AddName(D.HiddenName));
  end;
  SynthFor := TJSForStatement.Create(ANode.Line, ANode.Column, nil, ANode.Test,
    ANode.Update, ANode.Body);
  BodyList := TJSNodeList.Create;
  try
    BodyList.AddNode(VS);
    BodyList.AddNode(SynthFor);
    Self.CompileUsingDecl(BodyList, 0, 0);
  finally
    BodyList.Free;
    SynthFor.Free;
  end;
  Emit(opPopScope);
  Dec(FScopeDepth);
end;

// for: init/test/update/body; continue патчится на update, затем обратный
// переход на тест.
// EN: for: init/test/update/body; continue is patched to update, then backward jump to test.
// EN: for: init/test/update/body; continue is patched to update, then backward jump to test.
// EN: for: init/test/update/body; continue is patched to update, then backward jump to test.
procedure TJSCompiler.CompileFor(ANode: TJSForStatement);
var
  LoopStart, JF, EndPC, ExitPC, TestStart, I: Integer;
  Ctx: TLoopContext;
  HasLexScope: Boolean;
  D: TJSVariableDeclarator;
  VS: TJSVariableStatement;
  Names: TJSNameList;
  J: Integer;
begin
  if (ANode.Init <> nil) and (ANode.Init.Kind = nkVarStatement) and
    TJSVariableStatement(ANode.Init).IsUsing then
  begin
    Self.CompileForUsingInit(ANode);
    Exit;
  end;
  HasLexScope := False;
  if ANode.Init <> nil then
  begin
    if (ANode.Init.Kind = nkVarStatement) and
      (TJSVariableStatement(ANode.Init).DeclarationKind in [dkLet, dkConst]) then
    begin
      HasLexScope := True;
      Emit(opPushLexScope);
      Inc(FScopeDepth);
      VS := TJSVariableStatement(ANode.Init);
      for I := 0 to VS.Declarations.Count - 1 do
      begin
        D := TJSVariableDeclarator(VS.Declarations.NodeAt(I));
        if D.Target <> nil then
        begin
          Names := TJSNameList.Create;
          try
            CollectPatternNames(D.Target, Names, VS.DeclarationKind = dkConst);
            for J := 0 to Names.Count - 1 do
              if VS.DeclarationKind = dkConst then
                Emit(opDeclareConst, AddName(Names.NameAt(J)))
              else
                Emit(opDeclareLet, AddName(Names.NameAt(J)));
          finally
            for J := 0 to Names.Count - 1 do
              TJSNameEntry(Names[J]).Free;
            Names.Free;
          end;
        end
        else if VS.DeclarationKind = dkConst then
          Emit(opDeclareConst, AddName(D.Name))
        else
          Emit(opDeclareLet, AddName(D.Name));
      end;
      Self.CompileLexicalStatement(VS);
    end
    else if ANode.Init.Kind = nkVarStatement then
      Self.CompileStatement(ANode.Init)
    else
    begin
      Self.CompileExpression(ANode.Init);
      Emit(opPop);
    end;
  end;
  LoopStart := Here;
  JF := -1;
  if ANode.Test <> nil then
  begin
    TestStart := Here;
    Self.CompileExpression(ANode.Test);
    JF := Self.EmitJump(opJumpIfFalse);
  end
  else
    TestStart := LoopStart;
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ContinueScopeDepth := FScopeDepth;
  if HasLexScope then
    Ctx.ScopeDepth := FScopeDepth - 1
  else
    Ctx.ScopeDepth := FScopeDepth;
  Emit(opResetCompletion);
  Self.CompileStatement(ANode.Body);
  Ctx.ContinueTarget := Here;
  if HasLexScope then
    Emit(opRenewLexScope);
  if ANode.Update <> nil then
  begin
    Self.CompileExpression(ANode.Update);
    Emit(opPop);
  end;
  Emit(opJump, TestStart);
  EndPC := Here;
  if JF >= 0 then
    Patch(JF, EndPC);
  if HasLexScope then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  ExitPC := Here;
  Self.PatchAll(Ctx.BreakPatches, ExitPC);
  Self.PatchAll(Ctx.ContinuePatches, Ctx.ContinueTarget);
  Self.PopLoop;
end;

function TJSCompiler.MapBinaryOp(const AOp: UnicodeString): TJSOPCode;
begin
  if AOp = '+' then Result := opAdd
  else if AOp = '-' then Result := opSub
  else if AOp = '*' then Result := opMul
  else if AOp = '/' then Result := opDiv
  else if AOp = '%' then Result := opMod
  else if AOp = '**' then Result := opPow
  else if AOp = '&' then Result := opBitAnd
  else if AOp = '|' then Result := opBitOr
  else if AOp = '^' then Result := opBitXor
  else if AOp = '<<' then Result := opShl
  else if AOp = '>>' then Result := opShr
  else if AOp = '>>>' then Result := opUShr
  else if AOp = '==' then Result := opEq
  else if AOp = '!=' then Result := opNe
  else if AOp = '===' then Result := opStrictEq
  else if AOp = '!==' then Result := opStrictNe
  else if AOp = '<' then Result := opLt
  else if AOp = '>' then Result := opGt
  else if AOp = '<=' then Result := opLe
  else if AOp = '>=' then Result := opGe
  else if AOp = 'in' then Result := opIn
  else if AOp = 'instanceof' then Result := opInstanceOf
  else
    raise EJSCompileError.Create('unsupported binary operator', 0, 0);
end;

function TJSCompiler.MapCompoundOp(const AOp: UnicodeString): TJSOPCode;
begin
  if AOp = '+=' then Result := opAdd
  else if AOp = '-=' then Result := opSub
  else if AOp = '*=' then Result := opMul
  else if AOp = '/=' then Result := opDiv
  else if AOp = '%=' then Result := opMod
  else if AOp = '**=' then Result := opPow
  else if AOp = '&=' then Result := opBitAnd
  else if AOp = '|=' then Result := opBitOr
  else if AOp = '^=' then Result := opBitXor
  else if AOp = '<<=' then Result := opShl
  else if AOp = '>>=' then Result := opShr
  else if AOp = '>>>=' then Result := opUShr
  else
    raise EJSCompileError.Create('unsupported assignment operator', 0, 0);
end;

procedure TJSCompiler.CompileExpression(ANode: TJSNode);
var
  Lit: TJSLiteral;
  I, Idx, Count: Integer;
  FuncProto: TJSFunctionProto;
  P: TJSPropertyNode;
  HasSpread: Boolean;
  Elem: TJSNode;
  Tpl: TJSTemplateLiteral;
  Tag: TJSTaggedTemplateExpression;
  Name: UnicodeString;
begin
  if ANode = nil then
  begin
    Emit(opLoadUndefined);
    Exit;
  end;
  FProto.Chunk.MarkLine(Here, ANode.Line, ANode.Column);
  case ANode.Kind of
    nkIdentifier:
      begin
        if (Length(TJSIdentifier(ANode).Name) > 0) and
          (TJSIdentifier(ANode).Name[1] = '#') then
          raise EJSCompileError.Create('unexpected private name', ANode.Line,
            ANode.Column);
        if TJSIdentifier(ANode).Name = 'arguments' then
          NoteArgumentsUse;
        I := SlotIndex(TJSIdentifier(ANode).Name);
        if I >= 0 then
          Emit(opLoadSlot, I)
        else
          Emit(opLoadName, AddName(TJSIdentifier(ANode).Name));
      end;
    nkPrivateIn:
      begin
        Self.CompileExpression(TJSPrivateInExpression(ANode).ObjectExpr);
        Emit(opPrivateIn, AddName(PrivateTarget(
          TJSPrivateInExpression(ANode).Name, ANode.Line, ANode.Column)));
      end;
    nkThis:
      Emit(opLoadThis);
    nkSuper:
      raise EJSCompileError.Create('invalid super reference',
        ANode.Line, ANode.Column);
    nkNewTarget:
      Emit(opLoadNewTarget);
    nkImportExpression:
      begin
        Self.CompileExpression(TJSImportExpression(ANode).Source);
        if TJSImportExpression(ANode).Options <> nil then
          Self.CompileExpression(TJSImportExpression(ANode).Options)
        else
          Emit(opLoadUndefined);
        Emit(opImport);
      end;
    nkImportMeta:
      Emit(opImportMeta);
    nkLiteral:
      begin
        Lit := TJSLiteral(ANode);
        case Lit.LiteralKind of
          lkNull: Emit(opLoadNull);
          lkBoolean:
            if Lit.BoolValue then Emit(opLoadTrue) else Emit(opLoadFalse);
          lkNumber:
            Emit(opLoadConst, AddValue(FHeap.NewNumber(Lit.NumberValue)));
          lkBigInt:
            Emit(opLoadConst, AddValue(FHeap.NewBigInt(Lit.StringValue)));
          lkString:
            Emit(opLoadConst, AddValue(FHeap.NewString(Lit.StringValue)));
          lkRegExp:
            Emit(opLoadConst, FProto.Chunk.AddRegExp(Lit.RegExpPattern,
              Lit.RegExpFlags));
        end;
      end;
    nkTemplate:
      begin
        Tpl := TJSTemplateLiteral(ANode);
        Emit(opLoadConst, AddValue(FHeap.NewString(Tpl.Quasis.PartAt(0).Text)));
        for I := 0 to Tpl.Expressions.Count - 1 do
        begin
          // Template substitution использует абстрактный ToString (hint string),
          // а не ToPrimitive(default) обычного `+`.
          // EN: Template substitution uses abstract ToString (string hint), not
          // EN: the ToPrimitive(default) of ordinary `+`.
          Self.CompileExpression(Tpl.Expressions.NodeAt(I));
          Emit(opToString);
          Emit(opLoadConst, AddValue(FHeap.NewString(
            Tpl.Quasis.PartAt(I + 1).Text)));
          Emit(opAdd);
          Emit(opAdd);
        end;
      end;
    nkTaggedTemplate:
      begin
        Tag := TJSTaggedTemplateExpression(ANode);
        if (Tag.Tag <> nil) and (Tag.Tag.Kind = nkMember) then
        begin
          if TJSMemberExpression(Tag.Tag).Computed then
          begin
            Self.CompileExpression(TJSMemberExpression(Tag.Tag).ObjectExpr);
            Emit(opDup);
            Self.CompileExpression(TJSMemberExpression(Tag.Tag).PropertyExpr);
            Emit(opGetPropDyn);
          end
          else
          begin
            Name := TJSIdentifier(TJSMemberExpression(Tag.Tag).PropertyExpr).Name;
            Self.CompileExpression(TJSMemberExpression(Tag.Tag).ObjectExpr);
            Emit(opDup);
            Emit(opGetProp, AddName(Name));
          end;
        end
        else
        begin
          Emit(opLoadUndefined);
          Self.CompileExpression(Tag.Tag);
        end;
        Self.CompileTemplateArray(Tag.Template.Quasis);
        Emit(opDup);
        Self.CompileTemplateArray(Tag.Template.Raws);
        Emit(opFreezeObject);
        Emit(opPutProp, AddName('raw'));
        Emit(opPop);
        Emit(opFreezeObject);
        for I := 0 to Tag.Template.Expressions.Count - 1 do
          Self.CompileExpression(Tag.Template.Expressions.NodeAt(I));
        Emit(opCall, 1 + Tag.Template.Expressions.Count);
      end;
    nkArrayLiteral:
      begin
        Count := TJSArrayLiteral(ANode).Elements.Count;
        HasSpread := False;
        for I := 0 to Count - 1 do
          if (TJSArrayLiteral(ANode).Elements.NodeAt(I) <> nil) and
            (TJSArrayLiteral(ANode).Elements.NodeAt(I).Kind = nkSpread) then
            HasSpread := True;
        Emit(opNewArray);
        if HasSpread then
        begin
          for I := 0 to Count - 1 do
          begin
            Elem := TJSArrayLiteral(ANode).Elements.NodeAt(I);
            if Elem = nil then
              Emit(opArrayHole)
            else if Elem.Kind = nkSpread then
            begin
              Self.CompileExpression(TJSSpreadExpression(Elem).Argument);
              Emit(opArraySpread);
            end
            else
            begin
              Emit(opDup);
              Self.CompileExpression(Elem);
              Emit(opArrayAppend);
            end;
          end;
        end
        else
        begin
          for I := 0 to Count - 1 do
          begin
            if TJSArrayLiteral(ANode).Elements.NodeAt(I) = nil then
              Continue;
            Emit(opDup);
            Emit(opLoadConst, AddValue(FHeap.NewNumber(I)));
            Self.CompileExpression(TJSArrayLiteral(ANode).Elements.NodeAt(I));
            Emit(opInitPropDyn);
            Emit(opPop);
          end;
          Emit(opDup);
          Emit(opLoadConst, AddValue(FHeap.NewString('length')));
          Emit(opLoadConst, AddValue(FHeap.NewNumber(Count)));
          Emit(opPutPropDyn);
          Emit(opPop);
        end;
      end;
    nkObjectLiteral:
      begin
        Emit(opNewObject);
        for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
        begin
          P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
          if P.ObjKind = opkSpread then
          begin
            Self.CompileExpression(P.Value);
            Emit(opSpreadObject);
          end
          else if P.ObjKind = opkInit then
          begin
            Emit(opDup);
            if P.KeyExpr <> nil then
              Self.CompileExpression(P.KeyExpr)
            else
              Emit(opLoadConst, AddValue(FHeap.NewString(P.KeyName)));
            if P.IsMethod then
            begin
              FuncProto := Self.CompileFunctionNode(TJSFunctionNode(P.Value));
              FuncProto.IsMethod := True;
              if P.KeyName <> '' then
                FuncProto.Name := P.KeyName;
              Idx := FProto.Chunk.AddFunction(FuncProto);
              Emit(opNewClosure, Idx);
              if P.KeyExpr <> nil then
                Emit(opSetFunctionNameUnder, 0);
            end
            else if P.KeyExpr <> nil then
            begin
              Self.CompileExpression(P.Value);
              if Self.IsAnonymousFunctionDefinitionNode(P.Value) then
                Emit(opSetFunctionNameUnder, 0);
            end
            else
              Self.CompileExpressionNamed(P.Value, P.KeyName);
            Emit(opInitPropDyn);
            Emit(opPop);
          end
          else if P.KeyExpr <> nil then
          begin
            // Computed accessor: [Obj, Key, Fn] -> define_getter_dyn/setter_dyn.
            // EN: Computed accessor: [Obj, Key, Fn] -> define_getter_dyn/setter_dyn.
            Emit(opDup);
            Self.CompileExpression(P.KeyExpr);
            Self.CompileExpression(P.Value);
            if P.ObjKind = opkGet then
            begin
              Emit(opSetFunctionNameUnder, 1);
              Emit(opDefineGetterDyn);
            end
            else
            begin
              Emit(opSetFunctionNameUnder, 2);
              Emit(opDefineSetterDyn);
            end;
          end
          else
          begin
            Emit(opDup);
            if P.ObjKind = opkGet then
              Self.CompileExpressionNamed(P.Value, 'get ' + P.KeyName)
            else
              Self.CompileExpressionNamed(P.Value, 'set ' + P.KeyName);
            if P.ObjKind = opkGet then
              Emit(opPutGetter, AddName(P.KeyName))
            else
              Emit(opPutSetter, AddName(P.KeyName));
          end;
        end;
      end;
    nkFunction:
      begin
        FuncProto := Self.CompileFunctionNode(TJSFunctionNode(ANode));
        // Named function expression создаёт binding своего имени в closure.
        // EN: Named function expression creates a binding of its own name in a closure.
        // EN: Named function expression creates a binding of its own name in a closure.
        // EN: Named function expression creates a binding of its own name in a closure.
        if TJSFunctionNode(ANode).Name <> '' then
          FuncProto.BindSelf := True;
        Idx := FProto.Chunk.AddFunction(FuncProto);
        Emit(opNewClosure, Idx);
      end;
    nkClass:
      Self.CompileClassNode(TJSClassNode(ANode), False, '');
    nkSequence:
      begin
        Count := TJSSequenceExpression(ANode).Expressions.Count;
        for I := 0 to Count - 1 do
        begin
          Self.CompileExpression(TJSSequenceExpression(ANode).Expressions.NodeAt(I));
          if I < Count - 1 then
            Emit(opPop);
        end;
      end;
    nkUnary:
      begin
        if TJSUnaryExpression(ANode).Op = 'delete' then
          Self.CompileDelete(TJSUnaryExpression(ANode).Argument)
        else if TJSUnaryExpression(ANode).Op = 'typeof' then
        begin
          if TJSUnaryExpression(ANode).Argument.Kind = nkIdentifier then
          begin
            if TJSIdentifier(TJSUnaryExpression(ANode).Argument).Name =
              'arguments' then
              NoteArgumentsUse;
            I := SlotIndex(TJSIdentifier(TJSUnaryExpression(ANode).Argument).Name);
            if I >= 0 then
            begin
              Emit(opLoadSlot, I);
              Emit(opTypeOf);
            end
            else
              Emit(opTypeOfName, AddName(TJSIdentifier(
                TJSUnaryExpression(ANode).Argument).Name));
          end
          else
          begin
            Self.CompileExpression(TJSUnaryExpression(ANode).Argument);
            Emit(opTypeOf);
          end;
        end
        else if TJSUnaryExpression(ANode).Op = 'void' then
        begin
          Self.CompileExpression(TJSUnaryExpression(ANode).Argument);
          Emit(opVoid);
        end
        else
        begin
          Self.CompileExpression(TJSUnaryExpression(ANode).Argument);
          if TJSUnaryExpression(ANode).Op = '+' then Emit(opPos)
          else if TJSUnaryExpression(ANode).Op = '-' then Emit(opNeg)
          else if TJSUnaryExpression(ANode).Op = '~' then Emit(opBitNot)
          else if TJSUnaryExpression(ANode).Op = '!' then Emit(opNot)
          else
            raise EJSCompileError.Create('unsupported unary operator',
              ANode.Line, ANode.Column);
        end;
      end;
    nkBinary:
      Self.CompileBinary(TJSBinaryExpression(ANode));
    nkLogical:
      Self.CompileLogical(TJSLogicalExpression(ANode));
    nkAssignment:
      Self.CompileAssignment(TJSAssignmentExpression(ANode));
    nkConditional:
      begin
        Self.CompileExpression(TJSConditionalExpression(ANode).Test);
        Idx := Self.EmitJump(opJumpIfFalse);
        Self.CompileExpression(TJSConditionalExpression(ANode).Consequent);
        I := Self.EmitJump(opJump);
        Patch(Idx, Here);
        Self.CompileExpression(TJSConditionalExpression(ANode).Alternate);
        Patch(I, Here);
      end;
    nkUpdate:
      Self.CompileUpdate(TJSUpdateExpression(ANode));
    nkCall:
      if JSHasOptionalChain(ANode) then
        Self.CompileChainValue(ANode)
      else
        Self.CompileCall(TJSCallExpression(ANode));
    nkNew:
      Self.CompileNew(TJSNewExpression(ANode));
    nkMember:
      if JSHasOptionalChain(ANode) then
        Self.CompileChainValue(ANode)
      else
        Self.CompileMemberGet(TJSMemberExpression(ANode));
    nkYield:
      Self.CompileYield(TJSYieldExpression(ANode));
    nkAwait:
      Self.CompileAwait(TJSAwaitExpression(ANode));
  else
    raise EJSCompileError.Create('unsupported expression', ANode.Line,
      ANode.Column);
  end;
end;

// await: операнд вычисляется и уходит в Promise; кадр приостанавливается.
// При fulfillment VM кладёт значение на стек, при rejection вводит исключение
// в точку await. Специального return-пути нет: async-функция не принимает
// внешний return().
// EN: await: the operand is evaluated and passed to a Promise; the frame
// suspends. On fulfillment the VM pushes the value; on rejection it injects an
// exception at the await point. There is no special return path: async
// functions do not accept an external return().
procedure TJSCompiler.CompileAwait(ANode: TJSAwaitExpression);
begin
  if not FProto.IsAsync then
    raise EJSCompileError.Create('await outside of async function', ANode.Line,
      ANode.Column);
  if ANode.Argument <> nil then
    Self.CompileExpression(ANode.Argument)
  else
    Emit(opLoadUndefined);
  Emit(opAwait);
end;

// yield/yield*: при normal-resume операндный стек получает значение из
// next(arg); при return() управление уходит на сгенерированный путь,
// который выполняет активные finally/iterator-close и возвращает значение;
// throw() вводится VM прямо в точке yield и ловится обычными try/catch.
// EN: yield/yield*: on normal resume the operand stack receives next(arg);
// return() jumps to a generated path that runs active finally/iterator-close
// and returns the value; throw() is injected by the VM at the yield point and
// is caught by ordinary try/catch.
procedure TJSCompiler.CompileYield(ANode: TJSYieldExpression);
var
  RetPatch, NormalJump, RetTarget, SavedDepth: Integer;
  Hidden: UnicodeString;
begin
  if not FProto.IsGenerator then
    raise EJSCompileError.Create('yield outside of generator', ANode.Line,
      ANode.Column);
  if ANode.Argument <> nil then
    Self.CompileExpression(ANode.Argument)
  else
    Emit(opLoadUndefined);
  if ANode.Delegate then
  begin
    if FProto.IsAsync then
      RetPatch := Self.EmitJump(opAsyncYieldStar)
    else
      RetPatch := Self.EmitJump(opYieldStar);
  end
  else
  begin
    Emit(opYield);
    RetPatch := Self.EmitJump(opYieldCheckReturn);
  end;
  NormalJump := Self.EmitJump(opJump);
  RetTarget := Here;
  Patch(RetPatch, RetTarget);
  // Значение return() лежит на стеке; фиксируем его в скрытой привязке,
  // чтобы finally мог свободно использовать стек и сам содержать yield.
  // EN: The return() value is on the stack; store it in a hidden binding so
  // finally can use the stack freely and may itself contain yield.
  Inc(FTempCounter);
  Hidden := UnicodeString('$yield') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(Hidden));
  Emit(opStoreName, AddName(Hidden));
  Emit(opPop);
  Self.EmitActiveFinallys(0);
  Self.EmitIteratorExit(nil, False);
  Emit(opLoadName, AddName(Hidden));
  SavedDepth := FScopeDepth;
  Self.EmitPopScopes(0);
  Emit(opReturn);
  FScopeDepth := SavedDepth;
  Patch(NormalJump, Here);
end;

procedure TJSCompiler.CompileBinary(ANode: TJSBinaryExpression);
var
  N: Double;
  LSlot, RSlot, PackedSlots, ConstIdx: Integer;
begin
  LSlot := -1;
  RSlot := -1;
  if (ANode.Left <> nil) and (ANode.Left.Kind = nkIdentifier) then
    LSlot := SlotIndex(TJSIdentifier(ANode.Left).Name);
  if (ANode.Right <> nil) and (ANode.Right.Kind = nkIdentifier) then
    RSlot := SlotIndex(TJSIdentifier(ANode.Right).Name);
  // Числовой литерал справа от bitwise-оператора не нужно грузить на стек:
  // const-opcode сам применяет ToInt32 к константе.
  // EN: Numeric literal on the right of bitwise operator does not need to be pushed: const-opcode
  // EN: applies ToInt32 to constant itself.
  // EN: Numeric literal on the right of bitwise operator does not need to be pushed: const-opcode
  // EN: applies ToInt32 to constant itself.
  // EN: Numeric literal on the right of bitwise operator does not need to be pushed: const-opcode
  // EN: applies ToInt32 to constant itself.
  if (ANode.Right <> nil) and (ANode.Right.Kind = nkLiteral) and
    (TJSLiteral(ANode.Right).LiteralKind = lkNumber) then
  begin
    N := TJSLiteral(ANode.Right).NumberValue;
    if ANode.Op = '&' then
    begin
      ConstIdx := AddValue(FHeap.NewNumber(N));
      if (LSlot >= 0) and (ConstIdx <= 65535) then
        Emit(opBitAndConstSlot, (LSlot and $FFFF) or (ConstIdx shl 16))
      else
      begin
        Self.CompileExpression(ANode.Left);
        Emit(opBitAndConst, ConstIdx);
      end;
      Exit;
    end
    else if ANode.Op = '|' then
    begin
      ConstIdx := AddValue(FHeap.NewNumber(N));
      if (LSlot >= 0) and (ConstIdx <= 65535) then
        Emit(opBitOrConstSlot, (LSlot and $FFFF) or (ConstIdx shl 16))
      else
      begin
        Self.CompileExpression(ANode.Left);
        Emit(opBitOrConst, ConstIdx);
      end;
      Exit;
    end;
  end;
  if (LSlot >= 0) and (RSlot >= 0) then
  begin
    PackedSlots := (LSlot and $FFFF) or ((RSlot and $FFFF) shl 16);
    if ANode.Op = '+' then
      Emit(opAddSlot2, PackedSlots)
    else
    begin
      Emit(opLoadSlot2, PackedSlots);
      Emit(Self.MapBinaryOp(ANode.Op));
    end;
    Exit;
  end;
  if (RSlot >= 0) and (ANode.Op = '+') then
  begin
    Self.CompileExpression(ANode.Left);
    Emit(opAddSlot, RSlot);
    Exit;
  end;
  Self.CompileExpression(ANode.Left);
  Self.CompileExpression(ANode.Right);
  Emit(Self.MapBinaryOp(ANode.Op));
end;

procedure TJSCompiler.CompileLogical(ANode: TJSLogicalExpression);
var
  JF: Integer;
begin
  Self.CompileExpression(ANode.Left);
  Emit(opDup);
  if ANode.Op = '&&' then
    JF := Self.EmitJump(opJumpIfFalse)
  else if ANode.Op = '??' then
  begin
    // `left == null` истинно ровно для null/undefined и не вызывает
    // пользовательских конверсий. Отдельный opcode не нужен.
    // EN: `left == null` is true exactly for null/undefined and triggers no
    // user conversions. No separate opcode is needed.
    Emit(opLoadNull);
    Emit(opEq);
    JF := Self.EmitJump(opJumpIfFalse);
  end
  else
    JF := Self.EmitJump(opJumpIfTrue);
  Emit(opPop);
  Self.CompileExpression(ANode.Right);
  Patch(JF, Here);
end;

procedure TJSCompiler.CompileAssignment(ANode: TJSAssignmentExpression);
var
  Op: TJSOPCode;
  Name: UnicodeString;
  Slot: Integer;
  SaveCompletion: Boolean;
begin
  if ANode.Op = '=' then
  begin
    if ANode.Left.Kind in [nkArrayLiteral, nkObjectLiteral] then
    begin
      CompileExpression(ANode.Right);
      Emit(opDup);
      CompilePattern(ANode.Left, bmAssign);
      Exit;
    end;
    if (ANode.Left.Kind = nkMember) and
      (TJSMemberExpression(ANode.Left).ObjectExpr.Kind = nkSuper) then
    begin
      if TJSMemberExpression(ANode.Left).Computed then
      begin
        Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
        Self.CompileExpression(ANode.Right);
        Emit(opPutSuperPropDyn);
      end
      else
      begin
        Name := TJSIdentifier(TJSMemberExpression(ANode.Left).PropertyExpr).Name;
        Self.CompileExpression(ANode.Right);
        Emit(opPutSuperProp, AddName(Name));
      end;
      Exit;
    end;
    if ANode.Left.Kind = nkIdentifier then
    begin
      Name := TJSIdentifier(ANode.Left).Name;
      if Name = 'arguments' then
        NoteArgumentsUse;
      Slot := SlotIndex(Name);
      if Slot >= 0 then
      begin
        SaveCompletion := FCompletionStoreSlot;
        FCompletionStoreSlot := False;
        try
          if ANode.Left.Parenthesized then
            Self.CompileExpression(ANode.Right)
          else
            Self.CompileExpressionNamed(ANode.Right, Name);
        finally
          FCompletionStoreSlot := SaveCompletion;
        end;
        if SaveCompletion then
        begin
          Emit(opStoreSlotCompletion, Slot);
          FCompletionEmitted := True;
        end
        else
          Emit(opStoreSlot, Slot);
      end
      else if not FProto.HasDynamicScope then
      begin
        // Без with/direct eval окружение между LHS и записью не меняется:
        // reference-объект не нужен, store сам разрешает имя после RHS.
        // EN: Without with/direct eval the environment between LHS and write does not change: reference
        // EN: object is not needed, store resolves name itself after RHS.
        // EN: Without with/direct eval the environment between LHS and write does not change: reference
        // EN: object is not needed, store resolves name itself after RHS.
        // EN: Without with/direct eval the environment between LHS and write does not change: reference
        // EN: object is not needed, store resolves name itself after RHS.
        if ANode.Left.Parenthesized then
          Self.CompileExpression(ANode.Right)
        else
          Self.CompileExpressionNamed(ANode.Right, Name);
        Emit(opStoreName, AddName(Name));
      end
      else
      begin
        // Reference фиксируется до RHS: with/eval не должны перенацелить запись.
        // EN: Reference is fixed before RHS: with/eval must not retarget the write.
        // EN: Reference is fixed before RHS: with/eval must not retarget the write.
        // EN: Reference is fixed before RHS: with/eval must not retarget the write.
        Emit(opResolveRefName, AddName(Name));
        if ANode.Left.Parenthesized then
          Self.CompileExpression(ANode.Right)
        else
          Self.CompileExpressionNamed(ANode.Right, Name);
        Emit(opPutRefName);
      end;
    end
    else if ANode.Left.Kind = nkMember then
    begin
      if TJSMemberExpression(ANode.Left).Computed then
      begin
        Self.CompileExpression(TJSMemberExpression(ANode.Left).ObjectExpr);
        Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
        Self.CompileExpression(ANode.Right);
        Emit(opPutPropDyn);
      end
      else
      begin
        Name := TJSIdentifier(TJSMemberExpression(ANode.Left).PropertyExpr).Name;
        Self.CompileExpression(TJSMemberExpression(ANode.Left).ObjectExpr);
        Self.CompileExpression(ANode.Right);
        if (Length(Name) > 0) and (Name[1] = '#') then
          Emit(opPrivatePut, AddName(PrivateTarget(Name, ANode.Line,
            ANode.Column)))
        else
          Emit(opPutProp, AddName(Name));
      end;
    end
    else
      raise EJSCompileError.Create('unsupported assignment target',
        ANode.Line, ANode.Column);
    Exit;
  end;
  if (ANode.Op = '&&=') or (ANode.Op = '||=') or (ANode.Op = '??=') then
  begin
    Self.CompileLogicalAssignment(ANode);
    Exit;
  end;
  Op := Self.MapCompoundOp(ANode.Op);
  if (ANode.Left.Kind = nkMember) and
    (TJSMemberExpression(ANode.Left).ObjectExpr.Kind = nkSuper) then
  begin
    if TJSMemberExpression(ANode.Left).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
      Emit(opDup);
      Emit(opLoadSuperPropDyn);
      Self.CompileExpression(ANode.Right);
      Emit(Op);
      Emit(opPutSuperPropDyn);
    end
    else
    begin
      Name := TJSIdentifier(TJSMemberExpression(ANode.Left).PropertyExpr).Name;
      Emit(opLoadSuperProp, AddName(Name));
      Self.CompileExpression(ANode.Right);
      Emit(Op);
      Emit(opPutSuperProp, AddName(Name));
    end;
    Exit;
  end;
  if ANode.Left.Kind = nkIdentifier then
  begin
    Name := TJSIdentifier(ANode.Left).Name;
    if Name = 'arguments' then
      NoteArgumentsUse;
    Slot := SlotIndex(Name);
    if Slot >= 0 then
    begin
      Emit(opLoadSlot, Slot);
      SaveCompletion := FCompletionStoreSlot;
      FCompletionStoreSlot := False;
      try
        Self.CompileExpression(ANode.Right);
      finally
        FCompletionStoreSlot := SaveCompletion;
      end;
      Emit(Op);
      if SaveCompletion then
      begin
        Emit(opStoreSlotCompletion, Slot);
        FCompletionEmitted := True;
      end
      else
        Emit(opStoreSlot, Slot);
    end
    else if not FProto.HasDynamicScope then
    begin
      // GetValue должен произойти до RHS, Put — после; статическое окружение
      // позволяет сделать это без материализации Reference.
      // EN: GetValue must happen before RHS, Put after; static environment allows this without
      // EN: materializing a Reference.
      // EN: GetValue must happen before RHS, Put after; static environment allows this without
      // EN: materializing a Reference.
      // EN: GetValue must happen before RHS, Put after; static environment allows this without
      // EN: materializing a Reference.
      Emit(opLoadName, AddName(Name));
      Self.CompileExpression(ANode.Right);
      Emit(Op);
      Emit(opStoreName, AddName(Name));
    end
    else
    begin
      Emit(opResolveRefName, AddName(Name));
      Emit(opGetRefValue);
      Self.CompileExpression(ANode.Right);
      Emit(Op);
      Emit(opPutRefName);
    end;
  end
  else if ANode.Left.Kind = nkMember then
  begin
    if TJSMemberExpression(ANode.Left).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode.Left).ObjectExpr);
      Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
      Emit(opDup2);
      Emit(opGetPropDyn);
      Self.CompileExpression(ANode.Right);
      Emit(Op);
      Emit(opPutPropDyn);
    end
    else
    begin
      Name := TJSIdentifier(TJSMemberExpression(ANode.Left).PropertyExpr).Name;
      Self.CompileExpression(TJSMemberExpression(ANode.Left).ObjectExpr);
      Emit(opDup);
      if (Length(Name) > 0) and (Name[1] = '#') then
      begin
        Emit(opPrivateGet, AddName(PrivateTarget(Name, ANode.Line,
          ANode.Column)));
        Self.CompileExpression(ANode.Right);
        Emit(Op);
        Emit(opPrivatePut, AddName(PrivateTarget(Name, ANode.Line,
          ANode.Column)));
      end
      else
      begin
        Emit(opGetProp, AddName(Name));
        Self.CompileExpression(ANode.Right);
        Emit(Op);
        Emit(opPutProp, AddName(Name));
      end;
    end;
  end
  else
    raise EJSCompileError.Create('unsupported assignment target',
      ANode.Line, ANode.Column);
end;

// ES2021: `||=`, `&&=`, `??=`. LHS-reference вычисляется один раз; RHS и
// запись выполняются только при срабатывании условия. Для member объект/ключ
// остаются на стеке, поэтому getter/setter не дублируются.
// EN: ES2021: `||=`, `&&=`, `??=`. The LHS reference is evaluated once; RHS
// and the write happen only when the condition fires. For members the
// object/key stay on the stack, so getters/setters are not duplicated.
procedure TJSCompiler.CompileLogicalAssignment(ANode: TJSAssignmentExpression);
var
  Op, Name: UnicodeString;
  Slot: Integer;
  SaveCompletion: Boolean;
  JKeep, JEnd: Integer;
  IsNullish: Boolean;

  // Проверяет значение на вершине стека и прыгает в keep-ветку, если
  // присваивание не требуется. Стек до проверки: [.., V]; после: [.., V].
  // EN: Tests the value on top of the stack and jumps to the keep branch when
  // no assignment is needed. Stack before: [.., V]; after: [.., V].
  procedure EmitLogicalTest;
  begin
    Emit(opDup);
    if IsNullish then
    begin
      Emit(opLoadNull);
      Emit(opEq);
      JKeep := Self.EmitJump(opJumpIfFalse);
    end
    else if Op = '||=' then
      JKeep := Self.EmitJump(opJumpIfTrue)
    else
      JKeep := Self.EmitJump(opJumpIfFalse);
  end;

begin
  Op := ANode.Op;
  IsNullish := Op = '??=';
  if ANode.Left.Kind = nkIdentifier then
  begin
    Name := TJSIdentifier(ANode.Left).Name;
    if Name = 'arguments' then
      NoteArgumentsUse;
    Slot := SlotIndex(Name);
    if Slot >= 0 then
    begin
      Emit(opLoadSlot, Slot);
      EmitLogicalTest;
      Emit(opPop);
      SaveCompletion := FCompletionStoreSlot;
      FCompletionStoreSlot := False;
      try
        Self.CompileExpressionNamed(ANode.Right, Name);
      finally
        FCompletionStoreSlot := SaveCompletion;
      end;
      if SaveCompletion then
      begin
        Emit(opStoreSlotCompletion, Slot);
        FCompletionEmitted := True;
      end
      else
        Emit(opStoreSlot, Slot);
      JEnd := Self.EmitJump(opJump);
      Patch(JKeep, Here);
      Patch(JEnd, Here);
      Exit;
    end;
    if not FProto.HasDynamicScope then
    begin
      Emit(opLoadName, AddName(Name));
      EmitLogicalTest;
      Emit(opPop);
      Self.CompileExpressionNamed(ANode.Right, Name);
      Emit(opStoreName, AddName(Name));
      JEnd := Self.EmitJump(opJump);
      Patch(JKeep, Here);
      Patch(JEnd, Here);
      Exit;
    end;
    // Dynamic scope: Reference фиксируется до RHS и переиспользуется.
    // EN: Dynamic scope: the Reference is fixed before RHS and reused.
    Emit(opResolveRefName, AddName(Name));
    Emit(opGetRefValue);
    EmitLogicalTest;
    Emit(opPop);
    Self.CompileExpressionNamed(ANode.Right, Name);
    Emit(opPutRefName);
    JEnd := Self.EmitJump(opJump);
    Patch(JKeep, Here);
    Emit(opSwap);
    Emit(opPop);
    Patch(JEnd, Here);
    Exit;
  end;
  if ANode.Left.Kind <> nkMember then
    raise EJSCompileError.Create('unsupported assignment target',
      ANode.Line, ANode.Column);
  if TJSMemberExpression(ANode.Left).ObjectExpr.Kind = nkSuper then
  begin
    if TJSMemberExpression(ANode.Left).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
      Emit(opDup);
      Emit(opLoadSuperPropDyn);
      EmitLogicalTest;
      Emit(opPop);
      Self.CompileExpression(ANode.Right);
      Emit(opPutSuperPropDyn);
      JEnd := Self.EmitJump(opJump);
      Patch(JKeep, Here);
      Emit(opSwap);
      Emit(opPop);
      Patch(JEnd, Here);
    end
    else
    begin
      Name := TJSIdentifier(
        TJSMemberExpression(ANode.Left).PropertyExpr).Name;
      Emit(opLoadSuperProp, AddName(Name));
      EmitLogicalTest;
      Emit(opPop);
      Self.CompileExpression(ANode.Right);
      Emit(opPutSuperProp, AddName(Name));
      JEnd := Self.EmitJump(opJump);
      Patch(JKeep, Here);
      Patch(JEnd, Here);
    end;
    Exit;
  end;
  Name := '';
  if not TJSMemberExpression(ANode.Left).Computed then
    Name := TJSIdentifier(
      TJSMemberExpression(ANode.Left).PropertyExpr).Name;
  if TJSMemberExpression(ANode.Left).Computed then
  begin
    Self.CompileExpression(TJSMemberExpression(ANode.Left).ObjectExpr);
    Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
    Emit(opDup2);
    Emit(opGetPropDyn);
    EmitLogicalTest;
    Emit(opPop);
    Self.CompileExpression(ANode.Right);
    Emit(opPutPropDyn);
    JEnd := Self.EmitJump(opJump);
    Patch(JKeep, Here);
    Emit(opSwapUnder);
    Emit(opSwap);
    Emit(opPop);
    Emit(opSwap);
    Emit(opPop);
    Patch(JEnd, Here);
    Exit;
  end;
  Self.CompileExpression(TJSMemberExpression(ANode.Left).ObjectExpr);
  Emit(opDup);
  if (Length(Name) > 0) and (Name[1] = '#') then
    Emit(opPrivateGet, AddName(PrivateTarget(Name, ANode.Line, ANode.Column)))
  else
    Emit(opGetProp, AddName(Name));
  EmitLogicalTest;
  Emit(opPop);
  Self.CompileExpression(ANode.Right);
  if (Length(Name) > 0) and (Name[1] = '#') then
    Emit(opPrivatePut, AddName(PrivateTarget(Name, ANode.Line, ANode.Column)))
  else
    Emit(opPutProp, AddName(Name));
  JEnd := Self.EmitJump(opJump);
  Patch(JKeep, Here);
  Emit(opSwap);
  Emit(opPop);
  Patch(JEnd, Here);
end;

// ++/-- для identifier и member. Для postfix значение сохраняется на стеке,
// для computed-member используется opRot4, чтобы не потерять object/key.
// EN: ++/-- for identifier and member. For postfix the value is saved on stack; for computed
// EN: member opRot4 is used to avoid losing object/key.
// EN: ++/-- for identifier and member. For postfix the value is saved on stack; for computed
// EN: member opRot4 is used to avoid losing object/key.
// EN: ++/-- for identifier and member. For postfix the value is saved on stack; for computed
// EN: member opRot4 is used to avoid losing object/key.
procedure TJSCompiler.CompileUpdate(ANode: TJSUpdateExpression);
var
  IncOp: TJSOPCode;
  Name: UnicodeString;
  Slot: Integer;
begin
  if ANode.Op = '++' then IncOp := opInc else IncOp := opDec;
  if ANode.Argument.Kind = nkIdentifier then
  begin
    Name := TJSIdentifier(ANode.Argument).Name;
    if Name = 'arguments' then
      NoteArgumentsUse;
    Slot := SlotIndex(Name);
    if Slot >= 0 then
    begin
      if ANode.Prefix then
      begin
        if IncOp = opInc then
          Emit(opPreIncSlot, Slot)
        else
          Emit(opPreDecSlot, Slot);
      end
      else
      begin
        if IncOp = opInc then
          Emit(opPostIncSlot, Slot)
        else
          Emit(opPostDecSlot, Slot);
      end;
    end
    else if not FProto.HasDynamicScope then
    begin
      // Fused update: prefix возвращает новое значение, postfix — старое
      // числовое; binding разрешается внутри одной инструкции.
      // EN: Fused update: prefix returns new value, postfix returns old numeric value; binding is
      // EN: resolved inside one instruction.
      // EN: Fused update: prefix returns new value, postfix returns old numeric value; binding is
      // EN: resolved inside one instruction.
      // EN: Fused update: prefix returns new value, postfix returns old numeric value; binding is
      // EN: resolved inside one instruction.
      if ANode.Prefix then
      begin
        if IncOp = opInc then
          Emit(opPreIncName, AddName(Name))
        else
          Emit(opPreDecName, AddName(Name));
      end
      else
      begin
        if IncOp = opInc then
          Emit(opPostIncName, AddName(Name))
        else
          Emit(opPostDecName, AddName(Name));
      end;
    end
    else
    begin
      Emit(opResolveRefName, AddName(Name));
      Emit(opGetRefValue);
      if ANode.Prefix then
      begin
        Emit(IncOp);
        Emit(opPutRefName);
      end
      else
      begin
        Emit(opPos);
        Emit(opDup);
        Emit(IncOp);
        Emit(opPutRefKeepOld);
      end;
    end;
    Exit;
  end;
  if ANode.Argument.Kind = nkMember then
  begin
    if TJSMemberExpression(ANode.Argument).ObjectExpr.Kind = nkSuper then
    begin
      if TJSMemberExpression(ANode.Argument).Computed then
      begin
        Self.CompileExpression(TJSMemberExpression(ANode.Argument).PropertyExpr);
        Emit(opDup);
        Emit(opLoadSuperPropDyn);
        if ANode.Prefix then
        begin
          Emit(IncOp);
          Emit(opPutSuperPropDyn);
        end
        else
        begin
          Emit(opPos);
          Emit(opDup);
          Emit(IncOp);
          Emit(opSwapUnder);
          Emit(opPutSuperPropDyn);
          Emit(opPop);
        end;
      end
      else
      begin
        Name := TJSIdentifier(
          TJSMemberExpression(ANode.Argument).PropertyExpr).Name;
        Emit(opLoadSuperProp, AddName(Name));
        if ANode.Prefix then
        begin
          Emit(IncOp);
          Emit(opPutSuperProp, AddName(Name));
        end
        else
        begin
          Emit(opPos);
          Emit(opDup);
          Emit(IncOp);
          Emit(opPutSuperProp, AddName(Name));
          Emit(opPop);
        end;
      end;
      Exit;
    end;
    if TJSMemberExpression(ANode.Argument).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode.Argument).ObjectExpr);
      Self.CompileExpression(TJSMemberExpression(ANode.Argument).PropertyExpr);
      Emit(opDup2);
      Emit(opGetPropDyn);
      if ANode.Prefix then
      begin
        Emit(IncOp);
        Emit(opPutPropDyn);
      end
      else
      begin
        Emit(opPos);
        Emit(opDup);
        Emit(IncOp);
        Emit(opRot4);
        Emit(opPutPropDyn);
        Emit(opPop);
      end;
      Exit;
    end;
    Name := TJSIdentifier(TJSMemberExpression(ANode.Argument).PropertyExpr).Name;
    Self.CompileExpression(TJSMemberExpression(ANode.Argument).ObjectExpr);
    Emit(opDup);
    if (Length(Name) > 0) and (Name[1] = '#') then
    begin
      Emit(opPrivateGet, AddName(PrivateTarget(Name, ANode.Line,
        ANode.Column)));
      if ANode.Prefix then
      begin
        Emit(IncOp);
        Emit(opPrivatePut, AddName(PrivateTarget(Name, ANode.Line,
          ANode.Column)));
      end
      else
      begin
        // [obj, old] -> [obj, old, old] -> [obj, old, new];
        // swapUnder даёт [old, obj, new], put оставляет old.
        // EN: swapUnder yields [old, obj, new], put leaves old.
        // EN: swapUnder yields [old, obj, new], put leaves old.
        // EN: swapUnder yields [old, obj, new], put leaves old.
        Emit(opPos);
        Emit(opDup);
        Emit(IncOp);
        Emit(opSwapUnder);
        Emit(opPrivatePut, AddName(PrivateTarget(Name, ANode.Line,
          ANode.Column)));
        Emit(opPop);
      end;
    end
    else
    begin
      Emit(opGetProp, AddName(Name));
      if ANode.Prefix then
      begin
        Emit(IncOp);
        Emit(opPutProp, AddName(Name));
      end
      else
      begin
        Emit(opPos);
        Emit(opDup);
        Emit(IncOp);
        Emit(opSwapUnder);
        Emit(opPutProp, AddName(Name));
        Emit(opPop);
      end;
    end;
    Exit;
  end;
  raise EJSCompileError.Create('unsupported update target', ANode.Line,
    ANode.Column);
end;

// Вызов: для member-expression на стек кладётся this, затем функция; для
// обычного callee this = undefined.
// EN: Call: for member expression this is pushed, then function; for plain callee this =
// EN: undefined.
// EN: Call: for member expression this is pushed, then function; for plain callee this =
// EN: undefined.
// EN: Call: for member expression this is pushed, then function; for plain callee this =
// EN: undefined.
function TJSCompiler.ArgsHaveSpread(AArgs: TJSNodeList): Boolean;
var
  I: Integer;
begin
  Result := False;
  if AArgs = nil then
    Exit;
  for I := 0 to AArgs.Count - 1 do
    if (AArgs.NodeAt(I) <> nil) and (AArgs.NodeAt(I).Kind = nkSpread) then
      Exit(True);
end;

// Создаёт array аргументов для call/construct spread.
// EN: Builds argument array for call/construct spread.
// EN: Builds argument array for call/construct spread.
// EN: Builds argument array for call/construct spread.
procedure TJSCompiler.CompileArgArray(AArgs: TJSNodeList);
var
  I: Integer;
  N: TJSNode;
begin
  Emit(opNewArray);
  for I := 0 to AArgs.Count - 1 do
  begin
    N := AArgs.NodeAt(I);
    if N.Kind = nkSpread then
    begin
      Self.CompileExpression(TJSSpreadExpression(N).Argument);
      Emit(opArraySpread);
    end
    else
    begin
      Emit(opDup);
      Self.CompileExpression(N);
      Emit(opArrayAppend);
    end;
  end;
end;

procedure TJSCompiler.CompileCall(ANode: TJSCallExpression);
var
  ArgCount: Integer;
  Name: UnicodeString;
  CallOp: TJSOPCode;
begin
  CallOp := opCall;
  if (ANode.Callee <> nil) and (ANode.Callee.Kind = nkSuper) then
  begin
    if ArgsHaveSpread(ANode.Arguments) then
    begin
      // Arg array + call_super_spread: VM разворачивает список и выполняет
      // тот же super-construct, что и opCallSuper.
      // EN: Arg array + call_super_spread: the VM expands the list and runs
      // EN: the same super construct as opCallSuper.
      Self.CompileArgArray(ANode.Arguments);
      Emit(opCallSuperSpread, 0);
      Exit;
    end;
    ArgCount := ANode.Arguments.Count;
    Self.CompileArguments(ANode.Arguments);
    Emit(opCallSuper, ArgCount);
    Exit;
  end;
  if (ANode.Callee <> nil) and (ANode.Callee.Kind = nkMember) and
    (TJSMemberExpression(ANode.Callee).ObjectExpr.Kind = nkSuper) then
  begin
    Emit(opLoadThis);
    if TJSMemberExpression(ANode.Callee).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode.Callee).PropertyExpr);
      Emit(opLoadSuperPropDyn);
    end
    else
    begin
      Name := TJSIdentifier(TJSMemberExpression(ANode.Callee).PropertyExpr).Name;
      Emit(opLoadSuperProp, AddName(Name));
    end;
    if ArgsHaveSpread(ANode.Arguments) then
    begin
      Self.CompileArgArray(ANode.Arguments);
      Emit(opCallSpread, 0);
    end
    else
    begin
      ArgCount := ANode.Arguments.Count;
      Self.CompileArguments(ANode.Arguments);
      Emit(opCall, ArgCount);
    end;
    Exit;
  end;
  if (ANode.Callee <> nil) and (ANode.Callee.Kind = nkMember) then
  begin
    // Скобки вокруг optional chain разрывают общий chain, но callee всё
    // равно требует optional-lowering как изолированная цепочка.
    // EN: Parentheses around an optional chain break the chain, but the callee
    // still needs optional lowering as an isolated chain.
    if JSHasOptionalChain(ANode.Callee) then
    begin
      Self.CompileChainIsolatedCallee(ANode.Callee);
    end
    else if TJSMemberExpression(ANode.Callee).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode.Callee).ObjectExpr);
      Emit(opDup);
      Self.CompileExpression(TJSMemberExpression(ANode.Callee).PropertyExpr);
      Emit(opGetPropDyn);
    end
    else
    begin
      Name := TJSIdentifier(TJSMemberExpression(ANode.Callee).PropertyExpr).Name;
      Self.CompileExpression(TJSMemberExpression(ANode.Callee).ObjectExpr);
      Emit(opDup);
      if (Length(Name) > 0) and (Name[1] = '#') then
        Emit(opPrivateGet, AddName(PrivateTarget(Name, ANode.Line,
          ANode.Column)))
      else
        Emit(opGetProp, AddName(Name));
    end;
  end
  else
  begin
    if (ANode.Callee <> nil) and (ANode.Callee.Kind = nkIdentifier) and
      (TJSIdentifier(ANode.Callee).Name = 'eval') then
    begin
      CallOp := opCallEval;
      // Прямой eval может обратиться к arguments без явного identifier.
      // EN: Direct eval may access arguments without explicit identifier.
      // EN: Direct eval may access arguments without explicit identifier.
      // EN: Direct eval may access arguments without explicit identifier.
      NoteArgumentsUse;
    end;
    Emit(opLoadUndefined);
    Self.CompileExpression(ANode.Callee);
  end;
  if ArgsHaveSpread(ANode.Arguments) then
  begin
    Self.CompileArgArray(ANode.Arguments);
    Emit(opCallSpread, 0);
  end
  else
  begin
    ArgCount := ANode.Arguments.Count;
    Self.CompileArguments(ANode.Arguments);
    Emit(CallOp, ArgCount);
  end;
end;

function TJSCompiler.IsTailCallCandidate(ANode: TJSNode): Boolean;
var
  C: TJSCallExpression;
begin
  Result := False;
  if (ANode = nil) or (ANode.Kind <> nkCall) then
    Exit;
  C := TJSCallExpression(ANode);
  if JSHasOptionalChain(C) or ArgsHaveSpread(C.Arguments) then
    Exit;
  if (C.Callee <> nil) and
    ((C.Callee.Kind = nkSuper) or
     ((C.Callee.Kind = nkMember) and
      (TJSMemberExpression(C.Callee).ObjectExpr.Kind = nkSuper))) then
    Exit;
  if (C.Callee <> nil) and (C.Callee.Kind = nkIdentifier) and
    (TJSIdentifier(C.Callee).Name = 'eval') then
    Exit;
  Result := True;
end;

procedure TJSCompiler.CompileTailCall(ANode: TJSCallExpression);
var
  ArgCount: Integer;
  Name: UnicodeString;
begin
  if (ANode.Callee <> nil) and (ANode.Callee.Kind = nkMember) then
  begin
    if TJSMemberExpression(ANode.Callee).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode.Callee).ObjectExpr);
      Emit(opDup);
      Self.CompileExpression(TJSMemberExpression(ANode.Callee).PropertyExpr);
      Emit(opGetPropDyn);
    end
    else
    begin
      Name := TJSIdentifier(TJSMemberExpression(ANode.Callee).PropertyExpr).Name;
      Self.CompileExpression(TJSMemberExpression(ANode.Callee).ObjectExpr);
      Emit(opDup);
      if (Length(Name) > 0) and (Name[1] = '#') then
        Emit(opPrivateGet, AddName(PrivateTarget(Name, ANode.Line,
          ANode.Column)))
      else
        Emit(opGetProp, AddName(Name));
    end;
  end
  else
  begin
    Emit(opLoadUndefined);
    Self.CompileExpression(ANode.Callee);
  end;
  ArgCount := ANode.Arguments.Count;
  Self.CompileArguments(ANode.Arguments);
  Emit(opTailCall, ArgCount);
end;

procedure TJSCompiler.CompileNew(ANode: TJSNewExpression);
var
  ArgCount: Integer;
begin
  Self.CompileExpression(ANode.Callee);
  if ArgsHaveSpread(ANode.Arguments) then
  begin
    Self.CompileArgArray(ANode.Arguments);
    Emit(opConstructSpread, 0);
  end
  else
  begin
    ArgCount := ANode.Arguments.Count;
    Self.CompileArguments(ANode.Arguments);
    Emit(opConstruct, ArgCount);
  end;
end;

// Чтение свойства: статическое имя через opGetProp, computed — opGetPropDyn.
// EN: Property read: static name via opGetProp, computed via opGetPropDyn.
// EN: Property read: static name via opGetProp, computed via opGetPropDyn.
// EN: Property read: static name via opGetProp, computed via opGetPropDyn.
procedure TJSCompiler.CompileMemberGet(ANode: TJSMemberExpression);
var
  Name: UnicodeString;
  Slot, ConstIdx: Integer;
begin
  if ANode.ObjectExpr.Kind = nkSuper then
  begin
    if ANode.Computed then
    begin
      Self.CompileExpression(ANode.PropertyExpr);
      Emit(opLoadSuperPropDyn);
    end
    else
    begin
      Name := TJSIdentifier(ANode.PropertyExpr).Name;
      Emit(opLoadSuperProp, AddName(Name));
    end;
    Exit;
  end;
  if (not ANode.Computed) and (ANode.ObjectExpr.Kind = nkThis) then
  begin
    Name := TJSIdentifier(ANode.PropertyExpr).Name;
    if (Length(Name) = 0) or (Name[1] <> '#') then
    begin
      Emit(opGetThisProp, AddName(Name));
      Exit;
    end;
  end;
  if ANode.ObjectExpr.Kind = nkIdentifier then
  begin
    Slot := SlotIndex(TJSIdentifier(ANode.ObjectExpr).Name);
    if Slot >= 0 then
    begin
      if ANode.Computed then
      begin
        Self.CompileExpression(ANode.PropertyExpr);
        Emit(opGetSlotPropDyn, Slot);
        Exit;
      end;
      Name := TJSIdentifier(ANode.PropertyExpr).Name;
      if ((Length(Name) = 0) or (Name[1] <> '#')) and (Slot <= 65535) then
      begin
        ConstIdx := AddName(Name);
        if ConstIdx <= 65535 then
        begin
          Emit(opGetSlotProp, (Slot and $FFFF) or (ConstIdx shl 16));
          Exit;
        end;
      end;
    end;
  end;
  Self.CompileExpression(ANode.ObjectExpr);
  if ANode.Computed then
  begin
    Self.CompileExpression(ANode.PropertyExpr);
    Emit(opGetPropDyn);
  end
  else
  begin
    Name := TJSIdentifier(ANode.PropertyExpr).Name;
    if (Length(Name) > 0) and (Name[1] = '#') then
      Emit(opPrivateGet, AddName(PrivateTarget(Name, ANode.Line, ANode.Column)))
    else
      Emit(opGetProp, AddName(Name));
  end;
end;

// Компилирует optional chain в value-режиме: short-circuit даёт undefined.
// EN: Compiles an optional chain in value mode: short-circuit yields undefined.
procedure TJSCompiler.CompileChainValue(ANode: TJSNode);
var
  Jumps: TList;
begin
  Jumps := TList.Create;
  try
    Self.CompileChainNode(ANode, cmValue, Jumps, False, False);
    PatchAll(Jumps, Here);
  finally
    Jumps.Free;
  end;
end;

// Изолированная (парентезированная) optional chain в value-режиме.
// EN: Isolated (parenthesized) optional chain in value mode.
procedure TJSCompiler.CompileChainIsolatedValue(ANode: TJSNode);
var
  Jumps: TList;
begin
  Jumps := TList.Create;
  try
    Self.CompileChainNode(ANode, cmValue, Jumps, False, False);
    PatchAll(Jumps, Here);
  finally
    Jumps.Free;
  end;
end;

// Изолированная цепочка в позиции callee. Для member сохраняется пара
// [this, callee] и при nullish (undefined, undefined); для call/иного
// значения получаем undefined this. Скобки разрывают chain, поэтому
// `(a?.b)()` при nullish бросает TypeError, а не short-circuit'ит.
// EN: Isolated chain in callee position. For a member it preserves the
// [this, callee] pair and yields (undefined, undefined) on nullish; for a
// call/other value this is undefined. Parentheses break the chain, so
// `(a?.b)()` throws a TypeError on nullish instead of short-circuiting.
procedure TJSCompiler.CompileChainIsolatedCallee(ANode: TJSNode);
var
  Jumps: TList;
begin
  Jumps := TList.Create;
  try
    if (ANode <> nil) and (ANode.Kind = nkMember) then
    begin
      Self.CompileChainNode(ANode, cmCallee, Jumps, False, True);
      PatchAll(Jumps, Here);
    end
    else
    begin
      Self.CompileChainNode(ANode, cmValue, Jumps, False, False);
      PatchAll(Jumps, Here);
      Emit(opLoadUndefined);
      Emit(opSwap);
    end;
  finally
    Jumps.Free;
  end;
end;

// Компилирует callee в [this, callee]. Непарентезированный member/call
// остаётся в том же chain-context, чтобы short-circuit пропустил вызов.
// EN: Compiles a callee into [this, callee]. An unparenthesized member/call
// stays in the same chain context so short-circuit skips the call.
procedure TJSCompiler.CompileChainCallee(ACallee: TJSNode; AJumps: TList;
  AShortCircuitTrue, AShortCircuitPair: Boolean);
begin
  if (ACallee <> nil) and (ACallee.Kind = nkMember) then
  begin
    if ACallee.Parenthesized then
      Self.CompileChainIsolatedCallee(ACallee)
    else
      Self.CompileChainNode(ACallee, cmCallee, AJumps,
        AShortCircuitTrue, AShortCircuitPair);
    Exit;
  end;
  if (ACallee <> nil) and (ACallee.Kind = nkCall) then
  begin
    if ACallee.Parenthesized then
      Self.CompileChainIsolatedValue(ACallee)
    else
      Self.CompileChainNode(ACallee, cmValue, AJumps,
        AShortCircuitTrue, AShortCircuitPair);
    Emit(opLoadUndefined);
    Emit(opSwap);
    Exit;
  end;
  Emit(opLoadUndefined);
  Self.CompileExpression(ACallee);
end;

// Ядро optional chaining. AMode задаёт форму результата:
// cmValue — одно значение, cmCallee — [this, callee], cmDelete — boolean.
// AJumps собирает переходы на конец chain; AShortCircuitTrue используется
// delete-контекстом (short-circuit даёт true), AShortCircuitPair — изолированным
// callee-context'ом (short-circuit даёт [undefined, undefined]).
// EN: Optional chaining core. AMode selects the result shape: cmValue — one
// value, cmCallee — [this, callee], cmDelete — boolean. AJumps collects jumps
// to the chain end; AShortCircuitTrue is used by delete context (short-circuit
// yields true), AShortCircuitPair by isolated callee context (short-circuit
// yields [undefined, undefined]).
procedure TJSCompiler.CompileChainNode(ANode: TJSNode; AMode: TJSChainMode;
  AJumps: TList; AShortCircuitTrue, AShortCircuitPair: Boolean);
var
  Member: TJSMemberExpression;
  Call: TJSCallExpression;
  Name: UnicodeString;
  JNonNull: Integer;

  procedure EmitShortCircuitValue;
  begin
    if AShortCircuitPair then
    begin
      Emit(opLoadUndefined);
      Emit(opLoadUndefined);
    end
    else if AShortCircuitTrue then
      Emit(opLoadTrue)
    else
      Emit(opLoadUndefined);
  end;

begin
  if ANode = nil then
    raise EJSCompileError.Create('empty optional chain', 0, 0);
  if ANode.Kind = nkMember then
  begin
    Member := TJSMemberExpression(ANode);
    if Member.ObjectExpr.Kind = nkSuper then
    begin
      if Member.Optional then
        raise EJSCompileError.Create('optional chain on super is not allowed',
          ANode.Line, ANode.Column);
      if AMode = cmDelete then
        raise EJSCompileError.Create('delete of super property is not supported',
          ANode.Line, ANode.Column);
      if AMode = cmCallee then
        Emit(opLoadThis);
      if Member.Computed then
      begin
        Self.CompileExpression(Member.PropertyExpr);
        Emit(opLoadSuperPropDyn);
      end
      else
      begin
        Name := TJSIdentifier(Member.PropertyExpr).Name;
        Emit(opLoadSuperProp, AddName(Name));
      end;
      Exit;
    end;
    if (Member.ObjectExpr.Kind in [nkMember, nkCall]) and
      (not Member.ObjectExpr.Parenthesized) and
      JSHasOptionalChain(Member.ObjectExpr) then
      Self.CompileChainNode(Member.ObjectExpr, cmValue, AJumps,
        AShortCircuitTrue, AShortCircuitPair)
    else
      Self.CompileExpression(Member.ObjectExpr);
    // Стек: [object]. Optional-проверка выполняется до доступа к property.
    // EN: Stack: [object]. The optional check runs before property access.
    if Member.Optional then
    begin
      Emit(opDup);
      Emit(opLoadNull);
      Emit(opEq);
      JNonNull := Self.EmitJump(opJumpIfFalse);
      Emit(opPop);
      EmitShortCircuitValue;
      AddPatch(AJumps, Self.EmitJump(opJump));
      Patch(JNonNull, Here);
    end;
    if AMode = cmValue then
    begin
      if Member.Computed then
      begin
        Self.CompileExpression(Member.PropertyExpr);
        Emit(opGetPropDyn);
      end
      else
      begin
        Name := TJSIdentifier(Member.PropertyExpr).Name;
        if (Length(Name) > 0) and (Name[1] = '#') then
          Emit(opPrivateGet, AddName(PrivateTarget(Name, ANode.Line,
            ANode.Column)))
        else
          Emit(opGetProp, AddName(Name));
      end;
    end
    else if AMode = cmCallee then
    begin
      Emit(opDup);
      if Member.Computed then
      begin
        Self.CompileExpression(Member.PropertyExpr);
        Emit(opGetPropDyn);
      end
      else
      begin
        Name := TJSIdentifier(Member.PropertyExpr).Name;
        if (Length(Name) > 0) and (Name[1] = '#') then
          Emit(opPrivateGet, AddName(PrivateTarget(Name, ANode.Line,
            ANode.Column)))
        else
          Emit(opGetProp, AddName(Name));
      end;
    end
    else
    begin
      if Member.Computed then
      begin
        Self.CompileExpression(Member.PropertyExpr);
        Emit(opDeletePropDyn);
      end
      else
      begin
        Name := TJSIdentifier(Member.PropertyExpr).Name;
        if (Length(Name) > 0) and (Name[1] = '#') then
          raise EJSCompileError.Create('private fields cannot be deleted',
            ANode.Line, ANode.Column);
        Emit(opDeleteProp, AddName(Name));
      end;
    end;
    Exit;
  end;
  if ANode.Kind = nkCall then
  begin
    Call := TJSCallExpression(ANode);
    Self.CompileChainCallee(Call.Callee, AJumps, AShortCircuitTrue,
      AShortCircuitPair);
    if Call.Optional then
    begin
      Emit(opDup);
      Emit(opLoadNull);
      Emit(opEq);
      JNonNull := Self.EmitJump(opJumpIfFalse);
      Emit(opPop);
      Emit(opPop);
      EmitShortCircuitValue;
      AddPatch(AJumps, Self.EmitJump(opJump));
      Patch(JNonNull, Here);
    end;
    if ArgsHaveSpread(Call.Arguments) then
    begin
      Self.CompileArgArray(Call.Arguments);
      Emit(opCallSpread, 0);
    end
    else
    begin
      Self.CompileArguments(Call.Arguments);
      Emit(opCall, Call.Arguments.Count);
    end;
    if AMode = cmCallee then
    begin
      Emit(opLoadUndefined);
      Emit(opSwap);
    end;
    Exit;
  end;
  if AMode = cmDelete then
    raise EJSCompileError.Create('unsupported delete target',
      ANode.Line, ANode.Column);
  if AMode = cmCallee then
  begin
    Emit(opLoadUndefined);
    Self.CompileExpression(ANode);
    Exit;
  end;
  Self.CompileExpression(ANode);
end;

// delete: имя удаляется через binding, member — через DeleteProperty;
// прочие выражения вычисляются и дают true.
// EN: delete: name is removed via binding, member via DeleteProperty; other expressions are
// EN: evaluated and yield true.
// EN: delete: name is removed via binding, member via DeleteProperty; other expressions are
// EN: evaluated and yield true.
// EN: delete: name is removed via binding, member via DeleteProperty; other expressions are
// EN: evaluated and yield true.
procedure TJSCompiler.CompileDelete(ANode: TJSNode);
var
  Name: UnicodeString;
  Jumps: TList;
begin
  if ANode.Kind = nkIdentifier then
  begin
    if TJSIdentifier(ANode).Name = 'arguments' then
      NoteArgumentsUse;
    if SlotIndex(TJSIdentifier(ANode).Name) >= 0 then
      Emit(opLoadFalse)
    else
      Emit(opDeleteName, AddName(TJSIdentifier(ANode).Name));
  end
  else if ANode.Kind = nkMember then
  begin
    if JSHasOptionalChain(ANode) then
    begin
      // `delete a?.b` возвращает true при short-circuit; VM-путь удаления
      // строится chain-компилятором в режиме cmDelete.
      // EN: `delete a?.b` returns true on short-circuit; the deletion path is
      // built by the chain compiler in cmDelete mode.
      Jumps := TList.Create;
      try
        Self.CompileChainNode(ANode, cmDelete, Jumps, True, False);
        PatchAll(Jumps, Here);
      finally
        Jumps.Free;
      end;
      Exit;
    end;
    Self.CompileExpression(TJSMemberExpression(ANode).ObjectExpr);
    if TJSMemberExpression(ANode).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode).PropertyExpr);
      Emit(opDeletePropDyn);
    end
    else
    begin
      Name := TJSIdentifier(TJSMemberExpression(ANode).PropertyExpr).Name;
      if (Length(Name) > 0) and (Name[1] = '#') then
        raise EJSCompileError.Create('private fields cannot be deleted',
          ANode.Line, ANode.Column);
      Emit(opDeleteProp, AddName(Name));
    end;
  end
  else
  begin
    Self.CompileExpression(ANode);
    Emit(opPop);
    Emit(opLoadTrue);
  end;
end;

// Создаёт Array строк для template object (cooked или raw).
// EN: Creates Array of strings for template object (cooked or raw).
// EN: Creates Array of strings for template object (cooked or raw).
// EN: Creates Array of strings for template object (cooked or raw).
procedure TJSCompiler.CompileTemplateArray(AParts: TJSStringPartList);
var
  I: Integer;
begin
  Emit(opNewArray);
  for I := 0 to AParts.Count - 1 do
  begin
    Emit(opDup);
    Emit(opLoadConst, AddValue(FHeap.NewString(AParts.PartAt(I).Text)));
    Emit(opArrayAppend);
  end;
end;

// Аргументы вычисляются слева направо и остаются на стеке перед opCall.
// EN: Arguments are evaluated left-to-right and remain on stack before opCall.
// EN: Arguments are evaluated left-to-right and remain on stack before opCall.
// EN: Arguments are evaluated left-to-right and remain on stack before opCall.
procedure TJSCompiler.CompileArguments(AArgs: TJSNodeList);
var
  I: Integer;
begin
  for I := 0 to AArgs.Count - 1 do
    Self.CompileExpression(AArgs.NodeAt(I));
end;


// try/catch/finally: finally дублируется инлайн на нормальном пути, а для
// исключения создаётся hkFinally-обработчик с CompileFinallyRethrow.
// EN: try/catch/finally: finally is inlined on normal path, and for exception an hkFinally
// EN: handler with CompileFinallyRethrow is created.
// EN: try/catch/finally: finally is inlined on normal path, and for exception an hkFinally
// EN: handler with CompileFinallyRethrow is created.
// EN: try/catch/finally: finally is inlined on normal path, and for exception an hkFinally
// EN: handler with CompileFinallyRethrow is created.
procedure TJSCompiler.CompileTry(ANode: TJSTryStatement);
var
  TryStart, CatchStart, FinallyStart, HandlerStart, AfterPC, JmpNormal, JmpOver: Integer;
  TryId: Integer;
  CatchName: UnicodeString;
  Names: TJSNameList;
  I: Integer;
begin
  TryStart := Here;
  // Уникальный id попытки: VM сохраняет в кадре глубину стека на входе,
  // чтобы при исключении снять только временные значения try, не трогая
  // итераторы/временные внешних конструкций (например, for-in).
  // EN: Unique try id: VM stores frame stack depth on entry so on exception it pops only try
  // EN: temporaries, without touching iterators/temps of outer constructs (e.g. for-in).
  // EN: Unique try id: VM stores frame stack depth on entry so on exception it pops only try
  // EN: temporaries, without touching iterators/temps of outer constructs (e.g. for-in).
  // EN: Unique try id: VM stores frame stack depth on entry so on exception it pops only try
  // EN: temporaries, without touching iterators/temps of outer constructs (e.g. for-in).
  Inc(FTempCounter);
  TryId := FTempCounter;
  Emit(opSaveTryDepth, TryId);
  if ANode.FinallyBlock <> nil then
    FFinallyStack.Add(Pointer(ANode.FinallyBlock));
  Self.CompileStatement(ANode.Block);
  JmpNormal := -1;
  CatchStart := 0;
  if ANode.CatchBlock <> nil then
  begin
    JmpNormal := Self.EmitJump(opJump);
    CatchStart := Here;
    CatchName := ANode.CatchParam;
    if ANode.CatchTarget <> nil then
    begin
      // Для pattern исключение сначала попадает в скрытую переменную, затем
      // раскладывается по объявленным именам.
      // EN: For pattern the exception first goes to a hidden variable, then is destructured into
      // EN: declared names.
      // EN: For pattern the exception first goes to a hidden variable, then is destructured into
      // EN: declared names.
      // EN: For pattern the exception first goes to a hidden variable, then is destructured into
      // EN: declared names.
      Inc(FTempCounter);
      CatchName := UnicodeString('$catch') + UnicodeString(IntToStr(FTempCounter));
    end;
    FProto.Handlers.AddHandler(TJSHandler.Create(hkCatch, TryStart, CatchStart,
      CatchStart, CatchName, FScopeDepth, TryId));
    // Catch-параметр живёт в отдельном лексическом окружении: вложенный
    // catch с тем же именем не должен менять внешнюю привязку.
    // EN: Catch parameter lives in a separate lexical environment: nested catch with same name must
    // EN: not change outer binding.
    // EN: Catch parameter lives in a separate lexical environment: nested catch with same name must
    // EN: not change outer binding.
    // EN: Catch parameter lives in a separate lexical environment: nested catch with same name must
    // EN: not change outer binding.
    if (CatchName = '') and (ANode.CatchTarget = nil) then
    begin
      // ES2019 `catch {}`: привязки нет, пустое catch-окружение не создаём;
      // VM уже положила значение исключения на стек — просто снимаем его.
      // EN: ES2019 `catch {}`: there is no binding, so no empty catch
      // environment is created; the VM already pushed the exception value, so
      // it is simply popped.
      Emit(opPop);
      Self.CompileStatement(ANode.CatchBlock);
    end
    else
    begin
      Emit(opPushLexScope);
      Inc(FScopeDepth);
      Emit(opDeclareVar, AddName(CatchName));
      Emit(opStoreName, AddName(CatchName));
      Emit(opPop);
      if ANode.CatchTarget <> nil then
      begin
        Names := TJSNameList.Create;
        try
          CollectPatternNames(ANode.CatchTarget, Names, False);
          for I := 0 to Names.Count - 1 do
            Emit(opDeclareVar, AddName(Names.NameAt(I)));
        finally
          for I := 0 to Names.Count - 1 do
            TJSNameEntry(Names[I]).Free;
          Names.Free;
        end;
        Emit(opLoadName, AddName(CatchName));
        CompilePattern(ANode.CatchTarget, bmInitialize);
      end;
      Self.CompileStatement(ANode.CatchBlock);
      Emit(opPopScope);
      Dec(FScopeDepth);
    end;
  end;
  if ANode.FinallyBlock <> nil then
  begin
    FFinallyStack.Delete(FFinallyStack.Count - 1);
    FinallyStart := Here;
    if JmpNormal >= 0 then
      Patch(JmpNormal, FinallyStart);
    FCurrentFinallyErrorName := '';
    Self.CompileStatement(ANode.FinallyBlock);
    JmpOver := Self.EmitJump(opJump);
    HandlerStart := Here;
    if ANode.CatchBlock <> nil then
      FProto.Handlers.AddHandler(TJSHandler.Create(hkFinally, CatchStart,
        FinallyStart, HandlerStart, '', FScopeDepth, TryId))
    else
      FProto.Handlers.AddHandler(TJSHandler.Create(hkFinally, TryStart,
        FinallyStart, HandlerStart, '', FScopeDepth, TryId));
    Self.CompileFinallyRethrow(ANode.FinallyBlock);
    AfterPC := Here;
    Patch(JmpOver, AfterPC);
  end
  else
  begin
    AfterPC := Here;
    if JmpNormal >= 0 then
      Patch(JmpNormal, AfterPC);
  end;
end;

// Выполняет все активные finally от текущего уровня до ATargetDepth
// (используется на путях return/break/continue).
// Закрывает/снимает итераторы циклов при break/continue/return.
// EN: Executes all active finally blocks from current level down to ATargetDepth (used on
// EN: return/break/continue paths). Closes/removes loop iterators on break/continue/return.
// EN: Executes all active finally blocks from current level down to ATargetDepth (used on
// EN: return/break/continue paths). Closes/removes loop iterators on break/continue/return.
// EN: Executes all active finally blocks from current level down to ATargetDepth (used on
// EN: return/break/continue paths). Closes/removes loop iterators on break/continue/return.
procedure TJSCompiler.EmitAsyncIteratorClose(const AName: UnicodeString);
begin
  Emit(opLoadName, AddName(AName));
  Emit(opAsyncIteratorClose);
  Emit(opAwait);
  Emit(opRequireObject);
end;

procedure TJSCompiler.EmitIteratorExit(ATarget: TObject; AIncludeTarget: Boolean);
var
  I: Integer;
  Ctx: TLoopContext;
begin
  for I := FLoops.Count - 1 downto 0 do
  begin
    Ctx := TLoopContext(FLoops[I]);
    if Ctx = ATarget then
    begin
      if AIncludeTarget and Ctx.PushesIterator then
      begin
        if Ctx.IsForAwait then
          Self.EmitAsyncIteratorClose(Ctx.AsyncIteratorName)
        else if Ctx.IsForOf then
          Emit(opForOfClose)
        else
          Emit(opPop);
      end;
      Break;
    end;
    if Ctx.PushesIterator then
    begin
      if Ctx.IsForAwait then
        Self.EmitAsyncIteratorClose(Ctx.AsyncIteratorName)
      else if Ctx.IsForOf then
        Emit(opForOfClose)
      else
        Emit(opPop);
    end;
  end;
end;

procedure TJSCompiler.EmitActiveFinallys(ATargetDepth: Integer);
var
  I: Integer;
  Node: TObject;
begin
  // Временно убираем компилируемый finally из стека: return/break/continue
  // внутри него не должны запускать его повторно (иначе бесконечная
  // компиляция/повторный вход).
  // EN: Temporarily remove the compiling finally from stack: return/break/continue inside it must
  // EN: not trigger it again (otherwise infinite compilation/re-entry).
  // EN: Temporarily remove the compiling finally from stack: return/break/continue inside it must
  // EN: not trigger it again (otherwise infinite compilation/re-entry).
  // EN: Temporarily remove the compiling finally from stack: return/break/continue inside it must
  // EN: not trigger it again (otherwise infinite compilation/re-entry).
  for I := FFinallyStack.Count - 1 downto ATargetDepth do
  begin
    Node := TObject(FFinallyStack[I]);
    FFinallyStack.Delete(I);
    try
      Self.CompileStatement(TJSNode(Node));
    finally
      FFinallyStack.Insert(I, Node);
    end;
  end;
end;

// Обработчик finally для исключения: сохраняет значение в скрытую
// переменную, выполняет finally и повторно бросает сохранённое значение.
// EN: Finally handler for exception: stores value in hidden variable, runs finally, and rethrows
// EN: the stored value.
// EN: Finally handler for exception: stores value in hidden variable, runs finally, and rethrows
// EN: the stored value.
// EN: Finally handler for exception: stores value in hidden variable, runs finally, and rethrows
// EN: the stored value.
procedure TJSCompiler.CompileFinallyRethrow(ABody: TJSNode);
var
  Hidden, Saved: UnicodeString;
begin
  Inc(FTempCounter);
  Hidden := UnicodeString('$exc') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(Hidden));
  Emit(opStoreName, AddName(Hidden));
  Emit(opPop);
  Saved := FCurrentFinallyErrorName;
  FCurrentFinallyErrorName := Hidden;
  try
    Self.CompileStatement(ABody);
  finally
    FCurrentFinallyErrorName := Saved;
  end;
  Emit(opLoadName, AddName(Hidden));
  Emit(opThrow);
end;

// switch: последовательные сравнения discriminant со strict equality,
// затем fallthrough по телам case; break патчится на конец.
// EN: switch: sequential discriminant comparisons with strict equality, then fallthrough through
// EN: case bodies; break is patched to end.
// EN: switch: sequential discriminant comparisons with strict equality, then fallthrough through
// EN: case bodies; break is patched to end.
// EN: switch: sequential discriminant comparisons with strict equality, then fallthrough through
// EN: case bodies; break is patched to end.
procedure TJSCompiler.CompileSwitch(ANode: TJSSwitchStatement);
var
  I, J, JF, MatchJump, NoMatch, BodyStart, BodiesEnd: Integer;
  CaseNode: TJSSwitchCase;
  Patches: TList;
  DefaultIndex: Integer;
  Ctx: TLoopContext;
  AllStatements: TJSNodeList;
  UsedScope: Boolean;
  DiscName: UnicodeString;
begin
  // discriminant хранится в скрытой переменной, а не на стеке операндов:
  // return/throw внутри case не должны оставлять мусор на стеке VM.
  // EN: Keep discriminant in a hidden variable rather than on the operand
  // stack so return/throw inside a case cannot leak stack entries.
  Inc(FTempCounter);
  DiscName := UnicodeString('$sw') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(DiscName));
  Self.CompileExpression(ANode.Discriminant);
  Emit(opStoreName, AddName(DiscName));
  Emit(opPop);
  AllStatements := TJSNodeList.Create;
  for I := 0 to ANode.Cases.Count - 1 do
  begin
    CaseNode := TJSSwitchCase(ANode.Cases.NodeAt(I));
    for J := 0 to CaseNode.Statements.Count - 1 do
      AllStatements.AddNode(CaseNode.Statements.NodeAt(J));
  end;
  UsedScope := Self.BeginLexicalScope(AllStatements);
  AllStatements.Free;
  Patches := TList.Create;
  DefaultIndex := -1;
  try
    for I := 0 to ANode.Cases.Count - 1 do
    begin
      Patches.Add(Pointer(TList.Create));
      CaseNode := TJSSwitchCase(ANode.Cases.NodeAt(I));
      if CaseNode.Test <> nil then
      begin
        Emit(opLoadName, AddName(DiscName));
        Self.CompileExpression(CaseNode.Test);
        Emit(opStrictEq);
        JF := Self.EmitJump(opJumpIfFalse);
        MatchJump := Self.EmitJump(opJump);
        Patch(JF, Here);
        TList(Patches[I]).Add(Pointer(PtrInt(MatchJump)));
      end
      else
        DefaultIndex := I;
    end;
    NoMatch := Self.EmitJump(opJump);
    Ctx := TLoopContext(Self.PushLoop(''));
    Ctx.IsLoop := False;
    Ctx.IsBreakable := True;
    Ctx.FinallyDepth := FFinallyStack.Count;
    Ctx.ScopeDepth := FScopeDepth;
    Ctx.ContinueScopeDepth := FScopeDepth;
    for I := 0 to ANode.Cases.Count - 1 do
    begin
      BodyStart := Here;
      for J := 0 to TList(Patches[I]).Count - 1 do
        Patch(PtrInt(TList(Patches[I])[J]), BodyStart);
      if I = DefaultIndex then
        Patch(NoMatch, BodyStart);
      Self.CompileStatements(TJSSwitchCase(ANode.Cases.NodeAt(I)).Statements);
    end;
    BodiesEnd := Here;
    if DefaultIndex < 0 then
      Patch(NoMatch, BodiesEnd);
    if UsedScope then
    begin
      Emit(opPopScope);
      Dec(FScopeDepth);
    end;
    Self.PatchAll(Ctx.BreakPatches, BodiesEnd);
    Self.PopLoop;
  finally
    for I := 0 to Patches.Count - 1 do
      TList(Patches[I]).Free;
    Patches.Free;
  end;
end;

procedure TJSCompiler.CompileForInLeft(ALeft: TJSNode);
var
  Name: UnicodeString;
  VS: TJSVariableStatement;
  Decl: TJSVariableDeclarator;
  Target: TJSNode;
  Mode: TJSBindingMode;
begin
  if ALeft = nil then
    raise EJSCompileError.Create('invalid for-in target', 0, 0);
  Target := nil;
  Mode := bmAssign;
  if ALeft.Kind = nkVarStatement then
  begin
    VS := TJSVariableStatement(ALeft);
    if VS.Declarations.Count <> 1 then
      raise EJSCompileError.Create('invalid for-in declaration', ALeft.Line,
        ALeft.Column);
    Decl := TJSVariableDeclarator(VS.Declarations.NodeAt(0));
    if VS.IsUsing then
    begin
      if Decl.Target <> nil then
        raise EJSCompileError.Create('using destructuring is not supported',
          Decl.Line, Decl.Column);
      // Значение ресурса на стеке: проверить, сохранить hidden и
      // инициализировать неизменяемую привязку.
      Emit(opDup);
      Emit(opUsingCheck);
      Emit(opDup);
      Emit(opStoreName, AddName(Decl.HiddenName));
      Emit(opPop);
      Emit(opInitializeName, AddName(Decl.Name));
      Exit;
    end;
    if Decl.Target <> nil then
      Target := Decl.Target
    else
      Name := Decl.Name;
    if VS.DeclarationKind in [dkLet, dkConst] then
      Mode := bmInitialize
    else
      Mode := bmStore;
  end
  else if ALeft.Kind = nkIdentifier then
  begin
    Name := TJSIdentifier(ALeft).Name;
    if Name = 'arguments' then
      NoteArgumentsUse;
  end
  else if ALeft.Kind in [nkArrayLiteral, nkObjectLiteral, nkMember] then
    Target := ALeft
  else
    raise EJSCompileError.Create('unsupported for-in target', ALeft.Line,
      ALeft.Column);
  if Target <> nil then
    CompilePattern(Target, Mode)
  else if Mode = bmInitialize then
    Emit(opInitializeName, AddName(Name))
  else
  begin
    Emit(opStoreName, AddName(Name));
    Emit(opPop);
  end;
end;

  // for-in: итератор хранится на стеке; тело получает очередное имя, а
  // завершение итератора патчится на конец цикла.
  // EN: for-in: iterator is stored on stack; body gets next name, and iterator
  // EN: completion is patched to loop end.
procedure TJSCompiler.CompileForIn(ANode: TJSForInStatement);
var
  LoopStart, EndJump, Cleanup, AfterLoop: Integer;
  Ctx: TLoopContext;
  HasLexScope: Boolean;
  VS: TJSVariableStatement;
  D: TJSVariableDeclarator;
  Names: TJSNameList;
  I: Integer;
begin
  if ANode.IsOf then
  begin
    Self.CompileForOf(ANode);
    Exit;
  end;
  HasLexScope := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    (TJSVariableStatement(ANode.Left).DeclarationKind in [dkLet, dkConst]);
  if HasLexScope then
  begin
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    VS := TJSVariableStatement(ANode.Left);
    D := TJSVariableDeclarator(VS.Declarations.NodeAt(0));
    if D.Target <> nil then
    begin
      Names := TJSNameList.Create;
      try
        CollectPatternNames(D.Target, Names, VS.DeclarationKind = dkConst);
        for I := 0 to Names.Count - 1 do
          if VS.DeclarationKind = dkConst then
            Emit(opDeclareConst, AddName(Names.NameAt(I)))
          else
            Emit(opDeclareLet, AddName(Names.NameAt(I)));
      finally
        for I := 0 to Names.Count - 1 do
          TJSNameEntry(Names[I]).Free;
        Names.Free;
      end;
    end
    else if VS.DeclarationKind = dkConst then
      Emit(opDeclareConst, AddName(D.Name))
    else
      Emit(opDeclareLet, AddName(D.Name));
  end;
  Self.CompileExpression(ANode.Right);
  Emit(opForInInit);
  LoopStart := Here;
  EndJump := Self.EmitJump(opForInNext);
  if HasLexScope then
    Emit(opRenewLexScope);
  Self.CompileForInLeft(ANode.Left);
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  Ctx.ContinueTarget := LoopStart;
  Ctx.PushesIterator := True;
  Ctx.IsForOf := False;
  Emit(opResetCompletion);
  Self.CompileStatement(ANode.Body);
  Emit(opJump, LoopStart);
  Cleanup := Here;
  if HasLexScope then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  AfterLoop := Here;
  Patch(EndJump, AfterLoop);
  Self.PatchAll(Ctx.BreakPatches, Cleanup);
  Self.PatchAll(Ctx.ContinuePatches, LoopStart);
  Self.PopLoop;
end;

// for await-of: hidden iterator + await next(); поддерживает async iterables
// и sync iterables через Async-from-Sync обёртку. Закрытие на break/return
// выполняет await iterator.return().
// EN: for await-of: hidden iterator + await next(); supports async iterables
// and sync iterables through the Async-from-Sync wrapper. Closing on
// break/return awaits iterator.return().
procedure TJSCompiler.CompileForAwait(ANode: TJSForInStatement);
var
  LoopStart, EndJump, NormalDone, Cleanup, AfterLoop: Integer;
  Ctx: TLoopContext;
  HasLexScope, IsUsingHead: Boolean;
  VS: TJSVariableStatement;
  D: TJSVariableDeclarator;
  Names: TJSNameList;
  I: Integer;
  IterName: UnicodeString;
begin
  IsUsingHead := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    TJSVariableStatement(ANode.Left).IsUsing;
  HasLexScope := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    (TJSVariableStatement(ANode.Left).DeclarationKind in [dkLet, dkConst]);
  if HasLexScope then
  begin
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    VS := TJSVariableStatement(ANode.Left);
    D := TJSVariableDeclarator(VS.Declarations.NodeAt(0));
    if D.Target <> nil then
    begin
      Names := TJSNameList.Create;
      try
        CollectPatternNames(D.Target, Names, VS.DeclarationKind = dkConst);
        for I := 0 to Names.Count - 1 do
          if VS.DeclarationKind = dkConst then
            Emit(opDeclareConst, AddName(Names.NameAt(I)))
          else
            Emit(opDeclareLet, AddName(Names.NameAt(I)));
      finally
        for I := 0 to Names.Count - 1 do
          TJSNameEntry(Names[I]).Free;
        Names.Free;
      end;
    end
    else if VS.DeclarationKind = dkConst then
      Emit(opDeclareConst, AddName(D.Name))
    else
      Emit(opDeclareLet, AddName(D.Name));
    if VS.IsUsing then
    begin
      if D.HiddenName = '' then
      begin
        Inc(FTempCounter);
        D.HiddenName := UnicodeString('$using') +
          UnicodeString(IntToStr(FTempCounter));
      end;
      Emit(opDeclareVar, AddName(D.HiddenName));
    end;
  end;
  Inc(FTempCounter);
  IterName := UnicodeString('$ait') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(IterName));
  Self.CompileExpression(ANode.Right);
  Emit(opGetAsyncIterator);
  Emit(opStoreName, AddName(IterName));
  Emit(opPop);
  LoopStart := Here;
  Emit(opLoadName, AddName(IterName));
  Emit(opDup);
  Emit(opGetProp, AddName('next'));
  Emit(opCall, 0);
  Emit(opAwait);
  Emit(opDup);
  Emit(opGetProp, AddName('done'));
  EndJump := Self.EmitJump(opJumpIfTrue);
  Emit(opGetProp, AddName('value'));
  if HasLexScope then
    Emit(opRenewLexScope);
  Self.CompileForInLeft(ANode.Left);
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  Ctx.ContinueTarget := LoopStart;
  Ctx.PushesIterator := True;
  Ctx.IsForOf := False;
  Ctx.IsForAwait := True;
  Ctx.AsyncIteratorName := IterName;
  Emit(opResetCompletion);
  if IsUsingHead then
    Self.CompileLoopUsingBody(ANode.Body, D.HiddenName, VS.IsAwaitUsing)
  else
    Self.CompileStatement(ANode.Body);
  Emit(opJump, LoopStart);
  NormalDone := Here;
  Emit(opPop);
  Cleanup := Here;
  if HasLexScope then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  AfterLoop := Here;
  Patch(EndJump, NormalDone);
  Self.PatchAll(Ctx.BreakPatches, Cleanup);
  Self.PatchAll(Ctx.ContinuePatches, LoopStart);
  Self.PopLoop;
end;

// for-of: итератор хранится на стеке; next() вызывается перед каждой итерацией.
// EN: for-of: iterator is stored on stack; next() is called before each iteration.
// EN: for-of: iterator is stored on stack; next() is called before each iteration.
// EN: for-of: iterator is stored on stack; next() is called before each iteration.
procedure TJSCompiler.CompileForOf(ANode: TJSForInStatement);
var
  LoopStart, EndJump, Cleanup, AfterLoop: Integer;
  Ctx: TLoopContext;
  HasLexScope, IsUsingHead: Boolean;
  VS: TJSVariableStatement;
  D: TJSVariableDeclarator;
  Names: TJSNameList;
  I: Integer;
begin
  IsUsingHead := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    TJSVariableStatement(ANode.Left).IsUsing;
  HasLexScope := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    (TJSVariableStatement(ANode.Left).DeclarationKind in [dkLet, dkConst]);
  if HasLexScope then
  begin
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    VS := TJSVariableStatement(ANode.Left);
    D := TJSVariableDeclarator(VS.Declarations.NodeAt(0));
    if D.Target <> nil then
    begin
      Names := TJSNameList.Create;
      try
        CollectPatternNames(D.Target, Names, VS.DeclarationKind = dkConst);
        for I := 0 to Names.Count - 1 do
          if VS.DeclarationKind = dkConst then
            Emit(opDeclareConst, AddName(Names.NameAt(I)))
          else
            Emit(opDeclareLet, AddName(Names.NameAt(I)));
      finally
        for I := 0 to Names.Count - 1 do
          TJSNameEntry(Names[I]).Free;
        Names.Free;
      end;
    end
    else if VS.DeclarationKind = dkConst then
      Emit(opDeclareConst, AddName(D.Name))
    else
      Emit(opDeclareLet, AddName(D.Name));
    if VS.IsUsing then
    begin
      if D.HiddenName = '' then
      begin
        Inc(FTempCounter);
        D.HiddenName := UnicodeString('$using') +
          UnicodeString(IntToStr(FTempCounter));
      end;
      Emit(opDeclareVar, AddName(D.HiddenName));
    end;
  end;
  Self.CompileExpression(ANode.Right);
  Emit(opForOfInit);
  LoopStart := Here;
  EndJump := Self.EmitJump(opForOfNext);
  if HasLexScope then
    Emit(opRenewLexScope);
  Self.CompileForInLeft(ANode.Left);
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  Ctx.ContinueTarget := LoopStart;
  Ctx.PushesIterator := True;
  Ctx.IsForOf := True;
  Emit(opResetCompletion);
  if IsUsingHead then
    Self.CompileLoopUsingBody(ANode.Body, D.HiddenName, VS.IsAwaitUsing)
  else
    Self.CompileStatement(ANode.Body);
  Emit(opJump, LoopStart);
  Cleanup := Here;
  if HasLexScope then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  AfterLoop := Here;
  Patch(EndJump, Cleanup);
  Self.PatchAll(Ctx.BreakPatches, Cleanup);
  Self.PatchAll(Ctx.ContinuePatches, LoopStart);
  Self.PopLoop;
end;

// Скрытая функция инициализирует instance-поля на готовом this. Она
// компилируется в том же окружении класса и вызывается VM до/после super.
// EN: Hidden function initializes instance fields on a ready this. It is compiled in the same
// EN: class environment and called by VM before/after super.
// EN: Hidden function initializes instance fields on a ready this. It is compiled in the same
// EN: class environment and called by VM before/after super.
// EN: Hidden function initializes instance fields on a ready this. It is compiled in the same
// EN: class environment and called by VM before/after super.
function TJSCompiler.CompileClassFieldInitializer(ANode: TJSClassNode;
  AKeyPrefix: Integer): TJSFunctionProto;
var
  C: TJSCompiler;
  I: Integer;
  E: TJSClassElement;
  HiddenName: UnicodeString;
begin
  C := TJSCompiler.Create(FHeap, FSourceName, False);
  try
    CopyPrivateState(C);
    C.FProto := TJSFunctionProto.Create('$fields', 0, True);
    C.FProto.SourceName := FSourceName;
    if FProto <> nil then
      C.FProto.ModuleSpecifier := FProto.ModuleSpecifier;
    C.FProto.IsMethod := True;
    C.FArgumentsOwner := C.FProto;
    if ClassHasPrivate(ANode, False) then
    begin
      C.Emit(opLoadThis);
      C.Emit(opPrivateBrand, C.AddName(C.FPrivateBrand));
    end;
    for I := 0 to ANode.Elements.Count - 1 do
    begin
      E := TJSClassElement(ANode.Elements.NodeAt(I));
      if (E.ElementKind <> cekField) or E.IsStatic then
        Continue;
      C.FProto.Chunk.MarkLine(C.Here, E.Line, E.Column);
      C.Emit(opLoadThis);
      if E.KeyExpr <> nil then
      begin
        HiddenName := UnicodeString('$ck') + UnicodeString(IntToStr(AKeyPrefix)) +
          '_' + UnicodeString(IntToStr(I));
        C.Emit(opLoadName, C.AddName(HiddenName));
      end;
      if E.FieldInit <> nil then
      begin
        if E.KeyExpr <> nil then
        begin
          C.CompileExpression(E.FieldInit);
          if C.IsAnonymousFunctionDefinitionNode(E.FieldInit) then
            C.Emit(opSetFunctionNameUnder, 0);
        end
        else
          C.CompileExpressionNamed(E.FieldInit, E.KeyName);
      end
      else
        C.Emit(opLoadUndefined);
      if E.KeyExpr <> nil then
      begin
        C.Emit(opPutPropDyn);
        C.Emit(opPop);
      end
      else if (Length(E.KeyName) > 0) and (E.KeyName[1] = '#') then
        C.Emit(opDefineMethod, C.AddName(C.PrivateTarget(E.KeyName, E.Line,
          E.Column)))
      else
      begin
        C.Emit(opPutProp, C.AddName(E.KeyName));
        C.Emit(opPop);
      end;
    end;
    C.Emit(opLoadUndefined);
    C.Emit(opReturn);
    C.ExportPrivateState;
    Result := C.FProto;
    C.FProto := nil;
  finally
    C.Free;
  end;
end;

// Static block компилируется в скрытую функцию; VM вызывает её с this=class.
// EN: Static block is compiled into a hidden function; VM calls it with this=class.
// EN: Static block is compiled into a hidden function; VM calls it with this=class.
// EN: Static block is compiled into a hidden function; VM calls it with this=class.
function TJSCompiler.CompileStaticBlock(
  AElement: TJSClassElement): TJSFunctionProto;
var
  C: TJSCompiler;
  UsedScope: Boolean;
begin
  C := TJSCompiler.Create(FHeap, FSourceName, False);
  try
    CopyPrivateState(C);
    C.FProto := TJSFunctionProto.Create('$static', 0, True);
    C.FProto.SourceName := FSourceName;
    if FProto <> nil then
      C.FProto.ModuleSpecifier := FProto.ModuleSpecifier;
    C.FProto.IsMethod := True;
    C.FArgumentsOwner := C.FProto;
    C.EmitPrologue(AElement.BodyBlock.Body);
    UsedScope := C.BeginLexicalScope(AElement.BodyBlock.Body);
    C.CompileStatements(AElement.BodyBlock.Body);
    C.Emit(opLoadUndefined);
    C.EndLexicalScope(UsedScope);
    C.Emit(opReturn);
    C.ExportPrivateState;
    Result := C.FProto;
    C.FProto := nil;
  finally
    C.Free;
  end;
end;

// Static field initializer компилируется в скрытую функцию с this=class и
// HomeObject=class, чтобы `super.x`/`super[x]` видели прототип базового
// конструктора. Вызов идёт из CompileClassNode сразу после opSetHomeObject.
// EN: Static field initializer is compiled into a hidden function with
// this=class and HomeObject=class so `super.x`/`super[x]` see the base
// constructor prototype. CompileClassNode invokes it right after opSetHomeObject.
function TJSCompiler.CompileStaticFieldInitializer(ANode: TJSClassNode;
  AKeyPrefix, AIndex: Integer): TJSFunctionProto;
var
  C: TJSCompiler;
  E: TJSClassElement;
  HiddenName: UnicodeString;
begin
  C := TJSCompiler.Create(FHeap, FSourceName, False);
  try
    CopyPrivateState(C);
    C.FProto := TJSFunctionProto.Create('$staticfield', 0, True);
    C.FProto.SourceName := FSourceName;
    if FProto <> nil then
      C.FProto.ModuleSpecifier := FProto.ModuleSpecifier;
    C.FProto.IsMethod := True;
    C.FArgumentsOwner := C.FProto;
    E := TJSClassElement(ANode.Elements.NodeAt(AIndex));
    C.FProto.Chunk.MarkLine(C.Here, E.Line, E.Column);
    C.Emit(opLoadThis);
    if E.KeyExpr <> nil then
    begin
      HiddenName := UnicodeString('$ck') + UnicodeString(IntToStr(AKeyPrefix)) +
        '_' + UnicodeString(IntToStr(AIndex));
      C.Emit(opLoadName, C.AddName(HiddenName));
    end;
    if E.FieldInit <> nil then
    begin
      if E.KeyExpr <> nil then
      begin
        C.CompileExpression(E.FieldInit);
        if C.IsAnonymousFunctionDefinitionNode(E.FieldInit) then
          C.Emit(opSetFunctionNameUnder, 0);
      end
      else
        C.CompileExpressionNamed(E.FieldInit, E.KeyName);
    end
    else
      C.Emit(opLoadUndefined);
    if E.KeyExpr <> nil then
    begin
      C.Emit(opPutPropDyn);
      C.Emit(opPop);
    end
    else if (Length(E.KeyName) > 0) and (E.KeyName[1] = '#') then
      C.Emit(opDefineMethod, C.AddName(C.PrivateTarget(E.KeyName, E.Line,
        E.Column)))
    else
    begin
      C.Emit(opPutProp, C.AddName(E.KeyName));
      C.Emit(opPop);
    end;
    C.Emit(opLoadUndefined);
    C.Emit(opReturn);
    C.ExportPrivateState;
    Result := C.FProto;
    C.FProto := nil;
  finally
    C.Free;
  end;
end;

procedure TJSCompiler.CompileClassNode(ANode: TJSClassNode;
  AAsStatement: Boolean; const AInferredName: UnicodeString);
var
  I, Idx: Integer;
  E, Ctor: TJSClassElement;
  Proto: TJSFunctionProto;
  HasClassScope, HasProtoMethods, HasComputedFields, HiddenPushed: Boolean;
  NameConst, KeyConst, KeyPrefix, PrivateCount: Integer;
  HiddenName, SavedBrand, CtorName, MethodDispName: UnicodeString;
  InstPrivate, StaticPrivate: Boolean;
begin
  HasClassScope := (ANode.Name <> '') and (ANode.Name <> '*default*');
  if HasClassScope then
  begin
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    NameConst := AddName(ANode.Name);
    Emit(opDeclareConst, NameConst);
  end
  else
    NameConst := 0;

  HasComputedFields := False;
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if (E.ElementKind = cekField) and (E.KeyExpr <> nil) then
      HasComputedFields := True;
  end;
  HiddenPushed := False;
  KeyPrefix := 0;
  if HasComputedFields then
  begin
    Inc(FClassKeyCounter);
    KeyPrefix := FClassKeyCounter;
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    HiddenPushed := True;
    for I := 0 to ANode.Elements.Count - 1 do
    begin
      E := TJSClassElement(ANode.Elements.NodeAt(I));
      if (E.ElementKind <> cekField) or (E.KeyExpr = nil) then
        Continue;
      HiddenName := UnicodeString('$ck') + UnicodeString(IntToStr(KeyPrefix)) +
        '_' + UnicodeString(IntToStr(I));
      Emit(opDeclareLet, AddName(HiddenName));
      Self.CompileExpression(E.KeyExpr);
      Emit(opInitializeName, AddName(HiddenName));
    end;
  end;

  Ctor := nil;
  HasProtoMethods := False;
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if E.ElementKind = cekConstructor then
      Ctor := E
    else if (not E.IsStatic) and
      (E.ElementKind in [cekMethod, cekGet, cekSet]) then
      HasProtoMethods := True;
  end;
  if Ctor = nil then
    raise EJSCompileError.Create('class has no constructor', ANode.Line,
      ANode.Column);

  if ANode.SuperClass <> nil then
    Self.CompileExpression(ANode.SuperClass);
  SavedBrand := FPrivateBrand;
  PrivateCount := FPrivateNames.Count;
  PushPrivateClass(ANode);
  InstPrivate := ClassHasPrivate(ANode, False);
  StaticPrivate := ClassHasPrivate(ANode, True);
  CtorName := ANode.Name;
  if (CtorName = '') and (AInferredName <> '') then
    CtorName := AInferredName;
  Proto := Self.CompileFunctionNode(Ctor.Value);
  Proto.Name := CtorName;
  Proto.IsClassConstructor := True;
  Proto.IsDerivedConstructor := ANode.SuperClass <> nil;
  if (ANode.SuperClass <> nil) and (not ANode.HasExplicitConstructor) then
    Proto.IsDefaultDerived := True;
  Idx := FProto.Chunk.AddFunction(Proto);
  Emit(opNewClosure, Idx);
  Emit(opSetClassHomeObject);
  if ANode.SuperClass <> nil then
    Emit(opInitClass);

  if HasProtoMethods then
  begin
    Emit(opDup);
    Emit(opGetProp, AddName('prototype'));
    for I := 0 to ANode.Elements.Count - 1 do
    begin
      E := TJSClassElement(ANode.Elements.NodeAt(I));
      if (E.ElementKind in [cekConstructor, cekField, cekStaticBlock]) or
        E.IsStatic then
        Continue;
      Emit(opDup);
      if E.KeyExpr <> nil then
        Self.CompileExpression(E.KeyExpr);
      Proto := Self.CompileFunctionNode(E.Value);
      Proto.IsMethod := True;
      if E.KeyExpr = nil then
      begin
        if E.ElementKind = cekGet then
          MethodDispName := 'get ' + E.KeyName
        else if E.ElementKind = cekSet then
          MethodDispName := 'set ' + E.KeyName
        else
          MethodDispName := E.KeyName;
        Proto.Name := MethodDispName;
      end;
      Idx := FProto.Chunk.AddFunction(Proto);
      Emit(opNewClosure, Idx);
      if E.KeyExpr <> nil then
      begin
        if E.ElementKind = cekGet then
        begin
          Emit(opSetFunctionNameUnder, 1);
          Emit(opDefineGetterDyn);
        end
        else if E.ElementKind = cekSet then
        begin
          Emit(opSetFunctionNameUnder, 2);
          Emit(opDefineSetterDyn);
        end
        else
        begin
          Emit(opSetFunctionNameUnder, 0);
          Emit(opDefineMethodDyn);
        end;
      end
      else if (Length(E.KeyName) > 0) and (E.KeyName[1] = '#') then
      begin
        KeyConst := AddName(PrivateTarget(E.KeyName, E.Line, E.Column));
        if E.ElementKind = cekGet then
          Emit(opDefineGetter, KeyConst)
        else if E.ElementKind = cekSet then
          Emit(opDefineSetter, KeyConst)
        else
          Emit(opDefineMethod, KeyConst);
      end
      else if E.ElementKind = cekGet then
        Emit(opDefineGetter, AddName(E.KeyName))
      else if E.ElementKind = cekSet then
        Emit(opDefineSetter, AddName(E.KeyName))
      else
        Emit(opDefineMethod, AddName(E.KeyName));
    end;
    Emit(opPop);
  end;

  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if (E.ElementKind in [cekConstructor, cekField, cekStaticBlock]) or
      (not E.IsStatic) then
      Continue;
    Emit(opDup);
    if E.KeyExpr <> nil then
      Self.CompileExpression(E.KeyExpr);
    Proto := Self.CompileFunctionNode(E.Value);
    Proto.IsMethod := True;
    if E.KeyExpr = nil then
    begin
      if E.ElementKind = cekGet then
        MethodDispName := 'get ' + E.KeyName
      else if E.ElementKind = cekSet then
        MethodDispName := 'set ' + E.KeyName
      else
        MethodDispName := E.KeyName;
      Proto.Name := MethodDispName;
    end;
    Idx := FProto.Chunk.AddFunction(Proto);
    Emit(opNewClosure, Idx);
    if E.KeyExpr <> nil then
    begin
      if E.ElementKind = cekGet then
      begin
        Emit(opSetFunctionNameUnder, 1);
        Emit(opDefineGetterDyn);
      end
      else if E.ElementKind = cekSet then
      begin
        Emit(opSetFunctionNameUnder, 2);
        Emit(opDefineSetterDyn);
      end
      else
      begin
        Emit(opSetFunctionNameUnder, 0);
        Emit(opDefineMethodDyn);
      end;
    end
    else if (Length(E.KeyName) > 0) and (E.KeyName[1] = '#') then
    begin
      KeyConst := AddName(PrivateTarget(E.KeyName, E.Line, E.Column));
      if E.ElementKind = cekGet then
        Emit(opDefineGetter, KeyConst)
      else if E.ElementKind = cekSet then
        Emit(opDefineSetter, KeyConst)
      else
        Emit(opDefineMethod, KeyConst);
    end
    else if E.ElementKind = cekGet then
      Emit(opDefineGetter, AddName(E.KeyName))
    else if E.ElementKind = cekSet then
      Emit(opDefineSetter, AddName(E.KeyName))
    else
      Emit(opDefineMethod, AddName(E.KeyName));
  end;

  // Class binding нужен static blocks/fields; оставляем C на стеке.
  // EN: Class binding is needed for static blocks/fields; leave C on stack.
  // EN: Class binding is needed for static blocks/fields; leave C on stack.
  // EN: Class binding is needed for static blocks/fields; leave C on stack.
  if HasClassScope then
  begin
    Emit(opDup);
    Emit(opInitializeName, NameConst);
  end
  else if AAsStatement then
  begin
    Emit(opDup);
    Emit(opInitializeName, AddName(ANode.Name));
  end;

  // Static brand должен существовать до static fields/blocks.
  // EN: Static brand must exist before static fields/blocks.
  // EN: Static brand must exist before static fields/blocks.
  // EN: Static brand must exist before static fields/blocks.
  if StaticPrivate then
  begin
    Emit(opDup);
    Emit(opPrivateBrand, AddName(FPrivateBrand));
  end;

  // Static fields/blocks выполняются в порядке объявления.
  // EN: Static fields/blocks execute in declaration order.
  // EN: Static fields/blocks execute in declaration order.
  // EN: Static fields/blocks execute in declaration order.
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if E.ElementKind = cekStaticBlock then
    begin
      Emit(opDup);
      Proto := CompileStaticBlock(E);
      Idx := FProto.Chunk.AddFunction(Proto);
      Emit(opNewClosure, Idx);
      Emit(opSetHomeObject);
      Emit(opCall, 0);
      Emit(opPop);
      Continue;
    end;
    if (E.ElementKind <> cekField) or (not E.IsStatic) then
      Continue;
    Emit(opDup);
    Proto := CompileStaticFieldInitializer(ANode, KeyPrefix, I);
    Idx := FProto.Chunk.AddFunction(Proto);
    Emit(opNewClosure, Idx);
    Emit(opSetHomeObject);
    Emit(opCall, 0);
    Emit(opPop);
  end;

  // Instance fields: скрытый initializer, который VM вызовет на this.
  // Brand-only initializer нужен и классу с private methods без полей.
  // EN: Instance fields: hidden initializer that VM will call on this. Brand-only initializer is
  // EN: also needed for class with private methods but no fields.
  // EN: Instance fields: hidden initializer that VM will call on this. Brand-only initializer is
  // EN: also needed for class with private methods but no fields.
  // EN: Instance fields: hidden initializer that VM will call on this. Brand-only initializer is
  // EN: also needed for class with private methods but no fields.
  if InstPrivate then
  begin
    Proto := CompileClassFieldInitializer(ANode, KeyPrefix);
    Idx := FProto.Chunk.AddFunction(Proto);
    Emit(opNewClosure, Idx);
    Emit(opSetClassFields);
  end
  else
    for I := 0 to ANode.Elements.Count - 1 do
    begin
      E := TJSClassElement(ANode.Elements.NodeAt(I));
      if (E.ElementKind = cekField) and (not E.IsStatic) then
      begin
        Proto := CompileClassFieldInitializer(ANode, KeyPrefix);
        Idx := FProto.Chunk.AddFunction(Proto);
        Emit(opNewClosure, Idx);
        Emit(opSetClassFields);
        Break;
      end;
    end;

  PopPrivateClass(FPrivateNames.Count - PrivateCount, SavedBrand);

  if HiddenPushed then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  if HasClassScope then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  // Class declaration — statement, а не expression: значение класса не
  // должно оставаться на операндном стеке (иначе ломается for-of iterator).
  // EN: A class declaration is a statement, not an expression: the class
  // EN: value must not remain on the operand stack (it would corrupt for-of).
  if AAsStatement then
  begin
    if HasClassScope then
    begin
      Emit(opDup);
      Emit(opInitializeName, AddName(ANode.Name));
    end;
    Emit(opPop);
  end;
end;

procedure TJSCompiler.CompileWithNode(ANode: TJSWithStatement);
begin
  // Консервативно считаем, что with может скрыть динамическое обращение.
  // EN: Conservatively assume that with may hide a dynamic access.
  // EN: Conservatively assume that with may hide a dynamic access.
  // EN: Conservatively assume that with may hide a dynamic access.
  NoteArgumentsUse;
  Self.CompileExpression(ANode.ObjectExpr);
  Emit(opPushScope);
  Inc(FScopeDepth);
  Self.CompileStatement(ANode.Body);
  Emit(opPopScope);
  Dec(FScopeDepth);
end;

// Метка регистрируется как breakable-контекст; continue ищет только циклы.
// EN: Label is registered as breakable context; continue looks only for loops.
// EN: Label is registered as breakable context; continue looks only for loops.
// EN: Label is registered as breakable context; continue looks only for loops.
function TJSCompiler.IsIterationNode(ANode: TJSNode): Boolean;
begin
  if ANode = nil then
    Exit(False);
  case ANode.Kind of
    nkFor, nkForIn, nkWhile, nkDoWhile: Result := True;
    nkLabeled: Result := Self.IsIterationNode(TJSLabeledStatement(ANode).Body);
  else
    Result := False;
  end;
end;

// Метка на цикле должна принадлежать самому циклу, иначе continue label не
// находит цель. Метки на не-циклах остаются breakable-контекстами.
// EN: Label on a loop must belong to the loop itself, otherwise continue label cannot find
// EN: target. Labels on non-loops remain breakable contexts.
// EN: Label on a loop must belong to the loop itself, otherwise continue label cannot find
// EN: target. Labels on non-loops remain breakable contexts.
// EN: Label on a loop must belong to the loop itself, otherwise continue label cannot find
// EN: target. Labels on non-loops remain breakable contexts.
procedure TJSCompiler.CompileLabeled(ANode: TJSLabeledStatement);
var
  Ctx: TLoopContext;
  EndPC, SavedLabels: Integer;
begin
  if Self.IsIterationNode(ANode.Body) then
  begin
    SavedLabels := FLabelStack.Count;
    FLabelStack.Add(ANode.LabelName);
    try
      Self.CompileStatement(ANode.Body);
    finally
      while FLabelStack.Count > SavedLabels do
        FLabelStack.Delete(FLabelStack.Count - 1);
    end;
    Exit;
  end;
  Ctx := TLoopContext.Create(ANode.LabelName, False);
  Ctx.IsBreakable := True;
  Ctx.FinallyDepth := FFinallyStack.Count;
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  FLoops.Add(Pointer(Ctx));
  Self.CompileStatement(ANode.Body);
  EndPC := Here;
  Self.PatchAll(Ctx.BreakPatches, EndPC);
  Self.PatchAll(Ctx.ContinuePatches, EndPC);
  FLoops.Delete(FLoops.Count - 1);
  Ctx.Free;
end;

end.
