import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../shared/widgets/app_widgets.dart';
import '../../attendance/presentation/dashboard_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../license/domain/license_models.dart';
import '../../license/presentation/license_providers.dart';
import '../domain/app_settings_entity.dart';
import '../../schedule/presentation/today_class_card.dart';
import 'settings_providers.dart';

/// Runtime settings screen for organization name and monthly session count.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _orgController = TextEditingController();

  @override
  void dispose() {
    _orgController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<AppSettingsEntity> settingsAsync = ref.watch(
      appSettingsStreamProvider,
    );
    final AsyncValue<void> saveState = ref.watch(settingsActionsProvider);
    final LicenseState license = ref.watch(licenseControllerProvider);
    final AppSettingsEntity settings =
        settingsAsync.value ?? AppSettingsEntity.defaults;

    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            const _SectionTitle('مشخصات مجموعه'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(
                  Icons.business_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('نام سازمان / مجموعه ورزشی'),
                subtitle: Text(
                  settings.organizationName.trim().isEmpty
                      ? 'نام سازمان را وارد کنید'
                      : settings.organizationName,
                ),
                trailing: saveState.isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : const Icon(Icons.edit_outlined),
                onTap: saveState.isLoading
                    ? null
                    : () => _editOrganization(settings.organizationName),
              ),
            ),
            const SizedBox(height: 28),
            const _SectionTitle('برنامه کلاس و حضور و غیاب'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: const Icon(
                      Icons.event_note_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text('برنامه کلاس'),
                    subtitle: const Text(
                      'روزهای کلاس، تعداد جلسات و سربرگ فرم ماهانه پروفایل فعال',
                    ),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => context.push(ScheduleRoutes.schedule),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  ListTile(
                    leading: const Icon(
                      Icons.calendar_month_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text('روزهای کلاس و اصلاح'),
                    subtitle: const Text(
                      'اعلام تعطیلی، جلسه فوق‌العاده و ثبت حضور دستی برای هر روز',
                    ),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => context.push(ScheduleRoutes.days),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  ListTile(
                    leading: const Icon(
                      Icons.fact_check_outlined,
                      color: AppColors.primary,
                    ),
                    title: const Text('گزارش تغییرات'),
                    subtitle: const Text(
                      'همه تعطیلی‌ها، ثبت‌های دستی و تغییرات برنامه',
                    ),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => context.push(ScheduleRoutes.auditLog),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            const _SectionTitle('لایسنس و امنیت'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Icon(
                  license.isOwner
                      ? Icons.admin_panel_settings_outlined
                      : Icons.verified_user_outlined,
                  color: AppColors.primary,
                ),
                title: Text(_licenseTitle(license)),
                subtitle: Text(_licenseSubtitle(license)),
                trailing: license.isOwner
                    ? const Icon(Icons.chevron_left_rounded)
                    : null,
                onTap: license.isOwner
                    ? () => context.push(AppRoutes.ownerPanel)
                    : null,
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('پروفایل‌ها و شعب'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(
                  Icons.account_tree_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('مدیریت پروفایل‌ها'),
                subtitle: const Text(
                  'ساخت، ویرایش، فعال‌سازی و حذف پروفایل‌های مستقل',
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => context.push(AppRoutes.profiles),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('پشتیبان‌گیری و داده'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(
                  Icons.backup_outlined,
                  color: AppColors.secondary,
                ),
                title: const Text('پشتیبان‌گیری و بازیابی'),
                subtitle: const Text(
                  'تهیه نسخه پشتیبان آفلاین، بررسی سلامت و بازیابی پایگاه داده',
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => context.push(AppRoutes.backup),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('امنیت'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: const Icon(
                      Icons.password_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text('تغییر رمز ورود'),
                    subtitle: const Text('رمز ورود به برنامه را عوض کنید'),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => context.push(AppRoutes.changePin),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  ListTile(
                    leading: const Icon(
                      Icons.lock_outline_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text('قفل کردن برنامه'),
                    subtitle: const Text(
                      'برنامه بعد از ۳۰ ثانیه خارج شدن هم خودکار قفل می‌شود',
                    ),
                    onTap: () =>
                        ref.read(authControllerProvider.notifier).lock(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('درباره برنامه'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    height: 4,
                    decoration: const BoxDecoration(
                      gradient: AppColors.brandGradient,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const AppIconBadge(
                          icon: Icons.nfc_rounded,
                          size: 52,
                          iconSize: 27,
                          gradient: true,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Text(
                                AppConstants.appName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text.rich(
                                TextSpan(
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.8,
                                    color: AppColors.textSecondary,
                                  ),
                                  children: <InlineSpan>[
                                    TextSpan(text: 'طراحی و توسعه: '),
                                    TextSpan(
                                      text: AppConstants.developerName,
                                      style: TextStyle(
                                        color: AppColors.primaryDark,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    TextSpan(text: '\n'),
                                    TextSpan(text: 'پیام‌رسان ایتا: '),
                                    TextSpan(
                                      text: AppConstants.developerEitaaLtr,
                                      style: TextStyle(
                                        color: AppColors.secondaryDark,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'نسخه ${PersianFormat.digits(AppConstants.appVersion)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.offline_pin_outlined, color: AppColors.primary),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'تمامی داده‌های این سامانه به صورت ۱۰۰٪ آفلاین روی حافظه امن دستگاه نگهداری می‌شوند.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editOrganization(String current) async {
    _orgController.text = current;
    final String? next = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        String? error;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setLocalState) {
            return AlertDialog(
              title: const Text('نام سازمان / مجموعه ورزشی'),
              content: TextField(
                controller: _orgController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'نام سازمان / مجموعه ورزشی *',
                  prefixIcon: const Icon(Icons.business_outlined),
                  errorText: error,
                ),
                onSubmitted: (_) {
                  final String value = _orgController.text.trim();
                  if (value.isEmpty) {
                    setLocalState(
                      () => error = 'نام سازمان نمی‌تواند خالی باشد.',
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(value);
                },
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('انصراف'),
                ),
                FilledButton(
                  onPressed: () {
                    final String value = _orgController.text.trim();
                    if (value.isEmpty) {
                      setLocalState(
                        () => error = 'نام سازمان نمی‌تواند خالی باشد.',
                      );
                      return;
                    }
                    Navigator.of(dialogContext).pop(value);
                  },
                  child: const Text('ذخیره'),
                ),
              ],
            );
          },
        );
      },
    );
    if (next == null || !mounted) return;
    final Result<void> result = await ref
        .read(settingsActionsProvider.notifier)
        .saveAll(organizationName: next);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) =>
          AppSnackBar.showSuccess(context, 'تنظیمات با موفقیت ذخیره شد.'),
      onFailure: (Failure failure) =>
          AppSnackBar.showError(context, failure.message),
    );
  }
}

String _licenseTitle(LicenseState license) {
  return switch (license.status) {
    LicenseStatus.owner => 'دسترسی کامل مدیر',
    LicenseStatus.active => 'لایسنس فعال',
    LicenseStatus.expired => 'لایسنس منقضی‌شده',
    LicenseStatus.invalid => 'لایسنس نامعتبر',
    LicenseStatus.checking => 'در حال بررسی لایسنس',
    LicenseStatus.notActivated => 'لایسنس فعال نشده',
  };
}

String _licenseSubtitle(LicenseState license) {
  if (license.isOwner) {
    return 'صدور لایسنس آفلاین و ورود به پنل مدیر';
  }
  final LicenseClaims? claims = license.claims;
  if (claims == null) {
    return license.message ?? 'لایسنس مخصوص همین گوشی';
  }
  final String expiry = claims.expiresAt == null
      ? 'بدون انقضا'
      : 'تا ${PersianFormat.shortJalaliDate(claims.expiresAt!)}';
  return '${claims.customerName} • $expiry';
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return AppSectionHeader(title: text);
  }
}
