import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/utils/national_code.dart';

/// Synthetic codes only, generated to satisfy the check digit.
String withCheck(String nine) {
  int sum = 0;
  for (int i = 0; i < 9; i++) {
    sum += int.parse(nine[i]) * (10 - i);
  }
  final int r = sum % 11;
  return '$nine${r < 2 ? r : 11 - r}';
}

void main() {
  test('accepts codes with a correct check digit', () {
    for (final String nine in <String>['001234567', '123456789', '987654321']) {
      expect(NationalCode.isValid(withCheck(nine)), isTrue, reason: nine);
    }
  });

  test('rejects wrong check digit, length, letters and repeated digits', () {
    final String good = withCheck('123456789');
    final String bad =
        '${good.substring(0, 9)}${(int.parse(good[9]) + 1) % 10}';
    expect(NationalCode.isValid(bad), isFalse);
    expect(NationalCode.isValid('12345678'), isFalse);
    expect(NationalCode.isValid('12345678901'), isFalse);
    expect(NationalCode.isValid('12345abcde'), isFalse);
    expect(NationalCode.isValid('1111111111'), isFalse);
    expect(NationalCode.isValid('0000000000'), isFalse);
  });

  test('normalizes Persian and Arabic digits, spaces and dashes', () {
    expect(NationalCode.normalize('۰۰۱-۲۳۴ ۵۶۷۸'), '0012345678');
    expect(NationalCode.normalize('٠١٢٣'), '0123');
    expect(NationalCode.normalize('  '), isNull);
    expect(NationalCode.normalize(null), isNull);
    expect(NationalCode.normalize('12a'), '12a');
  });

  test('masks all but the last four digits', () {
    expect(NationalCode.mask('0012345678'), '******5678');
    expect(NationalCode.mask('123'), '123');
  });
}
