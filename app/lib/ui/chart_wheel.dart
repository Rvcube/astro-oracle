import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:astro_core/astro_core.dart';
import '../main.dart';

/// Planetary glyphs (Unicode astrological symbols, system fonts).
const Map<String, String> _glyphs = {
  'Sun': '☉',
  'Moon': '☽',
  'Mercury': '☿',
  'Venus': '♀',
  'Mars': '♂',
  'Jupiter': '♃',
  'Saturn': '♄',
  'Uranus': '♅',
  'Neptune': '♆',
  // PLUTO FORM TWO (U+2BD3) — user-requested Pluto glyph.
  'Pluto': '⯓',
  'Lilith': '⚸',
  'NodeN': '☊',
  'NodeS': '☋',
};

const List<String> _signGlyphs = [
  '♈', '♉', '♊', '♋', '♌', '♍', '♎', '♏', '♐', '♑', '♒', '♓',
];

const List<String> _houseNumerals = [
  'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII',
];

const Color kOverlay = Color(0xFF4FC3F7);

/// Wheel orientation: ASC at left (9 o'clock), longitudes increase
/// counter-clockwise (visual). Screen y is down, so visual CCW means
/// point = center + r*(cos a, -sin a).
Offset _point(double cx, double cy, double r, double visualAngleDeg) {
  final a = visualAngleDeg * math.pi / 180.0;
  return Offset(cx + r * math.cos(a), cy - r * math.sin(a));
}

/// One marker to place on the planet ring.
class _Marker {
  final String key;
  final double lon;
  final bool overlay;
  final String glyph;
  final double speed;
  _Marker(this.key, this.lon, this.overlay, this.glyph, this.speed);
}

/// An aspect to draw between two overlay/natal longitudes.
class OverlayAspect {
  final double aLon;
  final double bLon;
  final double angle;
  const OverlayAspect(this.aLon, this.bLon, this.angle);
}

class ChartWheelPainter extends CustomPainter {
  final Chart chart;
  final List<BodyPosition>? overlayBodies;
  final List<OverlayAspect>? overlayAspects;
  final List<double>? overlayHouses;
  final bool showBaseAspects;
  /// Additional display bodies (Lilith, nodes) not part of the core chart.
  final List<BodyPosition>? extraBodies;
  /// Body keys hidden from the wheel via the planets submenu.
  final Set<String> hidden;
  ChartWheelPainter(this.chart,
      {this.overlayBodies,
      this.overlayAspects,
      this.overlayHouses,
      this.showBaseAspects = true,
      this.extraBodies,
      this.hidden = const <String>{}});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.shortestSide / 2 - 4;
    final asc = chart.houses[0];
    double va(double lon) => 180 + (lon - asc);
    final ov = overlayBodies != null;
    // Slightly bigger glyphs on small screens (phones), where r is small.
    final glyphBoost = r < 210 ? 1.4 : 1.0;

    // Layout (fractions of r):
    //  single  : zodiac [0.90,1]; house band [0.68,0.90]; planets inside band.
    //  overlay : zodiac [0.90,1]; middle band (2nd chart houses+planets)
    //            [0.66,0.90]; inner circle (1st chart houses+planets):
    //            house band [0.48,0.66], planets deeper inside.
    final rZodOut = r;
    final rZodIn = r * 0.90;
    final rMidOut = rZodIn;
    final rMidIn = ov ? r * 0.66 : r * 0.68;
    final rInIn = ov ? r * 0.48 : rMidIn;

    final grid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = kMuted.withValues(alpha: 0.45);
    final bright = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = kAccent.withValues(alpha: 0.8);

    // Background disc
    canvas.drawCircle(
        Offset(cx, cy), r, Paint()..color = kCard.withValues(alpha: 0.55));

    // --- Zodiac ring (outer) ---
    for (var s = 0; s < 12; s++) {
      final a0 = va(30.0 * s);
      final a1 = va(30.0 * (s + 1));
      _arc(canvas, cx, cy, rZodIn, a0, a1, grid);
      _line(canvas, cx, cy, rZodIn, rZodOut, a0, grid);
      _text(canvas, _signGlyphs[s],
          _point(cx, cy, (rZodIn + rZodOut) / 2, (a0 + a1) / 2),
          size: r * 0.075, color: kText, center: true);
    }
    for (var d = 0; d < 360; d += 10) {
      _line(canvas, cx, cy, rZodIn, rZodIn + r * 0.025, va(d.toDouble()), grid);
    }
    _circle(canvas, cx, cy, rZodOut, bright);
    _circle(canvas, cx, cy, rZodIn, grid);

