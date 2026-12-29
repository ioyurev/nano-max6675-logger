unit main_form;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  IniFiles, TAGraph, TASeries, serial_port, csv_logger;

type
  TMainForm = class(TForm)
  private
    FSerial: TWinSerialPort;
    FLogger: TCsvLogger;
    FTimer: TTimer;
    FHasPlotStart: Boolean;
    FPlotStartMs: Cardinal;

    FPanelConn: TPanel;
    FCbPort: TComboBox;
    FBtnRefresh: TButton;
    FBtnConnect: TButton;
    FLblConnStatus: TLabel;

    FPanelCards: TPanel;
    FBoxT1: TGroupBox;
    FLblT1Val: TLabel;
    FLblT1Status: TLabel;
    FEditOff1: TEdit;
    FBoxT2: TGroupBox;
    FLblT2Val: TLabel;
    FLblT2Status: TLabel;
    FEditOff2: TEdit;

    FPanelRec: TPanel;
    FEditFile: TEdit;
    FBtnBrowse: TButton;
    FBtnRecord: TButton;
    FLblRecStatus: TLabel;

    FChart: TChart;
    FSeries1: TLineSeries;
    FSeries2: TLineSeries;
    FSaveDlg: TSaveDialog;

    function IniPath: string;
    function DefaultCsvPath(const ADir: string): string;
    procedure BuildUI;
    procedure LoadSettings;
    procedure SaveSettings;
    procedure RefreshPorts;
    function ReadOffsets(out O1, O2: Double): Boolean;
    procedure UpdateConnUi;
    procedure UpdateRecUi(ALastSec: Double);
    procedure TrimSeriesIfNeeded(ASeries: TLineSeries);

    procedure OnRefreshClick(Sender: TObject);
    procedure OnConnectClick(Sender: TObject);
    procedure OnBrowseClick(Sender: TObject);
    procedure OnRecordClick(Sender: TObject);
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

constructor TMainForm.Create(TheOwner: TComponent);
begin
  inherited CreateNew(TheOwner);
  FSerial := TWinSerialPort.Create;
  FLogger := TCsvLogger.Create;
  FHasPlotStart := False;
  FPlotStartMs := 0;

  BuildUI;
  LoadSettings;
  RefreshPorts;
  UpdateConnUi;
  UpdateRecUi(0.0);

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

procedure TMainForm.BuildUI;
var
  Lbl: TLabel;
