unit mainunit;

{$mode objfpc}{$H+}

{ mainunit — учебный GUI-пример CorvusJS: редактор и отладчик.
  Назначение: показать минимальный, но рабочий host на Lazarus/LCL:
  редактирование JavaScript, запуск через TJSEngine, breakpoint-ы,
  пошаговое выполнение, call stack, locals и watch-выражения.
  Устройство: форма владеет одним TJSEngine; print() регистрируется как
  native-функция и пишет в нижнюю вкладку Output. Отладчик движка
  синхронный: во время OnDebugPause пример прокручивает очередь LCL
  (Application.ProcessMessages), пока пользователь не выберет Continue,
  Step Into/Over/Out или Stop. Это упрощённый, но честный пример;
  production-хост обычно выносит выполнение в отдельный поток.
  Связи: публичный API — jsengine (TJSEngine), типы отладочных событий —
  jsdebug; сам движок не зависит от этого примера и от LCL. }

{ EN: mainunit — educational CorvusJS GUI example: editor and debugger.
  EN: Purpose: show a minimal working Lazarus/LCL host: edit JavaScript,
  EN: run via TJSEngine, line breakpoints, stepping, call stack, locals and
  EN: watch expressions.
  EN: Design: the form owns one TJSEngine; print() is a native function that
  EN: writes to the Output tab. The engine debugger is synchronous: while
  EN: OnDebugPause runs, the example pumps the LCL queue until the user picks
  EN: Continue/Step/Stop. A production host would normally move execution to
  EN: a worker thread.
  EN: Links: public API is jsengine (TJSEngine), debug event types are in
  EN: jsdebug; the engine itself does not depend on this example or LCL. }

interface

uses
  Classes, SysUtils, StrUtils, Forms, Controls, Graphics, Dialogs, ComCtrls, Menus,
  ActnList, ExtCtrls, StdCtrls, SynEdit, SynEditTypes, SynEditMiscClasses,
  SynHighlighterJScript, LCLProc,
  jscore, jsengine, jsdebug;

type
  // Команда, которую пользователь выбрал на паузе. OnDebugPause не может
  // вернуться, пока команда не задана: иначе движок продолжит выполнение.
  // EN: Command selected by the user while paused. OnDebugPause must not
  // return before a command is set, otherwise the engine continues.
  TDebugCommand = (dcNone, dcContinue, dcStepInto, dcStepOver, dcStepOut,
    dcStop);

  // Breakpoint-ы в примере хранятся как номера строк редактора. Перед
  // запуском они переносятся в TJSEngine через SetBreakpoint.
  // EN: Breakpoints are editor line numbers in this example. They are copied
  // into TJSEngine via SetBreakpoint before a debug run.
  TBreakpointLine = class
  public
    Line: Integer;
    constructor Create(ALine: Integer);
  end;

  { TMainForm — окно примера: редактор, вывод и панели отладчика.
    EN: TMainForm — example window: editor, output and debugger panels. }

  TMainForm = class(TForm)
    ActionList1: TActionList;
    ImageList1: TImageList;
    MessagesList: TListBox;
    MainMenu1: TMainMenu;
    EditorPanel: TPanel;
    BottomPanel: TPanel;
    TopPanel: TPanel;
    Splitter1: TSplitter;
    StatusBar1: TStatusBar;
    Editor: TSynEdit;
    SynJScriptSyn1: TSynJScriptSyn;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    // Один экземпляр движка на форму; освобождается только в FormDestroy.
    // EN: One engine per form; freed only in FormDestroy.
    FEngine: TJSEngine;
    // FSourceName — имя, под которым исходник регистрируется в отладчике
    // (совпадает с именем в breakpoint-ах); FSourcePath — путь для Save.
    // EN: FSourceName is the debugger source name (matches breakpoints);
    // FSourcePath is the file path used by Save.
    FSourceName: UnicodeString;
    FSourcePath: string;
    // Динамически создаваемые панели и вкладки. LFM содержит только каркас,
    // поэтому пример не зависит от версии SynEdit/LCL designer.
    // EN: Runtime-created panels/tabs. The LFM contains only the skeleton, so
    // the example does not depend on a particular designer version.
    FOutput: TMemo;
    FCallStack: TListBox;
    FLocals: TListBox;
    FWatchExpr: TEdit;
    FWatchResult: TListBox;
    FPages: TPageControl;
    FOutputSheet: TTabSheet;
    FWatchSheet: TTabSheet;
    FToolbar: TToolBar;
    FBtnRun: TToolButton;
    FBtnDebug: TToolButton;
    FBtnContinue: TToolButton;
    FBtnStepInto: TToolButton;
    FBtnStepOver: TToolButton;
    FBtnStepOut: TToolButton;
    FBtnStop: TToolButton;
    FBtnBreakpoint: TToolButton;
    // Breakpoints как TBreakpointLine; FAtPause истинно только внутри
    // OnDebugPause, когда UI прокручивает сообщения.
    // EN: Breakpoints as TBreakpointLine; FAtPause is true only inside
    // OnDebugPause while the UI pumps messages.
    FBreakpoints: TList;
    FDebugging: Boolean;
    FAtPause: Boolean;
    FCommand: TDebugCommand;
    FSelectedFrame: Integer;
    // Строка, на которой сейчас стоит отладчик (0 = паузы нет). Нужна для
    // подсветки текущей строки в редакторе.
    // EN: Line where the debugger is currently stopped (0 = not paused). Used
    // to highlight the current line in the editor.
    FCurrentDebugLine: Integer;
    // Построение UI и меню.
    procedure CreateToolbar;
    procedure CreateMenus;
    procedure CreateDebugPages;
    procedure AddMenuItem(AParent: TMenuItem; const ACaption: string;
      const AShortCut: string; AHandler: TNotifyEvent);
    // Вывод в нижнюю панель.
    procedure AddMessage(const AText: string);
    // Управление breakpoint-ами редактора.
    function LookupBreakpoint(ALine: Integer): TBreakpointLine;
    procedure ToggleBreakpoint;
    procedure RebuildBreakpoints;
    procedure ClearBreakpoints;
    // Отладочные представления.
    procedure ClearDebugViews;
    procedure UpdateDebugViews;
    procedure UpdateActionState;
    // Подсветка breakpoint-ов и текущей строки отладчика.
    procedure SpecialLineMarkup(Sender: TObject; Line: Integer;
      var Special: Boolean; Markup: TSynSelectedColor);
    // Запуск и обработчик синхронной паузы движка.
    procedure RunScript(ADebug: Boolean);
    procedure DebugPauseHandler(AEngine: TJSEngine;
      AReason: TJSDebugPauseReason);
    function PrintCallback(const AThis: TJSValue; AArgs: TJSValueList;
      AUserData: Pointer): TJSValue;
    procedure WriteOutputLine(const AText: string);
    procedure NewFile(Sender: TObject);
    procedure OpenFile(Sender: TObject);
    procedure SaveFile(Sender: TObject);
    procedure SaveFileAs(Sender: TObject);
    procedure ExitApp(Sender: TObject);
    procedure RunClicked(Sender: TObject);
    procedure DebugClicked(Sender: TObject);
    procedure ContinueClicked(Sender: TObject);
    procedure StepIntoClicked(Sender: TObject);
    procedure StepOverClicked(Sender: TObject);
    procedure StepOutClicked(Sender: TObject);
    procedure StopClicked(Sender: TObject);
    procedure BreakpointClicked(Sender: TObject);
    procedure CallStackChanged(Sender: TObject);
    procedure WatchKeyPress(Sender: TObject; var Key: Char);
    procedure EvaluateWatch(Sender: TObject);
  public

  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

