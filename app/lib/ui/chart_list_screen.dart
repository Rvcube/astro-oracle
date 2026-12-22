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

enum _HomeView { solo1, solo2, both, overlay }

class _ChartListScreenState extends State<ChartListScreen> {
  List<SavedChart> _charts = [];
  Timer? _tick;
  WheelStepUnit _unit = WheelStepUnit.hour;
  double _off1Min = 0; // time shift of wheel 1, in minutes
  double _off2Min = 0; // time shift of wheel 2, in minutes
  String? _slot1; // null = now; kNowId = now; else saved id
  SecondRole _role2 = SecondRole.saved;
  String? _saved2Id;
  _HomeView _view = _HomeView.solo1;

  @override
  void initState() {
    super.initState();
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
    return (offsetMin / um + dy * 0.25).round() * um;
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
  (Chart, DateTime) _wheel1() {
    final now = DateTime.now();
    final saved = _byId(_slot1);
    DateTime base;
    if (saved == null) {
      base = now.add(Duration(milliseconds: (_off1Min * 60000).round()));
    } else {
      base = DateTime(saved.year, saved.month, saved.day, saved.hour,
              saved.minute)
          .add(Duration(milliseconds: (_off1Min * 60000).round()));
    }
    final u = base.toUtc();
    final chart = Chart.of(ChartInput(
        u.year,
        u.month,
        u.day,
        u.hour + u.minute / 60.0 + u.second / 3600.0 + _off1Min / 60.0,
        _lat(),
        _lon(),
        ''));
    return (chart, base);
  }

  /// Wheel 2: derived from its role; returns chart + its moment.
  (Chart, DateTime) _wheel2() {
    final (chart1, moment1) = _wheel1();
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
        final sm = solarReturnMoment(natMid, moment1);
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

  double _lat() => _primarySaved()?.lat ??
      (_charts.isEmpty ? 55.75 : _charts.first.lat);
  double _lon() => _primarySaved()?.lon ??
      (_charts.isEmpty ? 37.62 : _charts.first.lon);
  SavedChart? _primarySaved() => _byId(_slot1) ?? _byId(_saved2Id);
  String _place() => _primarySaved()?.placeName ?? 'Москва';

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
              for (final c in _charts)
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
            onVerticalDrag: drag,
            onTap: (p, s) => handleWheelTap(
                pos: p,
                size: s,
                context: context,
                chart: c,
                ovBodies: ovB,
                ovAspects: ovA,
                ovHouses: ovH,
                baseAspects: baseAsp),
          ),
        );

    Widget body;
    switch (_view) {
      case _HomeView.solo1:
        body = wheel(chart1, drag: (dy) => swipe1(_unit, dy));
      case _HomeView.solo2:
        body = wheel(chart2, drag: (dy) => swipe2(_unit, dy));
      case _HomeView.overlay:
        body = wheel(chart1,
            ovB: chart2.bodies,
            ovH: chart2.houses,
            ovA: _cross(chart2.bodies.map((b) => b.lon).toList(),
                chart1.bodies.map((b) => b.lon).toList()),
            baseAsp: false,
            drag: (dy) => swipe1(_unit, dy));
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
                        sel: _unit,
                        onSel: (u) => setState(() => _unit = u),
                        onSwipe: sw,
                        onArrow: ar,
                      )),
                  SizedBox(
                      width: w,
                      height: h,
                      child: wheel(c, drag: (dy) => sw(_unit, dy)),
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
              icon: const Icon(Icons.menu, color: kAccent),
              tooltip: 'Мои карты',
              onPressed: _openMenu,
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: TimeSegments(
                      t: primaryT,
                      sel: _unit,
                      scale: segScale,
                      onSel: (u) => setState(() => _unit = u),
                      onSwipe: _view == _HomeView.solo2 ? swipe2 : swipe1,
                      onArrow: _view == _HomeView.solo2 ? arrow2 : arrow1,
                    ),
                  ),
                  Text(_place(),
                      style: const TextStyle(
                          color: kMuted, fontSize: 14)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _segChip('Карта 1', _view == _HomeView.solo1,
                      () => setState(() => _view = _HomeView.solo1)),
                  _segChip('Карта 2', _view == _HomeView.solo2,
                      () => setState(() => _view = _HomeView.solo2)),
                  _segChip('Обе', _view == _HomeView.both,
                      () => setState(() => _view = _HomeView.both)),
                  _segChip(
                      'Совмещение',
                      _view == _HomeView.overlay,
                      () => setState(() => _view = _HomeView.overlay)),
                  const SizedBox(width: 8),
                  _segChip('Карта 1: ${_slotLabel(_slot1)}', false,
                      _pickSlot1),
                  _segChip(
                      'Карта 2: ${secondRoleNames[_role2]}',
                      false,
                      _pickSlot2),
                ],
              ),
            ),
            Expanded(child: body),
            Text(
                'Тап по цифрам — выбрать единицу · свайп/колесо мыши — '
                'время · тап по колесу — планеты/дома/аспекты',
                style: TextStyle(color: kMuted, fontSize: 11)),
            const SizedBox(height: 8),
          ],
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
    if (id == null || id == kNowId) return 'Сейчас';
    return _byId(id)?.name ?? 'Сейчас';
  }
}