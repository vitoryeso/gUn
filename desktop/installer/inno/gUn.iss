; Inno Setup script for gUn Desktop (Windows x64)
; Build with: desktop\build_installers.ps1

#define MyAppName "gUn"
#define MyAppVersion "1.5.0"
#define MyAppPublisher "Vitor Yeso"
#define MyAppURL "https://github.com/vitoryeso/gUn"
#define MyAppExeName "gUn.exe"

[Setup]
AppId={{7F74C248-5B1F-47F2-A2E2-888FF13DBE14}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={localappdata}\Programs\gUn
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
SourceDir=..\..
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=dist\installers
OutputBaseFilename=gUnSetup-{#MyAppVersion}
SetupIconFile=installer\assets\icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
VersionInfoVersion=1.5.0.0
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion=1.5.0.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} DJ Console installer

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Criar atalho na área de trabalho"; GroupDescription: "Atalhos:"; Flags: checkedonce

[Files]
Source: "dist\gUn.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\gUn"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"; Comment: "gUn — DJ Console"
Name: "{group}\Desinstalar gUn"; Filename: "{uninstallexe}"
Name: "{userdesktop}\gUn"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppExeName}"; Comment: "gUn — DJ Console"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Iniciar gUn"; Flags: nowait postinstall skipifsilent
