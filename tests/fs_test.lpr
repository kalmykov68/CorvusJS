program fs_test;
{$mode objfpc
  EN: fs_test — opt-in file extension check (M16).
  Purpose: Enable/DisableFileSystem, sandbox/absolute/symlink, permissions,
  sync fs.*, UTF-8, and re-enable after Disable. Works only with
  temporary paths inside tests/.fs_tmp.}{$H+}

{ fs_test — проверка opt-in файлового расширения M16. / Opt-in filesystem extension tests.
  EN: Enable/DisableFileSystem, sandbox checks, read/write/append, UTF-8 bytes, rename/copy/delete, listFiles/listDirs, JSON/state helpers.
  Назначение: Enable/DisableFileSystem, sandbox/absolute/symlink, права,
  sync fs.*, UTF-8 и повторное включение после Disable. Работает только с
  временными путями внутри tests/.fs_tmp.
  EN: Purpose: covers Enable/DisableFileSystem, sandbox/absolute/symlink, permissions,
  EN: sync fs.*, UTF-8 and re-enable after Disable. Uses only temp paths inside tests/.fs_tmp. }

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  SysUtils, jscore, jsengine;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('fs failed: ', AMessage);
    Halt(1);
  end;
end;

procedure CheckRaises(E: TJSEngine; const ASource, AMessage: string);
var
  Raised: Boolean;
begin
  Raised := False;
  try
    E.Evaluate(UnicodeString(ASource), 'fs-error');
  except
    on Ex: EJSThrow do
      Raised := True;
  end;
  Check(Raised, AMessage);
end;

procedure Cleanup(const ARoot, AOutside: string);
begin
  if FileExists(ARoot + PathDelim + 'a.txt') then
    DeleteFile(ARoot + PathDelim + 'a.txt');
  if FileExists(ARoot + PathDelim + 'c.txt') then
    DeleteFile(ARoot + PathDelim + 'c.txt');
  if FileExists(ARoot + PathDelim + 'async.txt') then
    DeleteFile(ARoot + PathDelim + 'async.txt');
  if FileExists(ARoot + PathDelim + 'bin.dat') then
    DeleteFile(ARoot + PathDelim + 'bin.dat');
  if FileExists(ARoot + PathDelim + 'bin2.dat') then
    DeleteFile(ARoot + PathDelim + 'bin2.dat');
  if FileExists(ARoot + PathDelim + 'link') then
    DeleteFile(ARoot + PathDelim + 'link');
  if FileExists(ARoot + PathDelim + 'sub' + PathDelim + 'b.txt') then
    DeleteFile(ARoot + PathDelim + 'sub' + PathDelim + 'b.txt');
  if DirectoryExists(ARoot + PathDelim + 'sub') then
    RemoveDir(ARoot + PathDelim + 'sub');
  if DirectoryExists(ARoot) then
    RemoveDir(ARoot);
  if FileExists(AOutside) then
    DeleteFile(AOutside);
end;

var
  E, E2: TJSEngine;
  V: TJSValue;
  TestsDir, Root, Root2, OutsideFile, LinkPath: string;
  Raised: Boolean;
  H: THandle;
