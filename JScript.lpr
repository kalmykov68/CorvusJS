program JScript;
{$mode objfpc}{$H+}

{ CorvusJS — CLI-обёртка над TJSEngine.
  Назначение: запуск файла сценария, кода из -e, help и интерактивный REPL.
  Устройство: создаёт отдельный TJSEngine на запуск; REPL держит один движок на
  сессию, печатает completion value, поддерживает многострочный ввод по
  пробному парсингу и команды .help/.exit/.quit/.clear. Ошибки REPL не
  завершают сессию; prompts печатаются только для TTY.
  Связи: использует публичный jsengine и парсер для проверки незавершённого
  ввода.
  EN: Purpose: run script file, -e code, help and interactive REPL.
  EN: Design: separate TJSEngine per run; REPL keeps one engine per session,
  EN: prints completion value, supports multiline input via trial parsing and
  EN: .help/.exit/.quit/.clear. REPL errors do not terminate session; prompts only for TTY.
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
  SysUtils, jscore, jslexer, jsast, jsparser, jscompiler, jsengine;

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

procedure PrintUsage;
begin
  WriteLn('usage: JScript file.js');
  WriteLn('       JScript -e "code"');
  WriteLn('       JScript --debug file.js');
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
  else
    RunFile(ParamStr(1));
end.
