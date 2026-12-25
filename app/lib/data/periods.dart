import 'dart:math' as math;
import 'package:astro_core/astro_core.dart';

/// Variants of the planetary-periods system (firdaria & friends).
enum FirdariaVariant { hand, zoller, chaldean, vimshottari, aphesis }

const Map<FirdariaVariant, String> kFirdariaVariantNames = {
  FirdariaVariant.hand: 'Персидская по Хэнду',
  FirdariaVariant.zoller: 'Персидская по Золлеру',
  FirdariaVariant.chaldean: 'Халдейская',
  FirdariaVariant.vimshottari: 'Вимшоттари-даша',
  FirdariaVariant.aphesis: 'Афесис',
};

/// One period: ruler + start/end moments.
class Period {
  final String ruler;
  final DateTime start;
  final DateTime end;
  final bool isMajor;
  const Period(this.ruler, this.start, this.end, this.isMajor);
}

DateTime _years(DateTime from, double years) =>
    from.add(Duration(days: (years * 365.2425).round()));

double _sunDeclination(double jdUt, int year) {
  final tt = ttFromUt(jdUt, year);
  final t = (tt - 2451545.0) / 36525.0;
  final lon = sunLongitude(tt);
  final eps = apparentObliquity(t);
  return math.asin(math.sin(lon * math.pi / 180.0) *
      math.sin(eps * math.pi / 180.0));
}

/// Approximate sunrise/sunset in local clock hours (meridian timezone).
List<double> _sunriseSunset(DateTime local, double lat, double lonEast) {
  final tz = (lonEast / 15.0).round().toDouble();
  final jd = julianDay(local.year, local.month,
      local.day + local.hour / 24.0 + local.minute / 1440.0);
  final dec = _sunDeclination(jd, local.year);
  final phi = lat * math.pi / 180.0;
  final h0 = -0.833 * math.pi / 180.0;
  final cosH = (math.sin(h0) - math.sin(phi) * math.sin(dec)) /
      (math.cos(phi) * math.cos(dec));
  if (cosH < -1 || cosH > 1) return const [6.0, 18.0]; // polar day/night
  final h = math.acos(cosH) * 180.0 / math.pi / 15.0;
  final shift = (tz * 15.0 - lonEast) / 15.0;
  return [12.0 - h + shift, 12.0 + h + shift];
}

bool _isDayTime(DateTime local, double lat, double lonEast) {
  final ss = _sunriseSunset(local, lat, lonEast);
  final h =
      local.hour + local.minute / 60.0 + local.second / 3600.0;
  return h >= ss[0] && h < ss[1];
}

const List<String> _chaldee = [
  'Солнце', 'Венера', 'Меркурий', 'Луна', 'Сатурн', 'Юпитер', 'Марс'
];
const List<double> _chaldeeW = [19, 8, 7, 9, 11, 12, 7];

/// Planetary periods from [natal]. [horizonYears] limits the list length.
///
/// Hand/Zoller/Chaldean/Aphesis follow the classical firdaria scheme:
/// day/night sequences of seven rulers with lengths 10/8/13/9/11/12/7.
/// Differences between the named variants (sub-periods):
///  - Hand:      major periods only;
///  - Zoller:    major + sub-periods proportional to Chaldean hours;
///  - Chaldean:  major periods in pure Chaldean order (no day/night);
///  - Aphesis:   major + equal sub-periods.
/// Vimshottari-dasha is the Indian system (120 years, nakshatra-based).
List<Period> firdaria(DateTime natal, FirdariaVariant variant,
    {double horizonYears = 120, double lat = 55.75, double lonEast = 37.62}) {
  if (variant == FirdariaVariant.vimshottari) {
    return _vimshottari(natal, horizonYears);
  }
  final day = _isDayTime(natal, lat, lonEast);
  var order = _chaldee;
  if (variant != FirdariaVariant.chaldean) {
    order = day
        ? ['Солнце', 'Венера', 'Меркурий', 'Луна', 'Сатурн', 'Юпитер', 'Марс']
        : ['Луна', 'Сатурн', 'Юпитер', 'Марс', 'Солнце', 'Венера', 'Меркурий'];
  }
  const lens = [10.0, 8.0, 13.0, 9.0, 11.0, 12.0, 7.0];
  final out = <Period>[];
  final t0 = natal;
  var t = t0;
  var total = 0.0;
  final sumW = _chaldeeW.fold<double>(0, (a, b) => a + b);
  while (total < horizonYears) {
    for (var i = 0; i < 7 && total < horizonYears; i++) {
      final ruler = order[i];
      final len = lens[i];
      final end = _years(t, len);
      out.add(Period(ruler, t, end, true));
      if (variant == FirdariaVariant.zoller ||
          variant == FirdariaVariant.aphesis) {
        // sub-periods: Chaldean order starting at the major ruler
        final startIdx = _chaldee.indexOf(ruler);
        final subLen = variant == FirdariaVariant.zoller
            ? len * _chaldeeW[i] / sumW
            : len / 7.0;
        var st = t;
        for (var k = 0; k < 7; k++) {
          final w = variant == FirdariaVariant.zoller
              ? _chaldeeW[(startIdx + k) % 7] / sumW
              : 1 / 7.0;
          final sl = variant == FirdariaVariant.zoller
              ? len * w
              : subLen;
          final en = _years(st, sl);
          out.add(Period(_chaldee[(startIdx + k) % 7], st, en, false));
          st = en;
        }
      }
      t = end;
      total += len;
    }
  }
  return out;
}

