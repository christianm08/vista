import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:vista_resolver/vista_resolver.dart';

const _version = 2;

final _packer = GZipCodec(level: 4);

class SourceInput {
  const SourceInput({
    required this.id,
    required this.path,
    this.idPrefix = '',
    this.credentials,
    this.liveExtension = 'ts',
  });

  final String id;
  final String path;
  final String idPrefix;
  final XtreamCredentials? credentials;
  final String liveExtension;

  String get snapshot => '$path.bin';

  List<String> get prefixes => switch (credentials) {
    final c? => [
      for (final kind in const ['live', 'movie', 'series', 'timeshift'])
        '${c.server}/$kind/${Uri.encodeComponent(c.username)}/'
            '${Uri.encodeComponent(c.password)}/',
    ],
    null => const [],
  };

  List<String> get secrets => switch (credentials) {
    final c? => [c.password, Uri.encodeComponent(c.password)],
    null => const [],
  };
}

class LibraryBuild {
  const LibraryBuild({
    required this.catalog,
    required this.channels,
    required this.vod,
    required this.hosts,
    required this.missing,
  });

  final Catalog catalog;
  final ChannelIndex channels;
  final VodIndex vod;
  final Map<String, Set<String>> hosts;
  final Set<String> missing;
}

Future<LibraryBuild> buildLibrary(
  List<SourceInput> sources,
  ChannelPrefs prefs,
  String snapshot,
) => Isolate.run(() => _build(sources, prefs, snapshot));

Future<bool> storeSource(
  SourceInput source,
  List<TransferableTypedData> content,
  Map<String, String> merges,
) => Isolate.run(() => _store(source, content, merges));

Future<void> deleteSource(SourceInput source) async {
  for (final path in [source.path, source.snapshot]) {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }
}

LibraryBuild _build(
  List<SourceInput> sources,
  ChannelPrefs prefs,
  String snapshot,
) {
  var key = _keyOf(sources, prefs.merges);
  final prefixes = [for (final s in sources) ...s.prefixes];
  Catalog? catalog;
  VodIndex? vod;
  var hosts = <String, Set<String>>{};
  final missing = <String>{};
  try {
    final r = _open(snapshot, key, prefixes);
    if (r != null) (catalog, hosts, vod) = _load(r);
  } catch (_) {
    catalog = null;
  }
  if (catalog == null || vod == null) {
    hosts = {};
    final parts = <(String, Catalog)>[];
    for (final s in sources) {
      final part = _read(s, prefs.merges);
      if (part == null) {
        missing.add(s.id);
        continue;
      }
      parts.add((s.idPrefix, part.$1));
      hosts[s.id] = part.$2;
    }
    catalog = mergeCatalogs(parts);
    vod = VodIndex(catalog.movies, catalog.series)..warm();
    if (missing.isEmpty) {
      sources.forEach(_shrink);
      key = _keyOf(sources, prefs.merges);
      final w = SnapshotWriter(prefixes: prefixes)..string(key);
      writeCatalog(w, catalog);
      w.uint(hosts.length);
      hosts.forEach((id, names) {
        w
          ..string(id)
          ..uint(names.length);
        names.forEach(w.string);
      });
      vod.write(w);
      final saved = _save(snapshot, w, [for (final s in sources) ...s.secrets]);
      if (saved != null) {
        parts.clear();
        final r = SnapshotReader(saved, prefixes: prefixes)..string();
        (catalog, hosts, vod) = _load(r);
        for (final s in sources) {
          _delete(s.snapshot);
        }
      }
    }
  }
  final channels = prefs.apply(catalog.live.channels);
  return LibraryBuild(
    catalog: catalog,
    channels: ChannelIndex(channels)..warm(),
    vod: vod..warm(),
    hosts: hosts,
    missing: missing,
  );
}

(Catalog, Map<String, Set<String>>, VodIndex) _load(SnapshotReader r) {
  final c = readCatalog(r);
  final hosts = {
    for (var n = r.uint(); n > 0; n--) r.string(): r.list(r.string).toSet(),
  };
  return (c, hosts, VodIndex(c.movies, c.series)..read(r));
}

(Catalog, Set<String>)? _read(SourceInput s, Map<String, String> merges) {
  final f = File(s.path);
  if (!f.existsSync()) return null;
  try {
    final r = _open(s.snapshot, _keyOf([s], merges), s.prefixes);
    if (r != null) return (readCatalog(r), r.list(r.string).toSet());
  } catch (_) {
    _delete(s.snapshot);
  }
  try {
    final catalog = _parse(s, _unpack(f.readAsBytesSync()), merges);
    return catalog.isEmpty ? null : (catalog, _hostsOf(catalog));
  } catch (_) {
    return null;
  }
}

