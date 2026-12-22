// Dev helper: find dates with near-exact conjunctions for visual testing.
import 'package:astro_core/astro_core.dart';

void main() {
  final best = <String, double>{};
  for (var d = 0; d < 400; d++) {
    final dt = DateTime(2026, 12, 22).add(Duration(days: d));
    final input = ChartInput(dt.year, dt.month, dt.day, 12.0, 55.75, 37.62,
        '');
    final c = Chart.of(input);
    for (var i = 0; i < c.bodies.length; i++) {
      for (var j = i + 1; j < c.bodies.length; j++) {
        final dist = angularDistance(c.bodies[i].lon, c.bodies[j].lon);
        final key = '${c.bodies[i].key}-${c.bodies[j].key}';
        if (dist < (best[key] ?? 1e9)) {
          best[key] = dist;
        }
      }
    }
  }
  best.forEach((k, v) {
    if (v < 3) print('$k min-dist ${v.toStringAsFixed(3)}');
  });

  // Now scan hourly to find the tightest Sun-Mercury moment in 2027.
  double bestDist = 1e9;
  DateTime bestT = DateTime(2027);
  for (var h = 0; h < 365 * 24; h++) {
    final t = DateTime(2027).add(Duration(hours: h));
    final c =
        Chart.of(ChartInput(t.year, t.month, t.day, t.hour.toDouble(), 55.75, 37.62, ''));
    final sun = c.bodies.firstWhere((b) => b.key == 'Sun');
    final mer = c.bodies.firstWhere((b) => b.key == 'Mercury');
    final dist = angularDistance(sun.lon, mer.lon);
    if (dist < bestDist) {
      bestDist = dist;
      bestT = t;
    }
  }
  print('best Sun-Mercury: $bestT dist ${bestDist.toStringAsFixed(4)}');
}