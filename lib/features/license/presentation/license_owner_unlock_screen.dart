import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../auth/domain/auth_state.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/auth_scaffold.dart';
import 'license_providers.dart';

final class LicenseOwnerUnlockScreen extends ConsumerStatefulWidget {
  const LicenseOwnerUnlockScreen({super.key});

  @override
  ConsumerState<LicenseOwnerUnlockScreen> createState() =>
      _LicenseOwnerUnlockScreenState();
}

class _LicenseOwnerUnlockScreenState
    extends ConsumerState<LicenseOwnerUnlockScreen> {
  final TextEditingController _keyController = TextEditingController();
  bool _obscured = true;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final String key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() => _message = 'کلید کامل مدیر را وارد کنید.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    final Result<void> result = await ref
        .read(licenseControllerProvider.notifier)
        .unlockOwner(key);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        _keyController.clear();
        setState(() => _busy = false);
        AppSnackBar.showSuccess(context, 'دسترسی کامل مدیر فعال شد.');
        final AuthStatus authStatus = ref.read(authControllerProvider).status;
        if (authStatus == AuthStatus.locked) {
          context.go(AppRoutes.ownerPinRecovery);
        } else if (authStatus == AuthStatus.unlocked) {
          context.go(AppRoutes.ownerPanel);
        }
      },
      onFailure: (Failure failure) {
        setState(() {
          _busy = false;
          _message = failure.message;
        });
      },
    );
  }

  Future<void> _paste() async {
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null) return;
    _keyController.text = data!.text!.trim();
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: _busy ? null : () => context.pop(),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const AuthHeader(
              title: 'ورود مدیر کامل',
              subtitle:
                  'کلید خصوصی مدیر فقط روی گوشی شما نگهداری می‌شود و هرگز به مشتریان داده نمی‌شود.',
            ),
            const SizedBox(height: 24),
            if (_message != null)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _message!,
                  style: const TextStyle(color: AppColors.error, height: 1.6),
                ),
              ),
            TextField(
              controller: _keyController,
              enabled: !_busy,
              obscureText: _obscured,
              autocorrect: false,
              enableSuggestions: false,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12),
              decoration: InputDecoration(
                labelText: 'کلید کامل مدیر',
                prefixIcon: const Icon(Icons.key_rounded),
                border: const OutlineInputBorder(),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'چسباندن',
                      onPressed: _busy ? null : _paste,
                      icon: const Icon(Icons.content_paste_rounded),
                    ),
                    IconButton(
                      tooltip: _obscured ? 'نمایش' : 'پنهان',
                      onPressed: () => setState(() => _obscured = !_obscured),
                      icon: Icon(
                        _obscured
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _unlock,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.admin_panel_settings_rounded),
              label: const Text('ورود به پنل مدیر'),
            ),
            const SizedBox(height: 14),
            const Text(
              'کلید کامل را در فایل پشتیبان، پیام‌رسان یا جای مشترک قرار ندهید. اگر از دست برود، امکان صدور لایسنس جدید از بین می‌رود.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
