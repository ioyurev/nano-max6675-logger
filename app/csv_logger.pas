unit csv_logger;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Windows;

type
  TSensorStatus = (ssOk, ssOpen, ssNoComm);

  TSampleRecord = record
    Seq: Cardinal;
    BoardMs: Cardinal;
    T1RawC: Double;
    Status1: TSensorStatus;
    T2RawC: Double;
    Status2: TSensorStatus;
  end;

  TCsvLogger = class
  private
    FStream: TFileStream;
    FFilePath: string;
    FOffset1: Double;
    FOffset2: Double;
    FHasFirstMs: Boolean;
    FFirstBoardMs: Cardinal;
    FPointCount: Integer;
    FLastError: string;
    function GetActive: Boolean;
    procedure WriteUtf8Line(const S: string);
  public
    constructor Create;
    destructor Destroy; override;
    function Start(const AFilePath, APortName: string; AOffset1, AOffset2: Double): Boolean;
    procedure Stop;
    function AppendSample(const Rec: TSampleRecord; out RelTimeSec: Double): Boolean;
    property Active: Boolean read GetActive;
    property FilePath: string read FFilePath;
    property PointCount: Integer read FPointCount;
    property LastError: string read FLastError;
  end;

function StatusToStr(AStatus: TSensorStatus): string;
function StatusToRuLabel(AStatus: TSensorStatus): string;
function ParseNanoLine(const ALine: string; out Rec: TSampleRecord): Boolean;
function ParseOffsetText(const S: string; out AValue: Double): Boolean;
function InvariantFormatSettings: TFormatSettings;

implementation

function InvariantFormatSettings: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
  Result.ThousandSeparator := #0;
end;

function StatusToStr(AStatus: TSensorStatus): string;
begin
  case AStatus of
    ssOk: Result := 'OK';
    ssOpen: Result := 'OPEN';
    ssNoComm: Result := 'NO_COMM';
  else
    Result := 'NO_COMM';
  end;
end;

function StatusToRuLabel(AStatus: TSensorStatus): string;
begin
  case AStatus of
    ssOk: Result := 'Норма';
    ssOpen: Result := 'Обрыв термопары';
    ssNoComm: Result := 'Нет связи с модулем';
  else
    Result := 'Ошибка';
  end;
end;

function TryParseStatus(const S: string; out AStatus: TSensorStatus): Boolean;
var
  Norm: string;
begin
  Norm := UpperCase(Trim(S));
  if Norm = 'OK' then
  begin
    AStatus := ssOk;
    Exit(True);
  end;
  if Norm = 'OPEN' then
  begin
    AStatus := ssOpen;
    Exit(True);
  end;
  if Norm = 'NO_COMM' then
  begin
    AStatus := ssNoComm;
    Exit(True);
  end;
  Result := False;
end;

function ParseOffsetText(const S: string; out AValue: Double): Boolean;
var
  Cleaned: string;
  FS: TFormatSettings;
begin
  Cleaned := Trim(StringReplace(StringReplace(S, ' ', '', [rfReplaceAll]), ',', '.', [rfReplaceAll]));
  if Cleaned = '' then
  begin
    AValue := 0.0;
    Exit(True);
  end;
  FS := InvariantFormatSettings;
  Result := TryStrToFloat(Cleaned, AValue, FS);
end;

function ParseNanoLine(const ALine: string; out Rec: TSampleRecord): Boolean;
var
  S: string;
  Parts: TStringList;
  Seq64, Ms64: Int64;
  FS: TFormatSettings;
begin
  Result := False;
  S := Trim(ALine);
  if (S = '') or (S[1] = '#') then
    Exit;

  Parts := TStringList.Create;
  try
    Parts.StrictDelimiter := True;
    Parts.Delimiter := ',';
    Parts.DelimitedText := S;
    if Parts.Count <> 6 then
      Exit;

    if (not TryStrToInt64(Trim(Parts[0]), Seq64)) or (Seq64 < 0) or (Seq64 > High(Cardinal)) then
      Exit;
    if (not TryStrToInt64(Trim(Parts[1]), Ms64)) or (Ms64 < 0) or (Ms64 > High(Cardinal)) then
      Exit;
    if not TryParseStatus(Parts[3], Rec.Status1) then
      Exit;
    if not TryParseStatus(Parts[5], Rec.Status2) then
      Exit;

    FS := InvariantFormatSettings;
    Rec.Seq := Cardinal(Seq64);
    Rec.BoardMs := Cardinal(Ms64);
    Rec.T1RawC := 0.0;
    Rec.T2RawC := 0.0;

    if Rec.Status1 = ssOk then
    begin
      if not TryStrToFloat(Trim(Parts[2]), Rec.T1RawC, FS) then
        Exit;
    end;
    if Rec.Status2 = ssOk then
    begin
      if not TryStrToFloat(Trim(Parts[4]), Rec.T2RawC, FS) then
        Exit;
    end;
    Result := True;
  finally
    Parts.Free;
  end;
