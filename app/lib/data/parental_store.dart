import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../theme.dart';
import 'user_store.dart' show WatchProgress;
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';

/// Controllo genitori: un PIN che protegge canali, categorie (di canali, film
/// e serie) e impostazioni.
///
/// Tutto nel portachiavi del sistema (anche il PIN). Una volta inserito il
/// PIN giusto, resta sbloccato finché l'app non va in background.
class ParentalStore extends ChangeNotifier {
  static const _key = 'vista.parental';
  final _secure = const FlutterSecureStorage();

  String _pin = '';
  Set<String> _channels = {};
  Set<String> _groups = {};
  Set<String> _catalog = {};
  bool _settings = false;
  bool _unlocked = false;

  bool get enabled => _pin.isNotEmpty;

  /// Nessun PIN, o PIN già inserito in questa sessione.
  bool get isUnlocked => !enabled || _unlocked;

  /// Le impostazioni chiedono il PIN.
  bool get locksSettings => enabled && _settings;

  Set<String> get lockedChannels => Set.unmodifiable(_channels);
  Set<String> get lockedGroups => Set.unmodifiable(_groups);

  /// Categorie di film e serie protette, come [movieGroup] e [seriesGroup].
  Set<String> get lockedCatalog => Set.unmodifiable(_catalog);

  static String movieGroup(String group) => 'mv:$group';
  static String seriesGroup(String group) => 'sr:$group';

  bool isLocked(Channel c) =>
      enabled && (_channels.contains(c.key) || _groups.contains(c.group));

  bool isMovieLocked(Movie m) =>
      enabled && _catalog.contains(movieGroup(m.group));

  bool isSeriesLocked(Series s) =>
      enabled && _catalog.contains(seriesGroup(s.group));

  Catalog? _visibleOf;
  late Catalog _visible;
  Set<String> _hidden = const {};

  /// Il catalogo senza i film e le serie protetti, finché non si inserisce il
  /// PIN (i canali restano in elenco: il PIN si chiede aprendoli).
  Catalog visible(Catalog all) {
    if (isUnlocked || _catalog.isEmpty) return all;
    if (identical(all, _visibleOf)) return _visible;
    _hidden = {
      for (final m in all.movies)
        if (isMovieLocked(m)) 'mv:${m.id}',
      for (final s in all.series)
        if (isSeriesLocked(s)) 'sr:${s.id}',
    };
    _visibleOf = all;
    return _visible = Catalog(
      live: all.live,
      movies: [
        for (final m in all.movies)
          if (!isMovieLocked(m)) m,
      ],
      series: [
        for (final s in all.series)
          if (!isSeriesLocked(s)) s,
      ],
      headers: all.headers,
    );
  }

  /// Da non mostrare in "Continua a guardare".
  bool hidesProgress(Catalog all, WatchProgress p) {
    if (identical(visible(all), all)) return false;
    return _hidden.contains(p.seriesId == null ? p.key : 'sr:${p.seriesId}');
  }

  Future<void> load() async {
    try {
      final raw = await _secure.read(key: _key);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _pin = j['pin'] as String? ?? '';
      _channels = {for (final k in j['channels'] as List? ?? const []) '$k'};
      _groups = {for (final g in j['groups'] as List? ?? const []) '$g'};
      _catalog = {for (final g in j['catalog'] as List? ?? const []) '$g'};
      _settings = j['settings'] == true;
      notifyListeners();
    } catch (_) {
      // Dati illeggibili: nessun blocco piuttosto che app inutilizzabile.
    }
  }

  Future<void> _save() async {
    await _secure.write(
      key: _key,
      value: jsonEncode({
        'pin': _pin,
        'channels': _channels.toList(),
        'groups': _groups.toList(),
        'catalog': _catalog.toList(),
        'settings': _settings,
      }),
    );
    _visibleOf = null;
    notifyListeners();
  }

  /// Imposta o cambia il PIN (4–8 cifre); vuoto lo toglie e sblocca tutto.
  Future<void> setPin(String pin) async {
    _pin = pin;
    if (pin.isEmpty) {
      _channels = {};
      _groups = {};
      _catalog = {};
      _settings = false;
    }
    _unlocked = true;
    await _save();
  }

  Future<void> setSettingsLocked(bool on) async {
    _settings = on;
    await _save();
  }

  Future<void> setChannelLocked(String key, bool on) async {
    on ? _channels.add(key) : _channels.remove(key);
    await _save();
  }

  Future<void> setGroupLocked(String group, bool on) async {
    on ? _groups.add(group) : _groups.remove(group);
    await _save();
  }

  /// Una categoria rinominata resta protetta (anche se si unisce a un'altra).
  Future<void> renameGroup(String from, String to) async {
    if (!_groups.remove(from)) return;
    _groups.add(to);
    await _save();
  }

