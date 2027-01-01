unit jscompiler;
{$mode objfpc}{$H+}

{ jscompiler — компилятор AST в байт-код. / Compiler from AST to bytecode.
  Назначение: обход TJSProgram/TJSNode и генерация TJSFunctionProto для VM;
  module goal пропускает top-level lexical scope, экспортирует function-init
  metadata, поддерживает block function hoisting и компилирует dynamic
  `import()`/`import.meta` в opImport/opImportMeta с module specifier-ом;
  name inference default export (`default`), using на top-level модуля и
  options для import attributes; CompileTemplateArray эмитит opLoadUndefined
  для cooked-части tagged template с invalid escape (raw остаётся строкой).
  EN: the module goal also compiles dynamic `import()`/`import.meta` into
  opImport/opImportMeta with the owning module specifier, applies default-export
  name inference (`default`), and supports top-level module `using`.
  EN: Purpose: walks TJSProgram/TJSNode and generates TJSFunctionProto for the
  VM; the module goal skips the top-level lexical scope, records function-init
  metadata, and handles block function hoisting.
  Устройство: эмитит инструкции через TJSChunk, интернирует имена в
  TJSHeap.Names и кладёт NameId в ckName; вызовы методов obj.m() в
  CompileCall/CompileTailCall/CompileTailTaggedTemplate/nkTaggedTemplate
  эмитят opDupGetProp (при FStrictExprDepth=0, не-private); discarded ++/--
  над slot в nkExpressionStatement и CompileFor.Update при
  not FTrackCompletion эмитят opIncSlotPop/opDecSlotPop; собирает hoisting var/function,
  патчит прямые и обратные переходы, компилирует циклы, switch, for-in, with,
  try/catch/finally (finally дублируется инлайн на путях return/break/continue);
  явный `return Expression` помечается операндом opReturn (A=1) для await-семантики
  async-генераторов; for-of/for-await кэшируют next, проверяют объектность результата
  next() и генерируют runtime-обработчик закрытия итератора при throw в теле;
  создаёт вложенные прототипы функций, lexical scopes для let/const, lowering
  классов/arrows/генераторов (`opGeneratorStart`/`opYield`/`opYieldStar`,
  return-путь через активные finally) и async (`opAwait`, `IsAsync`),
  раздельные parameter/body/variable environments, eval var bindings,
  function name inference (static/dynamic/computed), parameter prologue/
  pattern-binding, уникальные private
  storage/brand-ключи и lexical private-scope; экспортирует private mapping в
  прототип для debug eval; проксирует ошибки через EJSCompileError;
  top-level let/const/class Script-goal размещаются в постоянном global
  lexical environment (FBindings глобального env), переживающем
  Evaluate/ExecuteFile; eval/Function получают собственный env (eval-прототип
  помечается IsEval); field/static
  initializer hidden-функции и лексически вложенные arrow получают
  InClassFieldInitializer для direct-eval ContainsArguments.
  Identifier-assignment/update в функциях без with/direct eval компилируются
  через opLoadName/opStoreName или fused update-opcodes; dynamic scope
  определяется pre-scan-ом AST. Compile-time strict-expression контекст
  (FStrictExprDepth) используется для class heritage/computed keys: Emit
  выбирает strict-варианты store/put/ref/update/delete и call_eval_strict, не
  меняя IsStrict sloppy-прототипа. Annex B B.3.3 eval copy пишет напрямую в
  VariableEnvironment через opPutVarEnvName (минуя with/object env), а sloppy
  CallExpression assignment/update target вызывает цель для эффекта и бросает
  intrinsic ReferenceError. Bitwise-литералы справа от &/| используют
  opBitAndConst/opBitOrConst. Frame slots теперь гибридные: в слоты попадают
  параметры, var и простые let/const (включая for-счётчики), кроме захваченных
  вложенными функциями/классами, дублирующихся/конфликтующих lexical-имён,
  for-let с замыканиями и функций с with/direct eval/arguments/try; захваченные
  и lexical-переменные с TDZ/const-семантикой при необходимости остаются в
  локальном env (HasLocalEnv), а слоты несут флаги lexical/const. Флаг
  NeedsArguments выставляется при компиляции обращений к arguments;
  arrow-функции наследуют owner внешней non-arrow функции. ES2019–ES2021:
  optional catch binding без пустого окружения; `??`/`?.`/`??=` проверяют
  nullish через opIsNullish (только null/undefined, без Abstract Equality
  special-case для [[IsHTMLDDA]]);
  логические присваивания с однократным LHS-reference; optional chaining
  через chain-context с режимами value/callee/delete и общими патчами конца
  цепочки. Деструктуризация использует iterator protocol (opDestruct*,
  IteratorClose на normal/abrupt путях), object rest копирует оставшиеся
  enumerable-свойства, super-цели разрешены в assignment patterns; static
  field initializer компилируется в скрытую функцию с HomeObject=class
  (instance fields — HomeObject=prototype); using
  поддержан в for-head/for-of с disposal в нужный момент; dispose-метод и
  async-флаг захватываются в скрытые переменные при инициализации ресурса.
  EN: Design: emits instructions via TJSChunk, interns names in TJSHeap.Names and stores NameId in ckName;
  EN: collects var/function hoisting, patches forward/back jumps, compiles loops/switch/for-in/with/
  EN: try/catch/finally (finally is inlined on return/break/continue paths); explicit `return Expression`
  EN: is marked with opReturn operand A=1 for async-generator await semantics; for-of/for-await cache
  EN: next, validate next() result objectness, and emit a runtime iterator-close handler for body throws;
  EN: creates nested function protos, lexical scopes for let/const, class/arrow lowering, parameter
  EN: prologue/pattern binding, unique private
  EN: storage/brand keys and lexical private scope; exports private mapping for debug eval; wraps errors as EJSCompileError.
  EN: Identifier assignment/update in functions without with/direct eval uses opLoadName/opStoreName or fused
  EN: update opcodes; dynamic scope is detected by AST pre-scan. Bitwise literals on &/| right side use const opcodes.
  EN: Simple functions without closures/dynamics compile locals/params to frame slots (opLoadSlot/opStoreSlot).
  EN: Hybrid slots also keep uncaptured params/var/simple let/const (including
  for counters) in slots; captured/conflicting/dynamic names remain in the
  local env (HasLocalEnv) and slot lexical/const flags enforce TDZ/TypeError.
  EN: Base member expressions before a computed `[index]` use opGetIndexedBaseProp* for indexed host properties.
  EN: NeedsArguments is set when compiling `arguments` access; arrows inherit outer non-arrow owner.
  EN: ES2019–ES2021: optional catch binding without an empty environment; `??`/`?.`/`??=`
  EN: use opIsNullish (null/undefined only, not Abstract Equality [[IsHTMLDDA]] special-case);
  EN: logical assignment with a single LHS reference; optional chaining via chain contexts with
  EN: value/callee/delete modes and shared end patches.
  Completion values: if/loops/for-in/for-of/switch/try/with применяют UpdateEmpty
  (пустая ветвь/итерация даёт undefined); finally сохраняет/восстанавливает
  completion try/catch; break/continue не затирают накопленное значение V.
  Отслеживание completion (opSetCompletion/opLoadCompletion/opStoreSlotCompletion)
  эмитится только в script/eval (CompileProgram/CompileEvalProgram); внутри
  тел функций, class field/static initializer и static block FTrackCompletion
  выключен, expression statements используют opPop/opStoreSlotPop.
  Annex B B.3.3: block-level FunctionDeclaration в sloppy-коде получает
  var-binding (var/общее окружение) с ранней проверкой конфликтов, отдельный
  block lexical binding и копирование в VariableEnvironment в точке вычисления;
  strict/generator/async декларации остаются лексическими. Template objects
  кешируются per-site в скрытых корневых переменных; TCO распространяется на
  conditional/logical/coalesce/sequence/tagged-template в strict return.
  Identifier-call внутри with получает with-объект как this: компилятор ведёт
  стек активных lexical/var bindings и скрытых with-объектов, чтобы отличать
  разрешение через Object Environment Record от внутреннего shadowing; порядок
  HasProperty/unscopables/GetBindingValue эмитится один раз без лишних proxy
  трапов. В script-goal скрытая лексическая ссылка на глобальный объект нужна
  для strict-присваивания (HasProperty после RHS) и разрешения имени вне with.
  Простые super/member computed-присваивания откладывают ToPropertyKey до
  после RHS (кроме примитивного super-ключа, где конверсия не наблюдаема),
  а delete super[expr] вычисляет Expression без ToPropertyKey.
  Владение: CompileProgram/CompileFunctionNode возвращают owned-прототип;
  TJSChunk.AddFunction забирает владение вложенным прототипом.
  EN: Ownership: CompileProgram/CompileFunctionNode return an owned proto; TJSChunk.AddFunction takes ownership of nested proto.
  Базовые member-выражения перед вычисляемым `[index]` компилируются через
  opGetIndexedBaseProp*/opGetIndexedBasePropDyn для индексированных host-свойств.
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

  TPrivateKind = (pkField, pkMethod, pkAccessor);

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

  TTemplateSiteEntry = class
  public
    Node: TJSNode;
    Name: UnicodeString;
  end;

  TAnnexBEntry = class
  public
    Node: TJSNode;
    Name: UnicodeString;
  end;

  TWithScopeEntry = class
  public
    HiddenName: UnicodeString;
    GlobalHiddenName: UnicodeString;
    BindingMark: Integer;
  end;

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
    FNeedsLocalEnv: Boolean;
    FLexEnvScopeStack: TList;
    FSlotScopeStart: Integer;
    FCompletionStoreSlot: Boolean;
    FCompletionEmitted: Boolean;
    // Отслеживание completion value нужно только для script/eval
    // (CompileProgram/CompileEvalProgram) и не нужно внутри тел функций,
    // class field/static initializer и static block. При False
    // EmitCompletionUndefined/Save/Restore и nkExpressionStatement не эмитят
    // opSetCompletion/opLoadCompletion/opStoreSlotCompletion.
    // EN: Completion tracking is needed only for script/eval programs and
    // not inside function bodies, class field/static initializers or static
    // blocks. When False these helpers omit completion opcodes.
    FTrackCompletion: Boolean;
    FStoreSlotPop: Boolean;
    FSourceName: UnicodeString;
    FModuleReferrer: UnicodeString;
    FInClassInitializer: Boolean;
    FNextFunctionIsClassConstructor: Boolean;
    FNextFunctionIsDerivedConstructor: Boolean;
    FLoops: TList;
    FFinallyStack: TList;
    FFinallyTryIds: TList;
    FCurrentFinallyErrorName: UnicodeString;
    FLabelStack: TStringList;
    FTempCounter: Integer;
    FClassKeyCounter: Integer;
    FPrivateNames: TList;
    FPrivateBrand: UnicodeString;
    FPrivatePrefix: UnicodeString;
    FScopeDepth: Integer;
    FIsEvalCode: Boolean;
    FBodyVarEnvActive: Boolean;
    FIsFunctionBody: Boolean;
    FOuterDynamic: Boolean;
    FTemplateSites: TList;
    FOwnsTemplateSites: Boolean;
    FAnnexBFuncs: TList;
    FAnnexBShadowDepth: Integer;
    FBindingScopes: TList;
    FWithScopes: TList;
    FGlobalObjectName: UnicodeString;
    // Compile-time strict-expression context (class heritage/computed keys).
    // Maps strict-sensitive opcodes to their strict variants without changing
    // the surrounding sloppy prototype's IsStrict flag.
    FStrictExprDepth: Integer;
    function Here: Integer;
    procedure Emit(AOp: TJSOPCode; AOperand: Integer = 0);
    function EmitJump(AOp: TJSOPCode): Integer;
    procedure Patch(APosition, AValue: Integer);
    procedure AddPatch(AList: TList; APosition: Integer);
    procedure PatchAll(AList: TList; ATarget: Integer);
    function AddName(const AName: UnicodeString): Integer;
    function AddValue(AValue: TJSValue): Integer;
    procedure EmitCompletionUndefined;
    procedure EmitCheckThis;
    function SaveCompletion: UnicodeString;
    procedure RestoreCompletion(const AName: UnicodeString);
    procedure CollectHoists(ANode: TJSNode; ANames: TList; AFuncs: TList);
    procedure CollectVarNames(ANode: TJSNode; ANames: TJSNameList);
    function UnwrapLabelledFunction(ANode: TJSNode): TJSFunctionNode;
    procedure CollectTopLevelFunctions(ABody: TJSNodeList; AFuncs: TList);
    procedure CollectDirectFunctions(ABody: TJSNodeList; AFuncs: TList);
    function HasDirectFunctions(ABody: TJSNodeList): Boolean;
    procedure EmitDirectFunctionHoist(AFn: TJSFunctionNode);
    procedure EmitDirectFunctionHoists(ABody: TJSNodeList);
    procedure AnalyzeAnnexB(ABody: TJSNodeList; AParamNames: TJSNameList);
    procedure AnalyzeAnnexBList(ABody: TJSNodeList; AEnclosing: TJSNameList;
      AIsTopLevel: Boolean; AParamNames: TJSNameList);
    procedure AnalyzeAnnexBStatement(ANode: TJSNode; AEnclosing: TJSNameList;
      AParamNames: TJSNameList);
    procedure AddAnnexBCandidate(AFn: TJSFunctionNode;
      AEnclosing: TJSNameList; AParamNames: TJSNameList);
    function FindAnnexBEntry(ANode: TJSNode): TAnnexBEntry;
    procedure EmitThrowReferenceError(const AMessage: UnicodeString);
    procedure EmitInvalidCallAssignmentTarget(ANode: TJSNode);
    procedure EmitAnnexBRefreshNode(ANode: TJSNode);
    procedure EmitAnnexBRefreshList(ABody: TJSNodeList);
    procedure EmitAnnexBCopy(ANode: TJSNode);
    function CloneNameList(AList: TJSNameList): TJSNameList;
    procedure PushBindingScope(ANames: TJSNameList);
    procedure PushBindingScopeBody(ABody: TJSNodeList;
      AIncludeFunctions: Boolean);
    procedure PushBindingScopeName(const AName: UnicodeString);
    procedure PushBindingScopeDecl(ADecl: TJSVariableStatement);
    procedure PopBindingScope;
    function NameBoundSince(AMark: Integer;
      const AName: UnicodeString): Boolean;
    procedure PushWithScope(const AHiddenName, AGlobalHiddenName: UnicodeString);
    procedure PopWithScope;
    procedure CopyContextTo(ACompiler: TJSCompiler);
    procedure EmitIdentifierCallCallee(const AName: UnicodeString);
    procedure CollectPatternNames(ANode: TJSNode; ANames: TJSNameList;
      AIsConst: Boolean);
    procedure PushPrivateClass(ANode: TJSClassNode);
    procedure PopPrivateClass(ACount: Integer;
      const ASavedBrand, ASavedPrefix: UnicodeString);
    procedure CopyPrivateState(ACompiler: TJSCompiler);
    function PrivateTarget(const AName: UnicodeString;
      ALine, AColumn: Integer): UnicodeString;
    function PrivateKind(const AName: UnicodeString;
      ALine, AColumn: Integer): TPrivateKind;
    procedure EmitPrivateGet(const AName: UnicodeString;
      ALine, AColumn: Integer);
    procedure EmitPrivatePut(const AName: UnicodeString;
      ALine, AColumn: Integer);
    function ClassHasPrivate(ANode: TJSClassNode; AStatic: Boolean): Boolean;
    function ClassHasPrivateNames(ANode: TJSClassNode): Boolean;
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
    procedure CompileIfBranch(ABranch: TJSNode);
    procedure CompileExportDeclaration(ANode: TJSExportDeclaration);
    procedure CollectLexicalDecls(ABody: TJSNodeList; ANames: TJSNameList);
    function BeginLexicalScope(ABody: TJSNodeList): Boolean;
    procedure EmitGlobalLexicalDecls(ABody: TJSNodeList);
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
    function TryCompileSlotUpdatePop(ANode: TJSNode): Boolean;
    procedure CompileCall(ANode: TJSCallExpression);
    function IsTailCallCandidate(ANode: TJSNode): Boolean;
    procedure CompileTailCall(ANode: TJSCallExpression);
    procedure CompileTailTaggedTemplate(ANode: TJSTaggedTemplateExpression);
    procedure CompileTailExpression(ANode: TJSNode);
    procedure CompileNew(ANode: TJSNewExpression);
    procedure CompileMemberGet(ANode: TJSMemberExpression);
    procedure CompileMemberBaseForComputed(ANode: TJSNode);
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
    procedure CompileTemplateObject(ATag: TJSTaggedTemplateExpression);
    procedure CollectTemplateSites(ANode: TJSNode; AList: TList);
    procedure CollectTemplateSiteList(ANodes: TJSNodeList; AList: TList);
    procedure PrepareTemplateSites(ABody: TJSNodeList);
    procedure ShareTemplateSites(ACompiler: TJSCompiler);
    procedure EmitTemplateDecls;
    function TemplateSiteName(ANode: TJSNode): UnicodeString;
    function ArgsHaveSpread(AArgs: TJSNodeList): Boolean;
    function NodeHasDynamicScope(ANode: TJSNode): Boolean;
    function ListHasDynamicScope(ANodes: TJSNodeList): Boolean;
    procedure NoteArgumentsUse;
    function SlotIndex(const AName: UnicodeString): Integer;
    function RawSlotIndex(const AName: UnicodeString): Integer;
    procedure AddSlotCandidate(const AName: UnicodeString; AFlags: Byte);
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
    procedure CompileTry(ANode: TJSTryStatement; ASynthetic: Boolean = False);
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
    procedure EmitIteratorThrowHandler(ATryStart, ATryEnd, ALoopDepth,
      AScopeDepth, ATryId: Integer; AIsAsync: Boolean;
      const AAsyncIteratorName: UnicodeString);
    procedure CompileForInLeft(ALeft: TJSNode);
    function MapBinaryOp(const AOp: UnicodeString): TJSOPCode;
    function MapCompoundOp(const AOp: UnicodeString): TJSOPCode;
  public
    constructor Create(AHeap: TJSHeap; const ASourceName: UnicodeString;
      AEnableLocalSlots: Boolean = True; AIsModule: Boolean = False;
      const AModuleReferrer: UnicodeString = '');
    destructor Destroy; override;
    procedure ImportPrivateMappings(ASources, ATargets, AKinds: TJSStringList);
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
    Kind: TPrivateKind;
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
  AEnableLocalSlots: Boolean; AIsModule: Boolean;
  const AModuleReferrer: UnicodeString);
begin
  inherited Create;
  FHeap := AHeap;
  FProto := nil;
  FArgumentsOwner := nil;
  FSlotNames := TJSNameList.Create;
  FEnableLocalSlots := AEnableLocalSlots;
  FIsModule := AIsModule;
  FNeedsLocalEnv := False;
  FLexEnvScopeStack := TList.Create;
  FSlotScopeStart := 0;
  FCompletionStoreSlot := False;
  FCompletionEmitted := False;
  FTrackCompletion := False;
  FStoreSlotPop := False;
  FSourceName := ASourceName;
  FModuleReferrer := AModuleReferrer;
  FInClassInitializer := False;
  FNextFunctionIsClassConstructor := False;
  FNextFunctionIsDerivedConstructor := False;
  FLoops := TList.Create;
  FFinallyStack := TList.Create;
  FFinallyTryIds := TList.Create;
  FCurrentFinallyErrorName := '';
  FLabelStack := TStringList.Create;
  FTempCounter := 0;
  FClassKeyCounter := 0;
  FPrivateNames := TList.Create;
  FPrivateBrand := '';
  FPrivatePrefix := '';
  FScopeDepth := 0;
  FIsEvalCode := False;
  FBodyVarEnvActive := False;
  FIsFunctionBody := False;
  FOuterDynamic := False;
  FTemplateSites := TList.Create;
  FOwnsTemplateSites := True;
  FAnnexBFuncs := TList.Create;
  FAnnexBShadowDepth := 0;
  FBindingScopes := TList.Create;
  FWithScopes := TList.Create;
  FGlobalObjectName := '';
  FStrictExprDepth := 0;
end;

destructor TJSCompiler.Destroy;
var
  I, J: Integer;
  ScopeNames: TJSNameList;
begin
  if FProto <> nil then
    FProto.Release;
  for I := 0 to FLoops.Count - 1 do
    TLoopContext(FLoops[I]).Free;
  FLoops.Free;
  FFinallyStack.Free;
  FFinallyTryIds.Free;
  FLabelStack.Free;
  for I := 0 to FPrivateNames.Count - 1 do
    TPrivateEntry(FPrivateNames[I]).Free;
  FPrivateNames.Free;
  for I := 0 to FSlotNames.Count - 1 do
    TJSNameEntry(FSlotNames[I]).Free;
  FSlotNames.Free;
  FLexEnvScopeStack.Free;
  if FOwnsTemplateSites then
  begin
    for I := 0 to FTemplateSites.Count - 1 do
      TTemplateSiteEntry(FTemplateSites[I]).Free;
    FTemplateSites.Free;
  end;
  for I := 0 to FAnnexBFuncs.Count - 1 do
    TAnnexBEntry(FAnnexBFuncs[I]).Free;
  FAnnexBFuncs.Free;
  for I := 0 to FBindingScopes.Count - 1 do
  begin
    ScopeNames := TJSNameList(FBindingScopes[I]);
    for J := 0 to ScopeNames.Count - 1 do
      TJSNameEntry(ScopeNames[J]).Free;
    ScopeNames.Free;
  end;
  FBindingScopes.Free;
  for I := 0 to FWithScopes.Count - 1 do
    TWithScopeEntry(FWithScopes[I]).Free;
  FWithScopes.Free;
  inherited Destroy;
end;

// Восстанавливает private-scope для debug expression из сохранённого
// прототипа кадра.
// EN: Restores private scope for debug expression from saved frame prototype.
// EN: Restores private scope for debug expression from saved frame prototype.
// EN: Restores private scope for debug expression from saved frame prototype.
procedure TJSCompiler.ImportPrivateMappings(ASources, ATargets,
  AKinds: TJSStringList);
var
  I: Integer;
  E: TPrivateEntry;
  K: UnicodeString;
begin
  for I := 0 to FPrivateNames.Count - 1 do
    TPrivateEntry(FPrivateNames[I]).Free;
  FPrivateNames.Clear;
  FPrivateBrand := '';
  FPrivatePrefix := '';
  if (ASources = nil) or (ATargets = nil) then
    Exit;
  for I := 0 to ASources.Count - 1 do
  begin
    E := TPrivateEntry.Create;
    E.Source := ASources.NameAt(I);
    E.Target := ATargets.NameAt(I);
    K := '';
    if (AKinds <> nil) and (I < AKinds.Count) then
      K := AKinds.NameAt(I);
    if K = 'm' then
      E.Kind := pkMethod
    else if K = 'a' then
      E.Kind := pkAccessor
    else
      E.Kind := pkField;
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
    case E.Kind of
      pkMethod: FProto.PrivateKinds.AddName('m');
      pkAccessor: FProto.PrivateKinds.AddName('a');
    else
      FProto.PrivateKinds.AddName('f');
    end;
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
  if AOp in [opDeclareVar, opDeclareBodyVar, opDeclareEvalVar, opDeclareLet,
    opDeclareConst, opPushLexScope, opPushVarEnv] then
    FNeedsLocalEnv := True;
  if FStrictExprDepth > 0 then
    case AOp of
      opLoadName: AOp := opLoadNameStrict;
      opStoreName: AOp := opStoreNameStrict;
      opGetRefValue: AOp := opGetRefValueStrict;
      opPutRefName: AOp := opPutRefNameStrict;
      opPutRefKeepOld: AOp := opPutRefKeepOldStrict;
      opPutSuperProp: AOp := opPutSuperPropStrict;
      opPutSuperPropDyn: AOp := opPutSuperPropDynStrict;
      opPutProp: AOp := opPutPropStrict;
      opPutPropDyn: AOp := opPutPropDynStrict;
      opDeleteProp: AOp := opDeletePropStrict;
      opDeletePropDyn: AOp := opDeletePropDynStrict;
      opPreIncName: AOp := opPreIncNameStrict;
      opPreDecName: AOp := opPreDecNameStrict;
      opPostIncName: AOp := opPostIncNameStrict;
      opPostDecName: AOp := opPostDecNameStrict;
      opCallEval: AOp := opCallEvalStrict;
      opCallSpread: AOp := opCallSpreadStrict;
    end;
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

// Устанавливает completion value в Normal(undefined) (UpdateEmpty с undefined).
// Внутри тел функций completion value не наблюдаем, поэтому операция
// полностью пропускается.
// EN: Sets the completion value to Normal(undefined) (UpdateEmpty with undefined).
// Inside function bodies completion is unobservable, so it is omitted.
procedure TJSCompiler.EmitCompletionUndefined;
begin
  if not FTrackCompletion then
    Exit;
  Emit(opLoadUndefined);
  Emit(opSetCompletion);
end;

// Проверяет инициализацию this, не включая SuperKeyPending (маркер
// opLoadThis+opPop используется только для computed super-reference).
// EN: Checks this initialization without setting SuperKeyPending (the
// opLoadThis+opPop marker is reserved for computed super references).
procedure TJSCompiler.EmitCheckThis;
begin
  Emit(opLoadThis);
  Emit(opLoadUndefined);
  Emit(opStrictEq);
  Emit(opPop);
end;

