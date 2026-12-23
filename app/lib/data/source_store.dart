import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:vista_resolver/vista_resolver.dart';

import 'library_builder.dart';
import 'recent.dart';
import 'text_cache.dart';

/// Da dove arrivano i contenuti. Vista non include nessuna lista: la fonte
/// la porta sempre l'utente. Se ne possono avere più insieme.
sealed class VistaSource {
  const VistaSource({this.name = '', this.userAgent = '', this.idPrefix = ''});

  /// Nome scelto dall'utente (vuoto = [label]).
  final String name;

  /// User-agent per scaricare la lista e guardarne i canali (vuoto = quello
  /// predefinito). Alcuni fornitori lo richiedono.
  final String userAgent;

  /// Prefisso degli ID di film, serie ed episodi di questa fonte, per non
  /// confonderli con quelli delle altre. Vuoto per la prima fonte (così
  /// preferiti e avanzamento di chi ne aveva una sola restano validi).
  final String idPrefix;

  Map<String, dynamic> toJson();

  /// Testo breve da mostrare, senza credenziali.
  String get label;

  /// Nome da mostrare.
  String get displayName => name.isNotEmpty ? name : label;

  /// Cosa identifica la fonte (indirizzo o server + utente).
  String get _identity;

  /// Server da cui arrivano i flussi (per lo user-agent).
  String get host;

  /// Identificativo stabile, usato per i file della cache: un'impronta
  /// (l'indirizzo, che può avere credenziali, non finisce nel nome).
  String get id => fingerprint(_identity);

  /// La stessa fonte con nome, user-agent o prefisso diversi.
  VistaSource withMeta({String? name, String? userAgent, String? idPrefix});

  bool get canRefresh => true;

  Map<String, dynamic> _meta() => {
    if (name.isNotEmpty) 'name': name,
    if (userAgent.isNotEmpty) 'userAgent': userAgent,
    if (idPrefix.isNotEmpty) 'idPrefix': idPrefix,
  };

  static VistaSource fromJson(Map<String, dynamic> j) {
    final name = j['name'] as String? ?? '';
    final ua = j['userAgent'] as String? ?? '';
    final prefix = j['idPrefix'] as String? ?? '';
    return switch (j['type']) {
      'xtream' => XtreamSource(
        XtreamCredentials.fromJson(j['credentials'] as Map<String, dynamic>),
        liveExtension: j['liveExtension'] as String? ?? 'ts',
        name: name,
        userAgent: ua,
        idPrefix: prefix,
      ),
      _ => M3uSource(
        j['location'] as String? ?? '',
        isFile: j['isFile'] as bool? ?? false,
        name: name,
        userAgent: ua,
        idPrefix: prefix,
      ),
    };
  }
}

/// Lista M3U da indirizzo o da file.
class M3uSource extends VistaSource {
  const M3uSource(
    this.location, {
    this.isFile = false,
    super.name,
    super.userAgent,
    super.idPrefix,
  });

  /// URL (può contenere credenziali) o nome del file.
  final String location;
  final bool isFile;

  @override
  String get label {
    if (isFile) return location;
    final host = Uri.tryParse(location)?.host ?? '';
    return host.isEmpty ? 'Lista M3U' : host;
  }

  @override
  String get _identity => 'm3u|$location';

  @override
  String get host => isFile ? '' : (Uri.tryParse(location)?.host ?? '');

  @override
  bool get canRefresh => !isFile;

  @override
  M3uSource withMeta({String? name, String? userAgent, String? idPrefix}) =>
      M3uSource(
        location,
        isFile: isFile,
        name: name ?? this.name,
        userAgent: userAgent ?? this.userAgent,
        idPrefix: idPrefix ?? this.idPrefix,
      );

  @override
  Map<String, dynamic> toJson() => {
    'type': 'm3u',
    'location': location,
    'isFile': isFile,
    ..._meta(),
  };
}

/// Account Xtream Codes.
class XtreamSource extends VistaSource {
  const XtreamSource(
    this.credentials, {
    this.liveExtension = 'ts',
    super.name,
    super.userAgent,
    super.idPrefix,
  });

  final XtreamCredentials credentials;
  final String liveExtension;

  @override
  String get label => '${credentials.username} · ${credentials.host}';