    // --- House bands ---
    // Main (single mode) or inner (overlay mode) band belongs to `chart`.
    final rHouseOut = ov ? rMidIn : rMidOut;
    final rHouseIn = ov ? rInIn : rMidIn;
    for (var i = 0; i < 12; i++) {
      _line(canvas, cx, cy, rHouseIn, rHouseOut, va(chart.houses[i]), grid);
    }
    _circle(canvas, cx, cy, rHouseIn, grid);
    for (final i in [0, 3, 6, 9]) {
      _line(canvas, cx, cy, rHouseIn, rHouseOut, va(chart.houses[i]), bright);
    }
    // Middle band (overlay mode): 2nd chart houses, thin cyan.
    if (ov && overlayHouses != null) {
      final cyan = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = kOverlay.withValues(alpha: 0.55);
      for (var i = 0; i < 12; i++) {
        _line(canvas, cx, cy, rMidIn, rMidOut, va(overlayHouses![i]), cyan);
      }
      _circle(canvas, cx, cy, rMidIn, cyan);
    }

    // House numerals near the cusps and the outer ("upper") corner of each
    // sector, de-overlapped; planets wander in the sector body below them.
    if (ov && overlayHouses != null) {
      _drawHouseNumerals(canvas, cx, cy, asc, overlayHouses!, rMidOut,
          rMidOut - r * 0.035, kOverlay, r * 0.032);
      _drawHouseNumerals(canvas, cx, cy, asc, chart.houses, rMidIn,
          (rHouseIn + rHouseOut) / 2, kMuted, r * 0.042);
    } else {
      _drawHouseNumerals(canvas, cx, cy, asc, chart.houses, rHouseOut,
          rHouseOut - r * 0.035, kMuted, r * 0.036);
    }

    // --- Planet glyphs: positions first (aspects connect glyph centres) ---
    final markers = <_Marker>[];
    for (final b in chart.bodies) {
      markers.add(_Marker(b.key, b.lon, false, _glyphWithRetro(b), b.speed));
    }
    if (ov) {
      for (final b in overlayBodies!) {
        markers.add(
            _Marker(b.key, b.lon, true, _glyphWithRetro(b), b.speed));
      }
    }
    for (final b in extraBodies ?? const <BodyPosition>[]) {
      markers.add(_Marker(b.key, b.lon, false, _glyphWithRetro(b), b.speed));
    }
    markers.sort((a, b) => a.lon.compareTo(b.lon));

    // Glyph levels: planets walk one level near the sector's inner/central
    // part; when glyphs would overlap, one of them steps outward.
    // Overlay mode: the first chart walks the INNER circle (near the centre,
    // inside its own house band), the second chart the outer band without
    // leader lines. Single mode: both in the outer band.
    const band = [0.77, 0.815, 0.855, 0.885];
    const innerBand = [0.335, 0.375, 0.415, 0.455];
    final levelsOv = band;
    final levelsBase = ov ? innerBand : band;
    const levelMinAng = [10.0, 12.0, 14.0, 16.0];
    final lastOv = List<double>.filled(levelsOv.length, -1e9);
    final lastBase = List<double>.filled(levelsBase.length, -1e9);
    final posByLon = <double, Offset>{}; // aspect anchor = dot on inner circle
    final glyphDraws = <_GlyphDraw>[];

