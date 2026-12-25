import 'package:astro_core/astro_core.dart';

/// Role of the second map: how its wheel is derived from the first one.
enum SecondRole { saved, transit, direct, progress, synastry, solar }

const Map<SecondRole, String> secondRoleNames = {
  SecondRole.saved: 'Из готовых',
  SecondRole.transit: 'Транзит',
  SecondRole.direct: 'Дирекция',
  SecondRole.progress: 'Прогрессия',
  SecondRole.synastry: 'Синастрия',
  SecondRole.solar: 'Соляр',
};

const List<SecondRole> kSecondRoles = [
  SecondRole.saved,
  SecondRole.transit,
  SecondRole.direct,
  SecondRole.progress,
  SecondRole.synastry,
  SecondRole.solar,
];

/// Solar return: the moment the Sun comes back to its natal longitude.
/// [natal] is the natal chart moment (components read as UT), [base] is the
/// moment the second chart is set to (UT). Returns the most recent solar
/// return not later than [base], i.e. the solar year in force at [base].
DateTime solarReturnMoment(DateTime natal, DateTime base) {
  final natalJd = julianDay(
      natal.year,
      natal.month,
      natal.day +
          natal.hour / 24.0 +
          natal.minute / 1440.0 +
          natal.second / 86400.0);
  final natalSun = sunLongitude(ttFromUt(natalJd, natal.year));
  // Signed progress of the Sun past the natal point; 0 at the return.
  double hAt(double jd) {
    final s = (sunLongitude(ttFromUt(jd, 2000)) - natalSun) % 360.0;
    return s > 180 ? s - 360.0 : s;
  }

  final baseJd = julianDay(
      base.year,
      base.month,
      base.day +
          base.hour / 24.0 +
          base.minute / 1440.0 +
          base.second / 86400.0);
  // Walk back at most 400 days until the root of h is bracketed.
  var hi = baseJd;
  var hHi = hAt(hi);
  for (var i = 0; i < 400; i++) {
    final lo = hi - 1.0;
    final hLo = hAt(lo);
    if (hLo <= 0 && hHi > 0) {
      // root in (lo, hi]: refine.
      var a = lo, b = hi;
      for (var k = 0; k < 40; k++) {
        final m = (a + b) / 2;
        if (hAt(m) <= 0) {
          a = m; // h grows with time: root is to the right of m.
        } else {
          b = m;
        }
      }
      return _jdToUtc((a + b) / 2);
    }
    hi = lo;
    hHi = hLo;
  }
  // Fallback: the birthday itself in the base year.
  return DateTime(base.year, natal.month, natal.day, natal.hour, natal.minute);
}

/// Julian day (UT) to UTC DateTime via the Unix epoch.
DateTime _jdToUtc(double jd) {
  final ms = ((jd - 2440587.5) * 86400000.0).round();
  return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}
