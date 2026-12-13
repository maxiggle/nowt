import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

void main() {
  group('parseTokenAmountToBaseUnits', () {
    test('converts whole and fractional amounts exactly', () {
      expect(
        parseTokenAmountToBaseUnits(' 1.5 ', decimals: 6),
        BigInt.from(1500000),
      );
      expect(parseTokenAmountToBaseUnits('0.000001', decimals: 6), BigInt.one);
      expect(parseTokenAmountToBaseUnits('0', decimals: 6), BigInt.zero);
      expect(parseTokenAmountToBaseUnits('42', decimals: 0), BigInt.from(42));
    });

    test('keeps amounts beyond 64 bits exact', () {
      expect(
        parseTokenAmountToBaseUnits('12345678901.5', decimals: 18),
        BigInt.parse('12345678901500000000000000000'),
      );
    });

    test('rejects negatives, extra decimals and non-numbers', () {
      for (final (invalidAmount, decimals) in [
        ('-1', 6),
        ('1.0000001', 6),
        ('1.5', 0),
        ('1.', 6),
        ('.5', 6),
        ('1,5', 6),
        ('1e6', 6),
        ('', 6),
      ]) {
        expect(
          parseTokenAmountToBaseUnits(invalidAmount, decimals: decimals),
          isNull,
          reason: '$invalidAmount with $decimals decimals',
        );
      }
    });

    test('rejects negative decimals', () {
      expect(
        () => parseTokenAmountToBaseUnits('1', decimals: -1),
        throwsRangeError,
      );
    });
  });

  group('formatBaseUnitsAsTokenAmount', () {
    test('drops trailing zeros', () {
      expect(
        formatBaseUnitsAsTokenAmount(BigInt.from(1500000), decimals: 6),
        '1.5',
      );
      expect(formatBaseUnitsAsTokenAmount(BigInt.one, decimals: 6), '0.000001');
      expect(formatBaseUnitsAsTokenAmount(BigInt.zero, decimals: 6), '0');
      expect(formatBaseUnitsAsTokenAmount(BigInt.from(15), decimals: 0), '15');
    });

    test('round-trips with parseTokenAmountToBaseUnits', () {
      for (final decimals in [0, 1, 6, 18]) {
        for (final amount in [0, 1, 10, 999999, 1000000, 425239300]) {
          final amountInBaseUnits = BigInt.from(amount);
          expect(
            parseTokenAmountToBaseUnits(
              formatBaseUnitsAsTokenAmount(
                amountInBaseUnits,
                decimals: decimals,
              ),
              decimals: decimals,
            ),
            amountInBaseUnits,
            reason: '$amount with $decimals decimals',
          );
        }
      }
    });

    test('rejects negative amounts and decimals', () {
      expect(
        () => formatBaseUnitsAsTokenAmount(BigInt.from(-1), decimals: 6),
        throwsRangeError,
      );
      expect(
        () => formatBaseUnitsAsTokenAmount(BigInt.one, decimals: -1),
        throwsRangeError,
      );
    });
  });
}
