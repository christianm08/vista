import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vista/data/updates.dart';
import 'package:vista/data/user_store.dart';

WatchProgress _p(
  String id, {
  Duration at = Duration.zero,
  bool next = false,
  int day = 1,
  String kind = 'ep',
}) => WatchProgress(
  key: '$kind:$id',
  seriesId: kind == 'ep' ? 's' : null,
  position: at,
  duration: next ? Duration.zero : const Duration(minutes: 50),
  updatedAt: DateTime(2026, 1, day),
  title: 'Serie',
  isNext: next,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late UserStore user;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('vista_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );
    user = UserStore();
    addTearDown(() {
      user.dispose();
      dir.deleteSync(recursive: true);
    });
  });

  test('la versione mostrata è quella di pubspec.yaml', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('\nversion: $appVersion+'),
    );
  });

  test('confronto fra versioni', () {
    expect(isNewer('2.10.0', '2.9.1'), isTrue);
    expect(isNewer('3.0', '2.9.1'), isTrue);
    expect(isNewer('2.5.1', '2.5.1'), isFalse);
    expect(isNewer('2.4.9', '2.5.1'), isFalse);
    expect(isNewer('', '2.5.1'), isFalse);
    expect(isNewer('beta', '2.5.1'), isFalse);
  });

  test('nuova versione: a ogni avvio, poi una volta al giorno', () async {
    var requests = 0;
    await http.runWithClient(
      () async {
        expect(await checkForUpdate(user), '99.0.0');
        // Finché non la si è mostrata (es. c'era un video) resta da annunciare.
        expect(await checkForUpdate(user), '99.0.0');
        expect(requests, 1);
        user.setAnnouncedRelease('99.0.0');
        expect(await checkForUpdate(user), isNull);
        expect(await checkForUpdate(user, atStart: true), isNull);
        expect(user.release, '99.0.0');
      },
      () => MockClient((_) async {
        requests++;
        return http.Response('{"tag_name":"v99.0.0"}', 200);
      }),
    );
    expect(requests, 2);
  });

  test('novità: solo le versioni fra quella installata e la nuova', () {
    const log =
        '# Changelog\n\nIntro.\n\n## 99.1.0 (futura)\n- no\n\n'
        '## 99.0.0 (oggi)\n\n### Novità\n- **A**: b\n\n## 98.0.0 (ieri)\n- c\n\n'
        '## $appVersion (installata)\n- no\n\n## 1.0.0 (prima)\n- no\n';
    expect(
      newsUpTo('99.0.0', log),
      '## 99.0.0 (oggi)\n\n### Novità\n- **A**: b\n\n## 98.0.0 (ieri)\n- c',
    );
    expect(newsUpTo('99.0.0', 'altro'), '');
    // Il changelog vero segue questo formato.
    expect(
      File('../CHANGELOG.md').readAsStringSync(),
      contains('\n## $appVersion ('),
    );
  });

  test('avviso di scadenza negli ultimi 7 giorni', () {
    final now = DateTime(2026, 5, 1);
    String? at(Duration d) => expiryNotice(now.add(d), now);
    expect(expiryNotice(null, now), isNull);
    expect(at(const Duration(days: 8)), isNull);
    expect(at(const Duration(days: 5)), 'scade tra 5 giorni');
    expect(at(const Duration(hours: 30)), 'scade tra 1 giorno');
    expect(at(const Duration(hours: 3)), 'scade entro 24 ore');
    expect(at(const Duration(days: -1)), 'è scaduto');
  });

  test('finito un episodio si propone il successivo', () {
    user.saveProgress(_p('1', at: const Duration(minutes: 49)));
    expect(user.continueWatching, isEmpty);
    user.saveProgress(_p('2', next: true, day: 2));
    expect(user.continueWatching.single.key, 'ep:2');

    // Aperto e chiuso subito resta il prossimo; guardato, si riprende.
    user.saveProgress(_p('2', at: const Duration(seconds: 5), day: 3));
    expect(user.continueWatching.single.isNext, isTrue);
    user.saveProgress(_p('2', at: const Duration(minutes: 5), day: 3));
    expect(user.continueWatching.single.isNext, isFalse);
    // Riguardando il primo, il secondo non perde il punto.
    user.saveProgress(_p('2', next: true, day: 4));
    expect(user.progressOf('ep:2')!.position, const Duration(minutes: 5));
  });

  test('le registrazioni ricordano il punto ma non stanno in Home', () {
    user.saveProgress(_p('a.ts', kind: 'rec', at: const Duration(minutes: 5)));
    expect(user.progressOf('rec:a.ts')!.resumable, isTrue);
    expect(user.continueWatching, isEmpty);
  });

  test('versione dell\'ultimo avvio: nessuna, poi vuota dalla 2.8', () async {
    await user.load();
    expect(user.lastVersion, isNull);
    // Come li scriveva la 2.8.0.
    File('${dir.path}/user_data.json').writeAsStringSync(
      '{"v":1,"fav":["ch:rai 1"],"prefs":{"startLast":true,"release":"2.8.0"}}',
    );
    await user.load();
    expect(user.favorites, {'ch:rai 1'});
    expect(user.startOnLastChannel, isTrue);
    expect(user.lastVersion, '');
    user.setLastVersion('3.0.0');
    await user.flush();
    final again = UserStore();
    addTearDown(again.dispose);
    await again.load();
    expect(again.lastVersion, '3.0.0');
  });

  test('lingue e prossimo episodio restano dopo il riavvio', () async {
    user
      ..setAudioLanguage(TrackLanguage.italian)
      ..saveProgress(_p('2', next: true));
    await user.flush();
    final again = UserStore();
    addTearDown(again.dispose);
    await again.load();
    expect(again.audioLanguage, TrackLanguage.italian);
    expect(again.subtitleLanguage, TrackLanguage.any);
    expect(again.continueWatching.single.isNext, isTrue);
  });
}
