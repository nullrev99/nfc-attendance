import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../../core/errors/failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../domain/class_day_models.dart';
import 'day_labels.dart';
import 'schedule_providers.dart';

/// Route of the day detail screen.
String dayDetailRoute(DayKey d) => '/days/${d.key}';

/// «روزهای کلاس»: Jalali month list of days with classification and
/// present/expected counts. Tap a day to correct it.
class DayCalendarScreen extends ConsumerStatefulWidget {
  const DayCalendarScreen({super.key});

  @override
  ConsumerState<DayCalendarScreen> createState() => _DayCalendarScreenState();
}

class _DayCalendarScreenState extends ConsumerState<DayCalendarScreen> {
  int? _year;
  int? _month;

  void _shift(int delta) {
    int m = _month! + delta;
    int y = _year!;
    if (m < 1) {
      m = 12;
      y--;
    } else if (m > 12) {
      m = 1;
      y++;
    }
    setState(() {
      _year = y;
      _month = m;
    });
  }

  @override
  Widget build(BuildContext context) {
    final int? profileId = ref.watch(activeProfileIdProvider);
    final DayKey? today = ref.watch(todayProvider).value;
    if (today != null && _year == null) {
      final Jalali j = today.toJalali();
      _year = j.year;
      _month = j.month;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('روزهای کلاس و اصلاح')),
      body: SafeArea(
        child: profileId == null || today == null
            ? (profileId == null
                  ? const EmptyStateView(
                      icon: Icons.account_tree_outlined,
                      title: 'پروفایل فعالی انتخاب نشده است',
                      subtitle: 'ابتدا یک پروفایل را فعال کنید.',
                    )
                  : const Center(child: CircularProgressIndicator()))
            : Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          tooltip: 'ماه قبل',
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: () => _shift(-1),
                        ),
                        Expanded(
                          child: Text(
                            PersianFormat.digits(
                              '${jalaliMonthNames[_month! - 1]} $_year',
                            ),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'ماه بعد',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => _shift(1),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _MonthBody(
                      profileId: profileId,
                      year: _year!,
                      month: _month!,
                      today: today,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _MonthBody extends ConsumerWidget {
  const _MonthBody({
    required this.profileId,
    required this.year,
    required this.month,
    required this.today,
  });

  final int profileId;
  final int year;
  final int month;
  final DayKey today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<PeriodInputs> async = ref.watch(
      monthInputsProvider((profileId: profileId, year: year, month: month)),
    );
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object e, _) => EmptyStateView(
        icon: Icons.error_outline,
        iconColor: AppColors.error,
        title: 'خطا در بارگذاری روزها',
        subtitle: e is Failure ? e.message : 'دوباره تلاش کنید.',
      ),
      data: (PeriodInputs inputs) {
        final DayRange range = DayRange.jalaliMonth(year, month);
        final PeriodResult p = inputs.compute(range, today);
        final List<DayView> days = range.days
            .map((DayKey d) => buildDayView(inputs, d, today))
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: <Widget>[
            _Summary(result: p, hasSchedule: inputs.schedule.hasSchedule),
            const SizedBox(height: 8),
            for (final DayView v in days) _DayTile(view: v),
          ],
        );
      },
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.result, required this.hasSchedule});

  final PeriodResult result;
  final bool hasSchedule;

  @override
  Widget build(BuildContext context) {
    final PeriodResult p = result;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              PersianFormat.digits(
                'جلسات برگزارشده: ${p.heldSessions} '
                '(طبق برنامه ${p.scheduledClassDays}، تعطیل ${p.closedClassDays}، فوق‌العاده ${p.extraSessions})',
              ),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              PersianFormat.digits(
                'جلسات باقی‌مانده (برنامه‌ریزی‌شده): ${p.remainingPlannedSessions}',
              ),
            ),
            if (!hasSchedule || p.hasDaysWithoutSchedule)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'برنامه کلاس برای همه روزهای این ماه تنظیم نشده است؛ برای آن روزها غیبتی حساب نمی‌شود.',
                  style: TextStyle(color: AppColors.error),
                ),
              ),
            if (p.hasExpectedMismatch)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  PersianFormat.digits(
                    'هشدار: جلسات پیش‌بینی‌شده ${p.expectedSessions} است ولی این ماه ${p.projectedSessions} جلسه دارد.',
                  ),
                  style: const TextStyle(color: AppColors.warning),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({required this.view});

  final DayView view;

  @override
  Widget build(BuildContext context) {
    final ({String label, IconData icon, Color color}) s = classificationStyle(
      view.classification,
    );
    final bool isToday = view.timing == DayTiming.today;
    final String counts = view.classification.isSession
        ? PersianFormat.digits(
            ' • حاضر ${view.presentCount} از ${view.expectedCount}',
          )
        : (view.presentCount > 0
              ? PersianFormat.digits(
                  ' • ${view.presentCount} حضور خارج از جلسه',
                )
              : '');
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      shape: isToday
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.primary, width: 1.5),
            )
          : null,
      child: ListTile(
        minVerticalPadding: 10,
        leading: Icon(s.icon, color: s.color),
        title: Text(dayTitle(view.day) + (isToday ? ' (امروز)' : '')),
        subtitle: Text(
          '${s.label}$counts'
          '${view.override?.note != null ? ' • ${view.override!.note}' : ''}',
        ),
        trailing: view.override != null
            ? const Chip(
                visualDensity: VisualDensity.compact,
                label: Text('دستی'),
              )
            : const Icon(Icons.chevron_left_rounded),
        onTap: () => context.push(dayDetailRoute(view.day)),
      ),
    );
  }
}
