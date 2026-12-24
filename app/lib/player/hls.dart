import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:media_kit/media_kit.dart';

import '../data/stream_recorder.dart';
import 'tv_player.dart';

/// mpv, aprendo un canale HLS, scarica l'inizio di tutte le qualità prima di
/// partire: con le tre di Rai 1 passano più di dieci secondi. Qui la lista si
/// legge prima, e mpv ne riceve una con la sola qualità che serve.
///
/// Se così non parte, la volta dopo apre la lista intera.
class MpvPlayer extends Player {
  MpvPlayer({required super.configuration, required this.live, this.maxHeight});

  final bool live;

  /// Oltre questa altezza lo schermo non mostra di meglio (`null` = nessuna).
  final int? maxHeight;

  /// Una qualità per altezza, dalla più alta. Vuota se non c'è da scegliere o
  /// se mpv ha aperto la lista intera.
  List<HlsVariant> qualities = const [];

  /// Quella aperta fra [qualities].
  HlsVariant? opened;

  /// L'altezza scelta a mano: vale dalla prossima [open], anche per gli altri
  /// flussi aperti con questo player.
  int? get picked => _picked;
  int? _picked;
  set picked(int? height) {
    _picked = height;
    _slim = false;
  }

  String? _uri;
  bool _slim = false;
  int _turn = 0;
  HttpServer? _server;

  /// Il player mpv dietro [player], se è lui a mostrare il video.
  static MpvPlayer? of(Player player) => switch (player.platform) {
    final TvPlayer tv => switch (tv.mpv.value) {
      final MpvPlayer p => p,
      _ => null,
    },
    _ => player is MpvPlayer ? player : null,
  };

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    final turn = ++_turn;
    if (playable is! Media) return super.open(playable, play: play);
    final again = playable.uri == _uri;
    final failed =
        again &&
        _slim &&
        state.width == null &&
        state.position == Duration.zero;
    _uri = playable.uri;
    _slim = false;
    qualities = const [];
    opened = null;
    _closeServer();
    var media = playable;
    if (!failed && mayBeHlsMaster(playable.uri)) {
      await super.stop();
      if (turn != _turn) return;
      final slim = await _slimmed(playable, turn);
      if (turn != _turn) return;
      if (slim != null) {
        media = slim;
        _slim = true;
      }
    }
    await super.open(media, play: play);
  }

  @override
  Future<void> stop() {
    _turn++;
    _slim = false;
    _closeServer();
    return super.stop();
  }

  @override
  Future<void> dispose() {
    _turn++;
    _closeServer();
    return super.dispose();
  }

  /// La lista con una qualità sola. La serve l'app stessa, solo a questo
  /// dispositivo: gli indirizzi possono contenere credenziali e così non
  /// finiscono in un file, e mpv tiene intestazioni e lingue.
  Future<Media?> _slimmed(Media media, int turn) async {
    final n = platform;
    final agent = n is NativePlayer ? await n.getProperty('user-agent') : '';
    final list = await fetchHlsMaster(media.uri, media.httpHeaders, agent);
    if (list == null || turn != _turn) return null;
    // Un film con i sottotitoli a parte si apre per intero: mpv ci mette di
    // più, ma restano.
    if (!live && list.text.contains('TYPE=SUBTITLES')) return null;
    final all = hlsQualities(list.text);
    final v = bestHlsVariant(all, maxHeight: _picked ?? maxHeight)!;
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    } on SocketException {
      return null;
    }
    if (turn != _turn) {
      server.close().ignore();
      return null;
    }
    _server = server;
    final path = '/${Random.secure().nextInt(1 << 32)}.m3u8';
    final slim = slimHls(list.text, list.uri, v);
    server.listen((r) {
      if (r.uri.path == path) {
        r.response.write(slim);
      } else {
        r.response.statusCode = HttpStatus.notFound;
      }
      r.response.close().ignore();
    });
    qualities = all;
    opened = v;
    return Media(
      'http://${server.address.host}:${server.port}$path',
      httpHeaders: {
        ...?media.httpHeaders,
        if (list.uri.resolve(v.uri).host == list.uri.host)
          'Cookie': ?list.cookies,
      },
      start: media.start,
    );
  }

  void _closeServer() {
    _server?.close(force: true).ignore();
    _server = null;
  }
}

