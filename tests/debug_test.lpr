program debug_test;
{$mode objfpc
  EN: debug_test — M14 debugger check.
  Purpose: line/function/conditional/temporary/ignore breakpoints,
  pause/resume, step into/over/out, run-to-line, stack, locals/this, get/set,
  DebugEvaluate, exception pause plus generator/async resume and breakpoints. Test uses only public API.}{$H+}

{ debug_test — проверка отладчика M14. / Debugger (M14) tests.
  EN: Breakpoints, pause/resume/stepping, opCall accuracy, scope/eval, VM hooks and debug events.
  Назначение: line/function/conditional/temporary/ignore breakpoint-ы,
  pause/resume, step into/over/out, run-to-line, стек, locals/this, get/set,
  DebugEvaluate, пауза по исключению и resume/breakpoint в генераторе/async-функции. Тест использует
  только публичный API.
  EN: Purpose: covers breakpoints/stepping/run-to-line/stack/locals-this/get-set/DebugEvaluate/exception pause.
  EN: Uses only public API. }

uses
  SysUtils, jscore, jsengine;

type
  TProbe = class
  public
    Engine: TJSEngine;
    Mode: Integer;
    Events: Integer;
    LastReason: TJSDebugPauseReason;
    LastLine: Integer;
    LastSource: UnicodeString;
    LastFrames: Integer;
    procedure OnPause(AEngine: TJSEngine;
      AReason: TJSDebugPauseReason);
  end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('debug failed: ', AMessage);
    Halt(1);
  end;
end;

function LocalIndex(E: TJSEngine; AFrame: Integer;
  const AName: UnicodeString): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to E.DebugLocalCount(AFrame) - 1 do
    if E.DebugLocalName(AFrame, I) = AName then
      Exit(I);
end;

