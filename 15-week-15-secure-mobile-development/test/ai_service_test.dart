import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aplikasi_pertama/ai/ai_cache.dart';
import 'package:aplikasi_pertama/ai/ai_service.dart';
import 'package:aplikasi_pertama/ai/daily_quota.dart';
import 'package:aplikasi_pertama/ai/sensitive_filter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  group('AiService unit tests', () {
    test('mengirim header x-goog-api-key, system instruction, dan mem-parse stream SSE', () async {
      final storage = FakeAiStorage({kAiApiKeyStorageKey: 'dummy-test-token'});
      final client = FakeSseHttpClient(
        handlers: [
          (_) async => FakeSseHttpClient.sseSuccessResponse([
            'Perpustakaan buka ',
            'Senin sampai Jumat pukul 08.00–16.00 WIB.',
          ]),
        ],
      );
      final service = AiService(client: client, storage: storage);

      final chunks = await service.ask('Kapan perpustakaan buka?').toList();

      expect(chunks, [
        'Perpustakaan buka ',
        'Senin sampai Jumat pukul 08.00–16.00 WIB.',
      ]);
      expect(client.sendCount, 1);

      final sentRequest = client.capturedRequests.single;
      expect(sentRequest.url.host, 'generativelanguage.googleapis.com');
      expect(
        sentRequest.url.path,
        '/v1beta/models/$kGeminiModel:streamGenerateContent',
      );
      expect(sentRequest.url.queryParameters['alt'], 'sse');
      expect(sentRequest.url.queryParameters.containsKey('key'), isFalse);
      expect(sentRequest.headers['x-goog-api-key'], 'dummy-test-token');

      final decodedBody =
          jsonDecode(client.capturedBodies.single) as Map<String, dynamic>;
      final sysParts =
          (decodedBody['system_instruction'] as Map<String, dynamic>)['parts']
              as List<dynamic>;
      expect(
        (sysParts.first as Map<String, dynamic>)['text'],
        kCampusSystemInstruction,
      );
    });

    test(
      'menolak panggilan ketika API key kosong tanpa memanggil HTTP',
      () async {
        final storage = FakeAiStorage();
        final client = FakeSseHttpClient();
        final service = AiService(client: client, storage: storage);

        await expectLater(
          service.ask('Halo asisten').toList(),
          throwsA(
            isA<AiServiceException>().having(
              (e) => e.type,
              'type',
              AiErrorType.missingApiKey,
            ),
          ),
        );
        expect(client.sendCount, 0);
      },
    );

    test('memetakan status HTTP 429 menjadi rateLimited yang ramah', () async {
      final storage = FakeAiStorage({kAiApiKeyStorageKey: 'dummy-test-token'});
      final client = FakeSseHttpClient(
        handlers: [(_) async => FakeSseHttpClient.statusResponse(429)],
      );
      final service = AiService(client: client, storage: storage);

      await expectLater(
        service.ask('Info beasiswa').toList(),
        throwsA(
          isA<AiServiceException>()
              .having((e) => e.type, 'type', AiErrorType.rateLimited)
              .having((e) => e.statusCode, 'statusCode', 429)
              .having(
                (e) => e.isServiceBusyOrUnavailable,
                'isServiceBusyOrUnavailable',
                isTrue,
              ),
        ),
      );
    });

    test('memetakan status HTTP 500 menjadi serverError yang ramah', () async {
      final storage = FakeAiStorage({kAiApiKeyStorageKey: 'dummy-test-token'});
      final client = FakeSseHttpClient(
        handlers: [(_) async => FakeSseHttpClient.statusResponse(500)],
      );
      final service = AiService(client: client, storage: storage);

      await expectLater(
        service.ask('Info UKT').toList(),
        throwsA(
          isA<AiServiceException>()
              .having((e) => e.type, 'type', AiErrorType.serverError)
              .having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });

    test(
      'menangani TimeoutException, SocketException, dan respons kosong',
      () async {
        final storage = FakeAiStorage({
          kAiApiKeyStorageKey: 'dummy-test-token',
        });
        final client = FakeSseHttpClient(
          handlers: [
            (_) async => throw TimeoutException('simulated timeout'),
            (_) async => throw const SocketException('offline'),
            (_) async => FakeSseHttpClient.sseSuccessResponse(const ['']),
          ],
        );
        final service = AiService(client: client, storage: storage);

        await expectLater(
          service.ask('Tes timeout').toList(),
          throwsA(
            isA<AiServiceException>().having(
              (e) => e.type,
              'type',
              AiErrorType.timeout,
            ),
          ),
        );

        await expectLater(
          service.ask('Tes offline').toList(),
          throwsA(
            isA<AiServiceException>().having(
              (e) => e.type,
              'type',
              AiErrorType.noInternet,
            ),
          ),
        );

        await expectLater(
          service.ask('Tes kosong').toList(),
          throwsA(
            isA<AiServiceException>().having(
              (e) => e.type,
              'type',
              AiErrorType.emptyResponse,
            ),
          ),
        );
      },
    );
  });

  group('SensitiveDataFilter, Cache, & DailyQuota unit tests', () {
    test('menyamarkan NIK 16 digit, nomor telepon, dan alamat email', () {
      const filter = SensitiveDataFilter();
      final result = filter.inspect(
        'NIK saya 3573012345678901, HP 0812-3456-7890, email budi@kampus.ac.id.',
      );

      expect(result.isRejected, isFalse);
      expect(result.hasSensitiveData, isTrue);
      expect(
        result.detectedTypes,
        containsAll([
          SensitiveDataType.nik,
          SensitiveDataType.phone,
          SensitiveDataType.email,
        ]),
      );
      expect(result.sanitizedText, contains('[NIK DISAMARKAN]'));
      expect(result.sanitizedText, contains('[TELEPON DISAMARKAN]'));
      expect(result.sanitizedText, contains('[EMAIL DISAMARKAN]'));
      expect(result.sanitizedText, isNot(contains('3573012345678901')));
      expect(result.sanitizedText, isNot(contains('0812-3456-7890')));
      expect(result.sanitizedText, isNot(contains('budi@kampus.ac.id')));
      expect(result.userNotice, isNotNull);
    });

    test('menolak pesan yang melebihi batas panjang karakter', () {
      const filter = SensitiveDataFilter(maxLength: 20);
      final result = filter.inspect(
        'Pertanyaan ini jauh lebih panjang dari dua puluh karakter',
      );

      expect(result.isRejected, isTrue);
      expect(result.userNotice, contains('terlalu panjang'));
    });

    test(
      'AiResponseCache menyimpan dan menormalisasi pertanyaan serupa',
      () async {
        final cache = AiResponseCache(storage: FakeAiStorage());
        await cache.put('  Kapan jadwal KRS? ', 'Jadwal KRS minggu depan.');

        expect(
          await cache.getExact('kapan jadwal krs'),
          'Jadwal KRS minggu depan.',
        );
      },
    );

    test(
      'DailyQuotaTracker membatasi kuota harian dan reset di hari baru',
      () async {
        var currentDay = DateTime(2026, 12, 10, 9);
        final quota = DailyQuotaTracker(
          storage: FakeAiStorage(),
          dailyLimit: 2,
          clock: () => currentDay,
        );

        expect(await quota.canMakeRequest(), isTrue);
        await quota.recordRequest();
        await quota.recordRequest();
        expect(await quota.canMakeRequest(), isFalse);

        // Hari berikutnya otomatis di-reset.
        currentDay = DateTime(2026, 12, 11, 8);
        expect(await quota.canMakeRequest(), isTrue);
        expect((await quota.getStatus()).remaining, 2);
      },
    );
  });
}
