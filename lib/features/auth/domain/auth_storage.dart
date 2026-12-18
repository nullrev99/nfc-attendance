import 'dart:typed_data';

/// Salted PIN hash as persisted on the device.
class PinRecord {
  const PinRecord({
    required this.hash,
    required this.salt,
    required this.iterations,
  });

  final Uint8List hash;
  final Uint8List salt;
  final int iterations;
}

/// Persisted brute-force protection state.
class LockoutRecord {
  const LockoutRecord({this.failedAttempts = 0, this.lockedUntil});

  final int failedAttempts;
  final DateTime? lockedUntil;
}

/// Persistence boundary of the auth feature (secure storage in production,
/// an in-memory fake in tests).
abstract interface class AuthStorage {
  Future<PinRecord?> readPinRecord();

  Future<void> writePinRecord(PinRecord record);

  Future<LockoutRecord> readLockout();

  Future<void> writeLockout({
    required int failedAttempts,
    DateTime? lockedUntil,
  });
}
