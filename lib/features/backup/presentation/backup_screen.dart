import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../domain/backup_entity.dart';
import 'backup_providers.dart';

/// Offline JSON backup and transactional restore management screen.
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '${PersianFormat.digits(bytes)} بایت';
    final double kb = bytes / 1024;
    if (kb < 1024) {
      return '${PersianFormat.digits(kb.toStringAsFixed(1))} کیلوبایت';
    }
    final double mb = kb / 1024;
    return '${PersianFormat.digits(mb.toStringAsFixed(2))} مگابایت';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<BackupFileInfo>> backupsAsync = ref.watch(
      backupsListProvider,
    );
    final AsyncValue<void> actionState = ref.watch(backupActionsProvider);
    final bool isBusy = actionState.isLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('پشتیبان‌گیری و بازیابی')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Row(
                        children: <Widget>[
                          Icon(Icons.shield_outlined, color: AppColors.primary),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'نسخه پشتیبان جامع JSON',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'همه پروفایل‌ها، کاربران، کارت‌ها، رکوردهای حضور و تنظیمات در یک فایل JSON ذخیره می‌شوند. صحت ساختار، checksum و ارتباط داده‌ها پیش از بازیابی بررسی می‌شود.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: isBusy
                            ? null
                            : () => _createBackup(context, ref),
                        icon: isBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.backup_outlined),
                        label: const Text('تهیه نسخه پشتیبان جدید'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: isBusy
                            ? null
                            : () => _pickBackup(context, ref),
                        icon: const Icon(Icons.file_open_outlined),
                        label: const Text('بازیابی از فایل روی دستگاه'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'نسخه‌های پشتیبان ذخیره‌شده',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: backupsAsync.when(
                data: (List<BackupFileInfo> backups) {
                  if (backups.isEmpty) {
                    return const EmptyStateView(
                      icon: Icons.folder_copy_outlined,
                      title: 'هنوز نسخه پشتیبانی ساخته نشده است',
                      subtitle:
                          'برای جلوگیری از از دست رفتن اطلاعات، به صورت دوره‌ای نسخه پشتیبان تهیه کنید.',
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: backups.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (BuildContext context, int index) {
                      final BackupFileInfo item = backups[index];
                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          leading: const Icon(
                            Icons.storage_rounded,
                            color: AppColors.secondary,
                          ),
                          title: Text(
                            '${PersianFormat.shortJalaliDate(item.createdAt)} • ${PersianFormat.timeHm(item.createdAt)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${item.fileName}\nحجم: ${_formatBytes(item.sizeBytes)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                tooltip: 'اشتراک‌گذاری',
                                icon: const Icon(Icons.share_outlined),
                                onPressed: isBusy
                                    ? null
                                    : () =>
                                          _shareBackup(context, ref, item.path),
                              ),
                              IconButton(
                                tooltip: 'بازیابی این نسخه',
                                icon: const Icon(
                                  Icons.restore_rounded,
                                  color: AppColors.warning,
                                ),
                                onPressed: isBusy
                                    ? null
                                    : () => _restoreBackup(context, ref, item),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (Object err, _) => EmptyStateView(
                  icon: Icons.error_outline,
                  iconColor: AppColors.error,
                  title: 'خطا در خواندن نسخه‌های پشتیبان',
                  subtitle: err.toString(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createBackup(BuildContext context, WidgetRef ref) async {
    final Result<BackupFileInfo> result = await ref
        .read(backupActionsProvider.notifier)
        .createBackup();
    if (!context.mounted) return;
    result.fold(
      onSuccess: (BackupFileInfo info) => AppSnackBar.showSuccess(
        context,
        'نسخه پشتیبان با موفقیت ایجاد و تایید شد (${info.fileName}).',
      ),
      onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
    );
  }

  Future<void> _shareBackup(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async {
    final Result<void> result = await ref
        .read(backupActionsProvider.notifier)
        .shareBackup(path);
    if (!context.mounted) return;
    result.onFailure((Failure f) => AppSnackBar.showError(context, f.message));
  }

  Future<void> _restoreBackup(
    BuildContext context,
    WidgetRef ref,
    BackupFileInfo info,
  ) async {
    await _confirmAndRestore(
      context,
      ref,
      path: info.path,
      message:
          'پایگاه داده فعلی با نسخه تاریخ ${PersianFormat.shortJalaliDate(info.createdAt)} جایگزین می‌شود. تمام داده‌های فعلی پاک خواهند شد. آیا مطمئن هستید؟\n\nپیش از بازیابی یک نسخه ایمنی از اطلاعات فعلی ذخیره خواهد شد.',
    );
  }

  Future<void> _pickBackup(BuildContext context, WidgetRef ref) async {
    final List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['json'],
        dialogTitle: 'انتخاب فایل پشتیبان JSON',
      );
    } catch (_) {
      if (context.mounted) {
        AppSnackBar.showError(context, 'انتخاب فایل پشتیبان انجام نشد.');
      }
      return;
    }
    if (!context.mounted || picked.isEmpty) return;
    if (picked.length != 1) {
      AppSnackBar.showWarning(context, 'فقط یک فایل پشتیبان انتخاب کنید.');
      return;
    }

    final PlatformFile file = picked.single;
    // Android may hand back a content:// URI with no file path. Then the
    // bytes are copied to a private cache file, removed when we are done.
    File? tempCopy;
    String? path = file.path;
    try {
      if (path == null) {
        final Directory cache = await getTemporaryDirectory();
        tempCopy = File(
          '${cache.path}/restore_${DateTime.now().microsecondsSinceEpoch}.json',
        );
        await tempCopy.writeAsBytes(await file.readAsBytes(), flush: true);
        path = tempCopy.path;
      }
    } catch (_) {
      if (context.mounted) {
        AppSnackBar.showError(context, 'دسترسی به فایل انتخاب‌شده ممکن نیست.');
      }
      await _deleteQuietly(tempCopy);
      return;
    }
    if (!context.mounted) {
      await _deleteQuietly(tempCopy);
      return;
    }
    try {
      await _verifyAndRestore(context, ref, path: path, fileName: file.name);
    } finally {
      await _deleteQuietly(tempCopy);
    }
  }

  static Future<void> _deleteQuietly(File? f) async {
    try {
      if (f != null && f.existsSync()) await f.delete();
    } catch (_) {}
  }

  Future<void> _verifyAndRestore(
    BuildContext context,
    WidgetRef ref, {
    required String path,
    required String fileName,
  }) async {
    final Result<bool> verified = await ref
        .read(backupActionsProvider.notifier)
        .verifyBackup(path);
    if (!context.mounted) return;
    if (verified.isFailure) {
      AppSnackBar.showError(
        context,
        verified.failureOrNull?.message ?? 'بررسی فایل پشتیبان انجام نشد.',
      );
      return;
    }
    if (verified.valueOrNull != true) {
      AppSnackBar.showError(
        context,
        'فایل پشتیبان معتبر نیست یا محتوای آن تغییر کرده است.',
      );
      return;
    }

    await _confirmAndRestore(
      context,
      ref,
      path: path,
      message:
          'فایل «$fileName» بازیابی خواهد شد. تمام داده‌های فعلی پاک خواهند شد. آیا مطمئن هستید؟\n\nپیش از بازیابی یک نسخه ایمنی از اطلاعات فعلی ذخیره خواهد شد.',
    );
  }

  Future<void> _confirmAndRestore(
    BuildContext context,
    WidgetRef ref, {
    required String path,
    required String message,
  }) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'بازیابی نسخه پشتیبان',
      message: message,
      confirmLabel: 'بازیابی',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final Result<void> result = await ref
        .read(backupActionsProvider.notifier)
        .restoreBackup(path);
    if (!context.mounted) return;
    result.fold(
      onSuccess: (_) => AppSnackBar.showSuccess(
        context,
        'بازیابی با موفقیت انجام شد و اطلاعات برنامه تازه شد.',
      ),
      onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
    );
  }
}
