import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/user_message.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../reports/domain/monthly_report_item.dart';
import '../../schedule/domain/class_day_models.dart';
import '../../schedule/presentation/day_labels.dart';
import '../../schedule/presentation/schedule_providers.dart';
import '../../schedule/presentation/today_class_card.dart';

/// One member's month, computed by the same rules as the report.
final class MemberMonthView {
  const MemberMonthView({
    required this.month,
    required this.item,
    required this.membership,
    required this.taps,
  });

  final JalaliMonth month;

  /// `null` when the member was not on the roster this month.
  final MonthlyReportItem? item;
  final List<MembershipPeriod> membership;

  /// This month's presences, each with what the day was.
  final List<({DayKey day, DayClassification kind})> taps;

  /// Builds the view from the month's inputs.
  static MemberMonthView build({
    required PeriodInputs inputs,
    required JalaliMonth month,
    required DayKey today,
    required int userId,
  }) {
    final MonthlyReport report = MonthlyReport.build(
      month: month,
      inputs: inputs,
      today: today,
    );
    MonthlyReportItem? item;
    for (final MonthlyReportItem i in report.items) {
      if (i.user.id == userId) item = i;
    }
    RosterMember? member;
    for (final RosterMember m in inputs.roster) {
      if (m.userId == userId) member = m;
    }
    final List<ScheduleVersion> rules = inputs.schedule.rules;
    final List<DayKey> days = (member?.presentDays.toList() ?? <DayKey>[])
      ..sort((DayKey a, DayKey b) => b.compareTo(a));
    return MemberMonthView(
      month: month,
      item: item,
      membership: member?.membership ?? const <MembershipPeriod>[],
      taps: <({DayKey day, DayClassification kind})>[
        for (final DayKey d in days)
          (
            day: d,
            kind: AttendanceRules.classify(
              d,
              schedules: rules,
              override: inputs.overrideOn(d),
            ),
          ),
      ],
    );
  }
}

typedef MemberMonthKey = ({int profileId, int userId});

/// Live: changes as soon as a tap, closure or correction is saved.
final memberMonthProvider = Provider.autoDispose
    .family<AsyncValue<MemberMonthView>, MemberMonthKey>((
      ref,
      MemberMonthKey k,
    ) {
      final AsyncValue<DayKey> today = ref.watch(todayProvider);
      return today.when(
        data: (DayKey t) {
          final JalaliMonth month = JalaliMonth.of(t);
          final AsyncValue<PeriodInputs> inputs = ref.watch(
            monthInputsProvider((
              profileId: k.profileId,
              year: month.year,
              month: month.month,
            )),
          );
          return inputs.whenData(
            (PeriodInputs i) => MemberMonthView.build(
              inputs: i,
              month: month,
              today: t,
              userId: k.userId,
            ),
          );
        },
        loading: () => const AsyncLoading<MemberMonthView>(),
        error: (Object e, StackTrace s) => AsyncError<MemberMonthView>(e, s),
      );
    });

/// «این ماه» on the member page: membership, held/present/absent/percent,
/// and this month's taps with what each day was.
class MemberMonthCard extends ConsumerWidget {
  const MemberMonthCard({
    super.key,
    required this.profileId,
    required this.userId,
  });

  final int profileId;
  final int userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<MemberMonthView> view = ref.watch(
      memberMonthProvider((profileId: profileId, userId: userId)),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: view.when(
          loading: () => const SizedBox(
            height: 96,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (Object e, StackTrace _) => Text(
            userMessageOf(e),
            style: const TextStyle(color: AppColors.error),
          ),
          data: (MemberMonthView v) => _body(context, v),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, MemberMonthView v) {
    final TextTheme tt = Theme.of(context).textTheme;
    final MonthlyReportItem? it = v.item;
    // Sessions held while they were a member (today counts only once tapped).
    final int held = it == null ? 0 : it.presentCount + it.absentCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'این ماه — ${v.month.monthName} ${PersianFormat.digits(v.month.year)}',
          style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          _membershipText(v.membership),
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        if (it == null)
          const Text('این عضو در این ماه عضو فعال نبوده است.')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _Stat(
                label: 'جلسه‌ی برگزارشده',
                value: PersianFormat.digits(held),
                icon: Icons.event_available_rounded,
              ),
              _Stat(
                label: 'حاضر',
                value: PersianFormat.digits(it.presentCount),
                icon: Icons.check_circle_rounded,
                color: AppColors.success,
              ),
              _Stat(
                label: 'غایب',
                value: PersianFormat.digits(it.absentCount),
                icon: Icons.cancel_rounded,
                color: AppColors.error,
              ),
              _Stat(
                label: 'درصد حضور',
                value: it.rate == null
                    ? '—'
                    : '${PersianFormat.digits((it.rate! * 100).round())}٪',
                icon: Icons.percent_rounded,
              ),
            ],
          ),
        if (v.taps.isNotEmpty) ...<Widget>[
          const Divider(height: 28),
          Text(
            'کارت‌زدن‌های این ماه',
            style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          for (final ({DayKey day, DayClassification kind}) t in v.taps)
            _TapRow(day: t.day, kind: t.kind),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => context.push(ScheduleRoutes.days),
            icon: const Icon(Icons.edit_calendar_rounded),
            label: const Text('اصلاح حضور یک روز'),
          ),
        ),
      ],
    );
  }

  static String _membershipText(List<MembershipPeriod> periods) {
    if (periods.isEmpty) return 'دوره‌ی عضویت ثبت نشده است.';
    final MembershipPeriod p = periods.last;
    final String from = dayShort(p.start);
    return p.end == null
        ? 'عضو از $from تا امروز'
        : 'عضو از $from تا ${dayShort(p.end!)}';
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 120, minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 20, color: color ?? AppColors.primary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '$label: $value',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _TapRow extends StatelessWidget {
  const _TapRow({required this.day, required this.kind});

  final DayKey day;
  final DayClassification kind;

  @override
  Widget build(BuildContext context) {
    final ({String label, IconData icon, Color color}) s = classificationStyle(
      kind,
    );
    final String note = kind.isSession ? '' : ' — در درصد حساب نمی‌شود';
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: <Widget>[
          Icon(s.icon, color: s.color, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(dayTitle(day))),
          Flexible(
            child: Text(
              '${s.label}$note',
              style: TextStyle(color: s.color, fontWeight: FontWeight.w600),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
