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
Source: "..\..\assets\fonts\Arad-Regular.ttf"; Flags: dontcopy
Source: "..\..\assets\fonts\Arad-Medium.ttf"; Flags: dontcopy
Source: "..\..\assets\fonts\Arad-SemiBold.ttf"; Flags: dontcopy
Source: "..\..\assets\fonts\Arad-Bold.ttf"; Flags: dontcopy
Source: "social_telegram.bmp"; Flags: dontcopy
Source: "social_x.bmp"; Flags: dontcopy
Source: "social_instagram.bmp"; Flags: dontcopy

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
  FR_PRIVATE = $10;
  // Official AsbPub Brand Colors (Win32 BGR hex)
  AsbBrandCream = $00E3EFF3; // #F3EFE3 (--bg-body)
  AsbBrandOchre = $00009AD4; // #D49A00 (--accent-ochre)
  AsbBrandInk   = $001A1A1A; // #1A1A1A (--charcoal-main)

function AddFontResourceEx(lpszFilename: string; fl: DWORD; pdv: Integer): Integer;
  external 'AddFontResourceExW@gdi32.dll stdcall';
function RemoveFontResourceEx(lpszFilename: string; fl: DWORD; pdv: Integer): BOOL;
  external 'RemoveFontResourceExW@gdi32.dll stdcall';

var
  AradFontsLoaded: Boolean;
  SiteLink: TNewStaticText;
  TgIcon, XIcon, IgIcon: TBitmapImage;

procedure OpenUrl(const Url: String);
var
  ErrCode: Integer;
begin
  ShellExec('open', Url, '', '', SW_SHOWNORMAL, ewNoWait, ErrCode);
end;

procedure AsbSiteLinkClick(Sender: TObject);
begin
  OpenUrl('https://www.asbpub.org/');
end;

procedure AsbTelegramClick(Sender: TObject);
begin
  OpenUrl('https://t.me/asb_pub');
end;

procedure AsbXClick(Sender: TObject);
begin
  OpenUrl('https://x.com/AsbPub');
end;

procedure AsbInstagramClick(Sender: TObject);
begin
  OpenUrl('https://www.instagram.com/asb.pub');
end;

function InitializeSetup(): Boolean;
var
  FontDir: String;
