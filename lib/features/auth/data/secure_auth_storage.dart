import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/auth_storage.dart';

/// [AuthStorage] backed by `flutter_secure_storage` (Android Keystore).
final class SecureAuthStorage implements AuthStorage {
  SecureAuthStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _kHash = 'auth_pin_hash';
  static const String _kSalt = 'auth_pin_salt';
  static const String _kIterations = 'auth_pin_iterations';
  static const String _kFailed = 'auth_failed_attempts';
  static const String _kLockedUntil = 'auth_locked_until_ms';

  @override
  Future<PinRecord?> readPinRecord() async {
    try {
      final String? hash = await _storage.read(key: _kHash);
      final String? salt = await _storage.read(key: _kSalt);
      final String? iterations = await _storage.read(key: _kIterations);
      if (hash == null || salt == null || iterations == null) return null;
      final int? iter = int.tryParse(iterations);
      if (iter == null || iter < 1) return null;
      return PinRecord(
        hash: base64Decode(hash),
        salt: base64Decode(salt),
        iterations: iter,
      );
    } catch (_) {
      // Unreadable store (e.g. restored from backup without the Keystore key):
      // behave like a fresh install and ask the user to create a new PIN.
      return null;
    }
  }

  @override
  Future<void> writePinRecord(PinRecord record) async {
    await _storage.write(key: _kHash, value: base64Encode(record.hash));
    await _storage.write(key: _kSalt, value: base64Encode(record.salt));
    await _storage.write(
      key: _kIterations,
      value: record.iterations.toString(),
    );
  }

  @override
  Future<LockoutRecord> readLockout() async {
    try {
      final int failed =
          int.tryParse(await _storage.read(key: _kFailed) ?? '') ?? 0;
      final int? untilMs = int.tryParse(
        await _storage.read(key: _kLockedUntil) ?? '',
      );
      return LockoutRecord(
        failedAttempts: failed < 0 ? 0 : failed,
        lockedUntil: untilMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(untilMs),
      );
    } catch (_) {
      return const LockoutRecord();
    }
  }

  @override
  Future<void> writeLockout({
    required int failedAttempts,
    DateTime? lockedUntil,
  }) async {
    await _storage.write(key: _kFailed, value: failedAttempts.toString());
    if (lockedUntil == null) {
      await _storage.delete(key: _kLockedUntil);
    } else {
      await _storage.write(
        key: _kLockedUntil,
        value: lockedUntil.millisecondsSinceEpoch.toString(),
      );
    }
  }
}
