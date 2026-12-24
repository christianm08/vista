import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'vista_controls.dart';

/// Pagina aperta sopra le sezioni. [builder] riceve i margini del contenuto
/// (vedi [VistaLayout.page]); scorrendo, niente passa sotto la barra di stato.
class VistaPage extends StatelessWidget {
  const VistaPage({
    super.key,
    this.maxWidth = double.infinity,
    required this.builder,
  });

  final double maxWidth;
  final Widget Function(BuildContext context, EdgeInsets page) builder;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Builder(
        builder: (context) =>
            builder(context, VistaLayout.of(context).page(maxWidth: maxWidth)),
      ),
    ),
  );
}

/// Intestazione delle pagine aperte sopra le sezioni, uguale in tutta l'app:
/// Indietro (non su TV: c'è il tasto del telecomando), titolo e una riga di
/// spiegazione.
class VistaPageHeader extends StatelessWidget {
  const VistaPageHeader(
    this.title, {
    super.key,
    this.subtitle = '',
    this.leading,
    this.onBack,
  });

  final String title;
  final String subtitle;

  /// Fra Indietro e il titolo (es. il logo del canale).
  final Widget? leading;

  /// Se non basta chiudere la pagina.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final layout = VistaLayout.of(context);
    final t = Theme.of(context).textTheme;
    final gap = SizedBox(
      width: layout.compact ? VistaSpace.s12 : VistaSpace.s16,
    );
    return Row(
      children: [
        if (!layout.tv) ...[
          VistaIconButton(
            icon: VistaIcons.arrowBack,
            tooltip: 'Indietro',
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          gap,
        ],
        if (leading != null) ...[leading!, gap],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.headlineSmall,
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: VistaSpace.s4),
                Text(
                  subtitle,
                  style: t.bodyMedium?.copyWith(
                    color: VistaColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
