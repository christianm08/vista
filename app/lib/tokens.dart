// Token di design di Vista.
//
// È l'unico file dell'interfaccia in cui compaiono colori, raggi, spaziature e
// durate: componenti e schermate leggono solo da qui (vedi
// docs/vista-design-brief.md). I timer di logica (orologio, aggiornamento
// delle liste, promemoria) non sono token: restano nel loro codice.

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// Colori. Fondo quasi nero, un solo accento, testo sempre ≥ 4,5:1.
abstract final class VistaColors {
  /// Sfondo di ogni schermata e di ogni pagina (opaco).
  static const background = Color(0xFF0C0D0C);

  /// Barre, celle della guida, pannelli, chip non selezionati.
  static const surface = Color(0xFF161816);

  /// Chip e celle "in onda", pulsanti tonali senza artwork.
  static const surfaceHigh = Color(0xFF1F221F);

  /// Voce o cella a fuoco.
  static const surfaceSelected = Color(0xFF2A2F27);

  /// Scelta attuale: voce di navigazione, di menu, di elenco. È il
  /// "secondary container" di Material 3, ricavato dall'accento: distingue
  /// ciò che è scelto da ciò che è solo a fuoco.
  static const selected = Color(0xFF374223);

  /// Testo e icone sopra [selected] (8:1).
  static const onSelected = Color(0xFFE7F4C2);

  /// Separatori sottili, traccia delle barre su superficie.
  static const outline = Color(0xFF2E322D);

  /// Titoli e testo principale; fondo dei chip selezionati.
  static const text = Color(0xFFF2F3EE);

  /// Trame e descrizioni.
  static const textBody = Color(0xFFD4D7CF);

  /// Metadati, etichette, icone inattive.
  static const textSecondary = Color(0xFFA9ADA4);

  /// Riproduci, avanzamento, linea "adesso", punto "in onda", marchio.
  /// Due o tre presenze per schermata, non di più.
  static const accent = Color(0xFFC8F250);

  /// Testo e icone sopra l'accento.
  static const onAccent = Color(0xFF141A05);

  /// Anello di fuoco.
  static const focusRing = Color(0xFFFFFFFF);

  /// Solo testo e icone degli stati di errore.
  static const error = Color(0xFFFF8A7A);

  /// Pallino della registrazione in corso.
  static const recording = Color(0xFFFF5A5F);

  /// L'unica ombra: sotto l'elemento a fuoco.
  static const focusShadow = Color(0x99000000);

  /// Traccia della barra di avanzamento sopra un'immagine.
  static const trackOnImage = Color(0x47FFFFFF);

  /// Velo leggero sul tocco e sul passaggio del mouse (stato, non decoro).
  static const pressOverlay = Color(0x1FF2F3EE);
  static const hoverOverlay = Color(0x0FF2F3EE);

  static const transparent = Color(0x00000000);

  /// Fondo del video (bande sopra e sotto): nero vero, non il fondo.
  static const video = Color(0xFF000000);
}

/// Veli del backdrop: sfumano l'artwork nel fondo. Il testo sta solo dove il
/// velo copre almeno il 90%.
abstract final class VistaScrims {
  /// Da sinistra: pieno fino al 30%, 92% al 40%, trasparente dal 75%.
  /// Sotto la parte piena non c'è immagine (vedi [imageStart]).
  static const horizontalColors = [
    VistaColors.background,
    VistaColors.background,
    Color(0xEB0C0D0C),
    Color(0x000C0D0C),
  ];
  static const horizontalStops = [0.0, imageStart, 0.4, 0.75];

  /// Quanto si vede lo sfondo sfocato dietro una locandina intera.
  static const ambient = 0.6;

  /// Dove comincia l'immagine del backdrop (frazione della sua larghezza).
  /// Prima c'è solo il fondo: sotto un velo quasi opaco, su Windows, il
  /// motore di disegno lasciava passare una riga di 1 px dell'immagine.
  static const imageStart = 0.3;

  /// Sotto la barra di stato del telefono: le locandine che ci scorrono
  /// dietro non coprono l'ora e le icone.
  static const statusColors = [
    Color(0xF20C0D0C),
    Color(0xE60C0D0C),
    Color(0x000C0D0C),
  ];
  static const statusStops = [0.0, 0.7, 1.0];

