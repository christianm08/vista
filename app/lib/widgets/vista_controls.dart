import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'vista_focus.dart';

/// Pulsante: [VistaButton.primary] (accento, l'azione principale della
/// schermata) o [VistaButton.tonal] (azioni secondarie).
///
/// È un [FilledButton] Expressive: a pillola a riposo, più squadrato mentre lo
/// si preme e, con [selected], quando è acceso. Il fuoco (scala 1,04, anello
/// bianco, ombra) lo disegna [VistaStatesFocusEffect] attorno al pulsante.
class VistaButton extends StatefulWidget {
  const VistaButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.autofocus = false,
    this.focusNode,
  }) : primary = true,
       selected = null,
       tint = null,
       onTint = null;

  const VistaButton.tonal({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.autofocus = false,
    this.focusNode,
    this.selected,
    this.tint,
    this.onTint,
  }) : primary = false;

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool primary;

  /// Non nullo: è un interruttore (nella lista, seguito…), acceso o spento.
  final bool? selected;

  /// Fondo e testo presi dall'artwork (dettaglio); altrimenti i neutri.
  final Color? tint;
  final Color? onTint;

  @override
  State<VistaButton> createState() => _VistaButtonState();
}

class _VistaButtonState extends State<VistaButton> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final layout = VistaLayout.of(context);
    final bg = w.primary
        ? VistaColors.accent
        : (w.tint ?? VistaColors.surfaceSelected);
    final fg = w.primary
        ? VistaColors.onAccent
        : (w.onTint ?? VistaColors.text);
    final style = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? VistaColors.surface : bg,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.disabled) ? VistaColors.textSecondary : fg,
      ),
      minimumSize: WidgetStatePropertyAll(
        Size(VistaSize.minTouch, layout.buttonHeight),
      ),
    );
    final child = w.icon == null
        ? FilledButton(
            onPressed: w.onPressed,
            isSelected: w.selected,
            autofocus: w.autofocus,
            focusNode: w.focusNode,
            statesController: _states,
            style: style,
            child: Text(w.label),
          )
        : FilledButton.icon(
            onPressed: w.onPressed,
            isSelected: w.selected,
            autofocus: w.autofocus,
            focusNode: w.focusNode,
            statesController: _states,
            style: style,
            icon: Icon(
              w.icon,
              fill: w.primary || (w.selected ?? false) ? 1 : 0,
            ),
            label: Text(w.label),
          );
    return VistaStatesFocusEffect(states: _states, child: child);
  }
}

/// Pulsante con sola icona: tondo, tonale, 48×48. Con [selected] è un
/// interruttore: acceso diventa un quadrato smussato e l'icona si riempie.
class VistaIconButton extends StatefulWidget {
  const VistaIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.focusNode,
    this.fill = VistaColors.surfaceSelected,
  }) : selected = null,
       playSize = null;

  /// Riproduci/Pausa: l'azione principale del player, grande e d'accento.
  /// Tondo in pausa, squadrato mentre va.
  const VistaIconButton.play({
    super.key,
    required bool playing,
    required this.onPressed,
    required double size,
  }) : icon = playing ? VistaIcons.pause : VistaIcons.playArrow,
       tooltip = playing ? 'Pausa' : 'Riproduci',
       selected = playing,
       focusNode = null,
       fill = VistaColors.accent,
       playSize = size;

  final IconData icon;
  final String tooltip;
  final bool? selected;
  final double? playSize;

  final Color fill;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  @override
  State<VistaIconButton> createState() => _VistaIconButtonState();
}

class _VistaIconButtonState extends State<VistaIconButton> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final play = widget.playSize != null;
    final size = Size.square(widget.playSize ?? VistaSize.minTouch);
    final off = widget.onPressed == null;
    final fg = off
        ? VistaColors.textSecondary
        : play
        ? VistaColors.onAccent
        : VistaColors.text;
    return Tooltip(
      message: widget.tooltip,
      child: VistaStatesFocusEffect(
        states: _states,
        child: FilledButton(
          onPressed: widget.onPressed,
          isSelected: widget.selected,
          focusNode: widget.focusNode,
          statesController: _states,
          style: ButtonStyle(
            backgroundColor: WidgetStatePropertyAll(
              off ? VistaColors.surface : widget.fill,
            ),
            foregroundColor: WidgetStatePropertyAll(fg),
            minimumSize: WidgetStatePropertyAll(size),
            fixedSize: WidgetStatePropertyAll(size),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          child: Icon(
            widget.icon,
            size: play ? VistaSize.iconLarge : null,
            fill: play ? 1 : 0,
          ),
        ),
      ),
    );
  }
}

