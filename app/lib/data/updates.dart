import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'user_store.dart';

/// La versione di Vista (la stessa di pubspec.yaml: lo controlla un test).
const appVersion = '3.1.0';

const releasesPage = 'https://github.com/christianm08/vista/releases/latest';
const latestRelease =
    'https://api.github.com/repos/christianm08/vista/releases/latest';
const releaseFiles = 'https://github.com/christianm08/vista/releases/download/';

/// Il changelog della versione [tag], così com'è stato pubblicato.
Uri changelogAt(String tag) => Uri.parse(
  'https://raw.githubusercontent.com/christianm08/vista/$tag/CHANGELOG.md',
);

/// Chiede a GitHub l'ultima versione pubblicata: a ogni avvio ([atStart]) e, ad
/// app aperta, al massimo una volta al giorno. Restituisce la nuova versione
/// finché non la si è annunciata ([UserStore.announcedRelease]).
Future<String?> checkForUpdate(UserStore user, {bool atStart = false}) async {
  final now = DateTime.now();
  final last = user.releaseCheckedAt;
  if (atStart ||
      last == null ||
      now.difference(last) >= const Duration(days: 1)) {
    try {
      final res = await http
          .get(Uri.parse(latestRelease), headers: const {'User-Agent': 'Vista'})
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final tag = (jsonDecode(res.body) as Map)['tag_name'] as String;
        user.setRelease(tag.replaceFirst('v', ''), now);
      }
    } catch (_) {
      // Senza rete si riprova al prossimo controllo.
    }
  }
  final version = user.release;
  return version != user.announcedRelease && isNewer(version, appVersion)
      ? version
      : null;
}

/// Le novità del changelog dalla versione installata a [version], una sezione
/// `## versione (data)` dopo l'altra.
String newsUpTo(String version, String changelog) {
  var wanted = false;
  final lines = <String>[];
  for (final line in const LineSplitter().convert(changelog)) {
    if (line.startsWith('## ')) {
      final v = line.substring(3).split(' ').first;
      wanted = isNewer(v, appVersion) && !isNewer(v, version);
    }
    if (wanted) lines.add(line);
  }
  return lines.join('\n').trim();
}

/// `2.10.0` è più nuova di `2.9.1`. Una versione illeggibile non lo è mai.
bool isNewer(String version, String than) {
  final a = version.split('.').map(int.tryParse).toList();
  final b = than.split('.').map(int.tryParse).toList();
  if (a.contains(null)) return false;
  for (var i = 0; i < a.length; i++) {
    final other = i < b.length ? b[i] ?? 0 : 0;
    if (a[i] != other) return a[i]! > other;
  }
  return false;
}

/// "scade tra 3 giorni", "è scaduto": solo negli ultimi 7 giorni, altrimenti
/// `null`.
String? expiryNotice(DateTime? expiresAt, DateTime now) {
  if (expiresAt == null) return null;
  final left = expiresAt.difference(now);
  if (left.isNegative) return 'è scaduto';
  if (left > const Duration(days: 7)) return null;
  final days = left.inDays;
  return switch (days) {
    0 => 'scade entro 24 ore',
    1 => 'scade tra 1 giorno',
    _ => 'scade tra $days giorni',
  };
}
