import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../attendance/presentation/dashboard_providers.dart';
import '../../profiles/domain/profile_entity.dart';
import '../../profiles/presentation/profiles_providers.dart';
import '../../schedule/domain/class_day_models.dart';
import '../../schedule/presentation/schedule_providers.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../settings/domain/app_settings_entity.dart';
import '../data/excel_export_service_impl.dart';
import '../domain/excel_export_service.dart';
import '../domain/monthly_report_item.dart';

/// Currently selected Jalali month/year on the reports screen.
final selectedJalaliMonthProvider = StateProvider<JalaliMonth>(
  (ref) => JalaliMonth.current(),
);

/// Optional age-group filter on the monthly report (`null` = all groups).
final reportAgeGroupFilterProvider = StateProvider<String?>((ref) => null);

/// The selected month of the active profile, computed by the attendance
/// rules from one consistent read, and filtered by age group.
///
/// Recomputes when any input row changes and when the day rolls over.
final Provider<AsyncValue<MonthlyReport?>> monthlyReportProvider =
    Provider<AsyncValue<MonthlyReport?>>((ref) {
      final JalaliMonth month = ref.watch(selectedJalaliMonthProvider);
      final String? ageGroup = ref.watch(reportAgeGroupFilterProvider);
      final AsyncValue<ProfileEntity?> profile = ref.watch(
        activeProfileProvider,
      );
      return switch (profile) {
        AsyncError<ProfileEntity?>(
          :final Object error,
          :final StackTrace stackTrace,
        ) =>
          AsyncError<MonthlyReport?>(error, stackTrace),
        AsyncData<ProfileEntity?>(value: null) =>
          const AsyncData<MonthlyReport?>(null),
        AsyncData<ProfileEntity?>(value: final ProfileEntity p) => _report(
          ref,
          p.id,
          month,
          ageGroup,
        ),
        _ => const AsyncLoading<MonthlyReport?>(),
      };
    });

AsyncValue<MonthlyReport?> _report(
  Ref ref,
  int profileId,
  JalaliMonth month,
  String? ageGroup,
) {
  final AsyncValue<PeriodInputs> inputs = ref.watch(
    monthInputsProvider((
      profileId: profileId,
      year: month.year,
      month: month.month,
    )),
  );
  final AsyncValue<DayKey> today = ref.watch(todayProvider);
  return switch ((inputs, today)) {
    (
      AsyncError<PeriodInputs>(
        :final Object error,
        :final StackTrace stackTrace,
      ),
      _,
    ) =>
      AsyncError<MonthlyReport?>(error, stackTrace),
    (
      _,
      AsyncError<DayKey>(:final Object error, :final StackTrace stackTrace),
    ) =>
      AsyncError<MonthlyReport?>(error, stackTrace),
    (
      AsyncData<PeriodInputs>(value: final PeriodInputs i),
      AsyncData<DayKey>(value: final DayKey t),
    ) =>
      AsyncData<MonthlyReport?>(() {
        final MonthlyReport full = MonthlyReport.build(
          month: month,
          inputs: i,
          today: t,
        );
        return ageGroup == null
            ? full
            : full.where((MonthlyReportItem e) => e.user.ageGroup == ageGroup);
      }()),
    _ => const AsyncLoading<MonthlyReport?>(),
  };
}

/// Async controller for exporting and sharing the current report as `.xlsx`.
final reportExportProvider = AsyncNotifierProvider<ReportExportNotifier, void>(
  ReportExportNotifier.new,
);

class ReportExportNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<Result<String>> exportCurrentMonth(
    MonthlyReport report, {
    ExcelExportMode mode = ExcelExportMode.full,
  }) async {
    Result<String> result = const Failed<String>(
      ExportFailure('خطا در ساخت یا اشتراک‌گذاری فایل اکسل.'),
    );
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      final AppSettingsEntity settings =
          ref.read(appSettingsStreamProvider).value ??
          AppSettingsEntity.defaults;

      result = await ref
          .read(excelExportServiceProvider)
          .exportAndShare(
            report: report,
            organizationName: settings.organizationName,
            mode: mode,
          );
    });
    final Object? error = state.error;
    if (error != null) {
      return Failed<String>(
        error is Failure
            ? error
            : ExportFailure(
                'خطا در ساخت یا اشتراک‌گذاری فایل اکسل.',
                cause: error,
                stackTrace: state.stackTrace,
              ),
      );
    }
    return result;
  }
}
