const _accented = 'àáâäãåèéêëìíîïòóôöõùúûüçñ';
const _plain = 'aaaaaaeeeeiiiiooooouuuucn';

String foldText(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    if ((r >= 0x61 && r <= 0x7a) || (r >= 0x30 && r <= 0x39)) {
      b.writeCharCode(r);
    } else {
      final i = r < 0xc0 ? -1 : _accented.indexOf(String.fromCharCode(r));
      b.write(i >= 0 ? _plain[i] : ' ');
    }
  }
  return b.toString();
}
