import 'dart:convert';
import 'dart:typed_data';

import '../../../core/errors/failure.dart';
import '../../settings/domain/settings_repository.dart';
import '../license_config.dart';
import '../domain/license_crypto.dart';
import '../domain/license_models.dart';
import '../domain/license_repository.dart';
import 'device_identity_service.dart';
import 'license_storage.dart';

final class OfflineLicenseRepository implements LicenseRepository {
  OfflineLicenseRepository({
    required LicenseStorage storage,
    required DeviceIdentityService deviceIdentity,
    required DeviceKeyStore deviceKeyStore,
    SettingsRepository? settingsRepository,
    String ownerPublicKey = LicenseConfig.ownerPublicKey,
    DateTime Function()? now,
  }) : _storage = storage,
       _deviceIdentity = deviceIdentity,
       _deviceKeyStore = deviceKeyStore,
       _settings = settingsRepository,
       _ownerPublicKey = _decodeBase64Url(ownerPublicKey),
       _now = now ?? DateTime.now;

  final LicenseStorage _storage;
  final DeviceIdentityService _deviceIdentity;
  final DeviceKeyStore _deviceKeyStore;
  final SettingsRepository? _settings;
  final Uint8List _ownerPublicKey;
  final DateTime Function() _now;

  static const Duration _clockTolerance = Duration(minutes: 5);

  @override
  Future<LicenseState> initialize({DateTime? now}) async {
    try {
      final String? ownerKey = await _readStoredOwnerKey();
      if (ownerKey != null) {
        return const LicenseState(status: LicenseStatus.owner);
      }
    } catch (_) {
      return const LicenseState(
        status: LicenseStatus.invalid,
        message: 'خواندن حافظه امن لایسنس انجام نشد.',
      );
    }

    try {
      final DeviceIdentity device = await _deviceIdentity.getIdentity();
      final String? code = await _storage.readLicense();
      if (code == null || code.trim().isEmpty) {
        return LicenseState(status: LicenseStatus.notActivated, device: device);
      }
      return await _evaluateStoredLicense(code, device, now ?? _now());
    } catch (error) {
      return LicenseState(
        status: LicenseStatus.invalid,
        message: error is LicenseFailure
            ? error.message
            : 'امکان آماده‌سازی امنیت دستگاه وجود ندارد.',
      );
    }
  }

  @override
  Future<LicenseState> refresh({DateTime? now}) => initialize(now: now);

  @override
  Future<String> createEnrollmentCode({DateTime? now}) async {
    try {
      final DeviceIdentity device = await _deviceIdentity.getIdentity();
      final EnrollmentRequest request = EnrollmentRequest(
        publicKey: device.publicKey,
        fingerprint: device.fingerprint,
        installationId: device.installationId,
        createdAt: (now ?? _now()).toUtc(),
        nonce: LicenseCrypto.randomId(),
      );
      final Uint8List message = Uint8List.fromList(
        utf8.encode(LicenseCrypto.canonicalJson(request.toPayload())),
      );
      final Uint8List signature = await _deviceKeyStore.sign(message);
      if (!LicenseCrypto.verify(
        _decodeBase64Url(device.publicKey),
        message,
        signature,
      )) {
        throw const LicenseFailure(
          'امضای کلید دستگاه معتبر نیست.',
          kind: LicenseFailureKind.invalidSignature,
        );
      }
      return LicenseCrypto.encodeSignedCodeWithSignature(
        LicenseFormat.enrollmentPrefix,
        request.toPayload(),
        signature,
      );
    } on LicenseFailure {
      rethrow;
    } catch (_) {
      throw const LicenseFailure(
        'ساخت کد ثبت‌دستگاه انجام نشد.',
        kind: LicenseFailureKind.storage,
      );
    }
  }

  @override
  Future<LicenseClaims> activate(String code, {DateTime? now}) async {
    final DateTime current = (now ?? _now()).toUtc();
    final DeviceIdentity device = await _deviceIdentity.getIdentity();
    final LicenseClaims claims = await _decodeAndVerifyLicense(code, current);
    _requireBinding(claims, device);
    await _requireValidTime(claims, current);
    await _storage.writeLicense(code.trim());
    await _storage.writeLastVerifiedAt(current);
    await _syncSettings(claims, device);
    return claims;
  }

