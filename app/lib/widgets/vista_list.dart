import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'vista_focus.dart';

class VistaListHeader extends StatelessWidget {
  const VistaListHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      VistaSpace.s16,
      VistaSpace.s32,
      VistaSpace.s16,
      VistaSpace.s8,
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: VistaColors.textSecondary),
    ),
  );
}

/// Gruppo di voci (l'elenco a segmenti di Material 3 Expressive): 2 px fra una
/// e l'altra, angoli grandi solo agli estremi. Un gruppo dentro un altro ne
/// continua la forma: serve a chi costruisce più voci in un solo figlio.
class VistaListGroup extends StatelessWidget {
  const VistaListGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final outer = VistaListSegment.maybeOf(context);
    final last = children.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final t?) VistaListHeader(t),
        for (final (i, child) in children.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : VistaSize.groupGap),
            child: VistaListSegment(
              first: i == 0 && (outer?.first ?? true),
              last: i == last && (outer?.last ?? true),
              child: child,
            ),
          ),
      ],
    );
  }
}

/// Il posto di una voce nel suo gruppo; da solo per gli elenchi a richiesta.
class VistaListSegment extends InheritedWidget {
  const VistaListSegment({
    super.key,
    required this.first,
    required this.last,
    required super.child,
  });

  final bool first;
  final bool last;

  static VistaListSegment? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VistaListSegment>();

  /// Angoli della voce: [outer] agli estremi del gruppo (e fuori da un
  /// gruppo), quasi vivi all'interno.
  static BorderRadius cornersOf(
    BuildContext context, {
    double outer = VistaRadius.card,
  }) {
    final s = maybeOf(context);
    return corners(
      first: s?.first ?? true,
      last: s?.last ?? true,
      outer: outer,
    );
  }

  /// Gli stessi angoli, per chi costruisce la voce sul posto.
  static BorderRadius corners({
    required bool first,
    required bool last,
    double outer = VistaRadius.card,
  }) {
    Radius r(bool edge) => Radius.circular(edge ? outer : VistaRadius.inner);
    return BorderRadius.vertical(top: r(first), bottom: r(last));
  }

  @override
  bool updateShouldNotify(VistaListSegment old) =>
      old.first != first || old.last != last;
}

class VistaListTile extends StatelessWidget {
  const VistaListTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.onTap,
    this.autofocus = false,
    this.trailing,
    this.iconColor,
    this.chevron = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool autofocus;
  final Widget? trailing;
  final Color? iconColor;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return VistaCenterOnFocus(
      child: VistaFocusable(
        autofocus: autofocus,
        kind: VistaFocusKind.item,
        corners: VistaListSegment.cornersOf(context),
        activeRadius: VistaRadius.card,
        fill: VistaColors.surface,
        activeFill: VistaColors.surfaceHigh,
        onTap: onTap ?? () {},
        child: Padding(
          padding: const EdgeInsets.all(VistaSpace.s16),
          child: Row(
            children: [
              Icon(icon, color: iconColor ?? VistaColors.textSecondary),
              const SizedBox(width: VistaSpace.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall,
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: VistaSpace.s4),
                      Text(
                        subtitle,
                        style: t.bodySmall?.copyWith(
                          color: VistaColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: VistaSpace.s16),
                trailing!,
              ] else if (onTap != null && chevron)
                const Icon(
                  VistaIcons.chevronRight,
                  color: VistaColors.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
