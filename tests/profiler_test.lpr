program profiler_test;
{$mode objfpc}{$H+}

{ profiler_test — runtime-профилировщик TJSEngine: счётчики опкодов,
  sampling callback, reset, JSON snapshot и изоляция экземпляров. }

uses
  SysUtils, jscore, jsopcode, jsengine;

type
  TProfileProbe = class
  public
    Samples: Integer;
    SawHot: Boolean;
    SawSource: Boolean;
    SawValidPosition: Boolean;
    LastLine, LastColumn, LastOpcode, LastDepth: Integer;
    procedure OnSample(AEngine: TJSEngine; const ASourceName: UnicodeString;
      ALine, AColumn: Integer; const AFunctionName: UnicodeString;
      AOpcode, ADepth: Integer);
  end;

procedure TProfileProbe.OnSample(AEngine: TJSEngine;
  const ASourceName: UnicodeString; ALine, AColumn: Integer;
  const AFunctionName: UnicodeString; AOpcode, ADepth: Integer);
begin
  Inc(Samples);
  if AFunctionName = 'hot' then
    SawHot := True;
  if ASourceName = 'prof-sample.js' then
    SawSource := True;
  if (ALine > 0) and (AColumn > 0) and (ADepth > 0) then
    SawValidPosition := True;
  LastLine := ALine;
  LastColumn := AColumn;
  LastOpcode := AOpcode;
  LastDepth := ADepth;
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('profiler failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E, Other: TJSEngine;
  Probe: TProfileProbe;
  V: TJSValue;
  Snap: TJSValue;
  I: Integer;
  Sum, Total, BeforeSamples: Int64;
  Snapshot: UnicodeString;
begin
  E := TJSEngine.Create;
  Other := TJSEngine.Create;
  Probe := TProfileProbe.Create;
  try
    Check(not E.ProfilerEnabled, 'profiler disabled by default');
    Check(E.ProfilerInstructionCount = 0, 'initial instruction count');
    Check(E.ProfilerOpcodeCount(-1) = 0, 'invalid opcode count low');
    Check(E.ProfilerOpcodeCount(300) = 0, 'invalid opcode count high');

    E.ProfilerSampleInterval := 25;
    E.OnProfileSample := @Probe.OnSample;
    E.StartProfiler;
    Check(E.ProfilerEnabled, 'StartProfiler enables');

    V := E.Evaluate(
      'function hot(n) { var s = 0; for (var i = 0; i < n; i++) s += i;' +
      ' return s; } hot(200);', 'prof-sample.js');
    Check(V.ToString = '19900', 'profiled script result');
    E.StopProfiler;
    Check(not E.ProfilerEnabled, 'StopProfiler disables');

    Total := E.ProfilerInstructionCount;
    Check(Total > 500, 'instruction counter accumulated');
    Sum := 0;
    for I := 0 to 255 do
      Sum := Sum + E.ProfilerOpcodeCount(I);
    Check(Sum = Total, 'opcode counts sum to instruction count');
    Check(E.ProfilerOpcodeCount(Ord(opLoadConst)) > 0,
      'load_const opcode counted');
    Check(E.ProfilerOpcodeName(Ord(opLoadConst)) = 'load_const',
      'opcode name');

    Check(E.ProfilerSamples > 0, 'sample callback fired');
    Check(Probe.Samples = E.ProfilerSamples, 'probe matches sample count');
    Check(Probe.SawHot, 'sample callback saw hot function');
    Check(Probe.SawSource, 'sample callback saw source name');
    Check(Probe.SawValidPosition, 'sample callback has line/column/depth');
    Check((Probe.LastOpcode >= 0) and (Probe.LastOpcode <= 255),
      'sample opcode range');

    // После StopProfiler счётчики не растут.
    E.Evaluate('var stopped = 1; stopped + 1;', 'prof-stopped.js');
    Check(E.ProfilerInstructionCount = Total,
      'stopped profiler does not count');

    Snapshot := E.ProfilerSnapshotJSON;
    Snap := E.ParseJSON(Snapshot);
    Check(Snap.IsObject, 'snapshot is JSON object');
    Check(TJSObject(Snap).Get('enabled').ToBoolean = False,
      'snapshot enabled false');
    Check(Trunc(TJSObject(Snap).Get('instructions').ToNumber) =
      Total, 'snapshot instructions');
    Check(Trunc(TJSObject(Snap).Get('samples').ToNumber) =
      Probe.Samples, 'snapshot samples');
    Check(TJSObject(Snap).Get('opcodes').IsObject,
      'snapshot opcodes object');
    Check(Trunc(TJSObject(TJSObject(Snap).Get('opcodes')).Get(
      'load_const').ToNumber) = E.ProfilerOpcodeCount(Ord(opLoadConst)),
      'snapshot opcode value');

    E.ResetProfiler;
    Check(E.ProfilerInstructionCount = 0, 'reset instructions');
    Check(E.ProfilerSamples = 0, 'reset samples');
    Check(E.ProfilerOpcodeCount(Ord(opLoadConst)) = 0,
      'reset opcode counts');

    // Второй engine изолирован: его профилировщик выключен и не влияет на
    // счётчики/сэмплы первого.
    Check(not Other.ProfilerEnabled, 'other engine profiler disabled');
    Check(Other.ProfilerInstructionCount = 0, 'other engine counters zero');
    BeforeSamples := Probe.Samples;
    Other.Evaluate('var q = 1; q + 1;', 'other-prof.js');
    Check(Other.ProfilerInstructionCount = 0,
      'other engine stopped does not count');
    Check(Probe.Samples = BeforeSamples,
      'other engine does not invoke first engine callback');

    E.StartProfiler;
    E.Evaluate('var z = 2; z * 3;', 'e-prof.js');
    E.StopProfiler;
    Check(E.ProfilerInstructionCount > 0, 'resumed profiler counts');
    Check(Other.ProfilerInstructionCount = 0,
      'second engine remains isolated');

    WriteLn('profiler ok');
  finally
    Probe.Free;
    Other.Free;
    E.Free;
  end;
end.
