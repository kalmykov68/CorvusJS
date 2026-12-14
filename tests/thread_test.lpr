program thread_test;
{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes, jsengine, jscore;

type
  TWorker = class(TThread)
  private
    FId: Integer;
    FOk: Boolean;
    FError: string;
    FValue: Double;
  protected
    procedure Execute; override;
  public
    constructor Create(AId: Integer);
    property Ok: Boolean read FOk;
    property ErrorText: string read FError;
    property Value: Double read FValue;
  end;

constructor TWorker.Create(AId: Integer);
begin
  inherited Create(True);
  FId := AId;
  FOk := False;
  FreeOnTerminate := False;
end;

procedure TWorker.Execute;
var
  Engine: TJSEngine;
  V: TJSValue;
  Source: UnicodeString;
begin
  Engine := TJSEngine.Create;
  try
    Engine.GCThreshold := 500;
    Source := 'var n = 0; for (var i = 0; i < 2000; i++) ' +
      '{ var o = {x:i}; n += o.x - o.x; }' +
      'for (var i = 0; i < 100; i++) n += ' +
      UnicodeString(IntToStr(FId)) + ';';
    Engine.Evaluate(Source, 'thread');
    V := Engine.GetGlobal('n');
    FValue := V.ToNumber;
    FOk := V.IsNumber and (V.NumberValue = 100 * FId);
  except
    on E: Exception do
    begin
      FOk := False;
      FError := E.ClassName + ': ' + E.Message;
    end;
  end;
  Engine.Free;
end;

var
  Workers: array[0..7] of TWorker;
  I: Integer;
  AllOk: Boolean;
begin
  for I := 0 to 7 do
  begin
    Workers[I] := TWorker.Create(I + 1);
    Workers[I].Start;
  end;
  AllOk := True;
  for I := 0 to 7 do
  begin
    Workers[I].WaitFor;
    if not Workers[I].Ok then
    begin
      AllOk := False;
      WriteLn('worker ', I + 1, ' failed: ', Workers[I].ErrorText, ' value=', Workers[I].Value:0:0, ' expected=', 100 * (I + 1));
    end;
    Workers[I].Free;
  end;
  if AllOk then
  begin
    WriteLn('threads ok');
    ExitCode := 0;
  end
  else
  begin
    WriteLn('threads failed');
    ExitCode := 1;
  end;
end.
