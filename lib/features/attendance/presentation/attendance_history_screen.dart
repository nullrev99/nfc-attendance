import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_widgets.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../profiles/domain/profile_entity.dart';
import '../../profiles/presentation/active_profile_selector.dart';
import '../../profiles/presentation/profiles_providers.dart';
import '../data/drift_attendance_repository.dart';
import '../domain/attendance_entity.dart';

/// Selected calendar day on [AttendanceHistoryScreen].
final selectedAttendanceDateProvider = StateProvider.autoDispose<DateTime>(
  (ref) => DateTime.now(),
);

/// Reactive stream of check-in records for [selectedAttendanceDateProvider].
final dailyAttendanceProvider =
    StreamProvider.autoDispose<List<DailyAttendanceEntry>>((ref) {
      final DateTime date = ref.watch(selectedAttendanceDateProvider);
      final AsyncValue<ProfileEntity?> activeProfile = ref.watch(
        activeProfileProvider,
      );
      return activeProfile.when(
        data: (ProfileEntity? profile) {
          if (profile == null) {
            return Stream<List<DailyAttendanceEntry>>.value(
              const <DailyAttendanceEntry>[],
            );
          }
          return ref
              .watch(attendanceRepositoryProvider)
              .watchDailyAttendance(date, profileId: profile.id);
        },
        loading: () => Stream<List<DailyAttendanceEntry>>.value(
          const <DailyAttendanceEntry>[],
        ),
        error: (Object error, StackTrace stackTrace) =>
            Stream<List<DailyAttendanceEntry>>.error(error, stackTrace),
      );
    });

/// Daily attendance log screen with Jalali date navigation.
class AttendanceHistoryScreen extends ConsumerWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime selectedDate = ref.watch(selectedAttendanceDateProvider);
    final AsyncValue<List<DailyAttendanceEntry>> entriesAsync = ref.watch(
      dailyAttendanceProvider,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('سوابق حضور روزانه'),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              ref.read(selectedAttendanceDateProvider.notifier).state =
                  DateTime.now();
            },
            child: const Text('امروز'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: ActiveProfileSelector(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      tooltip: 'روز قبل',
                      icon: const Icon(Icons.chevron_left_rounded),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.surfaceElevated,
                      ),
                      onPressed: () {
                        ref
                            .read(selectedAttendanceDateProvider.notifier)
                            .state = selectedDate.subtract(
                          const Duration(days: 1),
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    const AppIconBadge(
                      icon: Icons.event_available_rounded,
                      size: 34,
                      iconSize: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        PersianFormat.fullJalaliDate(selectedDate),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'روز بعد',
                      icon: const Icon(Icons.chevron_right_rounded),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.surfaceElevated,
                      ),
                      onPressed: () {
                        ref
                            .read(selectedAttendanceDateProvider.notifier)
                            .state = selectedDate.add(
                          const Duration(days: 1),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: entriesAsync.when(
              data: (List<DailyAttendanceEntry> entries) {
                if (entries.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.event_busy_outlined,
                    title: 'حضوری برای این روز ثبت نشده است',
                    subtitle:
                        'تاریخ دیگری را انتخاب کنید یا از اسکنر NFC استفاده نمایید.',
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                      child: Text(
                        'تعداد حاضرین: ${PersianFormat.digits(entries.length)} نفر',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (BuildContext context, int index) {
                          final DailyAttendanceEntry entry = entries[index];
                          return Card(
                            child: ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: AppColors.primaryContainer,
                                foregroundColor: AppColors.primary,
                                child: Icon(Icons.check_rounded, size: 20),
                              ),
                              title: Text(
                                entry.user.fullName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${entry.user.ageGroup} • ${entry.user.sport}',
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              trailing: Text(
                                PersianFormat.timeHm(entry.record.checkInTime),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (Object err, _) => EmptyStateView(
                icon: Icons.error_outline,
                iconColor: AppColors.error,
                title: 'خطا در بارگذاری سوابق',
                subtitle: err.toString(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
