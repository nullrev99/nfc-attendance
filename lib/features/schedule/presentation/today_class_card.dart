import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_widgets.dart';
import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../domain/class_day_models.dart';
import 'day_actions.dart';
import 'day_labels.dart';
import 'schedule_providers.dart';

/// Routes owned by the schedule feature.
abstract final class ScheduleRoutes {
  static const String schedule = '/schedule';
  static const String days = '/days';
  static const String auditLog = '/audit-log';
}

/// Dashboard card: today's classification, counts, and the one-tap
/// «امروز باشگاه تعطیل بود». Rolls over at midnight via [todayProvider].
class TodayClassCard extends ConsumerWidget {
  const TodayClassCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int? profileId = ref.watch(activeProfileIdProvider);
    final DayKey? today = ref.watch(todayProvider).value;
    if (profileId == null || today == null) return const SizedBox.shrink();
    final AsyncValue<DayView> async = ref.watch(
      dayViewProvider((profileId: profileId, day: today)),
    );
    final ProfileSchedule? schedule = ref
        .watch(profileScheduleProvider(profileId))
        .value;
    final DayView? v = async.value;
    if (v == null || schedule == null) {
      return const Card(
        child: SizedBox(
          height: 96,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        ),
      );
    }
    final ({String label, IconData icon, Color color}) s = classificationStyle(
      v.classification,
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(height: 3.5, color: s.color.withValues(alpha: 0.75)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    AppIconBadge(
                      icon: s.icon,
                      color: s.color,
                      size: 38,
                      iconSize: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'امروز: ${s.label}',
                        style: TextStyle(
                          color: s.color,
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push(ScheduleRoutes.days),
                      child: const Text('روزهای کلاس'),
                    ),
                  ],
                ),
                if (v.classification.isSession)
                  Text(
                    PersianFormat.digits(
                      'حاضر ${v.presentCount} • هنوز کارت نزده ${v.notYetCount}',
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  )
                else if (v.presentCount > 0)
                  Text(
                    PersianFormat.digits(
                      '${v.presentCount} حضور ثبت شده (خارج از جلسه)',
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                if (!schedule.hasSchedule) ...<Widget>[
                  const SizedBox(height: 8),
                  const Text(
                    'برنامه کلاس تنظیم نشده است؛ تا تنظیم نشود غیبتی محاسبه نمی‌شود.',
                    style: TextStyle(color: AppColors.error),
                  ),
                  const SizedBox(height: 6),
                  FilledButton.icon(
                    onPressed: () => context.push(ScheduleRoutes.schedule),
                    icon: const Icon(Icons.event_note_rounded),
                    label: const Text('تنظیم برنامه کلاس'),
                  ),
                ],
                const SizedBox(height: 8),
                if (v.classification == DayClassification.closed)
                  OutlinedButton.icon(
                    onPressed: () => confirmUndoOverride(
                      context,
                      ref,
                      profileId: profileId,
                      profileName: schedule.profileName,
                      view: v,
                    ),
                    icon: const Icon(Icons.undo_rounded),
                    label: const Text('لغو تعطیلی امروز'),
                  )
                else
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.warning,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => confirmCloseDay(
                      context,
                      ref,
                      profileId: profileId,
                      profileName: schedule.profileName,
                      view: v,
                    ),
                    icon: const Icon(Icons.block_rounded),
                    label: const Text('امروز باشگاه تعطیل بود'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
