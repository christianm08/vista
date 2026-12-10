import 'package:flutter/material.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/channel_dialogs.dart';
// import '../widgets/focus_card.dart';
import '../widgets/list_titles.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
import 'channel_admin_common.dart';
import 'channel_edit_screen.dart';
import 'shell.dart' show EmptyState, showToast;

/// Categorie speciali (le altre sono i gruppi della lista).
const _allChannels = '\u0000tutti';
const _hiddenChannels = '\u0000nascosti';

/// Gestione dei canali: a sinistra le categorie della lista, a destra i loro
/// canali. Da un canale si apre la modifica; con "Seleziona" (o tenendo
/// premuto un canale, o col tasto Menu) se ne scelgono più d'uno per
/// nasconderli o mostrarli insieme.
class ChannelSettingsScreen extends StatefulWidget {
  const ChannelSettingsScreen({super.key, required this.store});
  final SourceStore store;

  @override
  State<ChannelSettingsScreen> createState() => _ChannelSettingsScreenState();
}

/// Spazio attorno agli elenchi: l'anello del fuoco sta fuori dalla voce.
const _ring = VistaFocus.ringGap + VistaFocus.ringWidth;

class _ChannelSettingsScreenState extends State<ChannelSettingsScreen> {
  /// Nomi delle categorie come si leggono (vedi [groupLabels]).
  var _names = <String, String>{};
  final _search = TextEditingController();
  final _channelScroll = ScrollController();
  String _category = _allChannels;
  bool _selecting = false;
  final _selected = <String>{};

  /// "Seleziona" e "Seleziona tutti": quando la barra cambia, il fuoco del
  /// telecomando passa dall'uno all'altro invece di perdersi. Due nodi
  /// distinti, così il pulsante nuovo riceve il fuoco e mostra l'anello.
  final _selectFocus = FocusNode();
  final _selectAllFocus = FocusNode();
  bool _busy = false;

  SourceStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    _channelScroll.dispose();
    _selectFocus.dispose();
    _selectAllFocus.dispose();
    super.dispose();
  }

  /// Categorie nell'ordine scelto dall'utente (le altre come nella lista),
  /// con quanti canali hanno.
  List<(String, int)> _groups(List<Channel> all) {
    final counts = <String, int>{};
    for (final c in all) {
      counts[c.group] = (counts[c.group] ?? 0) + 1;
    }
    return [
      for (final g in _store.prefs.orderGroups(counts.keys)) (g, counts[g]!),
    ];
  }

  /// Salva una modifica alle preferenze dei canali e mostra [done].
  Future<bool> _save(
    ChannelPrefs Function(ChannelPrefs) change,
    String done,
  ) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await _store.updatePrefs(change(_store.prefs));
      _toast(done);
      return true;
    } catch (e) {
      _toast('Modifica non salvata: ${redactError(e)}');
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _renameGroup() async {
    final from = _category;
    final name = await askText(
      context,
      title: 'Rinomina categoria',
      hint: 'Nome della categoria',
      initial: from,
      message: 'Se scegli il nome di un\'altra categoria, le due si uniscono.',
    );
    if (name == null || name.isEmpty || name == from || !mounted) return;
    final ok = await _save(
      (p) => p.renameGroup(from, name),
      'Categoria rinominata in "$name".',
    );
    if (ok && mounted) setState(() => _category = name);
  }

  Future<void> _setGroupHidden(String group, bool hide) => _save(
    (p) => p.setGroupHidden(group, hide),
    hide
        ? 'Categoria "${_label(group)}" nascosta, anche per i canali che '
              'arriveranno.'
        : 'Categoria "${_label(group)}" di nuovo visibile.',
  );

  /// Protegge col PIN (o libera) la categoria scelta. Togliere un blocco
  /// chiede il PIN.
  Future<void> _toggleGroupLock(String group) async {
    final parental = AppScope.of(context).parental;
    final locked = parental.lockedGroups.contains(group);
    if (locked &&
        !await parental.unlock(
          context,
          reason: 'Serve il PIN per sbloccare.',
        )) {
      return;
    }
    await parental.setGroupLocked(group, !locked);
    if (mounted) setState(() {});
    _toast(
      locked
          ? 'Categoria "${_label(group)}" non più protetta.'
          : 'Categoria "${_label(group)}" protetta dal PIN.',
    );
  }

  Future<void> _moveGroup(List<String> order, int delta) => _save(
    (p) => p.moveGroup(order, _category, delta),
    delta < 0 ? 'Categoria spostata più su.' : 'Categoria spostata più giù.',
  );

  Future<void> _moveSelected(List<String> groups) async {
    final keys = _selected.toList();
    if (keys.isEmpty) return;
    final to = await pickGroup(context, groups: groups, canReset: true);
    if (to == null || !mounted) return;
    final ok = await _save(
      (p) {
        var next = p;
        for (final k in keys) {
          next = next.moveToGroup(k, to);
        }
        return next;
      },
      to.isEmpty
          ? 'Canali tornati nella categoria della lista.'
          : (keys.length == 1
                ? '1 canale spostato in "$to".'
                : '${keys.length} canali spostati in "$to".'),
    );
    if (ok && mounted) _stopSelecting();
  }

  String _label(String category) => switch (category) {
    _allChannels => 'Tutti i canali',
    _hiddenChannels => 'Nascosti',
    '' => 'Senza categoria',
    final g => _names[g] ?? cleanGroupName(g),
  };

  /// Canali della categoria scelta (non filtrati dalla ricerca).
  List<Channel> _inCategory(List<Channel> all) => switch (_category) {
    _allChannels => all,
    _hiddenChannels => [
      for (final c in all)
        if (c.hidden) c,
    ],
    final g => [
      for (final c in all)
        if (c.group == g) c,
    ],
  };

  void _pickCategory(String id) {
    if (id == _category) return;
    setState(() {
      _category = id;
      _selected.clear();
    });
    if (_channelScroll.hasClients) _channelScroll.jumpTo(0);
  }

  void _toggle(Channel c) => setState(() {
    if (!_selected.remove(c.key)) _selected.add(c.key);
  });

  void _startSelecting([Channel? c]) {
    if (_selectFocus.hasFocus) _focusLater(_selectAllFocus);
    setState(() {
      _selecting = true;
      if (c != null) _selected.add(c.key);
    });
  }

  void _stopSelecting() {
    // Dalla barra (Annulla, un'azione) si torna su "Seleziona".
    if (FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<ChannelRow>() ==
        null) {
      _focusLater(_selectFocus);
    }
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  /// Il pulsante a fuoco sparisce: il fuoco va a [node] nella nuova barra.
  void _focusLater(FocusNode node) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) node.requestFocus();
      });

  Future<void> _setHidden(Iterable<String> keys, bool hide) async {
    final list = keys.toList();
    if (list.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await _store.updatePrefs(_store.prefs.setHiddenAll(list, hide));
      final n = list.length;
      _toast(
        hide
            // ? (n == 1 ? '1 canale nascosto.' : '$n canali nascosti.')
            ? '${plural(n, 'canale nascosto', 'canali nascosti')}.'
            : (n == 1
                  ? '1 canale di nuovo visibile.'
                  : '$n canali di nuovo visibili.'),
      );
      if (mounted) _stopSelecting();
    } catch (e) {
      _toast('Modifica non salvata: ${redactError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  //   void _toast(String text) {
  //     if (!mounted) return;
  //     ScaffoldMessenger.of(context)
  //       ..hideCurrentSnackBar()
  //       ..showSnackBar(
  //         SnackBar(content: Text(text), duration: VistaMotion.toast),
  //       );
  //   }

  void _toast(String text) {
    if (!mounted) return;
    showToast(context, text);
  }

  void _openChannel(Channel c) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ChannelEditScreen(store: _store, channelKey: c.key),
    ),
  );

  @override
  Widget build(BuildContext context) {
    //     final wide = Device.isTv || MediaQuery.sizeOf(context).width >= 700;
    final wide =
        Device.isTv ||
        MediaQuery.sizeOf(context).width >= VistaSize.compactMaxWidth;
    return PopScope(
      // Indietro prima esce dalla selezione, poi dalla pagina.
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _stopSelecting();
      },
      child: Scaffold(
        // Il fuoco non fa scorrere da solo: gli elenchi centrano la voce.
        body: FocusTraversalGroup(
          policy: VistaTraversalPolicy(),
          child: SafeArea(
            child: ValueListenableBuilder(
              valueListenable: _store.library,
              builder: (context, _, _) {
                final all = channelsOf(_store);
                final groups = _groups(all);
                _names = groupLabels([for (final (g, _) in groups) g]);
                final hiddenCount = all.where((c) => c.hidden).length;
                // La categoria scelta può sparire (lista aggiornata, nessun
                // canale più nascosto): si torna a "Tutti".
                if (_category != _allChannels &&
                    !(_category == _hiddenChannels && hiddenCount > 0) &&
                    !groups.any((g) => g.$1 == _category)) {
                  _category = _allChannels;
                }
                final inCategory = _inCategory(all);
                final q = _search.text.trim();
                final shown = [
                  for (final c in inCategory)
                    if (channelMatches(c, q)) c,
                ];
                final categories = [
                  (_allChannels, all.length),
                  if (hiddenCount > 0) (_hiddenChannels, hiddenCount),
                  ...groups,
                ];
                final edited =
                    _store.prefs.overrides.length + _store.prefs.merges.length;
                final header = adminTitle(
                  context,
                  'Canali',
                  '${all.length} canali in ${groups.length} categorie'
                      '${hiddenCount > 0 ? ' · $hiddenCount nascosti' : ''}'
                      '${edited > 0 ? ' · $edited modifiche' : ''}.',
                );
                final search = TvTextField(
                  controller: _search,
                  hint: 'Cerca un canale',
                  prefixIcon: const Icon(Icons.search_rounded),
                );
                final channels = _channelPane(inCategory, shown, [
                  for (final (g, _) in groups) g,
                ]);
                //                 final pad = adminPagePadding(context).copyWith(bottom: 16);
                final pad = adminPagePadding(context)
                    .copyWith(bottom: VistaSpace.s16);
                if (!wide) {
                  return Padding(
                    padding: pad,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        //                         const SizedBox(height: 14),
                        //                         search,
                        //                         const SizedBox(height: 12),
                        const SizedBox(height: VistaSpace.s16),
                        search,
                        const SizedBox(height: VistaSpace.s12),
                        SizedBox(
                          //                           height: 44 + 2 * _ring,
                          height: VistaSize.minTouch + 2 * _ring,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.all(_ring),
                            itemCount: categories.length,
                            separatorBuilder: (_, _) =>
                                //                                 const SizedBox(width: 8),
                                const SizedBox(width: VistaSpace.s8),
                            itemBuilder: (_, i) =>
                                _categoryChip(categories[i], compact: true),
                          ),
                        ),
                        //                         const SizedBox(height: 12),
                        //                         Expanded(child: channels),
                        const SizedBox(height: VistaSpace.s12),
                        Expanded(child: channels),
                      ],
                    ),
                  );
                }
                return Padding(
                  padding: pad,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      //                       const SizedBox(height: 18),
                      const SizedBox(height: VistaSpace.s16),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              //                               width: 300,
                              width: VistaSize.categoryColumn,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  search,
                                  //                                   const SizedBox(height: 12),
                                  //                                   Expanded(
                                  const SizedBox(height: VistaSpace.s12),
                                  Expanded(
                                    child: ListView.separated(
                                      padding: const EdgeInsets.all(_ring),
                                      itemCount: categories.length,
                                      separatorBuilder: (_, _) =>
                                          //                                           const SizedBox(height: 6),
                                          const SizedBox(height: VistaSpace.s8),
                                      itemBuilder: (_, i) => _categoryChip(
                                        categories[i],
                                        autofocus: i == 0,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            //                             const SizedBox(width: 24),
                            const SizedBox(width: VistaSpace.s24),
                            Expanded(child: channels),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  //   Widget _categoryChip(
  //     (String, int) category, {
  //     bool compact = false,
  //     bool autofocus = false,
  //   }) {
  //     final (id, count) = category;
  //     final t = Theme.of(context).textTheme;
  //     final selected = id == _category;
  //     return VistaCenterOnFocus(
  //       child: FocusCard(
  //         autofocus: autofocus,
  //         selected: selected,
  //         radius: compact ? VistaRadius.full : VistaRadius.card,
  //         focusScale: 1.0,
  //         outline: !compact || selected,
  //         fill: compact ? VistaColors.surface : VistaColors.transparent,
  //         padding: EdgeInsets.symmetric(
  //           horizontal: 14,
  //           vertical: compact ? 8 : 11,
  //         ),
  //         onTap: () => _pickCategory(id),
  //         child: Row(
  //           mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
  //           children: [
  //             if (id == _hiddenChannels ||
  //                 _store.prefs.hiddenGroups.contains(id)) ...[
  //               Icon(
  //                 Icons.visibility_off_outlined,
  //                 size: 18,
  //                 color: selected ? VistaColors.onAccent : null,
  //               ),
  //               const SizedBox(width: 8),
  //             ],
  //             if (compact)
  //               Text(
  //                 _label(id),
  //                 style: const TextStyle(fontWeight: FontWeight.w700),
  //               )
  //             else
  //               Expanded(
  //                 child: Text(
  //                   _label(id),
  //                   maxLines: 1,
  //                   overflow: TextOverflow.ellipsis,
  //                   style: const TextStyle(fontWeight: FontWeight.w700),
  //                 ),
  //               ),
  //             const SizedBox(width: 10),
  //             Opacity(opacity: 0.65, child: Text('$count', style: t.labelMedium)),
  //           ],
  //         ),
  //       ),
  //     );
  //   }

  Widget _categoryChip(
    (String, int) category, {
    bool compact = false,
    bool autofocus = false,
  }) {
    final (id, count) = category;
    final t = Theme.of(context).textTheme;
    final selected = id == _category;
    return VistaCenterOnFocus(
      child: VistaFocusable(
        autofocus: autofocus,
        kind: VistaFocusKind.flat,
        radius: compact ? VistaRadius.full : VistaRadius.card,
        fill: selected
            ? VistaColors.accent
            : (compact ? VistaColors.surface : VistaColors.transparent),
        activeFill: selected ? VistaColors.accent : VistaColors.surfaceHigh,
        onTap: () => _pickCategory(id),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: VistaSpace.s16,
            vertical: compact ? VistaSpace.s8 : VistaSpace.s12,
          ),
          child: Row(
            mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
            children: [
              if (id == _hiddenChannels ||
                  _store.prefs.hiddenGroups.contains(id)) ...[
                Icon(
                  Icons.visibility_off_outlined,
                  size: VistaSize.iconSmall,
                  color: selected ? VistaColors.onAccent : null,
                ),
                const SizedBox(width: VistaSpace.s8),
              ],
              if (compact)
                Text(
                  _label(id),
                  style: t.labelLarge?.copyWith(
                    color: selected ? VistaColors.onAccent : null,
                  ),
                )
              else
                Expanded(
                  child: Text(
                    _label(id),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge?.copyWith(
                      color: selected ? VistaColors.onAccent : null,
                    ),
                  ),
                ),
              const SizedBox(width: VistaSpace.s12),
              Text(
                '$count',
                style: t.labelMedium?.copyWith(
                  color: selected
                      ? VistaColors.onAccent
                      : VistaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Destra: barra con le azioni della categoria o della selezione, poi i
  /// canali.
  Widget _channelPane(
    List<Channel> inCategory,
    List<Channel> shown,
    List<String> groupOrder,
  ) {
    final t = Theme.of(context).textTheme;
    // Nascosti uno per uno (quelli della categoria nascosta si mostrano
    // mostrando la categoria).
    final hiddenHere = inCategory
        .where((c) => c.hidden && !c.groupHidden)
        .length;
    final groupHidden = _store.prefs.hiddenGroups.contains(_category);
    final groupIndex = groupOrder.indexOf(_category);
    final allSelected =
        shown.isNotEmpty && shown.every((c) => _selected.contains(c.key));
    final selectedChannels = [
      for (final c in inCategory)
        if (_selected.contains(c.key)) c,
    ];
    final canHide = selectedChannels.any((c) => !c.hidden);
    final canShow = selectedChannels.any((c) => c.hidden && !c.groupHidden);
    final realGroup = _category != _allChannels && _category != _hiddenChannels;

    //     final Widget bar;
    //     if (_selecting) {
    //       bar = Wrap(
    //         spacing: 10,
    //         runSpacing: 10,
    //         crossAxisAlignment: WrapCrossAlignment.center,
    //         children: [
    //           Text(
    //             _selected.isEmpty
    //                 ? 'Scegli i canali'
    //                 : (_selected.length == 1
    //                       ? '1 selezionato'
    //                       : '${_selected.length} selezionati'),
    //             style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
    //           ),
    //           if (Device.isTv)
    //             Text(
    //               'Menu: vai alle azioni',
    //               style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
    //             ),
    //           OutlinedButton.icon(
    //             focusNode: _selectAllFocus,
    //             onPressed: shown.isEmpty
    //                 ? null
    //                 : () => setState(() {
    //                     if (allSelected) {
    //                       _selected.removeAll(shown.map((c) => c.key));
    //                     } else {
    //                       _selected.addAll(shown.map((c) => c.key));
    //                     }
    //                   }),
    //             icon: Icon(
    //               allSelected ? Icons.deselect_rounded : Icons.select_all_rounded,
    //             ),
    //             label: Text(allSelected ? 'Deseleziona tutti' : 'Seleziona tutti'),
    //           ),
    //           // Solo le azioni che fanno qualcosa sui canali scelti.
    //           if (canHide)
    //             FilledButton.icon(
    //               onPressed: _busy
    //                   ? null
    //                   : () => _setHidden(
    //                       selectedChannels
    //                           .where((c) => !c.hidden)
    //                           .map((c) => c.key),
    //                       true,
    //                     ),
    //               icon: const Icon(Icons.visibility_off_outlined),
    //               label: const Text('Nascondi'),
    //             ),
    //           if (canShow)
    //             OutlinedButton.icon(
    //               onPressed: _busy
    //                   ? null
    //                   : () => _setHidden(
    //                       selectedChannels
    //                           .where((c) => c.hidden && !c.groupHidden)
    //                           .map((c) => c.key),
    //                       false,
    //                     ),
    //               icon: const Icon(Icons.visibility_outlined),
    //               label: const Text('Mostra'),
    //             ),
    //           if (_selected.isNotEmpty)
    //             OutlinedButton.icon(
    //               onPressed: _busy ? null : () => _moveSelected(groupOrder),
    //               icon: const Icon(Icons.drive_file_move_outline),
    //               label: const Text('Sposta in…'),
    //             ),
    //           TextButton(onPressed: _stopSelecting, child: const Text('Annulla')),
    //         ],
    //       );
    //     } else {
    //       bar = Wrap(
    //         spacing: 10,
    //         runSpacing: 10,
    //         crossAxisAlignment: WrapCrossAlignment.center,
    //         children: [
    //           Column(
    //             mainAxisSize: MainAxisSize.min,
    //             crossAxisAlignment: CrossAxisAlignment.start,
    //             children: [
    //               Text(
    //                 _label(_category),
    //                 style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    //               ),
    //               Text(
    //                 [
    //                   inCategory.length == 1
    //                       ? '1 canale'
    //                       : '${inCategory.length} canali',
    //                   if (groupHidden) 'categoria nascosta',
    //                   if (Device.isTv && inCategory.isNotEmpty)
    //                     "Menu su un canale: scegline più d'uno",
    //                   if (hiddenHere > 0 && _category != _hiddenChannels)
    //                     '$hiddenHere nascosti',
    //                 ].join(' · '),
    //                 style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
    //               ),
    //             ],
    //           ),
    //           const SizedBox(width: 6),
    //           if (inCategory.isNotEmpty)
    //             OutlinedButton.icon(
    //               focusNode: _selectFocus,
    //               onPressed: () => _startSelecting(),
    //               icon: const Icon(Icons.checklist_rounded),
    //               label: const Text('Seleziona'),
    //             ),
    //           if (realGroup)
    //             OutlinedButton.icon(
    //               onPressed: _busy
    //                   ? null
    //                   : () => _setGroupHidden(_category, !groupHidden),
    //               icon: Icon(
    //                 groupHidden
    //                     ? Icons.visibility_outlined
    //                     : Icons.visibility_off_outlined,
    //               ),
    //               label: Text(
    //                 groupHidden ? 'Mostra la categoria' : 'Nascondi la categoria',
    //               ),
    //             ),
    //           if (realGroup && AppScope.of(context).parental.enabled)
    //             OutlinedButton.icon(
    //               onPressed: () => _toggleGroupLock(_category),
    //               icon: Icon(
    //                 AppScope.of(context).parental.lockedGroups.contains(_category)
    //                     ? Icons.lock_open_rounded
    //                     : Icons.lock_outline_rounded,
    //               ),
    //               label: Text(
    //                 AppScope.of(context).parental.lockedGroups.contains(_category)
    //                     ? 'Togli il PIN'
    //                     : 'Proteggi col PIN',
    //               ),
    //             ),
    //           if (realGroup)
    //             OutlinedButton.icon(
    //               onPressed: _busy ? null : _renameGroup,
    //               icon: const Icon(Icons.edit_outlined),
    //               label: const Text('Rinomina'),
    //             ),
    //           if (realGroup && groupIndex > 0)
    //             IconButton.outlined(
    //               tooltip: 'Sposta la categoria più su',
    //               onPressed: _busy ? null : () => _moveGroup(groupOrder, -1),
    //               icon: const Icon(Icons.arrow_upward_rounded),
    //             ),
    //           if (realGroup &&
    //               groupIndex >= 0 &&
    //               groupIndex < groupOrder.length - 1)
    //             IconButton.outlined(
    //               tooltip: 'Sposta la categoria più giù',
    //               onPressed: _busy ? null : () => _moveGroup(groupOrder, 1),
    //               icon: const Icon(Icons.arrow_downward_rounded),
    //             ),
    //           if ((realGroup || _category == _hiddenChannels) && hiddenHere > 0)
    //             OutlinedButton.icon(
    //               onPressed: _busy
    //                   ? null
    //                   : () => _setHidden(
    //                       inCategory.where((c) => c.hidden).map((c) => c.key),
    //                       false,
    //                     ),
    //               icon: const Icon(Icons.visibility_outlined),
    //               label: Text(
    //                 _category == _hiddenChannels
    //                     ? 'Mostra tutti'
    //                     : 'Mostra i nascosti',
    //               ),
    //             ),
    //         ],
    //       );
    //     }

    final Widget bar;
    if (_selecting) {
      bar = Wrap(
        spacing: VistaSpace.s12,
        runSpacing: VistaSpace.s12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            _selected.isEmpty
                ? 'Scegli i canali'
                : (_selected.length == 1
                      ? '1 selezionato'
                      : '${_selected.length} selezionati'),
            style: t.titleMedium,
          ),
          if (Device.isTv)
            Text(
              'Menu: vai alle azioni',
              style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
            ),
          VistaButton.tonal(
            focusNode: _selectAllFocus,
            icon: allSelected
                ? Icons.deselect_rounded
                : Icons.select_all_rounded,
            label: allSelected ? 'Deseleziona tutti' : 'Seleziona tutti',
            onPressed: shown.isEmpty
                ? null
                : () => setState(() {
                    if (allSelected) {
                      _selected.removeAll(shown.map((c) => c.key));
                    } else {
                      _selected.addAll(shown.map((c) => c.key));
                    }
                  }),
          ),
          if (canHide)
            VistaButton.primary(
              icon: Icons.visibility_off_outlined,
              label: 'Nascondi',
              onPressed: _busy
                  ? null
                  : () => _setHidden(
                      selectedChannels
                          .where((c) => !c.hidden)
                          .map((c) => c.key),
                      true,
                    ),
            ),
          if (canShow)
            VistaButton.tonal(
              icon: Icons.visibility_outlined,
              label: 'Mostra',
              onPressed: _busy
                  ? null
                  : () => _setHidden(
                      selectedChannels
                          .where((c) => c.hidden && !c.groupHidden)
                          .map((c) => c.key),
                      false,
                    ),
            ),
          if (_selected.isNotEmpty)
            VistaButton.tonal(
              icon: Icons.drive_file_move_outline,
              label: 'Sposta in…',
              onPressed: _busy ? null : () => _moveSelected(groupOrder),
            ),
          VistaButton.tonal(label: 'Annulla', onPressed: _stopSelecting),
        ],
      );
    } else {
      final parental = AppScope.of(context).parental;
      final locked = parental.lockedGroups.contains(_category);
      bar = Wrap(
        spacing: VistaSpace.s12,
        runSpacing: VistaSpace.s12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_label(_category), style: t.titleLarge),
              Text(
                [
                  inCategory.length == 1
                      ? '1 canale'
                      : '${inCategory.length} canali',
                  if (groupHidden) 'categoria nascosta',
                  if (Device.isTv && inCategory.isNotEmpty)
                    "Menu su un canale: scegline più d'uno",
                  if (hiddenHere > 0 && _category != _hiddenChannels)
                    '$hiddenHere nascosti',
                ].join(' · '),
                style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
              ),
            ],
          ),
          if (inCategory.isNotEmpty)
            VistaButton.tonal(
              focusNode: _selectFocus,
              icon: Icons.checklist_rounded,
              label: 'Seleziona',
              onPressed: () => _startSelecting(),
            ),
          if (realGroup)
            VistaButton.tonal(
              icon: groupHidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              label: groupHidden
                  ? 'Mostra la categoria'
                  : 'Nascondi la categoria',
              onPressed: _busy
                  ? null
                  : () => _setGroupHidden(_category, !groupHidden),
            ),
          if (realGroup && parental.enabled)
            VistaButton.tonal(
              icon: locked
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded,
              label: locked ? 'Togli il PIN' : 'Proteggi col PIN',
              onPressed: () => _toggleGroupLock(_category),
            ),
          if (realGroup)
            VistaButton.tonal(
              icon: Icons.edit_outlined,
              label: 'Rinomina',
              onPressed: _busy ? null : _renameGroup,
            ),
          if (realGroup && groupIndex > 0)
            VistaIconButton(
              icon: Icons.arrow_upward_rounded,
              tooltip: 'Sposta la categoria più su',
              onPressed: _busy ? null : () => _moveGroup(groupOrder, -1),
            ),
          if (realGroup &&
              groupIndex >= 0 &&
              groupIndex < groupOrder.length - 1)
            VistaIconButton(
              icon: Icons.arrow_downward_rounded,
              tooltip: 'Sposta la categoria più giù',
              onPressed: _busy ? null : () => _moveGroup(groupOrder, 1),
            ),
          if ((realGroup || _category == _hiddenChannels) && hiddenHere > 0)
            VistaButton.tonal(
              icon: Icons.visibility_outlined,
              label: _category == _hiddenChannels
                  ? 'Mostra tutti'
                  : 'Mostra i nascosti',
              onPressed: _busy
                  ? null
                  : () => _setHidden(
                      inCategory.where((c) => c.hidden).map((c) => c.key),
                      false,
                    ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar,
        //         const SizedBox(height: 14),
        //         Expanded(
        //           child: shown.isEmpty
        const SizedBox(height: VistaSpace.s16),
        Expanded(
          child: shown.isEmpty
              //               ? Center(
              //                   child: Text(
              //                     _search.text.trim().isEmpty
              //                         ? 'Nessun canale in questa categoria.'
              //                         : 'Nessun canale trovato per "${_search.text.trim()}".',
              //                     style: t.bodyMedium?.copyWith(
              //                       color: VistaColors.textSecondary,
              //                     ),
              //                   ),
              //                 )
              ? EmptyState(
                  icon: _search.text.trim().isEmpty
                      ? Icons.live_tv_rounded
                      : Icons.search_off_rounded,
                  title: _search.text.trim().isEmpty
                      ? 'Nessun canale in questa categoria'
                      : 'Nessun canale trovato',
                  message: _search.text.trim().isEmpty
                      ? ''
                      : 'Nessun risultato per "${_search.text.trim()}".',
                )
              : ListView.separated(
                  controller: _channelScroll,
                  padding: const EdgeInsets.all(_ring),
                  itemCount: shown.length,
                  //                   separatorBuilder: (_, _) => const SizedBox(height: 8),
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: VistaSpace.s8),
                  itemBuilder: (_, i) {
                    final c = shown[i];
                    return ChannelRow(
                      channel: c,
                      mergedCount: _store.prefs.mergedInto(c.key).length,
                      checked: _selecting ? _selected.contains(c.key) : null,
                      onTap: () => _selecting ? _toggle(c) : _openChannel(c),
                      // Menu: entra nella selezione; già dentro, porta
                      // alle azioni senza risalire tutto l'elenco.
                      onLongPress: () => _selecting
                          ? _selectAllFocus.requestFocus()
                          : _startSelecting(c),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