/// Attesa breve: la forma che cambia di Material 3 Expressive. Con
/// [contained] ha un fondo suo, per stare sopra un video o un'immagine. Con
/// le animazioni ridotte resta il cerchio.
class VistaSpinner extends StatelessWidget {
  const VistaSpinner({
    super.key,
    this.size = VistaSize.spinner,
    this.contained = false,
  });

  final double size;
  final bool contained;

  @override
  Widget build(BuildContext context) {
    final box = BoxConstraints.tight(Size.square(size));
    if (MediaQuery.disableAnimationsOf(context)) {
      return ConstrainedBox(
        constraints: box,
        child: const Padding(
          padding: EdgeInsets.all(VistaSpace.s4),
          child: CircularProgressIndicator(),
        ),
      );
    }
    return contained
        ? LoadingIndicator.contained(
            constraints: box,
            color: VistaColors.accent,
            containerColor: VistaColors.surfaceHigh,
          )
        : LoadingIndicator(constraints: box, color: VistaColors.accent);
  }
}

/// Chip per filtri e scelte (categorie, qualità).
///
/// Non selezionato: superficie piena e angoli smussati; selezionato: a
/// pillola, col colore della scelta e l'icona piena. Col fuoco: anello vicino,
/// senza scala, e (se non è selezionato) superficie un gradino più chiara.
class VistaChip extends StatelessWidget {
  const VistaChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.autofocus = false,
    this.focusNode,
  });

  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final IconData? icon;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final layout = VistaLayout.of(context);
    final t = Theme.of(context).textTheme;
    final fg = selected ? VistaColors.onSelected : VistaColors.text;
    final chip = VistaFocusable(
      onTap: onSelected,
      autofocus: autofocus,
      focusNode: focusNode,
      kind: VistaFocusKind.flat,
      radius: selected ? VistaRadius.full : VistaRadius.chip,
      fill: selected ? VistaColors.selected : VistaColors.surfaceHigh,
      activeFill: selected ? VistaColors.selected : VistaColors.surfaceSelected,
      semanticLabel: label,
      child: SizedBox(
        height: layout.chipHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.s16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: VistaSize.iconSmall,
                  color: fg,
                  fill: selected ? 1 : 0,
                ),
                const SizedBox(width: VistaSpace.s8),
              ],
              Text(
                label,
                style: t.labelLarge?.copyWith(
                  color: fg,
                  fontWeight: selected ? VistaType.strong : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return _TouchHeight(
      onTap: onSelected,
      child: Semantics(selected: selected, child: chip),
    );
  }
}

/// Sul telefono il bersaglio al tocco è alto almeno 48, anche se il
/// componente è più basso.
class _TouchHeight extends StatelessWidget {
  const _TouchHeight({required this.onTap, required this.child});
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => !VistaLayout.of(context).compact
      ? child
      : GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: VistaSize.minTouch),
            child: Center(widthFactor: 1, child: child),
          ),
        );
}

