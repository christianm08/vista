import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/app_scope.dart';
import 'package:vista/data/epg_store.dart';
import 'package:vista/data/parental_store.dart';
import 'package:vista/data/source_store.dart';
import 'package:vista/data/tmdb_store.dart';
import 'package:vista/data/user_store.dart';
import 'package:vista/theme.dart';
import 'package:vista_resolver/vista_resolver.dart';

final _catalog = buildM3uCatalog(
  parseM3u('''
#EXTM3U
#EXTINF:-1 group-title="Adulti",Canale Uno
http://x/live/1.ts
#EXTINF:-1 group-title="Adulti",Proibito (2020)
http://x/movie/1.mp4
#EXTINF:-1 group-title="Famiglia",Libero (2021)
http://x/movie/2.mp4
#EXTINF:-1 group-title="Adulti",Vietata S01E01
http://x/series/1.mp4
'''),
);

WatchProgress _progress(String key, {String? seriesId}) => WatchProgress(
  key: key,
  seriesId: seriesId,
  position: const Duration(minutes: 5),
  duration: const Duration(hours: 1),
  updatedAt: DateTime(2026),
  title: '',
);

Future<ParentalStore> _locked() async {
  final p = ParentalStore();
  await p.setPin('1234');
  await p.setCatalogLocked(ParentalStore.movieGroup('Adulti'), true);
  await p.setCatalogLocked(ParentalStore.seriesGroup('Adulti'), true);
  p.lock();
  return p;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('film e serie protetti spariscono finché manca il PIN', () async {
    final secret = _catalog.movies.firstWhere((m) => m.group == 'Adulti');
    final free = _catalog.movies.firstWhere((m) => m.group == 'Famiglia');
    final series = _catalog.series.single;
    final p = await _locked();

    final seen = p.visible(_catalog);
    expect(seen.movies, [free]);
    expect(seen.series, isEmpty);
    expect(seen.live, same(_catalog.live));
    expect(p.visible(_catalog), same(seen), reason: 'non si ricalcola');
    expect(p.hidesProgress(_catalog, _progress('mv:${secret.id}')), isTrue);
    expect(p.hidesProgress(_catalog, _progress('mv:${free.id}')), isFalse);
    expect(
      p.hidesProgress(_catalog, _progress('ep:9', seriesId: series.id)),
      isTrue,
    );

    // I blocchi restano dopo il riavvio; senza PIN niente è nascosto.
    final again = ParentalStore();
    await again.load();
    expect(again.visible(_catalog).movies, [free]);
    await again.setPin('');
    expect(again.visible(_catalog), same(_catalog));
  });

  test('rinominare una categoria protetta non toglie il blocco', () async {
    final p = ParentalStore();
    await p.setPin('1234');
    await p.setGroupLocked('Adulti', true);
    await p.renameGroup('Adulti', 'Altro nome');
    await p.renameGroup('Libera', 'Ancora libera');
    expect(p.lockedGroups, {'Altro nome'});
  });

  test('il backup ha i blocchi ma non il PIN', () async {
    final p = await _locked();
    expect(p.toBackup()['catalog'], hasLength(2));
    expect('${p.toBackup()}', isNot(contains('1234')));
  });

  testWidgets('la scheda protetta chiede il PIN e si chiude al blocco', (
    t,
  ) async {
    final p = await _locked();
    final store = SourceStore();
    final epg = EpgStore(store);
    addTearDown(epg.dispose);
    late BuildContext home;
    await t.pumpWidget(
      AppScope(
        store: store,
        epg: epg,
        user: UserStore(),
        tmdb: TmdbStore(),
        parental: p,
        child: MaterialApp(
          theme: buildVistaTheme(),
          home: Builder(
            builder: (context) {
              home = context;
              return const Text('casa');
            },
          ),
        ),
      ),
    );

    final movie = _catalog.movies.firstWhere((m) => m.group == 'Adulti');
    Nav.openMovie(home, movie);
    await t.pumpAndSettle();
    expect(find.textContaining('protetto dal PIN'), findsOneWidget);
    await t.tap(find.text('Annulla'));
    await t.pumpAndSettle();
    expect(find.text('casa'), findsOneWidget);
    expect(p.isUnlocked, isFalse);

    // Una pagina protetta, con una finestra sopra: al blocco spariscono.
    await p.setPin('1234');
    final nav = Navigator.of(home);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => PinGuard(parental: p, child: const Text('segreto')),
      ),
    );
    await t.pumpAndSettle();
    showDialog<void>(context: home, builder: (_) => const Text('finestra'));
    await t.pumpAndSettle();
    expect(find.text('finestra'), findsOneWidget);
    p.lock();
    await t.pumpAndSettle();
    expect(find.text('segreto'), findsNothing);
    expect(find.text('finestra'), findsNothing);
    expect(find.text('casa'), findsOneWidget);
  });
}