begin
  AradFontsLoaded := False;
  try
    ExtractTemporaryFile('Arad-Regular.ttf');
    ExtractTemporaryFile('Arad-Medium.ttf');
    ExtractTemporaryFile('Arad-SemiBold.ttf');
    ExtractTemporaryFile('Arad-Bold.ttf');
    FontDir := ExpandConstant('{tmp}\');
    AddFontResourceEx(FontDir + 'Arad-Regular.ttf', FR_PRIVATE, 0);
    AddFontResourceEx(FontDir + 'Arad-Medium.ttf', FR_PRIVATE, 0);
    AddFontResourceEx(FontDir + 'Arad-SemiBold.ttf', FR_PRIVATE, 0);
    AddFontResourceEx(FontDir + 'Arad-Bold.ttf', FR_PRIVATE, 0);
    AradFontsLoaded := True;
  except
  end;
  Result := True;
end;

procedure DeinitializeSetup();
var
  FontDir: String;
begin
  if AradFontsLoaded then
  begin
    FontDir := ExpandConstant('{tmp}\');
    RemoveFontResourceEx(FontDir + 'Arad-Regular.ttf', FR_PRIVATE, 0);
    RemoveFontResourceEx(FontDir + 'Arad-Medium.ttf', FR_PRIVATE, 0);
    RemoveFontResourceEx(FontDir + 'Arad-SemiBold.ttf', FR_PRIVATE, 0);
    RemoveFontResourceEx(FontDir + 'Arad-Bold.ttf', FR_PRIVATE, 0);
  end;
end;

function CreateSocialIcon(const FileName: String; const HintText: String; ClickHandler: TNotifyEvent): TBitmapImage;
var
  Img: TBitmapImage;
begin
  ExtractTemporaryFile(FileName);
  Img := TBitmapImage.Create(WizardForm);
  Img.Parent := WizardForm;
  Img.Width := ScaleX(26);
  Img.Height := ScaleY(26);
  Img.AutoSize := False;
  Img.Stretch := True;
  Img.Cursor := crHand;
  Img.Hint := HintText;
  Img.ShowHint := True;
  Img.Bitmap.LoadFromFile(ExpandConstant('{tmp}\') + FileName);
  Img.OnClick := ClickHandler;
  Result := Img;
end;

procedure LayoutBottomBar();
var
  BtnTop, BtnMid, CurLeft, IconSize, Gap: Integer;
begin
  BtnTop := WizardForm.CancelButton.Top;
  BtnMid := BtnTop + (WizardForm.CancelButton.Height div 2);

  // Empirical Inno Setup RightToLeft=yes coordinate rule:
  // small Left renders on PHYSICAL RIGHT, large Left renders on PHYSICAL LEFT.
  WizardForm.NextButton.Left := ScaleX(16);
  WizardForm.NextButton.Top := BtnTop;
  if WizardForm.BackButton.Visible then
  begin
    WizardForm.BackButton.Left := WizardForm.NextButton.Left + WizardForm.NextButton.Width + ScaleX(8);
    WizardForm.BackButton.Top := BtnTop;
    WizardForm.CancelButton.Left := WizardForm.BackButton.Left + WizardForm.BackButton.Width + ScaleX(12);
  end
  else
  begin
    WizardForm.CancelButton.Left := WizardForm.NextButton.Left + WizardForm.NextButton.Width + ScaleX(12);
  end;
  WizardForm.CancelButton.Top := BtnTop;

  // Social icons + domain link anchored on PHYSICAL LEFT
  IconSize := ScaleX(26);
  Gap := ScaleX(6);
  CurLeft := WizardForm.ClientWidth - ScaleX(16) - IconSize;

  if IgIcon <> nil then
  begin
    IgIcon.Left := CurLeft;
    IgIcon.Top := BtnMid - (IgIcon.Height div 2);
    CurLeft := CurLeft - IconSize - Gap;
  end;
  if XIcon <> nil then
  begin
    XIcon.Left := CurLeft;
    XIcon.Top := BtnMid - (XIcon.Height div 2);
    CurLeft := CurLeft - IconSize - Gap;
  end;
  if TgIcon <> nil then
  begin
    TgIcon.Left := CurLeft;
    TgIcon.Top := BtnMid - (TgIcon.Height div 2);
    CurLeft := CurLeft - ScaleX(14);
  end;
  if SiteLink <> nil then
  begin
    SiteLink.Left := CurLeft - SiteLink.Width;
    SiteLink.Top := BtnMid - (SiteLink.Height div 2);
  end;
end;

procedure InitializeWizard();
begin
  if AradFontsLoaded then
  begin
    WizardForm.Font.Name := 'Arad';
    WizardForm.WelcomeLabel1.Font.Name := 'Arad';
    WizardForm.WelcomeLabel2.Font.Name := 'Arad';
    WizardForm.FinishedHeadingLabel.Font.Name := 'Arad';
    WizardForm.FinishedLabel.Font.Name := 'Arad';
    WizardForm.PageNameLabel.Font.Name := 'Arad';
    WizardForm.PageDescriptionLabel.Font.Name := 'Arad';
    WizardForm.NextButton.Font.Name := 'Arad';
    WizardForm.BackButton.Font.Name := 'Arad';
    WizardForm.CancelButton.Font.Name := 'Arad';
  end;

  WizardForm.Color := AsbBrandCream;
  WizardForm.WelcomePage.Color := AsbBrandCream;
  WizardForm.FinishedPage.Color := AsbBrandCream;
  WizardForm.InnerPage.Color := AsbBrandCream;
  WizardForm.MainPanel.Color := AsbBrandCream;

  WizardForm.WelcomeLabel1.Font.Color := AsbBrandOchre;
  WizardForm.FinishedHeadingLabel.Font.Color := AsbBrandOchre;
  WizardForm.WelcomeLabel2.Font.Color := AsbBrandInk;
  WizardForm.FinishedLabel.Font.Color := AsbBrandInk;
  WizardForm.PageNameLabel.Font.Color := AsbBrandInk;

  SiteLink := TNewStaticText.Create(WizardForm);
  SiteLink.Parent := WizardForm;
  SiteLink.Caption := ExpandConstant('{cm:SiteLinkText}');
  if AradFontsLoaded then
    SiteLink.Font.Name := 'Arad';
  SiteLink.Font.Color := AsbBrandOchre;
  SiteLink.Font.Style := [fsUnderline];
  SiteLink.Cursor := crHand;
  SiteLink.OnClick := @AsbSiteLinkClick;
  SiteLink.AutoSize := True;

  TgIcon := CreateSocialIcon('social_telegram.bmp', 'تلگرام نشر اسب', @AsbTelegramClick);
  XIcon  := CreateSocialIcon('social_x.bmp', 'ایکس نشر اسب', @AsbXClick);
  IgIcon := CreateSocialIcon('social_instagram.bmp', 'اینستاگرام نشر اسب', @AsbInstagramClick);

  LayoutBottomBar();
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  LayoutBottomBar();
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
