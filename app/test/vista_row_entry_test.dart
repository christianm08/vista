import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/theme.dart';
import 'package:vista/widgets/vista_cards.dart';
import 'package:vista/widgets/vista_focus.dart';
import 'package:vista/widgets/vista_row.dart';

Widget _page() => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) {
        final layout = VistaLayout.of(context);
        final w = layout.posterWidth;
        final h = VistaPosterCard.heightFor(context, w, true);
        return Padding(
          padding: EdgeInsets.only(left: layout.contentLeft),
          child: Column(
            children: [
              SizedBox(
                width: 900,
                height: 48,
                child: VistaFocusable(
                  autofocus: true,
                  kind: VistaFocusKind.flat,
                  onTap: () {},
                  child: const SizedBox.expand(),
                ),
              ),
              Expanded(
                child: VistaRowsPage(
                  rows: [
                    for (var r = 0; r < 2; r++)
                      VistaRow(
                        key: ValueKey('row-$r'),
                        title: 'Riga $r',
                        itemCount: 30,
                        itemKey: (i) => ValueKey('r$r-i$i'),
                        itemWidth: w,
                        itemHeight: h,
                        itemBuilder: (context, i) => VistaPosterCard(
                          title: 'Titolo $r/$i',
                          image: '',
                          restWidth: w,
                          onTap: () {},
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  ),
);

String? _focusedKey() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  final slot = ctx?.findAncestorWidgetOfExactType<KeyedSubtree>();
  final key = slot?.key;
  return key is ValueKey<String> ? key.value : null;
}

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, [
  int n = 1,
]) async {
  for (var i = 0; i < n; i++) {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1280, 720);
    view.devicePixelRatio = 1;
  });

  testWidgets('da un elemento largo si entra nella riga dal primo elemento', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusedKey(), 'r0-i0');
  });

  testWidgets('si rientra nella riga dove si era, non dove cade la geometria', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowRight, 5);
    expect(_focusedKey(), 'r0-i5');
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_focusedKey(), isNull);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusedKey(), 'r0-i5');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusedKey(), 'r1-i0');
    await _press(tester, LogicalKeyboardKey.arrowRight, 3);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_focusedKey(), 'r0-i5');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusedKey(), 'r1-i3');
  });
}
