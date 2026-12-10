import 'package:flutter_test/flutter_test.dart';
import 'package:vista/data/source_store.dart';
import 'package:vista_resolver/vista_resolver.dart';

void main() {
  test('catalogo Xtream: codifica e lettura nell\'isolate', () async {
    const data = XtreamData(
      liveCategories: '[{"category_id":"1","category_name":"Italia"}]',
      live: '[{"name":"Rai 1","stream_id":1,"category_id":"1"}]',
      vodCategories: '[]',
      vod: '[{"name":"Vetro","stream_id":2}]',
      seriesCategories: '[]',
      series: '[]',
    );
    final cached = await SourceStore.isolateEncode(data);
    final catalog = await SourceStore.isolateXtream(
      cached,
      XtreamCredentials(
        server: 'http://p.example',
        username: 'u',
        password: 'p',
      ),
      'ts',
      const {},
    );
    expect(catalog.live.channels.single.name, 'Rai 1');
    expect(catalog.movies.single.title, 'Vetro');
  });
}
