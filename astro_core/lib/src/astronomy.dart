import 'dart:math' as math;

/// Time / angle utilities. All angles in degrees unless noted.

const double deg = math.pi / 180.0;

double rad(double d) => d * deg;
double degOf(double r) => r / deg;

double norm360(double x) {
  final r = x % 360.0;
  return r < 0 ? r + 360.0 : r;
}

/// Julian Day from Gregorian calendar date (UT).
/// Month/day 1-based; hour is decimal UT hours (may be negative/fractional).
double julianDay(int year, int month, double dayFraction) {
  // dayFraction includes day + hour/24 + ... (JD at 0h UT = x.0)
  var y = year;
  var m = month;
  if (m <= 2) {
    y -= 1;
    m += 12;
  }
  final a = (y / 100).floor();
  final b = 2 - a + (a / 4).floor();
  return (365.25 * (y + 4716)).floor() +
      (30.6001 * (m + 1)).floor() +
      dayFraction +
      b -
      1524.5;
}

/// Delta T = TT - UT in seconds (approximation; good to ~1s for 1900-2100).
double deltaTSeconds(int year) {
  // Based on Espenak/Meeus polynomial fits (1900-2150).
  if (year < 1950) {
    final t = (year - 1900) / 100.0;
    return 29.07 + 0.407 * (t * t) + 0.1617 * (t * t * t) - 0.002516 * (t * t * t * t);
  }
  // 1950..2050 fit (Espenak)
  double t;
  if (year < 2000) {
    t = year - 1900;
    return -2.79 + 1.0178 * t - 0.005538 * t * t - 0.0001681 * t * t * t +
        0.00062706 * (t / 100) * (t / 100) * (t / 100) * (t / 100);
  }
  t = year - 2000;
  return 62.91 + 0.3226 * t - 0.005331 * t * t - 0.0001416 * t * t * t +
      0.0000514 * (t / 100) * (t / 100) * (t / 100) * (t / 100);
}

/// Convert UT JD to TT JD (Terrestrial Time) for ephemeris computations.
double ttFromUt(double jdUt, int year) => jdUt + deltaTSeconds(year) / 86400.0;

/// Mean obliquity of the ecliptic, degrees (Meeus 22.2).
double meanObliquity(double t) {
  // t in Julian centuries from J2000
  final u = t / 10.0;
  final sec = 84381.448 -
      4680.93 * u -
      1.55 * u * u +
      1999.25 * u * u * u -
      51.38 * u * u * u * u -
      249.67 * u * u * u * u * u -
      39.05 * u * u * u * u * u * u +
      2.39 * u * u * u * u * u * u * u -
      1.79 * u * u * u * u * u * u * u * u;
  return sec / 3600.0;
}

/// Apparent obliquity (mean + nutation in obliquity), degrees. Meeus 22.3.
double apparentObliquity(double t) {
  final e0 = meanObliquity(t);
  // Main nutation terms for dpsi-dependent deps (Meeus Table 22.3, abbreviated)
  final omega = 125.04 - 1934.136 * t; // longitude of ascending node (deg)
  final l = 280.4665 + 36000.7698 * t; // mean longitude of Sun
  final lp = 218.3165 + 481267.8813 * t; // mean longitude of Moon
  final f = 115.3658 - 333.86 * t; // mean distance of Moon
  double dEps = 0;
  void add(double arg, double amp) {
    dEps += amp * math.cos(rad(arg));
  }
  add(omega, -0.00032);
  add(l, 0.00004);
  add(l - 2 * f, 0.00521); // actually 9.2 coefficient; see below
  // Use the dominant terms explicitly (arcseconds):
  dEps = (-172328 - 341 * t) * 0.0; // placeholder reset
  dEps = 0.00256 * math.cos(rad(omega));
  dEps += 0.00023 * math.cos(rad(2 * l + 2 * f));
  dEps -= 0.00010 * math.cos(rad(2 * l + 2 * f - omega)); // approx omitted
  dEps += 0.00006 * math.cos(rad(2 * l));
  dEps += 0.00006 * math.cos(rad(2 * l - 2 * f + omega));
  dEps -= 0.00004 * math.cos(rad(2 * l - 2 * f));
  dEps -= 0.00003 * math.cos(rad(l - 2 * f + omega));
  // Convert arcsec contribution? Above amps are degrees already for the big term.
  return e0 + dEps;
}

