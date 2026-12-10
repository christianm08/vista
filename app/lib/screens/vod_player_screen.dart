import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../app_scope.dart';
import '../data/source_store.dart';
import '../data/user_store.dart';
import '../data/window_mode.dart';
import '../player/options_panel.dart';
import '../player/platform_player.dart';
import '../player/video.dart';
import '../theme.dart';
import '../widgets/player_chrome.dart';
import '../widgets/vista_cards.dart';
import '../widgets/vista_controls.dart';
import 'shell.dart' show VistaLoading, showToast;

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
}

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

  final _player = Player();
  late final _video = vistaVideoController(_player);
  final _subs = <StreamSubscription<dynamic>>[];
  final _focus = FocusNode(debugLabel: 'vod');

  late int _index = widget.initialIndex;
  //   Duration _position = Duration.zero;
  Duration _position = Duration.zero;
  final _tick = ValueNotifier<int>(0);
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _buffering = true;
  bool _overlay = true;
  String? _error;
  Timer? _overlayTimer;
  int _repeat = 0; // tasti tenuti premuti: il salto cresce

  VodItem get _item => widget.items[_index];
  bool get _hasNext => _index + 1 < widget.items.length;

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
  }

  @override
  void initState() {
    super.initState();
    PlayerPlatform.enterVideo();
    _user = AppScope.of(context).user;
    PlayerPlatform.setAutoPip(true);
    PlayerPlatform.pip.addListener(_onPip);
    PlayerPlatform.canPip().then((v) {
      if (mounted) setState(() => _canPip = v);
    });
    _subs
      ..add(
        _player.stream.position.listen((p) {
          if (!mounted) return;
          // La posizione arriva molte volte al secondo: si ridisegna solo
          // quando cambia il secondo mostrato (o dopo un salto).
          final redraw = p.inSeconds != _position.inSeconds;
          _position = p;
          //           if (redraw) setState(() {});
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
          if (mounted) setState(() => _duration = d);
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
          if (_duration > Duration.zero) _position = _duration;
          _saveProgress(force: true);
          if (_hasNext) _openAt(_index + 1);
        }),
      )
      ..add(
        _player.stream.error.listen((e) {
          // Mai l'URL a schermo: con Xtream contiene le credenziali.
          if (mounted) {
            setState(
              () => _error =
                  'Impossibile riprodurre questo contenuto.\n${redactError(e)}',
            );
          }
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
    PlayerPlatform.exitVideo();
    PlayerPlatform.pip.removeListener(_onPip);
    PlayerPlatform.setAutoPip(false);
    PlayerPlatform.exitPip();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    _focus.dispose();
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
      // ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(...)));
      showToast(
        context,
        Platform.isWindows
            ? 'Installa VLC per aprire i titoli con un altro player.'
            : 'Nessun altro player installato.',
      );
    }
  }

  void _openAt(int i) {
    if (i != _index) _saveProgress(force: true);
    setState(() {
      _index = i;
      _error = null;
      _position = Duration.zero;
      _duration = Duration.zero;
      _buffering = true;
    });
    _showOverlay();
    _player.open(streamMedia(context, _item.url, start: _item.startAt));
  }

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
    _player.seek(target);
    //     setState(() => _position = target);
    _position = target;
    _tick.value++;
    _showOverlay();
  }

  void _seekToFraction(double f) {
    if (_duration == Duration.zero) return;
    _player.seek(_duration * f.clamp(0.0, 1.0));
    _showOverlay();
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
      _togglePlay();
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
        if (!didPop && _options) _closeOptions();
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
                        video: formattedVideo(
                          _video,
                          _user?.picture ?? PictureFormat.fit,
                        ),
                      )
                    : stack!,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    formattedVideo(_video, _user?.picture ?? PictureFormat.fit),
                    // if (_buffering && _error == null)
                    //   const Center(child: CircularProgressIndicator()),
                    if (_buffering && _error == null) const VistaLoading(),
                    // if (_error != null) _message(_error!),
                    if (_error != null) PlayerMessage(_error!),
                    AnimatedOpacity(
                      opacity: _overlay ? 1 : 0,
                      // duration: VistaMotion.overlayFade,
                      duration: VistaMotion.fade(
                        context,
                        VistaMotion.overlayFade,
                      ),
                      curve: VistaMotion.overlayCurve,
                      child: ExcludeFocus(
                        excluding: !_overlay,
                        child: IgnorePointer(
                          ignoring: !_overlay,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _controls(),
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
                              ...trackSections(
                                _player,
                                _tracks,
                                _track,
                                onPicked: _closeOptions,
                              ),
                              if (_user case final u?)
                                pictureSection(u, onPicked: _closeOptions),
                              PlayerOptionSection('Altro', [
                                if (_canPip)
                                  PlayerOption(
                                    icon: Icons.picture_in_picture_alt_rounded,
                                    label: PlayerPlatform.pipLabel,
                                    onTap: () {
                                      _closeOptions();
                                      PlayerPlatform.enterPip();
                                    },
                                  ),
                                if (PlayerPlatform.hasExternalPlayer)
                                  PlayerOption(
                                    icon: Icons.open_in_new_rounded,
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

  // Versione precedente di _message e _controls (icone con GestureDetector, valori a mano):
  //   Widget _message(String text) => Center(
  //     child: VistaPanel(
  //       padding: const EdgeInsets.all(24),
  //       fill: VistaScrims.onVideo,
  //       child: ConstrainedBox(
  //         constraints: const BoxConstraints(maxWidth: 460),
  //         child: Text(text, textAlign: TextAlign.center),
  //       ),
  //     ),
  //   );
  //
  //   Widget _controls() {
  //     final t = Theme.of(context).textTheme;
  //     final wide = MediaQuery.sizeOf(context).width >= 900;
  //     final total = _duration.inMilliseconds;
  //     final progress = total == 0 ? 0.0 : _position.inMilliseconds / total;
  //     return SafeArea(
  //       child: Padding(
  //         padding: EdgeInsets.all(wide ? 40 : 16),
  //         child: Align(
  //           alignment: Alignment.bottomCenter,
  //           child: VistaPanel(
  //             radius: VistaRadius.card,
  //             fill: VistaScrims.onVideo,
  //             padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
  //             child: Column(
  //               mainAxisSize: MainAxisSize.min,
  //               crossAxisAlignment: CrossAxisAlignment.start,
  //               children: [
  //                 Row(
  //                   children: [
  //                     GestureDetector(
  //                       onTap: _togglePlay,
  //                       child: Icon(
  //                         _playing
  //                             ? Icons.pause_rounded
  //                             : Icons.play_arrow_rounded,
  //                         size: 40,
  //                       ),
  //                     ),
  //                     const SizedBox(width: 12),
  //                     Expanded(
  //                       child: Column(
  //                         crossAxisAlignment: CrossAxisAlignment.start,
  //                         children: [
  //                           Text(
  //                             _item.title,
  //                             maxLines: 1,
  //                             overflow: TextOverflow.ellipsis,
  //                             style: t.titleLarge?.copyWith(
  //                               fontWeight: FontWeight.w800,
  //                             ),
  //                           ),
  //                           if (_item.subtitle.isNotEmpty)
  //                             Text(
  //                               _item.subtitle,
  //                               maxLines: 1,
  //                               overflow: TextOverflow.ellipsis,
  //                               style: t.bodySmall?.copyWith(
  //                                 color: VistaColors.textSecondary,
  //                               ),
  //                             ),
  //                         ],
  //                       ),
  //                     ),
  //                     GestureDetector(
  //                       onTap: _openTracks,
  //                       child: const Padding(
  //                         padding: EdgeInsets.only(left: 12),
  //                         child: Icon(Icons.subtitles_outlined, size: 28),
  //                       ),
  //                     ),
  //                     if (_hasNext)
  //                       GestureDetector(
  //                         onTap: () => _openAt(_index + 1),
  //                         child: const Padding(
  //                           padding: EdgeInsets.only(left: 12),
  //                           child: Icon(Icons.skip_next_rounded, size: 32),
  //                         ),
  //                       ),
  //                   ],
  //                 ),
  //                 const SizedBox(height: 14),
  //                 _SeekBar(progress: progress, onSeek: _seekToFraction),
  //                 const SizedBox(height: 8),
  //                 Row(
  //                   children: [
  //                     Text(_fmt(_position), style: t.bodySmall),
  //                     const Spacer(),
  //                     if (wide)
  //                       Text(
  //                         '◀ ▶ 10 s · OK pausa · ▼ audio e sottotitoli',
  //                         style: t.bodySmall?.copyWith(
  //                           color: VistaColors.textSecondary,
  //                         ),
  //                       ),
  //                     const Spacer(),
  //                     Text(
  //                       _duration == Duration.zero ? '--:--' : _fmt(_duration),
  //                       style: t.bodySmall,
  //                     ),
  //                   ],
  //                 ),
  //               ],
  //             ),
  //           ),
  //         ),
  //       ),
  //     );
  //   }

  Widget _controls() {
    final t = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= VistaSize.mediumMinWidth;
    //     final total = _duration.inMilliseconds;
    //     final progress = total == 0 ? 0.0 : _position.inMilliseconds / total;
    //     return SafeArea(
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(wide ? VistaSpace.s48 : VistaSpace.s16),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: VistaPanel(
            radius: VistaRadius.card,
            fill: VistaScrims.onVideo,
            padding: const EdgeInsets.symmetric(
              horizontal: VistaSpace.s24,
              vertical: VistaSpace.s16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    VistaIconButton(
                      icon: _playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      tooltip: _playing ? 'Pausa' : 'Riproduci',
                      onPressed: _togglePlay,
                    ),
                    const SizedBox(width: VistaSpace.s12),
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
                      icon: Icons.subtitles_outlined,
                      tooltip: 'Audio e sottotitoli',
                      onPressed: _openTracks,
                    ),
                    if (_hasNext) ...[
                      const SizedBox(width: VistaSpace.s8),
                      VistaIconButton(
                        icon: Icons.skip_next_rounded,
                        tooltip: 'Episodio successivo',
                        onPressed: () => _openAt(_index + 1),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: VistaSpace.s12),
                //                 _SeekBar(progress: progress, onSeek: _seekToFraction),
                //                 const SizedBox(height: VistaSpace.s8),
                //                 Row(
                //                   children: [
                //                     Text(_fmt(_position), style: t.bodySmall),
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
                        _SeekBar(progress: progress, onSeek: _seekToFraction),
                        const SizedBox(height: VistaSpace.s8),
                        Row(
                          children: [
                            Text(_fmt(_position), style: t.bodySmall),
                            const Spacer(),
                            if (wide)
                              Text(
                                '◀ ▶ 10 s · OK pausa · ▼ audio e sottotitoli',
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
        ),
      ),
    );
  }

  static String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }
}

// Versione precedente di _SeekBar (altezze a mano) e di PlayerBackButton (ora in widgets/player_chrome.dart):
// /// Barra di avanzamento: si tocca o si trascina per saltare.
// class _SeekBar extends StatelessWidget {
//   const _SeekBar({required this.progress, required this.onSeek});
//   final double progress;
//   final ValueChanged<double> onSeek;
//
//   @override
//   Widget build(BuildContext context) {
//     return LayoutBuilder(
//       builder: (context, c) {
//         void seek(double dx) => onSeek(dx / c.maxWidth);
//         return GestureDetector(
//           behavior: HitTestBehavior.opaque,
//           onTapUp: (d) => seek(d.localPosition.dx),
//           onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
//           child: SizedBox(
//             height: 20,
//             child: Center(
//               child: ClipRRect(
//                 borderRadius: BorderRadius.circular(VistaRadius.full),
//                 child: SizedBox(
//                   height: 6,
//                   child: Stack(
//                     fit: StackFit.expand,
//                     children: [
//                       const ColoredBox(color: VistaColors.surfaceSelected),
//                       FractionallySizedBox(
//                         alignment: Alignment.centerLeft,
//                         widthFactor: progress.clamp(0.0, 1.0),
//                         child: const ColoredBox(color: VistaColors.accent),
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//             ),
//           ),
//         );
//       },
//     );
//   }
// }
//
// /// Freccia "Indietro" per mouse e tocco (su TV c'è il tasto del telecomando).
// class PlayerBackButton extends StatelessWidget {
//   const PlayerBackButton({super.key});
//
//   @override
//   Widget build(BuildContext context) => SafeArea(
//     child: Padding(
//       padding: const EdgeInsets.all(12),
//       child: IconButton(
//         tooltip: 'Indietro',
//         style: IconButton.styleFrom(backgroundColor: VistaScrims.onVideo),
//         onPressed: () => Navigator.of(context).maybePop(),
//         icon: const Icon(Icons.arrow_back_rounded),
//       ),
//     ),
//   );
// }

/// Barra di avanzamento: si tocca o si trascina per saltare.
class _SeekBar extends StatelessWidget {
  const _SeekBar({required this.progress, required this.onSeek});
  final double progress;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        void seek(double dx) => onSeek(dx / c.maxWidth);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => seek(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
          child: SizedBox(
            height: VistaSize.seekTouch,
            child: Center(child: VistaProgressBar(progress)),
          ),
        );
      },
    );
  }
}