  @override
  String get _identity =>
      'xtream|${credentials.server}|${credentials.username}';

  @override
  String get host => credentials.host;

  @override
  XtreamSource withMeta({String? name, String? userAgent, String? idPrefix}) =>
      XtreamSource(
        credentials,
        liveExtension: liveExtension,
        name: name ?? this.name,
        userAgent: userAgent ?? this.userAgent,
        idPrefix: idPrefix ?? this.idPrefix,
      );

  @override
  Map<String, dynamic> toJson() => {
    'type': 'xtream',
    'credentials': credentials.toJson(),
    'liveExtension': liveExtension,
    ..._meta(),
  };
}

/// Fonti + catalogo unito, pronto da mostrare.
class Library {
  const Library(this.sources, this.catalog);
  final List<VistaSource> sources;
  final Catalog catalog;

  /// La prima fonte.
  VistaSource get source => sources.first;
}

final _urlPattern = RegExp(r'\b[a-z][a-z0-9+.-]*://\S+', caseSensitive: false);

/// Testo di un errore da mostrare a schermo senza indirizzi: gli URL Xtream
/// contengono nome utente e password.
String redactError(Object e) =>
    e.toString().replaceAll(_urlPattern, '[indirizzo]');

/// Scrive su un file accanto e poi lo scambia: se l'app si chiude a metà
/// resta la versione di prima, mai un file troncato.
Future<void> writeAtomic(File f, String text) async {
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString(text, flush: true);
  await tmp.rename(f.path);
}

class SourceException implements Exception {
  SourceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Salva le fonti e la cache dei contenuti (offline-first).
///
/// La configurazione (URL delle liste, credenziali Xtream) sta nel
/// portachiavi del sistema: Keystore su Android, Gestione credenziali su
/// Windows. Nella cartella privata dell'app restano solo i contenuti in
/// cache, un file per fonte.
///
/// TODO(sync): con l'account, URL e credenziali andranno cifrati sul
/// dispositivo prima dell'invio a Supabase.
class SourceStore {
  static const _sourcesKey = 'vista.sources';
  static const _legacySourceKey = 'vista.source';
  static const _legacyM3u = 'catalog.m3u';
  static const _legacyXtream = 'catalog.xtream.json';
  static const _prefsFile = 'channel_prefs.json';
  static const _defaultUserAgent = 'Vista/0.2';

  final _secure = const FlutterSecureStorage();

  /// Fonti e catalogo correnti: le schermate lo ascoltano e si aggiornano
  /// da sole (nuova lista, aggiornamento, canali rinominati o uniti).
  final library = ValueNotifier<Library?>(null);

  /// Nomi, loghi e unioni scelti dall'utente. Restano anche cambiando fonte.
  ChannelPrefs prefs = const ChannelPrefs();

  List<VistaSource> _sources = const [];

  // /// Catalogo di ogni fonte (per id), risolto con le unioni [_rawMerges] ma
  // /// senza le altre preferenze dell'utente.
  // final _parts = <String, Catalog>{};
  // Map<String, String> _rawMerges = const {};
  // Catalog? _raw;
  static const _snapshotFile = 'library.bin';

  Map<String, String> _rawMerges = const {};
  Catalog? _raw;
  Map<String, Set<String>> _hosts = const {};

  List<VistaSource> get sources => List.unmodifiable(_sources);

  Future<File> _file(String name) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  Future<File> _cacheOf(VistaSource s) =>
      _file(s is XtreamSource ? 'src_${s.id}.xtream.json' : 'src_${s.id}.m3u');

  Future<SourceInput> _inputOf(VistaSource s) async {
    final path = (await _cacheOf(s)).path;
    return switch (s) {
      XtreamSource(:final credentials, :final liveExtension) => SourceInput(
        id: s.id,
        path: path,
        idPrefix: s.idPrefix,
        credentials: credentials,
        liveExtension: liveExtension,
      ),
      M3uSource() => SourceInput(id: s.id, path: path, idPrefix: s.idPrefix),
    };
  }

  // --- caricamento ------------------------------------------------------------

