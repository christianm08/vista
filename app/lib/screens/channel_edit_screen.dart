import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../data/channel_logos.dart';
import '../app_scope.dart';
import '../data/image_cache.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/channel_dialogs.dart';
import '../widgets/channel_logo.dart';
import '../widgets/list_titles.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_list.dart';
import '../widgets/vista_page.dart';
import 'channel_admin_common.dart';
import 'channel_pickers.dart';
import 'shell.dart' show EmptyState, showToast;

// =============================================================================
// Modifica di un canale
// =============================================================================

/// Nome, icona e raggruppamento di un canale.
class ChannelEditScreen extends StatefulWidget {
  const ChannelEditScreen({
    super.key,
    required this.store,
    required this.channelKey,
  });

  final SourceStore store;
  final String channelKey;

  @override
  State<ChannelEditScreen> createState() => _ChannelEditScreenState();
}

class _ChannelEditScreenState extends State<ChannelEditScreen> {
  late final _name = TextEditingController(text: _channel?.name ?? '');
  late final _logoSearch = TextEditingController(
    text: displayName(widget.channelKey),
  );
  final _logoUrl = TextEditingController();
  late String _query = _logoSearch.text;
  Timer? _debounce;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _logoSearch.addListener(() {
      if (_logoSearch.text.trim() == _query) return;
      _debounce?.cancel();
      _debounce = Timer(VistaMotion.searchDebounce, () {
        if (mounted) setState(() => _query = _logoSearch.text.trim());
      });
    });
  }

  SourceStore get _store => widget.store;

  Channel? get _channel {
    for (final c in channelsOf(_store)) {
      if (c.key == widget.channelKey) return c;
    }
    return null;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _logoSearch.dispose();
    _logoUrl.dispose();
    super.dispose();
  }

  Future<void> _save(
    ChannelPrefs Function(ChannelPrefs) change,
    String done,
  ) async {
    setState(() => _busy = true);
    try {
      await _store.updatePrefs(change(_store.prefs));
      _toast(done);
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

  void _rename() {
    final name = _name.text.trim();
    final original = displayName(widget.channelKey);
    _save(
      (p) => p.rename(widget.channelKey, name == original ? '' : name),
      'Nome salvato.',
    );
  }

  void _resetName() {
    _name.text = displayName(widget.channelKey);
    _save(
      (p) => p.rename(widget.channelKey, ''),
      'Nome originale ripristinato.',
    );
  }

  void _setLogo(String url) => _save(
    (p) => p.setLogo(widget.channelKey, url),
    url.isEmpty ? 'Torna il logo automatico.' : 'Icona aggiornata.',
  );

  void _useLogoUrl() {
    final uri = Uri.tryParse(_logoUrl.text.trim());
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      _toast('Il link deve iniziare con http:// o https://');
      return;
    }
    _setLogo(uri.toString());
  }

  Future<void> _split(Channel c, String key) async {
    if (!await allowMove(context, [c]) || !mounted) return;
    await _save((p) => p.split(key), '${displayName(key)} separato.');
  }

  void _setEpg(String id) => _save(
    (p) => p.setEpg(widget.channelKey, id),
    id.isEmpty ? "Torna l'abbinamento automatico." : 'Guida aggiornata.',
  );

  Future<void> _pickEpg(String current) async {
    final channels = AppScope.of(context).epg.channels();
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => EpgPickerScreen(channels: channels, current: current),
      ),
    );
    if (picked != null) _setEpg(picked);
  }

  Future<void> _addChannel() async {
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            ChannelPickerScreen(store: _store, exclude: widget.channelKey),
      ),
    );
    if (picked == null || !mounted) return;
    // Unito a un canale libero, uno protetto si vedrebbe senza PIN.
    final from = channelsOf(_store).where((c) => c.key == picked);
    if (!await allowMove(context, from) || !mounted) return;
    await _save(
      (p) => p.merge(picked, widget.channelKey),
      '${displayName(picked)} unito a questo canale.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _store.library,
            AppScope.of(context).epg.guide,
          ]),
          builder: (context, _) {
            final c = _channel;
            if (c == null) {
              return EmptyState(
                icon: VistaIcons.linkOff,
                title: 'Questo canale non c\'è più',
                message: 'Forse è stato unito a un altro.',
                action: 'Indietro',
                onAction: () => Navigator.of(context).pop(),
                autofocus: true,
              );
            }
            return Stack(
              children: [
                ListView(
                  padding: VistaLayout.of(context)
                      .page(maxWidth: VistaSize.settingsList),
                  children: [
                    VistaPageHeader(
                      c.name,
                      leading: ChannelLogo(
                        channel: c,
                        size: VistaSize.channelHeaderLogo,
                      ),
                      subtitle: metaLine([
                        if (c.renamed) 'nella lista è "${displayName(c.key)}"',
                        plural(c.streams.length, 'flusso', 'flussi'),
                      ]),
                    ),
                    const SizedBox(height: VistaSpace.s24),
                    VistaListGroup(children: _settings(c)),
                    _section('Nome', _nameSection(c)),
                    _section('Icona', _logoSection(c)),
                    VistaListGroup(
                      title: 'Canali doppi',
                      children: _mergeSection(c),
                    ),
                  ],
                ),
                if (_busy)
                  const Positioned(
                    top: VistaSpace.s16,
                    right: VistaSpace.s16,
                    child: VistaSpinner(contained: true),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      VistaListHeader(title),
      VistaPanel(
        radius: VistaRadius.card,
        padding: const EdgeInsets.all(VistaSpace.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ],
  );

  Widget _note(String text) => Text(
    text,
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: VistaColors.textSecondary),
  );

  /// Interruttori e scelte del canale, una riga ciascuno.
  List<Widget> _settings(Channel c) {
    final group = c.group.isEmpty ? 'Senza categoria' : cleanGroupName(c.group);
    final parental = AppScope.of(context).parental;
    final locked = parental.lockedChannels.contains(c.key);
    final guide = AppScope.of(context).epg.guide.value;
    final id = guide.matchedId(c);
    final on = guide.nowOn(c);
    Widget toggle(bool value, VoidCallback onTap) => ExcludeFocus(
      child: Switch(value: value, onChanged: _busy ? null : (_) => onTap()),
    );
    void show() => _save(
      (p) => c.groupHidden
          ? p.setGroupHidden(c.group, false)
          : p.setHidden(widget.channelKey, !c.hidden),
      c.groupHidden
          ? 'Categoria "$group" di nuovo visibile.'
          : (c.hidden ? 'Canale di nuovo visibile.' : 'Canale nascosto.'),
    );
    return [
      VistaListTile(
        autofocus: true,
        icon: c.hidden ? VistaIcons.visibilityOff : VistaIcons.visibility,
        title: c.groupHidden ? 'Mostra la categoria "$group"' : 'Visibile',
        subtitle: c.groupHidden
            ? 'Il canale è nascosto perché lo è tutta la categoria.'
            : c.hidden
            ? 'Non compare nella TV in diretta né nella guida.'
            : 'Compare nella TV in diretta e nella guida.',
        trailing: toggle(!c.hidden, show),
        onTap: _busy ? null : show,
      ),
      if (parental.enabled)
        parental.lockedGroups.contains(c.group)
            ? VistaListTile(
                icon: VistaIcons.lock,
                title: 'Protetto dal PIN',
                subtitle: 'È protetta tutta la categoria "$group".',
              )
            : VistaListTile(
                icon: locked ? VistaIcons.lock : VistaIcons.lockOpen,
                title: 'Protetto dal PIN',
                subtitle: locked
                    ? 'Per guardarlo serve il PIN.'
                    : 'Chiunque può guardarlo.',
                trailing: toggle(locked, () => _toggleLock(c)),
                onTap: () => _toggleLock(c),
              ),
      VistaListTile(
        icon: VistaIcons.pin,
        title: 'Numero ${c.number}',
        subtitle: c.renumbered ? 'Scelto da te.' : 'Quello della lista.',
        onTap: _busy ? null : () => _changeNumber(c),
      ),
      VistaListTile(
        icon: VistaIcons.driveFileMove,
        title: 'Categoria',
        subtitle: group,
        onTap: _busy ? null : () => _changeGroup(c),
      ),
      VistaListTile(
        icon: VistaIcons.calendarViewWeek,
        title: 'Guida TV',
        subtitle: guide.isEmpty
            ? 'Nessuna guida caricata.'
            : id.isEmpty
            ? 'Nessun canale della guida abbinato.'
            : metaLine([
                '${guide.channels[id] ?? id}'
                    '${c.epgId.isEmpty ? '' : ' (scelto da te)'}',
                if (on != null) 'ora: ${on.title}',
              ]),
        onTap: _busy || guide.isEmpty ? null : () => _pickEpg(id),
      ),
      if (c.epgId.isNotEmpty)
        VistaListTile(
          icon: VistaIcons.sync,
          title: 'Torna alla guida automatica',
          subtitle: 'Vista abbina il canale alla guida dal nome.',
          chevron: false,
          onTap: _busy ? null : () => _setEpg(''),
        ),
    ];
  }

  Future<void> _toggleLock(Channel c) async {
    final parental = AppScope.of(context).parental;
    final locked = parental.lockedChannels.contains(c.key);
    if (locked &&
        !await parental.unlock(
          context,
          reason: 'Serve il PIN per sbloccare.',
        )) {
      return;
    }
    await parental.setChannelLocked(c.key, !locked);
    if (mounted) setState(() {});
    _toast(locked ? 'Canale non più protetto.' : 'Canale protetto dal PIN.');
  }

  Future<void> _changeNumber(Channel c) async {
    final n = await askChannelNumber(
      context,
      channelName: c.name,
      current: c.number,
      custom: c.renumbered,
    );
    if (n == null || !mounted) return;
    await _save(
      (p) => p.setNumber(widget.channelKey, n == 0 ? null : n),
      n == 0 ? 'Torna il numero della lista.' : 'Ora è il canale $n.',
    );
  }

  Future<void> _changeGroup(Channel c) async {
    final groups = <String>{for (final ch in channelsOf(_store)) ch.group};
    final moved =
        (_store.prefs.overrides[widget.channelKey]?.group ?? '').isNotEmpty;
    final to = await pickGroup(
      context,
      groups: _store.prefs.orderGroups(groups),
      current: c.group,
      canReset: moved,
    );
    if (to == null || to == c.group || !mounted) return;
    if (!await allowMove(context, [c]) || !mounted) return;
    await _save(
      (p) => p.moveToGroup(widget.channelKey, to),
      to.isEmpty
          ? 'Tornato nella categoria della lista.'
          : 'Spostato in "$to".',
    );
  }

  List<Widget> _nameSection(Channel c) => [
    TvTextField(
      controller: _name,
      enabled: !_busy,
      hint: 'Nome del canale',
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _rename(),
    ),
    const SizedBox(height: VistaSpace.s16),
    Wrap(
      spacing: VistaSpace.s12,
      runSpacing: VistaSpace.s12,
      children: [
        VistaButton.primary(
          label: 'Salva nome',
          onPressed: _busy ? null : _rename,
        ),
        if (c.renamed)
          VistaButton.tonal(
            label: 'Ripristina il nome originale',
            onPressed: _busy ? null : _resetName,
          ),
      ],
    ),
  ];

  List<Widget> _logoSection(Channel c) {
    final results = ChannelLogos.tvLogos.search(_query, limit: 30);
    return [
      _note(
        'Loghi di tv-logos (GitHub) che corrispondono alla ricerca, '
        'oppure un link a un\'immagine.',
      ),
      const SizedBox(height: VistaSpace.s16),
      TvTextField.search(
        controller: _logoSearch,
        hint: 'Cerca fra i loghi, es. Rai 1',
      ),
      const SizedBox(height: VistaSpace.s16),
      if (ChannelLogos.tvLogos.index.isEmpty)
        _note(
          'Elenco dei loghi non ancora scaricato da GitHub: riprova tra poco.',
        )
      else if (results.isEmpty)
        _note('Nessun logo trovato per "$_query".')
      else
        Wrap(
          spacing: VistaSpace.s12,
          runSpacing: VistaSpace.s12,
          children: [
            for (final url in results)
              SizedBox(
                width: VistaSize.logoChoice,
                height: VistaSize.logoChoice,
                child: VistaFocusable(
                  radius: VistaRadius.card,
                  fill: c.customLogo == url
                      ? VistaColors.selected
                      : VistaColors.surfaceHigh,
                  activeFill: c.customLogo == url
                      ? VistaColors.selected
                      : VistaColors.surfaceSelected,
                  semanticLabel: 'Usa questo logo',
                  onTap: () => _setLogo(url),
                  child: Padding(
                    padding: const EdgeInsets.all(VistaSpace.s12),
                    child: Image(
                      image: ResizeImage(CachedNetImage(url), width: 192),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(VistaIcons.brokenImage),
                    ),
                  ),
                ),
              ),
          ],
        ),
      const SizedBox(height: VistaSpace.s24),
      TvTextField(
        controller: _logoUrl,
        hint: 'https://… link a un\'immagine',
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _useLogoUrl(),
      ),
      const SizedBox(height: VistaSpace.s16),
      Wrap(
        spacing: VistaSpace.s12,
        runSpacing: VistaSpace.s12,
        children: [
          VistaButton.tonal(
            label: 'Usa questo link',
            onPressed: _busy ? null : _useLogoUrl,
          ),
          if (c.customLogo.isNotEmpty)
            VistaButton.tonal(
              label: 'Logo automatico',
              onPressed: _busy ? null : () => _setLogo(''),
            ),
        ],
      ),
    ];
  }

  List<Widget> _mergeSection(Channel c) => [
    VistaListTile(
      icon: VistaIcons.add,
      title: 'Unisci un altro canale a questo',
      subtitle:
          'I suoi flussi diventano alternative, ordinate per qualità. '
          'Ora qui: ${c.sourceNames.join(' · ')}.',
      onTap: _busy ? null : _addChannel,
    ),
    for (final k in _store.prefs.mergedInto(c.key))
      VistaListTile(
        icon: VistaIcons.linkOff,
        title: 'Separa ${displayName(k)}',
        subtitle: 'Unito a mano: torna un canale a sé.',
        chevron: false,
        onTap: _busy ? null : () => _split(c, k),
      ),
  ];
}
