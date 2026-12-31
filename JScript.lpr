program JScript;
{$mode objfpc}{$H+}

{ CorvusJS — CLI-обёртка над TJSEngine.
  Назначение: запуск файла сценария, ES-модуля (--module или расширение .mjs),
  кода из -e, help, Test262-режимов (--test262-harness harness.js test.js
  [referrer] и --test262-harness-module harness.js test.js) и интерактивный
  REPL. Module mode ставит локальный file-loader, разрешает
  относительные/абсолютные specifier-ы, file:// URL и bare-пакеты
  (node_modules/package.json main/module/index.js, scoped/subpath) от
  referrer-а и крутит per-engine deferred/microtask очередь до settle
  completion Promise (TLA). Non-module Test262-режим также ставит file-loader
  и разрешает dynamic import от referrer-а (исходного пути теста), а harness
  и тест исполняет отдельно в одном realm-е, даёт native-hook для `$262.gc`
  и прокручивает deferred очередь до пустой или завершения async-теста.
  Устройство: создаёт отдельный TJSEngine на запуск; REPL держит один движок на
  сессию, печатает completion value, поддерживает многострочный ввод по
  пробному парсингу и команды .help/.exit/.quit/.clear. Ошибки REPL не
  завершают сессию; prompts печатаются только для TTY.
  Связи: использует публичный jsengine и парсер для проверки незавершённого
  ввода.
  EN: Purpose: run script file, -e code, help, Test262 mode
  EN: (--test262-harness harness.js test.js [referrer],
  EN: --test262-harness-module harness.js test.js) and interactive REPL.
  EN: Design: separate TJSEngine per run; REPL keeps one engine per session,
  EN: prints completion value, supports multiline input via trial parsing and
  EN: .help/.exit/.quit/.clear. Non-module Test262 mode also installs the local
  EN: file loader and resolves dynamic imports from the original test referrer;
  EN: harness and test evaluate separately in one realm, provides a native hook
  EN: for `$262.gc` and pumps the deferred queue until idle or async completion. REPL errors do not
  EN: terminate session; prompts only for TTY.
  EN: Links: uses public jsengine and parser to detect incomplete input.

  EN: CorvusJS — CLI wrapper over TJSEngine.
  Purpose: run a script file, code from -e, help, and interactive REPL.
  Design: creates a separate TJSEngine per run; REPL keeps one engine per session,
  prints completion value, supports multiline input via trial parsing and
  .help/.exit/.quit/.clear commands. REPL errors do not terminate the session;
  prompts are printed only for TTY.
  Links: uses public jsengine and parser to detect incomplete input. }

uses
  {$IFDEF UNIX}TermIO,{$ENDIF}
  SysUtils, Classes, jscore, jslexer, jsast, jsparser, jscompiler, jsengine;

// Печатает типизированную ошибку в stderr в формате CLI/REPL.
// EN: Prints a typed error to stderr in CLI/REPL format.
procedure PrintException(E: Exception);
begin
  Flush(Output);
  if E is EJSSyntaxError then
    WriteLn(StdErr, 'SyntaxError: ', E.Message, ' at ',
      EJSSyntaxError(E).Line, ':', EJSSyntaxError(E).Column)
  else if E is EJSCompileError then
    WriteLn(StdErr, 'CompileError: ', E.Message)
  else if E is EJSThrow then
  begin
    if EJSThrow(E).Value <> nil then
      WriteLn(StdErr, 'Uncaught: ', UTF8Encode(EJSThrow(E).Value.ToString))
    else
      WriteLn(StdErr, 'Uncaught: ', E.Message);
  end
  else
    WriteLn(StdErr, 'Error: ', E.Message);
  Flush(StdErr);
end;

