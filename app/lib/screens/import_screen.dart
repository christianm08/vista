import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../app_scope.dart';
import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
import '../widgets/vista_list.dart';
import '../widgets/vista_mark.dart';
import '../widgets/vista_page.dart';
import 'shell.dart' show VistaLoading;

enum _Mode {
  m3u('Lista M3U'),
  xtream('Xtream');

  const _Mode(this.label);
  final String label;
}

/// Primo avvio: l'utente porta la propria fonte, una lista M3U (indirizzo o
/// file) oppure un account Xtream. La fonte caricata arriva alla home da
/// [SourceStore.library].
class ImportScreen extends StatefulWidget {
  const ImportScreen({
    super.key,
    required this.store,
    this.initialError,
    this.adding = false,
  });
  final SourceStore store;
  final String? initialError;

  /// Aggiunge un'altra fonte a quelle che ci sono (da Impostazioni): a
  /// lavoro finito la schermata si chiude.
  final bool adding;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _url = TextEditingController();
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _agent = TextEditingController();
  _Mode _mode = _Mode.m3u;
  bool _advanced = false;
  String? _busy; // testo dell'operazione in corso
  late String? _error = widget.initialError;

  @override
  void dispose() {
    for (final c in [_url, _server, _user, _pass, _agent]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(String busy, Future<Library?> Function() job) async {
    setState(() {
      _busy = busy;
      _error = null;
    });
    try {
      await job(); // la nuova fonte arriva da store.library
      if (widget.adding && mounted) {
        Navigator.of(context).pop(true);
        return;
      }
    } on SourceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Errore imprevisto: ${redactError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _fromUrl() {
    final url = _url.text.trim();
    final busy = xtreamFromM3uUrl(url) != null
        ? 'Link Xtream riconosciuto: accedo e scarico canali, film e serie…'
        : 'Scarico la lista…';
    _run(
      busy,
      () => widget.store.importM3uUrl(url, userAgent: _agent.text.trim()),
    );
  }

  void _fromFile() {
    _run('Leggo il file…', () async {
      final files = await AppScope.of(context).parental.hold(
        () => FilePicker.pickFiles(dialogTitle: 'Scegli una lista M3U'),
      );
      if (files.isEmpty) return null;
      final f = files.first;
      return widget.store.importM3uFile(f.name, await f.readAsBytes());
    });
  }

  void _login() {
    _run(
      'Accedo e scarico canali, film e serie…',
      () => widget.store.loginXtream(
        XtreamCredentials(
          server: _server.text,
          username: _user.text,
          password: _pass.text,
        ),
        userAgent: _agent.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final layout = VistaLayout.of(context);
    final busy = _busy != null;
    final secondary = t.bodyMedium?.copyWith(color: VistaColors.textSecondary);
    final form = FocusTraversalGroup(
      policy: VistaTraversalPolicy(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.adding)
            const VistaPageHeader(
              'Aggiungi una fonte',
              subtitle:
                  'I canali presenti in più fonti diventano uno solo: se una '
                  'si blocca, il player usa l\'altra.',
            )
          else ...[
            Row(
              children: [
                const VistaMark(size: VistaSize.railMark),
                const SizedBox(width: VistaSpace.s12),
                Text('Vista', style: t.titleLarge),
              ],
            ),
            const SizedBox(height: VistaSpace.s24),
            Text('Aggiungi la tua fonte', style: t.headlineMedium),
            const SizedBox(height: VistaSpace.s8),
            Text(
              'Vista è un player: non include canali né liste. Usa solo '
              'fonti che hai il diritto di guardare, come i canali in '
              'chiaro.',
              style: secondary,
            ),
          ],
          const SizedBox(height: VistaSpace.s24),
          VistaPanel(
            radius: VistaRadius.panel,
            padding: EdgeInsets.all(
              layout.compact ? VistaSpace.s16 : VistaSpace.s24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VistaButtonGroup(
                  values: _Mode.values,
                  selected: _mode,
                  label: (m) => m.label,
                  expand: true,
                  autofocus: true,
                  onSelected: (m) => setState(() {
                    _mode = m;
                    _error = null;
                  }),
                ),
                const SizedBox(height: VistaSpace.s16),
                ...switch (_mode) {
                  _Mode.m3u => _m3uFields(busy),
                  _Mode.xtream => _xtreamFields(busy),
                },
                const SizedBox(height: VistaSpace.s8),
                VistaListTile(
                  icon: VistaIcons.tune,
                  title: 'Opzioni avanzate',
                  trailing: AnimatedRotation(
                    turns: _advanced ? 0.5 : 0,
                    duration: VistaMotion.focusRingFade,
                    child: const Icon(
                      VistaIcons.expandMore,
                      color: VistaColors.textSecondary,
                    ),
                  ),
                  onTap: () => setState(() => _advanced = !_advanced),
                ),
                if (_advanced) ...[
                  const SizedBox(height: VistaSpace.s8),
                  TvTextField(
                    controller: _agent,
                    enabled: !busy,
                    hint: 'User-agent',
                  ),
                  const SizedBox(height: VistaSpace.s8),
                  Text(
                    'Lascialo vuoto, a meno che il fornitore non ne chieda '
                    'uno preciso.',
                    style: t.bodySmall?.copyWith(
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: VistaSpace.s16),
                if (_error != null) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        VistaIcons.error,
                        size: VistaSize.iconSmall,
                        color: VistaColors.error,
                      ),
                      const SizedBox(width: VistaSpace.s8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: t.bodyMedium?.copyWith(
                            color: VistaColors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: VistaSpace.s16),
                ],
                if (busy)
                  VistaLoading(label: _busy!)
                else if (_mode == _Mode.m3u) ...[
                  VistaButton.primary(
                    label: 'Carica da indirizzo',
                    onPressed: _fromUrl,
                  ),
                  const SizedBox(height: VistaSpace.s8),
                  VistaButton.tonal(
                    label: 'Scegli un file .m3u',
                    icon: VistaIcons.folderOpen,
                    onPressed: _fromFile,
                  ),
                ] else
                  VistaButton.primary(label: 'Accedi', onPressed: _login),
              ],
            ),
          ),
        ],
      ),
    );
    return VistaPage(
      maxWidth: VistaSize.formWidth,
      builder: (context, page) => Align(
        alignment: widget.adding ? Alignment.topCenter : Alignment.center,
        child: SingleChildScrollView(padding: page, child: form),
      ),
    );
  }

  List<Widget> _m3uFields(bool busy) => [
    TvTextField(
      controller: _url,
      enabled: !busy,
      hint: 'https://… indirizzo della lista M3U',
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.go,
      onSubmitted: (_) => _fromUrl(),
    ),
  ];

  List<Widget> _xtreamFields(bool busy) => [
    TvTextField(
      controller: _server,
      enabled: !busy,
      hint: 'Server, es. http://server:8080',
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.next,
    ),
    const SizedBox(height: VistaSpace.s12),
    TvTextField(
      controller: _user,
      enabled: !busy,
      hint: 'Nome utente',
      autofillHints: const [AutofillHints.username],
      textInputAction: TextInputAction.next,
    ),
    const SizedBox(height: VistaSpace.s12),
    TvTextField(
      controller: _pass,
      enabled: !busy,
      hint: 'Password',
      obscure: true,
      autofillHints: const [AutofillHints.password],
      textInputAction: TextInputAction.go,
      onSubmitted: (_) => _login(),
    ),
    const SizedBox(height: VistaSpace.s8),
    Text(
      'Le credenziali restano su questo dispositivo, nel portachiavi del sistema.',
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: VistaColors.textSecondary),
    ),
  ];
}
