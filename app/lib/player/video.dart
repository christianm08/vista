import 'dart:io';
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show PipelineOwner;
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../data/user_store.dart';
import '../theme.dart';
import 'hls.dart';
import 'stream_picker.dart';
import 'tv_player.dart';

/// VideoController di Vista: uscita video standard di media_kit (`vo=gpu`).
///
/// Non usare `vo=mediacodec_embed` su Android: dal Flutter 3.29 il thread di
/// Dart e quello principale di Android sono unificati (non si può più
/// disattivare) e media_kit, impostando `vo` da Dart, aspetta mpv mentre mpv
/// aspetta il thread principale → blocco totale (ANR). Verificato il
/// 2026-11-10 con Flutter 3.47.9 e media_kit_video 2.0.1.
///
/// Gli emulatori Android 16 non creano il contesto OpenGL ES che serve a
/// `vo=gpu`: lì il video resta nero (sui dispositivi veri funziona).
VideoController vistaVideoController(Player player) {
  if (!kIsWeb && Platform.isAndroid) _fastRendering(player);
  return VideoController(player);
}

const smallBuffer = 8 << 20;

const _memoryCache = {'cache-on-disk': 'no'};
const _liveCache = {..._memoryCache, 'demuxer-max-back-bytes': '1048576'};

/// [small]: per un riquadro (Multiview, anteprima) basta una qualità più bassa.
Player mpvPlayer(
  PlayerConfiguration configuration, {
  required bool live,
  bool small = false,
}) {
  final p = MpvPlayer(
    configuration: configuration,
    live: live,
    maxHeight: screenMaxHeight(smaller: small),
  );
  _set(p, live ? _liveCache : _memoryCache);
  return p;
}

final _controllers = Expando<VideoController>();

VideoController _controllerOf(Player p) =>
    _controllers[p] ??= vistaVideoController(p);

/// Da mostrare con [VistaVideo]. [small]: per un riquadro. Con [keepRate] lo
/// schermo non cambia frequenza: diventerebbe nero scorrendo la guida.
Player vistaPlayer(
  UserStore user, {
  bool live = false,
  bool small = false,
  bool keepRate = false,
  PlayerConfiguration configuration = const PlayerConfiguration(),
}) {
  Player mpv() {
    final p = mpvPlayer(configuration, live: live, small: small);
    _controllerOf(p);
    return p;
  }

  if (!Device.isTv) return mpv();
  return Player(
    platformPlayer: TvPlayer(
      live: live,
      native: () => user.nativePlayer,
      matchRate: keepRate ? null : () => user.matchFrameRate,
      fallback: mpv,
      maxHeight: small ? screenMaxHeight(smaller: true) : null,
    ),
  );
}

class VistaVideo extends StatefulWidget {
  const VistaVideo({super.key, required this.player, required this.format});

  final Player player;
  final PictureFormat format;

  @override
  State<VistaVideo> createState() => _VistaVideoState();
}

class _VistaVideoState extends State<VistaVideo> {
  @override
  void initState() {
    super.initState();
    _sendFormat();
  }

  @override
  void didUpdateWidget(VistaVideo old) {
    super.didUpdateWidget(old);
    if (old.format != widget.format) _sendFormat();
  }

  void _sendFormat() {
    if (widget.player.platform case final TvPlayer p) {
      p.setPicture(widget.format.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tv = widget.player.platform;
    if (tv is! TvPlayer) {
      return _video(_controllerOf(widget.player));
    }
    return ValueListenableBuilder<Player?>(
      valueListenable: tv.mpv,
      builder: (context, mpv, _) => mpv == null
          ? _Window(tv, ModalRoute.of(context))
          : _video(_controllerOf(mpv)),
    );
  }

  Widget _video(VideoController controller) => Video(
    controller: controller,
    controls: NoVideoControls,
    fit: switch (widget.format) {
      PictureFormat.zoom => BoxFit.cover,
      PictureFormat.stretch => BoxFit.fill,
      _ => BoxFit.contain,
    },
    aspectRatio: switch (widget.format) {
      PictureFormat.wide => 16 / 9,
      PictureFormat.classic => 4 / 3,
      _ => null,
    },
  );
}

/// Il buco da cui si vede il video, che sulla TV sta sotto all'interfaccia.
class _Window extends LeafRenderObjectWidget {
  const _Window(this.player, this.route);
  final TvPlayer player;
  final ModalRoute<dynamic>? route;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWindow(player, route, View.of(context));

  @override
  void updateRenderObject(BuildContext context, _RenderWindow box) => box
    ..player = player
    ..route = route
    ..view = View.of(context);
}

class _RenderWindow extends RenderBox {
  _RenderWindow(this.player, this.route, this.view);
  TvPlayer player;
  ModalRoute<dynamic>? route;
  FlutterView view;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) => context.canvas.drawRect(
    offset & size,
    Paint()..blendMode = BlendMode.clear,
  );

  bool _following = false;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (player.maxHeight == null || _following) return;
    _following = true;
    WidgetsBinding.instance.addPostFrameCallback(_follow);
  }

