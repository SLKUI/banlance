; BanlanceWin.iss —— Inno Setup 6 安装包脚本（未在 Windows 上验证）
; 用法（在 windows 目录）：
;   powershell -ExecutionPolicy Bypass -File build.ps1 -Installer
; 或：
;   "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" /DAppVersion=1.0.0 /DSourceDir=dist\win-x64 /Odist installer\BanlanceWin.iss

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "dist\win-x64"
#endif

[Setup]
AppId={{7B0D8E9C-5D0E-4B7E-9F2A-1B6C6F3D9A21}
AppName=衡 Banlance
AppVersion={#AppVersion}
AppVerName=衡 Banlance {#AppVersion}
AppPublisher=衡 Banlance contributors
DefaultDirName={autopf}\Banlance
DefaultGroupName=衡 Banlance
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputBaseFilename=BanlanceSetup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayName=衡 Banlance {#AppVersion}
; SetupIconFile=..\BanlanceWin\Assets\BanlanceWin.ico
InfoBeforeFile=使用前必读.txt

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加任务:"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; 若希望把附加说明放到安装目录，可取消下面一行注释
; Source: "使用前必读.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\衡 Banlance"; Filename: "{app}\BanlanceWin.exe"
Name: "{group}\卸载 衡 Banlance"; Filename: "{uninstallexe}"
Name: "{autodesktop}\衡 Banlance"; Filename: "{app}\BanlanceWin.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\BanlanceWin.exe"; Description: "启动 衡 Banlance"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{localappdata}\Banlance"
