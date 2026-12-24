import 'dart:async';
import 'dart:math' as math;
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../app_scope.dart';
import '../data/source_store.dart';
import '../data/user_store.dart';
import '../data/window_mode.dart';
import '../player/options_panel.dart';
import '../player/platform_player.dart';
import '../player/player_stats.dart';
import '../player/sleep_timer.dart';
import '../player/video.dart';
import '../theme.dart';
import '../widgets/player_chrome.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_seek_bar.dart';
import 'shell.dart' show EmptyState, showToast;

/// Un programma dall'archivio del fornitore. Il server spesso non sa la durata
/// né permette di saltare: si richiede l'indirizzo dal punto voluto.
class VodArchive {
  const VodArchive({
    required this.start,
    required this.length,
    required this.urlAt,
    required this.liveUrl,
  });

  final DateTime start;
  final Duration length;

  /// Quanto ne è già andato in onda: oltre non c'è ancora niente.
  Duration available(DateTime now) {
    final aired = now.difference(start);
    return aired < length ? aired : length;
  }

  /// Il minuto da cui chiedere un nuovo flusso per saltare a [target]: gli
  /// indirizzi Xtream vanno al minuto, quindi si arrotonda nella direzione del
  /// salto, lasciando almeno un minuto da vedere.
  Duration pointFor(
    Duration target, {
    required bool forward,
    required DateTime now,
  }) {
    final minutes = target.inSeconds / 60;
    final last = available(now).inMinutes - 1;
    final wanted = forward ? minutes.ceil() : minutes.floor();
    return Duration(minutes: math.max(0, math.min(wanted, last)));
  }

  /// L'indirizzo che parte da un certo punto del programma.
  final String Function(Duration from) urlAt;

  /// Il flusso in diretta da cui viene (per le intestazioni HTTP).
  final String liveUrl;
}

/// Un film o un episodio da riprodurre.
class VodItem {
  const VodItem({
    required this.title,
    required this.subtitle,
    required this.url,
    this.key,
    this.image = '',
    this.seriesId,
    this.startAt,
    this.archive,
  });
  final String title;
  final String subtitle;
  final String url;

  /// Chiave per salvare l'avanzamento (`mv:` / `ep:`); senza, non si salva.
  final String? key;
  final String image;
  final String? seriesId;

  /// Da dove ripartire.
  final Duration? startAt;
  final VodArchive? archive;
}

/// Il flusso si è chiuso alla fine del titolo, non a metà per una caduta di
/// rete. Se la durata non si conosce basta che si sia visto qualcosa. La
/// [tolerance] è maggiore per i programmi dell'archivio, tagliati a spanne.
@visibleForTesting
bool reachedEnd(
  Duration position,
  Duration duration, [
  Duration tolerance = const Duration(seconds: 30),
]) => position > Duration.zero && duration - position <= tolerance;

/// Riproduzione on demand (film, episodi) con avanzamento.
///
/// Telecomando: OK pausa/riprendi, sinistra/destra −/+10 s (tenendo premuto
/// accelera), su/giù mostrano il pannello, canale +/− episodio successivo o
/// precedente. A fine episodio parte il successivo.
class VodPlayerScreen extends StatefulWidget {
  const VodPlayerScreen({
    super.key,
    required this.items,
    this.initialIndex = 0,
  });

  final List<VodItem> items;
  final int initialIndex;

  @override
  State<VodPlayerScreen> createState() => _VodPlayerScreenState();
}

class _VodPlayerScreenState extends State<VodPlayerScreen> {
  static const _overlayTimeout = VistaMotion.overlayAutoHide;
  static const _errorGrace = Duration(seconds: 2);

  late final _player = vistaPlayer(AppScope.of(context).user);
  bool _stats = false;
  final _subs = <StreamSubscription<dynamic>>[];
  final _focus = FocusNode(debugLabel: 'vod');
  final _retryFocus = FocusNode(debugLabel: 'riprova');

