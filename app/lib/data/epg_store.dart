import 'dart:async';
import 'dart:convert';
import 'dart:io';
// import 'dart:isolate';
// import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:vista_resolver/vista_resolver.dart';

import 'guide_builder.dart';
import 'source_store.dart';

/// Guida TV (EPG) della fonte corrente.
///
/// Fonti in ordine di priorità: il link scelto dall'utente, se c'è, poi la
/// guida di Vista ([defaultEpgUri], XMLTV di epg.lat) e, come riserva,
/// quella della lista (`x-tvg-url` per le M3U, `xmltv.php` per Xtream). I
/// file restano in cache e si riscaricano dopo [_maxAge]; in memoria si
/// tengono solo i programmi delle prossime ore, più i giorni passati dei
/// canali che permettono di rivederli.
class EpgStore {
  EpgStore(this.sources) {
    sources.library.addListener(_onLibrary);
    _onLibrary();
  }

  static const _maxAge = Duration(hours: 6);

  /// Giorni passati da tenere al massimo: in memoria, per ogni canale con
  /// l'archivio.
  static const _maxPastDays = 7;

  /// Link personale e spostamento degli orari. Nel portachiavi perché il
  /// link può contenere nome utente e password.
  static const _settingsKey = 'vista.epg';
  static const _snapshotFile = 'epg_guide.bin';

  final SourceStore sources;
  final guide = ValueNotifier<EpgGuide>(EpgGuide.empty);

  /// Stato da mostrare (guida vecchia, non disponibile…), vuoto se tutto ok.
  final status = ValueNotifier<String>('');

  /// Guida XMLTV scelta dall'utente (ha la precedenza sulle altre).
  final customUri = ValueNotifier<Uri?>(null);

  /// Correzione degli orari di tutte le guide.
  final shift = ValueNotifier<Duration>(Duration.zero);

  final _secure = const FlutterSecureStorage();
  Future<void>? _settings;
  int _generation = 0;

  String? _loadedUris;
  DateTime? _publishedAt;
  int _loading = 0;

  void dispose() => sources.library.removeListener(_onLibrary);

  Future<void> _ensureSettings() => _settings ??= _readSettings();

  Future<void> _readSettings() async {
    try {
      final raw = await _secure.read(key: _settingsKey);
      if (raw == null) return;
      final j = jsonDecode(raw);
      if (j is! Map) return;
      customUri.value = parseGuideUri(j['url'] as String? ?? '');
      shift.value = Duration(minutes: j['shift'] as int? ?? 0);
    } catch (_) {
      // Impostazioni illeggibili: si usano quelle predefinite.
    }
  }

  Future<void> _writeSettings() => _secure.write(
    key: _settingsKey,
    value: jsonEncode({
      'url': customUri.value?.toString() ?? '',
      'shift': shift.value.inMinutes,
    }),
  );

  /// Un link http(s) valido, altrimenti `null`.
  static Uri? parseGuideUri(String text) {
    final u = Uri.tryParse(text.trim());
    if (u == null || u.host.isEmpty) return null;
    return u.isScheme('http') || u.isScheme('https') ? u : null;
  }

  /// Imposta (o toglie, con `null`) il link personale e ricarica la guida.
  Future<void> setCustomUri(Uri? uri) async {
    await _ensureSettings();
    customUri.value = uri;
    await _writeSettings();
    final lib = sources.library.value;
    if (lib != null) await _load(lib, ++_generation);
  }

  /// Sposta gli orari di tutte le guide; non serve riscaricarle.
  Future<void> setShift(Duration d) async {
    await _ensureSettings();
    shift.value = d;
    await _writeSettings();
    final lib = sources.library.value;
    if (lib != null) await _load(lib, ++_generation);
  }

  /// URL delle guide, in ordine di priorità: il link personale, epg.lat,
  /// poi quelle di ogni fonte (Xtream `xmltv.php`, M3U `x-tvg-url`).
  List<Uri> urisFor(Library lib) {
    final seen = <String>{};
    return [
      for (final u in [
        ?customUri.value,
        defaultEpgUri,
        for (final s in lib.sources)
          if (s case XtreamSource(:final credentials))
            Uri.parse('${credentials.server}/xmltv.php').replace(
              queryParameters: {
                'username': credentials.username,
                'password': credentials.password,
              },
            ),
        for (final u in lib.catalog.live.report.epgUrl.split(','))
          if (Uri.tryParse(u.trim()) case final uri?
              when uri.isScheme('http') || uri.isScheme('https'))
            uri,
      ])
        if (seen.add(u.toString())) u,
    ];
  }