    for (final m in markers) {
      if (hidden.contains(m.key)) continue;
      final vaM = va(m.lon);
      final levels = m.overlay ? levelsOv : levelsBase;
      final last = m.overlay ? lastOv : lastBase;
      var level = levels.length - 1;
      for (var l = 0; l < levels.length; l++) {
        final raw = (vaM - last[l] + 180) % 360 - 180;
        if (raw.abs() >= levelMinAng[l]) {
          level = l;
          break;
        }
      }
      last[level] = vaM;
      // Dot on the inner circle of this chart's house band: the exact
      // position; the glyph sits inside the sector body and is connected
      // to the dot by a leader line. Aspects are drawn from the dots.
      // In overlay mode the second chart gets NO dot and NO leader line:
      // its glyph floats in the outer band, aspects still anchor at the
      // shared inner circle.
      final dotR = rHouseIn;
      final dotP = _point(cx, cy, dotR, vaM);
      posByLon[m.lon] = dotP;
      final glyphP = _point(cx, cy, r * levels[level], vaM);
      if (!m.overlay) {
        canvas.drawLine(
            dotP,
            glyphP,
            Paint()
              ..strokeWidth = 0.8
              ..color = kAccent.withValues(alpha: 0.55));
        canvas.drawCircle(dotP, r * 0.011, Paint()..color = kAccent);
      }
      final gSize = r * 0.066 * glyphBoost;
      // halo so glyphs stay readable when crowded
      canvas.drawCircle(glyphP, gSize * 0.72,
          Paint()..color = kBg.withValues(alpha: 0.9));
      glyphDraws.add(
          _GlyphDraw(glyphP, m.glyph, gSize, m.overlay ? kOverlay : kText));
      // Motion status: R retrograde, S stationary, RS stationary retrograde.
      // Stationary window is narrow (0.005 deg/day) so S flashes only right
      // at the turn, like the ephemerides' "stationary" marks.
      final sp = m.speed;
      final mark =
          sp > 0.005 ? '' : (sp >= 0 ? 'S' : (sp > -0.005 ? 'RS' : 'R'));
      if (mark.isNotEmpty) {
        _text(
            canvas,
            mark,
            Offset(glyphP.dx + gSize * 0.50, glyphP.dy + gSize * 0.58),
            size: gSize * 0.42,
            color: (m.overlay ? kOverlay : kAccent)
                .withValues(alpha: 0.95));
      }
    }

    // --- Aspect lines between glyph centres ---
    Offset? posOf(double lon) => posByLon[lon];
    if (showBaseAspects) {
      for (final a in chart.aspects) {
        final pa = posOf(chart.bodies[a.a].lon);
        final pb = posOf(chart.bodies[a.b].lon);
        if (pa == null || pb == null) continue;
        final color = _aspectColor(a.angle);
        if (a.angle == 0) {
          _drawConjunction(canvas, cx, cy, r, pa, pb, a.orb, color);
        } else {
          canvas.drawLine(
              pa,
              pb,
              Paint()
                ..strokeWidth = 1.2
                ..color = color.withValues(alpha: 0.85));
          _drawAspectSymbol(canvas, cx, cy, r, pa, pb, a.angle, color);
        }
      }
    }
    if (overlayAspects != null) {
      // Cross aspects get the same nature colours and symbols as the natal
      // ones (green = harmonic, red = tense, purple = conjunction family).
      for (final a in overlayAspects!) {
        final pa = posOf(a.aLon);
        final pb = posOf(a.bLon);
        if (pa == null || pb == null) continue;
        final color = _aspectColor(a.angle);
        canvas.drawLine(
            pa,
            pb,
            Paint()
              ..strokeWidth = 1.1
              ..color = color.withValues(alpha: 0.75));
        _drawAspectSymbol(
            canvas, cx, cy, r, pa, pb, a.angle, color, symScale: 0.8);
      }
    }

