// Dev-only visual check: renders the wheel to PNG files for inspection.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:astro_core/astro_core.dart';
import 'package:astro_app/ui/chart_wheel.dart';

Future<void> _renderPng(
    String path, ChartWheelPainter painter, double size) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xFF0E1626), BlendMode.src);
  painter.paint(canvas, Size(size, size));
  final picture = recorder.endRecording();
  final img = await picture.toImage(size.toInt(), size.toInt());
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bd!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render exact conjunction wheel', () async {
    // Sun–Mercury exact conjunction 2027-01-01 18:00 UT (dist 0.0016°).
    final chart =
        Chart.of(ChartInput(2027, 1, 1, 18.0, 55.75, 37.62, 'Москва'));
    await _renderPng('/tmp/wheel_exact.png', ChartWheelPainter(chart), 800);
  });

  test('render partial conjunction wheel', () async {
    // Some day with wide but visible conjunctions.
    final chart = Chart.of(ChartInput(2026, 3, 10, 12.0, 55.75, 37.62, 'x'));
    await _renderPng('/tmp/wheel_partial.png', ChartWheelPainter(chart), 800);
  });

  test('render synastry overlay wheel', () async {
    final natal =
        Chart.of(ChartInput(1990, 5, 15, 8.5, 55.75, 37.62, 'Москва'));
    final partner =
        Chart.of(ChartInput(1985, 11, 2, 14.0, 59.94, 30.31, 'СПб'));
    final cross = <OverlayAspect>[];
    for (final a in partner.bodies) {
      for (final b in natal.bodies) {
        final dist = angularDistance(a.lon, b.lon);
        for (final d in majorAspects) {
          if ((dist - d.angle).abs() <= d.orb) {
            cross.add(OverlayAspect(a.lon, b.lon, d.angle));
          }
        }
      }
    }
    await _renderPng(
        '/tmp/wheel_synastry.png',
        ChartWheelPainter(natal,
            overlayBodies: partner.bodies,
            overlayAspects: cross,
            overlayHouses: partner.houses,
            showBaseAspects: false),
        800);
  });
}