program intl_file_test;
{$mode objfpc}{$H+}

{ intl_file_test — C4b external Intl locale loading via TJSEngine. }

uses
  SysUtils, Classes, jscore, jsengine;

const
  FILE_BASE = '.intl_custom.json';
  JSON_DATA =
    '{"locale":"it-IT","numberingSystem":"latn","calendar":"gregory",' +
    '"number":{"decimal":",","group":".","percent":"%",' +
    '"percentSpace":false,"percentBefore":true,' +
    '"currencyAfter":true,"currencySpace":true},' +
    '"date":{"order":"DMY","dateSeparator":".","dateTimeSeparator":" ", ' +
    '"hour12":false,"hourCycle":"h23","am":"AM","pm":"PM"},' +
    '"currencies":{"EUR":"€"}}';

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('intl_file failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E, Other: TJSEngine;
  L: TStringList;
  V: TJSValue;
  FileName: string;
begin
  FileName := ExtractFilePath(ParamStr(0)) + FILE_BASE;
  L := TStringList.Create;
  try
    L.Text := JSON_DATA;
    L.SaveToFile(FileName);
  finally
    L.Free;
  end;
  E := TJSEngine.Create;
  Other := TJSEngine.Create;
  try
    E.LoadIntlLocale(UTF8Decode(FileName));
    V := E.Evaluate('new Intl.NumberFormat("it-IT").format(1234.5)', 'intl-file');
    Check(V.ToString = '1.234,5', 'loaded grouping/decimal');
    V := E.Evaluate('new Intl.NumberFormat("it-IT", {style:"currency",' +
      'currency:"EUR"}).format(1234.5)', 'intl-file-currency');
    Check(Pos('1.234,50', V.ToString) = 1, 'loaded currency');
    V := E.Evaluate('new Intl.NumberFormat("it-IT").formatToParts(1234.5)[1].type',
      'intl-file-parts');
    Check(V.ToString = 'group', 'loaded formatToParts');
    V := E.Evaluate('new Intl.NumberFormat("it-IT",' +
      '{style:"percent"}).format(0.42)', 'intl-file-percent');
    Check(V.ToString = '%42', 'loaded percentBefore');
    V := E.Evaluate('new Intl.DateTimeFormat("it-IT", {year:"numeric",' +
      'month:"numeric",day:"numeric"}).format(new Date(2020,0,2))',
      'intl-file-date');
    Check(V.ToString = '02.01.2020', 'loaded date order');
    V := E.Evaluate('new Intl.DateTimeFormat("it-IT").resolvedOptions().hourCycle',
      'intl-file-hourcycle');
    Check(V.ToString = 'h23', 'loaded hourCycle');
    V := E.Evaluate('new Intl.NumberFormat("it-IT").resolvedOptions().' +
      'numberingSystem', 'intl-file-numbering');
    Check(V.ToString = 'latn', 'loaded numberingSystem');
    V := E.Evaluate('Intl.NumberFormat.supportedLocalesOf(["it-IT"]).length',
      'intl-file-supported');
    Check(V.ToNumber = 1, 'loaded locale supported');

    V := Other.Evaluate('new Intl.NumberFormat("it-IT").resolvedOptions().locale',
      'intl-other-locale');
    Check(V.ToString = 'en-US', 'locale is per-engine');
    V := Other.Evaluate('Intl.NumberFormat.supportedLocalesOf(["it-IT"]).length',
      'intl-other-supported');
    Check(V.ToNumber = 0, 'loaded locale not global');

    WriteLn('intl file ok');
  finally
    E.Free;
    Other.Free;
    DeleteFile(FileName);
  end;
end.
