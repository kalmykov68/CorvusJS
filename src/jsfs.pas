unit jsfs;
{$mode objfpc}{$H+}

{ jsfs — opt-in файловое расширение движка (M16).
  Назначение: per-engine sandbox-root и `fs.*` для явно включённого хостом
  доступа к файлам. Без EnableFileSystem глобальных файловых функций нет.
  Устройство: TJSFileSystem владеет нативным объектом `fs`, правами и корнем;
  все пути нормализуются и проверяются на выход за root, absolute/`..`/symlink.
  Синхронное ядро и async callback-формы: операция выполняется сразу, результат
  ставится в engine deferred-очередь через PostCallback. Текст на границе —
  UTF-8. Бинарный API (`readFileBinary`/`writeFileBinary`/`appendFileBinary`)
  работает с ArrayBuffer/typed array/DataView без UTF-8-декодирования;
  `writeFile`/`appendFile` также принимают эти бинарные значения. Класс не
  использует глобального состояния и не зависит от jsengine.
  Принятый долг: async-формы не создают потоков и не выполняют параллельный
  OS I/O; истинный backend остаётся ответственностью host-а (без изменения
  JS-контракта). На Windows symlink/junction-компоненты отклоняются через
  FILE_ATTRIBUTE_REPARSE_POINT (ветка собрана для win64; runtime на Windows
  не проверялся).
  Связи: используется jsengine; значения создаются через TJSHeap.
  EN: Purpose: per-engine sandbox root and `fs.*` for explicitly enabled host file access.
  EN: Design: owns `fs` object/permissions/root; normalizes paths and blocks escapes/absolute/.. /symlink.
  EN: Sync core with async callback forms posting results via deferred queue; UTF-8 at boundary.
  EN: Links: used by jsengine; values created via TJSHeap.

  EN: jsfs — opt-in file-system extension (M16).
  Purpose: per-engine sandbox root and `fs.*` for host-explicitly-enabled file
  access. Without EnableFileSystem there are no global file functions.
  Design: TJSFileSystem owns the native `fs` object, permissions, and root; all
  paths are normalized and checked for root escape, absolute/`..`/symlink.
  Synchronous core with async callback forms: operation runs immediately, result is
  posted to engine deferred queue via PostCallback. Text at boundary is UTF-8.
  The class uses no global state and does not depend on jsengine.
  Links: used by jsengine; values are created via TJSHeap. }

interface

uses
  SysUtils, Classes, jscore;

type
  TJSFileSystemOption = (fsoRead, fsoWrite, fsoCreate, fsoDelete, fsoList,
    fsoMeta);
  TJSFileSystemOptions = set of TJSFileSystemOption;
  TJSFileAsyncPost = function(const ACallback: TJSValue;
    AArgs: TJSValueList): Boolean of object;

  TJSFileSystem = class
  private
    FHeap: TJSHeap;
    FRoot: UnicodeString;
    FRootPrefix: UnicodeString;
    FOptions: TJSFileSystemOptions;
    FObject: TJSObject;
    FGlobal: TJSObject;
    FEnabled: Boolean;
    FPostCallback: TJSFileAsyncPost;
    procedure BuildObject;
    procedure AddMethod(const AName: AnsiString; ALength: Integer;
      ACallback: TJSFunctionCallback);
    procedure Configure(const ARoot: UnicodeString;
      AOptions: TJSFileSystemOptions);
    procedure Fail(const AMessage: AnsiString);
    procedure RequireOption(AOption: TJSFileSystemOption);
    procedure CheckEncoding(const AValue: TJSValue);
    function ArgValue(AArgs: TJSValueList; AIndex: Integer): TJSValue;
    function AsyncCallback(AArgs: TJSValueList;
      AMinCount: Integer): TJSFunction;
    function CopyPrefix(AArgs: TJSValueList; ACount: Integer): TJSValueList;
    procedure QueueAsync(const ACallback: TJSValue; const AErr: TJSValue;
      const AData: TJSValue; AHasData: Boolean);
    function ErrorValue(E: Exception): TJSValue;
    function IsBinaryValue(const AValue: TJSValue): Boolean;
    function ExtractBinary(const AValue: TJSValue): AnsiString;
    function NewArrayBufferFromBytes(const AData: AnsiString): TJSValue;
    function ResolvePath(const APath: UnicodeString): UnicodeString;
    function HasSymlink(const ARelativePath: UnicodeString): Boolean;
    function ReadBytes(const APath: UnicodeString): AnsiString;
    procedure WriteBytes(const APath: UnicodeString; const AData: AnsiString;
      AAppend: Boolean);
    function ReadFileCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function WriteFileCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AppendFileCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ReadFileBinaryCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function WriteFileBinaryCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function AppendFileBinaryCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ExistsCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function StatCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RemoveCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RenameCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function MkdirCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function RmdirCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    function ReadDirCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
  public
    constructor Create(AHeap: TJSHeap; const ARoot: UnicodeString;
      AOptions: TJSFileSystemOptions);
    destructor Destroy; override;
    procedure Attach(AGlobal: TJSObject);
    procedure Detach(AGlobal: TJSObject);
    procedure Reconfigure(const ARoot: UnicodeString;
      AOptions: TJSFileSystemOptions);
    procedure Trace(AHeap: TJSHeap);
    property Enabled: Boolean read FEnabled;
    property Root: UnicodeString read FRoot;
    property PostCallback: TJSFileAsyncPost read FPostCallback
      write FPostCallback;
  end;