/// Greenwich Mean Sidereal Time in degrees (Meeus 12.4).
double gmst(double jdUt, double t) {
  final t0 = (jdUt - 2451545.0) / 36525.0;
  final th = 280.46061837 +
      360.98564736629 * (jdUt - 2451545.0) +
      0.000387933 * t0 * t0 -
      (t0 * t0 * t0) / 38710000.0;
  return norm360(th);
}

/// Local sidereal time in degrees.
double lst(double gmstDeg, double longitudeEast) =>
    norm360(gmstDeg + longitudeEast);

/// Sun's apparent geocentric position (Meeus 25, low precision ~0.01 deg).
/// Returns ecliptic longitude, degrees (true equinox of date, tropical).
double sunLongitude(double tt) {
  final t = (tt - 2451545.0) / 36525.0;
  final l0 = 280.46646 + 36000.76983 * t + 0.0003032 * t * t;
  final m = 357.52911 + 35999.05029 * t - 0.0001537 * t * t;
  final c = (1.914602 - 0.004817 * t - 0.000014 * t * t) * math.sin(rad(m)) +
      (0.019993 - 0.000101 * t) * math.sin(rad(2 * m)) +
      0.000289 * math.sin(rad(3 * m));
  final trueLon = l0 + c;
  final omega = 125.04 - 1934.136 * t;
  return norm360(trueLon - 0.00569 - 0.00478 * math.sin(rad(omega)));
}

/// Planet heliocentric positions via JPL Keplerian elements (Standish,
/// valid 1800-2050, accuracy ~0.1-1 arcmin for inner planets).
/// Returns ecliptic longitude (J2000 mean equinox) in heliocentric degrees.
/// For prototype geocentric conversion we compute full vectors.
class KeplerElements {
  final String name;
  final List<double> el; // century-based linear elements (a,e,I,L,varpi,varOm) + rates
  const KeplerElements(this.name, this.el);
}

// [a, e, I, L, varpi, Omega] AU/deg; century rates in last 6 slots.
const List<KeplerElements> planetElements = [
  KeplerElements('Mercury', [0.38709927, 0.20563593, 7.00497902, 252.25032350, 77.45779628, 48.33076593,
    0.00000037, 0.00001906, -0.00594749, 149472.67411175, 0.15940013, -0.00099691]),
  KeplerElements('Venus', [0.72333566, 0.00677672, 3.39467605, 181.97909950, 131.60246718, 76.67984255,
    0.00000390, -0.00004107, -0.00078890, 58517.57831114, 0.05130198, -0.00066721]),
  KeplerElements('Earth', [1.00000261, 0.01671123, -0.00001531, 100.46457166, 102.93768193, 0.0,
    0.00000562, -0.00004392, -0.01294668, 35999.37244981, 0.32327364, 0.0]),
  KeplerElements('Mars', [1.52371034, 0.09339410, 1.84969142, -4.55343205, -23.94362959, 49.55953891,
    0.00001847, 0.00007882, -0.00813131, 19140.30268499, 0.44441088, -0.00107726]),
  KeplerElements('Jupiter', [5.20288700, 0.04838624, 1.30439695, 34.39644051, 14.72847983, 100.47390909,
    -0.00011607, -0.00013253, -0.00183714, 3034.74612775, 0.21252668, 0.18916277]),
  KeplerElements('Saturn', [9.53667594, 0.05386179, 2.48599187, 49.95424423, 92.59887831, 113.66242448,
    -0.00125060, -0.00050991, 0.00193609, 1222.49362201, -0.41897216, -0.30155252]),
  KeplerElements('Uranus', [19.18916464, 0.04725744, 0.77263783, 313.23810451, 170.95427630, 74.01692503,
    -0.00196176, -0.00004397, -0.00242939, 428.48202785, 0.40805281, 0.04203863]),
  KeplerElements('Neptune', [30.06992276, 0.00859048, 1.77004347, -55.12002969, 44.96476227, 131.78422574,
    0.00026291, 0.00005105, 0.00031795, 218.45945325, -0.32241464, -0.00210309]),
];

