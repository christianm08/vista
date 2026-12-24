import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'back_gesture.dart';
import 'data/image_cache.dart';
import 'icons.dart';
import 'tokens.dart';

export 'icons.dart';
export 'tokens.dart';

/// Che dispositivo è: decide forma della navigazione e dimensioni.
abstract final class Device {
  static const _channel = MethodChannel('vista/device');
  static const _keyboard = MethodChannel('vista/keyboard');

  /// Android TV / Google TV (telecomando, niente touch).
  static bool isTv = false;

  static int memoryMb = 0;

  /// Versione di Android (livello API).
  static int sdk = 0;

  /// Android fa vedere dove porta il gesto Indietro mentre lo si fa.
  static bool get previewsBack => !isTv && sdk >= 34;

  static int get imageMemory =>
      switch (memoryMb) {
        0 => 192,
        < 1300 => 40,
        < 2300 => 64,
        < 3400 => 96,
        < 4600 => 128,
        _ => 192,
      } <<
      20;

  /// Telefono Android: lato corto sotto i 600 dp (tablet e TV esclusi).
  static bool isPhoneSize(Size size) =>
      defaultTargetPlatform == TargetPlatform.android &&
      !isTv &&
      size.shortestSide < 600;

  static Future<void> init() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      isTv = await _channel.invokeMethod<bool>('isTv') ?? false;
      if (isTv) {
        _keyboard.setMethodCallHandler(
          (call) async => keyboard.value = call.arguments == true,
        );
      }
      final info = await _channel.invokeMapMethod<String, Object?>('hardware');
      memoryMb = info?['memory'] as int? ?? 0;
      sdk = info?['sdk'] as int? ?? 0;
    } on PlatformException {
      isTv = false;
    } on MissingPluginException {
      isTv = false;
    }
  }

  /// La tastiera a schermo della TV è aperta.
  static final keyboard = ValueNotifier(false);

  /// Dice ad Android se si sta scrivendo: senza, sulle TV con poca memoria la
  /// tastiera non riceve il telecomando (vedi `TvKeyboard` in MainActivity.kt).
  static void typing(bool on) {
    if (isTv) _keyboard.invokeMethod<void>('typing', on).ignore();
  }
}

/// Misure che dipendono da dispositivo e larghezza della finestra.
class VistaLayout {
  VistaLayout._(this.width, this.height, this._textScaler, this._statusBar);

  factory VistaLayout.of(BuildContext context) {
    final s = MediaQuery.sizeOf(context);
    return VistaLayout._(
      s.width,
      s.height,
      MediaQuery.textScalerOf(context),
      // Non cambia quando si apre la tastiera, a differenza di `padding`.
      MediaQuery.viewPaddingOf(context).top,
    );
  }

  final TextScaler _textScaler;
  final double _statusBar;

  final double width;
  final double height;

  /// Telefono (o finestra stretta): barra in basso, una colonna. Un telefono
  /// resta tale anche ruotato: aprendo il player in orizzontale la sezione
  /// sotto non deve diventare quella larga, con l'anteprima che suona.
  bool get compact =>
      narrow || (!tv && Device.isPhoneSize(Size(width, height)));

  /// Finestra stretta adesso, qualunque sia il dispositivo (per i player).
  bool get narrow => width < VistaSize.compactMaxWidth && !tv;

  /// Interfaccia da telecomando (Android TV). Le misure sono quelle del PC:
  /// su TV l'app si disegna su una tela larga come una finestra ([TvCanvas]).
  bool get tv => Device.isTv;

  bool get _large => !compact && width >= VistaSize.largeMinWidth;

  /// Area sicura: 5% per lato su TV, niente altrove.
  EdgeInsets get safe => tv
      ? EdgeInsets.symmetric(
          horizontal: width * VistaSize.tvSafeFraction,
          vertical: height * VistaSize.tvSafeFraction,
        )
      : EdgeInsets.zero;

  /// Margine laterale del contenuto.
  double get gutter => compact ? VistaSpace.s16 : VistaSpace.s32;

  /// Dal bordo alto al titolo di una pagina: sotto la barra di stato sul
  /// telefono, dentro l'area sicura sulla TV.
  double get pageTop =>
      compact ? _statusBar + VistaSpace.s8 : math.max(safe.top, VistaSpace.s32);

