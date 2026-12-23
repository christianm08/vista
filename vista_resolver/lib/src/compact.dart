import 'dart:typed_data';

class HashIndex {
  HashIndex(int length, int? Function(int i) hashOf)
    : _slots = Uint32List(_sizeFor(length)) {
    final mask = _slots.length - 1;
    for (var i = 0; i < length; i++) {
      final h = hashOf(i);
      if (h == null) continue;
      var slot = _mix(h) & mask;
      while (_slots[slot] != 0) {
        slot = (slot + 1) & mask;
      }
      _slots[slot] = i + 1;
    }
  }

  final Uint32List _slots;

  static int _sizeFor(int length) {
    var size = 8;
    while (size * 3 < length * 4) {
      size *= 2;
    }
    return size;
  }

  static int _mix(int h) => ((h ^ (h >>> 15)) * 0x9e3779b1) >>> 7;

  List<int> where(int hash, bool Function(int i) test) {
    final mask = _slots.length - 1;
    final out = <int>[];
    for (
      var slot = _mix(hash) & mask;
      _slots[slot] != 0;
      slot = (slot + 1) & mask
    ) {
      final i = _slots[slot] - 1;
      if (test(i)) out.add(i);
    }
    return out;
  }

  int? last(int hash, bool Function(int i) test) {
    final found = where(hash, test);
    return found.isEmpty ? null : found.last;
  }
}

int stableHash(String s) {
  var h = 0x811c9dc5;
  for (var i = 0; i < s.length; i++) {
    h = ((h ^ s.codeUnitAt(i)) * 0x01000193) & 0xffffffff;
  }
  return h;
}

class SearchText {
  SearchText(this.text) : _ends = _endsOf(text);

  factory SearchText.of(Iterable<String> lines) {
    final b = StringBuffer();
    for (final l in lines) {
      b
        ..write(l)
        ..writeCharCode(_newline);
    }
    return SearchText(b.toString());
  }

  static const _newline = 0x0a;

  final String text;
  final Uint32List _ends;

  int get length => _ends.length;

  static Uint32List _endsOf(String text) {
    var n = 0;
    for (var i = 0; (i = text.indexOf('\n', i)) >= 0; i++) {
      n++;
    }
    final out = Uint32List(n);
    var at = 0;
    for (var i = 0; (i = text.indexOf('\n', i)) >= 0; i++) {
      out[at++] = i;
    }
    return out;
  }

  String operator [](int i) =>
      text.substring(i == 0 ? 0 : _ends[i - 1] + 1, _ends[i]);

  List<int> find(List<String> words) {
    if (words.isEmpty) return List.generate(length, (i) => i);
    final rare = words.reduce((a, b) => b.length > a.length ? b : a);
    final out = <int>[];
    var line = 0;
    for (var at = 0; line < length;) {
      at = text.indexOf(rare, at);
      if (at < 0) break;
      line = _lineAt(at, line);
      final all = this[line];
      if (words.every(all.contains)) out.add(line);
      at = _ends[line] + 1;
      line++;
    }
    return out;
  }

  int _lineAt(int at, int from) {
    var low = from;
    var high = _ends.length - 1;
    while (low < high) {
      final mid = (low + high) >> 1;
      _ends[mid] < at ? low = mid + 1 : high = mid;
    }
    return low;
  }
}
