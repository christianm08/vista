import 'package:flutter/material.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../data/guide_builder.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_focus.dart';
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
    final channels = channelsOf(widget.store)
        .where(
          (c) =>
              c.key != widget.exclude && channelMatches(c, _search.text.trim()),
        )
        .toList();
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: adminPagePadding(context)
                  .copyWith(bottom: VistaSpace.s12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    adminTitle(
                      context,
                      'Quale canale unire?',
                      'Diventerà parte di ${displayName(widget.exclude)}.',
                    ),
                    const SizedBox(height: VistaSpace.s16),
                    TvTextField(controller: _search, hint: 'Cerca un canale'),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: adminPagePadding(context).copyWith(top: 0),
              sliver: channels.isEmpty
                  ? const SliverToBoxAdapter(
                      child: EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Nessun canale trovato',
                      ),
                    )
                  : SliverList.separated(
                      itemCount: channels.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: VistaSpace.s8),
                      itemBuilder: (_, i) => ChannelRow(
                        channel: channels[i],
                        autofocus: i == 0,
                        onTap: () => Navigator.of(context).pop(channels[i].key),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sceglie un canale fra quelli delle guide caricate; restituisce l'id XMLTV.
class EpgPickerScreen extends StatefulWidget {
  const EpgPickerScreen({
    super.key,
    // required this.guide,
    required this.channels,
    required this.current,
  });
  // final EpgGuide guide;
  final Future<List<GuideChannel>> channels;
  final String current;

  @override
  State<EpgPickerScreen> createState() => _EpgPickerScreenState();
}

class _EpgPickerScreenState extends State<EpgPickerScreen> {
  final _search = TextEditingController();
  // L'abbinamento attuale in cima, poi tutti per nome.
  // late final _all = widget.guide.channels.entries.toList()
  //   ..sort((a, b) {
  //     final current =
  //         (b.key == widget.current ? 1 : 0) - (a.key == widget.current ? 1 : 0);
  //     if (current != 0) return current;
  //     return a.value.toLowerCase().compareTo(b.value.toLowerCase());
  //   });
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

  // /// Titolo in onda su un canale della guida, per riconoscerlo.
  // String _onAir(String id, DateTime now) {
  //   for (final s in widget.guide.sources) {
  //     for (final p in s.programmes[id] ?? const <EpgProgramme>[]) {
  //       if (p.isOnAt(now)) return p.title;
  //     }
  //   }
  //   return '';
  // }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final e in _all)
        // if (q.isEmpty ||
        //     e.value.toLowerCase().contains(q) ||
        //     e.key.toLowerCase().contains(q))
        //   e,
        if (q.isEmpty ||
            e.name.toLowerCase().contains(q) ||
            e.id.toLowerCase().contains(q))
          e,
    ];
    // final now = DateTime.now();
    return Scaffold(
      body: SafeArea(
        child: FocusTraversalGroup(
          policy: VistaTraversalPolicy(),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: adminPagePadding(context)
                    .copyWith(bottom: VistaSpace.s12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      adminTitle(
                        context,
                        'Quale canale della guida?',
                        // '${_all.length} canali nelle guide caricate.',
                        _loaded == null
                            ? 'Leggo le guide…'
                            : '${_all.length} canali nelle guide caricate.',
                      ),
                      const SizedBox(height: VistaSpace.s16),
                      TvTextField(
                        controller: _search,
                        hint: 'Cerca per nome o id',
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: adminPagePadding(context).copyWith(top: 0),
                sliver: _loaded == null
                    ? const SliverToBoxAdapter(
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : shown.isEmpty
                    ? const SliverToBoxAdapter(
                        child: EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'Nessun canale trovato',
                        ),
                      )
                    : SliverList.separated(
                        itemCount: shown.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: VistaSpace.s8),
                        itemBuilder: (_, i) {
                          // final MapEntry(key: id, value: name) = shown[i];
                          final (:id, :name, :now) = shown[i];
                          return VistaCenterOnFocus(
                            child: VistaFocusable(
                              autofocus: i == 0,
                              kind: VistaFocusKind.flat,
                              radius: VistaRadius.card,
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
                                        // _onAir(id, now),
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
      ),
    );
  }
}
