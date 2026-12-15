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
    return Padding(
      padding: const EdgeInsets.only(bottom: VistaSpace.s4),
      child: VistaCenterOnFocus(
        child: VistaFocusable(
          autofocus: autofocus,
          kind: VistaFocusKind.flat,
          radius: VistaRadius.card,
          // Riga come card su superficie, come le sezioni raggruppate del
          // template must_haves/settings_page/sectioned_settings_page.
          fill: VistaColors.surface,
          activeFill: VistaColors.surfaceHigh,
          onTap: onTap ?? () {},
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: VistaSpace.s16,
              vertical: VistaSpace.s12,
            ),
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
                    Icons.chevron_right_rounded,
                    color: VistaColors.textSecondary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