begin
  Caption := 'Nano MAX6675 Logger (2x тип K)';
  Width := 820;
  Height := 580;
  Constraints.MinWidth := 680;
  Constraints.MinHeight := 460;
  Position := poScreenCenter;

  // 1. Панель подключения COM-порта
  FPanelConn := TPanel.Create(Self);
  FPanelConn.Parent := Self;
  FPanelConn.Align := alTop;
  FPanelConn.Height := 46;
  FPanelConn.BevelOuter := bvNone;

  Lbl := TLabel.Create(FPanelConn);
  Lbl.Parent := FPanelConn;
  Lbl.Caption := 'COM-порт:';
  Lbl.Left := 12;
  Lbl.Top := 15;

  FCbPort := TComboBox.Create(FPanelConn);
  FCbPort.Parent := FPanelConn;
  FCbPort.Style := csDropDownList;
  FCbPort.Left := 78;
  FCbPort.Top := 11;
  FCbPort.Width := 110;

  FBtnRefresh := TButton.Create(FPanelConn);
  FBtnRefresh.Parent := FPanelConn;
  FBtnRefresh.Caption := 'Обновить';
  FBtnRefresh.Left := 196;
  FBtnRefresh.Top := 10;
  FBtnRefresh.Width := 86;
  FBtnRefresh.Height := 26;
  FBtnRefresh.OnClick := @OnRefreshClick;

  FBtnConnect := TButton.Create(FPanelConn);
  FBtnConnect.Parent := FPanelConn;
  FBtnConnect.Caption := 'Подключить';
  FBtnConnect.Left := 290;
  FBtnConnect.Top := 10;
  FBtnConnect.Width := 108;
  FBtnConnect.Height := 26;
  FBtnConnect.OnClick := @OnConnectClick;

  FLblConnStatus := TLabel.Create(FPanelConn);
  FLblConnStatus.Parent := FPanelConn;
  FLblConnStatus.Left := 412;
  FLblConnStatus.Top := 15;
  FLblConnStatus.Font.Style := [fsBold];

  // 2. Карточки крупных показаний T1 и T2
  FPanelCards := TPanel.Create(Self);
  FPanelCards.Parent := Self;
  FPanelCards.Align := alTop;
  FPanelCards.Height := 118;
  FPanelCards.BevelOuter := bvNone;

  FBoxT1 := TGroupBox.Create(FPanelCards);
  FBoxT1.Parent := FPanelCards;
  FBoxT1.Caption := 'Канал 1 (D10)';
  FBoxT1.Left := 12;
  FBoxT1.Top := 4;
  FBoxT1.Width := 386;
  FBoxT1.Height := 106;
  FBoxT1.Anchors := [akTop, akLeft];

  FLblT1Val := TLabel.Create(FBoxT1);
  FLblT1Val.Parent := FBoxT1;
  FLblT1Val.Caption := '--- °C';
  FLblT1Val.Left := 14;
  FLblT1Val.Top := 16;
  FLblT1Val.Font.Size := 26;
  FLblT1Val.Font.Style := [fsBold];
  FLblT1Val.Font.Color := clMaroon;

  FLblT1Status := TLabel.Create(FBoxT1);
  FLblT1Status.Parent := FBoxT1;
  FLblT1Status.Caption := 'Статус: ожидание';
  FLblT1Status.Left := 14;
  FLblT1Status.Top := 66;

  Lbl := TLabel.Create(FBoxT1);
  Lbl.Parent := FBoxT1;
  Lbl.Caption := 'Смещение, °C:';
  Lbl.Left := 220;
  Lbl.Top := 26;

  FEditOff1 := TEdit.Create(FBoxT1);
  FEditOff1.Parent := FBoxT1;
  FEditOff1.Text := '0.00';
  FEditOff1.Left := 220;
  FEditOff1.Top := 46;
  FEditOff1.Width := 90;

  FBoxT2 := TGroupBox.Create(FPanelCards);
  FBoxT2.Parent := FPanelCards;
  FBoxT2.Caption := 'Канал 2 (D9)';
  FBoxT2.Left := 412;
  FBoxT2.Top := 4;
  FBoxT2.Width := 396;
  FBoxT2.Height := 106;
  FBoxT2.Anchors := [akTop, akLeft, akRight];

  FLblT2Val := TLabel.Create(FBoxT2);
  FLblT2Val.Parent := FBoxT2;
  FLblT2Val.Caption := '--- °C';
  FLblT2Val.Left := 14;
  FLblT2Val.Top := 16;
  FLblT2Val.Font.Size := 26;
  FLblT2Val.Font.Style := [fsBold];
  FLblT2Val.Font.Color := clNavy;

  FLblT2Status := TLabel.Create(FBoxT2);
  FLblT2Status.Parent := FBoxT2;
  FLblT2Status.Caption := 'Статус: ожидание';
  FLblT2Status.Left := 14;
  FLblT2Status.Top := 66;

  Lbl := TLabel.Create(FBoxT2);
  Lbl.Parent := FBoxT2;
  Lbl.Caption := 'Смещение, °C:';
  Lbl.Left := 220;
  Lbl.Top := 26;

  FEditOff2 := TEdit.Create(FBoxT2);
  FEditOff2.Parent := FBoxT2;
  FEditOff2.Text := '0.00';
  FEditOff2.Left := 220;
  FEditOff2.Top := 46;
  FEditOff2.Width := 90;

  // 3. Панель записи CSV
  FPanelRec := TPanel.Create(Self);
  FPanelRec.Parent := Self;
  FPanelRec.Align := alTop;
  FPanelRec.Height := 64;
  FPanelRec.BevelOuter := bvNone;

  Lbl := TLabel.Create(FPanelRec);
  Lbl.Parent := FPanelRec;
  Lbl.Caption := 'Файл CSV:';
  Lbl.Left := 12;
  Lbl.Top := 10;

  FEditFile := TEdit.Create(FPanelRec);
  FEditFile.Parent := FPanelRec;
  FEditFile.Left := 78;
  FEditFile.Top := 6;
  FEditFile.Width := 500;
  FEditFile.Anchors := [akTop, akLeft, akRight];

  FBtnBrowse := TButton.Create(FPanelRec);
  FBtnBrowse.Parent := FPanelRec;
  FBtnBrowse.Caption := 'Обзор...';
  FBtnBrowse.Left := 586;
  FBtnBrowse.Top := 5;
  FBtnBrowse.Width := 82;
  FBtnBrowse.Height := 26;
  FBtnBrowse.Anchors := [akTop, akRight];
  FBtnBrowse.OnClick := @OnBrowseClick;

  FBtnRecord := TButton.Create(FPanelRec);
  FBtnRecord.Parent := FPanelRec;
  FBtnRecord.Caption := 'Старт записи';
  FBtnRecord.Left := 676;
  FBtnRecord.Top := 5;
  FBtnRecord.Width := 130;
  FBtnRecord.Height := 26;
  FBtnRecord.Anchors := [akTop, akRight];
  FBtnRecord.OnClick := @OnRecordClick;

  FLblRecStatus := TLabel.Create(FPanelRec);
  FLblRecStatus.Parent := FPanelRec;
  FLblRecStatus.Left := 12;
  FLblRecStatus.Top := 38;
  FLblRecStatus.Font.Style := [fsBold];

  // 4. Живой график TAChart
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
    if FCbPort.Text <> '' then
      Ini.WriteString('Settings', 'Port', FCbPort.Text);
    if SaveDir <> '' then
      Ini.WriteString('Settings', 'SaveDir', SaveDir);
    Ini.WriteString('Settings', 'Offset1', Trim(FEditOff1.Text));
    Ini.WriteString('Settings', 'Offset2', Trim(FEditOff2.Text));
  except
    // Если каталог запуска защищён от записи, просто пропускаем сохранение .ini.
  end;
  Ini.Free;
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

