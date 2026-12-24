import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../data/recordings.dart';
import '../data/user_store.dart';
import '../theme.dart';
import '../widgets/vista_controls.dart';
import '../widgets/vista_list.dart';
import '../widgets/vista_page.dart';
import 'shell.dart' show EmptyState, VistaLoading, showToast;

/// Registrazioni: programmate (da annullare), in corso e salvate (da
/// guardare o cancellare).
class RecordingsScreen extends StatefulWidget {
  const RecordingsScreen({super.key});

  @override
  State<RecordingsScreen> createState() => _RecordingsScreenState();
}

class _RecordingsScreenState extends State<RecordingsScreen> {
  final _service = RecordingService.instance;
  late Future<(String, List<File>)> _files = _load();
  late Future<(int, int?)> _space = _loadSpace();

  Future<(String, List<File>)> _load() async =>
      ((await _service.folder()).path, await _service.files());

  /// Spazio usato dalle registrazioni e libero sul disco.
  Future<(int, int?)> _loadSpace() async =>
      (await _service.usedSpace(), await _service.freeSpace());

  void _reload() => setState(() {
    _files = _load();
    _space = _loadSpace();
  });

  Future<void> _pickQuality() async {
    final q = await showVistaChoice(
      context,
      title: 'Qualità delle registrazioni',
      values: RecordQuality.values,
      current: _service.quality,
      label: (q) => q.label,
      detail: (q) =>
          '${q.detail} · ${q.estimate(const Duration(hours: 2))} per 2 ore',
    );
    if (q != null) _service.setQuality(q);
  }

  Future<void> _pickLimit() async {
    final gb = await showVistaChoice(
      context,
      title: 'Spazio massimo per le registrazioni',
      values: const [5, 10, 20, 50, 100, 0],
      current: _service.limitGb,
      label: (v) => v == 0 ? 'Nessun limite (solo il disco)' : '$v GB',
    );
    if (gb != null) _service.setLimit(gb);
  }

  Future<void> _pickWhenFull() async {
    final w = await showVistaChoice(
      context,
      title: 'Quando lo spazio finisce',
      values: WhenFull.values,
      current: _service.whenFull,
      label: (w) => w.label,
      detail: (w) => w == WhenFull.stop
          ? 'Quello registrato finora resta salvato'
          : 'Si fa posto togliendo le registrazioni più vecchie',
    );
    if (w != null) _service.setWhenFull(w);
  }