  /// Margini di una pagina aperta sopra le sezioni, senza barra laterale
  /// accanto. Con [maxWidth] il contenuto è una colonna al centro.
  EdgeInsets page({double maxWidth = double.infinity}) {
    final side = math.max(
      compact ? VistaSpace.s16 : VistaSpace.s48,
      (width - maxWidth) / 2,
    );
    return EdgeInsets.fromLTRB(side, pageTop, side, VistaSpace.s48);
  }

  /// Spazio tra le card di una riga.
  double get rowSpacing => compact ? VistaSpace.s12 : VistaSpace.s16;

  /// Spazio riservato sopra e sotto le card di una riga: più grande di quanto
  /// la card a fuoco sporge (ingrandimento + anello).
  double get rowReserve => compact ? VistaSpace.s12 : VistaSpace.s16;

  /// Spazio tra una riga e la successiva.
  double get rowGap => compact ? VistaSpace.s24 : VistaSpace.s32;

  /// Larghezza delle locandine 2:3 nelle righe orizzontali.
  double get posterWidth => compact
      ? VistaSize.posterCompact
      : (_large ? VistaSize.posterLarge : VistaSize.poster);

  /// Larghezza delle schede 16:9 (continua a guardare, canali, episodi).
  double get wideCardWidth => compact
      ? VistaSize.wideCardCompact
      : (_large ? VistaSize.wideCardLarge : VistaSize.wideCard);

  /// Rientro delle voci della barra laterale. Su TV è il margine dei
  /// contenuti, non l'area sicura del 5%: con quella il vuoto a sinistra era
  /// troppo (scelta dell'utente). Le TV di oggi non tagliano i bordi; su una
  /// che lo fa le icone resterebbero comunque intere (anello a 26 punti).
  double get railInset => tv ? VistaSpace.s32 : VistaSpace.s16;

  /// Barra laterale chiusa.
  double get railWidth => railInset + VistaSize.railItemWidth + VistaSpace.s16;

  /// Dove inizia l'area dei contenuti accanto alla barra laterale chiusa
  /// (testo e card stanno più in là, di [gutter]).
  double get contentLeft => railWidth;

  double get buttonHeight =>
      compact ? VistaSize.buttonCompact : VistaSize.button;

  double get chipHeight => compact ? VistaSize.chipCompact : VistaSize.chip;

  /// Spazio fra immagine e testo nelle card.
  double get cardTextGap => compact ? VistaSpace.s8 : VistaSpace.s12;

  VistaTypeScale get type =>
      compact ? VistaType.compact : (tv ? VistaType.tv : VistaType.wide);

  /// Riga, numero e logo di un canale negli elenchi (player, Multiview).
  double get channelRow =>
      tv ? VistaSize.tvChannelRow : VistaSize.playerChannelRow;
  double get channelNumber =>
      tv ? VistaSize.tvChannelNumber : VistaSize.guideNumber;
  double get channelLogo =>
      tv ? VistaSize.tvChannelLogo : VistaSize.playerChannelLogo;

  /// Altezza del testo sotto una card: titolo e metadati, alla grandezza
  /// scelta nel sistema.
  double get cardTextHeight =>
      cardTextGap +
      _lineHeight(type.cardTitle) +
      VistaSpace.s4 +
      _lineHeight(type.meta);

  double _lineHeight(VistaTextSpec s) =>
      (s.lineHeight * _textScaler.scale(s.size) / s.size).ceilToDouble();
}

/// Su TV l'interfaccia si disegna su una tela larga [width] punti, come una
/// finestra del PC, e si scala sullo schermo: così TV e Windows hanno la
/// stessa impaginazione. Su PC e telefono non fa niente.
class TvCanvas extends StatelessWidget {
  const TvCanvas({super.key, required this.child});

