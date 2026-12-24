import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/epg_guide.dart' show hhmm;
import '../widgets/vista_controls.dart';
import 'options_panel.dart';

/// Timer di spegnimento, dal menu dei player: all'ora scelta il video si
/// chiude (e la TV può andare in standby). Resta attivo cambiando canale o
/// episodio. Cosa succede sullo schermo lo decide `main.dart`.
abstract final class SleepTimer {
  /// Quanto prima si avvisa.
  static const warning = Duration(minutes: 1);
  static const _minutes = [0, 15, 30, 45, 60, 90, 120];

  static VoidCallback? onWarning;
  static VoidCallback? onSleep;

  /// Il video l'ha fermato il timer: nessuno sta guardando, e quello che c'è
  /// sotto (l'anteprima della guida) non deve ripartire da solo.
  static bool slept = false;

  static Timer? _timer;
  static int _chosen = 0;

  /// L'ora in cui il video si ferma, se il timer è attivo.
  static DateTime? get at => _at;
  static DateTime? _at;

  static void start(int minutes) {
    stop();
    if (minutes == 0) return;
    final after = Duration(minutes: minutes);
    _chosen = minutes;
    _at = DateTime.now().add(after);
    _timer = Timer(after - warning, () {
      _timer = Timer(warning, () {
        stop();
        slept = true;
        onSleep?.call();
      });
      onWarning?.call();
    });
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
    _at = null;
    _chosen = 0;
  }

  /// La voce del menu, uguale per dirette e film.
  static PlayerOption option(
    BuildContext context, {
    required VoidCallback onClose,
  }) {
    final at = _at;
    return PlayerOption(
      icon: VistaIcons.bedtime,
      on: at != null,
      opens: true,
      label: 'Timer di spegnimento',
      detail: at == null
          ? 'Ferma il video dopo un po\''
          : 'Il video si ferma alle ${hhmm(at)}',
      onTap: () async {
        onClose();
        final minutes = await showVistaChoice<int>(
          context,
          title: 'Timer di spegnimento',
          values: _minutes,
          current: _chosen,
          label: (m) =>
              m == 0 ? 'Spento' : formatDuration(Duration(minutes: m)),
          detail: (m) => m == 0
              ? 'Il video continua finché non lo chiudi'
              : 'Fino alle ${hhmm(DateTime.now().add(Duration(minutes: m)))}',
        );
        if (minutes != null) start(minutes);
      },
    );
  }
}
