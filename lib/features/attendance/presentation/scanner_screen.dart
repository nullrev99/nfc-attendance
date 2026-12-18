import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/card_uid.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../profiles/domain/profile_entity.dart';
import '../../profiles/presentation/active_profile_selector.dart';
import '../../profiles/presentation/profiles_providers.dart';
import '../../users/domain/user_entity.dart';
import '../../users/presentation/users_providers.dart';
import '../data/nfc_manager_service.dart';
import '../domain/attendance_entity.dart';
import '../domain/check_in_use_case.dart';
import '../domain/nfc_scan_queue.dart';
import '../domain/nfc_service.dart';

/// Operating mode of [ScannerScreen].
enum ScannerMode { checkIn, readUid }

/// Live NFC scanner supporting rapid queued check-ins and single UID capture.
class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key, this.mode = ScannerMode.checkIn});

  final ScannerMode mode;

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const int _maxRecentScans = 20;

  late final AnimationController _pulseController;
  NfcScanQueue? _scanQueue;
  StreamSubscription<NfcScanEvent>? _nfcSubscription;
  StreamSubscription<ProcessedScanEvent>? _queueSubscription;

  bool _isCheckingAvailability = true;
  NfcAvailability _availability = NfcAvailability.available;
  bool _readUidCompleted = false;
  int _acceptedCount = 0;
  _ScanFeedback? _feedback;
  final List<_RecentScanEntry> _recentScans = <_RecentScanEntry>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    unawaited(_playPulse());

    if (widget.mode == ScannerMode.checkIn) {
      _scanQueue = NfcScanQueue(
        processor: (String uid) async {
          // A card tapped the moment the screen opens must not be refused
          // because the active profile is still loading: wait for it.
          ProfileEntity? activeProfile = ref.read(activeProfileProvider).value;
          if (activeProfile == null) {
            try {
              activeProfile = await ref
                  .read(activeProfileProvider.future)
                  .timeout(const Duration(seconds: 5));
            } catch (_) {
              activeProfile = null;
            }
          }
          if (activeProfile == null) {
            return const Result<CheckInOutcome>.failure(
              NotFoundFailure('پروفایل فعالی برای ثبت حضور وجود ندارد.'),
            );
          }
          if (!mounted) {
            return const Result<CheckInOutcome>.failure(
              NotFoundFailure('صفحه‌ی اسکن بسته شد؛ کارت را دوباره بزنید.'),
            );
          }
          return ref
              .read(checkInWithNfcUseCaseProvider)
              .call(uid, profileId: activeProfile.id);
        },
      );
      _queueSubscription = _scanQueue!.events.listen(_handleProcessedEvent);
    }

    unawaited(_initNfc());
  }

  /// A finite greeting pulse: repeated animations would keep the frame
  /// scheduler busy forever (and leaking tickers is never worth a decoration).
  Future<void> _playPulse() async {
    for (int i = 0; i < 2; i++) {
      if (!mounted) return;
      await _pulseController.forward(from: 0);
      if (!mounted) return;
      await _pulseController.reverse();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(_pauseNfc());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_initNfc());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_nfcSubscription?.cancel());
    unawaited(_queueSubscription?.cancel());
    unawaited(_scanQueue?.dispose());
    // Cancelling the subscription closes this screen's own reader session.
    // A global stop here could close the session of a scanner that has
    // already replaced this one.
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _pauseNfc() async {
    final StreamSubscription<NfcScanEvent>? sub = _nfcSubscription;
    _nfcSubscription = null;
    await sub?.cancel();
  }

  Future<void> _initNfc() async {
    if (!mounted) return;
    setState(() => _isCheckingAvailability = true);

    final NfcService nfc = ref.read(nfcServiceProvider);
    final Result<NfcAvailability> availabilityResult = await nfc
        .checkAvailability();

    if (!mounted) return;
    availabilityResult.fold(
      onSuccess: (NfcAvailability status) {
        setState(() {
          _availability = status;
          _isCheckingAvailability = false;
        });
        if (status == NfcAvailability.available) {
          _startListening(nfc);
        }
      },
      onFailure: (Failure failure) {
        setState(() {
          _availability = NfcAvailability.unsupported;
          _isCheckingAvailability = false;
          _feedback = _ScanFeedback(
            color: AppColors.error,
            icon: Icons.error_outline,
            title: 'خطای NFC',
            subtitle: failure.message,
          );
        });
      },
    );
  }

  void _startListening(NfcService nfc) {
    unawaited(_nfcSubscription?.cancel());
    _nfcSubscription = nfc.startSession().listen((NfcScanEvent event) {
      if (!mounted) return;
      switch (event) {
        case NfcTagDiscovered(:final String canonicalUid):
          _onTagDiscovered(canonicalUid);
        case NfcScanError(:final NfcFailure failure):
          setState(() {
            _feedback = _ScanFeedback(
              color: AppColors.error,
              icon: Icons.warning_amber_rounded,
              title: 'خطا در خواندن کارت',
              subtitle: failure.message,
            );
          });
      }
    });
  }

  void _onTagDiscovered(String canonicalUid) {
    if (widget.mode == ScannerMode.readUid) {
      if (_readUidCompleted) return;
      _readUidCompleted = true;
      unawaited(HapticFeedback.mediumImpact());
      if (mounted) context.pop(canonicalUid);
      return;
    }

    // While the profile is still loading the tap is queued; the queue waits
    // for it. Only a loaded "no active profile" refuses the tap.
    final AsyncValue<ProfileEntity?> profile = ref.read(activeProfileProvider);
    if (profile.hasValue && profile.value == null) {
      setState(() {
        _feedback = const _ScanFeedback(
          color: AppColors.error,
          icon: Icons.error_outline,
          title: 'پروفایل فعالی وجود ندارد',
          subtitle: 'از تنظیمات یک پروفایل فعال انتخاب کنید.',
        );
      });
      return;
    }

    final ScanEnqueueResult result =
        _scanQueue?.enqueueScan(canonicalUid) ?? ScanEnqueueResult.disposed;
    switch (result) {
      case ScanEnqueueResult.queued:
        unawaited(HapticFeedback.lightImpact());
        if ((_scanQueue?.pendingCount ?? 0) > 1) setState(() {});
      case ScanEnqueueResult.queueFull:
        setState(() {
          _feedback = const _ScanFeedback(
            color: AppColors.warning,
            icon: Icons.hourglass_top_rounded,
            title: 'صف کارت‌ها پر است',
            subtitle:
                'چند ثانیه صبر کنید تا کارت‌های قبلی ثبت شوند، بعد دوباره کارت بزنید.',
          );
        });
      case ScanEnqueueResult.duplicate:
      case ScanEnqueueResult.disposed:
        break;
    }
  }

  /// Taps still waiting to be saved, shown so the operator never wonders
  /// whether a tap was lost.
  int get _waiting => _scanQueue?.pendingCount ?? 0;

  void _handleProcessedEvent(ProcessedScanEvent event) {
    if (!mounted) return;
    switch (event) {
      case ProcessedScanOutcome(:final CheckInOutcome outcome):
        _applyOutcome(outcome, event.timestamp);
      case ProcessedScanError(:final Failure failure):
        setState(() {
          _feedback = _ScanFeedback(
            color: AppColors.error,
            icon: Icons.error_outline,
            title: 'خطا در ثبت حضور',
            subtitle: failure.message,
          );
        });
    }
  }

  void _recordRecent(_RecentScanEntry entry) {
    _recentScans.insert(0, entry);
    if (_recentScans.length > _maxRecentScans) {
      _recentScans.removeLast();
    }
  }

  void _applyOutcome(CheckInOutcome outcome, DateTime timestamp) {
    switch (outcome) {
      case CheckInSuccess(:final UserEntity user, :final DateTime checkInTime):
        unawaited(HapticFeedback.mediumImpact());
        setState(() {
          _acceptedCount++;
          _feedback = _ScanFeedback(
            color: AppColors.success,
            icon: Icons.check_circle_rounded,
            title: 'خوش آمدید ${user.fullName}',
            subtitle:
                '${user.ageGroup} • ${user.sport}\nحضور در ساعت ${PersianFormat.timeHm(checkInTime)} ثبت شد.',
          );
          _recordRecent(
            _RecentScanEntry(
              title: user.fullName,
              statusLabel: 'ثبت شد',
              timeLabel: PersianFormat.timeHm(checkInTime),
              color: AppColors.success,
              icon: Icons.check_circle_rounded,
            ),
          );
        });

      case CheckInAlreadyCheckedIn(
        :final UserEntity user,
        :final DateTime previousCheckInTime,
      ):
        setState(() {
          _feedback = _ScanFeedback(
            color: AppColors.warning,
            icon: Icons.info_outline_rounded,
            title: 'قبلاً ثبت شده‌اید',
            subtitle:
                '${user.fullName} — ثبت امروز در ساعت ${PersianFormat.timeHm(previousCheckInTime)} انجام شده است.',
          );
          _recordRecent(
            _RecentScanEntry(
              title: user.fullName,
              statusLabel: 'تکراری امروز',
              timeLabel: PersianFormat.timeHm(timestamp),
              color: AppColors.warning,
              icon: Icons.info_outline_rounded,
            ),
          );
        });

      case CheckInUserInactive(:final UserEntity user):
        setState(() {
          _feedback = _ScanFeedback(
            color: AppColors.error,
            icon: Icons.person_off_rounded,
            title: 'کاربر غیرفعال است',
            subtitle: 'حساب ${user.fullName} غیرفعال شده است.',
          );
          _recordRecent(
            _RecentScanEntry(
              title: user.fullName,
              statusLabel: 'کاربر غیرفعال',
              timeLabel: PersianFormat.timeHm(timestamp),
              color: AppColors.error,
              icon: Icons.person_off_rounded,
            ),
          );
        });

      case CheckInCardInactive(
        :final UserEntity user,
        :final String formattedUid,
      ):
        setState(() {
          _feedback = _ScanFeedback(
            color: AppColors.error,
            icon: Icons.credit_card_off_rounded,
            title: 'کارت غیرفعال است',
            subtitle: 'کارت $formattedUid (${user.fullName}) مسدود شده است.',
          );
          _recordRecent(
            _RecentScanEntry(
              title: user.fullName,
              statusLabel: 'کارت غیرفعال',
              timeLabel: PersianFormat.timeHm(timestamp),
              color: AppColors.error,
              icon: Icons.credit_card_off_rounded,
            ),
          );
        });

      case CheckInProfileMismatch(:final UserEntity user):
        setState(() {
          _feedback = _ScanFeedback(
            color: AppColors.error,
            icon: Icons.account_tree_outlined,
            title: 'کارت متعلق به پروفایل دیگری است',
            subtitle:
                'کاربر ${user.fullName} در پروفایل فعال انتخاب‌شده ثبت حضور نمی‌شود.',
          );
          _recordRecent(
            _RecentScanEntry(
              title: user.fullName,
              statusLabel: 'پروفایل نامطابق',
              timeLabel: PersianFormat.timeHm(timestamp),
              color: AppColors.error,
              icon: Icons.block_rounded,
            ),
          );
        });

      case CheckInUnknownCard(
        :final String canonicalUid,
        :final String formattedUid,
      ):
        setState(() {
          _feedback = _ScanFeedback(
            color: AppColors.secondary,
            icon: Icons.help_outline_rounded,
            title: 'کارت ناشناس ($formattedUid)',
            subtitle: 'این کارت هنوز به هیچ بازیکنی متصل نشده است.',
            unknownCanonicalUid: canonicalUid,
          );
          _recordRecent(
            _RecentScanEntry(
              title: formattedUid,
              statusLabel: 'کارت ناشناس',
              timeLabel: PersianFormat.timeHm(timestamp),
              color: AppColors.secondary,
              icon: Icons.help_outline_rounded,
            ),
          );
        });
    }
  }

  Future<void> _pickExistingUserAndBind(String canonicalUid) async {
    final int? selectedUserId = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return _ExistingUserPickerSheet(uid: canonicalUid);
      },
    );

    if (selectedUserId == null || !mounted) return;
    final Result<NfcCardEntity> bindResult = await ref
        .read(userActionsProvider.notifier)
        .assignCard(userId: selectedUserId, rawUid: canonicalUid);
    if (!mounted) return;
    bindResult.fold(
      onSuccess: (_) => AppSnackBar.showSuccess(
        context,
        'کارت متصل شد. اکنون دوباره کارت را اسکن کنید.',
      ),
      onFailure: (Failure f) => AppSnackBar.showError(context, f.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.mode == ScannerMode.readUid
              ? 'اسکن کارت برای ثبت'
              : 'اسکنر حضور و غیاب',
        ),
        actions: <Widget>[
          if (widget.mode == ScannerMode.checkIn)
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _waiting > 0
                        ? 'ثبت‌شده: ${PersianFormat.digits(_acceptedCount)} • در صف: ${PersianFormat.digits(_waiting)}'
                        : 'ثبت‌شده: ${PersianFormat.digits(_acceptedCount)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: _isCheckingAvailability
              ? const Center(child: CircularProgressIndicator())
              : _availability != NfcAvailability.available
              ? _NfcUnavailableView(
                  availability: _availability,
                  onRetry: _initNfc,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (widget.mode == ScannerMode.checkIn) ...<Widget>[
                      const ActiveProfileSelector(),
                      const SizedBox(height: 16),
                    ],
                    const SizedBox(height: 6),
                    Center(child: _RadarPulse(animation: _pulseController)),
                    const SizedBox(height: 10),
                    Text(
                      'آماده اسکن پیاپی کارت NFC',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'کارت‌ها را پشت سر هم به پشت گوشی نزدیک کنید.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder:
                          (Widget child, Animation<double> animation) {
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.06),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                      child: _feedback == null
                          ? const SizedBox.shrink(
                              key: ValueKey<String>('no-feedback'),
                            )
                          : _FeedbackCard(
                              key: ObjectKey(_feedback),
                              feedback: _feedback!,
                              onBindExisting:
                                  _feedback!.unknownCanonicalUid == null
                                  ? null
                                  : () => _pickExistingUserAndBind(
                                      _feedback!.unknownCanonicalUid!,
                                    ),
                              onBindNew: _feedback!.unknownCanonicalUid == null
                                  ? null
                                  : () => context.push(
                                      '${AppRoutes.userNew}?initialUid=${_feedback!.unknownCanonicalUid!}',
                                    ),
                            ),
                    ),
                    if (widget.mode == ScannerMode.checkIn &&
                        _recentScans.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.history_rounded,
                            size: 16,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'اسکن‌های اخیر',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textSecondary,
                                ),
                          ),
                          const Spacer(),
                          Text(
                            PersianFormat.digits(_recentScans.length),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.separated(
                          itemCount: _recentScans.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (BuildContext context, int index) {
                            final _RecentScanEntry item = _recentScans[index];
                            return _RecentScanTile(entry: item);
                          },
                        ),
                      ),
                    ] else
                      const Spacer(),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Compact NFC radar: gradient core with finite expanding rings.
class _RadarPulse extends StatelessWidget {
  const _RadarPulse({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 142,
      height: 142,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          AnimatedBuilder(
            animation: animation,
            builder: (BuildContext context, Widget? child) {
              return CustomPaint(
                size: const Size(142, 142),
                painter: _RadarPainter(progress: animation.value),
              );
            },
          ),
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.brandGradient,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.32),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(Icons.nfc_rounded, size: 44, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  const _RadarPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    // Static mint halo.
    canvas.drawCircle(
      center,
      44,
      Paint()..color = AppColors.primary.withValues(alpha: 0.10),
    );
    for (int ring = 0; ring < 3; ring++) {
      final double phase = (progress + ring / 3) % 1.0;
      final double radius = 44 + phase * 24;
      final Paint paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 - phase * 1.2
        ..color = AppColors.primary.withValues(alpha: (1 - phase) * 0.42);
      canvas.drawCircle(center, radius, paint);
    }
    // Small orbiting dots for a premium technical feel.
    final Paint dotPaint = Paint()
      ..color = AppColors.secondary.withValues(alpha: 0.30);
    for (int i = 0; i < 8; i++) {
      final double angle = (i / 8) * math.pi * 2 + progress * 0.6;
      final Offset p = Offset(
        center.dx + 60 * math.cos(angle),
        center.dy + 60 * math.sin(angle),
      );
      canvas.drawCircle(p, 1.8, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _RecentScanEntry {
  const _RecentScanEntry({
    required this.title,
    required this.statusLabel,
    required this.timeLabel,
    required this.color,
    required this.icon,
  });

  final String title;
  final String statusLabel;
  final String timeLabel;
  final Color color;
  final IconData icon;
}

class _RecentScanTile extends StatelessWidget {
  const _RecentScanTile({required this.entry});

  final _RecentScanEntry entry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.textPrimary.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: entry.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(entry.icon, color: entry.color, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  entry.statusLabel,
                  style: TextStyle(
                    color: entry.color,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            entry.timeLabel,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanFeedback {
  const _ScanFeedback({
    required this.color,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.unknownCanonicalUid,
  });

  final Color color;
  final IconData icon;
  final String title;
  final String subtitle;
  final String? unknownCanonicalUid;
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({
    super.key,
    required this.feedback,
    this.onBindExisting,
    this.onBindNew,
  });

  final _ScanFeedback feedback;
  final VoidCallback? onBindExisting;
  final VoidCallback? onBindNew;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: feedback.color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: feedback.color.withValues(alpha: 0.55)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: feedback.color.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: feedback.color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(feedback.icon, color: feedback.color, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      feedback.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: feedback.color,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      feedback.subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.6,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onBindExisting != null && onBindNew != null) ...<Widget>[
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: onBindExisting,
                    child: const Text('اتصال به کاربر موجود'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: onBindNew,
                    child: const Text('کاربر جدید'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _NfcUnavailableView extends StatelessWidget {
  const _NfcUnavailableView({
    required this.availability,
    required this.onRetry,
  });

  final NfcAvailability availability;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final bool isDisabled = availability == NfcAvailability.disabled;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(
            Icons.portable_wifi_off_rounded,
            size: 64,
            color: AppColors.warning,
          ),
          const SizedBox(height: 16),
          Text(
            isDisabled
                ? 'سنسور NFC خاموش است'
                : 'دستگاه از NFC پشتیبانی نمی‌کند',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            isDisabled
                ? 'لطفاً از تنظیمات گوشی NFC را روشن کنید و سپس دکمه بررسی مجدد را بزنید.'
                : 'سخت‌افزار NFC روی این دستگاه در دسترس نیست.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('بررسی مجدد'),
          ),
        ],
      ),
    );
  }
}

class _ExistingUserPickerSheet extends ConsumerWidget {
  const _ExistingUserPickerSheet({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<UserWithCards>> usersAsync = ref.watch(
      usersListProvider,
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (BuildContext context, ScrollController scrollController) {
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'انتخاب کاربر برای کارت ${CardUid.format(uid)}',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: usersAsync.when(
                data: (List<UserWithCards> users) {
                  if (users.isEmpty) {
                    return const Center(
                      child: Text('هیچ کاربر فعالی ثبت نشده است.'),
                    );
                  }
                  return ListView.builder(
                    controller: scrollController,
                    itemCount: users.length,
                    itemBuilder: (BuildContext context, int index) {
                      final UserEntity u = users[index].user;
                      return ListTile(
                        title: Text(u.fullName),
                        subtitle: Text('${u.ageGroup} • ${u.sport}'),
                        onTap: () => Navigator.of(context).pop(u.id),
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (Object err, _) => Center(child: Text(err.toString())),
              ),
            ),
          ],
        );
      },
    );
  }
}
