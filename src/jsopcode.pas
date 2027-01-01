unit jsopcode;
{$mode objfpc}{$H+}

{ jsopcode — байт-код и метаданные функций.
  Назначение: опкоды, упакованный поток инструкций, пул констант, таблица
  строк/колонок, обработчики исключений и TJSFunctionProto.
  Устройство: инструкция = 1 байт опкода + int32-операнд; код пишется в
  TMemoryStream, переходы патчатся по абсолютным байтовым смещениям; константы
  (значения, имена с NameId, вложенные прототипы, regexp) лежат в
  TJSConstantList; TJSFunctionProto наследует refcount-базу TJSFunctionCode из
  jscore, владеет chunk/handlers, хранит ParamNames/ParamNameIds/HasComplexParams/
  HasDynamicScope/NeedsArguments и трассирует константы для
  GC; private storage/brand-ключи передаются как имена констант chunk-а;
  TJSFunctionProto.Destroy освобождает ParamNames/SlotNames/PrivateSources/
  PrivateTargets/PrivateKinds вместе с TJSStringEntry и ModuleFunctionInits. В ckValue разрешены только
  примитивы; функции и regexp — отдельные виды констант. Таблица строк хранит
  самую внутреннюю метку для каждого PC (важно для breakpoint-ов); line lookup
  кэширует PPointerList и проверяет соседние записи перед бинарным поиском.
  Формат инструкции остаётся 5-байтовым; superinstructions добавляются как
  отдельные opcodes с одним operand.   TJSFunctionProto хранит UseLocalSlots/HasLexicalSlots/HasLocalEnv и
  SlotNames/SlotFlags (lexical/const) для frame-slot locals и params;
  ckName-константы несут слабый TJSNameCacheEntry (EnvId/Version/ShapeVersion)
  для inline cache разрешения имён; ModuleSpecifier — для динамического
  import/import.meta, InClassFieldInitializer — для direct-eval ContainsArguments,
  IsEval — признак прототипа eval-кода для пропуска eval-кадров в legacy caller.
  opIsNullish реализует строгую проверку null/undefined для `??`/`?.`/`??=`
  (не Abstract Equality, чтобы [[IsHTMLDDA]] не считался nullish). Опкоды opDestruct* обслуживают iterator-деструктуризацию
  (GetIterator/Step/Rest/Close/ToPropertyKey) и RequireCoercible. TJSChunk
  хранит TJSPropCacheEntry для monomorphic/inherited inline cache
  opGetProp/opPutProp: receiver + держатель свойства в prototype-цепочке
  (до двух уровней), промежуточный прототип и их ShapeVersion/ShapeEpoch.
  Superinstructions: opDupGetProp (dup+get_prop для вызовов методов),
  opIncSlotPop/opDecSlotPop (++/-- слота с отброшенным результатом).
  opGetIndexedBaseProp/opGetIndexedBasePropDyn возвращают токен
  индексированного host-свойства для последующего вычисляемого доступа.
  Связи: генерируется jscompiler, читается jsvm, jsdebug и jsdisasm.
  EN: Purpose: opcodes, packed instruction stream, const pool, line/column table, handlers, function proto.
  EN: Design: 1-byte opcode + int32 operand in TMemoryStream; constants in TJSConstantList;
  EN: proto owns chunk/handlers and traces constants for GC; line table keeps innermost PC mark.
  EN: Instruction format stays 5 bytes; superinstructions are separate opcodes.
  EN: opGetIndexedBaseProp/opGetIndexedBasePropDyn produce an indexed host-property token.
  EN: Links: produced by jscompiler, read by jsvm/jsdebug/jsdisasm.

  EN: jsopcode — bytecode and function metadata.
  Purpose: opcodes, packed instruction stream, constant pool, line/column table,
  exception handlers, and TJSFunctionProto.
  Design: instruction = 1 opcode byte + int32 operand; code is written to a
  TMemoryStream, jumps are patched by absolute byte offsets; constants (values,
  names with NameId, nested protos, regexp) live in TJSConstantList;
  TJSFunctionProto inherits refcount base TJSFunctionCode from jscore, owns
  chunk/handlers, stores ParamNames/ParamNameIds/HasComplexParams/HasDynamicScope/
  NeedsArguments, and traces constants for GC; private storage/brand keys are
  passed as chunk constant names. ckValue allows only primitives; functions and
  regexps are separate constant kinds. The line table keeps the innermost mark
  for each PC (important for breakpoints); line lookup caches PPointerList and
  checks neighbors before binary search. Instruction format stays 5 bytes;
  superinstructions are added as separate opcodes with one operand.
  TJSFunctionProto stores UseLocalSlots/SlotNames for frame-slot locals/params,
  ModuleSpecifier for dynamic import/import.meta, and IsEval to skip eval frames
  in legacy caller lookup.
  Links: produced by jscompiler, read by jsvm, jsdebug, and jsdisasm. }

interface

uses
  SysUtils, Classes, jscore;