// Сохраняет текущий completion value в скрытую переменную (для finally).
// Возвращает имя переменной.
// EN: Saves the current completion value in a hidden variable (for finally).
// Returns the variable name.
function TJSCompiler.SaveCompletion: UnicodeString;
begin
  if not FTrackCompletion then
    Exit('');
  Inc(FTempCounter);
  Result := UnicodeString('$comp') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(Result));
  Emit(opLoadCompletion);
  Emit(opStoreName, AddName(Result));
  Emit(opPop);
end;

// Восстанавливает сохранённый completion value.
// EN: Restores a saved completion value.
procedure TJSCompiler.RestoreCompletion(const AName: UnicodeString);
begin
  if (not FTrackCompletion) or (AName = '') then
    Exit;
  Emit(opLoadName, AddName(AName));
  Emit(opSetCompletion);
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

function TJSCompiler.RawSlotIndex(const AName: UnicodeString): Integer;
var
  I: Integer;
begin
  for I := 0 to FSlotNames.Count - 1 do
    if FSlotNames.NameAt(I) = AName then
      Exit(I);
  Result := -1;
end;

function TJSCompiler.SlotIndex(const AName: UnicodeString): Integer;
var
  I: Integer;
  Scope: TJSNameList;
begin
  for I := FBindingScopes.Count - 1 downto FSlotScopeStart do
  begin
    Scope := TJSNameList(FBindingScopes[I]);
    if Scope.HasName(AName) then
      Exit(RawSlotIndex(AName));
  end;
  Result := -1;
end;

procedure TJSCompiler.AddSlotCandidate(const AName: UnicodeString;
  AFlags: Byte);
begin
  if (AName = '') or FSlotNames.HasName(AName) then
    Exit;
  FSlotNames.AddUnique(AName);
  FProto.AddSlotName(AName, FHeap.Names.InternName(AName), AFlags);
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
    nkFunction, nkClass, nkClassElement:
      Exit(True);
    nkWith, nkTry:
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
        if TJSVariableStatement(ANode).IsUsing then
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
    nkForIn:
      Result := Self.NodeAllowsLocalSlots(TJSForInStatement(ANode).Left) and
        Self.NodeAllowsLocalSlots(TJSForInStatement(ANode).Right) and
        Self.NodeAllowsLocalSlots(TJSForInStatement(ANode).Body);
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

// Открывает private-scope класса: source-имена `#x` получают скрытые
// lexical-переменные с runtime-ключами, а FPrivateBrand — скрытую переменную
// brand-ключа. Runtime-префикс выделяется на каждую оценку класса, поэтому
// разные вычисления одного class-expression имеют несовместимые brand.
// EN: Opens class private scope: source names `#x` get hidden lexical variables
// holding runtime keys, and FPrivateBrand is a hidden variable for the brand key.
// A runtime prefix is allocated per class evaluation, so different evaluations of
// the same class expression have incompatible brands.
procedure TJSCompiler.PushPrivateClass(ANode: TJSClassNode);
var
  I, J, PrivId, EntryIndex, BaseCount: Integer;
  E: TJSClassElement;
  Entry: TPrivateEntry;
  Kind: TPrivateKind;
  Found, HasOwn: Boolean;
begin
  BaseCount := FPrivateNames.Count;
  HasOwn := False;
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if (E.KeyExpr = nil) and (Length(E.KeyName) > 0) and
      (E.KeyName[1] = '#') then
    begin
      HasOwn := True;
      Break;
    end;
  end;
  if not HasOwn then
    Exit;
  PrivId := Integer(FHeap.NewPrivateId);
  FPrivatePrefix := UnicodeString('$pp') + UnicodeString(IntToStr(PrivId));
  FPrivateBrand := UnicodeString('$pb') + UnicodeString(IntToStr(PrivId));
  EntryIndex := 0;
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if (E.KeyExpr <> nil) or (Length(E.KeyName) = 0) or
      (E.KeyName[1] <> '#') then
      Continue;
    if E.ElementKind = cekField then
      Kind := pkField
    else if E.ElementKind in [cekGet, cekSet] then
      Kind := pkAccessor
    else
      Kind := pkMethod;
    Found := False;
    // Один private name на класс: getter/setter разделяют одну запись.
    // EN: One private name per class: getter/setter share one entry.
    for J := BaseCount to FPrivateNames.Count - 1 do
    begin
      Entry := TPrivateEntry(FPrivateNames[J]);
      if Entry.Source = E.KeyName then
      begin
        if Kind = pkAccessor then
          Entry.Kind := pkAccessor;
        Found := True;
        Break;
      end;
    end;
    if Found then
      Continue;
    Entry := TPrivateEntry.Create;
    Entry.Source := E.KeyName;
    Entry.Target := UnicodeString('$pv') + UnicodeString(IntToStr(PrivId)) +
      '_' + UnicodeString(IntToStr(EntryIndex));
    Entry.Kind := Kind;
    Inc(EntryIndex);
    FPrivateNames.Add(Pointer(Entry));
  end;
end;

procedure TJSCompiler.PopPrivateClass(ACount: Integer;
  const ASavedBrand, ASavedPrefix: UnicodeString);
var
  I: Integer;
begin
  for I := 0 to ACount - 1 do
  begin
    TPrivateEntry(FPrivateNames[FPrivateNames.Count - 1]).Free;
    FPrivateNames.Delete(FPrivateNames.Count - 1);
  end;
  FPrivateBrand := ASavedBrand;
  FPrivatePrefix := ASavedPrefix;
end;

// Дочерний compiler функции внутри класса наследует лексически видимые
// private-имена и brand; собственный класс добавит свои записи поверх.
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
    Dst.Kind := Src.Kind;
    ACompiler.FPrivateNames.Add(Pointer(Dst));
  end;
  ACompiler.FPrivateBrand := FPrivateBrand;
  ACompiler.FPrivatePrefix := FPrivatePrefix;
end;

// Разрешает `#name` через лексический private-scope; вне класса — ошибка.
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

// Вид private-элемента (field/method/accessor) для выбора корректной
// private-операции: field хранится в самом объекте, method/accessor — на
// prototype/классе и требуют brand-check.
// EN: Private element kind (field/method/accessor) selecting the correct
// private operation: fields live on the object, methods/accessors on the
// prototype/class and require a brand check.
function TJSCompiler.PrivateKind(const AName: UnicodeString;
  ALine, AColumn: Integer): TPrivateKind;
var
  I: Integer;
  E: TPrivateEntry;
begin
  for I := FPrivateNames.Count - 1 downto 0 do
  begin
    E := TPrivateEntry(FPrivateNames[I]);
    if E.Source = AName then
      Exit(E.Kind);
  end;
  raise EJSCompileError.Create('private name ' + AnsiString(AName) +
    ' is not defined', ALine, AColumn);
end;

procedure TJSCompiler.EmitPrivateGet(const AName: UnicodeString;
  ALine, AColumn: Integer);
begin
  case PrivateKind(AName, ALine, AColumn) of
    pkField:
      Emit(opPrivateFieldGet, AddName(PrivateTarget(AName, ALine, AColumn)));
    pkMethod:
      Emit(opPrivateMethodGet, AddName(PrivateTarget(AName, ALine, AColumn)));
    pkAccessor:
      Emit(opPrivateAccessorGet, AddName(PrivateTarget(AName, ALine, AColumn)));
  end;
end;

procedure TJSCompiler.EmitPrivatePut(const AName: UnicodeString;
  ALine, AColumn: Integer);
begin
  case PrivateKind(AName, ALine, AColumn) of
    pkField:
      Emit(opPrivateFieldPut, AddName(PrivateTarget(AName, ALine, AColumn)));
    pkMethod:
      Emit(opPrivateMethodPut, AddName(PrivateTarget(AName, ALine, AColumn)));
    pkAccessor:
      Emit(opPrivateAccessorPut, AddName(PrivateTarget(AName, ALine, AColumn)));
  end;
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

// Есть ли в классе собственные private-имена (для выделения hidden-scope).
// EN: Whether the class declares private names (needed to allocate hidden scope).
function TJSCompiler.ClassHasPrivateNames(ANode: TJSClassNode): Boolean;
var
  I: Integer;
  E: TJSClassElement;
begin
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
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
      if (Length(Name) > 0) and (Name[1] = '#') then
      begin
        if APrepared then
          Self.EmitPrivatePut(Name, ANode.Line, ANode.Column)
        else
        begin
          Self.CompileExpression(M.ObjectExpr);
          Emit(opSwap);
          Self.EmitPrivatePut(Name, ANode.Line, ANode.Column);
        end;
        Emit(opPop);
      end
      else if APrepared then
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
  FFinallyTryIds.Add(Pointer(PtrInt(TryId)));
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
      NormalCloseStart, HandlerStart, '', FScopeDepth, TryId, FLoops.Count));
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
    begin
      FFinallyStack.Delete(FFinallyStack.Count - 1);
      if FFinallyTryIds.Count > 0 then
        FFinallyTryIds.Delete(FFinallyTryIds.Count - 1);
    end
    else
    begin
      I := FFinallyStack.IndexOf(Pointer(CloseNode));
      if I >= 0 then
      begin
        FFinallyStack.Delete(I);
        if (I < FFinallyTryIds.Count) then
          FFinallyTryIds.Delete(I);
      end;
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

// --- Контекст вложенных лексических bindings и with-объектов ---
// Нужен для вызова identifier через Object Environment Record: this должен
// быть with-объектом, если имя разрешается именно через него, а не через
// внутренний lexical/var binding.
// EN: Nested lexical-binding/with-object context. Needed for identifier calls
// through an Object Environment Record: this must be the with object when the
// name resolves through it, not through an inner lexical/var binding.
procedure TJSCompiler.PushBindingScope(ANames: TJSNameList);
var
  Scope: TJSNameList;
  I: Integer;
begin
  Scope := TJSNameList.Create;
  if ANames <> nil then
    for I := 0 to ANames.Count - 1 do
      Scope.AddUnique(ANames.NameAt(I));
  FBindingScopes.Add(Pointer(Scope));
end;

procedure TJSCompiler.PushBindingScopeBody(ABody: TJSNodeList;
  AIncludeFunctions: Boolean);
var
  Scope: TJSNameList;
  I: Integer;
  Fn: TJSFunctionNode;
begin
  Scope := TJSNameList.Create;
  if ABody <> nil then
    Self.CollectLexicalDecls(ABody, Scope);
  if AIncludeFunctions and (ABody <> nil) then
    for I := 0 to ABody.Count - 1 do
    begin
      Fn := Self.UnwrapLabelledFunction(ABody.NodeAt(I));
      if Fn <> nil then
        Scope.AddUnique(Fn.Name);
    end;
  FBindingScopes.Add(Pointer(Scope));
end;

procedure TJSCompiler.PushBindingScopeName(const AName: UnicodeString);
var
  Scope: TJSNameList;
begin
  Scope := TJSNameList.Create;
  if AName <> '' then
    Scope.AddUnique(AName);
  FBindingScopes.Add(Pointer(Scope));
end;

procedure TJSCompiler.PushBindingScopeDecl(ADecl: TJSVariableStatement);
var
  Scope: TJSNameList;
  I: Integer;
  D: TJSVariableDeclarator;
begin
  Scope := TJSNameList.Create;
  if ADecl <> nil then
    for I := 0 to ADecl.Declarations.Count - 1 do
    begin
      D := TJSVariableDeclarator(ADecl.Declarations.NodeAt(I));
      if D.Target <> nil then
        CollectPatternNames(D.Target, Scope, False)
      else
        Scope.AddUnique(D.Name);
    end;
  FBindingScopes.Add(Pointer(Scope));
end;

procedure TJSCompiler.PopBindingScope;
var
  Scope: TJSNameList;
  I: Integer;
begin
  if FBindingScopes.Count = 0 then
    Exit;
  Scope := TJSNameList(FBindingScopes[FBindingScopes.Count - 1]);
  FBindingScopes.Delete(FBindingScopes.Count - 1);
  for I := 0 to Scope.Count - 1 do
    TJSNameEntry(Scope[I]).Free;
  Scope.Free;
end;

function TJSCompiler.NameBoundSince(AMark: Integer;
  const AName: UnicodeString): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := AMark to FBindingScopes.Count - 1 do
    if TJSNameList(FBindingScopes[I]).HasName(AName) then
      Exit(True);
end;

procedure TJSCompiler.PushWithScope(const AHiddenName,
  AGlobalHiddenName: UnicodeString);
var
  E: TWithScopeEntry;
begin
  E := TWithScopeEntry.Create;
  E.HiddenName := AHiddenName;
  E.GlobalHiddenName := AGlobalHiddenName;
  E.BindingMark := FBindingScopes.Count;
  FWithScopes.Add(Pointer(E));
end;

procedure TJSCompiler.PopWithScope;
begin
  if FWithScopes.Count = 0 then
    Exit;
  TWithScopeEntry(FWithScopes[FWithScopes.Count - 1]).Free;
  FWithScopes.Delete(FWithScopes.Count - 1);
end;

procedure TJSCompiler.CopyContextTo(ACompiler: TJSCompiler);
var
  I, J: Integer;
  SrcScope, DstScope: TJSNameList;
  SrcWith, DstWith: TWithScopeEntry;
begin
  for I := 0 to FBindingScopes.Count - 1 do
  begin
    SrcScope := TJSNameList(FBindingScopes[I]);
    DstScope := TJSNameList.Create;
    for J := 0 to SrcScope.Count - 1 do
      DstScope.AddUnique(SrcScope.NameAt(J));
    ACompiler.FBindingScopes.Add(Pointer(DstScope));
  end;
  for I := 0 to FWithScopes.Count - 1 do
  begin
    SrcWith := TWithScopeEntry(FWithScopes[I]);
    DstWith := TWithScopeEntry.Create;
    DstWith.HiddenName := SrcWith.HiddenName;
    DstWith.GlobalHiddenName := SrcWith.GlobalHiddenName;
    DstWith.BindingMark := SrcWith.BindingMark;
    ACompiler.FWithScopes.Add(Pointer(DstWith));
  end;
  ACompiler.FGlobalObjectName := FGlobalObjectName;
  ACompiler.FSlotScopeStart := ACompiler.FBindingScopes.Count;
end;

// Формирует пару [this, callee] для identifier-call. Без with это
// [undefined, значение имени]. Внутри with (снизу вверх по вложенным
// object-окружениям) HasBinding/GetBindingValue выполняются один раз в
// соответствии со спецификацией: HasProperty, Symbol.unscopables и повторный
// HasProperty перед Get; это даёт корректный base (with-объект) как this без
// лишних трапов proxy. Если ни один with не разрешил имя, выполняется
// обычное разрешение во внешнем окружении.
// EN: Produces [this, callee] for an identifier call. Without with this is
// [undefined, value]. Inside with the object-environment HasBinding /
// GetBindingValue sequence is emitted once per spec (HasProperty, unscopables,
// then HasProperty before Get), yielding the with object as this without extra
// proxy traps. If no with resolves the name, normal outer resolution runs.
procedure TJSCompiler.EmitIdentifierCallCallee(const AName: UnicodeString);
var
  I, Slot, JEnd, JTypeObj, JTypeOk, JHasNot, JNull, JNotObj, JIsObj,
    JNotFunc, JBlocked, JFoundAfterBlocked, JMissing, JScopeEnd,
    JGlobalMissing: Integer;
  E: TWithScopeEntry;
  NextJumps, EndJumps: TList;
  GH: UnicodeString;

  procedure LoadValue;
  begin
    Slot := Self.SlotIndex(AName);
    if Slot >= 0 then
      Self.Emit(opLoadSlot, Slot)
    else
      Self.Emit(opLoadName, Self.AddName(AName));
  end;

  procedure EmitReferenceErrorThrow;
  begin
    if GH <> '' then
    begin
      // Берём intrinsic ReferenceError с глобального объекта, минуя with и
      // возможное лексическое затенение имени ReferenceError.
      // EN: Fetch intrinsic ReferenceError from the global object, bypassing
      // with and any lexical shadowing of the ReferenceError name.
      Self.Emit(opLoadName, Self.AddName(GH));
      Self.Emit(opLoadConst, Self.AddValue(FHeap.NewString('ReferenceError')));
      Self.Emit(opGetPropDyn);
    end
    else
      Self.Emit(opLoadName, Self.AddName('ReferenceError'));
    Self.Emit(opLoadConst, Self.AddValue(FHeap.NewString(
      'binding deleted from object environment')));
    Self.Emit(opConstruct, 1);
    Self.Emit(opThrow);
  end;

begin
  if AName = 'arguments' then
    Self.NoteArgumentsUse;
  if (Length(AName) > 0) and (AName[1] = '#') then
    raise EJSCompileError.Create('unexpected private name', 0, 0);

  if FWithScopes.Count = 0 then
  begin
    Emit(opLoadUndefined);
    LoadValue;
    Exit;
  end;

  // Скрытая ссылка на глобальный объект хранится также внутри каждого
  // with-окружения, чтобы её чтение не вызывало HasBinding на with-proxy.
  // EN: The hidden global object reference is also kept inside each with
  // environment so reading it does not invoke HasBinding on the with proxy.
  GH := TWithScopeEntry(FWithScopes[FWithScopes.Count - 1]).GlobalHiddenName;
  if GH = '' then
    GH := FGlobalObjectName;

  // Внутренний declarative binding внутри самого with-окружения разрешается
  // раньше with-объекта и не вызывает proxy has-трап.
  // EN: An inner declarative binding inside the with environment resolves
  // before the with object and does not trigger the proxy has trap.
  if Self.NameBoundSince(
    TWithScopeEntry(FWithScopes[FWithScopes.Count - 1]).BindingMark, AName) then
  begin
    Emit(opLoadUndefined);
    LoadValue;
    Exit;
  end;

  NextJumps := TList.Create;
  EndJumps := TList.Create;
  try
    for I := FWithScopes.Count - 1 downto 0 do
    begin
      E := TWithScopeEntry(FWithScopes[I]);
      // Binding между этим и уже проверенными внутренними with находится
      // снаружи внутренних with, но внутри этого; дальше проверять внешние
      // with не нужно (разрешение уйдёт в declarative binding).
      // EN: A binding between this and already-probed inner withs lies
      // outside the inner withs but inside this one; outer withs cannot win.
      if (I < FWithScopes.Count - 1) and
        Self.NameBoundSince(E.BindingMark, AName) then
        Break;

      // with-объект должен быть Object (object или function); для примитивов
      // opPushScope создаёт пустой объект, поэтому HasBinding там ложно.
      // EN: The with object must be an Object (object or function); for
      // primitives opPushScope creates an empty object, so HasBinding is false.
      Emit(opLoadName, AddName(E.HiddenName));
      Emit(opTypeOf);
      Emit(opLoadConst, AddValue(FHeap.NewString('object')));
      Emit(opStrictEq);
      JTypeObj := Self.EmitJump(opJumpIfFalse);
      JTypeOk := Self.EmitJump(opJump);
      Patch(JTypeObj, Here);
      Emit(opLoadName, AddName(E.HiddenName));
      Emit(opTypeOf);
      Emit(opLoadConst, AddValue(FHeap.NewString('function')));
      Emit(opStrictEq);
      JHasNot := Self.EmitJump(opJumpIfFalse);
      Self.AddPatch(NextJumps, JHasNot);
      Patch(JTypeOk, Here);

      // HasBinding, шаг 2: HasProperty(bindingObject, N).
      // EN: HasBinding step 2: HasProperty(bindingObject, N).
      Emit(opLoadConst, AddValue(FHeap.NewString(AName)));
      Emit(opLoadName, AddName(E.HiddenName));
      Emit(opIn);
      JHasNot := Self.EmitJump(opJumpIfFalse);
      Self.AddPatch(NextJumps, JHasNot);

      // HasBinding, шаг 5: Get(bindingObject, %Symbol.unscopables%).
      // EN: HasBinding step 5: Get(bindingObject, %Symbol.unscopables%).
      if FHeap.SymbolUnscopables <> nil then
      begin
        Emit(opLoadName, AddName(E.HiddenName));
        Emit(opLoadConst, AddValue(FHeap.SymbolUnscopables));
        Emit(opGetPropDyn);

        // Если unscopables — Object (не null), проверить
        // ToBoolean(unscopables[N]).
        // EN: If unscopables is an Object (not null), test
        // ToBoolean(unscopables[N]).
        Emit(opDup);
        Emit(opLoadNull);
        Emit(opStrictEq);
        JNull := Self.EmitJump(opJumpIfTrue);
        Emit(opDup);
        Emit(opTypeOf);
        Emit(opLoadConst, AddValue(FHeap.NewString('object')));
        Emit(opStrictEq);
        JNotObj := Self.EmitJump(opJumpIfFalse);
        JIsObj := Self.EmitJump(opJump);
        Patch(JNotObj, Here);
        Emit(opDup);
        Emit(opTypeOf);
        Emit(opLoadConst, AddValue(FHeap.NewString('function')));
        Emit(opStrictEq);
        JNotFunc := Self.EmitJump(opJumpIfFalse);
        Patch(JIsObj, Here);
        Emit(opLoadConst, AddValue(FHeap.NewString(AName)));
        Emit(opGetPropDyn);
        JBlocked := Self.EmitJump(opJumpIfTrue);
        Self.AddPatch(NextJumps, JBlocked);
        JFoundAfterBlocked := Self.EmitJump(opJump);
        Self.Patch(JNull, Here);
        Patch(JNotFunc, Here);
        Emit(opPop);
        Patch(JFoundAfterBlocked, Here);
      end;

      // GetBindingValue, шаг 2: HasProperty(bindingObject, N).
      // EN: GetBindingValue step 2: HasProperty(bindingObject, N).
      Emit(opLoadConst, AddValue(FHeap.NewString(AName)));
      Emit(opLoadName, AddName(E.HiddenName));
      Emit(opIn);
      JMissing := Self.EmitJump(opJumpIfFalse);

      // GetBindingValue, шаг 4: Get(bindingObject, N); this = bindingObject.
      // EN: GetBindingValue step 4: Get(bindingObject, N); this = bindingObject.
      Emit(opLoadName, AddName(E.HiddenName));
      Emit(opLoadConst, AddValue(FHeap.NewString(AName)));
      Emit(opGetPropDyn);
      Emit(opLoadName, AddName(E.HiddenName));
      Emit(opSwap);
      JEnd := Self.EmitJump(opJump);
      Self.AddPatch(EndJumps, JEnd);

      // GetBindingValue, шаг 3: свойство исчезло между HasProperty и Get.
      // EN: GetBindingValue step 3: property vanished between HasProperty and Get.
      Patch(JMissing, Here);
      if FProto.IsStrict then
        EmitReferenceErrorThrow
      else
      begin
        Emit(opLoadUndefined);
        Emit(opLoadName, AddName(E.HiddenName));
        Emit(opSwap);
        JEnd := Self.EmitJump(opJump);
        Self.AddPatch(EndJumps, JEnd);
      end;

      // Все not-found ветви этого with переходят к следующему with/fallback.
      // EN: All not-found branches of this with continue to the next with/fallback.
      Self.PatchAll(NextJumps, Here);
      NextJumps.Clear;
    end;

    // Fallback: ни один with не дал binding.
    // EN: Fallback: no with provided a binding.
    if Self.NameBoundSince(0, AName) then
    begin
      Emit(opLoadUndefined);
      LoadValue;
      JScopeEnd := Self.EmitJump(opJump);
      Self.AddPatch(EndJumps, JScopeEnd);
    end
    else if GH <> '' then
    begin
      // Без явного compile-time binding глобальное свойство объекта можно
      // прочитать через скрытую ссылку на глобальный объект без повторного
      // HasBinding на with-proxy.
      // EN: Without an explicit compile-time binding, a global object property
      // can be read through the hidden global object reference without
      // repeating HasBinding on the with proxy.
      Emit(opLoadConst, AddValue(FHeap.NewString(AName)));
      Emit(opLoadName, AddName(GH));
      Emit(opIn);
      JGlobalMissing := Self.EmitJump(opJumpIfFalse);
      Emit(opLoadName, AddName(GH));
      Emit(opLoadConst, AddValue(FHeap.NewString(AName)));
      Emit(opGetPropDyn);
      Emit(opLoadUndefined);
      Emit(opSwap);
      JScopeEnd := Self.EmitJump(opJump);
      Self.AddPatch(EndJumps, JScopeEnd);
      Patch(JGlobalMissing, Here);
      Emit(opLoadUndefined);
      LoadValue;
      JScopeEnd := Self.EmitJump(opJump);
      Self.AddPatch(EndJumps, JScopeEnd);
    end
    else
    begin
      Emit(opLoadUndefined);
      LoadValue;
      JScopeEnd := Self.EmitJump(opJump);
      Self.AddPatch(EndJumps, JScopeEnd);
    end;

    Self.PatchAll(EndJumps, Here);
  finally
    NextJumps.Free;
    EndJumps.Free;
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
// Собирает только var-объявления (без function declarations) по всему телу,
// не входя в тела вложенных функций.
// EN: Collects only var declarations (no function declarations) across the
// body without entering nested function bodies.
procedure TJSCompiler.CollectVarNames(ANode: TJSNode; ANames: TJSNameList);
var
  I: Integer;
  N: TJSNode;
  D: TJSVariableDeclarator;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkVarStatement:
      if TJSVariableStatement(ANode).DeclarationKind = dkVar then
        for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
        begin
          D := TJSVariableDeclarator(
            TJSVariableStatement(ANode).Declarations.NodeAt(I));
          if D.Target <> nil then
            CollectPatternNames(D.Target, ANames, False)
          else
            ANames.AddUnique(D.Name);
        end;
    nkFunction:
      ;
    nkBlock:
      for I := 0 to TJSBlockStatement(ANode).Body.Count - 1 do
        Self.CollectVarNames(TJSBlockStatement(ANode).Body.NodeAt(I),
          ANames);
    nkIf:
      begin
        Self.CollectVarNames(TJSIfStatement(ANode).Consequent, ANames);
        Self.CollectVarNames(TJSIfStatement(ANode).Alternate, ANames);
      end;
    nkDoWhile:
      Self.CollectVarNames(TJSDoWhileStatement(ANode).Body, ANames);
    nkWhile:
      Self.CollectVarNames(TJSWhileStatement(ANode).Body, ANames);
    nkFor:
      begin
        N := TJSForStatement(ANode).Init;
        if (N <> nil) and (N.Kind = nkVarStatement) and
          (TJSVariableStatement(N).DeclarationKind = dkVar) then
          Self.CollectVarNames(N, ANames);
        Self.CollectVarNames(TJSForStatement(ANode).Body, ANames);
      end;
    nkForIn:
      begin
        N := TJSForInStatement(ANode).Left;
        if (N <> nil) and (N.Kind = nkVarStatement) and
          (TJSVariableStatement(N).DeclarationKind = dkVar) then
          Self.CollectVarNames(N, ANames);
        Self.CollectVarNames(TJSForInStatement(ANode).Body, ANames);
      end;
    nkWith:
      Self.CollectVarNames(TJSWithStatement(ANode).Body, ANames);
    nkSwitch:
      for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
        Self.CollectVarNames(TJSSwitchStatement(ANode).Cases.NodeAt(I),
          ANames);
    nkSwitchCase:
      for I := 0 to TJSSwitchCase(ANode).Statements.Count - 1 do
        Self.CollectVarNames(
          TJSSwitchCase(ANode).Statements.NodeAt(I), ANames);
    nkTry:
      begin
        Self.CollectVarNames(TJSTryStatement(ANode).Block, ANames);
        Self.CollectVarNames(TJSTryStatement(ANode).CatchBlock, ANames);
        Self.CollectVarNames(TJSTryStatement(ANode).FinallyBlock, ANames);
      end;
    nkLabeled:
      Self.CollectVarNames(TJSLabeledStatement(ANode).Body, ANames);
    nkExportNamed, nkExportDefault:
      if TJSExportDeclaration(ANode).Declaration <> nil then
        Self.CollectVarNames(TJSExportDeclaration(ANode).Declaration,
          ANames);
  end;
