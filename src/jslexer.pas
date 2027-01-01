unit jslexer;
{$mode objfpc}{$H+}

{ jslexer — лексер ECMAScript 5.1.
  Назначение: превращает UTF-16 исходник в поток токенов (числа, строки,
  идентификаторы, ключевые слова, пунктуаторы, regexp-литералы, EOF).
  Устройство: ручной сканер с позицией/строкой/колонкой, пропуском комментариев
  и Unicode-пробелов; таблица ключевых слов создаётся на экземпляр лексера
  (нет глобального изменяемого состояния); regexp-литерал распознаётся по
  контексту FRegexAllowed, парсер может пересканировать токен через RescanRegExp;
  флаг NewlineBefore используется для ASI. Поддерживаются ES2015-литералы
  0b/0o, code point escapes \u{...} (в строках и идентификаторах), пунктуатор ** и BigInt-суффикс `n`;
  ES2019–ES2021: numeric separators `_`, `??`/`??=`/`?.`, `||=`/`&&=` и
  hashbang в позиции 0; ранние ошибки inline-модификаторов regexp-литерала
  (`ValidateRegExpModifiers`). Идентификаторы без escape проверяются по
  Unicode-таблицам ID_Start/ID_Continue (с допуском ещё не назначенных
  кодпойнтов новее Unicode 15.1); строки учитывают NonOctalDecimalEscapeSequence
  `\8`/`\9` и ограничение цифр LegacyOctalEscapeSequence; шаблоны отвергают
  legacy octal и `\8`/`\9` (кроме `\0` без следующей цифры) и сохраняют
  TV/TRV для CR/CRLF/LS/PS; invalid template escapes помечаются флагом токена
  (SyntaxError для untagged и cooked=undefined для tagged решает парсер);
  Script/Module goal передаётся в Create: в Script goal распознаются Annex B
  HTML-комментарии `<!--` (в любой позиции) и `-->` (в начале ввода/строки или
  после MultiLineComment с LineTerminator, включая U+2028/U+2029), в Module
  goal они отвергаются; после `yield` лексер не считает `/` началом regexp
  (парсер пересканирует его в позиции выражения). Частично созданный токен
  освобождается при лексической ошибке сканирования/пересканирования.
  Сканеры строк, шаблонов, regexp и идентификаторов накапливают содержимое в
  локальном буфере UnicodeString с удвоением ёмкости и копированием непрерывных
  сегментов источника, поэтому длинные литералы обрабатываются за O(N).
  Связи: токены потребляет jsparser; ошибки — EJSSyntaxError.
  EN: Purpose: tokenize UTF-16 source (numbers/strings/idents/keywords/punctuators/regex/EOF).
  EN: Design: manual scanner with position tracking, comments/unicode whitespace skipping,
  EN: per-instance keyword table, regex rescanning via context, NewlineBefore for ASI.
  EN: Supports ES2019–ES2021 numeric separators, `??`/`??=`/`?.`, `||=`/`&&=`
  EN: and a position-0 hashbang; validates inline regexp modifiers early.
  EN: Non-escaped identifiers use Unicode ID_Start/ID_Continue tables (accepting
  EN: code points not yet assigned in Unicode 15.1); strings handle `\8`/`\9` and
  EN: LegacyOctalEscapeSequence digit limits; templates reject legacy octal and
  EN: `\8`/`\9` (except `\0` without a following digit) and preserve TV/TRV
  EN: for CR/CRLF/LS/PS; invalid template escapes are flagged on the token (the
  EN: parser raises SyntaxError for untagged and marks cooked undefined for
  EN: tagged templates); Script/Module goal is passed to Create: Script goal
  EN: recognizes Annex B HTML comments `<!--` (any position) and `-->` (start
  EN: of input/line or after a MultiLineComment with a LineTerminator, including
  EN: U+2028/U+2029), while Module goal rejects them; `/` after `yield` is not
  EN: scanned as regexp (the parser rescans in expression position).
  EN: String/template/regexp/identifier scanners accumulate into a local
  EN: UnicodeString buffer with doubled capacity and contiguous source-segment
  EN: copies, so long literals are processed in O(N).
  EN: Links: consumed by jsparser; errors are EJSSyntaxError.

  EN: jslexer — ECMAScript 5.1 lexer.
  Purpose: turns UTF-16 source into a token stream (numbers, strings, identifiers,
  keywords, punctuators, regexp literals, EOF).
  Design: hand-written scanner with position/line/column, skipping comments and
  Unicode whitespace; keyword table is created per lexer instance (no mutable
  global state); regexp literal is recognized by FRegexAllowed context, parser may
  rescan a token via RescanRegExp; NewlineBefore flag is used for ASI.
  Links: tokens are consumed by jsparser; errors are EJSSyntaxError. }

interface

uses
  SysUtils, Classes, Math, jsunicode;

type
  TTokenKind = (tkEOF, tkIdentifier, tkKeyword, tkNumber, tkString,
    tkRegExp, tkPunctuator, tkTemplateHead, tkTemplateMiddle, tkTemplateTail,
    tkNoSubTemplate);

  TToken = class
  public
    Kind: TTokenKind;
    Text: UnicodeString;
    StringValue: UnicodeString;
    NumberValue: Double;
    RegExpPattern: UnicodeString;
    RegExpFlags: UnicodeString;
    IsLegacyOctal: Boolean;
    IsBigInt: Boolean;
    HasEscape: Boolean;
    HasOctalEscape: Boolean;
    HasInvalidTemplateEscape: Boolean;
    StartIndex: Integer;
    EndIndex: Integer;
    StartLine: Integer;
    StartColumn: Integer;
    NewlineBefore: Boolean;
    Line: Integer;
    Column: Integer;
  end;

  TTokenList = class(TList)
  public
    function TokenAt(AIndex: Integer): TToken;
    procedure AddToken(AToken: TToken);
    procedure ClearTokens;
  end;

  EJSSyntaxError = class(Exception)
  private
    FLine: Integer;
    FColumn: Integer;
    FSourceName: UnicodeString;
  public
    constructor Create(const AMessage: AnsiString; ALine, AColumn: Integer;
      const ASourceName: UnicodeString); overload;
    property Line: Integer read FLine;
    property Column: Integer read FColumn;
    property SourceName: UnicodeString read FSourceName;
  end;

  TJSKeyword = (kwNone, kwBreak, kwCase, kwCatch, kwContinue, kwDebugger,
    kwDefault, kwDelete, kwDo, kwElse, kwFinally, kwFor, kwFunction, kwIf,
    kwIn, kwInstanceOf, kwNew, kwReturn, kwSwitch, kwThis, kwThrow, kwTry,
    kwTypeof, kwVar, kwVoid, kwWhile, kwWith, kwClass, kwConst, kwEnum,
    kwExport, kwExtends, kwImport, kwSuper, kwImplements, kwInterface,
    kwLet, kwPackage, kwPrivate, kwProtected, kwPublic, kwStatic, kwYield,
    kwTrue, kwFalse, kwNull);

  TJSKeywordSet = set of TJSKeyword;

  TJSKeywordMap = class(TList)
  public
    function Lookup(const AText: UnicodeString): TJSKeyword;
  end;

  TJSKeywordEntry = class
  public
    Text: UnicodeString;
    Keyword: TJSKeyword;
  end;

  TJSLexer = class
  private
    FSource: UnicodeString;
    FLength: Integer;
    FIndex: Integer;
    FLine: Integer;
    FColumn: Integer;
    FSourceName: UnicodeString;
    FRegexAllowed: Boolean;
    FNewlineBefore: Boolean;
    FAllowHTMLComments: Boolean;
    FAtLineStart: Boolean;
    FKeywords: TJSKeywordMap;
    procedure InitKeywords;
    function PeekChar(AOffset: Integer): WideChar;
    procedure AdvanceChar;
    procedure SkipWhitespaceAndComments;
    procedure ScanIdentifier(AToken: TToken);
    procedure ScanNumber(AToken: TToken);
    procedure ScanString(AToken: TToken);
    procedure ScanRegExp(AToken: TToken);
    procedure ValidateRegExpModifiers(const APattern: UnicodeString);
    procedure ScanTemplate(AToken: TToken; AContinuation: Boolean);
    procedure ScanPunctuator(AToken: TToken);
    procedure UpdateRegexAllowed(AToken: TToken);
    procedure Error(const AMessage: AnsiString);
    procedure ErrorAt(const AMessage: AnsiString; ALine, AColumn: Integer);
    function HexDigit(C: WideChar; out AValue: Integer): Boolean;
    function OctalDigit(C: WideChar; out AValue: Integer): Boolean;
  public
    constructor Create(const ASource: UnicodeString;
      const ASourceName: UnicodeString = ''; AIsModule: Boolean = False);
    destructor Destroy; override;
    function KeywordText(const AText: UnicodeString): TJSKeyword;
    function IsKeywordText(const AText: UnicodeString): Boolean;
    function NextToken: TToken;
    function RescanRegExp(AToken: TToken): TToken;
    function RescanTemplate(AToken: TToken): TToken;
    property RegexAllowed: Boolean read FRegexAllowed write FRegexAllowed;
    property SourceName: UnicodeString read FSourceName;
  end;

function JSIsIdentifierStart(C: WideChar): Boolean;
function JSIsIdentifierPart(C: WideChar): Boolean;
function JSIsLineTerminator(C: WideChar): Boolean;
function JSIsWhitespace(C: WideChar): Boolean;
implementation

