import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../theme.dart';
import '../widgets/epg_guide.dart' show hhmm;
import '../widgets/vista_list.dart';
import '../widgets/vista_page.dart';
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
    final now = DateTime.now();
    final guide = AppScope.of(context).epg.guide.value;
    final programmes = [
      for (final p in guide.forChannel(channel, now: now).reversed)
        if (channel.canReplay(p.start, now)) p,
    ];
    return VistaPage(
      maxWidth: VistaSize.settingsList,
      builder: (context, page) => Column(
        children: [
          Padding(
            padding: page.copyWith(bottom: VistaSpace.s16),
            child: VistaPageHeader('Programmi passati', subtitle: channel.name),
          ),
          Expanded(
            child: programmes.isEmpty
                ? const EmptyState(
                    icon: VistaIcons.history,
                    title: 'Nessun programma passato',
                    message:
                        'La guida TV non ha i giorni scorsi di questo canale.',
                  )
                : ListView.separated(
                    padding: page.copyWith(top: VistaSpace.s8),
                    itemCount: programmes.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: VistaSize.groupGap),
                    itemBuilder: (context, i) {
                      final p = programmes[i];
                      return VistaListSegment(
                        first: i == 0,
                        last: i == programmes.length - 1,
                        child: VistaListTile(
                          icon: VistaIcons.replay,
                          title: p.title,
                          subtitle: _when(p, now),
                          autofocus: i == 0,
                          onTap: () => Navigator.pop(context, p),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
