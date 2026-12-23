import 'catchup.dart';
import 'models.dart';

final _headerEpg = RegExp(r'(?:x-tvg-url|url-tvg)="([^"]*)"', caseSensitive: false);
// final _attr = RegExp(r'([\w-]+)="([^"]*)"');
// final _newline = RegExp(r'\r?\n');

/// Legge una lista M3U/M3U8 estesa.
///
/// Riconosce `x-tvg-url`/`url-tvg` nell'intestazione e, per ogni `#EXTINF`,
/// `tvg-id`, `tvg-logo`, `group-title` e il nome dopo gli attributi (che può
/// contenere virgole). User-agent e referrer richiesti dalla voce si leggono
/// dagli attributi o da `#EXTVLCOPT`, la categoria anche da `#EXTGRP`. Le
/// altre righe che iniziano con `#` vengono ignorate.
M3uPlaylist parseM3u(String text) {
  var epgUrl = '';
  // Archivio dichiarato nell'intestazione: vale per tutte le voci.
  var defaults = const <String, String>{};
  final entries = <M3uEntry>[];
  _Pending? cur;

  // for (final raw in text.split(_newline)) {
  //   final line = raw.replaceAll('﻿', '').trim();
  //   if (line.isEmpty) continue;
  for (var i = 0; i <= text.length;) {
    var end = text.indexOf('\n', i);
    if (end < 0) end = text.length;
    var line = text.substring(i, end).trim();
    i = end + 1;
    if (line.contains('\uFEFF')) line = line.replaceAll('\uFEFF', '').trim();
    if (line.isEmpty) continue;

    if (line.startsWith('#EXTM3U')) {
      final m = _headerEpg.firstMatch(line);
      if (m != null) epgUrl = m.group(1)!;
      defaults = _attributes(line).$1;
    } else if (line.startsWith('#EXTINF')) {
      final (attrs, end) = _attributes(line);
      String archive(String name) => attrs[name] ?? defaults[name] ?? '';
      var ci = line.indexOf(',', end);
      if (ci < 0) ci = line.lastIndexOf(',');
      cur = _Pending(
        name: ci >= 0 ? line.substring(ci + 1).trim() : 'Senza nome',
        tvgId: attrs['tvg-id'] ?? '',
        logo: attrs['tvg-logo'] ?? '',
        group: attrs['group-title'] ?? '',
        declaredType: attrs['tvg-type'] ?? attrs['type'] ?? '',
        userAgent: attrs['http-user-agent'] ?? attrs['user-agent'] ?? '',
        referrer: attrs['http-referrer'] ?? '',
        catchup: archive('catchup'),
        catchupSource: archive('catchup-source'),
        catchupDays: archive('catchup-days'),
      );
    } else if (line.startsWith('#EXTGRP:')) {
      if (cur != null && cur.group.isEmpty) {
        cur.group = line.substring('#EXTGRP:'.length).trim();
      }
    } else if (line.startsWith('#EXTVLCOPT:')) {
      final option = line.substring('#EXTVLCOPT:'.length);
      final eq = option.indexOf('=');
      if (cur == null || eq < 0) continue;
      final value = option.substring(eq + 1).trim();
      switch (option.substring(0, eq).trim().toLowerCase()) {
        case 'http-user-agent':
          cur.userAgent = value;
        case 'http-referrer':
          cur.referrer = value;
      }
    } else if (!line.startsWith('#') && cur != null) {
      entries.add(M3uEntry(
        name: cur.name,
        url: line,
        tvgId: cur.tvgId,
        logo: cur.logo,
        group: _orDefault(cur.group, 'Altri'),
        declaredType: cur.declaredType,
        headers: {
          if (cur.userAgent.isNotEmpty) 'User-Agent': cur.userAgent,
          if (cur.referrer.isNotEmpty) 'Referer': cur.referrer,
        },
        catchup: Catchup.fromM3u(
          line,
          type: cur.catchup,
          source: cur.catchupSource,
          days: cur.catchupDays,
        ),
      ));
      cur = null;
    }
  }

  return M3uPlaylist(epgUrl: epgUrl, entries: entries);
}

/// Gli attributi `nome="valore"` di una riga e dove finisce l'ultimo.
(Map<String, String>, int) _attributes(String line) {
//   final attrs = <String, String>{};
//   var end = 0;
//   for (final m in _attr.allMatches(line)) {
//     attrs[m.group(1)!.toLowerCase()] = m.group(2)!;
//     end = m.end;
//   }
//   return (attrs, end);
// }
  final attrs = <String, String>{};
  var end = 0;
  var i = 0;
  while (true) {
    final eq = line.indexOf('="', i);
    if (eq < 0) return (attrs, end);
    var name = eq;
    while (name > end && _isNameChar(line.codeUnitAt(name - 1))) {
      name--;
    }
    if (name == eq) {
      i = eq + 1;
      continue;
    }
    final quote = line.indexOf('"', eq + 2);
    if (quote < 0) return (attrs, end);
    attrs[line.substring(name, eq).toLowerCase()] =
        line.substring(eq + 2, quote);
    end = i = quote + 1;
  }
}

bool _isNameChar(int c) =>
    (c | 0x20) >= 0x61 && (c | 0x20) <= 0x7a ||
    c >= 0x30 && c <= 0x39 ||
    c == 0x5f ||
    c == 0x2d;

String _orDefault(String v, String d) => v.isEmpty ? d : v;

class _Pending {
  _Pending({
    required this.name,
    required this.tvgId,
    required this.logo,
    required this.group,
    required this.declaredType,
    required this.userAgent,
    required this.referrer,
    required this.catchup,
    required this.catchupSource,
    required this.catchupDays,
  });
  final String name;
  final String tvgId;
  final String logo;
  String group;
  final String declaredType;
  String userAgent;
  String referrer;
  final String catchup;
  final String catchupSource;
  final String catchupDays;
}
