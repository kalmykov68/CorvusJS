unit jsregex;
{$mode objfpc}{$H+}

{ jsregex — регулярные выражения ECMAScript (R-1a/ALG-3).
  Per-realm: legacy-статики RegExp хранятся в TJSRealm как accessor-свойства с
  проверкой точного receiver; RegExp-конструктор учитывает newTarget realm.
  EN: Per-realm: legacy RegExp statics live in TJSRealm as accessor properties
  with exact receiver validation; RegExp constructor honors newTarget realm.
  Назначение: разбор шаблона, итеративный backtracking-матчер и объект
  TJSRegExp с exec/test/toString, свойствами source/global/ignoreCase/
  multiline/lastIndex и флагами y/s/d/u/v.
  Устройство: шаблон компилируется в дерево alternation/sequence/term/node;
  CPS-матчер дефункционализован в итеративный драйвер ExecProgram с явными
  структурами на куче: кадры продолжения, точки возврата и UndoLog (откат
  захватов и inline-флагов по метке вместо копирования TRegCaps). Точки
  возврата хранят неизменяемые снимки продолжения TRegCont; снимки
  интернируются по полному содержимому кадров, поэтому backtracking
  восстанавливает стек и после того, как прямой проход снял кадры.
  Нативная рекурсия отсутствует по длине subject; вложенный запуск
  используется только для lookaround с ограничением глубины. Для шаблонов
  без backrefs провалы мемоизируются по (интернированный континуум,
  состояние, позиция, флаги, канонический счётчик повторов); на NP-трудном
  фрагменте с backrefs работают per-engine лимиты RegExpStackLimit/
  RegExpStepLimit и перехватываемый RangeError. Для паттернов без backrefs/
  lookaround/Unicode с непустым телом квантификаторов выбирается tagged Pike
  VM (R-1b): O(m·n) времени, O(m) памяти, без бюджета; остальные паттерны
  обслуживает R-1a. Квантификаторы над простыми атомами (char/any/class/
  property) в R-1a сканируются линейно с одной точкой возврата и списком
  позиций, не создавая choice/continuation на каждый символ. Именованные
  группы поддерживают forward-ссылки \k<name>
  и статическую проверку дубликатов (одно имя допустимо только в
  непересекающихся альтернативах); v-режим представляет классы как множества
  строк с union/intersection/subtraction и negated-классами без multi-char
  строк. Свойства строк (RGI_Emoji/Basic_Emoji/Emoji_*_Sequence) требуют
  отсутствующего UCD sequence-пакета (emoji-sequences/emoji-zwj-sequences)
  и остаются принятым долгом. ignoreCase для u/v использует таблицу simple
  case folding из jsunicode для всех плоскостей (BMP и non-BMP). Symbol
  @@-методы [Symbol.match/replace/search/matchAll/split] реализованы по
  спеке (RegExpExec с переопределяемым exec, flags/global/unicode через Get,
  GetSubstitution/functional replacer, SpeciesConstructor, RegExp String
  Iterator, AdvanceStringIndex); RegExp constructor использует IsRegExp для
  regexp-like объектов, Annex B compile перекомпилирует объект атомарно.
  В Unicode-режиме поиск не стартует внутри суррогатной пары, а `{`/`}` и
  невалидные десятичные backreference вне допустимых форм — SyntaxError.
  v-классы проверяют ClassSetSyntaxCharacter, reserved double punctuators,
  запрещают `\q` без открывающей фигурной скобки в u/v, выбирают длиннейшую строку по code points и
  применяют complement case-fold замыкания для `\P`+i в v (в u сохранён
  raw-complement); частичные TRegClassSet/sequence/alternation освобождаются
  при синтаксической ошибке разбора. `GetSubstitutionValue` экспортируется для строкового
  replace-fallback. Inline-
  модификаторы (?ims-ims:...) проверяются на early errors в ParseAtom,
  изолированы от внешних флагов конструктора (source вместо toString),
  а word-множество для \b/\B/\w/\W/[\W] вычисляется динамически через
  IsWordCodePoint/WordComplement. Не-Unicode ignoreCase использует
  Canonicalize (ToUpperCase), source экранируется EscapeRegExpPattern
  (пустой -> "(?:)", '/', LineTerminator), RegExp.escape реализует
  EncodeForRegExpEscape, а flag-геттеры и RegExp.prototype.source
  различают RegExp.prototype (undefined/"(?:)") и прочие объекты
  (TypeError).
  Связи: литералы создаёт jsvm через CreateRegExp; строковые match/search/
  replace/split использует jsstdlib; лимиты задаются через TJSEngine/TJSHeap.

  EN: Purpose: pattern parser, iterative backtracking matcher (ALG-3/R-1a),
  TJSRegExp with exec/test/toString/properties and y/s/d/u/v flags.
  EN: Design: pattern compiles to an alt/seq/term/node tree; the CPS matcher is
  EN: defunctionalized into ExecProgram with explicit heap frame/choice stacks
  EN: and a capture/flag UndoLog. Choices store immutable TRegCont continuation
  EN: snapshots interned by full frame content, so backtracking restores the
  EN: stack after the forward pass popped frames. No native recursion over
  EN: subject length; nested runs are only for lookaround (bounded depth).
  EN: Backref-free failures are memoized by (interned continuation, state,
  EN: position, flags, canonical repeat count); NP-hard backref patterns use
  EN: per-engine RegExpStackLimit/RegExpStepLimit and a catchable RangeError.
  EN: Patterns without backrefs/lookaround/Unicode and without quantifiers
  EN: over nullable bodies use the tagged Pike VM (R-1b): O(m·n) time, O(m)
  EN: memory, no budget; R-1a serves the rest (anchored single-atom quantifier
  EN: patterns skip Pike to use the linear R-1a path). Quantifiers over simple atoms
  EN: (char/any/class/property) are scanned linearly with one backtrack point
  EN: and a position list, avoiding per-character choices/continuations. Named
  EN: groups support forward
  EN: \k<name> references and static duplicate validation (a name is allowed
  EN: only in disjoint alternatives); v-mode classes are string sets with
  EN: union/intersection/subtraction and negated classes without multi-char
  EN: strings. Properties of strings (RGI_Emoji/Basic_Emoji/Emoji_*_Sequence)
  EN: need the absent UCD sequence package (emoji-sequences/emoji-zwj-
  EN: sequences) and remain accepted debt. u/v ignoreCase uses the simple
  EN: case folding table from jsunicode across BMP and supplementary planes.
  EN: Inline modifiers (?ims-ims:...) are early-error checked in ParseAtom,
  EN: isolated from constructor flags (source instead of toString), and their
  EN: word set for \b/\B/\w/\W/[\W] is resolved dynamically via
  EN: IsWordCodePoint/WordComplement. Non-Unicode ignoreCase uses Canonicalize
  EN: (ToUpperCase), source is escaped by EscapeRegExpPattern (empty ->
  EN: "(?:)", '/', LineTerminator), RegExp.escape implements
  EN: EncodeForRegExpEscape, and flag getters / RegExp.prototype.source
  EN: distinguish RegExp.prototype (undefined/"(?:)") from other objects
  EN: (TypeError). Symbol @@ methods
  EN: [match/replace/search/matchAll/split] implement the spec algorithms
  EN: (RegExpExec with overridable exec, flags/global/unicode via Get,
  EN: GetSubstitution/functional replacer, SpeciesConstructor, RegExp String
  EN: Iterator, AdvanceStringIndex); the RegExp constructor uses IsRegExp for
  EN: regexp-like objects and Annex B compile reinitializes atomically. In
  EN: Unicode mode search never starts inside a surrogate pair, and `{`/`}`
  EN: and invalid decimal backreferences outside valid forms are SyntaxError.
  EN: v classes validate ClassSetSyntaxCharacter and reserved double
  EN: punctuators, reject `\q` without an opening brace in u/v, choose the longest string
  EN: by code points, and use the case-fold-closure complement for `\P`+i in v
  EN: (u keeps raw-complement); GetSubstitutionValue is exported for the string
  EN: replace fallback.
  Оптимизации: TRegRangeList после Normalize хранит FNormalized/ASCII-маску и
  проверяет принадлежность за O(1) для ASCII и O(log N) бинарным поиском;
  нормализованные списки свойств кэшируются per-heap в TJSHeap.RegExpCache
  (LRU, 64 записи, ключ — канонический SetId, что эквивалентно Property=Value
  с учётом алиасов) и копируются/сливаются без повторной сортировки;
  ignoreCase-замыкание идёт по таблице fold-пар, а не перебором 0..$10FFFF;
  для длинных u/v-subject-ов при откатах строится плоский буфер code points.
  EN: Optimizations: after Normalize TRegRangeList keeps FNormalized/ASCII mask
  EN: and checks membership in O(1) for ASCII and O(log N) via binary search;
  EN: normalized property lists are cached per-heap in TJSHeap.RegExpCache
  EN: (LRU, 64 entries, keyed by canonical SetId, equivalent to Property=Value
  EN: modulo aliases) and copied/merged without re-sorting; ignoreCase closure
  EN: iterates the fold-pair table instead of scanning 0..$10FFFF; long u/v
  EN: subjects get a flat code-point buffer on backtracking.
  EN: Links: literals created by jsvm; string match/search/replace/split used
  EN: by jsstdlib; limits exposed by TJSEngine/TJSHeap. }

interface

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, Math, jscore, jsunicode;

type
  TRegRange = class
  public
    Lo, Hi: LongWord;
    constructor Create(ALo, AHi: LongWord);
  end;

  // Отсортированный/нормализованный список интервалов кодовых точек.
  // FNormalized выставляется MarkNormalized (после Normalize); Contains при
  // этом использует бинарный поиск и ASCII-битовую маску для 0..127.
  // EN: Sorted/normalized code-point range list. FNormalized is set by
  // EN: MarkNormalized (after Normalize); Contains then uses binary search
  // EN: and an ASCII bit mask for 0..127.
  TRegRangeList = class(TList)
  private
    FNormalized: Boolean;
    FAsciiMaskLo: QWord;
    FAsciiMaskHi: QWord;
    procedure Invalidate;
  public
    constructor Create;
    function RangeAt(AIndex: Integer): TRegRange;
    procedure AddRange(ALo, AHi: LongWord);
    function Add(Item: Pointer): Integer; reintroduce;
    procedure Insert(AIndex: Integer; Item: Pointer); reintroduce;
    procedure Delete(AIndex: Integer); reintroduce;
    procedure Clear; override;
    procedure MarkNormalized;
    procedure AssignNormalized(ASource: TRegRangeList);
    procedure MergeNormalized(ASource: TRegRangeList);
    function Contains(ACode: LongWord): Boolean;
    property Normalized: Boolean read FNormalized;
  end;

  TRegNodeKind = (rnEmpty, rnChar, rnAny, rnClass, rnStart, rnEnd,
    rnWordBoundary, rnNotWordBoundary, rnGroup, rnBackref, rnLookahead,
    rnLookbehind, rnProperty);

  TRegNode = class;
  TRegTerm = class;
  TRegSequence = class;
  TRegAlternation = class;

  // Список индексов capturing-групп для именованной backreference при
  // дублирующихся именах (?<x>a)|(?<x>b). TList хранит объекты, поэтому
  // индекс оборачивается в TRegIndex.
  // EN: Capture-group index list for a named backreference with duplicate
  // EN: names (?<x>a)|(?<x>b). TList stores objects, so each index is wrapped.
  TRegIndex = class
  public
    Index: Integer;
    constructor Create(AIndex: Integer);
  end;

  TRegIndexList = class(TList)
  public
    function IndexAt(AIndex: Integer): Integer;
    procedure AddIndex(AIndex: Integer);
    destructor Destroy; override;
  end;

  TRegNode = class
  public
    Kind: TRegNodeKind;
    Code: LongWord;
    Negated: Boolean;
    SetId: Integer;
    Ranges: TRegRangeList;
    Strings: TJSStringList;
    GroupIndex: Integer;
    GroupIndices: TRegIndexList;
    Name: UnicodeString;
    Child: TRegAlternation;
    LookNegative: Boolean;
    WordComplement: Boolean;
    ModAdd, ModRemove: Byte;
    constructor Create(AKind: TRegNodeKind);
    destructor Destroy; override;
  end;

  TRegTerm = class
  public
    Atom: TRegNode;
    HasQuant: Boolean;
    Min, Max: Integer;
    Greedy: Boolean;
    constructor Create(AAtom: TRegNode);
    destructor Destroy; override;
  end;

  TRegSequence = class(TList)
  public
    function TermAt(AIndex: Integer): TRegTerm;
    procedure AddTerm(ATerm: TRegTerm);
    destructor Destroy; override;
  end;

  TRegAlternation = class(TList)
  public
    function SeqAt(AIndex: Integer): TRegSequence;
    procedure AddSeq(ASeq: TRegSequence);
    destructor Destroy; override;
  end;

  TJSRegExp = class;

  TRegCap = packed record
    Valid: Boolean;
    StartPos: Int32;
    EndPos: Int32;
  end;

  TRegCaps = array[0..200] of TRegCap;

// Вспомогательные структуры итеративного матчера (ALG-1m):
// кадры продолжения, точки возврата, undo-журнал и множество провалов.
type
  TRegFrameKind = (rfFinal, rfAccept, rfLookEnd, rfSeq, rfGroup,
    rfQuant, rfFlags);
  TRegChoiceKind = (ccAlt, ccQuantStop, ccQuantMore, ccSimpleQuant);
  TRegUndoKind = (ukCap, ukFlags);
  TRegStateKind = (skCont, skAlt, skSeq, skQuant, skAtom);

  TRegFrame = class
  public
    Kind: TRegFrameKind;
    Seq: TRegSequence;
    Term: TRegTerm;
    Index, GroupIndex, StartPos, PrevPos, Count, EndCheck: Integer;
    OldI, OldM, OldS: Boolean;
    procedure AssignFrom(AFrame: TRegFrame);
    function SameAs(AFrame: TRegFrame): Boolean;
  end;

  // Неизменяемый снимок continuation-стека. Choice хранит на него ссылку,
  // поэтому backtracking восстанавливает стек независимо от того, какие
  // кадры успел снять прямой проход. Идентификатор снимка используется как
  // стабильный ключ мемоизации.
  // EN: Immutable continuation snapshot. A choice keeps a reference, so
  // EN: backtracking restores the stack even after forward execution popped
  // EN: frames; the snapshot id is a stable memoization key.
  TRegCont = class
  public
    Frames: TList;
    Id: PtrUInt;
    Hash: LongWord;
    constructor Create;
    destructor Destroy; override;
  end;

  TRegChoice = class
  public
    Kind: TRegChoiceKind;
    Alt: TRegAlternation;
    Seq: TRegSequence;
    Term: TRegTerm;
    Index, Pos, Count: Integer;
    // ccSimpleQuant: компактный список позиций после k повторов простого
    // атома; одна точка возврата вместо выбора на каждый символ.
    // EN: ccSimpleQuant: compact list of positions after k repetitions of a
    // simple atom; one backtrack point instead of a choice per character.
    Positions: TList;
    TryCount, MinCount: Integer;
    Lazy: Boolean;
    Cont: TRegCont;
    UndoMark: Integer;
    StatePtr: PtrUInt;
    StateIndex, Flags, CountKey: Integer;
    MemoTried: Boolean;
    destructor Destroy; override;
  end;

  TRegUndoEntry = class
  public
    Kind: TRegUndoKind;
    Index: Integer;
    OldCap: TRegCap;
    OldI, OldM, OldS: Boolean;
  end;

  // Список с пулом: при усечении объекты не уничтожаются, а переиспользуются,
  // чтобы длинные subject не порождали миллионы аллокаций.
  // EN: Pooled list: truncated objects are recycled instead of freed, so long
  // EN: subjects do not cause millions of heap allocations.
  TRegPoolList = class(TList)
  private
    FPool: TList;
  public
    constructor Create;
    destructor Destroy; override;
    procedure RecycleLast;
    procedure TruncateTo(ACount: Integer);
  end;

  TRegFrameList = class(TRegPoolList)
  public
    function NewFrame: TRegFrame;
    function TopFrame: TRegFrame;
    function FrameAt(AIndex: Integer): TRegFrame;
  end;

  TRegChoiceList = class(TRegPoolList)
  public
    function NewChoice: TRegChoice;
    function TopChoice: TRegChoice;
  end;

  TRegUndoList = class(TRegPoolList)
  public
    function NewEntry: TRegUndoEntry;
  end;

  TRegContTable = class
  private
    FBuckets: TList;
    FNextId: PtrUInt;
    function BucketFor(AHash: LongWord): TList;
    function HashFrames(Frames: TRegFrameList): LongWord;
    function SameFrames(A, B: TList): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function Intern(Frames: TRegFrameList): TRegCont;
  end;

  TRegMemoEntry = class
  public
    ContId, StatePtr: PtrUInt;
    StateIndex, Pos, Flags, CountKey: Integer;
  end;

  TRegMemoBucket = class(TList)
  public
    destructor Destroy; override;
  end;

  // Множество проваленных состояний для backref-free continuation-хвостов.
  // Ключ включает идентификатор кадра континуума, узел/альтернативу, позицию
  // и inline-флаги: при отсутствии backrefs провал не зависит от захватов.
  // EN: Failed-state set for backref-free continuation tails. The key includes
  // EN: continuation frame identity, AST node, position, and inline flags:
  // EN: without backrefs a failure cannot depend on captures.
  TRegMemoSet = class
  private
    FBuckets: TList;
    FCount: Integer;
    FLimit: Integer;
    function BucketFor(AContId, AStatePtr: PtrUInt;
      AStateIndex, APos, AFlags, ACountKey: Integer): TRegMemoBucket;
  public
    constructor Create(ALimit: Integer);
    destructor Destroy; override;
    function Has(AContId, AStatePtr: PtrUInt;
      AStateIndex, APos, AFlags, ACountKey: Integer): Boolean;
    procedure Add(AContId, AStatePtr: PtrUInt;
      AStateIndex, APos, AFlags, ACountKey: Integer);
  end;

  // --- R-1b: Pike VM с тегами (backref-free, без lookaround/Unicode) ---
  // EN: --- R-1b: tagged Pike VM (backref-free, no lookaround/Unicode) ---
  EPikeTooBig = class(Exception);

  TPikeOp = (poNode, poSplit, poJmp, poSave, poClear, poMatch);

  TPikeInst = class
  public
    Op: TPikeOp;
    Node: TRegNode;
    Flags: Byte;
    X, Y, Slot: Integer;
  end;

  TPikeProgram = class
  public
    Insts: TList;
    constructor Create;
    destructor Destroy; override;
    function Count: Integer;
    function InstAt(AIndex: Integer): TPikeInst;
    function Add(AOp: TPikeOp): TPikeInst;
  end;

  TPikeThread = class
  public
    PC: Integer;
    StartPos: Integer;
    Caps: TRegCaps;
  end;

  TPikeThreadPool = class
  private
    FFree: TList;
  public
    constructor Create;
    destructor Destroy; override;
    function Acquire: TPikeThread;
    function AcquireCopy(ASrc: TPikeThread): TPikeThread;
    procedure Release(AThread: TPikeThread);
  end;

  TPikeSlot = class
  public
    Stamp: Integer;
    Thread: TPikeThread;
    constructor Create;
    destructor Destroy; override;
  end;

  TPikeSlotList = class
  public
    Slots: TList;
    Order: TList;
    Gen: Integer;
    constructor Create(ACount: Integer);
    destructor Destroy; override;
    procedure Reset;
    function SlotAt(AIndex: Integer): TPikeSlot;
    procedure AddSlot(ASlot: TPikeSlot);
  end;

const
  REGEXP_MEMO_BUCKETS = 4096;
  REGEXP_MEMO_LIMIT = 2000000;
  REGEXP_LOOK_DEPTH_LIMIT = 64;

