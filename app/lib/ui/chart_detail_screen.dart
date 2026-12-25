import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:astro_core/astro_core.dart';
import '../main.dart';
import '../models/saved_chart.dart';
import '../data/chart_storage.dart';
import 'chart_wheel.dart';
import 'wheel_tap.dart';
import 'time_header.dart';
import 'techniques.dart';

const List<String> _signsRu = [
  'Овен', 'Телец', 'Близнецы', 'Рак', 'Лев', 'Дева',
  'Весы', 'Скорпион', 'Стрелец', 'Козерог', 'Водолей', 'Рыбы',
];

class ChartDetailScreen extends StatelessWidget {
  final SavedChart chart;
  final int initialTab;
  const ChartDetailScreen(
      {super.key, required this.chart, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    final natal = Chart.of(ChartInput(chart.year, chart.month, chart.day,
        chart.hourUt, chart.lat, chart.lon, chart.placeName));
    return DefaultTabController(
      length: 5,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(chart.name),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Карта'),
              Tab(text: 'Планеты'),
              Tab(text: 'Дома'),
              Tab(text: 'Аспекты'),
              Tab(text: 'Транзиты'),
            ],
            labelColor: kAccent,
            unselectedLabelColor: kMuted,
            indicatorColor: kAccent,
          ),
        ),
        body: TabBarView(
          children: [
            _WheelTab(chart: chart, natal: natal),
            _PlanetsTab(natal: natal),
            _HousesTab(natal: natal),
            _AspectsTab(natal: natal),
            _TransitsTab(natal: natal),
          ],
        ),
      ),
    );
  }
}

class _WheelTab extends StatefulWidget {
  final SavedChart chart;
  final Chart natal;
  const _WheelTab({required this.chart, required this.natal});

  @override
  State<_WheelTab> createState() => _WheelTabState();
}

enum _Kind { none, transit, direction, progression, synastry, solar }

/// Rotation step units for swipe gestures.
/// Special id for the "current time" second-chart option.
const String kNowId = '__now__';

class _WheelTabState extends State<_WheelTab> {
  _Kind _kind = _Kind.none; // overlay mode (none = no overlay)
  bool _secondOn = false; // chip "Вторая карта"
  DateTime _trDate = DateTime.now();
  double _natalOffsetMin = 0;
  double _ovOffsetMin = 0;
  bool _secondOnly = false;
  WheelStepUnit _unit = WheelStepUnit.hour;
  bool _timeArmed = false; // time rotation only after a unit tap
  List<SavedChart> _partners = const [];
  String? _partnerId;

  Chart get natal {
    final c = widget.chart;
    return Chart.of(ChartInput(c.year, c.month, c.day,
        c.hourUt + _natalOffsetMin / 60.0, c.lat, c.lon, c.placeName));
  }

  @override
  void initState() {
    super.initState();
    _partners = ChartStorage.all();
  }

  static String _fmtDateTime(DateTime t) =>
      '${t.day.toString().padLeft(2, '0')}.'
      '${t.month.toString().padLeft(2, '0')}.'
      '${t.year}  ${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}:'
      '${t.second.toString().padLeft(2, '0')}';

  /// Advance [t] by [dx] pixels of horizontal swipe, 0.25 of _unit each px.
  DateTime _advance(DateTime t, double dx) {
    if (_unit == WheelStepUnit.month || _unit == WheelStepUnit.year) {
      final months =
          dx * 0.25 * (_unit == WheelStepUnit.year ? 12 : 1);
      final whole = months.floor();
      final part = months - whole;
      final nt = DateTime(
          t.year, t.month + whole, t.day, t.hour, t.minute, t.second);
      return nt.add(Duration(minutes: (part * wheelUnitMinutes(_unit)).round()));
    }
    return t.add(Duration(
        milliseconds: (dx * 0.25 * wheelUnitMinutes(_unit) * 60000).round()));
  }

