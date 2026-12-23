import 'dart:typed_data';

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

  List<String>? _movieText;
  List<String>? _seriesText;
  List<String>? _movieKeys;
  List<String>? _seriesKeys;

  List<String> get movieText =>
      _movieText ??= [for (final m in movies) foldText(m.title)];
  List<String> get seriesText =>
      _seriesText ??= [for (final s in series) foldText(s.title)];
  List<String> get movieKeys =>
      _movieKeys ??= [for (final m in movies) titleMatchKey(m.title)];
  List<String> get seriesKeys =>
      _seriesKeys ??= [for (final s in series) titleMatchKey(s.title)];

  late final Map<String, Movie> moviesById = {for (final m in movies) m.id: m};
  late final Map<String, Series> seriesById = {for (final s in series) s.id: s};

  late final List<Movie> recentMovies = movies.any((m) => m.added != null)
      ? [
          for (final i in _newest(movieOrder(VodOrder.recent), _movieAdded))
            movies[i],
        ]
      : movies.reversed.take(_recent).toList();
  late final List<Series> recentSeries = series.any((s) => s.added != null)
      ? [
          for (final i in _newest(seriesOrder(VodOrder.recent), _seriesAdded))
            series[i],
        ]
      : series.reversed.take(_recent).toList();

  late final List<(String, List<Movie>)> movieGroups = _groups();

  late final Map<String, List<Movie>> moviesByTitle = _byKey(movies, movieKeys);
  late final Map<String, List<Series>> seriesByTitle = _byKey(
    series,
    seriesKeys,
  );
  late final Map<int, Movie> moviesByTmdb = {
    for (final m in movies)
      if (m.tmdbId case final id?) id: m,
  };
  late final Map<int, Series> seriesByTmdb = {
    for (final s in series)
      if (s.tmdbId case final id?) id: s,
  };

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
    movieText;
    seriesText;
    moviesById;
    seriesById;
    recentMovies;
    recentSeries;
    movieGroups;
    moviesByTitle;
    seriesByTitle;
    moviesByTmdb;
    seriesByTmdb;
    for (final by in VodOrder.values) {
      movieOrder(by);
      seriesOrder(by);
    }
  }

  void attach() => _known[movies] = this;

  static const _recent = 24;

  int _movieAdded(int i) => movies[i].added?.millisecondsSinceEpoch ?? _never;
  int _seriesAdded(int i) => series[i].added?.millisecondsSinceEpoch ?? _never;

  static final _never = DateTime(0).millisecondsSinceEpoch;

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

  static Map<String, List<T>> _byKey<T>(List<T> items, List<String> keys) {
    final out = <String, List<T>>{};
    for (var i = 0; i < items.length; i++) {
      (out[keys[i]] ??= []).add(items[i]);
    }
    return out;
  }

  void write(SnapshotWriter w) {
    for (final list in [movieText, seriesText, movieKeys, seriesKeys]) {
      w.uint(list.length);
      list.forEach(w.string);
    }
    for (final by in VodOrder.values) {
      movieOrder(by).forEach(w.uint);
      seriesOrder(by).forEach(w.uint);
    }
  }

  void read(SnapshotReader r) {
    _movieText = r.list(r.string);
    _seriesText = r.list(r.string);
    _movieKeys = r.list(r.string);
    _seriesKeys = r.list(r.string);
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