function TMainForm.ReadOffsets(out O1, O2: Double): Boolean;
begin
  if not ParseOffsetText(FEditOff1.Text, O1) then
  begin
    MessageDlg('Ошибка ввода', 'Некорректное смещение канала 1.', mtWarning, [mbOK], 0);
    Exit(False);
  end;
  if not ParseOffsetText(FEditOff2.Text, O2) then
  begin
    MessageDlg('Ошибка ввода', 'Некорректное смещение канала 2.', mtWarning, [mbOK], 0);
    Exit(False);
  end;
  Result := True;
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
end;

procedure TMainForm.UpdateRecUi(ALastSec: Double);
var
  TotalSec: Integer;
begin
  if FLogger.Active then
  begin
    TotalSec := Trunc(ALastSec);
    if TotalSec < 0 then
      TotalSec := 0;
    FBtnRecord.Caption := 'Стоп записи';
    FEditFile.Enabled := False;
    FBtnBrowse.Enabled := False;
    FEditOff1.Enabled := False;
    FEditOff2.Enabled := False;
    FLblRecStatus.Caption := Format(
      'Запись: %d т. (%2.2d:%2.2d) -> %s',
      [FLogger.PointCount, TotalSec div 60, TotalSec mod 60, ExtractFileName(FLogger.FilePath)]
    );
    FLblRecStatus.Font.Color := clRed;
  end
  else
  begin
    FBtnRecord.Caption := 'Старт записи';
    FEditFile.Enabled := True;
    FBtnBrowse.Enabled := True;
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
    begin
      FLogger.Stop;
      UpdateRecUi(0.0);
    end;
    FSerial.Close;
    FHasPlotStart := False;
    UpdateConnUi;
    Exit;
  end;

  if FCbPort.Text = '' then
  begin
    MessageDlg('COM-порт не выбран', 'Подключите Arduino Nano и нажмите «Обновить».', mtInformation, [mbOK], 0);
    Exit;
  end;

  if not FSerial.Open(FCbPort.Text, 115200) then
  begin
    MessageDlg('Ошибка подключения', FSerial.LastError, mtError, [mbOK], 0);
    Exit;
  end;

  FSeries1.Clear;
  FSeries2.Clear;
  FHasPlotStart := False;
  SaveSettings;
  UpdateConnUi;
