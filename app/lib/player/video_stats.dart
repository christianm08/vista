import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import '../tokens.dart';

/// Dati tecnici del video in riproduzione, letti da mpv una volta al secondo.
///
/// Serve a capire da dove vengono i rallentamenti: se `hwdec` è `no` la
/// decodifica è software (CPU debole = scatti); se i fotogrammi persi sono
/// del decoder il problema è nel decoding, se sono del video (`vo`) è nel
/// disegno a schermo; se i fps reali sono sotto quelli del flusso, il
/// dispositivo non regge quel flusso.
class VideoStatsOverlay extends StatefulWidget {
  const VideoStatsOverlay({super.key, required this.player});

  final Player player;

  @override
  State<VideoStatsOverlay> createState() => _VideoStatsOverlayState();
}

class _VideoStatsOverlayState extends State<VideoStatsOverlay> {
  static const _props = <(String, String)>[
    ('Decodifica', 'hwdec-current'),
    ('Codec', 'video-codec'),
    ('Risoluzione', 'video-params/dw'), // completata con dh
    ('FPS del flusso', 'container-fps'),
    ('FPS reali', 'estimated-vf-fps'),
    ('Persi dal decoder', 'decoder-frame-drop-count'),
    ('Persi dallo schermo', 'frame-drop-count'),
    ('Sfasamento audio (s)', 'avsync'),
    ('Bitrate video (kb/s)', 'video-bitrate'),
    ('Buffer (s)', 'demuxer-cache-duration'),
  ];

  Timer? _timer;
  Map<String, String> _values = const {};

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final p = widget.player.platform;
    if (p is! NativePlayer) return;
    final next = <String, String>{};
    for (final (_, key) in _props) {
      try {
        next[key] = await p.getProperty(key);
      } catch (_) {
        next[key] = '';
      }
    }
    try {
      next['dh'] = await p.getProperty('video-params/dh');
    } catch (_) {}
    if (mounted) setState(() => _values = next);
  }

  String _format(String key, String raw) {
    if (raw.isEmpty) return '–';
    switch (key) {
      case 'video-params/dw':
        return '$raw×${_values['dh'] ?? '?'}';
      case 'container-fps':
      case 'estimated-vf-fps':
      case 'avsync':
      case 'demuxer-cache-duration':
        final v = double.tryParse(raw);
        return v == null ? raw : v.toStringAsFixed(key == 'avsync' ? 3 : 1);
      case 'video-bitrate':
        final v = double.tryParse(raw);
        return v == null ? raw : (v / 1000).round().toString();
      default:
        return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: VistaColors.text,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Align(
      alignment: Alignment.topLeft,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(VistaSpace.s16),
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: VistaScrims.onVideo,
                borderRadius: BorderRadius.circular(VistaRadius.chip),
              ),
              child: Padding(
                padding: const EdgeInsets.all(VistaSpace.s12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (label, key) in _props)
                      Text(
                        '$label: ${_format(key, _values[key] ?? '')}',
                        style: style,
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
}
