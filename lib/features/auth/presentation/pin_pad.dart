import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';

/// Numeric keypad (۱–۹، ۰ و حذف). Always laid out left-to-right so the digits
/// appear in the familiar `1 2 3 / 4 5 6 / 7 8 9` order even in RTL locales.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.enabled = true,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final double height = MediaQuery.sizeOf(context).height;
    final bool compact = height < 840;
    final double size = height < 700 ? 58 : (compact ? 66 : 76);
    final double columnGap = compact ? 16 : 22;
    final double rowGap = compact ? 10 : 14;

    Widget key(String digit) => _PadKey(
      size: size,
      label: PersianFormat.digits(digit),
      onTap: () => onDigit(digit),
    );

    Widget row(List<Widget> children) {
      return Padding(
        padding: EdgeInsets.only(bottom: rowGap),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (int i = 0; i < children.length; i++) ...<Widget>[
              if (i > 0) SizedBox(width: columnGap),
              children[i],
            ],
          ],
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: IgnorePointer(
          ignoring: !enabled,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              row(<Widget>[key('1'), key('2'), key('3')]),
              row(<Widget>[key('4'), key('5'), key('6')]),
              row(<Widget>[key('7'), key('8'), key('9')]),
              row(<Widget>[
                SizedBox(width: size, height: size),
                key('0'),
                _PadKey(
                  size: size,
                  icon: Icons.backspace_outlined,
                  onTap: onBackspace,
                  filled: false,
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _PadKey extends StatelessWidget {
  const _PadKey({
    required this.size,
    required this.onTap,
    this.label,
    this.icon,
    this.filled = true,
  });

  final double size;
  final VoidCallback onTap;
  final String? label;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Material(
        color: filled ? AppColors.surface : Colors.transparent,
        elevation: filled ? 1.5 : 0,
        shadowColor: AppColors.textPrimary.withValues(alpha: 0.10),
        shape: CircleBorder(
          side: BorderSide(
            color: filled
                ? AppColors.border
                : AppColors.textSecondary.withValues(alpha: 0.15),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: label != null
                ? Text(
                    label!,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  )
                : Icon(icon, size: 26, color: AppColors.textSecondary),
          ),
        ),
      ),
    );
  }
}
