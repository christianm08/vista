import 'package:flutter_test/flutter_test.dart';
import 'package:vista/screens/vod_player_screen.dart';

void main() {
  final start = DateTime(2026, 12, 22, 20);
  final archive = VodArchive(
    start: start,
    length: const Duration(hours: 1),
    urlAt: (from) => '$from',
    liveUrl: '',
  );
  int point(
    Duration target, {
    required bool forward,
    required Duration aired,
  }) => archive
      .pointFor(target, forward: forward, now: start.add(aired))
      .inMinutes;

  test('il salto si arrotonda nella sua direzione', () {
    const done = Duration(hours: 5);
    const at = Duration(minutes: 10, seconds: 20);
    expect(point(at, forward: true, aired: done), 11);
    expect(point(at, forward: false, aired: done), 10);
  });

  test('non si va oltre la fine né oltre la diretta', () {
    const target = Duration(minutes: 59, seconds: 59);
    expect(point(target, forward: true, aired: const Duration(hours: 5)), 59);
    expect(
      point(target, forward: true, aired: const Duration(minutes: 20)),
      19,
    );
    expect(point(target, forward: true, aired: const Duration(seconds: 30)), 0);
  });
}
