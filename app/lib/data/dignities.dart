/// Essential dignities of the planets (classical scheme).
/// Sign indices: 0 Aries ... 11 Pisces.
const Map<String, List<int>> kDomicile = {
  'Sun': [4],
  'Moon': [3],
  'Mercury': [2, 5],
  'Venus': [1, 6],
  'Mars': [0, 7],
  'Jupiter': [8, 11],
  'Saturn': [9, 10],
  'Uranus': [10],
  'Neptune': [11],
  'Pluto': [7],
};

const Map<String, int> kExaltation = {
  'Sun': 0,
  'Moon': 1,
  'Mercury': 5,
  'Venus': 11,
  'Mars': 9,
  'Jupiter': 3,
  'Saturn': 6,
  // Modern additions used in some schools:
  'Uranus': 4,
  'Neptune': 1,
};

/// Russian status of a planet in a sign: обитель / экзальтация /
/// изгнание (detriment) / падение (fall) / пребегрин (peregrine).
String dignityStatus(String key, int signIdx) {
  final dom = kDomicile[key];
  if (dom != null && dom.contains(signIdx)) return 'обитель';
  final ex = kExaltation[key];
  if (ex == signIdx) return 'экзальтация';
  if (dom != null && dom.contains((signIdx + 6) % 12)) return 'изгнание';
  if (ex != null && ex == (signIdx + 6) % 12) return 'падение';
  return 'пребегрин';
}