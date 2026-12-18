import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../domain/auth_state.dart';
import 'auth_providers.dart';
import 'auth_scaffold.dart';
import 'pin_entry_view.dart';

/// Unlock screen: the user enters the PIN to access the app.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  Timer? _ticker;
  String? _message;

  @override
  void initState() {
    super.initState();
    // Refresh the lockout countdown once per second.
    _ticker = Timer.periodic(const Duration(seconds: 1), (Timer _) {
      if (!mounted) return;
      if (ref.read(authControllerProvider).lockedUntil != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<PinEntryResult> _onPin(String pin) async {
    final PinVerifyResult result = await ref
        .read(authControllerProvider.notifier)
        .verify(pin);
    if (!mounted) return PinEntryResult.accepted;

    switch (result) {
      case PinVerifyResult.success:
        return PinEntryResult.accepted; // router moves to the dashboard
      case PinVerifyResult.wrong:
        final int left = ref.read(authControllerProvider).remainingFreeAttempts;
        setState(() {
          _message = left > 0
              ? 'رمز اشتباه است. ${PersianFormat.digits(left)} تلاش دیگر باقی مانده است.'
              : 'رمز اشتباه است.';
        });
        return PinEntryResult.rejected;
      case PinVerifyResult.lockedOut:
        setState(() => _message = null);
        return PinEntryResult.rejected;
    }
  }

  Future<void> _showForgotDialog() {
    return showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('فراموشی رمز'),
          content: const Text(
            'رمز کاربران عادی قابل بازیابی نیست. اگر کلید کامل مدیر را دارید، '
            'می‌توانید با ورود مدیر، رمز این گوشی را دوباره تعیین کنید.\n\n'
            'پیش از نصب مجدد، از اطلاعات کاربران یک فایل پشتیبان تهیه کنید.',
            style: TextStyle(height: 1.8),
          ),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('متوجه شدم'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuthState auth = ref.watch(authControllerProvider);
    final Duration remaining = auth.lockRemaining;
    final bool isLockedOut = remaining > Duration.zero;

    final String? message = isLockedOut
        ? 'تلاش‌های ناموفق بیش از حد مجاز بود.\n'
              '${formatLockRemaining(remaining)} دیگر دوباره تلاش کنید.'
        : _message;

    final bool compact = MediaQuery.sizeOf(context).height < 840;

    return AuthScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AuthHeader(
            title: 'خوش آمدید',
            subtitle:
                'برای ورود، رمز ${PersianFormat.digits(AuthPolicy.pinLength)} رقمی خود را وارد کنید.',
          ),
          SizedBox(height: compact ? 14 : 28),
          PinEntryView(
            onCompleted: _onPin,
            enabled: !isLockedOut,
            message: message,
            messageIsError: isLockedOut || _message != null,
          ),
          TextButton(
            onPressed: _showForgotDialog,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text(
              'رمز را فراموش کرده‌اید؟',
              style: TextStyle(fontSize: 13),
            ),
          ),
          TextButton.icon(
            onPressed: () => context.push(AppRoutes.ownerUnlock),
            icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
            label: const Text('ورود / بازیابی توسط مدیر'),
          ),
        ],
      ),
    );
  }
}