  /// Dal basso: pieno sul bordo inferiore, trasparente in alto.
  static const bottomColors = [VistaColors.background, Color(0x000C0D0C)];

  /// Riquadro in evidenza del telefono: il testo sta nella metà bassa, che
  /// è coperta almeno al 92%.
  static const heroColors = [
    VistaColors.background,
    Color(0xEB0C0D0C),
    Color(0x000C0D0C),
  ];
  static const heroStops = [0.0, 0.5, 0.85];

  /// Dettaglio (wide e telefono): maschera che fa svanire il backdrop prima del fondo
  /// dell'intestazione, con una curva morbida (opaco = immagine visibile).
  /// Una maschera e non un velo: sotto un velo quasi pieno, su Windows,
  /// restava visibile la riga dove finisce l'immagine.
  static const detailFadeColors = [
    Color(0x00FFFFFF),
    Color(0x00FFFFFF),
    Color(0x40FFFFFF),
    Color(0xB3FFFFFF),
    Color(0xFFFFFFFF),
  ];
  static const detailFadeStops = [0.0, 0.06, 0.2, 0.36, 0.55];

  /// Multiview: velo sotto il nome del canale, dal basso. Il testo sta
  /// nella parte coperta almeno al 90% (funzionale: il video è sotto).
  static const playerBottomColors = [
    Color(0xF20C0D0C),
    Color(0xE60C0D0C),
    Color(0x000C0D0C),
  ];
  static const playerBottomStops = [0.0, 0.6, 1.0];

  /// Dietro le finestre di dialogo: la pagina resta appena leggibile e la
  /// finestra, su superficie alta, si stacca (funzionale, non decorativo).
  static const dialogBarrier = Color(0xD90C0D0C);

  /// Pannelli e pulsanti sopra il video: il video resta intuibile sotto e il
  /// testo secondario ha contrasto 4,5:1 anche su un'immagine bianca.
  static const onVideo = Color(0xCC0C0D0C);
}

/// Spaziature. Nessun altro valore.
abstract final class VistaSpace {
  static const s4 = 4.0;
  static const s8 = 8.0;
  static const s12 = 12.0;
  static const s16 = 16.0;
  static const s24 = 24.0;
  static const s32 = 32.0;
  static const s48 = 48.0;
  static const s64 = 64.0;
}

/// Raggi: la scala delle forme di Material 3 Expressive. Un riquadro dentro
/// un altro ha il raggio di quello fuori meno il margine (28 − 16 = 12).
abstract final class VistaRadius {
  /// Angoli interni delle voci di un gruppo (elenchi, menu).
  static const inner = 4.0;

  /// Chip, celle della guida, etichette, riquadro del logo del canale.
  static const chip = 8.0;

  /// Voci dentro una finestra o un pannello; pulsante mentre lo si preme.
  static const item = 12.0;

  /// Card, poster, anteprima del canale, angoli esterni di un gruppo,
  /// pulsante acceso.
  static const card = 16.0;

  /// Pannelli, dialoghi, fogli.
  static const panel = 28.0;

  /// Pulsanti, indicatori, barre: forma a pillola.
  static const full = 999.0;
}

/// Opacità fisse.
abstract final class VistaOpacity {
  /// Elemento presente ma spento (canale nascosto).
  static const dim = 0.45;
}

/// Misure dei componenti (dimensioni, non spaziature).
abstract final class VistaSize {
  /// Sotto questa larghezza (e non su TV): layout da telefono.
  static const compactMaxWidth = 700.0;

  /// Da questa larghezza le card crescono (finestre grandi su PC).
  static const largeMinWidth = 1600.0;

  /// Da questa larghezza le schermate di gestione passano a due colonne.
  static const mediumMinWidth = 900.0;

  /// Oltre questa scala del testo di sistema i riquadri a altezza fissa
  /// sbordano: il testo cresce fino qui.
  static const textScaleMax = 1.3;

  /// Indicatore di caricamento: a tutta pagina e dentro un riquadro.
  static const spinner = 48.0;
  static const spinnerSmall = 24.0;

  /// Tela della TV: l'app si disegna larga così e si scala sullo schermo.
  static const tvCanvasWidth = 1280.0;

