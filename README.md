<p align="center">
  <img src="brand/icon-rounded.png" width="112" alt="Icona di Vista">
</p>

<h1 align="center">Vista</h1>

<p align="center">
  Player IPTV e aggregatore di servizi di streaming per <b>Android TV</b>, <b>Android</b> (telefono e tablet) e <b>Windows</b>.<br>
  Guida TV in stile TiviMate, home e schede in stile Plex, catalogo dei servizi in stile JustWatch.
</p>

> **Vista è solo un lettore.** Non fornisce né include canali, film, serie o liste.
> Si usa con fonti che si ha il diritto di guardare (liste dei canali in chiaro,
> abbonamenti propri). Le credenziali restano sul dispositivo, nel portachiavi del sistema.

---

## Scaricare

Ultima versione: **3.1.0**, nella pagina [Releases](https://github.com/christianm08/vista/releases). Le novità di ogni versione sono nel [changelog](CHANGELOG.md).

- **Windows 10 e 11** (64 bit): scaricare e avviare `Vista-3.1.0-windows-x64-setup.exe`. Mette Vista nel menu
  Start e, se si vuole, sul desktop; non chiede i permessi di amministratore. Non è firmato: se SmartScreen
  mostra un avviso si prosegue con *Ulteriori informazioni › Esegui comunque*.
  Per non installare niente c'è `Vista-3.1.0-windows-x64.zip`: si estrae in una cartella e si avvia `vista.exe`.
- **Android, Android TV e Google TV**: scaricare `Vista-3.1.0-android.apk` e installarlo
  (bisogna consentire l'installazione da origini sconosciute). Va bene su tutti i dispositivi; chi conosce il
  proprio processore può scegliere quello, più leggero, che finisce per `arm64-v8a` o `armeabi-v7a`.

Le versioni nuove si installano dall'app, che avvisa quando escono. Su Windows si disinstalla da *Impostazioni ›
App*: liste, preferiti e registrazioni restano. Per togliere anche i dati, cancellare le cartelle `Vista` in
`%APPDATA%` e `%LOCALAPPDATA%`.

Le versioni pubblicate non contengono la chiave TMDB: per la sezione Scopri e la disponibilità
sui servizi si inserisce la propria in Impostazioni › I miei servizi.

---

## Cosa fa

### Aspetto
- Interfaccia scura a superfici piene, un solo colore d'accento, titoli in **Bricolage Grotesque** e testo in **Instrument Sans**.
- Pensata per il **telecomando**: anello bianco attorno all'elemento a fuoco, righe e griglie che lo tengono sempre in vista, barra laterale che su TV si apre spingendo il contenuto. Ogni freccia ha un solo risultato prevedibile: entrando in una riga si torna sull'ultimo elemento visto, le pagine scorrono da sole fino al fuoco e ogni sottopagina ha il suo tasto Indietro.
- Colori, spazi (scala di 4 punti), raggi, fuoco e animazioni stanno tutti in `app/lib/tokens.dart`; un test controlla che nessun file migrato ne usi di scritti a mano. I componenti si vedono nella galleria (`gallery_screen.dart`).

### Fonti
- Liste **M3U** da indirizzo o da file, account **Xtream Codes**.
- **Più fonti insieme**: lo stesso canale presente in più liste diventa uno solo con tutti i flussi, così una fa da riserva all'altra; film e serie restano separati, ognuno con la sua fonte.
- **Aggiornamento automatico** (all'avvio, ogni 6, 12 o 24 ore), **user-agent** per fonte, nome personalizzato.
- Canali doppi della lista **uniti in automatico** (stesso canale in 4K, FHD, HD…): il player sceglie il flusso migliore e, se si blocca, passa al successivo.
- Nomi ripuliti da prefissi e suffissi (`IT |`, `[FHD]`, `(backup)`…), loghi presi dalla lista o da [tv-logos](https://github.com/tv-logo/tv-logos).

### TV in diretta
- **Guida a griglia** con anteprima del canale, barra di avanzamento e categorie della lista.
- Guida da [epg.lat](https://epg.lat), da quella della fonte e da un **link XMLTV personale**; **spostamento degli orari** se la guida è in anticipo o in ritardo.
- Player con barra del programma, elenco canali sopra il video, **numero del canale** da telecomando, **canale precedente**, nuovi tentativi automatici se lo stream cade.
- Menu del player: flusso, qualità video, tracce audio, sottotitoli, **formato dell'immagine** (adatta, zoom, allarga, 16:9, 4:3), **timer di spegnimento**, **informazioni sul video**, **Multiview** fino a 4 canali, **decodifica software** per i canali che scattano, **Picture-in-Picture** su Android e **finestra mini sempre in primo piano** su Windows, **apri con un altro player** (VLC, MX Player…).
- **Android TV**: player nativo col video diretto allo schermo, anche nel Multiview e nell'anteprima della guida, e **frequenza dello schermo adattata** a quella del video; se un video non va, passa da solo al player di riserva.
- Opzione per **riaprire l'ultimo canale** all'avvio.
- **Programmi passati** e **Ricomincia** sui canali con l'archivio del fornitore (Xtream e liste M3U con `catchup`): nella guida Sinistra va indietro nel tempo, nel player si riparte dall'inizio del programma.
- **Promemoria**: dalla guida, sul programma che deve iniziare (tasto Menu), Vista avvisa quando parte.
- **Registrazione**: del canale che si guarda (menu del player) o programmata dalla guida, salvata così com'è senza ricodificare. Si sceglie la **qualità** (massima, fino a 1080p, 720p o 480p: si registra la versione più leggera che il fornitore offre, per esempio circa 3 GB per 2 ore a 720p), lo **spazio massimo** e se, arrivati al limite, fermarsi o cancellare le registrazioni più vecchie. Sotto 1,5 GB liberi sul disco si ferma comunque.
- **Gestione canali**: categorie a sinistra e canali a destra, rinomina, logo personalizzato, unione dei doppioni, **numeri personalizzati** (che danno anche l'ordine), **sposta in un'altra categoria** (anche nuova), **nascondi e mostra più canali insieme** (Seleziona, tocco lungo o tasto Menu su un canale), **canale della guida TV** scelto a mano quando l'abbinamento automatico sbaglia.
- **Categorie**: rinomina, riordina, nascondi (anche per i canali che arriveranno).
- **Controllo genitori**: PIN su canali, film, serie, categorie e impostazioni; si richiede ogni volta che si torna nell'app.

### Impostazioni
- **Aggiornamento da dentro l'app** quando esce una nuova versione, anche dalla TV: una finestra mostra le novità e il pulsante Aggiorna. Su Windows Vista si chiude, si aggiorna e si riapre da sola.
- **Backup e ripristino** in un file o, da solo ogni giorno, su **Google Drive** (preferiti, avanzamento, canali, preferenze; senza password, chiavi né indirizzi delle liste).
- **Scadenza** dell'abbonamento Xtream, **lingua preferita** di audio e sottotitoli, avviso di nuove versioni.
- **Svuota cache** (locandine, loghi e guide salvati).

### Film e serie
- Cataloghi con categorie e ordinamenti, schede con trama, cast e trailer, stagioni ed episodi.
- **Continua a guardare**, **La mia lista** e, in ogni scheda, **Altri in…** con i titoli della stessa categoria.

### Servizi di streaming
- Con una chiave [TMDB](https://www.themoviedb.org/) si scelgono **i propri servizi** (Netflix, Prime Video, Disney+, RaiPlay, …) e la sezione **Scopri** mostra cosa c'è su ognuno.
- Ogni titolo compare una volta sola con **"Disponibile su"**: i servizi sono cliccabili e aprono l'app o il sito; se il titolo è anche nella lista IPTV, c'è anche quella.
- Ricerca unica su canali, programmi, film, serie e servizi.

### Piattaforme
| | Navigazione | Note |
|---|---|---|
| **Android TV / Google TV** | Telecomando (D-pad, OK, Indietro, Menu, numeri, canale precedente) | Stessa impaginazione della versione Windows, con guida, loghi e testi più grandi |
| **Windows** | Mouse e tastiera | Schermo intero con il pulsante nei player, **F11** o doppio clic; **Esc** esce |
| **Android telefono** | Tocco | Barra di navigazione in basso; da Android 14 il gesto Indietro mostra dove porta |
| **Android tablet** | Tocco | Barra laterale (aperta in orizzontale, a icone in verticale) |

---

## Telecomando e tastiera

| Tasto | Guida TV | Player |
|---|---|---|
| Frecce | Canali e programmi | Su/Giù: canale precedente/successivo · Sinistra: elenco dei canali |
| OK / Invio | Guarda il canale | Comandi del player |
| Menu | Canale: preferito, PIN, nascondi, sposta, numero, promemoria, registra | Audio, sottotitoli, flussi, immagine, Multiview, registra, PiP |
| 0–9 | — | Vai al canale con quel numero |
| Canale precedente (o Backspace) | — | Torna al canale di prima |
| Indietro / Esc | Categorie, poi barra laterale | Chiude pannelli e barra, poi esce (dalla finestra mini torna alla finestra normale) |
| F11 (Windows) | Schermo intero | Schermo intero |

---

## Struttura del progetto

```
app/              App Flutter (Android, Android TV, Windows)
  lib/data/       Fonti, guida TV, dati utente, TMDB, PIN, backup, registrazioni, cache
  lib/screens/    Schermate (Home, TV in diretta, Film/Serie, Scopri, Player, Impostazioni…)
  lib/player/     Pezzi del player: barra, elenco canali, menu, scelta del flusso,
                  numero del canale, registrazione, PiP e player esterno
  lib/widgets/    Componenti (guida a griglia, schede, righe, griglie, fuoco, marchio…)
  lib/tokens.dart Design token: colori, spazi, raggi, misure, fuoco, movimento
  windows/installer/  Programma di installazione per Windows (Inno Setup)
  tool/           Generatori delle icone e script che prepara i file da pubblicare
vista_resolver/   Pacchetto Dart puro: M3U, Xtream, XMLTV, TMDB, unione dei canali
brand/            Icone (quadrata, arrotondata, circolare), favicon, banner Android TV
docs/             Ricerca e direzione di prodotto
```

## Compilare

Requisiti: **Flutter 3.50** (Dart 3.14), Android SDK con NDK; per Windows Visual Studio
Build Tools con il carico di lavoro C++ e il componente **ATL** (serve a `flutter_secure_storage`).
Per l'installer di Windows, [Inno Setup 7](https://jrsoftware.org/isinfo.php).

```bash
cd app
flutter pub get
```

Windows:

```bash
flutter build windows --release --obfuscate --split-debug-info=<cartella-simboli>
```

Android (APK unico per telefono, tablet e TV, solo ARM a 64 e 32 bit, con codice offuscato):

```bash
flutter build apk --release --obfuscate --split-debug-info=<cartella-simboli>
```

La cartella dei simboli serve a leggere gli errori di una build offuscata: va tenuta fuori dal repository.

**File da pubblicare.** Si preparano sempre e solo così (non pubblica niente):

```powershell
pwsh app/tool/release.ps1
```

Lo script esegue analisi e test, compila Android e Windows in release e si ferma se trova un APK di debug,
firmato con la chiave di debug o con librerie x86, file di debug o modifiche non salvate in un commit.

Vanno caricati tutti nella release, perché l'aggiornamento dentro l'app sceglie da solo il file giusto:

| File | A chi serve |
|---|---|
| `-android.apk` | Tutti i dispositivi Android, e chi aggiorna dalla 2.x |
| `-android-arm64-v8a.apk`, `-android-armeabi-v7a.apk` | Un solo tipo di processore: occupano molto meno |
| `-windows-x64-setup.exe` | Chi installa Vista su Windows |
| `-windows-x64.zip` | Chi la usa da una cartella, e chi aggiorna dalla 2.x |

**Installer di Windows.** È `app/windows/installer/vista.iss`. L'app lo avvia da sola per aggiornarsi
(`app/lib/data/updater.dart`) e lui aspetta che si chiuda. Con `/DProva` si compila un'app a parte, "Vista Prova",
per provarlo senza toccare quella installata.

**Firma dell'APK.** La build di release si firma con una chiave propria, che non va mai nel repository:
si crea un keystore con `keytool -genkeypair -keystore vista-release.jks -alias vista -keyalg RSA -keysize 4096 -validity 10000`
e si scrive `app/android/key.properties` (già ignorato da git) con `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.
Senza quel file Gradle ripiega sulla chiave di debug. Chi aggiorna da una versione firmata con la chiave di debug (fino alla 2.5.0 di prova) deve prima disinstallare.

### Chiave TMDB

La sezione Scopri e la disponibilità sui servizi usano l'API di TMDB. La chiave si può
inserire **dall'app** (Impostazioni › I miei servizi) oppure passare in compilazione:

```bash
flutter build windows --release --dart-define=TMDB_KEY=<la-tua-chiave>
```

La chiave **non va mai** scritta nel codice né salvata nel repository.

### Backup su Google Drive

La voce compare in Impostazioni solo se la build contiene le chiavi di un progetto Google
Cloud. Per crearle, una volta sola, su [console.cloud.google.com](https://console.cloud.google.com/):

1. Creare un progetto (es. "Vista").
2. **API e servizi › Libreria**: cercare *Google Drive API* e premere **Abilita**.
3. **API e servizi › Schermata consenso OAuth**: tipo di utenti **Esterno**, nome dell'app ed
   email. Fra gli ambiti aggiungere `https://www.googleapis.com/auth/drive.file`.
4. Nella stessa sezione, **Pubblico › Pubblica app**: lo stato deve essere **In produzione**.
   In modalità test il collegamento scade dopo 7 giorni.
5. **API e servizi › Credenziali › Crea credenziali › ID client OAuth**, tipo **TV e
   dispositivi con input limitato**. Premere subito **Scarica JSON** (dopo, Google non mostra
   più il segreto) e mettere il file `client_secret_….json` in `app/`, senza rinominarlo. È già
   ignorato da git: **non va mai** salvato nel repository. Senza quel pulsante, creare
   `app/client_secret.json` con `{"installed":{"client_id":"<id>","client_secret":"<secret>"}}`.

Vale per tutti: chi scarica Vista collega il proprio account senza creare niente. `release.ps1`
legge il file, chiede a Google se è valido e mette le chiavi in Android e Windows; se manca si
ferma, a meno di usare `-NoDrive`. Le chiavi finiscono quindi nell'app pubblicata, come previsto
per le app installate: da sole non danno accesso ai dati di nessuno.

### Test

```bash
cd vista_resolver
dart test
```

```bash
cd app
flutter analyze
flutter test
```

### Icone

Tutte le icone (Android, Android TV, Windows, favicon, `brand/`) nascono da un unico
disegno, `app/lib/widgets/vista_mark.dart`. Per rigenerarle:

```bash
cd app
flutter test tool/brand_icons_test.dart --dart-define=VISTA_FONT_DIR=<cartella con i file Plus Jakarta Sans>
```

### Problemi noti

- **Gradle: "Unable to establish loopback connection"**: succede quando si compila da un'app
  isolata da Windows (es. il terminale interno di Claude), non da un terminale normale.
  `release.ps1` lo evita da solo; per gli altri comandi impostare
  `JAVA_TOOL_OPTIONS=-Djdk.net.unixdomain.tmpdir=C:\cartella-inesistente`, così Gradle usa TCP.
- Le **registrazioni** usano una connessione in più verso il fornitore: con gli abbonamenti
  che ne permettono una sola, guardare e registrare insieme non funziona.
- Negli **emulatori Android 16** il video di mpv resta nero (manca il contesto OpenGL ES che
  gli serve): sui dispositivi veri funziona. Con quello di Android, sulla TV, si vede.

---

## Prossimi passi

- Promemoria e registrazioni anche ad app chiusa (oggi servono Vista aperta).
- Samsung TV (Tizen).

## Privacy

Vista non ha server né account e non invia nulla a chi la sviluppa. Dati, preferiti e
credenziali restano sul dispositivo (le credenziali nel portachiavi del sistema). Per
funzionare l'app contatta direttamente, dal dispositivo, questi servizi, che vedono il
tuo indirizzo IP:

- le fonti che aggiungi tu (liste M3U, server Xtream). Molti server usano `http`: in quel caso nome utente e password viaggiano in chiaro;
- [TMDB](https://www.themoviedb.org/), solo se inserisci una tua chiave (che gli viene inviata);
- [epg.lat](https://epg.lat), per la guida TV;
- GitHub (`raw.githubusercontent.com`, `api.github.com`), per i loghi dei canali e, a ogni avvio (e una volta al giorno se resta aperta), per sapere se c'è una nuova versione (che si scarica da `github.com` e `release-assets.githubusercontent.com` solo se premi Aggiorna);
- Google (`oauth2.googleapis.com`, `www.googleapis.com`), solo se colleghi Google Drive per il backup. Vista vede soltanto i file di backup che crea lei ("Backup Vista - …"), non gli altri tuoi file, e nel backup non mette password né indirizzi delle liste.

Non ci sono analisi, pubblicità né segnalazione degli arresti.

## Crediti

- Dati di film e serie: [TMDB](https://www.themoviedb.org/). Vista usa l'API di TMDB ma non è approvata né certificata da TMDB.
- Disponibilità sui servizi di streaming: [JustWatch](https://www.justwatch.com/) (tramite TMDB).
- Loghi dei canali: [tv-logos](https://github.com/tv-logo/tv-logos), licenza CC BY-NC-SA 4.0.
- Guida TV: [epg.lat](https://epg.lat) e le guide XMLTV delle fonti.
- Player: [media_kit](https://github.com/media-kit/media-kit) (libmpv) e, su Android TV, [Media3 ExoPlayer](https://github.com/androidx/media).
- Icone: [Material Symbols](https://github.com/google/material-design-icons), licenza Apache 2.0.
- Installer di Windows: [Inno Setup](https://jrsoftware.org/isinfo.php).
- Caratteri: Bricolage Grotesque e Instrument Sans per l'interfaccia, Plus Jakarta Sans per il marchio (SIL Open Font License).