const
  DEFAULT_SOURCE =
    'function fib(n) {' + LineEnding +
    '  if (n < 2) return n;' + LineEnding +
    '  return fib(n - 1) + fib(n - 2);' + LineEnding +
    '}' + LineEnding +
    'var total = 0;' + LineEnding +
    'for (var i = 0; i < 7; i++) {' + LineEnding +
    '  var value = fib(i);' + LineEnding +
    '  total += value;' + LineEnding +
    '  print("fib(" + i + ") = " + value);' + LineEnding +
    '}' + LineEnding +
    'print("total = " + total);';

constructor TBreakpointLine.Create(ALine: Integer);
begin
  inherited Create;
  Line := ALine;
end;

// Преобразование UnicodeString (внутренний формат движка) в UTF-8 string
// для LCL-контролов.
// EN: UnicodeString (engine format) to UTF-8 string for LCL controls.
function U(const S: UnicodeString): string;
begin
  Result := UTF8Encode(S);
end;

function DebugReasonText(AReason: TJSDebugPauseReason): string; forward;

// Безопасное строковое представление JS-значения: ToString может бросить
// JS-исключение (например, для объекта с плохим toString), а отладчик не
// должен падать из-за этого.
// EN: Safe JS value rendering: ToString may throw (bad user toString), and
// the debugger must not crash because of it.
function SafeValueText(const AValue: TJSValue): string;
begin
  if AValue = nil then
    Exit('undefined');
  try
    Result := U(AValue.ToString);
  except
    on E: Exception do
      Result := '<' + E.ClassName + '>';
  end;
end;

// Все сообщения примера идут в одну вкладку Output.
// EN: All example messages go to the single Output tab.
procedure TMainForm.AddMessage(const AText: string);
begin
  WriteOutputLine(AText);
end;

// Добавляет строку и прокручивает Memo вниз. SelStart/SelLength ставим
// после Text, чтобы каретка оказалась в конце.
// EN: Append a line and scroll the memo; SelStart/SelLength at the end moves
// the caret to the bottom.
procedure TMainForm.WriteOutputLine(const AText: string);
begin
  if FOutput = nil then
    Exit;
  FOutput.Lines.Add(AText);
  FOutput.SelStart := Length(FOutput.Text);
  FOutput.SelLength := 0;
end;

// Глобальная JS-функция print(...). Аргументы соединяются пробелом и
// пишутся в Output. AThis/AUserData здесь не нужны.
// EN: Global JS print(...). Arguments are space-joined and written to Output;
// AThis/AUserData are unused here.
function TMainForm.PrintCallback(const AThis: TJSValue; AArgs: TJSValueList;
  AUserData: Pointer): TJSValue;
var
  I: Integer;
  S: string;
begin
  S := '';
  if AArgs <> nil then
    for I := 0 to AArgs.Count - 1 do
    begin
      if I > 0 then
        S := S + ' ';
      S := S + SafeValueText(AArgs.ValueAt(I));
    end;
  WriteOutputLine(S);
  Result := FEngine.UndefinedValue;
