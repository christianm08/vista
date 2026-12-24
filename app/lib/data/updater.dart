import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'updates.dart';

/// Errore da mostrare così com'è.
class UpdateException implements Exception {
  const UpdateException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Il file di una nuova versione per questo dispositivo.
class UpdateFile {
  UpdateFile(this.version, this.url, this.size, this.sha256);
  final String version;
  final Uri url;
  final int size;

  /// L'impronta calcolata da GitHub.
  final String sha256;

  /// Le novità dalla versione installata; vuote se non si riesce a leggerle.
  String news = '';
}

/// Aggiorna Vista da dentro l'app: scarica il file della release, ne controlla
/// l'impronta e lo installa. Su Android conferma l'utente (e il sistema rifiuta
/// una firma diversa); su Windows Vista si chiude e si riapre aggiornata.
abstract final class Updater {
  static const _timeout = Duration(seconds: 30);
  static const _device = MethodChannel('vista/device');

  static Directory get _app => File(Platform.resolvedExecutable).parent;

  /// Su Windows chi ha installato Vista (accanto c'è il programma che la
  /// disinstalla) riceve l'installer, chi usa lo zip un altro zip.
  static String get _suffix => !Platform.isWindows
      ? '-android.apk'
      : File('${_app.path}\\unins000.exe').existsSync()
      ? '-windows-x64-setup.exe'
      : '-windows-x64.zip';

