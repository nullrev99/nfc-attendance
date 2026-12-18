import '../../../core/constants/app_constants.dart';

/// Runtime-configurable settings for the organization.
final class AppSettingsEntity {
  const AppSettingsEntity({
    required this.monthlyTotalSessions,
    required this.organizationName,
    required this.licenseKey,
    required this.licenseExpiryDate,
    required this.deviceId,
    this.activeProfileId,
  });

  static const int defaultMonthlySessions = 26;

  final int monthlyTotalSessions;
  final String organizationName;
  final String licenseKey;
  final DateTime? licenseExpiryDate;
  final String deviceId;
  final int? activeProfileId;

  static const AppSettingsEntity defaults = AppSettingsEntity(
    monthlyTotalSessions: defaultMonthlySessions,
    organizationName: AppConstants.organizationName,
    licenseKey: '',
    licenseExpiryDate: null,
    deviceId: '',
    activeProfileId: null,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettingsEntity &&
          monthlyTotalSessions == other.monthlyTotalSessions &&
          organizationName == other.organizationName &&
          licenseKey == other.licenseKey &&
          licenseExpiryDate == other.licenseExpiryDate &&
          deviceId == other.deviceId &&
          activeProfileId == other.activeProfileId;

  @override
  int get hashCode => Object.hash(
    monthlyTotalSessions,
    organizationName,
    licenseKey,
    licenseExpiryDate,
    deviceId,
    activeProfileId,
  );
}
