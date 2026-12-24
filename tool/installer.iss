; Inno Setup script for the Windows desktop installer (Inno Setup 6.3+ / 7.x).
;
; Build after `flutter build windows --release`:
;   iscc tool\installer.iss /DAppVersion=0.1.0
;   pwsh -File tool\patch-installer.ps1 -Path dist\gqek-proxy-windows-x64-setup.exe
; Inno Setup emits an asInvoker loader manifest, so without the patch Setup
; extracts to %TEMP% before asking for elevation. The patch switches the
; manifest to requireAdministrator and keeps the file size unchanged.
; The release workflow runs both steps with the tag version and collects the
; installer from the repository's dist/ folder.

#define MyAppName "赣青二课代理平台"
#define MyAppExeName "gqek_proxy.exe"

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

#ifndef BuildDir
  #define BuildDir "..\build\windows\x64\runner\Release"
#endif

[Setup]
; Stable AppId so every release updates the existing installation in place.
AppId={{6C0C4B51-8D51-4C34-9F4C-8A2A0F1B7A61}
AppName={#MyAppName}
AppVersion={#AppVersion}
AppPublisher=io.github.royjin
AppPublisherURL=https://github.com/Roy-Jin/gqek-proxy
; Admin install: double-click requests UAC elevation, and a non-elevated
; context cannot always create the setup temp folder on restricted systems.
DefaultDirName={autopf}\gqek-proxy
DefaultGroupName={#MyAppName}
PrivilegesRequired=admin
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; The app may still be running when the installer replaces it.
CloseApplications=force
Compression=lzma2
SolidCompression=yes
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
WizardStyle=modern
OutputBaseFilename=gqek-proxy-windows-x64-setup
OutputDir=..\dist

[Languages]
Name: "chs"; MessagesFile: "Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "快捷方式："; Flags: checkedonce

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "启动 {#MyAppName}"; Flags: nowait postinstall skipifsilent
