import 'dart:async';
import 'package:flutter/material.dart';
import '../main.dart';
import '../data/chart_storage.dart';
import '../models/saved_chart.dart';
import 'chart_detail_screen.dart';
import 'chart_form_screen.dart';
import 'chart_wheel.dart';
import 'wheel_tap.dart';
import 'time_header.dart';
import 'techniques.dart';
import 'wheel_extras.dart';
import 'graphs.dart';
import '../data/city_search.dart';
import '../data/fixed_stars.dart';
import '../data/dignities.dart';
import '../data/periods.dart';
import 'package:astro_core/astro_core.dart';

/// Home screen: the wheel for the CURRENT moment right away, an interactive
/// time display (tap a unit -> arrows/swipe change only that unit), view
/// modes (map 1 / map 2 solo, both side by side, overlay) and the second
/// map's role (saved / transit / direct / progression / synastry / solar),
/// plus the ≡ menu with saved charts and new-chart entry.
class ChartListScreen extends StatefulWidget {
  const ChartListScreen({super.key});

  @override
  State<ChartListScreen> createState() => _ChartListScreenState();
}

enum _HomeView { solo1, solo2, both, overlay, composite }

class _ChartListScreenState extends State<ChartListScreen> {
  List<SavedChart> _charts = [];
  Timer? _tick;
  WheelStepUnit _unit = WheelStepUnit.hour;
  double _off1Min = 0; // time shift of wheel 1, in minutes
  double _off2Min = 0; // time shift of wheel 2, in minutes
  String? _slot1; // null = now; kNowId = now; else saved id
  SecondRole _role2 = SecondRole.transit;
  String? _saved2Id;
  _HomeView _view = _HomeView.solo1;
  ({String name, double lat, double lon})? _customPlace;
  int _houseSystem = 0; // 0 Placidus, 1 Koch, 2 Equal, 3 Whole sign
  bool _timeArmed = false; // wheel/swipe time control only after a unit tap
  int _zodiac = 0; // 0 Tropical, 1 Sidereal (Lahiri)
  /// Body keys hidden from the wheels via the "Планеты и светила" submenu.
  /// Lilith and the nodes start off; the core planets start on.
  final Set<String> _hidden = <String>{'Lilith', 'NodeN', 'NodeS'};

  static const _stateKey = 'home_state';

  void _loadState() {
    try {
      final m = ChartStorage.state(_stateKey);
      if (m == null) return;
      _slot1 = m['slot1'] as String?;
      _role2 = SecondRole.values.firstWhere((r) => r.name == m['role2'],
          orElse: () => SecondRole.transit);
      _saved2Id = m['saved2'] as String?;
      _off1Min = (m['off1'] as num?)?.toDouble() ?? 0;
      _off2Min = (m['off2'] as num?)?.toDouble() ?? 0;
      _view = _HomeView.values.firstWhere((v) => v.name == m['view'],
          orElse: () => _HomeView.solo1);
    } catch (_) {
      // corrupt state: ignore, keep defaults.
    }
  }

  void _saveState() {
    ChartStorage.putState(_stateKey, {
      'slot1': _slot1,
      'role2': _role2.name,
      'saved2': _saved2Id,
      'off1': _off1Min,
      'off2': _off2Min,
      'view': _view.name,
    });
  }

