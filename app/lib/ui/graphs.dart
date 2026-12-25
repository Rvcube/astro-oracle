import 'package:flutter/material.dart';
import 'package:astro_core/astro_core.dart';
import '../main.dart';

/// Color of a cross aspect by angle, same family as the wheel's.
Color graphAspectColor(double angle) {
  switch (angle.round()) {
    case 0:
      return const Color(0xFFBA68C8); // conjunction
    case 60:
      return const Color(0xFF66BB6A); // sextile
    case 90:
      return const Color(0xFFEF5350); // square
    case 120:
      return const Color(0xFF42A5F5); // trine
    default:
      return const Color(0xFFFFA726); // opposition
  }
}

class _GraphNode {
  final String label;
  final Offset pos;
  _GraphNode(this.label, this.pos);
}

/// Two columns of planets with colored cross-aspect lines.
class SynastryGraph extends StatelessWidget {
  final List<BodyPosition> left;
  final List<BodyPosition> right;
  final List<(int, int, double, double)> edges; // i1, i2, angle, orb
  const SynastryGraph(this.left, this.right, this.edges, {super.key});

  @override
  Widget build(BuildContext context) {
    final rows = left.length > right.length ? left.length : right.length;
    return LayoutBuilder(
      builder: (ctx, cons) {
        final w = cons.maxWidth;
        final h = (rows * 30 + 36).toDouble();
        return CustomPaint(
          size: Size(w, h),
          painter: _SynastryPainter(left, right, edges, w, h),
        );
      },
    );
  }
}

class _SynastryPainter extends CustomPainter {
  final List<BodyPosition> left;
  final List<BodyPosition> right;
  final List<(int, int, double, double)> edges;
  final double w, h;
  _SynastryPainter(this.left, this.right, this.edges, this.w, this.h);

  @override
  void paint(Canvas canvas, Size size) {
    final nL = left.length;
    final nR = right.length;
    Offset node(int i, int n, bool isLeft) {
      final y = 24.0 + (i + 0.5) * ((h - 48) / n);
      return Offset(isLeft ? 110 : w - 110, y);
    }

    // Edges first, under the nodes.
    for (final (i1, i2, angle, orb) in edges) {
      if (i1 >= nL || i2 >= nR) continue;
      final a = node(i1, nL, true);
      final b = node(i2, nR, false);
      final alpha = (0.9 - orb / 8.0 * 0.55).clamp(0.25, 0.9);
      final paint = Paint()
        ..strokeWidth = 1.4
        ..color = graphAspectColor(angle).withValues(alpha: alpha);
      canvas.drawLine(Offset(a.dx + 13, a.dy), Offset(b.dx - 13, b.dy), paint);
    }

    void nodeDot(Offset p, String label, bool isLeft) {
      canvas.drawCircle(
          p, 11, Paint()..color = kCard.withValues(alpha: 0.9));
      canvas.drawCircle(p, 11, Paint()..color = kAccent.withValues(alpha: 0.7)..style = PaintingStyle.stroke..strokeWidth = 1.2);
      final tp = TextPainter(
          text: TextSpan(
              text: label,
              style: const TextStyle(
                  color: kText, fontSize: 11, fontWeight: FontWeight.w500)),
          textDirection: TextDirection.ltr)
        ..layout();
      final at = isLeft
          ? Offset(p.dx - 18 - tp.width, p.dy - tp.height / 2)
          : Offset(p.dx + 18, p.dy - tp.height / 2);
      tp.paint(canvas, at);
    }

    for (var i = 0; i < nL; i++) {
      nodeDot(node(i, nL, true), left[i].nameRu, true);
    }
    for (var i = 0; i < nR; i++) {
      nodeDot(node(i, nR, false), right[i].nameRu, false);
    }
  }

  @override
  bool shouldRepaint(_SynastryPainter old) =>
      old.left != left || old.right != right || old.edges != edges;
}

/// One row per connected chain: nodes in a line, aspects as colored arcs.
class ChainsGraph extends StatelessWidget {
  final Chart chart;
  final List<List<int>> comps;
  final List<List<PlanetAspect>> adj;
  const ChainsGraph(this.chart, this.comps, this.adj, {super.key});

  @override
  Widget build(BuildContext context) {
    final rows = comps.length;
    return LayoutBuilder(
      builder: (ctx, cons) {
        final w = cons.maxWidth;
        final h = (rows * 74 + 16).toDouble();
        return CustomPaint(
          size: Size(w, h),
          painter: _ChainsPainter(chart, comps, adj, w, h),
        );
      },
    );
  }
}

class _ChainsPainter extends CustomPainter {
  final Chart chart;
  final List<List<int>> comps;
  final List<List<PlanetAspect>> adj;
  final double w, h;
  _ChainsPainter(this.chart, this.comps, this.adj, this.w, this.h);

  @override
  void paint(Canvas canvas, Size size) {
    for (var c = 0; c < comps.length; c++) {
      final comp = comps[c];
      final midY = 16.0 + c * 74 + 40;
      final n = comp.length;
      final span = w - 60;
      final double step = n > 1 ? span / (n - 1) : 0.0;
      final xs = <double>[
        for (var i = 0; i < n; i++) n == 1 ? w / 2 : 30 + i * step
      ];
      // Arcs between connected nodes above the row.
      for (var i = 0; i < n; i++) {
        for (final a in adj[comp[i]]) {
          final wIdx = comp.indexOf(a.a == comp[i] ? a.b : a.a);
          if (wIdx <= i) continue;
          final x1 = xs[i], x2 = xs[wIdx];
          final lift = 18.0 + (wIdx - i - 1) * 10.0;
          final path = Path()
            ..moveTo(x1, midY - 8)
            ..quadraticBezierTo((x1 + x2) / 2, midY - 8 - lift, x2, midY - 8);
          canvas.drawPath(
              path,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2
                ..color = graphAspectColor(a.angle)
                    .withValues(alpha: 0.8));
        }
      }
      for (var i = 0; i < n; i++) {
        final p = Offset(xs[i], midY);
        canvas.drawCircle(
            p, 12, Paint()..color = kCard.withValues(alpha: 0.9));
        canvas.drawCircle(
            p,
            12,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = kAccent.withValues(alpha: 0.7));
        final tp = TextPainter(
            text: TextSpan(
                text: chart.bodies[comp[i]].nameRu,
                style:
                    const TextStyle(color: kText, fontSize: 10)),
            textDirection: TextDirection.ltr)
          ..layout();
        tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy + 16));
      }
    }
  }

  @override
  bool shouldRepaint(_ChainsPainter old) =>
      old.chart != chart || old.comps != comps;
}