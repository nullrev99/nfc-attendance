import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../attendance/domain/rules/persian_weekday.dart';
import '../domain/class_day_models.dart';

/// Label + icon + color for a day classification. Color is never the only
/// signal.
({String label, IconData icon, Color color}) classificationStyle(
  DayClassification c,
) => switch (c) {
  DayClassification.classDayHeld => (
    label: 'روز کلاس',
    icon: Icons.sports_rounded,
    color: AppColors.primary,
  ),
  DayClassification.closed => (
    label: 'تعطیل',
    icon: Icons.block_rounded,
    color: AppColors.warning,
  ),
  DayClassification.notClassDay => (
    label: 'بدون کلاس',
    icon: Icons.remove_circle_outline_rounded,
    color: AppColors.textSecondary,
  ),
  DayClassification.extraSession => (
    label: 'جلسه فوق‌العاده',
    icon: Icons.add_circle_outline_rounded,
    color: AppColors.secondary,
  ),
  DayClassification.noSchedule => (
    label: 'برنامه تنظیم نشده',
    icon: Icons.help_outline_rounded,
    color: AppColors.error,
  ),
};

({String label, IconData icon, Color color}) memberStatusStyle(
  MemberDayStatus s,
) => switch (s) {
  MemberDayStatus.present => (
    label: 'حاضر',
    icon: Icons.check_circle_rounded,
    color: AppColors.success,
  ),
  MemberDayStatus.absent => (
    label: 'غایب',
    icon: Icons.cancel_rounded,
    color: AppColors.error,
  ),
  MemberDayStatus.notYetTapped => (
    label: 'هنوز کارت نزده',
    icon: Icons.schedule_rounded,
    color: AppColors.warning,
  ),
  MemberDayStatus.presentOutsideSession => (
    label: 'حاضر (خارج از جلسه)',
    icon: Icons.check_circle_outline_rounded,
    color: AppColors.secondary,
  ),
  MemberDayStatus.notExpected => (
    label: 'بدون جلسه',
    icon: Icons.remove_rounded,
    color: AppColors.textSecondary,
  ),
};

const List<String> jalaliMonthNames = <String>[
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

/// `چهارشنبه ۱۳ آبان ۱۴۰۵`
String dayTitle(DayKey d) {
  final j = d.toJalali();
  return PersianFormat.digits(
    '${_weekday(d)} ${j.day} ${jalaliMonthNames[j.month - 1]} ${j.year}',
  );
}

/// `۱۴۰۵/۰۸/۱۳`
String dayShort(DayKey d) {
  final j = d.toJalali();
  return PersianFormat.digits(
    '${j.year}/${j.month.toString().padLeft(2, '0')}/${j.day.toString().padLeft(2, '0')}',
  );
}

String _weekday(DayKey d) => PersianWeekday.of(d).label;
