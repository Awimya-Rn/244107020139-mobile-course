import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/ai_cache.dart';
import '../ai/ai_service.dart';
import '../ai/campus_fallback.dart';
import '../ai/daily_quota.dart';
import '../ai/sensitive_filter.dart';

enum ChatRole { user, assistant }

enum MessageSource { liveAi, localCache, localFallback, systemError }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.isStreaming = false,
    this.source = MessageSource.liveAi,
  });

  final String id;
  final ChatRole role;
  final String text;
  final DateTime createdAt;
  final bool isStreaming;
  final MessageSource source;

  ChatMessage copyWith({
    String? text,
    bool? isStreaming,
    MessageSource? source,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      createdAt: createdAt,
      isStreaming: isStreaming ?? this.isStreaming,
      source: source ?? this.source,
    );
  }
}

/// Event satu-kali untuk memunculkan dialog "Layanan AI Sibuk" pada UI.
class AiBusyDialogEvent {
  const AiBusyDialogEvent({
    required this.eventId,
    required this.errorMessage,
    required this.failedQuestion,
    this.fallbackAnswer,
    this.fallbackOrigin,
  });

  final int eventId;
  final String errorMessage;
  final String failedQuestion;
  final String? fallbackAnswer;
  final String? fallbackOrigin;
}

class ChatState {
  const ChatState({
    this.messages = const [],
    this.isLoading = false,
    this.hasApiKey = false,
    this.quotaUsed = 0,
    this.quotaLimit = kDefaultDailyRequestLimit,
    this.noticeMessage,
    this.lastFailedQuestion,
    this.busyDialogEvent,
  });

  final List<ChatMessage> messages;
  final bool isLoading;
  final bool hasApiKey;
  final int quotaUsed;
  final int quotaLimit;
  final String? noticeMessage;
  final String? lastFailedQuestion;
  final AiBusyDialogEvent? busyDialogEvent;

  int get quotaRemaining => (quotaLimit - quotaUsed).clamp(0, quotaLimit);

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? isLoading,
    bool? hasApiKey,
    int? quotaUsed,
    int? quotaLimit,
    String? noticeMessage,
    bool clearNotice = false,
    String? lastFailedQuestion,
    bool clearLastFailed = false,
    AiBusyDialogEvent? busyDialogEvent,
    bool clearBusyDialog = false,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      hasApiKey: hasApiKey ?? this.hasApiKey,
      quotaUsed: quotaUsed ?? this.quotaUsed,
      quotaLimit: quotaLimit ?? this.quotaLimit,
      noticeMessage: clearNotice ? null : (noticeMessage ?? this.noticeMessage),
      lastFailedQuestion: clearLastFailed
          ? null
          : (lastFailedQuestion ?? this.lastFailedQuestion),
      busyDialogEvent: clearBusyDialog
          ? null
          : (busyDialogEvent ?? this.busyDialogEvent),
    );
  }
}

class ChatNotifier extends Notifier<ChatState> {
  int _msgCounter = 0;
  int _eventCounter = 0;
  bool _isDisposed = false;

  @override
  ChatState build() {
    _isDisposed = false;
    ref.onDispose(() {
      _isDisposed = true;
    });
    Future.microtask(_initializeStatus);
    return const ChatState();
  }

  String _nextMessageId() =>
      'msg_${++_msgCounter}_${DateTime.now().microsecondsSinceEpoch}';

  Future<void> _initializeStatus() async {
    final hasKey = await ref.read(aiServiceProvider).hasApiKey();
    final quota = await ref.read(dailyQuotaTrackerProvider).getStatus();
    if (_isDisposed) return;
    state = state.copyWith(
      hasApiKey: hasKey,
      quotaUsed: quota.used,
      quotaLimit: quota.limit,
    );
  }

  Future<void> saveApiKey(String apiKey) async {
    final aiService = ref.read(aiServiceProvider);
    await aiService.saveApiKey(apiKey);
    final hasKey = await aiService.hasApiKey();
    if (_isDisposed) return;
    state = state.copyWith(
      hasApiKey: hasKey,
      noticeMessage: hasKey
          ? 'API key berhasil disimpan secara aman di perangkat.'
          : 'API key telah dihapus dari penyimpanan aman.',
    );
  }

  void dismissNotice() {
    state = state.copyWith(clearNotice: true);
  }

  void clearBusyDialog() {
    state = state.copyWith(clearBusyDialog: true);
  }

  Future<void> retryLastFailed() async {
    final question = state.lastFailedQuestion;
    if (question == null || question.isEmpty || state.isLoading) return;
    state = state.copyWith(clearBusyDialog: true);
    await _sendSanitizedQuestion(
      sanitizedQuestion: question,
      appendUserBubble: false,
    );
  }

  Future<void> sendMessage(String rawInput) async {
    if (state.isLoading) return;
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return;

    // 1. Filter panjang input dan data pribadi sensitif (NIK, telepon, email).
    final filterResult = ref.read(sensitiveDataFilterProvider).inspect(trimmed);
    if (filterResult.isRejected) {
      state = state.copyWith(noticeMessage: filterResult.userNotice);
      return;
    }

    if (filterResult.userNotice != null) {
      state = state.copyWith(noticeMessage: filterResult.userNotice);
    } else {
      state = state.copyWith(clearNotice: true);
    }

    await _sendSanitizedQuestion(
      sanitizedQuestion: filterResult.sanitizedText,
      appendUserBubble: true,
    );
  }