  String _when(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            VistaButton.tonal(
              autofocus: true,
              label: 'Annulla',
              onPressed: () => Navigator.pop(ctx, false),
            ),
            VistaButton.primary(
              label: action,
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _cancel(ScheduledRecording s) async {
    final running = _service.running.contains(s);
    final what = s.title.isEmpty ? s.channelName : s.title;
    final ok = await _confirm(
      running ? 'Fermare la registrazione?' : 'Non registrare più?',
      running ? '$what\nQuello registrato finora resta salvato.' : what,
      running ? 'Ferma' : 'Non registrare',
    );
    if (ok) await _service.cancel(s);
  }

  Future<void> _delete(File f) async {
    final ok = await _confirm(
      'Eliminare la registrazione?',
      '${RecordingService.label(f)}\n'
          'Il file verrà eliminato e non si potrà recuperare.',
      'Elimina',
    );
    if (!ok) return;
    try {
      await f.delete();
      if (mounted) {
        AppScope.of(context).user
            .clearProgress(UserKey.recording(f.uri.pathSegments.last));
        showToast(context, 'Registrazione cancellata.');
      }
    } on FileSystemException {
      if (mounted) showToast(context, 'File in uso: riprova tra poco.');
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return VistaPage(
      maxWidth: VistaSize.settingsList,
      builder: (context, page) => ListenableBuilder(
        listenable: _service,
        builder: (context, _) => FutureBuilder<(String, List<File>)>(
          future: _files,
          builder: (context, snap) {
            final (folder, files) = snap.data ?? ('', const <File>[]);
            final pending = [..._service.running, ..._service.scheduled];
            return ListView(
              padding: page,
              children: [
                FutureBuilder<(int, int?)>(
                  future: _space,
                  builder: (context, space) {
                    final (used, free) = space.data ?? (0, null);
                    return VistaPageHeader(
                      'Registrazioni',
                      subtitle: [
                        'Usati ${fileSize(used)}'
                            '${_service.limitGb > 0 ? ' su ${_service.limitGb} GB' : ''}',
                        if (free != null) '${fileSize(free)} liberi sul disco',
                      ].join(' · '),
                    );
                  },
                ),
                const SizedBox(height: VistaSpace.s24),
                VistaListGroup(
                  children: [
                    VistaListTile(
                      autofocus: true,
                      icon: VistaIcons.highQuality,
                      title: 'Qualità: ${_service.quality.label}',
                      subtitle:
                          'Due ore occupano '
                          '${_service.quality.estimate(const Duration(hours: 2))}. '
                          'Senza ricodificare: si registra la versione più '
                          'leggera che il fornitore offre.',
                      onTap: _pickQuality,
                    ),
                    VistaListTile(
                      icon: VistaIcons.storage,
                      title: _service.limitGb == 0
                          ? 'Spazio massimo: nessun limite'
                          : 'Spazio massimo: ${_service.limitGb} GB',
                      subtitle:
                          'Sotto 1,5 GB liberi sul disco la registrazione si '
                          'ferma comunque, per non riempire la memoria.',
                      onTap: _pickLimit,
                    ),
                    VistaListTile(
                      icon: VistaIcons.autoDelete,
                      title: 'Al limite: ${_service.whenFull.label}',
                      subtitle: _service.whenFull == WhenFull.stop
                          ? 'Le registrazioni salvate non si toccano.'
                          : 'Le più vecchie si cancellano per fare posto.',
                      onTap: _pickWhenFull,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    VistaSpace.s16,
                    VistaSpace.s12,
                    VistaSpace.s16,
                    0,
                  ),
                  child: Text(
                    'Le registrazioni programmate partono solo con Vista '
                    'aperta e usano una connessione in più verso il '
                    'fornitore.'
                    '${folder.isEmpty ? '' : '\nCartella: $folder'}',
                    style: t.bodySmall?.copyWith(
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ),
                if (pending.isNotEmpty)
                  VistaListGroup(
                    title: 'Programmate',
                    children: [
                      for (final s in pending)
                        VistaListTile(
                          icon: _service.running.contains(s)
                              ? VistaIcons.radioButtonChecked
                              : VistaIcons.schedule,
                          iconColor: _service.running.contains(s)
                              ? VistaColors.error
                              : null,
                          title: s.title.isEmpty ? s.channelName : s.title,
                          subtitle:
                              '${s.channelName} · ${_when(s.start)}–'
                              '${_when(s.end).split(' ').last}'
                              '${_service.running.contains(s) ? ' · in corso' : ''}',
                          onTap: () => _cancel(s),
                        ),
                    ],
                  ),
                const VistaListHeader('Salvate'),
                if (!snap.hasData)
                  const Padding(
                    padding: EdgeInsets.all(VistaSpace.s32),
                    child: VistaLoading(),
                  )
                else if (files.isEmpty)
                  EmptyState(
                    icon: VistaIcons.movie,
                    title: 'Ancora nessuna registrazione',
                    message:
                        'Registra dal menu del player, o dalla guida '
                        '${Device.isTv ? 'col tasto Menu' : 'tenendo premuto'} '
                        'su un programma.',
                  )
                else
                  VistaListGroup(
                    children: [
                      for (final f in files)
                        Row(
                          children: [
                            Expanded(
                              child: VistaListTile(
                                icon: VistaIcons.playArrow,
                                title: RecordingService.label(f),
                                subtitle: fileSize(f.lengthSync()),
                                chevron: false,
                                onTap: () => Nav.playRecording(context, f),
                              ),
                            ),
                            const SizedBox(width: VistaSpace.s8),
                            VistaIconButton(
                              icon: VistaIcons.delete,
                              tooltip: 'Elimina la registrazione',
                              onPressed: () => _delete(f),
                            ),
                          ],
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
