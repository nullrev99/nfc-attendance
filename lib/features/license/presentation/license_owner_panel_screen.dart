import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../domain/license_models.dart';
import 'license_providers.dart';

final class LicenseOwnerPanelScreen extends ConsumerStatefulWidget {
  const LicenseOwnerPanelScreen({super.key});

  @override
  ConsumerState<LicenseOwnerPanelScreen> createState() =>
      _LicenseOwnerPanelScreenState();
}

class _LicenseOwnerPanelScreenState
    extends ConsumerState<LicenseOwnerPanelScreen> {
  final TextEditingController _enrollmentController = TextEditingController();
  final TextEditingController _customerController = TextEditingController();
  final TextEditingController _licenseController = TextEditingController();
  int? _durationDays = 365;
  bool _busy = false;
  String? _message;
  LicenseClaims? _generatedClaims;

  @override
  void dispose() {
    _enrollmentController.dispose();
    _customerController.dispose();
    _licenseController.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final String enrollment = _enrollmentController.text.trim();
    final String customer = _customerController.text.trim();
    if (enrollment.isEmpty || customer.isEmpty) {
      setState(() => _message = 'کد ثبت‌دستگاه و نام مشتری را وارد کنید.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _generatedClaims = null;
      _licenseController.clear();
    });
    final DateTime? expiresAt = _durationDays == null
        ? null
        : DateTime.now().add(Duration(days: _durationDays!));
    final Result<GeneratedLicense> result = await ref
        .read(licenseControllerProvider.notifier)
        .createLicense(
          enrollmentCode: enrollment,
          customerName: customer,
          expiresAt: expiresAt,
        );
    if (!mounted) return;
    result.fold(
      onSuccess: (GeneratedLicense generated) {
        _licenseController.text = generated.code;
        setState(() => _generatedClaims = generated.claims);
        AppSnackBar.showSuccess(context, 'لایسنس مخصوص همین دستگاه ساخته شد.');
      },
      onFailure: (Failure failure) {
        setState(() => _message = failure.message);
      },
    );
    setState(() => _busy = false);
  }

  Future<void> _copyLicense() async {
    if (_licenseController.text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _licenseController.text));
    if (!mounted) return;
    AppSnackBar.showSuccess(context, 'کد لایسنس کپی شد.');
  }

  Future<void> _shareLicense() async {
    if (_licenseController.text.isEmpty) return;
    await SharePlus.instance.share(
      ShareParams(
        text: _licenseController.text,
        subject: 'لایسنس آفلاین سامانه حضور و غیاب',
      ),
    );
  }

  Future<void> _lockOwner() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('خروج از حالت مدیر'),
        content: const Text(
          'کلید کامل از حافظه امن این گوشی حذف می‌شود و برای ساخت لایسنس جدید باید دوباره وارد شود.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final Result<void> result = await ref
        .read(licenseControllerProvider.notifier)
        .lockOwner();
    if (!mounted) return;
    result.fold(
      onSuccess: (_) =>
          AppSnackBar.showSuccess(context, 'از حالت مدیر خارج شدید.'),
      onFailure: (Failure failure) =>
          AppSnackBar.showError(context, failure.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('پنل لایسنس مدیر'),
        actions: <Widget>[
          IconButton(
            tooltip: 'خروج از حالت مدیر',
            onPressed: _busy ? null : _lockOwner,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            const _OwnerSecurityCard(),
            const SizedBox(height: 20),
            if (_message != null) _MessageBox(message: _message!),
            TextFormField(
              controller: _customerController,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'نام مشتری / سازمان *',
                prefixIcon: Icon(Icons.business_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _enrollmentController,
              enabled: !_busy,
              minLines: 3,
              maxLines: 6,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 11),
              decoration: const InputDecoration(
                labelText: 'کد ثبت‌دستگاه مشتری *',
                hintText: 'NFCE1.',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int?>(
              initialValue: _durationDays,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'مدت اعتبار',
                prefixIcon: Icon(Icons.event_available_outlined),
                border: OutlineInputBorder(),
              ),
              items: const <DropdownMenuItem<int?>>[
                DropdownMenuItem<int?>(value: 30, child: Text('۳۰ روزه')),
                DropdownMenuItem<int?>(value: 90, child: Text('۹۰ روزه')),
                DropdownMenuItem<int?>(value: 180, child: Text('۶ ماهه')),
                DropdownMenuItem<int?>(value: 365, child: Text('یک‌ساله')),
                DropdownMenuItem<int?>(value: null, child: Text('بدون انقضا')),
              ],
              onChanged: _busy
                  ? null
                  : (int? value) => setState(() => _durationDays = value),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _generate,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.workspace_premium_outlined),
              label: const Text('ساخت لایسنس مخصوص دستگاه'),
            ),
            if (_generatedClaims != null) ...<Widget>[
              const SizedBox(height: 24),
              Card(
                color: AppColors.success.withValues(alpha: 0.08),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.check_circle_outline,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              'لایسنس ${_generatedClaims!.customerName}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _generatedClaims!.expiresAt == null
                            ? 'اعتبار: بدون انقضا'
                            : 'اعتبار تا ${PersianFormat.shortJalaliDate(_generatedClaims!.expiresAt!)}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _licenseController,
                        readOnly: true,
                        minLines: 4,
                        maxLines: 8,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 11),
                        decoration: const InputDecoration(
                          labelText: 'کد لایسنس برای ارسال به مشتری',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _copyLicense,
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              label: const Text('کپی کد'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _shareLicense,
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text('ارسال کد'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final class _OwnerSecurityCard extends StatelessWidget {
  const _OwnerSecurityCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'امضای کاملاً آفلاین',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'کلید خصوصی مدیر فقط در حافظه امن این گوشی است. لایسنس‌ها با امضای دیجیتال P-256 ساخته می‌شوند و به کلید عمومی و شناسه دستگاه مشتری قفل هستند.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: const TextStyle(color: AppColors.error, height: 1.6),
      ),
    );
  }
}
