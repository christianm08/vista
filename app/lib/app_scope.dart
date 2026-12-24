import 'dart:io' show File;

import 'package:material_ui/material_ui.dart';

import 'screens/shell.dart' show showToast;

import 'package:media_kit/media_kit.dart';
import 'package:vista_resolver/vista_resolver.dart';

import 'data/epg_store.dart';
import 'data/parental_store.dart';
import 'data/recordings.dart';
import 'data/source_store.dart';
import 'data/tmdb_store.dart';
import 'data/user_store.dart';
import 'player/stream_picker.dart';
import 'screens/player_screen.dart';
import 'screens/title_screen.dart';
import 'screens/tmdb_title_screen.dart';
import 'screens/vod_player_screen.dart';
import 'theme.dart';
import 'widgets/epg_guide.dart' show hhmm;

/// I servizi dell'app, raggiungibili da ogni schermata (anche dai player,
/// che stanno su altre route): fonte e catalogo, guida TV, dati dell'utente.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.store,
    required this.epg,
    required this.user,
    required this.tmdb,
    required this.parental,
    required super.child,
  });

  final SourceStore store;
  final EpgStore epg;
  final UserStore user;
  final TmdbStore tmdb;

  /// Controllo genitori (PIN).
  final ParentalStore parental;

  static AppScope of(BuildContext context) {
    final s = context.getInheritedWidgetOfExactType<AppScope>();
    assert(s != null, 'AppScope mancante');
    return s!;
  }

  /// Catalogo corrente (non nullo dopo l'importazione).
  Library? get library => store.library.value;

  @override
  bool updateShouldNotify(AppScope old) =>
      store != old.store ||
      epg != old.epg ||
      user != old.user ||
      tmdb != old.tmdb ||
      parental != old.parental;
}