  /// [key]: da [movieGroup] o [seriesGroup].
  Future<void> setCatalogLocked(String key, bool on) async {
    on ? _catalog.add(key) : _catalog.remove(key);
    await _save();
  }

  /// Dati per il backup (senza il PIN).
  Map<String, dynamic> toBackup() => {
    'channels': _channels.toList(),
    'groups': _groups.toList(),
    'catalog': _catalog.toList(),
    'settings': _settings,
  };

  Future<void> restore(Map<String, dynamic> j) async {
    _channels = {for (final k in j['channels'] as List? ?? const []) '$k'};
    _groups = {for (final g in j['groups'] as List? ?? const []) '$g'};
    _catalog = {for (final g in j['catalog'] as List? ?? const []) '$g'};
    _settings = j['settings'] == true;
    await _save();
  }

  /// Rimette il blocco: serve di nuovo il PIN.
  void lock() {
    if (isUnlocked && enabled) {
      _unlocked = false;
      notifyListeners();
    }
  }

  int _holds = 0;

  /// Vista ha aperto da sé un'altra app (es. la scelta di un file): andare in
  /// background non rimette il blocco.
  bool get held => _holds > 0;

  Future<T> hold<T>(Future<T> Function() action) async {
    _holds++;
    try {
      return await action();
    } finally {
      _holds--;
    }
  }

  /// `true` se si può proseguire: nessun PIN, già sbloccato, o PIN giusto.
  Future<bool> unlock(BuildContext context, {String reason = ''}) async {
    if (!enabled || _unlocked) return true;
    final ok = await askPin(context, reason: reason, check: (p) => p == _pin);
    if (ok) {
      _unlocked = true;
      notifyListeners();
    }
    return ok;
  }
}

/// Una pagina con contenuti protetti: quando il blocco torna, si chiude (con
/// tutto quello che ha sopra).
class PinGuard extends StatefulWidget {
  const PinGuard({
    super.key,
    required this.parental,
    this.locked,
    required this.child,
  });

  final ParentalStore parental;

  /// Se quello che si vede ora è protetto (sempre, se manca).
  final bool Function()? locked;
  final Widget child;

  @override
  State<PinGuard> createState() => _PinGuardState();
}

class _PinGuardState extends State<PinGuard> {
  @override
  void initState() {
    super.initState();
    widget.parental.addListener(_check);
  }

  @override
  void dispose() {
    widget.parental.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (!mounted || widget.parental.isUnlocked) return;
    if (!(widget.locked?.call() ?? true)) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    Navigator.of(context)
      ..popUntil((r) => r == route)
      ..removeRoute(route);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Chiede un PIN. Con [check] lo verifica (fino a 3 tentativi) e restituisce
/// se è giusto; senza, restituisce `true` e mette il PIN in [onEntered].
Future<bool> askPin(
  BuildContext context, {
  String title = 'PIN',
  String reason = '',
  bool Function(String pin)? check,
  ValueChanged<String>? onEntered,
}) async {
  final ctl = TextEditingController();
  var error = '';
  var tries = 0;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialog) {
        void submit() {
          final pin = ctl.text.trim();
          if (pin.length < 4 || pin.length > 8 || int.tryParse(pin) == null) {
            setDialog(() => error = 'Il PIN è di 4–8 cifre.');
            return;
          }
          if (check == null) {
            onEntered?.call(pin);
            Navigator.pop(ctx, true);
            return;
          }
          if (check(pin)) {
            Navigator.pop(ctx, true);
            return;
          }
          tries++;
          ctl.clear();
          if (tries >= 3) {
            Navigator.pop(ctx, false);
            return;
          }
          setDialog(() => error = 'PIN sbagliato. Riprova.');
        }

        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.lock_outline_rounded),
              const SizedBox(width: VistaSpace.s12),
              Expanded(child: Text(title)),
            ],
          ),
          content: SizedBox(
            width: VistaSize.dialog,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (reason.isNotEmpty) ...[
                  Text(
                    reason,
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: VistaColors.textSecondary),
                  ),
                  const SizedBox(height: VistaSpace.s12),
                ],
                TvTextField(
                  controller: ctl,
                  hint: 'PIN (4–8 cifre)',
                  obscure: true,
                  autofocus: true,
                  editOnFocus: true,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => submit(),
                ),
                if (error.isNotEmpty) ...[
                  const SizedBox(height: VistaSpace.s8),
                  Text(error, style: const TextStyle(color: VistaColors.error)),
                ],
              ],
            ),
          ),
          actions: [
            VistaButton.tonal(
              label: 'Annulla',
              onPressed: () => Navigator.pop(ctx, false),
            ),
            VistaButton.primary(label: 'OK', onPressed: submit),
          ],
        );
      },
    ),
  );
  // Niente ctl.dispose(): la finestra lo usa ancora mentre si chiude.
  return ok == true;
}
