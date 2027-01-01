unit jscore;
{$mode objfpc}{$H+}

{ jscore — базовая объектная модель и значения JavaScript. / Core JS object model and values.
  Назначение: TJSValue, TJSObject, свойства, прототипы, окружения, арена и
  конверсии ToPrimitive/ToString/ToNumber/ToBigInt; BigInt хранится как
  primitive с канонической десятичной строкой; фундамент для парсера,
  компилятора и VM. PropertyKey для канонического array index использует IntToStr вместо
  общего JSNumberToString. TJSArray хранит обычные индексы dense-списком и
  materialize-ит их в property map при descriptors/keys/for-in/freeze/seal.
  EN: Purpose: TJSValue/TJSObject/properties/prototypes/environments/arena and
  EN: ToPrimitive/ToString/ToNumber/ToBigInt conversions; BigInt is a primitive
  EN: with a canonical decimal string; foundation for parser/compiler/VM.
  EN: PropertyKey uses IntToStr for canonical array indices. TJSArray stores normal
  EN: indices in a dense list and materializes them into property map on demand.
  Multi-realm: TJSRealm владеет global/global env и полным набором
  realm-интринсиков; TJSHeap хранит PrimaryRealm/CurrentRealm/Realms, а
  свойства XxxPrototype — алиасы CurrentRealm; функции/global-env/кадры несут
  realm, GetFunctionRealm/GetPrototypeFromConstructor учитывают realm newTarget;
  TJSRealm хранит канонический ThrowTypeError и per-realm getter-ы legacy
  caller/arguments.
  Устройство: значения — классы в арене TJSHeap; объекты хранят свойства в
  TJSPropertyMap (хэш на TList), поиск идёт по цепочке прототипов; окружения
  TJSThisBox хранит lexical this производного конструктора; TJSEnv разрешают
  имена динамически, а per-heap TJSNameTable выдаёт стабильные
  NameId для быстрого сравнения bindings.   TJSHeap выполняет точный mark & sweep
  (значения и окружения), ведёт free-list примитивов, Protect-корни и
  post-sweep очередь FinalizationRegistry; per-heap кэши малых целых
  [-128..1024] и односимвольных ASCII-строк/пустой строки являются
  фиксированными GC-корнями (не попадают в Sweep и освобождаются один раз в
  Destroy). ArrayIteratorFunction — общий
  встроенный @@iterator для Array/arguments (GC-корень). WeakMap/WeakSet используют
  ephemeron-fixpoint в mark-фазе (значение WeakMap помечается только при
  помеченном ключе), WeakRef/FinalizationRegistry очищаются через
  PruneWeakEntries после mark-фазы; незарегистрированные Symbol собираются
  как обычные значения, а символьные ключи свойств живых объектов удерживают
  свой Symbol. Прототипы
  TJSFunctionCode учитываются refcount-ом, который удерживают функции.
  Установка [[Prototype]] проверяет цепочку и отклоняет цикл, иначе поиск
  отсутствующего свойства зацикливался бы. Неизвестные идентификаторы при
  чтении разрешаются callback-ом TJSUnknownIdentifierCallback
  (TJSHeap.TryResolveUnknownIdentifier): успешный результат материализуется
  как собственное свойство глобального объекта (writable/enumerable/
  configurable = true), существующее свойство callback-а не перезаписывается;
  флаг FResolvingUnknownIdentifier защищает от рекурсии и сбрасывается в
  finally. ResolveBindingEx при этом не имеет побочных эффектов — хук
  вызывается только из GetBindingValueId. Горячие accessors TList-наследников
  читают List^[i] без CheckIndex/Get. ResolveBindingEx проверяет declarative
  bindings env раньше object properties, чтобы внутренние скрытые temps не
  задевали proxy has-trap внутри with. TJSObject хранит битовые флаги вида
  (array/proxy/integer-indexed/function/arguments/HTMLDDA) для быстрых проверок hot path
  вместо VMT/виртуальных вызовов (jofIsHTMLDDA даёт Annex B typeof/ToBoolean
  semantics для `$262.IsHTMLDDA`). TJSProperty хранит NameId, TJSPropertyMap
  ищет по целочисленному id, а TJSObject.ShapeVersion инвалидирует property
  cache при изменении формы/прототипа. TJSStringList владеет
  TJSStringEntry: Clear/Destroy освобождают элементы вместе со списком;
  для списков >= 32 строк лениво строится хеш-индекс (HasName O(1)).
  TJSEnv несёт монотонный per-heap EnvId для ABA-защиты слабых кэшей имён.
  TJSObject.FindOwnPropertyById отдаёт собственное свойство без virtual
  dispatch для inherited IC; AllowsPrototypePropertyCache отключает
  переиспользование prototype-записи для exotic namespace/host-объектов.
  TJSFunction.CallNativeDirect вызывает FNative напрямую под
  EnterNative/LeaveNative без переключения realm (вызывающий проверил realm);
  HasDirectNativeCallback отличает настоящие native-функции от подклассов
  (IntlBoundFunction/HostFunction/ProxyFunction), переопределяющих Call.
  CollectOwnKeys сортирует числовые индексы один раз O(N log N), а не
  повторным сканированием property map.
  EN: Multi-realm: TJSRealm owns global/global env and the complete realm
  intrinsic set; TJSHeap keeps PrimaryRealm/CurrentRealm/Realms and XxxPrototype
  properties alias CurrentRealm; functions/global env/frames carry a realm,
  GetFunctionRealm/GetPrototypeFromConstructor honor newTarget's realm;
  TJSRealm stores the canonical ThrowTypeError and per-realm legacy
  caller/arguments getters.
  EN: Design: values are classes in TJSHeap arena; objects store properties in TJSPropertyMap (hash over TList),
  EN: lookup walks prototype chain; TJSEnv resolves names dynamically, per-heap TJSNameTable gives stable NameId
  EN: for fast binding comparisons. TJSHeap does precise mark & sweep (values and envs), keeps primitive free-lists
  EN: and Protect roots, stores well-known symbols, the Symbol.for registry, the microtask queue,
  EN: and the post-sweep FinalizationRegistry queue; per-heap caches of small
  EN: integers [-128..1024] and single-character ASCII/empty strings are fixed
  EN: GC roots (never swept; freed once in Destroy); built-in iterators share
  TJSBuiltinIterator with CanonicalNext/TryStepDirect and TJSRealm stores their
  canonical next functions (GC roots); unknown identifiers read
  EN: from JS are resolved through the TJSUnknownIdentifierCallback hook
  EN: (TJSHeap.TryResolveUnknownIdentifier): a successful result is materialized
  EN: as an own global property (writable/enumerable/configurable = true), an
  EN: existing callback-created property is kept, and FResolvingUnknownIdentifier
  EN: guards against recursion (reset in finally); ResolveBindingEx stays
  EN: side-effect free and the hook is called only from GetBindingValueId.
  EN: WeakMap/WeakSet use an
  EN: ephemeron fixpoint in the mark phase (a WeakMap value is marked only when
  EN: its key is marked), WeakRef/FinalizationRegistry are pruned via
  EN: PruneWeakEntries after the mark phase; unregistered Symbols are collected
  EN: like ordinary values, while symbol property keys of live objects retain
  EN: their Symbol. TJSFunctionCode prototypes
  EN: are refcounted and retained by functions. [[Prototype]] assignment validates the chain and
  EN: rejects cycles, which would otherwise make missing-property lookup loop forever.
  EN: Hot TList-descendant accessors read List^[i] without CheckIndex/Get.
  EN: TJSStringList owns its TJSStringEntry items: Clear/Destroy free entries;
  lists with >= 32 strings lazily build a hash index (HasName O(1)).
  CollectOwnKeys sorts numeric indices once O(N log N) instead of rescanning
  the property map.
  Связи: используется всеми модулями движка; не зависит от CLI и VM.
  EN: Links: used by all engine modules; does not depend on CLI or VM.
  Host-wrapper cache is a per-heap weak list (pruned before sweep);
  OnResolveUnknownProperty materializes missing ordinary properties;
  jofHasIndexedProps/jofIsIndexedRef support indexed host-property tokens.
  RegExpCache is an opaque per-heap cache owned by jsregex and freed in
  TJSHeap.Destroy (no global state; safe across independent engines). }

interface

uses
  SysUtils, Classes, Math, jsbigint;

const
  // Выше этого индекса/длины dense-хранилище не создаётся: разреженные
  // массивы остаются в property map.
  // EN: Above this index/length dense storage is not created: sparse arrays remain in the property
  // EN: map.
  JSDenseArrayMaxLength = 65536;

type
  TJSValueKind = (jvkUndefined, jvkNull, jvkBoolean, jvkNumber, jvkBigInt,
    jvkString, jvkSymbol, jvkObject);
  TJSPropertyKind = (jpkData, jpkAccessor);
  TJSEnvKind = (jekDeclarative, jekObject, jekGlobal);
  TJSFunctionKind = (jfkScript, jfkNative, jfkBound);

const
  // Битовые флаги горячих проверок вида объекта: заменяют VMT-проверки
  // `is TJSArray`/virtual IsProxyObject/IsIntegerIndexedObject в hot path.
  // EN: Bit flags for hot object-kind checks, replacing VMT `is TJSArray` and
  // virtual IsProxyObject/IsIntegerIndexedObject checks in hot paths.
  jofIsArray = 1;
  jofIsProxy = 2;
  jofIsIntegerIndexed = 4;
  jofIsFunction = 8;
  jofIsArguments = 16;
  jofIsHTMLDDA = 32;
  jofIsIndexedRef = 64;
  jofHasIndexedProps = 128;

type
  TJSObject = class;
  TJSFunction = class;
  TJSFunctionHost = class;
  TJSArray = class;
  TJSEnv = class;
  TJSRealm = class;
  TJSHeap = class;
  TJSValueList = class;
  TJSStringList = class;

  TJSGCMarkRootsEvent = procedure(AHeap: TJSHeap) of object;

  TJSValue = class
  private
    FKind: TJSValueKind;
    FBoolValue: Boolean;
    FNumberValue: Double;
    FStringValue: UnicodeString;
    FSymbolDesc: UnicodeString;
    FHasSymbolDesc: Boolean;
    FMark: Boolean;
    FAlive: Boolean;
  public
    constructor Create(AKind: TJSValueKind);
    procedure TraceChildren(AHeap: TJSHeap); virtual;
    procedure CheckAlive;
    function IsUndefined: Boolean; inline;
    function IsNull: Boolean; inline;
    function IsBoolean: Boolean; inline;
    function IsNumber: Boolean; inline;
    function IsBigInt: Boolean; inline;
    function IsString: Boolean; inline;
    function IsSymbol: Boolean; inline;
    function IsObject: Boolean; inline;
    // Результат последней mark-фазы GC; используется weak-коллекциями.
    // EN: Result of the last GC mark phase; used by weak collections.
    function IsMarked: Boolean; inline;
    function AsObject: TJSObject;
    function ToBoolean: Boolean; virtual;
    function ToNumber: Double; virtual;
    // Каноническая десятичная строка BigInt; для Number/String/Boolean
    // выполняет ToBigInt по правилам ES2020 и бросает EJSThrow при ошибке.
    // EN: Canonical BigInt decimal string; applies ES2020 ToBigInt to
    // Number/String/Boolean and raises EJSThrow on failure.
    function ToBigIntString: UnicodeString;
    function ToString: UnicodeString; reintroduce; virtual;
    function ToPrimitive(AHint: TJSValueKind): TJSValue; virtual;
    function TypeOfName: AnsiString;
    function PropertyKey: UnicodeString;
    property Kind: TJSValueKind read FKind;
    property BoolValue: Boolean read FBoolValue;
    property NumberValue: Double read FNumberValue;
    property StringValue: UnicodeString read FStringValue;
    property SymbolDescription: UnicodeString read FSymbolDesc;
    // Отличает Symbol()/Symbol(undefined) от Symbol("") для .description.
    // EN: Distinguishes Symbol()/Symbol(undefined) from Symbol("") for .description.
    property HasSymbolDescription: Boolean read FHasSymbolDesc;
  end;

  // Callback ленивого разрешения неизвестного идентификатора. Не зависит от
  // jsengine: true — имя найдено, AValue заполнен значением этого heap-а
  // (nil трактуется как undefined); false — имени нет и применяется обычная
  // семантика отсутствующего идентификатора.
  // EN: Lazy unknown-identifier callback, independent of jsengine: true means
  // the name was found and AValue holds a value from this heap (nil means
  // undefined); false applies ordinary missing-identifier semantics.
  TJSUnknownIdentifierCallback = function(const AName: UnicodeString;
    out AValue: TJSValue): Boolean of object;

  // Callback ленивого разрешения отсутствующего обычного свойства host-wrapper-а.
  // AOwner — wrapper-владелец; AOwnerHost — его Pascal-объект (nil для корня).
  // EN: Lazy missing ordinary-property resolver for a host wrapper. AOwner is
  // the owner wrapper; AOwnerHost is its Pascal object (nil for the root).
  TJSUnknownPropertyCallback = function(AOwner: TJSObject;
    AOwnerHost: TObject; const AName: UnicodeString;
    out AValue: TJSValue): Boolean of object;

  TJSValueList = class(TList)
  public
    function AddValue(AValue: TJSValue): Integer; inline;
    function ValueAt(AIndex: Integer): TJSValue; inline;
    procedure SetValueAt(AIndex: Integer; AValue: TJSValue); inline;
    function LastValue: TJSValue; inline;
    procedure PushValue(AValue: TJSValue); inline;
    function PopValue: TJSValue; inline;
  end;

  // Список объектов: используется GC для weak-контейнеров, зарегистрированных
  // во время mark-фазы, и не требует дженериков/динамических массивов.
  // EN: Object list: used by GC for weak containers registered during the mark
  // phase; avoids generics/dynamic arrays.
  TJSObjectList = class(TList)
  public
    function ObjectAt(AIndex: Integer): TJSObject; inline;
    procedure AddObject(AObject: TJSObject); inline;
  end;

  EJSThrow = class(Exception)
  private
    FValue: TJSValue;
    FLine: Integer;
    FColumn: Integer;
  public
    constructor Create(const AMessage: AnsiString; AValue: TJSValue;
      ALine, AColumn: Integer); overload;
    procedure SetLocation(ALine, AColumn: Integer);
    property Value: TJSValue read FValue write FValue;
    property Line: Integer read FLine;
    property Column: Integer read FColumn;
  end;

  EJSInternalError = class(Exception);
  EJSValueLifetimeError = class(Exception);
  EJSMemoryLimitExceeded = class(Exception);

  TJSProperty = class
  public
    Name: UnicodeString;
    NameId: Integer;
    OrderIndex: Integer;
    Kind: TJSPropertyKind;
    Value: TJSValue;
    Getter: TJSValue;
    Setter: TJSValue;
    Writable: Boolean;
    Enumerable: Boolean;
    Configurable: Boolean;
    constructor CreateData(const AName: UnicodeString; AValue: TJSValue;
      AWritable, AEnumerable, AConfigurable: Boolean);
    constructor CreateAccessor(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean);
  end;

  TJSPropertyList = class(TList)
  public
    function PropAt(AIndex: Integer): TJSProperty;
    function Find(const AName: UnicodeString): TJSProperty;
    procedure AddProp(AProperty: TJSProperty);
    procedure RemoveProp(AProperty: TJSProperty);
  end;

  TJSPropertyBucket = class(TList)
  public
    function Find(const AName: UnicodeString): TJSProperty;
    function FindById(ANameId: Integer): TJSProperty;
  end;

  TJSPropertyMap = class
  private
    FOrder: TJSPropertyList;
    FBuckets: TList;
    FCount: Integer;
    FIndexPropertyCount: Integer;
    FTombstones: Integer;
    FLastKey: UnicodeString;
    FLastProp: TJSProperty;
    FHeap: TJSHeap;
    FOwner: TJSObject;
    function BucketFor(const AName: UnicodeString): TJSPropertyBucket;
    function BucketForId(ANameId: Integer): TJSPropertyBucket;
    procedure Rehash;
    procedure CompactOrder;
    procedure EnsureCompact; inline;
    function PropertyBytes(AProperty: TJSProperty): Int64;
  public
    constructor Create(AHeap: TJSHeap; AOwner: TJSObject = nil);
    destructor Destroy; override;
    function Count: Integer;
    property IndexPropertyCount: Integer read FIndexPropertyCount;
    function Find(const AName: UnicodeString): TJSProperty;
    function FindById(ANameId: Integer): TJSProperty;
    function IndexOfById(ANameId: Integer;
      const AName: UnicodeString): Integer;
    function Has(const AName: UnicodeString): Boolean;
    function PropAt(AIndex: Integer): TJSProperty;
    procedure Put(AProperty: TJSProperty);
    procedure Delete(const AName: UnicodeString);
    procedure Clear;
  end;

  TJSObject = class(TJSValue)
  private
    FHeap: TJSHeap;
    FPrototype: TJSObject;
    FClassName: UnicodeString;
    FProperties: TJSPropertyMap;
    FExtensible: Boolean;
  protected
    FObjFlags: Byte;
    FShapeVersion: Cardinal;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AClassName: UnicodeString);
    destructor Destroy; override;
    property Flags: Byte read FObjFlags;
    property ShapeVersion: Cardinal read FShapeVersion;
    function GetShapeEpoch: Cardinal; inline;
    property ShapeEpoch: Cardinal read GetShapeEpoch;
    procedure BumpShapeVersion; inline;
    function GetOwnPropertyIndexById(ANameId: Integer;
      const AName: UnicodeString): Integer;
    function OwnPropertyAt(AIndex: Integer): TJSProperty;
    function FindDataPropertyById(ANameId: Integer;
      const AName: UnicodeString): TJSProperty;
    function FindOwnPropertyById(ANameId: Integer): TJSProperty;
    function GetOwnProperty(const AName: UnicodeString): TJSProperty; virtual;
    // Прямой доступ к собственной property map без virtual dispatch/proxy
    // traps: нужен для private-элементов на Proxy-объектах.
    // EN: Direct access to the own property map without virtual dispatch/proxy
    // traps: needed for private elements on Proxy objects.
    function GetOwnPropertyDirect(const AName: UnicodeString): TJSProperty;
    function DefineDataPropertyDirect(const AName: UnicodeString;
      AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
    function DefineAccessorPropertyDirect(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
    function VisiblePrototype: TJSObject; virtual;
    function GetPrototypeForTraversal: TJSObject; virtual;
    function IsProxyObject: Boolean; virtual;
    // Проверка realm функции для GetPrototypeFromConstructor. Базовая
    // реализация — no-op; override в jsproxy бросает TypeError для revoked
    // proxy (новый target).
    // EN: Function realm check for GetPrototypeFromConstructor. The base
    // EN: implementation is a no-op; the jsproxy override throws TypeError for
    // EN: a revoked proxy newTarget.
    procedure CheckFunctionRealm; virtual;
    // Realm функции (GetFunctionRealm): для ordinary function — её [[Realm]],
    // bound/proxy делегируют цели; nil для не-функций.
    // EN: Function realm (GetFunctionRealm): ordinary functions return
    // [[Realm]], bound/proxy delegate to target; nil for non-functions.
    function GetFunctionRealm: TJSRealm; virtual;
    // True для host-wrapper-а, который ссылается на AObject и не detached.
    // EN: True for a host wrapper that references AObject and is not detached.
    function MatchesHostObject(AObject: TObject): Boolean; virtual;
    // Host-объект для lazy property resolver и кэша wrapper-ов; nil для
    // обычных объектов и detached host-wrapper-ов.
    // EN: Host object for the lazy property resolver and wrapper cache; nil
    // for ordinary objects and detached host wrappers.
    function GetResolvedHostObject: TObject; virtual;
    function SupportsUnknownPropertyResolution: Boolean; virtual;
    // Разрешено ли переиспользовать inherited IC между разными экземплярами
    // с тем же prototype (после проверки отсутствия собственного свойства).
    // Exotic namespace/host-объекты отключают этот путь.
    // EN: Whether an inherited IC entry may be reused across different
    // instances sharing the same prototype (after checking that the receiver
    // has no own property). Exotic namespace/host objects disable this path.
    function AllowsPrototypePropertyCache: Boolean; virtual;
    // Индексированное свойство host-wrapper-а: создаёт внутренний
    // TJSIndexedPropertyRef (возвращает True) либо сообщает, что имя не
    // является индексированным (False).
    // EN: Indexed property of a host wrapper: creates the internal
    // TJSIndexedPropertyRef (returns True) or reports that the name is not
    // indexed (False).
    function TryGetIndexedPropertyRef(const AName: UnicodeString;
      out ARef: TJSValue): Boolean; virtual;
    function GetIndexedRef(const AIndex: TJSValue): TJSValue; virtual;
    procedure PutIndexedRef(const AIndex, AValue: TJSValue;
      AThrow: Boolean); virtual;
    function IsArrayObject: Boolean; virtual;
    // Annex B [[IsHTMLDDA]] internal slot (host document.all-like object):
    // typeof -> "undefined", ToBoolean -> false, == null/undefined -> true.
    // EN: Annex B [[IsHTMLDDA]] internal slot (host document.all-like object).
    function IsHTMLDDAObject: Boolean; inline;
    procedure MarkIsHTMLDDA;
    // True для Integer-Indexed exotic (typed arrays): цепочка прототипов
    // должна делегировать canonical-index операции самому объекту.
    // EN: True for Integer-Indexed exotics (typed arrays): prototype-chain
    // EN: operations must delegate canonical-index work to the object itself.
    function IsIntegerIndexedObject: Boolean; virtual;
    // True для exotic-объектов (typed arrays), которым нужен собственный
    // частичный [[DefineOwnProperty]] вместо generic-пути stdlib.
    // EN: True for exotic objects (typed arrays) that need their own partial
    // EN: [[DefineOwnProperty]] instead of the stdlib generic path.
    function UsesExoticDefineOwnProperty: Boolean; virtual;
    function DefineDataProperty(const AName: UnicodeString; AValue: TJSValue;
      AWritable, AEnumerable, AConfigurable: Boolean): Boolean; virtual;
    // Частичный [[DefineOwnProperty]]: AHas* показывают, какие поля реально
    // присутствуют в Desc; отсутствующие наследуются от текущего свойства.
    // Нужно для Object.defineProperty/Reflect и forwarding в Proxy-target.
    // EN: Partial [[DefineOwnProperty]]: AHas* flag which fields are present in
    // EN: Desc; absent fields are inherited from the current property. Needed
    // EN: for Object.defineProperty/Reflect and Proxy-target forwarding.
    function DefineDataPropertyEx(const AName: UnicodeString; AValue: TJSValue;
      AHasValue, AWritable, AHasWritable, AEnumerable, AHasEnumerable,
      AConfigurable, AHasConfigurable: Boolean): Boolean; virtual;
    function DefineAccessorProperty(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean; virtual;
    function DefineAccessorPropertyEx(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
      AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean; virtual;
    function Get(const AName: UnicodeString): TJSValue; virtual;
    function GetById(ANameId: Integer; const AName: UnicodeString): TJSValue; virtual;
    function GetWithReceiver(const AName: UnicodeString;
      const AReceiver: TJSValue): TJSValue; virtual;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); virtual;
    procedure PutById(ANameId: Integer; const AName: UnicodeString;
      AValue: TJSValue; AThrow: Boolean); virtual;
    function SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
      const AReceiver: TJSValue; AThrow: Boolean): Boolean; virtual;
    function HasProperty(const AName: UnicodeString): Boolean; virtual;
    function DeleteProperty(const AName: UnicodeString;
      AThrow: Boolean): Boolean; virtual;
    function DefaultValue(AHint: TJSValueKind): TJSValue; virtual;
    procedure PropertyDefined(const AName: UnicodeString;
      const AValue: TJSValue; AIsAccessor: Boolean); virtual;
    procedure TraceChildren(AHeap: TJSHeap); override;
    // Эфемероны WeakMap: вызывается GC в fixpoint-цикле после сильного mark.
    // Помечает value только для записей, чей key уже помечен; возвращает
    // True, если появились новые пометки. Для обычных объектов — no-op.
    // EN: WeakMap ephemerons: called by GC in the post-strong-mark fixpoint loop.
    // Marks a value only when its key is already marked; returns True when new
    // marks were produced. A no-op for ordinary objects.
    function MarkWeakEphemerons(AHeap: TJSHeap): Boolean; virtual;
    // Удаляет записи weak-коллекции с непомеченными ключами. Вызывается GC
    // после mark-фазы; для обычных объектов — no-op.
    // EN: Drops weak-collection entries whose keys were not marked. Called by
    // EN: GC after the mark phase; a no-op for ordinary objects.
    procedure PruneWeakEntries; virtual;
    // Пытается установить [[Prototype]]: false для non-extensible/цикла,
    // true для no-op (тот же prototype). Reflect возвращает это значение,
    // Object.setPrototypeOf превращает false в TypeError.
    // EN: Attempts to set [[Prototype]]: false for non-extensible/cycle,
    // EN: true for a no-op (same prototype). Reflect returns this value;
    // EN: Object.setPrototypeOf turns false into TypeError.
    function TrySetPrototype(APrototype: TJSObject): Boolean; virtual;
    procedure SetPrototype(APrototype: TJSObject); virtual;
    function IsExtensible: Boolean; virtual;
    function PreventExtensions: Boolean; virtual;
    function GetProperties: TJSPropertyMap; virtual;
    // Собирает собственные ключи в порядке OrdinaryOwnPropertyKeys (индексы
    // по возрастанию, строки в порядке создания, затем символы) без чтения
    // дескрипторов. Нужно для EnumerableOwnPropertyNames: proxy не должен
    // вызывать getOwnPropertyDescriptor лишний раз.
    // EN: Collects own keys in OrdinaryOwnPropertyKeys order (indices
    // EN: ascending, strings in creation order, then symbols) without reading
    // EN: descriptors. Needed by EnumerableOwnPropertyNames: a proxy must not
    // EN: invoke getOwnPropertyDescriptor an extra time.
    procedure CollectOwnKeys(AList: TJSStringList); virtual;
    // Длина для array iterator (по умолчанию — Get('length')). Exotic-view
    // может вернуть текущую длину и сигнал out-of-bounds для TypeError.
    // EN: Length for an array iterator (default — Get('length')). An exotic
    // EN: view can return the current length and an out-of-bounds signal.
    function IteratorLength: Int64; virtual;
    function IteratorOutOfBounds: Boolean; virtual;
    property Heap: TJSHeap read FHeap;
    property Prototype: TJSObject read FPrototype write SetPrototype;
    property ClassName: UnicodeString read FClassName;
    property Properties: TJSPropertyMap read GetProperties;
    property Extensible: Boolean read FExtensible write FExtensible;
  end;

  TJSStringObject = class(TJSObject)
  private
    FValue: UnicodeString;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AValue: UnicodeString);
    function DefaultValue(AHint: TJSValueKind): TJSValue; override;
    property Value: UnicodeString read FValue;
  end;

  TJSNumberObject = class(TJSObject)
  private
    FValue: Double;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject; AValue: Double);
    function DefaultValue(AHint: TJSValueKind): TJSValue; override;
    property Value: Double read FValue;
  end;

  // Object(BigInt): обёртка примитива BigInt. Хранит каноническую десятичную
  // строку и при DefaultValue возвращает primitive BigInt.
  // EN: Object(BigInt): primitive BigInt wrapper. Stores the canonical decimal
  // string and returns a primitive BigInt from DefaultValue.
  TJSBigIntObject = class(TJSObject)
  private
    FValue: UnicodeString;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AValue: UnicodeString);
    function DefaultValue(AHint: TJSValueKind): TJSValue; override;
    property Value: UnicodeString read FValue;
  end;

  TJSBooleanObject = class(TJSObject)
  private
    FValue: Boolean;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject; AValue: Boolean);
    function ToBoolean: Boolean; override;
    function DefaultValue(AHint: TJSValueKind): TJSValue; override;
    property Value: Boolean read FValue;
  end;

  // Object(Symbol) / ToObject(Symbol): обёртка примитива Symbol.
  // EN: Object(Symbol) / ToObject(Symbol): primitive Symbol wrapper.
  TJSymbolObject = class(TJSObject)
  private
    FValue: TJSValue;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AValue: TJSValue);
    // Symbol-обёртка должна удерживать Symbol, иначе объект переживёт GC,
    // а значение-символ будет собран.
    // EN: A Symbol wrapper must retain the Symbol, otherwise the object could
    // outlive the collected symbol value.
    procedure TraceChildren(AHeap: TJSHeap); override;
    property Value: TJSValue read FValue;
  end;

  // WeakRef: [[Target]] не является GC-корнем. Цель очищается после mark,
  // если она недостижима по сильным ссылкам.
  // EN: WeakRef: [[Target]] is not a GC root. The target is cleared after mark
  // when it is unreachable through strong references.
  TJSWeakRefObject = class(TJSObject)
  private
    FTarget: TJSValue;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const ATarget: TJSValue);
    function Deref: TJSValue;
    procedure PruneWeakEntries; override;
    property Target: TJSValue read FTarget;
  end;

  // Ячейка FinalizationRegistry: target и unregister token слабые,
  // heldValue сильное, пока ячейка жива.
  // EN: FinalizationRegistry cell: target and unregister token are weak;
  // heldValue is strong while the cell is alive.
  TJSFinalizationEntry = class
  public
    Target: TJSValue;
    HeldValue: TJSValue;
    UnregisterToken: TJSValue;
    constructor Create(const ATarget, AHeldValue, AUnregisterToken: TJSValue);
  end;

  TJSFinalizationEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSFinalizationEntry;
    procedure AddEntry(AEntry: TJSFinalizationEntry);
    procedure RemoveEntry(AEntry: TJSFinalizationEntry);
  end;

  TJSFinalizationRegistryObject = class(TJSObject)
  private
    FCallback: TJSValue;
    FEntries: TJSFinalizationEntryList;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const ACallback: TJSValue);
    destructor Destroy; override;
    procedure Register(const ATarget, AHeldValue,
      AUnregisterToken: TJSValue);
    function Unregister(const AToken: TJSValue): Boolean;
    procedure TraceChildren(AHeap: TJSHeap); override;
    procedure PruneWeakEntries; override;
    property Callback: TJSValue read FCallback;
  end;

  TJSFunctionCode = class(TObject)
  private
    FRefCount: Integer;
  public
    Name: UnicodeString;
    ParamCount: Integer;
    IsStrict: Boolean;
    IsGenerator: Boolean;
    IsAsync: Boolean;
    IsClassConstructor: Boolean;
    // Исходный текст script-функции/класса для Function.prototype.toString
    // (UnicodeString, не TJSValue и не GC-ссылка).
    // EN: Source text of a script function/class for Function.prototype.toString
    // (UnicodeString, not a TJSValue and not a GC reference).
    SourceText: UnicodeString;
    constructor Create;
    destructor Destroy; override;
    procedure AddRef;
    procedure Release;
    procedure Trace(AHeap: TJSHeap); virtual;
  end;

  TJSFunctionCallback = function(const AThis: TJSValue;
    AArgs: TJSValueList; AUserData: Pointer): TJSValue of object;

  TJSHostGetter = function(AObject: TObject): TJSValue of object;
  TJSHostSetter = procedure(AObject: TObject; const AValue: TJSValue) of object;
  TJSHostMethod = function(AObject: TObject; const AThis: TJSValue;
    AArgs: TJSValueList): TJSValue of object;
  TJSHostIndexedGetter = function(AObject: TObject;
    const AIndex: TJSValue): TJSValue of object;
  TJSHostIndexedSetter = procedure(AObject: TObject; const AIndex,
    AValue: TJSValue) of object;

  // Box для lexical `this` производного конструктора: до super() this
  // неинициализирован, после super() значение обновляется для всех стрелок.
  // EN: Box for derived constructor lexical `this`: uninitialized before
  // super(), updated after super() for all arrows.
  TJSThisBox = class(TJSObject)
  public
    Value: TJSValue;
    Uninitialized: Boolean;
    constructor Create(AHeap: TJSHeap; const AValue: TJSValue;
      AUninitialized: Boolean);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSFunction = class(TJSObject)
  private
    FFunctionKind: TJSFunctionKind;
    FProto: TJSFunctionCode;
    FEnv: TJSEnv;
    FStrictMode: Boolean;
    FNative: TJSFunctionCallback;
    FUserData: Pointer;
    FHost: TJSFunctionHost;
    FIsEval: Boolean;
    FIsArrow: Boolean;
    FIsConstructor: Boolean;
    FIsClassConstructor: Boolean;
    FIsMethod: Boolean;
    FDeferPrototypeLookup: Boolean;
    FIsDefaultDerived: Boolean;
    FIsDerivedConstructor: Boolean;
    FFieldInitializer: TJSFunction;
    FArrowThis: TJSValue;
    FArrowThisBox: TJSThisBox;
    FArrowNewTarget: TJSValue;
    FHomeObject: TJSObject;
    FSuperFunc: TJSFunction;
    FBoundTarget: TJSFunction;
    FBoundThis: TJSValue;
    FBoundArgs: TJSValueList;
    FRealm: TJSRealm;
  public
    constructor CreateNative(AHeap: TJSHeap; const AName: UnicodeString;
      ALength: Integer; ACallback: TJSFunctionCallback;
      AUserData: Pointer = nil);
    constructor CreateScript(AHeap: TJSHeap; APrototype: TJSObject;
      AProto: TJSFunctionCode; AEnv: TJSEnv; AStrict: Boolean;
      AIsArrow: Boolean = False; AIsMethod: Boolean = False);
    constructor CreateBound(AHeap: TJSHeap; ATarget: TJSFunction;
      const AThis: TJSValue; AArgs: TJSValueList);
    destructor Destroy; override;
    function Call(const AThis: TJSValue; AArgs: TJSValueList): TJSValue; virtual;
    // Прямой вызов нативного callback-а без переключения realm: вызывающий код
    // уже проверил jfkNative и совпадение realm. EnterNative/LeaveNative
    // удерживают GC от сборки внутри callback-а; EJSThrow без Value получает
    // Error-объект текущего realm. Для не-native функции — EJSInternalError.
    // EN: Direct native callback invocation without switching realms: the
    // caller has already checked jfkNative and realm equality.
    // EnterNative/LeaveNative defer GC inside the callback; an EJSThrow without
    // Value gets an Error object of the current realm. Non-native raises
    // EJSInternalError.
    function CallNativeDirect(const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue;
    // True только для настоящей native-функции с непустым FNative callback;
    // подклассы (IntlBoundFunction/HostFunction/ProxyFunction) переопределяют
    // Call и имеют FNative=nil, поэтому идут обычным виртуальным путём.
    // EN: True only for a real native function with a non-nil FNative callback;
    // subclasses (IntlBoundFunction/HostFunction/ProxyFunction) override Call
    // and have FNative=nil, so they take the regular virtual path.
    function HasDirectNativeCallback: Boolean; inline;
    // Bound-функция делегирует проверку realm своей цели; для остальных видов
    // сохраняется базовая no-op реализация TJSObject.
    // EN: A bound function delegates the realm check to its target; other
    // kinds keep TJSObject's base no-op implementation.
    procedure CheckFunctionRealm; override;
    function GetFunctionRealm: TJSRealm; override;
    function Construct(AArgs: TJSValueList): TJSValue; virtual;
    function ConstructWithNewTarget(AArgs: TJSValueList;
      const ANewTarget: TJSValue): TJSValue; virtual;
    procedure TraceChildren(AHeap: TJSHeap); override;
    property FunctionKind: TJSFunctionKind read FFunctionKind;
    property Proto: TJSFunctionCode read FProto;
    property Env: TJSEnv read FEnv write FEnv;
    property StrictMode: Boolean read FStrictMode;
    property Host: TJSFunctionHost read FHost write FHost;
    property IsEval: Boolean read FIsEval write FIsEval;
    property IsArrow: Boolean read FIsArrow write FIsArrow;
    property IsConstructor: Boolean read FIsConstructor write FIsConstructor;
    property IsClassConstructor: Boolean read FIsClassConstructor
      write FIsClassConstructor;
    property IsMethod: Boolean read FIsMethod write FIsMethod;
    // Встроенный конструктор сам создаёт объект (Promise) и хочет проверить
    // аргументы до Get(newTarget.prototype).
    // EN: A built-in constructor creates the object itself (Promise) and wants
    // EN: to validate arguments before Get(newTarget.prototype).
    property DeferPrototypeLookup: Boolean read FDeferPrototypeLookup
      write FDeferPrototypeLookup;
    property IsDefaultDerived: Boolean read FIsDefaultDerived
      write FIsDefaultDerived;
    property IsDerivedConstructor: Boolean read FIsDerivedConstructor
      write FIsDerivedConstructor;
    property FieldInitializer: TJSFunction read FFieldInitializer
      write FFieldInitializer;
    property ArrowThis: TJSValue read FArrowThis write FArrowThis;
    property ArrowThisBox: TJSThisBox read FArrowThisBox write FArrowThisBox;
    property ArrowNewTarget: TJSValue read FArrowNewTarget
      write FArrowNewTarget;
    property HomeObject: TJSObject read FHomeObject write FHomeObject;
    // Лексический конструктор для super() из стрелки внутри конструктора.
    // EN: Lexical constructor for super() from an arrow inside a constructor.
    property SuperFunc: TJSFunction read FSuperFunc write FSuperFunc;
    // Сырой payload нативного callback; для замыканий, которые должны
    // переживать GC, владелец хранит traced-объект в скрытом свойстве функции.
    // EN: Raw native callback payload; for closures that must survive GC the
    // EN: owner stores a traced object in a hidden function property.
    property UserData: Pointer read FUserData write FUserData;
    property Realm: TJSRealm read FRealm write FRealm;
  end;

  TJSFunctionHost = class
  public
    function CallScriptFunction(AFunction: TJSFunction; const AThis: TJSValue;
      AArgs: TJSValueList): TJSValue; virtual; abstract;
    function ConstructScriptFunction(AFunction: TJSFunction;
      AArgs: TJSValueList): TJSValue; virtual; abstract;
    function ConstructScriptFunctionEx(AFunction: TJSFunction;
      AArgs: TJSValueList; const ANewTarget: TJSValue): TJSValue;
      virtual; abstract;
  end;

  TJSArray = class(TJSObject)
  private
    FLength: Int64;
    FLengthWritable: Boolean;
    FDense: Boolean;
    FElements: TJSValueList;
    procedure MaterializeElements;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const AClassName: UnicodeString = 'Array');
    destructor Destroy; override;
    function Get(const AName: UnicodeString): TJSValue; override;
    function GetIndex(AIndex: Int64): TJSValue; virtual;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); override;
    function SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
      const AReceiver: TJSValue; AThrow: Boolean): Boolean; override;
    procedure PutIndex(AIndex: Int64; AValue: TJSValue;
      AThrow: Boolean); virtual;
    function HasProperty(const AName: UnicodeString): Boolean; override;
    function DeleteProperty(const AName: UnicodeString;
      AThrow: Boolean): Boolean; override;
    function GetOwnProperty(const AName: UnicodeString): TJSProperty; override;
    function GetProperties: TJSPropertyMap; override;
    procedure CollectOwnKeys(AList: TJSStringList); override;
    function DefineDataProperty(const AName: UnicodeString; AValue: TJSValue;
      AWritable, AEnumerable, AConfigurable: Boolean): Boolean; override;
    function DefineDataPropertyEx(const AName: UnicodeString; AValue: TJSValue;
      AHasValue, AWritable, AHasWritable, AEnumerable, AHasEnumerable,
      AConfigurable, AHasConfigurable: Boolean): Boolean; override;
    function DefineAccessorProperty(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
      override;
    function DefineAccessorPropertyEx(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
      AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
      override;
    procedure DisableDenseStorage;
    function CanUseDenseFastPath: Boolean;
    function DensePush(AValue: TJSValue): Int64;
    function DensePop(out AValue: TJSValue): Boolean;
    function DenseShift(out AValue: TJSValue): Boolean;
    function DenseUnshift(AArgs: TJSValueList; out ANewLen: Int64): Boolean;
    function DefineDataPropertyNoMaterialize(const AName: UnicodeString;
      AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
    function TryGetDenseIndex(const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
    function ArraySetLength(const AValue: TJSValue;
      AThrow: Boolean): Boolean;
    function ApplyArrayLength(ANewLen: Int64;
      AThrow: Boolean): Boolean;
    procedure SetLengthValue(const AValue: TJSValue;
      AThrow: Boolean = True); virtual;
    procedure TraceChildren(AHeap: TJSHeap); override;
    function IsArrayObject: Boolean; override;
    property LengthValue: Int64 read FLength;
    property LengthWritable: Boolean read FLengthWritable
      write FLengthWritable;
    property DenseStorage: Boolean read FDense;
  end;

  // Лёгкий результат RegExp.exec: index/input/groups материализуются в
  // property map только при первом внешнем обращении к метаданным.
  // EN: Lightweight RegExp.exec result: index/input/groups materialize into
  // the property map only on first external metadata access.
  TJSRegExpResult = class(TJSArray)
  public
    FMatchIndex: Integer;
    FMatchInput: UnicodeString;
    FMatchGroups: TJSValue;
    FMaterializedMeta: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      AIndex: Integer; const AInput: UnicodeString; AGroups: TJSValue);
    procedure MaterializeMeta;
    function Get(const AName: UnicodeString): TJSValue; override;
    function GetById(ANameId: Integer; const AName: UnicodeString): TJSValue; override;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); override;
    procedure PutById(ANameId: Integer; const AName: UnicodeString;
      AValue: TJSValue; AThrow: Boolean); override;
    function HasProperty(const AName: UnicodeString): Boolean; override;
    function GetOwnProperty(const AName: UnicodeString): TJSProperty; override;
    function GetProperties: TJSPropertyMap; override;
    procedure CollectOwnKeys(AList: TJSStringList); override;
    function DeleteProperty(const AName: UnicodeString;
      AThrow: Boolean): Boolean; override;
    function DefineDataProperty(const AName: UnicodeString; AValue: TJSValue;
      AWritable, AEnumerable, AConfigurable: Boolean): Boolean; override;
    function DefineDataPropertyEx(const AName: UnicodeString; AValue: TJSValue;
      AHasValue, AWritable, AHasWritable, AEnumerable, AHasEnumerable,
      AConfigurable, AHasConfigurable: Boolean): Boolean; override;
    function DefineAccessorProperty(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
      override;
    function DefineAccessorPropertyEx(const AName: UnicodeString;
      AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
      AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
      override;
    function PreventExtensions: Boolean; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSArrayIterationKind = (aikValues, aikKeys, aikEntries);

  // Базовый класс встроенных итераторов Array/String/Map/Set: позволяет VM
  // шагнуть итератор без вызова next(), списка аргументов и временного
  // объекта {value, done}, когда iterator record хранит канонический
  // встроенный next. TJSCollectionIterator (jscollections) наследует этот
  // класс, поэтому jsvm не зависит от jscollections.
  // EN: Base class of built-in Array/String/Map/Set iterators: lets the VM
  // step without calling next(), allocating an arguments list, or creating a
  // temporary {value, done} object when the iterator record holds the canonical
  // built-in next. TJSCollectionIterator (jscollections) derives from it so
  // jsvm does not depend on jscollections.
  TJSBuiltinIterator = class(TJSObject)
  public
    CanonicalNext: TJSValue;
    function IsCanonicalNext(const AMethod: TJSValue): Boolean; inline;
    function TryStepDirect(AHeap: TJSHeap; out ADone: Boolean;
      out AValue: TJSValue): Boolean; virtual; abstract;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSArrayIterator = class(TJSBuiltinIterator)
  public
    Target: TJSValue;
    Index: Int64;
    Done: Boolean;
    IterKind: TJSArrayIterationKind;
    StringCodePoints: Boolean;
    constructor Create(AHeap: TJSHeap; const ATarget: TJSValue;
      AKind: TJSArrayIterationKind = aikValues);
    function TryStepDirect(AHeap: TJSHeap; out ADone: Boolean;
      out AValue: TJSValue): Boolean; override;
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

  TJSStringEntry = class
  public
    Name: UnicodeString;
  end;

  TJSStringBucket = class(TList)
  public
    function FindEntry(const AName: UnicodeString): TJSStringEntry;
  end;

  // TJSStringList — упорядоченный список строковых ключей со владением
  // TJSStringEntry. Для больших списков (Count >= 32) лениво строится
  // хеш-индекс (buckets по FNV-1a), поэтому HasName/проверка дубликатов в
  // Proxy ownKeys идут за O(1) вместо линейного O(N).
  // EN: TJSStringList is an ordered owned string-key list. For large lists
  // (Count >= 32) a lazy FNV-1a hash index (buckets) makes HasName/duplicate
  // checks in Proxy ownKeys O(1) instead of O(N).
  TJSStringList = class(TList)
  private
    FBuckets: TList;
    FHashReady: Boolean;
    procedure BuildHash;
    procedure RehashHash;
    procedure HashAdd(AEntry: TJSStringEntry);
    function BucketForHash(const AName: UnicodeString): TJSStringBucket;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear; override;
    function NameAt(AIndex: Integer): UnicodeString;
    function AddName(const AName: UnicodeString): Integer;
    function HasName(const AName: UnicodeString): Boolean;
  end;

  TJSNameEntry = class
  public
    Name: UnicodeString;
    Id: Integer;
    constructor Create(const AName: UnicodeString; AId: Integer);
  end;

  TJSNameBucket = class(TList)
  public
    function FindEntry(const AName: UnicodeString): TJSNameEntry;
  end;

  // Единая таблица имён heap-а: UnicodeString -> стабильный NameId.
  // Нужна для сравнения bindings по integer и для обратного NameId -> строка.
  // EN: Unified heap name table: UnicodeString -> stable NameId. Needed for integer binding
  // EN: comparison and reverse NameId -> string.
  TJSNameTable = class
  private
    FEntries: TList;
    FBuckets: TList;
    FCount: Integer;
    function BucketFor(const AName: UnicodeString): TJSNameBucket;
    procedure Rehash;
  public
    constructor Create;
    destructor Destroy; override;
    function InternName(const AName: UnicodeString): Integer;
    function FindNameId(const AName: UnicodeString): Integer;
    function NameForId(AId: Integer): UnicodeString;
    function Count: Integer;
  end;

  TJSBinding = class
  public
    Name: UnicodeString;
    NameId: Integer;
    Value: TJSValue;
    Mutable: Boolean;
    Initialized: Boolean;
    Deletable: Boolean;
    // Неизменяемая привязка имени named function expression: присваивание
    // в non-strict коде молча игнорируется, в strict — TypeError.
    // EN: Immutable named function expression binding: non-strict assignment
    // is silently ignored, strict throws TypeError.
    SloppySilent: Boolean;
    // Import binding — неизменяемый alias на binding экспортёра. AliasEnv
    // держит окружение цели для GC; само значение читается из Target.
    // EN: Import binding is an immutable alias of the exporter binding.
    // AliasEnv keeps the target environment alive for GC.
    AliasBinding: TJSBinding;
    AliasEnv: TJSEnv;
    function Deref: TJSBinding;
    constructor Create(const AName: UnicodeString; ANameId: Integer;
      AValue: TJSValue; AMutable, AInitialized, ADeletable: Boolean);
  end;

  TJSBindingList = class(TList)
  private
    FIndex: TList;
    function IndexLowerBound(AId: Integer): Integer;
    procedure BuildIndex;
    procedure InsertIndex(ABinding: TJSBinding);
  public
    constructor Create;
    destructor Destroy; override;
    function BindingAt(AIndex: Integer): TJSBinding;
    function Find(const AName: UnicodeString): TJSBinding;
    function FindById(AId: Integer): TJSBinding;
    procedure AddBinding(ABinding: TJSBinding);
    procedure RemoveBinding(ABinding: TJSBinding);
  end;

  TJSEnv = class
  private
    FHeap: TJSHeap;
    FOuter: TJSEnv;
    FKind: TJSEnvKind;
    FBindings: TJSBindingList;
    FObject: TJSObject;
    FMark: Boolean;
    // Увеличивается при add/delete binding-а; инвалидирует кэш Reference.
    // EN: Incremented on binding add/delete; invalidates Reference cache.
    FVersion: Integer;
    // Монотонный per-heap идентификатор окружения для защиты кэшей от ABA
    // при переиспользовании адреса освобождённого TJSEnv.
    // EN: Monotonic per-heap environment id protecting caches from ABA reuse.
    FEnvId: Int64;
    FRealm: TJSRealm;
  public
    constructor CreateDeclarative(AHeap: TJSHeap; AOuter: TJSEnv);
    constructor CreateObjectEnv(AHeap: TJSHeap; AObject: TJSObject;
      AOuter: TJSEnv);
    constructor CreateGlobal(AHeap: TJSHeap; AGlobal: TJSObject);
    destructor Destroy; override;
    function HasOwnBinding(const AName: UnicodeString): Boolean;
    function HasOwnBindingId(AId: Integer): Boolean;
    // Только declarative-часть global env (global lexical bindings), без
    // object-части (свойств глобального объекта).
    // EN: Declarative part of global env only (global lexical bindings),
    // excluding the object part (global object properties).
    function HasOwnLexicalBinding(const AName: UnicodeString): Boolean;
    function HasOwnLexicalBindingId(AId: Integer): Boolean;
    function BindingCount: Integer;
    function BindingAt(AIndex: Integer): TJSBinding;
    function ResolveBinding(const AName: UnicodeString): TJSEnv;
    function ResolveBindingId(AId: Integer): TJSEnv;
    function ResolveBindingEx(AId: Integer; out ABinding: TJSBinding): TJSEnv;
    // Ближайшее глобальное окружение в цепочке Outer (включая Self) либо nil.
    // Нужно TJSNameReference, чтобы после lazy-разрешения обновить ссылку.
    // EN: Nearest global environment in the Outer chain (including Self) or nil.
    // EN: Used by TJSNameReference to update the reference after lazy resolution.
    function FindGlobalEnv: TJSEnv;
    function GetBindingValue(const AName: UnicodeString;
      AStrict: Boolean): TJSValue;
    function GetBindingValueId(AId: Integer; AStrict: Boolean): TJSValue;
    function GetResolvedBindingValue(const AName: UnicodeString;
      AStrict: Boolean): TJSValue;
    function GetResolvedBindingValueId(AId: Integer;
      AStrict: Boolean): TJSValue;
    procedure SetResolvedBinding(const AName: UnicodeString; AValue: TJSValue;
      AStrict: Boolean);
    procedure SetResolvedBindingId(AId: Integer; AValue: TJSValue;
      AStrict: Boolean);
    procedure SetMutableBinding(const AName: UnicodeString; AValue: TJSValue;
      AStrict: Boolean);
    procedure SetMutableBindingId(AId: Integer; AValue: TJSValue;
      AStrict: Boolean);
    function DeleteBinding(const AName: UnicodeString): Boolean;
    function DeleteBindingId(AId: Integer): Boolean;
    function ObjectHasBinding(const AName: UnicodeString): Boolean;
    function CreateMutableBinding(const AName: UnicodeString;
      ADeletable: Boolean): TJSBinding;
    function CreateMutableBindingId(AId: Integer;
      ADeletable: Boolean): TJSBinding;
    procedure InitializeBinding(const AName: UnicodeString;
      AValue: TJSValue);
    procedure InitializeBindingId(AId: Integer; AValue: TJSValue);
    procedure Trace(AHeap: TJSHeap);
    property Heap: TJSHeap read FHeap;
    property Outer: TJSEnv read FOuter;
    property Kind: TJSEnvKind read FKind;
    property BindingObject: TJSObject read FObject;
    property Version: Integer read FVersion;
    property EnvId: Int64 read FEnvId;
    property Realm: TJSRealm read FRealm write FRealm;
  end;

  TJSEnvList = class(TList)
  public
    function EnvAt(AIndex: Integer): TJSEnv;
    procedure SetEnvAt(AIndex: Integer; AEnv: TJSEnv);
    procedure AddEnv(AEnv: TJSEnv);
  end;

  TJSProtection = class
  public
    Token: Int64;
    Value: TJSValue;
  end;

  TJSProtectedList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSProtection;
    procedure AddEntry(AEntry: TJSProtection);
    function Find(Token: Int64): TJSProtection;
    procedure RemoveEntry(AEntry: TJSProtection);
  end;

  // Микрозадача (Promise reaction / queueMicrotask). Значения задачи —
  // GC-корни; выполняет их движок в конце Evaluate/после deferred-callback.
  // EN: Microtask (Promise reaction / queueMicrotask). Task values are GC
  // EN: roots; the engine runs them at the end of Evaluate / after a deferred callback.
  TJSJob = class
  public
    Callback: TJSValue;
    ThisValue: TJSValue;
    Args: TJSValueList;
    constructor Create(const ACallback, AThis: TJSValue;
      AArgs: TJSValueList);
    destructor Destroy; override;
  end;

  TJSJobList = class(TList)
  public
    function JobAt(AIndex: Integer): TJSJob;
    procedure AddJob(AJob: TJSJob);
    function TakeFirst: TJSJob;
  end;

  // Отложенный cleanup callback FinalizationRegistry. Callback и HeldValue
  // являются GC-корнями до выполнения; очередь опустошается на idle-границе.
  // EN: Deferred FinalizationRegistry cleanup callback. Callback and HeldValue
  // are GC roots until execution; the queue is drained at an idle boundary.
  TJSFinalizationJob = class
  public
    Callback: TJSValue;
    HeldValue: TJSValue;
    constructor Create(const ACallback, AHeldValue: TJSValue);
  end;

  TJSFinalizationJobList = class(TList)
  public
    function JobAt(AIndex: Integer): TJSFinalizationJob;
    procedure AddJob(AJob: TJSFinalizationJob);
    function TakeFirst: TJSFinalizationJob;
  end;

  // Per-heap реестр Symbol.for: description -> Symbol. Реестр является
  // GC-корнем, но не использует глобального состояния.
  // EN: Per-heap Symbol.for registry: description -> Symbol. The registry is a
  // EN: GC root but uses no global state.
  TJSGlobalSymbolEntry = class
  public
    Name: UnicodeString;
    Value: TJSValue;
    constructor Create(const AName: UnicodeString; const AValue: TJSValue);
  end;

  TJSGlobalSymbolList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSGlobalSymbolEntry;
    function Find(const AName: UnicodeString): TJSValue;
    procedure AddEntry(AEntry: TJSGlobalSymbolEntry);
  end;

  // Слабая запись кэша host-wrapper-ов: ключ — Pascal-объект, значение —
  // TJSObject без GC-корня (GC удаляет запись до sweep непомеченного wrapper-а).
  // EN: Weak host-wrapper cache entry: Pascal object key, non-rooted wrapper
  // value (GC removes entries before sweeping an unmarked wrapper).
  TJSWeakHostEntry = class
  public
    HostObject: TObject;
    Wrapper: TJSObject;
    constructor Create(AHostObject: TObject; AWrapper: TJSObject);
  end;

  TJSWeakHostEntryList = class(TList)
  public
    function EntryAt(AIndex: Integer): TJSWeakHostEntry;
    function FindWrapper(AObject: TObject): TJSObject;
    procedure Register(AObject: TObject; AWrapper: TJSObject);
    procedure Unregister(AWrapper: TJSObject);
    procedure PruneUnmarked;
  end;

  // TJSRealm — отдельное ECMAScript-пространство (realm): собственный global,
  // global env и полный набор встроенных прототипов/конструкторов. Realm
  // принадлежит heap-у, живёт до уничтожения движка и трассируется GC как
  // сильный корень. Текущий realm выполнения хранится в TJSHeap.CurrentRealm;
  // свойства TJSHeap.XxxPrototype являются алиасами CurrentRealm.
  // EN: TJSRealm — an ECMAScript realm: own global, global env and a complete
  // intrinsic set. Owned by the heap, kept alive until engine destruction and
  // traced as a strong GC root. Current execution realm lives in
  // TJSHeap.CurrentRealm; TJSHeap.XxxPrototype properties alias CurrentRealm.
  TJSRealm = class
  public
    Heap: TJSHeap;
    Global: TJSObject;
    GlobalEnv: TJSEnv;
    // Указатели на per-realm сервисы движка (jsengine) и TJSAsyncHost
    // (jspromise): jscore не зависит от этих юнитов.
    // EN: Pointers to per-realm engine services (jsengine) and TJSAsyncHost
    // (jspromise): jscore does not depend on those units.
    Services: TObject;
    AsyncHost: TObject;
    EvalFunction: TJSFunction;
    ObjectCtor: TJSFunction;
    ObjectPrototype: TJSObject;
    FunctionCtor: TJSFunction;
    FunctionPrototype: TJSObject;
    ArrayCtor: TJSFunction;
    ArrayPrototype: TJSObject;
    ArrayIteratorFunction: TJSValue;
    StringCtor: TJSFunction;
    StringPrototype: TJSObject;
    ArrayIteratorPrototype: TJSObject;
    StringIteratorPrototype: TJSObject;
    MapIteratorPrototype: TJSObject;
    SetIteratorPrototype: TJSObject;
    ArrayIteratorNextFunction: TJSFunction;
    StringIteratorNextFunction: TJSFunction;
    MapIteratorNextFunction: TJSFunction;
    SetIteratorNextFunction: TJSFunction;
    RegExpStringIteratorPrototype: TJSObject;
    IteratorPrototype: TJSObject;
    IteratorHelperPrototype: TJSObject;
    WrapForValidIteratorPrototype: TJSObject;
    IteratorCtor: TJSFunction;
    AsyncIteratorPrototype: TJSObject;
    AsyncIteratorHelperPrototype: TJSObject;
    AsyncIteratorCtor: TJSFunction;
    NumberPrototype: TJSObject;
    BigIntPrototype: TJSObject;
    BooleanPrototype: TJSObject;
    RegExpPrototype: TJSObject;
    RegExpCtor: TJSFunction;
    DatePrototype: TJSObject;
    ArrayBufferPrototype: TJSObject;
    SharedArrayBufferPrototype: TJSObject;
    DataViewPrototype: TJSObject;
    TypedArrayPrototype: TJSObject;
    TypedArrayCtor: TJSFunction;
    TypedArrayPrototypes: TJSValueList;
    TypedArrayConstructors: TJSValueList;
    WeakRefPrototype: TJSObject;
    FinalizationRegistryPrototype: TJSObject;
    SymbolCtor: TJSFunction;
    SymbolPrototype: TJSObject;
    MapPrototype: TJSObject;
    SetPrototype: TJSObject;
    WeakMapPrototype: TJSObject;
    WeakSetPrototype: TJSObject;
    PromisePrototype: TJSObject;
    PromiseCtor: TJSFunction;
    DisposableStackPrototype: TJSObject;
    AsyncDisposableStackPrototype: TJSObject;
    GeneratorPrototype: TJSObject;
    GeneratorFunctionPrototype: TJSObject;
    GeneratorFunction: TJSFunction;
    AsyncFunctionPrototype: TJSObject;
    AsyncFunction: TJSFunction;
    AsyncFromSyncIteratorPrototype: TJSObject;
    AsyncGeneratorPrototype: TJSObject;
    AsyncGeneratorFunctionPrototype: TJSObject;
    AsyncGeneratorFunction: TJSFunction;
    ThrowTypeError: TJSFunction;
    // Getter-функции legacy caller/arguments для non-strict script-функций;
    // создаются лениво один раз на realm.
    // EN: Legacy caller/arguments getters for non-strict script functions;
    // created lazily once per realm.
    LegacyCallerGetter: TJSFunction;
    LegacyArgumentsGetter: TJSFunction;
    ErrorPrototype: TJSObject;
    EvalErrorPrototype: TJSObject;
    RangeErrorPrototype: TJSObject;
    ReferenceErrorPrototype: TJSObject;
    SyntaxErrorPrototype: TJSObject;
    TypeErrorPrototype: TJSObject;
    URIErrorPrototype: TJSObject;
    AggregateErrorPrototype: TJSObject;
    SuppressedErrorPrototype: TJSObject;
    ErrorCtor: TJSFunction;
    EvalErrorCtor: TJSFunction;
    RangeErrorCtor: TJSFunction;
    ReferenceErrorCtor: TJSFunction;
    SyntaxErrorCtor: TJSFunction;
    TypeErrorCtor: TJSFunction;
    URIErrorCtor: TJSFunction;
    AggregateErrorCtor: TJSFunction;
    SuppressedErrorCtor: TJSFunction;
    IntlPrototypes: TJSValueList;
    LegacyInput: TJSValue;
    LegacyLastMatch: TJSValue;
    LegacyLeftContext: TJSValue;
    LegacyRightContext: TJSValue;
    LegacyLastParen: TJSValue;
    LegacyParens: array[1..9] of TJSValue;
    constructor Create(AHeap: TJSHeap);
    destructor Destroy; override;
  end;

  TJSRealmList = class(TList)
  public
    function RealmAt(AIndex: Integer): TJSRealm; inline;
    procedure AddRealm(ARealm: TJSRealm); inline;
  end;

  TJSHeap = class
  private
    FValues: TJSValueList;
    FEnvs: TJSEnvList;
    FNames: TJSNameTable;
    FFreeValues: TJSValueList;
    FQuarantine: TJSValueList;
    FKeptValues: TJSValueList;
    FDebugLifetime: Boolean;
    FProtected: TJSProtectedList;
    FMarkValues: TJSValueList;
    FMarkEnvs: TJSEnvList;
    FWeakContainers: TJSObjectList;
    FUndefined: TJSValue;
    FNull: TJSValue;
    FTrue: TJSValue;
    FFalse: TJSValue;
    // Per-heap кэш малых целых [-128..1024] и односимвольных ASCII-строк
    // (включая пустую строку). Объекты принадлежат heap-у, являются
    // фиксированными GC-корнями (никогда не попадают в Sweep) и
    // освобождаются один раз через FValues в TJSHeap.Destroy.
    // EN: Per-heap cache of small integers [-128..1024] and single-character
    // ASCII strings (plus the empty string). Objects belong to the heap and
    // are fixed GC roots (never swept); freed once via FValues in Destroy.
    FSmallInts: array[-128..1024] of TJSValue;
    FEmptyString: TJSValue;
    FAsciiChars: array[0..127] of TJSValue;
    FPrimaryRealm: TJSRealm;
    FCurrentRealm: TJSRealm;
    FRealms: TJSRealmList;
    FNextProtectToken: Int64;
    FNextPrivateId: Int64;
    FNextSymbolId: Int64;
    FNextEnvId: Int64;
    FNextShapeVersion: Cardinal;
    FShapeEpoch: Cardinal;
    FSymbolIterator: TJSValue;
    FSymbolAsyncIterator: TJSValue;
    FSymbolToPrimitive: TJSValue;
    FSymbolToStringTag: TJSValue;
    FSymbolHasInstance: TJSValue;
    FSymbolMatch: TJSValue;
    FSymbolMatchAll: TJSValue;
    FSymbolReplace: TJSValue;
    FSymbolSearch: TJSValue;
    FSymbolSplit: TJSValue;
    FSymbolSpecies: TJSValue;
    FSymbolIsConcatSpreadable: TJSValue;
    FSymbolUnscopables: TJSValue;
    FSymbolDispose: TJSValue;
    FSymbolAsyncDispose: TJSValue;
    FSymbolPrototype: TJSObject;
    FGlobalSymbols: TJSGlobalSymbolList;
    FMicrotasks: TJSJobList;
    FFinalizationJobs: TJSFinalizationJobList;
    FNativeConstructing: Boolean;
    FNativeNewTarget: TJSValue;
    FAllocSinceGC: Int64;
    FGCThreshold: Integer;
    FGCMinThreshold: Integer;
    FCollections: Int64;
    FLastCollected: Int64;
    FNativeDepth: Integer;
    FCollecting: Boolean;
    FGCRequested: Boolean;
    FAutoGC: Boolean;
    FOnMarkRoots: TJSGCMarkRootsEvent;
    FOnResolveUnknownIdentifier: TJSUnknownIdentifierCallback;
    FResolvingUnknownIdentifier: Boolean;
    FOnResolveUnknownProperty: TJSUnknownPropertyCallback;
    FResolvingUnknownProperty: Boolean;
    FHostWrappers: TJSWeakHostEntryList;
    FMemoryLimit: Int64;
    FUsedMemory: Int64;
    FPeakMemory: Int64;
    FRegExpStackLimit: Int64;
    FRegExpStepLimit: Int64;
    FRegExpCache: TObject;
    function GetObjectPrototype: TJSObject;
    procedure SetObjectPrototype(AValue: TJSObject);
    function GetFunctionPrototype: TJSObject;
    procedure SetFunctionPrototype(AValue: TJSObject);
    function GetArrayPrototype: TJSObject;
    procedure SetArrayPrototype(AValue: TJSObject);
    function GetStringPrototype: TJSObject;
    procedure SetStringPrototype(AValue: TJSObject);
    function GetArrayIteratorPrototype: TJSObject;
    procedure SetArrayIteratorPrototype(AValue: TJSObject);
    function GetStringIteratorPrototype: TJSObject;
    procedure SetStringIteratorPrototype(AValue: TJSObject);
    function GetMapIteratorPrototype: TJSObject;
    procedure SetMapIteratorPrototype(AValue: TJSObject);
    function GetSetIteratorPrototype: TJSObject;
    procedure SetSetIteratorPrototype(AValue: TJSObject);
    function GetRegExpStringIteratorPrototype: TJSObject;
    procedure SetRegExpStringIteratorPrototype(AValue: TJSObject);
    function GetIteratorPrototype: TJSObject;
    procedure SetIteratorPrototypeValue(AValue: TJSObject);
    function GetNumberPrototype: TJSObject;
    procedure SetNumberPrototype(AValue: TJSObject);
    function GetBigIntPrototype: TJSObject;
    procedure SetBigIntPrototype(AValue: TJSObject);
    function GetBooleanPrototype: TJSObject;
    procedure SetBooleanPrototype(AValue: TJSObject);
    function GetRegExpPrototype: TJSObject;
    procedure SetRegExpPrototype(AValue: TJSObject);
    function GetArrayBufferPrototype: TJSObject;
    procedure SetArrayBufferPrototype(AValue: TJSObject);
    function GetDataViewPrototype: TJSObject;
    procedure SetDataViewPrototype(AValue: TJSObject);
    function GetTypedArrayPrototype: TJSObject;
    procedure SetTypedArrayPrototype(AValue: TJSObject);
    function GetWeakRefPrototype: TJSObject;
    procedure SetWeakRefPrototype(AValue: TJSObject);
    function GetFinalizationRegistryPrototype: TJSObject;
    procedure SetFinalizationRegistryPrototype(AValue: TJSObject);
    function GetSymbolPrototype: TJSObject;
    procedure SetSymbolPrototype(AValue: TJSObject);
    function GetGlobal: TJSObject;
    procedure SetGlobal(AValue: TJSObject);
    function GetArrayIteratorFunction: TJSValue;
    procedure SetArrayIteratorFunction(AValue: TJSValue);
    function GetTypedArrayPrototypes: TJSValueList;
    procedure SetMemoryLimit(AValue: Int64);
    procedure SetRegExpStackLimit(AValue: Int64);
    procedure SetRegExpStepLimit(AValue: Int64);
    function EstimateValueMemory(AValue: TJSValue): Int64;
    function EstimateEnvMemory(AEnv: TJSEnv): Int64;
    procedure MarkRealmRoots(ARealm: TJSRealm);
    procedure MarkFixedRoots;
    procedure ProcessMarkWork;
    function Sweep: Int64;
    procedure SetGCThreshold(AValue: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    function CreateRealm: TJSRealm;
    procedure AddRealm(ARealm: TJSRealm);
    function GetFunctionRealm(AValue: TJSValue): TJSRealm;
    function GetEnvRealm(AEnv: TJSEnv): TJSRealm;
    function FindEquivalentIntrinsic(AFromRealm, AToRealm: TJSRealm;
      APrototype: TJSObject): TJSObject;
    property PrimaryRealm: TJSRealm read FPrimaryRealm;
    property CurrentRealm: TJSRealm read FCurrentRealm write FCurrentRealm;
    property Realms: TJSRealmList read FRealms;
    function NewPrivateId: Int64;
    procedure Register(AValue: TJSValue);
    procedure RegisterEnv(AEnv: TJSEnv);
    procedure NoteAllocation;
    procedure EnterNative;
    procedure LeaveNative;
    function NewBoolean(AValue: Boolean): TJSValue;
    function NewNumber(const AValue: Double): TJSValue;
    function NewBigInt(const AValue: UnicodeString): TJSValue;
    function NewString(const AValue: UnicodeString): TJSValue;
    function NewSymbol(const ADescription: UnicodeString;
      AHasDescription: Boolean = True): TJSValue;
    function SymbolByKey(const AKey: UnicodeString): TJSValue;
    function SymbolFor(const ADescription: UnicodeString): TJSValue;
    // CanBeHeldWeakly: object или незарегистрированный symbol. Symbol.for
    // живёт в глобальном реестре и не может быть weak-ключом.
    // EN: CanBeHeldWeakly: an object or a non-registered symbol. Symbol.for
    // lives in the global registry and cannot be a weak key.
    function CanBeHeldWeakly(const AValue: TJSValue): Boolean;
    function GlobalSymbolName(const AValue: TJSValue): UnicodeString;
    procedure EnqueueMicrotask(const ACallback, AThis: TJSValue;
      AArgs: TJSValueList);
    function HasMicrotasks: Boolean;
    function TakeMicrotask: TJSJob;
    procedure EnqueueFinalizationJob(const ACallback,
      AHeldValue: TJSValue);
    function HasFinalizationJobs: Boolean;
    function TakeFinalizationJob: TJSFinalizationJob;
    function NewWeakRef(APrototype: TJSObject;
      const ATarget: TJSValue): TJSWeakRefObject;
    function NewFinalizationRegistry(APrototype: TJSObject;
      const ACallback: TJSValue): TJSFinalizationRegistryObject;
    function NewObject(APrototype: TJSObject): TJSObject;
    function NewObjectWithClass(APrototype: TJSObject;
      const AClassName: UnicodeString): TJSObject;
    function NewStringObject(const AValue: UnicodeString): TJSStringObject;
    function NewNumberObject(const AValue: Double): TJSNumberObject;
    function NewBigIntObject(const AValue: UnicodeString): TJSBigIntObject;
    function NewBooleanObject(const AValue: Boolean): TJSBooleanObject;
    function NewSymbolObject(const AValue: TJSValue): TJSymbolObject;
    function NewArray(APrototype: TJSObject): TJSArray;
    function NewArrayIterator(const ATarget: TJSValue): TJSObject;
    procedure EnsureArrayIteratorPrototypes;
    function NewArrayIteratorEx(const ATarget: TJSValue;
      AKind: TJSArrayIterationKind;
      AStringCodePoints: Boolean = False): TJSObject;
    function NewStringIterator(const ATarget: TJSValue): TJSObject;
    function ArrayIteratorMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function StringIteratorMethod(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayIteratorNext(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function ArrayIteratorSelf(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function NewNativeFunction(const AName: UnicodeString; ALength: Integer;
      ACallback: TJSFunctionCallback; AUserData: Pointer = nil): TJSFunction;
    // Host-примитив Test262 `$262.IsHTMLDDA`: вызываемая native-функция с
    // internal slot [[IsHTMLDDA]]; при вызове без аргументов или с первым
    // аргументом "" возвращает null (Test262 INTERPRETING.md).
    // EN: Test262 `$262.IsHTMLDDA` host primitive: callable native function
    // with [[IsHTMLDDA]] slot; returns null for no args or first arg "".
    function NewIsHTMLDDAFunction: TJSFunction;
    function IsHTMLDDACallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function RestrictedFunctionThrower(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    // GetPrototypeFromConstructor: берёт prototype у newTarget, если он
    // объект, иначе вызывает CheckFunctionRealm (валидация revoked proxy
    // newTarget) и возвращает AFallback.
    // EN: GetPrototypeFromConstructor: takes newTarget's prototype when it is
    // an object; otherwise invokes CheckFunctionRealm (validates a revoked
    // proxy newTarget) and returns AFallback.
    function GetPrototypeFromConstructor(ANewTarget: TJSValue;
      AFallback: TJSObject): TJSObject;
    // Создаёт JS-объект ошибки текущего realm по сообщению "TypeError: ..."
    // (нужен нижним модулям при прямых native-вызовах).
    // EN: Creates a JS error object of the current realm from a
    // "TypeError: ..." message (needed by lower modules in direct native calls).
    function MakeErrorValue(const AMessage: AnsiString): TJSValue;

    procedure MarkValue(AValue: TJSValue);
    procedure MarkEnv(AEnv: TJSEnv);
    // Регистрирует live WeakMap/WeakSet в списке ephemeron-fixpoint текущей
    // mark-фазы. Вызывается из TJSCollectionObject.TraceChildren.
    // EN: Registers a live WeakMap/WeakSet in this mark phase's ephemeron
    // fixpoint list. Called from TJSCollectionObject.TraceChildren.
    procedure RegisterWeakContainer(AObject: TJSObject);
    // KeepDuringJob для WeakRef.deref: значения доживают до конца текущей
    // idle-границы даже без других сильных ссылок.
    // EN: KeepDuringJob for WeakRef.deref: values survive until the current
    // idle boundary even without other strong references.
    procedure KeepValue(AValue: TJSValue);
    procedure ClearKeptValues;
    function Protect(AValue: TJSValue): Int64;
    procedure Unprotect(AToken: Int64);
    function ProtectedCount: Integer;
    procedure NoteMemory(ADelta: Int64);
    property MemoryLimit: Int64 read FMemoryLimit write SetMemoryLimit;
    property RegExpStackLimit: Int64 read FRegExpStackLimit write SetRegExpStackLimit;
    property RegExpStepLimit: Int64 read FRegExpStepLimit write SetRegExpStepLimit;
    // Per-heap кэш скомпилированных таблиц RegExp (владелец — jsregex):
    // освобождается при Destroy heap, без глобального состояния.
    // EN: Per-heap cache of compiled RegExp tables (owned by jsregex):
    // freed in heap Destroy, no global state.
    property RegExpCache: TObject read FRegExpCache write FRegExpCache;
    property MemoryUsed: Int64 read FUsedMemory;
    property PeakMemory: Int64 read FPeakMemory;
    function CollectGarbage: Int64;
    // Запрашивает сборку на следующей безопасной точке VM; нужно для
    // host-хука `$262.gc`, вызванного из нативного callback-а, где GC запрещён.
    // EN: Requests collection at the next VM safe point; used by the `$262.gc`
    // EN: host hook called from a native callback where GC is forbidden.
    procedure RequestGC;
    function LiveValueCount: Integer;
    function LiveEnvCount: Integer;
    // Безопасный O(N)-скан живых значений на host-wrapper для AObject.
    // EN: Safe O(N) scan of live values for a host wrapper of AObject.
    function HasLiveHostWrapper(AObject: TObject): Boolean;
    function FindHostWrapper(AObject: TObject): TJSObject;
    procedure RegisterHostWrapper(AObject: TObject; AWrapper: TJSObject);
    procedure UnregisterHostWrapper(AWrapper: TJSObject);
    function CollectionCount: Int64;
    function LastCollectedCount: Int64;
    property AutoGC: Boolean read FAutoGC write FAutoGC;
    property DebugValueLifetime: Boolean read FDebugLifetime
      write FDebugLifetime;
    property NativeDepth: Integer read FNativeDepth;
    property NativeConstructing: Boolean read FNativeConstructing
      write FNativeConstructing;
    property NativeNewTarget: TJSValue read FNativeNewTarget
      write FNativeNewTarget;
    property GCThreshold: Integer read FGCThreshold write SetGCThreshold;
    property GCRequested: Boolean read FGCRequested;
    property Collecting: Boolean read FCollecting;
    property OnMarkRoots: TJSGCMarkRootsEvent read FOnMarkRoots write FOnMarkRoots;
    // Callback ленивого разрешения неизвестных имён; вызывается только из
    // GetBindingValueId/VM-чтения неразрешённого идентификатора. При успехе
    // значение материализуется в глобальном объекте.
    // EN: Lazy unknown-name resolution callback; called only from
    // GetBindingValueId/VM unresolved-identifier reads. On success the value is
    // materialized on the global object.
    property OnResolveUnknownIdentifier: TJSUnknownIdentifierCallback
      read FOnResolveUnknownIdentifier write FOnResolveUnknownIdentifier;
    // Callback ленивого разрешения отсутствующего свойства на host-wrapper-е.
    // EN: Lazy resolver for a missing property on a host wrapper.
    property OnResolveUnknownProperty: TJSUnknownPropertyCallback
      read FOnResolveUnknownProperty write FOnResolveUnknownProperty;
    // Разрешает неизвестное имя: вызывает callback (если назначен и нет
    // рекурсивного входа), подставляет FUndefined для nil и материализует
    // значение как собственное свойство глобального объекта. Возвращает False,
    // если имя не найдено/идёт рекурсия; отрицательный результат не кэшируется.
    // EN: Resolves an unknown name: invokes the callback (if assigned and not
    // re-entered), substitutes FUndefined for nil, and materializes the value as
    // an own global property. Returns False when not found or re-entering; a
    // negative result is not cached.
    function TryResolveUnknownIdentifier(const AName: UnicodeString;
      out AValue: TJSValue): Boolean;
    function TryResolveUnknownProperty(AOwner: TJSObject;
      const AName: UnicodeString; out AValue: TJSValue): Boolean;

    function NextShapeVersion: Cardinal;
    procedure BumpShapeEpoch; inline;
    property ShapeEpoch: Cardinal read FShapeEpoch;
    property Names: TJSNameTable read FNames;
    property SymbolIterator: TJSValue read FSymbolIterator;
    property SymbolAsyncIterator: TJSValue read FSymbolAsyncIterator;
    property SymbolToPrimitive: TJSValue read FSymbolToPrimitive;
    property SymbolToStringTag: TJSValue read FSymbolToStringTag;
    property SymbolHasInstance: TJSValue read FSymbolHasInstance;
    property SymbolMatch: TJSValue read FSymbolMatch;
    property SymbolMatchAll: TJSValue read FSymbolMatchAll;
    property SymbolReplace: TJSValue read FSymbolReplace;
    property SymbolSearch: TJSValue read FSymbolSearch;
    property SymbolSplit: TJSValue read FSymbolSplit;
    property SymbolSpecies: TJSValue read FSymbolSpecies;
    property SymbolIsConcatSpreadable: TJSValue read FSymbolIsConcatSpreadable;
    property SymbolUnscopables: TJSValue read FSymbolUnscopables;
    property SymbolDispose: TJSValue read FSymbolDispose;
    property SymbolAsyncDispose: TJSValue read FSymbolAsyncDispose;
    property SymbolPrototype: TJSObject read GetSymbolPrototype
      write SetSymbolPrototype;
    property Undefined: TJSValue read FUndefined;
    property Null: TJSValue read FNull;
    property TrueValue: TJSValue read FTrue;
    property FalseValue: TJSValue read FFalse;
    property Global: TJSObject read GetGlobal write SetGlobal;
    property ObjectPrototype: TJSObject read GetObjectPrototype write SetObjectPrototype;
    property FunctionPrototype: TJSObject read GetFunctionPrototype write SetFunctionPrototype;
    property ArrayPrototype: TJSObject read GetArrayPrototype write SetArrayPrototype;
    property ArrayIteratorFunction: TJSValue read GetArrayIteratorFunction
      write SetArrayIteratorFunction;
    property StringPrototype: TJSObject read GetStringPrototype write SetStringPrototype;
    property ArrayIteratorPrototype: TJSObject
      read GetArrayIteratorPrototype write SetArrayIteratorPrototype;
    property StringIteratorPrototype: TJSObject
      read GetStringIteratorPrototype write SetStringIteratorPrototype;
    property MapIteratorPrototype: TJSObject read GetMapIteratorPrototype
      write SetMapIteratorPrototype;
    property SetIteratorPrototype: TJSObject read GetSetIteratorPrototype
      write SetSetIteratorPrototype;
    property RegExpStringIteratorPrototype: TJSObject
      read GetRegExpStringIteratorPrototype write SetRegExpStringIteratorPrototype;
    property IteratorPrototype: TJSObject read GetIteratorPrototype
      write SetIteratorPrototypeValue;
    property NumberPrototype: TJSObject read GetNumberPrototype write SetNumberPrototype;
    property BigIntPrototype: TJSObject read GetBigIntPrototype write SetBigIntPrototype;
    property BooleanPrototype: TJSObject read GetBooleanPrototype write SetBooleanPrototype;
    property RegExpPrototype: TJSObject read GetRegExpPrototype write SetRegExpPrototype;
    property ArrayBufferPrototype: TJSObject read GetArrayBufferPrototype
      write SetArrayBufferPrototype;
    property DataViewPrototype: TJSObject read GetDataViewPrototype
      write SetDataViewPrototype;
    property TypedArrayPrototype: TJSObject read GetTypedArrayPrototype
      write SetTypedArrayPrototype;
    property TypedArrayPrototypes: TJSValueList read GetTypedArrayPrototypes;
    property WeakRefPrototype: TJSObject read GetWeakRefPrototype
      write SetWeakRefPrototype;
    property FinalizationRegistryPrototype: TJSObject
      read GetFinalizationRegistryPrototype write SetFinalizationRegistryPrototype;
  end;

function JSIsWhitespaceChar(C: WideChar): Boolean;
function JSTrim(const S: UnicodeString): UnicodeString;
function JSNumberToString(const N: Double): UnicodeString;
function JSStringToNumber(const S: UnicodeString): Double;
// ES2016 `**`/Math.pow: FPC Power не совпадает со спецификацией на ±0,
// ±Infinity, NaN и отрицательном основании с дробной степенью.
// EN: ES2016 `**`/Math.pow: FPC Power differs from the spec for ±0,
// EN: ±Infinity, NaN and a negative base with a fractional exponent.
function JSPower(const ABase, AExponent: Double): Double;
function JSArrayIndex(const AName: UnicodeString; out AIndex: Int64): Boolean;
function JSIsSymbolKey(const AName: UnicodeString): Boolean;
function JSHasOwnFunction(const AObject: TJSObject;
  const AName: UnicodeString): Boolean;

implementation

// ES5 WhiteSpace + LineTerminator; используется trim и ToNumber.
// EN: ES5 WhiteSpace + LineTerminator; used by trim and ToNumber.
function JSIsWhitespaceChar(C: WideChar): Boolean;
begin
  Result := (C = #9) or (C = #10) or (C = #11) or (C = #12) or (C = #13) or
    (C = ' ') or (C = #$00A0) or (C = #$1680) or
    ((C >= #$2000) and (C <= #$200A)) or (C = #$2028) or (C = #$2029) or
    (C = #$202F) or (C = #$205F) or (C = #$3000) or (C = #$FEFF);
end;

function JSTrim(const S: UnicodeString): UnicodeString;
var
  L, R: Integer;
begin
  L := 1;
  R := Length(S);
  while (L <= R) and JSIsWhitespaceChar(S[L]) do
    Inc(L);
  while (R >= L) and JSIsWhitespaceChar(S[R]) do
    Dec(R);
  Result := Copy(S, L, R - L + 1);
end;

// ES5 требует фиксированную запись для диапазона 1e-6..1e21; RTL может вернуть
// экспоненциальную форму, поэтому разворачиваем её вручную.
// EN: ES5 requires fixed notation for range 1e-6..1e21; RTL may return exponential form, so we
// EN: expand it manually.
function ExpandExponential(const AText: AnsiString): UnicodeString;
var
  P, EPos, DotPos, ExpVal, I: Integer;
  Mant, Digits, Sign: AnsiString;
  Neg: Boolean;
begin
  EPos := Pos('E', AText);
  if EPos = 0 then
    EPos := Pos('e', AText);
  if EPos = 0 then
    Exit(UnicodeString(AText));
  Mant := Copy(AText, 1, EPos - 1);
  ExpVal := StrToIntDef(Copy(AText, EPos + 1, MaxInt), 0);
  Neg := False;
  if (Mant <> '') and (Mant[1] = '-') then
  begin
    Neg := True;
    Delete(Mant, 1, 1);
  end;
  DotPos := Pos('.', Mant);
  if DotPos > 0 then
    Delete(Mant, DotPos, 1);
  Digits := Mant;
  if Neg then
    Result := '-'
  else
    Result := '';
  if ExpVal >= 0 then
  begin
    if ExpVal + 1 >= Length(Digits) then
    begin
      Result := Result + UnicodeString(Digits);
      for I := 1 to ExpVal + 1 - Length(Digits) do
        Result := Result + '0';
    end
    else
      Result := Result + UnicodeString(Copy(Digits, 1, ExpVal + 1)) + '.' +
        UnicodeString(Copy(Digits, ExpVal + 2, MaxInt));
  end
  else
  begin
    Result := Result + '0.';
    for I := 1 to -ExpVal - 1 do
      Result := Result + '0';
    Result := Result + UnicodeString(Digits);
  end;
end;

// Приводим экспоненту к виду ES5: строчная 'e', обязательный знак и без
// ведущих нулей в показателе.
// EN: Normalize exponent to ES5 form: lowercase 'e', mandatory sign, and no leading zeros in
// EN: exponent.
function JSFormatExponent(const AText: AnsiString): UnicodeString;
var
  EPos, I: Integer;
  S: AnsiString;
begin
  S := AText;
  EPos := Pos('E', S);
  if EPos = 0 then
    EPos := Pos('e', S);
  if EPos = 0 then
    Exit(UnicodeString(S));
  S[EPos] := 'e';
  if (EPos < Length(S)) and (S[EPos + 1] <> '+') and (S[EPos + 1] <> '-') then
  begin
    Insert('+', S, EPos + 1);
    Inc(EPos);
  end;
  for I := EPos + 2 to Length(S) do
    if S[I] = '0' then
      Continue
    else
      Break;
  Result := UnicodeString(S);
end;

// Округление decimal-digits до ADigitsCount значащих цифр; AExp — экспонента
// первой цифры. При переносе 99..9 → 1 и AExp увеличивается.
// EN: Round decimal digits to ADigitsCount significant digits; AExp is exponent of first digit.
// EN: On carry 99..9 -> 1, AExp is incremented.
procedure RoundDecimalDigits(var ADigits: AnsiString; ADigitsCount: Integer;
  var AExp: Integer);
var
  I: Integer;
begin
  if ADigitsCount >= Length(ADigits) then
    Exit;
  if ADigits[ADigitsCount + 1] >= '5' then
  begin
    I := ADigitsCount;
    while (I > 0) and (ADigits[I] = '9') do
    begin
      ADigits[I] := '0';
      Dec(I);
    end;
    if I = 0 then
    begin
      ADigits := '1';
      Inc(AExp);
      Exit;
    end;
    Inc(ADigits[I]);
  end;
  SetLength(ADigits, ADigitsCount);
end;

procedure StripTrailingZeroDigits(var ADigits: AnsiString);
begin
  while (Length(ADigits) > 1) and (ADigits[Length(ADigits)] = '0') do
    SetLength(ADigits, Length(ADigits) - 1);
end;

function DigitsToExponential(const ADigits: AnsiString;
  AExp: Integer): AnsiString;
begin
  if Length(ADigits) = 1 then
    Result := ADigits
  else
    Result := Copy(ADigits, 1, 1) + '.' +
      Copy(ADigits, 2, Length(ADigits) - 1);
  if AExp >= 0 then
    Result := Result + 'e+' + IntToStr(AExp)
  else
    Result := Result + 'e' + IntToStr(AExp);
end;

// RTL печатает subnormal с минимум двумя значащими цифрами. Пробуем более
// короткие округления и берём первую запись, которая round-trip-ится в тот же
// Double (например, 4.9e-324 → 5e-324).
// EN: RTL prints subnormal with at least two significant digits. Try shorter roundings and take
// EN: first representation that round-trips to the same Double (e.g. 4.9e-324 -> 5e-324).
function ShortenSubnormal(const AValue: Double; const AText: AnsiString;
  const AFS: TFormatSettings): AnsiString;
var
  EPos, DotPos, K, ExpVal, CurExp: Integer;
  Digits, Work, Candidate: AnsiString;
  V: Double;
begin
  Result := AText;
  EPos := Pos('E', AText);
  if EPos = 0 then
    EPos := Pos('e', AText);
  if EPos = 0 then
    Exit;
  Digits := Copy(AText, 1, EPos - 1);
  ExpVal := StrToIntDef(Copy(AText, EPos + 1, MaxInt), 0);
  DotPos := Pos('.', Digits);
  if DotPos > 0 then
    Delete(Digits, DotPos, 1);
  if Digits = '' then
    Exit;
  for K := 1 to Length(Digits) do
  begin
    Work := Digits;
    CurExp := ExpVal;
    RoundDecimalDigits(Work, K, CurExp);
    StripTrailingZeroDigits(Work);
    Candidate := DigitsToExponential(Work, CurExp);
    if TryStrToFloat(Candidate, V, AFS) and (V = AValue) then
      Exit(Candidate);
  end;
end;

// Подбираем минимальное число значащих цифр, которое перечитывается в тот же
// Double (round-trip), затем выбираем фиксированную или экспоненциальную форму
// по порогам ES5.
// EN: Pick minimal number of significant digits that round-trips to the same Double, then choose
// EN: fixed or exponential form by ES5 thresholds.
function JSNumberToString(const N: Double): UnicodeString;
var
  FS: TFormatSettings;
  S: AnsiString;
  P, I, ExpVal: Integer;
  V: Double;
  UseExp: Boolean;
begin
  if IsNaN(N) then
    Exit('NaN');
  if IsInfinite(N) then
  begin
    if N > 0 then
      Exit('Infinity')
    else
      Exit('-Infinity');
  end;
  if N = 0 then
    Exit('0');
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  S := '';
  for P := 1 to 17 do
  begin
    S := FloatToStrF(N, ffGeneral, P, 0, FS);
    if TryStrToFloat(S, V, FS) and (V = N) then
      Break;
  end;
  // subnormal: RTL-строка длиннее кратчайшей round-trip записи.
  // EN: subnormal: RTL string is longer than shortest round-trip representation.
  if Abs(N) < 2.2250738585072014e-308 then
  begin
    if N < 0 then
    begin
      S := Copy(S, 2, Length(S));
      S := ShortenSubnormal(Abs(N), S, FS);
      S := '-' + S;
    end
    else
      S := ShortenSubnormal(N, S, FS);
  end;
  I := Pos('E', S);
  if I = 0 then
    I := Pos('e', S);
  if I > 0 then
  begin
    ExpVal := StrToIntDef(Copy(S, I + 1, MaxInt), 0);
    UseExp := (ExpVal >= 21) or (ExpVal <= -7);
  end
  else
    UseExp := (Abs(N) >= 1.0e21) or (Abs(N) < 1.0e-6);
  if UseExp then
  begin
    if (Pos('E', S) = 0) and (Pos('e', S) = 0) then
      S := FloatToStrF(N, ffExponent, 15, 0, FS);
    Result := JSFormatExponent(S);
  end
  else
  begin
    if (Pos('E', S) > 0) or (Pos('e', S) > 0) then
      Result := ExpandExponential(S)
    else
      Result := UnicodeString(S);
  end;
end;

// ToNumber для строк: trim, Infinity, hex-литерал и десятичная запись с точкой.
// Пустая строка даёт 0, некорректный текст — NaN.
// EN: ToNumber for strings: trim, Infinity, hex literal, and decimal notation with dot. Empty
// EN: string gives 0, invalid text gives NaN.
function JSPower(const ABase, AExponent: Double): Double;
var
  YInt: Int64;
  IsOdd, BaseNegZero, BaseNegInf: Boolean;
begin
  if IsNaN(AExponent) then
    Exit(NaN);
  if AExponent = 0 then
    Exit(1);
  if IsNaN(ABase) then
    Exit(NaN);
  BaseNegZero := (ABase = 0) and ((1 / ABase) < 0);
  BaseNegInf := IsInfinite(ABase) and (ABase < 0);
  if IsInfinite(AExponent) then
  begin
    if Abs(ABase) = 1 then
      Exit(NaN);
    if AExponent > 0 then
    begin
      if Abs(ABase) > 1 then Exit(Infinity) else Exit(0);
    end
    else
    begin
      if Abs(ABase) > 1 then Exit(0) else Exit(Infinity);
    end;
  end;
  // Для больших |Y| >= 2^53 все представимые целые чётны.
  IsOdd := False;
  if (Abs(AExponent) < 9007199254740992.0) and
    (Frac(AExponent) = 0) then
  begin
    YInt := Trunc(AExponent);
    IsOdd := (YInt and 1) <> 0;
  end;
  if IsInfinite(ABase) then
  begin
    if AExponent > 0 then
    begin
      if BaseNegInf and IsOdd then Exit(-Infinity) else Exit(Infinity);
    end
    else
    begin
      if BaseNegInf and IsOdd then Exit(-1.0 / Infinity) else Exit(0);
    end;
  end;
  if ABase = 0 then
  begin
    if AExponent > 0 then
    begin
      if BaseNegZero and IsOdd then Exit(-1.0 / Infinity) else Exit(0);
    end
    else
    begin
      if BaseNegZero and IsOdd then Exit(-Infinity) else Exit(Infinity);
    end;
  end;
  if (ABase < 0) and (Frac(AExponent) <> 0) then
    Exit(NaN);
  Result := Power(ABase, AExponent);
end;

function JSStringToNumber(const S: UnicodeString): Double;
var
  T: UnicodeString;
  FS: TFormatSettings;
  I, Code, Base: Integer;
  Hex: QWord;
begin
  T := JSTrim(S);
  if T = '' then
    Exit(0);
  if (T = 'Infinity') or (T = '+Infinity') then
    Exit(Infinity);
  if T = '-Infinity' then
    Exit(-Infinity);
  // NonDecimalIntegerLiteral: 0x/0X (hex), 0b/0B (binary), 0o/0O (octal).
  // Хвост должен быть непустым, все цифры валидны для основания.
  // EN: NonDecimalIntegerLiteral: 0x/0X (hex), 0b/0B (binary), 0o/0O
  // EN: (octal). The tail must be non-empty and every digit valid for the base.
  if (Length(T) > 2) and (T[1] = '0') then
  begin
    case T[2] of
      'x', 'X': Base := 16;
      'b', 'B': Base := 2;
      'o', 'O': Base := 8;
    else
      Base := 0;
    end;
    if Base <> 0 then
    begin
      Hex := 0;
      for I := 3 to Length(T) do
      begin
        case T[I] of
          '0'..'9': Code := Ord(T[I]) - Ord('0');
          'a'..'f': Code := Ord(T[I]) - Ord('a') + 10;
          'A'..'F': Code := Ord(T[I]) - Ord('A') + 10;
        else
          Exit(NaN);
        end;
        if Code >= Base then
          Exit(NaN);
        Hex := Hex * QWord(Base) + QWord(Code);
      end;
      Exit(Double(Hex));
    end;
  end;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  if not TryStrToFloat(UTF8Encode(T), Result, FS) then
    Result := NaN;
end;

// Канонический индекс массива: только десятичные цифры без ведущих нулей,
// в диапазоне 0..2^32-2 (ES5 Array index).
// EN: Canonical array index: decimal digits only without leading zeros, in range 0..2^32-2 (ES5
// EN: Array index).
function JSIsSymbolKey(const AName: UnicodeString): Boolean;
begin
  Result := (Length(AName) >= 9) and (Copy(AName, 1, 9) = '@@symbol:');
end;

// Внутренний ключ private-поля/метода/бренда имеет вид `$p<id>$#name`;
// такие ключи не являются observable-свойствами объекта и исключаются из
// [[OwnPropertyKeys]] (Object.getOwnPropertyNames/Reflect.ownKeys/for-in).
// EN: Internal private field/method/brand key has the form `$p<id>$#name`;
// EN: such keys are not observable object properties and are excluded from
// EN: [[OwnPropertyKeys]] (getOwnPropertyNames/Reflect.ownKeys/for-in).
function JSIsPrivateKey(const AName: UnicodeString): Boolean;
var
  I: Integer;
  SeenDigit: Boolean;
begin
  Result := False;
  if (Length(AName) < 5) or (AName[1] <> '$') or (AName[2] <> 'p') then
    Exit;
  I := 3;
  SeenDigit := False;
  while (I <= Length(AName)) and (AName[I] >= '0') and (AName[I] <= '9') do
  begin
    SeenDigit := True;
    Inc(I);
  end;
  Result := SeenDigit and (I < Length(AName)) and (AName[I] = '$') and
    (AName[I + 1] = '#');
end;

function JSArrayIndex(const AName: UnicodeString; out AIndex: Int64): Boolean;
var
  I: Integer;
  C: WideChar;
  V: Int64;
begin
  AIndex := 0;
  Result := False;
  if AName = '' then
    Exit;
  if (Length(AName) > 1) and (AName[1] = '0') then
    Exit;
  V := 0;
  for I := 1 to Length(AName) do
  begin
    C := AName[I];
    if (C < '0') or (C > '9') then
      Exit;
    V := V * 10 + Int64(Ord(C) - Ord('0'));
    if V > Int64(4294967294) then
      Exit;
  end;
  AIndex := V;
  Result := True;
end;

// Проверка «собственное data-свойство является функцией» без обхода прототипов.
// EN: Check "own data property is a function" without prototype traversal.
function JSHasOwnFunction(const AObject: TJSObject;
  const AName: UnicodeString): Boolean;
var
  P: TJSProperty;
begin
  P := AObject.GetOwnProperty(AName);
  Result := (P <> nil) and (P.Kind = jpkData) and (P.Value is TJSFunction);
end;

// Вызов функции из объектной модели (getter/setter/ToPrimitive) с одним
// необязательным аргументом; ошибки JS пробрасываются как EJSThrow.
// EN: Call function from object model (getter/setter/ToPrimitive) with one optional argument; JS
// EN: errors are rethrown as EJSThrow.
function CallJSFunction(AFunction: TJSValue; const AThis: TJSValue;
  AArg: TJSValue; AHasArg: Boolean): TJSValue;
var
  Args: TJSValueList;
begin
  if not (AFunction is TJSFunction) then
    raise EJSThrow.Create('TypeError: value is not a function', nil, 0, 0);
  Args := TJSValueList.Create;
  try
    if AHasArg then
      Args.AddValue(AArg);
    Result := TJSFunction(AFunction).Call(AThis, Args);
  finally
    Args.Free;
  end;
end;

// FNV-1a по кодовым единицам UTF-16; используется только для выбора bucket-а.
// EN: FNV-1a over UTF-16 code units; used only for bucket selection.
function JSHashString(const S: UnicodeString): Cardinal;
var
  I: Integer;
begin
  Result := Cardinal(2166136261);
  for I := 1 to Length(S) do
  begin
    Result := Result xor Cardinal(Ord(S[I]));
    Result := Result * Cardinal(16777619);
  end;
end;

constructor TJSNameEntry.Create(const AName: UnicodeString; AId: Integer);
begin
  inherited Create;
  Name := AName;
  Id := AId;
end;

function TJSNameBucket.FindEntry(const AName: UnicodeString): TJSNameEntry;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := TJSNameEntry(Items[I]);
    if Result.Name = AName then
      Exit;
  end;
  Result := nil;
end;

constructor TJSNameTable.Create;
var
  I: Integer;
begin
  inherited Create;
  FEntries := TList.Create;
  FBuckets := TList.Create;
  for I := 0 to 15 do
    FBuckets.Add(TJSNameBucket.Create);
  FCount := 0;
end;

destructor TJSNameTable.Destroy;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do
    TJSNameEntry(FEntries[I]).Free;
  FEntries.Free;
  for I := 0 to FBuckets.Count - 1 do
    TJSNameBucket(FBuckets[I]).Free;
  FBuckets.Free;
  inherited Destroy;
end;

function TJSNameTable.BucketFor(const AName: UnicodeString): TJSNameBucket;
begin
  Result := TJSNameBucket(FBuckets[Integer(JSHashString(AName) mod
    Cardinal(FBuckets.Count))]);
end;

// Удваиваем buckets при load factor 2.0. Идентификаторы уже выданных имён
// не меняются: entries остаются в исходном порядке.
// EN: Double buckets at load factor 2.0. IDs of already issued names do not change: entries
// EN: remain in original order.
procedure TJSNameTable.Rehash;
var
  NewBuckets: TList;
  I, J: Integer;
  E: TJSNameEntry;
begin
  NewBuckets := TList.Create;
  for I := 0 to FBuckets.Count * 2 - 1 do
    NewBuckets.Add(TJSNameBucket.Create);
  for I := 0 to FEntries.Count - 1 do
  begin
    E := TJSNameEntry(FEntries[I]);
    J := Integer(JSHashString(E.Name) mod Cardinal(NewBuckets.Count));
    TJSNameBucket(NewBuckets[J]).Add(Pointer(E));
  end;
  for I := 0 to FBuckets.Count - 1 do
    TJSNameBucket(FBuckets[I]).Free;
  FBuckets.Free;
  FBuckets := NewBuckets;
end;

// Id начинается с 1; 0 зарезервирован как «нет имени».
// EN: Id starts at 1; 0 is reserved as "no name".
function TJSNameTable.InternName(const AName: UnicodeString): Integer;
var
  E: TJSNameEntry;
begin
  E := BucketFor(AName).FindEntry(AName);
  if E <> nil then
    Exit(E.Id);
  E := TJSNameEntry.Create(AName, FEntries.Count + 1);
  FEntries.Add(Pointer(E));
  BucketFor(AName).Add(Pointer(E));
  Inc(FCount);
  if FCount > FBuckets.Count * 2 then
    Rehash;
  Result := E.Id;
end;

function TJSNameTable.FindNameId(const AName: UnicodeString): Integer;
var
  E: TJSNameEntry;
begin
  E := BucketFor(AName).FindEntry(AName);
  if E <> nil then
    Result := E.Id
  else
    Result := 0;
end;

function TJSNameTable.NameForId(AId: Integer): UnicodeString;
begin
  if (AId < 1) or (AId > FEntries.Count) then
    raise EJSInternalError.Create('invalid NameId');
  Result := TJSNameEntry(FEntries[AId - 1]).Name;
end;

function TJSNameTable.Count: Integer;
begin
  Result := FCount;
end;

constructor TJSValue.Create(AKind: TJSValueKind);
begin
  inherited Create;
  FKind := AKind;
  FBoolValue := False;
  FNumberValue := 0;
  FStringValue := '';
  FSymbolDesc := '';
  FMark := False;
  FAlive := True;
end;

procedure TJSValue.TraceChildren(AHeap: TJSHeap);
begin
end;

procedure TJSValue.CheckAlive;
begin
  if not FAlive then
    raise EJSValueLifetimeError.Create('use of unprotected TJSValue after GC');
end;

function TJSValue.IsUndefined: Boolean;
begin
  Result := FKind = jvkUndefined;
end;

function TJSValue.IsNull: Boolean;
begin
  Result := FKind = jvkNull;
end;

function TJSValue.IsBoolean: Boolean;
begin
  Result := FKind = jvkBoolean;
end;

function TJSValue.IsNumber: Boolean;
begin
  Result := FKind = jvkNumber;
end;

function TJSValue.IsBigInt: Boolean;
begin
  Result := FKind = jvkBigInt;
end;

function TJSValue.IsString: Boolean;
begin
  Result := FKind = jvkString;
end;

function TJSValue.IsSymbol: Boolean;
begin
  Result := FKind = jvkSymbol;
end;

function TJSValue.IsObject: Boolean;
begin
  Result := FKind = jvkObject;
end;

function TJSValue.IsMarked: Boolean;
begin
  Result := FMark;
end;

function TJSValue.AsObject: TJSObject;
begin
  CheckAlive;
  if FKind <> jvkObject then
    raise EJSInternalError.Create('Value is not an object');
  Result := TJSObject(Self);
end;

// ToBoolean по таблице ES5: false для undefined/null/±0/NaN/пустой строки.
// EN: ToBoolean by ES5 table: false for undefined/null/±0/NaN/empty string.
function TJSValue.ToBoolean: Boolean;
begin
  CheckAlive;
  case FKind of
    jvkUndefined, jvkNull: Result := False;
    jvkBoolean: Result := FBoolValue;
    jvkNumber: Result := not ((FNumberValue = 0) or IsNaN(FNumberValue));
    jvkBigInt: Result := FStringValue <> '0';
    jvkString: Result := FStringValue <> '';
    jvkSymbol: Result := True;
    // Annex B [[IsHTMLDDA]]: ToBoolean false even though value is Object.
    jvkObject: Result := not TJSObject(Self).IsHTMLDDAObject;
  else
    Result := False;
  end;
end;

function TJSValue.ToNumber: Double;
var
  Prim: TJSValue;
begin
  CheckAlive;
  case FKind of
    jvkUndefined: Result := NaN;
    jvkNull: Result := 0;
    jvkBoolean:
      if FBoolValue then
        Result := 1
      else
        Result := 0;
    jvkNumber: Result := FNumberValue;
    jvkBigInt:
      raise EJSThrow.Create('TypeError: cannot convert BigInt to number', nil, 0, 0);
    jvkString: Result := JSStringToNumber(FStringValue);
    jvkSymbol:
      raise EJSThrow.Create('TypeError: cannot convert Symbol to number', nil, 0, 0);
    jvkObject:
      begin
        Prim := ToPrimitive(jvkNumber);
        if Prim = Self then
          raise EJSThrow.Create('TypeError: cannot convert object to number', nil, 0, 0);
        Result := Prim.ToNumber;
      end;
  else
    Result := NaN;
  end;
end;

function TJSValue.ToBigIntString: UnicodeString;
var
  Prim: TJSValue;
begin
  CheckAlive;
  case FKind of
    jvkBigInt:
      Result := FStringValue;
    jvkBoolean:
      if FBoolValue then
        Result := '1'
      else
        Result := '0';
    jvkString:
      try
        Result := JSBigIntParseString(FStringValue);
      except
        on E: EJSBigIntError do
          raise EJSThrow.Create('SyntaxError: ' + E.Message, nil, 0, 0);
      end;
    jvkNumber:
      raise EJSThrow.Create('TypeError: cannot convert Number to BigInt', nil,
        0, 0);
    jvkSymbol:
      raise EJSThrow.Create('TypeError: cannot convert Symbol to BigInt', nil,
        0, 0);
    jvkObject:
      begin
        Prim := ToPrimitive(jvkNumber);
        if Prim = Self then
          raise EJSThrow.Create('TypeError: cannot convert object to BigInt',
            nil, 0, 0);
        Result := Prim.ToBigIntString;
      end;
  else
    raise EJSThrow.Create('TypeError: cannot convert value to BigInt', nil, 0, 0);
  end;
end;

function TJSValue.ToString: UnicodeString;
var
  Prim: TJSValue;
begin
  CheckAlive;
  case FKind of
    jvkUndefined: Result := 'undefined';
    jvkNull: Result := 'null';
    jvkBoolean:
      if FBoolValue then
        Result := 'true'
      else
        Result := 'false';
    jvkNumber: Result := JSNumberToString(FNumberValue);
    jvkBigInt: Result := FStringValue;
    jvkString: Result := FStringValue;
    jvkSymbol:
      raise EJSThrow.Create('TypeError: cannot convert Symbol to string', nil,
        0, 0);
    jvkObject:
      begin
        Prim := ToPrimitive(jvkString);
        if Prim = Self then
          raise EJSThrow.Create('TypeError: cannot convert object to string', nil, 0, 0);
        Result := Prim.ToString;
      end;
  else
    Result := 'undefined';
  end;
end;

// Для объектов единственный нетривиальный случай — DefaultValue; примитивы
// возвращаются как есть.
// EN: For objects the only non-trivial case is DefaultValue; primitives are returned as-is.
function TJSValue.ToPrimitive(AHint: TJSValueKind): TJSValue;
begin
  CheckAlive;
  if FKind <> jvkObject then
    Result := Self
  else
    Result := TJSObject(Self).DefaultValue(AHint);
end;

function TJSValue.TypeOfName: AnsiString;
begin
  case FKind of
    jvkUndefined: Result := 'undefined';
    jvkNull: Result := 'object';
    jvkBoolean: Result := 'boolean';
    jvkNumber: Result := 'number';
    jvkBigInt: Result := 'bigint';
    jvkString: Result := 'string';
    jvkSymbol: Result := 'symbol';
    jvkObject:
      // Annex B: typeof for an object with [[IsHTMLDDA]] is "undefined"
      // even when the object is callable.
      if TJSObject(Self).IsHTMLDDAObject then
        Result := 'undefined'
      else if Self is TJSFunction then
        Result := 'function'
      else
        Result := 'object';
  else
    Result := 'undefined';
  end;
end;

// Внутренний ключ свойства: у Symbol уникальный строковый ключ.
// Канонический array index (целое 0..2^32-2) форматируется напрямую:
// общий JSNumberToString делает до 17 FloatToStrF round-trip-ов на число.
// EN: Internal property key: Symbol has a unique string key. Canonical array index (integer
// EN: 0..2^32-2) is formatted directly: generic JSNumberToString does up to 17 FloatToStrF
// EN: round-trips per number.
function TJSValue.PropertyKey: UnicodeString;
var
  Index: Int64;
  Prim: TJSValue;
begin
  if FKind = jvkObject then
  begin
    Prim := ToPrimitive(jvkString);
    if Prim.IsSymbol then
      Exit(Prim.FStringValue);
    Exit(Prim.PropertyKey);
  end;
  if FKind = jvkSymbol then
    Exit(FStringValue);
  if FKind = jvkBigInt then
    Exit(FStringValue);
  if (FKind = jvkNumber) and (FNumberValue >= 0) and
    (FNumberValue <= 4294967294.0) then
  begin
    Index := Trunc(FNumberValue);
    if FNumberValue = Index then
      Exit(UnicodeString(IntToStr(Index)));
  end;
  Result := ToString;
end;

function TJSValueList.AddValue(AValue: TJSValue): Integer; inline;
begin
  Result := inherited Add(Pointer(AValue));
end;

// VM-stack: индексы уже проверены вызывающим кодом, поэтому List^ избегает
// CheckIndex/Get на каждой инструкции.
// EN: VM stack: indices are already checked by caller, so List^ avoids CheckIndex/Get on every
// EN: instruction.
function TJSValueList.ValueAt(AIndex: Integer): TJSValue; inline;
begin
  Result := TJSValue(List^[AIndex]);
end;

procedure TJSValueList.SetValueAt(AIndex: Integer; AValue: TJSValue); inline;
begin
  List^[AIndex] := Pointer(AValue);
end;

function TJSValueList.LastValue: TJSValue; inline;
begin
  if Count = 0 then
    Result := nil
  else
    Result := TJSValue(List^[Count - 1]);
end;

procedure TJSValueList.PushValue(AValue: TJSValue); inline;
begin
  AddValue(AValue);
end;

function TJSValueList.PopValue: TJSValue; inline;
begin
  if Count = 0 then
    Exit(nil);
  Result := TJSValue(List^[Count - 1]);
  Delete(Count - 1);
end;

function TJSObjectList.ObjectAt(AIndex: Integer): TJSObject; inline;
begin
  Result := TJSObject(List^[AIndex]);
end;

procedure TJSObjectList.AddObject(AObject: TJSObject); inline;
begin
  inherited Add(Pointer(AObject));
end;

constructor EJSThrow.Create(const AMessage: AnsiString; AValue: TJSValue;
  ALine, AColumn: Integer);
begin
  inherited Create(AMessage);
  FValue := AValue;
  FLine := ALine;
  FColumn := AColumn;
end;

procedure EJSThrow.SetLocation(ALine, AColumn: Integer);
begin
  FLine := ALine;
  FColumn := AColumn;
end;

constructor TJSProperty.CreateData(const AName: UnicodeString; AValue: TJSValue;
  AWritable, AEnumerable, AConfigurable: Boolean);
begin
  inherited Create;
  Name := AName;
  NameId := 0;
  OrderIndex := -1;
  Kind := jpkData;
  Value := AValue;
  Getter := nil;
  Setter := nil;
  Writable := AWritable;
  Enumerable := AEnumerable;
  Configurable := AConfigurable;
end;

constructor TJSProperty.CreateAccessor(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean);
begin
  inherited Create;
  Name := AName;
  NameId := 0;
  OrderIndex := -1;
  Kind := jpkAccessor;
  Value := nil;
  Getter := AGetter;
  Setter := ASetter;
  Writable := False;
  Enumerable := AEnumerable;
  Configurable := AConfigurable;
end;

function TJSPropertyList.PropAt(AIndex: Integer): TJSProperty;
begin
  Result := TJSProperty(List^[AIndex]);
end;

function TJSPropertyList.Find(const AName: UnicodeString): TJSProperty;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := PropAt(I);
    if Result.Name = AName then
      Exit;
  end;
  Result := nil;
end;

procedure TJSPropertyList.AddProp(AProperty: TJSProperty);
begin
  inherited Add(Pointer(AProperty));
end;

procedure TJSPropertyList.RemoveProp(AProperty: TJSProperty);
var
  I: Integer;
begin
  I := IndexOf(Pointer(AProperty));
  if I >= 0 then
    Delete(I);
end;

function TJSPropertyBucket.Find(const AName: UnicodeString): TJSProperty;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := TJSProperty(Items[I]);
    if Result.Name = AName then
      Exit;
  end;
  Result := nil;
end;

function TJSPropertyBucket.FindById(ANameId: Integer): TJSProperty;
var
  I: Integer;
begin
  if ANameId <= 0 then
    Exit(nil);
  for I := 0 to Count - 1 do
  begin
    Result := TJSProperty(Items[I]);
    if Result.NameId = ANameId then
      Exit;
  end;
  Result := nil;
end;

constructor TJSPropertyMap.Create(AHeap: TJSHeap; AOwner: TJSObject);
var
  I: Integer;
begin
  inherited Create;
  FHeap := AHeap;
  FOwner := AOwner;
  FOrder := TJSPropertyList.Create;
  FBuckets := TList.Create;
  for I := 0 to 15 do
    FBuckets.Add(Pointer(TJSPropertyBucket.Create));
  FCount := 0;
  FIndexPropertyCount := 0;
  FTombstones := 0;
  FLastKey := '';
  FLastProp := nil;
end;

function TJSPropertyMap.PropertyBytes(AProperty: TJSProperty): Int64;
begin
  Result := AProperty.InstanceSize + Length(AProperty.Name) * SizeOf(WideChar) + 32;
end;

destructor TJSPropertyMap.Destroy;
var
  I: Integer;
  P: TJSProperty;
begin
  EnsureCompact;
  if FHeap <> nil then
    for I := 0 to FOrder.Count - 1 do
    begin
      P := FOrder.PropAt(I);
      if P <> nil then
        FHeap.NoteMemory(-PropertyBytes(P));
    end;
  for I := 0 to FOrder.Count - 1 do
  begin
    P := FOrder.PropAt(I);
    if P <> nil then
      P.Free;
  end;
  FOrder.Free;
  for I := 0 to FBuckets.Count - 1 do
    TJSPropertyBucket(FBuckets[I]).Free;
  FBuckets.Free;
  inherited Destroy;
end;

function TJSPropertyMap.Count: Integer;
begin
  Result := FCount;
end;

function TJSPropertyMap.BucketFor(const AName: UnicodeString): TJSPropertyBucket;
var
  Index: Cardinal;
begin
  Index := JSHashString(AName) mod Cardinal(FBuckets.Count);
  Result := TJSPropertyBucket(FBuckets[Index]);
end;

function TJSPropertyMap.BucketForId(ANameId: Integer): TJSPropertyBucket;
var
  Index: Cardinal;
begin
  Index := Cardinal(ANameId) mod Cardinal(FBuckets.Count);
  Result := TJSPropertyBucket(FBuckets[Index]);
end;

function TJSPropertyMap.Find(const AName: UnicodeString): TJSProperty;
var
  NameId: Integer;
begin
  if (FLastProp <> nil) and (FLastKey = AName) then
    Exit(FLastProp);
  if FCount = 0 then
    Exit(nil);
  if FHeap <> nil then
  begin
    NameId := FHeap.Names.FindNameId(AName);
    if NameId > 0 then
      Result := BucketForId(NameId).FindById(NameId)
    else
      Result := nil;
  end
  else
    Result := BucketFor(AName).Find(AName);
  if Result <> nil then
  begin
    FLastKey := AName;
    FLastProp := Result;
  end;
end;

function TJSPropertyMap.FindById(ANameId: Integer): TJSProperty;
begin
  if (FCount = 0) or (ANameId <= 0) then
    Exit(nil);
  Result := BucketForId(ANameId).FindById(ANameId);
end;

function TJSPropertyMap.Has(const AName: UnicodeString): Boolean;
begin
  Result := Find(AName) <> nil;
end;

procedure TJSPropertyMap.CompactOrder;
var
  I, WritePos: Integer;
  P: TJSProperty;
begin
  if FTombstones = 0 then
    Exit;
  WritePos := 0;
  for I := 0 to FOrder.Count - 1 do
  begin
    P := TJSProperty(FOrder.List^[I]);
    if P <> nil then
    begin
      if WritePos <> I then
        FOrder.List^[WritePos] := Pointer(P);
      P.OrderIndex := WritePos;
      Inc(WritePos);
    end;
  end;
  for I := WritePos to FOrder.Count - 1 do
    FOrder.List^[I] := nil;
  FOrder.Count := WritePos;
  FTombstones := 0;
end;

procedure TJSPropertyMap.EnsureCompact; inline;
begin
  if FTombstones > 0 then
    CompactOrder;
end;

function TJSPropertyMap.IndexOfById(ANameId: Integer;
  const AName: UnicodeString): Integer;
var
  I: Integer;
  P: TJSProperty;
begin
  EnsureCompact;
  for I := 0 to FOrder.Count - 1 do
  begin
    P := FOrder.PropAt(I);
    if (ANameId > 0) and (P.NameId = ANameId) then
      Exit(I);
    if (ANameId <= 0) and (P.Name = AName) then
      Exit(I);
  end;
  Result := -1;
end;

function TJSPropertyMap.PropAt(AIndex: Integer): TJSProperty;
begin
  EnsureCompact;
  Result := FOrder.PropAt(AIndex);
end;

// Удваиваем число buckets при превышении load factor 2.0. Порядок свойств
// хранится отдельно в FOrder и при rehash не меняется.
// EN: Double bucket count when load factor exceeds 2.0. Property order is stored separately in
// EN: FOrder and does not change on rehash.
procedure TJSPropertyMap.Rehash;
var
  NewBuckets: TList;
  I, J: Integer;
  B: TJSPropertyBucket;
  P: TJSProperty;
begin
  EnsureCompact;
  NewBuckets := TList.Create;
  for I := 0 to FBuckets.Count * 2 - 1 do
    NewBuckets.Add(Pointer(TJSPropertyBucket.Create));
  for I := 0 to FOrder.Count - 1 do
  begin
    P := FOrder.PropAt(I);
    if P.NameId > 0 then
      J := Integer(Cardinal(P.NameId) mod Cardinal(NewBuckets.Count))
    else
      J := Integer(JSHashString(P.Name) mod Cardinal(NewBuckets.Count));
    TJSPropertyBucket(NewBuckets[J]).Add(Pointer(P));
  end;
  for I := 0 to FBuckets.Count - 1 do
    TJSPropertyBucket(FBuckets[I]).Free;
  FBuckets.Free;
  FBuckets := NewBuckets;
end;

// Вставка/замена свойства. При замене старый TJSProperty освобождается;
// TJSPropertyMap владеет объектами свойств.
// EN: Insert/replace property. On replacement old TJSProperty is freed; TJSPropertyMap owns
// EN: property objects.
procedure TJSPropertyMap.Put(AProperty: TJSProperty);
var
  Existing: TJSProperty;
  Idx: Int64;
  Replacing: Boolean;
begin
  if (AProperty.NameId = 0) and (FHeap <> nil) then
    AProperty.NameId := FHeap.Names.InternName(AProperty.Name);
  Existing := Find(AProperty.Name);
  FLastKey := '';
  FLastProp := nil;
  Replacing := Existing <> nil;
  if Replacing then
  begin
    if JSArrayIndex(Existing.Name, Idx) then
      Dec(FIndexPropertyCount);
    if Existing.NameId > 0 then
      BucketForId(Existing.NameId).Remove(Pointer(Existing))
    else
      BucketFor(AProperty.Name).Remove(Pointer(Existing));
    AProperty.OrderIndex := Existing.OrderIndex;
    FOrder.List^[Existing.OrderIndex] := Pointer(AProperty);
    Existing.Free;
    Dec(FCount);
  end
  else if FHeap <> nil then
  begin
    try
      FHeap.NoteMemory(PropertyBytes(AProperty));
    except
      AProperty.Free;
      raise;
    end;
  end;
  if AProperty.NameId > 0 then
    BucketForId(AProperty.NameId).Add(Pointer(AProperty))
  else
    BucketFor(AProperty.Name).Add(Pointer(AProperty));
  if not Replacing then
  begin
    AProperty.OrderIndex := FOrder.Count;
    FOrder.AddProp(AProperty);
  end;
  if JSArrayIndex(AProperty.Name, Idx) then
    Inc(FIndexPropertyCount);
  Inc(FCount);
  if FOwner <> nil then
    FOwner.BumpShapeVersion;
  if FCount > FBuckets.Count * 2 then
    Rehash;
end;

// Удаляем свойство из bucket-а и упорядоченного списка; значение свойства
// (TJSValue) не освобождается — им владеет GC.
// EN: Remove property from bucket and ordered list; property value (TJSValue) is not freed — GC
// EN: owns it.
procedure TJSPropertyMap.Delete(const AName: UnicodeString);
var
  Existing: TJSProperty;
  Idx: Int64;
begin
  Existing := Find(AName);
  FLastKey := '';
  FLastProp := nil;
  if Existing = nil then
    Exit;
  if JSArrayIndex(Existing.Name, Idx) then
    Dec(FIndexPropertyCount);
  if Existing.NameId > 0 then
    BucketForId(Existing.NameId).Remove(Pointer(Existing))
  else
    BucketFor(AName).Remove(Pointer(Existing));
  if (Existing.OrderIndex >= 0) and (Existing.OrderIndex < FOrder.Count) then
  begin
    FOrder.List^[Existing.OrderIndex] := nil;
    Inc(FTombstones);
  end
  else
    FOrder.RemoveProp(Existing);
  if FHeap <> nil then
    FHeap.NoteMemory(-PropertyBytes(Existing));
  Existing.Free;
  Dec(FCount);
  if FOwner <> nil then
    FOwner.BumpShapeVersion;
  if (FTombstones > 64) and (FTombstones > FCount) then
    CompactOrder;
end;

procedure TJSPropertyMap.Clear;
var
  I: Integer;
  P: TJSProperty;
begin
  EnsureCompact;
  if FHeap <> nil then
    for I := 0 to FOrder.Count - 1 do
    begin
      P := FOrder.PropAt(I);
      if P <> nil then
        FHeap.NoteMemory(-PropertyBytes(P));
    end;
  for I := 0 to FOrder.Count - 1 do
  begin
    P := FOrder.PropAt(I);
    if P <> nil then
      P.Free;
  end;
  FOrder.Clear;
  for I := 0 to FBuckets.Count - 1 do
    TJSPropertyBucket(FBuckets[I]).Clear;
  FCount := 0;
  FIndexPropertyCount := 0;
  FTombstones := 0;
  FLastKey := '';
  FLastProp := nil;
  if FOwner <> nil then
    FOwner.BumpShapeVersion;
end;

constructor TJSObject.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const AClassName: UnicodeString);
begin
  inherited Create(jvkObject);
  FHeap := AHeap;
  FPrototype := APrototype;
  FClassName := AClassName;
  FProperties := TJSPropertyMap.Create(FHeap, Self);
  FExtensible := True;
  FObjFlags := 0;
  if FHeap <> nil then
    FShapeVersion := FHeap.NextShapeVersion
  else
    FShapeVersion := 1;
end;

procedure TJSObject.BumpShapeVersion; inline;
begin
  Inc(FShapeVersion);
  if FShapeVersion = 0 then
    FShapeVersion := 1;
  if FHeap <> nil then
    FHeap.BumpShapeEpoch;
end;

function TJSObject.GetShapeEpoch: Cardinal; inline;
begin
  if FHeap <> nil then
    Result := FHeap.ShapeEpoch
  else
    Result := 0;
end;

function TJSObject.GetOwnPropertyIndexById(ANameId: Integer;
  const AName: UnicodeString): Integer;
begin
  Result := FProperties.IndexOfById(ANameId, AName);
end;

function TJSObject.OwnPropertyAt(AIndex: Integer): TJSProperty;
begin
  if (AIndex < 0) or (AIndex >= FProperties.Count) then
    Exit(nil);
  Result := FProperties.PropAt(AIndex);
end;

// Возвращает data-свойство из собственного/прототипного property map для
// monomorphic IC; exotic/array/proxy/typed-пути не кэшируются.
// EN: Returns an own/inherited data property for the monomorphic IC; exotic/
// array/proxy/typed paths are not cached.
function TJSObject.FindDataPropertyById(ANameId: Integer;
  const AName: UnicodeString): TJSProperty;
var
  C: TJSObject;
  P: TJSProperty;
begin
  C := Self;
  while C <> nil do
  begin
    if (C.FObjFlags and (jofIsArray or jofIsProxy or jofIsIntegerIndexed or
      jofIsArguments)) <> 0 then
      Exit(nil);
    P := C.FProperties.FindById(ANameId);
    if P <> nil then
    begin
      if P.Kind = jpkData then
        Exit(P);
      Exit(nil);
    end;
    C := FPrototype;
  end;
  Result := nil;
end;

// Собственное свойство (любого вида) по NameId без virtual dispatch: нужно
// inline cache для поиска держателя по prototype-цепочке и остановки на
// accessor-свойстве.
// EN: Own property (any kind) by NameId without virtual dispatch: needed by
// the inline cache when walking the prototype chain for a holder and stopping
// at an accessor property.
function TJSObject.FindOwnPropertyById(ANameId: Integer): TJSProperty;
begin
  if ANameId <= 0 then
    Exit(nil);
  Result := FProperties.FindById(ANameId);
end;

destructor TJSObject.Destroy;
begin
  FProperties.Free;
  inherited Destroy;
end;

// Обход текущей prototype-цепочки нового прототипа: если в ней встречается
// сам объект, установка создала бы цикл. Обход идёт по внутреннему
// FPrototype/GetPrototypeForTraversal, потому что скрытые прототипы
// (arguments) не участвуют в реальном поиске свойств; на не-обычном звене
// (proxy с экзотическим [[GetPrototypeOf]]) проверка прекращается, как требует
// OrdinarySetPrototypeOf. Object.prototype — immutable prototype exotic:
// его [[SetPrototypeOf]] успешен только при совпадении с текущим (nil).
// EN: Walk the prospective prototype chain: if it contains the object itself,
// EN: assigning it would create a cycle. The walk uses the internal
// EN: FPrototype/GetPrototypeForTraversal because hidden prototypes
// EN: (arguments) are not part of real property lookup; at a non-ordinary link
// EN: (a proxy with exotic [[GetPrototypeOf]]) the check stops, as required by
// EN: OrdinarySetPrototypeOf. Object.prototype is an immutable prototype
// EN: exotic: its [[SetPrototypeOf]] succeeds only when V is the current (nil).
function TJSObject.TrySetPrototype(APrototype: TJSObject): Boolean;
var
  C: TJSObject;
begin
  // Immutable prototype exotic для %Object.prototype%.
  // EN: Immutable prototype exotic for %Object.prototype%.
  if (FHeap <> nil) and (Self = FHeap.ObjectPrototype) then
    Exit(APrototype = FPrototype);
  // OrdinarySetPrototypeOf: SameValue(V, current) succeeds до проверки
  // расширяемости и цикла.
  // EN: OrdinarySetPrototypeOf: SameValue(V, current) succeeds before the
  // EN: extensibility and cycle checks.
  if APrototype = FPrototype then
    Exit(True);
  if not FExtensible then
    Exit(False);
  C := APrototype;
  while C <> nil do
  begin
    if C = Self then
      Exit(False);
    // Proxy имеет экзотический [[GetPrototypeOf]]: цепочка дальше не
    // проверяется (done = true) и установка разрешается.
    // EN: A proxy has an exotic [[GetPrototypeOf]]: the walk stops here
    // EN: (done = true) and the assignment is allowed.
    if C.IsProxyObject then
      Break;
    C := C.GetPrototypeForTraversal;
  end;
  FPrototype := APrototype;
  BumpShapeVersion;
  Result := True;
end;

procedure TJSObject.SetPrototype(APrototype: TJSObject);
begin
  if not TrySetPrototype(APrototype) then
    raise EJSThrow.Create('TypeError: cannot set prototype', nil, 0, 0);
end;

// GC обходит прототип и все значения/аксессоры свойств.
// EN: GC traverses prototype and all property values/accessors.
procedure TJSObject.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
  P: TJSProperty;
begin
  if FPrototype <> nil then
    AHeap.MarkValue(FPrototype);
  for I := 0 to FProperties.Count - 1 do
  begin
    P := FProperties.PropAt(I);
    // Property map хранит symbol-ключ внутренней строкой; живое свойство
    // должно удерживать Symbol, чтобы getOwnPropertySymbols/Reflect.ownKeys
    // сохраняли identity после сборки.
    // EN: The property map stores a symbol key as an internal string; a live
    // property must retain the Symbol so getOwnPropertySymbols/Reflect.ownKeys
    // preserve identity after collection.
    if JSIsSymbolKey(P.Name) then
      AHeap.MarkValue(AHeap.SymbolByKey(P.Name));
    if P.Value <> nil then
      AHeap.MarkValue(P.Value);
    if P.Getter <> nil then
      AHeap.MarkValue(P.Getter);
    if P.Setter <> nil then
      AHeap.MarkValue(P.Setter);
  end;
end;

function TJSObject.GetOwnProperty(const AName: UnicodeString): TJSProperty;
begin
  Result := FProperties.Find(AName);
end;

function TJSObject.GetOwnPropertyDirect(const AName: UnicodeString): TJSProperty;
begin
  Result := FProperties.Find(AName);
end;

function TJSObject.DefineDataPropertyDirect(const AName: UnicodeString;
  AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
var
  P: TJSProperty;
begin
  P := FProperties.Find(AName);
  if P <> nil then
  begin
    P.Kind := jpkData;
    P.Value := AValue;
    P.Getter := nil;
    P.Setter := nil;
    P.Writable := AWritable;
    P.Enumerable := AEnumerable;
    P.Configurable := AConfigurable;
    Exit(True);
  end;
  FProperties.Put(TJSProperty.CreateData(AName, AValue, AWritable,
    AEnumerable, AConfigurable));
  Result := True;
end;

function TJSObject.DefineAccessorPropertyDirect(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
var
  P: TJSProperty;
begin
  P := FProperties.Find(AName);
  if P <> nil then
  begin
    P.Kind := jpkAccessor;
    P.Value := nil;
    P.Getter := AGetter;
    P.Setter := ASetter;
    P.Writable := False;
    P.Enumerable := AEnumerable;
    P.Configurable := AConfigurable;
    Exit(True);
  end;
  FProperties.Put(TJSProperty.CreateAccessor(AName, AGetter, ASetter,
    AEnumerable, AConfigurable));
  Result := True;
end;

function TJSObject.MarkWeakEphemerons(AHeap: TJSHeap): Boolean;
begin
  Result := False;
end;

procedure TJSObject.PruneWeakEntries;
begin
end;

// Базовый объект не имеет отдельного dense-хранилища. TJSArray
// materialize-ит элементы перед выдачей property map для инспекции.
// EN: Base object has no separate dense storage. TJSArray materializes elements before exposing
// EN: property map for inspection.


function TJSObject.GetPrototypeForTraversal: TJSObject;
begin
  Result := FPrototype;
end;

function TJSObject.IsProxyObject: Boolean;
begin
  Result := False;
end;

function TJSObject.IsHTMLDDAObject: Boolean;
begin
  Result := (FObjFlags and jofIsHTMLDDA) <> 0;
end;

procedure TJSObject.MarkIsHTMLDDA;
begin
  FObjFlags := FObjFlags or jofIsHTMLDDA;
end;

procedure TJSObject.CheckFunctionRealm;
begin
  GetFunctionRealm;
end;

function TJSObject.GetFunctionRealm: TJSRealm;
begin
  Result := nil;
end;

function TJSObject.MatchesHostObject(AObject: TObject): Boolean;
begin
  Result := False;
end;

function TJSObject.GetResolvedHostObject: TObject;
begin
  Result := nil;
end;

function TJSObject.SupportsUnknownPropertyResolution: Boolean;
begin
  Result := False;
end;

function TJSObject.AllowsPrototypePropertyCache: Boolean;
begin
  Result := True;
end;

function TJSObject.TryGetIndexedPropertyRef(const AName: UnicodeString;
  out ARef: TJSValue): Boolean;
begin
  ARef := nil;
  Result := False;
end;

function TJSObject.GetIndexedRef(const AIndex: TJSValue): TJSValue;
begin
  raise EJSInternalError.Create('GetIndexedRef on non-indexed reference');
end;

procedure TJSObject.PutIndexedRef(const AIndex, AValue: TJSValue;
  AThrow: Boolean);
begin
  raise EJSInternalError.Create('PutIndexedRef on non-indexed reference');
end;

function TJSObject.IsIntegerIndexedObject: Boolean;
begin
  Result := False;
end;

function TJSObject.UsesExoticDefineOwnProperty: Boolean;
begin
  Result := False;
end;

function TJSObject.IsExtensible: Boolean;
begin
  Result := FExtensible;
end;

function TJSObject.PreventExtensions: Boolean;
begin
  FExtensible := False;
  Result := True;
end;


// SameValue для проверки дескрипторов: NaN равен NaN, +0 и -0 различаются.
// EN: SameValue for descriptor checks: NaN equals NaN, +0 and -0 differ.
function PropertySameValue(const A, B: TJSValue): Boolean;
var
  NA, NB: Double;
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
        NA := A.NumberValue;
        NB := B.NumberValue;
        if IsNaN(NA) and IsNaN(NB) then
          Exit(True);
        if NA = 0 then
          Exit((1 / NA) = (1 / NB));
        Result := NA = NB;
      end;
    jvkBigInt, jvkString, jvkSymbol:
      Result := A.StringValue = B.StringValue;
  else
    Result := A = B;
  end;
end;

// Полный ValidateAndApplyPropertyDescriptor в частичной форме. Возвращает
// False вместо TypeError; исключения (RangeError для Array.length) пробрасывает.
// EN: Full partial-form ValidateAndApplyPropertyDescriptor. Returns False
// EN: instead of TypeError; propagates exceptions (RangeError for Array.length).
function TJSObject.DefineDataPropertyEx(const AName: UnicodeString;
  AValue: TJSValue; AHasValue, AWritable, AHasWritable, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  P: TJSProperty;
  V: TJSValue;
begin
  P := FProperties.Find(AName);
  if P = nil then
  begin
    if not FExtensible then
      Exit(False);
    if AHasValue then
      V := AValue
    else
      V := FHeap.Undefined;
    FProperties.Put(TJSProperty.CreateData(AName, V,
      AHasWritable and AWritable, AHasEnumerable and AEnumerable,
      AHasConfigurable and AConfigurable));
    Exit(True);
  end;
  if not P.Configurable then
  begin
    if AHasConfigurable and AConfigurable then
      Exit(False);
    if AHasEnumerable and (AEnumerable <> P.Enumerable) then
      Exit(False);
    if P.Kind = jpkAccessor then
    begin
      // Non-configurable accessor нельзя превратить в data, но generic
      // дескриптор (без value/writable) допустим.
      // EN: A non-configurable accessor cannot become data, but a generic
      // EN: descriptor (no value/writable) is allowed.
      if AHasValue or AHasWritable then
        Exit(False);
      Exit(True);
    end;
    if not P.Writable then
    begin
      if AHasWritable and AWritable then
        Exit(False);
      if AHasValue and (not PropertySameValue(P.Value, AValue)) then
        Exit(False);
    end;
    if AHasValue then
      P.Value := AValue;
    if AHasWritable then
      P.Writable := AWritable;
    Exit(True);
  end;
  // Configurable: data-дескриптор может превратить accessor в data.
  // EN: Configurable: a data descriptor may convert accessor to data.
  if (P.Kind = jpkAccessor) and (AHasValue or AHasWritable) then
  begin
    P.Kind := jpkData;
    P.Getter := nil;
    P.Setter := nil;
    P.Value := FHeap.Undefined;
    P.Writable := False;
  end;
  if P.Kind = jpkData then
  begin
    if AHasValue then
      P.Value := AValue;
    if AHasWritable then
      P.Writable := AWritable;
  end;
  if AHasEnumerable then
    P.Enumerable := AEnumerable;
  if AHasConfigurable then
    P.Configurable := AConfigurable;
  Result := True;
end;

function TJSObject.DefineAccessorPropertyEx(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  P: TJSProperty;
  G, S: TJSValue;
begin
  P := FProperties.Find(AName);
  if P = nil then
  begin
    if not FExtensible then
      Exit(False);
    if AHasGetter then
      G := AGetter
    else
      G := FHeap.Undefined;
    if AHasSetter then
      S := ASetter
    else
      S := FHeap.Undefined;
    FProperties.Put(TJSProperty.CreateAccessor(AName, G, S,
      AHasEnumerable and AEnumerable, AHasConfigurable and AConfigurable));
    Exit(True);
  end;
  if not P.Configurable then
  begin
    if AHasConfigurable and AConfigurable then
      Exit(False);
    if AHasEnumerable and (AEnumerable <> P.Enumerable) then
      Exit(False);
    if P.Kind = jpkData then
    begin
      if AHasGetter or AHasSetter then
        Exit(False);
      Exit(True);
    end;
    if P.Getter <> nil then
      G := P.Getter
    else
      G := FHeap.Undefined;
    if P.Setter <> nil then
      S := P.Setter
    else
      S := FHeap.Undefined;
    if AHasGetter and (not PropertySameValue(G, AGetter)) then
      Exit(False);
    if AHasSetter and (not PropertySameValue(S, ASetter)) then
      Exit(False);
    if AHasGetter then
      P.Getter := AGetter;
    if AHasSetter then
      P.Setter := ASetter;
    Exit(True);
  end;
  if (P.Kind = jpkData) and (AHasGetter or AHasSetter) then
  begin
    P.Kind := jpkAccessor;
    P.Value := nil;
    P.Writable := False;
    P.Getter := FHeap.Undefined;
    P.Setter := FHeap.Undefined;
  end;
  if P.Kind = jpkAccessor then
  begin
    if AHasGetter then
      P.Getter := AGetter;
    if AHasSetter then
      P.Setter := ASetter;
  end;
  if AHasEnumerable then
    P.Enumerable := AEnumerable;
  if AHasConfigurable then
    P.Configurable := AConfigurable;
  Result := True;
end;

function TJSObject.GetProperties: TJSPropertyMap;
begin
  Result := FProperties;
end;

// OrdinaryOwnPropertyKeys: индексы по возрастанию, затем прочие строки в
// порядке создания, затем символы. Используется там, где нужен именно список
// ключей, без побочного чтения дескрипторов (EnumerableOwnPropertyNames).
// EN: OrdinaryOwnPropertyKeys: indices ascending, then other strings in
// EN: creation order, then symbols. Used where only the key list is needed,
// EN: without descriptor side effects (EnumerableOwnPropertyNames).
function TJSObject.IteratorLength: Int64;
var
  N: Double;
begin
  N := Get('length').ToNumber;
  if IsNaN(N) or IsInfinite(N) or (N <= 0) then
    Exit(0);
  Result := Trunc(N);
end;

function TJSObject.IteratorOutOfBounds: Boolean;
begin
  Result := False;
end;

// Компаратор и сборка числовых индексов для OrdinaryOwnPropertyKeys:
// вместо повторного сканирования property map на каждый индекс (O(N^2))
// собираем индексы в TList и сортируем один раз O(N log N).
// EN: Comparator and collection of numeric indices for
// OrdinaryOwnPropertyKeys: collect once and sort O(N log N) instead of
// rescanning the property map per index (O(N^2)).
function CompareArrayIndexProperty(Item1, Item2: Pointer): Integer;
var
  A, B: Int64;
begin
  JSArrayIndex(TJSProperty(Item1).Name, A);
  JSArrayIndex(TJSProperty(Item2).Name, B);
  if A < B then
    Result := -1
  else if A > B then
    Result := 1
  else
    Result := 0;
end;

procedure AppendSortedIndexProperties(AProperties: TJSPropertyMap;
  AList: TJSStringList);
var
  I: Integer;
  P: TJSProperty;
  Idx: Int64;
  IndexProps: TList;
begin
  IndexProps := nil;
  for I := 0 to AProperties.Count - 1 do
  begin
    P := AProperties.PropAt(I);
    if JSArrayIndex(P.Name, Idx) then
    begin
      if IndexProps = nil then
        IndexProps := TList.Create;
      IndexProps.Add(Pointer(P));
    end;
  end;
  if IndexProps <> nil then
  begin
    try
      if IndexProps.Count > 1 then
        IndexProps.Sort(@CompareArrayIndexProperty);
      for I := 0 to IndexProps.Count - 1 do
        AList.AddName(TJSProperty(IndexProps[I]).Name);
    finally
      IndexProps.Free;
    end;
  end;
end;

procedure TJSObject.CollectOwnKeys(AList: TJSStringList);
var
  I: Integer;
  P: TJSProperty;
  Idx: Int64;
begin
  AppendSortedIndexProperties(FProperties, AList);
  for I := 0 to FProperties.Count - 1 do
  begin
    P := FProperties.PropAt(I);
    if (not JSArrayIndex(P.Name, Idx)) and (not JSIsSymbolKey(P.Name)) and
      (not JSIsPrivateKey(P.Name)) then
      AList.AddName(P.Name);
  end;
  for I := 0 to FProperties.Count - 1 do
  begin
    P := FProperties.PropAt(I);
    if JSIsSymbolKey(P.Name) then
      AList.AddName(P.Name);
  end;
end;

// [[Prototype]], видимый для Object.getPrototypeOf; exotic-объекты могут
// скрывать внутренний prototype (arguments).
// EN: [[Prototype]] visible to Object.getPrototypeOf; exotic objects may hide internal prototype
// EN: (arguments).
function TJSObject.VisiblePrototype: TJSObject;
begin
  Result := FPrototype;
end;

function TJSObject.IsArrayObject: Boolean;
begin
  Result := False;
end;

// Упрощённый [[DefineOwnProperty]] для data-дескриптора: учитывает
// non-configurable/non-writable и запрет расширения, но не реализует все
// тонкости ES5-переходов (см. §22).
// EN: Simplified [[DefineOwnProperty]] for data descriptor: handles
// EN: non-configurable/non-writable and extensibility prohibition, but does not implement all
// EN: ES5 transition nuances (see §22).
function TJSObject.DefineDataProperty(const AName: UnicodeString;
  AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
var
  P: TJSProperty;
begin
  P := FProperties.Find(AName);
  if (P = nil) and (not FExtensible) then
    Exit(False);
  if P <> nil then
  begin
    if not P.Configurable then
    begin
      if not P.Writable then
        Exit(False);
      P.Value := AValue;
      P.Enumerable := P.Enumerable and AEnumerable;
      Exit(True);
    end;
    P.Kind := jpkData;
    P.Value := AValue;
    P.Getter := nil;
    P.Setter := nil;
    P.Writable := AWritable;
    P.Enumerable := AEnumerable;
    P.Configurable := AConfigurable;
    Exit(True);
  end;
  FProperties.Put(TJSProperty.CreateData(AName, AValue, AWritable,
    AEnumerable, AConfigurable));
  Result := True;
end;

// Accessor-дескриптор: getter/setter должны быть функциями или nil;
// non-configurable свойство переопределить нельзя.
// EN: Accessor descriptor: getter/setter must be functions or nil; non-configurable property
// EN: cannot be redefined.
function TJSObject.DefineAccessorProperty(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
var
  P: TJSProperty;
begin
  P := FProperties.Find(AName);
  if (P = nil) and (not FExtensible) then
    Exit(False);
  if P <> nil then
  begin
    if not P.Configurable then
      Exit(False);
    P.Kind := jpkAccessor;
    P.Value := nil;
    P.Getter := AGetter;
    P.Setter := ASetter;
    P.Writable := False;
    P.Enumerable := AEnumerable;
    P.Configurable := AConfigurable;
    Exit(True);
  end;
  FProperties.Put(TJSProperty.CreateAccessor(AName, AGetter, ASetter,
    AEnumerable, AConfigurable));
  Result := True;
end;

// Поиск свойства по цепочке прототипов. Data-свойство возвращается напрямую,
// accessor-свойство вызывает getter с исходным объектом в качестве this.
// EN: Property lookup along prototype chain. Data property is returned directly, accessor
// EN: property calls getter with original object as this.
function TJSObject.Get(const AName: UnicodeString): TJSValue;
var
  P, Existing: TJSProperty;
  C: TJSObject;
  V: TJSValue;
begin
  C := Self;
  while C <> nil do
  begin
    if (C <> Self) and ((C.FObjFlags and jofIsProxy) <> 0) then
      Exit(C.GetWithReceiver(AName, Self));
    if ((C.FObjFlags and jofIsArray) <> 0) and (AName = 'length') then
      Exit(FHeap.NewNumber(TJSArray(C).LengthValue));
    if ((C.FObjFlags and jofIsArray) <> 0) and TJSArray(C).TryGetDenseIndex(AName, V) then
      Exit(V);
    P := C.FProperties.Find(AName);
    if P <> nil then
    begin
      if P.Kind = jpkData then
        Exit(P.Value);
      if P.Getter is TJSFunction then
        Exit(CallJSFunction(P.Getter, Self, nil, False));
      Exit(FHeap.Undefined);
    end;
    C := C.FPrototype;
  end;
  if SupportsUnknownPropertyResolution and
    FHeap.TryResolveUnknownProperty(Self, AName, V) then
    Exit(V);
  Result := FHeap.Undefined;
end;

// Быстрый Get по уже интернированному NameId: для обычных объектов поиск
// в property map идёт без хэширования/сравнения UnicodeString.
// EN: Fast Get by an already interned NameId: for ordinary objects property-map
// lookup avoids string hashing/comparison.
function TJSObject.GetById(ANameId: Integer;
  const AName: UnicodeString): TJSValue;
var
  P: TJSProperty;
  C: TJSObject;
  V: TJSValue;
begin
  if (ANameId <= 0) or (FObjFlags <> 0) then
    Exit(Get(AName));
  C := Self;
  while C <> nil do
  begin
    if (C <> Self) and
      ((C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed or jofIsArguments)) <> 0) then
      Exit(C.GetWithReceiver(AName, Self));
    if ((C.FObjFlags and jofIsArray) <> 0) and (AName = 'length') then
      Exit(FHeap.NewNumber(TJSArray(C).LengthValue));
    if ((C.FObjFlags and jofIsArray) <> 0) and
      TJSArray(C).TryGetDenseIndex(AName, V) then
      Exit(V);
    P := C.FProperties.FindById(ANameId);
    if P <> nil then
    begin
      if P.Kind = jpkData then
        Exit(P.Value);
      if P.Getter is TJSFunction then
        Exit(CallJSFunction(P.Getter, Self, nil, False));
      Exit(FHeap.Undefined);
    end;
    C := C.FPrototype;
  end;
  if SupportsUnknownPropertyResolution and
    FHeap.TryResolveUnknownProperty(Self, AName, V) then
    Exit(V);
  Result := FHeap.Undefined;
end;

// Присваивание по правилам ES5: writable data-свойство, setter в прототипе,
// либо создание нового свойства у extensible-объекта.
// EN: Assignment by ES5 rules: writable data property, setter in prototype, or creation of a new
// EN: property on extensible object.
procedure TJSObject.Put(const AName: UnicodeString; AValue: TJSValue;
  AThrow: Boolean);
var
  P: TJSProperty;
  C: TJSObject;
  V: TJSValue;
begin
  P := FProperties.Find(AName);
  if P <> nil then
  begin
    if P.Kind = jpkData then
    begin
      if P.Writable then
        P.Value := AValue
      else if AThrow then
        raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
    end
    else
    begin
      if P.Setter is TJSFunction then
        CallJSFunction(P.Setter, Self, AValue, True)
      else if AThrow then
        raise EJSThrow.Create('TypeError: property has no setter', nil, 0, 0);
    end;
    Exit;
  end;
  C := FPrototype;
  while C <> nil do
  begin
    if (C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed)) <> 0 then
    begin
      C.SetWithReceiver(AName, AValue, Self, AThrow);
      Exit;
    end;
    // Dense data-свойство прототипа ведёт себя как обычное writable data:
    // создаём собственное свойство у extensible-получателя.
    // EN: Dense data property of prototype behaves like ordinary writable data: create own property
    // EN: on extensible receiver.
    if ((C.FObjFlags and jofIsArray) <> 0) and TJSArray(C).TryGetDenseIndex(AName, V) then
      Break;
    P := C.FProperties.Find(AName);
    if P <> nil then
    begin
      if P.Kind = jpkAccessor then
      begin
        if P.Setter is TJSFunction then
          CallJSFunction(P.Setter, Self, AValue, True)
        else if AThrow then
          raise EJSThrow.Create('TypeError: property has no setter', nil, 0, 0);
        Exit;
      end;
      // Унаследованное non-writable data-свойство блокирует создание
      // собственного свойства при присваивании.
      // EN: Inherited non-writable data property blocks creation of own property on assignment.
      if not P.Writable then
      begin
        if AThrow then
          raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
        Exit;
      end;
      Break;
    end;
    C := C.GetPrototypeForTraversal;
  end;
  if not FExtensible then
  begin
    if AThrow then
      raise EJSThrow.Create('TypeError: object is not extensible', nil, 0, 0);
    Exit;
  end;
  DefineDataProperty(AName, AValue, True, True, True);
end;

// Быстрый Put по интернированному NameId для обычных объектов; exotic/array
// пути делегируются обычному Put.
// EN: Fast Put by an interned NameId for ordinary objects; exotic/array paths
// delegate to the regular Put.
procedure TJSObject.PutById(ANameId: Integer; const AName: UnicodeString;
  AValue: TJSValue; AThrow: Boolean);
var
  P: TJSProperty;
  C: TJSObject;
  V: TJSValue;
begin
  if (ANameId <= 0) or (FObjFlags <> 0) then
  begin
    Put(AName, AValue, AThrow);
    Exit;
  end;
  P := FProperties.FindById(ANameId);
  if P <> nil then
  begin
    if P.Kind = jpkData then
    begin
      if P.Writable then
        P.Value := AValue
      else if AThrow then
        raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
    end
    else
    begin
      if P.Setter is TJSFunction then
        CallJSFunction(P.Setter, Self, AValue, True)
      else if AThrow then
        raise EJSThrow.Create('TypeError: property has no setter', nil, 0, 0);
    end;
    Exit;
  end;
  C := FPrototype;
  while C <> nil do
  begin
    if (C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed or jofIsArguments)) <> 0 then
    begin
      C.SetWithReceiver(AName, AValue, Self, AThrow);
      Exit;
    end;
    if ((C.FObjFlags and jofIsArray) <> 0) and
      TJSArray(C).TryGetDenseIndex(AName, V) then
      Break;
    P := C.FProperties.FindById(ANameId);
    if P <> nil then
    begin
      if P.Kind = jpkAccessor then
      begin
        if P.Setter is TJSFunction then
          CallJSFunction(P.Setter, Self, AValue, True)
        else if AThrow then
          raise EJSThrow.Create('TypeError: property has no setter', nil, 0, 0);
        Exit;
      end;
      if not P.Writable then
      begin
        if AThrow then
          raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
        Exit;
      end;
      Break;
    end;
    C := C.GetPrototypeForTraversal;
  end;
  if not FExtensible then
  begin
    if AThrow then
      raise EJSThrow.Create('TypeError: object is not extensible', nil, 0, 0);
    Exit;
  end;
  DefineDataProperty(AName, AValue, True, True, True);
end;

// Как Get, но accessor получает явный receiver (нужно для super: getter
// должен видеть this производного объекта, а не home prototype).
// EN: Like Get, but accessor receives explicit receiver (needed for super: getter must see derived
// EN: object this, not home prototype).
function TJSObject.GetWithReceiver(const AName: UnicodeString;
  const AReceiver: TJSValue): TJSValue;
var
  P, Existing: TJSProperty;
  C: TJSObject;
  V: TJSValue;
begin
  C := Self;
  while C <> nil do
  begin
    if (C <> Self) and ((C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed)) <> 0) then
      Exit(C.GetWithReceiver(AName, AReceiver));
    if ((C.FObjFlags and jofIsArray) <> 0) and (AName = 'length') then
      Exit(FHeap.NewNumber(TJSArray(C).LengthValue));
    if ((C.FObjFlags and jofIsArray) <> 0) and TJSArray(C).TryGetDenseIndex(AName, V) then
      Exit(V);
    P := C.FProperties.Find(AName);
    if P <> nil then
    begin
      if P.Kind = jpkData then
        Exit(P.Value);
      if P.Getter is TJSFunction then
        Exit(CallJSFunction(P.Getter, AReceiver, nil, False));
      Exit(FHeap.Undefined);
    end;
    C := C.FPrototype;
  end;
  Result := FHeap.Undefined;
end;

// [[Set]] с явным receiver (super): accessor вызывается с receiver, writable
// data создаёт/меняет собственное свойство receiver.
// EN: [[Set]] with explicit receiver (super): accessor is called with receiver, writable data
// EN: creates/changes own property of receiver.
function TJSObject.SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
  const AReceiver: TJSValue; AThrow: Boolean): Boolean;
var
  P, Existing: TJSProperty;
  C: TJSObject;
  V: TJSValue;
begin
  C := Self;
  while C <> nil do
  begin
    if (C <> Self) and ((C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed)) <> 0) then
    begin
      Result := C.SetWithReceiver(AName, AValue, AReceiver, AThrow);
      Exit;
    end;
    if ((C.FObjFlags and jofIsArray) <> 0) and TJSArray(C).TryGetDenseIndex(AName, V) then
      Break;
    // GetOwnProperty (а не FProperties.Find) нужен, чтобы увидеть exotic
    // integer-indexed свойство typed array в цепочке прототипов.
    // EN: GetOwnProperty (not FProperties.Find) is needed to see an exotic
    // EN: integer-indexed typed-array property in the prototype chain.
    P := C.GetOwnProperty(AName);
    if P <> nil then
    begin
      if P.Kind = jpkAccessor then
      begin
        if P.Setter is TJSFunction then
        begin
          CallJSFunction(P.Setter, AReceiver, AValue, True);
          Exit(True);
        end;
        if AThrow then
          raise EJSThrow.Create('TypeError: property has no setter', nil, 0, 0);
        Exit(False);
      end;
      if not P.Writable then
      begin
        if AThrow then
          raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
        Exit(False);
      end;
      Break;
    end;
    C := C.GetPrototypeForTraversal;
  end;
  if not AReceiver.IsObject then
  begin
    if AThrow then
      raise EJSThrow.Create('TypeError: invalid assignment receiver', nil, 0, 0);
    Exit(False);
  end;
  // OrdinarySetWithOwnDescriptor: существующее свойство receiver-а должно быть
  // data и writable; accessor-дескриптор запрещает запись через target.
  // Затем используется [[DefineOwnProperty]] receiver-а, а не повторный
  // [[Set]]: иначе proxy-receiver рекурсивно перезаходит в свой Put
  // (target=proxy с отсутствующим свойством → бесконечная рекурсия).
  // EN: OrdinarySetWithOwnDescriptor: the receiver's existing property must be
  // EN: data and writable; an accessor descriptor forbids the target write.
  // EN: Then Receiver.[[DefineOwnProperty]] is used, not another [[Set]]:
  // EN: otherwise a proxy receiver re-enters its own Put recursively
  // EN: (target=proxy with a missing property -> infinite recursion).
  Existing := TJSObject(AReceiver).GetOwnProperty(AName);
  if Existing <> nil then
  begin
    if Existing.Kind = jpkAccessor then
    begin
      if AThrow then
        raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
      Exit(False);
    end;
    if not Existing.Writable then
    begin
      if AThrow then
        raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
      Exit(False);
    end;
    // DefineDataPropertyEx, а не DefineDataProperty: Exotic Array.length
    // должен вырасти; полный дескриптор сохраняет текущие атрибуты.
    // EN: DefineDataPropertyEx, not DefineDataProperty: exotic Array.length
    // EN: must grow; the full descriptor preserves the current attributes.
    Result := TJSObject(AReceiver).DefineDataPropertyEx(AName, AValue, True,
      Existing.Writable, True, Existing.Enumerable, True, Existing.Configurable,
      True);
  end
  else
    Result := TJSObject(AReceiver).DefineDataPropertyEx(AName, AValue, True,
      True, True, True, True, True, True);
  if (not Result) and AThrow then
    raise EJSThrow.Create('TypeError: cannot create receiver property', nil, 0, 0);
end;

function TJSObject.HasProperty(const AName: UnicodeString): Boolean;
var
  C: TJSObject;
  V: TJSValue;
begin
  C := Self;
  while C <> nil do
  begin
    if (C <> Self) and ((C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed)) <> 0) then
      Exit(C.HasProperty(AName));
    if ((C.FObjFlags and jofIsArray) <> 0) and (AName = 'length') then
      Exit(True);
    if ((C.FObjFlags and jofIsArray) <> 0) and TJSArray(C).TryGetDenseIndex(AName, V) then
      Exit(True);
    if C.FProperties.Has(AName) then
      Exit(True);
    C := C.GetPrototypeForTraversal;
  end;
  Result := False;
end;

// delete удаляет только собственное configurable-свойство; non-configurable
// свойство остаётся, а в strict-режиме даёт TypeError.
// EN: delete removes only own configurable property; non-configurable property remains, and in strict
// EN: mode gives TypeError.
function TJSObject.DeleteProperty(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
var
  P: TJSProperty;
begin
  P := FProperties.Find(AName);
  if P = nil then
    Exit(True);
  if not P.Configurable then
  begin
    if AThrow then
      raise EJSThrow.Create('TypeError: property is not configurable', nil, 0, 0);
    Exit(False);
  end;
  FProperties.Delete(AName);
  Result := True;
end;

// ToPrimitive для объекта: valueOf/toString в порядке, зависящем от hint;
// если оба вернули объект — TypeError.
// EN: ToPrimitive for object: valueOf/toString in hint-dependent order; if both return object —
// EN: TypeError.
function TJSObject.DefaultValue(AHint: TJSValueKind): TJSValue;
var
  Method: TJSValue;
  Order: Integer;
  HintText: UnicodeString;
  Prim: TJSValue;
begin
  // ES2015 Symbol.toPrimitive имеет приоритет над valueOf/toString.
  // Если метод найден, он обязан вернуть примитив, иначе TypeError —
  // обычного fallback на valueOf/toString нет.
  // EN: ES2015 Symbol.toPrimitive takes priority over valueOf/toString. If the
  // EN: method exists it must return a primitive, otherwise TypeError; there is
  // EN: no fallback to valueOf/toString.
  if (FHeap <> nil) and (FHeap.SymbolToPrimitive <> nil) then
  begin
    Method := Get(FHeap.SymbolToPrimitive.StringValue);
    if not (Method.IsUndefined or Method.IsNull) then
    begin
      if not (Method is TJSFunction) then
        raise EJSThrow.Create(
          'TypeError: Symbol.toPrimitive is not callable', nil, 0, 0);
      if AHint = jvkString then
        HintText := 'string'
      else if AHint = jvkNumber then
        HintText := 'number'
      else
        HintText := 'default';
      Prim := CallJSFunction(Method, Self,
        FHeap.NewString(HintText), True);
      if Prim.IsObject then
        raise EJSThrow.Create(
          'TypeError: Symbol.toPrimitive did not return a primitive',
          nil, 0, 0);
      Exit(Prim);
    end;
  end;
  for Order := 0 to 1 do
  begin
    if AHint = jvkString then
    begin
      if Order = 0 then
        Method := Get('toString')
      else
        Method := Get('valueOf');
    end
    else
    begin
      if Order = 0 then
        Method := Get('valueOf')
      else
        Method := Get('toString');
    end;
    if Method is TJSFunction then
    begin
      Result := CallJSFunction(Method, Self, nil, False);
      if not Result.IsObject then
        Exit;
    end;
  end;
  raise EJSThrow.Create('TypeError: cannot convert object to primitive value',
    nil, 0, 0);
end;

// ES5 String/Number/Boolean wrappers хранят primitive value внутри объекта и
// переопределяют ToPrimitive, иначе valueOf/toString рекурсивно вызывают себя.
// EN: ES5 String/Number/Boolean wrappers store primitive value inside object and override
// EN: ToPrimitive, otherwise valueOf/toString call themselves recursively.
constructor TJSStringObject.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const AValue: UnicodeString);
begin
  inherited Create(AHeap, APrototype, 'String');
  FValue := AValue;
end;

function TJSStringObject.DefaultValue(AHint: TJSValueKind): TJSValue;
begin
  // Обычный ToPrimitive: пользовательские valueOf/toString должны иметь
  // приоритет над внутренним [[StringData]].
  // EN: Ordinary ToPrimitive: user valueOf/toString must have priority over internal [[StringData]].
  Result := inherited DefaultValue(AHint);
end;

constructor TJSNumberObject.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AValue: Double);
begin
  inherited Create(AHeap, APrototype, 'Number');
  FValue := AValue;
end;

function TJSNumberObject.DefaultValue(AHint: TJSValueKind): TJSValue;
begin
  Result := inherited DefaultValue(AHint);
end;

constructor TJSBigIntObject.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const AValue: UnicodeString);
begin
  inherited Create(AHeap, APrototype, 'BigInt');
  FValue := JSBigIntNormalize(AValue);
end;

function TJSBigIntObject.DefaultValue(AHint: TJSValueKind): TJSValue;
begin
  Result := inherited DefaultValue(AHint);
end;

constructor TJSBooleanObject.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AValue: Boolean);
begin
  inherited Create(AHeap, APrototype, 'Boolean');
  FValue := AValue;
end;

// Объект всегда truthy, даже new Boolean(false); внутреннее значение читают
// Boolean.prototype.toString/valueOf через свойство Value.
// EN: Object is always truthy, even new Boolean(false); internal value is read by
// EN: Boolean.prototype.toString/valueOf via Value property.
function TJSBooleanObject.ToBoolean: Boolean;
begin
  Result := True;
end;

function TJSBooleanObject.DefaultValue(AHint: TJSValueKind): TJSValue;
begin
  Result := inherited DefaultValue(AHint);
end;

// Hook для exotic-объектов после изменения собственного свойства. Базовый
// объект ничего не делает; arguments разрывает/обновляет parameter map.
// EN: Hook for exotic objects after own property change. Base object does nothing; arguments
// EN: breaks/updates parameter map.
procedure TJSObject.PropertyDefined(const AName: UnicodeString;
  const AValue: TJSValue; AIsAccessor: Boolean);
begin
end;

constructor TJSFunctionCode.Create;
begin
  inherited Create;
  FRefCount := 1;
  IsGenerator := False;
  IsAsync := False;
  IsClassConstructor := False;
  SourceText := '';
end;

destructor TJSFunctionCode.Destroy;
begin
  inherited Destroy;
end;

// Прототипы разделяются функциями и константами; Release освобождает объект
// только когда исчезла последняя ссылка.
// EN: Prototypes are shared by functions and constants; Release frees object only when last reference
// EN: disappears.
procedure TJSFunctionCode.AddRef;
begin
  Inc(FRefCount);
end;

procedure TJSFunctionCode.Release;
begin
  Dec(FRefCount);
  if FRefCount < 0 then
    raise EJSInternalError.Create('TJSFunctionCode refcount underflow');
  if FRefCount = 0 then
    Free;
end;

procedure TJSFunctionCode.Trace(AHeap: TJSHeap);
begin
end;

constructor TJSFunction.CreateNative(AHeap: TJSHeap; const AName: UnicodeString;
  ALength: Integer; ACallback: TJSFunctionCallback; AUserData: Pointer);
begin
  inherited Create(AHeap, AHeap.FunctionPrototype, 'Function');
  FObjFlags := FObjFlags or jofIsFunction;
  FRealm := AHeap.CurrentRealm;
  FFunctionKind := jfkNative;
  FProto := nil;
  FEnv := nil;
  FStrictMode := False;
  FNative := ACallback;
  FUserData := AUserData;
  FHost := nil;
  FIsEval := False;
  FIsArrow := False;
  FIsConstructor := False;
  FIsClassConstructor := False;
  FIsMethod := False;
  FIsDefaultDerived := False;
  FIsDerivedConstructor := False;
  FFieldInitializer := nil;
  FArrowThis := nil;
  FArrowThisBox := nil;
  FArrowNewTarget := nil;
  FHomeObject := nil;
  FSuperFunc := nil;
  FBoundTarget := nil;
  FBoundThis := nil;
  FBoundArgs := nil;
  DefineDataProperty('length', AHeap.NewNumber(ALength), False, False, True);
  // Даже анонимная built-in функция имеет собственное name = "".
  // EN: Even an anonymous built-in function has an own name = "".
  DefineDataProperty('name', AHeap.NewString(AName), False, False, True);
end;

// Script-функция удерживает прототип refcount-ом и получает собственный
// prototype-объект; FEnv — замыкание на момент создания.
// EN: Script function holds prototype by refcount and gets its own prototype object; FEnv is closure
// EN: at creation time.
constructor TJSThisBox.Create(AHeap: TJSHeap; const AValue: TJSValue;
  AUninitialized: Boolean);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'ThisBox');
  Value := AValue;
  Uninitialized := AUninitialized;
end;

procedure TJSThisBox.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Value <> nil then
    AHeap.MarkValue(Value);
end;

constructor TJSFunction.CreateScript(AHeap: TJSHeap; APrototype: TJSObject;
  AProto: TJSFunctionCode; AEnv: TJSEnv; AStrict: Boolean;
  AIsArrow: Boolean; AIsMethod: Boolean);
var
  ProtoObj: TJSObject;
begin
  inherited Create(AHeap, APrototype, 'Function');
  FObjFlags := FObjFlags or jofIsFunction;
  FRealm := AHeap.CurrentRealm;
  FFunctionKind := jfkScript;
  FProto := AProto;
  if FProto <> nil then
    FProto.AddRef;
  FEnv := AEnv;
  FStrictMode := AStrict;
  FNative := nil;
  FUserData := nil;
  FHost := nil;
  FIsEval := False;
  FIsArrow := AIsArrow;
  FIsConstructor := (not AIsArrow) and (not AIsMethod) and
    ((AProto = nil) or (not AProto.IsGenerator)) and
    ((AProto = nil) or (not AProto.IsAsync));
  FIsClassConstructor := False;
  FIsMethod := AIsMethod;
  FIsDefaultDerived := False;
  FIsDerivedConstructor := False;
  FFieldInitializer := nil;
  FArrowThis := nil;
  FArrowThisBox := nil;
  FArrowNewTarget := nil;
  FHomeObject := nil;
  FSuperFunc := nil;
  FBoundTarget := nil;
  FBoundThis := nil;
  FBoundArgs := nil;
  if AProto <> nil then
  begin
    DefineDataProperty('length', AHeap.NewNumber(AProto.ParamCount), False,
      False, True);
    // Анонимные функции тоже имеют собственное name (пусть и пустое).
    // EN: Anonymous functions also have an own name (possibly empty).
    DefineDataProperty('name', AHeap.NewString(AProto.Name), False, False,
      True);
  end;
  if (not AIsArrow) and (not AIsMethod) and
    ((AProto = nil) or (not AProto.IsAsync) or AProto.IsGenerator) then
  begin
    ProtoObj := AHeap.NewObject(AHeap.ObjectPrototype);
    // У generator-функции prototype-объект не имеет own-свойств; его
    // [[Prototype]] выставляет VM (%GeneratorPrototype%).
    // EN: A generator function's prototype object has no own properties; the
    // VM sets its [[Prototype]] to %GeneratorPrototype%.
    if (AProto = nil) or (not AProto.IsGenerator) then
      ProtoObj.DefineDataProperty('constructor', Self, True, False, True);
    // MakeConstructor(F, false, proto) для class: prototype non-writable.
    // EN: MakeConstructor(F, false, proto) for classes: prototype is non-writable.
    DefineDataProperty('prototype', ProtoObj,
      (AProto = nil) or (not AProto.IsClassConstructor), False, False);
  end;
  // Annex B poison accessors caller/arguments принадлежат только
  // Function.prototype (создаются в jsbuiltins); собственных caller/arguments
  // у функций быть не должно, иначе Reflect.ownKeys видит лишние ключи.
  // EN: Annex B poison accessors caller/arguments live only on
  // Function.prototype (created in jsbuiltins); functions must not have own
  // caller/arguments, otherwise Reflect.ownKeys sees extra keys.
end;

// Bound-функция хранит цель и связанные аргументы в трассируемых полях;
// отдельного нативного TBoundFunction больше нет.
// EN: Bound function stores target and bound args in traceable fields; there is no separate native
// EN: TBoundFunction anymore.
constructor TJSFunction.CreateBound(AHeap: TJSHeap; ATarget: TJSFunction;
  const AThis: TJSValue; AArgs: TJSValueList);
var
  I: Integer;
  ALength: Double;
  TargetLen, TargetName: TJSValue;
  NameStr: UnicodeString;
  BProto: TJSObject;
begin
  // BoundFunctionCreate: [[Prototype]] bound-функции равен
  // GetPrototypeOf(target); для proxy это вызов getPrototypeOf-ловушки
  // (VisiblePrototype), включая возможный TypeError для revoked proxy.
  // EN: BoundFunctionCreate: the bound function's [[Prototype]] is
  // GetPrototypeOf(target); for a proxy this invokes the getPrototypeOf trap
  // (VisiblePrototype), including TypeError for a revoked proxy.
  if ATarget <> nil then
    BProto := ATarget.VisiblePrototype
  else
    BProto := AHeap.FunctionPrototype;
  inherited Create(AHeap, BProto, 'Function');
  FObjFlags := FObjFlags or jofIsFunction;
  if ATarget <> nil then
    FRealm := ATarget.GetFunctionRealm
  else
    FRealm := AHeap.CurrentRealm;
  FFunctionKind := jfkBound;
  FProto := nil;
  FEnv := nil;
  FStrictMode := False;
  FNative := nil;
  FUserData := nil;
  FHost := nil;
  FIsEval := False;
  FIsArrow := False;
  FIsConstructor := False;
  FIsClassConstructor := False;
  FIsMethod := False;
  FIsDefaultDerived := False;
  FIsDerivedConstructor := False;
  FFieldInitializer := nil;
  FArrowThis := nil;
  FArrowThisBox := nil;
  FArrowNewTarget := nil;
  FHomeObject := nil;
  FSuperFunc := nil;
  FBoundTarget := ATarget;
  FBoundThis := AThis;
  FIsConstructor := (ATarget <> nil) and ATarget.IsConstructor;
  FBoundArgs := TJSValueList.Create;
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
      FBoundArgs.AddValue(AArgs.ValueAt(I));
  ALength := 0;
  if (ATarget <> nil) and (ATarget.GetOwnProperty('length') <> nil) then
  begin
    TargetLen := ATarget.Get('length');
    if TargetLen.IsNumber then
    begin
      ALength := TargetLen.NumberValue;
      if IsNaN(ALength) then
        ALength := 0
      else if (not IsInfinite(ALength)) and
        (Abs(ALength) < 9223372036854775808.0) then
        ALength := Trunc(ALength);
      ALength := ALength - FBoundArgs.Count;
      if ALength < 0 then
        ALength := 0;
    end;
  end;
  DefineDataProperty('length', AHeap.NewNumber(ALength), False, False, True);
  NameStr := '';
  if ATarget <> nil then
  begin
    TargetName := ATarget.Get('name');
    if TargetName.IsString then
      NameStr := TargetName.StringValue;
  end;
  DefineDataProperty('name', AHeap.NewString('bound ' + NameStr), False, False,
    True);
end;

destructor TJSFunction.Destroy;
begin
  if FBoundArgs <> nil then
    FBoundArgs.Free;
  if FProto <> nil then
    FProto.Release;
  inherited Destroy;
end;

// Корни функции: окружение замыкания, константы прототипа и bound-поля.
// EN: Function roots: closure environment, prototype constants, and bound fields.
procedure TJSFunction.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
begin
  inherited TraceChildren(AHeap);
  if FEnv <> nil then
    AHeap.MarkEnv(FEnv);
  if FProto <> nil then
    FProto.Trace(AHeap);
  if FArrowThis <> nil then
    AHeap.MarkValue(FArrowThis);
  if FArrowThisBox <> nil then
    AHeap.MarkValue(FArrowThisBox);
  if FArrowNewTarget <> nil then
    AHeap.MarkValue(FArrowNewTarget);
  if FHomeObject <> nil then
    AHeap.MarkValue(FHomeObject);
  if FSuperFunc <> nil then
    AHeap.MarkValue(FSuperFunc);
  if FFieldInitializer <> nil then
    AHeap.MarkValue(FFieldInitializer);
  if FBoundTarget <> nil then
    AHeap.MarkValue(FBoundTarget);
  if FBoundThis <> nil then
    AHeap.MarkValue(FBoundThis);
  if FBoundArgs <> nil then
    for I := 0 to FBoundArgs.Count - 1 do
      AHeap.MarkValue(FBoundArgs.ValueAt(I));
end;

// Bound-функция наследует realm цели; обычные функции ничего не делают.
// EN: A bound function inherits its target's realm; ordinary functions do nothing.
procedure TJSFunction.CheckFunctionRealm;
begin
  GetFunctionRealm;
end;

function TJSFunction.GetFunctionRealm: TJSRealm;
begin
  if (FFunctionKind = jfkBound) and (FBoundTarget <> nil) then
    Result := FBoundTarget.GetFunctionRealm
  else
    Result := FRealm;
end;

// Native/bound вызовы выполняются под native-depth, поэтому GC не может
// прервать callback; script-вызов уходит в TJSFunctionHost.
// EN: Native/bound calls run under native-depth, so GC cannot interrupt callback; script call goes to
// EN: TJSFunctionHost.
function TJSFunction.HasDirectNativeCallback: Boolean;
begin
  Result := (FFunctionKind = jfkNative) and (FNative <> nil);
end;

function TJSFunction.CallNativeDirect(const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
begin
  if (FFunctionKind <> jfkNative) or (FNative = nil) then
    raise EJSInternalError.Create('CallNativeDirect requires native function');
  FHeap.EnterNative;
  try
    try
      Result := FNative(AThis, AArgs, FUserData);
      if Result = nil then
        Result := FHeap.Undefined;
    except
      on E: EJSThrow do
      begin
        if E.Value = nil then
          E.Value := FHeap.MakeErrorValue(E.Message);
        raise;
      end;
    end;
  finally
    FHeap.LeaveNative;
  end;
end;

function TJSFunction.Call(const AThis: TJSValue;
  AArgs: TJSValueList): TJSValue;
var
  I: Integer;
  Args: TJSValueList;
  OldRealm, TargetRealm: TJSRealm;
begin
  case FFunctionKind of
    jfkNative:
      begin
        OldRealm := FHeap.CurrentRealm;
        TargetRealm := GetFunctionRealm;
        if TargetRealm <> nil then
          FHeap.CurrentRealm := TargetRealm;
        try
          Result := CallNativeDirect(AThis, AArgs);
        finally
          FHeap.CurrentRealm := OldRealm;
        end;
      end;
    jfkBound:
      begin
        if FHost = nil then
          raise EJSInternalError.Create('Bound function requires the VM');
        FHeap.EnterNative;
        try
          Args := TJSValueList.Create;
          try
            for I := 0 to FBoundArgs.Count - 1 do
              Args.AddValue(FBoundArgs.ValueAt(I));
            if AArgs <> nil then
              for I := 0 to AArgs.Count - 1 do
                Args.AddValue(AArgs.ValueAt(I));
            Result := FHost.CallScriptFunction(FBoundTarget, FBoundThis, Args);
          finally
            Args.Free;
          end;
        finally
          FHeap.LeaveNative;
        end;
      end;
  else
  begin
    if FHost = nil then
      raise EJSInternalError.Create('Script function requires the VM');
    Result := FHost.CallScriptFunction(Self, AThis, AArgs);
  end;
  end;
end;

// Конструктор создаёт объект с prototype функции и вызывает Call; bound
// делегирует конструктору цели.
// EN: Constructor creates object with function prototype and calls Call; bound delegates to target
// EN: constructor.

function TJSFunction.ConstructWithNewTarget(AArgs: TJSValueList;
  const ANewTarget: TJSValue): TJSValue;
var
  I: Integer;
  Args: TJSValueList;
  EffectiveNewTarget: TJSValue;
begin
  if FFunctionKind = jfkBound then
  begin
    if FHost = nil then
      raise EJSInternalError.Create('Bound function requires the VM');
    // BoundFunction [[Construct]]: если newTarget совпадает с самой bound-
    // функцией (или не задан), он заменяется на цель; по цепочке bound это
    // повторяется на каждом уровне, поэтому new.target в итоге равен
    // исходной не-bound цели.
    // EN: BoundFunction [[Construct]]: when newTarget is the bound function
    // itself (or omitted), substitute the target; this repeats at each bound
    // level, so new.target eventually resolves to the underlying target.
    if (ANewTarget = nil) or (ANewTarget = Self) then
      EffectiveNewTarget := FBoundTarget
    else
      EffectiveNewTarget := ANewTarget;
    Args := TJSValueList.Create;
    try
      for I := 0 to FBoundArgs.Count - 1 do
        Args.AddValue(FBoundArgs.ValueAt(I));
      if AArgs <> nil then
        for I := 0 to AArgs.Count - 1 do
          Args.AddValue(AArgs.ValueAt(I));
      Exit(FHost.ConstructScriptFunctionEx(FBoundTarget, Args,
        EffectiveNewTarget));
    finally
      Args.Free;
    end;
  end;
  Result := Construct(AArgs);
end;

function TJSFunction.Construct(AArgs: TJSValueList): TJSValue;
var
  ProtoVal: TJSValue;
  Obj: TJSObject;
  I: Integer;
  Args: TJSValueList;
  OldConstructing: Boolean;
begin
  if not FIsConstructor then
    raise EJSThrow.Create('TypeError: value is not a constructor', nil, 0, 0);
  if FFunctionKind = jfkBound then
  begin
    if FHost = nil then
      raise EJSInternalError.Create('Bound function requires the VM');
    Args := TJSValueList.Create;
    try
      for I := 0 to FBoundArgs.Count - 1 do
        Args.AddValue(FBoundArgs.ValueAt(I));
      if AArgs <> nil then
        for I := 0 to AArgs.Count - 1 do
          Args.AddValue(AArgs.ValueAt(I));
      Exit(FHost.ConstructScriptFunction(FBoundTarget, Args));
    finally
      Args.Free;
    end;
  end;
  ProtoVal := Get('prototype');
  if ProtoVal is TJSObject then
    Obj := FHeap.NewObject(TJSObject(ProtoVal))
  else
    Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  if FFunctionKind = jfkNative then
  begin
    OldConstructing := FHeap.NativeConstructing;
    FHeap.NativeConstructing := True;
    try
      Result := Call(Obj, AArgs);
    finally
      FHeap.NativeConstructing := OldConstructing;
    end;
  end
  else
    Result := Call(Obj, AArgs);
  if not Result.IsObject then
    Result := Obj;
end;

constructor TJSArray.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const AClassName: UnicodeString);
begin
  inherited Create(AHeap, APrototype, AClassName);
  FObjFlags := FObjFlags or jofIsArray;
  FLength := 0;
  FLengthWritable := True;
  FDense := True;
  FElements := nil;
end;

destructor TJSArray.Destroy;
begin
  if FElements <> nil then
    Heap.NoteMemory(-Int64(FElements.Count) * SizeOf(Pointer));
  FElements.Free;
  inherited Destroy;
end;

// Dense -> sparse: переносим существующие элементы в property map. Holes
// остаются отсутствующими свойствами, length не меняется.
// EN: Dense -> sparse: move existing elements to property map. Holes remain absent properties, length
// EN: does not change.
procedure TJSArray.MaterializeElements;
var
  I: Integer;
  V: TJSValue;
begin
  if not FDense then
    Exit;
  if FElements = nil then
  begin
    FDense := False;
    Exit;
  end;
  for I := 0 to FElements.Count - 1 do
  begin
    if I >= FLength then
      Break;
    V := FElements.ValueAt(I);
    if V <> nil then
      FProperties.Put(TJSProperty.CreateData(
        UnicodeString(IntToStr(I)), V, True, True, True));
  end;
  Heap.NoteMemory(-Int64(FElements.Count) * SizeOf(Pointer));
  FElements.Free;
  FElements := nil;
  FDense := False;
end;

// Используется TJSArguments: arguments имеет собственные mapped-индексы и
// не должен попадать в dense-путь TJSArray.
// EN: Used by TJSArguments: arguments has its own mapped indices and must not go through TJSArray
// EN: dense path.
procedure TJSArray.DisableDenseStorage;
begin
  MaterializeElements;
  FDense := False;
end;

// Проверяет, что dense fast-path не обходит proxy/typed-array exotic и
// индексные свойства в цепочке прототипов.
// EN: Checks that the dense fast path does not bypass proxy/typed-array
// exotics or indexed properties in the prototype chain.
function TJSArray.CanUseDenseFastPath: Boolean;
var
  C: TJSObject;
begin
  Result := False;
  if (not FDense) or (not FExtensible) or (not FLengthWritable) then
    Exit;
  if (FObjFlags and jofIsArray) = 0 then
    Exit;
  C := FPrototype;
  while C <> nil do
  begin
    if (C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed or
      jofIsArguments)) <> 0 then
      Exit;
    if (C is TJSArray) and TJSArray(C).FDense and
      (TJSArray(C).FElements <> nil) and
      (TJSArray(C).FElements.Count > 0) then
      Exit;
    if C.FProperties.IndexPropertyCount > 0 then
      Exit;
    C := C.FPrototype;
  end;
  Result := True;
end;

function TJSArray.DensePush(AValue: TJSValue): Int64;
var
  OldCount: Integer;
begin
  Result := -1;
  if (not CanUseDenseFastPath) or (FLength >= JSDenseArrayMaxLength) then
    Exit;
  if FElements = nil then
    FElements := TJSValueList.Create;
  OldCount := FElements.Count;
  if OldCount < FLength then
  begin
    FElements.Count := FLength;
    Heap.NoteMemory(Int64(FLength - OldCount) * SizeOf(Pointer));
  end
  else if OldCount > FLength then
  begin
    Heap.NoteMemory(-Int64(OldCount - FLength) * SizeOf(Pointer));
    FElements.Count := FLength;
  end;
  FElements.AddValue(AValue);
  Heap.NoteMemory(SizeOf(Pointer));
  Inc(FLength);
  Result := FLength;
end;

function TJSArray.DensePop(out AValue: TJSValue): Boolean;
begin
  AValue := Heap.Undefined;
  if (not CanUseDenseFastPath) or (FLength <= 0) then
    Exit(False);
  if (FElements <> nil) and (FElements.Count > FLength) then
  begin
    Heap.NoteMemory(-Int64(FElements.Count - FLength) * SizeOf(Pointer));
    FElements.Count := FLength;
  end;
  if (FElements <> nil) and (FElements.Count = FLength) then
  begin
    AValue := FElements.ValueAt(FElements.Count - 1);
    if AValue = nil then
      AValue := Heap.Undefined;
    FElements.SetValueAt(FElements.Count - 1, nil);
    FElements.Count := FElements.Count - 1;
    Heap.NoteMemory(-SizeOf(Pointer));
  end;
  Dec(FLength);
  Result := True;
end;

function TJSArray.DenseShift(out AValue: TJSValue): Boolean;
var
  Cnt: Integer;
begin
  AValue := Heap.Undefined;
  if (not CanUseDenseFastPath) or (FLength <= 0) then
    Exit(False);
  if FElements <> nil then
  begin
    Cnt := FElements.Count;
    if Cnt > FLength then
    begin
      Heap.NoteMemory(-Int64(Cnt - FLength) * SizeOf(Pointer));
      FElements.Count := FLength;
      Cnt := FLength;
    end;
    if Cnt > 0 then
    begin
      AValue := FElements.ValueAt(0);
      if AValue = nil then
        AValue := Heap.Undefined;
      if Cnt > 1 then
        System.Move(FElements.List^[1], FElements.List^[0],
          (Cnt - 1) * SizeOf(Pointer));
      FElements.SetValueAt(Cnt - 1, nil);
      FElements.Count := Cnt - 1;
      Heap.NoteMemory(-SizeOf(Pointer));
    end;
  end;
  Dec(FLength);
  Result := True;
end;

function TJSArray.DenseUnshift(AArgs: TJSValueList;
  out ANewLen: Int64): Boolean;
var
  OldCount, NewCount, I: Integer;
begin
  ANewLen := FLength;
  if (not CanUseDenseFastPath) or (AArgs = nil) or
    (FLength + AArgs.Count >= JSDenseArrayMaxLength) then
    Exit(False);
  if AArgs.Count = 0 then
    Exit(True);
  if FElements = nil then
    FElements := TJSValueList.Create;
  OldCount := FElements.Count;
  if OldCount < FLength then
  begin
    FElements.Count := FLength;
    Heap.NoteMemory(Int64(FLength - OldCount) * SizeOf(Pointer));
  end
  else if OldCount > FLength then
  begin
    Heap.NoteMemory(-Int64(OldCount - FLength) * SizeOf(Pointer));
    FElements.Count := FLength;
  end;
  NewCount := FLength + AArgs.Count;
  FElements.Count := NewCount;
  Heap.NoteMemory(Int64(AArgs.Count) * SizeOf(Pointer));
  if FLength > 0 then
    System.Move(FElements.List^[0], FElements.List^[AArgs.Count],
      FLength * SizeOf(Pointer));
  for I := 0 to AArgs.Count - 1 do
    FElements.SetValueAt(I, AArgs.ValueAt(I));
  FLength := FLength + AArgs.Count;
  ANewLen := FLength;
  Result := True;
end;

function TJSBuiltinIterator.IsCanonicalNext(const AMethod: TJSValue): Boolean;
begin
  Result := (CanonicalNext <> nil) and (AMethod = CanonicalNext);
end;

procedure TJSBuiltinIterator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if CanonicalNext <> nil then
    AHeap.MarkValue(CanonicalNext);
end;

constructor TJSArrayIterator.Create(AHeap: TJSHeap; const ATarget: TJSValue;
  AKind: TJSArrayIterationKind);
begin
  inherited Create(AHeap, AHeap.ObjectPrototype, 'Array Iterator');
  CanonicalNext := nil;
  Target := ATarget;
  Index := 0;
  Done := False;
  IterKind := AKind;
  StringCodePoints := False;
end;

// Прямой шаг Array/String iterator без создания result-объекта. Повторяет
// семантику ArrayIteratorNext: индекс читается до Get(length), дыры дают
// undefined, typed array проверяет bounds, строки учитывают code points.
// EN: Direct Array/String iterator step without allocating a result object.
// Mirrors ArrayIteratorNext: reads the index before Get(length), holes yield
// undefined, typed arrays check bounds, strings honor code points.
function TJSArrayIterator.TryStepDirect(AHeap: TJSHeap;
  out ADone: Boolean; out AValue: TJSValue): Boolean;
var
  V, Key: TJSValue;
  Len, Cur: Int64;
  Pair: TJSArray;
  Step: Integer;
begin
  Result := True;
  V := AHeap.Undefined;
  if not Done then
  begin
    // Индекс читается до Get(length): getter может рекурсивно вызвать next.
    // EN: The index is read before Get(length): the getter may re-enter next.
    Cur := Index;
    Len := 0;
    if Target.IsString then
      Len := Length(Target.StringValue)
    else if Target.IsObject then
    begin
      if TJSObject(Target).IteratorOutOfBounds then
        raise EJSThrow.Create('TypeError: typed array is out of bounds', nil, 0, 0);
      Len := TJSObject(Target).IteratorLength;
    end;
    if Cur >= Len then
      Done := True
    else
    begin
      Step := 1;
      if IterKind = aikKeys then
        V := AHeap.NewNumber(Cur)
      else if IterKind = aikEntries then
      begin
        Key := AHeap.NewNumber(Cur);
        if Target.IsString then
          V := AHeap.NewString(Copy(Target.StringValue, Cur + 1, 1))
        else if TJSObject(Target).IsIntegerIndexedObject then
        begin
          // Typed array сохраняет HasProperty-проверку (bounds/integer-indexed).
          // EN: Typed arrays keep the HasProperty check (bounds/integer-indexed).
          if TJSObject(Target).HasProperty(IntToStr(Cur)) then
            V := TJSObject(Target).Get(IntToStr(Cur));
        end
        else
          // 23.1.5.2.1: entries делает Get(O, ToString(index)) без HasProperty;
          // дыры дают undefined, но observable get вызывается.
          // EN: 23.1.5.2.1: entries does Get(O, ToString(index)) without
          // HasProperty; holes yield undefined but the observable get runs.
          V := TJSObject(Target).Get(IntToStr(Cur));
        Pair := AHeap.NewArray(AHeap.ArrayPrototype);
        Pair.Put('0', Key, False);
        Pair.Put('1', V, False);
        Pair.SetLengthValue(AHeap.NewNumber(2));
        V := Pair;
      end
      else if Target.IsString and StringCodePoints then
      begin
        // String iterator выдаёт code points, а не отдельные UTF-16 units.
        // EN: String iterator yields code points, not individual UTF-16 units.
        if (Cur + 1 < Len) and
          (Ord(Target.StringValue[Cur + 1]) >= $D800) and
          (Ord(Target.StringValue[Cur + 1]) <= $DBFF) and
          (Ord(Target.StringValue[Cur + 2]) >= $DC00) and
          (Ord(Target.StringValue[Cur + 2]) <= $DFFF) then
        begin
          V := AHeap.NewString(Copy(Target.StringValue, Cur + 1, 2));
          Step := 2;
        end
        else
          V := AHeap.NewString(Copy(Target.StringValue, Cur + 1, 1));
      end
      else if Target.IsString then
      begin
        // Generic Array values/iterator по строке: code units, не code points.
        // EN: Generic Array values/iterator over a string: code units, not code points.
        V := AHeap.NewString(Copy(Target.StringValue, Cur + 1, 1));
      end
      else if TJSObject(Target).IsIntegerIndexedObject then
      begin
        // Typed array сохраняет HasProperty-проверку (bounds/integer-indexed).
        // EN: Typed arrays keep the HasProperty check (bounds/integer-indexed).
        if TJSObject(Target).HasProperty(IntToStr(Cur)) then
          V := TJSObject(Target).Get(IntToStr(Cur));
      end
      else
        // 23.1.5.2.1: values делает Get(O, ToString(index)) без HasProperty.
        // EN: 23.1.5.2.1: values does Get(O, ToString(index)) without HasProperty.
        V := TJSObject(Target).Get(IntToStr(Cur));
      Index := Cur + Step;
    end;
  end;
  ADone := Done;
  AValue := V;
end;

procedure TJSArrayIterator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if Target <> nil then
    AHeap.MarkValue(Target);
end;

// Возвращает iterator для Array/String/array-like по внутреннему Symbol.iterator.
// EN: Returns iterator for Array/String/array-like by internal Symbol.iterator.
function TJSHeap.NewArrayIterator(const ATarget: TJSValue): TJSObject;
begin
  Result := NewArrayIteratorEx(ATarget, aikValues);
end;

procedure TJSHeap.EnsureArrayIteratorPrototypes;
var
  BaseProto: TJSObject;
begin
  // Создаются лениво: NewNativeFunction требует уже готовый
  // Function.prototype, которого нет в момент TJSHeap.Create.
  // EN: Created lazily: NewNativeFunction needs Function.prototype, which is
  // EN: not available during TJSHeap.Create.
  if (FCurrentRealm = nil) or (FCurrentRealm.ArrayIteratorPrototype <> nil) then
    Exit;
  if FCurrentRealm.IteratorPrototype <> nil then
    BaseProto := FCurrentRealm.IteratorPrototype
  else
    BaseProto := FCurrentRealm.ObjectPrototype;
  FCurrentRealm.ArrayIteratorPrototype := NewObject(BaseProto);
  FCurrentRealm.ArrayIteratorPrototype.DefineDataProperty(
    FSymbolToStringTag.StringValue, NewString('Array Iterator'), False, False,
    True);
  FCurrentRealm.ArrayIteratorNextFunction :=
    NewNativeFunction('next', 0, @ArrayIteratorNext, nil);
  FCurrentRealm.ArrayIteratorPrototype.DefineDataProperty('next',
    FCurrentRealm.ArrayIteratorNextFunction, True, False, True);
  FCurrentRealm.ArrayIteratorPrototype.DefineDataProperty(
    FSymbolIterator.StringValue,
    NewNativeFunction('[Symbol.iterator]', 0, @ArrayIteratorSelf, nil),
    True, False, True);
  FCurrentRealm.StringIteratorPrototype := NewObject(BaseProto);
  FCurrentRealm.StringIteratorPrototype.DefineDataProperty(
    FSymbolToStringTag.StringValue, NewString('String Iterator'), False, False,
    True);
  FCurrentRealm.StringIteratorNextFunction :=
    NewNativeFunction('next', 0, @ArrayIteratorNext, nil);
  FCurrentRealm.StringIteratorPrototype.DefineDataProperty('next',
    FCurrentRealm.StringIteratorNextFunction, True, False, True);
  FCurrentRealm.StringIteratorPrototype.DefineDataProperty(
    FSymbolIterator.StringValue,
    NewNativeFunction('[Symbol.iterator]', 0, @ArrayIteratorSelf, nil),
    True, False, True);
end;

function TJSHeap.NewArrayIteratorEx(const ATarget: TJSValue;
  AKind: TJSArrayIterationKind; AStringCodePoints: Boolean): TJSObject;
var
  Iter: TJSArrayIterator;
begin
  EnsureArrayIteratorPrototypes;
  Iter := TJSArrayIterator.Create(Self, ATarget, AKind);
  Iter.StringCodePoints := AStringCodePoints;
  if AStringCodePoints then
  begin
    Iter.Prototype := FCurrentRealm.StringIteratorPrototype;
    Iter.CanonicalNext := FCurrentRealm.StringIteratorNextFunction;
  end
  else
  begin
    Iter.Prototype := FCurrentRealm.ArrayIteratorPrototype;
    Iter.CanonicalNext := FCurrentRealm.ArrayIteratorNextFunction;
  end;
  Register(Iter);
  Result := Iter;
end;

function TJSHeap.ArrayIteratorMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: cannot iterate null/undefined', nil, 0, 0);
  Result := NewArrayIterator(AThis);
end;

// String.prototype[Symbol.iterator] выдаёт code points, а не code units;
// Array.prototype[Symbol.iterator]/values остаются generic по индексам.
// EN: String.prototype[Symbol.iterator] yields code points, not code units;
// EN: Array.prototype[Symbol.iterator]/values remain generic by index.
function TJSHeap.NewStringIterator(const ATarget: TJSValue): TJSObject;
begin
  Result := NewArrayIteratorEx(ATarget, aikValues, True);
end;

function TJSHeap.StringIteratorMethod(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
begin
  if AThis.IsUndefined or AThis.IsNull then
    raise EJSThrow.Create('TypeError: cannot iterate null/undefined', nil, 0, 0);
  S := AThis.ToString;
  Result := NewStringIterator(NewString(S));
end;

function TJSHeap.ArrayIteratorSelf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

function TJSHeap.ArrayIteratorNext(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Iter: TJSArrayIterator;
  V: TJSValue;
  Done: Boolean;
  Res: TJSObject;
begin
  if not (AThis is TJSArrayIterator) then
    raise EJSThrow.Create('TypeError: Array Iterator next on incompatible receiver',
      nil, 0, 0);
  Iter := TJSArrayIterator(AThis);
  Iter.TryStepDirect(Self, Done, V);
  Res := NewObject(ObjectPrototype);
  Res.DefineDataProperty('value', V, True, True, True);
  Res.DefineDataProperty('done', NewBoolean(Done), True, True, True);
  Result := Res;
end;

function TJSArray.Get(const AName: UnicodeString): TJSValue;
var
  Index: Int64;
begin
  if AName = 'length' then
    Exit(FHeap.NewNumber(FLength));
  if FDense and JSArrayIndex(AName, Index) and (FElements <> nil) and
    (Index >= 0) and (Index < FElements.Count) then
  begin
    Result := FElements.ValueAt(Index);
    if Result <> nil then
      Exit;
  end;
  Result := inherited Get(AName);
end;

function TJSArray.GetIndex(AIndex: Int64): TJSValue;
begin
  if FDense and (AIndex >= 0) and (AIndex < JSDenseArrayMaxLength) and
    (FElements <> nil) and (AIndex < FElements.Count) then
  begin
    Result := FElements.ValueAt(AIndex);
    if Result <> nil then
      Exit;
  end;
  Result := inherited Get(UnicodeString(IntToStr(AIndex)));
end;

procedure TJSArray.Put(const AName: UnicodeString; AValue: TJSValue;
  AThrow: Boolean);
var
  Index: Int64;
  C: TJSObject;
  P: TJSProperty;
begin
  if AName = 'length' then
  begin
    ArraySetLength(AValue, AThrow);
    Exit;
  end;
  if JSArrayIndex(AName, Index) then
  begin
    // Собственный accessor/descriptor важнее inherited при assignment.
    // EN: An own accessor/descriptor wins over an inherited one on assignment.
    if FProperties.Find(AName) <> nil then
    begin
      inherited Put(AName, AValue, AThrow);
      Exit;
    end;
    if FDense then
    begin
      // Сначала проверяем цепочку прототипов: proxy/integer-indexed exotic
      // должны получить [[Set]] сами, а inherited accessor/non-writable
      // свойство блокирует создание dense-элемента.
      // EN: Walk the prototype chain first: proxy/integer-indexed exotics must
      // EN: receive [[Set]] themselves, and an inherited accessor/non-writable
      // EN: property blocks dense-element creation.
      C := FPrototype;
      while C <> nil do
      begin
        if (C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed)) <> 0 then
        begin
          C.SetWithReceiver(AName, AValue, Self, AThrow);
          Exit;
        end;
        P := C.FProperties.Find(AName);
        if P <> nil then
          Break;
        C := C.GetPrototypeForTraversal;
      end;
      if C = nil then
        PutIndex(Index, AValue, AThrow)
      else
      begin
        inherited Put(AName, AValue, AThrow);
        if (GetOwnProperty(AName) <> nil) and (Index >= FLength) then
          FLength := Index + 1;
      end;
    end
    else
    begin
      // Существующий индекс может быть accessor-свойством (defineProperty):
      // обычный Put соблюдает дескриптор и вызывает setter.
      // EN: Existing index may be an accessor property (defineProperty): ordinary Put respects descriptor
      // EN: and calls setter.
      if GetOwnProperty(AName) <> nil then
      begin
        inherited Put(AName, AValue, AThrow);
        Exit;
      end;
      inherited Put(AName, AValue, AThrow);
      if (GetOwnProperty(AName) <> nil) and (Index >= FLength) then
        FLength := Index + 1;
    end;
    Exit;
  end;
  // Неиндексное свойство после dense-элементов materialize-им, чтобы
  // сохранить порядок индексов перед строковыми свойствами.
  // EN: Non-index property after dense elements forces materialization to preserve index order before
  // EN: string properties.
  if FDense and (FElements <> nil) and (FElements.Count > 0) then
    MaterializeElements;
  inherited Put(AName, AValue, AThrow);
end;

function TJSArray.SetWithReceiver(const AName: UnicodeString; AValue: TJSValue;
  const AReceiver: TJSValue; AThrow: Boolean): Boolean;
var
  Existing: TJSProperty;
  Recv: TJSObject;
begin
  // Array-exotic length применяется только к настоящим Array (IsArrayObject),
  // а не к TJSArguments: у arguments length — обычное data-свойство.
  // EN: Array-exotic length applies only to real Arrays (IsArrayObject), not
  // to TJSArguments: arguments.length is an ordinary data property.
  if IsArrayObject and (AName = 'length') then
  begin
    if AReceiver.IsObject and (TJSObject(AReceiver) = Self) then
      Exit(ArraySetLength(AValue, AThrow));
    if not FLengthWritable then
    begin
      if AThrow then
        raise EJSThrow.Create('TypeError: array length is read-only', nil, 0, 0);
      Exit(False);
    end;
    if not AReceiver.IsObject then
    begin
      if AThrow then
        raise EJSThrow.Create('TypeError: invalid assignment receiver', nil, 0, 0);
      Exit(False);
    end;
    Recv := TJSObject(AReceiver);
    if Recv is TJSArray then
      Exit(TJSArray(Recv).ArraySetLength(AValue, AThrow));
    Existing := Recv.GetOwnProperty('length');
    if Existing <> nil then
    begin
      if Existing.Kind = jpkAccessor then
      begin
        if Existing.Setter is TJSFunction then
        begin
          CallJSFunction(Existing.Setter, AReceiver, AValue, True);
          Exit(True);
        end;
        if AThrow then
          raise EJSThrow.Create('TypeError: property has no setter', nil, 0, 0);
        Exit(False);
      end;
      if not Existing.Writable then
      begin
        if AThrow then
          raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
        Exit(False);
      end;
      Result := Recv.DefineDataPropertyEx('length', AValue, True,
        Existing.Writable, True, Existing.Enumerable, True,
        Existing.Configurable, True);
    end
    else
      Result := Recv.DefineDataPropertyEx('length', AValue, True, True, True,
        True, True, True, True);
    if (not Result) and AThrow then
      raise EJSThrow.Create('TypeError: cannot create receiver property', nil,
        0, 0);
    Exit;
  end;
  Result := inherited SetWithReceiver(AName, AValue, AReceiver, AThrow);
end;

procedure TJSArray.PutIndex(AIndex: Int64; AValue: TJSValue;
  AThrow: Boolean);
var
  Name: UnicodeString;
  Fallback: Boolean;
  OldCount: Integer;
  C: TJSObject;
  P: TJSProperty;
begin
  Name := UnicodeString(IntToStr(AIndex));
  // Собственный accessor хранится в property map и должен получить Put раньше
  // inherited/dense логики.
  // EN: An own accessor lives in the property map and must receive Put before
  // EN: inherited/dense logic.
  if FProperties.Find(Name) <> nil then
  begin
    inherited Put(Name, AValue, AThrow);
    Exit;
  end;
  if AIndex >= 0 then
  begin
    // Для нового/дырявого слота OrdinarySet сначала идёт по цепочке
    // прототипов: proxy и integer-indexed exotic получают [[Set]] сами, а
    // inherited accessor/non-writable блокирует создание элемента.
    // EN: For a new/hole slot OrdinarySet walks the prototype chain first:
    // EN: proxy and integer-indexed exotics receive [[Set]] themselves, while
    // EN: an inherited accessor/non-writable blocks element creation.
    if (AIndex >= FLength) or (FElements = nil) or
      (AIndex >= FElements.Count) or (FElements.ValueAt(AIndex) = nil) then
    begin
      C := FPrototype;
      while C <> nil do
      begin
        if (C.FObjFlags and (jofIsProxy or jofIsIntegerIndexed)) <> 0 then
        begin
          C.SetWithReceiver(Name, AValue, Self, AThrow);
          Exit;
        end;
        P := C.GetOwnProperty(Name);
        if P <> nil then
        begin
          if P.Kind = jpkAccessor then
          begin
            if P.Setter is TJSFunction then
              CallJSFunction(P.Setter, Self, AValue, True)
            else if AThrow then
              raise EJSThrow.Create('TypeError: property has no setter', nil, 0, 0);
            Exit;
          end;
          if not P.Writable then
          begin
            if AThrow then
              raise EJSThrow.Create('TypeError: property is read-only', nil, 0, 0);
            Exit;
          end;
          Break;
        end;
        C := C.GetPrototypeForTraversal;
      end;
    end;
  end;
  Fallback := (not FDense) or (AIndex < 0) or
    (AIndex >= JSDenseArrayMaxLength);
  if not Fallback then
  begin
    if FElements = nil then
      FElements := TJSValueList.Create;
    if not FExtensible then
    begin
      if AIndex >= FElements.Count then
        Fallback := True
      else if FElements.ValueAt(AIndex) = nil then
        Fallback := True;
    end;
  end;
  if Fallback then
  begin
    MaterializeElements;
    Name := UnicodeString(IntToStr(AIndex));
    inherited Put(Name, AValue, AThrow);
    if (GetOwnProperty(Name) <> nil) and (AIndex >= FLength) then
      FLength := AIndex + 1;
    Exit;
  end;
  if AIndex >= FElements.Count then
  begin
    OldCount := FElements.Count;
    Heap.NoteMemory(Int64(AIndex + 1 - OldCount) * SizeOf(Pointer));
    FElements.Count := AIndex + 1;
  end;
  FElements.SetValueAt(AIndex, AValue);
  if AIndex >= FLength then
    FLength := AIndex + 1;
end;

// Проверка собственного dense-индекса для поиска по цепочке прототипов.
// EN: Check own dense index for prototype-chain lookup.
function TJSArray.TryGetDenseIndex(const AName: UnicodeString;
  out AValue: TJSValue): Boolean;
var
  Index: Int64;
begin
  AValue := nil;
  if not FDense then
    Exit(False);
  if not JSArrayIndex(AName, Index) then
    Exit(False);
  if (FElements = nil) or (Index < 0) or (Index >= FElements.Count) then
    Exit(False);
  AValue := FElements.ValueAt(Index);
  Result := AValue <> nil;
end;

function TJSArray.GetOwnProperty(const AName: UnicodeString): TJSProperty;
var
  Index: Int64;
begin
  if FDense and JSArrayIndex(AName, Index) then
    MaterializeElements;
  Result := inherited GetOwnProperty(AName);
end;

function TJSArray.GetProperties: TJSPropertyMap;
begin
  MaterializeElements;
  Result := FProperties;
end;

// Array exotic: индексы по возрастанию, затем length, затем остальные строки
// и символы в порядке создания.
// EN: Array exotic: indices ascending, then length, then the remaining strings
// EN: and symbols in creation order.
procedure TJSArray.CollectOwnKeys(AList: TJSStringList);
var
  I: Integer;
  P: TJSProperty;
  Idx: Int64;
begin
  // Не-Array наследники (TJSArguments) используют OrdinaryOwnPropertyKeys:
  // иначе 'length' попадёт в список дважды.
  // EN: Non-Array subclasses (TJSArguments) use OrdinaryOwnPropertyKeys;
  // otherwise 'length' would appear twice in the list.
  if not IsArrayObject then
  begin
    inherited CollectOwnKeys(AList);
    Exit;
  end;
  MaterializeElements;
  AppendSortedIndexProperties(FProperties, AList);
  AList.AddName('length');
  for I := 0 to FProperties.Count - 1 do
  begin
    P := FProperties.PropAt(I);
    if (not JSArrayIndex(P.Name, Idx)) and (not JSIsSymbolKey(P.Name)) and
      (not JSIsPrivateKey(P.Name)) then
      AList.AddName(P.Name);
  end;
  for I := 0 to FProperties.Count - 1 do
  begin
    P := FProperties.PropAt(I);
    if JSIsSymbolKey(P.Name) then
      AList.AddName(P.Name);
  end;
end;

function TJSArray.DefineDataProperty(const AName: UnicodeString;
  AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
var
  Index: Int64;
begin
  if FDense and (JSArrayIndex(AName, Index) or
    ((FElements <> nil) and (FElements.Count > 0))) then
    MaterializeElements;
  Result := inherited DefineDataProperty(AName, AValue, AWritable,
    AEnumerable, AConfigurable);
end;

// Служебное свойство result-объекта: не materialize-ит dense-элементы.
// EN: Result-object metadata property: does not materialize dense elements.
function TJSArray.DefineDataPropertyNoMaterialize(const AName: UnicodeString;
  AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
begin
  Result := inherited DefineDataProperty(AName, AValue, AWritable,
    AEnumerable, AConfigurable);
end;

function TJSArray.DefineAccessorProperty(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
var
  Index: Int64;
begin
  if FDense and (JSArrayIndex(AName, Index) or
    ((FElements <> nil) and (FElements.Count > 0))) then
    MaterializeElements;
  Result := inherited DefineAccessorProperty(AName, AGetter, ASetter,
    AEnumerable, AConfigurable);
end;

// Частичный [[DefineOwnProperty]] массива: dense-materialization, exotic
// length и рост length при определении индекса. Такой путь использует
// Proxy-forwarding и Reflect.defineProperty с неполным дескриптором.
// EN: Partial array [[DefineOwnProperty]]: dense materialization, exotic
// EN: length and length growth when an index is defined. Used by Proxy
// EN: forwarding and Reflect.defineProperty with an incomplete descriptor.
function TJSArray.DefineDataPropertyEx(const AName: UnicodeString;
  AValue: TJSValue; AHasValue, AWritable, AHasWritable, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  Index: Int64;
begin
  // Exotic-обработка length только для настоящих Array; у TJSArguments
  // length обновляется обычным inherited-путём в FProperties.
  // EN: Exotic length handling only for real Arrays; TJSArguments updates
  // length through the ordinary inherited path in FProperties.
  if IsArrayObject and (AName = 'length') then
  begin
    if AHasConfigurable and AConfigurable then
      Exit(False);
    if AHasEnumerable and AEnumerable then
      Exit(False);
    if AHasValue then
    begin
      if not ArraySetLength(AValue, False) then
      begin
        if AHasWritable and (not AWritable) then
          FLengthWritable := False;
        Exit(False);
      end;
    end;
    if AHasWritable then
    begin
      if AWritable and (not FLengthWritable) then
        Exit(False);
      FLengthWritable := AWritable;
    end;
    Exit(True);
  end;
  if FDense and (JSArrayIndex(AName, Index) or
    ((FElements <> nil) and (FElements.Count > 0))) then
    MaterializeElements;
  if JSArrayIndex(AName, Index) and (Index >= FLength) and
    (not FLengthWritable) then
    Exit(False);
  Result := inherited DefineDataPropertyEx(AName, AValue, AHasValue, AWritable,
    AHasWritable, AEnumerable, AHasEnumerable, AConfigurable, AHasConfigurable);
  if Result and JSArrayIndex(AName, Index) and (Index >= FLength) then
    FLength := Index + 1;
end;

function TJSArray.DefineAccessorPropertyEx(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
var
  Index: Int64;
begin
  if IsArrayObject and (AName = 'length') then
  begin
    if AHasGetter or AHasSetter then
      Exit(False);
    if AHasConfigurable and AConfigurable then
      Exit(False);
    if AHasEnumerable and AEnumerable then
      Exit(False);
    Exit(True);
  end;
  if FDense and (JSArrayIndex(AName, Index) or
    ((FElements <> nil) and (FElements.Count > 0))) then
    MaterializeElements;
  Result := inherited DefineAccessorPropertyEx(AName, AGetter, ASetter,
    AHasGetter, AHasSetter, AEnumerable, AHasEnumerable, AConfigurable,
    AHasConfigurable);
end;

procedure TJSArray.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
  V: TJSValue;
begin
  if FDense and (FElements <> nil) then
    for I := 0 to FElements.Count - 1 do
    begin
      V := FElements.ValueAt(I);
      if V <> nil then
        AHeap.MarkValue(V);
    end;
  inherited TraceChildren(AHeap);
end;

function TJSArray.IsArrayObject: Boolean;
begin
  Result := True;
end;

function TJSArray.HasProperty(const AName: UnicodeString): Boolean;
var
  Index: Int64;
begin
  if IsArrayObject and (AName = 'length') then
    Exit(True);
  if FDense and JSArrayIndex(AName, Index) and (FElements <> nil) and
    (Index >= 0) and (Index < FElements.Count) and
    (FElements.ValueAt(Index) <> nil) then
    Exit(True);
  Result := inherited HasProperty(AName);
end;

function TJSArray.DeleteProperty(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
var
  Index: Int64;
begin
  if IsArrayObject and (AName = 'length') then
  begin
    if AThrow then
      raise EJSThrow.Create('TypeError: cannot delete array length', nil, 0, 0);
    Exit(False);
  end;
  if FDense and JSArrayIndex(AName, Index) then
  begin
    if (FElements <> nil) and (Index >= 0) and
      (Index < FElements.Count) then
      FElements.SetValueAt(Index, nil);
    Exit(True);
  end;
  Result := inherited DeleteProperty(AName, AThrow);
end;

// ES5 ToUint32: модульная редукция без переполнения Cardinal/Int64 на
// огромных конечных double.
// EN: ES5 ToUint32: modular reduction without Cardinal/Int64 overflow on huge
// EN: finite doubles.
function JSArrayToUint32(N: Double): Cardinal;
var
  AbsN, Q, R: Double;
  I: Int64;
begin
  if IsNaN(N) or IsInfinite(N) or (N = 0) then
    Exit(0);
  AbsN := Abs(N);
  // При |N| >= 2^84 шаг представимых double >= 2^32, остаток всегда 0.
  // EN: At |N| >= 2^84 the double spacing is >= 2^32, so the remainder is 0.
  if AbsN >= 1.9342813113834067e25 then
    Exit(0);
  if AbsN < 9223372036854775808.0 then
  begin
    I := Trunc(N);
    if I >= 0 then
      Result := Cardinal(I mod 4294967296)
    else
    begin
      I := I mod 4294967296;
      if I < 0 then
        I := I + 4294967296;
      Result := Cardinal(I);
    end;
  end
  else
  begin
    Q := Trunc(AbsN / 4294967296.0);
    R := AbsN - Q * 4294967296.0;
    if R < 0 then
      R := 0;
    if R >= 4294967296.0 then
      R := R - 4294967296.0;
    Result := Cardinal(Trunc(R));
    if (N < 0) and (Result <> 0) then
      Result := Cardinal(4294967296 - Int64(Result));
  end;
end;

// ES5 ArraySetLength: при уменьшении идём от старших индексов вниз. Если
// встречается non-configurable индекс, удаляются только элементы выше него,
// length фиксируется на badIndex+1, затем AThrow решает — бросить TypeError.
// EN: ES5 ArraySetLength: when shrinking go from higher indices down. If a non-configurable index is
// EN: found, only elements above it are deleted, length is fixed to badIndex+1, then AThrow decides
// EN: whether to throw TypeError.
function TJSArray.ApplyArrayLength(ANewLen: Int64;
  AThrow: Boolean): Boolean;
var
  BadIndex, Index: Int64;
  I: Integer;
  P: TJSProperty;
begin
  Result := True;
  if FDense then
  begin
    if (ANewLen < FLength) and (FElements <> nil) and
      (FElements.Count > ANewLen) then
    begin
      Heap.NoteMemory(-Int64(FElements.Count - ANewLen) * SizeOf(Pointer));
      FElements.Count := ANewLen;
    end;
    FLength := ANewLen;
    Exit;
  end;
  if ANewLen >= FLength then
  begin
    FLength := ANewLen;
    Exit;
  end;

  BadIndex := -1;
  for I := 0 to FProperties.Count - 1 do
  begin
    P := FProperties.PropAt(I);
    if JSArrayIndex(P.Name, Index) and (Index >= ANewLen) and
      (not P.Configurable) and (Index > BadIndex) then
      BadIndex := Index;
  end;

  if BadIndex >= 0 then
  begin
    for I := FProperties.Count - 1 downto 0 do
    begin
      P := FProperties.PropAt(I);
      if JSArrayIndex(P.Name, Index) and (Index > BadIndex) then
        FProperties.Delete(P.Name);
    end;
    FLength := BadIndex + 1;
    Result := False;
    if AThrow then
      raise EJSThrow.Create(
        'TypeError: cannot delete non-configurable array element', nil, 0, 0);
    Exit;
  end;

  for I := FProperties.Count - 1 downto 0 do
  begin
    P := FProperties.PropAt(I);
    if JSArrayIndex(P.Name, Index) and (Index >= ANewLen) then
      FProperties.Delete(P.Name);
  end;
  FLength := ANewLen;
end;

// ArraySetLength: [[Value]] приводится дважды (ToUint32 -> ToNumber, затем
// ToNumber) до проверки текущего дескриптора length.
// EN: ArraySetLength: [[Value]] is coerced twice (ToUint32 -> ToNumber, then
// EN: ToNumber) before checking the current "length" descriptor.
function TJSArray.ArraySetLength(const AValue: TJSValue;
  AThrow: Boolean): Boolean;
var
  N1, N2: Double;
  U: Cardinal;
  NewLen: Int64;
begin
  N1 := AValue.ToNumber;
  N2 := AValue.ToNumber;
  U := JSArrayToUint32(N1);
  if IsNaN(N2) or IsInfinite(N2) or (Double(U) <> N2) then
    raise EJSThrow.Create('RangeError: invalid array length', nil, 0, 0);
  NewLen := Int64(U);
  if NewLen >= FLength then
  begin
    if not FLengthWritable then
    begin
      if NewLen = FLength then
        Exit(True);
      if AThrow then
        raise EJSThrow.Create('TypeError: array length is read-only', nil, 0, 0);
      Exit(False);
    end;
    Result := ApplyArrayLength(NewLen, AThrow);
    Exit;
  end;
  if not FLengthWritable then
  begin
    if AThrow then
      raise EJSThrow.Create('TypeError: array length is read-only', nil, 0, 0);
    Exit(False);
  end;
  Result := ApplyArrayLength(NewLen, AThrow);
end;

procedure TJSArray.SetLengthValue(const AValue: TJSValue; AThrow: Boolean);
begin
  ArraySetLength(AValue, AThrow);
end;

constructor TJSRegExpResult.Create(AHeap: TJSHeap; APrototype: TJSObject;
  AIndex: Integer; const AInput: UnicodeString; AGroups: TJSValue);
begin
  inherited Create(AHeap, APrototype, 'Array');
  FMatchIndex := AIndex;
  FMatchInput := AInput;
  FMatchGroups := AGroups;
  FMaterializedMeta := False;
end;

procedure TJSRegExpResult.MaterializeMeta;
begin
  if FMaterializedMeta then
    Exit;
  MaterializeElements;
  FMaterializedMeta := True;
  TJSArray(Self).DefineDataPropertyNoMaterialize('index',
    Heap.NewNumber(FMatchIndex), True, True, True);
  TJSArray(Self).DefineDataPropertyNoMaterialize('input',
    Heap.NewString(FMatchInput), True, True, True);
  if FMatchGroups <> nil then
    TJSArray(Self).DefineDataPropertyNoMaterialize('groups', FMatchGroups,
      True, True, True)
  else
    TJSArray(Self).DefineDataPropertyNoMaterialize('groups', Heap.Undefined,
      True, True, True);
end;

function TJSRegExpResult.Get(const AName: UnicodeString): TJSValue;
begin
  if not FMaterializedMeta then
  begin
    if AName = 'index' then
      Exit(Heap.NewNumber(FMatchIndex));
    if AName = 'input' then
      Exit(Heap.NewString(FMatchInput));
    if AName = 'groups' then
    begin
      if FMatchGroups <> nil then
        Exit(FMatchGroups);
      Exit(Heap.Undefined);
    end;
  end;
  Result := inherited Get(AName);
end;

function TJSRegExpResult.GetById(ANameId: Integer;
  const AName: UnicodeString): TJSValue;
begin
  if not FMaterializedMeta then
  begin
    if AName = 'index' then
      Exit(Heap.NewNumber(FMatchIndex));
    if AName = 'input' then
      Exit(Heap.NewString(FMatchInput));
    if AName = 'groups' then
    begin
      if FMatchGroups <> nil then
        Exit(FMatchGroups);
      Exit(Heap.Undefined);
    end;
  end;
  Result := inherited GetById(ANameId, AName);
end;

procedure TJSRegExpResult.Put(const AName: UnicodeString; AValue: TJSValue;
  AThrow: Boolean);
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  inherited Put(AName, AValue, AThrow);
end;

procedure TJSRegExpResult.PutById(ANameId: Integer;
  const AName: UnicodeString; AValue: TJSValue; AThrow: Boolean);
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  inherited PutById(ANameId, AName, AValue, AThrow);
end;

function TJSRegExpResult.HasProperty(const AName: UnicodeString): Boolean;
begin
  if (not FMaterializedMeta) and
    ((AName = 'index') or (AName = 'input') or (AName = 'groups')) then
    Exit(True);
  Result := inherited HasProperty(AName);
end;

function TJSRegExpResult.GetOwnProperty(const AName: UnicodeString): TJSProperty;
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  Result := inherited GetOwnProperty(AName);
end;

function TJSRegExpResult.GetProperties: TJSPropertyMap;
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  Result := inherited GetProperties;
end;

procedure TJSRegExpResult.CollectOwnKeys(AList: TJSStringList);
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  inherited CollectOwnKeys(AList);
end;

function TJSRegExpResult.DeleteProperty(const AName: UnicodeString;
  AThrow: Boolean): Boolean;
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  Result := inherited DeleteProperty(AName, AThrow);
end;

function TJSRegExpResult.DefineDataProperty(const AName: UnicodeString;
  AValue: TJSValue; AWritable, AEnumerable, AConfigurable: Boolean): Boolean;
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  Result := inherited DefineDataProperty(AName, AValue, AWritable, AEnumerable,
    AConfigurable);
end;

function TJSRegExpResult.DefineDataPropertyEx(const AName: UnicodeString;
  AValue: TJSValue; AHasValue, AWritable, AHasWritable, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  Result := inherited DefineDataPropertyEx(AName, AValue, AHasValue, AWritable,
    AHasWritable, AEnumerable, AHasEnumerable, AConfigurable, AHasConfigurable);
end;

function TJSRegExpResult.DefineAccessorProperty(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AEnumerable, AConfigurable: Boolean): Boolean;
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  Result := inherited DefineAccessorProperty(AName, AGetter, ASetter,
    AEnumerable, AConfigurable);
end;

function TJSRegExpResult.DefineAccessorPropertyEx(const AName: UnicodeString;
  AGetter, ASetter: TJSValue; AHasGetter, AHasSetter, AEnumerable,
  AHasEnumerable, AConfigurable, AHasConfigurable: Boolean): Boolean;
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  Result := inherited DefineAccessorPropertyEx(AName, AGetter, ASetter,
    AHasGetter, AHasSetter, AEnumerable, AHasEnumerable, AConfigurable,
    AHasConfigurable);
end;

function TJSRegExpResult.PreventExtensions: Boolean;
begin
  if not FMaterializedMeta then
    MaterializeMeta;
  Result := inherited PreventExtensions;
end;

procedure TJSRegExpResult.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if FMatchGroups <> nil then
    AHeap.MarkValue(FMatchGroups);
end;

const
  JSStringListHashThreshold = 32;

function TJSStringBucket.FindEntry(const AName: UnicodeString): TJSStringEntry;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := TJSStringEntry(Items[I]);
    if Result.Name = AName then
      Exit;
  end;
  Result := nil;
end;

constructor TJSStringList.Create;
begin
  inherited Create;
  FBuckets := nil;
  FHashReady := False;
end;

destructor TJSStringList.Destroy;
begin
  Clear;
  inherited Destroy;
end;

// Очистка списка освобождает принадлежащие ему TJSStringEntry и
// инвалидирует ленивый хеш-индекс.
// EN: Clearing releases owned TJSStringEntry items and invalidates the lazy
// hash index.
procedure TJSStringList.Clear;
var
  I: Integer;
begin
  if FBuckets <> nil then
  begin
    for I := 0 to FBuckets.Count - 1 do
      TJSStringBucket(FBuckets[I]).Free;
    FBuckets.Free;
    FBuckets := nil;
  end;
  FHashReady := False;
  for I := 0 to Count - 1 do
    if Items[I] <> nil then
      TJSStringEntry(Items[I]).Free;
  inherited Clear;
end;

procedure TJSStringList.HashAdd(AEntry: TJSStringEntry);
var
  Idx: Integer;
begin
  Idx := Integer(JSHashString(AEntry.Name) mod Cardinal(FBuckets.Count));
  TJSStringBucket(FBuckets[Idx]).Add(Pointer(AEntry));
end;

procedure TJSStringList.BuildHash;
var
  I, BucketCount: Integer;
begin
  BucketCount := 64;
  while BucketCount < Count * 2 do
    BucketCount := BucketCount * 2;
  FBuckets := TList.Create;
  for I := 0 to BucketCount - 1 do
    FBuckets.Add(TJSStringBucket.Create);
  for I := 0 to Count - 1 do
    HashAdd(TJSStringEntry(Items[I]));
  FHashReady := True;
end;

procedure TJSStringList.RehashHash;
var
  NewBuckets: TList;
  I, J, BucketCount: Integer;
  E: TJSStringEntry;
begin
  BucketCount := FBuckets.Count * 2;
  NewBuckets := TList.Create;
  for I := 0 to BucketCount - 1 do
    NewBuckets.Add(TJSStringBucket.Create);
  for I := 0 to Count - 1 do
  begin
    E := TJSStringEntry(Items[I]);
    J := Integer(JSHashString(E.Name) mod Cardinal(BucketCount));
    TJSStringBucket(NewBuckets[J]).Add(Pointer(E));
  end;
  for I := 0 to FBuckets.Count - 1 do
    TJSStringBucket(FBuckets[I]).Free;
  FBuckets.Free;
  FBuckets := NewBuckets;
end;

function TJSStringList.BucketForHash(
  const AName: UnicodeString): TJSStringBucket;
var
  Idx: Integer;
begin
  Idx := Integer(JSHashString(AName) mod Cardinal(FBuckets.Count));
  Result := TJSStringBucket(FBuckets[Idx]);
end;

function TJSStringList.NameAt(AIndex: Integer): UnicodeString;
begin
  Result := TJSStringEntry(List^[AIndex]).Name;
end;

function TJSStringList.AddName(const AName: UnicodeString): Integer;
var
  E: TJSStringEntry;
begin
  E := TJSStringEntry.Create;
  E.Name := AName;
  Result := inherited Add(Pointer(E));
  if FHashReady then
  begin
    HashAdd(E);
    if Count > FBuckets.Count * 2 then
      RehashHash;
  end
  else if Count >= JSStringListHashThreshold then
    BuildHash;
end;

function TJSStringList.HasName(const AName: UnicodeString): Boolean;
var
  I: Integer;
begin
  if FHashReady then
    Exit(BucketForHash(AName).FindEntry(AName) <> nil);
  for I := 0 to Count - 1 do
    if NameAt(I) = AName then
      Exit(True);
  Result := False;
end;

const
  JSBindingIndexThreshold = 8;

function CompareBindingNameId(Item1, Item2: Pointer): Integer;
var
  A, B: TJSBinding;
begin
  A := TJSBinding(Item1);
  B := TJSBinding(Item2);
  if A.NameId < B.NameId then
    Result := -1
  else if A.NameId > B.NameId then
    Result := 1
  else
    Result := 0;
end;

constructor TJSBinding.Create(const AName: UnicodeString; ANameId: Integer;
  AValue: TJSValue; AMutable, AInitialized, ADeletable: Boolean);
begin
  inherited Create;
  Name := AName;
  NameId := ANameId;
  Value := AValue;
  Mutable := AMutable;
  Initialized := AInitialized;
  Deletable := ADeletable;
  SloppySilent := False;
  AliasBinding := nil;
  AliasEnv := nil;
end;

// Alias-цепочка не должна быть циклической; предел защищает от повреждённого
// состояния и даёт понятную внутреннюю ошибку вместо зависания.
// EN: Alias chains must not be cyclic; the limit guards against corrupted
// state and gives an internal error instead of hanging.
function TJSBinding.Deref: TJSBinding;
var
  I: Integer;
begin
  Result := Self;
  I := 0;
  while Result.AliasBinding <> nil do
  begin
    Inc(I);
    if I > 1024 then
      raise EJSInternalError.Create('binding alias cycle');
    Result := Result.AliasBinding;
  end;
end;

constructor TJSBindingList.Create;
begin
  inherited Create;
  FIndex := nil;
end;

destructor TJSBindingList.Destroy;
begin
  FIndex.Free;
  inherited Destroy;
end;

function TJSBindingList.BindingAt(AIndex: Integer): TJSBinding;
begin
  Result := TJSBinding(List^[AIndex]);
end;

function TJSBindingList.IndexLowerBound(AId: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
  P: PPointerList;
begin
  Lo := 0;
  Hi := FIndex.Count;
  P := FIndex.List;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if TJSBinding(P^[Mid]).NameId < AId then
      Lo := Mid + 1
    else
      Hi := Mid;
  end;
  Result := Lo;
end;

// Индекс сортируется по NameId только при переходе через порог, дальше
// поддержание идёт вставкой. Это важно для CreateMutableBinding: он вызывает
// Find перед каждым Add, и ленивая перестройка была бы O(n^2 log n).
// EN: Index is sorted by NameId only when crossing threshold, then maintained by insertion. Important
// EN: for CreateMutableBinding: it calls Find before each Add, and lazy rebuild would be O(n^2 log
// EN: n).
procedure TJSBindingList.BuildIndex;
var
  I: Integer;
begin
  if FIndex = nil then
    FIndex := TList.Create;
  FIndex.Clear;
  for I := 0 to Count - 1 do
    FIndex.Add(Pointer(BindingAt(I)));
  FIndex.Sort(@CompareBindingNameId);
end;

procedure TJSBindingList.InsertIndex(ABinding: TJSBinding);
var
  Pos: Integer;
begin
  Pos := IndexLowerBound(ABinding.NameId);
  FIndex.Insert(Pos, Pointer(ABinding));
end;

function TJSBindingList.FindById(AId: Integer): TJSBinding;
var
  I, Lo: Integer;
  B: TJSBinding;
  P: PPointerList;
begin
  if FIndex = nil then
  begin
    for I := 0 to Count - 1 do
    begin
      Result := BindingAt(I);
      if Result.NameId = AId then
        Exit;
    end;
    Exit(nil);
  end;

  Lo := IndexLowerBound(AId);
  if Lo >= FIndex.Count then
    Exit(nil);
  P := FIndex.List;
  B := TJSBinding(P^[Lo]);
  if B.NameId = AId then
    Result := B
  else
    Result := nil;
end;

function TJSBindingList.Find(const AName: UnicodeString): TJSBinding;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := BindingAt(I);
    if Result.Name = AName then
      Exit;
  end;
  Result := nil;
end;

procedure TJSBindingList.AddBinding(ABinding: TJSBinding);
begin
  inherited Add(Pointer(ABinding));
  if FIndex <> nil then
    InsertIndex(ABinding)
  else if Count >= JSBindingIndexThreshold then
    BuildIndex;
end;

procedure TJSBindingList.RemoveBinding(ABinding: TJSBinding);
var
  I: Integer;
begin
  I := IndexOf(Pointer(ABinding));
  if I >= 0 then
    Delete(I);
  if FIndex <> nil then
    FIndex.Remove(Pointer(ABinding));
  if (FIndex <> nil) and (Count < JSBindingIndexThreshold) then
  begin
    FIndex.Free;
    FIndex := nil;
  end;
end;

constructor TJSEnv.CreateDeclarative(AHeap: TJSHeap; AOuter: TJSEnv);
begin
  inherited Create;
  FHeap := AHeap;
  FOuter := AOuter;
  FKind := jekDeclarative;
  FBindings := TJSBindingList.Create;
  FObject := nil;
  FMark := False;
  FVersion := 0;
  if AHeap <> nil then
  begin
    Inc(AHeap.FNextEnvId);
    FEnvId := AHeap.FNextEnvId;
  end
  else
    FEnvId := 0;
end;

constructor TJSEnv.CreateObjectEnv(AHeap: TJSHeap; AObject: TJSObject;
  AOuter: TJSEnv);
begin
  inherited Create;
  FHeap := AHeap;
  FOuter := AOuter;
  FKind := jekObject;
  FBindings := TJSBindingList.Create;
  FObject := AObject;
  FMark := False;
  FVersion := 0;
  if AHeap <> nil then
  begin
    Inc(AHeap.FNextEnvId);
    FEnvId := AHeap.FNextEnvId;
  end
  else
    FEnvId := 0;
end;

constructor TJSEnv.CreateGlobal(AHeap: TJSHeap; AGlobal: TJSObject);
begin
  inherited Create;
  FHeap := AHeap;
  FOuter := nil;
  FKind := jekGlobal;
  FBindings := TJSBindingList.Create;
  FObject := AGlobal;
  FMark := False;
  FVersion := 0;
  if AHeap <> nil then
  begin
    Inc(AHeap.FNextEnvId);
    FEnvId := AHeap.FNextEnvId;
  end
  else
    FEnvId := 0;
end;

destructor TJSEnv.Destroy;
var
  I: Integer;
begin
  for I := 0 to FBindings.Count - 1 do
  begin
    if FHeap <> nil then
      FHeap.NoteMemory(-(FBindings.BindingAt(I).InstanceSize +
        Length(FBindings.BindingAt(I).Name) * SizeOf(WideChar) + 32));
    FBindings.BindingAt(I).Free;
  end;
  FBindings.Free;
  inherited Destroy;
end;

// Окружение удерживает внешнюю цепочку, объект with/global и значения binding-ов.
// EN: Environment holds outer chain, with/global object, and binding values.
procedure TJSEnv.Trace(AHeap: TJSHeap);
var
  I: Integer;
  B: TJSBinding;
begin
  if FOuter <> nil then
    AHeap.MarkEnv(FOuter);
  if FObject <> nil then
    AHeap.MarkValue(FObject);
  for I := 0 to FBindings.Count - 1 do
  begin
    B := FBindings.BindingAt(I);
    if B.AliasEnv <> nil then
      AHeap.MarkEnv(B.AliasEnv);
    if B.Value <> nil then
      AHeap.MarkValue(B.Value);
  end;
end;

// Object environment binding с учётом Symbol.unscopables (with).
// EN: Object-environment binding lookup honoring Symbol.unscopables (with).
function TJSEnv.ObjectHasBinding(const AName: UnicodeString): Boolean;
var
  U, Blocked: TJSValue;
begin
  if (FObject = nil) or (not FObject.HasProperty(AName)) then
    Exit(False);
  // @@unscopables относится к object environment для with; global env не
  // должен платить за дополнительный Get на каждом разрешении имени.
  // EN: @@unscopables belongs to the with object environment; the global env
  // must not pay an extra Get on every name resolution.
  if FKind <> jekObject then
    Exit(True);
  if (FHeap <> nil) and (FHeap.SymbolUnscopables <> nil) then
  begin
    U := FObject.Get(FHeap.SymbolUnscopables.StringValue);
    if U.IsObject then
    begin
      Blocked := TJSObject(U).Get(AName);
      if Blocked.ToBoolean then
        Exit(False);
    end;
  end;
  Result := True;
end;

function TJSEnv.HasOwnBindingId(AId: Integer): Boolean;
var
  Name: UnicodeString;
begin
  if FObject <> nil then
  begin
    Name := FHeap.Names.NameForId(AId);
    if ObjectHasBinding(Name) then
      Exit(True);
  end;
  Result := FBindings.FindById(AId) <> nil;
end;

function TJSEnv.HasOwnBinding(const AName: UnicodeString): Boolean;
begin
  Result := HasOwnBindingId(FHeap.Names.InternName(AName));
end;

function TJSEnv.HasOwnLexicalBindingId(AId: Integer): Boolean;
begin
  Result := FBindings.FindById(AId) <> nil;
end;

function TJSEnv.HasOwnLexicalBinding(const AName: UnicodeString): Boolean;
begin
  Result := HasOwnLexicalBindingId(FHeap.Names.InternName(AName));
end;

function TJSEnv.BindingCount: Integer;
begin
  Result := FBindings.Count;
end;

function TJSEnv.BindingAt(AIndex: Integer): TJSBinding;
begin
  Result := FBindings.BindingAt(AIndex);
end;

// Разрешение по цепочке Outer с возвратом найденного declarative binding-а.
// Для object-env (global/with) ABinding = nil: вызывающий работает через
// BindingObject. Это убирает повторный Find после ResolveBinding.
// EN: Resolve along Outer chain returning found declarative binding. For object-env (global/with)
// EN: ABinding = nil: caller works via BindingObject. This removes repeated Find after
// EN: ResolveBinding.
function TJSEnv.ResolveBindingEx(AId: Integer;
  out ABinding: TJSBinding): TJSEnv;
var
  E: TJSEnv;
  B: TJSBinding;
  Name: UnicodeString;
begin
  ABinding := nil;
  E := Self;
  while E <> nil do
  begin
    // Declarative bindings самого env (включая внутренние скрытые temps,
    // созданные opDeclareVar внутри with) имеют приоритет и не должны
    // вызывать proxy has-trap объекта with.
    // EN: Declarative bindings of the env itself (including internal hidden
    // temps created by opDeclareVar inside with) take priority and must not
    // trigger the with object's proxy has trap.
    B := E.FBindings.FindById(AId);
    if B <> nil then
    begin
      ABinding := B;
      Exit(E);
    end;
    if E.FObject <> nil then
    begin
      Name := E.FHeap.Names.NameForId(AId);
      if E.ObjectHasBinding(Name) then
        Exit(E);
    end;
    E := E.FOuter;
  end;
  Result := nil;
end;

function TJSEnv.ResolveBindingId(AId: Integer): TJSEnv;
var
  B: TJSBinding;
begin
  Result := ResolveBindingEx(AId, B);
end;

// Ищет глобальное окружение вверх по цепочке Outer. Нужен при создании
// TJSNameReference для неразрешённого имени: после lazy-разрешения ссылка
// должна указывать на глобальный object-env, чтобы последующая запись шла
// в материализованное свойство.
// EN: Finds the global environment walking up Outer. Needed when creating a
// TJSNameReference for an unresolved name: after lazy resolution the reference
// must point to the global object env so subsequent writes target the
// materialized property.
function TJSEnv.FindGlobalEnv: TJSEnv;
var
  E: TJSEnv;
begin
  E := Self;
  while E <> nil do
  begin
    if E.FKind = jekGlobal then
      Exit(E);
    E := E.FOuter;
  end;
  Result := nil;
end;

function TJSEnv.ResolveBinding(const AName: UnicodeString): TJSEnv;
begin
  Result := ResolveBindingId(FHeap.Names.InternName(AName));
end;

// Чтение binding-а с учётом object-env (глобальный объект/with) и
// неинициализированных переменных (TDZ/hoisting).
// EN: Read binding considering object-env (global object/with) and uninitialized variables
// EN: (TDZ/hoisting).
function TJSEnv.GetBindingValueId(AId: Integer; AStrict: Boolean): TJSValue;
var
  E: TJSEnv;
  B: TJSBinding;
  Name: UnicodeString;
  V: TJSValue;
begin
  E := ResolveBindingEx(AId, B);
  if E = nil then
  begin
    Name := FHeap.Names.NameForId(AId);
    // Неизвестное имя — последний шанс дать хосту лениво создать значение;
    // успех материализует свойство глобального объекта. TDZ/with/найденные
    // имена сюда не попадают (E <> nil).
    // EN: Unknown name — the last chance for the host to create a value
    // lazily; success materializes a global property. TDZ/with/found names do
    // not reach here (E <> nil).
    if FHeap.TryResolveUnknownIdentifier(Name, V) then
      Exit(V);
    raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) +
      ' is not defined', nil, 0, 0);
  end;
  if B <> nil then
  begin
    B := B.Deref;
    if not B.Initialized then
    begin
      Name := FHeap.Names.NameForId(AId);
      raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) +
        ' is not defined', nil, 0, 0);
    end;
    Exit(B.Value);
  end;
  if E.FObject <> nil then
  begin
    Name := FHeap.Names.NameForId(AId);
    // Object Environment Record (with): по спеке 9.1.1.2.6 требуется
    // HasProperty перед Get; при исчезнувшем свойстве strict бросает
    // ReferenceError, sloppy возвращает undefined. Global-env fast path
    // остаётся без лишнего observable trap.
    // EN: Object Environment Record (with): spec 9.1.1.2.6 requires
    // HasProperty before Get; a vanished property throws ReferenceError in
    // strict mode and yields undefined in sloppy mode. The global-env fast
    // path stays without an extra observable trap.
    if E.FKind = jekObject then
    begin
      if not E.FObject.HasProperty(Name) then
      begin
        if AStrict then
          raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) +
            ' is not defined', nil, 0, 0);
        Exit(FHeap.Undefined);
      end;
    end;
    Exit(E.FObject.Get(Name));
  end;
  raise EJSInternalError.Create('GetBindingValue: missing binding');
end;

function TJSEnv.GetBindingValue(const AName: UnicodeString;
  AStrict: Boolean): TJSValue;
begin
  Result := GetBindingValueId(FHeap.Names.InternName(AName), AStrict);
end;

// Чтение/запись именно в этом environment record (Reference уже сохранён).
// Нужно для with/eval: повторный ResolveBinding мог бы выбрать другой binding.
// EN: Read/write exactly in this environment record (Reference is already captured). Needed for
// EN: with/eval: repeated ResolveBinding could select another binding.
function TJSEnv.GetResolvedBindingValueId(AId: Integer;
  AStrict: Boolean): TJSValue;
var
  B: TJSBinding;
  Name: UnicodeString;
begin
  if FObject <> nil then
  begin
    Name := FHeap.Names.NameForId(AId);
    if FObject.HasProperty(Name) then
      Exit(FObject.Get(Name));
  end;
  B := FBindings.FindById(AId);
  if B <> nil then
    B := B.Deref;
  if (B = nil) or (not B.Initialized) then
  begin
    Name := FHeap.Names.NameForId(AId);
    raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) +
      ' is not defined', nil, 0, 0);
  end;
  Result := B.Value;
end;

function TJSEnv.GetResolvedBindingValue(const AName: UnicodeString;
  AStrict: Boolean): TJSValue;
begin
  Result := GetResolvedBindingValueId(FHeap.Names.InternName(AName), AStrict);
end;

procedure TJSEnv.SetResolvedBindingId(AId: Integer; AValue: TJSValue;
  AStrict: Boolean);
var
  B: TJSBinding;
  Name: UnicodeString;
begin
  if FObject <> nil then
  begin
    Name := FHeap.Names.NameForId(AId);
    // Object Environment Record: 9.1.1.2.5 требует HasProperty до Set;
    // при отсутствии свойства strict бросает ReferenceError, а sloppy всё
    // равно выполняет Set(bindingObject, N, V, false) (Put ниже). Global env
    // не платит лишним trap.
    // EN: Object Environment Record: 9.1.1.2.5 requires HasProperty before
    // Set; a missing property throws ReferenceError in strict mode, while
    // sloppy still performs Set(bindingObject, N, V, false) (Put below). The
    // global env avoids an extra trap.
    if FKind = jekObject then
    begin
      if (not FObject.HasProperty(Name)) and AStrict then
        raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) +
          ' is not defined', nil, 0, 0);
    end;
    FObject.Put(Name, AValue, AStrict);
    Exit;
  end;
  B := FBindings.FindById(AId);
  if B = nil then
  begin
    Name := FHeap.Names.NameForId(AId);
    raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) +
      ' is not defined', nil, 0, 0);
  end;
  if B.AliasBinding <> nil then
    raise EJSThrow.Create('TypeError: assignment to import binding', nil, 0, 0);
  if not B.Initialized then
  begin
    Name := FHeap.Names.NameForId(AId);
    raise EJSThrow.Create('ReferenceError: cannot access ' + AnsiString(Name) +
      ' before initialization', nil, 0, 0);
  end;
  if not B.Mutable then
  begin
    if (not AStrict) and B.SloppySilent then
      Exit;
    raise EJSThrow.Create('TypeError: assignment to constant binding', nil, 0, 0);
  end;
  B.Value := AValue;
end;

procedure TJSEnv.SetResolvedBinding(const AName: UnicodeString;
  AValue: TJSValue; AStrict: Boolean);
begin
  SetResolvedBindingId(FHeap.Names.InternName(AName), AValue, AStrict);
end;

// Присваивание в найденный binding; для object-env используется Put, для
// отсутствующего имени — глобальный объект (non-strict) или ReferenceError.
// EN: Assignment to found binding; for object-env uses Put, for missing name — global object
// EN: (non-strict) or ReferenceError.
procedure TJSEnv.SetMutableBindingId(AId: Integer; AValue: TJSValue;
  AStrict: Boolean);
var
  E: TJSEnv;
  B: TJSBinding;
  Name: UnicodeString;
begin
  E := ResolveBindingEx(AId, B);
  if E = nil then
  begin
    Name := FHeap.Names.NameForId(AId);
    if AStrict then
      raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) + ' is not defined',
        nil, 0, 0);
    if (FHeap <> nil) and (FHeap.Global <> nil) then
    begin
      FHeap.Global.Put(Name, AValue, False);
      Exit;
    end;
    raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) + ' is not defined',
      nil, 0, 0);
  end;
  if B <> nil then
  begin
    if B.AliasBinding <> nil then
      raise EJSThrow.Create('TypeError: assignment to import binding', nil, 0, 0);
    if not B.Initialized then
    begin
      Name := FHeap.Names.NameForId(AId);
      raise EJSThrow.Create('ReferenceError: cannot access ' + AnsiString(Name) +
        ' before initialization', nil, 0, 0);
    end;
    if B.Mutable then
      B.Value := AValue
    else if not ((not AStrict) and B.SloppySilent) then
      raise EJSThrow.Create('TypeError: assignment to constant binding', nil, 0, 0);
    Exit;
  end;
  if E.FObject <> nil then
  begin
    Name := FHeap.Names.NameForId(AId);
    // См. SetResolvedBindingId: для with перед Set проверяем HasProperty;
    // при false strict бросает ReferenceError, sloppy продолжает к Put;
    // global env сохраняет прямой Put без дополнительного trap.
    // EN: As in SetResolvedBindingId: for with, HasProperty precedes Set;
    // on false, strict throws ReferenceError while sloppy proceeds to Put;
    // the global env keeps a direct Put without an extra trap.
    if E.FKind = jekObject then
    begin
      if (not E.FObject.HasProperty(Name)) and AStrict then
        raise EJSThrow.Create('ReferenceError: ' + AnsiString(Name) +
          ' is not defined', nil, 0, 0);
    end;
    E.FObject.Put(Name, AValue, AStrict);
    Exit;
  end;
  raise EJSInternalError.Create('SetMutableBinding: missing binding');
end;

procedure TJSEnv.SetMutableBinding(const AName: UnicodeString; AValue: TJSValue;
  AStrict: Boolean);
begin
  SetMutableBindingId(FHeap.Names.InternName(AName), AValue, AStrict);
end;

function TJSEnv.DeleteBindingId(AId: Integer): Boolean;
var
  E: TJSEnv;
  B: TJSBinding;
  Name: UnicodeString;
begin
  E := ResolveBindingEx(AId, B);
  if E = nil then
    Exit(True);
  if B = nil then
  begin
    if E.FObject <> nil then
    begin
      Name := FHeap.Names.NameForId(AId);
      Exit(E.FObject.DeleteProperty(Name, False));
    end;
    Exit(True);
  end;
  if not B.Deletable then
    Exit(False);
  E.FBindings.RemoveBinding(B);
  Inc(E.FVersion);
  E.FHeap.NoteMemory(-(B.InstanceSize + Length(B.Name) * SizeOf(WideChar) + 32));
  B.Free;
  Result := True;
end;

function TJSEnv.DeleteBinding(const AName: UnicodeString): Boolean;
begin
  Result := DeleteBindingId(FHeap.Names.InternName(AName));
end;

// Возвращает существующий binding или создаёт неинициализированный; значение
// появляется позже (hoisting/параметры/var).
// EN: Returns existing binding or creates uninitialized one; value appears later
// EN: (hoisting/params/var).
function TJSEnv.CreateMutableBindingId(AId: Integer;
  ADeletable: Boolean): TJSBinding;
var
  Name: UnicodeString;
begin
  Result := FBindings.FindById(AId);
  if Result <> nil then
    Exit;
  Name := FHeap.Names.NameForId(AId);
  Result := TJSBinding.Create(Name, AId, FHeap.Undefined, True, False, ADeletable);
  try
    FHeap.NoteMemory(Result.InstanceSize + Length(Name) * SizeOf(WideChar) + 32);
  except
    Result.Free;
    raise;
  end;
  FBindings.AddBinding(Result);
  Inc(FVersion);
end;

function TJSEnv.CreateMutableBinding(const AName: UnicodeString;
  ADeletable: Boolean): TJSBinding;
begin
  Result := CreateMutableBindingId(FHeap.Names.InternName(AName), ADeletable);
end;

// Инициализация lexical binding в точке let/const объявления.
// EN: Initialization of lexical binding at let/const declaration point.
procedure TJSEnv.InitializeBindingId(AId: Integer; AValue: TJSValue);
var
  B: TJSBinding;
  E: TJSEnv;
begin
  E := ResolveBindingEx(AId, B);
  if E = nil then
    raise EJSInternalError.Create('InitializeBinding: binding not found');
  if B = nil then
    raise EJSInternalError.Create('InitializeBinding: not a lexical binding');
  if B.AliasBinding <> nil then
    raise EJSInternalError.Create('InitializeBinding: import binding');
  B.Value := AValue;
  B.Initialized := True;
end;

procedure TJSEnv.InitializeBinding(const AName: UnicodeString;
  AValue: TJSValue);
begin
  InitializeBindingId(FHeap.Names.InternName(AName), AValue);
end;

function TJSEnvList.EnvAt(AIndex: Integer): TJSEnv;
begin
  Result := TJSEnv(Items[AIndex]);
end;

procedure TJSEnvList.SetEnvAt(AIndex: Integer; AEnv: TJSEnv);
begin
  Items[AIndex] := Pointer(AEnv);
end;

procedure TJSEnvList.AddEnv(AEnv: TJSEnv);
begin
  inherited Add(Pointer(AEnv));
end;

function TJSProtectedList.EntryAt(AIndex: Integer): TJSProtection;
begin
  Result := TJSProtection(Items[AIndex]);
end;

procedure TJSProtectedList.AddEntry(AEntry: TJSProtection);
begin
  inherited Add(Pointer(AEntry));
end;

function TJSProtectedList.Find(Token: Int64): TJSProtection;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
  begin
    Result := EntryAt(I);
    if Result.Token = Token then
      Exit;
  end;
  Result := nil;
end;

procedure TJSProtectedList.RemoveEntry(AEntry: TJSProtection);
var
  I: Integer;
begin
  I := IndexOf(Pointer(AEntry));
  if I >= 0 then
    Delete(I);
end;

constructor TJSJob.Create(const ACallback, AThis: TJSValue;
  AArgs: TJSValueList);
var
  I: Integer;
begin
  inherited Create;
  Callback := ACallback;
  ThisValue := AThis;
  Args := TJSValueList.Create;
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
      Args.AddValue(AArgs.ValueAt(I));
end;

destructor TJSJob.Destroy;
begin
  Args.Free;
  inherited Destroy;
end;

function TJSJobList.JobAt(AIndex: Integer): TJSJob;
begin
  Result := TJSJob(Items[AIndex]);
end;

procedure TJSJobList.AddJob(AJob: TJSJob);
begin
  inherited Add(Pointer(AJob));
end;

function TJSJobList.TakeFirst: TJSJob;
begin
  if Count = 0 then
    Exit(nil);
  Result := TJSJob(Items[0]);
  Delete(0);
end;

constructor TJSFinalizationJob.Create(const ACallback,
  AHeldValue: TJSValue);
begin
  inherited Create;
  Callback := ACallback;
  HeldValue := AHeldValue;
end;

function TJSFinalizationJobList.JobAt(
  AIndex: Integer): TJSFinalizationJob;
begin
  Result := TJSFinalizationJob(Items[AIndex]);
end;

procedure TJSFinalizationJobList.AddJob(AJob: TJSFinalizationJob);
begin
  inherited Add(Pointer(AJob));
end;

function TJSFinalizationJobList.TakeFirst: TJSFinalizationJob;
begin
  if Count = 0 then
    Exit(nil);
  Result := TJSFinalizationJob(Items[0]);
  Delete(0);
end;

constructor TJSWeakRefObject.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const ATarget: TJSValue);
begin
  inherited Create(AHeap, APrototype, 'WeakRef');
  FTarget := ATarget;
end;

function TJSWeakRefObject.Deref: TJSValue;
begin
  Result := FTarget;
  // KeepDuringJob: target не должен исчезнуть до конца текущей границы,
  // даже если возвращённое значение не сохранено в JS-переменной.
  // EN: KeepDuringJob: the target must survive until the current boundary,
  // even when the returned value is not stored in a JS variable.
  FHeap.KeepValue(Result);
end;

procedure TJSWeakRefObject.PruneWeakEntries;
begin
  // Target (object или незарегистрированный Symbol) не трассируется: если
  // после mark он не помечен, ссылка становится пустой.
  // EN: The target (object or unregistered Symbol) is not traced: an unmarked
  // target is emptied after mark.
  if (FTarget <> nil) and (not FTarget.FMark) then
    FTarget := nil;
end;

constructor TJSFinalizationEntry.Create(const ATarget, AHeldValue,
  AUnregisterToken: TJSValue);
begin
  inherited Create;
  Target := ATarget;
  HeldValue := AHeldValue;
  UnregisterToken := AUnregisterToken;
end;

function TJSFinalizationEntryList.EntryAt(
  AIndex: Integer): TJSFinalizationEntry;
begin
  Result := TJSFinalizationEntry(Items[AIndex]);
end;

procedure TJSFinalizationEntryList.AddEntry(AEntry: TJSFinalizationEntry);
begin
  inherited Add(Pointer(AEntry));
end;

procedure TJSFinalizationEntryList.RemoveEntry(AEntry: TJSFinalizationEntry);
var
  I: Integer;
begin
  I := IndexOf(Pointer(AEntry));
  if I >= 0 then
    Delete(I);
end;

constructor TJSFinalizationRegistryObject.Create(AHeap: TJSHeap;
  APrototype: TJSObject; const ACallback: TJSValue);
begin
  inherited Create(AHeap, APrototype, 'FinalizationRegistry');
  FCallback := ACallback;
  FEntries := TJSFinalizationEntryList.Create;
end;

destructor TJSFinalizationRegistryObject.Destroy;
var
  I: Integer;
begin
  if FEntries <> nil then
  begin
    for I := 0 to FEntries.Count - 1 do
      FEntries.EntryAt(I).Free;
    FEntries.Free;
  end;
  inherited Destroy;
end;

procedure TJSFinalizationRegistryObject.Register(const ATarget, AHeldValue,
  AUnregisterToken: TJSValue);
begin
  FEntries.AddEntry(TJSFinalizationEntry.Create(ATarget, AHeldValue,
    AUnregisterToken));
end;

function TJSFinalizationRegistryObject.Unregister(
  const AToken: TJSValue): Boolean;
var
  I: Integer;
  E: TJSFinalizationEntry;
begin
  Result := False;
  for I := FEntries.Count - 1 downto 0 do
  begin
    E := FEntries.EntryAt(I);
    if (E.UnregisterToken <> nil) and (E.UnregisterToken = AToken) then
    begin
      FEntries.Delete(I);
      E.Free;
      Result := True;
    end;
  end;
end;

procedure TJSFinalizationRegistryObject.TraceChildren(AHeap: TJSHeap);
var
  I: Integer;
  E: TJSFinalizationEntry;
begin
  inherited TraceChildren(AHeap);
  AHeap.MarkValue(FCallback);
  // Target и UnregisterToken слабые; HeldValue должен жить до финализации.
  // EN: Target and UnregisterToken are weak; HeldValue must live until cleanup.
  for I := 0 to FEntries.Count - 1 do
  begin
    E := FEntries.EntryAt(I);
    AHeap.MarkValue(E.HeldValue);
  end;
end;

procedure TJSFinalizationRegistryObject.PruneWeakEntries;
var
  I: Integer;
  E: TJSFinalizationEntry;
begin
  // Мёртвые target удаляются из ячеек, а callback/heldValue попадают в
  // post-sweep очередь. Сама очередь выполняется вне CollectGarbage.
  // Мёртвый unregister token очищается, чтобы не оставался указатель на
  // собранный объект/Symbol (иначе возможен ложный unregister после reuse).
  // EN: Dead targets leave their cells, and callback/heldValue enter the
  // post-sweep queue. The queue itself runs outside CollectGarbage. A dead
  // unregister token is cleared so no pointer to a collected object/Symbol
  // remains (otherwise reuse could cause a false unregister match).
  for I := FEntries.Count - 1 downto 0 do
  begin
    E := FEntries.EntryAt(I);
    if (E.Target <> nil) and (not E.Target.FMark) then
    begin
      FEntries.Delete(I);
      FHeap.EnqueueFinalizationJob(FCallback, E.HeldValue);
      E.Free;
    end
    else if (E.UnregisterToken <> nil) and
      (not E.UnregisterToken.FMark) then
      E.UnregisterToken := nil;
  end;
end;

constructor TJSGlobalSymbolEntry.Create(const AName: UnicodeString;
  const AValue: TJSValue);
begin
  inherited Create;
  Name := AName;
  Value := AValue;
end;

function TJSGlobalSymbolList.EntryAt(AIndex: Integer): TJSGlobalSymbolEntry;
begin
  Result := TJSGlobalSymbolEntry(Items[AIndex]);
end;

function TJSGlobalSymbolList.Find(const AName: UnicodeString): TJSValue;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if EntryAt(I).Name = AName then
      Exit(EntryAt(I).Value);
  Result := nil;
end;

procedure TJSGlobalSymbolList.AddEntry(AEntry: TJSGlobalSymbolEntry);
begin
  inherited Add(Pointer(AEntry));
end;

function TJSHeap.NextShapeVersion: Cardinal;
begin
  Inc(FNextShapeVersion);
  if FNextShapeVersion = 0 then
    FNextShapeVersion := 1;
  Result := FNextShapeVersion;
end;

procedure TJSHeap.BumpShapeEpoch; inline;
begin
  Inc(FShapeEpoch);
  if FShapeEpoch = 0 then
    FShapeEpoch := 1;
end;

constructor TJSWeakHostEntry.Create(AHostObject: TObject; AWrapper: TJSObject);
begin
  inherited Create;
  HostObject := AHostObject;
  Wrapper := AWrapper;
end;

function TJSWeakHostEntryList.EntryAt(AIndex: Integer): TJSWeakHostEntry;
begin
  Result := TJSWeakHostEntry(Items[AIndex]);
end;

function TJSWeakHostEntryList.FindWrapper(AObject: TObject): TJSObject;
var
  I: Integer;
  E: TJSWeakHostEntry;
begin
  Result := nil;
  if AObject = nil then
    Exit;
  for I := 0 to Count - 1 do
  begin
    E := EntryAt(I);
    if (E.HostObject = AObject) and (E.Wrapper <> nil) and
      E.Wrapper.MatchesHostObject(AObject) then
      Exit(E.Wrapper);
  end;
end;

procedure TJSWeakHostEntryList.Register(AObject: TObject; AWrapper: TJSObject);
var
  I: Integer;
  E: TJSWeakHostEntry;
begin
  if (AObject = nil) or (AWrapper = nil) then
    Exit;
  for I := 0 to Count - 1 do
  begin
    E := EntryAt(I);
    if (E.HostObject = AObject) or (E.Wrapper = AWrapper) then
    begin
      E.HostObject := AObject;
      E.Wrapper := AWrapper;
      Exit;
    end;
  end;
  Add(TJSWeakHostEntry.Create(AObject, AWrapper));
end;

procedure TJSWeakHostEntryList.Unregister(AWrapper: TJSObject);
var
  I: Integer;
  E: TJSWeakHostEntry;
begin
  if AWrapper = nil then
    Exit;
  for I := Count - 1 downto 0 do
  begin
    E := EntryAt(I);
    if E.Wrapper = AWrapper then
    begin
      Delete(I);
      E.Free;
    end;
  end;
end;

procedure TJSWeakHostEntryList.PruneUnmarked;
var
  I: Integer;
  E: TJSWeakHostEntry;
begin
  for I := Count - 1 downto 0 do
  begin
    E := EntryAt(I);
    if (E.Wrapper = nil) or (not E.Wrapper.FMark) then
    begin
      Delete(I);
      E.Free;
    end;
  end;
end;

function TJSRealmList.RealmAt(AIndex: Integer): TJSRealm;
begin
  Result := TJSRealm(Items[AIndex]);
end;

procedure TJSRealmList.AddRealm(ARealm: TJSRealm);
begin
  Add(Pointer(ARealm));
end;

constructor TJSRealm.Create(AHeap: TJSHeap);
begin
  inherited Create;
  Heap := AHeap;
  Global := nil;
  GlobalEnv := nil;
  Services := nil;
  AsyncHost := nil;
  EvalFunction := nil;
  ThrowTypeError := nil;
  LegacyCallerGetter := nil;
  LegacyArgumentsGetter := nil;
  TypedArrayPrototypes := TJSValueList.Create;
  TypedArrayConstructors := TJSValueList.Create;
  IntlPrototypes := TJSValueList.Create;
end;

destructor TJSRealm.Destroy;
begin
  TypedArrayPrototypes.Free;
  TypedArrayConstructors.Free;
  IntlPrototypes.Free;
  inherited Destroy;
end;

function TJSHeap.GetObjectPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.ObjectPrototype else Result := nil;
end;

procedure TJSHeap.SetObjectPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.ObjectPrototype := AValue;
end;

function TJSHeap.GetFunctionPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.FunctionPrototype else Result := nil;
end;

procedure TJSHeap.SetFunctionPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.FunctionPrototype := AValue;
end;

function TJSHeap.GetArrayPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.ArrayPrototype else Result := nil;
end;

procedure TJSHeap.SetArrayPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.ArrayPrototype := AValue;
end;

function TJSHeap.GetStringPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.StringPrototype else Result := nil;
end;

procedure TJSHeap.SetStringPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.StringPrototype := AValue;
end;

function TJSHeap.GetArrayIteratorPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.ArrayIteratorPrototype else Result := nil;
end;

procedure TJSHeap.SetArrayIteratorPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.ArrayIteratorPrototype := AValue;
end;

function TJSHeap.GetStringIteratorPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.StringIteratorPrototype else Result := nil;
end;

procedure TJSHeap.SetStringIteratorPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.StringIteratorPrototype := AValue;
end;

function TJSHeap.GetMapIteratorPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.MapIteratorPrototype else Result := nil;
end;

procedure TJSHeap.SetMapIteratorPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.MapIteratorPrototype := AValue;
end;

function TJSHeap.GetSetIteratorPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.SetIteratorPrototype else Result := nil;
end;

procedure TJSHeap.SetSetIteratorPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.SetIteratorPrototype := AValue;
end;

function TJSHeap.GetRegExpStringIteratorPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.RegExpStringIteratorPrototype else Result := nil;
end;

procedure TJSHeap.SetRegExpStringIteratorPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.RegExpStringIteratorPrototype := AValue;
end;

function TJSHeap.GetIteratorPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.IteratorPrototype else Result := nil;
end;

procedure TJSHeap.SetIteratorPrototypeValue(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.IteratorPrototype := AValue;
end;

function TJSHeap.GetNumberPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.NumberPrototype else Result := nil;
end;

procedure TJSHeap.SetNumberPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.NumberPrototype := AValue;
end;

function TJSHeap.GetBigIntPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.BigIntPrototype else Result := nil;
end;

procedure TJSHeap.SetBigIntPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.BigIntPrototype := AValue;
end;

function TJSHeap.GetBooleanPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.BooleanPrototype else Result := nil;
end;

procedure TJSHeap.SetBooleanPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.BooleanPrototype := AValue;
end;

function TJSHeap.GetRegExpPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.RegExpPrototype else Result := nil;
end;

procedure TJSHeap.SetRegExpPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.RegExpPrototype := AValue;
end;

function TJSHeap.GetArrayBufferPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.ArrayBufferPrototype else Result := nil;
end;

procedure TJSHeap.SetArrayBufferPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.ArrayBufferPrototype := AValue;
end;

function TJSHeap.GetDataViewPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.DataViewPrototype else Result := nil;
end;

procedure TJSHeap.SetDataViewPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.DataViewPrototype := AValue;
end;

function TJSHeap.GetTypedArrayPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.TypedArrayPrototype else Result := nil;
end;

procedure TJSHeap.SetTypedArrayPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.TypedArrayPrototype := AValue;
end;

function TJSHeap.GetWeakRefPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.WeakRefPrototype else Result := nil;
end;

procedure TJSHeap.SetWeakRefPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.WeakRefPrototype := AValue;
end;

function TJSHeap.GetFinalizationRegistryPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.FinalizationRegistryPrototype else Result := nil;
end;

procedure TJSHeap.SetFinalizationRegistryPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.FinalizationRegistryPrototype := AValue;
end;

function TJSHeap.GetSymbolPrototype: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.SymbolPrototype else Result := nil;
end;

procedure TJSHeap.SetSymbolPrototype(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.SymbolPrototype := AValue;
end;

function TJSHeap.GetGlobal: TJSObject;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.Global else Result := nil;
end;

procedure TJSHeap.SetGlobal(AValue: TJSObject);
begin
  if FCurrentRealm <> nil then FCurrentRealm.Global := AValue;
end;

function TJSHeap.GetArrayIteratorFunction: TJSValue;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.ArrayIteratorFunction else Result := nil;
end;

procedure TJSHeap.SetArrayIteratorFunction(AValue: TJSValue);
begin
  if FCurrentRealm <> nil then FCurrentRealm.ArrayIteratorFunction := AValue;
end;

function TJSHeap.GetTypedArrayPrototypes: TJSValueList;
begin
  if FCurrentRealm <> nil then Result := FCurrentRealm.TypedArrayPrototypes else Result := nil;
end;

procedure TJSHeap.AddRealm(ARealm: TJSRealm);
begin
  if ARealm = nil then Exit;
  FRealms.AddRealm(ARealm);
  if FPrimaryRealm = nil then FPrimaryRealm := ARealm;
  if FCurrentRealm = nil then FCurrentRealm := ARealm;
end;

function TJSHeap.CreateRealm: TJSRealm;
begin
  Result := TJSRealm.Create(Self);
  Result.Global := NewObject(nil);
  Result.GlobalEnv := TJSEnv.CreateGlobal(Self, Result.Global);
  Result.GlobalEnv.Realm := Result;
  RegisterEnv(Result.GlobalEnv);
  AddRealm(Result);
end;

function TJSHeap.GetEnvRealm(AEnv: TJSEnv): TJSRealm;
var
  E: TJSEnv;
begin
  E := AEnv;
  while E <> nil do
  begin
    if E.Realm <> nil then
      Exit(E.Realm);
    E := E.Outer;
  end;
  if FCurrentRealm <> nil then
    Result := FCurrentRealm
  else
    Result := FPrimaryRealm;
end;

function TJSHeap.GetFunctionRealm(AValue: TJSValue): TJSRealm;
begin
  if (AValue <> nil) and AValue.IsObject then
    Result := TJSObject(AValue).GetFunctionRealm
  else
    Result := nil;
  if Result = nil then
  begin
    if FCurrentRealm <> nil then
      Result := FCurrentRealm
    else
      Result := FPrimaryRealm;
  end;
end;

function TJSHeap.FindEquivalentIntrinsic(AFromRealm, AToRealm: TJSRealm;
  APrototype: TJSObject): TJSObject;
var
  I: Integer;
begin
  Result := APrototype;
  if (AFromRealm = nil) or (AToRealm = nil) or (APrototype = nil) or
    (AFromRealm = AToRealm) then
    Exit;
  if APrototype = AFromRealm.ObjectPrototype then Exit(AToRealm.ObjectPrototype);
  if APrototype = AFromRealm.FunctionPrototype then Exit(AToRealm.FunctionPrototype);
  if APrototype = AFromRealm.ArrayPrototype then Exit(AToRealm.ArrayPrototype);
  if APrototype = AFromRealm.StringPrototype then Exit(AToRealm.StringPrototype);
  if APrototype = AFromRealm.NumberPrototype then Exit(AToRealm.NumberPrototype);
  if APrototype = AFromRealm.BigIntPrototype then Exit(AToRealm.BigIntPrototype);
  if APrototype = AFromRealm.BooleanPrototype then Exit(AToRealm.BooleanPrototype);
  if APrototype = AFromRealm.SymbolPrototype then Exit(AToRealm.SymbolPrototype);
  if APrototype = AFromRealm.RegExpPrototype then Exit(AToRealm.RegExpPrototype);
  if APrototype = AFromRealm.DatePrototype then Exit(AToRealm.DatePrototype);
  if APrototype = AFromRealm.ArrayBufferPrototype then Exit(AToRealm.ArrayBufferPrototype);
  if APrototype = AFromRealm.SharedArrayBufferPrototype then Exit(AToRealm.SharedArrayBufferPrototype);
  if APrototype = AFromRealm.DataViewPrototype then Exit(AToRealm.DataViewPrototype);
  if APrototype = AFromRealm.TypedArrayPrototype then Exit(AToRealm.TypedArrayPrototype);
  if APrototype = AFromRealm.WeakRefPrototype then Exit(AToRealm.WeakRefPrototype);
  if APrototype = AFromRealm.FinalizationRegistryPrototype then Exit(AToRealm.FinalizationRegistryPrototype);
  if APrototype = AFromRealm.MapPrototype then Exit(AToRealm.MapPrototype);
  if APrototype = AFromRealm.SetPrototype then Exit(AToRealm.SetPrototype);
  if APrototype = AFromRealm.WeakMapPrototype then Exit(AToRealm.WeakMapPrototype);
  if APrototype = AFromRealm.WeakSetPrototype then Exit(AToRealm.WeakSetPrototype);
  if APrototype = AFromRealm.PromisePrototype then Exit(AToRealm.PromisePrototype);
  if APrototype = AFromRealm.IteratorPrototype then Exit(AToRealm.IteratorPrototype);
  if APrototype = AFromRealm.IteratorHelperPrototype then Exit(AToRealm.IteratorHelperPrototype);
  if APrototype = AFromRealm.WrapForValidIteratorPrototype then Exit(AToRealm.WrapForValidIteratorPrototype);
  if APrototype = AFromRealm.AsyncIteratorPrototype then Exit(AToRealm.AsyncIteratorPrototype);
  if APrototype = AFromRealm.AsyncIteratorHelperPrototype then Exit(AToRealm.AsyncIteratorHelperPrototype);
  if APrototype = AFromRealm.ArrayIteratorPrototype then Exit(AToRealm.ArrayIteratorPrototype);
  if APrototype = AFromRealm.StringIteratorPrototype then Exit(AToRealm.StringIteratorPrototype);
  if APrototype = AFromRealm.MapIteratorPrototype then Exit(AToRealm.MapIteratorPrototype);
  if APrototype = AFromRealm.SetIteratorPrototype then Exit(AToRealm.SetIteratorPrototype);
  if APrototype = AFromRealm.RegExpStringIteratorPrototype then Exit(AToRealm.RegExpStringIteratorPrototype);
  if APrototype = AFromRealm.GeneratorPrototype then Exit(AToRealm.GeneratorPrototype);
  if APrototype = AFromRealm.GeneratorFunctionPrototype then Exit(AToRealm.GeneratorFunctionPrototype);
  if APrototype = AFromRealm.AsyncFunctionPrototype then Exit(AToRealm.AsyncFunctionPrototype);
  if APrototype = AFromRealm.AsyncFromSyncIteratorPrototype then Exit(AToRealm.AsyncFromSyncIteratorPrototype);
  if APrototype = AFromRealm.AsyncGeneratorPrototype then Exit(AToRealm.AsyncGeneratorPrototype);
  if APrototype = AFromRealm.AsyncGeneratorFunctionPrototype then Exit(AToRealm.AsyncGeneratorFunctionPrototype);
  if APrototype = AFromRealm.DisposableStackPrototype then Exit(AToRealm.DisposableStackPrototype);
  if APrototype = AFromRealm.AsyncDisposableStackPrototype then Exit(AToRealm.AsyncDisposableStackPrototype);
  if APrototype = AFromRealm.ErrorPrototype then Exit(AToRealm.ErrorPrototype);
  if APrototype = AFromRealm.EvalErrorPrototype then Exit(AToRealm.EvalErrorPrototype);
  if APrototype = AFromRealm.RangeErrorPrototype then Exit(AToRealm.RangeErrorPrototype);
  if APrototype = AFromRealm.ReferenceErrorPrototype then Exit(AToRealm.ReferenceErrorPrototype);
  if APrototype = AFromRealm.SyntaxErrorPrototype then Exit(AToRealm.SyntaxErrorPrototype);
  if APrototype = AFromRealm.TypeErrorPrototype then Exit(AToRealm.TypeErrorPrototype);
  if APrototype = AFromRealm.URIErrorPrototype then Exit(AToRealm.URIErrorPrototype);
  if APrototype = AFromRealm.AggregateErrorPrototype then Exit(AToRealm.AggregateErrorPrototype);
  if APrototype = AFromRealm.SuppressedErrorPrototype then Exit(AToRealm.SuppressedErrorPrototype);
  for I := 0 to AFromRealm.TypedArrayPrototypes.Count - 1 do
    if (I < AToRealm.TypedArrayPrototypes.Count) and
      (APrototype = TJSObject(AFromRealm.TypedArrayPrototypes.ValueAt(I))) then
      Exit(TJSObject(AToRealm.TypedArrayPrototypes.ValueAt(I)));
  for I := 0 to AFromRealm.IntlPrototypes.Count - 1 do
    if (I < AToRealm.IntlPrototypes.Count) and
      (APrototype = TJSObject(AFromRealm.IntlPrototypes.ValueAt(I))) then
      Exit(TJSObject(AToRealm.IntlPrototypes.ValueAt(I)));
end;

constructor TJSHeap.Create;
var
  I: Integer;
begin
  inherited Create;
  FValues := TJSValueList.Create;
  FEnvs := TJSEnvList.Create;
  FNames := TJSNameTable.Create;
  FFreeValues := TJSValueList.Create;
  FQuarantine := TJSValueList.Create;
  FKeptValues := TJSValueList.Create;
  FDebugLifetime := False;
  FProtected := TJSProtectedList.Create;
  FMarkValues := TJSValueList.Create;
  FMarkEnvs := TJSEnvList.Create;
  FWeakContainers := TJSObjectList.Create;
  FRealms := TJSRealmList.Create;
  FPrimaryRealm := nil;
  FCurrentRealm := nil;
  FUndefined := TJSValue.Create(jvkUndefined);
  FValues.AddValue(FUndefined);
  FNull := TJSValue.Create(jvkNull);
  FValues.AddValue(FNull);
  FTrue := TJSValue.Create(jvkBoolean);
  FTrue.FBoolValue := True;
  FValues.AddValue(FTrue);
  FFalse := TJSValue.Create(jvkBoolean);
  FFalse.FBoolValue := False;
  FValues.AddValue(FFalse);
  FNextProtectToken := 0;
  FNextPrivateId := 0;
  FNextSymbolId := 0;
  FNextEnvId := 0;
  FNextShapeVersion := 0;
  FShapeEpoch := 0;
  FSymbolIterator := nil;
  FSymbolAsyncIterator := nil;
  FSymbolToPrimitive := nil;
  FSymbolToStringTag := nil;
  FSymbolHasInstance := nil;
  FSymbolMatch := nil;
  FSymbolMatchAll := nil;
  FSymbolReplace := nil;
  FSymbolSearch := nil;
  FSymbolSplit := nil;
  FSymbolSpecies := nil;
  FSymbolIsConcatSpreadable := nil;
  FSymbolUnscopables := nil;
  FSymbolDispose := nil;
  FSymbolAsyncDispose := nil;
  FSymbolPrototype := nil;
  FGlobalSymbols := TJSGlobalSymbolList.Create;
  FMicrotasks := TJSJobList.Create;
  FFinalizationJobs := TJSFinalizationJobList.Create;
  FNativeConstructing := False;
  FNativeNewTarget := nil;
  FAllocSinceGC := 0;
  FGCThreshold := 100000;
  FGCMinThreshold := 10000;
  FCollections := 0;
  FLastCollected := 0;
  FNativeDepth := 0;
  FCollecting := False;
  FGCRequested := False;
  FAutoGC := True;
  FOnMarkRoots := nil;
  FOnResolveUnknownIdentifier := nil;
  FResolvingUnknownIdentifier := False;
  FOnResolveUnknownProperty := nil;
  FResolvingUnknownProperty := False;
  FHostWrappers := TJSWeakHostEntryList.Create;
  FMemoryLimit := 0;
  FUsedMemory := 0;
  FPeakMemory := 0;
  FRegExpStackLimit := 1000000;
  FRegExpStepLimit := 100000000;
  FRegExpCache := nil;
  // Кэши создаются до символов и регистрируются как обычные значения heap-а:
  // MarkFixedRoots удерживает их, поэтому Sweep их не освобождает, а Destroy
  // освобождает ровно один раз в общем цикле по FValues.
  // EN: Caches are created before symbols and registered as regular heap
  // values: MarkFixedRoots retains them, so Sweep never frees them, and
  // Destroy frees them exactly once in the FValues loop.
  FEmptyString := TJSValue.Create(jvkString);
  FEmptyString.FStringValue := '';
  Register(FEmptyString);
  for I := 0 to 127 do
  begin
    FAsciiChars[I] := TJSValue.Create(jvkString);
    FAsciiChars[I].FStringValue := WideChar(I);
    Register(FAsciiChars[I]);
  end;
  for I := -128 to 1024 do
  begin
    FSmallInts[I] := TJSValue.Create(jvkNumber);
    FSmallInts[I].FNumberValue := Double(I);
    Register(FSmallInts[I]);
  end;
  FSymbolIterator := NewSymbol('Symbol.iterator');
  FSymbolAsyncIterator := NewSymbol('Symbol.asyncIterator');
  FSymbolToPrimitive := NewSymbol('Symbol.toPrimitive');
  FSymbolToStringTag := NewSymbol('Symbol.toStringTag');
  FSymbolHasInstance := NewSymbol('Symbol.hasInstance');
  FSymbolMatch := NewSymbol('Symbol.match');
  FSymbolMatchAll := NewSymbol('Symbol.matchAll');
  FSymbolReplace := NewSymbol('Symbol.replace');
  FSymbolSearch := NewSymbol('Symbol.search');
  FSymbolSplit := NewSymbol('Symbol.split');
  FSymbolSpecies := NewSymbol('Symbol.species');
  FSymbolIsConcatSpreadable := NewSymbol('Symbol.isConcatSpreadable');
  FSymbolUnscopables := NewSymbol('Symbol.unscopables');
  FSymbolDispose := NewSymbol('Symbol.dispose');
  FSymbolAsyncDispose := NewSymbol('Symbol.asyncDispose');
end;

// Уникальный идентификатор private-класса в пределах heap: нужен для
// непересекающихся storage/brand-ключей разных классов и компиляций.
// EN: Unique private-class identifier within heap: needed for non-colliding storage/brand keys of
// EN: different classes and compilations.
function TJSHeap.NewPrivateId: Int64;
begin
  Inc(FNextPrivateId);
  Result := FNextPrivateId;
end;

// Ленивое разрешение неизвестного идентификатора. Callback вызывается
// синхронно (контракт хоста: без Evaluate/GC/deferred, значения этого heap-а).
// Флаг FResolvingUnknownIdentifier защищает от рекурсии и сбрасывается в
// finally в том числе при исключении callback-а. При успехе значение
// материализуется как собственное свойство глобального объекта с флагами
// writable/enumerable/configurable = true; если callback уже создал свойство,
// используется существующее значение. Не расширяемый глобальный объект
// значение не кэширует, но возвращает его для текущего чтения.
// EN: Lazy unknown-identifier resolution. The callback runs synchronously (host
// contract: no Evaluate/GC/deferred, values from this heap). The
// FResolvingUnknownIdentifier flag guards against recursion and is reset in
// finally even on an exception. On success the value is materialized as an own
// global property with writable/enumerable/configurable = true; if the callback
// already created the property, the existing value is used. A non-extensible
// global object does not cache the value but still returns it for this read.
function TJSHeap.TryResolveUnknownIdentifier(const AName: UnicodeString;
  out AValue: TJSValue): Boolean;
begin
  AValue := nil;
  if FResolvingUnknownIdentifier then
    Exit(False);
  Result := False;
  FResolvingUnknownIdentifier := True;
  try
    if Assigned(FOnResolveUnknownIdentifier) then
      Result := FOnResolveUnknownIdentifier(AName, AValue);
    if (not Result) and Assigned(FOnResolveUnknownProperty) and
      (not FResolvingUnknownProperty) then
    begin
      AValue := nil;
      FResolvingUnknownProperty := True;
      try
        Result := FOnResolveUnknownProperty(nil, nil, AName, AValue);
      finally
        FResolvingUnknownProperty := False;
      end;
    end;
  finally
    FResolvingUnknownIdentifier := False;
  end;
  if not Result then
  begin
    AValue := nil;
    Exit(False);
  end;
  if AValue = nil then
    AValue := FUndefined;
  if (FCurrentRealm <> nil) and (FCurrentRealm.Global <> nil) then
  begin
    if FCurrentRealm.Global.HasProperty(AName) then
      AValue := FCurrentRealm.Global.Get(AName)
    else
      // Возврат False (non-extensible global) означает отсутствие кэширования:
      // значение всё равно возвращается вызывающему для текущего чтения.
      // EN: False return (non-extensible global) means no caching: the value is
      // still returned to the caller for this read.
      FCurrentRealm.Global.DefineDataProperty(AName, AValue, True, True, True);
  end;
end;

// Ленивое разрешение отсутствующего обычного свойства host-wrapper-а.
// Успешный результат материализуется как собственное data-свойство владельца
// (writable/enumerable/configurable = true); существующее свойство callback-а
// сохраняется; отрицательный результат не кэшируется.
// EN: Lazy resolution of a missing ordinary property of a host wrapper. A
// successful result is materialized as an own data property of the owner
// (writable/enumerable/configurable = true); an existing callback-created
// property is kept; a negative result is not cached.
function TJSHeap.TryResolveUnknownProperty(AOwner: TJSObject;
  const AName: UnicodeString; out AValue: TJSValue): Boolean;
begin
  AValue := nil;
  if (not Assigned(FOnResolveUnknownProperty)) or
    FResolvingUnknownProperty or (AOwner = nil) then
    Exit(False);
  FResolvingUnknownProperty := True;
  try
    Result := FOnResolveUnknownProperty(AOwner,
      AOwner.GetResolvedHostObject, AName, AValue);
  finally
    FResolvingUnknownProperty := False;
  end;
  if not Result then
  begin
    AValue := nil;
    Exit(False);
  end;
  if AValue = nil then
    AValue := FUndefined;
  if AOwner.HasProperty(AName) then
    AValue := AOwner.Get(AName)
  else
    AOwner.DefineDataProperty(AName, AValue, True, True, True);
end;

destructor TJSHeap.Destroy;
var
  I: Integer;
begin
  for I := 0 to FProtected.Count - 1 do
    FProtected.EntryAt(I).Free;
  FProtected.Free;
  FMarkValues.Free;
  FMarkEnvs.Free;
  FWeakContainers.Free;
  if FRealms <> nil then
  begin
    for I := 0 to FRealms.Count - 1 do
      FRealms.RealmAt(I).Free;
    FRealms.Free;
  end;
  for I := 0 to FEnvs.Count - 1 do
    FEnvs.EnvAt(I).Free;
  FEnvs.Free;
  for I := 0 to FValues.Count - 1 do
    FValues.ValueAt(I).Free;
  FValues.Free;
  for I := 0 to FFreeValues.Count - 1 do
    FFreeValues.ValueAt(I).Free;
  FFreeValues.Free;
  for I := 0 to FQuarantine.Count - 1 do
    FQuarantine.ValueAt(I).Free;
  FQuarantine.Free;
  FKeptValues.Free;
  for I := 0 to FGlobalSymbols.Count - 1 do
    FGlobalSymbols.EntryAt(I).Free;
  FGlobalSymbols.Free;
  while FMicrotasks.Count > 0 do
    FMicrotasks.TakeFirst.Free;
  FMicrotasks.Free;
  while FFinalizationJobs.Count > 0 do
    FFinalizationJobs.TakeFirst.Free;
  FFinalizationJobs.Free;
  while FHostWrappers.Count > 0 do
  begin
    FHostWrappers.EntryAt(FHostWrappers.Count - 1).Free;
    FHostWrappers.Delete(FHostWrappers.Count - 1);
  end;
  FHostWrappers.Free;
  if FRegExpCache <> nil then
    FRegExpCache.Free;
  FNames.Free;
  inherited Destroy;
end;

// Счётчик аллокаций задаёт адаптивный порог; сама сборка выполняется только
// в безопасной точке VM или вручную.
// Пока выполняется нативный callback (включая геттеры/сеттеры и builtins),
// сборка запрещена: его временные TJSValue не перечислены в корнях VM.
// EN: Allocation counter sets adaptive threshold; collection runs only at VM safe point or manually.
// EN: While native callback runs (including getters/setters and builtins), GC is forbidden: its
// EN: temporary TJSValues are not enumerated in VM roots.
procedure TJSHeap.EnterNative;
begin
  Inc(FNativeDepth);
end;

procedure TJSHeap.LeaveNative;
begin
  Dec(FNativeDepth);
  {$IFDEF DEBUG_GC}
  if FNativeDepth < 0 then
    raise EJSInternalError.Create('GC: native depth underflow');
  {$ENDIF}
  if FNativeDepth < 0 then
    FNativeDepth := 0;
end;

procedure TJSHeap.NoteAllocation;
begin
  if not FAutoGC then
    Exit;
  Inc(FAllocSinceGC);
  if (FGCThreshold > 0) and (FAllocSinceGC >= FGCThreshold) then
    FGCRequested := True;
end;

// Приблизительный учёт JS-heap: значения/строки, env, свойства, bindings и
// dense-слоты. Байт-код и host-память сюда не входят.
// EN: Approximate JS-heap accounting: values/strings, envs, properties, bindings, and dense slots.
// EN: Bytecode and host memory are not included.
function TJSHeap.EstimateValueMemory(AValue: TJSValue): Int64;
begin
  Result := AValue.InstanceSize + 64;
  if AValue.Kind in [jvkString, jvkBigInt] then
    Inc(Result, Length(AValue.StringValue) * SizeOf(WideChar));
end;

function TJSHeap.EstimateEnvMemory(AEnv: TJSEnv): Int64;
begin
  Result := AEnv.InstanceSize + 64;
end;

procedure TJSHeap.SetMemoryLimit(AValue: Int64);
begin
  if AValue < 0 then
    raise EArgumentException.Create('MemoryLimit must be >= 0');
  FMemoryLimit := AValue;
end;

procedure TJSHeap.SetRegExpStackLimit(AValue: Int64);
begin
  if AValue < 0 then
    raise EArgumentException.Create('RegExpStackLimit must be >= 0');
  FRegExpStackLimit := AValue;
end;

procedure TJSHeap.SetRegExpStepLimit(AValue: Int64);
begin
  if AValue < 0 then
    raise EArgumentException.Create('RegExpStepLimit must be >= 0');
  FRegExpStepLimit := AValue;
end;

procedure TJSHeap.NoteMemory(ADelta: Int64);
begin
  if ADelta = 0 then
    Exit;
  if ADelta > 0 then
  begin
    if (FMemoryLimit > 0) and
      ((FUsedMemory > FMemoryLimit) or
       (ADelta > FMemoryLimit - FUsedMemory)) then
      raise EJSMemoryLimitExceeded.CreateFmt(
        'memory limit exceeded (%d bytes)', [FMemoryLimit]);
    Inc(FUsedMemory, ADelta);
    if FUsedMemory > FPeakMemory then
      FPeakMemory := FUsedMemory;
  end
  else
  begin
    Dec(FUsedMemory, -ADelta);
    if FUsedMemory < 0 then
      FUsedMemory := 0;
  end;
end;

procedure TJSHeap.Register(AValue: TJSValue);
var
  Mem: Int64;
begin
  {$IFDEF DEBUG_GC}
  if FCollecting then
    raise EJSInternalError.Create('GC: value allocation during collection');
  {$ENDIF}
  Mem := EstimateValueMemory(AValue);
  try
    NoteMemory(Mem);
  except
    AValue.Free;
    raise;
  end;
  FValues.AddValue(AValue);
  NoteAllocation;
end;

procedure TJSHeap.RegisterEnv(AEnv: TJSEnv);
var
  Mem: Int64;
begin
  {$IFDEF DEBUG_GC}
  if FCollecting then
    raise EJSInternalError.Create('GC: environment allocation during collection');
  {$ENDIF}
  Mem := EstimateEnvMemory(AEnv);
  try
    NoteMemory(Mem);
  except
    AEnv.Free;
    raise;
  end;
  FEnvs.AddEnv(AEnv);
  NoteAllocation;
end;

function TJSHeap.NewBoolean(AValue: Boolean): TJSValue;
begin
  if AValue then
    Result := FTrue
  else
    Result := FFalse;
end;

// Примитивы переиспользуются из free-list: это снижает churn аллокатора,
// но kind и строковое поле обязательно сбрасываются. Малые целые
// [-128..1024] возвращаются из per-heap кэша без аллокации; -0.0
// исключается по знаковому биту, чтобы сохранить ECMAScript-семантику
// Object.is(-0, +0) и 1 / (-0).
// EN: Primitives are reused from free-list: this reduces allocator churn, but
// kind and string field must be reset. Small integers [-128..1024] are
// returned from the per-heap cache without allocation; -0.0 is excluded by
// sign bit to preserve ECMAScript Object.is(-0, +0) and 1 / (-0).
function TJSHeap.NewNumber(const AValue: Double): TJSValue;
var
  IntVal: Integer;
  Bits: Int64;
begin
  // NaN/Inf исключаются по экспоненте до сравнений: FPU-сравнение с NaN
  // может поднять EInvalidOp на части платформ.
  // EN: Exclude NaN/Inf by exponent before comparisons: an FPU compare with
  // NaN may raise EInvalidOp on some platforms.
  Bits := PInt64(@AValue)^;
  if (Bits and $7FF0000000000000) <> $7FF0000000000000 then
    if (AValue >= -128.0) and (AValue <= 1024.0) then
    begin
      IntVal := Trunc(AValue);
      if Double(IntVal) = AValue then
      begin
        if not ((IntVal = 0) and (Bits < 0)) then
          Exit(FSmallInts[IntVal]);
      end;
    end;
  Result := FFreeValues.PopValue;
  if Result = nil then
    Result := TJSValue.Create(jvkNumber)
  else
  begin
    Result.FKind := jvkNumber;
    Result.FBoolValue := False;
    Result.FStringValue := '';
    Result.FMark := False;
  end;
  Result.FAlive := True;
  Result.FNumberValue := AValue;
  Register(Result);
end;

function TJSHeap.NewBigInt(const AValue: UnicodeString): TJSValue;
begin
  Result := FFreeValues.PopValue;
  if Result = nil then
    Result := TJSValue.Create(jvkBigInt)
  else
  begin
    Result.FKind := jvkBigInt;
    Result.FBoolValue := False;
    Result.FNumberValue := 0;
    Result.FMark := False;
  end;
  Result.FAlive := True;
  Result.FStringValue := JSBigIntNormalize(AValue);
  Register(Result);
end;

// Пустая строка и односимвольные ASCII-строки возвращаются из per-heap кэша
// без аллокации и без увеличения счётчика GC.
// EN: Empty and single-character ASCII strings are returned from the per-heap
// cache without allocation or GC allocation-counter growth.
function TJSHeap.NewString(const AValue: UnicodeString): TJSValue;
var
  Len: Integer;
begin
  Len := Length(AValue);
  if Len = 0 then
    Exit(FEmptyString);
  if (Len = 1) and (Ord(AValue[1]) < 128) then
    Exit(FAsciiChars[Ord(AValue[1])]);
  Result := FFreeValues.PopValue;
  if Result = nil then
    Result := TJSValue.Create(jvkString)
  else
  begin
    Result.FKind := jvkString;
    Result.FBoolValue := False;
    Result.FNumberValue := 0;
    Result.FMark := False;
  end;
  Result.FAlive := True;
  Result.FStringValue := AValue;
  Register(Result);
end;

function TJSHeap.NewSymbol(const ADescription: UnicodeString;
  AHasDescription: Boolean): TJSValue;
begin
  Inc(FNextSymbolId);
  Result := TJSValue.Create(jvkSymbol);
  Result.FStringValue := '@@symbol:' + IntToStr(FNextSymbolId);
  Result.FNumberValue := FNextSymbolId;
  Result.FSymbolDesc := ADescription;
  Result.FHasSymbolDesc := AHasDescription;
  Register(Result);
end;

// Обратный поиск symbol-значения по внутреннему ключу свойства. Нужен для
// Object.getOwnPropertySymbols/Reflect.ownKeys и для mark-фазы: property map
// хранит только строковый ключ, поэтому живой объект с символьным свойством
// дополнительно помечает соответствующий Symbol. Во время mark-фазы в FValues
// ещё есть все значения (включая непомеченные), после sweep — только живые.
// EN: Reverse lookup of a symbol value by its internal property key. Needed by
// EN: Object.getOwnPropertySymbols/Reflect.ownKeys and by marking: the property
// EN: map stores only the string key, so a live object with a symbol property
// EN: additionally marks the matching Symbol. During marking FValues still
// EN: contains all values (including unmarked ones); after sweep only live ones.
function TJSHeap.SymbolByKey(const AKey: UnicodeString): TJSValue;
var
  I: Integer;
  V: TJSValue;
begin
  for I := 0 to FValues.Count - 1 do
  begin
    V := FValues.ValueAt(I);
    if (V.FKind = jvkSymbol) and (V.FStringValue = AKey) then
      Exit(V);
  end;
  Result := nil;
end;

// Symbol.for: per-heap реестр description -> Symbol.
// EN: Symbol.for: per-heap registry description -> Symbol.
function TJSHeap.SymbolFor(const ADescription: UnicodeString): TJSValue;
begin
  Result := FGlobalSymbols.Find(ADescription);
  if Result = nil then
  begin
    Result := NewSymbol(ADescription);
    FGlobalSymbols.AddEntry(TJSGlobalSymbolEntry.Create(ADescription, Result));
  end;
end;

function TJSHeap.CanBeHeldWeakly(const AValue: TJSValue): Boolean;
var
  I: Integer;
begin
  if (AValue = nil) or (not AValue.IsObject and not AValue.IsSymbol) then
    Exit(False);
  if AValue.IsObject then
    Exit(True);
  for I := 0 to FGlobalSymbols.Count - 1 do
    if FGlobalSymbols.EntryAt(I).Value = AValue then
      Exit(False);
  Result := True;
end;

function TJSHeap.GlobalSymbolName(const AValue: TJSValue): UnicodeString;
var
  I: Integer;
begin
  for I := 0 to FGlobalSymbols.Count - 1 do
    if FGlobalSymbols.EntryAt(I).Value = AValue then
      Exit(FGlobalSymbols.EntryAt(I).Name);
  Result := '';
end;

procedure TJSHeap.EnqueueMicrotask(const ACallback, AThis: TJSValue;
  AArgs: TJSValueList);
begin
  FMicrotasks.AddJob(TJSJob.Create(ACallback, AThis, AArgs));
end;

function TJSHeap.HasMicrotasks: Boolean;
begin
  Result := FMicrotasks.Count > 0;
end;

function TJSHeap.TakeMicrotask: TJSJob;
begin
  Result := FMicrotasks.TakeFirst;
end;

procedure TJSHeap.EnqueueFinalizationJob(const ACallback,
  AHeldValue: TJSValue);
begin
  FFinalizationJobs.AddJob(TJSFinalizationJob.Create(ACallback, AHeldValue));
end;

function TJSHeap.HasFinalizationJobs: Boolean;
begin
  Result := FFinalizationJobs.Count > 0;
end;

function TJSHeap.TakeFinalizationJob: TJSFinalizationJob;
begin
  Result := FFinalizationJobs.TakeFirst;
end;

function TJSHeap.NewWeakRef(APrototype: TJSObject;
  const ATarget: TJSValue): TJSWeakRefObject;
begin
  Result := TJSWeakRefObject.Create(Self, APrototype, ATarget);
  Register(Result);
end;

function TJSHeap.NewFinalizationRegistry(APrototype: TJSObject;
  const ACallback: TJSValue): TJSFinalizationRegistryObject;
begin
  Result := TJSFinalizationRegistryObject.Create(Self, APrototype, ACallback);
  Register(Result);
end;

function TJSHeap.NewObject(APrototype: TJSObject): TJSObject;
begin
  Result := TJSObject.Create(Self, APrototype, 'Object');
  Register(Result);
end;

function TJSHeap.NewObjectWithClass(APrototype: TJSObject;
  const AClassName: UnicodeString): TJSObject;
begin
  Result := TJSObject.Create(Self, APrototype, AClassName);
  Register(Result);
end;

function TJSHeap.NewArray(APrototype: TJSObject): TJSArray;
begin
  Result := TJSArray.Create(Self, APrototype);
  Register(Result);
end;

function TJSHeap.NewStringObject(const AValue: UnicodeString): TJSStringObject;
var
  I: Integer;
begin
  Result := TJSStringObject.Create(Self, FCurrentRealm.StringPrototype, AValue);
  Register(Result);
  Result.DefineDataProperty('length', NewNumber(Length(AValue)), False, False,
    False);
  for I := 1 to Length(AValue) do
    Result.DefineDataProperty(IntToStr(I - 1), NewString(Copy(AValue, I, 1)),
      False, True, False);
end;

function TJSHeap.NewNumberObject(const AValue: Double): TJSNumberObject;
begin
  Result := TJSNumberObject.Create(Self, FCurrentRealm.NumberPrototype, AValue);
  Register(Result);
end;

function TJSHeap.NewBigIntObject(const AValue: UnicodeString): TJSBigIntObject;
begin
  Result := TJSBigIntObject.Create(Self, FCurrentRealm.BigIntPrototype, AValue);
  Register(Result);
end;

function TJSHeap.NewBooleanObject(const AValue: Boolean): TJSBooleanObject;
begin
  Result := TJSBooleanObject.Create(Self, FCurrentRealm.BooleanPrototype, AValue);
  Register(Result);
end;

constructor TJSymbolObject.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const AValue: TJSValue);
begin
  inherited Create(AHeap, APrototype, 'Symbol');
  FValue := AValue;
end;

procedure TJSymbolObject.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if FValue <> nil then
    AHeap.MarkValue(FValue);
end;

function TJSHeap.NewSymbolObject(const AValue: TJSValue): TJSymbolObject;
begin
  Result := TJSymbolObject.Create(Self, FCurrentRealm.SymbolPrototype, AValue);
  Register(Result);
end;

function TJSHeap.NewNativeFunction(const AName: UnicodeString;
  ALength: Integer; ACallback: TJSFunctionCallback;
  AUserData: Pointer): TJSFunction;
begin
  Result := TJSFunction.CreateNative(Self, AName, ALength, ACallback, AUserData);
  Register(Result);
end;

function TJSHeap.NewIsHTMLDDAFunction: TJSFunction;
begin
  Result := NewNativeFunction('', 0, @IsHTMLDDACallback, nil);
  Result.MarkIsHTMLDDA;
end;

function TJSHeap.IsHTMLDDACallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  // Test262 INTERPRETING.md: called with no arguments or with first argument
  // "" (empty string) returns null; the object is callable but not constructor.
  if (AArgs = nil) or (AArgs.Count = 0) then
    Exit(FNull);
  if AArgs.ValueAt(0).IsString and (AArgs.ValueAt(0).StringValue = '') then
    Exit(FNull);
  Result := FUndefined;
end;

function TJSHeap.RestrictedFunctionThrower(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  raise EJSThrow.Create('TypeError: restricted function property', nil, 0, 0);
end;

// GetPrototypeFromConstructor (9.1.14): prototype берётся только если
// newTarget — функция и её prototype является объектом; иначе выполняется
// CheckFunctionRealm (jsproxy override бросает TypeError для revoked proxy) и
// возвращается AFallback. Для обычных функций CheckFunctionRealm — no-op.
// EN: GetPrototypeFromConstructor (9.1.14): the prototype is used only when
// newTarget is a function and its prototype is an object; otherwise
// CheckFunctionRealm runs (the jsproxy override throws TypeError for a revoked
// proxy) and AFallback is returned. CheckFunctionRealm is a no-op for ordinary
// functions.
function TJSHeap.MakeErrorValue(const AMessage: AnsiString): TJSValue;
var
  Msg, Name, Rest: UnicodeString;
  ProtoVal: TJSValue;
  Obj: TJSObject;
  P: Integer;
begin
  Msg := UnicodeString(AMessage);
  Name := 'Error';
  P := Pos(':', Msg);
  if P > 0 then
    Name := Copy(Msg, 1, P - 1);
  if not (Name = 'Error') and not (Name = 'EvalError') and
    not (Name = 'RangeError') and not (Name = 'ReferenceError') and
    not (Name = 'SyntaxError') and not (Name = 'TypeError') and
    not (Name = 'URIError') then
  begin
    Name := 'Error';
    P := 0;
  end;
  ProtoVal := nil;
  if FCurrentRealm <> nil then
  begin
    if Name = 'EvalError' then ProtoVal := FCurrentRealm.EvalErrorPrototype
    else if Name = 'RangeError' then ProtoVal := FCurrentRealm.RangeErrorPrototype
    else if Name = 'ReferenceError' then ProtoVal := FCurrentRealm.ReferenceErrorPrototype
    else if Name = 'SyntaxError' then ProtoVal := FCurrentRealm.SyntaxErrorPrototype
    else if Name = 'TypeError' then ProtoVal := FCurrentRealm.TypeErrorPrototype
    else if Name = 'URIError' then ProtoVal := FCurrentRealm.URIErrorPrototype
    else ProtoVal := FCurrentRealm.ErrorPrototype;
  end;
  if ProtoVal is TJSObject then
    Obj := NewObjectWithClass(TJSObject(ProtoVal), Name)
  else
    Obj := NewObjectWithClass(ObjectPrototype, Name);
  if P > 0 then
    Rest := UnicodeString(Copy(AMessage, P + 2, Length(AMessage)))
  else
    Rest := Msg;
  Obj.DefineDataProperty('message', NewString(Rest), True, False, True);
  Result := Obj;
end;

function TJSHeap.GetPrototypeFromConstructor(ANewTarget: TJSValue;
  AFallback: TJSObject): TJSObject;
var
  P: TJSValue;
  R: TJSRealm;
begin
  Result := AFallback;
  if (ANewTarget = nil) or (not ANewTarget.IsObject) then
    Exit;
  if ANewTarget is TJSFunction then
  begin
    P := TJSFunction(ANewTarget).Get('prototype');
    if (P <> nil) and P.IsObject then
      Exit(TJSObject(P));
  end;
  // GetFunctionRealm валидирует revoked proxy и выбирает fallback-прототип
  // из realm newTarget, а не из realm вызывающего builtin.
  // EN: GetFunctionRealm validates revoked proxies and selects the fallback
  // prototype from newTarget's realm, not the caller builtin realm.
  TJSObject(ANewTarget).CheckFunctionRealm;
  R := TJSObject(ANewTarget).GetFunctionRealm;
  if (R <> nil) and (FCurrentRealm <> nil) then
    Result := FindEquivalentIntrinsic(FCurrentRealm, R, AFallback);
end;

// Примитив только помечается, объект дополнительно ставится в worklist для
// обхода его детей.
// EN: Primitive is only marked; object is also put into worklist to traverse its children.
procedure TJSHeap.MarkValue(AValue: TJSValue);
begin
  if (AValue = nil) or AValue.FMark then
    Exit;
  AValue.FMark := True;
  if AValue.IsObject then
    FMarkValues.AddValue(AValue);
end;

// Окружения обходятся отдельным worklist-ом: у них нет Kind-а TJSValue.
// EN: Environments are traversed by a separate worklist: they have no TJSValue Kind.
procedure TJSHeap.MarkEnv(AEnv: TJSEnv);
begin
  if (AEnv = nil) or AEnv.FMark then
    Exit;
  AEnv.FMark := True;
  FMarkEnvs.AddEnv(AEnv);
end;

procedure TJSHeap.RegisterWeakContainer(AObject: TJSObject);
begin
  if (AObject = nil) or (FWeakContainers.IndexOf(Pointer(AObject)) >= 0) then
    Exit;
  FWeakContainers.AddObject(AObject);
end;

procedure TJSHeap.KeepValue(AValue: TJSValue);
begin
  if (AValue <> nil) and (FKeptValues.IndexOf(Pointer(AValue)) < 0) then
    FKeptValues.AddValue(AValue);
end;

procedure TJSHeap.ClearKeptValues;
begin
  FKeptValues.Clear;
end;

// Фиксированные корни heap и значения, защищённые хостом через Protect.
// EN: Fixed heap roots and values protected by host via Protect.
procedure TJSHeap.MarkRealmRoots(ARealm: TJSRealm);
var
  I: Integer;
begin
  if ARealm = nil then
    Exit;
  MarkValue(ARealm.Global);
  MarkEnv(ARealm.GlobalEnv);
  MarkValue(ARealm.EvalFunction);
  MarkValue(ARealm.ObjectCtor);
  MarkValue(ARealm.ObjectPrototype);
  MarkValue(ARealm.FunctionCtor);
  MarkValue(ARealm.FunctionPrototype);
  MarkValue(ARealm.ArrayCtor);
  MarkValue(ARealm.ArrayPrototype);
  MarkValue(ARealm.ArrayIteratorFunction);
  MarkValue(ARealm.StringCtor);
  MarkValue(ARealm.StringPrototype);
  MarkValue(ARealm.ArrayIteratorPrototype);
  MarkValue(ARealm.StringIteratorPrototype);
  MarkValue(ARealm.MapIteratorPrototype);
  MarkValue(ARealm.SetIteratorPrototype);
  MarkValue(ARealm.ArrayIteratorNextFunction);
  MarkValue(ARealm.StringIteratorNextFunction);
  MarkValue(ARealm.MapIteratorNextFunction);
  MarkValue(ARealm.SetIteratorNextFunction);
  MarkValue(ARealm.RegExpStringIteratorPrototype);
  MarkValue(ARealm.IteratorPrototype);
  MarkValue(ARealm.IteratorHelperPrototype);
  MarkValue(ARealm.WrapForValidIteratorPrototype);
  MarkValue(ARealm.IteratorCtor);
  MarkValue(ARealm.AsyncIteratorPrototype);
  MarkValue(ARealm.AsyncIteratorHelperPrototype);
  MarkValue(ARealm.AsyncIteratorCtor);
  MarkValue(ARealm.NumberPrototype);
  MarkValue(ARealm.BigIntPrototype);
  MarkValue(ARealm.BooleanPrototype);
  MarkValue(ARealm.RegExpPrototype);
  MarkValue(ARealm.RegExpCtor);
  MarkValue(ARealm.DatePrototype);
  MarkValue(ARealm.ArrayBufferPrototype);
  MarkValue(ARealm.SharedArrayBufferPrototype);
  MarkValue(ARealm.DataViewPrototype);
  MarkValue(ARealm.TypedArrayPrototype);
  MarkValue(ARealm.TypedArrayCtor);
  for I := 0 to ARealm.TypedArrayPrototypes.Count - 1 do
    MarkValue(ARealm.TypedArrayPrototypes.ValueAt(I));
  for I := 0 to ARealm.TypedArrayConstructors.Count - 1 do
    MarkValue(ARealm.TypedArrayConstructors.ValueAt(I));
  MarkValue(ARealm.WeakRefPrototype);
  MarkValue(ARealm.FinalizationRegistryPrototype);
  MarkValue(ARealm.SymbolCtor);
  MarkValue(ARealm.SymbolPrototype);
  MarkValue(ARealm.MapPrototype);
  MarkValue(ARealm.SetPrototype);
  MarkValue(ARealm.WeakMapPrototype);
  MarkValue(ARealm.WeakSetPrototype);
  MarkValue(ARealm.PromisePrototype);
  MarkValue(ARealm.PromiseCtor);
  MarkValue(ARealm.DisposableStackPrototype);
  MarkValue(ARealm.AsyncDisposableStackPrototype);
  MarkValue(ARealm.GeneratorPrototype);
  MarkValue(ARealm.GeneratorFunctionPrototype);
  MarkValue(ARealm.GeneratorFunction);
  MarkValue(ARealm.AsyncFunctionPrototype);
  MarkValue(ARealm.AsyncFunction);
  MarkValue(ARealm.AsyncFromSyncIteratorPrototype);
  MarkValue(ARealm.AsyncGeneratorPrototype);
  MarkValue(ARealm.AsyncGeneratorFunctionPrototype);
  MarkValue(ARealm.AsyncGeneratorFunction);
  MarkValue(ARealm.ThrowTypeError);
  MarkValue(ARealm.LegacyCallerGetter);
  MarkValue(ARealm.LegacyArgumentsGetter);
  MarkValue(ARealm.ErrorPrototype);
  MarkValue(ARealm.EvalErrorPrototype);
  MarkValue(ARealm.RangeErrorPrototype);
  MarkValue(ARealm.ReferenceErrorPrototype);
  MarkValue(ARealm.SyntaxErrorPrototype);
  MarkValue(ARealm.TypeErrorPrototype);
  MarkValue(ARealm.URIErrorPrototype);
  MarkValue(ARealm.AggregateErrorPrototype);
  MarkValue(ARealm.SuppressedErrorPrototype);
  MarkValue(ARealm.ErrorCtor);
  MarkValue(ARealm.EvalErrorCtor);
  MarkValue(ARealm.RangeErrorCtor);
  MarkValue(ARealm.ReferenceErrorCtor);
  MarkValue(ARealm.SyntaxErrorCtor);
  MarkValue(ARealm.TypeErrorCtor);
  MarkValue(ARealm.URIErrorCtor);
  MarkValue(ARealm.AggregateErrorCtor);
  MarkValue(ARealm.SuppressedErrorCtor);
  for I := 0 to ARealm.IntlPrototypes.Count - 1 do
    MarkValue(ARealm.IntlPrototypes.ValueAt(I));
  MarkValue(ARealm.LegacyInput);
  MarkValue(ARealm.LegacyLastMatch);
  MarkValue(ARealm.LegacyLeftContext);
  MarkValue(ARealm.LegacyRightContext);
  MarkValue(ARealm.LegacyLastParen);
  for I := 1 to 9 do
    MarkValue(ARealm.LegacyParens[I]);
end;

procedure TJSHeap.MarkFixedRoots;
var
  I, J: Integer;
  Job: TJSJob;
  FJob: TJSFinalizationJob;
begin
  MarkValue(FUndefined);
  MarkValue(FNull);
  MarkValue(FTrue);
  MarkValue(FFalse);
  MarkValue(FEmptyString);
  for I := 0 to 127 do
    MarkValue(FAsciiChars[I]);
  for I := -128 to 1024 do
    MarkValue(FSmallInts[I]);
  if FRealms <> nil then
    for I := 0 to FRealms.Count - 1 do
      MarkRealmRoots(FRealms.RealmAt(I));
  MarkValue(FSymbolIterator);
  MarkValue(FSymbolAsyncIterator);
  MarkValue(FSymbolToPrimitive);
  MarkValue(FSymbolToStringTag);
  MarkValue(FSymbolHasInstance);
  MarkValue(FSymbolMatch);
  MarkValue(FSymbolMatchAll);
  MarkValue(FSymbolReplace);
  MarkValue(FSymbolSearch);
  MarkValue(FSymbolSplit);
  MarkValue(FSymbolSpecies);
  MarkValue(FSymbolIsConcatSpreadable);
  MarkValue(FSymbolUnscopables);
  MarkValue(FSymbolDispose);
  MarkValue(FSymbolAsyncDispose);
  for I := 0 to FGlobalSymbols.Count - 1 do
    MarkValue(FGlobalSymbols.EntryAt(I).Value);
  // Незарегистрированные Symbol не являются безусловными корнями: они
  // помечаются как значения и через символьные ключи свойств живых объектов
  // (TJSObject.TraceChildren). Well-known и Symbol.for помечены выше.
  // EN: Unregistered Symbols are not unconditional roots: they are marked as
  // values and through symbol property keys of live objects
  // (TJSObject.TraceChildren). Well-known and Symbol.for are marked above.
  for I := 0 to FProtected.Count - 1 do
    MarkValue(FProtected.EntryAt(I).Value);
  for I := 0 to FKeptValues.Count - 1 do
    MarkValue(FKeptValues.ValueAt(I));
  // Микрозадачи — сильные корни до выполнения.
  // EN: Microtasks are strong roots until executed.
  for I := 0 to FMicrotasks.Count - 1 do
  begin
    Job := FMicrotasks.JobAt(I);
    MarkValue(Job.Callback);
    MarkValue(Job.ThisValue);
    for J := 0 to Job.Args.Count - 1 do
      MarkValue(Job.Args.ValueAt(J));
  end;
  // Cleanup-задачи FinalizationRegistry — сильные корни до выполнения.
  // EN: FinalizationRegistry cleanup jobs are strong roots until execution.
  for I := 0 to FFinalizationJobs.Count - 1 do
  begin
    FJob := FFinalizationJobs.JobAt(I);
    MarkValue(FJob.Callback);
    MarkValue(FJob.HeldValue);
  end;
  if FDebugLifetime then
    for I := 0 to FQuarantine.Count - 1 do
      MarkValue(FQuarantine.ValueAt(I));
end;

// Обход продолжается, пока оба worklist-а не опустеют: TraceChildren и
// TJSEnv.Trace могут добавлять новые значения и окружения.
// EN: Traversal continues while both worklists are non-empty: TraceChildren and TJSEnv.Trace may add
// EN: new values and environments.
procedure TJSHeap.ProcessMarkWork;
var
  V: TJSValue;
  E: TJSEnv;
begin
  repeat
    while FMarkValues.Count > 0 do
    begin
      V := FMarkValues.PopValue;
      V.TraceChildren(Self);
    end;
    while FMarkEnvs.Count > 0 do
    begin
      E := FMarkEnvs.EnvAt(FMarkEnvs.Count - 1);
      FMarkEnvs.Delete(FMarkEnvs.Count - 1);
      E.Trace(Self);
    end;
  until (FMarkValues.Count = 0) and (FMarkEnvs.Count = 0);
end;

// Уплотняет арену. Неживые примитивы уходят в ограниченный free-list,
// объекты и окружения освобождаются деструкторами.
// EN: Compacts arena. Dead primitives go to bounded free-list, objects and environments are freed by
// EN: destructors.
function TJSHeap.Sweep: Int64;
var
  I, WritePos: Integer;
  V: TJSValue;
  E: TJSEnv;
begin
  Result := 0;
  WritePos := 0;
  for I := 0 to FValues.Count - 1 do
  begin
    V := FValues.ValueAt(I);
    if V.FMark then
    begin
      V.FMark := False;
      if WritePos <> I then
        FValues.SetValueAt(WritePos, V);
      Inc(WritePos);
    end
    else
    begin
      Inc(Result);
      if FDebugLifetime then
      begin
        V.FMark := False;
        V.FAlive := False;
        FQuarantine.AddValue(V);
      end
      else
      begin
        NoteMemory(-EstimateValueMemory(V));
        V.FAlive := False;
        if V.IsObject then
          V.Free
        else
        begin
          V.FMark := False;
          if FFreeValues.Count < 10000 then
          begin
            V.FKind := jvkUndefined;
            V.FBoolValue := False;
            V.FNumberValue := 0;
            V.FStringValue := '';
            FFreeValues.AddValue(V);
          end
          else
            V.Free;
        end;
      end;
    end;
  end;
  while FValues.Count > WritePos do
    FValues.Delete(FValues.Count - 1);

  WritePos := 0;
  for I := 0 to FEnvs.Count - 1 do
  begin
    E := FEnvs.EnvAt(I);
    if E.FMark then
    begin
      E.FMark := False;
      if WritePos <> I then
        FEnvs.SetEnvAt(WritePos, E);
      Inc(WritePos);
    end
    else
    begin
      Inc(Result);
      NoteMemory(-EstimateEnvMemory(E));
      E.Free;
    end;
  end;
  while FEnvs.Count > WritePos do
    FEnvs.Delete(FEnvs.Count - 1);

  if FValues.Capacity > FValues.Count + 1024 then
    FValues.Capacity := FValues.Count + 16;
  if FEnvs.Capacity > FEnvs.Count + 1024 then
    FEnvs.Capacity := FEnvs.Count + 16;
  if FMarkValues.Count = 0 then
    FMarkValues.Capacity := 16;
  if FMarkEnvs.Count = 0 then
    FMarkEnvs.Capacity := 16;
end;

// Защита — обычный GC-корень; токен уникален и снимается только своим
// Unprotect, поэтому вложенные защиты независимы.
// EN: Protection is a regular GC root; token is unique and removed only by its own Unprotect, so
// EN: nested protections are independent.
function TJSHeap.Protect(AValue: TJSValue): Int64;
var
  Entry: TJSProtection;
begin
  if AValue = nil then
    raise EArgumentException.Create('Protect: value is nil');
  AValue.CheckAlive;
  Inc(FNextProtectToken);
  Entry := TJSProtection.Create;
  Entry.Token := FNextProtectToken;
  Entry.Value := AValue;
  FProtected.AddEntry(Entry);
  Result := Entry.Token;
end;

procedure TJSHeap.Unprotect(AToken: Int64);
var
  Entry: TJSProtection;
begin
  Entry := FProtected.Find(AToken);
  if Entry = nil then
    raise EArgumentException.CreateFmt('Unprotect: unknown token %d', [AToken]);
  FProtected.RemoveEntry(Entry);
  Entry.Free;
end;

function TJSHeap.ProtectedCount: Integer;
begin
  Result := FProtected.Count;
end;

// Полная stop-the-world сборка. После sweep порог пересчитывается от числа
// выживших, чтобы не сканировать слишком часто при большом живом графе.
// EN: Full stop-the-world collection. After sweep threshold is recalculated from survivor count to
// EN: avoid scanning too often on large live graph.
procedure TJSHeap.RequestGC;
begin
  FGCRequested := True;
end;

function TJSHeap.CollectGarbage: Int64;
var
  Live, I: Integer;
  V: TJSValue;
  Progress: Boolean;
begin
  if FCollecting or (FNativeDepth > 0) then
    Exit(0);
  FCollecting := True;
  try
    FMarkValues.Clear;
    FMarkEnvs.Clear;
    FWeakContainers.Clear;
    // Сбрасываем возможные метки от прерванной/предыдущей сборки, чтобы
    // достижимость считалась с нуля.
    // EN: Reset possible marks from interrupted/previous collection so reachability is computed from
    // EN: scratch.
    for I := 0 to FValues.Count - 1 do
      FValues.ValueAt(I).FMark := False;
    for I := 0 to FEnvs.Count - 1 do
      FEnvs.EnvAt(I).FMark := False;
    for I := 0 to FQuarantine.Count - 1 do
      FQuarantine.ValueAt(I).FMark := False;
    MarkFixedRoots;
    if Assigned(FOnMarkRoots) then
      FOnMarkRoots(Self);
    ProcessMarkWork;
    // Ephemeron-fixpoint: WeakMap-значение помечается только при уже
    // помеченном ключе. После новых пометок нужно снова обойти их детей:
    // они могут пометить ключ следующей WeakMap (цепочки/циклы эфемеронов).
    // EN: Ephemeron fixpoint: a WeakMap value is marked only when its key is
    // already marked. New marks require tracing their children again, since
    // they may mark the key of another WeakMap (ephemeron chains/cycles).
    repeat
      Progress := False;
      for I := 0 to FWeakContainers.Count - 1 do
        if FWeakContainers.ObjectAt(I).MarkWeakEphemerons(Self) then
          Progress := True;
      if Progress then
        ProcessMarkWork;
    until not Progress;
    FWeakContainers.Clear;
    // WeakMap/WeakSet: до sweep удаляем записи, ключи которых не помечены
    // (object и незарегистрированный Symbol).
    // EN: WeakMap/WeakSet: before sweep drop entries whose keys were not
    // marked (object and unregistered Symbol).
    for I := 0 to FValues.Count - 1 do
    begin
      V := FValues.ValueAt(I);
      if V.FMark and (V.FKind = jvkObject) then
        TJSObject(V).PruneWeakEntries;
    end;
    // Weak host-wrapper cache: remove entries for unmarked wrappers before
    // Sweep frees them. EN: prune before freeing dead wrappers.
    FHostWrappers.PruneUnmarked;
    Result := Sweep;
    FAllocSinceGC := 0;
    FGCRequested := False;
    Inc(FCollections);
    FLastCollected := Result;
    Live := FValues.Count + FEnvs.Count;
    if Live > (MaxInt div 2) then
      FGCThreshold := MaxInt
    else
      FGCThreshold := Live * 2;
    if FGCThreshold < FGCMinThreshold then
      FGCThreshold := FGCMinThreshold;
  finally
    FCollecting := False;
  end;
end;

function TJSHeap.LiveValueCount: Integer;
begin
  Result := FValues.Count;
end;

function TJSHeap.HasLiveHostWrapper(AObject: TObject): Boolean;
begin
  Result := FindHostWrapper(AObject) <> nil;
end;

function TJSHeap.FindHostWrapper(AObject: TObject): TJSObject;
begin
  Result := FHostWrappers.FindWrapper(AObject);
end;

procedure TJSHeap.RegisterHostWrapper(AObject: TObject; AWrapper: TJSObject);
begin
  FHostWrappers.Register(AObject, AWrapper);
end;

procedure TJSHeap.UnregisterHostWrapper(AWrapper: TJSObject);
begin
  FHostWrappers.Unregister(AWrapper);
end;

function TJSHeap.LiveEnvCount: Integer;
begin
  Result := FEnvs.Count;
end;

function TJSHeap.CollectionCount: Int64;
begin
  Result := FCollections;
end;

function TJSHeap.LastCollectedCount: Int64;
begin
  Result := FLastCollected;
end;

procedure TJSHeap.SetGCThreshold(AValue: Integer);
begin
  if AValue < 1 then
    AValue := 1;
  FGCThreshold := AValue;
  if FAutoGC and (FAllocSinceGC >= FGCThreshold) then
    FGCRequested := True;
end;
end.
