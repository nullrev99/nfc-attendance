import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/features/auth/domain/auth_state.dart';
import 'package:nfc_attendance/features/auth/domain/auth_storage.dart';
import 'package:nfc_attendance/features/auth/domain/pin_hasher.dart';
import 'package:nfc_attendance/features/auth/presentation/auth_providers.dart';

class _FakeAuthStorage implements AuthStorage {
  PinRecord? record;
  LockoutRecord lockout = const LockoutRecord();

  @override
  Future<PinRecord?> readPinRecord() async => record;

  @override
  Future<void> writePinRecord(PinRecord record) async => this.record = record;

  @override
  Future<LockoutRecord> readLockout() async => lockout;

  @override
  Future<void> writeLockout({
    required int failedAttempts,
    DateTime? lockedUntil,
  }) async {
    lockout = LockoutRecord(
      failedAttempts: failedAttempts,
      lockedUntil: lockedUntil,
    );
  }
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 30));

String _hex(List<int> bytes) =>
    bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PinHasher (PBKDF2-HMAC-SHA256 test vectors)', () {
    final Uint8List salt = Uint8List.fromList(utf8.encode('salt'));

    test('1 iteration', () async {
      final Uint8List out = await PinHasher.derive('password', salt, 1);
      expect(
        _hex(out),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
    });

    test('2 iterations', () async {
      final Uint8List out = await PinHasher.derive('password', salt, 2);
      expect(
        _hex(out),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
      );
    });

    test('4096 iterations', () async {
      final Uint8List out = await PinHasher.derive('password', salt, 4096);
      expect(
        _hex(out),
        'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
      );
    });
  });

  group('AuthPolicy', () {
    test('rejects trivial PINs', () {
      expect(AuthPolicy.weakPinReason('111111'), isNotNull);
      expect(AuthPolicy.weakPinReason('123456'), isNotNull);
      expect(AuthPolicy.weakPinReason('654321'), isNotNull);
      expect(AuthPolicy.weakPinReason('482915'), isNull);
    });

    test('lockout grows with failed attempts', () {
      expect(AuthPolicy.lockoutFor(4), Duration.zero);
      expect(AuthPolicy.lockoutFor(5), const Duration(seconds: 30));
      expect(AuthPolicy.lockoutFor(9), const Duration(hours: 1));
    });
  });

  group('AuthController', () {
    late _FakeAuthStorage storage;
    late ProviderContainer container;

    setUp(() {
      storage = _FakeAuthStorage();
      container = ProviderContainer(
        overrides: <Override>[authStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);
    });

    test('first run needs setup, then setup unlocks', () async {
      container.read(authControllerProvider);
      await _settle();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.needsSetup,
      );

      await container.read(authControllerProvider.notifier).setupPin('482915');
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unlocked,
      );
      expect(storage.record, isNotNull);
    });

    test('lock, wrong pin, correct pin', () async {
      container.read(authControllerProvider);
      await _settle();
      final AuthController auth = container.read(
        authControllerProvider.notifier,
      );
      await auth.setupPin('482915');

      auth.lock();
      expect(container.read(authControllerProvider).status, AuthStatus.locked);

      expect(await auth.verify('000111'), PinVerifyResult.wrong);
      expect(container.read(authControllerProvider).status, AuthStatus.locked);

      expect(await auth.verify('482915'), PinVerifyResult.success);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unlocked,
      );
    });

    test('too many wrong attempts lock out even the correct pin', () async {
      container.read(authControllerProvider);
      await _settle();
      final AuthController auth = container.read(
        authControllerProvider.notifier,
      );
      await auth.setupPin('482915');
      auth.lock();

      for (int i = 0; i < AuthPolicy.freeAttempts - 1; i++) {
        expect(await auth.verify('000111'), PinVerifyResult.wrong);
      }
      expect(await auth.verify('000111'), PinVerifyResult.lockedOut);
      expect(await auth.verify('482915'), PinVerifyResult.lockedOut);
      expect(
        container.read(authControllerProvider).lockRemaining,
        greaterThan(Duration.zero),
      );
    });
  });
}
