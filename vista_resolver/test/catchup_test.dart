import 'dart:convert';

import 'package:test/test.dart';
import 'package:vista_resolver/vista_resolver.dart';

final _start = DateTime.utc(2026, 7, 10, 18, 30);
final _stop = DateTime.utc(2026, 7, 10, 20, 0);
final _now = DateTime.utc(2026, 7, 11, 18, 30);

String _url(Catchup? c, {Duration zone = Duration.zero}) =>
    c!.url(start: _start, stop: _stop, now: _now, zone: zone);

final _from = _start.millisecondsSinceEpoch ~/ 1000;
final _to = _stop.millisecondsSinceEpoch ~/ 1000;
final _at = _now.millisecondsSinceEpoch ~/ 1000;

M3uEntry _entry(String attrs, {String header = '', String url = 'http://s/c'}) =>
    parseM3u('#EXTM3U $header\n#EXTINF:-1 $attrs,Uno\n$url').entries.single;

Channel _channel({int days = 0, String tvgId = 'uno'}) => resolveChannels(
      M3uPlaylist(entries: [
        M3uEntry(
          name: 'Uno',
          url: 'http://s/1',
          tvgId: tvgId,
          catchup: days == 0 ? null : Catchup('http://s/{utc}', days),
        ),
      ]),
    ).channels.single;

String _xmltv(String id, List<int> days, {String title = 'P'}) => [
      '<tv>',
      for (final d in days)
        '<programme start="202607${'$d'.padLeft(2, '0')}100000 +0000" '
            'stop="202607${'$d'.padLeft(2, '0')}110000 +0000" channel="$id">'
            '<title>$title$d</title><desc>${'x' * 500}</desc></programme>',
      '</tv>',
    ].join();

Future<EpgData> _parse(String xml, {Map<String, DateTime> archive = const {}}) =>
    parseXmltv(Stream.value(utf8.encode(xml)),
        from: DateTime.utc(2026, 7, 10), archiveFrom: archive);