type
  TJSOPCode = (
    opNop,
    opLoadUndefined, opLoadNull, opLoadTrue, opLoadFalse,
    opLoadConst, opLoadName, opLoadNameStrict, opStoreName,
    opStoreNameStrict, opLoadSlot, opStoreSlot,
    opLoadSlot2, opStoreSlotPop, opStoreSlotConstPop, opStoreSlotCompletion,
    opAddSlot, opAddSlot2, opBitAndConstSlot, opBitOrConstSlot,
    opResolveRefName, opGetRefValue, opGetRefValueStrict,
    opPutRefName, opPutRefNameStrict, opPutRefKeepOld,
    opPutRefKeepOldStrict, opPutVarEnvName, opDeclareVar, opDeclareBodyVar,
    opDeclareEvalVar, opDeleteName,
    opPushLexScope, opPushVarEnv, opRenewLexScope, opDeclareLet, opDeclareConst,
    opInitializeName, opInitializeSlot, opResetSlot,
    opLoadSuperProp, opLoadSuperPropDyn, opPutSuperProp,
    opPutSuperPropStrict, opPutSuperPropDyn, opPutSuperPropDynStrict,
    opThrowSuperDelete,
    opLoadNewTarget, opLoadThis, opLoadArgument, opLoadRest,
    opPop, opDup, opDup2, opSwap, opSwapUnder, opRot4,
    opNewObject, opNewArray, opNewClosure, opInitClass, opSetClassFields,
    opSetClassHomeObject, opSetHomeObject, opFreezeObject,
    opSetFunctionNameConst, opSetFunctionNameUnder,
    opPushScope, opPopScope,
    opGetProp, opDupGetProp, opGetThisProp, opGetSlotProp, opGetSlotPropDyn,
    opGetIndexedBaseProp, opGetIndexedBasePropDyn,
    opGetPropDyn, opPutProp, opPutPropStrict, opPutPropDyn,
    opPutPropDynStrict, opInitPropDyn, opDefineField, opDefineFieldDyn,
    opNewPrivatePrefix,
    opPrivateFieldGet, opPrivateMethodGet, opPrivateAccessorGet,
    opPrivateFieldPut, opPrivateMethodPut, opPrivateAccessorPut,
    opPrivateFieldAdd, opPrivateMethodDefine,
    opPrivateGetterDefine, opPrivateSetterDefine,
    opPrivateBrand, opPrivateIn,
    opDeleteProp, opDeletePropStrict, opDeletePropDyn,
    opDeletePropDynStrict, opPutGetter, opPutSetter,
    opDefineMethod, opDefineGetter, opDefineSetter,
    opDefineMethodDyn, opDefineGetterDyn, opDefineSetterDyn,
    opArrayAppend, opArrayHole, opArraySpread, opSpreadObject,
    opArrayRest, opObjectRest,
    opDestructGetIterator, opDestructStep, opDestructSkipStep,
    opDestructRest, opDestructCloseNormal, opDestructCloseAbrupt,
    opDestructToPropertyKey, opRequireCoercible,
    opAdd, opSub, opMul, opDiv, opMod, opPow,
    opBitAnd, opBitOr, opBitXor, opShl, opShr, opUShr,
    opNeg, opPos, opBitNot, opNot, opIsNullish, opTypeOf, opTypeOfName, opToString, opVoid, opInc, opDec,
    opPreIncName, opPreDecName, opPostIncName, opPostDecName,
    opPreIncNameStrict, opPreDecNameStrict, opPostIncNameStrict,
    opPostDecNameStrict,
    opPreIncSlot, opPreDecSlot, opPostIncSlot, opPostDecSlot,
    opIncSlotPop, opDecSlotPop,
    opBitAndConst, opBitOrConst,
    opEq, opNe, opStrictEq, opStrictNe, opLt, opGt, opLe, opGe,
    opIn, opInstanceOf,
    opForInInit, opForInNext, opForOfInit, opForOfNext, opForOfClose,
    opGetAsyncIterator, opAsyncIteratorClose, opRequireObject,
    opJump, opJumpIfFalse, opJumpIfTrue,
    opCall, opCallEval, opCallEvalStrict, opCallSuper, opCallSuperSpread,
    opCallSpread, opCallSpreadStrict, opTailCall, opConstruct,
    opConstructSpread, opSetObjectProto, opSaveTryDepth, opPushTrySuppress, opPushLoopSuppress,
    opSetSuppressHigh, opPopSuppress, opSetCompletion, opResetCompletion,
    opClearCompletion,
    opLoadCompletion,
    opGeneratorStart, opYield, opYieldStar, opAsyncYieldStar,
    opYieldCheckReturn, opAwait, opImport, opImportMeta, opUsingCheck, opUsingDispose, opUsingDisposeAsync,
    opReturn, opThrow
  );

const
  JSOpSize = 5;
  JSSlotFlagLexical = 1;
  JSSlotFlagConst = 2;

