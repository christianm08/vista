import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/theme.dart';

void main() {
  testWidgets('transizione di pagina: dopo andata e ritorni rapidi è pulita', (
    tester,
  ) async {
    final enter = AnimationController(
      vsync: tester,
      duration: VistaMotion.page,
    );
    final exit = AnimationController(vsync: tester, duration: VistaMotion.page);
    addTearDown(enter.dispose);
    addTearDown(exit.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: VistaPageTransition(
          animation: enter,
          secondaryAnimation: exit,
          child: const SizedBox(key: ValueKey('page'), width: 10, height: 10),
        ),
      ),
    );
    enter.forward();
    await tester.pump(const Duration(milliseconds: 100));
    enter.reverse();
    await tester.pump(const Duration(milliseconds: 40));
    enter.forward();
    exit.forward();
    await tester.pump(const Duration(milliseconds: 60));
    exit.reverse();
    await tester.pumpAndSettle();

    final box = find.byKey(const ValueKey('page'));
    expect(
      tester.getTopLeft(box).dy,
      tester.getTopLeft(box).dy.roundToDouble(),
    );
    final opacity = tester.widget<Opacity>(
      find.ancestor(of: box, matching: find.byType(Opacity)).first,
    );
    expect(opacity.opacity, 1.0);
    final shift = tester.widget<Transform>(
      find.ancestor(of: box, matching: find.byType(Transform)).first,
    );
    expect(shift.transform.getTranslation().y, 0.0);
  });

  testWidgets('animazioni ridotte: nessuno scorrimento', (tester) async {
    final enter = AnimationController(
      vsync: tester,
      duration: VistaMotion.page,
    );
    final exit = AnimationController(vsync: tester, duration: VistaMotion.page);
    addTearDown(enter.dispose);
    addTearDown(exit.dispose);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: VistaPageTransition(
            animation: enter,
            secondaryAnimation: exit,
            child: const SizedBox(key: ValueKey('page')),
          ),
        ),
      ),
    );
    enter.forward();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('page')),
        matching: find.byType(Transform),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
  });
}
