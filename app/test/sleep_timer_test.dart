import 'package:flutter_test/flutter_test.dart';
import 'package:vista/player/sleep_timer.dart';

void main() {
  late int warned;
  late int slept;
  setUp(() {
    warned = slept = 0;
    SleepTimer.onWarning = () => warned++;
    SleepTimer.onSleep = () => slept++;
  });
  tearDown(SleepTimer.stop);

  testWidgets('avvisa un minuto prima, poi ferma il video', (tester) async {
    SleepTimer.start(15);
    expect(SleepTimer.at, isNotNull);
    await tester.pump(const Duration(minutes: 13, seconds: 59));
    expect((warned, slept), (0, 0));
    await tester.pump(const Duration(seconds: 1));
    expect((warned, slept), (1, 0));
    await tester.pump(SleepTimer.warning);
    expect((warned, slept), (1, 1));
    expect(SleepTimer.at, isNull);
    expect(SleepTimer.slept, isTrue);
  });

  testWidgets('"Continua a guardare" lo spegne; una scelta nuova lo rifà', (
    tester,
  ) async {
    SleepTimer.start(15);
    SleepTimer.start(30);
    await tester.pump(const Duration(minutes: 15));
    expect((warned, slept), (0, 0));
    await tester.pump(const Duration(minutes: 14));
    expect((warned, slept), (1, 0));
    SleepTimer.stop();
    await tester.pump(const Duration(hours: 1));
    expect((warned, slept), (1, 0));
    SleepTimer.start(0);
    expect(SleepTimer.at, isNull);
  });
}
