/// Parses an amount of a token with [decimals] decimal places, typed by a
/// user such as `1.5`, into the token's base units, without going through
/// floating point.
///
/// Surrounding whitespace is ignored. Returns null unless [tokenAmountText]
/// is a non-negative decimal with at most [decimals] decimal places, so
/// callers decide what to tell the user. Zero parses to zero.
///
/// ```dart
/// parseTokenAmountToBaseUnits('1.5', decimals: 6); // 1500000
/// parseTokenAmountToBaseUnits('1.5', decimals: 0); // null: no fractions
/// ```
///
/// Throws [RangeError] if [decimals] is negative.
BigInt? parseTokenAmountToBaseUnits(
  String tokenAmountText, {
  required int decimals,
}) {
  RangeError.checkNotNegative(decimals, 'decimals');
  final fractionPattern = decimals == 0 ? '' : '(?:\\.(\\d{1,$decimals}))?';
  final match = RegExp(
    '^(\\d+)$fractionPattern\$',
  ).firstMatch(tokenAmountText.trim());
  if (match == null) return null;
  final fractionDigits = ((decimals == 0 ? null : match.group(2)) ?? '')
      .padRight(decimals, '0');
  return BigInt.parse('${match.group(1)!}$fractionDigits');
}

/// Formats [amountInBaseUnits] of a token with [decimals] decimal places,
/// without trailing zeros.
///
/// ```dart
/// formatBaseUnitsAsTokenAmount(BigInt.from(1500000), decimals: 6); // '1.5'
/// formatBaseUnitsAsTokenAmount(BigInt.from(15), decimals: 0); // '15'
/// ```
///
/// Throws [RangeError] if [amountInBaseUnits] or [decimals] is negative.
String formatBaseUnitsAsTokenAmount(
  BigInt amountInBaseUnits, {
  required int decimals,
}) {
  if (amountInBaseUnits.isNegative) {
    throw RangeError('amountInBaseUnits is negative: $amountInBaseUnits');
  }
  RangeError.checkNotNegative(decimals, 'decimals');
  final baseUnitsPerToken = BigInt.from(10).pow(decimals);
  final wholeTokens = amountInBaseUnits ~/ baseUnitsPerToken;
  final fractionDigits = (amountInBaseUnits % baseUnitsPerToken)
      .toString()
      .padLeft(decimals, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return fractionDigits.isEmpty
      ? '$wholeTokens'
      : '$wholeTokens.$fractionDigits';
}
