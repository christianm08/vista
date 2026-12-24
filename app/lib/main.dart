import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:vista_resolver/vista_resolver.dart';

import 'app_scope.dart';
import 'data/channel_logos.dart';
import 'data/backup.dart';
import 'data/drive_backup.dart';
import 'data/epg_store.dart';
import 'data/parental_store.dart';
import 'data/recordings.dart';
import 'data/source_store.dart';
import 'data/tmdb_store.dart';
import 'data/updater.dart';
import 'data/updates.dart';
import 'data/user_store.dart';
import 'data/window_mode.dart';
import 'player/platform_player.dart';
import 'player/sleep_timer.dart';
import 'screens/gallery_screen.dart';
import 'screens/import_screen.dart';
import 'screens/shell.dart';
import 'theme.dart';
import 'widgets/update_dialog.dart';
import 'widgets/vista_controls.dart';
import 'widgets/vista_focus.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  PlayerPlatform.init();
  unawaited(ChannelLogos.init());
  await Device.init();
  // Quante locandine tenere decodificate dipende dalla memoria: più sono,
  // meno se ne ridecodificano scorrendo (il default è 100 MB / 1000).
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = Device.imageMemory
    ..maximumSize = 2000;
  PlayerPlatform.restoreOrientation();
  final user = UserStore();
  final tmdb = TmdbStore();
  final parental = ParentalStore();
  await Future.wait([
    user.load(),
    tmdb.init(),
    parental.load(),
    RecordingService.instance.load(),
    DriveBackup.instance.load(),
  ]);
  runApp(VistaApp(user: user, tmdb: tmdb, parental: parental));
}

class VistaApp extends StatefulWidget {
  const VistaApp({
    super.key,
    required this.user,
    required this.tmdb,
    required this.parental,
  });
  final UserStore user;
  final TmdbStore tmdb;
  final ParentalStore parental;

  @override
  State<VistaApp> createState() => _VistaAppState();
}

class _VistaAppState extends State<VistaApp> with WidgetsBindingObserver {
  final _store = SourceStore();
  late final _epg = EpgStore(_store);
  final _nav = GlobalKey<NavigatorState>();
  Timer? _autoRefresh;
  Timer? _reminders;

  /// L'app è stata in background: al ritorno serve di nuovo il PIN.
  bool _relock = false;

  /// Avvia e ferma le registrazioni programmate.
  Future<void> _checkRecordings() async {
    final lib = _store.library.value;
    if (lib == null) return;
    final service = RecordingService.instance;
    await service.tick(lib.catalog.live.channels, _store.headersFor);
    // Spazio finito, registrazione saltata…: lo si dice subito.
    final warning = service.takeWarning();
    if (warning != null) _toast(warning);
  }

