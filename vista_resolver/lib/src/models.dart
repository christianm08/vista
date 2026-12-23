import 'catchup.dart';
import 'normalize.dart' as normalize show monogram;

String _monogram(String name) => normalize.monogram(name);

/// Qualità di un flusso, ordinabile per [rank] (più alto = migliore).
enum Quality {
  uhd4k('4K', 4),
  fhd('FHD', 3),
  hd('HD', 2),
  sd('SD', 1),

  /// Qualità non dichiarata nel nome: andrà letta dal manifest HLS.
  auto('Auto', 0);

  const Quality(this.label, this.rank);
  final String label;
  final int rank;

  @override
  String toString() => label;
}

/// Tipo di contenuto di una voce: canale in diretta, film o episodio di serie.
enum ContentKind { live, movie, series }

/// Una voce `#EXTINF` + URL di una lista M3U.
class M3uEntry {
  const M3uEntry({
    required this.name,
    required this.url,
    this.tvgId = '',
    this.logo = '',
    this.group = 'Altri',
    this.declaredType = '',
    this.headers = const {},
    this.catchup,
  });

  final String name;
  final String url;
  final String tvgId;
  final String logo;
  final String group;

  /// Tipo dichiarato dalla lista (`tvg-type` o `type`), spesso assente.
  final String declaredType;

  /// Intestazioni HTTP che la lista chiede per questo flusso.
  final Map<String, String> headers;

  final Catchup? catchup;

  @override
  String toString() => 'M3uEntry($name, $url)';
}

/// Risultato del parsing di una lista M3U.
class M3uPlaylist {
  const M3uPlaylist({this.epgUrl = '', this.entries = const []});

  /// `x-tvg-url` / `url-tvg` dall'intestazione `#EXTM3U`, se presente.
  final String epgUrl;
  final List<M3uEntry> entries;
}

/// Nome normalizzato + qualità riconosciuta.
class NormalizedName {
  const NormalizedName(this.key, this.quality);
  final String key;
  final Quality quality;

  @override
  bool operator ==(Object other) =>
      other is NormalizedName && other.key == key && other.quality == quality;

  @override
  int get hashCode => Object.hash(key, quality);

  @override
  String toString() => 'NormalizedName($key, ${quality.label})';
}

/// Un flusso di un canale.
class ChannelStream {
  const ChannelStream({
    required this.quality,
    required this.url,
    required this.sourceName,
    this.catchup,
  });

  final Quality quality;
  final String url;

  /// Nome originale della voce nella lista.
  final String sourceName;

  /// Archivio dei programmi passati, se il fornitore ce l'ha.
  final Catchup? catchup;

  /// Un programma iniziato a quell'ora si può ancora rivedere dall'inizio.
  bool canReplay(DateTime start, DateTime now) =>
      catchup != null &&
      !start.isAfter(now) &&
      now.difference(start) <= Duration(days: catchup!.days);
}

/// Un canale risolto: più voci della lista raggruppate, con i flussi ordinati
/// dal migliore (4K) al peggiore (Auto).
class Channel {
  const Channel({
    required this.key,
    required this.number,
    required this.name,
    required this.monogram,
    required this.group,
    required this.streams,
    required this.sourceNames,
    this.tvgId = '',
    this.logo = '',
    this.customLogo = '',
    this.epgId = '',
    this.renamed = false,
    this.hidden = false,
    this.groupHidden = false,
    this.renumbered = false,
  });

  /// Nome normalizzato usato per raggruppare (es. `rai 1`).
  final String key;
  final int number;

  /// Nome da mostrare (es. `Rai 1`).
  final String name;

  /// Iniziali per il logo generato (ultima scelta nella catena dei loghi).
  final String monogram;

  /// `group-title` della prima voce.
  final String group;
  final List<ChannelStream> streams;

  /// Nomi originali di tutte le voci raggruppate (anche quelle con URL doppio).
  final List<String> sourceNames;

  /// Primo `tvg-id` trovato fra le voci, per l'abbinamento EPG.
  final String tvgId;

  /// Primo `tvg-logo` trovato fra le voci.
  final String logo;

  /// Logo scelto dall'utente: vince su tutto il resto.
  final String customLogo;

  /// Canale della guida scelto dall'utente (id XMLTV): vince sull'abbinamento
  /// automatico. Vuoto = automatico.
  final String epgId;

  /// Il nome è stato cambiato dall'utente.
  final bool renamed;

  /// Nascosto dall'utente: non compare in Live né nella guida, solo nelle
  /// impostazioni dei canali.
  final bool hidden;

  /// Nascosto perché è nascosta la sua categoria (anche i canali che la
  /// lista aggiungerà in futuro a quella categoria).
  final bool groupHidden;

  /// Il numero è stato scelto dall'utente.
  final bool renumbered;

  bool get isMerged => sourceNames.length > 1;

