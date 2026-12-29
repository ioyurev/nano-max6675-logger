unit serial_port;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Windows, Registry;

type
  TWinSerialPort = class
  private
    FHandle: THandle;
    FPortName: string;
    FLineBuf: AnsiString;
    FLastError: string;
    function GetIsOpen: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function Open(const APortName: string; ABaudRate: DWORD = 115200): Boolean;
    procedure Close;
    procedure ReadLines(ALines: TStrings);
    property IsOpen: Boolean read GetIsOpen;
    property PortName: string read FPortName;
    property LastError: string read FLastError;
  end;

procedure ListSerialPorts(APorts: TStrings);

implementation

const
  MAX_LINE_BUFFER = 4096;
  READ_CHUNK_SIZE = 512;

procedure ListSerialPorts(APorts: TStrings);
var
  Reg: TRegistry;
  Names: TStringList;
  I: Integer;
  PortVal: string;
begin
  APorts.Clear;
  Reg := TRegistry.Create(KEY_READ);
  Names := TStringList.Create;
  try
    Reg.RootKey := HKEY_LOCAL_MACHINE;
    if Reg.OpenKeyReadOnly('\HARDWARE\DEVICEMAP\SERIALCOMM') then
    begin
      Reg.GetValueNames(Names);
      for I := 0 to Names.Count - 1 do
      begin
        PortVal := Trim(Reg.ReadString(Names[I]));
        if (PortVal <> '') and (APorts.IndexOf(PortVal) < 0) then
          APorts.Add(PortVal);
      end;
      Reg.CloseKey;
    end;
  finally
    Names.Free;
    Reg.Free;
  end;
  if APorts is TStringList then
    TStringList(APorts).Sort;
end;

constructor TWinSerialPort.Create;
begin
  inherited Create;
  FHandle := INVALID_HANDLE_VALUE;
  FPortName := '';
  FLineBuf := '';
  FLastError := '';
end;

destructor TWinSerialPort.Destroy;
begin
  Close;
  inherited Destroy;
end;

function TWinSerialPort.GetIsOpen: Boolean;
begin
  Result := FHandle <> INVALID_HANDLE_VALUE;
end;

function TWinSerialPort.Open(const APortName: string; ABaudRate: DWORD): Boolean;
var
  DevicePath: string;
  Dcb: TDCB;
  Timeouts: TCommTimeouts;
  ErrCode: DWORD;
begin
  Close;
  FLastError := '';
  FPortName := Trim(APortName);
  if FPortName = '' then
  begin
    FLastError := 'Не указан COM-порт.';
    Exit(False);
  end;

  DevicePath := '\\.\' + FPortName;
  FHandle := CreateFileA(
    PChar(DevicePath),
    GENERIC_READ or GENERIC_WRITE,
    0,
    nil,
    OPEN_EXISTING,
    FILE_ATTRIBUTE_NORMAL,
    0
  );
  if FHandle = INVALID_HANDLE_VALUE then
  begin
    ErrCode := GetLastError;
    FLastError := Format('Не удалось открыть %s (код Win32 %d).', [FPortName, ErrCode]);
    Exit(False);
  end;

  FillChar(Dcb, SizeOf(Dcb), 0);
  Dcb.DCBlength := SizeOf(Dcb);
  if not GetCommState(FHandle, Dcb) then
  begin
    ErrCode := GetLastError;
    Close;
    FLastError := Format('Ошибка GetCommState (код Win32 %d).', [ErrCode]);
    Exit(False);
  end;

  Dcb.BaudRate := ABaudRate;
  Dcb.ByteSize := 8;
  Dcb.Parity := NOPARITY;
  Dcb.StopBits := ONESTOPBIT;
  // fBinary=1, fDtrControl=DTR_CONTROL_ENABLE (bit 4), fRtsControl=RTS_CONTROL_ENABLE (bit 12).
  Dcb.Flags := $00000001 or (1 shl 4) or (1 shl 12);

  if not SetCommState(FHandle, Dcb) then
  begin
    ErrCode := GetLastError;
    Close;
    FLastError := Format('Ошибка SetCommState (код Win32 %d).', [ErrCode]);
    Exit(False);
  end;

  // Неблокирующее чтение для безопасного опроса из таймера GUI.
  Timeouts.ReadIntervalTimeout := DWORD($FFFFFFFF);
  Timeouts.ReadTotalTimeoutMultiplier := 0;
  Timeouts.ReadTotalTimeoutConstant := 0;
  Timeouts.WriteTotalTimeoutMultiplier := 0;
  Timeouts.WriteTotalTimeoutConstant := 200;
  if not SetCommTimeouts(FHandle, Timeouts) then
  begin
    ErrCode := GetLastError;
    Close;
    FLastError := Format('Ошибка SetCommTimeouts (код Win32 %d).', [ErrCode]);
    Exit(False);
  end;

  PurgeComm(FHandle, PURGE_RXCLEAR or PURGE_TXCLEAR);
  FLineBuf := '';
  Result := True;
end;

procedure TWinSerialPort.Close;
begin
  if FHandle <> INVALID_HANDLE_VALUE then
  begin
    CloseHandle(FHandle);
    FHandle := INVALID_HANDLE_VALUE;
  end;
  FLineBuf := '';
end;

procedure TWinSerialPort.ReadLines(ALines: TStrings);
var
  Buf: array[0..READ_CHUNK_SIZE - 1] of AnsiChar;
  BytesRead: DWORD;
  Chunk: AnsiString;
  LfPos: SizeInt;
  OneLine: AnsiString;
begin
  ALines.Clear;
  if FHandle = INVALID_HANDLE_VALUE then
    Exit;

  repeat
    BytesRead := 0;
    if not ReadFile(FHandle, Buf[0], SizeOf(Buf), BytesRead, nil) then
    begin
      FLastError := Format('Ошибка чтения порта %s (код Win32 %d).', [FPortName, GetLastError]);
      Close;
      Exit;
    end;
    if BytesRead > 0 then
    begin
      SetString(Chunk, PAnsiChar(@Buf[0]), BytesRead);
      FLineBuf := FLineBuf + Chunk;
      if Length(FLineBuf) > MAX_LINE_BUFFER then
        FLineBuf := '';
    end;
  until BytesRead < SizeOf(Buf);

  LfPos := Pos(#10, FLineBuf);
  while LfPos > 0 do
  begin
    OneLine := Copy(FLineBuf, 1, LfPos - 1);
    Delete(FLineBuf, 1, LfPos);
    while (Length(OneLine) > 0) and (OneLine[Length(OneLine)] = #13) do
      SetLength(OneLine, Length(OneLine) - 1);
    if Length(OneLine) > 0 then
      ALines.Add(string(OneLine));
    LfPos := Pos(#10, FLineBuf);
  end;
end;

end.
