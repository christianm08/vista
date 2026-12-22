import 'dart:io';

import 'package:flutter/material.dart';

import '../data/recordings.dart';
import '../data/service_launcher.dart';
import '../data/updater.dart';
import '../data/updates.dart';
import '../screens/shell.dart' show showToast;
import '../theme.dart';
import 'vista_controls.dart';

/// Scarica e installa la nuova versione di Vista. [beforeExit] salva i dati
/// prima che su Windows l'app si chiuda.
class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.beforeExit});
  final Future<void> Function() beforeExit;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

enum _Step { looking, ready, downloading, installing, downloaded, failed }

class _UpdateDialogState extends State<UpdateDialog> {
  _Step _step = _Step.looking;
  UpdateFile? _update;
  File? _file;
  int _percent = 0;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _find();
  }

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
      child: AlertDialog(
        title: Text(
          update == null
              ? 'Aggiorna Vista'
              : 'Aggiorna a Vista ${update.version}',
        ),
        content: SizedBox(
          width: VistaSize.dialog,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: switch (_step) {
              _Step.looking || _Step.installing => const [
                Center(child: CircularProgressIndicator()),
              ],
              _Step.ready => [
                Text(
                  Platform.isWindows
                      ? 'Vista scarica la nuova versione, si chiude e si riapre '
                            'aggiornata.'
                      : 'Vista scarica la nuova versione e Android ti chiede di '
                            'confermare. La prima volta può chiederti di '
                            'consentire a Vista di installare app.',
                ),
                const SizedBox(height: VistaSpace.s8),
                Text(
                  'Liste, preferiti e PIN restano. Da scaricare: '
                  '${(update!.size / (1024 * 1024)).round()} MB.',
                  style: secondary,
                ),
              ],
              _Step.downloading => [
                LinearProgressIndicator(value: _percent / 100),
                const SizedBox(height: VistaSpace.s8),
                Text('Scaricato il $_percent%', style: secondary),
              ],
              _Step.downloaded => [
                const Text(
                  'Conferma l\'installazione nella finestra di Android. Se si è '
                  'chiusa, premi Installa.',
                ),
              ],
              _Step.failed => [Text(_error)],
            },
          ),
        ),
        actions: switch (_step) {
          _Step.installing => const [],
          _Step.failed => [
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
              label: _step == _Step.downloaded ? 'Chiudi' : 'Annulla',
              onPressed: () => Navigator.pop(context),
            ),
            if (_step == _Step.ready) go('Aggiorna', _download),
            if (_step == _Step.downloaded) go('Installa', _install),
          ],
        },
      ),
    );
  }
}
