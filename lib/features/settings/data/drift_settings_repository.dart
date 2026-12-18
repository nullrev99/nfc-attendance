import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/db_error_mapper.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../domain/app_settings_entity.dart';
import '../domain/settings_repository.dart';

final Provider<SettingsRepository> settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) {
      return DriftSettingsRepository(ref.watch(appDatabaseProvider));
    });

/// Drift-backed implementation of [SettingsRepository].
final class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<AppSettingsEntity> watchSettings() {
    return _db.select(_db.appSettings).watch().map(_mapRows);
  }

  @override
  Future<Result<AppSettingsEntity>> getSettings() {
    return runGuarded(() async {
      final List<AppSetting> rows = await _db.select(_db.appSettings).get();
      return _mapRows(rows);
    }, onError: mapDatabaseError);
  }

  @override
  Future<Result<void>> updateMonthlyTotalSessions(int totalSessions) {
    if (totalSessions < 1 || totalSessions > 31) {
      return Future<Result<void>>.value(
        const Result<void>.failure(
          ValidationFailure(<String, String>{
            'monthlyTotalSessions': 'تعداد جلسات ماه باید بین ۱ تا ۳۱ باشد.',
          }, message: 'تعداد جلسات ماه باید بین ۱ تا ۳۱ باشد.'),
        ),
      );
    }
    return _upsertSetting(
      SettingKeys.monthlyTotalSessions,
      totalSessions.toString(),
    );
  }

  @override
  Future<Result<void>> updateOrganizationName(String name) {
    final String clean = name.trim();
    if (clean.isEmpty) {
      return Future<Result<void>>.value(
        const Result<void>.failure(
          ValidationFailure(<String, String>{
            'organizationName': 'نام سازمان نمی‌تواند خالی باشد.',
          }, message: 'نام سازمان نمی‌تواند خالی باشد.'),
        ),
      );
    }
    return _upsertSetting(SettingKeys.organizationName, clean);
  }

  @override
  Future<Result<void>> updateLicenseMetadata({
    required String licenseKey,
    required DateTime? expiryDate,
    required String deviceId,
  }) {
    return runGuarded(() async {
      await _db.transaction(() async {
        final Map<String, String> values = <String, String>{
          SettingKeys.licenseKey: licenseKey,
          SettingKeys.licenseExpiryDate: expiryDate?.toIso8601String() ?? '',
          SettingKeys.deviceId: deviceId,
        };
        for (final MapEntry<String, String> entry in values.entries) {
          await _db
              .into(_db.appSettings)
              .insertOnConflictUpdate(
                AppSettingsCompanion.insert(
                  key: entry.key,
                  value: entry.value,
                  updatedAt: Value(DateTime.now()),
                ),
              );
        }
      });
    }, onError: mapDatabaseError);
  }

  Future<Result<void>> _upsertSetting(String key, String value) {
    return runGuarded(() async {
      await _db
          .into(_db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: key,
              value: value,
              updatedAt: Value(DateTime.now()),
            ),
          );
    }, onError: mapDatabaseError);
  }

  AppSettingsEntity _mapRows(List<AppSetting> rows) {
    final Map<String, String> map = <String, String>{
      for (final AppSetting row in rows) row.key: row.value,
    };

    final int sessions =
        int.tryParse(map[SettingKeys.monthlyTotalSessions] ?? '') ??
        AppSettingsEntity.defaultMonthlySessions;

    final String orgName = (map[SettingKeys.organizationName] ?? '').trim();
    final String licenseKey = (map[SettingKeys.licenseKey] ?? '').trim();
    final String deviceId = (map[SettingKeys.deviceId] ?? '').trim();
    final int? activeProfileId = int.tryParse(
      map[SettingKeys.activeProfileId] ?? '',
    );
    final DateTime? licenseExpiryDate = DateTime.tryParse(
      map[SettingKeys.licenseExpiryDate] ?? '',
    );

    return AppSettingsEntity(
      monthlyTotalSessions: sessions.clamp(1, 31),
      organizationName: orgName.isEmpty
          ? AppConstants.organizationName
          : orgName,
      licenseKey: licenseKey,
      licenseExpiryDate: licenseExpiryDate,
      deviceId: deviceId,
      activeProfileId: activeProfileId,
    );
  }
}
