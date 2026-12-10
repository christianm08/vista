import 'package:flutter_test/flutter_test.dart';
import 'package:vista/player/platform_player.dart';

void main() {
  test('player esterno: solo indirizzi di rete, mai opzioni o file', () {
    for (final ok in [
      'http://a.example/live/1.ts',
      'HTTPS://a.example/x.m3u8',
      'rtsp://a.example/s',
    ]) {
      expect(PlayerPlatform.isStreamUrl(ok), isTrue, reason: ok);
    }
    for (final bad in [
      '--extraintf=luaintf',
      '-I',
      'file:///C:/Windows/win.ini',
      'content://x/y',
      'http:relative',
      '',
    ]) {
      expect(PlayerPlatform.isStreamUrl(bad), isFalse, reason: bad);
    }
  });
}