end;

// Возвращает FunctionDeclaration, обёрнутый (произвольным числом) меток.
// EN: Returns the FunctionDeclaration wrapped by any number of labels.
function TJSCompiler.UnwrapLabelledFunction(ANode: TJSNode): TJSFunctionNode;
var
  N: TJSNode;
begin
  N := ANode;
  while (N <> nil) and (N.Kind = nkLabeled) do
    N := TJSLabeledStatement(N).Body;
  if (N <> nil) and (N.Kind = nkFunction) and
    TJSFunctionNode(N).IsDeclaration then
    Result := TJSFunctionNode(N)
  else
    Result := nil;
end;

function TJSCompiler.CloneNameList(AList: TJSNameList): TJSNameList;
var
  I: Integer;
begin
  Result := TJSNameList.Create;
  if AList = nil then
    Exit;
  for I := 0 to AList.Count - 1 do
    Result.AddUnique(AList.NameAt(I));
end;

// Аннотирует Annex B B.3.3 block-level FunctionDeclaration: только
// sloppy plain-функции без early-error конфликтов с лексическими
// объявлениями/параметрами получают var-binding и delayed copy.
// EN: Annotates Annex B B.3.3 block-level FunctionDeclarations: only sloppy
// plain functions without early-error conflicts with lexical declarations or
// parameters get a var binding and a delayed copy.
procedure TJSCompiler.AddAnnexBCandidate(AFn: TJSFunctionNode;
  AEnclosing: TJSNameList; AParamNames: TJSNameList);
var
  E: TAnnexBEntry;
begin
  if (AFn = nil) or (AFn.Name = '') then
    Exit;
  if FProto.IsStrict or FIsModule then
    Exit;
  if AFn.IsGenerator or AFn.IsAsync then
    Exit;
  if (AParamNames <> nil) and AParamNames.HasName(AFn.Name) then
    Exit;
  if (AEnclosing <> nil) and AEnclosing.HasName(AFn.Name) then
    Exit;
  E := TAnnexBEntry.Create;
  E.Node := AFn;
  E.Name := AFn.Name;
  FAnnexBFuncs.Add(Pointer(E));
end;

procedure TJSCompiler.AnalyzeAnnexBList(ABody: TJSNodeList;
  AEnclosing: TJSNameList; AIsTopLevel: Boolean; AParamNames: TJSNameList);
var
  I: Integer;
  N: TJSNode;
  Fn: TJSFunctionNode;
  Combined, ChildEnclosing: TJSNameList;
begin
  if ABody = nil then
    Exit;
  Combined := Self.CloneNameList(AEnclosing);
  try
    // Лексические декларации этого списка конфликтуют с заменой
    // FunctionDeclaration на var.
    // EN: Lexical declarations of this list conflict with replacing a
    // FunctionDeclaration by var.
    Self.CollectLexicalDecls(ABody, Combined);
    // Для вложенных блоков lexical-именами являются и FunctionDeclaration
    // этого блока (кроме top-level body, где функции var-scoped).
    // EN: For nested blocks, this block's FunctionDeclarations are lexical
    // names too (except the top-level body, where functions are var-scoped).
    ChildEnclosing := Self.CloneNameList(Combined);
    try
      if not AIsTopLevel then
        for I := 0 to ABody.Count - 1 do
        begin
          Fn := Self.UnwrapLabelledFunction(ABody.NodeAt(I));
          if Fn <> nil then
            ChildEnclosing.AddUnique(Fn.Name);
        end;
      for I := 0 to ABody.Count - 1 do
      begin
        N := ABody.NodeAt(I);
        Fn := Self.UnwrapLabelledFunction(N);
        if Fn <> nil then
        begin
          if not AIsTopLevel then
            Self.AddAnnexBCandidate(Fn, Combined, AParamNames);
          Continue;
        end;
        Self.AnalyzeAnnexBStatement(N, ChildEnclosing, AParamNames);
      end;
    finally
      for I := 0 to ChildEnclosing.Count - 1 do
        TJSNameEntry(ChildEnclosing[I]).Free;
      ChildEnclosing.Free;
    end;
  finally
    for I := 0 to Combined.Count - 1 do
      TJSNameEntry(Combined[I]).Free;
    Combined.Free;
  end;
end;

procedure TJSCompiler.AnalyzeAnnexBStatement(ANode: TJSNode;
  AEnclosing: TJSNameList; AParamNames: TJSNameList);
var
  I: Integer;
  Fn: TJSFunctionNode;
  ScopeNames: TJSNameList;
  TempNodes: TJSNodeList;
  N: TJSNode;
  CaseNode: TJSSwitchCase;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkBlock:
      Self.AnalyzeAnnexBList(TJSBlockStatement(ANode).Body, AEnclosing,
        False, AParamNames);
    nkFunction:
      if TJSFunctionNode(ANode).IsDeclaration then
        Self.AddAnnexBCandidate(TJSFunctionNode(ANode), AEnclosing,
          AParamNames);
    nkLabeled:
      begin
        Fn := Self.UnwrapLabelledFunction(ANode);
        if Fn <> nil then
          Self.AddAnnexBCandidate(Fn, AEnclosing, AParamNames)
        else
          Self.AnalyzeAnnexBStatement(TJSLabeledStatement(ANode).Body,
            AEnclosing, AParamNames);
      end;
    nkIf:
      begin
        Self.AnalyzeAnnexBStatement(TJSIfStatement(ANode).Consequent,
          AEnclosing, AParamNames);
        Self.AnalyzeAnnexBStatement(TJSIfStatement(ANode).Alternate,
          AEnclosing, AParamNames);
      end;
    nkWhile:
      Self.AnalyzeAnnexBStatement(TJSWhileStatement(ANode).Body, AEnclosing,
        AParamNames);
    nkDoWhile:
      Self.AnalyzeAnnexBStatement(TJSDoWhileStatement(ANode).Body,
        AEnclosing, AParamNames);
    nkFor:
      begin
        ScopeNames := Self.CloneNameList(AEnclosing);
        try
          N := TJSForStatement(ANode).Init;
          if (N <> nil) and (N.Kind = nkVarStatement) and
            (TJSVariableStatement(N).DeclarationKind in [dkLet, dkConst]) then
          begin
            TempNodes := TJSNodeList.Create;
            try
              TempNodes.AddNode(N);
              Self.CollectLexicalDecls(TempNodes, ScopeNames);
            finally
              TempNodes.Free;
            end;
          end;
          Self.AnalyzeAnnexBStatement(TJSForStatement(ANode).Body,
            ScopeNames, AParamNames);
        finally
          for I := 0 to ScopeNames.Count - 1 do
            TJSNameEntry(ScopeNames[I]).Free;
          ScopeNames.Free;
        end;
      end;
    nkForIn:
      begin
        ScopeNames := Self.CloneNameList(AEnclosing);
        try
          N := TJSForInStatement(ANode).Left;
          if (N <> nil) and (N.Kind = nkVarStatement) and
            (TJSVariableStatement(N).DeclarationKind in [dkLet, dkConst]) then
          begin
            TempNodes := TJSNodeList.Create;
            try
              TempNodes.AddNode(N);
              Self.CollectLexicalDecls(TempNodes, ScopeNames);
            finally
              TempNodes.Free;
            end;
          end;
          Self.AnalyzeAnnexBStatement(TJSForInStatement(ANode).Body,
            ScopeNames, AParamNames);
        finally
          for I := 0 to ScopeNames.Count - 1 do
            TJSNameEntry(ScopeNames[I]).Free;
          ScopeNames.Free;
        end;
      end;
    nkWith:
      Self.AnalyzeAnnexBStatement(TJSWithStatement(ANode).Body, AEnclosing,
        AParamNames);
    nkSwitch:
      begin
        ScopeNames := Self.CloneNameList(AEnclosing);
        try
          for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
          begin
            CaseNode := TJSSwitchCase(
              TJSSwitchStatement(ANode).Cases.NodeAt(I));
            Self.CollectLexicalDecls(CaseNode.Statements, ScopeNames);
          end;
          for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
          begin
            CaseNode := TJSSwitchCase(
              TJSSwitchStatement(ANode).Cases.NodeAt(I));
            Self.AnalyzeAnnexBList(CaseNode.Statements, ScopeNames, False,
              AParamNames);
          end;
        finally
          for I := 0 to ScopeNames.Count - 1 do
            TJSNameEntry(ScopeNames[I]).Free;
          ScopeNames.Free;
        end;
      end;
    nkTry:
      begin
        Self.AnalyzeAnnexBStatement(TJSTryStatement(ANode).Block, AEnclosing,
          AParamNames);
        ScopeNames := Self.CloneNameList(AEnclosing);
        try
          if TJSTryStatement(ANode).CatchTarget <> nil then
            CollectPatternNames(TJSTryStatement(ANode).CatchTarget,
              ScopeNames, False);
          Self.AnalyzeAnnexBStatement(TJSTryStatement(ANode).CatchBlock,
            ScopeNames, AParamNames);
        finally
          for I := 0 to ScopeNames.Count - 1 do
            TJSNameEntry(ScopeNames[I]).Free;
          ScopeNames.Free;
        end;
        Self.AnalyzeAnnexBStatement(TJSTryStatement(ANode).FinallyBlock,
          AEnclosing, AParamNames);
      end;
    nkExportNamed, nkExportDefault:
      if TJSExportDeclaration(ANode).Declaration <> nil then
        Self.AnalyzeAnnexBStatement(TJSExportDeclaration(ANode).Declaration,
          AEnclosing, AParamNames);
    nkVariableDeclarator, nkClass, nkExpressionStatement, nkReturn, nkThrow,
    nkSwitchCase:
      ;
  end;
end;

procedure TJSCompiler.AnalyzeAnnexB(ABody: TJSNodeList;
  AParamNames: TJSNameList);
var
  Empty: TJSNameList;
  I: Integer;
begin
  Empty := TJSNameList.Create;
  try
    Self.AnalyzeAnnexBList(ABody, Empty, True, AParamNames);
  finally
    for I := 0 to Empty.Count - 1 do
      TJSNameEntry(Empty[I]).Free;
    Empty.Free;
  end;
end;

function TJSCompiler.FindAnnexBEntry(ANode: TJSNode): TAnnexBEntry;
var
  I: Integer;
  E: TAnnexBEntry;
begin
  for I := 0 to FAnnexBFuncs.Count - 1 do
  begin
    E := TAnnexBEntry(FAnnexBFuncs[I]);
    if E.Node = ANode then
      Exit(E);
  end;
  Result := nil;
end;

// Строит intrinsic ReferenceError с глобального объекта (минуя with и
// затенение имени ReferenceError) и бросает его.
// EN: Builds the intrinsic ReferenceError from the global object (bypassing
// with and shadowing of the ReferenceError name) and throws it.
procedure TJSCompiler.EmitThrowReferenceError(const AMessage: UnicodeString);
var
  GH: UnicodeString;
begin
  GH := FGlobalObjectName;
  if FWithScopes.Count > 0 then
  begin
    GH := TWithScopeEntry(FWithScopes[FWithScopes.Count - 1]).GlobalHiddenName;
    if GH = '' then
      GH := FGlobalObjectName;
  end;
  if GH <> '' then
  begin
    Emit(opLoadName, AddName(GH));
    Emit(opLoadConst, AddValue(FHeap.NewString('ReferenceError')));
    Emit(opGetPropDyn);
  end
  else
    Emit(opLoadName, AddName('ReferenceError'));
  Emit(opLoadConst, AddValue(FHeap.NewString(AMessage)));
  Emit(opConstruct, 1);
  Emit(opThrow);
end;

// Annex B B.3.1: sloppy CallExpression в позиции assignment/update target
// вызывается для эффекта, затем бросается runtime ReferenceError; RHS,
// ключ и ToPropertyKey/valueOf не вычисляются.
// EN: Annex B B.3.1: a sloppy CallExpression assignment/update target is
// invoked for effect, then a runtime ReferenceError is thrown; RHS, key, and
// ToPropertyKey/valueOf are not evaluated.
procedure TJSCompiler.EmitInvalidCallAssignmentTarget(ANode: TJSNode);
begin
  Self.CompileExpression(ANode);
  Emit(opPop);
  Self.EmitThrowReferenceError('invalid assignment target');
end;

// В eval-коде var-bindings удаляемы (delete q): на входе в блок binding
// пересоздаётся через opDeclareEvalVar; запись copy адресуется прямо в
// VariableEnvironment (opPutVarEnvName), не обходя with/object env.
// EN: In eval code var bindings are deletable (delete q): on block entry the
// binding is recreated through opDeclareEvalVar; the copy writes directly to
// the VariableEnvironment via opPutVarEnvName, bypassing with/object envs.
procedure TJSCompiler.EmitAnnexBRefreshNode(ANode: TJSNode);
var
  Fn: TJSFunctionNode;
  E: TAnnexBEntry;
begin
  if (not FIsEvalCode) or (FAnnexBShadowDepth > 0) then
    Exit;
  Fn := Self.UnwrapLabelledFunction(ANode);
  if Fn = nil then
    Exit;
  E := Self.FindAnnexBEntry(Fn);
  if E = nil then
    Exit;
  Emit(opDeclareEvalVar, AddName(E.Name));
end;

procedure TJSCompiler.EmitAnnexBRefreshList(ABody: TJSNodeList);
var
  I: Integer;
begin
  if (not FIsEvalCode) or (FAnnexBShadowDepth > 0) or (ABody = nil) then
    Exit;
  for I := 0 to ABody.Count - 1 do
    Self.EmitAnnexBRefreshNode(ABody.NodeAt(I));
end;

// В точке вычисления block-level FunctionDeclaration копирует значение
// block lexical binding в VariableEnvironment (Annex B B.3.3.1/2/3).
// EN: At evaluation of a block-level FunctionDeclaration, copies the block
// lexical binding value into the VariableEnvironment (Annex B B.3.3.1/2/3).
procedure TJSCompiler.EmitAnnexBCopy(ANode: TJSNode);
var
  E: TAnnexBEntry;
begin
  E := Self.FindAnnexBEntry(ANode);
  if E = nil then
    Exit;
  Emit(opLoadName, AddName(E.Name));
  Emit(opPutVarEnvName, AddName(E.Name));
  Emit(opPop);
end;

// Пролог hoisting: сначала объявляет все var (undefined), затем создаёт и
// сохраняет function declarations; порядок соответствует ES5.
// EN: Hoisting prologue: first declares all vars (undefined), then creates and stores function
// EN: declarations; order follows ES5.
procedure TJSCompiler.EmitVarDeclarations(ABody: TJSNodeList);
var
  Names: TJSNameList;
  Funcs: TList;
  I: Integer;
  Fn: TJSFunctionNode;
begin
  Names := TJSNameList.Create;
  Funcs := TList.Create;
  try
    for I := 0 to ABody.Count - 1 do
      Self.CollectVarNames(ABody.NodeAt(I), Names);
    if not FIsModule then
    begin
      Self.CollectTopLevelFunctions(ABody, Funcs);
      for I := 0 to Funcs.Count - 1 do
      begin
        Fn := TJSFunctionNode(Funcs[I]);
        Names.AddUnique(Fn.Name);
      end;
    end;
    for I := 0 to FAnnexBFuncs.Count - 1 do
      Names.AddUnique(TAnnexBEntry(FAnnexBFuncs[I]).Name);
    for I := 0 to Names.Count - 1 do
    begin
      if FProto.UseLocalSlots and (RawSlotIndex(Names.NameAt(I)) >= 0) then
        Continue;
      if FIsEvalCode then
        Emit(opDeclareEvalVar, AddName(Names.NameAt(I)))
      else if FBodyVarEnvActive then
        Emit(opDeclareBodyVar, AddName(Names.NameAt(I)))
      else
        Emit(opDeclareVar, AddName(Names.NameAt(I)));
    end;
    Self.PushBindingScope(Names);
  finally
    for I := 0 to Names.Count - 1 do
      TJSNameEntry(Names[I]).Free;
    Names.Free;
    Funcs.Free;
  end;
end;

// Только direct top-level function declarations (включая export-обёртки и
// labelled function declarations). Block-level functions сюда не входят.
// EN: Only direct top-level function declarations (including export wrappers
// and labelled function declarations). Block-level functions are excluded.
procedure TJSCompiler.CollectTopLevelFunctions(ABody: TJSNodeList;
  AFuncs: TList);
var
  I: Integer;
  N: TJSNode;
  Fn: TJSFunctionNode;
begin
  for I := 0 to ABody.Count - 1 do
  begin
    N := ABody.NodeAt(I);
    if (N.Kind = nkFunction) and TJSFunctionNode(N).IsDeclaration then
      AFuncs.Add(Pointer(N))
    else if N.Kind = nkLabeled then
    begin
      Fn := Self.UnwrapLabelledFunction(N);
      if Fn <> nil then
        AFuncs.Add(Pointer(Fn));
    end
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
  Fn: TJSFunctionNode;
begin
  for I := 0 to ABody.Count - 1 do
  begin
    Fn := Self.UnwrapLabelledFunction(ABody.NodeAt(I));
    if Fn <> nil then
      AFuncs.Add(Pointer(Fn));
  end;
end;

function TJSCompiler.HasDirectFunctions(ABody: TJSNodeList): Boolean;
var
  I: Integer;
begin
  for I := 0 to ABody.Count - 1 do
    if Self.UnwrapLabelledFunction(ABody.NodeAt(I)) <> nil then
      Exit(True);
  Result := False;
end;

procedure TJSCompiler.EmitDirectFunctionHoist(AFn: TJSFunctionNode);
var
  Idx: Integer;
  Proto: TJSFunctionProto;
begin
  Emit(opDeclareVar, AddName(AFn.Name));
  Proto := Self.CompileFunctionNode(AFn);
  Idx := FProto.Chunk.AddFunction(Proto);
  Emit(opNewClosure, Idx);
  Emit(opStoreName, AddName(AFn.Name));
  Emit(opPop);
end;

// Block function hoisting: lexical binding создаётся и инициализируется
// функцией в block env при входе в блок (strict/generator/async тоже).
// EN: Block function hoisting: lexical binding is created and initialized
// with the function in the block env on block entry (also strict/generator/async).
procedure TJSCompiler.EmitDirectFunctionHoists(ABody: TJSNodeList);
var
  Funcs: TList;
  I: Integer;
begin
  Funcs := TList.Create;
  try
    CollectDirectFunctions(ABody, Funcs);
    for I := 0 to Funcs.Count - 1 do
      Self.EmitDirectFunctionHoist(TJSFunctionNode(Funcs[I]));
  finally
    Funcs.Free;
  end;
end;

procedure TJSCompiler.EmitFunctionHoists(ABody: TJSNodeList);
var
  Funcs: TList;
  I, Idx: Integer;
  Fn: TJSFunctionNode;
  Proto: TJSFunctionProto;
begin
  Funcs := TList.Create;
  try
    Self.CollectTopLevelFunctions(ABody, Funcs);
    // Hoisted closures создаются уже внутри lexical scope, чтобы захватить
    // top-level/block let/const.
    // EN: Hoisted closures are created inside the lexical scope to capture
    // top-level/block let/const.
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
  UsedScope, HasUsing: Boolean;
begin
  // Completion value наблюдаем только в script/eval; в module goal он не
  // используется.
  // EN: Completion value is observable only in script/eval; module goal does
  // not use it.
  FTrackCompletion := not FIsModule;
  FProto := TJSFunctionProto.Create('', 0, AProgram.IsStrict);
  FProto.IsModule := FIsModule;
  FProto.IsEval := FIsEvalCode;
  // Source name нужен как referrer для dynamic import не только в модулях:
  // в script-коде относительный import() разрешается от каталога скрипта.
  // Для eval FModuleReferrer сохраняет referrer вызывающего скрипта/модуля,
  // оставляя SourceName равным <eval> для отладки/ошибок.
  // EN: Source name is the dynamic import referrer not only in modules:
  // script code resolves relative import() from the script's directory.
  // For eval FModuleReferrer keeps the caller script/module referrer while
  // SourceName stays <eval> for debugging/errors.
  if FModuleReferrer <> '' then
    FProto.ModuleSpecifier := FModuleReferrer
  else
    FProto.ModuleSpecifier := FSourceName;
  if FIsModule and AProgram.HasTopLevelAwait then
    FProto.IsAsync := True;
  FProto.HasDynamicScope := Self.ListHasDynamicScope(AProgram.Body);
  FHeap.NoteAllocation;
  FProto.SourceName := FSourceName;
  FProto.Chunk.MarkLine(0, 1, 1);
  Self.PrepareTemplateSites(AProgram.Body);
  Self.AnalyzeAnnexB(AProgram.Body, nil);
  Self.EmitVarDeclarations(AProgram.Body);
  // В script-goal сохраняем ссылку на глобальный объект в скрытой
  // глобальной лексической привязке. Она нужна для точной проверки
  // HasProperty(globalObject, name) после RHS strict-присваивания и для
  // разрешения имени вне with без повторного HasBinding на with-proxy.
  // EN: In script goal keep a reference to the global object in a hidden
  // global lexical binding. It is used for the exact
  // HasProperty(globalObject, name) check after a strict assignment RHS and
  // for resolving a name outside with without repeating HasBinding on the
  // with proxy.
  if (not FIsModule) and (not FIsEvalCode) then
  begin
    FGlobalObjectName := UnicodeString('$corvus#global#') +
      UnicodeString(IntToStr(FHeap.NewPrivateId));
    Emit(opDeclareLet, AddName(FGlobalObjectName));
    Emit(opLoadThis);
    Emit(opInitializeName, AddName(FGlobalObjectName));
  end;
  // Module top-level bindings уже созданы на instantiation; отдельный
  // lexical scope здесь сломал бы live bindings экспортов.
  // EN: Module top-level bindings are already created at instantiation; a
  // separate lexical scope here would break live export bindings.
  if FIsModule then
    UsedScope := False
  else if FIsEvalCode then
    // eval получает собственный LexicalEnvironment в EvalInEnvEx.
    // EN: eval gets its own LexicalEnvironment in EvalInEnvEx.
    UsedScope := Self.BeginLexicalScope(AProgram.Body)
  else
  begin
    Self.EmitGlobalLexicalDecls(AProgram.Body);
    UsedScope := False;
  end;
  // Скрытые template-cache переменные объявляются в корневом env, чтобы
  // вложенные функции и повторные вызовы одного site видели один объект.
  // EN: Hidden template-cache variables are declared in the root env so nested
  // functions and repeated calls of one site see the same object.
  Self.EmitTemplateDecls;
  Self.EmitFunctionHoists(AProgram.Body);
  HasUsing := False;
  for I := 0 to AProgram.Body.Count - 1 do
    if (AProgram.Body.NodeAt(I).Kind = nkVarStatement) and
      TJSVariableStatement(AProgram.Body.NodeAt(I)).IsUsing then
      HasUsing := True;
  if (not HasUsing) and (AProgram.Body.Count > 0) and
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

