import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vista_resolver/vista_resolver.dart';

import '../data/source_store.dart';
import '../theme.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_focus.dart';
import 'shell.dart' show VistaLoading;

enum _Mode { m3u, xtream }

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
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Scegli una lista M3U',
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
    final busy = _busy != null;
    final hint = t.bodySmall?.copyWith(color: VistaColors.textSecondary);
    return Scaffold(
      body: TvSideInset(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(VistaSpace.s24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: VistaSize.formWidth,
                ),
                child: VistaPanel(
                  radius: VistaRadius.panel,
                  padding: const EdgeInsets.all(VistaSpace.s32),
                  child: FocusTraversalGroup(
                    policy: VistaTraversalPolicy(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.adding)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: VistaButton.tonal(
                              label: 'Indietro',
                              icon: Icons.arrow_back_rounded,
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                          ),
                        if (widget.adding)
                          const SizedBox(height: VistaSpace.s16),
                        Text('Vista', style: t.displaySmall),
                        const SizedBox(height: VistaSpace.s8),
                        Text(
                          widget.adding
                              ? 'Aggiungi un\'altra fonte'
                              : 'Aggiungi la tua fonte',
                          style: t.titleLarge,
                        ),
                        const SizedBox(height: VistaSpace.s12),
                        Text(
                          'Vista è un player: non include canali né liste. '
                          'Usa solo fonti che hai il diritto di guardare, '
                          'come i canali in chiaro.',
                          style: t.bodyMedium?.copyWith(
                            color: VistaColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: VistaSpace.s24),
                        Wrap(
                          spacing: VistaSpace.s8,
                          runSpacing: VistaSpace.s8,
                          children: [
                            _modeChip('Lista M3U', _Mode.m3u, autofocus: true),
                            _modeChip('Xtream', _Mode.xtream),
                          ],
                        ),
                        const SizedBox(height: VistaSpace.s16),
                        if (_mode == _Mode.m3u)
                          ..._m3uForm(busy)
                        else
                          ..._xtreamForm(busy),
                        const SizedBox(height: VistaSpace.s16),
                        TvTextField(
                          controller: _agent,
                          enabled: !busy,
                          hint: 'User-agent (facoltativo)',
                        ),
                        const SizedBox(height: VistaSpace.s8),
                        Text(
                          widget.adding
                              ? 'I canali presenti in più fonti diventano uno '
                                    'solo: se una si blocca, il player usa l\'altra.'
                              : 'Lascialo vuoto, a meno che il fornitore non ne '
                                    'chieda uno preciso.',
                          style: hint,
                        ),
                        if (busy) ...[
                          const SizedBox(height: VistaSpace.s24),
                          VistaLoading(label: _busy!),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: VistaSpace.s16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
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
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeChip(String label, _Mode mode, {bool autofocus = false}) =>
      VistaChip(
        label: label,
        autofocus: autofocus,
        selected: _mode == mode,
        onSelected: () => setState(() {
          _mode = mode;
          _error = null;
        }),
      );

  List<Widget> _m3uForm(bool busy) => [
    TvTextField(
      controller: _url,
      enabled: !busy,
      hint: 'https://… indirizzo della lista M3U',
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.go,
      onSubmitted: (_) => _fromUrl(),
    ),
    const SizedBox(height: VistaSpace.s16),
    VistaButton.primary(
      label: 'Carica da indirizzo',
      onPressed: busy ? null : _fromUrl,
    ),
    const SizedBox(height: VistaSpace.s8),
    VistaButton.tonal(
      label: 'Scegli un file .m3u',
      icon: Icons.folder_open_rounded,
      onPressed: busy ? null : _fromFile,
    ),
  ];

  List<Widget> _xtreamForm(bool busy) => [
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
    const SizedBox(height: VistaSpace.s16),
    VistaButton.primary(label: 'Accedi', onPressed: busy ? null : _login),
  ];
}
