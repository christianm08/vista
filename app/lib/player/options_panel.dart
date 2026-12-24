import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import '../data/user_store.dart';
import '../theme.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_list.dart';
import 'hls.dart';
import 'side_panel.dart';

/// Una voce del menu del player.
class PlayerOption {
  const PlayerOption({
    required this.label,
    required this.onTap,
    this.detail = '',
    this.selected = false,
    this.icon,
    this.on = false,
    this.opens = false,
  });

  final String label;
  final String detail;

  /// La scelta attuale, in un gruppo [PlayerOptionSection.choice].
  final bool selected;
  final IconData? icon;

  /// L'azione è un interruttore acceso: icona piena.
  final bool on;

  /// Apre un'altra finestra con delle scelte.
  final bool opens;
  final VoidCallback onTap;
}

/// Un gruppo di voci. Con [icon] è una scelta fra alternative (qualità, audio…):
/// nel menu è una voce sola, col valore attuale, che apre l'elenco.
class PlayerOptionSection {
  const PlayerOptionSection(this.title, this.options) : icon = null;
  const PlayerOptionSection.choice(
    this.title,
    this.options, {
    required IconData this.icon,
  });
  final String title;
  final List<PlayerOption> options;
  final IconData? icon;
}

/// Menu interno del player: pannello a destra sopra il video, navigabile
/// col telecomando. All'apertura il focus va sulla prima voce.
class PlayerOptionsPanel extends StatefulWidget {
  const PlayerOptionsPanel({
    super.key,
    required this.open,
    required this.sections,
    required this.onClose,
    this.title = 'Opzioni',
  });

  final bool open;
  final List<PlayerOptionSection> sections;
  final VoidCallback onClose;
  final String title;

  @override
  State<PlayerOptionsPanel> createState() => _PlayerOptionsPanelState();
}

class _PlayerOptionsPanelState extends State<PlayerOptionsPanel> {
  var _opens = 0;
  var _shown = const <PlayerOptionSection>[];

  @override
  void didUpdateWidget(PlayerOptionsPanel old) {
    super.didUpdateWidget(old);
    if (widget.open && !old.open) _opens++;
  }

  /// Le scelte di seguito stanno in un gruppo solo, senza titolo: una voce
  /// ciascuna. Quelle con un'alternativa sola non compaiono.
  List<(String, List<PlayerOption>)> _groups(List<PlayerOptionSection> all) {
    final out = <(String, List<PlayerOption>)>[];
    var choices = false;
    for (final s in all) {
      final icon = s.icon;
      if (s.options.length < (icon == null ? 1 : 2)) continue;
      if (icon == null) {
        out.add((s.title, s.options));
      } else {
        final row = _choice(s, icon);
        choices ? out.last.$2.add(row) : out.add(('', [row]));
      }
      choices = icon != null;
    }
    return out;
  }