// Обход AST для сбора имён, упомянутых внутри вложенных функций/классов
// (ACollectAll=True), либо только поиска таких вложенных границ в теле
// текущей функции (ACollectAll=False). Служит для консервативного
// определения захваченных переменных: всё, что упомянуто внутри замыкания,
// исключается из слотов и остаётся в env.
// EN: AST walk collecting names mentioned inside nested functions/classes
// (ACollectAll=True) or only discovering such nested boundaries in the current
// function body (ACollectAll=False). Used for conservative captured-variable
// detection: anything mentioned inside a closure stays in the env.
procedure WalkAstIdentifiers(ANode: TJSNode; ANames: TJSNameList;
  ACollectAll: Boolean);
var
  I: Integer;
  P: TJSPropertyNode;

  procedure WalkList(AList: TJSNodeList);
  var
    J: Integer;
  begin
    if AList = nil then
      Exit;
    for J := 0 to AList.Count - 1 do
      if AList.NodeAt(J) <> nil then
        WalkAstIdentifiers(AList.NodeAt(J), ANames, ACollectAll);
  end;

begin
  if ANode = nil then
    Exit;
  if (not ACollectAll) and (ANode.Kind in [nkFunction, nkClass]) then
  begin
    WalkAstIdentifiers(ANode, ANames, True);
    Exit;
  end;
  case ANode.Kind of
    nkIdentifier:
      if ACollectAll then
        ANames.AddUnique(TJSIdentifier(ANode).Name);
    nkProgram:
      WalkList(TJSProgram(ANode).Body);
    nkBlock:
      WalkList(TJSBlockStatement(ANode).Body);
    nkVarStatement:
      WalkList(TJSVariableStatement(ANode).Declarations);
    nkVariableDeclarator:
      begin
        if TJSVariableDeclarator(ANode).Target <> nil then
          WalkAstIdentifiers(TJSVariableDeclarator(ANode).Target, ANames,
            ACollectAll);
        if TJSVariableDeclarator(ANode).Init <> nil then
          WalkAstIdentifiers(TJSVariableDeclarator(ANode).Init, ANames,
            ACollectAll);
      end;
    nkExpressionStatement:
      WalkAstIdentifiers(TJSExpressionStatement(ANode).Expression, ANames,
        ACollectAll);
    nkIf:
      begin
        WalkAstIdentifiers(TJSIfStatement(ANode).Test, ANames, ACollectAll);
        WalkAstIdentifiers(TJSIfStatement(ANode).Consequent, ANames, ACollectAll);
        WalkAstIdentifiers(TJSIfStatement(ANode).Alternate, ANames, ACollectAll);
      end;
    nkDoWhile:
      begin
        WalkAstIdentifiers(TJSDoWhileStatement(ANode).Body, ANames, ACollectAll);
        WalkAstIdentifiers(TJSDoWhileStatement(ANode).Test, ANames, ACollectAll);
      end;
    nkWhile:
      begin
        WalkAstIdentifiers(TJSWhileStatement(ANode).Test, ANames, ACollectAll);
        WalkAstIdentifiers(TJSWhileStatement(ANode).Body, ANames, ACollectAll);
      end;
    nkFor:
      begin
        WalkAstIdentifiers(TJSForStatement(ANode).Init, ANames, ACollectAll);
        WalkAstIdentifiers(TJSForStatement(ANode).Test, ANames, ACollectAll);
        WalkAstIdentifiers(TJSForStatement(ANode).Update, ANames, ACollectAll);
        WalkAstIdentifiers(TJSForStatement(ANode).Body, ANames, ACollectAll);
      end;
    nkForIn:
      begin
        WalkAstIdentifiers(TJSForInStatement(ANode).Left, ANames, ACollectAll);
        WalkAstIdentifiers(TJSForInStatement(ANode).Right, ANames, ACollectAll);
        WalkAstIdentifiers(TJSForInStatement(ANode).Body, ANames, ACollectAll);
      end;
    nkReturn:
      WalkAstIdentifiers(TJSReturnStatement(ANode).Argument, ANames, ACollectAll);
    nkWith:
      begin
        if ACollectAll then
          ANames.AddUnique('#with#');
        WalkAstIdentifiers(TJSWithStatement(ANode).ObjectExpr, ANames, ACollectAll);
        WalkAstIdentifiers(TJSWithStatement(ANode).Body, ANames, ACollectAll);
      end;
    nkSwitch:
      begin
        WalkAstIdentifiers(TJSSwitchStatement(ANode).Discriminant, ANames,
          ACollectAll);
        WalkList(TJSSwitchStatement(ANode).Cases);
      end;
    nkSwitchCase:
      begin
        WalkAstIdentifiers(TJSSwitchCase(ANode).Test, ANames, ACollectAll);
        WalkList(TJSSwitchCase(ANode).Statements);
      end;
    nkThrow:
      WalkAstIdentifiers(TJSThrowStatement(ANode).Argument, ANames, ACollectAll);
    nkTry:
      begin
        WalkAstIdentifiers(TJSTryStatement(ANode).Block, ANames, ACollectAll);
        if TJSTryStatement(ANode).CatchTarget <> nil then
          WalkAstIdentifiers(TJSTryStatement(ANode).CatchTarget, ANames,
            ACollectAll);
        WalkAstIdentifiers(TJSTryStatement(ANode).CatchBlock, ANames, ACollectAll);
        WalkAstIdentifiers(TJSTryStatement(ANode).FinallyBlock, ANames,
          ACollectAll);
      end;
    nkLabeled:
      WalkAstIdentifiers(TJSLabeledStatement(ANode).Body, ANames, ACollectAll);
    nkFunction:
      begin
        WalkList(TJSFunctionNode(ANode).Params);
        WalkAstIdentifiers(TJSFunctionNode(ANode).Body, ANames, ACollectAll);
      end;
    nkClass:
      begin
        WalkAstIdentifiers(TJSClassNode(ANode).SuperClass, ANames, ACollectAll);
        for I := 0 to TJSClassNode(ANode).Elements.Count - 1 do
        begin
          if TJSClassNode(ANode).Elements.NodeAt(I).Kind = nkClassElement then
          begin
            if TJSClassElement(TJSClassNode(ANode).Elements.NodeAt(I)).KeyExpr <> nil then
              WalkAstIdentifiers(TJSClassElement(
                TJSClassNode(ANode).Elements.NodeAt(I)).KeyExpr, ANames,
                ACollectAll);
            if TJSClassElement(TJSClassNode(ANode).Elements.NodeAt(I)).Value <> nil then
              WalkAstIdentifiers(TJSClassElement(
                TJSClassNode(ANode).Elements.NodeAt(I)).Value, ANames,
                ACollectAll);
            if TJSClassElement(TJSClassNode(ANode).Elements.NodeAt(I)).FieldInit <> nil then
              WalkAstIdentifiers(TJSClassElement(
                TJSClassNode(ANode).Elements.NodeAt(I)).FieldInit, ANames,
                ACollectAll);
            if TJSClassElement(TJSClassNode(ANode).Elements.NodeAt(I)).BodyBlock <> nil then
              WalkAstIdentifiers(TJSClassElement(
                TJSClassNode(ANode).Elements.NodeAt(I)).BodyBlock, ANames,
                ACollectAll);
          end;
        end;
      end;
    nkArrayLiteral:
      WalkList(TJSArrayLiteral(ANode).Elements);
    nkObjectLiteral:
      WalkList(TJSObjectLiteral(ANode).Properties);
    nkProperty:
      begin
        P := TJSPropertyNode(ANode);
        if P.KeyExpr <> nil then
          WalkAstIdentifiers(P.KeyExpr, ANames, ACollectAll);
        WalkAstIdentifiers(P.Value, ANames, ACollectAll);
      end;
    nkSequence:
      WalkList(TJSSequenceExpression(ANode).Expressions);
    nkUnary:
      WalkAstIdentifiers(TJSUnaryExpression(ANode).Argument, ANames, ACollectAll);
    nkUpdate:
      WalkAstIdentifiers(TJSUpdateExpression(ANode).Argument, ANames, ACollectAll);
    nkYield:
      WalkAstIdentifiers(TJSYieldExpression(ANode).Argument, ANames, ACollectAll);
    nkAwait:
      WalkAstIdentifiers(TJSAwaitExpression(ANode).Argument, ANames, ACollectAll);
    nkBinary:
      begin
        WalkAstIdentifiers(TJSBinaryExpression(ANode).Left, ANames, ACollectAll);
        WalkAstIdentifiers(TJSBinaryExpression(ANode).Right, ANames, ACollectAll);
      end;
    nkLogical:
      begin
        WalkAstIdentifiers(TJSLogicalExpression(ANode).Left, ANames, ACollectAll);
        WalkAstIdentifiers(TJSLogicalExpression(ANode).Right, ANames, ACollectAll);
      end;
    nkAssignment:
      begin
        WalkAstIdentifiers(TJSAssignmentExpression(ANode).Left, ANames, ACollectAll);
        WalkAstIdentifiers(TJSAssignmentExpression(ANode).Right, ANames, ACollectAll);
      end;
    nkConditional:
      begin
        WalkAstIdentifiers(TJSConditionalExpression(ANode).Test, ANames, ACollectAll);
        WalkAstIdentifiers(TJSConditionalExpression(ANode).Consequent, ANames,
          ACollectAll);
        WalkAstIdentifiers(TJSConditionalExpression(ANode).Alternate, ANames,
          ACollectAll);
      end;
    nkCall:
      begin
        WalkAstIdentifiers(TJSCallExpression(ANode).Callee, ANames, ACollectAll);
        WalkList(TJSCallExpression(ANode).Arguments);
      end;
    nkNew:
      begin
        WalkAstIdentifiers(TJSNewExpression(ANode).Callee, ANames, ACollectAll);
        WalkList(TJSNewExpression(ANode).Arguments);
      end;
    nkMember:
      begin
        WalkAstIdentifiers(TJSMemberExpression(ANode).ObjectExpr, ANames,
          ACollectAll);
        if TJSMemberExpression(ANode).Computed then
          WalkAstIdentifiers(TJSMemberExpression(ANode).PropertyExpr, ANames,
            ACollectAll);
      end;
    nkSpread:
      WalkAstIdentifiers(TJSSpreadExpression(ANode).Argument, ANames, ACollectAll);
    nkPrivateIn:
      WalkAstIdentifiers(TJSPrivateInExpression(ANode).ObjectExpr, ANames,
        ACollectAll);
    nkTemplate:
      WalkList(TJSTemplateLiteral(ANode).Expressions);
    nkTaggedTemplate:
      begin
        WalkAstIdentifiers(TJSTaggedTemplateExpression(ANode).Tag, ANames,
          ACollectAll);
        WalkAstIdentifiers(TJSTaggedTemplateExpression(ANode).Template, ANames,
          ACollectAll);
      end;
    nkImportExpression:
      begin
        WalkAstIdentifiers(TJSImportExpression(ANode).Source, ANames, ACollectAll);
        WalkAstIdentifiers(TJSImportExpression(ANode).Options, ANames, ACollectAll);
      end;
  end;
end;

// Собирает все let/const/class-declaration имена текущей функции (не заходя
// в тела вложенных функций/классов) с признаком const и дубликатами.
// EN: Collects all let/const/class declaration names of the current function
// (not entering nested function/class bodies) with const flag and duplicates.
procedure CollectLexicalSlotInfo(ANode: TJSNode; ANames, ADups,
  AClassNames: TJSNameList);
var
  I: Integer;

  procedure AddLex(const AName: UnicodeString; AIsConst: Boolean);
  begin
    if AName = '' then
      Exit;
    if ANames.HasName(AName) then
      ADups.AddUnique(AName)
    else
      ANames.AddLexical(AName, AIsConst);
  end;

  procedure WalkList(AList: TJSNodeList);
  var
    J: Integer;
  begin
    if AList = nil then
      Exit;
    for J := 0 to AList.Count - 1 do
      CollectLexicalSlotInfo(AList.NodeAt(J), ANames, ADups, AClassNames);
  end;

begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkVarStatement:
      if TJSVariableStatement(ANode).DeclarationKind in [dkLet, dkConst] then
        for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
          if TJSVariableStatement(ANode).Declarations.NodeAt(I).Kind =
            nkVariableDeclarator then
          begin
            if TJSVariableDeclarator(TJSVariableStatement(ANode).Declarations.
              NodeAt(I)).Target = nil then
              AddLex(TJSVariableDeclarator(TJSVariableStatement(ANode).
                Declarations.NodeAt(I)).Name,
                TJSVariableStatement(ANode).DeclarationKind = dkConst)
            else
              ; // destructuring отключает slot-режим целиком
          end;
    nkClass:
      if TJSClassNode(ANode).IsDeclaration and
        (TJSClassNode(ANode).Name <> '') then
      begin
        AddLex(TJSClassNode(ANode).Name, False);
        AClassNames.AddUnique(TJSClassNode(ANode).Name);
      end;
    nkBlock:
      WalkList(TJSBlockStatement(ANode).Body);
    nkIf:
      begin
        CollectLexicalSlotInfo(TJSIfStatement(ANode).Consequent, ANames, ADups,
          AClassNames);
        CollectLexicalSlotInfo(TJSIfStatement(ANode).Alternate, ANames, ADups,
          AClassNames);
      end;
    nkDoWhile:
      CollectLexicalSlotInfo(TJSDoWhileStatement(ANode).Body, ANames, ADups,
        AClassNames);
    nkWhile:
      CollectLexicalSlotInfo(TJSWhileStatement(ANode).Body, ANames, ADups,
        AClassNames);
    nkFor:
      begin
        CollectLexicalSlotInfo(TJSForStatement(ANode).Init, ANames, ADups,
          AClassNames);
        CollectLexicalSlotInfo(TJSForStatement(ANode).Body, ANames, ADups,
          AClassNames);
      end;
    nkForIn:
      begin
        CollectLexicalSlotInfo(TJSForInStatement(ANode).Left, ANames, ADups,
          AClassNames);
        CollectLexicalSlotInfo(TJSForInStatement(ANode).Body, ANames, ADups,
          AClassNames);
      end;
    nkSwitch:
      for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
        CollectLexicalSlotInfo(TJSSwitchStatement(ANode).Cases.NodeAt(I),
          ANames, ADups, AClassNames);
    nkSwitchCase:
      WalkList(TJSSwitchCase(ANode).Statements);
    nkTry:
      begin
        CollectLexicalSlotInfo(TJSTryStatement(ANode).Block, ANames, ADups,
          AClassNames);
        CollectLexicalSlotInfo(TJSTryStatement(ANode).CatchBlock, ANames, ADups,
          AClassNames);
        CollectLexicalSlotInfo(TJSTryStatement(ANode).FinallyBlock, ANames,
          ADups, AClassNames);
      end;
    nkLabeled:
      CollectLexicalSlotInfo(TJSLabeledStatement(ANode).Body, ANames, ADups,
        AClassNames);
    nkWith:
      CollectLexicalSlotInfo(TJSWithStatement(ANode).Body, ANames, ADups,
        AClassNames);
    nkExportNamed, nkExportDefault:
      if TJSExportDeclaration(ANode).Declaration <> nil then
        CollectLexicalSlotInfo(TJSExportDeclaration(ANode).Declaration, ANames,
          ADups, AClassNames);
  end;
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
  ProtoName: UnicodeString;
  NoSlot, VarNames, LexNames, LexDups, ClassNames, FuncNames, Captured,
    HoistNames: TJSNameList;

  procedure FreeNameList(AList: TJSNameList);
  var
    K: Integer;
  begin
    if AList = nil then
      Exit;
    for K := 0 to AList.Count - 1 do
      TJSNameEntry(AList[K]).Free;
    AList.Free;
  end;

begin
  C := TJSCompiler.Create(FHeap, FSourceName, FEnableLocalSlots);
  try
    CopyPrivateState(C);
    Self.ShareTemplateSites(C);
    Self.CopyContextTo(C);
    C.FIsFunctionBody := True;
    C.FTrackCompletion := False;
    // Стрелка лексически наследует field-initializer контекст (и запрет
    // arguments в direct eval); обычная функция — граница и сбрасывает его.
    // EN: An arrow lexically inherits the field-initializer context (and the
    // direct-eval arguments restriction); an ordinary function resets it.
    C.FInClassInitializer := FInClassInitializer and AFunction.IsArrow;
    Simple := ParamsAreSimple(AFunction);
    // Анонимный export default function хранит binding "*default*", но
    // собственное name функции должно быть "default".
    // EN: An anonymous export default function keeps the "*default*" binding,
    // but the function's own name must be "default".
    if AFunction.Name = '*default*' then
      ProtoName := 'default'
    else
      ProtoName := AFunction.Name;
    C.FProto := TJSFunctionProto.Create(ProtoName,
      FunctionParamLength(AFunction), AFunction.IsStrict);
    C.FProto.IsArrow := AFunction.IsArrow;
    C.FProto.IsGenerator := AFunction.IsGenerator;
    C.FProto.IsAsync := AFunction.IsAsync;
    // Методы/аксессоры не получают собственный prototype и не являются
    // конструкторами; флаг должен дойти до TJSFunction.CreateScript.
    // EN: Methods/accessors get no own prototype and are not constructors;
    // the flag must reach TJSFunction.CreateScript.
    C.FProto.IsMethod := AFunction.IsMethod;
    C.FProto.IsClassConstructor := FNextFunctionIsClassConstructor;
    C.FProto.IsDerivedConstructor := FNextFunctionIsDerivedConstructor;
    FNextFunctionIsClassConstructor := False;
    FNextFunctionIsDerivedConstructor := False;
    C.FProto.InClassFieldInitializer := C.FInClassInitializer;
    if FProto <> nil then
      C.FProto.ModuleSpecifier := FProto.ModuleSpecifier;
    C.FProto.HasComplexParams := not Simple;
    C.FProto.HasParameterExpressions := C.HasParameterExpressions(AFunction);
    // Функция, лексически созданная внутри with/direct-eval окружения,
    // наследует динамический scope: свободные идентификаторы должны
    // разрешаться через внешний with на момент выполнения.
    // EN: A function lexically created inside a with/direct-eval environment
    // inherits dynamic scope: free identifiers must resolve through the outer
    // with at execution time.
    C.FOuterDynamic := Self.FOuterDynamic or
      ((Self.FProto <> nil) and Self.FProto.HasDynamicScope);
    C.FProto.HasDynamicScope := C.FOuterDynamic or
      C.ListHasDynamicScope(AFunction.Params) or
      C.NodeHasDynamicScope(AFunction.Body);
    if AFunction.IsArrow then
      C.FArgumentsOwner := Self.FArgumentsOwner
    else
      C.FArgumentsOwner := C.FProto;
    FHeap.NoteAllocation;
    C.FProto.SourceName := FSourceName;
    C.FProto.SourceText := AFunction.SourceText;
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
    UseSlots := C.FEnableLocalSlots and ParamsUnique and Simple and
      (not C.FProto.HasDynamicScope) and
      (not JSHasArguments(AFunction.Body)) and
      C.NodeAllowsLocalSlots(AFunction.Body);
    if UseSlots then
    begin
      NoSlot := TJSNameList.Create;
      VarNames := TJSNameList.Create;
      LexNames := TJSNameList.Create;
      LexDups := TJSNameList.Create;
      ClassNames := TJSNameList.Create;
      FuncNames := TJSNameList.Create;
      Captured := TJSNameList.Create;
      HoistNames := TJSNameList.Create;
      Funcs := TList.Create;
      try
        C.CollectVarNames(Body, VarNames);
        for I := 0 to Body.Body.Count - 1 do
          C.CollectHoists(Body.Body.NodeAt(I), HoistNames, Funcs);
        for I := 0 to Funcs.Count - 1 do
          FuncNames.AddUnique(TJSFunctionNode(Funcs[I]).Name);
        CollectLexicalSlotInfo(AFunction.Body, LexNames, LexDups, ClassNames);
        for I := 0 to LexDups.Count - 1 do
          NoSlot.AddUnique(LexDups.NameAt(I));
        for I := 0 to ClassNames.Count - 1 do
          NoSlot.AddUnique(ClassNames.NameAt(I));
        for I := 0 to FuncNames.Count - 1 do
          NoSlot.AddUnique(FuncNames.NameAt(I));
        for I := 0 to LexNames.Count - 1 do
          if VarNames.HasName(LexNames.NameAt(I)) or
            C.FProto.ParamNames.HasName(LexNames.NameAt(I)) or
            FuncNames.HasName(LexNames.NameAt(I)) then
            NoSlot.AddUnique(LexNames.NameAt(I));
        WalkAstIdentifiers(AFunction.Body, Captured, False);
        if Captured.HasName('#with#') or Captured.HasName('eval') then
        begin
          // Вложенная функция/класс с with или direct eval может обратиться к
          // переменным этой функции динамически по имени — оставляем всё в env.
          // EN: A nested function/class with with or direct eval may access
          // this function's variables dynamically by name — keep all in env.
          C.FProto.UseLocalSlots := False;
          UseSlots := False;
        end
        else
        begin
          for I := 0 to Captured.Count - 1 do
            if VarNames.HasName(Captured.NameAt(I)) or
              LexNames.HasName(Captured.NameAt(I)) or
              C.FProto.ParamNames.HasName(Captured.NameAt(I)) or
              FuncNames.HasName(Captured.NameAt(I)) then
              NoSlot.AddUnique(Captured.NameAt(I));
          for I := 0 to C.FProto.ParamNames.Count - 1 do
            if NoSlot.HasName(C.FProto.ParamNames.NameAt(I)) then
              C.FNeedsLocalEnv := True
            else
              C.AddSlotCandidate(C.FProto.ParamNames.NameAt(I), 0);
          for I := 0 to VarNames.Count - 1 do
            if NoSlot.HasName(VarNames.NameAt(I)) then
              C.FNeedsLocalEnv := True
            else
              C.AddSlotCandidate(VarNames.NameAt(I), 0);
          for I := 0 to LexNames.Count - 1 do
            if NoSlot.HasName(LexNames.NameAt(I)) then
              C.FNeedsLocalEnv := True
            else if LexNames.IsConstAt(I) then
              C.AddSlotCandidate(LexNames.NameAt(I),
                JSSlotFlagLexical or JSSlotFlagConst)
            else
              C.AddSlotCandidate(LexNames.NameAt(I), JSSlotFlagLexical);
          if FuncNames.Count > 0 then
            C.FNeedsLocalEnv := True;
          C.FProto.UseLocalSlots := C.FSlotNames.Count > 0;
          if C.FProto.UseLocalSlots then
            for I := 0 to C.FSlotNames.Count - 1 do
              if (C.FProto.SlotFlagsAt(I) and JSSlotFlagLexical) <> 0 then
              begin
                C.FProto.HasLexicalSlots := True;
                Break;
              end;
          UseSlots := C.FProto.UseLocalSlots;
        end;
      finally
        FreeNameList(NoSlot);
        FreeNameList(VarNames);
        FreeNameList(LexNames);
        FreeNameList(LexDups);
        FreeNameList(ClassNames);
        FreeNameList(FuncNames);
        FreeNameList(Captured);
        FreeNameList(HoistNames);
        Funcs.Free;
      end;
    end;
    // Параметры — внутренние bindings относительно унаследованных with.
    // EN: Parameters are inner bindings relative to inherited with scopes.
    Names := TJSNameList.Create;
    try
      for I := 0 to C.FProto.ParamNames.Count - 1 do
        Names.AddUnique(C.FProto.ParamNames.NameAt(I));
      if not AFunction.IsArrow then
        Names.AddUnique('arguments');
      if (not AFunction.IsDeclaration) and (AFunction.Name <> '') and
        (AFunction.Name <> '*default*') then
        Names.AddUnique(AFunction.Name);
      C.PushBindingScope(Names);
    finally
      for I := 0 to Names.Count - 1 do
        TJSNameEntry(Names[I]).Free;
      Names.Free;
    end;
    if not Simple then
      C.EmitParameterInitializers(AFunction);
    if C.HasParameterExpressions(AFunction) then
    begin
      C.Emit(opPushVarEnv);
      Inc(C.FScopeDepth);
      C.FBodyVarEnvActive := True;
    end;
    Names := TJSNameList.Create;
    try
      for I := 0 to AFunction.Params.Count - 1 do
        C.CollectPatternNames(AFunction.Params.NodeAt(I), Names, False);
      C.AnalyzeAnnexB(Body.Body, Names);
    finally
      for I := 0 to Names.Count - 1 do
        TJSNameEntry(Names[I]).Free;
      Names.Free;
    end;
    C.EmitVarDeclarations(Body.Body);
    if C.FProto.UseLocalSlots then
    begin
      Names := TJSNameList.Create;
      try
        for I := 0 to C.FSlotNames.Count - 1 do
          if (C.FProto.SlotFlagsAt(I) and JSSlotFlagLexical) = 0 then
            Names.AddUnique(C.FSlotNames.NameAt(I));
        C.PushBindingScope(Names);
      finally
        for I := 0 to Names.Count - 1 do
          TJSNameEntry(Names[I]).Free;
        Names.Free;
      end;
    end;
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
    if C.FProto.UseLocalSlots then
      C.FProto.HasLocalEnv := C.FNeedsLocalEnv;
    C.ExportPrivateState;
    Result := C.FProto;
    C.FProto := nil;
  finally
    C.Free;
  end;
end;

// Детерминированные имена скрытых переменных using: method хранит захваченный
// dispose-метод, async — флаг выбора @@asyncDispose.
// EN: Deterministic hidden using-variable names: method stores the captured
// dispose method, async — the @@asyncDispose selection flag.
function UsingMethodName(const AHiddenName: UnicodeString): UnicodeString;
begin
  Result := AHiddenName + '$m';
end;

function UsingAsyncName(const AHiddenName: UnicodeString): UnicodeString;
begin
  Result := AHiddenName + '$a';
