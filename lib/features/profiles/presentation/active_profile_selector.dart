import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/app_widgets.dart';
import '../domain/profile_entity.dart';
import 'profiles_providers.dart';

/// Shared active-profile switcher for profile-scoped screens.
class ActiveProfileSelector extends ConsumerWidget {
  const ActiveProfileSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ProfileEntity>> profilesAsync = ref.watch(
      profilesProvider,
    );
    final AsyncValue<ProfileEntity?> activeAsync = ref.watch(
      activeProfileProvider,
    );
    final bool isSaving = ref.watch(profileActionsProvider).isLoading;
    final List<ProfileEntity> activeProfiles =
        profilesAsync.value
            ?.where((ProfileEntity profile) => profile.isActive)
            .toList(growable: false) ??
        const <ProfileEntity>[];
    final int? activeId = activeAsync.value?.id;
    final String title = activeAsync.when(
      data: (ProfileEntity? profile) => profile?.name ?? 'پروفایل فعالی نیست',
      loading: () => 'در حال بارگذاری پروفایل‌ها...',
      error: (Object error, StackTrace stackTrace) =>
          'خطا در بارگذاری پروفایل فعال',
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: <Widget>[
            const AppIconBadge(
              icon: Icons.account_tree_outlined,
              size: 42,
              iconSize: 21,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'پروفایل فعال',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            if (isSaving)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            else
              PopupMenuButton<int>(
                tooltip: 'تغییر پروفایل فعال',
                icon: const Icon(Icons.swap_horiz_rounded),
                enabled: activeProfiles.isNotEmpty && activeId != null,
                onSelected: (int profileId) =>
                    _selectProfile(context, ref, profileId),
                itemBuilder: (BuildContext context) => activeProfiles
                    .map(
                      (ProfileEntity profile) => PopupMenuItem<int>(
                        value: profile.id,
                        child: Row(
                          children: <Widget>[
                            Icon(
                              profile.id == activeId
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(profile.name)),
                          ],
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectProfile(
    BuildContext context,
    WidgetRef ref,
    int profileId,
  ) async {
    final Result<void> result = await ref
        .read(profileActionsProvider.notifier)
        .selectProfile(profileId);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) =>
          AppSnackBar.showSuccess(context, 'پروفایل فعال تغییر کرد.'),
      onFailure: (Failure failure) =>
          AppSnackBar.showError(context, failure.message),
    );
  }
}
