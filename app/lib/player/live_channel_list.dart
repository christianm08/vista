import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_list.dart';
import 'side_panel.dart';

/// Elenco dei canali sopra il video (Sinistra nel player): si cambia canale
/// senza uscire.
///
/// Scorrimento e focus restano del player: [scroll] porta il canale in onda
/// al centro, [currentFocus] è la sua riga, così all'apertura il focus ci va.
class LiveChannelList extends StatelessWidget {
  const LiveChannelList({
    super.key,
    required this.open,
    required this.channels,
    required this.currentIndex,
    required this.guide,
    required this.now,
    required this.isFavorite,
    required this.scroll,
    required this.currentFocus,
    required this.onPick,
    required this.onToggleFavorite,
    required this.onClose,
  });

  final bool open;
  final List<Channel> channels;
  final int currentIndex;
  final EpgGuide? guide;
  final DateTime now;
  final bool Function(Channel) isFavorite;
  final ScrollController scroll;
  final FocusNode currentFocus;
  final ValueChanged<int> onPick;
  final ValueChanged<Channel> onToggleFavorite;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final layout = VistaLayout.of(context);
    return PlayerSidePanel(
      left: true,
      open: open,
      width: layout.tv
          ? VistaSize.tvPlayerChannelList
          : VistaSize.playerChannelList,
      onClose: onClose,
      // Col telecomando si resta nell'elenco: si esce con Indietro.
      child: FocusScope(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                VistaSpace.s24,
                VistaSpace.s24,
                VistaSpace.s24,
                VistaSpace.s12,
              ),
              child: Row(
                children: [
                  Text('Canali', style: t.headlineSmall),
                  const Spacer(),
                  VistaClock(
                    style: t.labelLarge?.copyWith(
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scroll,
                itemExtent: layout.channelRow,
                padding: const EdgeInsets.fromLTRB(
                  VistaSpace.s16,
                  0,
                  VistaSpace.s16,
                  VistaSpace.s16,
                ),
                itemCount: channels.length,
                itemBuilder: (_, i) => _item(t, layout, i),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(TextTheme t, VistaLayout layout, int i) {
    final c = channels[i];
    final onNow = guide?.nowOn(c, now: now);
    final playing = i == currentIndex;
    final faded = playing ? VistaColors.onSelected : VistaColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: VistaSize.groupGap),
      child: VistaFocusable(
        focusNode: playing ? currentFocus : null,
        kind: VistaFocusKind.item,
        corners: playing
            ? BorderRadius.circular(VistaRadius.item)
            : VistaListSegment.corners(
                first: i == 0,
                last: i == channels.length - 1,
                outer: VistaRadius.item,
              ),
        activeRadius: VistaRadius.item,
        fill: playing ? VistaColors.selected : VistaColors.surfaceHigh,
        activeFill: playing
            ? VistaColors.selected
            : VistaColors.surfaceSelected,
        onTap: () => onPick(i),
        onLongPress: () => onToggleFavorite(c),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.s12),
          child: Row(
            children: [
              SizedBox(
                width: layout.channelNumber,
                child: Text(
                  '${c.number}',
                  style: t.labelLarge?.copyWith(
                    color: faded,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              ChannelLogo(channel: c, size: layout.channelLogo),
              const SizedBox(width: VistaSpace.s12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall,
                    ),
                    if (onNow != null)
                      Text(
                        onNow.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(color: faded),
                      ),
                  ],
                ),
              ),
              if (isFavorite(c))
                Icon(
                  VistaIcons.star,
                  fill: 1,
                  size: VistaSize.iconSmall,
                  color: faded,
                  semanticLabel: 'Preferito',
                ),
            ],
          ),
        ),
      ),
    );
  }
}