type
  TJSFunctionProto = class;

  TJSConstantKind = (ckValue, ckName, ckFunction, ckRegExp);

  // Слабый кэш разрешения имени для ckName-константы (opLoadName/opStoreName
  // и fused update). Валидация: StartEnv pointer+EnvId+Version, TargetEnv
  // pointer+EnvId+Version; для глобального свойства — собственный data-
  // TJSProperty и ShapeVersion глобального объекта. GC указатели не трассирует.
  // EN: Weak name-resolution cache for a ckName constant. Validation uses
  // StartEnv pointer+EnvId+Version, TargetEnv pointer+EnvId+Version, and for a
  // global property an own data TJSProperty plus global object ShapeVersion.
  // GC does not trace these pointers.
  TJSNameCacheEntry = record
    StartEnv: Pointer;
    StartEnvId: Int64;
    StartEnvVersion: Integer;
    TargetEnv: Pointer;
    TargetEnvId: Int64;
    TargetVersion: Integer;
    Binding: Pointer;
    IsGlobalObjProp: Boolean;
    GlobalObj: Pointer;
    GlobalObjVersion: Cardinal;
    GlobalProp: Pointer;
  end;

  TJSConstant = class
  public
    Kind: TJSConstantKind;
    Value: TJSValue;
    Name: UnicodeString;
    NameId: Integer;
    FunctionProto: TJSFunctionProto;
    RegExpPattern: UnicodeString;
    RegExpFlags: UnicodeString;
    NameCache: TJSNameCacheEntry;
    destructor Destroy; override;
  end;

  TJSConstantList = class(TList)
  public
    function ConstantAt(AIndex: Integer): TJSConstant;
    function AddConstant(AConstant: TJSConstant): Integer;
  end;

  TJSLineEntry = class
  public
    PC: Integer;
    Line: Integer;
    Column: Integer;
    constructor Create(APC, ALine, AColumn: Integer);
  end;

  TJSLineList = class(TList)
  public
    function LineAt(AIndex: Integer): TJSLineEntry;
    procedure AddLine(APC, ALine, AColumn: Integer);
  end;

  TJSHandlerKind = (hkCatch, hkFinally);

  TJSHandler = class
  public
    Kind: TJSHandlerKind;
    TryStart: Integer;
    TryEnd: Integer;
    HandlerPC: Integer;
    ScopeDepth: Integer;
    CatchName: UnicodeString;
    TryId: Integer;
    LoopDepth: Integer;
    constructor Create(AKind: TJSHandlerKind; ATryStart, ATryEnd,
      AHandlerPC: Integer; const ACatchName: UnicodeString;
      AScopeDepth, ATryId: Integer; ALoopDepth: Integer = 0);
  end;

  TJSHandlerList = class(TList)
  public
    function HandlerAt(AIndex: Integer): TJSHandler;
    procedure AddHandler(AHandler: TJSHandler);
  end;

  // Monomorphic inline cache для opGetProp/opPutProp. Помимо собственного
  // data-свойства хранит держателя из prototype-цепочки (не более двух
  // уровней: Instance -> Prototype -> Holder) и версии промежуточного
  // прототипа/держателя, чтобы переопределение метода на прототипе или
  // shadowing собственным свойством инвалидировали запись.
  // EN: Monomorphic inline cache for opGetProp/opPutProp. Besides an own data
  // property it stores the prototype-chain holder (at most two levels:
  // Instance -> Prototype -> Holder) and intermediate/holder shape versions so
  // prototype overrides or own-property shadowing invalidate the entry.
  TJSPropCacheEntry = class
  public
    CachedObj: Pointer;
    CachedVersion: Cardinal;
    CachedEpoch: Cardinal;
    CachedProp: Pointer;
    PropIndex: Integer;
    HolderObj: Pointer;
    HolderVersion: Cardinal;
    HolderEpoch: Cardinal;
    ProtoObj: Pointer;
    ProtoVersion: Cardinal;
    ProtoEpoch: Cardinal;
    constructor Create;
  end;

  TJSChunk = class
  private
    FLineData: PPointerList;
    FLastLineIndex: Integer;
    FPropCaches: TList;
  public
    Code: TMemoryStream;
    Constants: TJSConstantList;
    Lines: TJSLineList;
    constructor Create;
    destructor Destroy; override;
    function PropCacheAt(AIndex: Integer): TJSPropCacheEntry;
    function Position: Integer;
    procedure Emit(AOp: TJSOPCode; AOperand: Integer = 0);
    procedure Patch(APosition, AValue: Integer);
    procedure MarkLine(APC, ALine, AColumn: Integer);
    function AddValue(AValue: TJSValue): Integer;
    function AddName(const AName: UnicodeString; ANameId: Integer): Integer;
    function AddFunction(AProto: TJSFunctionProto): Integer;
    function AddRegExp(const APattern, AFlags: UnicodeString): Integer;
    function ReadOp(APC: Integer): TJSOPCode;
    function ReadOperand(APC: Integer): Integer;
    function LineIndexForPC(APC: Integer): Integer;
    function LineForPC(APC: Integer; out ALine, AColumn: Integer): Boolean;
    function LineRangeForPC(APC: Integer; out ALine, AColumn,
      ASegStart, ASegEnd: Integer): Boolean;
  end;

  TJSModuleFunctionInit = class
  public
    Name: UnicodeString;
    NameId: Integer;
    ProtoIndex: Integer;
    constructor Create(const AName: UnicodeString; ANameId,
      AProtoIndex: Integer);
  end;

  TJSModuleFunctionInitList = class(TList)
  public
    function InitAt(AIndex: Integer): TJSModuleFunctionInit;
    procedure AddInit(AInit: TJSModuleFunctionInit);
  end;

  TJSFunctionProto = class(TJSFunctionCode)
  public
    Chunk: TJSChunk;
    SourceName: UnicodeString;
    MaxStack: Integer;
    IsArrow: Boolean;
    IsMethod: Boolean;
    // Прототип кода eval: кадр такого кода не является отдельным вызовом
    // функции для legacy caller/arguments и должен пропускаться при поиске
    // активного кадра.
    // EN: Eval code prototype: its frame is not a separate function call for
    // legacy caller/arguments and is skipped when locating an active frame.
    IsEval: Boolean;
    IsDefaultDerived: Boolean;
    IsDerivedConstructor: Boolean;
    HasComplexParams: Boolean;
    HasParameterExpressions: Boolean;
    // Есть with или direct eval: identifier-LHS обязан сохранять Reference,
    // иначе RHS/eval может изменить цель записи.
    // EN: There is with or direct eval: identifier LHS must keep Reference, otherwise RHS/eval may
    // EN: change write target.
    // EN: There is with or direct eval: identifier LHS must keep Reference, otherwise RHS/eval may
    // EN: change write target.
    HasDynamicScope: Boolean;
    // Функция или её arrow реально используют arguments (либо direct eval/with
    // может к нему обратиться); иначе VM не создаёт TJSArguments.
    // EN: Function or its arrow actually uses arguments (or direct eval/with may access it);
    // EN: otherwise VM does not create TJSArguments.
    // EN: Function or its arrow actually uses arguments (or direct eval/with may access it);
    // EN: otherwise VM does not create TJSArguments.
    NeedsArguments: Boolean;
    // Locals/params хранятся в TJSFrame.Slots, Env остаётся только внешним.
    // EN: Locals/params are stored in TJSFrame.Slots, Env remains only external.
    UseLocalSlots: Boolean;
    HasLexicalSlots: Boolean;
    // Гибридный режим: часть locals в слотах, часть (captured/lexical) в
    // локальном declarative env; VM обязан создать его при вызове.
    // EN: Hybrid mode: some locals in slots, captured/lexical names in a local
    // declarative env that VM must create on call.
    HasLocalEnv: Boolean;
    BindSelf: Boolean;
    Handlers: TJSHandlerList;
    ParamNames: TJSStringList;
    ParamNameIds: TList;
    SlotNames: TJSStringList;
    SlotNameIds: TList;
    SlotFlags: TList;
    PrivateSources: TJSStringList;
    PrivateTargets: TJSStringList;
    PrivateKinds: TJSStringList;
    IsModule: Boolean;
    // Прототип вычисляется внутри class field/static initializer: direct eval
    // в нём (и в лексически вложенных стрелках) применяет ContainsArguments.
    // EN: This prototype evaluates inside a class field/static initializer:
    // direct eval there (and in lexically nested arrows) applies ContainsArguments.
    InClassFieldInitializer: Boolean;
    // Specifier модуля, которому принадлежит proto; пусто для script/eval.
    // Используется dynamic import (referrer) и import.meta.
    // EN: Specifier of the module owning this proto; empty for script/eval.
    // EN: Used by dynamic import (referrer) and import.meta.
    ModuleSpecifier: UnicodeString;
    // Top-level function declarations, которые module instantiation создаёт
    // до evaluation. ProtoIndex указывает в Chunk.Constants.
    // EN: Top-level function declarations created by module instantiation
    // before evaluation. ProtoIndex points into Chunk.Constants.
    ModuleFunctionInits: TJSModuleFunctionInitList;
    constructor Create(const AName: UnicodeString; AParamCount: Integer;
      AIsStrict: Boolean);
    destructor Destroy; override;
    procedure AddParamName(const AName: UnicodeString; ANameId: Integer);
    function ParamNameIdAt(AIndex: Integer): Integer;
    procedure AddSlotName(const AName: UnicodeString; ANameId: Integer;
      AFlags: Byte = 0);
    function SlotNameIdAt(AIndex: Integer): Integer;
    function SlotFlagsAt(AIndex: Integer): Byte; inline;
    function SlotIsLexical(AIndex: Integer): Boolean; inline;
    function SlotIsConst(AIndex: Integer): Boolean; inline;
    function SlotIndexForNameId(AId: Integer): Integer;
    function ParamSlotIndex(AIndex: Integer): Integer;
    procedure Trace(AHeap: TJSHeap); override;
  end;

