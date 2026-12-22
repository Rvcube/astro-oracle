import 'package:astro_core/astro_core.dart';

/// Prototype: compute chart for the screenshot reference moment:
/// 2026-12-22 11:29 GMT+3, 55N 37E (Moscow), Placidus.
/// Expected (from AstroVizor screenshot):
///   Sun 00 Aqu 30-31, Moon 06 Tau 34, Mercury 24 Sag 39,
///   Venus 14 Cap 14, Mars 08 Leo 17, Jupiter 26 Cancer 53 R, Saturn 08 Ari 03.
void main() {
  const year = 2026, month = 12, day = 22;
  const utHours = 8 + 29 / 60.0; // 11:29 GMT+3 -> UT 8:29
  const lat = 55.0, lonE = 37.0;

  final jdUt = julianDay(year, month, day + utHours / 24.0);
  final tt = ttFromUt(jdUt, year);
  print('JD(UT) = $jdUt');
  print('JD(TT) = $tt');

  final t = (tt - 2451545.0) / 36525.0;
  final eps = apparentObliquity(t);
  final gm = gmst(jdUt, t);
  final lstDeg = lst(gm, lonE);
  print('Obliquity = ${eps.toStringAsFixed(4)}');
  print('LST = ${lstDeg.toStringAsFixed(4)}');

  // Sun & Moon
  final sunLon = sunLongitude(tt);
  final moon = moonPosition(tt);
  print('Sun    ${formatDegree(sunLon)}');
  print('Moon   ${formatDegree(moon[0])} (lat ${moon[1].toStringAsFixed(3)})');

  // Planets
  for (final k in planetElements) {
    if (k.name == 'Earth') continue;
    final l = planetLongitude(k, tt);
    final retro = planetRetrograde(k, tt);
    print('${k.name.padRight(8)} ${formatDegree(l)}${retro ? ' R' : ''}');
  }

  // Houses
  print('');
  final [mc0, asc0] = angles(lstDeg, lat, eps);
  for (final sys in ['placidus', 'koch', 'whole', 'equal']) {
    final cusps = switch (sys) {
      'placidus' => placidusKoch(lstDeg, lat, eps),
      'koch' => placidusKoch(lstDeg, lat, eps, koch: true),
      'whole' => wholeSign(asc0),
      _ => equalFromAsc(asc0),
    };
    print('$sys: ASC/MC = ${formatDegree(cusps[0])} / ${formatDegree(cusps[9])}');
  }

  final [mc, asc] = [mc0, asc0];
  final ws = wholeSign(asc);
  final eq = equalFromAsc(asc);
  print('');
  print('ASC=${formatDegree(asc)}  MC=${formatDegree(mc)}');
  print('WholeSign cusps: ${ws.map(formatDegree).join(', ')}');
  print('Equal cusps:     ${eq.map(formatDegree).join(', ')}');
  final plc = placidusKoch(lstDeg, lat, eps);
  print('Placidus cusps:  ${plc.map(formatDegree).join(', ')}');

  // Aspects (Sun..Saturn + Moon)
  final bodies = <String, double>{
    'Sun': sunLon,
    'Moon': moon[0],
    for (final k in planetElements)
      if (k.name != 'Earth') k.name: planetLongitude(k, tt),
  };
  final names = bodies.keys.toList();
  final lons = names.map((n) => bodies[n]!).toList();
  final hits = findAspects(lons);
  print('');
  for (final h in hits) {
    print('${names[h.a]} - ${names[h.b]}: ${h.def.name} '
        '(orb ${h.orbUsed.toStringAsFixed(1)}, ${h.applying ? 'applying' : 'separating'})');
  }
}