end;

// Инициализация примера: начальное состояние, стартовый исходник, движок и
// динамические панели. Важно: print() регистрируется до первого Evaluate.
// EN: Example bootstrap: initial state, sample source, engine and runtime
// panels. print() is registered before the first Evaluate.
procedure TMainForm.FormCreate(Sender: TObject);
begin
  FSourceName := 'sample.js';
  FSourcePath := '';
  FBreakpoints := TList.Create;
  FSelectedFrame := 0;
  FCommand := dcNone;
  FSelectedFrame := 0;
  FCurrentDebugLine := 0;
  FDebugging := False;
  FAtPause := False;

  // Каркас из LFM дополняем до рабочего окна.
  // EN: Extend the LFM skeleton into the working window.
  Caption := 'CorvusJS UI';
  Width := 1000;
  Height := 700;
  BottomPanel.Height := 250;
  TopPanel.Height := 34;
  MessagesList.Visible := False;

  // Настройки редактора и демонстрационная программа. Именно её удобно
  // отлаживать: fib даёт вложенные кадры, цикл — повторные breakpoint-ы.
  // EN: Editor settings and the demo program. fib provides nested frames and
  // the loop provides repeated breakpoint hits.
  Editor.Gutter.AutoSize := True;
  Editor.Options := Editor.Options + [eoSmartTabs];
  Editor.TabWidth := 2;
  Editor.Lines.Text := DEFAULT_SOURCE;
  Editor.CaretY := 1;
  Editor.CaretX := 1;
  Editor.OnSpecialLineMarkup := @SpecialLineMarkup;

  // Движок создаётся один раз на форму. Callback print() получает Self как
  // UserData, но использует поля формы, поэтому дополнительное состояние не
  // требуется.
  // EN: One engine per form. print() gets Self as UserData but uses form
  // fields, so no extra state is needed.
  FEngine := TJSEngine.Create;
  FEngine.RegisterFunction('print', @PrintCallback, Self);

  CreateToolbar;
  CreateMenus;
  CreateDebugPages;
  UpdateActionState;
  StatusBar1.SimpleText := 'Ready';
  AddMessage('CorvusJS UI: ' + U(FSourceName));
  AddMessage('F5 Run, F9 Debug, F8 Step Into, F7 Step Over, Shift+F8 Step Out.');
end;

// Освобождение принадлежащих форме объектов. OnDebugPause снимаем до Free:
// движок не должен вызвать UI после уничтожения формы.
// EN: Release form-owned objects. Clear OnDebugPause before Free so the
// engine cannot call back into a destroyed UI.
procedure TMainForm.FormDestroy(Sender: TObject);
var
  I: Integer;
begin
  if FEngine <> nil then
  begin
    FEngine.OnDebugPause := nil;
    FEngine.Free;
    FEngine := nil;
  end;
  if FBreakpoints <> nil then
  begin
    for I := 0 to FBreakpoints.Count - 1 do
      TObject(FBreakpoints.Items[I]).Free;
    FBreakpoints.Free;
    FBreakpoints := nil;
  end;
end;

// Небольшой helper, чтобы не дублировать создание TMenuItem.
// EN: Small helper to avoid repeating TMenuItem setup.
procedure TMainForm.AddMenuItem(AParent: TMenuItem; const ACaption: string;
  const AShortCut: string; AHandler: TNotifyEvent);
var
  Item: TMenuItem;
begin
  Item := TMenuItem.Create(AParent);
  Item.Caption := ACaption;
  if AShortCut <> '' then
    Item.ShortCut := TextToShortCut(AShortCut);
  Item.OnClick := AHandler;
  AParent.Add(Item);
end;

// Меню создаются кодом: так пример остаётся компактным и не требует
// правки LFM при добавлении пунктов.
// EN: Menus are created in code, keeping the example compact and avoiding LFM
// edits when items are added.
procedure TMainForm.CreateMenus;
var
  FileMenu, RunMenu, DebugMenu: TMenuItem;
begin
  FileMenu := TMenuItem.Create(MainMenu1);
  FileMenu.Caption := '&File';
  MainMenu1.Items.Add(FileMenu);
  AddMenuItem(FileMenu, '&New', 'Ctrl+N', @NewFile);
  AddMenuItem(FileMenu, '&Open...', 'Ctrl+O', @OpenFile);
  AddMenuItem(FileMenu, '&Save', 'Ctrl+S', @SaveFile);
  AddMenuItem(FileMenu, 'Save &As...', '', @SaveFileAs);
  AddMenuItem(FileMenu, '-', '', nil);
  AddMenuItem(FileMenu, 'E&xit', 'Alt+X', @ExitApp);

  RunMenu := TMenuItem.Create(MainMenu1);
  RunMenu.Caption := '&Run';
  MainMenu1.Items.Add(RunMenu);
  AddMenuItem(RunMenu, '&Run', 'F5', @RunClicked);
  AddMenuItem(RunMenu, '&Debug', 'F9', @DebugClicked);
  AddMenuItem(RunMenu, '&Stop', 'Shift+F5', @StopClicked);

  DebugMenu := TMenuItem.Create(MainMenu1);
  DebugMenu.Caption := '&Debug';
  MainMenu1.Items.Add(DebugMenu);
  AddMenuItem(DebugMenu, '&Continue', '', @ContinueClicked);
  AddMenuItem(DebugMenu, 'Step &Into', 'F8', @StepIntoClicked);
  AddMenuItem(DebugMenu, 'Step &Over', 'F7', @StepOverClicked);
  AddMenuItem(DebugMenu, 'Step &Out', 'Shift+F8', @StepOutClicked);
  AddMenuItem(DebugMenu, '-', '', nil);
  AddMenuItem(DebugMenu, 'Toggle &Breakpoint', 'Ctrl+F8', @BreakpointClicked);
