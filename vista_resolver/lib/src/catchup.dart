/// Archivio di un flusso (catch-up): per quanti giorni si possono rivedere i
/// programmi già andati in onda e come si compone l'indirizzo.
class Catchup {
  const Catchup(this.template, this.days);

  /// Indirizzo con i segnaposto delle liste M3U (`${start}`, `{utc}`,
  /// `{duration:60}`, `{Y}-{m}-{d}`…).
  final String template;
  final int days;

  /// Archivio dichiarato da una voce M3U (`catchup`, `catchup-source`,
  /// `catchup-days`); `null` se non c'è o se il tipo non è conosciuto.
  static Catchup? fromM3u(
    String url, {
    required String type,
    String source = '',
    String days = '',
  }) {
    final template = switch (type.trim().toLowerCase()) {
      'default' => source.contains('://') ? source : null,
      'append' => source.isEmpty ? null : '$url$source',
      'shift' || 'timeshift' =>
        '$url${url.contains('?') ? '&' : '?'}utc={utc}&lutc={lutc}',
      'xc' => xtreamTemplate(url),
      'flussonic' || 'flussonic-hls' || 'flussonic-ts' || 'fs' =>
        _flussonic(url),
      _ => null,
    };
    if (template == null) return null;
    final n = int.tryParse(days.trim()) ?? _defaultDays;
    return n <= 0 ? null : Catchup(template, n);
  }

  /// Quando la lista dichiara l'archivio ma non i giorni.
  static const _defaultDays = 5;

  static final _xtream =
      RegExp(r'^(\w+://[^/]+(?:/.+)?)/([^/]+)/([^/]+)/([^/.?]+)(\.\w+)?$');

  /// Dal flusso live di un pannello Xtream (`…/live/utente/password/id.ts`) a
  /// quello dell'archivio.
  static String? xtreamTemplate(String liveUrl) {
    final m = _xtream.firstMatch(liveUrl);
    if (m == null) return null;
    final server = m[1]!.replaceFirst(RegExp(r'/live$'), '');
    return '$server/timeshift/${m[2]}/${m[3]}/{duration:60}/'
        '{Y}-{m}-{d}:{H}-{M}/${m[4]}${m[5] ?? '.ts'}';
  }

  /// `…/index.m3u8?token=x` → `…/index-<inizio>-<durata>.m3u8?token=x`,
  /// `…/mpegts` → `…/timeshift_abs-<inizio>.ts`.
  static String? _flussonic(String url) {
    final q = url.indexOf('?');
    final path = q < 0 ? url : url.substring(0, q);
    final query = q < 0 ? '' : url.substring(q);
    if (path.endsWith('/mpegts')) {
      return '${path.substring(0, path.length - 6)}timeshift_abs-{utc}.ts$query';
    }
    if (!path.endsWith('.m3u8')) return null;
    return '${path.substring(0, path.length - 5)}-{utc}-{duration}.m3u8$query';
  }

  static final _placeholder = RegExp(r'\$?\{(\w+)(?::([^{}]*))?\}');

  /// L'indirizzo del pezzo da [start] a [stop]. [zone] è lo scarto da UTC
  /// dell'orologio del server, usato quando l'indirizzo contiene data e ora.
  String url({
    required DateTime start,
    required DateTime stop,
    required DateTime now,
    required Duration zone,
  }) {
    int epoch(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
    String time(DateTime t, String? format) => format == null || format.isEmpty
        ? '${epoch(t)}'
        : format.replaceAllMapped(
            RegExp('[YmdHMS]'),
            (m) => _part(t.toUtc().add(zone), m[0]!),
          );
    // Il divisore in `{duration:60}`: minuti invece che secondi.
    String seconds(Duration d, String? divisor) {
      final by = int.tryParse(divisor ?? '') ?? 1;
      return '${(d.inSeconds / (by <= 0 ? 1 : by)).ceil()}';
    }

    return template.replaceAllMapped(
      _placeholder,
      (m) => switch (m[1]!) {
        'start' || 'utc' => time(start, m[2]),
        'end' || 'utcend' => time(stop, m[2]),
        'timestamp' || 'lutc' || 'now' => time(now, m[2]),
        'duration' => seconds(stop.difference(start), m[2]),
        'offset' => seconds(now.difference(start), m[2]),
        final p when p.length == 1 && 'YmdHMS'.contains(p) =>
          _part(start.toUtc().add(zone), p),
        _ => m[0]!,
      },
    );
  }

  static String _part(DateTime t, String letter) {
    final n = switch (letter) {
      'Y' => t.year,
      'm' => t.month,
      'd' => t.day,
      'H' => t.hour,
      'M' => t.minute,
      _ => t.second,
    };
    return '$n'.padLeft(2, '0');
  }
}
