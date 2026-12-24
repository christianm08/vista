import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/channel_dialogs.dart';
import '../widgets/list_titles.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_list.dart';
import '../widgets/vista_page.dart';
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

/// Spazio per l'anello del fuoco, che sta fuori dai chip delle categorie.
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
    if (!ok || !mounted) return;
    await AppScope.of(context).parental.renameGroup(from, name);
    if (mounted) setState(() => _category = name);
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
    final moving = channelsOf(_store).where((c) => keys.contains(c.key));
    if (!await allowMove(context, moving) || !mounted) return;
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
            bottom: false,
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
                final shown = filterChannels(inCategory, _search.text);
                final categories = [
                  (_allChannels, all.length),
                  if (hiddenCount > 0) (_hiddenChannels, hiddenCount),
                  ...groups,
                ];
                final edited =
                    _store.prefs.overrides.length + _store.prefs.merges.length;
                final header = VistaPageHeader(
                  'Canali',
                  subtitle:
                      '${plural(all.length, 'canale', 'canali')} in '
                      '${plural(groups.length, 'categoria', 'categorie')}'
                      '${hiddenCount > 0 ? ' · $hiddenCount nascosti' : ''}'
                      '${edited > 0 ? ' · $edited modifiche' : ''}.',
                );
                final search = TvTextField.search(
                  controller: _search,
                  hint: 'Cerca un canale',
                );
                final channels = _channelPane(inCategory, shown, [
                  for (final (g, _) in groups) g,
                ]);
                final pad = VistaLayout.of(context).page().copyWith(bottom: 0);
                if (!wide) {
                  return Padding(
                    padding: pad,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        const SizedBox(height: VistaSpace.s16),
                        search,
                        const SizedBox(height: VistaSpace.s12),
                        SizedBox(
                          height: VistaSize.minTouch + 2 * _ring,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            padding: const EdgeInsets.symmetric(
                              vertical: _ring,
                            ),
                            itemCount: categories.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: VistaSpace.s8),
                            itemBuilder: (_, i) =>
                                _categoryChip(categories[i], compact: true),
                          ),
                        ),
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
                      const SizedBox(height: VistaSpace.s16),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: VistaSize.categoryColumn,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  search,
                                  const SizedBox(height: VistaSpace.s12),
                                  Expanded(
                                    child: ListView.separated(
                                      padding: _listPad(context),
                                      itemCount: categories.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(
                                            height: VistaSize.groupGap,
                                          ),
                                      itemBuilder: (_, i) => _categoryChip(
                                        categories[i],
                                        autofocus: i == 0,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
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

  /// Gli elenchi arrivano fino in fondo allo schermo.
  EdgeInsets _listPad(BuildContext context) =>
      EdgeInsets.only(bottom: VistaLayout.of(context).page().bottom);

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
        kind: compact ? VistaFocusKind.flat : VistaFocusKind.item,
        radius: !compact
            ? VistaRadius.item
            : selected
            ? VistaRadius.full
            : VistaRadius.chip,
        fill: selected
            ? VistaColors.selected
            : (compact ? VistaColors.surfaceHigh : VistaColors.transparent),
        activeFill: selected
            ? VistaColors.selected
            : VistaColors.surfaceSelected,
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
                  VistaIcons.visibilityOff,
                  size: VistaSize.iconSmall,
                  color: selected ? VistaColors.onSelected : null,
                ),
                const SizedBox(width: VistaSpace.s8),
              ],
              if (compact)
                Text(
                  _label(id),
                  style: t.labelLarge?.copyWith(
                    color: selected ? VistaColors.onSelected : null,
                  ),
                )
              else
                Expanded(
                  child: Text(
                    _label(id),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge?.copyWith(
                      color: selected ? VistaColors.onSelected : null,
                    ),
                  ),
                ),
              const SizedBox(width: VistaSpace.s12),
              Text(
                '$count',
                style: t.labelMedium?.copyWith(
                  color: selected
                      ? VistaColors.onSelected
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
            icon: allSelected ? VistaIcons.deselect : VistaIcons.selectAll,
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
              icon: VistaIcons.visibilityOff,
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
              icon: VistaIcons.visibility,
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
              icon: VistaIcons.driveFileMove,
              label: 'Sposta in…',
              onPressed: _busy ? null : () => _moveSelected(groupOrder),
            ),
          VistaButton.tonal(label: 'Annulla', onPressed: _stopSelecting),
        ],
      );
    } else {
      final parental = AppScope.of(context).parental;
      final locked = parental.lockedGroups.contains(_category);
      final title = Column(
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
      );
      final actions = [
        if (realGroup)
          VistaButton.tonal(
            icon: groupHidden
                ? VistaIcons.visibility
                : VistaIcons.visibilityOff,
            label: groupHidden
                ? 'Mostra la categoria'
                : 'Nascondi la categoria',
            onPressed: _busy
                ? null
                : () => _setGroupHidden(_category, !groupHidden),
          ),
        if (realGroup && parental.enabled)
          VistaButton.tonal(
            icon: locked ? VistaIcons.lockOpen : VistaIcons.lock,
            label: locked ? 'Togli il PIN' : 'Proteggi col PIN',
            onPressed: () => _toggleGroupLock(_category),
          ),
        if (realGroup)
          VistaButton.tonal(
            icon: VistaIcons.edit,
            label: 'Rinomina',
            onPressed: _busy ? null : _renameGroup,
          ),
        if (realGroup && groupIndex > 0)
          VistaIconButton(
            icon: VistaIcons.arrowUpward,
            tooltip: 'Sposta la categoria più su',
            onPressed: _busy ? null : () => _moveGroup(groupOrder, -1),
          ),
        if (realGroup && groupIndex >= 0 && groupIndex < groupOrder.length - 1)
          VistaIconButton(
            icon: VistaIcons.arrowDownward,
            tooltip: 'Sposta la categoria più giù',
            onPressed: _busy ? null : () => _moveGroup(groupOrder, 1),
          ),
        if ((realGroup || _category == _hiddenChannels) && hiddenHere > 0)
          VistaButton.tonal(
            icon: VistaIcons.visibility,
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
      ];
      bar = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: title),
              if (inCategory.isNotEmpty)
                VistaButton.tonal(
                  focusNode: _selectFocus,
                  icon: VistaIcons.checklist,
                  label: 'Seleziona',
                  onPressed: () => _startSelecting(),
                ),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: VistaSpace.s12),
            Wrap(
              spacing: VistaSpace.s12,
              runSpacing: VistaSpace.s12,
              children: actions,
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar,
        const SizedBox(height: VistaSpace.s16),
        Expanded(
          child: shown.isEmpty
              ? EmptyState(
                  icon: _search.text.trim().isEmpty
                      ? VistaIcons.liveTv
                      : VistaIcons.searchOff,
                  title: _search.text.trim().isEmpty
                      ? 'Nessun canale in questa categoria'
                      : 'Nessun canale trovato',
                  message: _search.text.trim().isEmpty
                      ? ''
                      : 'Nessun risultato per "${_search.text.trim()}".',
                )
              : ListView.separated(
                  controller: _channelScroll,
                  padding: _listPad(context),
                  itemCount: shown.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: VistaSize.groupGap),
                  itemBuilder: (_, i) {
                    final c = shown[i];
                    return VistaListSegment(
                      first: i == 0,
                      last: i == shown.length - 1,
                      child: ChannelRow(
                        channel: c,
                        mergedCount: _store.prefs.mergedInto(c.key).length,
                        checked: _selecting ? _selected.contains(c.key) : null,
                        onTap: () => _selecting ? _toggle(c) : _openChannel(c),
                        // Menu: entra nella selezione; già dentro, porta
                        // alle azioni senza risalire tutto l'elenco.
                        onLongPress: () => _selecting
                            ? _selectAllFocus.requestFocus()
                            : _startSelecting(c),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
