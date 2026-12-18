import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/national_code.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../attendance/domain/rules/persian_weekday.dart';
import '../data/drift_class_day_repository.dart';
import '../domain/class_day_models.dart';
import 'day_labels.dart';
import 'jalali_date_picker.dart';
import 'schedule_providers.dart';
import '../../../shared/widgets/persian_counter.dart';

/// When a new schedule version starts.
enum _FromChoice { today, monthStart, custom }

/// «برنامه کلاس»: class weekdays, expected sessions, effective-from date,
/// live preview, and the monthly form's header fields, per profile.
class ScheduleSettingsScreen extends ConsumerWidget {
  const ScheduleSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int? profileId = ref.watch(activeProfileIdProvider);
    final AsyncValue<DayKey> today = ref.watch(todayProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('برنامه کلاس')),
      body: SafeArea(
        child: profileId == null
            ? const EmptyStateView(
                icon: Icons.account_tree_outlined,
                title: 'پروفایل فعالی انتخاب نشده است',
                subtitle: 'ابتدا یک پروفایل را فعال کنید.',
              )
            : switch ((ref.watch(profileScheduleProvider(profileId)), today)) {
                (
                  AsyncData<ProfileSchedule>(:final value),
                  AsyncData<DayKey>(value: final DayKey t),
                ) =>
                  _ScheduleForm(
                    key: ValueKey<int>(profileId),
                    schedule: value,
                    today: t,
                  ),
                (AsyncError<ProfileSchedule>(:final error), _) =>
                  EmptyStateView(
                    icon: Icons.error_outline,
                    iconColor: AppColors.error,
                    title: 'خطا در بارگذاری برنامه کلاس',
                    subtitle: error is Failure
                        ? error.message
                        : 'دوباره تلاش کنید.',
                    actionLabel: 'تلاش مجدد',
                    onAction: () =>
                        ref.invalidate(profileScheduleProvider(profileId)),
                  ),
                _ => const Center(child: CircularProgressIndicator()),
              },
      ),
    );
  }
}

class _ScheduleForm extends ConsumerStatefulWidget {
  const _ScheduleForm({super.key, required this.schedule, required this.today});

  final ProfileSchedule schedule;
  final DayKey today;

