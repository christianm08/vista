import 'package:flutter/material.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/channel_tile.dart';
// import '../widgets/focus_card.dart';
import '../widgets/list_titles.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';

/// Canali della fonte corrente, letti da [SourceStore.library] così le
/// schermate restano aggiornate dopo ogni modifica.
List<Channel> channelsOf(SourceStore store) =>
    store.library.value?.catalog.live.channels ?? const [];

bool channelMatches(Channel c, String q) {
  if (q.isEmpty) return true;
  final s = q.toLowerCase();
  return c.name.toLowerCase().contains(s) || c.key.contains(s);
}

// Versione precedente di adminPagePadding e adminTitle (valori a mano, titolo w800):
// EdgeInsets adminPagePadding(BuildContext context) {
//   final wide = MediaQuery.sizeOf(context).width >= 900;
//   return EdgeInsets.fromLTRB(
//     wide ? 48 : 16,
//     wide ? 32 : 16,
//     wide ? 48 : 16,
//     40,
//   );
// }
//
// Widget adminTitle(BuildContext context, String text, [String? subtitle]) {
//   final t = Theme.of(context).textTheme;
//   return Column(
//     crossAxisAlignment: CrossAxisAlignment.start,
//     children: [
//       Text(
//         text,
//         style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
//       ),
//       if (subtitle != null) ...[
//         const SizedBox(height: 6),
//         Text(
//           subtitle,
//           style: t.bodyMedium?.copyWith(color: VistaColors.textSecondary),
//         ),
//       ],
//     ],
//   );
// }

EdgeInsets adminPagePadding(BuildContext context) {
  final wide = MediaQuery.sizeOf(context).width >= VistaSize.mediumMinWidth;
  return EdgeInsets.fromLTRB(
    wide ? VistaSpace.s48 : VistaSpace.s16,
    wide ? VistaSpace.s32 : VistaSpace.s16,
    wide ? VistaSpace.s48 : VistaSpace.s16,
    VistaSpace.s48,
  );
}

Widget adminBack(BuildContext context) {
  if (VistaLayout.of(context).tv) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(right: VistaSpace.s16),
    child: VistaIconButton(
      icon: Icons.arrow_back_rounded,
      tooltip: 'Indietro',
      onPressed: () => Navigator.of(context).maybePop(),
    ),
  );
}

Widget adminTitle(BuildContext context, String text, [String? subtitle]) {
  final t = Theme.of(context).textTheme;
  return Row(
    children: [
      adminBack(context),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: t.headlineSmall),
            if (subtitle != null) ...[
              const SizedBox(height: VistaSpace.s8),
              Text(
                subtitle,
                style: t.bodyMedium?.copyWith(color: VistaColors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

// Widget adminTitle(BuildContext context, String text, [String? subtitle]) {
//   final t = Theme.of(context).textTheme;
//   return Column(
//     crossAxisAlignment: CrossAxisAlignment.start,
//     children: [
//       Text(text, style: t.headlineSmall),
//       if (subtitle != null) ...[
//         const SizedBox(height: VistaSpace.s8),
//         Text(
//           subtitle,
//           style: t.bodyMedium?.copyWith(color: VistaColors.textSecondary),
//         ),
//       ],
//     ],
//   );
// }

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
      // c.sourceNames.length == 1 ? '1 voce' : '${c.sourceNames.length} voci',
      plural(c.sourceNames.length, 'voce', 'voci'),
      if (mergedCount > 0)
        // mergedCount == 1 ? '1 canale unito' : '$mergedCount canali uniti',
        plural(mergedCount, 'canale unito', 'canali uniti'),
      cleanGroupName(c.group),
    ];
    // Versione precedente del corpo (FocusCard, valori a mano):
    //     return VistaCenterOnFocus(
    //       child: FocusCard(
    //         autofocus: autofocus,
    //         radius: VistaRadius.card,
    //         focusScale: 1.0,
    //         fill: checked == true
    //             ? VistaColors.surfaceSelected
    //             : VistaColors.surface,
    //         padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    //         onTap: onTap,
    //         onLongPress: onLongPress,
    //         child: Row(
    //           children: [
    //             if (checked != null) ...[
    //               Icon(
    //                 checked!
    //                     ? Icons.check_box_rounded
    //                     : Icons.check_box_outline_blank_rounded,
    //                 color: checked!
    //                     ? VistaColors.accent
    //                     : VistaColors.textSecondary,
    //               ),
    //               const SizedBox(width: 12),
    //             ],
    //             SizedBox(
    //               width: 40,
    //               child: Text(
    //                 '${c.number}',
    //                 style: t.labelLarge?.copyWith(
    //                   fontWeight: FontWeight.w800,
    //                   color: c.renumbered
    //                       ? VistaColors.accent
    //                       : VistaColors.textSecondary,
    //                 ),
    //               ),
    //             ),
    //             Opacity(
    //               opacity: c.hidden ? 0.45 : 1,
    //               child: ChannelLogo(channel: c, size: 48),
    //             ),
    //             const SizedBox(width: 14),
    //             Expanded(
    //               child: Column(
    //                 crossAxisAlignment: CrossAxisAlignment.start,
    //                 children: [
    //                   Text(
    //                     c.name,
    //                     maxLines: 1,
    //                     overflow: TextOverflow.ellipsis,
    //                     style: t.titleSmall?.copyWith(
    //                       fontWeight: FontWeight.w700,
    //                       color: c.hidden ? VistaColors.textSecondary : null,
    //                     ),
    //                   ),
    //                   Text(
    //                     notes.join(' · '),
    //                     maxLines: 1,
    //                     overflow: TextOverflow.ellipsis,
    //                     style: t.bodySmall?.copyWith(
    //                       color: VistaColors.textSecondary,
    //                     ),
    //                   ),
    //                 ],
    //               ),
    //             ),
    //             if (AppScope.of(context).parental.isLocked(c))
    //               const Padding(
    //                 padding: EdgeInsets.only(left: 8),
    //                 child: Icon(
    //                   Icons.lock_outline_rounded,
    //                   size: 18,
    //                   color: VistaColors.accent,
    //                 ),
    //               ),
    //             if (c.customLogo.isNotEmpty)
    //               const Padding(
    //                 padding: EdgeInsets.only(left: 8),
    //                 child: Pill('icona'),
    //               ),
    //             if (c.hidden)
    //               Padding(
    //                 padding: const EdgeInsets.only(left: 8),
    //                 child: Pill(
    //                   c.groupHidden ? 'categoria nascosta' : 'nascosto',
    //                   filled: true,
    //                 ),
    //               ),
    //           ],
    //         ),
    //       ),
    //     );
    //   }
    // }

    return VistaCenterOnFocus(
      child: VistaFocusable(
        autofocus: autofocus,
        kind: VistaFocusKind.flat,
        radius: VistaRadius.card,
        fill: checked == true
            ? VistaColors.surfaceSelected
            : VistaColors.surface,
        activeFill: VistaColors.surfaceHigh,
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
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  color: checked!
                      ? VistaColors.accent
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
                    Icons.lock_outline_rounded,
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
