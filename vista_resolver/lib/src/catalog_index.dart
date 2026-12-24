import 'dart:typed_data';

import 'compact.dart';
import 'fold.dart';
import 'models.dart';
import 'snapshot.dart';
import 'tmdb.dart' show titleMatchKey;

class ChannelIndex {
  ChannelIndex(this.channels);

  factory ChannelIndex.of(List<Channel> channels) =>
      _known[channels] ??= ChannelIndex(channels);

  static final _known = Expando<ChannelIndex>();

  final List<Channel> channels;

  late final List<Channel> visible = [
    for (final c in channels)
      if (!c.hidden) c,
  ];

  late final Map<String, Channel> visibleByKey = {
    for (final c in visible) c.key: c,
  };

  late final List<String> text = [for (final c in channels) foldText(c.name)];

  void warm() {
    visibleByKey;
    text;
  }

  void attach() => _known[channels] = this;
}

enum VodOrder { recent, title, year, rating }

class VodIndex {
  VodIndex(this.movies, this.series);

  factory VodIndex.of(Catalog c) {
    final known = _known[c.movies];
    if (known != null && identical(known.series, c.series)) return known;
    return _known[c.movies] = VodIndex(c.movies, c.series);
  }

  static final _known = Expando<VodIndex>();

  final List<Movie> movies;
  final List<Series> series;

  SearchText? _movieText;
  SearchText? _seriesText;
  Uint32List? _movieKeys;
  Uint32List? _seriesKeys;

  SearchText get _movieLines =>
      _movieText ??= SearchText.of(movies.map((m) => foldText(m.title)));
  SearchText get _seriesLines =>
      _seriesText ??= SearchText.of(series.map((s) => foldText(s.title)));
  Uint32List get _movieHashes =>
      _movieKeys ??= _hashesOf(movies.length, (i) => movies[i].title);
  Uint32List get _seriesHashes =>
      _seriesKeys ??= _hashesOf(series.length, (i) => series[i].title);

  static Uint32List _hashesOf(int n, String Function(int) title) {
    final out = Uint32List(n);
    for (var i = 0; i < n; i++) {
      final key = titleMatchKey(title(i));
      out[i] = key.isEmpty ? 0 : _keyHash(key);
    }
    return out;
  }

  static int _keyHash(String key) => stableHash(key) | 1;

  late final _movieIds = HashIndex(movies.length, (i) => movies[i].id.hashCode);
  late final _seriesIds = HashIndex(
    series.length,
    (i) => series[i].id.hashCode,
  );
  late final _movieTitles = HashIndex(
    movies.length,
    (i) => _movieHashes[i] == 0 ? null : _movieHashes[i],
  );
  late final _seriesTitles = HashIndex(
    series.length,
    (i) => _seriesHashes[i] == 0 ? null : _seriesHashes[i],
  );
  late final _movieTmdb = HashIndex(movies.length, (i) => movies[i].tmdbId);
  late final _seriesTmdb = HashIndex(series.length, (i) => series[i].tmdbId);

  List<int> moviesAt(String id) =>
      _movieIds.where(id.hashCode, (i) => movies[i].id == id);

  List<int> seriesAt(String id) =>
      _seriesIds.where(id.hashCode, (i) => series[i].id == id);

  Movie? movieById(String? id) {
    if (id == null) return null;
    final i = _movieIds.last(id.hashCode, (i) => movies[i].id == id);
    return i == null ? null : movies[i];
  }

  Series? seriesById(String? id) {
    if (id == null) return null;
    final i = _seriesIds.last(id.hashCode, (i) => series[i].id == id);
    return i == null ? null : series[i];
  }

  /// Altri titoli della stessa categoria: quelli che la lista mette dopo
  /// (poi si riparte dall'inizio), così ogni scheda ne propone di diversi.
  List<Movie> moviesNear(Movie m, {int max = 20}) =>
      _near(movies, moviesAt(m.id).firstOrNull ?? 0, m, (x) => x.group, max);
  List<Series> seriesNear(Series s, {int max = 20}) =>
      _near(series, seriesAt(s.id).firstOrNull ?? 0, s, (x) => x.group, max);

  static List<T> _near<T>(
    List<T> all,
    int at,
    T of,
    String Function(T) group,
    int max,
  ) {
    final g = group(of);
    final out = <T>[];
    if (g.isEmpty) return out;
    for (var k = 1; k < all.length && out.length < max; k++) {
      final x = all[(at + k) % all.length];
      if (group(x) == g) out.add(x);
    }
    return out;
  }

  Movie? movieByTmdb(int id) {
    final i = _movieTmdb.last(id, (i) => movies[i].tmdbId == id);
    return i == null ? null : movies[i];
  }

  Series? seriesByTmdb(int id) {
    final i = _seriesTmdb.last(id, (i) => series[i].tmdbId == id);
    return i == null ? null : series[i];
  }

  List<Movie> moviesTitled(String key) {
    if (key.isEmpty) return const [];
    final h = _keyHash(key);
    return [
      for (final i in _movieTitles.where(
        h,
        (i) => _movieHashes[i] == h && titleMatchKey(movies[i].title) == key,
      ))
        movies[i],
    ];
  }

  List<Series> seriesTitled(String key) {
    if (key.isEmpty) return const [];
    final h = _keyHash(key);
    return [
      for (final i in _seriesTitles.where(
        h,
        (i) => _seriesHashes[i] == h && titleMatchKey(series[i].title) == key,
      ))
        series[i],
    ];
  }

