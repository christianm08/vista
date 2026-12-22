/// Impronta stabile di un testo (FNV-1a a 63 bit). Serve da identificativo per
/// gli indirizzi, che possono contenere credenziali e non vanno salvati.
String fingerprint(String s) {
  var h = 0xcbf29ce484222325;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return h.toUnsigned(63).toRadixString(16);
}
