import 'license_models.dart';

abstract interface class LicenseRepository {
  Future<LicenseState> initialize({DateTime? now});

  Future<LicenseState> refresh({DateTime? now});

  Future<String> createEnrollmentCode({DateTime? now});

  Future<LicenseClaims> activate(String code, {DateTime? now});

  Future<void> unlockOwner(String privateKey, {DateTime? now});

  Future<GeneratedLicense> createLicense({
    required String enrollmentCode,
    required String customerName,
    DateTime? expiresAt,
    DateTime? now,
  });

  Future<void> lockOwner();
}
