unit jsregex;
{$mode objfpc}{$H+}

{ jsregex — регулярные выражения ECMAScript 5.
  Назначение: разбор шаблона, backtracking-матчер и объект TJSRegExp с
  exec/test/toString, свойствами source/global/ignoreCase/multiline/lastIndex.
  Устройство: шаблон компилируется в дерево alternation/sequence/term/node;
  матчер рекурсивно перебирает варианты, поддерживает классы, группы,
  числовые/именованные backrefs, lookahead, якоря, жадные/ленивые квантификаторы и флаги g/i/m/y (sticky);
  захваты хранятся в фиксированном массиве TRegCaps; простые кванторы
  обходятся итеративно, а глубина/шаги continuation-матчера ограничены
  per-match (RangeError вместо stack overflow).
  Связи: литералы создаёт jsvm через CreateRegExp; строковые match/search/
  replace/split использует jsstdlib.
  EN: Purpose: pattern parser, backtracking matcher, TJSRegExp with exec/test/toString/properties.
  EN: Design: compiles pattern to alt/seq/term/node tree; supports classes/groups/named backrefs/lookahead/
  EN: anchors/greedy-lazy quantifiers and g/i/m/y (sticky) flags; captures in
  EN: fixed TRegCaps. Simple quantifiers use an iterative path; continuation
  EN: depth/steps are per-match capped (RangeError instead of stack overflow).
  EN: Links: literals created by jsvm; string match/search/replace/split used by jsstdlib.

  EN: jsregex — ECMAScript 5 regular expressions.
  Purpose: pattern parsing, backtracking matcher, and TJSRegExp object with
  exec/test/toString and source/global/ignoreCase/multiline/lastIndex properties.
  Design: pattern compiles to an alternation/sequence/term/node tree; matcher
  recursively explores alternatives, supports classes, groups, backrefs, lookahead,
  anchors, greedy/lazy quantifiers, and g/i/m flags; captures are stored in a
  fixed TRegCaps array (up to 31 groups).
  Links: literals are created by jsvm via CreateRegExp; string match/search/replace/
  split is used by jsstdlib. }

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

  TRegCont = class
  public
    FRegExp: TJSRegExp;
    constructor Create(ARegExp: TJSRegExp);
    function Run(APos: Integer): Boolean; virtual; abstract;
  end;

  TRegCap = packed record
    Valid: Boolean;
    StartPos: Int32;
    EndPos: Int32;
  end;

  TRegCaps = array[0..200] of TRegCap;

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
    FMatchDepth: Int64;
    FMatchSteps: Int64;
    procedure ResetCaps;
    function MatchAlt(AAlt: TRegAlternation; APos: Integer;
      out AEndPos: Integer): Boolean;
    function MatchSeq(ASeq: TRegSequence; AIndex, APos: Integer;
      out AEndPos: Integer): Boolean;
    function TryQuant(ASeq: TRegSequence; AIndex: Integer; ATerm: TRegTerm;
      APos, ACount: Integer; out AEndPos: Integer): Boolean;
    function MatchAtom(ANode: TRegNode; APos: Integer;
      out AEndPos: Integer): Boolean;
    function MatchAltCont(AAlt: TRegAlternation; APos: Integer;
      ACont: TRegCont): Boolean;
    function MatchSeqCont(ASeq: TRegSequence; AIndex, APos: Integer;
      ACont: TRegCont): Boolean;
    function MatchQuantCont(ASeq: TRegSequence; AIndex: Integer;
      ATerm: TRegTerm; APos, ACount: Integer; ACont: TRegCont): Boolean;
    function MatchAtomCont(ANode: TRegNode; APos: Integer;
      ACont: TRegCont): Boolean;
    procedure ClearCapsInAlt(AAlt: TRegAlternation);
    procedure ClearCapsInSeq(ASeq: TRegSequence);
    procedure ClearCapsInNode(ANode: TRegNode);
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
    function RunCont(ACont: TRegCont; APos: Integer): Boolean;
    function CurrentDepthLimit: Int64;
    procedure EnterOldRecursion;
    procedure LeaveOldRecursion;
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