void main() {
  group('indirizzi M3U', () {
    test('default, append e shift', () {
      expect(
        _url(_entry(r'catchup="default" catchup-days="3" '
                r'catchup-source="http://a/x?utc=${start}&lutc=${timestamp}"')
            .catchup),
        'http://a/x?utc=$_from&lutc=$_at',
      );
      expect(
        _url(_entry('catchup="append" catchup-source="?s={utc}&e={utcend}"').catchup),
        'http://s/c?s=$_from&e=$_to',
      );
      expect(_url(_entry('catchup="shift"').catchup),
          'http://s/c?utc=$_from&lutc=$_at');
      expect(_url(_entry('catchup="shift"', url: 'http://s/c?t=1').catchup),
          'http://s/c?t=1&utc=$_from&lutc=$_at');
    });

    test('flussonic', () {
      expect(
        _url(_entry('catchup="flussonic"', url: 'http://s/uno/index.m3u8?token=a').catchup),
        'http://s/uno/index-$_from-5400.m3u8?token=a',
      );
      expect(_url(_entry('catchup="fs"', url: 'http://s/uno/mpegts').catchup),
          'http://s/uno/timeshift_abs-$_from.ts');
    });

    test('durata, scarto, data formattata; i segnaposto ignoti restano', () {
      const c = Catchup(
        r'http://a/{duration:60}/{offset}/{Y}{m}{d}{H}{M}{S}/${start:Y-m-d_H}/{boh}',
        1,
      );
      expect(_url(c, zone: const Duration(hours: 2)),
          'http://a/90/86400/20260710203000/2026-07-10_20/{boh}');
    });

    test('i giorni: dalla voce, dall\'intestazione, 0 vuol dire niente', () {
      expect(_entry('catchup="shift" catchup-days="7"').catchup!.days, 7);
      const header = 'catchup="shift" catchup-days="2"';
      expect(_entry('', header: header).catchup!.days, 2);
      expect(_entry('catchup-days="0"', header: header).catchup, isNull);
      expect(_entry('catchup="shift"').catchup!.days, greaterThan(0));
    });

    test('senza archivio o con un tipo sconosciuto non c\'è', () {
      expect(_entry('').catchup, isNull);
      expect(_entry('catchup="vod"').catchup, isNull);
      expect(_entry('catchup="default"').catchup, isNull);
    });
  });

  group('Xtream', () {
    test('indirizzo con l\'ora del server, anche con un percorso', () {
      expect(
        _url(Catchup.fromM3u('http://p.tv:80/live/mario/p%40ss/12.ts', type: 'xc'),
            zone: const Duration(hours: 2)),
        'http://p.tv:80/timeshift/mario/p%40ss/90/2026-07-10:20-30/12.ts',
      );
      expect(_url(Catchup.fromM3u('http://p.tv/x/live/u/p/12.m3u8', type: 'xc')),
          'http://p.tv/x/timeshift/u/p/90/2026-07-10:18-30/12.m3u8');
      expect(_url(Catchup.fromM3u('http://p.tv/u/p/12', type: 'xc')),
          'http://p.tv/timeshift/u/p/90/2026-07-10:18-30/12.ts');
    });

    test('tv_archive diventa l\'archivio del canale', () {
      final c = buildXtreamCatalog(
        XtreamData.fromJson({
          'live': jsonEncode([
            {'name': 'Uno', 'stream_id': 1, 'tv_archive': 1, 'tv_archive_duration': '3'},
            {'name': 'Due', 'stream_id': 2, 'tv_archive': 0, 'tv_archive_duration': 3},
          ]),
        }),
        XtreamCredentials(server: 'http://p.tv', username: 'u', password: 'p'),
      ).live.channels;
      expect([for (final x in c) x.archiveDays], [3, 0]);
    });

    test('fuso del server da time_now e timestamp_now', () async {
      Future<Duration?> offset(Object? server) async => (await XtreamClient(
            XtreamCredentials(server: 'http://p', username: 'u', password: 'p'),
            (_) async => jsonEncode({
              'user_info': {'auth': 1, 'status': 'Active'},
              'server_info': server,
            }),
          ).login())
              .utcOffset;
      expect(await offset({'timestamp_now': _at, 'time_now': '2026-07-11 20:30:07'}),
          const Duration(hours: 2));
      expect(await offset({'timestamp_now': '$_at', 'time_now': '2026-07-11 13:00:00'}),
          const Duration(hours: -5, minutes: -30));
      expect(await offset({'timestamp_now': _at}), isNull);
      expect(await offset(null), isNull);
    });
  });

  test('ogni flusso ha i suoi giorni: conta quello che copre il programma', () {
    ChannelStream stream(Quality q, int days) => ChannelStream(
        quality: q, url: 'u', sourceName: '', catchup: Catchup('x', days));
    final c = _channel().copyWith();
    expect(c.canReplay(_start, _now), isFalse);
    final hd = stream(Quality.hd, 1), sd = stream(Quality.sd, 7);
    final old = _now.subtract(const Duration(days: 5));
    expect([hd.canReplay(old, _now), sd.canReplay(old, _now)], [false, true]);
    expect(hd.canReplay(_now.add(const Duration(minutes: 1)), _now), isFalse);
  });

  group('guida passata', () {
    final archive = {
      for (final k in EpgGuide.keysOf(_channel(days: 3))) k: DateTime.utc(2026, 7, 7),
    };

    test('solo per i canali con archivio, con descrizioni corte', () async {
      final uno = await _parse(_xmltv('uno', [5, 8, 11]), archive: archive);
      expect([for (final p in uno.programmes['uno']!) p.title], ['P8', 'P11']);
      expect(uno.programmes['uno']!.first.description.length, lessThan(250));
      expect(uno.programmes['uno']!.last.description.length, 500);
      final due = await _parse(_xmltv('due', [5, 8, 11]), archive: archive);
      expect([for (final p in due.programmes['due']!) p.title], ['P11']);
    });

    test('i giorni che mancano alla prima guida vengono dalle altre', () async {
      final guide = EpgGuide([
        await _parse(_xmltv('uno', [11], title: 'A')),
        await _parse(_xmltv('uno', [8, 9, 11, 12], title: 'B'), archive: archive),
      ]);
      List<String> titles(Channel c) =>
          [for (final p in guide.forChannel(c, now: DateTime.utc(2026, 7, 11))) p.title];
      expect(titles(_channel(days: 3)), ['B8', 'B9', 'A11']);
    });

    test('senza archivio resta la prima guida', () async {
      final guide = EpgGuide([
        await _parse(_xmltv('uno', [11], title: 'A')),
        await _parse(_xmltv('uno', [10, 11], title: 'B')),
      ]);
      expect(
        [for (final p in guide.forChannel(_channel(), now: DateTime.utc(2026, 7, 11))) p.title],
        ['A11'],
      );
    });
  });
}