  /// Fonti salvate e catalogo dalla cache, oppure `null` al primo avvio.
  Future<Library?> load() async {
    final pf = await _file(_prefsFile);
    if (await pf.exists()) {
      try {
        prefs = ChannelPrefs.fromJson(
          jsonDecode(await pf.readAsString()) as Map<String, dynamic>,
        );
      } catch (_) {
        prefs = const ChannelPrefs(); // file rovinato
      }
    }
    _sources = await _readSources();
    if (_sources.isEmpty) return null;
    //   final errors = <String>[];
    //   await Future.wait([
    //     for (final s in _sources)
    //       () async {
    //         try {
    //           if (!await _loadCached(s)) await _download(s);
    //         } on SourceException catch (e) {
    //           errors.add('${s.displayName}: ${e.message}');
    //         } catch (_) {
    //           // Una fonte illeggibile non deve bloccare le altre.
    //           errors.add('${s.displayName}: contenuto non leggibile.');
    //         }
    //       }(),
    //   ]);
    //   if (_parts.isEmpty) {
    //     throw SourceException(
    //       errors.isEmpty ? 'Nessun contenuto nelle fonti salvate.' : errors.first,
    //     );
    //   }
    //   return _rebuild();
    // }
    final sources = _sources;
    final used = prefs;
    final build = await _build(sources, used);
    if (build.missing.isEmpty) return _publish(sources, used, build);

    final errors = <String>[];
    await Future.wait([
      for (final s in sources)
        if (build.missing.contains(s.id))
          () async {
            try {
              await _download(s);
            } on SourceException catch (e) {
              errors.add('${s.displayName}: ${e.message}');
            } catch (_) {
              errors.add('${s.displayName}: contenuto non leggibile.');
            }
          }(),
    ]);
    if (errors.length == sources.length) {
      throw SourceException(errors.first);
    }
    return errors.length == build.missing.length
        ? _publish(sources, used, build)
        : _rebuild();
  }

  Future<List<VistaSource>> _readSources() async {
    var raw = await _secure.read(key: _sourcesKey);
    if (raw != null) {
      try {
        return [
          for (final j in jsonDecode(raw) as List)
            VistaSource.fromJson(j as Map<String, dynamic>),
        ];
      } on FormatException {
        return const [];
      }
    }
    // Versioni precedenti: una sola fonte, cache con nome fisso.
    var legacy = await _secure.read(key: _legacySourceKey);
    if (legacy == null &&
        (await (await _file(_legacyM3u)).exists() ||
            await (await _file(_legacyXtream)).exists())) {
      // Visto una volta su Windows: lettura vuota all'avvio, si riprova.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      legacy = await _secure.read(key: _legacySourceKey);
    }
    if (legacy == null) return const [];
    final s = VistaSource.fromJson(jsonDecode(legacy) as Map<String, dynamic>);
    final old = await _file(s is XtreamSource ? _legacyXtream : _legacyM3u);
    if (await old.exists()) await old.rename((await _cacheOf(s)).path);
    _sources = [s];
    await _saveSources();
    await _secure.delete(key: _legacySourceKey);
    return [s];
  }

  Future<void> _saveSources() => _secure.write(
    key: _sourcesKey,
    value: jsonEncode([for (final s in _sources) s.toJson()]),
  );

  // /// Catalogo di una fonte dalla cache; `false` se la cache non c'è o è
  // /// rovinata (allora si riscarica).
  // Future<bool> _loadCached(VistaSource s) async {
  //   final f = await _cacheOf(s);
  //   if (!await f.exists()) return false;
  //   try {
  //     final catalog = await _buildFromFile(s, f.path);
  //     if (catalog.isEmpty) return false;
  //     _parts[s.id] = catalog;
  //     return true;
  //   } catch (_) {
  //     return false;
  //   }
  // }
  //
  // /// Come [_build], ma il file lo legge l'isolate: il testo (decine di MB)
  // /// non passa dal thread dell'interfaccia.
  // Future<Catalog> _buildFromFile(VistaSource s, String path) {
  //   final merges = prefs.merges;
  //   return switch (s) {
  //     M3uSource() => Isolate.run(
  //       () => buildM3uCatalog(
  //         parseM3u(File(path).readAsStringSync()),
  //         merges: merges,
  //       ),
  //     ),
  //     XtreamSource() => _xtreamFromFile(path, s, merges),
  //   };
  // }
  //
  // static Future<Catalog> _xtreamFromFile(
  //   String path,
  //   XtreamSource s,
  //   Map<String, String> merges,
  // ) {
  //   final creds = s.credentials;
  //   final ext = s.liveExtension;
  //   return Isolate.run(
  //     () => buildXtreamCatalog(
  //       XtreamData.fromJson(
  //         jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
  //       ),
  //       creds,
  //       liveExtension: ext,
  //       merges: merges,
  //     ),
  //   );
  // }
  //
  // Future<Catalog> _build(VistaSource s, String cached) => switch (s) {
  //   M3uSource() => _isolateM3u(cached, prefs.merges),
  //   XtreamSource() => isolateXtream(
  //     cached,
  //     s.credentials,
  //     s.liveExtension,
  //     prefs.merges,
  //   ),
  // };

