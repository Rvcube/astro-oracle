import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:astro_app/main.dart';
import 'package:astro_app/data/chart_storage.dart';

void main() {
  setUpAll(() async {
    Hive.init('${Directory.systemTemp.path}/astro_test_hive');
    await ChartStorage.open();
  });

  testWidgets('app boots and shows the now-wheel home', (tester) async {
    await tester.pumpWidget(const AstroApp());
    expect(find.text('ASTRO_ORACLE'), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    // menu opens with saved charts + new-chart entry
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.text('Мои карты'), findsOneWidget);
    expect(find.text('Создать новую карту'), findsOneWidget);
  });
}