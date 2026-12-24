import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vista/data/stream_recorder.dart';
import 'package:vista/player/hls.dart';

const _master = '''
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aac",LANGUAGE="ita",NAME="Italiano",DEFAULT=YES,URI="../ita/audio.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aac",LANGUAGE="V.O",NAME="Lingua Originale",URI="../eng/audio.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aac",LANGUAGE="fra",NAME="Francese"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="ac3",LANGUAGE="ita",NAME="Italiano",URI="../ac3/audio.m3u8"
#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",LANGUAGE="ita",NAME="Italiano",URI="../sub/ita.m3u8"
#EXT-X-MEDIA:TYPE=CLOSED-CAPTIONS,GROUP-ID="cc",NAME="CC",INSTREAM-ID="CC1"
#EXT-X-STREAM-INF:BANDWIDTH=2137033,RESOLUTION=1024x576,AUDIO="aac",SUBTITLES="sub"
576/chunklist.m3u8?a=1
#EXT-X-STREAM-INF:BANDWIDTH=6500000,RESOLUTION=1920x1080,AUDIO="ac3"
1080/chunklist.m3u8
#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=300000,URI="iframe.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=2793078,RESOLUTION=1024x576,AUDIO="aac",SUBTITLES="sub"
576b/chunklist.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=160000,CODECS="mp4a.40.2",AUDIO="aac"
audio/chunklist.m3u8
''';

void main() {
  test('una qualità per altezza, la più ricca; niente solo audio', () {
    expect(hlsQualities(_master).map((v) => (v.height, v.uri)), [
      (1080, '1080/chunklist.m3u8'),
      (576, '576b/chunklist.m3u8'),
    ]);
    expect(bestHlsVariant(hlsQualities(_master), maxHeight: 720)?.height, 576);
    expect(bestHlsVariant(hlsQualities(_master))?.height, 1080);
  });

  test('lista ridotta: una qualità, le sue lingue, indirizzi completi', () {
    final slim = slimHls(
      _master,
      Uri.parse('https://cdn.it/hls/rai1/lista.m3u8?token=x'),
      hlsQualities(_master).last,
    );
    expect(slim.split('\n'), [
      '#EXTM3U',
      '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aac",LANGUAGE="ita",NAME="Italiano",DEFAULT=YES,URI="https://cdn.it/hls/ita/audio.m3u8"',
      '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aac",LANGUAGE="V.O",NAME="Lingua Originale",URI="https://cdn.it/hls/eng/audio.m3u8"',
      '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aac",LANGUAGE="fra",NAME="Francese"',
      '#EXT-X-STREAM-INF:BANDWIDTH=2793078,RESOLUTION=1024x576,AUDIO="aac"',
      'https://cdn.it/hls/rai1/576b/chunklist.m3u8',
      '',
    ]);
  });

  test('si legge prima solo quello che può avere più qualità', () {
    for (final u in [
      'https://cdn.it/rai1/lista.m3u8?token=x',
      'http://mediapolis.rai.it/relinker/relinkerServlet.htm?cont=1',
      'http://pannello.tv/live/rai1/hd/index.m3u8',
    ]) {
      expect(mayBeHlsMaster(u), isTrue, reason: u);
    }
    for (final u in [
      'http://pannello.tv:8080/live/utente/password/123.m3u8',
      'http://pannello.tv/timeshift/utente/password/90/2026-12-24:20-30/123.m3u8',
      'http://pannello.tv:8080/utente/password/123',
      'http://pannello.tv/live/utente/password/123.ts',
      'https://cdn.it/film.mp4',
      r'C:\Video\lista.m3u8',
      'rtsp://cdn.it/lista.m3u8',
    ]) {
      expect(mayBeHlsMaster(u), isFalse, reason: u);
    }
  });

  test('scarica la lista: intestazioni, reindirizzamento, cookie', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seen = <String>[];
    server.listen((r) async {
      seen.add('${r.uri.path} ${r.headers.value('user-agent')}');
      switch (r.uri.path) {
        case '/lista.m3u8':
          await r.response.redirect(Uri.parse('/vera/lista.m3u8'));
          return;
        case '/vera/lista.m3u8':
          r.response.headers.add('set-cookie', 'gettone=abc; path=/');
          r.response.write(_master);
        case '/una.m3u8':
          r.response.write('#EXTM3U\n#EXTINF:6,\n1.ts\n');
        default:
          r.response.statusCode = 404;
      }
      await r.response.close();
    });
    final at = 'http://127.0.0.1:${server.port}';

    final list = await fetchHlsMaster('$at/lista.m3u8', {
      'User-Agent': 'Prova',
    }, 'libmpv');
    expect(list?.uri.toString(), '$at/vera/lista.m3u8');
    expect(list?.cookies, 'gettone=abc');
    expect(list?.text, _master);
    expect(seen, ['/lista.m3u8 Prova', '/vera/lista.m3u8 Prova']);

    seen.clear();
    expect(await fetchHlsMaster('$at/manca.m3u8', null, 'libmpv'), isNull);
    // Una qualità sola: la seconda volta non si chiede più.
    expect(await fetchHlsMaster('$at/una.m3u8', null, 'libmpv'), isNull);
    expect(await fetchHlsMaster('$at/una.m3u8', null, 'libmpv'), isNull);
    expect(seen, ['/manca.m3u8 libmpv', '/una.m3u8 libmpv']);
  });
}
