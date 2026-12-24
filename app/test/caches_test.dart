import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vista/data/image_cache.dart';
import 'package:vista/data/recent.dart';

void main() {
  test('un logo che non esiste si chiede una volta sola', () async {
    final dir = Directory.systemTemp.createTempSync('vista_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );
    final asked = <String>[];
    // La cache crea il suo client al primo uso: qui dentro è quello finto.
    final cache = http.runWithClient(
      () => ImageDiskCache.instance,
      () => MockClient((r) async {
        asked.add(r.url.path);
        return http.Response('', r.url.path == '/manca' ? 404 : 503);
      }),
    );
    Future<void> ask(String path) => expectLater(
      cache.bytes('http://a.example$path'),
      throwsA(isA<NetworkImageLoadException>()),
    );

    await ask('/manca');
    await ask('/manca');
    expect(asked, ['/manca']);
    // Un guasto del server invece passa: si riprova.
    await ask('/guasto');
    await ask('/guasto');
    expect(asked, ['/manca', '/guasto', '/guasto']);
    // Anche dopo "Svuota cache".
    cache.forget();
    await ask('/manca');
    expect(asked.last, '/manca');
  });

  test('Recent tiene solo gli ultimi usati', () {
    final r = Recent<int, String>(3);
    for (var i = 0; i < 4; i++) {
      r[i] = '$i';
    }
    expect(r[0], isNull);
    expect(r[1], '1');
    r[4] = '4';
    expect(r[2], isNull);
    expect([r[1], r[3], r[4]], ['1', '3', '4']);
    expect(r.length, 3);
  });

  test('locandine TMDB: si scarica solo la misura che serve', () {
    const base = 'https://image.tmdb.org/t/p';
    String? small(String size, int? width) =>
        CachedNetImage.smallerTmdb('$base/$size/a1B.jpg', width);
    expect(small('w600_and_h900_bestv2', 300), '$base/w342/a1B.jpg');
    expect(small('original', 24), '$base/w185/a1B.jpg');
    expect(small('original', 1900), isNull);
    expect(small('w1280', 700), '$base/w780/a1B.jpg');
    expect(small('w342', 340), isNull);
    expect(small('w342', 100), '$base/w185/a1B.jpg');
    expect(small('w500', null), isNull);
    expect(
      CachedNetImage.smallerTmdb('http://altro.example/t/p/w500/a.jpg', 50),
      isNull,
    );
  });
}
