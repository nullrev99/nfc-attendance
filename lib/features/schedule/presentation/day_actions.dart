import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../attendance/domain/rules/attendance_rules.dart';
import '../data/drift_class_day_repository.dart';
import '../domain/class_day_models.dart';
import 'day_labels.dart';
import '../../../shared/widgets/persian_counter.dart';

/// «امروز باشگاه تعطیل بود» (or any day): confirmation sheet with the date,
/// profile, existing presences and the exact consequence. Taps are kept.
Future<void> confirmCloseDay(
  BuildContext context,
  WidgetRef ref, {
  required int profileId,
  required String profileName,
  required DayView view,
}) async {
  final String? note = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext ctx) =>
        _CloseDaySheet(view: view, profileName: profileName),
  );
  if (note == null || !context.mounted) return;
  final Result<void> r = await ref
      .read(classDayRepositoryProvider)
      .setDayOverride(
        profileId: profileId,
        day: view.day,
        type: DayOverrideType.closed,
        note: note,
      );
  if (!context.mounted) return;
  r.fold(
    onSuccess: (_) => AppSnackBar.showSuccess(
      context,
      '${dayShort(view.day)} تعطیل ثبت شد؛ برای این روز غیبتی حساب نمی‌شود.',
    ),
    onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
  );
}

Future<void> confirmExtraSession(
  BuildContext context,
  WidgetRef ref, {
  required int profileId,
  required String profileName,
  required DayView view,
}) async {
  final bool ok = await showConfirmDialog(
    context,
    title: 'جلسه فوق‌العاده',
    message:
        '${dayTitle(view.day)} برای پروفایل «$profileName» جلسه فوق‌العاده ثبت می‌شود. '
        'این روز جزو جلسات برگزارشده حساب می‌شود و اعضایی که کارت نزده‌اند غایب می‌شوند.',
    confirmLabel: 'ثبت جلسه',
  );
  if (!ok || !context.mounted) return;
  final Result<void> r = await ref
      .read(classDayRepositoryProvider)
      .setDayOverride(
        profileId: profileId,
        day: view.day,
        type: DayOverrideType.extraSession,
      );
  if (!context.mounted) return;
  r.fold(
    onSuccess: (_) => AppSnackBar.showSuccess(
      context,
      '${dayShort(view.day)} جلسه فوق‌العاده ثبت شد.',
    ),
    onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
  );
}

Future<void> confirmUndoOverride(
  BuildContext context,
  WidgetRef ref, {
  required int profileId,
  required String profileName,
  required DayView view,
}) async {
  final String what = view.override?.type == DayOverrideType.closed
      ? 'تعطیلی'
      : 'جلسه فوق‌العاده';
  final bool ok = await showConfirmDialog(
    context,
    title: 'لغو $what',
    message:
        '$what ${dayTitle(view.day)} برای پروفایل «$profileName» لغو می‌شود و این روز طبق برنامه کلاس حساب می‌شود.',
    confirmLabel: 'لغو $what',
  );
  if (!ok || !context.mounted) return;
  final Result<void> r = await ref
      .read(classDayRepositoryProvider)
      .clearDayOverride(profileId: profileId, day: view.day);
  if (!context.mounted) return;
  r.fold(
    onSuccess: (_) => AppSnackBar.showSuccess(
      context,
      '$what ${dayShort(view.day)} لغو شد؛ روز طبق برنامه کلاس محاسبه می‌شود.',
    ),
    onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
  );
}

/// Asks for a required reason. Returns `null` when cancelled.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (BuildContext ctx) => _ReasonDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      destructive: destructive,
    ),
  );
}

Future<void> manualPresence(
  BuildContext context,
  WidgetRef ref, {
  required int profileId,
  required DayView view,
  required MemberDay row,
}) async {
  final String? reason = await askReason(
    context,
    title: 'ثبت حضور دستی',
    message:
        'حضور «${row.member.fullName}» برای ${dayTitle(view.day)} بدون کارت ثبت می‌شود.',
    confirmLabel: 'ثبت حضور',
  );
  if (reason == null || !context.mounted) return;
  final Result<int> r = await ref
      .read(classDayRepositoryProvider)
      .addManualPresence(
        profileId: profileId,
        userId: row.member.userId,
        day: view.day,
        reason: reason,
      );
  if (!context.mounted) return;
  r.fold(
    onSuccess: (_) => AppSnackBar.showSuccess(
      context,
      'حضور ${row.member.fullName} برای ${dayShort(view.day)} ثبت شد.',
    ),
    onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
  );
}

Future<void> removePresence(
  BuildContext context,
  WidgetRef ref, {
  required DayView view,
  required MemberDay row,
}) async {
  final PresenceRecord? p = row.presence;
  if (p == null) return;
  final String? reason = await askReason(
    context,
    title: 'حذف حضور',
    message:
        'حضور «${row.member.fullName}» در ${dayTitle(view.day)} حذف می‌شود. '
        'اگر این روز جلسه باشد، او غایب حساب می‌شود. مشخصات حضور در گزارش تغییرات می‌ماند.',
    confirmLabel: 'حذف حضور',
    destructive: true,
  );
  if (reason == null || !context.mounted) return;
  final Result<void> r = await ref
      .read(classDayRepositoryProvider)
      .removePresence(recordId: p.id, reason: reason);
  if (!context.mounted) return;
  r.fold(
    onSuccess: (_) => AppSnackBar.showSuccess(
      context,
      'حضور ${row.member.fullName} در ${dayShort(view.day)} حذف شد.',
    ),
    onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
  );
}

/// Returns the (possibly empty) note when confirmed, `null` when cancelled.
/// Owns its controller so it outlives the closing animation.
class _CloseDaySheet extends StatefulWidget {
  const _CloseDaySheet({required this.view, required this.profileName});

  final DayView view;
  final String profileName;

  @override
  State<_CloseDaySheet> createState() => _CloseDaySheetState();
}

class _CloseDaySheetState extends State<_CloseDaySheet> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int taps = widget.view.presentCount;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'باشگاه تعطیل بود',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Text('تاریخ: ${dayTitle(widget.view.day)}'),
          Text('پروفایل: ${widget.profileName}'),
          Text(PersianFormat.digits('حضورهای ثبت‌شده این روز: $taps نفر')),
          const SizedBox(height: 12),
          const Text(
            'نتیجه: برای این روز به هیچ‌کس غیبت ثبت نمی‌شود و این روز جزو جلسات برگزارشده حساب نمی‌شود.',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          if (taps > 0) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              PersianFormat.digits(
                'حضور $taps نفر پاک نمی‌شود؛ با برچسب «خارج از جلسه» نگه داشته می‌شود و در درصد حضور حساب نمی‌شود. '
                'اگر نمی‌خواهید، انصراف بزنید.',
              ),
              style: const TextStyle(color: AppColors.warning),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 200,
            buildCounter: persianCounter,
            decoration: const InputDecoration(
              labelText: 'علت (اختیاری)',
              hintText: 'مثلاً تعطیل رسمی، مسابقه، تعمیرات',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('انصراف'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.warning,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.of(context).pop(_note.text),
                  child: const Text('تعطیل اعلام شود'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.destructive,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final bool destructive;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final TextEditingController _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(widget.message),
            const SizedBox(height: 12),
            TextField(
              controller: _c,
              autofocus: true,
              maxLength: 200,
              buildCounter: persianCounter,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'علت *'),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('انصراف'),
        ),
        FilledButton(
          style: widget.destructive
              ? FilledButton.styleFrom(
                  backgroundColor: AppColors.error,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: _c.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_c.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
