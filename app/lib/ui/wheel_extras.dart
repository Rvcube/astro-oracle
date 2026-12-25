import 'package:astro_core/astro_core.dart';

/// Display-only bodies the core chart does not carry: mean Lilith (Black
/// Moon) and the mean North/South Lunar Nodes. They live on the wheel for
/// as long as the user keeps them enabled in the planets submenu.
class WheelExtras {
  /// Mean North Node longitude (degrees) at [jdUt].
  static double meanNode(double jdUt) {
    const d0 = 2451545.0;
    final d = jdUt - d0;
    return (125.04452 - 0.05295377 * d) % 360.0;
  }

  static List<BodyPosition> of(Chart chart) {
    final node = meanNode(chart.jdUt);
    final speed = -0.05295377; // deg per day, retrograde.
    final out = <BodyPosition>[
      BodyPosition('NodeN', 'Узел Восх. (сер.)', node, 0, speed, true,
          Chart.houseOf(chart.houses, node)),
      BodyPosition('NodeS', 'Узел Южн. (сер.)', (node + 180) % 360, 0, speed,
          true, Chart.houseOf(chart.houses, (node + 180) % 360)),
      // Mean Lilith = mean apogee = mean South Node position.
      BodyPosition('Lilith', 'Лилит (сер.)', (node + 180) % 360, 0, speed,
          true, Chart.houseOf(chart.houses, (node + 180) % 360)),
    ];
    return out;
  }

  /// Keys offered in the planets submenu, in display order.
  static const List<(String, String)> toggleOrder = [
    ('Sun', 'Солнце'),
    ('Moon', 'Луна'),
    ('Mercury', 'Меркурий'),
    ('Venus', 'Венера'),
    ('Mars', 'Марс'),
    ('Jupiter', 'Юпитер'),
    ('Saturn', 'Сатурн'),
    ('Uranus', 'Уран'),
    ('Neptune', 'Нептун'),
    ('Pluto', 'Плутон'),
    ('Lilith', 'Лилит'),
    ('NodeN', 'Узел Восходящий'),
    ('NodeS', 'Узел Нисходящий'),
  ];
}