import 'dart:convert';
import 'dart:typed_data';

import 'catchup.dart';
import 'epg.dart';
import 'models.dart';

const _magic = 0x56535431;
const _mark = '\u0001';

class SnapshotWriter {
  SnapshotWriter({this.prefixes = const []});

  final List<String> prefixes;

  Uint8List _out = Uint8List(1 << 16);
  int _at = 0;
  final _ids = <String, int>{};
  final _text = StringBuffer();
  final _lengths = <int>[];

  void _need(int n) {
    if (_at + n <= _out.length) return;
    var size = _out.length * 2;
    while (size < _at + n) {
      size *= 2;
    }
    _out = Uint8List(size)..setRange(0, _at, _out);
  }

  void uint(int v) {
    _need(10);
    while (v >= 0x80) {
      _out[_at++] = v & 0x7f | 0x80;
      v >>= 7;
    }
    _out[_at++] = v;
  }

  void integer(int v) => uint(v < 0 ? (-v << 1) - 1 : v << 1);

  void optional(int? v) {
    uint(v == null ? 0 : 1);
    if (v != null) integer(v);
  }

  void string(String s) {
    var id = _ids[s];
    if (id == null) {
      id = _ids[s] = _lengths.length;
      final stored = _stored(s);
      _text.write(stored);
      _lengths.add(stored.length);
    }
    uint(id);
  }

  String _stored(String s) {
    for (var i = 0; i < prefixes.length; i++) {
      if (s.startsWith(prefixes[i])) {
        return '$_mark${String.fromCharCode(0x30 + i)}'
            '${s.substring(prefixes[i].length)}';
      }
    }
    return s.startsWith(_mark) ? '${_mark}x$s' : s;
  }

  Uint8List? finish({List<String> secrets = const []}) {
    final text = _text.toString();
    if (secrets.any((s) => s.isNotEmpty && text.contains(s))) return null;
    final bytes = utf8.encode(text);
    final body = Uint8List.sublistView(_out, 0, _at);
    final head = SnapshotWriter()
      ..uint(_magic)
      ..uint(_lengths.length);
    _lengths.forEach(head.uint);
    head
      ..uint(bytes.length)
      ..uint(body.length);
    return (BytesBuilder(copy: false)
          ..add(Uint8List.sublistView(head._out, 0, head._at))
          ..add(bytes)
          ..add(body))
        .takeBytes();
  }
}

class SnapshotReader {
  SnapshotReader(this._b, {this.prefixes = const []}) {
    if (uint() != _magic) throw const FormatException('snapshot');
    final lengths = List<int>.generate(uint(), (_) => uint());
    final textBytes = uint();
    final bodyBytes = uint();
    if (_at + textBytes + bodyBytes != _b.length) {
      throw const FormatException('snapshot');
    }
    final text = utf8.decode(Uint8List.sublistView(_b, _at, _at + textBytes));
    _at += textBytes;
    var from = 0;
    _strings = List<String>.generate(lengths.length, (i) {
      final s = text.substring(from, from += lengths[i]);
      return s.startsWith(_mark) ? _restored(s) : s;
    });
  }

  final Uint8List _b;
  final List<String> prefixes;
  late final List<String> _strings;
  int _at = 0;

  String _restored(String s) => s[1] == 'x'
      ? s.substring(2)
      : '${prefixes[s.codeUnitAt(1) - 0x30]}${s.substring(2)}';

  int uint() {
    var v = 0;
    var shift = 0;
    while (true) {
      final x = _b[_at++];
      v |= (x & 0x7f) << shift;
      if (x < 0x80) return v;
      shift += 7;
    }
  }

  int integer() {
    final v = uint();
    return v.isOdd ? -((v + 1) >> 1) : v >> 1;
  }

  int? optional() => uint() == 0 ? null : integer();

  String string() => _strings[uint()];

  List<T> list<T>(T Function() read) => List.generate(uint(), (_) => read());
}

void writeEpgSource(
  SnapshotWriter w,
  EpgData d,
  Map<String, List<String>> index,
) {
  w.uint(d.names.length);
  d.names.forEach((id, names) {
    w
      ..string(id)
      ..uint(names.length);
    names.forEach(w.string);
  });
  w.uint(d.programmes.length);
  d.programmes.forEach((id, list) {
    w
      ..string(id)
      ..uint(list.length);
    var at = 0;
    for (final p in list) {
      final start = p.start.millisecondsSinceEpoch ~/ 1000;
      w
        ..integer(start - at)
        ..integer(p.stop.millisecondsSinceEpoch ~/ 1000 - start)
        ..string(p.title)
        ..string(p.subtitle)
        ..string(p.description)
        ..string(p.category);
      at = start;
    }
  });
  w.uint(index.length);
  index.forEach((key, ids) {
    w
      ..string(key)
      ..uint(ids.length);
    ids.forEach(w.string);
  });
}