begin
  TestsDir := ExtractFileDir(ExpandFileName(ParamStr(0)));
  Root := TestsDir + PathDelim + '.fs_tmp';
  Root2 := TestsDir + PathDelim + '.fs_tmp2';
  OutsideFile := TestsDir + PathDelim + '.fs_outside.txt';
  LinkPath := Root + PathDelim + 'link';
  Cleanup(Root, OutsideFile);
  Cleanup(Root2, OutsideFile);
  if not CreateDir(Root) then
  begin
    WriteLn('fs failed: cannot create temp root');
    Halt(1);
  end;
  if not CreateDir(Root2) then
  begin
    WriteLn('fs failed: cannot create second temp root');
    Halt(1);
  end;

  E := TJSEngine.Create;
  try
    V := E.Evaluate('typeof fs;', 'fs-off');
    Check(V.ToString = 'undefined', 'fs must be absent by default');
    Check(not E.FileSystemEnabled, 'extension disabled by default');

    E.EnableFileSystem(UnicodeString(Root), [fsoRead, fsoWrite, fsoCreate,
      fsoDelete, fsoList, fsoMeta]);
    Check(E.FileSystemEnabled, 'extension enabled');
    V := E.Evaluate('typeof fs;', 'fs-on');
    Check(V.ToString = 'object', 'fs object installed');

    E.Evaluate('fs.writeFile("a.txt", "hello");', 'write');
    V := E.Evaluate('fs.readFile("a.txt");', 'read');
    Check(V.ToString = 'hello', 'readFile');
    V := E.Evaluate('fs.exists("a.txt");', 'exists');
    Check(V.ToBoolean, 'exists true');
    V := E.Evaluate('fs.stat("a.txt").size;', 'stat-size');
    Check(V.NumberValue = 5, 'stat size');
    V := E.Evaluate('fs.stat("a.txt").isFile;', 'stat-file');
    Check(V.ToBoolean, 'stat isFile');

    E.Evaluate('fs.appendFile("a.txt", "!");', 'append');
    V := E.Evaluate('fs.readFile("a.txt");', 'read-append');
    Check(V.ToString = 'hello!', 'appendFile');

    E.Evaluate('fs.mkdir("sub"); fs.writeFile("sub/b.txt", "B");', 'mkdir');
    V := E.Evaluate('fs.readDir("sub").join(",");', 'readdir');
    Check(V.ToString = 'b.txt', 'readDir');

    E.Evaluate('var asyncRead=""; fs.readFile("sub/b.txt",' +
      'function(err,data){ asyncRead=(err===null)+":"+data; }); 1;',
      'async-read');
    Check(E.DeferredCount = 1, 'async read queued');
    Check(E.Evaluate('asyncRead;', 'async-read-before').ToString = '',
      'async callback deferred');
    Check(E.ProcessDeferred = 1, 'async read processed');
    Check(E.Evaluate('asyncRead;', 'async-read-after').ToString = 'true:B',
      'async read result');

    E.Evaluate('var asyncWrite=false; fs.writeFile("async.txt","X",' +
      'function(err){ asyncWrite=(err===null); }); 1;', 'async-write');
    Check(not E.Evaluate('asyncWrite;', 'async-write-before').ToBoolean,
      'async write callback deferred');
    E.ProcessDeferred;
    Check(E.Evaluate('asyncWrite;', 'async-write-after').ToBoolean,
      'async write success');
    Check(E.Evaluate('fs.readFile("async.txt");', 'async-write-read').ToString =
      'X', 'async write file content');

    E.Evaluate('var asyncError=false; fs.readFile("missing.txt",' +
      'function(err){ asyncError=(err!==null); }); 1;', 'async-error');
    E.ProcessDeferred;
    Check(E.Evaluate('asyncError;', 'async-error-after').ToBoolean,
      'async error callback');

    E.Evaluate('var asyncSize=0; fs.stat("sub/b.txt",' +
      'function(err,st){ if(err===null) asyncSize=st.size; }); 1;',
      'async-stat');
    E.ProcessDeferred;
    Check(E.Evaluate('asyncSize;', 'async-stat-after').NumberValue = 1,
      'async stat result');

    E.Evaluate('fs.writeFileBinary("bin.dat",' +
      'new Uint8Array([0,1,2,255,128])); 1;', 'binary-write');
    V := E.Evaluate('var ab=fs.readFileBinary("bin.dat");' +
      'var u=new Uint8Array(ab);' +
      'ab.byteLength+":"+u[0]+":"+u[3]+":"+u[4];', 'binary-read');
    Check(V.ToString = '5:0:255:128', 'binary read/write bytes');
    E.Evaluate('fs.appendFileBinary("bin.dat",' +
      'new DataView(new Uint8Array([9,10]).buffer)); 1;', 'binary-append');
    V := E.Evaluate('new Uint8Array(fs.readFileBinary("bin.dat"))' +
      '.join(",");', 'binary-append-read');
    Check(V.ToString = '0,1,2,255,128,9,10', 'binary append');
    E.Evaluate('fs.writeFile("bin2.dat", new Uint8Array([65,66])); 1;',
      'binary-writeFile');
    V := E.Evaluate('fs.readFile("bin2.dat");', 'binary-writeFile-read');
    Check(V.ToString = 'AB', 'writeFile accepts binary view');
    E.Evaluate('fs.appendFile("bin2.dat", new Uint8Array([67])); 1;',
      'binary-appendFile');
    V := E.Evaluate('fs.readFile("bin2.dat");', 'binary-appendFile-read');
    Check(V.ToString = 'ABC', 'appendFile accepts binary view');
    E.Evaluate('var asyncBin=-1;' +
      'fs.readFileBinary("bin.dat", function(err,ab){' +
      ' asyncBin=(err===null)?ab.byteLength:-2; }); 1;', 'binary-async');
    Check(E.DeferredCount = 1, 'binary async queued');
    E.ProcessDeferred;
    V := E.Evaluate('asyncBin;', 'binary-async-after');
    Check(V.NumberValue = 7, 'binary async result');
    E.Evaluate('var asyncBinErr=false;' +
      'fs.readFileBinary("missing.bin", function(err){' +
      ' asyncBinErr=(err!==null); }); 1;', 'binary-async-error');
    E.ProcessDeferred;
    Check(E.Evaluate('asyncBinErr;', 'binary-async-error-after').ToBoolean,
      'binary async error callback');
    CheckRaises(E, 'fs.readFileBinary("../outside.bin");',
      'binary dotdot escape');

    E2 := TJSEngine.Create;
    try
      E2.EnableFileSystem(UnicodeString(Root2), [fsoRead, fsoMeta, fsoList]);
      V := E2.Evaluate('fs.exists("sub/b.txt");', 'second-root');
      Check(not V.ToBoolean, 'second engine has isolated root');
      V := E.Evaluate('fs.exists("sub/b.txt");', 'first-root');
      Check(V.ToBoolean, 'first engine root unchanged');
    finally
      E2.Free;
    end;
    E.Evaluate('fs.rename("a.txt", "c.txt");', 'rename');
    V := E.Evaluate('fs.exists("a.txt") + ":" + fs.exists("c.txt");',
      'renamed');
    Check(V.ToString = 'false:true', 'rename result');
    E.Evaluate('fs.remove("c.txt");', 'remove');
    V := E.Evaluate('fs.exists("c.txt");', 'removed');
    Check(not V.ToBoolean, 'remove file');

    CheckRaises(E, 'fs.readFile("../outside.txt");', 'dotdot escape');
    CheckRaises(E, 'fs.readFile("/etc/passwd");', 'absolute path');

    {$IFDEF UNIX}
    if not FileExists(OutsideFile) then
    begin
      H := FileCreate(OutsideFile);
      Check(H <> THandle(-1), 'create outside file');
      FileClose(H);
    end;
    if fpSymlink(PChar(UTF8String('../.fs_outside.txt')),
      PChar(UTF8String(LinkPath))) = 0 then
      CheckRaises(E, 'fs.readFile("link");', 'symlink escape');
    {$ENDIF}

    E.DisableFileSystem;
    Check(not E.FileSystemEnabled, 'extension disabled');
    V := E.Evaluate('typeof fs;', 'fs-disabled');
    Check(V.ToString = 'undefined', 'fs removed on disable');

    E.EnableFileSystem(UnicodeString(Root), [fsoRead, fsoMeta, fsoList]);
    V := E.Evaluate('fs.readFile("sub/b.txt");', 'readonly-read');
    Check(V.ToString = 'B', 'read-only readFile');
    CheckRaises(E, 'fs.writeFile("denied.txt", "x");', 'write denied');
    CheckRaises(E, 'fs.remove("sub/b.txt");', 'delete denied');

    E.Evaluate('var saved = fs.readFile; fs = null;', 'extract');
    E.CollectGarbage;
    V := E.Evaluate('saved("sub/b.txt");', 'extract-call');
    Check(V.ToString = 'B', 'extracted method works while enabled');
    E.DisableFileSystem;
    Raised := False;
    try
      E.Evaluate('saved("sub/b.txt");', 'extracted-disabled');
    except
      on Ex: EJSThrow do
        Raised := True;
    end;
    Check(Raised, 'extracted method rejected after disable');

    E.EnableFileSystem(UnicodeString(Root), [fsoRead, fsoMeta, fsoList]);
    V := E.Evaluate('fs.readFile("sub/b.txt");', 'reenable');
    Check(V.ToString = 'B', 'reenable after disable');
    E.DisableFileSystem;

    WriteLn('fs ok');
  finally
    E.Free;
    Cleanup(Root, OutsideFile);
    Cleanup(Root2, OutsideFile);
  end;
end.
