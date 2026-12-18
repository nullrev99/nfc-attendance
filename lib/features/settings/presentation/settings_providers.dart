import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/result.dart';
import '../data/drift_settings_repository.dart';
import '../domain/settings_repository.dart';

/// Async controller for saving runtime organization settings.
final settingsActionsProvider = AsyncNotifierProvider<SettingsNotifier, void>(
  SettingsNotifier.new,
);

class SettingsNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Sessions per month are no longer a global setting: each profile's
  /// class schedule decides them (see «برنامه کلاس»). The stored legacy value
  /// only prefills a profile's first schedule.
  Future<Result<void>> saveAll({required String organizationName}) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      final SettingsRepository repo = ref.read(settingsRepositoryProvider);
      result = await repo.updateOrganizationName(organizationName);
    });
    return result;
  }
}
