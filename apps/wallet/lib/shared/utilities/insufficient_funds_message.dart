import 'package:kosmos_dart/kosmos_dart.dart';

/// Says how much GNOT the wallet is missing for [purpose], such as "to open
/// your vault".
String describeShortfall(
  InsufficientFundsException exception, {
  required String purpose,
}) {
  final atLeast = exception.isNeededAmountComplete ? '' : 'at least ';
  return 'You need $atLeast${formatUgnotAsGnot(exception.shortfallInUgnot)} '
      'GNOT more in your wallet $purpose and pay the fees.';
}