function JSOpName(AOp: TJSOPCode): AnsiString;

implementation

function JSOpName(AOp: TJSOPCode): AnsiString;
begin
  case AOp of
    opNop: Result := 'nop';
    opLoadUndefined: Result := 'load_undefined';
    opLoadNull: Result := 'load_null';
    opLoadTrue: Result := 'load_true';
    opLoadFalse: Result := 'load_false';
    opLoadConst: Result := 'load_const';
    opLoadName: Result := 'load_name';
    opLoadNameStrict: Result := 'load_name_strict';
    opStoreName: Result := 'store_name';
    opStoreNameStrict: Result := 'store_name_strict';
    opLoadSlot: Result := 'load_slot';
    opStoreSlot: Result := 'store_slot';
    opLoadSlot2: Result := 'load_slot2';
    opStoreSlotPop: Result := 'store_slot_pop';
    opStoreSlotConstPop: Result := 'store_slot_const_pop';
    opStoreSlotCompletion: Result := 'store_slot_completion';
    opAddSlot: Result := 'add_slot';
    opAddSlot2: Result := 'add_slot2';
    opResolveRefName: Result := 'resolve_ref_name';
    opGetRefValue: Result := 'get_ref_value';
    opGetRefValueStrict: Result := 'get_ref_value_strict';
    opPutRefName: Result := 'put_ref_name';
    opPutRefNameStrict: Result := 'put_ref_name_strict';
    opPutRefKeepOld: Result := 'put_ref_keep_old';
    opPutRefKeepOldStrict: Result := 'put_ref_keep_old_strict';
    opPutVarEnvName: Result := 'put_var_env_name';
    opDeclareVar: Result := 'declare_var';
    opDeclareBodyVar: Result := 'declare_body_var';
    opDeclareEvalVar: Result := 'declare_eval_var';
    opDeleteName: Result := 'delete_name';
    opPushLexScope: Result := 'push_lex_scope';
    opPushVarEnv: Result := 'push_var_env';
    opRenewLexScope: Result := 'renew_lex_scope';
    opDeclareLet: Result := 'declare_let';
    opDeclareConst: Result := 'declare_const';
    opInitializeName: Result := 'initialize_name';
    opInitializeSlot: Result := 'initialize_slot';
    opResetSlot: Result := 'reset_slot';
    opLoadSuperProp: Result := 'load_super_prop';
    opLoadSuperPropDyn: Result := 'load_super_prop_dyn';
    opPutSuperProp: Result := 'put_super_prop';
    opPutSuperPropStrict: Result := 'put_super_prop_strict';
    opPutSuperPropDyn: Result := 'put_super_prop_dyn';
    opPutSuperPropDynStrict: Result := 'put_super_prop_dyn_strict';
    opThrowSuperDelete: Result := 'throw_super_delete';
    opLoadNewTarget: Result := 'load_new_target';
    opLoadThis: Result := 'load_this';
    opLoadArgument: Result := 'load_argument';
    opLoadRest: Result := 'load_rest';
    opPop: Result := 'pop';
    opDup: Result := 'dup';
    opDup2: Result := 'dup2';
    opSwap: Result := 'swap';
    opSwapUnder: Result := 'swap_under';
    opRot4: Result := 'rot4';
    opNewObject: Result := 'new_object';
    opNewArray: Result := 'new_array';
    opNewClosure: Result := 'new_closure';
    opInitClass: Result := 'init_class';
    opSetClassFields: Result := 'set_class_fields';
    opSetClassHomeObject: Result := 'set_class_home_object';
    opSetHomeObject: Result := 'set_home_object';
    opFreezeObject: Result := 'freeze_object';
    opSetFunctionNameConst: Result := 'set_function_name_const';
    opSetFunctionNameUnder: Result := 'set_function_name_under';
    opPushScope: Result := 'push_scope';
    opPopScope: Result := 'pop_scope';
    opGetProp: Result := 'get_prop';
    opDupGetProp: Result := 'dup_get_prop';
    opGetThisProp: Result := 'get_this_prop';
    opGetSlotProp: Result := 'get_slot_prop';
    opGetSlotPropDyn: Result := 'get_slot_prop_dyn';
    opGetIndexedBaseProp: Result := 'get_indexed_base_prop';
    opGetIndexedBasePropDyn: Result := 'get_indexed_base_prop_dyn';
    opGetPropDyn: Result := 'get_prop_dyn';
    opPutProp: Result := 'put_prop';
    opPutPropStrict: Result := 'put_prop_strict';
    opPutPropDyn: Result := 'put_prop_dyn';
    opPutPropDynStrict: Result := 'put_prop_dyn_strict';
    opInitPropDyn: Result := 'init_prop_dyn';
    opDefineField: Result := 'define_field';
    opDefineFieldDyn: Result := 'define_field_dyn';
    opNewPrivatePrefix: Result := 'new_private_prefix';
    opPrivateFieldGet: Result := 'private_field_get';
    opPrivateMethodGet: Result := 'private_method_get';
    opPrivateAccessorGet: Result := 'private_accessor_get';
    opPrivateFieldPut: Result := 'private_field_put';
    opPrivateMethodPut: Result := 'private_method_put';
    opPrivateAccessorPut: Result := 'private_accessor_put';
    opPrivateFieldAdd: Result := 'private_field_add';
    opPrivateMethodDefine: Result := 'private_method_define';
    opPrivateGetterDefine: Result := 'private_getter_define';
    opPrivateSetterDefine: Result := 'private_setter_define';
    opPrivateBrand: Result := 'private_brand';
    opPrivateIn: Result := 'private_in';
    opDeleteProp: Result := 'delete_prop';
    opDeletePropStrict: Result := 'delete_prop_strict';
    opDeletePropDyn: Result := 'delete_prop_dyn';
    opDeletePropDynStrict: Result := 'delete_prop_dyn_strict';
    opPutGetter: Result := 'put_getter';
    opPutSetter: Result := 'put_setter';
    opDefineMethod: Result := 'define_method';
    opDefineGetter: Result := 'define_getter';
    opDefineSetter: Result := 'define_setter';
    opDefineMethodDyn: Result := 'define_method_dyn';
    opDefineGetterDyn: Result := 'define_getter_dyn';
    opDefineSetterDyn: Result := 'define_setter_dyn';
    opArrayAppend: Result := 'array_append';
    opArrayHole: Result := 'array_hole';
    opArraySpread: Result := 'array_spread';
    opSpreadObject: Result := 'spread_object';
    opArrayRest: Result := 'array_rest';
    opObjectRest: Result := 'object_rest';
    opDestructGetIterator: Result := 'destruct_get_iterator';
    opDestructStep: Result := 'destruct_step';
    opDestructSkipStep: Result := 'destruct_skip_step';
    opDestructRest: Result := 'destruct_rest';
    opDestructCloseNormal: Result := 'destruct_close_normal';
    opDestructCloseAbrupt: Result := 'destruct_close_abrupt';
    opDestructToPropertyKey: Result := 'destruct_to_property_key';
    opRequireCoercible: Result := 'require_coercible';
    opAdd: Result := 'add';
    opSub: Result := 'sub';
    opMul: Result := 'mul';
    opDiv: Result := 'div';
    opMod: Result := 'mod';
    opPow: Result := 'pow';
    opBitAnd: Result := 'bit_and';
    opBitOr: Result := 'bit_or';
    opBitXor: Result := 'bit_xor';
    opShl: Result := 'shl';
    opShr: Result := 'shr';
    opUShr: Result := 'ushr';
    opNeg: Result := 'neg';
    opPos: Result := 'pos';
    opBitNot: Result := 'bit_not';
    opNot: Result := 'not';
    opIsNullish: Result := 'is_nullish';
    opTypeOf: Result := 'typeof';
    opTypeOfName: Result := 'typeof_name';
    opToString: Result := 'to_string';
    opVoid: Result := 'void';
    opInc: Result := 'inc';
    opDec: Result := 'dec';
    opPreIncName: Result := 'pre_inc_name';
    opPreDecName: Result := 'pre_dec_name';
    opPostIncName: Result := 'post_inc_name';
    opPostDecName: Result := 'post_dec_name';
    opPreIncNameStrict: Result := 'pre_inc_name_strict';
    opPreDecNameStrict: Result := 'pre_dec_name_strict';
    opPostIncNameStrict: Result := 'post_inc_name_strict';
    opPostDecNameStrict: Result := 'post_dec_name_strict';
    opPreIncSlot: Result := 'pre_inc_slot';
    opPreDecSlot: Result := 'pre_dec_slot';
    opPostIncSlot: Result := 'post_inc_slot';
    opPostDecSlot: Result := 'post_dec_slot';
    opIncSlotPop: Result := 'inc_slot_pop';
    opDecSlotPop: Result := 'dec_slot_pop';
    opBitAndConst: Result := 'bit_and_const';
    opBitOrConst: Result := 'bit_or_const';
    opBitAndConstSlot: Result := 'bit_and_const_slot';
    opBitOrConstSlot: Result := 'bit_or_const_slot';
    opEq: Result := 'eq';
    opNe: Result := 'ne';
    opStrictEq: Result := 'strict_eq';
    opStrictNe: Result := 'strict_ne';
    opLt: Result := 'lt';
    opGt: Result := 'gt';
    opLe: Result := 'le';
    opGe: Result := 'ge';
    opIn: Result := 'in';
    opInstanceOf: Result := 'instanceof';
    opForInInit: Result := 'for_in_init';
    opForInNext: Result := 'for_in_next';
    opForOfInit: Result := 'for_of_init';
    opForOfNext: Result := 'for_of_next';
    opForOfClose: Result := 'for_of_close';
    opGetAsyncIterator: Result := 'get_async_iterator';
    opAsyncIteratorClose: Result := 'async_iterator_close';
    opRequireObject: Result := 'require_object';
    opJump: Result := 'jump';
    opJumpIfFalse: Result := 'jump_if_false';
    opJumpIfTrue: Result := 'jump_if_true';
    opCall: Result := 'call';
    opCallEval: Result := 'call_eval';
    opCallEvalStrict: Result := 'call_eval_strict';
    opCallSuper: Result := 'call_super';
    opCallSuperSpread: Result := 'call_super_spread';
    opCallSpread: Result := 'call_spread';
    opCallSpreadStrict: Result := 'call_spread_strict';
    opTailCall: Result := 'tail_call';
    opConstruct: Result := 'construct';
    opConstructSpread: Result := 'construct_spread';
    opSetObjectProto: Result := 'set_object_proto';
    opSaveTryDepth: Result := 'save_try_depth';
    opPushTrySuppress: Result := 'push_try_suppress';
    opPushLoopSuppress: Result := 'push_loop_suppress';
    opSetSuppressHigh: Result := 'set_suppress_high';
    opPopSuppress: Result := 'pop_suppress';
    opSetCompletion: Result := 'set_completion';
    opResetCompletion: Result := 'reset_completion';
    opClearCompletion: Result := 'clear_completion';
    opLoadCompletion: Result := 'load_completion';
    opGeneratorStart: Result := 'generator_start';
    opYield: Result := 'yield';
    opYieldStar: Result := 'yield_star';
    opAsyncYieldStar: Result := 'async_yield_star';
    opYieldCheckReturn: Result := 'yield_check_return';
    opAwait: Result := 'await';
    opImport: Result := 'import';
    opImportMeta: Result := 'import_meta';
    opUsingCheck: Result := 'using_check';
    opUsingDispose: Result := 'using_dispose';
    opUsingDisposeAsync: Result := 'using_dispose_async';
    opReturn: Result := 'return';
    opThrow: Result := 'throw';
  else
    Result := 'unknown';
  end;
