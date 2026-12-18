import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/user_message.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../domain/profile_entity.dart';
import 'profiles_providers.dart';
import '../../../shared/widgets/persian_counter.dart';

/// Manage isolated profiles and switch the active attendance context.
class ProfilesScreen extends ConsumerWidget {
  const ProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ProfileEntity>> profilesAsync = ref.watch(
      profilesProvider,
    );
    final int? activeId = ref.watch(activeProfileProvider).value?.id;
    final bool isSaving = ref.watch(profileActionsProvider).isLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('مدیریت پروفایل‌ها')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isSaving ? null : () => _openForm(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('پروفایل جدید'),
      ),
      body: SafeArea(
        child: profilesAsync.when(
          data: (List<ProfileEntity> profiles) {
            if (profiles.isEmpty) {
              return EmptyStateView(
                icon: Icons.account_tree_outlined,
                title: 'هنوز پروفایلی ثبت نشده است',
                subtitle: 'برای جدا کردن کاربران و سوابق، پروفایل جدید بسازید.',
                actionLabel: 'ساخت پروفایل',
                onAction: () => _openForm(context, ref),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: profiles.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (BuildContext context, int index) {
                return _ProfileTile(
                  profile: profiles[index],
                  isSelected: profiles[index].id == activeId,
                  enabled: !isSaving,
                  onToggle: (bool value) =>
                      _setActive(context, ref, profiles[index], value),
                  onEdit: () =>
                      _openForm(context, ref, profile: profiles[index]),
                  onDelete: () => _delete(context, ref, profiles[index]),
                );
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace stackTrace) => EmptyStateView(
            icon: Icons.error_outline,
            iconColor: AppColors.error,
            title: 'خطا در دریافت پروفایل‌ها',
            subtitle: userMessageOf(error),
            actionLabel: 'تلاش مجدد',
            onAction: () => ref.invalidate(profilesProvider),
          ),
        ),
      ),
    );
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    ProfileEntity? profile,
  }) async {
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _ProfileFormDialog(initialName: profile?.name),
    );
    if (name == null || !context.mounted) return;

    final Result<void> result = profile == null
        ? await ref.read(profileActionsProvider.notifier).createProfile(name)
        : await ref
              .read(profileActionsProvider.notifier)
              .renameProfile(profileId: profile.id, name: name);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) => AppSnackBar.showSuccess(
        context,
        profile == null ? 'پروفایل جدید ساخته شد.' : 'نام پروفایل تغییر کرد.',
      ),
      onFailure: (Failure failure) =>
          AppSnackBar.showError(context, failure.message),
    );
  }

  Future<void> _setActive(
    BuildContext context,
    WidgetRef ref,
    ProfileEntity profile,
    bool isActive,
  ) async {
    final Result<void> result = await ref
        .read(profileActionsProvider.notifier)
        .setProfileActive(profileId: profile.id, isActive: isActive);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) => AppSnackBar.showSuccess(
        context,
        isActive
            ? 'پروفایل فعال شد.'
            : 'پروفایل غیرفعال شد؛ در صورت نیاز پروفایل فعال جایگزین شد.',
      ),
      onFailure: (Failure failure) =>
          AppSnackBar.showError(context, failure.message),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    ProfileEntity profile,
  ) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'حذف پروفایل ${profile.name}',
      message:
          'این عملیات قابل بازگشت نیست. همه کاربران، کارت‌های NFC و سوابق حضور و غیاب این پروفایل برای همیشه حذف می‌شوند. ادامه می‌دهید؟',
      confirmLabel: 'حذف کامل پروفایل',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final Result<void> result = await ref
        .read(profileActionsProvider.notifier)
        .deleteProfile(profile.id);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) => AppSnackBar.showSuccess(
        context,
        'پروفایل و تمام داده‌های مرتبط با آن حذف شد.',
      ),
      onFailure: (Failure failure) =>
          AppSnackBar.showError(context, failure.message),
    );
  }
}

enum _ProfileTileAction { edit, delete }

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.profile,
    required this.isSelected,
    required this.enabled,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final ProfileEntity profile;
  final bool isSelected;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final String status = !profile.isActive
        ? 'غیرفعال'
        : isSelected
        ? 'فعال • انتخاب‌شده'
        : 'فعال';

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: <Widget>[
            CircleAvatar(
              backgroundColor: profile.isActive
                  ? AppColors.primaryContainer
                  : AppColors.surfaceElevated,
              foregroundColor: profile.isActive
                  ? AppColors.primary
                  : AppColors.textSecondary,
              child: const Icon(Icons.account_tree_outlined),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    status,
                    style: TextStyle(
                      fontSize: 12,
                      color: profile.isActive
                          ? AppColors.success
                          : AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: profile.isActive,
              onChanged: enabled ? onToggle : null,
            ),
            PopupMenuButton<_ProfileTileAction>(
              enabled: enabled,
              tooltip: 'عملیات پروفایل',
              onSelected: (_ProfileTileAction action) {
                switch (action) {
                  case _ProfileTileAction.edit:
                    onEdit();
                  case _ProfileTileAction.delete:
                    onDelete();
                }
              },
              itemBuilder: (BuildContext context) =>
                  const <PopupMenuEntry<_ProfileTileAction>>[
                    PopupMenuItem<_ProfileTileAction>(
                      value: _ProfileTileAction.edit,
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('ویرایش نام'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem<_ProfileTileAction>(
                      value: _ProfileTileAction.delete,
                      child: ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: AppColors.error,
                        ),
                        title: Text('حذف پروفایل'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileFormDialog extends StatefulWidget {
  const _ProfileFormDialog({this.initialName});

  final String? initialName;

  @override
  State<_ProfileFormDialog> createState() => _ProfileFormDialogState();
}

class _ProfileFormDialogState extends State<_ProfileFormDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isEditing = widget.initialName != null;
    return AlertDialog(
      title: Text(isEditing ? 'ویرایش پروفایل' : 'پروفایل جدید'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          maxLength: AppConstants.maxProfileNameLength,
          buildCounter: persianCounter,
          decoration: const InputDecoration(
            labelText: 'نام پروفایل *',
            hintText: 'مثلاً شعبه شمال تهران',
          ),
          validator: (String? value) {
            if (value == null || value.trim().isEmpty) {
              return 'نام پروفایل الزامی است.';
            }
            if (value.trim().length > AppConstants.maxProfileNameLength) {
              return 'نام پروفایل بیش از حد طولانی است.';
            }
            return null;
          },
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isEditing ? 'ذخیره' : 'ساخت پروفایل'),
        ),
      ],
    );
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_controller.text.trim());
  }
}
