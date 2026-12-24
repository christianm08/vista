import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/channel_tile.dart';
import '../widgets/list_titles.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_list.dart';

/// Canali della fonte corrente, letti da [SourceStore.library] così le
/// schermate restano aggiornate dopo ogni modifica.
List<Channel> channelsOf(SourceStore store) =>
    store.library.value?.catalog.live.channels ?? const [];

final _folded = Expando<String>();

/// I canali che contengono tutte le parole di [q], senza badare ad accenti e
/// maiuscole. Il nome semplificato si calcola una volta per canale: le liste
/// ne hanno decine di migliaia e si filtra a ogni lettera.
List<Channel> filterChannels(Iterable<Channel> channels, String q) {
  final words = foldText(q).split(' ').where((w) => w.isNotEmpty).toList();
  return [
    for (final c in channels)
      if (words.every((_folded[c] ??= foldText('${c.name} ${c.key}')).contains))
        c,
  ];
}

class ChannelRow extends StatelessWidget {
  const ChannelRow({
    super.key,
    required this.channel,
    required this.onTap,
    this.onLongPress,
    this.mergedCount = 0,
    this.autofocus = false,
    this.checked,
  });

  final Channel channel;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final int mergedCount;
  final bool autofocus;

  /// In modalità selezione: se il canale è selezionato; `null` altrimenti.
  final bool? checked;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = channel;
    final notes = [
      if (c.renamed) 'era "${displayName(c.key)}"',
      plural(c.streams.length, 'flusso', 'flussi'),
      if (mergedCount > 0) plural(mergedCount, 'canale unito', 'canali uniti'),
      cleanGroupName(c.group),
    ];

    return VistaCenterOnFocus(
      child: VistaFocusable(
        autofocus: autofocus,
        kind: VistaFocusKind.item,
        corners: VistaListSegment.cornersOf(context),
        activeRadius: VistaRadius.card,
        fill: checked == true ? VistaColors.selected : VistaColors.surface,
        activeFill: checked == true
            ? VistaColors.selected
            : VistaColors.surfaceHigh,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.s12,
            vertical: VistaSpace.s8,
          ),
          child: Row(
            children: [
              if (checked != null) ...[
                Icon(
                  checked!
                      ? VistaIcons.checkBox
                      : VistaIcons.checkBoxOutlineBlank,
                  fill: checked! ? 1 : 0,
                  color: checked!
                      ? VistaColors.onSelected
                      : VistaColors.textSecondary,
                ),
                const SizedBox(width: VistaSpace.s12),
              ],
              SizedBox(
                width: VistaSize.channelNumber,
                child: Text(
                  '${c.number}',
                  style: t.labelLarge?.copyWith(
                    color: c.renumbered
                        ? VistaColors.accent
                        : VistaColors.textSecondary,
                  ),
                ),
              ),
              Opacity(
                opacity: c.hidden ? VistaOpacity.dim : 1,
                child: ChannelLogo(channel: c, size: VistaSize.channelRowLogo),
              ),
              const SizedBox(width: VistaSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall?.copyWith(
                        color: c.hidden ? VistaColors.textSecondary : null,
                      ),
                    ),
                    Text(
                      notes.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall?.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (AppScope.of(context).parental.isLocked(c))
                const Padding(
                  padding: EdgeInsets.only(left: VistaSpace.s8),
                  child: Icon(
                    VistaIcons.lock,
                    size: VistaSize.iconSmall,
                    color: VistaColors.accent,
                  ),
                ),
              if (c.customLogo.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(left: VistaSpace.s8),
                  child: Pill('icona'),
                ),
              if (c.hidden)
                Padding(
                  padding: const EdgeInsets.only(left: VistaSpace.s8),
                  child: Pill(
                    c.groupHidden ? 'categoria nascosta' : 'nascosto',
                    filled: true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