end;

// Toolbar дублирует основные действия. Кнопки шагов и Continue выключены,
// пока выполнение не стоит на паузе (см. UpdateActionState).
// EN: Toolbar mirrors the main actions. Step/Continue buttons are disabled
// until execution is paused (see UpdateActionState).
procedure TMainForm.CreateToolbar;
var
  Sep: TToolButton;
begin
  FToolbar := TToolBar.Create(Self);
  FToolbar.Parent := TopPanel;
  FToolbar.Align := alClient;
  FToolbar.ShowCaptions := True;
  FToolbar.Images := ImageList1;
  FToolbar.EdgeBorders := [];

  FBtnRun := TToolButton.Create(Self);
  FBtnRun.Parent := FToolbar;
  FBtnRun.Caption := 'Run';
  FBtnRun.OnClick := @RunClicked;

  FBtnDebug := TToolButton.Create(Self);
  FBtnDebug.Parent := FToolbar;
  FBtnDebug.Caption := 'Debug';
  FBtnDebug.OnClick := @DebugClicked;

  Sep := TToolButton.Create(Self);
  Sep.Parent := FToolbar;
  Sep.Style := tbsSeparator;

  FBtnContinue := TToolButton.Create(Self);
  FBtnContinue.Parent := FToolbar;
  FBtnContinue.Caption := 'Continue';
  FBtnContinue.OnClick := @ContinueClicked;

  FBtnStepInto := TToolButton.Create(Self);
  FBtnStepInto.Parent := FToolbar;
  FBtnStepInto.Caption := 'Step Into';
  FBtnStepInto.OnClick := @StepIntoClicked;

  FBtnStepOver := TToolButton.Create(Self);
  FBtnStepOver.Parent := FToolbar;
  FBtnStepOver.Caption := 'Step Over';
  FBtnStepOver.OnClick := @StepOverClicked;

  FBtnStepOut := TToolButton.Create(Self);
  FBtnStepOut.Parent := FToolbar;
  FBtnStepOut.Caption := 'Step Out';
  FBtnStepOut.OnClick := @StepOutClicked;

  Sep := TToolButton.Create(Self);
  Sep.Parent := FToolbar;
  Sep.Style := tbsSeparator;

  FBtnStop := TToolButton.Create(Self);
  FBtnStop.Parent := FToolbar;
  FBtnStop.Caption := 'Stop';
  FBtnStop.OnClick := @StopClicked;

  FBtnBreakpoint := TToolButton.Create(Self);
  FBtnBreakpoint.Parent := FToolbar;
  FBtnBreakpoint.Caption := 'Breakpoint';
  FBtnBreakpoint.OnClick := @BreakpointClicked;
end;

// Нижняя панель: Output, Call Stack, Locals и Watch. Watch состоит из
// списка результатов и строки ввода; Enter и кнопка Evaluate делают одно и
// то же.
// EN: Bottom panel: Output, Call Stack, Locals and Watch. Watch combines a
// result list and an input line; Enter and Evaluate do the same.
procedure TMainForm.CreateDebugPages;
var
  Pages: TPageControl;
  Sheet: TTabSheet;
  Panel: TPanel;
  Btn: TButton;

  function NewPage(const ACaption: string): TTabSheet;
  begin
    Result := TTabSheet.Create(Pages);
    Result.PageControl := Pages;
    Result.Caption := ACaption;
  end;

begin
  Pages := TPageControl.Create(Self);
  Pages.Parent := BottomPanel;
  Pages.Align := alClient;
  FPages := Pages;

  Sheet := NewPage('Output');
  FOutputSheet := Sheet;
  FOutput := TMemo.Create(Sheet);
  FOutput.Parent := Sheet;
  FOutput.Align := alClient;
  FOutput.ReadOnly := True;
  FOutput.ScrollBars := ssAutoBoth;
  FOutput.WordWrap := False;

  Sheet := NewPage('Call Stack');
  FCallStack := TListBox.Create(Sheet);
  FCallStack.Parent := Sheet;
  FCallStack.Align := alClient;
  FCallStack.ItemHeight := 18;
  FCallStack.OnClick := @CallStackChanged;

  Sheet := NewPage('Locals');
  FLocals := TListBox.Create(Sheet);
  FLocals.Parent := Sheet;
  FLocals.Align := alClient;
  FLocals.ItemHeight := 18;

  Sheet := NewPage('Watch');
  FWatchSheet := Sheet;
  // Watch имеет смысл только на паузе отладчика (выбранный кадр); вне паузы
  // вкладку скрываем, чтобы не предлагать вычисление без контекста.
  // EN: Watch only makes sense while the debugger is paused (selected frame);
  // hide the tab otherwise so the user is not offered a context-free eval.
  FWatchSheet.TabVisible := False;
  // Панель ввода создаём до списка: alBottom должен занять свою полосу, а
  // TListBox.Align=alClient — оставшуюся область.
  // EN: Create the input panel before the list: alBottom reserves its band,
  // and TListBox.Align=alClient fills the rest.
  Panel := TPanel.Create(Sheet);
  Panel.Parent := Sheet;
  Panel.Align := alBottom;
  Panel.Height := 34;
  Panel.BevelOuter := bvNone;
  FWatchExpr := TEdit.Create(Panel);
  FWatchExpr.Parent := Panel;
  FWatchExpr.Align := alClient;
  FWatchExpr.OnKeyPress := @WatchKeyPress;
  Btn := TButton.Create(Panel);
  Btn.Parent := Panel;
  Btn.Align := alRight;
  Btn.Width := 90;
  Btn.Caption := 'Evaluate';
  Btn.OnClick := @EvaluateWatch;

  FWatchResult := TListBox.Create(Sheet);
  FWatchResult.Parent := Sheet;
  FWatchResult.Align := alClient;
  FWatchResult.ItemHeight := 18;
  FWatchResult.Items.Add('Watch: pause at a breakpoint, then type an expression.');
