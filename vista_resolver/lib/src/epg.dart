import 'dart:async';
// import 'dart:convert';
import 'dart:io' show gzip;

// import 'package:xml/xml_events.dart';

import 'fold.dart';
import 'logos.dart' show logoKey;
import 'models.dart';
import 'normalize.dart';
import 'xmltv_scanner.dart';

/// Guida principale di Vista (XMLTV); in mancanza si usa quella della lista.
final defaultEpgUri = Uri.parse('https://epg.lat/files/it.xml.gz');

/// Un programma della guida.
class EpgProgramme {
  // const EpgProgramme({
  //   required this.start,
  //   required this.stop,
  //   required this.title,
  //   this.subtitle = '',
  //   this.description = '',
  //   this.category = '',
  // });
  //
  // final DateTime start;
  // final DateTime stop;
  EpgProgramme({
    required DateTime start,
    required DateTime stop,
    required String title,
    String subtitle = '',
    String description = '',
    String category = '',
  }) : this.at(
          start.microsecondsSinceEpoch,
          stop.microsecondsSinceEpoch,
          title: title,
          subtitle: subtitle,
          description: description,
          category: category,
          isUtc: start.isUtc,
        );

  const EpgProgramme.at(
    this.startMicros,
    this.stopMicros, {
    required this.title,
    this.subtitle = '',
    this.description = '',
    this.category = '',
    this.isUtc = true,
  });

  final int startMicros;
  final int stopMicros;
  final bool isUtc;

  DateTime get start =>
      DateTime.fromMicrosecondsSinceEpoch(startMicros, isUtc: isUtc);
  DateTime get stop =>
      DateTime.fromMicrosecondsSinceEpoch(stopMicros, isUtc: isUtc);
  final String title;
  final String subtitle;
  final String description;
  final String category;

  // Duration get duration => stop.difference(start);
  //
  // bool isOnAt(DateTime t) => !t.isBefore(start) && t.isBefore(stop);
  Duration get duration => Duration(microseconds: stopMicros - startMicros);

  bool isOnAt(DateTime t) {
    final now = t.microsecondsSinceEpoch;
    return now >= startMicros && now < stopMicros;
  }

  /// Quanto è già andato in onda, da 0 a 1.
  double progressAt(DateTime t) {
    final total = duration.inSeconds;
    if (total <= 0) return 0;
    // return (t.difference(start).inSeconds / total).clamp(0.0, 1.0);
    final gone = t.microsecondsSinceEpoch - startMicros;
    return (gone ~/ Duration.microsecondsPerSecond / total).clamp(0.0, 1.0);
  }
}

/// Contenuto di un file XMLTV: programmi per id del canale e nomi dei canali.
class EpgData {
  // const EpgData({required this.programmes, required this.names});
  const EpgData({
    required this.programmes,
    required this.names,
    this.partial = false,
  });

  static const empty = EpgData(programmes: {}, names: {});

  /// id XMLTV → programmi ordinati per inizio.
  final Map<String, List<EpgProgramme>> programmes;

  /// id XMLTV → `display-name`.
  final Map<String, List<String>> names;

  final bool partial;

  bool get isEmpty => programmes.isEmpty && !partial;

  int get programmeCount =>
      programmes.values.fold(0, (sum, list) => sum + list.length);

  /// Ultimo istante coperto dalla guida (per capire se è vecchia).
  DateTime? get lastStop {
    DateTime? last;
    for (final list in programmes.values) {
      if (list.isEmpty) continue;
      final s = list.last.stop;
      if (last == null || s.isAfter(last)) last = s;
    }
    return last;
  }
}

// const _pastDescription = 200;

/// Chiave di abbinamento di un id XMLTV o di un `tvg-id`: senza paese, senza
/// numero del canale e senza qualità. `Rai.1.HD..101.it`, `Rai1.it@HD` e
/// `Rai1.it` → `rai1`.
String epgIdKey(String id) {
  var s = id.trim().toLowerCase();
  final at = s.indexOf('@');
  if (at >= 0) s = s.substring(0, at);
  s = s
      .replaceFirst(RegExp(r'\.[a-z]{2,3}$'), '')
      .replaceFirst(RegExp(r'\.{2,}\d+$'), '')
      .replaceAll('.', ' ');
  return logoKey(normalizeName(s).key);
}

