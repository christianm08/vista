import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/widgets/vista_focus.dart';

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(800, 600);
    view.devicePixelRatio = 1;
  });

  testWidgets('in una lista senza responsabile il fuoco resta in vista', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusTraversalGroup(
            policy: VistaTraversalPolicy(),
            child: ListView(
              children: [
                for (var i = 0; i < 40; i++)
                  SizedBox(
                    height: 80,
                    child: VistaFocusable(
                      autofocus: i == 0,
                      kind: VistaFocusKind.flat,
                      onTap: () {},
                      child: Text('riga $i'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 25; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    final rect = FocusManager.instance.primaryFocus!.rect;
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(600));
    expect(find.text('riga 25'), findsOneWidget);
  });
}
