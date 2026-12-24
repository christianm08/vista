import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/data/source_store.dart';
import 'package:vista/screens/import_screen.dart';
import 'package:vista/screens/recordings_screen.dart';
import 'package:vista/theme.dart';

const _sizes = {
  'telefono': Size(390, 844),
  'tablet': Size(1024, 768),
  'tv': Size(1280, 720),
};

Future<void> _pump(WidgetTester t, Size size, Widget home) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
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
}
