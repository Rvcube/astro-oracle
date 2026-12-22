import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

/// One city entry: name, coordinates, standard UTC offset.
class City {
  final String name;
  final double lat;
  final double lon;
  final double tz;
  const City(this.name, this.lat, this.lon, this.tz);
}

/// City lookup: offline bundled list + online Nominatim search.
class CitySearch {
  static List<City>? _cache;

  static Future<List<City>> loadOffline() async {
    final cached = _cache;
    if (cached != null) return cached;
    final raw = await rootBundle.loadString('assets/cities.json');
    final list = (jsonDecode(raw) as List)
        .map((e) => City(
            e['n'] as String,
            (e['lat'] as num).toDouble(),
            (e['lon'] as num).toDouble(),
            (e['tz'] as num).toDouble()))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    _cache = list;
    return list;
  }

  /// Substring search over the offline list (case-insensitive).
  static List<City> searchOffline(List<City> all, String query) {
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return all;
    final starts = <City>[];
    final contains = <City>[];
    for (final c in all) {
      final n = c.name.toLowerCase();
      if (n.startsWith(q)) {
        starts.add(c);
      } else if (n.contains(q)) {
        contains.add(c);
      }
      if (starts.length >= 20 && contains.length >= 20) break;
    }
    return [...starts, ...contains].take(30).toList();
  }

  /// Online search via OpenStreetMap Nominatim (CORS-friendly).
  /// Time zone is estimated from longitude (round to nearest hour);
  /// user can adjust it in the form.
  static Future<List<City>> searchOnline(String query) async {
    final uri = Uri.parse('https://nominatim.openstreetmap.org/search'
        '?format=json&limit=10&q=${Uri.encodeComponent(query)}');
    final res = await http.get(uri,
        headers: {'User-Agent': 'astro-app/0.1 (personal astrology app)'});
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body) as List;
    return data
        .map((e) {
          final lat = double.parse(e['lat'] as String);
          final lon = double.parse(e['lon'] as String);
          final full = (e['display_name'] as String);
          final name = full.split(',').first.trim();
          return City(name, lat, lon, (lon / 15).roundToDouble());
        })
        .toList();
  }
}