  static const width = VistaSize.tvCanvasWidth;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!Device.isTv) return child;
    final mq = MediaQuery.of(context);
    final screen = mq.size;
    if (screen.width <= 0 || screen.height <= 0) return child;
    final scale = screen.width / width;
    final size = Size(width, screen.height / scale);
    return FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(
        size: size,
        child: ValueListenableBuilder(
          valueListenable: Device.keyboard,
          builder: (context, keyboard, child) => MediaQuery(
            data: mq.copyWith(
              size: size,
              devicePixelRatio: mq.devicePixelRatio * scale,
              padding: mq.padding / scale,
              viewPadding: mq.viewPadding / scale,
              // La tastiera della TV copre la pagina senza dire quanto è alta.
              viewInsets: keyboard && mq.viewInsets.bottom == 0
                  ? const EdgeInsets.only(bottom: VistaSize.tvKeyboard)
                  : mq.viewInsets / scale,
            ),
            child: child!,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Scorrimento col trascinamento anche col mouse (righe orizzontali su PC).
class VistaScrollBehavior extends MaterialScrollBehavior {
  const VistaScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}

/// Titolo di una riga o sezione.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleLarge,
    );
  }
}

/// Metadati su una riga separati da "·" (anno · genere · durata).
String metaLine(Iterable<String?> parts) =>
    parts.where((p) => p != null && p.trim().isNotEmpty).join(metaSeparator);

const metaSeparator = '  ·  ';

String plural(int n, String one, String many) => n == 1 ? '1 $one' : '$n $many';

/// Numero coi decimali all'italiana: "7,5".
String decimal(num v, [int digits = 1]) =>
    v.toStringAsFixed(digits).replaceAll('.', ',');

/// Spazio occupato: "840 KB", "12,3 MB", "7,5 GB".
String fileSize(int bytes) => switch (bytes / 1024) {
  final kb when kb < 1024 => '${kb.round()} KB',
  final kb when kb < 1024 * 1024 => '${decimal(kb / 1024)} MB',
  final kb => '${decimal(kb / (1024 * 1024))} GB',
};

/// Durata leggibile: "1 h 45 min", "45 min".
String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Immagine di rete con segnaposto e ridimensionamento in decodifica
/// (le locandine originali pesano anche 1-2 MB: sui box TV sono troppo).
///
/// Le immagini restano anche su disco ([CachedNetImage]): tornando su una
/// schermata non si riscaricano. [placeholder] si vede durante il
/// caricamento; [fallback] (se c'è) quando l'immagine manca o non si carica.
class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.alignment = Alignment.center,
    this.cacheWidth,
    this.placeholder,
    this.fallback,
  });

  final String url;
  final Alignment alignment;
  final int? cacheWidth;
  final Widget? placeholder;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final ph = placeholder ?? const ColoredBox(color: VistaColors.surface);
    final missing = fallback ?? ph;
    if (url.isEmpty ||
        !(url.startsWith('http://') || url.startsWith('https://'))) {
      return missing;
    }
    return Image(
      image: ResizeImage.resizeIfNeeded(
        cacheWidth,
        null,
        CachedNetImage.sized(url, cacheWidth),
      ),
      fit: BoxFit.cover,
      alignment: alignment,
      gaplessPlayback: true,
      filterQuality: FilterQuality.low,
      errorBuilder: (_, _, _) => missing,
      frameBuilder: (_, child, frame, sync) =>
          sync || frame != null ? child : ph,
    );
  }
}

// ===== Tema ==================================================================

TextStyle _style(VistaTextSpec s, Color color) => TextStyle(
  fontFamily: s.family,
  fontSize: s.size,
  height: s.lineHeight / s.size,
  fontWeight: s.weight,
  letterSpacing: s.tracking,
  color: color,
);

/// TextTheme M3 dalla scala di Vista: ogni slot ha un ruolo, così nessuno
/// stile Material predefinito resta visibile.
TextTheme vistaTextTheme(VistaTypeScale s) {
  const fg = VistaColors.text;
  const muted = VistaColors.textSecondary;
  return TextTheme(
    displayLarge: _style(s.hero, fg),
    displayMedium: _style(s.hero, fg),
    displaySmall: _style(s.feature, fg),
    headlineLarge: _style(s.feature, fg),
    headlineMedium: _style(s.page, fg),
    headlineSmall: _style(s.page, fg),
    titleLarge: _style(s.rowTitle, fg),
    titleMedium: _style(s.button, fg),
    titleSmall: _style(s.cardTitle, fg),
    bodyLarge: _style(s.body, fg),
    bodyMedium: _style(s.body, fg),
    bodySmall: _style(s.meta, muted),
    labelLarge: _style(s.label, fg),
    labelMedium: _style(s.meta, muted),
    labelSmall: _style(s.minimum, fg),
  );
}