type
  TJSRegExp = class(TJSObject)
  private
    FAlt: TRegAlternation;
    FGroupCount: Integer;
    FSource: UnicodeString;
    FFlags: UnicodeString;
    FGlobal: Boolean;
    FIgnoreCase: Boolean;
    FMultiline: Boolean;
    FSticky: Boolean;
    FDotAll: Boolean;
    FHasIndices: Boolean;
    FUnicode: Boolean;
    FUnicodeSets: Boolean;
    FLastIndex: Integer;
    FGroupNames: TStringList;
    FSubject: UnicodeString;
    FCaps: TRegCaps;
    FMatchSteps: Int64;
    FStackLimit: Int64;
    FStepLimit: Int64;
    FLookDepth: Integer;
    FHasBackref: Boolean;
    FHasLookaround: Boolean;
    FHasNullableQuant: Boolean;
    FPike: TPikeProgram;
    FSubjectCodes: TMemoryStream;
    FSubjectCodesPtr: PLongWord;
    FSubjectCodesReady: Boolean;
    FSubjectCodeReads: Integer;
    FSubjectMaxPos: Integer;
    FSubjectBacktracks: Integer;
    procedure ResetCaps;
    procedure ResetSubjectCodes;
    procedure BuildSubjectCodes(const S: UnicodeString);
    procedure CheckStep;
    procedure CheckFrameCount(ACount: Int64);
    procedure UndoSetCap(AUndo: TRegUndoList; AIndex: Integer;
      AValid: Boolean; AStart, AEnd: Integer);
    procedure UndoSetFlags(AUndo: TRegUndoList;
      AOldI, AOldM, AOldS: Boolean);
    procedure UndoRollback(AUndo: TRegUndoList; AMark: Integer);
    procedure ClearCapsInNode(ANode: TRegNode; AUndo: TRegUndoList);
    procedure ClearCapsInSeq(ASeq: TRegSequence; AUndo: TRegUndoList);
    procedure ClearCapsInAlt(AAlt: TRegAlternation; AUndo: TRegUndoList);
    procedure ApplyModifiers(ANode: TRegNode; out AOldI, AOldM, AOldS: Boolean);
    function CurrentFlags: Integer;
    function TryMatchSimpleAtom(ANode: TRegNode; APos: Integer;
      out AEndPos: Integer): Boolean;
    function TryMatchSimpleAtomBackward(ANode: TRegNode; APos: Integer;
      out AStartPos: Integer): Boolean;
    function ExecProgram(AAlt: TRegAlternation; AStart, AEndCheck: Integer;
      ARequireEnd: Boolean; AUndo: TRegUndoList; AMemo: TObject;
      out AEndPos: Integer; ABackward: Boolean): Boolean;
    function ExecLookaround(ANode: TRegNode; APos: Integer;
      AUndo: TRegUndoList; out AOK: Boolean): Boolean;
    function HasBackrefNode(ANode: TRegNode): Boolean;
    function HasBackrefSeq(ASeq: TRegSequence): Boolean;
    function HasBackrefAlt(AAlt: TRegAlternation): Boolean;
    function HasLookaroundNode(ANode: TRegNode): Boolean;
    function HasLookaroundSeq(ASeq: TRegSequence): Boolean;
    function HasLookaroundAlt(AAlt: TRegAlternation): Boolean;
    function NullableNode(ANode: TRegNode): Boolean;
    function NullableSeq(ASeq: TRegSequence): Boolean;
    function NullableAlt(AAlt: TRegAlternation): Boolean;
    function HasNullableQuantNode(ANode: TRegNode): Boolean;
    function HasNullableQuantSeq(ASeq: TRegSequence): Boolean;
    function HasNullableQuantAlt(AAlt: TRegAlternation): Boolean;
    procedure PikeCompileNode(ANode: TRegNode; AFlags: Byte);
    procedure PikeCompileAlt(AAlt: TRegAlternation; AFlags: Byte);
    procedure PikeCompileSeq(ASeq: TRegSequence; AFlags: Byte);
    procedure PikeCompileQuant(ATerm: TRegTerm; AFlags: Byte);
    function PikeGroupRangeNode(ANode: TRegNode; out ALo, AHi: Integer): Boolean;
    function PikeGroupRangeAlt(AAlt: TRegAlternation;
      out ALo, AHi: Integer): Boolean;
    procedure PikeEmitClear(ANode: TRegNode);
    procedure PikeCompile;
    function PikeNodeMatch(ANode: TRegNode; APos: Integer; AFlags: Byte;
      out AEndPos: Integer): Boolean;
    procedure PikeAddThread(ASlots: TPikeSlotList; APC: Integer;
      const ACaps: TRegCaps; APos: Integer; APool: TPikeThreadPool;
      AStartPos: Integer);
    function PikeSearch(AStart: Integer; ACList, ANList: TPikeSlotList;
      APool: TPikeThreadPool; AInjectStarts: Boolean; out AMatchStart,
      AEndPos: Integer; out ACaps: TRegCaps): Boolean;
    function ExecPikeAt(const S: UnicodeString; AStart: Integer;
      out AMatchStart, AMatchEnd: Integer): Boolean;
    function CharEq(A, B: WideChar): Boolean;
    function CodeCharEq(A, B: LongWord): Boolean;
    function SubjectAt(APos: Integer; out ACode: LongWord;
      out AUnits: Integer): Boolean;
    function SubjectBefore(APos: Integer; out ACode: LongWord;
      out AUnits: Integer): Boolean;
    function IsWordCodePoint(C: LongWord): Boolean;
    function IsWordChar(C: WideChar): Boolean;
    function IsLineTerm(C: WideChar): Boolean;
    function CharInClass(ANode: TRegNode; C: LongWord): Boolean;
    function MatchClass(ANode: TRegNode; APos: Integer;
      out AEndPos: Integer): Boolean;
    function PropertyMatch(ANode: TRegNode; C: LongWord): Boolean;
  public
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const APattern, AFlags: UnicodeString);
    destructor Destroy; override;
    function Get(const AName: UnicodeString): TJSValue; override;
    procedure Put(const AName: UnicodeString; AValue: TJSValue;
      AThrow: Boolean); override;
    // Перекомпиляция in-place для Annex B RegExp.prototype.compile:
    // атомарно разбирает новый pattern/flags, при ошибке оставляет старые.
    // EN: In-place recompile for Annex B RegExp.prototype.compile:
    // atomically parses new pattern/flags and keeps the old ones on error.
    procedure Recompile(const APattern, AFlags: UnicodeString);
    function ExecAt(const S: UnicodeString; AStart: Integer;
      out AMatchStart, AMatchEnd: Integer): Boolean;
    function GroupStart(AGroup: Integer): Integer;
    function GroupEnd(AGroup: Integer): Integer;
    property GroupCount: Integer read FGroupCount;
    property Source: UnicodeString read FSource;
    property Flags: UnicodeString read FFlags;
    property Global: Boolean read FGlobal;
    property IgnoreCase: Boolean read FIgnoreCase;
    property Multiline: Boolean read FMultiline;
    property Sticky: Boolean read FSticky;
    property DotAll: Boolean read FDotAll;
    property HasIndices: Boolean read FHasIndices;
    property Unicode: Boolean read FUnicode;
    property UnicodeSets: Boolean read FUnicodeSets;
    property LastIndex: Integer read FLastIndex write FLastIndex;
    function GroupName(AGroup: Integer): UnicodeString;
    function GroupNameRaw(AGroup: Integer): UnicodeString;
    function HasNamedGroups: Boolean;
  end;

  TRegExpSupport = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FRegExpCtor: TJSFunction;
    FHost: TJSFunctionHost;
    function ToStringValue(const AValue: TJSValue): UnicodeString;
    function ToLengthNumber(const AValue: TJSValue): Double;
    function ToIntegerOrInfinity(const AValue: TJSValue): Double;
    function ToUint32Value(const AValue: TJSValue): Int64;
    function AdvanceStringIndex(const S: UnicodeString; AIndex: Double;
      AUnicode: Boolean): Double;
    procedure SetLastIndexValue(const AR: TJSValue; const AValue: TJSValue);
    procedure SetLastIndexNumber(const AR: TJSValue; AIndex: Double);
    function GetLastIndexLength(const AR: TJSValue): Double;
    function IsRegExpValue(const AValue: TJSValue): Boolean;
    function RegExpExecValue(const AR: TJSValue;
      const S: UnicodeString): TJSValue;
    function SpeciesConstructor(const AObject: TJSObject;
      ADefault: TJSFunction): TJSFunction;
    function SameValueValue(const A, B: TJSValue): Boolean;
    function IsNegativeZeroNumber(const AValue: Double): Boolean;
    function ToObjectValue(const AValue: TJSValue): TJSObject;
    procedure AppendStringPart(var AResult: UnicodeString;
      const APart: UnicodeString);
    function GetSubstitution(const AMatched, S: UnicodeString; APosition: Int64;
      ACaptures: TJSValueList; const ANamedCaptures: TJSValue;
      const ATemplate: UnicodeString): UnicodeString;
    procedure CreateDataPropertyOrThrow(AObject: TJSObject; AIndex: Int64;
      const AValue: TJSValue);
    function SpeciesGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RegExpConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ExecCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function TestCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CompileCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ToStringCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoSource(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoGlobal(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoIgnoreCase(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoMultiline(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoSticky(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoDotAll(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoHasIndices(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoUnicode(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoUnicodeSets(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ProtoFlags(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function LegacyAliasGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function LegacyInputSetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure RequireLegacyReceiver(const AThis: TJSValue);
    function LegacyValue(const AThis: TJSValue;
      ACode: Integer): TJSValue;
    function EscapeCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SymbolSearchCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SymbolMatchCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SymbolReplaceCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SymbolMatchAllCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function SymbolSplitCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function RegExpStringIteratorNext(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function RegExpStringIteratorSelf(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure DefineSymbolMethod(AObject: TJSObject; const AName: TJSValue;
      const ANameText: UnicodeString; ACallback: TJSFunctionCallback;
      ALength: Integer; AUserData: Pointer);
    procedure DefineMethod(AObject: TJSObject; const AName: AnsiString;
      ACallback: TJSFunctionCallback; ALength: Integer);
    procedure DefineAccessor(AObject: TJSObject; const AName: AnsiString;
      AGetter: TJSFunctionCallback);
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject);
    property Host: TJSFunctionHost read FHost write FHost;
    procedure Setup;
  end;

function CreateRegExp(AHeap: TJSHeap; const APattern, AFlags: UnicodeString): TJSRegExp;
function RegExpExecArray(AHeap: TJSHeap; ARegExp: TJSRegExp;
  const S: UnicodeString; out AMatchStart, AMatchEnd: Integer): TJSArray;
// ES2020 RegExp String Iterator для String.prototype.matchAll.
// EN: ES2020 RegExp String Iterator for String.prototype.matchAll.
function CreateRegExpStringIterator(AHeap: TJSHeap; const ARegExp: TJSValue;
  const S: UnicodeString; AGlobal, AFullUnicode: Boolean): TJSValue;
// GetSubstitution для строкового replacer (используется также String.replace
// fallback-путём в jsstdlib для единой семантики $&/$`/$'/$n/$<name>).
// EN: GetSubstitution for a string replacer (also used by the String.replace
// fallback path in jsstdlib for unified $&/$`/$'/$n/$<name> semantics).
function GetSubstitutionValue(const AMatched, S: UnicodeString;
  APosition: Int64; ACaptures: TJSValueList; const ANamedCaptures: TJSValue;
  const ATemplate: UnicodeString): UnicodeString;
// Ранняя валидация regexp-литерала из jsparser: только разбор pattern/flags
// тем же TRegParser, без TJSHeap/GC/JS-объектов; ошибки — EJSThrow с
// префиксом 'SyntaxError: '.
// EN: Early regexp-literal validation for jsparser: parses pattern/flags with
// the same TRegParser, without TJSHeap/GC/JS objects; errors are EJSThrow with
// the 'SyntaxError: ' prefix.
procedure ValidateRegExpLiteral(const APattern, AFlags: UnicodeString);

implementation

procedure FreeRangeObjects(AList: TRegRangeList); forward;
function IsSimpleAnchoredQuantAlt(AAlt: TRegAlternation): Boolean; forward;
function ComplementRanges(A: TRegRangeList): TRegRangeList; forward;
function CaseCloseRanges(AList: TRegRangeList): TRegRangeList; forward;

constructor TRegRange.Create(ALo, AHi: LongWord);
begin
  inherited Create;
  Lo := ALo;
  Hi := AHi;
end;

constructor TRegRangeList.Create;
begin
  inherited Create;
  Invalidate;
end;

procedure TRegRangeList.Invalidate;
begin
  FNormalized := False;
  FAsciiMaskLo := 0;
  FAsciiMaskHi := 0;
end;

function TRegRangeList.RangeAt(AIndex: Integer): TRegRange;
begin
  Result := TRegRange(Items[AIndex]);
end;

procedure TRegRangeList.AddRange(ALo, AHi: LongWord);
begin
  Invalidate;
  inherited Add(Pointer(TRegRange.Create(ALo, AHi)));
end;

// Любое изменение состава списка сбрасывает кэш нормализации/ASCII-маску.
// EN: Any list mutation invalidates normalization state and ASCII masks.
function TRegRangeList.Add(Item: Pointer): Integer;
begin
  Invalidate;
  Result := inherited Add(Item);
end;

procedure TRegRangeList.Insert(AIndex: Integer; Item: Pointer);
begin
  Invalidate;
  inherited Insert(AIndex, Item);
end;

procedure TRegRangeList.Delete(AIndex: Integer);
begin
  Invalidate;
  inherited Delete(AIndex);
end;

procedure TRegRangeList.Clear;
begin
  inherited Clear;
  Invalidate;
end;

// Вызывается только для отсортированного списка без пересечений и смежных
// диапазонов (после Normalize): строит ASCII-маску 0..127 и включает
// бинарный поиск в Contains.
// EN: Called only for sorted, non-overlapping, non-adjacent ranges (after
// EN: Normalize): builds the 0..127 ASCII mask and enables binary search.
procedure TRegRangeList.MarkNormalized;
var
  I, K, Lo, Hi: Integer;
  R: TRegRange;
begin
  FAsciiMaskLo := 0;
  FAsciiMaskHi := 0;
  for I := 0 to Count - 1 do
  begin
    R := RangeAt(I);
    if R.Lo > 127 then
      Break;
    Lo := Integer(R.Lo);
    if R.Hi > 127 then
      Hi := 127
    else
      Hi := Integer(R.Hi);
    for K := Lo to Hi do
      if K < 64 then
        FAsciiMaskLo := FAsciiMaskLo or (QWord(1) shl K)
      else
        FAsciiMaskHi := FAsciiMaskHi or (QWord(1) shl (K - 64));
  end;
  FNormalized := True;
end;

// Копирует готовый нормализованный список (например, из кэша свойств) без
// сортировки и сохраняет FNormalized/ASCII-маску, если источник нормализован.
// EN: Copies a ready normalized list (e.g. property cache) without sorting
// EN: and preserves FNormalized/ASCII mask when the source is normalized.
procedure TRegRangeList.AssignNormalized(ASource: TRegRangeList);
var
  I: Integer;
  R: TRegRange;
begin
  if Count > 0 then
  begin
    for I := 0 to Count - 1 do
      RangeAt(I).Free;
  end;
  inherited Clear;
  if ASource = nil then
  begin
    MarkNormalized;
    Exit;
  end;
  for I := 0 to ASource.Count - 1 do
  begin
    R := ASource.RangeAt(I);
    inherited Add(Pointer(TRegRange.Create(R.Lo, R.Hi)));
  end;
  if ASource.FNormalized then
  begin
    FAsciiMaskLo := ASource.FAsciiMaskLo;
    FAsciiMaskHi := ASource.FAsciiMaskHi;
    FNormalized := True;
  end
  else
    Invalidate;
end;

// Объединяет текущий список с другим: два нормализованных списка сливаются
// за O(N+M), иначе диапазоны дописываются с последующей нормализацией.
// EN: Merges another list into this one: two normalized lists merge in O(N+M),
// EN: otherwise ranges are appended and normalization stays deferred.
procedure TRegRangeList.MergeNormalized(ASource: TRegRangeList);
var
  I, J: Integer;
  RA, RB: TRegRange;
  M: TRegRangeList;
  Lo, Hi: LongWord;
begin
  if (ASource = nil) or (ASource.Count = 0) then
    Exit;
  if Count = 0 then
  begin
    AssignNormalized(ASource);
    Exit;
  end;
  if not (FNormalized and ASource.FNormalized) then
  begin
    for I := 0 to ASource.Count - 1 do
    begin
      RA := ASource.RangeAt(I);
      AddRange(RA.Lo, RA.Hi);
    end;
    Exit;
  end;
  M := TRegRangeList.Create;
  try
    I := 0;
    J := 0;
    while (I < Count) and (J < ASource.Count) do
    begin
      RA := RangeAt(I);
      RB := ASource.RangeAt(J);
      if RA.Hi + 1 < RB.Lo then
      begin
        M.AddRange(RA.Lo, RA.Hi);
        Inc(I);
      end
      else if RB.Hi + 1 < RA.Lo then
      begin
        M.AddRange(RB.Lo, RB.Hi);
        Inc(J);
      end
      else
      begin
        if RA.Lo < RB.Lo then Lo := RA.Lo else Lo := RB.Lo;
        if RA.Hi > RB.Hi then Hi := RA.Hi else Hi := RB.Hi;
        Inc(I);
        Inc(J);
        // Поглощаем последующие диапазоны, ставшие смежными после слияния.
        // EN: Absorb following ranges that became adjacent after merging.
        while True do
        begin
          if (I < Count) and (RangeAt(I).Lo <= Hi + 1) then
          begin
            if RangeAt(I).Hi > Hi then Hi := RangeAt(I).Hi;
            Inc(I);
          end
          else if (J < ASource.Count) and
            (ASource.RangeAt(J).Lo <= Hi + 1) then
          begin
            if ASource.RangeAt(J).Hi > Hi then
              Hi := ASource.RangeAt(J).Hi;
            Inc(J);
          end
          else
            Break;
        end;
        M.AddRange(Lo, Hi);
      end;
    end;
    while I < Count do
    begin
      RA := RangeAt(I);
      M.AddRange(RA.Lo, RA.Hi);
      Inc(I);
    end;
    while J < ASource.Count do
    begin
      RB := ASource.RangeAt(J);
      M.AddRange(RB.Lo, RB.Hi);
      Inc(J);
    end;
    M.MarkNormalized;
    for I := 0 to Count - 1 do
      RangeAt(I).Free;
    inherited Clear;
    for I := 0 to M.Count - 1 do
      inherited Add(M.Items[I]);
    FAsciiMaskLo := M.FAsciiMaskLo;
    FAsciiMaskHi := M.FAsciiMaskHi;
    FNormalized := True;
    // Указатели перенесены в текущий список; M не должен освобождать их.
    // EN: Pointers moved to this list; M must not free them.
    M.Clear;
  finally
    M.Free;
  end;
end;

function TRegRangeList.Contains(ACode: LongWord): Boolean;
var
  L, R, M: Integer;
  RR: TRegRange;
begin
  if FNormalized then
  begin
    if ACode < 128 then
    begin
      if ACode < 64 then
        Exit((FAsciiMaskLo and (QWord(1) shl ACode)) <> 0)
      else
        Exit((FAsciiMaskHi and (QWord(1) shl (ACode - 64))) <> 0);
    end;
    L := 0;
    R := Count - 1;
    while L <= R do
    begin
      M := (L + R) div 2;
      RR := RangeAt(M);
      if ACode < RR.Lo then
        R := M - 1
      else if ACode > RR.Hi then
        L := M + 1
      else
        Exit(True);
    end;
    Exit(False);
  end;
  // Ненормализованный список: линейный fallback сохраняет корректность.
  // EN: Unnormalized list: linear fallback preserves correctness.
  for L := 0 to Count - 1 do
  begin
    RR := RangeAt(L);
    if (ACode >= RR.Lo) and (ACode <= RR.Hi) then
      Exit(True);
  end;
  Result := False;
end;

constructor TRegIndex.Create(AIndex: Integer);
begin
  inherited Create;
  Index := AIndex;
end;

function TRegIndexList.IndexAt(AIndex: Integer): Integer;
begin
  Result := TRegIndex(Items[AIndex]).Index;
end;

procedure TRegIndexList.AddIndex(AIndex: Integer);
begin
  inherited Add(Pointer(TRegIndex.Create(AIndex)));
end;

destructor TRegIndexList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TObject(Items[I]).Free;
  inherited Destroy;
end;

constructor TRegNode.Create(AKind: TRegNodeKind);
begin
  inherited Create;
  Kind := AKind;
  Code := 0;
  SetId := -1;
  Negated := False;
  Ranges := nil;
  Strings := nil;
  GroupIndex := 0;
  GroupIndices := nil;
  Name := '';
  Child := nil;
  LookNegative := False;
  ModAdd := 0;
  ModRemove := 0;
end;

destructor TRegNode.Destroy;
var
  I: Integer;
begin
  if Ranges <> nil then
  begin
    for I := 0 to Ranges.Count - 1 do
      Ranges.RangeAt(I).Free;
    Ranges.Free;
  end;
  if Strings <> nil then
    Strings.Free;
  if GroupIndices <> nil then
    GroupIndices.Free;
  if Child <> nil then
    Child.Free;
  inherited Destroy;
end;

constructor TRegTerm.Create(AAtom: TRegNode);
begin
  inherited Create;
  Atom := AAtom;
  HasQuant := False;
  Min := 1;
  Max := 1;
  Greedy := True;
end;

destructor TRegTerm.Destroy;
begin
  Atom.Free;
  inherited Destroy;
end;

function TRegSequence.TermAt(AIndex: Integer): TRegTerm;
begin
  Result := TRegTerm(Items[AIndex]);
end;

procedure TRegSequence.AddTerm(ATerm: TRegTerm);
begin
  inherited Add(Pointer(ATerm));
end;

destructor TRegSequence.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TermAt(I).Free;
  inherited Destroy;
end;

function TRegAlternation.SeqAt(AIndex: Integer): TRegSequence;
begin
  Result := TRegSequence(Items[AIndex]);
end;

procedure TRegAlternation.AddSeq(ASeq: TRegSequence);
begin
  inherited Add(Pointer(ASeq));
end;

destructor TRegAlternation.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    SeqAt(I).Free;
  inherited Destroy;
end;

type
  // Множество строк/символов для v-режима: Ranges хранит однокодовые
  // элементы, Strings — строки из 2+ кодовых точек (после Normalize).
  // EN: Character/string set for v mode: Ranges holds one-code-point members,
  // EN: Strings holds strings of 2+ code points (after Normalize).
  TRegClassSet = class
  public
    Ranges: TRegRangeList;
    Strings: TJSStringList;
    // Синтаксический MayContainStrings: учитывается для запрета negated
    // классов даже если set-операция затем удалила все строки.
    // EN: Syntactic MayContainStrings: used to reject negated classes even
    // EN: when later set operations remove all strings.
    MayContainStrings: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure AddRange(ALo, AHi: LongWord);
    procedure AddString(const AStr: UnicodeString);
    procedure MergeFrom(AOther: TRegClassSet);
    procedure Normalize(AIgnoreCase: Boolean);
  end;

  TRegParser = class
  private
    FPattern: UnicodeString;
    FIndex: Integer;
    FGroupCount: Integer;
    FTotalGroups: Integer;
    FGroupNames: TStringList;
    FAllNames: TStringList;
    FUnicode: Boolean;
    FUnicodeSets: Boolean;
    FIgnoreCase: Boolean;
    FIDStart: Integer;
    FIDContinue: Integer;
    FHeap: TJSHeap;
    function Peek: WideChar;
    function PeekAt(AOffset: Integer): WideChar;
    procedure Advance;
    procedure Error(const AMessage: AnsiString);
    function ParseAlternation: TRegAlternation;
    function ParseSequence: TRegSequence;
    function ParseTerm: TRegTerm;
    function ParseAtom: TRegNode;
    function ParseClass: TRegNode;
    function ParseClassV: TRegNode;
    function ParseClassVSet: TRegClassSet;
    function ParseEscape(AInClass: Boolean): TRegNode;
    procedure ParseQ(ATerm: TRegTerm);
    function ReadHex(ACount: Integer): WideChar;
    function ReadHexValue(ACount: Integer): LongWord;
    procedure CollectAltNames(AAlt: TRegAlternation; AOut: TStringList);
    procedure CollectSeqNames(ASeq: TRegSequence; AOut: TStringList);
    procedure CollectNodeNames(ANode: TRegNode; AOut: TStringList);
    procedure ResolveAltBackrefs(AAlt: TRegAlternation);
    procedure ResolveSeqBackrefs(ASeq: TRegSequence);
    procedure ResolveNodeBackrefs(ANode: TRegNode);
    procedure ValidateAndResolve(AAlt: TRegAlternation);
  public
    constructor Create(const APattern: UnicodeString; AUnicode, AUnicodeSets,
      AIgnoreCase: Boolean; AHeap: TJSHeap = nil);
    destructor Destroy; override;
    property GroupCount: Integer read FGroupCount;
    property GroupNames: TStringList read FGroupNames;
  end;

function IsHexChar(C: WideChar): Boolean; forward;
function AppendCodePoint(const S: UnicodeString; C: LongWord): UnicodeString; forward;
function DecodeRegExpGroupName(const APattern: UnicodeString; var AIndex: Integer;
  out AName: UnicodeString): Boolean; forward;
procedure CollectNamedGroupNames(const APattern: UnicodeString;
  AUnicodeSets: Boolean; AList: TStringList; AIdStart, AIdContinue: Integer);
  forward;
function IsValidRegExpIdentifierName(const AName: UnicodeString;
  AIdStart, AIdContinue: Integer): Boolean; forward;

// Предварительный подсчёт capturing groups: нужен, чтобы отличить
// multi-digit backreference от legacy-octal fallback. Игнорирует `(?:`,
// lookahead, escaped-скобки и содержимое character class.
// EN: Pre-count capturing groups: needed to distinguish multi-digit backreference from legacy-octal
// EN: fallback. Ignores `(?:`, lookahead, escaped brackets, and character-class contents.
function CountCapturingGroups(const APattern: UnicodeString;
  AUnicodeSets: Boolean): Integer;
var
  I, ClassDepth: Integer;
  C: WideChar;
  InClass: Boolean;
begin
  Result := 0;
  I := 1;
  InClass := False;
  ClassDepth := 0;
  while I <= Length(APattern) do
  begin
    C := APattern[I];
    if C = '\' then
    begin
      Inc(I, 2);
      Continue;
    end;
    if InClass then
    begin
      if AUnicodeSets then
      begin
        if C = '[' then
          Inc(ClassDepth)
        else if C = ']' then
        begin
          Dec(ClassDepth);
          if ClassDepth <= 0 then
            InClass := False;
        end;
      end
      else if C = ']' then
        InClass := False;
      Inc(I);
      Continue;
    end;
    if C = '[' then
    begin
      InClass := True;
      ClassDepth := 1;
      Inc(I);
      Continue;
    end;
    if C = '(' then
    begin
      if (I < Length(APattern)) and (APattern[I + 1] = '?') then
      begin
        // `(?<name>` — capturing, `(?<=`/`(?<!` — lookbehind (not a group).
        // EN: `(?<name>` is capturing; `(?<=`/`(?<!` is lookbehind (not a group).
        if (I + 2 <= Length(APattern)) and (APattern[I + 2] = '<') and
          ((I + 3 > Length(APattern)) or
           ((APattern[I + 3] <> '=') and (APattern[I + 3] <> '!'))) then
          Inc(Result);
        Inc(I, 2);
        Continue;
      end;
      Inc(Result);
    end;
    Inc(I);
  end;
end;

constructor TRegParser.Create(const APattern: UnicodeString; AUnicode,
  AUnicodeSets, AIgnoreCase: Boolean; AHeap: TJSHeap);
begin
  inherited Create;
  FPattern := APattern;
  FIndex := 1;
  FUnicode := AUnicode;
  FUnicodeSets := AUnicodeSets;
  FIgnoreCase := AIgnoreCase;
  FHeap := AHeap;
  FGroupCount := 0;
  FTotalGroups := CountCapturingGroups(APattern, AUnicodeSets);
  FGroupNames := TStringList.Create;
  FAllNames := TStringList.Create;
  if not JSUnicodeResolveProperty('', 'ID_Start', FIDStart) then
    FIDStart := -1;
  if not JSUnicodeResolveProperty('', 'ID_Continue', FIDContinue) then
    FIDContinue := -1;
  CollectNamedGroupNames(APattern, AUnicodeSets, FAllNames, FIDStart,
    FIDContinue);
end;

destructor TRegParser.Destroy;
begin
  FAllNames.Free;
  FGroupNames.Free;
  inherited Destroy;
end;

function TRegParser.Peek: WideChar;
begin
  Result := PeekAt(0);
end;

function TRegParser.PeekAt(AOffset: Integer): WideChar;
var
  P: Integer;
begin
  P := FIndex + AOffset;
  if (P >= 1) and (P <= Length(FPattern)) then
    Result := FPattern[P]
  else
    Result := #0;
end;

procedure TRegParser.Advance;
begin
  if FIndex <= Length(FPattern) then
    Inc(FIndex);
end;

procedure TRegParser.Error(const AMessage: AnsiString);
begin
  raise EJSThrow.Create('SyntaxError: ' + AMessage, nil, 0, 0);
end;

function IsHexChar(C: WideChar): Boolean;
begin
  Result := ((C >= '0') and (C <= '9')) or
    ((C >= 'a') and (C <= 'f')) or ((C >= 'A') and (C <= 'F'));
end;

function IsHighSurrogate(C: WideChar): Boolean;
begin
  Result := (Ord(C) >= $D800) and (Ord(C) <= $DBFF);
end;

function IsLowSurrogate(C: WideChar): Boolean;
begin
  Result := (Ord(C) >= $DC00) and (Ord(C) <= $DFFF);
end;

function UnicodeCodePoint(C, Next: WideChar; out AUnits: Integer): LongWord;
begin
  if IsHighSurrogate(C) and IsLowSurrogate(Next) then
  begin
    AUnits := 2;
    Result := $10000 + ((Ord(C) - $D800) shl 10) + (Ord(Next) - $DC00);
  end
  else
  begin
    AUnits := 1;
    Result := Ord(C);
  end;
end;

function AppendCodePoint(const S: UnicodeString; C: LongWord): UnicodeString;
begin
  if C <= $FFFF then
    Result := S + WideChar(C)
  else
  begin
    Result := S + WideChar($D800 + ((C - $10000) shr 10));
    Result := Result + WideChar($DC00 + ((C - $10000) and $3FF));
  end;
end;

// Простая свёртка регистра для Unicode `u`/`v` + `i`: таблица jsunicode
// (полные простые пары CaseFolding C/S для BMP и supplementary planes).
// EN: Simple case fold for Unicode `u`/`v` + `i`: jsunicode table (full
// EN: CaseFolding C/S simple pairs across BMP and supplementary planes).
function SimpleFoldCodePoint(C: LongWord): LongWord;
begin
  Result := JSUnicodeSimpleFold(C);
end;

// Сравнивает свёрнутую строку AFolded с префиксом ASubject, начиная с
// нулевой позиции AStart, по кодовым точкам. AUnits — число UTF-16 единиц
// subject, поглощённых совпадением. Нужно для v-режимных строковых классов,
// где строки могут содержать astral-символы.
// EN: Compares folded string AFolded with the subject prefix at zero-based
// EN: AStart code point by code point. AUnits is the subject UTF-16 units
// EN: consumed. Used for v-mode string classes that may hold astral text.
function MatchFoldedStringAt(const ASubject, AFolded: UnicodeString;
  AStart: Integer; out AUnits: Integer): Boolean;
var
  SI, TI, SUnits, TUnits: Integer;
  SC, TC, SNext, TNext: WideChar;
  SCp, TCp: LongWord;
begin
  AUnits := 0;
  SI := AStart;
  TI := 1;
  while TI <= Length(AFolded) do
  begin
    if SI >= Length(ASubject) then
      Exit(False);
    SC := ASubject[SI + 1];
    if SI + 1 < Length(ASubject) then
      SNext := ASubject[SI + 2]
    else
      SNext := #0;
    SCp := UnicodeCodePoint(SC, SNext, SUnits);
    TC := AFolded[TI];
    if TI < Length(AFolded) then
      TNext := AFolded[TI + 1]
    else
      TNext := #0;
    TCp := UnicodeCodePoint(TC, TNext, TUnits);
    if SimpleFoldCodePoint(SCp) <> TCp then
      Exit(False);
    Inc(SI, SUnits);
    Inc(TI, TUnits);
    Inc(AUnits, SUnits);
  end;
  Result := True;
end;

function FoldString(const S: UnicodeString): UnicodeString;
var
  I, Units: Integer;
  C, Next: WideChar;
  Cp: LongWord;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if I < Length(S) then
      Next := S[I + 1]
    else
      Next := #0;
    Cp := UnicodeCodePoint(C, Next, Units);
    Result := AppendCodePoint(Result, SimpleFoldCodePoint(Cp));
    Inc(I, Units);
  end;
end;

// Обратное сопоставление свёрнутой строки с суффиксом subject, заканчивающимся
// на AEnd. Возвращает AUnits — число поглощённых UTF-16 единиц subject.
// EN: Backward match of a folded string against the subject suffix ending at
// EN: AEnd. AUnits is the number of consumed UTF-16 subject units.
function MatchFoldedStringBefore(const ASubject, AFolded: UnicodeString;
  AEnd: Integer; out AUnits: Integer): Boolean;
var
  Target: array of LongWord;
  SI, TI, Units: Integer;
  C, Next: WideChar;
  Cp: LongWord;
begin
  AUnits := 0;
  SetLength(Target, 0);
  SI := 1;
  while SI <= Length(AFolded) do
  begin
    C := AFolded[SI];
    if SI < Length(AFolded) then
      Next := AFolded[SI + 1]
    else
      Next := #0;
    Cp := UnicodeCodePoint(C, Next, Units);
    SetLength(Target, Length(Target) + 1);
    Target[High(Target)] := Cp;
    Inc(SI, Units);
  end;
  TI := High(Target);
  SI := AEnd;
  while TI >= 0 do
  begin
    if SI <= 0 then
      Exit(False);
    C := ASubject[SI];
    if (SI >= 2) and IsLowSurrogate(C) and IsHighSurrogate(ASubject[SI - 1]) then
    begin
      Cp := $10000 + ((Ord(ASubject[SI - 1]) - $D800) shl 10) +
        (Ord(C) - $DC00);
      Units := 2;
    end
    else
    begin
      Cp := Ord(C);
      Units := 1;
    end;
    if SimpleFoldCodePoint(Cp) <> Target[TI] then
      Exit(False);
    Inc(AUnits, Units);
    Dec(SI, Units);
    Dec(TI);
  end;
  Result := True;
end;

function StringCodePointCount(const S: UnicodeString): Integer;
var
  I, Units: Integer;
  C, Next: WideChar;
begin
  Result := 0;
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    if I < Length(S) then
      Next := S[I + 1]
    else
      Next := #0;
    UnicodeCodePoint(C, Next, Units);
    Inc(I, Units);
    Inc(Result);
  end;
end;

function IsValidRegExpIdentifierName(const AName: UnicodeString;
  AIdStart, AIdContinue: Integer): Boolean;
var
  I, Units: Integer;
  C, Next: WideChar;
  CP: LongWord;
  First: Boolean;
begin
  Result := False;
  if AName = '' then
    Exit;
  I := 1;
  First := True;
  while I <= Length(AName) do
  begin
    C := AName[I];
    if I < Length(AName) then
      Next := AName[I + 1]
    else
      Next := #0;
    CP := UnicodeCodePoint(C, Next, Units);
    if First then
    begin
      if not ((CP = $24) or (CP = $5F) or
        ((AIdStart >= 0) and JSUnicodeSetHas(AIdStart, CP))) then
        Exit(False);
      First := False;
    end
    else if not ((CP = $24) or (CP = $5F) or (CP = $200C) or
      (CP = $200D) or
      ((AIdContinue >= 0) and JSUnicodeSetHas(AIdContinue, CP))) then
      Exit(False);
    Inc(I, Units);
  end;
  Result := True;
end;

// Чтение RegExpIdentifierName внутри `(?<...>` или `\k<...>`: декодирует
// \uXXXX и \u{...} в UTF-16; AIndex указывает на первый символ имени и
// после успеха сдвигается за '>'.
// EN: Reads RegExpIdentifierName inside `(?<...>` or `\k<...>`: decodes
// EN: \uXXXX and \u{...} to UTF-16; AIndex points at the first name char
// EN: and is advanced past '>' on success.
function DecodeRegExpGroupName(const APattern: UnicodeString; var AIndex: Integer;
  out AName: UnicodeString): Boolean;
var
  N: Int64;
  Count, K, D: Integer;
  Ch: WideChar;
begin
  Result := False;
  AName := '';
  while (AIndex <= Length(APattern)) and (APattern[AIndex] <> '>') do
  begin
    Ch := APattern[AIndex];
    if Ch = '\' then
    begin
      Inc(AIndex);
      if (AIndex > Length(APattern)) or (APattern[AIndex] <> 'u') then
        Exit(False);
      Inc(AIndex);
      if (AIndex <= Length(APattern)) and (APattern[AIndex] = '{') then
      begin
        Inc(AIndex);
        N := 0;
        Count := 0;
        while (AIndex <= Length(APattern)) and (APattern[AIndex] <> '}') do
        begin
          Ch := APattern[AIndex];
          if not IsHexChar(Ch) then
            Exit(False);
          if Ch <= '9' then D := Ord(Ch) - Ord('0')
          else if Ch <= 'F' then D := Ord(Ch) - Ord('A') + 10
          else D := Ord(Ch) - Ord('a') + 10;
          N := N * 16 + D;
          if N > $10FFFF then
            Exit(False);
          Inc(Count);
          Inc(AIndex);
        end;
        if (AIndex > Length(APattern)) or (APattern[AIndex] <> '}') or
          (Count = 0) then
          Exit(False);
        Inc(AIndex);
        AName := AppendCodePoint(AName, LongWord(N));
      end
      else
      begin
        if AIndex + 3 > Length(APattern) then
          Exit(False);
        N := 0;
        for K := 1 to 4 do
        begin
          Ch := APattern[AIndex];
          if not IsHexChar(Ch) then
            Exit(False);
          if Ch <= '9' then D := Ord(Ch) - Ord('0')
          else if Ch <= 'F' then D := Ord(Ch) - Ord('A') + 10
          else D := Ord(Ch) - Ord('a') + 10;
          N := N * 16 + D;
          Inc(AIndex);
        end;
        AName := AName + WideChar(LongWord(N));
      end;
    end
    else
    begin
      AName := AName + Ch;
      Inc(AIndex);
    end;
  end;
  if (AIndex > Length(APattern)) or (APattern[AIndex] <> '>') then
    Exit(False);
  Inc(AIndex);
  Result := True;
end;

// Предварительный проход по шаблону: собирает все объявленные имена групп,
// чтобы forward-ссылки \k<name> разрешались до встречи с объявлением.
// EN: Preliminary pattern scan collecting all declared group names so forward
// EN: \k<name> references resolve before the declaration is parsed.
procedure CollectNamedGroupNames(const APattern: UnicodeString;
  AUnicodeSets: Boolean; AList: TStringList; AIdStart, AIdContinue: Integer);
var
  I, J, ClassDepth: Integer;
  C: WideChar;
  InClass: Boolean;
  Name: UnicodeString;
begin
  I := 1;
  InClass := False;
  ClassDepth := 0;
  while I <= Length(APattern) do
  begin
    C := APattern[I];
    if C = '\' then
    begin
      Inc(I, 2);
      Continue;
    end;
    if InClass then
    begin
      if AUnicodeSets then
      begin
        if C = '[' then
          Inc(ClassDepth)
        else if C = ']' then
        begin
          Dec(ClassDepth);
          if ClassDepth <= 0 then
            InClass := False;
        end;
      end
      else if C = ']' then
        InClass := False;
      Inc(I);
      Continue;
    end;
    if C = '[' then
    begin
      InClass := True;
      ClassDepth := 1;
      Inc(I);
      Continue;
    end;
    if C = '(' then
    begin
      if (I < Length(APattern)) and (APattern[I + 1] = '?') then
      begin
        if (I + 2 <= Length(APattern)) and (APattern[I + 2] = '<') then
        begin
          if (I + 3 <= Length(APattern)) and
            ((APattern[I + 3] = '=') or (APattern[I + 3] = '!')) then
          begin
            Inc(I, 4);
            Continue;
          end;
          J := I + 3;
          if DecodeRegExpGroupName(APattern, J, Name) then
          begin
            // В FAllNames попадают только синтаксически валидные имена:
            // иначе \k<invalid> мог бы разрешиться по имени из ошибочной
            // декларации до основной проверки ParseAtom.
            // EN: Only syntactically valid names enter FAllNames; otherwise
            // \k<invalid> could resolve through an invalid declaration before
            // ParseAtom performs the real validation.
            if IsValidRegExpIdentifierName(Name, AIdStart, AIdContinue) then
              AList.Add(Name);
            I := J;
            Continue;
          end;
          Inc(I, 3);
          Continue;
        end;
        Inc(I, 2);
        Continue;
      end;
      Inc(I);
      Continue;
    end;
    Inc(I);
  end;
end;

function TRegParser.ReadHexValue(ACount: Integer): LongWord;
var
  I, V, D: Integer;
  C: WideChar;
begin
  V := 0;
  for I := 1 to ACount do
  begin
    C := Peek;
    if (C >= '0') and (C <= '9') then D := Ord(C) - Ord('0')
    else if (C >= 'a') and (C <= 'f') then D := Ord(C) - Ord('a') + 10
    else if (C >= 'A') and (C <= 'F') then D := Ord(C) - Ord('A') + 10
    else Error('invalid escape');
    V := V * 16 + D;
    Advance;
  end;
  Result := LongWord(V);
end;

function TRegParser.ReadHex(ACount: Integer): WideChar;
begin
  Result := WideChar(ReadHexValue(ACount));
end;

// alternation := sequence ('|' sequence)*; порядок ветвей важен для backtracking.
// EN: alternation := sequence ('|' sequence)*; branch order matters for backtracking.
function TRegParser.ParseAlternation: TRegAlternation;
begin
  Result := TRegAlternation.Create;
  try
    Result.AddSeq(ParseSequence);
    while Peek = '|' do
    begin
      Advance;
      Result.AddSeq(ParseSequence);
    end;
  except
    // Ошибка разбора внутри ветви не должна утекать частичное дерево.
    // EN: A parse error inside a branch must not leak the partial tree.
    Result.Free;
    Result := nil;
    raise;
  end;
end;

// sequence — список термов до '|', ')' или конца шаблона.
// EN: sequence is a list of terms up to '|', ')', or end of pattern.
function TRegParser.ParseSequence: TRegSequence;
begin
  Result := TRegSequence.Create;
  try
    while (FIndex <= Length(FPattern)) and (Peek <> '|') and (Peek <> ')') do
      Result.AddTerm(ParseTerm);
  except
    Result.Free;
    Result := nil;
    raise;
  end;
end;

// term := atom quantifier?; quantifier применяется к одному атому.
// EN: term := atom quantifier?; quantifier applies to one atom.
function TRegParser.ParseTerm: TRegTerm;
var
  Node: TRegNode;
begin
  Node := ParseAtom;
  Result := TRegTerm.Create(Node);
  try
    ParseQ(Result);
  except
    Result.Free;
    Result := nil;
    raise;
  end;
end;

// Квантификаторы *, +, ?, {m}, {m,}, {m,n}; '?' после них делает матч ленивым.
// EN: Quantifiers *, +, ?, {m}, {m,}, {m,n}; trailing '?' makes match lazy.
procedure TRegParser.ParseQ(ATerm: TRegTerm);
const
  // MV(DecimalDigits) по спецификации ограничен 2^53-1; внутренние поля
  // счётчиков Integer, поэтому после проверки порядка значения
  // насыщаются до High(Integer).
  // EN: MV(DecimalDigits) is bounded by 2^53-1 per spec; internal counters
  // are Integer, so values are saturated to High(Integer) after order check.
  QUANT_SAT = 9007199254740991;
var
  Min, Max: Integer;
  MinVal, MaxVal: Int64;
  C: WideChar;
  SaveIndex: Integer;
begin
  C := Peek;
  if C = '*' then
  begin
    Min := 0; Max := -1; Advance;
  end
  else if C = '+' then
  begin
    Min := 1; Max := -1; Advance;
  end
  else if C = '?' then
  begin
    Min := 0; Max := 1; Advance;
  end
  else if C = '{' then
  begin
    SaveIndex := FIndex;
    Advance;
    if (Peek < '0') or (Peek > '9') then
    begin
      // Non-Unicode Annex B: невалидный braced-квантификатор откатывается
      // к '{', который затем разбирается как литерал (если это не
      // InvalidBracedQuantifier в Atom-позиции).
      // EN: Non-Unicode Annex B: an invalid braced quantifier rewinds to '{',
      // which is then parsed as a literal unless it is an InvalidBracedQuantifier
      // in Atom position.
      FIndex := SaveIndex;
      Exit;
    end;
    MinVal := 0;
    while (Peek >= '0') and (Peek <= '9') do
    begin
      if MinVal > (QUANT_SAT div 10) then
        MinVal := QUANT_SAT
      else
      begin
        MinVal := MinVal * 10 + (Ord(Peek) - Ord('0'));
        if MinVal > QUANT_SAT then
          MinVal := QUANT_SAT;
      end;
      Advance;
    end;
    MaxVal := MinVal;
    if Peek = ',' then
    begin
      Advance;
      if Peek = '}' then
        MaxVal := -1
      else
      begin
        MaxVal := 0;
        while (Peek >= '0') and (Peek <= '9') do
        begin
          if MaxVal > (QUANT_SAT div 10) then
            MaxVal := QUANT_SAT
          else
          begin
            MaxVal := MaxVal * 10 + (Ord(Peek) - Ord('0'));
            if MaxVal > QUANT_SAT then
              MaxVal := QUANT_SAT;
          end;
          Advance;
        end;
      end;
    end;
    if Peek <> '}' then
    begin
      if FUnicode then
        Error('invalid quantifier');
      // Annex B non-Unicode: трактуем как литеральные символы.
      // EN: Annex B non-Unicode: treat as literal characters.
      FIndex := SaveIndex;
      Exit;
    end;
    Advance;
    if (MaxVal >= 0) and (MaxVal < MinVal) then
      Error('numbers out of order in quantifier');
    if MinVal > High(Integer) then
      Min := High(Integer)
    else
      Min := Integer(MinVal);
    if MaxVal < 0 then
      Max := -1
    else if MaxVal > High(Integer) then
      Max := High(Integer)
    else
      Max := Integer(MaxVal);
  end
  else
    Exit;
  if (ATerm.Atom.Kind = rnStart) or (ATerm.Atom.Kind = rnEnd) or
    (ATerm.Atom.Kind = rnWordBoundary) or
    (ATerm.Atom.Kind = rnNotWordBoundary) or
    (ATerm.Atom.Kind = rnLookbehind) then
    Error('nothing to repeat');
  // Lookahead квантифицируется только в Annex B non-Unicode
  // (QuantifiableAssertion); в u/v-режиме это early error.
  // EN: Lookahead is quantifiable only under Annex B non-Unicode
  // (QuantifiableAssertion); under u/v it is an early error.
  if (ATerm.Atom.Kind = rnLookahead) and (FUnicode or FUnicodeSets) then
    Error('nothing to repeat');
  ATerm.HasQuant := True;
  ATerm.Min := Min;
  ATerm.Max := Max;
  ATerm.Greedy := True;
  if Peek = '?' then
  begin
    ATerm.Greedy := False;
    Advance;
  end;
  // Повторный квантификатор после уже применённого — SyntaxError.
  // EN: Repeated quantifier after an already quantified atom is SyntaxError.
  if (Peek = '*') or (Peek = '+') or (Peek = '?') or
    ((Peek = '{') and (FIndex < Length(FPattern)) and
     (FPattern[FIndex + 1] >= '0') and (FPattern[FIndex + 1] <= '9')) then
    Error('nothing to repeat');
end;

// Атомы: группы/захваты/lookahead, классы, точки, ^/$ и escapes.
// EN: Atoms: groups/captures/lookahead, classes, dots, ^/$, and escapes.
function TRegParser.ParseAtom: TRegNode;
var
  C: WideChar;
  Child: TRegAlternation;
  GroupIndex, AddFlags, RemFlags, SeenFlags, D, J: Integer;
  GroupName: UnicodeString;
  NegFlags: Boolean;
begin
  C := Peek;
  if C = '(' then
  begin
    Advance;
    Result := TRegNode.Create(rnGroup);
    GroupIndex := 0;
    if Peek = '?' then
    begin
      Advance;
      C := Peek;
      Advance;
      if C = ':' then
        GroupIndex := 0
      else if C = '=' then
        Result.LookNegative := False
      else if C = '!' then
        Result.LookNegative := True
      else if (C = 'i') or (C = 'm') or (C = 's') or (C = '-') then
      begin
        AddFlags := 0;
        RemFlags := 0;
        SeenFlags := 0;
        NegFlags := False;
        while True do
        begin
          if C = '-' then
          begin
            if NegFlags then
              Error('invalid group');
            NegFlags := True;
          end
          else if (C = 'i') or (C = 'm') or (C = 's') then
          begin
            if C = 'i' then D := 1
            else if C = 'm' then D := 2
            else D := 4;
            // Каждый код набора модификаторов встречается не более одного раза
            // во всём (?add-rem:...), включая пересечение add и remove.
            // EN: Each modifier code point may appear at most once across the
            // EN: whole (?add-rem:...), including the add/rem overlap.
            if (SeenFlags and D) <> 0 then
              Error('duplicate regexp modifier');
            SeenFlags := SeenFlags or D;
            if NegFlags then
              RemFlags := RemFlags or D
            else
              AddFlags := AddFlags or D;
          end
          else if C = ':' then
          begin
            if NegFlags and (AddFlags = 0) and (RemFlags = 0) then
              Error('empty regexp modifiers');
            Break;
          end
          else
            Error('invalid group');
          C := Peek;
          Advance;
        end;
        Result.ModAdd := Byte(AddFlags);
        Result.ModRemove := Byte(RemFlags);
        GroupIndex := 0;
      end
      else if C = '<' then
      begin
        if (Peek = '=') or (Peek = '!') then
        begin
          Result.Kind := rnLookbehind;
          Result.LookNegative := Peek = '!';
          Advance;
          GroupIndex := 0;
        end
        else
        begin
        if not DecodeRegExpGroupName(FPattern, FIndex, GroupName) then
          Error('invalid named group');
        if not IsValidRegExpIdentifierName(GroupName, FIDStart, FIDContinue) then
          Error('invalid named group');
        Inc(FGroupCount);
        GroupIndex := FGroupCount;
        if GroupIndex > 200 then
          Error('too many groups');
        while FGroupNames.Count < GroupIndex do
          FGroupNames.Add('');
        FGroupNames[GroupIndex - 1] := GroupName;
        Result.Name := GroupName;
        end;
      end
      else
        Error('invalid group');
      if (C = '=') or (C = '!') then
      begin
        Result.Kind := rnLookahead;
      end;
    end
    else
    begin
      Inc(FGroupCount);
      GroupIndex := FGroupCount;
      if GroupIndex > 200 then
        Error('too many groups');
      while FGroupNames.Count < GroupIndex do
        FGroupNames.Add('');
    end;
    Child := ParseAlternation;
    if Peek <> ')' then
      Error('unterminated group');
    Advance;
    Result.Child := Child;
    if Result.Kind = rnGroup then
      Result.GroupIndex := GroupIndex;
    Exit;
  end;
  if C = '[' then
  begin
    if FUnicodeSets then
      Exit(ParseClassV)
    else
      Exit(ParseClass);
  end;
  if C = '.' then
  begin
    Advance;
    Exit(TRegNode.Create(rnAny));
  end;
  if C = '^' then
  begin
    Advance;
    Exit(TRegNode.Create(rnStart));
  end;
  if C = '$' then
  begin
    Advance;
    Exit(TRegNode.Create(rnEnd));
  end;
  if C = '\' then
    Exit(ParseEscape(False));
  if (C = '*') or (C = '+') or (C = '?') then
    Error('nothing to repeat');
  // Annex B InvalidBracedQuantifier: {m}, {m,}, {m,n} в Atom-позиции —
  // всегда SyntaxError, даже в non-Unicode режиме (имеет приоритет над
  // ExtendedPatternCharacter).
  // EN: Annex B InvalidBracedQuantifier: {m}, {m,}, {m,n} in Atom position is
  // always a SyntaxError, even in non-Unicode mode (higher precedence than
  // ExtendedPatternCharacter).
  if C = '{' then
  begin
    J := FIndex + 1;
    if (J <= Length(FPattern)) and (FPattern[J] >= '0') and
      (FPattern[J] <= '9') then
    begin
      while (J <= Length(FPattern)) and (FPattern[J] >= '0') and
        (FPattern[J] <= '9') do
        Inc(J);
      if (J <= Length(FPattern)) and (FPattern[J] = ',') then
      begin
        Inc(J);
        while (J <= Length(FPattern)) and (FPattern[J] >= '0') and
          (FPattern[J] <= '9') do
          Inc(J);
      end;
      if (J <= Length(FPattern)) and (FPattern[J] = '}') then
        Error('invalid braced quantifier');
    end;
  end;
  // В Unicode-режиме SyntaxCharacter (включая одиночные } и ]) не может
  // быть литералом вне класса.
  // EN: In Unicode mode SyntaxCharacter (including lone } and ]) cannot be
  // a literal outside a class.
  if FUnicode and ((C = '{') or (C = '}') or (C = ']')) then
    Error('invalid pattern character');
  if FIndex > Length(FPattern) then
    Error('unexpected end of pattern');
  Advance;
  Result := TRegNode.Create(rnChar);
  if FUnicode and IsHighSurrogate(C) and IsLowSurrogate(PeekAt(0)) then
  begin
    Result.Code := $10000 + ((Ord(C) - $D800) shl 10) +
      (Ord(PeekAt(0)) - $DC00);
    Advance;
  end
  else
    Result.Code := Ord(C);
end;

// Escape-последовательности: \d\w\s, backreferences, hex/unicode, управляющие
// символы; AInClass меняет допустимость некоторых escape.
// EN: Escape sequences: \d\w\s, backreferences, hex/unicode, control chars; AInClass changes validity
// EN: of some escapes.
function TRegParser.ParseEscape(AInClass: Boolean): TRegNode;
var
  C: WideChar;
  N, N2, Count, MaxDigits, Digits, SaveIndex, Id, D: Integer;
  Prop, Val, Name: UnicodeString;
  InValue, FoundName: Boolean;
begin
  Advance;
  if FIndex > Length(FPattern) then
    Error('trailing backslash');
  C := Peek;
  Advance;
  case C of
    'd', 'D':
      begin
        Result := TRegNode.Create(rnClass);
        Result.Ranges := TRegRangeList.Create;
        if AInClass and (C = 'D') and (not FUnicodeSets) then
        begin
          Result.Ranges.AddRange(0, Ord('0') - 1);
          Result.Ranges.AddRange(Ord('9') + 1, $10FFFF);
        end
        else
        begin
          Result.Ranges.AddRange(Ord('0'), Ord('9'));
          Result.Negated := C = 'D';
        end;
      end;
    'w', 'W':
      begin
        Result := TRegNode.Create(rnClass);
        Result.Ranges := TRegRangeList.Create;
        if AInClass and (C = 'W') and (not FUnicodeSets) then
        begin
          if FUnicode and FIgnoreCase then
          begin
            // Динамическое дополнение word-множества: при i+u long s/Kelvin
            // входят в word-класс и исключаются из [\W], а при inline -i —
            // наоборот. Заполнение ranges в ParseClass не запекает флаги.
            // EN: Dynamic complement of the word set: under i+u long s/Kelvin
            // EN: are word characters and excluded from [\W], and under inline
            // EN: -i the reverse holds. No flags are baked into ranges.
            Result.WordComplement := True;
          end
          else
          begin
            Result.Ranges.AddRange(0, Ord('0') - 1);
            Result.Ranges.AddRange(Ord('9') + 1, Ord('A') - 1);
            Result.Ranges.AddRange(Ord('Z') + 1, Ord('_') - 1);
            Result.Ranges.AddRange(Ord('_') + 1, Ord('a') - 1);
            Result.Ranges.AddRange(Ord('z') + 1, $10FFFF);
          end;
        end
        else
        begin
          Result.Ranges.AddRange(Ord('0'), Ord('9'));
          Result.Ranges.AddRange(Ord('A'), Ord('Z'));
          Result.Ranges.AddRange(Ord('_'), Ord('_'));
          Result.Ranges.AddRange(Ord('a'), Ord('z'));
          Result.Negated := C = 'W';
        end;
      end;
    's', 'S':
      begin
        Result := TRegNode.Create(rnClass);
        Result.Ranges := TRegRangeList.Create;
        if AInClass and (C = 'S') and (not FUnicodeSets) then
        begin
          Result.Ranges.AddRange(0, 8);
          Result.Ranges.AddRange(14, 31);
          Result.Ranges.AddRange(33, $00A0 - 1);
          Result.Ranges.AddRange($00A0 + 1, $1680 - 1);
          Result.Ranges.AddRange($1680 + 1, $2000 - 1);
          Result.Ranges.AddRange($200A + 1, $2028 - 1);
          Result.Ranges.AddRange($2029 + 1, $202F - 1);
          Result.Ranges.AddRange($202F + 1, $205F - 1);
          Result.Ranges.AddRange($205F + 1, $3000 - 1);
          Result.Ranges.AddRange($3000 + 1, $FEFF - 1);
          Result.Ranges.AddRange($FEFF + 1, $10FFFF);
        end
        else
        begin
          Result.Ranges.AddRange(9, 13);
          Result.Ranges.AddRange(Ord(' '), Ord(' '));
          Result.Ranges.AddRange($00A0, $00A0);
          Result.Ranges.AddRange($1680, $1680);
          Result.Ranges.AddRange($2000, $200A);
          Result.Ranges.AddRange($2028, $2029);
          Result.Ranges.AddRange($202F, $202F);
          Result.Ranges.AddRange($205F, $205F);
          Result.Ranges.AddRange($3000, $3000);
          Result.Ranges.AddRange($FEFF, $FEFF);
          Result.Negated := C = 'S';
        end;
      end;
    'b':
      begin
        if AInClass then
        begin
          Result := TRegNode.Create(rnChar);
          Result.Code := 8;
        end
        else
          Result := TRegNode.Create(rnWordBoundary);
      end;
    'B':
      begin
        if AInClass then
        begin
          // ClassEscape[U] допускает только \b (backspace), но не \B.
          // EN: ClassEscape[U] allows only \b (backspace), not \B.
          if FUnicode then
            Error('invalid escape');
          Result := TRegNode.Create(rnChar);
          Result.Code := Ord('B');
        end
        else
          Result := TRegNode.Create(rnNotWordBoundary);
      end;
    'k':
      begin
        if AInClass then
        begin
          // \k не является CharacterEscape; в Unicode-классе запрещён.
          // EN: \k is not a CharacterEscape; forbidden in a Unicode class.
          if FUnicode then
            Error('invalid escape');
          Result := TRegNode.Create(rnChar);
          Result.Code := Ord('k');
        end
        else
        begin
          SaveIndex := FIndex;
          if Peek = '<' then
          begin
            Advance;
            if DecodeRegExpGroupName(FPattern, FIndex, Name) and
              IsValidRegExpIdentifierName(Name, FIDStart, FIDContinue) then
            begin
              FoundName := False;
              for Id := 0 to FAllNames.Count - 1 do
                if FAllNames[Id] = Name then
                begin
                  FoundName := True;
                  Break;
                end;
              if FoundName then
              begin
                Result := TRegNode.Create(rnBackref);
                Result.Name := Name;
                Result.GroupIndex := 0;
                Exit;
              end;
              if FUnicode or (FAllNames.Count > 0) then
                Error('invalid named backreference');
              FIndex := SaveIndex;
              Result := TRegNode.Create(rnChar);
              Result.Code := Ord('k');
            end
            else
            begin
              if FUnicode or (FAllNames.Count > 0) then
                Error('invalid named backreference');
              FIndex := SaveIndex;
              Result := TRegNode.Create(rnChar);
              Result.Code := Ord('k');
            end;
          end
          else if FUnicode or (FAllNames.Count > 0) then
            Error('invalid escape')
          else
          begin
            Result := TRegNode.Create(rnChar);
            Result.Code := Ord('k');
          end;
        end;
      end;
    'q':
      begin
        // \q{...} обрабатывается только в ParseOperandInto v-класса; здесь
        // одиночный \q (без {) в Unicode/v — invalid escape, в non-Unicode —
        // Annex B identity escape.
        // EN: \q{...} is handled only in ParseOperandInto of a v-class; here
        // a lone \q (without {) is an invalid escape in Unicode/v and an
        // Annex B identity escape in non-Unicode.
        if FUnicode then
          Error('invalid escape');
        Result := TRegNode.Create(rnChar);
        Result.Code := Ord('q');
      end;
    'n':
      begin Result := TRegNode.Create(rnChar); Result.Code := 10; end;
    'r':
      begin Result := TRegNode.Create(rnChar); Result.Code := 13; end;
    't':
      begin Result := TRegNode.Create(rnChar); Result.Code := 9; end;
    'f':
      begin Result := TRegNode.Create(rnChar); Result.Code := 12; end;
    'v':
      begin Result := TRegNode.Create(rnChar); Result.Code := 11; end;
    '0':
      begin
        Result := TRegNode.Create(rnChar);
        Result.Code := 0;
        if FUnicode then
        begin
          // CharacterEscape[U] :: 0 [lookahead ∉ DecimalDigit]
          // EN: CharacterEscape[U] :: 0 [lookahead ∉ DecimalDigit]
          if (Peek >= '0') and (Peek <= '9') then
            Error('invalid decimal escape');
        end
        else
        begin
          N := 0;
          Count := 1;
          while (Count < 3) and (Peek >= '0') and (Peek <= '7') do
          begin
            N := N * 8 + (Ord(Peek) - Ord('0'));
            Advance;
            Inc(Count);
          end;
          if Count > 1 then
            Result.Code := N;
        end;
      end;
    'x':
      begin
        Result := TRegNode.Create(rnChar);
        if (FIndex + 1 <= Length(FPattern)) and IsHexChar(FPattern[FIndex]) and
          IsHexChar(FPattern[FIndex + 1]) then
          Result.Code := Ord(ReadHex(2))
        else if FUnicode then
          Error('invalid escape')
        else
          Result.Code := Ord('x');
      end;
    'u':
      begin
        Result := TRegNode.Create(rnChar);
        if FUnicode and (Peek = '{') then
        begin
          Advance;
          N := 0;
          Count := 0;
          while (FIndex <= Length(FPattern)) and (Peek <> '}') do
          begin
            if not IsHexChar(Peek) then
              Error('invalid unicode escape');
            if Peek <= '9' then
              D := Ord(Peek) - Ord('0')
            else if Peek <= 'F' then
              D := Ord(Peek) - Ord('A') + 10
            else
              D := Ord(Peek) - Ord('a') + 10;
            N := N * 16 + D;
            if N > $10FFFF then
              Error('invalid unicode escape');
            Inc(Count);
            Advance;
          end;
          if (Peek <> '}') or (Count = 0) then
            Error('invalid unicode escape');
          Advance;
          Result.Code := LongWord(N);
        end
        else if (FIndex + 3 <= Length(FPattern)) and IsHexChar(FPattern[FIndex]) and
          IsHexChar(FPattern[FIndex + 1]) and IsHexChar(FPattern[FIndex + 2]) and
          IsHexChar(FPattern[FIndex + 3]) then
        begin
          N := Integer(ReadHexValue(4));
          // SaveIndex фиксирует позицию после первого \uXXXX: при не-низком
          // втором суррогате остаёмся перед вторым escape, а не откатываемся
          // внутрь цифр первого.
          // EN: SaveIndex records the position after the first \uXXXX: when
          // the second surrogate is not a low surrogate, stay before the
          // second escape rather than rewinding into the first one's digits.
          SaveIndex := FIndex;
          if FUnicode and (N >= $D800) and (N <= $DBFF) and
            (Peek = '\') and (PeekAt(1) = 'u') and
            IsHexChar(PeekAt(2)) and IsHexChar(PeekAt(3)) and
            IsHexChar(PeekAt(4)) and IsHexChar(PeekAt(5)) then
          begin
            Advance;
            Advance;
            N2 := Integer(ReadHexValue(4));
            if (N2 >= $DC00) and (N2 <= $DFFF) then
              Result.Code := LongWord($10000 + ((N - $D800) shl 10) +
                (N2 - $DC00))
            else
            begin
              FIndex := SaveIndex;
              Result.Code := LongWord(N);
            end;
          end
          else
            Result.Code := LongWord(N);
        end
        else
        begin
          // В Unicode-режиме неполный \uXXXX — early error; в non-Unicode
          // это identity escape 'u' (Annex B).
          // EN: In Unicode mode an incomplete \uXXXX is an early error; in
          // non-Unicode it is the identity escape 'u' (Annex B).
          if FUnicode then
            Error('invalid unicode escape');
          Result.Code := Ord('u');
        end;
      end;
    'c':
      begin
        C := Peek;
        if ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) then
        begin
          Advance;
          Result := TRegNode.Create(rnChar);
          Result.Code := Ord(C) and 31;
        end
        else if (not FUnicode) and AInClass and
          (((C >= '0') and (C <= '9')) or (C = '_')) then
        begin
          // Annex B ClassControlLetter :: DecimalDigit | _
          // EN: Annex B ClassControlLetter :: DecimalDigit | _
          Advance;
          Result := TRegNode.Create(rnChar);
          Result.Code := Ord(C) mod 32;
        end
        else if FUnicode then
          Error('invalid control escape')
        else
        begin
          // В non-Unicode режиме Annex B трактует \c без ASCII-буквы как
          // литеральный backslash; 'c' остаётся для следующего разбора.
          // EN: In non-Unicode mode Annex B treats \c without an ASCII letter
          // EN: as a literal backslash; 'c' is left for the next parse.
          Dec(FIndex);
          Result := TRegNode.Create(rnChar);
          Result.Code := Ord('\');
        end;
      end;
    'p', 'P':
      begin
        if not FUnicode then
        begin
          Result := TRegNode.Create(rnChar);
          Result.Code := Ord(C);
          Exit;
        end;
        if Peek <> '{' then
          Error('invalid property escape');
        Advance;
        Prop := '';
        Val := '';
        InValue := False;
        while (FIndex <= Length(FPattern)) and (Peek <> '}') do
        begin
          if Peek = '=' then
          begin
            if InValue or (Prop = '') then
              Error('invalid property escape');
            InValue := True;
          end
          else if InValue then
            Val := Val + Peek
          else
            Prop := Prop + Peek;
          Advance;
        end;
        if (Peek <> '}') or (Prop = '') then
          Error('invalid property escape');
        Advance;
        // Свойства строк (RGI_Emoji/Basic_Emoji/Emoji_*_Sequence) требуют
        // отдельного UCD-пакета данных, которого нет в jsunicode (UCD 15.1
        // содержит только двоичные/категорийные/скриптовые множества).
        // Они осознанно остаются принятым долгом и дают SyntaxError, а не
        // подделываются через приближённые диапазоны.
        // EN: Properties of strings (RGI_Emoji/Basic_Emoji/Emoji_*_Sequence)
        // EN: need a separate UCD data package absent from jsunicode (15.1 has
        // EN: only binary/category/script sets). They are accepted debt and
        // EN: raise SyntaxError rather than being faked with approximations.
        if InValue then
        begin
          if not JSUnicodeResolveProperty(Prop, Val, Id) then
            Error('invalid property escape');
        end
        else
        begin
          Val := Prop;
          if not JSUnicodeResolveProperty('', Val, Id) then
            Error('invalid property escape');
        end;
        Result := TRegNode.Create(rnProperty);
        Result.SetId := Id;
        Result.Negated := C = 'P';
      end;
    '1'..'9':
      begin
        if AInClass then
        begin
          if FUnicode then
            Error('invalid escape');
          Result := TRegNode.Create(rnChar);
          if C <= '7' then
          begin
            N := Ord(C) - Ord('0');
            Count := 1;
            if C <= '3' then
              MaxDigits := 3
            else
              MaxDigits := 2;
            while (Count < MaxDigits) and (Peek >= '0') and (Peek <= '7') do
            begin
              N := N * 8 + (Ord(Peek) - Ord('0'));
              Advance;
              Inc(Count);
            end;
            Result.Code := N;
          end
          else
            Result.Code := Ord(C);
        end
        else
        begin
          SaveIndex := FIndex;
          N := Ord(C) - Ord('0');
          Digits := 1;
          while (Digits < 3) and (Peek >= '0') and (Peek <= '9') do
          begin
            N := N * 10 + (Ord(Peek) - Ord('0'));
            Advance;
            Inc(Digits);
          end;
          if (N >= 1) and (N <= FTotalGroups) then
          begin
            Result := TRegNode.Create(rnBackref);
            Result.GroupIndex := N;
            Exit;
          end;
          // В Unicode-режиме невалидная десятичная backreference — SyntaxError
          // (octal/identity fallback разрешён только в Annex B non-Unicode).
          // EN: In Unicode mode an invalid decimal backreference is a
          // SyntaxError (octal/identity fallback is Annex B non-Unicode only).
          if FUnicode then
            Error('invalid backreference');
          // legacy fallback: вернуть позицию после первой цифры и прочитать
          // максимум три octal-цифры для 0..3 и две для 4..7 (FourToSeven);
          // остальные цифры станут литералами.
          // EN: Legacy fallback: return position after first digit and read at
          // most three octal digits for 0..3 and two for 4..7 (FourToSeven);
          // remaining digits become literals.
          FIndex := SaveIndex;
          Result := TRegNode.Create(rnChar);
          if C <= '7' then
          begin
            N := Ord(C) - Ord('0');
            Count := 1;
            if C <= '3' then
              MaxDigits := 3
            else
              MaxDigits := 2;
            while (Count < MaxDigits) and (Peek >= '0') and (Peek <= '7') do
            begin
              N := N * 8 + (Ord(Peek) - Ord('0'));
              Advance;
              Inc(Count);
            end;
            Result.Code := N;
          end
          else
            Result.Code := Ord(C);
        end;
      end;
  else
  begin
    if FUnicode then
    begin
      // В Unicode/v identity escape допустим только для SyntaxCharacter,
      // '/', а внутри класса также '-' и (для v) ClassSetReservedPunctuator.
      // EN: In Unicode/v an identity escape is allowed only for
      // SyntaxCharacter, '/', and inside a class additionally '-' and (for v)
      // ClassSetReservedPunctuator.
      if not ((C = '^') or (C = '$') or (Ord(C) = 92) or (C = '.') or
        (C = '*') or (C = '+') or (C = '?') or (C = '(') or (C = ')') or
        (C = '[') or (C = ']') or (C = '{') or (C = '}') or (C = '|') or
        (C = '/') or (AInClass and (C = '-')) or
        (AInClass and FUnicodeSets and
         ((C = '&') or (C = '!') or (C = '#') or (C = '%') or (C = ',') or
          (C = ':') or (C = ';') or (C = '<') or (C = '=') or (C = '>') or
          (C = '@') or (C = '`') or (C = '~')))) then
        Error('invalid escape');
    end;
    Result := TRegNode.Create(rnChar);
    Result.Code := Ord(C);
  end;
  end;
end;

function NameListHas(AList: TStringList; const AName: UnicodeString): Boolean;
var
  I: Integer;
begin
  for I := 0 to AList.Count - 1 do
    if AList[I] = AName then
      Exit(True);
  Result := False;
end;

procedure NameListAdd(AList: TStringList; const AName: UnicodeString);
begin
  if not NameListHas(AList, AName) then
    AList.Add(AName);
end;

procedure TRegParser.CollectAltNames(AAlt: TRegAlternation;
  AOut: TStringList);
var
  I, K: Integer;
  SeqNames: TStringList;
begin
  if AAlt = nil then
    Exit;
  for I := 0 to AAlt.Count - 1 do
  begin
    SeqNames := TStringList.Create;
    try
      CollectSeqNames(AAlt.SeqAt(I), SeqNames);
      for K := 0 to SeqNames.Count - 1 do
        NameListAdd(AOut, SeqNames[K]);
    finally
      SeqNames.Free;
    end;
  end;
end;

procedure TRegParser.CollectSeqNames(ASeq: TRegSequence; AOut: TStringList);
var
  I, K: Integer;
  TermNames: TStringList;
begin
  if ASeq = nil then
    Exit;
  for I := 0 to ASeq.Count - 1 do
  begin
    TermNames := TStringList.Create;
    try
      CollectNodeNames(ASeq.TermAt(I).Atom, TermNames);
      for K := 0 to TermNames.Count - 1 do
      begin
        if NameListHas(AOut, TermNames[K]) then
          Error('duplicate capture group name');
        NameListAdd(AOut, TermNames[K]);
      end;
    finally
      TermNames.Free;
    end;
  end;
end;

procedure TRegParser.CollectNodeNames(ANode: TRegNode; AOut: TStringList);
var
  I: Integer;
  ChildNames: TStringList;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    rnGroup:
      begin
        ChildNames := TStringList.Create;
        try
          CollectAltNames(ANode.Child, ChildNames);
          if ANode.Name <> '' then
          begin
            if NameListHas(ChildNames, ANode.Name) then
              Error('duplicate capture group name');
            NameListAdd(ChildNames, ANode.Name);
          end;
          for I := 0 to ChildNames.Count - 1 do
            NameListAdd(AOut, ChildNames[I]);
        finally
          ChildNames.Free;
        end;
      end;
    rnLookahead, rnLookbehind:
      CollectAltNames(ANode.Child, AOut);
  end;
end;

procedure TRegParser.ResolveNodeBackrefs(ANode: TRegNode);
var
  Indices: TRegIndexList;
  I: Integer;
begin
  if ANode = nil then
    Exit;
  case ANode.Kind of
    rnBackref:
      if ANode.Name <> '' then
      begin
        Indices := TRegIndexList.Create;
        for I := 0 to FGroupNames.Count - 1 do
          if FGroupNames[I] = ANode.Name then
            Indices.AddIndex(I + 1);
        if Indices.Count = 0 then
        begin
          Indices.Free;
          Error('invalid named backreference');
        end;
        ANode.GroupIndex := Indices.IndexAt(0);
        if Indices.Count > 1 then
          ANode.GroupIndices := Indices
        else
          Indices.Free;
      end;
    rnGroup, rnLookahead, rnLookbehind:
      ResolveAltBackrefs(ANode.Child);
  end;
end;

procedure TRegParser.ResolveSeqBackrefs(ASeq: TRegSequence);
var
  I: Integer;
begin
  if ASeq = nil then
    Exit;
  for I := 0 to ASeq.Count - 1 do
    ResolveNodeBackrefs(ASeq.TermAt(I).Atom);
end;

procedure TRegParser.ResolveAltBackrefs(AAlt: TRegAlternation);
var
  I: Integer;
begin
  if AAlt = nil then
    Exit;
  for I := 0 to AAlt.Count - 1 do
    ResolveSeqBackrefs(AAlt.SeqAt(I));
end;

// Проверка дублирующихся имён capturing-групп: одно имя допустимо только в
// разных альтернативах одной дизъюнкции, т.е. группы не могут быть достигнуты
// по одному пути выполнения. Затем именованные backreference разрешаются в
// список индексов (для дубликатов — все группы с этим именем).
// EN: Duplicate named capture validation: a name is allowed only in disjoint
// EN: alternatives of one disjunction (not reachable on the same path). Then
// EN: named backreferences resolve to their index list (all duplicates).
procedure TRegParser.ValidateAndResolve(AAlt: TRegAlternation);
var
  RootNames: TStringList;
begin
  RootNames := TStringList.Create;
  try
    CollectAltNames(AAlt, RootNames);
  finally
    RootNames.Free;
  end;
  ResolveAltBackrefs(AAlt);
end;

function CompareUnicodeRange(Item1, Item2: Pointer): Integer;
var
  A, B: TRegRange;
begin
  A := TRegRange(Item1);
  B := TRegRange(Item2);
  if A.Lo < B.Lo then
    Result := -1
  else if A.Lo > B.Lo then
    Result := 1
  else if A.Hi < B.Hi then
    Result := -1
  else if A.Hi > B.Hi then
    Result := 1
  else
    Result := 0;
end;

procedure FreeRangeObjects(AList: TRegRangeList);
var
  I: Integer;
begin
  if AList = nil then
    Exit;
  for I := 0 to AList.Count - 1 do
    AList.RangeAt(I).Free;
  AList.Free;
end;

function NormalizeRanges(AList: TRegRangeList): TRegRangeList;
var
  I: Integer;
  R, Last: TRegRange;
begin
  if AList = nil then
  begin
    Result := TRegRangeList.Create;
    Result.MarkNormalized;
    Exit;
  end;
  // Уже нормализованный список (например, из кэша свойств) не сортируем
  // повторно: возвращаем его же с сохранённым флагом/ASCII-маской.
  // EN: An already-normalized list (e.g. from the property cache) is not
  // EN: sorted again: return it as-is with its flag/ASCII mask preserved.
  if AList.Normalized then
  begin
    Result := AList;
    Exit;
  end;
  Result := TRegRangeList.Create;
  AList.Sort(@CompareUnicodeRange);
  for I := 0 to AList.Count - 1 do
  begin
    R := AList.RangeAt(I);
    if Result.Count = 0 then
      Result.AddRange(R.Lo, R.Hi)
    else
    begin
      Last := Result.RangeAt(Result.Count - 1);
      if R.Lo <= Last.Hi + 1 then
      begin
        if R.Hi > Last.Hi then
          Last.Hi := R.Hi;
      end
      else
        Result.AddRange(R.Lo, R.Hi);
    end;
  end;
  Result.MarkNormalized;
  FreeRangeObjects(AList);
end;

function IntersectRanges(A, B: TRegRangeList): TRegRangeList;
var
  I, J: Integer;
  RA, RB: TRegRange;
  Lo, Hi: LongWord;
begin
  Result := TRegRangeList.Create;
  I := 0;
  J := 0;
  while (I < A.Count) and (J < B.Count) do
  begin
    RA := A.RangeAt(I);
    RB := B.RangeAt(J);
    Lo := RA.Lo;
    if RB.Lo > Lo then
      Lo := RB.Lo;
    Hi := RA.Hi;
    if RB.Hi < Hi then
      Hi := RB.Hi;
    if Lo <= Hi then
      Result.AddRange(Lo, Hi);
    if RA.Hi < RB.Hi then
      Inc(I)
    else
      Inc(J);
  end;
  if A.Normalized and B.Normalized then
    Result.MarkNormalized;
end;

function SubtractRanges(A, B: TRegRangeList): TRegRangeList;
var
  I, J: Integer;
  RA, RB: TRegRange;
  Cur, Hi: LongWord;
begin
  Result := TRegRangeList.Create;
  for I := 0 to A.Count - 1 do
  begin
    RA := A.RangeAt(I);
    Cur := RA.Lo;
    Hi := RA.Hi;
    for J := 0 to B.Count - 1 do
    begin
      RB := B.RangeAt(J);
      if RB.Hi < Cur then
        Continue;
      if RB.Lo > Hi then
        Break;
      if RB.Lo > Cur then
        Result.AddRange(Cur, RB.Lo - 1);
      if RB.Hi >= Hi then
      begin
        Cur := Hi + 1;
        Break;
      end;
      Cur := RB.Hi + 1;
    end;
    if Cur <= Hi then
      Result.AddRange(Cur, Hi);
  end;
  if A.Normalized and B.Normalized then
    Result.MarkNormalized;
end;

function ComplementRanges(A: TRegRangeList): TRegRangeList;
var
  Full: TRegRangeList;
begin
  Full := TRegRangeList.Create;
  Full.AddRange(0, $10FFFF);
  Full.MarkNormalized;
  Result := SubtractRanges(Full, A);
  FreeRangeObjects(Full);
end;

const
  REGEXP_RANGE_CACHE_LIMIT = 64;

type
  TRegRangeCacheEntry = class
  public
    SetId: Integer;
    Ranges: TRegRangeList;
    constructor Create(ASetId: Integer; ARanges: TRegRangeList);
    destructor Destroy; override;
  end;

  // Ограниченный LRU-кэш нормализованных диапазонов Unicode-свойств.
  // Живёт в TJSHeap.RegExpCache (per-heap), поэтому нет глобального
  // состояния и утечек: TJSHeap.Destroy освобождает кэш.
  // EN: Bounded LRU cache of normalized Unicode property ranges. Lives in
  // EN: TJSHeap.RegExpCache (per-heap), so there is no global state and no
  // EN: leaks: TJSHeap.Destroy frees the cache.
  TRegRangeCache = class(TList)
  public
    destructor Destroy; override;
    function EntryAt(AIndex: Integer): TRegRangeCacheEntry;
    function FindEntry(ASetId: Integer): Integer;
    function GetRanges(ASetId: Integer): TRegRangeList;
  end;

constructor TRegRangeCacheEntry.Create(ASetId: Integer;
  ARanges: TRegRangeList);
begin
  inherited Create;
  SetId := ASetId;
  Ranges := ARanges;
end;

destructor TRegRangeCacheEntry.Destroy;
begin
  FreeRangeObjects(Ranges);
  inherited Destroy;
end;

destructor TRegRangeCache.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    EntryAt(I).Free;
  inherited Destroy;
end;

function TRegRangeCache.EntryAt(AIndex: Integer): TRegRangeCacheEntry;
begin
  Result := TRegRangeCacheEntry(Items[AIndex]);
end;

function TRegRangeCache.FindEntry(ASetId: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if EntryAt(I).SetId = ASetId then
      Exit(I);
  Result := -1;
end;

// Строит нормализованный список из плоской таблицы jsunicode (диапазоны
// каждого SetId уже отсортированы генератором; слияние на всякий случай
// выполняется за один проход без Sort).
// EN: Builds a normalized list from the flat jsunicode table (ranges per
// EN: SetId are already sorted by the generator; merging is done in one pass
// EN: without Sort as a safety net).
function BuildUnicodeSetRanges(ASetId: Integer): TRegRangeList;
var
  I, Cnt: Integer;
  Lo, Hi: LongWord;
  Last: TRegRange;
begin
  Result := TRegRangeList.Create;
  Cnt := JSUnicodeSetRangeCount(ASetId);
  for I := 0 to Cnt - 1 do
  begin
    Lo := JSUnicodeSetRangeLo(ASetId, I);
    Hi := JSUnicodeSetRangeHi(ASetId, I);
    if Result.Count > 0 then
    begin
      Last := Result.RangeAt(Result.Count - 1);
      if Lo <= Last.Hi + 1 then
      begin
        if Hi > Last.Hi then
          Last.Hi := Hi;
        Continue;
      end;
    end;
    Result.AddRange(Lo, Hi);
  end;
  Result.MarkNormalized;
end;

function TRegRangeCache.GetRanges(ASetId: Integer): TRegRangeList;
var
  I: Integer;
  E: TRegRangeCacheEntry;
  R: TRegRangeList;
begin
  I := FindEntry(ASetId);
  if I >= 0 then
  begin
    E := EntryAt(I);
    if I <> Count - 1 then
    begin
      Delete(I);
      Add(E);
    end;
    Exit(E.Ranges);
  end;
  R := BuildUnicodeSetRanges(ASetId);
  E := TRegRangeCacheEntry.Create(ASetId, R);
  while Count >= REGEXP_RANGE_CACHE_LIMIT do
  begin
    EntryAt(0).Free;
    Delete(0);
  end;
  Add(E);
  Result := R;
end;

function HeapRangeCache(AHeap: TJSHeap): TRegRangeCache;
begin
  if AHeap.RegExpCache = nil then
    AHeap.RegExpCache := TRegRangeCache.Create;
  Result := TRegRangeCache(AHeap.RegExpCache);
end;

// Дописывает нормализованный список к целевому: пустой целевой список
// получает копию без потери FNormalized, два нормализованных сливаются за
// O(N+M), иначе диапазоны добавляются с отложенной нормализацией.
// EN: Appends a normalized list to the target: an empty target receives a copy
// EN: preserving FNormalized, two normalized lists merge in O(N+M), otherwise
// EN: ranges are appended with deferred normalization.
procedure AppendNormalizedRanges(ATarget, ASource: TRegRangeList);
var
  I: Integer;
  R: TRegRange;
begin
  if (ASource = nil) or (ASource.Count = 0) then
    Exit;
  if ATarget.Count = 0 then
  begin
    ATarget.AssignNormalized(ASource);
    Exit;
  end;
  if ATarget.Normalized and ASource.Normalized then
  begin
    ATarget.MergeNormalized(ASource);
    Exit;
  end;
  for I := 0 to ASource.Count - 1 do
  begin
    R := ASource.RangeAt(I);
    ATarget.AddRange(R.Lo, R.Hi);
  end;
end;

procedure AppendComplementRanges(ATarget, ASource: TRegRangeList);
var
  Tmp: TRegRangeList;
  I: Integer;
  Lo, Hi, Prev: LongWord;
begin
  Tmp := TRegRangeList.Create;
  try
    Prev := 0;
    for I := 0 to ASource.Count - 1 do
    begin
      Lo := ASource.RangeAt(I).Lo;
      Hi := ASource.RangeAt(I).Hi;
      if Prev < Lo then
        Tmp.AddRange(Prev, Lo - 1);
      if Hi >= $10FFFF then
      begin
        Prev := $10FFFF + 1;
        Break;
      end;
      Prev := Hi + 1;
    end;
    if Prev <= $10FFFF then
      Tmp.AddRange(Prev, $10FFFF);
    Tmp.MarkNormalized;
    AppendNormalizedRanges(ATarget, Tmp);
  finally
    FreeRangeObjects(Tmp);
  end;
end;

procedure AddUnicodeSetRanges(ARanges: TRegRangeList; ASetId: Integer;
  ANegated: Boolean; AHeap: TJSHeap);
var
  Src: TRegRangeList;
  Owned: Boolean;
begin
  if AHeap <> nil then
  begin
    Src := HeapRangeCache(AHeap).GetRanges(ASetId);
    Owned := False;
  end
  else
  begin
    Src := BuildUnicodeSetRanges(ASetId);
    Owned := True;
  end;
  try
    if ANegated then
      AppendComplementRanges(ARanges, Src)
    else
      AppendNormalizedRanges(ARanges, Src);
  finally
    if Owned then
      FreeRangeObjects(Src);
  end;
end;

function RangeListHas(AList: TRegRangeList; C: LongWord): Boolean;
begin
  if AList = nil then
    Exit(False);
  Result := AList.Contains(C);
end;

// Замыкание множества кодовых точек по простой свёртке регистра: если в
// множестве есть любой представитель класса эквивалентности, добавляются все.
// Нужно до union/intersection/subtraction/complement в `v` + `i`. Проходим по
// сгруппированным парам Source→Target из jsunicode (BMP и non-BMP), поэтому
// нет полного перебора всех кодовых точек.
// EN: Closes a code-point set under simple case folding: if any member of an
// EN: equivalence class is present, all members are added. Applied before
// EN: union/intersection/subtraction/complement in `v` + `i`. Iterates the
// EN: grouped Source→Target pairs from jsunicode (BMP and non-BMP), avoiding
// EN: a full code-point scan.
function CaseCloseRanges(AList: TRegRangeList): TRegRangeList;
var
  Src, Res: TRegRangeList;
  I, J, K, Cnt: Integer;
  Target, Source: LongWord;
  Any: Boolean;
begin
  Src := NormalizeRanges(AList);
  Res := TRegRangeList.Create;
  for I := 0 to Src.Count - 1 do
    Res.AddRange(Src.RangeAt(I).Lo, Src.RangeAt(I).Hi);
  Cnt := JSUnicodeFoldCount;
  I := 0;
  while I < Cnt do
  begin
    Target := JSUnicodeFoldEntryTarget(I);
    J := I;
    Any := RangeListHas(Src, Target);
    while (J < Cnt) and (JSUnicodeFoldEntryTarget(J) = Target) do
    begin
      if not Any then
      begin
        Source := JSUnicodeFoldEntrySource(J);
        if RangeListHas(Src, Source) then
          Any := True;
      end;
      Inc(J);
    end;
    if Any then
    begin
      Res.AddRange(Target, Target);
      for K := I to J - 1 do
      begin
        Source := JSUnicodeFoldEntrySource(K);
        Res.AddRange(Source, Source);
      end;
    end;
    I := J;
  end;
  FreeRangeObjects(Src);
  Result := NormalizeRanges(Res);
end;

// Проверка принадлежности C множеству диапазонов с учётом simple case
// folding: ищем любой представитель класса эквивалентности C в AList.
// AList должен быть нормализован (отсортирован и слит).
// EN: Tests whether C is in a range list under simple case folding: any
// EN: member of C's equivalence class in AList counts. AList must be
// EN: normalized (sorted and merged).
function FoldClassRangeHas(AList: TRegRangeList; C: LongWord): Boolean;
var
  T: LongWord;
  I, N: Integer;
begin
  T := JSUnicodeSimpleFold(C);
  if RangeListHas(AList, T) then
    Exit(True);
  N := JSUnicodeFoldMemberCount(T);
  for I := 1 to N - 1 do
    if RangeListHas(AList, JSUnicodeFoldMember(T, I)) then
      Exit(True);
  Result := False;
end;

constructor TRegClassSet.Create;
begin
  inherited Create;
  Ranges := TRegRangeList.Create;
  Strings := TJSStringList.Create;
  MayContainStrings := False;
end;

destructor TRegClassSet.Destroy;
begin
  FreeRangeObjects(Ranges);
  Strings.Free;
  inherited Destroy;
end;

procedure TRegClassSet.AddRange(ALo, AHi: LongWord);
begin
  Ranges.AddRange(ALo, AHi);
end;

procedure TRegClassSet.AddString(const AStr: UnicodeString);
begin
  if StringCodePointCount(AStr) <> 1 then
    MayContainStrings := True;
  Strings.AddName(AStr);
end;

procedure TRegClassSet.MergeFrom(AOther: TRegClassSet);
var
  I: Integer;
begin
  if AOther = nil then
    Exit;
  if AOther.MayContainStrings then
    MayContainStrings := True;
  for I := 0 to AOther.Ranges.Count - 1 do
    Ranges.AddRange(AOther.Ranges.RangeAt(I).Lo, AOther.Ranges.RangeAt(I).Hi);
  for I := 0 to AOther.Strings.Count - 1 do
    if not Strings.HasName(AOther.Strings.NameAt(I)) then
      Strings.AddName(AOther.Strings.NameAt(I));
end;

// Канонизация множества: одиночные кодовые точки переносятся из Strings в
// Ranges, строки при `i` сворачиваются по регистру, диапазоны сортируются и
// замыкаются по свёртке. После Normalize множество пригодно для set-операций.
// EN: Set canonicalization: single code points move from Strings to Ranges,
// EN: strings fold under `i`, ranges sort/merge and case-close. The result is
// EN: ready for v-mode set operations.
procedure TRegClassSet.Normalize(AIgnoreCase: Boolean);
var
  NewStrings: TJSStringList;
  I, Units: Integer;
  S: UnicodeString;
  C, Next: WideChar;
  Cp: LongWord;
begin
  Ranges := NormalizeRanges(Ranges);
  NewStrings := TJSStringList.Create;
  try
    for I := 0 to Strings.Count - 1 do
    begin
      S := Strings.NameAt(I);
      if AIgnoreCase then
        S := FoldString(S);
      if StringCodePointCount(S) = 1 then
      begin
        C := S[1];
        if Length(S) >= 2 then
          Next := S[2]
        else
          Next := #0;
        Cp := UnicodeCodePoint(C, Next, Units);
        Ranges.AddRange(Cp, Cp);
      end
      else if not NewStrings.HasName(S) then
        NewStrings.AddName(S);
    end;
  finally
    Strings.Free;
  end;
  Strings := NewStrings;
  Ranges := NormalizeRanges(Ranges);
  if AIgnoreCase then
    Ranges := CaseCloseRanges(Ranges);
end;

procedure NegateClassSet(ASet: TRegClassSet);
var
  Old: TRegRangeList;
begin
  Old := ASet.Ranges;
  ASet.Ranges := ComplementRanges(Old);
  FreeRangeObjects(Old);
end;

function IntersectClassSets(A, B: TRegClassSet): TRegClassSet;
var
  I: Integer;
  S: UnicodeString;
begin
  Result := TRegClassSet.Create;
  Result.MayContainStrings := A.MayContainStrings or B.MayContainStrings;
  FreeRangeObjects(Result.Ranges);
  Result.Ranges := IntersectRanges(A.Ranges, B.Ranges);
  for I := 0 to A.Strings.Count - 1 do
  begin
    S := A.Strings.NameAt(I);
    if B.Strings.HasName(S) and not Result.Strings.HasName(S) then
      Result.Strings.AddName(S);
  end;
  for I := 0 to B.Strings.Count - 1 do
  begin
    S := B.Strings.NameAt(I);
    if A.Strings.HasName(S) and not Result.Strings.HasName(S) then
      Result.Strings.AddName(S);
  end;
end;

function SubtractClassSets(A, B: TRegClassSet): TRegClassSet;
var
  I: Integer;
  S: UnicodeString;
begin
  Result := TRegClassSet.Create;
  Result.MayContainStrings := A.MayContainStrings or B.MayContainStrings;
  FreeRangeObjects(Result.Ranges);
  Result.Ranges := SubtractRanges(A.Ranges, B.Ranges);
  for I := 0 to A.Strings.Count - 1 do
  begin
    S := A.Strings.NameAt(I);
    if not B.Strings.HasName(S) then
      Result.Strings.AddName(S);
  end;
end;

// ClassSetSyntaxCharacter из v-режима (ES2024): raw-символы, которые
// нельзя использовать как ClassSetCharacter без escape.
// EN: v-mode ClassSetSyntaxCharacter (ES2024): raw characters that cannot be
// used as a ClassSetCharacter without escaping.
function IsClassSetSyntaxCharacter(C: WideChar): Boolean;
begin
  Result := (C = '(') or (C = ')') or (C = '[') or (C = ']') or
    (C = '{') or (C = '}') or (C = '/') or (C = '-') or (Ord(C) = 92) or
    (C = '|');
end;

// ClassSetReservedDoublePunctuator из v-режима (ES2024). && является
// оператором пересечения, но в ClassSetCharacter (включая \q) он всё равно
// запрещён как raw-пара; -- оператором вычитания не входит в этот список.
// EN: v-mode ClassSetReservedDoublePunctuator (ES2024). && is the
// intersection operator, but as raw ClassSetCharacter (including \q) it is
// still forbidden; -- is the subtraction operator and not in this list.
function IsClassSetReservedDoublePunctuator(C1, C2: WideChar): Boolean;
begin
  Result := ((C1 = '&') and (C2 = '&')) or
    ((C1 = '!') and (C2 = '!')) or
    ((C1 = '#') and (C2 = '#')) or
    ((C1 = '$') and (C2 = '$')) or
    ((C1 = '%') and (C2 = '%')) or
    ((C1 = '*') and (C2 = '*')) or
    ((C1 = '+') and (C2 = '+')) or
    ((C1 = ',') and (C2 = ',')) or
    ((C1 = '.') and (C2 = '.')) or
    ((C1 = ':') and (C2 = ':')) or
    ((C1 = ';') and (C2 = ';')) or
    ((C1 = '<') and (C2 = '<')) or
    ((C1 = '=') and (C2 = '=')) or
    ((C1 = '>') and (C2 = '>')) or
    ((C1 = '?') and (C2 = '?')) or
    ((C1 = '@') and (C2 = '@')) or
    ((C1 = '^') and (C2 = '^')) or
    ((C1 = '`') and (C2 = '`')) or
    ((C1 = '~') and (C2 = '~'));
end;

// v-режим: ClassSetExpression как множество строк. Ranges — однокодовые
// элементы, Strings — строки из 2+ кодовых точек; union/intersection/
// subtraction работают с обоими компонентами, negated класс допустим только
// без многосимвольных строк (MayContainStrings early error).
// EN: v mode: ClassSetExpression as a set of strings. Ranges holds one-code-
// EN: point members, Strings holds multi-code-point strings; set operations
// EN: cover both, and a negated class is valid only without multi-char strings
// EN: (MayContainStrings early error).
function TRegParser.ParseClassVSet: TRegClassSet;
var
  Negated: Boolean;
  B, NewSet, SetObj: TRegClassSet;
  HasOperand, RightHasOperand: Boolean;

  procedure ParseQString(ASet: TRegClassSet);
  var
    Cur: UnicodeString;
    Esc: TRegNode;
  begin
    if Peek <> '{' then
      Error('invalid \q');
    Advance;
    Cur := '';
    while (FIndex <= Length(FPattern)) and (Peek <> '}') do
    begin
      if Peek = '|' then
      begin
        ASet.AddString(Cur);
        Cur := '';
        Advance;
      end
      else if Peek = '\' then
      begin
        Esc := ParseEscape(True);
        if Esc.Kind <> rnChar then
        begin
          Esc.Free;
          Error('invalid \q');
        end;
        Cur := AppendCodePoint(Cur, Esc.Code);
        Esc.Free;
      end
      else
      begin
        if IsClassSetReservedDoublePunctuator(Peek, PeekAt(1)) then
          Error('reserved double punctuator in class string');
        if IsClassSetSyntaxCharacter(Peek) then
          Error('invalid character in class string');
        Cur := Cur + Peek;
        Advance;
      end;
    end;
    if Peek <> '}' then
      Error('unterminated \q');
    Advance;
    ASet.AddString(Cur);
  end;

  function ReadClassChar(out ACode: LongWord): Boolean;
  var
    Esc: TRegNode;
  begin
    if Peek = '\' then
    begin
      Esc := ParseEscape(True);
      if Esc.Kind <> rnChar then
      begin
        Esc.Free;
        ACode := 0;
        Result := False;
        Exit;
      end;
      ACode := Esc.Code;
      Esc.Free;
      Result := True;
      Exit;
    end;
    if FUnicode and IsHighSurrogate(Peek) and IsLowSurrogate(PeekAt(1)) then
    begin
      ACode := $10000 + ((Ord(Peek) - $D800) shl 10) +
        (Ord(PeekAt(1)) - $DC00);
      Advance;
      Advance;
    end
    else
    begin
      if IsClassSetReservedDoublePunctuator(Peek, PeekAt(1)) then
        Error('reserved double punctuator in character class');
      if IsClassSetSyntaxCharacter(Peek) then
        Error('invalid character in character class');
      ACode := Ord(Peek);
      Advance;
    end;
    Result := True;
  end;

  procedure AddEscapeToSet(ASet: TRegClassSet; AEsc: TRegNode);
  var
    TmpSet: TRegClassSet;
    J: Integer;
  begin
    if AEsc.Kind = rnClass then
    begin
      if AEsc.Negated then
      begin
        TmpSet := TRegClassSet.Create;
        try
          for J := 0 to AEsc.Ranges.Count - 1 do
            TmpSet.Ranges.AddRange(AEsc.Ranges.RangeAt(J).Lo,
              AEsc.Ranges.RangeAt(J).Hi);
          TmpSet.Normalize(FIgnoreCase);
          NegateClassSet(TmpSet);
          ASet.MergeFrom(TmpSet);
        finally
          TmpSet.Free;
        end;
      end
      else
        for J := 0 to AEsc.Ranges.Count - 1 do
          ASet.Ranges.AddRange(AEsc.Ranges.RangeAt(J).Lo,
            AEsc.Ranges.RangeAt(J).Hi);
    end
    else if AEsc.Kind = rnProperty then
    begin
      if AEsc.Negated then
      begin
        TmpSet := TRegClassSet.Create;
        try
          AddUnicodeSetRanges(TmpSet.Ranges, AEsc.SetId, False, FHeap);
          TmpSet.Normalize(FIgnoreCase);
          NegateClassSet(TmpSet);
          ASet.MergeFrom(TmpSet);
        finally
          TmpSet.Free;
        end;
      end
      else
        AddUnicodeSetRanges(ASet.Ranges, AEsc.SetId, False, FHeap);
    end
    else
      ASet.AddRange(AEsc.Code, AEsc.Code);
  end;

  procedure ParseOperandInto(ASet: TRegClassSet);
  var
    Esc: TRegNode;
    Lo, Hi: LongWord;
    Nested: TRegClassSet;
  begin
    if IsClassSetReservedDoublePunctuator(Peek, PeekAt(1)) then
      Error('reserved double punctuator in character class');
    if (Peek = '\') and (PeekAt(1) = 'q') and (PeekAt(2) = '{') then
    begin
      Advance;
      Advance;
      ParseQString(ASet);
      Exit;
    end;
    if Peek = '[' then
    begin
      Nested := Self.ParseClassVSet;
      try
        ASet.MergeFrom(Nested);
      finally
        Nested.Free;
      end;
      Exit;
    end;
    if Peek = '\' then
    begin
      Esc := ParseEscape(True);
      try
        if (Esc.Kind = rnChar) and (Peek = '-') and (PeekAt(1) <> ']') and
          (PeekAt(1) <> '-') then
        begin
          Lo := Esc.Code;
          Advance;
          if not ReadClassChar(Hi) then
            Error('invalid character class range');
          if Lo > Hi then
            Error('invalid character class range');
          ASet.AddRange(Lo, Hi);
        end
        else
          AddEscapeToSet(ASet, Esc);
      finally
        Esc.Free;
      end;
      Exit;
    end;
    if not ReadClassChar(Lo) then
      Error('invalid character class');
    if (Peek = '-') and (PeekAt(1) <> ']') and (PeekAt(1) <> '-') then
    begin
      Advance;
      if not ReadClassChar(Hi) then
        Error('invalid character class range');
      if Lo > Hi then
        Error('invalid character class range');
      ASet.AddRange(Lo, Hi);
    end
    else
      ASet.AddRange(Lo, Lo);
  end;

  function ParseUnionSet(out AHasOperand: Boolean): TRegClassSet;
  begin
    AHasOperand := False;
    Result := TRegClassSet.Create;
    try
      while (FIndex <= Length(FPattern)) and (Peek <> ']') and
        (not ((Peek = '&') and (PeekAt(1) = '&'))) and
        (not ((Peek = '-') and (PeekAt(1) = '-'))) do
      begin
        ParseOperandInto(Result);
        AHasOperand := True;
      end;
      Result.Normalize(FIgnoreCase);
    except
      Result.Free;
      Result := nil;
      raise;
    end;
  end;

begin
  Advance;
  Negated := False;
  if Peek = '^' then
  begin
    Negated := True;
    Advance;
  end;
  SetObj := nil;
  try
    SetObj := ParseUnionSet(HasOperand);
    while (FIndex <= Length(FPattern)) and
      (((Peek = '&') and (PeekAt(1) = '&')) or
       ((Peek = '-') and (PeekAt(1) = '-'))) do
    begin
      // Операнды вокруг &&/-- не могут быть пустыми; пустые []/[^] без
      // set-операций остаются валидными.
      // EN: Operands around &&/-- cannot be empty; empty []/[^] without
      // set operations remain valid.
      if not HasOperand then
        Error('invalid set operation');
      if Peek = '&' then
      begin
        Advance;
        Advance;
        B := ParseUnionSet(RightHasOperand);
        try
          if not RightHasOperand then
            Error('invalid set operation');
          NewSet := IntersectClassSets(SetObj, B);
          SetObj.Free;
          SetObj := NewSet;
        finally
          B.Free;
        end;
      end
      else
      begin
        Advance;
        Advance;
        B := ParseUnionSet(RightHasOperand);
        try
          if not RightHasOperand then
            Error('invalid set operation');
          NewSet := SubtractClassSets(SetObj, B);
          SetObj.Free;
          SetObj := NewSet;
        finally
          B.Free;
        end;
      end;
      HasOperand := True;
    end;
    if Peek <> ']' then
      Error('unterminated character class');
    Advance;
    SetObj.Normalize(FIgnoreCase);
    if Negated then
    begin
      if SetObj.MayContainStrings then
        Error('negated character class cannot contain strings');
      NegateClassSet(SetObj);
    end;
    Result := SetObj;
    SetObj := nil;
  except
    SetObj.Free;
    raise;
  end;
end;

function TRegParser.ParseClassV: TRegNode;
var
  SetObj: TRegClassSet;
begin
  SetObj := ParseClassVSet;
  Result := TRegNode.Create(rnClass);
  Result.Ranges := SetObj.Ranges;
  SetObj.Ranges := nil;
  if SetObj.Strings.Count > 0 then
  begin
    Result.Strings := SetObj.Strings;
    SetObj.Strings := nil;
  end;
  Result.Negated := False;
  SetObj.Free;
end;

function TRegParser.ParseClass: TRegNode;
var
  Lo, Hi: LongWord;
  Esc: TRegNode;
  Ranges: TRegRangeList;
  Negated, WordComp: Boolean;
  I: Integer;

  // Чтение литерального code point в классе (с объединением surrogate-пары
  // в u/v-режиме).
  // EN: Reads a literal code point in a class (combines a surrogate pair in
  // EN: u/v mode).
  function ReadClassLiteral: LongWord;
  var
    Ch: WideChar;
  begin
    Ch := Peek;
    if FUnicode and IsHighSurrogate(Ch) and IsLowSurrogate(PeekAt(1)) then
    begin
      Result := $10000 + ((Ord(Ch) - $D800) shl 10) +
        (Ord(PeekAt(1)) - $DC00);
      Advance;
      Advance;
    end
    else
    begin
      Result := Ord(Ch);
      Advance;
    end;
  end;

  // Annex B CharacterRangeOrUnion для non-Unicode: если правый конец
  // диапазона задан CharacterClassEscape/ClassPropertyEscape (не одиночный
  // символ), диапазон не является ошибкой — возвращается union A, B и '-'.
  // EN: Annex B CharacterRangeOrUnion for non-Unicode: when the right range
  // endpoint is a CharacterClassEscape/ClassPropertyEscape (not a single
  // character), the range is not an error — it yields the union of A, B, and '-'.
  procedure AddRightRangeOrUnion(ALo: LongWord; AEsc: TRegNode);
  var
    K: Integer;
  begin
    Ranges.AddRange(ALo, ALo);
    Ranges.AddRange(Ord('-'), Ord('-'));
    if AEsc.Kind = rnClass then
    begin
      if AEsc.WordComplement then
        WordComp := True;
      for K := 0 to AEsc.Ranges.Count - 1 do
        Ranges.AddRange(AEsc.Ranges.RangeAt(K).Lo, AEsc.Ranges.RangeAt(K).Hi);
    end
    else if AEsc.Kind = rnProperty then
      AddUnicodeSetRanges(Ranges, AEsc.SetId, AEsc.Negated, FHeap);
    AEsc.Free;
  end;

begin
  Advance;
  Negated := False;
  WordComp := False;
  if Peek = '^' then
  begin
    Negated := True;
    Advance;
  end;
  Ranges := TRegRangeList.Create;
  while (FIndex <= Length(FPattern)) and (Peek <> ']') do
  begin
    if Peek = '\' then
    begin
      Esc := ParseEscape(True);
      if Esc.Kind = rnClass then
      begin
        if Esc.WordComplement then
          WordComp := True;
        if FUnicode and (Peek = '-') and (PeekAt(1) <> ']') and
          (PeekAt(1) <> #0) then
        begin
          Esc.Free;
          Error('invalid character class range');
        end;
        for I := 0 to Esc.Ranges.Count - 1 do
          Ranges.AddRange(Esc.Ranges.RangeAt(I).Lo, Esc.Ranges.RangeAt(I).Hi);
        Esc.Free;
        Continue;
      end;
      if Esc.Kind = rnProperty then
      begin
        if (Peek = '-') and (PeekAt(1) <> ']') and (PeekAt(1) <> #0) then
        begin
          Esc.Free;
          Error('invalid character class range');
        end;
        AddUnicodeSetRanges(Ranges, Esc.SetId, Esc.Negated, FHeap);
        Esc.Free;
        Continue;
      end;
      Lo := Esc.Code;
      Esc.Free;
    end
    else
      Lo := ReadClassLiteral;
    if (Peek = '-') and (PeekAt(1) <> ']') and (PeekAt(1) <> #0) then
    begin
      Advance;
      if Peek = '\' then
      begin
        Esc := ParseEscape(True);
        if Esc.Kind = rnChar then
        begin
          Hi := Esc.Code;
          Esc.Free;
          if Lo > Hi then
            Error('invalid character class range');
          Ranges.AddRange(Lo, Hi);
        end
        else if FUnicode then
        begin
          Esc.Free;
          Error('invalid character class range');
        end
        else
          AddRightRangeOrUnion(Lo, Esc);
      end
      else
      begin
        Hi := ReadClassLiteral;
        if Lo > Hi then
          Error('invalid character class range');
        Ranges.AddRange(Lo, Hi);
      end;
    end
    else
      Ranges.AddRange(Lo, Lo);
  end;
  if Peek <> ']' then
    Error('unterminated character class');
  Advance;
  Ranges := NormalizeRanges(Ranges);
  Result := TRegNode.Create(rnClass);
  Result.Ranges := Ranges;
  Result.Negated := Negated;
  Result.WordComplement := WordComp;
end;

// EscapeRegExpPattern (22.2.3.2.4): представляет сырой pattern как source
// RegularExpressionLiteral: пустой -> "(?:)", '/' вне класса -> "\/",
// LineTerminator (в том числе после обратного слэша) -> \n/\r/\u2028/\u2029.
// Уже экранированные символы (inEscape) и содержимое классов не дублируют
// экранирование.
// EN: EscapeRegExpPattern (22.2.3.2.4): renders the raw pattern as a
// RegularExpressionLiteral source: empty -> "(?:)", '/' outside a class ->
// "\/", LineTerminator (including after a backslash) -> \n/\r/\u2028/\u2029.
// Escaped characters (inEscape) and class contents are not double-escaped.
function EscapeRegExpPattern(const APattern: UnicodeString): UnicodeString;
var
  I: Integer;
  C: WideChar;
  InClass, InEscape: Boolean;
begin
  if APattern = '' then
    Exit('(?:)');
  Result := '';
  InClass := False;
  InEscape := False;
  I := 1;
  while I <= Length(APattern) do
  begin
    C := APattern[I];
    if InEscape then
    begin
      InEscape := False;
      case C of
        #10: Result := Result + 'n';
        #13: Result := Result + 'r';
        #$2028: Result := Result + 'u2028';
        #$2029: Result := Result + 'u2029';
      else
        Result := Result + C;
      end;
    end
    else if C = '\' then
    begin
      InEscape := True;
      Result := Result + C;
    end
    else if C = '[' then
    begin
      InClass := True;
      Result := Result + C;
    end
    else if C = ']' then
    begin
      InClass := False;
      Result := Result + C;
    end
    else if (C = '/') and (not InClass) then
      Result := Result + '\/'
    else if C = #10 then
      Result := Result + '\n'
    else if C = #13 then
      Result := Result + '\r'
    else if C = #$2028 then
      Result := Result + '\u2028'
    else if C = #$2029 then
      Result := Result + '\u2029'
    else
      Result := Result + C;
    Inc(I);
  end;
end;

constructor TJSRegExp.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const APattern, AFlags: UnicodeString);
begin
  inherited Create(AHeap, APrototype, 'RegExp');
  FAlt := nil;
  FPike := nil;
  FSubjectCodes := nil;
  FSubjectCodesPtr := nil;
  FSubjectCodesReady := False;
  FSubjectCodeReads := 0;
  FSubjectMaxPos := 0;
  FSubjectBacktracks := 0;
  FGroupNames := nil;
  FGroupCount := 0;
  FSource := '';
  FFlags := '';
  FGlobal := False;
  FIgnoreCase := False;
  FMultiline := False;
  FSticky := False;
  FDotAll := False;
  FHasIndices := False;
  FUnicode := False;
  FUnicodeSets := False;
  FLastIndex := 0;
  FMatchSteps := 0;
  FLookDepth := 0;
  FStackLimit := AHeap.RegExpStackLimit;
  FStepLimit := AHeap.RegExpStepLimit;
  FHasBackref := False;
  FHasLookaround := False;
  FHasNullableQuant := False;
  Recompile(APattern, AFlags);
  // ES2015: source/global/ignoreCase/multiline/sticky — accessor-свойства
  // RegExp.prototype; own остаётся только lastIndex.
  // EN: ES2015: source/global/ignoreCase/multiline/sticky are accessors on
  // RegExp.prototype; only lastIndex is own.
  DefineDataProperty('lastIndex', AHeap.NewNumber(0), True, False, False);
end;

procedure ParseRegExpFlags(const AFlags: UnicodeString;
  out AGlobal, AIgnoreCase, AMultiline, ASticky, ADotAll, AHasIndices,
  AUnicode, AUnicodeSets: Boolean);
var
  I: Integer;
  C: WideChar;
begin
  AGlobal := False;
  AIgnoreCase := False;
  AMultiline := False;
  ASticky := False;
  ADotAll := False;
  AHasIndices := False;
  AUnicode := False;
  AUnicodeSets := False;
  if (Pos('u', AFlags) > 0) and (Pos('v', AFlags) > 0) then
    raise EJSThrow.Create('SyntaxError: invalid flag combination', nil, 0, 0);
  for I := 1 to Length(AFlags) do
  begin
    C := AFlags[I];
    case C of
      'g':
        begin
          if AGlobal then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          AGlobal := True;
        end;
      'i':
        begin
          if AIgnoreCase then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          AIgnoreCase := True;
        end;
      'm':
        begin
          if AMultiline then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          AMultiline := True;
        end;
      'y':
        begin
          if ASticky then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          ASticky := True;
        end;
      's':
        begin
          if ADotAll then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          ADotAll := True;
        end;
      'd':
        begin
          if AHasIndices then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          AHasIndices := True;
        end;
      'u':
        begin
          if AUnicode then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          AUnicode := True;
        end;
      'v':
        begin
          if AUnicodeSets then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          AUnicodeSets := True;
          AUnicode := True;
        end;
    else
      raise EJSThrow.Create('SyntaxError: invalid flag', nil, 0, 0);
    end;
  end;
end;

procedure ValidateRegExpLiteral(const APattern, AFlags: UnicodeString);
var
  Parser: TRegParser;
  Alt: TRegAlternation;
  Global, IgnoreCase, Multiline, Sticky, DotAll: Boolean;
  HasIndices, Unicode, UnicodeSets: Boolean;
begin
  ParseRegExpFlags(AFlags, Global, IgnoreCase, Multiline, Sticky, DotAll,
    HasIndices, Unicode, UnicodeSets);
  Alt := nil;
  Parser := TRegParser.Create(APattern, Unicode, UnicodeSets, IgnoreCase);
  try
    try
      Alt := Parser.ParseAlternation;
      if Parser.FIndex <= Length(APattern) then
        raise EJSThrow.Create('SyntaxError: invalid regular expression', nil,
          0, 0);
      Parser.ValidateAndResolve(Alt);
    except
      if Alt <> nil then
      begin
        Alt.Free;
        Alt := nil;
      end;
      raise;
    end;
  finally
    Parser.Free;
  end;
  if Alt <> nil then
    Alt.Free;
end;

procedure TJSRegExp.Recompile(const APattern, AFlags: UnicodeString);
var
  Parser: TRegParser;
  I: Integer;
  NewGlobal, NewIgnoreCase, NewMultiline, NewSticky, NewDotAll: Boolean;
  NewHasIndices, NewUnicode, NewUnicodeSets: Boolean;
  NewAlt: TRegAlternation;
  NewPike: TPikeProgram;
  NewGroupNames: TStringList;
  NewGroupCount: Integer;
  NewHasBackref, NewHasLookaround, NewHasNullableQuant: Boolean;
  OldAlt: TRegAlternation;
  OldPike: TPikeProgram;
  OldGroupNames: TStringList;
begin
  ParseRegExpFlags(AFlags, NewGlobal, NewIgnoreCase, NewMultiline,
    NewSticky, NewDotAll, NewHasIndices, NewUnicode, NewUnicodeSets);
  NewAlt := nil;
  NewGroupNames := nil;
  NewGroupCount := 0;
  Parser := TRegParser.Create(APattern, NewUnicode, NewUnicodeSets,
    NewIgnoreCase, Heap);
  try
    try
      NewAlt := Parser.ParseAlternation;
      if Parser.FIndex <= Length(APattern) then
        raise EJSThrow.Create('SyntaxError: invalid regular expression', nil,
          0, 0);
      Parser.ValidateAndResolve(NewAlt);
      NewGroupCount := Parser.GroupCount;
      NewGroupNames := TStringList.Create;
      for I := 0 to Parser.GroupNames.Count - 1 do
        NewGroupNames.Add(Parser.GroupNames[I]);
    except
      if NewAlt <> nil then
        NewAlt.Free;
      if NewGroupNames <> nil then
        NewGroupNames.Free;
      raise;
    end;
  finally
    Parser.Free;
  end;
  NewHasBackref := HasBackrefAlt(NewAlt);
  NewHasLookaround := HasLookaroundAlt(NewAlt);
  NewHasNullableQuant := HasNullableQuantAlt(NewAlt);
  OldAlt := FAlt;
  OldPike := FPike;
  OldGroupNames := FGroupNames;
  FAlt := NewAlt;
  NewAlt := nil;
  FGroupNames := NewGroupNames;
  NewGroupNames := nil;
  FGroupCount := NewGroupCount;
  FSource := APattern;
  FFlags := AFlags;
  FGlobal := NewGlobal;
  FIgnoreCase := NewIgnoreCase;
  FMultiline := NewMultiline;
  FSticky := NewSticky;
  FDotAll := NewDotAll;
  FHasIndices := NewHasIndices;
  FUnicode := NewUnicode;
  FUnicodeSets := NewUnicodeSets;
  FHasBackref := NewHasBackref;
  FHasLookaround := NewHasLookaround;
  FHasNullableQuant := NewHasNullableQuant;
  FStackLimit := Heap.RegExpStackLimit;
  FStepLimit := Heap.RegExpStepLimit;
  FPike := nil;
  NewPike := nil;
  // R-1b: Pike VM выбирается только для подмножества без backrefs,
  // lookaround и Unicode-режима; остальные паттерны обслуживает R-1a.
  // EN: R-1b: the Pike VM is selected only for the subset without backrefs,
  // EN: lookaround, and Unicode mode; R-1a serves everything else.
  if (not FHasBackref) and (not FHasLookaround) and
    (not FHasNullableQuant) and (not FUnicode) and (not FUnicodeSets) and
    (not IsSimpleAnchoredQuantAlt(FAlt)) then
  begin
    try
      NewPike := TPikeProgram.Create;
      FPike := NewPike;
      PikeCompile;
    except
      on E: EPikeTooBig do
      begin
        if FPike <> nil then
          FPike.Free;
        FPike := nil;
      end;
    end;
  end;
  if OldAlt <> nil then
    OldAlt.Free;
  if OldPike <> nil then
    OldPike.Free;
  if OldGroupNames <> nil then
    OldGroupNames.Free;
  FLastIndex := 0;
  FSubject := '';
  ResetSubjectCodes;
  FMatchSteps := 0;
  FLookDepth := 0;
  ResetCaps;
end;

destructor TJSRegExp.Destroy;
begin
  if FSubjectCodes <> nil then
    FSubjectCodes.Free;
  if FPike <> nil then
    FPike.Free;
  if FAlt <> nil then
    FAlt.Free;
  if FGroupNames <> nil then
    FGroupNames.Free;
  inherited Destroy;
end;

// Имя группы с учётом дубликатов: для несматчившейся группы, чьё имя
// сматчилось в другой группе-дубликате, возвращается '', чтобы потребители
// (например, $<name> в replace) выбирали реально сматчившуюся группу.
// EN: Group name aware of duplicates: for an unmatched group whose duplicate
// EN: name matched elsewhere returns '', so consumers (e.g. $<name> in
// EN: replace) select the group that actually matched.
function TJSRegExp.GroupName(AGroup: Integer): UnicodeString;
var
  I: Integer;
  Name: UnicodeString;
  HasValid: Boolean;
begin
  if (FGroupNames = nil) or (AGroup < 1) or
    (AGroup > FGroupNames.Count) then
    Exit('');
  Name := FGroupNames[AGroup - 1];
  Result := Name;
  if (Name = '') or FCaps[AGroup].Valid then
    Exit;
  HasValid := False;
  for I := 1 to FGroupNames.Count do
    if (I <> AGroup) and (FGroupNames[I - 1] = Name) and FCaps[I].Valid then
    begin
      HasValid := True;
      Break;
    end;
  if HasValid then
    Result := '';
end;

function TJSRegExp.GroupNameRaw(AGroup: Integer): UnicodeString;
begin
  if (FGroupNames <> nil) and (AGroup >= 1) and
    (AGroup <= FGroupNames.Count) then
    Result := FGroupNames[AGroup - 1]
  else
    Result := '';
end;

function TJSRegExp.HasNamedGroups: Boolean;
var
  I: Integer;
begin
  Result := False;
  if FGroupNames <> nil then
    for I := 0 to FGroupNames.Count - 1 do
      if FGroupNames[I] <> '' then
        Exit(True);
end;

function TJSRegExp.Get(const AName: UnicodeString): TJSValue;
begin
  // source/global/flags/... зарегистрированы accessor-ами на
  // RegExp.prototype; собственные переопределения (включая getter-ы)
  // должны иметь приоритет, поэтому используется обычный поиск по цепочке.
  // EN: source/global/flags/... are accessors on RegExp.prototype; own
  // overrides (including getters) must take priority, so use the ordinary
  // prototype-chain lookup.
  Result := inherited Get(AName);
end;

procedure TJSRegExp.Put(const AName: UnicodeString; AValue: TJSValue;
  AThrow: Boolean);
begin
  if AName = 'lastIndex' then
  begin
    // Храним исходное значение; ToInteger выполняется только в exec.
    // EN: Store original value; ToInteger is performed only in exec.
    inherited Put(AName, AValue, AThrow);
    Exit;
  end;
  inherited Put(AName, AValue, AThrow);
end;

// Canonicalize (22.2.3.2.1) для non-Unicode ignoreCase: ToUpperCase одного
// code unit; если результат состоит не из одного символа или non-Latin1
// отобразился в Latin1 — исходный символ без изменений.
// EN: Canonicalize (22.2.3.2.1) for non-Unicode ignoreCase: ToUpperCase of a
// single code unit; if the result is not one character or non-Latin1 maps to
// Latin1, the original character is returned unchanged.
function CanonicalizeNonUnicode(C: WideChar): WideChar;
var
  U: UnicodeString;
begin
  U := UnicodeUpperCase(C);
  if Length(U) = 1 then
  begin
    if (Ord(C) >= 128) and (Ord(U[1]) < 128) then
      Result := C
    else
      Result := U[1];
  end
  else
    Result := C;
end;

function TJSRegExp.CharEq(A, B: WideChar): Boolean;
begin
  if A = B then
    Exit(True);
  if not FIgnoreCase then
    Exit(False);
  if FUnicode then
    Result := JSUnicodeSimpleFold(Ord(A)) = JSUnicodeSimpleFold(Ord(B))
  else
    Result := CanonicalizeNonUnicode(A) = CanonicalizeNonUnicode(B);
end;

function TJSRegExp.CodeCharEq(A, B: LongWord): Boolean;
begin
  if A = B then
    Exit(True);
  if not FIgnoreCase then
    Exit(False);
  if FUnicode then
    Exit(JSUnicodeSimpleFold(A) = JSUnicodeSimpleFold(B));
  if (A <= $FFFF) and (B <= $FFFF) then
    Exit(CharEq(WideChar(A), WideChar(B)));
  Result := False;
end;

// Сбрасывает преддекодированный буфер UTF-16 code points при смене subject.
// EN: Resets the predecoded UTF-16 code-point buffer when the subject changes.
procedure TJSRegExp.ResetSubjectCodes;
begin
  FSubjectCodesReady := False;
  FSubjectCodesPtr := nil;
  FSubjectCodeReads := 0;
  FSubjectMaxPos := 0;
  FSubjectBacktracks := 0;
  if FSubjectCodes <> nil then
    FSubjectCodes.Clear;
end;

// Строит плоский буфер code points (по одному LongWord на UTF-16 offset)
// для длинных u/v-subject-ов: горячий цикл читает code point и units без
// повторной проверки суррогатных пар. Для low surrogate сохраняется его
// собственное значение, чтобы поведение SubjectAt на середине пары не
// изменилось.
// EN: Builds a flat code-point buffer (one LongWord per UTF-16 offset) for
// long u/v subjects: the hot loop reads code point and units without
// re-checking surrogate pairs. A low surrogate keeps its own value so
// SubjectAt behavior in the middle of a pair is unchanged.
procedure TJSRegExp.BuildSubjectCodes(const S: UnicodeString);
var
  I, Len: Integer;
  C: WideChar;
  P: PLongWord;
  Code: LongWord;
begin
  Len := Length(S);
  if FSubjectCodes = nil then
    FSubjectCodes := TMemoryStream.Create;
  FSubjectCodes.Clear;
  FSubjectCodes.SetSize(Len * SizeOf(LongWord));
  P := PLongWord(FSubjectCodes.Memory);
  FSubjectCodesPtr := P;
  I := 0;
  while I < Len do
  begin
    C := S[I + 1];
    if IsHighSurrogate(C) and (I + 1 < Len) and IsLowSurrogate(S[I + 2]) then
    begin
      Code := $10000 + ((Ord(C) - $D800) shl 10) +
        (Ord(S[I + 2]) - $DC00);
      P[I] := Code;
      P[I + 1] := Ord(S[I + 2]);
      Inc(I, 2);
    end
    else
    begin
      P[I] := Ord(C);
      Inc(I);
    end;
  end;
  FSubjectCodesReady := True;
end;

function TJSRegExp.SubjectAt(APos: Integer; out ACode: LongWord;
  out AUnits: Integer): Boolean;
var
  C: WideChar;
begin
  ACode := 0;
  AUnits := 0;
  if (APos < 0) or (APos >= Length(FSubject)) then
    Exit(False);
  if FUnicode and (Length(FSubject) > 64) then
  begin
    if not FSubjectCodesReady then
    begin
      Inc(FSubjectCodeReads);
      if APos < FSubjectMaxPos then
        Inc(FSubjectBacktracks)
      else if APos > FSubjectMaxPos then
        FSubjectMaxPos := APos;
      // Ленивая сборка только при повторных обращениях/откатах к длинной
      // строке: линейный проход не платит за копирование, а backtracking
      // перестаёт повторно декодировать суррогатные пары.
      // EN: Lazy build only when a long subject is revisited/backtracked:
      // EN: a linear pass does not pay for copying, while backtracking stops
      // EN: re-decoding surrogate pairs.
      if (FSubjectCodeReads >= 64) and (FSubjectBacktracks >= 8) then
        BuildSubjectCodes(FSubject);
    end;
    if FSubjectCodesReady and (FSubjectCodesPtr <> nil) then
    begin
      ACode := FSubjectCodesPtr[APos];
      if ACode > $FFFF then
        AUnits := 2
      else
        AUnits := 1;
      Exit(True);
    end;
  end;
  C := FSubject[APos + 1];
  if FUnicode and IsHighSurrogate(C) and (APos + 1 < Length(FSubject)) and
    IsLowSurrogate(FSubject[APos + 2]) then
  begin
    ACode := $10000 + ((Ord(C) - $D800) shl 10) +
      (Ord(FSubject[APos + 2]) - $DC00);
    AUnits := 2;
  end
  else
  begin
    ACode := Ord(C);
    AUnits := 1;
  end;
  Result := True;
end;

// Символ/code point, заканчивающийся ровно на позиции APos: APos — граница
// между UTF-16 единицами; для Unicode-режима учитывается суррогатная пара.
// EN: Symbol/code point ending exactly at APos: APos is a UTF-16 boundary;
// EN: Unicode mode combines a trailing surrogate pair.
function TJSRegExp.SubjectBefore(APos: Integer; out ACode: LongWord;
  out AUnits: Integer): Boolean;
var
  C: WideChar;
begin
  ACode := 0;
  AUnits := 0;
  if (APos <= 0) or (APos > Length(FSubject)) then
    Exit(False);
  C := FSubject[APos];
  if FUnicode and (APos >= 2) and IsLowSurrogate(C) and
    IsHighSurrogate(FSubject[APos - 1]) then
  begin
    ACode := $10000 + ((Ord(FSubject[APos - 1]) - $D800) shl 10) +
      (Ord(C) - $DC00);
    AUnits := 2;
  end
  else
  begin
    ACode := Ord(C);
    AUnits := 1;
  end;
  Result := True;
end;

// Множество word-символов по текущим модификаторам (GetWordCharacters):
// 63 ASCII-символа плюс символы, чья канонизация при i попадает в это
// множество. В u-режиме канонизация — simple case folding (ſ→s, K→k),
// поэтому \b/\B динамически следуют за inline-модификаторами i.
// EN: Word-character set for the active modifiers (GetWordCharacters): the 63
// EN: ASCII word characters plus any character whose canonicalization under i
// EN: is one of them. Under u, canonicalization is simple case folding
// EN: (ſ→s, K→k), so \b/\B follow inline i modifiers dynamically.
function TJSRegExp.IsWordCodePoint(C: LongWord): Boolean;
var
  Folded: LongWord;
begin
  Result := ((C >= Ord('a')) and (C <= Ord('z'))) or
    ((C >= Ord('A')) and (C <= Ord('Z'))) or
    ((C >= Ord('0')) and (C <= Ord('9'))) or (C = Ord('_'));
  if Result or (not FIgnoreCase) then
    Exit;
  if FUnicode then
  begin
    Folded := JSUnicodeSimpleFold(C);
    Result := ((Folded >= Ord('a')) and (Folded <= Ord('z'))) or
      ((Folded >= Ord('A')) and (Folded <= Ord('Z'))) or
      ((Folded >= Ord('0')) and (Folded <= Ord('9'))) or (Folded = Ord('_'));
  end
  else if C <= $FFFF then
  begin
    Folded := Ord(CanonicalizeNonUnicode(WideChar(C)));
    Result := ((Folded >= Ord('a')) and (Folded <= Ord('z'))) or
      ((Folded >= Ord('A')) and (Folded <= Ord('Z'))) or
      ((Folded >= Ord('0')) and (Folded <= Ord('9'))) or (Folded = Ord('_'));
  end;
end;

function TJSRegExp.IsWordChar(C: WideChar): Boolean;
begin
  Result := IsWordCodePoint(Ord(C));
end;

function TJSRegExp.IsLineTerm(C: WideChar): Boolean;
begin
  Result := (C = #10) or (C = #13) or (C = #$2028) or (C = #$2029);
end;

// Проверка символа в классе [...] с negated и ignoreCase; диапазоны хранятся
// в TRegRangeList.
// EN: Character check in [...] class with negated and ignoreCase; ranges are stored in TRegRangeList.
function TJSRegExp.MatchClass(ANode: TRegNode; APos: Integer;
  out AEndPos: Integer): Boolean;
var
  I, Units, BestLen, BestUnits, CodePoints: Integer;
  Code: LongWord;
  S: UnicodeString;
  MatchOK: Boolean;
begin
  AEndPos := APos;
  if ANode.Strings <> nil then
  begin
    // v-режим: из нескольких подходящих строк класса выбирается самая длинная.
    // EN: v mode: among several matching class strings the longest wins.
    BestLen := -1;
    BestUnits := 0;
    for I := 0 to ANode.Strings.Count - 1 do
    begin
      S := ANode.Strings.NameAt(I);
      if FIgnoreCase and FUnicodeSets then
        MatchOK := MatchFoldedStringAt(FSubject, S, APos, Units)
      else
      begin
        if APos + Length(S) > Length(FSubject) then
          Continue;
        Units := Length(S);
        MatchOK := Copy(FSubject, APos + 1, Length(S)) = S;
      end;
      CodePoints := StringCodePointCount(S);
      if MatchOK and ((CodePoints > BestLen) or
        ((CodePoints = BestLen) and (Units > BestUnits))) then
      begin
        BestLen := CodePoints;
        BestUnits := Units;
      end;
    end;
    if BestLen >= 0 then
    begin
      AEndPos := APos + BestUnits;
      if ANode.Negated then
        Exit(False);
      Exit(True);
    end;
    if ANode.Negated then
      Exit(True);
  end;
  if not SubjectAt(APos, Code, Units) then
    Exit(False);
  if CharInClass(ANode, Code) then
  begin
    AEndPos := APos + Units;
    Exit(True);
  end;
  Result := False;
end;

// Проверка \p{...}/\P{...} с учётом inline ignoreCase. Для i+u матчинг
// идёт по классу простой свёртки: \p принимает символ, если ЛЮБОЙ
// представитель его класса есть в property-множестве; \P — если любой
// представитель НЕ входит в него (это замыкание дополнения, не инверсия
// замыкания исходного множества). Таблица folding покрывает BMP и non-BMP.
// EN: Matches \p{...}/\P{...} honoring inline ignoreCase. Under i+u,
// EN: matching uses the simple-fold class: \p accepts when ANY class member
// EN: is in the property set; \P when any member is NOT in it (closure of
// EN: the complement, not inversion of the original closure). The fold table
// EN: covers BMP and non-BMP.
function TJSRegExp.PropertyMatch(ANode: TRegNode; C: LongWord): Boolean;
var
  InSet: Boolean;
begin
  if FIgnoreCase and FUnicode then
  begin
    if ANode.Negated then
    begin
      // В v-режиме MaybeSimpleCaseFolding/CharacterComplement дают
      // complement от case-fold замыкания свойства (как в [^\p{...}]);
      // в u-режиме сохраняется complement raw-свойства с canonicalize
      // сопоставлением (как \P в [\P]).
      // EN: In v mode MaybeSimpleCaseFolding/CharacterComplement yield the
      // complement of the case-fold closure (same as [^\p{...}]); in u mode
      // the raw-property complement with canonicalize matching is kept (as in
      // \P inside a u class).
      if FUnicodeSets then
        Exit(not JSUnicodeSetHasFolded(ANode.SetId, C))
      else
        Exit(JSUnicodeSetHasFoldedComplement(ANode.SetId, C));
    end;
    Exit(JSUnicodeSetHasFolded(ANode.SetId, C));
  end;
  InSet := JSUnicodeSetHas(ANode.SetId, C);
  if ANode.Negated then
    Result := not InSet
  else
    Result := InSet;
end;

// Проверка символа в классе [...] с negated и ignoreCase. Диапазоны классов
// нормализованы; в Unicode-режиме используется бинарный поиск, а при
// ignoreCase — весь класс simple case folding символа. В не-Unicode режиме
// применяется Canonicalize (ToUpperCase с запретом non-Latin1 -> Latin1).
// EN: Character check in [...] with negated and ignoreCase. Class ranges are
// EN: normalized; Unicode mode uses binary search and, under ignoreCase, the
// EN: whole simple-fold class. Non-Unicode mode applies Canonicalize
// EN: (ToUpperCase with the non-Latin1 -> Latin1 prohibition).
function TJSRegExp.CharInClass(ANode: TRegNode; C: LongWord): Boolean;
var
  I: Integer;
  InSet: Boolean;
  R: TRegRange;
  LC, UC, K: LongWord;
  Canon: WideChar;
  LowerTxt: UnicodeString;
begin
  if FUnicode then
  begin
    if FIgnoreCase then
      InSet := FoldClassRangeHas(ANode.Ranges, C)
    else
      InSet := RangeListHas(ANode.Ranges, C);
  end
  else
  begin
    InSet := False;
    if FIgnoreCase and (C <= $FFFF) then
    begin
      // Non-Unicode Canonicalize: сравниваем канонический вид входа с
      // диапазоном и с preimage-представителями (нижний регистр/малые
      // диапазоны), сохраняя запрет non-Latin1 -> Latin1.
      // EN: Non-Unicode Canonicalize: compare the canonical input against the
      // range and preimage representatives (lowercase/small ranges), keeping
      // the non-Latin1 -> Latin1 prohibition.
      Canon := CanonicalizeNonUnicode(WideChar(C));
      LC := Ord(Canon);
      LowerTxt := UnicodeLowerCase(Canon);
      if Length(LowerTxt) = 1 then
        UC := Ord(LowerTxt[1])
      else
        UC := LC;
      if ANode.Ranges.Contains(C) or ANode.Ranges.Contains(LC) or
        ((UC <> LC) and ANode.Ranges.Contains(UC) and
         (CanonicalizeNonUnicode(WideChar(UC)) = Canon)) then
        InSet := True
      else
      begin
        for I := 0 to ANode.Ranges.Count - 1 do
        begin
          R := ANode.Ranges.RangeAt(I);
          if R.Hi - R.Lo <= 255 then
          begin
            K := R.Lo;
            while K <= R.Hi do
            begin
              if CanonicalizeNonUnicode(WideChar(K)) = Canon then
              begin
                InSet := True;
                Break;
              end;
              Inc(K);
            end;
            if InSet then
              Break;
          end;
        end;
      end;
    end
    else
      InSet := ANode.Ranges.Contains(C);
  end;
  if ANode.WordComplement then
    InSet := InSet or (not IsWordCodePoint(C));
  if ANode.Negated then
    Result := not InSet
  else
    Result := InSet;
end;

// Сопоставление одного атома. Захваты/lookahead сохраняют FCaps и
// восстанавливают их при неудаче, чтобы backtracking не оставлял мусор.
// EN: Match one atom. Captures/lookahead save FCaps and restore them on failure so backtracking does
procedure TJSRegExp.ResetCaps;
var
  I: Integer;
begin
  for I := 0 to 200 do
  begin
    FCaps[I].Valid := False;
    FCaps[I].StartPos := -1;
    FCaps[I].EndPos := -1;
  end;
end;

constructor TRegPoolList.Create;
begin
  inherited Create;
  FPool := TList.Create;
end;

destructor TRegPoolList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TObject(Items[I]).Free;
  for I := 0 to FPool.Count - 1 do
    TObject(FPool.Items[I]).Free;
  FPool.Free;
  inherited Destroy;
end;

procedure TRegPoolList.RecycleLast;
var
  Obj: TObject;
begin
  Obj := TObject(Items[Count - 1]);
  Delete(Count - 1);
  FPool.Add(Obj);
end;

procedure TRegPoolList.TruncateTo(ACount: Integer);
begin
  while Count > ACount do
    RecycleLast;
end;

function TRegFrameList.NewFrame: TRegFrame;
begin
  if FPool.Count > 0 then
  begin
    Result := TRegFrame(FPool.Items[FPool.Count - 1]);
    FPool.Delete(FPool.Count - 1);
  end
  else
    Result := TRegFrame.Create;
  Add(Result);
end;

function TRegFrameList.TopFrame: TRegFrame;
begin
  Result := TRegFrame(Items[Count - 1]);
end;

function TRegFrameList.FrameAt(AIndex: Integer): TRegFrame;
begin
  Result := TRegFrame(Items[AIndex]);
end;

procedure TRegFrame.AssignFrom(AFrame: TRegFrame);
begin
  Kind := AFrame.Kind;
  Seq := AFrame.Seq;
  Term := AFrame.Term;
  Index := AFrame.Index;
  GroupIndex := AFrame.GroupIndex;
  StartPos := AFrame.StartPos;
  PrevPos := AFrame.PrevPos;
  Count := AFrame.Count;
  EndCheck := AFrame.EndCheck;
  OldI := AFrame.OldI;
  OldM := AFrame.OldM;
  OldS := AFrame.OldS;
end;

function TRegFrame.SameAs(AFrame: TRegFrame): Boolean;
begin
  Result := (Kind = AFrame.Kind) and (Seq = AFrame.Seq) and
    (Term = AFrame.Term) and (Index = AFrame.Index) and
    (GroupIndex = AFrame.GroupIndex) and (StartPos = AFrame.StartPos) and
    (PrevPos = AFrame.PrevPos) and (Count = AFrame.Count) and
    (EndCheck = AFrame.EndCheck) and (OldI = AFrame.OldI) and
    (OldM = AFrame.OldM) and (OldS = AFrame.OldS);
end;

constructor TRegCont.Create;
begin
  inherited Create;
  Frames := TList.Create;
end;

destructor TRegCont.Destroy;
var
  I: Integer;
begin
  for I := 0 to Frames.Count - 1 do
    TObject(Frames.Items[I]).Free;
  Frames.Free;
  inherited Destroy;
end;

destructor TRegChoice.Destroy;
begin
  Positions.Free;
  inherited Destroy;
end;

function TRegChoiceList.NewChoice: TRegChoice;
begin
  if FPool.Count > 0 then
  begin
    Result := TRegChoice(FPool.Items[FPool.Count - 1]);
    FPool.Delete(FPool.Count - 1);
  end
  else
    Result := TRegChoice.Create;
  Add(Result);
  Result.MemoTried := False;
end;

function TRegChoiceList.TopChoice: TRegChoice;
begin
  Result := TRegChoice(Items[Count - 1]);
end;

function TRegUndoList.NewEntry: TRegUndoEntry;
begin
  if FPool.Count > 0 then
  begin
    Result := TRegUndoEntry(FPool.Items[FPool.Count - 1]);
    FPool.Delete(FPool.Count - 1);
  end
  else
    Result := TRegUndoEntry.Create;
  Add(Result);
end;

const
  PIKE_MAX_INSTS = 200000;

constructor TPikeProgram.Create;
begin
  inherited Create;
  Insts := TList.Create;
end;

destructor TPikeProgram.Destroy;
var
  I: Integer;
begin
  for I := 0 to Insts.Count - 1 do
    TObject(Insts.Items[I]).Free;
  Insts.Free;
  inherited Destroy;
end;

function TPikeProgram.Count: Integer;
begin
  Result := Insts.Count;
end;

function TPikeProgram.InstAt(AIndex: Integer): TPikeInst;
begin
  Result := TPikeInst(Insts.Items[AIndex]);
end;

function TPikeProgram.Add(AOp: TPikeOp): TPikeInst;
begin
  if Insts.Count >= PIKE_MAX_INSTS then
    raise EPikeTooBig.Create('pike program too big');
  Result := TPikeInst.Create;
  Result.Op := AOp;
  Result.X := -1;
  Result.Y := -1;
  Result.Slot := -1;
  Result.Flags := 0;
  Insts.Add(Result);
end;

constructor TPikeThreadPool.Create;
begin
  inherited Create;
  FFree := TList.Create;
end;

destructor TPikeThreadPool.Destroy;
var
  I: Integer;
begin
  for I := 0 to FFree.Count - 1 do
    TObject(FFree.Items[I]).Free;
  FFree.Free;
  inherited Destroy;
end;

function TPikeThreadPool.Acquire: TPikeThread;
begin
  if FFree.Count > 0 then
  begin
    Result := TPikeThread(FFree.Items[FFree.Count - 1]);
    FFree.Delete(FFree.Count - 1);
  end
  else
    Result := TPikeThread.Create;
end;

function TPikeThreadPool.AcquireCopy(ASrc: TPikeThread): TPikeThread;
begin
  Result := Acquire;
  Result.PC := ASrc.PC;
  Result.StartPos := ASrc.StartPos;
  Result.Caps := ASrc.Caps;
end;

procedure TPikeThreadPool.Release(AThread: TPikeThread);
begin
  FFree.Add(AThread);
end;

constructor TPikeSlot.Create;
begin
  inherited Create;
  Stamp := 0;
  Thread := TPikeThread.Create;
end;

destructor TPikeSlot.Destroy;
begin
  Thread.Free;
  inherited Destroy;
end;

constructor TPikeSlotList.Create(ACount: Integer);
var
  I: Integer;
begin
  inherited Create;
  Slots := TList.Create;
  Order := TList.Create;
  Gen := 0;
  for I := 0 to ACount - 1 do
    Slots.Add(TPikeSlot.Create);
end;

destructor TPikeSlotList.Destroy;
var
  I: Integer;
begin
  for I := 0 to Slots.Count - 1 do
    TObject(Slots.Items[I]).Free;
  Slots.Free;
  Order.Free;
  inherited Destroy;
end;

procedure TPikeSlotList.Reset;
var
  I: Integer;
begin
  Inc(Gen);
  if Gen = High(Integer) then
  begin
    for I := 0 to Slots.Count - 1 do
      SlotAt(I).Stamp := 0;
    Gen := 1;
  end;
  Order.Clear;
end;

function TPikeSlotList.SlotAt(AIndex: Integer): TPikeSlot;
begin
  Result := TPikeSlot(Slots.Items[AIndex]);
end;

procedure TPikeSlotList.AddSlot(ASlot: TPikeSlot);
begin
  Order.Add(ASlot);
end;

destructor TRegMemoBucket.Destroy;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TObject(Items[I]).Free;
  inherited Destroy;
end;

function MemoHash(AContId, AStatePtr: PtrUInt;
  AStateIndex, APos, AFlags, ACountKey: Integer): LongWord;
begin
  Result := LongWord(AContId) xor LongWord(AStatePtr shr 3) xor
    (LongWord(AStateIndex) * 2654435761) xor
    (LongWord(APos) * 2246822519) xor
    (LongWord(AFlags) * 3266489917) xor
    (LongWord(ACountKey) * 374761393);
end;

constructor TRegMemoSet.Create(ALimit: Integer);
var
  I: Integer;
begin
  inherited Create;
  FLimit := ALimit;
  FCount := 0;
  FBuckets := TList.Create;
  for I := 0 to REGEXP_MEMO_BUCKETS - 1 do
    FBuckets.Add(TRegMemoBucket.Create);
end;

destructor TRegMemoSet.Destroy;
var
  I: Integer;
begin
  for I := 0 to FBuckets.Count - 1 do
    TObject(FBuckets.Items[I]).Free;
  FBuckets.Free;
  inherited Destroy;
end;

function TRegMemoSet.BucketFor(AContId, AStatePtr: PtrUInt;
  AStateIndex, APos, AFlags, ACountKey: Integer): TRegMemoBucket;
begin
  Result := TRegMemoBucket(FBuckets.Items[
    MemoHash(AContId, AStatePtr, AStateIndex, APos, AFlags, ACountKey) mod
      REGEXP_MEMO_BUCKETS]);
end;

// Проверка точного совпадения всех полей ключа: хеш служит только для
// выбора бакета, коллизии не приводят к ложным провалам.
// EN: Exact tuple comparison; the hash only selects a bucket, so collisions
// EN: cannot produce false failures.
function TRegMemoSet.Has(AContId, AStatePtr: PtrUInt;
  AStateIndex, APos, AFlags, ACountKey: Integer): Boolean;
var
  B: TRegMemoBucket;
  E: TRegMemoEntry;
  I: Integer;
begin
  B := BucketFor(AContId, AStatePtr, AStateIndex, APos, AFlags, ACountKey);
  for I := 0 to B.Count - 1 do
  begin
    E := TRegMemoEntry(B.Items[I]);
    if (E.ContId = AContId) and (E.StatePtr = AStatePtr) and
       (E.StateIndex = AStateIndex) and (E.Pos = APos) and
       (E.Flags = AFlags) and (E.CountKey = ACountKey) then
      Exit(True);
  end;
  Result := False;
end;

procedure TRegMemoSet.Add(AContId, AStatePtr: PtrUInt;
  AStateIndex, APos, AFlags, ACountKey: Integer);
var
  B: TRegMemoBucket;
  E: TRegMemoEntry;
begin
  if FCount >= FLimit then
    Exit;
  if Has(AContId, AStatePtr, AStateIndex, APos, AFlags, ACountKey) then
    Exit;
  B := BucketFor(AContId, AStatePtr, AStateIndex, APos, AFlags, ACountKey);
  E := TRegMemoEntry.Create;
  E.ContId := AContId;
  E.StatePtr := AStatePtr;
  E.StateIndex := AStateIndex;
  E.Pos := APos;
  E.Flags := AFlags;
  E.CountKey := ACountKey;
  B.Add(E);
  Inc(FCount);
end;

constructor TRegContTable.Create;
var
  I: Integer;
begin
  inherited Create;
  FNextId := 1;
  FBuckets := TList.Create;
  for I := 0 to REGEXP_MEMO_BUCKETS - 1 do
    FBuckets.Add(TList.Create);
end;

destructor TRegContTable.Destroy;
var
  I, J: Integer;
  B: TList;
begin
  for I := 0 to FBuckets.Count - 1 do
  begin
    B := TList(FBuckets.Items[I]);
    for J := 0 to B.Count - 1 do
      TObject(B.Items[J]).Free;
    B.Free;
  end;
  FBuckets.Free;
  inherited Destroy;
end;

function TRegContTable.BucketFor(AHash: LongWord): TList;
begin
  Result := TList(FBuckets.Items[AHash mod REGEXP_MEMO_BUCKETS]);
end;

function TRegContTable.HashFrames(Frames: TRegFrameList): LongWord;
var
  I: Integer;
  H: LongWord;
  F: TRegFrame;
begin
  H := 2166136261;
  for I := 0 to Frames.Count - 1 do
  begin
    F := Frames.FrameAt(I);
    H := (H xor LongWord(Ord(F.Kind))) * 16777619;
    H := (H xor PtrUInt(Pointer(F.Seq))) * 16777619;
    H := (H xor PtrUInt(Pointer(F.Term))) * 16777619;
    H := (H xor LongWord(F.Index)) * 16777619;
    H := (H xor LongWord(F.GroupIndex)) * 16777619;
    H := (H xor LongWord(F.StartPos)) * 16777619;
    H := (H xor LongWord(F.PrevPos)) * 16777619;
    H := (H xor LongWord(F.Count)) * 16777619;
    H := (H xor LongWord(F.EndCheck)) * 16777619;
    H := (H xor LongWord(Ord(F.OldI) or (Ord(F.OldM) shl 1) or
      (Ord(F.OldS) shl 2))) * 16777619;
  end;
  Result := H;
end;

function TRegContTable.SameFrames(A, B: TList): Boolean;
var
  I: Integer;
begin
  if A.Count <> B.Count then
    Exit(False);
  for I := 0 to A.Count - 1 do
    if not TRegFrame(A.Items[I]).SameAs(TRegFrame(B.Items[I])) then
      Exit(False);
  Result := True;
end;

function TRegContTable.Intern(Frames: TRegFrameList): TRegCont;
var
  H: LongWord;
  B: TList;
  I: Integer;
  C: TRegCont;
  F: TRegFrame;
begin
  H := HashFrames(Frames);
  B := BucketFor(H);
  for I := 0 to B.Count - 1 do
  begin
    C := TRegCont(B.Items[I]);
    if (C.Hash = H) and SameFrames(C.Frames, Frames) then
      Exit(C);
  end;
  C := TRegCont.Create;
  C.Hash := H;
  C.Id := FNextId;
  Inc(FNextId);
  for I := 0 to Frames.Count - 1 do
  begin
    F := TRegFrame.Create;
    F.AssignFrom(Frames.FrameAt(I));
    C.Frames.Add(F);
  end;
  B.Add(C);
  Result := C;
end;

procedure TJSRegExp.CheckStep;
begin
  Inc(FMatchSteps);
  if (FStepLimit > 0) and (FMatchSteps > FStepLimit) then
    raise EJSThrow.Create('RangeError: regular expression too complex', nil, 0, 0);
end;

procedure TJSRegExp.CheckFrameCount(ACount: Int64);
begin
  if (FStackLimit > 0) and (ACount > FStackLimit) then
    raise EJSThrow.Create('RangeError: regular expression too complex', nil, 0, 0);
end;

procedure TJSRegExp.UndoSetCap(AUndo: TRegUndoList; AIndex: Integer;
  AValid: Boolean; AStart, AEnd: Integer);
var
  E: TRegUndoEntry;
begin
  if (AIndex < 0) or (AIndex > 200) then
    Exit;
  E := AUndo.NewEntry;
  E.Kind := ukCap;
  E.Index := AIndex;
  E.OldCap := FCaps[AIndex];
  FCaps[AIndex].Valid := AValid;
  FCaps[AIndex].StartPos := AStart;
  FCaps[AIndex].EndPos := AEnd;
end;

procedure TJSRegExp.UndoSetFlags(AUndo: TRegUndoList;
  AOldI, AOldM, AOldS: Boolean);
var
  E: TRegUndoEntry;
begin
  E := AUndo.NewEntry;
  E.Kind := ukFlags;
  E.OldI := AOldI;
  E.OldM := AOldM;
  E.OldS := AOldS;
end;

// Откат захватов и inline-флагов до сохранённой метки журнала.
// EN: Roll back captures and inline flags to a saved undo-log mark.
procedure TJSRegExp.UndoRollback(AUndo: TRegUndoList; AMark: Integer);
var
  I: Integer;
  E: TRegUndoEntry;
begin
  for I := AUndo.Count - 1 downto AMark do
  begin
    E := TRegUndoEntry(AUndo.Items[I]);
    if E.Kind = ukCap then
      FCaps[E.Index] := E.OldCap
    else
    begin
      FIgnoreCase := E.OldI;
      FMultiline := E.OldM;
      FDotAll := E.OldS;
    end;
  end;
  AUndo.TruncateTo(AMark);
end;

// Сброс захватов внутри тела квантификатора перед новой итерацией;
// каждое изменение логируется, чтобы откат точки возврата был точным.
// EN: Reset captures inside a quantifier atom before each retry; every write
// EN: is logged so choice-point rollback is exact.
procedure TJSRegExp.ClearCapsInNode(ANode: TRegNode; AUndo: TRegUndoList);
begin
  if ANode = nil then
    Exit;
  // Backreference хранит номер группы, но не должен сбрасывать её capture.
  // EN: Backreference stores group number but must not reset its capture.
  if (ANode.Kind = rnGroup) and (ANode.GroupIndex > 0) then
    UndoSetCap(AUndo, ANode.GroupIndex, False, -1, -1);
  if ANode.Child <> nil then
    ClearCapsInAlt(ANode.Child, AUndo);
end;

procedure TJSRegExp.ClearCapsInSeq(ASeq: TRegSequence; AUndo: TRegUndoList);
var
  I: Integer;
begin
  for I := 0 to ASeq.Count - 1 do
    ClearCapsInNode(ASeq.TermAt(I).Atom, AUndo);
end;

procedure TJSRegExp.ClearCapsInAlt(AAlt: TRegAlternation; AUndo: TRegUndoList);
var
  I: Integer;
begin
  for I := 0 to AAlt.Count - 1 do
    ClearCapsInSeq(AAlt.SeqAt(I), AUndo);
end;

procedure TJSRegExp.ApplyModifiers(ANode: TRegNode;
  out AOldI, AOldM, AOldS: Boolean);
begin
  AOldI := FIgnoreCase;
  AOldM := FMultiline;
  AOldS := FDotAll;
  if (ANode.ModAdd and 1) <> 0 then FIgnoreCase := True;
  if (ANode.ModRemove and 1) <> 0 then FIgnoreCase := False;
  if (ANode.ModAdd and 2) <> 0 then FMultiline := True;
  if (ANode.ModRemove and 2) <> 0 then FMultiline := False;
  if (ANode.ModAdd and 4) <> 0 then FDotAll := True;
  if (ANode.ModRemove and 4) <> 0 then FDotAll := False;
end;

function TJSRegExp.CurrentFlags: Integer;
begin
  Result := (Ord(FIgnoreCase) shl 2) or (Ord(FMultiline) shl 1) or Ord(FDotAll);
end;

function TJSRegExp.HasBackrefNode(ANode: TRegNode): Boolean;
begin
  if ANode = nil then
    Exit(False);
  if ANode.Kind = rnBackref then
    Exit(True);
  Result := HasBackrefAlt(ANode.Child);
end;

function TJSRegExp.HasBackrefSeq(ASeq: TRegSequence): Boolean;
var
  I: Integer;
begin
  for I := 0 to ASeq.Count - 1 do
    if HasBackrefNode(ASeq.TermAt(I).Atom) then
      Exit(True);
  Result := False;
end;

function TJSRegExp.HasBackrefAlt(AAlt: TRegAlternation): Boolean;
var
  I: Integer;
begin
  if AAlt = nil then
    Exit(False);
  for I := 0 to AAlt.Count - 1 do
    if HasBackrefSeq(AAlt.SeqAt(I)) then
      Exit(True);
  Result := False;
end;


// --- R-1b: компиляция AST в программу Pike VM и симуляция с тегами ---
// EN: --- R-1b: AST-to-Pike-program compilation and tagged simulation ---

function TJSRegExp.HasLookaroundNode(ANode: TRegNode): Boolean;
begin
  if ANode = nil then
    Exit(False);
  if (ANode.Kind = rnLookahead) or (ANode.Kind = rnLookbehind) then
    Exit(True);
  Result := HasLookaroundAlt(ANode.Child);
end;

function TJSRegExp.HasLookaroundSeq(ASeq: TRegSequence): Boolean;
var
  I: Integer;
begin
  for I := 0 to ASeq.Count - 1 do
    if HasLookaroundNode(ASeq.TermAt(I).Atom) then
      Exit(True);
  Result := False;
end;

function TJSRegExp.HasLookaroundAlt(AAlt: TRegAlternation): Boolean;
var
  I: Integer;
begin
  if AAlt = nil then
    Exit(False);
  for I := 0 to AAlt.Count - 1 do
    if HasLookaroundSeq(AAlt.SeqAt(I)) then
      Exit(True);
  Result := False;
end;


// Может ли узел/последовательность/альтернатива совпасть с пустой строкой.
// Нужно для консервативного выбора: квантификатор над nullable-телом требует
// точной ES RepeatMatcher-семантики пустых итераций, которую обслуживает R-1a.
// EN: Whether a node/sequence/alternation can match an empty string. Used for
// EN: conservative engine selection: a quantifier over a nullable body needs
// EN: exact ES RepeatMatcher empty-iteration semantics, served by R-1a.
function TJSRegExp.NullableNode(ANode: TRegNode): Boolean;
begin
  if ANode = nil then
    Exit(True);
  case ANode.Kind of
    rnEmpty, rnStart, rnEnd, rnWordBoundary, rnNotWordBoundary,
    rnBackref, rnLookahead, rnLookbehind:
      Result := True;
    rnGroup:
      Result := NullableAlt(ANode.Child);
  else
    Result := False;
  end;
end;

function TJSRegExp.NullableSeq(ASeq: TRegSequence): Boolean;
var
  I: Integer;
  Term: TRegTerm;
begin
  for I := 0 to ASeq.Count - 1 do
  begin
    Term := ASeq.TermAt(I);
    if Term.HasQuant then
    begin
      if Term.Min > 0 then
        Exit(False);
    end
    else if not NullableNode(Term.Atom) then
      Exit(False);
  end;
  Result := True;
end;

function TJSRegExp.NullableAlt(AAlt: TRegAlternation): Boolean;
var
  I: Integer;
begin
  if AAlt = nil then
    Exit(True);
  for I := 0 to AAlt.Count - 1 do
    if NullableSeq(AAlt.SeqAt(I)) then
      Exit(True);
  Result := False;
end;

function TJSRegExp.HasNullableQuantNode(ANode: TRegNode): Boolean;
begin
  if ANode = nil then
    Exit(False);
  Result := HasNullableQuantAlt(ANode.Child);
end;

function TJSRegExp.HasNullableQuantSeq(ASeq: TRegSequence): Boolean;
var
  I: Integer;
  Term: TRegTerm;
begin
  for I := 0 to ASeq.Count - 1 do
  begin
    Term := ASeq.TermAt(I);
    if Term.HasQuant and NullableNode(Term.Atom) then
      Exit(True);
    if HasNullableQuantNode(Term.Atom) then
      Exit(True);
  end;
  Result := False;
end;

function TJSRegExp.HasNullableQuantAlt(AAlt: TRegAlternation): Boolean;
var
  I: Integer;
begin
  if AAlt = nil then
    Exit(False);
  for I := 0 to AAlt.Count - 1 do
    if HasNullableQuantSeq(AAlt.SeqAt(I)) then
      Exit(True);
  Result := False;
end;

// Шаблон вида ^<simple atom><квантификатор>$: R-1a линейный fast-path
// быстрее, чем общий Pike VM, поэтому Pike для него не строим.
// EN: Pattern of the form ^<simple atom><quantifier>$: R-1a's linear fast path
// is faster than the general Pike VM, so skip building Pike for it.
function IsSimpleAnchoredQuantAlt(AAlt: TRegAlternation): Boolean;
var
  Seq: TRegSequence;
  T0, T1, T2: TRegTerm;
begin
  Result := False;
  if (AAlt = nil) or (AAlt.Count <> 1) then
    Exit;
  Seq := AAlt.SeqAt(0);
  if (Seq.Count <> 3) then
    Exit;
  T0 := Seq.TermAt(0);
  T1 := Seq.TermAt(1);
  T2 := Seq.TermAt(2);
  if T0.HasQuant or T2.HasQuant then
    Exit;
  if (T0.Atom = nil) or (T0.Atom.Kind <> rnStart) then
    Exit;
  if (T2.Atom = nil) or (T2.Atom.Kind <> rnEnd) then
    Exit;
  if (not T1.HasQuant) or (T1.Atom = nil) then
    Exit;
  Result := T1.Atom.Kind in [rnChar, rnAny, rnClass, rnProperty];
end;

procedure TJSRegExp.PikeCompileNode(ANode: TRegNode; AFlags: Byte);
var
  Inst: TPikeInst;
  NewFlags: Byte;
  GroupSlot: Integer;
begin
  case ANode.Kind of
    rnEmpty:
      Exit;
    rnGroup:
      begin
        NewFlags := AFlags;
        if (ANode.ModAdd and 1) <> 0 then NewFlags := NewFlags or 4;
        if (ANode.ModRemove and 1) <> 0 then NewFlags := NewFlags and not 4;
        if (ANode.ModAdd and 2) <> 0 then NewFlags := NewFlags or 2;
        if (ANode.ModRemove and 2) <> 0 then NewFlags := NewFlags and not 2;
        if (ANode.ModAdd and 4) <> 0 then NewFlags := NewFlags or 1;
        if (ANode.ModRemove and 4) <> 0 then NewFlags := NewFlags and not 1;
        GroupSlot := ANode.GroupIndex;
        if (GroupSlot > 0) and (GroupSlot <= High(TRegCaps)) then
        begin
          Inst := FPike.Add(poSave);
          Inst.Slot := GroupSlot;
          Inst.Y := 0;
        end;
        PikeCompileAlt(ANode.Child, NewFlags);
        if (GroupSlot > 0) and (GroupSlot <= High(TRegCaps)) then
        begin
          Inst := FPike.Add(poSave);
          Inst.Slot := GroupSlot;
          Inst.Y := 1;
        end;
      end;
    rnBackref, rnLookahead, rnLookbehind:
      Exit;
  else
    begin
      Inst := FPike.Add(poNode);
      Inst.Node := ANode;
      Inst.Flags := AFlags;
    end;
  end;
end;

function TJSRegExp.PikeGroupRangeNode(ANode: TRegNode;
  out ALo, AHi: Integer): Boolean;
var
  Lo, Hi: Integer;
begin
  ALo := 0;
  AHi := -1;
  if ANode = nil then
    Exit(False);
  Result := False;
  if ANode.Kind = rnGroup then
  begin
    Result := True;
    if ANode.GroupIndex > 0 then
    begin
      ALo := ANode.GroupIndex;
      AHi := ANode.GroupIndex;
    end;
  end;
  if PikeGroupRangeAlt(ANode.Child, Lo, Hi) then
  begin
    if not Result then
    begin
      ALo := Lo;
      AHi := Hi;
      Result := True;
    end
    else
    begin
      if Lo < ALo then ALo := Lo;
      if Hi > AHi then AHi := Hi;
    end;
  end;
end;

function TJSRegExp.PikeGroupRangeAlt(AAlt: TRegAlternation;
  out ALo, AHi: Integer): Boolean;
var
  I, J, Lo, Hi: Integer;
  Seq: TRegSequence;
  Term: TRegTerm;
begin
  ALo := 0;
  AHi := -1;
  Result := False;
  if AAlt = nil then
    Exit;
  for I := 0 to AAlt.Count - 1 do
  begin
    Seq := AAlt.SeqAt(I);
    for J := 0 to Seq.Count - 1 do
    begin
      Term := Seq.TermAt(J);
      if PikeGroupRangeNode(Term.Atom, Lo, Hi) then
      begin
        if not Result then
        begin
          ALo := Lo;
          AHi := Hi;
          Result := True;
        end
        else
        begin
          if Lo < ALo then ALo := Lo;
          if Hi > AHi then AHi := Hi;
        end;
      end;
    end;
  end;
end;

// Сброс captures тела квантификатора перед новой итерацией (ES RepeatMatcher).
// EN: Clear captures of a quantifier body before a new iteration (ES RepeatMatcher).
procedure TJSRegExp.PikeEmitClear(ANode: TRegNode);
var
  Lo, Hi: Integer;
  Inst: TPikeInst;
begin
  if PikeGroupRangeNode(ANode, Lo, Hi) and (Hi >= Lo) then
  begin
    Inst := FPike.Add(poClear);
    Inst.X := Lo;
    Inst.Y := Hi;
  end;
end;

procedure TJSRegExp.PikeCompileQuant(ATerm: TRegTerm; AFlags: Byte);
var
  I: Integer;
  Split, Jmp, PrevSplit: TPikeInst;
  LoopStart, BodyStart, AfterPos: Integer;
begin
  // Pike VM разворачивает ограниченные повторы в инструкции; огромные
  // квантификаторы отдаём R-1a, чтобы не строить гигантскую программу.
  // EN: Pike VM unrolls bounded repetitions into instructions; huge
  // quantifiers fall back to R-1a instead of building a giant program.
  if (ATerm.Min > 10000) or (ATerm.Max > 10000) then
    raise EPikeTooBig.Create('pike quantifier too big');
  if (ATerm.Max >= 0) and (ATerm.Max <= 0) then
    Exit;
  for I := 1 to ATerm.Min do
  begin
    PikeEmitClear(ATerm.Atom);
    PikeCompileNode(ATerm.Atom, AFlags);
  end;
  if ATerm.Max < 0 then
  begin
    // A* / A{m,}: цикл с priorirty-порядком greedy/lazy.
    // EN: A* / A{m,}: loop with greedy/lazy priority order.
    LoopStart := FPike.Count;
    Split := FPike.Add(poSplit);
    BodyStart := FPike.Count;
    PikeEmitClear(ATerm.Atom);
    PikeCompileNode(ATerm.Atom, AFlags);
    Jmp := FPike.Add(poJmp);
    Jmp.X := LoopStart;
    AfterPos := FPike.Count;
    if ATerm.Greedy then
    begin
      Split.X := BodyStart;
      Split.Y := AfterPos;
    end
    else
    begin
      Split.X := AfterPos;
      Split.Y := BodyStart;
    end;
  end
  else if ATerm.Max > ATerm.Min then
  begin
    // A? / A{n,m}: последовательность независимых опциональных копий,
    // каждая при пропуске переходит к следующей, последняя — за предел.
    // EN: A? / A{n,m}: independent optional copies; skipping one goes to the
    // EN: next, the last one goes past the quantifier.
    PrevSplit := nil;
    for I := ATerm.Min + 1 to ATerm.Max do
    begin
      if PrevSplit <> nil then
      begin
        if ATerm.Greedy then
          PrevSplit.Y := FPike.Count
        else
          PrevSplit.X := FPike.Count;
      end;
      Split := FPike.Add(poSplit);
      if ATerm.Greedy then
        Split.X := FPike.Count
      else
        Split.Y := FPike.Count;
      PikeEmitClear(ATerm.Atom);
      PikeCompileNode(ATerm.Atom, AFlags);
      PrevSplit := Split;
    end;
    AfterPos := FPike.Count;
    if PrevSplit <> nil then
    begin
      if ATerm.Greedy then
        PrevSplit.Y := AfterPos
      else
        PrevSplit.X := AfterPos;
    end;
  end;
end;

procedure TJSRegExp.PikeCompileSeq(ASeq: TRegSequence; AFlags: Byte);
var
  I: Integer;
  Term: TRegTerm;
begin
  for I := 0 to ASeq.Count - 1 do
  begin
    Term := ASeq.TermAt(I);
    if Term.HasQuant then
      PikeCompileQuant(Term, AFlags)
    else
      PikeCompileNode(Term.Atom, AFlags);
  end;
end;

procedure TJSRegExp.PikeCompileAlt(AAlt: TRegAlternation; AFlags: Byte);
var
  I: Integer;
  Split, Jmp: TPikeInst;
  Jmps: TList;
begin
  Jmps := TList.Create;
  try
    for I := 0 to AAlt.Count - 1 do
    begin
      if I < AAlt.Count - 1 then
      begin
        Split := FPike.Add(poSplit);
        Split.X := FPike.Count;
        PikeCompileSeq(AAlt.SeqAt(I), AFlags);
        Jmp := FPike.Add(poJmp);
        Jmps.Add(Jmp);
        Split.Y := FPike.Count;
      end
      else
        PikeCompileSeq(AAlt.SeqAt(I), AFlags);
    end;
    for I := 0 to Jmps.Count - 1 do
      TPikeInst(Jmps.Items[I]).X := FPike.Count;
  finally
    Jmps.Free;
  end;
end;

procedure TJSRegExp.PikeCompile;
begin
  PikeCompileAlt(FAlt, Byte(CurrentFlags));
  FPike.Add(poMatch);
end;

// Сопоставление узла Pike-программы с временной установкой inline-флагов.
// EN: Match a Pike program node, temporarily applying its inline flags.
function TJSRegExp.PikeNodeMatch(ANode: TRegNode; APos: Integer; AFlags: Byte;
  out AEndPos: Integer): Boolean;
var
  OldI, OldM, OldS: Boolean;
begin
  OldI := FIgnoreCase;
  OldM := FMultiline;
  OldS := FDotAll;
  FIgnoreCase := (AFlags and 4) <> 0;
  FMultiline := (AFlags and 2) <> 0;
  FDotAll := (AFlags and 1) <> 0;
  try
    Result := TryMatchSimpleAtom(ANode, APos, AEndPos);
  finally
    FIgnoreCase := OldI;
    FMultiline := OldM;
    FDotAll := OldS;
  end;
end;

// Добавляет поток в список для одной позиции: проходит epsilon-переходы
// (Split/Jmp/Save/assertions), дедуплицирует по PC и сохраняет caps только в
// терминальных инструкциях. DFS-порядок сохраняет leftmost-first приоритет.
// EN: Add a thread for one position: resolves epsilon transitions
// EN: (Split/Jmp/Save/assertions), dedups by PC, and stores caps only at
// EN: terminal instructions. DFS order preserves leftmost-first priority.
procedure TJSRegExp.PikeAddThread(ASlots: TPikeSlotList; APC: Integer;
  const ACaps: TRegCaps; APos: Integer; APool: TPikeThreadPool;
  AStartPos: Integer);
var
  Stack: TList;
  T, Branch: TPikeThread;
  Inst: TPikeInst;
  Slot: TPikeSlot;
  EndPos: Integer;
begin
  Stack := TList.Create;
  try
    T := APool.Acquire;
    T.PC := APC;
    T.StartPos := AStartPos;
    T.Caps := ACaps;
    Stack.Add(T);
    while Stack.Count > 0 do
    begin
      T := TPikeThread(Stack.Items[Stack.Count - 1]);
      Stack.Delete(Stack.Count - 1);
      while T.PC >= 0 do
      begin
        Slot := ASlots.SlotAt(T.PC);
        if Slot.Stamp = ASlots.Gen then
          Break;
        Slot.Stamp := ASlots.Gen;
        Inst := FPike.InstAt(T.PC);
        case Inst.Op of
          poJmp:
            T.PC := Inst.X;
          poSplit:
            begin
              Branch := APool.AcquireCopy(T);
              Branch.PC := Inst.Y;
              Stack.Add(Branch);
              T.PC := Inst.X;
            end;
          poSave:
            begin
              if (Inst.Slot >= 0) and (Inst.Slot <= High(TRegCaps)) then
              begin
                T.Caps[Inst.Slot].Valid := True;
                if Inst.Y = 0 then
                  T.Caps[Inst.Slot].StartPos := APos
                else
                  T.Caps[Inst.Slot].EndPos := APos;
              end;
              T.PC := T.PC + 1;
            end;
          poNode:
            begin
              case Inst.Node.Kind of
                rnStart, rnEnd, rnWordBoundary, rnNotWordBoundary:
                  begin
                    if PikeNodeMatch(Inst.Node, APos, Inst.Flags, EndPos) then
                      T.PC := T.PC + 1
                    else
                      Break;
                  end;
              else
                begin
                  if PikeNodeMatch(Inst.Node, APos, Inst.Flags, EndPos) then
                  begin
                    Slot.Thread.PC := T.PC;
                    Slot.Thread.StartPos := T.StartPos;
                    Slot.Thread.Caps := T.Caps;
                    ASlots.AddSlot(Slot);
                  end;
                  Break;
                end;
              end;
            end;
          poClear:
            begin
              if Inst.X >= 0 then
                for EndPos := Inst.X to Inst.Y do
                  if EndPos <= High(TRegCaps) then
                  begin
                    T.Caps[EndPos].Valid := False;
                    T.Caps[EndPos].StartPos := -1;
                    T.Caps[EndPos].EndPos := -1;
                  end;
              T.PC := T.PC + 1;
            end;
          poMatch:
            begin
              Slot.Thread.PC := T.PC;
              Slot.Thread.StartPos := T.StartPos;
              Slot.Thread.Caps := T.Caps;
              ASlots.AddSlot(Slot);
              Break;
            end;
        end;
      end;
      APool.Release(T);
    end;
    while Stack.Count > 0 do
    begin
      APool.Release(TPikeThread(Stack.Items[Stack.Count - 1]));
      Stack.Delete(Stack.Count - 1);
    end;
  finally
    Stack.Free;
  end;
end;

// Один проход Pike VM от AStart. Возвращает лучший (leftmost-first) матч:
// более приоритетные потоки могут перекрыть уже найденный более поздним
// концом; потоки ниже найденного Match отбрасываются.
// EN: One Pike VM run from AStart. Returns the best (leftmost-first) match:
// EN: higher-priority threads may override an earlier match with a later end;
// EN: threads below a found Match are discarded.
function TJSRegExp.PikeSearch(AStart: Integer; ACList, ANList: TPikeSlotList;
  APool: TPikeThreadPool; AInjectStarts: Boolean; out AMatchStart,
  AEndPos: Integer; out ACaps: TRegCaps): Boolean;
var
  Tmp: TPikeSlotList;
  I, Pos, EndPos: Integer;
  Slot: TPikeSlot;
  Inst: TPikeInst;
  Caps: TRegCaps;
  Matched: Boolean;
begin
  ACList.Reset;
  ANList.Reset;
  Matched := False;
  AMatchStart := -1;
  AEndPos := -1;
  Pos := AStart;
  for I := 0 to High(TRegCaps) do
  begin
    Caps[I].Valid := False;
    Caps[I].StartPos := -1;
    Caps[I].EndPos := -1;
  end;
  if AStart <= Length(FSubject) then
    PikeAddThread(ACList, 0, Caps, AStart, APool, AStart);
  while (Pos <= Length(FSubject)) or (ACList.Order.Count > 0) do
  begin
    // Новый стартовый поток добавляется последним: более ранний старт имеет
    // приоритет. После первого матча более поздние старты уже не нужны.
    // EN: A new start thread is appended last: an earlier start has priority.
    // EN: After the first match later starts are no longer needed.
    if AInjectStarts and (not Matched) and (Pos > AStart) and
      (Pos <= Length(FSubject)) then
    begin
      for I := 0 to High(TRegCaps) do
      begin
        Caps[I].Valid := False;
        Caps[I].StartPos := -1;
        Caps[I].EndPos := -1;
      end;
      PikeAddThread(ACList, 0, Caps, Pos, APool, Pos);
    end;
    for I := 0 to ACList.Order.Count - 1 do
    begin
      Slot := TPikeSlot(ACList.Order.Items[I]);
      Inst := FPike.InstAt(Slot.Thread.PC);
      if Inst.Op = poMatch then
      begin
        ACaps := Slot.Thread.Caps;
        AMatchStart := Slot.Thread.StartPos;
        AEndPos := Pos;
        Matched := True;
        Break;
      end;
      if PikeNodeMatch(Inst.Node, Pos, Inst.Flags, EndPos) then
        PikeAddThread(ANList, Slot.Thread.PC + 1, Slot.Thread.Caps, Pos + 1,
          APool, Slot.Thread.StartPos);
    end;
    if ANList.Order.Count = 0 then
    begin
      if Matched or (not AInjectStarts) then
        Break;
      ACList.Reset;
      ANList.Reset;
      Inc(Pos);
      Continue;
    end;
    Tmp := ACList;
    ACList := ANList;
    ANList := Tmp;
    ANList.Reset;
    Inc(Pos);
  end;
  Result := Matched;
end;

function TJSRegExp.ExecPikeAt(const S: UnicodeString; AStart: Integer;
  out AMatchStart, AMatchEnd: Integer): Boolean;
var
  Pool: TPikeThreadPool;
  CList, NList: TPikeSlotList;
  StartPos, EndPos: Integer;
  Caps: TRegCaps;
begin
  FMatchSteps := 0;
  FSubject := S;
  ResetSubjectCodes;
  if AStart < 0 then
    AStart := 0;
  Pool := TPikeThreadPool.Create;
  CList := TPikeSlotList.Create(FPike.Count);
  NList := TPikeSlotList.Create(FPike.Count);
  try
    if FSticky then
    begin
      if (AStart <= Length(S)) and
        PikeSearch(AStart, CList, NList, Pool, False, StartPos, EndPos,
          Caps) then
      begin
        FCaps := Caps;
        FCaps[0].Valid := True;
        FCaps[0].StartPos := StartPos;
        FCaps[0].EndPos := EndPos;
        AMatchStart := StartPos;
        AMatchEnd := EndPos;
        Exit(True);
      end;
      ResetCaps;
      AMatchStart := -1;
      AMatchEnd := -1;
      Exit(False);
    end;
    if PikeSearch(AStart, CList, NList, Pool, True, StartPos, EndPos, Caps) then
    begin
      FCaps := Caps;
      FCaps[0].Valid := True;
      FCaps[0].StartPos := StartPos;
      FCaps[0].EndPos := EndPos;
      AMatchStart := StartPos;
      AMatchEnd := EndPos;
      Exit(True);
    end;
  finally
    CList.Free;
    NList.Free;
    Pool.Free;
  end;
  ResetCaps;
  AMatchStart := -1;
  AMatchEnd := -1;
  Result := False;
end;

// Сопоставление одного atoms без захватов/lookaround: чистый предикат,
// не меняющий состояние матчера (кроме чтения FSubject/флагов).
// EN: Match one capture-free/lookaround-free atom: pure predicate on the
// EN: current subject position and flags.
function TJSRegExp.TryMatchSimpleAtom(ANode: TRegNode; APos: Integer;
  out AEndPos: Integer): Boolean;
var
  I, J, P, Units, Units2, K, GS: Integer;
  Code, Code2: LongWord;
  OK: Boolean;
begin
  AEndPos := APos;
  case ANode.Kind of
    rnEmpty:
      Exit(True);
    rnChar:
      begin
        if SubjectAt(APos, Code, Units) and CodeCharEq(Code, ANode.Code) then
        begin
          AEndPos := APos + Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnAny:
      begin
        if SubjectAt(APos, Code, Units) and
          (FDotAll or (Code > $FFFF) or (not IsLineTerm(WideChar(Code)))) then
        begin
          AEndPos := APos + Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnClass:
      Exit(MatchClass(ANode, APos, AEndPos));
    rnProperty:
      begin
        if SubjectAt(APos, Code, Units) and PropertyMatch(ANode, Code) then
        begin
          AEndPos := APos + Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnStart:
      Exit((APos = 0) or (FMultiline and (APos > 0) and
        IsLineTerm(FSubject[APos])));
    rnEnd:
      Exit((APos = Length(FSubject)) or (FMultiline and
        (APos < Length(FSubject)) and IsLineTerm(FSubject[APos + 1])));
    rnWordBoundary, rnNotWordBoundary:
      begin
        OK := False;
        if APos > 0 then OK := IsWordChar(FSubject[APos]);
        if APos < Length(FSubject) then
          OK := OK xor IsWordChar(FSubject[APos + 1]);
        if ANode.Kind = rnNotWordBoundary then
          OK := not OK;
        Exit(OK);
      end;
    rnBackref:
      begin
        GS := ANode.GroupIndex;
        if ANode.GroupIndices <> nil then
        begin
          GS := -1;
          for K := 0 to ANode.GroupIndices.Count - 1 do
          begin
            J := ANode.GroupIndices.IndexAt(K);
            if (J >= 0) and (J <= 200) and FCaps[J].Valid then
            begin
              GS := J;
              Break;
            end;
          end;
        end;
        if (GS < 0) or (GS > 200) or (not FCaps[GS].Valid) then
          Exit(True);
        I := FCaps[GS].StartPos;
        J := FCaps[GS].EndPos - I;
        if APos + J > Length(FSubject) then
          Exit(False);
        P := APos;
        if FUnicode then
        begin
          // В u/v backreference сравнивает кодовые точки, чтобы astral-символы
          // сворачивались регистром как единый символ, а не как суррогаты.
          // EN: In u/v a backreference compares code points so astral chars
          // EN: case-fold as whole symbols rather than surrogate units.
          while I < FCaps[GS].EndPos do
          begin
            if (not SubjectAt(I, Code, Units)) or
              (I + Units > FCaps[GS].EndPos) then
              Exit(False);
            if not SubjectAt(P, Code2, Units2) then
              Exit(False);
            if not CodeCharEq(Code, Code2) then
              Exit(False);
            Inc(I, Units);
            Inc(P, Units2);
          end;
          AEndPos := P;
          Exit(True);
        end;
        while I < FCaps[GS].EndPos do
        begin
          if not CharEq(FSubject[I + 1], FSubject[P + 1]) then
            Exit(False);
          Inc(I);
          Inc(P);
        end;
        AEndPos := P;
        Exit(True);
      end;
  else
    Result := True;
  end;
end;

function TJSRegExp.TryMatchSimpleAtomBackward(ANode: TRegNode; APos: Integer;
  out AStartPos: Integer): Boolean;
var
  I, J, K, GS, Units, Units2, BestLen, BestUnits, BestStart,
    CodePoints: Integer;
  Code, Code2: LongWord;
  OK, MatchOK: Boolean;
  S: UnicodeString;
begin
  AStartPos := APos;
  case ANode.Kind of
    rnEmpty:
      Exit(True);
    rnChar:
      begin
        if SubjectBefore(APos, Code, Units) and CodeCharEq(Code, ANode.Code) then
        begin
          AStartPos := APos - Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnAny:
      begin
        if SubjectBefore(APos, Code, Units) and
          (FDotAll or (Code > $FFFF) or (not IsLineTerm(WideChar(Code)))) then
        begin
          AStartPos := APos - Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnClass:
      begin
        if ANode.Strings <> nil then
        begin
          // v-режим: выбираем самую длинную строку класса, заканчивающуюся
          // ровно на APos (обратный аналог MatchClass).
          // EN: v mode: choose the longest class string ending exactly at
          // APos (backward counterpart of MatchClass).
          BestLen := -1;
          BestUnits := 0;
          BestStart := APos;
          for I := 0 to ANode.Strings.Count - 1 do
          begin
            S := ANode.Strings.NameAt(I);
            if FIgnoreCase and FUnicodeSets then
              MatchOK := MatchFoldedStringBefore(FSubject, S, APos, Units)
            else
            begin
              Units := Length(S);
              MatchOK := (APos >= Units) and
                (Copy(FSubject, APos - Units + 1, Units) = S);
            end;
            if MatchOK then
            begin
              CodePoints := StringCodePointCount(S);
              if (CodePoints > BestLen) or
                ((CodePoints = BestLen) and (Units > BestUnits)) then
              begin
                BestLen := CodePoints;
                BestUnits := Units;
                BestStart := APos - Units;
              end;
            end;
          end;
          if BestLen >= 0 then
          begin
            if ANode.Negated then
              Exit(False);
            AStartPos := BestStart;
            Exit(True);
          end;
          if ANode.Negated then
          begin
            AStartPos := APos;
            Exit(True);
          end;
        end;
        if SubjectBefore(APos, Code, Units) and CharInClass(ANode, Code) then
        begin
          AStartPos := APos - Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnProperty:
      begin
        if SubjectBefore(APos, Code, Units) and PropertyMatch(ANode, Code) then
        begin
          AStartPos := APos - Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnStart:
      Exit((APos = 0) or (FMultiline and (APos > 0) and
        IsLineTerm(FSubject[APos])));
    rnEnd:
      Exit((APos = Length(FSubject)) or (FMultiline and
        (APos < Length(FSubject)) and IsLineTerm(FSubject[APos + 1])));
    rnWordBoundary, rnNotWordBoundary:
      begin
        OK := False;
        if APos > 0 then OK := IsWordChar(FSubject[APos]);
        if APos < Length(FSubject) then
          OK := OK xor IsWordChar(FSubject[APos + 1]);
        if ANode.Kind = rnNotWordBoundary then
          OK := not OK;
        Exit(OK);
      end;
    rnBackref:
      begin
        GS := ANode.GroupIndex;
        if ANode.GroupIndices <> nil then
        begin
          GS := -1;
          for K := 0 to ANode.GroupIndices.Count - 1 do
          begin
            J := ANode.GroupIndices.IndexAt(K);
            if (J >= 0) and (J <= 200) and FCaps[J].Valid then
            begin
              GS := J;
              Break;
            end;
          end;
        end;
        if (GS < 0) or (GS > 200) or (not FCaps[GS].Valid) then
          Exit(True);
        if FUnicode then
        begin
          I := FCaps[GS].EndPos;
          J := APos;
          while I > FCaps[GS].StartPos do
          begin
            if not SubjectBefore(I, Code, Units) or
              (I - Units < FCaps[GS].StartPos) then
              Exit(False);
            if not SubjectBefore(J, Code2, Units2) then
              Exit(False);
            if not CodeCharEq(Code, Code2) then
              Exit(False);
            Dec(I, Units);
            Dec(J, Units2);
          end;
          AStartPos := J;
          Exit(True);
        end;
        I := FCaps[GS].StartPos;
        J := FCaps[GS].EndPos - I;
        if APos - J < 0 then
          Exit(False);
        for K := 0 to J - 1 do
          if not CharEq(FSubject[I + 1 + K], FSubject[APos - J + 1 + K]) then
            Exit(False);
        AStartPos := APos - J;
        Exit(True);
      end;
  else
    Result := True;
  end;
end;

// Вложенный запуск для lookaround: собственные ContStack/ChoiceStack, общий
// UndoLog. Positive lookahead атомарен и идёт вперёд; lookbehind выполняется
// одним обратным проходом от APos, который сам находит допустимый левый старт;
// negative-форма откатывает захваты к Mark и инвертирует результат.
// EN: Nested run for lookaround: private ContStack/ChoiceStack, shared UndoLog.
// EN: Positive lookahead is atomic and forward; lookbehind is a single
// EN: backward pass from APos that finds a valid left start itself; a negative
// EN: form rolls captures back to Mark and inverts the outcome.
function TJSRegExp.ExecLookaround(ANode: TRegNode; APos: Integer;
  AUndo: TRegUndoList; out AOK: Boolean): Boolean;
var
  Mark, DummyEnd: Integer;
begin
  if FLookDepth >= REGEXP_LOOK_DEPTH_LIMIT then
    raise EJSThrow.Create('RangeError: regular expression too complex', nil, 0, 0);
  Inc(FLookDepth);
  try
    Mark := AUndo.Count;
    if ANode.Kind = rnLookahead then
      AOK := ExecProgram(ANode.Child, APos, 0, False, AUndo,
        TObject(1), DummyEnd, False)
    else
      AOK := ExecProgram(ANode.Child, APos, 0, False, AUndo,
        TObject(1), DummyEnd, True);
    if ANode.LookNegative then
    begin
      UndoRollback(AUndo, Mark);
      AOK := not AOK;
    end
    else if not AOK then
      UndoRollback(AUndo, Mark);
    Result := True;
  finally
    Dec(FLookDepth);
  end;
end;

// Итеративный дефункционализованный CPS-матчер (ALG-1m).
// Никакой рекурсии по длине subject: ContStack/ChoiceStack/UndoLog лежат
// на куче, объекты переиспользуются через пулы.
// EN: Iterative defunctionalized CPS matcher (ALG-1m). No recursion over
// EN: subject length; stacks live on the heap with recycled objects.
function TJSRegExp.ExecProgram(AAlt: TRegAlternation; AStart, AEndCheck: Integer;
  ARequireEnd: Boolean; AUndo: TRegUndoList; AMemo: TObject;
  out AEndPos: Integer; ABackward: Boolean): Boolean;
var
  Frames: TRegFrameList;
  Choices: TRegChoiceList;
  Memo: TRegMemoSet;
  MemoEnabled: Boolean;
  State: TRegStateKind;
  CurAlt: TRegAlternation;
  CurSeq: TRegSequence;
  CurTerm: TRegTerm;
  CurNode: TRegNode;
  CurIndex, CurPos, CurCount: Integer;
  F: TRegFrame;
  CP: TRegChoice;
  OldI, OldM, OldS: Boolean;
  NextPos, PrevPos: Integer;
  Accepted, OK: Boolean;
  CurFlags: Integer;
  ContTable: TRegContTable;
  BaseI, BaseM, BaseS: Boolean;
  PosList: TList;
  MatchCount, ScanPos: Integer;

  // Простой атом без захватов/lookaround/флаговых модификаторов: для него
  // можно сканировать повторы квантификатора линейно и держать одну точку
  // возврата со списком позиций.
  // EN: Simple atom without captures/lookaround/flag modifiers: its quantifier
  // repetitions can be scanned linearly with one backtrack point holding a
  // position list.
  function IsSimpleQuantAtom(ANode: TRegNode): Boolean;
  begin
    Result := (ANode <> nil) and
      (ANode.Kind in [rnChar, rnAny, rnClass, rnProperty]);
  end;

  // Канонический счётчик повторений для мемоизации: при неограниченном Max
  // состояния с Count>Min эквивалентны, при конечном Max важен точный Count.
  // EN: Canonical repetition counter for memoization: with unbounded Max all
  // EN: Count>Min states are equivalent; a finite Max needs the exact Count.
  function QuantCountKey(ATerm: TRegTerm; ACount: Integer): Integer;
  begin
    if (ATerm.Max < 0) and (ACount > ATerm.Min) then
      Result := ATerm.Min + 1
    else
      Result := ACount;
  end;

  // Направление обхода последовательности: forward 0..Count-1, backward
  // Count-1..0.
  // EN: Sequence traversal direction: forward 0..Count-1, backward
  // EN: Count-1..0.
  function NextTermIndex(AIndex: Integer): Integer;
  begin
    if ABackward then
      Result := AIndex - 1
    else
      Result := AIndex + 1;
  end;

  function SeqStartIndex(ASeq: TRegSequence): Integer;
  begin
    if ABackward then
      Result := ASeq.Count - 1
    else
      Result := 0;
  end;

  // Восстанавливает continuation из неизменяемого снимка: копирует поля
  // кадров, поэтому объекты пула могут быть переиспользованы между
  // прямым проходом и backtracking без потери состояния.
  // EN: Restores a continuation from its immutable snapshot. Frame fields are
  // EN: copied so pooled objects may be reused between the forward pass and
  // EN: backtracking without losing state.
  procedure RestoreContinuation(ACont: TRegCont);
  var
    I: Integer;
  begin
    Frames.TruncateTo(ACont.Frames.Count);
    while Frames.Count < ACont.Frames.Count do
      Frames.NewFrame;
    for I := 0 to ACont.Frames.Count - 1 do
      Frames.FrameAt(I).AssignFrom(TRegFrame(ACont.Frames.Items[I]));
  end;

  function Backtrack: Boolean;
  var
    C: TRegChoice;
  begin
    while Choices.Count > 0 do
    begin
      C := Choices.TopChoice;
      // ccSimpleQuant: пробуем следующее допустимое число повторов без
      // создания отдельного choice на каждую итерацию (иначе длинные
      // subject-ы упираются в RegExpStackLimit).
      // EN: ccSimpleQuant: try the next admissible repetition count without
      // creating a choice per iteration (otherwise long subjects hit
      // RegExpStackLimit).
      if C.Kind = ccSimpleQuant then
      begin
        if C.Lazy then
        begin
          if C.TryCount < C.Count then
          begin
            Inc(C.TryCount);
            UndoRollback(AUndo, C.UndoMark);
            RestoreContinuation(C.Cont);
            State := skSeq;
            CurSeq := C.Seq;
            CurIndex := NextTermIndex(C.Index);
            CurPos := PtrInt(C.Positions.Items[C.TryCount]);
            Exit(True);
          end;
        end
        else
        begin
          if C.TryCount > C.MinCount then
          begin
            Dec(C.TryCount);
            UndoRollback(AUndo, C.UndoMark);
            RestoreContinuation(C.Cont);
            State := skSeq;
            CurSeq := C.Seq;
            CurIndex := NextTermIndex(C.Index);
            CurPos := PtrInt(C.Positions.Items[C.TryCount]);
            Exit(True);
          end;
        end;
        C.Positions.Free;
        C.Positions := nil;
        Choices.RecycleLast;
        UndoRollback(AUndo, C.UndoMark);
        RestoreContinuation(C.Cont);
        Continue;
      end;
      if C.MemoTried then
      begin
        Choices.RecycleLast;
        if MemoEnabled then
          Memo.Add(C.Cont.Id, C.StatePtr, C.StateIndex, C.Pos, C.Flags, C.CountKey);
        UndoRollback(AUndo, C.UndoMark);
        RestoreContinuation(C.Cont);
        Continue;
      end;
      C.MemoTried := True;
      if MemoEnabled and
        Memo.Has(C.Cont.Id, C.StatePtr, C.StateIndex, C.Pos, C.Flags, C.CountKey) then
      begin
        Choices.RecycleLast;
        UndoRollback(AUndo, C.UndoMark);
        RestoreContinuation(C.Cont);
        Continue;
      end;
      UndoRollback(AUndo, C.UndoMark);
      RestoreContinuation(C.Cont);
      case C.Kind of
        ccAlt:
          begin
            State := skAlt;
            CurAlt := C.Alt;
            CurIndex := C.Index;
            CurPos := C.Pos;
            Exit(True);
          end;
        ccQuantStop:
          begin
            if C.Count >= C.Term.Min then
            begin
              State := skSeq;
              CurSeq := C.Seq;
              CurIndex := NextTermIndex(C.Index);
              CurPos := C.Pos;
              Exit(True);
            end;
            Choices.RecycleLast;
            if MemoEnabled then
              Memo.Add(C.Cont.Id, C.StatePtr, C.StateIndex, C.Pos, C.Flags, C.CountKey);
            Continue;
          end;
        ccQuantMore:
          begin
            if (C.Term.Max < 0) or (C.Count < C.Term.Max) then
            begin
              ClearCapsInNode(C.Term.Atom, AUndo);
              F := Frames.NewFrame;
              CheckFrameCount(Frames.Count + Choices.Count);
              F.Kind := rfQuant;
              F.Seq := C.Seq;
              F.Term := C.Term;
              F.Index := C.Index;
              F.PrevPos := C.Pos;
              F.Count := C.Count + 1;
              State := skAtom;
              CurNode := C.Term.Atom;
              CurPos := C.Pos;
              Exit(True);
            end;
            Choices.RecycleLast;
            if MemoEnabled then
              Memo.Add(C.Cont.Id, C.StatePtr, C.StateIndex, C.Pos, C.Flags, C.CountKey);
            Continue;
          end;
      end;
    end;
    Result := False;
  end;

begin
  AEndPos := AStart;
  BaseI := FIgnoreCase;
  BaseM := FMultiline;
  BaseS := FDotAll;
  Frames := TRegFrameList.Create;
  Choices := TRegChoiceList.Create;
  Memo := nil;
  ContTable := TRegContTable.Create;
  MemoEnabled := (AMemo = nil) and (not FHasBackref);
  if MemoEnabled then
    Memo := TRegMemoSet.Create(REGEXP_MEMO_LIMIT);
  try
    F := Frames.NewFrame;
    if ARequireEnd then F.Kind := rfLookEnd else F.Kind := rfFinal;
    F.EndCheck := AEndCheck;
    State := skAlt;
    CurAlt := AAlt;
    CurIndex := 0;
    CurPos := AStart;
    CurCount := 0;
    CurSeq := nil;
    CurTerm := nil;
    CurNode := nil;
    Accepted := False;
    while not Accepted do
    begin
      CheckStep;
      case State of
        skAlt:
          begin
            if CurIndex < CurAlt.Count then
            begin
              CurFlags := CurrentFlags;
              CP := Choices.NewChoice;
              CheckFrameCount(Frames.Count + Choices.Count);
              CP.Kind := ccAlt;
              CP.Alt := CurAlt;
              CP.Index := CurIndex + 1;
              CP.Pos := CurPos;
              CP.Cont := ContTable.Intern(Frames);
              CP.UndoMark := AUndo.Count;
              CP.StatePtr := PtrUInt(Pointer(CurAlt));
              CP.StateIndex := CurIndex;
              CP.Flags := CurFlags;
              CP.CountKey := 0;
              CurSeq := CurAlt.SeqAt(CurIndex);
              CurIndex := SeqStartIndex(CurSeq);
              State := skSeq;
            end
            else
              if not Backtrack then
                Exit(False);
          end;
        skSeq:
          begin
            if (not ABackward and (CurIndex >= CurSeq.Count)) or
              (ABackward and (CurIndex < 0)) then
              State := skCont
            else
            begin
              CurTerm := CurSeq.TermAt(CurIndex);
              if CurTerm.HasQuant then
              begin
                State := skQuant;
                CurCount := 0;
              end
              else
              begin
                F := Frames.NewFrame;
                CheckFrameCount(Frames.Count + Choices.Count);
                F.Kind := rfSeq;
                F.Seq := CurSeq;
                F.Index := NextTermIndex(CurIndex);
                State := skAtom;
                CurNode := CurTerm.Atom;
              end;
            end;
          end;
        skQuant:
          begin
            CurFlags := CurrentFlags;
            if (not ABackward) and IsSimpleQuantAtom(CurTerm.Atom) then
            begin
              PosList := TList.Create;
              try
                PosList.Add(Pointer(PtrInt(CurPos)));
                MatchCount := 0;
                ScanPos := CurPos;
                while (CurTerm.Max < 0) or (MatchCount < CurTerm.Max) do
                begin
                  CheckStep;
                  if not TryMatchSimpleAtom(CurTerm.Atom, ScanPos, NextPos) then
                    Break;
                  ScanPos := NextPos;
                  Inc(MatchCount);
                  PosList.Add(Pointer(PtrInt(ScanPos)));
                end;
                if MatchCount < CurTerm.Min then
                begin
                  if not Backtrack then
                    Exit(False);
                  Continue;
                end;
                if MatchCount > CurTerm.Min then
                begin
                  CP := Choices.NewChoice;
                  CheckFrameCount(Frames.Count + Choices.Count);
                  CP.Kind := ccSimpleQuant;
                  CP.Seq := CurSeq;
                  CP.Term := CurTerm;
                  CP.Index := CurIndex;
                  CP.Pos := CurPos;
                  CP.Count := MatchCount;
                  CP.MinCount := CurTerm.Min;
                  CP.Lazy := not CurTerm.Greedy;
                  if CP.Lazy then
                    CP.TryCount := CurTerm.Min
                  else
                    CP.TryCount := MatchCount;
                  CP.Positions := PosList;
                  PosList := nil;
                  CP.Cont := ContTable.Intern(Frames);
                  CP.UndoMark := AUndo.Count;
                  CP.StatePtr := PtrUInt(Pointer(CurTerm));
                  CP.StateIndex := -1;
                  CP.Flags := CurFlags;
                  CP.CountKey := 0;
                  CP.MemoTried := True;
                  if CP.Lazy then
                    CurPos := PtrInt(CP.Positions.Items[CurTerm.Min])
                  else
                    CurPos := PtrInt(CP.Positions.Items[MatchCount]);
                end
                else
                  CurPos := ScanPos;
                State := skSeq;
                CurIndex := NextTermIndex(CurIndex);
              finally
                PosList.Free;
              end;
            end
            else if CurTerm.Greedy then
            begin
              if (CurTerm.Max < 0) or (CurCount < CurTerm.Max) then
              begin
                CP := Choices.NewChoice;
                CheckFrameCount(Frames.Count + Choices.Count);
                CP.Kind := ccQuantStop;
                CP.Seq := CurSeq;
                CP.Term := CurTerm;
                CP.Index := CurIndex;
                CP.Pos := CurPos;
                CP.Count := CurCount;
                CP.Cont := ContTable.Intern(Frames);
                CP.UndoMark := AUndo.Count;
                CP.StatePtr := PtrUInt(Pointer(CurTerm));
                // Stop и More — разные состояния одного term; отрицательный
                // StateIndex разводит их в ключе мемоизации.
                // EN: Stop and More are distinct states of the same term; the
                // EN: negative StateIndex separates them in the memo key.
                CP.StateIndex := -1 - Ord(CP.Kind);
                CP.Flags := CurFlags;
                CP.CountKey := QuantCountKey(CurTerm, CurCount);
                ClearCapsInNode(CurTerm.Atom, AUndo);
                F := Frames.NewFrame;
                CheckFrameCount(Frames.Count + Choices.Count);
                F.Kind := rfQuant;
                F.Seq := CurSeq;
                F.Term := CurTerm;
                F.Index := CurIndex;
                F.PrevPos := CurPos;
                F.Count := CurCount + 1;
                State := skAtom;
                CurNode := CurTerm.Atom;
              end
              else if CurCount >= CurTerm.Min then
              begin
                State := skSeq;
                CurIndex := NextTermIndex(CurIndex);
              end
              else
                if not Backtrack then
                  Exit(False);
            end
            else
            begin
              if CurCount >= CurTerm.Min then
              begin
                CP := Choices.NewChoice;
                CheckFrameCount(Frames.Count + Choices.Count);
                CP.Kind := ccQuantMore;
                CP.Seq := CurSeq;
                CP.Term := CurTerm;
                CP.Index := CurIndex;
                CP.Pos := CurPos;
                CP.Count := CurCount;
                CP.Cont := ContTable.Intern(Frames);
                CP.UndoMark := AUndo.Count;
                CP.StatePtr := PtrUInt(Pointer(CurTerm));
                CP.StateIndex := -1 - Ord(CP.Kind);
                CP.Flags := CurFlags;
                CP.CountKey := QuantCountKey(CurTerm, CurCount);
                State := skSeq;
                CurIndex := NextTermIndex(CurIndex);
              end
              else if (CurTerm.Max < 0) or (CurCount < CurTerm.Max) then
              begin
                ClearCapsInNode(CurTerm.Atom, AUndo);
                F := Frames.NewFrame;
                CheckFrameCount(Frames.Count + Choices.Count);
                F.Kind := rfQuant;
                F.Seq := CurSeq;
                F.Term := CurTerm;
                F.Index := CurIndex;
                F.PrevPos := CurPos;
                F.Count := CurCount + 1;
                State := skAtom;
                CurNode := CurTerm.Atom;
              end
              else
                if not Backtrack then
                  Exit(False);
            end;
          end;
        skAtom:
          begin
            case CurNode.Kind of
              rnEmpty, rnChar, rnAny, rnClass, rnProperty,
              rnStart, rnEnd, rnWordBoundary, rnNotWordBoundary, rnBackref:
                begin
                  if ABackward then
                    OK := TryMatchSimpleAtomBackward(CurNode, CurPos, NextPos)
                  else
                    OK := TryMatchSimpleAtom(CurNode, CurPos, NextPos);
                  if OK then
                  begin
                    CurPos := NextPos;
                    State := skCont;
                  end
                  else
                    if not Backtrack then
                      Exit(False);
                end;
              rnGroup:
                begin
                  ApplyModifiers(CurNode, OldI, OldM, OldS);
                  UndoSetFlags(AUndo, OldI, OldM, OldS);
                  F := Frames.NewFrame;
                  CheckFrameCount(Frames.Count + Choices.Count);
                  F.Kind := rfFlags;
                  F.OldI := OldI;
                  F.OldM := OldM;
                  F.OldS := OldS;
                  F := Frames.NewFrame;
                  CheckFrameCount(Frames.Count + Choices.Count);
                  F.Kind := rfGroup;
                  F.GroupIndex := CurNode.GroupIndex;
                  F.StartPos := CurPos;
                  State := skAlt;
                  CurAlt := CurNode.Child;
                  CurIndex := 0;
                end;
              rnLookahead, rnLookbehind:
                begin
                  if ExecLookaround(CurNode, CurPos, AUndo, OK) and OK then
                    State := skCont
                  else
                    if not Backtrack then
                      Exit(False);
                end;
            else
              State := skCont;
            end;
          end;
        skCont:
          begin
            F := Frames.TopFrame;
            case F.Kind of
              rfFinal, rfAccept:
                begin
                  AEndPos := CurPos;
                  Accepted := True;
                end;
              rfLookEnd:
                begin
                  if CurPos = F.EndCheck then
                  begin
                    AEndPos := CurPos;
                    Accepted := True;
                  end
                  else
                    if not Backtrack then
                      Exit(False);
                end;
              rfSeq:
                begin
                  CurSeq := F.Seq;
                  CurIndex := F.Index;
                  Frames.RecycleLast;
                  State := skSeq;
                end;
              rfGroup:
                begin
                  if ABackward then
                    UndoSetCap(AUndo, F.GroupIndex, True, CurPos, F.StartPos)
                  else
                    UndoSetCap(AUndo, F.GroupIndex, True, F.StartPos, CurPos);
                  Frames.RecycleLast;
                  State := skCont;
                end;
              rfFlags:
                begin
                  FIgnoreCase := F.OldI;
                  FMultiline := F.OldM;
                  FDotAll := F.OldS;
                  Frames.RecycleLast;
                  State := skCont;
                end;
              rfQuant:
                begin
                  CurTerm := F.Term;
                  CurSeq := F.Seq;
                  CurIndex := F.Index;
                  CurCount := F.Count;
                  PrevPos := F.PrevPos;
                  Frames.RecycleLast;
                  // Zero-length атом не повторяем сверх Min (ES RepeatMatcher).
                  // EN: Zero-length atom is not repeated beyond Min (ES RepeatMatcher).
                  if (CurPos = PrevPos) and (CurCount > CurTerm.Min) then
                  begin
                    if not Backtrack then
                      Exit(False);
                  end
                  else
                    State := skQuant;
                end;
            end;
          end;
      end;
    end;
    Result := True;
  finally
    Memo.Free;
    Choices.Free;
    Frames.Free;
    ContTable.Free;
    // Неудачный проход мог оставить inline-флаги изменёнными (например,
    // группа (?i:...) до точки отказа); сбрасываем их к входным значениям.
    // EN: A failed pass may leave inline flags modified (e.g. a (?i:...)
    // EN: group before the failure point); restore the entry values.
    FIgnoreCase := BaseI;
    FMultiline := BaseM;
    FDotAll := BaseS;
  end;
end;

// Проверяет, что каждая верхнеуровневая альтернатива начинается с обычного
// `^` (без квантификатора): тогда при не-multiline совпадение возможно только
// в позиции 0, и не нужно запускать ExecProgram на каждой стартовой позиции.
// EN: Checks that every top-level alternative begins with a plain `^` (no
// EN: quantifier): in non-multiline mode only position 0 can match, so
// EN: ExecProgram need not run at every start position.
function AltStartsAtStart(AAlt: TRegAlternation): Boolean;
var
  I: Integer;
  Seq: TRegSequence;
  Term: TRegTerm;
begin
  if (AAlt = nil) or (AAlt.Count = 0) then
    Exit(False);
  for I := 0 to AAlt.Count - 1 do
  begin
    Seq := AAlt.SeqAt(I);
    if Seq.Count = 0 then
      Exit(False);
    Term := Seq.TermAt(0);
    if Term.HasQuant or (Term.Atom = nil) or (Term.Atom.Kind <> rnStart) then
      Exit(False);
  end;
  Result := True;
end;

// Поиск совпадения с AStart: для неглобального regexp перебирает стартовые
// позиции, сбрасывая захваты перед каждой попыткой. Для anchored `^` без
// multiline достаточно одной попытки в AStart.
// EN: Search for match from AStart: for non-global regexp iterates start
// EN: positions, resetting captures before each attempt. For non-multiline
// EN: anchored `^` a single attempt at AStart suffices.
function TJSRegExp.ExecAt(const S: UnicodeString; AStart: Integer;
  out AMatchStart, AMatchEnd: Integer): Boolean;
var
  StartPos, EndPos, LastPos: Integer;
  Undo: TRegUndoList;
  Seq: TRegSequence;
  T0: TRegTerm;
begin
  if FPike <> nil then
    Exit(ExecPikeAt(S, AStart, AMatchStart, AMatchEnd));
  FMatchSteps := 0;
  FSubject := S;
  ResetSubjectCodes;
  if AStart < 0 then AStart := 0;
  Undo := TRegUndoList.Create;
  try
    // Sticky-режим (ES2015 `y`) не перебирает стартовые позиции: совпадение
    // допускается только ровно с lastIndex.
    // EN: Sticky mode (ES2015 `y`) does not iterate start positions: a match is
    // EN: allowed only exactly at lastIndex.
    if FSticky then
    begin
      // В unicode-режиме старт внутри суррогатной пары относится к
      // code point, содержащему эту границу: совпадение начинается с
      // начала пары (high surrogate), а не с середины.
      // EN: In unicode mode a start inside a surrogate pair refers to the
      // code point containing that boundary: the match starts at the pair
      // start (high surrogate), not in its middle.
      if FUnicode and (AStart > 0) and (AStart < Length(S)) and
        IsHighSurrogate(S[AStart]) and IsLowSurrogate(S[AStart + 1]) then
        Dec(AStart);
      if AStart <= Length(S) then
      begin
        ResetCaps;
        Undo.TruncateTo(0);
        if ExecProgram(FAlt, AStart, 0, False, Undo, nil, EndPos, False) then
        begin
          AMatchStart := AStart;
          AMatchEnd := EndPos;
          FCaps[0].Valid := True;
          FCaps[0].StartPos := AStart;
          FCaps[0].EndPos := EndPos;
          Exit(True);
        end;
      end;
      ResetCaps;
      AMatchStart := -1;
      AMatchEnd := -1;
      Exit(False);
    end;
    if FUnicode then
      while (AStart > 0) and (AStart < Length(S)) and
        IsHighSurrogate(S[AStart]) and IsLowSurrogate(S[AStart + 1]) do
        Dec(AStart);
    if (not FMultiline) and AltStartsAtStart(FAlt) then
      LastPos := AStart
    else
      LastPos := Length(S);
    // Быстрый путь для одиночного простого атома без квантификатора:
    // Avoid allocating ExecProgram state at every start position (O(n^2)
    // on large Unicode subjects).
    if (FAlt <> nil) and (FAlt.Count = 1) then
    begin
      Seq := FAlt.SeqAt(0);
      if (Seq <> nil) and (Seq.Count = 1) then
      begin
        T0 := Seq.TermAt(0);
        if (not T0.HasQuant) and (T0.Atom <> nil) and
          (T0.Atom.Kind in [rnChar, rnAny, rnClass, rnProperty]) then
        begin
          StartPos := AStart;
          while StartPos <= LastPos do
          begin
            if TryMatchSimpleAtom(T0.Atom, StartPos, EndPos) then
            begin
              AMatchStart := StartPos;
              AMatchEnd := EndPos;
              FCaps[0].Valid := True;
              FCaps[0].StartPos := StartPos;
              FCaps[0].EndPos := EndPos;
              Exit(True);
            end;
            if FUnicode and (StartPos + 1 < Length(S)) and
              IsHighSurrogate(S[StartPos + 1]) and
              IsLowSurrogate(S[StartPos + 2]) then
              Inc(StartPos, 2)
            else
              Inc(StartPos);
          end;
          ResetCaps;
          AMatchStart := -1;
          AMatchEnd := -1;
          Exit(False);
        end;
      end;
    end;
    StartPos := AStart;
    while StartPos <= LastPos do
    begin
      ResetCaps;
      Undo.TruncateTo(0);
      if ExecProgram(FAlt, StartPos, 0, False, Undo, nil, EndPos, False) then
      begin
        AMatchStart := StartPos;
        AMatchEnd := EndPos;
        FCaps[0].Valid := True;
        FCaps[0].StartPos := StartPos;
        FCaps[0].EndPos := EndPos;
        Exit(True);
      end;
      if FUnicode and (StartPos + 1 < Length(S)) and
        IsHighSurrogate(S[StartPos + 1]) and
        IsLowSurrogate(S[StartPos + 2]) then
        Inc(StartPos, 2)
      else
        Inc(StartPos);
    end;
  finally
    Undo.Free;
  end;
  ResetCaps;
  AMatchStart := -1;
  AMatchEnd := -1;
  Result := False;
end;

function TJSRegExp.GroupStart(AGroup: Integer): Integer;
begin
  if FCaps[AGroup].Valid then Result := FCaps[AGroup].StartPos else Result := -1;
end;

function TJSRegExp.GroupEnd(AGroup: Integer): Integer;
begin
  if FCaps[AGroup].Valid then Result := FCaps[AGroup].EndPos else Result := -1;
end;

// CreateDataProperty для элемента массива результата RegExp: не вызывает
// Array.prototype setter-ы и не materialize-ит meta TJSRegExpResult раньше
// времени.
// EN: CreateDataProperty for a RegExp result array element: bypasses
// Array.prototype setters and does not materialize TJSRegExpResult meta early.
procedure SetRegExpArrayElement(AHeap: TJSHeap; AArray: TJSArray; AIndex: Int64;
  const AValue: TJSValue);
begin
  if not AArray.DefineDataPropertyNoMaterialize(
    UnicodeString(IntToStr(AIndex)), AValue, True, True, True) then
    raise EJSThrow.Create('TypeError: cannot create array element', nil, 0, 0);
  if AIndex >= AArray.LengthValue then
    AArray.SetLengthValue(AHeap.NewNumber(AIndex + 1));
end;

// Обновляет legacy-статики RegExp (lastMatch/leftContext/rightContext/input,
// lastParen и $1..$9) на конструкторе текущего realm после успешного
// совпадения; алиасы $&, $`, $', $_ и $+ — accessor-ы к этим свойствам.
// EN: Updates the legacy RegExp statics (lastMatch/leftContext/rightContext/
// input, lastParen and $1..$9) on the current realm's constructor after a
// successful match; aliases $&, $`, $', $_ and $+ are accessors to them.
procedure UpdateRegExpLastMatch(AHeap: TJSHeap; ARegExp: TJSRegExp;
  const S: UnicodeString; AStart, AEnd: Integer);
var
  I, GS, GE, LastParenIdx: Integer;
  R: TJSRealm;
begin
  if (AHeap = nil) or (AHeap.CurrentRealm = nil) then
    Exit;
  R := AHeap.CurrentRealm;
  R.LegacyInput := AHeap.NewString(S);
  R.LegacyLastMatch := AHeap.NewString(Copy(S, AStart + 1, AEnd - AStart));
  R.LegacyLeftContext := AHeap.NewString(Copy(S, 1, AStart));
  R.LegacyRightContext := AHeap.NewString(Copy(S, AEnd + 1, Length(S) - AEnd));
  for I := 1 to 9 do
    R.LegacyParens[I] := AHeap.Undefined;
  LastParenIdx := 0;
  R.LegacyLastParen := AHeap.Undefined;
  if ARegExp <> nil then
  begin
    for I := 1 to ARegExp.GroupCount do
    begin
      GS := ARegExp.GroupStart(I);
      GE := ARegExp.GroupEnd(I);
      if GS >= 0 then
      begin
        if I <= 9 then
          R.LegacyParens[I] := AHeap.NewString(Copy(S, GS + 1, GE - GS));
        LastParenIdx := I;
      end;
    end;
    if LastParenIdx > 0 then
    begin
      GS := ARegExp.GroupStart(LastParenIdx);
      GE := ARegExp.GroupEnd(LastParenIdx);
      R.LegacyLastParen := AHeap.NewString(Copy(S, GS + 1, GE - GS));
    end;
  end;
end;

function RegExpExecArray(AHeap: TJSHeap; ARegExp: TJSRegExp;
  const S: UnicodeString; out AMatchStart, AMatchEnd: Integer): TJSArray;
var
  I, J, GS, GE, MatchedIdx: Integer;
  LI: Double;
  Global, Sticky: Boolean;
  Arr: TJSArray;
  GroupsObj, IndicesGroups: TJSObject;
  IndicesArr, Pair: TJSArray;
  Key: UnicodeString;
begin
  Arr := nil;
  I := 0;
  // RegExpBuiltinExec (22.2.7.2): Get(lastIndex)/ToLength выполняются
  // всегда, до чтения current flags (valueOf может перекомпилировать regexp).
  // EN: RegExpBuiltinExec (22.2.7.2): Get(lastIndex)/ToLength are always
  // performed before reading the current flags (valueOf may recompile regexp).
  LI := ARegExp.Get('lastIndex').ToNumber;
  if (LI <> LI) or (LI <= 0) then
    LI := 0
  else if LI >= 9007199254740991.0 then
    LI := 9007199254740991.0
  else
    LI := Int(LI);
  Global := ARegExp.Global;
  Sticky := ARegExp.Sticky;
  if Global or Sticky then
  begin
    if LI > Length(S) then
    begin
      // lastIndex > length: для global/sticky Set(lastIndex, 0, true).
      // EN: lastIndex > length: for global/sticky Set(lastIndex, 0, true).
      ARegExp.Put('lastIndex', AHeap.NewNumber(0), True);
      ARegExp.LastIndex := 0;
      Exit(nil);
    end;
    I := Trunc(LI);
  end;
  if not ARegExp.ExecAt(S, I, AMatchStart, AMatchEnd) then
  begin
    if Global or Sticky then
    begin
      // RegExpBuiltinExec использует Set(..., true): запись в non-writable
      // lastIndex обязана бросать TypeError (включая sticky-failure).
      // EN: RegExpBuiltinExec uses Set(..., true): writing a non-writable
      // lastIndex must throw TypeError (including sticky failure).
      ARegExp.Put('lastIndex', AHeap.NewNumber(0), True);
      ARegExp.LastIndex := 0;
    end;
    Exit(nil);
  end;
  if Global or Sticky then
  begin
    ARegExp.Put('lastIndex', AHeap.NewNumber(AMatchEnd), True);
    ARegExp.LastIndex := AMatchEnd;
  end;
  UpdateRegExpLastMatch(AHeap, ARegExp, S, AMatchStart, AMatchEnd);
  Arr := TJSRegExpResult.Create(AHeap, AHeap.ArrayPrototype, AMatchStart, S,
    nil);
  // Результат создаётся напрямую, минуя NewArray: регистрируем его в heap,
  // иначе объект и его property map не освобождаются при Destroy/GC.
  // EN: The result is created directly, bypassing NewArray: register it in
  // the heap; otherwise the object and its property map leak at Destroy/GC.
  AHeap.Register(Arr);
  for I := 0 to ARegExp.GroupCount do
  begin
    GS := ARegExp.GroupStart(I);
    GE := ARegExp.GroupEnd(I);
    if GS < 0 then
      SetRegExpArrayElement(AHeap, Arr, I, AHeap.Undefined)
    else
      SetRegExpArrayElement(AHeap, Arr, I,
        AHeap.NewString(Copy(S, GS + 1, GE - GS)));
  end;
  // ES2018 named groups: groups — null-prototype объект; без именованных
  // групп значение undefined, но свойство присутствует.
  // EN: ES2018 named groups: groups is a null-prototype object; without named
  // groups the value is undefined but the property is present.
  if ARegExp.HasNamedGroups then
  begin
    GroupsObj := AHeap.NewObject(nil);
    // Имена перечисляются в порядке первого появления в шаблоне; при
    // дублирующихся именах значение берётся у сматчившейся группы.
    // EN: Names are enumerated in source first-occurrence order; with
    // duplicate names the value comes from the matched group.
    for I := 1 to ARegExp.GroupCount do
    begin
      Key := ARegExp.GroupNameRaw(I);
      if Key = '' then
        Continue;
      if GroupsObj.GetOwnProperty(Key) <> nil then
        Continue;
      MatchedIdx := 0;
      for J := 1 to ARegExp.GroupCount do
        if (ARegExp.GroupNameRaw(J) = Key) and (ARegExp.GroupStart(J) >= 0) then
        begin
          MatchedIdx := J;
          Break;
        end;
      if MatchedIdx = 0 then
        GroupsObj.DefineDataProperty(Key, AHeap.Undefined, True, True, True)
      else
      begin
        GS := ARegExp.GroupStart(MatchedIdx);
        GE := ARegExp.GroupEnd(MatchedIdx);
        GroupsObj.DefineDataProperty(Key, AHeap.NewString(Copy(S, GS + 1,
          GE - GS)), True, True, True);
      end;
    end;
    TJSRegExpResult(Arr).FMatchGroups := GroupsObj;
  end;
  // ES2022 d flag: indices с [start,end] для каждого capture и groups.
  // EN: ES2022 d flag: indices with [start,end] per capture and groups.
  if ARegExp.HasIndices then
  begin
    TJSRegExpResult(Arr).MaterializeMeta;
    IndicesArr := AHeap.NewArray(AHeap.ArrayPrototype);
    IndicesGroups := AHeap.NewObject(nil);
    for I := 0 to ARegExp.GroupCount do
    begin
      GS := ARegExp.GroupStart(I);
      GE := ARegExp.GroupEnd(I);
      if GS < 0 then
        SetRegExpArrayElement(AHeap, IndicesArr, I, AHeap.Undefined)
      else
      begin
        Pair := AHeap.NewArray(AHeap.ArrayPrototype);
        SetRegExpArrayElement(AHeap, Pair, 0, AHeap.NewNumber(GS));
        SetRegExpArrayElement(AHeap, Pair, 1, AHeap.NewNumber(GE));
        SetRegExpArrayElement(AHeap, IndicesArr, I, Pair);
      end;
    end;
    if ARegExp.HasNamedGroups then
    begin
      for I := 1 to ARegExp.GroupCount do
      begin
        Key := ARegExp.GroupNameRaw(I);
        if Key = '' then
          Continue;
        if IndicesGroups.GetOwnProperty(Key) <> nil then
          Continue;
        MatchedIdx := 0;
        for J := 1 to ARegExp.GroupCount do
          if (ARegExp.GroupNameRaw(J) = Key) and
            (ARegExp.GroupStart(J) >= 0) then
          begin
            MatchedIdx := J;
            Break;
          end;
        if MatchedIdx = 0 then
          IndicesGroups.DefineDataProperty(Key, AHeap.Undefined, True, True, True)
        else
        begin
          Pair := TJSArray(IndicesArr.Get(IntToStr(MatchedIdx)).AsObject);
          IndicesGroups.DefineDataProperty(Key, Pair, True, True, True);
        end;
      end;
      IndicesArr.DefineDataProperty('groups', IndicesGroups, True, True, True);
    end
    else
      IndicesArr.DefineDataProperty('groups', AHeap.Undefined, True, True, True);
    TJSArray(Arr).DefineDataPropertyNoMaterialize('indices', IndicesArr,
      True, True, True);
  end;
  Result := Arr;
end;

// Итератор matchAll: при каждом next() вызывает RegExpExec (учитывая
// переопределённый exec), обновляет lastIndex при пустом совпадении и
// завершается после первого совпадения, если global=false.
// EN: matchAll iterator: each next() calls RegExpExec (honoring an overridden
// exec), advances lastIndex after an empty match, and stops after the first
// match when global=false.
type
  TJSRegExpStringIterator = class(TJSObject)
  public
    RegExp: TJSValue;
    S: UnicodeString;
    Global, FullUnicode, Done: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      const ARegExp: TJSValue; const AString: UnicodeString;
      AGlobal, AFullUnicode: Boolean);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

constructor TJSRegExpStringIterator.Create(AHeap: TJSHeap;
  APrototype: TJSObject; const ARegExp: TJSValue;
  const AString: UnicodeString; AGlobal, AFullUnicode: Boolean);
begin
  inherited Create(AHeap, APrototype, 'RegExp String Iterator');
  RegExp := ARegExp;
  S := AString;
  Global := AGlobal;
  FullUnicode := AFullUnicode;
  Done := False;
end;

procedure TJSRegExpStringIterator.TraceChildren(AHeap: TJSHeap);
begin
  inherited TraceChildren(AHeap);
  if RegExp <> nil then
    AHeap.MarkValue(RegExp);
end;

function TRegExpSupport.RegExpStringIteratorNext(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Iter: TJSRegExpStringIterator;
  Match, MatchStrVal: TJSValue;
  MatchStr: UnicodeString;
  Obj: TJSObject;
  NextIndex: Double;
begin
  if not (AThis is TJSRegExpStringIterator) then
    raise EJSThrow.Create('TypeError: matchAll next on incompatible receiver',
      nil, 0, 0);
  Iter := TJSRegExpStringIterator(AThis);
  Obj := Iter.Heap.NewObject(Iter.Heap.ObjectPrototype);
  if Iter.Done then
  begin
    Obj.DefineDataProperty('value', Iter.Heap.Undefined, True, True, True);
    Obj.DefineDataProperty('done', Iter.Heap.TrueValue, True, True, True);
    Exit(Obj);
  end;
  Match := RegExpExecValue(Iter.RegExp, Iter.S);
  if Match.IsNull then
  begin
    Iter.Done := True;
    Obj.DefineDataProperty('value', Iter.Heap.Undefined, True, True, True);
    Obj.DefineDataProperty('done', Iter.Heap.TrueValue, True, True, True);
    Exit(Obj);
  end;
  if not Iter.Global then
  begin
    Iter.Done := True;
    Obj.DefineDataProperty('value', Match, True, True, True);
    Obj.DefineDataProperty('done', Iter.Heap.FalseValue, True, True, True);
    Exit(Obj);
  end;
  MatchStrVal := TJSObject(Match).Get('0');
  MatchStr := ToStringValue(MatchStrVal);
  if MatchStr = '' then
  begin
    NextIndex := AdvanceStringIndex(Iter.S,
      GetLastIndexLength(Iter.RegExp), Iter.FullUnicode);
    SetLastIndexNumber(Iter.RegExp, NextIndex);
  end;
  Obj.DefineDataProperty('value', Match, True, True, True);
  Obj.DefineDataProperty('done', Iter.Heap.FalseValue, True, True, True);
  Result := Obj;
end;

function TRegExpSupport.RegExpStringIteratorSelf(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

function CreateRegExpStringIterator(AHeap: TJSHeap; const ARegExp: TJSValue;
  const S: UnicodeString; AGlobal, AFullUnicode: Boolean): TJSValue;
var
  Iter: TJSRegExpStringIterator;
begin
  Iter := TJSRegExpStringIterator.Create(AHeap,
    AHeap.RegExpStringIteratorPrototype, ARegExp, S, AGlobal, AFullUnicode);
  AHeap.Register(Iter);
  Result := Iter;
end;

function CreateRegExp(AHeap: TJSHeap; const APattern, AFlags: UnicodeString): TJSRegExp;
begin
  Result := TJSRegExp.Create(AHeap, AHeap.RegExpPrototype, APattern, AFlags);
end;

constructor TRegExpSupport.Create(AHeap: TJSHeap; AGlobal: TJSObject);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
  FRegExpCtor := nil;
end;

procedure TRegExpSupport.DefineSymbolMethod(AObject: TJSObject;
  const AName: TJSValue; const ANameText: UnicodeString;
  ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
begin
  AObject.DefineDataProperty(AName.StringValue,
    FHeap.NewNativeFunction(ANameText, ALength, ACallback, AUserData), True,
    False, True);
end;

procedure TRegExpSupport.DefineMethod(AObject: TJSObject;
  const AName: AnsiString; ACallback: TJSFunctionCallback; ALength: Integer);
begin
  AObject.DefineDataProperty(UnicodeString(AName),
    FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback, nil),
    True, False, True);
end;

// Getter-ы RegExp.prototype.source/global/ignoreCase/multiline: свойства
// прототипа — accessor-ы, а у экземпляров есть собственные data-свойства.
// EN: Getters for RegExp.prototype.source/global/ignoreCase/multiline: prototype properties are
// EN: accessors, while instances have own data properties.
function TRegExpSupport.ProtoSource(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp.prototype.source on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewString(EscapeRegExpPattern(TJSRegExp(AThis).Source))
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.NewString('(?:)')
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.source on incompatible receiver', nil, 0, 0);
end;

function TRegExpSupport.ProtoGlobal(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp.prototype.global on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).Global)
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.Undefined
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.global on incompatible receiver', nil, 0, 0);
end;

function TRegExpSupport.ProtoIgnoreCase(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.ignoreCase on non-object', nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).IgnoreCase)
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.Undefined
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.ignoreCase on incompatible receiver', nil, 0,
      0);
end;

function TRegExpSupport.ProtoMultiline(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.multiline on non-object', nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).Multiline)
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.Undefined
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.multiline on incompatible receiver', nil, 0,
      0);
end;

function TRegExpSupport.ProtoSticky(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  // RegExp.prototype без [[OriginalFlags]] даёт undefined, прочие
  // не-RegExp объекты — TypeError.
  // EN: RegExp.prototype without [[OriginalFlags]] yields undefined; other
  // EN: non-RegExp objects throw TypeError.
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).Sticky)
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.Undefined
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.sticky on incompatible receiver', nil, 0, 0);
end;

// RegExp.prototype.flags: строка флагов в каноническом порядке gimsuy.
// EN: RegExp.prototype.flags: flag string in canonical gimsuy order.
function TRegExpSupport.ProtoDotAll(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp.prototype.dotAll on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).DotAll)
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.Undefined
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.dotAll on incompatible receiver', nil, 0, 0);
end;

function TRegExpSupport.ProtoHasIndices(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp.prototype.hasIndices on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).HasIndices)
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.Undefined
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.hasIndices on incompatible receiver', nil, 0,
      0);
end;

function TRegExpSupport.ProtoUnicode(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp.prototype.unicode on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    // v-режим выставляет внутренний FUnicode, но свойство unicode должно
    // быть false: флаг 'u' и 'v' взаимоисключающие.
    // EN: v mode sets internal FUnicode, but the unicode property must be
    // false: flags 'u' and 'v' are mutually exclusive.
    Result := FHeap.NewBoolean(TJSRegExp(AThis).Unicode and
      (not TJSRegExp(AThis).UnicodeSets))
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.Undefined
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.unicode on incompatible receiver', nil, 0,
      0);
end;

function TRegExpSupport.ProtoUnicodeSets(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  // RegExpHasFlag: RegExp.prototype без [[OriginalFlags]] даёт undefined,
  // прочие объекты без внутреннего слота — TypeError.
  // EN: RegExpHasFlag: RegExp.prototype without [[OriginalFlags]] yields
  // undefined; other objects without the internal slot throw TypeError.
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp.prototype.unicodeSets on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).UnicodeSets)
  else if (FHeap.RegExpPrototype <> nil) and
    (AThis = FHeap.RegExpPrototype) then
    Result := FHeap.Undefined
  else
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.unicodeSets on incompatible receiver', nil,
      0, 0);
end;

function TRegExpSupport.ProtoFlags(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  O: TJSObject;
  S: UnicodeString;

  function FlagOn(const AName: UnicodeString): Boolean;
  begin
    Result := O.Get(AName).ToBoolean;
  end;

begin
  if not AThis.IsObject then
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.flags on non-object', nil, 0, 0);
  O := TJSObject(AThis);
  // Спецификация читает свойства через Get (учитывая getter-ы/переопределения)
  // и приводит их ToBoolean, а не внутренние флаги.
  // EN: The spec reads properties via Get (honoring getters/overrides) and
  // EN: applies ToBoolean instead of using internal flags.
  S := '';
  if FlagOn('hasIndices') then S := S + 'd';
  if FlagOn('global') then S := S + 'g';
  if FlagOn('ignoreCase') then S := S + 'i';
  if FlagOn('multiline') then S := S + 'm';
  if FlagOn('dotAll') then S := S + 's';
  if FlagOn('unicode') then S := S + 'u';
  if FlagOn('unicodeSets') then S := S + 'v';
  if FlagOn('sticky') then S := S + 'y';
  Result := FHeap.NewString(S);
end;

procedure TRegExpSupport.DefineAccessor(AObject: TJSObject;
  const AName: AnsiString; AGetter: TJSFunctionCallback);
var
  Getter: TJSFunction;
begin
  Getter := FHeap.NewNativeFunction('get ' + UnicodeString(AName), 0,
    AGetter, nil);
  AObject.DefineAccessorProperty(UnicodeString(AName), Getter, nil,
    False, True);
end;

function TRegExpSupport.SpeciesGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := AThis;
end;

// Getter legacy-алиаса RegExp.$&/$`/$'/$_/$+ : читает актуальное
// data-свойство конструктора (lastMatch/leftContext/rightContext/input/
// lastParen), чтобы алиас всегда был синхронизирован после exec.
// EN: Legacy alias RegExp.$&/$`/$'/$_/$+ getter: reads the constructor's
// current data property (lastMatch/leftContext/rightContext/input/lastParen)
// so the alias stays in sync after exec.
procedure TRegExpSupport.RequireLegacyReceiver(const AThis: TJSValue);
begin
  if (AThis = nil) or (not AThis.IsObject) or
    (FHeap.CurrentRealm = nil) or
    (FHeap.CurrentRealm.RegExpCtor = nil) or
    (TJSObject(AThis) <> TJSObject(FHeap.CurrentRealm.RegExpCtor)) then
    raise EJSThrow.Create('TypeError: incompatible RegExp legacy receiver', nil,
      0, 0);
end;

function TRegExpSupport.LegacyValue(const AThis: TJSValue;
  ACode: Integer): TJSValue;
var
  R: TJSRealm;
begin
  RequireLegacyReceiver(AThis);
  R := FHeap.CurrentRealm;
  case ACode of
    1: Result := R.LegacyLastMatch;
    2: Result := R.LegacyLeftContext;
    3: Result := R.LegacyRightContext;
    4: Result := R.LegacyInput;
    5: Result := R.LegacyLastParen;
    6: Result := R.LegacyParens[1];
    7: Result := R.LegacyParens[2];
    8: Result := R.LegacyParens[3];
    9: Result := R.LegacyParens[4];
    10: Result := R.LegacyParens[5];
    11: Result := R.LegacyParens[6];
    12: Result := R.LegacyParens[7];
    13: Result := R.LegacyParens[8];
    14: Result := R.LegacyParens[9];
  else
    Result := FHeap.Undefined;
  end;
end;

function TRegExpSupport.LegacyAliasGetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Result := LegacyValue(AThis, PtrInt(AUserData));
end;

function TRegExpSupport.LegacyInputSetter(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  V: TJSValue;
begin
  RequireLegacyReceiver(AThis);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    V := AArgs.ValueAt(0)
  else
    V := FHeap.Undefined;
  if V is TJSObject then V := V.ToPrimitive(jvkString);
  if V.IsSymbol then
    raise EJSThrow.Create('TypeError: cannot convert Symbol to string', nil, 0, 0);
  FHeap.CurrentRealm.LegacyInput := FHeap.NewString(V.ToString);
  Result := FHeap.Undefined;
end;

procedure TRegExpSupport.Setup;
var
  Proto, Ctor: TJSObject;
  Fn: TJSFunction;
  I: Integer;
begin
  if FHeap.IteratorPrototype <> nil then
    FHeap.RegExpStringIteratorPrototype := FHeap.NewObject(FHeap.IteratorPrototype)
  else
    FHeap.RegExpStringIteratorPrototype := FHeap.NewObject(FHeap.ObjectPrototype);
  FHeap.RegExpStringIteratorPrototype.DefineDataProperty(
    FHeap.SymbolToStringTag.StringValue,
    FHeap.NewString('RegExp String Iterator'), False, False, True);
  FHeap.RegExpStringIteratorPrototype.DefineDataProperty('next',
    FHeap.NewNativeFunction('next', 0, @RegExpStringIteratorNext, nil),
    True, False, True);
  FHeap.RegExpStringIteratorPrototype.DefineDataProperty(
    FHeap.SymbolIterator.StringValue,
    FHeap.NewNativeFunction('[Symbol.iterator]', 0,
      @RegExpStringIteratorSelf, nil), True, False, True);
  Proto := FHeap.NewObject(FHeap.ObjectPrototype);
  FHeap.RegExpPrototype := Proto;
  DefineMethod(Proto, 'exec', @ExecCallback, 1);
  DefineMethod(Proto, 'test', @TestCallback, 1);
  DefineMethod(Proto, 'toString', @ToStringCallback, 0);
  DefineMethod(Proto, 'compile', @CompileCallback, 2);
  DefineAccessor(Proto, 'source', @ProtoSource);
  DefineAccessor(Proto, 'global', @ProtoGlobal);
  DefineAccessor(Proto, 'ignoreCase', @ProtoIgnoreCase);
  DefineAccessor(Proto, 'multiline', @ProtoMultiline);
  DefineAccessor(Proto, 'sticky', @ProtoSticky);
  DefineAccessor(Proto, 'dotAll', @ProtoDotAll);
  DefineAccessor(Proto, 'hasIndices', @ProtoHasIndices);
  DefineAccessor(Proto, 'unicode', @ProtoUnicode);
  DefineAccessor(Proto, 'unicodeSets', @ProtoUnicodeSets);
  DefineAccessor(Proto, 'flags', @ProtoFlags);
  DefineSymbolMethod(Proto, FHeap.SymbolMatch, '[Symbol.match]',
    @SymbolMatchCallback, 1, nil);
  DefineSymbolMethod(Proto, FHeap.SymbolReplace, '[Symbol.replace]',
    @SymbolReplaceCallback, 2, nil);
  DefineSymbolMethod(Proto, FHeap.SymbolSearch, '[Symbol.search]',
    @SymbolSearchCallback, 1, nil);
  DefineSymbolMethod(Proto, FHeap.SymbolSplit, '[Symbol.split]',
    @SymbolSplitCallback, 2, nil);
  DefineSymbolMethod(Proto, FHeap.SymbolMatchAll, '[Symbol.matchAll]',
    @SymbolMatchAllCallback, 1, nil);
  Fn := FHeap.NewNativeFunction('RegExp', 2, @RegExpConstructor, nil);
  Fn.IsConstructor := True;
  // RegExpConstructor сам читает source/flags до Get(newTarget.prototype),
  // поэтому VM не должен предварительно читать prototype у newTarget.
  // EN: RegExpConstructor reads source/flags before Get(newTarget.prototype),
  // so the VM must not pre-read newTarget.prototype.
  Fn.DeferPrototypeLookup := True;
  FRegExpCtor := Fn;
  FHeap.CurrentRealm.RegExpCtor := Fn;
  Fn.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue,
    FHeap.NewNativeFunction('get [Symbol.species]', 0,
      @SpeciesGetter, nil), nil, False, True);
  Fn.DefineDataProperty('prototype', Proto, False, False, False);
  Proto.DefineDataProperty('constructor', Fn, True, False, True);
  Fn.DefineDataProperty('escape',
    FHeap.NewNativeFunction('escape', 1, @EscapeCallback, nil),
    True, False, True);
  // Legacy-статики RegExp: accessor-свойства на конструкторе; состояние
  // хранится в realm и обновляется в RegExpExecArray. Getter проверяет
  // точный receiver (%RegExp% этого realm); input/$_ имеет setter.
  // EN: Legacy RegExp statics: accessor properties on the constructor; state
  // lives in the realm and is updated in RegExpExecArray. Getters validate the
  // exact receiver (%RegExp% of this realm); input/$_ has a setter.
  FHeap.CurrentRealm.LegacyInput := FHeap.NewString('');
  FHeap.CurrentRealm.LegacyLastMatch := FHeap.NewString('');
  FHeap.CurrentRealm.LegacyLeftContext := FHeap.NewString('');
  FHeap.CurrentRealm.LegacyRightContext := FHeap.NewString('');
  FHeap.CurrentRealm.LegacyLastParen := FHeap.Undefined;
  for I := 1 to 9 do
    FHeap.CurrentRealm.LegacyParens[I] := FHeap.Undefined;
  Fn.DefineAccessorProperty('input',
    FHeap.NewNativeFunction('get input', 0, @LegacyAliasGetter,
      Pointer(PtrInt(4))),
    FHeap.NewNativeFunction('set input', 1, @LegacyInputSetter, nil),
    False, True);
  Fn.DefineAccessorProperty('lastMatch',
    FHeap.NewNativeFunction('get lastMatch', 0, @LegacyAliasGetter,
      Pointer(PtrInt(1))), nil, False, True);
  Fn.DefineAccessorProperty('leftContext',
    FHeap.NewNativeFunction('get leftContext', 0, @LegacyAliasGetter,
      Pointer(PtrInt(2))), nil, False, True);
  Fn.DefineAccessorProperty('rightContext',
    FHeap.NewNativeFunction('get rightContext', 0, @LegacyAliasGetter,
      Pointer(PtrInt(3))), nil, False, True);
  Fn.DefineAccessorProperty('lastParen',
    FHeap.NewNativeFunction('get lastParen', 0, @LegacyAliasGetter,
      Pointer(PtrInt(5))), nil, False, True);
  for I := 1 to 9 do
    Fn.DefineAccessorProperty(UnicodeString('$' + IntToStr(I)),
      FHeap.NewNativeFunction('$', 0, @LegacyAliasGetter,
        Pointer(PtrInt(5 + I))), nil, False, True);
  Fn.DefineAccessorProperty('$&',
    FHeap.NewNativeFunction('$', 0, @LegacyAliasGetter, Pointer(PtrInt(1))),
    nil, False, True);
  Fn.DefineAccessorProperty('$`',
    FHeap.NewNativeFunction('$', 0, @LegacyAliasGetter, Pointer(PtrInt(2))),
    nil, False, True);
  Fn.DefineAccessorProperty('$''',
    FHeap.NewNativeFunction('$', 0, @LegacyAliasGetter, Pointer(PtrInt(3))),
    nil, False, True);
  Fn.DefineAccessorProperty('$_',
    FHeap.NewNativeFunction('$', 0, @LegacyAliasGetter, Pointer(PtrInt(4))),
    FHeap.NewNativeFunction('$', 1, @LegacyInputSetter, nil), False, True);
  Fn.DefineAccessorProperty('$+',
    FHeap.NewNativeFunction('$', 0, @LegacyAliasGetter, Pointer(PtrInt(5))),
    nil, False, True);
  FGlobal.DefineDataProperty('RegExp', Fn, True, False, True);
end;

function TRegExpSupport.RegExpConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  PatternVal, FlagsVal, PatternSourceVal, PatternCtorVal, ProtoVal: TJSValue;
  PatternIsRegExp, FlagsUndefined: Boolean;
  Pat, Flags: UnicodeString;
  R: TJSRegExp;
  Proto: TJSObject;
  NewTargetFn: TJSFunction;
begin
  if (AArgs <> nil) and (AArgs.Count > 0) then
    PatternVal := AArgs.ValueAt(0)
  else
    PatternVal := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 1) then
    FlagsVal := AArgs.ValueAt(1)
  else
    FlagsVal := FHeap.Undefined;
  FlagsUndefined := FlagsVal.IsUndefined;
  PatternIsRegExp := IsRegExpValue(PatternVal);
  Proto := FHeap.RegExpPrototype;
  if FHeap.NativeConstructing and (FHeap.NativeNewTarget is TJSFunction) then
    NewTargetFn := TJSFunction(FHeap.NativeNewTarget)
  else
    NewTargetFn := FRegExpCtor;
  // Вызов как функции: RegExp(re) возвращает re, только если re — regexp
  // (по IsRegExp) и re.constructor === активная функция RegExp.
  // EN: Called as a function: RegExp(re) returns re only when re is a regexp
  // (by IsRegExp) and re.constructor === the active RegExp function.
  if not FHeap.NativeConstructing then
  begin
    if PatternIsRegExp and FlagsUndefined then
    begin
      PatternCtorVal := TJSObject(PatternVal).Get('constructor');
      if (PatternCtorVal is TJSFunction) and
        (TJSFunction(PatternCtorVal) = NewTargetFn) then
        Exit(PatternVal);
    end;
  end;
  // Сначала читаются source/flags (внутренние слоты или Get), затем
  // RegExpAlloc (Get(newTarget.prototype)), затем ToString и разбор.
  // EN: Read source/flags first (internal slots or Get), then RegExpAlloc
  // (Get(newTarget.prototype)), then ToString and parsing.
  if (PatternVal.IsObject) and (PatternVal is TJSRegExp) then
  begin
    R := TJSRegExp(PatternVal);
    PatternSourceVal := FHeap.NewString(R.Source);
    if FlagsUndefined then
      FlagsVal := FHeap.NewString(R.Flags);
  end
  else if PatternIsRegExp then
  begin
    PatternSourceVal := TJSObject(PatternVal).Get('source');
    if FlagsUndefined then
      FlagsVal := TJSObject(PatternVal).Get('flags');
  end
  else
    PatternSourceVal := PatternVal;
  if FHeap.NativeConstructing and (FHeap.NativeNewTarget <> nil) then
    Proto := FHeap.GetPrototypeFromConstructor(FHeap.NativeNewTarget,
      FHeap.CurrentRealm.RegExpPrototype);
  if PatternSourceVal.IsUndefined then
    Pat := ''
  else
    Pat := ToStringValue(PatternSourceVal);
  if FlagsVal.IsUndefined then
    Flags := ''
  else
    Flags := ToStringValue(FlagsVal);
  R := TJSRegExp.Create(FHeap, Proto, Pat, Flags);
  FHeap.Register(R);
  Result := R;
end;

// ToString с проверкой Symbol: абстрактный ToString(Symbol) обязан бросать
// TypeError, тогда как TJSValue.ToString возвращает SymbolDescriptiveString.
// EN: ToString with Symbol check: abstract ToString(Symbol) must throw
// TypeError, whereas TJSValue.ToString returns SymbolDescriptiveString.
function TRegExpSupport.ToStringValue(const AValue: TJSValue): UnicodeString;
begin
  if AValue.IsSymbol then
    raise EJSThrow.Create('TypeError: cannot convert Symbol to string', nil, 0,
      0);
  Result := AValue.ToString;
end;

// ToLength(value): ToIntegerOrInfinity с зажимом в [0, 2^53-1].
// EN: ToLength(value): ToIntegerOrInfinity clamped to [0, 2^53-1].
function TRegExpSupport.ToLengthNumber(const AValue: TJSValue): Double;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if N <> N then
    Exit(0);
  if N <= 0 then
    Exit(0);
  if N >= 9007199254740991.0 then
    Exit(9007199254740991.0);
  Result := Int(N);
end;

// ToIntegerOrInfinity(value): NaN -> +0, конечные значения усекаются.
// EN: ToIntegerOrInfinity(value): NaN -> +0, finite values are truncated.
function TRegExpSupport.ToIntegerOrInfinity(const AValue: TJSValue): Double;
var
  N: Double;
begin
  N := AValue.ToNumber;
  if N <> N then
    Exit(0);
  if IsInfinite(N) or (N = 0) then
    Exit(N);
  Result := Int(N);
end;

// ToUint32(value): приведение к беззнаковому 32-битному (для limit в @@split).
// EN: ToUint32(value): unsigned 32-bit conversion (for limit in @@split).
function TRegExpSupport.ToUint32Value(const AValue: TJSValue): Int64;
var
  N, D: Double;
begin
  N := AValue.ToNumber;
  if (N <> N) or IsInfinite(N) or (N = 0) then
    Exit(0);
  D := Int(N);
  D := D - Floor(D / 4294967296.0) * 4294967296.0;
  if D < 0 then
    D := D + 4294967296.0;
  Result := Trunc(D);
end;

// AdvanceStringIndex(S, index, unicode): в unicode-режиме перешагивает
// суррогатную пару; index — математическое целое >= 0.
// EN: AdvanceStringIndex(S, index, unicode): skips a surrogate pair in
// unicode mode; index is a non-negative integer.
function TRegExpSupport.AdvanceStringIndex(const S: UnicodeString;
  AIndex: Double; AUnicode: Boolean): Double;
var
  I: Int64;
  C1, C2: Word;
begin
  if not AUnicode then
    Exit(AIndex + 1);
  if AIndex >= Length(S) then
    Exit(AIndex + 1);
  I := Trunc(AIndex);
  if I + 1 >= Length(S) then
    Exit(AIndex + 1);
  C1 := Ord(S[I + 1]);
  if (C1 >= $D800) and (C1 <= $DBFF) then
  begin
    C2 := Ord(S[I + 2]);
    if (C2 >= $DC00) and (C2 <= $DFFF) then
      Exit(AIndex + 2);
  end;
  Result := AIndex + 1;
end;

procedure TRegExpSupport.SetLastIndexValue(const AR: TJSValue;
  const AValue: TJSValue);
begin
  TJSObject(AR).Put('lastIndex', AValue, True);
end;

procedure TRegExpSupport.SetLastIndexNumber(const AR: TJSValue;
  AIndex: Double);
begin
  SetLastIndexValue(AR, FHeap.NewNumber(AIndex));
end;

function TRegExpSupport.GetLastIndexLength(const AR: TJSValue): Double;
begin
  Result := ToLengthNumber(TJSObject(AR).Get('lastIndex'));
end;

// IsRegExp(argument) (7.2.8): объект с @@match (ToBoolean) или встроенный
// [[RegExpMatcher]]; примитивы всегда false.
// EN: IsRegExp(argument) (7.2.8): object with @@match (ToBoolean) or a
// built-in [[RegExpMatcher]]; primitives are always false.
function TRegExpSupport.IsRegExpValue(const AValue: TJSValue): Boolean;
var
  M: TJSValue;
begin
  Result := False;
  if (AValue = nil) or (not AValue.IsObject) then
    Exit;
  M := TJSObject(AValue).Get(FHeap.SymbolMatch.StringValue);
  if not M.IsUndefined then
    Exit(M.ToBoolean);
  Result := AValue is TJSRegExp;
end;

// RegExpExec(regexp, string) (22.2.7.1): вызывает переопределённый exec,
// иначе для встроенного RegExp использует RegExpBuiltinExec.
// EN: RegExpExec(regexp, string) (22.2.7.1): calls an overridden exec,
// otherwise uses RegExpBuiltinExec for a built-in RegExp.
function TRegExpSupport.RegExpExecValue(const AR: TJSValue;
  const S: UnicodeString): TJSValue;
var
  ExecV, Res: TJSValue;
  Args: TJSValueList;
  Arr: TJSArray;
  MS, ME: Integer;
begin
  if (AR = nil) or (not AR.IsObject) then
    raise EJSThrow.Create('TypeError: RegExpExec on non-object', nil, 0, 0);
  ExecV := TJSObject(AR).Get('exec');
  if ExecV is TJSFunction then
  begin
    if FHost = nil then
      raise EJSInternalError.Create('RegExpExec requires the VM');
    Args := TJSValueList.Create;
    try
      Args.AddValue(FHeap.NewString(S));
      Res := FHost.CallScriptFunction(TJSFunction(ExecV), AR, Args);
    finally
      Args.Free;
    end;
    if Res.IsNull then
      Exit(FHeap.Null);
    if not Res.IsObject then
      raise EJSThrow.Create(
        'TypeError: RegExp exec result must be object or null', nil, 0, 0);
    Exit(Res);
  end;
  if AR is TJSRegExp then
  begin
    Arr := RegExpExecArray(FHeap, TJSRegExp(AR), S, MS, ME);
    if Arr = nil then
      Exit(FHeap.Null);
    Exit(Arr);
  end;
  raise EJSThrow.Create('TypeError: object has no RegExp matcher', nil, 0, 0);
end;

// SpeciesConstructor(O, defaultCtor) (7.3.22).
// EN: SpeciesConstructor(O, defaultCtor) (7.3.22).
function TRegExpSupport.SpeciesConstructor(const AObject: TJSObject;
  ADefault: TJSFunction): TJSFunction;
var
  C, S: TJSValue;
begin
  C := AObject.Get('constructor');
  if C.IsUndefined then
    Exit(ADefault);
  if not C.IsObject then
    raise EJSThrow.Create('TypeError: constructor is not an object', nil, 0, 0);
  S := TJSObject(C).Get(FHeap.SymbolSpecies.StringValue);
  if S.IsUndefined or S.IsNull then
    Exit(ADefault);
  if (not (S is TJSFunction)) or (not TJSFunction(S).IsConstructor) then
    raise EJSThrow.Create('TypeError: species is not a constructor', nil, 0, 0);
  Result := TJSFunction(S);
end;

// SameValue(a, b): числа различают NaN (равны) и +0/-0 (не равны);
// строки/булевы/BigInt сравниваются по значению, объекты и символы — по identity.
// EN: SameValue(a, b): numbers distinguish NaN (equal) and +0/-0 (unequal);
// strings/booleans/BigInt compare by value, objects and symbols by identity.
function TRegExpSupport.SameValueValue(const A, B: TJSValue): Boolean;
begin
  if A.IsNumber and B.IsNumber then
  begin
    if (A.NumberValue <> A.NumberValue) and (B.NumberValue <> B.NumberValue) then
      Exit(True);
    if (A.NumberValue = 0) and (B.NumberValue = 0) then
      Exit(IsNegativeZeroNumber(A.NumberValue) =
        IsNegativeZeroNumber(B.NumberValue));
    Exit(A.NumberValue = B.NumberValue);
  end;
  if A.IsString and B.IsString then
    Exit(A.StringValue = B.StringValue);
  if A.IsBoolean and B.IsBoolean then
    Exit(A.BoolValue = B.BoolValue);
  if A.IsBigInt and B.IsBigInt then
    Exit(A.StringValue = B.StringValue);
  if A.IsUndefined and B.IsUndefined then
    Exit(True);
  if A.IsNull and B.IsNull then
    Exit(True);
  if (A.IsSymbol and B.IsSymbol) or (A.IsObject and B.IsObject) then
    Exit(A = B);
  Result := False;
end;

function TRegExpSupport.IsNegativeZeroNumber(const AValue: Double): Boolean;
var
  Bits: QWord;
begin
  Move(AValue, Bits, SizeOf(Bits));
  Result := Bits = (QWord(1) shl 63);
end;

// ToObject(value): null/undefined -> TypeError, примитивы оборачиваются.
// EN: ToObject(value): null/undefined -> TypeError, primitives are boxed.
function TRegExpSupport.ToObjectValue(const AValue: TJSValue): TJSObject;
begin
  if AValue.IsObject then
    Exit(TJSObject(AValue));
  if AValue.IsString then
    Exit(FHeap.NewStringObject(AValue.StringValue));
  if AValue.IsNumber then
    Exit(FHeap.NewNumberObject(AValue.NumberValue));
  if AValue.IsBigInt then
    Exit(FHeap.NewBigIntObject(AValue.StringValue));
  if AValue.IsBoolean then
    Exit(FHeap.NewBooleanObject(AValue.BoolValue));
  if AValue.IsSymbol then
    Exit(FHeap.NewSymbolObject(AValue));
  raise EJSThrow.Create('TypeError: cannot convert null or undefined to object',
    nil, 0, 0);
end;

const
  JSRegExpMaxStringLength = 67108864;

// Добавляет часть строки результата с защитой от превышения лимита строки.
// EN: Appends a result part with the string-length limit guard.
procedure TRegExpSupport.AppendStringPart(var AResult: UnicodeString;
  const APart: UnicodeString);
begin
  if Length(AResult) + Length(APart) > JSRegExpMaxStringLength then
    raise EJSThrow.Create('RangeError: invalid string length', nil, 0, 0);
  AResult := AResult + APart;
end;

// ToString с проверкой Symbol для standalone-подстановки replace.
// EN: ToString with Symbol check for the standalone replace substitution.
function RegExpValueToString(const AValue: TJSValue): UnicodeString;
begin
  if AValue.IsSymbol then
    raise EJSThrow.Create('TypeError: cannot convert Symbol to string', nil, 0,
      0);
  Result := AValue.ToString;
end;

procedure RegExpAppendStringPart(var AResult: UnicodeString;
  const APart: UnicodeString);
begin
  if Length(AResult) + Length(APart) > JSRegExpMaxStringLength then
    raise EJSThrow.Create('RangeError: invalid string length', nil, 0, 0);
  AResult := AResult + APart;
end;

// GetSubstitution(matched, string, position, captures, namedCaptures,
// replacementTemplate) (22.1.3.19.1) — подстановки $&, $`, $', $n/$nn,
// $<name>, $$ для строкового replacer.
// EN: GetSubstitution(...) (22.1.3.19.1) — $&, $`, $', $n/$nn, $<name>, $$
// substitutions for a string replacer.
function GetSubstitutionValue(const AMatched, S: UnicodeString;
  APosition: Int64; ACaptures: TJSValueList; const ANamedCaptures: TJSValue;
  const ATemplate: UnicodeString): UnicodeString;
var
  I, P, DigitCount, Index, CaptureLen, GroupLen: Integer;
  C: WideChar;
  Digits, GroupName, Ref, Replacement, Tail: UnicodeString;
  Capture: TJSValue;
  TailPos: Int64;
begin
  Result := '';
  I := 1;
  CaptureLen := 0;
  if ACaptures <> nil then
    CaptureLen := ACaptures.Count;
  while I <= Length(ATemplate) do
  begin
    if (ATemplate[I] = '$') and (I < Length(ATemplate)) then
    begin
      C := ATemplate[I + 1];
      if C = '$' then
      begin
        RegExpAppendStringPart(Result, '$');
        Inc(I, 2);
      end
      else if C = '`' then
      begin
        RegExpAppendStringPart(Result, Copy(S, 1, APosition));
        Inc(I, 2);
      end
      else if C = '&' then
      begin
        RegExpAppendStringPart(Result, AMatched);
        Inc(I, 2);
      end
      else if C = '''' then
      begin
        TailPos := APosition + Length(AMatched);
        if TailPos > Length(S) then
          TailPos := Length(S);
        Tail := Copy(S, TailPos + 1, MaxInt);
        RegExpAppendStringPart(Result, Tail);
        Inc(I, 2);
      end
      else if (C >= '0') and (C <= '9') then
      begin
        if (I + 2 <= Length(ATemplate)) and
          (ATemplate[I + 2] >= '0') and (ATemplate[I + 2] <= '9') then
          DigitCount := 2
        else
          DigitCount := 1;
        Digits := Copy(ATemplate, I + 1, DigitCount);
        Index := StrToInt(Digits);
        if (Index > CaptureLen) and (DigitCount = 2) then
        begin
          DigitCount := 1;
          Digits := Copy(Digits, 1, 1);
          Index := StrToInt(Digits);
        end;
        Ref := Copy(ATemplate, I, 1 + DigitCount);
        if (Index >= 1) and (Index <= CaptureLen) then
        begin
          Capture := ACaptures.ValueAt(Index - 1);
          if Capture.IsUndefined then
            Replacement := ''
          else
            Replacement := Capture.ToString;
        end
        else
          Replacement := Ref;
        RegExpAppendStringPart(Result, Replacement);
        Inc(I, 1 + DigitCount);
      end
      else if C = '<' then
      begin
        P := Pos('>', Copy(ATemplate, I, MaxInt));
        if (P = 0) or ANamedCaptures.IsUndefined then
        begin
          RegExpAppendStringPart(Result, '$<');
          Inc(I, 2);
        end
        else
        begin
          GroupLen := P - 3;
          if GroupLen < 0 then
            GroupLen := 0;
          GroupName := Copy(ATemplate, I + 2, GroupLen);
          Capture := TJSObject(ANamedCaptures).Get(GroupName);
          if Capture.IsUndefined then
            Replacement := ''
          else
            Replacement := RegExpValueToString(Capture);
          RegExpAppendStringPart(Result, Replacement);
          Inc(I, P);
        end;
      end
      else
      begin
        RegExpAppendStringPart(Result, '$');
        Inc(I);
      end;
    end
    else
    begin
      RegExpAppendStringPart(Result, ATemplate[I]);
      Inc(I);
    end;
  end;
end;

function TRegExpSupport.GetSubstitution(const AMatched, S: UnicodeString;
  APosition: Int64; ACaptures: TJSValueList; const ANamedCaptures: TJSValue;
  const ATemplate: UnicodeString): UnicodeString;
begin
  Result := GetSubstitutionValue(AMatched, S, APosition, ACaptures,
    ANamedCaptures, ATemplate);
end;

// CreateDataPropertyOrThrow для массива результата: DefineDataProperty не
// меняет Array.length для dense-массива, поэтому длина синхронизируется явно.
// EN: CreateDataPropertyOrThrow for a result array: DefineDataProperty does
// not update Array.length for a dense array, so length is synced explicitly.
procedure TRegExpSupport.CreateDataPropertyOrThrow(AObject: TJSObject;
  AIndex: Int64; const AValue: TJSValue);
var
  Name: UnicodeString;
begin
  Name := UnicodeString(IntToStr(AIndex));
  if not AObject.DefineDataProperty(Name, AValue, True, True, True) then
    raise EJSThrow.Create('TypeError: cannot create array element', nil, 0, 0);
  if (AObject is TJSArray) and (AIndex >= TJSArray(AObject).LengthValue) then
    TJSArray(AObject).SetLengthValue(FHeap.NewNumber(AIndex + 1));
end;

function TRegExpSupport.SymbolMatchCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, Flags, MatchStr: UnicodeString;
  Global, FullUnicode: Boolean;
  Arr: TJSArray;
  MatchCount: Int64;
  ResultVal, MatchStrVal: TJSValue;
  NextIndex: Double;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp symbol method called on non-object',
      nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    S := ToStringValue(AArgs.ValueAt(0))
  else
    S := ToStringValue(FHeap.Undefined);
  // ES2022+ (22.2.6.8): global/unicode определяются по строке flags,
  // прочитанной через Get; собственные getter-ы имеют приоритет.
  // EN: ES2022+ (22.2.6.8): global/unicode come from the flags string read
  // via Get; own getters take priority.
  Flags := ToStringValue(TJSObject(AThis).Get('flags'));
  Global := Pos('g', Flags) > 0;
  FullUnicode := (Pos('u', Flags) > 0) or (Pos('v', Flags) > 0);
  if not Global then
    Exit(RegExpExecValue(AThis, S));
  SetLastIndexNumber(AThis, 0);
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  MatchCount := 0;
  while True do
  begin
    ResultVal := RegExpExecValue(AThis, S);
    if ResultVal.IsNull then
    begin
      if MatchCount = 0 then
        Exit(FHeap.Null);
      Exit(Arr);
    end;
    MatchStrVal := TJSObject(ResultVal).Get('0');
    MatchStr := ToStringValue(MatchStrVal);
    CreateDataPropertyOrThrow(Arr, MatchCount, FHeap.NewString(MatchStr));
    if MatchStr = '' then
    begin
      NextIndex := AdvanceStringIndex(S, GetLastIndexLength(AThis),
        FullUnicode);
      SetLastIndexNumber(AThis, NextIndex);
    end;
    Inc(MatchCount);
  end;
end;

function TRegExpSupport.SymbolReplaceCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, Flags, Matched, ReplacementString, Accumulated: UnicodeString;
  StringLength, Position, NextSourcePosition, MatchLength: Int64;
  Global, FullUnicode, FunctionalReplace: Boolean;
  ReplaceVal: TJSValue;
  Results, Captures, CallArgs: TJSValueList;
  ResultVal, MatchStrVal, CaptureVal, NamedCaptures, ReplResult: TJSValue;
  PositionNum, ResultLength: Double;
  CapturesCount, CaptureNumber: Int64;
  I: Integer;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp symbol method called on non-object',
      nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    S := ToStringValue(AArgs.ValueAt(0))
  else
    S := ToStringValue(FHeap.Undefined);
  if (AArgs <> nil) and (AArgs.Count > 1) then
    ReplaceVal := AArgs.ValueAt(1)
  else
    ReplaceVal := FHeap.Undefined;
  StringLength := Length(S);
  FunctionalReplace := ReplaceVal is TJSFunction;
  if not FunctionalReplace then
    ReplaceVal := FHeap.NewString(ToStringValue(ReplaceVal));
  // 22.2.6.11: global и unicode определяются по строке flags через Get.
  // EN: 22.2.6.11: global and unicode come from the flags string via Get.
  Flags := ToStringValue(TJSObject(AThis).Get('flags'));
  Global := Pos('g', Flags) > 0;
  FullUnicode := (Pos('u', Flags) > 0) or (Pos('v', Flags) > 0);
  if Global then
    SetLastIndexNumber(AThis, 0);
  Results := TJSValueList.Create;
  try
    while True do
    begin
      ResultVal := RegExpExecValue(AThis, S);
      if ResultVal.IsNull then
        Break;
      Results.AddValue(ResultVal);
      if not Global then
        Break;
      MatchStrVal := TJSObject(ResultVal).Get('0');
      Matched := ToStringValue(MatchStrVal);
      if Matched = '' then
      begin
        PositionNum := AdvanceStringIndex(S, GetLastIndexLength(AThis),
          FullUnicode);
        SetLastIndexNumber(AThis, PositionNum);
      end;
    end;
    Accumulated := '';
    NextSourcePosition := 0;
    for I := 0 to Results.Count - 1 do
    begin
      ResultVal := Results.ValueAt(I);
      ResultLength := ToLengthNumber(TJSObject(ResultVal).Get('length'));
      if ResultLength > 1 then
        CapturesCount := Trunc(ResultLength) - 1
      else
        CapturesCount := 0;
      Matched := ToStringValue(TJSObject(ResultVal).Get('0'));
      MatchLength := Length(Matched);
      PositionNum := ToIntegerOrInfinity(TJSObject(ResultVal).Get('index'));
      if PositionNum <= 0 then
        Position := 0
      else if PositionNum >= StringLength then
        Position := StringLength
      else
        Position := Trunc(PositionNum);
      Captures := TJSValueList.Create;
      try
        CaptureNumber := 1;
        while CaptureNumber <= CapturesCount do
        begin
          CaptureVal := TJSObject(ResultVal).Get(
            UnicodeString(IntToStr(CaptureNumber)));
          if not CaptureVal.IsUndefined then
            CaptureVal := FHeap.NewString(ToStringValue(CaptureVal));
          Captures.AddValue(CaptureVal);
          Inc(CaptureNumber);
        end;
        NamedCaptures := TJSObject(ResultVal).Get('groups');
        if FunctionalReplace then
        begin
          CallArgs := TJSValueList.Create;
          try
            CallArgs.AddValue(FHeap.NewString(Matched));
            for CaptureNumber := 0 to Captures.Count - 1 do
              CallArgs.AddValue(Captures.ValueAt(CaptureNumber));
            CallArgs.AddValue(FHeap.NewNumber(Position));
            CallArgs.AddValue(FHeap.NewString(S));
            if not NamedCaptures.IsUndefined then
              CallArgs.AddValue(NamedCaptures);
            ReplResult := FHost.CallScriptFunction(TJSFunction(ReplaceVal),
              FHeap.Undefined, CallArgs);
          finally
            CallArgs.Free;
          end;
          ReplacementString := ToStringValue(ReplResult);
        end
        else
        begin
          if not NamedCaptures.IsUndefined then
            NamedCaptures := ToObjectValue(NamedCaptures);
          ReplacementString := GetSubstitution(Matched, S, Position, Captures,
            NamedCaptures, ReplaceVal.ToString);
        end;
      finally
        Captures.Free;
      end;
      if Position >= NextSourcePosition then
      begin
        AppendStringPart(Accumulated, Copy(S, NextSourcePosition + 1,
          Position - NextSourcePosition));
        AppendStringPart(Accumulated, ReplacementString);
        NextSourcePosition := Position + MatchLength;
      end;
    end;
    if NextSourcePosition < StringLength then
      AppendStringPart(Accumulated, Copy(S, NextSourcePosition + 1, MaxInt));
    Result := FHeap.NewString(Accumulated);
  finally
    Results.Free;
  end;
end;

function TRegExpSupport.SymbolMatchAllCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, Flags: UnicodeString;
  C: TJSFunction;
  Matcher: TJSValue;
  Args: TJSValueList;
  LastIndex: Double;
  Global, FullUnicode: Boolean;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp symbol method called on non-object',
      nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    S := ToStringValue(AArgs.ValueAt(0))
  else
    S := ToStringValue(FHeap.Undefined);
  C := SpeciesConstructor(TJSObject(AThis), FRegExpCtor);
  Flags := ToStringValue(TJSObject(AThis).Get('flags'));
  if FHost = nil then
    raise EJSInternalError.Create('RegExp @@matchAll requires the VM');
  Args := TJSValueList.Create;
  try
    Args.AddValue(AThis);
    Args.AddValue(FHeap.NewString(Flags));
    Matcher := FHost.ConstructScriptFunction(C, Args);
  finally
    Args.Free;
  end;
  if not Matcher.IsObject then
    raise EJSThrow.Create('TypeError: species constructor returned non-object',
      nil, 0, 0);
  LastIndex := ToLengthNumber(TJSObject(AThis).Get('lastIndex'));
  SetLastIndexValue(Matcher, FHeap.NewNumber(LastIndex));
  Global := Pos('g', Flags) > 0;
  FullUnicode := (Pos('u', Flags) > 0) or (Pos('v', Flags) > 0);
  Result := CreateRegExpStringIterator(FHeap, Matcher, S, Global,
    FullUnicode);
end;

function TRegExpSupport.SymbolSplitCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, Flags, NewFlags, Substr: UnicodeString;
  C: TJSFunction;
  Splitter: TJSValue;
  Args: TJSValueList;
  Arr: TJSArray;
  LimitInt, LengthA, Size, LastMatchEnd, SearchIndex: Int64;
  MatchEnd: Int64;
  CapturesCount, CaptureIndex: Int64;
  UnicodeMatching: Boolean;
  MatchResult, CaptureVal, LimitVal, LastIndexVal: TJSValue;
  MatchEndNum, ResultLength: Double;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp symbol method called on non-object',
      nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    S := ToStringValue(AArgs.ValueAt(0))
  else
    S := ToStringValue(FHeap.Undefined);
  C := SpeciesConstructor(TJSObject(AThis), FRegExpCtor);
  Flags := ToStringValue(TJSObject(AThis).Get('flags'));
  UnicodeMatching := (Pos('u', Flags) > 0) or (Pos('v', Flags) > 0);
  if Pos('y', Flags) = 0 then
    NewFlags := Flags + 'y'
  else
    NewFlags := Flags;
  if FHost = nil then
    raise EJSInternalError.Create('RegExp @@split requires the VM');
  Args := TJSValueList.Create;
  try
    Args.AddValue(AThis);
    Args.AddValue(FHeap.NewString(NewFlags));
    Splitter := FHost.ConstructScriptFunction(C, Args);
  finally
    Args.Free;
  end;
  if not Splitter.IsObject then
    raise EJSThrow.Create('TypeError: species constructor returned non-object',
      nil, 0, 0);
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  LengthA := 0;
  if (AArgs <> nil) and (AArgs.Count > 1) then
    LimitVal := AArgs.ValueAt(1)
  else
    LimitVal := FHeap.Undefined;
  if LimitVal.IsUndefined then
    LimitInt := 4294967295
  else
    LimitInt := ToUint32Value(LimitVal);
  if LimitInt = 0 then
    Exit(Arr);
  if S = '' then
  begin
    MatchResult := RegExpExecValue(Splitter, S);
    if not MatchResult.IsNull then
      Exit(Arr);
    CreateDataPropertyOrThrow(Arr, 0, FHeap.NewString(S));
    Exit(Arr);
  end;
  Size := Length(S);
  LastMatchEnd := 0;
  SearchIndex := 0;
  while SearchIndex < Size do
  begin
    SetLastIndexNumber(Splitter, SearchIndex);
    MatchResult := RegExpExecValue(Splitter, S);
    if MatchResult.IsNull then
    begin
      SearchIndex := Trunc(AdvanceStringIndex(S, SearchIndex,
        UnicodeMatching));
    end
    else
    begin
      LastIndexVal := TJSObject(Splitter).Get('lastIndex');
      MatchEndNum := ToLengthNumber(LastIndexVal);
      if MatchEndNum > Size then
        MatchEnd := Size
      else
        MatchEnd := Trunc(MatchEndNum);
      if MatchEnd = LastMatchEnd then
      begin
        SearchIndex := Trunc(AdvanceStringIndex(S, SearchIndex,
          UnicodeMatching));
      end
      else
      begin
        Substr := Copy(S, LastMatchEnd + 1, SearchIndex - LastMatchEnd);
        CreateDataPropertyOrThrow(Arr, LengthA, FHeap.NewString(Substr));
        Inc(LengthA);
        if LengthA = LimitInt then
          Exit(Arr);
        LastMatchEnd := MatchEnd;
        ResultLength := ToLengthNumber(TJSObject(MatchResult).Get('length'));
        if ResultLength > 1 then
          CapturesCount := Trunc(ResultLength) - 1
        else
          CapturesCount := 0;
        CaptureIndex := 1;
        while CaptureIndex <= CapturesCount do
        begin
          CaptureVal := TJSObject(MatchResult).Get(
            UnicodeString(IntToStr(CaptureIndex)));
          CreateDataPropertyOrThrow(Arr, LengthA, CaptureVal);
          Inc(CaptureIndex);
          Inc(LengthA);
          if LengthA = LimitInt then
            Exit(Arr);
        end;
        SearchIndex := LastMatchEnd;
      end;
    end;
  end;
  Substr := Copy(S, LastMatchEnd + 1, Size - LastMatchEnd);
  CreateDataPropertyOrThrow(Arr, LengthA, FHeap.NewString(Substr));
  Result := Arr;
end;

function TRegExpSupport.SymbolSearchCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
  Prev, Cur, Res: TJSValue;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: RegExp symbol method called on non-object',
      nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    S := ToStringValue(AArgs.ValueAt(0))
  else
    S := ToStringValue(FHeap.Undefined);
  // 22.2.6.12: lastIndex временно обнуляется (если он не +0), после exec
  // восстанавливается, если изменился.
  // EN: 22.2.6.12: lastIndex is temporarily set to +0 (when not already +0)
  // and restored after exec if it changed.
  Prev := TJSObject(AThis).Get('lastIndex');
  if not (Prev.IsNumber and (Prev.NumberValue = 0) and
    (not IsNegativeZeroNumber(Prev.NumberValue))) then
    SetLastIndexNumber(AThis, 0);
  Res := RegExpExecValue(AThis, S);
  Cur := TJSObject(AThis).Get('lastIndex');
  if not SameValueValue(Cur, Prev) then
    SetLastIndexValue(AThis, Prev);
  if Res.IsNull then
    Exit(FHeap.NewNumber(-1));
  Result := TJSObject(Res).Get('index');
end;

// Вспомогательные предикаты EncodeForRegExpEscape (22.2.4.1.1) и
// форматирование hex-escape в нижнем регистре.
// EN: EncodeForRegExpEscape (22.2.4.1.1) helper predicates and lowercase
// hex-escape formatting.
function RegExpHexLower(AValue: LongWord; ADigits: Integer): UnicodeString;
const
  HexChars: array[0..15] of WideChar = ('0', '1', '2', '3', '4', '5', '6',
    '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f');
var
  I: Integer;
  V: LongWord;
begin
  Result := '';
  for I := ADigits - 1 downto 0 do
  begin
    V := (AValue shr (I * 4)) and $F;
    Result := Result + HexChars[V];
  end;
end;

function IsRegExpEscapeSyntaxChar(C: LongWord): Boolean;
begin
  Result := (C = Ord('^')) or (C = Ord('$')) or (C = Ord('\')) or
    (C = Ord('.')) or (C = Ord('*')) or (C = Ord('+')) or (C = Ord('?')) or
    (C = Ord('(')) or (C = Ord(')')) or (C = Ord('[')) or (C = Ord(']')) or
    (C = Ord('{')) or (C = Ord('}')) or (C = Ord('|')) or (C = Ord('/'));
end;

function IsRegExpEscapeOtherPunctuator(C: LongWord): Boolean;
begin
  Result := (C = Ord(',')) or (C = Ord('-')) or (C = Ord('=')) or
    (C = Ord('<')) or (C = Ord('>')) or (C = Ord('#')) or (C = Ord('&')) or
    (C = Ord('!')) or (C = Ord('%')) or (C = Ord(':')) or (C = Ord(';')) or
    (C = Ord('@')) or (C = Ord('~')) or (C = Ord('''')) or (C = Ord('`')) or
    (C = Ord('"'));
end;

function IsRegExpEscapeWhiteSpace(C: LongWord): Boolean;
begin
  Result := (C = $20) or (C = $A0) or (C = $1680) or
    ((C >= $2000) and (C <= $200A)) or (C = $2028) or (C = $2029) or
    (C = $202F) or (C = $205F) or (C = $3000) or (C = $FEFF);
end;

function TRegExpSupport.EscapeCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, Res: UnicodeString;
  I, Units: Integer;
  C1, C2: WideChar;
  CP: LongWord;
begin
  // RegExp.escape ( S ): строковый аргумент обязателен, иначе TypeError.
  // EN: RegExp.escape ( S ): the argument must be a String, else TypeError.
  if (AArgs = nil) or (AArgs.Count = 0) or
    (not AArgs.ValueAt(0).IsString) then
    raise EJSThrow.Create('TypeError: RegExp.escape requires a string', nil, 0,
      0);
  S := AArgs.ValueAt(0).StringValue;
  Res := '';
  I := 1;
  while I <= Length(S) do
  begin
    C1 := S[I];
    if IsHighSurrogate(C1) and (I < Length(S)) and IsLowSurrogate(S[I + 1]) then
    begin
      C2 := S[I + 1];
      CP := $10000 + ((Ord(C1) - $D800) shl 10) + (Ord(C2) - $DC00);
      Units := 2;
    end
    else
    begin
      CP := Ord(C1);
      Units := 1;
    end;
    if (Res = '') and (Units = 1) and
      (((CP >= Ord('0')) and (CP <= Ord('9'))) or
       ((CP >= Ord('A')) and (CP <= Ord('Z'))) or
       ((CP >= Ord('a')) and (CP <= Ord('z')))) then
      Res := Res + '\x' + RegExpHexLower(CP, 2)
    else if IsRegExpEscapeSyntaxChar(CP) then
      Res := Res + '\' + WideChar(CP)
    else
      case CP of
        9: Res := Res + '\t';
        10: Res := Res + '\n';
        11: Res := Res + '\v';
        12: Res := Res + '\f';
        13: Res := Res + '\r';
      else
        if IsRegExpEscapeOtherPunctuator(CP) or
          IsRegExpEscapeWhiteSpace(CP) or
          ((CP >= $D800) and (CP <= $DFFF)) then
        begin
          if CP <= $FF then
            Res := Res + '\x' + RegExpHexLower(CP, 2)
          else
            Res := Res + '\u' + RegExpHexLower(CP, 4);
        end
        else if Units = 2 then
          Res := Res + C1 + C2
        else
          Res := Res + C1;
      end;
    Inc(I, Units);
  end;
  Result := FHeap.NewString(Res);
end;

// Annex B RegExp.prototype.compile(pattern, flags): переинициализирует
// существующий встроенный RegExp; subclass/cross-realm receiver запрещён.
// EN: Annex B RegExp.prototype.compile(pattern, flags): reinitializes an
// existing built-in RegExp; subclass/cross-realm receivers are rejected.
function TRegExpSupport.CompileCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  PatternVal, FlagsVal: TJSValue;
  Pat, Flags: UnicodeString;
  R: TJSRegExp;
begin
  if (AThis = nil) or (not AThis.IsObject) or (not (AThis is TJSRegExp)) then
    raise EJSThrow.Create('TypeError: compile on non-RegExp object', nil, 0, 0);
  R := TJSRegExp(AThis);
  if R.Prototype <> FHeap.RegExpPrototype then
    raise EJSThrow.Create('TypeError: compile on RegExp subclass', nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    PatternVal := AArgs.ValueAt(0)
  else
    PatternVal := FHeap.Undefined;
  if (AArgs <> nil) and (AArgs.Count > 1) then
    FlagsVal := AArgs.ValueAt(1)
  else
    FlagsVal := FHeap.Undefined;
  if (PatternVal.IsObject) and (PatternVal is TJSRegExp) then
  begin
    if not FlagsVal.IsUndefined then
      raise EJSThrow.Create(
        'TypeError: flags must be undefined when pattern is a RegExp', nil,
        0, 0);
    Pat := TJSRegExp(PatternVal).Source;
    Flags := TJSRegExp(PatternVal).Flags;
  end
  else
  begin
    if PatternVal.IsUndefined then
      Pat := ''
    else
      Pat := ToStringValue(PatternVal);
    if FlagsVal.IsUndefined then
      Flags := ''
    else
      Flags := ToStringValue(FlagsVal);
  end;
  R.Recompile(Pat, Flags);
  // RegExpInitialize: Set(obj, "lastIndex", +0, true); ошибка записи
  // возникает уже после обновления source/flags.
  // EN: RegExpInitialize: Set(obj, "lastIndex", +0, true); a write error
  // occurs after source/flags have been updated.
  R.Put('lastIndex', FHeap.NewNumber(0), True);
  Result := AThis;
end;

function TRegExpSupport.ExecCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
  Start, MS, ME: Integer;
  Arr: TJSArray;
begin
  if not (AThis is TJSRegExp) then
    raise EJSThrow.Create('TypeError: exec on non-regexp', nil, 0, 0);
  if AArgs.Count > 0 then S := AArgs.ValueAt(0).ToString else S := 'undefined';
  Arr := RegExpExecArray(FHeap, TJSRegExp(AThis), S, MS, ME);
  if Arr = nil then
    Result := FHeap.Null
  else
    Result := Arr;
end;

function TRegExpSupport.TestCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S: UnicodeString;
  ResVal: TJSValue;
begin
  // RegExp.prototype.test generic: принимает любой объект и использует
  // абстрактный RegExpExec (переопределяемый exec), как @@match.
  // EN: RegExp.prototype.test generic: accepts any object and uses abstract
  // RegExpExec (overridable exec), like @@match.
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: test called on non-object', nil, 0, 0);
  if (AArgs <> nil) and (AArgs.Count > 0) then
    S := ToStringValue(AArgs.ValueAt(0))
  else
    S := ToStringValue(FHeap.Undefined);
  ResVal := RegExpExecValue(AThis, S);
  Result := FHeap.NewBoolean(not ResVal.IsNull);
end;

function TRegExpSupport.ToStringCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Pattern, Flags: UnicodeString;
begin
  if (AThis = nil) or (not AThis.IsObject) then
    raise EJSThrow.Create('TypeError: toString on non-object', nil, 0, 0);
  // 22.2.6.17: source и flags читаются через Get (учитывая переопределения
  // и канонический порядок флагов).
  // EN: 22.2.6.17: source and flags are read via Get (honoring overrides and
  // canonical flag order).
  Pattern := ToStringValue(TJSObject(AThis).Get('source'));
  Flags := ToStringValue(TJSObject(AThis).Get('flags'));
  Result := FHeap.NewString('/' + Pattern + '/' + Flags);
end;

end.
