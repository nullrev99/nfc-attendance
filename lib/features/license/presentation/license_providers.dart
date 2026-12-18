import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../settings/data/drift_settings_repository.dart';
import '../data/device_identity_service.dart';
import '../data/license_storage.dart';
import '../data/offline_license_repository.dart';
import '../domain/license_models.dart';
import '../domain/license_repository.dart';

final Provider<LicenseStorage> licenseStorageProvider =
    Provider<LicenseStorage>((ref) => SecureLicenseStorage());

final Provider<DeviceKeyStore> deviceKeyStoreProvider =
    Provider<DeviceKeyStore>((ref) {
      return createDefaultDeviceKeyStore(ref.watch(licenseStorageProvider));
    });

final Provider<DeviceIdentityService> deviceIdentityServiceProvider =
    Provider<DeviceIdentityService>((ref) {
      return DeviceIdentityService(
        keyStore: ref.watch(deviceKeyStoreProvider),
        storage: ref.watch(licenseStorageProvider),
      );
    });

final Provider<LicenseRepository> licenseRepositoryProvider =
    Provider<LicenseRepository>((ref) {
      return OfflineLicenseRepository(
        storage: ref.watch(licenseStorageProvider),
        deviceIdentity: ref.watch(deviceIdentityServiceProvider),
        deviceKeyStore: ref.watch(deviceKeyStoreProvider),
        settingsRepository: ref.watch(settingsRepositoryProvider),
      );
    });

final NotifierProvider<LicenseController, LicenseState>
licenseControllerProvider = NotifierProvider<LicenseController, LicenseState>(
  LicenseController.new,
);

final class LicenseController extends Notifier<LicenseState> {
  late LicenseRepository _repository;

  @override
  LicenseState build() {
    _repository = ref.read(licenseRepositoryProvider);
    final Timer timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(refresh()),
    );
    ref.onDispose(timer.cancel);
    unawaited(refresh());
    return const LicenseState();
  }

  Future<void> refresh() async {
    try {
      state = await _repository.initialize();
    } catch (_) {
      state = const LicenseState(
        status: LicenseStatus.invalid,
        message: 'بررسی امنیتی لایسنس انجام نشد.',
      );
    }
  }

  Future<Result<String>> createEnrollmentCode() {
    return runGuarded(_repository.createEnrollmentCode, onError: _mapError);
  }

  Future<Result<LicenseClaims>> activate(String code) async {
    late final Result<LicenseClaims> result;
    result = await runGuarded(
      () => _repository.activate(code),
      onError: _mapError,
    );
    result.fold(
      onSuccess: (LicenseClaims claims) {
        state = LicenseState(
          status: LicenseStatus.active,
          claims: claims,
          device: state.device,
        );
      },
      onFailure: (Failure failure) {
        state = state.copyWith(
          status: LicenseStatus.invalid,
          message: failure.message,
          clearClaims: true,
        );
      },
    );
    return result;
  }

  Future<Result<void>> unlockOwner(String privateKey) async {
    late final Result<void> result;
    result = await runGuarded(
      () => _repository.unlockOwner(privateKey),
      onError: _mapError,
    );
    result.fold(
      onSuccess: (_) {
        state = const LicenseState(status: LicenseStatus.owner);
      },
      onFailure: (Failure failure) {
        state = state.copyWith(
          status: LicenseStatus.invalid,
          message: failure.message,
        );
      },
    );
    return result;
  }

  Future<Result<GeneratedLicense>> createLicense({
    required String enrollmentCode,
    required String customerName,
    DateTime? expiresAt,
  }) {
    return runGuarded(
      () => _repository.createLicense(
        enrollmentCode: enrollmentCode,
        customerName: customerName,
        expiresAt: expiresAt,
      ),
      onError: _mapError,
    );
  }

  Future<Result<void>> lockOwner() async {
    final Result<void> result = await runGuarded(
      _repository.lockOwner,
      onError: _mapError,
    );
    if (result.isSuccess) {
      await refresh();
    }
    return result;
  }
}

Failure _mapError(Object error, StackTrace stackTrace) {
  if (error is Failure) return error;
  return const LicenseFailure(
    'عملیات امن لایسنس انجام نشد. حافظه امن دستگاه را بررسی کنید.',
    kind: LicenseFailureKind.storage,
  );
}
