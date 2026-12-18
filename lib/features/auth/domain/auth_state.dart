import 'package:flutter/foundation.dart';

/// High-level authentication status of the application.
enum AuthStatus {
  /// Reading the stored PIN record (splash).
  loading,

  /// No PIN exists yet: the first-run setup flow must be completed.
  needsSetup,

  /// A PIN exists and the app is locked.
  locked,

  /// The correct PIN was entered; the app content is accessible.
  unlocked,
}

/// Outcome of a PIN verification attempt.
enum PinVerifyResult { success, wrong, lockedOut }

/// Tunable security policy.
abstract final class AuthPolicy {
  /// Number of digits of the PIN.
  static const int pinLength = 6;

  /// Wrong attempts allowed before temporary lockouts begin.
  static const int freeAttempts = 5;

  /// How long the app may stay in the background before it re-locks.
  static const Duration autoLockGrace = Duration(seconds: 30);

  /// Lockout duration after [failedAttempts] consecutive wrong attempts.
  static Duration lockoutFor(int failedAttempts) {
    if (failedAttempts < freeAttempts) return Duration.zero;
    return switch (failedAttempts) {
      5 => const Duration(seconds: 30),
      6 => const Duration(minutes: 1),
      7 => const Duration(minutes: 5),
      8 => const Duration(minutes: 15),
      _ => const Duration(hours: 1),
    };
  }

  /// Returns a Persian reason when [pin] is too easy to guess, else `null`.
  static String? weakPinReason(String pin) {
    final List<int> d = pin.codeUnits.map((int c) => c - 48).toList();
    final bool allSame = d.every((int x) => x == d.first);
    bool ascending = true;
    bool descending = true;
    for (int i = 1; i < d.length; i++) {
      if (d[i] != d[i - 1] + 1) ascending = false;
      if (d[i] != d[i - 1] - 1) descending = false;
    }
    if (allSame || ascending || descending) {
      return 'این رمز خیلی ساده است؛ رمزی غیرتکراری و غیرپشت‌سرهم انتخاب کنید.';
    }
    return null;
  }
}

/// Immutable snapshot of the authentication state.
@immutable
class AuthState {
  const AuthState({
    required this.status,
    this.failedAttempts = 0,
    this.lockedUntil,
  });

  final AuthStatus status;
  final int failedAttempts;
  final DateTime? lockedUntil;

  /// Time left until PIN entry is allowed again (zero when not locked out).
  Duration get lockRemaining {
    final DateTime? until = lockedUntil;
    if (until == null) return Duration.zero;
    final Duration diff = until.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Wrong attempts left before the first temporary lockout.
  int get remainingFreeAttempts {
    final int left = AuthPolicy.freeAttempts - failedAttempts;
    return left < 0 ? 0 : left;
  }
}
