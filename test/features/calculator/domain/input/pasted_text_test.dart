import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/pasted_text.dart';

void main() {
  group('PastedText.normalize', () {
    for (final (text, expected) in [
      ('12+3', '12+3'),
      (' 2 + 3 \n', '2+3'),
      ('2 x 3', '2×3'),
      ('2X3', '2×3'),
      ('2·3', '2×3'),
      ('− 5', '-5'),
      ('= 42', '42'),
      ('6÷2 =', '6÷2'),
      ('1.5', '1.5'),
      // left for TextTyper, which accepts them ("." types "0." on its own)
      ('.5', '.5'),
      ('2*3/4', '2*3/4'),
      ('1,024', '1,024'),
      ('9.9×10¹⁷', '9.9×10¹⁷'),
      // non-ASCII as escaped UTF-8 bytes (flutter-elinux clipboard)
      (r'5\C3\972', '5×2'),
      (r'10\c3\b7\E2\88\923', '10÷-3'),
      (r'5\C3\97\E2\88\922', '5×-2'),
      // not UTF-8: left as is, so the paste is rejected
      (r'5\C3', r'5\C3'),
      (r'5\ZZ', r'5\ZZ'),
    ]) {
      test('"$text" -> "$expected"', () {
        expect(PastedText.normalize(text), expected);
      });
    }
  });
}
