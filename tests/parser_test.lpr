program parser_test;
{$mode objfpc}{$H+}
uses SysUtils, Classes, jsast, jsparser, jslexer;
var
  Stream: TFileStream;
  Raw: AnsiString;
  Source: UnicodeString;
  Parser: TJSParser;
  Prog: TJSProgram;
begin
  if ParamCount < 1 then Halt(2);
  Stream := TFileStream.Create(ParamStr(1), fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Raw, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Raw[1], Stream.Size);
  finally
    Stream.Free;
  end;
  Source := UTF8Decode(Raw);
  begin
    Parser := TJSParser.Create(Source, ParamStr(1));
    try
      try
        Prog := Parser.Parse;
        try
          WriteLn('statements=', Prog.Body.Count, ' strict=', Prog.IsStrict);
        finally
          Prog.Free;
        end;
      except
        on E: EJSSyntaxError do
        begin
          WriteLn('SyntaxError: ', E.Message, ' at ', E.Line, ':', E.Column);
          Halt(1);
        end;
      end;
    finally
      Parser.Free;
    end;
  end;
end.
