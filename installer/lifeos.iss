; Instalador do LifeOS para Windows (Inno Setup 6).
; Gerado por scripts\gerar-instalador.bat ou pelo GitHub Actions.
; Os dados do usuário ficam em %APPDATA% e NÃO são apagados na desinstalação.

#define AppName "LifeOS"
#ifndef AppVersion
  #define AppVersion "1.1.1"
#endif

[Setup]
AppId={{8C1F6E2A-4B7D-4E8F-9A3C-1D2E3F4A5B6C}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=LifeOS
DefaultDirName={autopf}\LifeOS
DefaultGroupName=LifeOS
DisableProgramGroupPage=yes
OutputDir=Output
OutputBaseFilename=LifeOS-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile=..\assets\app_icon.ico
UninstallDisplayIcon={app}\lifeos.exe
CloseApplications=yes

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "startup"; Description: "Abrir o LifeOS ao iniciar o Windows (para receber os lembretes)"; GroupDescription: "Opções:"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\LifeOS"; Filename: "{app}\lifeos.exe"
Name: "{group}\Desinstalar o LifeOS"; Filename: "{uninstallexe}"
Name: "{autodesktop}\LifeOS"; Filename: "{app}\lifeos.exe"; Tasks: desktopicon
Name: "{userstartup}\LifeOS"; Filename: "{app}\lifeos.exe"; Tasks: startup

[Run]
Filename: "{app}\lifeos.exe"; Description: "{cm:LaunchProgram,LifeOS}"; Flags: nowait postinstall skipifsilent
