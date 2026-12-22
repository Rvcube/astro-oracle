import 'dart:math' as math;
import 'astronomy.dart';

/// Aspect calculations.

class AspectDef {
  final String name;
  final double angle;
  final double orb; // default orb
  final bool major;
  const AspectDef(this.name, this.angle, this.orb, this.major);
}

const List<AspectDef> majorAspects = [
  AspectDef('Конъюнкция', 0, 8, true),
  AspectDef('Оппозиция', 180, 8, true),
  AspectDef('Трин', 120, 6, true),
  AspectDef('Квадрат', 90, 6, true),
  AspectDef('Секстиль', 60, 4, true),
];

const List<AspectDef> minorAspects = [
  AspectDef('Полусекстиль', 30, 1.5, false),
  AspectDef('Квинконс', 150, 2.5, false),
  AspectDef('Сесквиквадрат', 135, 2.0, false),
  AspectDef('Квинтиль', 72, 2.0, false),
];

class AspectHit {
  final int a; // index of first point
  final int b;
  final AspectDef def;
  final double orbUsed; // signed: + applying, - separating
  final bool applying;
  const AspectHit(this.a, this.b, this.def, this.orbUsed, this.applying);
}

/// Angular distance between two longitudes (0..180).
double angularDistance(double l1, double l2) {
  var d = (l1 - l2).abs() % 360.0;
  if (d > 180) d = 360 - d;
  return d;
}

/// All aspects between points (longitudes) with optional custom orb map.
/// Applies motion direction to determine applying/separating: if the second
/// point moves faster (eastward), aspect applies when distance shrinks.
/// Simplification: assume both move; caller may pass velocities (deg/day)
/// to refine. Here we compute orb sign from relative motion estimate
/// via `speedA`, `speedB` if provided.
List<AspectHit> findAspects(List<double> longitudes,
    {List<double>? speeds, List<AspectDef>? aspects, Map<String, double>? orbs}) {
  final defs = aspects ?? majorAspects;
  final hits = <AspectHit>[];
  for (var i = 0; i < longitudes.length; i++) {
    for (var j = i + 1; j < longitudes.length; j++) {
      final dist = angularDistance(longitudes[i], longitudes[j]);
      for (final d in defs) {
        final orb = orbs?[d.name] ?? d.orb;
        final delta = (dist - d.angle).abs();
        if (delta <= orb) {
          // Determine applying/separating.
          bool applying = true;
          if (speeds != null) {
            // Rate of change of distance.
            final rel = speeds[j] - speeds[i]; // rough
            // Distance currently = dist; if aspect angle < dist, distance
            // must shrink to exact => applying when d(dist)/dt < 0.
            final shrinking = (d.angle < dist) ? rel > 0 : rel < 0;
            // rel sign heuristic: if point j moves faster eastward, distance
            // to i changes by rel. Approximation ok for planets (Sun~1°/day).
            applying = shrinking;
          }
          hits.add(AspectHit(i, j, d, orb - delta, applying));
        }
      }
    }
  }
  return hits;
}

/// Zodiac helpers.
const List<String> signNamesRu = [
  'Овен', 'Телец', 'Близнецы', 'Рак', 'Лев', 'Дева',
  'Весы', 'Скорпион', 'Стрелец', 'Козерог', 'Водолей', 'Рыбы',
];

String formatDegree(double lon) {
  final l = norm360(lon);
  final sign = (l ~/ 30).floor();
  final within = l - sign * 30;
  final d = within.floor();
  final m = ((within - d) * 60).round();
  return '${d.toString().padLeft(2, '0')}° ${signNamesRu[sign].substring(0, 3)} ${m.toString().padLeft(2, '0')}′';
}