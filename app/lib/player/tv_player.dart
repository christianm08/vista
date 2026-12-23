import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

class TvPlayer extends PlatformPlayer {
  TvPlayer({
    required this.live,
    required this.native,
    required this.matchRate,
    required this.fallback,
  }) : super(configuration: const PlayerConfiguration()) {
    _listen();
    _open[_id] = this;
    completer.complete();
  }

  final bool live;
  final bool Function() native;
  final bool Function() matchRate;
  final Player Function() fallback;

  static const channel = MethodChannel('vista/tv_player');
  static final _open = <int, TvPlayer>{};
  static final _mpvOnly = <String>{};
  static int _ids = 0;

  final int _id = ++_ids;
  int _turn = 0;
  Media? _media;
  List<String> _audio = const [];
  List<String> _text = const [];
  final _subs = <StreamSubscription<dynamic>>[];
  bool _disposed = false;

  bool software = false;
  bool seekInCache = false;

  final mpv = ValueNotifier<Player?>(null);

  bool get isNative => mpv.value == null;

  static void _listen() => channel.setMethodCallHandler((call) async {
    if (call.method != 'event') return;
    final e = Map<String, dynamic>.from(call.arguments as Map);
    _open[e['id']]?._onEvent(e);
  });

  Future<T?> _invoke<T>(
    String method, [
    Map<String, Object?> args = const {},
  ]) => channel.invokeMethod<T>(method, {'id': _id, ...args});

