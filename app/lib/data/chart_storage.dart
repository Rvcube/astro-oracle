import 'package:hive_ce_flutter/hive_flutter.dart';
import '../models/saved_chart.dart';

/// Persistence for saved charts (Hive box of JSON maps).
class ChartStorage {
  static late Box _box;

  static Future<void> open() async {
    _box = await Hive.openBox('charts');
  }

  static List<SavedChart> all() {
    final list = _box.toMap().values
        .map((v) => SavedChart.fromMap(Map<String, dynamic>.from(v as Map)))
        .toList();
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  static Future<void> save(SavedChart chart) => _box.put(chart.id, chart.toJson());

  static Future<void> delete(String id) => _box.delete(id);
}