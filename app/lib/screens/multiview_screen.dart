import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../data/parental_store.dart';
import '../data/user_store.dart';
import '../data/window_mode.dart';
import '../player/platform_player.dart';
import '../player/stream_picker.dart';
import '../player/video.dart';
import '../theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/epg_guide.dart' show hhmm;
import '../widgets/vista_focus.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_list.dart';
import '../widgets/vista_page.dart';
import 'channel_admin_common.dart' show filterChannels;
import 'shell.dart' show EmptyState;
import '../widgets/player_chrome.dart' show PlayerBackButton;

/// Un riquadro del Multiview: un canale col suo player.
class _Tile {
  _Tile(this.channel, UserStore user)
    : picker = StreamPicker(
        channel.streams,
        maxRank: screenMaxRank(smaller: true),
      ),
      player = vistaPlayer(
        user,
        live: true,
        small: true,
        configuration: const PlayerConfiguration(
          logLevel: MPVLogLevel.error,
          bufferSize: smallBuffer,
        ),
      );

  Channel channel;
  StreamPicker picker;
  final Player player;
  final focus = FocusNode(debugLabel: 'riquadro multiview');
  final subs = <StreamSubscription<dynamic>>[];
  Timer? watchdog;
  bool playing = false;
  bool failed = false;

  /// I dati sono finiti: il video è fermo finché non ne arrivano altri.
  bool buffering = false;

  void dispose() {
    watchdog?.cancel();
    for (final s in subs) {
      s.cancel();
    }
    player.dispose();
    focus.dispose();
  }
}

/// Multiview: fino a 4 canali insieme (2 affiancati, 3-4 in griglia 2×2).
/// L'audio è del riquadro col focus. OK su un riquadro: cambia canale,
/// schermo intero o rimuovi; OK su "Aggiungi": sceglie un canale.
/// Restituisce il canale da guardare a schermo intero, se scelto.
class MultiviewScreen extends StatefulWidget {
  const MultiviewScreen({
    super.key,
    required this.channels,
    required this.initial,
  });

  final List<Channel> channels;
  final List<Channel> initial;

  static const maxTiles = 4;

  @override
  State<MultiviewScreen> createState() => _MultiviewScreenState();
}

class _MultiviewScreenState extends State<MultiviewScreen> {
  static const _stall = Duration(seconds: 15);
  static const _reopen = Duration(seconds: 2);

