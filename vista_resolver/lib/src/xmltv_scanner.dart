import 'dart:convert';
import 'dart:typed_data';

import 'epg.dart';

const _lt = 0x3c, _gt = 0x3e, _slash = 0x2f, _bang = 0x21, _question = 0x3f;
const _maxElement = 1 << 20;
const _pastDescription = 200;
const _dq = 0x22, _sq = 0x27, _eq = 0x3d, _amp = 0x26;

enum _Field { name, title, subtitle, description, category }

class _Current {
  _Current(this.channel, this.start, this.stop);
  final String channel;
  final DateTime start;
  final DateTime stop;
  final text = List<String?>.filled(5, null);
}

class XmltvScanner {
  XmltvScanner(this.from, this.to, this.shift, this.names, this.oldest);

  final DateTime? from;
  final DateTime? to;
  final Duration shift;
  final Map<String, List<String>> names;
  final DateTime? Function(String id) oldest;

  final programmes = <String, List<EpgProgramme>>{};

  Uint8List _rest = Uint8List(0);
  String? _channel;
  _Current? _cur;
  _Field? _capture;
  final _text = StringBuffer();

  void add(List<int> chunk) {
    var b = _rest.isEmpty && chunk is Uint8List
        ? chunk
        : (Uint8List(_rest.length + chunk.length)
            ..setAll(0, _rest)
            ..setAll(_rest.length, chunk));
    var used = _scan(b);
    while (b.length - used > _maxElement) {
      final lt = b.indexOf(_lt, used);
      used = lt < 0 ? b.length : lt + 1;
      b = Uint8List.sublistView(b, used);
      used = _scan(b);
    }
    _rest = b.sublist(used);
  }

  EpgData close() {
    for (final list in programmes.values) {
      list.sort((a, b) => a.startMicros.compareTo(b.startMicros));
    }
    return EpgData(programmes: programmes, names: names);
  }

  int _scan(Uint8List b) {
    final n = b.length;
    var i = 0;
    while (true) {
      var lt = i;
      while (lt < n && b[lt] != _lt) {
        lt++;
      }
      if (lt + 1 >= n) return i;
      final c = b[lt + 1];
      int end;
      if (c == _bang) {
        if (n - lt < 9) return i;
        if (_at(b, lt + 2, '[CDATA[')) {
          end = _find(b, lt + 9, 0x5d, 0x5d);
          if (end < 0) return i;
          _flush(b, i, lt);
          if (_capture != null) {
            _text.write(
              utf8.decode(
                Uint8List.sublistView(b, lt + 9, end - 2),
                allowMalformed: true,
              ),
            );
          }
        } else if (b[lt + 2] == 0x2d && b[lt + 3] == 0x2d) {
          end = _find(b, lt + 4, 0x2d, 0x2d);
          if (end < 0) return i;
          _flush(b, i, lt);
        } else {
          end = lt + 2;
          var subset = false;
          while (end < n &&
              !(b[end] == _gt && (!subset || b[end - 1] == 0x5d))) {
            if (b[end] == 0x5b) subset = true;
            end++;
          }
          if (end >= n) return i;
          _flush(b, i, lt);
        }
      } else if (c == _question || c == _slash) {
        end = lt + 2;
        while (end < n && b[end] != _gt) {
          end++;
        }
        if (end >= n) return i;
        _flush(b, i, lt);
        if (c == _slash) _end(b, lt + 2, end);
      } else if (_nameStart(c)) {
        end = lt + 2;
        var quote = 0;
        while (end < n) {
          final x = b[end];
          if (quote != 0) {
            if (x == quote) quote = 0;
          } else if (x == _dq || x == _sq) {
            quote = x;
          } else if (x == _gt) {
            break;
          }
          end++;
        }
        if (end >= n) return i;
        _flush(b, i, lt);
        _start(b, lt + 1, end);
      } else {
        _flush(b, i, lt);
        if (_capture != null) _text.write('<');
        end = lt;
      }
      i = end + 1;
    }
  }

  static bool _nameStart(int c) =>
      (c | 0x20) >= 0x61 && (c | 0x20) <= 0x7a ||
      c == 0x5f ||
      c == 0x3a ||
      c >= 0x80;

  static bool _space(int c) => c == 0x20 || c >= 9 && c <= 13;

  static bool _at(Uint8List b, int i, String s) {
    if (i + s.length > b.length) return false;
    for (var k = 0; k < s.length; k++) {
      if (b[i + k] != s.codeUnitAt(k)) return false;
    }
    return true;
  }

  static bool _is(Uint8List b, int from, int to, String s) =>
      to - from == s.length && _at(b, from, s);
  static int _find(Uint8List b, int i, int x, int y) {
    for (var k = i + 2; k < b.length; k++) {
      if (b[k] == _gt && b[k - 1] == y && b[k - 2] == x) return k;
    }
    return -1;
  }

  void _flush(Uint8List b, int from, int to) {
    if (_capture != null && to > from) _text.write(_decode(b, from, to));
  }

  void _start(Uint8List b, int from, int to) {
    final closed = b[to - 1] == _slash;
    final end = closed ? to - 1 : to;
    var n = from;
    while (n < end && !_space(b[n])) {
      n++;
    }
    if (_is(b, from, n, 'programme')) {
      _cur = closed ? null : _programme(b, n, end);
    } else if (_is(b, from, n, 'channel')) {
      _channel = closed ? null : _attr(b, n, end, 'id');
    } else if (!closed) {
      if (_channel != null && _is(b, from, n, 'display-name')) {
        _begin(_Field.name);
      }
      if (_cur == null) return;
      if (_field(b, from, n) case final f?) _begin(f);
    }
  }

