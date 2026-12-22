/// Saved chart profile (plain maps stored in Hive).
class SavedChart {
  final String id;
  final String name;
  final int year, month, day;
  final int hour, minute;
  final double tzOffsetHours; // hours east of UTC
  final double lat, lon;
  final String placeName;

  const SavedChart({
    required this.id,
    required this.name,
    required this.year,
    required this.month,
    required this.day,
    required this.hour,
    required this.minute,
    required this.tzOffsetHours,
    required this.lat,
    required this.lon,
    required this.placeName,
  });

  double get hourUt => hour + minute / 60.0 - tzOffsetHours;

  String get dateLabel =>
      '${day.toString().padLeft(2, '0')}.'
      '${month.toString().padLeft(2, '0')}.'
      '$year ${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'year': year,
        'month': month,
        'day': day,
        'hour': hour,
        'minute': minute,
        'tz': tzOffsetHours,
        'lat': lat,
        'lon': lon,
        'place': placeName,
      };

  factory SavedChart.fromMap(Map<String, dynamic> m) => SavedChart(
        id: m['id'] as String,
        name: m['name'] as String,
        year: m['year'] as int,
        month: m['month'] as int,
        day: m['day'] as int,
        hour: m['hour'] as int,
        minute: m['minute'] as int,
        tzOffsetHours: (m['tz'] as num).toDouble(),
        lat: (m['lat'] as num).toDouble(),
        lon: (m['lon'] as num).toDouble(),
        placeName: m['place'] as String,
      );
}