  late int _index = widget.initialIndex;
  Duration _position = Duration.zero;
  final _tick = ValueNotifier<int>(0);
  Duration _duration = Duration.zero;

  /// Punto del programma da cui parte il flusso aperto (solo archivio).
  Duration _base = Duration.zero;
  Timer? _archiveSeek;
  bool _playing = false;
  bool _buffering = true;
  bool _overlay = true;
  (String, String)? _error;
  Timer? _overlayTimer;
  Timer? _errorTimer;

  /// Da dove si è già riaperto dopo un'interruzione: si riprova da sé solo se
  /// nel frattempo il video è andato avanti.
  Duration? _reopenedAt;
  int _repeat = 0; // tasti tenuti premuti: il salto cresce

  VodItem get _item => widget.items[_index];
  bool get _hasNext => _index + 1 < widget.items.length;

  late final VoidCallback _exitVideo;
  UserStore? _user;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);
  Tracks _tracks = const Tracks();
  Track _track = const Track();

  /// Salva il punto di visione (ogni 10 s, al cambio e all'uscita).
  void _saveProgress({bool force = false}) {
    final key = _item.key;
    final user = _user;
    if (key == null || user == null || _duration <= Duration.zero) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastSave) < const Duration(seconds: 10)) {
      return;
    }
    _lastSave = now;
    user.saveProgress(
      WatchProgress(
        key: key,
        position: _position,
        duration: _duration,
        updatedAt: now,
        title: _item.title,
        subtitle: _item.subtitle,
        image: _item.image,
        seriesId: _item.seriesId,
      ),
      notify: force,
    );
    // Finito un episodio, "Continua a guardare" propone il successivo.
    if (!_hasNext || !(user.progressOf(key)?.finished ?? false)) return;
    final next = widget.items[_index + 1];
    if (next.key == null) return;
    user.saveProgress(
      WatchProgress(
        key: next.key!,
        position: Duration.zero,
        duration: Duration.zero,
        // Dopo quello appena finito: è lui il prossimo della serie.
        updatedAt: now.add(const Duration(seconds: 1)),
        title: next.title,
        subtitle: next.subtitle,
        image: next.image,
        seriesId: next.seriesId,
        isNext: true,
      ),
      notify: force,
    );
  }

  static const _rates = [0.75, 1.0, 1.25, 1.5, 2.0];
  double _rate = 1;

  void _setRate(double r) {
    _player.setRate(r);
    _closeOptions();
    setState(() => _rate = r);
  }

  void _goTo(int i) {
    _closeOptions();
    _openAt(i);
  }

  @override
  void initState() {
    super.initState();
    _exitVideo = PlayerPlatform.enterVideo();
    final user = _user = AppScope.of(context).user;
    preferLanguages(_player, user);
    if (_item.archive != null) seekInCache(_player);
    PlayerPlatform.setAutoPip(true);
    PlayerPlatform.pip.addListener(_onPip);
    PlayerPlatform.canPip().then((v) {
      if (mounted) setState(() => _canPip = v);
    });
    _subs
      ..add(
        _player.stream.position.listen((at) {
          // Mentre si sceglie dove saltare la barra mostra il punto scelto.
          if (!mounted || (_archiveSeek?.isActive ?? false)) return;
          final p = _base + at;
          // La posizione arriva molte volte al secondo: si ridisegna solo
          // quando cambia il secondo mostrato (o dopo un salto).
          final redraw = p.inSeconds != _position.inSeconds;
          if (p > _position && _error != null) setState(() => _error = null);
          _position = p;
          if (redraw) _tick.value++;
          if (_playing) _saveProgress();
        }),
      )
      ..add(
        _player.stream.tracks.listen((t) {
          if (mounted) setState(() => _tracks = t);
        }),
      )
      ..add(
        _player.stream.track.listen((t) {
          if (mounted) setState(() => _track = t);
        }),
      )
      ..add(
        _player.stream.duration.listen((d) {
          if (mounted && _item.archive == null) setState(() => _duration = d);
        }),
      )
      ..add(
        _player.stream.playing.listen((p) {
          if (!mounted) return;
          setState(() => _playing = p);
          p ? _scheduleHide() : _showOverlay(autoHide: false);
        }),
      )
      ..add(
        _player.stream.buffering.listen((b) {
          if (mounted) setState(() => _buffering = b);
        }),
      )
      ..add(
        _player.stream.completed.listen((done) {
          if (!done) return;
          final end = _item.archive == null
              ? reachedEnd(_position, _duration)
              : reachedEnd(_position, _duration, const Duration(minutes: 2));
          if (!end) return _interrupted();
          if (_duration > Duration.zero) _position = _duration;
          _saveProgress(force: true);
          if (_hasNext) _openAt(_index + 1);
        }),
      )
      ..add(
        _player.stream.error.listen((e) {
          // Può essere un fotogramma rovinato: si mostra solo se poi il video
          // non va avanti.
          final at = _position;
          _errorTimer?.cancel();
          _errorTimer = Timer(_errorGrace, () {
            if (!mounted || _position != at) return;
            // Mai l'URL a schermo: con Xtream contiene le credenziali.
            _fail('Il video non si apre', redactError(e));
          });
        }),
      );
    _openAt(_index);
  }

  @override
  void dispose() {
    _tick.dispose();
    // Dopo lo smontaggio: chi ascolta (la home) può ridisegnarsi senza
    // toccare un albero bloccato.
    Future.microtask(() => _saveProgress(force: true));
    _overlayTimer?.cancel();
    _errorTimer?.cancel();
    _archiveSeek?.cancel();
    _exitVideo();
    PlayerPlatform.pip.removeListener(_onPip);
    PlayerPlatform.setAutoPip(false);
    PlayerPlatform.exitPip();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    _focus.dispose();
    _retryFocus.dispose();
    super.dispose();
  }

  bool _canPip = false;

  /// Entrando nel PiP o nella finestra mini il focus torna al player.
  void _onPip() {
    if (!mounted) return;
    setState(() => _options = false);
    _focus.requestFocus();
  }

  Future<void> _openExternal() async {
    _player.pause();
    final ok = await PlayerPlatform.openExternal(_item.url, _item.title);
    if (!ok && mounted) {
      showToast(
        context,
        Platform.isWindows
            ? 'Installa VLC per aprire i titoli con un altro player.'
            : 'Nessun altro player installato.',
      );
    }
  }

  void _openAt(int i, {Duration? from}) {
    if (i != _index) {
      _saveProgress(force: true);
      _reopenedAt = null;
    }
    _errorTimer?.cancel();
    _archiveSeek?.cancel();
    final item = widget.items[i];
    final archive = item.archive;
    if (_retryFocus.hasFocus) _focus.requestFocus();
    setState(() {
      _index = i;
      _error = null;
      _base = Duration(minutes: archive == null ? 0 : from?.inMinutes ?? 0);
      _position = _base;
      _duration = archive?.length ?? Duration.zero;
      _buffering = true;
    });
    _showOverlay();
    _player.open(
      archive == null
          ? streamMedia(context, item.url, start: from ?? item.startAt)
          : streamMedia(context, archive.urlAt(_base), listed: archive.liveUrl),
    );
  }

  /// Salta a un punto. Nell'archivio si aspetta che la scelta sia ferma, poi
  /// si salta nel flusso aperto se il server lo permette, altrimenti se ne
  /// chiede uno nuovo.
  void _seekTo(Duration target) {
    final archive = _item.archive;
    if (archive == null) {
      _player.seek(target);
    } else {
      final limit = archive.available(DateTime.now());
      if (target > limit) target = limit;
      final from = _base + _player.state.position;
      final forward = target > from;
      _archiveSeek?.cancel();
      _archiveSeek = Timer(const Duration(seconds: 1), () async {
        final inside = target - _base;
        if (!inside.isNegative && await canSeek(_player, inside)) {
          await _player.seek(inside);
          return;
        }
        if (!mounted) return;
        final point = archive.pointFor(
          target,
          forward: forward,
          now: DateTime.now(),
        );
        // Si è già all'ultimo punto disponibile: si resta dove si è.
        if (forward && point <= from) return;
        _openAt(_index, from: point);
      });
    }
    _position = target;
    _tick.value++;
    _showOverlay();
  }

  /// Il flusso è finito prima del film (rete caduta): si tiene il punto vero
  /// e si riapre da lì.
  void _interrupted() {
    _saveProgress(force: true);
    final at = _position;
    final last = _reopenedAt;
    if (last == null || at - last > const Duration(seconds: 10)) {
      _reopenedAt = at;
      _openAt(_index, from: at);
      return;
    }
    _fail('La connessione si è interrotta', 'Riprova: si riparte da dove eri.');
  }

  /// Al posto dei comandi compare il messaggio, col fuoco su "Riprova".
  void _fail(String title, String message) {
    setState(() => _error = (title, message));
    if (_options) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _error != null) _retryFocus.requestFocus();
    });
  }

  /// "Riprova" dopo un errore, dal punto in cui si era.
  void _retry() => _openAt(
    _index,
    from: _position > Duration.zero ? _position : _reopenedAt,
  );

  /// Menu del player: qualità video, audio, sottotitoli.
  bool _options = false;

  void _openTracks() {
    _overlayTimer?.cancel();
    // Come nel player dei canali: prima il focus al player, poi il menu.
    _focus.requestFocus();
    setState(() {
      _options = true;
      _overlay = false;
    });
  }

  void _closeOptions() {
    setState(() => _options = false);
    _focus.requestFocus();
  }

  void _showOverlay({bool autoHide = true}) {
    setState(() => _overlay = true);
    if (autoHide) {
      _scheduleHide();
    } else {
      _overlayTimer?.cancel();
    }
  }

  void _scheduleHide() {
    _overlayTimer?.cancel();
    _overlayTimer = Timer(_overlayTimeout, () {
      if (mounted && _playing && _error == null) {
        setState(() => _overlay = false);
      }
    });
  }

  void _togglePlay() {
    _player.playOrPause();
    _showOverlay();
  }

  void _seekBy(int seconds) {
    if (_duration == Duration.zero) return;
    var target = _position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > _duration) target = _duration - const Duration(seconds: 1);
    _seekTo(target);
  }

  void _seekToFraction(double f) {
    if (_duration == Duration.zero) return;
    _seekTo(_duration * f.clamp(0.0, 1.0));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) {
      _repeat = 0;
      return KeyEventResult.ignored;
    }
    if (_options) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape && PlayerPlatform.pip.value) {
      if (e is KeyDownEvent) PlayerPlatform.exitPip();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape) {
      // A schermo intero Esc prima ne esce, poi torna indietro.
      if (e is KeyDownEvent && !WindowMode.leaveOnEscape()) {
        Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }
    if (e is KeyRepeatEvent) _repeat++;
    final step = _repeat < 6 ? 10 : (_repeat < 20 ? 30 : 60);

    if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.mediaRewind) {
      _seekBy(-step);
    } else if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.mediaFastForward) {
      _seekBy(step);
    } else if (e is KeyRepeatEvent) {
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause) {
      _error == null ? _togglePlay() : _retry();
    } else if ((k == LogicalKeyboardKey.channelUp ||
            k == LogicalKeyboardKey.mediaTrackNext) &&
        _hasNext) {
      _openAt(_index + 1);
    } else if ((k == LogicalKeyboardKey.channelDown ||
            k == LogicalKeyboardKey.mediaTrackPrevious) &&
        _index > 0) {
      _openAt(_index - 1);
    } else if (k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.contextMenu) {
      // Giù a pannello visibile (o Menu): audio e sottotitoli.
      _overlay || k == LogicalKeyboardKey.contextMenu
          ? _openTracks()
          : _showOverlay();
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _showOverlay();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_options,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return _exitVideo();
        if (_options) _closeOptions();
      },
      child: Scaffold(
        backgroundColor: VistaColors.video,
        body: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          // Col mouse basta muoversi sul video per vedere i controlli.
          child: MouseRegion(
            onHover: (_) {
              if (!_overlay) _showOverlay(autoHide: _playing);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _overlay
                  ? setState(() => _overlay = false)
                  : _showOverlay(autoHide: _playing),
              // Doppio clic: schermo intero sul PC; al tocco ±10 s.
              onDoubleTapDown: (d) {
                if (WindowMode.supported) {
                  WindowMode.toggle();
                  return;
                }
                final w = MediaQuery.sizeOf(context).width;
                _seekBy(d.localPosition.dx < w / 2 ? -10 : 10);
              },
              child: ValueListenableBuilder<bool>(
                valueListenable: PlayerPlatform.pip,
                builder: (context, pip, stack) => pip
                    ? PipView(
                        video: VistaVideo(
                          player: _player,
                          format: _user?.picture ?? PictureFormat.fit,
                        ),
                      )
                    : stack!,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    VistaVideo(
                      player: _player,
                      format: _user?.picture ?? PictureFormat.fit,
                    ),
                    if (_stats) PlayerStats(player: _player),
                    if (_buffering && _error == null)
                      PlayerLoading(raised: _overlay),
                    if (_error case (final title, final message))
                      EmptyState.error(
                        title: title,
                        message: message,
                        focusNode: _retryFocus,
                        onAction: _retry,
                      ),
                    AnimatedOpacity(
                      opacity: _overlay || _error != null ? 1 : 0,
                      duration: VistaMotion.fade(
                        context,
                        VistaMotion.overlayFade,
                      ),
                      curve: VistaMotion.overlayCurve,
                      child: ExcludeFocus(
                        excluding: !_overlay && _error == null,
                        child: IgnorePointer(
                          ignoring: !_overlay && _error == null,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Il messaggio d'errore sta al suo posto.
                              if (_error == null) _controls(),
                              if (!Device.isTv)
                                const Align(
                                  alignment: Alignment.topLeft,
                                  child: PlayerBackButton(),
                                ),
                              const Align(
                                alignment: Alignment.topRight,
                                child: FullScreenButton(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    PlayerOptionsPanel(
                      open: _options,
                      title: _item.title,
                      sections: _options
                          ? [
                              PlayerOptionSection('Episodi', [
                                if (_hasNext)
                                  PlayerOption(
                                    icon: VistaIcons.skipNext,
                                    label: 'Episodio successivo',
                                    detail: widget.items[_index + 1].subtitle,
                                    onTap: () => _goTo(_index + 1),
                                  ),
                                if (_index > 0)
                                  PlayerOption(
                                    icon: VistaIcons.skipPrevious,
                                    label: 'Episodio precedente',
                                    detail: widget.items[_index - 1].subtitle,
                                    onTap: () => _goTo(_index - 1),
                                  ),
                              ]),
                              ...trackSections(
                                _player,
                                _tracks,
                                _track,
                                onPicked: _closeOptions,
                                onReopen: () =>
                                    _openAt(_index, from: _position),
                              ),
                              if (_user case final u?)
                                pictureSection(u, onPicked: _closeOptions),
                              PlayerOptionSection.choice(
                                icon: VistaIcons.speed,
                                'Velocità',
                                [
                                  for (final r in _rates)
                                    PlayerOption(
                                      label: r == 1
                                          ? 'Normale'
                                          : '${'$r'.replaceFirst('.0', '').replaceFirst('.', ',')}×',
                                      selected: r == _rate,
                                      onTap: () => _setRate(r),
                                    ),
                                ],
                              ),
                              PlayerOptionSection('Altro', [
                                SleepTimer.option(
                                  context,
                                  onClose: _closeOptions,
                                ),
                                if (_user case final u?)
                                  ...videoOptions(
                                    u,
                                    onStats: () {
                                      _closeOptions();
                                      setState(() => _stats = !_stats);
                                    },
                                    onReopen: () {
                                      _closeOptions();
                                      _openAt(_index, from: _position);
                                    },
                                  ),
                                if (_canPip)
                                  PlayerOption(
                                    icon: VistaIcons.pictureInPictureAlt,
                                    label: PlayerPlatform.pipLabel,
                                    onTap: () {
                                      _closeOptions();
                                      PlayerPlatform.enterPip();
                                    },
                                  ),
                                if (PlayerPlatform.hasExternalPlayer)
                                  PlayerOption(
                                    icon: VistaIcons.openInNew,
                                    label: 'Apri con un altro player',
                                    onTap: () {
                                      _closeOptions();
                                      _openExternal();
                                    },
                                  ),
                              ]),
                            ]
                          : const [],
                      onClose: _closeOptions,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _controls() {
    final t = Theme.of(context).textTheme;
    // Sul telefono, anche ruotato: misure piccole e niente tasti da ricordare.
    final layout = VistaLayout.of(context);
    final wide = !layout.compact;
    return PlayerPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: VistaSpace.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                VistaIconButton.play(
                  playing: _playing,
                  size: wide
                      ? VistaSize.playButton
                      : VistaSize.playButtonCompact,
                  onPressed: _togglePlay,
                ),
                const SizedBox(width: VistaSpace.s16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleLarge,
                      ),
                      if (_item.subtitle.isNotEmpty)
                        Text(
                          _item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(
                            color: VistaColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: VistaSpace.s8),
                VistaIconButton(
                  icon: VistaIcons.subtitles,
                  tooltip: 'Audio e sottotitoli',
                  onPressed: _openTracks,
                ),
                if (_hasNext) ...[
                  const SizedBox(width: VistaSpace.s8),
                  VistaIconButton(
                    icon: VistaIcons.skipNext,
                    tooltip: 'Episodio successivo',
                    onPressed: () => _openAt(_index + 1),
                  ),
                ],
              ],
            ),
            const SizedBox(height: VistaSpace.s4),
            ValueListenableBuilder<int>(
              valueListenable: _tick,
              builder: (_, _, _) {
                final total = _duration.inMilliseconds;
                final progress = total == 0
                    ? 0.0
                    : _position.inMilliseconds / total;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VistaSeekBar(
                      progress: progress,
                      playing: _playing && !_buffering && _overlay,
                      onSeek: _seekToFraction,
                    ),
                    Row(
                      children: [
                        Text(_fmt(_position), style: t.bodySmall),
                        const Spacer(),
                        if (wide && layout.width >= VistaSize.mediumMinWidth)
                          Text.rich(
                            TextSpan(
                              children: [
                                // Icone: ◀ e ▶ come testo diventano emoji.
                                _key(VistaIcons.chevronLeft),
                                _key(VistaIcons.chevronRight),
                                const TextSpan(text: ' 10 s · OK pausa · '),
                                _key(VistaIcons.expandMore),
                                const TextSpan(text: ' audio e sottotitoli'),
                              ],
                            ),
                            semanticsLabel:
                                'Sinistra e destra 10 secondi, OK pausa, '
                                'giù audio e sottotitoli',
                            style: t.bodySmall?.copyWith(
                              color: VistaColors.textSecondary,
                            ),
                          ),
                        const Spacer(),
                        Text(
                          _duration == Duration.zero
                              ? '--:--'
                              : _fmt(_duration),
                          style: t.bodySmall,
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  static WidgetSpan _key(IconData icon) => WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: Icon(
      icon,
      size: VistaSize.iconSmall,
      color: VistaColors.textSecondary,
    ),
  );

  static String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }
}