  void _onLibrary() {
    final lib = sources.library.value;
    if (lib != null &&
        lib.catalog.live.channels.isNotEmpty &&
        _loadedUris != null &&
        !guide.value.isEmpty &&
        _loadedUris == urisFor(lib).join('|') &&
        guide.value.covers(lib.catalog.live.channels)) {
      return;
    }
    final gen = ++_generation;
    if (lib == null || lib.catalog.live.channels.isEmpty) {
      guide.value = EpgGuide.empty;
      return;
    }
    unawaited(_load(lib, gen));
  }

  /// Aggiorna subito le guide, anche se la cache è recente.
  Future<void> refresh() async {
    final lib = sources.library.value;
    if (lib != null) await _load(lib, ++_generation, force: true);
  }

  /// Per chi tiene l'app aperta a lungo: riscarica le guide vecchie e sposta
  /// in avanti la finestra dei programmi. Se è tutto recente non fa niente.
  Future<void> refreshIfStale() async {
    final lib = sources.library.value;
    if (lib == null || lib.catalog.live.channels.isEmpty || _loading > 0) {
      return;
    }
    await _load(lib, ++_generation, onlyIfStale: true);
  }

  Future<void> _load(
    Library lib,
    int gen, {
    bool force = false,
    bool onlyIfStale = false,
  }) async {
    _loading++;
    try {
      await _loadNow(lib, gen, force: force, onlyIfStale: onlyIfStale);
    } finally {
      _loading--;
    }
  }

  Future<void> _loadNow(
    Library lib,
    int gen, {
    required bool force,
    required bool onlyIfStale,
  }) async {
    await _ensureSettings();
    if (gen != _generation) return;
    final uris = urisFor(lib);
    // final dir = await getApplicationSupportDirectory();
    // final files = [
    //   for (var i = 0; i < uris.length; i++)
    //     File('${dir.path}${Platform.pathSeparator}epg_$i.xml'),
    // ];
    final files = await _filesFor(uris);
    unawaited(_removeOld(uris.length));

    // 1. Subito quello che c'è in cache (rileggerlo costa: se la guida è già
    // a schermo solo quando la finestra dei programmi è invecchiata).
    final at = _publishedAt;
    if (!onlyIfStale || at == null || DateTime.now().difference(at) > _maxAge) {
      await _publish(lib, gen, uris, files);
    }
    if (gen == _generation) _loadedUris = uris.join('|');

    // 2. Poi riscarica i file vecchi o di un'altra fonte.
    var changed = false;
    for (var i = 0; i < uris.length; i++) {
      if (gen != _generation) return;
      if (!force && await _fresh(files[i], uris[i])) continue;
      changed |= await _download(uris[i], files[i]);
    }
    if (changed) await _publish(lib, gen, uris, files);
  }

  Future<void> _publish(
    Library lib,
    int gen,
    List<Uri> uris,
    List<File> files,
  ) async {
    // final now = DateTime.now().toUtc();
    // final from = now.subtract(const Duration(hours: 3));
    // final to = now.add(const Duration(hours: 30));
    // final archiveFrom = {
    //   for (final c in lib.catalog.live.channels)
    //     if (c.archiveDays > 0)
    //       for (final k in EpgGuide.keysOf(c))
    //         k: now.subtract(
    //           Duration(days: math.min(c.archiveDays, _maxPastDays)),
    //         ),
    // };
    // final shift = this.shift.value;
    // final custom = customUri.value != null;
    // final data = <EpgData>[];
    // final indexes = <Map<String, List<String>>>[];
    // for (var i = 0; i < files.length; i++) {
    //   final f = files[i];
    //   if (!await f.exists() || !await _sameSource(f, uris[i])) {
    //     data.add(EpgData.empty);
    //     indexes.add(const {});
    //     continue;
    //   }
    //   final path = f.path;
    //
    //   try {
    //     final (d, index) = await Isolate.run(() async {
    //       final parsed = await parseXmltv(
    //         File(path).openRead(),
    //         from: from,
    //         to: to,
    //         archiveFrom: archiveFrom,
    //         shift: shift,
    //       );
    //       return (parsed, EpgGuide.indexFor(parsed));
    //     });
    //     data.add(d);
    //     indexes.add(index);
    //   } catch (_) {
    //     data.add(EpgData.empty);
    //     indexes.add(const {});
    //   }
    // }
    final custom = customUri.value != null;
    final request = await _request(lib, uris, files);
    if (gen != _generation) return;
    final (built, at) = await buildGuide(request);
    if (gen != _generation) return;
    // _publishedAt = DateTime.now();
    // guide.value = EpgGuide(data, indexes: indexes);
    // status.value = _describe(data, custom: custom);
    _publishedAt = at.toLocal();
    guide.value = built;
    status.value = _describe(built.sources, custom: custom);
  }

