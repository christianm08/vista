import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/recordings.dart';
import '../data/service_launcher.dart';
import '../data/updater.dart';
import '../data/updates.dart';
import '../data/user_store.dart';
import '../screens/shell.dart' show showToast;
import '../theme.dart';
import 'vista_controls.dart';

/// Mostra le novità della nuova versione di Vista, la scarica e la installa.
/// [beforeExit] salva i dati prima che su Windows l'app si chiuda. Senza
/// [update] la cerca da sé.
class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.beforeExit, this.update});
  final Future<void> Function() beforeExit;
  final UpdateFile? update;

  static Future<void> show(
    BuildContext context,
    UserStore user, [
    UpdateFile? update,
  ]) => showDialog<void>(
    context: context,
    // Un tocco fuori non deve fermare il download.
    barrierDismissible: false,
    builder: (_) => UpdateDialog(beforeExit: user.flush, update: update),
  );

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

enum _Step { looking, ready, downloading, installing, downloaded, failed }

class _UpdateDialogState extends State<UpdateDialog> {
  late _Step _step = _update == null ? _Step.looking : _Step.ready;
  late UpdateFile? _update = widget.update;
  final _news = ScrollController();
  File? _file;
  int _percent = 0;
  String _error = '';

  @override
  void initState() {
    super.initState();
    if (_update == null) _find();
  }

  @override
  void dispose() {
    _news.dispose();
    super.dispose();
  }

  /// Su e Giù scorrono le novità: i pulsanti sono su una riga sola.
  KeyEventResult _scrollNews(FocusNode _, KeyEvent e) {
    final down = e.logicalKey == LogicalKeyboardKey.arrowDown;
    if (e is KeyUpEvent ||
        !down && e.logicalKey != LogicalKeyboardKey.arrowUp ||
        !_news.hasClients) {
      return KeyEventResult.ignored;
    }
    final p = _news.position;
    final to = (p.pixels + p.viewportDimension / 2 * (down ? 1 : -1)).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    if (to == p.pixels) return KeyEventResult.ignored;
    _news.animateTo(
      to,
      duration: VistaMotion.rowScroll,
      curve: VistaMotion.overlayCurve,
    );
    return KeyEventResult.handled;
  }

  /// I MB del file, o la parte [done] già scaricata.
  int _mb(double done) => (_update!.size * done / (1024 * 1024)).round();

