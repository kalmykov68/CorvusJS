program protect_test;
{$mode objfpc}{$H+}
uses
  SysUtils, jscore, jsengine;
var
  E: TJSEngine;
  V, P: TJSValue;
  Token: Int64;
  Failed: Boolean;
begin
  Failed := False;
  E := TJSEngine.Create;
  try
    E.DebugValueLifetime := True;

    V := E.NewNumber(42);
    E.CollectGarbage;
    try
      V.ToNumber;
      WriteLn('FAIL: unprotected value survived GC');
      Failed := True;
    except
      on EJSValueLifetimeError do
        WriteLn('unprotected value detected');
    end;

    P := E.NewNumber(7);
    Token := E.Protect(P);
    E.CollectGarbage;
    if P.ToNumber <> 7 then
    begin
      WriteLn('FAIL: protected value was lost');
      Failed := True;
    end;
    E.Unprotect(Token);
    E.CollectGarbage;
    try
      P.ToNumber;
      WriteLn('FAIL: unregistered value survived GC');
      Failed := True;
    except
      on EJSValueLifetimeError do
        WriteLn('unregistered value detected');
    end;

    try
      E.Protect(V);
      WriteLn('FAIL: Protect accepted dead value');
      Failed := True;
    except
      on EJSValueLifetimeError do
        WriteLn('dead Protect detected');
    end;
  finally
    E.Free;
  end;
  if Failed then
    Halt(1);
end.