  /// Quanto spazio lasciare alla tastiera a schermo della TV.
  static const tvKeyboard = 328.0;

  /// Area sicura della TV: 5% per lato.
  static const tvSafeFraction = 0.05;

  // Card 16:9 e poster 2:3: larghezza a riposo per telefono, wide, grande.
  static const wideCardCompact = 220.0;
  static const wideCard = 256.0;
  static const wideCardLarge = 300.0;
  static const posterCompact = 112.0;
  static const poster = 148.0;
  static const posterLarge = 168.0;

  /// Barra di avanzamento: spessore.
  static const progress = 4.0;

  /// Barra del player: zona toccabile, cursore verticale e il suo distacco,
  /// onda della parte vista (ampiezza e lunghezza).
  static const seekTouch = 48.0;
  static const seekHandle = Size(4, 28);
  static const seekGap = 6.0;
  static const seekWave = Size(40, 3);

  /// Icone.
  static const icon = 24.0;
  static const iconSmall = 20.0;
  static const iconLarge = 32.0;

  /// Tratto delle icone, vicino al peso delle etichette.
  static const iconWeight = 500.0;

  /// Bersaglio minimo al tocco.
  static const minTouch = 48.0;

  /// Pulsanti.
  static const button = 56.0;
  static const buttonCompact = 48.0;

  /// Riproduci/Pausa nel player.
  static const playButton = 72.0;
  static const playButtonCompact = 56.0;

  /// Spazio fra le voci di un gruppo.
  static const groupGap = 2.0;

  /// Chip.
  static const chip = 36.0;
  static const chipCompact = 32.0;

  /// Barra laterale: voce, larghezza aperta.
  static const railItemWidth = 56.0;
  static const railItemHeight = 48.0;
  static const railExpanded = 248.0;

  /// Barra in basso del telefono e indicatore della voce attiva.
  static const navBar = 64.0;

  /// Guida: altezza della riga e colonna dei canali.
  static const guideRow = 48.0;
  static const guideChannelColumn = 200.0;

  /// Guida: asse orario, logo e numero nella colonna dei canali, linea
  /// "adesso" e il suo punto sull'asse.
  static const guideRuler = 24.0;
  static const guideLogo = 36.0;
  static const guideNumber = 32.0;
  static const guideNowLine = 2.0;
  static const guideNowDot = 10.0;

  /// Canali sulla TV, che si guarda da lontano: riga della guida e degli
  /// elenchi con il suo spazio sotto, numero e logo. Il riquadro del logo è
  /// più largo che alto, come quasi tutti i loghi: in un quadrato restano
  /// piccoli.
  static const tvChannelRow = 72.0;
  static const tvChannelNumber = 40.0;
  static const tvChannelLogo = 52.0;
  static const tvLogoRatio = 1.6;
  static const tvChannelColumn = 264.0;
  static const tvGuideRuler = 32.0;

  /// Live TV: anteprima del canale a fuoco (wide) e barra del programma.
  static const livePreview = Size(352, 198);
  static const tvLivePreview = Size(336, 189);

  /// Logo nell'anteprima della TV in diretta finché non c'è video.
  static const livePreviewLogo = 112.0;
  static const liveProgress = 220.0;

  /// Player: logo nella barra del programma, elenco rapido dei canali,
  /// pannello delle opzioni, riga dell'elenco, testo dei messaggi.
  static const playerLogo = 56.0;
  static const playerChannelList = 360.0;
  static const tvPlayerChannelList = 460.0;
  static const playerChannelRow = 64.0;
  static const playerChannelLogo = 40.0;

  /// Logo nel riquadro del Multiview che non ha ancora il video.
  static const multiviewLogo = 48.0;

  /// Riga di un canale nelle schermate di gestione: numero e logo.
  static const channelNumber = 40.0;
  static const channelRowLogo = 48.0;
  static const channelHeaderLogo = 88.0;

  /// Colonna delle categorie nella gestione canali (schermi larghi).
  static const categoryColumn = 300.0;

  /// Casella di un logo da scegliere nella modifica del canale.
  static const logoChoice = 96.0;
  static const playerOptions = 400.0;
  static const tvPlayerOptions = 480.0;
  static const playerTypedName = 260.0;