  /// Scarica di nuovo i contenuti di una fonte e li mette in cache.
  Future<void> _download(VistaSource s) async {
    switch (s) {
      case M3uSource(isFile: true):
        throw SourceException(
          'Questa lista viene da un file: per aggiornarla scegli di nuovo il file.',
        );
      case M3uSource(:final location):
        //   await _store(s, await _get(_checkedUri(location), s.userAgent));
        // case XtreamSource(:final credentials):
        //   final data = await _xtream(
        //     XtreamClient(credentials, (u) => _get(u, s.userAgent)).fetchData,
        //   );
        //   await _store(s, await isolateEncode(data));
        await _store(s, [
          _moved(await _getBytes(_checkedUri(location), s.userAgent)),
        ]);
      case XtreamSource(:final credentials):
        await _store(s, await _xtreamData(credentials, s.userAgent));
    }
  }

  /// Controlla il contenuto, lo salva in cache e lo tiene pronto.
  // Future<void> _store(VistaSource s, String content) async {
  //   final catalog = await _build(s, content);
  //   if (catalog.isEmpty) {
  Future<void> _store(
    VistaSource s,
    List<TransferableTypedData> content,
  ) async {
    final input = await _inputOf(s);
    if (!await _xtream(() => storeSource(input, content, prefs.merges))) {
      throw SourceException(
        s is XtreamSource ? 'L\'account non contiene canali, film o serie.' : 'Nessun contenuto trovato: il file non sembra una lista M3U valida.',
      );
    }
    // await writeAtomic(await _cacheOf(s), content);
    // _parts[s.id] = catalog;
  }

  // /// Unisce i cataloghi delle fonti, applica le preferenze e pubblica.
  // Library _rebuild() {
  //   _rawMerges = prefs.merges;
  //   final hosts = {for (final s in _sources) s: _hostsOf(s)};
  //   _privateHosts = {for (final h in hosts.values) ...h};
  //   _agentByHost = {
  //     for (final MapEntry(key: s, value: names) in hosts.entries)
  //       if (s.userAgent.isNotEmpty)
  //         for (final host in names) host: s.userAgent,
  //   };
  //   _raw = mergeCatalogs([
  //     for (final s in _sources)
  //       if (_parts[s.id] case final c?) (s.idPrefix, c),
  //   ]);
  //   return library.value = Library(
  //     List.unmodifiable(_sources),
  //     _withPrefs(_raw!, prefs),
  //   );
  // }
  Future<List<TransferableTypedData>> _xtreamData(
    XtreamCredentials c,
    String userAgent,
  ) {
    final client = XtreamClient(c, (u) => _get(u, userAgent));
    return Future.wait([
      for (final action in XtreamClient.dataActions)
        _getBytes(client.apiUri(action), userAgent).then(_moved),
    ]);
  }

  static TransferableTypedData _moved(Uint8List bytes) =>
      TransferableTypedData.fromList([bytes]);

  Future<LibraryBuild> _build(
    List<VistaSource> sources,
    ChannelPrefs prefs,
  ) async => buildLibrary(
    [for (final s in sources) await _inputOf(s)],
    prefs,
    (await _file(_snapshotFile)).path,
  );

  Future<void> _queue = Future.value();

