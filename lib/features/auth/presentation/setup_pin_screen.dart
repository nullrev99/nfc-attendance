import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../domain/auth_state.dart';
import 'auth_providers.dart';
import 'auth_scaffold.dart';
import 'pin_entry_view.dart';

/// First-run flow: choose a PIN, then confirm it.
class SetupPinScreen extends ConsumerStatefulWidget {
  const SetupPinScreen({super.key, this.isRecovery = false});

  final bool isRecovery;

  @override
  ConsumerState<SetupPinScreen> createState() => _SetupPinScreenState();
}

class _SetupPinScreenState extends ConsumerState<SetupPinScreen> {
  String? _first;
  String? _message;
  bool _isError = false;

  Future<PinEntryResult> _onPin(String pin) async {
    // Step 1: choose.
    if (_first == null) {
      final String? weak = AuthPolicy.weakPinReason(pin);
      if (weak != null) {
        setState(() {
          _message = weak;
          _isError = true;
        });
        return PinEntryResult.rejected;
      }
      setState(() {
        _first = pin;
        _message = null;
        _isError = false;
      });
      return PinEntryResult.clear;
    }

    // Step 2: confirm.
    if (pin != _first) {
      setState(() {
        _first = null;
        _message = 'دو رمز با هم یکسان نبودند. دوباره از اول شروع کنید.';
        _isError = true;
      });
      return PinEntryResult.rejected;
    }

    try {
      await ref.read(authControllerProvider.notifier).setupPin(pin);
      return PinEntryResult.accepted; // router moves to the dashboard
    } catch (_) {
      if (!mounted) return PinEntryResult.accepted;
      setState(() {
        _first = null;
        _message = 'ذخیره رمز با خطا مواجه شد. دوباره تلاش کنید.';
        _isError = true;
      });
      return PinEntryResult.rejected;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool confirming = _first != null;
    final String digits = PersianFormat.digits(AuthPolicy.pinLength);

    return AuthScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AuthHeader(
            title: confirming
                ? 'تکرار رمز'
                : (widget.isRecovery
                      ? 'بازیابی رمز توسط مدیر'
                      : 'ساخت رمز ورود'),
            subtitle: confirming
                ? 'رمز را یک بار دیگر وارد کنید.'
                : 'یک رمز $digits رقمی جدید برای محافظت از اطلاعات انتخاب کنید.\n'
                      'این رمز قابل بازیابی نیست؛ آن را فراموش نکنید.',
          ),
          const SizedBox(height: 18),
          _StepBars(current: confirming ? 1 : 0),
          const SizedBox(height: 22),
          PinEntryView(
            key: ValueKey<bool>(confirming),
            onCompleted: _onPin,
            message: _message,
            messageIsError: _isError,
          ),
          SizedBox(
            height: 40,
            child: confirming
                ? TextButton(
                    onPressed: () => setState(() {
                      _first = null;
                      _message = null;
                      _isError = false;
                    }),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                    ),
                    child: const Text('ویرایش رمز'),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

class _StepBars extends StatelessWidget {
  const _StepBars({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < 2; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: 30,
            height: 4,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: i <= current ? AppColors.primary : AppColors.border,
            ),
          ),
      ],
    );
  }
}