/// Una scelta fra poche voci sempre in vista (il "connected button group" di
/// Material 3 Expressive): 2 px fra una e l'altra, angoli tondi solo agli
/// estremi; la voce scelta è una pillola.
///
/// Con [expand] occupa tutta la larghezza ed è alto come i pulsanti (moduli);
/// senza, è una riga di filtri come i [VistaChip].
class VistaButtonGroup<T> extends StatelessWidget {
  const VistaButtonGroup({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
    this.expand = false,
    this.autofocus = false,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T>? onSelected;
  final bool expand;

  /// Il fuoco all'apertura va alla voce scelta.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final layout = VistaLayout.of(context);
    final t = Theme.of(context).textTheme;
    final height = expand ? layout.buttonHeight : layout.chipHeight;
    Widget segment(int i) {
      final v = values[i];
      final on = v == selected;
      final tap = onSelected == null ? null : () => onSelected!(v);
      Radius r(bool edge) =>
          Radius.circular(edge ? height / 2 : VistaRadius.chip);
      final button = Semantics(
        selected: on,
        inMutuallyExclusiveGroup: true,
        child: VistaFocusable(
          onTap: tap,
          autofocus: autofocus && on,
          kind: VistaFocusKind.item,
          corners: on
              ? BorderRadius.circular(height / 2)
              : BorderRadius.horizontal(
                  left: r(i == 0),
                  right: r(i == values.length - 1),
                ),
          fill: on ? VistaColors.selected : VistaColors.surfaceHigh,
          activeFill: on ? VistaColors.selected : VistaColors.surfaceSelected,
          semanticLabel: label(v),
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: VistaSpace.s16),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label(v),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.labelLarge?.copyWith(
                    color: on ? VistaColors.onSelected : VistaColors.text,
                    fontWeight: on ? VistaType.strong : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return expand ? button : _TouchHeight(onTap: tap, child: button);
    }

    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) const SizedBox(width: VistaSize.groupGap),
          expand ? Expanded(child: segment(i)) : segment(i),
        ],
      ],
    );
  }
}

/// Finestra per scegliere uno fra [values]: la scelta attuale ha la spunta e il
/// fuoco. `null` se si chiude senza scegliere.
Future<T?> showVistaChoice<T extends Object>(
  BuildContext context, {
  required String title,
  required List<T> values,
  required T current,
  required String Function(T) label,
  String Function(T)? detail,
}) => showDialog<T>(
  context: context,
  builder: (ctx) {
    final t = Theme.of(ctx).textTheme;
    return SimpleDialog(
      title: Text(title),
      children: [
        for (final (i, v) in values.indexed)
          VistaChoice(
            autofocus: i == 0 && !values.contains(current),
            selected: v == current,
            onTap: () => Navigator.pop(ctx, v),
            child: detail == null
                ? Text(label(v))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label(v), style: t.titleSmall),
                      Text(
                        detail(v),
                        style: t.bodySmall?.copyWith(
                          color: VistaColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
          ),
      ],
    );
  },
);

/// Voce di una finestra di dialogo o di un menu: a fuoco superficie più
/// chiara e anello, senza scala (le voci Material non mostrano il fuoco: il
/// tema lo spegne). Con [selected] non nullo c'è la colonna della spunta: la
/// scelta attuale ha la spunta, il suo colore e il fuoco all'apertura.
class VistaChoice extends StatelessWidget {
  const VistaChoice({
    super.key,
    required this.child,
    required this.onTap,
    this.selected,
    this.autofocus = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool? selected;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      VistaSpace.s16,
      0,
      VistaSpace.s16,
      VistaSize.groupGap,
    ),
    // Il fuoco non fa scorrere da solo (VistaTraversalPolicy): un elenco
    // lungo porta al centro la voce a fuoco.
    child: VistaScrollManaged(
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (has) {
          if (!has) return;
          Scrollable.ensureVisible(
            context,
            alignment: 0.5,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : VistaMotion.rowScroll,
            curve: VistaMotion.enter,
          );
        },
        child: VistaFocusable(
          autofocus: autofocus || (selected ?? false),
          kind: VistaFocusKind.item,
          radius: VistaRadius.item,
          fill: selected ?? false
              ? VistaColors.selected
              : VistaColors.transparent,
          activeFill: selected ?? false
              ? VistaColors.selected
              : VistaColors.surfaceSelected,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: VistaSize.minTouch),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.s12,
                vertical: VistaSpace.s8,
              ),
              child: Row(
                children: [
                  if (selected case final s?)
                    SizedBox(
                      width: VistaSize.icon + VistaSpace.s12,
                      child: s
                          ? const Icon(
                              VistaIcons.check,
                              color: VistaColors.onSelected,
                            )
                          : const SizedBox.shrink(),
                    ),
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: selected ?? false
                            ? VistaColors.onSelected
                            : null,
                      ),
                      child: child,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
