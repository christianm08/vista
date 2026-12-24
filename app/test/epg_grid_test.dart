import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/theme.dart';
import 'package:vista/widgets/epg_guide.dart';
import 'package:vista/widgets/vista_focus.dart';
import 'package:vista_resolver/vista_resolver.dart';

final _channels = [
  for (var i = 1; i <= 50; i++)
    Channel(
      key: 'canale $i',
      number: i,
      name: 'Canale $i',
      monogram: 'C$i',
      group: 'Prova',
      tvgId: 'c$i',
      streams: const [],
      sourceNames: const [],
    ),
];

/// Un pulsante sopra la guida (al posto dei filtri) e la guida sotto.
Widget _page(
  FocusNode grid,
  FocusNode above, {
  EpgGuide? guide,
  DateTime? now,
}) => MaterialApp(
  theme: buildVistaTheme(),
  home: Scaffold(
    body: Column(
      children: [
        TextButton(focusNode: above, onPressed: () {}, child: const Text('Su')),
        Expanded(
          child: EpgGrid(
            channels: _channels,
            guide: guide ?? EpgGuide.empty,
            now: now ?? DateTime(2026, 11, 18, 20, 10),
            focusNode: grid,
            onSelectionChanged: (_) {},
            onPlay: (_) {},
            onEdit: (_) {},
          ),
        ),
      ],
    ),
  ),
);

/// Una riga con l'archivio e una senza; programmi di un'ora dalle 17 alle 22.
Widget _archive(FocusNode grid, List<String> log) {
  final day = DateTime(2026, 11, 18);
  EpgProgramme at(int h) => EpgProgramme(
    start: day.add(Duration(hours: h)),
    stop: day.add(Duration(hours: h + 1)),
    title: 'Ore $h',
  );
  final programmes = [for (var h = 17; h < 22; h++) at(h)];
  Channel channel(int n, Catchup? catchup) => Channel(
    key: 'canale $n',
    number: n,
    name: 'Canale $n',
    monogram: 'C$n',
    group: 'Prova',
    tvgId: 'c$n',
    streams: [
      ChannelStream(
        quality: Quality.hd,
        url: 'http://s/$n',
        sourceName: '',
        catchup: catchup,
      ),
    ],
    sourceNames: const [],
  );
  return MaterialApp(
    theme: buildVistaTheme(),
    home: Scaffold(
      body: EpgGrid(
        channels: [channel(1, const Catchup('x', 1)), channel(2, null)],
        guide: EpgGuide([
          EpgData(programmes: {'c1': programmes, 'c2': programmes}, names: {}),
        ]),
        now: DateTime(2026, 11, 18, 20, 10),
        focusNode: grid,
        onSelectionChanged: (s) => log.add('su ${s.programme?.title}'),
        onPlay: (c) => log.add('diretta ${c.number}'),
        onReplay: (c, p) => log.add('archivio ${c.number} ${p.title}'),
        onEdit: (_) {},
      ),
    ),
  );
}

Future<void> _hold(WidgetTester tester, LogicalKeyboardKey key, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.sendKeyEvent(key);
    await tester.pump(const Duration(milliseconds: 33));
  }
}

