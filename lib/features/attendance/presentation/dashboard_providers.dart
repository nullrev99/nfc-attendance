import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/data/drift_settings_repository.dart';
import '../../settings/domain/app_settings_entity.dart';
import '../../profiles/domain/profile_entity.dart';
import '../../profiles/presentation/profiles_providers.dart';
import '../../schedule/presentation/schedule_providers.dart';
import '../data/drift_attendance_repository.dart';
import '../domain/attendance_entity.dart';

/// Live stream of today's attendance count and total active users.
final StreamProvider<DashboardStats> dashboardStatsProvider =
    StreamProvider<DashboardStats>((ref) {
      final AsyncValue<ProfileEntity?> activeProfile = ref.watch(
        activeProfileProvider,
      );
      return activeProfile.when(
        data: (ProfileEntity? profile) {
          if (profile == null) {
            return Stream<DashboardStats>.value(DashboardStats.empty);
          }
          // Rebuilt at midnight: todayProvider emits the new day.
          final String? todayKey = ref.watch(todayProvider).value?.key;
          if (todayKey == null) {
            return Stream<DashboardStats>.value(DashboardStats.empty);
          }
          return ref
              .watch(attendanceRepositoryProvider)
              .watchDashboardStats(profile.id, todayKey: todayKey);
        },
        loading: () => Stream<DashboardStats>.value(DashboardStats.empty),
        error: (Object error, StackTrace stackTrace) =>
            Stream<DashboardStats>.error(error, stackTrace),
      );
    });

/// Live stream of runtime application settings.
final StreamProvider<AppSettingsEntity> appSettingsStreamProvider =
    StreamProvider<AppSettingsEntity>((ref) {
      return ref.watch(settingsRepositoryProvider).watchSettings();
    });