  /// Un minuto prima dello spegnimento: basta OK per continuare.
  void _sleepWarning() {
    final context = _nav.currentContext;
    if (context == null || !PlayerPlatform.watching) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stai ancora guardando?'),
        content: const Text('Tra un minuto il video si ferma.'),
        actions: [
          VistaButton.tonal(
            label: 'Lascia spegnere',
            onPressed: () => Navigator.pop(ctx),
          ),
          VistaButton.primary(
            autofocus: true,
            label: 'Continua a guardare',
            onPressed: () {
              SleepTimer.stop();
              Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  /// L'ora scelta: si chiudono i player e si torna alla schermata sotto.
  void _sleep() {
    if (!PlayerPlatform.watching) return;
    _nav.currentState?.popUntil((r) => r.isFirst);
  }

  /// Ogni 20 s: i programmi con promemoria che stanno per iniziare.
  void _checkReminders() {
    final due = widget.user.takeDue();
    final context = _nav.currentContext;
    if (due.isEmpty || context == null) return;
    for (final r in due) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              const Icon(VistaIcons.notificationsActive),
              const SizedBox(width: VistaSpace.s12),
              Expanded(
                child: Text(
                  r.start.isAfter(DateTime.now())
                      ? 'Sta per iniziare'
                      : 'È iniziato',
                ),
              ),
            ],
          ),
          content: Text('${r.title}\nsu ${r.channelName}'),
          actions: [
            VistaButton.tonal(
              label: 'Chiudi',
              onPressed: () => Navigator.pop(ctx),
            ),
            VistaButton.primary(
              autofocus: true,
              label: 'Guarda',
              onPressed: () {
                Navigator.pop(ctx);
                final lib = _store.library.value;
                final channels = [
                  for (final c
                      in lib?.catalog.live.channels ?? const <Channel>[])
                    if (!c.hidden) c,
                ];
                final c = channels
                    .where((c) => c.key == r.channelKey)
                    .firstOrNull;
                final nav = _nav.currentContext;
                if (c != null && nav != null) {
                  Nav.playChannel(nav, channels, c);
                }
              },
            ),
          ],
        ),
      );
    }
  }

  void _toast(String text) {
    final context = _nav.currentContext;
    if (context != null && context.mounted) {
      showToast(context, text, duration: VistaMotion.toastLong);
    }
  }

  Future<void> _checkUpdate({bool atStart = false}) async {
    if (await checkForUpdate(widget.user, atStart: atStart) == null) return;
    final UpdateFile update;
    try {
      update = await Updater.find();
    } catch (_) {
      return; // Resta la voce nelle Impostazioni.
    }
    final context = _nav.currentContext;
    // Mai sopra un video o un'altra finestra: si riprova entro un'ora.
    if (context == null || !context.mounted || _nav.currentState!.canPop()) {
      return;
    }
    widget.user.setAnnouncedRelease(update.version);
    unawaited(UpdateDialog.show(context, widget.user, update));
  }

  /// Abbonamenti che stanno per scadere.
  Future<void> _checkExpiry() async {
    final now = DateTime.now();
    final notices = <String>[];
    for (final s in _store.sources) {
      final account = await _store.account(s);
      if (expiryNotice(account?.expiresAt, now) case final n?) {
        notices.add('L\'abbonamento di ${s.displayName} $n.');
      }
    }
    if (notices.isNotEmpty) _toast(notices.join('\n'));
  }

  Future<void> _onLoaded() async {
    final last = widget.user.lastVersion;
    if (last != appVersion) {
      widget.user.setLastVersion(appVersion);
      if (last != null && isNewer(appVersion, last)) {
        _toast('Vista è aggiornata alla $appVersion.');
      }
    }
    unawaited(_refreshStale());
    unawaited(Updater.clean());
    // Subito, prima che si apra un video.
    unawaited(_checkUpdate(atStart: true));
    await _checkExpiry();
    await _backup();
  }

  /// Backup su Google Drive, se l'account è collegato (una volta al giorno).
  /// Senza fonti non c'è niente da salvare.
  Future<void> _backup() async {
    final context = _nav.currentContext;
    if (context == null || _store.library.value == null) return;
    final app = AppScope.of(context);
    await DriveBackup.instance.saveIfDue(() => Backup.create(app));
  }

  /// Riscarica in silenzio le liste più vecchie di quanto scelto.
  Future<void> _refreshStale() async {
    final age = widget.user.autoRefresh.maxAge;
    if (age == null || _store.sources.isEmpty) return;
    await _store.refreshAll(olderThan: age);
  }

  /// Ore passate dall'ultimo aggiornamento (per chi tiene l'app aperta a
  /// lungo, es. sulla TV).
  int _due = 0;

  /// Scaricare e leggere liste e guide toglie rete e processore al video:
  /// mentre se ne guarda uno si aspetta, ma non per sempre.
  void _refreshDue() {
    if (_due == 0 || (PlayerPlatform.watching && _due < 6)) return;
    _due = 0;
    if (widget.user.autoRefresh != AutoRefresh.start) _refreshStale();
    _epg.refreshIfStale();
    _checkUpdate();
    _backup();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SleepTimer.onWarning = _sleepWarning;
    SleepTimer.onSleep = _sleep;
    _reminders = Timer.periodic(const Duration(seconds: 20), (_) {
      _checkReminders();
      _checkRecordings();
      _refreshDue();
    });
    _autoRefresh = Timer.periodic(const Duration(hours: 1), (_) => _due++);
    // Su TV il focus si vede sempre, anche prima del primo tasto; su PC e
    // telefono solo usando la tastiera.
    FocusManager.instance.highlightStrategy = Device.isTv
        ? FocusHighlightStrategy.alwaysTraditional
        : FocusHighlightStrategy.automatic;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoRefresh?.cancel();
    _reminders?.cancel();
    _epg.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // L'avanzamento si scrive a intervalli: in pausa si salva subito.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      widget.user.flush();
      PaintingBinding.instance.imageCache.clear();
      _relock = !widget.parental.held;
    } else if (state == AppLifecycleState.resumed) {
      // Al ritorno e non prima: chiudere le pagine protette mentre l'app è
      // nascosta farebbe ripartire i video che hanno sotto.
      if (_relock) widget.parental.lock();
      _relock = false;
      _epg.refreshIfStale();
    }
  }

  /// Su Windows, chiudendo la finestra: le modifiche degli ultimi secondi.
  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await widget.user.flush();
    return AppExitResponse.exit;
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: _store,
      epg: _epg,
      user: widget.user,
      tmdb: widget.tmdb,
      parental: widget.parental,
      child: MaterialApp(
        title: 'Vista',
        debugShowCheckedModeBanner: false,
        // Grafico dei tempi di disegno, solo per le prove: --dart-define=SHOW_PERF=true
        showPerformanceOverlay: const bool.fromEnvironment('SHOW_PERF'),
        theme: buildVistaTheme(),
        scrollBehavior: const VistaScrollBehavior(),
        navigatorKey: _nav,
        // Su PC Esc torna indietro in tutte le schermate (la shell e i
        // player lo gestiscono prima a modo loro); a schermo intero Esc ne
        // esce. F11 attiva e disattiva lo schermo intero ovunque.
        builder: (context, child) => CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () {
              // Dalla finestra mini, Esc torna prima alla finestra normale.
              if (PlayerPlatform.pip.value) {
                PlayerPlatform.exitPip();
                return;
              }
              if (!WindowMode.leaveOnEscape()) _nav.currentState?.maybePop();
            },
            const SingleActivator(LogicalKeyboardKey.f11): WindowMode.toggle,
          },
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: VistaSize.textScaleMax,
            child: FocusTraversalGroup(
              policy: VistaTraversalPolicy(),
              child: TvCanvas(
                child: VistaThemeScope(child: VistaBackground(child: child!)),
              ),
            ),
          ),
        ),
        // Galleria dei componenti, solo per le prove:
        // --dart-define=VISTA_GALLERY=true
        home: const bool.fromEnvironment('VISTA_GALLERY')
            ? const GalleryScreen()
            : _Root(store: _store, onLoaded: _onLoaded),
      ),
    );
  }
}

/// Mostra l'importazione se non c'è una fonte, altrimenti l'app.
class _Root extends StatefulWidget {
  const _Root({required this.store, required this.onLoaded});
  final SourceStore store;

  /// Dopo la lettura delle fonti salvate (es. aggiornamento automatico).
  final Future<void> Function() onLoaded;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  String? _loadError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.store.load().then(
      (_) {
        if (mounted) setState(() => _loading = false);
        unawaited(widget.onLoaded());
      },
      onError: (Object e) {
        if (mounted) {
          setState(() {
            _loadError = e is SourceException
                ? e.message
                : 'Non riesco a leggere la fonte salvata: aggiungila di nuovo.';
            _loading = false;
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: VistaLoading());
    }
    return ValueListenableBuilder<Library?>(
      valueListenable: widget.store.library,
      // Ogni schermata ha il suo FocusScope: al cambio (importazione → app e
      // viceversa) il focus del telecomando non resta sul vecchio pulsante.
      builder: (context, lib, _) => FocusScope(
        key: ValueKey(lib == null),
        autofocus: true,
        child: lib == null
            ? ImportScreen(store: widget.store, initialError: _loadError)
            : AppShell(library: lib),
      ),
    );
  }
}
