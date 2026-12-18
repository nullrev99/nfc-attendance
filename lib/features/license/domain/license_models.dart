abstract final class LicenseFormat {
  static const String applicationId = 'nfc_attendance_enterprise_v1';
  static const int version = 1;
  static const String enrollmentPrefix = 'NFCE1';
  static const String licensePrefix = 'NFCL1';
  static const int maxCodeLength = 24000;
}

final class DeviceIdentity {
  const DeviceIdentity({
    required this.publicKey,
    required this.fingerprint,
    required this.installationId,
    required this.hardwareBacked,
  });

  final String publicKey;
  final String fingerprint;
  final String installationId;
  final bool hardwareBacked;

  String get shortFingerprint {
    if (fingerprint.length <= 12) return fingerprint;
    final String compact = fingerprint.replaceAll('-', '');
    return '${compact.substring(0, 4)}-${compact.substring(4, 8)}-'
        '${compact.substring(8, 12)}';
  }
}

final class EnrollmentRequest {
  const EnrollmentRequest({
    required this.publicKey,
    required this.fingerprint,
    required this.installationId,
    required this.createdAt,
    required this.nonce,
  });

  final String publicKey;
  final String fingerprint;
  final String installationId;
  final DateTime createdAt;
  final String nonce;

  Map<String, Object?> toPayload() => <String, Object?>{
    'format': 'NFCA_ENROLLMENT',
    'version': LicenseFormat.version,
    'appId': LicenseFormat.applicationId,
    'publicKey': publicKey,
    'fingerprint': fingerprint,
    'installationId': installationId,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'nonce': nonce,
  };

  factory EnrollmentRequest.fromPayload(Map<String, Object?> payload) {
    final String? publicKey = _string(payload, 'publicKey');
    final String? fingerprint = _string(payload, 'fingerprint');
    final String? installationId = _string(payload, 'installationId');
    final DateTime? createdAt = _date(payload, 'createdAt');
    final String? nonce = _string(payload, 'nonce');
    if (publicKey == null ||
        fingerprint == null ||
        installationId == null ||
        createdAt == null ||
        nonce == null) {
      throw const FormatException('درخواست ثبت‌دستگاه ناقص است.');
    }
    return EnrollmentRequest(
      publicKey: publicKey,
      fingerprint: fingerprint,
      installationId: installationId,
      createdAt: createdAt,
      nonce: nonce,
    );
  }
}

final class LicenseClaims {
  const LicenseClaims({
    required this.licenseId,
    required this.customerName,
    required this.publicKey,
    required this.fingerprint,
    required this.installationId,
    required this.issuedAt,
    required this.expiresAt,
  });

  final String licenseId;
  final String customerName;
  final String publicKey;
  final String fingerprint;
  final String installationId;
  final DateTime issuedAt;
  final DateTime? expiresAt;

  Map<String, Object?> toPayload() => <String, Object?>{
    'format': 'NFCA_LICENSE',
    'version': LicenseFormat.version,
    'appId': LicenseFormat.applicationId,
    'licenseId': licenseId,
    'customerName': customerName,
    'publicKey': publicKey,
    'fingerprint': fingerprint,
    'installationId': installationId,
    'issuedAt': issuedAt.toUtc().toIso8601String(),
    'expiresAt': expiresAt?.toUtc().toIso8601String(),
  };

  factory LicenseClaims.fromPayload(Map<String, Object?> payload) {
    final String? licenseId = _string(payload, 'licenseId');
    final String? customerName = _string(payload, 'customerName');
    final String? publicKey = _string(payload, 'publicKey');
    final String? fingerprint = _string(payload, 'fingerprint');
    final String? installationId = _string(payload, 'installationId');
    final DateTime? issuedAt = _date(payload, 'issuedAt');
    final DateTime? expiresAt = payload['expiresAt'] == null
        ? null
        : _date(payload, 'expiresAt');
    if (licenseId == null ||
        customerName == null ||
        publicKey == null ||
        fingerprint == null ||
        installationId == null ||
        issuedAt == null ||
        (payload['expiresAt'] != null && expiresAt == null)) {
      throw const FormatException('لایسنس ناقص یا خراب است.');
    }
    if (customerName.length > 100) {
      throw const FormatException('نام مشتری در لایسنس معتبر نیست.');
    }
    if (expiresAt != null && !expiresAt.isAfter(issuedAt)) {
      throw const FormatException('تاریخ انقضای لایسنس معتبر نیست.');
    }
    return LicenseClaims(
      licenseId: licenseId,
      customerName: customerName,
      publicKey: publicKey,
      fingerprint: fingerprint,
      installationId: installationId,
      issuedAt: issuedAt,
      expiresAt: expiresAt,
    );
  }
}

final class GeneratedLicense {
  const GeneratedLicense({required this.code, required this.claims});

  final String code;
  final LicenseClaims claims;
}

enum LicenseStatus { checking, notActivated, active, expired, invalid, owner }

final class LicenseState {
  const LicenseState({
    this.status = LicenseStatus.checking,
    this.claims,
    this.device,
    this.message,
  });

  final LicenseStatus status;
  final LicenseClaims? claims;
  final DeviceIdentity? device;
  final String? message;

  bool get hasAccess =>
      status == LicenseStatus.active || status == LicenseStatus.owner;
  bool get isOwner => status == LicenseStatus.owner;

  LicenseState copyWith({
    LicenseStatus? status,
    LicenseClaims? claims,
    DeviceIdentity? device,
    String? message,
    bool clearClaims = false,
    bool clearMessage = false,
  }) {
    return LicenseState(
      status: status ?? this.status,
      claims: clearClaims ? null : (claims ?? this.claims),
      device: device ?? this.device,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

String? _string(Map<String, Object?> payload, String key) {
  final Object? value = payload[key];
  if (value is! String || value.trim().isEmpty) return null;
  return value.trim();
}

DateTime? _date(Map<String, Object?> payload, String key) {
  final Object? value = payload[key];
  if (value is! String) return null;
  return DateTime.tryParse(value)?.toUtc();
}
