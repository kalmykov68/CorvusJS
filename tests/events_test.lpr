program events_test;
{$mode objfpc}{$H+}
uses
  SysUtils, jscore, jsengine;
var
  E: TJSEngine;
  F: TJSValue;
  Token: Int64;
  Args: TJSValueList;
  Failed: Boolean;
begin
  Failed := False;
  E := TJSEngine.Create;
  try
    E.Evaluate('var got = "";', 'events-init');
    F := E.Evaluate('(function (a, b) { got = a + ":" + b; })', 'events-cb');
    Token := E.RegisterEventHandler('changed', F);
    if E.EventHandlerCount <> 1 then
    begin
      WriteLn('FAIL: event handler not registered');
      Failed := True;
    end;

    E.CollectGarbage;
    Args := TJSValueList.Create;
    try
      Args.AddValue(E.NewString('left'));
      Args.AddValue(E.NewString('right'));
      if E.EmitEvent('changed', Args) <> 1 then
      begin
        WriteLn('FAIL: event handler not emitted');
        Failed := True;
      end;
    finally
      Args.Free;
    end;
    if E.Evaluate('got', 'events-check').ToString <> 'left:right' then
    begin
      WriteLn('FAIL: event handler result');
      Failed := True;
    end;

    if E.EmitEvent('unknown', nil) <> 0 then
    begin
      WriteLn('FAIL: unknown event emitted');
      Failed := True;
    end;

    if not E.UnregisterEventHandler(Token) then
    begin
      WriteLn('FAIL: unregister returned false');
      Failed := True;
    end;
    if E.EventHandlerCount <> 0 then
    begin
      WriteLn('FAIL: handler not unregistered');
      Failed := True;
    end;
    if E.EmitEvent('changed', nil) <> 0 then
    begin
      WriteLn('FAIL: unregistered handler still emitted');
      Failed := True;
    end;

    E.RegisterEventHandler('a', E.Evaluate('(function () { got = "a"; })', 'events-a'));
    E.RegisterEventHandler('a', E.Evaluate('(function () { got = got + "b"; })', 'events-b'));
    if E.EmitEvent('a', nil) <> 2 then
    begin
      WriteLn('FAIL: multiple handlers');
      Failed := True;
    end;
    if E.Evaluate('got', 'events-multi').ToString <> 'ab' then
    begin
      WriteLn('FAIL: multiple handler results');
      Failed := True;
    end;
    E.ClearEventHandlers;
    if E.EventHandlerCount <> 0 then
    begin
      WriteLn('FAIL: clear handlers');
      Failed := True;
    end;
  finally
    E.Free;
  end;
  if Failed then
    Halt(1)
  else
    WriteLn('events ok');
end.
