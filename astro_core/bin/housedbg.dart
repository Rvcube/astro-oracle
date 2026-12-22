import 'package:astro_core/astro_core.dart';
void main() {
  const cases = <List<double>>[
    [2026, 12, 22, 8.4833333, 55.0, 37.0],
    [2000, 3, 20, 12.0, 55.75, 37.6],
    [1985, 7, 4, 2.0, -33.87, 151.2],
    [2040, 11, 2, 18.5, 60.0, 30.0],
    [1970, 1, 1, 6.0, 10.0, 77.0],
  ];
  for (final c in cases) {
    final jdUt = julianDay(c[0].toInt(), c[1].toInt(), c[2] + c[3] / 24.0);
    final tt = ttFromUt(jdUt, c[0].toInt());
    final t = (tt - 2451545.0) / 36525.0;
    final eps = apparentObliquity(t);
    final lstDeg = lst(gmst(jdUt, t), c[5]);
    final pl = placidusKoch(lstDeg, c[4], eps);
    print('CASE ${c[0]}-${c[1]}-${c[2]} lat${c[4]} lon${c[5]}');
    for (var i = 0; i < 12; i++) {
      print('C${i + 1} ${pl[i].toStringAsFixed(4)}');
    }
  }
}