implementation

uses
  jstypedarray
  {$IFDEF UNIX}, BaseUnix{$ENDIF}
  {$IFDEF WINDOWS}, Windows{$ENDIF};

function IsAbsolutePath(const APath: UnicodeString): Boolean;
begin
  Result := (APath <> '') and ((APath[1] = PathDelim) or
    (APath[1] = DirectorySeparator));
  {$IFDEF WINDOWS}
  if (not Result) and (Length(APath) >= 2) and (APath[2] = ':') then
    Result := True;
  {$ENDIF}
end;

function PathHasPrefix(const APath, APrefix: UnicodeString): Boolean;
begin
  {$IFDEF WINDOWS}
  Result := SameText(Copy(APath, 1, Length(APrefix)), APrefix);
  {$ELSE}
  Result := Copy(APath, 1, Length(APrefix)) = APrefix;
  {$ENDIF}
end;

constructor TJSFileSystem.Create(AHeap: TJSHeap;
  const ARoot: UnicodeString; AOptions: TJSFileSystemOptions);
begin
  inherited Create;
  FHeap := AHeap;
  FObject := nil;
  FGlobal := nil;
  FEnabled := False;
  FPostCallback := nil;
  Configure(ARoot, AOptions);
  BuildObject;
end;

destructor TJSFileSystem.Destroy;
begin
  FObject := nil;
  inherited Destroy;
end;

procedure TJSFileSystem.Configure(const ARoot: UnicodeString;
  AOptions: TJSFileSystemOptions);
var
  R: UnicodeString;
begin
  FEnabled := False;
  if ARoot = '' then
    raise EArgumentException.Create('EnableFileSystem: empty root path');
  R := ExpandFileName(ARoot);
  if not DirectoryExists(R) then
    raise EArgumentException.Create('EnableFileSystem: root is not a directory');
  FRoot := ExcludeTrailingPathDelimiter(R);
  if FRoot = '' then
    FRoot := PathDelim;
  FRootPrefix := IncludeTrailingPathDelimiter(R);
  FOptions := AOptions;
end;

// Создаёт неперечисляемые методы fs.* один раз; повторное включение
// переиспользует объект, чтобы извлечённые методы не держали висячий Self.
// EN: Creates non-enumerable fs.* methods once; re-enable
// EN: reuses the object so extracted methods do not keep a dangling Self.
procedure TJSFileSystem.BuildObject;
begin
  FObject := FHeap.NewObject(FHeap.ObjectPrototype);
  AddMethod('readFile', 1, @ReadFileCallback);
  AddMethod('writeFile', 2, @WriteFileCallback);
  AddMethod('appendFile', 2, @AppendFileCallback);
  AddMethod('readFileBinary', 1, @ReadFileBinaryCallback);
  AddMethod('writeFileBinary', 2, @WriteFileBinaryCallback);
  AddMethod('appendFileBinary', 2, @AppendFileBinaryCallback);
  AddMethod('exists', 1, @ExistsCallback);
  AddMethod('stat', 1, @StatCallback);
  AddMethod('remove', 1, @RemoveCallback);
  AddMethod('rename', 2, @RenameCallback);
  AddMethod('mkdir', 1, @MkdirCallback);
  AddMethod('rmdir', 1, @RmdirCallback);
  AddMethod('readDir', 1, @ReadDirCallback);
