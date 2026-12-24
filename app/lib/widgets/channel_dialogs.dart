import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../theme.dart';
import 'vista_controls.dart';
import 'list_titles.dart';
import 'tv_text_field.dart';

/// Chiede un testo (nome di una categoria, numero…). `null` se annullato.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String hint,
  String initial = '',
  String action = 'Salva',
  String message = '',
  bool numeric = false,
}) async {
  final ctl = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) {
      void done() => Navigator.pop(ctx, ctl.text.trim());
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: VistaSize.dialog,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.isNotEmpty) ...[
                Text(
                  message,
                  style: Theme.of(ctx).textTheme.bodySmall
                      ?.copyWith(color: VistaColors.textSecondary),
                ),
                const SizedBox(height: VistaSpace.s12),
              ],
              TvTextField(
                controller: ctl,
                hint: hint,
                autofocus: true,
                keyboardType: numeric ? TextInputType.number : null,
                onSubmitted: (_) => done(),
              ),
            ],
          ),
        ),
        actions: [
          VistaButton.tonal(
            label: 'Annulla',
            onPressed: () => Navigator.pop(ctx),
          ),
          VistaButton.primary(label: action, onPressed: done),
        ],
      );
    },
  );
  // Niente ctl.dispose(): la finestra lo usa ancora mentre si chiude.
  return result;
}

/// Chiede un numero di canale (1–9999). `null` se annullato o non valido;
/// `0` se l'utente ha scelto di tornare al numero della lista.
Future<int?> askChannelNumber(
  BuildContext context, {
  required String channelName,
  required int current,
  required bool custom,
}) async {
  final text = await askText(
    context,
    title: 'Numero di $channelName',
    hint: 'Es. 101',
    initial: '$current',
    numeric: true,
    message: custom
        ? 'Lascia vuoto per tornare al numero della lista.'
        : 'I canali si ordinano per numero.',
  );
  if (text == null) return null;
  if (text.isEmpty) return 0;
  final n = int.tryParse(text);
  if (n == null || n < 1 || n > 9999) return null;
  return n;
}

/// Spostare, unire o separare un canale protetto può farlo uscire dal blocco:
/// serve il PIN.
Future<bool> allowMove(BuildContext context, Iterable<Channel> channels) async {
  final parental = AppScope.of(context).parental;
  return !channels.any(parental.isLocked) ||
      await parental.unlock(
        context,
        reason: 'Serve il PIN per spostare un canale protetto.',
      );
}

/// Sceglie una categoria fra [groups] o ne crea una nuova. Con [canReset]
/// c'è anche "Torna alla categoria della lista". Restituisce il nome scelto,
/// `''` per tornare alla categoria della lista, `null` se annullato.
Future<String?> pickGroup(
  BuildContext context, {
  required List<String> groups,
  String current = '',
  bool canReset = false,
  String title = 'Sposta in categoria',
}) async {
  final names = groupLabels(groups);
  final entries = <(String, String, IconData?, bool)>[
    ('Nuova categoria…', '\u0000nuova', VistaIcons.add, false),
    if (canReset)
      ('Torna alla categoria della lista', '', VistaIcons.undo, false),
    for (final g in groups)
      (g.isEmpty ? 'Senza categoria' : names[g]!, g, null, g == current),
  ];
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: [
        SizedBox(
          width: VistaSize.dialogList,
          height: VistaSize.dialogList,
          child: ListView.builder(
            itemCount: entries.length,
            itemBuilder: (_, i) {
              final (label, value, icon, selected) = entries[i];
              return _option(
                ctx,
                icon: icon,
                label: label,
                value: value,
                selected: selected,
              );
            },
          ),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return null;
  if (choice != '\u0000nuova') return choice;
  final name = await askText(
    context,
    title: 'Nuova categoria',
    hint: 'Nome della categoria',
    action: 'Crea',
  );
  return (name == null || name.isEmpty) ? null : name;
}

Widget _option(
  BuildContext ctx, {
  required String label,
  required String value,
  IconData? icon,
  bool selected = false,
}) => VistaChoice(
  autofocus: selected,
  selected: selected,
  onTap: () => Navigator.pop(ctx, value),
  child: Row(
    children: [
      if (icon != null) ...[
        Icon(icon, size: VistaSize.iconSmall),
        const SizedBox(width: VistaSpace.s12),
      ],
      Expanded(
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ],
  ),
);
