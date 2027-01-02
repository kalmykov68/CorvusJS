unit CorvusCanvas;


//  minimal browser-like canvas for CorvusJS, drawing with TCanvas


{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Controls, ExtCtrls, Graphics, LCLType,
  jscore, jsengine;

type
  TCorvusCanvas = class(TPaintBox)
  private
    FEngine: TJSEngine;
    FBitmap: TBitmap;
    FElement, FContext: TJSObject;          // JS "canvas" and "ctx"
    FPaths: array of array of TPoint;       // current path, one entry per subpath
    FAttached: Boolean;
    FLog: TStrings;
    procedure SetupGlobals;
    procedure ResizeBitmap(AWidth, AHeight: Integer);
    procedure NewSubPath;
    procedure AddPoint(AX, AY: Double);
    function StyleColor(const AName: UnicodeString): TColor;
    { JavaScript methods }
    function JsCreateElement(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsAppendChild  (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsGetContext   (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsBeginPath    (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsClosePath    (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsMoveTo       (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsLineTo       (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsArc          (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsStroke       (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsFill         (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsFillRect     (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    function JsFillText     (AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
    { canvas.width / canvas.height }
    function  JsGetWidth (AObject: TObject): TJSValue;
    procedure JsSetWidth (AObject: TObject; const AValue: TJSValue);
    function  JsGetHeight(AObject: TObject): TJSValue;
    procedure JsSetHeight(AObject: TObject; const AValue: TJSValue);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;
    { Accepts plain JavaScript or HTML containing one <script> block }
    function RunScript(const ASource: string): Boolean;
    property Bitmap: TBitmap read FBitmap;
    property Log: TStrings read FLog write FLog;
  end;


procedure Example(AParent: TWinControl; ALines: TStrings);


implementation


function Num(AArgs: TJSValueList; AIndex: Integer): Double;  // Numeric argument; missing, NaN or Infinity become 0
begin
  Result := 0;
  if AIndex < AArgs.Count then
    Result := AArgs.ValueAt(AIndex).ToNumber;
  if IsNan(Result) or IsInfinite(Result) then
    Result := 0;
end;


constructor TCorvusCanvas.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBitmap := TBitmap.Create;
  ResizeBitmap(300, 150);   // HTML default size
  FEngine := TJSEngine.Create;
  SetupGlobals;
end;


destructor TCorvusCanvas.Destroy;
begin
  FEngine.Free;
  FBitmap.Free;
  inherited Destroy;
end;


procedure TCorvusCanvas.SetupGlobals;
var
  Document, Body: TJSObject;

  procedure M(AObj: TJSObject; const AName: UnicodeString; ACallback: TJSHostMethod);
  begin
    FEngine.BindMethod(AObj, Self, AName, ACallback);
  end;

begin
  Document := FEngine.WrapObject(Self);
  FEngine.SetGlobal('document', Document);
  M(Document, 'createElement', @JsCreateElement);

  Body := FEngine.WrapObject(Self);
  Document.Put('body', Body, False);
  M(Body, 'appendChild', @JsAppendChild);

  FElement := FEngine.WrapObject(Self);
  FEngine.Protect(FElement);    // lives as long as the engine
  M(FElement, 'getContext', @JsGetContext);
  FEngine.BindProperty(FElement, Self, 'width', @JsGetWidth, @JsSetWidth);
  FEngine.BindProperty(FElement, Self, 'height', @JsGetHeight, @JsSetHeight);

  FContext := FEngine.WrapObject(Self);
  FEngine.Protect(FContext);
  M(FContext, 'beginPath', @JsBeginPath);
  M(FContext, 'closePath', @JsClosePath);
  M(FContext, 'moveTo', @JsMoveTo);
  M(FContext, 'lineTo', @JsLineTo);
  M(FContext, 'arc', @JsArc);
  M(FContext, 'stroke', @JsStroke);
  M(FContext, 'fill', @JsFill);
  M(FContext, 'fillRect', @JsFillRect);
  M(FContext, 'fillText', @JsFillText);

  // Plain JS properties; they are read when something is drawn
  FContext.Put('strokeStyle', FEngine.NewString('#000000'), False);
  FContext.Put('fillStyle', FEngine.NewString('#000000'), False);
  FContext.Put('lineWidth', FEngine.NewNumber(1), False);
  FContext.Put('font', FEngine.NewString('10px Arial'), False);
end;


procedure TCorvusCanvas.ResizeBitmap(AWidth, AHeight: Integer);
begin
  FBitmap.SetSize(AWidth, AHeight);
  FBitmap.Canvas.Brush.Style := bsSolid;
  FBitmap.Canvas.Brush.Color := clWhite;
  FBitmap.Canvas.FillRect(0, 0, AWidth, AHeight);
end;


function TCorvusCanvas.StyleColor(const AName: UnicodeString): TColor;   // Supports '#rgb', '#rrggbb' and a few color names; anything else is black
var
  S: string;
  V: LongInt;
begin
  S := LowerCase(UTF8Encode(FContext.Get(AName).ToString));
  case S of
    'white':  Exit(clWhite);
    'red':    Exit(clRed);
    'green':  Exit(clGreen);
    'blue':   Exit(clBlue);
    'yellow': Exit(clYellow);
    'gray':   Exit(clGray);
  end;
  if (Length(S) = 4) and (S[1] = '#') then
    S := '#' + S[2] + S[2] + S[3] + S[3] + S[4] + S[4];
  if (Length(S) <> 7) or (S[1] <> '#') then Exit(clBlack);
  V := StrToIntDef('$' + Copy(S, 2, 6), 0);
  Result := RGBToColor((V shr 16) and $FF, (V shr 8) and $FF, V and $FF);
end;


procedure TCorvusCanvas.NewSubPath;
begin
  // reuse an empty last entry
  if (Length(FPaths) = 0) or (Length(FPaths[High(FPaths)]) > 0) then
    SetLength(FPaths, Length(FPaths) + 1);
end;

procedure TCorvusCanvas.AddPoint(AX, AY: Double);
var
  I, N: Integer;
begin
  if Length(FPaths) = 0 then NewSubPath;
  I := High(FPaths);
  N := Length(FPaths[I]);
  SetLength(FPaths[I], N + 1);
  FPaths[I][N] := Point(Round(AX), Round(AY));
end;


{ Result = nil means "undefined" }


function TCorvusCanvas.JsCreateElement(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  Result := FElement;
end;


function TCorvusCanvas.JsAppendChild(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  FAttached := True;
  Result := FElement;
end;


function TCorvusCanvas.JsGetContext(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  Result := FContext;
end;


function TCorvusCanvas.JsBeginPath(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  SetLength(FPaths, 0);
  Result := nil;
end;


function TCorvusCanvas.JsClosePath(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  P: TPoint;
begin
  if (Length(FPaths) > 0) and (Length(FPaths[High(FPaths)]) > 0) then
  begin
    P := FPaths[High(FPaths)][0];
    AddPoint(P.X, P.Y);
  end;
  Result := nil;
end;


function TCorvusCanvas.JsMoveTo(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  NewSubPath;
  AddPoint(Num(AArgs, 0), Num(AArgs, 1));
  Result := nil;
end;


function TCorvusCanvas.JsLineTo(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
begin
  AddPoint(Num(AArgs, 0), Num(AArgs, 1));
  Result := nil;
end;


function TCorvusCanvas.JsArc(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
// arc(x, y, r, startAngle, endAngle, anticlockwise) as a polyline
var
  X, Y, R, A0, Sweep, A: Double;
  CCW: Boolean;
  I, Steps: Integer;
begin
  X := Num(AArgs, 0);
  Y := Num(AArgs, 1);
  R := Abs(Num(AArgs, 2));
  A0 := Num(AArgs, 3);
  Sweep := Num(AArgs, 4) - A0;
  CCW := (AArgs.Count > 5) and AArgs.ValueAt(5).ToBoolean;
  if CCW then Sweep := -Sweep;

  if Sweep >= 2 * Pi then
    Sweep := 2 * Pi
  else
  begin
    Sweep := Sweep - 2 * Pi * Floor(Sweep / (2 * Pi));   // 0 .. 2*Pi
  end;
  if CCW then Sweep := -Sweep;

  Steps := EnsureRange(Ceil(Abs(Sweep) * Min(R, 2000) / 3), 8, 720);
  for I := 0 to Steps do
  begin
    A := A0 + Sweep * I / Steps;
    AddPoint(X + R * Cos(A), Y + R * Sin(A));
  end;
  Result := nil;
end;


function TCorvusCanvas.JsStroke(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  I: Integer;
  D: Double;
begin
  D := FContext.Get('lineWidth').ToNumber;
  if IsNan(D) or IsInfinite(D) or (D <= 0) then D := 1;
  FBitmap.Canvas.Pen.Style := psSolid;
  FBitmap.Canvas.Pen.Width := Max(1, Round(Min(D, 1000)));
  FBitmap.Canvas.Pen.Color := StyleColor('strokeStyle');
  for I := 0 to High(FPaths) do
    if Length(FPaths[I]) > 1 then
      FBitmap.Canvas.Polyline(FPaths[I]);
  Result := nil;
end;


function TCorvusCanvas.JsFill(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  I: Integer;
begin
  FBitmap.Canvas.Pen.Style := psClear;
  FBitmap.Canvas.Brush.Style := bsSolid;
  FBitmap.Canvas.Brush.Color := StyleColor('fillStyle');
  for I := 0 to High(FPaths) do
    if Length(FPaths[I]) > 2 then
      FBitmap.Canvas.Polygon(FPaths[I]);
  Result := nil;
end;


function TCorvusCanvas.JsFillRect(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  X, Y: Double;
begin
  X := Num(AArgs, 0);
  Y := Num(AArgs, 1);
  FBitmap.Canvas.Brush.Style := bsSolid;
  FBitmap.Canvas.Brush.Color := StyleColor('fillStyle');
  FBitmap.Canvas.FillRect(Round(X), Round(Y),
    Round(X + Num(AArgs, 2)), Round(Y + Num(AArgs, 3)));
  Result := nil;
end;


// As in the browser, y is the baseline of the text. From ctx.font only the
// pixel size (e.g. "14px Arial") is used.
function TCorvusCanvas.JsFillText(AObject: TObject; const AThis: TJSValue; AArgs: TJSValueList): TJSValue;
var
  S, FontSpec: string;
  P, Start, Size, Ascent: Integer;
  TM: TLCLTextMetric;
begin
  Result := nil;
  if AArgs.Count < 3 then Exit;
  S := UTF8Encode(AArgs.ValueAt(0).ToString);

  Size := 10;
  FontSpec := UTF8Encode(FContext.Get('font').ToString);
  P := Pos('px', FontSpec);
  if P > 1 then
  begin
    Start := P;
    while (Start > 1) and (FontSpec[Start - 1] in ['0'..'9']) do Dec(Start);
    Size := StrToIntDef(Copy(FontSpec, Start, P - Start), 10);
  end;

  FBitmap.Canvas.Font.Name := 'Arial';
  FBitmap.Canvas.Font.Height := -Size;
  FBitmap.Canvas.Font.Color := StyleColor('fillStyle');
  FBitmap.Canvas.Brush.Style := bsClear;   // no background box
  if FBitmap.Canvas.GetTextMetrics(TM) then
    Ascent := TM.Ascender
  else
    Ascent := Size;
  FBitmap.Canvas.TextOut(Round(Num(AArgs, 1)), Round(Num(AArgs, 2)) - Ascent, S);
end;


function TCorvusCanvas.JsGetWidth(AObject: TObject): TJSValue;
begin
  Result := FEngine.NewNumber(FBitmap.Width);
end;


procedure TCorvusCanvas.JsSetWidth(AObject: TObject; const AValue: TJSValue);
var
  D: Double;
begin
  D := AValue.ToNumber;
  if (D >= 0) and (D <= 8192) then
    ResizeBitmap(Trunc(D), FBitmap.Height);
end;


function TCorvusCanvas.JsGetHeight(AObject: TObject): TJSValue;
begin
  Result := FEngine.NewNumber(FBitmap.Height);
end;


procedure TCorvusCanvas.JsSetHeight(AObject: TObject; const AValue: TJSValue);
var
  D: Double;
begin
  D := AValue.ToNumber;
  if (D >= 0) and (D <= 8192) then
    ResizeBitmap(FBitmap.Width, Trunc(D));
end;


function TCorvusCanvas.RunScript(const ASource: string): Boolean;
var
  Code, Lower: string;
  StartPos, EndPos: SizeInt;
begin
  Code := ASource;
  Lower := LowerCase(ASource);
  StartPos := Pos('<script>', Lower);
  if StartPos > 0 then
  begin
    Inc(StartPos, Length('<script>'));
    EndPos := Pos('</script>', Lower);
    if EndPos < StartPos then EndPos := Length(ASource) + 1;
    Code := Copy(ASource, StartPos, EndPos - StartPos);
  end;

  Result := False;
  try
    FEngine.Evaluate(UTF8Decode(Code), 'canvas.js');
    Result := True;
  except
    on E: Exception do
      if FLog <> nil then FLog.Add('JS error: ' + E.Message);
  end;

  if FAttached then
    SetBounds(Left, Top, FBitmap.Width, FBitmap.Height);
  Invalidate;
end;


procedure TCorvusCanvas.Paint;
begin
  inherited Paint;
  if FAttached then
    Canvas.Draw(0, 0, FBitmap);
end;


{ Example }


const
  DemoScript: String = // array[0..31] of string = (
    'class CanvasPainter {'#10+
    '  constructor(parent = document.body, width = 300, height = 200) {'#10+
    '    this.data = { width, height, shapes: [] };'#10+
    '    this.canvas = document.createElement(''canvas'');'#10+
    '    this.canvas.width = width;'#10+
    '    this.canvas.height = height;'#10+
    '    parent.appendChild(this.canvas);'#10+
    '    this.ctx = this.canvas.getContext(''2d'');'#10+
    '  }'#10+
    ''#10+
    '  addCircle(x, y, r) { this.addShape({ type: ''circle'', x, y, r }); }'#10+
    '  addText(x, y, text) { this.addShape({ type: ''text'', x, y, text }); }'#10+
    ''#10+
    '  addShape(shape) {'#10+
    '    this.data.shapes.push(shape);'#10+
    '    this.drawShape(shape);'#10+
    '  }'#10+
    ''#10+
    '  drawShape(s) {'#10+
    '    if (s.type === ''circle'') {'#10+
    '      this.ctx.beginPath();'#10+
    '      this.ctx.arc(s.x, s.y, s.r, 0, Math.PI * 2);'#10+
    '      this.ctx.stroke();'#10+
    '    } else if (s.type === ''text'') {'#10+
    '      this.ctx.fillText(s.text, s.x, s.y);'#10+
    '    }'#10+
    '  }'#10+
    '}'#10+
    ''#10+
    'const painter = new CanvasPainter();'#10+
    'painter.addCircle(150, 100, 60);'#10+
    'painter.addText(138, 103, ''Hello'');';


var
  DemoView: TCorvusCanvas = nil;


procedure Example(AParent: TWinControl; ALines: TStrings);
begin
  ALines.Text:=DemoScript;

  FreeAndNil(DemoView);
  DemoView := TCorvusCanvas.Create(AParent);   // owns and frees it
  DemoView.Parent := AParent;
  DemoView.SetBounds(8, 8, 300, 200);
  DemoView.Log := ALines;

  if DemoView.RunScript(DemoScript) then
    ALines.Add('Script finished.');
end;


end.