  @override
  Future<void> unlockOwner(String privateKey, {DateTime? now}) async {
    final Uint8List key = _parseOwnerPrivateKey(privateKey);
    final Uint8List publicKey = LicenseCrypto.publicKeyForPrivate(key);
    if (!LicenseCrypto.constantTimeEquals(publicKey, _ownerPublicKey)) {
      throw const LicenseFailure(
        'کلید کامل مدیر معتبر نیست.',
        kind: LicenseFailureKind.ownerKey,
      );
    }
    final Uint8List proof = Uint8List.fromList(
      utf8.encode(
        'NFCA_OWNER_PROOF_V1:${(now ?? _now()).toUtc().toIso8601String()}',
      ),
    );
    if (!LicenseCrypto.verify(
      publicKey,
      proof,
      LicenseCrypto.sign(key, proof),
    )) {
      throw const LicenseFailure(
        'آزمون کلید مدیر انجام نشد.',
        kind: LicenseFailureKind.ownerKey,
      );
    }
    await _storage.writeOwnerPrivateKey(privateKey.trim());
  }

  @override
  Future<GeneratedLicense> createLicense({
    required String enrollmentCode,
    required String customerName,
    DateTime? expiresAt,
    DateTime? now,
  }) async {
    final String name = customerName.trim();
    if (name.isEmpty || name.length > 100) {
      throw const LicenseFailure(
        'نام مشتری باید بین ۱ تا ۱۰۰ نویسه باشد.',
        kind: LicenseFailureKind.invalidCode,
      );
    }
    final DateTime current = (now ?? _now()).toUtc();
    final DateTime? expiry = expiresAt?.toUtc();
    if (expiry != null && !expiry.isAfter(current)) {
      throw const LicenseFailure(
        'تاریخ انقضا باید در آینده باشد.',
        kind: LicenseFailureKind.invalidCode,
      );
    }

    final Uint8List ownerKey = await _requireOwnerKey();
    final SignedPayload signed = _decodeEnrollment(enrollmentCode);
    _requireCommonPayload(signed.payload, 'NFCA_ENROLLMENT');
    final EnrollmentRequest request;
    try {
      request = EnrollmentRequest.fromPayload(signed.payload);
    } on FormatException catch (error) {
      throw LicenseFailure(error.message);
    }
    final Uint8List devicePublicKey;
    try {
      devicePublicKey = _decodeBase64Url(request.publicKey);
    } on FormatException {
      throw const LicenseFailure(
        'کلید عمومی دستگاه در درخواست معتبر نیست.',
        kind: LicenseFailureKind.invalidSignature,
      );
    }
    final Uint8List message = Uint8List.fromList(
      utf8.encode(LicenseCrypto.canonicalJson(signed.payload)),
    );
    if (!LicenseCrypto.verify(devicePublicKey, message, signed.signature)) {
      throw const LicenseFailure(
        'امضای درخواست دستگاه معتبر نیست.',
        kind: LicenseFailureKind.invalidSignature,
      );
    }
    if (request.createdAt.isAfter(current.add(_clockTolerance)) ||
        request.createdAt.isBefore(
          current.subtract(const Duration(days: 30)),
        )) {
      throw const LicenseFailure(
        'کد ثبت‌دستگاه منقضی شده است؛ کد تازه‌ای از گوشی مشتری بگیرید.',
        kind: LicenseFailureKind.expired,
      );
    }

    final LicenseClaims claims = LicenseClaims(
      licenseId: LicenseCrypto.randomId(),
      customerName: name,
      publicKey: request.publicKey,
      fingerprint: request.fingerprint,
      installationId: request.installationId,
      issuedAt: current,
      expiresAt: expiry,
    );
    return GeneratedLicense(
      code: LicenseCrypto.encodeSignedCode(
        LicenseFormat.licensePrefix,
        claims.toPayload(),
        ownerKey,
      ),
      claims: claims,
    );
  }

  @override
  Future<void> lockOwner() => _storage.deleteOwnerPrivateKey();

  Future<LicenseState> _evaluateStoredLicense(
    String code,
    DeviceIdentity device,
    DateTime now,
  ) async {
    try {
      final LicenseClaims claims = await _decodeAndVerifyLicense(code, now);
      _requireBinding(claims, device);
      await _requireValidTime(claims, now);
      await _storage.writeLastVerifiedAt(now);
      await _syncSettings(claims, device);
      return LicenseState(
        status: LicenseStatus.active,
        claims: claims,
        device: device,
      );
    } on LicenseFailure catch (error) {
      return LicenseState(
        status: error.kind == LicenseFailureKind.expired
            ? LicenseStatus.expired
            : LicenseStatus.invalid,
        device: device,
        message: error.message,
      );
    }
  }

  Future<LicenseClaims> _decodeAndVerifyLicense(
    String code,
    DateTime now,
  ) async {
    final SignedPayload signed = _decodeCode(code, LicenseFormat.licensePrefix);
    _requireCommonPayload(signed.payload, 'NFCA_LICENSE');
    final Uint8List message = Uint8List.fromList(
      utf8.encode(LicenseCrypto.canonicalJson(signed.payload)),
    );
    if (!LicenseCrypto.verify(_ownerPublicKey, message, signed.signature)) {
      throw const LicenseFailure(
        'امضای لایسنس معتبر نیست یا فایل تغییر کرده است.',
        kind: LicenseFailureKind.invalidSignature,
      );
    }
    try {
      return LicenseClaims.fromPayload(signed.payload);
    } on FormatException catch (error) {
      throw LicenseFailure(error.message);
    }
  }

