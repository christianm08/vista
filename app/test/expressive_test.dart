import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vista/theme.dart';
import 'package:vista/widgets/vista_cards.dart';
import 'package:vista/widgets/vista_focus.dart';
import 'package:vista/widgets/vista_list.dart';
import 'package:vista/widgets/vista_seek_bar.dart';

Widget _app(Widget child, {bool reduce = false}) => MaterialApp(
  theme: buildVistaTheme(),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('elenco a gruppi: angoli grandi solo agli estremi', (t) async {
    Widget tile(String s) =>
        VistaListTile(icon: VistaIcons.add, title: s, onTap: () {});
    await t.pumpWidget(
      _app(
        VistaListGroup(
          children: [
            tile('a'),
            // Più voci in un solo figlio: continuano la forma del gruppo.
            VistaListGroup(children: [tile('b'), tile('c')]),
          ],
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
    const big = Radius.circular(VistaRadius.card);
    const small = Radius.circular(VistaRadius.inner);
    expect(of('a'), const BorderRadius.vertical(top: big, bottom: small));
    expect(of('b'), const BorderRadius.all(small));
    expect(of('c'), const BorderRadius.vertical(top: small, bottom: big));
  });

  testWidgets('elenco: una riga con interruttore è alta come le altre', (
    t,
  ) async {
    Widget tile(String s, Widget? trailing) => VistaListTile(
      icon: VistaIcons.add,
      title: s,
      subtitle: 'sotto',
      trailing: trailing,
      onTap: () {},
    );
    await t.pumpWidget(
      _app(
        VistaListGroup(
          children: [
            tile('a', null),
            tile('b', Switch(value: false, onChanged: (_) {})),
          ],
        ),
      ),
    );
    final heights = t
        .renderObjectList<RenderBox>(find.byType(VistaListTile))
        .map((b) => b.size.height);
    expect(heights.last, heights.first);
  });

  testWidgets('barra del player: tocco e trascinamento saltano', (t) async {
    final seeks = <double>[];
    await t.pumpWidget(
      _app(
        SizedBox(
          width: 400,
          child: VistaSeekBar(progress: 0, playing: false, onSeek: seeks.add),
        ),
      ),
    );
    final box = t.getRect(find.byType(VistaSeekBar));
    expect(box.height, VistaSize.seekTouch);
    await t.tapAt(Offset(box.left + 100, box.center.dy));
    expect(seeks.single, closeTo(0.25, 0.01));
    await t.dragFrom(
      Offset(box.left + 100, box.center.dy),
      const Offset(200, 0),
    );
    expect(seeks.last, closeTo(0.75, 0.01));
  });

  testWidgets('barra del player: ferma in pausa e con animazioni ridotte', (
    t,
  ) async {
    Widget bar(bool playing) =>
        VistaSeekBar(progress: 0.5, playing: playing, onSeek: (_) {});
    await t.pumpWidget(_app(bar(true)));
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isTrue);
    await t.pumpWidget(_app(bar(false)));
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pumpWidget(_app(bar(true), reduce: true));
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('card: il testo grande del sistema non esce dal riquadro', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildVistaTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 112,
                  child: VistaPosterCard(
                    title: 'Titolo',
                    meta: '2008',
                    image: '',
                    restWidth: 112,
                    onTap: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('OK del telecomando: la voce si preme e si rilascia', (t) async {
    await t.pumpWidget(
      _app(
        VistaFocusable(
          autofocus: true,
          onTap: () {},
          child: const SizedBox.square(dimension: 80),
        ),
      ),
    );
    await t.pump();
    bool pressed() =>
        t.widget<VistaFocusEffect>(find.byType(VistaFocusEffect)).pressed;
    Actions.invoke(
      t.element(find.byType(VistaFocusEffect)),
      const ActivateIntent(),
    );
    await t.pump();
    expect(pressed(), isTrue);
    await t.pump(VistaMotion.pressHold);
    await t.pump();
    expect(pressed(), isFalse);
    await t.pumpAndSettle();
  });
}