/// Chiave di abbinamento di un nome (`display-name` o nome del canale).
String epgNameKey(String name) => logoKey(normalizeName(name).key);

/// Legge un file XMLTV a flusso (anche compresso con gzip, riconosciuto dai
/// primi byte) tenendo solo i programmi fra [from] e [to]: le guide complete
/// pesano decine di MB. [shift] corregge le guide con gli orari sbagliati
/// (si somma a inizio e fine di ogni programma).
///
/// [archiveFrom]: per i canali con l'archivio, da quando tenere i programmi
/// (chiavi di [EpgGuide.keysOf]). Dei programmi prima di [from] si accorcia la
/// descrizione: possono essere giorni interi per centinaia di canali.
Future<EpgData> parseXmltv(
  Stream<List<int>> bytes, {
  DateTime? from,
  Map<String, DateTime> archiveFrom = const {},
  DateTime? to,
  Duration shift = Duration.zero,
}) async {
  // final events = (await _decompressed(bytes))
  //     .transform(utf8.decoder)
  //     .toXmlEvents()
  //     .normalizeEvents()
  //     .flatten();

  final names = <String, List<String>>{};
  // final programmes = <String, List<EpgProgramme>>{};

  final since = <String, DateTime?>{};
  DateTime? sinceFor(String id) => archiveFrom.isEmpty
      ? from
      : since.putIfAbsent(id, () {
          for (final k in EpgGuide._keysOfId(id, names[id])) {
            if (archiveFrom[k] case final t?) return t;
          }
          return from;
        });

  // String? channelId;
  // _Programme? cur;
  // String? capture; // elemento di cui si sta leggendo il testo
  // final text = StringBuffer();
  //
  // await for (final e in events) {
  //   if (e is XmlStartElementEvent) {
  //     switch (e.name) {
  //       case 'channel':
  //         channelId = e.isSelfClosing ? null : _attr(e, 'id');
  //       case 'display-name' when channelId != null && !e.isSelfClosing:
  //         capture = 'display-name';
  //         text.clear();
  //       case 'programme':
  //         cur = null;
  //         if (e.isSelfClosing) break;
  //         final start = parseXmltvTime(_attr(e, 'start'))?.add(shift);
  //         final stop = parseXmltvTime(_attr(e, 'stop'))?.add(shift);
  //         final channel = _attr(e, 'channel');
  //         if (start == null || channel.isEmpty) break;
  //         final end = stop ?? start.add(const Duration(minutes: 30));
  //         final oldest = sinceFor(channel);
  //         if ((oldest != null && !end.isAfter(oldest)) ||
  //             (to != null && !start.isBefore(to))) {
  //           break;
  //         }
  //         cur = _Programme(channel, start, end);
  //       case 'title' || 'sub-title' || 'desc' || 'category'
  //           when cur != null && !e.isSelfClosing:
  //         capture = e.name;
  //         text.clear();
  //     }
  //   } else if (capture != null && e is XmlTextEvent) {
  //     text.write(e.value);
  //   } else if (capture != null && e is XmlCDATAEvent) {
  //     text.write(e.value);
  //   } else if (e is XmlEndElementEvent) {
  //     final value = text.toString().trim();
  //     switch (e.name) {
  //       case 'display-name' when capture == 'display-name':
  //         if (value.isNotEmpty) {
  //           names.putIfAbsent(channelId!, () => []).add(value);
  //         }
  //       case 'title' when capture == 'title':
  //         cur!.title ??= value;
  //       case 'sub-title' when capture == 'sub-title':
  //         cur!.subtitle ??= value;
  //       case 'desc' when capture == 'desc':
  //         cur!.description ??= value;
  //       case 'category' when capture == 'category':
  //         cur!.category ??= value;
  //       case 'programme':
  //         final p = cur;
  //         if (p != null && (p.title ?? '').isNotEmpty) {
  //           final about = p.description ?? '';
  //           final past = from != null && !p.stop.isAfter(from);
  //           programmes.putIfAbsent(p.channel, () => []).add(EpgProgramme(
  //                 start: p.start,
  //                 stop: p.stop,
  //                 title: p.title!,
  //                 subtitle: p.subtitle ?? '',
  //                 description: past && about.length > _pastDescription
  //                     ? '${about.substring(0, _pastDescription)}…'
  //                     : about,
  //                 category: p.category ?? '',
  //               ));
  //         }
  //         cur = null;
  //       case 'channel':
  //         channelId = null;
  //     }
  //     capture = null;
  //   }
  // }
  //
  // for (final list in programmes.values) {
  //   list.sort((a, b) => a.start.compareTo(b.start));
  // }
  // return EpgData(programmes: programmes, names: names);
  final scanner = XmltvScanner(from, to, shift, names, sinceFor);
  await for (final chunk in await _decompressed(bytes)) {
    scanner.add(chunk);
  }
  return scanner.close();
}

