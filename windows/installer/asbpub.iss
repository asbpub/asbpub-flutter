#ifndef BuildDir
  #define BuildDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef AppVer
  #define AppVer "0.2.13"
#endif
#ifndef AppCode
  #define AppCode "0"
#endif

[Setup]
AppId={{B9F2E4D1-7A63-4C8B-9F2E-5A18D3C7E901}}
AppName=نشر اسب
AppVersion={#AppVer}
VersionInfoVersion={#AppVer}.{#AppCode}
VersionInfoTextVersion={#AppVer}
VersionInfoProductName=نشر اسب
VersionInfoProductVersion={#AppVer}
VersionInfoDescription=نصب‌کننده‌ی نشر اسب (نسخه‌ی {#AppVer})
VersionInfoCompany=نشر اسب (asbpub.org)
VersionInfoCopyright=نشر اسب
AppPublisher=نشر اسب (asbpub.org)
AppPublisherURL=https://www.asbpub.org/
AppSupportURL=https://www.asbpub.org/
AppUpdatesURL=https://www.asbpub.org/
DefaultDirName={autopf}\AsbPub
DefaultGroupName=نشر اسب
DisableWelcomePage=no
DisableProgramGroupPage=yes
AllowNoIcons=yes
ChangesAssociations=yes
WizardSizePercent=122,104
OutputDir=..\..\dist
OutputBaseFilename=AsbPub-Setup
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
CloseApplications=force
RestartApplications=no
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "persian"; MessagesFile: "compiler:Default.isl,Persian.isl"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion overwritereadonly recursesubdirs createallsubdirs
Source: "..\..\assets\fonts\Arad-Regular.ttf"; Flags: dontcopy
Source: "..\..\assets\fonts\Arad-Medium.ttf"; Flags: dontcopy
Source: "..\..\assets\fonts\Arad-SemiBold.ttf"; Flags: dontcopy
Source: "..\..\assets\fonts\Arad-Bold.ttf"; Flags: dontcopy
Source: "social_website.bmp"; Flags: dontcopy
Source: "social_telegram.bmp"; Flags: dontcopy
Source: "social_instagram.bmp"; Flags: dontcopy
Source: "social_x.bmp"; Flags: dontcopy

[Icons]
Name: "{autoprograms}\نشر اسب"; Filename: "{app}\asbpub_app.exe"; IconFilename: "{app}\asbpub_app.exe"
Name: "{autodesktop}\نشر اسب"; Filename: "{app}\asbpub_app.exe"; IconFilename: "{app}\asbpub_app.exe"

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
  AsbBrandSep   = $00768288; // #888276 (email footer separator)

function AddFontResourceEx(lpszFilename: string; fl: DWORD; pdv: Integer): Integer;
  external 'AddFontResourceExW@gdi32.dll stdcall';
function RemoveFontResourceEx(lpszFilename: string; fl: DWORD; pdv: Integer): BOOL;
  external 'RemoveFontResourceExW@gdi32.dll stdcall';

var
  AradFontsLoaded: Boolean;
  AsbElevating: Boolean;
  WebIcon, TgIcon, IgIcon, XIcon: TBitmapImage;
  WebLabel, TgLabel, IgLabel, XLabel: TNewStaticText;
  Sep1, Sep2, Sep3: TNewStaticText;

procedure OpenUrl(const Url: String);
var
  ErrCode: Integer;
begin
  ShellExec('open', Url, '', '', SW_SHOWNORMAL, ewNoWait, ErrCode);
end;

procedure AsbWebsiteClick(Sender: TObject);
begin
  OpenUrl('https://www.asbpub.org/');
end;

procedure AsbTelegramClick(Sender: TObject);
begin
  OpenUrl('https://t.me/asb_pub');
end;

procedure AsbInstagramClick(Sender: TObject);
begin
  OpenUrl('https://www.instagram.com/asb.pub');
end;

procedure AsbXClick(Sender: TObject);
begin
  OpenUrl('https://x.com/AsbPub');
end;

function InitializeSetup(): Boolean;
var
  FontDir: String;
begin
  AradFontsLoaded := False;
  AsbElevating := False;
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
  Img.Width := ScaleX(22);
  Img.Height := ScaleY(22);
  Img.AutoSize := False;
  Img.Stretch := True;
  Img.Cursor := crHand;
  Img.Hint := HintText;
  Img.ShowHint := True;
  Img.Bitmap.LoadFromFile(ExpandConstant('{tmp}\') + FileName);
  Img.OnClick := ClickHandler;
  Result := Img;
end;

function CreateSocialLabel(const CaptionText: String; const HintText: String; ClickHandler: TNotifyEvent): TNewStaticText;
var
  Lbl: TNewStaticText;
begin
  Lbl := TNewStaticText.Create(WizardForm);
  Lbl.Parent := WizardForm;
  Lbl.Caption := CaptionText;
  if AradFontsLoaded then
    Lbl.Font.Name := 'Arad';
  Lbl.Font.Size := 8;
  Lbl.Font.Style := [fsBold];
  Lbl.Font.Color := AsbBrandInk;
  Lbl.Cursor := crHand;
  Lbl.Hint := HintText;
  Lbl.ShowHint := True;
  Lbl.OnClick := ClickHandler;
  Lbl.AutoSize := True;
  Result := Lbl;
end;

function CreateFooterSep(): TNewStaticText;
var
  Sep: TNewStaticText;
begin
  Sep := TNewStaticText.Create(WizardForm);
  Sep.Parent := WizardForm;
  Sep.Caption := '|';
  if AradFontsLoaded then
    Sep.Font.Name := 'Arad';
  Sep.Font.Size := 8;
  Sep.Font.Color := AsbBrandSep;
  Sep.AutoSize := True;
  Result := Sep;
end;

procedure PlaceFooterItem(var CurX: Integer; BtnMid: Integer; Lbl: TNewStaticText; Img: TBitmapImage);
begin
  if Lbl <> nil then
  begin
    Lbl.Left := CurX;
    Lbl.Top := BtnMid - (Lbl.Height div 2);
    CurX := CurX + Lbl.Width + ScaleX(4);
  end;
  if Img <> nil then
  begin
    Img.Left := CurX;
    Img.Top := BtnMid - (Img.Height div 2);
    CurX := CurX + Img.Width;
  end;
end;

procedure PlaceFooterSep(var CurX: Integer; BtnMid: Integer; Sep: TNewStaticText);
begin
  if Sep <> nil then
  begin
    CurX := CurX + ScaleX(6);
    Sep.Left := CurX;
    Sep.Top := BtnMid - (Sep.Height div 2);
    CurX := CurX + Sep.Width + ScaleX(6);
  end;
end;

procedure LayoutBottomBar();
var
  BtnTop, BtnMid, CurX: Integer;
begin
  BtnTop := WizardForm.CancelButton.Top;
  BtnMid := BtnTop + (WizardForm.CancelButton.Height div 2);

  // Verified empirically on Windows: Left=16 is PHYSICAL LEFT, ClientWidth-16 is PHYSICAL RIGHT.
  // Anchor wizard buttons on PHYSICAL RIGHT: [Cancel] [Back] [Next]
  WizardForm.NextButton.Left := WizardForm.ClientWidth - ScaleX(16) - WizardForm.NextButton.Width;
  WizardForm.NextButton.Top := BtnTop;
  if WizardForm.BackButton.Visible then
  begin
    WizardForm.BackButton.Left := WizardForm.NextButton.Left - ScaleX(8) - WizardForm.BackButton.Width;
    WizardForm.BackButton.Top := BtnTop;
    WizardForm.CancelButton.Left := WizardForm.BackButton.Left - ScaleX(12) - WizardForm.CancelButton.Width;
  end
  else
  begin
    WizardForm.CancelButton.Left := WizardForm.NextButton.Left - ScaleX(12) - WizardForm.CancelButton.Width;
  end;
  WizardForm.CancelButton.Top := BtnTop;

  // Email-footer style clickable links on PHYSICAL LEFT (RTL reading order: وبگاه | تلگرام | اینستاگرام | ایکس)
  CurX := ScaleX(16);
  PlaceFooterItem(CurX, BtnMid, XLabel, XIcon);
  PlaceFooterSep(CurX, BtnMid, Sep1);
  PlaceFooterItem(CurX, BtnMid, IgLabel, IgIcon);
  PlaceFooterSep(CurX, BtnMid, Sep2);
  PlaceFooterItem(CurX, BtnMid, TgLabel, TgIcon);
  PlaceFooterSep(CurX, BtnMid, Sep3);
  PlaceFooterItem(CurX, BtnMid, WebLabel, WebIcon);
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
  WizardForm.WelcomeLabel2.Caption :=
    'این برنامه «نشر اسب» (نسخه‌ی {#AppVer}) را روی رایانه‌ی شما نصب می‌کند.' + #13#10#13#10 +
    'برای تجربه‌ای بهتر، پیش از ادامه سایر پنجره‌های باز برنامه را ببندید.';

  WebIcon  := CreateSocialIcon('social_website.bmp',   'وبگاه نشر اسب (asbpub.org)', @AsbWebsiteClick);
  WebLabel := CreateSocialLabel('وبگاه',               'وبگاه نشر اسب (asbpub.org)', @AsbWebsiteClick);
  Sep3     := CreateFooterSep();
  TgIcon   := CreateSocialIcon('social_telegram.bmp',  'تلگرام نشر اسب',             @AsbTelegramClick);
  TgLabel  := CreateSocialLabel('تلگرام',              'تلگرام نشر اسب',             @AsbTelegramClick);
  Sep2     := CreateFooterSep();
  IgIcon   := CreateSocialIcon('social_instagram.bmp', 'اینستاگرام نشر اسب',         @AsbInstagramClick);
  IgLabel  := CreateSocialLabel('اینستاگرام',          'اینستاگرام نشر اسب',         @AsbInstagramClick);
  Sep1     := CreateFooterSep();
  XIcon    := CreateSocialIcon('social_x.bmp',         'ایکس نشر اسب',               @AsbXClick);
  XLabel   := CreateSocialLabel('ایکس',                'ایکس نشر اسب',               @AsbXClick);

  LayoutBottomBar();
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  LayoutBottomBar();
end;

function AskPersianYesNo(const TitleText, BodyText: String): Boolean;
var
  Form: TSetupForm;
  MsgLabel: TNewStaticText;
  YesBtn, NoBtn: TNewButton;
begin
#if Ver >= EncodeVer(6,6,0)
  Form := CreateCustomForm(390, 164, False, False);
#else
  Form := CreateCustomForm();
  Form.ClientWidth := ScaleX(390);
  Form.ClientHeight := ScaleY(164);
#endif
  try
    Form.Caption := TitleText;
    Form.Color := AsbBrandCream;
    Form.BorderStyle := bsDialog;
    Form.Position := poScreenCenter;
    if AradFontsLoaded then
      Form.Font.Name := 'Arad';

    MsgLabel := TNewStaticText.Create(Form);
    MsgLabel.Parent := Form;
    MsgLabel.Caption := BodyText;
    MsgLabel.Left := ScaleX(20);
    MsgLabel.Top := ScaleY(20);
    MsgLabel.Width := Form.ClientWidth - ScaleX(40);
    MsgLabel.Height := ScaleY(84);
    MsgLabel.AutoSize := False;
    MsgLabel.WordWrap := True;
    MsgLabel.Font.Color := AsbBrandInk;
    if AradFontsLoaded then
      MsgLabel.Font.Name := 'Arad';
    MsgLabel.Font.Size := 9;

    NoBtn := TNewButton.Create(Form);
    NoBtn.Parent := Form;
    NoBtn.Caption := 'خیر';
    NoBtn.ModalResult := mrNo;
    NoBtn.Default := True;
    NoBtn.Cancel := True;
    NoBtn.Width := ScaleX(92);
    NoBtn.Height := ScaleY(32);
    NoBtn.Left := ScaleX(20);
    NoBtn.Top := Form.ClientHeight - ScaleY(48);
    if AradFontsLoaded then
      NoBtn.Font.Name := 'Arad';

    YesBtn := TNewButton.Create(Form);
    YesBtn.Parent := Form;
    YesBtn.Caption := 'بله';
    YesBtn.ModalResult := mrYes;
    YesBtn.Width := ScaleX(92);
    YesBtn.Height := ScaleY(32);
    YesBtn.Left := NoBtn.Left + NoBtn.Width + ScaleX(10);
    YesBtn.Top := NoBtn.Top;
    if AradFontsLoaded then
      YesBtn.Font.Name := 'Arad';

    Result := (Form.ShowModal() = mrYes);
  finally
    Form.Free();
  end;
end;

function HasCmdSwitch(const SwitchName: String): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
  begin
    if CompareText(ParamStr(I), SwitchName) = 0 then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

function NearestExistingDir(const DirPath: String): String;
var
  Cur, Parent: String;
begin
  Cur := RemoveBackslashUnlessRoot(DirPath);
  while (Cur <> '') and (not DirExists(Cur)) do
  begin
    Parent := RemoveBackslashUnlessRoot(ExtractFileDir(Cur));
    if (Parent = '') or (CompareText(Parent, Cur) = 0) then
      Break;
    Cur := Parent;
  end;
  Result := Cur;
end;

function CanWriteToDir(const DirPath: String): Boolean;
var
  CheckDir, ProbeFile: String;
begin
  Result := False;
  CheckDir := NearestExistingDir(DirPath);
  if (CheckDir = '') or (not DirExists(CheckDir)) then
    Exit;
  ProbeFile := AddBackslash(CheckDir) + '.asbpub_write_probe.tmp';
  if SaveStringToFile(ProbeFile, 'ok', False) then
  begin
    DeleteFile(ProbeFile);
    Result := True;
  end;
end;

function CanReplaceExistingFile(const FilePath: String): Boolean;
var
  TmpPath: String;
begin
  if not FileExists(FilePath) then
  begin
    Result := True;
    Exit;
  end;
  TmpPath := FilePath + '.asb_lockcheck';
  if FileExists(TmpPath) then
    DeleteFile(TmpPath);
  if RenameFile(FilePath, TmpPath) then
  begin
    RenameFile(TmpPath, FilePath);
    Result := True;
  end
  else
    Result := False;
end;

function CanWriteInstallTarget(const TargetDir: String): Boolean;
var
  Base: String;
begin
  if not CanWriteToDir(TargetDir) then
  begin
    Result := False;
    Exit;
  end;
  Base := AddBackslash(TargetDir);
  if not CanReplaceExistingFile(Base + 'app_links_plugin.dll') then
  begin
    Result := False;
    Exit;
  end;
  if not CanReplaceExistingFile(Base + 'asbpub_app.exe') then
  begin
    Result := False;
    Exit;
  end;
  Result := True;
end;

procedure StopRunningAsbPub(const TargetDir: String);
var
  ResultCode, Attempt: Integer;
  Base: String;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /T /IM asbpub_app.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Base := AddBackslash(TargetDir);
  for Attempt := 1 to 15 do
  begin
    if CanReplaceExistingFile(Base + 'app_links_plugin.dll') and
       CanReplaceExistingFile(Base + 'asbpub_app.exe') then
      Exit;
    Sleep(200);
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  TargetDir, ElevateParams: String;
  ErrCode: Integer;
begin
  Result := True;
  if CurPageID = wpReady then
  begin
    TargetDir := RemoveBackslashUnlessRoot(WizardDirValue);
    StopRunningAsbPub(TargetDir);
    if not CanWriteInstallTarget(TargetDir) then
    begin
      if (not IsAdmin) and (not HasCmdSwitch('/ASB_ELEVATED')) then
      begin
        ElevateParams := '/DIR="' + TargetDir + '" /ASB_ELEVATED';
        if ShellExec('runas', ExpandConstant('{srcexe}'), ElevateParams, '', SW_SHOWNORMAL, ewNoWait, ErrCode) then
        begin
          AsbElevating := True;
          WizardForm.Close;
          Result := False;
          Exit;
        end;
      end;
      MsgBox(
        'امکان نوشتن در پوشه‌ی نصب وجود ندارد. لطفاً نصب‌کننده را با دسترسی مدیر اجرا کنید یا پوشه‌ی دیگری انتخاب کنید.',
        mbError,
        MB_OK
      );
      Result := False;
    end;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  TargetDir: String;
begin
  TargetDir := RemoveBackslashUnlessRoot(ExpandConstant('{app}'));
  StopRunningAsbPub(TargetDir);
  if not CanWriteInstallTarget(TargetDir) then
    Result := 'امکان نوشتن در پوشه‌ی نصب وجود ندارد. لطفاً نصب‌کننده را با دسترسی مدیر اجرا کنید یا پوشه‌ی دیگری انتخاب کنید.'
  else
    Result := '';
end;

function InitializeUninstall(): Boolean;
begin
  StopRunningAsbPub(RemoveBackslashUnlessRoot(ExpandConstant('{app}')));
  Result := True;
end;

procedure CancelButtonClick(CurPageID: Integer; var Cancel, Confirm: Boolean);
begin
  if AsbElevating then
  begin
    Cancel := True;
    Confirm := False;
    Exit;
  end;
  Confirm := False;
  Cancel := AskPersianYesNo(
    'خروج از نصب',
    'نصب هنوز به پایان نرسیده است. اگر همین حالا خارج شوید، برنامه نصب نمی‌شود.' + #13#10 +
    'می‌توانید بعداً دوباره نصب‌کننده را اجرا کنید.' + #13#10#13#10 +
    'آیا می‌خواهید خارج شوید؟'
  );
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
    if AskPersianYesNo('حذف داده‌های برنامه', ExpandConstant('{cm:UninstallDeleteDataConfirm}')) then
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
