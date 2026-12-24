import 'dart:convert';
import 'dart:math';

import 'package:test/test.dart';
import 'package:vista_resolver/vista_resolver.dart';

String xml(String title) => '<?xml version="1.0"?><!DOCTYPE tv SYSTEM "xmltv.dtd">'
    '<!-- <programme> --><tv a="1 > 0">'
    '<programme start="20261110180000 +0100" stop="20261110190000 +0100" channel="a">'
    '<title>$title</title><desc>Trama</desc></programme>'
    '<programme start="20261110190000 +0100" stop="20261110200000 +0100" channel="a">'
    '<title>Dopo</title></programme></tv>';

Stream<List<int>> pieces(List<int> bytes, int seed) async* {
  final random = Random(seed);
  for (var i = 0; i < bytes.length;) {
    final end = min(bytes.length, i + 1 + random.nextInt(24));
    yield bytes.sublist(i, end);
    i = end;
  }
}

Future<List<String>> titles(List<int> bytes, {int seed = 0}) async {
  final data = await parseXmltv(pieces(bytes, seed));
  return [for (final p in data.programmes['a'] ?? const <EpgProgramme>[]) p.title];
}

void main() {
  test('entità, CDATA e caratteri spezzati fra due blocchi', () async {
    final cases = {
      'Tom &amp; Jerry &#8211; &#xE8; &boh; & basta': 'Tom & Jerry – è &boh; & basta',
      '<![CDATA[a > b <i>]]> è 🎬': 'a > b <i> è 🎬',
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      final bytes = utf8.encode(xml(key));
      for (var seed = 0; seed < 100; seed++) {
        expect(await titles(bytes, seed: seed), [value, 'Dopo']);
      }
    }
  });

  test('un errore nel file non fa perdere tutta la guida', () async {
    expect(await titles(utf8.encode(xml('5 < 6'))), ['5 < 6', 'Dopo']);
    expect(await titles(latin1.encode(xml('Città'))), ['Citt\u{FFFD}', 'Dopo']);
    final cut = xml('Tg1');
    expect(await titles(utf8.encode(cut.substring(0, cut.indexOf('<title>Dopo')))), ['Tg1']);
    expect(await titles(utf8.encode('<html><body>503</body></html>')), isEmpty);
  });

  test('un tag mai chiuso non blocca il resto', () async {
    final filler = '<x>${'a' * 200}</x>' * 12000;
    final broken = xml('Tg1').replaceFirst('<tv a="1 > 0">', '<tv a="1>$filler');
    final data = await parseXmltv(Stream.value(utf8.encode(broken)));
    expect(data.programmes['a']!.map((p) => p.title), ['Tg1', 'Dopo']);
  });
}
