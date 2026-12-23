import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../player/platform_player.dart';
import '../player/stream_picker.dart';
import '../player/video.dart';
import '../theme.dart';
import 'channel_logo.dart';

/// Anteprima dal vivo del canale selezionato nella guida.
///
/// Parte dopo una breve pausa sul canale (scorrendo la guida non apre ogni
/// flusso), prova i flussi alternativi se uno non va e si spegne quando
/// [enabled] è false o un'altra pagina (es. il player) copre la guida.
class LivePreview extends StatefulWidget {
  const LivePreview({super.key, required this.channel, this.enabled = true});

  final Channel? channel;
  final bool enabled;

  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> {
  static const _settle = Duration(milliseconds: 900);
  static const _stall = Duration(seconds: 10);

  Player? _player;
  VideoController? _video;
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _debounce;
  Timer? _watchdog;
  String? _key;
  StreamPicker? _picker;
  bool _playing = false;
  bool _failed = false;

  /// Falso quando un'altra pagina copre questa: lì sotto non deve suonare.
  bool _visible = false;
  bool get _on => widget.enabled && _visible;

  late final AppLifecycleListener _lifecycle = PlayerPlatform.liveLifecycle(
    onBackground: () => setState(_stop),
    onForeground: _schedule,
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    visible ? _schedule() : _stop();
  }

  @override
  void didUpdateWidget(LivePreview old) {
    super.didUpdateWidget(old);
    if (!widget.enabled) {
      _stop();
    } else if (widget.channel?.key != _key || !old.enabled) {
      _schedule();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _stop();
    super.dispose();
  }

  void _schedule() {
    _debounce?.cancel();
    final c = widget.channel;
    if (!_on || c == null) return;
    if (c.key != _key) {
      setState(() {
        _playing = false;
        _failed = false;
      });
      _player?.stop();
    }
    // Nel riquadro piccolo basta un flusso più leggero: meno da decodificare.
    _picker = c.streams.isEmpty
        ? null
        : StreamPicker(c.streams, maxRank: screenMaxRank(smaller: true));
    _debounce = Timer(_settle, () => _open(c));
  }

  void _ensurePlayer() {
    if (_player != null) return;
    // final p = Player();
    final p = mpvPlayer(
      const PlayerConfiguration(bufferSize: smallBuffer),
      live: true,
    );
    _player = p;
    _video = vistaVideoController(p);
    // Pronto solo quando arrivano i fotogrammi, non appena parte il caricamento.
    void ready() {
      _watchdog?.cancel();
      if (mounted && !_playing) setState(() => _playing = true);
    }

    _subs
      ..add(
        p.stream.height.listen((h) {
          if (h != null && h > 0) ready();
        }),
      )
      ..add(
        p.stream.position.listen((d) {
          if (d > const Duration(seconds: 2)) ready();
        }),
      )
      // Un errore mentre il video va può essere un fotogramma rovinato: si
      // cambia flusso solo se non arriva più niente.
      ..add(p.stream.error.listen((_) => _playing ? _arm() : _next()))
      // Il server ha chiuso la diretta: si riapre lo stesso flusso.
      ..add(
        p.stream.completed.listen((done) {
          final c = widget.channel;
          if (!done) return;
          _playing && c != null && c.key == _key ? _open(c) : _next();
        }),
      );
  }

  void _open(Channel c) {
    final picker = _picker;
    if (!mounted || !_on || picker == null) return;
    _ensurePlayer();
    _key = c.key;
    setState(() {
      _playing = false;
      _failed = false;
    });
    _arm();
    _player!.open(streamMedia(context, picker.current.url));
  }

  void _arm() {
    _watchdog?.cancel();
    _watchdog = Timer(_stall, _next);
  }

  void _next() {
    final c = widget.channel;
    if (!mounted || c == null || c.key != _key) return;
    if (_picker?.fail() ?? false) {
      _open(c);
    } else {
      _watchdog?.cancel();
      _player?.stop();
      setState(() => _failed = true);
    }
  }

  void _stop() {
    _debounce?.cancel();
    _watchdog?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _player?.dispose();
    _player = null;
    _video = null;
    _key = null;
    _playing = false;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.channel;
    final t = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(VistaRadius.card),
      child: ColoredBox(
        color: VistaColors.video,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_video != null && widget.enabled)
              Video(controller: _video!, controls: NoVideoControls),
            // Finché non arrivano fotogrammi: tinta piatta col logo.
            if (!_playing && c != null)
              ColoredBox(
                color: VistaColors.surface,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ChannelLogo(
                        channel: c,
                        size: VistaSize.livePreviewLogo,
                        boxed: false,
                      ),
                      if (_failed) ...[
                        const SizedBox(height: VistaSpace.s8),
                        Text(
                          'Anteprima non disponibile',
                          style: t.bodySmall?.copyWith(
                            color: VistaColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