  /// Giorni di programmi passati che si possono rivedere (0: nessuno).
  int get archiveDays => streams.fold(0, (most, s) {
        final days = s.catchup?.days ?? 0;
        return days > most ? days : most;
      });

  /// Un programma iniziato a quell'ora si può ancora rivedere dall'inizio.
  bool canReplay(DateTime start, DateTime now) =>
      streams.any((s) => s.canReplay(start, now));
  Quality get bestQuality => streams.first.quality;

  Channel copyWith({
    String? name,
    String? customLogo,
    String? epgId,
    bool? renamed,
    bool? hidden,
    int? number,
    String? group,
    bool? groupHidden,
    bool? renumbered,
  }) =>
      Channel(
        key: key,
        number: number ?? this.number,
        name: name ?? this.name,
        monogram: name == null ? monogram : _monogram(name),
        group: group ?? this.group,
        streams: streams,
        sourceNames: sourceNames,
        tvgId: tvgId,
        logo: logo,
        customLogo: customLogo ?? this.customLogo,
        epgId: epgId ?? this.epgId,
        renamed: renamed ?? this.renamed,
        hidden: hidden ?? this.hidden,
        groupHidden: groupHidden ?? this.groupHidden,
        renumbered: renumbered ?? this.renumbered,
      );
}

class ResolveReport {
  const ResolveReport({
    required this.entries,
    required this.channels,
    required this.merged,
    required this.epgUrl,
  });

  final int entries;
  final int channels;

  /// Canali che raggruppano più di una voce.
  final int merged;
  final String epgUrl;
}

class ResolveResult {
  const ResolveResult(this.channels, this.report);
  final List<Channel> channels;
  final ResolveReport report;
}

/// Un film (on demand).
class Movie {
  const Movie({
    required this.id,
    required this.title,
    // required this.url,
    // this.poster = '',
    required String url,
    String poster = '',
    this.group = 'Altri',
    this.year,
    this.rating = '',
    this.plot = '',
    // this.added,
    this.addedAt = 0,
    this.genre = '',
    this.tmdbId,
  })  : _url = url,
        _urlFolder = '',
        _poster = poster,
        _posterFolder = '';

  Movie.split({
    required this.id,
    required this.title,
    required (String, String) url,
    required (String, String) poster,
    required this.group,
    required this.year,
    required this.rating,
    required this.plot,
    required this.addedAt,
    required this.genre,
    required this.tmdbId,
  })  : _urlFolder = url.$1,
        _url = url.$2,
        _posterFolder = poster.$1,
        _poster = poster.$2;

  final String id;
  final String title;
  // final String url;
  final String _urlFolder;
  final String _url;

  String get url => _urlFolder.isEmpty ? _url : '$_urlFolder$_url';

  /// ID TMDB, se il pannello lo fornisce (abbinamento esatto).
  final int? tmdbId;
  // final String poster;
  final String _posterFolder;
  final String _poster;

  String get poster =>
      _posterFolder.isEmpty ? _poster : '$_posterFolder$_poster';
  final String group;
  final int? year;
  final String rating;
  final String plot;

  /// Quando il titolo è stato aggiunto alla fonte (Xtream `added`).
  // final DateTime? added;
  final int addedAt;

  DateTime? get added => addedAt == 0
      ? null
      : DateTime.fromMillisecondsSinceEpoch(addedAt * 1000, isUtc: true);
  final String genre;

  /// Lo stesso film con un altro ID (film di più fonti insieme).
  Movie withId(String newId) => Movie.split(
        id: newId,
        title: title,
        // url: url,
        // poster: poster,
        url: (_urlFolder, _url),
        poster: (_posterFolder, _poster),
        group: group,
        year: year,
        rating: rating,
        plot: plot,
        // added: added,
        addedAt: addedAt,
        genre: genre,
        tmdbId: tmdbId,
      );
}

/// Informazioni complete di un film o di una serie, chieste all'apertura
/// della scheda (Xtream `get_vod_info` / `get_series_info`).
class TitleDetails {
  const TitleDetails({
    this.plot = '',
    this.genre = '',
    this.cast = '',
    this.director = '',
    this.backdrop = '',
    this.poster = '',
    this.duration,
    this.releaseDate = '',
    this.rating = '',
    this.trailer = '',
  });

  final String plot;
  final String genre;
  final String cast;
  final String director;

  /// Immagine orizzontale di sfondo.
  final String backdrop;
  final String poster;
  final Duration? duration;
  final String releaseDate;
  final String rating;

  /// ID YouTube del trailer, se il pannello lo fornisce.
  final String trailer;

  static const empty = TitleDetails();
}

/// Un episodio di una serie.
class Episode {
  const Episode({
    required this.id,
    required this.title,
    // required this.url,
    required String url,
    required this.season,
    required this.number,
    this.plot = '',
    // this.image = '',
    String image = '',
    this.duration,
  })  : _url = url,
        _urlFolder = '',
        _image = image,
        _imageFolder = '';

