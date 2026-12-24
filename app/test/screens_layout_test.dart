import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/data/source_store.dart';
import 'package:vista/screens/import_screen.dart';
import 'package:vista/screens/recordings_screen.dart';
import 'package:vista/theme.dart';
import 'package:vista/widgets/channel_logo.dart';
import 'package:vista/widgets/epg_guide.dart';
import 'package:vista_resolver/vista_resolver.dart';

const _sizes = {
  'telefono': Size(390, 844),
  'tablet': Size(1024, 768),
  'tv': Size(1280, 720),
};

Future<void> _pump(WidgetTester t, Size size, Widget home) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  Device.isTv = size == _sizes['tv'];
  addTearDown(t.view.reset);
  addTearDown(() => Device.isTv = false);
  await t.pumpWidget(
    MaterialApp(
      theme: buildVistaTheme(compact: size.width < 700),
      home: VistaThemeScope(child: home),
    ),
  );
  await t.pump();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final f in {
      'Bricolage Grotesque': 'BricolageGrotesque',
      'Instrument Sans': 'InstrumentSans',
    }.entries) {
      final bytes = Uint8List.fromList(
        File('assets/fonts/${f.value}.ttf').readAsBytesSync(),
      );
      await (FontLoader(
        f.key,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  testWidgets('un telefono ruotato resta telefono, un tablet no', (t) async {
    late bool compact;
    Future<void> pump(Size size) => _pump(
      t,
      size,
      Builder(
        builder: (context) {
          compact = VistaLayout.of(context).compact;
          return const SizedBox();
        },
      ),
    );
    await pump(const Size(844, 390));
    expect(compact, isTrue);
    await pump(const Size(1024, 768));
    expect(compact, isFalse);
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('importazione senza overflow: $name', (t) async {
      await _pump(t, size, ImportScreen(store: SourceStore()));
      expect(t.takeException(), isNull);
      await t.tap(find.text('Xtream'));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('Accedi'), findsOneWidget);
    });
  }
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('registrazioni senza overflow: $name', (t) async {
      await _pump(t, size, const RecordingsScreen());
      expect(t.takeException(), isNull);
      expect(find.text('Registrazioni'), findsOneWidget);
    });
  }

  testWidgets('guida sulla TV: righe e loghi grandi, testi lunghi compresi', (
    t,
  ) async {
    final now = DateTime(2026, 11, 18, 20, 10);
    final programme = EpgProgramme(
      start: now.subtract(const Duration(minutes: 20)),
      stop: now.add(const Duration(hours: 3)),
      title: 'Un titolo che non finisce ' * 6,
      description: 'Una trama che non finisce ' * 20,
      category: 'Una categoria che non finisce ' * 4,
    );
    final channels = [
      for (var i = 1; i <= 9; i++)
        Channel(
          key: 'c$i',
          number: 990 + i,
          name: 'Un canale che non finisce $i',
          monogram: 'C$i',
          group: 'Prova',
          tvgId: 'c$i',
          streams: [
            for (final q in Quality.values)
              ChannelStream(quality: q, url: '$q', sourceName: 'Fonte'),
          ],
          sourceNames: const [],
        ),
    ];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await _pump(
      t,
      _sizes['tv']!,
      Scaffold(
        body: Column(
          children: [
            LiveHeader(
              selection: (
                channel: channels.first,
                programme: programme,
                cursor: now,
              ),
              now: now,
              preview: const SizedBox.expand(),
              trailing: const Text('mer 18 nov · 20:10'),
            ),
            Expanded(
              child: EpgGrid(
                channels: channels,
                guide: EpgGuide([
                  EpgData(
                    programmes: {
                      for (final c in channels) c.tvgId: [programme],
                    },
                    names: {},
                  ),
                ]),
                now: now,
                focusNode: focus,
                onSelectionChanged: (_) {},
                onPlay: (_) {},
                onEdit: (_) {},
              ),
            ),
          ],
        ),
      ),
    );
    expect(t.takeException(), isNull);
    final logos = find.byType(ChannelLogo);
    expect(
      t.getSize(logos.first),
      const Size(
        VistaSize.tvChannelLogo * VistaSize.tvLogoRatio,
        VistaSize.tvChannelLogo,
      ),
    );
    expect(
      t.getCenter(logos.at(1)).dy - t.getCenter(logos.first).dy,
      VistaSize.tvChannelRow,
    );
  });
}
