import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/card_uid.dart';
import '../../../core/utils/national_code.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../domain/user_entity.dart';
import 'users_providers.dart';
import '../../../shared/widgets/persian_counter.dart';

/// Create/Edit form for a user with optional immediate NFC card scanning.
class UserFormScreen extends ConsumerStatefulWidget {
  const UserFormScreen({super.key, this.userId, this.initialUid});

  final int? userId;
  final String? initialUid;

  bool get isEditing => userId != null;

  @override
  ConsumerState<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends ConsumerState<UserFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ageGroupController = TextEditingController();
  final TextEditingController _sportController = TextEditingController();
  final TextEditingController _nationalCodeController = TextEditingController();
  final TextEditingController _birthYearController = TextEditingController();
  final TextEditingController _sizeController = TextEditingController();
  bool _isSelected = false;

  String? _pendingCardUid;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialUid != null) {
      _pendingCardUid = CardUid.normalize(widget.initialUid!);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageGroupController.dispose();
    _sportController.dispose();
    _nationalCodeController.dispose();
    _birthYearController.dispose();
    _sizeController.dispose();
    super.dispose();
  }

  void _populateIfNeeded(UserWithCards? item) {
    if (_initialized || item == null) return;
    _initialized = true;
    _nameController.text = item.user.fullName;
    _ageGroupController.text = item.user.ageGroup;
    _sportController.text = item.user.sport;
    final UserFormDetails d = item.user.details;
    _nationalCodeController.text = d.nationalCode ?? '';
    _birthYearController.text = d.birthYear?.toString() ?? '';
    _sizeController.text = d.size ?? '';
    _isSelected = d.isSelected;
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<void> actionState = ref.watch(userActionsProvider);
    final bool isSaving = actionState.isLoading;

    if (widget.isEditing) {
      final AsyncValue<UserWithCards?> detailAsync = ref.watch(
        userDetailProvider(widget.userId!),
      );
      detailAsync.whenData(_populateIfNeeded);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'ویرایش کاربر' : 'افزودن کاربر جدید'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: <Widget>[
              TextFormField(
                controller: _nameController,
                maxLength: AppConstants.maxFullNameLength,
                buildCounter: persianCounter,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'نام و نام خانوادگی *',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'نام و نام خانوادگی الزامی است.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _ageGroupController,
                maxLength: AppConstants.maxAgeGroupLength,
                buildCounter: persianCounter,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'رده سنی یا کادر *',
                  hintText: 'مثلاً ۱۲ سال یا کادر',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'وارد کردن رده سنی یا کادر الزامی است.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _sportController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'رشته ورزشی *',
                  prefixIcon: Icon(Icons.sports_martial_arts_rounded),
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'وارد کردن رشته ورزشی الزامی است.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Text(
                'اطلاعات فرم حضور و غیاب ماهانه',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nationalCodeController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                maxLength: 10,
                buildCounter: persianCounter,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'کد ملی',
                  helperText:
                      'محرمانه؛ فقط در ستون پنهان فرم اکسل نوشته می‌شود.',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (String? value) {
                  final String? code = NationalCode.normalize(value);
                  if (code != null && !NationalCode.isValid(code)) {
                    return 'کد ملی معتبر نیست.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextFormField(
                      controller: _birthYearController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      maxLength: 4,
                      buildCounter: persianCounter,
                      decoration: const InputDecoration(
                        labelText: 'سال تولد',
                        hintText: 'مثلاً ۱۳۹۲',
                        prefixIcon: Icon(Icons.cake_outlined),
                      ),
                      validator: (String? value) {
                        final String? y = NationalCode.normalize(value);
                        if (y == null) return null;
                        final int? n = int.tryParse(y);
                        if (n == null || n < 1300 || n > 1500) {
                          return 'سال شمسی چهار رقمی';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _sizeController,
                      textInputAction: TextInputAction.done,
                      maxLength: 20,
                      buildCounter: persianCounter,
                      decoration: const InputDecoration(
                        labelText: 'سایز',
                        prefixIcon: Icon(Icons.straighten_rounded),
                      ),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('منتخب'),
                value: _isSelected,
                onChanged: isSaving
                    ? null
                    : (bool v) => setState(() => _isSelected = v),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.nfc_rounded,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _pendingCardUid == null
                                  ? 'اتصال کارت NFC (اختیاری)'
                                  : 'کارت آماده ثبت: ${CardUid.format(_pendingCardUid!)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (_pendingCardUid != null)
                            IconButton(
                              tooltip: 'حذف کارت انتخاب‌شده',
                              icon: const Icon(
                                Icons.close_rounded,
                                color: AppColors.error,
                              ),
                              onPressed: () =>
                                  setState(() => _pendingCardUid = null),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: isSaving ? null : _scanCardUid,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: Text(
                          _pendingCardUid == null
                              ? 'اسکن کارت NFC'
                              : 'تغییر کارت اسکن‌شده',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: isSaving ? null : _submit,
                child: isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : Text(widget.isEditing ? 'ذخیره تغییرات' : 'ثبت کاربر'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _scanCardUid() async {
    final String? uid = await context.push<String>(
      '${AppRoutes.scanner}?mode=readUid',
    );
    if (uid != null && mounted) {
      setState(() => _pendingCardUid = uid);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final Result<int> result = await ref
        .read(userActionsProvider.notifier)
        .saveUser(
          id: widget.userId,
          fullName: _nameController.text,
          ageGroup: _ageGroupController.text,
          sport: _sportController.text,
          nationalCode: _nationalCodeController.text,
          birthYear: _birthYearController.text,
          size: _sizeController.text,
          isSelected: _isSelected,
          pendingCardUid: _pendingCardUid,
        );

    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        AppSnackBar.showSuccess(
          context,
          widget.isEditing
              ? 'اطلاعات کاربر به‌روزرسانی شد.'
              : 'کاربر جدید ثبت شد.',
        );
        context.pop();
      },
      onFailure: (Failure failure) {
        AppSnackBar.showError(context, failure.message);
      },
    );
  }
}