end;

procedure TJSFileSystem.AddMethod(const AName: AnsiString; ALength: Integer;
  ACallback: TJSFunctionCallback);
var
  Fn: TJSFunction;
begin
  Fn := FHeap.NewNativeFunction(UnicodeString(AName), ALength, ACallback, nil);
  FObject.DefineDataProperty(UnicodeString(AName), Fn, False, False, False);
end;

procedure TJSFileSystem.Reconfigure(const ARoot: UnicodeString;
  AOptions: TJSFileSystemOptions);
begin
  Configure(ARoot, AOptions);
end;

procedure TJSFileSystem.Attach(AGlobal: TJSObject);
var
  P: TJSProperty;
begin
  if FGlobal <> nil then
    Detach(FGlobal);
  P := AGlobal.GetOwnProperty('fs');
  if P <> nil then
  begin
    if (P.Kind = jpkData) and
      ((P.Value = FObject) or P.Value.IsNull or P.Value.IsUndefined) then
      AGlobal.DeleteProperty('fs', False)
    else
      raise EArgumentException.Create(
        'EnableFileSystem: global fs already exists');
  end;
  AGlobal.DefineDataProperty('fs', FObject, True, False, True);
  FGlobal := AGlobal;
  FEnabled := True;
end;

// Отключение убирает глобальный fs и запрещает вызовы уже извлечённых methods;
// сам TJSFileSystem остаётся жив до Destroy, чтобы не оставить висячие
// method-указатели в нативных функциях.
// EN: Disable removes global fs and forbids calls to already extracted methods;
// EN: TJSFileSystem itself stays alive until Destroy to avoid dangling
// EN: method pointers in native functions.
procedure TJSFileSystem.Detach(AGlobal: TJSObject);
var
  P: TJSProperty;
begin
  FEnabled := False;
  if AGlobal = nil then
    Exit;
  P := AGlobal.GetOwnProperty('fs');
  if (P <> nil) and (P.Kind = jpkData) and (P.Value = FObject) then
    AGlobal.DeleteProperty('fs', False);
  if FGlobal = AGlobal then
    FGlobal := nil;
end;

procedure TJSFileSystem.Trace(AHeap: TJSHeap);
begin
  if FObject <> nil then
    AHeap.MarkValue(FObject);
end;

procedure TJSFileSystem.Fail(const AMessage: AnsiString);
begin
  raise EJSThrow.Create('Error: ' + AMessage, nil, 0, 0);
end;

procedure TJSFileSystem.RequireOption(AOption: TJSFileSystemOption);
begin
  if not FEnabled then
    Fail('file system extension is disabled');
  if not (AOption in FOptions) then
    Fail('operation is not permitted by file system options');
end;

function TJSFileSystem.ArgValue(AArgs: TJSValueList;
  AIndex: Integer): TJSValue;
begin
  if (AArgs = nil) or (AIndex >= AArgs.Count) then
    Result := FHeap.Undefined
  else
    Result := AArgs.ValueAt(AIndex);
end;

// Последний аргумент — функция и аргументов не меньше AMinCount: это async
// форма вызова, а не sync encoding/value.
// EN: Last argument is a function and arg count >= AMinCount: this is async
// EN: call form, not sync encoding/value.
function TJSFileSystem.AsyncCallback(AArgs: TJSValueList;
  AMinCount: Integer): TJSFunction;
begin
  Result := nil;
  if (AArgs <> nil) and (AArgs.Count >= AMinCount) and
    (AArgs.ValueAt(AArgs.Count - 1) is TJSFunction) then
    Result := TJSFunction(AArgs.ValueAt(AArgs.Count - 1));
end;

function TJSFileSystem.CopyPrefix(AArgs: TJSValueList;
  ACount: Integer): TJSValueList;
var
  I: Integer;
begin
  Result := TJSValueList.Create;
  for I := 0 to ACount - 1 do
    Result.AddValue(AArgs.ValueAt(I));
end;

// Ставит callback в per-engine deferred-очередь через engine callback.
// EN: Posts callback to per-engine deferred queue via engine callback.
procedure TJSFileSystem.QueueAsync(const ACallback: TJSValue;
  const AErr: TJSValue; const AData: TJSValue; AHasData: Boolean);
var
  Args: TJSValueList;
