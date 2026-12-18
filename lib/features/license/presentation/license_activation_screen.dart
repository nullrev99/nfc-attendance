import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../auth/presentation/auth_scaffold.dart';
import '../domain/license_models.dart';
import 'license_providers.dart';

final class LicenseActivationScreen extends ConsumerStatefulWidget {
  const LicenseActivationScreen({super.key});

  @override
  ConsumerState<LicenseActivationScreen> createState() =>
      _LicenseActivationScreenState();
}

class _LicenseActivationScreenState
    extends ConsumerState<LicenseActivationScreen> {
  final TextEditingController _licenseController = TextEditingController();
  final TextEditingController _enrollmentController = TextEditingController();
  String? _enrollmentCode;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _createEnrollmentCode(),
    );
  }

  @override
  void dispose() {
    _licenseController.dispose();
    _enrollmentController.dispose();
    super.dispose();
  }

  Future<void> _createEnrollmentCode() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final Result<String> result = await ref
        .read(licenseControllerProvider.notifier)
        .createEnrollmentCode();
    if (!mounted) return;
    result.fold(
      onSuccess: (String code) {
        _enrollmentController.text = code;
        setState(() => _enrollmentCode = code);
      },
      onFailure: (Failure failure) {
        setState(() => _message = failure.message);
      },
    );
    setState(() => _busy = false);
  }

  Future<void> _activate() async {
    final String code = _licenseController.text.trim();
    if (code.isEmpty) {
      setState(() => _message = 'کد لایسنس دریافتی را وارد کنید.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    final Result<LicenseClaims> result = await ref
        .read(licenseControllerProvider.notifier)
        .activate(code);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) =>
          AppSnackBar.showSuccess(context, 'لایسنس با موفقیت فعال شد.'),
      onFailure: (Failure failure) {
        setState(() => _message = failure.message);
      },
    );
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final LicenseState license = ref.watch(licenseControllerProvider);
    final String? stateMessage = license.message;

    return AuthScaffold(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const AuthHeader(
              title: 'فعال‌سازی آفلاین',
              subtitle:
                  'این برنامه بدون سرور کار می‌کند. کد ثبت‌دستگاه را برای مدیر بفرستید تا لایسنس مخصوص همین گوشی ساخته شود.',
            ),
            const SizedBox(height: 22),
            if (stateMessage != null)
              _InfoBox(message: stateMessage, isError: true),
            if (_message != null) _InfoBox(message: _message!, isError: true),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(
                          license.device?.hardwareBacked == true
                              ? Icons.verified_user_outlined
                              : Icons.security_outlined,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'شناسه امن این دستگاه',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      license.device?.shortFingerprint ??
                          'در حال آماده‌سازی...',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _enrollmentController,
                      readOnly: true,
                      minLines: 2,
                      maxLines: 5,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 11),
                      decoration: const InputDecoration(
                        labelText: 'کد ثبت‌دستگاه برای مدیر',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy || _enrollmentCode == null
                                ? null
                                : () => _copyEnrollment(),
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            label: const Text('کپی'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy || _enrollmentCode == null
                                ? null
                                : _shareEnrollment,
                            icon: const Icon(Icons.share_outlined, size: 18),
                            label: const Text('ارسال'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _licenseController,
              enabled: !_busy,
              minLines: 3,
              maxLines: 6,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 11),
              decoration: const InputDecoration(
                labelText: 'کد لایسنس دریافتی',
                hintText: 'NFCL1.',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy ? null : _activate,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.lock_open_rounded),
              label: const Text('فعال‌سازی و ورود'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => context.push(AppRoutes.ownerUnlock),
              icon: const Icon(Icons.admin_panel_settings_outlined),
              label: const Text('ورود مدیر با کلید کامل'),
            ),
            const _InfoBox(
              message:
                  'لایسنس فقط روی همین گوشی معتبر است. انتقال آن به دستگاه دیگر یا تغییر کد، دسترسی نمی‌دهد.',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _copyEnrollment() async {
    final String? code = _enrollmentCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    AppSnackBar.showSuccess(context, 'کد ثبت‌دستگاه کپی شد.');
  }

  Future<void> _shareEnrollment() async {
    final String? code = _enrollmentCode;
    if (code == null) return;
    await SharePlus.instance.share(
      ShareParams(text: code, subject: 'کد ثبت‌دستگاه سامانه حضور و غیاب'),
    );
  }
}

final class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (isError ? AppColors.error : AppColors.secondary).withValues(
          alpha: 0.10,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (isError ? AppColors.error : AppColors.secondary).withValues(
            alpha: 0.30,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            size: 19,
            color: isError ? AppColors.error : AppColors.secondary,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, height: 1.7),
            ),
          ),
        ],
      ),
    );
  }
}
