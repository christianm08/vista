import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:vista_resolver/vista_resolver.dart' show fingerprint;

class TextCache {
  TextCache(this.name);

  final String name;

  static const _keep = Duration(days: 30);

  Future<Directory?>? _folder;

  Future<Directory?> get _dir => _folder ??= _open();

  Future<Directory?> _open() async {
    try {
      final base = await getApplicationSupportDirectory();
      unawaited(_trim(base));
      return base;
    } catch (_) {
      return null;
    }
  }

  bool _owns(FileSystemEntity e) =>
      e is File && e.uri.pathSegments.last.startsWith('dati_${name}_');

  Future<String> get(
    String key,
    Duration maxAge,
    Future<String> Function() load, {
    bool Function(String text)? keep,
  }) async {
    final dir = await _dir;
    if (dir == null) return load();
    final f = File(
      '${dir.path}${Platform.pathSeparator}'
      'dati_${name}_${fingerprint(key)}.json',
    );
    String? old;
    try {
      if (await f.exists()) {
        final age = DateTime.now().difference(await f.lastModified());
        old = await f.readAsString();
        if (!age.isNegative && age < maxAge) return old;
      }
    } on FileSystemException {
      old = null;
    } on FormatException {
      old = null;
    }
    final String text;
    try {
      text = await load();
    } catch (_) {
      if (old != null) return old;
      rethrow;
    }
    if (keep == null || keep(text)) unawaited(_save(f, text));
    return text;
  }

  Future<void> _save(File f, String text) async {
    try {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(text);
      await tmp.rename(f.path);
    } on FileSystemException {
      return;
    }
  }

  Future<void> _trim(Directory d) async {
    try {
      final limit = DateTime.now().subtract(_keep);
      await for (final e in d.list()) {
        if (_owns(e) && (await e.stat()).modified.isBefore(limit)) {
          await e.delete();
        }
      }
    } on FileSystemException {
      return;
    }
  }

  Future<void> clear() async {
    final d = await _dir;
    if (d == null) return;
    try {
      await for (final e in d.list()) {
        if (_owns(e)) await e.delete();
      }
    } on FileSystemException {
      return;
    }
  }
}