  List<Movie> searchMovies(List<String> words) => [
    for (final i in _movieLines.find(words)) movies[i],
  ];

  List<Series> searchSeries(List<String> words) => [
    for (final i in _seriesLines.find(words)) series[i],
  ];

  late final List<Movie> recentMovies = movies.any((m) => m.addedAt != 0)
      ? [
          for (final i in _newest(movieOrder(VodOrder.recent), _movieAdded))
            movies[i],
        ]
      : movies.reversed.take(_recent).toList();
  late final List<Series> recentSeries = series.any((s) => s.addedAt != 0)
      ? [
          for (final i in _newest(seriesOrder(VodOrder.recent), _seriesAdded))
            series[i],
        ]
      : series.reversed.take(_recent).toList();

  late final List<(String, List<Movie>)> movieGroups = _groups();

  final _movieOrders = <VodOrder, Uint32List>{};
  final _seriesOrders = <VodOrder, Uint32List>{};

  Uint32List movieOrder(VodOrder by) => _movieOrders[by] ??= _order(
    by,
    movies.length,
    added: _movieAdded,
    title: (i) => movies[i].title,
    year: (i) => movies[i].year,
    rating: (i) => movies[i].rating,
  );

  Uint32List seriesOrder(VodOrder by) => _seriesOrders[by] ??= _order(
    by,
    series.length,
    added: _seriesAdded,
    title: (i) => series[i].title,
    year: (i) => series[i].year,
    rating: (i) => series[i].rating,
  );

  void warm() {
    _movieLines;
    _seriesLines;
    _movieIds;
    _seriesIds;
    _movieTitles;
    _seriesTitles;
    _movieTmdb;
    _seriesTmdb;
    recentMovies;
    recentSeries;
    movieGroups;
    for (final by in VodOrder.values) {
      movieOrder(by);
      seriesOrder(by);
    }
  }

  void attach() => _known[movies] = this;

  static const _recent = 24;

  int _movieAdded(int i) => movies[i].addedAt;
  int _seriesAdded(int i) => series[i].addedAt;

  static List<int> _newest(Uint32List order, int Function(int) added) {
    if (order.length <= _recent) return _stable(order.toList(), added);
    final last = added(order[_recent - 1]);
    return _stable(
      order.takeWhile((i) => added(i) >= last).toList(),
      added,
    ).take(_recent).toList();
  }

  static List<int> _stable(List<int> list, int Function(int) added) =>
      list..sort((a, b) {
        final c = added(b).compareTo(added(a));
        return c != 0 ? c : a.compareTo(b);
      });

  List<(String, List<Movie>)> _groups() {
    final byGroup = <String, List<Movie>>{};
    for (final m in movies) {
      (byGroup[m.group] ??= []).add(m);
    }
    final groups = byGroup.entries.where((e) => e.value.length >= 6).toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    return [for (final e in groups.take(4)) (e.key, e.value.take(24).toList())];
  }

  void write(SnapshotWriter w) {
    w
      ..string(_movieLines.text)
      ..string(_seriesLines.text)
      ..words(_movieHashes)
      ..words(_seriesHashes);
    for (final by in VodOrder.values) {
      movieOrder(by).forEach(w.uint);
      seriesOrder(by).forEach(w.uint);
    }
  }

  void read(SnapshotReader r) {
    _movieText = SearchText(r.string());
    _seriesText = SearchText(r.string());
    _movieKeys = r.words(movies.length);
    _seriesKeys = r.words(series.length);
    Uint32List order(int n) {
      final out = Uint32List(n);
      for (var i = 0; i < n; i++) {
        out[i] = r.uint();
      }
      return out;
    }

    for (final by in VodOrder.values) {
      _movieOrders[by] = order(movies.length);
      _seriesOrders[by] = order(series.length);
    }
  }

  static Uint32List _order(
    VodOrder by,
    int n, {
    required int Function(int) added,
    required String Function(int) title,
    required int? Function(int) year,
    required String Function(int) rating,
  }) {
    final out = Uint32List(n);
    for (var i = 0; i < n; i++) {
      out[i] = i;
    }
    int Function(int, int) compare;
    switch (by) {
      case VodOrder.recent:
        final v = [for (var i = 0; i < n; i++) added(i)];
        compare = (a, b) {
          final c = v[b].compareTo(v[a]);
          return c != 0 ? c : b.compareTo(a);
        };
      case VodOrder.title:
        final v = [for (var i = 0; i < n; i++) title(i).toLowerCase()];
        compare = (a, b) {
          final c = v[a].compareTo(v[b]);
          return c != 0 ? c : a.compareTo(b);
        };
      case VodOrder.year:
        final v = [for (var i = 0; i < n; i++) year(i) ?? 0];
        compare = (a, b) {
          final c = v[b].compareTo(v[a]);
          return c != 0 ? c : a.compareTo(b);
        };
      case VodOrder.rating:
        final v = [
          for (var i = 0; i < n; i++)
            double.tryParse(rating(i).replaceAll(',', '.')) ?? 0.0,
        ];
        compare = (a, b) {
          final c = v[b].compareTo(v[a]);
          return c != 0 ? c : a.compareTo(b);
        };
    }
    return out..sort(compare);
  }
}
