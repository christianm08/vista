import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/widgets/tv_text_field.dart';

void main() {
  testWidgets('freccia destra a fine testo esce dal campo', (tester) async {
    final controller = TextEditingController(text: 'abc');
    addTearDown(controller.dispose);
    final button = FocusNode();
    addTearDown(button.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 300,
                child: TvTextField(
                  controller: controller,
                  hint: 'cerca',
                  autofocus: true,
                  editOnFocus: true,
                ),
              ),
              TextButton(
                focusNode: button,
                onPressed: () {},
                child: const Text('Seleziona'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.selection = const TextSelection.collapsed(offset: 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(button.hasFocus, isFalse, reason: 'a metà testo muove il cursore');
    controller.selection = const TextSelection.collapsed(offset: 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(button.hasFocus, isTrue);
  });
}