end;

procedure TJSCompiler.CompileStatements(ABody: TJSNodeList);
var
  I, J: Integer;
  N: TJSNode;
  D: TJSVariableDeclarator;
begin
  // Hidden resource/method/flag vars живут в текущем block env и доступны
  // finalizer-у.
  // EN: Hidden resource/method/flag vars live in the current block env and are
  // visible to the finalizer.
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
          Emit(opDeclareVar, AddName(UsingMethodName(D.HiddenName)));
          Emit(opDeclareVar, AddName(UsingAsyncName(D.HiddenName)));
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

// Оборачивает ABody в синтетический try/finally dispose; принимает владение
// ABody и освобождает его в finally даже при ошибке компиляции/создания узлов.
// EN: Wraps ABody in a synthetic try/finally dispose; takes ownership of ABody
// and frees it in finally even if compilation/node construction fails.
procedure TJSCompiler.CompileUsingTry(ABody: TJSNodeList;
  const AHiddenName: UnicodeString; AIsAwait: Boolean);
var
  Block, FinBlock: TJSBlockStatement;
  TryNode: TJSTryStatement;
  DisposeNode: TJSUsingDisposeStatement;
begin
  Block := nil;
  FinBlock := nil;
  TryNode := nil;
  DisposeNode := nil;
  try
    Block := TJSBlockStatement.Create(0, 0);
    Block.NoLexicalScope := True;
    Block.Body.Free;
    Block.Body := ABody;
    ABody := nil;
    FinBlock := TJSBlockStatement.Create(0, 0);
    FinBlock.NoLexicalScope := True;
    FinBlock.Body.Free;
    FinBlock.Body := TJSNodeList.Create;
    DisposeNode := TJSUsingDisposeStatement.Create(0, 0, AHiddenName,
      AIsAwait);
    FinBlock.Body.AddNode(DisposeNode);
    TryNode := TJSTryStatement.Create(0, 0, Block);
    TryNode.FinallyBlock := FinBlock;
    Self.CompileTry(TryNode, True);
  finally
    if TryNode <> nil then
    begin
      TryNode.Block := nil;
      TryNode.FinallyBlock := nil;
      TryNode.Free;
    end;
    Block.Free;
    FinBlock.Free;
    DisposeNode.Free;
    if (Block = nil) and (ABody <> nil) then
      ABody.Free;
  end;
end;

// Готовит стек для opUsingDispose: HasPending, PendingError, Resource,
// Method, Flag (сверху Flag); VM снимает в обратном порядке.
// EN: Prepares the stack for opUsingDispose: HasPending, PendingError,
// Resource, Method, Flag (top is Flag); the VM pops them in reverse order.
procedure TJSCompiler.CompileUsingDispose(ANode: TJSUsingDisposeStatement);
begin
  if FCurrentFinallyErrorName <> '' then
  begin
    Emit(opLoadTrue);
    Emit(opLoadName, AddName(FCurrentFinallyErrorName));
  end
  else
  begin
    Emit(opLoadFalse);
    Emit(opLoadUndefined);
  end;
  Emit(opLoadName, AddName(ANode.HiddenName));
  Emit(opLoadName, AddName(UsingMethodName(ANode.HiddenName)));
  Emit(opLoadName, AddName(UsingAsyncName(ANode.HiddenName)));
  if ANode.IsAwait then
  begin
    Emit(opUsingDisposeAsync);
    Emit(opAwait);
    Emit(opPop);
  end
  else
    Emit(opUsingDispose);
end;

// Lowering using-декларации: остаток блока переносится в синтетический
// try/finally; Rest освобождается в finally, если владение ещё не передано.
// EN: Using declaration lowering: the rest of the block moves into a
// synthetic try/finally; Rest is freed in finally if ownership was not passed.
procedure TJSCompiler.CompileUsingDecl(ABody: TJSNodeList;
  AIndex, ADeclIndex: Integer);
var
  U: TJSVariableStatement;
  Decl: TJSVariableDeclarator;
  SynthU: TJSVariableStatement;
  Rest, TransferRest: TJSNodeList;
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
  Self.CompileExpressionNamed(Decl.Init, Decl.Name);
  Emit(opDup);
  Emit(opUsingCheck, Ord(U.IsAwaitUsing));
  Emit(opStoreName, AddName(UsingAsyncName(Decl.HiddenName)));
  Emit(opPop);
  Emit(opStoreName, AddName(UsingMethodName(Decl.HiddenName)));
  Emit(opPop);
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
    TransferRest := Rest;
    Rest := nil;
    Self.CompileUsingTry(TransferRest, Decl.HiddenName, U.IsAwaitUsing);
  finally
    SynthU.Free;
    Rest.Free;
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
  I, Slot: Integer;
  HasEnv, EnvPushed: Boolean;
begin
  Names := TJSNameList.Create;
  try
    CollectLexicalDecls(ABody, Names);
    Result := Names.Count > 0;
    if not Result then
      Exit;
    HasEnv := False;
    for I := 0 to Names.Count - 1 do
      if RawSlotIndex(Names.NameAt(I)) < 0 then
        HasEnv := True;
    EnvPushed := HasEnv;
    if EnvPushed then
    begin
      Emit(opPushLexScope);
      Inc(FScopeDepth);
    end;
    Self.PushBindingScope(Names);
    for I := 0 to Names.Count - 1 do
    begin
      Slot := RawSlotIndex(Names.NameAt(I));
      if Slot >= 0 then
        Emit(opResetSlot, Slot)
      else if Names.IsConstAt(I) then
        Emit(opDeclareConst, AddName(Names.NameAt(I)))
      else
        Emit(opDeclareLet, AddName(Names.NameAt(I)));
    end;
    if EnvPushed then
      FLexEnvScopeStack.Add(Pointer(PtrInt(1)))
    else
      FLexEnvScopeStack.Add(nil);
  finally
    for I := 0 to Names.Count - 1 do
      TJSNameEntry(Names[I]).Free;
    Names.Free;
  end;
end;

// Верхнеуровневые lexical-декларации Script-goal (let/const/class) должны
// жить в постоянном global lexical environment (FBindings глобального env),
// а не в одноразовом дочернем окружении: иначе они исчезают после
// Evaluate/ExecuteFile и не видны следующим скриптам того же realm-а.
// EN: Top-level lexical declarations of the Script goal (let/const/class)
// belong to the persistent global lexical environment (FBindings of the
// global env), not to a one-shot child env; otherwise they disappear after
// Evaluate/ExecuteFile and are invisible to subsequent scripts in the realm.
procedure TJSCompiler.EmitGlobalLexicalDecls(ABody: TJSNodeList);
var
  Names: TJSNameList;
  I: Integer;
begin
  Names := TJSNameList.Create;
  try
    CollectLexicalDecls(ABody, Names);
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
var
  EnvPushed: Boolean;
begin
  if not AUsed then
    Exit;
  EnvPushed := False;
  if FLexEnvScopeStack.Count > 0 then
  begin
    EnvPushed := FLexEnvScopeStack[FLexEnvScopeStack.Count - 1] <> nil;
    FLexEnvScopeStack.Delete(FLexEnvScopeStack.Count - 1);
  end;
  if EnvPushed then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  Self.PopBindingScope;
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
  I, Slot: Integer;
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
      Slot := SlotIndex(Decl.Name);
      if Decl.Init <> nil then
        Self.CompileExpressionNamed(Decl.Init, Decl.Name)
      else
        Emit(opLoadUndefined);
      if Slot >= 0 then
        Emit(opInitializeSlot, Slot)
      else
        Emit(opInitializeName, AddName(Decl.Name));
    end;
  end;
end;

// Ветвь if с одиночным FunctionDeclaration (Annex B if-decl): получает
// собственный block env с lexical binding функции, затем copy в var env.
// EN: An if branch with a single FunctionDeclaration (Annex B if-decl) gets
// its own block env with the function's lexical binding, then the var-env copy.
procedure TJSCompiler.CompileIfBranch(ABranch: TJSNode);
var
  Fn: TJSFunctionNode;
begin
  if ABranch = nil then
    Exit;
  if ABranch.Kind = nkFunction then
  begin
    Fn := TJSFunctionNode(ABranch);
    if Fn.IsDeclaration then
    begin
      Self.EmitAnnexBRefreshNode(Fn);
      Emit(opPushLexScope);
      Inc(FScopeDepth);
      Self.PushBindingScopeName(Fn.Name);
      Self.EmitDirectFunctionHoist(Fn);
      Self.CompileStatement(ABranch);
      Self.PopBindingScope;
      Emit(opPopScope);
      Dec(FScopeDepth);
      Exit;
    end;
  end;
  Self.CompileStatement(ABranch);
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
    // Anonymous function/class в export default получает имя "default"
    // (SetFunctionName), при этом binding модуля остаётся "*default*".
    // EN: An anonymous function/class in export default gets the name
    // "default" (SetFunctionName), while the module binding stays "*default*".
    Self.CompileExpressionNamed(ANode.DefaultExpr, 'default');
    Emit(opInitializeName, AddName('*default*'));
  end;
end;

procedure TJSCompiler.CompileStatement(ANode: TJSNode);
var
  Decl: TJSVariableDeclarator;
  I, JF, JEnd, SavedDepth, Slot, ConstIdx: Integer;
  UsedScope, HasIter, FuncBindingPushed: Boolean;
  RetName: UnicodeString;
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
        Self.EmitAnnexBRefreshList(TJSBlockStatement(ANode).Body);
        UsedScope := BeginLexicalScope(TJSBlockStatement(ANode).Body);
        FuncBindingPushed := False;
        if (not UsedScope) and
          HasDirectFunctions(TJSBlockStatement(ANode).Body) then
        begin
          // Block function declarations создаются в собственном блоковом env,
          // чтобы замыкание видело block let/const.
          // EN: Block function declarations are created in their own block env
          // EN: so the closure sees block let/const.
          Emit(opPushLexScope);
          Inc(FScopeDepth);
          FLexEnvScopeStack.Add(Pointer(PtrInt(1)));
          UsedScope := True;
          Self.PushBindingScopeBody(TJSBlockStatement(ANode).Body, True);
        end
        else if UsedScope and
          HasDirectFunctions(TJSBlockStatement(ANode).Body) then
        begin
          Self.PushBindingScopeBody(TJSBlockStatement(ANode).Body, True);
          FuncBindingPushed := True;
        end;
        if HasDirectFunctions(TJSBlockStatement(ANode).Body) then
          Self.EmitDirectFunctionHoists(TJSBlockStatement(ANode).Body);
        Self.CompileStatements(TJSBlockStatement(ANode).Body);
        if FuncBindingPushed then
          Self.PopBindingScope;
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
              else if FProto.HasDynamicScope then
              begin
                // VariableDeclaration резолвит binding до вычисления
                // initializer: with/eval не должны перенацелить запись.
                // EN: VariableDeclaration resolves the binding before the
                // initializer: with/eval must not retarget the write.
                Emit(opResolveRefName, AddName(Decl.Name));
                Self.CompileExpressionNamed(Decl.Init, Decl.Name);
                Emit(opPutRefName);
                Emit(opPop);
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
        if not FTrackCompletion then
        begin
          // Внутри функции результат выражения-инструкции отбрасывается:
          // вместо opSetCompletion/opStoreSlotCompletion используем opPop,
          // а для присваивания в локальный слот — fused opStoreSlotPop.
          // EN: Inside a function an expression statement result is discarded:
          // use opPop instead of opSetCompletion/opStoreSlotCompletion, and
          // fused opStoreSlotPop for local-slot assignments.
          if (TJSExpressionStatement(ANode).Expression <> nil) and
            Self.TryCompileSlotUpdatePop(
              TJSExpressionStatement(ANode).Expression) then
            Exit;
          if (TJSExpressionStatement(ANode).Expression <> nil) and
            (TJSExpressionStatement(ANode).Expression.Kind = nkAssignment) and
            (TJSAssignmentExpression(
              TJSExpressionStatement(ANode).Expression).Left.Kind = nkIdentifier) and
            (SlotIndex(TJSIdentifier(TJSAssignmentExpression(
              TJSExpressionStatement(ANode).Expression).Left).Name) >= 0) and
            (TJSAssignmentExpression(
              TJSExpressionStatement(ANode).Expression).Op <> '&&=') and
            (TJSAssignmentExpression(
              TJSExpressionStatement(ANode).Expression).Op <> '||=') and
            (TJSAssignmentExpression(
              TJSExpressionStatement(ANode).Expression).Op <> '??=') then
          begin
            FStoreSlotPop := True;
            try
              Self.CompileExpression(TJSExpressionStatement(ANode).Expression);
            finally
              FStoreSlotPop := False;
            end;
          end
          else
          begin
            Self.CompileExpression(TJSExpressionStatement(ANode).Expression);
            Emit(opPop);
          end;
          Exit;
        end;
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
          Emit(opSetCompletion);
        end;
      end;
    nkIf:
      begin
        Self.CompileExpression(TJSIfStatement(ANode).Test);
        JF := EmitJump(opJumpIfFalse);
        // IfStatement применяет UpdateEmpty(..., undefined) к выбранной
        // ветви, поэтому пустая ветвь даёт undefined, а не старое значение.
        // EN: IfStatement applies UpdateEmpty(..., undefined) to the selected
        // branch, so an empty branch yields undefined instead of the old value.
        EmitCompletionUndefined;
        Self.CompileIfBranch(TJSIfStatement(ANode).Consequent);
        JEnd := EmitJump(opJump);
        Patch(JF, Here);
        EmitCompletionUndefined;
        Self.CompileIfBranch(TJSIfStatement(ANode).Alternate);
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
          if FProto.IsStrict and (not FProto.IsAsync) and
            (not FProto.IsClassConstructor) and
            IsTailCallCandidate(TJSReturnStatement(ANode).Argument) then
            Self.CompileTailExpression(
              TJSReturnStatement(ANode).Argument)
          else
          begin
            if TJSReturnStatement(ANode).Argument <> nil then
            begin
              Self.CompileExpression(TJSReturnStatement(ANode).Argument);
              SavedDepth := FScopeDepth;
              Emit(opReturn, 1);
            end
            else
            begin
              Emit(opLoadUndefined);
              SavedDepth := FScopeDepth;
              Emit(opReturn, 0);
            end;
            FScopeDepth := SavedDepth;
          end;
        end
        else
        begin
          Inc(FTempCounter);
          // Имя временной переменной фиксируется до EmitActiveFinallys:
          // вложенный return внутри finally увеличивает FTempCounter.
          // EN: The temporary name is fixed before EmitActiveFinallys: a nested
          // return inside finally increments FTempCounter.
          RetName := UnicodeString('$ret') + UnicodeString(IntToStr(FTempCounter));
          if TJSReturnStatement(ANode).Argument <> nil then
          begin
            Self.CompileExpression(TJSReturnStatement(ANode).Argument);
            Emit(opDeclareVar, AddName(RetName));
            Emit(opStoreName, AddName(RetName));
            Emit(opPop);
          end;
          Self.EmitActiveFinallys(0);
          Self.EmitIteratorExit(nil, False);
          if TJSReturnStatement(ANode).Argument <> nil then
          begin
            Emit(opLoadName, AddName(RetName));
            SavedDepth := FScopeDepth;
            Emit(opReturn, 1);
          end
          else
          begin
            Emit(opLoadUndefined);
            SavedDepth := FScopeDepth;
            Emit(opReturn, 0);
          end;
          FScopeDepth := SavedDepth;
        end;
      end;
    nkThrow:
      begin
        Self.CompileExpression(TJSThrowStatement(ANode).Argument);
        Emit(opThrow);
      end;
    nkFunction:
      // Block-level Annex B: копирует block binding в VariableEnvironment в
      // точке вычисления; top-level declaration уже hoist-ится в прологе.
      // EN: Block-level Annex B: copies the block binding to the
      // VariableEnvironment at evaluation; a top-level declaration was already
      // hoisted in the prologue.
      Self.EmitAnnexBCopy(ANode);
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
  // Break сам по себе имеет empty completion: он не должен затирать
  // накопленный V цикла/switch (UpdateEmpty заполнит его при выходе).
  // EN: Break itself has an empty completion: it must not overwrite the loop
  // or switch accumulator V (UpdateEmpty fills it on exit).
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
  // V инициализируется undefined до первой проверки test (включая zero-iter).
  // EN: V is initialized to undefined before the first test (including zero
  // iterations).
  EmitCompletionUndefined;
  LoopStart := Here;
  Self.CompileExpression(ANode.Test);
  JF := Self.EmitJump(opJumpIfFalse);
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  Ctx.ContinueTarget := LoopStart;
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
  EmitCompletionUndefined;
  LoopStart := Here;
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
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
  BlockNode.Body.Free;
  BlockNode.Body := TJSNodeList.Create;
  BlockNode.Body.AddNode(ABody);
  FinBlock := TJSBlockStatement.Create(0, 0);
  FinBlock.NoLexicalScope := True;
  FinBlock.Body.Free;
  FinBlock.Body := TJSNodeList.Create;
  DisposeNode := TJSUsingDisposeStatement.Create(0, 0, AHiddenName,
    AIsAwait);
  FinBlock.Body.AddNode(DisposeNode);
  TryNode := TJSTryStatement.Create(0, 0, BlockNode);
  TryNode.FinallyBlock := FinBlock;
  try
    Self.CompileTry(TryNode, True);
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
  Self.PushBindingScopeDecl(VS);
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
    Emit(opDeclareVar, AddName(UsingMethodName(D.HiddenName)));
    Emit(opDeclareVar, AddName(UsingAsyncName(D.HiddenName)));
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
  Self.PopBindingScope;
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
  LoopStart, JF, EndPC, ExitPC, TestStart, I, Slot: Integer;
  Ctx: TLoopContext;
  HasLexScope, HasEnvScope, HeadScopePushed: Boolean;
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
  HasEnvScope := False;
  HeadScopePushed := False;
  if ANode.Init <> nil then
  begin
    if (ANode.Init.Kind = nkVarStatement) and
      (TJSVariableStatement(ANode.Init).DeclarationKind in [dkLet, dkConst]) then
    begin
      HasLexScope := True;
      VS := TJSVariableStatement(ANode.Init);
      for I := 0 to VS.Declarations.Count - 1 do
      begin
        D := TJSVariableDeclarator(VS.Declarations.NodeAt(I));
        if D.Target <> nil then
          HasEnvScope := True
        else if RawSlotIndex(D.Name) < 0 then
          HasEnvScope := True;
      end;
      if HasEnvScope then
      begin
        Emit(opPushLexScope);
        Inc(FScopeDepth);
      end;
      Self.PushBindingScopeDecl(VS);
      HeadScopePushed := True;
      // Слоты lexical-head сбрасываются в TDZ до вычисления инициализаторов
      // (важно при повторном входе в for и при self-reference в init).
      for I := 0 to VS.Declarations.Count - 1 do
      begin
        D := TJSVariableDeclarator(VS.Declarations.NodeAt(I));
        if D.Target = nil then
        begin
          Slot := RawSlotIndex(D.Name);
          if Slot >= 0 then
            Emit(opResetSlot, Slot);
        end;
      end;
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
        else if RawSlotIndex(D.Name) < 0 then
        begin
          if VS.DeclarationKind = dkConst then
            Emit(opDeclareConst, AddName(D.Name))
          else
            Emit(opDeclareLet, AddName(D.Name));
        end;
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
  // Для let/const head первое per-iteration окружение создаётся сразу после
  // инициализатора, до первой проверки test; исходное head-окружение остаётся
  // доступным замыканиям из инициализатора.
  // EN: For a let/const head the first per-iteration environment is created
  // right after the initializer, before the first test; the original head
  // environment remains captured by initializer closures.
  if HasEnvScope then
    Emit(opRenewLexScope);
  EmitCompletionUndefined;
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
  if HasEnvScope then
    Ctx.ScopeDepth := FScopeDepth - 1
  else
    Ctx.ScopeDepth := FScopeDepth;
  Self.CompileStatement(ANode.Body);
  Ctx.ContinueTarget := Here;
  if HasEnvScope then
    Emit(opRenewLexScope);
  if ANode.Update <> nil then
  begin
    if not Self.TryCompileSlotUpdatePop(ANode.Update) then
    begin
      Self.CompileExpression(ANode.Update);
      Emit(opPop);
    end;
  end;
  Emit(opJump, TestStart);
  EndPC := Here;
  if JF >= 0 then
    Patch(JF, EndPC);
  if HasEnvScope then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  if HeadScopePushed then
    Self.PopBindingScope;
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
            if (FStrictExprDepth = 0) and
              not ((Length(Name) > 0) and (Name[1] = '#')) then
              Emit(opDupGetProp, AddName(Name))
            else
            begin
              Emit(opDup);
              Emit(opGetProp, AddName(Name));
            end;
          end;
        end
        else
        begin
          Emit(opLoadUndefined);
          Self.CompileExpression(Tag.Tag);
        end;
        Self.CompileTemplateObject(Tag);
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
            // Элемент массива — data-свойство; не меняем HomeObject функции,
            // скопированной из метода.
            // EN: An array element is a data property; do not alter the
            // HomeObject of a function copied from a method.
            Emit(opDefineFieldDyn);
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
          else if P.IsProtoSetter then
          begin
            // `__proto__: value` в object literal: вычислить value и
            // установить [[Prototype]] только если value Object или null.
            // EN: `__proto__: value` in object literal: evaluate value and set
            // [[Prototype]] only if value is an Object or null.
            Self.CompileExpression(P.Value);
            Emit(opSetObjectProto);
          end
          else if P.ObjKind = opkInit then
          begin
            Emit(opDup);
            if P.KeyExpr <> nil then
            begin
              Self.CompileExpression(P.KeyExpr);
              // ToPropertyKey вычисляется до value: side effects ключа не
              // должны зависеть от вычисления значения свойства.
              // EN: ToPropertyKey runs before value: key side effects must not
              // depend on property-value evaluation.
              Emit(opDestructToPropertyKey);
            end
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
              Emit(opInitPropDyn);
              Emit(opPop);
            end
            else
            begin
              if P.KeyExpr <> nil then
              begin
                Self.CompileExpression(P.Value);
                if Self.IsAnonymousFunctionDefinitionNode(P.Value) then
                  Emit(opSetFunctionNameUnder, 0);
              end
              else
                Self.CompileExpressionNamed(P.Value, P.KeyName);
              // Обычное data-свойство литерала не должно переписывать
              // HomeObject уже существующего метода (например {x: obj.m}).
              // EN: A plain literal data property must not overwrite the
              // HomeObject of an existing method (e.g. {x: obj.m}).
              Emit(opDefineFieldDyn);
            end;
          end
          else if P.KeyExpr <> nil then
          begin
            // Computed accessor: [Obj, Key, Fn] -> define_getter_dyn/setter_dyn.
            // EN: Computed accessor: [Obj, Key, Fn] -> define_getter_dyn/setter_dyn.
            Emit(opDup);
            Self.CompileExpression(P.KeyExpr);
            Emit(opDestructToPropertyKey);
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
    // `left` is nullish only for actual null/undefined, not [[IsHTMLDDA]]
    // objects (Abstract Equality special-case does not apply to `??`).
    Emit(opIsNullish);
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
  CompletionStore, StoreSlotPop, StrictAssign: Boolean;
  J1, J2, J3, JEnd: Integer;