end;

// Линейный поиск по небольшому списку breakpoint-ов; для примера этого
// достаточно.
// EN: Linear lookup over a small breakpoint list; sufficient for the example.
function TMainForm.LookupBreakpoint(ALine: Integer): TBreakpointLine;
var
  I: Integer;
  B: TBreakpointLine;
begin
  for I := 0 to FBreakpoints.Count - 1 do
  begin
    B := TBreakpointLine(FBreakpoints.Items[I]);
    if B.Line = ALine then
      Exit(B);
  end;
  Result := nil;
end;

// Переключает breakpoint на строке каретки и, если идёт debug-сессия,
// немедленно синхронизирует его с движком.
// EN: Toggle a breakpoint at the caret line and, during a debug session,
// immediately sync it with the engine.
procedure TMainForm.ToggleBreakpoint;
var
  Line: Integer;
  B: TBreakpointLine;
begin
  Line := Editor.CaretY;
  B := LookupBreakpoint(Line);
  if B <> nil then
  begin
    FBreakpoints.Remove(B);
    B.Free;
    AddMessage('Breakpoint cleared at line ' + IntToStr(Line));
  end
  else
  begin
    FBreakpoints.Add(TBreakpointLine.Create(Line));
    AddMessage('Breakpoint set at line ' + IntToStr(Line));
  end;
  if FDebugging and FEngine.DebugEnabled then
    RebuildBreakpoints;
  Editor.Invalidate;
end;

// Освобождает объекты TBreakpointLine и очищает список.
// EN: Frees TBreakpointLine objects and clears the list.
procedure TMainForm.ClearBreakpoints;
var
  I: Integer;
begin
  for I := 0 to FBreakpoints.Count - 1 do
    TObject(FBreakpoints.Items[I]).Free;
  FBreakpoints.Clear;
end;

// Полная пересборка breakpoint-ов в движке. Используется перед запуском и
// при изменении списка во время отладки.
// EN: Fully rebuild engine breakpoints. Used before a run and when the list
// changes during debugging.
procedure TMainForm.RebuildBreakpoints;
var
  I: Integer;
begin
  if FEngine = nil then
    Exit;
  FEngine.ClearAllBreakpoints;
  for I := 0 to FBreakpoints.Count - 1 do
    FEngine.SetBreakpoint(FSourceName, TBreakpointLine(FBreakpoints.Items[I]).Line);
end;

// Очищает представления, которые относятся к конкретной остановке.
// EN: Clear views that belong to a particular stop.
procedure TMainForm.ClearDebugViews;
begin
  if FCallStack <> nil then
    FCallStack.Items.Clear;
  if FLocals <> nil then
    FLocals.Items.Clear;
  // Watch-результаты не стираем на каждой паузе: пользователь должен видеть
  // историю вычислений. Очистка списка не требуется для корректности.
  // EN: Do not clear watch results on every pause; the user should keep the
  // evaluation history.
  if (FWatchResult <> nil) and (FWatchResult.Items.Count = 0) then
    FWatchResult.Items.Add('Watch: pause at a breakpoint, then type an expression.');
  FCurrentDebugLine := 0;
  if Editor <> nil then
    Editor.Invalidate;
end;

// Заполняет call stack и locals для текущей паузы. Кадр 0 — верхний;
// выбор в Call Stack меняет FSelectedFrame и перезаполняет Locals.
// EN: Fill call stack and locals for the current pause. Frame 0 is the top;
// selecting in Call Stack changes FSelectedFrame and refreshes Locals.
procedure TMainForm.UpdateDebugViews;
var
  I, J, State: Integer;
  FrameName, LineText: string;
  V: TJSValue;
