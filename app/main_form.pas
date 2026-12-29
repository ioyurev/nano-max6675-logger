unit main_form;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, Dialogs, StdCtrls,
  ExtCtrls, Menus, IniFiles, TAGraph, TASeries, serial_port, csv_logger,
  about_form;

type
  TMainForm = class(TForm)
  private
    FSerial: TWinSerialPort;
    FLogger: TCsvLogger;
    FTimer: TTimer;
    FHasPlotStart: Boolean;
    FPlotStartMs: Cardinal;
    FLastCsvSec: Double;
    FOff1Valid: Boolean;
    FOff2Valid: Boolean;
    FOff1Val: Double;
    FOff2Val: Double;
    FUiReady: Boolean;

    FMainMenu: TMainMenu;

    FPanelConn: TPanel;
    FLblPort: TLabel;
    FCbPort: TComboBox;
    FBtnRefresh: TButton;
    FBtnConnect: TButton;
    FLblConnStatus: TLabel;

    FPanelCards: TPanel;
    FBoxT1: TGroupBox;
    FLblT1Val: TLabel;
    FLblT1Status: TLabel;
    FLblOff1: TLabel;
    FEditOff1: TEdit;
    FLblOff1Err: TLabel;
    FBoxT2: TGroupBox;
    FLblT2Val: TLabel;
    FLblT2Status: TLabel;
    FLblOff2: TLabel;
    FEditOff2: TEdit;
    FLblOff2Err: TLabel;

    FPanelRec: TPanel;
    FLblFile: TLabel;
    FEditFile: TEdit;
    FBtnBrowseDir: TButton;
    FBtnBrowseFile: TButton;
    FBtnRecord: TButton;
    FLblRecStatus: TLabel;

    FPanelChartBar: TPanel;
    FBtnAutoScale: TButton;
    FBtnClearPlot: TButton;
    FLblChartNote: TLabel;

    FChart: TChart;
    FSeries1: TLineSeries;
    FSeries2: TLineSeries;
    FSaveDlg: TSaveDialog;

    function IniPath: string;
    function DefaultCsvPath(const ADir: string): string;
    procedure BuildMenu;
    procedure BuildUI;
    procedure LayoutControls;
    procedure LoadSettings;
    procedure SaveSettings;
    procedure RefreshPorts;
    procedure ValidateOffsets;
    procedure ShowNotice(const ATitle, AText: string; ADlgType: TMsgDlgType);
    procedure UpdateConnUi;
    procedure UpdateRecUi(ALastSec: Double);
    procedure TrimSeriesIfNeeded(ASeries: TLineSeries);

    procedure OnFormResize(Sender: TObject);
    procedure OnRefreshClick(Sender: TObject);
    procedure OnConnectClick(Sender: TObject);
    procedure OnBrowseDirClick(Sender: TObject);
    procedure OnBrowseFileClick(Sender: TObject);
    procedure OnRecordClick(Sender: TObject);
    procedure OnAutoScaleClick(Sender: TObject);
    procedure OnClearPlotClick(Sender: TObject);
    procedure OnAboutClick(Sender: TObject);
    procedure OnExitClick(Sender: TObject);
    procedure OnOffsetChanged(Sender: TObject);
    procedure OnPollTimer(Sender: TObject);
    procedure OnFormCloseQuery(Sender: TObject; var CanClose: Boolean);
  public
    constructor Create(TheOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

const
  MAX_CHART_POINTS = 2400;  // ~10 минут при частоте 4 Гц.
  LAYOUT_PAD = 12;
  LAYOUT_GAP = 8;
  BTN_HEIGHT = 28;
  INVALID_BG_COLOR = TColor($00D0D0FF);  // Светло-красный (BGR).

constructor TMainForm.Create(TheOwner: TComponent);
begin
  inherited CreateNew(TheOwner);
  FUiReady := False;
  FSerial := TWinSerialPort.Create;
  FLogger := TCsvLogger.Create;
  FHasPlotStart := False;
  FPlotStartMs := 0;
  FLastCsvSec := 0.0;
  FOff1Valid := True;
  FOff2Valid := True;
  FOff1Val := 0.0;
  FOff2Val := 0.0;

  BuildMenu;
  BuildUI;
  LoadSettings;
  ValidateOffsets;
  RefreshPorts;
  UpdateConnUi;
  UpdateRecUi(0.0);

  FUiReady := True;
  LayoutControls;
  OnResize := @OnFormResize;
  OnCloseQuery := @OnFormCloseQuery;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 50;
  FTimer.OnTimer := @OnPollTimer;
  FTimer.Enabled := True;
end;

destructor TMainForm.Destroy;
begin
  if FTimer <> nil then
    FTimer.Enabled := False;
  SaveSettings;
  FLogger.Free;
  FSerial.Free;
  inherited Destroy;
end;

function TMainForm.IniPath: string;
begin
  Result := ExtractFilePath(ParamStr(0)) + 'nano_logger.ini';
end;

function TMainForm.DefaultCsvPath(const ADir: string): string;
var
  BaseDir: string;
begin
  BaseDir := Trim(ADir);
  if (BaseDir = '') or (not DirectoryExists(BaseDir)) then
    BaseDir := ExtractFileDir(ParamStr(0));
  Result := IncludeTrailingPathDelimiter(BaseDir) +
    FormatDateTime('yyyy-mm-dd_hh-nn-ss', Now) + '.csv';
end;

procedure TMainForm.ShowNotice(const ATitle, AText: string; ADlgType: TMsgDlgType);
begin
  QuestionDlg(ATitle, AText, ADlgType, [mrOk, 'Понятно', 'IsDefault'], 0);
end;

procedure TMainForm.BuildMenu;
var
  MFile, MHelp, Item: TMenuItem;
begin
  FMainMenu := TMainMenu.Create(Self);

  MFile := TMenuItem.Create(FMainMenu);
  MFile.Caption := 'Файл';
  FMainMenu.Items.Add(MFile);

  Item := TMenuItem.Create(MFile);
  Item.Caption := 'Выбрать папку сохранения...';
  Item.OnClick := @OnBrowseDirClick;
  MFile.Add(Item);

  Item := TMenuItem.Create(MFile);
  Item.Caption := 'Выбрать файл CSV...';
  Item.OnClick := @OnBrowseFileClick;
  MFile.Add(Item);

  Item := TMenuItem.Create(MFile);
  Item.Caption := '-';
  MFile.Add(Item);

  Item := TMenuItem.Create(MFile);
  Item.Caption := 'Выход';
  Item.OnClick := @OnExitClick;
  MFile.Add(Item);

  MHelp := TMenuItem.Create(FMainMenu);
  MHelp.Caption := 'Справка';
  FMainMenu.Items.Add(MHelp);

  Item := TMenuItem.Create(MHelp);
  Item.Caption := 'О программе...';
  Item.OnClick := @OnAboutClick;
  MHelp.Add(Item);

  Menu := FMainMenu;
end;

procedure TMainForm.BuildUI;
begin
  Caption := APP_TITLE + ' v' + APP_VERSION + ' (2x тип K)';
  ClientWidth := 880;
  ClientHeight := 580;
  Constraints.MinWidth := 700;
  Constraints.MinHeight := 480;
  Position := poScreenCenter;
  ShowHint := True;

  // 1. Панель подключения COM-порта
  FPanelConn := TPanel.Create(Self);
  FPanelConn.Parent := Self;
  FPanelConn.Align := alTop;
  FPanelConn.Height := 48;
  FPanelConn.BevelOuter := bvNone;

  FLblPort := TLabel.Create(FPanelConn);
  FLblPort.Parent := FPanelConn;
  FLblPort.Caption := 'COM-порт:';
  FLblPort.AutoSize := True;

  FCbPort := TComboBox.Create(FPanelConn);
  FCbPort.Parent := FPanelConn;
  FCbPort.Style := csDropDownList;
  FCbPort.Width := 110;

  FBtnRefresh := TButton.Create(FPanelConn);
  FBtnRefresh.Parent := FPanelConn;
  FBtnRefresh.Caption := 'Обновить';
  FBtnRefresh.Width := 90;
  FBtnRefresh.Height := BTN_HEIGHT;
  FBtnRefresh.OnClick := @OnRefreshClick;

  FBtnConnect := TButton.Create(FPanelConn);
  FBtnConnect.Parent := FPanelConn;
  FBtnConnect.Caption := 'Подключить';
  FBtnConnect.Width := 112;
  FBtnConnect.Height := BTN_HEIGHT;
  FBtnConnect.OnClick := @OnConnectClick;

  FLblConnStatus := TLabel.Create(FPanelConn);
  FLblConnStatus.Parent := FPanelConn;
  FLblConnStatus.AutoSize := False;
  FLblConnStatus.Font.Style := [fsBold];

  // 2. Карточки крупных показаний T1 и T2
  FPanelCards := TPanel.Create(Self);
  FPanelCards.Parent := Self;
  FPanelCards.Align := alTop;
  FPanelCards.Height := 124;
  FPanelCards.BevelOuter := bvNone;

  FBoxT1 := TGroupBox.Create(FPanelCards);
  FBoxT1.Parent := FPanelCards;
  FBoxT1.Caption := 'Канал 1 (D10)';

  FLblT1Val := TLabel.Create(FBoxT1);
  FLblT1Val.Parent := FBoxT1;
  FLblT1Val.Caption := '--- °C';
  FLblT1Val.Font.Size := 24;
  FLblT1Val.Font.Style := [fsBold];
  FLblT1Val.Font.Color := clMaroon;

  FLblT1Status := TLabel.Create(FBoxT1);
  FLblT1Status.Parent := FBoxT1;
  FLblT1Status.Caption := 'Статус: ожидание';

  FLblOff1 := TLabel.Create(FBoxT1);
  FLblOff1.Parent := FBoxT1;
  FLblOff1.Caption := 'Смещение, °C:';
  FLblOff1.AutoSize := True;

  FEditOff1 := TEdit.Create(FBoxT1);
  FEditOff1.Parent := FBoxT1;
  FEditOff1.Text := '0.00';
  FEditOff1.Width := 104;
  FEditOff1.ShowHint := True;
  FEditOff1.Hint := 'Прибавляется к сырому значению (фиксируется при старте записи)';

  FLblOff1Err := TLabel.Create(FBoxT1);
  FLblOff1Err.Parent := FBoxT1;
  FLblOff1Err.Caption := '';
  FLblOff1Err.Font.Color := clRed;

  FBoxT2 := TGroupBox.Create(FPanelCards);
  FBoxT2.Parent := FPanelCards;
  FBoxT2.Caption := 'Канал 2 (D9)';

  FLblT2Val := TLabel.Create(FBoxT2);
  FLblT2Val.Parent := FBoxT2;
  FLblT2Val.Caption := '--- °C';
  FLblT2Val.Font.Size := 24;
  FLblT2Val.Font.Style := [fsBold];
  FLblT2Val.Font.Color := clNavy;

  FLblT2Status := TLabel.Create(FBoxT2);
  FLblT2Status.Parent := FBoxT2;
  FLblT2Status.Caption := 'Статус: ожидание';

  FLblOff2 := TLabel.Create(FBoxT2);
  FLblOff2.Parent := FBoxT2;
  FLblOff2.Caption := 'Смещение, °C:';
  FLblOff2.AutoSize := True;

  FEditOff2 := TEdit.Create(FBoxT2);
  FEditOff2.Parent := FBoxT2;
  FEditOff2.Text := '0.00';
  FEditOff2.Width := 104;
  FEditOff2.ShowHint := True;
  FEditOff2.Hint := 'Прибавляется к сырому значению (фиксируется при старте записи)';

  FLblOff2Err := TLabel.Create(FBoxT2);
  FLblOff2Err.Parent := FBoxT2;
  FLblOff2Err.Caption := '';
  FLblOff2Err.Font.Color := clRed;

  // Привязываем обработчики после создания всех элементов карточек.
  FEditOff1.OnChange := @OnOffsetChanged;
  FEditOff2.OnChange := @OnOffsetChanged;

  // 3. Панель пути сохранения и записи CSV
  FPanelRec := TPanel.Create(Self);
  FPanelRec.Parent := Self;
  FPanelRec.Align := alTop;
  FPanelRec.Height := 70;
  FPanelRec.BevelOuter := bvNone;

  FLblFile := TLabel.Create(FPanelRec);
  FLblFile.Parent := FPanelRec;
  FLblFile.Caption := 'Файл CSV:';
  FLblFile.AutoSize := True;

  FEditFile := TEdit.Create(FPanelRec);
  FEditFile.Parent := FPanelRec;

  FBtnBrowseDir := TButton.Create(FPanelRec);
  FBtnBrowseDir.Parent := FPanelRec;
  FBtnBrowseDir.Caption := 'Выбрать папку...';
  FBtnBrowseDir.Width := 132;
  FBtnBrowseDir.Height := BTN_HEIGHT;
  FBtnBrowseDir.OnClick := @OnBrowseDirClick;

  FBtnBrowseFile := TButton.Create(FPanelRec);
  FBtnBrowseFile.Parent := FPanelRec;
  FBtnBrowseFile.Caption := 'Выбрать файл...';
  FBtnBrowseFile.Width := 136;
  FBtnBrowseFile.Height := BTN_HEIGHT;
  FBtnBrowseFile.OnClick := @OnBrowseFileClick;

  FBtnRecord := TButton.Create(FPanelRec);
  FBtnRecord.Parent := FPanelRec;
  FBtnRecord.Caption := 'Старт записи';
  FBtnRecord.Width := 126;
  FBtnRecord.Height := BTN_HEIGHT;
  FBtnRecord.ShowHint := True;
  FBtnRecord.OnClick := @OnRecordClick;

  FLblRecStatus := TLabel.Create(FPanelRec);
  FLblRecStatus.Parent := FPanelRec;
  FLblRecStatus.AutoSize := False;
  FLblRecStatus.Font.Style := [fsBold];

  // 4. Полоса управления графиком и TAChart
  FPanelChartBar := TPanel.Create(Self);
  FPanelChartBar.Parent := Self;
  FPanelChartBar.Align := alTop;
  FPanelChartBar.Height := 36;
  FPanelChartBar.BevelOuter := bvNone;

  FBtnAutoScale := TButton.Create(FPanelChartBar);
  FBtnAutoScale.Parent := FPanelChartBar;
  FBtnAutoScale.Caption := 'Автомасштаб';
  FBtnAutoScale.Width := 112;
  FBtnAutoScale.Height := 26;
  FBtnAutoScale.Left := LAYOUT_PAD;
  FBtnAutoScale.Top := 5;
  FBtnAutoScale.OnClick := @OnAutoScaleClick;

  FBtnClearPlot := TButton.Create(FPanelChartBar);
  FBtnClearPlot.Parent := FPanelChartBar;
  FBtnClearPlot.Caption := 'Очистить график';
  FBtnClearPlot.Width := 126;
  FBtnClearPlot.Height := 26;
  FBtnClearPlot.Left := FBtnAutoScale.Left + FBtnAutoScale.Width + LAYOUT_GAP;
  FBtnClearPlot.Top := 5;
  FBtnClearPlot.OnClick := @OnClearPlotClick;

  FLblChartNote := TLabel.Create(FPanelChartBar);
  FLblChartNote.Parent := FPanelChartBar;
  FLblChartNote.Caption := 'На графике последние 10 мин; в CSV пишутся все точки.';
  FLblChartNote.Left := FBtnClearPlot.Left + FBtnClearPlot.Width + 14;
  FLblChartNote.Top := 10;

  FChart := TChart.Create(Self);
  FChart.Parent := Self;
  FChart.Align := alClient;
  FChart.Legend.Visible := True;
  FChart.LeftAxis.Title.Caption := 'T, °C';
  FChart.LeftAxis.Title.Visible := True;
  FChart.BottomAxis.Title.Caption := 't, с';
  FChart.BottomAxis.Title.Visible := True;
  FChart.Title.Visible := False;

  FSeries1 := TLineSeries.Create(FChart);
  FSeries1.Title := 'Канал 1 (D10)';
  FSeries1.SeriesColor := clRed;
  FSeries1.LinePen.Width := 2;
  FSeries1.ShowPoints := False;
  FChart.AddSeries(FSeries1);

  FSeries2 := TLineSeries.Create(FChart);
  FSeries2.Title := 'Канал 2 (D9)';
  FSeries2.SeriesColor := clBlue;
  FSeries2.LinePen.Width := 2;
  FSeries2.ShowPoints := False;
  FChart.AddSeries(FSeries2);

  FSaveDlg := TSaveDialog.Create(Self);
  FSaveDlg.Title := 'Сохранить лог температуры CSV';
  FSaveDlg.Filter := 'CSV файлы (*.csv)|*.csv|Все файлы (*.*)|*.*';
  FSaveDlg.DefaultExt := 'csv';
  FSaveDlg.Options := [ofOverwritePrompt, ofPathMustExist, ofEnableSizing];
end;

procedure TMainForm.LayoutControls;
var
  W, CardW, InnerW: Integer;
begin
  if not FUiReady then
    Exit;
  W := ClientWidth;

  // Панель подключения
  FLblPort.Left := LAYOUT_PAD;
  FLblPort.Top := 16;
  FCbPort.Left := FLblPort.Left + FLblPort.Width + LAYOUT_GAP;
  FCbPort.Top := 12;
  FBtnRefresh.Left := FCbPort.Left + FCbPort.Width + LAYOUT_GAP;
  FBtnRefresh.Top := 10;
  FBtnConnect.Left := FBtnRefresh.Left + FBtnRefresh.Width + LAYOUT_GAP;
  FBtnConnect.Top := 10;
  FLblConnStatus.Left := FBtnConnect.Left + FBtnConnect.Width + 14;
  FLblConnStatus.Top := 16;
  FLblConnStatus.Width := Max(80, W - LAYOUT_PAD - FLblConnStatus.Left);
  FLblConnStatus.Height := 20;

  // Две карточки поровну
  CardW := Max(280, (W - 3 * LAYOUT_PAD) div 2);
  FBoxT1.SetBounds(LAYOUT_PAD, 4, CardW, 114);
  FBoxT2.SetBounds(2 * LAYOUT_PAD + CardW, 4, W - 3 * LAYOUT_PAD - CardW, 114);

  InnerW := FBoxT1.ClientWidth;
  FLblT1Val.SetBounds(12, 14, Max(120, InnerW - 138), 44);
  FLblT1Status.SetBounds(12, 66, Max(120, InnerW - 138), 20);
  FLblOff1.Left := InnerW - 118;
  FLblOff1.Top := 20;
  FEditOff1.Left := InnerW - 118;
  FEditOff1.Top := 40;
  FLblOff1Err.SetBounds(InnerW - 118, 66, 108, 20);

  InnerW := FBoxT2.ClientWidth;
  FLblT2Val.SetBounds(12, 14, Max(120, InnerW - 138), 44);
  FLblT2Status.SetBounds(12, 66, Max(120, InnerW - 138), 20);
  FLblOff2.Left := InnerW - 118;
  FLblOff2.Top := 20;
  FEditOff2.Left := InnerW - 118;
  FEditOff2.Top := 40;
  FLblOff2Err.SetBounds(InnerW - 118, 66, 108, 20);

  // Панель записи CSV — кнопки выровнены справа налево без выхода за границу
  FLblFile.Left := LAYOUT_PAD;
  FLblFile.Top := 13;
  FBtnRecord.Left := W - LAYOUT_PAD - FBtnRecord.Width;
  FBtnRecord.Top := 8;
  FBtnBrowseFile.Left := FBtnRecord.Left - LAYOUT_GAP - FBtnBrowseFile.Width;
  FBtnBrowseFile.Top := 8;
  FBtnBrowseDir.Left := FBtnBrowseFile.Left - LAYOUT_GAP - FBtnBrowseDir.Width;
  FBtnBrowseDir.Top := 8;
  FEditFile.Left := FLblFile.Left + FLblFile.Width + LAYOUT_GAP;
  FEditFile.Top := 10;
  FEditFile.Width := Max(100, FBtnBrowseDir.Left - LAYOUT_GAP - FEditFile.Left);
  FLblRecStatus.SetBounds(LAYOUT_PAD, 43, Max(200, W - 2 * LAYOUT_PAD), 20);
end;

procedure TMainForm.OnFormResize(Sender: TObject);
begin
  LayoutControls;
end;

procedure TMainForm.LoadSettings;
var
  Ini: TIniFile;
  SavedDir: string;
begin
  Ini := TIniFile.Create(IniPath);
  try
    SavedDir := Ini.ReadString('Settings', 'SaveDir', '');
    FEditOff1.Text := Ini.ReadString('Settings', 'Offset1', '0.00');
    FEditOff2.Text := Ini.ReadString('Settings', 'Offset2', '0.00');
    FEditFile.Text := DefaultCsvPath(SavedDir);
    FCbPort.Hint := Ini.ReadString('Settings', 'Port', '');
  finally
    Ini.Free;
  end;
end;

procedure TMainForm.SaveSettings;
var
  Ini: TIniFile;
  SaveDir: string;
begin
  SaveDir := ExtractFileDir(Trim(FEditFile.Text));
  Ini := TIniFile.Create(IniPath);
  try
    try
      if FCbPort.Text <> '' then
        Ini.WriteString('Settings', 'Port', FCbPort.Text);
      if SaveDir <> '' then
        Ini.WriteString('Settings', 'SaveDir', SaveDir);
      Ini.WriteString('Settings', 'Offset1', Trim(FEditOff1.Text));
      Ini.WriteString('Settings', 'Offset2', Trim(FEditOff2.Text));
    except
      // Каталог запуска может быть защищён от записи (например, Program Files).
    end;
  finally
    Ini.Free;
  end;
end;

procedure TMainForm.RefreshPorts;
var
  PrevPort: string;
  Idx: Integer;
begin
  PrevPort := FCbPort.Text;
  if PrevPort = '' then
    PrevPort := FCbPort.Hint;

  ListSerialPorts(FCbPort.Items);
  if FCbPort.Items.Count = 0 then
    Exit;

  Idx := FCbPort.Items.IndexOf(PrevPort);
  if Idx >= 0 then
    FCbPort.ItemIndex := Idx
  else
    FCbPort.ItemIndex := 0;
end;

procedure TMainForm.ValidateOffsets;
begin
  FOff1Valid := ParseOffsetText(FEditOff1.Text, FOff1Val);
  if FOff1Valid then
  begin
    FEditOff1.Color := clWindow;
    FLblOff1Err.Caption := '';
  end
  else
  begin
    FEditOff1.Color := INVALID_BG_COLOR;
    FLblOff1Err.Caption := 'Неверное число';
  end;

  FOff2Valid := ParseOffsetText(FEditOff2.Text, FOff2Val);
  if FOff2Valid then
  begin
    FEditOff2.Color := clWindow;
    FLblOff2Err.Caption := '';
  end
  else
  begin
    FEditOff2.Color := INVALID_BG_COLOR;
    FLblOff2Err.Caption := 'Неверное число';
  end;
end;

procedure TMainForm.OnOffsetChanged(Sender: TObject);
begin
  ValidateOffsets;
  UpdateRecUi(FLastCsvSec);
end;

procedure TMainForm.UpdateConnUi;
begin
  if FSerial.IsOpen then
  begin
    FBtnConnect.Caption := 'Отключить';
    FCbPort.Enabled := False;
    FBtnRefresh.Enabled := False;
    FLblConnStatus.Caption := 'Подключено: ' + FSerial.PortName;
    FLblConnStatus.Font.Color := clGreen;
  end
  else
  begin
    FBtnConnect.Caption := 'Подключить';
    FCbPort.Enabled := True;
    FBtnRefresh.Enabled := True;
    FLblConnStatus.Caption := 'Отключено';
    FLblConnStatus.Font.Color := clRed;
  end;
  UpdateRecUi(FLastCsvSec);
end;

procedure TMainForm.UpdateRecUi(ALastSec: Double);
var
  TotalSec: Integer;
begin
  FLastCsvSec := ALastSec;
  if FLogger.Active then
  begin
    TotalSec := Trunc(ALastSec);
    if TotalSec < 0 then
      TotalSec := 0;
    FBtnRecord.Caption := 'Стоп записи';
    FBtnRecord.Enabled := True;
    FBtnRecord.Hint := 'Остановить запись и сбросить буфер файла CSV';
    FEditFile.Enabled := False;
    FBtnBrowseDir.Enabled := False;
    FBtnBrowseFile.Enabled := False;
    FEditOff1.Enabled := False;
    FEditOff2.Enabled := False;
    FLblRecStatus.Caption := Format(
      'Запись активна: %d т. (%2.2d:%2.2d) — %s',
      [FLogger.PointCount, TotalSec div 60, TotalSec mod 60, ExtractFileName(FLogger.FilePath)]
    );
    FLblRecStatus.Font.Color := clRed;
  end
  else
  begin
    FBtnRecord.Caption := 'Старт записи';
    FBtnRecord.Enabled := FSerial.IsOpen and FOff1Valid and FOff2Valid;
    if not FSerial.IsOpen then
      FBtnRecord.Hint := 'Сначала подключитесь к COM-порту Arduino Nano'
    else if (not FOff1Valid) or (not FOff2Valid) then
      FBtnRecord.Hint := 'Исправьте значение смещения (допустимы точка и запятая)'
    else
      FBtnRecord.Hint := 'Начать запись показаний в выбранный файл CSV';
    FEditFile.Enabled := True;
    FBtnBrowseDir.Enabled := True;
    FBtnBrowseFile.Enabled := True;
    FEditOff1.Enabled := True;
    FEditOff2.Enabled := True;
    FLblRecStatus.Caption := 'Запись не ведётся';
    FLblRecStatus.Font.Color := clWindowText;
  end;
end;

procedure TMainForm.TrimSeriesIfNeeded(ASeries: TLineSeries);
begin
  while ASeries.Count > MAX_CHART_POINTS do
    ASeries.Delete(0);
end;

procedure TMainForm.OnRefreshClick(Sender: TObject);
begin
  RefreshPorts;
end;

procedure TMainForm.OnConnectClick(Sender: TObject);
begin
  if FSerial.IsOpen then
  begin
    if FLogger.Active then
      FLogger.Stop;
    FSerial.Close;
    FHasPlotStart := False;
    UpdateConnUi;
    Exit;
  end;

  if FCbPort.Text = '' then
  begin
    ShowNotice(
      'COM-порт не выбран',
      'Подключите Arduino Nano к USB и нажмите «Обновить».',
      mtInformation
    );
    Exit;
  end;

  if not FSerial.Open(FCbPort.Text, 115200) then
  begin
    ShowNotice('Ошибка подключения', FSerial.LastError, mtError);
    Exit;
  end;

  FSeries1.Clear;
  FSeries2.Clear;
  FHasPlotStart := False;
  SaveSettings;
  UpdateConnUi;
end;

procedure TMainForm.OnBrowseDirClick(Sender: TObject);
var
  CurDir, ChosenDir: string;
begin
  CurDir := ExtractFileDir(Trim(FEditFile.Text));
  if (CurDir = '') or (not DirectoryExists(CurDir)) then
    CurDir := ExtractFileDir(ParamStr(0));
  if SelectDirectory('Выберите папку для сохранения CSV', CurDir, ChosenDir) then
  begin
    FEditFile.Text := DefaultCsvPath(ChosenDir);
    SaveSettings;
  end;
end;

procedure TMainForm.OnBrowseFileClick(Sender: TObject);
var
  CurPath: string;
begin
  CurPath := Trim(FEditFile.Text);
  if CurPath <> '' then
  begin
    FSaveDlg.InitialDir := ExtractFileDir(CurPath);
    FSaveDlg.FileName := ExtractFileName(CurPath);
  end;
  if FSaveDlg.Execute then
  begin
    FEditFile.Text := FSaveDlg.FileName;
    SaveSettings;
  end;
end;

procedure TMainForm.OnRecordClick(Sender: TObject);
var
  TargetPath: string;
begin
  if FLogger.Active then
  begin
    FLogger.Stop;
    FEditFile.Text := DefaultCsvPath(ExtractFileDir(FLogger.FilePath));
    UpdateRecUi(0.0);
    Exit;
  end;

  if not FSerial.IsOpen then
  begin
    ShowNotice('Нет подключения', 'Сначала подключитесь к COM-порту Arduino Nano.', mtWarning);
    Exit;
  end;
  ValidateOffsets;
  if (not FOff1Valid) or (not FOff2Valid) then
  begin
    ShowNotice(
      'Некорректное смещение',
      'Исправьте выделенное поле смещения (допустимы точка и запятая).',
      mtWarning
    );
    Exit;
  end;

  TargetPath := Trim(FEditFile.Text);
  if TargetPath = '' then
    TargetPath := DefaultCsvPath('');
  FEditFile.Text := TargetPath;

  if not FLogger.Start(TargetPath, FSerial.PortName, FOff1Val, FOff2Val) then
  begin
    ShowNotice('Ошибка записи', FLogger.LastError, mtError);
    Exit;
  end;

  SaveSettings;
  FSeries1.Clear;
  FSeries2.Clear;
  FHasPlotStart := False;
  UpdateRecUi(0.0);
end;

procedure TMainForm.OnAutoScaleClick(Sender: TObject);
begin
  FChart.ZoomFull;
end;

procedure TMainForm.OnClearPlotClick(Sender: TObject);
begin
  FSeries1.Clear;
  FSeries2.Clear;
  FHasPlotStart := False;
end;

procedure TMainForm.OnAboutClick(Sender: TObject);
begin
  ShowAboutDialog(Self);
end;

procedure TMainForm.OnExitClick(Sender: TObject);
begin
  Close;
end;

procedure TMainForm.OnPollTimer(Sender: TObject);
var
  Lines: TStringList;
  I: Integer;
  Rec: TSampleRecord;
  PlotSec, CsvSec: Double;
  FS: TFormatSettings;
  Disp1, Disp2: Double;
begin
  if not FSerial.IsOpen then
    Exit;

  Lines := TStringList.Create;
  try
    FSerial.ReadLines(Lines);
    if not FSerial.IsOpen then
    begin
      if FLogger.Active then
        FLogger.Stop;
      UpdateConnUi;
      ShowNotice('Связь прервана', FSerial.LastError, mtError);
      Exit;
    end;

    if Lines.Count = 0 then
      Exit;

    FS := InvariantFormatSettings;
    for I := 0 to Lines.Count - 1 do
    begin
      if not ParseNanoLine(Lines[I], Rec) then
        Continue;

      if not FHasPlotStart then
      begin
        FPlotStartMs := Rec.BoardMs;
        FHasPlotStart := True;
      end;
      PlotSec := Cardinal(Rec.BoardMs - FPlotStartMs) / 1000.0;

      if Rec.Status1 <> ssOk then
      begin
        FLblT1Val.Caption := 'Ошибка';
        FLblT1Val.Font.Color := clRed;
        FLblT1Status.Caption := 'Статус: ' + StatusToRuLabel(Rec.Status1);
      end
      else if not FOff1Valid then
      begin
        FLblT1Val.Caption := '? °C';
        FLblT1Val.Font.Color := clRed;
        FLblT1Status.Caption := 'Статус: проверьте смещение';
      end
      else
      begin
        Disp1 := Rec.T1RawC + FOff1Val;
        FLblT1Val.Caption := FormatFloat('0.00', Disp1, FS) + ' °C';
        FLblT1Val.Font.Color := clMaroon;
        FLblT1Status.Caption := 'Статус: ' + StatusToRuLabel(Rec.Status1);
        FSeries1.AddXY(PlotSec, Disp1);
        TrimSeriesIfNeeded(FSeries1);
      end;

      if Rec.Status2 <> ssOk then
      begin
        FLblT2Val.Caption := 'Ошибка';
        FLblT2Val.Font.Color := clRed;
        FLblT2Status.Caption := 'Статус: ' + StatusToRuLabel(Rec.Status2);
      end
      else if not FOff2Valid then
      begin
        FLblT2Val.Caption := '? °C';
        FLblT2Val.Font.Color := clRed;
        FLblT2Status.Caption := 'Статус: проверьте смещение';
      end
      else
      begin
        Disp2 := Rec.T2RawC + FOff2Val;
        FLblT2Val.Caption := FormatFloat('0.00', Disp2, FS) + ' °C';
        FLblT2Val.Font.Color := clNavy;
        FLblT2Status.Caption := 'Статус: ' + StatusToRuLabel(Rec.Status2);
        FSeries2.AddXY(PlotSec, Disp2);
        TrimSeriesIfNeeded(FSeries2);
      end;

      if FLogger.Active then
      begin
        if not FLogger.AppendSample(Rec, CsvSec) then
        begin
          UpdateRecUi(0.0);
          ShowNotice('Ошибка записи CSV', FLogger.LastError, mtError);
        end
        else
          UpdateRecUi(CsvSec);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

procedure TMainForm.OnFormCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  Ans: Integer;
begin
  CanClose := True;
  if FLogger.Active then
  begin
    Ans := QuestionDlg(
      'Идёт запись',
      'Запись CSV ещё активна. Остановить запись, сохранить файл и закрыть программу?',
      mtConfirmation,
      [mrYes, 'Остановить и закрыть', mrNo, 'Продолжить запись', 'IsDefault'],
      0
    );
    if Ans <> mrYes then
    begin
      CanClose := False;
      Exit;
    end;
    FLogger.Stop;
  end;
  FSerial.Close;
  SaveSettings;
end;

end.
