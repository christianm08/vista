import 'package:material_ui/material_ui.dart';

import '../theme.dart';



/// Etichetta a pillola con l'accento (qualità, voto…).
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.filled = false});
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: VistaSpace.s8,
        vertical: VistaSpace.s4,
      ),
      decoration: BoxDecoration(
        color: filled ? VistaColors.accent : null,
        borderRadius: BorderRadius.circular(VistaRadius.full),
        border: Border.all(color: VistaColors.accent),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: filled ? VistaColors.onAccent : VistaColors.accent,
        ),
      ),
    );
  }
}
