import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vista/data/backup.dart';
import 'package:vista/data/drive_backup.dart';
import 'package:vista/data/user_store.dart';
import 'package:vista/theme.dart';
import 'package:vista/widgets/drive_link_dialog.dart';
import 'package:vista_resolver/vista_resolver.dart';

/// Google finto: collegamento con codice e una cartella di file.
class _Google {
  final files = <String, (String, String)>{}; // id → (nome, contenuto)
  final trash = <String>{};
  final requests = <http.Request>[];
  var approveAfter = 1;
  var revoked = false;

  http.Response _json(Object j, [int status = 200]) =>
      http.Response(jsonEncode(j), status);

  Future<http.Response> call(http.Request r) async {
    requests.add(r);
    final path = r.url.path;
    if (path == '/device/code') {
      return _json({
        'device_code': 'dc',
        'user_code': 'ABCD-EFGH',
        'verification_url': 'https://www.google.com/device',
        'expires_in': 1800,
        'interval': 0,
      });
    }
    if (path == '/token') {
      final grant = r.bodyFields['grant_type'];
      if (grant == 'refresh_token' && revoked) {
        return _json({'error': 'invalid_grant'}, 400);
      }
      if (grant != 'refresh_token' && approveAfter-- > 0) {
        return _json({'error': 'authorization_pending'}, 428);
      }
      return _json({
        'access_token': 'at',
        'expires_in': revoked ? 0 : 3600,
        'refresh_token': 'rt',
      });
    }
    if (r.headers['Authorization'] != 'Bearer at') return _json({}, 401);
    if (r.method == 'POST') {
      final j = jsonDecode(r.body) as Map;
      final id = 'f${files.length + 1}';
      files[id] = (j['name'] as String, '');
      return _json({'id': id});
    }
    if (r.method == 'PATCH') {
      final id = r.url.pathSegments.last;
      if (!files.containsKey(id)) return _json({}, 404);
      files[id] = (files[id]!.$1, r.body);
      return _json({'trashed': trash.contains(id)});
    }
    if (r.url.queryParameters['alt'] == 'media') {
      return http.Response(files[r.url.pathSegments.last]!.$2, 200);
    }
    expect(r.url.queryParameters['q'], 'trashed=false');
    return _json({
      'files': [
        for (final e in files.entries.where((e) => !trash.contains(e.key)))
          {
            'id': e.key,
            'name': e.value.$1,
            'size': '${e.value.$2.length}',
            'modifiedTime': '2026-12-01T10:00:00Z',
          },
      ],
    });
  }
}

/// Nei test dei widget la rete finta va data alle singole richieste.
class _FakeDrive extends DriveBackup {
  _FakeDrive(this.google) : super(clientId: 'id', clientSecret: 'segreto');
  final _Google google;

