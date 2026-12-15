import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'vista_controls.dart';

class PlayerBackButton extends StatelessWidget {
  const PlayerBackButton({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(VistaSpace.s12),
      child: VistaIconButton(
        icon: Icons.arrow_back_rounded,
        tooltip: 'Indietro',
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ),
  );
}

class PlayerMessage extends StatelessWidget {
  const PlayerMessage(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: VistaPanel(
      radius: VistaRadius.panel,
      padding: const EdgeInsets.all(VistaSpace.s24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: VistaSize.playerMessage),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    ),
  );
}