  Future<void> _sendSanitizedQuestion({
    required String sanitizedQuestion,
    required bool appendUserBubble,
  }) async {
    final now = DateTime.now();
    final updatedMessages = [...state.messages];

    if (appendUserBubble) {
      updatedMessages.add(
        ChatMessage(
          id: _nextMessageId(),
          role: ChatRole.user,
          text: sanitizedQuestion,
          createdAt: now,
        ),
      );
    }

    // 2. Cek cache lokal untuk pertanyaan yang sama (hemat kuota & biaya).
    final cache = ref.read(aiResponseCacheProvider);
    final exactCached = await cache.getExact(sanitizedQuestion);
    if (exactCached != null) {
      updatedMessages.add(
        ChatMessage(
          id: _nextMessageId(),
          role: ChatRole.assistant,
          text: exactCached,
          createdAt: now,
          source: MessageSource.localCache,
        ),
      );
      state = state.copyWith(
        messages: updatedMessages,
        clearLastFailed: true,
        clearBusyDialog: true,
      );
      return;
    }

    // 3. Cek kuota harian aplikasi sebelum melakukan request jaringan.
    final quotaTracker = ref.read(dailyQuotaTrackerProvider);
    final quotaStatus = await quotaTracker.getStatus();
    if (quotaStatus.isExhausted) {
      final fallback = await _resolveFallback(sanitizedQuestion);
      updatedMessages.add(
        ChatMessage(
          id: _nextMessageId(),
          role: ChatRole.assistant,
          text:
              fallback?.answer ??
              'Batas permintaan harian (${quotaStatus.limit} pesan/hari) telah habis. Silakan coba lagi besok.',
          createdAt: now,
          source: fallback != null
              ? MessageSource.localFallback
              : MessageSource.systemError,
        ),
      );
      state = state.copyWith(
        messages: updatedMessages,
        quotaUsed: quotaStatus.used,
        quotaLimit: quotaStatus.limit,
        noticeMessage:
            'Batas request harian (${quotaStatus.limit}/hari) tercapai.',
      );
      return;
    }

    // 4. Streaming dari Gemini API.
    final assistantId = _nextMessageId();
    updatedMessages.add(
      ChatMessage(
        id: assistantId,
        role: ChatRole.assistant,
        text: '',
        createdAt: now,
        isStreaming: true,
      ),
    );

    state = state.copyWith(
      messages: updatedMessages,
      isLoading: true,
      clearLastFailed: true,
      clearBusyDialog: true,
    );

    final buffer = StringBuffer();
    try {
      await for (final chunk
          in ref.read(aiServiceProvider).ask(sanitizedQuestion)) {
        if (_isDisposed) return;
        buffer.write(chunk);
        _updateMessage(
          assistantId,
          text: buffer.toString(),
          isStreaming: true,
          source: MessageSource.liveAi,
        );
      }
      if (_isDisposed) return;

      final finalAnswer = buffer.toString().trim();
      final updatedQuota = await quotaTracker.recordRequest();
      await cache.put(sanitizedQuestion, finalAnswer);
      if (_isDisposed) return;

      final completedMessages = [
        for (final msg in state.messages)
          if (msg.id == assistantId)
            msg.copyWith(
              text: finalAnswer,
              isStreaming: false,
              source: MessageSource.liveAi,
            )
          else
            msg,
      ];
      state = state.copyWith(
        messages: completedMessages,
        isLoading: false,
        quotaUsed: updatedQuota.used,
        quotaLimit: updatedQuota.limit,
      );
    } on AiServiceException catch (e) {
      await _handleAiFailure(
        assistantId: assistantId,
        question: sanitizedQuestion,
        errorMessage: e.message,
        showBusyDialog: e.isServiceBusyOrUnavailable,
      );
    } catch (_) {
      await _handleAiFailure(
        assistantId: assistantId,
        question: sanitizedQuestion,
        errorMessage: 'Layanan AI sedang tidak dapat dihubungi saat ini.',
        showBusyDialog: true,
      );
    }
  }

  Future<void> _handleAiFailure({
    required String assistantId,
    required String question,
    required String errorMessage,
    required bool showBusyDialog,
  }) async {
    final fallback = showBusyDialog ? await _resolveFallback(question) : null;
    if (_isDisposed) return;

    if (fallback != null) {
      _updateMessage(
        assistantId,
        text: fallback.answer,
        isStreaming: false,
        source: MessageSource.localFallback,
      );
    } else {
      _updateMessage(
        assistantId,
        text: errorMessage,
        isStreaming: false,
        source: MessageSource.systemError,
      );
    }

    state = state.copyWith(
      isLoading: false,
      lastFailedQuestion: question,
      busyDialogEvent: showBusyDialog
          ? AiBusyDialogEvent(
              eventId: ++_eventCounter,
              errorMessage: errorMessage,
              failedQuestion: question,
              fallbackAnswer: fallback?.answer,
              fallbackOrigin: fallback?.origin,
            )
          : null,
    );
  }

  Future<({String answer, String origin})?> _resolveFallback(
    String question,
  ) async {
    final similarCached = await ref
        .read(aiResponseCacheProvider)
        .findSimilar(question);
    if (similarCached != null) {
      return (answer: similarCached, origin: 'Cache Lokal');
    }
    final localFaq = ref
        .read(campusLocalFallbackProvider)
        .findFallbackAnswer(question);
    if (localFaq != null) {
      return (answer: localFaq, origin: 'Data Lokal Kampus');
    }
    return null;
  }

  void _updateMessage(
    String id, {
    required String text,
    required bool isStreaming,
    required MessageSource source,
  }) {
    final updated = [
      for (final msg in state.messages)
        if (msg.id == id)
          msg.copyWith(text: text, isStreaming: isStreaming, source: source)
        else
          msg,
    ];
    state = state.copyWith(messages: updated);
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);
