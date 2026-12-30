; Instalador do StrongDesk e do StrongDesk QS. Serve para instalar e para atualizar.
; O serviço nunca é apagado ao atualizar: para, troca os ficheiros e volta a arrancar.
;   ISCC /DApp=StrongDesk /DVersao=1.5.5 /DNumero=32 /DOrigem=<pasta do programa> /DSaida=<pasta> StrongDesk.iss
; /VERYSILENT /SEMJANELA=1: atualização automática, sem abrir a janela no fim.

[Setup]
AppId={#App}
AppName={#App}
AppVersion={#Versao} (#{#Numero})
VersionInfoVersion={#Versao}.{#Numero}
VersionInfoProductName={#App}
AppPublisher=StronGiga
DefaultDirName={code:PastaAtual}
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableWelcomePage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=no
RestartApplications=no
SetupMutex={#App}Instalador
SetupIconFile={#SourcePath}\..\icon.ico
OutputDir={#Saida}
OutputBaseFilename={#App}-{#Numero}
Compression=lzma2
SolidCompression=yes
; O programa sabe que está instalado por esta chave (sem o "_is1" do Inno); é escrita em [Registry].
CreateUninstallRegKey=no
UpdateUninstallLogAppName=no

[Languages]
Name: "pt"; MessagesFile: "compiler:Languages\Portuguese.isl"

[Tasks]
Name: "atalho"; Description: "Criar atalho no ambiente de trabalho"; Check: Nova

[Files]
Source: "{#Origem}\*"; DestDir: "{app}"; Excludes: "rustdesk.exe,{#App}.exe,meta.toml"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#Origem}\rustdesk.exe"; DestDir: "{app}"; DestName: "{#App}.exe"; Flags: ignoreversion

[Icons]
Name: "{commonprograms}\{#App}\{#App}"; Filename: "{app}\{#App}.exe"
Name: "{commondesktop}\{#App}"; Filename: "{app}\{#App}.exe"; Tasks: atalho
Name: "{commonstartup}\{#App} Tray"; Filename: "{app}\{#App}.exe"; Parameters: "--tray"; Check: Nova

[Registry]
#define Chave "Software\Microsoft\Windows\CurrentVersion\Uninstall\" + App
Root: HKLM; Subkey: "{#Chave}"; Flags: uninsdeletekey
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "DisplayName"; ValueData: "{#App}"
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "DisplayIcon"; ValueData: "{app}\{#App}.exe"
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "DisplayVersion"; ValueData: "{#Versao}"
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "Version"; ValueData: "{#Versao}"
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "InstallLocation"; ValueData: "{app}"
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "Publisher"; ValueData: "StronGiga"
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "UninstallString"; ValueData: """{uninstallexe}"""
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "QuietUninstallString"; ValueData: """{uninstallexe}"" /VERYSILENT"
Root: HKLM; Subkey: "{#Chave}"; ValueType: dword; ValueName: "WindowsInstaller"; ValueData: "0"
; Endereços strongdesk:// e ficheiros de gravação.
#define Ext LowerCase(App)
Root: HKCR; Subkey: "{#Ext}"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""; Flags: uninsdeletekey
Root: HKCR; Subkey: "{#Ext}\shell\open\command"; ValueType: string; ValueData: """{app}\{#App}.exe"" ""%1"""
Root: HKCR; Subkey: ".{#Ext}"; Flags: uninsdeletekey
Root: HKCR; Subkey: ".{#Ext}\DefaultIcon"; ValueType: string; ValueData: """{app}\{#App}.exe"",0"
Root: HKCR; Subkey: ".{#Ext}\shell\open\command"; ValueType: string; ValueData: """{app}\{#App}.exe"" --play ""%1"""
Root: HKLM; Subkey: "Software\Microsoft\Windows\CurrentVersion\Policies\System"; ValueType: dword; ValueName: "SoftwareSASGeneration"; ValueData: "1"

[Run]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""{#App} Service"" dir=in action=allow program=""{app}\{#App}.exe"" enable=yes"; Flags: runhidden; Check: Nova
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""{#App} Service"" dir=out action=allow program=""{app}\{#App}.exe"" enable=yes"; Flags: runhidden; Check: Nova
; Pelo explorador, para abrir sem direitos de administrador mesmo quando a atualização já os tinha.
Filename: "{win}\explorer.exe"; Parameters: """{app}\{#App}.exe"""; Description: "Abrir o {#App}"; Flags: postinstall nowait runasoriginaluser; Check: AbrirNoFim

[UninstallRun]
Filename: "{sys}\sc.exe"; Parameters: "stop {#App}"; Flags: runhidden; RunOnceId: "parar"
Filename: "{sys}\taskkill.exe"; Parameters: "/F /IM {#App}.exe"; Flags: runhidden; RunOnceId: "fechar"
Filename: "{sys}\sc.exe"; Parameters: "delete {#App}"; Flags: runhidden; RunOnceId: "servico"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""{#App} Service"""; Flags: runhidden; RunOnceId: "firewall"

[UninstallDelete]
Type: files; Name: "{app}\RuntimeBroker_rustdesk.exe"
Type: files; Name: "{app}\meta.toml"
Type: files; Name: "{app}\Uninstall {#App}.lnk"
Type: dirifempty; Name: "{app}"

[Code]
var
  Existia, ServicoExistia: Boolean;

function Sc(Args: String): Integer;
begin
  if not Exec(ExpandConstant('{sys}\sc.exe'), Args, '', SW_HIDE, ewWaitUntilTerminated, Result) then Result := -1;
end;

{ A pasta onde já está instalado, ou a de origem. }
function PastaAtual(Param: String): String;
begin
  if not RegQueryStringValue(HKLM, '{#Chave}', 'InstallLocation', Result) or (Result = '') then
    Result := ExpandConstant('{autopf}\{#App}');
  Result := RemoveBackslashUnlessRoot(Result);
end;

function InitializeSetup(): Boolean;
begin
  Existia := FileExists(PastaAtual('') + '\{#App}.exe') and RegKeyExists(HKLM, '{#Chave}');
  Result := True;
end;

function Nova(): Boolean;
begin
  Result := not Existia;
end;

function AbrirNoFim(): Boolean;
begin
  Result := ExpandConstant('{param:SEMJANELA|0}') <> '1';
end;

{ "sc query" devolve 1060 se o serviço não existir. Parado = o "stop" devolve 1062. }
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  R, I: Integer;
begin
  Result := '';
  ServicoExistia := Sc('query {#App}') = 0;
  if ServicoExistia then
  begin
    for I := 1 to 20 do
    begin
      if Sc('stop {#App}') = 1062 then Break;
      Sleep(500);
    end;
  end;
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM "{#App}.exe"', '', SW_HIDE, ewWaitUntilTerminated, R);
  Sleep(500);
end;

procedure ArrancarServico;
var
  I, R: Integer;
begin
  for I := 1 to 5 do
  begin
    R := Sc('start {#App}');
    { 1056: já está a correr. }
    if (R = 0) or (R = 1056) then Exit;
    Sleep(2000);
  end;
  Log('O serviço não arrancou: ' + IntToStr(R));
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep <> ssPostInstall then Exit;
  if not ServicoExistia and not Existia then
  begin
    Sc('create {#App} binPath= "\"' + ExpandConstant('{app}\{#App}.exe') + '\" --service" start= auto DisplayName= "{#App} Service"');
    ServicoExistia := True;
  end;
  if ServicoExistia then ArrancarServico;
end;

{ Se a instalação for cancelada a meio, o acesso remoto não pode ficar parado. }
procedure DeinitializeSetup();
begin
  if ServicoExistia then Sc('start {#App}');
end;
