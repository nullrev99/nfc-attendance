import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class LicenseStorage {
  Future<String?> readLicense();

  Future<void> writeLicense(String code);

  Future<void> deleteLicense();

  Future<String?> readOwnerPrivateKey();

  Future<void> writeOwnerPrivateKey(String key);

  Future<void> deleteOwnerPrivateKey();

  Future<String?> readInstallationId();

  Future<void> writeInstallationId(String id);

  Future<String?> readSoftwareDevicePrivateKey();

  Future<void> writeSoftwareDevicePrivateKey(String key);

  Future<DateTime?> readLastVerifiedAt();

  Future<void> writeLastVerifiedAt(DateTime value);
}

final class SecureLicenseStorage implements LicenseStorage {
  SecureLicenseStorage([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
              synchronizable: false,
            ),
          );

  final FlutterSecureStorage _storage;

  static const String _license = 'license_signed_payload_v1';
  static const String _ownerPrivateKey = 'license_owner_private_key_v1';
  static const String _installationId = 'license_installation_id_v1';
  static const String _softwareDevicePrivateKey =
      'license_software_device_private_key_v1';
  static const String _lastVerifiedAt = 'license_last_verified_at_v1';

  @override
  Future<String?> readLicense() => _storage.read(key: _license);

  @override
  Future<void> writeLicense(String code) =>
      _storage.write(key: _license, value: code);

  @override
  Future<void> deleteLicense() => _storage.delete(key: _license);

  @override
  Future<String?> readOwnerPrivateKey() => _storage.read(key: _ownerPrivateKey);

  @override
  Future<void> writeOwnerPrivateKey(String key) =>
      _storage.write(key: _ownerPrivateKey, value: key);

  @override
  Future<void> deleteOwnerPrivateKey() =>
      _storage.delete(key: _ownerPrivateKey);

  @override
  Future<String?> readInstallationId() => _storage.read(key: _installationId);

  @override
  Future<void> writeInstallationId(String id) =>
      _storage.write(key: _installationId, value: id);

  @override
  Future<String?> readSoftwareDevicePrivateKey() =>
      _storage.read(key: _softwareDevicePrivateKey);

  @override
  Future<void> writeSoftwareDevicePrivateKey(String key) =>
      _storage.write(key: _softwareDevicePrivateKey, value: key);

  @override
  Future<DateTime?> readLastVerifiedAt() async {
    final String? raw = await _storage.read(key: _lastVerifiedAt);
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  @override
  Future<void> writeLastVerifiedAt(DateTime value) => _storage.write(
    key: _lastVerifiedAt,
    value: value.toUtc().toIso8601String(),
  );
}