begin
  StrictAssign := FProto.IsStrict or (FStrictExprDepth > 0);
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
      // GetThisBinding выполняется до вычисления ключа; GetSuperBase
      // фиксируется до RHS. ToPropertyKey примитивного ключа не имеет
      // наблюдаемых побочных эффектов, поэтому его можно выполнить вместе с
      // фиксацией base до RHS. Для object/function-ключа ToPropertyKey может
      // вызвать пользовательский toString/@@toPrimitive и должен выполняться
      // после RHS (opPutSuperPropDyn конвертирует сырой ключ после RHS).
      // EN: GetThisBinding runs before the key; GetSuperBase is frozen before
      // RHS. ToPropertyKey of a primitive key has no observable side effects,
      // so it can run together with base capture before RHS. For an
      // object/function key ToPropertyKey may invoke user code and must run
      // after RHS (opPutSuperPropDyn converts the raw key after RHS).
      if TJSMemberExpression(ANode.Left).Computed then
      begin
        Self.EmitCheckThis;
        Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
        Emit(opDup);
        Emit(opTypeOf);
        Emit(opLoadConst, AddValue(FHeap.NewString('object')));
        Emit(opStrictEq);
        J1 := Self.EmitJump(opJumpIfFalse);
        J2 := Self.EmitJump(opJump);
        Patch(J1, Here);
        Emit(opDup);
        Emit(opTypeOf);
        Emit(opLoadConst, AddValue(FHeap.NewString('function')));
        Emit(opStrictEq);
        J3 := Self.EmitJump(opJumpIfFalse);
        Patch(J2, Here);
        // Object/function key: defer ToPropertyKey until after RHS.
        Self.CompileExpression(ANode.Right);
        Emit(opPutSuperPropDyn);
        JEnd := Self.EmitJump(opJump);
        Patch(J3, Here);
        // Primitive key: arm SuperKeyPending to freeze GetSuperBase before
        // ToPropertyKey and RHS.
        Emit(opLoadThis);
        Emit(opPop);
        Emit(opDestructToPropertyKey);
        Self.CompileExpression(ANode.Right);
        Emit(opPutSuperPropDyn);
        Patch(JEnd, Here);
      end
      else
      begin
        Self.EmitCheckThis;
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
        CompletionStore := FCompletionStoreSlot;
        StoreSlotPop := FStoreSlotPop;
        FCompletionStoreSlot := False;
        FStoreSlotPop := False;
        try
          if ANode.Left.Parenthesized then
            Self.CompileExpression(ANode.Right)
          else
            Self.CompileExpressionNamed(ANode.Right, Name);
        finally
          FCompletionStoreSlot := CompletionStore;
          FStoreSlotPop := StoreSlotPop;
        end;
        if StoreSlotPop then
          Emit(opStoreSlotPop, Slot)
        else if CompletionStore then
        begin
          Emit(opStoreSlotCompletion, Slot);
          FCompletionEmitted := True;
        end
        else
          Emit(opStoreSlot, Slot);
      end
      else if (not FProto.HasDynamicScope) and (not StrictAssign) then
      begin
        // Без with/direct eval в sloppy окружение между LHS и записью не
        // меняется: reference-объект не нужен.
        // EN: Without with/direct eval in sloppy mode the environment between
        // LHS and write does not change: no Reference object is needed.
        if ANode.Left.Parenthesized then
          Self.CompileExpression(ANode.Right)
        else
          Self.CompileExpressionNamed(ANode.Right, Name);
        Emit(opStoreName, AddName(Name));
      end
      else if (not FProto.HasDynamicScope) and StrictAssign and
        (FGlobalObjectName <> '') then
      begin
        // Strict reference фиксируется до RHS (ловим unresolvable LHS, даже
        // если RHS создаст глобальное свойство). После RHS проверяем
        // HasProperty(globalObject, name): SetResolvedBindingId для jekGlobal
        // не проверяет наличие свойства, поэтому удалённое RHS свойство должно
        // дать ReferenceError. При отсутствии свойства используем opStoreName,
        // который в strict бросает ReferenceError для неразрешённого имени.
        // EN: The strict Reference is captured before RHS (catching an
        // unresolvable LHS even if RHS creates the global property). After RHS
        // HasProperty(globalObject, name) is checked: SetResolvedBindingId for
        // jekGlobal does not check property existence, so a property deleted by
        // RHS must throw ReferenceError. When absent, opStoreName throws
        // ReferenceError for an unresolved name in strict mode.
        Emit(opResolveRefName, AddName(Name));
        if ANode.Left.Parenthesized then
          Self.CompileExpression(ANode.Right)
        else
          Self.CompileExpressionNamed(ANode.Right, Name);
        Emit(opLoadConst, AddValue(FHeap.NewString(Name)));
        Emit(opLoadName, AddName(FGlobalObjectName));
        Emit(opIn);
        J1 := Self.EmitJump(opJumpIfFalse);
        Emit(opPutRefName);
        JEnd := Self.EmitJump(opJump);
        Patch(J1, Here);
        Emit(opSwap);
        Emit(opPop);
        Emit(opStoreName, AddName(Name));
        Patch(JEnd, Here);
      end
      else
      begin
        // Reference фиксируется до RHS: with/eval не должны перенацелить
        // запись, а strict обязан бросить ReferenceError для unresolvable
        // LHS ещё до вычисления RHS.
        // EN: Reference is fixed before RHS: with/eval must not retarget the
        // write, and strict mode must throw ReferenceError for an unresolvable
        // LHS before evaluating the RHS.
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
        Self.CompileMemberBaseForComputed(
          TJSMemberExpression(ANode.Left).ObjectExpr);
        Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
        // ToPropertyKey выполняется в opPutPropDyn после RHS (и после
        // ToObject(base) для null/undefined), как требует порядок Assignment.
        // EN: ToPropertyKey runs in opPutPropDyn after RHS (and after
        // ToObject(base) for null/undefined), matching Assignment order.
        Self.CompileExpression(ANode.Right);
        Emit(opPutPropDyn);
      end
      else
      begin
        Name := TJSIdentifier(TJSMemberExpression(ANode.Left).PropertyExpr).Name;
        Self.CompileExpression(TJSMemberExpression(ANode.Left).ObjectExpr);
        Self.CompileExpression(ANode.Right);
        if (Length(Name) > 0) and (Name[1] = '#') then
          Self.EmitPrivatePut(Name, ANode.Line, ANode.Column)
        else
          Emit(opPutProp, AddName(Name));
      end;
    end
    else if ANode.Left.Kind = nkCall then
    begin
      if FProto.IsStrict or (FStrictExprDepth > 0) then
        raise EJSCompileError.Create('invalid assignment target',
          ANode.Line, ANode.Column);
      Self.EmitInvalidCallAssignmentTarget(ANode.Left);
      Exit;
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
      Emit(opLoadThis);
      Emit(opPop);
      Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
      Emit(opDestructToPropertyKey);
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
      CompletionStore := FCompletionStoreSlot;
      StoreSlotPop := FStoreSlotPop;
      FCompletionStoreSlot := False;
      FStoreSlotPop := False;
      try
        Self.CompileExpression(ANode.Right);
      finally
        FCompletionStoreSlot := CompletionStore;
        FStoreSlotPop := StoreSlotPop;
      end;
      Emit(Op);
      if StoreSlotPop then
        Emit(opStoreSlotPop, Slot)
      else if CompletionStore then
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
      Self.CompileMemberBaseForComputed(
        TJSMemberExpression(ANode.Left).ObjectExpr);
      Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
      Emit(opDestructToPropertyKey);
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
        Self.EmitPrivateGet(Name, ANode.Line, ANode.Column);
        Self.CompileExpression(ANode.Right);
        Emit(Op);
        Self.EmitPrivatePut(Name, ANode.Line, ANode.Column);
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
  else if ANode.Left.Kind = nkCall then
  begin
    if FProto.IsStrict or (FStrictExprDepth > 0) then
      raise EJSCompileError.Create('invalid assignment target',
        ANode.Line, ANode.Column);
    Self.EmitInvalidCallAssignmentTarget(ANode.Left);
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
  CompletionStore: Boolean;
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
      Emit(opIsNullish);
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
      CompletionStore := FCompletionStoreSlot;
      FCompletionStoreSlot := False;
      try
        if ANode.Left.Parenthesized then
          Self.CompileExpression(ANode.Right)
        else
          Self.CompileExpressionNamed(ANode.Right, Name);
      finally
        FCompletionStoreSlot := CompletionStore;
      end;
      if CompletionStore then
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
      if ANode.Left.Parenthesized then
        Self.CompileExpression(ANode.Right)
      else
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
    if ANode.Left.Parenthesized then
      Self.CompileExpression(ANode.Right)
    else
      Self.CompileExpressionNamed(ANode.Right, Name);
    Emit(opPutRefName);
    JEnd := Self.EmitJump(opJump);
    Patch(JKeep, Here);
    Emit(opSwap);
    Emit(opPop);
    Patch(JEnd, Here);
    Exit;
  end;
  if ANode.Left.Kind = nkCall then
  begin
    if FProto.IsStrict or (FStrictExprDepth > 0) then
      raise EJSCompileError.Create('invalid assignment target',
        ANode.Line, ANode.Column);
    Self.EmitInvalidCallAssignmentTarget(ANode.Left);
    Exit;
  end;
  if ANode.Left.Kind <> nkMember then
    raise EJSCompileError.Create('unsupported assignment target',
      ANode.Line, ANode.Column);
  if TJSMemberExpression(ANode.Left).ObjectExpr.Kind = nkSuper then
  begin
    if TJSMemberExpression(ANode.Left).Computed then
    begin
      Emit(opLoadThis);
      Emit(opPop);
      Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
      Emit(opDestructToPropertyKey);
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
    Self.CompileMemberBaseForComputed(
      TJSMemberExpression(ANode.Left).ObjectExpr);
    Self.CompileExpression(TJSMemberExpression(ANode.Left).PropertyExpr);
    // Однократный ToPropertyKey: get и put используют уже примитивный ключ,
    // поэтому toString ключа не вызывается дважды.
    // EN: A single ToPropertyKey: get and put use the primitive key already,
    // so the key's toString is not called twice.
    Emit(opDestructToPropertyKey);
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
    Self.EmitPrivateGet(Name, ANode.Line, ANode.Column)
  else
    Emit(opGetProp, AddName(Name));
  EmitLogicalTest;
  Emit(opPop);
  Self.CompileExpression(ANode.Right);
  if (Length(Name) > 0) and (Name[1] = '#') then
    Self.EmitPrivatePut(Name, ANode.Line, ANode.Column)
  else
    Emit(opPutProp, AddName(Name));
  JEnd := Self.EmitJump(opJump);
  Patch(JKeep, Here);
  Emit(opSwap);
  Emit(opPop);
  Patch(JEnd, Here);
end;

// Оптимизация discarded-результата ++/-- над локальным слотом: при
// FTrackCompletion=False expression statement и for-update не нуждаются в
// значении обновления, поэтому эмитится opIncSlotPop/opDecSlotPop без Push.
// EN: Discarded-result optimization for ++/-- on a local slot: with
// FTrackCompletion=False an expression statement and for-update do not need the
// update value, so emit opIncSlotPop/opDecSlotPop without Push.
function TJSCompiler.TryCompileSlotUpdatePop(ANode: TJSNode): Boolean;
var
  Name: UnicodeString;
  Slot: Integer;
begin
  Result := False;
  if FTrackCompletion or (ANode = nil) or (ANode.Kind <> nkUpdate) then
    Exit;
  if TJSUpdateExpression(ANode).Argument.Kind <> nkIdentifier then
    Exit;
  Name := TJSIdentifier(TJSUpdateExpression(ANode).Argument).Name;
  Slot := SlotIndex(Name);
  if Slot < 0 then
    Exit;
  if Name = 'arguments' then
    Self.NoteArgumentsUse;
  if TJSUpdateExpression(ANode).Op = '++' then
    Emit(opIncSlotPop, Slot)
  else
    Emit(opDecSlotPop, Slot);
  Result := True;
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
        // ToNumeric без unary plus: opInc/opDec корректно работают и с
        // BigInt, тогда как opPos бросает TypeError на BigInt.
        // EN: ToNumeric without unary plus: opInc/opDec also handle BigInt,
        // whereas opPos throws TypeError on BigInt.
        Emit(IncOp);
        Emit(opDup);
        if IncOp = opInc then
          Emit(opDec)
        else
          Emit(opInc);
        Emit(opSwap);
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
        Emit(opLoadThis);
        Emit(opPop);
        Self.CompileExpression(TJSMemberExpression(ANode.Argument).PropertyExpr);
        Emit(opDestructToPropertyKey);
        Emit(opDup);
        Emit(opLoadSuperPropDyn);
        if ANode.Prefix then
        begin
          Emit(IncOp);
          Emit(opPutSuperPropDyn);
        end
        else
        begin
          Emit(IncOp);
          Emit(opDup);
          if IncOp = opInc then
            Emit(opDec)
          else
            Emit(opInc);
          Emit(opSwap);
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
          Emit(IncOp);
          Emit(opDup);
          if IncOp = opInc then
            Emit(opDec)
          else
            Emit(opInc);
          Emit(opSwap);
          Emit(opPutSuperProp, AddName(Name));
          Emit(opPop);
        end;
      end;
      Exit;
    end;
    if TJSMemberExpression(ANode.Argument).Computed then
    begin
      Self.CompileMemberBaseForComputed(
        TJSMemberExpression(ANode.Argument).ObjectExpr);
      Self.CompileExpression(TJSMemberExpression(ANode.Argument).PropertyExpr);
      Emit(opDestructToPropertyKey);
      Emit(opDup2);
      Emit(opGetPropDyn);
      if ANode.Prefix then
      begin
        Emit(IncOp);
        Emit(opPutPropDyn);
      end
      else
      begin
        Emit(IncOp);
        Emit(opDup);
        if IncOp = opInc then
          Emit(opDec)
        else
          Emit(opInc);
        Emit(opSwap);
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
      Self.EmitPrivateGet(Name, ANode.Line, ANode.Column);
      if ANode.Prefix then
      begin
        Emit(IncOp);
        Self.EmitPrivatePut(Name, ANode.Line, ANode.Column);
      end
      else
      begin
        // [obj, old] -> [obj, new, oldNumeric] -> [oldNumeric, obj, new];
        // put оставляет old, pop убирает new.
        // EN: put leaves old, pop removes new.
        Emit(IncOp);
        Emit(opDup);
        if IncOp = opInc then
          Emit(opDec)
        else
          Emit(opInc);
        Emit(opSwap);
        Emit(opSwapUnder);
        Self.EmitPrivatePut(Name, ANode.Line, ANode.Column);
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
        Emit(IncOp);
        Emit(opDup);
        if IncOp = opInc then
          Emit(opDec)
        else
          Emit(opInc);
        Emit(opSwap);
        Emit(opSwapUnder);
        Emit(opPutProp, AddName(Name));
        Emit(opPop);
      end;
    end;
    Exit;
  end;
  if ANode.Argument.Kind = nkCall then
  begin
    if FProto.IsStrict or (FStrictExprDepth > 0) then
      raise EJSCompileError.Create('invalid update target', ANode.Line,
        ANode.Column);
    Self.EmitInvalidCallAssignmentTarget(ANode.Argument);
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
      if (FStrictExprDepth = 0) and
        not ((Length(Name) > 0) and (Name[1] = '#')) then
        Emit(opDupGetProp, AddName(Name))
      else
      begin
        Emit(opDup);
        if (Length(Name) > 0) and (Name[1] = '#') then
          Self.EmitPrivateGet(Name, ANode.Line, ANode.Column)
        else
          Emit(opGetProp, AddName(Name));
      end;
    end;
  end
  else
  begin
    if (ANode.Callee <> nil) and (ANode.Callee.Kind = nkIdentifier) then
    begin
      Name := TJSIdentifier(ANode.Callee).Name;
      if Name = 'eval' then
      begin
        CallOp := opCallEval;
        // Прямой eval может обратиться к arguments без явного identifier.
        // EN: Direct eval may access arguments without explicit identifier.
        NoteArgumentsUse;
      end;
      // Identifier-call через with передаёт with-объект как this.
      // EN: An identifier call through with passes the with object as this.
      Self.EmitIdentifierCallCallee(Name);
    end
    else
    begin
      Emit(opLoadUndefined);
      Self.CompileExpression(ANode.Callee);
    end;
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
  Tag: TJSTaggedTemplateExpression;
  Seq: TJSSequenceExpression;
begin
  Result := False;
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkCall:
      begin
        C := TJSCallExpression(ANode);
        if JSHasOptionalChain(C) or ArgsHaveSpread(C.Arguments) then
          Exit;
        if (C.Callee <> nil) and
          ((C.Callee.Kind = nkSuper) or
           ((C.Callee.Kind = nkMember) and
            (TJSMemberExpression(C.Callee).ObjectExpr.Kind = nkSuper))) then
          Exit;
        // Идентификатор с именем eval может быть связан с обычной функцией
        // (локальная/глобальная/with-переменная); VM различает встроенный
        // %eval% и в этом случае выполняет обычный tail call.
        // EN: An identifier named eval may bind a regular function
        // (local/global/with); the VM distinguishes built-in %eval% and
        // performs a normal tail call otherwise.
        Result := True;
      end;
    nkTaggedTemplate:
      begin
        Tag := TJSTaggedTemplateExpression(ANode);
        if (Tag.Tag = nil) or JSHasOptionalChain(Tag.Tag) then
          Exit;
        if (Tag.Tag.Kind = nkSuper) or
          ((Tag.Tag.Kind = nkMember) and
           (TJSMemberExpression(Tag.Tag).ObjectExpr.Kind = nkSuper)) then
          Exit;
        Result := True;
      end;
    nkSequence:
      begin
        Seq := TJSSequenceExpression(ANode);
        if Seq.Expressions.Count > 0 then
          Result := Self.IsTailCallCandidate(
            Seq.Expressions.NodeAt(Seq.Expressions.Count - 1));
      end;
    nkConditional:
      Result := Self.IsTailCallCandidate(
        TJSConditionalExpression(ANode).Consequent) or
        Self.IsTailCallCandidate(TJSConditionalExpression(ANode).Alternate);
    nkLogical:
      Result := Self.IsTailCallCandidate(
        TJSLogicalExpression(ANode).Right);
  end;
end;

// Компилирует выражение в tail-позиции: Sequence/Conditional/Logical
// рекурсивно разбираются, а вызов/tagged template в хвосте становится
// opTailCall; не-вызов завершает кадр обычным opReturn.
// EN: Compiles an expression in tail position: Sequence/Conditional/Logical
// are decomposed recursively, while a tail call/tagged template becomes
// opTailCall; non-call leaves finish the frame with a normal opReturn.
procedure TJSCompiler.CompileTailExpression(ANode: TJSNode);
var
  I, JF: Integer;
  Seq: TJSSequenceExpression;
  Log: TJSLogicalExpression;
  Cond: TJSConditionalExpression;
begin
  if ANode = nil then
  begin
    Emit(opLoadUndefined);
    Emit(opReturn, 0);
    Exit;
  end;
  case ANode.Kind of
    nkCall:
      begin
        if Self.IsTailCallCandidate(ANode) then
          Self.CompileTailCall(TJSCallExpression(ANode))
        else
        begin
          Self.CompileExpression(ANode);
          Emit(opReturn, 1);
        end;
      end;
    nkTaggedTemplate:
      begin
        if Self.IsTailCallCandidate(ANode) then
          Self.CompileTailTaggedTemplate(
            TJSTaggedTemplateExpression(ANode))
        else
        begin
          Self.CompileExpression(ANode);
          Emit(opReturn, 1);
        end;
      end;
    nkSequence:
      begin
        Seq := TJSSequenceExpression(ANode);
        for I := 0 to Seq.Expressions.Count - 2 do
        begin
          Self.CompileExpression(Seq.Expressions.NodeAt(I));
          Emit(opPop);
        end;
        if Seq.Expressions.Count > 0 then
          Self.CompileTailExpression(
            Seq.Expressions.NodeAt(Seq.Expressions.Count - 1))
        else
        begin
          Emit(opLoadUndefined);
          Emit(opReturn, 0);
        end;
      end;
    nkLogical:
      begin
        Log := TJSLogicalExpression(ANode);
        Self.CompileExpression(Log.Left);
        Emit(opDup);
        if Log.Op = '&&' then
          JF := Self.EmitJump(opJumpIfFalse)
        else if Log.Op = '??' then
        begin
          Emit(opIsNullish);
          JF := Self.EmitJump(opJumpIfFalse);
        end
        else
          JF := Self.EmitJump(opJumpIfTrue);
        // Ветка вычисления правого операнда: левое значение снимается,
        // правый операнд компилируется в tail-позиции.
        // EN: Right-operand branch: drop the left value and compile the right
        // operand in tail position.
        Emit(opPop);
        Self.CompileTailExpression(Log.Right);
        Patch(JF, Here);
        // Short-circuit ветка возвращает левое значение.
        // EN: The short-circuit branch returns the left value.
        Emit(opReturn, 1);
      end;
    nkConditional:
      begin
        Cond := TJSConditionalExpression(ANode);
        Self.CompileExpression(Cond.Test);
        JF := Self.EmitJump(opJumpIfFalse);
        Self.CompileTailExpression(Cond.Consequent);
        Patch(JF, Here);
        Self.CompileTailExpression(Cond.Alternate);
      end;
  else
    begin
      Self.CompileExpression(ANode);
      Emit(opReturn, 1);
    end;
  end;
end;

procedure TJSCompiler.CompileTailCall(ANode: TJSCallExpression);
var
  ArgCount: Integer;
  Name: UnicodeString;
begin
  // Direct eval в хвостовой позиции по-прежнему может обращаться к
  // arguments: отмечаем использование до генерации кадра.
  // EN: Direct eval in tail position can still access arguments: mark its use
  // before frame generation.
  if (ANode.Callee <> nil) and (ANode.Callee.Kind = nkIdentifier) and
    (TJSIdentifier(ANode.Callee).Name = 'eval') then
    Self.NoteArgumentsUse;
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
      if (FStrictExprDepth = 0) and
        not ((Length(Name) > 0) and (Name[1] = '#')) then
        Emit(opDupGetProp, AddName(Name))
      else
      begin
        Emit(opDup);
        if (Length(Name) > 0) and (Name[1] = '#') then
          Self.EmitPrivateGet(Name, ANode.Line, ANode.Column)
        else
          Emit(opGetProp, AddName(Name));
      end;
    end;
  end
  else
  begin
    if (ANode.Callee <> nil) and (ANode.Callee.Kind = nkIdentifier) then
    begin
      Name := TJSIdentifier(ANode.Callee).Name;
      Self.EmitIdentifierCallCallee(Name);
    end
    else
    begin
      Emit(opLoadUndefined);
      Self.CompileExpression(ANode.Callee);
    end;
  end;
  ArgCount := ANode.Arguments.Count;
  Self.CompileArguments(ANode.Arguments);
  Emit(opTailCall, ArgCount);
end;

// Tagged template в tail-позиции: template object идёт первым аргументом,
// затем substitutions; вызов выполняется через opTailCall.
// EN: Tagged template in tail position: the template object is the first
// argument, then substitutions; the call uses opTailCall.
procedure TJSCompiler.CompileTailTaggedTemplate(
  ANode: TJSTaggedTemplateExpression);
var
  Name: UnicodeString;
  I: Integer;
begin
  if (ANode.Tag <> nil) and (ANode.Tag.Kind = nkMember) then
  begin
    if TJSMemberExpression(ANode.Tag).Computed then
    begin
      Self.CompileExpression(TJSMemberExpression(ANode.Tag).ObjectExpr);
      Emit(opDup);
      Self.CompileExpression(TJSMemberExpression(ANode.Tag).PropertyExpr);
      Emit(opGetPropDyn);
    end
    else
    begin
      Name := TJSIdentifier(TJSMemberExpression(ANode.Tag).PropertyExpr).Name;
      Self.CompileExpression(TJSMemberExpression(ANode.Tag).ObjectExpr);
      if (FStrictExprDepth = 0) and
        not ((Length(Name) > 0) and (Name[1] = '#')) then
        Emit(opDupGetProp, AddName(Name))
      else
      begin
        Emit(opDup);
        if (Length(Name) > 0) and (Name[1] = '#') then
          Self.EmitPrivateGet(Name, ANode.Line, ANode.Column)
        else
          Emit(opGetProp, AddName(Name));
      end;
    end;
  end
  else
  begin
    if (ANode.Tag <> nil) and (ANode.Tag.Kind = nkIdentifier) then
    begin
      Name := TJSIdentifier(ANode.Tag).Name;
      Self.EmitIdentifierCallCallee(Name);
    end
    else
    begin
      Emit(opLoadUndefined);
      Self.CompileExpression(ANode.Tag);
    end;
  end;
  Self.CompileTemplateObject(ANode);
  for I := 0 to ANode.Template.Expressions.Count - 1 do
    Self.CompileExpression(ANode.Template.Expressions.NodeAt(I));
  Emit(opTailCall, 1 + ANode.Template.Expressions.Count);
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

// Компилирует объект вычисляемого member-доступа (`obj.Name[index]`).
// Если объект сам является member-выражением, используется специальный
// opcode, который на host-wrapper-е с индексированным свойством возвращает
// внутренний TJSIndexedPropertyRef, а на обычном объекте — обычное значение.
// EN: Compiles the object of a computed member access (`obj.Name[index]`).
// When the object is itself a member expression, a special opcode returns the
// internal TJSIndexedPropertyRef on a host wrapper with an indexed property,
// or the ordinary value on a normal object.
procedure TJSCompiler.CompileMemberBaseForComputed(ANode: TJSNode);
var
  M: TJSMemberExpression;
  Name: UnicodeString;
begin
  if (ANode <> nil) and (ANode.Kind = nkMember) and
    (not JSHasOptionalChain(ANode)) then
  begin
    M := TJSMemberExpression(ANode);
    if (M.ObjectExpr <> nil) and (M.ObjectExpr.Kind <> nkSuper) then
    begin
      if not M.Computed then
      begin
        Name := TJSIdentifier(M.PropertyExpr).Name;
        if (Length(Name) = 0) or (Name[1] <> '#') then
        begin
          Self.CompileExpression(M.ObjectExpr);
          Emit(opGetIndexedBaseProp, AddName(Name));
          Exit;
        end;
      end
      else
      begin
        Self.CompileExpression(M.ObjectExpr);
        Self.CompileExpression(M.PropertyExpr);
        Emit(opGetIndexedBasePropDyn);
        Exit;
      end;
    end;
  end;
  Self.CompileExpression(ANode);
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
      // GetThisBinding проверяется до вычисления ключа super[expr].
      // EN: GetThisBinding is checked before evaluating the super[expr] key.
      Emit(opLoadThis);
      Emit(opPop);
      Self.CompileExpression(ANode.PropertyExpr);
      Emit(opDestructToPropertyKey);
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
  if ANode.Computed then
  begin
    Self.CompileMemberBaseForComputed(ANode.ObjectExpr);
    Self.CompileExpression(ANode.PropertyExpr);
    Emit(opGetPropDyn);
  end
  else
  begin
    Self.CompileExpression(ANode.ObjectExpr);
    Name := TJSIdentifier(ANode.PropertyExpr).Name;
    if (Length(Name) > 0) and (Name[1] = '#') then
      Self.EmitPrivateGet(Name, ANode.Line, ANode.Column)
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
  if (ACallee <> nil) and (ACallee.Kind = nkIdentifier) then
  begin
    Self.EmitIdentifierCallCallee(TJSIdentifier(ACallee).Name);
  end
  else
  begin
    Emit(opLoadUndefined);
    Self.CompileExpression(ACallee);
  end;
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
      Emit(opIsNullish);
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
          Self.EmitPrivateGet(Name, ANode.Line, ANode.Column)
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
          Self.EmitPrivateGet(Name, ANode.Line, ANode.Column)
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
      Emit(opIsNullish);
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
    if TJSMemberExpression(ANode).ObjectExpr.Kind = nkSuper then
    begin
      // delete super.x: GetThisBinding (ReferenceError если this не
      // инициализирован), затем ReferenceError. Для computed-формы Expression
      // вычисляется до броска, но ToPropertyKey не выполняется: delete
      // super-reference бросает ReferenceError раньше ToPropertyKey.
      // EN: delete super.x: GetThisBinding (ReferenceError if this is
      // uninitialized), then ReferenceError. For the computed form Expression
      // is evaluated before the throw, but ToPropertyKey is not performed:
      // deleting a super reference throws ReferenceError before ToPropertyKey.
      Self.EmitCheckThis;
      if TJSMemberExpression(ANode).Computed then
      begin
        Self.CompileExpression(TJSMemberExpression(ANode).PropertyExpr);
        Emit(opPop);
      end;
      Emit(opThrowSuperDelete);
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
// Рекурсивно собирает все tagged-template site в AST (включая вложенные
// функции и классы) до компиляции: template object кешируется per-realm по
// site, поэтому скрытая переменная объявляется один раз в корневом env.
// EN: Recursively collects all tagged-template sites in the AST (including
// nested functions and classes) before compilation: the template object is
// cached per realm by site, so the hidden variable is declared once in the
// root env.
procedure TJSCompiler.CollectTemplateSiteList(ANodes: TJSNodeList;
  AList: TList);
