import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'user_store.dart';

/// La versione di Vista (la stessa di pubspec.yaml: lo controlla un test).
const appVersion = '2.7.1';

const releasesPage = 'https://github.com/christianm08/vista/releases/latest';
const latestRelease =
    'https://api.github.com/repos/christianm08/vista/releases/latest';
const releaseFiles = 'https://github.com/christianm08/vista/releases/download/';

/// Chiede a GitHub l'ultima versione pubblicata: a ogni avvio ([atStart]) e, ad
/// app aperta, al massimo una volta al giorno. Restituisce la nuova versione solo quando la si scopre ora; poi
/// resta in [UserStore.release]. Senza rete non succede niente.
Future<String?> checkForUpdate(UserStore user, {bool atStart = false}) async {
  final now = DateTime.now();
  final last = user.releaseCheckedAt;
  if (!atStart &&
      last != null &&
      now.difference(last) < const Duration(days: 1)) {
    return null;
  }
  try {
    final res = await http
        .get(Uri.parse(latestRelease), headers: const {'User-Agent': 'Vista'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final tag = (jsonDecode(res.body) as Map)['tag_name'] as String;
    final version = tag.replaceFirst('v', '');
    final known = user.release;
    user.setRelease(version, now);
    return version != known && isNewer(version, appVersion) ? version : null;
  } catch (_) {
    return null;
  }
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