/// Tema per il formato wide (TV, PC, tablet) o telefono ([compact]).
/// Bordo di un campo a fuoco: l'anello bianco per telecomando e tastiera; sul
/// telefono, dove si vede già il cursore, un filo.
BorderSide vistaFieldFocus({required bool compact}) => compact
    ? const BorderSide(
        color: VistaColors.textSecondary,
        width: VistaFocus.fieldLine,
      )
    : const BorderSide(
        color: VistaColors.focusRing,
        width: VistaFocus.ringWidth,
      );

ThemeData buildVistaTheme({bool compact = false}) {
  final scale = compact
      ? VistaType.compact
      : (Device.isTv ? VistaType.tv : VistaType.wide);
  final text = vistaTextTheme(scale);
  final buttonHeight = compact ? VistaSize.buttonCompact : VistaSize.button;
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: VistaColors.accent,
    onPrimary: VistaColors.onAccent,
    primaryContainer: VistaColors.surfaceSelected,
    onPrimaryContainer: VistaColors.text,
    secondary: VistaColors.text,
    onSecondary: VistaColors.background,
    secondaryContainer: VistaColors.selected,
    onSecondaryContainer: VistaColors.onSelected,
    tertiary: VistaColors.text,
    onTertiary: VistaColors.background,
    error: VistaColors.error,
    onError: VistaColors.background,
    surface: VistaColors.background,
    onSurface: VistaColors.text,
    onSurfaceVariant: VistaColors.textSecondary,
    surfaceContainerLowest: VistaColors.background,
    surfaceContainerLow: VistaColors.surface,
    surfaceContainer: VistaColors.surface,
    surfaceContainerHigh: VistaColors.surfaceHigh,
    surfaceContainerHighest: VistaColors.surfaceSelected,
    outline: VistaColors.outline,
    outlineVariant: VistaColors.outline,
    inverseSurface: VistaColors.text,
    onInverseSurface: VistaColors.background,
    inversePrimary: VistaColors.onAccent,
    shadow: VistaColors.focusShadow,
    scrim: VistaColors.background,
  );

  final overlay = WidgetStateProperty.resolveWith<Color?>(
    (s) => s.contains(WidgetState.pressed)
        ? VistaColors.pressOverlay
        : s.contains(WidgetState.hovered)
        ? VistaColors.hoverOverlay
        : VistaColors.transparent,
  );
  final buttonSize = Size(VistaSize.minTouch, buttonHeight);
  final itemRadius = BorderRadius.circular(VistaRadius.item);
  final fieldRadius = BorderRadius.circular(VistaRadius.card);

  return ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: VistaColors.background,
    canvasColor: VistaColors.background,
    textTheme: text,
    iconTheme: const IconThemeData(
      color: VistaColors.text,
      size: VistaSize.icon,
      weight: VistaSize.iconWeight,
      opticalSize: VistaSize.icon,
    ),
    splashFactory: InkRipple.splashFactory,
    splashColor: VistaColors.pressOverlay,
    highlightColor: VistaColors.transparent,
    hoverColor: VistaColors.hoverOverlay,
    focusColor: VistaColors.transparent,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: VistaPageTransitionsBuilder(),
        TargetPlatform.windows: VistaPageTransitionsBuilder(),
        TargetPlatform.linux: VistaPageTransitionsBuilder(),
        TargetPlatform.macOS: VistaPageTransitionsBuilder(),
        TargetPlatform.iOS: VistaPageTransitionsBuilder(),
        TargetPlatform.fuchsia: VistaPageTransitionsBuilder(),
      },
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: VistaColors.accent,
      linearTrackColor: VistaColors.outline,
      circularTrackColor: VistaColors.transparent,
    ),
    // Expressive: a pillola a riposo, più squadrato mentre lo si preme e
    // quando è acceso. Forma, rientri e testo li dà la misura "medium".
    filledButtonTheme: FilledButtonThemeData(
      variant: StyleVariant.material3Expressive,
      style: ButtonStyle(
        sizeVariant: ButtonSizeVariant.medium,
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? VistaColors.surfaceHigh
              : VistaColors.accent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? VistaColors.textSecondary
              : VistaColors.onAccent,
        ),
        overlayColor: overlay,
        minimumSize: WidgetStatePropertyAll(buttonSize),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: VistaColors.surface,
      selectedColor: VistaColors.text,
      disabledColor: VistaColors.surface,
      labelStyle: text.labelLarge,
      secondaryLabelStyle: text.labelLarge?.copyWith(
        color: VistaColors.background,
      ),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VistaRadius.chip),
      ),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.s8),
      iconTheme: const IconThemeData(
        color: VistaColors.text,
        size: VistaSize.iconSmall,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: VistaSize.navBar,
      backgroundColor: VistaColors.surface,
      surfaceTintColor: VistaColors.transparent,
      elevation: 0,
      indicatorColor: VistaColors.selected,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: VistaSize.icon,
          weight: VistaSize.iconWeight,
          opticalSize: VistaSize.icon,
          color: s.contains(WidgetState.selected)
              ? VistaColors.onSelected
              : VistaColors.textSecondary,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelSmall?.copyWith(
          color: s.contains(WidgetState.selected)
              ? VistaColors.text
              : VistaColors.textSecondary,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: VistaColors.surfaceSelected,
      hintStyle: text.bodyLarge?.copyWith(color: VistaColors.textSecondary),
      border: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: vistaFieldFocus(compact: compact),
      ),
    ),
    listTileTheme: ListTileThemeData(
      textColor: VistaColors.text,
      iconColor: VistaColors.textSecondary,
      selectedColor: VistaColors.onSelected,
      selectedTileColor: VistaColors.selected,
      shape: RoundedRectangleBorder(borderRadius: itemRadius),
      titleTextStyle: text.bodyLarge,
      subtitleTextStyle: text.bodySmall,
    ),
    switchTheme: SwitchThemeData(
      // Si tocca tutta la riga: l'interruttore non la deve allargare.
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      thumbIcon: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? const Icon(VistaIcons.check, color: VistaColors.text)
            : const Icon(VistaIcons.close, color: VistaColors.background),
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? VistaColors.background
            : VistaColors.textSecondary,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? VistaColors.text
            : VistaColors.surfaceHigh,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? VistaColors.transparent
            : VistaColors.outline,
      ),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: VistaColors.accent,
      inactiveTrackColor: VistaColors.outline,
      thumbColor: VistaColors.text,
    ),
    dividerTheme: const DividerThemeData(
      color: VistaColors.outline,
      thickness: 1,
      space: 1,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: VistaColors.surfaceHigh,
      barrierColor: VistaScrims.dialogBarrier,
      surfaceTintColor: VistaColors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VistaRadius.panel),
      ),
      titleTextStyle: text.headlineSmall,
      contentTextStyle: text.bodyLarge?.copyWith(color: VistaColors.textBody),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: VistaColors.surface,
      surfaceTintColor: VistaColors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: VistaColors.surfaceHigh,
      surfaceTintColor: VistaColors.transparent,
      shape: RoundedRectangleBorder(borderRadius: fieldRadius),
      textStyle: text.labelLarge,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: VistaColors.surfaceHigh,
        borderRadius: itemRadius,
      ),
      textStyle: text.labelLarge,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: VistaColors.surfaceHigh,
      contentTextStyle: text.labelLarge,
      shape: RoundedRectangleBorder(borderRadius: fieldRadius),
    ),
    scrollbarTheme: const ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(VistaColors.outline),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: VistaColors.text,
      selectionColor: VistaColors.surfaceSelected,
      selectionHandleColor: VistaColors.text,
    ),
  );
}

