import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/user_message.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../../shared/widgets/animated_entrance.dart';
import '../../../shared/widgets/app_widgets.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/stat_card.dart';
import '../../profiles/presentation/active_profile_selector.dart';
import '../../schedule/presentation/today_class_card.dart';
import '../domain/attendance_entity.dart';
import 'dashboard_providers.dart';

/// Home dashboard showing Jalali date, live stats, and primary NFC CTA.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<DashboardStats> statsAsync = ref.watch(
      dashboardStatsProvider,
    );
    final String orgName = ref
        .watch(appSettingsStreamProvider)
        .maybeWhen(
          data: (s) => s.organizationName,
          orElse: () => AppConstants.organizationName,
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(orgName),
        actions: <Widget>[
          IconButton(
            tooltip: 'روزهای کلاس و اصلاح',
            icon: const Icon(Icons.calendar_month_rounded),
            onPressed: () => context.push(ScheduleRoutes.days),
          ),
          IconButton(
            tooltip: 'سوابق حضور روزانه',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push(AppRoutes.attendanceHistory),
          ),
          IconButton(
            tooltip: 'تنظیمات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AnimatedEntrance(
                child: _HeroBanner(
                  dateLabel: PersianFormat.fullJalaliDate(DateTime.now()),
                  orgName: orgName,
                ),
              ),
              const SizedBox(height: 14),
              const AnimatedEntrance(
                delay: Duration(milliseconds: 50),
                child: ActiveProfileSelector(),
              ),
              const SizedBox(height: 12),
              const AnimatedEntrance(
                delay: Duration(milliseconds: 90),
                child: TodayClassCard(),
              ),
              const SizedBox(height: 14),
              AnimatedEntrance(
                delay: const Duration(milliseconds: 130),
                child: statsAsync.when(
                  data: (DashboardStats stats) => Row(
                    children: <Widget>[
                      Expanded(
                        child: StatCard(
                          title: 'حاضرین امروز',
                          value: stats.presentTodayCount,
                          icon: Icons.how_to_reg_rounded,
                          accentColor: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StatCard(
                          title: 'کل کاربران فعال',
                          value: stats.totalActiveUsersCount,
                          icon: Icons.groups_rounded,
                          accentColor: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                  loading: () => const Row(
                    children: <Widget>[
                      Expanded(child: _StatSkeleton()),
                      SizedBox(width: 12),
                      Expanded(child: _StatSkeleton()),
                    ],
                  ),
                  error: (Object error, StackTrace stackTrace) =>
                      EmptyStateView(
                        icon: Icons.error_outline,
                        iconColor: AppColors.error,
                        title: 'خطا در بارگذاری آمار',
                        subtitle: userMessageOf(error),
                        actionLabel: 'تلاش مجدد',
                        onAction: () => ref.invalidate(dashboardStatsProvider),
                      ),
                ),
              ),
              const SizedBox(height: 16),
              AnimatedEntrance(
                delay: const Duration(milliseconds: 180),
                child: _ScanCtaPanel(
                  onPressed: () => context.push(AppRoutes.scanner),
                ),
              ),
              const SizedBox(height: 18),
              const AnimatedEntrance(
                delay: Duration(milliseconds: 230),
                child: _QuickActions(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.dateLabel, required this.orgName});

  final String dateLabel;
  final String orgName;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Stack(
        children: <Widget>[
          Container(
            decoration: const BoxDecoration(gradient: AppColors.brandGradient),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
            child: Stack(
              children: <Widget>[
                Positioned(
                  top: -46,
                  left: -30,
                  child: _SoftCircle(
                    size: 130,
                    color: Colors.white.withValues(alpha: 0.09),
                  ),
                ),
                Positioned(
                  bottom: -60,
                  right: -30,
                  child: _SoftCircle(
                    size: 150,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'امروز',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  orgName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.85),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            dateLabel,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ثبت حضور سریع با کارت NFC، کاملاً آفلاین',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.6,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: const Icon(
                        Icons.calendar_month_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SoftCircle extends StatelessWidget {
  const _SoftCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
    );
  }
}

class _ScanCtaPanel extends StatelessWidget {
  const _ScanCtaPanel({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          const AppSectionHeader(
            title: 'ثبت حضور با کارت',
            subtitle:
                'کارت را به پشت گوشی نزدیک کنید؛ حضور همان لحظه ثبت می‌شود.',
            icon: Icons.sensors_rounded,
          ),
          const SizedBox(height: 6),
          Center(child: _PulseScanButton(onPressed: onPressed)),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const AppSectionHeader(title: 'دسترسی سریع', icon: Icons.bolt_rounded),
        Row(
          children: <Widget>[
            Expanded(
              child: _QuickActionTile(
                icon: Icons.event_available_rounded,
                label: 'روزهای کلاس',
                color: AppColors.primary,
                onTap: () => context.push(ScheduleRoutes.days),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickActionTile(
                icon: Icons.history_rounded,
                label: 'سوابق حضور',
                color: AppColors.secondary,
                onTap: () => context.push(AppRoutes.attendanceHistory),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickActionTile(
                icon: Icons.settings_outlined,
                label: 'تنظیمات',
                color: AppColors.warning,
                onTap: () => context.push(AppRoutes.settings),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          child: Column(
            children: <Widget>[
              AppIconBadge(icon: icon, color: color, size: 40, iconSize: 20),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatSkeleton extends StatelessWidget {
  const _StatSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: SizedBox(
        height: 140,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      ),
    );
  }
}

/// Animated pulsing radar button for the primary NFC check-in CTA.
///
/// Uses a finite pulse (two greeting cycles) so the frame scheduler is never
/// kept busy forever.
class _PulseScanButton extends StatefulWidget {
  const _PulseScanButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_PulseScanButton> createState() => _PulseScanButtonState();
}

class _PulseScanButtonState extends State<_PulseScanButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );
    _playPulse();
  }

  Future<void> _playPulse() async {
    for (int i = 0; i < 2; i++) {
      if (!mounted) return;
      await _controller.forward(from: 0);
      if (!mounted) return;
      await _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 208,
      height: 208,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, Widget? child) {
              final double t = _controller.value;
              final double scale = 1.0 + (t * 0.34);
              final double opacity = (1.0 - t) * 0.32;
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 148,
                  height: 148,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary.withValues(alpha: opacity),
                  ),
                ),
              );
            },
          ),
          Container(
            width: 176,
            height: 176,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.mintGradient,
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.22),
              ),
            ),
          ),
          Material(
            color: AppColors.primary,
            shape: const CircleBorder(),
            elevation: 8,
            shadowColor: AppColors.primary.withValues(alpha: 0.45),
            child: InkWell(
              onTap: widget.onPressed,
              customBorder: const CircleBorder(),
              child: Container(
                width: 146,
                height: 146,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.brandGradient,
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(Icons.nfc_rounded, size: 46, color: Colors.white),
                    SizedBox(height: 6),
                    Text(
                      'ثبت ورود سریع',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