  static Future<String?> _ownApk() async {
    if (!Platform.isAndroid) return null;
    try {
      final info = await _device.invokeMapMethod<String, Object?>('hardware');
      final abi = info?['abi'] as String? ?? '';
      return abi.isEmpty ? null : '-android-$abi.apk';
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<UpdateFile> find() async {
    final http.Response res;
    try {
      res = await http
          .get(Uri.parse(latestRelease), headers: const {'User-Agent': 'Vista'})
          .timeout(_timeout);
    } catch (_) {
      throw const UpdateException('GitHub non è raggiungibile.');
    }
    if (res.statusCode != 200) {
      throw UpdateException('GitHub non risponde (errore ${res.statusCode}).');
    }
    final update = pick(
      jsonDecode(utf8.decode(res.bodyBytes)),
      _suffix,
      better: await _ownApk(),
    );
    try {
      final log = await http
          .get(changelogAt('v${update.version}'))
          .timeout(_timeout);
      if (log.statusCode == 200) {
        update.news = newsUpTo(update.version, utf8.decode(log.bodyBytes));
      }
    } catch (_) {
      // Si può aggiornare anche senza sapere cosa cambia.
    }
    return update;
  }

  /// Il file della release che finisce per [suffix]. Senza impronta, o fuori
  /// dal repository di Vista, non si installa niente.
  static UpdateFile pick(Object? release, String suffix, {String? better}) {
    if (release case {
      'tag_name': final String tag,
      'assets': final List assets,
    }) {
      final version = tag.replaceFirst('v', '');
      if (!isNewer(version, appVersion)) {
        throw const UpdateException('Vista è già aggiornata.');
      }
      for (final (wanted, a) in [
        for (final s in [?better, suffix])
          for (final a in assets) (s, a),
      ]) {
        if (a
            case {
              'name': final String name,
              'browser_download_url': final String url,
              'size': final int size,
              'digest': final String digest,
            }
            when name.endsWith(wanted) &&
                url.startsWith(releaseFiles) &&
                RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest)) {
          return UpdateFile(version, Uri.parse(url), size, digest.substring(7));
        }
      }
    }
    throw const UpdateException(
      'Questa versione non si può installare da qui.',
    );
  }

  static Future<Directory> _folder() async =>
      Directory('${(await getTemporaryDirectory()).path}/vista-update');

  /// Toglie il file scaricato per un aggiornamento precedente.
  static Future<void> clean() async {
    try {
      final dir = await _folder();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // Ancora in uso: al prossimo avvio.
    }
  }

  /// Scarica [f] e ne controlla l'impronta. `null` se si è annullato.
  static Future<File?> download(
    UpdateFile f, {
    required void Function(double) onProgress,
    required bool Function() canceled,
  }) async {
    await clean();
    final client = http.Client();
    IOSink? sink;
    File? file;
    var ok = false;
    try {
      final dir = await (await _folder()).create(recursive: true);
      file = File('${dir.path}/v.${f.url.path.split('.').last}');
      final res = await client
          .send(http.Request('GET', f.url))
          .timeout(_timeout);
      if (res.statusCode != 200) {
        throw UpdateException(
          'GitHub non risponde (errore ${res.statusCode}).',
        );
      }
      sink = file.openWrite();
      late Digest digest;
      final hash = sha256.startChunkedConversion(
        ChunkedConversionSink.withCallback((d) => digest = d.single),
      );
      var done = 0;
      await for (final chunk in res.stream.timeout(_timeout)) {
        if (canceled()) return null;
        done += chunk.length;
        if (done > f.size) break;
        hash.add(chunk);
        sink.add(chunk);
        // Senza aspettare il disco il file finirebbe tutto in memoria.
        if (done ~/ _flushEvery != (done - chunk.length) ~/ _flushEvery) {
          await sink.flush();
        }
        onProgress(done / f.size);
      }
      hash.close();
      await sink.close();
      sink = null;
      if (canceled()) return null;
      if (done != f.size || '$digest' != f.sha256) {
        throw const UpdateException(
          'Il file scaricato non è integro: non è stato installato.',
        );
      }
      ok = true;
      return file;
    } on UpdateException {
      rethrow;
    } on FileSystemException {
      throw const UpdateException('Non c\'è spazio per scaricare il file.');
    } catch (_) {
      throw const UpdateException('Download interrotto: riprova.');
    } finally {
      client.close();
      try {
        await sink?.close();
        if (!ok) await file?.delete();
      } on FileSystemException {
        // Resta nella cache: lo toglie [clean].
      }
    }
  }

  static const _flushEvery = 4 * 1024 * 1024;

  /// Installa il file scaricato. Su Windows, se va a buon fine, Vista si chiude
  /// dopo [beforeExit].
  static Future<void> install(
    File file, {
    required Future<void> Function() beforeExit,
  }) async {
    if (Platform.isWindows) {
      if (file.path.endsWith('.exe')) {
        await startSetup(file, _app);
        await beforeExit();
      } else {
        await stageWindows(file, _app);
        await beforeExit();
        await swapWindows(_app, waitFor: pid);
      }
      exit(0); // Chiudersi è parte dell'aggiornamento: libera i file in uso.
    }
    try {
      await _device.invokeMethod<void>('installApk', {'path': file.path});
    } on PlatformException {
      throw const UpdateException(
        'Questo dispositivo non permette di installare l\'aggiornamento.',
      );
    }
  }

  // --- Windows -------------------------------------------------------------------

  static const _refused = UpdateException(
    'Windows non ha permesso l\'aggiornamento: scarica la nuova versione '
    'dalla pagina.',
  );

  /// Avvia l'installer (windows/installer/vista.iss), che sostituisce i file di
  /// [app] quando Vista si è chiusa e poi la riapre. Torna solo quando è
  /// pronto: se si ferma prima, Vista resta aperta.
  static Future<void> startSetup(File setup, Directory app) async {
    final ready = File('${setup.path}.pronto');
    try {
      if (await ready.exists()) await ready.delete();
      final process = await Process.start(setup.path, [
        '/SILENT',
        '/NORESTART',
        '/DIR=${app.path}',
        '/PRONTO=${ready.path}',
      ]);
      var stopped = false;
      unawaited(process.exitCode.then((_) => stopped = true));
      for (var last = false; !last;) {
        last = stopped;
        if (await ready.exists()) return;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    } on FileSystemException {
      // Sotto.
    } on ProcessException {
      // Sotto.
    }
    throw _refused;
  }

  static const _new = '.vista-new';
  static const _old = '.vista-old';

  /// Estrae lo zip accanto a Vista: se la cartella è protetta o manca spazio
  /// ci si ferma qui, con l'app ancora intatta.
  static Future<void> stageWindows(File zip, Directory app) async {
    final dir = Directory('${app.path}\\$_new');
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create();
      final r = await Process.run(
        '${Platform.environment['SystemRoot']}\\System32\\tar.exe',
        ['-xf', zip.path, '-C', dir.path],
      );
      if (r.exitCode == 0 &&
          await File('${dir.path}\\vista.exe').exists() &&
          await File('${dir.path}\\data\\app.so').exists()) {
        return;
      }
    } on FileSystemException {
      // Sotto.
    } on ProcessException {
      // Sotto.
    }
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // Mai creata.
    }
    throw const UpdateException(
      'Vista non può modificare la sua cartella: scarica la nuova versione '
      'dalla pagina.',
    );
  }

