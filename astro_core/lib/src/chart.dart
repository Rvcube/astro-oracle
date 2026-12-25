import 'dart:math' as math;
import 'astronomy.dart';
import 'moon.dart';
import 'houses.dart';
import 'aspects.dart';
import 'pluto_table.dart';

/// Domain model: natal chart, transits, progressions.
/// Pure Dart, no UI dependencies — usable from tests and Flutter alike.

/// Body keys in calculation order.
const List<String> bodyKeys = [
  'Sun', 'Moon', 'Mercury', 'Venus', 'Mars',
  'Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto',
];

/// Russian display names for [bodyKeys].
const List<String> bodyNamesRu = [
  'Солнце', 'Луна', 'Меркурий', 'Венера', 'Марс',
  'Юпитер', 'Сатурн', 'Уран', 'Нептун', 'Плутон',
];

class BodyPosition {
  final String key;
  final String nameRu;
  final double lon; // ecliptic longitude, degrees, true equinox of date
  final double lat; // ecliptic latitude (Moon only meaningfully used)
  final double speed; // degrees/day along ecliptic (signed; <0 retrograde)
  final bool retrograde;
  final int house; // 1..12, 0 if on cusp edge -> still assigned
  const BodyPosition(this.key, this.nameRu, this.lon, this.lat, this.speed,
      this.retrograde, this.house);

  String get formatted => formatDegree(lon);
  String get retroMark => retrograde ? ' R' : '';
}

class PlanetAspect {
  final int a; // index in bodyKeys (or natal index for transits)
  final int b;
  final String name;
  final double angle;
  final double orb; // 0..orb limit (positive)
  final bool applying;
  final bool major;
  const PlanetAspect(this.a, this.b, this.name, this.angle, this.orb,
      this.applying, this.major);
}

/// Chart input: UT instant + geographic position.
class ChartInput {
  final int year, month, day;
  final double hourUt; // decimal UT hours
  final double lat, lon; // geographic, +N/+E
  final String placeName;
  const ChartInput(this.year, this.month, this.day, this.hourUt, this.lat,
      this.lon, this.placeName);

  double get jdUt => julianDay(year, month, day + hourUt / 24.0);
}

/// Natal (or any moment) chart: positions, houses, aspects.
class Chart {
  final ChartInput input;
  final double jdUt;
  final double tt;
  final List<BodyPosition> bodies;
  final List<double> houses; // 12 cusps
  final List<PlanetAspect> aspects;

  Chart._(this.input, this.jdUt, this.tt, this.bodies, this.houses,
      this.aspects);

  factory Chart.of(ChartInput input,
      {List<AspectDef> aspectDefs = majorAspects, bool koch = false}) {
    final jdUt = input.jdUt;
    final tt = ttFromUt(jdUt, input.year);
    final t = (tt - 2451545.0) / 36525.0;
    final eps = apparentObliquity(t);
    final lstDeg = lst(gmst(jdUt, t), input.lon);
    final houses = placidusKoch(lstDeg, input.lat, eps, koch: koch);

    final speeds = <double>[];
    final lons = <double>[];
    final lats = <double>[];
    for (var i = 0; i < bodyKeys.length; i++) {
      final key = bodyKeys[i];
      double lon;
      double lat = 0;
      switch (key) {
        case 'Sun':
          lon = sunLongitude(tt);
          break;
        case 'Moon':
          final m = moonPosition(tt);
          lon = m[0];
          lat = m[1];
          break;
        case 'Pluto':
          lon = plutoLongitude(tt);
          break;
        default:
          lon = planetLongitude(planetByKey(key), tt);
      }
      lons.add(lon);
      lats.add(lat);
      // Speed: finite difference over 1 day (enough for retro flag & orb sign).
      final tt2 = tt + 1.0;
      double lon2;
      switch (key) {
        case 'Sun':
          lon2 = sunLongitude(tt2);
          break;
        case 'Moon':
          lon2 = moonPosition(tt2)[0];
          break;
        case 'Pluto':
          lon2 = plutoLongitude(tt2);
          break;
        default:
          lon2 = planetLongitude(planetByKey(key), tt2);
      }
      var d = (lon2 - lon) % 360.0;
      if (d > 180) d -= 360;
      speeds.add(d);
    }

    final bodies = <BodyPosition>[];
    for (var i = 0; i < bodyKeys.length; i++) {
      bodies.add(BodyPosition(bodyKeys[i], bodyNamesRu[i], lons[i], lats[i],
          speeds[i], speeds[i] < 0, houseOf(houses, lons[i])));
    }

    final aspects = <PlanetAspect>[];
    for (final hit in findAspects(lons, speeds: speeds, aspects: aspectDefs)) {
      aspects.add(PlanetAspect(
          hit.a, hit.b, hit.def.name, hit.def.angle, hit.orbUsed, hit.applying,
          hit.def.major));
    }
    return Chart._(input, jdUt, tt, bodies, houses, aspects);
  }