  /// Zona fissa dell'anteprima in Home (wide) e riquadro in evidenza (telefono).
  static const homePreview = 300.0;
  static const tvHomePreview = 308.0;

  /// Altezza della locandina intera quando manca l'immagine orizzontale.
  static const previewPoster = 264.0;
  static const detailPoster = 336.0;
  static const phoneHero = 430.0;

  /// Colonna di testo dell'anteprima: sta dove il velo del backdrop è pieno.
  static const previewText = 560.0;

  /// Backdrop dell'anteprima: frazione della larghezza e dell'altezza
  /// dell'area dei contenuti, ancorato in alto a destra.
  static const backdropWidth = 0.78;
  static const backdropHeight = 0.72;

  /// Marchio nella barra laterale.
  static const railMark = 40.0;

  /// Logo del canale dentro la card 16:9 e, grande, nell'anteprima (i
  /// canali non hanno un backdrop: al suo posto c'è il logo).
  static const channelLogoCard = 72.0;
  static const channelLogoPreview = 200.0;

  /// Dettaglio: colonna di testo e altezza minima dell'intestazione
  /// (frazione dell'altezza dello schermo: sotto si vede la prima riga).
  static const detailText = 620.0;
  static const detailHeader = 0.62;

  /// Larghezza a cui si riduce l'artwork per ricavarne la tinta.
  static const tintSample = 64;

  /// Lato (px) a cui si legge la locandina per lo sfondo sfocato.
  static const ambientSample = 12;

  /// Foto rotonda del cast (larghezza della card): wide e telefono.
  static const castPhoto = 112.0;
  static const castPhotoCompact = 88.0;

  /// Stati vuoto ed errore: icona, forma che la contiene e larghezza massima
  /// del testo.
  static const stateIcon = 48.0;
  static const stateShape = 104.0;
  static const stateText = 480.0;

  /// Film e Serie TV: colonna delle categorie (TV e PC).
  static const catalogSide = 232.0;

  /// Cerca: larghezza massima del campo (telefono e PC).
  static const searchField = 720.0;

  /// Modulo di importazione, schermate a colonna unica.
  static const formWidth = 560.0;

  /// Servizi di streaming: tessera, logo e campo "Filtra".
  static const providerTile = 124.0;
  static const providerTileCompact = 104.0;
  static const providerLogo = 56.0;
  static const filterField = 300.0;

  /// Impostazioni: larghezza massima dell'elenco.
  static const settingsList = 820.0;

  /// Finestre di dialogo: con un campo, strette, elenco che scorre.
  static const dialog = 460.0;
  static const dialogNarrow = 320.0;
  static const dialogList = 360.0;
}

/// Fuoco: scala, anello, ombra.
abstract final class VistaFocus {
  static const cardScale = 1.06;
  static const buttonScale = 1.04;

  /// Anello: spessore costante, distacco dal bordo dell'elemento.
  static const ringWidth = 3.0;
  static const ringGap = 3.0;

  /// Campo di testo a fuoco sul telefono.
  static const fieldLine = 2.0;

  /// Distacco per celle e chip, dove i vicini sono a 4–8 px.
  static const ringGapTight = 2.0;

  /// Voci di un gruppo, a 2 px l'una dall'altra: l'anello sta dentro.
  static const ringInside = -ringWidth;

  static const shadow = BoxShadow(
    color: VistaColors.focusShadow,
    offset: Offset(0, 16),
    blurRadius: 32,
  );
}

/// Motion: molle, durate, curve.
///
/// Le molle sono quelle di Material 3 Expressive: "spatial" per ciò che cambia
/// posto, misura o forma (può superare di poco l'arrivo), mai per colori e
/// opacità.
abstract final class VistaMotion {
  /// Fuoco, pressione, cambio di forma dei componenti.
  static const focusSpring = Springs.expressiveFastSpatial;

  /// Pannelli staccati dal bordo che entrano ed escono.
  static final panelEnter = VistaSpringCurve(
    Springs.expressiveDefaultSpatial,
    panel,
  );
  static const panel = Duration(milliseconds: 450);

  /// Quanto resta premuta una voce scelta col telecomando.
  static const pressHold = Duration(milliseconds: 120);

