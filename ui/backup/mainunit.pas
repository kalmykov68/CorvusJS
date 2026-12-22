unit mainunit;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, Forms, Controls, Graphics, Dialogs, ComCtrls, Menus,
  ActnList, ExtCtrls, StdCtrls, SynEdit, SynEditTypes, SynHighlighterJScript,
  LCLProc,
  jscore, jsengine, jsdebug;

type
  TDebugCommand = (dcNone, dcContinue, dcStepInto, dcStepOver, dcStepOut,
    dcStop);

  TBreakpointLine = class
  public
    Line: Integer;
    constructor Create(ALine: Integer);
  end;

  { TMainForm }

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
    FEngine: TJSEngine;
    FSourceName: UnicodeString;
    FSourcePath: string;
    FOutput: TMemo;
    FCallStack: TListBox;
    FLocals: TListBox;
    FWatchExpr: TEdit;
    FWatchResult: TListBox;
    FToolbar: TToolBar;
    FBtnRun: TToolButton;
    FBtnDebug: TToolButton;
    FBtnContinue: TToolButton;
    FBtnStepInto: TToolButton;
    FBtnStepOver: TToolButton;
    FBtnStepOut: TToolButton;
    FBtnStop: TToolButton;
    FBtnBreakpoint: TToolButton;
    FBreakpoints: TList;
    FDebugging: Boolean;
    FAtPause: Boolean;
    FCommand: TDebugCommand;
    FSelectedFrame: Integer;
    procedure CreateToolbar;
    procedure CreateMenus;
    procedure CreateDebugPages;
    procedure AddMenuItem(AParent: TMenuItem; const ACaption: string;
      const AShortCut: string; AHandler: TNotifyEvent);
    procedure AddMessage(const AText: string);
    function LookupBreakpoint(ALine: Integer): TBreakpointLine;
    procedure ToggleBreakpoint;
    procedure RebuildBreakpoints;
    procedure ClearBreakpoints;
    procedure ClearDebugViews;
    procedure UpdateDebugViews;
    procedure UpdateActionState;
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

function U(const S: UnicodeString): string;
begin
  Result := UTF8Encode(S);
end;

function DebugReasonText(AReason: TJSDebugPauseReason): string; forward;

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

procedure TMainForm.AddMessage(const AText: string);
begin
  WriteOutputLine(AText);
end;

procedure TMainForm.WriteOutputLine(const AText: string);
begin
  if FOutput = nil then
    Exit;
  FOutput.Lines.Add(AText);
  FOutput.SelStart := Length(FOutput.Text);
  FOutput.SelLength := 0;
end;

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

procedure TMainForm.FormCreate(Sender: TObject);
begin
  FSourceName := 'sample.js';
  FSourcePath := '';
  FBreakpoints := TList.Create;
  FSelectedFrame := 0;
  FCommand := dcNone;
  FDebugging := False;
  FAtPause := False;

  Caption := 'CorvusJS UI';
  Width := 1000;
  Height := 700;
  BottomPanel.Height := 250;
  TopPanel.Height := 34;
  MessagesList.Visible := False;

  Editor.Gutter.AutoSize := True;
  Editor.Options := Editor.Options + [eoSmartTabs];
  Editor.TabWidth := 2;
  Editor.Lines.Text := DEFAULT_SOURCE;
  Editor.CaretY := 1;
  Editor.CaretX := 1;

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

  Sheet := NewPage('Output');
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
  FCallStack.OnClick := @CallStackChanged;

  Sheet := NewPage('Locals');
  FLocals := TListBox.Create(Sheet);
  FLocals.Parent := Sheet;
  FLocals.Align := alClient;

  Sheet := NewPage('Watch');
  FWatchResult := TListBox.Create(Sheet);
  FWatchResult.Parent := Sheet;
  FWatchResult.Align := alClient;
  Panel := TPanel.Create(Sheet);
  Panel.Parent := Sheet;
  Panel.Align := alBottom;
  Panel.Height := 32;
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
end;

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
end;

procedure TMainForm.ClearBreakpoints;
var
  I: Integer;
begin
  for I := 0 to FBreakpoints.Count - 1 do
    TObject(FBreakpoints.Items[I]).Free;
  FBreakpoints.Clear;
end;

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

procedure TMainForm.ClearDebugViews;
begin
  if FCallStack <> nil then
    FCallStack.Items.Clear;
  if FLocals <> nil then
    FLocals.Items.Clear;
  if FWatchResult <> nil then
    FWatchResult.Items.Clear;
end;

procedure TMainForm.UpdateDebugViews;
var
  I, J, State: Integer;
  FrameName, LineText: string;
  V: TJSValue;
begin
  ClearDebugViews;
  if (FEngine = nil) or (not FEngine.DebugPaused) then
    Exit;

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
    while FAtPause and (not Application.Terminated) do
    begin
      Application.ProcessMessages;
      Sleep(10);
    end;
  finally
    FAtPause := False;
  end;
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
end;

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
  S := Editor.Lines.Text;
  FEngine.ResetCancel;
  FEngine.DebugEnabled := ADebug;
  if ADebug then
  begin
    FEngine.OnDebugPause := @DebugPauseHandler;
    RebuildBreakpoints;
    AddMessage('Debugging ' + U(FSourceName));
  end
  else
  begin
    FEngine.OnDebugPause := nil;
    AddMessage('Running ' + U(FSourceName));
  end;
  try
    FEngine.Evaluate(S, FSourceName);
    if ADebug then
      StatusBar1.SimpleText := 'Finished'
    else
      StatusBar1.SimpleText := 'Finished';
  except
    on E: EJSBudgetExceeded do
      AddMessage('Cancelled: ' + E.Message);
    on E: EJSThrow do
      AddMessage('Uncaught: ' + E.Message);
    on E: Exception do
      AddMessage('Error: ' + E.Message);
  end;
  if ADebug then
  begin
    FEngine.OnDebugPause := nil;
    FEngine.DebugEnabled := False;
  end;
  FDebugging := False;
  ClearDebugViews;
  UpdateActionState;
end;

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

procedure TMainForm.WatchKeyPress(Sender: TObject; var Key: Char);
begin
  if Key = #13 then
  begin
    Key := #0;
    EvaluateWatch(Sender);
  end;
end;

procedure TMainForm.EvaluateWatch(Sender: TObject);
var
  Expr: UnicodeString;
  V: TJSValue;
begin
  if (FEngine = nil) or (not FEngine.DebugPaused) then
  begin
    FWatchResult.Items.Add('watch is available while paused');
    Exit;
  end;
  Expr := UTF8Decode(FWatchExpr.Text);
  if Expr = '' then
    Exit;
  try
    V := FEngine.DebugEvaluate(Expr, FSelectedFrame);
    FWatchResult.Items.Add(FWatchExpr.Text + ' = ' + SafeValueText(V));
  except
    on E: EJSThrow do
      FWatchResult.Items.Add(FWatchExpr.Text + ' ! ' + E.Message);
    on E: Exception do
      FWatchResult.Items.Add(FWatchExpr.Text + ' ! ' + E.Message);
  end;
end;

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