var
  I: Integer;
begin
  if ANodes = nil then
    Exit;
  for I := 0 to ANodes.Count - 1 do
    Self.CollectTemplateSites(ANodes.NodeAt(I), AList);
end;

procedure TJSCompiler.CollectTemplateSites(ANode: TJSNode; AList: TList);
var
  I: Integer;
  Entry: TTemplateSiteEntry;
  Fn: TJSFunctionNode;
  Cl: TJSClassNode;
  El: TJSClassElement;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkTaggedTemplate:
      begin
        Entry := TTemplateSiteEntry.Create;
        Entry.Node := ANode;
        Entry.Name := UnicodeString('$tpl#') +
          UnicodeString(IntToStr(FHeap.NewPrivateId));
        AList.Add(Pointer(Entry));
        Self.CollectTemplateSites(TJSTaggedTemplateExpression(ANode).Tag,
          AList);
        Self.CollectTemplateSites(TJSTaggedTemplateExpression(ANode).Template,
          AList);
      end;
    nkProgram:
      Self.CollectTemplateSiteList(TJSProgram(ANode).Body, AList);
    nkBlock:
      Self.CollectTemplateSiteList(TJSBlockStatement(ANode).Body, AList);
    nkVariableDeclarator:
      begin
        Self.CollectTemplateSites(TJSVariableDeclarator(ANode).Target, AList);
        Self.CollectTemplateSites(TJSVariableDeclarator(ANode).Init, AList);
      end;
    nkVarStatement:
      Self.CollectTemplateSiteList(TJSVariableStatement(ANode).Declarations,
        AList);
    nkExpressionStatement:
      Self.CollectTemplateSites(TJSExpressionStatement(ANode).Expression,
        AList);
    nkIf:
      begin
        Self.CollectTemplateSites(TJSIfStatement(ANode).Test, AList);
        Self.CollectTemplateSites(TJSIfStatement(ANode).Consequent, AList);
        Self.CollectTemplateSites(TJSIfStatement(ANode).Alternate, AList);
      end;
    nkWhile:
      begin
        Self.CollectTemplateSites(TJSWhileStatement(ANode).Test, AList);
        Self.CollectTemplateSites(TJSWhileStatement(ANode).Body, AList);
      end;
    nkDoWhile:
      begin
        Self.CollectTemplateSites(TJSDoWhileStatement(ANode).Body, AList);
        Self.CollectTemplateSites(TJSDoWhileStatement(ANode).Test, AList);
      end;
    nkFor:
      begin
        Self.CollectTemplateSites(TJSForStatement(ANode).Init, AList);
        Self.CollectTemplateSites(TJSForStatement(ANode).Test, AList);
        Self.CollectTemplateSites(TJSForStatement(ANode).Update, AList);
        Self.CollectTemplateSites(TJSForStatement(ANode).Body, AList);
      end;
    nkForIn:
      begin
        Self.CollectTemplateSites(TJSForInStatement(ANode).Left, AList);
        Self.CollectTemplateSites(TJSForInStatement(ANode).Right, AList);
        Self.CollectTemplateSites(TJSForInStatement(ANode).Body, AList);
      end;
    nkReturn:
      Self.CollectTemplateSites(TJSReturnStatement(ANode).Argument, AList);
    nkThrow:
      Self.CollectTemplateSites(TJSThrowStatement(ANode).Argument, AList);
    nkSwitch:
      begin
        Self.CollectTemplateSites(TJSSwitchStatement(ANode).Discriminant,
          AList);
        Self.CollectTemplateSiteList(TJSSwitchStatement(ANode).Cases, AList);
      end;
    nkSwitchCase:
      begin
        Self.CollectTemplateSites(TJSSwitchCase(ANode).Test, AList);
        Self.CollectTemplateSiteList(TJSSwitchCase(ANode).Statements, AList);
      end;
    nkTry:
      begin
        Self.CollectTemplateSites(TJSTryStatement(ANode).Block, AList);
        Self.CollectTemplateSites(TJSTryStatement(ANode).CatchTarget, AList);
        Self.CollectTemplateSites(TJSTryStatement(ANode).CatchBlock, AList);
        Self.CollectTemplateSites(TJSTryStatement(ANode).FinallyBlock, AList);
      end;
    nkWith:
      Self.CollectTemplateSites(TJSWithStatement(ANode).Body, AList);
    nkLabeled:
      Self.CollectTemplateSites(TJSLabeledStatement(ANode).Body, AList);
    nkFunction:
      begin
        Fn := TJSFunctionNode(ANode);
        Self.CollectTemplateSiteList(Fn.Params, AList);
        Self.CollectTemplateSites(Fn.Body, AList);
      end;
    nkClass:
      begin
        Cl := TJSClassNode(ANode);
        Self.CollectTemplateSites(Cl.SuperClass, AList);
        for I := 0 to Cl.Elements.Count - 1 do
        begin
          El := TJSClassElement(Cl.Elements.NodeAt(I));
          Self.CollectTemplateSites(El.KeyExpr, AList);
          Self.CollectTemplateSites(El.Value, AList);
          Self.CollectTemplateSites(El.FieldInit, AList);
          Self.CollectTemplateSites(El.BodyBlock, AList);
        end;
      end;
    nkProperty:
      begin
        Self.CollectTemplateSites(TJSPropertyNode(ANode).KeyExpr, AList);
        Self.CollectTemplateSites(TJSPropertyNode(ANode).Value, AList);
      end;
    nkArrayLiteral:
      Self.CollectTemplateSiteList(TJSArrayLiteral(ANode).Elements, AList);
    nkObjectLiteral:
      Self.CollectTemplateSiteList(TJSObjectLiteral(ANode).Properties, AList);
    nkSequence:
      Self.CollectTemplateSiteList(TJSSequenceExpression(ANode).Expressions,
        AList);
    nkUnary:
      Self.CollectTemplateSites(TJSUnaryExpression(ANode).Argument, AList);
    nkBinary:
      begin
        Self.CollectTemplateSites(TJSBinaryExpression(ANode).Left, AList);
        Self.CollectTemplateSites(TJSBinaryExpression(ANode).Right, AList);
      end;
    nkLogical:
      begin
        Self.CollectTemplateSites(TJSLogicalExpression(ANode).Left, AList);
        Self.CollectTemplateSites(TJSLogicalExpression(ANode).Right, AList);
      end;
    nkAssignment:
      begin
        Self.CollectTemplateSites(TJSAssignmentExpression(ANode).Left, AList);
        Self.CollectTemplateSites(TJSAssignmentExpression(ANode).Right, AList);
      end;
    nkConditional:
      begin
        Self.CollectTemplateSites(TJSConditionalExpression(ANode).Test, AList);
        Self.CollectTemplateSites(TJSConditionalExpression(ANode).Consequent,
          AList);
        Self.CollectTemplateSites(TJSConditionalExpression(ANode).Alternate,
          AList);
      end;
    nkUpdate:
      Self.CollectTemplateSites(TJSUpdateExpression(ANode).Argument, AList);
    nkCall:
      begin
        Self.CollectTemplateSites(TJSCallExpression(ANode).Callee, AList);
        Self.CollectTemplateSiteList(TJSCallExpression(ANode).Arguments,
          AList);
      end;
    nkNew:
      begin
        Self.CollectTemplateSites(TJSNewExpression(ANode).Callee, AList);
        Self.CollectTemplateSiteList(TJSNewExpression(ANode).Arguments, AList);
      end;
    nkMember:
      begin
        Self.CollectTemplateSites(TJSMemberExpression(ANode).ObjectExpr,
          AList);
        Self.CollectTemplateSites(TJSMemberExpression(ANode).PropertyExpr,
          AList);
      end;
    nkSpread:
      Self.CollectTemplateSites(TJSSpreadExpression(ANode).Argument, AList);
    nkPrivateIn:
      Self.CollectTemplateSites(TJSPrivateInExpression(ANode).ObjectExpr,
        AList);
    nkTemplate:
      Self.CollectTemplateSiteList(TJSTemplateLiteral(ANode).Expressions,
        AList);
    nkYield:
      Self.CollectTemplateSites(TJSYieldExpression(ANode).Argument, AList);
    nkAwait:
      Self.CollectTemplateSites(TJSAwaitExpression(ANode).Argument, AList);
    nkImportExpression:
      begin
        Self.CollectTemplateSites(TJSImportExpression(ANode).Source, AList);
        Self.CollectTemplateSites(TJSImportExpression(ANode).Options, AList);
      end;
    nkExportNamed, nkExportDefault:
      begin
        Self.CollectTemplateSites(TJSExportDeclaration(ANode).Declaration,
          AList);
        Self.CollectTemplateSites(TJSExportDeclaration(ANode).DefaultExpr,
          AList);
      end;
  end;
end;

procedure TJSCompiler.PrepareTemplateSites(ABody: TJSNodeList);
begin
  Self.CollectTemplateSiteList(ABody, FTemplateSites);
end;

procedure TJSCompiler.ShareTemplateSites(ACompiler: TJSCompiler);
begin
  if (ACompiler = nil) or (ACompiler = Self) then
    Exit;
  if ACompiler.FOwnsTemplateSites then
  begin
    // Дочерний compiler только что создан с пустым списком.
    // EN: The child compiler was just created with an empty list.
    ACompiler.FTemplateSites.Free;
  end;
  ACompiler.FTemplateSites := Self.FTemplateSites;
  ACompiler.FOwnsTemplateSites := False;
end;

procedure TJSCompiler.EmitTemplateDecls;
var
  I: Integer;
  E: TTemplateSiteEntry;
begin
  for I := 0 to FTemplateSites.Count - 1 do
  begin
    E := TTemplateSiteEntry(FTemplateSites[I]);
    Emit(opDeclareLet, AddName(E.Name));
    Emit(opLoadUndefined);
    Emit(opInitializeName, AddName(E.Name));
  end;
end;

function TJSCompiler.TemplateSiteName(ANode: TJSNode): UnicodeString;
var
  I: Integer;
  E: TTemplateSiteEntry;
begin
  for I := 0 to FTemplateSites.Count - 1 do
  begin
    E := TTemplateSiteEntry(FTemplateSites[I]);
    if E.Node = ANode then
      Exit(E.Name);
  end;
  Result := '';
end;

// Создаёт или переиспользует заморожённый template object для конкретного
// parse-node site: [[TemplateMap]] realms-эквивалент через скрытую lexical
// переменную, живущую в корневом env компиляции.
// EN: Creates or reuses the frozen template object for a particular parse-node
// site: a realm [[TemplateMap]] equivalent via a hidden lexical variable in the
// root environment of the compilation.
procedure TJSCompiler.CompileTemplateObject(ATag: TJSTaggedTemplateExpression);
var
  Name: UnicodeString;
  JF, JEnd: Integer;
begin
  Name := Self.TemplateSiteName(ATag);
  if Name = '' then
  begin
    // Fallback без root-подготовки (debug expression).
    // EN: Fallback without root preparation (debug expression).
    Self.CompileTemplateArray(ATag.Template.Quasis);
    Emit(opDup);
    Emit(opLoadConst, AddValue(FHeap.NewString('raw')));
    Self.CompileTemplateArray(ATag.Template.Raws);
    Emit(opFreezeObject);
    // raw — non-enumerable data property; opFreezeObject затем делает её
    // non-writable/non-configurable вместе с template object.
    // EN: raw is a non-enumerable data property; opFreezeObject then makes it
    // non-writable/non-configurable together with the template object.
    Emit(opDefineMethodDyn);
    Emit(opFreezeObject);
    Exit;
  end;
  Emit(opLoadName, AddName(Name));
  Emit(opDup);
  Emit(opLoadUndefined);
  Emit(opStrictEq);
  JF := Self.EmitJump(opJumpIfFalse);
  // Стек: [cached] на обеих ветках после слияния.
  // EN: Stack: [cached] on both branches after merge.
  Emit(opPop);
  Self.CompileTemplateArray(ATag.Template.Quasis);
  Emit(opDup);
  Emit(opLoadConst, AddValue(FHeap.NewString('raw')));
  Self.CompileTemplateArray(ATag.Template.Raws);
  Emit(opFreezeObject);
  Emit(opDefineMethodDyn);
  Emit(opFreezeObject);
  Emit(opDup);
  Emit(opStoreName, AddName(Name));
  Emit(opPop);
  JEnd := Self.EmitJump(opJump);
  Patch(JF, Here);
  Patch(JEnd, Here);
end;

procedure TJSCompiler.CompileTemplateArray(AParts: TJSStringPartList);
var
  I: Integer;
  Part: TJSStringPart;
begin
  Emit(opNewArray);
  for I := 0 to AParts.Count - 1 do
  begin
    Emit(opDup);
    Part := AParts.PartAt(I);
    if Part.IsUndefined then
      Emit(opLoadUndefined)
    else
      Emit(opLoadConst, AddValue(FHeap.NewString(Part.Text)));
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
procedure TJSCompiler.CompileTry(ANode: TJSTryStatement; ASynthetic: Boolean = False);
var
  TryStart, CatchStart, FinallyStart, HandlerStart, AfterPC, JmpNormal, JmpOver: Integer;
  TryId: Integer;
  CatchName, CompSaved: UnicodeString;
  Names, CatchScopeNames: TJSNameList;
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
  // TryStatement применяет UpdateEmpty к результату try/catch, поэтому
  // пустой try/catch не должен сохранять completion предыдущего оператора.
  // Синтетический try/finally для using — не настоящий TryStatement: его
  // completion должен совпадать с обёрнутым statement list.
  // EN: TryStatement applies UpdateEmpty to the try/catch result, so an empty
  // try/catch must not keep the previous statement's completion. The synthetic
  // try/finally for using is not a real TryStatement: its completion must
  // match the wrapped statement list.
  if not ASynthetic then
    EmitCompletionUndefined;
  if ANode.FinallyBlock <> nil then
  begin
    FFinallyStack.Add(Pointer(ANode.FinallyBlock));
    FFinallyTryIds.Add(Pointer(PtrInt(TryId)));
  end;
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
      CatchStart, CatchName, FScopeDepth, TryId, FLoops.Count));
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
      EmitCompletionUndefined;
      Inc(FAnnexBShadowDepth);
      try
        Self.CompileStatement(ANode.CatchBlock);
      finally
        Dec(FAnnexBShadowDepth);
      end;
    end
    else
    begin
      Emit(opPushLexScope);
      Inc(FScopeDepth);
      CatchScopeNames := TJSNameList.Create;
      try
        if CatchName <> '' then
          CatchScopeNames.AddUnique(CatchName);
        if ANode.CatchTarget <> nil then
          CollectPatternNames(ANode.CatchTarget, CatchScopeNames, False);
        Self.PushBindingScope(CatchScopeNames);
      finally
        for I := 0 to CatchScopeNames.Count - 1 do
          TJSNameEntry(CatchScopeNames[I]).Free;
        CatchScopeNames.Free;
      end;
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
      EmitCompletionUndefined;
      Inc(FAnnexBShadowDepth);
      try
        Self.CompileStatement(ANode.CatchBlock);
      finally
        Dec(FAnnexBShadowDepth);
      end;
      Self.PopBindingScope;
      Emit(opPopScope);
      Dec(FScopeDepth);
    end;
  end;
  if ANode.FinallyBlock <> nil then
  begin
    FFinallyStack.Delete(FFinallyStack.Count - 1);
    if FFinallyTryIds.Count > 0 then
      FFinallyTryIds.Delete(FFinallyTryIds.Count - 1);
    FinallyStart := Here;
    if JmpNormal >= 0 then
      Patch(JmpNormal, FinallyStart);
    FCurrentFinallyErrorName := '';
    // Нормальное завершение finally не меняет completion try/catch.
    // EN: Normal completion of finally does not change try/catch completion.
    CompSaved := Self.SaveCompletion;
    // Внутри finally completion начинается пустым; abrupt break/continue с
    // пустым значением получает undefined (TryStatement UpdateEmpty).
    // EN: Inside finally completion starts empty; an abrupt break/continue
    // with an empty value gets undefined (TryStatement UpdateEmpty).
    EmitCompletionUndefined;
    Self.CompileStatement(ANode.FinallyBlock);
    Self.RestoreCompletion(CompSaved);
    JmpOver := Self.EmitJump(opJump);
    HandlerStart := Here;
    if ANode.CatchBlock <> nil then
      FProto.Handlers.AddHandler(TJSHandler.Create(hkFinally, CatchStart,
        FinallyStart, HandlerStart, '', FScopeDepth, TryId, FLoops.Count))
    else
      FProto.Handlers.AddHandler(TJSHandler.Create(hkFinally, TryStart,
        FinallyStart, HandlerStart, '', FScopeDepth, TryId, FLoops.Count));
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

// Генерирует runtime-обработчик throw внутри тела for-of/for-await:
// сохраняет исходное исключение, закрывает итератор (ошибки закрытия
// подавляются, как требует IteratorClose/AsyncIteratorClose для
// throw-completion), затем повторно бросает исходное значение.
// EN: Emits the runtime throw handler for a for-of/for-await body: saves
// the original exception, closes the iterator (close errors are suppressed
// as required by IteratorClose/AsyncIteratorClose for throw completions),
// then rethrows the original value.
procedure TJSCompiler.EmitIteratorThrowHandler(ATryStart, ATryEnd,
  ALoopDepth, AScopeDepth, ATryId: Integer; AIsAsync: Boolean;
  const AAsyncIteratorName: UnicodeString);
var
  JmpOverHandler, HandlerStart, CloseTryId, CloseStart, JmpCloseNormal,
  CloseCatchPC, AfterHandler: Integer;
  ExcName: UnicodeString;
begin
  JmpOverHandler := Self.EmitJump(opJump);
  HandlerStart := Here;
  Inc(FTempCounter);
  ExcName := UnicodeString('$iexc') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(ExcName));
  Emit(opStoreName, AddName(ExcName));
  Emit(opPop);
  Inc(FTempCounter);
  CloseTryId := FTempCounter;
  Emit(opSaveTryDepth, CloseTryId);
  CloseStart := Here;
  if AIsAsync then
    Self.EmitAsyncIteratorClose(AAsyncIteratorName)
  else
    Emit(opForOfClose);
  JmpCloseNormal := Self.EmitJump(opJump);
  CloseCatchPC := Here;
  Emit(opPop);
  Self.Patch(JmpCloseNormal, Here);
  FProto.Handlers.AddHandler(TJSHandler.Create(hkCatch, CloseStart,
    CloseCatchPC, CloseCatchPC, '', AScopeDepth, CloseTryId,
    FLoops.Count));
  Emit(opLoadName, AddName(ExcName));
  Emit(opThrow);
  AfterHandler := Here;
  Self.Patch(JmpOverHandler, AfterHandler);
  FProto.Handlers.AddHandler(TJSHandler.Create(hkCatch, ATryStart, ATryEnd,
    HandlerStart, '', AScopeDepth, ATryId, ALoopDepth));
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
        begin
          Emit(opPushLoopSuppress, I);
          Self.EmitAsyncIteratorClose(Ctx.AsyncIteratorName);
          Emit(opPopSuppress, 0);
        end
        else if Ctx.IsForOf then
        begin
          Emit(opPushLoopSuppress, I);
          Emit(opForOfClose);
          Emit(opPopSuppress, 0);
        end
        else
          Emit(opPop);
      end;
      Break;
    end;
    if Ctx.PushesIterator then
    begin
      if Ctx.IsForAwait then
      begin
        Emit(opPushLoopSuppress, I);
        Self.EmitAsyncIteratorClose(Ctx.AsyncIteratorName);
        Emit(opPopSuppress, 0);
      end
      else if Ctx.IsForOf then
      begin
        Emit(opPushLoopSuppress, I);
        Emit(opForOfClose);
        Emit(opPopSuppress, 0);
      end
      else
        Emit(opPop);
    end;
  end;
end;

procedure TJSCompiler.EmitActiveFinallys(ATargetDepth: Integer);
var
  I, TryIdVal, SuppressHighPos: Integer;
  Node: TObject;
  SavedComp: UnicodeString;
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
    TryIdVal := 0;
    if I < FFinallyTryIds.Count then
      TryIdVal := PtrInt(FFinallyTryIds[I]);
    FFinallyStack.Delete(I);
    if I < FFinallyTryIds.Count then
      FFinallyTryIds.Delete(I);
    // Подавляем обработчики покидаемого try (catch и finally) на время
    // инлайн-исполнения его finally: исключение из finally должно идти
    // наружу, а не перехватываться тем же try.
    // EN: Suppress handlers of the exited try while its finally runs inline:
    // an exception from finally must propagate outward, not be caught by itself.
    Emit(opPushTrySuppress, TryIdVal);
    SuppressHighPos := Here;
    Emit(opSetSuppressHigh, 0);
    try
      // Инлайн-finally на пути return/break/continue не должен затирать
      // completion внешнего оператора при нормальном завершении.
      // EN: An inline finally on a return/break/continue path must not
      // overwrite the outer statement completion when it completes normally.
      SavedComp := Self.SaveCompletion;
      EmitCompletionUndefined;
      Self.CompileStatement(TJSNode(Node));
      Self.RestoreCompletion(SavedComp);
      Patch(SuppressHighPos, Here);
    finally
      Emit(opPopSuppress, 0);
      FFinallyStack.Insert(I, Node);
      FFinallyTryIds.Insert(I, Pointer(PtrInt(TryIdVal)));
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
  EmitCompletionUndefined;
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
  UsedScope, LexFromBegin, FuncBindingPushed: Boolean;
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
  // CaseBlockEvaluation начинает V с undefined; отсутствие совпадения тоже
  // даёт undefined (UpdateEmpty).
  // EN: CaseBlockEvaluation starts V at undefined; no match also yields
  // undefined (UpdateEmpty).
  EmitCompletionUndefined;
  AllStatements := TJSNodeList.Create;
  for I := 0 to ANode.Cases.Count - 1 do
  begin
    CaseNode := TJSSwitchCase(ANode.Cases.NodeAt(I));
    for J := 0 to CaseNode.Statements.Count - 1 do
      AllStatements.AddNode(CaseNode.Statements.NodeAt(J));
  end;
  Self.EmitAnnexBRefreshList(AllStatements);
  LexFromBegin := Self.BeginLexicalScope(AllStatements);
  UsedScope := LexFromBegin;
  FuncBindingPushed := False;
  if (not UsedScope) and Self.HasDirectFunctions(AllStatements) then
  begin
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    UsedScope := True;
    Self.PushBindingScopeBody(AllStatements, True);
    FuncBindingPushed := True;
  end
  else if UsedScope and Self.HasDirectFunctions(AllStatements) then
  begin
    Self.PushBindingScopeBody(AllStatements, True);
    FuncBindingPushed := True;
  end;
  if Self.HasDirectFunctions(AllStatements) then
    Self.EmitDirectFunctionHoists(AllStatements);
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
      if FuncBindingPushed then
        Self.PopBindingScope;
      if LexFromBegin then
        Self.EndLexicalScope(True)
      else
      begin
        Emit(opPopScope);
        Dec(FScopeDepth);
      end;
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
  Slot: Integer;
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
      Emit(opUsingCheck, Ord(VS.IsAwaitUsing));
      Emit(opStoreName, AddName(UsingAsyncName(Decl.HiddenName)));
      Emit(opPop);
      Emit(opStoreName, AddName(UsingMethodName(Decl.HiddenName)));
      Emit(opPop);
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
  else if ALeft.Kind = nkCall then
  begin
    // Annex B B.3.1: в sloppy режиме CallExpression допустим как
    // AssignmentTarget; вызов вычисляется, затем бросается ReferenceError
    // без ToPropertyKey/valueOf результата.
    // EN: Annex B B.3.1: in sloppy mode CallExpression is a valid assignment
    // target; the call runs, then ReferenceError is thrown without coercing
    // the result.
    if FProto.IsStrict or (FStrictExprDepth > 0) then
      raise EJSCompileError.Create('invalid for-in/of assignment target',
        ALeft.Line, ALeft.Column);
    Self.EmitInvalidCallAssignmentTarget(ALeft);
    Exit;
  end
  else
    raise EJSCompileError.Create('unsupported for-in target', ALeft.Line,
      ALeft.Column);
  if Target <> nil then
    CompilePattern(Target, Mode)
  else if Mode = bmInitialize then
  begin
    Slot := SlotIndex(Name);
    if Slot >= 0 then
      Emit(opInitializeSlot, Slot)
    else
      Emit(opInitializeName, AddName(Name));
  end
  else
  begin
    Slot := SlotIndex(Name);
    if Slot >= 0 then
      Emit(opStoreSlotPop, Slot)
    else
    begin
      Emit(opStoreName, AddName(Name));
      Emit(opPop);
    end;
  end;