/// Cambio di pagina "attraverso": la pagina vecchia svanisce nel primo terzo,
/// la nuova entra con dissolvenza e uno scorrimento breve. Ogni pagina ha il
/// fondo opaco, quindi le due non si vedono mai una attraverso l'altra.
class VistaPageTransitionsBuilder extends PageTransitionsBuilder {
  const VistaPageTransitionsBuilder();

  @override
  Duration get transitionDuration => VistaMotion.page;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => VistaPageTransition(
    route: route,
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    child: child,
  );
}

class VistaPageTransition extends StatefulWidget {
  const VistaPageTransition({
    super.key,
    this.route,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  /// La pagina, che il gesto Indietro di Android può portare via.
  final PageRoute<Object?>? route;
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  State<VistaPageTransition> createState() => _VistaPageTransitionState();
}

class _VistaPageTransitionState extends State<VistaPageTransition>
    with WidgetsBindingObserver {
  late CurvedAnimation _enter;
  late CurvedAnimation _exit;

  /// Il gesto Indietro su questa pagina.
  VistaBackDrag? _drag;

  /// Il gesto è su quella sopra: quanto mancava quando il dito ha lasciato.
  double _dim = 1;

  void _curves() {
    const split = VistaMotion.pageExitFraction;
    _enter = CurvedAnimation(
      parent: widget.animation,
      curve: const Interval(split, 1, curve: VistaMotion.enter),
    );
    _exit = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: const Interval(0, split, curve: VistaMotion.exit),
    );
  }

  @override
  void initState() {
    super.initState();
    _curves();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent e) {
    final route = widget.route;
    if (route == null ||
        e.isButtonEvent ||
        !route.isCurrent ||
        !route.popGestureEnabled ||
        VistaMotion.reduced(context)) {
      return false;
    }
    _drag = VistaBackDrag(e);
    route.handleStartBackGesture(progress: 1 - e.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent e) {
    _drag?.move(e);
    widget.route?.handleUpdateBackGestureProgress(progress: 1 - e.progress);
  }

  @override
  void handleCancelBackGesture() => widget.route?.handleCancelBackGesture();

  @override
  void handleCommitBackGesture() {
    _drag?.release(1 - widget.animation.value);
    // Chiude la pagina e rifà l'animazione dall'inizio: è l'uscita.
    widget.route?.handleCommitBackGesture();
  }

  @override
  void didUpdateWidget(VistaPageTransition old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation ||
        old.secondaryAnimation != widget.secondaryAnimation) {
      _enter.dispose();
      _exit.dispose();
      _curves();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _enter.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = VistaMotion.reduced(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_enter, _exit]),
      child: widget.child,
      builder: (context, c) {
        final opacity = _enter.value * (1 - _exit.value);
        if (reduce) return Opacity(opacity: opacity, child: c);
        return _back(context, c!) ??
            VistaPose(
              opacity: opacity,
              offset: Offset(0, (1 - _enter.value) * VistaMotion.pageSlide),
              child: c,
            );
      },
    );
  }

