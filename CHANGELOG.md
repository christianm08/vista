# Changelog

Le versioni seguono [Semantic Versioning](https://semver.org/lang/it/). Le date sono quelle di pubblicazione.

## 3.1.0 (dicembre 2026)

Una versione per la TV: guida e loghi più grandi, comandi e tastiera che rispondono come devono al telecomando, video e audio più regolari, Multiview molto più leggero. Sul telefono arriva l'animazione del gesto Indietro.

### Android TV
- **Guida più grande**: righe, loghi e nomi dei canali, nella guida, nell'elenco del player e nel Multiview. In tutta l'app i testi piccoli sono cresciuti.
- **OK apre i comandi del player**, pronti da usare. L'elenco dei canali si apre con **Sinistra**.
- **Tastiera a schermo**: su alcune TV non riceveva il telecomando, e non si poteva scrivere. Ora risponde, si riapre con OK dopo averla chiusa e non copre più il campo in cui si scrive.

### Video e audio sulla TV
- **Frequenza dello schermo**: resta quella del video anche quando si aprono i comandi. Prima poteva tornare a quella normale, e il video scattava.
- **Multiview e anteprima della guida** usano il player nativo: i video vanno diretti allo schermo e l'interfaccia non si ridisegna più a ogni fotogramma.
- **Audio**: più dati pronti prima di partire e durante il video, così un rallentamento della rete o della TV non lo taglia. Un canale può metterci un attimo in più ad aprirsi.
- Nelle dirette il video non accelera più per recuperare il ritardo.
- **Informazioni sul video**: ci sono anche la frequenza chiesta allo schermo, i cambi di frequenza, quante volte il buffer si è svuotato e quante volte l'audio si è interrotto.

### Telefono
- **Gesto Indietro animato**: da Android 14, mentre trascini vedi già la schermata a cui torni; se ci ripensi, resti dov'eri.
- Dalla Home un solo gesto porta fuori dall'app, perché Android ti mostra prima dove stai andando. Sulla TV, sui tablet e fino ad Android 13 si preme ancora due volte.

### Ovunque
- **Tastiera del PC**: nel player Invio apre i comandi e la freccia sinistra l'elenco dei canali, come sul telecomando.
- Se i dati non arrivano più, il player dei canali mostra che sta caricando invece di restare fermo sull'ultima immagine.
- Liste e guide si aggiornano quando non stai guardando niente, e dopo sei ore comunque.
- La barra del player si chiude da sola anche se il telecomando o la tastiera sono fermi su un pulsante.
- Se un canale non parte, OK su **Riprova** riprova. Prima apriva l'elenco dei canali.

### Da sapere
- Video e audio sulla TV sono stati provati con un emulatore, che ha solo uno schermo a 60 Hz: su una TV vera l'effetto può essere diverso. Se un video dà problemi, dal menu del player si possono spegnere **Player nativo** e **Adatta la frequenza dello schermo**.

## 3.0.0 (dicembre 2026)

La versione più grande da quando Vista è pubblica: interfaccia rifatta, un player nativo per Android TV, canali che partono molto prima su telefono e Windows, e un vero programma di installazione per Windows. Si installa sopra quella che hai: liste, preferiti, PIN, avanzamento e registrazioni restano.

### Installazione e aggiornamenti
- **Programma di installazione per Windows**: mette Vista nel menu Start e, se vuoi, sul desktop; si toglie dalle Impostazioni di Windows. Non chiede i permessi di amministratore e non serve più installare Microsoft Visual C++ a parte.
- **Aggiornamento più chiaro**: la finestra conta i MB scaricati, l'installazione mostra l'avanzamento, poi Vista si riapre e conferma la nuova versione.
- Su Windows, se un altro programma tiene occupato un file di Vista, l'aggiornamento si ferma prima di cambiare qualcosa e riapre la versione di prima.
- Su Android, dal prossimo aggiornamento si scarica solo il file adatto al processore, molto più piccolo.
- Lo **zip** per Windows resta, per chi non vuole installare niente, e continua ad aggiornarsi dall'app.

### Nuovo aspetto
- Tutta l'app segue **Material 3 Expressive**: pulsanti che cambiano forma quando si premono, elenchi a gruppi, finestre, menu e barre dei player ridisegnati, movimenti a molla.
- **Icone nuove** (Material Symbols), le stesse ovunque, anche dove prima c'erano simboli di testo.
- **Menu del player** più corto: flusso, qualità, audio, sottotitoli e immagine sono una voce ciascuno, col valore attuale.
- I titoli che hanno solo la locandina la mostrano intera, sui suoi colori, invece di ingrandirla.

### Riproduzione
- **Android TV, player nativo**: il video va diretto allo schermo, e la frequenza dello schermo si adatta a quella del video per togliere i microscatti. Se un video non parte, Vista passa da sola al player di prima. Entrambe le cose si spengono dal menu del player.
- **Telefono e Windows, canali più veloci**: se un canale ha più qualità, si apre solo quella che serve. In una prova Rai 1 si è aperta in 4 secondi invece di 12 su un PC, e in 3 invece di 7 nell'emulatore di un telefono. Un canale con 24 qualità, che prima non partiva mai, si apre in 3 secondi sul PC e in 4 sull'emulatore.
- **Qualità video** su telefono e Windows: quella scelta nel menu resta cambiando canale, finché non esci dal player.
- **Timer di spegnimento** nel menu dei player, da 15 minuti a 2 ore. Un minuto prima Vista chiede se stai ancora guardando, poi chiude il video.
- **Informazioni sul video** nel menu: risoluzione, decodifica, fotogrammi persi e buffer, per capire perché un canale scatta.
- Se un canale o un film non parte, la schermata lo dice e propone **Riprova**; per i canali anche **Altri flussi** e **Altri canali**.

### Film e serie
- **Altri in…**: nella pagina di un film o di una serie, i titoli della stessa categoria. Funziona anche senza TMDB.

### Velocità e spazio
- **Avvio**: con una lista di 15.000 canali e 30.000 film, su un PC il catalogo è pronto in 0,2 secondi invece di 1,2 e la guida in 0,7 invece di 2,6.
- **Spazio**: liste e guide si salvano compresse. Nella stessa prova occupano 13 MB invece di 36.
- Le locandine di TMDB si scaricano della misura che serve, e la cache delle immagini si ferma a 120 MB invece di 300. I video non scrivono più la cache sul disco.
- Sui dispositivi con poca memoria Vista usa buffer e immagini più piccoli.
- I loghi che il server non ha non si richiedono più a ogni scorrimento.

### Correzioni
- **Windows**: una sola Vista aperta alla volta. Avviandola di nuovo torna davanti la finestra che c'è già; due insieme si sovrascrivevano i dati.
- **Windows**: chiudendo la finestra si salvano anche le modifiche degli ultimi secondi, che potevano andare perse.
- **Telecomando**: a fine riga Destra non salta più su un'altra riga.
- **Telefono e tablet con una tastiera**: niente più bordo colorato di Android attorno all'app.

### Da sapere
- Su telefono e Android TV questa versione è stata provata solo con gli emulatori. Se il player nativo della TV dà problemi, si spegne da menu del player › Player nativo.
- L'installer non è firmato: al primo avvio Windows può mostrare un avviso. Si prosegue con Ulteriori informazioni › Esegui comunque.
- Chi usa lo zip e preferisce l'installer lo avvia una volta: i dati sono gli stessi. Se la installi in un'altra cartella, quella vecchia si può cancellare.
- Su telefono e Windows, nei canali con più qualità non ci sono più i sottotitoli separati del flusso. Il menu Qualità compare solo se il canale dichiara le risoluzioni.

## 2.8.0 (dicembre 2026)

### Novità
- Quando esce una nuova versione, all'avvio si apre una **finestra con le novità** e il pulsante **Aggiorna**, al posto dell'avviso in basso. Si apre una volta per versione e mai sopra un video; poi resta in Impostazioni › Informazioni.

## 2.7.1 (dicembre 2026)

### Migliorato
- Vista controlla se c'è una nuova versione **a ogni avvio**, non più una volta al giorno.

## 2.7.0 (dicembre 2026)

### Novità
- **Aggiornamento da dentro l'app**: quando esce una nuova versione, in Impostazioni › Informazioni si scarica e si installa con un pulsante, anche dalla TV. Vista controlla l'impronta del file prima di installarlo. Su Android il sistema chiede conferma; su Windows l'app si chiude e si riapre aggiornata, e se qualcosa va storto resta la versione di prima.

### Da sapere
- Dalla 2.6.0 a questa versione si passa ancora scaricando il file a mano.

## 2.6.0 (dicembre 2026)

### Novità
- **Programmi passati** (catch-up): sui canali che il fornitore permette di rivedere, nella guida Sinistra va indietro nel tempo e OK apre il programma. Si arriva fino a 7 giorni, se la guida del fornitore li contiene (epg.lat parte dal giorno prima). Nel menu del canale c'è l'elenco **Programmi passati**; nel menu del player **Ricomincia** riparte dall'inizio di quello in onda. Account Xtream e liste M3U con `catchup`.
- **Backup automatico su Google Drive**, una volta al giorno, in un file "Backup Vista" per ogni dispositivo. Vista non vede gli altri file. L'account si collega con un codice, anche dalla TV. Chi compila Vista da sé deve usare le proprie chiavi Google (vedi README).
- **PIN su film e serie**, per categoria. I titoli protetti spariscono da Home, ricerca e "Continua a guardare" finché non si inserisce il PIN, che si richiede ogni volta che si torna nell'app.
- **Lingua preferita** per audio e sottotitoli, **velocità** di riproduzione per film e serie, **episodio successivo e precedente** nel menu del player.
- "Continua a guardare" propone l'**episodio dopo** quando ne finisci uno; le registrazioni ricordano dove eri arrivato.
- Scadenza e numero di connessioni degli account Xtream in Impostazioni, con un avviso negli ultimi 7 giorni.
- Avviso quando esce una nuova versione di Vista.

### Correzioni
- **Telefono**: niente più audio doppio né Home sopra o dietro il video, e le barre di Android restano nascoste durante la riproduzione.
- **TV**: il tasto Indietro del Multiview si raggiunge col telecomando.
- Le dirette ripartono da sole quando il server chiude il flusso e quando si torna nell'app.
- Un film interrotto dalla rete non viene più segnato come visto: si riprende dal punto giusto.
- La guida TV si aggiorna anche con l'app sempre aperta, e dopo aver rinominato un canale.
- Le registrazioni riprovano fino all'orario di fine se il canale non parte o cade.
- Una lista salvata male viene riscaricata, senza bloccare l'avvio.
- Lo user-agent personalizzato vale per tutti i flussi della lista; si leggono anche `#EXTGRP` e `#EXTVLCOPT`, e i nomi con le virgole.
- PIN: rinominare una categoria protetta, spostare un canale o registrarlo non toglie più la protezione.

### Privacy
- I film e gli episodi M3U si salvano con un'impronta e non più con l'indirizzo, che può contenere la password: nei backup non ci sono indirizzi delle liste.

### Da sapere
- I preferiti e l'avanzamento di canali e serie M3U **con una virgola nel nome** possono andare persi: prima il nome veniva letto a metà.
- Le registrazioni fatte prima di questa versione non sono collegate al loro canale, quindi il PIN non le protegge.

## 2.5.1 (dicembre 2026)

Solo la build di release; nessuna funzione cambia rispetto alla 2.5.0.

### Release
- APK firmato con una chiave di release e ridotto da 94 a 57 MB: solo ARM a 64 e 32 bit (gli emulatori x86 non sono più supportati), codice offuscato e ridotto (R8).
- Build Windows con codice offuscato. Nessuna chiave TMDB, nessuna galleria dei componenti né opzioni di sviluppo nei file pubblicati.

## 2.5.0 (dicembre 2026)

Rifinitura dell'interfaccia, navigazione con le frecce e velocità. Nessuna funzione tolta.

### Navigazione col telecomando e la tastiera
- Entrando in una riga da un elemento largo (per esempio dal campo di ricerca) il fuoco va sull'ultimo elemento visto, o sul primo visibile, non più su una card a metà riga.
- Corretta la cronologia direzionale di Flutter, che a volte lasciava il fuoco fermo o lo mandava su una card sbagliata dopo Giù, Destra, Su.
- Le pagine con liste lunghe (modifica canale e simili) scorrono da sole fino all'elemento a fuoco, con lo spazio per l'anello.
- Il campo di ricerca cede il fuoco con Destra e Sinistra a inizio e fine testo.
- Tasto **Indietro** in tutte le sottopagine: aggiunto in Gestione canali (elenco, modifica canale, selettori). Su TV resta il tasto del telecomando.

### Aspetto
- Un solo sistema di componenti: `VistaFocusable`, `VistaButton`, `VistaIconButton`, `VistaChip`, `VistaChoice` al posto dei pulsanti grezzi e di `FocusCard`.
- Spaziature, raggi, colori e durate sempre da `tokens.dart`, anche nella finestra del PIN, nel badge REC e nelle ultime schermate rimaste. Nuovo colore `recording`.
- Font Bricolage Grotesque e Instrument Sans incorporati nell'app: niente scaricamento al primo avvio.
- Transizioni più coerenti: categorie che seguono il fuoco, pannello opzioni che non si svuota uscendo, sfondo senza calo di luminosità.
- Testi uniformi: "Togli" e "Elimina", "La mia lista", "TV in diretta", plurali corretti; avvisi con lo stesso componente in tutta l'app.
- Stati vuoto, caricamento ed errore (con "Riprova") uguali ovunque.

### Velocità
- Avvio più rapido: indice dei loghi dopo il primo fotogramma, cache lette in un isolate, fonti caricate in parallelo.
- La guida TV non viene rianalizzata quando si nasconde o si rinomina un canale; l'indice della guida si calcola in un isolate.
- Meno ridisegni: un solo aggiornamento dei fuochi per fotogramma, il player non si ricostruisce a ogni cambio canale, il player film ridisegna solo la barra ogni secondo, righe della guida isolate.

### Codice
- `channel_settings_screen.dart` diviso in quattro file senza cambiare il comportamento.
- Nuovi test su navigazione tra righe, scorrimento, campo di ricerca e pannello opzioni.

## 2.0.0 (novembre 2026)

- Nuovo aspetto: superfici scure piene, un solo colore d'accento, titoli in Bricolage Grotesque e testo in Instrument Sans.
- Fuoco del telecomando chiaro ovunque, barra laterale a icone che su TV spinge il contenuto.
- Home, Film e Serie, Scopri, Ricerca, Impostazioni, TV in diretta e schede dei titoli ridisegnati.
- Gestisci canali: canale della guida TV scelto a mano, selezione multipla più comoda.

## 1.0.0 (novembre 2026)

Prima versione pubblica: liste M3U e Xtream, guida TV, player, film e serie, servizi di streaming.
