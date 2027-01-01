unit jsmodules;
{$mode objfpc}{$H+}

{ jsmodules — ES2015 modules (MOD-1/MOD-2/MOD-4).
  Модули принадлежат realm: TJSModuleManager создаётся per-realm, записи/
  namespace/TLA Promise используют GlobalEnv своего realm; dynamic import и
  import.meta выполняются в realm вызывающего кода.
  Назначение: module goal parse/compile, module records, статические
  import/export, live bindings, линковка с циклами, per-engine кэш,
  module namespace, host-loader callbacks, completion Promise (ASY-4),
  dynamic import()/import.meta (MOD-4) и import attributes/JSON-модули (MOD-5).
  Устройство: TJSModuleManager загружает граф через TJSModuleHost, создаёт
  TJSModuleRecord/TJSEnv для каждого модуля, инстанцирует top-level bindings
  (var/function/let/const/class) и разрешает импорты/экспорты по module
  semantics. Импортируемые имена — неизменяемые alias-ы на bindings
  экспортёра; свойства namespace — accessor-ы с нативным getter-ом, читающим
  binding live (включая hot path opGetProp/GetById). Top-level module code
  исполняется в declarative env с outer = global env, `this` = undefined.
  Evaluation асинхронна: зависимости ожидаются через completion Promise,
  top-level await резюмируется через TJSAsyncContext, запись переходит в
  jmsEvaluated/jmsErrored после settle. MOD-5 учитывает тип модуля в кэше и
  создаёт synthetic JSON-record с default export. Dynamic import возвращает Promise и
  загружает/evaluates модуль в микрозадаче, используя тот же кэш и graph;
  ошибки доставки превращает в rejected Promise; import.meta —
  стабильный объект record-а, наполняемый host-ом. ResolveExport разрешает
  import/re-export binding-ы канонически (включая namespace-объекты и
  `export * as`), а DFS/TLA-порядок учитывает CycleRoot/DFS-индекс.
  Namespace реализует exotic [[Get]]/[[Set]]/[[DefineOwnProperty]]/[[Delete]]
  и Symbol.toStringTag; `export {} from` регистрирует ModuleRequest.
  Ошибки parse/load/link сохраняются в TJSModuleRecord.ErrorValue (с
  трассировкой GC), поэтому повторный EvaluateModule/import errored-модуля
  с nil EvalPromise пробрасывает тот же JS-тип ошибки (SyntaxError/TypeError).
  Связи: использует jsparser/jscompiler/jsvm/jscore; вызывается из jsengine.
  EN: jsmodules — ES2015 modules (MOD-1/MOD-2/MOD-4).
  Purpose: module-goal parsing/compilation, module records, static
  import/export, live bindings, cyclic linking, per-engine cache, module
  namespaces, host loader callbacks, a completion Promise (ASY-4), dynamic
  import(), import.meta (MOD-4), and import attributes/JSON modules (MOD-5).
  Design: TJSModuleManager loads the graph through TJSModuleHost, creates a
  TJSModuleRecord/TJSEnv per module, instantiates top-level bindings
  (var/function/let/const/class), and resolves imports/exports by module
  semantics. Imported names are immutable aliases of exporter bindings;
  namespace properties are accessors whose native getter reads the binding
  live (including the opGetProp/GetById fast path). Top-level module code runs in a
  declarative env with the global env as outer and `this` = undefined.
  Evaluation is asynchronous: dependencies are awaited through completion
  Promises, top-level await resumes through TJSAsyncContext, and the record
  becomes jmsEvaluated/jmsErrored after settlement. MOD-5 keys the cache by
  module type and creates a synthetic JSON record with a default export.
  Dynamic import returns a
  Promise and loads/evaluates the module in a microtask using the same
  cache/graph; delivery errors become rejected Promises;
  import.meta is a stable host-populated object per record. ResolveExport
  canonicalizes import/re-export bindings (including namespace objects and
  `export * as`), and DFS/TLA ordering honors CycleRoot/DFS indices. Namespace
  implements exotic [[Get]]/[[Set]]/[[DefineOwnProperty]]/[[Delete]] and
  Symbol.toStringTag; `export {} from` registers a ModuleRequest.
  Links: uses jsparser/jscompiler/jsvm/jscore; called from jsengine. }

interface

uses
  SysUtils, Classes, jscore, jsast, jslexer, jsparser, jscompiler, jsopcode,
  jsvm;

