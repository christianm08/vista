import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vista/back_gesture.dart';
import 'package:vista/theme.dart';

/// Quello che manda Android durante il gesto Indietro dal bordo sinistro.
Future<void> _send(String method, [double? progress]) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'flutter/backgesture',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(
              method,
              progress == null
                  ? null
                  : {
                      'touchOffset': [5.0 + 200 * progress, 300.0],
                      'progress': progress,
                      'swipeEdge': 0,
                    },
            ),
          ),
          (_) {},
        );

Future<void> _drag(WidgetTester t, double to) async {
  await _send('startBackGesture', 0);
  await _send('updateBackGestureProgress', to / 2);
  await t.pump();
  await _send('updateBackGestureProgress', to);
  await t.pump();
}

double _opacity(WidgetTester t, Finder of) => t
    .widget<Opacity>(
      find.ancestor(of: of, matching: find.byType(Opacity)).first,
    )
    .opacity;

void main() {
  testWidgets('gesto Indietro: la pagina segue il dito e sotto si vede già', (
    t,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: buildVistaTheme(),
        home: const Scaffold(body: Text('Sotto')),
      ),
    );
    final below = find.text('Sotto');
    final above = find.byKey(const ValueKey('sopra'));
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(key: ValueKey('sopra')),
      ),
    );
    await t.pumpAndSettle();
    expect(below, findsNothing);
    final full = t.getRect(above);

    await _drag(t, .5);
    expect(below, findsOneWidget);
    expect(_opacity(t, below), closeTo(1 - VistaMotion.backDim / 2, .001));
    final dragged = t.getRect(above);
    expect(dragged.width, closeTo(full.width * .95, .01));
    expect(dragged.center.dx, greaterThan(full.center.dx));

    // Ripensandoci torna tutto com'era.
    await _send('cancelBackGesture');
    await t.pumpAndSettle();
    expect(t.getRect(above), full);
    expect(below, findsNothing);

    // Lasciando, quella sopra svanisce e quella sotto non lampeggia.
    await _drag(t, .5);
    final dim = _opacity(t, below);
    await _send('commitBackGesture');
    await t.pump();
    expect(_opacity(t, below), closeTo(dim, .001));
    await t.pumpAndSettle();
    expect(above, findsNothing);
    expect(_opacity(t, below), 1);
    expect(t.getTopLeft(below), Offset.zero);
  });

  testWidgets('gesto Indietro: chi non si può chiudere sta fermo', (t) async {
    final nav = GlobalKey<NavigatorState>();
    var asked = 0;
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: buildVistaTheme(),
        home: const Scaffold(),
      ),
    );
    final page = find.byKey(const ValueKey('sopra'));
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (_, _) => asked++,
          child: const Scaffold(key: ValueKey('sopra')),
        ),
      ),
    );
    await t.pumpAndSettle();
    final full = t.getRect(page);
    await _drag(t, .5);
    expect(t.getRect(page), full);
    await _send('commitBackGesture');
    await t.pumpAndSettle();
    expect(page, findsOneWidget);
    expect(asked, 1);
  });

  testWidgets('gesto Indietro da una sezione: la Home non ricomincia', (
    t,
  ) async {
    var section = 'film';
    final built = <String>[];
    await t.pumpWidget(
      MaterialApp(
        theme: buildVistaTheme(compact: true),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, set) => VistaBackSwitcher(
              onBack: section == 'home'
                  ? null
                  : () => set(() => section = 'home'),
              behind: _Section('home', built, key: const ValueKey('home')),
              child: _Section(section, built, key: ValueKey(section)),
            ),
          ),
        ),
      ),
    );
    expect(built, ['film']);
    await _drag(t, .4);
    expect(find.text('home'), findsOneWidget);
    await _send('cancelBackGesture');
    await t.pumpAndSettle();
    expect(find.text('home'), findsNothing);
    expect(section, 'film');

    built.clear();
    await _drag(t, .4);
    await _send('commitBackGesture');
    await t.pumpAndSettle();
    expect(section, 'home');
    expect(find.text('film'), findsNothing);
    expect(_opacity(t, find.text('home')), 1);
    expect(built, ['home']);

    // Dalla Home il gesto è di Android.
    await _drag(t, .4);
    expect(t.getTopLeft(find.text('home')), Offset.zero);
  });
}

class _Section extends StatefulWidget {
  const _Section(this.name, this.built, {super.key});
  final String name;
  final List<String> built;

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  @override
  void initState() {
    super.initState();
    widget.built.add(widget.name);
  }

  @override
  Widget build(BuildContext context) =>
      Align(alignment: Alignment.topLeft, child: Text(widget.name));
}
