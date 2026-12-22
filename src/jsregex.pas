unit jsregex;
{$mode objfpc}{$H+}

{ jsregex — регулярные выражения ECMAScript (R-1a/ALG-3).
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
  обслуживает R-1a.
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
  EN: memory, no budget; R-1a serves the rest.
  EN: Links: literals created by jsvm; string match/search/replace/split used
  EN: by jsstdlib; limits exposed by TJSEngine/TJSHeap. }

interface

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, jscore, jsunicode;

type
  TRegRange = class
  public
    Lo, Hi: LongWord;
    constructor Create(ALo, AHi: LongWord);
  end;

  TRegRangeList = class(TList)
  public
    function RangeAt(AIndex: Integer): TRegRange;
    procedure AddRange(ALo, AHi: LongWord);
  end;

  TRegNodeKind = (rnEmpty, rnChar, rnAny, rnClass, rnStart, rnEnd,
    rnWordBoundary, rnNotWordBoundary, rnGroup, rnBackref, rnLookahead,
    rnLookbehind, rnProperty);

  TRegNode = class;
  TRegTerm = class;
  TRegSequence = class;
  TRegAlternation = class;

  TRegNode = class
  public
    Kind: TRegNodeKind;
    Code: LongWord;
    Negated: Boolean;
    SetId: Integer;
    Ranges: TRegRangeList;
    Strings: TJSStringList;
    GroupIndex: Integer;
    Child: TRegAlternation;
    LookNegative: Boolean;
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
  TRegChoiceKind = (ccAlt, ccQuantStop, ccQuantMore);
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
    Cont: TRegCont;
    UndoMark: Integer;
    StatePtr: PtrUInt;
    StateIndex, Flags, CountKey: Integer;
    MemoTried: Boolean;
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
    procedure ResetCaps;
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
    function ExecProgram(AAlt: TRegAlternation; AStart, AEndCheck: Integer;
      ARequireEnd: Boolean; AUndo: TRegUndoList; AMemo: TObject;
      out AEndPos: Integer): Boolean;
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
    function HasNamedGroups: Boolean;
  end;

  TRegExpSupport = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FHost: TJSFunctionHost;
    function SpeciesGetter(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RegExpConstructor(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ExecCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function TestCallback(const AThis: TJSValue; AArgs: TJSValueList;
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
    function EscapeCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function SymbolStringCallback(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function RegExpStringIteratorNext(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    function RegExpStringIteratorSelf(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
    procedure DefineSymbolMethod(AObject: TJSObject; const AName: TJSValue;
      ACallback: TJSFunctionCallback; ALength: Integer; AUserData: Pointer);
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
function CreateRegExpStringIterator(AHeap: TJSHeap; ARegExp: TJSRegExp;
  const S: UnicodeString): TJSValue;

implementation

constructor TRegRange.Create(ALo, AHi: LongWord);
begin
  inherited Create;
  Lo := ALo;
  Hi := AHi;
end;

function TRegRangeList.RangeAt(AIndex: Integer): TRegRange;
begin
  Result := TRegRange(Items[AIndex]);
end;

procedure TRegRangeList.AddRange(ALo, AHi: LongWord);
begin
  inherited Add(Pointer(TRegRange.Create(ALo, AHi)));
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
  TRegParser = class
  private
    FPattern: UnicodeString;
    FIndex: Integer;
    FGroupCount: Integer;
    FTotalGroups: Integer;
    FGroupNames: TStringList;
    FUnicode: Boolean;
    FUnicodeSets: Boolean;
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
    function ParseEscape(AInClass: Boolean): TRegNode;
    procedure ParseQ(ATerm: TRegTerm);
    function ReadHex(ACount: Integer): WideChar;
    function ReadHexValue(ACount: Integer): LongWord;
  public
    constructor Create(const APattern: UnicodeString; AUnicode, AUnicodeSets: Boolean);
    destructor Destroy; override;
    property GroupCount: Integer read FGroupCount;
    property GroupNames: TStringList read FGroupNames;
  end;

// Предварительный подсчёт capturing groups: нужен, чтобы отличить
// multi-digit backreference от legacy-octal fallback. Игнорирует `(?:`,
// lookahead, escaped-скобки и содержимое character class.
// EN: Pre-count capturing groups: needed to distinguish multi-digit backreference from legacy-octal
// EN: fallback. Ignores `(?:`, lookahead, escaped brackets, and character-class contents.
function CountCapturingGroups(const APattern: UnicodeString): Integer;
var
  I: Integer;
  C: WideChar;
  InClass: Boolean;
begin
  Result := 0;
  I := 1;
  InClass := False;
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
      if C = ']' then
        InClass := False;
      Inc(I);
      Continue;
    end;
    if C = '[' then
    begin
      InClass := True;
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
  AUnicodeSets: Boolean);
begin
  inherited Create;
  FPattern := APattern;
  FIndex := 1;
  FUnicode := AUnicode;
  FUnicodeSets := AUnicodeSets;
  FGroupCount := 0;
  FTotalGroups := CountCapturingGroups(APattern);
  FGroupNames := TStringList.Create;
end;

destructor TRegParser.Destroy;
begin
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
  Result.AddSeq(ParseSequence);
  while Peek = '|' do
  begin
    Advance;
    Result.AddSeq(ParseSequence);
  end;
end;

// sequence — список термов до '|', ')' или конца шаблона.
// EN: sequence is a list of terms up to '|', ')', or end of pattern.
function TRegParser.ParseSequence: TRegSequence;
begin
  Result := TRegSequence.Create;
  while (FIndex <= Length(FPattern)) and (Peek <> '|') and (Peek <> ')') do
    Result.AddTerm(ParseTerm);
end;

// term := atom quantifier?; quantifier применяется к одному атому.
// EN: term := atom quantifier?; quantifier applies to one atom.
function TRegParser.ParseTerm: TRegTerm;
var
  Node: TRegNode;
begin
  Node := ParseAtom;
  Result := TRegTerm.Create(Node);
  ParseQ(Result);
end;

// Квантификаторы *, +, ?, {m}, {m,}, {m,n}; '?' после них делает матч ленивым.
// EN: Quantifiers *, +, ?, {m}, {m,}, {m,n}; trailing '?' makes match lazy.
procedure TRegParser.ParseQ(ATerm: TRegTerm);
var
  Min, Max, V: Integer;
  C: WideChar;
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
    Advance;
    if (Peek < '0') or (Peek > '9') then
    begin
      Dec(FIndex);
      Exit;
    end;
    Min := 0;
    while (Peek >= '0') and (Peek <= '9') do
    begin
      Min := Min * 10 + (Ord(Peek) - Ord('0'));
      Advance;
    end;
    Max := Min;
    if Peek = ',' then
    begin
      Advance;
      if Peek = '}' then
        Max := -1
      else
      begin
        Max := 0;
        while (Peek >= '0') and (Peek <= '9') do
        begin
          Max := Max * 10 + (Ord(Peek) - Ord('0'));
          Advance;
        end;
      end;
    end;
    if Peek <> '}' then
      Error('invalid quantifier');
    Advance;
    if (Max >= 0) and (Max < Min) then
      Error('numbers out of order in quantifier');
  end
  else
    Exit;
  if (ATerm.Atom.Kind = rnStart) or (ATerm.Atom.Kind = rnEnd) or
    (ATerm.Atom.Kind = rnWordBoundary) or
    (ATerm.Atom.Kind = rnNotWordBoundary) then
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
  GroupIndex, AddFlags, RemFlags, D: Integer;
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
        NegFlags := False;
        while True do
        begin
          if C = '-' then
            NegFlags := True
          else if (C = 'i') or (C = 'm') or (C = 's') then
          begin
            if C = 'i' then D := 1
            else if C = 'm' then D := 2
            else D := 4;
            if NegFlags then
              RemFlags := RemFlags or D
            else
              AddFlags := AddFlags or D;
          end
          else if C = ':' then
            Break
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
        GroupName := '';
        while (Peek <> #0) and (Peek <> '>') do
        begin
          GroupName := GroupName + Peek;
          Advance;
        end;
        if (GroupName = '') or (Peek <> '>') then
          Error('invalid named group');
        Advance;
        Inc(FGroupCount);
        GroupIndex := FGroupCount;
        if GroupIndex > 200 then
          Error('too many groups');
        while FGroupNames.Count < GroupIndex do
          FGroupNames.Add('');
        FGroupNames[GroupIndex - 1] := GroupName;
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
  N, N2, Count, Digits, SaveIndex, Id, D, GroupIndex: Integer;
  Prop, Val, Name: UnicodeString;
  InValue, HasNamed: Boolean;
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
        if AInClass and (C = 'D') then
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
        if AInClass and (C = 'W') then
        begin
          Result.Ranges.AddRange(0, Ord('0') - 1);
          Result.Ranges.AddRange(Ord('9') + 1, Ord('A') - 1);
          Result.Ranges.AddRange(Ord('Z') + 1, Ord('_') - 1);
          Result.Ranges.AddRange(Ord('_') + 1, Ord('a') - 1);
          Result.Ranges.AddRange(Ord('z') + 1, $10FFFF);
        end
        else
        begin
          Result.Ranges.AddRange(Ord('a'), Ord('z'));
          Result.Ranges.AddRange(Ord('A'), Ord('Z'));
          Result.Ranges.AddRange(Ord('0'), Ord('9'));
          Result.Ranges.AddRange(Ord('_'), Ord('_'));
          Result.Negated := C = 'W';
        end;
      end;
    's', 'S':
      begin
        Result := TRegNode.Create(rnClass);
        Result.Ranges := TRegRangeList.Create;
        if AInClass and (C = 'S') then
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
          Result := TRegNode.Create(rnChar);
          Result.Code := Ord('k');
        end
        else
        begin
          SaveIndex := FIndex;
          if Peek = '<' then
          begin
            Advance;
            Name := '';
            while (Peek <> #0) and (Peek <> '>') do
            begin
              Name := Name + Peek;
              Advance;
            end;
            if (Name = '') or (Peek <> '>') then
            begin
              if FUnicode then
                Error('invalid named backreference');
              FIndex := SaveIndex;
              Result := TRegNode.Create(rnChar);
              Result.Code := Ord('k');
              Exit;
            end;
            Advance;
            GroupIndex := 0;
            for Id := 0 to FGroupNames.Count - 1 do
              if FGroupNames[Id] = Name then
              begin
                GroupIndex := Id + 1;
                Break;
              end;
            HasNamed := False;
            for Id := 0 to FGroupNames.Count - 1 do
              if FGroupNames[Id] <> '' then
              begin
                HasNamed := True;
                Break;
              end;
            if GroupIndex = 0 then
            begin
              if FUnicode or HasNamed then
                Error('invalid named backreference');
              FIndex := SaveIndex;
              Result := TRegNode.Create(rnChar);
              Result.Code := Ord('k');
            end
            else
            begin
              Result := TRegNode.Create(rnBackref);
              Result.GroupIndex := GroupIndex;
            end;
          end
          else if FUnicode then
            Error('invalid escape')
          else
          begin
            Result := TRegNode.Create(rnChar);
            Result.Code := Ord('k');
          end;
        end;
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
    'x':
      begin
        Result := TRegNode.Create(rnChar);
        if (FIndex + 1 <= Length(FPattern)) and IsHexChar(FPattern[FIndex]) and
          IsHexChar(FPattern[FIndex + 1]) then
          Result.Code := Ord(ReadHex(2))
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
          SaveIndex := FIndex;
          N := Integer(ReadHexValue(4));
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
          Result.Code := Ord('u');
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
        else
        begin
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
          Result := TRegNode.Create(rnChar);
          if C <= '7' then
          begin
            N := Ord(C) - Ord('0');
            Count := 1;
            while (Count < 3) and (Peek >= '0') and (Peek <= '7') do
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
          // legacy fallback: вернуть позицию после первой цифры и прочитать
          // максимум три octal-цифры; остальные цифры станут литералами.
          // EN: Legacy fallback: return position after first digit and read at most three octal digits;
          // EN: remaining digits become literals.
          FIndex := SaveIndex;
          Result := TRegNode.Create(rnChar);
          if C <= '7' then
          begin
            N := Ord(C) - Ord('0');
            Count := 1;
            while (Count < 3) and (Peek >= '0') and (Peek <= '7') do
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
    Result := TRegNode.Create(rnChar);
    Result.Code := Ord(C);
  end;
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
  Result := TRegRangeList.Create;
  if AList = nil then
    Exit;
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
end;

function ComplementRanges(A: TRegRangeList): TRegRangeList;
var
  Full: TRegRangeList;
begin
  Full := TRegRangeList.Create;
  Full.AddRange(0, $10FFFF);
  Result := SubtractRanges(Full, A);
  FreeRangeObjects(Full);
end;

procedure AddUnicodeSetRanges(ARanges: TRegRangeList; ASetId: Integer;
  ANegated: Boolean);
var
  I, Cnt: Integer;
  Lo, Hi, Prev: LongWord;
begin
  Cnt := JSUnicodeSetRangeCount(ASetId);
  if not ANegated then
  begin
    for I := 0 to Cnt - 1 do
      ARanges.AddRange(JSUnicodeSetRangeLo(ASetId, I),
        JSUnicodeSetRangeHi(ASetId, I));
    Exit;
  end;
  Prev := 0;
  for I := 0 to Cnt - 1 do
  begin
    Lo := JSUnicodeSetRangeLo(ASetId, I);
    Hi := JSUnicodeSetRangeHi(ASetId, I);
    if Prev < Lo then
      ARanges.AddRange(Prev, Lo - 1);
    if Hi >= $10FFFF then
    begin
      Prev := $10FFFF + 1;
      Break;
    end;
    Prev := Hi + 1;
  end;
  if Prev <= $10FFFF then
    ARanges.AddRange(Prev, $10FFFF);
end;

function TRegParser.ParseClassV: TRegNode;
var
  Ranges, R, R2: TRegRangeList;
  LStrings: TJSStringList;
  Negated: Boolean;
  N: TRegNode;
  I: Integer;

  procedure AddStrings(const AFrom: TJSStringList);
  var
    K: Integer;
  begin
    if AFrom <> nil then
      for K := 0 to AFrom.Count - 1 do
        LStrings.AddName(AFrom.NameAt(K));
  end;

  procedure ParseQString;
  var
    Cur: UnicodeString;
    Ch: WideChar;
  begin
    if Peek <> '{' then
      Error('invalid \q');
    Advance;
    Cur := '';
    while (FIndex <= Length(FPattern)) and (Peek <> '}') do
    begin
      Ch := Peek;
      if Ch = '|' then
      begin
        LStrings.AddName(Cur);
        Cur := '';
        Advance;
      end
      else if Ch = '\' then
      begin
        Advance;
        if FIndex > Length(FPattern) then
          Error('invalid \q');
        Cur := Cur + Peek;
        Advance;
      end
      else
      begin
        Cur := Cur + Ch;
        Advance;
      end;
    end;
    if Peek <> '}' then
      Error('unterminated \q');
    Advance;
    LStrings.AddName(Cur);
  end;

  procedure ParseAtomInto(ARanges: TRegRangeList);
  var
    Esc: TRegNode;
    Lo, Hi: LongWord;
    J: Integer;
  begin
    if Peek = '\' then
    begin
      if (PeekAt(1) = 'q') and (PeekAt(2) = '{') then
      begin
        Advance;
        Advance;
        ParseQString;
        Exit;
      end;
      Esc := ParseEscape(True);
      if Esc.Kind = rnClass then
        for J := 0 to Esc.Ranges.Count - 1 do
          ARanges.AddRange(Esc.Ranges.RangeAt(J).Lo, Esc.Ranges.RangeAt(J).Hi)
      else if Esc.Kind = rnProperty then
        AddUnicodeSetRanges(ARanges, Esc.SetId, Esc.Negated)
      else
        ARanges.AddRange(Esc.Code, Esc.Code);
      Esc.Free;
      Exit;
    end;
    if Peek = '[' then
    begin
      N := Self.ParseClassV;
      for J := 0 to N.Ranges.Count - 1 do
        ARanges.AddRange(N.Ranges.RangeAt(J).Lo, N.Ranges.RangeAt(J).Hi);
      AddStrings(N.Strings);
      N.Free;
      Exit;
    end;
    if FUnicode and IsHighSurrogate(Peek) and IsLowSurrogate(PeekAt(1)) then
    begin
      Lo := $10000 + ((Ord(Peek) - $D800) shl 10) +
        (Ord(PeekAt(1)) - $DC00);
      Advance;
      Advance;
    end
    else
    begin
      Lo := Ord(Peek);
      Advance;
    end;
    if (Peek = '-') and (PeekAt(1) <> ']') and (PeekAt(1) <> '-') then
    begin
      Advance;
      if Peek = '\' then
      begin
        Esc := ParseEscape(True);
        if Esc.Kind <> rnChar then
        begin
          Esc.Free;
          Error('invalid character class range');
        end;
        Hi := Esc.Code;
        Esc.Free;
      end
      else if FUnicode and IsHighSurrogate(Peek) and IsLowSurrogate(PeekAt(1)) then
      begin
        Hi := $10000 + ((Ord(Peek) - $D800) shl 10) +
          (Ord(PeekAt(1)) - $DC00);
        Advance;
        Advance;
      end
      else
      begin
        Hi := Ord(Peek);
        Advance;
      end;
      if Lo > Hi then
        Error('invalid character class range');
      ARanges.AddRange(Lo, Hi);
    end
    else
      ARanges.AddRange(Lo, Lo);
  end;

  function ParseUnion: TRegRangeList;
  begin
    Result := TRegRangeList.Create;
    while (FIndex <= Length(FPattern)) and (Peek <> ']') and
      (not ((Peek = '&') and (PeekAt(1) = '&'))) and
      (not ((Peek = '-') and (PeekAt(1) = '-'))) do
      ParseAtomInto(Result);
  end;

begin
  Advance;
  Negated := False;
  if Peek = '^' then
  begin
    Negated := True;
    Advance;
  end;
  LStrings := TJSStringList.Create;
  Ranges := ParseUnion;
  while (FIndex <= Length(FPattern)) and
    (((Peek = '&') and (PeekAt(1) = '&')) or
     ((Peek = '-') and (PeekAt(1) = '-'))) do
  begin
    if LStrings.Count > 0 then
      Error('set operations with \q are not supported');
    if (Peek = '&') then
    begin
      Advance;
      Advance;
      R2 := ParseUnion;
      Ranges := NormalizeRanges(Ranges);
      R := IntersectRanges(Ranges, R2);
      FreeRangeObjects(Ranges);
      FreeRangeObjects(R2);
      Ranges := R;
    end
    else
    begin
      Advance;
      Advance;
      R2 := ParseUnion;
      Ranges := NormalizeRanges(Ranges);
      R2 := NormalizeRanges(R2);
      R := SubtractRanges(Ranges, R2);
      FreeRangeObjects(Ranges);
      FreeRangeObjects(R2);
      Ranges := R;
    end;
  end;
  if Peek <> ']' then
    Error('unterminated character class');
  Advance;
  Ranges := NormalizeRanges(Ranges);
  if Negated then
  begin
    if LStrings.Count > 0 then
      Error('negated class with \q is not supported');
    R := ComplementRanges(Ranges);
    FreeRangeObjects(Ranges);
    Ranges := R;
  end;
  Result := TRegNode.Create(rnClass);
  Result.Ranges := Ranges;
  Result.Strings := LStrings;
  Result.Negated := Negated and (LStrings.Count = 0);
end;

function TRegParser.ParseClass: TRegNode;
var
  C: WideChar;
  Lo, Hi: LongWord;
  Esc: TRegNode;
  Ranges: TRegRangeList;
  Negated: Boolean;
  I: Integer;
begin
  Advance;
  Negated := False;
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
        for I := 0 to Esc.Ranges.Count - 1 do
          Ranges.AddRange(Esc.Ranges.RangeAt(I).Lo, Esc.Ranges.RangeAt(I).Hi);
        Esc.Free;
      end
      else if Esc.Kind = rnProperty then
      begin
        AddUnicodeSetRanges(Ranges, Esc.SetId, Esc.Negated);
        Esc.Free;
      end
      else
      begin
        Ranges.AddRange(Esc.Code, Esc.Code);
        Esc.Free;
      end;
      Continue;
    end;
    if FUnicode and IsHighSurrogate(Peek) and IsLowSurrogate(PeekAt(1)) then
    begin
      Lo := $10000 + ((Ord(Peek) - $D800) shl 10) +
        (Ord(PeekAt(1)) - $DC00);
      Advance;
      Advance;
    end
    else
    begin
      Lo := Ord(Peek);
      Advance;
    end;
    if (Peek = '-') and (PeekAt(1) <> ']') then
    begin
      Advance;
      if Peek = '\' then
      begin
        Esc := ParseEscape(True);
        if Esc.Kind <> rnChar then
        begin
          Esc.Free;
          Error('invalid character class range');
        end;
        Hi := Esc.Code;
        Esc.Free;
      end
      else if FUnicode and IsHighSurrogate(Peek) and IsLowSurrogate(PeekAt(1)) then
      begin
        Hi := $10000 + ((Ord(Peek) - $D800) shl 10) +
          (Ord(PeekAt(1)) - $DC00);
        Advance;
        Advance;
      end
      else
      begin
        Hi := Ord(Peek);
        Advance;
      end;
      if Lo > Hi then
        Error('invalid character class range');
      Ranges.AddRange(Lo, Hi);
    end
    else
      Ranges.AddRange(Lo, Lo);
  end;
  if Peek <> ']' then
    Error('unterminated character class');
  Advance;
  Result := TRegNode.Create(rnClass);
  Result.Ranges := Ranges;
  Result.Negated := Negated;
end;


constructor TJSRegExp.Create(AHeap: TJSHeap; APrototype: TJSObject;
  const APattern, AFlags: UnicodeString);
var
  Parser: TRegParser;
  I: Integer;
  C: WideChar;
begin
  inherited Create(AHeap, APrototype, 'RegExp');
  FGlobal := False;
  FIgnoreCase := False;
  FMultiline := False;
  FSticky := False;
  FDotAll := False;
  FHasIndices := False;
  FUnicode := False;
  FUnicodeSets := False;
  FGroupNames := nil;
  if (Pos('u', AFlags) > 0) and (Pos('v', AFlags) > 0) then
    raise EJSThrow.Create('SyntaxError: invalid flag combination', nil, 0, 0);
  for I := 1 to Length(AFlags) do
  begin
    C := AFlags[I];
    case C of
      'g':
        begin
          if FGlobal then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          FGlobal := True;
        end;
      'i':
        begin
          if FIgnoreCase then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          FIgnoreCase := True;
        end;
      'm':
        begin
          if FMultiline then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          FMultiline := True;
        end;
      'y':
        begin
          if FSticky then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          FSticky := True;
        end;
      's':
        begin
          if FDotAll then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          FDotAll := True;
        end;
      'd':
        begin
          if FHasIndices then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          FHasIndices := True;
        end;
      'u':
        begin
          if FUnicode then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          FUnicode := True;
        end;
      'v':
        begin
          if FUnicodeSets then
            raise EJSThrow.Create('SyntaxError: duplicate flag', nil, 0, 0);
          FUnicodeSets := True;
          FUnicode := True;
        end;
    else
      raise EJSThrow.Create('SyntaxError: invalid flag', nil, 0, 0);
    end;
  end;
  FSource := APattern;
  FFlags := AFlags;
  FLastIndex := 0;
  FMatchSteps := 0;
  FLookDepth := 0;
  FPike := nil;
  FStackLimit := AHeap.RegExpStackLimit;
  FStepLimit := AHeap.RegExpStepLimit;
  Parser := TRegParser.Create(APattern, FUnicode, FUnicodeSets);
  try
    FAlt := Parser.ParseAlternation;
    if Parser.FIndex <= Length(APattern) then
      raise EJSThrow.Create('SyntaxError: invalid regular expression', nil, 0, 0);
    FGroupCount := Parser.GroupCount;
    FGroupNames := TStringList.Create;
    for I := 0 to Parser.GroupNames.Count - 1 do
      FGroupNames.Add(Parser.GroupNames[I]);
  finally
    Parser.Free;
  end;
  FHasBackref := HasBackrefAlt(FAlt);
  FHasLookaround := HasLookaroundAlt(FAlt);
  FHasNullableQuant := HasNullableQuantAlt(FAlt);
  // R-1b: Pike VM выбирается только для подмножества без backrefs,
  // lookaround и Unicode-режима; остальные паттерны обслуживает R-1a.
  // EN: R-1b: the Pike VM is selected only for the subset without backrefs,
  // EN: lookaround, and Unicode mode; R-1a serves everything else.
  if (not FHasBackref) and (not FHasLookaround) and
    (not FHasNullableQuant) and (not FUnicode) and (not FUnicodeSets) then
  begin
    try
      FPike := TPikeProgram.Create;
      PikeCompile;
    except
      on E: EPikeTooBig do
      begin
        FPike.Free;
        FPike := nil;
      end;
    end;
  end;
  // ES2015: source/global/ignoreCase/multiline/sticky — accessor-свойства
  // RegExp.prototype; own остаётся только lastIndex. Get переопределён ниже.
  // EN: ES2015: source/global/ignoreCase/multiline/sticky are accessors on
  // EN: RegExp.prototype; only lastIndex is own. Get is overridden below.
  DefineDataProperty('lastIndex', AHeap.NewNumber(0), True, False, False);
end;

destructor TJSRegExp.Destroy;
begin
  if FPike <> nil then
    FPike.Free;
  if FAlt <> nil then
    FAlt.Free;
  if FGroupNames <> nil then
    FGroupNames.Free;
  inherited Destroy;
end;

function TJSRegExp.GroupName(AGroup: Integer): UnicodeString;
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
  if AName = 'lastIndex' then
    Exit(inherited Get(AName));
  if AName = 'source' then
    Exit(Heap.NewString(FSource));
  if AName = 'global' then
    Exit(Heap.NewBoolean(FGlobal));
  if AName = 'ignoreCase' then
    Exit(Heap.NewBoolean(FIgnoreCase));
  if AName = 'multiline' then
    Exit(Heap.NewBoolean(FMultiline));
  if AName = 'sticky' then
    Exit(Heap.NewBoolean(FSticky));
  if AName = 'dotAll' then
    Exit(Heap.NewBoolean(FDotAll));
  if AName = 'hasIndices' then
    Exit(Heap.NewBoolean(FHasIndices));
  if AName = 'unicode' then
    Exit(Heap.NewBoolean(FUnicode and (not FUnicodeSets)));
  if AName = 'unicodeSets' then
    Exit(Heap.NewBoolean(FUnicodeSets));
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

function TJSRegExp.CharEq(A, B: WideChar): Boolean;
begin
  if A = B then
    Exit(True);
  if FIgnoreCase then
    Result := UnicodeLowerCase(A) = UnicodeLowerCase(B)
  else
    Result := False;
end;

function TJSRegExp.CodeCharEq(A, B: LongWord): Boolean;
begin
  if A = B then
    Exit(True);
  if not FIgnoreCase then
    Exit(False);
  if (A <= $FFFF) and (B <= $FFFF) then
    Exit(CharEq(WideChar(A), WideChar(B)));
  Result := False;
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

function TJSRegExp.IsWordChar(C: WideChar): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or
    ((C >= '0') and (C <= '9')) or (C = '_');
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
  I, Units: Integer;
  Code: LongWord;
  S: UnicodeString;
begin
  AEndPos := APos;
  if ANode.Strings <> nil then
  begin
    for I := 0 to ANode.Strings.Count - 1 do
    begin
      S := ANode.Strings.NameAt(I);
      if (APos + Length(S) <= Length(FSubject)) and
        (Copy(FSubject, APos + 1, Length(S)) = S) then
      begin
        AEndPos := APos + Length(S);
        if ANode.Negated then
          Exit(False);
        Exit(True);
      end;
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

function TJSRegExp.PropertyMatch(ANode: TRegNode; C: LongWord): Boolean;
var
  L, U: LongWord;
  S: UnicodeString;
begin
  if ANode.Negated then
    Exit(not JSUnicodeSetHas(ANode.SetId, C));
  Result := JSUnicodeSetHas(ANode.SetId, C);
  if FIgnoreCase and (not Result) and (C <= $FFFF) then
  begin
    S := UnicodeLowerCase(WideChar(C));
    if Length(S) > 0 then
    begin
      L := Ord(S[1]);
      if JSUnicodeSetHas(ANode.SetId, L) then
        Exit(True);
    end;
    S := UnicodeUpperCase(WideChar(C));
    if Length(S) > 0 then
    begin
      U := Ord(S[1]);
      if JSUnicodeSetHas(ANode.SetId, U) then
        Exit(True);
    end;
  end;
end;

function TJSRegExp.CharInClass(ANode: TRegNode; C: LongWord): Boolean;
var
  I: Integer;
  InSet: Boolean;
  R: TRegRange;
  LC, UC: LongWord;
  LTxt, UTxt: UnicodeString;
begin
  InSet := False;
  LC := C;
  UC := C;
  if FIgnoreCase and (C <= $FFFF) then
  begin
    LTxt := UnicodeLowerCase(WideChar(C));
    UTxt := UnicodeUpperCase(WideChar(C));
    if Length(LTxt) > 0 then LC := Ord(LTxt[1]);
    if Length(UTxt) > 0 then UC := Ord(UTxt[1]);
  end;
  for I := 0 to ANode.Ranges.Count - 1 do
  begin
    R := ANode.Ranges.RangeAt(I);
    if ((C >= R.Lo) and (C <= R.Hi)) or
      (FIgnoreCase and (((LC >= R.Lo) and (LC <= R.Hi)) or
        ((UC >= R.Lo) and (UC <= R.Hi)))) then
    begin
      InSet := True;
      Break;
    end;
  end;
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
  I, J, P, Units: Integer;
  Code: LongWord;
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
        if (ANode.GroupIndex < 0) or (ANode.GroupIndex > 200) or
          (not FCaps[ANode.GroupIndex].Valid) then
          Exit(True);
        I := FCaps[ANode.GroupIndex].StartPos;
        J := FCaps[ANode.GroupIndex].EndPos - I;
        if APos + J > Length(FSubject) then
          Exit(False);
        P := APos;
        while I < FCaps[ANode.GroupIndex].EndPos do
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

// Вложенный запуск для lookaround: собственные ContStack/ChoiceStack, общий
// UndoLog. Positive lookahead атомарен; lookbehind перебирает стартовые
// позиции и требует окончания ровно на APos.
// EN: Nested run for lookaround: private ContStack/ChoiceStack, shared UndoLog.
// EN: Positive lookahead is atomic; lookbehind tries candidate starts and
// EN: requires the match to end exactly at APos.
function TJSRegExp.ExecLookaround(ANode: TRegNode; APos: Integer;
  AUndo: TRegUndoList; out AOK: Boolean): Boolean;
var
  Mark, I, DummyEnd: Integer;
begin
  if FLookDepth >= REGEXP_LOOK_DEPTH_LIMIT then
    raise EJSThrow.Create('RangeError: regular expression too complex', nil, 0, 0);
  Inc(FLookDepth);
  try
    Mark := AUndo.Count;
    if ANode.Kind = rnLookahead then
      AOK := ExecProgram(ANode.Child, APos, 0, False, AUndo,
        TObject(1), DummyEnd)
    else
    begin
      AOK := False;
      for I := 0 to APos do
      begin
        if ExecProgram(ANode.Child, I, APos, True, AUndo,
          TObject(1), DummyEnd) then
        begin
          AOK := True;
          Break;
        end;
        UndoRollback(AUndo, Mark);
      end;
    end;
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
  out AEndPos: Integer): Boolean;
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
              CurIndex := C.Index + 1;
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
              CurIndex := 0;
              State := skSeq;
            end
            else
              if not Backtrack then
                Exit(False);
          end;
        skSeq:
          begin
            if CurIndex >= CurSeq.Count then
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
                F.Index := CurIndex + 1;
                State := skAtom;
                CurNode := CurTerm.Atom;
              end;
            end;
          end;
        skQuant:
          begin
            CurFlags := CurrentFlags;
            if CurTerm.Greedy then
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
                Inc(CurIndex);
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
                Inc(CurIndex);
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
                  if TryMatchSimpleAtom(CurNode, CurPos, NextPos) then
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

// Поиск совпадения с AStart: для неглобального regexp перебирает стартовые
// позиции, сбрасывая захваты перед каждой попыткой.
// EN: Search for match from AStart: for non-global regexp iterates start positions, resetting
// EN: captures before each attempt.
function TJSRegExp.ExecAt(const S: UnicodeString; AStart: Integer;
  out AMatchStart, AMatchEnd: Integer): Boolean;
var
  StartPos, EndPos: Integer;
  Undo: TRegUndoList;
begin
  if FPike <> nil then
    Exit(ExecPikeAt(S, AStart, AMatchStart, AMatchEnd));
  FMatchSteps := 0;
  FSubject := S;
  if AStart < 0 then AStart := 0;
  Undo := TRegUndoList.Create;
  try
    // Sticky-режим (ES2015 `y`) не перебирает стартовые позиции: совпадение
    // допускается только ровно с lastIndex.
    // EN: Sticky mode (ES2015 `y`) does not iterate start positions: a match is
    // EN: allowed only exactly at lastIndex.
    if FSticky then
    begin
      if AStart <= Length(S) then
      begin
        ResetCaps;
        Undo.TruncateTo(0);
        if ExecProgram(FAlt, AStart, 0, False, Undo, nil, EndPos) then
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
    for StartPos := AStart to Length(S) do
    begin
      ResetCaps;
      Undo.TruncateTo(0);
      if ExecProgram(FAlt, StartPos, 0, False, Undo, nil, EndPos) then
      begin
        AMatchStart := StartPos;
        AMatchEnd := EndPos;
        FCaps[0].Valid := True;
        FCaps[0].StartPos := StartPos;
        FCaps[0].EndPos := EndPos;
        Exit(True);
      end;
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

function RegExpExecArray(AHeap: TJSHeap; ARegExp: TJSRegExp;
  const S: UnicodeString; out AMatchStart, AMatchEnd: Integer): TJSArray;
var
  I, GS, GE: Integer;
  LI: Double;
  Arr: TJSArray;
  GroupsObj, IndicesGroups: TJSObject;
  IndicesArr, Pair: TJSArray;
  Key: UnicodeString;
begin
  Arr := nil;
  I := 0;
  if ARegExp.Global or ARegExp.Sticky then
  begin
    LI := ARegExp.Get('lastIndex').ToNumber;
    if (LI <> LI) or (LI <= 0) then
      I := 0
    else if LI > Length(S) then
      I := Length(S) + 1
    else
      I := Trunc(LI);
  end;
  if not ARegExp.ExecAt(S, I, AMatchStart, AMatchEnd) then
  begin
    if ARegExp.Global or ARegExp.Sticky then
    begin
      ARegExp.Put('lastIndex', AHeap.NewNumber(0), False);
      ARegExp.LastIndex := 0;
    end;
    Exit(nil);
  end;
  if ARegExp.Global or ARegExp.Sticky then
  begin
    ARegExp.Put('lastIndex', AHeap.NewNumber(AMatchEnd), False);
    ARegExp.LastIndex := AMatchEnd;
  end;
  Arr := AHeap.NewArray(AHeap.ArrayPrototype);
  for I := 0 to ARegExp.GroupCount do
  begin
    GS := ARegExp.GroupStart(I);
    GE := ARegExp.GroupEnd(I);
    if GS < 0 then
      Arr.Put(IntToStr(I), AHeap.Undefined, False)
    else
      Arr.Put(IntToStr(I), AHeap.NewString(Copy(S, GS + 1, GE - GS)), False);
  end;
  Arr.Put('index', AHeap.NewNumber(AMatchStart), False);
  Arr.Put('input', AHeap.NewString(S), False);
  // ES2018 named groups: groups — null-prototype объект; без именованных
  // групп значение undefined, но свойство присутствует.
  // EN: ES2018 named groups: groups is a null-prototype object; without named
  // groups the value is undefined but the property is present.
  if ARegExp.HasNamedGroups then
  begin
    GroupsObj := AHeap.NewObject(nil);
    for I := 1 to ARegExp.GroupCount do
    begin
      Key := ARegExp.GroupName(I);
      if Key = '' then
        Continue;
      GS := ARegExp.GroupStart(I);
      GE := ARegExp.GroupEnd(I);
      if (GroupsObj.GetOwnProperty(Key) = nil) and (GS >= 0) then
        GroupsObj.DefineDataProperty(Key, AHeap.NewString(Copy(S, GS + 1,
          GE - GS)), True, True, True);
    end;
    Arr.DefineDataProperty('groups', GroupsObj, True, True, True);
  end
  else
    Arr.DefineDataProperty('groups', AHeap.Undefined, True, True, True);
  // ES2022 d flag: indices с [start,end] для каждого capture и groups.
  // EN: ES2022 d flag: indices with [start,end] per capture and groups.
  if ARegExp.HasIndices then
  begin
    IndicesArr := AHeap.NewArray(AHeap.ArrayPrototype);
    IndicesGroups := AHeap.NewObject(nil);
    for I := 0 to ARegExp.GroupCount do
    begin
      GS := ARegExp.GroupStart(I);
      GE := ARegExp.GroupEnd(I);
      if GS < 0 then
        IndicesArr.Put(IntToStr(I), AHeap.Undefined, False)
      else
      begin
        Pair := AHeap.NewArray(AHeap.ArrayPrototype);
        Pair.Put('0', AHeap.NewNumber(GS), False);
        Pair.Put('1', AHeap.NewNumber(GE), False);
        Pair.SetLengthValue(AHeap.NewNumber(2));
        IndicesArr.Put(IntToStr(I), Pair, False);
        Key := ARegExp.GroupName(I);
        if (Key <> '') and (IndicesGroups.GetOwnProperty(Key) = nil) then
          IndicesGroups.DefineDataProperty(Key, Pair, True, True, True);
      end;
    end;
    IndicesArr.SetLengthValue(AHeap.NewNumber(ARegExp.GroupCount + 1));
    if ARegExp.HasNamedGroups then
      IndicesArr.DefineDataProperty('groups', IndicesGroups, True, True, True)
    else
      IndicesArr.DefineDataProperty('groups', AHeap.Undefined, True, True, True);
    Arr.DefineDataProperty('indices', IndicesArr, True, True, True);
  end;
  Result := Arr;
end;

// Итератор matchAll: при каждом next() вызывает RegExpExec и обновляет
// lastIndex; пустой матч сдвигает lastIndex на одну кодовую единицу.
// EN: matchAll iterator: calls RegExpExec on each next() and updates
// lastIndex; an empty match advances lastIndex by one code unit.
type
  TJSRegExpStringIterator = class(TJSObject)
  public
    RegExp: TJSRegExp;
    S: UnicodeString;
    Done: Boolean;
    constructor Create(AHeap: TJSHeap; APrototype: TJSObject;
      ARegExp: TJSRegExp; const AString: UnicodeString);
    procedure TraceChildren(AHeap: TJSHeap); override;
  end;

constructor TJSRegExpStringIterator.Create(AHeap: TJSHeap;
  APrototype: TJSObject; ARegExp: TJSRegExp; const AString: UnicodeString);
begin
  inherited Create(AHeap, APrototype, 'RegExp String Iterator');
  RegExp := ARegExp;
  S := AString;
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
  Match: TJSArray;
  MS, ME: Integer;
  Obj: TJSObject;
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
  Match := RegExpExecArray(Iter.Heap, Iter.RegExp, Iter.S, MS, ME);
  if Match = nil then
  begin
    Iter.Done := True;
    Obj.DefineDataProperty('value', Iter.Heap.Undefined, True, True, True);
    Obj.DefineDataProperty('done', Iter.Heap.TrueValue, True, True, True);
    Exit(Obj);
  end;
  if ME = MS then
  begin
    Iter.RegExp.LastIndex := MS + 1;
    Iter.RegExp.Put('lastIndex', Iter.Heap.NewNumber(MS + 1), False);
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

function CreateRegExpStringIterator(AHeap: TJSHeap; ARegExp: TJSRegExp;
  const S: UnicodeString): TJSValue;
var
  Iter: TJSRegExpStringIterator;
begin
  Iter := TJSRegExpStringIterator.Create(AHeap,
    AHeap.RegExpStringIteratorPrototype, ARegExp, S);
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
end;

procedure TRegExpSupport.DefineSymbolMethod(AObject: TJSObject;
  const AName: TJSValue; ACallback: TJSFunctionCallback; ALength: Integer;
  AUserData: Pointer);
begin
  AObject.DefineDataProperty(AName.StringValue,
    FHeap.NewNativeFunction('', ALength, ACallback, AUserData), True, False,
    True);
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
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: RegExp.prototype.source on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewString(TJSRegExp(AThis).Source)
  else
    Result := FHeap.NewString('(?:)');
end;

function TRegExpSupport.ProtoGlobal(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: RegExp.prototype.global on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).Global)
  else
    Result := FHeap.Undefined;
end;

function TRegExpSupport.ProtoIgnoreCase(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.ignoreCase on non-object', nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).IgnoreCase)
  else
    Result := FHeap.Undefined;
end;

function TRegExpSupport.ProtoMultiline(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create(
      'TypeError: RegExp.prototype.multiline on non-object', nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).Multiline)
  else
    Result := FHeap.Undefined;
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
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: RegExp.prototype.dotAll on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).DotAll)
  else
    Result := FHeap.Undefined;
end;

function TRegExpSupport.ProtoHasIndices(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: RegExp.prototype.hasIndices on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).HasIndices)
  else
    Result := FHeap.Undefined;
end;

function TRegExpSupport.ProtoUnicode(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: RegExp.prototype.unicode on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).Unicode)
  else
    Result := FHeap.Undefined;
end;

function TRegExpSupport.ProtoUnicodeSets(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not AThis.IsObject then
    raise EJSThrow.Create('TypeError: RegExp.prototype.unicodeSets on non-object',
      nil, 0, 0);
  if AThis is TJSRegExp then
    Result := FHeap.NewBoolean(TJSRegExp(AThis).UnicodeSets)
  else
    Result := FHeap.Undefined;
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

procedure TRegExpSupport.Setup;
var
  Proto, Ctor: TJSObject;
  Fn: TJSFunction;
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
  DefineSymbolMethod(Proto, FHeap.SymbolMatch, @SymbolStringCallback, 1,
    Pointer(PtrInt(1)));
  DefineSymbolMethod(Proto, FHeap.SymbolReplace, @SymbolStringCallback, 2,
    Pointer(PtrInt(2)));
  DefineSymbolMethod(Proto, FHeap.SymbolSearch, @SymbolStringCallback, 1,
    Pointer(PtrInt(3)));
  DefineSymbolMethod(Proto, FHeap.SymbolSplit, @SymbolStringCallback, 2,
    Pointer(PtrInt(4)));
  DefineSymbolMethod(Proto, FHeap.SymbolMatchAll, @SymbolStringCallback, 1,
    Pointer(PtrInt(5)));
  Fn := FHeap.NewNativeFunction('RegExp', 2, @RegExpConstructor, nil);
  Fn.IsConstructor := True;
  Fn.DefineAccessorProperty(FHeap.SymbolSpecies.StringValue,
    FHeap.NewNativeFunction('get [Symbol.species]', 0,
      @SpeciesGetter, nil), nil, False, True);
  Fn.DefineDataProperty('prototype', Proto, False, False, False);
  Proto.DefineDataProperty('constructor', Fn, True, False, True);
  Fn.DefineDataProperty('escape',
    FHeap.NewNativeFunction('escape', 1, @EscapeCallback, nil),
    True, False, True);
  FGlobal.DefineDataProperty('RegExp', Fn, True, False, True);
end;

function TRegExpSupport.RegExpConstructor(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Pat, Flags: UnicodeString;
  R: TJSRegExp;
begin
  if (AArgs.Count > 0) and (AArgs.ValueAt(0) is TJSRegExp) and
    ((AArgs.Count < 2) or AArgs.ValueAt(1).IsUndefined) then
    Exit(AArgs.ValueAt(0));
  if (AArgs.Count > 0) and (not AArgs.ValueAt(0).IsUndefined) then
    Pat := AArgs.ValueAt(0).ToString
  else
    Pat := '';
  if (AArgs.Count > 1) and (not AArgs.ValueAt(1).IsUndefined) then
    Flags := AArgs.ValueAt(1).ToString
  else
    Flags := '';
  R := CreateRegExp(FHeap, Pat, Flags);
  FHeap.Register(R);
  Result := R;
end;

// ES2025 RegExp.escape: экранирует синтаксис шаблона и control-символы.
// EN: ES2025 RegExp.escape: escapes pattern syntax and control characters.

function TRegExpSupport.SymbolStringCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, M, Sym, Old: TJSValue;
  Args: TJSValueList;
  Name: AnsiString;
begin
  if FHost = nil then
    raise EJSInternalError.Create('RegExp symbol method requires the VM');
  case PtrInt(AUserData) of
    1: begin Name := 'match'; Sym := FHeap.SymbolMatch; end;
    2: begin Name := 'replace'; Sym := FHeap.SymbolReplace; end;
    3: begin Name := 'search'; Sym := FHeap.SymbolSearch; end;
    4: begin Name := 'split'; Sym := FHeap.SymbolSplit; end;
  else
    begin Name := 'matchAll'; Sym := FHeap.SymbolMatchAll; end;
  end;
  M := FHeap.StringPrototype.Get(UnicodeString(Name));
  if not (M is TJSFunction) then
    raise EJSThrow.Create('TypeError: String method is not callable', nil, 0, 0);
  S := AArgs.ValueAt(0);
  Old := FHeap.RegExpPrototype.Get(Sym.StringValue);
  FHeap.RegExpPrototype.DeleteProperty(Sym.StringValue, False);
  try
    Args := TJSValueList.Create;
    try
      Args.AddValue(AThis);
      if (PtrInt(AUserData) = 2) or (PtrInt(AUserData) = 4) then
        if AArgs.Count > 1 then
          Args.AddValue(AArgs.ValueAt(1));
      Result := FHost.CallScriptFunction(TJSFunction(M), S, Args);
    finally
      Args.Free;
    end;
  finally
    FHeap.RegExpPrototype.DefineDataProperty(Sym.StringValue, Old, True, False,
      True);
  end;
end;

function TRegExpSupport.EscapeCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  S, Res: UnicodeString;
  I: Integer;
  C: WideChar;
begin
  if (AArgs <> nil) and (AArgs.Count > 0) then
    S := AArgs.ValueAt(0).ToString
  else
    S := 'undefined';
  Res := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    case C of
      '\', '^', '$', '.', '*', '+', '?', '(', ')', '[', ']', '{', '}',
      '|', '/', '-':
        Res := Res + '\' + C;
    else
      if Ord(C) < $20 then
        Res := Res + '\x' + UnicodeString(IntToHex(Ord(C), 2))
      else
        Res := Res + C;
    end;
  end;
  Result := FHeap.NewString(Res);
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
  Arr: TJSArray;
  MS, ME: Integer;
begin
  if not (AThis is TJSRegExp) then
    raise EJSThrow.Create('TypeError: test on non-regexp', nil, 0, 0);
  if AArgs.Count > 0 then S := AArgs.ValueAt(0).ToString else S := 'undefined';
  Arr := RegExpExecArray(FHeap, TJSRegExp(AThis), S, MS, ME);
  Result := FHeap.NewBoolean(Arr <> nil);
end;

function TRegExpSupport.ToStringCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  if not (AThis is TJSRegExp) then
    raise EJSThrow.Create('TypeError: toString on non-regexp', nil, 0, 0);
  Result := FHeap.NewString('/' + TJSRegExp(AThis).Source + '/' +
    TJSRegExp(AThis).Flags);
end;

end.