type
  TRegFinalCont = class(TRegCont)
  public
    EndPos: Integer;
    function Run(APos: Integer): Boolean; override;
  end;

  TRegAcceptCont = class(TRegCont)
  public
    function Run(APos: Integer): Boolean; override;
  end;

  TRegSeqCont = class(TRegCont)
  public
    Sequence: TRegSequence;
    Index: Integer;
    Outer: TRegCont;
    constructor Create(ARegExp: TJSRegExp; ASequence: TRegSequence;
      AIndex: Integer; AOuter: TRegCont);
    function Run(APos: Integer): Boolean; override;
  end;

  TRegGroupCont = class(TRegCont)
  public
    GroupIndex: Integer;
    StartPos: Integer;
    Outer: TRegCont;
    constructor Create(ARegExp: TJSRegExp; AGroupIndex, AStartPos: Integer;
      AOuter: TRegCont);
    function Run(APos: Integer): Boolean; override;
  end;

  TRegQuantCont = class(TRegCont)
  public
    Sequence: TRegSequence;
    Index: Integer;
    Term: TRegTerm;
    PrevPos: Integer;
    Count: Integer;
    Outer: TRegCont;
    constructor Create(ARegExp: TJSRegExp; ASequence: TRegSequence;
      AIndex: Integer; ATerm: TRegTerm; APrevPos, ACount: Integer;
      AOuter: TRegCont);
    function Run(APos: Integer): Boolean; override;
  end;

  TRegLookCont = class(TRegCont)
  public
    StartPos: Integer;
    Outer: TRegCont;
    constructor Create(ARegExp: TJSRegExp; AStartPos: Integer;
      AOuter: TRegCont);
    function Run(APos: Integer): Boolean; override;
  end;

constructor TRegCont.Create(ARegExp: TJSRegExp);
begin
  inherited Create;
  FRegExp := ARegExp;
end;

// Continuation recursion guard: depth capped so the native stack cannot
// overflow; exceeding it throws a catchable RangeError.
// Для длинных subject лимит ниже: нативный стек не должен переполниться.
// EN: For long subjects the limit is lower so the native stack cannot overflow.
function TJSRegExp.CurrentDepthLimit: Int64;
begin
  if Length(FSubject) > 2000 then
    Result := 512
  else
    Result := 2400;
end;

function TJSRegExp.RunCont(ACont: TRegCont; APos: Integer): Boolean;
begin
  Inc(FMatchDepth);
  Inc(FMatchSteps);
  try
    if FMatchDepth > CurrentDepthLimit then
      raise EJSThrow.Create('RangeError: regular expression too complex', nil, 0, 0);
    if FMatchSteps > 100000000 then
      raise EJSThrow.Create('RangeError: regular expression too complex', nil, 0, 0);
    Result := ACont.Run(APos);
  finally
    Dec(FMatchDepth);
  end;
end;

procedure TJSRegExp.EnterOldRecursion;
begin
  Inc(FMatchDepth);
  Inc(FMatchSteps);
  if FMatchDepth > CurrentDepthLimit then
    raise EJSThrow.Create('RangeError: regular expression too complex', nil, 0, 0);
  if FMatchSteps > 100000000 then
    raise EJSThrow.Create('RangeError: regular expression too complex', nil, 0, 0);
end;

procedure TJSRegExp.LeaveOldRecursion;
begin
  Dec(FMatchDepth);
end;

function TRegFinalCont.Run(APos: Integer): Boolean;
begin
  EndPos := APos;
  Result := True;
end;

function TRegAcceptCont.Run(APos: Integer): Boolean;
begin
  Result := True;
end;

constructor TRegSeqCont.Create(ARegExp: TJSRegExp; ASequence: TRegSequence;
  AIndex: Integer; AOuter: TRegCont);
begin
  inherited Create(ARegExp);
  Sequence := ASequence;
  Index := AIndex;
  Outer := AOuter;
end;