// ES5 LineTerminator включает LF, CR, LS (U+2028) и PS (U+2029).
// EN: ES5 LineTerminator includes LF, CR, LS (U+2028), and PS (U+2029).
// EN: ES5 LineTerminator includes LF, CR, LS (U+2028), and PS (U+2029).
function JSIsLineTerminator(C: WideChar): Boolean;
begin
  Result := (C = #10) or (C = #13) or (C = #$2028) or (C = #$2029);
end;

// WhiteSpace ES5: TAB/VT/FF/SP и Unicode-пробелы (включая NBSP и BOM).
// EN: ES5 WhiteSpace: TAB/VT/FF/SP and Unicode spaces (including NBSP and BOM).
// EN: ES5 WhiteSpace: TAB/VT/FF/SP and Unicode spaces (including NBSP and BOM).
function JSIsWhitespace(C: WideChar): Boolean;
begin
  if C <= ' ' then
    Exit((C = ' ') or (C = #9) or (C = #11) or (C = #12));
  case C of
    #$0009, #$000B, #$000C, #$00A0, #$1680, #$2000, #$2001, #$2002,
    #$2003, #$2004, #$2005, #$2006, #$2007, #$2008, #$2009, #$200A,
    #$202F, #$205F, #$3000, #$FEFF:
      Result := True;
  else
    Result := False;
  end;
end;

// Буферизованные аккумуляторы UnicodeString для сканеров лексера.
// Ёмкость растёт удвоением, поэтому накопление длинного токена —
// амортизированно O(N) и без квадратичных реаллокаций; после завершения
// строка обрезается до фактической длины. Состояние полностью локально
// для сканирующего метода, глобального состояния нет.
// EN: Buffered UnicodeString accumulators for lexer scanners. Capacity grows
// by doubling, so accumulating a long token is amortized O(N) without
// quadratic reallocation; the string is trimmed to its actual length at the
// end. State is local to the scanning method; no global state is involved.
procedure LexBufEnsure(var ABuf: UnicodeString; var ALen, ACap: Integer;
  AExtra: Integer);
var
  Needed, NewCap: Integer;
begin
  Needed := ALen + AExtra;
  if Needed <= ACap then
    Exit;
  if ACap = 0 then
    NewCap := 32
  else
    NewCap := ACap;
  while NewCap < Needed do
  begin
    if NewCap > (MaxInt div 2) then
    begin
      NewCap := Needed;
      Break;
    end;
    NewCap := NewCap * 2;
  end;
  SetLength(ABuf, NewCap);
  ACap := NewCap;
end;

procedure LexBufAppendChar(var ABuf: UnicodeString; var ALen, ACap: Integer;
  const ACh: WideChar);
begin
  if ALen >= ACap then
    LexBufEnsure(ABuf, ALen, ACap, 1);
  Inc(ALen);
  ABuf[ALen] := ACh;
end;

// Копирует непрерывный сегмент источника в буфер без промежуточной строки.
// EN: Copies a contiguous source segment into the buffer without a temporary.
procedure LexBufAppendSegment(var ABuf: UnicodeString; var ALen, ACap: Integer;
  const ASource: UnicodeString; AStart, ACount: Integer);
begin
  if ACount <= 0 then
    Exit;
  if ALen + ACount > ACap then
    LexBufEnsure(ABuf, ALen, ACap, ACount);
  Move(ASource[AStart], ABuf[ALen + 1], ACount * SizeOf(WideChar));
  Inc(ALen, ACount);
end;

procedure LexBufFinish(var ABuf: UnicodeString; ALen: Integer);
begin
  if Length(ABuf) <> ALen then
    SetLength(ABuf, ALen);
end;

// Проверяет code point как Unicode ID_Start с тем же правилом для новых
// версий Unicode, что и escaped-идентификаторы: назначенные, но отсутствующие
// в таблицах 15.1 кодпойнты допускаются, не-ID — отвергаются.
// EN: Checks a code point as Unicode ID_Start with the same rule for newer
// Unicode versions as escaped identifiers: code points assigned after the
// 15.1 tables are accepted, non-ID ones are rejected.
function JSIsIDStartCodePoint(ACode: LongWord): Boolean;
var
  SetId: Integer;
begin
  if ACode < 128 then
    Exit(((ACode >= Ord('a')) and (ACode <= Ord('z'))) or
      ((ACode >= Ord('A')) and (ACode <= Ord('Z'))) or
      (ACode = Ord('_')) or (ACode = Ord('$')));
  if JSUnicodeResolveProperty('ID_Start', '', SetId) and
    JSUnicodeSetHas(SetId, ACode) then
    Exit(True);
  if JSUnicodeResolveProperty('Assigned', '', SetId) then
    Result := not JSUnicodeSetHas(SetId, ACode)
  else
    Result := False;
end;

// Проверяет code point как Unicode ID_Continue; ZWNJ/ZWJ разрешены
// только в продолжении идентификатора.
// EN: Checks a code point as Unicode ID_Continue; ZWNJ/ZWJ are allowed
// only in identifier continuation.
function JSIsIDContinueCodePoint(ACode: LongWord): Boolean;
var
  SetId: Integer;
begin
  if ACode < 128 then
    Exit(((ACode >= Ord('a')) and (ACode <= Ord('z'))) or
      ((ACode >= Ord('A')) and (ACode <= Ord('Z'))) or
      ((ACode >= Ord('0')) and (ACode <= Ord('9'))) or
      (ACode = Ord('_')) or (ACode = Ord('$')));
  if (ACode = $200C) or (ACode = $200D) then
    Exit(True);
  if JSUnicodeResolveProperty('ID_Continue', '', SetId) and
    JSUnicodeSetHas(SetId, ACode) then
    Exit(True);
  if JSUnicodeResolveProperty('Assigned', '', SetId) then
    Result := not JSUnicodeSetHas(SetId, ACode)
  else
    Result := False;
end;

// IdentifierStart для BMP-кодовой единицы: латиница, _/$, а также
// Unicode ID_Start по таблицам. Суррогатные половины сюда не входят:
// astral-идентификаторы сканируются попарно в ScanIdentifier.
// EN: IdentifierStart for a BMP code unit: Latin letters, _/$, and Unicode
// ID_Start per tables. Surrogate halves are excluded; astral identifiers are
// scanned as pairs in ScanIdentifier.
function JSIsIdentifierStart(C: WideChar): Boolean;
begin
  if (Ord(C) >= $D800) and (Ord(C) <= $DFFF) then
    Exit(False);
  Result := JSIsIDStartCodePoint(Ord(C));
end;

// IdentifierPart для BMP-кодовой единицы, включая ZWNJ/ZWJ и Unicode
// ID_Continue; суррогатные половины обрабатываются в ScanIdentifier.
// EN: IdentifierPart for a BMP code unit, including ZWNJ/ZWJ and Unicode
// ID_Continue; surrogate halves are handled in ScanIdentifier.
function JSIsIdentifierPart(C: WideChar): Boolean;
begin
  if (Ord(C) >= $D800) and (Ord(C) <= $DFFF) then
    Exit(False);
  Result := JSIsIDContinueCodePoint(Ord(C));
end;

function TJSKeywordMap.Lookup(const AText: UnicodeString): TJSKeyword;
var
  I: Integer;
  E: TJSKeywordEntry;
begin
  for I := 0 to Count - 1 do
  begin
    E := TJSKeywordEntry(Items[I]);
    if E.Text = AText then
      Exit(E.Keyword);
  end;
  Result := kwNone;
end;

procedure AddKeyword(AMap: TJSKeywordMap; const AText: AnsiString;
  AKeyword: TJSKeyword);
var
  E: TJSKeywordEntry;
begin
  E := TJSKeywordEntry.Create;
  E.Text := UnicodeString(AText);
  E.Keyword := AKeyword;
  AMap.Add(Pointer(E));
end;

function TTokenList.TokenAt(AIndex: Integer): TToken;
begin
  Result := TToken(Items[AIndex]);
end;

procedure TTokenList.AddToken(AToken: TToken);
begin
  inherited Add(Pointer(AToken));
end;

procedure TTokenList.ClearTokens;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    TokenAt(I).Free;
  Clear;
end;

constructor EJSSyntaxError.Create(const AMessage: AnsiString;
  ALine, AColumn: Integer; const ASourceName: UnicodeString);
begin
  inherited Create(AMessage);
  FLine := ALine;
  FColumn := AColumn;
  FSourceName := ASourceName;
end;

constructor TJSLexer.Create(const ASource: UnicodeString;
  const ASourceName: UnicodeString; AIsModule: Boolean);
begin
  inherited Create;
  FSource := ASource;
  FLength := Length(ASource);
  FIndex := 1;
  FLine := 1;
  FColumn := 1;
  FSourceName := ASourceName;
  FRegexAllowed := True;
  FNewlineBefore := False;
  FAllowHTMLComments := not AIsModule;
  FAtLineStart := True;
  InitKeywords;
end;

destructor TJSLexer.Destroy;
var
  I: Integer;
begin
  if FKeywords <> nil then
  begin
    for I := 0 to FKeywords.Count - 1 do
      TJSKeywordEntry(FKeywords.Items[I]).Free;
    FKeywords.Free;
  end;
  inherited Destroy;
end;

procedure TJSLexer.InitKeywords;
begin
  FKeywords := TJSKeywordMap.Create;
  AddKeyword(FKeywords, 'break', kwBreak);
  AddKeyword(FKeywords, 'case', kwCase);
  AddKeyword(FKeywords, 'catch', kwCatch);
  AddKeyword(FKeywords, 'continue', kwContinue);
  AddKeyword(FKeywords, 'debugger', kwDebugger);
  AddKeyword(FKeywords, 'default', kwDefault);
  AddKeyword(FKeywords, 'delete', kwDelete);
  AddKeyword(FKeywords, 'do', kwDo);
  AddKeyword(FKeywords, 'else', kwElse);
  AddKeyword(FKeywords, 'finally', kwFinally);
  AddKeyword(FKeywords, 'for', kwFor);
  AddKeyword(FKeywords, 'function', kwFunction);
  AddKeyword(FKeywords, 'if', kwIf);
  AddKeyword(FKeywords, 'in', kwIn);
  AddKeyword(FKeywords, 'instanceof', kwInstanceOf);
  AddKeyword(FKeywords, 'new', kwNew);
  AddKeyword(FKeywords, 'return', kwReturn);
  AddKeyword(FKeywords, 'switch', kwSwitch);
  AddKeyword(FKeywords, 'this', kwThis);
  AddKeyword(FKeywords, 'throw', kwThrow);
  AddKeyword(FKeywords, 'try', kwTry);
  AddKeyword(FKeywords, 'typeof', kwTypeof);
  AddKeyword(FKeywords, 'var', kwVar);
  AddKeyword(FKeywords, 'void', kwVoid);
  AddKeyword(FKeywords, 'while', kwWhile);
  AddKeyword(FKeywords, 'with', kwWith);
  AddKeyword(FKeywords, 'class', kwClass);
  AddKeyword(FKeywords, 'const', kwConst);
  AddKeyword(FKeywords, 'enum', kwEnum);
  AddKeyword(FKeywords, 'export', kwExport);
  AddKeyword(FKeywords, 'extends', kwExtends);
  AddKeyword(FKeywords, 'import', kwImport);
  AddKeyword(FKeywords, 'super', kwSuper);
  AddKeyword(FKeywords, 'implements', kwImplements);
  AddKeyword(FKeywords, 'interface', kwInterface);
  AddKeyword(FKeywords, 'let', kwLet);
  AddKeyword(FKeywords, 'package', kwPackage);
  AddKeyword(FKeywords, 'private', kwPrivate);
  AddKeyword(FKeywords, 'protected', kwProtected);
  AddKeyword(FKeywords, 'public', kwPublic);
  AddKeyword(FKeywords, 'static', kwStatic);
  AddKeyword(FKeywords, 'yield', kwYield);
  AddKeyword(FKeywords, 'true', kwTrue);
  AddKeyword(FKeywords, 'false', kwFalse);
  AddKeyword(FKeywords, 'null', kwNull);
end;

function TJSLexer.KeywordText(const AText: UnicodeString): TJSKeyword;
begin
  Result := FKeywords.Lookup(AText);
end;

function TJSLexer.IsKeywordText(const AText: UnicodeString): Boolean;
begin
  Result := FKeywords.Lookup(AText) <> kwNone;
end;

function TJSLexer.PeekChar(AOffset: Integer): WideChar;
var
  P: Integer;
begin
  P := FIndex + AOffset;
  if (P >= 1) and (P <= FLength) then
    Result := FSource[P]
  else
    Result := #0;
end;

procedure TJSLexer.AdvanceChar;
var
  C: WideChar;
begin
  if FIndex > FLength then
    Exit;
  C := FSource[FIndex];
  if C = #13 then
  begin
    Inc(FIndex);
    if (FIndex <= FLength) and (FSource[FIndex] = #10) then
      Inc(FIndex);
    Inc(FLine);
    FColumn := 1;
    Exit;
  end;
  if (C = #10) or (C = #$2028) or (C = #$2029) then
  begin
    Inc(FIndex);
    Inc(FLine);
    FColumn := 1;
    Exit;
  end;
  Inc(FIndex);
  Inc(FColumn);
end;

procedure TJSLexer.Error(const AMessage: AnsiString);
begin
  ErrorAt(AMessage, FLine, FColumn);
end;

procedure TJSLexer.ErrorAt(const AMessage: AnsiString; ALine, AColumn: Integer);
begin
  raise EJSSyntaxError.Create(AMessage, ALine, AColumn, FSourceName);
end;

function TJSLexer.HexDigit(C: WideChar; out AValue: Integer): Boolean;
begin
  case C of
    '0'..'9': AValue := Ord(C) - Ord('0');
    'a'..'f': AValue := Ord(C) - Ord('a') + 10;
    'A'..'F': AValue := Ord(C) - Ord('A') + 10;
  else
    AValue := 0;
    Exit(False);
  end;
  Result := True;
end;

function TJSLexer.OctalDigit(C: WideChar; out AValue: Integer): Boolean;
begin
  if (C >= '0') and (C <= '7') then
  begin
    AValue := Ord(C) - Ord('0');
    Result := True;
  end
  else
  begin
    AValue := 0;
    Result := False;
  end;
end;

// Пропускает пробелы/переводы строк и //, /* */ комментарии. Любой
// LineTerminator внутри комментария взводит FNewlineBefore для ASI.
// EN: Skips whitespace/line breaks and //, /* */ comments. Any LineTerminator inside a comment
// EN: sets FNewlineBefore for ASI.
// EN: Skips whitespace/line breaks and //, /* */ comments. Any LineTerminator inside a comment
// EN: sets FNewlineBefore for ASI.
procedure TJSLexer.SkipWhitespaceAndComments;
var
  C, N: WideChar;
  Closed, HadLT: Boolean;
begin
  while FIndex <= FLength do
  begin
    C := PeekChar(0);
    N := PeekChar(1);
    if JSIsLineTerminator(C) then
    begin
      FNewlineBefore := True;
      FAtLineStart := True;
      AdvanceChar;
      Continue;
    end;
    if JSIsWhitespace(C) then
    begin
      AdvanceChar;
      Continue;
    end;
    if (C = '/') and (N = '/') then
    begin
      AdvanceChar;
      AdvanceChar;
      while (FIndex <= FLength) and (not JSIsLineTerminator(PeekChar(0))) do
        AdvanceChar;
      Continue;
    end;
    if (C = '/') and (N = '*') then
    begin
      AdvanceChar;
      AdvanceChar;
      Closed := False;
      HadLT := False;
      while FIndex <= FLength do
      begin
        if (PeekChar(0) = '*') and (PeekChar(1) = '/') then
        begin
          AdvanceChar;
          AdvanceChar;
          Closed := True;
          Break;
        end;
        if JSIsLineTerminator(PeekChar(0)) then
        begin
          FNewlineBefore := True;
          HadLT := True;
        end;
        AdvanceChar;
      end;
      if not Closed and (FIndex > FLength) then
        Error('unterminated comment');
      // MultiLineComment с LineTerminator открывает позицию для
      // HTMLCloseComment даже после токена на предыдущей строке.
      // EN: A MultiLineComment containing a LineTerminator enables
      // HTMLCloseComment even after a token earlier on that line.
      if HadLT then
        FAtLineStart := True;
      Continue;
    end;
    // Annex B HTML-комментарии допустимы только в Script goal.
    // EN: Annex B HTML comments are allowed only in Script goal.
    if FAllowHTMLComments then
    begin
      // SingleLineHTMLOpenComment: <!-- ... до LineTerminator, в любой позиции.
      // EN: SingleLineHTMLOpenComment: <!-- ... to LineTerminator, any position.
      if (C = '<') and (N = '!') and (PeekChar(2) = '-') and
        (PeekChar(3) = '-') then
      begin
        AdvanceChar;
        AdvanceChar;
        AdvanceChar;
        AdvanceChar;
        while (FIndex <= FLength) and (not JSIsLineTerminator(PeekChar(0))) do
          AdvanceChar;
        Continue;
      end;
      // SingleLineHTMLCloseComment: --> допустим в начале ввода/строки или
      // после MultiLineComment с LineTerminator; после обычного токена на
      // той же строке (например `;-->`) — нет.
      // EN: SingleLineHTMLCloseComment: --> is allowed at start of input/line
      // or after a MultiLineComment with a LineTerminator; not after an
      // ordinary token on the same line (e.g. `;-->`).
      if FAtLineStart and (C = '-') and (N = '-') and (PeekChar(2) = '>') then
      begin
        AdvanceChar;
        AdvanceChar;
        AdvanceChar;
        while (FIndex <= FLength) and (not JSIsLineTerminator(PeekChar(0))) do
          AdvanceChar;
        Continue;
      end;
    end;
    Break;
  end;
end;

// Главный вход лексера. Выбор regex/деления зависит от FRegexAllowed,
// который обновляется по предыдущему токену; FNewlineBefore нужен парсеру
// для automatic semicolon insertion.
// EN: Main lexer entry. Regex/division choice depends on FRegexAllowed updated by previous
// EN: token; FNewlineBefore is needed by parser for automatic semicolon insertion.
// EN: Main lexer entry. Regex/division choice depends on FRegexAllowed updated by previous
// EN: token; FNewlineBefore is needed by parser for automatic semicolon insertion.
function TJSLexer.NextToken: TToken;
var
  C: WideChar;
  L, Col: Integer;
begin
  FNewlineBefore := False;
  // ES2023: HashbangComment допускается только в самой первой позиции
  // источника (BOM и пробелы перед #! не допускаются, как в Node).
  // EN: ES2023: HashbangComment is only allowed at the very start of the
  // source (no BOM/whitespace before #!, matching Node).
  if (FIndex = 1) and (PeekChar(0) = '#') and (PeekChar(1) = '!') then
  begin
    AdvanceChar;
    AdvanceChar;
    while (FIndex <= FLength) and (not JSIsLineTerminator(PeekChar(0))) do
      AdvanceChar;
  end;
  SkipWhitespaceAndComments;
  L := FLine;
  Col := FColumn;
  if FIndex > FLength then
  begin
    Result := TToken.Create;
    Result.Kind := tkEOF;
    Result.Text := '';
    Result.NewlineBefore := FNewlineBefore;
    Result.Line := L;
    Result.Column := Col;
    Result.StartIndex := FIndex;
    Result.EndIndex := FIndex - 1;
    Result.StartLine := L;
    Result.StartColumn := Col;
    Exit;
  end;
  Result := TToken.Create;
  try
    Result.Line := L;
    Result.Column := Col;
    Result.NewlineBefore := FNewlineBefore;
    Result.StartIndex := FIndex;
    Result.StartLine := L;
    Result.StartColumn := Col;
    C := PeekChar(0);
    // Astral-идентификатор начинается с корректной суррогатной пары; её
    // code point проверит ScanIdentifier по таблице ID_Start.
    // EN: An astral identifier starts with a valid surrogate pair; its
    // EN: code point is validated by ScanIdentifier against ID_Start.
    if JSIsIdentifierStart(C) or (C = '#') or
      ((C = '\') and (PeekChar(1) = 'u')) or
      ((Ord(C) >= $D800) and (Ord(C) <= $DBFF) and
       (Ord(PeekChar(1)) >= $DC00) and (Ord(PeekChar(1)) <= $DFFF)) then
      ScanIdentifier(Result)
    else if ((C >= '0') and (C <= '9')) or
      ((C = '.') and (PeekChar(1) >= '0') and (PeekChar(1) <= '9')) then
      ScanNumber(Result)
    else if (C = '"') or (C = '''') then
      ScanString(Result)
    else if C = '`' then
      ScanTemplate(Result, False)
    else if (C = '/') and FRegexAllowed then
      ScanRegExp(Result)
    else
      ScanPunctuator(Result);
    Result.EndIndex := FIndex - 1;
    FAtLineStart := False;
    UpdateRegexAllowed(Result);
  except
    // Лексическая ошибка во время сканирования не должна утекать частично
    // созданный токен.
    // EN: A lexical error during scanning must not leak the partially
    // created token.
    Result.Free;
    Result := nil;
    raise;
  end;
end;

// Идентификатор или ключевое слово. Неescaped-часть проверяется по
// Unicode ID_Start/ID_Continue с декодированием суррогатных пар (astral);
// поддерживаются \uXXXX и ES6 code point escape \u{...}.
// EN: Identifier or keyword. Non-escaped characters are checked against
// Unicode ID_Start/ID_Continue with surrogate-pair (astral) decoding; \uXXXX
// and ES6 code point escape \u{...} are supported.
procedure TJSLexer.ScanIdentifier(AToken: TToken);
var
  C: WideChar;
  Value: UnicodeString;
  ValueLen, ValueCap: Integer;
  Code, Digit, I, Units: Integer;
  CodePoint: LongWord;
  HasStart, IsPrivateHash, Ok: Boolean;

  // Декодирует текущий символ (BMP или суррогатную пару) в code point;
  // одиночная суррогатная половина не является допустимым идентификатором.
  // EN: Decodes the current character (BMP or surrogate pair) into a code
  // point; a lone surrogate half is not a valid identifier character.
  function NextCodePoint(out ACode: LongWord; out AUnits: Integer): Boolean;
  var
    Ch, Low: WideChar;
  begin
    Ch := PeekChar(0);
    if (Ord(Ch) >= $D800) and (Ord(Ch) <= $DBFF) then
    begin
      Low := PeekChar(1);
      if (Ord(Low) >= $DC00) and (Ord(Low) <= $DFFF) then
      begin
        ACode := $10000 + LongWord((Ord(Ch) - $D800) shl 10) +
          LongWord(Ord(Low) - $DC00);
        AUnits := 2;
        Exit(True);
      end;
      ACode := 0;
      AUnits := 0;
      Exit(False);
    end;
    if (Ord(Ch) >= $DC00) and (Ord(Ch) <= $DFFF) then
    begin
      ACode := 0;
      AUnits := 0;
      Exit(False);
    end;
    ACode := Ord(Ch);
    AUnits := 1;
    Result := True;
  end;

begin
  Value := '';
  ValueLen := 0;
  ValueCap := 0;
  HasStart := False;
  IsPrivateHash := False;
  AToken.HasEscape := False;
  // PrivateName начинается с лексемного '#', но не с escaped \u0023.
  // EN: PrivateName starts with a lexical '#', not with escaped \u0023.
  if PeekChar(0) = '#' then
  begin
    LexBufAppendChar(Value, ValueLen, ValueCap, '#');
    IsPrivateHash := True;
    AdvanceChar;
  end;
  while FIndex <= FLength do
  begin
    C := PeekChar(0);
    if (C = '\') and (PeekChar(1) = 'u') then
    begin
      AdvanceChar;
      AdvanceChar;
      Code := 0;
      if PeekChar(0) = '{' then
      begin
        AdvanceChar;
        I := 0;
        while (FIndex <= FLength) and (PeekChar(0) <> '}') do
        begin
          if not HexDigit(PeekChar(0), Digit) then
            Error('invalid unicode escape in identifier');
          Code := Code * 16 + Digit;
          if Code > $10FFFF then
            Error('invalid unicode code point');
          Inc(I);
          AdvanceChar;
        end;
        if (I = 0) or (PeekChar(0) <> '}') then
          Error('invalid unicode escape in identifier');
        AdvanceChar;
      end
      else
      begin
        for I := 1 to 4 do
        begin
          if not HexDigit(PeekChar(0), Digit) then
            Error('invalid unicode escape in identifier');
          Code := Code * 16 + Digit;
          AdvanceChar;
        end;
      end;
      if not HasStart then
      begin
        if not JSIsIDStartCodePoint(LongWord(Code)) then
          Error('invalid unicode escape in identifier');
        HasStart := True;
      end
      else if not JSIsIDContinueCodePoint(LongWord(Code)) then
        Error('invalid unicode escape in identifier');
      if Code <= $FFFF then
        LexBufAppendChar(Value, ValueLen, ValueCap, WideChar(Code))
      else
      begin
        Dec(Code, $10000);
        LexBufAppendChar(Value, ValueLen, ValueCap,
          WideChar($D800 + (Code shr 10)));
        LexBufAppendChar(Value, ValueLen, ValueCap,
          WideChar($DC00 + (Code and $3FF)));
      end;
      AToken.HasEscape := True;
      Continue;
    end;
    // Быстрый путь для ASCII без вызовов Unicode-таблиц.
    if Ord(C) < 128 then
    begin
      if not HasStart then
        Ok := ((C >= 'a') and (C <= 'z')) or
          ((C >= 'A') and (C <= 'Z')) or (C = '_') or (C = '$')
      else
        Ok := ((C >= 'a') and (C <= 'z')) or
          ((C >= 'A') and (C <= 'Z')) or ((C >= '0') and (C <= '9')) or
          (C = '_') or (C = '$');
      if not Ok then
        Break;
      LexBufAppendChar(Value, ValueLen, ValueCap, C);
      HasStart := True;
      AdvanceChar;
      Continue;
    end;
    if not NextCodePoint(CodePoint, Units) then
      Break;
    if not HasStart then
      Ok := JSIsIDStartCodePoint(CodePoint)
    else
      Ok := JSIsIDContinueCodePoint(CodePoint);
    if not Ok then
      Break;
    if Units = 2 then
    begin
      LexBufAppendChar(Value, ValueLen, ValueCap, C);
      LexBufAppendChar(Value, ValueLen, ValueCap, PeekChar(1));
      AdvanceChar;
      AdvanceChar;
    end
    else
    begin
      LexBufAppendChar(Value, ValueLen, ValueCap, C);
      AdvanceChar;
    end;
    HasStart := True;
  end;
  if (not HasStart) or (IsPrivateHash and (ValueLen < 2)) then
    Error('invalid identifier');
  LexBufFinish(Value, ValueLen);
  AToken.Text := Value;
  if IsKeywordText(AToken.Text) then
    AToken.Kind := tkKeyword
  else
    AToken.Kind := tkIdentifier;
end;

// Числовой литерал: hex, decimal/exponent, .5, а также legacy octal
// (помечается IsLegacyOctal для strict-проверки).
// EN: Numeric literal: hex, decimal/exponent, .5, and legacy octal (marked IsLegacyOctal for
// EN: strict check).
// EN: Numeric literal: hex, decimal/exponent, .5, and legacy octal (marked IsLegacyOctal for
// EN: strict check).
procedure TJSLexer.ScanNumber(AToken: TToken);
var
  Start, D, P, E, Dot, First, Exp10: Integer;
  Base: Integer;
  C: WideChar;
  Mant, ExpText: UnicodeString;
  Value: Double;
  HasDigits, SegHasDigits: Boolean;
  Text, Prefix, IntText, FracText, ExpDigits: UnicodeString;
  IntSawSep, FracSawSep, ExpSawSep: Boolean;
  FS: TFormatSettings;

  // Проверяет цифру в заданной системе счисления и возвращает её значение.
  // EN: Checks a digit in the given radix and returns its value.
  function BaseDigit(Ch: WideChar; ABase: Integer; out ADigit: Integer): Boolean;
  begin
    ADigit := 0;
    if (Ch >= '0') and (Ch <= '9') then
      ADigit := Ord(Ch) - Ord('0')
    else if (Ch >= 'a') and (Ch <= 'f') then
      ADigit := Ord(Ch) - Ord('a') + 10
    else if (Ch >= 'A') and (Ch <= 'F') then
      ADigit := Ord(Ch) - Ord('A') + 10
    else
      Exit(False);
    Result := ADigit < ABase;
  end;

  // Читает десятичные цифры с separators: `_` только между цифрами.
  // EN: Reads decimal digits with separators: `_` is allowed only between digits.
  procedure ScanDecDigits(var AText: UnicodeString; var AHasDigits: Boolean;
    var ASawSep: Boolean);
  var
    Ch: WideChar;
  begin
    AHasDigits := False;
    ASawSep := False;
    while FIndex <= FLength do
    begin
      Ch := PeekChar(0);
      if (Ch >= '0') and (Ch <= '9') then
      begin
        AText := AText + Ch;
        AHasDigits := True;
        AdvanceChar;
      end
      else if Ch = '_' then
      begin
        if not AHasDigits then
          Error('numeric separator is not allowed here');
        Ch := PeekChar(1);
        if (Ch < '0') or (Ch > '9') then
          Error('numeric separator must be between digits');
        AdvanceChar;
        ASawSep := True;
      end
      else
        Break;
    end;
  end;

  // Читает цифры hex/bin/oct с separators и накапливает значение.
  // EN: Reads hex/bin/oct digits with separators and accumulates the value.
  procedure ScanRadixDigits(ABase: Integer; var AText: UnicodeString;
    var AValue: Double; var AHasDigits: Boolean; var ASawSep: Boolean);
  var
    Ch: WideChar;
    Dg: Integer;
  begin
    AHasDigits := False;
    ASawSep := False;
    while FIndex <= FLength do
    begin
      Ch := PeekChar(0);
      if BaseDigit(Ch, ABase, Dg) then
      begin
        // BigInt-литералы могут быть намного больше Double; насыщаем
        // NumberValue, чтобы сканер не поднимал FPU overflow.
        // EN: BigInt literals may exceed Double; saturate NumberValue so the
        // scanner does not raise an FPU overflow.
        if AValue <= 1.0e306 then
          AValue := AValue * ABase + Dg
        else
          AValue := Infinity;
        AText := AText + Ch;
        AHasDigits := True;
        AdvanceChar;
      end
      else if Ch = '_' then
      begin
        if not AHasDigits then
          Error('numeric separator is not allowed here');
        if not BaseDigit(PeekChar(1), ABase, Dg) then
          Error('numeric separator must be between digits');
        AdvanceChar;
        ASawSep := True;
      end
      else
        Break;
    end;
  end;

begin
  Start := FIndex;
  AToken.IsLegacyOctal := False;
  AToken.IsBigInt := False;
  if (PeekChar(0) = '0') and ((PeekChar(1) = 'x') or (PeekChar(1) = 'X')) then
  begin
    Prefix := Copy(FSource, Start, 2);
    AdvanceChar;
    AdvanceChar;
    Value := 0;
    Text := '';
    HasDigits := False;
    IntSawSep := False;
    ScanRadixDigits(16, Text, Value, HasDigits, IntSawSep);
    if not HasDigits then
      Error('invalid hexadecimal literal');
    if PeekChar(0) = 'n' then
    begin
      AToken.IsBigInt := True;
      AdvanceChar;
    end;
    if JSIsIdentifierPart(PeekChar(0)) then
      Error('invalid character after number');
    AToken.Kind := tkNumber;
    AToken.NumberValue := Value;
    AToken.Text := Prefix + Text;
    Exit;
  end;
  // ES2015 binary/octal integer literals: 0b1010 / 0o755. Дробная часть и
  // экспонента для них запрещены, как и для 0x.
  // EN: ES2015 binary/octal integer literals: 0b1010 / 0o755. Fractions and
  // EN: exponents are not allowed, same as for 0x.
  if (PeekChar(0) = '0') and
    ((PeekChar(1) = 'b') or (PeekChar(1) = 'B') or
     (PeekChar(1) = 'o') or (PeekChar(1) = 'O')) then
  begin
    if (PeekChar(1) = 'b') or (PeekChar(1) = 'B') then
      Base := 2
    else
      Base := 8;
    Prefix := Copy(FSource, Start, 2);
    AdvanceChar;
    AdvanceChar;
    Value := 0;
    Text := '';
    HasDigits := False;
    IntSawSep := False;
    ScanRadixDigits(Base, Text, Value, HasDigits, IntSawSep);
    if not HasDigits then
      Error('invalid binary/octal literal');
    if PeekChar(0) = 'n' then
    begin
      AToken.IsBigInt := True;
      AdvanceChar;
    end;
    if JSIsIdentifierPart(PeekChar(0)) then
      Error('invalid character after number');
    AToken.Kind := tkNumber;
    AToken.NumberValue := Value;
    AToken.Text := Prefix + Text;
    Exit;
  end;
  IntText := '';
  ScanDecDigits(IntText, HasDigits, IntSawSep);
  Text := IntText;
  FracText := '';
  FracSawSep := False;
  SegHasDigits := False;
  if PeekChar(0) = '.' then
  begin
    AdvanceChar;
    Text := Text + '.';
    ScanDecDigits(FracText, SegHasDigits, FracSawSep);
    Text := Text + FracText;
  end;
  ExpSawSep := False;
  if (PeekChar(0) = 'e') or (PeekChar(0) = 'E') then
  begin
    C := PeekChar(0);
    Text := Text + C;
    AdvanceChar;
    if (PeekChar(0) = '+') or (PeekChar(0) = '-') then
    begin
      Text := Text + PeekChar(0);
      AdvanceChar;
    end;
    ExpDigits := '';
    ScanDecDigits(ExpDigits, SegHasDigits, ExpSawSep);
    if not SegHasDigits then
      Error('invalid exponent');
    Text := Text + ExpDigits;
  end;
  // `_` после ведущего нуля запрещён, как и separators в legacy-octal
  // литералах с несколькими цифрами перед точкой/экспонентой.
  // EN: `_` after a leading zero is forbidden, as are separators in
  // legacy-octal literals with multiple digits before dot/exponent.
  if (Length(IntText) > 1) and (IntText[1] = '0') and
    (IntSawSep or FracSawSep or ExpSawSep) then
    Error('numeric separator is not allowed in a leading-zero literal');
  if (PeekChar(0) = 'n') and (Pos('.', Text) = 0) and
    (Pos('e', Text) = 0) and (Pos('E', Text) = 0) then
  begin
    if (Length(IntText) > 1) and (IntText[1] = '0') then
      Error('invalid BigInt literal');
    AToken.IsBigInt := True;
    AdvanceChar;
  end;
  if JSIsIdentifierPart(PeekChar(0)) then
    Error('invalid character after number');
  if (Length(Text) > 1) and (Text[1] = '0') and
    (Pos('.', Text) = 0) and (Pos('e', Text) = 0) and (Pos('E', Text) = 0) then
  begin
    HasDigits := True;
    for D := 2 to Length(Text) do
      if (Text[D] < '0') or (Text[D] > '7') then
        HasDigits := False;
    if HasDigits then
    begin
      Value := 0;
      for D := 2 to Length(Text) do
        Value := Value * 8 + (Ord(Text[D]) - Ord('0'));
      AToken.IsLegacyOctal := True;
      AToken.Kind := tkNumber;
      AToken.NumberValue := Value;
      AToken.Text := Text;
      Exit;
    end;
  end;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  if Text[1] = '.' then
    Text := '0' + Text;
  if not TryStrToFloat(UTF8Encode(Text), Value, FS) then
  begin
    // TryStrToFloat не различает overflow/underflow. Для положительного
    // литерала оцениваем десятичный порядок старшей цифры.
    // EN: TryStrToFloat does not distinguish overflow/underflow. For a positive literal estimate
    // EN: decimal order of the leading digit.
    P := Pos('e', Text);
    if P = 0 then
      P := Pos('E', Text);
    if P > 0 then
    begin
      ExpText := Copy(Text, P + 1, Length(Text) - P);
      if (ExpText <> '') and (ExpText[1] = '+') then
        Delete(ExpText, 1, 1);
      E := StrToIntDef(ExpText, 0);
    end
    else
      E := 0;
    Mant := Text;
    if P > 0 then
      Mant := Copy(Text, 1, P - 1);
    Dot := Pos('.', Mant);
    if Dot = 0 then
      Dot := Length(Mant) + 1;
    First := 1;
    while (First <= Length(Mant)) and
      ((Mant[First] = '0') or (Mant[First] = '.')) do
      Inc(First);
    if First > Length(Mant) then
      Value := 0
    else
    begin
      Exp10 := (Dot - First - 1) + E;
      if Exp10 > 308 then
        Value := Infinity
      else if (Exp10 = 308) and
        (Copy(StringReplace(Mant, '.', '', [rfReplaceAll]), First,
          Min(17, Length(Mant) - First)) > '17976931348623157') then
        Value := Infinity
      else if Exp10 < -324 then
        Value := 0
      else
        Error('invalid numeric literal');
    end;
  end;
  AToken.Kind := tkNumber;
  AToken.NumberValue := Value;
  AToken.Text := Text;
  // Ведущий ноль делает литерал legacy octal только без дробной части и
  // экспоненты; например 0e1 — обычный десятичный литерал.
  // EN: Leading zero makes literal legacy octal only without fraction and exponent; e.g. 0e1 is a
  // EN: normal decimal literal.
  if (Length(Text) > 1) and (Text[1] = '0') and
    (Pos('.', Text) = 0) and (Pos('e', Text) = 0) and (Pos('E', Text) = 0) then
    AToken.IsLegacyOctal := True;
end;

// Строковый литерал с escapes x/u/octal/\8/\9 и line continuation; флаги
// HasEscape/HasOctalEscape нужны strict-валидации. LegacyOctalEscapeSequence
// ограничен по первой цифре: 0..3 — до трёх octal-цифр, 4..7 — до двух.
// EN: String literal with x/u/octal/\8/\9 escapes and line continuation;
// HasEscape/HasOctalEscape flags are needed for strict validation.
// LegacyOctalEscapeSequence is bounded by its first digit: 0..3 take up to
// three octal digits, 4..7 take at most two.
procedure TJSLexer.ScanString(AToken: TToken);
var
  Quote, C, Ch: WideChar;
  Value: UnicodeString;
  ValueLen, ValueCap, P, SegLen: Integer;
  Code, Digit, I, MaxDigits: Integer;
begin
  Quote := PeekChar(0);
  AdvanceChar;
  Value := '';
  ValueLen := 0;
  ValueCap := 0;
  AToken.HasEscape := False;
  AToken.HasOctalEscape := False;
  while True do
  begin
    if FIndex > FLength then
      Error('unterminated string literal');
    C := PeekChar(0);
    // ES2019 JSON superset: U+2028/U+2029 разрешены в строковых литералах.
    // EN: ES2019 JSON superset: U+2028/U+2029 are allowed in string literals.
    if JSIsLineTerminator(C) and (C <> #$2028) and (C <> #$2029) then
      Error('unterminated string literal');
    if C = Quote then
    begin
      AdvanceChar;
      Break;
    end;
    if C = '\' then
    begin
      AToken.HasEscape := True;
      AdvanceChar;
      if FIndex > FLength then
        Error('unterminated string literal');
      C := PeekChar(0);
      if JSIsLineTerminator(C) then
      begin
        AdvanceChar;
        Continue;
      end;
      case C of
        'b': begin LexBufAppendChar(Value, ValueLen, ValueCap, #8); AdvanceChar; end;
        'f': begin LexBufAppendChar(Value, ValueLen, ValueCap, #12); AdvanceChar; end;
        'n': begin LexBufAppendChar(Value, ValueLen, ValueCap, #10); AdvanceChar; end;
        'r': begin LexBufAppendChar(Value, ValueLen, ValueCap, #13); AdvanceChar; end;
        't': begin LexBufAppendChar(Value, ValueLen, ValueCap, #9); AdvanceChar; end;
        'v': begin LexBufAppendChar(Value, ValueLen, ValueCap, #11); AdvanceChar; end;
        'x':
          begin
            AdvanceChar;
            if not HexDigit(PeekChar(0), Code) then
              Error('invalid hexadecimal escape');
            AdvanceChar;
            if not HexDigit(PeekChar(0), I) then
              Error('invalid hexadecimal escape');
            AdvanceChar;
            LexBufAppendChar(Value, ValueLen, ValueCap,
              WideChar(Code shl 4 or I));
          end;
        'u':
          begin
            AdvanceChar;
            Code := 0;
            if PeekChar(0) = '{' then
            begin
              // ES6 code point escape: \u{...}; кодируем в UTF-16 surrogate pair.
              // EN: ES6 code point escape: \u{...}; encode as UTF-16 surrogate pair.
              AdvanceChar;
              I := 0;
              while (FIndex <= FLength) and (PeekChar(0) <> '}') do
              begin
                if not HexDigit(PeekChar(0), Digit) then
                  Error('invalid unicode escape');
                Code := Code * 16 + Digit;
                if Code > $10FFFF then
                  Error('invalid unicode code point');
                Inc(I);
                AdvanceChar;
              end;
              if (I = 0) or (PeekChar(0) <> '}') then
                Error('invalid unicode escape');
              AdvanceChar;
              if Code <= $FFFF then
                LexBufAppendChar(Value, ValueLen, ValueCap, WideChar(Code))
              else
              begin
                Dec(Code, $10000);
                LexBufAppendChar(Value, ValueLen, ValueCap,
                  WideChar($D800 + (Code shr 10)));
                LexBufAppendChar(Value, ValueLen, ValueCap,
                  WideChar($DC00 + (Code and $3FF)));
              end;
            end
            else
            begin
              for I := 1 to 4 do
              begin
                if not HexDigit(PeekChar(0), Digit) then
                  Error('invalid unicode escape');
                Code := Code * 16 + Digit;
                AdvanceChar;
              end;
              LexBufAppendChar(Value, ValueLen, ValueCap, WideChar(Code));
            end;
          end;
        '0'..'7':
          begin
            // \0 без следующей десятичной цифры — допустимый NUL даже в strict.
            // EN: \0 without a following decimal digit is a valid NUL even in strict mode.
            if (C <> '0') or
              ((PeekChar(1) >= '0') and (PeekChar(1) <= '9')) then
              AToken.HasOctalEscape := True;
            // LegacyOctalEscapeSequence: после 4..7 допустимы только две
            // цифры (например \400 = " 0"), после 0..3 — до трёх.
            // EN: LegacyOctalEscapeSequence: 4..7 allow only two digits
            // (e.g. \400 = " 0"), 0..3 allow up to three.
            if (C >= '0') and (C <= '3') then
              MaxDigits := 3
            else
              MaxDigits := 2;
            Code := 0;
            I := 0;
            while (I < MaxDigits) and OctalDigit(PeekChar(0), Digit) do
            begin
              Code := Code * 8 + Digit;
              AdvanceChar;
              Inc(I);
            end;
            LexBufAppendChar(Value, ValueLen, ValueCap, WideChar(Code));
          end;
        '8', '9':
          begin
            // NonOctalDecimalEscapeSequence: в sloppy даёт "8"/"9", в strict
            // запрещён (поднимаем тот же HasOctalEscape-флаг).
            // EN: NonOctalDecimalEscapeSequence yields "8"/"9" in sloppy mode
            // and is forbidden in strict mode (same HasOctalEscape flag).
            AToken.HasOctalEscape := True;
            LexBufAppendChar(Value, ValueLen, ValueCap, C);
            AdvanceChar;
          end;
      else
        LexBufAppendChar(Value, ValueLen, ValueCap, C);
        AdvanceChar;
      end;
      Continue;
    end;
    // Быстрый путь: копирует непрерывный сегмент обычных символов одним
    // Move; U+2028/U+2029 допустимы и, как в исходном цикле, не меняют
    // FLine (FColumn сдвигается на длину сегмента).
    // EN: Fast path: copies a contiguous run of ordinary characters with one
    // Move; U+2028/U+2029 are allowed and, as in the original loop, do not
    // change FLine (FColumn advances by the segment length).
    P := FIndex;
    while P <= FLength do
    begin
      Ch := FSource[P];
      if (Ch = Quote) or (Ch = '\') or (Ch = #10) or (Ch = #13) then
        Break;
      Inc(P);
    end;
    SegLen := P - FIndex;
    LexBufAppendSegment(Value, ValueLen, ValueCap, FSource, FIndex, SegLen);
    Inc(FIndex, SegLen);
    Inc(FColumn, SegLen);
  end;
  LexBufFinish(Value, ValueLen);
  AToken.Kind := tkString;
  AToken.StringValue := Value;
  AToken.Text := Value;
end;

// Regex-литерал сканируется как текст: учитываются escapes и классы [...],
// чтобы '/' внутри класса не закрывал литерал. Флаги только g/i/m.
// EN: Regex literal is scanned as text: escapes and [...] classes are handled so '/' inside
// EN: class does not close the literal. Flags g/i/m/s/y.
// EN: Regex literal is scanned as text: escapes and [...] classes are handled so '/' inside
// EN: class does not close the literal. Flags g/i/m/s/y.
// Ранние ошибки inline-модификаторов (?ims-ims:...) в regexp-литерале.
// Проверяется на этапе лексирования: литерал с некорректными модификаторами
// обязан дать SyntaxError до вычисления выражения ($DONOTEVALUATE).
// EN: Early errors for inline modifiers (?ims-ims:...) in a regexp literal,
// EN: enforced while lexing so invalid literals fail before evaluation.
procedure TJSLexer.ValidateRegExpModifiers(const APattern: UnicodeString);
var
  I, J, Seen, Bit: Integer;
  InClass, NegFlags: Boolean;
  C: WideChar;
begin
  InClass := False;
  I := 1;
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
    if (C = '(') and (I + 2 <= Length(APattern)) and (APattern[I + 1] = '?') and
      (not (APattern[I + 2] in [':', '=', '!', '<'])) then
    begin
      J := I + 2;
      Seen := 0;
      NegFlags := False;
      while (J <= Length(APattern)) and (APattern[J] <> ':') do
      begin
        C := APattern[J];
        if C = '-' then
        begin
          if NegFlags then
            Error('invalid regular expression modifier');
          NegFlags := True;
        end
        else if (C = 'i') or (C = 'm') or (C = 's') then
        begin
          if C = 'i' then Bit := 1
          else if C = 'm' then Bit := 2
          else Bit := 4;
          if (Seen and Bit) <> 0 then
            Error('duplicate regular expression modifier');
          Seen := Seen or Bit;
        end
        else
          Error('invalid regular expression modifier');
        Inc(J);
      end;
      if J > Length(APattern) then
        Error('unterminated regular expression modifier');
      if NegFlags and (Seen = 0) then
        Error('empty regular expression modifier');
      I := J + 1;
      Continue;
    end;
    Inc(I);
  end;
end;

procedure TJSLexer.ScanRegExp(AToken: TToken);
var
  Pattern, Flags: UnicodeString;
  PatternLen, PatternCap, P, SegLen: Integer;
  C, Ch: WideChar;
  InClass: Boolean;
  I: Integer;
  SeenG, SeenI, SeenM, SeenY, SeenS, SeenD, SeenU, SeenV: Boolean;
begin
  AdvanceChar;
  Pattern := '';
  PatternLen := 0;
  PatternCap := 0;
  InClass := False;
  while True do
  begin
    if FIndex > FLength then
      Error('unterminated regular expression literal');
    C := PeekChar(0);
    if JSIsLineTerminator(C) then
      Error('unterminated regular expression literal');
    if C = '\' then
    begin
      LexBufAppendChar(Pattern, PatternLen, PatternCap, C);
      AdvanceChar;
      if FIndex > FLength then
        Error('unterminated regular expression literal');
      if JSIsLineTerminator(PeekChar(0)) then
        Error('unterminated regular expression literal');
      LexBufAppendChar(Pattern, PatternLen, PatternCap, PeekChar(0));
      AdvanceChar;
      Continue;
    end;
    if C = '[' then
      InClass := True
    else if C = ']' then
      InClass := False
    else if (C = '/') and (not InClass) then
    begin
      AdvanceChar;
      Break;
    end;
    // Быстрый путь для непрерывного обычного сегмента паттерна.
    // EN: Fast path for a contiguous ordinary pattern segment.
    P := FIndex;
    while P <= FLength do
    begin
      Ch := FSource[P];
      if (Ch = '\') or (Ch = '[') or (Ch = ']') or (Ch = '/') or
        (Ch = #10) or (Ch = #13) or (Ch = #$2028) or (Ch = #$2029) then
        Break;
      Inc(P);
    end;
    SegLen := P - FIndex;
    if SegLen > 0 then
    begin
      LexBufAppendSegment(Pattern, PatternLen, PatternCap, FSource, FIndex,
        SegLen);
      Inc(FIndex, SegLen);
      Inc(FColumn, SegLen);
      Continue;
    end;
    LexBufAppendChar(Pattern, PatternLen, PatternCap, C);
    AdvanceChar;
  end;
  LexBufFinish(Pattern, PatternLen);
  Flags := '';
  while (FIndex <= FLength) and JSIsIdentifierPart(PeekChar(0)) do
  begin
    C := PeekChar(0);
    if not (C in ['d', 'g', 'i', 'm', 's', 'u', 'v', 'y']) then
      Error('invalid regular expression flag');
    Flags := Flags + C;
    AdvanceChar;
  end;
  SeenG := False;
  SeenI := False;
  SeenM := False;
  SeenY := False;
  SeenS := False;
  SeenD := False;
  SeenU := False;
  SeenV := False;
  for I := 1 to Length(Flags) do
  begin
    case Flags[I] of
      'g':
        begin
          if SeenG then
            Error('duplicate regular expression flag');
          SeenG := True;
        end;
      'i':
        begin
          if SeenI then
            Error('duplicate regular expression flag');
          SeenI := True;
        end;
      'm':
        begin
          if SeenM then
            Error('duplicate regular expression flag');
          SeenM := True;
        end;
      'y':
        begin
          if SeenY then
            Error('duplicate regular expression flag');
          SeenY := True;
        end;
      's':
        begin
          if SeenS then
            Error('duplicate regular expression flag');
          SeenS := True;
        end;
      'd':
        begin
          if SeenD then
            Error('duplicate regular expression flag');
          SeenD := True;
        end;
      'u':
        begin
          if SeenU then
            Error('duplicate regular expression flag');
          SeenU := True;
        end;
      'v':
        begin
          if SeenV then
            Error('duplicate regular expression flag');
          SeenV := True;
        end;
    end;
  end;
  if SeenU and SeenV then
    Error('invalid regular expression flags');
  ValidateRegExpModifiers(Pattern);
  AToken.Kind := tkRegExp;
  AToken.RegExpPattern := Pattern;
  AToken.RegExpFlags := Flags;
  AToken.Text := '/' + Pattern + '/' + Flags;
end;

// Парсер вызывает это, когда в позиции выражения нужно перечитать '/.../'
// как regexp вместо деления: курсор возвращается к StartIndex токена.
// Шаблонный литерал: сканирует сегмент до ${ или `.
// Text хранит raw-сегмент (TRV), StringValue — cooked (TV). Для обоих
// значений CR/CRLF/LF нормализуются в LF, а LS/PS сохраняются как есть;
// raw также включает нормализованные LineContinuation-последовательности.
// EN: Parser calls this when '/.../' must be rescanned as regexp instead of
// EN: division in expression position: cursor returns to token StartIndex.
// EN: Template literal: scans segment up to ${ or `. Text stores raw (TRV),
// EN: StringValue stores cooked (TV). Both normalize CR/CRLF/LF to LF and
// EN: preserve LS/PS; raw also includes normalized LineContinuation sequences.
procedure TJSLexer.ScanTemplate(AToken: TToken; AContinuation: Boolean);
var
  C, Ch: WideChar;
  Value, Raw: UnicodeString;
  ValueLen, ValueCap, RawLen, RawCap, P, SegLen: Integer;
  EscStart, Code, Digit, I, Count: Integer;
  Closed, Valid: Boolean;
begin
  AToken.HasInvalidTemplateEscape := False;
  if AContinuation then
  begin
    if PeekChar(0) = '}' then
      AdvanceChar
    else
      Error('expected } in template literal');
  end
  else
  begin
    if PeekChar(0) = '`' then
      AdvanceChar
    else
      Error('expected template literal');
  end;
  Value := '';
  Raw := '';
  ValueLen := 0;
  ValueCap := 0;
  RawLen := 0;
  RawCap := 0;
  Closed := False;
  while FIndex <= FLength do
  begin
    C := PeekChar(0);
    if C = '`' then
    begin
      AdvanceChar;
      if AContinuation then
        AToken.Kind := tkTemplateTail
      else
        AToken.Kind := tkNoSubTemplate;
      Closed := True;
      Break;
    end;
    if (C = '$') and (PeekChar(1) = '{') then
    begin
      AdvanceChar;
      AdvanceChar;
      if AContinuation then
        AToken.Kind := tkTemplateMiddle
      else
        AToken.Kind := tkTemplateHead;
      Closed := True;
      Break;
    end;
    if C = '\' then
    begin
      EscStart := FIndex;
      AdvanceChar;
      if FIndex > FLength then
        Error('unterminated template literal');
      C := PeekChar(0);
      if JSIsLineTerminator(C) then
      begin
        // LineContinuation: cooked пуст, raw = '\' + TRV(LineTerminatorSequence).
        // EN: LineContinuation: cooked is empty, raw = '\' + TRV(LineTerminatorSequence).
        LexBufAppendChar(Raw, RawLen, RawCap, '\');
        if (C = #13) or (C = #10) then
        begin
          AdvanceChar;
          LexBufAppendChar(Raw, RawLen, RawCap, #10);
        end
        else
        begin
          LexBufAppendChar(Raw, RawLen, RawCap, C);
          AdvanceChar;
        end;
        Continue;
      end;
      case C of
        'n': begin LexBufAppendChar(Value, ValueLen, ValueCap, #10); AdvanceChar; end;
        'r': begin LexBufAppendChar(Value, ValueLen, ValueCap, #13); AdvanceChar; end;
        't': begin LexBufAppendChar(Value, ValueLen, ValueCap, #9); AdvanceChar; end;
        'b': begin LexBufAppendChar(Value, ValueLen, ValueCap, #8); AdvanceChar; end;
        'f': begin LexBufAppendChar(Value, ValueLen, ValueCap, #12); AdvanceChar; end;
        'v': begin LexBufAppendChar(Value, ValueLen, ValueCap, #11); AdvanceChar; end;
        '`': begin LexBufAppendChar(Value, ValueLen, ValueCap, '`'); AdvanceChar; end;
        '$': begin LexBufAppendChar(Value, ValueLen, ValueCap, '$'); AdvanceChar; end;
        '\': begin LexBufAppendChar(Value, ValueLen, ValueCap, '\'); AdvanceChar; end;
        'x':
          begin
            AdvanceChar;
            if not HexDigit(PeekChar(0), Code) then
              AToken.HasInvalidTemplateEscape := True
            else
            begin
              AdvanceChar;
              if not HexDigit(PeekChar(0), Digit) then
                AToken.HasInvalidTemplateEscape := True
              else
              begin
                AdvanceChar;
                LexBufAppendChar(Value, ValueLen, ValueCap,
                  WideChar(Code shl 4 or Digit));
              end;
            end;
          end;
        'u':
          begin
            AdvanceChar;
            if PeekChar(0) = '{' then
            begin
              AdvanceChar;
              Code := 0;
              Count := 0;
              Valid := True;
              while (FIndex <= FLength) and (PeekChar(0) <> '}') do
              begin
                if not HexDigit(PeekChar(0), Digit) then
                begin
                  Valid := False;
                  Break;
                end;
                Code := Code * 16 + Digit;
                if Code > $10FFFF then
                begin
                  Valid := False;
                  Break;
                end;
                Inc(Count);
                AdvanceChar;
              end;
              if (not Valid) or (Count = 0) or (PeekChar(0) <> '}') then
                AToken.HasInvalidTemplateEscape := True
              else
              begin
                AdvanceChar;
                if Code <= $FFFF then
                  LexBufAppendChar(Value, ValueLen, ValueCap, WideChar(Code))
                else
                begin
                  Dec(Code, $10000);
                  LexBufAppendChar(Value, ValueLen, ValueCap,
                    WideChar($D800 + (Code shr 10)));
                  LexBufAppendChar(Value, ValueLen, ValueCap,
                    WideChar($DC00 + (Code and $3FF)));
                end;
              end;
            end
            else
            begin
              Code := 0;
              Valid := True;
              for I := 1 to 4 do
              begin
                if not HexDigit(PeekChar(0), Digit) then
                begin
                  Valid := False;
                  Break;
                end;
                Code := Code * 16 + Digit;
                AdvanceChar;
              end;
              if Valid then
                LexBufAppendChar(Value, ValueLen, ValueCap, WideChar(Code))
              else
                AToken.HasInvalidTemplateEscape := True;
            end;
          end;
        '0':
          begin
            // TemplateEscapeSequence допускает \0 только без следующей
            // десятичной цифры; \00, \08 и \09 — invalid escape.
            // EN: TemplateEscapeSequence allows \0 only without a following
            // decimal digit; \00, \08, and \09 are invalid escapes.
            AdvanceChar;
            if (PeekChar(0) >= '0') and (PeekChar(0) <= '9') then
              AToken.HasInvalidTemplateEscape := True
            else
              LexBufAppendChar(Value, ValueLen, ValueCap, #0);
          end;
        '1'..'9':
          begin
            // LegacyOctalEscapeSequence (\1..\7) и
            // NonOctalDecimalEscapeSequence (\8/\9) не входят в
            // TemplateCharacter; tagged template получает cooked=undefined.
            // EN: LegacyOctalEscapeSequence (\1..\7) and
            // NonOctalDecimalEscapeSequence (\8/\9) are not TemplateCharacter;
            // tagged templates get cooked=undefined.
            AToken.HasInvalidTemplateEscape := True;
            AdvanceChar;
          end;
      else
        LexBufAppendChar(Value, ValueLen, ValueCap, C);
        AdvanceChar;
      end;
      // TRV обычного escape сохраняет исходное написание (включая '\').
      // EN: TRV of a regular escape preserves the source spelling (including '\').
      LexBufAppendSegment(Raw, RawLen, RawCap, FSource, EscStart,
        FIndex - EscStart);
      Continue;
    end;
    if JSIsLineTerminator(C) then
    begin
      // TV/TRV: CR, CRLF и LF дают один LF; LS/PS сохраняются как есть.
      // EN: TV/TRV: CR, CRLF, and LF produce one LF; LS/PS are preserved.
      if (C = #13) or (C = #10) then
      begin
        AdvanceChar;
        LexBufAppendChar(Value, ValueLen, ValueCap, #10);
        LexBufAppendChar(Raw, RawLen, RawCap, #10);
      end
      else
      begin
        LexBufAppendChar(Value, ValueLen, ValueCap, C);
        LexBufAppendChar(Raw, RawLen, RawCap, C);
        AdvanceChar;
      end;
      Continue;
    end;
    // Быстрый путь: непрерывный сегмент обычных символов (вне escape,
    // ${, ` и line terminators) копируется в Value и Raw одним Move.
    // EN: Fast path: a contiguous run of ordinary characters (outside escape,
    // ${, `, and line terminators) is copied into Value and Raw with Move.
    P := FIndex;
    while P <= FLength do
    begin
      Ch := FSource[P];
      if (Ch = '`') or (Ch = '\') or (Ch = '$') or
        JSIsLineTerminator(Ch) then
        Break;
      Inc(P);
    end;
    SegLen := P - FIndex;
    if SegLen > 0 then
    begin
      LexBufAppendSegment(Value, ValueLen, ValueCap, FSource, FIndex, SegLen);
      LexBufAppendSegment(Raw, RawLen, RawCap, FSource, FIndex, SegLen);
      Inc(FIndex, SegLen);
      Inc(FColumn, SegLen);
      Continue;
    end;
    LexBufAppendChar(Value, ValueLen, ValueCap, C);
    LexBufAppendChar(Raw, RawLen, RawCap, C);
    AdvanceChar;
  end;
  if not Closed then
    Error('unterminated template literal');
  LexBufFinish(Value, ValueLen);
  LexBufFinish(Raw, RawLen);
  AToken.StringValue := Value;
  AToken.Text := Raw;
end;

function TJSLexer.RescanTemplate(AToken: TToken): TToken;
begin
  FIndex := AToken.StartIndex;
  FLine := AToken.StartLine;
  FColumn := AToken.StartColumn;
  Result := TToken.Create;
  Result.Line := FLine;
  Result.Column := FColumn;
  Result.StartIndex := FIndex;
  Result.StartLine := FLine;
  Result.StartColumn := FColumn;
  ScanTemplate(Result, True);
  Result.EndIndex := FIndex - 1;
  FAtLineStart := False;
  UpdateRegexAllowed(Result);
end;

function TJSLexer.RescanRegExp(AToken: TToken): TToken;
begin
  FIndex := AToken.StartIndex;
  FLine := AToken.StartLine;
  FColumn := AToken.StartColumn;
  Result := TToken.Create;
  try
    Result.Line := FLine;
    Result.Column := FColumn;
    Result.StartIndex := FIndex;
    Result.StartLine := FLine;
    Result.StartColumn := FColumn;
    ScanRegExp(Result);
    Result.EndIndex := FIndex - 1;
    FAtLineStart := False;
    UpdateRegexAllowed(Result);
  except
    Result.Free;
    Result := nil;
    raise;
  end;
end;

// Максимальное «жадное» распознавание пунктуаторов ES5 (>>>=, === и т.п.).
// EN: Maximal-munch recognition of ES5 punctuators (>>>=, ===, etc.).
// EN: Maximal-munch recognition of ES5 punctuators (>>>=, ===, etc.).
procedure TJSLexer.ScanPunctuator(AToken: TToken);
var
  C, N, N2, N3: WideChar;
  S: UnicodeString;

  procedure TakeOne;
  begin
    S := S + PeekChar(0);
    AdvanceChar;
  end;

  procedure TakeTwo;
  begin
    TakeOne;
    TakeOne;
  end;

  procedure TakeThree;
  begin
    TakeOne;
    TakeOne;
    TakeOne;
  end;

  procedure TakeFour;
  begin
    TakeOne;
    TakeOne;
    TakeOne;
    TakeOne;
  end;

begin
  C := PeekChar(0);
  N := PeekChar(1);
  N2 := PeekChar(2);
  N3 := PeekChar(3);
  S := '';
  case C of
    '{', '}', '(', ')', '[', ']', ';', ',', '~', ':':
      TakeOne;
    '?':
      // ES2020: ?? и ??. `?.` не токенизируется, если за ним цифра —
      // это тернарный оператор и числовой литерал вида .5.
      // EN: ES2020: ?? and ??. `?.` is not tokenized when followed by a digit;
      // that is a ternary operator and a .5 numeric literal.
      if (N = '?') and (N2 = '=') then
        TakeThree
      else if N = '?' then
        TakeTwo
      else if (N = '.') and not ((N2 >= '0') and (N2 <= '9')) then
        TakeTwo
      else
        TakeOne;
    '.':
      if (N = '.') and (N2 = '.') then
        TakeThree
      else
        TakeOne;
    '<':
      if (N = '<') and (N2 = '=') then
        TakeThree
      else if N = '<' then
        TakeTwo
      else if N = '=' then
        TakeTwo
      else
        TakeOne;
    '>':
      if (N = '>') and (N2 = '>') and (N3 = '=') then
        TakeFour
      else if (N = '>') and (N2 = '>') then
        TakeThree
      else if (N = '>') and (N2 = '=') then
        TakeThree
      else if N = '>' then
        TakeTwo
      else if N = '=' then
        TakeTwo
      else
        TakeOne;
    '=':
      if (N = '=') and (N2 = '=') then
        TakeThree
      else if N = '=' then
        TakeTwo
      else if N = '>' then
        TakeTwo
      else
        TakeOne;
    '!':
      if (N = '=') and (N2 = '=') then
        TakeThree
      else if N = '=' then
        TakeTwo
      else
        TakeOne;
    '+':
      if N = '+' then
        TakeTwo
      else if N = '=' then
        TakeTwo
      else
        TakeOne;
    '-':
      if N = '-' then
        TakeTwo
      else if N = '=' then
        TakeTwo
      else
        TakeOne;
    '*':
      if (N = '*') and (N2 = '=') then
        TakeThree
      else if N = '*' then
        TakeTwo
      else if N = '=' then
        TakeTwo
      else
        TakeOne;
    '%':
      if N = '=' then
        TakeTwo
      else
        TakeOne;
    '&':
      if (N = '&') and (N2 = '=') then
        TakeThree
      else if N = '&' then
        TakeTwo
      else if N = '=' then
        TakeTwo
      else
        TakeOne;
    '|':
      if (N = '|') and (N2 = '=') then
        TakeThree
      else if N = '|' then
        TakeTwo
      else if N = '=' then
        TakeTwo
      else
        TakeOne;
    '^':
      if N = '=' then
        TakeTwo
      else
        TakeOne;
    '/':
      if N = '=' then
        TakeTwo
      else
        TakeOne;
  else
    Error('unexpected character');
  end;
  AToken.Kind := tkPunctuator;
  AToken.Text := S;
end;

// После литерала/идентификатора '/' означает деление; после операторов и
// ')' ']' '}' '++' '--' — тоже деление, иначе допускается regexp.
// `yield` в sloppy-коде является идентификатором, поэтому '/' после него —
// деление; в генераторе парсер сам пересканирует '/' как regexp в позиции
// выражения (RescanRegExp).
// EN: After literal/identifier '/' means division; after operators and ')' ']' '}' '++' '--' it
// EN: is also division, otherwise regexp is allowed.
// EN: In sloppy code `yield` is an identifier, so '/' after it is division;
// EN: inside generators the parser rescans '/' as regexp in expression position.
procedure TJSLexer.UpdateRegexAllowed(AToken: TToken);
begin
  case AToken.Kind of
    tkNumber, tkString, tkRegExp, tkIdentifier, tkTemplateTail,
    tkNoSubTemplate:
      FRegexAllowed := False;
    tkTemplateHead, tkTemplateMiddle:
      FRegexAllowed := True;
    tkKeyword:
      FRegexAllowed := not (AToken.Text = 'this') and
        not (AToken.Text = 'true') and not (AToken.Text = 'false') and
        not (AToken.Text = 'null') and not (AToken.Text = 'yield');
    tkPunctuator:
      FRegexAllowed := not ((AToken.Text = ')') or (AToken.Text = ']') or
        (AToken.Text = '}') or (AToken.Text = '++') or (AToken.Text = '--'));
  else
    FRegexAllowed := True;
  end;
end;

end.
