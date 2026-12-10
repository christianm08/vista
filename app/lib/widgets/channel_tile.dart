import 'package:flutter/material.dart';
// import 'package:vista_resolver/vista_resolver.dart';

import '../theme.dart';

// import 'channel_logo.dart';
// import 'focus_card.dart';

// /// Scheda di un canale live: logo, numero, nome, flussi e qualità migliore.
// class ChannelTile extends StatelessWidget {
//   const ChannelTile({
//     super.key,
//     required this.channel,
//     required this.onTap,
//     this.onLongPress,
//     this.autofocus = false,
//   });
//
//   final Channel channel;
//   final VoidCallback onTap;
//
//   /// Tocco lungo o tasto Menu del telecomando: impostazioni del canale.
//   final VoidCallback? onLongPress;
//   final bool autofocus;
//
//   @override
//   Widget build(BuildContext context) {
//     final t = Theme.of(context).textTheme;
//     final best = channel.bestQuality;
//     return FocusCard(
//       autofocus: autofocus,
//       radius: VistaRadius.card,
//       padding: const EdgeInsets.all(12),
//       onTap: onTap,
//       onLongPress: onLongPress,
//       child: Row(
//         children: [
//           ChannelLogo(channel: channel, size: 56),
//           const SizedBox(width: 12),
//           Expanded(
//             child: Column(
//               mainAxisAlignment: MainAxisAlignment.center,
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   '${channel.number}  ${channel.name}',
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
//                 ),
//                 const SizedBox(height: 4),
//                 Text(
//                   channel.streams.length > 1
//                       ? '${channel.streams.length} flussi'
//                       : '1 flusso',
//                   style: t.bodySmall?.copyWith(
//                     color: VistaColors.textSecondary,
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           if (best != Quality.auto) Pill(best.label),
//         ],
//       ),
//     );
//   }
// }

/// Etichetta a pillola con l'accento (qualità, voto…).
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.filled = false});
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      // padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      padding: const EdgeInsets.symmetric(
        horizontal: VistaSpace.s8,
        vertical: VistaSpace.s4,
      ),
      decoration: BoxDecoration(
        color: filled ? VistaColors.accent : null,
        borderRadius: BorderRadius.circular(VistaRadius.full),
        // border: Border.all(color: VistaColors.accent.withValues(alpha: 0.6)),
        border: Border.all(color: VistaColors.accent),
      ),
      child: Text(
        label,
        // style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: ...),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: filled ? VistaColors.onAccent : VistaColors.accent,
        ),
      ),
    );
  }
}
