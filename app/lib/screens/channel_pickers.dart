import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../data/guide_builder.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_list.dart';
import '../widgets/vista_page.dart';
import 'channel_admin_common.dart';
import 'shell.dart' show EmptyState;

// =============================================================================
// Scelta del canale da unire
// =============================================================================

class ChannelPickerScreen extends StatefulWidget {
  const ChannelPickerScreen({
    super.key,
    required this.store,
    required this.exclude,
  });
  final SourceStore store;
  final String exclude;

  @override
  State<ChannelPickerScreen> createState() => _ChannelPickerScreenState();
}

class _ChannelPickerScreenState extends State<ChannelPickerScreen> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final channels = filterChannels(
      channelsOf(widget.store).where((c) => c.key != widget.exclude),
      _search.text,
    );
    return VistaPage(
      maxWidth: VistaSize.settingsList,
      builder: (context, page) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: page.copyWith(bottom: VistaSpace.s16),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  VistaPageHeader(
                    'Quale canale unire?',
                    subtitle:
                        'Diventerà parte di ${displayName(widget.exclude)}.',
                  ),
                  const SizedBox(height: VistaSpace.s16),
                  TvTextField.search(
                    controller: _search,
                    hint: 'Cerca un canale',
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: page.copyWith(top: 0),
            sliver: channels.isEmpty
                ? const SliverToBoxAdapter(
                    child: EmptyState(
                      icon: VistaIcons.searchOff,
                      title: 'Nessun canale trovato',
                    ),
                  )
                : SliverList.separated(
                    itemCount: channels.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: VistaSize.groupGap),
                    itemBuilder: (_, i) => VistaListSegment(
                      first: i == 0,
                      last: i == channels.length - 1,
                      child: ChannelRow(
                        channel: channels[i],
                        autofocus: i == 0,
                        onTap: () => Navigator.of(context).pop(channels[i].key),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Sceglie un canale fra quelli delle guide caricate; restituisce l'id XMLTV.
class EpgPickerScreen extends StatefulWidget {
  const EpgPickerScreen({
    super.key,
    required this.channels,
    required this.current,
  });
  final Future<List<GuideChannel>> channels;
  final String current;

  @override
  State<EpgPickerScreen> createState() => _EpgPickerScreenState();
}

class _EpgPickerScreenState extends State<EpgPickerScreen> {
  final _search = TextEditingController();
  List<GuideChannel>? _loaded;
  List<GuideChannel> get _all => _loaded ?? const [];

  Future<void> _load() async {
    List<GuideChannel> list;
    try {
      list = await widget.channels;
    } catch (_) {
      list = const [];
    }
    list = [...list]
      ..sort((a, b) {
        final current =
            (b.id == widget.current ? 1 : 0) - (a.id == widget.current ? 1 : 0);
        if (current != 0) return current;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    if (mounted) setState(() => _loaded = list);
  }

  @override
  void initState() {
    super.initState();
    _load();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final e in _all)
        if (q.isEmpty ||
            e.name.toLowerCase().contains(q) ||
            e.id.toLowerCase().contains(q))
          e,
    ];
    return VistaPage(
      maxWidth: VistaSize.settingsList,
      builder: (context, page) => FocusTraversalGroup(
        policy: VistaTraversalPolicy(),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: page.copyWith(bottom: VistaSpace.s16),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    VistaPageHeader(
                      'Quale canale della guida?',
                      subtitle: _loaded == null
                          ? 'Leggo le guide…'
                          : '${_all.length} canali nelle guide caricate.',
                    ),
                    const SizedBox(height: VistaSpace.s16),
                    TvTextField.search(
                      controller: _search,
                      hint: 'Cerca per nome o id',
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: page.copyWith(top: 0),
              sliver: _loaded == null
                  ? const SliverToBoxAdapter(
                      child: Center(child: VistaSpinner()),
                    )
                  : shown.isEmpty
                  ? const SliverToBoxAdapter(
                      child: EmptyState(
                        icon: VistaIcons.searchOff,
                        title: 'Nessun canale trovato',
                      ),
                    )
                  : SliverList.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: VistaSize.groupGap),
                      itemBuilder: (_, i) {
                        final (:id, :name, :now) = shown[i];
                        return VistaCenterOnFocus(
                          child: VistaFocusable(
                            autofocus: i == 0,
                            kind: VistaFocusKind.item,
                            corners: VistaListSegment.corners(
                              first: i == 0,
                              last: i == shown.length - 1,
                            ),
                            activeRadius: VistaRadius.card,
                            fill: VistaColors.surface,
                            activeFill: VistaColors.surfaceHigh,
                            onTap: () => Navigator.of(context).pop(id),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: VistaSpace.s16,
                                vertical: VistaSpace.s12,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.titleSmall,
                                  ),
                                  Text(
                                    metaLine([
                                      if (id == widget.current) 'attuale',
                                      id,
                                      now,
                                    ]),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.bodySmall?.copyWith(
                                      color: VistaColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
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
