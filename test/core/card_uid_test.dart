import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/utils/card_uid.dart';

void main() {
  group('CardUid', () {
    test('normalizes colons, hyphens, spaces and lowercase hex', () {
      expect(CardUid.normalize('d4:27:88:ce'), 'D42788CE');
      expect(CardUid.normalize('D4-27-88-CE '), 'D42788CE');
      expect(CardUid.normalize('d4 27 88 ce'), 'D42788CE');
      expect(CardUid.normalize('04a1b2c3d4e5f6'), '04A1B2C3D4E5F6');
    });

    test('rejects invalid UIDs', () {
      expect(CardUid.normalize(''), isNull);
      expect(CardUid.normalize('AB'), isNull); // too short
      expect(CardUid.normalize('ABCDE'), isNull); // odd length
      expect(CardUid.normalize('D4:27:ZZ:CE'), isNull); // non-hex
    });

    test('formats canonical UID with colons', () {
      expect(CardUid.format('D42788CE'), 'D4:27:88:CE');
    });
  });
}
