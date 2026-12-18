import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/errors/failure.dart';
import '../domain/license_crypto.dart';
import '../domain/license_models.dart';
import 'license_storage.dart';

abstract interface class DeviceKeyStore {
  Future<Map<String, Object>> readIdentity();

  Future<Uint8List> sign(Uint8List message);
}

final class NativeDeviceKeyStore implements DeviceKeyStore {
  NativeDeviceKeyStore([MethodChannel? channel])
    : _channel =
          channel ?? const MethodChannel('nfc_attendance/license_keystore');

  final MethodChannel _channel;

  @override
  Future<Map<String, Object>> readIdentity() async {
    final Map<Object?, Object?>? result = await _channel
        .invokeMapMethod<Object?, Object?>('getIdentity');
    if (result == null) {
      throw const LicenseFailure(
        'کلید امن دستگاه در دسترس نیست.',
        kind: LicenseFailureKind.unsupported,
      );
    }
    final Object? publicKey = result['publicKey'];
    final Object? fingerprint = result['fingerprint'];
    final Object? hardwareBacked = result['hardwareBacked'];
    if (publicKey is! String ||
        publicKey.isEmpty ||
        fingerprint is! String ||
        fingerprint.isEmpty ||
        hardwareBacked is! bool) {
      throw const LicenseFailure(
        'پاسخ کلید امن دستگاه معتبر نیست.',
        kind: LicenseFailureKind.storage,
      );
    }
    return <String, Object>{
      'publicKey': publicKey,
      'fingerprint': fingerprint,
      'hardwareBacked': hardwareBacked,
    };
  }

  @override
  Future<Uint8List> sign(Uint8List message) async {
    final Uint8List? signature = await _channel.invokeMethod<Uint8List>(
      'sign',
      <String, Object>{'message': message},
    );
    if (signature == null || signature.isEmpty) {
      throw const LicenseFailure(
        'امضای دستگاه انجام نشد.',
        kind: LicenseFailureKind.storage,
      );
    }
    return signature;
  }
}

final class SoftwareDeviceKeyStore implements DeviceKeyStore {
  SoftwareDeviceKeyStore(this._storage);

  final LicenseStorage _storage;
  String? _publicKey;

  @override
  Future<Map<String, Object>> readIdentity() async {
    final String? stored = await _storage.readSoftwareDevicePrivateKey();
    late final P256KeyPair pair;
    if (stored == null) {
      pair = LicenseCrypto.generateKeyPair();
      await _storage.writeSoftwareDevicePrivateKey(
        base64Url.encode(pair.privateKey).replaceAll('=', ''),
      );
    } else {
      pair = P256KeyPair(
        privateKey: _decodeBase64Url(stored),
        publicKey: LicenseCrypto.publicKeyForPrivate(_decodeBase64Url(stored)),
      );
    }
    _publicKey = base64Url.encode(pair.publicKey).replaceAll('=', '');
    return <String, Object>{
      'publicKey': _publicKey!,
      'fingerprint': sha256.convert(utf8.encode(_publicKey!)).toString(),
      'hardwareBacked': false,
    };
  }

  @override
  Future<Uint8List> sign(Uint8List message) async {
    final String? stored = await _storage.readSoftwareDevicePrivateKey();
    if (stored == null) {
      throw const LicenseFailure(
        'کلید دستگاه هنوز ساخته نشده است.',
        kind: LicenseFailureKind.storage,
      );
    }
    return LicenseCrypto.sign(_decodeBase64Url(stored), message);
  }

  Uint8List _decodeBase64Url(String value) {
    final String normalized = value.replaceAll('-', '+').replaceAll('_', '/');
    final int padding = (4 - normalized.length % 4) % 4;
    return base64.decode(normalized + ('=' * padding));
  }
}

final class DeviceIdentityService {
  DeviceIdentityService({
    required DeviceKeyStore keyStore,
    required LicenseStorage storage,
  }) : _keyStore = keyStore,
       _storage = storage;

  final DeviceKeyStore _keyStore;
  final LicenseStorage _storage;
  Future<DeviceIdentity>? _pending;

  Future<DeviceIdentity> getIdentity() {
    return _pending ??= _load().catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      _pending = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  Future<DeviceIdentity> _load() async {
    final Map<String, Object> raw = await _keyStore.readIdentity();
    final String publicKey = raw['publicKey']! as String;
    final String fingerprint = (raw['fingerprint']! as String).trim();
    final bool hardwareBacked = raw['hardwareBacked']! as bool;
    _decodeBase64Url(publicKey);

    String? installationId = await _storage.readInstallationId();
    if (installationId == null || installationId.isEmpty) {
      installationId = LicenseCrypto.randomId();
      await _storage.writeInstallationId(installationId);
    }

    return DeviceIdentity(
      publicKey: publicKey,
      fingerprint: fingerprint,
      installationId: installationId,
      hardwareBacked: hardwareBacked,
    );
  }

  Uint8List _decodeBase64Url(String value) {
    final String normalized = value.replaceAll('-', '+').replaceAll('_', '/');
    final int padding = (4 - normalized.length % 4) % 4;
    return base64.decode(normalized + ('=' * padding));
  }
}

DeviceKeyStore createDefaultDeviceKeyStore(LicenseStorage storage) {
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => NativeDeviceKeyStore(),
    _ => SoftwareDeviceKeyStore(storage),
  };
}
