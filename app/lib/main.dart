import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'data/chart_storage.dart';
import 'ui/chart_list_screen.dart';

// Palette inspired by AstroVizor dark UI (ideas only, own implementation).
const kBg = Color(0xFF0E1626);
const kCard = Color(0xFF16233A);
const kAccent = Color(0xFFD4AF37);
const kText = Color(0xFFE8EDF5);
const kMuted = Color(0xFF8FA3BF);

/// Fatal startup errors are shown as a screen instead of a white page.
final ValueNotifier<String?> appFatal = ValueNotifier<String?>(null);

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (details) {
      appFatal.value = '${details.exception}\n${details.stack ?? ''}';
    };
    try {
      await Hive.initFlutter();
      await ChartStorage.open();
    } catch (e) {
      // Storage unavailable (private mode etc.): run with empty list.
      appFatal.value = null;
    }
    runApp(const AstroApp());
  }, (e, st) {
    appFatal.value = '$e\n$st';
  });
}

class AstroApp extends StatelessWidget {
  const AstroApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ASTRO_ORACLE',
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(
          primary: kAccent,
          secondary: kAccent,
          surface: kCard,
          onSurface: kText,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kBg,
          foregroundColor: kText,
        ),
        cardTheme: const CardThemeData(color: kCard),
        dividerColor: kMuted.withValues(alpha: 0.25),
      ),
      home: ValueListenableBuilder<String?>(
        valueListenable: appFatal,
        builder: (context, fatal, child) =>
            fatal == null ? const ChartListScreen() : _FatalScreen(fatal),
      ),
    );
  }
}

class _FatalScreen extends StatelessWidget {
  final String message;
  const _FatalScreen(this.message);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ошибка запуска')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          message,
          style: const TextStyle(
              color: kText, fontFamily: 'monospace', fontSize: 13),
        ),
      ),
    );
  }
}