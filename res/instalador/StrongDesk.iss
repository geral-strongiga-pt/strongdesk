; Instalador do StrongDesk e do StrongDesk QS. Serve para instalar e para atualizar.
; O serviço nunca é apagado ao atualizar: para, troca os ficheiros e volta a arrancar.
;   ISCC /DApp=StrongDesk /DVersao=1.5.5 /DNumero=32 /DOrigem=<pasta do programa> /DSaida=<pasta> StrongDesk.iss
; /VERYSILENT /SEMJANELA=1: atualização automática, sem abrir a janela no fim.
; /CONFIG=<pasta>: instalação a partir da QS portátil; o serviço herda a configuração dela (palavra-passe permanente).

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
; Mais antiga do que a do programa = a janela diz que a instalação está desatualizada e volta a pedir para atualizar.
Root: HKLM; Subkey: "{#Chave}"; ValueType: string; ValueName: "BuildDate"; ValueData: "{#GetDateTimeString('yyyy-mm-dd hh:nn', '-', ':')}"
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
  Codigo: String;

{ Identifica este PC sem revelar nada dele: o mesmo cálculo está em src/strongiga_update.rs. }
function Maquina(): String;
var
  G: String;
begin
  if not RegQueryStringValue(HKLM64, 'SOFTWARE\Microsoft\Cryptography', 'MachineGuid', G) then G := '';
  Result := GetSHA256OfString('strongdesk:' + AnsiString(Lowercase(G)));
end;

{ O link de instalação vai no nome do ficheiro: StrongDesk-Instalar-<24 caracteres>.exe }
function LerCodigo(): String;
var
  N: String;
  P: Integer;
begin
  N := Lowercase(ExtractFileName(ExpandConstant('{srcexe}')));
  P := Pos('-instalar-', N);
  if P > 0 then Result := Copy(N, P + 10, 24) else Result := '';
  if Length(Result) <> 24 then Result := '';
end;

{ Devolve '' se o servidor aceitar, ou o motivo. }
function Perguntar(Fase: String): String;
var
  H: Variant;
  T: String;
  P: Integer;
begin
  try
    H := CreateOleObject('WinHttp.WinHttpRequest.5.1');
    H.SetTimeouts(10000, 10000, 10000, 20000);
    H.Open('POST', 'https://atualiza.sgweb.pt/strongdesk/instalar', False);
    H.SetRequestHeader('Content-Type', 'application/json');
    H.Send('{"codigo":"' + Codigo + '","maquina":"' + Maquina() + '","computador":"' + GetComputerNameString() + '","fase":"' + Fase + '"}');
    if H.Status = 200 then Exit;
    T := H.ResponseText;
    P := Pos('"erro": "', T);
    if (H.Status = 410) and (P > 0) then
    begin
      T := Copy(T, P + 9, Length(T));
      Result := Copy(T, 1, Pos('"', T) - 1);
    end
    else
      Result := 'O servidor da StronGiga não respondeu. Tente daqui a pouco.';
  except
    Result := 'Não foi possível falar com o servidor da StronGiga. Verifique a ligação à internet.';
  end;
end;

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
var
  Erro: String;
begin
  Existia := FileExists(PastaAtual('') + '\{#App}.exe') and RegKeyExists(HKLM, '{#Chave}');
  Result := True;
  { A QS não precisa de link, e atualizar um StrongDesk já instalado também não. }
  if Existia or ('{#App}' <> 'StrongDesk') then Exit;
  Codigo := LerCodigo();
  if Codigo = '' then
    Erro := 'Este instalador precisa de um link da StronGiga. Se mudou o nome ao ficheiro, volte a descarregá-lo.'
  else
    Erro := Perguntar('abrir');
  if Erro <> '' then
  begin
    MsgBox(Erro, mbError, MB_OK);
    Result := False;
  end;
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

{ a é mais recente do que b, ou b não existe. }
function MaisRecente(A, B: String): Boolean;
var
  FA, FB: TFindRec;
begin
  Result := False;
  if not FindFirst(A, FA) then Exit;
  FindClose(FA);
  Result := True;
  if not FindFirst(B, FB) then Exit;
  FindClose(FB);
  if FA.LastWriteTime.dwHighDateTime <> FB.LastWriteTime.dwHighDateTime then
    Result := FA.LastWriteTime.dwHighDateTime > FB.LastWriteTime.dwHighDateTime
  else
    Result := FA.LastWriteTime.dwLowDateTime > FB.LastWriteTime.dwLowDateTime;
end;

{ O serviço lê a configuração do perfil LocalService. Tem de lá estar antes de ele arrancar pela primeira vez. }
procedure HerdarConfiguracao;
var
  Origem, Destino: String;
  I: Integer;
  Nomes: array[0..1] of String;
begin
  Origem := ExpandConstant('{param:CONFIG|}');
  if Origem = '' then Exit;
  Destino := ExpandConstant('{win}\ServiceProfiles\LocalService\AppData\Roaming\{#App}\config');
  Nomes[0] := '{#App}.toml';
  Nomes[1] := '{#App}2.toml';
  for I := 0 to 1 do
    if MaisRecente(Origem + '\' + Nomes[I], Destino + '\' + Nomes[I]) then
      if not ForceDirectories(Destino) or not FileCopy(Origem + '\' + Nomes[I], Destino + '\' + Nomes[I], False) then
        Log('Configuração não copiada: ' + Nomes[I]);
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
  { Só aqui o link fica gasto: uma instalação que falhe a meio pode repetir-se. }
  if Codigo <> '' then
    if Perguntar('feito') <> '' then
    begin
      Sleep(3000);
      Log('Ativação: ' + Perguntar('feito'));
    end;
  if not ServicoExistia and not Existia then
  begin
    HerdarConfiguracao;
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
