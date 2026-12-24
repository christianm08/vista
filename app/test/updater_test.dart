import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vista/data/updater.dart';
import 'package:vista/data/updates.dart';
import 'package:vista/theme.dart';
import 'package:vista/widgets/update_dialog.dart';

Matcher _fails(String text) => throwsA(
  isA<UpdateException>().having((e) => e.message, 'messaggio', contains(text)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  setUp(() async {
    // Spazi, accenti e apostrofi: le cartelle vere li hanno.
    tmp = await Directory.systemTemp.createTemp("vista l'àggiornamento ");
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tmp.path,
        );
  });
  tearDown(() async {
    // Il programma riaperto dallo scambio può essere ancora in chiusura.
    for (var i = 0; await tmp.exists(); i++) {
      try {
        await tmp.delete(recursive: true);
      } on FileSystemException {
        if (i > 20) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  });

  final body = List.generate(5000, (i) => i % 256);
  final good = '${sha256.convert(body)}';
  Map<String, Object> release({
    String tag = 'v99.0.0',
    String base = releaseFiles,
    Object? digest,
    List<String> others = const [],
  }) => {
    'tag_name': tag,
    'assets': [
      for (final n in [
        'Vista-99.0.0-android.apk',
        'Vista-99.0.0-windows-x64-setup.exe',
        'Vista-99.0.0-windows-x64.zip',
        ...others,
      ])
        {
          'name': n,
          'browser_download_url': '${base}v99.0.0/$n',
          'size': body.length,
          'digest': digest ?? 'sha256:$good',
        },
    ],
  };

  test('sceglie il file del dispositivo', () {
    for (final s in [
      '-android.apk',
      '-windows-x64.zip',
      '-windows-x64-setup.exe',
    ]) {
      final f = Updater.pick(release(), s);
      expect(f.version, '99.0.0');
      expect(f.url.path, endsWith('/Vista-99.0.0$s'));
      expect(f.sha256, good);
    }
  });

  test('preferisce il file della propria architettura, se c\'è', () {
    const own = '-android-armeabi-v7a.apk';
    final all = release(others: ['Vista-99.0.0-android-armeabi-v7a.apk']);
    String name(Object release) =>
        Updater.pick(release, '-android.apk', better: own).url.path;
    expect(name(all), endsWith('/Vista-99.0.0-android-armeabi-v7a.apk'));
    expect(name(release()), endsWith('/Vista-99.0.0-android.apk'));
    expect(
      Updater.pick(all, '-android.apk').url.path,
      endsWith('/Vista-99.0.0-android.apk'),
    );
  });

  test('niente file senza impronta, di altri siti o non più nuovi', () {
    const s = '-android.apk';
    expect(() => Updater.pick(release(digest: ''), s), _fails('non si può'));
    expect(
      () => Updater.pick(release(base: 'https://esempio.it/'), s),
      _fails('non si può'),
    );
    expect(
      () => Updater.pick(release(tag: 'v$appVersion'), s),
      _fails('già aggiornata'),
    );
    expect(() => Updater.pick('errore', s), _fails('non si può'));
  });

  Future<File?> download(String hash, {bool canceled = false, int? size}) =>
      http.runWithClient(
        () => Updater.download(
          UpdateFile(
            '99.0.0',
            Uri.parse('https://x/v.zip'),
            size ?? body.length,
            hash,
          ),
          onProgress: (_) {},
          canceled: () => canceled,
        ),
        () => MockClient((_) async => http.Response.bytes(body, 200)),
      );
  List<File> left() => tmp.listSync(recursive: true).whereType<File>().toList();

  test('il file integro si tiene, quello alterato si cancella', () async {
    expect(await (await download(good))!.readAsBytes(), body);
    await expectLater(download('0' * 64), _fails('non è integro'));
    expect(left(), isEmpty);
    await expectLater(download(good, size: 4999), _fails('non è integro'));
    expect(await download(good, canceled: true), isNull);
    expect(left(), isEmpty);
  });

  testWidgets('la finestra: errore, pagina come alternativa, poi il download', (
    tester,
  ) async {
    // Più lungo della finestra: si scorre con le frecce.
    final news =
        '## 99.0.0 (oggi)\n### Novità\n'
        '${[for (var i = 0; i < 60; i++) '- **Punto $i**: `x`'].join('\n')}';
    var online = false;
    var broken = false;
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildVistaTheme(),
            home: UpdateDialog(beforeExit: () async {}),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('GitHub non è raggiungibile.'), findsOneWidget);
        expect(find.text('Apri la pagina'), findsOneWidget);
        online = broken = true;
        await tester.tap(find.text('Riprova'));
        await tester.pumpAndSettle();
        expect(find.text('Aggiornamento non riuscito.'), findsOneWidget);
        broken = false;
        await tester.tap(find.text('Riprova'));
        await tester.pumpAndSettle();
      },
      () => MockClient((r) async {
        if (!online) throw const SocketException('no');
        if (r.url == changelogAt('v99.0.0')) {
          return http.Response.bytes(utf8.encode(news), 200);
        }
        return http.Response(broken ? '<html>' : jsonEncode(release()), 200);
      }),
    );
    expect(find.text('È uscita Vista 99.0.0'), findsOneWidget);
    expect(find.text('Aggiorna'), findsOneWidget);
    expect(find.text('Più tardi'), findsOneWidget);
    expect(find.text('Novità'), findsOneWidget);
    expect(find.text('Punto 0: x', findRichText: true), findsOneWidget);
    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(scroll.pixels, greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(scroll.pixels, 0);
  });

  group('Windows', () {
    late Directory app;
    File at(String p) => File('${app.path}\\$p');
    Future<void> put(Directory d, String p, String text) async {
      final f = File('${d.path}\\$p');
      await f.parent.create(recursive: true);
      await f.writeAsString(text);
    }

    setUp(() async {
      app = await Directory('${tmp.path}\\app').create();
      // Al posto di vista.exe un programma che si chiude subito.
      await File('C:\\Windows\\System32\\whoami.exe')
          .copy(at('vista.exe').path);
      await put(app, 'data\\app.so', 'vecchio');
      await put(app, 'appunti.txt', 'miei');
    });

    Future<void> stage() async {
      final src = await Directory('${tmp.path}\\src').create();
      await at('vista.exe').copy('${src.path}\\vista.exe');
      await put(src, 'data\\app.so', 'nuovo');
      await put(src, 'nuova.dll', 'nuova');
      final zip = File('${tmp.path}\\v.zip');
      final r = await Process.run('C:\\Windows\\System32\\tar.exe', [
        '-a',
        '-cf',
        zip.path,
        '-C',
        src.path,
        'vista.exe',
        'data',
        'nuova.dll', //
      ]);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      await Updater.stageWindows(zip, app);
    }

    Future<void> swapped({
      int? waitFor,
      Duration wait = const Duration(minutes: 1),
    }) async {
      // Un processo già chiuso: lo scambio parte subito.
      final closed = await Process.run('cmd', ['/c', 'exit']);
      await Updater.swapWindows(
        app,
        waitFor: waitFor ?? closed.pid,
        wait: wait,
      );
      for (var i = 0; i < 100; i++) {
        if (!Directory('${app.path}\\.vista-new').existsSync() &&
            !Directory('${app.path}\\.vista-old').existsSync()) {
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      fail('scambio non finito: ${app.listSync()}');
    }

    // Un finto installer: gli argomenti sono quelli di [Updater.startSetup].
    Future<File> setup(String commands) =>
        File('${tmp.path}\\v.cmd').writeAsString('@echo off\r\n$commands');

    test('Vista si chiude solo quando l\'installer è pronto', () async {
      final exe = await setup(
        'set "dir=%~3"\r\n'
        'set "ready=%~4"\r\n'
        'chcp 65001 > nul\r\n'
        'echo "%dir:~5%" > "%ready:~8%"\r\n',
      );
      await Updater.startSetup(exe, app);
      expect(
        (await File('${exe.path}.pronto').readAsString()).trim(),
        '"${app.path}"',
      );
    });

    test('se l\'installer si ferma, Vista resta aperta', () async {
      final exe = await setup('exit /b 1');
      // Rimasto da un tentativo precedente.
      await File('${exe.path}.pronto').writeAsString('');
      await expectLater(
        Updater.startSetup(exe, app),
        _fails('non ha permesso'),
      );
    });

    test('sostituisce solo i file di Vista', () async {
      await stage();
      expect(at('data\\app.so').readAsStringSync(), 'vecchio');
      await swapped();
      expect(at('data\\app.so').readAsStringSync(), 'nuovo');
      expect(at('nuova.dll').existsSync(), isTrue);
      expect(at('appunti.txt').readAsStringSync(), 'miei');
    });

    test('se un file è bloccato rimette tutto com\'era', () async {
      await stage();
      // Ordine alfabetico: "data" e "nuova.dll" passano, vista.exe no.
      final lock = await Process.start('powershell', [
        '-NoProfile',
        '-Command',
        "\$f=[IO.File]::Open('${at('vista.exe').path.replaceAll("'", "''")}',"
            "'Open','Read','None');'ok';Start-Sleep 60",
      ]);
      await lock.stdout.first;
      try {
        await swapped();
      } finally {
        lock.kill();
        await lock.exitCode;
      }
      expect(at('data\\app.so').readAsStringSync(), 'vecchio');
      expect(at('nuova.dll').existsSync(), isFalse);
      expect(at('vista.exe').existsSync(), isTrue);
    });

    test('se Vista è ancora aperta non tocca niente', () async {
      await stage();
      final open = await Process.start('ping', ['-n', '60', '127.0.0.1']);
      try {
        await swapped(waitFor: open.pid, wait: const Duration(seconds: 1));
      } finally {
        open.kill();
        await open.exitCode;
      }
      expect(at('data\\app.so').readAsStringSync(), 'vecchio');
      expect(at('nuova.dll').existsSync(), isFalse);
    });

    test('uno zip che non è Vista non tocca niente', () async {
      final zip = File('${tmp.path}\\v.zip')..writeAsStringSync('no');
      await expectLater(Updater.stageWindows(zip, app), _fails('cartella'));
      expect(Directory('${app.path}\\.vista-new').existsSync(), isFalse);
    });
  }, skip: Platform.isWindows ? false : 'solo su Windows');
}