  PlayerOption _choice(PlayerOptionSection s, IconData icon) {
    final now = s.options.indexWhere((o) => o.selected);
    return PlayerOption(
      icon: icon,
      opens: true,
      label: s.title,
      detail: now < 0 ? 'Scegli' : s.options[now].label,
      onTap: () async {
        final i = await showVistaChoice<int>(
          context,
          title: s.title,
          values: [for (var i = 0; i < s.options.length; i++) i],
          current: now,
          label: (i) => s.options[i].label,
          detail: s.options.any((o) => o.detail.isNotEmpty)
              ? (i) => s.options[i].detail
              : null,
        );
        if (i != null) s.options[i].onTap();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.open;
    final title = widget.title;
    final onClose = widget.onClose;
    if (open) _shown = widget.sections;
    final groups = _groups(_shown);
    final t = Theme.of(context).textTheme;
    return PlayerSidePanel(
      open: open,
      width: VistaLayout.of(context).tv
          ? VistaSize.tvPlayerOptions
          : VistaSize.playerOptions,
      onClose: onClose,
      onHidden: () {
        if (!widget.open && mounted) setState(() => _shown = const []);
      },
      // Uno scope nuovo a ogni apertura: l'autofocus funziona
      // anche se il player aveva già il focus.
      child: FocusScope(
        key: ValueKey(_opens),
        child: ListView(
          padding: const EdgeInsets.all(VistaSpace.s16),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: VistaSpace.s8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.headlineSmall,
                    ),
                  ),
                  VistaIconButton(
                    icon: VistaIcons.close,
                    tooltip: 'Chiudi',
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            for (final (g, (title, options)) in groups.indexed) ...[
              if (title.isEmpty)
                const SizedBox(height: VistaSpace.s16)
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    VistaSpace.s8,
                    VistaSpace.s24,
                    VistaSpace.s8,
                    VistaSpace.s8,
                  ),
                  child: Text(
                    title,
                    style: t.labelLarge?.copyWith(
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ),
              VistaListGroup(
                children: [
                  for (final (i, o) in options.indexed)
                    _OptionRow(o, autofocus: open && g == 0 && i == 0),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Voce del menu: icona, nome e dettaglio (per le scelte, il valore attuale).
class _OptionRow extends StatelessWidget {
  const _OptionRow(this.o, {required this.autofocus});
  final PlayerOption o;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return VistaFocusable(
      autofocus: autofocus,
      kind: VistaFocusKind.item,
      corners: VistaListSegment.cornersOf(context, outer: VistaRadius.item),
      activeRadius: VistaRadius.item,
      fill: VistaColors.surfaceHigh,
      activeFill: VistaColors.surfaceSelected,
      onTap: o.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: VistaSize.minTouch),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.s12,
            vertical: VistaSpace.s8,
          ),
          child: Row(
            children: [
              if (o.icon case final icon?) ...[
                Icon(icon, size: VistaSize.icon, fill: o.on ? 1 : 0),
                const SizedBox(width: VistaSpace.s12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelLarge,
                    ),
                    if (o.detail.isNotEmpty)
                      Text(
                        o.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(
                          color: VistaColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (o.opens)
                const Icon(
                  VistaIcons.chevronRight,
                  size: VistaSize.iconSmall,
                  color: VistaColors.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _lang(String? l) {
  if (l == null || l.isEmpty) return '';
  const names = {
    'ita': 'Italiano',
    'it': 'Italiano',
    'eng': 'Inglese',
    'en': 'Inglese',
    'spa': 'Spagnolo',
    'es': 'Spagnolo',
    'fra': 'Francese',
    'fre': 'Francese',
    'fr': 'Francese',
    'deu': 'Tedesco',
    'ger': 'Tedesco',
    'de': 'Tedesco',
    'por': 'Portoghese',
    'pt': 'Portoghese',
    'jpn': 'Giapponese',
    'ja': 'Giapponese',
    'und': '',
  };
  return names[l.toLowerCase()] ?? l.toUpperCase();
}

/// Sezioni "Qualità video", "Audio" e "Sottotitoli" dalle tracce del flusso.
/// Le sezioni con una sola scelta reale non compaiono. [onReopen] riapre il
/// flusso da dove si è: serve per cambiare qualità con mpv.
List<PlayerOptionSection> trackSections(
  Player player,
  Tracks tracks,
  Track current, {
  required VoidCallback onPicked,
  required VoidCallback onReopen,
}) {
  final mpv = MpvPlayer.of(player);
  final video = [
    for (final v in tracks.video)
      if (v.id != 'no' && v.id != 'auto') v,
  ];
  // Dalla qualità più alta.
  video.sort((a, b) => (b.h ?? 0).compareTo(a.h ?? 0));
  final audio = [
    for (final a in tracks.audio)
      if (a.id != 'no' && a.id != 'auto') a,
  ];
  final subs = [
    for (final s in tracks.subtitle)
      if (s.id != 'no' && s.id != 'auto') s,
  ];
  void pick(void Function() f) {
    f();
    onPicked();
  }

  return [
    if (mpv != null && mpv.qualities.length > 1)
      PlayerOptionSection.choice(
        icon: VistaIcons.highQuality,
        'Qualità video',
        [
          for (final v in [null, ...mpv.qualities])
            PlayerOption(
              label: v == null ? 'Automatica' : '${v.height}p',
              detail: v == null
                  ? 'La migliore per questo schermo'
                  : '${decimal(v.bandwidth / 1000000)} Mbit/s',
              selected: v == (mpv.picked == null ? null : mpv.opened),
              onTap: () => pick(() {
                mpv.picked = v?.height;
                onReopen();
              }),
            ),
        ],
      )
    else if (video.length > 1)
      PlayerOptionSection.choice(
        icon: VistaIcons.highQuality,
        'Qualità video',
        [
          PlayerOption(
            label: 'Automatica',
            detail: 'Si adatta alla connessione',
            selected: current.video.id == 'auto',
            onTap: () => pick(() => player.setVideoTrack(VideoTrack.auto())),
          ),
          for (final (i, v) in video.indexed)
            PlayerOption(
              label: v.h != null && v.h! > 0
                  ? '${v.h}p'
                  : (v.title ?? 'Video ${i + 1}'),
              detail: [
                if (v.w != null && v.h != null) '${v.w}×${v.h}',
                if (v.bitrate != null && v.bitrate! > 0)
                  '${decimal(v.bitrate! / 1000000)} Mbit/s',
                if (v.codec != null) v.codec!.toUpperCase(),
              ].join(' · '),
              selected: current.video.id == v.id,
              onTap: () => pick(() => player.setVideoTrack(v)),
            ),
        ],
      ),
    if (audio.length > 1)
      PlayerOptionSection.choice(icon: VistaIcons.recordVoiceOver, 'Audio', [
        for (final (i, a) in audio.indexed)
          PlayerOption(
            label: [_lang(a.language), a.title ?? '']
                .where((s) => s.isNotEmpty)
                .join(' · ')
                .ifEmpty('Traccia ${i + 1}'),
            detail: [
              if (a.codec != null) a.codec!.toUpperCase(),
              if (a.channels != null) a.channels!,
            ].join(' · '),
            selected: current.audio.id == a.id,
            onTap: () => pick(() => player.setAudioTrack(a)),
          ),
      ]),
    PlayerOptionSection.choice(icon: VistaIcons.subtitles, 'Sottotitoli', [
      PlayerOption(
        label: 'Disattivati',
        selected: current.subtitle.id == 'no' || (subs.isEmpty),
        onTap: () => pick(() => player.setSubtitleTrack(SubtitleTrack.no())),
      ),
      for (final (i, s) in subs.indexed)
        PlayerOption(
          label: [_lang(s.language), s.title ?? '']
              .where((x) => x.isNotEmpty)
              .join(' · ')
              .ifEmpty('Sottotitoli ${i + 1}'),
          selected: current.subtitle.id == s.id,
          onTap: () => pick(() => player.setSubtitleTrack(s)),
        ),
    ]),
  ];
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Voci "Immagine": formato e zoom, salvati per tutti i player.
PlayerOptionSection pictureSection(
  UserStore user, {
  required VoidCallback onPicked,
}) => PlayerOptionSection.choice(icon: VistaIcons.aspectRatio, 'Immagine', [
  for (final p in PictureFormat.values)
    PlayerOption(
      label: p.label,
      detail: p.detail,
      selected: user.picture == p,
      onTap: () {
        user.setPicture(p);
        onPicked();
      },
    ),
]);