  Future<Library> _rebuild() {
    final run = _queue.then((_) async {
      final sources = _sources;
      final used = prefs;
      if (sources.isEmpty) return Library(const [], mergeCatalogs(const []));
      return _publish(sources, used, await _build(sources, used));
    });
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Library _publish(
    List<VistaSource> sources,
    ChannelPrefs used,
    LibraryBuild build,
  ) {
    final raw = build.catalog;
    build.vod.attach();
    build.channels.attach();
    final lib = Library(
      List.unmodifiable(sources),
      identical(prefs, used)
          ? Catalog(
              live: ResolveResult(build.channels.channels, raw.live.report),
              movies: raw.movies,
              series: raw.series,
            )
          : _withPrefs(raw, prefs),
    );
    if (!identical(_sources, sources) || sources.isEmpty) return lib;
    _rawMerges = used.merges;
    _hosts = build.hosts;
    final hosts = {for (final s in sources) s: _hostsOf(s)};
    _privateHosts = {for (final h in hosts.values) ...h};
    _agentByHost = {
      for (final MapEntry(key: s, value: names) in hosts.entries)
        if (s.userAgent.isNotEmpty)
          for (final host in names) host: s.userAgent,
    };
    _raw = raw;
    return library.value = lib;
  }

  // --- preferenze dei canali --------------------------------------------------

  Future<void> _prefsQueue = Future.value();

  Future<void> _savePrefs(ChannelPrefs next) {
    final run = _prefsQueue.then(
      (_) async =>
          writeAtomic(await _file(_prefsFile), jsonEncode(next.toJson())),
    );
    _prefsQueue = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Salva le preferenze e aggiorna il catalogo: istantaneo, tranne quando
  /// cambiano le unioni (allora si risolvono di nuovo le liste dalla cache).
  Future<void> updatePrefs(ChannelPrefs next) async {
    prefs = next;
    // await writeAtomic(await _file(_prefsFile), jsonEncode(next.toJson()));
    await _savePrefs(next);
    if (_sources.isEmpty) return;
    final raw = _raw;
    if (raw != null && _sameMerges(_rawMerges, next.merges)) {
      library.value = Library(
        List.unmodifiable(_sources),
        _withPrefs(raw, next),
      );
      return;
    }
    // for (final s in _sources) {
    //   await _loadCached(s);
    // }
    // _rebuild();
    await _rebuild();
  }

  // --- aggiungere, aggiornare, togliere fonti ---------------------------------

  /// Aggiunge (o sostituisce, se è la stessa) una fonte già scaricata.
  // Future<Library> _add(VistaSource s, String content) async {
  Future<Library> _add(
    VistaSource s,
    List<TransferableTypedData> content,
  ) async {
    final existing = _sources.where((x) => x.id == s.id).firstOrNull;
    final source = s.withMeta(
      idPrefix:
          existing?.idPrefix ??
          (_sources.isEmpty ? '' : '${s.id.substring(0, 6)}~'),
      name: existing?.name,
      userAgent: s.userAgent.isNotEmpty ? s.userAgent : existing?.userAgent,
    );
    await _store(source, content);
    _sources = [
      for (final x in _sources) x.id == source.id ? source : x,
      if (existing == null) source,
    ];
    await _saveSources();
    return _rebuild();
  }

  /// Lista M3U letta da un file scelto dall'utente.
  Future<Library> importM3uFile(String name, List<int> bytes) => _add(
    // M3uSource(name, isFile: true),
    // utf8.decode(bytes, allowMalformed: true),
    M3uSource(name, isFile: true),
    [_moved(bytes is Uint8List ? bytes : Uint8List.fromList(bytes))],
  );

  /// Lista M3U da indirizzo. Un link `get.php` di un pannello Xtream passa
  /// dall'API Xtream, che dà anche locandine, trame ed episodi.
  Future<Library> importM3uUrl(String url, {String userAgent = ''}) async {
    final xtream = xtreamFromM3uUrl(url);
    if (xtream != null) return loginXtream(xtream, userAgent: userAgent);
    final uri = _checkedUri(url);
    return _add(
      // M3uSource(uri.toString(), userAgent: userAgent),
      // await _get(uri, userAgent),
      M3uSource(uri.toString(), userAgent: userAgent),
      [_moved(await _getBytes(uri, userAgent))],
    );
  }

  Future<Library> loginXtream(
    XtreamCredentials c, {
    String userAgent = '',
  }) async {
    if (!c.isComplete) {
      throw SourceException('Inserisci server, nome utente e password.');
    }
    _checkedUri(c.server);
    final client = XtreamClient(c, (u) => _get(u, userAgent));
    final account = await _xtream(client.login);
    // final data = await _xtream(client.fetchData);
    final data = await _xtreamData(c, userAgent);
    return _add(
      XtreamSource(
        c,
        liveExtension: account.liveExtension,
        userAgent: userAgent,
      ),
      // jsonEncode(data.toJson()),
      data,
    );
  }

  final _accounts = <String, Future<XtreamAccount?>>{};

  /// Scadenza e connessioni di un account Xtream, chieste una volta per
  /// sessione. `null` per le liste M3U o se il server non risponde ([retry]
  /// lo richiede se prima non aveva risposto).
  Future<XtreamAccount?> account(VistaSource s, {bool retry = false}) async {
    if (s is! XtreamSource) return null;
    Future<XtreamAccount?> ask() async {
      try {
        return await XtreamClient(
          s.credentials,
          (u) => _get(u, s.userAgent),
        ).account();
      } catch (_) {
        return null;
      }
    }

    final known = await (_accounts[s.id] ??= ask());
    return known != null || !retry ? known : await (_accounts[s.id] = ask());
  }

  /// Scarto da UTC dell'orologio del server di un flusso all'istante [at],
  /// per gli indirizzi dell'archivio. Se il server non lo dice (o è una lista
  /// M3U) vale quello del dispositivo.
  Future<Duration> utcOffsetFor(String url, DateTime at) async {
    final local = at.toLocal().timeZoneOffset;
    final source = _sources
        .whereType<XtreamSource>()
        .where((s) => url.startsWith('${s.credentials.server}/'))
        .firstOrNull;
    if (source == null) return local;
    final server = (await account(source, retry: true))?.utcOffset;
    // Stesso fuso del dispositivo: così tiene conto del cambio dell'ora.
    return server == null || server == DateTime.now().timeZoneOffset
        ? local
        : server;
  }

  /// Scarica di nuovo i contenuti di una fonte.
  Future<Library> refresh(VistaSource source) async {
    _accounts.remove(source.id);
    await _download(source);
    _seriesInfo.clear();
    _movieInfo.clear();
    await _details.clear();
    return _rebuild();
  }

  /// Aggiorna tutte le fonti che si possono aggiornare; restituisce gli
  /// errori (una fonte che non risponde non blocca le altre).
  Future<List<String>> refreshAll({Duration? olderThan}) async {
    final errors = <String>[];
    var changed = false;
    for (final s in _sources) {
      if (!s.canRefresh) continue;
      if (olderThan != null) {
        final f = await _cacheOf(s);
        if (await f.exists() &&
            DateTime.now().difference(await f.lastModified()) < olderThan) {
          continue;
        }
      }
      try {
        await _download(s);
        changed = true;
      } on SourceException catch (e) {
        errors.add('${s.displayName}: ${e.message}');
      }
    }
    if (changed) {
      // _seriesInfo.clear();
      // _movieInfo.clear();
      // _rebuild();
      _seriesInfo.clear();
      _movieInfo.clear();
      await _details.clear();
      await _rebuild();
    }
    return errors;
  }

  /// Cambia nome o user-agent di una fonte.
  Future<void> updateSource(
    VistaSource s, {
    String? name,
    String? userAgent,
  }) async {
    _sources = [
      for (final x in _sources)
        //     x.id == s.id ? x.withMeta(name: name, userAgent: userAgent) : x,
        // ];
        // await _saveSources();
        // _rebuild();
        x.id == s.id ? x.withMeta(name: name, userAgent: userAgent) : x,
    ];
    await _saveSources();
    await _rebuild();
  }

  /// Toglie una fonte; se era l'ultima si torna alla schermata iniziale.
  Future<void> remove(VistaSource s) async {
    if (_sources.length <= 1) return clear();
    // final f = await _cacheOf(s);
    // if (await f.exists()) await f.delete();
    // _parts.remove(s.id);
    // _sources = [
    //   for (final x in _sources)
    //     if (x.id != s.id) x,
    // ];
    // await _saveSources();
    // _rebuild();
    await deleteSource(await _inputOf(s));
    _sources = [
      for (final x in _sources)
        if (x.id != s.id) x,
    ];
    await _saveSources();
    await _rebuild();
  }

  /// Toglie tutte le fonti.
  Future<void> clear() async {
    _seriesInfo.clear();
    _movieInfo.clear();
    // for (final s in _sources) {
    //   final f = await _cacheOf(s);
    //   if (await f.exists()) await f.delete();
    // }
    // _parts.clear();
    // _raw = null;
    // _sources = const [];
    final old = _sources;
    _sources = const [];
    await _queue;
    for (final s in old) {
      await deleteSource(await _inputOf(s));
    }
    final snapshot = await _file(_snapshotFile);
    if (await snapshot.exists()) await snapshot.delete();
    await _details.clear();
    _raw = null;
    _hosts = const {};
    await _secure.delete(key: _sourcesKey);
    library.value = null;
  }

  // --- dettagli di film e serie -----------------------------------------------

  /// La fonte di un film, di una serie o di un episodio (dal prefisso
  /// dell'ID) e l'ID originale sulla fonte.
  (VistaSource?, String) _origin(String id) {
    for (final s in _sources) {
      if (s.idPrefix.isNotEmpty && id.startsWith(s.idPrefix)) {
        return (s, id.substring(s.idPrefix.length));
      }
    }
    return (_sources.where((s) => s.idPrefix.isEmpty).firstOrNull, id);
  }

  final _details = TextCache('schede');
  static const _detailsAge = Duration(hours: 12);

  FetchText _cachedGet(XtreamSource s, String key) =>
      (u) => _details.get(
        '${s.id}|$key',
        _detailsAge,
        () => _get(u, s.userAgent),
        keep: (text) =>
            text.length > 200 &&
            text.trimLeft().startsWith('{') &&
            !text.contains(s.credentials.password),
      );

  // final _seriesInfo = <String, SeriesInfo>{};
  final _seriesInfo = Recent<String, SeriesInfo>(24);
  // final _movieInfo = <String, TitleDetails>{};
  final _movieInfo = Recent<String, TitleDetails>(60);

  /// Dettagli ed episodi di una serie; con Xtream chiesti una volta per
  /// sessione, con M3U ci sono solo gli episodi della lista.
  Future<SeriesInfo> seriesInfo(Series series) async {
    final (source, id) = _origin(series.id);
    if (source is! XtreamSource) {
      return SeriesInfo(TitleDetails.empty, series.episodes);
    }
    final cached = _seriesInfo[series.id];
    if (cached != null) return cached;
    // final client = XtreamClient(
    //   source.credentials,
    //   (u) => _get(u, source.userAgent),
    // );
    // final info = await _xtream(() => client.seriesInfo(id));
    final client = XtreamClient(
      source.credentials,
      _cachedGet(source, 'series|$id'),
    );
    final info = await _xtream(() => client.seriesInfo(id));
    final p = source.idPrefix;
    return _seriesInfo[series.id] = p.isEmpty
        ? info
        : SeriesInfo(info.details, [
            for (final e in info.episodes) e.withId('$p${e.id}'),
          ]);
  }

  /// Dettagli di un film (solo Xtream; altrimenti vuoti).
  Future<TitleDetails> movieDetails(Movie movie) async {
    final (source, id) = _origin(movie.id);
    if (source is! XtreamSource) return TitleDetails.empty;
    final cached = _movieInfo[movie.id];
    if (cached != null) return cached;
    final client = XtreamClient(
      source.credentials,
      // (u) => _get(u, source.userAgent),
      _cachedGet(source, 'movie|$id'),
    );
    return _movieInfo[movie.id] = await _xtream(() => client.movieDetails(id));
  }

  /// Server dei flussi di una fonte: spesso non sono quello della lista (e
  /// una lista da file non ne ha uno).
  Set<String> _hostsOf(VistaSource s) {
    //   final c = _parts[s.id];
    //   return {
    //     s.host,
    //     if (c != null)
    //       for (final url in [
    //         for (final ch in c.live.channels)
    //           for (final st in ch.streams) st.url,
    //         for (final m in c.movies) m.url,
    //         for (final x in c.series)
    //           for (final e in x.episodes) e.url,
    //       ])
    //         Uri.tryParse(url)?.host ?? '',
    //   }..remove('');
    // }
    return {s.host, ...?_hosts[s.id]}..remove('');
  }

  /// Un indirizzo che porta a un server dell'utente (es. la locandina di un
  /// pannello): non deve uscire dal dispositivo.
  bool isPrivate(String text) {
    if (!text.contains('://')) return false;
    final host = Uri.tryParse(text)?.host ?? '';
    return host.isEmpty || _privateHosts.contains(host);
  }

  Set<String> _privateHosts = const {};

  Map<String, String> _agentByHost = const {};

  /// Intestazioni HTTP per un flusso: quelle che la lista chiede per la voce
  /// e lo user-agent scelto dall'utente per la fonte, che vince.
  Map<String, String>? headersFor(String url) {
    final agent = _agentByHost[Uri.tryParse(url)?.host];
    final headers = {...?_raw?.headers[url], 'User-Agent': ?agent};
    return headers.isEmpty ? null : headers;
  }

  // ---------------------------------------------------------------------------

  static bool _sameMerges(Map<String, String> a, Map<String, String> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  // /// Le liste grandi (decine di migliaia di voci) si elaborano fuori dal
  // /// thread dell'interfaccia. (Statiche: le funzioni inviate all'isolate non
  // /// devono catturare lo store.)
  // static Future<Catalog> _isolateM3u(String text, Map<String, String> merges) =>
  //     Isolate.run(() => buildM3uCatalog(parseM3u(text), merges: merges));
  //
  // // Statiche e testate: una funzione che cattura lo store fa fallire
  // // Isolate.run solo a runtime, e l'aggiornamento si ferma senza avvisi.
  // @visibleForTesting
  // static Future<String> isolateEncode(XtreamData data) =>
  //     Isolate.run(() => jsonEncode(data.toJson()));
  //
  // /// Anche il JSON della cache (diversi MB con molti film) si legge nell'isolate.
  // @visibleForTesting
  // static Future<Catalog> isolateXtream(
  //   String cached,
  //   XtreamCredentials creds,
  //   String ext,
  //   Map<String, String> merges,
  // ) => Isolate.run(
  //   () => buildXtreamCatalog(
  //     XtreamData.fromJson(jsonDecode(cached) as Map<String, dynamic>),
  //     creds,
  //     liveExtension: ext,
  //     merges: merges,
  //   ),
  // );

  static Catalog _withPrefs(Catalog c, ChannelPrefs prefs) => Catalog(
    live: ResolveResult(prefs.apply(c.live.channels), c.live.report),
    movies: c.movies,
    series: c.series,
  );

  Future<T> _xtream<T>(Future<T> Function() job) async {
    try {
      return await job();
    } on XtreamException catch (e) {
      throw SourceException(e.message);
    }
  }

  Uri _checkedUri(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        uri.host.isEmpty ||
        !(uri.isScheme('http') || uri.isScheme('https'))) {
      throw SourceException(
        'Indirizzo non valido: deve iniziare con http:// o https://',
      );
    }
    return uri;
  }

  // Future<String> _get(Uri uri, [String userAgent = '']) async {
  //   final http.Response res;
  Future<String> _get(Uri uri, [String userAgent = '']) async =>
      utf8.decode(await _getBytes(uri, userAgent), allowMalformed: true);

  Future<Uint8List> _getBytes(Uri uri, [String userAgent = '']) async {
    final http.Response res;
    // I messaggi non riportano mai l'URL: con Xtream contiene la password.
    try {
      res = await http
          .get(
            uri,
            headers: {
              'User-Agent': userAgent.isEmpty ? _defaultUserAgent : userAgent,
            },
          )
          .timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw SourceException('${uri.host} non ha risposto in tempo.');
    } on SocketException {
      throw SourceException(
        'Impossibile raggiungere ${uri.host}: controlla l\'indirizzo e la connessione.',
      );
    } on HandshakeException {
      throw SourceException('Connessione sicura con ${uri.host} non riuscita.');
    } on Exception {
      throw SourceException('Connessione non riuscita con ${uri.host}.');
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw SourceException(
        'Accesso negato da ${uri.host} (${res.statusCode}): controlla le credenziali.',
      );
    }
    if (res.statusCode != 200) {
      throw SourceException('${uri.host} ha risposto ${res.statusCode}.');
    }
    // return utf8.decode(res.bodyBytes, allowMalformed: true);
    return res.bodyBytes;
  }
}
