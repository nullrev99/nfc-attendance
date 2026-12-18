import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/features/license/data/device_identity_service.dart';
import 'package:nfc_attendance/features/license/data/license_storage.dart';
import 'package:nfc_attendance/features/license/data/offline_license_repository.dart';
import 'package:nfc_attendance/features/license/domain/license_crypto.dart';
import 'package:nfc_attendance/features/license/domain/license_models.dart';

class _MemoryLicenseStorage implements LicenseStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> readLicense() async => values['license'];

  @override
  Future<void> writeLicense(String code) async => values['license'] = code;

  @override
  Future<void> deleteLicense() async => values.remove('license');

  @override
  Future<String?> readOwnerPrivateKey() async => values['owner'];

  @override
  Future<void> writeOwnerPrivateKey(String key) async => values['owner'] = key;

  @override
  Future<void> deleteOwnerPrivateKey() async => values.remove('owner');

  @override
  Future<String?> readInstallationId() async => values['installation'];

  @override
  Future<void> writeInstallationId(String id) async =>
      values['installation'] = id;

  @override
  Future<String?> readSoftwareDevicePrivateKey() async => values['device'];

  @override
  Future<void> writeSoftwareDevicePrivateKey(String key) async =>
      values['device'] = key;

  @override
  Future<DateTime?> readLastVerifiedAt() async =>
      DateTime.tryParse(values['verified'] ?? '');

  @override
  Future<void> writeLastVerifiedAt(DateTime value) async =>
      values['verified'] = value.toUtc().toIso8601String();
}

class _FakeDeviceKeyStore implements DeviceKeyStore {
  _FakeDeviceKeyStore(this.fingerprint);

  final String fingerprint;
  late final P256KeyPair _pair = LicenseCrypto.generateKeyPair();
  late final String _publicKey = base64Url
      .encode(_pair.publicKey)
      .replaceAll('=', '');

  @override
  Future<Map<String, Object>> readIdentity() async => <String, Object>{
    'publicKey': _publicKey,
    'fingerprint': fingerprint,
    'hardwareBacked': true,
  };

  @override
  Future<Uint8List> sign(Uint8List message) async =>
      LicenseCrypto.sign(_pair.privateKey, message);
}

OfflineLicenseRepository _repository(
  _MemoryLicenseStorage storage,
  _FakeDeviceKeyStore keyStore,
  String ownerPublicKey, {
  DateTime Function()? now,
}) {
  return OfflineLicenseRepository(
    storage: storage,
    deviceIdentity: DeviceIdentityService(keyStore: keyStore, storage: storage),
    deviceKeyStore: keyStore,
    ownerPublicKey: ownerPublicKey,
    now: now,
  );
}

String _ownerKey(P256KeyPair pair) =>
    'NFCA_OWNER_P256_V1.${base64Url.encode(pair.privateKey).replaceAll('=', '')}';

String _tamperLicense(String code) {
  final SignedPayload signed = LicenseCrypto.decodeSignedCode(
    code,
    LicenseFormat.licensePrefix,
  );
  final Map<String, Object?> payload = <String, Object?>{
    ...signed.payload,
    'customerName': 'Tampered',
  };
  final Map<String, Object?> envelope = <String, Object?>{
    ...payload,
    'signature': base64Url.encode(signed.signature).replaceAll('=', ''),
  };
  return '${LicenseFormat.licensePrefix}.${base64Url.encode(utf8.encode(jsonEncode(envelope))).replaceAll('=', '')}';
}