  Future<T> _run<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(google.call));

  @override
  Future<DriveCode> requestCode() => _run(super.requestCode);

  @override
  Future<bool> waitForApproval(DriveCode code, bool Function() canceled) =>
      _run(() => super.waitForApproval(code, canceled));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  DriveBackup drive() => DriveBackup(clientId: 'id', clientSecret: 'segreto');

  Future<void> run(_Google g, Future<void> Function() body) =>
      http.runWithClient(body, () => MockClient(g.call));

  test('senza chiavi la voce non c\'è', () {
    expect(DriveBackup(clientId: '', clientSecret: '').available, isFalse);
  });

  test('collega, salva una volta al giorno e rilegge', () async {
    final g = _Google();
    await run(g, () async {
      final d = drive();
      final code = await d.requestCode();
      expect(code.userCode, 'ABCD-EFGH');
      expect(await d.waitForApproval(code, () => false), isTrue);

      await d.saveIfDue(() => {'n': 1});
      await d.saveIfDue(() => {'n': 2});
      expect(g.files, hasLength(1));
      final saved = (await d.list()).single;
      expect(g.files[saved.id]!.$1, 'Backup Vista - ${saved.device}.json');
      expect(await d.read(saved), '{"n":1}');

      // Dopo il riavvio resta collegato e aggiorna lo stesso file.
      final again = drive();
      await again.load();
      expect(again.connected, isTrue);
      expect(again.savedAt, isNotNull);
      await again.save({'n': 3});
      expect(g.files.values.single.$2, '{"n":3}');

      // File cancellato da Drive: se ne crea un altro.
      g.files.clear();
      await again.save({'n': 4});
      expect(g.files.values.single.$2, '{"n":4}');

      // Nel cestino verrebbe eliminato: anche qui un altro.
      g.trash.add(g.files.keys.single);
      await again.save({'n': 5});
      expect(await again.read((await again.list()).single), '{"n":5}');
    });
  });

  testWidgets('la finestra mostra il codice e si chiude da sola', (
    tester,
  ) async {
    final g = _Google()..approveAfter = 3;
    bool? linked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildVistaTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => linked = await showDialog<bool>(
              context: context,
              builder: (_) => DriveLinkDialog(drive: _FakeDrive(g)),
            ),
            child: const Text('Apri'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Apri'));
    await tester.pump();
    await tester.pump();
    expect(find.text('ABCD-EFGH'), findsOneWidget);
    expect(find.text('https://www.google.com/device'), findsOneWidget);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.byType(DriveLinkDialog), findsNothing);
    expect(linked, isTrue);
  });

  test('un altro dispositivo non sovrascrive il primo', () async {
    final g = _Google();
    await run(g, () async {
      for (final n in [1, 2]) {
        g.approveAfter = 0;
        final d = drive();
        await d.waitForApproval(await d.requestCode(), () => false);
        await d.save({'n': n});
      }
    });
    expect([for (final f in g.files.values) f.$2], ['{"n":1}', '{"n":2}']);
  });

  test('annullato: non si collega', () async {
    await run(_Google(), () async {
      final d = drive();
      expect(await d.waitForApproval(await d.requestCode(), () => true), false);
      expect(d.connected, isFalse);
    });
  });

  test('permesso tolto da Google: si scollega e lo dice', () async {
    final g = _Google()
      ..approveAfter = 0
      ..revoked = true;
    await run(g, () async {
      final d = drive();
      await d.waitForApproval(await d.requestCode(), () => false);
      await d.saveIfDue(() => {});
      expect(d.connected, isFalse);
      expect(d.error, contains('collega di nuovo'));
      // Il motivo resta anche dopo il riavvio, finché non si scollega.
      final again = drive();
      await again.load();
      expect(again.connected, isFalse);
      expect(again.error, d.error);
      await again.disconnect();
      expect(again.error, isEmpty);
    });
  });

  test('nel backup niente indirizzi né password delle liste', () {
    const url = 'http://srv.example:80/movie/utente/segreta/7.mp4';
    final user = UserStore();
    addTearDown(user.dispose);
    final key = UserKey.movie(
      buildM3uCatalog(parseM3u('#EXTM3U\n#EXTINF:-1,Film\n$url'))
          .movies
          .single
          .id,
    );
    user
      ..toggleFavorite(key)
      ..saveProgress(
        WatchProgress(
          key: key,
          position: const Duration(minutes: 5),
          duration: const Duration(hours: 1),
          updatedAt: DateTime(2026),
          title: 'Film',
          image: 'http://srv.example/utente/segreta/7.jpg',
        ),
      );
    // Nessuna fonte collegata: vale anche per quelle già tolte.
    final out = jsonEncode(Backup.userData(user));
    expect(out, contains(key));
    for (final secret in ['srv.example', 'utente', 'segreta']) {
      expect(out, isNot(contains(secret)));
    }
  });

  test('nel backup restano le locandine di TMDB', () {
    final user = UserStore();
    addTearDown(user.dispose);
    const poster = 'https://image.tmdb.org/t/p/w342/a.jpg';
    user.saveProgress(
      WatchProgress(
        key: 'mv:1',
        position: const Duration(minutes: 5),
        duration: const Duration(hours: 1),
        updatedAt: DateTime(2026),
        title: 'Film',
        image: poster,
      ),
    );
    expect(jsonEncode(Backup.userData(user)), contains(poster));
  });

  test('le chiavi salvate con l\'indirizzo si convertono', () {
    const url = 'http://srv.example/movie/u/p/7.mp4';
    final print = fingerprint(url);
    expect(UserKey.migrated('mv:$url'), 'mv:$print');
    expect(UserKey.migrated('ep:12ab3f~$url'), 'ep:12ab3f~$print');
    for (final k in ['mv:$print', 'mv:77', 'ch:rai 1', 'tm:movie:603']) {
      expect(UserKey.migrated(k), k);
    }
  });
}
