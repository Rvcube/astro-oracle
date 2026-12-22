import 'package:astro_core/astro_core.dart';
void main() {
  final natal = Chart.of(const ChartInput(1990, 5, 15, 8.5 + 3, 55.75, 37.6, 'Moscow'));
  // note: hourUt must be UT; 11:30 MSK = 08:30 UT
  final n = Chart.of(const ChartInput(1990, 5, 15, 8.5, 55.75, 37.6, 'Moscow'));
  for (final b in n.bodies) {
    print('${b.nameRu.padRight(9)} ${b.formatted}${b.retroMark}  h${b.house}');
  }
  for (final a in n.aspects) {
    print('ASP ${bodyNamesRu[a.a]}-${bodyNamesRu[a.b]} ${a.name} orb ${a.orb.toStringAsFixed(1)}${a.applying ? '' : ' sep'}');
  }
  final tr = transits(n, const ChartInput(2026, 12, 22, 8.4833, 55.75, 37.6, 'Moscow'));
  print('--- transits 2026-12-22, aspects to natal: ${tr.aspectsToNatal.length}');
  for (final a in tr.aspectsToNatal.take(8)) {
    print('TR ${bodyNamesRu[a.a]}->${bodyNamesRu[a.b]} ${a.name} orb ${a.orb.toStringAsFixed(1)}');
  }
  print('--- progressed Sun at 36.5y: ${formatDegree(progressedLongitude(n, 'Sun', 36.5))}');
  print('--- solar arc Sun at 36.5y: ${formatDegree(solarArcLongitude(n, 'Sun', 36.5))}');
}
