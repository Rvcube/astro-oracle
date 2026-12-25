import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:astro_core/astro_core.dart';
import '../main.dart';
import 'chart_wheel.dart';

const List<String> signsRu = [
  'Овен', 'Телец', 'Близнецы', 'Рак', 'Лев', 'Дева',
  'Весы', 'Скорпион', 'Стрелец', 'Козерог', 'Водолей', 'Рыбы',
];

String aspectNameRu(double angle) {
  final a = angle.round();
  switch (a) {
    case 0:
      return 'Конъюнкция';
    case 60:
      return 'Секстиль';
    case 90:
      return 'Квадрат';
    case 120:
      return 'Трин';
    case 180:
      return 'Оппозиция';
    case 30:
      return 'Полусекстиль';
    case 150:
      return 'Квинконс';
    case 135:
      return 'Сесквиквадрат';
    case 72:
      return 'Квинтиль';
    default:
      return '$a°';
  }
}

/// Info bottom sheet shared by the wheels.
void showInfoSheet(BuildContext context, String title,
    List<(String, String)> rows) {
  showModalBottomSheet(
    context: context,
    backgroundColor: kCard,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    color: kAccent,
                    fontSize: 18,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(r.$1, style: const TextStyle(color: kMuted)),
                    Text(r.$2,
                        style:
                            const TextStyle(color: kText, fontSize: 15)),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

double _distToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 == 0) return (p - a).distance;
  var t = ((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2;
  t = t.clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

/// Distance from a tap to the conjunction arc (same geometry as the
/// painter's inward-bulging marker): the half circle through the two dots
/// on the side facing the centre, or a minimum circle for near-exact ones.
double _distToConjArc(
    Offset pos, Offset pa, Offset pb, double r, double cx, double cy) {
  final mid = Offset((pa.dx + pb.dx) / 2, (pa.dy + pb.dy) / 2);
  final h = (pa - pb).distance / 2;
  final minR = r * 0.03;
  double ang(Offset q) =>
      math.atan2(-(q.dy - mid.dy), q.dx - mid.dx) * 180 / math.pi;
  final vaMid = math.atan2(-(mid.dy - cy), mid.dx - cx) * 180 / math.pi;
  if (h < minR) {
    final ux = math.cos(vaMid * math.pi / 180.0);
    final uy = -math.sin(vaMid * math.pi / 180.0);
    final c = Offset(mid.dx - minR * ux, mid.dy - minR * uy);
    return ((pos - c).distance - minR).abs();
  }
  final aA = ang(pa);
  final aB = ang(pb);
  final vaC = math.atan2(-(cy - mid.dy), cx - mid.dx) * 180 / math.pi;
  final ccw = ((vaC - aA + 360) % 360) <= 180;
  final a0 = ccw ? aA : aB;
  final rel = (ang(pos) - a0 + 360) % 360;
  if (rel > 180) return 1e9;
  return ((pos - mid).distance - h).abs();
}

/// Tap handler for a wheel: zodiac ring, planets (glyph or dot), aspect
/// lines, house sectors. Dots of both charts sit on the same inner circle
/// in overlay mode, so cross aspects are measured between those dots too.
void handleWheelTap({
  required Offset pos,
  required Size size,
  required BuildContext context,
  required Chart chart,
  List<BodyPosition>? ovBodies,
  List<OverlayAspect>? ovAspects,
  List<double>? ovHouses,
  bool baseAspects = true,
  List<BodyPosition>? extraBodies,
  Set<String> hidden = const <String>{},
}) {
  final cx = size.width / 2, cy = size.height / 2;
  final r = size.shortestSide / 2 - 4;
  final dx = pos.dx - cx, dy = pos.dy - cy;
  final dist = math.sqrt(dx * dx + dy * dy);
  if (dist > r) return;
  var va = math.atan2(-dy, dx) * 180 / math.pi;
  if (va < 0) va += 360;
  final asc = chart.houses[0];
  final lon = (asc + (va - 180)) % 360;
  final ov = ovBodies != null;
  // dots live on the inner circle of the first chart's band in both modes
  final dotR = r * (ov ? 0.48 : 0.68);

  Offset dotOf(double l) => _pointAt(cx, cy, dotR, 180 + (l - asc));

  if (dist > r * 0.90) {
    final s = (lon ~/ 30).toInt() % 12;
    showInfoSheet(context, 'Зодиак', [
      (signsRu[s], '${formatDegree(lon)}  (${signsRu[s]})'),
    ]);
    return;
  }

  double angDiff(double l) {
    var d = ((180 + l - asc) - va) % 360;
    if (d > 180) d -= 360;
    return d < 0 ? -d : d;
  }

  // Conjunction arcs take priority: their marker sits on the planet dot,
  // so the planet scan would otherwise swallow the tap.
  PlanetAspect? hitC;
  double bestC = math.max(6.0, r * 0.02);
  for (final a in baseAspects ? chart.aspects : const <PlanetAspect>[]) {
    if (a.angle != 0) continue;
    final d = _distToConjArc(pos, dotOf(chart.bodies[a.a].lon),
        dotOf(chart.bodies[a.b].lon), r, cx, cy);
    if (d < bestC) {
      bestC = d;
      hitC = a;
    }
  }
  if (hitC != null) {
    final a = hitC!;
    showInfoSheet(context, a.name, [
      ('планеты', '${chart.bodies[a.a].nameRu} — ${chart.bodies[a.b].nameRu}'),
      ('угол', '${a.angle.round()}°'),
      ('орб', '${a.orb.toStringAsFixed(1)}°'),
      ('фаза', a.applying ? 'соединяется' : 'расходится'),
    ]);
    return;
  }

  // Planets: glyph zones plus the dot ring itself.
  BodyPosition? hit;
  double best = 7;
  void scan(List<BodyPosition> list) {
    for (final b in list) {
      if (hidden.contains(b.key)) continue;
      final inner = dist > r * 0.20 && dist < r * 0.52;
      final outer = dist > r * 0.72 && dist < r * 0.90;
      final nearDot = (dist - dotR).abs() < r * 0.03;
      final inZone = ov
          ? (inner || outer)
          : dist > r * 0.62 && dist < r * 0.90;
      if (!inZone && !nearDot) continue;
      final d = angDiff(b.lon);
      if (d < best) {
        best = d;
        hit = b;
      }
    }
  }

  scan(chart.bodies);
  if (extraBodies != null) scan(extraBodies!);
  if (ov) scan(ovBodies!);
  if (hit != null) {
    showInfoSheet(context, hit!.nameRu, [
      ('долгота', hit!.formatted),
      ('движение', hit!.retrograde ? 'ретроградное' : 'прямое'),
      ('дом', '${hit!.house}'),
      ('скорость', '${hit!.speed.toStringAsFixed(3)}°/сут'),
      ('знак', signsRu[(hit!.lon ~/ 30).toInt() % 12]),
    ]);
    return;
  }

  // Aspects: tap near the line between two dots; conjunctions (arcs in the
  // aspect field) are hit-tested against their arc instead.
  final thr = math.max(8.0, r * 0.025);
  PlanetAspect? hitA;
  double bestA = thr;
  for (final a in baseAspects ? chart.aspects : const <PlanetAspect>[]) {
    final pa = dotOf(chart.bodies[a.a].lon);
    final pb = dotOf(chart.bodies[a.b].lon);
    final d = a.angle == 0
        ? _distToConjArc(pos, pa, pb, r, cx, cy)
        : _distToSegment(pos, pa, pb);
    if (d < bestA) {
      bestA = d;
      hitA = a;
    }
  }
  OverlayAspect? hitOA;
  if (ov && ovAspects != null) {
    for (final a in ovAspects!) {
      final pa = dotOf(a.aLon);
      final pb = dotOf(a.bLon);
      final d = a.angle == 0
          ? _distToConjArc(pos, pa, pb, r, cx, cy)
          : _distToSegment(pos, pa, pb);
      if (d < bestA) {
        bestA = d;
        hitOA = a;
        hitA = null;
      }
    }
  }
  if (hitA != null) {
    final a = hitA!;
    showInfoSheet(context, a.name, [
      ('планеты', '${chart.bodies[a.a].nameRu} — ${chart.bodies[a.b].nameRu}'),
      ('угол', '${a.angle.round()}°'),
      ('орб', '${a.orb.toStringAsFixed(1)}°'),
      ('фаза', a.applying ? 'соединяется' : 'расходится'),
    ]);
    return;
  }
  if (hitOA != null) {
    final a = hitOA!;
    String nameOf(List<BodyPosition> list, double l) {
      BodyPosition? b;
      double bd = 1e9;
      for (final x in list) {
        final d = angularDistance(x.lon, l);
        if (d < bd) {
          bd = d;
          b = x;
        }
      }
      return b?.nameRu ?? '';
    }

    showInfoSheet(context, aspectNameRu(a.angle), [
      ('планеты', '${nameOf(ovBodies!, a.aLon)} — ${nameOf(chart.bodies, a.bLon)}'),
      ('угол', '${a.angle.round()}°'),
    ]);
    return;
  }

  // House sectors.
  bool houseHit(List<double> cusps, String prefix) {
    for (var i = 0; i < 12; i++) {
      final c0 = (va - (180 + cusps[i] - asc)) % 360;
      final c1 = ((180 + cusps[(i + 1) % 12] - asc + (i == 11 ? 360 : 0)) -
              (180 + cusps[i] - asc)) %
          360;
      if (c0 >= 0 && c0 <= c1) {
        showInfoSheet(context, '$prefix ${i + 1}', [
          ('куспид', formatDegree(cusps[i])),
        ]);
        return true;
      }
    }
    return false;
  }

  if (ov &&
      ovHouses != null &&
      dist > r * 0.66 &&
      dist <= r * 0.90 &&
      houseHit(ovHouses, 'Дом 2, карта')) {
    return;
  }
  if (dist > r * (ov ? 0.48 : 0.68) &&
      dist <= r * 0.90 &&
      houseHit(chart.houses, 'Дом')) {
    return;
  }
}

Offset _pointAt(double cx, double cy, double r, double vaDeg) {
  final a = vaDeg * math.pi / 180;
  return Offset(cx + r * math.cos(a), cy - r * math.sin(a));
}
/// Rotation step units for swipe gestures (shared by detail and home).
enum WheelStepUnit { sec, min, hour, day, month, year }

const List<String> wheelStepLabels = ['Сек', 'Мин', 'Час', 'Дн', 'Мес', 'Год'];

double wheelUnitMinutes(WheelStepUnit u) => switch (u) {
      WheelStepUnit.sec => 1 / 60,
      WheelStepUnit.min => 1,
      WheelStepUnit.hour => 60,
      WheelStepUnit.day => 1440,
      WheelStepUnit.month => 43830, // average month
      WheelStepUnit.year => 525960,
    };
