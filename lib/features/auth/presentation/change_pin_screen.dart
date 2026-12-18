import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../domain/auth_state.dart';
import 'auth_providers.dart';
import 'auth_scaffold.dart';
import 'pin_entry_view.dart';

enum _ChangeStep { current, newPin, confirm }

/// Settings flow: verify the current PIN, then choose and confirm a new one.
class ChangePinScreen extends ConsumerStatefulWidget {
  const ChangePinScreen({super.key});

  @override
  ConsumerState<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends ConsumerState<ChangePinScreen> {
  _ChangeStep _step = _ChangeStep.current;
  String? _currentPin;
  String? _newPin;
  String? _message;
  bool _isError = false;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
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

  void _setMessage(String? text, {bool error = true}) {
    setState(() {
      _message = text;
      _isError = error && text != null;
    });
  }

  Future<PinEntryResult> _onPin(String pin) async {
    switch (_step) {
      case _ChangeStep.current:
        final PinVerifyResult result = await ref
            .read(authControllerProvider.notifier)
            .verify(pin);
        if (!mounted) return PinEntryResult.accepted;
        switch (result) {
          case PinVerifyResult.success:
            setState(() {
              _currentPin = pin;
              _step = _ChangeStep.newPin;
              _message = null;
              _isError = false;
            });
            return PinEntryResult.clear;
          case PinVerifyResult.wrong:
            final int left = ref
                .read(authControllerProvider)
                .remainingFreeAttempts;
            _setMessage(
              left > 0
                  ? 'رمز فعلی اشتباه است. ${PersianFormat.digits(left)} تلاش دیگر باقی مانده است.'
                  : 'رمز فعلی اشتباه است.',
            );
            return PinEntryResult.rejected;
          case PinVerifyResult.lockedOut:
            _setMessage(null);
            return PinEntryResult.rejected;
        }

      case _ChangeStep.newPin:
        if (pin == _currentPin) {
          _setMessage('رمز جدید باید با رمز فعلی متفاوت باشد.');
          return PinEntryResult.rejected;
        }
        final String? weak = AuthPolicy.weakPinReason(pin);
        if (weak != null) {
          _setMessage(weak);
          return PinEntryResult.rejected;
        }
        setState(() {
          _newPin = pin;
          _step = _ChangeStep.confirm;
          _message = null;
          _isError = false;
        });
        return PinEntryResult.clear;

      case _ChangeStep.confirm:
        if (pin != _newPin) {
          setState(() {
            _newPin = null;
            _step = _ChangeStep.newPin;
            _message =
                'دو رمز با هم یکسان نبودند. رمز جدید را دوباره وارد کنید.';
            _isError = true;
          });
          return PinEntryResult.rejected;
        }
        try {
          await ref.read(authControllerProvider.notifier).setupPin(pin);
        } catch (_) {
          if (!mounted) return PinEntryResult.accepted;
          _setMessage('ذخیره رمز با خطا مواجه شد. دوباره تلاش کنید.');
          return PinEntryResult.rejected;
        }
        if (!mounted) return PinEntryResult.accepted;
        AppSnackBar.showSuccess(context, 'رمز ورود با موفقیت تغییر کرد.');
        context.pop();
        return PinEntryResult.accepted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuthState auth = ref.watch(authControllerProvider);
    final Duration remaining = auth.lockRemaining;
    final bool isLockedOut =
        _step == _ChangeStep.current && remaining > Duration.zero;

    final String title = switch (_step) {
      _ChangeStep.current => 'رمز فعلی',
      _ChangeStep.newPin => 'رمز جدید',
      _ChangeStep.confirm => 'تکرار رمز جدید',
    };
    final String subtitle = switch (_step) {
      _ChangeStep.current => 'برای ادامه، رمز فعلی خود را وارد کنید.',
      _ChangeStep.newPin =>
        'رمز جدید ${PersianFormat.digits(AuthPolicy.pinLength)} رقمی را وارد کنید.',
      _ChangeStep.confirm => 'رمز جدید را یک بار دیگر وارد کنید.',
    };

    final String? message = isLockedOut
        ? 'تلاش‌های ناموفق بیش از حد مجاز بود.\n'
              '${formatLockRemaining(remaining)} دیگر دوباره تلاش کنید.'
        : _message;

    return AuthScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('تغییر رمز ورود'),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AuthHeader(title: title, subtitle: subtitle),
          const SizedBox(height: 28),
          PinEntryView(
            key: ValueKey<_ChangeStep>(_step),
            onCompleted: _onPin,
            enabled: !isLockedOut,
            message: message,
            messageIsError: isLockedOut || _isError,
          ),
        ],
      ),
    );
  }
}