  List<OverlayAspect> _cross(List<double> la, List<double> lb) {
    final out = <OverlayAspect>[];
    for (var i = 0; i < la.length; i++) {
      for (var j = 0; j < lb.length; j++) {
        final dist = angularDistance(la[i], lb[j]);
        for (final d in majorAspects) {
          if ((dist - d.angle).abs() <= d.orb) {
            out.add(OverlayAspect(la[i], lb[j], d.angle));
          }
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final chart = widget.chart;
    final nat = natal;
    // Date AND time of the shifted natal: when scrolling crosses midnight,
    // the day/month/year shown in the header must follow, like the second
    // chart's label does.
    final natT = DateTime(chart.year, chart.month, chart.day, chart.hour,
            chart.minute)
        .add(Duration(milliseconds: (_natalOffsetMin * 60000).round()));
    final hh = natT.hour.toString().padLeft(2, '0');
    final mm = natT.minute.toString().padLeft(2, '0');
    final ss = natT.second.toString().padLeft(2, '0');
    final dd = natT.day.toString().padLeft(2, '0');
    final mo = natT.month.toString().padLeft(2, '0');
    final tz = chart.tzOffsetHours;
    final ns = chart.lat >= 0 ? 'N' : 'S';
    final ew = chart.lon >= 0 ? 'E' : 'W';

    final natInput = ChartInput(chart.year, chart.month, chart.day,
        chart.hourUt + _natalOffsetMin / 60.0, chart.lat, chart.lon,
        chart.placeName);
    final natMoment = DateTime(chart.year, chart.month, chart.day,
        chart.hour, chart.minute).add(
        Duration(milliseconds: (_natalOffsetMin * 60000).round()));

    // The second chart: a saved preset or "now" (current time). Its time can
    // be rotated with swipes (_ovOffsetMin), in both views.
    SavedChart? partnerSaved;
    Chart? partnerChart;
    String? secondLabel;
    DateTime? secondTime;
    if (_secondOn && _partnerId != null) {
      if (_partnerId == kNowId) {
        final u = DateTime.now().toUtc();
        secondTime = DateTime.now()
            .add(Duration(milliseconds: (_ovOffsetMin * 60000).round()));
        partnerChart = Chart.of(ChartInput(
            u.year,
            u.month,
            u.day,
            u.hour + u.minute / 60.0 + _ovOffsetMin / 60.0,
            chart.lat,
            chart.lon,
            ''));
        secondLabel = 'Сейчас';
      } else {
        final lst = _partners.where((c) => c.id == _partnerId).toList();
        if (lst.isNotEmpty) {
          partnerSaved = lst.first;
          secondTime = DateTime(partnerSaved.year, partnerSaved.month,
                  partnerSaved.day, partnerSaved.hour, partnerSaved.minute)
              .add(Duration(milliseconds: (_ovOffsetMin * 60000).round()));
          partnerChart = Chart.of(ChartInput(
              partnerSaved.year,
              partnerSaved.month,
              partnerSaved.day,
              partnerSaved.hourUt + _ovOffsetMin / 60.0,
              partnerSaved.lat,
              partnerSaved.lon,
              ''));
          secondLabel = partnerSaved.name;
        }
      }
    }

    TransitReport? report;
    List<double>? dirLons;
    Chart? solarChart;
    final overlayOn = _secondOn && _kind != _Kind.none;
    if (_secondOn && _kind == _Kind.solar) {
      final natMid = DateTime(chart.year, chart.month, chart.day,
          chart.hourUt.floor());
      // Solar year in force at the moment the detail screen is set to.
      final baseY =
          DateTime(natMoment.year, natMoment.month, natMoment.day, 12);
      final sm = solarReturnMoment(natMid, baseY);
      final su = sm.toUtc();
      solarChart = Chart.of(ChartInput(
          su.year, su.month, su.day,
          su.hour + su.minute / 60.0 + su.second / 3600.0,
          chart.lat, chart.lon, ''));
      secondTime = sm;
      partnerChart ??= solarChart;
      secondLabel ??= 'Соляр';
    }
    switch (_kind) {
      case _Kind.transit:
        if (overlayOn) {
          report = transits(
              nat,
              ChartInput(_trDate.year, _trDate.month, _trDate.day,
                  12.0 + _ovOffsetMin / 60.0, chart.lat, chart.lon, ''));
        }
        break;
      case _Kind.direction:
      case _Kind.progression:
        if (overlayOn) {
          final years = _trDate
                  .difference(DateTime(chart.year, chart.month, chart.day))
                  .inDays /
              365.2425;
          dirLons = [
            for (final k in bodyKeys)
              _kind == _Kind.direction
                  ? solarArcLongitude(nat, k, years)
                  : progressedLongitude(nat, k, years)
          ];
        }
        break;
      case _Kind.synastry:
      case _Kind.solar:
      case _Kind.none:
        break;
    }

    // Time label of the second chart, shown next to the natal time.
    String? overlayTime;
    if (_secondOn && partnerChart != null) {
      final t = secondTime != null ? _fmtDateTime(secondTime!) : '';
      if (_kind == _Kind.none) {
        overlayTime = 'Карта 2: ${secondLabel ?? ''} $t';
      } else {
        switch (_kind) {
          case _Kind.transit:
          case _Kind.direction:
          case _Kind.progression:
            final ovT =
                DateTime(_trDate.year, _trDate.month, _trDate.day, 12)
                    .add(Duration(
                        milliseconds: (_ovOffsetMin * 60000).round()));
            overlayTime = _fmtDateTime(ovT);
            break;
          case _Kind.synastry:
            overlayTime = 'Карта 2: ${secondLabel ?? ''} $t';
            break;
          case _Kind.solar:
            overlayTime = 'Соляр: ${_fmtDateTime(secondTime ?? natMoment)}';
            break;
          case _Kind.none:
            break;
        }
      }
    }
    Chart base = nat;
    List<BodyPosition>? ovBodies;
    List<OverlayAspect>? ovAspects;
    List<double>? ovHouses;
    // In overlay mode the first chart's own aspects are hidden:
    // only cross aspects (overlay vs natal) are drawn.
    bool showBaseAspects = true;
    if (overlayOn) {
      if (_secondOnly) {
        switch (_kind) {
          case _Kind.transit:
            base = report!.transit;
            break;
          case _Kind.direction:
          case _Kind.progression:
            base = Chart.fromLons(natInput, dirLons!, nat.houses);
            break;
          case _Kind.synastry:
            if (partnerChart != null) base = partnerChart!;
            break;
          case _Kind.solar:
            if (solarChart != null) base = solarChart!;
            break;
          case _Kind.none:
            break;
        }
      } else {
        showBaseAspects = false;
        switch (_kind) {
          case _Kind.transit:
            ovBodies = report!.transit.bodies;
            ovHouses = report!.transit.houses;
            ovAspects = [
              for (final h in report!.aspectsToNatal)
                OverlayAspect(report!.transit.bodies[h.a].lon,
                    nat.bodies[h.b].lon, h.angle)
            ];
            break;
          case _Kind.direction:
          case _Kind.progression:
            ovBodies = [
              for (var i = 0; i < bodyKeys.length; i++)
                BodyPosition(
                    bodyKeys[i], bodyNamesRu[i], dirLons![i], 0, 0, false, 0)
            ];
            ovAspects = _cross(
                nat.bodies.map((b) => b.lon).toList(), dirLons!);
            break;
          case _Kind.synastry:
            if (partnerChart != null) {
              ovBodies = partnerChart!.bodies;
              ovHouses = partnerChart!.houses;
              ovAspects = _cross(
                  partnerChart!.bodies.map((b) => b.lon).toList(),
                  nat.bodies.map((b) => b.lon).toList());
            }
            break;
          case _Kind.solar:
            if (solarChart != null) {
              ovBodies = solarChart!.bodies;
              ovHouses = solarChart!.houses;
              ovAspects = _cross(
                  solarChart!.bodies.map((b) => b.lon).toList(),
                  nat.bodies.map((b) => b.lon).toList());
            }
            break;
          case _Kind.none:
            break;
        }
      }
    }

    // Phones: scale all UI text up a bit so nothing looks too small.
    final uiScale = MediaQuery.sizeOf(context).width < 520 ? 1.2 : 1.0;
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(uiScale)),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_timeArmed) setState(() => _timeArmed = false);
        },
        child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TimeSegments(
                      t: natT,
                      scale: uiScale > 1.0 ? 0.85 : 1.0,
                      sel: _timeArmed ? _unit : null,
                      onSel: (u) => setState(() {
                        _unit = u;
                        _timeArmed = true;
                      }),
                      onSwipe: (u, dy) => setState(() {
                        _unit = u;
                        _natalOffsetMin = _snapWith(u, _natalOffsetMin, dy);
                      }),
                      onArrow: (u, step) => setState(() {
                        _unit = u;
                        _natalOffsetMin += step * wheelUnitMinutes(u);
                      }),
                    ),
                  ),
                  Text(
                      'GMT${tz >= 0 ? '+' : ''}$tz  ${chart.lat.abs().toStringAsFixed(0)}$ns ${chart.lon.abs().toStringAsFixed(0)}$ew',
                      style: const TextStyle(color: kMuted, fontSize: 14)),
                ],
              ),
              if (overlayTime != null)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 2),
                  child: Text(overlayTime!,
                      style: const TextStyle(
                          color: kOverlay,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              // "Вторая карта": turns the second chart on (shown on its own,
              // without overlay); overlaying is set up in its settings.
              ActionChip(
                backgroundColor:
                    _secondOn ? kAccent.withValues(alpha: 0.25) : kCard,
                side: BorderSide(color: _secondOn ? kAccent : kMuted),
                labelStyle:
                    TextStyle(color: _secondOn ? kText : kMuted, fontSize: 13),
                avatar: Icon(
                    _secondOn ? Icons.layers : Icons.layers_outlined,
                    size: 16,
                    color: _secondOn ? kAccent : kMuted),
                label: const Text('Вторая карта'),
                onPressed: () {
                  if (_secondOn) {
                    setState(() {
                      _secondOn = false;
                      _kind = _Kind.none;
                    });
                  } else {
                    setState(() {
                      _secondOn = true;
                      if (_partners.isEmpty) _partners = ChartStorage.all();
                    });
                    if (_partnerId == null) _showSecondSettings();
                  }
                },
              ),
              if (_secondOn)
                ActionChip(
                  backgroundColor: kCard,
                  side: const BorderSide(color: kAccent),
                  labelStyle: const TextStyle(color: kText, fontSize: 13),
                  avatar: const Icon(Icons.tune, size: 16, color: kAccent),
                  label: const Text('Настройки'),
                  onPressed: _showSecondSettings,
                ),
              if (overlayOn)
                const Text('  голубым — вторая карта',
                    style: TextStyle(color: kOverlay, fontSize: 12)),
            ],
          ),
        ),
        Expanded(
            child: _secondOn && partnerChart != null && !overlayOn
                ? _twoWheelView(nat, partnerChart!, chart.name,
                    secondLabel ?? 'Вторая карта')
                : Center(
                    child: ChartWheel(
                        chart: base,
                        overlayBodies: ovBodies,
                        overlayAspects: ovAspects,
                        overlayHouses: ovHouses,
                        showBaseAspects: showBaseAspects,
                        onTap: (p, s) => _handleTap(p, s, context,
                            chart: base,
                            ovBodies: ovBodies,
                            ovAspects: ovAspects,
                            ovHouses: ovHouses,
                            baseAspects: showBaseAspects),
                        onHorizontalDrag: (dx) {
                          if (!overlayOn) return;
                          setState(() {
                            if (_kind == _Kind.synastry) {
                              // rotate the second chart over the stable first
                              _ovOffsetMin = _snapUnits(_ovOffsetMin, dx);
                            } else {
                              _trDate = _advance(_trDate, dx);
                            }
                          });
                        },
                        onVerticalDrag: _timeArmed
                            ? (dy) => setState(() {
                                if (!overlayOn) {
                                  _natalOffsetMin =
                                      _snapUnits(_natalOffsetMin, dy);
                                } else {
                                  _ovOffsetMin =
                                      _snapUnits(_ovOffsetMin, dy);
                                }
                              })
                            : null))),
        Text(chart.placeName,
            style: const TextStyle(color: kMuted, fontSize: 13)),
        Text(
            overlayOn
                ? 'Свайп ←→ — дата наложения · ↑↓ — время второй карты · '
                    'шаг: ${wheelStepLabels[_unit.index]}'
                : _secondOn && partnerChart != null
                    ? 'Обе карты отображаются отдельно (свайп ↑↓ на карте — '
                        'её время) — наложение — в «Настройках»'
                    : 'Свайп ↑↓ — время натала · шаг: ${wheelStepLabels[_unit.index]}',
            style: const TextStyle(color: kMuted, fontSize: 11)),
        const SizedBox(height: 8),
      ],
    ),
    ),
    );
  }

  /// Swipe delta in pixels -> offset snapped to whole units of the
  /// selected step: only the selected component changes (hours stay hours,
  /// days stay days, ...), never leaking into smaller units.
  double _snapUnits(double offsetMin, double deltaPx) =>
      _snapWith(_unit, offsetMin, deltaPx);

  /// Swipe delta in pixels -> offset, accumulated smoothly (no per-event
  /// quantization, no jerks) with a slower step.
  double _snapWith(WheelStepUnit u, double offsetMin, double deltaPx) {
    final um = wheelUnitMinutes(u);
    return offsetMin + deltaPx * 0.12 * um;
  }

  /// Second chart shown on its own (no overlay): two wheels side by side
  /// on wide screens, stacked (scrollable) on narrow ones. Both wheels can
  /// be rotated independently (vertical swipe).
  Widget _twoWheelView(Chart first, Chart second, String firstName,
      String secondName) {
    void dragFirst(double dy) =>
        setState(() => _natalOffsetMin = _snapUnits(_natalOffsetMin, dy));
    void dragSecond(double dy) =>
        setState(() => _ovOffsetMin = _snapUnits(_ovOffsetMin, dy));
    return LayoutBuilder(builder: (context, cons) {
      final wide = cons.maxWidth >= 560;
      Widget cap(String s) => Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(s,
                style: const TextStyle(color: kMuted, fontSize: 12),
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center),
          );
      Widget one(Chart c, String label, double w, double h,
              void Function(double)? drag) =>
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              cap(label),
              SizedBox(
                  width: w,
                  height: h,
                  child: ChartWheel(chart: c, onVerticalDrag: drag)),
            ],
          );
      if (wide) {
        final w = cons.maxWidth / 2 - 8;
        final h = cons.maxHeight - 20;
        return Row(children: [
          Expanded(
              child: one(
                  first,
                  'Карта 1 — $firstName',
                  w,
                  h,
                  _timeArmed ? dragFirst : null)),
          const SizedBox(width: 8),
          Expanded(
              child: one(
                  second,
                  'Карта 2 — $secondName',
                  w,
                  h,
                  _timeArmed ? dragSecond : null)),
        ]);
      }
      final w = cons.maxWidth;
      final h = cons.maxHeight / 2 - 24;
      return SingleChildScrollView(
        child: Column(children: [
          one(first, 'Карта 1 — $firstName', w, h,
            _timeArmed ? dragFirst : null),
          one(second, 'Карта 2 — $secondName', w, h,
            _timeArmed ? dragSecond : null),
        ]),
      );
    });
  }

  /// Settings of the second chart: which saved chart it is, and (inside)
  /// the option to overlay it on the first chart — mode, date, view.
  void _showSecondSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: MediaQuery(
          data: MediaQuery.of(ctx)
              .copyWith(textScaler: TextScaler.linear(uiScaleOf(ctx))),
          child: StatefulBuilder(
          builder: (ctx, setSheetState) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Вторая карта',
                    style: TextStyle(
                        color: kAccent,
                        fontSize: 18,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                const Text('Какая сохранённая карта — вторая',
                    style: TextStyle(color: kMuted, fontSize: 13)),
                if (_partners.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                        'Нет сохранённых карт — сначала создайте карту.',
                        style: TextStyle(color: kMuted)),
                  )
                else
                  for (final c in _partners)
                    RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: kAccent,
                      title: Text(c.name,
                          style: const TextStyle(
                              color: kText, fontSize: 15)),
                      subtitle: Text(c.dateLabel,
                          style: const TextStyle(
                              color: kMuted, fontSize: 12)),
                      value: c.id,
                      groupValue: _partnerId,
                      onChanged: (v) {
                        setState(() => _partnerId = v);
                        setSheetState(() {});
                      },
                    ),
                RadioListTile<String>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: kAccent,
                  title: const Text('Сейчас (текущее время)',
                      style: TextStyle(color: kText, fontSize: 15)),
                  subtitle: const Text(
                      'Карта на текущий момент по месту первой карты',
                      style: TextStyle(color: kMuted, fontSize: 12)),
                  value: kNowId,
                  groupValue: _partnerId,
                  onChanged: (v) {
                    setState(() => _partnerId = v);
                    setSheetState(() {});
                  },
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: kAccent,
                  title: const Text('Наложить вторую карту на первую',
                      style: TextStyle(color: kText, fontSize: 14)),
                  subtitle: const Text(
                      'Данные второй карты отображаются поверх первой',
                      style: TextStyle(color: kMuted, fontSize: 12)),
                  value: _kind != _Kind.none,
                  onChanged: (v) {
                    setState(() {
                      if (v) {
                        _kind = _partnerId != null
                            ? _Kind.synastry
                            : _Kind.transit;
                      } else {
                        _kind = _Kind.none;
                      }
                    });
                    setSheetState(() {});
                  },
                ),
                if (_kind != _Kind.none) ...[
                  const Text('Режим наложения',
                      style: TextStyle(color: kMuted, fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _modeChip(ctx, setSheetState, 'Транзиты', _Kind.transit),
                      _modeChip(ctx, setSheetState, 'Дирекции', _Kind.direction),
                      _modeChip(ctx, setSheetState, 'Прогрессии', _Kind.progression),
                      _modeChip(ctx, setSheetState, 'Синастрия', _Kind.synastry),
                      _modeChip(ctx, setSheetState, 'Соляр', _Kind.solar),
                    ],
                  ),
                  if (_kind == _Kind.synastry && _partnerId == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Выберите вторую карту выше.',
                          style: TextStyle(color: kMuted)),
                    ),
                  if (_kind == _Kind.transit ||
                      _kind == _Kind.direction ||
                      _kind == _Kind.progression) ...[
                    const SizedBox(height: 8),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event, color: kAccent),
                      title: const Text('Дата наложения',
                          style: TextStyle(color: kText)),
                      subtitle: Text(_fmtDateTime(
                          DateTime(_trDate.year, _trDate.month, _trDate.day, 12)
                              .add(Duration(
                                  milliseconds:
                                      (_ovOffsetMin * 60000).round()))),
                          style: const TextStyle(color: kMuted)),
                      trailing: const Icon(Icons.edit, color: kMuted),
                      onTap: () async {
                        final d = await showDatePicker(
                            context: ctx,
                            initialDate: _trDate,
                            firstDate: DateTime(1900),
                            lastDate: DateTime(2100));
                        if (d != null) {
                          setState(() => _trDate = d);
                          setSheetState(() {});
                        }
                      },
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: kAccent,
                    title: const Text('Показывать только вторую карту',
                        style: TextStyle(color: kText, fontSize: 14)),
                    subtitle: const Text(
                        'Колесо целиком переключается на вторую карту',
                        style: TextStyle(color: kMuted, fontSize: 12)),
                    value: _secondOnly,
                    onChanged: (v) {
                      setState(() => _secondOnly = v);
                      setSheetState(() {});
                    },
                  ),
                ],
                const Divider(),
                Text(
                    'Свайп ←→ по карте — дата наложения, ↑↓ — время второй '
                    'карты. Шаг вращения: ${wheelStepLabels[_unit.index]}.',
                    style: const TextStyle(color: kMuted, fontSize: 12)),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  static double uiScaleOf(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 520 ? 1.2 : 1.0;

  Widget _modeChip(
      BuildContext ctx, StateSetter setSheetState, String label, _Kind k) =>
      ChoiceChip(
        label: Text(label),
        selected: _kind == k,
        backgroundColor: kBg,
        selectedColor: kAccent.withValues(alpha: 0.25),
        side: BorderSide(color: _kind == k ? kAccent : kMuted),
        labelStyle: const TextStyle(color: kText, fontSize: 13),
        onSelected: (_) {
          setState(() {
            _kind = k;
            if (k == _Kind.synastry && _partners.isEmpty) {
              _partners = ChartStorage.all();
            }
          });
          setSheetState(() {});
        },
      );

  void _handleTap(Offset pos, Size size, BuildContext context,
      {Chart? chart,
      List<BodyPosition>? ovBodies,
      List<OverlayAspect>? ovAspects,
      List<double>? ovHouses,
      bool baseAspects = true}) {
    handleWheelTap(
      pos: pos,
      size: size,
      context: context,
      chart: chart ?? natal,
      ovBodies: ovBodies,
      ovAspects: ovAspects,
      ovHouses: ovHouses,
      baseAspects: baseAspects,
    );
  }

  void _showSheet(BuildContext context, String title, List<(String, String)> rows) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      color: kAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(r.$1, style: const TextStyle(color: kMuted)),
                      Text(r.$2,
                          style: const TextStyle(color: kText, fontSize: 15)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanetsTab extends StatelessWidget {
  final Chart natal;
  const _PlanetsTab({required this.natal});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        for (final b in natal.bodies)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
            child: ListTile(
              dense: true,
              title: Text(b.nameRu,
                  style: const TextStyle(color: kText, fontSize: 16)),
              trailing: Text(
                '${b.formatted}${b.retroMark}   ${b.house} дом',
                style: const TextStyle(color: kAccent, fontSize: 16),
              ),
            ),
          ),
      ],
    );
  }
}