  @override
  ConsumerState<_ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends ConsumerState<_ScheduleForm> {
  late Set<PersianWeekday> _days;
  late final TextEditingController _expected;
  _FromChoice _from = _FromChoice.today;
  DayKey? _custom;
  bool _saving = false;

  late final TextEditingController _sport;
  late final TextEditingController _base;
  late final TextEditingController _hours;
  late final TextEditingController _age;

  @override
  void initState() {
    super.initState();
    final ScheduleVersion? cur = widget.schedule.effectiveOn(widget.today);
    _days = cur?.weekdays.days.toSet() ?? <PersianWeekday>{};
    _expected = TextEditingController(
      text:
          (cur?.expectedSessions ?? widget.schedule.legacyMonthlySessions)
              ?.toString() ??
          '',
    );
    final ProfileFormHeader h = widget.schedule.header;
    _sport = TextEditingController(text: h.sport ?? '');
    _base = TextEditingController(text: h.baseName ?? '');
    _hours = TextEditingController(text: h.classHours ?? '');
    _age = TextEditingController(text: h.ageGroup ?? '');
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _expected,
      _sport,
      _base,
      _hours,
      _age,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  DayKey get _monthStart {
    final Jalali j = widget.today.toJalali();
    return DayKey.fromJalali(j.year, j.month, 1);
  }

  DayKey get _effectiveFrom => switch (_from) {
    _FromChoice.today => widget.today,
    _FromChoice.monthStart => _monthStart,
    _FromChoice.custom => _custom ?? widget.today,
  };

  int? get _expectedValue =>
      int.tryParse(NationalCode.normalize(_expected.text) ?? '');

  @override
  Widget build(BuildContext context) {
    final Jalali j = widget.today.toJalali();
    final DayRange month = DayRange.jalaliMonth(j.year, j.month);
    final AsyncValue<PeriodInputs> inputs = ref.watch(
      monthInputsProvider((
        profileId: widget.schedule.profileId,
        year: j.year,
        month: j.month,
      )),
    );
    final List<DayOverride> overrides =
        inputs.value?.overrides ?? const <DayOverride>[];
    final List<DayKey> preview = _days.isEmpty
        ? const <DayKey>[]
        : AttendanceRules.plannedSessions(
            range: month,
            schedules: <ScheduleVersion>[
              ...widget.schedule.rules,
              ScheduleVersion(
                effectiveFrom: _effectiveFrom,
                weekdays: WeekdaySet.of(_days),
                expectedSessions: _expectedValue ?? 0,
              ),
            ],
            overrides: overrides,
          );
    final int? expected = _expectedValue;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: <Widget>[
        if (!widget.schedule.hasSchedule)
          Card(
            color: AppColors.warning.withValues(alpha: 0.15),
            child: const ListTile(
              leading: Icon(Icons.info_outline, color: AppColors.warning),
              title: Text('برنامه کلاس تنظیم نشده است'),
              subtitle: Text(
                'تا روزهای کلاس مشخص نشود، غیبتی محاسبه نمی‌شود و گزارش فقط حضورها را نشان می‌دهد. '
                'حضورهای ثبت‌شده دست نمی‌خورند.',
              ),
            ),
          ),
        Text(
          'روزهای کلاس — ${widget.schedule.profileName}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: PersianWeekday.values
              .map(
                (PersianWeekday w) => FilterChip(
                  label: Text(w.label),
                  selected: _days.contains(w),
                  onSelected: _saving
                      ? null
                      : (bool on) =>
                            setState(() => on ? _days.add(w) : _days.remove(w)),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _expected,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'تعداد جلسات پیش‌بینی‌شده در ماه',
            helperText:
                'فقط برای برنامه‌ریزی و هشدار است؛ درصد حضور از جلسات برگزارشده حساب می‌شود.',
            helperMaxLines: 2,
            prefixIcon: Icon(Icons.event_repeat_rounded),
          ),
        ),
        const SizedBox(height: 18),
        Text('اعمال از', style: Theme.of(context).textTheme.titleSmall),
        RadioGroup<_FromChoice>(
          groupValue: _from,
          onChanged: (_FromChoice? v) async {
            if (v == null) return;
            if (v != _FromChoice.custom) {
              setState(() => _from = v);
              return;
            }
            final DayKey? picked = await showJalaliDatePicker(
              context,
              initial: _custom ?? widget.today,
            );
            if (picked != null && mounted) {
              setState(() {
                _custom = picked;
                _from = _FromChoice.custom;
              });
            }
          },
          child: Column(
            children: <Widget>[
              RadioListTile<_FromChoice>(
                value: _FromChoice.today,
                title: Text('امروز (${dayShort(widget.today)})'),
              ),
              RadioListTile<_FromChoice>(
                value: _FromChoice.monthStart,
                title: Text('از ابتدای ماه جاری (${dayShort(_monthStart)})'),
                subtitle: const Text(
                  'گزارش روزهای گذشته این ماه دوباره محاسبه می‌شود.',
                ),
              ),
              RadioListTile<_FromChoice>(
                value: _FromChoice.custom,
                title: Text(
                  _custom == null
                      ? 'تاریخ دلخواه…'
                      : 'تاریخ دلخواه (${dayShort(_custom!)})',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _PreviewCard(
          monthName: PersianFormat.digits(
            '${jalaliMonthNames[j.month - 1]} ${j.year}',
          ),
          sessions: preview,
          expected: expected,
          hasDays: _days.isNotEmpty,
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveSchedule,
          icon: const Icon(Icons.save_outlined),
          label: const Text('ذخیره برنامه کلاس'),
        ),
        const SizedBox(height: 28),
        Text(
          'سربرگ فرم ماهانه',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _sport,
          maxLength: 80,
          buildCounter: persianCounter,
          decoration: const InputDecoration(labelText: 'رشته'),
        ),
        TextField(
          controller: _base,
          maxLength: 100,
          buildCounter: persianCounter,
          decoration: InputDecoration(
            labelText: 'پایگاه',
            helperText: 'اگر خالی بماند، نام پروفایل نوشته می‌شود.',
            hintText: widget.schedule.profileName,
          ),
        ),
        TextField(
          controller: _hours,
          maxLength: 40,
          buildCounter: persianCounter,
          decoration: const InputDecoration(
            labelText: 'ساعت کلاس',
            hintText: 'مثلاً ۱۷ الی ۱۸:۳۰',
          ),
        ),
        TextField(
          controller: _age,
          maxLength: 50,
          buildCounter: persianCounter,
          decoration: const InputDecoration(
            labelText: 'رده سنی',
            hintText: 'مثلاً زیر ۱۲ سال',
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _saving ? null : _saveHeader,
          icon: const Icon(Icons.save_as_outlined),
          label: const Text('ذخیره سربرگ'),
        ),
        if (widget.schedule.versions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 28),
          Text(
            'سابقه تغییر برنامه',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          ...widget.schedule.versions.reversed.map(
            (StoredScheduleVersion v) => ListTile(
              dense: true,
              leading: const Icon(Icons.history_rounded),
              title: Text(
                v.version.weekdays.days
                    .map((PersianWeekday w) => w.label)
                    .join('، '),
              ),
              subtitle: Text(
                PersianFormat.digits(
                  'از ${dayShort(v.version.effectiveFrom)} • '
                  '${v.version.expectedSessions} جلسه در ماه',
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _saveSchedule() async {
    final int? expected = _expectedValue;
    if (_days.isEmpty) {
      AppSnackBar.showError(context, 'دست‌کم یک روز کلاس را انتخاب کنید.');
      return;
    }
    if (expected == null || expected < 1 || expected > 31) {
      AppSnackBar.showError(context, 'تعداد جلسات باید عددی بین ۱ تا ۳۱ باشد.');
      return;
    }
    final DayKey from = _effectiveFrom;
    final String days = _days
        .toList()
        .map((PersianWeekday w) => w.label)
        .join('، ');
    final bool ok = await showConfirmDialog(
      context,
      title: 'ذخیره برنامه کلاس',
      message: from.isBefore(widget.today)
          ? 'روزهای کلاس «$days» از ${dayTitle(from)} برای پروفایل «${widget.schedule.profileName}» اعمال می‌شود. '
                'غیبت و درصد روزهای گذشته از این تاریخ دوباره محاسبه می‌شود؛ روزهای قبل از آن تغییری نمی‌کنند.'
          : 'روزهای کلاس «$days» از ${dayTitle(from)} برای پروفایل «${widget.schedule.profileName}» اعمال می‌شود. '
                'گزارش روزهای قبل تغییری نمی‌کند.',
      confirmLabel: 'ذخیره',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final Result<int> r = await ref
        .read(classDayRepositoryProvider)
        .addScheduleVersion(
          profileId: widget.schedule.profileId,
          effectiveFrom: from,
          weekdays: WeekdaySet.of(_days),
          expectedSessions: expected,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    r.fold(
      onSuccess: (_) => AppSnackBar.showSuccess(
        context,
        'برنامه کلاس از ${dayShort(from)} ذخیره شد: $days.',
      ),
      onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
    );
  }

  Future<void> _saveHeader() async {
    setState(() => _saving = true);
    final Result<void> r = await ref
        .read(classDayRepositoryProvider)
        .updateFormHeader(
          profileId: widget.schedule.profileId,
          header: ProfileFormHeader(
            sport: _sport.text,
            baseName: _base.text,
            classHours: _hours.text,
            ageGroup: _age.text,
          ),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    r.fold(
      onSuccess: (_) =>
          AppSnackBar.showSuccess(context, 'سربرگ فرم ماهانه ذخیره شد.'),
      onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.monthName,
    required this.sessions,
    required this.expected,
    required this.hasDays,
  });

  final String monthName;
  final List<DayKey> sessions;
  final int? expected;
  final bool hasDays;

  @override
  Widget build(BuildContext context) {
    final bool mismatch =
        hasDays && expected != null && expected != sessions.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              hasDays
                  ? PersianFormat.digits(
                      'در ماه جاری ($monthName)، با این روزها، ${sessions.length} جلسه برگزار می‌شود.',
                    )
                  : 'برای دیدن پیش‌نمایش، روزهای کلاس را انتخاب کنید.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (sessions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: sessions
                    .map(
                      (DayKey d) => Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(dayShort(d)),
                      ),
                    )
                    .toList(),
              ),
            ],
            if (mismatch) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      PersianFormat.digits(
                        'تعداد جلسات پیش‌بینی‌شده ($expected) با جلسات این ماه (${sessions.length}) برابر نیست. هیچ‌کدام خودکار اصلاح نمی‌شود.',
                      ),
                      style: const TextStyle(color: AppColors.warning),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