begin
  if not Assigned(FPostCallback) then
    Exit;
  Args := TJSValueList.Create;
  try
    Args.AddValue(AErr);
    if AHasData then
      Args.AddValue(AData);
    FPostCallback(ACallback, Args);
  finally
    Args.Free;
  end;
end;

function TJSFileSystem.ErrorValue(E: Exception): TJSValue;
begin
  if (E is EJSThrow) and (EJSThrow(E).Value <> nil) then
    Result := EJSThrow(E).Value
  else
    Result := FHeap.NewString(UnicodeString(E.Message));
end;

procedure TJSFileSystem.CheckEncoding(const AValue: TJSValue);
var
  E: UnicodeString;
begin
  if AValue.IsUndefined or AValue.IsNull then
    Exit;
  E := LowerCase(AValue.ToString);
  if (E <> 'utf8') and (E <> 'utf-8') then
    Fail('unsupported encoding (only UTF-8 is available)');
end;

// Канонизирует путь и проверяет, что он остаётся внутри root. Absolute пути и
// symlink-компоненты отклоняются; `..` схлопывается ExpandFileName.
// EN: Canonicalizes path and checks it stays inside root. Absolute paths and
// EN: symlink components are rejected; `..` is collapsed by ExpandFileName.
function TJSFileSystem.ResolvePath(const APath: UnicodeString): UnicodeString;
var
  Abs, Relative: UnicodeString;
begin
  if APath = '' then
    Fail('empty path');
  if Pos(#0, APath) > 0 then
    Fail('path contains NUL');
  {$IFDEF WINDOWS}
  if Pos(':', APath) > 0 then
    Fail('drive and stream paths are not allowed');
  {$ENDIF}
  if IsAbsolutePath(APath) then
    Fail('absolute paths are not allowed');
  Abs := ExpandFileName(FRootPrefix + APath);
  if (Abs <> FRoot) and (not PathHasPrefix(Abs, FRootPrefix)) then
    Fail('path escapes file system root');
  Relative := Copy(Abs, Length(FRootPrefix) + 1, Length(Abs) - Length(FRootPrefix));
  if HasSymlink(Relative) then
    Fail('symlink paths are not allowed');
  Result := Abs;
end;

// На Unix проверяет каждый существующий компонент относительного пути через
// fpReadLink; на Windows — через FILE_ATTRIBUTE_REPARSE_POINT (symlink/junction).
// EN: On Unix checks each existing relative-path component via fpReadLink;
// on Windows via FILE_ATTRIBUTE_REPARSE_POINT (symlink/junction).
function TJSFileSystem.HasSymlink(const ARelativePath: UnicodeString): Boolean;
{$IFDEF UNIX}
var
  Rest, Part, Cur: UnicodeString;
  P: Integer;
begin
  Result := False;
  Rest := ARelativePath;
  Cur := FRootPrefix;
  while Rest <> '' do
  begin
    P := Pos(PathDelim, Rest);
    if P = 0 then
    begin
      Part := Rest;
      Rest := '';
    end
    else
    begin
      Part := Copy(Rest, 1, P - 1);
      Rest := Copy(Rest, P + 1, Length(Rest));
    end;
    if (Part = '') or (Part = '.') then
      Continue;
    Cur := IncludeTrailingPathDelimiter(Cur) + Part;
    if fpReadLink(UTF8String(Cur)) <> '' then
      Exit(True);
  end;
end;
{$ELSE}
{$IFDEF WINDOWS}
const
  InvalidFileAttributes = DWORD($FFFFFFFF);
  ReparsePointAttribute = DWORD($400);
var
  Rest, Part, Cur: UnicodeString;
  P: Integer;
  Attr: DWORD;
begin
  Result := False;
  Rest := ARelativePath;
  Cur := FRootPrefix;
  while Rest <> '' do
  begin
    P := Pos(PathDelim, Rest);
    if P = 0 then
    begin
      Part := Rest;
      Rest := '';
    end
    else
    begin
      Part := Copy(Rest, 1, P - 1);
      Rest := Copy(Rest, P + 1, Length(Rest));
    end;
    if (Part = '') or (Part = '.') then
      Continue;
    Cur := IncludeTrailingPathDelimiter(Cur) + Part;
    Attr := GetFileAttributesW(PWideChar(Cur));
    if (Attr <> InvalidFileAttributes) and
      ((Attr and ReparsePointAttribute) <> 0) then
      Exit(True);
  end;
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}
{$ENDIF}