class _HousesTab extends StatelessWidget {
  final Chart natal;
  const _HousesTab({required this.natal});

  @override
  Widget build(BuildContext context) {
    const names = [
      'ASC (1)', '2', '3', 'IC (4)', '5', '6',
      'DSC (7)', '8', '9', 'MC (10)', '11', '12',
    ];
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        for (var i = 0; i < 12; i++)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
            child: ListTile(
              dense: true,
              title: Text(names[i],
                  style: const TextStyle(color: kText, fontSize: 16)),
              trailing: Text(formatDegree(natal.houses[i]),
                  style: const TextStyle(color: kAccent, fontSize: 16)),
            ),
          ),
      ],
    );
  }
}

class _AspectsTab extends StatelessWidget {
  final Chart natal;
  const _AspectsTab({required this.natal});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        for (final a in natal.aspects)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
            child: ListTile(
              dense: true,
              title: Text(
                '${bodyNamesRu[a.a]} — ${bodyNamesRu[a.b]}: ${a.name}',
                style: const TextStyle(color: kText, fontSize: 15),
              ),
              subtitle: Text(
                  'орбис ${a.orb.toStringAsFixed(1)}°'
                  '${a.applying ? ', сходящийся' : ', расходящийся'}',
                  style: const TextStyle(color: kMuted, fontSize: 13)),
            ),
          ),
      ],
    );
  }
}

