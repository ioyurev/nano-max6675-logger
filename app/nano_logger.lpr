program nano_logger;

{$mode objfpc}{$H+}

uses
  Interfaces,
  Forms,
  TAChartLazarusPkg,
  main_form;

begin
  RequireDerivedFormResource := False;
  Application.Title := 'Nano MAX6675 Logger';
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
