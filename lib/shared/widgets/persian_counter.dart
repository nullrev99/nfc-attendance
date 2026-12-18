import 'package:material_ui/material_ui.dart';

import '../../core/utils/persian_format.dart';

/// Character counter for text fields with a length limit, in Persian digits
/// (the framework's default counter prints «0/100» with Western digits).
Widget? persianCounter(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
  required bool isFocused,
}) {
  if (maxLength == null) return null;
  return Text(
    PersianFormat.digits('$currentLength/$maxLength'),
    style: Theme.of(context).textTheme.bodySmall,
    semanticsLabel: PersianFormat.digits('$currentLength از $maxLength نویسه'),
  );
}