procedure TProbe.OnPause(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
var
  Idx: Integer;
begin
  Inc(Events);
  LastReason := AReason;
  LastLine := AEngine.DebugCurrentLine;
  LastSource := AEngine.DebugCurrentSource;
  LastFrames := AEngine.DebugFrameCount;
  Check(AEngine.DebugPaused, 'DebugPaused inside callback');

  case Mode of
    1:
      begin
        Check(AReason = dprBreakpoint, 'basic reason');
        Check(AEngine.DebugCurrentSource = 'debug-basic', 'basic source');
        Check(AEngine.DebugCurrentLine = 3, 'basic line');
        Check(AEngine.DebugFrameCount = 2, 'basic frame count');
        Check(AEngine.DebugFrameName(0) = 'add', 'basic top frame name');
        Check(AEngine.DebugFrameName(1) = '<global>', 'basic caller name');
        Check(AEngine.DebugFrameLine(0) = 3, 'basic top frame line');
        Check(AEngine.DebugFrameLine(1) = 7, 'basic caller line');
        Check(AEngine.DebugFrameThis(0).IsObject, 'basic this');
        Check(AEngine.DebugGetVariable('a', 0).NumberValue = 2, 'get a');
        Check(AEngine.DebugGetVariable('b', 0).NumberValue = 1, 'get b');
        Check(AEngine.DebugGetVariable('i', 0).NumberValue = 2,
          'closure/global i');
        Check(AEngine.DebugEvaluate('a + b', 0).NumberValue = 3,
          'debug evaluate');
        Idx := LocalIndex(AEngine, 0, 'a');
        Check(Idx >= 0, 'local a exists');
        Check(AEngine.DebugLocalValue(0, Idx).NumberValue = 2,
          'local a value');
        Check(LocalIndex(AEngine, 0, 's') >= 0, 'local s exists');
        try
          AEngine.Evaluate('1', 'nested');
          Check(False, 'Evaluate must be rejected while paused');
        except
          on EInvalidOp do
            ;
        end;
        try
          AEngine.CollectGarbage;
          Check(False, 'CollectGarbage must be rejected while paused');
        except
          on EInvalidOp do
            ;
        end;
        try
          AEngine.ProcessDeferred;
          Check(False, 'ProcessDeferred must be rejected while paused');
        except
          on EInvalidOp do
            ;
        end;
        AEngine.DebugSetVariable('a', AEngine.NewNumber(10), 0);
        Check(AEngine.DebugEvaluate('a', 0).NumberValue = 10, 'set variable');
        AEngine.DebugContinue;
      end;
    2:
      case Events of
        1:
          begin
            Check(AReason = dprBreakpoint, 'step entry reason');
            Check(AEngine.DebugFrameName(0) = 'f', 'step entry function');
            AEngine.DebugStepOver;
          end;
        2:
          begin
            Check(AReason = dprStep, 'first step over reason');
            Check(AEngine.DebugFrameName(0) = 'f', 'step still in f');
            Check(AEngine.DebugCurrentLine = 2, 'first step over line');
            AEngine.DebugStepOver;
          end;
        3:
          begin
            Check(AReason = dprStep, 'second step over reason');
            Check(AEngine.DebugCurrentLine = 3, 'second step over line');
            AEngine.DebugStepOut;
          end;
        4:
          begin
            Check(AReason = dprStep, 'step out reason');
            Check(AEngine.DebugFrameCount = 1, 'step out frame count');
            Check(AEngine.DebugFrameName(0) = '<global>', 'step out caller');
            Check(AEngine.DebugCurrentLine >= 6, 'step out caller line');
            AEngine.DebugContinue;
          end;
      else
        Check(False, 'unexpected step event');
      end;
    6:
      case Events of
        1:
          begin
            Check(AReason = dprPause, 'manual pause reason');
            Check(AEngine.DebugCurrentLine = 1, 'manual pause line');
            AEngine.DebugRunToLine(4);
          end;
        2:
          begin
            Check(AReason = dprStep, 'run-to-line reason');
            Check(AEngine.DebugCurrentLine = 4, 'run-to-line target');
            Check(AEngine.DebugGetVariable('a', 0).NumberValue = 3,
              'run-to-line stops before line');
            AEngine.DebugContinue;
          end;
      else
        Check(False, 'unexpected run-to-line event');
      end;
    8:
      begin
        Check(AReason = dprThrow, 'first-chance throw reason');
        Check(AEngine.DebugCurrentLine = 3, 'exception line');
        Check(AEngine.DebugCurrentException.ToString = 'boom',
          'exception value');
        AEngine.DebugContinue;
      end;
    9:
      begin
        Check(AReason = dprBreakpoint, 'ignore/temporary reason');
        Check(AEngine.DebugCurrentLine = 3, 'ignore line');
        AEngine.DebugContinue;
      end;
    10:
      begin
        Check(AReason = dprException, 'uncaught exception reason');
        Check(AEngine.DebugCurrentException.ToString = 'bad',
          'uncaught exception value');
        AEngine.DebugContinue;
      end;
    11:
      case Events of
        1:
          begin
            Check(AReason = dprCall, 'call reason');
            Check(AEngine.DebugFrameName(0) = 'f', 'call frame');
            Check(AEngine.DebugGetVariable('x', 0).NumberValue = 3,
              'call argument');
            AEngine.DebugContinue;
          end;
        2:
          begin
            Check(AReason = dprReturn, 'return reason');
            Check(AEngine.DebugFrameName(0) = 'f', 'return frame');
            Check(AEngine.DebugReturnValue.NumberValue = 8,
              'return value');
            Check(AEngine.DebugGetVariable('y', 0).NumberValue = 4,
              'return locals');
            AEngine.DebugContinue;
          end;
      else
        Check(False, 'unexpected call/return event');
      end;
    12:
      begin
        Check(AReason = dprBreakpoint, 'private breakpoint reason');
        Check(AEngine.DebugCurrentLine = 5, 'private breakpoint line');
        Check(AEngine.DebugEvaluate('this.#x', 0).NumberValue = 5,
          'private debug eval');
        Check(AEngine.DebugGetVariable('#x', 0).NumberValue = 5,
          'private get variable');
        AEngine.DebugSetVariable('#x', AEngine.NewNumber(7), 0);
        Check(AEngine.DebugEvaluate('this.#x', 0).NumberValue = 7,
          'private set variable');
        AEngine.DebugContinue;
      end;
    13:
      case Events of
        1:
          begin
            Check(AReason = dprBreakpoint, 'class step breakpoint');
            Check(AEngine.DebugCurrentLine = 5, 'class step line');
            AEngine.DebugStepOver;
          end;
        2:
          begin
            Check(AReason = dprStep, 'class step-over reason');
            Check(AEngine.DebugFrameName(0) = 'f', 'class step stays in caller');
            Check(AEngine.DebugCurrentLine = 6, 'class step-over line');
            AEngine.DebugContinue;
          end;
      else
        Check(False, 'unexpected class step event');
      end;
    14:
      case Events of
        1:
          begin
            Check(AReason = dprBreakpoint, 'finally breakpoint');
            Check(AEngine.DebugCurrentLine = 3, 'finally return line');
            AEngine.DebugStepOver;
          end;
        2:
          begin
            Check(AReason = dprStep, 'finally step reason');
            Check(AEngine.DebugCurrentLine = 5, 'finally block line');
            AEngine.DebugStepOver;
          end;
        3:
          begin
            Check(AReason = dprStep, 'finally exit step reason');
            Check(AEngine.DebugFrameName(0) = '<global>',
              'finally exits to caller');
            AEngine.DebugContinue;
          end;
      else
        Check(False, 'unexpected finally step event');
      end;
    18:
      begin
        Check(AReason = dprBreakpoint, 'async generator breakpoint reason');
        Check(AEngine.DebugFrameName(0) = 'ag', 'async generator frame');
        Check(AEngine.DebugCurrentLine = 5, 'async generator resume line');
        Check(AEngine.DebugGetVariable('b', 0).NumberValue = 5,
          'async generator local after resume');
        AEngine.DebugContinue;
      end;
    17:
      begin
        Check(AReason = dprBreakpoint, 'async breakpoint reason');
        Check(AEngine.DebugFrameName(0) = 'af', 'async frame');
        Check(AEngine.DebugCurrentLine = 4, 'async resume line');
        Check(AEngine.DebugGetVariable('b', 0).NumberValue = 5,
          'async local after resume');
        AEngine.DebugContinue;
      end;
    16:
      case Events of
        1:
          begin
            Check(AReason = dprBreakpoint, 'generator breakpoint reason');
            Check(AEngine.DebugFrameName(0) = 'gen', 'generator frame');
            Check(AEngine.DebugCurrentLine = 4, 'generator resume line');
            Check(AEngine.DebugGetVariable('b', 0).NumberValue = 5,
              'generator local after resume');
            AEngine.DebugStepOver;
          end;
        2:
          begin
            Check(AReason = dprStep, 'generator step reason');
            Check(AEngine.DebugFrameName(0) = 'gen', 'generator step frame');
            Check(AEngine.DebugCurrentLine = 5, 'generator step line');
            AEngine.DebugContinue;
          end;
      else
        Check(False, 'unexpected generator debug event');
      end;
    15:
      begin
        Check(AReason = dprBreakpoint, 'tdz breakpoint reason');
        Check(AEngine.DebugCurrentLine = 2, 'tdz line');
        Idx := LocalIndex(AEngine, 0, 'x');
        Check(Idx >= 0, 'tdz local exists');
        Check(AEngine.DebugLocalState(0, Idx) = dvsUninitialized,
          'tdz local state');
        Check(AEngine.DebugVariableState('x', 0) = dvsUninitialized,
          'tdz variable state');
        Check(AEngine.DebugVariableState('zzz', 0) = dvsMissing,
          'missing variable state');
        AEngine.DebugContinue;
      end;
  else
    Check(False, 'unexpected debug mode');
  end;
end;

procedure RunBasic;
var
  E: TJSEngine;
  P: TProbe;
  Id: Integer;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 1;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    Id := E.SetBreakpoint('debug-basic', 3, 'a == 2');
    Check(Id > 0, 'breakpoint id');
    Check(E.DebugBreakpointCount = 1, 'breakpoint count');
    Source :=
      'var total = 0;' + #10 +
      'function add(a, b) {' + #10 +
      '  var s = a + b;' + #10 +
      '  return s;' + #10 +
      '}' + #10 +
      'for (var i = 0; i < 3; i++) {' + #10 +
      '  total += add(i, 1);' + #10 +
      '}' + #10 +
      'total;';
    V := E.Evaluate(Source, 'debug-basic');
    Check(P.Events = 1, 'one conditional stop');
    Check(V.NumberValue = 14, 'set variable affects execution');
    Check(E.DebugBreakpointHitCount(Id) = 3, 'conditional hit count');
    E.ClearBreakpoint(Id);
    Check(E.DebugBreakpointCount = 0, 'clear breakpoint');
    E.DebugEnabled := False;
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunSteps;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 2;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.SetFunctionBreakpoint('f');
    Source :=
      'function f(x) {' + #10 +
      '  var y = x + 1;' + #10 +
      '  y = y * 2;' + #10 +
      '  return y;' + #10 +
      '}' + #10 +
      'var z = f(3);' + #10 +
      'z;';
    V := E.Evaluate(Source, 'debug-step');
    Check(P.Events = 4, 'step event count');
    Check(V.NumberValue = 8, 'step result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunToLine;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 6;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.DebugPause;
    Source :=
      'var a = 1;' + #10 +
      'a++;' + #10 +
      'a++;' + #10 +
      'a++;' + #10 +
      'a;';
    V := E.Evaluate(Source, 'debug-run');
    Check(P.Events = 2, 'run-to-line event count');
    Check(V.NumberValue = 4, 'run-to-line result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunException;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 8;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.DebugBreakOnException := True;
    E.OnDebugPause := @P.OnPause;
    Source :=
      'var caught;' + #10 +
      'try {' + #10 +
      '  throw "boom";' + #10 +
      '} catch (e) {' + #10 +
      '  caught = e;' + #10 +
      '}' + #10 +
      'caught;';
    V := E.Evaluate(Source, 'debug-exception');
    Check(P.Events = 1, 'exception event count');
    Check(V.ToString = 'boom', 'exception still caught');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunIgnoreTemporary;
var
  E: TJSEngine;
  P: TProbe;
  Id: Integer;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 9;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    Id := E.SetBreakpointEx('debug-ignore', 3, '', 1, True);
    E.SetBreakpointEnabled(Id, False);
    E.SetBreakpointEnabled(Id, True);
    Source :=
      'var n = 0;' + #10 +
      'for (var i = 0; i < 4; i++) {' + #10 +
      '  n++;' + #10 +
      '}' + #10 +
      'n;';
    V := E.Evaluate(Source, 'debug-ignore');
    Check(P.Events = 1, 'temporary stops once');
    Check(E.DebugBreakpointHitCount(Id) = 2, 'ignore hit count');
    Check(V.NumberValue = 4, 'ignore result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunUncaught;
var
  E: TJSEngine;
  P: TProbe;
  Source: UnicodeString;
  Raised: Boolean;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 10;
  P.Events := 0;
  Raised := False;
  try
    E.DebugEnabled := True;
    E.DebugBreakOnException := False;
    E.DebugBreakOnUncaughtException := True;
    E.OnDebugPause := @P.OnPause;
    Source :=
      'function boom() {' + #10 +
      '  throw "bad";' + #10 +
      '}' + #10 +
      'boom();';
    try
      E.Evaluate(Source, 'debug-uncaught');
    except
      on EJSThrow do
        Raised := True;
    end;
    Check(Raised, 'uncaught exception propagates');
    Check(P.Events = 1, 'uncaught exception event count');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunCallReturn;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 11;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.DebugBreakOnCall := True;
    E.DebugBreakOnReturn := True;
    E.OnDebugPause := @P.OnPause;
    Source :=
      'function f(x) {' + #10 +
      '  var y = x + 1;' + #10 +
      '  return y * 2;' + #10 +
      '}' + #10 +
      'f(3);';
    V := E.Evaluate(Source, 'debug-call-return');
    Check(P.Events = 2, 'call/return event count');
    Check(V.NumberValue = 8, 'call/return result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunPrivateEval;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 12;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.SetBreakpoint('debug-private', 5);
    Source :=
      'class A {' + #10 +
      '  #x = 5;' + #10 +
      '  get() {' + #10 +
      '    var y = 1;' + #10 +
      '    return this.#x + y;' + #10 +
      '  }' + #10 +
      '}' + #10 +
      'new A().get();';
    V := E.Evaluate(Source, 'debug-private');
    Check(P.Events = 1, 'private eval event count');
    Check(V.NumberValue = 8, 'private eval result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunClassStep;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 13;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.SetBreakpoint('debug-class-step', 5);
    Source :=
      'class C {' + #10 +
      '  m() { return 1; }' + #10 +
      '}' + #10 +
      'function f(c) {' + #10 +
      '  var x = c.m();' + #10 +
      '  var y = 2;' + #10 +
      '  return x + y;' + #10 +
      '}' + #10 +
      'f(new C());';
    V := E.Evaluate(Source, 'debug-class-step');
    Check(P.Events = 2, 'class step event count');
    Check(V.NumberValue = 3, 'class step result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunFinallyStep;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 14;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.SetBreakpoint('debug-finally-step', 3);
    Source :=
      'function g() {' + #10 +
      '  try {' + #10 +
      '    return 1;' + #10 +
      '  } finally {' + #10 +
      '    var z = 2;' + #10 +
      '  }' + #10 +
      '}' + #10 +
      'g();';
    V := E.Evaluate(Source, 'debug-finally-step');
    Check(P.Events = 3, 'finally step event count');
    Check(V.NumberValue = 1, 'finally step result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunVariableState;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 15;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.SetBreakpoint('debug-tdz', 2);
    Source :=
      'function f() {' + #10 +
      '  let x = 1;' + #10 +
      '  return x;' + #10 +
      '}' + #10 +
      'f();';
    V := E.Evaluate(Source, 'debug-tdz');
    Check(P.Events = 1, 'tdz event count');
    Check(V.NumberValue = 1, 'tdz result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunGenerator;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 16;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.SetBreakpoint('debug-generator', 4);
    Source :=
      'function* gen(a) {' + #10 +
      '  var b = a + 1;' + #10 +
      '  yield b;' + #10 +
      '  b = b + 1;' + #10 +
      '  return b;' + #10 +
      '}' + #10 +
      'var it = gen(4);' + #10 +
      'it.next();' + #10 +
      'var r = it.next();' + #10 +
      'r.value;';
    V := E.Evaluate(Source, 'debug-generator');
    Check(P.Events = 2, 'generator debug event count');
    Check(V.NumberValue = 6, 'generator debug result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunAsyncGenerator;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 18;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.SetBreakpoint('debug-async-gen', 5);
    Source :=
      'var agDbgResult;' + #10 +
      'async function* ag(a) {' + #10 +
      '  var b = a + 1;' + #10 +
      '  await 0;' + #10 +
      '  b = b + 1;' + #10 +
      '  yield b;' + #10 +
      '}' + #10 +
      'ag(4).next().then(function(r){ agDbgResult = r.value; });' + #10 +
      '1;';
    E.Evaluate(Source, 'debug-async-gen');
    Check(P.Events = 1, 'async generator debug event count');
    V := E.Evaluate('agDbgResult;', 'debug-async-gen-result');
    Check(V.NumberValue = 6, 'async generator debug result');
  finally
    E.Free;
    P.Free;
  end;
end;

procedure RunAsync;
var
  E: TJSEngine;
  P: TProbe;
  V: TJSValue;
  Source: UnicodeString;
begin
  E := TJSEngine.Create;
  P := TProbe.Create;
  P.Engine := E;
  P.Mode := 17;
  P.Events := 0;
  try
    E.DebugEnabled := True;
    E.OnDebugPause := @P.OnPause;
    E.SetBreakpoint('debug-async', 4);
    Source :=
      'var asyncDebugResult;' + #10 +
      'async function af(a) {' + #10 +
      '  var b = a + 1;' + #10 +
      '  await 0;' + #10 +
      '  b = b + 1;' + #10 +
      '  return b;' + #10 +
      '}' + #10 +
      'af(4).then(function(v){ asyncDebugResult = v; });' + #10 +
      '1;';
    E.Evaluate(Source, 'debug-async');
    Check(P.Events = 1, 'async debug event count');
    V := E.Evaluate('asyncDebugResult;', 'debug-async-result');
    Check(V.NumberValue = 6, 'async debug result');
  finally
    E.Free;
    P.Free;
  end;
end;

begin
  RunBasic;
  RunSteps;
  RunToLine;
  RunException;
  RunIgnoreTemporary;
  RunUncaught;
  RunCallReturn;
  RunPrivateEval;
  RunClassStep;
  RunFinallyStep;
  RunVariableState;
  RunGenerator;
  RunAsync;
  RunAsyncGenerator;
  WriteLn('debug ok');
end.