  SignedPayload _decodeEnrollment(String code) {
    try {
      return LicenseCrypto.decodeSignedCode(
        code,
        LicenseFormat.enrollmentPrefix,
      );
    } on FormatException catch (error) {
      throw LicenseFailure(error.message);
    }
  }

  SignedPayload _decodeCode(String code, String prefix) {
    try {
      return LicenseCrypto.decodeSignedCode(code, prefix);
    } on FormatException catch (error) {
      throw LicenseFailure(error.message);
    }
  }

  void _requireCommonPayload(Map<String, Object?> payload, String format) {
    if (payload['format'] != format ||
        payload['version'] != LicenseFormat.version ||
        payload['appId'] != LicenseFormat.applicationId) {
      throw const LicenseFailure(
        'این کد برای نسخه یا برنامه دیگری ساخته شده است.',
      );
    }
  }

  void _requireBinding(LicenseClaims claims, DeviceIdentity device) {
    if (claims.publicKey != device.publicKey ||
        claims.fingerprint != device.fingerprint ||
        claims.installationId != device.installationId) {
      throw const LicenseFailure(
        'این لایسنس مخصوص گوشی دیگری است و روی این دستگاه قابل استفاده نیست.',
        kind: LicenseFailureKind.wrongDevice,
      );
    }
  }

  Future<void> _requireValidTime(LicenseClaims claims, DateTime now) async {
    if (claims.issuedAt.isAfter(now.add(_clockTolerance))) {
      throw const LicenseFailure(
        'ساعت دستگاه از تاریخ صدور لایسنس جلوتر است.',
        kind: LicenseFailureKind.clockRollback,
      );
    }
    if (claims.expiresAt != null && !now.isBefore(claims.expiresAt!)) {
      throw const LicenseFailure(
        'اعتبار لایسنس به پایان رسیده است.',
        kind: LicenseFailureKind.expired,
      );
    }
    final DateTime? lastVerified = await _storage.readLastVerifiedAt();
    if (lastVerified != null &&
        now.isBefore(lastVerified.subtract(_clockTolerance))) {
      throw const LicenseFailure(
        'بازگشت ساعت دستگاه شناسایی شد؛ ابتدا ساعت را اصلاح کنید.',
        kind: LicenseFailureKind.clockRollback,
      );
    }
  }

  Future<String?> _readStoredOwnerKey() async {
    final String? stored = await _storage.readOwnerPrivateKey();
    if (stored == null) return null;
    try {
      final Uint8List privateKey = _parseOwnerPrivateKey(stored);
      final Uint8List publicKey = LicenseCrypto.publicKeyForPrivate(privateKey);
      return LicenseCrypto.constantTimeEquals(publicKey, _ownerPublicKey)
          ? stored
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> _requireOwnerKey() async {
    final String? stored = await _readStoredOwnerKey();
    if (stored == null) {
      throw const LicenseFailure(
        'ابتدا با کلید کامل مدیر وارد شوید.',
        kind: LicenseFailureKind.ownerKey,
      );
    }
    return _parseOwnerPrivateKey(stored);
  }

  Uint8List _parseOwnerPrivateKey(String value) {
    const String prefix = 'NFCA_OWNER_P256_V1.';
    final String clean = value.trim();
    if (!clean.startsWith(prefix) || clean.split('.').length != 2) {
      throw const LicenseFailure(
        'قالب کلید کامل مدیر معتبر نیست.',
        kind: LicenseFailureKind.ownerKey,
      );
    }
    try {
      final Uint8List key = _decodeBase64Url(clean.substring(prefix.length));
      LicenseCrypto.publicKeyForPrivate(key);
      return key;
    } catch (_) {
      throw const LicenseFailure(
        'کلید کامل مدیر معتبر نیست.',
        kind: LicenseFailureKind.ownerKey,
      );
    }
  }

  Future<void> _syncSettings(
    LicenseClaims claims,
    DeviceIdentity device,
  ) async {
    await _settings?.updateLicenseMetadata(
      licenseKey: claims.licenseId,
      expiryDate: claims.expiresAt,
      deviceId: device.fingerprint,
    );
  }
}

Uint8List _decodeBase64Url(String value) {
  final String normalized = value.replaceAll('-', '+').replaceAll('_', '/');
  final int padding = (4 - normalized.length % 4) % 4;
  return base64.decode(normalized + ('=' * padding));
}
