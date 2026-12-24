import 'dart:convert';
import 'dart:typed_data';

import 'catchup.dart';
import 'epg.dart';
import 'models.dart';

const _magic = 0x56535432;
const _mark = 0x01;
const _split = 0x02;

class SnapshotWriter {
  SnapshotWriter({this.prefixes = const []});

  final List<String> prefixes;

  final _body = _Bytes();
  final _text = _Bytes();
  final _sizes = _Bytes();
  final _ids = <String, int>{};

  void uint(int v) => _body.uint(v);

  void integer(int v) => uint(v < 0 ? (-v << 1) - 1 : v << 1);

  void optional(int? v) {
    uint(v == null ? 0 : 1);
    if (v != null) integer(v);
  }

  void words(Uint32List list) {
    for (final v in list) {
      _body
        ..byte(v & 0xff)
        ..byte(v >> 8 & 0xff)
        ..byte(v >> 16 & 0xff)
        ..byte(v >> 24);
    }
  }

  void string(String s) => uint(_idOf(s));

  int _idOf(String s) {
    final known = _ids[s];
    if (known != null) return known;
    final cut = _cutOf(s);
    final folder = cut == 0 ? 0 : _idOf(s.substring(0, cut));
    final id = _ids[s] = _ids.length;
    final from = _text.length;
    var ascii = true;
    if (cut > 0) {
      _text
        ..byte(_split)
        ..uint(folder);
      ascii = _text.text(s, cut);
    } else {
      final i = _prefixOf(s);
      if (i >= 0) {
        _text
          ..byte(_mark)
          ..byte(i);
        ascii = _text.text(s, prefixes[i].length);
      } else {
        if (s.isNotEmpty && s.codeUnitAt(0) <= _split) {
          _text
            ..byte(_mark)
            ..byte(0xff);
        }
        ascii = _text.text(s, 0);
      }
    }
    _sizes.uint((_text.length - from) << 1 | (ascii ? 0 : 1));
    return id;
  }

  int _prefixOf(String s) {
    for (var i = 0; i < prefixes.length; i++) {
      if (s.startsWith(prefixes[i])) return i;
    }
    return -1;
  }

  static int _cutOf(String s) {
    if (!s.contains('://')) return 0;
    final cut = s.lastIndexOf('/') + 1;
    return cut < s.length && cut > 12 ? cut : 0;
  }

  bool _exposes(String secret) {
    if (secret.isEmpty) return false;
    if (secret.length >= 8 && !secret.contains('/')) {
      return _text.contains(utf8.encode(secret));
    }
    final part = RegExp('[/=:]${RegExp.escape(secret)}(?:[/&@?#]|\$)');
    return _ids.keys.any(
      (s) => s.contains('://') && _prefixOf(s) < 0 && part.hasMatch(s),
    );
  }

  Uint8List? finish({List<String> secrets = const []}) {
    if (secrets.any(_exposes)) return null;
    final head = _Bytes()
      ..uint(_magic)
      ..uint(_ids.length)
      ..uint(_text.length)
      ..uint(_body.length);
    return (BytesBuilder(copy: false)
          ..add(head.view)
          ..add(_sizes.view)
          ..add(_text.view)
          ..add(_body.view))
        .takeBytes();
  }
}

class _Bytes {
  Uint8List _out = Uint8List(1 << 10);
  int length = 0;

  Uint8List get view => Uint8List.sublistView(_out, 0, length);

  void _need(int n) {
    if (length + n <= _out.length) return;
    var size = _out.length * 2;
    while (size < length + n) {
      size *= 2;
    }
    _out = Uint8List(size)..setRange(0, length, _out);
  }

  void byte(int v) {
    _need(1);
    _out[length++] = v;
  }

  void uint(int v) {
    _need(10);
    while (v >= 0x80) {
      _out[length++] = v & 0x7f | 0x80;
      v >>= 7;
    }
    _out[length++] = v;
  }

  bool text(String s, int from) {
    _need(s.length - from);
    final start = length;
    for (var i = from; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (c >= 0x80) {
        length = start;
        final bytes = utf8.encode(s.substring(from));
        _need(bytes.length);
        _out.setRange(length, length += bytes.length, bytes);
        return false;
      }
      _out[length++] = c;
    }
    return true;
  }

  bool contains(Uint8List what) {
    final last = length - what.length;
    final first = what[0];
    for (var i = 0; i <= last; i++) {
      if (_out[i] != first) continue;
      var k = 1;
      while (k < what.length && _out[i + k] == what[k]) {
        k++;
      }
      if (k == what.length) return true;
    }
    return false;
  }
}

class SnapshotReader {
  SnapshotReader(this._b, {this.prefixes = const []}) {
    if (uint() != _magic) throw const FormatException('snapshot');
    final count = uint();
    final textBytes = uint();
    final bodyBytes = uint();
    if (count > _b.length) throw const FormatException('snapshot');
    _sizes = Uint32List(count);
    _starts = Uint32List(count);
    var at = 0;
    for (var i = 0; i < count; i++) {
      _starts[i] = at;
      at += (_sizes[i] = uint()) >> 1;
    }
    _strings = List<String?>.filled(count, null);
    _textAt = _at;
    if (at != textBytes || _at + textBytes + bodyBytes != _b.length) {
      throw const FormatException('snapshot');
    }
    _at += textBytes;
  }

