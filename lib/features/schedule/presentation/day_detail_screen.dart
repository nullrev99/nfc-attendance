import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../domain/class_day_models.dart';
import 'day_actions.dart';
import 'day_labels.dart';
import 'schedule_providers.dart';

/// One day: classification, close / extra / undo, and per-member status
/// with manual presence correction.
class DayDetailScreen extends ConsumerWidget {
  const DayDetailScreen({super.key, required this.day});

  final DayKey day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int? profileId = ref.watch(activeProfileIdProvider);
    return Scaffold(
      appBar: AppBar(title: Text(dayTitle(day))),
      body: SafeArea(
        child: profileId == null
            ? const EmptyStateView(
                icon: Icons.account_tree_outlined,
                title: 'پروفایل فعالی انتخاب نشده است',
                subtitle: 'ابتدا یک پروفایل را فعال کنید.',
              )
            : ref
                  .watch(dayViewProvider((profileId: profileId, day: day)))
                  .when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (Object e, _) => EmptyStateView(
                      icon: Icons.error_outline,
                      iconColor: AppColors.error,
                      title: 'خطا در بارگذاری روز',
                      subtitle: e is Failure ? e.message : 'دوباره تلاش کنید.',
                    ),
                    data: (DayView v) => _DayBody(
                      profileId: profileId,
                      profileName:
                          ref
                              .watch(profileScheduleProvider(profileId))
                              .value
                              ?.profileName ??
                          '',
                      view: v,
                    ),
                  ),
      ),
    );
  }
}

class _DayBody extends ConsumerWidget {
  const _DayBody({
    required this.profileId,
    required this.profileName,
    required this.view,
  });

  final int profileId;
  final String profileName;
  final DayView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ({String label, IconData icon, Color color}) s = classificationStyle(
      view.classification,
    );
    final bool future = view.timing == DayTiming.future;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Icon(s.icon, color: s.color),
                    Text(
                      s.label,
                      style: TextStyle(
                        color: s.color,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    if (view.override != null) ...<Widget>[
                      const Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('تغییر دستی'),
                      ),
                    ],
                  ],
                ),
                if (view.override?.note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('علت: ${view.override!.note}'),
                  ),
                const SizedBox(height: 8),
                Text(
                  view.classification.isSession
                      ? PersianFormat.digits(
                          'حاضر ${view.presentCount} از ${view.expectedCount} • '
                          '${view.timing == DayTiming.today ? 'هنوز کارت نزده ${view.notYetCount}' : 'غایب ${view.absentCount}'}',
                        )
                      : PersianFormat.digits(
                          'حضور ثبت‌شده: ${view.presentCount} (در درصد حضور حساب نمی‌شود)',
                        ),
                ),
                if (view.timing == DayTiming.today &&
                    view.classification.isSession)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'غیبت امروز از فردا رسمی می‌شود.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    if (view.override != null)
                      OutlinedButton.icon(
                        onPressed: () => confirmUndoOverride(
                          context,
                          ref,
                          profileId: profileId,
                          profileName: profileName,
                          view: view,
                        ),
                        icon: const Icon(Icons.undo_rounded),
                        label: Text(
                          view.override!.type == DayOverrideType.closed
                              ? 'لغو تعطیلی'
                              : 'لغو تغییر',
                        ),
                      ),
                    if (view.classification != DayClassification.closed)
                      FilledButton.tonalIcon(
                        onPressed: () => confirmCloseDay(
                          context,
                          ref,
                          profileId: profileId,
                          profileName: profileName,
                          view: view,
                        ),
                        icon: const Icon(Icons.block_rounded),
                        label: const Text('تعطیل بود'),
                      ),
                    if (!view.classification.isSession && !future)
                      FilledButton.tonalIcon(
                        onPressed: () => confirmExtraSession(
                          context,
                          ref,
                          profileId: profileId,
                          profileName: profileName,
                          view: view,
                        ),
                        icon: const Icon(Icons.add_circle_outline_rounded),
                        label: const Text('جلسه فوق‌العاده'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (view.members.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'در این روز عضوی در این پروفایل نبود.',
              textAlign: TextAlign.center,
            ),
          ),
        for (final MemberDay m in view.members)
          _MemberRow(profileId: profileId, view: view, row: m),
      ],
    );
  }
}

class _MemberRow extends ConsumerWidget {
  const _MemberRow({
    required this.profileId,
    required this.view,
    required this.row,
  });

  final int profileId;
  final DayView view;
  final MemberDay row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ({String label, IconData icon, Color color}) s = memberStatusStyle(
      row.status,
    );
    final bool future = view.timing == DayTiming.future;
    final PresenceRecord? p = row.presence;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      child: ListTile(
        minVerticalPadding: 10,
        leading: Icon(s.icon, color: s.color),
        title: Text(row.member.fullName),
        subtitle: Text(
          s.label +
              (p == null
                  ? ''
                  : p.isManualEntry
                  ? ' • ثبت دستی${p.note != null ? ': ${p.note}' : ''}'
                  : ' • ${PersianFormat.timeHm(p.checkInTime)}'),
        ),
        trailing: future
            ? null
            : p == null
            ? IconButton(
                tooltip: 'ثبت حضور دستی',
                icon: const Icon(Icons.person_add_alt_1_rounded),
                onPressed: () => manualPresence(
                  context,
                  ref,
                  profileId: profileId,
                  view: view,
                  row: row,
                ),
              )
            : IconButton(
                tooltip: 'حذف حضور',
                icon: const Icon(
                  Icons.person_remove_alt_1_rounded,
                  color: AppColors.error,
                ),
                onPressed: () =>
                    removePresence(context, ref, view: view, row: row),
              ),
      ),
    );
  }
}