function TRegSeqCont.Run(APos: Integer): Boolean;
begin
  Result := FRegExp.MatchSeqCont(Sequence, Index, APos, Outer);
end;

constructor TRegGroupCont.Create(ARegExp: TJSRegExp;
  AGroupIndex, AStartPos: Integer; AOuter: TRegCont);
begin
  inherited Create(ARegExp);
  GroupIndex := AGroupIndex;
  StartPos := AStartPos;
  Outer := AOuter;
end;

function TRegGroupCont.Run(APos: Integer): Boolean;
begin
  if GroupIndex > 0 then
  begin
    FRegExp.FCaps[GroupIndex].Valid := True;
    FRegExp.FCaps[GroupIndex].StartPos := StartPos;
    FRegExp.FCaps[GroupIndex].EndPos := APos;
  end;
  Result := FRegExp.RunCont(Outer, APos);
end;

constructor TRegQuantCont.Create(ARegExp: TJSRegExp;
  ASequence: TRegSequence; AIndex: Integer; ATerm: TRegTerm;
  APrevPos, ACount: Integer; AOuter: TRegCont);
begin
  inherited Create(ARegExp);
  Sequence := ASequence;
  Index := AIndex;
  Term := ATerm;
  PrevPos := APrevPos;
  Count := ACount;
  Outer := AOuter;
end;

// Zero-length атом не повторяем сверх Min: это защищает от бесконечности и
// соответствует поведению `(a?)*` (лишние пустые захваты не создаются).
// EN: Zero-length atom is not repeated beyond Min: protects from infinite loop and matches `(a?)*`
// EN: behavior (extra empty captures are not created).
function TRegQuantCont.Run(APos: Integer): Boolean;
begin
  if APos = PrevPos then
  begin
    if Count > Term.Min then
      Exit(False);
    Result := FRegExp.MatchQuantCont(Sequence, Index, Term, APos, Count, Outer);
  end
  else
    Result := FRegExp.MatchQuantCont(Sequence, Index, Term, APos, Count, Outer);
end;

constructor TRegLookCont.Create(ARegExp: TJSRegExp; AStartPos: Integer;
  AOuter: TRegCont);
begin
  inherited Create(ARegExp);
  StartPos := AStartPos;
  Outer := AOuter;
end;

// Positive lookahead: inner captures сохраняются, но outer продолжает с
// исходной позиции.
// EN: Positive lookahead: inner captures are preserved, but outer continues from original position.
function TRegLookCont.Run(APos: Integer): Boolean;
begin
  Result := FRegExp.RunCont(Outer, StartPos);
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
  // ES2015: source/global/ignoreCase/multiline/sticky — accessor-свойства
  // RegExp.prototype; own остаётся только lastIndex. Get переопределён ниже.
  // EN: ES2015: source/global/ignoreCase/multiline/sticky are accessors on
  // EN: RegExp.prototype; only lastIndex is own. Get is overridden below.
  DefineDataProperty('lastIndex', AHeap.NewNumber(0), True, False, False);
end;

destructor TJSRegExp.Destroy;
begin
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

// Сравнение кодовых единиц с учётом ignoreCase; Unicode case folding ограничен
// ASCII (см. §22).
// EN: Code-unit comparison with ignoreCase; Unicode case folding is limited to ASCII (see §22).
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
// EN: not leave garbage.
function TJSRegExp.MatchAtom(ANode: TRegNode; APos: Integer;
  out AEndPos: Integer): Boolean;
var
  C, C2: WideChar;
  I, J: Integer;
  Saved: TRegCaps;
  Dummy: Integer;
  Code: LongWord;
  Units: Integer;
  OldI, OldM, OldS: Boolean;
  OK: Boolean;
