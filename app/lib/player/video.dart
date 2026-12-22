import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../data/user_store.dart';

/// VideoController di Vista: uscita video standard di media_kit (`vo=gpu`).
///
/// Non usare `vo=mediacodec_embed` su Android: dal Flutter 3.29 il thread di
/// Dart e quello principale di Android sono unificati (non si può più
/// disattivare) e media_kit, impostando `vo` da Dart, aspetta mpv mentre mpv
/// aspetta il thread principale → blocco totale (ANR). Verificato il
/// 2026-11-10 con Flutter 3.47.9 e media_kit_video 2.0.1.
///
/// Gli emulatori Android 16 non creano il contesto OpenGL ES che serve a
/// `vo=gpu`: lì il video resta nero (sui dispositivi veri funziona). Per
/// vederlo in emulatore avviarlo con `-gpu swiftshader_indirect`.
VideoController vistaVideoController(Player player) {
  if (!kIsWeb && Platform.isAndroid) _fastRendering(player);
  return VideoController(player);
}

/// Su Android ogni fotogramma passa dalla GPU (`vo=gpu`): i filtri di qualità
/// di mpv (lanczos, dithering, scala in spazio lineare) fanno perdere
/// fotogrammi alle Mali delle box TV. Equivale al profilo `fast` di mpv.
const _fastProps = {
  'scale': 'bilinear',
  'dscale': 'bilinear',
  'cscale': 'bilinear',
  'dither': 'no',
  'correct-downscaling': 'no',
  'linear-downscaling': 'no',
  'sigmoid-upscaling': 'no',
  'hdr-compute-peak': 'no',
};

Future<void> _fastRendering(Player player) => _set(player, _fastProps);

/// Lingue preferite di audio e sottotitoli: da chiamare prima di aprire.
Future<void> preferLanguages(Player player, UserStore user) => _set(player, {
  'alang': user.audioLanguage.codes,
  'slang': user.subtitleLanguage.codes,
});

/// Permette i salti dentro quello che è già scaricato anche se il server non
/// li accetta: da chiamare prima di aprire.
Future<void> seekInCache(Player player) =>
    _set(player, const {'force-seekable': 'yes'});

/// Nel flusso aperto si può saltare a [to]. Se il server non lo permette, mpv
/// ci riesce lo stesso ma solo dentro quello che ha già scaricato.
Future<bool> canSeek(Player player, Duration to) async {
  final p = player.platform;
  if (p is! NativePlayer) return true;
  if (await p.getProperty('seekable') != 'yes') return false;
  if (await p.getProperty('partially-seekable') != 'yes') return true;
  final loaded = double.tryParse(await p.getProperty('demuxer-cache-time'));
  final back = player.state.position - to;
  return loaded != null &&
      to.inSeconds < loaded &&
      back < const Duration(seconds: 30);
}

Future<void> _set(Player player, Map<String, String> props) async {
  final p = player.platform;
  if (p is! NativePlayer) return;
  for (final e in props.entries) {
    try {
      await p.setProperty(e.key, e.value);
    } catch (_) {
      // Un'opzione che questo libmpv non conosce non deve fermare le altre.
    }
  }
}
