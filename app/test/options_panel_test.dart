import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/player/options_panel.dart';
import 'package:vista/theme.dart';
import 'package:vista/widgets/vista_controls.dart';

void main() {
  testWidgets('il pannello opzioni tiene le voci mentre esce, poi le toglie', (
    tester,
  ) async {
    final open = ValueNotifier(true);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildVistaTheme(),
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: open,
            builder: (_, isOpen, _) => Stack(
              children: [
                PlayerOptionsPanel(
                  open: isOpen,
                  onClose: () {},
                  sections: isOpen
                      ? [
                          PlayerOptionSection('Qualità', [
                            PlayerOption(label: 'Opzione A', onTap: () {}),
                          ]),
                        ]
                      : const [],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Opzione A'), findsOneWidget);

    open.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('Opzione A', skipOffstage: false), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Opzione A', skipOffstage: false), findsNothing);
  });

  testWidgets('VistaButton nei dialoghi risponde al tocco', (tester) async {
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildVistaTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              answer = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Titolo'),
                  actions: [
                    VistaButton.tonal(
                      label: 'Annulla',
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                    VistaButton.primary(
                      label: 'Conferma',
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                  ],
                ),
              );
            },
            child: const Text('apri'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('apri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });
}