/// Azioni comuni: aprire una scheda, guardare un canale o un titolo.
abstract final class Nav {
  static Future<void> _push(
    BuildContext context,
    Widget screen, {
    bool shared = false,
    bool locked = false,
  }) {
    final page = locked
        ? PinGuard(parental: AppScope.of(context).parental, child: screen)
        : screen;
    return Navigator.of(context).push(
      shared
          ? _SharedElementRoute<void>(builder: (_) => page)
          : MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  /// Per i contenuti protetti chiede il PIN; `true` se si può aprire.
  static Future<bool> _allowed(
    BuildContext context,
    bool locked,
    String title,
  ) async =>
      !locked ||
      await AppScope.of(context).parental
              .unlock(context, reason: '$title è protetto dal PIN.') &&
          context.mounted;

  /// Il tag dell'elemento condiviso, se c'è e le animazioni non sono ridotte.
  static Object? _hero(BuildContext context, Object? tag) =>
      MediaQuery.disableAnimationsOf(context) ? null : tag;

  /// [hero]: il tag della locandina da cui si apre (vola nel backdrop).
  static Future<void> openMovie(
    BuildContext context,
    Movie m, {
    Object? hero,
  }) async {
    final locked = AppScope.of(context).parental.isMovieLocked(m);
    if (!await _allowed(context, locked, m.title) || !context.mounted) return;
    final tag = _hero(context, hero);
    return _push(
      context,
      TitleScreen.movie(m, heroTag: tag),
      shared: tag != null,
      locked: locked,
    );
  }

  static Future<void> openSeries(
    BuildContext context,
    Series s, {
    Object? hero,
    String? resumeEpisode,
  }) async {
    final locked = AppScope.of(context).parental.isSeriesLocked(s);
    if (!await _allowed(context, locked, s.title) || !context.mounted) return;
    final tag = _hero(context, hero);
    return _push(
      context,
      TitleScreen.series(s, heroTag: tag, resumeEpisode: resumeEpisode),
      shared: tag != null,
      locked: locked,
    );
  }

  /// Scheda di un titolo dal catalogo dei servizi di streaming.
  static Future<void> openTmdb(
    BuildContext context,
    TmdbTitle t, {
    Object? hero,
  }) {
    final tag = _hero(context, hero);
    return _push(
      context,
      TmdbTitleScreen(title: t, heroTag: tag),
      shared: tag != null,
    );
  }

  static Future<void> playChannel(
    BuildContext context,
    List<Channel> list,
    Channel c,
  ) async {
    final app = AppScope.of(context);
    if (!await _allowed(context, app.parental.isLocked(c), c.name) ||
        !context.mounted) {
      return;
    }
    final i = list.indexOf(c);
    return _push(
      context,
      PlayerScreen(channels: list, initialIndex: i < 0 ? 0 : i),
    );
  }

  /// Un programma già iniziato o finito, dall'archivio del fornitore. È
  /// protetto dallo stesso PIN del canale.
  static Future<void> playArchive(
    BuildContext context,
    Channel c,
    EpgProgramme p,
  ) async {
    final app = AppScope.of(context);
    final locked = app.parental.isLocked(c);
    if (!await _allowed(context, locked, c.name) || !context.mounted) return;
    final streams = [
      for (final s in c.streams)
        if (s.canReplay(p.start, DateTime.now())) s,
    ];
    if (streams.isEmpty) {
      showToast(context, 'Questo programma non si può più rivedere.');
      return;
    }
    final stream = StreamPicker(streams, maxRank: screenMaxRank()).current;
    final zone = await app.store.utcOffsetFor(stream.url, p.start);
    if (!context.mounted) return;
    String urlAt(Duration from) => stream.catchup!.url(
      start: p.start.add(from),
      stop: p.stop,
      now: DateTime.now(),
      zone: zone,
    );
    return _push(
      context,
      VodPlayerScreen(
        items: [
          VodItem(
            title: p.title,
            subtitle: '${c.name} · ${hhmm(p.start)} – ${hhmm(p.stop)}',
            url: urlAt(Duration.zero),
            archive: VodArchive(
              start: p.start,
              length: p.duration,
              urlAt: urlAt,
              liveUrl: stream.url,
            ),
          ),
        ],
      ),
      locked: locked,
    );
  }

  static Future<void> playMovie(
    BuildContext context,
    Movie m, {
    bool fromStart = false,
  }) async {
    final app = AppScope.of(context);
    final locked = app.parental.isMovieLocked(m);
    if (!await _allowed(context, locked, m.title) || !context.mounted) return;
    final key = UserKey.movie(m.id);
    final saved = app.user.progressOf(key);
    return _push(
      context,
      VodPlayerScreen(
        items: [
          VodItem(
            key: key,
            title: m.title,
            subtitle: metaYearGroup(m.year, m.group),
            url: m.url,
            image: m.poster,
            startAt: !fromStart && saved != null && saved.resumable
                ? saved.position
                : null,
          ),
        ],
      ),
      locked: locked,
    );
  }

  /// Episodi in sequenza a partire da [start]; riprende dal punto salvato.
  static Future<void> playEpisodes(
    BuildContext context,
    Series s,
    List<Episode> episodes,
    Episode start, {
    bool fromStart = false,
  }) async {
    final app = AppScope.of(context);
    final locked = app.parental.isSeriesLocked(s);
    if (!await _allowed(context, locked, s.title) || !context.mounted) return;
    final saved = app.user.progressOf(UserKey.episode(start.id));
    return _push(
      context,
      VodPlayerScreen(
        initialIndex: episodes.indexOf(start).clamp(0, episodes.length - 1),
        items: [
          for (final e in episodes)
            VodItem(
              key: UserKey.episode(e.id),
              title: s.title,
              subtitle: '${e.code} · ${e.title}',
              url: e.url,
              image: e.image.isNotEmpty
                  ? e.image
                  : (s.backdrop.isNotEmpty ? s.backdrop : s.poster),
              seriesId: s.id,
              startAt:
                  e == start && !fromStart && saved != null && saved.resumable
                  ? saved.position
                  : null,
            ),
        ],
      ),
      locked: locked,
    );
  }

  /// Una registrazione. È protetta se lo è il canale da cui viene.
  static Future<void> playRecording(BuildContext context, File f) async {
    final app = AppScope.of(context);
    final key = RecordingService.instance.channelOf(f);
    final c = app.library?.catalog.live.channels
        .where((c) => c.key == key)
        .firstOrNull;
    final locked = c != null
        ? app.parental.isLocked(c)
        : app.parental.lockedChannels.contains(key);
    final title = RecordingService.label(f);
    final progress = UserKey.recording(f.uri.pathSegments.last);
    final saved = app.user.progressOf(progress);
    if (!await _allowed(context, locked, title) || !context.mounted) return;
    return _push(
      context,
      VodPlayerScreen(
        items: [
          VodItem(
            key: progress,
            title: title,
            subtitle: 'Registrazione',
            url: f.path,
            startAt: saved != null && saved.resumable ? saved.position : null,
          ),
        ],
      ),
      locked: locked,
    );
  }

  /// "Continua a guardare": riprende un film o riapre la serie all'episodio.
  static Future<void> resume(BuildContext context, WatchProgress p) async {
    final lib = AppScope.of(context).library;
    if (lib == null) return;
    if (p.key.startsWith('mv:')) {
      final id = p.key.substring(3);
      final m = lib.catalog.movies.where((x) => x.id == id).firstOrNull;
      if (m != null) return playMovie(context, m);
    } else if (p.seriesId != null) {
      final s = lib.catalog.series.where((x) => x.id == p.seriesId).firstOrNull;
      if (s != null) {
        return openSeries(context, s, resumeEpisode: p.key.substring(3));
      }
    }
    if (context.mounted) {
      showToast(context, 'Questo titolo non è più nella fonte.');
    }
  }
}

String metaYearGroup(int? year, String group) =>
    [if (year != null) '$year', if (group.isNotEmpty) group].join(' · ');

/// Il flusso da aprire nel player, con le intestazioni che gli servono.
/// [listed] è l'indirizzo che sta nella lista, se quello da aprire è un altro.
Media streamMedia(
  BuildContext context,
  String url, {
  Duration? start,
  String? listed,
}) => Media(
  url,
  start: start,
  httpHeaders: AppScope.of(context).store.headersFor(listed ?? url),
);

/// Rotta che parte da una locandina: dura quanto il volo dell'elemento
/// condiviso (il volo del Hero dura quanto la rotta).
class _SharedElementRoute<T> extends MaterialPageRoute<T> {
  _SharedElementRoute({required super.builder});

  @override
  Duration get transitionDuration => VistaMotion.sharedElement;

  @override
  Duration get reverseTransitionDuration => VistaMotion.sharedElement;
}