type
  // Host-хук для Test262 `$262.gc`: вызывает ручную сборку; внутри native
  // callback-а она откладывается до следующей безопасной точки VM.
  // EN: Host hook for Test262 `$262.gc`: invokes manual collection; inside a
  // native callback it is deferred to the next VM safe point.
  TTest262Host = class
  public
    function GCFunction(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function CreateRealmFunction(const AThis: TJSValue;
      AArgs: TJSValueList; AUserData: Pointer): TJSValue;
  end;

function TTest262Host.GCFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Engine: TJSEngine;
begin
  Engine := TJSEngine(AUserData);
  Engine.CollectGarbage;
  Result := Engine.UndefinedValue;
end;

function TTest262Host.CreateRealmFunction(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Engine: TJSEngine;
  R: TJSRealm;
begin
  Engine := TJSEngine(AUserData);
  R := Engine.CreateRealm;
  Engine.RegisterFunctionInRealm(R, '__corvus_test262_gc__',
    @GCFunction, Pointer(Engine));
  Engine.RegisterFunctionInRealm(R, '__corvus_test262_create_realm__',
    @Self.CreateRealmFunction, Pointer(Engine));
  Engine.SetRealmGlobalValue(R, '__corvus_test262_ishtmldda__',
    Engine.NewIsHTMLDDAFunctionInRealm(R));
  Result := Engine.RealmGlobal(R);
end;

procedure RunFile(const AFileName: string);
var
  Engine: TJSEngine;
begin
  Engine := TJSEngine.Create;
  try
    try
      Engine.ExecuteFile(UTF8String(AFileName));
    except
      on E: Exception do
      begin
        PrintException(E);
        ExitCode := 1;
      end;
    end;
  finally
    Engine.Free;
  end;
end;

procedure RunSource(const ASource, ASourceName: UnicodeString);
var
  Engine: TJSEngine;
begin
  Engine := TJSEngine.Create;
  try
    try
      Engine.Evaluate(ASource, ASourceName);
    except
      on E: Exception do
      begin
        PrintException(E);
        ExitCode := 1;
      end;
    end;
  finally
    Engine.Free;
  end;
end;

function IsAbsoluteModulePath(const APath: string): Boolean;
begin
  Result := (APath <> '') and (APath[1] = PathDelim);
  {$IFDEF WINDOWS}
  if (not Result) and (Length(APath) >= 2) and (APath[2] = ':') then
    Result := True;
  {$ENDIF}
end;

function IsRelativeModulePath(const APath: string): Boolean;
begin
  Result := (APath = '.') or (APath = '..') or
    ((Length(APath) >= 2) and (APath[1] = '.') and (APath[2] = PathDelim)) or
    ((Length(APath) >= 3) and (APath[1] = '.') and (APath[2] = '.') and
      (APath[3] = PathDelim));
end;

// Читает UTF-8 исходник модуля; ошибки чтения превращаются в AFound=False.
// EN: Reads a UTF-8 module source; read errors become AFound=False.
function ReadModuleFile(const ASpecifier: UnicodeString;
  out ASource: UnicodeString): Boolean;
var
  Stream: TFileStream;
  Raw: AnsiString;
  Size: Int64;
  FileName: string;
begin
  Result := False;
  ASource := '';
  FileName := UTF8Encode(ASpecifier);
  if (FileName = '') or (not FileExists(FileName)) then
    Exit;
  try
    Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
    try
      Size := Stream.Size;
      if Size > High(Integer) then
        Exit;
      if Size > 0 then
      begin
        SetLength(Raw, Size);
        Stream.ReadBuffer(Raw[1], Size);
      end
      else
        Raw := '';
    finally
      Stream.Free;
    end;
  except
    Exit;
  end;
  ASource := UTF8Decode(Raw);
  Result := True;
end;

procedure SkipJSONWhitespace(const S: UnicodeString; var I: Integer);
begin
  while (I <= Length(S)) and (S[I] in [' ', #9, #10, #13]) do
    Inc(I);
end;

// Разбирает JSON-строку, начиная с кавычки; используется для package.json
// (main/module без привлечения движка, чтобы resolver не был реентерабельным).
// EN: Parses a JSON string starting at the quote; used for package.json
// (main/module without invoking the engine, keeping resolution reentrant-safe).
function ParseJSONStringAt(const S: UnicodeString; var I: Integer;
  out AValue: UnicodeString): Boolean;
var
  C: WideChar;
  Code: Integer;
begin
  Result := False;
  AValue := '';
  if (I > Length(S)) or (S[I] <> '"') then
    Exit;
  Inc(I);
  while I <= Length(S) do
  begin
    C := S[I];
    if C = '"' then
    begin
      Inc(I);
      Exit(True);
    end;
    if C = '\' then
    begin
      Inc(I);
      if I > Length(S) then
        Exit;
      C := S[I];
      case C of
        '"': AValue := AValue + '"';
        '\': AValue := AValue + '\';
        '/': AValue := AValue + '/';
        'b': AValue := AValue + #8;
        'f': AValue := AValue + #12;
        'n': AValue := AValue + #10;
        'r': AValue := AValue + #13;
        't': AValue := AValue + #9;
        'u':
          begin
            if I + 4 > Length(S) then
              Exit;
            Code := StrToIntDef('$' + Copy(S, I + 1, 4), -1);
            if Code < 0 then
              Exit;
            AValue := AValue + WideChar(Code);
            Inc(I, 4);
          end;
      else
        AValue := AValue + C;
      end;
      Inc(I);
    end
    else
    begin
      AValue := AValue + C;
      Inc(I);
    end;
  end;
end;

function SkipJSONValue(const S: UnicodeString; var I: Integer): Boolean;
var
  C: WideChar;
  Depth, Start: Integer;
  Dummy: UnicodeString;
begin
  Result := False;
  if I > Length(S) then
    Exit;
  C := S[I];
  if C = '"' then
    Exit(ParseJSONStringAt(S, I, Dummy));
  if (C = '{') or (C = '[') then
  begin
    Depth := 0;
    while I <= Length(S) do
    begin
      C := S[I];
      if C = '"' then
      begin
        if not ParseJSONStringAt(S, I, Dummy) then
          Exit;
        Continue;
      end;
      if (C = '{') or (C = '[') then
        Inc(Depth)
      else if (C = '}') or (C = ']') then
      begin
        Dec(Depth);
        Inc(I);
        if Depth = 0 then
          Exit(True);
        Continue;
      end;
      Inc(I);
    end;
    Exit;
  end;
  Start := I;
  while (I <= Length(S)) and not (S[I] in [',', '}', ']']) do
    Inc(I);
  Result := I > Start;
end;

// Ищет строковое поле верхнего уровня JSON-объекта (package.json).
// EN: Finds a top-level string field of a JSON object (package.json).
function FindJSONStringField(const AJson, AField: UnicodeString;
  out AValue: UnicodeString): Boolean;
var
  I: Integer;
  Key: UnicodeString;
begin
  Result := False;
  AValue := '';
  I := 1;
  SkipJSONWhitespace(AJson, I);
  if (I > Length(AJson)) or (AJson[I] <> '{') then
    Exit;
  Inc(I);
  while I <= Length(AJson) do
  begin
    SkipJSONWhitespace(AJson, I);
    if I > Length(AJson) then
      Exit;
    if AJson[I] = '}' then
      Exit;
    if AJson[I] = ',' then
    begin
      Inc(I);
      Continue;
    end;
    if not ParseJSONStringAt(AJson, I, Key) then
      Exit;
    SkipJSONWhitespace(AJson, I);
    if (I > Length(AJson)) or (AJson[I] <> ':') then
      Exit;
    Inc(I);
    SkipJSONWhitespace(AJson, I);
    if I > Length(AJson) then
      Exit;
    if (Key = AField) and (AJson[I] = '"') then
      Exit(ParseJSONStringAt(AJson, I, AValue));
    if not SkipJSONValue(AJson, I) then
      Exit;
  end;
end;

// Пробует путь как файл: точное имя, затем расширения .js/.mjs/.json для
// specifier-а без расширения (package main/subpath).
// EN: Tries a path as a file: exact name, then .js/.mjs/.json for an
// extensionless specifier (package main/subpath).
function TryResolveModuleFile(const APath: string; out AResolved: string):
  Boolean;
var
  P: string;
begin
  Result := False;
  AResolved := '';
  if APath = '' then
    Exit;
  if FileExists(APath) then
  begin
    AResolved := ExpandFileName(APath);
    Exit(True);
  end;
  if ExtractFileExt(APath) = '' then
  begin
    P := APath + '.js';
    if FileExists(P) then
    begin
      AResolved := ExpandFileName(P);
      Exit(True);
    end;
    P := APath + '.mjs';
    if FileExists(P) then
    begin
      AResolved := ExpandFileName(P);
      Exit(True);
    end;
    P := APath + '.json';
    if FileExists(P) then
    begin
      AResolved := ExpandFileName(P);
      Exit(True);
    end;
  end;
end;

function JoinModulePath(const ABaseDir, ARelative: string): string;
begin
  if IsAbsoluteModulePath(ARelative) then
    Result := ExpandFileName(ARelative)
  else
    Result := ExpandFileName(IncludeTrailingPathDelimiter(ABaseDir) + ARelative);
end;

// Разрешает entry-файл пакета/подпути: файл или каталог с index-файлом.
// EN: Resolves a package/subpath entry: a file or directory with an index.
function ResolveEntryTarget(const ABaseDir, ARelative: string;
  out AResolved: string): Boolean;
var
  Target: string;
begin
  Result := False;
  AResolved := '';
  if ARelative = '' then
    Exit;
  Target := JoinModulePath(ABaseDir, ARelative);
  if TryResolveModuleFile(Target, AResolved) then
    Exit(True);
  if DirectoryExists(Target) then
  begin
    if TryResolveModuleFile(IncludeTrailingPathDelimiter(Target) + 'index.js',
      AResolved) then
      Exit(True);
    if TryResolveModuleFile(IncludeTrailingPathDelimiter(Target) + 'index.mjs',
      AResolved) then
      Exit(True);
    if TryResolveModuleFile(IncludeTrailingPathDelimiter(Target) + 'index.json',
      AResolved) then
      Exit(True);
  end;
end;

// package.json: для ESM предпочитается поле module, затем main; без них —
// index.js/.mjs/.json. Ошибки/отсутствие файлов дают False для fallback-а.
// EN: package.json: ESM prefers module then main; without them use
// index.js/.mjs/.json. Missing/invalid files return False for fallback.
function ResolvePackageDirectory(const APackageDir: string;
  out AResolved: string): Boolean;
var
  Json, Field: UnicodeString;
  JsonFile: string;
begin
  Result := False;
  AResolved := '';
  JsonFile := IncludeTrailingPathDelimiter(APackageDir) + 'package.json';
  if ReadModuleFile(UTF8Decode(JsonFile), Json) then
  begin
    if FindJSONStringField(Json, 'module', Field) and (Field <> '') then
      if ResolveEntryTarget(APackageDir, UTF8Encode(Field), AResolved) then
        Exit(True);
    if FindJSONStringField(Json, 'main', Field) and (Field <> '') then
      if ResolveEntryTarget(APackageDir, UTF8Encode(Field), AResolved) then
        Exit(True);
  end;
  if TryResolveModuleFile(IncludeTrailingPathDelimiter(APackageDir) + 'index.js',
    AResolved) then
    Exit(True);
  if TryResolveModuleFile(IncludeTrailingPathDelimiter(APackageDir) + 'index.mjs',
    AResolved) then
    Exit(True);
  if TryResolveModuleFile(IncludeTrailingPathDelimiter(APackageDir) + 'index.json',
    AResolved) then
    Exit(True);
end;

function ResolvePackageSubpath(const APackageDir, ASubPath: string;
  out AResolved: string): Boolean;
var
  Candidate: string;
begin
  Result := False;
  AResolved := '';
  if ASubPath = '' then
    Exit;
  Candidate := IncludeTrailingPathDelimiter(APackageDir) + ASubPath;
  if TryResolveModuleFile(Candidate, AResolved) then
    Exit(True);
  if DirectoryExists(Candidate) then
  begin
    if ResolvePackageDirectory(Candidate, AResolved) then
      Exit(True);
  end;
end;

// Ищет bare-пакет в node_modules вверх от каталога referrer-а (или cwd).
// Поддерживает scoped `@scope/name` и subpath `pkg/sub`.
// EN: Searches node_modules upwards from the referrer directory (or cwd).
// Supports scoped `@scope/name` and `pkg/sub` subpaths.
function ResolveBareModule(const ASpecifier, AReferrer: UnicodeString;
  out AResolved: UnicodeString): Boolean;
var
  SpecPath, PkgName, SubPath, StartDir, Dir, Parent, PkgDir, Found: string;
  P, Q: Integer;
begin
  Result := False;
  AResolved := '';
  SpecPath := UTF8Encode(ASpecifier);
  {$IFDEF WINDOWS}
  SpecPath := StringReplace(SpecPath, '/', '\', [rfReplaceAll]);
  {$ENDIF}
  if SpecPath = '' then
    Exit;
  if SpecPath[1] = '@' then
  begin
    P := Pos(PathDelim, SpecPath);
    if P = 0 then
      Exit;
    Q := Pos(PathDelim, Copy(SpecPath, P + 1, Length(SpecPath) - P));
    if Q = 0 then
    begin
      PkgName := SpecPath;
      SubPath := '';
    end
    else
    begin
      PkgName := Copy(SpecPath, 1, P + Q - 1);
      SubPath := Copy(SpecPath, P + Q + 1, Length(SpecPath));
    end;
  end
  else
  begin
    P := Pos(PathDelim, SpecPath);
    if P = 0 then
    begin
      PkgName := SpecPath;
      SubPath := '';
    end
    else
    begin
      PkgName := Copy(SpecPath, 1, P - 1);
      SubPath := Copy(SpecPath, P + 1, Length(SpecPath));
    end;
  end;
  if PkgName = '' then
    Exit;
  if PkgName[1] = '@' then
  begin
    P := Pos(PathDelim, PkgName);
    if (P <= 2) or (P >= Length(PkgName)) then
      Exit;
  end;
  if SubPath <> '' then
    SubPath := StringReplace(SubPath, '/', PathDelim, [rfReplaceAll]);

  if AReferrer <> '' then
    StartDir := ExtractFileDir(UTF8Encode(AReferrer))
  else
    StartDir := '';
  if StartDir = '' then
    StartDir := GetCurrentDir;
  Dir := ExpandFileName(StartDir);
  while True do
  begin
    PkgDir := IncludeTrailingPathDelimiter(Dir) + 'node_modules' +
      PathDelim + PkgName;
    if DirectoryExists(PkgDir) then
    begin
      if SubPath = '' then
      begin
        if ResolvePackageDirectory(PkgDir, Found) then
        begin
          AResolved := UTF8Decode(Found);
          Exit(True);
        end;
      end
      else
      begin
        if ResolvePackageSubpath(PkgDir, SubPath, Found) then
        begin
          AResolved := UTF8Decode(Found);
          Exit(True);
        end;
      end;
    end;
    Parent := ExtractFileDir(Dir);
    if (Parent = '') or (Parent = Dir) then
      Break;
    Dir := Parent;
  end;
end;

function PercentDecodeFileURL(const AUrl: UnicodeString): UnicodeString;
var
  Encoded, Decoded: string;
  I, B: Integer;
begin
  Encoded := UTF8Encode(AUrl);
  Decoded := '';
  I := 1;
  while I <= Length(Encoded) do
  begin
    if (Encoded[I] = '%') and (I + 2 <= Length(Encoded)) then
    begin
      B := StrToIntDef('$' + Copy(Encoded, I + 1, 2), -1);
      if B >= 0 then
      begin
        Decoded := Decoded + AnsiChar(Byte(B));
        Inc(I, 3);
        Continue;
      end;
    end;
    Decoded := Decoded + Encoded[I];
    Inc(I);
  end;
  Result := UTF8Decode(Decoded);
end;

// Преобразует file:// URL в локальный путь (percent-decoding, localhost,
// Windows drive). Другие схемы не поддерживаются.
// EN: Converts a file:// URL to a local path (percent decoding, localhost,
// Windows drive). Other schemes are not supported.
function FileURLToPath(const AUrl: UnicodeString; out APath: UnicodeString):
  Boolean;
var
  Rest, Host: UnicodeString;
  I, P: Integer;
begin
  Result := False;
  APath := '';
  if (Length(AUrl) < 7) or
    (LowerCase(UTF8Encode(Copy(AUrl, 1, 7))) <> 'file://') then
    Exit;
  Rest := Copy(AUrl, 8, Length(AUrl));
  I := 1;
  while (I <= Length(Rest)) and (Rest[I] <> '?') and (Rest[I] <> '#') do
    Inc(I);
  if I <= Length(Rest) then
    Rest := Copy(Rest, 1, I - 1);
  // Windows drive в форме file://C:/... не является authority.
  // EN: A Windows drive in file://C:/... form is not an authority.
  if not ((Length(Rest) >= 2) and (Rest[2] = ':')) and
    (Rest <> '') and (Rest[1] <> '/') then
  begin
    P := Pos('/', Rest);
    if P = 0 then
    begin
      Host := Rest;
      Rest := '/';
    end
    else
    begin
      Host := Copy(Rest, 1, P - 1);
      Rest := Copy(Rest, P, Length(Rest));
    end;
    if (Host <> '') and (LowerCase(UTF8Encode(Host)) <> 'localhost') then
      Exit;
  end;
  if Rest = '' then
    Exit;
  APath := PercentDecodeFileURL(Rest);
  {$IFDEF WINDOWS}
  APath := StringReplace(APath, '/', '\', [rfReplaceAll]);
  if (Length(APath) >= 3) and (APath[1] = '\') and (APath[3] = ':') then
    APath := Copy(APath, 2, Length(APath));
  {$ENDIF}
  Result := APath <> '';
end;

// Канонизирует локальный specifier: file:// URL, относительный путь от
// referrer-а, абсолютный путь, либо bare-пакет (node_modules с package.json
// main/module или index.js, scoped и subpath). Для совместимости bare-имя,
// не найденное как пакет, трактуется как локальный путь (sibling/cwd).
// EN: Canonicalizes a local specifier: file:// URL, path relative to the
// referrer, absolute path, or a bare package (node_modules with package.json
// main/module or index.js, scoped and subpath). For compatibility an unresolved
// bare name falls back to a local sibling/cwd path.
function ResolveModuleSpecifier(const ASpecifier, AReferrer: UnicodeString):
  UnicodeString;
var
  SpecPath, BaseDir, Candidate: string;
  UrlPath: UnicodeString;
begin
  Result := '';
  if ASpecifier = '' then
    Exit;
  if FileURLToPath(ASpecifier, UrlPath) then
  begin
    Candidate := UTF8Encode(UrlPath);
    {$IFDEF WINDOWS}
    Candidate := StringReplace(Candidate, '/', '\', [rfReplaceAll]);
    {$ENDIF}
    Result := UTF8Decode(ExpandFileName(Candidate));
    Exit;
  end;
  SpecPath := UTF8Encode(ASpecifier);
  {$IFDEF WINDOWS}
  SpecPath := StringReplace(SpecPath, '/', '\', [rfReplaceAll]);
  {$ENDIF}
  if Pos('://', SpecPath) > 0 then
    Exit;
  if IsAbsoluteModulePath(SpecPath) then
    Candidate := SpecPath
  else if IsRelativeModulePath(SpecPath) then
  begin
    if AReferrer <> '' then
    begin
      BaseDir := ExtractFileDir(UTF8Encode(AReferrer));
      if BaseDir = '' then
        BaseDir := GetCurrentDir;
      Candidate := IncludeTrailingPathDelimiter(BaseDir) + SpecPath;
    end
    else
      Candidate := SpecPath;
  end
  else
  begin
    if (AReferrer = '') and FileExists(SpecPath) then
      Candidate := SpecPath
    else
    begin
      if ResolveBareModule(ASpecifier, AReferrer, UrlPath) then
      begin
        Result := UrlPath;
        Exit;
      end;
      if AReferrer <> '' then
      begin
        BaseDir := ExtractFileDir(UTF8Encode(AReferrer));
        if BaseDir = '' then
          BaseDir := GetCurrentDir;
        Candidate := IncludeTrailingPathDelimiter(BaseDir) + SpecPath;
      end
      else
        Candidate := SpecPath;
    end;
  end;
  Result := UTF8Decode(ExpandFileName(Candidate));
end;

// Формирует file:// URL для import.meta.url (без разрешения symlink-ов):
// нормализует разделители, добавляет ведущий '/' и percent-кодирует
// небезопасные байты UTF-8.
// EN: Builds a file:// URL for import.meta.url (without symlink resolution):
// normalizes separators, adds a leading '/' and percent-encodes unsafe UTF-8
// bytes.
function ModuleFileURL(const APath: UnicodeString): UnicodeString;
const
  HexDigits: string[16] = '0123456789ABCDEF';
var
  S: UnicodeString;
  Utf8: string;
  I: Integer;
  B: Byte;
begin
  S := APath;
  for I := 1 to Length(S) do
    if S[I] = '\' then
      S[I] := '/';
  if (S <> '') and (S[1] <> '/') then
    S := '/' + S;
  Utf8 := UTF8Encode(S);
  Result := 'file://';
  for I := 1 to Length(Utf8) do
  begin
    B := Byte(Ord(Utf8[I]));
    if B in [Ord('A')..Ord('Z'), Ord('a')..Ord('z'), Ord('0')..Ord('9'),
      Ord('-'), Ord('.'), Ord('_'), Ord('~'), Ord('/'), Ord(':')] then
      Result := Result + UnicodeString(AnsiChar(B))
    else
      Result := Result + '%' + UnicodeString(HexDigits[(B shr 4) + 1]) +
        UnicodeString(HexDigits[(B and 15) + 1]);
  end;
end;

type
  TCLIModuleLoader = class
  public
    Engine: TJSEngine;
    Settled: Boolean;
    Rejected: Boolean;
    ErrorText: UnicodeString;
    constructor Create(AEngine: TJSEngine);
    procedure Resolve(AEngine: TJSEngine; const ASpecifier,
      AReferrer: UnicodeString; var AResolved: UnicodeString);
    procedure Load(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      var ASource: UnicodeString; var AFound: Boolean);
    procedure ImportMeta(AEngine: TJSEngine; const ASpecifier: UnicodeString;
      AMeta: TJSValue);
    function OnFulfilled(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function OnRejected(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  end;

constructor TCLIModuleLoader.Create(AEngine: TJSEngine);
begin
  inherited Create;
  Engine := AEngine;
  Settled := False;
  Rejected := False;
  ErrorText := '';
end;

procedure TCLIModuleLoader.Resolve(AEngine: TJSEngine;
  const ASpecifier, AReferrer: UnicodeString; var AResolved: UnicodeString);
begin
  AResolved := ResolveModuleSpecifier(ASpecifier, AReferrer);
end;

procedure TCLIModuleLoader.Load(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; var ASource: UnicodeString;
  var AFound: Boolean);
begin
  AFound := ReadModuleFile(ASpecifier, ASource);
end;

procedure TCLIModuleLoader.ImportMeta(AEngine: TJSEngine;
  const ASpecifier: UnicodeString; AMeta: TJSValue);
begin
  if AMeta is TJSObject then
    TJSObject(AMeta).DefineDataProperty('url',
      AEngine.NewString(ModuleFileURL(ASpecifier)), True, True, True);
end;

function TCLIModuleLoader.OnFulfilled(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Settled := True;
  Rejected := False;
  Result := Engine.UndefinedValue;
end;

// Значение rejection конвертируется в текст сразу, чтобы не хранить
// незащищённый TJSValue между границами GC.
// EN: The rejection value is converted to text immediately to avoid keeping
// an unprotected TJSValue across GC boundaries.
function TCLIModuleLoader.OnRejected(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
begin
  Settled := True;
  Rejected := True;
  try
    if (AArgs <> nil) and (AArgs.Count > 0) then
      ErrorText := AArgs.ValueAt(0).ToString
    else
      ErrorText := 'module evaluation rejected';
  except
    on E: Exception do
      ErrorText := UnicodeString(E.Message);
  end;
  Result := Engine.UndefinedValue;
end;

// Запускает module goal с локальным file-loader-ом и крутит per-engine
// deferred/microtask очередь до settle completion Promise (включая TLA и
// setTimeout). Возвращает True при успехе; ошибки печатает в stderr.
// EN: Runs the module goal with a local file loader and drives the per-engine
// deferred/microtask queue until the completion Promise settles (including TLA
// and setTimeout). Returns True on success; errors go to stderr.
function RunModuleFileChecked(const AFileName: string): Boolean;
var
  Engine: TJSEngine;
  Loader: TCLIModuleLoader;
  RootSpec, Source: UnicodeString;
  Promise, ThenValue, OkFn, FailFn: TJSValue;
  Args: TJSValueList;
  Token, Processed, Due, NowMs, WaitMs: Int64;
begin
  Result := False;
  Engine := TJSEngine.Create;
  Loader := TCLIModuleLoader.Create(Engine);
  Token := 0;
  try
    Engine.OnModuleResolve := @Loader.Resolve;
    Engine.OnModuleLoad := @Loader.Load;
    Engine.OnModuleImportMeta := @Loader.ImportMeta;
    RootSpec := ResolveModuleSpecifier(UTF8Decode(AFileName), '');
    if not ReadModuleFile(RootSpec, Source) then
    begin
      WriteLn(StdErr, 'Error: cannot open module file: ', UTF8Encode(RootSpec));
      ExitCode := 1;
      Exit;
    end;
    try
      Promise := Engine.EvaluateModule(Source, RootSpec);
      if not (Promise is TJSObject) then
      begin
        WriteLn(StdErr, 'Error: module evaluation did not return a Promise');
        ExitCode := 1;
        Exit;
      end;
      Token := Engine.Protect(Promise);
      Engine.RegisterFunction('__corvus_cli_module_ok__',
        @Loader.OnFulfilled, Loader);
      Engine.RegisterFunction('__corvus_cli_module_fail__',
        @Loader.OnRejected, Loader);
      OkFn := Engine.GetGlobal('__corvus_cli_module_ok__');
      FailFn := Engine.GetGlobal('__corvus_cli_module_fail__');
      ThenValue := TJSObject(Promise).Get('then');
      if not (ThenValue is TJSFunction) then
      begin
        WriteLn(StdErr, 'Error: module completion value is not thenable');
        ExitCode := 1;
        Exit;
      end;
      Args := TJSValueList.Create;
      try
        Args.AddValue(OkFn);
        Args.AddValue(FailFn);
        TJSFunction(ThenValue).Call(Promise, Args);
      finally
        Args.Free;
      end;
      Engine.SetGlobal('__corvus_cli_module_ok__', Engine.UndefinedValue);
      Engine.SetGlobal('__corvus_cli_module_fail__', Engine.UndefinedValue);
    except
      on E: Exception do
      begin
        PrintException(E);
        ExitCode := 1;
        Exit;
      end;
    end;

    while not Loader.Settled do
    begin
      Processed := Engine.ProcessDeferred;
      if Loader.Settled then
        Break;
      if Processed = 0 then
      begin
        Due := Engine.NextDeferredDueMs;
        if Due < 0 then
          Break;
        NowMs := Int64(GetTickCount64);
        if Due > NowMs then
        begin
          WaitMs := Due - NowMs;
          if WaitMs > 1000 then
            WaitMs := 1000;
          Sleep(WaitMs);
        end;
      end;
    end;

    if not Loader.Settled then
    begin
      WriteLn(StdErr, 'Error: module evaluation did not settle');
      ExitCode := 1;
      Exit;
    end;
    if Loader.Rejected then
    begin
      WriteLn(StdErr, 'Uncaught: ', UTF8Encode(Loader.ErrorText));
      ExitCode := 1;
      Exit;
    end;
    Result := True;
  finally
    if Token <> 0 then
      Engine.Unprotect(Token);
    Engine.OnModuleResolve := nil;
    Engine.OnModuleLoad := nil;
    Engine.OnModuleImportMeta := nil;
    Loader.Free;
    Engine.Free;
  end;
end;

// Test262-режим: отдельно исполняет harness (в глобальном realm-е, без
// строгого режима теста), затем сам тест и прокручивает per-engine
// deferred/таймеры до пустой очереди или завершения async-теста. Native-hook
// `__corvus_test262_gc__` удаляется из глобального объекта preamble-ом
// harness262.js и доступен только как `$262.gc`. Local file-loader
// устанавливается и для non-module harness: относительные dynamic import
// разрешаются от AModuleReferrer (исходного пути теста в Test262), даже если
// ATestFile — временная копия со strict-префиксом.
// EN: Test262 mode: evaluates the harness separately (global realm, without
// the test's strict mode), then the test itself, and pumps per-engine
// deferred/timers until the queue is empty or the async test completes. The
// native hook `__corvus_test262_gc__` is deleted by the harness262.js preamble
// and exposed only as `$262.gc`. The local file loader is installed for the
// non-module harness too: relative dynamic imports resolve from
// AModuleReferrer (the original Test262 test path), even when ATestFile is a
// temporary copy with a strict prefix.
procedure RunTest262File(const AHarnessFile, ATestFile,
  AModuleReferrer: string);
var
  Engine: TJSEngine;
  Host: TTest262Host;
  Loader: TCLIModuleLoader;
  Source, Referrer: UnicodeString;
  Processed: Integer;
  Due, NowMs, WaitMs: Int64;
  Flag: TJSValue;
begin
  Engine := TJSEngine.Create;
  Host := TTest262Host.Create;
  Loader := TCLIModuleLoader.Create(Engine);
  try
    Engine.RegisterFunction('__corvus_test262_gc__', @Host.GCFunction,
      Pointer(Engine));
    Engine.RegisterFunction('__corvus_test262_create_realm__',
      @Host.CreateRealmFunction, Pointer(Engine));
    Engine.SetGlobal('__corvus_test262_ishtmldda__',
      Engine.Global.Heap.NewIsHTMLDDAFunction);
    try
      if AHarnessFile <> '' then
        Engine.ExecuteFile(UTF8String(AHarnessFile));
      Engine.OnModuleResolve := @Loader.Resolve;
      Engine.OnModuleLoad := @Loader.Load;
      Engine.OnModuleImportMeta := @Loader.ImportMeta;
      if AModuleReferrer <> '' then
        Referrer := ResolveModuleSpecifier(UTF8Decode(AModuleReferrer), '')
      else
        Referrer := ResolveModuleSpecifier(UTF8Decode(ATestFile), '');
      if Referrer = '' then
        Referrer := UTF8Decode(ATestFile);
      if not ReadModuleFile(UTF8Decode(ATestFile), Source) then
      begin
        WriteLn(StdErr, 'Error: cannot open test file: ', ATestFile);
        ExitCode := 1;
        Exit;
      end;
      Engine.Evaluate(Source, Referrer);
      while True do
      begin
        Flag := Engine.GetGlobal('__corvus_test262_async_done__');
        if (Flag <> nil) and Flag.IsBoolean and Flag.BoolValue then
          Break;
        if Engine.DeferredCount = 0 then
          Break;
        Processed := Engine.ProcessDeferred;
        if Engine.DeferredErrorCount > 0 then
          Break;
        if Processed = 0 then
        begin
          Due := Engine.NextDeferredDueMs;
          if Due < 0 then
            Break;
          NowMs := Int64(GetTickCount64);
          if Due > NowMs then
          begin
            WaitMs := Due - NowMs;
            if WaitMs > 50 then
              WaitMs := 50;
            Sleep(WaitMs);
          end;
        end;
      end;
      if Engine.DeferredErrorCount > 0 then
      begin
        WriteLn(StdErr, 'Uncaught: ', UTF8Encode(Engine.LastError));
        Flush(StdErr);
        ExitCode := 1;
      end;
    except
      on E: Exception do
      begin
        PrintException(E);
        ExitCode := 1;
      end;
    end;
  finally
    Engine.OnModuleResolve := nil;
    Engine.OnModuleLoad := nil;
    Engine.OnModuleImportMeta := nil;
    Loader.Free;
    Engine.Free;
    Host.Free;
  end;
end;

// Test262 module-режим: исполняет harness как classic script в глобальном
// realm-е, затем тест как ES-модуль с локальным file-loader-ом (относительные
// импорты и `_FIXTURE.js`/JSON разрешаются от каталога теста), ждёт settle
// completion Promise и прокручивает deferred/async-очередь. Ошибки печатаются
// в stderr и дают ненулевой ExitCode.
// EN: Test262 module mode: evaluates the harness as a classic script in the
// global realm, then the test as an ES module via the local file loader
// (relative imports and `_FIXTURE.js`/JSON resolve from the test directory),
// waits for the completion Promise to settle and pumps the deferred/async
// queue. Errors go to stderr and set a non-zero ExitCode.
procedure RunTest262ModuleFile(const AHarnessFile, ATestFile: string);
var
  Engine: TJSEngine;
  Host: TTest262Host;
  Loader: TCLIModuleLoader;
  RootSpec, Source: UnicodeString;
  Promise, ThenValue, OkFn, FailFn, Flag: TJSValue;
  Args: TJSValueList;
  Token, Processed, Due, NowMs, WaitMs: Int64;
begin
  Engine := TJSEngine.Create;
  Host := TTest262Host.Create;
  Loader := TCLIModuleLoader.Create(Engine);
  Token := 0;
  try
    Engine.RegisterFunction('__corvus_test262_gc__', @Host.GCFunction,
      Pointer(Engine));
    Engine.RegisterFunction('__corvus_test262_create_realm__',
      @Host.CreateRealmFunction, Pointer(Engine));
    Engine.SetGlobal('__corvus_test262_ishtmldda__',
      Engine.Global.Heap.NewIsHTMLDDAFunction);
    try
      if AHarnessFile <> '' then
        Engine.ExecuteFile(UTF8String(AHarnessFile));
      Engine.OnModuleResolve := @Loader.Resolve;
      Engine.OnModuleLoad := @Loader.Load;
      Engine.OnModuleImportMeta := @Loader.ImportMeta;
      RootSpec := ResolveModuleSpecifier(UTF8Decode(ATestFile), '');
      if not ReadModuleFile(RootSpec, Source) then
      begin
        WriteLn(StdErr, 'Error: cannot open module file: ',
          UTF8Encode(RootSpec));
        ExitCode := 1;
        Exit;
      end;
      Promise := Engine.EvaluateModule(Source, RootSpec);
      if not (Promise is TJSObject) then
      begin
        WriteLn(StdErr, 'Error: module evaluation did not return a Promise');
        ExitCode := 1;
        Exit;
      end;
      Token := Engine.Protect(Promise);
      Engine.RegisterFunction('__corvus_cli_module_ok__',
        @Loader.OnFulfilled, Loader);
      Engine.RegisterFunction('__corvus_cli_module_fail__',
        @Loader.OnRejected, Loader);
      OkFn := Engine.GetGlobal('__corvus_cli_module_ok__');
      FailFn := Engine.GetGlobal('__corvus_cli_module_fail__');
      ThenValue := TJSObject(Promise).Get('then');
      if not (ThenValue is TJSFunction) then
      begin
        WriteLn(StdErr, 'Error: module completion value is not thenable');
        ExitCode := 1;
        Exit;
      end;
      Args := TJSValueList.Create;
      try
        Args.AddValue(OkFn);
        Args.AddValue(FailFn);
        TJSFunction(ThenValue).Call(Promise, Args);
      finally
        Args.Free;
      end;
      Engine.SetGlobal('__corvus_cli_module_ok__', Engine.UndefinedValue);
      Engine.SetGlobal('__corvus_cli_module_fail__', Engine.UndefinedValue);
    except
      on E: Exception do
      begin
        PrintException(E);
        ExitCode := 1;
        Exit;
      end;
    end;

    while not Loader.Settled do
    begin
      Processed := Engine.ProcessDeferred;
      if Loader.Settled then
        Break;
      if Processed = 0 then
      begin
        Due := Engine.NextDeferredDueMs;
        if Due < 0 then
          Break;
        NowMs := Int64(GetTickCount64);
        if Due > NowMs then
        begin
          WaitMs := Due - NowMs;
          if WaitMs > 1000 then
            WaitMs := 1000;
          Sleep(WaitMs);
        end;
      end;
    end;

    if not Loader.Settled then
    begin
      WriteLn(StdErr, 'Error: module evaluation did not settle');
      ExitCode := 1;
      Exit;
    end;
    if Loader.Rejected then
    begin
      WriteLn(StdErr, 'Uncaught: ', UTF8Encode(Loader.ErrorText));
      ExitCode := 1;
      Exit;
    end;
    while True do
    begin
      Flag := Engine.GetGlobal('__corvus_test262_async_done__');
      if (Flag <> nil) and Flag.IsBoolean and Flag.BoolValue then
        Break;
      if Engine.DeferredCount = 0 then
        Break;
      Processed := Engine.ProcessDeferred;
      if Engine.DeferredErrorCount > 0 then
        Break;
      if Processed = 0 then
      begin
        Due := Engine.NextDeferredDueMs;
        if Due < 0 then
          Break;
        NowMs := Int64(GetTickCount64);
        if Due > NowMs then
        begin
          WaitMs := Due - NowMs;
          if WaitMs > 50 then
            WaitMs := 50;
          Sleep(WaitMs);
        end;
      end;
    end;
    if Engine.DeferredErrorCount > 0 then
    begin
      WriteLn(StdErr, 'Uncaught: ', UTF8Encode(Engine.LastError));
      Flush(StdErr);
      ExitCode := 1;
    end;
  finally
    if Token <> 0 then
      Engine.Unprotect(Token);
    Engine.OnModuleResolve := nil;
    Engine.OnModuleLoad := nil;
    Engine.OnModuleImportMeta := nil;
    Loader.Free;
    Engine.Free;
    Host.Free;
  end;
end;

procedure RunModuleFile(const AFileName: string);
begin
  if not RunModuleFileChecked(AFileName) then
    if ExitCode = 0 then
      ExitCode := 1;
end;

procedure PrintUsage;
begin
  WriteLn('usage: JScript file.js');
  WriteLn('       JScript --module file.mjs');
  WriteLn('       JScript -e "code"');
  WriteLn('       JScript --debug file.js');
  WriteLn('       JScript --test262-harness harness.js test.js [referrer]');
  WriteLn('       JScript --test262-harness-module harness.js test.js');
  WriteLn('       JScript              (REPL)');
  WriteLn('       JScript -h|--help');
end;

// Prompt/баннер включаются только на терминале, чтобы pipe-вывод REPL был
// детерминированным и пригодным для тестов.
// EN: Prompt/banner are enabled only on a terminal so piped REPL output is
// EN: deterministic and suitable for tests.
function IsInteractive: Boolean;
begin
  {$IFDEF UNIX}
  Result := IsATTY(0) <> 0;
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

// Позиция EOF в UTF-16 source; используется для отличения незавершённого
// ввода от настоящей синтаксической ошибки.
// EN: from a real syntax error.
procedure SourceEndPosition(const ASource: UnicodeString;
  out ALine, AColumn: Integer);
var
  I: Integer;
begin
  ALine := 1;
  AColumn := 1;
  for I := 1 to Length(ASource) do
  begin
    if ASource[I] = #10 then
    begin
      Inc(ALine);
      AColumn := 1;
    end
    else if ASource[I] <> #13 then
      Inc(AColumn);
  end;
end;

// Пробный парсинг: если ошибка указывает на конец буфера или это
// "unexpected end of input", REPL запрашивает продолжение строки.
// EN: Trial parse: if the error points to end of buffer or is
// EN: "unexpected end of input", REPL asks for line continuation.
function IsIncompleteSource(const ASource: UnicodeString): Boolean;
var
  Parser: TJSParser;
  ProgramNode: TJSProgram;
  EndLine, EndColumn: Integer;
begin
  Result := False;
  Parser := TJSParser.Create(ASource, '<repl>');
  try
    try
      ProgramNode := Parser.Parse;
      ProgramNode.Free;
    except
      on E: EJSSyntaxError do
      begin
        SourceEndPosition(ASource, EndLine, EndColumn);
        Result := ((E.Line = EndLine) and (E.Column >= EndColumn)) or
          (Pos('unexpected end of input', E.Message) > 0);
      end;
    end;
  finally
    Parser.Free;
  end;
end;

type
  EDebugQuit = class(Exception);

  TDebugCLI = class
  public
    Interactive: Boolean;
    SelectedFrame: Integer;
    WatchCount: Integer;
    Watches: array[0..15] of UnicodeString;
    constructor Create;
    function ReadCommand(out ALine: UnicodeString): Boolean;
    procedure ListSource(AEngine: TJSEngine; ACenter: Integer);
    procedure PrintWatches(AEngine: TJSEngine);
    procedure Pause(AEngine: TJSEngine; AReason: TJSDebugPauseReason);
  end;

constructor TDebugCLI.Create;
begin
  inherited Create;
  Interactive := False;
  SelectedFrame := 0;
  WatchCount := 0;
end;

function DebugReasonName(AReason: TJSDebugPauseReason): AnsiString;
begin
  case AReason of
    dprBreakpoint: Result := 'Breakpoint';
    dprStep: Result := 'Step';
    dprPause: Result := 'Paused';
    dprEntry: Result := 'Entry';
    dprException: Result := 'Exception';
    dprCall: Result := 'Call';
    dprReturn: Result := 'Return';
    dprThrow: Result := 'Throw';
  else
    Result := 'Pause';
  end;
end;

function TDebugCLI.ReadCommand(out ALine: UnicodeString): Boolean;
var
  Raw: AnsiString;
begin
  ALine := '';
  if Interactive then
  begin
    Write('(dbg) ');
    Flush(Output);
  end;
  if EOF(Input) then
    Exit(False);
  ReadLn(Input, Raw);
  ALine := UTF8Decode(Raw);
  Result := True;
end;

// Печатает несколько строк исходника вокруг ACenter; используется командой
// `list`, не требует хранения массива строк.
// EN: Prints several source lines around ACenter; used by the
// EN: `list` command, does not require storing a line array.
procedure TDebugCLI.ListSource(AEngine: TJSEngine; ACenter: Integer);
var
  Source, Text: UnicodeString;
  I, LineNo, First, Last: Integer;
begin
  Source := AEngine.DebugSourceText(AEngine.DebugCurrentSource);
  if Source = '' then
  begin
    WriteLn(StdErr, 'source is not registered');
    Exit;
  end;
  if ACenter < 1 then
    ACenter := AEngine.DebugCurrentLine;
  First := ACenter - 2;
  if First < 1 then First := 1;
  Last := ACenter + 2;
  LineNo := 1;
  Text := '';
  for I := 1 to Length(Source) + 1 do
  begin
    if (I > Length(Source)) or (Source[I] = #10) then
    begin
      if (LineNo >= First) and (LineNo <= Last) then
      begin
        if LineNo = AEngine.DebugCurrentLine then
          Write('> ') else Write('  ');
        WriteLn(LineNo, ': ', UTF8Encode(Text));
      end;
      Inc(LineNo);
      Text := '';
    end
    else if Source[I] <> #13 then
      Text := Text + Source[I];
  end;
  Flush(Output);
end;

// Watch-выражения вычисляются в выбранном кадре; ошибка печатается, но не
// прерывает сессию отладчика.
// EN: Watch expressions are evaluated in the selected frame; an error is printed but does not
// EN: interrupt the debugger session.
procedure TDebugCLI.PrintWatches(AEngine: TJSEngine);
var
  I: Integer;
  V: TJSValue;
begin
  for I := 0 to WatchCount - 1 do
  begin
    try
      V := AEngine.DebugEvaluate(Watches[I], SelectedFrame);
      WriteLn('watch', I + 1, ': ', UTF8Encode(Watches[I]), ' = ',
        UTF8Encode(V.ToString));
    except
      on E: Exception do
        WriteLn('watch', I + 1, ': ', UTF8Encode(Watches[I]), ' ! ',
          UTF8Encode(UnicodeString(E.Message)));
    end;
  end;
  Flush(Output);
end;

// Line-oriented debugger: callback сам читает команды, поэтому host и VM
// остаются однопоточными и синхронными.
// EN: Line-oriented debugger: callback reads commands itself, so host and VM
// EN: remain single-threaded and synchronous.
procedure TDebugCLI.Pause(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
var
  CommandLine, Cmd, Arg, LineText, Cond: UnicodeString;
  P, TokEnd, N, I, Frame: Integer;
  V: TJSValue;
begin
  SelectedFrame := 0;
  WriteLn(DebugReasonName(AReason), ' at ',
    UTF8Encode(AEngine.DebugCurrentSource), ':', AEngine.DebugCurrentLine,
    ':', AEngine.DebugCurrentColumn);
  if AReason = dprCall then
    WriteLn('call ', UTF8Encode(AEngine.DebugFrameName(0)))
  else if AReason = dprReturn then
  begin
    if AEngine.DebugReturnValue <> nil then
      WriteLn('return ', UTF8Encode(AEngine.DebugReturnValue.ToString))
    else
      WriteLn('return undefined');
  end
  else if (AReason = dprThrow) or (AReason = dprException) then
  begin
    if AEngine.DebugCurrentException <> nil then
      WriteLn('exception ', UTF8Encode(AEngine.DebugCurrentException.ToString))
    else
      WriteLn('exception <internal>');
  end;
  if WatchCount > 0 then
    PrintWatches(AEngine);
  Flush(Output);

  while True do
  begin
    if not ReadCommand(CommandLine) then
    begin
      AEngine.DebugContinue;
      raise EDebugQuit.Create('debugger input closed');
    end;
    CommandLine := Trim(CommandLine);
    if CommandLine = '' then
      Continue;
    P := Pos(' ', CommandLine);
    if P > 0 then
    begin
      Cmd := LowerCase(Copy(CommandLine, 1, P - 1));
      Arg := Trim(Copy(CommandLine, P + 1, Length(CommandLine)));
    end
    else
    begin
      Cmd := LowerCase(CommandLine);
      Arg := '';
    end;

    if (Cmd = 'c') or (Cmd = 'continue') or (Cmd = 'run') then
    begin
      AEngine.DebugContinue;
      Exit;
    end
    else if (Cmd = 's') or (Cmd = 'step') then
    begin
      AEngine.DebugStepInto;
      Exit;
    end
    else if (Cmd = 'n') or (Cmd = 'next') then
    begin
      AEngine.DebugStepOver;
      Exit;
    end
    else if (Cmd = 'o') or (Cmd = 'out') then
    begin
      AEngine.DebugStepOut;
      Exit;
    end
    else if Cmd = 'r' then
    begin
      N := StrToIntDef(AnsiString(Arg), 0);
      if N > 0 then
      begin
        AEngine.DebugRunToLine(N);
        Exit;
      end;
      WriteLn(StdErr, 'usage: r <line>');
    end
    else if Cmd = 'b' then
    begin
      TokEnd := Pos(' ', Arg);
      if TokEnd > 0 then
      begin
        LineText := Copy(Arg, 1, TokEnd - 1);
        Cond := Trim(Copy(Arg, TokEnd + 1, Length(Arg)));
      end
      else
      begin
        LineText := Arg;
        Cond := '';
      end;
      N := StrToIntDef(AnsiString(LineText), 0);
      if N > 0 then
        AEngine.SetBreakpoint(AEngine.DebugCurrentSource, N, Cond)
      else
        WriteLn(StdErr, 'usage: b <line> [condition]');
    end
    else if Cmd = 'd' then
    begin
      N := StrToIntDef(AnsiString(Arg), 0);
      if N > 0 then
        AEngine.ClearBreakpoint(N)
      else
        WriteLn(StdErr, 'usage: d <id>');
    end
    else if Cmd = 'bt' then
    begin
      for I := 0 to AEngine.DebugFrameCount - 1 do
        WriteLn('#', I, ' ', UTF8Encode(AEngine.DebugFrameName(I)), ' at ',
          UTF8Encode(AEngine.DebugFrameSource(I)), ':',
          AEngine.DebugFrameLine(I));
      Flush(Output);
    end
    else if (Cmd = 'info') or (Cmd = 'i') then
    begin
      WriteLn('reason ', DebugReasonName(AEngine.DebugPauseReason));
      WriteLn('at ', UTF8Encode(AEngine.DebugCurrentSource), ':',
        AEngine.DebugCurrentLine, ':', AEngine.DebugCurrentColumn);
      WriteLn('frame ', SelectedFrame, '/', AEngine.DebugFrameCount - 1,
        ' ', UTF8Encode(AEngine.DebugFrameName(SelectedFrame)));
      WriteLn('locals ', AEngine.DebugLocalCount(SelectedFrame),
        ', breakpoints ', AEngine.DebugBreakpointCount);
      Flush(Output);
    end
    else if Cmd = 'frame' then
    begin
      N := StrToIntDef(AnsiString(Arg), -1);
      if (N < 0) or (N >= AEngine.DebugFrameCount) then
        WriteLn(StdErr, 'usage: frame <0..', AEngine.DebugFrameCount - 1, '>')
      else
      begin
        SelectedFrame := N;
        WriteLn('frame ', N, ' ', UTF8Encode(AEngine.DebugFrameName(N)));
      end;
      Flush(Output);
    end
    else if Cmd = 'list' then
    begin
      N := StrToIntDef(AnsiString(Arg), 0);
      ListSource(AEngine, N);
    end
    else if (Cmd = 'l') or (Cmd = 'locals') then
    begin
      if Arg = '' then
        Frame := SelectedFrame
      else
        Frame := StrToIntDef(AnsiString(Arg), SelectedFrame);
      if (Frame < 0) or (Frame >= AEngine.DebugFrameCount) then
        WriteLn(StdErr, 'invalid frame')
      else
        for I := 0 to AEngine.DebugLocalCount(Frame) - 1 do
          WriteLn(UTF8Encode(AEngine.DebugLocalName(Frame, I)), ' = ',
            UTF8Encode(AEngine.DebugLocalValue(Frame, I).ToString));
      Flush(Output);
    end
    else if (Cmd = 'p') or (Cmd = 'log') then
    begin
      if Arg = '' then
        WriteLn(StdErr, 'usage: ', UTF8Encode(Cmd), ' <expression>')
      else
      begin
        try
          V := AEngine.DebugEvaluate(Arg, SelectedFrame);
          if Cmd = 'log' then
            Write('log: ');
          WriteLn(UTF8Encode(V.ToString));
        except
          on E: Exception do
            PrintException(E);
        end;
        Flush(Output);
      end;
    end
    else if Cmd = 'watch' then
    begin
      if Arg = '' then
        WriteLn(StdErr, 'usage: watch <expression>')
      else if WatchCount >= 16 then
        WriteLn(StdErr, 'watch list is full')
      else
      begin
        Watches[WatchCount] := Arg;
        Inc(WatchCount);
        PrintWatches(AEngine);
      end;
    end
    else if Cmd = 'unwatch' then
    begin
      N := StrToIntDef(AnsiString(Arg), 0);
      if (N < 1) or (N > WatchCount) then
        WriteLn(StdErr, 'usage: unwatch <1..', WatchCount, '>')
      else
      begin
        for I := N - 1 to WatchCount - 2 do
          Watches[I] := Watches[I + 1];
        Dec(WatchCount);
      end;
    end
    else if Cmd = 'watches' then
      PrintWatches(AEngine)
    else if (Cmd = 'h') or (Cmd = 'help') then
    begin
      WriteLn('Commands: b <line> [cond], d <id>, c/continue/run, s/step,');
      WriteLn('          n/next, o/out, r <line>, bt, info, frame <n>,');
      WriteLn('          l/locals [frame], list [line], p/log <expr>,');
      WriteLn('          watch <expr>, unwatch <n>, watches, q');
    end
    else if (Cmd = 'q') or (Cmd = 'quit') then
      raise EDebugQuit.Create('debugger quit')
    else
      WriteLn(StdErr, 'Unknown debug command: ', UTF8Encode(Cmd));
    Flush(StdErr);
  end;
end;

procedure RunDebugFile(const AFileName: string);
var
  Engine: TJSEngine;
  DebugCLI: TDebugCLI;
begin
  Engine := TJSEngine.Create;
  DebugCLI := TDebugCLI.Create;
  DebugCLI.Interactive := IsInteractive;
  try
    Engine.DebugEnabled := True;
    Engine.DebugBreakOnException := True;
    Engine.OnDebugPause := @DebugCLI.Pause;
    Engine.DebugPause;
    try
      Engine.ExecuteFile(UTF8String(AFileName));
    except
      on E: EDebugQuit do
        ;
      on E: Exception do
      begin
        PrintException(E);
        ExitCode := 1;
      end;
    end;
  finally
    Engine.OnDebugPause := nil;
    DebugCLI.Free;
    Engine.Free;
  end;
end;

procedure RunRepl;
var
  Engine: TJSEngine;
  Buffer, InputLine, Command: UnicodeString;
  Raw: AnsiString;
  Interactive, Quit: Boolean;
  Value: TJSValue;
begin
  Engine := TJSEngine.Create;
  Buffer := '';
  Quit := False;
  Interactive := IsInteractive;
  try
    if Interactive then
    begin
      WriteLn('JScript ES5.1 REPL. .help for commands, .exit to quit.');
      Flush(Output);
    end;
    while not Quit do
    begin
      if Interactive then
      begin
        if Buffer = '' then
          Write('js> ')
        else
          Write('...> ');
        Flush(Output);
      end;
      if EOF(Input) then
      begin
        if Buffer <> '' then
        begin
          try
            Value := Engine.Evaluate(Buffer, '<repl>');
            if not Value.IsUndefined then
            begin
              WriteLn(UTF8Encode(Value.ToString));
              Flush(Output);
            end;
          except
            on E: Exception do
              PrintException(E);
          end;
        end;
        Break;
      end;
      ReadLn(Input, Raw);
      InputLine := UTF8Decode(Raw);
      Command := Trim(InputLine);
      if (Command = '.exit') or (Command = '.quit') then
      begin
        Quit := True;
        Continue;
      end;
      if Command = '.clear' then
      begin
        Buffer := '';
        Engine.Free;
        Engine := TJSEngine.Create;
        Continue;
      end;
      if Command = '.help' then
      begin
        WriteLn('Commands: .help .exit .quit .clear');
        WriteLn('Enter JavaScript; incomplete input continues on the next line.');
        Flush(Output);
        Continue;
      end;
      if (Buffer = '') and (Command <> '') and (Command[1] = '.') then
      begin
        Flush(Output);
        WriteLn(StdErr, 'Unknown command: ', UTF8Encode(Command));
        Flush(StdErr);
        Continue;
      end;
      if (Buffer = '') and (Command = '') then
        Continue;
      Buffer := Buffer + InputLine + #10;
      if not IsIncompleteSource(Buffer) then
      begin
        try
          Value := Engine.Evaluate(Buffer, '<repl>');
          if not Value.IsUndefined then
          begin
            WriteLn(UTF8Encode(Value.ToString));
            Flush(Output);
          end;
        except
          on E: Exception do
            PrintException(E);
        end;
        Buffer := '';
      end;
    end;
  finally
    Engine.Free;
  end;
end;

begin
  ExitCode := 0;
  if ParamCount = 0 then
  begin
    RunRepl;
    Exit;
  end;
  if (ParamStr(1) = '-h') or (ParamStr(1) = '--help') then
  begin
    PrintUsage;
    Exit;
  end;
  if (ParamStr(1) = '--debug') or (ParamStr(1) = '-d') then
  begin
    if ParamCount < 2 then
    begin
      WriteLn(StdErr, 'usage: JScript --debug file.js');
      ExitCode := 2;
      Halt(2);
    end;
    RunDebugFile(ParamStr(2));
  end
  else if ParamStr(1) = '--test262-harness' then
  begin
    if ParamCount < 3 then
    begin
      WriteLn(StdErr, 'usage: JScript --test262-harness harness.js test.js [referrer]');
      ExitCode := 2;
      Halt(2);
    end;
    RunTest262File(ParamStr(2), ParamStr(3), ParamStr(4));
  end
  else if ParamStr(1) = '--test262-harness-module' then
  begin
    if ParamCount < 3 then
    begin
      WriteLn(StdErr, 'usage: JScript --test262-harness-module harness.js test.js');
      ExitCode := 2;
      Halt(2);
    end;
    RunTest262ModuleFile(ParamStr(2), ParamStr(3));
  end
  else if ParamStr(1) = '-e' then
  begin
    if ParamCount < 2 then
    begin
      WriteLn(StdErr, 'usage: JScript -e "code"');
      ExitCode := 2;
      Halt(2);
    end;
    RunSource(UTF8Decode(ParamStr(2)), '<command line>');
  end
  else if (ParamStr(1) = '--module') or (ParamStr(1) = '-m') then
  begin
    if ParamCount < 2 then
    begin
      WriteLn(StdErr, 'usage: JScript --module file.mjs');
      ExitCode := 2;
      Halt(2);
    end;
    RunModuleFile(ParamStr(2));
  end
  else if SameText(ExtractFileExt(ParamStr(1)), '.mjs') then
    RunModuleFile(ParamStr(1))
  else
    RunFile(ParamStr(1));
end.
