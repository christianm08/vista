import 'package:flutter/material.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../data/channel_logos.dart';
import '../app_scope.dart';
import '../data/image_cache.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/channel_dialogs.dart';
import '../widgets/channel_logo.dart';
// import '../widgets/focus_card.dart';
import '../widgets/list_titles.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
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
  bool _busy = false;

  SourceStore get _store => widget.store;

  Channel? get _channel {
    for (final c in channelsOf(_store)) {
      if (c.key == widget.channelKey) return c;
    }
    return null;
  }

  @override
  void dispose() {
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

  void _setEpg(String id) => _save(
    (p) => p.setEpg(widget.channelKey, id),
    id.isEmpty ? "Torna l'abbinamento automatico." : 'Guida aggiornata.',
  );

  Future<void> _pickEpg(EpgGuide guide, String current) async {
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => EpgPickerScreen(guide: guide, current: current),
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
    if (picked == null) return;
    await _save(
      (p) => p.merge(picked, widget.channelKey),
      '${displayName(picked)} unito a questo canale.',
    );
  }

  //   @override
  //   Widget build(BuildContext context) {
  //     return Scaffold(
  //       body: SafeArea(
  //         child: ValueListenableBuilder(
  //           valueListenable: _store.library,
  //           builder: (context, _, _) {
  //             final c = _channel;
  //             if (c == null) {
  //               return Center(
  //                 child: Column(
  //                   mainAxisSize: MainAxisSize.min,
  //                   children: [
  //                     const Text(
  //                       'Questo canale non c\'è più: forse è stato unito a un altro.',
  //                     ),
  //                     const SizedBox(height: 16),
  //                     FilledButton(
  //                       autofocus: true,
  //                       onPressed: () => Navigator.of(context).pop(),
  //                       child: const Text('Indietro'),
  //                     ),
  //                   ],
  //                 ),
  //               );
  //             }
  //             return Stack(
  //               children: [
  //                 ListView(
  //                   padding: adminPagePadding(context),
  //                   children: [
  //                     _header(c),
  //                     _section('Visibilità', _visibilitySection(c)),
  //                     if (AppScope.of(context).parental.enabled)
  //                       _section('PIN', _lockSection(c)),
  //                     _section('Numero e categoria', _placeSection(c)),
  //                     _section('Nome', _nameSection(c)),
  //                     _section('Icona', _logoSection(c)),
  //                     _section('Guida TV', _epgSection(c)),
  //                     _section('Raggruppa', _mergeSection(c)),
  //                   ],
  //                 ),
  //                 if (_busy)
  //                   const Positioned(
  //                     top: 16,
  //                     right: 16,
  //                     child: CircularProgressIndicator(),
  //                   ),
  //               ],
  //             );
  //           },
  //         ),
  //       ),
  //     );
  //   }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: _store.library,
          builder: (context, _, _) {
            final c = _channel;
            if (c == null) {
              return EmptyState(
                icon: Icons.link_off_rounded,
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
                  padding: adminPagePadding(context),
                  children: [
                    _header(c),
                    _section('Visibilità', _visibilitySection(c)),
                    if (AppScope.of(context).parental.enabled)
                      _section('PIN', _lockSection(c)),
                    _section('Numero e categoria', _placeSection(c)),
                    _section('Nome', _nameSection(c)),
                    _section('Icona', _logoSection(c)),
                    _section('Guida TV', _epgSection(c)),
                    _section('Raggruppa', _mergeSection(c)),
                  ],
                ),
                if (_busy)
                  const Positioned(
                    top: VistaSpace.s16,
                    right: VistaSpace.s16,
                    child: SizedBox(
                      width: VistaSize.spinner,
                      height: VistaSize.spinner,
                      child: CircularProgressIndicator(
                        strokeWidth: VistaSize.spinnerStroke,
                        color: VistaColors.accent,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  //   Widget _header(Channel c) {
  //     final t = Theme.of(context).textTheme;
  //     return Row(
  //       children: [
  //         ChannelLogo(channel: c, size: 88),
  //         const SizedBox(width: 20),
  //         Expanded(
  //           child: Column(
  //             crossAxisAlignment: CrossAxisAlignment.start,
  //             children: [
  //               Text(
  //                 c.name,
  //                 style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
  //               ),
  //               Text(
  //                 [
  //                   if (c.renamed) 'nome originale "${displayName(c.key)}"',
  //                   c.streams.length == 1
  //                       ? '1 flusso'
  //                       : '${c.streams.length} flussi',
  //                   cleanGroupName(c.group),
  //                 ].join(' · '),
  //                 style: t.bodyMedium?.copyWith(color: VistaColors.textSecondary),
  //               ),
  //             ],
  //           ),
  //         ),
  //       ],
  //     );
  //   }
  //
  //   Widget _section(String title, List<Widget> children) {
  //     final t = Theme.of(context).textTheme;
  //     return Padding(
  //       padding: const EdgeInsets.only(top: 28),
  //       child: VistaPanel(
  //         padding: const EdgeInsets.all(20),
  //         child: Column(
  //           crossAxisAlignment: CrossAxisAlignment.stretch,
  //           children: [
  //             Text(
  //               title,
  //               style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
  //             ),
  //             const SizedBox(height: 12),
  //             ...children,
  //           ],
  //         ),
  //       ),
  //     );
  //   }

  Widget _header(Channel c) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        adminBack(context),
        ChannelLogo(channel: c, size: VistaSize.channelHeaderLogo),
        const SizedBox(width: VistaSpace.s24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.name, style: t.headlineMedium),
              Text(
                [
                  if (c.renamed) 'nome originale "${displayName(c.key)}"',
                  c.streams.length == 1
                      ? '1 flusso'
                      : '${c.streams.length} flussi',
                  cleanGroupName(c.group),
                ].join(' · '),
                style: t.bodyMedium?.copyWith(color: VistaColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _section(String title, List<Widget> children) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: VistaSpace.s32),
      child: VistaPanel(
        padding: const EdgeInsets.all(VistaSpace.s24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: t.titleLarge),
            const SizedBox(height: VistaSpace.s16),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _note(String text) => Text(
    text,
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: VistaColors.textSecondary),
  );

  //   List<Widget> _visibilitySection(Channel c) => c.groupHidden
  //       ? [
  //           Text(
  //             'Nascosto perché è nascosta la categoria '
  //             '"${cleanGroupName(c.group)}".',
  //             style: Theme.of(context).textTheme.bodySmall
  //                 ?.copyWith(color: VistaColors.textSecondary),
  //           ),
  //           const SizedBox(height: 12),
  //           Align(
  //             alignment: Alignment.centerLeft,
  //             child: FilledButton(
  //               autofocus: true,
  //               onPressed: _busy
  //                   ? null
  //                   : () => _save(
  //                       (p) => p.setGroupHidden(c.group, false),
  //                       'Categoria "${cleanGroupName(c.group)}" di nuovo visibile.',
  //                     ),
  //               child: const Text('Mostra la categoria'),
  //             ),
  //           ),
  //         ]
  //       : [
  //           Text(
  //             c.hidden
  //                 ? 'Nascosto: non compare in Live né nella guida.'
  //                 : 'Visibile in Live e nella guida.',
  //             style: Theme.of(context).textTheme.bodySmall
  //                 ?.copyWith(color: VistaColors.textSecondary),
  //           ),
  //           const SizedBox(height: 12),
  //           Align(
  //             alignment: Alignment.centerLeft,
  //             child: FilledButton(
  //               autofocus: true,
  //               onPressed: _busy
  //                   ? null
  //                   : () => _save(
  //                       (p) => p.setHidden(widget.channelKey, !c.hidden),
  //                       c.hidden
  //                           ? 'Canale di nuovo visibile.'
  //                           : 'Canale nascosto.',
  //                     ),
  //               child: Text(c.hidden ? 'Mostra il canale' : 'Nascondi il canale'),
  //             ),
  //           ),
  //         ];

  List<Widget> _visibilitySection(Channel c) => c.groupHidden
      ? [
          _note(
            'Nascosto perché è nascosta la categoria '
            '"${cleanGroupName(c.group)}".',
          ),
          const SizedBox(height: VistaSpace.s16),
          Align(
            alignment: Alignment.centerLeft,
            child: VistaButton.primary(
              autofocus: true,
              label: 'Mostra la categoria',
              onPressed: _busy
                  ? null
                  : () => _save(
                      (p) => p.setGroupHidden(c.group, false),
                      'Categoria "${cleanGroupName(c.group)}" di nuovo visibile.',
                    ),
            ),
          ),
        ]
      : [
          _note(
            c.hidden
                // ? 'Nascosto: non compare in Live né nella guida.'
                // : 'Visibile in Live e nella guida.',
                ? 'Nascosto: non compare nella TV in diretta né nella Guida TV.'
                : 'Visibile nella TV in diretta e nella Guida TV.',
          ),
          const SizedBox(height: VistaSpace.s16),
          Align(
            alignment: Alignment.centerLeft,
            child: VistaButton.primary(
              autofocus: true,
              label: c.hidden ? 'Mostra il canale' : 'Nascondi il canale',
              onPressed: _busy
                  ? null
                  : () => _save(
                      (p) => p.setHidden(widget.channelKey, !c.hidden),
                      c.hidden
                          ? 'Canale di nuovo visibile.'
                          : 'Canale nascosto.',
                    ),
            ),
          ),
        ];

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
    await _save(
      (p) => p.moveToGroup(widget.channelKey, to),
      to.isEmpty
          ? 'Tornato nella categoria della lista.'
          : 'Spostato in "$to".',
    );
  }

  //   List<Widget> _lockSection(Channel c) {
  //     final parental = AppScope.of(context).parental;
  //     final own = parental.lockedChannels.contains(c.key);
  //     final byGroup = parental.lockedGroups.contains(c.group);
  //     return [
  //       Text(
  //         byGroup
  //             ? 'Protetto perché è protetta la categoria '
  //                   '"${cleanGroupName(c.group)}".'
  //             : (own ? 'Per guardarlo serve il PIN.' : 'Chiunque può guardarlo.'),
  //         style: Theme.of(context).textTheme.bodySmall
  //             ?.copyWith(color: VistaColors.textSecondary),
  //       ),
  //       if (!byGroup) ...[
  //         const SizedBox(height: 12),
  //         Align(
  //           alignment: Alignment.centerLeft,
  //           child: OutlinedButton.icon(
  //             onPressed: () => _toggleLock(c),
  //             icon: Icon(
  //               own ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
  //             ),
  //             label: Text(own ? 'Togli il PIN' : 'Proteggi col PIN'),
  //           ),
  //         ),
  //       ],
  //     ];
  //   }
  //
  //   List<Widget> _placeSection(Channel c) => [
  //     Text(
  //       'Canale ${c.number}${c.renumbered ? ' (numero scelto da te)' : ''} · '
  //       'categoria "${c.group.isEmpty ? 'Senza categoria' : cleanGroupName(c.group)}"',
  //       style: Theme.of(context).textTheme.bodySmall
  //           ?.copyWith(color: VistaColors.textSecondary),
  //     ),
  //     const SizedBox(height: 12),
  //     Wrap(
  //       spacing: 10,
  //       runSpacing: 10,
  //       children: [
  //         OutlinedButton.icon(
  //           onPressed: _busy ? null : () => _changeNumber(c),
  //           icon: const Icon(Icons.pin_outlined),
  //           label: const Text('Cambia numero'),
  //         ),
  //         OutlinedButton.icon(
  //           onPressed: _busy ? null : () => _changeGroup(c),
  //           icon: const Icon(Icons.drive_file_move_outline),
  //           label: const Text('Sposta in categoria'),
  //         ),
  //       ],
  //     ),
  //   ];

  List<Widget> _lockSection(Channel c) {
    final parental = AppScope.of(context).parental;
    final own = parental.lockedChannels.contains(c.key);
    final byGroup = parental.lockedGroups.contains(c.group);
    return [
      _note(
        byGroup
            ? 'Protetto perché è protetta la categoria '
                  '"${cleanGroupName(c.group)}".'
            : (own ? 'Per guardarlo serve il PIN.' : 'Chiunque può guardarlo.'),
      ),
      if (!byGroup) ...[
        const SizedBox(height: VistaSpace.s16),
        Align(
          alignment: Alignment.centerLeft,
          child: VistaButton.tonal(
            icon: own ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
            label: own ? 'Togli il PIN' : 'Proteggi col PIN',
            onPressed: () => _toggleLock(c),
          ),
        ),
      ],
    ];
  }

  List<Widget> _placeSection(Channel c) => [
    _note(
      'Canale ${c.number}${c.renumbered ? ' (numero scelto da te)' : ''} · '
      'categoria "${c.group.isEmpty ? 'Senza categoria' : cleanGroupName(c.group)}"',
    ),
    const SizedBox(height: VistaSpace.s16),
    Wrap(
      spacing: VistaSpace.s12,
      runSpacing: VistaSpace.s12,
      children: [
        VistaButton.tonal(
          icon: Icons.pin_outlined,
          label: 'Cambia numero',
          onPressed: _busy ? null : () => _changeNumber(c),
        ),
        VistaButton.tonal(
          icon: Icons.drive_file_move_outline,
          label: 'Sposta in categoria',
          onPressed: _busy ? null : () => _changeGroup(c),
        ),
      ],
    ),
  ];

  //   List<Widget> _nameSection(Channel c) => [
  //     TvTextField(
  //       controller: _name,
  //       enabled: !_busy,
  //       hint: 'Nome del canale',
  //       textInputAction: TextInputAction.done,
  //       onSubmitted: (_) => _rename(),
  //     ),
  //     const SizedBox(height: 12),
  //     Wrap(
  //       spacing: 10,
  //       runSpacing: 10,
  //       children: [
  //         FilledButton(
  //           onPressed: _busy ? null : _rename,
  //           child: const Text('Salva nome'),
  //         ),
  //         if (c.renamed)
  //           OutlinedButton(
  //             onPressed: _busy ? null : _resetName,
  //             child: const Text('Ripristina il nome originale'),
  //           ),
  //       ],
  //     ),
  //   ];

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

  //   List<Widget> _logoSection(Channel c) {
  //     final t = Theme.of(context).textTheme;
  //     final results = ChannelLogos.tvLogos.search(_query, limit: 30);
  //     return [
  //       Text(
  //         'Loghi di tv-logos (GitHub) che corrispondono alla ricerca, '
  //         'oppure un link a un\'immagine.',
  //         style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
  //       ),
  //       const SizedBox(height: 12),
  //       TvTextField(
  //         controller: _logoSearch,
  //         hint: 'Cerca fra i loghi, es. Rai 1',
  //         textInputAction: TextInputAction.search,
  //         onSubmitted: (v) => setState(() => _query = v),
  //       ),
  //       const SizedBox(height: 10),
  //       Align(
  //         alignment: Alignment.centerLeft,
  //         child: OutlinedButton(
  //           onPressed: () => setState(() => _query = _logoSearch.text),
  //           child: const Text('Cerca'),
  //         ),
  //       ),
  //       const SizedBox(height: 14),
  //       if (ChannelLogos.tvLogos.index.isEmpty)
  //         Text(
  //           'Elenco dei loghi non ancora scaricato da GitHub: riprova tra poco.',
  //           style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
  //         )
  //       else if (results.isEmpty)
  //         Text(
  //           'Nessun logo trovato per "$_query".',
  //           style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
  //         )
  //       else
  //         Wrap(
  //           spacing: 12,
  //           runSpacing: 12,
  //           children: [
  //             for (final url in results)
  //               SizedBox(
  //                 width: 96,
  //                 height: 96,
  //                 child: FocusCard(
  //                   radius: VistaRadius.panel,
  //                   selected: c.customLogo == url,
  //                   padding: const EdgeInsets.all(12),
  //                   onTap: () => _setLogo(url),
  //                   child: Image(
  //                     image: ResizeImage(CachedNetImage(url), width: 192),
  //                     fit: BoxFit.contain,
  //                     errorBuilder: (_, _, _) =>
  //                         const Icon(Icons.broken_image_outlined),
  //                   ),
  //                 ),
  //               ),
  //           ],
  //         ),
  //       const SizedBox(height: 18),
  //       TvTextField(
  //         controller: _logoUrl,
  //         hint: 'https://… link a un\'immagine',
  //         keyboardType: TextInputType.url,
  //         textInputAction: TextInputAction.done,
  //         onSubmitted: (_) => _useLogoUrl(),
  //       ),
  //       const SizedBox(height: 12),
  //       Wrap(
  //         spacing: 10,
  //         runSpacing: 10,
  //         children: [
  //           OutlinedButton(
  //             onPressed: _busy ? null : _useLogoUrl,
  //             child: const Text('Usa questo link'),
  //           ),
  //           if (c.customLogo.isNotEmpty)
  //             OutlinedButton(
  //               onPressed: _busy ? null : () => _setLogo(''),
  //               child: const Text('Logo automatico'),
  //             ),
  //         ],
  //       ),
  //     ];
  //   }

  List<Widget> _logoSection(Channel c) {
    final results = ChannelLogos.tvLogos.search(_query, limit: 30);
    return [
      _note(
        'Loghi di tv-logos (GitHub) che corrispondono alla ricerca, '
        'oppure un link a un\'immagine.',
      ),
      const SizedBox(height: VistaSpace.s16),
      TvTextField(
        controller: _logoSearch,
        hint: 'Cerca fra i loghi, es. Rai 1',
        textInputAction: TextInputAction.search,
        onSubmitted: (v) => setState(() => _query = v),
      ),
      const SizedBox(height: VistaSpace.s12),
      Align(
        alignment: Alignment.centerLeft,
        child: VistaButton.tonal(
          label: 'Cerca',
          onPressed: () => setState(() => _query = _logoSearch.text),
        ),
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
                      ? VistaColors.surfaceSelected
                      : VistaColors.surfaceHigh,
                  activeFill: VistaColors.surfaceSelected,
                  semanticLabel: 'Usa questo logo',
                  onTap: () => _setLogo(url),
                  child: Padding(
                    padding: const EdgeInsets.all(VistaSpace.s12),
                    child: Image(
                      image: ResizeImage(CachedNetImage(url), width: 192),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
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

  //   List<Widget> _epgSection(Channel c) {
  //     final t = Theme.of(context).textTheme;
  //     final guide = AppScope.of(context).epg.guide.value;
  //     final id = guide.matchedId(c);
  //     final on = guide.nowOn(c);
  //     final how = c.epgId.isEmpty ? 'automatico' : 'scelto da te';
  //     return [
  //       Text(
  //         guide.isEmpty
  //             ? 'Nessuna guida caricata.'
  //             : id.isEmpty
  //             ? 'Nessun canale della guida abbinato ($how).'
  //             : metaLine([
  //                 'Abbinato a ${guide.channels[id] ?? id} ($how)',
  //                 if (on != null) 'ora: ${on.title}',
  //               ]),
  //         style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
  //       ),
  //       const SizedBox(height: 12),
  //       Wrap(
  //         spacing: 10,
  //         runSpacing: 10,
  //         children: [
  //           OutlinedButton(
  //             onPressed: _busy || guide.isEmpty
  //                 ? null
  //                 : () => _pickEpg(guide, id),
  //             child: const Text('Scegli il canale della guida'),
  //           ),
  //           if (c.epgId.isNotEmpty)
  //             OutlinedButton(
  //               onPressed: _busy ? null : () => _setEpg(''),
  //               child: const Text('Abbinamento automatico'),
  //             ),
  //         ],
  //       ),
  //     ];
  //   }

  List<Widget> _epgSection(Channel c) {
    final guide = AppScope.of(context).epg.guide.value;
    final id = guide.matchedId(c);
    final on = guide.nowOn(c);
    final how = c.epgId.isEmpty ? 'automatico' : 'scelto da te';
    return [
      _note(
        guide.isEmpty
            ? 'Nessuna guida caricata.'
            : id.isEmpty
            ? 'Nessun canale della guida abbinato ($how).'
            : metaLine([
                'Abbinato a ${guide.channels[id] ?? id} ($how)',
                if (on != null) 'ora: ${on.title}',
              ]),
      ),
      const SizedBox(height: VistaSpace.s16),
      Wrap(
        spacing: VistaSpace.s12,
        runSpacing: VistaSpace.s12,
        children: [
          VistaButton.tonal(
            label: 'Scegli il canale della guida',
            onPressed: _busy || guide.isEmpty
                ? null
                : () => _pickEpg(guide, id),
          ),
          if (c.epgId.isNotEmpty)
            VistaButton.tonal(
              label: 'Abbinamento automatico',
              onPressed: _busy ? null : () => _setEpg(''),
            ),
        ],
      ),
    ];
  }

  //   List<Widget> _mergeSection(Channel c) {
  //     final t = Theme.of(context).textTheme;
  //     final merged = _store.prefs.mergedInto(c.key);
  //     return [
  //       Text(
  //         'Unisci qui i canali doppi: i loro flussi diventano alternative di '
  //         'questo canale, ordinate per qualità.',
  //         style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
  //       ),
  //       const SizedBox(height: 10),
  //       Text(
  //         'Voci della lista: ${c.sourceNames.join(' · ')}',
  //         style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
  //       ),
  //       const SizedBox(height: 14),
  //       Align(
  //         alignment: Alignment.centerLeft,
  //         child: FilledButton(
  //           onPressed: _busy ? null : _addChannel,
  //           child: const Text('Unisci un altro canale a questo'),
  //         ),
  //       ),
  //       for (final k in merged) ...[
  //         const SizedBox(height: 10),
  //         Row(
  //           children: [
  //             Expanded(
  //               child: Text(
  //                 'Unito a mano: ${displayName(k)}',
  //                 style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
  //               ),
  //             ),
  //             OutlinedButton(
  //               onPressed: _busy
  //                   ? null
  //                   : () =>
  //                         _save((p) => p.split(k), '${displayName(k)} separato.'),
  //               child: const Text('Separa'),
  //             ),
  //           ],
  //         ),
  //       ],
  //     ];
  //   }
  // }

  List<Widget> _mergeSection(Channel c) {
    final t = Theme.of(context).textTheme;
    final merged = _store.prefs.mergedInto(c.key);
    return [
      _note(
        'Unisci qui i canali doppi: i loro flussi diventano alternative di '
        'questo canale, ordinate per qualità.',
      ),
      const SizedBox(height: VistaSpace.s8),
      _note('Voci della lista: ${c.sourceNames.join(' · ')}'),
      const SizedBox(height: VistaSpace.s16),
      Align(
        alignment: Alignment.centerLeft,
        child: VistaButton.primary(
          label: 'Unisci un altro canale a questo',
          onPressed: _busy ? null : _addChannel,
        ),
      ),
      for (final k in merged) ...[
        const SizedBox(height: VistaSpace.s12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Unito a mano: ${displayName(k)}',
                style: t.bodyMedium,
              ),
            ),
            VistaButton.tonal(
              label: 'Separa',
              onPressed: _busy
                  ? null
                  : () =>
                        _save((p) => p.split(k), '${displayName(k)} separato.'),
            ),
          ],
        ),
      ],
    ];
  }
}