void main() {
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1280, 720);
    view.devicePixelRatio = 1;
  });

  testWidgets('guida: giù tenuto 5 s, una sola cella a fuoco e anello intero', (
    tester,
  ) async {
    final grid = FocusNode();
    final above = FocusNode();
    addTearDown(grid.dispose);
    addTearDown(above.dispose);
    await tester.pumpWidget(_page(grid, above));
    grid.requestFocus();
    await tester.pumpAndSettle();

    await _hold(tester, LogicalKeyboardKey.arrowDown, 150);
    await tester.pumpAndSettle();

    final effects = tester
        .stateList<VistaFocusEffectState>(find.byType(VistaFocusEffect))
        .toList();
    final active = effects.where((e) => e.widget.active).toList();
    expect(active, hasLength(1));
    for (final e in effects.where((e) => !e.widget.active)) {
      expect(e.ringOpacity, 0.0, reason: 'anello spento');
      expect(e.scale, 1.0);
    }

    // L'anello della cella a fuoco (l'ultima riga) sta dentro la lista.
    final box = active.single.context.findRenderObject()! as RenderBox;
    final ring = (box.localToGlobal(Offset.zero) & box.size).inflate(
      VistaFocus.ringGapTight + VistaFocus.ringWidth,
    );
    final list = tester.getRect(find.byType(ListView));
    expect(list.contains(ring.topLeft), isTrue, reason: '$ring in $list');
    expect(list.contains(ring.bottomRight), isTrue, reason: '$ring in $list');
  });

  testWidgets('guida: si rifanno solo le righe che cambiano', (tester) async {
    final grid = FocusNode();
    final above = FocusNode();
    addTearDown(grid.dispose);
    addTearDown(above.dispose);
    DateTime at(int minute) => DateTime(2026, 11, 18, 20, minute);
    final programmes = [
      EpgProgramme(start: at(0), stop: at(40), title: 'Prima'),
      EpgProgramme(start: at(40), stop: at(120), title: 'Dopo'),
    ];
    final guide = EpgGuide([
      EpgData(
        programmes: {for (var i = 1; i <= 50; i++) 'c$i': programmes},
        names: {},
      ),
    ]);
    Widget page(int minute) =>
        _page(grid, above, guide: guide, now: at(minute));
    await tester.pumpWidget(page(35));
    grid.requestFocus();
    await tester.pumpAndSettle();

    Widget name(int n) => tester.widget(find.text('Canale $n'));
    double y(int n) => tester.getCenter(find.text('Canale $n')).dy;
    double ringY() {
      final e = find.byWidgetPredicate(
        (w) => w is VistaFocusEffect && w.active,
      );
      return tester.getCenter(e).dy;
    }

    // Giù: l'anello passa di riga e le altre restano quelle di prima.
    expect(ringY(), y(1));
    final (first, fourth) = (name(1), name(4));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(ringY(), y(2));
    expect(identical(name(4), fourth), isTrue, reason: 'riga riusata');
    expect(identical(name(1), first), isFalse, reason: 'riga lasciata');

    // Fuoco sui filtri: la riga scelta resta segnata.
    final marks = find.descendant(
      of: find.byType(ListView),
      matching: find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == VistaColors.accent,
      ),
    );
    expect(marks, findsNothing);
    above.requestFocus();
    await tester.pumpAndSettle();
    expect(tester.getCenter(marks).dy, y(2));

    // Di "Prima" si vedono 10 minuti: niente testo a pezzi.
    expect(find.text('Prima'), findsNothing);
    expect(find.bySemanticsLabel('Prima'), findsWidgets);

    // Passa il tempo nella stessa mezz'ora: cambia la cella in onda.
    Color? fill(String title) => tester
        .widget<VistaFocusEffect>(
          find.ancestor(
            of: find.text(title).at(3),
            matching: find.byType(VistaFocusEffect),
          ),
        )
        .fill;
    expect(fill('Dopo'), VistaColors.surfaceHigh);
    await tester.pumpWidget(page(45));
    await tester.pumpAndSettle();
    expect(fill('Dopo'), VistaColors.surfaceSelected);
  });

  testWidgets('guida: sinistra va nel passato solo con l\'archivio', (
    tester,
  ) async {
    final grid = FocusNode();
    addTearDown(grid.dispose);
    final log = <String>[];
    await tester.pumpWidget(_archive(grid, log));
    grid.requestFocus();
    await tester.pumpAndSettle();
    Future<String> press(LogicalKeyboardKey k) async {
      log.clear();
      await tester.sendKeyEvent(k);
      await tester.pumpAndSettle();
      return log.join();
    }

    const left = LogicalKeyboardKey.arrowLeft;
    const right = LogicalKeyboardKey.arrowRight;
    const ok = LogicalKeyboardKey.enter;
    expect(await press(ok), 'diretta 1');
    expect(await press(left), 'su Ore 19');
    expect(await press(left), 'su Ore 18');
    expect(await press(ok), 'archivio 1 Ore 18');
    // Prima del primo programma non c'è niente.
    expect(await press(left), 'su Ore 17');
    expect(await press(left), '');
    // Di nuovo a destra si torna a quello in onda, che è la diretta.
    await press(right);
    await press(right);
    expect(await press(right), 'su Ore 20');
    expect(await press(ok), 'diretta 1');
    expect(await press(right), 'su Ore 21');
    expect(await press(left), 'su Ore 20');

    // Il canale senza archivio riporta ad adesso e non va indietro.
    await press(left);
    expect(await press(LogicalKeyboardKey.arrowDown), 'su Ore 20');
    expect(await press(left), '');
    expect(await press(ok), 'diretta 2');
  });

  testWidgets('guida: tocco su un programma passato', (tester) async {
    final grid = FocusNode();
    addTearDown(grid.dispose);
    final log = <String>[];
    await tester.pumpWidget(_archive(grid, log));
    grid.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    log.clear();
    await tester.tap(find.text('Ore 19').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ore 19').first);
    await tester.pumpAndSettle();
    expect(log, ['su Ore 19', 'archivio 1 Ore 19']);
    // Sul canale senza archivio il passato non si apre.
    log.clear();
    await tester.tap(find.text('Ore 19').last);
    await tester.pumpAndSettle();
    expect(log, ['su Ore 20']);
  });

  testWidgets('guida: su dalla prima riga si esce verso i filtri', (
    tester,
  ) async {
    final grid = FocusNode();
    final above = FocusNode();
    addTearDown(grid.dispose);
    addTearDown(above.dispose);
    await tester.pumpWidget(_page(grid, above));
    grid.requestFocus();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(grid.hasFocus, isTrue, reason: 'dalla seconda riga si resta');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(above.hasFocus, isTrue);
  });
}