begin
  AEndPos := APos;
  case ANode.Kind of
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
          (FDotAll or (Code > $FFFF) or
           (not IsLineTerm(WideChar(Code)))) then
        begin
          AEndPos := APos + Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnClass:
      begin
        if MatchClass(ANode, APos, AEndPos) then
          Exit(True);
        Exit(False);
      end;
    rnProperty:
      begin
        if SubjectAt(APos, Code, Units) and
          PropertyMatch(ANode, Code) then
        begin
          AEndPos := APos + Units;
          Exit(True);
        end;
        Exit(False);
      end;
    rnStart:
      begin
        if (APos = 0) or (FMultiline and (APos > 0) and
          IsLineTerm(FSubject[APos])) then
          Exit(True);
        Exit(False);
      end;
    rnEnd:
      begin
        if (APos = Length(FSubject)) or (FMultiline and (APos < Length(FSubject)) and
          IsLineTerm(FSubject[APos + 1])) then
          Exit(True);
        Exit(False);
      end;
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
    rnGroup:
      begin
        Saved := FCaps;
        OldI := FIgnoreCase;
        OldM := FMultiline;
        OldS := FDotAll;
        if (ANode.ModAdd and 1) <> 0 then FIgnoreCase := True;
        if (ANode.ModRemove and 1) <> 0 then FIgnoreCase := False;
        if (ANode.ModAdd and 2) <> 0 then FMultiline := True;
        if (ANode.ModRemove and 2) <> 0 then FMultiline := False;
        if (ANode.ModAdd and 4) <> 0 then FDotAll := True;
        if (ANode.ModRemove and 4) <> 0 then FDotAll := False;
        try
        if MatchAlt(ANode.Child, APos, AEndPos) then
        begin
          if ANode.GroupIndex > 0 then
          begin
            FCaps[ANode.GroupIndex].Valid := True;
            FCaps[ANode.GroupIndex].StartPos := APos;
            FCaps[ANode.GroupIndex].EndPos := AEndPos;
          end;
          Exit(True);
        end;
        finally
          FIgnoreCase := OldI;
          FMultiline := OldM;
          FDotAll := OldS;
        end;
        FCaps := Saved;
        AEndPos := APos;
        Exit(False);
      end;
    rnBackref:
      begin
        if not FCaps[ANode.GroupIndex].Valid then
          Exit(APos = APos);
        I := FCaps[ANode.GroupIndex].StartPos;
        J := FCaps[ANode.GroupIndex].EndPos - I;
        if APos + J > Length(FSubject) then
          Exit(False);
        while I < FCaps[ANode.GroupIndex].EndPos do
        begin
          if not CharEq(FSubject[I + 1], FSubject[APos + 1]) then
            Exit(False);
          Inc(I);
          Inc(APos);
        end;
        AEndPos := APos;
        Exit(True);
      end;
    rnLookbehind:
      begin
        Saved := FCaps;
        OK := False;
        for I := 0 to APos do
          if MatchAlt(ANode.Child, I, Dummy) and (Dummy = APos) then
          begin
            OK := True;
            Break;
          end;
        if ANode.LookNegative then
        begin
          FCaps := Saved;
          Exit(not OK);
        end;
        if not OK then
          FCaps := Saved;
        Exit(OK);
      end;
    rnLookahead:
      begin
        Saved := FCaps;
        OK := MatchAlt(ANode.Child, APos, Dummy);
        if ANode.LookNegative then
        begin
          FCaps := Saved;
          Exit(not OK);
        end;
        if not OK then
          FCaps := Saved;
        Exit(OK);
      end;
  else
    Result := True;
  end;
end;

// Рекурсивное сопоставление последовательности; терм без квантора просто
// передаёт позицию следующему.
// EN: Recursive sequence matching; a term without quantifier simply passes position to next.
function TJSRegExp.MatchSeq(ASeq: TRegSequence; AIndex, APos: Integer;
  out AEndPos: Integer): Boolean;
var
  Term: TRegTerm;
  P1: Integer;
begin
  if AIndex >= ASeq.Count then
  begin
    AEndPos := APos;
    Exit(True);
  end;
  Term := ASeq.TermAt(AIndex);
  if not Term.HasQuant then
  begin
    if MatchAtom(Term.Atom, APos, P1) then
      Exit(MatchSeq(ASeq, AIndex + 1, P1, AEndPos));
    AEndPos := APos;
    Exit(False);
  end;
  Result := TryQuant(ASeq, AIndex, Term, APos, 0, AEndPos);