class _TransitsTab extends StatefulWidget {
  final Chart natal;
  const _TransitsTab({required this.natal});

  @override
  State<_TransitsTab> createState() => _TransitsTabState();
}

class _TransitsTabState extends State<_TransitsTab> {
  DateTime _date = DateTime.now();

  Future<void> _pick() async {
    final d = await showDatePicker(
        context: context, initialDate: _date,
        firstDate: DateTime(1900), lastDate: DateTime(2100));
    if (d != null) setState(() => _date = d);
  }

  @override
  Widget build(BuildContext context) {
    final input = ChartInput(_date.year, _date.month, _date.day, 12.0,
        widget.natal.input.lat, widget.natal.input.lon, '');
    final report = transits(widget.natal, input);
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        ListTile(
          title: Text('Транзиты на ${_date.day.toString().padLeft(2, '0')}.'
              '${_date.month.toString().padLeft(2, '0')}.'
              '${_date.year} (12:00 UT)',
              style: const TextStyle(color: kText)),
          trailing: const Icon(Icons.event, color: kAccent),
          onTap: _pick,
        ),
        const Divider(),
        for (final b in report.transit.bodies)
          ListTile(
            dense: true,
            title: Text(b.nameRu,
                style: const TextStyle(color: kText, fontSize: 15)),
            trailing: Text('${b.formatted}${b.retroMark}',
                style: const TextStyle(color: kAccent, fontSize: 15)),
          ),
        const Divider(),
        for (final a in report.aspectsToNatal)
          ListTile(
            dense: true,
            title: Text(
              'Тр.${bodyNamesRu[a.a]} — нат.${bodyNamesRu[a.b]}: ${a.name}',
              style: const TextStyle(color: kText, fontSize: 14),
            ),
            subtitle: Text('орбис ${a.orb.toStringAsFixed(1)}°',
                style: const TextStyle(color: kMuted, fontSize: 12)),
          ),
      ],
    );
  }
}