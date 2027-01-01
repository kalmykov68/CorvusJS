unit jsdisasm;
{$mode objfpc}{$H+}

{ jsdisasm — дизассемблер байт-кода.
  Назначение: печатает прототипы функций, пул констант, инструкции, номера
  строк и вложенные функции для отладки и тестов компилятора.
  Устройство: читает TJSChunk через ReadOp/ReadOperand и LineForPC; рекурсивно
  обходит константы-прототипы.
  Связи: зависит только от jsopcode/jscore; в основном пути VM не используется.
  EN: Purpose: prints function protos/const pool/instructions/lines/nested functions for debugging.
  EN: Design: reads TJSChunk via ReadOp/ReadOperand/LineForPC; walks nested proto constants recursively.
  EN: Links: depends only on jsopcode/jscore; not used in main VM path.

  EN: jsdisasm — bytecode disassembler.
  Purpose: prints function prototypes, constant pool, instructions, line numbers,
  and nested functions for debugging and compiler tests.
  Design: reads TJSChunk via ReadOp/ReadOperand and LineForPC; recursively walks
  prototype constants.
  Links: depends only on jsopcode/jscore; not used in the main VM path. }

interface

uses
  SysUtils, jsopcode, jscore;

procedure DumpProto(AProto: TJSFunctionProto);
procedure DumpChunk(AChunk: TJSChunk);

implementation

// Человекочитаемое представление константы; вне диапазона печатает #index.
// EN: Human-readable constant representation; prints #index when out of range.
function ConstText(AChunk: TJSChunk; AIndex: Integer): AnsiString;
var
  C: TJSConstant;
begin
  if (AIndex < 0) or (AIndex >= AChunk.Constants.Count) then
    Exit('#' + IntToStr(AIndex));
  C := AChunk.Constants.ConstantAt(AIndex);
  case C.Kind of
    ckValue:
      Result := '<value ' + AnsiString(C.Value.ToString) + '>';
    ckName:
      Result := '<name ' + AnsiString(C.Name) + '>';
    ckFunction:
      Result := '<function ' + AnsiString(C.FunctionProto.Name) + '/p' +
        IntToStr(C.FunctionProto.ParamCount) + '>';
    ckRegExp:
      Result := '</' + AnsiString(C.RegExpPattern) + '/' +
        AnsiString(C.RegExpFlags) + '>';
  else
    Result := '<?>';
  end;
end;

// Печатает пул констант и инструкции; строка/колонка выводятся только при
// смене записи таблицы.
// EN: Prints constant pool and instructions; line/column are printed only when the table entry
// EN: changes.
procedure DumpChunk(AChunk: TJSChunk);
var
  PC, Operand, Line, Col, LastLine: Integer;
  Op: TJSOPCode;
begin
  WriteLn('-- constants --');
  for PC := 0 to AChunk.Constants.Count - 1 do
    WriteLn(PC, ': ', ConstText(AChunk, PC));
  WriteLn('-- code --');
  LastLine := -1;
  PC := 0;
  while PC < AChunk.Code.Size do
  begin
    if AChunk.LineForPC(PC, Line, Col) and (Line <> LastLine) then
    begin
      WriteLn('   ; line ', Line, ':', Col);
      LastLine := Line;
    end;
    Op := AChunk.ReadOp(PC);
    Operand := AChunk.ReadOperand(PC);
    Write(PC:6, ' ', JSOpName(Op));
    case Op of
      opLoadConst, opGetProp, opDupGetProp, opGetThisProp, opPutProp, opDeleteProp,
      opLoadName, opStoreName, opDeclareVar, opDeleteName:
        Write(' ', Operand, ' ', ConstText(AChunk, Operand));
    else
      if Operand <> 0 then
        Write(' ', Operand);
    end;
    WriteLn;
    Inc(PC, JSOpSize);
  end;
end;

procedure DumpProto(AProto: TJSFunctionProto);
var
  I: Integer;
  C: TJSConstant;
begin
  WriteLn('== proto ', AProto.Name, ' params=', AProto.ParamCount,
    ' strict=', AProto.IsStrict, ' ==');
  DumpChunk(AProto.Chunk);
  for I := 0 to AProto.Chunk.Constants.Count - 1 do
  begin
    C := AProto.Chunk.Constants.ConstantAt(I);
    if (C.Kind = ckFunction) and (C.FunctionProto <> nil) then
      DumpProto(C.FunctionProto);
  end;
end;

end.
