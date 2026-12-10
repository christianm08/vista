import 'package:vista_resolver/vista_resolver.dart';

void main() {
  final now = DateTime.now().toUtc();
  final programmes = <String, List<EpgProgramme>>{};
  final names = <String, List<String>>{};
  for (var i = 0; i < 5000; i++) {
    programmes['canale$i.it'] = [
      for (var k = 0; k < 40; k++)
        EpgProgramme(
          start: now.add(Duration(hours: k)),
          stop: now.add(Duration(hours: k + 1)),
          title: 'Programma $k',
        ),
    ];
    names['canale$i.it'] = ['Canale $i HD', 'IT: Canale $i'];
  }
  final data = EpgData(programmes: programmes, names: names);
  final sw = Stopwatch()..start();
  final guide = EpgGuide([data]);
  print('indice: ${sw.elapsedMilliseconds} ms');
  sw.reset();
  var n = 0;
  for (var i = 0; i < 5000; i++) {
    final c = Channel(
      key: 'canale $i hd',
      number: i,
      name: 'Canale $i HD',
      monogram: 'C',
      group: 'g',
      streams: const [],
      sourceNames: const [],
    );
    if (guide.nowOn(c) != null) n++;
  }
  print('5000 abbinamenti: ${sw.elapsedMilliseconds} ms ($n trovati)');
}
