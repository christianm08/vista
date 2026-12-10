import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vista/tokens.dart';

void main() {
  test('i font dell\'interfaccia sono incorporati', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final family in [VistaType.display, VistaType.text]) {
      expect(pubspec, contains('family: $family'));
    }
    for (final asset in [
      'assets/fonts/BricolageGrotesque.ttf',
      'assets/fonts/InstrumentSans.ttf',
    ]) {
      expect(pubspec, contains(asset));
      expect(File(asset).existsSync(), isTrue, reason: asset);
    }
    expect(
      RegExp(r'^\s*google_fonts:', multiLine: true).hasMatch(pubspec),
      isFalse,
    );
  });
}