    // --- Glyphs on top of the lines ---
    for (final g in glyphDraws) {
      _text(canvas, g.glyph, g.at, size: g.size, color: g.color, center: true);
    }
  }

  /// House numerals: angularly near each cusp ("toward the cusp, upper
  /// corner of the sector"), de-overlapped, with a halo.
  void _drawHouseNumerals(Canvas canvas, double cx, double cy, double asc,
      List<double> houses, double bandOut, double labelR, Color color,
      double textSize) {
    double va(double lon) => 180 + (lon - asc);
    final anchor = List<double>.generate(12, (i) => va(houses[i]) + 3.5);
    const minGap = 7.0;
    final order = [for (var i = 0; i < 12; i++) i]
      ..sort((a, b) => anchor[a].compareTo(anchor[b]));
    final placed = List<double>.filled(12, 0);
    var prev = anchor[order.first] - minGap - 1e-6;
    for (final i in order) {
      var a = anchor[i];
      while (a - prev < minGap) {
        a += minGap;
      }
      placed[i] = a;
      prev = a;
    }
    for (var i = 0; i < 12; i++) {
      final at = _point(cx, cy, labelR, placed[i]);
      canvas.drawCircle(
          at, textSize * 0.75, Paint()..color = kBg.withValues(alpha: 0.8));
      _text(canvas, _houseNumerals[i], at,
          size: textSize, color: color, center: true);
    }
  }

  /// Conjunction marker: a half circle whose ends sit exactly on the two
  /// planet dots (diameter = distance between them), bulging INWARDS into
  /// the aspect field; for near-exact conjunctions the same half circle is
  /// drawn with a minimum radius, anchored at the planet dot.
  void _drawConjunction(Canvas canvas, double cx, double cy, double r,
      Offset pa, Offset pb, double orb, Color color) {
    final mid = Offset((pa.dx + pb.dx) / 2, (pa.dy + pb.dy) / 2);
    final h = (pa - pb).distance / 2; // half distance = radius through dots
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = color;
    final minR = r * 0.03; // marker size for near-exact conjunctions
    final vaMid = _visualAngleOf(mid, cx, cy);
    if (h < minR) {
      // Near-exact conjunction: a full circle whose EDGE passes through the
      // conjunction point (the planet dot), bulging radially inwards.
      final ux = math.cos(vaMid * math.pi / 180.0);
      final uy = -math.sin(vaMid * math.pi / 180.0);
      final c = Offset(mid.dx - minR * ux, mid.dy - minR * uy);
      canvas.drawCircle(c, minR, paint);
      return;
    }
    // ends on the dots: arc from angle(M->A) to angle(M->B) via the side
    // facing the wheel centre (the aspect field).
    final aA = _visualAngleOf(pa, mid.dx, mid.dy);
    final aB = _visualAngleOf(pb, mid.dx, mid.dy);
    final vaC = _visualAngleOf(Offset(cx, cy), mid.dx, mid.dy);
    final ccw = ((vaC - aA + 360) % 360) <= 180;
    if (ccw) {
      _arcAt(canvas, mid, h, aA, aA + 180, paint);
    } else {
      _arcAt(canvas, mid, h, aB, aB + 180, paint);
    }
  }

  /// Symbol of a major aspect centred exactly on its chord midpoint.
  void _drawAspectSymbol(Canvas canvas, double cx, double cy, double r,
      Offset pa, Offset pb, double angle, Color color,
      {double symScale = 1.0}) {
    final syms = <double, String>{
      0: '☌',
      60: '⚹',
      90: '□',
      120: '△',
      180: '☍'
    };
    final s = syms[angle];
    if (s == null) return;
    final at = Offset((pa.dx + pb.dx) / 2, (pa.dy + pb.dy) / 2);
    canvas.drawCircle(at, r * 0.034 * symScale,
        Paint()..color = kBg.withValues(alpha: 0.85));
    _text(canvas, s, at, size: r * 0.045 * symScale, color: color, center: true);
  }

  /// Visual angle (CCW, 0 = right) of a screen point around the centre.
  double _visualAngleOf(Offset p, double cx, double cy) =>
      math.atan2(-(p.dy - cy), p.dx - cx) * 180 / math.pi;

  void _arcAt(Canvas canvas, Offset center, double radius, double a0,
      double a1, Paint p) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
        rect, -a1 * math.pi / 180.0, (a1 - a0) * math.pi / 180.0, false, p);
  }

  String _glyphWithRetro(BodyPosition b) {
    // Retrograde mark removed from glyphs by user request;
    // retrograde status is shown in the planet info sheet.
    return _glyphs[b.key] ?? b.key.substring(0, 1);
  }

  Color _aspectColor(double angle) {
    if (angle == 60 || angle == 120) return const Color(0xFF66BB6A);
    if (angle == 90 || angle == 180) return const Color(0xFFEF5350);
    return const Color(0xFFB39DDB); // conjunction / neutral
  }

  void _circle(Canvas c, double cx, double cy, double r, Paint p) =>
      c.drawCircle(Offset(cx, cy), r, p);

  void _line(Canvas c, double cx, double cy, double r0, double r1,
      double va0, Paint p) {
    c.drawLine(_point(cx, cy, r0, va0), _point(cx, cy, r1, va0), p);
  }

  void _arc(Canvas c, double cx, double cy, double r, double a0, double a1,
      Paint p) {
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    // convert visual CCW angle to canvas clockwise-from-+x: canvasAngle = -va
    c.drawArc(rect, -a1 * math.pi / 180.0, (a1 - a0) * math.pi / 180.0, false,
        p);
  }

  /// Bundled symbol fonts for astrological glyphs: user machines' system
  /// fonts often lack them, which renders crosses/notdef instead.
  /// Symbols1 = planets/zodiac/☍/⚹, Symbols2 = □/△/⯓.
  String? _familyFor(String s) {
    for (final r in s.runes) {
      if (r == 0x25A1 || r == 0x25B3 || r == 0x2BD3 || r == 0x2609)
        return 'AstroSymbols2';
      if (r >= 0x2600 && r <= 0x26FF) return 'AstroSymbols1';
    }
    return null;
  }

  /// Ink metrics of the bundled symbol glyphs, measured from the TTFs
  /// (em units, baseline-relative): [scale, inkLeft, inkRight,
  /// inkTopAboveBaseline, inkBottomBelowBaseline]. `scale` equalizes the
  /// visual (ink) height of every symbol, because fonts draw glyphs of
  /// very different sizes at the same fontSize (e.g. Mars vs Pluto).
  static const Map<int, List<double>> _glyphMetrics = {
    // Sun: U+2609 exists only in Symbols2 (Symbols1 has a tofu box there),
    // so it uses family AstroSymbols2 with metrics measured from Symbols2.
    0x2609: [0.9273, 0.05, 0.82, 0.738, 0.032], // ☉
    0x263D: [1.0259, 0.05, 0.51, 0.702, 0.006], // ☽
    0x263F: [0.8771, 0.05, 0.468, 0.762, 0.052], // ☿
    0x2640: [1.0884, 0.05, 0.468, 0.656, 0.0], // ♀
    0x2642: [1.3371, 0.05, 0.566, 0.534, 0.0], // ♂
    0x2643: [1.0113, 0.05, 0.628, 0.706, 0.0], // ♃
    0x2644: [0.9395, 0.05, 0.552, 0.76, 0.0], // ♄
    0x2645: [0.9835, 0.05, 0.718, 0.714, 0.012], // ♅
    0x2646: [0.942, 0.05, 0.762, 0.706, 0.052], // ♆
    0x260D: [1.0985, 0.06, 0.72, 0.704, -0.054], // ☍
    0x260C: [1.1442, 0.05, 0.544, 0.678, -0.054], // ☌
    0x26B9: [1.4571, 0.05, 0.586, 0.572, -0.082], // ⚹
    0x2648: [0.9835, 0.05, 0.88, 0.726, 0.0], // ♈
    0x2649: [0.942, 0.05, 0.82, 0.744, 0.014], // ♉
    0x264A: [0.8582, 0.05, 0.8, 0.766, 0.066], // ♊
    0x264B: [1.0, 0.05, 0.892, 0.714, 0.0], // ♋
    0x264C: [0.7628, 0.05, 0.712, 0.714, 0.222], // ♌
    0x264D: [0.7744, 0.05, 0.818, 0.714, 0.208], // ♍
    0x264E: [1.0259, 0.05, 0.888, 0.696, 0.0], // ♎
    0x264F: [0.7881, 0.05, 0.904, 0.714, 0.192], // ♏
    0x2650: [1.0378, 0.05, 0.74, 0.694, 0.006], // ♐
    0x2651: [0.7881, 0.05, 0.916, 0.714, 0.192], // ♑
    0x2652: [1.4055, 0.05, 0.89, 0.604, -0.096], // ♒
    0x2653: [0.9495, 0.05, 0.764, 0.752, 0.0], // ♓
    0x2BD3: [0.7516, 0.04, 0.936, 0.794, 0.156], // ⯓ Pluto form two
    0x25A1: [0.9754, 0.05, 0.784, 0.728, 0.004], // □
    0x25B3: [1.0229, 0.05, 0.856, 0.698, 0.0], // △
  };

  void _text(Canvas c, String s, Offset at,
      {required double size, required Color color, bool center = false}) {
    final family = _familyFor(s);
    final runes = s.runes.toList();
    final gm =
        (family != null && runes.length == 1) ? _glyphMetrics[runes.first] : null;
    final fs = gm != null ? size * gm[0] : size;
    final tp = TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(
                color: color,
                fontSize: fs,
                fontWeight: FontWeight.w600,
                fontFamily: family)),
        textDirection: TextDirection.ltr)
      ..layout();
    Offset off;
    if (center && gm != null) {
      // Centre on the glyph's ink box (not the font metrics box), so symbols
      // with descenders (♌ ♍ ♏ ♑ ⯓ ...) sit exactly on their point.
      final baseline = tp.computeLineMetrics().first.ascent;
      final inkTop = baseline - gm[3] * fs;
      final inkBottom = baseline + gm[4] * fs;
      off = Offset(at.dx - (gm[1] + gm[2]) / 2 * fs,
          at.dy - (inkTop + inkBottom) / 2);
    } else {
      off = center
          ? Offset(at.dx - tp.width / 2, at.dy - tp.height / 2)
          : at;
    }
    tp.paint(c, off);
  }

  @override
  bool shouldRepaint(ChartWheelPainter old) =>
      old.chart != chart ||
      old.overlayBodies != overlayBodies ||
      old.overlayAspects != overlayAspects ||
      old.overlayHouses != overlayHouses;
}

