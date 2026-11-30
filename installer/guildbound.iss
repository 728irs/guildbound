; Inno Setup script for Guildbound. Built by .github/workflows/release.yml
; on a windows-latest runner (ISCC.exe ships preinstalled there) -- this
; has NOT been run or verified locally: this dev container has no Windows,
; and Wine was confirmed broken for even trivial programs in this sandbox.
; Verify for real before trusting it in a release.
;
; Pass the version at compile time: iscc /DAppVersion=0.1.0 guildbound.iss
; Expects build\windows\Guildbound.exe and .pck to already exist (the CI
; job downloads them as an artifact from the export step).

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{A1B2C3D4-E5F6-47A8-9B0C-1D2E3F4A5B6C}
AppName=Guildbound
AppVersion={#AppVersion}
AppPublisher=728irs
DefaultDirName={autopf}\Guildbound
DefaultGroupName=Guildbound
UninstallDisplayIcon={app}\Guildbound.exe
OutputDir=dist
; Deliberately has no "windows" in the name -- Updater.gd matches the
; auto-update zip by looking for "windows" in a release asset's filename,
; and this installer is for a human's first install, not that flow.
OutputBaseFilename=Guildbound-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Files]
Source: "..\build\windows\Guildbound.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\windows\Guildbound.pck"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Guildbound"; Filename: "{app}\Guildbound.exe"
Name: "{group}\Uninstall Guildbound"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Guildbound"; Filename: "{app}\Guildbound.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Guildbound.exe"; Description: "Launch Guildbound"; Flags: nowait postinstall skipifsilent
