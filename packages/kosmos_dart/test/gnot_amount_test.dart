import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

void main() {
  group('parseGnotAmountToUgnot', () {
    test('converts whole and fractional GNOT exactly', () {
      expect(parseGnotAmountToUgnot('1'), 1000000);
      expect(parseGnotAmountToUgnot(' 1.5 '), 1500000);
      expect(parseGnotAmountToUgnot('0.000001'), 1);
      expect(parseGnotAmountToUgnot('0'), 0);
      expect(parseGnotAmountToUgnot('123456.789012'), 123456789012);
    });

    test('rejects negatives, extra decimals and non-numbers', () {
      for (final invalidAmount in [
        '-1',
        '1.0000001',
        '1,5',
        '.5',
        '1.',
        '1e6',
        'one',
        '',
      ]) {
        expect(
          parseGnotAmountToUgnot(invalidAmount),
          isNull,
          reason: invalidAmount,
        );
      }
    });

    test('rejects amounts too large for an int of ugnot', () {
      expect(
        parseGnotAmountToUgnot('9223372036854.775807'),
        9223372036854775807,
      );
      for (final oversizedAmount in [
        '9223372036854.775808',
        // Wraps around to a small positive amount in 64 bits.
        '18446744073710',
        '99999999999999999999',
      ]) {
        expect(
          parseGnotAmountToUgnot(oversizedAmount),
          isNull,
          reason: oversizedAmount,
        );
      }
    });
  });

  group('formatUgnotAsGnot', () {
    test('drops trailing zeros', () {
      expect(formatUgnotAsGnot(1000000), '1');
      expect(formatUgnotAsGnot(1500000), '1.5');
      expect(formatUgnotAsGnot(1), '0.000001');
      expect(formatUgnotAsGnot(0), '0');
    });

    test('round-trips with parseGnotAmountToUgnot', () {
      for (final amountInUgnot in [0, 1, 10, 999999, 1000000, 425239300]) {
        expect(
          parseGnotAmountToUgnot(formatUgnotAsGnot(amountInUgnot)),
          amountInUgnot,
        );
      }
    });

    test('rejects negative amounts', () {
      expect(() => formatUgnotAsGnot(-1), throwsRangeError);
    });
  });
}
