program compile_test;
{$mode objfpc}{$H+}
uses SysUtils, Classes, jscore, jsast, jsparser, jscompiler, jsopcode, jsdisasm;
var
  Stream: TFileStream;
  Raw: AnsiString;
  Source: UnicodeString;
  Parser: TJSParser;
  Prog: TJSProgram;
  Heap: TJSHeap;
  Compiler: TJSCompiler;
  Proto: TJSFunctionProto;
begin
  if ParamCount < 1 then Halt(2);
  Heap := TJSHeap.Create;
  Stream := TFileStream.Create(ParamStr(1), fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Raw, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Raw[1], Stream.Size);
  finally
    Stream.Free;
  end;
  Source := UTF8Decode(Raw);
  Parser := TJSParser.Create(Source, ParamStr(1));
  try
    Prog := Parser.Parse;
    try
      Compiler := TJSCompiler.Create(Heap, ParamStr(1));
      try
        Proto := Compiler.CompileProgram(Prog);
        WriteLn('code=', Proto.Chunk.Code.Size, ' consts=', Proto.Chunk.Constants.Count,
          ' lines=', Proto.Chunk.Lines.Count);
        DumpProto(Proto);
        Proto.Release;
      finally
        Compiler.Free;
      end;
    finally
      Prog.Free;
    end;
  finally
    Parser.Free;
    Heap.Free;
  end;
end.