begin
  ClearDebugViews;
  if (FEngine = nil) or (not FEngine.DebugPaused) then
    Exit;
  // Подсвечиваем только строку нашего исходника; для вложенного source
  // (например, eval) подсветка не имеет смысла.
  // EN: Highlight only our source; a nested source (e.g. eval) is not shown
  // in this editor.
  if FEngine.DebugCurrentSource = FSourceName then
    FCurrentDebugLine := FEngine.DebugCurrentLine
  else
    FCurrentDebugLine := 0;
  Editor.Invalidate;

  // Формат строки стека: индекс, имя функции и source:line.
  // EN: Stack row format: index, function name and source:line.
  for I := 0 to FEngine.DebugFrameCount - 1 do
  begin
    LineText := IntToStr(FEngine.DebugFrameLine(I));
    FrameName := U(FEngine.DebugFrameName(I));
    FCallStack.Items.Add(Format('%d  %s  [%s:%s]', [I, FrameName,
      U(FEngine.DebugFrameSource(I)), LineText]));
  end;
  if FCallStack.Items.Count > 0 then
    FCallStack.ItemIndex := 0;
  FSelectedFrame := 0;

  // Локальные переменные верхнего кадра. dvsValue = 0, остальные состояния
  // помечаем текстом, чтобы было видно missing/uninitialized.
  // EN: Locals of the top frame. dvsValue = 0; other states get a text marker
  // so missing/uninitialized is visible.
  for J := 0 to FEngine.DebugLocalCount(FSelectedFrame) - 1 do
  begin
    State := Ord(FEngine.DebugLocalState(FSelectedFrame, J));
    V := FEngine.DebugLocalValue(FSelectedFrame, J);
    FLocals.Items.Add(U(FEngine.DebugLocalName(FSelectedFrame, J)) + ' = ' +
      SafeValueText(V) + IfThen(State <> 0, '  (uninitialized)', ''));
  end;

  StatusBar1.SimpleText := Format('%s at %s:%d',
    [DebugReasonText(FEngine.DebugPauseReason),
     U(FEngine.DebugCurrentSource), FEngine.DebugCurrentLine]);
end;

function DebugReasonText(AReason: TJSDebugPauseReason): string;
begin
  case AReason of
    dprBreakpoint: Result := 'Breakpoint';
    dprStep: Result := 'Step';
    dprPause: Result := 'Paused';
    dprEntry: Result := 'Entry';
    dprCall: Result := 'Call';
    dprReturn: Result := 'Return';
    dprThrow: Result := 'Throw';
    dprException: Result := 'Uncaught exception';
  else
    Result := 'Pause';
  end;
end;

// Синхронный callback отладчика движка. Движок ждёт возврата из этого
// метода, поэтому здесь нельзя выполнять Evaluate/ProcessDeferred: только
// читать кадры/переменные и прокручивать очередь LCL.
//
// Почему Application.ProcessMessages: пример однопоточный, а кнопки
// Continue/Step/Stop должны обрабатываться, пока VM стоит на паузе. В
// production-хосте выполнение обычно выносят в worker и не блокируют GUI.
// EN: Synchronous engine debugger callback. The engine waits for this method,
// so do not call Evaluate/ProcessDeferred here; only read frames/variables and
// pump the LCL queue.
// EN: Why ProcessMessages: the example is single-threaded, and the
// Continue/Step/Stop buttons must work while the VM is paused. A production
// host would normally run execution in a worker and keep the GUI free.
procedure TMainForm.DebugPauseHandler(AEngine: TJSEngine;
  AReason: TJSDebugPauseReason);
begin
  if (AEngine = nil) or (not AEngine.DebugPaused) then
    Exit;
  FAtPause := True;
  FCommand := dcNone;
  UpdateDebugViews;
  UpdateActionState;
  try
    // Кнопки обработчиков устанавливают FAtPause=False и FCommand; цикл
    // выходит и применяет выбранную команду к движку.
    // EN: Button handlers set FAtPause=False and FCommand; the loop exits and
    // applies the selected command to the engine.
    while FAtPause and (not Application.Terminated) do
    begin
      Application.ProcessMessages;
      Sleep(10);
    end;
  finally
    FAtPause := False;
  end;
  // Stop сначала отменяет текущее выполнение, затем будит VM.
  // EN: Stop requests cancellation first, then wakes the VM.
  case FCommand of
    dcStepInto: AEngine.DebugStepInto;
    dcStepOver: AEngine.DebugStepOver;
    dcStepOut: AEngine.DebugStepOut;
    dcStop:
      begin
        AEngine.RequestCancel;
        AEngine.DebugContinue;
      end;
  else
    AEngine.DebugContinue;
  end;
  UpdateActionState;
end;

// SynEdit вызывает этот обработчик для каждой видимой строки. Light-red
// фон — breakpoint, light-yellow — текущая строка отладчика; текущая строка
// имеет приоритет, чтобы точка останова на ней не терялась.
// EN: SynEdit calls this for every visible line. Light red is a breakpoint,
// light yellow is the current debugger line; the current line wins so a
// breakpoint on it remains visible as the stop location.
procedure TMainForm.SpecialLineMarkup(Sender: TObject; Line: Integer;
  var Special: Boolean; Markup: TSynSelectedColor);
begin
  if (FCurrentDebugLine <> 0) and (Line = FCurrentDebugLine) then
  begin
    Special := True;
    Markup.Background := RGBToColor(255, 255, 170);
    Markup.Foreground := clBlack;
  end
  else if LookupBreakpoint(Line) <> nil then
  begin
    Special := True;
    Markup.Background := RGBToColor(255, 220, 220);
    Markup.Foreground := clBlack;
  end;
end;

