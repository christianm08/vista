import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:vista/player/tv_player.dart';

class _Mpv extends PlatformPlayer {
  _Mpv() : super(configuration: const PlayerConfiguration()) {
    completer.complete();
  }

  final opened = <Media>[];
  bool closed = false;
  double speed = 1;

  void emitHeight(int v) => heightController.add(v);

  @override
  Future<void> open(Playable playable, {bool play = true}) async =>
      opened.add(playable as Media);

  @override
  Future<void> setRate(double rate) async => speed = rate;

  @override
  Future<void> dispose() async {
    closed = true;
    await super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late List<_Mpv> fallbacks;
  late TvPlayer tv;
  late Player player;
  var native = true;
  var film = 0;

  Map<Object?, Object?> last(String method) =>
      calls.lastWhere((c) => c.method == method).arguments
          as Map<Object?, Object?>;
  int count(String method) => calls.where((c) => c.method == method).length;

  Future<void> send(String event, Map<String, Object?> values, {int? turn}) {
    final open = last('open');
    return messenger.handlePlatformMessage(
      TvPlayer.channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('event', {
          'id': open['id'],
          'turn': turn ?? open['turn'],
          'event': event,
          ...values,
        }),
      ),
      (_) {},
    );
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  void create({bool live = false}) {
    fallbacks = [];
    tv = TvPlayer(
      live: live,
      native: () => native,
      matchRate: () => true,
      fallback: () {
        final m = _Mpv();
        fallbacks.add(m);
        return Player(platformPlayer: m);
      },
    );
    player = Player(platformPlayer: tv);
  }

  setUp(() {
    native = true;
    film++;
    calls.clear();
    messenger.setMockMethodCallHandler(TvPlayer.channel, (call) async {
      calls.add(call);
      return call.method == 'seekable' ? true : null;
    });
    create();
  });

  test(
    'apre col player nativo, dal punto giusto e nella lingua scelta',
    () async {
      tv.setLanguages(audio: 'it,ita', text: '');
      await player.open(
        Media('http://h/$film', start: const Duration(minutes: 3)),
      );
      final open = last('open');
      expect(open['url'], 'http://h/$film');
      expect(open['start'], 180000);
      expect(open['audio'], ['it', 'ita']);
      expect(open['text'], isEmpty);
      expect(fallbacks, isEmpty);
      expect(await tv.seekable(), isTrue);
    },
  );

  test('stato, posizione, misure e tracce arrivano agli schermi', () async {
    await player.open(Media('http://h/$film'));
    final heights = <int?>[];
    player.stream.height.listen(heights.add);
    await send('state', {'playing': true, 'buffering': false});
    await send('size', {'width': 1920, 'height': 1080});
    await send('position', {
      'position': 5000,
      'duration': 60000,
      'buffered': 20000,
      'ready': true,
    });
    await send('tracks', {
      'tracks': [
        {'id': '0:0', 'type': 'video', 'height': 1080, 'selected': true},
        {'id': '1:0', 'type': 'audio', 'language': 'it', 'selected': true},
        {'id': '2:0', 'type': 'audio', 'language': 'en', 'selected': false},
        {'id': '3:0', 'type': 'text', 'language': 'it', 'selected': false},
      ],
    });
    await settle();
    expect(player.state.playing, isTrue);
    expect(player.state.buffering, isFalse);
    expect(player.state.position, const Duration(seconds: 5));
    expect(player.state.duration, const Duration(minutes: 1));
    expect(heights.last, 1080);
    expect(player.state.tracks.audio, hasLength(4));
    expect(player.state.track.audio.id, '1:0');
    expect(player.state.track.video.id, 'auto');
    expect(player.state.track.subtitle.id, 'no');
    await player.setAudioTrack(player.state.tracks.audio.last);
    expect(last('track')['track'], '2:0');
  });

  test('gli eventi del canale precedente si ignorano', () async {
    await player.open(Media('http://h/$film-a'));
    final before = last('open')['turn']! as int;
    await player.open(Media('http://h/$film-b'));
    await send('size', {'width': 1, 'height': 720}, turn: before);
    await send('error', {'kind': 'format', 'code': 'x'}, turn: before);
    await settle();
    expect(player.state.height, isNot(720));
    expect(fallbacks, isEmpty);
  });

  test('formato non supportato: passa a mpv dallo stesso punto', () async {
    await player.open(Media('http://h/$film', httpHeaders: {'A': 'b'}));
    await player.setRate(1.5);
    await send('error', {'kind': 'format', 'code': 'x', 'position': 90000});
    await settle();
    await settle();
    expect(count('stop'), 1);
    final media = fallbacks.single.opened.single;
    expect(media.uri, 'http://h/$film');
    expect(media.start, const Duration(seconds: 90));
    expect(media.httpHeaders, {'A': 'b'});
    expect(fallbacks.single.speed, 1.5);
    expect(tv.isNative, isFalse);
    fallbacks.single.emitHeight(576);
    await settle();
    expect(player.state.height, 576);
    await player.open(Media('http://h/$film'));
    expect(count('open'), 1);
    expect(fallbacks, hasLength(1));
    await player.open(Media('http://h/$film-altro'));
    expect(count('open'), 2);
    expect(fallbacks.single.closed, isTrue);
    expect(tv.isNative, isTrue);
  });

  test('rete: errore prima della prima immagine, fine dopo', () async {
    final errors = <String>[];
    final ends = <bool>[];
    await player.open(Media('http://h/$film'));
    await settle();
    player.stream.error.listen(errors.add);
    player.stream.completed.listen(ends.add);
    await send('error', {'kind': 'network', 'code': 'C', 'rendered': false});
    await settle();
    expect(errors, ['C']);
    expect(ends, isEmpty);
    await send('error', {'kind': 'network', 'code': 'C', 'rendered': true});
    await settle();
    expect(errors, hasLength(1));
    expect(ends, [true]);
    expect(fallbacks, isEmpty);
  });

  test('spento, in software o con protocolli diversi: subito mpv', () async {
    native = false;
    await player.open(Media('http://h/$film-1'));
    native = true;
    tv.software = true;
    await player.open(Media('http://h/$film-2'));
    tv.software = false;
    await player.open(Media('rtsp://h/$film-3'));
    expect(count('open'), 0);
    expect(fallbacks.single.opened, hasLength(3));
  });

  test('senza parte Android usa mpv; chiuso non risponde più', () async {
    messenger.setMockMethodCallHandler(TvPlayer.channel, (call) async {
      calls.add(call);
      throw PlatformException(code: 'x');
    });
    await player.open(Media('http://h/$film'));
    expect(fallbacks.single.opened, hasLength(1));
    await player.dispose();
    expect(fallbacks.single.closed, isTrue);
    await send('state', {'playing': true});
  });
}