  /// Un'onda della barra del player.
  static const wave = Duration(seconds: 1);

  /// Comparsa dell'anello (solo opacità).
  static const focusRingFade = Duration(milliseconds: 150);
  static const focusRingCurve = Easing.standard;

  /// Testo dell'anteprima che cambia col fuoco.
  static const textFade = Duration(milliseconds: 150);

  /// Backdrop: attesa dopo che il fuoco si è fermato, poi dissolvenza.
  static const backdropDelay = Duration(milliseconds: 150);
  static const backdropFade = Duration(milliseconds: 300);

  /// Cambio di pagina: dissolvenza con scorrimento breve.
  static const page = Duration(milliseconds: 250);
  static const pageSlide = 24.0;

  /// Parte della transizione in cui esce la pagina vecchia (dissolvenza
  /// "attraverso": le due pagine non si vedono mai insieme).
  static const pageExitFraction = 0.35;

  /// Gesto Indietro di Android: quanto si stringe la pagina che va via, di
  /// quanto si scosta (parte del lato, meno il margine dal bordo) e quanto è
  /// spenta all'inizio quella sotto.
  static const backScale = 0.9;
  static const backShift = 0.05;
  static const backMargin = 8.0;
  static const backDim = 0.6;

  /// Poster → dettaglio.
  static const sharedElement = Duration(milliseconds: 350);

  /// Scorrimento delle righe verso la posizione agganciata e della pagina.
  static const rowScroll = Duration(milliseconds: 250);
  static const pageScroll = Duration(milliseconds: 300);

  /// Apertura della barra laterale (solo ritaglio e opacità).
  static const railReveal = Duration(milliseconds: 200);

  /// Arrivo della tinta presa dall'artwork.
  static const tint = Duration(milliseconds: 300);

  /// Animazioni ridotte: restano solo dissolvenze brevi.
  static const reducedFade = Duration(milliseconds: 150);

  /// Overlay del player e messaggi brevi.
  static const overlayAutoHide = Duration(seconds: 4);

  /// Comparsa e uscita di overlay e pannelli del player (solo opacità e
  /// spostamento).
  static const overlayFade = Duration(milliseconds: 200);

  /// Cerca: attesa dopo l'ultimo tasto prima di cercare.
  static const searchDebounce = Duration(milliseconds: 250);
  static const toast = Duration(seconds: 2);
  static const stats = Duration(seconds: 1);

  /// Avvisi che chiedono di essere letti (spazio finito, registrazione saltata).
  static const toastLong = Duration(seconds: 8);

  static const enter = Easing.emphasizedDecelerate;
  static const exit = Easing.emphasizedAccelerate;
  static const standard = Easing.standard;

  /// Dissolvenza di overlay e pannelli (AnimatedOpacity).
  static const overlayCurve = Easing.standard;

  /// `true` se il sistema chiede di ridurre le animazioni.
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// [d] normalmente, una dissolvenza breve con le animazioni ridotte.
  static Duration fade(BuildContext context, Duration d) =>
      reduced(context) ? reducedFade : d;
}

/// Una molla come curva, per le animazioni a durata fissa ([AnimatedSlide]…).
class VistaSpringCurve extends Curve {
  VistaSpringCurve(SpringDescription spring, Duration duration)
    : _seconds = duration.inMicroseconds / Duration.microsecondsPerSecond,
      _simulation = SpringSimulation(spring, 0, 1, 0);

  final double _seconds;
  final SpringSimulation _simulation;

  @override
  double transformInternal(double t) => _simulation.x(t * _seconds);
}

/// Uno stile di testo, come numeri: font, corpo, interlinea in punti.
class VistaTextSpec {
  const VistaTextSpec(
    this.family,
    this.size,
    this.lineHeight,
    this.weight, {
    this.tracking = 0,
  });

  final String family;
  final double size;
  final double lineHeight;
  final FontWeight weight;
  final double tracking;
}

/// Scala tipografica per un formato (wide o telefono).
class VistaTypeScale {
  const VistaTypeScale({
    required this.hero,
    required this.feature,
    required this.page,
    required this.rowTitle,
    required this.button,
    required this.cardTitle,
    required this.body,
    required this.label,
    required this.meta,
    required this.minimum,
  });

