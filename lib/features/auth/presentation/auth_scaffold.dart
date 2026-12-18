import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';

/// Shared decorated background, entrance animation and footer (developer
/// credit) used by every authentication screen.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.child,
    this.appBar,
    this.showFooter = true,
  });

  final Widget child;
  final PreferredSizeWidget? appBar;
  final bool showFooter;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: appBar,
      body: Stack(
        children: <Widget>[
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Color(0xFFE1F5EC),
                    AppColors.background,
                    Color(0xFFE9F4F7),
                  ],
                  stops: <double>[0, 0.55, 1],
                ),
              ),
            ),
          ),
          Positioned(
            top: -140,
            right: -90,
            child: _Glow(
              size: 360,
              color: AppColors.primary.withValues(alpha: 0.22),
            ),
          ),
          Positioned(
            bottom: -160,
            left: -110,
            child: _Glow(
              size: 360,
              color: AppColors.secondary.withValues(alpha: 0.14),
            ),
          ),
          Positioned(
            top: 120,
            left: -70,
            child: _Glow(
              size: 180,
              color: AppColors.primary.withValues(alpha: 0.08),
            ),
          ),
          SafeArea(
            child: Column(
              children: <Widget>[
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 10,
                      ),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 650),
                        curve: Curves.easeOutCubic,
                        builder: (BuildContext context, double t, Widget? c) {
                          return Opacity(
                            opacity: t,
                            child: Transform.translate(
                              offset: Offset(0, (1 - t) * 18),
                              child: c,
                            ),
                          );
                        },
                        child: child,
                      ),
                    ),
                  ),
                ),
                if (showFooter) const _Footer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: <Color>[color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final TextStyle base = TextStyle(
      fontSize: 11.5,
      height: 1.6,
      color: AppColors.textSecondary.withValues(alpha: 0.9),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 2, 24, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.surface),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: AppColors.textPrimary.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text.rich(
              TextSpan(
                style: base,
                children: const <InlineSpan>[
                  TextSpan(text: 'طراحی و توسعه: '),
                  TextSpan(
                    text: AppConstants.developerName,
                    style: TextStyle(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextSpan(text: '  •  '),
                  TextSpan(text: 'ایتا: '),
                  TextSpan(
                    text: AppConstants.developerEitaaLtr,
                    style: TextStyle(
                      color: AppColors.secondaryDark,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            ),
            Text(
              'نسخه ${PersianFormat.digits(AppConstants.appVersion)}',
              style: base,
            ),
          ],
        ),
      ),
    );
  }
}

/// Logo + title block shown at the top of authentication screens.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final bool compact = MediaQuery.sizeOf(context).height < 840;
    final double logo = compact ? 60 : 76;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: logo,
          height: logo,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[AppColors.primary, AppColors.secondary],
            ),
            borderRadius: BorderRadius.circular(compact ? 20 : 24),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.35),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Icon(
            Icons.nfc_rounded,
            size: compact ? 32 : 40,
            color: Colors.white,
          ),
        ),
        SizedBox(height: compact ? 14 : 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        if (subtitle != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.7,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}
