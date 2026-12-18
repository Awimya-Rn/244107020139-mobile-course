import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/security/screen_protector.dart';
import 'auth_session_controller.dart';

class SecuritySessionPage extends ConsumerStatefulWidget {
  const SecuritySessionPage({super.key});

  @override
  ConsumerState<SecuritySessionPage> createState() =>
      _SecuritySessionPageState();
}

class _SecuritySessionPageState extends ConsumerState<SecuritySessionPage> {
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _newPasswordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    ScreenProtector.setSecureScreen(true);
  }

  @override
  void dispose() {
    ScreenProtector.setSecureScreen(false);
    _identifierController.dispose();
    _passwordController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  String _statusLabel(SessionStatus status) => switch (status) {
    SessionStatus.unauthenticated => 'Status: Belum Masuk',
    SessionStatus.authenticated => 'Status: Sesi Aktif (Terenkripsi)',
    SessionStatus.expired => 'Status: Sesi Kedaluwarsa (401)',
    SessionStatus.accessDenied => 'Status: Akses Ditolak (403)',
  };

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider);
    final notifier = ref.read(authSessionProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Keamanan Sesi & Privasi')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _statusLabel(session.status),
                      key: const Key('session_status_text'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (session.expiresAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Berlaku s.d. (UTC): ${session.expiresAt!.toIso8601String()}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Token disimpan di SecureTokenStore (Android Keystore AES-GCM / iOS Keychain first_unlock_this_device). Menghapus token di klien tidak mencabut sesi di server tanpa endpoint revokasi backend.',
                    ),
                  ],
                ),
              ),
            ),
            if (session.errorMessage != null) ...[
              const SizedBox(height: 12),
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    session.errorMessage!,
                    key: const Key('session_error_banner'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            ],
            if (session.statusMessage != null) ...[
              const SizedBox(height: 12),
              Card(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    session.statusMessage!,
                    key: const Key('session_info_banner'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (!session.isAuthenticated) ...[
              TextField(
                key: const Key('auth_identifier_field'),
                controller: _identifierController,
                enableSuggestions: false,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'ID Akun Uji (non-produksi)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('auth_password_field'),
                controller: _passwordController,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                // Membatasi salin/potong ke clipboard pada field kata sandi.
                enableInteractiveSelection: false,
                decoration: const InputDecoration(
                  labelText: 'Kata Sandi Uji (min. 8 karakter)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('auth_login_button'),
                onPressed: session.isBusy
                    ? null
                    : () async {
                        final ok = await notifier.login(
                          identifier: _identifierController.text,
                          password: _passwordController.text,
                        );
                        if (ok) {
                          _passwordController.clear();
                        }
                      },
                child: const Text('Masuk'),
              ),
            ] else ...[
              FilledButton.tonal(
                key: const Key('auth_access_resource_button'),
                onPressed: session.isBusy
                    ? null
                    : notifier.accessProtectedResource,
                child: const Text('Akses Data Terproteksi'),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('auth_new_password_field'),
                controller: _newPasswordController,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                enableInteractiveSelection: false,
                decoration: const InputDecoration(
                  labelText: 'Kata Sandi Baru (min. 8 karakter)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const Key('auth_change_password_button'),
                onPressed: session.isBusy
                    ? null
                    : () async {
                        final changed = await notifier.changePassword(
                          currentPassword: '',
                          newPassword: _newPasswordController.text,
                        );
                        if (changed) {
                          _newPasswordController.clear();
                        }
                      },
                child: const Text('Ganti Kata Sandi & Hapus Sesi'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('auth_logout_button'),
                onPressed: session.isBusy ? null : notifier.logout,
                child: const Text('Keluar (Hapus Token Lokal)'),
              ),
            ],
            const Divider(height: 32),
            OutlinedButton.icon(
              key: const Key('purge_local_cache_button'),
              onPressed: notifier.purgeLocalCaches,
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('Hapus Cache AI & Gambar Lokal'),
            ),
          ],
        ),
      ),
    );
  }
}
