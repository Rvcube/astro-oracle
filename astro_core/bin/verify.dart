import 'package:astro_core/astro_core.dart';

/// Prints positions for verification dates: "NAME lonDeg"
void main() {
  const cases = <List<double>>[
    [1950, 1, 15, 12.0],
    [1980, 6, 21, 6.0],
    [2000, 1, 1, 0.0],
    [2026, 12, 22, 8.4833],
    [2040, 3, 10, 18.0],
    [2075, 9, 5, 2.5],
  ];
  for (final c in cases) {
    final jdUt = julianDay(c[0].toInt(), c[1].toInt(), c[2] + c[3] / 24.0);
    final tt = ttFromUt(jdUt, c[0].toInt());
    print('DATE ${c[0].toInt()}-${c[1].toInt()}-${c[2].toInt()}T${c[3]}');
    print('Sun ${sunLongitude(tt)}');
    print('Moon ${moonPosition(tt)[0]}');
    for (final k in planetElements) {
      if (k.name == 'Earth') continue;
      print('${k.name} ${planetLongitude(k, tt)}');
    }
  }
}