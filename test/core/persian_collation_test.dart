import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/utils/persian_collation.dart';

void main() {
  test('follows the Persian alphabet, not code points', () {
    final List<String> names = <String>[
      'یاسمن',
      'گلاره',
      'ژیلا',
      'چکاوک',
      'پرستو',
      'بهار',
      'آرش',
      'امید',
      'کاوه',
      'تینا',
    ]..sort(PersianCollation.compare);
    expect(names, <String>[
      'آرش',
      'امید',
      'بهار',
      'پرستو',
      'تینا',
      'چکاوک',
      'ژیلا',
      'کاوه',
      'گلاره',
      'یاسمن',
    ]);
  });

  test('Arabic ي/ك, ZWNJ and spacing do not change the order', () {
    expect(PersianCollation.compare('علي', 'علی'), 0);
    expect(PersianCollation.compare('كاوه', 'کاوه'), 0);
    expect(PersianCollation.compare('نیک‌نام', 'نیکنام'), 0);
    expect(PersianCollation.compare('علی  رضایی', 'علی رضایی'), 0);
  });

  test('shorter prefix and word breaks sort first', () {
    expect(PersianCollation.compare('علی', 'علی رضایی'), lessThan(0));
    expect(PersianCollation.compare('علی رضایی', 'علیرضا'), lessThan(0));
  });
}
