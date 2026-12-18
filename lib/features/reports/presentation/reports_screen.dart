import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/app_widgets.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../profiles/presentation/active_profile_selector.dart';
import '../../schedule/presentation/schedule_providers.dart';
import '../domain/excel_export_service.dart';
import '../domain/monthly_report_item.dart';
import 'reports_providers.dart';

/// Monthly Jalali attendance report screen with Excel export & share.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  static const List<String> _ageGroups = <String>[
    'نونهال',
    'نوجوان',
    'جوان',
    'بزرگسال',
    'پیشکسوت',
  ];

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  static const List<String> _ageGroups = ReportsScreen._ageGroups;

  ExcelExportMode? _exportingMode;

  @override
  Widget build(BuildContext context) {
    final JalaliMonth selectedMonth = ref.watch(selectedJalaliMonthProvider);
    final String? selectedGroup = ref.watch(reportAgeGroupFilterProvider);
    final AsyncValue<MonthlyReport?> reportAsync = ref.watch(
      monthlyReportProvider,
    );
    final bool exportBusy = ref.watch(reportExportProvider).isLoading;
    final MonthlyReport? current = reportAsync.value;

    return Scaffold(
      appBar: AppBar(title: const Text('گزارش ماهانه')),
      body: Column(
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: ActiveProfileSelector(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: _JalaliMonthSelector(
              month: selectedMonth,
              onChanged: (JalaliMonth next) {
                ref.read(selectedJalaliMonthProvider.notifier).state = next;
              },
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: const Text('همه'),
                    selected: selectedGroup == null,
                    onSelected: (_) {
                      ref.read(reportAgeGroupFilterProvider.notifier).state =
                          null;
                    },
                  ),
                ),
                ..._ageGroups.map(
                  (String g) => Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(g),
                      selected: selectedGroup == g,
                      onSelected: (_) {
                        ref.read(reportAgeGroupFilterProvider.notifier).state =
                            selectedGroup == g ? null : g;
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: reportAsync.when(
              data: (MonthlyReport? report) {
                if (report == null) {
                  return const EmptyStateView(
                    icon: Icons.assessment_outlined,
                    title: 'پروفایلی انتخاب نشده است',
                    subtitle: 'ابتدا یک پروفایل فعال انتخاب کنید.',
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: <Widget>[
                    ReportSummaryCard(report: report),
                    for (final ReportWarning w in report.warnings)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ReportWarningTile(report: report, warning: w),
                      ),
                    const SizedBox(height: 12),
                    if (report.items.isEmpty)
                      const EmptyStateView(
                        icon: Icons.people_outline_rounded,
                        title: 'عضوی در این ماه نیست',
                        subtitle:
                            'هیچ عضوی در این ماه عضو این پروفایل نبوده یا کارت نزده است.',
                      )
                    else
                      for (int i = 0; i < report.items.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _ReportUserCard(
                            index: i + 1,
                            item: report.items[i],
                          ),
                        ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (Object err, StackTrace st) => EmptyStateView(
                icon: Icons.error_outline,
                iconColor: AppColors.error,
                title: 'خطا در محاسبه گزارش',
                subtitle: err is Failure
                    ? err.message
                    : 'محاسبه‌ی گزارش این ماه ممکن نشد.',
                actionLabel: 'تلاش مجدد',
                onAction: () => ref.invalidate(monthInputsProvider),
              ),
            ),
          ),
          _ExportPanel(
            busy: exportBusy,
            exportingMode: _exportingMode,
            canExportFull:
                current != null && current.items.isNotEmpty && !exportBusy,
            canExportBlank: current != null && !exportBusy,
            onExportFull: current == null
                ? null
                : () => _exportExcel(current, ExcelExportMode.full),
            onExportBlank: current == null
                ? null
                : () => _exportExcel(current, ExcelExportMode.blank),
          ),
        ],
      ),
    );
  }

  Future<void> _exportExcel(MonthlyReport report, ExcelExportMode mode) async {
    if (_exportingMode != null) return;
    setState(() => _exportingMode = mode);
    try {
      final Result<String> result = await ref
          .read(reportExportProvider.notifier)
          .exportCurrentMonth(report, mode: mode);
      if (!mounted) return;
      final bool blank = mode == ExcelExportMode.blank;
      result.fold(
        onSuccess: (String path) => AppSnackBar.showSuccess(
          context,
          '${blank ? 'فرم خام اکسل' : 'گزارش اکسل'} '
          '${PersianFormat.digits(report.month.formattedLabel)} با '
          '${PersianFormat.digits(report.items.length)} نفر و '
          '${PersianFormat.digits(report.heldSessions)} جلسه ساخته شد.',
        ),
        onFailure: (Failure failure) =>
            AppSnackBar.showError(context, failure.message),
      );
    } finally {
      if (mounted) {
        setState(() => _exportingMode = null);
      }
    }
  }
}

/// Two explicit export actions: the filled report and the blank form.
class _ExportPanel extends StatelessWidget {
  const _ExportPanel({
    required this.busy,
    required this.exportingMode,
    required this.canExportFull,
    required this.canExportBlank,
    required this.onExportFull,
    required this.onExportBlank,
  });

  final bool busy;
  final ExcelExportMode? exportingMode;
  final bool canExportFull;
  final bool canExportBlank;
  final VoidCallback? onExportFull;
  final VoidCallback? onExportBlank;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: AppColors.surface,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'خروجی اکسل مطابق فرم باشگاه (حداکثر ۲۵ جلسه در ماه)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: canExportFull ? onExportFull : null,
                  icon: exportingMode == ExcelExportMode.full
                      ? const _ButtonSpinner()
                      : const Icon(Icons.file_download_outlined),
                  label: const Text('دریافت گزارش تکمیل‌شده اکسل'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: canExportBlank ? onExportBlank : null,
                  icon: exportingMode == ExcelExportMode.blank
                      ? const _ButtonSpinner()
                      : const Icon(Icons.description_outlined),
                  label: const Text('دریافت فرم خام (بدون علامت حضور)'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2.2),
    );
  }
}

class _JalaliMonthSelector extends StatelessWidget {
  const _JalaliMonthSelector({required this.month, required this.onChanged});

  final JalaliMonth month;
  final ValueChanged<JalaliMonth> onChanged;

  void _stepMonth(int delta) {
    int y = month.year;
    int m = month.month + delta;
    if (m < 1) {
      m = 12;
      y -= 1;
    } else if (m > 12) {
      m = 1;
      y += 1;
    }
    onChanged(JalaliMonth(year: y, month: m));
  }

  Future<void> _pickMonth(BuildContext context) async {
    final int currentYear = Jalali.now().year;
    final List<int> years = List<int>.generate(
      6,
      (int i) => currentYear - 3 + i,
    );
    int tempYear = years.contains(month.year) ? month.year : currentYear;
    int tempMonth = month.month;

    final JalaliMonth? picked = await showDialog<JalaliMonth>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setLocalState) {
            return AlertDialog(
              title: const Text('انتخاب ماه و سال شمسی'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  DropdownButtonFormField<int>(
                    initialValue: tempYear,
                    decoration: const InputDecoration(labelText: 'سال'),
                    items: years
                        .map(
                          (int y) => DropdownMenuItem<int>(
                            value: y,
                            child: Text(PersianFormat.digits(y)),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (int? v) {
                      if (v != null) setLocalState(() => tempYear = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: tempMonth,
                    decoration: const InputDecoration(labelText: 'ماه'),
                    items: List<DropdownMenuItem<int>>.generate(12, (int i) {
                      final int m = i + 1;
                      final String name = Jalali(tempYear, m, 1).formatter.mN;
                      return DropdownMenuItem<int>(value: m, child: Text(name));
                    }),
                    onChanged: (int? v) {
                      if (v != null) setLocalState(() => tempMonth = v);
                    },
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('انصراف'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(
                    dialogContext,
                  ).pop(JalaliMonth(year: tempYear, month: tempMonth)),
                  child: const Text('انتخاب'),
                ),
              ],
            );
          },
        );
      },
    );

    if (picked != null) {
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: <Widget>[
            IconButton(
              tooltip: 'ماه قبل',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => _stepMonth(-1),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceElevated,
              ),
            ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _pickMonth(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const AppIconBadge(
                        icon: Icons.calendar_month_rounded,
                        size: 36,
                        iconSize: 19,
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Text(
                            'ماه گزارش',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          Text(
                            PersianFormat.digits(month.formattedLabel),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'ماه بعد',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => _stepMonth(1),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceElevated,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _percent(double? rate) =>
    rate == null ? '—' : '${PersianFormat.digits((rate * 100).round())}٪';

/// Held / expected / closed / extra at a glance.
class ReportSummaryCard extends StatelessWidget {
  const ReportSummaryCard({super.key, required this.report});

  final MonthlyReport report;

  @override
  Widget build(BuildContext context) {
    final List<(String, String)> facts = <(String, String)>[
      ('جلسات برگزارشده', PersianFormat.digits(report.heldSessions)),
      (
        'جلسات مورد انتظار',
        report.expectedSessions == null
            ? '—'
            : PersianFormat.digits(report.expectedSessions!),
      ),
      ('تعطیل', PersianFormat.digits(report.closedClassDays)),
      ('فوق‌العاده', PersianFormat.digits(report.extraSessions)),
      (
        'باقی‌مانده (برنامه)',
        PersianFormat.digits(report.remainingPlannedSessions),
      ),
      ('اعضا', PersianFormat.digits(report.items.length)),
      ('میانگین حضور', _percent(report.groupRate)),
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 4,
            decoration: const BoxDecoration(gradient: AppColors.brandGradient),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (int i = 0; i < facts.length; i++)
                      _SummaryFactTile(
                        label: facts[i].$1,
                        value: facts[i].$2,
                        highlighted: i == 0 || i == facts.length - 1,
                      ),
                  ],
                ),
                if (report.groupRate != null) ...<Widget>[
                  const SizedBox(height: 14),
                  AppProgressBar(value: report.groupRate, height: 9),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryFactTile extends StatelessWidget {
  const _SummaryFactTile({
    required this.label,
    required this.value,
    required this.highlighted,
  });

  final String label;
  final String value;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: highlighted
            ? AppColors.primary.withValues(alpha: 0.08)
            : AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: highlighted
              ? AppColors.primary.withValues(alpha: 0.22)
              : AppColors.border,
        ),
      ),
      child: Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: highlighted ? 14 : 12.5,
                color: highlighted
                    ? AppColors.primaryDark
                    : AppColors.textPrimary,
              ),
            ),
          ],
        ),
        style: TextStyle(
          fontSize: highlighted ? 12.5 : 12,
          fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
          color: highlighted ? AppColors.primaryDark : AppColors.textPrimary,
        ),
      ),
    );
  }
}

/// One warning, always with an icon and words (never colour alone).
class ReportWarningTile extends StatelessWidget {
  const ReportWarningTile({
    super.key,
    required this.report,
    required this.warning,
  });

  final MonthlyReport report;
  final ReportWarning warning;

  static String text(MonthlyReport r, ReportWarning w) {
    String n(int v) => PersianFormat.digits(v);
    return switch (w) {
      ReportWarning.noSchedule =>
        'برای این پروفایل برنامه‌ی کلاس تعیین نشده؛ هیچ جلسه‌ای شمرده نمی‌شود و غیبتی ثبت نمی‌شود. از تنظیمات «برنامه کلاس» را تعیین کنید.',
      ReportWarning.daysWithoutSchedule =>
        'بخشی از این ماه پیش از شروع برنامه‌ی کلاس است و آن روزها جلسه حساب نمی‌شوند.',
      ReportWarning.expectedMismatch =>
        'تعداد جلسات (${n(r.projectedSessions)}) با تعداد مورد انتظار (${n(r.expectedSessions ?? 0)}) برابر نیست: '
            'برنامه‌ریزی‌شده ${n(r.scheduledClassDays)}، تعطیل ${n(r.closedClassDays)}، '
            'فوق‌العاده ${n(r.extraSessions)}، باقی‌مانده ${n(r.remainingPlannedSessions)}.',
      ReportWarning.monthInProgress =>
        'این ماه هنوز تمام نشده و اعداد تغییر می‌کنند. امروز تا پایان روز جلسه حساب نمی‌شود: کسی برای امروز غیبت نمی‌خورد و حضورهای امروز از فردا در آمار می‌آیند.',
      ReportWarning.noSessionsYet =>
        'هنوز هیچ جلسه‌ای در این ماه برگزار نشده؛ درصد حضور «—» نمایش داده می‌شود.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final bool info =
        warning == ReportWarning.monthInProgress ||
        warning == ReportWarning.noSessionsYet;
    final Color color = info ? AppColors.secondary : AppColors.warning;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              info ? Icons.info_outline_rounded : Icons.warning_amber_rounded,
              color: color,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                text(report, warning),
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.65,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportUserCard extends StatelessWidget {
  const _ReportUserCard({required this.index, required this.item});

  final int index;
  final MonthlyReportItem item;

  @override
  Widget build(BuildContext context) {
    final bool active = item.user.isActive;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    PersianFormat.digits(index),
                    style: const TextStyle(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        item.user.fullName,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        <String>[
                          if (item.user.ageGroup.trim().isNotEmpty)
                            item.user.ageGroup,
                          if (item.user.sport.trim().isNotEmpty)
                            item.user.sport,
                          if (!active) 'غیرفعال',
                        ].join(' • '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AppStatusPill(
                  label: '${_percent(item.rate)} حضور',
                  color: AppColors.primaryDark,
                  dense: true,
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppProgressBar(
              value: item.memberRate ?? item.rate,
              color: active ? AppColors.primary : AppColors.textSecondary,
              height: 7,
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: _CountBadge(
                    label: 'حضور',
                    count: item.presentCount,
                    color: AppColors.success,
                    icon: Icons.check_circle_outline_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _CountBadge(
                    label: 'غیبت',
                    count: item.absentCount,
                    color: AppColors.error,
                    icon: Icons.cancel_outlined,
                  ),
                ),
              ],
            ),
            if (item.presencesOutsideSessions > 0) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.secondary.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${PersianFormat.digits(item.presencesOutsideSessions)} حضور در روز غیرکلاسی یا تعطیل (در درصد شمرده نمی‌شود)',
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.55,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
  });

  final String label;
  final int count;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: color.withValues(alpha: 0.16)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            PersianFormat.digits(count),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}