end;

destructor TJSConstant.Destroy;
begin
  if (Kind = ckFunction) and (FunctionProto <> nil) then
    FunctionProto.Release;
  inherited Destroy;
end;

function TJSConstantList.ConstantAt(AIndex: Integer): TJSConstant;
begin
  Result := TJSConstant(List^[AIndex]);
end;

function TJSConstantList.AddConstant(AConstant: TJSConstant): Integer;
begin
  Result := inherited Add(Pointer(AConstant));
end;

constructor TJSLineEntry.Create(APC, ALine, AColumn: Integer);
begin
  inherited Create;
  PC := APC;
  Line := ALine;
  Column := AColumn;
end;

function TJSLineList.LineAt(AIndex: Integer): TJSLineEntry;
begin
  Result := TJSLineEntry(List^[AIndex]);
end;

procedure TJSLineList.AddLine(APC, ALine, AColumn: Integer);
begin
  inherited Add(Pointer(TJSLineEntry.Create(APC, ALine, AColumn)));
end;

constructor TJSHandler.Create(AKind: TJSHandlerKind; ATryStart, ATryEnd,
  AHandlerPC: Integer; const ACatchName: UnicodeString; AScopeDepth,
  ATryId: Integer; ALoopDepth: Integer);
begin
  inherited Create;
  Kind := AKind;
  TryStart := ATryStart;
  TryEnd := ATryEnd;
  HandlerPC := AHandlerPC;
  CatchName := ACatchName;
  ScopeDepth := AScopeDepth;
  TryId := ATryId;
  LoopDepth := ALoopDepth;
