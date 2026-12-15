import 'dart:io';

/// Scrive su un file temporaneo e lo rinomina: se l'app si chiude a metà,
/// il file vecchio resta intero.
Future<void> writeAtomic(File f, String data) async {
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString(data, flush: true);
  await tmp.rename(f.path);
}