/// Indirizzi che possono dare una lista HLS con più qualità: i `.m3u8` e i
/// relinker Rai. Fuori quelli dei pannelli Xtream, in diretta
/// (`/live/utente/password/1`) e in archivio (`/timeshift/…`), che ne hanno
/// sempre una sola e contano ogni richiesta come connessione.
bool mayBeHlsMaster(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !u.isScheme('http') && !u.isScheme('https')) return false;
  final path = u.path.toLowerCase();
  if (_xtream.hasMatch(path)) return false;
  return path.endsWith('.m3u8') || path.contains('/relinker/');
}

final _xtream = RegExp(
  r'^/(live/[^/]+/[^/]+|timeshift/[^/]+/[^/]+/\d+/[^/]+)/\d+\.m3u8$',
);

/// Flussi che si sono rivelati senza qualità da scegliere: la lista non si
/// richiede più prima di aprirli.
final _single = <String>{};

/// La lista delle qualità di [url], col suo indirizzo finale. `null` se non lo
/// è o se il server non risponde in fretta: allora ci pensa mpv.
Future<({String text, Uri uri, String? cookies})?> fetchHlsMaster(
  String url,
  Map<String, String>? headers,
  String agent,
) async {
  if (_single.contains(url)) return null;
  final client = HttpClient();
  // Sul client e non sulla richiesta: vale anche dopo un reindirizzamento.
  final own = headers?.entries
      .where((h) => h.key.toLowerCase() == 'user-agent')
      .firstOrNull
      ?.value;
  if ((own ?? agent).isNotEmpty) client.userAgent = own ?? agent;
  try {
    return await () async {
      final req = await client.getUrl(Uri.parse(url));
      headers?.forEach(req.headers.set);
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final bytes = <int>[];
      await for (final chunk in res) {
        bytes.addAll(chunk);
        if (bytes.length > 1 << 20) return null;
      }
      final text = utf8.decode(bytes, allowMalformed: true);
      if (parseHlsVariants(text).length < 2) {
        _single.add(url);
        return null;
      }
      // Variabili dentro gli indirizzi: le sa sostituire solo il player.
      if (text.contains('#EXT-X-DEFINE')) return null;
      var uri = Uri.parse(url);
      for (final r in res.redirects) {
        uri = uri.resolveUri(r.location);
      }
      return (
        text: text,
        uri: uri,
        cookies: res.cookies.isEmpty
            ? null
            : res.cookies.map((c) => '${c.name}=${c.value}').join('; '),
      );
    }().timeout(const Duration(seconds: 4));
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Una variante per altezza (la più ricca), dalla più alta. Quelle senza
/// altezza (di solito solo audio) contano se non c'è altro.
List<HlsVariant> hlsQualities(String master) {
  final best = <int, HlsVariant>{};
  for (final v in parseHlsVariants(master)) {
    final old = best[v.height];
    if (old == null || v.bandwidth > old.bandwidth) best[v.height] = v;
  }
  if (best.length > 1) best.remove(0);
  return best.values.toList()..sort((a, b) => b.height.compareTo(a.height));
}

/// La lista [master] con la sola qualità [v] e le lingue che usa, con indirizzi
/// completi ([base] è il suo).
///
/// shortcut: niente sottotitoli a parte, perché mpv ne legge decine di pezzi
/// prima di partire (Das Erste non parte mai). Se servono nella diretta, si
/// aggiungono col video già avviato (`sub-add`). Le liste che non dichiarano
/// l'altezza danno una qualità sola: se capita, si distinguono per bitrate.
String slimHls(String master, Uri base, HlsVariant v) {
  String? attr(String line, String name) =>
      RegExp('[:,]$name="([^"]*)"').firstMatch(line)?.group(1);
  final out = ['#EXTM3U'];
  for (final l in master.split('\n').map((l) => l.trim())) {
    if (!l.startsWith('#EXT-X-MEDIA:')) continue;
    final type = RegExp('[:,]TYPE=([A-Z-]+)').firstMatch(l)?.group(1);
    if (type != 'AUDIO' && type != 'VIDEO') continue;
    if (attr(l, 'GROUP-ID') != attr(v.info, type!)) continue;
    // Senza indirizzo è l'audio già dentro il video: la riga ne dà la lingua.
    final uri = attr(l, 'URI');
    out.add(
      uri == null
          ? l
          : l.replaceFirst('URI="$uri"', 'URI="${base.resolve(uri)}"'),
    );
  }
  final info = v.info.replaceFirst(RegExp(',SUBTITLES="[^"]*"'), '');
  return [...out, info, '${base.resolve(v.uri)}', ''].join('\n');
}
