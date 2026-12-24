import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../data/window_mode.dart';
import '../theme.dart';
import '../widgets/vista_controls.dart';
import 'tv_player.dart';

/// Funzioni del player legate al sistema: Picture-in-Picture su Android,
/// finestra mini sempre in primo piano su Windows, player esterno.
abstract final class PlayerPlatform {
  static const _device = MethodChannel('vista/device');
  static const _window = MethodChannel('vista/window');

  /// `true` mentre il video è nel riquadro PiP (Android) o nella finestra
  /// mini (Windows): il player nasconde barre e pannelli.
  static final pip = ValueNotifier<bool>(false);

  static bool _ready = false;
  static bool? _canPip;

  static bool get _android => !kIsWeb && Platform.isAndroid;
  static bool get _windows => !kIsWeb && Platform.isWindows;

  /// Da chiamare una volta all'avvio: Android avvisa quando si entra o si
  /// esce dal PiP.
  static void init() {
    if (_ready || !_android) return;
    _ready = true;
    _device.setMethodCallHandler((call) async {
      if (call.method == 'pipChanged') pip.value = call.arguments == true;
    });
  }

  /// Il dispositivo sa mettere il video in un riquadro.
  static Future<bool> canPip() async {
    if (_windows) return true;
    if (!_android) return false;
    try {
      return _canPip ??= await _device.invokeMethod<bool>('canPip') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static String get pipLabel =>
      _windows ? 'Finestra mini in primo piano' : 'Picture-in-Picture';

  static Future<void> enterPip() async {
    try {
      if (_android) {
        await _device.invokeMethod<bool>('enterPip');
      } else if (_windows) {
        if (WindowMode.fullScreen.value) await WindowMode.setFullScreen(false);
        pip.value = await _window.invokeMethod<bool>('setMini', true) ?? false;
      }
    } on PlatformException {
      // Non disponibile: si resta come si è.
    } on MissingPluginException {
      // Idem.
    }
  }

  static int _videoScreens = 0;

  /// Un player è aperto.
  static bool get watching => _videoScreens > 0;
  static const _imagesInVideo = 24 << 20;

  static bool get _phone {
    final v = WidgetsBinding.instance.platformDispatcher.views.first;
    return Device.isPhoneSize(v.physicalSize / v.devicePixelRatio);
  }

  /// Apertura di un player: su telefono e tablet il video va in orizzontale,
  /// senza le barre di Android. I player si aprono anche uno sull'altro
  /// (player → Multiview), quindi si contano e tutto torna com'era solo
  /// all'uscita dall'ultimo.
  ///
  /// Restituisce la funzione di uscita: si può chiamare più volte, conta una.
  /// Va chiamata appena la schermata si chiude (la pagina sotto si vede già
  /// durante l'animazione) e, per sicurezza, in `dispose`.
  static VoidCallback enterVideo() {
    var inside = true;
    if (!_android) {
      _videoScreens++;
      return () {
        if (inside) _videoScreens--;
        inside = false;
      };
    }
    final images = PaintingBinding.instance.imageCache;
    if (_videoScreens == 0) images.maximumSizeBytes = _imagesInVideo;
    if (Device.isTv) {
      _videoScreens++;
      return () {
        if (!inside) return;
        inside = false;
        if (--_videoScreens == 0) images.maximumSizeBytes = Device.imageMemory;
      };
    }
    if (_videoScreens++ == 0) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    return () {
      if (!inside) return;
      inside = false;
      if (--_videoScreens > 0) return;
      images.maximumSizeBytes = Device.imageMemory;
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
      restoreOrientation();
    };
  }

  /// Per le dirette: [onBackground] quando l'app non si vede più (il PiP non
  /// conta), [onForeground] al ritorno. Il video resterebbe in pausa su un
  /// flusso ormai vecchio, e una diretta non ha un tasto per farlo ripartire.
  static AppLifecycleListener liveLifecycle({
    required VoidCallback onBackground,
    required VoidCallback onForeground,
  }) {
    var away = false;
    return AppLifecycleListener(
      onPause: () {
        away = true;
        onBackground();
      },
      onResume: () {
        if (!away) return;
        away = false;
        onForeground();
      },
    );
  }

  /// Fuori dai player: telefono in verticale, tablet libero di ruotare.
  static void restoreOrientation() {
    if (!_android || Device.isTv) return;
    SystemChrome.setPreferredOrientations(
      _phone ? const [DeviceOrientation.portraitUp] : const [],
    );
  }

  /// Windows: torna alla finestra normale (su Android ci pensa il sistema).
  static Future<void> exitPip() async {
    if (!_windows || !pip.value) return;
    try {
      pip.value = await _window.invokeMethod<bool>('setMini', false) ?? false;
    } on PlatformException {
      pip.value = false;
    }
  }

  /// Android: col player aperto, il tasto Home manda il video nel riquadro.
  static Future<void> setAutoPip(bool on) async {
    if (!_android) return;
    try {
      await _device.invokeMethod<void>('setAutoPip', on);
    } on PlatformException {
      // Ignorato.
    } on MissingPluginException {
      // Ignorato.
    }
  }

  static bool get hasExternalPlayer => _android || _windows;

  /// Solo indirizzi di rete: l'URL viene dalla playlist (non fidata) e finisce
  /// come argomento di VLC o in un Intent, quindi `--opzione` o `file:` no.
  @visibleForTesting
  static bool isStreamUrl(String url) {
    final u = Uri.tryParse(url.trim());
    return u != null &&
        u.hasAuthority &&
        const {
          'http',
          'https',
          'rtmp',
          'rtmps',
          'rtsp',
          'udp',
        }.contains(u.scheme.toLowerCase());
  }

  /// Apre il flusso in un altro player: su Android si sceglie l'app, su
  /// Windows si usa VLC se c'è. `false` se non c'è nessun player.
  static Future<bool> openExternal(String url, String title) async {
    if (!isStreamUrl(url)) return false;
    if (_android) {
      try {
        return await _device.invokeMethod<bool>('openVideo', {
              'url': url,
              'title': title,
            }) ??
            false;
      } on PlatformException {
        return false;
      }
    }
    if (_windows) {
      final vlc = [
        r'C:\Program Files\VideoLAN\VLC\vlc.exe',
        r'C:\Program Files (x86)\VideoLAN\VLC\vlc.exe',
      ].where((p) => File(p).existsSync()).firstOrNull;
      if (vlc == null) return false;
      await Process.start(vlc, [
        '--meta-title=$title',
        '--',
        url,
      ], mode: ProcessStartMode.detached);
      return true;
    }
    return false;
  }

  /// Decodifica software o hardware per il prossimo flusso. [defaultHwdec]
  /// è il valore che il player aveva all'inizio (si torna a quello).
  static Future<String?> applyDecoder(
    Player player, {
    required bool software,
    String? defaultHwdec,
  }) async {
    final p = player.platform;
    if (p is TvPlayer) p.software = software;
    if (p is! NativePlayer) return defaultHwdec;
    try {
      final initial = defaultHwdec ?? await p.getProperty('hwdec');
      await p.setProperty('hwdec', software ? 'no' : initial);
      return initial;
    } catch (_) {
      return defaultHwdec;
    }
  }
}

/// Il video nel riquadro PiP (Android) o nella finestra mini (Windows).
/// Su Windows c'è sempre il pulsante per tornare alla finestra normale
/// (oltre a Esc e al doppio clic).
class PipView extends StatelessWidget {
  const PipView({super.key, required this.video});

  final Widget video;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: PlayerPlatform.exitPip,
        child: video,
      ),
      if (!kIsWeb && Platform.isWindows)
        Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(VistaSpace.s8),
            child: VistaIconButton(
              icon: VistaIcons.openInFull,
              tooltip: 'Torna alla finestra normale (Esc)',
              fill: VistaScrims.onVideo,
              onPressed: PlayerPlatform.exitPip,
            ),
          ),
        ),
    ],
  );
}
