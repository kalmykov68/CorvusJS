program lexer_dump;
{$mode objfpc}{$H+}

uses
  SysUtils, Classes, jslexer;

var
  Stream: TFileStream;
  Raw: AnsiString;
  Source: UnicodeString;
  Lexer: TJSLexer;
  Token: TToken;
  Kind: TTokenKind;
begin
  if ParamCount < 1 then
  begin
    WriteLn('usage: lexer_dump file.js');
    Halt(2);
  end;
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
    Lexer := TJSLexer.Create(Source, ParamStr(1));
    try
      repeat
        Token := Lexer.NextToken;
        Kind := Token.Kind;
        Write(Ord(Kind), ' ', UTF8Encode(Token.Text));
        if Kind = tkString then
          Write(' str=', UTF8Encode(Token.StringValue));
        if Kind = tkNumber then
          Write(' num=', Token.NumberValue:0:6);
        if Kind = tkRegExp then
          Write(' re=', UTF8Encode(Token.RegExpPattern), '/',
            UTF8Encode(Token.RegExpFlags));
        WriteLn(' @', Token.Line, ':', Token.Column,
          ' nl=', Token.NewlineBefore,
          ' oct=', Token.IsLegacyOctal);
        Token.Free;
      until Kind = tkEOF;
    finally
      Lexer.Free;
    end;
  end;
end.
