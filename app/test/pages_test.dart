import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vista/player/live_channel_list.dart';
import 'package:vista/screens/channel_admin_common.dart';
import 'package:vista/screens/search_screen.dart';
import 'package:vista/theme.dart';
import 'package:vista/widgets/vista_controls.dart';
import 'package:vista/widgets/vista_focus.dart';
import 'package:vista_resolver/vista_resolver.dart';

Channel _channel(int n, String name) => Channel(
  number: n,
  name: name,
  key: name.toLowerCase(),
  monogram: 'C',
  group: 'G',
  tvgId: '',
  streams: const [],
  sourceNames: const [],
);

Widget _app(Widget child) => MaterialApp(
  theme: buildVistaTheme(),
  home: VistaThemeScope(child: Scaffold(body: child)),
);

void main() {
  testWidgets('elenco canali aperto: col telecomando non se ne esce', (
    t,
  ) async {
    final current = FocusNode();
    final behind = FocusNode();
    addTearDown(current.dispose);
    addTearDown(behind.dispose);
    var picked = -1;
    var pressed = false;
    await t.pumpWidget(
      _app(
        Stack(
          children: [
            // Come i pulsanti della barra del programma.
            Align(
              alignment: Alignment.bottomRight,
              child: VistaButton.tonal(
                focusNode: behind,
                label: 'Dietro',
                onPressed: () => pressed = true,
              ),
            ),
            LiveChannelList(
              open: true,
              channels: [for (var i = 1; i <= 4; i++) _channel(i, 'Canale $i')],
              currentIndex: 1,
              guide: null,
              now: DateTime(2026, 12, 23),
              isFavorite: (_) => false,
              scroll: ScrollController(),
              currentFocus: current,
              onPick: (i) => picked = i,
              onToggleFavorite: (_) {},
              onClose: () {},
            ),
          ],
        ),
      ),
    );
    current.requestFocus();
    await t.pumpAndSettle();
    for (final k in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.enter,
    ]) {
      await t.sendKeyEvent(k);
      await t.pumpAndSettle();
    }
    expect(behind.hasFocus, isFalse);
    expect(pressed, isFalse);
    expect(picked, 3);
  });

  testWidgets('ricerca nei servizi: errore, riprova, nessun risultato', (
    t,
  ) async {
    var calls = 0;
    await t.pumpWidget(
      _app(
        OnlineResults(
          nothing: const Text('niente'),
          search: () async {
            if (calls++ == 0) throw TmdbException('TMDB non risponde.');
            return const [];
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('TMDB non risponde.'), findsOneWidget);
    await t.tap(find.text('Riprova'));
    await t.pumpAndSettle();
    expect(find.text('niente'), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('gruppo di pulsanti: la scelta è una pillola', (t) async {
    var value = 'a';
    await t.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (_, set) => VistaButtonGroup(
            values: const ['a', 'b', 'c'],
            selected: value,
            label: (v) => 'Voce $v',
            onSelected: (v) => set(() => value = v),
          ),
        ),
      ),
    );
    BorderRadius of(String s) => t
        .widget<VistaFocusEffect>(
          find.ancestor(
            of: find.text(s),
            matching: find.byType(VistaFocusEffect),
          ),
        )
        .shape;
    const pill = Radius.circular(VistaSize.chip / 2);
    const inner = Radius.circular(VistaRadius.chip);
    expect(of('Voce a'), const BorderRadius.all(pill));
    expect(of('Voce b'), const BorderRadius.all(inner));
    expect(
      of('Voce c'),
      const BorderRadius.horizontal(left: inner, right: pill),
    );
    await t.tap(find.text('Voce b'));
    await t.pumpAndSettle();
    expect(value, 'b');
    expect(of('Voce b'), const BorderRadius.all(pill));
    expect(
      of('Voce a'),
      const BorderRadius.horizontal(left: pill, right: inner),
    );
  });

  test('canali: si filtra senza badare ad accenti e maiuscole', () {
    final all = [_channel(1, 'Società TV'), _channel(2, 'Rai 1 HD')];
    List<int> found(String q) => [
      for (final c in filterChannels(all, q)) c.number,
    ];
    expect(found(''), [1, 2]);
    expect(found('SOCIETA'), [1]);
    expect(found('hd rai'), [2]);
    expect(found('la7'), isEmpty);
  });

  test('numeri e spazio coi decimali all\'italiana', () {
    expect(decimal(7.46), '7,5');
    expect(fileSize(840 * 1024), '840 KB');
    expect(fileSize(12 * 1024 * 1024 + 300 * 1024), '12,3 MB');
    expect(fileSize(7 * 1024 * 1024 * 1024 + (1 << 29)), '7,5 GB');
  });

  test('sul video il testo secondario si legge anche sul bianco', () {
    const white = Color(0xFFFFFFFF);
    final panel = Color.alphaBlend(VistaScrims.onVideo, white);
    final (a, b) = (
      VistaColors.textSecondary.computeLuminance(),
      panel.computeLuminance(),
    );
    expect((a + 0.05) / (b + 0.05), greaterThanOrEqualTo(4.5));
  });
}
