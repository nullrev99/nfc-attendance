import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../attendance/domain/rules/persian_weekday.dart';
import '../domain/class_day_repository.dart';
import 'day_labels.dart';
import 'schedule_providers.dart';

/// Read-only «گزارش تغییرات».
class AuditLogScreen extends ConsumerWidget {
  const AuditLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int? profileId = ref.watch(activeProfileIdProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('گزارش تغییرات')),
      body: SafeArea(
        child: ref
            .watch(auditLogProvider(profileId))
            .when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (Object e, _) => EmptyStateView(
                icon: Icons.error_outline,
                iconColor: AppColors.error,
                title: 'خطا در بارگذاری گزارش تغییرات',
                subtitle: e is Failure ? e.message : 'دوباره تلاش کنید.',
              ),
              data: (List<AuditEntry> rows) => rows.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.fact_check_outlined,
                      title: 'هنوز تغییری ثبت نشده است',
                      subtitle:
                          'تعطیلی‌ها، ثبت‌های دستی، تغییر برنامه و بازیابی‌ها اینجا نشان داده می‌شوند.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, int i) => ListTile(
                        leading: const Icon(Icons.history_edu_rounded),
                        title: Text(describeAudit(rows[i])),
                        subtitle: Text(
                          '${PersianFormat.shortJalaliDate(rows[i].at)} • ${PersianFormat.timeHm(rows[i].at)}',
                        ),
                      ),
                    ),
            ),
      ),
    );
  }
}

Map<String, Object?> _json(String? s) {
  if (s == null) return const <String, Object?>{};
  try {
    final Object? v = jsonDecode(s);
    return v is Map<String, Object?> ? v : const <String, Object?>{};
  } on FormatException {
    return const <String, Object?>{};
  }
}

String _day(Object? key) {
  final DayKey? d = key is String ? DayKey.tryParse(key) : null;
  return d == null ? '' : dayShort(d);
}

String _weekdays(Object? mask) => mask is int
    ? WeekdaySet.fromMask(
        mask,
      ).days.map((PersianWeekday w) => w.label).join('، ')
    : '';

/// Persian one-line description of an audit entry.
String describeAudit(AuditEntry e) {
  final Map<String, Object?> a = _json(e.after);
  final Map<String, Object?> b = _json(e.before);
  final String text = switch (e.action) {
    'day.close' =>
      'تعطیلی ${_day(e.entityId)}${a['note'] != null ? ' (${a['note']})' : ''}',
    'day.override' =>
      a['type'] == 'extra'
          ? 'جلسه فوق‌العاده ${_day(e.entityId)}'
          : 'برگزاری طبق برنامه ${_day(e.entityId)}',
    'day.undo' =>
      'لغو ${b['type'] == 'closed' ? 'تعطیلی' : 'تغییر'} ${_day(e.entityId)}',
    'schedule.change' =>
      'برنامه کلاس از ${_day(a['effectiveFrom'])}: ${_weekdays(a['weekdaysMask'])}، ${a['expectedSessions']} جلسه',
    'profile.form_header' => 'ویرایش سربرگ فرم ماهانه',
    'attendance.manual_add' =>
      'حضور دستی ${_day(a['day'])}: ${a['reason'] ?? ''}',
    'attendance.remove' => 'حذف حضور ${_day(b['day'])}: ${a['reason'] ?? ''}',
    'user.create' => 'ثبت عضو «${a['fullName'] ?? ''}»',
    'user.update' => 'ویرایش عضو «${a['fullName'] ?? ''}»',
    'user.deactivate' => 'غیرفعال‌سازی عضو',
    'user.activate' => 'فعال‌سازی دوباره عضو',
    'backup.restore' => 'بازیابی نسخه پشتیبان',
    'schema.migrate' => 'به‌روزرسانی ساختار پایگاه داده',
    _ => 'تغییر ثبت‌شده',
  };
  return PersianFormat.digits(text);
}
