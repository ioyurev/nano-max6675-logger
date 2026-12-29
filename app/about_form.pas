unit about_form;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls,
  Clipbrd, LCLIntf;

const
  APP_TITLE = 'Nano MAX6675 Logger';
  APP_VERSION = '0.1.0';
  APP_AUTHOR = 'Юрьев Илья Олегович <i.o.yurev@yandex.ru>';
  APP_LICENSE = 'MIT License';
  REPO_GITHUB_URL = 'https://github.com/ioyurev/nano-max6675-logger';
  REPO_GITFLIC_URL = 'https://gitflic.ru/project/i-o-yurev/nano-max6675-logger';

type
  TAboutForm = class(TForm)
  private
    procedure OnOpenGitHubClick(Sender: TObject);
    procedure OnCopyLinksClick(Sender: TObject);
    procedure OnCloseClick(Sender: TObject);
  public
    constructor Create(TheOwner: TComponent); override;
  end;

procedure ShowAboutDialog(AOwner: TComponent);

implementation

constructor TAboutForm.Create(TheOwner: TComponent);
var
  LblTitle, LblBody: TLabel;
  PanelBtns: TPanel;
  BtnOpenGh, BtnCopy, BtnClose: TButton;
begin
  inherited CreateNew(TheOwner);
  Caption := 'О программе ' + APP_TITLE;
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 480;
  ClientHeight := 250;

  LblTitle := TLabel.Create(Self);
  LblTitle.Parent := Self;
  LblTitle.Left := 16;
  LblTitle.Top := 14;
  LblTitle.Caption := APP_TITLE + ' v' + APP_VERSION;
  LblTitle.Font.Size := 13;
  LblTitle.Font.Style := [fsBold];

  LblBody := TLabel.Create(Self);
  LblBody.Parent := Self;
  LblBody.Left := 16;
  LblBody.Top := 46;
  LblBody.Width := ClientWidth - 32;
  LblBody.WordWrap := True;
  LblBody.AutoSize := True;
  LblBody.Caption :=
    'Запись температуры с Arduino Nano и двух модулей MAX6675 ' +
    '(термопары типа K, диапазон 0..+1000 °C, шаг 0.25 °C).' + LineEnding + LineEnding +
    'Автор: ' + APP_AUTHOR + LineEnding +
    'Лицензия: ' + APP_LICENSE + LineEnding +
    'Совместимость: Windows XP x86 (NT 5.1) и новее' + LineEnding + LineEnding +
    'Репозитории проекта:' + LineEnding +
    '  GitHub: ' + REPO_GITHUB_URL + LineEnding +
    '  GitFlic: ' + REPO_GITFLIC_URL;

  PanelBtns := TPanel.Create(Self);
  PanelBtns.Parent := Self;
  PanelBtns.Align := alBottom;
  PanelBtns.Height := 46;
  PanelBtns.BevelOuter := bvNone;

  BtnOpenGh := TButton.Create(PanelBtns);
  BtnOpenGh.Parent := PanelBtns;
  BtnOpenGh.Caption := 'Открыть GitHub';
  BtnOpenGh.Left := 16;
  BtnOpenGh.Top := 9;
  BtnOpenGh.Width := 118;
  BtnOpenGh.Height := 28;
  BtnOpenGh.OnClick := @OnOpenGitHubClick;

  BtnCopy := TButton.Create(PanelBtns);
  BtnCopy.Parent := PanelBtns;
  BtnCopy.Caption := 'Копировать ссылки';
  BtnCopy.Left := 142;
  BtnCopy.Top := 9;
  BtnCopy.Width := 136;
  BtnCopy.Height := 28;
  BtnCopy.OnClick := @OnCopyLinksClick;

  BtnClose := TButton.Create(PanelBtns);
  BtnClose.Parent := PanelBtns;
  BtnClose.Caption := 'Закрыть';
  BtnClose.Left := ClientWidth - 16 - 96;
  BtnClose.Top := 9;
  BtnClose.Width := 96;
  BtnClose.Height := 28;
  BtnClose.Default := True;
  BtnClose.Cancel := True;
  BtnClose.OnClick := @OnCloseClick;
end;

procedure TAboutForm.OnOpenGitHubClick(Sender: TObject);
begin
  OpenURL(REPO_GITHUB_URL);
end;

procedure TAboutForm.OnCopyLinksClick(Sender: TObject);
begin
  Clipboard.AsText :=
    APP_TITLE + ' v' + APP_VERSION + LineEnding +
    'GitHub: ' + REPO_GITHUB_URL + LineEnding +
    'GitFlic: ' + REPO_GITFLIC_URL;
end;

procedure TAboutForm.OnCloseClick(Sender: TObject);
begin
  ModalResult := mrClose;
end;

procedure ShowAboutDialog(AOwner: TComponent);
var
  Dlg: TAboutForm;
begin
  Dlg := TAboutForm.Create(AOwner);
  try
    Dlg.ShowModal;
  finally
    Dlg.Free;
  end;
end;

end.
