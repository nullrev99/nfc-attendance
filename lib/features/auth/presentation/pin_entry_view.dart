import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../domain/auth_state.dart';
import 'pin_pad.dart';

/// What the PIN entry view should do after [PinEntryView.onCompleted] returns.
enum PinEntryResult {
  /// Success: keep the dots filled (the screen is about to change).
  accepted,

  /// Wrong input: shake, vibrate and clear the dots.
  rejected,

  /// Silently clear the dots (e.g. moving to the "confirm" step).
  clear,
}

/// Formats a lockout duration as `mm:ss` with Persian digits.
String formatLockRemaining(Duration remaining) {
  final int seconds = (remaining.inMilliseconds / 1000).ceil();
  final String mm = (seconds ~/ 60).toString().padLeft(2, '0');
  final String ss = (seconds % 60).toString().padLeft(2, '0');
  return PersianFormat.digits('$mm:$ss');
}

/// PIN dots + feedback message + keypad. Owns the typed digits; the parent
/// only decides what a completed PIN means.
class PinEntryView extends StatefulWidget {
  const PinEntryView({
    super.key,
    required this.onCompleted,
    this.enabled = true,
    this.message,
    this.messageIsError = false,
  });

  final Future<PinEntryResult> Function(String pin) onCompleted;
  final bool enabled;
  final String? message;
  final bool messageIsError;

  @override
  State<PinEntryView> createState() => _PinEntryViewState();
}

class _PinEntryViewState extends State<PinEntryView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  String _pin = '';
  bool _busy = false;
  bool _errorFlash = false;

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _onDigit(String digit) {
    if (!widget.enabled || _busy || _pin.length >= AuthPolicy.pinLength) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _errorFlash = false;
      _pin += digit;
    });
    if (_pin.length == AuthPolicy.pinLength) {
      unawaited(_submit());
    }
  }

  void _onBackspace() {
    if (!widget.enabled || _busy || _pin.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _errorFlash = false;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  Future<void> _submit() async {
    _busy = true;
    final String pin = _pin;
    // Let the last dot render before the (possibly slow) verification starts.
    await Future<void>.delayed(const Duration(milliseconds: 140));

    PinEntryResult result;
    try {
      result = await widget.onCompleted(pin);
    } catch (_) {
      result = PinEntryResult.clear;
    }
    if (!mounted) return;

    switch (result) {
      case PinEntryResult.accepted:
        break;
      case PinEntryResult.clear:
        setState(() => _pin = '');
      case PinEntryResult.rejected:
        setState(() => _errorFlash = true);
        unawaited(HapticFeedback.heavyImpact());
        await _shake.forward(from: 0);
        if (!mounted) return;
        setState(() => _pin = '');
    }
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AnimatedBuilder(
          animation: _shake,
          builder: (BuildContext context, Widget? child) {
            final double t = _shake.value;
            final double dx = math.sin(t * math.pi * 6) * 12 * (1 - t);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: _PinDots(filled: _pin.length, error: _errorFlash),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 44,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: widget.message == null
                ? const SizedBox.shrink(key: ValueKey<String>('none'))
                : Text(
                    widget.message!,
                    key: ValueKey<String>(widget.message!),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.6,
                      color: widget.messageIsError
                          ? AppColors.error
                          : AppColors.textSecondary,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        PinPad(
          enabled: widget.enabled,
          onDigit: _onDigit,
          onBackspace: _onBackspace,
        ),
      ],
    );
  }
}

class _PinDots extends StatelessWidget {
  const _PinDots({required this.filled, required this.error});

  final int filled;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final Color active = error ? AppColors.error : AppColors.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < AuthPolicy.pinLength; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutBack,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            width: i < filled ? 18 : 15,
            height: i < filled ? 18 : 15,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < filled ? active : Colors.transparent,
              border: Border.all(
                color: i < filled ? active : AppColors.border,
                width: 1.8,
              ),
              boxShadow: i < filled
                  ? <BoxShadow>[
                      BoxShadow(
                        color: active.withValues(alpha: 0.45),
                        blurRadius: 12,
                      ),
                    ]
                  : null,
            ),
          ),
      ],
    );
  }
}