(EpgData, Map<String, List<String>>) readEpgSource(SnapshotReader r) {
  DateTime time(int s) =>
      DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true);
  final names = {
    for (var n = r.uint(); n > 0; n--) r.string(): r.list(r.string),
  };
  final programmes = <String, List<EpgProgramme>>{};
  for (var n = r.uint(); n > 0; n--) {
    final id = r.string();
    var at = 0;
    programmes[id] = r.list(() {
      final start = at += r.integer();
      final stop = start + r.integer();
      return EpgProgramme(
        start: time(start),
        stop: time(stop),
        title: r.string(),
        subtitle: r.string(),
        description: r.string(),
        category: r.string(),
      );
    });
  }
  final index = {
    for (var n = r.uint(); n > 0; n--) r.string(): r.list(r.string),
  };
  return (EpgData(programmes: programmes, names: names), index);
}

void writeCatalog(SnapshotWriter w, Catalog c) {
  final report = c.live.report;
  w
    ..uint(report.entries)
    ..uint(report.channels)
    ..uint(report.merged)
    ..string(report.epgUrl)
    ..uint(c.live.channels.length);
  for (final ch in c.live.channels) {
    w
      ..string(ch.key)
      ..integer(ch.number)
      ..string(ch.name)
      ..string(ch.monogram)
      ..string(ch.group)
      ..string(ch.tvgId)
      ..string(ch.logo)
      ..uint(ch.sourceNames.length);
    ch.sourceNames.forEach(w.string);
    w.uint(ch.streams.length);
    for (final s in ch.streams) {
      w
        ..uint(s.quality.index)
        ..string(s.url)
        ..string(s.sourceName)
        ..uint(s.catchup == null ? 0 : 1);
      if (s.catchup case final k?) {
        w
          ..string(k.template)
          ..integer(k.days);
      }
    }
  }
  w.uint(c.movies.length);
  for (final m in c.movies) {
    w
      ..string(m.id)
      ..string(m.title)
      ..string(m.url)
      ..string(m.poster)
      ..string(m.group)
      ..optional(m.year)
      ..string(m.rating)
      ..string(m.plot)
      ..optional(_seconds(m.added))
      ..string(m.genre)
      ..optional(m.tmdbId);
  }
  w.uint(c.series.length);
  for (final s in c.series) {
    w
      ..string(s.id)
      ..string(s.title)
      ..string(s.poster)
      ..string(s.group)
      ..optional(s.year)
      ..string(s.rating)
      ..string(s.plot)
      ..optional(_seconds(s.added))
      ..string(s.genre)
      ..string(s.backdrop)
      ..optional(s.tmdbId)
      ..uint(s.episodes.length);
    for (final e in s.episodes) {
      w
        ..string(e.id)
        ..string(e.title)
        ..string(e.url)
        ..integer(e.season)
        ..integer(e.number)
        ..string(e.plot)
        ..string(e.image)
        ..optional(e.duration?.inSeconds);
    }
  }
  w.uint(c.headers.length);
  c.headers.forEach((url, headers) {
    w
      ..string(url)
      ..uint(headers.length);
    headers.forEach((k, v) {
      w
        ..string(k)
        ..string(v);
    });
  });
}

int? _seconds(DateTime? t) =>
    t == null ? null : t.millisecondsSinceEpoch ~/ 1000;

DateTime? _time(int? s) => s == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true);

Catalog readCatalog(SnapshotReader r) {
  final report = ResolveReport(
    entries: r.uint(),
    channels: r.uint(),
    merged: r.uint(),
    epgUrl: r.string(),
  );
  final channels = r.list(
    () => Channel(
      key: r.string(),
      number: r.integer(),
      name: r.string(),
      monogram: r.string(),
      group: r.string(),
      tvgId: r.string(),
      logo: r.string(),
      sourceNames: r.list(r.string),
      streams: r.list(
        () => ChannelStream(
          quality: Quality.values[r.uint()],
          url: r.string(),
          sourceName: r.string(),
          catchup: r.uint() == 0 ? null : Catchup(r.string(), r.integer()),
        ),
      ),
    ),
  );
  final movies = r.list(
    () => Movie(
      id: r.string(),
      title: r.string(),
      url: r.string(),
      poster: r.string(),
      group: r.string(),
      year: r.optional(),
      rating: r.string(),
      plot: r.string(),
      added: _time(r.optional()),
      genre: r.string(),
      tmdbId: r.optional(),
    ),
  );
  final series = r.list(
    () => Series(
      id: r.string(),
      title: r.string(),
      poster: r.string(),
      group: r.string(),
      year: r.optional(),
      rating: r.string(),
      plot: r.string(),
      added: _time(r.optional()),
      genre: r.string(),
      backdrop: r.string(),
      tmdbId: r.optional(),
      episodes: r.list(
        () => Episode(
          id: r.string(),
          title: r.string(),
          url: r.string(),
          season: r.integer(),
          number: r.integer(),
          plot: r.string(),
          image: r.string(),
          duration: switch (r.optional()) {
            final s? => Duration(seconds: s),
            null => null,
          },
        ),
      ),
    ),
  );
  final headers = {
    for (var n = r.uint(); n > 0; n--)
      r.string(): {for (var k = r.uint(); k > 0; k--) r.string(): r.string()},
  };
  return Catalog(
    live: ResolveResult(channels, report),
    movies: movies,
    series: series,
    headers: headers,
  );
}