bool _store(
  SourceInput s,
  List<TransferableTypedData> content,
  Map<String, String> merges,
) {
  final parts = [for (final b in content) b.materialize().asUint8List()];
  final catalog = _parse(s, parts, merges);
  if (catalog.isEmpty) return false;
  _replace(s.path, _pack(parts));
  parts.clear();
  final w = SnapshotWriter(prefixes: s.prefixes)..string(_keyOf([s], merges));
  writeCatalog(w, catalog);
  final hosts = _hostsOf(catalog);
  w.uint(hosts.length);
  hosts.forEach(w.string);
  _save(s.snapshot, w, s.secrets);
  return true;
}

const _bundle = 'VISTA1';

List<int> _pack(List<Uint8List> parts) {
  if (parts.length == 1) {
    final only = parts.single;
    return _isPacked(only) ? only : _packer.encode(only);
  }
  final out = BytesBuilder(copy: false);
  final sink = _packer.encoder.startChunkedConversion(
    ByteConversionSink.withCallback(out.add),
  );
  sink.add(
    ascii.encode('$_bundle ${[for (final p in parts) p.length].join(' ')}\n'),
  );
  for (final p in parts) {
    sink.add(p);
  }
  sink.close();
  return out.takeBytes();
}

void _shrink(SourceInput s) {
  try {
    final f = File(s.path);
    final at = f.lastModifiedSync();
    final b = f.readAsBytesSync();
    if (_isPacked(b)) return;
    _replace(s.path, _packer.encode(b));
    f.setLastModifiedSync(at);
  } on FileSystemException {
    return;
  }
}

bool _isPacked(Uint8List b) => b.length > 2 && b[0] == 0x1f && b[1] == 0x8b;

List<Uint8List> _unpack(Uint8List file) {
  final raw = _isPacked(file) ? gzip.decode(file) : file;
  final b = raw is Uint8List ? raw : Uint8List.fromList(raw);
  final mark = ascii.encode(_bundle);
  for (var i = 0; i < mark.length; i++) {
    if (i >= b.length || b[i] != mark[i]) return [b];
  }
  final end = b.indexOf(0x0a);
  var at = end + 1;
  return [
    for (final n in ascii.decode(Uint8List.sublistView(b, 7, end)).split(' '))
      Uint8List.sublistView(b, at, at += int.parse(n)),
  ];
}

Catalog _parse(
  SourceInput s,
  List<Uint8List> parts,
  Map<String, String> merges,
) => switch (s.credentials) {
  final c? when parts.length == XtreamClient.dataActions.length =>
    buildXtreamCatalogFrom(
      parts,
      c,
      liveExtension: s.liveExtension,
      merges: merges,
    ),
  final c? => buildXtreamCatalog(
    XtreamData.fromJson(
      jsonDecode(utf8.decode(parts.single)) as Map<String, dynamic>,
    ),
    c,
    liveExtension: s.liveExtension,
    merges: merges,
  ),
  null => buildM3uCatalog(
    parseM3u(utf8.decode(_plain(parts.single), allowMalformed: true)),
    merges: merges,
  ),
};

List<int> _plain(Uint8List b) => _isPacked(b) ? gzip.decode(b) : b;

Set<String> _hostsOf(Catalog c) {
  final origins = <String>{};
  void add(String url) {
    final scheme = url.indexOf('://');
    final end = scheme < 0 ? -1 : url.indexOf('/', scheme + 3);
    origins.add(end < 0 ? url : url.substring(0, end));
  }

  for (final ch in c.live.channels) {
    for (final st in ch.streams) {
      add(st.url);
    }
  }
  for (final m in c.movies) {
    add(m.url);
  }
  for (final x in c.series) {
    for (final e in x.episodes) {
      add(e.url);
    }
  }
  return {for (final o in origins) Uri.tryParse(o)?.host ?? ''}..remove('');
}

String _keyOf(List<SourceInput> sources, Map<String, String> merges) {
  final b = StringBuffer('$_version');
  for (final s in sources) {
    final stat = FileStat.statSync(s.path);
    b.write(
      '|${s.id}|${s.idPrefix}|${s.liveExtension}'
      '|${stat.size}|${stat.modified.millisecondsSinceEpoch}',
    );
  }
  for (final MapEntry(:key, :value) in merges.entries) {
    b.write('|$key>$value');
  }
  return fingerprint(b.toString());
}

SnapshotReader? _open(String path, String key, List<String> prefixes) {
  final f = File(path);
  if (!f.existsSync()) return null;
  final r = SnapshotReader(f.readAsBytesSync(), prefixes: prefixes);
  return r.string() == key ? r : null;
}

Uint8List? _save(String path, SnapshotWriter w, List<String> secrets) {
  try {
    final bytes = w.finish(secrets: secrets);
    if (bytes == null) {
      _delete(path);
      return null;
    }
    _replace(path, bytes);
    return bytes;
  } on FileSystemException {
    return null;
  }
}

void _replace(String path, List<int> bytes) {
  final tmp = File('$path.tmp')..writeAsBytesSync(bytes, flush: true);
  tmp.renameSync(path);
}

void _delete(String path) {
  try {
    final f = File(path);
    if (f.existsSync()) f.deleteSync();
  } on FileSystemException {
    return;
  }
}