end;

// Backtracking для жадных/ленивых кванторов: сначала пытается набрать/не
// набрать повторения, затем продолжить последовательность.
// EN: Backtracking for greedy/lazy quantifiers: first try to consume/not consume repetitions, then
// EN: continue sequence.
function TJSRegExp.TryQuant(ASeq: TRegSequence; AIndex: Integer;
  ATerm: TRegTerm; APos, ACount: Integer; out AEndPos: Integer): Boolean;
var
  Saved: TRegCaps;
  P1: Integer;
begin
  if ATerm.Greedy then
  begin
    if (ATerm.Max < 0) or (ACount < ATerm.Max) then
    begin
      Saved := FCaps;
      if MatchAtom(ATerm.Atom, APos, P1) and
        ((P1 <> APos) or (ACount = 0)) then
      begin
        EnterOldRecursion;
        try
          if TryQuant(ASeq, AIndex, ATerm, P1, ACount + 1, AEndPos) then
            Exit(True);
        finally
          LeaveOldRecursion;
        end;
      end;
      FCaps := Saved;
    end;
    if ACount >= ATerm.Min then
      Exit(MatchSeq(ASeq, AIndex + 1, APos, AEndPos));
  end
  else
  begin
    if ACount >= ATerm.Min then
      if MatchSeq(ASeq, AIndex + 1, APos, AEndPos) then
        Exit(True);
    if (ATerm.Max < 0) or (ACount < ATerm.Max) then
    begin
      Saved := FCaps;
      if MatchAtom(ATerm.Atom, APos, P1) and
        ((P1 <> APos) or (ACount = 0)) then
      begin
        EnterOldRecursion;
        try
          if TryQuant(ASeq, AIndex, ATerm, P1, ACount + 1, AEndPos) then
            Exit(True);
        finally
          LeaveOldRecursion;
        end;
      end;
      FCaps := Saved;
    end;
  end;
  AEndPos := APos;
  Result := False;
end;

// Continuation-passing matcher: каждый узел получает продолжение остатка
// pattern и пробует варианты до тех пор, пока continuation не согласится.
// Сбрасывает captures, принадлежащие атому quantifier-а, перед каждой
// повторной попыткой: иначе `((a)|b)+` сохраняет group2 от предыдущей итерации.
// EN: Continuation-passing matcher: each node receives continuation of remaining
// EN: pattern and tries alternatives until continuation agrees. Resets captures
// EN: belonging to quantifier atom before each retry: otherwise `((a)|b)+`
// EN: keeps group2 from previous iteration.
procedure TJSRegExp.ClearCapsInNode(ANode: TRegNode);
var
  I: Integer;
begin
  if ANode = nil then
    Exit;
  // Backreference хранит номер группы, но не должен сбрасывать её capture.
  // EN: Backreference stores group number but must not reset its capture.
  if (ANode.Kind = rnGroup) and (ANode.GroupIndex > 0) then
  begin
    FCaps[ANode.GroupIndex].Valid := False;
    FCaps[ANode.GroupIndex].StartPos := -1;
    FCaps[ANode.GroupIndex].EndPos := -1;
  end;
  if ANode.Child <> nil then
    ClearCapsInAlt(ANode.Child);
end;

procedure TJSRegExp.ClearCapsInSeq(ASeq: TRegSequence);
var
  I: Integer;
begin
  for I := 0 to ASeq.Count - 1 do
    ClearCapsInNode(ASeq.TermAt(I).Atom);
end;

procedure TJSRegExp.ClearCapsInAlt(AAlt: TRegAlternation);
var
  I: Integer;
begin
  for I := 0 to AAlt.Count - 1 do
    ClearCapsInSeq(AAlt.SeqAt(I));
end;

function TJSRegExp.MatchAltCont(AAlt: TRegAlternation; APos: Integer;
  ACont: TRegCont): Boolean;
var
  I: Integer;
  Saved: TRegCaps;