  /// Dopo ogni fotogramma: la pagina può spostare il riquadro senza
  /// ridisegnarlo, come fa la barra laterale quando si apre.
  void _follow(Duration _) {
    _following = attached;
    if (!attached) return;
    WidgetsBinding.instance.addPostFrameCallback(_follow);
    // Il posto si misura nella pagina, che è grande quanto lo schermo: così
    // l'animazione con cui si apre non lo sposta.
    final page = route?.subtreeContext?.findRenderObject();
    if (page is! RenderBox || !page.hasSize || !hasSize) return;
    final rect = MatrixUtils.transformRect(
      getTransformTo(page),
      Offset.zero & size,
    );
    final scale = view.physicalSize.width / page.size.width;
    player.place(rect.topLeft * scale & rect.size * scale);
  }
}

/// Su Android ogni fotogramma passa dalla GPU (`vo=gpu`): i filtri di qualità
/// di mpv (lanczos, dithering, scala in spazio lineare) fanno perdere
/// fotogrammi alle Mali delle box TV. Equivale al profilo `fast` di mpv.
const _fastProps = {
  'scale': 'bilinear',
  'dscale': 'bilinear',
  'cscale': 'bilinear',
  'dither': 'no',
  'correct-downscaling': 'no',
  'linear-downscaling': 'no',
  'sigmoid-upscaling': 'no',
  'hdr-compute-peak': 'no',
};

Future<void> _fastRendering(Player player) => _set(player, _fastProps);

/// Lingue preferite di audio e sottotitoli: da chiamare prima di aprire.
Future<void> preferLanguages(Player player, UserStore user) async {
  if (player.platform case final TvPlayer p) {
    p.setLanguages(
      audio: user.audioLanguage.codes,
      text: user.subtitleLanguage.codes,
    );
    return;
  }
  await _set(player, {
    'alang': user.audioLanguage.codes,
    'slang': user.subtitleLanguage.codes,
  });
}

/// Permette i salti dentro quello che è già scaricato anche se il server non
/// li accetta: da chiamare prima di aprire.
Future<void> seekInCache(Player player) async {
  if (player.platform case final TvPlayer p) {
    p.seekInCache = true;
    return;
  }
  await _set(player, const {'force-seekable': 'yes'});
}

/// Nel flusso aperto si può saltare a [to]. Se il server non lo permette, mpv
/// ci riesce lo stesso ma solo dentro quello che ha già scaricato.
Future<bool> canSeek(Player player, Duration to) async {
  var p = player.platform;
  if (p is TvPlayer) {
    if (p.isNative) return p.seekable();
    p = p.mpv.value?.platform;
  }
  if (p is! NativePlayer) return true;
  if (await p.getProperty('seekable') != 'yes') return false;
  if (await p.getProperty('partially-seekable') != 'yes') return true;
  final loaded = double.tryParse(await p.getProperty('demuxer-cache-time'));
  final back = player.state.position - to;
  return loaded != null &&
      to.inSeconds < loaded &&
      back < const Duration(seconds: 30);
}

Future<void> _set(Player player, Map<String, String> props) async {
  final p = player.platform;
  if (p is! NativePlayer) return;
  for (final e in props.entries) {
    try {
      await p.setProperty(e.key, e.value);
    } catch (_) {
      // Un'opzione che questo libmpv non conosce non deve fermare le altre.
    }
  }
}
