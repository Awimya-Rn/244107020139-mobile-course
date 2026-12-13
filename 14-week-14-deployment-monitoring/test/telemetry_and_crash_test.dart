import 'dart:ui';

import 'package:aplikasi_pertama/core/telemetry/app_telemetry.dart';
import 'package:aplikasi_pertama/features/notes/domain/entities/note.dart';
import 'package:aplikasi_pertama/features/notes/presentation/pages/notes_page.dart';
import 'package:aplikasi_pertama/features/notes/presentation/providers/notes_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  group('TelemetrySanitizer - pencegahan kebocoran data pribadi', () {
    test('membuang key sensitif dan menyamarkan pola email, NIK, dan nomor telepon pada parameter', () {
      // Arrange
      const sanitizer = TelemetrySanitizer();
      final raw = <String, Object>{
        'screen_name': 'home',
        'email': 'rahasia@kampus.ac.id',
        'token': 'secret-bearer-token',
        'user_id': '244107020139',
        'nik': '3573012345678901',
        'body': 'Isi catatan pribadi',
        'password': 'password123',
        'note_hint':
            'Hubungi 081234567890 atau mhs@kampus.ac.id NIK 3573012345678901',
      };

      // Act
      final clean = sanitizer.sanitizeParameters(raw);

      // Assert
      expect(clean['screen_name'], 'home');
      expect(clean.containsKey('email'), isFalse);
      expect(clean.containsKey('token'), isFalse);
      expect(clean.containsKey('user_id'), isFalse);
      expect(clean.containsKey('nik'), isFalse);
      expect(clean.containsKey('body'), isFalse);
      expect(clean.containsKey('password'), isFalse);

      final sanitizedHint = clean['note_hint'] as String;
      expect(sanitizedHint, isNot(contains('081234567890')));
      expect(sanitizedHint, isNot(contains('mhs@kampus.ac.id')));
      expect(sanitizedHint, isNot(contains('3573012345678901')));
      expect(sanitizedHint, contains('[REDACTED_EMAIL]'));
      expect(sanitizedHint, contains('[REDACTED_NIK]'));
      expect(sanitizedHint, contains('[REDACTED_PHONE]'));
    });
  });

  group('InMemoryAnalyticsTracker - event non-sensitif', () {
    test('logBetaFeedbackSent mencatat event beta_feedback_sent dengan screen_name dan app_version tanpa PII', () async {
      // Arrange
      final tracker = InMemoryAnalyticsTracker(appVersion: '1.0.0+1');

      // Act
      await tracker.logBetaFeedbackSent(screenName: 'home');

      // Assert
      expect(tracker.events.length, 1);
      final event = tracker.events.single;
      expect(event.name, 'beta_feedback_sent');
      expect(event.parameters['screen_name'], 'home');
      expect(event.parameters['app_version'], '1.0.0+1');
      expect(event.parameters.length, 2);
    });
  });

  group('AppErrorMonitoring - handler FlutterError & PlatformDispatcher', () {
    test('install() memasang FlutterError.onError dan PlatformDispatcher.instance.onError dengan fatal true serta return true', () {
      // Arrange
      final prevFlutterError = FlutterError.onError;
      final prevPlatformError = PlatformDispatcher.instance.onError;
      final crashReporter = InMemoryCrashReporter(appVersion: '1.0.0+1');
      addTearDown(() {
        FlutterError.onError = prevFlutterError;
        PlatformDispatcher.instance.onError = prevPlatformError;
      });

      // Act
      AppErrorMonitoring.install(
        crashReporter: crashReporter,
        appVersion: '1.0.0+1',
      );

      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('Simulated widget error'),
          stack: StackTrace.current,
        ),
      );
      final handled = PlatformDispatcher.instance.onError!(
        StateError('Simulated async error'),
        StackTrace.current,
      );

      // Assert
      expect(handled, isTrue);
      expect(crashReporter.records.length, 2);

      expect(crashReporter.records[0].fatal, isTrue);
      expect(crashReporter.records[0].source, 'flutter_error');
      expect(crashReporter.records[0].appVersion, '1.0.0+1');

      expect(crashReporter.records[1].fatal, isTrue);
      expect(crashReporter.records[1].source, 'platform_dispatcher');
      expect(crashReporter.records[1].appVersion, '1.0.0+1');
    });

    test(
      'recordNonFatalDiagnostic mencatat error dengan fatal false',
      () async {
        // Arrange
        final crashReporter = InMemoryCrashReporter(appVersion: '1.0.0+1');

        // Act
        await AppErrorMonitoring.recordNonFatalDiagnostic(
          crashReporter,
          label: 'smoke_check',
        );

        // Assert
        expect(crashReporter.records.length, 1);
        final record = crashReporter.records.single;
        expect(record.fatal, isFalse);
        expect(record.appVersion, '1.0.0+1');
        expect(record.error.toString(), contains('smoke_check'));
      },
    );
  });

  group('NotesPage Beta Feedback Analytics Widget Test', () {
    testWidgets(
      'mengetuk tombol beta_feedback_button mengirim event beta_feedback_sent tanpa membawa isi catatan/PII',
      (tester) async {
        // Arrange
        final tracker = InMemoryAnalyticsTracker(appVersion: '1.0.0+1');
        final fakeNotesRepo = FakeNoteRepository(
          items: [
            Note(
              id: 1,
              title: 'NIK 3573012345678901',
              body: 'email pribadi@kampus.ac.id',
              updatedAt: DateTime(2026, 12, 13),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              noteRepositoryProvider.overrideWithValue(fakeNotesRepo),
              analyticsTrackerProvider.overrideWithValue(tracker),
            ],
            child: const MaterialApp(home: NotesPage()),
          ),
        );
        await tester.pumpAndSettle();

        // Act
        await tester.tap(find.byKey(const Key('beta_feedback_button')));
        await tester.pumpAndSettle();

        // Assert
        expect(tracker.events.length, 1);
        final recorded = tracker.events.single;
        expect(recorded.name, 'beta_feedback_sent');
        expect(recorded.parameters, {
          'screen_name': 'home',
          'app_version': '1.0.0+1',
        });
        expect(
          find.text('Sinyal beta tercatat (tanpa data pribadi).'),
          findsOneWidget,
        );
      },
    );
  });
}
