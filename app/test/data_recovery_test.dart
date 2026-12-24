import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vista/data/epg_store.dart';
import 'package:vista/data/recordings.dart';
import 'package:vista/data/source_store.dart';
import 'package:vista/data/stream_recorder.dart';
import 'package:vista/screens/vod_player_screen.dart' show reachedEnd;
import 'package:vista_resolver/vista_resolver.dart';

/// Cartella dell'app e portachiavi finti.
late Directory dir;

File _cache(VistaSource s) => File('${dir.path}/src_${s.id}.m3u');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    dir = Directory.systemTemp.createTempSync('vista_test');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
    HttpOverrides.global = null; // server locali
  });
  tearDown(() async {
    // Le impostazioni si scrivono in sottofondo: si lascia finire.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    dir.deleteSync(recursive: true);
  });

  void sources(List<VistaSource> list) =>
      FlutterSecureStorage.setMockInitialValues({
        'vista.sources': jsonEncode([for (final s in list) s.toJson()]),
      });

  const a = M3uSource('http://a.example/l.m3u', userAgent: 'Mio/1');
  final b = XtreamSource(
    XtreamCredentials(server: 'http://b.example', username: 'u', password: 'p'),
    idPrefix: 'b~',
  );

  test('una cache rovinata non blocca l\'avvio', () async {
    sources([a, b]);
    _cache(
      a,
    ).writeAsStringSync('#EXTM3U\n#EXTINF:-1,Uno\nhttp://altro.example/1.ts');
    File('${dir.path}/src_${b.id}.xtream.json')
        .writeAsStringSync('{"live": "[{');
    final store = SourceStore();
    final lib = await http.runWithClient(
      store.load,
      () => MockClient((_) async => http.Response('', 500)),
    );
    expect(lib!.catalog.live.channels.single.name, 'Uno');

    // User-agent della fonte anche se i flussi stanno su un altro server.
    expect(store.headersFor('http://altro.example/1.ts'), {
      'User-Agent': 'Mio/1',
    });
    expect(store.headersFor('http://ignoto.example/1.ts'), isNull);
  });

  test('cache rovinata: la lista si riscarica', () async {
    sources([a]);
    _cache(a).writeAsStringSync('');
    final lib = await http.runWithClient(
      SourceStore().load,
      () => MockClient(
        (_) async => http.Response('#EXTM3U\n#EXTINF:-1,Due\nhttp://x/2', 200),
      ),
    );
    expect(lib!.catalog.live.channels.single.name, 'Due');
    expect(
      utf8.decode(gzip.decode(_cache(a).readAsBytesSync())),
      contains('Due'),
    );
  });

  test('guida: ad app aperta si riscarica solo se è vecchia', () async {
    sources([a]);
    _cache(a).writeAsStringSync('#EXTM3U\n#EXTINF:-1,Uno\nhttp://x/1');
    var title = 'Vecchio';
    var requests = 0;
    String xml() {
      final day = DateTime.now().toUtc();
      final d = '${day.year}${'${day.month}'.padLeft(2, '0')}';
      return '<tv><programme channel="uno" start="${d}01000000 +0000" '
          'stop="${day.year + 1}0301000000 +0000"><title>$title</title>'
          '</programme></tv>';
    }

    await http.runWithClient(
      () async {
        final store = SourceStore();
        await store.load();
        final epg = EpgStore(store);
        addTearDown(epg.dispose);
        String? now() => epg.guide.value
            .nowOn(store.library.value!.catalog.live.channels.single)
            ?.title;
        for (var i = 0; i < 100 && now() == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(now(), 'Vecchio');

        title = 'Nuovo';
        final before = requests;
        await epg.refreshIfStale();
        expect(requests, before, reason: 'guida recente');

        final meta = File('${dir.path}/epg_0.xml.meta');
        final j = jsonDecode(meta.readAsStringSync()) as Map<String, dynamic>;
        meta.writeAsStringSync(
          jsonEncode({
            ...j,
            'at': DateTime.now()
                .subtract(const Duration(hours: 7))
                .toIso8601String(),
          }),
        );
        await epg.refreshIfStale();
        expect(now(), 'Nuovo');
      },
      () => MockClient((_) async {
        requests++;
        return http.Response(xml(), 200);
      }),
    );
  });

  group('registrazioni', () {
    late HttpServer server;
    var up = true;
    var hits = 0;

    setUp(() async {
      up = true;
      hits = 0;
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((r) async {
        hits++;
        r.response.statusCode = up ? 200 : 503;
        // Ogni connessione dà pochi byte e poi cade.
        if (up) r.response.add(List.filled(100, hits));
        await r.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    test('se il flusso cade continua nello stesso file', () async {
      final rec = StreamRecorder(
        'http://127.0.0.1:${server.port}/1.ts',
        '${dir.path}/prova',
      );
      await rec.start();
      for (var i = 0; i < 100 && rec.written < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(rec.isRunning, isTrue);
      await rec.stop();
      final bytes = rec.file!.readAsBytesSync();
      expect(bytes.length, greaterThanOrEqualTo(200));
      expect(bytes.toSet(), containsAll([1, 2]));
    });

    test('se il canale non risponde la programmata si riprova', () async {
      up = false;
      final service = RecordingService.instance;
      final channels = [
        Channel(
          key: 'uno',
          number: 1,
          name: 'Uno',
          monogram: 'U',
          group: '',
          sourceNames: const ['Uno'],
          streams: [
            ChannelStream(
              quality: Quality.auto,
              url: 'http://127.0.0.1:${server.port}/1.ts',
              sourceName: 'Uno',
            ),
          ],
        ),
      ];
      final now = DateTime.now();
      final s = ScheduledRecording(
        channelKey: 'uno',
        channelName: 'Uno',
        title: 'Film',
        start: now.subtract(const Duration(minutes: 5)),
        end: now.add(const Duration(minutes: 30)),
      );
      service.schedule(s);
      await service.tick(channels, (_) => null);
      expect(service.scheduled, hasLength(1));
      expect(service.takeWarning(), contains('riprovo'));

      up = true;
      // Due giri insieme: ne parte una sola.
      await Future.wait([
        service.tick(channels, (_) => null),
        service.tick(channels, (_) => null),
      ]);
      expect(service.running, hasLength(1));
      expect(service.scheduled, isEmpty);
      expect(service.takeWarning(), isNull);
      await service.cancel(s);
      expect(service.running, isEmpty);
    });
  });

  test('film interrotto a metà: non è finito', () {
    const total = Duration(hours: 2);
    expect(reachedEnd(const Duration(minutes: 40), total), isFalse);
    expect(
      reachedEnd(const Duration(minutes: 119, seconds: 40), total),
      isTrue,
    );
    expect(reachedEnd(const Duration(minutes: 3), Duration.zero), isTrue);
    expect(reachedEnd(Duration.zero, Duration.zero), isFalse);
  });
}
