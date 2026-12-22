import 'catchup.dart';
import 'models.dart';

final _headerEpg = RegExp(r'(?:x-tvg-url|url-tvg)="([^"]*)"', caseSensitive: false);
final _attr = RegExp(r'([\w-]+)="([^"]*)"');
final _newline = RegExp(r'\r?\n');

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

  for (final raw in text.split(_newline)) {
    final line = raw.replaceAll('﻿', '').trim();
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
  final attrs = <String, String>{};
  var end = 0;
  for (final m in _attr.allMatches(line)) {
    attrs[m.group(1)!.toLowerCase()] = m.group(2)!;
    end = m.end;
  }
  return (attrs, end);
}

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