end;

function TJSHandlerList.HandlerAt(AIndex: Integer): TJSHandler;
begin
  Result := TJSHandler(List^[AIndex]);
end;

procedure TJSHandlerList.AddHandler(AHandler: TJSHandler);
begin
  inherited Add(Pointer(AHandler));
end;

constructor TJSPropCacheEntry.Create;
begin
  inherited Create;
  CachedObj := nil;
  CachedVersion := 0;
  CachedEpoch := 0;
  CachedProp := nil;
  PropIndex := -1;
  HolderObj := nil;
  HolderVersion := 0;
  HolderEpoch := 0;
  ProtoObj := nil;
  ProtoVersion := 0;
  ProtoEpoch := 0;
end;

constructor TJSChunk.Create;
begin
  inherited Create;
  Code := TMemoryStream.Create;
  Constants := TJSConstantList.Create;
  Lines := TJSLineList.Create;
  FPropCaches := TList.Create;
  FLineData := nil;
  FLastLineIndex := -1;
end;

destructor TJSChunk.Destroy;
var
  I: Integer;
begin
  Code.Free;
  for I := 0 to Constants.Count - 1 do
    Constants.ConstantAt(I).Free;
  Constants.Free;
  for I := 0 to Lines.Count - 1 do
    Lines.LineAt(I).Free;
  Lines.Free;
  for I := 0 to FPropCaches.Count - 1 do
    TObject(FPropCaches[I]).Free;
  FPropCaches.Free;
  inherited Destroy;
end;

function TJSChunk.PropCacheAt(AIndex: Integer): TJSPropCacheEntry;
begin
  while FPropCaches.Count <= AIndex do
    FPropCaches.Add(nil);
  Result := TJSPropCacheEntry(FPropCaches[AIndex]);
  if Result = nil then
  begin
    Result := TJSPropCacheEntry.Create;
    FPropCaches[AIndex] := Pointer(Result);
  end;
end;

function TJSChunk.Position: Integer;
begin
  Result := Code.Position;
end;

// Инструкция всегда 5 байт: 1 байт opcode + 32-битный little-endian операнд.
// EN: Instruction is always 5 bytes: 1 opcode byte + 32-bit little-endian operand.
// EN: Instruction is always 5 bytes: 1 opcode byte + 32-bit little-endian operand.
procedure TJSChunk.Emit(AOp: TJSOPCode; AOperand: Integer);
var
  B: Byte;
  V: LongInt;
begin
  B := Byte(AOp);
  Code.WriteBuffer(B, 1);
  V := LongInt(AOperand);
  Code.WriteBuffer(V, 4);
end;

// Патчинг абсолютного байтового смещения перехода без изменения позиции
// потока (используется после генерации тела цикла/switch).
// EN: Patch absolute jump byte offset without changing stream position (used after generating
// EN: loop/switch body).
// EN: Patch absolute jump byte offset without changing stream position (used after generating
// EN: loop/switch body).
procedure TJSChunk.Patch(APosition, AValue: Integer);
var
  Old: Int64;
  V: LongInt;
begin
  Old := Code.Position;
  Code.Position := APosition + 1;
  V := LongInt(AValue);
  Code.WriteBuffer(V, 4);
  Code.Position := Old;
end;

// Таблица pc→строка/колонка для ошибок; повторная запись для того же PC
// игнорируется.
// Несколько узлов (блок/try и первый оператор внутри) могут находиться на
// одном PC. Более поздняя, внутренняя метка точнее, поэтому заменяет
// предыдущую запись для того же PC, а не отбрасывается.
// EN: pc->line/column table for errors; repeated record for same PC is ignored.
// EN: Several nodes (block/try and first inner statement) may share one PC.
// EN: A later, inner mark is more precise, so it replaces previous record for
// EN: the same PC instead of being discarded.
procedure TJSChunk.MarkLine(APC, ALine, AColumn: Integer);
var
  E: TJSLineEntry;
begin
  FLineData := nil;
  FLastLineIndex := -1;
  if (Lines.Count > 0) and (Lines.LineAt(Lines.Count - 1).PC = APC) then
  begin
    E := Lines.LineAt(Lines.Count - 1);
    E.Line := ALine;
    E.Column := AColumn;
    Exit;
  end;
  Lines.AddLine(APC, ALine, AColumn);
end;

// Пул примитивных констант. Объекты и функции сюда не попадают: объектные
// литералы создаются опкодами, функции — ckFunction, regexp — ckRegExp.
// EN: Pool of primitive constants. Objects and functions do not go here: object literals are
// EN: created by opcodes, functions by ckFunction, regexps by ckRegExp.
// EN: Pool of primitive constants. Objects and functions do not go here: object literals are
// EN: created by opcodes, functions by ckFunction, regexps by ckRegExp.
function TJSChunk.AddValue(AValue: TJSValue): Integer;
var
  C: TJSConstant;
begin
  if (AValue = nil) or AValue.IsObject then
    raise EJSInternalError.Create('bytecode constants must be primitives');
  C := TJSConstant.Create;
  C.Kind := ckValue;
  C.Value := AValue;
  Result := Constants.AddConstant(C);