type
  TJSModuleRecord = class;
  TJSModuleRecordList = class;
  TJSModuleNamespace = class;

  TJSModuleStatus = (jmsLoaded, jmsInstantiating, jmsResolving, jmsEvaluating,
    jmsEvaluated, jmsErrored);

  // Хост задаёт политику путей и загрузку исходников. Resolve может вернуть
  // пустую строку, Load — AFound=False; это link-time ошибки.
  // EN: Host owns path policy and source loading. Resolve may return an empty
  // string, Load may set AFound=False; both are link-time errors.
  TJSModuleHost = class
  public
    function Resolve(const ASpecifier, AReferrer: UnicodeString): UnicodeString;
      virtual;
    function Load(const ASpecifier: UnicodeString;
      out AFound: Boolean): UnicodeString; virtual; abstract;
    // Хост может наполнить стабильный import.meta модуля. Вызывается один
    // раз при первом доступе; по умолчанию объект остаётся пустым.
    // EN: Host may populate the stable import.meta object. Called once on
    // first access; by default the object stays empty.
    procedure PopulateImportMeta(const ASpecifier: UnicodeString;
      const AMeta: TJSValue); virtual;
    // JSON module loading is delegated to the host/engine JSON parser.
    // EN: JSON module loading is delegated to the host/engine JSON parser.
    function ParseJSON(const ASource: UnicodeString): TJSValue; virtual;
  end;

  TJSModuleNameList = class(TList)
  public
    destructor Destroy; override;
    function NameAt(AIndex: Integer): UnicodeString;
    function AddName(const AName: UnicodeString): Integer;
    function AddNameRaw(const AName: UnicodeString): Integer;
    function Clone: TJSModuleNameList;
    function HasName(const AName: UnicodeString): Boolean;
    procedure Clear; override;
    procedure Sort;
  end;

  // Запрос модуля включает тип: JS и JSON с одним specifier — разные записи.
  // EN: A module request includes the type: JS and JSON with one specifier are
  // distinct records.
  TJSModuleRequest = class
  public
    Specifier: UnicodeString;
    ModuleType: UnicodeString;
    constructor Create(const ASpecifier, AModuleType: UnicodeString);
  end;

  TJSModuleRequestList = class(TList)
  public
    destructor Destroy; override;
    function RequestAt(AIndex: Integer): TJSModuleRequest;
    procedure AddRequest(const ASpecifier, AModuleType: UnicodeString);
  end;

  TJSModuleBindingInfo = class
  public
    Name: UnicodeString;
    NameId: Integer;
    IsVar: Boolean;
    IsFunction: Boolean;
    IsConst: Boolean;
    IsImport: Boolean;
    IsDefaultExpr: Boolean;
    constructor Create(const AName: UnicodeString; ANameId: Integer;
      AIsVar, AIsFunction, AIsConst, AIsImport, AIsDefaultExpr: Boolean);
  end;

  TJSModuleBindingInfoList = class(TList)
  public
    destructor Destroy; override;
    function InfoAt(AIndex: Integer): TJSModuleBindingInfo;
    function Find(const AName: UnicodeString): TJSModuleBindingInfo;
    procedure AddInfo(AInfo: TJSModuleBindingInfo);
  end;

  TJSModuleImportEntry = class
  public
    ModuleSpecifier: UnicodeString;
    ModuleType: UnicodeString;
    ImportName: UnicodeString;
    LocalName: UnicodeString;
    LocalNameId: Integer;
    IsNamespace: Boolean;
    TargetModule: TJSModuleRecord;
    TargetBinding: TJSBinding;
    TargetEnv: TJSEnv;
    constructor Create(const AModuleSpecifier, AModuleType, AImportName,
      ALocalName: UnicodeString; ALocalNameId: Integer);
  end;

  TJSModuleImportList = class(TList)
  public
    destructor Destroy; override;
    function EntryAt(AIndex: Integer): TJSModuleImportEntry;
    procedure AddEntry(AEntry: TJSModuleImportEntry);
  end;

  TJSModuleExportEntry = class
  public
    ExportName: UnicodeString;
    LocalName: UnicodeString;
    ModuleSpecifier: UnicodeString;
    ModuleType: UnicodeString;
    ImportName: UnicodeString;
    IsStar: Boolean;
    TargetModule: TJSModuleRecord;
    Binding: TJSBinding;
    BindingEnv: TJSEnv;
    constructor Create(const AExportName, ALocalName, AModuleSpecifier,
      AModuleType, AImportName: UnicodeString; AIsStar: Boolean);
  end;

  TJSModuleExportList = class(TList)
  public
    destructor Destroy; override;
    function EntryAt(AIndex: Integer): TJSModuleExportEntry;
    function Find(const AExportName: UnicodeString): TJSModuleExportEntry;
    procedure AddEntry(AEntry: TJSModuleExportEntry);
  end;

  TJSModuleRecord = class
  public
    Specifier: UnicodeString;
    ModuleType: UnicodeString;
    Source: UnicodeString;
    Proto: TJSFunctionProto;
    Env: TJSEnv;
    Namespace: TJSModuleNamespace;
    NamespaceBinding: TJSBinding;
    ImportMeta: TJSValue;
    JsonValue: TJSValue;
    Bindings: TJSModuleBindingInfoList;
    Imports: TJSModuleImportList;
    ExportEntries: TJSModuleExportList;
    Requested: TJSModuleRequestList;
    Dependencies: TJSModuleRecordList;
    Status: TJSModuleStatus;
    ErrorText: UnicodeString;
    // Значение ошибки load/parse/link для повторных EvaluateModule/import,
    // когда EvalPromise ещё не создан; трассируется GC.
    // EN: Error value for load/parse/link failures on repeated
    // EvaluateModule/import when EvalPromise is nil; traced by GC.
    ErrorValue: TJSValue;
    EvalPromise: TJSValue;
    EvalSettled: Boolean;
    EvalRejected: Boolean;
    EvalErrorValue: TJSValue;
    Waiters: TJSModuleRecordList;
    WaitCount: Integer;
    CycleRoot: TJSModuleRecord;
    DfsIndex: Integer;
    BodyStarted: Boolean;
    Instantiated: Boolean;
    Resolved: Boolean;
    constructor Create(const ASpecifier, AModuleType: UnicodeString);
    destructor Destroy; override;
    function FindBindingInfo(const AName: UnicodeString): TJSModuleBindingInfo;
    function FindLocalBinding(const AName: UnicodeString): TJSBinding;
    function FindImport(const ALocalName: UnicodeString): TJSModuleImportEntry;
  end;

  TJSModuleRecordList = class(TList)
  public
    function RecordAt(AIndex: Integer): TJSModuleRecord;
    function Find(const ASpecifier, AModuleType: UnicodeString):
      TJSModuleRecord;
    procedure AddRecord(ARecord: TJSModuleRecord);
  end;

  TJSModuleNamespaceEntry = class
  public
    Name: UnicodeString;
    Binding: TJSBinding;
    BindingEnv: TJSEnv;
    Descriptor: TJSProperty;
    constructor Create(const AName: UnicodeString; ABinding: TJSBinding;
      ABindingEnv: TJSEnv);
    destructor Destroy; override;
  end;

  TJSModuleNamespaceEntryList = class(TList)
  public
    destructor Destroy; override;
    function EntryAt(AIndex: Integer): TJSModuleNamespaceEntry;
    function Find(const AName: UnicodeString): TJSModuleNamespaceEntry;
    procedure AddEntry(AEntry: TJSModuleNamespaceEntry);
  end;

  // Namespace exotic object: null-prototype, non-configurable enumerable
  // export properties, live values from bindings, no writes/redefinitions.
  // EN: Namespace exotic object: null-prototype, non-configurable enumerable
  // export properties, live values from bindings, no writes/redefinitions.
  TJSModuleNamespace = class(TJSObject)
  private
    FEntries: TJSModuleNamespaceEntryList;
    function ReadEntry(AEntry: TJSModuleNamespaceEntry): TJSValue;
    function EntryGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  public
    constructor Create(AHeap: TJSHeap);
    destructor Destroy; override;
    procedure AddEntry(const AName: UnicodeString; ABinding: TJSBinding;
      ABindingEnv: TJSEnv);
    procedure Seal;
    function Get(const AName: UnicodeString): TJSValue; override;
    function GetOwnProperty(const AName: UnicodeString): TJSProperty; override;
    function AllowsPrototypePropertyCache: Boolean; override;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); override;
    function SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
      const AReceiver: TJSValue; AThrow: Boolean): Boolean; override;
    function UsesExoticDefineOwnProperty: Boolean; override;
    function DefineDataProperty(const AName: UnicodeString; AValue: TJSValue;
      AWritable, AEnumerable, AConfigurable: Boolean): Boolean; override;
    function DefineDataPropertyEx(const AName: UnicodeString; AValue: TJSValue;
      AHasValue, AWritable, AHasWritable, AEnumerable, AHasEnumerable,
      AConfigurable, AHasConfigurable: Boolean): Boolean; override;
    function DefineAccessorProperty(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AEnumerable,
      AConfigurable: Boolean): Boolean; override;
    function DefineAccessorPropertyEx(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
      AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
      override;
    function DeleteProperty(const AName: UnicodeString;
      AThrow: Boolean): Boolean; override;
    function VisiblePrototype: TJSObject; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  // Отложенная dynamic import job: Promise уже возвращён JS, загрузка/линковка
  // выполняются в микрозадаче, а затем Promise связывается с completion Promise
  // модуля. Job живёт в менеджере до settle реакции и трассирует оба Promise.
  // EN: Deferred dynamic-import job: the Promise is already returned to JS,
  // loading/linking run as a microtask, then the Promise is linked to the
  // module completion Promise. The manager keeps the job until reaction settle.
  TJSImportJob = class
  public
    Specifier: UnicodeString;
    SpecifierValue: TJSValue;
    Referrer: UnicodeString;
    Options: TJSValue;
    ModuleType: UnicodeString;
    Promise: TJSValue;
    EvalPromise: TJSValue;
    constructor Create(const ASpecifier, AReferrer: UnicodeString;
      const AOptions, APromise: TJSValue);
  end;

  TJSImportJobList = class(TList)
  public
    destructor Destroy; override;
    function JobAt(AIndex: Integer): TJSImportJob;
    procedure AddJob(AJob: TJSImportJob);
    procedure RemoveJob(AJob: TJSImportJob);
  end;

  TJSModuleManager = class
  private
    FHeap: TJSHeap;
    FVM: TJSVM;
    FGlobalEnv: TJSEnv;
    FHost: TJSModuleHost;
    FModules: TJSModuleRecordList;
    FImportJobs: TJSImportJobList;
    FReady: TJSModuleRecordList;
    FNotifying: Boolean;
    FNextDfsIndex: Integer;
    function FindModule(const ASpecifier, AModuleType: UnicodeString):
      TJSModuleRecord;
    function CreateRecord(const ASpecifier, AModuleType,
      ASource: UnicodeString): TJSModuleRecord;
    procedure LoadDependencies(ARecord: TJSModuleRecord);
    procedure AddRequest(ARecord: TJSModuleRecord;
      const ASpecifier, AModuleType: UnicodeString);
    procedure AddBinding(ARecord: TJSModuleRecord; const AName: UnicodeString;
      AIsVar, AIsFunction, AIsConst, AIsImport, AIsDefaultExpr: Boolean;
      ALine, AColumn: Integer);
    procedure AddExport(ARecord: TJSModuleRecord;
      const AExportName, ALocalName, AModuleSpecifier, AModuleType,
      AImportName: UnicodeString; AIsStar: Boolean);
    procedure CollectPattern(ARecord: TJSModuleRecord; ANode: TJSNode;
      AIsVar, AIsFunction, AIsConst, AIsImport, AIsDefaultExpr: Boolean;
      ALine, AColumn: Integer);
    procedure CollectVarHoists(ARecord: TJSModuleRecord; ANode: TJSNode);
    procedure CollectTopLevel(ARecord: TJSModuleRecord; ANode: TJSNode);
    procedure CollectDeclNames(ANode: TJSNode; ANames: TJSModuleNameList);
    procedure CollectMetadata(ARecord: TJSModuleRecord; AProgram: TJSProgram);
    procedure InstantiateRecord(ARecord: TJSModuleRecord);
    procedure ResolveRecord(ARecord: TJSModuleRecord);
    function ResolveExport(ARecord: TJSModuleRecord;
      const AName: UnicodeString; ASeen: TJSModuleNameList):
      TJSModuleExportEntry;
    procedure GetExportedNames(ARecord: TJSModuleRecord;
      ANames, ASeen: TJSModuleNameList);
    procedure BuildNamespace(ARecord: TJSModuleRecord);
    procedure PrepareAll;
    procedure StartEvaluation(ARecord: TJSModuleRecord;
      AStack: TJSModuleRecordList);
    procedure StartBody(ARecord: TJSModuleRecord);
    procedure EvaluationSettled(AContext: TJSAsyncContext;
      const AValue: TJSValue; ARejected: Boolean);
    procedure RejectRecord(ARecord: TJSModuleRecord; const AValue: TJSValue;
      const AText: UnicodeString);
    procedure NotifyWaiters(ARecord: TJSModuleRecord);
    procedure ProcessReady;
    function ModuleError(const AMessage: UnicodeString;
      const ASpecifier: UnicodeString): EJSThrow;
    function ExceptionErrorValue(AError: Exception): TJSValue;
    procedure RejectImportPromise(const APromise: TJSValue;
      AError: Exception);
    procedure FinishImportJob(AJob: TJSImportJob);
    function RunDynamicImportJob(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DynamicImportFulfilled(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function DynamicImportRejected(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure ParseDynamicImportOptions(const AOptions: TJSValue;
      out AModuleType: UnicodeString);
    function DynamicImport(const ASpecifierValue: TJSValue;
      const AReferrer: UnicodeString; const AOptions: TJSValue): TJSValue;
    function GetImportMeta(const AModuleSpecifier: UnicodeString): TJSValue;
  public
    constructor Create(AHeap: TJSHeap; AVM: TJSVM; AGlobalEnv: TJSEnv;
      AHost: TJSModuleHost);
    destructor Destroy; override;
    function EvaluateModule(const ASource, ASpecifier: UnicodeString): TJSValue;
    function HandleDynamicImport(const ASpecifierValue: TJSValue;
      const AReferrer: UnicodeString; const AOptions: TJSValue): TJSValue;
    function HandleImportMeta(const AModuleSpecifier: UnicodeString): TJSValue;
    procedure MarkRoots(AHeap: TJSHeap);
  end;

implementation

// Module errors are visible to JS/host as SyntaxError/TypeError and must have a
// non-nil value for EJSThrow's LastError path.
// EN: Module errors are visible to JS/host as SyntaxError/TypeError.
function TJSModuleManager.ModuleError(const AMessage: UnicodeString;
  const ASpecifier: UnicodeString): EJSThrow;
begin
  Result := EJSThrow.Create('SyntaxError: ' + AnsiString(AMessage), nil, 0, 0);
end;

// Преобразует Pascal-исключение загрузки/линковки модуля в JS-значение
// ошибки: сохраняет готовый EJSThrow.Value, а синтаксические/компиляторные
// ошибки оформляет как SyntaxError.
// EN: Converts a module load/link Pascal exception into a JS error value:
// preserves an existing EJSThrow.Value and maps syntax/compile errors to
// SyntaxError.
function TJSModuleManager.ExceptionErrorValue(AError: Exception): TJSValue;
begin
  if (AError is EJSThrow) and (EJSThrow(AError).Value <> nil) then
    Result := EJSThrow(AError).Value
  else if (AError is EJSSyntaxError) or (AError is EJSCompileError) then
    Result := FVM.MakeErrorValue('SyntaxError: ' + AnsiString(AError.Message))
  else
    Result := FVM.MakeErrorValue(AnsiString(AError.Message));
end;

function TJSModuleHost.Resolve(const ASpecifier, AReferrer: UnicodeString):
  UnicodeString;
begin
  Result := ASpecifier;
end;

procedure TJSModuleHost.PopulateImportMeta(const ASpecifier: UnicodeString;
  const AMeta: TJSValue);
begin
  // По умолчанию import.meta — пустой null-prototype объект.
  // EN: By default import.meta is an empty null-prototype object.
end;

function TJSModuleHost.ParseJSON(const ASource: UnicodeString): TJSValue;
begin
  raise EJSThrow.Create('TypeError: JSON modules are not supported by this host',
    nil, 0, 0);
end;

destructor TJSModuleNameList.Destroy;
begin
  Clear;
  inherited Destroy;
end;

function TJSModuleNameList.NameAt(AIndex: Integer): UnicodeString;
begin
  Result := TJSStringEntry(List^[AIndex]).Name;
end;

function TJSModuleNameList.HasName(const AName: UnicodeString): Boolean;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if TJSStringEntry(List^[I]).Name = AName then
      Exit(True);
  Result := False;
end;

function TJSModuleNameList.AddName(const AName: UnicodeString): Integer;
var
  E: TJSStringEntry;
begin
  if HasName(AName) then
    Exit(-1);
  E := TJSStringEntry.Create;
  E.Name := AName;
  Result := inherited Add(Pointer(E));
end;

// Добавляет имя без дедупликации: нужно для early error duplicate exported
// names внутри одного export-объявления.
// EN: Adds a name without deduplication: needed for duplicate exported names
// early error within one export declaration.
function TJSModuleNameList.AddNameRaw(const AName: UnicodeString): Integer;
var
  E: TJSStringEntry;
begin
  E := TJSStringEntry.Create;
  E.Name := AName;
  Result := inherited Add(Pointer(E));
end;

function TJSModuleNameList.Clone: TJSModuleNameList;
var
  I: Integer;
begin
  Result := TJSModuleNameList.Create;
  for I := 0 to Count - 1 do
    Result.AddName(NameAt(I));
end;

// Небольшие списки экспортов; сортировка вставками сохраняет стабильный
// порядок namespace-ключей без внешних зависимостей.
// EN: Small export lists; insertion sort gives stable namespace key order.
procedure TJSModuleNameList.Clear;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TJSStringEntry(Items[I]).Free;
  inherited Clear;
end;

procedure TJSModuleNameList.Sort;
var
  I, J: Integer;
  Cur: TJSStringEntry;
begin
  for I := 1 to Count - 1 do
  begin
    Cur := TJSStringEntry(List^[I]);
    J := I - 1;
    while (J >= 0) and (TJSStringEntry(List^[J]).Name > Cur.Name) do
    begin
      List^[J + 1] := List^[J];
      Dec(J);
    end;
    List^[J + 1] := Cur;
  end;
end;

constructor TJSModuleRequest.Create(const ASpecifier,
  AModuleType: UnicodeString);
begin
  inherited Create;
  Specifier := ASpecifier;
  ModuleType := AModuleType;
end;

destructor TJSModuleRequestList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    RequestAt(I).Free;
  inherited Destroy;
end;

function TJSModuleRequestList.RequestAt(AIndex: Integer): TJSModuleRequest;
begin
  Result := TJSModuleRequest(List^[AIndex]);
end;

procedure TJSModuleRequestList.AddRequest(const ASpecifier,
  AModuleType: UnicodeString);
var
  I: Integer;
  R: TJSModuleRequest;
begin
  for I := 0 to Count - 1 do
  begin
    R := RequestAt(I);
    if (R.Specifier = ASpecifier) and (R.ModuleType = AModuleType) then
      Exit;
  end;
  inherited Add(Pointer(TJSModuleRequest.Create(ASpecifier, AModuleType)));
end;

constructor TJSModuleBindingInfo.Create(const AName: UnicodeString;
  ANameId: Integer; AIsVar, AIsFunction, AIsConst, AIsImport,
  AIsDefaultExpr: Boolean);
begin
  inherited Create;
  Name := AName;
  NameId := ANameId;
  IsVar := AIsVar;
  IsFunction := AIsFunction;
  IsConst := AIsConst;
  IsImport := AIsImport;
  IsDefaultExpr := AIsDefaultExpr;
end;

destructor TJSModuleBindingInfoList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    InfoAt(I).Free;
  inherited Destroy;
end;

function TJSModuleBindingInfoList.InfoAt(AIndex: Integer): TJSModuleBindingInfo;
begin
  Result := TJSModuleBindingInfo(List^[AIndex]);
end;

function TJSModuleBindingInfoList.Find(const AName: UnicodeString):
  TJSModuleBindingInfo;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if InfoAt(I).Name = AName then
      Exit(InfoAt(I));
  Result := nil;
end;

procedure TJSModuleBindingInfoList.AddInfo(AInfo: TJSModuleBindingInfo);
begin
  inherited Add(Pointer(AInfo));
end;

constructor TJSModuleImportEntry.Create(const AModuleSpecifier, AModuleType,
  AImportName, ALocalName: UnicodeString; ALocalNameId: Integer);
begin
  inherited Create;
  ModuleSpecifier := AModuleSpecifier;
  ModuleType := AModuleType;
  ImportName := AImportName;
  LocalName := ALocalName;
  LocalNameId := ALocalNameId;
  IsNamespace := False;
  TargetModule := nil;
  TargetBinding := nil;
  TargetEnv := nil;
end;

destructor TJSModuleImportList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    EntryAt(I).Free;
  inherited Destroy;
end;

function TJSModuleImportList.EntryAt(AIndex: Integer): TJSModuleImportEntry;
begin
  Result := TJSModuleImportEntry(List^[AIndex]);
end;

procedure TJSModuleImportList.AddEntry(AEntry: TJSModuleImportEntry);
begin
  inherited Add(Pointer(AEntry));
end;

constructor TJSModuleExportEntry.Create(const AExportName, ALocalName,
  AModuleSpecifier, AModuleType, AImportName: UnicodeString; AIsStar: Boolean);
begin
  inherited Create;
  ExportName := AExportName;
  LocalName := ALocalName;
  ModuleSpecifier := AModuleSpecifier;
  ModuleType := AModuleType;
  ImportName := AImportName;
  IsStar := AIsStar;
  TargetModule := nil;
  Binding := nil;
  BindingEnv := nil;
end;

destructor TJSModuleExportList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    EntryAt(I).Free;
  inherited Destroy;
end;

function TJSModuleExportList.EntryAt(AIndex: Integer): TJSModuleExportEntry;
begin
  Result := TJSModuleExportEntry(List^[AIndex]);
end;

function TJSModuleExportList.Find(const AExportName: UnicodeString):
  TJSModuleExportEntry;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if (not EntryAt(I).IsStar) and (EntryAt(I).ExportName = AExportName) then
      Exit(EntryAt(I));
  Result := nil;
end;

procedure TJSModuleExportList.AddEntry(AEntry: TJSModuleExportEntry);
begin
  inherited Add(Pointer(AEntry));
end;

constructor TJSModuleRecord.Create(const ASpecifier,
  AModuleType: UnicodeString);
begin
  inherited Create;
  Specifier := ASpecifier;
  ModuleType := AModuleType;
  Source := '';
  Proto := nil;
  Env := nil;
  Namespace := nil;
  NamespaceBinding := nil;
  ImportMeta := nil;
  JsonValue := nil;
  Bindings := TJSModuleBindingInfoList.Create;
  Imports := TJSModuleImportList.Create;
  ExportEntries := TJSModuleExportList.Create;
  Requested := TJSModuleRequestList.Create;
  Dependencies := TJSModuleRecordList.Create;
  Status := jmsLoaded;
  ErrorText := '';
  ErrorValue := nil;
  EvalPromise := nil;
  EvalSettled := False;
  EvalRejected := False;
  EvalErrorValue := nil;
  Waiters := nil;
  WaitCount := 0;
  CycleRoot := Self;
  DfsIndex := -1;
  BodyStarted := False;
  Instantiated := False;
  Resolved := False;
end;

destructor TJSModuleRecord.Destroy;
begin
  if Proto <> nil then
    Proto.Release;
  Bindings.Free;
  Imports.Free;
  ExportEntries.Free;
  Requested.Free;
  Dependencies.Free;
  Waiters.Free;
  inherited Destroy;
end;

function TJSModuleRecord.FindBindingInfo(const AName: UnicodeString):
  TJSModuleBindingInfo;
begin
  Result := Bindings.Find(AName);
end;

function TJSModuleRecord.FindLocalBinding(const AName: UnicodeString): TJSBinding;
var
  I: Integer;
begin
  if Env = nil then
    Exit(nil);
  for I := 0 to Env.BindingCount - 1 do
    if Env.BindingAt(I).Name = AName then
      Exit(Env.BindingAt(I));
  Result := nil;
end;

function TJSModuleRecord.FindImport(const ALocalName: UnicodeString):
  TJSModuleImportEntry;
var
  I: Integer;
begin
  for I := 0 to Imports.Count - 1 do
    if Imports.EntryAt(I).LocalName = ALocalName then
      Exit(Imports.EntryAt(I));
  Result := nil;
end;

function TJSModuleRecordList.RecordAt(AIndex: Integer): TJSModuleRecord;
begin
  Result := TJSModuleRecord(List^[AIndex]);
end;

function TJSModuleRecordList.Find(const ASpecifier,
  AModuleType: UnicodeString): TJSModuleRecord;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if (RecordAt(I).Specifier = ASpecifier) and
      (RecordAt(I).ModuleType = AModuleType) then
      Exit(RecordAt(I));
  Result := nil;
end;

procedure TJSModuleRecordList.AddRecord(ARecord: TJSModuleRecord);
begin
  inherited Add(Pointer(ARecord));
end;

constructor TJSModuleNamespaceEntry.Create(const AName: UnicodeString;
  ABinding: TJSBinding; ABindingEnv: TJSEnv);
begin
  inherited Create;
  Name := AName;
  Binding := ABinding;
  BindingEnv := ABindingEnv;
  Descriptor := nil;
end;

destructor TJSModuleNamespaceEntry.Destroy;
begin
  Descriptor.Free;
  inherited Destroy;
end;

destructor TJSModuleNamespaceEntryList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    EntryAt(I).Free;
  inherited Destroy;
end;

function TJSModuleNamespaceEntryList.EntryAt(AIndex: Integer):
  TJSModuleNamespaceEntry;
begin
  Result := TJSModuleNamespaceEntry(List^[AIndex]);
end;

function TJSModuleNamespaceEntryList.Find(const AName: UnicodeString):
  TJSModuleNamespaceEntry;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if EntryAt(I).Name = AName then
      Exit(EntryAt(I));
  Result := nil;
end;

procedure TJSModuleNamespaceEntryList.AddEntry(AEntry: TJSModuleNamespaceEntry);
begin
  inherited Add(Pointer(AEntry));
end;

constructor TJSModuleNamespace.Create(AHeap: TJSHeap);
begin
  inherited Create(AHeap, nil, 'Module');
  FEntries := TJSModuleNamespaceEntryList.Create;
  inherited DefineDataProperty(AHeap.SymbolToStringTag.StringValue,
    AHeap.NewString('Module'), False, False, False);
end;

destructor TJSModuleNamespace.Destroy;
begin
  FEntries.Free;
  inherited Destroy;
end;

// Свойства namespace хранятся как accessor с нативным getter-ом: hot path
// opGetProp/GetById для jpkData не должен кэшировать значение до evaluation
// модуля, а getter всегда читает live binding.
// EN: Namespace properties are accessors with a native getter: the opGetProp/
// GetById jpkData fast path must not cache a pre-evaluation value, and the
// getter always reads the live binding.
procedure TJSModuleNamespace.AddEntry(const AName: UnicodeString;
  ABinding: TJSBinding; ABindingEnv: TJSEnv);
var
  E: TJSModuleNamespaceEntry;
  Fn: TJSFunction;
begin
  if FEntries.Find(AName) <> nil then
    Exit;
  E := TJSModuleNamespaceEntry.Create(AName, ABinding, ABindingEnv);
  FEntries.AddEntry(E);
  Fn := Heap.NewNativeFunction('', 0, @EntryGetter, Pointer(E));
  inherited DefineAccessorProperty(AName, Fn, nil, True, False);
end;

function TJSModuleNamespace.EntryGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := ReadEntry(TJSModuleNamespaceEntry(AUserData));
end;

procedure TJSModuleNamespace.Seal;
begin
  Extensible := False;
end;

// Значение namespace-свойства всегда читается из target binding; это и есть
// live binding. TDZ target-а пробрасывается как ReferenceError.
// EN: A namespace property value is always read from the target binding; this
// is the live binding. A TDZ target throws ReferenceError.
function TJSModuleNamespace.ReadEntry(AEntry: TJSModuleNamespaceEntry):
  TJSValue;
var
  B: TJSBinding;
begin
  B := AEntry.Binding.Deref;
  if not B.Initialized then
    raise EJSThrow.Create('ReferenceError: cannot access ' +
      AnsiString(AEntry.Name) + ' before initialization', nil, 0, 0);
  Result := B.Value;
end;

function TJSModuleNamespace.Get(const AName: UnicodeString): TJSValue;
var
  E: TJSModuleNamespaceEntry;
begin
  E := FEntries.Find(AName);
  if E <> nil then
    Exit(ReadEntry(E));
  Result := inherited Get(AName);
end;

function TJSModuleNamespace.AllowsPrototypePropertyCache: Boolean;
begin
  Result := False;
end;

function TJSModuleNamespace.GetOwnProperty(const AName: UnicodeString):
  TJSProperty;
var
  E: TJSModuleNamespaceEntry;
begin
  E := FEntries.Find(AName);
  if E <> nil then
  begin
    // Для JS-дескриптора namespace остаётся обычным data-свойством с live
    // значением (writable/enumerable=true, configurable=false).
    // EN: To JS, the namespace descriptor remains a data property with a live
    // value (writable/enumerable=true, configurable=false).
    if E.Descriptor = nil then
      E.Descriptor := TJSProperty.CreateData(E.Name, ReadEntry(E), True, True,
        False)
    else
      E.Descriptor.Value := ReadEntry(E);
    Exit(E.Descriptor);
  end;
  Result := inherited GetOwnProperty(AName);
end;

procedure TJSModuleNamespace.Put(const AName: UnicodeString;
  AValue: TJSValue; AThrow: Boolean);
begin
  if AThrow then
    raise EJSThrow.Create('TypeError: module namespace is read-only', nil, 0, 0);
end;

// Module namespace exotic [[Set]] всегда возвращает false (и бросает TypeError
// в strict-режиме), даже если присваивается то же значение.
// EN: Module namespace exotic [[Set]] always returns false (and throws
// TypeError in strict mode), even when assigning the same value.
function TJSModuleNamespace.SetWithReceiver(const AName: UnicodeString;
  AValue: TJSValue; const AReceiver: TJSValue; AThrow: Boolean): Boolean;
begin
  if AThrow then
    raise EJSThrow.Create('TypeError: module namespace is read-only', nil, 0, 0);
  Result := False;
end;

function TJSModuleNamespace.UsesExoticDefineOwnProperty: Boolean;
begin
  Result := True;
end;

// SameValue для дескрипторов namespace (NaN равен NaN, -0 не равен +0).
// EN: SameValue for namespace descriptors (NaN equals NaN, -0 differs from +0).
function ModuleValueSame(const A, B: TJSValue): Boolean;
var
  DA, DB: Double;
  IA, IB: Int64;
begin
  if (A = nil) or (B = nil) then
    Exit(A = B);
  if A.Kind <> B.Kind then
    Exit(False);
  case A.Kind of
    jvkUndefined, jvkNull: Result := True;
    jvkBoolean: Result := A.BoolValue = B.BoolValue;
    jvkNumber:
      begin
        DA := A.NumberValue;
        DB := B.NumberValue;
        if DA <> DA then
          Result := DB <> DB
        else if (DA = 0) and (DB = 0) then
        begin
          Move(DA, IA, SizeOf(Int64));
          Move(DB, IB, SizeOf(Int64));
          Result := (IA < 0) = (IB < 0);
        end
        else
          Result := DA = DB;
      end;
    jvkString, jvkBigInt, jvkSymbol: Result := A.StringValue = B.StringValue;
    jvkObject: Result := Pointer(A) = Pointer(B);
  else
    Result := False;
  end;
end;

// Module Namespace exotic [[DefineOwnProperty]]: символические свойства идут
// обычным путём (OrdinaryDefineOwnProperty), строковые — только no-op
// совместимые изменения существующего export-свойства.
// EN: Module Namespace exotic [[DefineOwnProperty]]: symbol properties use
// ordinary define-own-property; string properties only allow compatible no-op
// changes to existing exports.
function TJSModuleNamespace.DefineDataPropertyEx(const AName: UnicodeString;
  AValue: TJSValue; AHasValue, AWritable, AHasWritable, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  E: TJSModuleNamespaceEntry;
begin
  if JSIsSymbolKey(AName) then
    Exit(inherited DefineDataPropertyEx(AName, AValue, AHasValue, AWritable,
      AHasWritable, AEnumerable, AHasEnumerable, AConfigurable,
      AHasConfigurable));
  E := FEntries.Find(AName);
  if E = nil then
    Exit(False);
  if AHasConfigurable and AConfigurable then
    Exit(False);
  if AHasEnumerable and (not AEnumerable) then
    Exit(False);
  if AHasWritable and (not AWritable) then
    Exit(False);
  if AHasValue and (not ModuleValueSame(ReadEntry(E), AValue)) then
    Exit(False);
  Result := True;
end;

function TJSModuleNamespace.DefineAccessorPropertyEx(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  E: TJSModuleNamespaceEntry;
begin
  if JSIsSymbolKey(AName) then
    Exit(inherited DefineAccessorPropertyEx(AName, AGetter, ASetter,
      AHasGetter, AHasSetter, AEnumerable, AHasEnumerable, AConfigurable,
      AHasConfigurable));
  E := FEntries.Find(AName);
  if E = nil then
    Exit(False);
  // Accessor descriptor (даже пустой) не может быть применён к export-свойству.
  // EN: An accessor descriptor (even empty) cannot apply to an export property.
  Result := (not AHasGetter) and (not AHasSetter) and
    not (AHasConfigurable and AConfigurable) and
    not (AHasEnumerable and (not AEnumerable));
end;

function TJSModuleNamespace.DefineDataProperty(const AName: UnicodeString;
  AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
begin
  Result := DefineDataPropertyEx(AName, AValue, True, AWritable, True,
    AEnumerable, True, AConfigurable, True);
end;

function TJSModuleNamespace.DefineAccessorProperty(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
begin
  Result := DefineAccessorPropertyEx(AName, AGetter, ASetter, True, True,
    AEnumerable, True, AConfigurable, True);
end;

function TJSModuleNamespace.DeleteProperty(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
begin
  if JSIsSymbolKey(AName) then
    Exit(inherited DeleteProperty(AName, AThrow));
  if FEntries.Find(AName) <> nil then
  begin
    if AThrow then
      raise EJSThrow.Create('TypeError: module namespace export is not deletable',
        nil, 0, 0);
    Exit(False);
  end;
  // Не-export строковые свойства (включая отсутствующие) удаляются успешно.
  // EN: Non-export string properties (including absent ones) delete successfully.
  Result := True;
end;

function TJSModuleNamespace.VisiblePrototype: TJSObject;
begin
  Result := nil;
end;

procedure TJSModuleNamespace.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
  E: TJSModuleNamespaceEntry;
begin
  inherited TraceChildren(AHeap);
  for I := 0 to FEntries.Count - 1 do
  begin
    E := FEntries.EntryAt(I);
    if E.BindingEnv <> nil then
      AHeap.MarkEnv(E.BindingEnv);
  end;
end;

constructor TJSImportJob.Create(const ASpecifier, AReferrer: UnicodeString;
  const AOptions, APromise: TJSValue);
begin
  inherited Create;
  Specifier := ASpecifier;
  SpecifierValue := nil;
  Referrer := AReferrer;
  Options := AOptions;
  ModuleType := '';
  Promise := APromise;
  EvalPromise := nil;
end;

destructor TJSImportJobList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    JobAt(I).Free;
  inherited Destroy;
end;

function TJSImportJobList.JobAt(AIndex: Integer): TJSImportJob;
begin
  Result := TJSImportJob(List^[AIndex]);
end;

procedure TJSImportJobList.AddJob(AJob: TJSImportJob);
begin
  inherited Add(Pointer(AJob));
end;

procedure TJSImportJobList.RemoveJob(AJob: TJSImportJob);
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if JobAt(I) = AJob then
    begin
      Delete(I);
      Exit;
    end;
end;

constructor TJSModuleManager.Create(AHeap: TJSHeap; AVM: TJSVM;
  AGlobalEnv: TJSEnv; AHost: TJSModuleHost);
begin
  inherited Create;
  FHeap := AHeap;
  FVM := AVM;
  FGlobalEnv := AGlobalEnv;
  FHost := AHost;
  FModules := TJSModuleRecordList.Create;
  FImportJobs := TJSImportJobList.Create;
  FReady := TJSModuleRecordList.Create;
  FNotifying := False;
  FNextDfsIndex := 0;
end;

function TJSModuleManager.HandleDynamicImport(
  const ASpecifierValue: TJSValue; const AReferrer: UnicodeString;
  const AOptions: TJSValue): TJSValue;
begin
  Result := DynamicImport(ASpecifierValue, AReferrer, AOptions);
end;

function TJSModuleManager.HandleImportMeta(
  const AModuleSpecifier: UnicodeString): TJSValue;
begin
  Result := GetImportMeta(AModuleSpecifier);
end;

destructor TJSModuleManager.Destroy;
var
  I: Integer;
begin
  for I := 0 to FModules.Count - 1 do
    FModules.RecordAt(I).Free;
  FModules.Free;
  FImportJobs.Free;
  FReady.Free;
  inherited Destroy;
end;

function TJSModuleManager.FindModule(const ASpecifier,
  AModuleType: UnicodeString): TJSModuleRecord;
begin
  Result := FModules.Find(ASpecifier, AModuleType);
end;

procedure TJSModuleManager.AddRequest(ARecord: TJSModuleRecord;
  const ASpecifier, AModuleType: UnicodeString);
begin
  ARecord.Requested.AddRequest(ASpecifier, AModuleType);
end;

// Регистрирует имя модуля. На module top-level function-декларации
// лексические (как let/const/class/import), поэтому они конфликтуют с var
// и друг с другом; var/var сосуществуют.
// EN: Registers a module name. At module top level function declarations are
// lexical (like let/const/class/import), so they conflict with var and each
// other; var/var may coexist.
procedure TJSModuleManager.AddBinding(ARecord: TJSModuleRecord;
  const AName: UnicodeString; AIsVar, AIsFunction, AIsConst, AIsImport,
  AIsDefaultExpr: Boolean; ALine, AColumn: Integer);
var
  Existing: TJSModuleBindingInfo;
  ExistingLexical, NewLexical: Boolean;
begin
  if AName = '' then
    Exit;
  Existing := ARecord.FindBindingInfo(AName);
  if Existing <> nil then
  begin
    ExistingLexical := not Existing.IsVar;
    NewLexical := not AIsVar;
    if ExistingLexical or NewLexical or Existing.IsImport or AIsImport then
      raise EJSCompileError.Create('duplicate declaration ' +
        AnsiString(AName), ALine, AColumn);
    Existing.IsVar := Existing.IsVar or AIsVar;
    Existing.IsFunction := Existing.IsFunction or AIsFunction;
    Exit;
  end;
  ARecord.Bindings.AddInfo(TJSModuleBindingInfo.Create(AName,
    FHeap.Names.InternName(AName), AIsVar, AIsFunction, AIsConst, AIsImport,
    AIsDefaultExpr));
end;

// Добавляет explicit export и проверяет duplicate exported names.
// EN: Adds an explicit export and rejects duplicate exported names.
procedure TJSModuleManager.AddExport(ARecord: TJSModuleRecord;
  const AExportName, ALocalName, AModuleSpecifier, AModuleType,
  AImportName: UnicodeString; AIsStar: Boolean);
var
  Existing: TJSModuleExportEntry;
begin
  if not AIsStar then
  begin
    Existing := ARecord.ExportEntries.Find(AExportName);
    if Existing <> nil then
      raise EJSCompileError.Create('duplicate export ' +
        AnsiString(AExportName), 1, 1);
  end;
  ARecord.ExportEntries.AddEntry(TJSModuleExportEntry.Create(AExportName,
    ALocalName, AModuleSpecifier, AModuleType, AImportName, AIsStar));
  if AModuleSpecifier <> '' then
    AddRequest(ARecord, AModuleSpecifier, AModuleType);
end;

// Рекурсивно собирает BoundNames из identifier/array/object pattern.
// EN: Recursively collects BoundNames from identifier/array/object patterns.
procedure TJSModuleManager.CollectPattern(ARecord: TJSModuleRecord;
  ANode: TJSNode; AIsVar, AIsFunction, AIsConst, AIsImport,
  AIsDefaultExpr: Boolean; ALine, AColumn: Integer);
var
  I: Integer;
  P: TJSPropertyNode;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkIdentifier:
      AddBinding(ARecord, TJSIdentifier(ANode).Name, AIsVar, AIsFunction,
        AIsConst, AIsImport, AIsDefaultExpr, ANode.Line, ANode.Column);
    nkSpread:
      CollectPattern(ARecord, TJSSpreadExpression(ANode).Argument, AIsVar,
        AIsFunction, AIsConst, AIsImport, AIsDefaultExpr, ALine, AColumn);
    nkAssignment:
      CollectPattern(ARecord, TJSAssignmentExpression(ANode).Left, AIsVar,
        AIsFunction, AIsConst, AIsImport, AIsDefaultExpr, ALine, AColumn);
    nkArrayLiteral:
      for I := 0 to TJSArrayLiteral(ANode).Elements.Count - 1 do
        CollectPattern(ARecord, TJSArrayLiteral(ANode).Elements.NodeAt(I),
          AIsVar, AIsFunction, AIsConst, AIsImport, AIsDefaultExpr, ALine,
          AColumn);
    nkObjectLiteral:
      for I := 0 to TJSObjectLiteral(ANode).Properties.Count - 1 do
      begin
        P := TJSPropertyNode(TJSObjectLiteral(ANode).Properties.NodeAt(I));
        CollectPattern(ARecord, P.Value, AIsVar, AIsFunction, AIsConst,
          AIsImport, AIsDefaultExpr, ALine, AColumn);
      end;
  end;
end;

// Собирает только var-declarations, включая вложенные блоки, но не входит в
// тела функций. Top-level function/class/lexical обрабатываются отдельно.
// EN: Collects var declarations including nested blocks but does not enter
// function bodies. Top-level function/class/lexical are handled separately.
procedure TJSModuleManager.CollectVarHoists(ARecord: TJSModuleRecord;
  ANode: TJSNode);
var
  I: Integer;
  D: TJSVariableDeclarator;
  N: TJSNode;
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
            CollectPattern(ARecord, D.Target, True, False, False, False,
              False, D.Line, D.Column)
          else
            AddBinding(ARecord, D.Name, True, False, False, False, False,
              D.Line, D.Column);
        end;
    nkBlock:
      for I := 0 to TJSBlockStatement(ANode).Body.Count - 1 do
        CollectVarHoists(ARecord, TJSBlockStatement(ANode).Body.NodeAt(I));
    nkIf:
      begin
        CollectVarHoists(ARecord, TJSIfStatement(ANode).Consequent);
        CollectVarHoists(ARecord, TJSIfStatement(ANode).Alternate);
      end;
    nkDoWhile:
      CollectVarHoists(ARecord, TJSDoWhileStatement(ANode).Body);
    nkWhile:
      CollectVarHoists(ARecord, TJSWhileStatement(ANode).Body);
    nkFor:
      begin
        N := TJSForStatement(ANode).Init;
        if N <> nil then
          CollectVarHoists(ARecord, N);
        CollectVarHoists(ARecord, TJSForStatement(ANode).Body);
      end;
    nkForIn:
      begin
        CollectVarHoists(ARecord, TJSForInStatement(ANode).Left);
        CollectVarHoists(ARecord, TJSForInStatement(ANode).Body);
      end;
    nkWith:
      CollectVarHoists(ARecord, TJSWithStatement(ANode).Body);
    nkSwitch:
      for I := 0 to TJSSwitchStatement(ANode).Cases.Count - 1 do
        CollectVarHoists(ARecord, TJSSwitchStatement(ANode).Cases.NodeAt(I));
    nkSwitchCase:
      for I := 0 to TJSSwitchCase(ANode).Statements.Count - 1 do
        CollectVarHoists(ARecord, TJSSwitchCase(ANode).Statements.NodeAt(I));
    nkTry:
      begin
        CollectVarHoists(ARecord, TJSTryStatement(ANode).Block);
        CollectVarHoists(ARecord, TJSTryStatement(ANode).CatchBlock);
        CollectVarHoists(ARecord, TJSTryStatement(ANode).FinallyBlock);
      end;
    nkLabeled:
      CollectVarHoists(ARecord, TJSLabeledStatement(ANode).Body);
    nkExportNamed, nkExportDefault:
      if TJSExportDeclaration(ANode).Declaration <> nil then
        CollectVarHoists(ARecord, TJSExportDeclaration(ANode).Declaration);
  end;
end;

procedure TJSModuleManager.CollectDeclNames(ANode: TJSNode;
  ANames: TJSModuleNameList);
var
  I: Integer;
  D: TJSVariableDeclarator;

  procedure AddPatternNames(APattern: TJSNode);
  var
    J: Integer;
    Prop: TJSPropertyNode;
  begin
    if APattern = nil then
      Exit;
    case APattern.Kind of
      nkIdentifier:
        ANames.AddNameRaw(TJSIdentifier(APattern).Name);
      nkSpread:
        AddPatternNames(TJSSpreadExpression(APattern).Argument);
      nkAssignment:
        AddPatternNames(TJSAssignmentExpression(APattern).Left);
      nkArrayLiteral:
        for J := 0 to TJSArrayLiteral(APattern).Elements.Count - 1 do
          AddPatternNames(TJSArrayLiteral(APattern).Elements.NodeAt(J));
      nkObjectLiteral:
        for J := 0 to TJSObjectLiteral(APattern).Properties.Count - 1 do
        begin
          Prop := TJSPropertyNode(TJSObjectLiteral(APattern).Properties.NodeAt(J));
          AddPatternNames(Prop.Value);
        end;
    end;
  end;

begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkVarStatement:
      for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
      begin
        D := TJSVariableDeclarator(TJSVariableStatement(ANode).Declarations.NodeAt(I));
        if D.Target <> nil then
          AddPatternNames(D.Target)
        else
          ANames.AddNameRaw(D.Name);
      end;
    nkFunction:
      if TJSFunctionNode(ANode).IsDeclaration then
        ANames.AddNameRaw(TJSFunctionNode(ANode).Name);
    nkClass:
      if TJSClassNode(ANode).IsDeclaration then
        ANames.AddNameRaw(TJSClassNode(ANode).Name);
  end;
end;

// Собирает top-level bindings/exports/imports из module AST; вложенные
// lexical declarations остаются блочными.
// EN: Collects top-level module bindings/exports/imports; nested lexical
// declarations remain block-scoped.
procedure TJSModuleManager.CollectTopLevel(ARecord: TJSModuleRecord;
  ANode: TJSNode);
var
  I, J: Integer;
  D: TJSVariableDeclarator;
  Decl: TJSExportDeclaration;
  Spec: TJSImportSpecifier;
  ES: TJSExportSpecifier;
  Names: TJSModuleNameList;
  Synth: UnicodeString;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    nkImportDeclaration:
      begin
        AddRequest(ARecord, TJSImportDeclaration(ANode).Source,
          TJSImportDeclaration(ANode).ModuleType);
        for I := 0 to TJSImportDeclaration(ANode).Specifiers.Count - 1 do
        begin
          Spec := TJSImportSpecifier(TJSImportDeclaration(ANode).Specifiers.NodeAt(I));
          AddBinding(ARecord, Spec.LocalName, False, False, False, True, False,
            Spec.Line, Spec.Column);
          ARecord.Imports.AddEntry(TJSModuleImportEntry.Create(
            TJSImportDeclaration(ANode).Source,
            TJSImportDeclaration(ANode).ModuleType, Spec.ImportedName,
            Spec.LocalName, FHeap.Names.InternName(Spec.LocalName)));
          ARecord.Imports.EntryAt(ARecord.Imports.Count - 1).IsNamespace :=
            Spec.IsNamespace;
        end;
      end;
    nkExportAll:
      begin
        Decl := TJSExportDeclaration(ANode);
        if Decl.StarExportName <> '' then
          AddExport(ARecord, Decl.StarExportName, '', Decl.Source,
            Decl.ModuleType, '*', False)
        else
          AddExport(ARecord, '', '', Decl.Source, Decl.ModuleType, '', True);
      end;
    nkExportNamed, nkExportDefault:
      begin
        Decl := TJSExportDeclaration(ANode);
        if Decl.Source <> '' then
          AddRequest(ARecord, Decl.Source, Decl.ModuleType);
        if Decl.Declaration <> nil then
        begin
          CollectTopLevel(ARecord, Decl.Declaration);
          if Decl.IsDefault then
          begin
            case Decl.Declaration.Kind of
              nkFunction:
                AddExport(ARecord, 'default', TJSFunctionNode(Decl.Declaration).Name,
                  '', '', '', False);
              nkClass:
                AddExport(ARecord, 'default', TJSClassNode(Decl.Declaration).Name,
                  '', '', '', False);
            else
              AddExport(ARecord, 'default', '*default*', '', '', '', False);
            end;
          end
          else
          begin
            Names := TJSModuleNameList.Create;
            try
              CollectDeclNames(Decl.Declaration, Names);
              for J := 0 to Names.Count - 1 do
                AddExport(ARecord, Names.NameAt(J), Names.NameAt(J), '', '',
                  '', False);
            finally
              Names.Free;
            end;
          end;
        end
        else if Decl.DefaultExpr <> nil then
        begin
          AddBinding(ARecord, '*default*', False, False, True, False, True,
            Decl.Line, Decl.Column);
          AddExport(ARecord, 'default', '*default*', '', '', '', False);
        end
        else
        begin
          for I := 0 to Decl.Specifiers.Count - 1 do
          begin
            ES := TJSExportSpecifier(Decl.Specifiers.NodeAt(I));
            if Decl.Source = '' then
              AddExport(ARecord, ES.ExportedName, ES.LocalName, '', '', '',
                False)
            else
              AddExport(ARecord, ES.ExportedName, '', Decl.Source,
                Decl.ModuleType, ES.LocalName, False);
          end;
        end;
      end;
    nkVarStatement:
      if TJSVariableStatement(ANode).DeclarationKind = dkVar then
        CollectVarHoists(ARecord, ANode)
      else
        for I := 0 to TJSVariableStatement(ANode).Declarations.Count - 1 do
        begin
          D := TJSVariableDeclarator(TJSVariableStatement(ANode).Declarations.NodeAt(I));
          if D.Target <> nil then
            CollectPattern(ARecord, D.Target, False, False,
              TJSVariableStatement(ANode).DeclarationKind = dkConst, False,
              False, D.Line, D.Column)
          else
            AddBinding(ARecord, D.Name, False, False,
              TJSVariableStatement(ANode).DeclarationKind = dkConst, False,
              False, D.Line, D.Column);
        end;
    nkFunction:
      if TJSFunctionNode(ANode).IsDeclaration then
        AddBinding(ARecord, TJSFunctionNode(ANode).Name, False, True, False,
          False, False, ANode.Line, ANode.Column);
    nkClass:
      if TJSClassNode(ANode).IsDeclaration then
        AddBinding(ARecord, TJSClassNode(ANode).Name, False, False, False,
          False, False, ANode.Line, ANode.Column);
  else
    CollectVarHoists(ARecord, ANode);
  end;
end;

procedure TJSModuleManager.CollectMetadata(ARecord: TJSModuleRecord;
  AProgram: TJSProgram);
var
  I: Integer;
  Init: TJSModuleFunctionInit;
begin
  for I := 0 to AProgram.Body.Count - 1 do
    CollectTopLevel(ARecord, AProgram.Body.NodeAt(I));
  if ARecord.Proto <> nil then
    for I := 0 to ARecord.Proto.ModuleFunctionInits.Count - 1 do
    begin
      Init := ARecord.Proto.ModuleFunctionInits.InitAt(I);
      if ARecord.FindBindingInfo(Init.Name) = nil then
        AddBinding(ARecord, Init.Name, False, True, False, False, False, 1, 1);
    end;
end;

function TJSModuleManager.CreateRecord(const ASpecifier, AModuleType,
  ASource: UnicodeString): TJSModuleRecord;
var
  Parser: TJSParser;
  ProgramNode: TJSProgram;
  Compiler: TJSCompiler;
  Proto: TJSFunctionProto;
begin
  Result := TJSModuleRecord.Create(ASpecifier, AModuleType);
  Result.Source := ASource;
  FModules.AddRecord(Result);
  try
    if AModuleType = 'json' then
    begin
      Result.JsonValue := FHost.ParseJSON(ASource);
      AddBinding(Result, '*default*', False, False, True, False, True, 1, 1);
      AddExport(Result, 'default', '*default*', '', '', '', False);
      Exit;
    end;
    if AModuleType <> '' then
      raise ModuleError('unsupported module type: ' + AModuleType, ASpecifier);
    if FVM.Debugger <> nil then
      FVM.Debugger.RegisterSource(ASpecifier, ASource);
    Parser := TJSParser.Create(ASource, ASpecifier, False, True);
    try
      ProgramNode := Parser.Parse;
      try
        Compiler := TJSCompiler.Create(FHeap, ASpecifier,
          not FVM.Debugger.Enabled, True);
        try
          Proto := Compiler.CompileModule(ProgramNode);
        finally
          Compiler.Free;
        end;
        Result.Proto := Proto;
        CollectMetadata(Result, ProgramNode);
      finally
        ProgramNode.Free;
      end;
    finally
      Parser.Free;
    end;
  except
    on E: Exception do
    begin
      Result.Status := jmsErrored;
      Result.ErrorText := UnicodeString(E.Message);
      Result.ErrorValue := ExceptionErrorValue(E);
      raise;
    end;
  end;
end;

procedure TJSModuleManager.LoadDependencies(ARecord: TJSModuleRecord);
var
  I, J: Integer;
  Spec, ReqType, Resolved, Source: UnicodeString;
  Found: Boolean;
  Target: TJSModuleRecord;
  ImportEntry: TJSModuleImportEntry;
  ExportEntry: TJSModuleExportEntry;
begin
  for I := 0 to ARecord.Requested.Count - 1 do
  begin
    Spec := ARecord.Requested.RequestAt(I).Specifier;
    ReqType := ARecord.Requested.RequestAt(I).ModuleType;
    Resolved := FHost.Resolve(Spec, ARecord.Specifier);
    if Resolved = '' then
      raise ModuleError('cannot resolve module: ' + Spec, ARecord.Specifier);
    Target := FindModule(Resolved, ReqType);
    if Target = nil then
    begin
      Found := False;
      Source := FHost.Load(Resolved, Found);
      if not Found then
        raise ModuleError('module not found: ' + Resolved, ARecord.Specifier);
      Target := CreateRecord(Resolved, ReqType, Source);
      // Рекурсия после добавления в кэш: цикл увидит уже созданную запись.
      // EN: Recurse after adding to the cache: a cycle sees the new record.
      LoadDependencies(Target);
    end;
    if ARecord.Dependencies.Find(Target.Specifier, Target.ModuleType) = nil then
      ARecord.Dependencies.AddRecord(Target);
    for J := 0 to ARecord.Imports.Count - 1 do
    begin
      ImportEntry := ARecord.Imports.EntryAt(J);
      if (ImportEntry.ModuleSpecifier = Spec) and
        (ImportEntry.ModuleType = ReqType) then
      begin
        ImportEntry.TargetModule := Target;
        ImportEntry.ModuleSpecifier := Resolved;
      end;
    end;
    for J := 0 to ARecord.ExportEntries.Count - 1 do
    begin
      ExportEntry := ARecord.ExportEntries.EntryAt(J);
      if (ExportEntry.ModuleSpecifier = Spec) and
        (ExportEntry.ModuleType = ReqType) then
      begin
        ExportEntry.TargetModule := Target;
        ExportEntry.ModuleSpecifier := Resolved;
      end;
    end;
  end;
end;

// ModuleDeclarationInstantiation: создаёт env/bindings, инициализирует var
// и top-level функции до evaluation; let/const/class остаются в TDZ.
// EN: ModuleDeclarationInstantiation: creates env/bindings, initializes var
// and top-level functions before evaluation; let/const/class stay in TDZ.
procedure TJSModuleManager.InstantiateRecord(ARecord: TJSModuleRecord);
var
  I: Integer;
  Info: TJSModuleBindingInfo;
  B: TJSBinding;
  Init: TJSModuleFunctionInit;
begin
  if ARecord.Instantiated or (ARecord.Status = jmsErrored) then
    Exit;
  ARecord.Status := jmsInstantiating;
  ARecord.Env := TJSEnv.CreateDeclarative(FHeap, FGlobalEnv);
  FHeap.RegisterEnv(ARecord.Env);
  // Канонический binding для namespace модуля: через него ResolveExport
  // отдаёт одинаковую identity для всех `export * as`/namespace re-export.
  // EN: Canonical namespace binding for the module: ResolveExport returns the
  // same identity for all `export * as`/namespace re-exports.
  ARecord.NamespaceBinding := ARecord.Env.CreateMutableBindingId(
    FHeap.Names.InternName('#namespace'), False);
  ARecord.NamespaceBinding.Mutable := False;
  ARecord.NamespaceBinding.Initialized := False;
  if ARecord.ModuleType = 'json' then
  begin
    Info := ARecord.FindBindingInfo('*default*');
    if (Info = nil) or (ARecord.JsonValue = nil) then
      raise ModuleError('invalid JSON module record', ARecord.Specifier);
    B := ARecord.Env.CreateMutableBindingId(Info.NameId, False);
    B.Mutable := False;
    B.Initialized := True;
    B.Value := ARecord.JsonValue;
    ARecord.Instantiated := True;
    Exit;
  end;
  if ARecord.Proto = nil then
    Exit;
  for I := 0 to ARecord.Bindings.Count - 1 do
  begin
    Info := ARecord.Bindings.InfoAt(I);
    B := ARecord.Env.CreateMutableBindingId(Info.NameId, False);
    B.Mutable := not (Info.IsConst or Info.IsImport or Info.IsDefaultExpr);
    B.Initialized := Info.IsVar;
    B.Value := FHeap.Undefined;
  end;
  for I := 0 to ARecord.Proto.ModuleFunctionInits.Count - 1 do
  begin
    Init := ARecord.Proto.ModuleFunctionInits.InitAt(I);
    B := ARecord.FindLocalBinding(Init.Name);
    if B = nil then
      raise ModuleError('function binding not found: ' + Init.Name,
        ARecord.Specifier);
    B.Value := FVM.CreateModuleFunction(ARecord.Proto, Init.ProtoIndex,
      ARecord.Env);
    B.Initialized := True;
  end;
  ARecord.Instantiated := True;
end;

// Разрешает export name по module graph; local/indirect/star, cycle guard и
// исключение ambiguous star names.
// EN: Resolves an export name across the module graph; local/indirect/star,
// cycle guard, and ambiguous star exclusion.
function TJSModuleManager.ResolveExport(ARecord: TJSModuleRecord;
  const AName: UnicodeString; ASeen: TJSModuleNameList): TJSModuleExportEntry;
var
  I: Integer;
  Key: UnicodeString;
  E: TJSModuleExportEntry;
  Imp: TJSModuleImportEntry;
  Target: TJSModuleRecord;
  Candidate: TJSModuleExportEntry;
  ChildSeen: TJSModuleNameList;
  B: TJSBinding;
  Env: TJSEnv;
begin
  Key := ARecord.Specifier + #1 + ARecord.ModuleType + #1 + AName;
  if ASeen.HasName(Key) then
    Exit(nil);
  ASeen.AddName(Key);

  E := ARecord.ExportEntries.Find(AName);
  if E <> nil then
  begin
    if E.LocalName <> '' then
    begin
      // export { foo } where foo is imported = indirect re-export through
      // the import's target module (does not depend on alias linking order).
      // EN: export { foo } where foo is imported is an indirect re-export via
      // the import's target module (independent of alias linking order).
      Imp := ARecord.FindImport(E.LocalName);
      if Imp <> nil then
      begin
        Target := Imp.TargetModule;
        if Target = nil then
        begin
          Target := FindModule(Imp.ModuleSpecifier, Imp.ModuleType);
          Imp.TargetModule := Target;
        end;
        if Target = nil then
          raise ModuleError('module not found: ' + Imp.ModuleSpecifier,
            ARecord.Specifier);
        if Imp.IsNamespace then
        begin
          if Target.NamespaceBinding = nil then
            raise ModuleError('namespace binding not found: ' +
              Target.Specifier, ARecord.Specifier);
          E.Binding := Target.NamespaceBinding;
          E.BindingEnv := Target.Env;
          Exit(E);
        end;
        ChildSeen := ASeen.Clone;
        try
          Result := ResolveExport(Target, Imp.ImportName, ChildSeen);
        finally
          ChildSeen.Free;
        end;
        if Result = nil then
          Exit(nil);
        E.Binding := Result.Binding;
        E.BindingEnv := Result.BindingEnv;
        Exit(Result);
      end;
      B := ARecord.FindLocalBinding(E.LocalName);
      if B = nil then
        raise ModuleError('exported binding not found: ' + E.LocalName,
          ARecord.Specifier);
      // Local export of an imported binding resolves to the canonical target
      // binding so two star re-exports of the same binding are not ambiguous.
      // EN: Local export of an imported binding resolves to the canonical
      // target binding so two star re-exports of the same binding are not
      // ambiguous.
      Env := ARecord.Env;
      while B.AliasBinding <> nil do
      begin
        Env := B.AliasEnv;
        B := B.AliasBinding;
      end;
      E.Binding := B;
      E.BindingEnv := Env;
      Exit(E);
    end;
    Target := E.TargetModule;
    if Target = nil then
    begin
      Target := FindModule(E.ModuleSpecifier, E.ModuleType);
      E.TargetModule := Target;
    end;
    if Target = nil then
      raise ModuleError('module not found: ' + E.ModuleSpecifier,
        ARecord.Specifier);
    if E.ImportName = '*' then
    begin
      if Target.NamespaceBinding = nil then
        raise ModuleError('namespace binding not found: ' + Target.Specifier,
          ARecord.Specifier);
      E.Binding := Target.NamespaceBinding;
      E.BindingEnv := Target.Env;
      Exit(E);
    end;
    ChildSeen := ASeen.Clone;
    try
      Result := ResolveExport(Target, E.ImportName, ChildSeen);
    finally
      ChildSeen.Free;
    end;
    if Result = nil then
      Exit(nil);
    E.Binding := Result.Binding;
    E.BindingEnv := Result.BindingEnv;
    Exit(Result);
  end;

  Result := nil;
  for I := 0 to ARecord.ExportEntries.Count - 1 do
  begin
    E := ARecord.ExportEntries.EntryAt(I);
    if not E.IsStar then
      Continue;
    if AName = 'default' then
      Continue;
    Target := E.TargetModule;
    if Target = nil then
    begin
      Target := FindModule(E.ModuleSpecifier, E.ModuleType);
      E.TargetModule := Target;
    end;
    if Target = nil then
      raise ModuleError('module not found: ' + E.ModuleSpecifier,
        ARecord.Specifier);
    ChildSeen := ASeen.Clone;
    try
      Candidate := ResolveExport(Target, AName, ChildSeen);
    finally
      ChildSeen.Free;
    end;
    if Candidate = nil then
      Continue;
    if Result = nil then
      Result := Candidate
    else if (Result.Binding <> Candidate.Binding) or
      (Result.BindingEnv <> Candidate.BindingEnv) then
      // Ambiguous star exports are excluded from the namespace; importing the
      // name will fail with "export not found".
      // EN: Ambiguous star exports are excluded; importing them fails.
      Exit(nil);
  end;
end;

// Собирает имена, видимые для namespace, включая recursive export *;
// default никогда не реэкспортируется через star.
// EN: Collects namespace-visible names including recursive export *; default
// is never re-exported through star.
procedure TJSModuleManager.GetExportedNames(ARecord: TJSModuleRecord;
  ANames, ASeen: TJSModuleNameList);
var
  I, J: Integer;
  E: TJSModuleExportEntry;
  Target: TJSModuleRecord;
  ChildNames: TJSModuleNameList;
begin
  if ASeen.HasName(ARecord.Specifier + #1 + ARecord.ModuleType) then
    Exit;
  ASeen.AddName(ARecord.Specifier + #1 + ARecord.ModuleType);
  for I := 0 to ARecord.ExportEntries.Count - 1 do
  begin
    E := ARecord.ExportEntries.EntryAt(I);
    if not E.IsStar then
      ANames.AddName(E.ExportName);
  end;
  ChildNames := TJSModuleNameList.Create;
  try
    for I := 0 to ARecord.ExportEntries.Count - 1 do
    begin
      E := ARecord.ExportEntries.EntryAt(I);
      if not E.IsStar then
        Continue;
      Target := E.TargetModule;
      if Target = nil then
      begin
        Target := FindModule(E.ModuleSpecifier, E.ModuleType);
        E.TargetModule := Target;
      end;
      if Target = nil then
        Continue;
      ChildNames.Clear;
      // Дочерний обход использует собственный seen-набор для корректного
      // цикла, но имена всё равно исключают default.
      // EN: The child walk uses its own seen set for cycles; names still
      // exclude default.
      GetExportedNames(Target, ChildNames, ASeen);
      for J := 0 to ChildNames.Count - 1 do
        if ChildNames.NameAt(J) <> 'default' then
          ANames.AddName(ChildNames.NameAt(J));
    end;
  finally
    ChildNames.Free;
  end;
end;

// Линкует explicit exports и импорты; импортируемые bindings становятся
// immutable alias-ами на bindings экспортёра.
// EN: Links explicit exports and imports; imported bindings become immutable
// aliases of exporter bindings.
procedure TJSModuleManager.ResolveRecord(ARecord: TJSModuleRecord);
var
  I: Integer;
  E: TJSModuleExportEntry;
  Imp: TJSModuleImportEntry;
  Target: TJSModuleRecord;
  Seen: TJSModuleNameList;
  B: TJSBinding;
begin
  if ARecord.Resolved or (ARecord.Status = jmsErrored) then
    Exit;
  ARecord.Status := jmsResolving;
  Seen := TJSModuleNameList.Create;
  try
    for I := 0 to ARecord.ExportEntries.Count - 1 do
    begin
      E := ARecord.ExportEntries.EntryAt(I);
      if E.IsStar then
        Continue;
      Seen.Clear;
      if ResolveExport(ARecord, E.ExportName, Seen) = nil then
        raise ModuleError('export not found: ' + E.ExportName,
          ARecord.Specifier);
    end;
    for I := 0 to ARecord.Imports.Count - 1 do
    begin
      Imp := ARecord.Imports.EntryAt(I);
      if Imp.IsNamespace then
        Continue;
      Target := Imp.TargetModule;
      if Target = nil then
      begin
        Target := FindModule(Imp.ModuleSpecifier, Imp.ModuleType);
        Imp.TargetModule := Target;
      end;
      if Target = nil then
        raise ModuleError('module not found: ' + Imp.ModuleSpecifier,
          ARecord.Specifier);
      Seen.Clear;
      E := ResolveExport(Target, Imp.ImportName, Seen);
      if E = nil then
        raise ModuleError('export not found: ' + Imp.ImportName,
          ARecord.Specifier);
      B := ARecord.FindLocalBinding(Imp.LocalName);
      if B = nil then
        raise ModuleError('import binding not found: ' + Imp.LocalName,
          ARecord.Specifier);
      B.AliasBinding := E.Binding;
      B.AliasEnv := E.BindingEnv;
      B.Initialized := True;
      B.Mutable := False;
    end;
  finally
    Seen.Free;
  end;
  ARecord.Resolved := True;
  ARecord.Status := jmsLoaded;
end;

// Создаёт namespace после разрешения экспортов; значения остаются live.
// EN: Creates the namespace after export resolution; values remain live.
procedure TJSModuleManager.BuildNamespace(ARecord: TJSModuleRecord);
var
  Names: TJSModuleNameList;
  Seen: TJSModuleNameList;
  I: Integer;
  E: TJSModuleExportEntry;
begin
  if (ARecord.Namespace <> nil) or (ARecord.Status = jmsErrored) then
    Exit;
  Names := TJSModuleNameList.Create;
  Seen := TJSModuleNameList.Create;
  try
    GetExportedNames(ARecord, Names, Seen);
    Names.Sort;
    ARecord.Namespace := TJSModuleNamespace.Create(FHeap);
    FHeap.Register(ARecord.Namespace);
    if ARecord.NamespaceBinding <> nil then
    begin
      ARecord.NamespaceBinding.Value := ARecord.Namespace;
      ARecord.NamespaceBinding.Initialized := True;
    end;
    for I := 0 to Names.Count - 1 do
    begin
      Seen.Clear;
      E := ResolveExport(ARecord, Names.NameAt(I), Seen);
      if (E <> nil) and (E.Binding <> nil) then
        ARecord.Namespace.AddEntry(Names.NameAt(I), E.Binding, E.BindingEnv);
    end;
    ARecord.Namespace.Seal;
  finally
    Seen.Free;
    Names.Free;
  end;
end;

procedure TJSModuleManager.PrepareAll;
var
  I, J: Integer;
  Rec, Target: TJSModuleRecord;
  Imp: TJSModuleImportEntry;
  B: TJSBinding;
begin
  for I := 0 to FModules.Count - 1 do
    if not FModules.RecordAt(I).Instantiated then
      InstantiateRecord(FModules.RecordAt(I));
  for I := 0 to FModules.Count - 1 do
    ResolveRecord(FModules.RecordAt(I));
  for I := 0 to FModules.Count - 1 do
    BuildNamespace(FModules.RecordAt(I));
  // Namespace imports are bound after every namespace exists.
  for I := 0 to FModules.Count - 1 do
  begin
    Rec := FModules.RecordAt(I);
    for J := 0 to Rec.Imports.Count - 1 do
    begin
      Imp := Rec.Imports.EntryAt(J);
      if not Imp.IsNamespace then
        Continue;
      Target := Imp.TargetModule;
      if Target = nil then
      begin
        Target := FindModule(Imp.ModuleSpecifier, Imp.ModuleType);
        Imp.TargetModule := Target;
      end;
      if Target = nil then
        raise ModuleError('module not found: ' + Imp.ModuleSpecifier,
          Rec.Specifier);
      if Target.Namespace = nil then
        raise ModuleError('module failed: ' + Target.Specifier, Rec.Specifier);
      B := Rec.FindLocalBinding(Imp.LocalName);
      if B = nil then
        raise ModuleError('namespace import binding not found: ' + Imp.LocalName,
          Rec.Specifier);
      B.Value := Target.Namespace;
      B.Initialized := True;
      B.Mutable := False;
    end;
  end;
end;

// Запускает evaluation записи. Зависимости вне текущего cycle-стека
// ожидаются через completion Promise; cycle-edge не ожидается по module
// semantics. Повторный вход для evaluated/errored/evaluating записи использует
// уже созданный Promise.
// EN: Starts record evaluation. Dependencies outside the current cycle stack
// are awaited through completion Promises; a cycle edge is not awaited per
// module semantics. Re-entry for evaluated/errored/evaluating records reuses
// the existing Promise.
procedure TJSModuleManager.StartEvaluation(ARecord: TJSModuleRecord;
  AStack: TJSModuleRecordList);
var
  I: Integer;
  Dep, WaitTarget: TJSModuleRecord;
begin
  if ARecord.Status in [jmsEvaluated, jmsErrored, jmsEvaluating] then
  begin
    // Уже завершённый член errored-цикла сохраняет свой CycleRoot с
    // [[EvaluationError]]: повторный Evaluate/import должен отклониться той же
    // ошибкой (Evaluate шаг 1: перейти к CycleRoot).
    // EN: An already finished member of an errored cycle keeps its CycleRoot
    // with [[EvaluationError]]: a later Evaluate/import must reject with the
    // same error (Evaluate step 1: redirect to CycleRoot).
    if (ARecord.Status = jmsEvaluated) and
      (ARecord.CycleRoot <> nil) and (ARecord.CycleRoot <> ARecord) and
      ARecord.CycleRoot.EvalRejected then
    begin
      if ARecord.CycleRoot.EvalErrorValue <> nil then
        raise EJSThrow.Create(AnsiString(ARecord.CycleRoot.ErrorText),
          ARecord.CycleRoot.EvalErrorValue, 0, 0)
      else
        raise ModuleError(ARecord.CycleRoot.ErrorText, ARecord.Specifier);
    end;
    Exit;
  end;
  if ARecord.ModuleType = 'json' then
  begin
    if (ARecord.Env = nil) or (ARecord.Namespace = nil) then
    begin
      ARecord.Status := jmsEvaluating;
      ARecord.EvalPromise := FVM.AsyncHost.AsyncNewPromise;
      RejectRecord(ARecord, nil,
        'JSON module is not instantiated: ' + ARecord.Specifier);
      Exit;
    end;
    ARecord.Status := jmsEvaluating;
    ARecord.EvalPromise := FVM.AsyncHost.AsyncNewPromise;
    ARecord.EvalSettled := True;
    ARecord.EvalRejected := False;
    ARecord.Status := jmsEvaluated;
    FVM.AsyncHost.AsyncSettle(ARecord.EvalPromise, ARecord.Namespace, False);
    NotifyWaiters(ARecord);
    Exit;
  end;
  if (ARecord.Proto = nil) or (ARecord.Env = nil) then
  begin
    ARecord.Status := jmsEvaluating;
    ARecord.EvalPromise := FVM.AsyncHost.AsyncNewPromise;
    RejectRecord(ARecord, nil,
      'module is not instantiated: ' + ARecord.Specifier);
    Exit;
  end;

  ARecord.Status := jmsEvaluating;
  ARecord.EvalPromise := FVM.AsyncHost.AsyncNewPromise;
  ARecord.EvalSettled := False;
  ARecord.EvalRejected := False;
  ARecord.EvalErrorValue := nil;
  ARecord.WaitCount := 0;
  ARecord.BodyStarted := False;
  if ARecord.DfsIndex < 0 then
  begin
    ARecord.DfsIndex := FNextDfsIndex;
    Inc(FNextDfsIndex);
  end;
  ARecord.CycleRoot := ARecord;
  AStack.AddRecord(ARecord);
  try
    for I := 0 to ARecord.Dependencies.Count - 1 do
    begin
      Dep := ARecord.Dependencies.RecordAt(I);
      // Cycle edge (dependency уже в текущем DFS): не ждём его и наследуем
      // корень цикла, чтобы более поздние импортёры ждали именно его.
      // EN: Cycle edge (dependency is already in the current DFS): do not wait
      // for it, and inherit the cycle root so later importers wait on it.
      if AStack.IndexOf(Dep) >= 0 then
      begin
        ARecord.CycleRoot := Dep.CycleRoot;
        Continue;
      end;
      StartEvaluation(Dep, AStack);
      // Если зависимость — часть того же SCC (её CycleRoot на нашем стеке),
      // текущий модуль тоже относится к этому SCC.
      // EN: If the dependency is part of the same SCC (its CycleRoot is on our
      // stack), the current module also belongs to that SCC.
      if (Dep.CycleRoot <> Dep) and
        (AStack.IndexOf(Dep.CycleRoot) >= 0) then
        ARecord.CycleRoot := Dep.CycleRoot;
      if Dep.Status = jmsErrored then
      begin
        if Dep.EvalPromise = nil then
          RejectRecord(ARecord, nil, Dep.ErrorText)
        else
          RejectRecord(ARecord, Dep.EvalErrorValue, Dep.ErrorText);
        Exit;
      end;
      WaitTarget := Dep;
      // Импортёр async-модуля из цикла ждёт CycleRoot этого цикла, а не
      // отдельный leaf (InnerModuleEvaluation step 11.c.iv).
      // EN: An importer of an async module from a cycle waits for that cycle's
      // CycleRoot, not the individual leaf (InnerModuleEvaluation step 11.c.iv).
      if (not Dep.EvalSettled) and
        (Dep.CycleRoot <> ARecord.CycleRoot) then
        WaitTarget := Dep.CycleRoot;
      if WaitTarget.EvalSettled then
      begin
        if WaitTarget.EvalRejected then
        begin
          RejectRecord(ARecord, WaitTarget.EvalErrorValue, WaitTarget.ErrorText);
          Exit;
        end;
      end
      else if WaitTarget <> ARecord then
      begin
        Inc(ARecord.WaitCount);
        if WaitTarget.Waiters = nil then
          WaitTarget.Waiters := TJSModuleRecordList.Create;
        WaitTarget.Waiters.AddRecord(ARecord);
      end;
    end;
    if (ARecord.Status = jmsEvaluating) and (not ARecord.EvalSettled) and
      (ARecord.WaitCount = 0) and (not ARecord.BodyStarted) then
      StartBody(ARecord);
  finally
    I := AStack.IndexOf(ARecord);
    if I >= 0 then
      AStack.Delete(I);
  end;
end;

// Запускает тело модуля через async module entry. Callback EvaluationSettled
// может выполниться синхронно для модуля без top-level await.
// EN: Starts the module body through the async module entry. The
// EvaluationSettled callback may run synchronously for a module without
// top-level await.
procedure TJSModuleManager.StartBody(ARecord: TJSModuleRecord);
begin
  if ARecord.BodyStarted or ARecord.EvalSettled then
    Exit;
  ARecord.BodyStarted := True;
  FVM.CreateAsyncModuleEvaluation(ARecord.Proto, ARecord.Env,
    ARecord.EvalPromise, ARecord.Namespace, ARecord, @EvaluationSettled);
end;

// Завершение module body: фиксирует статус и будит/отклоняет зависимые
// модули. Promise уже settle-нут VM.
// EN: Module body completion: records status and resumes/rejects dependent
// modules. The Promise has already been settled by the VM.
procedure TJSModuleManager.EvaluationSettled(AContext: TJSAsyncContext;
  const AValue: TJSValue; ARejected: Boolean);
var
  Rec: TJSModuleRecord;
begin
  Rec := TJSModuleRecord(AContext.Owner);
  if (Rec = nil) or Rec.EvalSettled then
    Exit;
  Rec.EvalSettled := True;
  Rec.EvalRejected := ARejected;
  if ARejected then
  begin
    Rec.Status := jmsErrored;
    Rec.EvalErrorValue := AValue;
    if AValue <> nil then
      Rec.ErrorText := AValue.ToString
    else
      Rec.ErrorText := 'module evaluation failed';
  end
  else
    Rec.Status := jmsEvaluated;
  NotifyWaiters(Rec);
end;

// Отклоняет запись без запуска тела: link/evaluation failure, dependency
// rejection или ошибка инициализации. Сохраняет ошибку для повторных вызовов.
// EN: Rejects a record without starting its body: link/evaluation failure, a
// dependency rejection, or initialization error. Preserves the error for
// repeated calls.
procedure TJSModuleManager.RejectRecord(ARecord: TJSModuleRecord;
  const AValue: TJSValue; const AText: UnicodeString);
begin
  if ARecord.EvalSettled then
    Exit;
  ARecord.EvalSettled := True;
  ARecord.EvalRejected := True;
  ARecord.Status := jmsErrored;
  ARecord.ErrorText := AText;
  if AValue <> nil then
    ARecord.EvalErrorValue := AValue
  else
    ARecord.EvalErrorValue := FVM.MakeErrorValue(AnsiString(AText));
  FVM.AsyncHost.AsyncSettle(ARecord.EvalPromise, ARecord.EvalErrorValue, True);
  NotifyWaiters(ARecord);
end;

// Будит зависимые записи после settle. При rejection первый же waiter
// отклоняется с тем же error value; готовые к исполнению тела ставятся в
// FReady и запускаются ProcessReady в порядке DFS-индекса (DFS-инвариант
// async-модулей), а не рекурсивно из середины списка waiters.
// EN: Notifies dependent records after settlement. On rejection the first
// waiter is rejected with the same error value; ready bodies are queued in
// FReady and started by ProcessReady in DFS-index order (async module DFS
// invariant), not recursively from the middle of the waiter list.
procedure TJSModuleManager.NotifyWaiters(ARecord: TJSModuleRecord);
var
  I: Integer;
  W: TJSModuleRecord;
begin
  if ARecord.Waiters = nil then
    Exit;
  for I := 0 to ARecord.Waiters.Count - 1 do
  begin
    W := ARecord.Waiters.RecordAt(I);
    if W.EvalSettled then
      Continue;
    if W.WaitCount > 0 then
      Dec(W.WaitCount);
    if ARecord.EvalRejected then
      RejectRecord(W, ARecord.EvalErrorValue, ARecord.ErrorText)
    else if (W.Status = jmsEvaluating) and (W.WaitCount = 0) and
      (not W.BodyStarted) then
      FReady.AddRecord(W);
  end;
  ProcessReady;
end;

// Запускает готовые тела модулей в порядке DFS-индекса. Повторный вход во
// время синхронного settle вложенного модуля не запускает второй цикл: новый
// ready-элемент подхватывает внешний ProcessReady.
// EN: Starts ready module bodies in DFS-index order. Re-entering during a
// nested module's synchronous settle does not start a second loop: newly ready
// entries are picked up by the outer ProcessReady.
procedure TJSModuleManager.ProcessReady;
var
  I, BestIdx: Integer;
  Rec, Best: TJSModuleRecord;
begin
  if FNotifying then
    Exit;
  FNotifying := True;
  try
    while FReady.Count > 0 do
    begin
      BestIdx := 0;
      Best := FReady.RecordAt(0);
      for I := 1 to FReady.Count - 1 do
      begin
        Rec := FReady.RecordAt(I);
        if Rec.DfsIndex < Best.DfsIndex then
        begin
          BestIdx := I;
          Best := Rec;
        end;
      end;
      FReady.Delete(BestIdx);
      if (Best.Status = jmsEvaluating) and (not Best.EvalSettled) and
        (Best.WaitCount = 0) and (not Best.BodyStarted) then
        StartBody(Best);
    end;
  finally
    FNotifying := False;
  end;
end;

// Загружает/линкует граф и возвращает completion Promise корневого модуля.
// Parse/load/link ошибки пробрасываются синхронно; execution/TLA-ошибки
// отклоняют Promise. Повторный specifier использует кэш и тот же Promise.
// EN: Loads/links the graph and returns the root completion Promise.
// Parse/load/link errors are thrown synchronously; execution/TLA errors reject
// the Promise. A repeated specifier uses the cache and the same Promise.
function TJSModuleManager.EvaluateModule(const ASource,
  ASpecifier: UnicodeString): TJSValue;
var
  Spec: UnicodeString;
  Rec: TJSModuleRecord;
  Stack: TJSModuleRecordList;
begin
  Spec := ASpecifier;
  if Spec = '' then
    Spec := '<module>';
  Spec := FHost.Resolve(Spec, '');
  if Spec = '' then
    raise ModuleError('cannot resolve root module', ASpecifier);
  Rec := FindModule(Spec, '');
  if Rec = nil then
  begin
    Rec := nil;
    try
      Rec := CreateRecord(Spec, '', ASource);
      LoadDependencies(Rec);
    except
      on E: Exception do
      begin
        if Rec <> nil then
        begin
          Rec.Status := jmsErrored;
          Rec.ErrorText := UnicodeString(E.Message);
          Rec.ErrorValue := ExceptionErrorValue(E);
        end;
        raise;
      end;
    end;
  end
  else if (Rec.Status = jmsErrored) and (Rec.EvalPromise = nil) then
    raise EJSThrow.Create(AnsiString(Rec.ErrorText), Rec.ErrorValue, 0, 0);
  try
    PrepareAll;
    Stack := TJSModuleRecordList.Create;
    try
      StartEvaluation(Rec, Stack);
    finally
      Stack.Free;
    end;
  except
    on E: Exception do
    begin
      Rec.Status := jmsErrored;
      Rec.ErrorText := UnicodeString(E.Message);
      Rec.ErrorValue := ExceptionErrorValue(E);
      raise;
    end;
  end;
  if Rec.EvalPromise = nil then
    raise ModuleError('module evaluation did not produce a Promise',
      Rec.Specifier);
  Result := Rec.EvalPromise;
end;

// Ошибки resolve/load/link/eval в dynamic import не покидают JS как
// синхронный throw: они становятся rejected Promise. Бюджет/память/lifetime
// не подменяются Promise, иначе движок не смог бы прервать исполнение.
// EN: Resolve/load/link/eval errors in dynamic import do not escape as a
// synchronous throw: they reject the Promise. Budget/memory/lifetime errors
// are not converted, otherwise the engine could not abort execution.
// Ошибки resolve/load/link/eval в dynamic import не покидают JS как
// синхронный throw: они становятся rejected Promise. Бюджет/память/lifetime
// не подменяются Promise, иначе движок не смог бы прервать исполнение.
// EN: Resolve/load/link/eval errors in dynamic import do not escape as a
// synchronous throw: they reject the Promise. Budget/memory/lifetime errors
// are not converted, otherwise the engine could not abort execution.
procedure TJSModuleManager.RejectImportPromise(const APromise: TJSValue;
  AError: Exception);
var
  ErrValue: TJSValue;
begin
  ErrValue := ExceptionErrorValue(AError);
  FVM.AsyncHost.AsyncSettle(APromise, ErrValue, True);
end;

procedure TJSModuleManager.FinishImportJob(AJob: TJSImportJob);
begin
  if AJob = nil then
    Exit;
  FImportJobs.RemoveJob(AJob);
  AJob.Free;
end;

// Загрузка/линковка/старт evaluation в микрозадаче. Job уже владеет Promise,
// который вернулся JS; при успехе он связывается с completion Promise модуля.
// EN: Loading/linking/evaluation start run in a microtask. The job already owns
// the Promise returned to JS; on success it is linked to the module completion
// Promise.
function TJSModuleManager.RunDynamicImportJob(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Job: TJSImportJob;
  ReqType, Resolved, Source: UnicodeString;
  Found: Boolean;
  Rec: TJSModuleRecord;
  Stack: TJSModuleRecordList;
  Fulfilled, Rejected: TJSFunction;
begin
  Result := FHeap.Undefined;
  Job := TJSImportJob(AUserData);
  Rec := nil;
  try
    ReqType := Job.ModuleType;
    Resolved := FHost.Resolve(Job.Specifier, Job.Referrer);
    if Resolved = '' then
      raise ModuleError('cannot resolve module: ' + Job.Specifier,
        Job.Referrer);
    Rec := FindModule(Resolved, ReqType);
    if Rec = nil then
    begin
      Found := False;
      Source := FHost.Load(Resolved, Found);
      if not Found then
        raise ModuleError('module not found: ' + Resolved, Job.Referrer);
      Rec := CreateRecord(Resolved, ReqType, Source);
      LoadDependencies(Rec);
    end
    else if (Rec.Status = jmsErrored) and (Rec.EvalPromise = nil) then
      raise EJSThrow.Create(AnsiString(Rec.ErrorText), Rec.ErrorValue, 0, 0);
    PrepareAll;
    Stack := TJSModuleRecordList.Create;
    try
      StartEvaluation(Rec, Stack);
    finally
      Stack.Free;
    end;
    // Для уже evaluating/evaluated записи StartEvaluation переиспользует
    // готовый completion Promise; namespace — его fulfillment value.
    // EN: For an evaluating/evaluated record StartEvaluation reuses the
    // existing completion Promise; the namespace is its fulfillment value.
    if Rec.EvalPromise = nil then
      raise ModuleError('module evaluation did not produce a Promise',
        Rec.Specifier);
    Job.EvalPromise := Rec.EvalPromise;
    Fulfilled := FHeap.NewNativeFunction('', 1, @DynamicImportFulfilled, Job);
    Rejected := FHeap.NewNativeFunction('', 1, @DynamicImportRejected, Job);
    FVM.AsyncHost.AsyncThen(Job.EvalPromise, Fulfilled, Rejected);
  except
    on E: EJSBudgetExceeded do
    begin
      FinishImportJob(Job);
      raise;
    end;
    on E: EJSMemoryLimitExceeded do
    begin
      FinishImportJob(Job);
      raise;
    end;
    on E: EJSValueLifetimeError do
    begin
      FinishImportJob(Job);
      raise;
    end;
    on E: Exception do
    begin
      if (Rec <> nil) and (Rec.EvalPromise = nil) then
      begin
        Rec.Status := jmsErrored;
        Rec.ErrorText := UnicodeString(E.Message);
        Rec.ErrorValue := ExceptionErrorValue(E);
      end;
      RejectImportPromise(Job.Promise, E);
      FinishImportJob(Job);
    end;
  end;
end;

function TJSModuleManager.DynamicImportFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Job: TJSImportJob;
  V: TJSValue;
begin
  Job := TJSImportJob(AUserData);
  V := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    V := AArgs.ValueAt(0);
  FVM.AsyncHost.AsyncSettle(Job.Promise, V, False);
  FinishImportJob(Job);
  Result := FHeap.Undefined;
end;

function TJSModuleManager.DynamicImportRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Job: TJSImportJob;
  V: TJSValue;
begin
  Job := TJSImportJob(AUserData);
  V := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 0) then
    V := AArgs.ValueAt(0);
  FVM.AsyncHost.AsyncSettle(Job.Promise, V, True);
  FinishImportJob(Job);
  Result := FHeap.Undefined;
end;

// EvaluateImportCall options processing: синхронно проверяет options и
// перечисляет import attributes через EnumerableOwnPropertyNames (только
// собственные enumerable string-ключи; для Proxy это ровно один
// getOwnPropertyDescriptor на ключ и Get для значения). Невалидные
// options/with/значения дают TypeError; исключения getter-ов/ownKeys
// пробрасываются вызывающему для reject Promise.
// EN: EvaluateImportCall options processing: synchronously validates options
// and enumerates import attributes via EnumerableOwnPropertyNames (own
// enumerable string keys only; for a Proxy exactly one
// getOwnPropertyDescriptor per key and Get for the value). Invalid
// options/with/values raise TypeError; getter/ownKeys exceptions propagate to
// the caller for Promise rejection.
procedure TJSModuleManager.ParseDynamicImportOptions(const AOptions: TJSValue;
  out AModuleType: UnicodeString);
var
  Obj: TJSObject;
  Names: TJSStringList;
  WithVal, Val: TJSValue;
  P: TJSProperty;
  I: Integer;
  Key: UnicodeString;
begin
  AModuleType := '';
  if (AOptions = nil) or AOptions.IsUndefined then
    Exit;
  if not AOptions.IsObject then
    raise EJSThrow.Create('TypeError: import options must be an object',
      nil, 0, 0);
  WithVal := TJSObject(AOptions).Get('with');
  if (WithVal = nil) or WithVal.IsUndefined then
    Exit;
  if not WithVal.IsObject then
    raise EJSThrow.Create('TypeError: import with option must be an object',
      nil, 0, 0);
  Obj := TJSObject(WithVal);
  Names := TJSStringList.Create;
  try
    Obj.CollectOwnKeys(Names);
    for I := 0 to Names.Count - 1 do
    begin
      Key := Names.NameAt(I);
      if JSIsSymbolKey(Key) then
        Continue;
      P := Obj.GetOwnProperty(Key);
      if (P = nil) or (not P.Enumerable) then
        Continue;
      Val := Obj.Get(Key);
      if not Val.IsString then
        raise EJSThrow.Create('TypeError: import attribute value must be a string',
          nil, 0, 0);
      if Key = 'type' then
      begin
        AModuleType := Val.StringValue;
        if AModuleType <> 'json' then
          raise EJSThrow.Create('TypeError: unsupported module type: ' +
            AnsiString(AModuleType), nil, 0, 0);
      end;
    end;
  finally
    Names.Free;
  end;
end;

// Dynamic import синхронно создаёт и возвращает Promise, затем конвертирует
// specifier (ToString) и синхронно обрабатывает options/import attributes
// (EvaluateImportCall); ошибка конверсии/валидации отклоняет этот Promise, а
// не бросается синхронно (IfAbruptRejectPromise). Загрузка/линковка/evaluation
// выполняются в микрозадаче, чтобы сохранить порядок «текущий module — затем
// импортированный».
// EN: Dynamic import synchronously creates and returns a Promise, then converts
// the specifier (ToString) and synchronously processes options/import
// attributes (EvaluateImportCall); conversion/validation errors reject the
// Promise instead of throwing synchronously (IfAbruptRejectPromise).
// Loading/linking/evaluation run in a microtask to preserve "current module
// first, imported next" order.
function TJSModuleManager.DynamicImport(const ASpecifierValue: TJSValue;
  const AReferrer: UnicodeString; const AOptions: TJSValue): TJSValue;
var
  Job: TJSImportJob;
  Promise: TJSValue;
  Fn: TJSFunction;
  ReqType: UnicodeString;
begin
  Promise := FVM.AsyncHost.AsyncNewPromise;
  Job := TJSImportJob.Create('', AReferrer, AOptions, Promise);
  Job.SpecifierValue := ASpecifierValue;
  FImportJobs.AddJob(Job);
  try
    if ASpecifierValue.IsSymbol then
      raise EJSThrow.Create('TypeError: cannot convert Symbol to string',
        nil, 0, 0);
    Job.Specifier := ASpecifierValue.ToString;
    ParseDynamicImportOptions(AOptions, ReqType);
    Job.ModuleType := ReqType;
    Job.Options := nil;
  except
    on E: Exception do
    begin
      Job.SpecifierValue := nil;
      Job.Options := nil;
      if (E is EJSBudgetExceeded) or (E is EJSMemoryLimitExceeded) or
        (E is EJSValueLifetimeError) then
      begin
        FinishImportJob(Job);
        raise;
      end;
      RejectImportPromise(Promise, E);
      FinishImportJob(Job);
      Result := Promise;
      Exit;
    end;
  end;
  Job.SpecifierValue := nil;
  Fn := FHeap.NewNativeFunction('', 0, @RunDynamicImportJob, Job);
  FHeap.EnqueueMicrotask(Fn, FHeap.Undefined, nil);
  Result := Promise;
end;

function TJSModuleManager.GetImportMeta(
  const AModuleSpecifier: UnicodeString): TJSValue;
var
  Rec: TJSModuleRecord;
  Meta: TJSObject;
begin
  if AModuleSpecifier = '' then
    raise EJSThrow.Create('TypeError: import.meta is only valid in modules',
      nil, 0, 0);
  Rec := FindModule(AModuleSpecifier, '');
  if Rec = nil then
    raise EJSThrow.Create('TypeError: module metadata is not available',
      nil, 0, 0);
  if Rec.ImportMeta = nil then
  begin
    Meta := FHeap.NewObject(nil);
    Rec.ImportMeta := Meta;
    FHost.PopulateImportMeta(AModuleSpecifier, Meta);
  end;
  Result := Rec.ImportMeta;
end;

procedure TJSModuleManager.MarkRoots(AHeap: TJSHeap);
var
  I: Integer;
  Rec: TJSModuleRecord;
  Job: TJSImportJob;
begin
  for I := 0 to FModules.Count - 1 do
  begin
    Rec := FModules.RecordAt(I);
    if Rec.Env <> nil then
      AHeap.MarkEnv(Rec.Env);
    if Rec.Namespace <> nil then
      AHeap.MarkValue(Rec.Namespace);
    if Rec.ImportMeta <> nil then
      AHeap.MarkValue(Rec.ImportMeta);
    if Rec.JsonValue <> nil then
      AHeap.MarkValue(Rec.JsonValue);
    if Rec.EvalPromise <> nil then
      AHeap.MarkValue(Rec.EvalPromise);
    if Rec.ErrorValue <> nil then
      AHeap.MarkValue(Rec.ErrorValue);
    if Rec.EvalErrorValue <> nil then
      AHeap.MarkValue(Rec.EvalErrorValue);
    if Rec.Proto <> nil then
      Rec.Proto.Trace(AHeap);
  end;
  for I := 0 to FImportJobs.Count - 1 do
  begin
    Job := FImportJobs.JobAt(I);
    if Job.SpecifierValue <> nil then
      AHeap.MarkValue(Job.SpecifierValue);
    if Job.Options <> nil then
      AHeap.MarkValue(Job.Options);
    if Job.Promise <> nil then
      AHeap.MarkValue(Job.Promise);
    if Job.EvalPromise <> nil then
      AHeap.MarkValue(Job.EvalPromise);
  end;
end;

end.