// Кнопка Run/Debug недоступна на паузе; шаги и Stop — только на паузе.
// EN: Run/Debug are disabled while paused; steps/Stop are enabled only then.
procedure TMainForm.UpdateActionState;
begin
  if FBtnRun = nil then
    Exit;
  FBtnRun.Enabled := not FAtPause;
  FBtnDebug.Enabled := not FAtPause;
  FBtnContinue.Enabled := FAtPause;
  FBtnStepInto.Enabled := FAtPause;
  FBtnStepOver.Enabled := FAtPause;
  FBtnStepOut.Enabled := FAtPause;
  FBtnStop.Enabled := FAtPause;
  FBtnBreakpoint.Enabled := not FAtPause;
  if (FWatchSheet <> nil) and (FPages <> nil) then
  begin
    FWatchSheet.TabVisible := FAtPause;
    if (not FAtPause) and (FPages.ActivePage = FWatchSheet) and
      (FOutputSheet <> nil) then
      FPages.ActivePage := FOutputSheet;
  end;
end;

// Основной запуск. ADebug=False — обычный Evaluate; ADebug=True — включает
// отладчик, пересобирает breakpoint-ы и подписывает OnDebugPause.
// Evaluate синхронный: на паузах управление временно уходит в
// DebugPauseHandler, а по завершении/ошибке UI и движок возвращаются в
// обычное состояние.
// EN: Main entry point. ADebug=False runs a plain Evaluate; ADebug=True
// enables the debugger, rebuilds breakpoints and subscribes OnDebugPause.
// Evaluate is synchronous: during pauses control temporarily moves to
// DebugPauseHandler, and afterwards the UI/engine return to normal state.
procedure TMainForm.RunScript(ADebug: Boolean);
var
  S: UnicodeString;
begin
  if FDebugging then
    Exit;
  FDebugging := True;
  FCommand := dcNone;
  FSelectedFrame := 0;
  ClearDebugViews;
  S := UTF8Decode(Editor.Lines.Text);
  // ResetCancel важен после предыдущего Stop; DebugEnabled включаем только
  // на debug-запуск, чтобы обычный Run не платил за хуки.
  // EN: ResetCancel clears a previous Stop; DebugEnabled is enabled only for
  // a debug run so plain Run does not pay for hooks.
  FEngine.ResetCancel;
  FEngine.DebugEnabled := ADebug;
  if ADebug then
  begin
    FEngine.OnDebugPause := @DebugPauseHandler;
    RebuildBreakpoints;
    // Ставим pending pause до Evaluate: Debug должен всегда останавливаться
    // на входе, иначе кнопки Step остаются серыми, если breakpoint-ов нет.
    // EN: Arm a pending pause before Evaluate: Debug must stop at entry,
    // otherwise Step buttons stay disabled when no breakpoint is set.
    FEngine.DebugPause;
    AddMessage('Debugging ' + U(FSourceName));
  end
  else
  begin
    FEngine.OnDebugPause := nil;
    AddMessage('Running ' + U(FSourceName));
  end;
  try
    // Source name должен совпадать с именем в SetBreakpoint.
    // EN: The source name must match the name used by SetBreakpoint.
    FEngine.Evaluate(S, FSourceName);
    StatusBar1.SimpleText := 'Finished';
  except
    on E: EJSBudgetExceeded do
      AddMessage('Cancelled: ' + E.Message);
    on E: EJSThrow do
      AddMessage('Uncaught: ' + E.Message);
    on E: Exception do
      AddMessage('Error: ' + E.Message);
  end;
  // Снимаем debug-хуки после Evaluate, чтобы последующие обычные запуски и
  // закрытие формы не зависели от состояния отладчика.
  // EN: Remove debug hooks after Evaluate so later plain runs and form
  // shutdown do not depend on debugger state.
  if ADebug then
  begin
    FEngine.OnDebugPause := nil;
    FEngine.DebugEnabled := False;
  end;
  FDebugging := False;
  ClearDebugViews;
  UpdateActionState;
end;

// Обработчики toolbar/menu. На паузе кнопки не вызывают DebugContinue
// напрямую: они лишь фиксируют FCommand и отпускают цикл в
// DebugPauseHandler, чтобы команда применилась в одном месте.
// EN: Toolbar/menu handlers. While paused they do not call DebugContinue
// directly: they record FCommand and release the DebugPauseHandler loop so
// the command is applied in one place.
procedure TMainForm.RunClicked(Sender: TObject);
begin
  if not FDebugging then
    RunScript(False);
end;

procedure TMainForm.DebugClicked(Sender: TObject);
begin
  if not FDebugging then
    RunScript(True);
end;

procedure TMainForm.ContinueClicked(Sender: TObject);
begin
  if FAtPause then
  begin
    FCommand := dcContinue;
    FAtPause := False;
  end;
end;

procedure TMainForm.StepIntoClicked(Sender: TObject);
begin
  if FAtPause then
  begin
    FCommand := dcStepInto;
    FAtPause := False;
  end;
end;

procedure TMainForm.StepOverClicked(Sender: TObject);
begin
  if FAtPause then
  begin
    FCommand := dcStepOver;
    FAtPause := False;
  end;
end;

procedure TMainForm.StepOutClicked(Sender: TObject);
begin
  if FAtPause then
  begin
    FCommand := dcStepOut;
    FAtPause := False;
  end;
end;

procedure TMainForm.StopClicked(Sender: TObject);
begin
  if FAtPause then
  begin
    FCommand := dcStop;
    FAtPause := False;
  end;
end;

