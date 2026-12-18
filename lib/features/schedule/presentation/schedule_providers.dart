import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../attendance/domain/rules/day_key.dart';
import '../../profiles/domain/profile_entity.dart';
import '../../profiles/presentation/profiles_providers.dart';
import '../data/drift_class_day_repository.dart';
import '../domain/class_day_models.dart';
import '../domain/class_day_repository.dart';

/// Clock used by the schedule UI. Overridden in tests.
final Provider<DateTime Function()> clockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

/// Today's day key. Emits again right after local midnight, so the
/// dashboard rolls over without a restart.
final StreamProvider<DayKey> todayProvider = StreamProvider<DayKey>((ref) {
  final DateTime Function() clock = ref.watch(clockProvider);
  final StreamController<DayKey> c = StreamController<DayKey>();
  Timer? timer;
  void emit() {
    final DateTime now = clock();
    c.add(DayKey.fromDateTime(now));
    final DateTime next = DateTime(now.year, now.month, now.day + 1);
    timer = Timer(next.difference(now) + const Duration(seconds: 1), emit);
  }

  emit();
  ref.onDispose(() {
    timer?.cancel();
    c.close();
  });
  return c.stream;
});

/// Id of the active profile, or `null`.
final Provider<int?> activeProfileIdProvider = Provider<int?>((ref) {
  return ref
      .watch(activeProfileProvider)
      .maybeWhen(data: (ProfileEntity? p) => p?.id, orElse: () => null);
});

final profileScheduleProvider = StreamProvider.family<ProfileSchedule, int>((
  ref,
  int profileId,
) {
  return ref.watch(classDayRepositoryProvider).watchSchedule(profileId);
});

/// A Jalali month of one profile.
typedef MonthKey = ({int profileId, int year, int month});

final monthInputsProvider = StreamProvider.family<PeriodInputs, MonthKey>((
  ref,
  MonthKey k,
) {
  return ref
      .watch(classDayRepositoryProvider)
      .watchPeriodInputs(k.profileId, DayRange.jalaliMonth(k.year, k.month));
});

/// The [DayView] of one day for one profile, kept live.
typedef DayViewKey = ({int profileId, DayKey day});

final dayViewProvider = Provider.family<AsyncValue<DayView>, DayViewKey>((
  ref,
  DayViewKey k,
) {
  final AsyncValue<DayKey> today = ref.watch(todayProvider);
  final j = k.day.toJalali();
  final AsyncValue<PeriodInputs> inputs = ref.watch(
    monthInputsProvider((profileId: k.profileId, year: j.year, month: j.month)),
  );
  return switch ((inputs, today)) {
    (
      AsyncData<PeriodInputs>(:final value),
      AsyncData<DayKey>(value: final DayKey t),
    ) =>
      AsyncData<DayView>(buildDayView(value, k.day, t)),
    (AsyncError<PeriodInputs>(:final error, :final stackTrace), _) =>
      AsyncError<DayView>(error, stackTrace),
    _ => const AsyncLoading<DayView>(),
  };
});

final auditLogProvider = StreamProvider.family<List<AuditEntry>, int?>((
  ref,
  int? profileId,
) {
  return ref
      .watch(classDayRepositoryProvider)
      .watchAuditLog(profileId: profileId);
});
