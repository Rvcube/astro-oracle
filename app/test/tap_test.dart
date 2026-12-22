import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:astro_core/astro_core.dart';
import 'package:astro_app/ui/chart_wheel.dart';
import 'package:astro_app/ui/wheel_tap.dart';

void main() {
  testWidgets('tap on aspect line shows aspect sheet', (tester) async {
    final chart =
        Chart.of(ChartInput(2027, 1, 1, 18, 55.75, 37.62, 'Test'));
    PlanetAspect? asp;
    for (final a in chart.aspects) {
      if (a.angle != 0) {
        asp = a;
        break;
      }
    }
    expect(asp, isNotNull);
    final asc = chart.houses[0];

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) => Center(
              child: SizedBox(
                width: 700,
                height: 700,
                child: ChartWheel(
                  chart: chart,
                  onTap: (p, s) => handleWheelTap(
                      pos: p, size: s, context: context, chart: chart),
                ),
              ),
            )),
      ),
    ));
    await tester.pumpAndSettle();

    // geometry as the painter/handler sees it (actual laid-out size)
    final box = tester.getTopLeft(find.byType(ChartWheel));
    final real = tester.getSize(find.byType(ChartWheel));
    final rr = real.shortestSide / 2 - 4;
    Offset dotAt(double lon) {
      final a = (180 + (lon - asc)) * math.pi / 180;
      return Offset(real.width / 2 + rr * 0.68 * math.cos(a),
          real.height / 2 - rr * 0.68 * math.sin(a));
    }

    final pa = dotAt(chart.bodies[asp!.a].lon);
    final pb = dotAt(chart.bodies[asp.b].lon);
    final mid = Offset((pa.dx + pb.dx) / 2, (pa.dy + pb.dy) / 2);
    await tester.tapAt(box + mid);
    await tester.pumpAndSettle();

    // the handler opens the nearest aspect line at the tap point
    double segDist(Offset p, Offset a, Offset b) {
      final ab = b - a;
      final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
      var t = ((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2;
      t = t.clamp(0.0, 1.0);
      return (p - (a + ab * t)).distance;
    }

    String expected = '';
    double best = 1e9;
    for (final a in chart.aspects) {
      final d = segDist(
          mid, dotAt(chart.bodies[a.a].lon), dotAt(chart.bodies[a.b].lon));
      if (d < best) {
        best = d;
        expected = a.name;
      }
    }
    expect(find.text(expected), findsOneWidget);
  });
}