#ifndef BuildDir
  #define BuildDir "..\..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{B9F2E4D1-7A63-4C8B-9F2E-5A18D3C7E901}}
AppName=نشر اسب
AppVersion=1.0
AppPublisher=نشر اسب (asbpub.org)
AppPublisherURL=https://www.asbpub.org/
AppSupportURL=https://www.asbpub.org/
AppUpdatesURL=https://www.asbpub.org/
DefaultDirName={autopf}\AsbPub
DefaultGroupName=نشر اسب
DisableWelcomePage=no
DisableProgramGroupPage=yes
AllowNoIcons=yes
OutputDir=..\..\dist
OutputBaseFilename=AsbPub-Setup-1.0
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\asbpub_app.exe
UninstallDisplayName=نشر اسب
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
WizardImageFile=wizard_banner.bmp
WizardSmallImageFile=wizard_small.bmp
WizardImageStretch=yes
WizardResizable=no
PrivilegesRequired=lowest
CloseApplications=yes
RestartApplications=no
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "persian"; MessagesFile: "compiler:Default.isl,Persian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\نشر اسب"; Filename: "{app}\asbpub_app.exe"; IconFilename: "{app}\asbpub_app.exe"
Name: "{autodesktop}\نشر اسب"; Filename: "{app}\asbpub_app.exe"; IconFilename: "{app}\asbpub_app.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Classes\asbpub"; ValueType: string; ValueData: "URL:AsbPub Protocol"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\asbpub"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\asbpub\DefaultIcon"; ValueType: string; ValueData: "{app}\asbpub_app.exe,1"
Root: HKCU; Subkey: "Software\Classes\asbpub\shell\open\command"; ValueType: string; ValueData: """{app}\asbpub_app.exe"" ""%1"""

[Run]
Filename: "{app}\asbpub_app.exe"; Description: "{cm:LaunchProgram,نشر اسب}"; Flags: nowait postinstall skipifsilent

[Code]
const
  // Win32 TColor uses BGR order
  AsbParchmentColor = $00F4F9FB; // #FBF9F4
  AsbOchreColor     = $000082B8; // #B88200
  AsbInkColor       = $0015191C; // #1C1915

procedure AsbSiteLinkClick(Sender: TObject);
var
  ErrCode: Integer;
begin
  ShellExec('open', 'https://www.asbpub.org/', '', '', SW_SHOWNORMAL, ewNoWait, ErrCode);
end;

procedure InitializeWizard();
var
  SiteLink: TNewStaticText;
begin
  WizardForm.Color := AsbParchmentColor;
  WizardForm.WelcomePage.Color := AsbParchmentColor;
  WizardForm.FinishedPage.Color := AsbParchmentColor;
  WizardForm.InnerPage.Color := AsbParchmentColor;
  WizardForm.MainPanel.Color := AsbParchmentColor;

  WizardForm.WelcomeLabel1.Font.Color := AsbOchreColor;
  WizardForm.FinishedHeadingLabel.Font.Color := AsbOchreColor;
  WizardForm.WelcomeLabel2.Font.Color := AsbInkColor;
  WizardForm.FinishedLabel.Font.Color := AsbInkColor;
  WizardForm.PageNameLabel.Font.Color := AsbInkColor;

  SiteLink := TNewStaticText.Create(WizardForm);
  SiteLink.Parent := WizardForm;
  SiteLink.Caption := ExpandConstant('{cm:SiteLinkText}');
  SiteLink.Font.Color := AsbOchreColor;
  SiteLink.Font.Style := [fsUnderline];
  SiteLink.Cursor := crHand;
  SiteLink.OnClick := @AsbSiteLinkClick;
  SiteLink.AutoSize := True;
  SiteLink.Left := ScaleX(20);
  SiteLink.Top := WizardForm.CancelButton.Top + (WizardForm.CancelButton.Height - SiteLink.Height) div 2;
end;

procedure RemoveDirIfPresent(const Path: String);
begin
  if DirExists(Path) then
    DelTree(Path, True, True, True);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if (CurUninstallStep = usPostUninstall) and (not UninstallSilent) then
  begin
    if MsgBox(ExpandConstant('{cm:UninstallDeleteDataConfirm}'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
    begin
      RemoveDirIfPresent(ExpandConstant('{userappdata}\Asb Publishing\AsbPub'));
      RemoveDirIfPresent(ExpandConstant('{userappdata}\Asb Publishing\asbpub_app'));
      RemoveDirIfPresent(ExpandConstant('{localappdata}\Asb Publishing\AsbPub'));
      RemoveDirIfPresent(ExpandConstant('{localappdata}\Asb Publishing\asbpub_app'));
      RemoveDir(ExpandConstant('{userappdata}\Asb Publishing'));
      RemoveDir(ExpandConstant('{localappdata}\Asb Publishing'));
    end;
  end;
end;
