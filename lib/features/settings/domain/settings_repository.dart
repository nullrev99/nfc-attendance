import '../../../core/errors/result.dart';
import 'app_settings_entity.dart';

/// Contract for reading and updating runtime application settings.
abstract interface class SettingsRepository {
  Stream<AppSettingsEntity> watchSettings();

  Future<Result<AppSettingsEntity>> getSettings();

  Future<Result<void>> updateMonthlyTotalSessions(int totalSessions);

  Future<Result<void>> updateOrganizationName(String name);

  Future<Result<void>> updateLicenseMetadata({
    required String licenseKey,
    required DateTime? expiryDate,
    required String deviceId,
  });
}
