import 'package:material_ui/material_ui.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/persian_format.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../attendance/domain/rules/persian_weekday.dart';
import 'day_labels.dart';

/// Offline Jalali date picker (month grid, Saturday first).
Future<DayKey?> showJalaliDatePicker(
  BuildContext context, {
  required DayKey initial,
  DayKey? first,
  DayKey? last,
}) {
  return showDialog<DayKey>(
    context: context,
    builder: (_) =>
        _JalaliPickerDialog(initial: initial, first: first, last: last),
  );
}

class _JalaliPickerDialog extends StatefulWidget {
  const _JalaliPickerDialog({required this.initial, this.first, this.last});

  final DayKey initial;
  final DayKey? first;
  final DayKey? last;

  @override
  State<_JalaliPickerDialog> createState() => _JalaliPickerDialogState();
}

class _JalaliPickerDialogState extends State<_JalaliPickerDialog> {
  late int _year;
  late int _month;
  late DayKey _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
    final Jalali j = widget.initial.toJalali();
    _year = j.year;
    _month = j.month;
  }

  void _shift(int delta) {
    int m = _month + delta;
    int y = _year;
    if (m < 1) {
      m = 12;
      y--;
    } else if (m > 12) {
      m = 1;
      y++;
    }
    setState(() {
      _year = y;
      _month = m;
    });
  }

  bool _enabled(DayKey d) =>
      (widget.first == null || !d.isBefore(widget.first!)) &&
      (widget.last == null || !d.isAfter(widget.last!));

  @override
  Widget build(BuildContext context) {
    final DayRange range = DayRange.jalaliMonth(_year, _month);
    final int lead = PersianWeekday.of(range.first).index;
    final List<DayKey?> cells = <DayKey?>[
      for (int i = 0; i < lead; i++) null,
      ...range.days,
    ];
    return AlertDialog(
      title: Row(
        children: <Widget>[
          IconButton(
            tooltip: 'ماه قبل',
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => _shift(-1),
          ),
          Expanded(
            child: Text(
              PersianFormat.digits('${jalaliMonthNames[_month - 1]} $_year'),
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            tooltip: 'ماه بعد',
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => _shift(1),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: PersianWeekday.values
                  .map(
                    (PersianWeekday w) => Expanded(
                      child: Text(
                        w.label.substring(0, 1),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 6),
            GridView.count(
              shrinkWrap: true,
              crossAxisCount: 7,
              physics: const NeverScrollableScrollPhysics(),
              children: cells.map((DayKey? d) {
                if (d == null) return const SizedBox.shrink();
                final bool sel = d == _selected;
                final bool on = _enabled(d);
                return InkWell(
                  customBorder: const CircleBorder(),
                  onTap: on ? () => setState(() => _selected = d) : null,
                  child: Container(
                    margin: const EdgeInsets.all(2),
                    alignment: Alignment.center,
                    decoration: sel
                        ? const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          )
                        : null,
                    child: Text(
                      PersianFormat.digits(d.toJalali().day),
                      style: TextStyle(
                        color: !on
                            ? AppColors.border
                            : sel
                            ? Colors.white
                            : AppColors.textPrimary,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Text(dayTitle(_selected)),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_selected),
          child: const Text('انتخاب'),
        ),
      ],
    );
  }
}