begin
  for I := 0 to AAlt.Count - 1 do
  begin
    Saved := FCaps;
    if MatchSeqCont(AAlt.SeqAt(I), 0, APos, ACont) then
      Exit(True);
    FCaps := Saved;
  end;
  Result := False;
end;

function TJSRegExp.MatchSeqCont(ASeq: TRegSequence; AIndex, APos: Integer;
  ACont: TRegCont): Boolean;
var
  Term: TRegTerm;
  Cont: TRegSeqCont;
begin
  if AIndex >= ASeq.Count then
    Exit(RunCont(ACont, APos));
  Term := ASeq.TermAt(AIndex);
  if not Term.HasQuant then
  begin
    Cont := TRegSeqCont.Create(Self, ASeq, AIndex + 1, ACont);
    try
      Result := MatchAtomCont(Term.Atom, APos, Cont);
    finally
      Cont.Free;
    end;
    Exit;
  end;
  Result := MatchQuantCont(ASeq, AIndex, Term, APos, 0, ACont);
end;

function TJSRegExp.MatchQuantCont(ASeq: TRegSequence; AIndex: Integer;
  ATerm: TRegTerm; APos, ACount: Integer; ACont: TRegCont): Boolean;
var
  Cont: TRegQuantCont;
  SeqCont: TRegSeqCont;
  Saved: TRegCaps;
  P, Q, Cnt, I: Integer;
  PosList: TList;
begin
  // Быстрый итеративный путь для простых атомов (char/any/class/property):
  // не углубляет continuation-стек на длинных subject.
  // EN: Fast iterative path for simple atoms (char/any/class/property): does
  // EN: not deepen the continuation stack on long subjects.
  if (ACount = 0) and
    (ATerm.Atom.Kind in [rnChar, rnAny, rnClass, rnProperty]) then
  begin
    PosList := TList.Create;
    try
      P := APos;
      Cnt := 0;
      while (ATerm.Max < 0) or (Cnt < ATerm.Max) do
      begin
        if not MatchAtom(ATerm.Atom, P, Q) or (Q = P) then
          Break;
        PosList.Add(Pointer(PtrInt(Q)));
        Inc(Cnt);
        P := Q;
      end;
      SeqCont := TRegSeqCont.Create(Self, ASeq, AIndex + 1, ACont);
      try
        if ATerm.Greedy then
        begin
          if Cnt >= ATerm.Min then
            for I := Cnt downto ATerm.Min do
            begin
              if I = 0 then
                P := APos
              else
                P := Integer(PosList[I - 1]);
              if RunCont(SeqCont, P) then
                Exit(True);
            end;
        end
        else if Cnt >= ATerm.Min then
          for I := ATerm.Min to Cnt do
          begin
            if I = 0 then
              P := APos
            else
              P := Integer(PosList[I - 1]);
            if RunCont(SeqCont, P) then
              Exit(True);
          end;
      finally
        SeqCont.Free;
      end;
      Result := False;
      Exit;
    finally
      PosList.Free;
    end;
  end;
  if ATerm.Greedy then
  begin
    if (ATerm.Max < 0) or (ACount < ATerm.Max) then
    begin
      Saved := FCaps;
      Cont := TRegQuantCont.Create(Self, ASeq, AIndex, ATerm, APos,
        ACount + 1, ACont);
      try
        ClearCapsInNode(ATerm.Atom);
        if MatchAtomCont(ATerm.Atom, APos, Cont) then
          Exit(True);
      finally
        Cont.Free;
      end;
      FCaps := Saved;
    end;
    if ACount >= ATerm.Min then
      Exit(MatchSeqCont(ASeq, AIndex + 1, APos, ACont));
  end
  else
  begin
    if ACount >= ATerm.Min then
      if MatchSeqCont(ASeq, AIndex + 1, APos, ACont) then
        Exit(True);
    if (ATerm.Max < 0) or (ACount < ATerm.Max) then
    begin
      Saved := FCaps;
      Cont := TRegQuantCont.Create(Self, ASeq, AIndex, ATerm, APos,
        ACount + 1, ACont);
      try
        ClearCapsInNode(ATerm.Atom);
        if MatchAtomCont(ATerm.Atom, APos, Cont) then
          Exit(True);
      finally
        Cont.Free;
      end;
      FCaps := Saved;
    end;
  end;
  Result := False;
