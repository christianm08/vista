import 'dart:ui';

import 'package:vista_resolver/vista_resolver.dart';

/// Sceglie quale flusso di un canale riprodurre.
///
/// In "Auto" parte dal migliore che lo schermo può mostrare ([maxRank]: su un
/// televisore 1080p il 4K costa il quadruplo da decodificare e copiare senza
/// che si veda la differenza) e, se uno si blocca o va in errore, passa al
/// successivo non ancora fallito, poi anche a quelli più alti.
class StreamPicker {
  StreamPicker(this.streams, {int maxRank = 4})
    : assert(streams.isNotEmpty),
      _start = _firstWithin(streams, maxRank) {
    _index = _start;
  }

  final List<ChannelStream> streams;
  final Set<int> _failed = {};
  final int _start;
  int _index = 0;

  /// `true` finché l'utente non sceglie un flusso a mano.
  bool auto = true;

  int get index => _index;
  ChannelStream get current => streams[_index];
  bool get exhausted => _failed.length >= streams.length;

  // I flussi sono ordinati dal migliore: il primo entro il limite (Auto, di
  // qualità sconosciuta, vale 0 e ci sta sempre); se sono tutti sopra, il
  // più leggero, cioè l'ultimo.
  static int _firstWithin(List<ChannelStream> streams, int maxRank) {
    final i = streams.indexWhere((s) => s.quality.rank <= maxRank);
    return i < 0 ? streams.length - 1 : i;
  }

  /// Segna il flusso corrente come fallito e passa al prossimo disponibile.
  /// Restituisce `false` se non ce ne sono altri (o se la scelta è manuale).
  bool fail() {
    _failed.add(_index);
    if (!auto) return false;
    for (var step = 1; step <= streams.length; step++) {
      final j = (_index + step) % streams.length;
      if (!_failed.contains(j)) {
        _index = j;
        return true;
      }
    }
    return false;
  }

  /// Scelta manuale di un flusso.
  void select(int i) {
    auto = false;
    _index = i;
    _failed.remove(i);
  }

  /// Torna ad "Auto" ripartendo dal flusso migliore per lo schermo.
  void reset() {
    auto = true;
    _failed.clear();
    _index = _start;
  }
}

/// Qualità massima utile per lo schermo (lato corto): 4K solo su schermi 4K.
/// [smaller] scende di un gradino per i riquadri (Multiview, anteprima).
int screenMaxRank({bool smaller = false}) {
  final displays = PlatformDispatcher.instance.displays;
  if (displays.isEmpty) return Quality.uhd4k.rank;
  final size = displays.first.size;
  final short = size.width < size.height ? size.width : size.height;
  final rank = short >= 2160
      ? Quality.uhd4k.rank
      : short >= 1080
      ? Quality.fhd.rank
      : short >= 720
      ? Quality.hd.rank
      : Quality.sd.rank;
  return smaller && rank > Quality.sd.rank ? rank - 1 : rank;
}

/// Come [screenMaxRank], in pixel (`null` = nessun limite). Alcuni canali
/// dichiarano 1088 e 736 righe invece di 1080 e 720.
int? screenMaxHeight({bool smaller = false}) =>
    switch (screenMaxRank(smaller: smaller)) {
      4 => null,
      3 => 1088,
      2 => 736,
      _ => 576,
    };

/// Qualità reale dall'altezza del video decodificato.
String qualityFromHeight(int? height) {
  if (height == null || height <= 0) return '';
  if (height >= 2160) return '4K';
  if (height >= 1080) return 'FHD';
  if (height >= 720) return 'HD';
  return 'SD';
}
