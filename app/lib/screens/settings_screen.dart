import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../data/backup.dart';
import '../data/drive_backup.dart';
import '../data/epg_store.dart';
import '../data/parental_store.dart';
import '../data/source_store.dart';
import '../data/updates.dart';
import '../data/user_store.dart';
import '../theme.dart';
import '../widgets/channel_dialogs.dart';
import '../widgets/drive_link_dialog.dart';
import '../widgets/epg_guide.dart' show hhmm;
import '../widgets/list_titles.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_list.dart';
import '../widgets/vista_page.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/update_dialog.dart';
import '../widgets/vista_controls.dart';
import 'channel_settings_screen.dart';
import 'import_screen.dart';
import 'recordings_screen.dart';
import 'services_screen.dart';
import 'shell.dart';

/// Impostazioni: fonte, canali, guida TV, dati personali, informazioni.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _refreshing = false;
  bool _epgRefreshing = false;
  bool _cleaning = false;

  /// Spazio delle cache, ricalcolato dopo una pulizia.
  late Future<int> _cacheSize = CacheCleaner.size();

  Future<void> _saveBackup() async {
    try {
      final where = await Backup.save(AppScope.of(context));
      if (where != null && mounted) {
        showToast(context, 'Backup salvato: $where');
      }
    } catch (e) {
      if (mounted) showToast(context, 'Backup non salvato: ${redactError(e)}');
    }
  }

  Future<void> _restoreBackup() async {
    final app = AppScope.of(context);
    Map<String, dynamic>? data;
    try {
      data = await Backup.pick(app);
    } on FormatException catch (e) {
      if (mounted) showToast(context, e.message);
      return;
    } catch (e) {
      if (mounted) showToast(context, 'File non letto: ${redactError(e)}');
      return;
    }
    if (data != null) await _applyBackup(app, data);
  }

  Future<void> _applyBackup(AppScope app, Map<String, dynamic> data) async {
    if (!mounted) return;
    final ok = await _confirm(
      'Ripristinare il backup?',
      'Preferiti, avanzamento, canali e preferenze verranno sostituiti con '
          'quelli del backup. La fonte, la chiave TMDB e il PIN restano questi.',
      'Ripristina',
    );
    if (!ok || !mounted) return;
    // Il backup sostituisce anche i blocchi.
    if (!await app.parental.unlock(context, reason: 'Inserisci il PIN.')) {
      return;
    }
    await Backup.restore(app, data);
    if (mounted) showToast(context, 'Backup ripristinato.');
  }

  static final _drive = DriveBackup.instance;

  Future<void> _connectDrive() async {
    final app = AppScope.of(context);
    // Per inserire il codice si passa al browser: il PIN non deve tornare.
    final ok = await app.parental.hold(
      () => showDialog<bool>(
        context: context,
        builder: (_) => DriveLinkDialog(drive: _drive),
      ),
    );
    if (ok != true || !mounted) return;
    showToast(context, 'Google Drive collegato.');
    // Su un dispositivo nuovo di solito si vuole il backup di prima.
    try {
      if ((await _drive.list()).isNotEmpty) await _restoreFromDrive();
    } on DriveException {
      // Si può sempre ripristinare dal menu.
    }
    unawaited(_drive.saveIfDue(() => Backup.create(app)));
  }

  Future<void> _driveActions() async {
    final app = AppScope.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Backup su Google Drive'),
        children: [
          VistaChoice(
            autofocus: true,
            onTap: () => Navigator.pop(ctx, 'save'),
            child: const Text('Salva ora'),
          ),
          VistaChoice(
            onTap: () => Navigator.pop(ctx, 'restore'),
            child: const Text('Ripristina'),
          ),
          VistaChoice(
            onTap: () => Navigator.pop(ctx, 'disconnect'),
            child: const Text('Scollega'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    try {
      switch (choice) {
        case 'save':
          await _drive.save(Backup.create(app));
          if (mounted) showToast(context, 'Backup salvato su Google Drive.');
        case 'restore':
          await _restoreFromDrive();
        case 'disconnect':
          await _drive.disconnect();
          if (mounted) {
            showToast(context, 'Scollegato. I backup restano su Google Drive.');
          }
      }
    } on DriveException catch (e) {
      if (mounted) showToast(context, e.message);
    }
  }

  Future<void> _restoreFromDrive() async {
    final app = AppScope.of(context);
    final files = await _drive.list();
    if (!mounted) return;
    if (files.isEmpty) {
      showToast(context, 'Su Google Drive non c\'è ancora nessun backup.');
      return;
    }
    final file = await showDialog<DriveFile>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Quale backup ripristinare?'),
        children: [
          for (final (i, f) in files.take(6).indexed)
            VistaChoice(
              autofocus: i == 0,
              onTap: () => Navigator.pop(ctx, f),
              child: Text('${f.device} · ${_when(f.modified)}'),
            ),
          VistaChoice(
            onTap: () => Navigator.pop(ctx),
            child: const Text('Nessuno'),
          ),
        ],
      ),
    );
    if (file == null) return;
    try {
      await _applyBackup(app, Backup.parse(await _drive.read(file)));
    } on FormatException {
      if (mounted) showToast(context, 'Questo backup non è leggibile.');
    }
  }

  static String _when(DateTime d) =>
      '${d.day}/${d.month}/${d.year} alle ${hhmm(d)}';

  Future<void> _clearCache() async {
    final ok = await _confirm(
      'Svuotare la cache?',
      'Locandine, loghi e guide TV si riscaricheranno quando servono. '
          'Preferiti, canali e impostazioni non si toccano.',
      'Svuota',
    );
    if (!ok || !mounted) return;
    setState(() => _cleaning = true);
    try {
      await CacheCleaner.clear(AppScope.of(context));
    } finally {
      if (mounted) {
        setState(() {
          _cleaning = false;
          _cacheSize = CacheCleaner.size();
        });
        showToast(context, 'Cache svuotata.');
      }
    }
  }

  /// Aggiorna tutte le fonti; quelle che non rispondono non bloccano le
  /// altre.
  Future<void> _refreshAll() async {
    final app = AppScope.of(context);
    setState(() => _refreshing = true);
    try {
      final errors = await app.store.refreshAll();
      unawaited(app.epg.refresh());
      if (mounted) {
        showToast(
          context,
          errors.isEmpty ? 'Contenuti aggiornati.' : errors.join('\n'),
        );
      }
    } catch (e) {
      if (mounted) {
        showToast(context, 'Aggiornamento non riuscito: ${redactError(e)}');
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _addSource() async {
    final app = AppScope.of(context);
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ImportScreen(store: app.store, adding: true),
      ),
    );
    if (added == true && mounted) {
      unawaited(app.epg.refresh());
      showToast(context, 'Fonte aggiunta: i canali uguali ora sono uniti.');
    }
  }

  /// Azioni su una fonte: aggiorna, rinomina, user-agent, togli.
  Future<void> _sourceActions(VistaSource source) async {
    final app = AppScope.of(context);
    final last = app.store.sources.length <= 1;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(source.displayName),
        children: [
          if (source.canRefresh)
            VistaChoice(
              autofocus: true,
              onTap: () => Navigator.pop(ctx, 'refresh'),
              child: const Text('Aggiorna adesso'),
            ),
          VistaChoice(
            autofocus: !source.canRefresh,
            onTap: () => Navigator.pop(ctx, 'rename'),
            child: const Text('Rinomina'),
          ),
          VistaChoice(
            onTap: () => Navigator.pop(ctx, 'agent'),
            child: Text(
              source.userAgent.isEmpty
                  ? 'Imposta uno user-agent'
                  : 'Cambia user-agent',
            ),
          ),
          VistaChoice(
            onTap: () => Navigator.pop(ctx, 'remove'),
            child: Text(last ? 'Togli (e torna all\'inizio)' : 'Togli'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'refresh':
        setState(() => _refreshing = true);
        try {
          await app.store.refresh(source);
          unawaited(app.epg.refresh());
          if (mounted) showToast(context, '${source.displayName} aggiornata.');
        } on SourceException catch (e) {
          if (mounted) showToast(context, e.message);
        } catch (e) {
          if (mounted) {
            showToast(context, 'Aggiornamento non riuscito: ${redactError(e)}');
          }
        } finally {
          if (mounted) setState(() => _refreshing = false);
        }
      case 'rename':
        final name = await askText(
          context,
          title: 'Nome della fonte',
          hint: source.label,
          initial: source.name,
          message: 'Lascia vuoto per usare "${source.label}".',
        );
        if (name != null) await app.store.updateSource(source, name: name);
      case 'agent':
        final ua = await askText(
          context,
          title: 'User-agent',
          hint: 'Es. VLC/3.0.20 LibVLC/3.0.20',
          initial: source.userAgent,
          message:
              'Serve solo se il fornitore lo chiede. Vale per scaricare la '
              'lista e per guardarne i canali. Vuoto = predefinito.',
        );
        if (ua != null) await app.store.updateSource(source, userAgent: ua);
      case 'remove':
        final ok = await _confirm(
          'Togliere ${source.displayName}?',
          last
              ? 'È l\'unica fonte: Vista tornerà alla schermata iniziale. '
                    'Preferiti e avanzamento restano.'
              : 'I suoi canali, film e serie spariscono; quelli che sono anche '
                    'in un\'altra fonte restano.',
          'Togli',
        );
        if (ok && mounted) {
          await app.store.remove(source);
          if (mounted && !last) unawaited(app.epg.refresh());
        }
    }
  }

  Future<void> _pickLanguage({required bool audio}) async {
    final user = AppScope.of(context).user;
    final current = audio ? user.audioLanguage : user.subtitleLanguage;
    final picked = await showVistaChoice(
      context,
      title: audio ? 'Lingua dell\'audio' : 'Lingua dei sottotitoli',
      values: TrackLanguage.values,
      current: current,
      label: (l) => l.label,
    );
    if (picked == null) return;
    audio ? user.setAudioLanguage(picked) : user.setSubtitleLanguage(picked);
  }

  Future<void> _pickAutoRefresh() async {
    final user = AppScope.of(context).user;
    final picked = await showVistaChoice(
      context,
      title: 'Aggiornamento automatico',
      values: AutoRefresh.values,
      current: user.autoRefresh,
      label: (a) => a.label,
    );
    if (picked != null) user.setAutoRefresh(picked);
  }

  Future<void> _refreshEpg() async {
    setState(() => _epgRefreshing = true);
    try {
      await AppScope.of(context).epg.refresh();
    } finally {
      if (mounted) setState(() => _epgRefreshing = false);
    }
  }

  Future<void> _clearRecent() async {
    final ok = await _confirm('Svuotare i canali recenti?', '', 'Svuota');
    if (ok && mounted) {
      AppScope.of(context).user.clearRecent();
      showToast(context, 'Canali recenti svuotati.');
    }
  }

  /// Link XMLTV personale: ha la precedenza su epg.lat e sulla guida della
  /// lista. Non si mostra mai per intero (può contenere una password).
  Future<void> _editGuideLink() async {
    final epg = AppScope.of(context).epg;
    final ctl = TextEditingController();
    String? error;
    final result = await showDialog<(bool, Uri?)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          void save() {
            final u = EpgStore.parseGuideUri(ctl.text);
            if (u == null) {
              setDialog(
                () => error = 'Serve un link che inizia con http:// o https://',
              );
              return;
            }
            Navigator.pop(ctx, (true, u));
          }

          return AlertDialog(
            title: const Text('Link della guida TV'),
            content: SizedBox(
              width: VistaSize.dialog,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    epg.customUri.value == null
                        ? 'Un file XMLTV (.xml o .xml.gz). Avrà la precedenza sulle altre guide.'
                        : 'Attuale: ${epg.customUri.value!.host}. Scrivi un nuovo link per sostituirlo.',
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: VistaColors.textSecondary),
                  ),
                  const SizedBox(height: VistaSpace.s16),
                  TvTextField(
                    controller: ctl,
                    hint: 'https://… link della guida XMLTV',
                    autofocus: true,
                    keyboardType: TextInputType.url,
                    onSubmitted: (_) => save(),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: VistaSpace.s8),
                    Text(
                      error!,
                      style: Theme.of(ctx).textTheme.bodySmall
                          ?.copyWith(color: VistaColors.error),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (epg.customUri.value != null)
                VistaButton.tonal(
                  label: 'Togli il link',
                  onPressed: () => Navigator.pop(ctx, (true, null)),
                ),
              VistaButton.tonal(
                label: 'Annulla',
                onPressed: () => Navigator.pop(ctx),
              ),
              VistaButton.primary(label: 'Salva', onPressed: save),
            ],
          );
        },
      ),
    );
    // Niente ctl.dispose(): la finestra lo usa ancora mentre si chiude.
    if (result == null || !result.$1 || !mounted) return;
    await epg.setCustomUri(result.$2);
    if (mounted) {
      showToast(
        context,
        result.$2 == null
            ? 'Link della guida rimosso.'
            : 'Link salvato: scarico la guida…',
      );
    }
  }

  /// Sposta gli orari della guida quando sono sbagliati di qualche ora.
  Future<void> _editGuideShift() async {
    final epg = AppScope.of(context).epg;
    final current = epg.shift.value.inHours;
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Sposta gli orari della guida'),
        children: [
          SizedBox(
            width: VistaSize.dialogNarrow,
            height: VistaSize.dialogList,
            child: FocusTraversalGroup(
              policy: VistaTraversalPolicy(),
              child: ListView(
                children: [
                  for (var h = -12; h <= 12; h++)
                    VistaChoice(
                      selected: h == current,
                      onTap: () => Navigator.pop(ctx, h),
                      child: Text(shiftLabel(Duration(hours: h))),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (picked == null || picked == current || !mounted) return;
    await epg.setShift(Duration(hours: picked));
  }

  /// Imposta, cambia o toglie il PIN (cambiare e togliere chiedono quello
  /// attuale).
  Future<void> _editPin() async {
    final parental = AppScope.of(context).parental;
    if (parental.enabled) {
      if (!await parental.unlock(
        context,
        reason: 'Inserisci il PIN attuale.',
      )) {
        return;
      }
      if (!mounted) return;
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('PIN'),
          children: [
            VistaChoice(
              autofocus: true,
              onTap: () => Navigator.pop(ctx, 'change'),
              child: const Text('Cambia PIN'),
            ),
            VistaChoice(
              onTap: () => Navigator.pop(ctx, 'remove'),
              child: const Text('Togli il PIN e tutti i blocchi'),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      if (choice == 'remove') {
        await parental.setPin('');
        if (mounted) showToast(context, 'PIN tolto: niente è più protetto.');
        return;
      }
    }
    if (!mounted) return;
    var first = '';
    if (!await askPin(
      context,
      title: 'Nuovo PIN',
      reason: 'Servirà per i contenuti protetti.',
      onEntered: (p) => first = p,
    )) {
      return;
    }
    if (!mounted) return;
    final same = await askPin(
      context,
      title: 'Conferma il PIN',
      check: (p) => p == first,
    );
    if (!mounted) return;
    if (!same) {
      showToast(context, 'I due PIN non coincidono: riprova.');
      return;
    }
    await parental.setPin(first);
    if (mounted) {
      showToast(
        context,
        'PIN impostato. Blocca i canali da Gestisci canali, film e serie da '
        'qui.',
      );
    }
  }

  /// Sceglie le categorie di film ([movies]) o di serie protette dal PIN.
  Future<void> _editCatalogLocks({required bool movies}) async {
    final app = AppScope.of(context);
    final parental = app.parental;
    final catalog = app.library?.catalog;
    if (catalog == null ||
        !await parental.unlock(context, reason: 'Inserisci il PIN.') ||
        !mounted) {
      return;
    }
    final groups = {
      if (movies)
        for (final m in catalog.movies) m.group
      else
        for (final s in catalog.series) s.group,
    }.toList();
    final names = groupLabels(groups);
    await showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(
          movies ? 'Film protetti dal PIN' : 'Serie protette dal PIN',
        ),
        children: [
          SizedBox(
            width: VistaSize.dialogNarrow,
            height: VistaSize.dialogList,
            child: ListenableBuilder(
              listenable: parental,
              builder: (_, _) => ListView.builder(
                itemCount: groups.length,
                itemBuilder: (_, i) {
                  final g = groups[i];
                  final key = movies
                      ? ParentalStore.movieGroup(g)
                      : ParentalStore.seriesGroup(g);
                  final locked = parental.lockedCatalog.contains(key);
                  return VistaChoice(
                    autofocus: i == 0,
                    selected: locked,
                    onTap: () => parental.setCatalogLocked(key, !locked),
                    child: Text(names[g] ?? g),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: body.isEmpty ? null : Text(body),
        actions: [
          VistaButton.tonal(
            label: 'Annulla',
            onPressed: () => Navigator.pop(ctx, false),
          ),
          VistaButton.primary(
            autofocus: true,
            label: action,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    // Si ridisegna quando cambiano fonti e catalogo (aggiunte, aggiornamenti).
    return ValueListenableBuilder<Library?>(
      valueListenable: AppScope.of(context).store.library,
      builder: (context, _, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final app = AppScope.of(context);
    final layout = VistaLayout.of(context);
    final t = Theme.of(context).textTheme;
    final lib = app.library;
    final c = lib?.catalog;
    final g = layout.gutter;
    return FocusTraversalGroup(
      policy: VistaTraversalPolicy(),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          g,
          layout.pageTop,
          g + layout.safe.right,
          VistaSpace.s32 + layout.safe.bottom,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: VistaSize.settingsList,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Sul telefono si arriva qui dalla Home.
                  layout.compact
                      ? VistaPageHeader(
                          'Impostazioni',
                          onBack: () =>
                              ShellController.of(context).go(Destination.home),
                        )
                      : Text('Impostazioni', style: t.headlineSmall),
                  VistaListGroup(
                    title: 'Fonti',
                    children: [
                      for (final (i, src) in (lib?.sources ?? const []).indexed)
                        FutureBuilder(
                          future: app.store.account(src),
                          builder: (context, account) => _Tile(
                            icon: src is XtreamSource
                                ? VistaIcons.dns
                                : VistaIcons.playlistPlay,
                            title: src.displayName,
                            subtitle: [
                              src is XtreamSource
                                  ? 'Account Xtream'
                                  : 'Lista M3U',
                              if (src.name.isNotEmpty) src.label,
                              if (account.data?.expiresAt case final at?)
                                expiryNotice(at, DateTime.now()) ??
                                    'scade il ${at.day}/${at.month}/${at.year}',
                              if (account.data?.maxConnections case final n?
                                  when n > 0)
                                plural(
                                  n,
                                  'connessione alla volta',
                                  'connessioni insieme',
                                ),
                              if (src.userAgent.isNotEmpty)
                                'user-agent personalizzato',
                            ].join(' · '),
                            autofocus: i == 0,
                            onTap: () => _sourceActions(src),
                          ),
                        ),
                      _Tile(
                        icon: VistaIcons.refresh,
                        title: _refreshing
                            ? 'Aggiornamento in corso…'
                            : 'Aggiorna tutte le fonti',
                        subtitle: c == null
                            ? ''
                            : '${plural(c.live.channels.length, 'canale', 'canali')} · ${c.movies.length} film · '
                                  '${c.series.length} serie',
                        onTap: _refreshing ? null : _refreshAll,
                      ),
                      _Tile(
                        icon: VistaIcons.add,
                        title: 'Aggiungi una lista o un account',
                        subtitle:
                            'I canali presenti in più fonti diventano uno solo: '
                            'una fa da riserva all\'altra.',
                        onTap: _addSource,
                      ),
                      ListenableBuilder(
                        listenable: app.user,
                        builder: (context, _) => _Tile(
                          icon: VistaIcons.update,
                          title: 'Aggiornamento automatico',
                          subtitle: app.user.autoRefresh == AutoRefresh.off
                              ? 'Le liste si aggiornano solo a mano.'
                              : '${app.user.autoRefresh.label} (le liste da file '
                                    'si aggiornano scegliendo di nuovo il file).',
                          onTap: _pickAutoRefresh,
                        ),
                      ),
                    ],
                  ),
                  VistaListGroup(
                    title: 'Servizi di streaming',
                    children: [
                      ListenableBuilder(
                        listenable: Listenable.merge([
                          app.tmdb.client,
                          app.user,
                        ]),
                        builder: (context, _) => _Tile(
                          icon: VistaIcons.subscriptions,
                          title: 'I miei servizi',
                          subtitle: !app.tmdb.ready
                              ? 'Collega TMDB e scegli Netflix, Prime Video, Disney+, RaiPlay…'
                              : (app.user.services.isEmpty
                                    ? 'Nessun servizio scelto.'
                                    : '${plural(app.user.services.length, 'servizio scelto', 'servizi scelti')} · TMDB collegato'),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ServicesScreen(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  VistaListGroup(
                    title: 'Riproduzione',
                    children: [
                      for (final audio in [true, false])
                        ListenableBuilder(
                          listenable: app.user,
                          builder: (context, _) => _Tile(
                            icon: audio
                                ? VistaIcons.recordVoiceOver
                                : VistaIcons.subtitles,
                            title: audio
                                ? 'Lingua dell\'audio'
                                : 'Lingua dei sottotitoli',
                            subtitle:
                                '${(audio ? app.user.audioLanguage : app.user.subtitleLanguage).label}. '
                                'Vale quando il video ne ha più di una.',
                            onTap: () => _pickLanguage(audio: audio),
                          ),
                        ),
                    ],
                  ),
                  VistaListGroup(
                    title: 'TV in diretta',
                    children: [
                      _Tile(
                        icon: VistaIcons.tune,
                        title: 'Gestisci canali',
                        subtitle: 'Rinomina, cambia logo, unisci o nascondi i canali.',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ChannelSettingsScreen(store: app.store),
                          ),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: app.user,
                        builder: (context, _) => _Tile(
                          icon: VistaIcons.playCircle,
                          title: 'All\'avvio apri l\'ultimo canale',
                          subtitle: app.user.startOnLastChannel
                              ? 'Vista riparte dal canale che stavi guardando.'
                              : 'Vista si apre sulla Home.',
                          trailing: ExcludeFocus(
                            child: Switch(
                              value: app.user.startOnLastChannel,
                              onChanged: app.user.setStartOnLastChannel,
                            ),
                          ),
                          onTap: () => app.user.setStartOnLastChannel(
                            !app.user.startOnLastChannel,
                          ),
                        ),
                      ),
                      ValueListenableBuilder<String>(
                        valueListenable: app.epg.status,
                        builder: (context, status, _) => _Tile(
                          icon: VistaIcons.calendarViewWeek,
                          title: _epgRefreshing
                              ? 'Aggiornamento guida…'
                              : 'Aggiorna guida TV',
                          subtitle: status.isEmpty
                              ? 'Guida dalla fonte e da epg.lat.'
                              : status,
                          onTap: _epgRefreshing ? null : _refreshEpg,
                        ),
                      ),
                      ValueListenableBuilder<Uri?>(
                        valueListenable: app.epg.customUri,
                        builder: (context, uri, _) => _Tile(
                          icon: VistaIcons.link,
                          title: 'Link della guida TV',
                          subtitle: uri == null
                              ? 'Aggiungi una tua guida XMLTV, oltre a epg.lat e a quella della lista.'
                              : 'La tua guida da ${uri.host} ha la precedenza.',
                          onTap: _editGuideLink,
                        ),
                      ),
                      ValueListenableBuilder<Duration>(
                        valueListenable: app.epg.shift,
                        builder: (context, shift, _) => _Tile(
                          icon: VistaIcons.schedule,
                          title: 'Orari della guida',
                          subtitle: shift == Duration.zero
                              ? 'Nessuna correzione. Usala se i programmi sono in anticipo o in ritardo.'
                              : 'Spostati di ${shiftLabel(shift)}.',
                          onTap: _editGuideShift,
                        ),
                      ),
                      _Tile(
                        icon: VistaIcons.radioButtonChecked,
                        title: 'Registrazioni',
                        subtitle:
                            'Programmate e salvate: guardale o cancellale.',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const RecordingsScreen(),
                          ),
                        ),
                      ),
                      _Tile(
                        icon: VistaIcons.history,
                        title: 'Svuota canali recenti',
                        subtitle: 'Cancella l\'elenco "Visti di recente".',
                        onTap: _clearRecent,
                      ),
                    ],
                  ),
                  VistaListGroup(
                    title: 'Backup e manutenzione',
                    children: [
                      _Tile(
                        icon: VistaIcons.download,
                        title: 'Salva un backup',
                        subtitle:
                            'Preferiti, avanzamento, canali e preferenze in un file '
                            '(senza password né chiavi).',
                        onTap: _saveBackup,
                      ),
                      _Tile(
                        icon: VistaIcons.settingsBackupRestore,
                        title: 'Ripristina un backup',
                        subtitle:
                            'Da un file salvato con Vista, anche su un altro '
                            'dispositivo.',
                        onTap: _restoreBackup,
                      ),
                      if (_drive.available)
                        ListenableBuilder(
                          listenable: _drive,
                          builder: (context, _) => _Tile(
                            icon: VistaIcons.cloudUpload,
                            title: _drive.connected
                                ? 'Backup su Google Drive'
                                : 'Collega Google Drive',
                            subtitle: !_drive.connected
                                ? _drive.error.isNotEmpty
                                      ? _drive.error
                                      : 'Un backup al giorno, da solo, in una cartella '
                                            'che vede solo Vista. Senza password né '
                                            'indirizzi delle liste.'
                                : [
                                    if (_drive.error.isNotEmpty) _drive.error,
                                    _drive.savedAt == null
                                        ? 'Ancora nessun backup.'
                                        : 'Ultimo: ${_when(_drive.savedAt!)}.',
                                  ].join(' '),
                            onTap: _drive.connected
                                ? _driveActions
                                : _connectDrive,
                          ),
                        ),
                      FutureBuilder<int>(
                        future: _cacheSize,
                        builder: (context, size) => _Tile(
                          icon: VistaIcons.cleaningServices,
                          title: _cleaning
                              ? 'Pulizia in corso…'
                              : 'Svuota cache',
                          subtitle: size.hasData
                              ? 'Locandine, loghi e guide TV: '
                                    '${fileSize(size.data!)}.'
                              : 'Locandine, loghi e guide TV salvati.',
                          onTap: _cleaning ? null : _clearCache,
                        ),
                      ),
                    ],
                  ),
                  VistaListGroup(
                    title: 'Controllo genitori',
                    children: [
                      ListenableBuilder(
                        listenable: app.parental,
                        builder: (context, _) => VistaListGroup(
                          children: [
                            _Tile(
                              icon: VistaIcons.lock,
                              title: app.parental.enabled
                                  ? 'Cambia o togli il PIN'
                                  : 'Imposta un PIN',
                              subtitle: app.parental.enabled
                                  ? 'Protetti: '
                                        '${plural(app.parental.lockedChannels.length, 'canale', 'canali')} e '
                                        '${plural(app.parental.lockedGroups.length, 'categoria', 'categorie')}. '
                                        'Si richiede ogni volta che torni in '
                                        'Vista.'
                                  : 'Proteggi canali, film, serie e impostazioni.',
                              onTap: _editPin,
                            ),
                            if (app.parental.enabled)
                              for (final movies in [true, false])
                                if (movies
                                    ? c?.movies.isNotEmpty ?? false
                                    : c?.series.isNotEmpty ?? false)
                                  _Tile(
                                    icon: movies
                                        ? VistaIcons.movie
                                        : VistaIcons.videoLibrary,
                                    title: movies
                                        ? 'Film protetti'
                                        : 'Serie protette',
                                    subtitle: _lockedCount(
                                      app.parental,
                                      movies,
                                    ),
                                    onTap: () =>
                                        _editCatalogLocks(movies: movies),
                                  ),
                            if (app.parental.enabled)
                              _Tile(
                                icon: VistaIcons.settings,
                                title: 'Proteggi le impostazioni',
                                subtitle: app.parental.locksSettings
                                    ? 'Per entrare nelle impostazioni serve il PIN.'
                                    : 'Le impostazioni sono aperte a tutti.',
                                trailing: ExcludeFocus(
                                  child: Switch(
                                    value: app.parental.locksSettings,
                                    onChanged: (v) =>
                                        app.parental.setSettingsLocked(v),
                                  ),
                                ),
                                onTap: () => app.parental.setSettingsLocked(
                                  !app.parental.locksSettings,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  VistaListGroup(
                    title: 'Informazioni',
                    children: [
                      if (isNewer(app.user.release, appVersion))
                        _Tile(
                          icon: VistaIcons.systemUpdateAlt,
                          title: 'È uscita Vista ${app.user.release}',
                          subtitle: 'Leggi le novità e aggiorna.',
                          onTap: () => UpdateDialog.show(context, app.user),
                        ),
                      const _Tile(
                        icon: VistaIcons.info,
                        title: 'Vista $appVersion',
                        subtitle:
                            'Vista è un lettore: non fornisce né include canali, film o liste. '
                            'Usa solo contenuti che hai il diritto di guardare.',
                      ),
                      const _Tile(
                        icon: VistaIcons.image,
                        title: 'Loghi dei canali',
                        subtitle:
                            'Dalla lista o da tv-logos (github.com/tv-logo/tv-logos), '
                            'licenza CC BY-NC-SA 4.0.',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _lockedCount(ParentalStore parental, bool movies) {
  final kind = movies
      ? ParentalStore.movieGroup('')
      : ParentalStore.seriesGroup('');
  final n = parental.lockedCatalog.where((k) => k.startsWith(kind)).length;
  return n == 0
      ? 'Scegli le categorie da nascondere senza PIN.'
      : '${plural(n, 'categoria nascosta', 'categorie nascoste')} senza PIN.';
}

/// `+1 h`, `−2 h`, `Nessuna correzione`.
String shiftLabel(Duration d) {
  final h = d.inHours;
  if (h == 0) return 'Nessuna correzione';
  return '${h > 0 ? '+' : '−'}${h.abs()} h';
}

typedef _Tile = VistaListTile;