  final _tiles = <_Tile>[];
  final _addFocus = FocusNode(debugLabel: 'aggiungi canale');
  final _backFocus = FocusNode(debugLabel: 'indietro');
  int _audio = 0;
  DateTime _now = DateTime.now();
  late final Timer _clock;
  late final VoidCallback _exitVideo;
  late final AppLifecycleListener _lifecycle;
  late final ValueListenable<EpgGuide> _guide;

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _exitVideo = PlayerPlatform.enterVideo();
    _lifecycle = PlayerPlatform.liveLifecycle(
      onBackground: () {
        for (final t in _tiles) {
          t.watchdog?.cancel();
          t.player.stop();
        }
      },
      onForeground: () {
        for (final t in _tiles) {
          t.picker.reset();
          _open(t);
        }
      },
    );
    _guide = AppScope.of(context).epg.guide..addListener(_redraw);
    for (final c in widget.initial.take(MultiviewScreen.maxTiles)) {
      _add(c);
    }
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      // Nascosta (sotto il player) non si ridisegna: il tempo serve al video.
      // getValuesNotifier legge senza legarsi ai cambi di pagina; al ritorno l'ora
      // si aggiorna al giro successivo (al massimo 30 s dopo).
      if (mounted && TickerMode.getValuesNotifier(context).value.enabled) {
        setState(() => _now = DateTime.now());
      }
    });
    // Si parte su "Aggiungi": il motivo per aprire il Multiview. Di nuovo
    // a fine animazione, quando la route ha davvero il focus.
    void focusStart() {
      if (!mounted) return;
      final inside = _tiles.any((t) => t.focus.hasFocus) || _addFocus.hasFocus;
      if (!inside) {
        (_tiles.length < MultiviewScreen.maxTiles
                ? _addFocus
                : _tiles.first.focus)
            .requestFocus();
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => focusStart());
    Future.delayed(VistaMotion.sharedElement, focusStart);
  }

  @override
  void dispose() {
    _exitVideo();
    _lifecycle.dispose();
    _guide.removeListener(_redraw);
    _clock.cancel();
    for (final t in _tiles) {
      t.dispose();
    }
    _addFocus.dispose();
    _backFocus.dispose();
    super.dispose();
  }

  void _add(Channel c) {
    final t = _Tile(c, AppScope.of(context).user);
    t.subs
      // Un errore mentre il video va può essere un fotogramma rovinato: si
      // cambia flusso solo se non arriva più niente.
      ..add(t.player.stream.error.listen((_) => t.playing ? _arm(t) : _fail(t)))
      // Il server ha chiuso la diretta: si riapre lo stesso flusso.
      ..add(
        t.player.stream.completed.listen((done) {
          if (!done) return;
          if (!t.playing) return _fail(t);
          setState(() => t.playing = false);
          t.watchdog?.cancel();
          t.watchdog = Timer(_reopen, () => _open(t));
        }),
      )
      ..add(
        t.player.stream.height.listen((h) {
          if (h != null && h > 0) _ok(t);
        }),
      )
      ..add(
        t.player.stream.position.listen((p) {
          if (p > const Duration(seconds: 2)) _ok(t);
        }),
      )
      ..add(
        t.player.stream.buffering.listen((b) {
          if (mounted && b != t.buffering) setState(() => t.buffering = b);
        }),
      );
    t.focus.addListener(() {
      if (t.focus.hasFocus) _setAudio(_tiles.indexOf(t));
    });
    setState(() => _tiles.add(t));
    _applyVolumes();
    _open(t);
  }

  void _arm(_Tile t) {
    t.watchdog?.cancel();
    t.watchdog = Timer(_stall, () => _fail(t));
  }

  void _open(_Tile t) {
    t.playing = false;
    t.failed = false;
    _arm(t);
    t.player.open(streamMedia(context, t.picker.current.url));
  }

  void _ok(_Tile t) {
    t.watchdog?.cancel();
    if (mounted && !t.playing) setState(() => t.playing = true);
  }

  void _fail(_Tile t) {
    if (!mounted || !_tiles.contains(t)) return;
    t.watchdog?.cancel();
    if (t.picker.fail()) {
      _open(t);
    } else {
      t.player.stop();
      setState(() => t.failed = true);
    }
  }

  void _setAudio(int i) {
    if (i < 0 || i == _audio) return;
    setState(() => _audio = i);
    _applyVolumes();
  }

  void _applyVolumes() {
    for (var i = 0; i < _tiles.length; i++) {
      _tiles[i].player.setVolume(i == _audio ? 100 : 0);
    }
  }

  Future<void> _replace(_Tile t) async {
    final c = await pickChannel(
      context,
      widget.channels,
      _guide.value,
      exclude: {for (final x in _tiles) x.channel.key},
    );
    if (c == null || !mounted) return;
    setState(() {
      t.channel = c;
      t.picker = StreamPicker(c.streams, maxRank: screenMaxRank(smaller: true));
    });
    _open(t);
    t.focus.requestFocus();
  }

  Future<void> _addNew() async {
    final c = await pickChannel(
      context,
      widget.channels,
      _guide.value,
      exclude: {for (final x in _tiles) x.channel.key},
    );
    if (c == null || !mounted) return;
    _add(c);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tiles.last.focus.requestFocus();
    });
  }

  void _remove(_Tile t) {
    final i = _tiles.indexOf(t);
    setState(() => _tiles.removeAt(i));
    t.dispose();
    if (_audio >= _tiles.length) _audio = 0;
    _applyVolumes();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (_tiles.isEmpty ? _addFocus : _tiles[_audio].focus).requestFocus();
    });
  }

  Future<void> _tileMenu(_Tile t) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Row(
          children: [
            ChannelLogo(channel: t.channel, size: VistaSize.playerChannelLogo),
            const SizedBox(width: VistaSpace.s12),
            Expanded(
              child: Text(
                t.channel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        children: [
          _menuItem(
            ctx,
            'full',
            VistaIcons.fullscreen,
            'Guarda a schermo intero',
            autofocus: true,
          ),
          _menuItem(ctx, 'swap', VistaIcons.swapHoriz, 'Cambia canale'),
          if (t.picker.streams.length > 1)
            _menuItem(ctx, 'stream', VistaIcons.syncAlt, 'Flusso successivo'),
          _menuItem(ctx, 'remove', VistaIcons.close, 'Togli dal Multiview'),
        ],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'full':
        Navigator.of(context).pop(t.channel);
      case 'swap':
        await _replace(t);
      case 'stream':
        t.picker.select((t.picker.index + 1) % t.picker.streams.length);
        _open(t);
      case 'remove':
        _remove(t);
    }
  }

  Widget _menuItem(
    BuildContext ctx,
    String value,
    IconData icon,
    String label, {
    bool autofocus = false,
  }) => VistaChoice(
    autofocus: autofocus,
    onTap: () => Navigator.pop(ctx, value),
    child: Row(
      children: [
        Icon(icon),
        const SizedBox(width: VistaSpace.s16),
        Flexible(child: Text(label)),
      ],
    ),
  );

  /// Telecomando: Su dalla prima fila di riquadri porta a "Indietro", che sta
  /// sopra il primo riquadro e con le frecce non si raggiungerebbe; Giù e
  /// destra riportano ai riquadri.
  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    // Sulla TV si esce col tasto Indietro: il pulsante non c'è.
    if (e is KeyUpEvent || Device.isTv) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (_backFocus.hasPrimaryFocus) {
      if (k == LogicalKeyboardKey.arrowDown ||
          k == LogicalKeyboardKey.arrowRight) {
        (_tiles.firstOrNull?.focus ?? _addFocus).requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final firstRow = [for (final t in _tiles) t.focus, _addFocus].take(2);
    if (k == LogicalKeyboardKey.arrowUp &&
        firstRow.any((n) => n.hasPrimaryFocus)) {
      _backFocus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[
      for (var i = 0; i < _tiles.length; i++) _tileView(i),
      if (_tiles.length < MultiviewScreen.maxTiles) _addView(),
    ];
    // 1 → intero, 2 → affiancati, 3-4 → griglia 2×2.
    final n = cells.length;
    final Widget grid;
    if (n == 1) {
      grid = cells.first;
    } else if (n == 2) {
      grid = Row(children: [for (final c in cells) Expanded(child: c)]);
    } else {
      grid = Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: cells[0]),
                Expanded(child: cells[1]),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Expanded(child: cells[2]),
                Expanded(child: n > 3 ? cells[3] : const SizedBox.shrink()),
              ],
            ),
          ),
        ],
      );
    }
    final parental = AppScope.of(context).parental;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        _exitVideo();
        // Subito: sulla TV i riquadri si vedrebbero anche dalla pagina sotto.
        for (final t in _tiles) {
          t.watchdog?.cancel();
          t.player.stop();
        }
      },
      child: PinGuard(
        parental: parental,
        locked: () => _tiles.any((t) => parental.isLocked(t.channel)),
        child: _page(context, grid),
      ),
    );
  }

  Widget _page(BuildContext context, Widget grid) => Scaffold(
    backgroundColor: VistaColors.video,
    body: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!WindowMode.leaveOnEscape()) Navigator.of(context).maybePop();
        },
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(VistaSpace.s4),
                child: grid,
              ),
            ),
            if (!Device.isTv)
              Align(
                alignment: Alignment.topLeft,
                child: PlayerBackButton(focusNode: _backFocus),
              ),
            const Align(
              alignment: Alignment.topRight,
              child: FullScreenButton(),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _tileView(int i) {
    final t = _tiles[i];
    final now = _guide.value.nowOn(t.channel, now: _now);
    final tx = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(VistaSpace.s4),
      child: VistaFocusable(
        focusNode: t.focus,
        kind: VistaFocusKind.flat,
        radius: VistaRadius.card,
        fill: VistaColors.video,
        activeFill: VistaColors.video,
        semanticLabel: t.channel.name,
        onTap: () {
          if (t.focus.hasFocus || Device.isTv) {
            _tileMenu(t);
          } else {
            t.focus.requestFocus();
            _setAudio(i);
          }
        },
        onLongPress: () => _tileMenu(t),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(VistaRadius.card),
          child: Stack(
            fit: StackFit.expand,
            children: [
              VistaVideo(player: t.player, format: PictureFormat.fit),
              if (t.playing && t.buffering)
                const Center(child: VistaSpinner(contained: true)),
              if (!t.playing)
                ColoredBox(
                  color: VistaColors.surface,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ChannelLogo(
                          channel: t.channel,
                          size: VistaSize.multiviewLogo,
                        ),
                        const SizedBox(height: VistaSpace.s8),
                        if (t.failed)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                VistaIcons.error,
                                size: VistaSize.iconSmall,
                                color: VistaColors.textSecondary,
                              ),
                              const SizedBox(width: VistaSpace.s8),
                              Text(
                                'Non disponibile',
                                style: tx.bodySmall?.copyWith(
                                  color: VistaColors.textSecondary,
                                ),
                              ),
                            ],
                          )
                        else
                          const VistaSpinner(size: VistaSize.spinnerSmall),
                      ],
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: VistaScrims.playerBottomColors,
                      stops: VistaScrims.playerBottomStops,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      VistaSpace.s12,
                      VistaSpace.s24,
                      VistaSpace.s12,
                      VistaSpace.s8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          i == _audio
                              ? VistaIcons.volumeUp
                              : VistaIcons.volumeOff,
                          fill: i == _audio ? 1 : 0,
                          size: VistaSize.iconSmall,
                          color: i == _audio
                              ? VistaColors.accent
                              : VistaColors.textSecondary,
                        ),
                        const SizedBox(width: VistaSpace.s8),
                        Expanded(
                          child: Text(
                            now == null
                                ? t.channel.name
                                : '${t.channel.name} · ${now.title}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tx.bodySmall?.copyWith(
                              color: VistaColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addView() {
    final tx = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(VistaSpace.s4),
      child: VistaFocusable(
        focusNode: _addFocus,
        kind: VistaFocusKind.flat,
        radius: VistaRadius.card,
        fill: VistaColors.surface,
        activeFill: VistaColors.surfaceHigh,
        semanticLabel: 'Aggiungi canale',
        onTap: _addNew,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(VistaIcons.add, size: VistaSize.stateIcon),
              const SizedBox(height: VistaSpace.s8),
              Text('Aggiungi canale', style: tx.titleSmall),
              const SizedBox(height: VistaSpace.s4),
              Text(
                'fino a 4 canali insieme',
                style: tx.bodySmall?.copyWith(color: VistaColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Elenco dei canali con filtro: restituisce quello scelto.
Future<Channel?> pickChannel(
  BuildContext context,
  List<Channel> channels,
  EpgGuide? guide, {
  Set<String> exclude = const {},
}) async {
  final parental = AppScope.of(context).parental;
  final c = await Navigator.of(context).push<Channel>(
    MaterialPageRoute(
      builder: (_) =>
          _ChannelPicker(channels: channels, guide: guide, exclude: exclude),
    ),
  );
  if (c == null || !context.mounted || !parental.isLocked(c)) return c;
  final ok = await parental.unlock(
    context,
    reason: '${c.name} è protetto dal PIN.',
  );
  return ok ? c : null;
}

class _ChannelPicker extends StatefulWidget {
  const _ChannelPicker({
    required this.channels,
    required this.guide,
    required this.exclude,
  });
  final List<Channel> channels;
  final EpgGuide? guide;
  final Set<String> exclude;

  @override
  State<_ChannelPicker> createState() => _ChannelPickerState();
}

class _ChannelPickerState extends State<_ChannelPicker> {
  late final TextEditingController _q = TextEditingController()
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final list = filterChannels(
      widget.channels.where((c) => !widget.exclude.contains(c.key)),
      _q.text,
    );
    final now = DateTime.now();
    final layout = VistaLayout.of(context);
    return VistaPage(
      maxWidth: VistaSize.settingsList,
      builder: (context, page) => Column(
        children: [
          Padding(
            padding: page.copyWith(bottom: VistaSpace.s8),
            child: Column(
              children: [
                const VistaPageHeader('Scegli un canale'),
                const SizedBox(height: VistaSpace.s16),
                TvTextField.search(controller: _q, hint: 'Cerca un canale'),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const EmptyState(
                    icon: VistaIcons.searchOff,
                    title: 'Nessun canale trovato',
                  )
                : ListView.builder(
                    padding: page.copyWith(top: VistaSpace.s8),
                    itemExtent: layout.channelRow + VistaSize.groupGap,
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final c = list[i];
                      final p = widget.guide?.nowOn(c, now: now);
                      return Padding(
                        padding: const EdgeInsets.only(
                          bottom: VistaSize.groupGap,
                        ),
                        child: VistaFocusable(
                          autofocus: i == 0,
                          kind: VistaFocusKind.item,
                          corners: VistaListSegment.corners(
                            first: i == 0,
                            last: i == list.length - 1,
                          ),
                          activeRadius: VistaRadius.card,
                          fill: VistaColors.surface,
                          activeFill: VistaColors.surfaceHigh,
                          onTap: () => Navigator.of(context).pop(c),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: VistaSpace.s12,
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: layout.channelNumber + VistaSpace.s8,
                                  child: Text(
                                    '${c.number}',
                                    style: t.labelLarge?.copyWith(
                                      color: VistaColors.textSecondary,
                                    ),
                                  ),
                                ),
                                ChannelLogo(
                                  channel: c,
                                  size: layout.channelLogo,
                                ),
                                const SizedBox(width: VistaSpace.s12),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: t.titleSmall,
                                      ),
                                      Text(
                                        p == null
                                            ? c.group
                                            : '${hhmm(p.start)}  ${p.title}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: t.bodySmall?.copyWith(
                                          color: VistaColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
