; Installer di Vista per Windows (Inno Setup 7). Lo compila tool/release.ps1:
;
;   ISCC /DVersione=3.0.0 "/DOrigine=<cartella della build>" "/O<uscita>" vista.iss
;
; Con /DProva si ottiene un'app a parte (nome, cartella e voce nelle
; Impostazioni), per provarlo senza toccare la Vista installata.

#ifdef Prova
  #define Nome "Vista Prova"
  #define Id "EFD1ACE9-F032-462E-A3D0-5C7C22EDFA95"
  #define Aperta "VistaProvaAperta"
#else
  #define Nome "Vista"
  ; Non cambia mai: da qui Windows riconosce che è la stessa app.
  #define Id "9F5A4314-DA0C-4137-8BB1-E4F0E0CD55B6"
  ; Il mutex di windows/runner/main.cpp.
  #define Aperta "VistaAperta"
#endif
#define Sito "https://github.com/christianm08/vista"

[Setup]
AppId={{{#Id}}
AppName={#Nome}
AppVersion={#Versione}
AppPublisher=Vista
AppPublisherURL={#Sito}
AppSupportURL={#Sito}/issues
AppUpdatesURL={#Sito}/releases
VersionInfoVersion={#Versione}
VersionInfoDescription=Installazione di {#Nome}
OutputBaseFilename=Vista-{#Versione}-windows-x64-setup
Compression=lzma2/ultra64
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

; Per l'utente e senza chiedere permessi: così Vista può aggiornarsi da sola.
PrivilegesRequired=lowest
DefaultDirName={autopf}\{#Nome}
DisableProgramGroupPage=yes
DisableReadyPage=yes
UninstallDisplayName={#Nome}
UninstallDisplayIcon={app}\vista.exe
; A metà resterebbero file di due versioni.
AllowCancelDuringInstall=no
RestartApplications=no
; Vista riaperta da qui la erediterebbe, e non leggerebbe più le cartelle
; spostate con un collegamento. Serve solo agli installer da amministratore.
RedirectionGuard=no

SetupIconFile=..\runner\resources\app_icon.ico
WizardStyle=modern dark hidebevels
WizardSizePercent=100
WizardBackColor=#0C0D0C
WizardImageFile=..\..\..\brand\installer.png
WizardSmallImageFile=..\..\..\brand\installer-icon.png
WizardSmallImageBackColor=#0C0D0C

[Languages]
Name: "it"; MessagesFile: "compiler:Languages\Italian.isl"

[Messages]
SelectDirLabel3=[name] verrà installata in questa cartella.
WizardSelectTasks=Collegamenti
SelectTasksDesc=Dove vuoi trovare [name]?
SelectTasksLabel2=[name] compare nel menu Start.
FinishedHeadingLabel=[name] è pronta
FinishedLabel=La trovi nel menu Start. Gli aggiornamenti arrivano direttamente nell'app.
ClickFinish=
ConfirmUninstall=Vuoi disinstallare %1?%n%nListe, preferiti e registrazioni restano su questo PC.

[Tasks]
Name: "desktop"; Description: "Aggiungi un collegamento sul desktop"

[Files]
Source: "{#Origine}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#Nome}"; Filename: "{app}\vista.exe"
; Aggiornando non si rimette, se nel frattempo è stato tolto.
Name: "{autodesktop}\{#Nome}"; Filename: "{app}\vista.exe"; Tasks: desktop; Check: not DaVista

[Run]
Filename: "{app}\vista.exe"; Description: "Apri {#Nome}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\vista.exe"; Flags: nowait; Check: DaVista

[Code]
var
  Riuscita: Boolean;

// Vista si aggiorna avviando l'installer con /SILENT, /DIR e /PRONTO=<file>
// (lib/data/updater.dart): quando quel file compare, si chiude.
function DaVista: Boolean;
begin
  Result := ExpandConstant('{param:PRONTO}') <> '';
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  case CurPageID of
    wpSelectTasks: WizardForm.NextButton.Caption := SetupMessage(msgButtonInstall);
    wpFinished: WizardForm.NextButton.Caption := SetupMessage(msgButtonFinish);
  else
    WizardForm.NextButton.Caption := SetupMessage(msgButtonNext);
  end;
end;

// Il primo file della cartella che un programma aperto tiene occupato.
function Occupato(const Cartella: String): String;
var
  F: TFindRec;
begin
  Result := '';
  if not FindFirst(Cartella + '\*', F) then
    Exit;
  try
    repeat
      if F.Attributes and FILE_ATTRIBUTE_DIRECTORY = 0 then
        try
          TFileStream.Create(Cartella + '\' + F.Name, fmOpenReadWrite or fmShareExclusive).Free;
        except
          Result := F.Name;
        end;
    until (Result <> '') or not FindNext(F);
  finally
    FindClose(F);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Bloccato: String;
  I: Integer;
begin
  Result := '';
  if not DaVista then
    Exit;
  SaveStringToFile(ExpandConstant('{param:PRONTO}'), '', False);
  // Aspetta che Vista si chiuda. Un file occupato da altri fermerebbe
  // l'installazione a metà: meglio saperlo prima di toccare qualcosa.
  for I := 1 to 100 do begin
    Bloccato := Occupato(ExpandConstant('{app}'));
    if Bloccato = '' then
      Bloccato := Occupato(ExpandConstant('{app}\data'));
    if Bloccato = '' then
      Exit;
    Sleep(200);
  end;
  // Se è ancora aperta, ci pensa Windows a chiuderla.
  if not CheckForMutexes('{#Aperta}') then
    Result := 'Un altro programma sta usando un file di {#Nome} (' + Bloccato + '), forse l''antivirus.' + #13#10#13#10 +
      'Non è cambiato niente: {#Nome} si riapre com''era. Riprova più tardi.';
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    Riuscita := True;
end;

procedure DeinitializeSetup;
var
  Codice: Integer;
begin
  // Non riuscito: si torna alla Vista che c'era.
  if DaVista and not Riuscita then
    Exec(ExpandConstant('{param:DIR}\vista.exe'), '', '', SW_SHOWNORMAL, ewNoWait, Codice);
end;

function InitializeUninstall: Boolean;
begin
  Result := True;
  while Result and CheckForMutexes('{#Aperta}') do
    Result := SuppressibleMsgBox('{#Nome} è aperta. Chiudila, poi premi Riprova.',
      mbError, MB_RETRYCANCEL, IDCANCEL) = IDRETRY;
end;
