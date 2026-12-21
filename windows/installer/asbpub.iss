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
AllowNoIcons=yes
OutputDir=..\..\dist
OutputBaseFilename=AsbPub-Setup-1.0
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\asbpub_app.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "ایجاد میانبر روی دسکتاپ"; GroupDescription: "میانبرها:"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\نشر اسب"; Filename: "{app}\asbpub_app.exe"; IconFilename: "{app}\asbpub_app.exe"
Name: "{autodesktop}\نشر اسب"; Filename: "{app}\asbpub_app.exe"; IconFilename: "{app}\asbpub_app.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Classes\asbpub"; ValueType: string; ValueData: "URL:AsbPub Protocol"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\asbpub"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\asbpub\DefaultIcon"; ValueType: string; ValueData: "{app}\asbpub_app.exe,1"
Root: HKCU; Subkey: "Software\Classes\asbpub\shell\open\command"; ValueType: string; ValueData: """{app}\asbpub_app.exe"" ""%1"""

[Run]
Filename: "{app}\asbpub_app.exe"; Description: "اجرای نشر اسب"; Flags: nowait postinstall skipifsilent
