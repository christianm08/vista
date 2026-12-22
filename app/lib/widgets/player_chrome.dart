import 'package:flutter/material.dart';

import '../theme.dart';
import 'vista_controls.dart';

class PlayerBackButton extends StatelessWidget {
  const PlayerBackButton({super.key, this.focusNode});
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(VistaSpace.s12),
      child: VistaIconButton(
        icon: Icons.arrow_back_rounded,
        tooltip: 'Indietro',
        focusNode: focusNode,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ),
  );
}

class PlayerMessage extends StatelessWidget {
  const PlayerMessage(this.text, {super.key, required this.onRetry});
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: VistaPanel(
      radius: VistaRadius.panel,
      padding: const EdgeInsets.all(VistaSpace.s24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: VistaSize.playerMessage),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: VistaSpace.s16),
            VistaButton.tonal(
              label: 'Riprova',
              icon: Icons.refresh_rounded,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    ),
  );
}
