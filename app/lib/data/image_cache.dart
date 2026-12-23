import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Immagine di rete con copia su disco: locandine e loghi si scaricano una
/// volta sola, poi si leggono dalla cache dell'app (anche dopo un riavvio).
///
/// Si usa dentro [ResizeImage] per decodificarla già alla misura giusta.
@immutable
class CachedNetImage extends ImageProvider<CachedNetImage> {
  const CachedNetImage(this.url, {this.original});

  factory CachedNetImage.sized(String url, int? width) {
    final small = smallerTmdb(url, width);
    return small == null
        ? CachedNetImage(url)
        : CachedNetImage(small, original: url);
  }

  final String url;
  final String? original;

  static final _tmdb = RegExp(
    r'^(https?://image\.tmdb\.org/t/p/)(original|w(\d+)[^/]*)(/[^/]+\.(?:jpg|jpeg|png|webp))$',
  );
  static const _widths = [185, 342, 500, 780, 1280];

  static String? smallerTmdb(String url, int? width) {
    if (width == null) return null;
    final m = _tmdb.firstMatch(url);
    if (m == null) return null;
    final now = int.tryParse(m[3] ?? '');
    for (final w in _widths) {
      if (w < width * 0.9) continue;
      return now != null && now <= w ? null : '${m[1]}w$w${m[4]}';
    }
    return null;
  }

  @override
  Future<CachedNetImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    CachedNetImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _load(decode),
    scale: 1,
    debugLabel: 'immagine di rete',
  );

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    // final bytes = await ImageDiskCache.instance.bytes(url);
    final bytes = await ImageDiskCache.instance.bytes(url, original);
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is CachedNetImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

/// Cartella delle immagini scaricate, con un limite di spazio: oltre
/// [_maxBytes] all'avvio si tolgono le più vecchie.
class ImageDiskCache {
  ImageDiskCache._();

  static final instance = ImageDiskCache._();

  // static const _maxBytes = 300 * 1024 * 1024;
  // static const _trimTo = 200 * 1024 * 1024;
  static const _maxBytes = 120 * 1024 * 1024;
  static const _trimTo = 80 * 1024 * 1024;
  static const _checkEvery = 24 * 1024 * 1024;
  static const _touchAfter = Duration(days: 1);

  int _written = 0;

  final _client = http.Client();
  final _inflight = <String, Future<Uint8List>>{};
  Future<Directory>? _dir;

  Future<Directory> get _folder => _dir ??= _open();

  Future<Directory> _open() async {
    final base = await getApplicationCacheDirectory();
    final d = Directory('${base.path}${Platform.pathSeparator}immagini');
    await d.create(recursive: true);
    unawaited(_trim(d));
    return d;
  }

  /// Dopo una pulizia della cartella: le richieste in corso non si
  /// riusano.
  void forget() => _inflight.clear();

  /// I byte dell'immagine: dal disco se c'è, altrimenti dalla rete (e poi
  /// salvata). Più richieste della stessa immagine ne fanno una sola.
  // Future<Uint8List> bytes(String url) =>
  //     _inflight[url] ??= _fetch(url).whenComplete(() {
  Future<Uint8List> bytes(String url, [String? original]) =>
      _inflight[url] ??= _fetch(url, original).whenComplete(() {
        // Graffe necessarie: `remove` restituisce questo stesso Future e
        // whenComplete lo aspetterebbe, bloccandosi per sempre.
        _inflight.remove(url);
      });

  // Future<Uint8List> _fetch(String url) async {
  //   final d = await _folder;
  //   final f = File('${d.path}${Platform.pathSeparator}${_name(url)}');
  //   try {
  //     if (await f.exists()) {
  //       final b = await f.readAsBytes();
  //       if (b.isNotEmpty) return b;
  //     }
  //   } on FileSystemException {
  //     // File illeggibile: si riscarica.
  //   }
  //   final uri = Uri.parse(url);
  Future<Uint8List> _fetch(String url, String? original) async {
    final d = await _folder;
    File at(String u) => File('${d.path}${Platform.pathSeparator}${_name(u)}');
    for (final u in [url, ?original]) {
      if (await _stored(at(u)) case final b?) return b;
    }
    try {
      return await _download(url, at(url));
    } on NetworkImageLoadException {
      if (original == null) rethrow;
      return _download(original, at(original));
    }
  }

  Future<Uint8List?> _stored(File f) async {
    try {
      final s = await f.stat();
      if (s.type == FileSystemEntityType.notFound || s.size == 0) return null;
      final now = DateTime.now();
      if (now.difference(s.modified) > _touchAfter) {
        unawaited(f.setLastModified(now).catchError((_) {}));
      }
      return await f.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  Future<Uint8List> _download(String url, File f) async {
    final uri = Uri.parse(url);
    // Intestazioni predefinite di Dart: alcuni server di loghi (es.
    // Wikimedia) rifiutano agenti sconosciuti.
    final res = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
      throw NetworkImageLoadException(statusCode: res.statusCode, uri: uri);
    }
    unawaited(_save(f, res.bodyBytes));
    return res.bodyBytes;
  }

  /// Scrive su un file temporaneo e poi lo rinomina: mai file a metà.
  Future<void> _save(File f, Uint8List bytes) async {
    final tmp = File('${f.path}.part');
    try {
      await tmp.writeAsBytes(bytes);
      await tmp.rename(f.path);
      _written += bytes.length;
      if (_written > _checkEvery) {
        _written = 0;
        await _trim(f.parent);
      }
    } on FileSystemException {
      // Disco pieno o cartella sparita: l'immagine resta solo in memoria.
    }
  }

  /// Nome del file: impronta FNV-1a a 64 bit dell'indirizzo (l'indirizzo
  /// non finisce sul disco).
  static String _name(String url) {
    var h = 0xcbf29ce484222325;
    for (final c in url.codeUnits) {
      h ^= c;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return '${h.toUnsigned(63).toRadixString(16)}.img';
  }

  Future<void> _trim(Directory d) async {
    try {
      final files = <(File, int, DateTime)>[];
      var total = 0;
      await for (final e in d.list()) {
        if (e is! File) continue;
        final s = await e.stat();
        if (e.path.endsWith('.part')) {
          if (DateTime.now().difference(s.modified) > _touchAfter) {
            await e.delete();
          }
          continue;
        }
        files.add((e, s.size, s.modified));
        total += s.size;
      }
      if (total <= _maxBytes) return;
      files.sort((a, b) => a.$3.compareTo(b.$3));
      for (final (f, size, _) in files) {
        if (total <= _trimTo) break;
        try {
          await f.delete();
          total -= size;
        } on FileSystemException {
          // In uso: si riprova al prossimo avvio.
        }
      }
    } on FileSystemException {
      // Cartella non leggibile: niente pulizia questa volta.
    }
  }
}
