/// Bright fixed stars: J2000 ecliptic longitudes (degrees).
/// Longitude of date is obtained with the general precession of the
/// equinox (~50.29"/yr in longitude), the same rate used for solar arcs.
class FixedStar {
  final String name;
  final double lonJ2000;
  const FixedStar(this.name, this.lonJ2000);
}

const List<FixedStar> kFixedStars = [
  // Longitudes re-derived from catalog RA/Dec (J2000) where the old
  // table drifted (Regulus, Spica, Antares, Aldebaran, Rigel).
  FixedStar('Регул', 149.8450),
  FixedStar('Спика', 203.8600),
  FixedStar('Антарес', 249.7200),
  FixedStar('Альдебаран', 69.7900),
  FixedStar('Бетельгейзе', 88.6044),
  FixedStar('Ригель', 76.8200),
  FixedStar('Сириус', 100.8710),
  FixedStar('Процион', 117.7996),
  FixedStar('Поллукс', 125.9953),
  FixedStar('Кастор', 124.0798),
  FixedStar('Капелла', 68.9927),
  FixedStar('Вега', 277.4610),
  FixedStar('Альтаир', 297.9916),
  FixedStar('Денеб', 300.4665),
  FixedStar('Арктур', 218.0846),
  FixedStar('Алфира', 237.7611),
  FixedStar('Фомальгаут', 358.7889),
  FixedStar('Ахнар', 47.6127),
  FixedStar('Альфрд', 141.4632),
  FixedStar('Альциона', 47.2079),
  FixedStar('Альгол', 25.5804),
  FixedStar('Альмак', 16.1399),
  FixedStar('Хамаль', 19.9750),
  FixedStar('Мирах', 359.3883),
  FixedStar('Альператц', 349.3588),
  FixedStar('Эниф', 324.9595),
  FixedStar('Маркаб', 341.3851),
  FixedStar('Шеат', 335.8419),
  FixedStar('Альгениб', 356.8122),
  FixedStar('Дифда', 10.3566),
  FixedStar('Анка', 24.0069),
  FixedStar('Шедар', 335.8913),
  FixedStar('Каф', 327.8014),
  FixedStar('Нука', 288.9797),
  FixedStar('Каус-Австралис', 279.3365),
  FixedStar('Эль-Амиим', 259.8118),
  FixedStar('Рас-Альхаге', 263.7743),
  FixedStar('Эта-Драконис', 269.4003),
  FixedStar('Тубан', 236.6915),
  FixedStar('Кохаб', 250.0318),
  FixedStar('Полярная', 271.4854),
  FixedStar('Кор-Кароли', 208.9369),
  FixedStar('Виндемиатрикс', 198.5264),
  FixedStar('Садер', 298.2288),
  FixedStar('Альбирео', 290.0362),
  FixedStar('Эльнат', 78.0226),
  FixedStar('Уасат', 116.0259),
  FixedStar('Альгьеба', 164.9107),
  FixedStar('Денебола', 183.4139),
  FixedStar('Зубенэльгеноуби', 214.6664),
  FixedStar('Перкад', 251.5270),
  FixedStar('Хомам', 337.7954),
  FixedStar('Садальсунд', 327.1630),
  FixedStar('Пеокус', 347.4283),
  FixedStar('Альнаир', 359.7417),
  FixedStar('Миаплацидус', 113.8776),
  FixedStar('Авиор', 112.2871),
];

/// Longitude of [lonJ2000] at [year] (general precession in longitude).
double starLongitudeOfDate(double lonJ2000, int year) {
  final d = year - 2000.0;
  return (lonJ2000 + d * 50.2909 / 3600.0) % 360.0;
}

/// A star conjunct a planet of the chart (orb in degrees).
class StarConjunction {
  final FixedStar star;
  final double lon; // longitude of date
  final String planet;
  final double orb;
  const StarConjunction(this.star, this.lon, this.planet, this.orb);
}

/// Fixed stars within [orb] degrees of any planet longitude.
List<StarConjunction> findStarConjunctions(
    Map<String, double> planets, int year, {double orb = 1.0}) {
  final out = <StarConjunction>[];
  for (final s in kFixedStars) {
    final lon = starLongitudeOfDate(s.lonJ2000, year);
    for (final e in planets.entries) {
      final d = (e.value - lon) % 360.0;
      final dd = d < 180 ? d : 360.0 - d;
      if (dd <= orb) {
        out.add(StarConjunction(s, lon, e.key, dd));
      }
    }
  }
  out.sort((a, b) => a.orb.compareTo(b.orb));
  return out;
}