end;

function TJSRegExp.MatchAtomCont(ANode: TRegNode; APos: Integer;
  ACont: TRegCont): Boolean;
var
  Saved: TRegCaps;
  ChildCont: TRegGroupCont;
  LookCont: TRegLookCont;
  Accept: TRegAcceptCont;
  C, C2: WideChar;
  I, J, P, Dummy, Units: Integer;
  Code: LongWord;
  OldI, OldM, OldS: Boolean;
  OK: Boolean;
begin
  case ANode.Kind of
    rnEmpty:
      Result := RunCont(ACont, APos);
    rnChar:
      begin
        if SubjectAt(APos, Code, Units) and CodeCharEq(Code, ANode.Code) then
          Result := RunCont(ACont, APos + Units)
        else
          Result := False;
      end;
    rnAny:
      begin
        if SubjectAt(APos, Code, Units) and
          (FDotAll or (Code > $FFFF) or
           (not IsLineTerm(WideChar(Code)))) then
          Result := RunCont(ACont, APos + Units)
        else
          Result := False;
      end;
    rnClass:
      begin
        if MatchClass(ANode, APos, P) then
          Result := RunCont(ACont, P)
        else
          Result := False;
      end;
    rnProperty:
      begin
        if SubjectAt(APos, Code, Units) and
          PropertyMatch(ANode, Code) then
          Result := RunCont(ACont, APos + Units)
        else
          Result := False;
      end;
    rnStart:
      begin
        if (APos = 0) or (FMultiline and (APos > 0) and
          IsLineTerm(FSubject[APos])) then
          Result := RunCont(ACont, APos)
        else
          Result := False;
      end;
    rnEnd:
      begin
        if (APos = Length(FSubject)) or (FMultiline and
          (APos < Length(FSubject)) and IsLineTerm(FSubject[APos + 1])) then
          Result := RunCont(ACont, APos)
        else
          Result := False;
      end;
    rnWordBoundary, rnNotWordBoundary:
      begin
        OK := False;
        if APos > 0 then OK := IsWordChar(FSubject[APos]);
        if APos < Length(FSubject) then
          OK := OK xor IsWordChar(FSubject[APos + 1]);
        if ANode.Kind = rnNotWordBoundary then
          OK := not OK;
        if OK then
          Result := RunCont(ACont, APos)
        else
          Result := False;
      end;
    rnGroup:
      begin
        Saved := FCaps;
        OldI := FIgnoreCase;
        OldM := FMultiline;
        OldS := FDotAll;
        if (ANode.ModAdd and 1) <> 0 then FIgnoreCase := True;
        if (ANode.ModRemove and 1) <> 0 then FIgnoreCase := False;
        if (ANode.ModAdd and 2) <> 0 then FMultiline := True;
        if (ANode.ModRemove and 2) <> 0 then FMultiline := False;
        if (ANode.ModAdd and 4) <> 0 then FDotAll := True;
        if (ANode.ModRemove and 4) <> 0 then FDotAll := False;
        ChildCont := TRegGroupCont.Create(Self, ANode.GroupIndex, APos, ACont);
        try
          Result := MatchAltCont(ANode.Child, APos, ChildCont);
        finally
          ChildCont.Free;
          FIgnoreCase := OldI;
          FMultiline := OldM;
          FDotAll := OldS;
        end;
        if not Result then
          FCaps := Saved;
      end;
    rnBackref:
      begin
        if (ANode.GroupIndex < 0) or (ANode.GroupIndex > 200) or
          (not FCaps[ANode.GroupIndex].Valid) then
          Exit(RunCont(ACont, APos));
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
        Result := RunCont(ACont, P);
      end;
    rnLookbehind:
      begin
        Saved := FCaps;
        OK := False;
        for I := 0 to APos do
          if MatchAlt(ANode.Child, I, Dummy) and (Dummy = APos) then
          begin
            OK := True;
            Break;
          end;
        if ANode.LookNegative then
        begin
          FCaps := Saved;
          if OK then
            Result := False
          else
            Result := RunCont(ACont, APos);
        end
        else
        begin
          if not OK then
            FCaps := Saved;
          if OK then
            Result := RunCont(ACont, APos)
          else
            Result := False;
        end;
      end;
    rnLookahead:
      begin
        Saved := FCaps;
        if ANode.LookNegative then
        begin
          Accept := TRegAcceptCont.Create(Self);
          try
            OK := MatchAltCont(ANode.Child, APos, Accept);
          finally
            Accept.Free;
          end;
          FCaps := Saved;
          if OK then
            Result := False
          else
            Result := RunCont(ACont, APos);
        end
        else
        begin
          // Positive lookahead атомарен: внутренние альтернативы не
          // пересматриваются, если внешний continuation не сработал.
          // EN: Positive lookahead is atomic: inner alternatives are not retried if outer continuation failed.
          Accept := TRegAcceptCont.Create(Self);
          try
            OK := MatchAltCont(ANode.Child, APos, Accept);
          finally
            Accept.Free;
          end;
          if not OK then
          begin
            FCaps := Saved;
            Result := False;
          end
          else
            Result := RunCont(ACont, APos);
        end;
      end;
  else
    Result := RunCont(ACont, APos);
  end;