List<Period> _vimshottari(DateTime natal, double horizonYears) {
  final jd = julianDay(natal.year, natal.month,
      natal.day + natal.hour / 24.0 + natal.minute / 1440.0);
  final tt = ttFromUt(jd, natal.year);
  final moonT = moonPosition(tt)[0];
  // Vedic astrology is sidereal: Lahiri (Chitrapaksha) ayanamsa.
  final moon = (moonT - _lahiriAyanamsa(natal.year) + 360.0) % 360.0;
  // Mean north node (Meeus, first order) is used by the wheel's extras,
  // not by the dasha chain itself.
  const order = [
    'Солнце', 'Луна', 'Марс', 'Раху', 'Юпитер', 'Сатурн', 'Меркурий', 'Кету',
    'Венера'
  ];
  const lens = {
    'Солнце': 6.0,
    'Луна': 10.0,
    'Марс': 7.0,
    'Раху': 18.0,
    'Юпитер': 16.0,
    'Сатурн': 19.0,
    'Меркурий': 17.0,
    'Кету': 7.0,
    'Венера': 20.0
  };
  final nakIdx = (moon / 13.3333333333).floor() % 27;
  final within = (moon % 13.3333333333) / 13.3333333333;
  // Lord of the nakshatra = its position in the dasha cycle:
  // Ashwini(0)→Ketu, Bharani(1)→Venus, Krittika(2)→Sun, Rohini(3)→Moon, ...
  final out = <Period>[];
  // Dasha years on the tropical year (Gregorian), like the reference
  // calculators: e.g. Ketu 18.04.1989 - 18.04.1996 for 06.06.1992 19:00.
  DateTime vAdd(DateTime t, double years) =>
      t.add(Duration(days: (years * 365.2425).round()));
  var t = natal;
  var first = true;
  var i = (nakIdx + 7) % 9;
  while (true) {
    final ruler = order[i % 9];
    final full = lens[ruler]!;
    // The first dasha is shown as its FULL interval: the part elapsed
    // before birth (within-fraction of the nakshatra) plus the balance
    // that runs after it.
    final start = first ? vAdd(natal, -within * full) : t;
    final end = vAdd(start, full);
    out.add(Period(ruler, start, end, true));
    // Bhuktis (sub-periods) inside the dasha: proportional to the rulers'
    // years within the 120-year cycle, starting with the dasha lord.
    var st = start;
    for (var k = 0; k < 9; k++) {
      final sr = order[(i + k) % 9];
      final sl = full * lens[sr]! / 120.0;
      final en = vAdd(st, sl);
      out.add(Period(sr, st, en, false));
      st = en;
    }
    t = end;
    first = false;
    i++;
    if (_years(natal, horizonYears).isBefore(end)) break;
  }
  return out;
}
/// Lahiri (Chitrapaksha) ayanamsa in degrees for [year].
double _lahiriAyanamsa(int year) =>
    23.85 + (year - 2000) * 50.2909 / 3600.0;

/// The 27 nakshatras (lunar mansions), sidereal zodiac.
const List<String> kNakshatraNames = [
  'Ашвини', 'Бхарани', 'Криттика', 'Рохини', 'Мригашира', 'Ардра',
  'Пунарвасу', 'Пушья', 'Ашлеша', 'Мага', 'Пурва-пхалгуни',
  'Уттара-пхалгуни', 'Хаста', 'Читра', 'Свати', 'Вишакха', 'Анурадха',
  'Джьештха', 'Мула', 'Пурва-ашадха', 'Уттара-ашадха', 'Шравана',
  'Дханишта', 'Шатабхиша', 'Пурва-бхадрапада', 'Уттара-бхадрапада',
  'Ревати',
];

/// Moon's nakshatra (sidereal, Lahiri) at the moment of [natal].
String vimshottariNakshatra(DateTime natal) {
  final jd = julianDay(natal.year, natal.month,
      natal.day + natal.hour / 24.0 + natal.minute / 1440.0);
  final tt = ttFromUt(jd, natal.year);
  final moon =
      (moonPosition(tt)[0] - _lahiriAyanamsa(natal.year) + 360.0) % 360.0;
  return kNakshatraNames[(moon / 13.3333333333).floor() % 27];
}
