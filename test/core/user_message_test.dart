import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/core/errors/user_message.dart';

void main() {
  test('a Failure shows its own Persian text', () {
    expect(userMessageOf(const ExportFailure('ذخیره نشد')), 'ذخیره نشد');
  });

  test('a raw exception never leaks its details', () {
    final String m = userMessageOf(
      StateError('card 04A1B2 of علی رضایی /data/x.db'),
    );
    expect(m, isNot(contains('04A1B2')));
    expect(m, isNot(contains('علی')));
    expect(m, isNot(contains('/data')));
    expect(m, contains('دوباره'));
  });
}