end;

  // for-in: итератор хранится на стеке; тело получает очередное имя, а
  // завершение итератора патчится на конец цикла.
  // EN: for-in: iterator is stored on stack; body gets next name, and iterator
  // EN: completion is patched to loop end.
procedure TJSCompiler.CompileForIn(ANode: TJSForInStatement);
var
  LoopStart, EndJump, Cleanup, AfterLoop, Slot: Integer;
  Ctx: TLoopContext;
  HasLexScope, HasEnvScope: Boolean;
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
  HasEnvScope := False;
  if HasLexScope then
  begin
    VS := TJSVariableStatement(ANode.Left);
    D := TJSVariableDeclarator(VS.Declarations.NodeAt(0));
    if D.Target <> nil then
      HasEnvScope := True
    else if RawSlotIndex(D.Name) < 0 then
      HasEnvScope := True;
    if HasEnvScope then
    begin
      Emit(opPushLexScope);
      Inc(FScopeDepth);
    end;
    Self.PushBindingScopeDecl(VS);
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
    else if RawSlotIndex(D.Name) < 0 then
    begin
      if VS.DeclarationKind = dkConst then
        Emit(opDeclareConst, AddName(D.Name))
      else
        Emit(opDeclareLet, AddName(D.Name));
    end
    else
    begin
      Slot := RawSlotIndex(D.Name);
      if Slot >= 0 then
        Emit(opResetSlot, Slot);
    end;
  end;
  Self.CompileExpression(ANode.Right);
  Emit(opForInInit);
  EmitCompletionUndefined;
  LoopStart := Here;
  EndJump := Self.EmitJump(opForInNext);
  if HasEnvScope then
    Emit(opRenewLexScope);
  Self.CompileForInLeft(ANode.Left);
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  Ctx.ContinueTarget := LoopStart;
  Ctx.PushesIterator := True;
  Ctx.IsForOf := False;
  Self.CompileStatement(ANode.Body);
  Emit(opJump, LoopStart);
  Cleanup := Here;
  if HasLexScope then
  begin
    Self.PopBindingScope;
    if HasEnvScope then
    begin
      Emit(opPopScope);
      Dec(FScopeDepth);
    end;
  end;
  AfterLoop := Here;
  // Нормальный выход for-in тоже проходит через Cleanup: loop lexical scope
  // должен быть снят (иначе let-binding утекает в eval/окружение).
  // EN: Normal for-in exit also goes through Cleanup: the loop lexical scope
  // must be popped (otherwise a let binding leaks into eval/env).
  Patch(EndJump, Cleanup);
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
  LoopStart, EndJump, NormalDone, Cleanup, AfterLoop, Slot: Integer;
  TryStart, TryEnd, TryId, HandlerLoopDepth, HandlerScopeDepth: Integer;
  Ctx: TLoopContext;
  HasLexScope, HasEnvScope, IsUsingHead: Boolean;
  VS: TJSVariableStatement;
  D: TJSVariableDeclarator;
  Names: TJSNameList;
  I: Integer;
  IterName, NextName: UnicodeString;
begin
  IsUsingHead := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    TJSVariableStatement(ANode.Left).IsUsing;
  HasLexScope := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    (TJSVariableStatement(ANode.Left).DeclarationKind in [dkLet, dkConst]);
  HasEnvScope := False;
  if HasLexScope then
  begin
    VS := TJSVariableStatement(ANode.Left);
    D := TJSVariableDeclarator(VS.Declarations.NodeAt(0));
    if D.Target <> nil then
      HasEnvScope := True
    else if RawSlotIndex(D.Name) < 0 then
      HasEnvScope := True;
    if HasEnvScope then
    begin
      Emit(opPushLexScope);
      Inc(FScopeDepth);
    end;
    Self.PushBindingScopeDecl(VS);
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
    else if RawSlotIndex(D.Name) < 0 then
    begin
      if VS.DeclarationKind = dkConst then
        Emit(opDeclareConst, AddName(D.Name))
      else
        Emit(opDeclareLet, AddName(D.Name));
    end
    else
    begin
      Slot := RawSlotIndex(D.Name);
      if Slot >= 0 then
        Emit(opResetSlot, Slot);
    end;
    if VS.IsUsing then
    begin
      if D.HiddenName = '' then
      begin
        Inc(FTempCounter);
        D.HiddenName := UnicodeString('$using') +
          UnicodeString(IntToStr(FTempCounter));
      end;
      Emit(opDeclareVar, AddName(D.HiddenName));
      Emit(opDeclareVar, AddName(UsingMethodName(D.HiddenName)));
      Emit(opDeclareVar, AddName(UsingAsyncName(D.HiddenName)));
    end;
  end;
  Inc(FTempCounter);
  IterName := UnicodeString('$ait') + UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(IterName));
  Self.CompileExpression(ANode.Right);
  Emit(opGetAsyncIterator);
  Emit(opStoreName, AddName(IterName));
  Emit(opPop);
  Inc(FTempCounter);
  NextName := UnicodeString('$aitNext') +
    UnicodeString(IntToStr(FTempCounter));
  Emit(opDeclareVar, AddName(NextName));
  Emit(opLoadName, AddName(IterName));
  Emit(opGetProp, AddName('next'));
  Emit(opStoreName, AddName(NextName));
  Emit(opPop);
  Inc(FTempCounter);
  TryId := FTempCounter;
  Emit(opSaveTryDepth, TryId);
  EmitCompletionUndefined;
  LoopStart := Here;
  Emit(opLoadName, AddName(IterName));
  Emit(opLoadName, AddName(NextName));
  Emit(opCall, 0);
  Emit(opAwait);
  Emit(opDup);
  Emit(opRequireObject);
  Emit(opDup);
  Emit(opGetProp, AddName('done'));
  EndJump := Self.EmitJump(opJumpIfTrue);
  TryStart := Here;
  HandlerScopeDepth := FScopeDepth;
  Emit(opGetProp, AddName('value'));
  if HasEnvScope then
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
  HandlerLoopDepth := FLoops.Count;
  if IsUsingHead then
    Self.CompileLoopUsingBody(ANode.Body, D.HiddenName, VS.IsAwaitUsing)
  else
    Self.CompileStatement(ANode.Body);
  TryEnd := Here;
  Emit(opJump, LoopStart);
  NormalDone := Here;
  Emit(opPop);
  Cleanup := Here;
  if HasLexScope then
  begin
    Self.PopBindingScope;
    if HasEnvScope then
    begin
      Emit(opPopScope);
      Dec(FScopeDepth);
    end;
  end;
  AfterLoop := Here;
  Patch(EndJump, NormalDone);
  Self.PatchAll(Ctx.BreakPatches, Cleanup);
  Self.PatchAll(Ctx.ContinuePatches, LoopStart);
  Self.PopLoop;
  Self.EmitIteratorThrowHandler(TryStart, TryEnd, HandlerLoopDepth,
    HandlerScopeDepth, TryId, True, IterName);
end;

// for-of: итератор хранится на стеке; next() вызывается перед каждой итерацией.
// EN: for-of: iterator is stored on stack; next() is called before each iteration.
// EN: for-of: iterator is stored on stack; next() is called before each iteration.
// EN: for-of: iterator is stored on stack; next() is called before each iteration.
procedure TJSCompiler.CompileForOf(ANode: TJSForInStatement);
var
  LoopStart, EndJump, Cleanup, AfterLoop, Slot: Integer;
  TryStart, TryEnd, TryId, HandlerLoopDepth, HandlerScopeDepth: Integer;
  Ctx: TLoopContext;
  HasLexScope, HasEnvScope, IsUsingHead: Boolean;
  VS: TJSVariableStatement;
  D: TJSVariableDeclarator;
  Names: TJSNameList;
  I: Integer;
begin
  IsUsingHead := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    TJSVariableStatement(ANode.Left).IsUsing;
  HasLexScope := (ANode.Left <> nil) and (ANode.Left.Kind = nkVarStatement) and
    (TJSVariableStatement(ANode.Left).DeclarationKind in [dkLet, dkConst]);
  HasEnvScope := False;
  if HasLexScope then
  begin
    VS := TJSVariableStatement(ANode.Left);
    D := TJSVariableDeclarator(VS.Declarations.NodeAt(0));
    if D.Target <> nil then
      HasEnvScope := True
    else if RawSlotIndex(D.Name) < 0 then
      HasEnvScope := True;
    if HasEnvScope then
    begin
      Emit(opPushLexScope);
      Inc(FScopeDepth);
    end;
    Self.PushBindingScopeDecl(VS);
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
    else if RawSlotIndex(D.Name) < 0 then
    begin
      if VS.DeclarationKind = dkConst then
        Emit(opDeclareConst, AddName(D.Name))
      else
        Emit(opDeclareLet, AddName(D.Name));
    end
    else
    begin
      Slot := RawSlotIndex(D.Name);
      if Slot >= 0 then
        Emit(opResetSlot, Slot);
    end;
    if VS.IsUsing then
    begin
      if D.HiddenName = '' then
      begin
        Inc(FTempCounter);
        D.HiddenName := UnicodeString('$using') +
          UnicodeString(IntToStr(FTempCounter));
      end;
      Emit(opDeclareVar, AddName(D.HiddenName));
      Emit(opDeclareVar, AddName(UsingMethodName(D.HiddenName)));
      Emit(opDeclareVar, AddName(UsingAsyncName(D.HiddenName)));
    end;
  end;
  Self.CompileExpression(ANode.Right);
  Emit(opForOfInit);
  Inc(FTempCounter);
  TryId := FTempCounter;
  Emit(opSaveTryDepth, TryId);
  EmitCompletionUndefined;
  LoopStart := Here;
  EndJump := Self.EmitJump(opForOfNext);
  if HasEnvScope then
    Emit(opRenewLexScope);
  TryStart := Here;
  HandlerScopeDepth := FScopeDepth;
  Self.CompileForInLeft(ANode.Left);
  Ctx := TLoopContext(Self.PushLoop(''));
  Ctx.ScopeDepth := FScopeDepth;
  Ctx.ContinueScopeDepth := FScopeDepth;
  Ctx.ContinueTarget := LoopStart;
  Ctx.PushesIterator := True;
  Ctx.IsForOf := True;
  HandlerLoopDepth := FLoops.Count;
  if IsUsingHead then
    Self.CompileLoopUsingBody(ANode.Body, D.HiddenName, VS.IsAwaitUsing)
  else
    Self.CompileStatement(ANode.Body);
  TryEnd := Here;
  Emit(opJump, LoopStart);
  Cleanup := Here;
  if HasLexScope then
  begin
    Self.PopBindingScope;
    if HasEnvScope then
    begin
      Emit(opPopScope);
      Dec(FScopeDepth);
    end;
  end;
  AfterLoop := Here;
  Patch(EndJump, Cleanup);
  Self.PatchAll(Ctx.BreakPatches, Cleanup);
  Self.PatchAll(Ctx.ContinuePatches, LoopStart);
  Self.PopLoop;
  Self.EmitIteratorThrowHandler(TryStart, TryEnd, HandlerLoopDepth,
    HandlerScopeDepth, TryId, False, '');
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
    Self.ShareTemplateSites(C);
    Self.CopyContextTo(C);
    C.FTrackCompletion := False;
    C.FOuterDynamic := Self.FOuterDynamic or
      ((Self.FProto <> nil) and Self.FProto.HasDynamicScope);
    C.FProto := TJSFunctionProto.Create('$fields', 0, True);
    C.FProto.HasDynamicScope := C.FOuterDynamic;
    C.FProto.SourceName := FSourceName;
    if FProto <> nil then
      C.FProto.ModuleSpecifier := FProto.ModuleSpecifier;
    C.FProto.IsMethod := True;
    C.FProto.InClassFieldInitializer := True;
    C.FInClassInitializer := True;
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
        C.Emit(opDefineFieldDyn)
      else if (Length(E.KeyName) > 0) and (E.KeyName[1] = '#') then
        C.Emit(opPrivateFieldAdd, C.AddName(C.PrivateTarget(E.KeyName, E.Line,
          E.Column)))
      else
        C.Emit(opDefineField, C.AddName(E.KeyName));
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
    Self.ShareTemplateSites(C);
    Self.CopyContextTo(C);
    C.FTrackCompletion := False;
    C.FOuterDynamic := Self.FOuterDynamic or
      ((Self.FProto <> nil) and Self.FProto.HasDynamicScope);
    C.FProto := TJSFunctionProto.Create('$static', 0, True);
    C.FProto.HasDynamicScope := C.FOuterDynamic;
    C.FProto.SourceName := FSourceName;
    if FProto <> nil then
      C.FProto.ModuleSpecifier := FProto.ModuleSpecifier;
    C.FProto.IsMethod := True;
    C.FProto.InClassFieldInitializer := True;
    C.FInClassInitializer := True;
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
    Self.ShareTemplateSites(C);
    Self.CopyContextTo(C);
    C.FTrackCompletion := False;
    C.FOuterDynamic := Self.FOuterDynamic or
      ((Self.FProto <> nil) and Self.FProto.HasDynamicScope);
    C.FProto := TJSFunctionProto.Create('$staticfield', 0, True);
    C.FProto.HasDynamicScope := C.FOuterDynamic;
    C.FProto.SourceName := FSourceName;
    if FProto <> nil then
      C.FProto.ModuleSpecifier := FProto.ModuleSpecifier;
    C.FProto.IsMethod := True;
    C.FProto.InClassFieldInitializer := True;
    C.FInClassInitializer := True;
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
      C.Emit(opDefineFieldDyn)
    else if (Length(E.KeyName) > 0) and (E.KeyName[1] = '#') then
      C.Emit(opPrivateFieldAdd, C.AddName(C.PrivateTarget(E.KeyName, E.Line,
        E.Column)))
    else
      C.Emit(opDefineField, C.AddName(E.KeyName));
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
  I, J, Idx: Integer;
  E, Ctor: TJSClassElement;
  Entry: TPrivateEntry;
  Proto: TJSFunctionProto;
  HasClassScope, HasProtoMethods, HasComputedKeys, HasOwnPrivate,
    HiddenPushed: Boolean;
  NameConst, KeyConst, KeyPrefix, PrivateCount: Integer;
  HiddenName, SavedBrand, SavedPrefix, CtorName, MethodDispName: UnicodeString;
  InstPrivate, StaticPrivate: Boolean;
begin
  HasClassScope := (ANode.Name <> '') and (ANode.Name <> '*default*');
  if HasClassScope then
  begin
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    Self.PushBindingScopeName(ANode.Name);
    NameConst := AddName(ANode.Name);
    Emit(opDeclareConst, NameConst);
  end
  else
    NameConst := 0;

  HasComputedKeys := False;
  for I := 0 to ANode.Elements.Count - 1 do
  begin
    E := TJSClassElement(ANode.Elements.NodeAt(I));
    if E.KeyExpr <> nil then
      HasComputedKeys := True;
  end;
  HasOwnPrivate := ClassHasPrivateNames(ANode);
  KeyPrefix := 0;
  if HasComputedKeys then
  begin
    Inc(FClassKeyCounter);
    KeyPrefix := FClassKeyCounter;
  end;
  HiddenPushed := False;
  if HasComputedKeys or HasOwnPrivate then
  begin
    Emit(opPushLexScope);
    Inc(FScopeDepth);
    HiddenPushed := True;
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

  // ClassHeritage вычисляется до вычисления computed property names.
  // EN: ClassHeritage is evaluated before computed property names.
  if ANode.SuperClass <> nil then
  begin
    Inc(FStrictExprDepth);
    try
      Self.CompileExpression(ANode.SuperClass);
    finally
      Dec(FStrictExprDepth);
    end;
  end;

  SavedBrand := FPrivateBrand;
  SavedPrefix := FPrivatePrefix;
  PrivateCount := FPrivateNames.Count;
  PushPrivateClass(ANode);
  InstPrivate := ClassHasPrivate(ANode, False);
  StaticPrivate := ClassHasPrivate(ANode, True);

  // Скрытые ключи private-имён должны быть объявлены до создания closure
  // конструктора/методов, чтобы они попали в лексическое окружение класса.
  // EN: Hidden private-key variables must be declared before constructor/method
  // closures are created so they are captured by the class lexical environment.
  if FPrivateNames.Count > PrivateCount then
  begin
    for J := PrivateCount to FPrivateNames.Count - 1 do
    begin
      Entry := TPrivateEntry(FPrivateNames[J]);
      Emit(opDeclareLet, AddName(Entry.Target));
    end;
    Emit(opDeclareLet, AddName(FPrivatePrefix));
    Emit(opDeclareLet, AddName(FPrivateBrand));
  end;

  CtorName := ANode.Name;
  if CtorName = '*default*' then
    // ParseClass помечает анонимный export default класс как "*default*"
    // для binding модуля, но FunctionName класса по спеке — "default".
    // EN: ParseClass marks an anonymous export default class as "*default*"
    // for the module binding, but its FunctionName is "default".
    CtorName := 'default';
  if (CtorName = '') and (AInferredName <> '') then
    CtorName := AInferredName;
  FNextFunctionIsClassConstructor := True;
  FNextFunctionIsDerivedConstructor := ANode.SuperClass <> nil;
  try
    Proto := Self.CompileFunctionNode(Ctor.Value);
  finally
    FNextFunctionIsClassConstructor := False;
    FNextFunctionIsDerivedConstructor := False;
  end;
  Proto.Name := CtorName;
  Proto.IsClassConstructor := True;
  // Function.prototype.toString для конструктора класса возвращает исходный
  // текст всего ClassDeclaration/ClassExpression (и для explicit, и для
  // синтетического default-конструктора).
  // EN: Function.prototype.toString for a class constructor returns the source
  // text of the whole ClassDeclaration/ClassExpression (explicit or default).
  Proto.SourceText := ANode.SourceText;
  // Конструктор класса не является method: parser помечает все элементы
  // класса (включая constructor) как method-форму, но по спеке конструктор
  // имеет [[Construct]] и собственный prototype.
  // EN: A class constructor is not a method: the parser marks all class
  // elements (including constructor) as method-like, but the constructor is
  // constructible and has its own prototype.
  Proto.IsMethod := False;
  Proto.IsDerivedConstructor := ANode.SuperClass <> nil;
  if (ANode.SuperClass <> nil) and (not ANode.HasExplicitConstructor) then
    Proto.IsDefaultDerived := True;
  Idx := FProto.Chunk.AddFunction(Proto);
  Emit(opNewClosure, Idx);
  Emit(opSetClassHomeObject);
  if ANode.SuperClass <> nil then
    Emit(opInitClass);

  // Runtime-префикс private-имён уникален для каждой оценки класса; от него
  // зависят ключи полей/методов и brand, поэтому два вычисления одного
  // class expression имеют несовместимые private names.
  // EN: The runtime private prefix is unique per class evaluation; field/method
  // keys and brand derive from it, so two evaluations of one class expression
  // have incompatible private names.
  if FPrivateNames.Count > PrivateCount then
  begin
    Emit(opNewPrivatePrefix);
    Emit(opInitializeName, AddName(FPrivatePrefix));
    for J := PrivateCount to FPrivateNames.Count - 1 do
    begin
      Entry := TPrivateEntry(FPrivateNames[J]);
      Emit(opLoadName, AddName(FPrivatePrefix));
      Emit(opLoadConst, AddValue(FHeap.NewString(Entry.Source)));
      Emit(opAdd);
      Emit(opInitializeName, AddName(Entry.Target));
    end;
    Emit(opLoadName, AddName(FPrivatePrefix));
    Emit(opLoadConst, AddValue(FHeap.NewString('#brand')));
    Emit(opAdd);
    Emit(opInitializeName, AddName(FPrivateBrand));
  end;

  // Computed property names вычисляются по порядку объявления и один раз;
  // ToPropertyKey выполняется здесь, а не откладывается до new/static field.
  // EN: Computed property names are evaluated in declaration order once;
  // ToPropertyKey happens here rather than being deferred to new/static field.
  if HasComputedKeys then
    for I := 0 to ANode.Elements.Count - 1 do
    begin
      E := TJSClassElement(ANode.Elements.NodeAt(I));
      if E.KeyExpr = nil then
        Continue;
      HiddenName := UnicodeString('$ck') + UnicodeString(IntToStr(KeyPrefix)) +
        '_' + UnicodeString(IntToStr(I));
      Emit(opDeclareLet, AddName(HiddenName));
      Inc(FStrictExprDepth);
      try
        Self.CompileExpression(E.KeyExpr);
      finally
        Dec(FStrictExprDepth);
      end;
      Emit(opDestructToPropertyKey);
      Emit(opInitializeName, AddName(HiddenName));
    end;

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
      begin
        HiddenName := UnicodeString('$ck') + UnicodeString(IntToStr(KeyPrefix)) +
          '_' + UnicodeString(IntToStr(I));
        Emit(opLoadName, AddName(HiddenName));
      end;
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
          Emit(opPrivateGetterDefine, KeyConst)
        else if E.ElementKind = cekSet then
          Emit(opPrivateSetterDefine, KeyConst)
        else
          Emit(opPrivateMethodDefine, KeyConst);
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
    begin
      HiddenName := UnicodeString('$ck') + UnicodeString(IntToStr(KeyPrefix)) +
        '_' + UnicodeString(IntToStr(I));
      Emit(opLoadName, AddName(HiddenName));
    end;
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
        Emit(opPrivateGetterDefine, KeyConst)
      else if E.ElementKind = cekSet then
        Emit(opPrivateSetterDefine, KeyConst)
      else
        Emit(opPrivateMethodDefine, KeyConst);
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
  if StaticPrivate then
  begin
    Emit(opDup);
    Emit(opPrivateBrand, AddName(FPrivateBrand));
  end;

  // Static fields/blocks выполняются в порядке объявления.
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
  // EN: Instance fields: hidden initializer that VM will call on this. Brand-only
  // initializer is also needed for a class with private methods but no fields.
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

  PopPrivateClass(FPrivateNames.Count - PrivateCount, SavedBrand,
    SavedPrefix);

  if HiddenPushed then
  begin
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  if HasClassScope then
  begin
    Self.PopBindingScope;
    Emit(opPopScope);
    Dec(FScopeDepth);
  end;
  // Class declaration — statement, а не expression: значение класса не
  // должно оставаться на операндном стеке (иначе ломается for-of iterator).
  // EN: A class declaration is a statement, not an expression: the class
  // value must not remain on the operand stack (it would corrupt for-of).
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
var
  HiddenName, GlobalHiddenName, SourceGlobalName: UnicodeString;
begin
  // Консервативно считаем, что with может скрыть динамическое обращение.
  // EN: Conservatively assume that with may hide a dynamic access.
  NoteArgumentsUse;
  Self.CompileExpression(ANode.ObjectExpr);
  HiddenName := UnicodeString('$with#') +
    UnicodeString(IntToStr(FHeap.NewPrivateId));
  // Ссылка на глобальный объект копируется внутрь with-окружения, чтобы
  // identifier-call/fallback могли читать её без HasBinding на with-proxy.
  // EN: The global object reference is copied into the with environment so an
  // identifier call fallback can read it without HasBinding on the with proxy.
  if FWithScopes.Count > 0 then
    SourceGlobalName :=
      TWithScopeEntry(FWithScopes[FWithScopes.Count - 1]).GlobalHiddenName
  else
    SourceGlobalName := FGlobalObjectName;
  if SourceGlobalName <> '' then
    GlobalHiddenName := UnicodeString('$withglobal#') +
      UnicodeString(IntToStr(FHeap.NewPrivateId))
  else
    GlobalHiddenName := '';
  Emit(opDup);
  if SourceGlobalName <> '' then
  begin
    Emit(opLoadName, AddName(SourceGlobalName));
    Emit(opSwap);
  end;
  Emit(opPushScope);
  Inc(FScopeDepth);
  // Сохраняем with-объект в скрытой binding внутри object env: он нужен
  // как this для identifier-call, разрешившегося через этот with.
  // EN: Store the with object in a hidden binding inside the object env: it
  // is needed as this for an identifier call resolved through this with.
  if SourceGlobalName <> '' then
    Emit(opSwap);
  Emit(opDeclareVar, AddName(HiddenName));
  Emit(opStoreName, AddName(HiddenName));
  Emit(opPop);
  if SourceGlobalName <> '' then
  begin
    Emit(opDeclareVar, AddName(GlobalHiddenName));
    Emit(opStoreName, AddName(GlobalHiddenName));
    Emit(opPop);
  end;
  Self.PushWithScope(HiddenName, GlobalHiddenName);
  // WithStatement применяет UpdateEmpty к completion тела.
  // EN: WithStatement applies UpdateEmpty to the body completion.
  EmitCompletionUndefined;
  Inc(FAnnexBShadowDepth);
  try
    Self.CompileStatement(ANode.Body);
  finally
    Dec(FAnnexBShadowDepth);
    Self.PopWithScope;
  end;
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
