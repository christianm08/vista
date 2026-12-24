// Genera le icone di Vista: Material Symbols Rounded (Google, Apache 2.0),
// il carattere variabile di Material 3 Expressive, ridotto ai simboli usati.
//
//   cd app
//   dart pub cache add material_symbols_icons
//   dart run tool/icons.dart
//
// Per un'icona nuova: aggiungi il suo nome (https://fonts.google.com/icons) a
// [_names] e rilancia. Il pacchetto serve solo qui, come fonte del carattere
// intero (15 MB): l'app non ne dipende e porta con sé solo il file ridotto.
//
// Scrive assets/fonts/MaterialSymbolsRounded.ttf e lib/icons.dart.
import 'dart:io';

const _names = [
  'add', 'apps', 'arrow_back', 'arrow_downward', 'arrow_forward',
  'arrow_upward', 'auto_delete', 'backspace', 'bedtime', 'bolt', 'bookmark',
  'bookmark_add', 'broken_image', 'calendar_view_week', 'check', 'check_box',
  'check_box_outline_blank', 'check_circle', 'checklist', 'chevron_left',
  'chevron_right', 'circle', 'cleaning_services', 'close', 'cloud_upload',
  'delete', 'deselect', 'dns', 'download', 'drive_file_move', 'edit', 'error',
  'expand_more', 'explore', 'fiber_manual_record', 'folder_open', 'fullscreen',
  'fullscreen_exit', 'grid_view', 'high_quality', 'history', 'home', 'image',
  'inbox', 'info', 'key', 'link', 'link_off', 'live_tv', 'lock', 'lock_open',
  'manage_search', 'memory', 'more_horiz', 'motion_photos_off', 'movie',
  'notifications_active', 'notifications_off', 'open_in_full', 'open_in_new',
  'pause', 'picture_in_picture_alt', 'pin', 'play_arrow', 'play_circle',
  'playlist_play',
  'query_stats',
  'radio_button_checked',
  'record_voice_over',
  'refresh',
  'replay',
  'schedule', 'search', 'search_off', 'select_all', 'settings',
  'settings_backup_restore', 'skip_next', 'skip_previous', 'smart_display',
  'aspect_ratio', 'speed',
  'sort', 'space_bar', 'star', 'stop_circle', 'storage', 'subscriptions',
  'subtitles', 'swap_horiz', 'sync', 'sync_alt', 'system_update_alt',
  'timelapse', 'tune', 'tv_off', 'undo', 'update', 'video_library',
  'visibility', 'visibility_off', 'volume_off', 'volume_up', //
];

const _font = 'assets/fonts/MaterialSymbolsRounded.ttf';

Future<void> main() async {
  final package = _package();
  final codes = _codes(
    File('$package/lib/iconname_to_unicode_map.dart').readAsStringSync(),
  );
  final missing = _names.where((n) => !codes.containsKey(n));
  if (missing.isNotEmpty) _stop('Simboli inesistenti: ${missing.join(', ')}');

  // Lo strumento di Flutter che riduce i caratteri delle icone nelle release:
  // tiene gli assi variabili (riempimento, peso, misura ottica).
  final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent;
  final system = Platform.isWindows
      ? 'windows-x64'
      : Platform.isMacOS
      ? 'darwin-x64'
      : 'linux-x64';
  final subset = await Process.start(
    '${flutter.path}/cache/artifacts/engine/$system/font-subset'
    '${Platform.isWindows ? '.exe' : ''}',
    [_font, '$package/lib/fonts/MaterialSymbolsRounded.ttf'],
  );
  subset.stdin.writeln(_names.map((n) => codes[n]).join(' '));
  await subset.stdin.close();
  await stderr.addStream(subset.stderr);
  await subset.stdout.drain<void>();
  if (await subset.exitCode != 0) _stop('font-subset non riuscito.');

  final out = StringBuffer('''
// Generato da tool/icons.dart: non modificare a mano.

import 'package:flutter/widgets.dart';

/// Icone di Vista: Material Symbols Rounded, il carattere variabile di
/// Material 3 Expressive. Peso e misura ottica li dà il tema; `fill: 1`
/// riempie il simbolo (voce scelta, azione principale).
abstract final class VistaIcons {
  static const family = 'Material Symbols Rounded';

''');
  for (final n in _names) {
    final hex = codes[n]!.toRadixString(16);
    out.writeln(
      '  static const ${_camel(n)} = IconData(0x$hex, fontFamily: family);',
    );
  }
  out.writeln('}');
  File('lib/icons.dart').writeAsStringSync('$out');
  stdout.writeln(
    '${_names.length} icone, ${File(_font).lengthSync() ~/ 1024} KB',
  );
}

/// La versione più recente di material_symbols_icons nella cache di pub.
String _package() {
  final cache =
      Platform.environment['PUB_CACHE'] ??
      (Platform.isWindows
          ? '${Platform.environment['LOCALAPPDATA']}/Pub/Cache'
          : '${Platform.environment['HOME']}/.pub-cache');
  final hosted = Directory('$cache/hosted/pub.dev');
  final found = [
    if (hosted.existsSync())
      for (final d in hosted.listSync().whereType<Directory>())
        if (d.path.contains('material_symbols_icons-')) d,
  ];
  if (found.isEmpty) {
    _stop('Prima: dart pub cache add material_symbols_icons');
  }
  found.sort((a, b) => a.statSync().changed.compareTo(b.statSync().changed));
  return found.last.path;
}

Map<String, int> _codes(String source) => {
  for (final m in RegExp(r"'(\w+)':\s*0x([0-9a-fA-F]+)").allMatches(source))
    m[1]!: int.parse(m[2]!, radix: 16),
};

String _camel(String name) =>
    name.replaceAllMapped(RegExp(r'_(\w)'), (m) => m[1]!.toUpperCase());

Never _stop(String message) {
  stderr.writeln(message);
  exit(1);
}
