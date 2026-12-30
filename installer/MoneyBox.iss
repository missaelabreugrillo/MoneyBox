; Instalador de MoneyBox para Windows (Inno Setup 6).
;
; Compilar desde la raíz del proyecto con:
;   & 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe' installer\MoneyBox.iss
; El resultado queda en dist\MoneyBox-Setup-<versión>.exe.
;
; Requiere haber compilado antes la versión release de Flutter:
;   flutter build windows --release

#define MyAppName "MoneyBox"
#define MyAppVersion "1.0.2"
#define MyAppPublisher "MoneyBox"
#define MyAppExeName "money_box.exe"
#define BuildDir "..\build\windows\x64\runner\Release"
#define DistDir "..\dist"

[Setup]
; AppId identifica la aplicación para futuras actualizaciones y para el
; desinstalador. No cambiarlo entre versiones.
AppId={{8E3B0F1C-4B6D-4C2E-9A51-7D2F6A1B9C3E}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
VersionInfoVersion=1.0.2.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription=Instalador de {#MyAppName}
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoCopyright=Copyright (C) 2026 {#MyAppPublisher}

DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

OutputDir={#DistDir}
OutputBaseFilename=MoneyBox-Setup-{#MyAppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
SetupLogging=yes

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "Crear un acceso directo en el escritorio"; GroupDescription: "Accesos directos:"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autoprograms}\Desinstalar {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Iniciar {#MyAppName}"; Flags: nowait postinstall skipifsilent