  void setLanguages({required String audio, required String text}) {
    List<String> split(String s) => [
      for (final x in s.split(','))
        if (x.isNotEmpty) x,
    ];
    _audio = split(audio);
    _text = split(text);
  }

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    final media = switch (playable) {
      final Media m => m,
      final Playlist p => p.medias[p.index],
      _ => throw ArgumentError.value(playable),
    };
    final turn = ++_turn;
    _media = media;
    _setCompleted(false);
    _setPosition(media.start ?? Duration.zero);
    _setSize(null, null);
    _setBuffering(true);
    if (software ||
        !native() ||
        !_supported(media.uri) ||
        _mpvOnly.contains(media.uri)) {
      await _openMpv(media, turn, play: play);
    } else {
      await _openNative(media, turn, play: play);
    }
  }

  static bool _supported(String uri) =>
      uri.startsWith('/') ||
      const {
        'http',
        'https',
        'file',
        'content',
        'udp',
      }.contains(Uri.tryParse(uri)?.scheme.toLowerCase());

  Future<void> _openNative(Media media, int turn, {required bool play}) async {
    await _closeMpv();
    if (turn != _turn || _disposed) return;
    try {
      await _invoke<void>('open', {
        'turn': turn,
        'live': live,
        'url': media.uri,
        'headers': media.httpHeaders ?? const <String, String>{},
        'start': media.start?.inMilliseconds ?? 0,
        'play': play,
        'audio': _audio,
        'text': _text,
        'matchRate': matchRate(),
      });
    } on PlatformException {
      if (turn == _turn) await _openMpv(media, turn, play: play);
    } on MissingPluginException {
      if (turn == _turn) await _openMpv(media, turn, play: play);
    }
  }

  Future<void> _openMpv(Media media, int turn, {required bool play}) async {
    await _stopNative();
    if (turn != _turn || _disposed) return;
    final p = mpv.value ?? _createMpv();
    final n = p.platform;
    if (n is NativePlayer) {
      try {
        await n.waitForVideoControllerInitializationIfAttached;
        _hwdec ??= await n.getProperty('hwdec');
        await n.setProperty('hwdec', software ? 'no' : _hwdec!);
        await n.setProperty('alang', _audio.join(','));
        await n.setProperty('slang', _text.join(','));
        await n.setProperty('force-seekable', seekInCache ? 'yes' : 'no');
      } catch (_) {
        _hwdec = null;
      }
    }
    if (turn != _turn || _disposed || mpv.value != p) return;
    await p.open(media, play: play);
    if (state.rate != 1) await p.setRate(state.rate);
  }

  String? _hwdec;

  Player _createMpv() {
    final p = fallback();
    _hwdec = null;
    final s = p.stream;
    _subs
      ..add(s.playing.listen(_setPlaying))
      ..add(s.buffering.listen(_setBuffering))
      ..add(s.completed.listen(_setCompleted))
      ..add(s.position.listen(_setPosition))
      ..add(s.duration.listen(_setDuration))
      ..add(s.buffer.listen(_setBuffer))
      ..add(s.width.listen(_setWidth))
      ..add(s.height.listen(_setHeight))
      ..add(s.tracks.listen(_setTracks))
      ..add(s.track.listen(_setTrack))
      ..add(s.error.listen(_setError));
    mpv.value = p;
    return p;
  }

  Future<void> _closeMpv() async {
    final p = mpv.value;
    if (p == null) return;
    mpv.value = null;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    await p.dispose();
  }

  Future<void> _stopNative() async {
    try {
      await _invoke<void>('stop');
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  void _onEvent(Map<String, dynamic> e) {
    if (_disposed || !isNative || e['turn'] != _turn) return;
    switch (e['event']) {
      case 'state':
        _setPlaying(e['playing'] == true);
        _setBuffering(e['buffering'] == true);
      case 'position':
        final length = Duration(milliseconds: _int(e['duration']));
        if (length > Duration.zero) _setDuration(length);
        _setBuffer(Duration(milliseconds: _int(e['buffered'])));
        if (e['ready'] == true) {
          _setPosition(Duration(milliseconds: _int(e['position'])));
        }
      case 'size':
        _setSize(_int(e['width']), _int(e['height']));
      case 'completed':
        _setCompleted(true);
      case 'tracks':
        _onTracks(e['tracks'] as List);
      case 'error':
        _onError(e);
    }
  }

  void _onError(Map<String, dynamic> e) {
    final media = _media;
    if (media == null) return;
    final rendered = e['rendered'] == true;
    if (e['kind'] == 'format') {
      _mpvOnly.add(media.uri);
      final at = Duration(milliseconds: _int(e['position']));
      unawaited(
        _openMpv(
          live || at <= Duration.zero
              ? media
              : Media(media.uri, httpHeaders: media.httpHeaders, start: at),
          _turn,
          play: true,
        ),
      );
      return;
    }
    _setPlaying(false);
    rendered ? _setCompleted(true) : _setError('${e['code']}');
  }

  void _onTracks(List<Object?> list) {
    final video = <VideoTrack>[VideoTrack.auto(), VideoTrack.no()];
    final audio = <AudioTrack>[AudioTrack.auto(), AudioTrack.no()];
    final text = <SubtitleTrack>[SubtitleTrack.auto(), SubtitleTrack.no()];
    var current = Track(
      video: VideoTrack.auto(),
      audio: AudioTrack.auto(),
      subtitle: SubtitleTrack.no(),
    );
    for (final x in list) {
      final t = Map<String, dynamic>.from(x! as Map);
      final id = t['id'] as String;
      final label = t['label'] as String?;
      final language = t['language'] as String?;
      final codec = t['codec'] as String?;
      final on = t['selected'] == true;
      switch (t['type']) {
        case 'video':
          final v = VideoTrack(
            id,
            label,
            language,
            codec: codec,
            w: t['width'] as int?,
            h: t['height'] as int?,
            bitrate: t['bitrate'] as int?,
          );
          video.add(v);
          if (on && t['forced'] == true) current = current.copyWith(video: v);
        case 'audio':
          final n = t['channels'] as int?;
          final a = AudioTrack(
            id,
            label,
            language,
            codec: codec,
            channels: switch (n) {
              null => null,
              1 => 'Mono',
              2 => 'Stereo',
              _ => '$n canali',
            },
          );
          audio.add(a);
          if (on) current = current.copyWith(audio: a);
        case 'text':
          final s = SubtitleTrack(id, label, language, codec: codec);
          text.add(s);
          if (on) current = current.copyWith(subtitle: s);
      }
    }
    _setTracks(Tracks(video: video, audio: audio, subtitle: text));
    _setTrack(current);
  }

  static int _int(Object? v) => v is num ? v.toInt() : 0;

  void _setPlaying(bool v) {
    if (_disposed) return;
    state = state.copyWith(playing: v);
    playingController.add(v);
  }

  void _setBuffering(bool v) {
    if (_disposed) return;
    state = state.copyWith(buffering: v);
    bufferingController.add(v);
  }

  void _setCompleted(bool v) {
    if (_disposed) return;
    state = state.copyWith(completed: v);
    completedController.add(v);
  }

  void _setPosition(Duration v) {
    if (_disposed) return;
    state = state.copyWith(position: v);
    positionController.add(v);
  }

  void _setDuration(Duration v) {
    if (_disposed) return;
    state = state.copyWith(duration: v);
    durationController.add(v);
  }

  void _setBuffer(Duration v) {
    if (_disposed) return;
    state = state.copyWith(buffer: v);
    bufferController.add(v);
  }

  void _setSize(int? w, int? h) {
    _setWidth(w);
    _setHeight(h);
  }

  void _setWidth(int? v) {
    if (_disposed) return;
    state = state.copyWith(width: v ?? 0);
    widthController.add(v);
  }

  void _setHeight(int? v) {
    if (_disposed) return;
    state = state.copyWith(height: v ?? 0);
    heightController.add(v);
  }

  void _setTracks(Tracks v) {
    if (_disposed) return;
    state = state.copyWith(tracks: v);
    tracksController.add(v);
  }

  void _setTrack(Track v) {
    if (_disposed) return;
    state = state.copyWith(track: v);
    trackController.add(v);
  }

  void _setError(String v) {
    if (!_disposed) errorController.add(v);
  }

  @override
  Future<void> stop() async {
    _turn++;
    _setPlaying(false);
    await _closeMpv();
    await _stopNative();
  }

  @override
  Future<void> play() async => isNative ? _invoke('play') : mpv.value!.play();

  @override
  Future<void> pause() async =>
      isNative ? _invoke('pause') : mpv.value!.pause();

  @override
  Future<void> playOrPause() => state.playing ? pause() : play();

  @override
  Future<void> seek(Duration duration) async {
    if (!isNative) return mpv.value!.seek(duration);
    _setPosition(duration);
    await _invoke<void>('seek', {'to': duration.inMilliseconds});
  }

  @override
  Future<void> setRate(double rate) async {
    state = state.copyWith(rate: rate);
    isNative
        ? await _invoke<void>('rate', {'rate': rate})
        : await mpv.value!.setRate(rate);
  }

  @override
  Future<void> setVolume(double volume) async {
    state = state.copyWith(volume: volume);
    isNative
        ? await _invoke<void>('volume', {'volume': volume / 100})
        : await mpv.value!.setVolume(volume);
  }

  Future<void> _select(String type, String id) =>
      _invoke<void>('track', {'type': type, 'track': id});

  @override
  Future<void> setVideoTrack(VideoTrack track) async =>
      isNative ? _select('video', track.id) : mpv.value!.setVideoTrack(track);

  @override
  Future<void> setAudioTrack(AudioTrack track) async =>
      isNative ? _select('audio', track.id) : mpv.value!.setAudioTrack(track);

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async =>
      isNative ? _select('text', track.id) : mpv.value!.setSubtitleTrack(track);

  Future<void> setPicture(String format) async {
    try {
      await _invoke<void>('picture', {'format': format});
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<bool> seekable() async => await _invoke<bool>('seekable') ?? false;

  Future<Map<String, Object?>> stats() async =>
      await channel.invokeMapMethod<String, Object?>('stats', {'id': _id}) ??
      const {};

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _turn++;
    _open.remove(_id);
    await _closeMpv();
    try {
      await _invoke<void>('dispose');
    } on PlatformException {
      debugPrint('tv_player: dispose');
    } on MissingPluginException {
      debugPrint('tv_player: dispose');
    }
    await super.dispose();
  }
}