function TJSFileSystem.ReadBytes(const APath: UnicodeString): AnsiString;
var
  Stream: TFileStream;
  Size: Int64;
begin
  Result := '';
  Stream := TFileStream.Create(UTF8Encode(APath), fmOpenRead or fmShareDenyWrite);
  try
    Size := Stream.Size;
    if Size > High(Integer) then
      Fail('file is too large');
    SetLength(Result, Size);
    if Size > 0 then
      Stream.ReadBuffer(Result[1], Size);
  finally
    Stream.Free;
  end;
end;

// Запись всегда требует fsoWrite; создание нового файла — ещё и fsoCreate.
// appendFile создаёт отсутствующий файл и дописывает существующий.
// EN: Write always requires fsoWrite; creating a new file also requires fsoCreate.
// EN: appendFile creates a missing file and appends to an existing one.
procedure TJSFileSystem.WriteBytes(const APath: UnicodeString;
  const AData: AnsiString; AAppend: Boolean);
var
  Stream: TFileStream;
  Exists: Boolean;
begin
  RequireOption(fsoWrite);
  Exists := FileExists(APath);
  if not Exists then
    RequireOption(fsoCreate);
  if AAppend and Exists then
  begin
    Stream := TFileStream.Create(UTF8Encode(APath),
      fmOpenWrite or fmShareDenyWrite);
    try
      Stream.Seek(0, soEnd);
      if Length(AData) > 0 then
        Stream.WriteBuffer(AData[1], Length(AData));
    finally
      Stream.Free;
    end;
  end
  else
  begin
    Stream := TFileStream.Create(UTF8Encode(APath), fmCreate);
    try
      if Length(AData) > 0 then
        Stream.WriteBuffer(AData[1], Length(AData));
    finally
      Stream.Free;
    end;
  end;
end;

function TJSFileSystem.IsBinaryValue(const AValue: TJSValue): Boolean;
begin
  Result := (AValue is TJSArrayBuffer) or (AValue is TJSTypedArray) or
    (AValue is TJSDataView);
end;

// Копирует сырые байты ArrayBuffer/typed array/DataView в AnsiString.
// Shared backing store читается под его lock, чтобы не пересечься с grow.
// EN: Copies raw bytes of ArrayBuffer/typed array/DataView into AnsiString.
// Shared backing store is read under its lock so grow cannot race the copy.
function TJSFileSystem.ExtractBinary(const AValue: TJSValue): AnsiString;
var
  B: TJSArrayBuffer;
  T: TJSTypedArray;
  D: TJSDataView;
  Off, Len: Int64;
  P: PByte;
begin
  Result := '';
  B := nil;
  T := nil;
  D := nil;
  Off := 0;
  Len := 0;
  if AValue is TJSArrayBuffer then
    B := TJSArrayBuffer(AValue)
  else if AValue is TJSTypedArray then
  begin
    T := TJSTypedArray(AValue);
    B := T.Buffer;
  end
  else if AValue is TJSDataView then
  begin
    D := TJSDataView(AValue);
    B := D.Buffer;
  end
  else
    Fail('binary data must be an ArrayBuffer or view');
  if B = nil then
    Fail('buffer is detached');
  B.LockShared;
  try
    if B.Detached then
      Fail('buffer is detached');
    if T <> nil then
    begin
      if T.IsOutOfBounds then
        Fail('typed array is out of bounds');
      Off := T.ByteOffset;
      Len := T.ByteLength;
    end
    else if D <> nil then
    begin
      if D.IsOutOfBounds then
        Fail('DataView is out of bounds');
      Off := D.ByteOffset;
      Len := D.ByteLength;
    end
    else
      Len := B.ByteLength;
    if Len < 0 then
      Fail('invalid binary length');
    SetLength(Result, Len);
    if Len > 0 then
    begin
      P := B.Bytes;
      if P = nil then
        Fail('buffer has no data');
      Move((P + Off)^, Result[1], Len);
    end;
  finally
    B.UnlockShared;
  end;
end;

// Создаёт ArrayBuffer в heap движка и копирует в него байты; память
// учитывается через Register/NoteMemory.
// EN: Creates an engine-heap ArrayBuffer and copies bytes into it; memory is
// accounted through Register/NoteMemory.
function TJSFileSystem.NewArrayBufferFromBytes(
  const AData: AnsiString): TJSValue;