  /// Avvia lo scambio dei file, che parte quando il processo [waitFor] si è
  /// chiuso. Torna solo quando è pronto: altrimenti Vista non deve chiudersi.
  static Future<void> swapWindows(
    Directory app, {
    required int waitFor,
    Duration wait = const Duration(minutes: 1),
  }) async {
    final ready = Directory('${app.path}\\$_old');
    try {
      if (await ready.exists()) await ready.delete(recursive: true);
      // Non `detached`: senza console PowerShell non parte. Resta comunque vivo
      // dopo la chiusura di Vista.
      await Process.start(
        '${Platform.environment['SystemRoot']}\\System32\\'
        'WindowsPowerShell\\v1.0\\powershell.exe',
        ['-NoProfile', '-NonInteractive', '-Command', _swap],
        environment: {
          'VISTA_DIR': app.path,
          'VISTA_PID': '$waitFor',
          'VISTA_WAIT': '${wait.inSeconds}',
        },
        workingDirectory: Directory.systemTemp.path,
      );
      for (var i = 0; i < 100; i++) {
        if (await ready.exists()) return;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    } on FileSystemException {
      // Sotto.
    } on ProcessException {
      // Sotto.
    }
    throw _refused;
  }

  /// Solo spostamenti dentro la stessa cartella: se uno fallisce si rimette
  /// tutto com'era. Tocca solo i file che fanno parte di Vista, poi la riapre.
  /// Se Vista non si è chiusa non fa niente: Windows lascerebbe spostare anche
  /// i file in uso.
  static const _swap = r'''
$ErrorActionPreference = 'Stop'
$app = $env:VISTA_DIR
$new = Join-Path $app '.vista-new'
$old = Join-Path $app '.vista-old'
New-Item -ItemType Directory $old | Out-Null
Wait-Process -Id $env:VISTA_PID -Timeout $env:VISTA_WAIT -ErrorAction SilentlyContinue
if (Get-Process -Id $env:VISTA_PID -ErrorAction SilentlyContinue) {
  Remove-Item -LiteralPath $new, $old -Recurse -Force -ErrorAction SilentlyContinue
  exit
}
$moved = @()
$added = @()
function Move-Safe($from, $to) {
  for ($i = 0; ; $i++) {
    try { Move-Item -LiteralPath $from -Destination $to; return }
    catch { if ($i -ge 10) { throw }; Start-Sleep -Milliseconds 500 }
  }
}
try {
  foreach ($n in (Get-ChildItem -LiteralPath $new -Force).Name) {
    $here = Join-Path $app $n
    if (Test-Path -LiteralPath $here) { Move-Safe $here (Join-Path $old $n); $moved += $n }
    Move-Safe (Join-Path $new $n) $here
    $added += $n
  }
} catch {
  foreach ($n in $added) { Remove-Item -LiteralPath (Join-Path $app $n) -Recurse -Force -ErrorAction SilentlyContinue }
  foreach ($n in $moved) { Move-Item -LiteralPath (Join-Path $old $n) -Destination (Join-Path $app $n) -ErrorAction SilentlyContinue }
}
Remove-Item -LiteralPath $new -Recurse -Force -ErrorAction SilentlyContinue
if (-not (Get-ChildItem -LiteralPath $old -Force | Where-Object { -not (Test-Path -LiteralPath (Join-Path $app $_.Name)) })) {
  Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
}
Start-Process -FilePath (Join-Path $app 'vista.exe') -WorkingDirectory $app
''';
}