end;

procedure TMainForm.OnBrowseClick(Sender: TObject);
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
    FEditFile.Text := FSaveDlg.FileName;
end;

procedure TMainForm.OnRecordClick(Sender: TObject);
var
  O1, O2: Double;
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
    MessageDlg('Нет подключения', 'Сначала подключитесь к COM-порту Arduino Nano.', mtWarning, [mbOK], 0);
    Exit;
  end;
  if not ReadOffsets(O1, O2) then
    Exit;

  TargetPath := Trim(FEditFile.Text);
  if TargetPath = '' then
    TargetPath := DefaultCsvPath('');
  FEditFile.Text := TargetPath;

  if not FLogger.Start(TargetPath, FSerial.PortName, O1, O2) then
  begin
    MessageDlg('Ошибка записи', FLogger.LastError, mtError, [mbOK], 0);
    Exit;
  end;

  SaveSettings;
  FSeries1.Clear;
  FSeries2.Clear;
  FHasPlotStart := False;
  UpdateRecUi(0.0);
end;

procedure TMainForm.OnPollTimer(Sender: TObject);
var
  Lines: TStringList;
  I: Integer;
  Rec: TSampleRecord;
  O1, O2: Double;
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
      begin
        FLogger.Stop;
        UpdateRecUi(0.0);
      end;
      UpdateConnUi;
      MessageDlg('Связь прервана', FSerial.LastError, mtError, [mbOK], 0);
      Exit;
    end;

    if Lines.Count = 0 then
      Exit;

    if not ParseOffsetText(FEditOff1.Text, O1) then O1 := 0.0;
    if not ParseOffsetText(FEditOff2.Text, O2) then O2 := 0.0;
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

      if Rec.Status1 = ssOk then
      begin
        Disp1 := Rec.T1RawC + O1;
        FLblT1Val.Caption := FormatFloat('0.00', Disp1, FS) + ' °C';
        FLblT1Val.Font.Color := clMaroon;
        FSeries1.AddXY(PlotSec, Disp1);
        TrimSeriesIfNeeded(FSeries1);
      end
      else
      begin
        FLblT1Val.Caption := 'Ошибка';
        FLblT1Val.Font.Color := clRed;
      end;
      FLblT1Status.Caption := 'Статус: ' + StatusToRuLabel(Rec.Status1);

      if Rec.Status2 = ssOk then
      begin
        Disp2 := Rec.T2RawC + O2;
        FLblT2Val.Caption := FormatFloat('0.00', Disp2, FS) + ' °C';
        FLblT2Val.Font.Color := clNavy;
        FSeries2.AddXY(PlotSec, Disp2);
        TrimSeriesIfNeeded(FSeries2);
      end
      else
      begin
        FLblT2Val.Caption := 'Ошибка';
        FLblT2Val.Font.Color := clRed;
      end;
      FLblT2Status.Caption := 'Статус: ' + StatusToRuLabel(Rec.Status2);

      if FLogger.Active then
      begin
        if not FLogger.AppendSample(Rec, CsvSec) then
        begin
          UpdateRecUi(0.0);
          MessageDlg('Ошибка записи CSV', FLogger.LastError, mtError, [mbOK], 0);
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
    Ans := MessageDlg(
      'Идёт запись',
      'Запись CSV ещё активна. Остановить запись, сохранить файл и закрыть программу?',
      mtConfirmation,
      [mbYes, mbNo],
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