  static _Field? _field(Uint8List b, int from, int to) {
    if (_is(b, from, to, 'title')) return _Field.title;
    if (_is(b, from, to, 'desc')) return _Field.description;
    if (_is(b, from, to, 'category')) return _Field.category;
    if (_is(b, from, to, 'sub-title')) return _Field.subtitle;
    return null;
  }

  void _begin(_Field f) {
    _capture = f;
    _text.clear();
  }

  _Current? _programme(Uint8List b, int from, int end) {
    final start = _time(_attr(b, from, end, 'start'))?.add(shift);
    final stop = _time(_attr(b, from, end, 'stop'))?.add(shift);
    if (start == null) return null;
    final last = stop ?? start.add(const Duration(minutes: 30));
    if (to != null && !start.isBefore(to!)) return null;
    final channel = _attr(b, from, end, 'channel');
    if (channel.isEmpty) return null;
    final since = oldest(channel);
    if (since != null && !last.isAfter(since)) return null;
    return _Current(channel, start, last);
  }

  void _end(Uint8List b, int from, int to) {
    var end = to;
    while (end > from && _space(b[end - 1])) {
      end--;
    }
    final capture = _capture;
    _capture = null;
    if (_is(b, from, end, 'programme')) {
      _finish();
    } else if (_is(b, from, end, 'channel')) {
      _channel = null;
    } else if (capture == _Field.name) {
      final value = _text.toString().trim();
      if (_is(b, from, end, 'display-name') && value.isNotEmpty) {
        names.putIfAbsent(_channel!, () => []).add(value);
      }
    } else if (capture != null && _field(b, from, end) == capture) {
      _cur?.text[capture.index] ??= _text.toString().trim();
    }
  }

  void _finish() {
    final p = _cur;
    _cur = null;
    if (p == null) return;
    final title = p.text[_Field.title.index] ?? '';
    if (title.isEmpty) return;
    final about = p.text[_Field.description.index] ?? '';
    final past = from != null && !p.stop.isAfter(from!);
    programmes
        .putIfAbsent(p.channel, () => [])
        .add(
          EpgProgramme(
            start: p.start,
            stop: p.stop,
            title: title,
            subtitle: p.text[_Field.subtitle.index] ?? '',
            description: past && about.length > _pastDescription
                ? '${about.substring(0, _pastDescription)}…'
                : about,
            category: p.text[_Field.category.index] ?? '',
          ),
        );
  }

  static String _attr(Uint8List b, int from, int end, String name) {
    var i = from;
    while (true) {
      while (i < end && _space(b[i])) {
        i++;
      }
      if (i >= end) return '';
      final n = i;
      while (i < end && b[i] != _eq && !_space(b[i])) {
        i++;
      }
      final match = _is(b, n, i, name);
      while (i < end && _space(b[i])) {
        i++;
      }
      if (i >= end || b[i] != _eq) {
        if (match) return '';
        continue;
      }
      i++;
      while (i < end && _space(b[i])) {
        i++;
      }
      if (i >= end) return '';
      final q = b[i];
      final quoted = q == _dq || q == _sq;
      if (quoted) i++;
      final v = i;
      while (i < end && (quoted ? b[i] != q : !_space(b[i]))) {
        i++;
      }
      if (match) return _decode(b, v, i);
      if (quoted) i++;
    }
  }

  static String _decode(Uint8List b, int from, int to) {
    var plain = true;
    var amp = false;
    for (var i = from; i < to; i++) {
      final c = b[i];
      if (c >= 0x80) plain = false;
      if (c == _amp) amp = true;
    }
    final view = Uint8List.sublistView(b, from, to);
    final s = plain
        ? String.fromCharCodes(view)
        : utf8.decode(view, allowMalformed: true);
    return amp ? s.replaceAllMapped(_entity, _replace) : s;
  }

  static final _entity = RegExp(
    r'&(#[xX][0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos);',
  );

  static String _replace(Match m) {
    final e = m[1]!;
    switch (e) {
      case 'amp':
        return '&';
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'quot':
        return '"';
      case 'apos':
        return "'";
    }
    final hex = e[1] == 'x' || e[1] == 'X';
    final v = int.tryParse(e.substring(hex ? 2 : 1), radix: hex ? 16 : 10);
    return v == null || v > 0x10FFFF ? m[0]! : String.fromCharCode(v);
  }

  static DateTime? _time(String s) {
    if (s.length == 20 && s.codeUnitAt(14) == 0x20) {
      int two(int i) => (s.codeUnitAt(i) - 48) * 10 + s.codeUnitAt(i + 1) - 48;
      final sign = s.codeUnitAt(15);
      var ok = sign == 0x2b || sign == 0x2d;
      for (var i = 0; ok && i < 20; i++) {
        final c = s.codeUnitAt(i);
        if (i != 14 && i != 15 && (c < 48 || c > 57)) ok = false;
      }
      if (ok) {
        final minutes = two(16) * 60 + two(18);
        return DateTime.utc(
          two(0) * 100 + two(2),
          two(4),
          two(6),
          two(8),
          two(10) + (sign == 0x2b ? -minutes : minutes),
          two(12),
        );
      }
    }
    return parseXmltvTime(s);
  }
}