procedure TMainForm.BreakpointClicked(Sender: TObject);
begin
  ToggleBreakpoint;
end;

// Пользователь выбрал другой кадр — Locals показываем для него.
// EN: The user selected another frame; show Locals for that frame.
procedure TMainForm.CallStackChanged(Sender: TObject);
var
  J, State: Integer;
begin
  if (FEngine = nil) or (not FEngine.DebugPaused) then
    Exit;
  if FCallStack.ItemIndex < 0 then
    FSelectedFrame := 0
  else
    FSelectedFrame := FCallStack.ItemIndex;
  FLocals.Items.Clear;
  for J := 0 to FEngine.DebugLocalCount(FSelectedFrame) - 1 do
  begin
    State := Ord(FEngine.DebugLocalState(FSelectedFrame, J));
    FLocals.Items.Add(U(FEngine.DebugLocalName(FSelectedFrame, J)) + ' = ' +
      SafeValueText(FEngine.DebugLocalValue(FSelectedFrame, J)) +
      IfThen(State <> 0, '  (uninitialized)', ''));
  end;
end;

// Enter в watch-строке эквивалентен нажатию Evaluate.
// EN: Enter in the watch line is equivalent to Evaluate.
procedure TMainForm.WatchKeyPress(Sender: TObject; var Key: Char);
begin
  if Key = #13 then
  begin
    Key := #0;
    EvaluateWatch(Sender);
  end;
end;

// Watch-выражения разрешены только на паузе: DebugEvaluate выполняется в
// выбранном кадре и не должен конкурировать с идущим Evaluate.
// EN: Watch expressions are allowed only while paused: DebugEvaluate runs in
// the selected frame and must not race with an active Evaluate.
procedure TMainForm.EvaluateWatch(Sender: TObject);
var
  Expr: UnicodeString;
  V: TJSValue;
begin
  if FEngine = nil then
    Exit;
  Expr := UTF8Decode(FWatchExpr.Text);
  if Expr = '' then
  begin
    FWatchResult.Items.Add('Watch: expression is empty');
    Exit;
  end;
  try
    // На паузе выражение считается в выбранном кадре; вне паузы — в
    // глобальном контексте, чтобы Watch был полезен и без отладчика.
    // EN: While paused evaluate in the selected frame; otherwise evaluate in
    // the global context so Watch is useful without a debugger session.
    if not FEngine.DebugPaused then
    begin
      FWatchResult.Items.Add('Watch is available while paused.');
      Exit;
    end;
    V := FEngine.DebugEvaluate(Expr, FSelectedFrame);
    FWatchResult.Items.Add(FWatchExpr.Text + ' = ' + SafeValueText(V));
  except
    on E: EJSThrow do
      FWatchResult.Items.Add(FWatchExpr.Text + ' ! ' + E.Message);
    on E: Exception do
      FWatchResult.Items.Add(FWatchExpr.Text + ' ! ' + E.Message);
  end;
end;

// Новый документ снова загружает демонстрационный пример.
// EN: New document reloads the demo program.
procedure TMainForm.NewFile(Sender: TObject);
begin
  if FDebugging then
    Exit;
  Editor.Lines.Text := DEFAULT_SOURCE;
  FSourceName := 'sample.js';
  FSourcePath := '';
  ClearBreakpoints;
  FEngine.ClearAllBreakpoints;
  AddMessage('New document');
end;

// Открытие .js: имя файла становится debug-source-name; breakpoint-ы
// очищаются, потому что номера строк относятся к другому файлу.
// EN: Open a .js file: its basename becomes the debug source name and
// breakpoints are cleared because line numbers belong to another file.
procedure TMainForm.OpenFile(Sender: TObject);
var
  D: TOpenDialog;
begin
  if FDebugging then
    Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'JavaScript (*.js)|*.js|All files (*.*)|*.*';
    if D.Execute then
    begin
      Editor.Lines.LoadFromFile(D.FileName);
      FSourcePath := D.FileName;
      FSourceName := UTF8Decode(ExtractFileName(D.FileName));
      ClearBreakpoints;
      AddMessage('Opened ' + D.FileName);
    end;
  finally
    D.Free;
  end;
end;

// Save без диалога, если путь уже известен; иначе делегирует Save As.
// EN: Save without a dialog when a path is known; otherwise delegates to
// Save As.
procedure TMainForm.SaveFile(Sender: TObject);
begin
  if FDebugging then
    Exit;
  if FSourcePath = '' then
    SaveFileAs(Sender)
  else
  begin
    Editor.Lines.SaveToFile(FSourcePath);
    AddMessage('Saved ' + FSourcePath);
  end;
end;

// Save As обновляет и путь, и debug-source-name.
// EN: Save As updates both the path and the debug source name.
procedure TMainForm.SaveFileAs(Sender: TObject);
var
  D: TSaveDialog;
begin
  if FDebugging then
    Exit;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'JavaScript (*.js)|*.js|All files (*.*)|*.*';
    D.FileName := U(FSourceName);
    if D.Execute then
    begin
      Editor.Lines.SaveToFile(D.FileName);
      FSourcePath := D.FileName;
      FSourceName := UTF8Decode(ExtractFileName(D.FileName));
      AddMessage('Saved ' + D.FileName);
    end;
  finally
    D.Free;
  end;
end;

procedure TMainForm.ExitApp(Sender: TObject);
begin
  Close;
end;

end.