void main() {
  late P256KeyPair ownerPair;
  late String ownerPublicKey;
  late _MemoryLicenseStorage ownerStorage;
  late _FakeDeviceKeyStore ownerDevice;
  late OfflineLicenseRepository ownerRepository;

  setUp(() {
    ownerPair = LicenseCrypto.generateKeyPair();
    ownerPublicKey = base64Url.encode(ownerPair.publicKey).replaceAll('=', '');
    ownerStorage = _MemoryLicenseStorage();
    ownerDevice = _FakeDeviceKeyStore('owner-device');
    ownerRepository = _repository(ownerStorage, ownerDevice, ownerPublicKey);
  });

  test('P-256 signatures verify and reject modified messages', () {
    final Uint8List message = Uint8List.fromList(
      utf8.encode('offline-license'),
    );
    final Uint8List signature = LicenseCrypto.sign(
      ownerPair.privateKey,
      message,
    );
    expect(
      LicenseCrypto.verify(ownerPair.publicKey, message, signature),
      isTrue,
    );
    expect(
      LicenseCrypto.verify(
        ownerPair.publicKey,
        utf8.encode('modified'),
        signature,
      ),
      isFalse,
    );
  });

  test('owner key unlocks only the matching administrator', () async {
    await expectLater(
      ownerRepository.unlockOwner(_ownerKey(LicenseCrypto.generateKeyPair())),
      throwsA(
        isA<LicenseFailure>().having(
          (LicenseFailure failure) => failure.kind,
          'kind',
          LicenseFailureKind.ownerKey,
        ),
      ),
    );
    await ownerRepository.unlockOwner(_ownerKey(ownerPair));
    expect((await ownerRepository.initialize()).status, LicenseStatus.owner);
  });

  test('creates an offline license bound to the enrollment device', () async {
    await ownerRepository.unlockOwner(_ownerKey(ownerPair));
    final _MemoryLicenseStorage customerStorage = _MemoryLicenseStorage();
    final _FakeDeviceKeyStore customerDevice = _FakeDeviceKeyStore(
      'customer-device',
    );
    final OfflineLicenseRepository customerRepository = _repository(
      customerStorage,
      customerDevice,
      ownerPublicKey,
    );

    final String enrollment = await customerRepository.createEnrollmentCode(
      now: DateTime.utc(2026, 1, 1),
    );
    final GeneratedLicense generated = await ownerRepository.createLicense(
      enrollmentCode: enrollment,
      customerName: 'باشگاه آزمایشی',
      expiresAt: DateTime.utc(2027, 1, 1),
      now: DateTime.utc(2026, 1, 1),
    );
    final LicenseClaims activated = await customerRepository.activate(
      generated.code,
      now: DateTime.utc(2026, 1, 2),
    );

    expect(activated.customerName, 'باشگاه آزمایشی');
    expect(
      (await customerRepository.initialize(
        now: DateTime.utc(2026, 1, 2),
      )).status,
      LicenseStatus.active,
    );
  });

  test('rejects a license on a different device', () async {
    await ownerRepository.unlockOwner(_ownerKey(ownerPair));
    final _MemoryLicenseStorage storageA = _MemoryLicenseStorage();
    final _FakeDeviceKeyStore deviceA = _FakeDeviceKeyStore('device-a');
    final OfflineLicenseRepository repositoryA = _repository(
      storageA,
      deviceA,
      ownerPublicKey,
    );
    final String enrollment = await repositoryA.createEnrollmentCode(
      now: DateTime.utc(2026, 1, 1),
    );
    final GeneratedLicense generated = await ownerRepository.createLicense(
      enrollmentCode: enrollment,
      customerName: 'مشتری',
      now: DateTime.utc(2026, 1, 1),
    );

    final _MemoryLicenseStorage storageB = _MemoryLicenseStorage();
    final _FakeDeviceKeyStore deviceB = _FakeDeviceKeyStore('device-b');
    final OfflineLicenseRepository repositoryB = _repository(
      storageB,
      deviceB,
      ownerPublicKey,
    );
    await expectLater(
      repositoryB.activate(generated.code, now: DateTime.utc(2026, 1, 2)),
      throwsA(
        isA<LicenseFailure>().having(
          (LicenseFailure failure) => failure.kind,
          'kind',
          LicenseFailureKind.wrongDevice,
        ),
      ),
    );
  });

  test('rejects tampered licenses', () async {
    await ownerRepository.unlockOwner(_ownerKey(ownerPair));
    final _MemoryLicenseStorage storage = _MemoryLicenseStorage();
    final _FakeDeviceKeyStore device = _FakeDeviceKeyStore('customer');
    final OfflineLicenseRepository repository = _repository(
      storage,
      device,
      ownerPublicKey,
    );
    final String enrollment = await repository.createEnrollmentCode(
      now: DateTime.utc(2026, 1, 1),
    );
    final GeneratedLicense generated = await ownerRepository.createLicense(
      enrollmentCode: enrollment,
      customerName: 'مشتری',
      now: DateTime.utc(2026, 1, 1),
    );

    await expectLater(
      repository.activate(
        _tamperLicense(generated.code),
        now: DateTime.utc(2026, 1, 2),
      ),
      throwsA(
        isA<LicenseFailure>().having(
          (LicenseFailure failure) => failure.kind,
          'kind',
          LicenseFailureKind.invalidSignature,
        ),
      ),
    );
  });

  test('expires licenses and detects clock rollback', () async {
    await ownerRepository.unlockOwner(_ownerKey(ownerPair));
    final _MemoryLicenseStorage storage = _MemoryLicenseStorage();
    final _FakeDeviceKeyStore device = _FakeDeviceKeyStore('customer');
    final OfflineLicenseRepository repository = _repository(
      storage,
      device,
      ownerPublicKey,
    );
    final String enrollment = await repository.createEnrollmentCode(
      now: DateTime.utc(2026, 1, 1),
    );
    final GeneratedLicense generated = await ownerRepository.createLicense(
      enrollmentCode: enrollment,
      customerName: 'مشتری',
      expiresAt: DateTime.utc(2026, 2, 1),
      now: DateTime.utc(2026, 1, 1),
    );
    await repository.activate(generated.code, now: DateTime.utc(2026, 1, 15));
    expect(
      (await repository.refresh(now: DateTime.utc(2026, 1, 10))).status,
      LicenseStatus.invalid,
    );
    expect(
      (await repository.refresh(now: DateTime.utc(2026, 2, 2))).status,
      LicenseStatus.expired,
    );
  });
}
