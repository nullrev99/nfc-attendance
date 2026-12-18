import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/user_message.dart';
import '../../../core/errors/result.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/card_uid.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/app_widgets.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../attendance/domain/attendance_entity.dart';
import '../domain/user_entity.dart';
import 'member_month_card.dart';
import 'users_providers.dart';

/// Displays a user's profile, assigned NFC cards, and management actions.
class UserDetailScreen extends ConsumerWidget {
  const UserDetailScreen({super.key, required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<UserWithCards?> detailAsync = ref.watch(
      userDetailProvider(userId),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('جزئیات کاربر'),
        actions: <Widget>[
          IconButton(
            tooltip: 'ویرایش',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push(AppRoutes.userEdit(userId)),
          ),
          IconButton(
            tooltip: 'غیرفعال‌سازی کاربر',
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.error,
            ),
            onPressed: () => _deactivateUser(context, ref),
          ),
        ],
      ),
      body: detailAsync.when(
        data: (UserWithCards? item) {
          if (item == null) {
            return const EmptyStateView(
              icon: Icons.person_off_outlined,
              title: 'کاربر یافت نشد',
            );
          }

          final UserEntity user = item.user;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        gradient: AppColors.mintGradient,
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 58,
                            height: 58,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient: AppColors.brandGradient,
                              shape: BoxShape.circle,
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.25,
                                  ),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Text(
                              user.fullName.isNotEmpty ? user.fullName[0] : '؟',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  user.fullName,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${user.ageGroup} • ${user.sport}',
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (!user.isActive) ...<Widget>[
                                  const SizedBox(height: 6),
                                  const AppStatusPill(
                                    label: 'غیرفعال',
                                    color: AppColors.textSecondary,
                                    dense: true,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Divider(height: 1),
                          _InfoRow(
                            label: 'تاریخ ثبت‌نام',
                            value: PersianFormat.shortJalaliDate(
                              user.createdAt,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (user.isActive)
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    _recordManualCheckIn(context, ref),
                                icon: const Icon(Icons.how_to_reg_rounded),
                                label: const Text('ثبت حضور دستی امروز'),
                              ),
                            )
                          else
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: () => _reactivateUser(context, ref),
                                icon: const Icon(
                                  Icons.restore_from_trash_rounded,
                                ),
                                label: const Text('فعال‌سازی مجدد کاربر'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              MemberMonthCard(profileId: user.profileId, userId: user.id),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'کارت‌های NFC متصل',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _scanAndAssignCard(context, ref),
                    icon: const Icon(Icons.nfc_rounded, size: 18),
                    label: const Text('افزودن کارت'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (item.cards.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'هنوز کارتی به این کاربر متصل نشده است.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              else
                ...item.cards.map(
                  (NfcCardEntity card) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        leading: Icon(
                          Icons.credit_card_rounded,
                          color: card.isActive
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                        title: Text(
                          CardUid.format(card.uid),
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                        subtitle: Text(
                          card.isActive ? 'فعال' : 'غیرفعال شده',
                          style: TextStyle(
                            color: card.isActive
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        ),
                        trailing: card.isActive
                            ? IconButton(
                                tooltip: 'حذف / غیرفعال کردن کارت',
                                icon: const Icon(
                                  Icons.link_off_rounded,
                                  color: AppColors.error,
                                ),
                                onPressed: () =>
                                    _deactivateCard(context, ref, card),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 22),
              Text(
                'تاریخچه حضور اخیر',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              _UserAttendanceHistorySection(userId: userId),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object err, StackTrace st) => EmptyStateView(
          icon: Icons.error_outline,
          iconColor: AppColors.error,
          title: 'خطا در بارگذاری اطلاعات',
          subtitle: userMessageOf(err),
        ),
      ),
    );
  }

  Future<void> _scanAndAssignCard(BuildContext context, WidgetRef ref) async {
    final String? scannedUid = await context.push<String>(
      '${AppRoutes.scanner}?mode=readUid',
    );
    if (scannedUid == null || !context.mounted) return;

    final Result<NfcCardEntity> result = await ref
        .read(userActionsProvider.notifier)
        .assignCard(userId: userId, rawUid: scannedUid);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) =>
          AppSnackBar.showSuccess(context, 'کارت با موفقیت به کاربر متصل شد.'),
      onFailure: (f) => AppSnackBar.showError(context, f.message),
    );
  }

  Future<void> _deactivateCard(
    BuildContext context,
    WidgetRef ref,
    NfcCardEntity card,
  ) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'غیرفعال کردن کارت',
      message:
          'آیا از غیرفعال کردن کارت ${CardUid.format(card.uid)} مطمئن هستید؟',
      confirmLabel: 'غیرفعال کن',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final Result<void> result = await ref
        .read(userActionsProvider.notifier)
        .deactivateCard(card.id);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) => AppSnackBar.showSuccess(context, 'کارت غیرفعال شد.'),
      onFailure: (f) => AppSnackBar.showError(context, f.message),
    );
  }

  Future<void> _recordManualCheckIn(BuildContext context, WidgetRef ref) async {
    final Result<CheckInOutcome> result = await ref
        .read(userActionsProvider.notifier)
        .recordManualCheckIn(userId);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (CheckInOutcome outcome) {
        switch (outcome) {
          case CheckInSuccess():
            AppSnackBar.showSuccess(context, 'حضور دستی برای امروز ثبت شد.');
          case CheckInAlreadyCheckedIn(:final DateTime previousCheckInTime):
            AppSnackBar.showWarning(
              context,
              'امروز قبلاً در ساعت ${PersianFormat.timeHm(previousCheckInTime)} ثبت شده است.',
            );
          case CheckInProfileMismatch():
            AppSnackBar.showWarning(
              context,
              'این کاربر به پروفایل فعال تعلق ندارد.',
            );
          default:
            AppSnackBar.showWarning(context, 'امکان ثبت حضور وجود ندارد.');
        }
      },
      onFailure: (f) => AppSnackBar.showError(context, f.message),
    );
  }

  Future<void> _reactivateUser(BuildContext context, WidgetRef ref) async {
    final Result<void> result = await ref
        .read(userActionsProvider.notifier)
        .reactivateUser(userId);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) =>
          AppSnackBar.showSuccess(context, 'کاربر دوباره فعال شد.'),
      onFailure: (f) => AppSnackBar.showError(context, f.message),
    );
  }

  Future<void> _deactivateUser(BuildContext context, WidgetRef ref) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'حذف نرم کاربر',
      message:
          'کاربر غیرفعال می‌شود اما سوابق حضور و غیاب قبلی او حفظ خواهد شد. ادامه می‌دهید؟',
      confirmLabel: 'غیرفعال کن',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final Result<void> result = await ref
        .read(userActionsProvider.notifier)
        .deactivateUser(userId);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) {
        AppSnackBar.showSuccess(context, 'کاربر با موفقیت غیرفعال شد.');
        context.pop();
      },
      onFailure: (f) => AppSnackBar.showError(context, f.message),
    );
  }
}

class _UserAttendanceHistorySection extends ConsumerWidget {
  const _UserAttendanceHistorySection({required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<AttendanceRecordEntity>> historyAsync = ref.watch(
      userAttendanceHistoryProvider(userId),
    );

    return historyAsync.when(
      data: (List<AttendanceRecordEntity> records) {
        if (records.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'هنوز هیچ سابقه حضوری برای این کاربر ثبت نشده است.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          );
        }

        return Card(
          child: Column(
            children: records
                .take(15)
                .map(
                  (AttendanceRecordEntity r) => ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.event_available_rounded,
                      color: AppColors.success,
                      size: 20,
                    ),
                    title: Text(PersianFormat.fullJalaliDate(r.checkInTime)),
                    trailing: Text(
                      PersianFormat.timeHm(r.checkInTime),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object err, _) => Text(err.toString()),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(label, style: const TextStyle(color: AppColors.textSecondary)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
      ],
    );
  }
}
