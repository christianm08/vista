import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Pannello del player sopra il video (canali a sinistra, opzioni a destra),
/// staccato dai bordi: entra con una molla ed esce svelto. Un tocco fuori lo
/// chiude; il video resta senza velo.
class PlayerSidePanel extends StatelessWidget {
  const PlayerSidePanel({
    super.key,
    required this.open,
    required this.width,
    required this.onClose,
    required this.child,
    this.left = false,
    this.onHidden,
  });

  final bool open;
  final bool left;
  final double width;
  final VoidCallback onClose;

  /// È uscito del tutto dallo schermo.
  final VoidCallback? onHidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final layout = VistaLayout.of(context);
    // Barre di sistema e tacca del telefono, area sicura della TV; mai a
    // filo del bordo.
    final inset = (MediaQuery.paddingOf(context) + layout.safe).clamp(
      EdgeInsets.all(layout.compact ? VistaSpace.s8 : VistaSpace.s16),
      const EdgeInsets.all(double.infinity),
    ) as EdgeInsets;
    final w = layout.narrow ? layout.width - inset.horizontal : width;
    final side = open ? (left ? inset.left : inset.right) : -w;
    return IgnorePointer(
      ignoring: !open,
      child: ExcludeFocus(
        excluding: !open,
        child: ExcludeSemantics(
          excluding: !open,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClose,
                ),
              ),
              AnimatedPositioned(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : open
                    ? VistaMotion.panel
                    : VistaMotion.overlayFade,
                curve: open ? VistaMotion.panelEnter : VistaMotion.exit,
                onEnd: open ? null : onHidden,
                left: left ? side : null,
                right: left ? null : side,
                top: inset.top,
                bottom: inset.bottom,
                width: w,
                child: Material(
                  color: VistaColors.surface,
                  borderRadius: BorderRadius.circular(VistaRadius.panel),
                  clipBehavior: Clip.antiAlias,
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    removeBottom: true,
                    removeLeft: true,
                    removeRight: true,
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