var
  B: TJSArrayBuffer;
  Proto: TJSObject;
begin
  Proto := FHeap.ArrayBufferPrototype;
  if Proto = nil then
    Proto := FHeap.ObjectPrototype;
  B := TJSArrayBuffer.Create(FHeap, Proto, Length(AData));
  FHeap.Register(B);
  if Length(AData) > 0 then
    Move(AData[1], B.Bytes^, Length(AData));
  Result := B;
end;

function TJSFileSystem.ReadFileCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Data: AnsiString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
  AsyncData: TJSValue;
begin
  Cb := AsyncCallback(AArgs, 2);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        AsyncData := ReadFileCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, AsyncData, True);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, True);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  RequireOption(fsoRead);
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  CheckEncoding(ArgValue(AArgs, 1));
  if not FileExists(UTF8Encode(Path)) then
    Fail('cannot open file for reading');
  Data := ReadBytes(Path);
  Result := FHeap.NewString(UTF8Decode(Data));
end;

function TJSFileSystem.WriteFileCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
begin
  Cb := AsyncCallback(AArgs, 3);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        WriteFileCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, FHeap.Undefined, False);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, False);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  CheckEncoding(ArgValue(AArgs, 2));
  if IsBinaryValue(ArgValue(AArgs, 1)) then
    WriteBytes(Path, ExtractBinary(ArgValue(AArgs, 1)), False)
  else
    WriteBytes(Path, UTF8Encode(ArgValue(AArgs, 1).ToString), False);
  Result := FHeap.Undefined;
end;

function TJSFileSystem.AppendFileCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
begin
  Cb := AsyncCallback(AArgs, 3);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        AppendFileCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, FHeap.Undefined, False);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, False);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  CheckEncoding(ArgValue(AArgs, 2));
  if IsBinaryValue(ArgValue(AArgs, 1)) then
    WriteBytes(Path, ExtractBinary(ArgValue(AArgs, 1)), True)
  else
    WriteBytes(Path, UTF8Encode(ArgValue(AArgs, 1).ToString), True);
  Result := FHeap.Undefined;
end;

function TJSFileSystem.ReadFileBinaryCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Data: AnsiString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
  AsyncData: TJSValue;
begin
  Cb := AsyncCallback(AArgs, 2);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        AsyncData := ReadFileBinaryCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, AsyncData, True);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, True);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  RequireOption(fsoRead);
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  if not FileExists(UTF8Encode(Path)) then
    Fail('cannot open file for reading');
  Data := ReadBytes(Path);
  Result := NewArrayBufferFromBytes(Data);
end;

function TJSFileSystem.WriteFileBinaryCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
begin
  Cb := AsyncCallback(AArgs, 3);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        WriteFileBinaryCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, FHeap.Undefined, False);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, False);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  WriteBytes(Path, ExtractBinary(ArgValue(AArgs, 1)), False);
  Result := FHeap.Undefined;
end;

function TJSFileSystem.AppendFileBinaryCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
begin
  Cb := AsyncCallback(AArgs, 3);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        AppendFileBinaryCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, FHeap.Undefined, False);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, False);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  WriteBytes(Path, ExtractBinary(ArgValue(AArgs, 1)), True);
  Result := FHeap.Undefined;
end;

function TJSFileSystem.ExistsCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
begin
  RequireOption(fsoMeta);
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  Result := FHeap.NewBoolean(FileExists(Path) or DirectoryExists(Path));
end;

// mtime отдаётся числом миллисекунд Unix epoch; для недоступного времени — 0.
// EN: mtime is returned as Unix-epoch milliseconds; unavailable time yields 0.
function TJSFileSystem.StatCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Obj: TJSObject;
  IsFile, IsDir: Boolean;
  Size: Int64;
  Age: LongInt;
  Ms: Int64;
  Stream: TFileStream;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
  AsyncData: TJSValue;
