# Changelog

Le versioni seguono [Semantic Versioning](https://semver.org/lang/it/). Le date sono quelle di pubblicazione.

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