end;

// Перебор альтернатив с восстановлением захватов при неудаче ветви.
// EN: Iterate alternatives restoring captures on branch failure.
function TJSRegExp.MatchAlt(AAlt: TRegAlternation; APos: Integer;
  out AEndPos: Integer): Boolean;
var
  I: Integer;
  Saved: TRegCaps;
begin
  for I := 0 to AAlt.Count - 1 do
  begin
    Saved := FCaps;
    if MatchSeq(AAlt.SeqAt(I), 0, APos, AEndPos) then
      Exit(True);
    FCaps := Saved;
  end;
  AEndPos := APos;
  Result := False;
end;

// Поиск совпадения с AStart: для неглобального regexp перебирает стартовые
// позиции, сбрасывая захваты перед каждой попыткой.
// EN: Search for match from AStart: for non-global regexp iterates start positions, resetting
// EN: captures before each attempt.
function TJSRegExp.ExecAt(const S: UnicodeString; AStart: Integer;
  out AMatchStart, AMatchEnd: Integer): Boolean;
var
  StartPos: Integer;
  Final: TRegFinalCont;
begin
  FMatchDepth := 0;
  FMatchSteps := 0;
  FSubject := S;
  if AStart < 0 then AStart := 0;
  // Sticky-режим (ES2015 `y`) не перебирает стартовые позиции: совпадение
  // допускается только ровно с lastIndex.
  // EN: Sticky mode (ES2015 `y`) does not iterate start positions: a match is
  // EN: allowed only exactly at lastIndex.
  if FSticky then
  begin
    if AStart <= Length(S) then
    begin
      ResetCaps;
      Final := TRegFinalCont.Create(Self);
      try
        if MatchAltCont(FAlt, AStart, Final) then
        begin
          AMatchStart := AStart;
          AMatchEnd := Final.EndPos;
          FCaps[0].Valid := True;
          FCaps[0].StartPos := AStart;
          FCaps[0].EndPos := Final.EndPos;
          Exit(True);
        end;
      finally
        Final.Free;
      end;
    end;
    AMatchStart := -1;
    AMatchEnd := -1;
    Exit(False);
  end;
  for StartPos := AStart to Length(S) do
  begin
    ResetCaps;
    Final := TRegFinalCont.Create(Self);
    try
      if MatchAltCont(FAlt, StartPos, Final) then
      begin
        AMatchStart := StartPos;
        AMatchEnd := Final.EndPos;
        FCaps[0].Valid := True;
        FCaps[0].StartPos := StartPos;
        FCaps[0].EndPos := Final.EndPos;
        Exit(True);
      end;
    finally
      Final.Free;
    end;
  end;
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
