import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/result.dart';
import '../../attendance/presentation/attendance_history_screen.dart';
import '../../attendance/presentation/dashboard_providers.dart';
import '../../license/presentation/license_providers.dart';
import '../../profiles/presentation/profiles_providers.dart';
import '../../reports/presentation/reports_providers.dart';
import '../../users/presentation/users_providers.dart';
import '../data/json_backup_service.dart';
import '../domain/backup_entity.dart';

/// Lists available local database backups.
final backupsListProvider = FutureProvider.autoDispose<List<BackupFileInfo>>((
  ref,
) async {
  final Result<List<BackupFileInfo>> res = await ref
      .watch(backupServiceProvider)
      .listBackups();
  return res.fold(
    onSuccess: (List<BackupFileInfo> list) => list,
    onFailure: (failure) => throw failure,
  );
});

/// Async controller for creating, sharing, and restoring backups.
final backupActionsProvider =
    AsyncNotifierProvider<BackupActionsNotifier, void>(
      BackupActionsNotifier.new,
    );

class BackupActionsNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<Result<BackupFileInfo>> createBackup() async {
    late Result<BackupFileInfo> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref.read(backupServiceProvider).createBackup();
      if (result.isSuccess) {
        ref.invalidate(backupsListProvider);
      }
    });
    return result;
  }

  Future<Result<void>> restoreBackup(String path) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref.read(backupServiceProvider).restoreBackup(path);
      if (result.isSuccess) {
        ref.invalidate(backupsListProvider);
        ref.invalidate(licenseControllerProvider);
        ref.invalidate(profilesProvider);
        ref.invalidate(activeProfileProvider);
        ref.invalidate(usersListProvider);
        ref.invalidate(userDetailProvider);
        ref.invalidate(userAttendanceHistoryProvider);
        ref.invalidate(dailyAttendanceProvider);
        ref.invalidate(dashboardStatsProvider);
        ref.invalidate(appSettingsStreamProvider);
        ref.invalidate(monthlyReportProvider);
      }
    });
    return result;
  }

  Future<Result<bool>> verifyBackup(String path) async {
    late Result<bool> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref.read(backupServiceProvider).verifyBackup(path);
    });
    return result;
  }

  Future<Result<void>> shareBackup(String path) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref.read(backupServiceProvider).shareBackup(path);
    });
    return result;
  }
}
