import 'dart:async';
import 'dart:convert';

import 'package:aplikasi_pertama/ai/ai_service.dart';
import 'package:aplikasi_pertama/features/chat_screen.dart';
import 'package:aplikasi_pertama/features/notes/presentation/providers/notes_providers.dart';
import 'package:aplikasi_pertama/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fakes.dart';

Widget _buildTestChatApp({
  required FakeAiStorage storage,
  required FakeSseHttpClient client,
}) {
  return ProviderScope(
    overrides: [
      aiStorageProvider.overrideWithValue(storage),
      aiHttpClientProvider.overrideWithValue(client),
    ],
    child: const MaterialApp(home: ChatScreen()),
  );
}

void main() {
  testWidgets(
    'tombol kirim nonaktif saat kosong/streaming dan menampilkan jawaban bertahap',
    (tester) async {
      final storage = FakeAiStorage({kAiApiKeyStorageKey: 'dummy-test-token'});
      final chunkController = StreamController<List<int>>();
      final client = FakeSseHttpClient(
        handlers: [
          (_) async => http.StreamedResponse(
            chunkController.stream,
            200,
            headers: const {'content-type': 'text/event-stream'},
          ),
        ],
      );

      await tester.pumpWidget(
        _buildTestChatApp(storage: storage, client: client),
      );
      await tester.pump();

      final sendButtonFinder = find.byKey(const Key('chat_send_button'));
      expect(
        tester.widget<IconButton>(sendButtonFinder).onPressed,
        isNull,
        reason: 'Tombol kirim harus nonaktif saat input kosong',
      );

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Kapan jam buka perpustakaan?',
      );
      await tester.pump();

      expect(tester.widget<IconButton>(sendButtonFinder).onPressed, isNotNull);

      await tester.tap(sendButtonFinder);
      await tester.pump();

      // Saat menunggu stream selesai, indikator loading muncul dan tombol nonaktif.
      expect(find.byKey(const Key('chat_streaming_progress')), findsOneWidget);
      expect(tester.widget<IconButton>(sendButtonFinder).onPressed, isNull);

      chunkController.add(
        utf8.encode(
          'data: {"candidates":[{"content":{"parts":[{"text":"Perpustakaan buka "}]}}]}\n\n',
        ),
      );
      await tester.pump();
      expect(find.text('Perpustakaan buka '), findsOneWidget);

      chunkController.add(
        utf8.encode(
          'data: {"candidates":[{"content":{"parts":[{"text":"pukul 08.00 WIB."}]}}]}\n\n',
        ),
      );
      await chunkController.close();
      await tester.pumpAndSettle();

      expect(find.text('Perpustakaan buka pukul 08.00 WIB.'), findsOneWidget);
      expect(find.byKey(const Key('chat_streaming_progress')), findsNothing);
    },
  );

  testWidgets(
    'dialog pengaturan API key menyembunyikan teks dan menyimpan ke storage',
    (tester) async {
      final storage = FakeAiStorage();
      final client = FakeSseHttpClient();

      await tester.pumpWidget(
        _buildTestChatApp(storage: storage, client: client),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('api_key_settings_button')));
      await tester.pumpAndSettle();

      final keyField = tester.widget<TextField>(
        find.byKey(const Key('api_key_input_field')),
      );
      expect(keyField.obscureText, isTrue);

      await tester.enterText(
        find.byKey(const Key('api_key_input_field')),
        'test-token-placeholder',
      );
      await tester.tap(find.byKey(const Key('save_api_key_button')));
      await tester.pumpAndSettle();

      expect(await storage.read(kAiApiKeyStorageKey), 'test-token-placeholder');
    },
  );

  testWidgets(
    'filter data sensitif menyamarkan NIK dan email serta memberi tahu user',
    (tester) async {
      final storage = FakeAiStorage({kAiApiKeyStorageKey: 'dummy-test-token'});
      final client = FakeSseHttpClient(
        handlers: [
          (_) async => FakeSseHttpClient.sseSuccessResponse([
            'Silakan cek jadwal di SIAKAD.',
          ]),
        ],
      );

      await tester.pumpWidget(
        _buildTestChatApp(storage: storage, client: client),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'NIK 3573012345678901 email mhs@kampus.ac.id tanya jadwal?',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_notice_banner')), findsOneWidget);
      expect(find.textContaining('disamarkan'), findsOneWidget);
      expect(client.capturedBodies.single, isNot(contains('3573012345678901')));
      expect(client.capturedBodies.single, isNot(contains('mhs@kampus.ac.id')));
      expect(client.capturedBodies.single, contains('[NIK DISAMARKAN]'));
      expect(client.capturedBodies.single, contains('[EMAIL DISAMARKAN]'));
    },
  );

  testWidgets(
    'error 429/500 memunculkan dialog Layanan AI Sibuk, fallback lokal, dan Coba lagi',
    (tester) async {
      final storage = FakeAiStorage({kAiApiKeyStorageKey: 'dummy-test-token'});
      final client = FakeSseHttpClient(
        handlers: [
          (_) async => FakeSseHttpClient.statusResponse(429),
          (_) async => FakeSseHttpClient.sseSuccessResponse([
            'KRS dibuka pekan depan melalui SIAKAD.',
          ]),
        ],
      );

      await tester.pumpWidget(
        _buildTestChatApp(storage: storage, client: client),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Bagaimana prosedur pengisian KRS semester ini?',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      // Dialog "Layanan AI Sibuk" dan fallback data lokal KRS muncul.
      expect(find.text('Layanan AI Sibuk'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.textContaining('SIAKAD'), findsWidgets);

      // Ketuk "Coba lagi" untuk mengirim ulang ke layanan AI.
      await tester.tap(find.byKey(const Key('retry_ai_button')));
      await tester.pumpAndSettle();

      expect(client.sendCount, 2);
      expect(
        find.text('KRS dibuka pekan depan melalui SIAKAD.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('navigasi dari beranda Catatan menuju layar Asisten Kampus AI', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          noteRepositoryProvider.overrideWithValue(FakeNoteRepository()),
          aiStorageProvider.overrideWithValue(FakeAiStorage()),
          aiHttpClientProvider.overrideWithValue(FakeSseHttpClient()),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Catatan'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open_ai_chat_button')));
    await tester.pumpAndSettle();

    expect(find.text('Asisten Kampus AI'), findsOneWidget);
  });
}
