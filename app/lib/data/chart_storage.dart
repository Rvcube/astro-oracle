import 'package:hive_ce_flutter/hive_flutter.dart';
import '../models/saved_chart.dart';

/// Persistence for saved charts (Hive box of JSON maps).
class ChartStorage {
  static late Box _box;
  static late Box _stateBox;

  static Future<void> open() async {
    _box = await Hive.openBox('charts');
    _stateBox = await Hive.openBox('state');
  }

  static List<SavedChart> all() {
    final list = _box.toMap().values
        // Skip anything that is not a saved chart (defensive: the box may
        // hold foreign keys from older builds).
        .whereType<Map>()
        .where((m) => m.containsKey('id'))
        .map((v) => SavedChart.fromMap(Map<String, dynamic>.from(v as Map)))
        .toList();
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  static Future<void> save(SavedChart chart) => _box.put(chart.id, chart.toJson());

  static Future<void> delete(String id) => _box.delete(id);

  /// Free-form session state (home screen selections etc.).
  static Map<String, dynamic>? state(String key) {
    final v = _stateBox.get(key);
    return v == null ? null : Map<String, dynamic>.from(v as Map);
  }

  static Future<void> putState(String key, Map<String, dynamic> map) =>
      _stateBox.put(key, map);
}