  /// Un errore si mostra nella finestra, con la pagina come alternativa.
  Future<void> _try(_Step step, Future<_Step?> Function() action) async {
    setState(() => _step = step);
    try {
      final next = await action();
      if (mounted && next != null) setState(() => _step = next);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is UpdateException
              ? e.message
              : 'Aggiornamento non riuscito.';
          _step = _Step.failed;
        });
      }
    }
  }

  Future<void> _find() => _try(_Step.looking, () async {
    _update = await Updater.find();
    return _Step.ready;
  });

  Future<void> _download() => _try(_Step.downloading, () async {
    _percent = 0;
    final file = await Updater.download(
      _update!,
      onProgress: (p) {
        final percent = (p * 100).floor();
        if (mounted && percent != _percent) setState(() => _percent = percent);
      },
      canceled: () => !mounted,
    );
    if (file == null || !mounted) return null;
    _file = file;
    await _install();
    return null;
  });

  Future<void> _install() => _try(_Step.installing, () async {
    if (RecordingService.instance.busy) {
      throw const UpdateException(
        'C\'è una registrazione in corso: aggiorna quando è finita.',
      );
    }
    await Updater.install(_file!, beforeExit: widget.beforeExit);
    return _Step.downloaded;
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final secondary = t.bodyMedium?.copyWith(color: VistaColors.textSecondary);
    final update = _update;
    final page = VistaButton.tonal(
      label: 'Apri la pagina',
      onPressed: () async {
        if (!await openLink(releasesPage) && context.mounted) {
          showToast(context, 'Apri $releasesPage dal telefono o dal PC.');
        }
      },
    );
    VistaButton go(String label, VoidCallback onPressed) => VistaButton.primary(
      // Ogni passo prende il fuoco: sulla TV si va avanti con OK.
      key: ValueKey(_step),
      autofocus: true,
      label: label,
      onPressed: onPressed,
    );
    return PopScope(
      // Mentre si sostituiscono i file non si torna indietro.
      canPop: _step != _Step.installing,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _scrollNews,
        child: AlertDialog(
          title: Text(
            update == null
                ? 'Aggiorna Vista'
                : _step == _Step.ready
                ? 'È uscita Vista ${update.version}'
                : 'Aggiorna a Vista ${update.version}',
          ),
          content: SizedBox(
            width: VistaSize.dialog,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: switch (_step) {
                _Step.looking => const [Center(child: VistaSpinner())],
                _Step.installing => [
                  const Center(child: VistaSpinner()),
                  if (Platform.isWindows) ...[
                    const SizedBox(height: VistaSpace.s16),
                    Text(
                      'Vista sta per chiudersi. Si riapre da sola, aggiornata.',
                      style: secondary,
                    ),
                  ],
                ],
                _Step.ready => [
                  if (update!.news.isNotEmpty) ...[
                    Flexible(
                      child: Scrollbar(
                        controller: _news,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _news,
                          padding: const EdgeInsets.only(right: VistaSpace.s16),
                          child: _News(update.news),
                        ),
                      ),
                    ),
                    const SizedBox(height: VistaSpace.s16),
                  ],
                  Text(
                    'Si scaricano ${_mb(1)} MB, '
                    'poi ${Platform.isWindows ? 'Vista si chiude e si riapre '
                              'aggiornata' : 'Android chiede di confermare'}. '
                    'Liste, preferiti e PIN restano.',
                    style: secondary,
                  ),
                ],
                _Step.downloading => [
                  LinearProgressIndicator(value: _percent / 100),
                  const SizedBox(height: VistaSpace.s8),
                  Text(
                    '${_mb(_percent / 100)} di ${_mb(1)} MB',
                    style: secondary,
                  ),
                ],
                _Step.downloaded => [
                  const Text(
                    'Conferma l\'installazione nella finestra di Android. La '
                    'prima volta può chiederti di consentire a Vista di '
                    'installare app. Se si è chiusa, premi Installa.',
                  ),
                ],
                _Step.failed => [Text(_error)],
              },
            ),
          ),
          actions: switch (_step) {
            _Step.installing => const [],
            _Step.failed => [
              VistaButton.tonal(
                label: 'Chiudi',
                onPressed: () => Navigator.pop(context),
              ),
              page,
              go(
                'Riprova',
                _file != null
                    ? _install
                    : _update != null
                    ? _download
                    : _find,
              ),
            ],
            _ => [
              VistaButton.tonal(
                key: ValueKey('annulla $_step'),
                autofocus: _step == _Step.looking || _step == _Step.downloading,
                label: switch (_step) {
                  _Step.ready => 'Più tardi',
                  _Step.downloaded => 'Chiudi',
                  _ => 'Annulla',
                },
                onPressed: () => Navigator.pop(context),
              ),
              if (_step == _Step.ready) go('Aggiorna', _download),
              if (_step == _Step.downloaded) go('Installa', _install),
            ],
          },
        ),
      ),
    );
  }
}

/// Il testo del changelog: titoli, punti elenco e **grassetto**.
class _News extends StatelessWidget {
  const _News(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget rich(String line) => Text.rich(
      TextSpan(
        children: [
          for (final (i, part) in line.replaceAll('`', '').split('**').indexed)
            TextSpan(
              text: part,
              style: i.isOdd
                  ? const TextStyle(fontWeight: VistaType.strong)
                  : null,
            ),
        ],
      ),
      style: t.bodyMedium,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, line) in text.split('\n').indexed)
          if (line.startsWith('## '))
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : VistaSpace.s16),
              child: Text(
                line.substring(3),
                style: t.bodySmall?.copyWith(color: VistaColors.textSecondary),
              ),
            )
          else if (line.startsWith('### '))
            Padding(
              padding: const EdgeInsets.only(
                top: VistaSpace.s12,
                bottom: VistaSpace.s4,
              ),
              child: Text(line.substring(4), style: t.titleMedium),
            )
          else if (line.startsWith('- '))
            Padding(
              padding: const EdgeInsets.only(bottom: VistaSpace.s8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: t.bodyMedium),
                  Expanded(child: rich(line.substring(2))),
                ],
              ),
            )
          else if (line.trim().isNotEmpty)
            rich(line)
          else
            const SizedBox(height: VistaSpace.s4),
      ],
    );
  }
}
