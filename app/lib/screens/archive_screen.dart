import 'package:flutter/material.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../theme.dart';
import '../widgets/epg_guide.dart' show hhmm;
import '../widgets/vista_controls.dart';
import '../widgets/vista_list.dart';
import 'shell.dart' show EmptyState;

/// I programmi già andati in onda che si possono rivedere, dal più recente.
/// Restituisce quello scelto.
class ArchiveScreen extends StatelessWidget {
  const ArchiveScreen({super.key, required this.channel});
  final Channel channel;

  static const _days = ['lun', 'mar', 'mer', 'gio', 'ven', 'sab', 'dom'];

  static String _when(EpgProgramme p, DateTime now) {
    final d = p.start.toLocal();
    final day = DateUtils.isSameDay(d, now)
        ? 'Oggi'
        : '${_days[d.weekday - 1]} ${d.day}/${d.month}';
    return '$day · ${hhmm(p.start)} – ${hhmm(p.stop)}';
  }

  @override
  Widget build(BuildContext context) {
    final g = VistaLayout.of(context).gutter;
    final now = DateTime.now();
    final guide = AppScope.of(context).epg.guide.value;
    final programmes = [
      for (final p in guide.forChannel(channel, now: now).reversed)
        if (channel.canReplay(p.start, now)) p,
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(g, VistaSpace.s24, g, VistaSpace.s8),
              child: Row(
                children: [
                  VistaIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Indietro',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: VistaSpace.s16),
                  Expanded(
                    child: Text(
                      'Programmi passati · ${channel.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: programmes.isEmpty
                  ? const EmptyState(
                      icon: Icons.history_rounded,
                      title: 'Nessun programma passato',
                      message: 'La guida TV non ha i giorni scorsi di questo canale.',
                    )
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        g,
                        VistaSpace.s8,
                        g,
                        VistaSpace.s48,
                      ),
                      itemCount: programmes.length,
                      itemBuilder: (context, i) {
                        final p = programmes[i];
                        return VistaListTile(
                          icon: Icons.replay_rounded,
                          title: p.title,
                          subtitle: _when(p, now),
                          autofocus: i == 0,
                          onTap: () => Navigator.pop(context, p),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
