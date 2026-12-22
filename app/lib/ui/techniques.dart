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

/// Solar return: the most recent birthday (natal date & clock time)
/// that is not later than [base].
DateTime solarReturnMoment(DateTime natal, DateTime base) {
  DateTime at(int year) => DateTime(
      year, natal.month, natal.day, natal.hour, natal.minute, natal.second);
  var t = at(base.year);
  if (t.isAfter(base)) t = at(base.year - 1);
  return t;
}