  /// Chart from precomputed longitudes (progressed/directed positions)
  /// with given house cusps; speeds unknown (0), retrograde false.
  factory Chart.fromLons(ChartInput input, List<double> lons,
      List<double> houses) {
    final jdUt = input.jdUt;
    final tt = ttFromUt(jdUt, input.year);
    final bodies = <BodyPosition>[];
    final tt2 = tt + 1.0;
    for (var i = 0; i < lons.length && i < bodyKeys.length; i++) {
      final key = bodyKeys[i];
      // Speed by finite difference over one day, like Chart.of.
      double lon2;
      switch (key) {
        case 'Sun':
          lon2 = sunLongitude(tt2);
          break;
        case 'Moon':
          lon2 = moonPosition(tt2)[0];
          break;
        case 'Pluto':
          lon2 = plutoLongitude(tt2);
          break;
        default:
          lon2 = planetLongitude(planetByKey(key), tt2);
      }
      var d = (lon2 - lons[i]) % 360.0;
      if (d > 180) d -= 360.0;
      bodies.add(BodyPosition(bodyKeys[i], bodyNamesRu[i], lons[i], 0, d,
          d < 0, houseOf(houses, lons[i])));
    }
    final aspects = <PlanetAspect>[];
    for (final hit in findAspects(lons)) {
      aspects.add(PlanetAspect(
          hit.a, hit.b, hit.def.name, hit.def.angle, hit.orbUsed, hit.applying,
          hit.def.major));
    }
    return Chart._(input, jdUt, tt, bodies, houses, aspects);
  }

  static int houseOf(List<double> cusps, double lon) {
    var best = 0;
    for (var i = 0; i < 12; i++) {
      if (norm360(lon - cusps[i]) < norm360(lon - cusps[best])) best = i;
    }
    return best + 1;
  }

  BodyPosition body(String key) =>
      bodies.firstWhere((b) => b.key == key);

  String get houseSystemName => 'Placidus';
}

KeplerElements planetByKey(String key) {
  for (final k in planetElements) {
    if (k.name == key) return k;
  }
  throw ArgumentError('unknown body $key');
}

/// Transiting positions at [input] compared against a natal chart.
class TransitReport {
  final Chart transit;
  final List<PlanetAspect> aspectsToNatal;
  const TransitReport(this.transit, this.aspectsToNatal);
}

TransitReport transits(Chart natal, ChartInput when) {
  final tr = Chart.of(when);
  final hits = <PlanetAspect>[];
  final trLons = tr.bodies.map((b) => b.lon).toList();
  final trSpeeds = tr.bodies.map((b) => b.speed).toList();
  // Cross aspects: transit body vs natal body.
  for (var i = 0; i < bodyKeys.length; i++) {
    for (var j = 0; j < bodyKeys.length; j++) {
      final dist = angularDistance(trLons[i], natal.bodies[j].lon);
      for (final d in majorAspects) {
        final delta = (dist - d.angle).abs();
        if (delta <= d.orb) {
          final rel = trSpeeds[i] - natal.bodies[j].speed;
          final shrinking = d.angle < dist ? rel > 0 : rel < 0;
          hits.add(PlanetAspect(i, j, d.name, d.angle, d.orb - delta,
              shrinking, d.major));
        }
      }
    }
  }
  return TransitReport(tr, hits);
}

/// Primary directions (progressions): symbolic day-a-year.
/// Body longitude at natal TT + `years` days (1 day = 1 year of life).
double progressedLongitude(Chart natal, String key, double years) {
  final tt = natal.tt + years;
  switch (key) {
    case 'Sun':
      return sunLongitude(tt);
    case 'Moon':
      return moonPosition(tt)[0];
    case 'Pluto':
      return plutoLongitude(tt);
    default:
      return planetLongitude(planetByKey(key), tt);
  }
}

/// Solar arc direction: natal longitude + 50.2909"/year * years.
double solarArcLongitude(Chart natal, String key, double years) {
  final base = natal.body(key).lon;
  return norm360(base + years * 50.2909 / 3600.0);
}