  final Uint8List _b;
  final List<String> prefixes;
  late final Uint32List _sizes;
  late final Uint32List _starts;
  late final List<String?> _strings;
  late final int _textAt;
  int _at = 0;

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

  Uint32List words(int n) {
    final out = Uint32List(n);
    for (var i = 0; i < n; i++) {
      out[i] =
          _b[_at] | _b[_at + 1] << 8 | _b[_at + 2] << 16 | _b[_at + 3] << 24;
      _at += 4;
    }
    return out;
  }

  String string() => _stringAt(uint());

  String _stringAt(int i) => _strings[i] ??= _read(i);

  (String, String) address() {
    final i = uint();
    final from = _textAt + _starts[i];
    final to = from + (_sizes[i] >> 1);
    if (from == to) return ('', '');
    switch (_b[from]) {
      case _split:
        final (folder, at) = _uintAt(from + 1);
        return (_stringAt(folder), _slice(at, to, _sizes[i].isEven));
      case _mark when _b[from + 1] != 0xff:
        return (prefixes[_b[from + 1]], _slice(from + 2, to, _sizes[i].isEven));
      default:
        return ('', _stringAt(i));
    }
  }

  (int, int) _uintAt(int at) {
    final back = _at;
    _at = at;
    final v = uint();
    final end = _at;
    _at = back;
    return (v, end);
  }

  String _read(int i) {
    final from = _textAt + _starts[i];
    final to = from + (_sizes[i] >> 1);
    final ascii = _sizes[i].isEven;
    if (from == to) return '';
    switch (_b[from]) {
      case _split:
        final (folder, at) = _uintAt(from + 1);
        return '${_stringAt(folder)}${_slice(at, to, ascii)}';
      case _mark:
        final p = _b[from + 1];
        final rest = _slice(from + 2, to, ascii);
        return p == 0xff ? rest : '${prefixes[p]}$rest';
      default:
        return _slice(from, to, ascii);
    }
  }

  String _slice(int from, int to, bool ascii) => ascii
      ? String.fromCharCodes(_b, from, to)
      : const Utf8Decoder().convert(_b, from, to);

  void skip(int n) {
    for (; n > 0; n--) {
      uint();
    }
  }

  List<T> list<T>(T Function() read) =>
      List.generate(uint(), (_) => read(), growable: false);
}

void writeEpgSource(
  SnapshotWriter w,
  EpgData d,
  Map<String, List<String>> index,
) {
  w.uint(index.length);
  index.forEach((key, ids) {
    w
      ..string(key)
      ..uint(ids.length);
    ids.forEach(w.string);
  });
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
      final start = p.startMicros ~/ Duration.microsecondsPerSecond;
      final stop = p.stopMicros ~/ Duration.microsecondsPerSecond;
      w
        ..integer(start - at)
        ..integer(stop - start)
        ..string(p.title)
        ..string(p.subtitle)
        ..string(p.description)
        ..string(p.category);
      at = start;
    }
  });
}

(EpgData, Map<String, List<String>>) readEpgSource(
  SnapshotReader r, {
  Set<String>? keys,
}) {
  final index = <String, List<String>>{};
  final wanted = keys == null ? null : <String>{};
  for (var n = r.uint(); n > 0; n--) {
    final key = r.string();
    final ids = r.list(r.string);
    if (keys == null) {
      index[key] = ids;
    } else if (keys.contains(key)) {
      index[key] = ids;
      wanted!.addAll(ids);
    }
  }
  final names = <String, List<String>>{};
  for (var n = r.uint(); n > 0; n--) {
    final id = r.string();
    if (wanted == null || wanted.contains(id)) {
      names[id] = r.list(r.string);
    } else {
      r.skip(r.uint());
    }
  }
  final programmes = <String, List<EpgProgramme>>{};
  final total = r.uint();
  for (var n = total; n > 0; n--) {
    final id = r.string();
    if (wanted != null && !wanted.contains(id)) {
      r.skip(r.uint() * 6);
      continue;
    }
    var at = 0;
    programmes[id] = r.list(() {
      final start = at += r.integer();
      final stop = start + r.integer();
      return EpgProgramme.at(
        start * Duration.microsecondsPerSecond,
        stop * Duration.microsecondsPerSecond,
        title: r.string(),
        subtitle: r.string(),
        description: r.string(),
        category: r.string(),
      );
    });
  }
  return (
    EpgData(
      programmes: programmes,
      names: names,
      partial: programmes.length < total,
    ),
    index,
  );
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
      ..uint(m.addedAt)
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
      ..uint(s.addedAt)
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
    () => Movie.split(
      id: r.string(),
      title: r.string(),
      url: r.address(),
      poster: r.address(),
      group: r.string(),
      year: r.optional(),
      rating: r.string(),
      plot: r.string(),
      addedAt: r.uint(),
      genre: r.string(),
      tmdbId: r.optional(),
    ),
  );
  final series = r.list(
    () => Series.split(
      id: r.string(),
      title: r.string(),
      poster: r.address(),
      group: r.string(),
      year: r.optional(),
      rating: r.string(),
      plot: r.string(),
      addedAt: r.uint(),
      genre: r.string(),
      backdrop: r.address(),
      tmdbId: r.optional(),
      episodes: r.list(
        () => Episode.split(
          id: r.string(),
          title: r.string(),
          url: r.address(),
          season: r.integer(),
          number: r.integer(),
          plot: r.string(),
          image: r.address(),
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
