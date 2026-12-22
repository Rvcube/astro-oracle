import 'dart:math' as math;
import 'astronomy.dart';

/// House systems. Cusps returned as ecliptic longitudes (degrees),
/// index 0 = 1st house cusp (ASC), index 3 = IC, index 6 = DSC, index 9 = MC.
///
/// Placidus implementation follows the classical construction as used by
/// Swiss Ephemeris (swehouse.c): intermediate cusps are found by iterating
/// the "pole height" so that the cusp's semi-arc fraction is 1/3 or 2/3.

const double _verySmall = 1e-10;

/// Oblique triangle solution: intersection of ecliptic with a great circle
/// of "pole height" f, given equator-intersection x (0..90). Returns 0..180.
double _asc2(double x, double f, double sine, double cose) {
  var ass = -math.tan(rad(f)) * sine + cose * math.cos(rad(x));
  if (ass.abs() < _verySmall) ass = 0;
  final sinx = math.sin(rad(x));
  double out;
  if (sinx.abs() < _verySmall) {
    out = ass < 0 ? -_verySmall : _verySmall;
  } else if (ass == 0) {
    out = sinx < 0 ? -90 : 90;
  } else {
    out = degOf(math.atan(sinx / ass));
  }
  if (out < 0) out += 180;
  return out;
}

/// Ecliptic longitude of the point where the great circle with pole height
/// f crosses the ecliptic, given its equator crossing at right ascension x1.
double _asc1(double x1, double f, double sine, double cose) {
  x1 = norm360(x1);
  final n = (x1 / 90).floor() + 1;
  if ((90 - f).abs() < _verySmall) return 180;
  if ((90 + f).abs() < _verySmall) return 0;
  double ass;
  if (n == 1) {
    ass = _asc2(x1, f, sine, cose);
  } else if (n == 2) {
    ass = 180 - _asc2(180 - x1, -f, sine, cose);
  } else if (n == 3) {
    ass = 180 + _asc2(x1 - 180, -f, sine, cose);
  } else {
    ass = 360 - _asc2(360 - x1, f, sine, cose);
  }
  ass = norm360(ass);
  if ((ass - 90).abs() < _verySmall) ass = 90;
  if ((ass - 180).abs() < _verySmall) ass = 180;
  if ((ass - 270).abs() < _verySmall) ass = 270;
  if ((ass - 360).abs() < _verySmall) ass = 0;
  return ass;
}

/// MC and ASC for given local sidereal time (RAMC), latitude, obliquity.
/// Returns [mc, asc].
List<double> angles(double lstDeg, double lat, double eps) {
  final th = norm360(lstDeg);
  final sine = math.sin(rad(eps)), cose = math.cos(rad(eps));
  double mc;
  if ((th - 90).abs() > _verySmall && (th - 270).abs() > _verySmall) {
    mc = degOf(math.atan(math.tan(rad(th)) / cose));
    if (th > 90 && th <= 270) mc = norm360(mc + 180);
  } else {
    mc = (th - 90).abs() <= _verySmall ? 90.0 : 270.0;
  }
  mc = norm360(mc);
  final asc = _asc1(th + 90, lat, sine, cose);
  return [mc, asc];
}

/// Porphyry: divide each quadrant's ecliptic arc between MC/ASC/IC/DSC
/// into three equal parts (also the polar-circle fallback for Placidus).
List<double> _porphyry(double mc, double asc) {
  final ic = norm360(mc + 180);
  final dsc = norm360(asc + 180);
  List<double> divide(double l1, double l2) {
    var span = norm360(l2 - l1);
    if (span > 180) span -= 360;
    return [norm360(l1 + span / 3.0), norm360(l1 + 2.0 * span / 3.0)];
  }

  final cusps = List<double>.filled(12, 0.0);
  cusps[0] = asc;
  cusps[9] = mc;
  cusps[3] = ic;
  cusps[6] = dsc;
  final q1 = divide(mc, asc); // 11, 12
  cusps[10] = q1[0];
  cusps[11] = q1[1];
  final q2 = divide(asc, ic); // 2, 3
  cusps[1] = q2[0];
  cusps[2] = q2[1];
  final q3 = divide(ic, dsc); // 5, 6
  cusps[4] = q3[0];
  cusps[5] = q3[1];
  final q4 = divide(dsc, mc); // 8, 9
  cusps[7] = q4[0];
  cusps[8] = q4[1];
  return cusps;
}

/// Placidus (koch=false) or Koch/Porphyry (koch=true) cusps.
List<double> placidusKoch(double lstDeg, double lat, double eps,
    {bool koch = false}) {
  final [mc, asc] = angles(lstDeg, lat, eps);
  if (koch) return _porphyry(mc, asc);

  final sine = math.sin(rad(eps)), cose = math.cos(rad(eps));
  final tane = math.tan(rad(eps));
  final tanfi = math.tan(rad(lat));

  // Within polar circle: Placidus undefined -> Porphyry.
  if (lat.abs() >= 90 - eps) return _porphyry(mc, asc);

  final a = degOf(math.asin(tanfi * tane));
  final fh1 = degOf(math.atan(math.sin(rad(a / 3)) / tane));
  final fh2 = degOf(math.atan(math.sin(rad(a * 2 / 3)) / tane));

  double placCusp(double rectasc, double fhInit, double den) {
    var cusp = _asc1(rectasc, fhInit, sine, cose);
    for (var i = 1; i <= 100; i++) {
      final tant = math.tan(rad(degOf(math.asin(sine * math.sin(rad(cusp))))));
      if (tant.abs() < _verySmall) {
        cusp = rectasc;
        break;
      }
      final asinDeg = degOf(math.asin(tanfi * tant));
      final f = degOf(math.atan(math.sin(rad(asinDeg / den)) / tant));
      final nxt = _asc1(rectasc, f, sine, cose);
      if (i > 1) {
        final d = (nxt - cusp) % 360.0;
        final dd = (d > 180 ? d - 360 : (d < -180 ? d + 360 : d)).abs();
        if (dd < 1.0 / 360000.0) break;
      }
      cusp = nxt;
    }
    return cusp;
  }

  final c11 = placCusp(norm360(30 + lstDeg), fh1, 3.0);
  final c12 = placCusp(norm360(60 + lstDeg), fh2, 1.5);
  final c2 = placCusp(norm360(120 + lstDeg), fh2, 1.5);
  final c3 = placCusp(norm360(150 + lstDeg), fh1, 3.0);

  final cusps = List<double>.filled(12, 0.0);
  cusps[0] = asc;
  cusps[1] = c2;
  cusps[2] = c3;
  cusps[3] = norm360(mc + 180);
  cusps[4] = norm360(c11 + 180);
  cusps[5] = norm360(c12 + 180);
  cusps[6] = norm360(asc + 180);
  cusps[7] = norm360(c2 + 180);
  cusps[8] = norm360(c3 + 180);
  cusps[9] = mc;
  cusps[10] = c11;
  cusps[11] = c12;
  return cusps;
}

/// Equal houses from ASC.
List<double> equalFromAsc(double asc) =>
    List.generate(12, (i) => norm360(asc + 30.0 * i));

/// Whole sign: cusps at sign boundaries starting from the sign containing ASC.
List<double> wholeSign(double asc) {
  final start = (asc ~/ 30.0) * 30.0;
  return List.generate(12, (i) => norm360(start + 30.0 * i));
}