end;

constructor TCsvLogger.Create;
begin
  inherited Create;
  FStream := nil;
  FFilePath := '';
  FOffset1 := 0.0;
  FOffset2 := 0.0;
  FHasFirstMs := False;
  FFirstBoardMs := 0;
  FPointCount := 0;
  FLastError := '';
end;

destructor TCsvLogger.Destroy;
begin
  Stop;
  inherited Destroy;
end;

function TCsvLogger.GetActive: Boolean;
begin
  Result := FStream <> nil;
end;

procedure TCsvLogger.WriteUtf8Line(const S: string);
var
  LineBytes: RawByteString;
begin
  LineBytes := UTF8Encode(S) + LineEnding;
  if Length(LineBytes) > 0 then
    FStream.WriteBuffer(LineBytes[1], Length(LineBytes));
end;

function TCsvLogger.Start(const AFilePath, APortName: string; AOffset1, AOffset2: Double): Boolean;
var
  DirPath: string;
  FS: TFormatSettings;
begin
  Stop;
  FLastError := '';
  FFilePath := Trim(AFilePath);
  if FFilePath = '' then
  begin
    FLastError := 'Не указан путь к файлу CSV.';
    Exit(False);
  end;

  DirPath := ExtractFileDir(FFilePath);
  if (DirPath <> '') and (not DirectoryExists(DirPath)) then
  begin
    if not ForceDirectories(DirPath) then
    begin
      FLastError := 'Не удалось создать каталог: ' + DirPath;
      Exit(False);
    end;
  end;

  try
    FStream := TFileStream.Create(FFilePath, fmCreate or fmShareDenyWrite);
  except
    on E: Exception do
    begin
      FLastError := 'Ошибка создания CSV: ' + E.Message;
      FStream := nil;
      Exit(False);
    end;
  end;

  FOffset1 := AOffset1;
  FOffset2 := AOffset2;
  FHasFirstMs := False;
  FFirstBoardMs := 0;
  FPointCount := 0;
  FS := InvariantFormatSettings;

  try
    WriteUtf8Line('# format=nano-max6675-csv-v1');
    WriteUtf8Line('# app=nano-max6675-logger v0.1.0');
    WriteUtf8Line('# started_at=' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
    WriteUtf8Line('# port=' + APortName);
    WriteUtf8Line('# offset_1_c=' + FormatFloat('0.00', FOffset1, FS));
    WriteUtf8Line('# offset_2_c=' + FormatFloat('0.00', FOffset2, FS));
    WriteUtf8Line('time_s,t1_c,status_1,t2_c,status_2');
    FlushFileBuffers(HANDLE(FStream.Handle));
  except
    on E: Exception do
    begin
      FLastError := 'Ошибка записи заголовка CSV: ' + E.Message;
      Stop;
      Exit(False);
    end;
  end;
  Result := True;
end;

procedure TCsvLogger.Stop;
begin
  if FStream <> nil then
  begin
    try
      FlushFileBuffers(HANDLE(FStream.Handle));
    except
      // Ошибка сброса при закрытии не должна мешать освобождению дескриптора.
    end;
    FreeAndNil(FStream);
  end;
  FHasFirstMs := False;
end;

function TCsvLogger.AppendSample(const Rec: TSampleRecord; out RelTimeSec: Double): Boolean;
var
  DeltaMs: Cardinal;
  S1, S2: string;
  FS: TFormatSettings;
begin
  RelTimeSec := 0.0;
  if FStream = nil then
    Exit(False);

  if not FHasFirstMs then
  begin
    FFirstBoardMs := Rec.BoardMs;
    FHasFirstMs := True;
  end;
  // Беззнаковая разность корректно переживает переполнение 32-битного millis().
  DeltaMs := Rec.BoardMs - FFirstBoardMs;
  RelTimeSec := DeltaMs / 1000.0;

  FS := InvariantFormatSettings;
  if Rec.Status1 = ssOk then
    S1 := FormatFloat('0.00', Rec.T1RawC + FOffset1, FS)
  else
    S1 := '';
  if Rec.Status2 = ssOk then
    S2 := FormatFloat('0.00', Rec.T2RawC + FOffset2, FS)
  else
    S2 := '';

  try
    WriteUtf8Line(
      FormatFloat('0.000', RelTimeSec, FS) + ',' +
      S1 + ',' + StatusToStr(Rec.Status1) + ',' +
      S2 + ',' + StatusToStr(Rec.Status2)
    );
    FlushFileBuffers(HANDLE(FStream.Handle));
    Inc(FPointCount);
    Result := True;
  except
    on E: Exception do
    begin
      FLastError := 'Ошибка записи строки CSV: ' + E.Message;
      Stop;
      Result := False;
    end;
  end;
end;

end.
