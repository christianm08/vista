import 'dart:collection';

class Recent<K, V> {
  Recent(this.limit);

  final int limit;
  final _items = LinkedHashMap<K, V>();

  int get length => _items.length;

  V? operator [](K key) {
    final v = _items.remove(key);
    if (v != null) _items[key] = v;
    return v;
  }

  void operator []=(K key, V value) {
    _items
      ..remove(key)
      ..[key] = value;
    while (_items.length > limit) {
      _items.remove(_items.keys.first);
    }
  }

  void clear() => _items.clear();
}
