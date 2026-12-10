import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/data/source_store.dart';
import 'package:vista/screens/import_screen.dart';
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
}