/// `20261110203000 +0100` → istante UTC.
DateTime? parseXmltvTime(String s) {
  final m =
      RegExp(r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?\s*([+-]\d{4})?')
          .firstMatch(s.trim());
  if (m == null) return null;
  int g(int i) => int.parse(m.group(i)!);
  var t =
      DateTime.utc(g(1), g(2), g(3), g(4), g(5), m.group(6) == null ? 0 : g(6));
  final tz = m.group(7);
  if (tz != null) {
    final sign = tz.startsWith('-') ? -1 : 1;
    final offset = Duration(
        hours: int.parse(tz.substring(1, 3)),
        minutes: int.parse(tz.substring(3)));
    t = sign > 0 ? t.subtract(offset) : t.add(offset);
  }
  return t;
}

class EpgQuery {
  const EpgQuery({
    required this.key,
    this.tvgId = '',
    this.epgId = '',
    this.rename = '',
    this.archiveDays = 0,
  });

  EpgQuery.of(Channel c)
      : this(
          key: c.key,
          tvgId: c.tvgId,
          epgId: c.epgId,
          rename: c.renamed ? c.name : '',
          archiveDays: c.archiveDays,
        );

  final String key;
  final String tvgId;
  final String epgId;
  final String rename;
  final int archiveDays;

  String get id =>
      epgId.isEmpty && rename.isEmpty ? key : '$key#$epgId#$rename';

  List<String> get keys => epgId.isNotEmpty
      ? ['#${epgId.toLowerCase()}']
      : [
          if (tvgId.isNotEmpty) '#${tvgId.toLowerCase()}',
          if (tvgId.isNotEmpty) epgIdKey(tvgId),
          epgNameKey(key),
          if (rename.isNotEmpty) epgNameKey(rename),
        ];
}

class _EpgMatch {
  _EpgMatch(this.tvgId, this.id, this.programmes);

  final String tvgId;
  final String id;
  final List<EpgProgramme> programmes;
  List<String>? titles;
}

/// Una o più guide in ordine di priorità, con l'abbinamento ai canali.
class EpgGuide {

  EpgGuide(this.sources, {List<Map<String, List<String>>>? indexes}) {
    _indexes.addAll(indexes ?? [for (final s in sources) indexFor(s)]);
  }

  /// Indice chiave → id XMLTV di una guida; costoso con migliaia di canali,
  /// quindi si può calcolare in un isolate e passarlo al costruttore.
  static Map<String, List<String>> indexFor(EpgData s) {
    final index = <String, List<String>>{};
    for (final id in {...s.programmes.keys, ...s.names.keys}) {
      final [exact, ...others] = _keysOfId(id, s.names[id]);
      index.putIfAbsent(exact, () => [id]);
      for (final key in others) {
        if (key.isEmpty) continue;
        final ids = index.putIfAbsent(key, () => []);
        if (!ids.contains(id)) ids.add(id);
      }
    }
    return index;
  }

  /// Le chiavi di un canale della guida: l'id esatto, semplificato, i nomi.
  static List<String> _keysOfId(String id, List<String>? names) => [
        '#${id.toLowerCase()}',
        epgIdKey(id),
        for (final n in names ?? const <String>[]) epgNameKey(n),
      ];

  /// Le chiavi con cui si cerca un canale, dalla più precisa.
  // static List<String> keysOf(Channel c) => c.epgId.isNotEmpty
  //     ? ['#${c.epgId.toLowerCase()}']
  //     : [
  //         if (c.tvgId.isNotEmpty) '#${c.tvgId.toLowerCase()}',
  //         if (c.tvgId.isNotEmpty) epgIdKey(c.tvgId),
  //         epgNameKey(c.key),
  //         if (c.renamed) epgNameKey(c.name),
  //       ];
  static List<String> keysOf(Channel c) => EpgQuery.of(c).keys;

  static final empty = EpgGuide(const []);

  final List<EpgData> sources;
  final _indexes = <Map<String, List<String>>>[];
  // final _cache = <String, (String, List<EpgProgramme>)>{};
  //
  // bool get isEmpty => sources.every((s) => s.programmes.isEmpty);
  final _cache = <String, _EpgMatch>{};

  bool get isEmpty => sources.every((s) => s.isEmpty);

  /// Programmi di un canale: prima per `tvg-id` esatto, poi per `tvg-id`
  /// semplificato, infine per nome. Fra più candidati vince la prima guida
  /// che ha programmi in onda o futuri rispetto a [now].
  /// Il canale scelto dall'utente ([Channel.epgId]) vince su tutto.
  List<EpgProgramme> forChannel(Channel c, {DateTime? now}) =>
      _match(c, now).programmes;

  /// Id XMLTV abbinato al canale; vuoto se la guida non lo ha.
  String matchedId(Channel c, {DateTime? now}) => _match(c, now).id;

  // (String, List<EpgProgramme>) _match(Channel c, DateTime? now) =>
  //     _cache.putIfAbsent(
  //       '${c.key}#${c.epgId}#${c.tvgId}#${c.renamed ? c.name : ''}',
  //       () => _lookup(c, now ?? DateTime.now()),
  //     );
  //
  // (String, List<EpgProgramme>) _lookup(Channel c, DateTime now) {
  //   final keys = keysOf(c);
  _EpgMatch _match(Channel c, DateTime? now) {
    final key = _keyOf(c);
    final known = _cache[key];
    if (known != null && known.tvgId == c.tvgId) return known;
    final (id, list) = _lookup(EpgQuery.of(c), now ?? DateTime.now());
    return _cache[key] = _EpgMatch(c.tvgId, id, list);
  }

  static String _keyOf(Channel c) => c.epgId.isEmpty && !c.renamed
      ? c.key
      : '${c.key}#${c.epgId}#${c.renamed ? c.name : ''}';

  List<String> titlesOf(Channel c, {DateTime? now}) {
    final m = _match(c, now);
    return m.titles ??= [for (final p in m.programmes) foldText(p.title)];
  }

  bool covers(Iterable<Channel> channels) => channels.every(
        (c) => _cache[_keyOf(c)]?.tvgId == c.tvgId,
      );

  void prepare(Iterable<EpgQuery> queries, DateTime now) {
    final folded = <String, String>{};
    final done = Map<List<EpgProgramme>, List<String>>.identity();
    for (final q in queries) {
      final (id, list) = _lookup(q, now);
      _cache[q.id] = _EpgMatch(q.tvgId, id, list)
        ..titles = done[list] ??= [
          for (final p in list) folded[p.title] ??= foldText(p.title),
        ];
    }
  }

  EpgGuide only(Set<String> keys) {
    final data = <EpgData>[];
    final indexes = <Map<String, List<String>>>[];
    for (var i = 0; i < sources.length; i++) {
      final index = {
        for (final k in keys)
          if (_indexes[i][k] case final ids?) k: ids,
      };
      final ids = {for (final l in index.values) ...l};
      final s = sources[i];
      final programmes = {
        for (final id in ids)
          if (s.programmes[id] case final list?) id: list,
      };
      data.add(EpgData(
        programmes: programmes,
        names: {
          for (final id in ids)
            if (s.names[id] case final names?) id: names,
        },
        partial: s.partial || programmes.length < s.programmes.length,
      ));
      indexes.add(index);
    }
    return EpgGuide(data, indexes: indexes);
  }

  (String, List<EpgProgramme>) _lookup(EpgQuery c, DateTime now) {
    final keys = c.keys;
    (String, List<EpgProgramme>)? best;
    (String, List<EpgProgramme>)? stale;
    // Le guide successive completano solo i giorni passati dell'archivio.
    List<EpgProgramme> withPast(
      List<EpgProgramme> list,
      List<EpgProgramme> other,
    ) {
      // final first = list.first.start;
      // final past = [
      //   for (final p in other)
      //     if (!p.stop.isAfter(first)) p,
      // ];
      final first = list.first.startMicros;
      final past = [
        for (final p in other)
          if (p.stopMicros <= first) p,
      ];
      return past.isEmpty ? list : [...past, ...list];
    }

    for (var i = 0; i < sources.length; i++) {
      for (final k in keys) {
        for (final id in _indexes[i][k] ?? const <String>[]) {
          final list = sources[i].programmes[id];
          if (list == null || list.isEmpty) continue;
          if (best != null) {
            best = (best.$1, withPast(best.$2, list));
          } else if (list.last.stop.isAfter(now)) {
            best = (id, stale == null ? list : withPast(list, stale.$2));
            if (c.archiveDays == 0) return (id, list);
          } else {
            stale ??= (id, list);
          }
        }
      }
    }
    return best ?? stale ?? ('', const []);
  }

  /// Canali di tutte le guide (id → primo nome), per la scelta manuale.
  Map<String, String> get channels => {
        for (final s in sources)
          for (final MapEntry(:key, :value) in s.programmes.entries)
            if (value.isNotEmpty)
              key: (s.names[key] ?? const []).firstOrNull ?? key,
      };

  Map<String, String> titlesAt(DateTime now) {
    final out = <String, String>{};
    for (final s in sources) {
      s.programmes.forEach((id, list) {
        if (out.containsKey(id)) return;
        for (final p in list) {
          if (p.isOnAt(now)) {
            out[id] = p.title;
            return;
          }
        }
      });
    }
    return out;
  }

  /// Programma in onda e i successivi (al massimo [count] in tutto).
  List<EpgProgramme> upcoming(Channel c, {DateTime? now, int count = 3}) {
    final t = now ?? DateTime.now();
    final list = forChannel(c, now: t);
    // final i = list.indexWhere((p) => p.stop.isAfter(t));
    // if (i < 0) return const [];
    // return list.sublist(i, (i + count).clamp(0, list.length));
    final at = t.microsecondsSinceEpoch;
    final i = list.indexWhere((p) => p.stopMicros > at);
    if (i < 0) return const [];
    return list.sublist(i, (i + count).clamp(0, list.length));
  }

  EpgProgramme? nowOn(Channel c, {DateTime? now}) {
    final t = now ?? DateTime.now();
    // for (final p in upcoming(c, now: t, count: 1)) {
    //   if (p.isOnAt(t)) return p;
    // }
    // return null;
    final at = t.microsecondsSinceEpoch;
    for (final p in forChannel(c, now: t)) {
      if (p.stopMicros > at) return p.startMicros <= at ? p : null;
    }
    return null;
  }
}

// String _attr(XmlStartElementEvent e, String name) {
//   for (final a in e.attributes) {
//     if (a.name == name) return a.value;
//   }
//   return '';
// }

Future<Stream<List<int>>> _decompressed(Stream<List<int>> input) async {
  final it = StreamIterator(input);
  if (!await it.moveNext()) return const Stream.empty();
  final head = it.current;
  Stream<List<int>> all() async* {
    yield head;
    while (await it.moveNext()) {
      yield it.current;
    }
  }

  final gz = head.length >= 2 && head[0] == 0x1f && head[1] == 0x8b;
  return gz ? all().transform(gzip.decoder) : all();
}

// class _Programme {
//   _Programme(this.channel, this.start, this.stop);
//   final String channel;
//   final DateTime start;
//   final DateTime stop;
//   String? title;
//   String? subtitle;
//   String? description;
//   String? category;
// }
