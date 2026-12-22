program CorvusJSui;

{$mode objfpc}{$H+}

{ GUI-пример CorvusJS (Lazarus/LCL). Точка входа только инициализирует LCL и
  создаёт TMainForm; редактор, движок и отладчик настраиваются в mainunit.
  EN: CorvusJS GUI example (Lazarus/LCL). This entry point only initializes
  LCL and creates TMainForm; the editor, engine and debugger are configured
  in mainunit. }

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  {$IFDEF HASAMIGA}
  athreads,
  {$ENDIF}
  Interfaces, // this includes the LCL widgetset
  Forms, mainunit
  { you can add units after this };

{$R *.res}

begin
  RequireDerivedFormResource:=True;
  Application.Scaled:=True;
  {$PUSH}{$WARN 5044 OFF}
  Application.MainFormOnTaskbar:=True;
  {$POP}
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.