end;

// Имена дедуплицируются по NameId; текст сохраняется для debug, with и
// global-object, но hot lookup идёт по integer.
// EN: Names are deduplicated by NameId; text is kept for debug, with, and global object, but hot
// EN: lookup uses integer.
// EN: Names are deduplicated by NameId; text is kept for debug, with, and global object, but hot
// EN: lookup uses integer.
function TJSChunk.AddName(const AName: UnicodeString; ANameId: Integer): Integer;
var
  I: Integer;
  C: TJSConstant;
begin
  for I := 0 to Constants.Count - 1 do
  begin
    C := Constants.ConstantAt(I);
    if (C.Kind = ckName) and (C.NameId = ANameId) then
      Exit(I);
  end;
  C := TJSConstant.Create;
  C.Kind := ckName;
  C.Name := AName;
  C.NameId := ANameId;
  Result := Constants.AddConstant(C);
end;

// Забирает владение вложенным прототипом; освобождение — через Release
// при уничтожении TJSConstant.
// EN: Takes ownership of nested prototype; freed via Release when TJSConstant is destroyed.
// EN: Takes ownership of nested prototype; freed via Release when TJSConstant is destroyed.
function TJSChunk.AddFunction(AProto: TJSFunctionProto): Integer;
var
  C: TJSConstant;
begin
  C := TJSConstant.Create;
  C.Kind := ckFunction;
  C.FunctionProto := AProto;
  Result := Constants.AddConstant(C);
end;

function TJSChunk.AddRegExp(const APattern, AFlags: UnicodeString): Integer;
var
  C: TJSConstant;
begin
  C := TJSConstant.Create;
  C.Kind := ckRegExp;
  C.RegExpPattern := APattern;
  C.RegExpFlags := AFlags;
  Result := Constants.AddConstant(C);
end;

function TJSChunk.ReadOp(APC: Integer): TJSOPCode;
var
  B: Byte;
begin
  if (Code.Memory = nil) or (APC < 0) or (APC >= Code.Size) then
    Exit(opNop);
  B := PByte(PtrUInt(Code.Memory) + PtrUInt(APC))^;
  Result := TJSOPCode(B);
end;

function TJSChunk.ReadOperand(APC: Integer): Integer;
var
  P: PLongInt;
begin
  if (Code.Memory = nil) or (APC + 4 >= Code.Size) then
    Exit(0);
  P := PLongInt(PtrUInt(Code.Memory) + PtrUInt(APC + 1));
  Result := P^;
end;

// Индекс последней записи pc/line с PC <= APC. Бинарный поиск: таблица
// строк может быть большой, а lookup выполняется в горячем цикле VM.
// EN: Index of last pc/line record with PC <= APC. Binary search: line table can be large and
// EN: lookup runs in VM hot loop.
// EN: Index of last pc/line record with PC <= APC. Binary search: line table can be large and
// EN: lookup runs in VM hot loop.
function TJSChunk.LineIndexForPC(APC: Integer): Integer;
var
  Lo, Hi, Mid, I: Integer;
  P: PPointerList;
begin
  if FLineData = nil then
    FLineData := Lines.List;
  P := FLineData;
  Hi := Lines.Count - 1;
  Result := -1;
  if Hi < 0 then
    Exit;
  // Сначала пробуем соседние записи от прошлого lookup: последовательное
  // исполнение и переходы по строкам часто попадают в них.
  // EN: First try neighboring records from previous lookup: sequential execution and line jumps
  // EN: often hit them.
  // EN: First try neighboring records from previous lookup: sequential execution and line jumps
  // EN: often hit them.
  I := FLastLineIndex;
  if (I >= 0) and (I <= Hi) then
  begin
    if (TJSLineEntry(P^[I]).PC <= APC) and
      ((I = Hi) or (TJSLineEntry(P^[I + 1]).PC > APC)) then
    begin
      Result := I;
      Exit;
    end;
    if (I < Hi) and (TJSLineEntry(P^[I + 1]).PC <= APC) and
      ((I + 1 = Hi) or (TJSLineEntry(P^[I + 2]).PC > APC)) then
    begin
      Result := I + 1;
      FLastLineIndex := Result;
      Exit;
    end;
    if (I > 0) and (TJSLineEntry(P^[I - 1]).PC <= APC) and
      (TJSLineEntry(P^[I]).PC > APC) then
    begin
      Result := I - 1;
      FLastLineIndex := Result;
      Exit;
    end;
  end;
  Lo := 0;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if TJSLineEntry(P^[Mid]).PC <= APC then
    begin
      Result := Mid;
      Lo := Mid + 1;
    end
    else
      Hi := Mid - 1;
  end;
  FLastLineIndex := Result;
end;

function TJSChunk.LineForPC(APC: Integer; out ALine, AColumn: Integer): Boolean;
var
  I: Integer;
  E: TJSLineEntry;
begin
  ALine := 0;
  AColumn := 0;
  I := LineIndexForPC(APC);
  Result := I >= 0;
  if Result then
  begin
    E := TJSLineEntry(FLineData^[I]);
    ALine := E.Line;
    AColumn := E.Column;
  end;
end;

// Возвращает не только строку, но и диапазон PC, где она действует. VM
// кэширует диапазон, чтобы не обращаться к LineForPC на каждой инструкции.
// EN: Returns not only line but also PC range where it applies. VM caches the range to avoid
// EN: calling LineForPC on every instruction.
// EN: Returns not only line but also PC range where it applies. VM caches the range to avoid
// EN: calling LineForPC on every instruction.
function TJSChunk.LineRangeForPC(APC: Integer; out ALine, AColumn,
  ASegStart, ASegEnd: Integer): Boolean;
var
  I: Integer;
  E: TJSLineEntry;
  P: PPointerList;
begin
  ALine := 0;
  AColumn := 0;
  I := LineIndexForPC(APC);
  P := FLineData;
  if I < 0 then
  begin
    ASegStart := 0;
    if Lines.Count > 0 then
      ASegEnd := TJSLineEntry(P^[0]).PC - 1
    else
      ASegEnd := MaxInt;
    Exit(False);
  end;
  E := TJSLineEntry(P^[I]);
  ALine := E.Line;
  AColumn := E.Column;
  ASegStart := E.PC;
  if I + 1 < Lines.Count then
    ASegEnd := TJSLineEntry(P^[I + 1]).PC - 1
  else
    ASegEnd := MaxInt;
  Result := True;