class ChartWheel extends StatefulWidget {
  final Chart chart;
  final List<BodyPosition>? overlayBodies;
  final List<OverlayAspect>? overlayAspects;
  final List<double>? overlayHouses;
  final void Function(Offset pos, Size size)? onTap;
  final void Function(double dx)? onHorizontalDrag;
  final void Function(double dy)? onVerticalDrag;
  final bool showBaseAspects;
  final List<BodyPosition>? extraBodies;
  final Set<String> hidden;
  const ChartWheel(
      {super.key,
      required this.chart,
      this.overlayBodies,
      this.overlayAspects,
      this.overlayHouses,
      this.onTap,
      this.onHorizontalDrag,
      this.onVerticalDrag,
      this.showBaseAspects = true,
      this.extraBodies,
      this.hidden = const <String>{}});

  @override
  State<ChartWheel> createState() => _ChartWheelState();
}

class _ChartWheelState extends State<ChartWheel> {
  double _zoom = 1.0;
  double _zoom0 = 1.0;
  bool _scaling = false;
  Offset _pan = Offset.zero;
  final Map<int, Offset> _ptr = {};
  double _dist0 = 0;
  Offset _centroid0 = Offset.zero;
  Offset _pan0 = Offset.zero;

  void _pinchStart() {
    if (_ptr.length != 2) return;
    final p = _ptr.values.toList();
    _zoom0 = _zoom;
    _dist0 = (p[0] - p[1]).distance;
    _centroid0 = (p[0] + p[1]) / 2.0;
    _pan0 = _pan;
    _scaling = true;
  }

