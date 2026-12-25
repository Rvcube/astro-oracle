import 'package:flutter/material.dart';
import '../main.dart';
import 'wheel_tap.dart';

/// Interactive time display: tap one of the units (dd / mm / yyyy / hh /
/// mm / ss) to select it — the selected unit gets highlighted and two
/// arrows appear above and below it; a vertical swipe (or the arrows)
/// changes only that unit, by whole steps.
class TimeSegments extends StatelessWidget {
  final DateTime t;
  final WheelStepUnit? sel;
  final ValueChanged<WheelStepUnit> onSel;
  final void Function(WheelStepUnit u, double dyPx) onSwipe;
  final void Function(WheelStepUnit u, int step) onArrow;
  final double scale;

  const TimeSegments({
    super.key,
    required this.t,
    required this.sel,
    required this.onSel,
    required this.onSwipe,
    required this.onArrow,
    this.scale = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    String p(int v) => v.toString().padLeft(2, '0');

    Widget arrowUp(WheelStepUnit u) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onArrow(u, -1),
          child: const Icon(Icons.arrow_drop_up, size: 20, color: kAccent),
        );
    Widget arrowDown(WheelStepUnit u) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onArrow(u, 1),
          child: const Icon(Icons.arrow_drop_down, size: 20, color: kAccent),
        );

    Widget seg(String text, WheelStepUnit u) {
      final selected = sel == u;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSel(u),
        onVerticalDragUpdate: (d) => onSwipe(u, d.delta.dy),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
                height: 16 * scale,
                child: selected ? arrowUp(u) : null),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              decoration: selected
                  ? BoxDecoration(
                      color: kAccent.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(6))
                  : null,
              child: Text(text,
                  style: TextStyle(
                      color: selected ? kAccent : kText,
                      fontSize: 16 * scale,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w400)),
            ),
            SizedBox(
                height: 16 * scale,
                child: selected ? arrowDown(u) : null),
          ],
        ),
      );
    }

    Widget dot(String s) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 16 * scale),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(s,
                  style: TextStyle(
                      color: kMuted, fontSize: 16 * scale)),
            ),
            SizedBox(height: 16 * scale),
          ],
        );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        seg(p(t.day), WheelStepUnit.day),
        dot('.'),
        seg(p(t.month), WheelStepUnit.month),
        dot('.'),
        seg(t.year.toString(), WheelStepUnit.year),
        SizedBox(width: 10),
        seg(p(t.hour), WheelStepUnit.hour),
        dot(':'),
        seg(p(t.minute), WheelStepUnit.min),
        dot(':'),
        seg(p(t.second), WheelStepUnit.sec),
      ],
    );
  }
}