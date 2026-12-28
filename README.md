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
> abbonamenti propri). Le credenziali restano sul dispositivo, nel portachiavi del sistema: vanno anche
> nel backup sul proprio Google Drive solo se lo si sceglie.

---

## Scaricare

Ultima versione: **3.8.0**, nella pagina [Releases](https://github.com/christianm08/vista/releases). Le novità di ogni versione sono nel [changelog](CHANGELOG.md).

- **Windows 10 e 11** (64 bit): scaricare e avviare `Vista-3.8.0-windows-x64-setup.exe`. Mette Vista nel menu
  Start e, se si vuole, sul desktop; non chiede i permessi di amministratore. Non è firmato: se SmartScreen
  mostra un avviso si prosegue con *Ulteriori informazioni › Esegui comunque*.
  Per non installare niente c'è `Vista-3.8.0-windows-x64.zip`: si estrae in una cartella e si avvia `vista.exe`.
- **Android, Android TV e Google TV**: scaricare `Vista-3.8.0-android.apk` e installarlo
  (bisogna consentire l'installazione da origini sconosciute). Va bene su tutti i dispositivi; chi conosce il
  proprio processore può scegliere quello, più leggero, che finisce per `arm64-v8a` o `armeabi-v7a`.

Le versioni nuove si installano dall'app, che avvisa quando escono. Su Windows si disinstalla da *Impostazioni ›
App*: liste, preferiti e registrazioni restano. Per togliere anche i dati, cancellare le cartelle `Vista` in
`%APPDATA%` e `%LOCALAPPDATA%`.

Le versioni pubblicate non contengono la chiave TMDB: per la sezione Scopri e la disponibilità
sui servizi si inserisce la propria in Impostazioni › Libreria e servizi › I miei servizi.

---

## Cosa fa

### Primo avvio
- **Apertura** col marchio animato: dura quanto la lettura dei dati e non di più.
- **Presentazione** in quattro pagine con schermate vere di Vista, una volta sola dopo l'installazione; si sfoglia con telecomando, tastiera, mouse o dito e si può saltare.
- **Configurazione** pensata per gli schermi grandi: indirizzo M3U, file M3U, account Xtream, oppure **ripristino da Google Drive**. Si approva il collegamento da un altro dispositivo con un codice, si sceglie il backup da nome e data, e se contiene le fonti si entra subito nella propria libreria.
- **Senza una lista**: con *Continua senza lista* si entra subito e si usa Vista coi propri servizi di streaming. Una lista o un account si aggiungono quando si vuole da Impostazioni › TV e fonti: chiave TMDB, servizi e preferiti restano.

### Aspetto
- Interfaccia scura a superfici piene, un solo colore d'accento, titoli in **Bricolage Grotesque** e testo in **Instrument Sans**.
- Pensata per il **telecomando**: anello bianco attorno all'elemento a fuoco, righe e griglie che lo tengono sempre in vista, barra laterale che su TV si apre spingendo il contenuto. Ogni freccia ha un solo risultato prevedibile: entrando in una riga si torna sull'ultimo elemento visto, le pagine scorrono da sole fino al fuoco e ogni sottopagina ha il suo tasto Indietro.
- **Colori a scelta**: quelli di Vista, quelli del **sistema** (Android 12 e successivi, tranne le TV, e Windows; altrove restano quelli di Vista) o un **colore principale** da cui nasce tutta la palette, con un'anteprima. Testi e anello del fuoco restano leggibili con ogni colore.
- **Barra di navigazione a scelta**, per tipo di schermo. TV, PC e tablet: normale a lato, **fluttuante** (si apre sopra il contenuto) o **in alto** con i nomi delle sezioni. Telefono: normale o **pillola fluttuante**; può nascondersi scorrendo e mostrare o no i nomi sotto le icone, e **trascinandoci sopra il dito** l'evidenziazione lo segue: alzandolo si va alla sezione che ha sotto.

### Fonti
- Liste **M3U** da indirizzo o da file, account **Xtream Codes**.
- **Più fonti insieme**: lo stesso canale presente in più liste diventa uno solo con tutti i flussi, così una fa da riserva all'altra; film e serie restano separati, ognuno con la sua fonte.
- **Aggiornamento automatico** (all'avvio, ogni 6, 12 o 24 ore), **user-agent** per fonte, nome personalizzato.
- Canali doppi della lista **uniti in automatico** (stesso canale in 4K, FHD, HD…): il player sceglie il flusso migliore e, se si blocca, passa al successivo. Quelli che sfuggono si uniscono o si separano a mano, in **Canali doppi** nella modifica del canale.
- Nomi ripuliti da prefissi e suffissi (`IT |`, `[FHD]`, `(backup)`…), loghi presi dalla lista o da [tv-logos](https://github.com/tv-logo/tv-logos).

### TV in diretta
- **Guida a griglia** con anteprima del canale, barra di avanzamento e categorie della lista.
- Guida da [epg.lat](https://epg.lat), da quella della fonte e da un **link XMLTV personale**; **spostamento degli orari** se la guida è in anticipo o in ritardo.
- Player con le **informazioni sul programma** a ogni cambio di canale, elenco canali sopra il video, **numero del canale** da telecomando, **canale precedente**, nuovi tentativi automatici se lo stream cade.
- **Controlli** in primo piano, uno per pulsante: tracce audio, sottotitoli, flusso, **registra**, **timer di spegnimento**, preferiti, **Multiview** fino a 4 canali, anche con uno **in evidenza**, canale precedente, **Ricomincia**, **Picture-in-Picture** su Android e **finestra mini sempre in primo piano** su Windows, **apri con un altro player** (VLC, MX Player…).
- **Video e qualità**: qualità dello stream, **formato dell'immagine** (adatta, zoom, allarga, 16:9, 4:3), **decodifica software** per i canali che scattano, **informazioni sul video**.
- **Android TV**: player nativo col video diretto allo schermo, anche nel Multiview e nell'anteprima della guida, e **frequenza dello schermo adattata** a quella del video; se un video non va, passa da solo al player di riserva.
- Opzione per **riaprire l'ultimo canale** all'avvio.
- **Programmi passati** e **Ricomincia** sui canali con l'archivio del fornitore (Xtream e liste M3U con `catchup`): nella guida Sinistra va indietro nel tempo, nel player si riparte dall'inizio del programma.
- **Promemoria**: dalla guida, sul programma che deve iniziare (tasto Menu), Vista avvisa quando parte.
- **Registrazione**: del canale che si guarda (controlli del player) o programmata dalla guida, salvata così com'è senza ricodificare. Si sceglie la **qualità** (massima, fino a 1080p, 720p o 480p: si registra la versione più leggera che il fornitore offre, per esempio circa 3 GB per 2 ore a 720p), lo **spazio massimo** e se, arrivati al limite, fermarsi o cancellare le registrazioni più vecchie. Sotto 1,5 GB liberi sul disco si ferma comunque.
- **Gestione canali**: categorie a sinistra e canali a destra. Di un canale si cambiano, una voce alla volta, nome, icona, **numero** (che dà anche l'ordine), **categoria** (anche nuova) e **canale della guida TV**, quando l'abbinamento automatico sbaglia; i doppioni si uniscono. **Più canali insieme** si nascondono, si mostrano o si spostano con Seleziona, un tocco lungo o il tasto Menu su un canale.
- **Categorie**: rinomina, riordina, nascondi (anche per i canali che arriveranno).
- **Controllo genitori**: PIN su canali, film, serie, categorie e impostazioni; si richiede ogni volta che si torna nell'app.

### Impostazioni
- Divise in **categorie**: aspetto e navigazione, riproduzione, TV e fonti, libreria e servizi, controllo genitori, backup e dati, app. Su TV e PC stanno a lato delle opzioni, sul telefono ognuna apre la sua pagina. Ogni scelta vale subito, senza riavviare.
- **Aggiornamento da dentro l'app** quando esce una nuova versione, anche dalla TV: una finestra mostra le novità e il pulsante Aggiorna. Vista la cerca da sola a ogni avvio, o subito con **Controlla aggiornamenti**. Su Windows Vista si chiude, si aggiorna e si riapre da sola.
- **Backup e ripristino** in un file o, da solo ogni giorno, su **Google Drive** (preferiti, avanzamento, canali, preferenze; senza password, chiavi né indirizzi delle liste). Solo su Drive, e solo accendendo **Salva anche le fonti**, il backup contiene anche indirizzi e password delle liste, per ritrovare la libreria su un dispositivo nuovo.
- **Scadenza** dell'abbonamento Xtream, **lingua preferita** di audio e sottotitoli, avviso di nuove versioni.
- **Svuota cache** (locandine, loghi e guide salvati).

### Film e serie
- Cataloghi con categorie e ordinamenti, schede con trama, cast e trailer, stagioni ed episodi.
- **Continua a guardare**, **La mia lista** e, in ogni scheda, **Altri in…** con i titoli della stessa categoria.

### Servizi di streaming
- Con una chiave [TMDB](https://www.themoviedb.org/) si scelgono **i propri servizi** (Netflix, Prime Video, Disney+, RaiPlay, …) e la sezione **Scopri** mostra cosa c'è su tutti o su uno solo, scelto da una fila di loghi.
- **Catalogo Vixsrc** in Scopri e categoria **Su Vixsrc** nella ricerca. Con Vixsrc attivo, Vista riproduce dal player integrato e può riprendere un episodio o avviare quello successivo.
- Ogni titolo compare una volta sola con **"Disponibile su"**: i servizi sono cliccabili e aprono l'app o il sito; se il titolo è anche nella lista IPTV, c'è anche quella.
- Ricerca unica su canali, programmi, film, serie e servizi.
- Funziona anche **senza una lista IPTV**: la Home mostra i titoli più popolari sui propri servizi, La mia lista e quelli di tendenza; TV in diretta, Film e Serie compaiono con la prima fonte.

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
| Frecce | Canali e programmi | Su/Giù: canale precedente/successivo · Sinistra: elenco dei canali · Destra: informazioni sul programma. Coi controlli aperti spostano solo il fuoco |
| OK / Invio | Guarda il canale | Apre i controlli, poi preme quello scelto |
| Menu | Canale: preferito, PIN, nascondi, sposta, numero, promemoria, registra | Apre i controlli, anche se il canale non risponde |
| Canale + / − | Una schermata di canali su/giù | Canale precedente/successivo, anche coi controlli aperti |
| 0–9 | — | Vai al canale con quel numero |
| Canale precedente (o Backspace) | — | Torna al canale di prima |
| Indietro / Esc | Categorie, poi barra laterale | Chiude scelte e controlli, poi esce (dalla finestra mini torna alla finestra normale) |
| F11 (Windows) | Schermo intero | Schermo intero |

---

## Problemi noti

- Le **registrazioni** usano una connessione in più verso il fornitore: con gli abbonamenti
  che ne permettono una sola, guardare e registrare insieme non funziona.

---

## Prossimi passi

- Promemoria e registrazioni anche ad app chiusa (oggi servono Vista aperta).
- Samsung TV (Tizen).

## Privacy

Vista non ha server né account e non invia nulla a chi la sviluppa. Dati, preferiti e
credenziali restano sul dispositivo (le credenziali nel portachiavi del sistema), tranne quello
che finisce nel backup sul tuo Google Drive, se lo colleghi. Per
funzionare l'app contatta direttamente, dal dispositivo, questi servizi, che vedono il
tuo indirizzo IP:

- le fonti che aggiungi tu (liste M3U, server Xtream). Molti server usano `http`: in quel caso nome utente e password viaggiano in chiaro;
- [TMDB](https://www.themoviedb.org/), solo se inserisci una tua chiave (che gli viene inviata);
- [epg.lat](https://epg.lat), per la guida TV;
- GitHub (`raw.githubusercontent.com`, `api.github.com`), per i loghi dei canali e, a ogni avvio (e una volta al giorno se resta aperta), per sapere se c'è una nuova versione (che si scarica da `github.com` e `release-assets.githubusercontent.com` solo se premi Aggiorna);
- Google (`oauth2.googleapis.com`, `www.googleapis.com`), solo se colleghi Google Drive per il backup. Vista vede soltanto i file di backup che crea lei ("Backup Vista - …"), non gli altri tuoi file. Nel backup ci sono indirizzi e password delle liste solo se accendi **Salva anche le fonti**: non sono cifrati, quindi chi entra nel tuo account Google può leggerli. Spegnendola, quel backup viene eliminato da Drive; scollegando l'account, invece, resta lì.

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
