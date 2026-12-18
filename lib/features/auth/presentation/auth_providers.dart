import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/navigator_keys.dart';
import '../data/secure_auth_storage.dart';
import '../domain/auth_state.dart';
import '../domain/auth_storage.dart';
import '../domain/pin_hasher.dart';

/// Persistence for the PIN hash. Override in tests with a fake.
final Provider<AuthStorage> authStorageProvider = Provider<AuthStorage>((ref) {
  return SecureAuthStorage();
});

/// Source of truth for "is the app locked?".
final NotifierProvider<AuthController, AuthState> authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  late AuthStorage _storage;

  @override
  AuthState build() {
    _storage = ref.read(authStorageProvider);
    Future<void>.microtask(_load);
    return const AuthState(status: AuthStatus.loading);
  }

  Future<void> _load() async {
    final PinRecord? record = await _storage.readPinRecord();
    if (record == null) {
      state = const AuthState(status: AuthStatus.needsSetup);
      return;
    }
    final LockoutRecord lockout = await _storage.readLockout();
    state = AuthState(
      status: AuthStatus.locked,
      failedAttempts: lockout.failedAttempts,
      lockedUntil: lockout.lockedUntil,
    );
  }

  /// Creates (or replaces) the PIN and unlocks the app.
  Future<void> setupPin(String pin) async {
    final Uint8List salt = PinHasher.generateSalt();
    final Uint8List hash = await PinHasher.derive(
      pin,
      salt,
      PinHasher.defaultIterations,
    );
    await _storage.writePinRecord(
      PinRecord(
        hash: hash,
        salt: salt,
        iterations: PinHasher.defaultIterations,
      ),
    );
    await _storage.writeLockout(failedAttempts: 0);
    state = const AuthState(status: AuthStatus.unlocked);
  }

  /// Checks [pin]. On success the app becomes unlocked and the brute-force
  /// counters are reset.
  Future<PinVerifyResult> verify(String pin) async {
    if (state.lockRemaining > Duration.zero) return PinVerifyResult.lockedOut;

    final PinRecord? record = await _storage.readPinRecord();
    if (record == null) {
      state = const AuthState(status: AuthStatus.needsSetup);
      return PinVerifyResult.wrong;
    }

    final Uint8List derived = await PinHasher.derive(
      pin,
      record.salt,
      record.iterations,
    );
    if (PinHasher.constantTimeEquals(derived, record.hash)) {
      await _storage.writeLockout(failedAttempts: 0);
      state = const AuthState(status: AuthStatus.unlocked);
      return PinVerifyResult.success;
    }

    final int attempts = state.failedAttempts + 1;
    final Duration lockFor = AuthPolicy.lockoutFor(attempts);
    final DateTime? until = lockFor == Duration.zero
        ? null
        : DateTime.now().add(lockFor);
    await _storage.writeLockout(failedAttempts: attempts, lockedUntil: until);
    state = AuthState(
      status: state.status,
      failedAttempts: attempts,
      lockedUntil: until,
    );
    return until == null ? PinVerifyResult.wrong : PinVerifyResult.lockedOut;
  }

  /// Locks the app immediately, closing any open dialog or bottom sheet.
  void lock() {
    if (state.status != AuthStatus.unlocked) return;
    rootNavigatorKey.currentState?.popUntil(
      (Route<dynamic> route) => route is! PopupRoute<dynamic>,
    );
    state = AuthState(
      status: AuthStatus.locked,
      failedAttempts: state.failedAttempts,
      lockedUntil: state.lockedUntil,
    );
  }
}
