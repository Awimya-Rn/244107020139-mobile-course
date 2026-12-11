import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/sensitive_filter.dart';
import 'chat_controller.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  bool _hasInputText = false;

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    final nonEmpty = _inputController.text.trim().isNotEmpty;
    if (nonEmpty != _hasInputText) {
      setState(() => _hasInputText = nonEmpty);
    }
  }

  @override
  void dispose() {
    _inputController
      ..removeListener(_onInputChanged)
      ..dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _submitMessage() async {
    final text = _inputController.text;
    if (text.trim().isEmpty || ref.read(chatProvider).isLoading) return;
    if (text.trim().length > kMaxQuestionLength) {
      await ref.read(chatProvider.notifier).sendMessage(text);
      return;
    }
    _inputController.clear();
    await ref.read(chatProvider.notifier).sendMessage(text);
    _scrollToBottom();
  }

  Future<void> _openApiKeyDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _ApiKeySettingsDialog(),
    );
  }

  Future<void> _showBusyFallbackDialog(AiBusyDialogEvent event) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Layanan AI Sibuk'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(event.errorMessage),
            if (event.fallbackAnswer != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(dialogContext).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fallback (${event.fallbackOrigin ?? 'Data Lokal'}):',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(event.fallbackAnswer!),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            key: const Key('dismiss_busy_dialog_button'),
            onPressed: () {
              ref.read(chatProvider.notifier).clearBusyDialog();
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Tutup'),
          ),
          FilledButton(
            key: const Key('retry_ai_button'),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              ref.read(chatProvider.notifier).retryLastFailed();
            },
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);

    ref.listen<int>(
      chatProvider.select((s) => s.messages.length),
      (_, _) => _scrollToBottom(),
    );

    ref.listen<AiBusyDialogEvent?>(
      chatProvider.select((s) => s.busyDialogEvent),
      (previous, next) {
        if (next != null && next.eventId != previous?.eventId) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showBusyFallbackDialog(next);
          });
        }
      },
    );

    final canSend = !chatState.isLoading && _hasInputText;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Asisten Kampus AI'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Chip(
              label: Text(
                'Kuota: ${chatState.quotaRemaining}/${chatState.quotaLimit}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              visualDensity: VisualDensity.compact,
            ),
          ),
          IconButton(
            key: const Key('api_key_settings_button'),
            tooltip: 'Pengaturan API Key',
            icon: Icon(
              chatState.hasApiKey ? Icons.vpn_key : Icons.vpn_key_outlined,
            ),
            onPressed: _openApiKeyDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          if (chatState.isLoading)
            const LinearProgressIndicator(
              key: Key('chat_streaming_progress'),
              minHeight: 3,
            ),
          if (chatState.noticeMessage != null)
            MaterialBanner(
              key: const Key('chat_notice_banner'),
              content: Text(chatState.noticeMessage!),
              leading: const Icon(Icons.shield_outlined),
              actions: [
                TextButton(
                  onPressed: ref.read(chatProvider.notifier).dismissNotice,
                  child: const Text('Tutup'),
                ),
              ],
            ),
          Expanded(
            child: chatState.messages.isEmpty
                ? _buildEmptyState(context, chatState.hasApiKey)
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: chatState.messages.length,
                    itemBuilder: (_, index) =>
                        _ChatBubble(message: chatState.messages[index]),
                  ),
          ),
          _buildInputArea(
            context,
            canSend: canSend,
            isLoading: chatState.isLoading,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool hasApiKey) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.school_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'Halo! Saya Asisten Kampus.',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              hasApiKey
                  ? 'Tanyakan jadwal akademik, layanan perpustakaan, KRS, UKT, atau beasiswa. Jangan masukkan data pribadi seperti NIK.'
                  : 'Atur Gemini API key terlebih dahulu melalui ikon kunci di kanan atas sebelum memulai percakapan.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputArea(
    BuildContext context, {
    required bool canSend,
    required bool isLoading,
  }) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const Key('chat_input_field'),
                controller: _inputController,
                enabled: !isLoading,
                maxLength: kMaxQuestionLength,
                textInputAction: TextInputAction.send,
                minLines: 1,
                maxLines: 3,
                onSubmitted: (_) {
                  if (canSend) _submitMessage();
                },
                decoration: const InputDecoration(
                  hintText: 'Tulis pertanyaan seputar kampus...',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: IconButton.filled(
                key: const Key('chat_send_button'),
                tooltip: 'Kirim',
                onPressed: canSend ? _submitMessage : null,
                icon: isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final ChatMessage message;

  String? _sourceBadgeLabel(MessageSource source) => switch (source) {
    MessageSource.localCache => 'Dari Cache Lokal',
    MessageSource.localFallback => 'Fallback Data Lokal',
    MessageSource.systemError => 'Info Sistem',
    MessageSource.liveAi => null,
  };

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == ChatRole.user;
    final scheme = Theme.of(context).colorScheme;
    final bgColor = switch ((isUser, message.source)) {
      (true, _) => scheme.primaryContainer,
      (false, MessageSource.systemError) => scheme.errorContainer,
      (false, MessageSource.localFallback) => scheme.secondaryContainer,
      (false, _) => scheme.surfaceContainerHighest,
    };
    final textColor = switch ((isUser, message.source)) {
      (true, _) => scheme.onPrimaryContainer,
      (false, MessageSource.systemError) => scheme.onErrorContainer,
      (false, MessageSource.localFallback) => scheme.onSecondaryContainer,
      (false, _) => scheme.onSurface,
    };
    final badge = isUser ? null : _sourceBadgeLabel(message.source);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (badge != null) ...[
              Text(
                badge,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(fontWeight: FontWeight.bold, color: textColor),
              ),
              const SizedBox(height: 4),
            ],
            if (message.isStreaming && message.text.isEmpty)
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text('Asisten sedang mengetik...'),
                ],
              )
            else
              Text(message.text, style: TextStyle(color: textColor)),
            if (message.isStreaming && message.text.isNotEmpty) ...[
              const SizedBox(height: 6),
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ApiKeySettingsDialog extends ConsumerStatefulWidget {
  const _ApiKeySettingsDialog();

  @override
  ConsumerState<_ApiKeySettingsDialog> createState() =>
      _ApiKeySettingsDialogState();
}

class _ApiKeySettingsDialogState extends ConsumerState<_ApiKeySettingsDialog> {
  final _keyController = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref.read(chatProvider.notifier).saveApiKey(_keyController.text);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pengaturan Gemini API Key'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'API key disimpan terenkripsi di perangkat menggunakan flutter_secure_storage dan tidak pernah ditulis ke kode atau log.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('api_key_input_field'),
            controller: _keyController,
            obscureText: _obscure,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Gemini API Key',
              hintText: 'Masukkan API key AI Studio',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Tampilkan' : 'Sembunyikan',
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('save_api_key_button'),
          onPressed: _save,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