  /// Durante il gesto Indietro la pagina di sotto si vede per intero e si
  /// accende via via, quella sopra segue il dito.
  Widget? _back(BuildContext context, Widget child) {
    final route = widget.route;
    if (route == null || !route.popGestureInProgress) return null;
    final above = widget.secondaryAnimation.value;
    if (above == 0) {
      return _drag?.apply(context, 1 - widget.animation.value, child);
    }
    // Lasciato il dito, l'animazione della pagina sopra riparte da 1.
    if (!route.isCurrent) _dim = above;
    return VistaPose(
      opacity:
          1 - VistaMotion.backDim * (route.isCurrent ? _dim * above : above),
      child: child,
    );
  }
}

/// Sfondo dell'app: il fondo pieno, dietro alle pagine durante i cambi.
class VistaBackground extends StatelessWidget {
  const VistaBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: VistaColors.background, child: child);
}

/// Sceglie il tema del formato (telefono o wide) dalla larghezza attuale.
class VistaThemeScope extends StatelessWidget {
  const VistaThemeScope({super.key, required this.child});
  final Widget child;

  static final wide = buildVistaTheme();
  static final compact = buildVistaTheme(compact: true);

  @override
  Widget build(BuildContext context) => Theme(
    data: VistaLayout.of(context).compact ? compact : wide,
    child: child,
  );
}

/// Superficie piena di un pannello, senza bordo.
class VistaPanel extends StatelessWidget {
  const VistaPanel({
    super.key,
    required this.child,
    this.radius = VistaRadius.card,
    this.fill = VistaColors.surface,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final Color fill;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}

/// Orologio per l'intestazione delle schermate TV, aggiornato ogni 20 s.
class VistaClock extends StatefulWidget {
  const VistaClock({super.key, this.style});
  final TextStyle? style;

  @override
  State<VistaClock> createState() => _VistaClockState();
}

class _VistaClockState extends State<VistaClock> {
  late final _timer = Stream.periodic(const Duration(seconds: 20));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _timer,
      builder: (context, _) {
        final t = DateTime.now();
        return Text(
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
          style: widget.style ?? Theme.of(context).textTheme.titleLarge,
        );
      },
    );
  }
}
