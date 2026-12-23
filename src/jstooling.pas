unit jstooling;
{$mode objfpc}{$H+}

{ jstooling — host-facing tooling extensions (W6 product surface).
  Назначение: глобальный объект `console` (log/info/warn/error/debug),
  который маршрутизирует вывод через штатный механизм `print` конкретного
  экземпляра TJSEngine (включая host-override print у UI/CLI/runner).
  Устройство: TJSConsoleSupport — per-engine объект без глобального
  изменяемого состояния; методы console получают текущее глобальное `print`
  из FGlobal и вызывают его через TJSVM.CallScript, поэтому переопределение
  print хостом автоматически действует и для console. Если print удалён или
  не является функцией, используется тот же UTF-8 формат, что у встроенного
  print (аргументы через пробел + перевод строки).
  EN: Host-facing tooling extensions (W6): per-engine `console` object
  (log/info/warn/error/debug) routed through the engine's existing `print`
  mechanism (including host overrides). No global mutable state. If `print` is
  missing, falls back to the same UTF-8 space-joined output as built-in print.
  Runtime-профилировщик (счётчики опкодов и sampling callback) реализован в
  jsvm.pas (minimal hooks) и экспортируется через TJSEngine/JS-agnostic host
  API; compile-time `-dJS_OP_PROFILE` продолжает работать. DAP/remote debugging
  остаётся отдельным host-адаптером и в этот модуль не входит.
  EN: Runtime profiling (opcode counters and sampling callback) lives in the
  minimal jsvm hooks and is exposed via TJSEngine host API; compile-time
  `-dJS_OP_PROFILE` still works. DAP/remote debugging remains a separate host
  adapter outside this unit.
  Связи: используется jsengine.pas; зависит от jscore/jsvm. }

interface

uses
  SysUtils, jscore, jsvm;

type
  TJSConsoleSupport = class
  private
    FHeap: TJSHeap;
    FGlobal: TJSObject;
    FVM: TJSVM;
    function LogCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure DefineMethod(AObject: TJSObject; const AName: AnsiString;
      ALength: Integer);
  public
    constructor Create(AHeap: TJSHeap; AGlobal: TJSObject; AVM: TJSVM);
    procedure Setup;
  end;

implementation

constructor TJSConsoleSupport.Create(AHeap: TJSHeap; AGlobal: TJSObject;
  AVM: TJSVM);
begin
  inherited Create;
  FHeap := AHeap;
  FGlobal := AGlobal;
  FVM := AVM;
end;

procedure TJSConsoleSupport.DefineMethod(AObject: TJSObject;
  const AName: AnsiString; ALength: Integer);
begin
  AObject.DefineDataProperty(UnicodeString(AName),
    FHeap.NewNativeFunction(UnicodeString(AName), ALength, @LogCallback, nil),
    True, False, True);
end;

// Все методы console выводят одинаково: аргументы передаются в глобальный
// print (который умеет UTF-8 и может быть переопределён хостом). Возврат
// всегда undefined, независимо от результата print.
// EN: All console methods forward arguments to the global `print` function
// (UTF-8 and host-overridable) and always return undefined.
function TJSConsoleSupport.LogCallback(const AThis: TJSValue;
  AArgs: TJSValueList; AUserData: Pointer): TJSValue;
var
  PrintVal: TJSValue;
  EmptyArgs: TJSValueList;
  S, Part: UnicodeString;
  I: Integer;
begin
  PrintVal := FGlobal.Get('print');
  if PrintVal is TJSFunction then
  begin
    if AArgs <> nil then
      FVM.CallScript(TJSFunction(PrintVal), FGlobal, AArgs)
    else
    begin
      EmptyArgs := TJSValueList.Create;
      try
        FVM.CallScript(TJSFunction(PrintVal), FGlobal, EmptyArgs);
      finally
        EmptyArgs.Free;
      end;
    end;
    Result := FHeap.Undefined;
    Exit;
  end;
  // Fallback без host-print: сохраняем совместимость с встроенным print
  // (значения через пробел, UTF-8, перевод строки).
  S := '';
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
    begin
      if I > 0 then
        S := S + ' ';
      Part := AArgs.ValueAt(I).ToString;
      S := S + Part;
    end;
  WriteLn(UTF8Encode(S));
  Result := FHeap.Undefined;
end;

procedure TJSConsoleSupport.Setup;
var
  ConsoleObj: TJSObject;
begin
  ConsoleObj := FHeap.NewObjectWithClass(FHeap.ObjectPrototype, 'Console');
  DefineMethod(ConsoleObj, 'log', 0);
  DefineMethod(ConsoleObj, 'info', 0);
  DefineMethod(ConsoleObj, 'warn', 0);
  DefineMethod(ConsoleObj, 'error', 0);
  DefineMethod(ConsoleObj, 'debug', 0);
  FGlobal.DefineDataProperty('console', ConsoleObj, True, False, True);
end;

end.