  /// Titolo hero (displayMedium).
  final VistaTextSpec hero;

  /// In evidenza: programma nell'anteprima Live (headlineLarge).
  final VistaTextSpec feature;

  /// Titolo pagina (headlineSmall).
  final VistaTextSpec page;

  /// Titolo riga (titleLarge).
  final VistaTextSpec rowTitle;

  /// Testo dei pulsanti (titleMedium).
  final VistaTextSpec button;

  /// Titolo sotto poster ed episodi (titleSmall).
  final VistaTextSpec cardTitle;

  /// Corpo (bodyLarge, bodyMedium).
  final VistaTextSpec body;

  /// Etichetta: chip, voci di menu (labelLarge).
  final VistaTextSpec label;

  /// Metadati (bodySmall, labelMedium).
  final VistaTextSpec meta;

  /// Etichette della barra in basso e "IN ONDA" (labelSmall).
  final VistaTextSpec minimum;
}

abstract final class VistaType {
  static const display = 'Bricolage Grotesque';
  static const text = 'Instrument Sans';

  /// Tracking delle righe in maiuscolo (sopratitoli).
  static const capsTracking = 0.4;

  /// Misure riferite alla tela TV 1280×720; valgono anche per PC e tablet.
  static const wide = VistaTypeScale(
    hero: VistaTextSpec(display, 68, 68, FontWeight.w700, tracking: -1.5),
    feature: VistaTextSpec(display, 36, 40, FontWeight.w700, tracking: -0.6),
    page: VistaTextSpec(display, 28, 34, FontWeight.w600, tracking: -0.4),
    rowTitle: VistaTextSpec(text, 20, 28, FontWeight.w600),
    button: VistaTextSpec(text, 16, 24, FontWeight.w600),
    cardTitle: VistaTextSpec(text, 15, 20, FontWeight.w600),
    body: VistaTextSpec(text, 17, 26, FontWeight.w400),
    label: VistaTextSpec(text, 14, 20, FontWeight.w500),
    meta: VistaTextSpec(text, 13, 18, FontWeight.w500),
    minimum: VistaTextSpec(text, 12, 16, FontWeight.w600, tracking: 0.4),
  );

  /// La TV si guarda da lontano: il testo piccolo è più grande.
  static const tv = VistaTypeScale(
    hero: VistaTextSpec(display, 68, 68, FontWeight.w700, tracking: -1.5),
    feature: VistaTextSpec(display, 36, 40, FontWeight.w700, tracking: -0.6),
    page: VistaTextSpec(display, 28, 34, FontWeight.w600, tracking: -0.4),
    rowTitle: VistaTextSpec(text, 22, 28, FontWeight.w600),
    button: VistaTextSpec(text, 18, 24, FontWeight.w600),
    cardTitle: VistaTextSpec(text, 17, 22, FontWeight.w600),
    body: VistaTextSpec(text, 19, 26, FontWeight.w400),
    label: VistaTextSpec(text, 17, 22, FontWeight.w500),
    meta: VistaTextSpec(text, 16, 20, FontWeight.w500),
    minimum: VistaTextSpec(text, 14, 18, FontWeight.w600, tracking: 0.4),
  );

  static const compact = VistaTypeScale(
    hero: VistaTextSpec(display, 40, 42, FontWeight.w700, tracking: -1),
    feature: VistaTextSpec(display, 28, 34, FontWeight.w700, tracking: -0.6),
    page: VistaTextSpec(display, 28, 34, FontWeight.w600, tracking: -0.4),
    rowTitle: VistaTextSpec(text, 18, 26, FontWeight.w600),
    button: VistaTextSpec(text, 15, 22, FontWeight.w600),
    cardTitle: VistaTextSpec(text, 14, 20, FontWeight.w600),
    body: VistaTextSpec(text, 15, 22, FontWeight.w400),
    label: VistaTextSpec(text, 14, 20, FontWeight.w500),
    meta: VistaTextSpec(text, 13, 18, FontWeight.w500),
    minimum: VistaTextSpec(text, 12, 16, FontWeight.w600, tracking: 0.4),
  );

  /// Peso forte per i titoli delle celle della guida.
  static const strong = FontWeight.w600;
}
