# Changelog

Le versioni seguono [Semantic Versioning](https://semver.org/lang/it/). Le date sono quelle di pubblicazione.

## 2.8.0 (non ancora pubblicata)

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