  void _pinchMove() {
    if (_ptr.length < 2 || _dist0 <= 0) return;
    final p = _ptr.values.toList();
    final d = (p[0] - p[1]).distance;
    final centroid = (p[0] + p[1]) / 2.0;
    setState(() {
      _zoom = (_zoom0 * d / _dist0).clamp(0.5, 4.0);
      _pan = _pan0 + (centroid - _centroid0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) => Listener(
          onPointerSignal: (e) {
            if (e is! PointerScrollEvent) return;
            if (e.kind == PointerDeviceKind.trackpad) {
              // Desktop trackpad (incl. two-finger pinch): scale the wheel.
              setState(() => _zoom =
                  (_zoom * (1.0 - e.scrollDelta.dy * 0.01)).clamp(0.5, 4.0));
            } else if (widget.onVerticalDrag != null) {
              // Mouse wheel steps the selected time unit.
              widget.onVerticalDrag!(e.scrollDelta.dy * 0.08);
            }
          },
          onPointerDown: (e) {
            _ptr[e.pointer] = e.position;
            _pinchStart();
          },
          onPointerMove: (e) {
            if (_ptr.containsKey(e.pointer)) {
              _ptr[e.pointer] = e.position;
              _pinchMove();
            }
          },
          onPointerUp: (e) {
            _ptr.remove(e.pointer);
            if (_ptr.length < 2) _scaling = false;
          },
          onPointerCancel: (e) {
            _ptr.remove(e.pointer);
            if (_ptr.length < 2) _scaling = false;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              // Undo zoom/pan so taps map back to painter coordinates.
              final c = Offset(
                  constraints.maxWidth / 2, constraints.maxHeight / 2);
              widget.onTap?.call(
                  c + (d.localPosition - c - _pan) / _zoom, constraints.biggest);
            },
            onHorizontalDragUpdate: (d) {
              if (!_scaling) widget.onHorizontalDrag?.call(d.delta.dx);
            },
            onVerticalDragUpdate: (d) {
              if (!_scaling) widget.onVerticalDrag?.call(d.delta.dy);
            },
            child: Transform.translate(
              offset: _pan,
              child: Transform.scale(
                scale: _zoom,
                child: CustomPaint(
                    painter: ChartWheelPainter(widget.chart,
                        overlayBodies: widget.overlayBodies,
                        overlayAspects: widget.overlayAspects,
                        overlayHouses: widget.overlayHouses,
                        showBaseAspects: widget.showBaseAspects,
                        extraBodies: widget.extraBodies,
                        hidden: widget.hidden)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlyphDraw {
  final Offset at;
  final String glyph;
  final double size;
  final Color color;
  const _GlyphDraw(this.at, this.glyph, this.size, this.color);
}
