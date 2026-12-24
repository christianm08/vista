import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista/theme.dart';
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

  testWidgets('TV: OK apre la tastiera, anche dopo averla chiusa', (
    tester,
  ) async {
    Device.isTv = true;
    addTearDown(() => Device.isTv = Device.keyboard.value = false);
    final typing = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('vista/keyboard'),
      (call) async => typing.add(call.arguments),
    );
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvTextField(
            controller: controller,
            hint: 'cerca',
            autofocus: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final keyboard = tester.testTextInput;
    expect(keyboard.isVisible, isFalse, reason: 'passando col D-pad no');

    Future<void> ok() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
    }

    await ok();
    expect(keyboard.isVisible, isTrue);
    expect(typing, [true], reason: 'Android deve sapere che si scrive');

    // Le versioni vecchie di Android non dicono che la tastiera si è chiusa.
    keyboard.hide();
    await ok();
    expect(keyboard.isVisible, isTrue);

    Device.keyboard.value = true;
    await tester.pumpAndSettle();
    Device.keyboard.value = false;
    await tester.pumpAndSettle();
    expect(keyboard.isVisible, isFalse);
    expect(typing, [true, false]);

    await ok();
    expect(keyboard.isVisible, isTrue);
    expect(typing, [true, false, true]);
  });
}
