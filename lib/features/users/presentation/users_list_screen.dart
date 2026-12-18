import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/animated_entrance.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/app_widgets.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../attendance/domain/attendance_entity.dart';
import '../../profiles/presentation/active_profile_selector.dart';
import '../domain/user_entity.dart';
import 'users_providers.dart';

/// Searchable list of active users with live 300ms debounced filtering.
class UsersListScreen extends ConsumerStatefulWidget {
  const UsersListScreen({super.key});

  @override
  ConsumerState<UsersListScreen> createState() => _UsersListScreenState();
}

class _UsersListScreenState extends ConsumerState<UsersListScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(AppConstants.searchDebounce, () {
      if (mounted) {
        ref.read(usersSearchQueryProvider.notifier).state = value;
      }
    });
  }

  Future<void> _recordManualCheckIn(
    BuildContext context,
    UserWithCards item,
  ) async {
    if (!item.user.isActive) {
      AppSnackBar.showWarning(context, 'کاربر غیرفعال اجازه ثبت حضور ندارد.');
      return;
    }
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'ثبت حضور دستی',
      message: 'حضور امروز برای «${item.user.fullName}» به صورت دستی ثبت شود؟',
      confirmLabel: 'ثبت حضور',
    );
    if (!confirmed || !context.mounted) return;

    final Result<CheckInOutcome> result = await ref
        .read(userActionsProvider.notifier)
        .recordManualCheckIn(item.user.id);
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
      onFailure: (Failure failure) =>
          AppSnackBar.showError(context, failure.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<UserWithCards>> usersAsync = ref.watch(
      usersListProvider,
    );
    final bool includeInactive = ref.watch(usersIncludeInactiveProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('لیست کاربران'),
        actions: <Widget>[
          FilterChip(
            label: const Text('غیرفعال‌ها'),
            selected: includeInactive,
            onSelected: (bool v) {
              ref.read(usersIncludeInactiveProvider.notifier).state = v;
            },
          ),
          const SizedBox(width: 12),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.userNew),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('افزودن کاربر'),
      ),
      body: Column(
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: ActiveProfileSelector(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'جستجو بر اساس نام، رشته یا رده سنی...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                          setState(() {});
                        },
                      )
                    : null,
              ),
            ),
          ),
          if (usersAsync.value != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.people_alt_outlined,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${PersianFormat.digits(usersAsync.value!.length)} کاربر نمایش داده می‌شود',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            const SizedBox(height: 8),
          Expanded(
            child: usersAsync.when(
              data: (List<UserWithCards> users) {
                if (users.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.people_outline_rounded,
                    title: 'کاربری یافت نشد',
                    subtitle: _searchController.text.isEmpty
                        ? 'برای شروع، اولین کاربر را با دکمه پایین اضافه کنید.'
                        : 'عبارت جستجو را تغییر دهید.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                  itemCount: users.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (BuildContext context, int index) {
                    final UserWithCards item = users[index];
                    final int delayMs = (index * 30).clamp(0, 210);
                    return AnimatedEntrance(
                      key: ValueKey<int>(item.user.id),
                      delay: Duration(milliseconds: delayMs),
                      duration: const Duration(milliseconds: 360),
                      offsetY: 10,
                      child: _UserListTile(
                        item: item,
                        onTap: () =>
                            context.push(AppRoutes.userDetail(item.user.id)),
                        onLongPress: () => _recordManualCheckIn(context, item),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (Object err, StackTrace st) => EmptyStateView(
                icon: Icons.error_outline,
                iconColor: AppColors.error,
                title: 'خطا در دریافت لیست کاربران',
                subtitle: err.toString(),
                actionLabel: 'تلاش مجدد',
                onAction: () => ref.invalidate(usersListProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserListTile extends StatelessWidget {
  const _UserListTile({
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });

  final UserWithCards item;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final UserEntity user = item.user;
    final int activeCards = item.activeCardCount;
    final Color avatarColor = user.isActive
        ? AppColors.primary
        : AppColors.textSecondary;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: <Color>[
                avatarColor.withValues(alpha: 0.18),
                avatarColor.withValues(alpha: 0.06),
              ],
            ),
            shape: BoxShape.circle,
            border: Border.all(color: avatarColor.withValues(alpha: 0.22)),
          ),
          child: Text(
            user.fullName.isNotEmpty ? user.fullName[0] : '؟',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 17,
              color: avatarColor,
            ),
          ),
        ),
        title: Row(
          children: <Widget>[
            Flexible(
              child: Text(
                user.fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
            ),
            if (!user.isActive) ...<Widget>[
              const SizedBox(width: 6),
              const AppStatusPill(
                label: 'غیرفعال',
                color: AppColors.textSecondary,
                dense: true,
              ),
            ],
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            <String>[
              if (user.ageGroup.trim().isNotEmpty) user.ageGroup,
              if (user.sport.trim().isNotEmpty) user.sport,
            ].join(' • '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: activeCards > 0
                ? AppColors.primary.withValues(alpha: 0.11)
                : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: activeCards > 0
                  ? AppColors.primary.withValues(alpha: 0.18)
                  : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.credit_card_rounded,
                size: 16,
                color: activeCards > 0
                    ? AppColors.primary
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                PersianFormat.digits(activeCards),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: activeCards > 0
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
