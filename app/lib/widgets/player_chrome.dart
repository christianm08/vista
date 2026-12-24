import 'package:material_ui/material_ui.dart';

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
        icon: VistaIcons.arrowBack,
        tooltip: 'Indietro',
        focusNode: focusNode,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ),
  );
}

/// Pannello dei comandi in basso, sopra il video (dirette e film). In
/// orizzontale i margini li mette il contenuto: una fila di pulsanti può così
/// scorrere fino ai bordi.
class PlayerPanel extends StatelessWidget {
  const PlayerPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.all(
        VistaLayout.of(context).compact ? VistaSpace.s16 : VistaSpace.s48,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(VistaRadius.panel),
          child: ColoredBox(
            color: VistaScrims.onVideo,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: VistaSpace.s16),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Il video sta arrivando. Con la barra in basso aperta ([raised]) si sposta
/// nello spazio che resta sopra.
class PlayerLoading extends StatelessWidget {
  const PlayerLoading({super.key, required this.raised});
  final bool raised;

  @override
  Widget build(BuildContext context) => AnimatedAlign(
    alignment: raised ? const Alignment(0, -0.5) : Alignment.center,
    duration: VistaMotion.fade(context, VistaMotion.overlayFade),
    curve: VistaMotion.overlayCurve,
    child: const VistaSpinner(contained: true),
  );
}
