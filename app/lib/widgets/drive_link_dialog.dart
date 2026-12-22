import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/drive_backup.dart';
import '../data/service_launcher.dart';
import '../theme.dart';
import 'vista_controls.dart';

/// Mostra il codice da inserire su google.com/device e aspetta che l'account
/// sia collegato. Restituisce `true` quando lo è.
class DriveLinkDialog extends StatefulWidget {
  const DriveLinkDialog({super.key, required this.drive});
  final DriveBackup drive;

  @override
  State<DriveLinkDialog> createState() => _DriveLinkDialogState();
}

class _DriveLinkDialogState extends State<DriveLinkDialog> {
  DriveCode? _code;
  String _error = '';
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final attempt = ++_attempt;
    try {
      final code = await widget.drive.requestCode();
      if (!mounted) return;
      setState(() => _code = code);
      final ok = await widget.drive.waitForApproval(
        code,
        () => !mounted || attempt != _attempt,
      );
      if (ok && mounted) Navigator.pop(context, true);
    } on DriveException catch (e) {
      if (mounted) {
        setState(() {
          _code = null;
          _error = e.message;
        });
      }
    }
  }

  void _retry() {
    setState(() => _error = '');
    _start();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final secondary = t.bodyMedium?.copyWith(color: VistaColors.textSecondary);
    final code = _code;
    return AlertDialog(
      title: const Text('Collega Google Drive'),
      content: SizedBox(
        width: VistaSize.dialog,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_error.isNotEmpty)
              Text(_error)
            else if (code == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              Text('Dal telefono o dal PC apri', style: secondary),
              const SizedBox(height: VistaSpace.s4),
              Text(code.url, style: t.titleLarge),
              const SizedBox(height: VistaSpace.s16),
              Text('e inserisci questo codice', style: secondary),
              const SizedBox(height: VistaSpace.s4),
              Text(code.userCode, style: t.displaySmall),
              const SizedBox(height: VistaSpace.s16),
              Text(
                'Vista potrà usare solo i backup che crea lei, non i tuoi altri '
                'file. Questa finestra si chiude da sola.',
                style: secondary,
              ),
            ],
          ],
        ),
      ),
      actions: [
        VistaButton.tonal(
          autofocus: Device.isTv,
          label: 'Annulla',
          onPressed: () => Navigator.pop(context, false),
        ),
        if (_error.isNotEmpty)
          VistaButton.primary(label: 'Riprova', onPressed: _retry)
        else if (code != null && !Device.isTv)
          VistaButton.primary(
            label: 'Copia e apri',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code.userCode));
              await openLink(code.url);
            },
          ),
      ],
    );
  }
}