  Future<GuideRequest> _request(
    Library lib,
    List<Uri> uris,
    List<File> files,
  ) async {
    final dir = await getApplicationSupportDirectory();
    return GuideRequest(
      files: [
        for (var i = 0; i < files.length; i++)
          (path: files[i].path, stamp: await _stamp(files[i], uris[i])),
      ],
      queries: [for (final c in lib.catalog.live.channels) EpgQuery.of(c)],
      shift: shift.value,
      now: DateTime.now().toUtc(),
      maxPastDays: _maxPastDays,
      maxAge: _maxAge,
      snapshot: '${dir.path}${Platform.pathSeparator}$_snapshotFile',
    );
  }

  Future<List<GuideChannel>> channels() async {
    final lib = sources.library.value;
    if (lib == null) return const [];
    final uris = urisFor(lib);
    return guideChannels(await _request(lib, uris, await _filesFor(uris)));
  }

  Future<List<File>> _filesFor(List<Uri> uris) async {
    final dir = await getApplicationSupportDirectory();
    return [
      for (var i = 0; i < uris.length; i++)
        File('${dir.path}${Platform.pathSeparator}epg_$i.xml'),
    ];
  }

  Future<void> _removeOld(int used) async {
    try {
      final dir = await getApplicationSupportDirectory();
      await for (final e in dir.list()) {
        final m = RegExp(r'^epg_(\d+)\.xml')
            .firstMatch(e.uri.pathSegments.last);
        if (m != null && int.parse(m.group(1)!) >= used) await e.delete();
        if (e.path.contains('$_snapshotFile.') &&
            DateTime.now().difference((await e.stat()).modified).inHours > 1) {
          await e.delete();
        }
      }
    } on FileSystemException {
      return;
    }
  }

  String _describe(List<EpgData> data, {required bool custom}) {
    // bool has(int i) => i < data.length && data[i].programmes.isNotEmpty;
    // if (!data.any((d) => d.programmes.isNotEmpty)) {
    bool has(int i) => i < data.length && !data[i].isEmpty;
    if (data.every((d) => d.isEmpty)) {
      return 'Guida TV non disponibile al momento.';
    }
    if (custom && !has(0)) {
      return 'Il tuo link della guida non ha dati: uso le altre guide.';
    }
    if (!custom && !has(0)) {
      return 'Guida epg.lat non disponibile: uso quella della lista.';
    }
    return '';
  }

  // --- cache ------------------------------------------------------------------

  /// Il file .meta ricorda quando e da quale URL (solo un'impronta, non l'URL:
  /// con Xtream contiene la password) è stato scaricato.
  File _meta(File f) => File('${f.path}.meta');

  static String _fingerprint(Uri u) => u.toString().hashCode.toRadixString(16);

  Future<bool> _sameSource(File f, Uri u) async {
    try {
      final m =
          jsonDecode(await _meta(f).readAsString()) as Map<String, dynamic>;
      return m['source'] == _fingerprint(u);
    } catch (_) {
      return false;
    }
  }

  Future<String?> _stamp(File f, Uri u) async {
    try {
      if (!await f.exists() || !await _sameSource(f, u)) return null;
      return await _meta(f).readAsString();
    } on FileSystemException {
      return null;
    }
  }

  Future<bool> _fresh(File f, Uri u) async {
    if (!await f.exists() || !await _sameSource(f, u)) return false;
    try {
      final m =
          jsonDecode(await _meta(f).readAsString()) as Map<String, dynamic>;
      final at = DateTime.tryParse(m['at'] as String? ?? '');
      return at != null && DateTime.now().difference(at) < _maxAge;
    } catch (_) {
      return false;
    }
  }

  /// Scarica a flusso su un file temporaneo e lo sostituisce solo se è
  /// andato a buon fine. Gli errori restano silenziosi (e senza URL).
  Future<bool> _download(Uri u, File target) async {
    final tmp = File('${target.path}.part');
    final client = http.Client();
    try {
      final req = http.Request('GET', u)..headers['User-Agent'] = 'Vista/0.1';
      final res = await client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return false;
      final sink = tmp.openWrite();
      await res.stream.timeout(const Duration(seconds: 60)).pipe(sink);
      if (await tmp.length() < 64) return false;
      // await tmp.rename(target.path);
      await packGuide(tmp.path, target.path);
      await _meta(target).writeAsString(
        jsonEncode({
          'source': _fingerprint(u),
          'at': DateTime.now().toIso8601String(),
        }),
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close();
      if (await tmp.exists()) await tmp.delete();
    }
  }
}
