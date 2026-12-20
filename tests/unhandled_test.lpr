program unhandled_test;
{$mode objfpc}{$H+}

{ unhandled_test — ASY-6: unhandled rejection diagnostics and microtask order.
  Проверяет host-event/счётчик, synchronous/microtask/late handling,
  производные rejections и FIFO-порядок Promise/queueMicrotask.
  EN: Checks the host event/counter, synchronous/microtask/late handling,
  derived rejections, and FIFO ordering of Promise/queueMicrotask. }

uses
  SysUtils, jscore, jsengine;

type
  TUnhandledProbe = class
  public
    Calls: Integer;
    LastReason: UnicodeString;
    procedure Handle(AEngine: TJSEngine; const AReason: TJSValue);
  end;

procedure TUnhandledProbe.Handle(AEngine: TJSEngine; const AReason: TJSValue);
begin
  Inc(Calls);
  if AReason = nil then
    LastReason := '<nil>'
  else
    LastReason := AReason.ToString;
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
  begin
    WriteLn('unhandled failed: ', AMessage);
    Halt(1);
  end;
end;

var
  E: TJSEngine;
  Probe: TUnhandledProbe;
  V: TJSValue;
  Before: Int64;
begin
  E := TJSEngine.Create;
  Probe := TUnhandledProbe.Create;
  try
    E.OnUnhandledRejection := @Probe.Handle;

    E.Evaluate('Promise.reject("direct");', 'unhandled-direct');
    Check(E.UnhandledRejectionCount = 1, 'direct count');
    Check(Probe.Calls = 1, 'direct event');
    Check(Probe.LastReason = 'direct', 'direct reason');

    Before := E.UnhandledRejectionCount;
    E.Evaluate('var hp = Promise.reject("handled");' +
      'hp.catch(function(){});', 'unhandled-sync-handled');
    Check(E.UnhandledRejectionCount = Before, 'synchronous handler suppresses');
    Check(Probe.Calls = 1, 'no event for synchronous handler');

    Before := E.UnhandledRejectionCount;
    E.Evaluate('var mp = Promise.reject("micro-handled");' +
      'Promise.resolve().then(function(){ mp.catch(function(){}); });',
      'unhandled-micro-handled');
    Check(E.UnhandledRejectionCount = Before, 'microtask handler suppresses');
    Check(Probe.Calls = 1, 'no event for microtask handler');

    Before := E.UnhandledRejectionCount;
    E.Evaluate('Promise.resolve().then(function(){ throw "boom"; });',
      'unhandled-derived');
    Check(E.UnhandledRejectionCount = Before + 1, 'derived rejection count');
    Check(Probe.LastReason = 'boom', 'derived rejection reason');

    Before := E.UnhandledRejectionCount;
    E.Evaluate('(async function(){ throw "async-boom"; })();',
      'unhandled-async');
    Check(E.UnhandledRejectionCount = Before + 1, 'async rejection count');
    Check(Probe.LastReason = 'async-boom', 'async rejection reason');

    E.Evaluate('var late = Promise.reject("late");', 'unhandled-late');
    Before := E.UnhandledRejectionCount;
    E.Evaluate('late.catch(function(){});', 'unhandled-late-handle');
    Check(E.UnhandledRejectionCount = Before, 'late handler after checkpoint');

    E.Evaluate('var order = [];' +
      'Promise.resolve().then(function(){ order.push("p1"); });' +
      'queueMicrotask(function(){ order.push("q"); });' +
      'Promise.resolve().then(function(){ order.push("p2"); });',
      'micro-order');
    V := E.GetGlobal('order');
    Check(V.AsObject.Get('0').ToString = 'p1', 'microtask order p1');
    Check(V.AsObject.Get('1').ToString = 'q', 'microtask order q');
    Check(V.AsObject.Get('2').ToString = 'p2', 'microtask order p2');

    E.Evaluate('var nested = [];' +
      'Promise.resolve().then(function(){' +
      '  nested.push("a");' +
      '  Promise.resolve().then(function(){ nested.push("b"); });' +
      '});' +
      'Promise.resolve().then(function(){ nested.push("c"); });',
      'micro-nested');
    V := E.GetGlobal('nested');
    Check(V.AsObject.Get('0').ToString = 'a', 'nested order a');
    Check(V.AsObject.Get('1').ToString = 'c', 'nested order c');
    Check(V.AsObject.Get('2').ToString = 'b', 'nested order b');

    WriteLn('unhandled ok');
  finally
    Probe.Free;
    E.Free;
  end;
end.
