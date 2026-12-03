import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/src/gnot_amount.dart';

void main() {
  group('parseGnotAmountToUgnot', () {
    test('converts whole and fractional GNOT exactly', () {
      expect(parseGnotAmountToUgnot('1'), 1000000);
      expect(parseGnotAmountToUgnot(' 1.5 '), 1500000);
      expect(parseGnotAmountToUgnot('0.000001'), 1);
    });

    test('rejects zero, negatives, extra decimals and text', () {
      for (final invalidAmount in ['0', '0.0', '-1', '1.0000001', 'one', '']) {
        expect(parseGnotAmountToUgnot(invalidAmount), isNull);
      }
    });
  });

  test('formatUgnotAsGnot drops trailing zeros', () {
    expect(formatUgnotAsGnot(1000000), '1');
    expect(formatUgnotAsGnot(1500000), '1.5');
    expect(formatUgnotAsGnot(1), '0.000001');
  });
}
