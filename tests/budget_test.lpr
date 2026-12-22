program budget_test;
{$mode objfpc}{$H+}
uses
  SysUtils, jscore, jsengine;
var
  E: TJSEngine;
  F: TJSValue;
  Failed: Boolean;
begin
  Failed := False;
  E := TJSEngine.Create;
  try
    E.StepLimit := 10000;
    try
      E.Evaluate('while (true) {}', 'budget-step');
      WriteLn('FAIL: step limit did not fire');
      Failed := True;
    except
      on EJSBudgetExceeded do
        WriteLn('step budget ok');
    end;

    E.StepLimit := 0;
    E.ResetCancel;
    E.RequestCancel;
    try
      E.Evaluate('1 + 1', 'budget-cancel');
      WriteLn('FAIL: cancel did not fire');
      Failed := True;
    except
      on EJSBudgetExceeded do
        WriteLn('cancel ok');
    end;
    E.ResetCancel;

    E.TimeLimitMs := 30;
    try
      E.Evaluate('while (true) {}', 'budget-time');
      WriteLn('FAIL: time limit did not fire');
      Failed := True;
    except
      on EJSBudgetExceeded do
        WriteLn('time budget ok');
    end;
    E.TimeLimitMs := 0;

    // R-1a: backref-фрагмент NP-труден, поэтому защищён per-engine step
    // бюджетом и перехватываемым RangeError. Проверяем на маленьком лимите,
    // чтобы тест не зависел от абсолютной скорости машины.
    // EN: Backrefs make the fragment NP-hard, so it is protected by the
    // EN: per-engine step budget and a catchable RangeError. A small limit
    // EN: keeps this test independent of machine speed.
    E.RegExpStepLimit := 10000;
    try
      E.Evaluate('/^(a|aa)*\1b$/.test(Array(61).join("a"))', 'budget-regexp');
      WriteLn('FAIL: regexp step budget did not fire');
      Failed := True;
    except
      on Ex: EJSThrow do
        if Pos('regular expression too complex', Ex.Message) > 0 then
          WriteLn('regexp budget ok')
        else
        begin
          WriteLn('FAIL: unexpected regexp exception: ', Ex.Message);
          Failed := True;
        end;
    end;
    E.RegExpStepLimit := 100000000;

    E.Evaluate('function __loop(){ while (true) {} }', 'budget-deferred-def');
    F := E.GetGlobal('__loop');
    E.StepLimit := 10000;
    try
      E.PostCall(F, E.Global, nil);
      E.ProcessDeferred;
      WriteLn('FAIL: deferred budget did not fire');
      Failed := True;
    except
      on EJSBudgetExceeded do
        WriteLn('deferred budget ok');
    end;
    E.StepLimit := 0;
    E.ResetCancel;

    if E.Evaluate('1 + 2', 'budget-normal').ToNumber <> 3 then
    begin
      WriteLn('FAIL: engine not usable after budget exception');
      Failed := True;
    end;
  finally
    E.Free;
  end;
  if Failed then
    Halt(1);
end.
