import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import '../data/user_store.dart';
import '../theme.dart';
import 'options_panel.dart';
import 'tv_player.dart';

List<PlayerOption> videoOptions(
  UserStore user, {
  required VoidCallback onStats,
  required VoidCallback onReopen,
}) => [
  if (Device.isTv) ...[
    PlayerOption(
      icon: VistaIcons.bolt,
      on: user.nativePlayer,
      label: user.nativePlayer ? 'Player nativo (attivo)' : 'Player nativo',
      detail: user.nativePlayer
          ? 'Se un video non va, torna a quello di riserva'
          : 'Video più fluido, diretto allo schermo',
      onTap: () {
        user.setNativePlayer(!user.nativePlayer);
        onReopen();
      },
    ),
    PlayerOption(
      icon: VistaIcons.sync,
      label: user.matchFrameRate
          ? 'Adatta la frequenza dello schermo (attiva)'
          : 'Adatta la frequenza dello schermo',
      detail: 'Meno scatti; lo schermo è nero un attimo',
      onTap: () {
        user.setMatchFrameRate(!user.matchFrameRate);
        onReopen();
      },
    ),
  ],
  PlayerOption(
    icon: VistaIcons.queryStats,
    label: 'Informazioni sul video',
    detail: 'Fotogrammi persi, decodifica, frequenza e buffer',
    onTap: onStats,
  ),
];

Future<List<(String, String)>> readStats(Player player) async {
  final p = player.platform;
  if (p is TvPlayer) {
    final mpv = p.mpv.value;
    return mpv == null ? _native(await p.stats()) : _mpv(mpv);
  }
  return _mpv(player);
}

List<(String, String)> _native(Map<String, Object?> s) {
  num n(String k) => s[k] is num ? s[k]! as num : 0;
  String type(String k) => '${s[k] ?? ''}'.split('/').last.toUpperCase();
  final asked = n('asked');
  return [
    ('Player', 'Nativo'),
    ('Decodifica', '${s['decoder'] ?? ''}'),
    ('Video', '${n('width')}×${n('height')} ${type('codec')}'),
    ('Audio', type('audio').replaceFirst('MP4A-LATM', 'AAC')),
    ('Fotogrammi al secondo', _rate(n('fps'))),
    (
      'Schermo',
      '${_rate(n('refresh'))} Hz '
          '(${asked > 0 ? 'chiesti ${_rate(asked)}' : 'nessuna richiesta'}, '
          'cambi ${n('switches')})',
    ),
    ('Fotogrammi persi', '${n('dropped')} su ${n('dropped') + n('rendered')}'),
    (
      'Buffer',
      '${decimal(n('buffered') / 1000)} s (vuoto ${n('stalls')} volte)',
    ),
    ('Audio interrotto', '${n('underruns')} volte, errori ${n('audioErrors')}'),
  ];
}

Future<List<(String, String)>> _mpv(Player player) async {
  final p = player.platform;
  if (p is! NativePlayer) return const [];
  Future<String> get(String name) async {
    try {
      return await p.getProperty(name);
    } catch (_) {
      return '';
    }
  }

  num n(String s) => num.tryParse(s) ?? 0;
  final hwdec = await get('hwdec-current');
  final lost = n(await get('frame-drop-count'));
  final late = n(await get('decoder-frame-drop-count'));
  return [
    ('Player', 'mpv'),
    ('Decodifica', hwdec.isEmpty || hwdec == 'no' ? 'Software' : hwdec),
    (
      'Video',
      '${await get('width')}×${await get('height')} '
          '${(await get('video-format')).toUpperCase()}',
    ),
    ('Audio', (await get('audio-codec-name')).toUpperCase()),
    (
      'Fotogrammi al secondo',
      '${_rate(n(await get('container-fps')))} '
          '(mostrati ${_rate(n(await get('estimated-vf-fps')))})',
    ),
    ('Fotogrammi persi', '${lost + late}'),
    ('Buffer', '${decimal(n(await get('demuxer-cache-duration')))} s'),
  ];
}

String _rate(num v) =>
    v <= 0 ? '…' : decimal(v, 3).replaceFirst(RegExp(r',?0+$'), '');

class PlayerStats extends StatefulWidget {
  const PlayerStats({super.key, required this.player});

  final Player player;

  @override
  State<PlayerStats> createState() => _PlayerStatsState();
}

class _PlayerStatsState extends State<PlayerStats> {
  late final Timer _timer;
  List<(String, String)> _rows = const [];

  @override
  void initState() {
    super.initState();
    _read();
    _timer = Timer.periodic(VistaMotion.stats, (_) => _read());
  }

  Future<void> _read() async {
    try {
      final rows = await readStats(widget.player);
      if (mounted) setState(() => _rows = rows);
    } catch (_) {
      return;
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final layout = VistaLayout.of(context);
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: layout.safe + const EdgeInsets.all(VistaSpace.s16),
          child: VistaPanel(
            fill: VistaScrims.onVideo,
            padding: const EdgeInsets.all(VistaSpace.s16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (name, value) in _rows)
                  Text(
                    '$name: $value',
                    style: t.bodySmall?.copyWith(color: VistaColors.text),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
