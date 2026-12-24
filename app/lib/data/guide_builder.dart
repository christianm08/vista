import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:vista_resolver/vista_resolver.dart';

const _version = 2;

class GuideRequest {
  const GuideRequest({
    required this.files,
    required this.queries,
    required this.shift,
    required this.now,
    required this.maxPastDays,
    required this.maxAge,
    required this.snapshot,
  });

  final List<({String path, String? stamp})> files;
  final List<EpgQuery> queries;
  final Duration shift;
  final DateTime now;
  final int maxPastDays;
  final Duration maxAge;
  final String snapshot;
}

typedef GuideChannel = ({String id, String name, String now});

Future<(EpgGuide, DateTime)> buildGuide(GuideRequest request) =>
    Isolate.run(() => _build(request));

Future<List<GuideChannel>> guideChannels(GuideRequest request) =>
    Isolate.run(() => _channels(request));

Future<void> packGuide(String from, String to) =>
    Isolate.run(() => _pack(from, to));

Future<void> _pack(String from, String to) async {
  final f = File(from);
  final head = await f.openRead(0, 2).expand((b) => b).toList();
  if (head.length == 2 && head[0] == 0x1f && head[1] == 0x8b) {
    await f.rename(to);
    return;
  }
  final tmp = File('$to.gz.part');
  try {
    await f
        .openRead()
        .transform(GZipCodec(level: 3).encoder)
        .pipe(tmp.openWrite());
    await tmp.rename(to);
  } finally {
    if (await tmp.exists()) await tmp.delete();
  }
}

Map<String, int> _daysOf(GuideRequest q) => {
  for (final c in q.queries)
    if (c.archiveDays > 0)
      for (final k in c.keys) k: math.min(c.archiveDays, q.maxPastDays),
};

Future<(EpgGuide, DateTime)> _build(GuideRequest q) async {
  final days = _daysOf(q);
  final key = _keyOf(q, days);
  final wanted = {for (final c in q.queries) ...c.keys};
  final (guide, at) =
      _read(q, key, wanted) ??
      ((await _parse(q, key, days)).only(wanted), q.now);
  return (guide..prepare(q.queries, q.now), at);
}

Future<List<GuideChannel>> _channels(GuideRequest q) async {
  final days = _daysOf(q);
  final key = _keyOf(q, days);
  final guide = _read(q, key, null)?.$1 ?? await _parse(q, key, days);
  final now = guide.titlesAt(q.now);
  return [
    for (final MapEntry(key: id, value: name) in guide.channels.entries)
      (id: id, name: name, now: now[id] ?? ''),
  ];
}

Future<EpgGuide> _parse(
  GuideRequest q,
  String key,
  Map<String, int> days,
) async {
  final archiveFrom = {
    for (final MapEntry(:key, :value) in days.entries)
      key: q.now.subtract(Duration(days: value)),
  };
  final data = <EpgData>[];
  for (final f in q.files) {
    var d = EpgData.empty;
    if (f.stamp != null) {
      try {
        d = await parseXmltv(
          File(f.path).openRead(),
          from: q.now.subtract(const Duration(hours: 3)),
          to: q.now.add(const Duration(hours: 30)),
          archiveFrom: archiveFrom,
          shift: q.shift,
        );
      } catch (_) {
        d = EpgData.empty;
      }
    }
    data.add(d);
  }
  final indexes = [for (final d in data) EpgGuide.indexFor(d)];
  if (data.any((d) => d.programmes.isNotEmpty)) {
    _write(q, key, data, indexes);
  }
  return EpgGuide(data, indexes: indexes);
}

(EpgGuide, DateTime)? _read(GuideRequest q, String key, Set<String>? keys) {
  try {
    final f = File(q.snapshot);
    if (!f.existsSync()) return null;
    final r = SnapshotReader(f.readAsBytesSync());
    if (r.string() != key) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(
      r.integer() * 1000,
      isUtc: true,
    );
    final age = q.now.difference(at);
    if (age.inSeconds < 0 || age > q.maxAge) return null;
    final sources = r.list(() => readEpgSource(r, keys: keys));
    return (
      EpgGuide(
        [for (final (d, _) in sources) d],
        indexes: [for (final (_, i) in sources) i],
      ),
      at,
    );
  } catch (_) {
    return null;
  }
}

void _write(
  GuideRequest q,
  String key,
  List<EpgData> data,
  List<Map<String, List<String>>> indexes,
) {
  try {
    final w = SnapshotWriter()
      ..string(key)
      ..integer(q.now.millisecondsSinceEpoch ~/ 1000)
      ..uint(data.length);
    for (var i = 0; i < data.length; i++) {
      writeEpgSource(w, data[i], indexes[i]);
    }
    final tmp = File('${q.snapshot}.${identityHashCode(w)}.tmp')
      ..writeAsBytesSync(w.finish()!, flush: true);
    tmp.renameSync(q.snapshot);
  } on FileSystemException {
    return;
  }
}

String _keyOf(GuideRequest q, Map<String, int> days) {
  final b = StringBuffer('$_version|${q.shift.inSeconds}');
  for (final f in q.files) {
    b.write('|${f.stamp}');
  }
  for (final k in days.keys.toList()..sort()) {
    b.write('|$k:${days[k]}');
  }
  return fingerprint(b.toString());
}