end;

constructor TJSModuleFunctionInit.Create(const AName: UnicodeString;
  ANameId, AProtoIndex: Integer);
begin
  inherited Create;
  Name := AName;
  NameId := ANameId;
  ProtoIndex := AProtoIndex;
end;

function TJSModuleFunctionInitList.InitAt(AIndex: Integer): TJSModuleFunctionInit;
begin
  Result := TJSModuleFunctionInit(List^[AIndex]);
end;

procedure TJSModuleFunctionInitList.AddInit(AInit: TJSModuleFunctionInit);
begin
  inherited Add(Pointer(AInit));
end;

constructor TJSFunctionProto.Create(const AName: UnicodeString;
  AParamCount: Integer; AIsStrict: Boolean);
begin
  inherited Create;
  Name := AName;
  ParamCount := AParamCount;
  IsStrict := AIsStrict;
  Chunk := TJSChunk.Create;
  SourceName := '';
  MaxStack := 0;
  IsArrow := False;
  IsEval := False;
  IsClassConstructor := False;
  IsMethod := False;
  IsDefaultDerived := False;
  IsDerivedConstructor := False;
  HasComplexParams := False;
  HasParameterExpressions := False;
  HasDynamicScope := False;
  NeedsArguments := False;
  UseLocalSlots := False;
  HasLexicalSlots := False;
  HasLocalEnv := False;
  MaxStack := 0;
  Handlers := TJSHandlerList.Create;
  ParamNames := TJSStringList.Create;
  ParamNameIds := TList.Create;
  SlotNames := TJSStringList.Create;
  SlotNameIds := TList.Create;
  SlotFlags := TList.Create;
  PrivateSources := TJSStringList.Create;
  PrivateTargets := TJSStringList.Create;
  PrivateKinds := TJSStringList.Create;
  IsModule := False;
  InClassFieldInitializer := False;
  ModuleSpecifier := '';
  ModuleFunctionInits := TJSModuleFunctionInitList.Create;
end;

// Живой прототип удерживает свои ckValue-константы; вложенные прототипы
// обходятся рекурсивно, пока на них есть ссылки.
// EN: Live prototype retains its ckValue constants; nested prototypes are
// EN: traversed recursively while they are referenced.
procedure TJSFunctionProto.AddParamName(const AName: UnicodeString;
  ANameId: Integer);
var
  I: Integer;
begin
  I := ParamNames.AddName(AName);
  if I >= ParamNameIds.Count then
    ParamNameIds.Add(Pointer(PtrInt(ANameId)))
  else
    ParamNameIds[I] := Pointer(PtrInt(ANameId));
end;

function TJSFunctionProto.ParamNameIdAt(AIndex: Integer): Integer;
begin
  Result := Integer(PtrInt(ParamNameIds[AIndex]));
end;

procedure TJSFunctionProto.AddSlotName(const AName: UnicodeString;
  ANameId: Integer; AFlags: Byte);
var
  I: Integer;
begin
  I := SlotNames.AddName(AName);
  if I >= SlotNameIds.Count then
    SlotNameIds.Add(Pointer(PtrInt(ANameId)))
  else
    SlotNameIds[I] := Pointer(PtrInt(ANameId));
  while SlotFlags.Count <= I do
    SlotFlags.Add(nil);
  SlotFlags[I] := Pointer(PtrInt(AFlags));
end;

function TJSFunctionProto.SlotNameIdAt(AIndex: Integer): Integer;
begin
  Result := Integer(PtrInt(SlotNameIds[AIndex]));
end;

function TJSFunctionProto.SlotFlagsAt(AIndex: Integer): Byte;
begin
  if (AIndex < 0) or (AIndex >= SlotFlags.Count) then
    Result := 0
  else
    Result := Byte(PtrInt(SlotFlags[AIndex]));
end;

function TJSFunctionProto.SlotIsLexical(AIndex: Integer): Boolean;
begin
  Result := (SlotFlagsAt(AIndex) and JSSlotFlagLexical) <> 0;
end;

function TJSFunctionProto.SlotIsConst(AIndex: Integer): Boolean;
begin
  Result := (SlotFlagsAt(AIndex) and JSSlotFlagConst) <> 0;
end;

function TJSFunctionProto.SlotIndexForNameId(AId: Integer): Integer;
var
  I: Integer;
begin
  if AId <= 0 then
    Exit(-1);
  for I := 0 to SlotNameIds.Count - 1 do
    if Integer(PtrInt(SlotNameIds[I])) = AId then
      Exit(I);
  Result := -1;
end;

function TJSFunctionProto.ParamSlotIndex(AIndex: Integer): Integer;
begin
  if (AIndex < 0) or (AIndex >= ParamNameIds.Count) then
    Exit(-1);
  Result := SlotIndexForNameId(ParamNameIdAt(AIndex));
end;

procedure TJSFunctionProto.Trace(AHeap: TJSHeap);
var
  I: Integer;
  C: TJSConstant;
begin
  for I := 0 to Chunk.Constants.Count - 1 do
  begin
    C := Chunk.Constants.ConstantAt(I);
    case C.Kind of
      ckValue:
        if C.Value <> nil then
          AHeap.MarkValue(C.Value);
      ckFunction:
        if C.FunctionProto <> nil then
          C.FunctionProto.Trace(AHeap);
    end;
  end;
end;

destructor TJSFunctionProto.Destroy;
var
  I: Integer;
begin
  for I := 0 to Handlers.Count - 1 do
    Handlers.HandlerAt(I).Free;
  Handlers.Free;
  Chunk.Free;
  if ParamNames <> nil then
    ParamNames.Free;
  ParamNameIds.Free;
  if SlotNames <> nil then
    SlotNames.Free;
  SlotNameIds.Free;
  SlotFlags.Free;
  if PrivateSources <> nil then
    PrivateSources.Free;
  if PrivateTargets <> nil then
    PrivateTargets.Free;
  if PrivateKinds <> nil then
    PrivateKinds.Free;
  while ModuleFunctionInits.Count > 0 do
  begin
    ModuleFunctionInits.InitAt(0).Free;
    ModuleFunctionInits.Delete(0);
  end;
  ModuleFunctionInits.Free;
  inherited Destroy;
end;

end.
