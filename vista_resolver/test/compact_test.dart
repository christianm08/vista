import 'dart:convert';
import 'dart:math';

import 'package:test/test.dart';
import 'package:vista_resolver/vista_resolver.dart';

void main() {
  test('HashIndex trova tutti i doppioni, in ordine', () {
    final random = Random(3);
    final values = [for (var i = 0; i < 5000; i++) random.nextInt(2000)];
    final index = HashIndex(values.length, (i) => values[i]);
    for (var v = 0; v < 2100; v++) {
      final expected = [
        for (var i = 0; i < values.length; i++)
          if (values[i] == v) i,
      ];
      expect(index.where(v, (i) => values[i] == v), expected);
      expect(index.last(v, (i) => values[i] == v), expected.lastOrNull);
    }
    expect(HashIndex(0, (i) => i).where(1, (_) => true), isEmpty);
  });

  test('SearchText trova le stesse righe di una ricerca riga per riga', () {
    final random = Random(5);
    const parts = ['no', 'notte', 'il', 'lupo', 'a', 'mare', '19', ' '];
    final lines = [
      for (var i = 0; i < 3000; i++)
        [
          for (var k = random.nextInt(5); k > 0; k--)
            parts[random.nextInt(parts.length)],
        ].join(' '),
    ];
    final text = SearchText.of(lines);
    expect(text.length, lines.length);
    expect([for (var i = 0; i < lines.length; i++) text[i]], lines);
    for (final words in [
      ['notte'],
      ['il', 'lupo'],
      ['mare', 'no', '19'],
      ['a'],
      ['zz'],
      ['ott'],
    ]) {
      expect(text.find(words), [
        for (var i = 0; i < lines.length; i++)
          if (words.every(lines[i].contains)) i,
      ]);
    }
    expect(SearchText.of(const []).find(['a']), isEmpty);
  });

  Catalog catalog(String password) => Catalog(
    live: const ResolveResult([
      Channel(
        key: 'uno',
        number: 1,
        name: 'Uno è “qui”',
        monogram: 'U',
        group: '\u0001strano',
        streams: [
          ChannelStream(
            quality: Quality.hd,
            url: 'http://h.example/live/u/segreta9/1.ts',
            sourceName: '',
          ),
        ],
        sourceNames: ['Uno', 'UNO'],
      ),
    ], ResolveReport(entries: 1, channels: 1, merged: 0, epgUrl: '')),
    movies: [
      Movie(
        id: '1',
        title: 'Città 日本',
        url: 'http://h.example/movie/u/$password/1.mkv',
        poster: 'https://image.example/a/b/1.jpg',
        addedAt: 1700000000,
        tmdbId: 5,
      ),
      const Movie(id: '2', title: '', url: '', poster: 'https://x.example/'),
    ],
    series: const [
      Series(
        id: '9',
        title: 'Serie',
        poster: 'https://image.example/a/b/2.jpg',
        episodes: [
          Episode(
            id: '7',
            title: 'E',
            url: 'http://altro.example/x/7.mkv',
            season: 1,
            number: 2,
          ),
        ],
      ),
    ],
  );

  String text(Catalog c) => [
    for (final x in c.live.channels)
      '${x.name}|${x.group}|${x.streams.first.url}|${x.sourceNames}',
    for (final m in c.movies)
      '${m.id}|${m.title}|${m.url}|${m.poster}|${m.addedAt}|${m.tmdbId}',
    for (final s in c.series)
      '${s.title}|${s.poster}|${s.backdrop}|${s.addedAt}|'
          '${s.episodes.map((e) => '${e.withId('z').url}|${e.image}')}',
  ].join('\n');

  test('altri titoli: stessa categoria, da quello dopo in poi, mai lui', () {
    Movie m(int i, String group) =>
        Movie(id: '$i', title: 'Film $i', url: 'u$i', group: group);
    final all = [
      for (var i = 0; i < 6; i++) m(i, i.isEven ? 'Azione' : 'Altro'),
      m(6, ''),
    ];
    final vod = VodIndex(all, const []);
    expect([for (final x in vod.moviesNear(all[2])) x.id], ['4', '0']);
    expect([for (final x in vod.moviesNear(all[2], max: 1)) x.id], ['4']);
    expect(vod.moviesNear(all[6]), isEmpty, reason: 'senza categoria');
  });

  test('istantanea: stesso catalogo, senza la password', () {
    const prefixes = [
      'http://h.example/live/u/segreta9/',
      'http://h.example/movie/u/segreta9/',
    ];
    final c = catalog('segreta9');
    final w = SnapshotWriter(prefixes: prefixes);
    writeCatalog(w, c);
    final bytes = w.finish(secrets: ['segreta9'])!;
    expect(latin1.decode(bytes), isNot(contains('segreta9')));
    final back = readCatalog(SnapshotReader(bytes, prefixes: prefixes));
    expect(text(back), text(c));
    expect(back.movies.first.withId('p~1').url, c.movies.first.url);
    final index = VodIndex.of(back);
    expect(index.movieById('2')?.id, '2');
    expect(index.movieById('3'), isNull);
    expect(index.moviesAt('2'), [1]);
    expect(index.seriesById('9')?.title, 'Serie');
    expect(index.movieByTmdb(5)?.id, '1');
    expect(index.seriesTitled('serie').single.id, '9');
    expect(index.searchMovies(['citta']).single.id, '1');
    expect(
      () => SnapshotReader(bytes.sublist(0, bytes.length ~/ 2)),
      throwsA(anything),
    );
  });

  test('istantanea: la password fuori posto blocca il salvataggio', () {
    for (final secret in ['segreta9', '1234', 'a/b']) {
      final w = SnapshotWriter();
      writeCatalog(w, catalog(secret));
      expect(w.finish(secrets: [secret, 'segreta9']), isNull);
    }
    final w = SnapshotWriter(prefixes: const ['http://h.example/live/']);
    writeCatalog(w, catalog('x'));
    expect(w.finish(secrets: ['17000', '7']), isNotNull);
  });

  test('guida ridotta ai canali della lista: stessi risultati', () {
    final now = DateTime.utc(2026, 12, 23, 12);
    EpgProgramme at(int h, String t) => EpgProgramme(
      start: now.add(Duration(hours: h)),
      stop: now.add(Duration(hours: h + 1)),
      title: t,
    );
    final data = EpgData(
      programmes: {
        'Rai1.it': [at(-1, 'Prima'), at(0, 'Ora'), at(1, 'Dopo')],
        'altro': [at(0, 'Altro')],
      },
      names: {
        'Rai1.it': ['Rai 1'],
        'altro': ['Altro'],
      },
    );
    const c = Channel(
      key: 'rai 1',
      number: 1,
      name: 'Rai 1',
      monogram: 'R',
      group: '',
      streams: [],
      sourceNames: [],
    );
    final w = SnapshotWriter();
    writeEpgSource(w, data, EpgGuide.indexFor(data));
    final (small, index) = readEpgSource(
      SnapshotReader(w.finish()!),
      keys: EpgGuide.keysOf(c).toSet(),
    );
    final cut = EpgGuide([data]).only(EpgGuide.keysOf(c).toSet());
    for (final g in [
      EpgGuide([small], indexes: [index]),
      cut,
    ]) {
      expect(g.sources.single.programmes.keys, ['Rai1.it']);
      expect(g.isEmpty, isFalse);
      expect(g.sources.single.partial, isTrue);
      expect(g.nowOn(c, now: now)?.title, 'Ora');
      expect(g.upcoming(c, now: now).map((p) => p.title), ['Ora', 'Dopo']);
      expect(g.forChannel(c).first.start, now.add(const Duration(hours: -1)));
      g.prepare([EpgQuery.of(c)], now);
      expect(g.covers([c]), isTrue);
      expect(g.covers([c.copyWith(epgId: 'altro')]), isFalse);
    }
  });
}