  Episode.split({
    required this.id,
    required this.title,
    required (String, String) url,
    required this.season,
    required this.number,
    required this.plot,
    required (String, String) image,
    required this.duration,
  })  : _urlFolder = url.$1,
        _url = url.$2,
        _imageFolder = image.$1,
        _image = image.$2;

  final String id;
  final String title;
  // final String url;
  final String _urlFolder;
  final String _url;

  String get url => _urlFolder.isEmpty ? _url : '$_urlFolder$_url';
  final int season;
  final int number;
  final String plot;
  // final String image;
  final String _imageFolder;
  final String _image;

  String get image => _imageFolder.isEmpty ? _image : '$_imageFolder$_image';
  final Duration? duration;

  /// Lo stesso episodio con un altro ID (episodi di più fonti insieme).
  Episode withId(String newId) => Episode.split(
        id: newId,
        title: title,
        // url: url,
        url: (_urlFolder, _url),
        season: season,
        number: number,
        plot: plot,
        // image: image,
        image: (_imageFolder, _image),
        duration: duration,
      );

  /// `S01E02`.
  String get code =>
      'S${season.toString().padLeft(2, '0')}E${number.toString().padLeft(2, '0')}';
}

/// Una serie. Con le liste M3U gli episodi sono già noti; con Xtream
/// arrivano a richiesta (`get_series_info`) e [episodes] parte vuoto.
class Series {
  const Series({
    required this.id,
    required this.title,
    // this.poster = '',
    String poster = '',
    this.group = 'Altri',
    this.year,
    this.rating = '',
    this.plot = '',
    this.episodes = const [],
    // this.added,
    this.addedAt = 0,
    this.genre = '',
    // this.backdrop = '',
    String backdrop = '',
    this.tmdbId,
  })  : _poster = poster,
        _posterFolder = '',
        _backdrop = backdrop,
        _backdropFolder = '';

  Series.split({
    required this.id,
    required this.title,
    required (String, String) poster,
    required this.group,
    required this.year,
    required this.rating,
    required this.plot,
    required this.episodes,
    required this.addedAt,
    required this.genre,
    required (String, String) backdrop,
    required this.tmdbId,
  })  : _posterFolder = poster.$1,
        _poster = poster.$2,
        _backdropFolder = backdrop.$1,
        _backdrop = backdrop.$2;

  /// ID TMDB, se il pannello lo fornisce.
  final int? tmdbId;

  final String id;
  final String title;
  // final String poster;
  final String _posterFolder;
  final String _poster;

  String get poster =>
      _posterFolder.isEmpty ? _poster : '$_posterFolder$_poster';
  final String group;
  final int? year;
  final String rating;
  final String plot;
  final List<Episode> episodes;

  /// Ultimo aggiornamento sulla fonte (Xtream `last_modified`).
  // final DateTime? added;
  final int addedAt;

  DateTime? get added => addedAt == 0
      ? null
      : DateTime.fromMillisecondsSinceEpoch(addedAt * 1000, isUtc: true);
  final String genre;
  // final String backdrop;
  final String _backdropFolder;
  final String _backdrop;

  String get backdrop =>
      _backdropFolder.isEmpty ? _backdrop : '$_backdropFolder$_backdrop';

  /// La stessa serie, e i suoi episodi, con [prefix] davanti agli ID.
  Series withIdPrefix(String prefix) => prefix.isEmpty
      ? this
      : Series.split(
          id: '$prefix$id',
          title: title,
          // poster: poster,
          poster: (_posterFolder, _poster),
          group: group,
          year: year,
          rating: rating,
          plot: plot,
          episodes: [for (final e in episodes) e.withId('$prefix${e.id}')],
          // added: added,
          addedAt: addedAt,
          genre: genre,
          // backdrop: backdrop,
          backdrop: (_backdropFolder, _backdrop),
          tmdbId: tmdbId,
        );

  Series withEpisodes(List<Episode> eps) => Series.split(
        id: id,
        title: title,
        // poster: poster,
        poster: (_posterFolder, _poster),
        group: group,
        year: year,
        rating: rating,
        plot: plot,
        episodes: eps,
        // added: added,
        addedAt: addedAt,
        genre: genre,
        // backdrop: backdrop,
        backdrop: (_backdropFolder, _backdrop),
        tmdbId: tmdbId,
      );
}

/// Tutto ciò che offre una fonte: canali risolti, film e serie.
class Catalog {
  const Catalog({
    required this.live,
    this.movies = const [],
    this.series = const [],
    this.headers = const {},
  });

  final ResolveResult live;
  final List<Movie> movies;
  final List<Series> series;

  /// URL → intestazioni HTTP, solo per le voci che ne chiedono di proprie.
  final Map<String, Map<String, String>> headers;

  bool get isEmpty =>
      live.channels.isEmpty && movies.isEmpty && series.isEmpty;
}
