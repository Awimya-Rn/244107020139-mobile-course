import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/telemetry/app_telemetry.dart';
import 'routes.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Setelah menjalankan `flutterfire configure` dan memasang paket
  // `firebase_core`, `firebase_crashlytics`, `firebase_analytics`:
  // await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final crashReporter = InMemoryCrashReporter();
  final analyticsTracker = InMemoryAnalyticsTracker();
  AppErrorMonitoring.install(crashReporter: crashReporter);

  runApp(
    ProviderScope(
      overrides: [
        appCrashReporterProvider.overrideWithValue(crashReporter),
        analyticsTrackerProvider.overrideWithValue(analyticsTracker),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Campus Assistant & Clean Notes',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF4F7DC9),
        useMaterial3: true,
      ),
      routerConfig: appRouter,
    );
  }
}