begin
  Cb := AsyncCallback(AArgs, 2);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        AsyncData := StatCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, AsyncData, True);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, True);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  RequireOption(fsoMeta);
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  IsFile := FileExists(Path);
  IsDir := DirectoryExists(Path);
  if (not IsFile) and (not IsDir) then
    Fail('no such file or directory');
  Size := 0;
  if IsFile then
  begin
    Stream := TFileStream.Create(UTF8Encode(Path),
      fmOpenRead or fmShareDenyWrite);
    try
      Size := Stream.Size;
    finally
      Stream.Free;
    end;
  end;
  Age := FileAge(UTF8Encode(Path));
  if Age = -1 then
    Ms := 0
  else
    Ms := Round((FileDateToDateTime(Age) - 25569.0) * 86400000.0);
  Obj := FHeap.NewObject(FHeap.ObjectPrototype);
  Obj.DefineDataProperty('size', FHeap.NewNumber(Size), False, True, True);
  Obj.DefineDataProperty('mtime', FHeap.NewNumber(Ms), False, True, True);
  Obj.DefineDataProperty('isFile', FHeap.NewBoolean(IsFile), False, True, True);
  Obj.DefineDataProperty('isDirectory', FHeap.NewBoolean(IsDir), False, True,
    True);
  Result := Obj;
end;

function TJSFileSystem.RemoveCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
begin
  Cb := AsyncCallback(AArgs, 2);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        RemoveCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, FHeap.Undefined, False);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, False);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  RequireOption(fsoDelete);
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  if not FileExists(Path) then
    Fail('no such file');
  if not SysUtils.DeleteFile(UTF8Encode(Path)) then
    Fail('cannot remove file');
  Result := FHeap.Undefined;
end;

function TJSFileSystem.RenameCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  OldPath, NewPath: UnicodeString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
begin
  Cb := AsyncCallback(AArgs, 3);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        RenameCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, FHeap.Undefined, False);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, False);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  RequireOption(fsoWrite);
  OldPath := ResolvePath(ArgValue(AArgs, 0).ToString);
  NewPath := ResolvePath(ArgValue(AArgs, 1).ToString);
  if not FileExists(OldPath) then
    Fail('no such file');
  if not SysUtils.RenameFile(UTF8Encode(OldPath), UTF8Encode(NewPath)) then
    Fail('cannot rename file');
  Result := FHeap.Undefined;
end;

function TJSFileSystem.MkdirCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
begin
  Cb := AsyncCallback(AArgs, 2);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        MkdirCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, FHeap.Undefined, False);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, False);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  RequireOption(fsoCreate);
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  if not SysUtils.CreateDir(UTF8Encode(Path)) then
    Fail('cannot create directory');
  Result := FHeap.Undefined;
end;

function TJSFileSystem.RmdirCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path: UnicodeString;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
begin
  Cb := AsyncCallback(AArgs, 2);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        RmdirCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, FHeap.Undefined, False);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, False);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  RequireOption(fsoDelete);
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  if not DirectoryExists(Path) then
    Fail('no such directory');
  if not SysUtils.RemoveDir(UTF8Encode(Path)) then
    Fail('cannot remove directory (not empty?)');
  Result := FHeap.Undefined;
end;

function TJSFileSystem.ReadDirCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  Path, Mask: UnicodeString;
  Arr: TJSArray;
  Rec: TSearchRec;
  Count: Integer;
  Cb: TJSFunction;
  SyncArgs: TJSValueList;
  AsyncData: TJSValue;
begin
  Cb := AsyncCallback(AArgs, 2);
  if Cb <> nil then
  begin
    SyncArgs := CopyPrefix(AArgs, AArgs.Count - 1);
    try
      try
        AsyncData := ReadDirCallback(AThis, SyncArgs, AUserData);
        QueueAsync(Cb, FHeap.Null, AsyncData, True);
      except
        on E: Exception do
          QueueAsync(Cb, ErrorValue(E), FHeap.Undefined, True);
      end;
    finally
      SyncArgs.Free;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  RequireOption(fsoList);
  Path := ResolvePath(ArgValue(AArgs, 0).ToString);
  if not DirectoryExists(Path) then
    Fail('no such directory');
  Arr := FHeap.NewArray(FHeap.ArrayPrototype);
  Count := 0;
  Mask := IncludeTrailingPathDelimiter(Path) + '*';
  if SysUtils.FindFirst(UTF8Encode(Mask), faAnyFile, Rec) = 0 then
  begin
    try
      repeat
        if (Rec.Name <> '.') and (Rec.Name <> '..') then
        begin
          Arr.Put(IntToStr(Count), FHeap.NewString(UTF8Decode(Rec.Name)), False);
          Inc(Count);
        end;
      until SysUtils.FindNext(Rec) <> 0;
    finally
      SysUtils.FindClose(Rec);
    end;
  end
  else
    Fail('cannot read directory');
  Result := Arr;
end;

end.
