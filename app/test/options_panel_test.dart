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

  testWidgets('una scelta è una voce sola, col valore attuale, e si apre', (
    tester,
  ) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildVistaTheme(),
        home: Scaffold(
          body: Stack(
            children: [
              PlayerOptionsPanel(
                open: true,
                onClose: () {},
                sections: [
                  PlayerOptionSection.choice(icon: VistaIcons.dns, 'Flusso', [
                    for (final f in ['Automatico', '4K', 'HD'])
                      PlayerOption(
                        label: f,
                        selected: f == '4K',
                        onTap: () => picked = f,
                      ),
                  ]),
                  PlayerOptionSection.choice(
                    icon: VistaIcons.subtitles,
                    'Sottotitoli',
                    [PlayerOption(label: 'Disattivati', onTap: () {})],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('4K'), findsOneWidget);
    expect(find.text('HD'), findsNothing);
    expect(
      find.text('Sottotitoli'),
      findsNothing,
      reason: 'niente da scegliere',
    );

    await tester.tap(find.text('Flusso'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HD'));
    await tester.pumpAndSettle();
    expect(picked, 'HD');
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
