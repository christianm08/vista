import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vista/app_scope.dart';
import 'package:vista/data/epg_store.dart';
import 'package:vista/data/parental_store.dart';
import 'package:vista/data/source_store.dart';
import 'package:vista/data/tmdb_store.dart';
import 'package:vista/data/user_store.dart';
import 'package:vista/player/live_channel_list.dart';
import 'package:vista/player/tv_player.dart';
import 'package:vista/screens/player_screen.dart';
import 'package:vista/theme.dart';
import 'package:vista_resolver/vista_resolver.dart';

final _catalog = buildM3uCatalog(
  parseM3u('''
#EXTM3U
#EXTINF:-1 group-title="G",Uno
http://x/live/1.ts
#EXTINF:-1 group-title="G",Due
http://x/live/2.ts
'''),
);

String? _focus() => FocusManager.instance.primaryFocus?.debugLabel;

bool _listOpen(WidgetTester t) =>
    t.widget<LiveChannelList>(find.byType(LiveChannelList)).open;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final opened = <Map<Object?, Object?>>[];

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    Device.isTv = true;
    opened.clear();
    messenger.setMockMethodCallHandler(TvPlayer.channel, (call) async {
      if (call.method == 'open') opened.add(call.arguments as Map);
      return null;
    });
  });
  tearDown(() => Device.isTv = false);

  Future<void> send(WidgetTester t, String event, Map<String, Object> values) =>
      messenger.handlePlatformMessage(
        TvPlayer.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('event', {
            'id': opened.last['id'],
            'turn': opened.last['turn'],
            'event': event,
            ...values,
          }),
        ),
        (_) {},
      );

  Future<void> open(WidgetTester t, {bool plays = true}) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = SourceStore();
    final epg = EpgStore(store);
    addTearDown(epg.dispose);
    await t.pumpWidget(
      AppScope(
        store: store,
        epg: epg,
        user: UserStore(),
        tmdb: TmdbStore(),
        parental: ParentalStore(),
        child: MaterialApp(
          theme: buildVistaTheme(),
          home: VistaThemeScope(
            child: PlayerScreen(
              channels: _catalog.live.channels,
              initialIndex: 0,
            ),
          ),
        ),
      ),
    );
    await t.pump();
    if (plays) await send(t, 'size', {'width': 1920, 'height': 1080});
    await t.pump();
  }

  /// Chiude il player e lascia finire i timer (salvataggio, avvisi).
  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  testWidgets('OK porta ai comandi, mai all\'elenco dei canali', (t) async {
    await open(t);
    expect(_focus(), 'player');
    for (final hidden in [false, true]) {
      if (hidden) {
        await t.pump(VistaMotion.overlayAutoHide * 3);
        await t.pump();
        expect(_focus(), 'player');
      }
      // Finché resta premuto non preme anche il pulsante che riceve il fuoco.
      await t.sendKeyDownEvent(LogicalKeyboardKey.select);
      await t.pump();
      await t.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await t.pump();
      expect(_focus(), 'player');
      await t.sendKeyUpEvent(LogicalKeyboardKey.select);
      await t.pump();
      await t.pump();
      expect(_focus(), 'primo pulsante della barra');
      expect(_listOpen(t), isFalse);
    }
    expect(opened, hasLength(1));
    await close(t);
  });

  testWidgets('sinistra apre l\'elenco, con o senza comandi', (t) async {
    await open(t);
    for (final hidden in [false, true]) {
      if (hidden) await t.pump(VistaMotion.overlayAutoHide * 3);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump();
      expect(_listOpen(t), isTrue);
      await t.pump(VistaMotion.sharedElement);
      await t.pump();
      expect(_focus(), 'canale corrente nell\'elenco');
      await t.binding.handlePopRoute();
      await t.pump();
      expect(_listOpen(t), isFalse);
      await t.pump(VistaMotion.sharedElement);
    }
    // Fra i pulsanti la freccia sinistra resta dei pulsanti.
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pump();
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
    expect(_focus(), 'primo pulsante della barra');
    expect(_listOpen(t), isFalse);
    await close(t);
  });

  testWidgets('senza tasti i comandi spariscono da soli', (t) async {
    await open(t);
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pump();
    await t.pump();
    // Ogni tasto fa ripartire il conto.
    await t.pump(VistaMotion.overlayAutoHide * 1.5);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump(VistaMotion.overlayAutoHide * 1.5);
    expect(_focus(), isNot('player'));
    await t.pump(VistaMotion.overlayAutoHide * 1.5);
    await t.pump();
    expect(_focus(), 'player');
    await close(t);
  });

  testWidgets('canale fermo: OK preme Riprova', (t) async {
    await open(t, plays: false);
    for (var i = 0; i < 3; i++) {
      await send(t, 'error', {'kind': 'network', 'code': 'X'});
      await t.pump();
      await t.pump(const Duration(seconds: 5));
      await t.pump();
    }
    expect(find.text('Riprova'), findsOneWidget);
    expect(_focus(), 'riprova');
    final before = opened.length;
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pump();
    await t.pump();
    expect(_listOpen(t), isFalse);
    expect(opened, hasLength(before + 1));
    await close(t);
  });
}
