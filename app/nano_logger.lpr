program nano_logger;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  Interfaces,
  Forms,
  TAChartLazarusPkg,
  serial_port,
  csv_logger,
  main_form;

begin
  RequireDerivedFormResource := False;
  Application.Title := 'Nano MAX6675 Logger';
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