  @override
  void initState() {
    super.initState();
    _loadState();
    _reload();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _reload() => setState(() => _charts = ChartStorage.all());

  void _openDetail(SavedChart c) {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ChartDetailScreen(chart: c)));
  }

  void _openForm() {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ChartFormScreen(onSaved: _reload)));
  }

  double _snapWith(WheelStepUnit u, double offsetMin, double dy) {
    final um = wheelUnitMinutes(u);
    // Smooth accumulation without per-event quantization (no jerks);
    // slower step than before.
    return offsetMin + dy * 0.12 * um;
  }

  SavedChart? _byId(String? id) {
    if (id == null || id == kNowId) return null;
    for (final c in _charts) {
      if (c.id == id) return c;
    }
    return null;
  }

  // --- the two wheels -------------------------------------------------

  /// Wheel 1: its chart + its moment.
  (Chart, DateTime) _wheel1() => _adjT(_wheel1Raw());

  (Chart, DateTime) _wheel1Raw() {
    final now = DateTime.now();
    final saved = _byId(_slot1);
    DateTime base;
    ChartInput input;
    if (saved == null) {
      base = now.add(Duration(milliseconds: (_off1Min * 60000).round()));
      final u = base.toUtc();
      input = ChartInput(
          u.year,
          u.month,
          u.day,
          u.hour + u.minute / 60.0 + u.second / 3600.0,
          _lat(),
          _lon(),
          '');
    } else {
      base = DateTime(saved.year, saved.month, saved.day, saved.hour,
              saved.minute)
          .add(Duration(milliseconds: (_off1Min * 60000).round()));
      // The saved clock time is LOCAL to its place: subtract its timezone
      // (plus the user offset) to get UT, instead of the browser's zone.
      final wallUtc = DateTime.utc(
              saved.year, saved.month, saved.day, saved.hour, saved.minute)
          .subtract(Duration(minutes: (saved.tzOffsetHours * 60).round()))
          .add(Duration(milliseconds: (_off1Min * 60000).round()));
      input = ChartInput(
          wallUtc.year,
          wallUtc.month,
          wallUtc.day,
          wallUtc.hour + wallUtc.minute / 60.0 + wallUtc.second / 3600.0,
          _lat(),
          _lon(),
          '');
    }
    final chart = Chart.of(input);
    return (chart, base);
  }

  /// Wheel 2: derived from its role; returns chart + its moment.
  (Chart, DateTime) _wheel2() => _adjT(_wheel2Raw());

  (Chart, DateTime) _wheel2Raw() {
    final (chart1, moment1) = _wheel1Raw();
    final off2 = _off2Min;
    switch (_role2) {
      case SecondRole.transit:
        final now = DateTime.now()
            .add(Duration(milliseconds: (off2 * 60000).round()));
        final u = now.toUtc();
        return (
            Chart.of(ChartInput(
                u.year,
                u.month,
                u.day,
                u.hour + u.minute / 60.0 + u.second / 3600.0,
                _lat(),
                _lon(),
                '')),
            now);
      case SecondRole.progress:
      case SecondRole.direct:
        final saved = _byId(_slot1);
        final natal = saved == null
            ? DateTime.now()
            : DateTime(saved.year, saved.month, saved.day, saved.hour,
                saved.minute);
        final years = moment1.difference(natal).inDays / 365.2425;
        final lons = [
          for (final k in bodyKeys)
            _role2 == SecondRole.direct
                ? solarArcLongitude(chart1, k, years)
                : progressedLongitude(chart1, k, years)
        ];
        return (Chart.fromLons(chart1.input, lons, chart1.houses), moment1);
      case SecondRole.solar:
        final natMid = DateTime(chart1.input.year, chart1.input.month,
            chart1.input.day, chart1.input.hourUt.floor());
        // The solar year in force at the moment set for map 2.
        final base2 = DateTime.now()
            .add(Duration(milliseconds: (off2 * 60000).round()))
            .toUtc();
        final sm = solarReturnMoment(natMid, base2);
        final u = sm.toUtc();
        return (
            Chart.of(ChartInput(
                u.year,
                u.month,
                u.day,
                u.hour + u.minute / 60.0 + u.second / 3600.0,
                _lat(),
                _lon(),
                '')),
            sm);
      case SecondRole.saved:
      case SecondRole.synastry:
        final saved = _byId(_saved2Id);
        if (saved == null) {
          final now = DateTime.now()
              .add(Duration(milliseconds: (off2 * 60000).round()));
          final u = now.toUtc();
          return (
              Chart.of(ChartInput(
                  u.year,
                  u.month,
                  u.day,
                  u.hour + u.minute / 60.0 + u.second / 3600.0,
                  _lat(),
                  _lon(),
                  '')),
              now);
        }
        final t = DateTime(saved.year, saved.month, saved.day,
                saved.hour, saved.minute)
            .add(Duration(milliseconds: (off2 * 60000).round()));
        return (
            Chart.of(ChartInput(
                saved.year,
                saved.month,
                saved.day,
                saved.hourUt + off2 / 60.0,
                saved.lat,
                saved.lon,
                '')),
            t);
    }
  }

  List<OverlayAspect> _cross(List<double> a, List<double> b) {
    final out = <OverlayAspect>[];
    for (final la in a) {
      for (final lb in b) {
        final d = (la - lb) % 360.0;
        final dd = d < 180 ? d : 360.0 - d;
        for (final asp in majorAspects) {
          if ((dd - asp.angle).abs() <= asp.orb) {
            out.add(OverlayAspect(la, lb, asp.angle));
            break;
          }
        }
      }
    }
    return out;
  }

  double _lat() => _customPlace?.lat ??
      _primarySaved()?.lat ??
      (_charts.isEmpty ? 55.75 : _charts.first.lat);
  double _lon() => _customPlace?.lon ??
      _primarySaved()?.lon ??
      (_charts.isEmpty ? 37.62 : _charts.first.lon);
  SavedChart? _primarySaved() => _byId(_slot1) ?? _byId(_saved2Id);
  String _place() => _customPlace?.name ??
      _primarySaved()?.placeName ??
      'Москва';

  /// Composite chart: midpoints of the two charts' planets and cusps.
  Chart _composite(Chart a, Chart b) {
    double mid(double x, double y) {
      final d = ((y - x + 540) % 360.0) - 180.0;
      return (x + d / 2.0) % 360.0;
    }
    final lons = <double>[];
    for (final k in bodyKeys) {
      lons.add(mid(a.body(k).lon, b.body(k).lon));
    }
    final houses = <double>[];
    for (var i = 0; i < 12; i++) {
      houses.add(mid(a.houses[i], b.houses[i]));
    }
    return Chart.fromLons(a.input, lons, houses);
  }

  // --- menus ------------------------------------------------------------

  void _openMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Мои карты',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              if (_charts.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Пока нет сохранённых карт.',
                      style: TextStyle(color: kMuted)),
                ),
              for (final kind in const ['natal', 'event']) ...[
                if (_charts.any((c) => c.kind == kind))
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 2),
                    child: Text(
                        kind == 'natal' ? 'Нативы' : 'События',
                        style: const TextStyle(
                            color: kMuted, fontSize: 12)),
                  ),
                for (final c in _charts.where((c) => c.kind == kind))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.name,
                      style: const TextStyle(
                          color: kText, fontSize: 16)),
                  subtitle: Text('${c.dateLabel}  ·  ${c.placeName}',
                      style: const TextStyle(
                          color: kMuted, fontSize: 12)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: kMuted),
                    onPressed: () async {
                      await ChartStorage.delete(c.id);
                      _reload();
                      setSheet(() {});
                    },
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openDetail(c);
                  },
                ),
              ],
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.add_circle, color: kAccent),
                title: const Text('Создать новую карту',
                    style: TextStyle(color: kText, fontSize: 16)),
                onTap: () {
                  Navigator.pop(ctx);
                  _openForm();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickSlot1() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Карта 1 — источник',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              RadioListTile<String>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: kAccent,
                title: const Text('Сейчас (текущее время)',
                    style: TextStyle(color: kText, fontSize: 15)),
                value: kNowId,
                groupValue: _slot1,
                onChanged: (v) {
                  setState(() => _slot1 = v);
                  Navigator.pop(ctx);
                },
              ),
              for (final c in _charts)
                RadioListTile<String>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: kAccent,
                  title: Text(c.name,
                      style: const TextStyle(
                          color: kText, fontSize: 15)),
                  subtitle: Text('${c.dateLabel}  ·  ${c.placeName}',
                      style: const TextStyle(
                          color: kMuted, fontSize: 12)),
                  value: c.id,
                  groupValue: _slot1,
                  onChanged: (v) {
                    setState(() => _slot1 = v);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickSlot2() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Карта 2 — роль',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final r in kSecondRoles)
                RadioListTile<SecondRole>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: kAccent,
                  title: Text(secondRoleNames[r]!,
                      style: const TextStyle(color: kText, fontSize: 15)),
                  value: r,
                  groupValue: _role2,
                  onChanged: (v) {
                    setState(() => _role2 = v ?? SecondRole.saved);
                    setSheet(() {});
                  },
                ),
              const Divider(),
              const Text(
                  'Сохранённые карты (для ролей «Из готовых» и «Синастрия»)',
                  style: TextStyle(color: kMuted, fontSize: 12)),
              RadioListTile<String>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: kAccent,
                title: const Text('Сейчас (текущее время)',
                    style: TextStyle(color: kText, fontSize: 15)),
                value: kNowId,
                groupValue: _saved2Id,
                onChanged: (v) {
                  setState(() => _saved2Id = v);
                  setSheet(() {});
                },
              ),
              for (final c in _charts)
                RadioListTile<String>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: kAccent,
                  title: Text(c.name,
                      style: const TextStyle(
                          color: kText, fontSize: 15)),
                  subtitle: Text('${c.dateLabel}  ·  ${c.placeName}',
                      style: const TextStyle(
                          color: kMuted, fontSize: 12)),
                  value: c.id,
                  groupValue: _saved2Id,
                  onChanged: (v) {
                    setState(() => _saved2Id = v);
                    setSheet(() {});
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // --- icon menus ---------------------------------------------------------

  void _openViewMenu() {
    void set(_HomeView v) {
      Navigator.pop(context);
      setState(() => _view = v);
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Режимы просмотра',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
            ),
            ListTile(
                leading: const Icon(Icons.star, color: kAccent),
                title: const Text('Карта 1',
                    style: TextStyle(color: kText)),
                onTap: () => set(_HomeView.solo1)),
            ListTile(
                leading: const Icon(Icons.star_outline, color: kMuted),
                title: const Text('Карта 2',
                    style: TextStyle(color: kText)),
                onTap: () => set(_HomeView.solo2)),
            ListTile(
                leading: const Icon(Icons.view_agenda, color: kAccent),
                title: const Text('Две карты',
                    style: TextStyle(color: kText)),
                subtitle: const Text('два колеса рядом',
                    style: TextStyle(color: kMuted, fontSize: 12)),
                onTap: () => set(_HomeView.both)),
            ListTile(
                leading: const Icon(Icons.layers, color: kAccent),
                title: const Text('Совмещённая карта',
                    style: TextStyle(color: kText)),
                onTap: () => set(_HomeView.overlay)),
            ListTile(
                leading: const Icon(Icons.merge, color: kAccent),
                title: const Text('Композитная карта',
                    style: TextStyle(color: kText)),
                subtitle: const Text('середина планет и домов двух карт',
                    style: TextStyle(color: kMuted, fontSize: 12)),
                onTap: () => set(_HomeView.composite)),
            ListTile(
                leading: const Icon(Icons.swap_vert, color: kAccent),
                title: const Text('Поменять карты местами',
                    style: TextStyle(color: kText)),
                onTap: () {
                  Navigator.pop(ctx);
                  _swapMaps();
                }),
            ListTile(
                leading: const Icon(Icons.tune, color: kMuted),
                title: const Text('Настройки вида карты',
                    style: TextStyle(color: kText)),
                onTap: () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Настройки вида — в разработке')));
                }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _openStubMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ещё',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
            ),
            ListTile(
              leading: const Icon(Icons.grid_on, color: kAccent),
              title: const Text('Дома',
                  style: TextStyle(color: kText)),
              subtitle: Text(
                  'система домов: ${const ['Пласцидус', 'Кох', 'Равнодомный', 'Целый знак'][_houseSystem]}',
                  style: const TextStyle(color: kMuted, fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                _openHousesMenu();
              },
            ),
            ListTile(
              leading: const Icon(Icons.all_inclusive, color: kAccent),
              title: const Text('Зодиак',
                  style: TextStyle(color: kText)),
              subtitle: Text(
                  _zodiac == 0 ? 'Тропический' : 'Сидерический (Лахири)',
                  style: const TextStyle(color: kMuted, fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                _openZodiacMenu();
              },
            ),
            ListTile(
              leading: const Icon(Icons.public, color: kAccent),
              title: const Text('Планеты и светила',
                  style: TextStyle(color: kText)),
              subtitle: const Text(
                  'какие тела показывать на карте',
                  style: TextStyle(color: kMuted, fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                _openPlanetsMenu();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Submenu of "Ещё": toggle every body shown on the wheel, including
  /// Lilith and the mean nodes.
  void _openPlanetsMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx2, setSheetState) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Планеты и светила',
                      style: TextStyle(
                          color: kAccent,
                          fontSize: 18,
                          fontWeight: FontWeight.w600)),
                ),
                for (final (key, name) in WheelExtras.toggleOrder)
                  CheckboxListTile(
                    value: !_hidden.contains(key),
                    activeColor: kAccent,
                    checkColor: kBg,
                    dense: true,
                    title: Text(name,
                        style: const TextStyle(color: kText)),
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _hidden.remove(key);
                        } else {
                          _hidden.add(key);
                        }
                      });
                      setSheetState(() {});
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openAnalysisMenu() {
    final (chart1, moment1) = _wheel1();
    final saved = _primarySaved();
    void openTab(int idx) {
      Navigator.pop(context);
      if (saved == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Сохраните карту, чтобы открыть разделы.')));
        return;
      }
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  ChartDetailScreen(chart: saved, initialTab: idx)));
    }
    void showSheet(Widget Function() w) {
      Navigator.pop(context);
      showModalBottomSheet(
          context: context,
          backgroundColor: kCard,
          isScrollControlled: true,
          builder: (ctx) => SafeArea(child: w()));
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Разделы карты',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
            ),
            ListTile(
                leading: const Icon(Icons.brightness_2, color: kAccent),
                title: const Text('Планеты',
                    style: TextStyle(color: kText)),
                onTap: () => openTab(1)),
            ListTile(
                leading: const Icon(Icons.grid_on, color: kAccent),
                title: const Text('Дома',
                    style: TextStyle(color: kText)),
                onTap: () => openTab(2)),
            ListTile(
                leading: const Icon(Icons.timeline, color: kAccent),
                title: const Text('Аспекты',
                    style: TextStyle(color: kText)),
                onTap: () => openTab(3)),
            ListTile(
                leading: const Icon(Icons.explore, color: kAccent),
                title: const Text('Транзиты',
                    style: TextStyle(color: kText)),
                onTap: () => openTab(4)),
            ListTile(
                leading: const Icon(Icons.verified, color: kAccent),
                title: const Text('Достоинства планет',
                    style: TextStyle(color: kText)),
                onTap: () => showSheet(() => _dignitiesBody(chart1))),
            ListTile(
                leading: const Icon(Icons.history, color: kAccent),
                title: const Text('Планетарные периоды',
                    style: TextStyle(color: kText)),
                subtitle: const Text('от текущего момента',
                    style: TextStyle(color: kMuted)),
                onTap: () => showSheet(() => _firdariaBody())),
            ListTile(
                leading: const Icon(Icons.sync_alt, color: kAccent),
                title: const Text('Анализ синастрии',
                    style: TextStyle(color: kText)),
                onTap: () => showSheet(() => _synastryBody())),
            ListTile(
                leading: const Icon(Icons.link, color: kAccent),
                title: const Text('Цепочки планет',
                    style: TextStyle(color: kText)),
                onTap: () => showSheet(() => _chainsBody())),
            ListTile(
                leading: const Icon(Icons.calendar_month, color: kAccent),
                title: const Text('Календарь фаз Луны',
                    style: TextStyle(color: kText)),
                onTap: () => showSheet(() => _calendarBody())),
            ListTile(
                leading: const Icon(Icons.star_half, color: kAccent),
                title: const Text('Звёзды',
                    style: TextStyle(color: kText)),
                subtitle: const Text(
                    'неподвижные звёзды в соединении с планетами',
                    style: TextStyle(color: kMuted, fontSize: 12)),
                onTap: () => showSheet(() => _starsBody(chart1, moment1))),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _dignitiesBody(Chart c) {
    return StatefulBuilder(builder: (ctx, _) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Достоинства планет',
                style: TextStyle(
                    color: kAccent,
                    fontSize: 18,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            for (final b in c.bodies)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(
                      width: 90,
                      child: Text(b.nameRu,
                          style: const TextStyle(color: kText))),
                  Expanded(
                      child: Text(
                          '${signsRu[(b.lon ~/ 30) % 12]}  '
                          '${formatDegree(b.lon)}  ·  '
                          '${dignityStatus(b.key, (b.lon ~/ 30) % 12)}',
                          style: const TextStyle(color: kMuted))),
                ]),
              ),
          ],
        ));
  }

  /// Planetary periods from the CURRENT moment; sub-periods fold inside
  /// their major period (tap a ◆ row to expand/collapse).
  Widget _firdariaBody() {
    final (_, moment1) = _wheel1();
    var variant = FirdariaVariant.hand;
    final open = <int>{}; // opened major-period groups
    return StatefulBuilder(builder: (ctx, setSheet) {
      // UT moment: the periods engine reads components as UT.
      final saved = _byId(_slot1);
      final base = saved == null
          ? moment1.toUtc()
          : DateTime.utc(saved.year, saved.month, saved.day, saved.hour,
                  saved.minute)
              .subtract(
                  Duration(minutes: (saved.tzOffsetHours * 60).round()))
              .add(Duration(milliseconds: (_off1Min * 60000).round()));
      final periods = firdaria(base, variant, lat: _lat(), lonEast: _lon());
      String fmt(DateTime t) =>
          '${t.day.toString().padLeft(2, '0')}.'
          '${t.month.toString().padLeft(2, '0')}.'
          '${t.year}';
      final groups = <List<Period>>[];
      for (final p in periods) {
        if (p.isMajor || groups.isEmpty) {
          groups.add([p]);
        } else {
          groups.last.add(p);
        }
      }
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Планетарные периоды (от текущего момента)',
              style: TextStyle(
                  color: kAccent,
                  fontSize: 18,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final v in FirdariaVariant.values)
                ChoiceChip(
                  label: Text(kFirdariaVariantNames[v]!,
                      style:
                          const TextStyle(color: kText, fontSize: 12)),
                  selected: variant == v,
                  visualDensity: VisualDensity.compact,
                  backgroundColor: kCard,
                  selectedColor: kAccent.withValues(alpha: 0.25),
                  side: const BorderSide(color: kMuted),
                  onSelected: (_) => setSheet(() => variant = v),
                ),
            ],
          ),
          if (variant == FirdariaVariant.vimshottari)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  'Накшатра Луны: ${vimshottariNakshatra(base)}  '
                  '(сидерический зодиак, аянамша Лахири)',
                  style: const TextStyle(color: kMuted, fontSize: 12)),
            ),
          const SizedBox(height: 10),
          for (var gi = 0; gi < groups.length; gi++)
            Column(
              children: [
                InkWell(
                  onTap: () => setSheet(() => open.contains(gi)
                      ? open.remove(gi)
                      : open.add(gi)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Icon(open.contains(gi)
                          ? Icons.expand_more
                          : Icons.chevron_right,
                          color: kAccent,
                          size: 18),
                      const SizedBox(width: 4),
                      Expanded(
                          child: Text(
                              '◆ ${groups[gi].first.ruler}:  '
                              '${fmt(groups[gi].first.start)} — '
                              '${fmt(groups[gi].first.end)}',
                              style: const TextStyle(
                                  color: kText, fontSize: 14))),
                    ]),
                  ),
                ),
                if (open.contains(gi))
                  for (final p in groups[gi].skip(1))
                    Padding(
                      padding: const EdgeInsets.only(left: 26, top: 2),
                      child: Text(
                          '   ${p.ruler}:  ${fmt(p.start)} — ${fmt(p.end)}',
                          style: const TextStyle(
                              color: kMuted, fontSize: 12)),
                    ),
              ],
            ),
        ],
      );
    });
  }

  /// Synastry: cross-aspects between the planets of map 1 and map 2.
  Widget _synastryBody() {
    final (c1, m1) = _wheel1();
    final (c2, m2) = _wheel2();
    final table = <(double, String, double)>[
      (0.0, 'Соединение', 8.0),
      (60.0, 'Секстиль', 5.0),
      (90.0, 'Квадрат', 7.0),
      (120.0, 'Трин', 8.0),
      (180.0, 'Оппозиция', 8.0),
    ];
    final rows = <String>[];
    final edges = <(int, int, double, double)>[];
    for (var i1 = 0; i1 < c1.bodies.length; i1++) {
      for (var i2 = 0; i2 < c2.bodies.length; i2++) {
        final b1 = c1.bodies[i1];
        final b2 = c2.bodies[i2];
        final d = angularDistance(b1.lon, b2.lon);
        for (final (angle, name, orb) in table) {
          if ((d - angle).abs() <= orb) {
            rows.add('${b1.nameRu} — ${b2.nameRu}: $name  '
                '(орб ${(d - angle).abs().toStringAsFixed(1)}°)');
            edges.add((i1, i2, angle, (d - angle).abs()));
          }
        }
      }
    }
    if (rows.isEmpty) rows.add('Между картами нет мажорных аспектов');
    return _listBodyWithGraph(
        'Синастрия: карта 1 × карта 2',
        SynastryGraph(c1.bodies, c2.bodies, edges),
        rows);
  }

  /// Planet chains: groups of planets connected by aspects of map 1.
  Widget _chainsBody() {
    final (c1, m1) = _wheel1();
    final adj = List<List<PlanetAspect>>.generate(
        c1.bodies.length, (_) => <PlanetAspect>[]);
    for (final a in c1.aspects) {
      adj[a.a].add(a);
      adj[a.b].add(a);
    }
    final seen = List<bool>.filled(c1.bodies.length, false);
    final rows = <String>[];
    final comps = <List<int>>[];
    for (var i = 0; i < c1.bodies.length; i++) {
      if (seen[i] || adj[i].isEmpty) continue;
      final stack = [i];
      final comp = <int>[];
      seen[i] = true;
      while (stack.isNotEmpty) {
        final v = stack.removeLast();
        comp.add(v);
        for (final a in adj[v]) {
          final w = a.a == v ? a.b : a.a;
          if (!seen[w]) {
            seen[w] = true;
            stack.add(w);
          }
        }
      }
      comp.sort((x, y) => c1.bodies[x].lon.compareTo(c1.bodies[y].lon));
      comps.add(comp);
      rows.add(comp.map((x) => c1.bodies[x].nameRu).join(' — '));
      for (var x = 0; x < comp.length - 1; x++) {
        for (final a in adj[comp[x]]) {
          final w = a.a == comp[x] ? a.b : a.a;
          if (w == comp[x + 1]) {
            rows.add('   ${c1.bodies[comp[x]].nameRu} ${a.name} '
                '${c1.bodies[comp[x + 1]].nameRu}');
            break;
          }
        }
      }
    }
    if (rows.isEmpty) rows.add('Нет связанных планет');
    return _listBodyWithGraph(
        'Цепочки планет', ChainsGraph(c1, comps, adj), rows);
  }

  /// Lunar phase calendar for the next 30 days.
  Widget _calendarBody() {
    final (_, moment1) = _wheel1();
    final rows = <String>[];
    for (var i = 0; i < 30; i++) {
      final d = moment1.add(Duration(days: i));
      final jd = julianDay(d.year, d.month, d.day.toDouble());
      final tt = ttFromUt(jd, d.year);
      final sun = sunLongitude(tt);
      final moon = moonPosition(tt)[0];
      final ph = norm360(moon - sun);
      final name = ph < 22.5 || ph >= 337.5
          ? 'Новолуние'
          : ph < 67.5
              ? 'Растущий серп'
              : ph < 112.5
                  ? 'Первая четверть'
                  : ph < 157.5
                      ? 'Растущая луна'
                      : ph < 202.5
                          ? 'Полнолуние'
                          : ph < 247.5
                              ? 'Убывающая луна'
                              : ph < 292.5
                                  ? 'Последняя четверть'
                                  : 'Убывающий серп';
      rows.add('${d.day.toString().padLeft(2, '0')}.'
          '${d.month.toString().padLeft(2, '0')}.  $name  ·  '
          'Луна в ${signsRu[(moon ~/ 30).toInt() % 12]}');
    }
    return _plainListBody('Календарь фаз Луны (30 дней)', rows);
  }

  /// List body with a graph header above the textual rows.
  Widget _listBodyWithGraph(String title, Widget graph, List<String> rows) {
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(16),
      children: [
        Text(title,
            style: const TextStyle(
                color: kAccent,
                fontSize: 18,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        graph,
        const SizedBox(height: 12),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(r,
                style: const TextStyle(color: kText, fontSize: 13)),
          ),
      ],
    );
  }

  Widget _plainListBody(String title, List<String> rows) {
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(16),
      children: [
        Text(title,
            style: const TextStyle(
                color: kAccent,
                fontSize: 18,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(r,
                style: const TextStyle(color: kText, fontSize: 13)),
          ),
      ],
    );
  }

  Widget _starsBody(Chart c, DateTime moment) {
    final planets = {for (final b in c.bodies) b.nameRu: b.lon};
    // Wide orb: fixed stars drift (precession) and ephemerides differ,
    // so a 1° window missed real conjunctions like Rigel–Sun.
    final conj = findStarConjunctions(planets, moment.year, orb: 2.5);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Звёзды: соединения с планетами',
            style: TextStyle(
                color: kAccent,
                fontSize: 18,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        const Text('орбис 1°', style: TextStyle(color: kMuted, fontSize: 12)),
        const SizedBox(height: 8),
        if (conj.isEmpty)
          const Text('Нет соединений планет со звёздами в орбисе 1°.',
              style: TextStyle(color: kMuted)),
        for (final sc in conj)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
                '${sc.star.name}  ·  ${signsRu[(sc.lon ~/ 30) % 12]}  '
                '${formatDegree(sc.lon)}  ·  ${sc.planet}  '
                '(орб ${sc.orb.toStringAsFixed(1)}°)',
                style: const TextStyle(color: kText, fontSize: 13)),
          ),
      ],
    );
  }

  Future<void> _pickCity() async {
    final all = await CitySearch.loadOffline();
    if (!mounted) return;
    final controller = TextEditingController();
    var online = <City>[];
    await showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) {
            final results = CitySearch.searchOffline(
                all, controller.text);
            return Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.7,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            autofocus: true,
                            style: const TextStyle(color: kText),
                            decoration: const InputDecoration(
                              hintText: 'Город...',
                              hintStyle: TextStyle(color: kMuted),
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setSheet(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.search, color: kAccent),
                          onPressed: () async {
                            final res = await CitySearch.searchOnline(
                                controller.text);
                            setSheet(() => online = res);
                          },
                        ),
                      ]),
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final c in results)
                            ListTile(
                              dense: true,
                              title: Text(c.name,
                                  style: const TextStyle(
                                      color: kText, fontSize: 15)),
                              subtitle: Text(
                                  '${c.lat.toStringAsFixed(2)}  '
                                  '${c.lon.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      color: kMuted, fontSize: 12)),
                              onTap: () {
                                setState(() => _customPlace = (
                                    name: c.name,
                                    lat: c.lat,
                                    lon: c.lon));
                                Navigator.pop(ctx);
                              },
                            ),
                          for (final c in online)
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.cloud,
                                  size: 16, color: kMuted),
                              title: Text(c.name,
                                  style: const TextStyle(
                                      color: kText, fontSize: 15)),
                              onTap: () {
                                setState(() => _customPlace = (
                                    name: c.name,
                                    lat: c.lat,
                                    lon: c.lon));
                                Navigator.pop(ctx);
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // --- widgets -----------------------------------------------------------

  Widget _segChip(String label, bool on, VoidCallback onTap) =>
      ActionChip(
        backgroundColor: on ? kAccent.withValues(alpha: 0.25) : kCard,
        side: BorderSide(color: on ? kAccent : kMuted),
        labelStyle: TextStyle(color: on ? kText : kMuted, fontSize: 12),
        label: Text(label),
        onPressed: onTap,
      );

  @override
  Widget build(BuildContext context) {
    // Persist the home selections so reopening the app restores the last
    // state the user left the first chart in.
    _saveState();
    final (chart1, moment1) = _wheel1();
    final (chart2, moment2) = _wheel2();
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final uiScale = narrow ? 1.2 : 1.0;
    final segScale = narrow ? 0.85 : 1.0;
    final primaryT = _view == _HomeView.solo2 ? moment2 : moment1;

    void swipe1(WheelStepUnit u, double dy) => setState(() {
          _unit = u;
          _off1Min = _snapWith(u, _off1Min, dy);
        });
    void arrow1(WheelStepUnit u, int step) => setState(() {
          _unit = u;
          _off1Min += step * wheelUnitMinutes(u);
        });
    void swipe2(WheelStepUnit u, double dy) => setState(() {
          _unit = u;
          _off2Min = _snapWith(u, _off2Min, dy);
        });
    void arrow2(WheelStepUnit u, int step) => setState(() {
          _unit = u;
          _off2Min += step * wheelUnitMinutes(u);
        });

    Widget wheel(Chart c,
        {List<BodyPosition>? ovB,
        List<OverlayAspect>? ovA,
        List<double>? ovH,
        bool baseAsp = true,
        void Function(double)? drag}) =>
        Center(
          child: ChartWheel(
            chart: c,
            overlayBodies: ovB,
            overlayAspects: ovA,
            overlayHouses: ovH,
            showBaseAspects: baseAsp,
            extraBodies: WheelExtras.of(c),
            hidden: _hidden,
            onVerticalDrag: drag,
            onTap: (p, s) => handleWheelTap(
                pos: p,
                size: s,
                context: context,
                chart: c,
                ovBodies: ovB,
                ovAspects: ovA,
                ovHouses: ovH,
                baseAspects: baseAsp,
                extraBodies: WheelExtras.of(c),
                hidden: _hidden),
          ),
        );

    Widget body;
    switch (_view) {
      case _HomeView.solo1:
        body = wheel(chart1, drag: _timeArmed ? (dy) => swipe1(_unit, dy) : null);
      case _HomeView.solo2:
        body = wheel(chart2, drag: _timeArmed ? (dy) => swipe2(_unit, dy) : null);
      case _HomeView.overlay:
        body = wheel(chart1,
            ovB: chart2.bodies,
            ovH: chart2.houses,
            ovA: _cross(chart2.bodies.map((b) => b.lon).toList(),
                chart1.bodies.map((b) => b.lon).toList()),
            baseAsp: false,
            drag: _timeArmed ? (dy) => swipe1(_unit, dy) : null);
      case _HomeView.composite:
        body = wheel(_composite(chart1, chart2),
            drag: _timeArmed ? (dy) => swipe1(_unit, dy) : null);
      case _HomeView.both:
        body = LayoutBuilder(builder: (context, cons) {
          final wide = cons.maxWidth >= 560;
          Widget one(Chart c, String label, DateTime m,
              void Function(WheelStepUnit, double) sw,
              void Function(WheelStepUnit, int) ar, double w, double h) =>
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('$label  ·  ${_fmt(m)}',
                      style: const TextStyle(
                          color: kMuted, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center),
                  Transform.scale(
                      scale: 0.8,
                      child: TimeSegments(
                        t: m,
                        sel: _timeArmed ? _unit : null,
                        onSel: (u) => setState(() {
                          _unit = u;
                          _timeArmed = true;
                        }),
                        onSwipe: sw,
                        onArrow: ar,
                      )),
                  SizedBox(
                      width: w,
                      height: h,
                      child: wheel(c, drag: _timeArmed ? (dy) => sw(_unit, dy) : null),
                    ),
                ],
              );
          if (wide) {
            return Row(children: [
              Expanded(
                  child: one(chart1, 'Карта 1', moment1, swipe1, arrow1,
                      cons.maxWidth / 2 - 8, cons.maxHeight - 20)),
              const SizedBox(width: 8),
              Expanded(
                  child: one(chart2, 'Карта 2', moment2, swipe2, arrow2,
                      cons.maxWidth / 2 - 8, cons.maxHeight - 20)),
            ]);
          }
          final w = cons.maxWidth;
          final h = cons.maxHeight / 2 - 24;
          return SingleChildScrollView(
            child: Column(children: [
              one(chart1, 'Карта 1', moment1, swipe1, arrow1, w, h),
              one(chart2, 'Карта 2', moment2, swipe2, arrow2, w, h),
            ]),
          );
        });
    }

    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(uiScale)),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ASTRO_ORACLE'),
          actions: [
            IconButton(
              icon: const Icon(Icons.layers, color: kAccent),
              tooltip: 'Режимы просмотра',
              onPressed: _openViewMenu,
            ),
            IconButton(
              icon: const Icon(Icons.insights, color: kAccent),
              tooltip: 'Разделы карты',
              onPressed: _openAnalysisMenu,
            ),
            IconButton(
              icon: const Icon(Icons.more_horiz, color: kAccent),
              tooltip: 'Ещё',
              onPressed: _openStubMenu,
            ),
            IconButton(
              icon: const Icon(Icons.menu, color: kAccent),
              tooltip: 'Мои карты',
              onPressed: _openMenu,
            ),
          ],
        ),
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_timeArmed) setState(() => _timeArmed = false);
          },
          child: Column(
          children: [
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: TimeSegments(
                      t: primaryT,
                      sel: _timeArmed ? _unit : null,
                      scale: segScale,
                      onSel: (u) => setState(() {
                        _unit = u;
                        _timeArmed = true;
                      }),
                      onSwipe: _view == _HomeView.solo2 ? swipe2 : swipe1,
                      onArrow: _view == _HomeView.solo2 ? arrow2 : arrow1,
                    ),
                  ),
                  GestureDetector(
                    onTap: _pickCity,
                    child: Text(_place(),
                        style: const TextStyle(
                            color: kMuted, fontSize: 14,
                            decoration: TextDecoration.underline,
                            decorationColor: kMuted)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: GestureDetector(
                onTap: _openMapPicker,
                child: Row(children: [
                  Expanded(
                    child: Text(_modeTitle(),
                        style: const TextStyle(
                            color: kAccent,
                            fontSize: 16,
                            fontWeight: FontWeight.w600)),
                  ),
                  const Icon(Icons.unfold_more, color: kMuted, size: 18),
                ]),
              ),
            ),
            Expanded(child: body),
            Text(
                'Тап по цифрам — активировать единицу: после этого '
                'свайп/колесо мыши вращают время · тап по колесу — '
                'планеты/дома/аспекты · щипок — масштаб · два пальца — сдвиг',
                style: TextStyle(color: kMuted, fontSize: 11)),
            const SizedBox(height: 8),
          ],
        ),
        ),
      ),
    );
  }

  String _fmt(DateTime t) =>
      '${t.day.toString().padLeft(2, '0')}.'
      '${t.month.toString().padLeft(2, '0')}.'
      '${t.year} ${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';

  String _slotLabel(String? id) {
    if (id == null || id == kNowId) return 'Транзит';
    return _byId(id)?.name ?? 'Транзит';
  }

  String _modeTitle() {
    final l1 = _slotLabel(_slot1);
    final l2 = _role2 == SecondRole.saved || _role2 == SecondRole.synastry
        ? (_byId(_saved2Id)?.name ?? 'Транзит')
        : secondRoleNames[_role2]!;
    switch (_view) {
      case _HomeView.solo1:
        return 'Карта 1: $l1';
      case _HomeView.solo2:
        return 'Карта 2: $l2';
      case _HomeView.both:
        return 'Две карты: $l1 + $l2';
      case _HomeView.overlay:
        return 'Совмещение: $l1 + $l2';
      case _HomeView.composite:
        return 'Композит: $l1 + $l2';
    }
  }

  /// Zodiac shift (sidereal Lahiri) and house-system override on a chart.
  Chart _adjust(Chart c) {
    var base = c;
    if (_houseSystem == 1) base = Chart.of(c.input, koch: true);
    var lons = [for (final b in base.bodies) b.lon];
    var houses = List<double>.from(base.houses);
    if (_zodiac == 1) {
      final ayan = 23.85 + (base.input.year - 2000) * 50.2909 / 3600.0;
      lons = [for (final l in lons) (l - ayan + 360.0) % 360.0];
      houses = [for (final h in houses) (h - ayan + 360.0) % 360.0];
    }
    if (_houseSystem == 2) {
      houses = [for (var i = 0; i < 12; i++) (houses[0] + 30.0 * i) % 360.0];
    } else if (_houseSystem == 3) {
      final a = (houses[0] ~/ 30) * 30.0;
      houses = [for (var i = 0; i < 12; i++) (a + 30.0 * i) % 360.0];
    }
    return Chart.fromLons(c.input, lons, houses);
  }

  (Chart, DateTime) _adjT((Chart, DateTime) t) => (_adjust(t.$1), t.$2);

  void _openMapPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Карта 1 — источник',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              RadioListTile<String>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: kAccent,
                title: const Text('Транзит (текущее время и место)',
                    style: TextStyle(color: kText, fontSize: 15)),
                value: kNowId,
                groupValue: _slot1,
                onChanged: (v) {
                  setState(() => _slot1 = v);
                  Navigator.pop(ctx);
                },
              ),
              _savedBlock(
                  groupValue: _slot1,
                  onPick: (id) {
                    setState(() => _slot1 = id);
                    Navigator.pop(ctx);
                  }),
              const Divider(),
              const Text('Карта 2 — роль',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final r in kSecondRoles)
                RadioListTile<SecondRole>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: kAccent,
                  title: Text(secondRoleNames[r]!,
                      style: const TextStyle(color: kText, fontSize: 15)),
                  value: r,
                  groupValue: _role2,
                  onChanged: (v) {
                    setState(() => _role2 = v ?? SecondRole.transit);
                    setSheet(() {});
                  },
                ),
              RadioListTile<String>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: kAccent,
                title: const Text('Транзит (текущее время)',
                    style: TextStyle(color: kText, fontSize: 15)),
                value: kNowId,
                groupValue: _saved2Id,
                onChanged: (v) {
                  setState(() => _saved2Id = v);
                  setSheet(() {});
                },
              ),
              _savedBlock(
                  groupValue: _saved2Id,
                  onPick: (id) {
                    setState(() => _saved2Id = id);
                  }),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.add_circle, color: kAccent),
                title: const Text('Создать новую карту',
                    style: TextStyle(color: kText, fontSize: 15)),
                onTap: () {
                  Navigator.pop(ctx);
                  _openForm();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// «Сохраненные карты» entry in the title picker: opens the saved charts
  /// in a separate popup window.
  Widget _savedBlock({
    required String? groupValue,
    required void Function(String) onPick,
  }) {
    return Column(
      children: [
        InkWell(
          onTap: () async {
            final id = await showDialog<String>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: kCard,
                title: const Text('Сохраненные карты',
                    style: TextStyle(
                        color: kText,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
                content: SizedBox(
                  width: double.maxFinite,
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final c in _charts)
                        RadioListTile<String>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          activeColor: kAccent,
                          title: Text(c.name,
                              style: const TextStyle(
                                  color: kText, fontSize: 15)),
                          subtitle: Text(
                              '${c.kind == 'natal' ? 'Натив' : 'Событие'}  ·  '
                              '${c.dateLabel}  ·  ${c.placeName}',
                              style: const TextStyle(
                                  color: kMuted, fontSize: 12)),
                          value: c.id,
                          groupValue: groupValue,
                          onChanged: (v) => Navigator.pop(ctx, v),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Закрыть')),
                ],
              ),
            );
            if (id != null) onPick(id);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              const Icon(Icons.chevron_right, color: kAccent, size: 20),
              Text('Сохраненные карты (${_charts.length})',
                  style: const TextStyle(color: kText, fontSize: 14)),
            ]),
          ),
        ),
      ],
    );
  }

  /// Swap the data of map 1 and map 2 (sources and time offsets).
  void _swapMaps() {
    setState(() {
      final s1 = _slot1;
      final s2 = _saved2Id;
      _slot1 = s2;
      _saved2Id = s1;
      _role2 = s1 == null ? SecondRole.transit : SecondRole.saved;
      final o = _off1Min;
      _off1Min = _off2Min;
      _off2Min = o;
    });
  }

  void _openHousesMenu() {
    const systems = ['Пласцидус', 'Кох', 'Равнодомный', 'Целый знак'];
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Дома — система',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (var i = 0; i < systems.length; i++)
                RadioListTile<int>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: kAccent,
                  title: Text(systems[i],
                      style: const TextStyle(
                          color: kText, fontSize: 15)),
                  value: i,
                  groupValue: _houseSystem,
                  onChanged: (v) {
                    setState(() => _houseSystem = v ?? 0);
                    setSheet(() {});
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openZodiacMenu() {
    const systems = ['Тропический', 'Сидерический (Лахири)'];
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Зодиак — система',
                  style: TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (var i = 0; i < systems.length; i++)
                RadioListTile<int>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: kAccent,
                  title: Text(systems[i],
                      style: const TextStyle(
                          color: kText, fontSize: 15)),
                  value: i,
                  groupValue: _zodiac,
                  onChanged: (v) {
                    setState(() => _zodiac = v ?? 0);
                    setSheet(() {});
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}