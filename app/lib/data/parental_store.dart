import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../screens/shell.dart' show showToast;
import '../theme.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';

/// Controllo genitori: un PIN che protegge canali, categorie e impostazioni.
///
/// Tutto nel portachiavi del sistema (anche il PIN). Una volta inserito il
/// PIN giusto, resta sbloccato fino alla chiusura dell'app.
class ParentalStore extends ChangeNotifier {
  static const _key = 'vista.parental';
  final _secure = const FlutterSecureStorage();

  String _pin = '';
  Set<String> _channels = {};
  Set<String> _groups = {};
  bool _settings = false;
  bool _unlocked = false;
  bool _unreadable = false;
  int _failures = 0;
  DateTime? _lockedUntil;

  /// Il portachiavi non si è lasciato leggere: i blocchi non sono attivi.
  /// Vale una volta sola, come un avviso.
  bool takeUnreadable() {
    final v = _unreadable;
    _unreadable = false;
    return v;
  }

  bool get enabled => _pin.isNotEmpty;

  /// Nessun PIN, o PIN già inserito in questa sessione.
  bool get isUnlocked => !enabled || _unlocked;

  /// Le impostazioni chiedono il PIN.
  bool get locksSettings => enabled && _settings;

  Set<String> get lockedChannels => Set.unmodifiable(_channels);
  Set<String> get lockedGroups => Set.unmodifiable(_groups);

  bool isLocked(Channel c) =>
      enabled && (_channels.contains(c.key) || _groups.contains(c.group));

  Future<void> load() async {
    try {
      final raw = await _secure.read(key: _key);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _pin = j['pin'] as String? ?? '';
      _channels = {for (final k in j['channels'] as List? ?? const []) '$k'};
      _groups = {for (final g in j['groups'] as List? ?? const []) '$g'};
      _settings = j['settings'] == true;
      notifyListeners();
    } catch (_) {
      // Dati illeggibili: nessun blocco piuttosto che app inutilizzabile,
      // ma lo si dice all'utente (vedi takeUnreadable).
      _unreadable = true;
    }
  }

  Future<void> _save() async {
    await _secure.write(
      key: _key,
      value: jsonEncode({
        'pin': _pin,
        'channels': _channels.toList(),
        'groups': _groups.toList(),
        'settings': _settings,
      }),
    );
    notifyListeners();
  }

  /// Imposta o cambia il PIN (4–8 cifre); vuoto lo toglie e sblocca tutto.
  Future<void> setPin(String pin) async {
    _pin = pin;
    if (pin.isEmpty) {
      _channels = {};
      _groups = {};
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

  /// Dati per il backup (senza il PIN).
  Map<String, dynamic> toBackup() => {
    'channels': _channels.toList(),
    'groups': _groups.toList(),
    'settings': _settings,
  };

  Future<void> restore(Map<String, dynamic> j) async {
    _channels = {for (final k in j['channels'] as List? ?? const []) '$k'};
    _groups = {for (final g in j['groups'] as List? ?? const []) '$g'};
    _settings = j['settings'] == true;
    await _save();
  }

  /// `true` se si può proseguire: nessun PIN, già sbloccato, o PIN giusto.
  Future<bool> unlock(BuildContext context, {String reason = ''}) async {
    if (!enabled || _unlocked) return true;
    final wait = _lockedUntil?.difference(DateTime.now());
    if (wait != null && !wait.isNegative) {
      showToast(
        context,
        'Troppi tentativi sbagliati: riprova tra ${wait.inSeconds + 1} secondi.',
      );
      return false;
    }
    final ok = await askPin(
      context,
      reason: reason,
      check: (p) {
        final right = p == _pin;
        // Tre errori di fila (anche in dialoghi diversi): 30 secondi di pausa.
        if (right) {
          _failures = 0;
        } else if (++_failures >= 3) {
          _failures = 0;
          _lockedUntil = DateTime.now().add(const Duration(seconds: 30));
        }
        return right;
      },
    );
    if (ok) _unlocked = true;
    return ok;
  }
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
  // Niente ctl.dispose(): il dialogo lo usa ancora durante l'animazione di
  // uscita (assert in debug). Senza ascoltatori lo raccoglie il GC.
  return ok == true;
}