/// Heliocentric position vector (AU) of planet at time tt (JD_TT).
List<double> heliocentric(KeplerElements k, double tt) {
  final t = (tt - 2451545.0) / 36525.0;
  final a = k.el[0] + k.el[6] * t;
  final e = k.el[1] + k.el[7] * t;
  final i = rad(k.el[2] + k.el[8] * t);
  final l = k.el[3] + k.el[9] * t; // mean longitude
  final varpi = rad(k.el[4] + k.el[10] * t); // longitude of perihelion
  final om = rad(k.el[5] + k.el[11] * t); // longitude of ascending node
  final m = norm360(l - degOf(varpi)); // mean anomaly
  final mr = rad(m);
  // Solve Kepler's equation
  var eAnom = mr;
  for (var iter = 0; iter < 20; iter++) {
    final d = (eAnom - e * math.sin(eAnom) - mr) / (1 - e * math.cos(eAnom));
    eAnom -= d;
    if (d.abs() < 1e-12) break;
  }
  final xv = a * (math.cos(eAnom) - e);
  final yv = a * math.sqrt(1 - e * e) * math.sin(eAnom);
  // Rotation to J2000 ecliptic coords.
  // w = argument of perihelion = varpi - Omega (NOT varpi itself).
  final w = varpi - om;
  final cw = math.cos(om), sw = math.sin(om);
  final ci = math.cos(i), si = math.sin(i);
  final cwv = math.cos(w), swv = math.sin(w);
  final x = (cwv * cw - swv * sw * ci) * xv + (-swv * cw - cwv * sw * ci) * yv;
  final y = (cwv * sw + swv * cw * ci) * xv + (-swv * sw + cwv * cw * ci) * yv;
  final z = (swv * si) * xv + (cwv * si) * yv;
  return [x, y, z];
}

/// Precession rotation J2000 mean equator/ecliptic -> mean equinox of date.
/// IAU 1976 angles (Meeus eq. 21.2), arcseconds; r = R3(-z) R2(-th) R3(-zeta) r0.
List<double> precessJ2000ToOfDate(List<double> v, double tt) {
  final t = (tt - 2451545.0) / 36525.0;
  // T = 0 for J2000 start epoch:
  final zetaA = (2306.2181 * t + 0.30188 * t * t + 0.017998 * t * t * t) / 3600.0 * deg;
  final zA = (2306.2181 * t + 1.09468 * t * t + 0.018203 * t * t * t) / 3600.0 * deg;
  final thA = (2004.3109 * t - 0.42665 * t * t - 0.041833 * t * t * t) / 3600.0 * deg;
  final cz = math.cos(zetaA), sz = math.sin(zetaA);
  final czi = math.cos(zA), szi = math.sin(zA);
  final ct = math.cos(thA), st = math.sin(thA);
  final x = (czi * ct * cz - szi * sz) * v[0] +
      (-czi * ct * sz - szi * cz) * v[1] +
      (-czi * st) * v[2];
  final y = (szi * ct * cz + czi * sz) * v[0] +
      (-szi * ct * sz + czi * cz) * v[1] +
      (-szi * st) * v[2];
  final zz = (st * cz) * v[0] + (-st * sz) * v[1] + ct * v[2];
  return [x, y, zz];
}

/// Geocentric ecliptic longitude of planet (mean equinox of date).
double planetLongitude(KeplerElements k, double tt) {
  final ph = heliocentric(k, tt);
  final pe = heliocentric(planetElements[2], tt); // Earth
  final geo = precessJ2000ToOfDate([ph[0] - pe[0], ph[1] - pe[1], ph[2] - pe[2]], tt);
  return norm360(degOf(math.atan2(geo[1], geo[0])));
}

/// Retrograde flag: compare longitude tomorrow vs today.
bool planetRetrograde(KeplerElements k, double tt) {
  final l1 = planetLongitude(k, tt);
  final l2 = planetLongitude(k, tt + 1.0);
  var diff = l2 - l1;
  if (diff > 180) diff -= 360;
  if (diff < -180) diff += 360;
  return diff < 0;
}