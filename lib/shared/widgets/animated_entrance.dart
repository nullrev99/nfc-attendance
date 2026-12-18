import 'package:material_ui/material_ui.dart';

import '../../core/utils/persian_format.dart';

/// Smooth entrance animation (fade + gentle upward slide) without ticker leaks.
class AnimatedEntrance extends StatelessWidget {
  const AnimatedEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 420),
    this.offsetY = 14,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final int totalMs = delay.inMilliseconds + duration.inMilliseconds;
    final double startFraction = totalMs == 0
        ? 0
        : delay.inMilliseconds / totalMs;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Interval(startFraction, 1, curve: Curves.easeOutCubic),
      builder: (BuildContext context, double value, Widget? c) {
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - value) * offsetY),
            child: c,
          ),
        );
      },
      child: child,
    );
  }
}

/// Smoothly interpolates an integer count and formats it in Persian digits.
class AnimatedPersianCount extends StatelessWidget {
  const AnimatedPersianCount({
    super.key,
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 450),
  });

  final int value;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double animated, Widget? _) {
        return Text(PersianFormat.digits(animated.round()), style: style);
      },
    );
  }
}
