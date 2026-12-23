import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:vista/data/guide_builder.dart';
import 'package:vista/data/library_builder.dart';
import 'package:vista_resolver/vista_resolver.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('vista_isolate'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('catalogo Xtream: codifica e lettura nell\'isolate', () async {
    final source = SourceInput(
      id: 'x',
      path: '${dir.path}/x.json',
      credentials: XtreamCredentials(
        server: 'http://p.example',
        username: 'utente1',
        password: 'segreta9',
      ),
    );
    final content = [
      for (final s in [
        '[{"category_id":"1","category_name":"Italia"}]',
        '[{"name":"Rai 1","stream_id":1,"category_id":"1"}]',
        '[]',
        '[{"name":"Vetro","stream_id":2}]',
        '[]',
        '[]',
      ])
        TransferableTypedData.fromList([utf8.encode(s)]),
    ];
    expect(await storeSource(source, content, const {}), isTrue);
    final snapshot = File('${dir.path}/library.bin');
    for (var i = 0; i < 2; i++) {
      final built = await buildLibrary(
        [source],
        const ChannelPrefs(),
        snapshot.path,
      );
      expect(built.missing, isEmpty);
      expect(built.catalog.live.channels.single.name, 'Rai 1');
      expect(built.catalog.movies.single.title, 'Vetro');
      expect(
        built.catalog.movies.single.url,
        'http://p.example/movie/utente1/segreta9/2.mp4',
      );
      expect(built.hosts['x'], {'p.example'});
      expect(
        latin1.decode(snapshot.readAsBytesSync()),
        isNot(contains('segreta9')),
      );
    }
  });

  test('guida: la copia pronta dà gli stessi programmi', () async {
    final xml = File('${dir.path}/epg.xml')
      ..writeAsStringSync(
        '<tv><programme start="20261110180000 +0000" '
        'stop="20261110190000 +0000" channel="Rai1.it">'
        '<title>Tg</title></programme></tv>',
      );
    GuideRequest request(int minute) => GuideRequest(
      files: [(path: xml.path, stamp: 'a')],
      queries: const [EpgQuery(key: 'rai 1')],
      shift: Duration.zero,
      now: DateTime.utc(2026, 11, 10, 18, minute),
      maxPastDays: 7,
      maxAge: const Duration(hours: 6),
      snapshot: '${dir.path}/epg_guide.bin',
    );
    final (first, at) = await buildGuide(request(5));
    xml.deleteSync();
    final (second, same) = await buildGuide(request(10));
    expect(same, at);
    for (final g in [first, second]) {
      expect(g.sources.single.programmes['Rai1.it']!.single.title, 'Tg');
    }
  });
}
